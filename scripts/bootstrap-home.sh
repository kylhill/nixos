#!/usr/bin/env bash
set -Eeuo pipefail

REPO="${NIXOS_REPO:-https://git.tacomafia.net/kylhill/nixos.git}"
REPO_DIR="$HOME/nixos"
HM_CONFIG=wsl
EXPECTED_USER=kyleh
EXPECTED_HOME=/home/kyleh

log() {
    printf '\n==> %s\n' "$*"
}

die() {
    printf '\nERROR: %s\n' "$*" >&2
    exit 1
}

[[ $# == 0 ]] || die "This script does not accept arguments."

# ---------------------------------------------------------------------------
# Sanity checks
# ---------------------------------------------------------------------------

[[ "$(uname -s)" == "Linux" ]] ||
    die "This script must be run inside Linux/WSL."

[[ $EUID != 0 ]] || die "Run this script as $EXPECTED_USER, not as root."

BOOTSTRAP_USER=$(id -un)
[[ $BOOTSTRAP_USER == "$EXPECTED_USER" ]] ||
    die "The WSL configuration requires user $EXPECTED_USER; current user is $BOOTSTRAP_USER."
[[ $HOME == "$EXPECTED_HOME" ]] ||
    die "The WSL configuration requires HOME=$EXPECTED_HOME; current HOME is $HOME."

grep -qi microsoft /proc/sys/kernel/osrelease ||
    die "This script must be run inside WSL."

[[ $(uname -m) == x86_64 ]] ||
    die "The WSL configuration requires x86_64; current architecture is $(uname -m)."

if [[ "$(ps -p 1 -o comm=)" != "systemd" ]]; then
    cat >&2 <<'EOF'

ERROR: systemd is not running in this WSL distribution.

Add the following to /etc/wsl.conf, preserving any existing settings:

    [boot]
    systemd=true

EOF

    if [[ -n ${WSL_DISTRO_NAME:-} ]]; then
        printf 'Then run this from PowerShell:\n\n    wsl.exe --terminate "%s"\n' \
            "$WSL_DISTRO_NAME" >&2
    else
        cat >&2 <<'EOF'
Then run this from PowerShell:

    wsl.exe --shutdown
EOF
    fi

    echo "Start the distribution again and rerun this script." >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Minimal Ubuntu prerequisites
# ---------------------------------------------------------------------------

log "Installing Ubuntu prerequisites"

sudo apt-get update
sudo apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    git \
    less \
    nix-bin \
    nix-setup-systemd \
    openssh-client

sudo usermod --append --groups nix-users "$BOOTSTRAP_USER"

# Ubuntu's package installation can leave these pre-existing Nix state
# directories at 0755, preventing users from creating their profile and GC-root
# directories during the first Home Manager activation. Reapply the package's
# tmpfiles rules, which set both per-user parent directories to 01777.
sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/nix-daemon.conf

# Ubuntu enables and starts both units even though a running daemon prevents
# systemd from also listening on its socket. Use the always-on service mode.
sudo systemctl disable --now nix-daemon.socket
sudo systemctl enable --now nix-daemon.service

command -v nix >/dev/null 2>&1 ||
    die "Nix installation completed but nix is unavailable."

# ---------------------------------------------------------------------------
# Enable flakes
# ---------------------------------------------------------------------------

# Enable flakes only for bootstrap; apply.sh supplies the same settings later.
export NIX_CONFIG="${NIX_CONFIG:-}"$'\nextra-experimental-features = nix-command flakes'

# ---------------------------------------------------------------------------
# Clone configuration repository
# ---------------------------------------------------------------------------

if [[ -d "$REPO_DIR/.git" ]]; then
    log "NixOS repository already exists at $REPO_DIR"
elif [[ -e $REPO_DIR ]]; then
    die "$REPO_DIR already exists but is not a Git repository; move it before continuing."
else
    log "Cloning $REPO"

    mkdir -p "$(dirname "$REPO_DIR")"
    env -u SSH_AUTH_SOCK GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/bin/false GCM_INTERACTIVE=never \
        git -c credential.interactive=false clone "$REPO" "$REPO_DIR"
    git -C "$REPO_DIR" remote set-url --push origin ssh://git@git.tacomafia.net:2222/kylhill/nixos.git
fi

if [[ ! -d "$HOME/dotfiles/.git" ]]; then
    [[ ! -e "$HOME/dotfiles" ]] || die "$HOME/dotfiles exists but is not a Git checkout."
    log "Cloning dotfiles over HTTPS"
    env -u SSH_AUTH_SOCK GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/bin/false GCM_INTERACTIVE=never \
        git -c credential.interactive=false clone https://git.tacomafia.net/kylhill/dotfiles.git "$HOME/dotfiles" ||
        die "Set up the existing scoped HTTPS credential in WSL or place an authorized checkout at $HOME/dotfiles, then rerun bootstrap."
    git -C "$HOME/dotfiles" remote set-url --push origin ssh://git@git.tacomafia.net:2222/kylhill/dotfiles.git
fi

# ---------------------------------------------------------------------------
# Home Manager
# ---------------------------------------------------------------------------

log "Activating Home Manager configuration: $HM_CONFIG"

cd "$REPO_DIR"

configured_home=$(sudo -u "$BOOTSTRAP_USER" env HOME="$HOME" NIX_CONFIG="$NIX_CONFIG" \
    nix eval --no-update-lock-file --raw \
    "path:$REPO_DIR#homeConfigurations.${HM_CONFIG}.config.home.homeDirectory") ||
    die "Repository does not expose a usable homeConfigurations.$HM_CONFIG target."
[[ $configured_home == "$EXPECTED_HOME" ]] ||
    die "homeConfigurations.$HM_CONFIG targets $configured_home, expected $EXPECTED_HOME."

activation_env=(
    "HOME=$HOME"
    "XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$UID}"
    "DBUS_SESSION_BUS_ADDRESS=${DBUS_SESSION_BUS_ADDRESS:-unix:path=/run/user/$UID/bus}"
)

sudo -u "$BOOTSTRAP_USER" env NIX_CONFIG="$NIX_CONFIG" "${activation_env[@]}" ./apply.sh switch

if [[ -e $HOME/.ssh/id_ed25519 ]]; then
    log "A private key from an earlier WSL bootstrap remains at ~/.ssh/id_ed25519. Verify the Windows agent key, then remove this legacy file."
fi

log "Bootstrap complete"

echo
echo "Configuration: $REPO_DIR#$HM_CONFIG"
echo
echo "Future updates:"
echo '    Run windows/update.ps1 from the WSL checkout in elevated PowerShell.'
