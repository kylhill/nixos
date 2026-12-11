# NixOS infrastructure

Flake-based NixOS and Home Manager configuration for the System76 Pangolin 14
(`pang14`). The module and inventory layout is designed to accommodate future
desktop, server, VPS, NAS, and router hosts without copying whole host
configurations or imposing laptop policy on every machine.

The flake exposes `nixosConfigurations.pang14`. Home Manager is integrated into
that system configuration, so system and user changes activate together.

For hosts not yet represented here, Ansible and dotfiles remain authoritative.
On `pang14`, Home Manager owns the user environment and editor configuration.

## Repository map

- `flake.nix` pins dependencies and constructs the NixOS hosts in
  `lib/inventory.nix` and standalone homes in `lib/home-inventory.nix`.
- `hosts/pang14/` selects capabilities and owns hardware, boot, storage, and
  host-specific policy.
- `modules/nixos/` contains reusable system capabilities and roles.
- `modules/home/kyleh/` contains portable Home Manager capabilities.
- `lib/inventory.nix` contains stable, non-secret host, user, network, and shared package data.
- `secrets/` contains only sops-encrypted values; `.sops.yaml` declares the age
  recipient policy. Private age identities remain outside the repository.

The `pang14` laptop intentionally uses an unencrypted ZFS pool and an
unencrypted swap partition. Data-at-rest encryption is not part of this host's
storage policy.

Contributor and coding-agent constraints live in [AGENTS.md](AGENTS.md). That
file intentionally does not duplicate the operator procedures below.

## Home Manager composition

System administration tools on `pang14` are declared in
[admin-tools.nix](modules/nixos/admin-tools.nix). On standalone Ubuntu hosts,
system administration tools remain Ubuntu/Ansible-owned.

[default.nix](modules/home/kyleh/default.nix) composes the common CLI profile.
It accepts `homeIdentity` (`fullName`, `email`), `networkHosts`
(connection names and ports), and the pinned `inputs` as module arguments.
Shared home modules do not depend on NixOS's `osConfig`.

[ubuntu.nix](modules/home/kyleh/ubuntu.nix) defines the standalone Ubuntu
boundary: selected programs retain Home Manager configuration while using
host-provided executables (`package = null`). It also owns locale and desktop
integration differences. Integrated Home Manager inherits the system locale
package natively. Shell completion for system service management comes from
the host's system profile.

[development.nix](modules/home/kyleh/development.nix),
[ai.nix](modules/home/kyleh/ai.nix), and
[workstation.nix](modules/home/kyleh/workstation.nix) compose optional capabilities.
Their imports, options, and package declarations are the source of truth for
what each profile includes.

NixOS and all homes default to the locked stable `nixpkgs` package set.
Integrated Home Manager shares the system package set through `useGlobalPkgs`.
Modules select freshness exceptions explicitly through `unstablePkgs`; consult
their declarations rather than maintaining a separate exception list here.
Input sources and release branches are declared in [flake.nix](flake.nix), with
exact revisions in [flake.lock](flake.lock). External module imports live with
the capabilities that use them.

Renovate policy is local to this repository in [renovate.json](renovate.json).
Validate substantial policy changes manually with
`renovate-config-validator --strict --no-global renovate.json` using the central
bot image. Branch concurrency inherits the unlimited PR limit.
`test.sh` checks that Nixpkgs, Home Manager and Nixvim release references match.

`pull-request.yml` runs repository validation through `./test.sh --ci`;
superseded PR runs are
cancelled. Dependency updates run from infra's central Maintenance workflow;
this repository has no scheduled maintenance or validation workflow.

The repository-validation job keeps `/nix` and its database job-local. They mount only
`/opt/cache/nix:/opt/cache/nix` and use `scripts/ci/with-nix-cache.sh` to share
compressed binary archives with the infra repository under `binary-v1/YYYY-MM`.
The helper trusts only this runner-local cache, retaining upstream signature
checks. Because that trust bypasses signatures, any job that can mount the
volume can poison it. The existing same-repository PR restriction defines the
write boundary. It realizes the development shell once into a profile, copies
its closure into the current month, and runs validation in that profile. Publication
failures warn; build and validation failures fail CI.

The current and previous UTC months are retained, and the helper removes older
generations at startup. The capacity-one runner needs no locking.
Retention bounds months, not bytes. No runner apply is needed.

`./test.sh --ci` also runs disposable cache fixtures. For focused local checks,
run `./test.sh --sandbox --lint` and `bash tests/test-ci-cache.sh`. No real cache,
credentials, full system/home builds, or activation is used by these fixtures.

Distribution release transitions are manual: update all three release branches
in `flake.nix` together, then use `./update.sh` and the documented validation
loop. Renovate still refreshes `flake.lock` within the configured branches.

On `pang14`, `modules/nixos/user-kyleh.nix` adapts the system inventory into
Home Manager's identity/network arguments and selects the common profile.
Integrated Home Manager inherits `home.username` and `home.homeDirectory`
natively from the NixOS user account.
The host sets `home.stateVersion` and explicitly selects development tools; the
GNOME system role selects the workstation profile. Git is installed in the home
environment rather than relying on its presence in system packages. Account
creation, groups, authorized keys, and SSH secret provisioning remain system
responsibilities.

Standalone Ubuntu profiles are listed in
[lib/home-inventory.nix](lib/home-inventory.nix), with capability composition in
[homes/](homes/). These declarations own architecture and profile differences.
MCP servers are project-scoped; service configuration and encrypted credentials
belong to the repository that uses them. Ubuntu's account, groups, sudo policy,
authorized keys, Nix bootstrap, and systemd linger remain Ansible-owned.

