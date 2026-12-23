# Quality bar

This document states the bar this project holds itself to, and it is the first entry in the
project's spec. `prova init rust-project` wrote it, along with the proofs that discharge it. Add a
document beside it for each part of what your project does.

## How the spec works

`.prova/prova.toml` declares `docs/design` as prova's spec source. Each normative statement carries
a `<!-- claim: id -->` anchor the line before it, and each proof names the claims it proves with
`covers`. The three commands read that chain:

- `prova owed` lists claims that no proof covers.
- `prova specs backfill` lists proofs that no claim backs, and exits non-zero while any exists.
- `prova attest` checks that every claim's proof ran and passed, and exits non-zero otherwise.
  It reads the last run, or every run record it is given with `--record`. `prova attest <id>`
  checks one claim.

Anchor a statement only when a proof proves it. Prose without an anchor stays reasoning, not
contract.

## The claims, lane by lane

Each claim below is proven by one lane. CI runs each lane in its own job and keeps its run record,
and the `Prova` job attests every claim over all of them, so a new claim needs no change to the
workflow. Locally, `prova -s quality,ut,coverage` runs every lane at once, and a bare
`prova attest` after it checks every claim.

<!-- claim: workspace-builds -->
The workspace builds with `cargo build --workspace` over its libraries, binaries and examples (the
units nextest's test build already built), so black-box proofs drive the artifacts a user runs, and
the same build every run.

<!-- claim: quality-floors -->
Clippy reports no warnings at `-D warnings`. The counts of production `.unwrap()` and `.expect()`
calls, oversized functions, files past 1500 lines and token-level clones never rise above the
floors committed in `.prova/baselines/quality.json`.

<!-- claim: unit-tests-pass -->
Every unit test in the workspace passes in one `cargo nextest` run, and the run reports at least
one test.

<!-- claim: coverage-floor -->
Line coverage from the unit tests never falls below the floor committed in
`.prova/baselines/quality.json`.

## Unit tests and claims

`prova run ut` adopts every nextest case into the account, but a case is not a proof, so it can't
carry `covers`. To bind a claim to one unit test, write a reader proof that finds the named case in
the account and covers the claim. `proofs/ut/nextest.prova.lua` shows the shape. The reader runs in
the `ut` lane, so the `ut` job's record carries the evidence.

## What this project does

The retrofit can't know what this project does, so it states that obligation as backlog, not as a
claim. The placeholder promise in `proofs/blackbox.prova.lua` covers it, and `prova owed` lists
both until you replace them.

<!-- backlog: behavior -->
Black-box proofs drive what this project does through its built artifacts.

When you write those proofs, state what they prove as claims in a document of your own, cover them
from the proofs, and delete the placeholder and this backlog item.
