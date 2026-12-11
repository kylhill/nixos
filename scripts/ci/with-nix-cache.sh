#!/usr/bin/env bash
# Run a command in the development shell, using shared NAR archives as a cache.
# The runner executes one job at a time, so cache access needs no locking.
set -euo pipefail

if [[ $# -eq 0 ]]; then
  echo "Usage: $0 COMMAND [ARG ...]" >&2
  exit 2
fi
root="${CI_NIX_BINARY_CACHE_DIR:-/opt/cache/nix/binary-v1}"
month="$(date -u +%Y-%m)"
previous="$(date -u -d "$month-01 -1 month" +%Y-%m)"
mkdir -p "$root/$month"
# Retain the current and previous monthly generations.
for generation in "$root"/[0-9][0-9][0-9][0-9]-[0-9][0-9]; do
  if [[ -d "$generation" && ! -L "$generation" && "${generation##*/}" < "$previous" ]]; then
    echo "Removing expired binary cache generation: ${generation##*/}" >&2
    rm -rf -- "$generation"
  fi
done

# Trust only this runner-local cache; keep signature checks for upstream caches.
# Failed substitutions may fall back to upstream caches or local builds.
substituters=""
for generation in "$month" "$previous"; do
  if [[ -f "$root/$generation/nix-cache-info" ]]; then
    substituters+=" file://$root/$generation?trusted=true"
  fi
done
export NIX_CONFIG="${NIX_CONFIG:-}
${substituters:+extra-substituters =$substituters}
fallback = true"

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT
# Evaluate and realize the shell once; the profile also holds its runtime closure.
nix develop --profile "$work_dir/environment" --command true
# A cache is an optimization: a publication failure must not hide test results.
TIMEFORMAT="Nix cache publication: %3R s"
if ! time nix copy --to "file://$root/$month?compression=zstd" "$work_dir/environment"; then
  echo "Warning: could not publish the development environment to the binary cache." >&2
fi
nix develop "$work_dir/environment" --command "$@"
