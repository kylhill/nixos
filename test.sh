#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
export NIX_CONFIG="${NIX_CONFIG:-}"$'\nexperimental-features = nix-command flakes'

usage() {
    cat <<'EOF'
Usage: ./test.sh --lint | --ci | SELECTION ...
  --lint                        Check source, without evaluating configurations
  --ci                          Check source, evaluate all outputs, run fixtures
  --system HOST                 Evaluate NixOS assertions
  --home NAME                   Evaluate a standalone home activation derivation
  --integrated-home HOST USER   Evaluate an integrated home activation derivation
  --dev SYSTEM                  Evaluate the default development shell derivation
Selections can be combined. No configuration is built or activated.
EOF
}

die() { echo "$*" >&2; exit 2; }
safe_attr() { [[ ${1:-} =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]]; }
assertions='xs: let failed = builtins.filter (x: !x.assertion) xs; in if failed == [] then true else throw (builtins.concatStringsSep "\n" (map (x: x.message) failed))'
paths=()
transforms=()
case ${1:-} in
    --help|-h) usage; exit 0 ;;
    --lint|--ci)
        (($# == 1)) || die 'Source and CI scopes must be selected alone.'
        mode=$1
        ;;
    *)
        mode=selected
        (($#)) || die 'Select a validation scope; see --help.'
        while (($#)); do
            safe_attr "${2:-}" || die "$1 requires an attribute name."
            transform=
            case $1 in
                --system) path="nixosConfigurations.$2.config.assertions"; transform=$assertions ;;
                --home) path="homeConfigurations.$2.activationPackage.drvPath" ;;
                --dev) path="devShells.$2.default.drvPath" ;;
                --integrated-home)
                    safe_attr "${3:-}" || die "$1 also requires a user."
                    path="nixosConfigurations.$2.config.home-manager.users.$3.home.activationPackage.drvPath"
                    shift ;;
                *) die "Unknown selection: $1" ;;
            esac
            paths+=("$path")
            transforms+=("$transform")
            shift 2
        done
        ;;
esac

failed=0
check() {
    printf '\n==> %s\n' "$1"
    shift
    "$@" || failed=1
}

lint() {
    local file
    local -a nix_files=() shell_files=()
    check 'Worktree whitespace' git diff --check
    check 'Staged whitespace' git diff --cached --check
    while IFS= read -r -d '' file; do
        [[ -f $file ]] || continue
        case $file in
            *.nix) nix_files+=("$file") ;;
            *.sh) shell_files+=("$file") ;;
            tests/fixtures/*)
                if head -n 1 -- "$file" | grep -q '^#!.*bash'; then
                    shell_files+=("$file")
                fi
                ;;
        esac
    done < <(git ls-files --cached --others --exclude-standard -z -- '*.nix' '*.sh' 'tests/fixtures/*')
    for file in "${shell_files[@]}"; do bash -n "$file" || failed=1; done
    check 'Matching distribution releases' bash scripts/check-releases.sh
    if ((${#nix_files[@]})); then check 'Nix formatting' nixfmt --check "${nix_files[@]}"; fi
    check 'Statix' statix check .
    check 'Deadnix' deadnix --fail .
    if ((${#shell_files[@]})); then check 'ShellCheck' shellcheck -- "${shell_files[@]}"; fi
}

case $mode in
    selected)
        for i in "${!paths[@]}"; do
            args=(eval "path:.#${paths[i]}" --json --no-update-lock-file)
            if [[ -n ${transforms[i]} ]]; then args+=(--apply "${transforms[i]}"); fi
            check "Evaluation: ${paths[i]}" nix "${args[@]}"
        done
        ;;
    --lint) lint ;;
    --ci)
        lint
        check 'Cross-system flake evaluation' nix flake check path:. --no-build --all-systems --no-update-lock-file
        check 'Standalone home derivations' nix eval path:.#homeConfigurations --json --no-update-lock-file \
            --apply 'homes: builtins.mapAttrs (_: home: home.activationPackage.drvPath) homes'
        for suite in eval apply windows syntax-agent ci-cache; do
            check "Fixtures: $suite" bash "tests/test-$suite.sh"
        done
        ;;
esac
exit "$failed"
