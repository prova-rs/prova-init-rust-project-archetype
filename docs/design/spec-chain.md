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

## One run, one lane

`prova attest` reads the last run. Each lane is its own run, and CI runs each lane in its own job.
So the rendered starter claims map one to a lane: `workspace-builds` to the black-box suite,
`quality-floors` to `quality`, `unit-tests-pass` to `ut` and `coverage-floor` to `coverage`.

<!-- claim: lane-attests -->
After each lane runs, the commands its CI job runs after the suite exit 0: `prova attest` for the
lane's claim, and in the black-box job, `prova specs backfill`.

<!-- claim: sweep-attests -->
After the first-run ritual, a run of every lane (`prova -s quality,ut,coverage`) exits 0, and a bare
`prova attest` after it attests every claim.

## Unit tests

A deputed nextest case is never a node, so it can't carry `covers`. The rendered ut proof covers
`unit-tests-pass` for the whole account. To bind a claim to one case, you write a reader proof that
finds the case by name and covers the claim. `proofs/ut/nextest.prova.lua` ships that shape as a
comment, because the retrofit knows no case names to bind.

## The gates bite

<!-- claim: gates-bite -->
In a rendered project, a proof with no `covers` makes `prova specs backfill` exit non-zero and name
it, and `prova attest` exits non-zero for a claim whose proof has not run.
