#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
action="${1:-switch}"
host_name=$(hostname --short)
lock_args=(--no-update-lock-file)

if [[ -n ${WSL_DISTRO_NAME:-} ]] || grep -qi microsoft /proc/sys/kernel/osrelease; then
    home_name=wsl
    export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$UID}"
    export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
else
    home_name=$host_name
fi

case "$action" in
    build|boot|switch|test|expire) ;;
    *)
        echo "usage: $0 [build|boot|switch|test|expire]" >&2
        exit 2
        ;;
esac

export NIX_CONFIG="${NIX_CONFIG:-}"$'\nexperimental-features = nix-command flakes'

cd "$repo_dir"

if [[ $host_name == pang14 && $home_name != wsl ]]; then
    if [[ $action == expire ]]; then
        echo "expire is only available for standalone Home Manager configurations" >&2
        exit 2
    fi

    # Passing NIX_CONFIG explicitly makes the script work during bootstrap as
    # well as after this configuration has enabled flakes globally.
    exec sudo env NIX_CONFIG="$NIX_CONFIG" \
        nixos-rebuild "$action" --flake "$repo_dir#pang14"
fi

export PATH="${XDG_STATE_HOME:-$HOME/.local/state}/nix/profiles/profile/bin:$HOME/.nix-profile/bin:$PATH"
flake="path:$repo_dir#$home_name"

case "$action" in
    switch)
        if command -v home-manager >/dev/null 2>&1; then
            exec home-manager switch "${lock_args[@]}" --flake "$flake"
        fi

        activation_package=$(nix build --no-link --print-out-paths "${lock_args[@]}" \
            "path:$repo_dir#homeConfigurations.$home_name.activationPackage")
        exec "$activation_package/activate"
        ;;
    build)
        exec home-manager build "${lock_args[@]}" --flake "$flake"
        ;;
    expire)
        timestamp=$(nix eval --raw "${lock_args[@]}" \
            "path:$repo_dir#homeConfigurations.$home_name.config.services.home-manager.autoExpire.timestamp")
        exec home-manager expire-generations "$timestamp"
        ;;
    boot|test)
        echo "$action is only available for the pang14 NixOS configuration" >&2
        exit 2
        ;;
esac
