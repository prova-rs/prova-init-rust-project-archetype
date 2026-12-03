# Lanes

This document describes the lanes a retrofitted project runs: the inner loop, the quality gates,
the deputed unit tests and the coverage ratchet. For what the render writes, see
[Retrofit](retrofit.md).

Each normative statement carries a `<!-- claim: id -->` anchor, discharged by the proofs in
`proofs/render_test.lua`. Those proofs render the archetype over a host project in a tempdir and
drive the rendered project's own `prova`.

## The inner loop

<!-- claim: inner-loop-green -->
On a project the archetype knows nothing about, plain `prova` exits 0. The build smoke passes, and
the black-box placeholder reports as PROMISED, never as a failure.

The heavy lanes recompile the workspace, so each sits behind a switch that only its profile
throws. Plain `prova` stays fast.

## Quality gates and the ritual

`prova run quality` runs clippy at `-D warnings` and ratchets four counts: production `.unwrap()`
and `.expect()` calls, functions past clippy's line limit, files past 1500 lines, and token-level
clones.

<!-- claim: ritual-absorbs-debt -->
The first `prova run quality --update-baseline` exits non-zero while it writes the floors. The
floors land where the project stands, so existing debt becomes ratcheted standing debt. The next
`prova run quality` exits 0.

<!-- claim: layout-agnostic -->
The gates read the workspace's members from `cargo metadata` at run time. A file in the second
member of a workspace counts the same as one in a single crate's `src/`.

<!-- claim: census-counts-binaries -->
The unwrap census counts a binary-only crate's calls. A clippy that does not run clean fails the
census instead of reading as zero.

<!-- claim: precheck-static -->
`prova run precheck` runs exactly the proofs that read the tree and never compile: the file-size
and duplication ratchets. It finishes within its 60-second budget.

## Unit tests

<!-- claim: ut-adopts -->
`prova run ut` conducts `cargo nextest` once for the whole workspace and adopts every case into the
account. The junit artifact lands at `target/nextest/prova/junit.xml`.

<!-- claim: ut-composes -->
`prova run ut` works beside your own `.config/nextest.toml`, because its profile arrives as nextest
tool config.

## Coverage

<!-- claim: coverage-ratchet -->
The first `prova run coverage --update-baseline` exits non-zero while it writes the line-coverage
floor, and records it as higher-is-better. The next `prova run coverage` exits 0.
