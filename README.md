# nixos

Personal NixOS and Home Manager configuration for a homelab and workstations.

## Purpose

Pang14 runs NixOS with integrated Home Manager; managed Linux hosts and WSL
use standalone homes. Ansible owns managed server provisioning and
infrastructure credentials; Home Manager owns user configuration and
selected user services. Forgejo is authoritative.

## Getting started

Install Nix and Git; enter the pinned shell with `nix develop` or `direnv allow`.

```bash
./test.sh --lint
./test.sh --system pang14
./test.sh --home syntax
```

Select the affected configuration. Evaluation does not build or activate it.
Full builds and activation are operator-only.

## Documentation

- [Development, validation and Codex](docs/operations.md#development-and-validation)
- [Operator deployment, storage and recovery](docs/operations.md#operator-deployment-and-recovery)
- [Windows and WSL provisioning](docs/operations.md#windows-and-wsl)
- [Syntax SSH in persistent tmux](docs/operations.md#syntax-ssh-in-persistent-tmux)
- [Flake configuration](flake.nix) and [agent instructions](AGENTS.md)
