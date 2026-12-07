#!/usr/bin/env bash
set -euo pipefail

repo=${1:-}
case "$repo" in
    nixos|dotfiles) ;;
    *) echo "Usage: $0 nixos|dotfiles" >&2; exit 2 ;;
esac

cd "$HOME/$repo"
status=$(git status --porcelain)
if [[ -n $status ]]; then
    echo "$repo has local changes. Commit or set them aside before updating." >&2
    exit 1
fi

branch=$(git symbolic-ref --quiet --short HEAD) || {
    echo "$repo requires a checked-out branch with an HTTPS upstream." >&2
    exit 1
}
remote=$(git config --get "branch.$branch.remote")
ref=$(git config --get "branch.$branch.merge")
url=$(git remote get-url "$remote")
if [[ $url != https://* ]]; then
    echo "$repo requires an HTTPS fetch remote. See the WSL checkout migration in README.md." >&2
    exit 1
fi

unset SSH_AUTH_SOCK
export GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/bin/false GCM_INTERACTIVE=never
if ! git -c credential.interactive=false fetch --no-tags "$remote" "$ref"; then
    echo "$repo fetch failed. Check WSL HTTPS access and the scoped Git credential." >&2
    exit 1
fi
if ! git merge-base --is-ancestor HEAD FETCH_HEAD; then
    echo "$repo is ahead of or has diverged from its upstream. Reconcile it manually." >&2
    exit 1
fi
git merge --ff-only FETCH_HEAD
