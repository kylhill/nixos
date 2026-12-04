#!/usr/bin/env bash
# Disposable cache fixtures: no real Nix builds, credentials, or production cache.
set -euo pipefail
repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
fixture_dir=$(mktemp -d)
trap 'rm -rf -- "$fixture_dir"' EXIT
export CI_NIX_BINARY_CACHE_DIR="$fixture_dir/cache"
export CACHE_TEST_LOG="$fixture_dir/calls"
month=$(date -u +%Y-%m)
previous_month=$(date -u -d "$month-01 -1 month" +%Y-%m)
mkdir -p "$fixture_dir/bin" "$CI_NIX_BINARY_CACHE_DIR/2000-01/nar" \
    "$CI_NIX_BINARY_CACHE_DIR/$month/nar" "$CI_NIX_BINARY_CACHE_DIR/$previous_month/nar"
for generation in 2000-01 "$previous_month" "$month"; do
    touch "$CI_NIX_BINARY_CACHE_DIR/$generation/nix-cache-info" \
        "$CI_NIX_BINARY_CACHE_DIR/$generation/fixture.narinfo" \
        "$CI_NIX_BINARY_CACHE_DIR/$generation/nar/fixture.nar.zst"
done
cat > "$fixture_dir/bin/nix" <<'NIX'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$CACHE_TEST_LOG"
case "$1" in
    store) : ;;
    eval) echo x86_64-linux ;;
    build)
        [[ ${FAIL_BUILD:-} != 1 ]] || exit 31
        ln -s /nix/store/fixture-shell "${@: -1}"
        ;;
    copy)
        [[ ${FAIL_COPY:-} != 1 ]] || exit 32
        ;;
    develop)
        [[ ${FAIL_DEVELOP:-} != 1 ]] || exit 33
        shift 2
        if [[ ${MISSING_SHELLCHECK:-} == 1 ]]; then
            export PATH="${0%/*}"
        fi
        exec "$@"
        ;;
    *) exit 98 ;;
esac
NIX
cat > "$fixture_dir/bin/fixture-validation" <<'VALIDATION'
#!/usr/bin/env bash
set -euo pipefail
printf 'validate\n' >> "$CACHE_TEST_LOG"
[[ $1 == 'argument with spaces' ]]
# Validation must keep cleanup excluded for its entire lifetime.
if flock -n -x "$CI_NIX_BINARY_CACHE_DIR/.lifecycle.lock" true; then
    echo 'Validation lost the lifecycle lock' >&2
    exit 99
fi
[[ $NIX_CONFIG == *'trusted=true&priority=10'* ]]
[[ $NIX_CONFIG == *'trusted=true&priority=20'* ]]
[[ $NIX_CONFIG == *'require-sigs = true'* ]]
exit "${COMMAND_STATUS:-0}"
VALIDATION
printf '#!/usr/bin/env bash\nexit 0\n' > "$fixture_dir/bin/shellcheck"
chmod +x "$fixture_dir/bin/"*
export PATH="$fixture_dir/bin:$PATH"
export NIX_CONFIG='require-sigs = true'
helper="$repo_dir/scripts/ci/with-nix-cache.sh"
run_case() {
    local expected=$1 status=0
    shift
    : > "$CACHE_TEST_LOG"
    bash "$helper" fixture-validation 'argument with spaces' "$@" > "$fixture_dir/output" 2>&1 || status=$?
    if [[ $status != "$expected" ]]; then
        cat "$fixture_dir/output" >&2
        echo "Expected status $expected, got $status" >&2
        exit 1
    fi
}
# Whole expired generations disappear; current and previous metadata/NARs survive.
run_case 0
[[ $(grep -c '^develop ' "$CACHE_TEST_LOG") == 1 ]]
[[ ! -e "$CI_NIX_BINARY_CACHE_DIR/2000-01" ]]
for generation in "$previous_month" "$month"; do
    [[ -f "$CI_NIX_BINARY_CACHE_DIR/$generation/fixture.narinfo" ]]
    [[ -f "$CI_NIX_BINARY_CACHE_DIR/$generation/nar/fixture.nar.zst" ]]
done
grep -Fq "store info --store file://$CI_NIX_BINARY_CACHE_DIR/$month" "$CACHE_TEST_LOG"
grep -Fq "copy --to file://$CI_NIX_BINARY_CACHE_DIR/$month?compression=zstd" "$CACHE_TEST_LOG"
# A concurrent reader defers cleanup; the next idle invocation completes it.
mkdir -p "$CI_NIX_BINARY_CACHE_DIR/2000-01/nar"
exec 7>"$CI_NIX_BINARY_CACHE_DIR/.lifecycle.lock"
flock -s 7
run_case 0
[[ -d "$CI_NIX_BINARY_CACHE_DIR/2000-01/nar" ]]
flock -u 7
exec 7>&-
run_case 0
[[ ! -e "$CI_NIX_BINARY_CACHE_DIR/2000-01" ]]
# Failures before publication stop validation. Export failures do not mask results.
export FAIL_BUILD=1
run_case 31
if grep -Eq '^copy' "$CACHE_TEST_LOG"; then exit 1; fi
unset FAIL_BUILD
export FAIL_DEVELOP=1
run_case 33
if grep -Eq '^copy' "$CACHE_TEST_LOG"; then exit 1; fi
unset FAIL_DEVELOP
export FAIL_COPY=1 COMMAND_STATUS=7
run_case 7
grep -q 'could not publish' "$fixture_dir/output"
unset FAIL_COPY COMMAND_STATUS
# A successfully entered shell without ShellCheck must stop before either action.
rm -- "$fixture_dir/bin/shellcheck"
ln -s "$(command -v bash)" "$fixture_dir/bin/bash"
ln -s "$(command -v flock)" "$fixture_dir/bin/flock"
MISSING_SHELLCHECK=1 run_case 1
grep -Fq 'ShellCheck is missing' "$fixture_dir/output"
if grep -Eq '^(copy |validate$)' "$CACHE_TEST_LOG"; then exit 1; fi
# PR validation mounts archives rather than a shared writable /nix store.
workflow=pull-request
    grep -Fq '/opt/cache/nix:/opt/cache/nix' "$repo_dir/.forgejo/workflows/$workflow.yml"
    if grep -Fq '/opt/cache/nix:/nix' "$repo_dir/.forgejo/workflows/$workflow.yml"; then exit 1; fi
    grep -Fq 'bash scripts/ci/with-nix-cache.sh ./test.sh --ci' "$repo_dir/.forgejo/workflows/$workflow.yml"
echo 'CI binary cache fixtures passed.'