The standalone flake constructor initializes `home.username` from the shared
user inventory and `home.homeDirectory` and `home.stateVersion` from the home
inventory. Ansible installs native packages and recovery tools, provisions
accounts and infrastructure credentials, and runs seven-day Home Manager
generation expiry before collecting unreachable paths from the shared Nix store.
WSL retains its weekly user timer and native NixOS uses system garbage collection.

Gateway, OCI, Syntax, and WSL use APT's Git, `less`, Bash completions, and SSH
client. Gateway and OCI use APT's Vim Tiny, including with sudo's preserved
editor variables. Syntax uses Nixvim. Home Manager owns the shell, editor
preferences, SSH client policy, interactive tools, personal credentials,
`~/.hushlogin`, and selected user services. Ansible owns database client
profiles and system-wide terminfo on the servers.

On Syntax, Gateway, and OCI, the Ansible Nix role activates Home Manager
during bootstrap and regular provisioning. The `nix_home` and `update` tags
can also select activation. To activate it directly as the operator:

```bash
cd ~/nixos
./apply.sh switch
```

The script builds the activation package directly when Home Manager is absent.
Standalone build, switch, and expiry use committed inputs with
`--no-update-lock-file`. Use `./update.sh` or Renovate for input updates.

Before the first activation, review any conflicting files Home Manager
reports. Move reviewed stock startup files and any existing regular
`~/.hushlogin` into a private backup directory as the operator, then retry.
Leave an existing Home Manager symlink in place.

### Windows and WSL maintenance

The WSL user's `~/nixos` and `~/dotfiles` checkouts own both configurations.
Home Manager reads `~/nixos`. Native Windows SSH uses the portable
`~/dotfiles/ssh/config` and the Windows drop-in and administrator public key
in `~/nixos/windows`. Windows accesses those files through WSL filesystem
interop. Git runs inside WSL.

Run routine maintenance from an elevated PowerShell prompt as the Windows
user who owns the OpenSSH configuration:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
Set-Location (wsl.exe --distribution Ubuntu --user kyleh --cd '~' --exec wslpath -aw ./nixos)
./windows/update.ps1
```

Replace `Ubuntu` in the path lookup and pass `-Distro NAME` to the updater
if your Ubuntu distribution has a different name. The WSL Home Manager
profile targets the `kyleh` user.

The updater runs WinGet upgrades, the WSL runtime update, and Ubuntu
`apt-get full-upgrade`. It independently fetches both repositories over HTTPS
and fast-forwards their checked-out tracking branches. If either checkout
fails, it skips both configuration steps and reports the failures together.
After both checkouts succeed, `./apply.sh switch` runs as the Linux user and
the refreshed Windows provisioner validates and installs the native SSH
configuration. Failure in one configuration step leaves the other eligible
to run. Routine maintenance uses committed flake inputs without rerunning
bootstrap or loading SSH keys.

#### Checkout and HTTPS prerequisites

Verify both HTTPS remotes as the normal user in the selected WSL distribution.
This uses WSL's configured credential helper with prompts disabled:

```bash
for repo in nixos dotfiles; do
    env -u SSH_AUTH_SOCK GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=/bin/false GCM_INTERACTIVE=never \
        git -c credential.interactive=false ls-remote "https://git.tacomafia.net/kylhill/$repo.git" HEAD || break
done
```

The private dotfiles repository requires a read credential in a helper
accessible from WSL. Reuse the existing scoped Forgejo HTTPS credential if it
covers the repository. Ansible's credentials on managed servers are separate.

For an existing installation, inspect the WSL and old Windows checkouts for
local changes before moving to the canonical layout. Keep old checkouts
until their branches and uncommitted work are accounted for. If a WSL
checkout fetches over SSH, set its existing SSH push URL separately and
switch its fetch URL to HTTPS. For the usual dotfiles origin:

```bash
git -C ~/dotfiles remote set-url --push origin ssh://git@git.tacomafia.net:2222/kylhill/dotfiles.git
git -C ~/dotfiles remote set-url origin https://git.tacomafia.net/kylhill/dotfiles.git
```

Clone any missing checkout over HTTPS inside WSL after verifying the helper.
Use the same fetch and push arrangement for NixOS. Run `git pull --ff-only`
once from the clean WSL NixOS checkout to get the unified updater. The updater
stops on dirty, ahead, or divergent checkouts so local work can be reconciled
first. After a failed run, fix the reported step and rerun the updater. To
retry just Windows SSH after both repositories are current, run
`./windows/provision-ssh-config.ps1` from the canonical checkout.

### Fresh Windows and WSL bootstrap

On a fresh installation, use a temporary copy of this repository on the
Windows filesystem until WSL is available. Run bootstrap from elevated PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
./windows/bootstrap.ps1
```

If bootstrap just installed WSL, restart if prompted and launch Ubuntu to
create `kyleh`. Make the scoped HTTPS credential available to WSL Git or
place an authorized HTTPS-tracking checkout in `~/dotfiles` before rerunning
bootstrap. Bootstrap installs Linux prerequisites, populates missing canonical
checkouts, activates Home Manager, and refreshes Windows SSH from those
checkouts. Keep the temporary copy until bootstrap finishes.

When `-Profile` is omitted, the script prompts for `Home` or `Work`. For an
unattended or repeatable invocation, select it explicitly:

```powershell
.\windows\bootstrap.ps1 -Profile Home
.\windows\bootstrap.ps1 -Profile Work
.\windows\bootstrap.ps1 -Profile Home -Verify
.\windows\bootstrap.ps1 -Profile Home -WindowsOnly -Verify
.\windows\verify.ps1 -Scope Configuration
.\windows\verify.ps1 -Scope Packages -Profile Home
.\windows\verify.ps1 -Profile Work
```

