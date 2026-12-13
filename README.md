# NixOS and Home Manager

Personal configuration for Pang14 and standalone homes. The Forgejo checkout
is authoritative; use an independent mirror or offline copy during recovery.
`flake.nix` composes `hosts/pang14/`, `modules/nixos/` and
`modules/home/kyleh/` using `lib/inventory.nix` and `lib/home-inventory.nix`.
The pinned inputs and module options are the source of truth.

Pang14 activates integrated Home Manager with NixOS. On Syntax, Gateway and OCI,
Ansible owns accounts, authorized keys, native tools, Nix provisioning and
infrastructure credentials; Home Manager owns the interactive environment,
personal credentials and selected user services. Coordinate dotfile collisions
and service ownership before moving anything across that boundary. Back up
conflicting regular files privately before first activation; keep existing
managed symlinks. On WSL, the WSL-side checkouts own the home and Windows SSH
configuration.

## Development and validation

Install Nix and Git; enter the pinned shell with `direnv allow` or `nix develop`.
Run tools directly inside it:

```bash
./test.sh --lint
./test.sh --system pang14 --integrated-home pang14 kyleh
./test.sh --home syntax
./test.sh --ci
```

Select only affected consumers. `--lint` checks source; selections only
evaluate; `--ci` checks source, evaluates all architectures and homes, and runs
the fixtures. Inspect one option directly, e.g.
`nix eval --no-update-lock-file path:.#homeConfigurations.syntax.config.home.homeDirectory`.
`path:.` includes untracked work; do not stage files just for validation.
Evaluation does not prove a build succeeds or running behavior matches source.
See [agent constraints](AGENTS.md) for deployment and secret boundaries.

### Codex permissions and cache

Use the trusted project profile: it grants network and Nix daemon socket access
without making `/nix` generally writable. Reuse its configured `NIX_CACHE_HOME`
and `NIX_REMOTE`; do not change daemon permissions or disable sandboxing.
Diagnose from the checkout with `codex sandbox -- nix --store daemon store info --json`.
On Ubuntu, the wrapper deliberately prefers the host Bubblewrap.

The Home Manager app-server unit owns the shared terminal/remote-control
server. Check `systemctl --user status codex-app-server` and its journal.
A generation change may restart it and interrupt active turns. Do not start
a second daemon. Login and pairing are runtime state. An MCP process needing
development-shell tools must load that environment itself; user services do
not inherit an interactive direnv shell.

CI reuses only the trusted binary-cache mount, not a shared writable `/nix`.
Cache write access confers trust over later jobs; keep fork and untrusted
workflow access blocked. Update pins only through `./update.sh [INPUT]` or
Renovate. Review `flake.lock`, supported releases and `./test.sh --ci` before
deployment; ordinary validation and standalone activation do not update pins.

### Review tools and closure analysis

Compare exact realized roots with `nix path-info --closure-size ROOT`,
`nvd diff OLD NEW` and `nix why-depends ROOT DEPENDENCY`. Closure size sums
unique NAR bytes, not disk allocation or download size; other roots can keep
removed paths alive. For unrealized outputs, cache metadata for the exact
output can estimate runtime size. Otherwise report structural evidence only:
a `.drv` graph describes build inputs, not runtime bytes. Do not build to
fill a measurement gap.

## Operator deployment and recovery

Keep independent console access, boot media, administrator SSH credentials,
age identities, a checkout and verified backups outside the failed system.
On Pang14 recover storage before switching. Identify devices by stable IDs,
confirm mounts and pool health, and keep a known-good generation. Disko and ZFS
destructive actions require a separately reviewed plan and immediate device
verification; do not format, repartition or roll back as part of routine
reprovisioning. Restore the independent age identity before starting services
that need secrets, and never move plaintext into the Nix store.

