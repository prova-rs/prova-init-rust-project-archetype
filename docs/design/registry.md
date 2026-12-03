# Registry identity

This document describes what `archetype.yaml` declares so a prova package-registry can list this
archetype. Registration skips a repository that declares no identity, silently. These claims make
that skip a red run in this repository instead.

Each normative statement carries a `<!-- claim: id -->` anchor, discharged by the proofs in
`proofs/registry_identity_test.lua`.

<!-- claim: init-key -->
`archetype.yaml` declares `prova.init_key` as `rust-project`, the key `prova init rust-project`
resolves.

<!-- claim: in-package-deny -->
`archetype.yaml` declares `prova.in_package` as `deny`. This archetype creates a package, so it
refuses to render into one that already exists.

<!-- claim: identity-well-formed -->
The identity survives registration. `in_package` is exactly `deny` or `allow`, `init_key` is
lowercase alphanumeric with `-` or `_`, and `description` is not empty.