The top-level script applies the shared native state in
`windows/configuration.winget`, the applications in
`windows/packages-common.winget`, and the selected `packages-home.winget` or
`packages-work.winget`. These manifests are the source of truth for application
selection. Package profiles are additive: selecting a
different profile later does not uninstall packages installed by an earlier
profile.

`-Verify` tests all three applied manifests after Windows configuration and before
WSL setup. `-WindowsOnly` skips WSL setup and the Windows SSH config refresh from WSL. For verification without applying
configuration, enabling WinGet configuration, provisioning SSH, or running WSL,
use `windows/verify.ps1`. Its `-Scope` selects `Configuration`, `Packages`, or
`All` (the default). Package verification requires `-Profile Home` or `Work`;
a configuration-only test does not require a profile. Both scripts report elapsed
time per manifest.

Bootstrap leaves the WSL runtime version alone; use `windows/update.ps1` for
updates. `bootstrap-wsl.ps1` owns WSL installation and the Linux bootstrap
handoff. Running it directly follows the same fresh-install pause and mounted
script invocation as the top-level bootstrap; `-Distro NAME` selects a different
WSL distribution name.
Windows Terminal replaces `settings.json` with the declared settings and
profiles, removing existing entries outside this repository's configuration.
Its first edit keeps a `settings.json.pre-dsc.bak` copy of the prior file.

The script then sets up Ubuntu WSL2 and runs `scripts/bootstrap-home.sh` inside Ubuntu. On a
fresh install it stops after installing WSL: reboot if requested, launch Ubuntu
once to create the `kyleh` Linux user, then rerun the same command. It is safe
to rerun after a partial install. The Linux bootstrap installs Git, `less`,
and `openssh-client` inside Ubuntu and clones this public repository there.
On an existing WSL client, run `sudo apt-get install git less openssh-client`
before switching to the shared headless profile. The bootstrap requires an
x86_64 WSL client and selects `homeConfigurations.wsl`, installs Ubuntu's `nix-bin` and
`nix-setup-systemd` packages, validates the flake target, and activates the
Home Manager generation from the repository's locked inputs. If systemd is not
running, it stops with the required `/etc/wsl.conf` and PowerShell restart
instructions. Flakes are enabled for the bootstrap process through `NIX_CONFIG`,
which is explicitly passed to the refreshed user processes; bootstrap does not
write a user `nix.conf`. Later, `apply.sh` supplies the required feature settings.

Before the first Home Manager activation on a fresh WSL account, save the
Ubuntu skeleton files from the Ubuntu shell:

```bash
backup=$(mktemp -d "$HOME/.pre-home-manager.XXXXXXXX") &&
    mv -- "$HOME/.bashrc" "$HOME/.profile" "$backup/"
```

On an existing account, review the files named in Home Manager's collision
report and save any customizations before moving them. Rerun the same
PowerShell bootstrap command after clearing the conflicts. Home Manager
checks for conflicts on every activation.

The DSC documents own native Windows packages, policies, fonts, and Terminal
settings. Registry state is grouped into separate machine-wide and current-user
script resources to avoid the per-resource startup cost of evaluating every
value independently; each desired value remains an individually documented
entry and only mismatches are written. The Windows (dark) theme and No Sounds
scheme are initialized once per user; later changes in Windows Settings are not
reset by another configuration run. No full Windows apply has been run from
this Linux checkout. Test the
configuration on one Windows 11 Pro machine before rolling it out to the other
two. Supported-policy gaps are intentional: Settings Agent and File Explorer
AI Actions have no verified Pro policy here; neither has an undocumented
registry workaround. Edge Secure Network, Office surveys/feedback controls,
taskbar End Task, and some shell/lock-screen promotions are not forced until
a current supported mechanism is verified for this baseline. Some Edge for
Business policies only affect applicable work profiles. Application selection
and installation exceptions belong in the package manifests.

Windows SSH provisioning stages the portable config, the Windows drop-in,
and the administrator public-key selector. Native `ssh.exe -G` checks the
candidate with user drop-ins in their normal order. If a replacement fails,
the provisioner restores earlier replacements. User-managed drop-ins and
known-hosts files stay in place.

Bootstrap prompts for an optional SOPS age key without echo. It uses a
restricted temporary directory to load the existing private key into the
Windows OpenSSH agent, then removes the temporary key file. Apply
`windows/configuration.winget` first when provisioning the agent separately.
Windows and WSL select the administrator identity by public key. WSL's
`wsl2-ssh-agent` user service bridges the Windows agent via `SSH_AUTH_SOCK`.
Check `ssh-add -l` from PowerShell and WSL. Remove a legacy
`~/.ssh/id_ed25519` on WSL after confirming the Windows agent contains the key.

Windows, WSL and Pang14 forward automatically only to Syntax, Gateway, and
OCI, including their configured DNS names and IP addresses. Managed hosts can
authenticate using an available agent. Use `ssh -A -S none <host>` for an
explicit forwarding session.

On WSL, `./apply.sh switch` always selects the generic `wsl` home rather than
the Windows-derived hostname. Update locked inputs separately with
`./update.sh` (or `./update.sh INPUT` for a selected input); ordinary bootstrap
and activation do not update them.

Moving tools from Ansible's latest-release installers to Nix also moves their
updates to the inputs locked by this flake. `pang14` continues to activate Home
Manager through NixOS.

Gateway and OCI retain the `SSH_AUTH_SOCK` supplied by SSH when a client
forwards an agent. Syntax forwards its selected agent to the trusted hosts in
the shared SSH configuration, including Gateway and OCI. Authentication still
requires an identity accepted by the destination; no agent is started or socket
selected on Gateway or OCI.

