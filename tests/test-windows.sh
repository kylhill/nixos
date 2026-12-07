#!/usr/bin/env bash
# The Windows suite owns launcher behavior as well as PowerShell fixtures.
set -euo pipefail
repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
fixture_dir=$(mktemp -d)
trap 'rm -rf -- "$fixture_dir"' EXIT
mkdir -p "$fixture_dir/bin"
for tool in bash dirname mktemp rm; do
    ln -s "$(command -v "$tool")" "$fixture_dir/bin/$tool"
done
export WRAPPER_LOG="$fixture_dir/launcher-directory"
export EXPECTED_WRAPPER_ROOT="$fixture_dir"
export EXPECTED_WINDOWS_SCRIPT="$repo_dir/tests/test-windows.ps1"
run_wrapper() {
    local expected=$1 status=0
    : > "$WRAPPER_LOG"
    PATH="$fixture_dir/bin" TMPDIR="$fixture_dir" \
        XDG_CACHE_HOME=sentinel-cache XDG_CONFIG_HOME=sentinel-config XDG_DATA_HOME=sentinel-data \
        bash "$repo_dir/tests/run-windows.sh" > "$fixture_dir/output" 2>&1 || status=$?
    if [[ $status != "$expected" ]]; then
        cat "$fixture_dir/output"
        echo "Expected Windows launcher exit $expected, got $status" >&2
        exit 1
    fi
    if [[ -s $WRAPPER_LOG ]]; then
        [[ ! -e $(< "$WRAPPER_LOG") ]] || { echo 'Windows launcher scratch was not cleaned.' >&2; exit 1; }
    fi
}
# A missing interpreter fails clearly without requiring a real PowerShell run.
run_wrapper 1
[[ $(< "$fixture_dir/output") == *'Cannot run pwsh'* ]]
printf '#!%s\n' "$(command -v bash)" > "$fixture_dir/bin/pwsh"
cat >> "$fixture_dir/bin/pwsh" <<'EOF'
set -euo pipefail
[[ $# == 4 && $1 == -NoLogo && $2 == -NoProfile && $3 == -File ]]
[[ $4 == "$EXPECTED_WINDOWS_SCRIPT" ]]
[[ $TMPDIR == "$EXPECTED_WRAPPER_ROOT"/* ]]
[[ $XDG_CACHE_HOME == "$TMPDIR/cache" && $XDG_CONFIG_HOME == "$TMPDIR/config" && $XDG_DATA_HOME == "$TMPDIR/data" ]]
printf '%s' "$TMPDIR" > "$WRAPPER_LOG"
exit "${WRAPPER_EXIT:-0}"
EOF
chmod +x "$fixture_dir/bin/pwsh"
WRAPPER_EXIT=0 run_wrapper 0
WRAPPER_EXIT=17 run_wrapper 17
# The same launcher now executes the real parser/mocked-orchestration suite.
bash "$repo_dir/tests/run-windows.sh"

# Exercise real Git against a disposable upstream. The adapter supplies an
# HTTPS-looking origin and checks the environment at the actual fetch boundary.
git_tool=$(command -v git)
git_fixture="$fixture_dir/git"
mkdir -p "$git_fixture/bin" "$git_fixture/home"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME=Fixture GIT_AUTHOR_EMAIL=fixture@example.org
export GIT_COMMITTER_NAME=Fixture GIT_COMMITTER_EMAIL=fixture@example.org
export GIT_FIXTURE_TOOL="$git_tool"
printf '#!%s\n' "$(command -v bash)" > "$git_fixture/bin/git"
cat >> "$git_fixture/bin/git" <<'EOF'
set -euo pipefail
if [[ $* == 'remote get-url origin' ]]; then
    echo https://example.org/nixos.git
    exit
fi
if [[ ${1:-} == -c && ${3:-} == fetch ]]; then
    [[ $2 == credential.interactive=false ]]
    [[ ! -v SSH_AUTH_SOCK && $GIT_TERMINAL_PROMPT == 0 && $GIT_ASKPASS == /bin/false && $GCM_INTERACTIVE == never ]]
fi
exec "$GIT_FIXTURE_TOOL" "$@"
EOF
chmod +x "$git_fixture/bin/git"
git init -q -b main "$git_fixture/upstream"
git -C "$git_fixture/upstream" commit --quiet --allow-empty -m initial
git clone --quiet "$git_fixture/upstream" "$git_fixture/home/nixos"
git -C "$git_fixture/upstream" commit --quiet --allow-empty -m remote
run_repo_update() {
    # Substitute the fixture home in the disposable copy of the helper.
    GIT_MAINTENANCE_HOME="$git_fixture/home" PATH="$git_fixture/bin:$PATH" SSH_AUTH_SOCK=sentinel \
        bash "$git_fixture/update-wsl-repo.sh" nixos
}
# Keep variables literal in the disposable helper.
# shellcheck disable=SC2016
sed 's#cd "\$HOME/\$repo"#cd "$GIT_MAINTENANCE_HOME/$repo"#' "$repo_dir/scripts/update-wsl-repo.sh" > "$git_fixture/update-wsl-repo.sh"
run_repo_update
checkout="$git_fixture/home/nixos"
[[ $(git -C "$checkout" rev-parse HEAD) == "$(git -C "$git_fixture/upstream" rev-parse HEAD)" ]]
git -C "$checkout" commit --quiet --allow-empty -m local
git -C "$git_fixture/upstream" commit --quiet --allow-empty -m divergence
local_commit=$(git -C "$checkout" rev-parse HEAD)
if run_repo_update > "$git_fixture/result" 2>&1; then
    echo 'Expected the update to reject divergent history.' >&2
    exit 1
fi
[[ $(< "$git_fixture/result") == *diverged* ]]
[[ $(git -C "$checkout" rev-parse HEAD) == "$local_commit" ]]
touch "$checkout/local-changes"
if run_repo_update > "$git_fixture/result" 2>&1; then
    echo 'Expected the update to reject a dirty checkout.' >&2
    exit 1
fi
[[ $(< "$git_fixture/result") == *'has local changes'* ]]
rm "$checkout/local-changes"
git -C "$checkout" remote set-url origin "$git_fixture/missing"
if run_repo_update > "$git_fixture/result" 2>&1; then
    echo 'Expected the update to report a fetch failure.' >&2
    exit 1
fi
[[ $(< "$git_fixture/result") == *'fetch failed'* ]]
[[ $(git -C "$checkout" rev-parse HEAD) == "$local_commit" ]]
