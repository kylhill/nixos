#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
trap 'kill "${clients[@]}" "${agents[@]}" 2>/dev/null || true; rm -rf -- "$scratch"' EXIT
clients=()
agents=()
export XDG_RUNTIME_DIR=$scratch
export SSH_CONNECTION='fixture'
interactive=$scratch/ssh-agent-interactive.sock
local_socket=$scratch/ssh-agent.socket

await() {
  for ((attempt = 0; attempt < 200; attempt++)); do
    if "$@"; then return; fi
    sleep 0.025
  done
  printf 'Timed out waiting for %s\n' "$*" >&2
  return 1
}

export PATH="$scratch:$PATH"
cat >"$scratch/tmux" <<'CLIENT'
#!/usr/bin/env bash
set -eu
[[ $* == 'new-session -A -s 0' ]]
[[ $SSH_AUTH_SOCK == "$XDG_RUNTIME_DIR/ssh-agent-interactive.sock" ]]
[[ -z ${SSH_AGENT_PID:-} ]]
touch "$XDG_RUNTIME_DIR/$CLIENT.ready"
while [[ ! -e $XDG_RUNTIME_DIR/$CLIENT.detach ]]; do sleep 0.025; done
CLIENT
chmod +x "$scratch/tmux"

for socket in "$local_socket" "$scratch"/{first,second,stale}; do
  ssh-agent -D -a "$socket" >/dev/null 2>&1 &
  agents+=("$!")
  await test -S "$socket"
done
kill -KILL "${agents[-1]}"
wait "${agents[-1]}" 2>/dev/null || true
unset 'agents[-1]'

expect_socket() {
  [[ $(readlink -- "$interactive") == "$1" ]]
}

attach() {
  CLIENT=$1 SSH_AUTH_SOCK=$2 SSH_AGENT_PID=1 bash "$repo/scripts/syntax-tmux-attach.sh" &
  client=$!
  clients+=("$client")
  await test -e "$scratch/$1.ready"
  expect_socket "$3"
}

detach() {
  touch "$scratch/$1.detach"
  wait "$2"
}

attach first "$scratch/first" "$scratch/first"
older=$client
attach second "$scratch/second" "$scratch/second"
newer=$client
vscode=$scratch/vscode-ssh-auth-sock-fixture
ln -s "$scratch/first" "$vscode"
shell_socket() {
  SSH_AUTH_SOCK=$1 bash "$repo/scripts/syntax-tmux-attach.sh" --shell-socket
}
[[ $(shell_socket "$vscode") == "$vscode" ]]
[[ $(shell_socket "$scratch/first") == "$scratch/first" ]]
ln -sfn "$scratch/missing" "$vscode"
[[ $(shell_socket "$vscode") == "$interactive" ]]
[[ $(shell_socket "") == "$interactive" ]]
expect_socket "$scratch/second"
detach first "$older"
expect_socket "$scratch/second"
detach second "$newer"
expect_socket "$local_socket"

attach older "$scratch/first" "$scratch/first"
older=$client
attach latest "$scratch/second" "$scratch/second"
kill -HUP "$client"
status=0
wait "$client" || status=$?
[[ $status == 129 ]]
expect_socket "$local_socket"
detach older "$older"
expect_socket "$local_socket"

attach killed "$scratch/first" "$scratch/first"
kill -KILL "$client"
wait "$client" 2>/dev/null || true
touch "$scratch/killed.detach"
expect_socket "$scratch/first"
ln -sfn "$scratch/stale" "$interactive"
[[ $(shell_socket "$vscode") == "$local_socket" ]]
[[ $(shell_socket "$interactive") == "$local_socket" ]]
expect_socket "$scratch/stale"
attach self "$interactive" "$local_socket"
detach self "$client"

for name in missing stale unset loop local; do
  case $name in
    unset) incoming= ;;
    loop) incoming=$scratch/loop; ln -s "$incoming" "$incoming" ;;
    local) incoming=$local_socket ;;
    *) incoming=$scratch/$name ;;
  esac
  attach "$name" "$incoming" "$local_socket"
  detach "$name" "$client"
  expect_socket "$local_socket"
done

(
  trap 'kill -CONT "${agents[1]}"' EXIT
  kill -STOP "${agents[1]}"
  attach unresponsive "$scratch/first" "$local_socket"
  detach unresponsive "$client"
)

unset SSH_CONNECTION
attach console "$scratch/first" "$local_socket"
detach console "$client"
expect_socket "$local_socket"

printf 'Syntax SSH agent lifecycle fixtures passed\n'