### Syntax SSH agent selection in persistent tmux

Interactive Bash logins that open tmux attach to session `0` and set
`SSH_AUTH_SOCK` to `$XDG_RUNTIME_DIR/ssh-agent-interactive.sock`. A short-lived
attachment wrapper checks the incoming SSH agent with a bounded query and
atomically points the symlink at that socket. An empty agent is reachable and
is selected. A missing, stale, or unresponsive agent selects
`$XDG_RUNTIME_DIR/ssh-agent.socket`, the Home Manager user agent. Console
logins that attach to tmux also select the local agent. Noninteractive Bash
logins use the local path.

The latest attachment to select an agent owns the symlink. When that client
detaches or exits, the wrapper restores the local path. An older client can
remain attached, and its exit cannot change a newer selection. New connections
from existing applications that already use the stable path follow the new
target. A connection already open to an agent keeps using that connection.

After a network failure, cleanup can be delayed until SSH detects the loss
and the wrapper or tmux client exits. If the wrapper is killed with SIGKILL
or otherwise cannot run cleanup, the symlink can still point at the old
forwarding socket, even after sshd removes it. The next managed attachment
replaces it. The symlink itself has no failover mechanism. A direct
`tmux attach` bypasses agent selection. Reconnect through a normal interactive
login to select again, or point an individual command at the local socket
while waiting for cleanup.

Interactive Bash shells outside tmux, including VS Code Remote SSH terminals
and `TERM=dumb` logins, keep an inherited agent if it answers. If the socket
is missing or unresponsive, Bash tries the stable tmux socket and then the
local agent. This check runs at startup and leaves tmux attachment ownership
alone. In an open shell with a stale socket, reselect it from the checkout with
`export SSH_AUTH_SOCK="$(bash ~/nixos/scripts/syntax-tmux-attach.sh --shell-socket)"`.

The user systemd environment and the `do-updates` Ansible alias use the
local socket. The provisioned `IdentityFile` and `IdentitiesOnly` settings
still control which identities SSH offers. A forwarded personal key does
not become an allowed identity for an administrator-only host. Automatic
onward forwarding remains disabled on Syntax. For an explicit administrator
forwarding session, use `ssh -A -S none <host>`. To use the local agent for
that session, prefix the command with
`SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent.socket"` and load the provisioned
administrator identity into that agent if needed.

#### Migrating an already-running tmux server

Perform this once for a server started with the old configuration. Initialize
the selector to the local socket before changing the server environment.
Run the following in Bash before opening a login that uses the new wrapper.

```bash
(
  set -euo pipefail
  runtime=${XDG_RUNTIME_DIR:?}
  scratch=$(mktemp -d "$runtime/.ssh-agent-migration.XXXXXXXX")
  trap 'rm -rf -- "$scratch"' EXIT
  ln -s -- "$runtime/ssh-agent.socket" "$scratch/selector"
  mv -Tf -- "$scratch/selector" "$runtime/ssh-agent-interactive.sock"
  tmux set-environment -g SSH_AUTH_SOCK "$runtime/ssh-agent-interactive.sock"
  tmux set-environment -gu SSH_AGENT_PID
  tmux set-hook -gu client-attached
  tmux set-hook -gu after-new-session
  tmux set-option -g update-environment 'DISPLAY KRB5CCNAME MSYSTEM SSH_ASKPASS SSH_CONNECTION WAYLAND_DISPLAY WINDOWID XAUTHORITY XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE'
  tmux list-sessions -F '#{session_id}' | while IFS= read -r session; do
    tmux set-environment -t "$session" -u SSH_AUTH_SOCK
    tmux set-environment -t "$session" -u SSH_AGENT_PID
  done
)
```

In each existing shell that should follow interactive selection, run
`export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent-interactive.sock"`.
Already-running applications that inherited the old path need to be
relaunched from the updated environment when convenient. Keep active
workloads running if they still need the local agent.

#### Checking the selected agent

In a pane, inspect `printf '%s\n' "$SSH_AUTH_SOCK"`,
`readlink "$XDG_RUNTIME_DIR/ssh-agent-interactive.sock"`, and `ssh-add -l`.
The last command distinguishes an empty agent from a connection error.
Verify automation separately with `systemctl --user show-environment |
grep '^SSH_AUTH_SOCK='`. It should show the local socket.

Run `bash tests/test-syntax-agent.sh` for the isolated lifecycle fixtures.
For end-to-end checks, log in from Windows, WSL, and native Linux with
`ssh -A -S none syntax`, then repeat with `ssh -a -S none syntax`. Compare
the selected sockets and test from an already-open pane and from a new
window and split. Use `ssh -S none` for onward authentication probes too.
An existing multiplexed connection can retain its original authentication
and forwarding context. With two overlapping logins, disconnect the
older client first and check that the newer agent stays selected. Detach
or drop the newer transport and check for local fallback after SSH detects
the disconnect.

### SSH key provisioning

`secrets/home.yaml` contains the shared encrypted SSH private/public key pair.
Syntax and pang14 provision it declaratively at `~/.ssh/id_ed25519` (mode `0600`)
and `~/.ssh/id_ed25519.pub` (mode `0644`). Windows bootstrap loads the key into
the Windows OpenSSH agent; WSL uses that agent through a socket bridge. OCI and
Gateway use a public-key selector for authentication with an available agent.
Automatic forwarding is enabled only from workstations to Syntax, Gateway,
and OCI.

