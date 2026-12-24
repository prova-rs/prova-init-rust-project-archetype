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

`prova run quality` holds clippy's warnings at zero and ratchets four counts: production `.unwrap()`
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

<!-- claim: clippy-wall -->
One clippy warning or error fails the run and is printed, in test code too. The warnings the census
counts are the one exception: they are ratcheted, not refused.

<!-- claim: clippy-builds-once -->
The two clippy proofs ask for the same lints, so neither undoes the build the other left. Run again
with nothing changed, `prova run quality` compiles nothing.

<!-- claim: one-build-per-unit -->
The census, the clippy wall, the build smoke and nextest's build select targets that unify features
the same way: the census and `lib.build` take the library, every binary and every example. So a
feature that only a dev-dependency turns on is on in each. `prova run quality` checks each of the
project's units once, a second run compiles nothing, and `lib.build` after `prova run ut` compiles
nothing.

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

<!-- claim: ut-first-run -->
A program the tests start can be named in `proofs/ut/suite.lua`, as `first_run`. It is run once after
the build and before any test, so a machine that examines a fresh program at its first start does so
before a test is timing it. With nothing named, the run is a plain `cargo nextest run`.
An archetype that composes this one, and knows the programs it writes, names them with the answer
`first_run`, separated by spaces.

<!-- claim: build-first-run -->
`lib.build` runs each program that `lib.FIRST_RUN` names once after it builds, before a proof that uses
it starts one. The same answer names them. One that the host holds past 120 seconds is said as the
host's, with no verdict on the change.

## Coverage

<!-- claim: coverage-ratchet -->
The first `prova run coverage --update-baseline` exits non-zero while it writes the line-coverage
floor, and records it as higher-is-better. The next `prova run coverage` exits 0.
