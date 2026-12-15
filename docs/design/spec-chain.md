# Spec chain

This document describes the docs → claims → proofs chain a rendered project carries from its first
commit. For the workflows that gate on it, see [CI](ci.md).

Each normative statement carries a `<!-- claim: id -->` anchor, discharged by the proofs in
`proofs/render_test.lua`.

## What lands

<!-- claim: spec-source -->
The rendered `.prova/prova.toml` declares `docs/design` as a directory spec source, and the render
writes `docs/design/quality-bar.md` beside it. Both land with or without the `no-ci` switch.

<!-- claim: every-proof-backed -->
Every rendered proof covers an anchor in `quality-bar.md`. In a fresh render,
`prova specs backfill` exits 0 and `prova owed` lists no unproven or dangling claim.

The retrofit can't know what your project does, so the black-box placeholder covers a backlog item,
not a claim. `prova owed` lists it, and `prova attest` owes nothing for it until you promote it.

## Every lane, one gate

Each lane is its own run, and CI runs each lane in its own job. The rendered starter claims map one
to a lane: `workspace-builds` to the black-box suite, `quality-floors` to `quality`,
`unit-tests-pass` to `ut` and `coverage-floor` to `coverage`. Each job keeps its run record, and
`prova attest --record <a> --record <b> …` reads them all as one account: a claim proven in any
record is evidence, and a red in any record wins.

<!-- claim: gate-attests -->
After the first-run ritual, with one run record per lane laid out as the run's artifacts are, the
rendered gate's own script exits 0: every claim attested, every proof backed.

<!-- claim: gate-wants-every-leg -->
The rendered gate's script exits non-zero when a leg's record is missing, and its first step exits
non-zero when any leg did not succeed.

## Unit tests

A deputed nextest case is never a node, so it can't carry `covers`. The rendered ut proof covers
`unit-tests-pass` for the whole account. To bind a claim to one case, you write a reader proof that
finds the case by name and covers the claim. `proofs/ut/nextest.prova.lua` ships that shape as a
comment, because the retrofit knows no case names to bind.

## The gates bite

<!-- claim: gates-bite -->
In a rendered project, a proof with no `covers` makes `prova specs backfill` exit non-zero and name
it, and `prova attest` exits non-zero for a claim whose proof has not run.