`secrets/syntax.yaml` contains the encrypted Ubiquiti key pair and has only the
operator age recipient. Syntax alone provisions `~/.ssh/ubnt-20220508` (mode
`0600`) and `~/.ssh/ubnt-20220508.pub` (mode `0644`); pang14, OCI, gateway, and WSL
do not. The existing network-device SSH configuration continues to use that path.

Syntax uses Home Manager's `sops-nix` user service at login and activation.
Ansible provisions Syntax's operator age identity at
`~/.config/sops/age/keys.txt` with mode `0600`. Windows bootstrap prompts for an
operator age identity and discards it after loading the agent. Pang14 keeps
system-level provisioning, using its existing `/var/lib/sops-nix/key.txt`
identity and user-owned secret files. Both recipients
are declared in `.sops.yaml`; private age identities stay outside the repository
and are not bootstrapped from the SSH key being provisioned.

Before activation, preserve any different existing key pair outside these
managed paths: SOPS replaces the paths with symlinks to runtime secrets.
Home Manager owns the key pairs on Syntax. Ansible owns the age identity,
account setup, authorized keys, and systemd linger. Linger keeps Syntax's user
services available without an interactive login. The Syntax Bash profile
provides `do-updates` as an alias for `~/infra/update.sh`.


## Development environment

With direnv's shell hook installed:

```bash
cd ~/nixos
direnv allow    # once, if needed
codex
```

`.envrc` contains only `use flake`. Without direnv, enter `nix develop` once
before launching Codex. The default development shell supplies repository
development and operator tools; its package declarations in
[flake.nix](flake.nix) are authoritative. Use tools directly from `PATH`;
routinely missing tools belong in this shell. Outputs cover architectures in
both inventories.

Git must already be available from Ubuntu or the user's Home Manager profile;
the development shell does not install it.
Nix remains host-provided and talks to the multi-user daemon. The supported
Ubuntu baseline is 26.04 LTS, with `nix-bin` and `nix-setup-systemd` installed.
Enable `nix-command` and `flakes` on the host for direct flake commands;
the test runner enables them for its own invocations.

### Codex services

The AI profile owns `~/.local/bin/codex` and the `codex-app-server` user
service on Syntax and Pang14. Both use the Nix-managed package. The shared server runs
in the foreground with `app-server --listen unix:// --remote-control`, serving
local terminal clients and remote control from the same process.
Systemd restarts it after exit; Home Manager restarts changed units when
switching generations, so a Codex package upgrade also upgrades the running
shared server. This interrupts active
Codex turns; finish work before switching.

On Syntax, apply with `./apply.sh switch` (the argument has no leading `--`).
Pang14 uses the same command through its NixOS integration. After switching:

```bash
systemctl --user status codex-app-server
journalctl --user -u codex-app-server -n 50
codex app-server daemon version
```

Manage the shared server with `systemctl --user restart codex-app-server`; do not use
daemon bootstrap or daemon update to create a second owner.

The service uses the same `CODEX_HOME` as interactive Codex and includes
the Home Manager profile and host tools on `PATH`. An explicit `UMask=0077`
keeps temporary socket directories private even when the user manager inherits
a group-writable umask; Codex rejects group-writable socket parents.

Sign in with `codex login` if needed. Use `codex remote-control pair` when a
manual pairing code is needed. Syntax's Ansible-managed linger keeps the service
running without a login; Pang14 starts the service with its user manager.
Authentication, pairing, and connectivity remain runtime state, not Nix configuration.

Background services do not inherit a terminal's direnv environment. Projects
with development-shell-only MCP tools must load that environment explicitly
in their MCP launch command, as infra does with `direnv exec`.

### Codex permissions and cache

On Ubuntu, [ai.nix](modules/home/kyleh/ai.nix) wraps Codex's public `bin/codex`
entrypoint and puts the host's `/usr/bin/bwrap` first on `PATH`. This preserves
Ubuntu's Bubblewrap integration without depending on nixpkgs' private wrapper
filenames, which can change between input updates.

Trusted project configuration in `.codex/config.toml` selects
`nixos-development`, extending `:workspace` with network access and an explicit
allow entry for `/nix/var/nix/daemon-socket/socket`. Sandboxing stays enabled;
`/nix` is not generally writable.

Codex's shell environment policy inherits the development environment and sets
`NIX_CACHE_HOME=/tmp/nixos-codex-nix-cache` and `NIX_REMOTE=daemon`.
It leaves `XDG_CACHE_HOME` unchanged; ordinary development-shell processes keep
the user's normal cache.

From the repository in an ordinary terminal, diagnose the selected profile
without building a closure:

```bash
codex sandbox -- nix --store daemon store info --json
codex sandbox -- ./test.sh --sandbox --home gateway
```

