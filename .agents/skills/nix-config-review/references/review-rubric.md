# Nix review criteria

- Check locked option declarations, defaults, merge priorities and assertions
  before replacing a native module or recommending an upstream example.
- Trace module composition before proposing reuse. Separate host hardware and
  policy from capabilities; do not move host decisions into a universal base.
- Check integrated and standalone home evaluation for implicit `osConfig`,
  package-set assumptions, Linux desktop leakage and architecture differences.
- Check generated activation state only where it matters: file ownership,
  ordering, restarts, secrets at runtime rather than in derivations, and
  declarative versus mutable state. Do not change `stateVersion` as cleanup.
- Separate optional tools by actual consumers. Use `why-depends` from a
  realized root to establish retention; never infer realized closure savings
  from package count, overlapping dependency closures or a derivation graph.
