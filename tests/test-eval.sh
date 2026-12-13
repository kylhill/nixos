#!/usr/bin/env bash
# Real Nix evaluates an input-free fixture flake; no host modules or builds.
set -euo pipefail
repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
fixture_dir=$(mktemp -d)
trap 'chmod -R u+w -- "$fixture_dir"; rm -rf -- "$fixture_dir"' EXIT
mkdir -p "$fixture_dir/repo/scripts" "$fixture_dir/repo/tests" "$fixture_dir/bin" "$fixture_dir/home"
cp "$repo_dir/test.sh" "$fixture_dir/repo/"
printf '#!/usr/bin/env bash\nexit 0\n' > "$fixture_dir/repo/scripts/check-releases.sh"
cp "$repo_dir/tests/fixtures/eval-flake.nix" "$fixture_dir/repo/flake.nix"
for tool in nixfmt statix deadnix shellcheck; do
    printf '#!%s\nexit 0\n' "$(command -v bash)" > "$fixture_dir/bin/$tool"
    chmod +x "$fixture_dir/bin/$tool"
done
export FIXTURE_REAL_NIX
FIXTURE_REAL_NIX=$(command -v nix)
export PATH="$fixture_dir/bin:$PATH"
export HOME="$fixture_dir/home"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
# A private fixture store allows the same tests inside native check sandboxes.
# One store/cache serves this suite; no inputs, downloads or builds are needed.
export NIX_REMOTE="local?root=$fixture_dir/store"
export NIX_CONF_DIR="$fixture_dir/config" NIX_USER_CONF_FILES=/dev/null
export NIX_CACHE_HOME="$fixture_dir/cache" XDG_CACHE_HOME="$fixture_dir/cache"
git -C "$fixture_dir/repo" init -q
cat > "$fixture_dir/bin/nix" <<'EOF'
#!/usr/bin/env bash
[[ $1 == eval && " $* " == *' --no-update-lock-file '* ]] || exit 99
exec "$FIXTURE_REAL_NIX" "$@"
EOF
chmod +x "$fixture_dir/bin/nix"
run_case() {
    local expected=$1 status=0
    shift
    bash "$fixture_dir/repo/test.sh" "$@" > "$fixture_dir/stdout" 2> "$fixture_dir/stderr" || status=$?
    if [[ $status != "$expected" ]]; then
        cat "$fixture_dir/stdout" "$fixture_dir/stderr"
        echo "Expected evaluation exit $expected, got $status: $*" >&2
        exit 1
    fi
}
printf '{"version":7,"root":"root","nodes":{"root":{}}}\n' > "$fixture_dir/repo/flake.lock"
cp "$fixture_dir/repo/flake.lock" "$fixture_dir/original.lock"
run_case 0 --home good --system fixture
grep -qx '"good-home"' "$fixture_dir/stdout"
grep -qx 'true' "$fixture_dir/stdout"
run_case 1 --system broken --home good
grep -q 'fixture assertion failure' "$fixture_dir/stderr"
grep -qx '"good-home"' "$fixture_dir/stdout"
cmp "$fixture_dir/original.lock" "$fixture_dir/repo/flake.lock"

# CI must not build outputs and must run independent fixtures after failed lint.
export FIXTURE_NIX_LOG="$fixture_dir/nix-log"
cat > "$fixture_dir/bin/nix" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FIXTURE_NIX_LOG"
case "$*" in
    'flake check path:. --no-build --all-systems --no-update-lock-file'|\
    'eval path:.#homeConfigurations --json --no-update-lock-file --apply '*) exit 0 ;;
    *) exit 99 ;;
esac
EOF
printf '#!/usr/bin/env bash\nexit 1\n' > "$fixture_dir/bin/statix"
chmod +x "$fixture_dir/bin/nix"
for suite in eval apply windows syntax-agent ci-cache; do
    printf 'echo "fixture %s ran"\n' "$suite" > "$fixture_dir/repo/tests/test-$suite.sh"
done
run_case 1 --ci
grep -q '^flake check path:. --no-build --all-systems --no-update-lock-file$' "$FIXTURE_NIX_LOG"
grep -q '^eval path:.#homeConfigurations ' "$FIXTURE_NIX_LOG"
for suite in eval apply windows syntax-agent ci-cache; do
    grep -qx "fixture $suite ran" "$fixture_dir/stdout"
done
