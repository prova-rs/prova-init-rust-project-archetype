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
legs run the `ci`, `quality`, `ut` and `coverage` profiles through `prova-rs/run-action`, one job
each, named `Prova (<profile>)`, all on the one prova `PROVA_VERSION` names. No leg runs a step
after its run-action step. Coverage runs on every pull request too: the gate below attests every
claim from records of one tree, so a nightly record can't stand in for it.

<!-- claim: ci-attests -->
The rendered `Prova` job is the one check to require. It needs every leg and fails unless each
succeeded. It then installs that prova, takes each leg's run record from the run's artifacts, and
runs `prova attest` with a `--record` for each, then `prova specs backfill`. A claim needs no
change to the workflow: anchor it, cover it, and the gate holds it. See [Spec chain](spec-chain.md).

## Gating elsewhere

<!-- claim: no-ci -->
With the `no-ci` switch, a render writes no `.github` directory. The manifest and every lane still
land.
