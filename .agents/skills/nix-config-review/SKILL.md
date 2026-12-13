---
name: nix-config-review
description: Review a Nix, NixOS, Home Manager, or flake repository for idiomatic Nix, native-option replacements, unnecessary abstractions, configuration complexity, and closure-size drivers. Use when the user asks for a Nix configuration audit, simplification review, best-practice assessment, or closure analysis; do not use for routine implementation that does not request a review.
---

# Nix configuration review

Read [the Nix-specific rubric](references/review-rubric.md) for the applicable
module or dependency question. Prefer locked source and evaluated declarations
over current upstream examples. Distinguish deliberate platform differences
and ownership from accidental divergence. Follow [agent policy](../../../AGENTS.md)
and use [closure tools](../../../docs/operations.md#review-tools-and-closure-analysis)
only when the exact roots and evidence support the comparison.