On Pang14, the operator runs `./apply.sh build` first, then `./apply.sh test`
for temporary activation without changing the boot default. Verify changed
behavior and `systemctl --failed`, then promote the reviewed durable revision
with `./apply.sh switch`. Keep the old boot generation until verified. For
network changes, test each VPN separately, check its DNS routing with
`resolvectl status`, then disconnect and confirm uplink DNS returns.
Standalone homes support `build` and `switch`; WSL always selects `wsl`.
On managed servers, prefer Ansible for normal activation.

### ZFS backups

Pang14 uses Sanoid-owned recovery snapshots and Syncoid-owned rolling transport
snapshots. Catch-up can add startup I/O; replication requires a successful
snapshot unit, reachable Syntax and scoped receive permissions. Keep the
receiver passive; `--no-rollback` fails rather than discarding intervening
recovery points. If an incremental base is missing, preserve both sides and
stage a separately reviewed full reseed instead of forcing rollback.

**Pending verification:** Confirm the receiver permission is deployed and
observe two successful receives. Compare depth-one `syncoid_pang14_*` snapshot
GUIDs on `rpool/home` and its Syntax replica; confirm the previous transport
point retires on both sides without destroy warnings. Only then inventory
and review exact obsolete Syncoid `autosnap_*` bookmarks for separate
operator approval. Preserve external-backup and unrelated bookmarks.

## Windows and WSL

Use an x86_64 WSL Ubuntu distribution with systemd. On a fresh Windows system,
keep a temporary checkout on the Windows filesystem and run elevated
PowerShell as the account that will own SSH configuration:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
./windows/bootstrap.ps1 -Profile Home
```

Select `Home` or `Work`; profiles are additive. If WSL was just installed,
restart if prompted, open Ubuntu once to create `kyleh`, provision a scoped
noninteractive HTTPS credential in WSL for the private dotfiles repository,
then rerun. Keep the temporary checkout until both canonical WSL checkouts
are ready. Check old checkouts for unmerged work before retiring them. Verify
both HTTPS remotes with prompts disabled as the WSL user; keep a separate SSH
push URL if needed. Review and back up conflicting shell files before the
first activation. Back up Windows Terminal custom settings before bootstrap
replaces them. Check the Home manifests or shared configuration, respectively:

```powershell
./windows/verify.ps1 -Profile Home
./windows/verify.ps1 -Scope Configuration
```

For maintenance:

```powershell
Set-Location (wsl.exe --distribution Ubuntu --user kyleh --cd '~' --exec wslpath -aw ./nixos)
./windows/update.ps1
```

Update stops configuration when either HTTPS checkout cannot fast-forward;
reconcile local work and rerun. Retry only native SSH with
`./windows/provision-ssh-config.ps1` once both checkouts are current. Keep custom
drop-ins and verified known hosts. Provision the Windows OpenSSH agent from an
independently held age identity through the guarded bootstrap prompt. WSL uses
the Windows agent bridge and public-key selectors. Check `ssh-add -l` in
PowerShell and WSL before retiring a legacy WSL key; save any distinct keys first.
SSH forwarding stays limited to trusted hosts.

### Syntax SSH in persistent tmux

Normal interactive attachment selects the newest reachable forwarded agent
through `$XDG_RUNTIME_DIR/ssh-agent-interactive.sock`. Detaching its owner
restores the local socket; an older detach cannot overwrite a newer choice.
Automation and the user manager use `ssh-agent.socket`. A direct `tmux attach`
does not select an agent. If forwarding dies, reconnect normally or select
again in a shell:

```bash
export SSH_AUTH_SOCK="$(bash ~/nixos/scripts/syntax-tmux-attach.sh --shell-socket)"
readlink "$XDG_RUNTIME_DIR/ssh-agent-interactive.sock"
ssh-add -l
```

An empty agent is reachable; a failed connection is not. Use `ssh -A -S none`
for intentional forwarding; multiplexed sessions can retain an earlier
context. If an old tmux server still installs the pre-selector hooks, plan a
fresh server after preserving workloads rather than killing active sessions.
Verify both the selected pane socket and `systemctl --user show-environment`
before relying on automation.
