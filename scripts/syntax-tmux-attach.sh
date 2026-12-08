#!/usr/bin/env bash
# Home Manager supplies tmux and utilities. Use Syntax's native OpenSSH client.
set -euo pipefail
umask 077

incoming=${SSH_AUTH_SOCK:-}
runtime=${XDG_RUNTIME_DIR:?expected a private user runtime directory}
local_socket=$runtime/ssh-agent.socket
interactive_socket=$runtime/ssh-agent-interactive.sock
owner_file=$runtime/ssh-agent-interactive.owner

agent_reachable() {
  local reply status=0
  [[ -S $1 ]] || return 1
  reply=$(LC_ALL=C SSH_AUTH_SOCK=$1 timeout -k 1s 2s /usr/bin/ssh-add -l 2>&1) || status=$?
  # OpenSSH returns 1 for a reachable agent with no identities.
  [[ $status == 0 || ( $status == 1 && $reply == 'The agent has no identities.' ) ]]
}

if [[ ${1:-} == --shell-socket ]]; then
  if agent_reachable "$incoming"; then
    printf '%s\n' "$incoming"
  elif [[ $incoming != "$interactive_socket" ]] && agent_reachable "$interactive_socket"; then
    printf '%s\n' "$interactive_socket"
  else
    printf '%s\n' "$local_socket"
  fi
  exit
fi

# Store an absolute socket target, never the selector itself or a symlink chain.
selected=$local_socket
if [[ -n ${SSH_CONNECTION:-} && $incoming == /* && -S $incoming ]] &&
  normalized=$(realpath -s -- "$incoming") &&
  [[ $normalized != "$(realpath -s -- "$interactive_socket")" ]] &&
  candidate=$(realpath -e -- "$incoming") &&
  agent_reachable "$candidate"; then
  selected=$candidate
fi

read -r owner </proc/sys/kernel/random/uuid
exec {lock_fd}>"$runtime/ssh-agent-interactive.lock"

select_socket() {
  local target=$1
  local staged_link=$runtime/.ssh-agent-interactive.$owner
  ln -sfn -- "$target" "$staged_link" &&
    mv -Tf -- "$staged_link" "$interactive_socket"
}

cleanup() {
  flock -x "$lock_fd"
  if [[ $(cat -- "$owner_file" 2>/dev/null) == "$owner" ]]; then
    select_socket "$local_socket" && rm -f -- "$owner_file"
  fi
  flock -u "$lock_fd"
}

stop_client() {
  if [[ -n ${client_pid:-} ]]; then
    kill -TERM "$client_pid" 2>/dev/null || true
  fi
  exit "$1"
}

trap cleanup EXIT
trap 'stop_client 129' HUP
trap 'stop_client 130' INT
trap 'stop_client 143' TERM

flock -x "$lock_fd"
printf '%s\n' "$owner" >"$owner_file"
select_socket "$selected"
flock -u "$lock_fd"

export SSH_AUTH_SOCK=$interactive_socket
unset SSH_AGENT_PID
# Let wait respond to signals while tmux retains the login terminal.
tmux new-session -A -s 0 <&0 {lock_fd}>&- &
client_pid=$!
wait "$client_pid"