Use `-P nixos-development` to select the profile explicitly. If an existing
session retains an older policy, start a new `codex` session. Do not change
daemon socket permissions, Nix trusted users, or disable sandboxing.
See the [Codex configuration reference](https://learn.chatgpt.com/docs/config-file/config-reference).

## Normal operation

Run lightweight validation on Syntax or another development host. Full builds
and activation on `pang14` are operator steps, not agent actions. Review each
stage before proceeding.

### 1. Inspect and run lightweight checks

Use the [nix-development skill](.agents/skills/nix-development/SKILL.md) to
select the validation loop and representative consumers for each change.
Run `./test.sh --sandbox SCOPE ...` inside Codex with an explicit scope.
Missing scope exits 2 before any checks; `--help` needs no scope. Ordinary scopes
use tools directly from `PATH` and evaluate `path:.`, including dirty and
untracked files, both inside and outside Codex. Dirty warnings are expected; do
not stage files to validate. `--sandbox` explicitly selects this direct loop and
excludes native checks. `--path` remains a compatibility flag with no argument;
all scopes already use `path:.`.

For reproducibility checks outside Codex, explicitly select `--native-checks`.
It builds the four small native lint derivations and any selected fixture suites
in one `nix build --keep-going` invocation, without host/home evaluation. It
excludes ordinary lint/full/CI, selected outputs and option scopes. Inside Codex,
use the explicit small `nix build` commands below when check wiring changes.

Multiple selected outputs share one `nix eval` through `lib.validation`, including
standalone/integrated homes, system assertions and development shells. Only
requested values are forced. A failed batch retries its members individually to retain detailed
diagnostics and collect independent failures. Single selections remain direct.

| Scope | Checks |
| --- | --- |
| `--lint` | Whitespace, shell syntax, Nixfmt, Statix, Deadnix and ShellCheck; no Nix invocation |
| `--fixtures SUITE` | Source checks and `runner`, `eval`, `apply`, `windows`, or `all` fixtures |
| `--home NAME` | Source checks and selected standalone home activation `drvPath` |
| `--integrated-home HOST USER` | Source checks and selected integrated home activation `drvPath`, without evaluating the system toplevel |
| `--system HOST` | Source checks and system assertions; fails with assertion messages, without a system build |
| `--dev SYSTEM` | Source checks and all development shell `drvPath`s for the architecture |
| `--option-home NAME OPTION` | Non-secret standalone home `config.OPTION` inspections, without source checks |
| `--option-integrated-home HOST USER OPTION` | Non-secret integrated home `OPTION` inspections, without source checks |
| `--option-system HOST OPTION` | Non-secret NixOS `config.OPTION` inspections, without source checks |
| `--full` | Source checks, all-system flake evaluation without builds, and every standalone home activation `drvPath` |
| `--ci` | Full validation and all fixture suites |
| `--native-checks` | Whitespace, shell syntax, native lint builds and any selected fixture builds; no host/home evaluation |

Home, integrated-home, system and development scopes are repeatable and
combinable. Fixture selection is repeatable, deduplicated, and combines with
selected scopes, lint, full evaluation, or native checks. Exclusive scopes cannot
combine with selected output scopes. Option inspections are repeatable and can
mix standalone-home, integrated-home and system options, but exclude completion
scopes and fixtures. One inspection prints its original JSON value; multiple
inspections share one evaluation and print a map keyed by their full option paths.
A failed inspection batch exits nonzero without partial JSON or completion checks.
Names and dotted option components must start with a letter or underscore and
contain only letters, digits, underscores or hyphens. Use option scopes only for
non-secret values: terminal output and logs are visible.

The runner collects independent failures. Failed source checks suppress output
evaluation; selected fixtures still run, and a fixture/output failure does not
suppress other fixtures. No scope builds or activates a home/system closure.
System assertions check configuration assumptions, not every service definition
or runtime state; inspect affected options/generated files as well.

During edits, inspect the changed option or generated file, or run the relevant
fixture suite directly. Run source checks and affected activation/assertion scopes
once at completion. Select consumers by tracing the changed module's imports;
cover distinct architectures and affected conditionals/integration paths, rather
than every host that imports it. The current home contexts are:

| Consumer | Distinct context |
| --- | --- |
| `gateway` | Basic headless standalone home on x86_64 Linux |
| `oci` | Headless standalone home on aarch64 Linux, with Docker tools |
| `syntax` | Headless home with development, AI, tmux and SOPS integration |
| `wsl` | Development home with Windows SSH-agent integration |
| `pang14/kyleh` | Integrated NixOS home with workstation configuration |

For example, a shared Git edit can iterate with `--option-home syntax
programs.git.enable`, then complete with selected home activation scopes covering
the affected contexts. A WSL-agent edit targets `wsl`; a Docker-tools edit targets
its consumers and relevant architecture differences. Reserve `--full` for
configuration composition/input changes or uncertain scope, and add fixtures with
`--ci` when the orchestration boundary also needs coverage. Changes confined to
check wiring or filtered check inputs need affected check derivations on supported architectures
and affected native checks; they do not need host/home evaluation.

```bash
# Iterate on the changed option, then batch the affected completion contexts.
./test.sh --sandbox --option-home syntax programs.git.enable \
  --option-home syntax home.homeDirectory
./test.sh --sandbox --home gateway --home oci --integrated-home pang14 kyleh
./test.sh --sandbox --option-system pang14 services.openssh.enable
./test.sh --sandbox --system pang14

# Script changes need no home/system evaluation.
./test.sh --sandbox --fixtures runner --fixtures eval
./test.sh --sandbox --fixtures apply
./test.sh --sandbox --fixtures windows
./test.sh --sandbox --fixtures all --dev x86_64-linux --dev aarch64-linux

# Shared composition and input updates.
./test.sh --sandbox --full
./test.sh --sandbox --ci
```

Documentation-only completion uses `git diff --check`,
`git diff --cached --check`, and referenced paths/commands. For skill metadata,
use the skill-creator validator when available. No Nix evaluation is required
solely for documentation changes.

`test.sh` orchestrates independently executable fixture suites. Runner/apply
fixtures use fake tools, isolated temporary directories, and no real builds or
activation. The `eval` suite runs real Nix against a minimal flake with no inputs;
it checks mixed selections, option-batch JSON, laziness and assertion-failure
fallback without repository host modules or any builds. Its temporary home,
configuration, cache and local store are isolated for native-check compatibility
and removed at exit; ordinary validation continues to reuse configured caches.
Windows fixtures own launcher checks (missing PowerShell, arguments, startup
isolation, exit status and cleanup), then use `pwsh -NoLogo -NoProfile`, parse every Windows
script, and mock WinGet/WSL for verification, bootstrap, and update ordering.
They exercise staged SSH installation and rollback using OpenSSH in a temporary
profile, and Git fast-forward behavior using a disposable upstream. The
PowerShell cache, config, and data are isolated. Native Windows OpenSSH,
credentials, DSC and WSL behavior remain workstation checks.
Run a suite directly during iteration:

```bash
bash tests/test-runner.sh
bash tests/test-eval.sh
bash tests/test-apply.sh
bash tests/test-windows.sh
```

The shell-file manifest in `tests/shell-files` is shared by direct syntax/lint,
native ShellCheck, and runner-fixture setup; add new shell scripts there. Native
checks use filtered source inputs: Nix linters receive Nix files, ShellCheck and
syntax checks receive the manifest's files. Runner fixtures receive only the
runner/update scripts, shell manifest and runner suite/helper. All nested suites
are stubbed uniformly, and unrelated manifest scripts are replaced with
syntax-valid stubs. Eval fixtures receive the runner, eval suite and minimal
fixture flake; apply fixtures receive their own script/helper; Windows fixtures
receive Windows files, their suite and launcher. Unrelated shell edits therefore preserve
the runner-fixture derivation while still receiving syntax and ShellCheck coverage.
Documentation-only edits therefore preserve check derivations. For check-input or
check-wiring changes, evaluate the affected checks on supported architectures and
build only the affected small checks for the current architecture. For example,
an evaluation-runner change uses:

```bash
./test.sh --sandbox --fixtures runner --fixtures eval
nix eval --json --no-update-lock-file path:.#checks \
  --apply 'checks: builtins.mapAttrs (_: systemChecks: {
    runner = systemChecks.runner-fixtures.drvPath;
    eval = systemChecks.eval-fixtures.drvPath;
  }) checks'
system=$(nix eval --impure --raw --expr builtins.currentSystem)
nix build --keep-going --no-link --no-update-lock-file \
  "path:.#checks.$system.runner-fixtures" "path:.#checks.$system.eval-fixtures"
```

Outside Codex, run the complete native lint set plus chosen fixtures with:

```bash
./test.sh --native-checks --fixtures runner
# All native lint and fixture checks:
./test.sh --native-checks --fixtures all
```

Ordinary `--ci` uses direct tools and fixtures. It does not additionally build
the same native checks; run the explicit native scope when their wiring changes
or reproducibility needs verification.

`nix flake check --no-build` evaluates check derivations without executing them.
Full `nix flake check` builds checks and is broader than the ordinary loop.
Selected home activation evaluations remain runner scopes, not native checks
that build home/system closures.

For options with quoted or unusual attribute keys, select a direct quoted Nix
installable with `--no-update-lock-file`. System assertions are also available
through `--option-system HOST assertions` for inspecting records; `--system`
checks their truth values and fails on false assertions.

Generated Home Manager files may have unrealized `source` paths, and
`config.home.file` keys may be absolute evaluated targets. First list the keys,
then realize only the selected source through its pure flake installable. Quote
the complete installable so the target-path attribute remains intact:

```bash
nix eval --json path:.#homeConfigurations.syntax.config.home.file \
  --apply builtins.attrNames
nix build --no-link --no-update-lock-file \
  'path:.#homeConfigurations.syntax.config.home.file."/home/kyleh/.config/tmux/tmux.conf".source'
nix eval --raw \
  'path:.#homeConfigurations.syntax.config.home.file."/home/kyleh/.config/tmux/tmux.conf".source'
```

Inspect the path printed by the final command. Run the required `test.sh` scope
as a separate command so a failed optional inspection cannot skip validation.
Avoid `builtins.getFlake` with `--expr` here; the direct installable stays pure,
honors `path:.`, and includes untracked files.

A successful evaluation does not establish runtime behavior. Report the scope
checked and any failures; if sandbox restrictions block a check, run the same
scope with `--path` outside Codex. Review the final diff before handoff.

### Review tools and closure analysis

Use the installed tools for non-building inspection:

| Tool | Useful work | Limits and trade-offs |
| --- | --- | --- |
| Nix CLI (provided by the host) | `path-info` for size/reference metadata, `why-depends` for dependency causes, `store diff-closures` for comparisons | Start with explicit store paths; runtime and derivation graphs answer different questions |
| `nvd` | Readable package/version and size deltas between two existing closures; `list` inventories one closure | Strong review tool; its Python runtime may already be shared with other tools |
| `nix-tree` | Interactive dependency browsing; `--dot` exports a graph for noninteractive analysis | Prefer Nix JSON/text for routine agent work; the TUI is mainly useful to operators |
| `nix-eval-jobs` | Bounded parallel evaluation of a selected derivation set, emitting JSON lines; optional cache-status checks | Useful for larger matrices, not automatically faster for one home; workers consume memory, and JSON can contain per-job errors |

For an existing realized closure, replace `ROOT`, `DEPENDENCY`, `OLD` and
`NEW` below with explicit `/nix/store/...` paths. A standalone home generation
is a valid root; do not assume `/run/current-system` exists on Ubuntu.

```bash
nix path-info --json --json-format 1 --closure-size ROOT
nix path-info --recursive --size --closure-size ROOT
nix why-depends ROOT DEPENDENCY
nvd --color never diff OLD NEW
nix-tree --dot ROOT
```

`closureSize` is the sum of NAR sizes for unique reachable store paths, not
filesystem allocation or compressed download size. Do not sum individual package
closure sizes: dependencies overlap. To estimate removal savings, compare the
union of retained runtime paths before/after; other generations and GC roots can
still keep those paths alive. A `.drv` graph describes build dependencies and
does not measure the resulting runtime closure.

For an unbuilt output, first evaluate its exact `outPath` with the locked flake.
If that path and all its references are in a binary cache, metadata can provide a
cache-backed runtime-size estimate without downloading package contents:

```bash
nix path-info --store https://cache.nixos.org --json --json-format 1 --closure-size ROOT
```

This query uses network access. Report the cache and exact path.
An uncached custom home/system output has no such metadata: inspect its selected
packages and derivation inputs, and label the result structural or incomplete.
Do not build a home/system closure to fill that gap. Likewise, a development
shell's `drvPath` or output alone is not the runtime union of its tools.

For larger evaluation reviews, `nix-eval-jobs --workers 2 --no-instantiate`
can evaluate a deliberately selected attribute set of derivations. Use its
`--select` option to map home configurations to activation packages; never
blindly recurse through all flake outputs. Inspect JSON error entries as well as
exit status. `--check-cache-status` adds availability information, not byte sizes.
Keep ordinary single-home checks on the existing test runner.

Upstream references: [nix-tree](https://github.com/utdemir/nix-tree),
[nix-eval-jobs](https://github.com/NixOS/nix-eval-jobs).

### 2. Build on `pang14` without activating

`apply.sh` detects the short hostname and WSL. On the `pang14` NixOS host it
runs the selected `nixos-rebuild` action. On WSL it selects the standalone
`homeConfigurations.wsl` home even when the hostname is `pang14`. Other hosts
select the standalone home matching their hostname. Standalone homes support
`build` and `switch`, but not the NixOS-only `boot` and `test` actions.

Run the remaining stages on `pang14`, where the system closure is expected to
be cached. A build catches package, module, and activation-script failures but
does not change the running or boot-default configuration:

```bash
./apply.sh build
```

### 3. Temporarily activate and verify

`test` activates the candidate for the running system without making it the
boot default:

```bash
./apply.sh test
```

Exercise the behavior affected by the change before promoting it.

For `pang14` networking, verify Home VPN and OCI VPN **one at a time**.
With each connected, `resolvectl status` should list `~.` and its DNS server
(`192.168.6.1` or `10.60.60.1`) on the tunnel and no competing uplink DNS
servers. Use `resolvectl query --type=AAAA example.org` to check IPv6 record
lookup through that server; disconnect and confirm ordinary uplink DNS resumes.
Check Firefox's `about:policies` for the disabled, locked `DNSOverHTTPS` policy.
Verify `.local` lookup with `getent hosts` and printer discovery with
`lpstat -e`; Avahi still provides DNS-SD for CUPS. Compare the connected Wi-Fi
MAC (`nmcli -f GENERAL.HWADDR device show <interface>`) against the home DHCP
reservation and confirm it is different but repeatable on another SSID.

### 4. Promote to the boot default

Only after the temporary activation and runtime checks pass, review and commit
the candidate so the boot-default generation corresponds to a durable source
revision. Then activate that revision and make it the default for the next
boot:

```bash
git status --short
git diff
# Stage only the reviewed files and commit them.
git commit
./apply.sh switch
```

Confirm that there are no failed units and that the worktree still represents
the revision that produced the running generation:

```bash
systemctl --failed
git status --short
```

### ZFS backup scheduling

On `pang14`, Sanoid checks `rpool/home` for due snapshots hourly at `:00`;
Syncoid replicates them to Syntax at `:15`. Both timers are persistent, so a
missed schedule triggers a catch-up run when the timer becomes active again.
Syncoid requires a successful Sanoid one-shot run before replication, including
during catch-up. Syncoid uses its native rolling sync snapshots; Sanoid retention
is unchanged. The previous transport snapshot is retired after a successful
receive, so no new replication bookmarks accumulate. Syntax delegates only the
additional `destroy` permission needed to retire received sync snapshots within
`srv/backup/device/pang14`. `--no-rollback` prevents forced rollback of intervening
external recovery snapshots. Its passive mount/device protections remain in place.
Catch-up can add startup I/O and still requires the remote host to be reachable;
a failed replication waits for the next scheduled run.

Apply Syntax's receive-permission change before activating this Pang14 change.
Keep existing source bookmarks until two successful incremental receives verify
matching `syncoid_pang14_*` snapshot GUIDs on both hosts and retirement of the
preceding sync snapshot, with no destroy warnings. Then inventory bookmarks
with `zfs list -Hp -t bookmark -d 1 -o name,guid rpool/home` and review the exact
old Syncoid-owned `autosnap_*` names for a separately approved one-time deletion.
Preserve unrelated and external backup bookmarks. Do not add a cleanup service
or timer. The detailed cross-host validation procedure is in infra's
`docs/zfs.md`; no full build, activation or bookmark deletion is part of source
validation.

### Updating pinned inputs

Treat an input update like any other change: update without activation, review
the lock-file diff, and then run the complete progression above:

```bash
./update.sh
git diff -- flake.lock
```

Commit the reviewed lock-file update separately from unrelated changes.
`update.sh` uses `path:.` so updating the lock file does not require writing to
the Git index, including inside Codex's sandbox.


Dependency update scheduling is owned by infra's Maintenance workflow. Its
explicit allowlist covers `kylhill/infra`, `kylhill/nixos`, and
`kylhill/docker-nginx`. Weekly maintenance validation jobs have been removed; PR and local validation
remain available. The central bot token must have access to all three repositories;
Validate substantial Renovate policy changes manually with the bot image.
Deploy the central workflow and disable the old per-repository bot jobs together
to avoid overlapping bot runs. No credential change is automated.

Each repository keeps a self-contained `scripts/ci/with-nix-cache.sh`.
The scripts are independent copies: neither repository fetches or synchronizes
cache-helper code from the other. Validate changes with the local cache fixtures.
