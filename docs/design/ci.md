# CI

This document describes the GitHub Actions workflows a render writes, and the switch that leaves
them out. For the lanes the workflows run, see [Lanes](lanes.md).

Each normative statement carries a `<!-- claim: id -->` anchor, discharged by the proofs in
`proofs/render_test.lua`.

## The workflows

Every job runs `prova-rs/run-action` with a profile from the rendered manifest. `prova run quality`
in CI is the same command as on your machine.

<!-- claim: ci-legs -->
The rendered `proofs.yaml` is valid YAML and runs on pull requests and on pushes to `main`. Its
jobs run the `ci`, `quality` and `ut` profiles through `prova-rs/run-action`.

<!-- claim: coverage-nightly -->
The rendered `coverage.yaml` runs the coverage profile on a schedule, not on every push.

<!-- claim: ci-attests -->
After its run-action step, each rendered job runs `prova attest` with the id of the claim its leg
proves. The `proofs` job also runs `prova specs backfill`. A job attests by id because
`prova attest` reads only the last run, and a bare one would refuse the claims another job proves.
See [Spec chain](spec-chain.md).

## Gating elsewhere

<!-- claim: no-ci -->
With the `no-ci` switch, a render writes no `.github` directory. The manifest and every lane still
land.
