---
name: nix-development
description: Select focused validation for this repository's NixOS and Home Manager modules, development outputs, scripts, and validation helpers. Use for implementation feedback loops, not configuration audits or deployment.
---

# Nix development

Follow [agent policy](../../../AGENTS.md) and [validation commands](../../../README.md#development-and-validation).
Resolve affected consumers through the host and home inventories and actual
imports. A portable home change can reach integrated NixOS and standalone
generic-Linux homes on different architectures. Evaluate a representative
consumer of each affected branch, not every host for a host-local change.

Use direct `nix eval` against `path:.` for one non-secret option or generated
configuration. Inspect just the selected fields; never dump a whole config.
Use source lint for script-only changes and CI scope for shared changes where
cross-system coverage matters. Distinguish source checks, evaluated options
and derivations, built outputs and observed behavior. Full builds and
activation belong to the operator.
