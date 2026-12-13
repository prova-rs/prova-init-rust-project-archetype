# Retrofit

This document describes what `prova init rust-project` writes into an existing Rust project, and
what it leaves alone. For what the rendered project then does with those files, see
[Lanes](lanes.md). For its GitHub Actions workflows, see [CI](ci.md).

Each normative statement carries a `<!-- claim: id -->` anchor. A proof in
`proofs/render_test.lua` names the claims it discharges with `covers`, and `prova owed` lists any
claim that no proof covers.

## Two callers, no prompts

The archetype has two callers. You run `prova init rust-project` inside a project you already
have, or a parent archetype composes it over a tree it rendered a moment ago. Both callers already
own the project's name and description, so the archetype has nothing to ask.

<!-- claim: promptless -->
The archetype renders headlessly with no answers. Adding a prompt breaks every render in the
proofs, so an interface change shows up as a red run instead of a blocked caller.

## What lands

<!-- claim: layout -->
A render writes `clippy.toml`, the `.prova/` nook (the manifest, `nextest.toml`, its README and the
shared `lib` package), the starter proofs under `proofs/` (the black-box suite and the `quality/`,
`ut/` and `coverage/` legs), the starter spec `docs/design/quality-bar.md`, and the two workflows
under `.github/workflows/`.

<!-- claim: fully-rendered -->
No template marker survives a render. Every file it writes is free of `{{`, `{%` and `{#`, outside
GitHub Actions `${{ }}` expressions.

<!-- claim: requires-floor -->
The rendered manifest declares `[requires] prova = ">= 0.30.30"`, so an older prova refuses the suite
up front instead of failing mid-run on a feature it lacks.

<!-- claim: no-retired-surface -->
A fresh render uses no retired prova surface. Its first `prova` run prints no deprecation warning.

## Your files win

The archetype renders with the preserve-on-collision policy. The pieces the suite depends on live
in the `.prova/` nook, which a project never has before the render, so they never collide.

<!-- claim: project-files-win -->
A file your project already has is never touched. Your `README.md` and `.gitignore` read byte for
byte the same after the render.

<!-- claim: nextest-config-preserved -->
Your own `.config/nextest.toml` survives the render byte for byte. The `ut` leg's profile reaches
nextest as tool config from `.prova/nextest.toml` instead.

## Detection

At render time the archetype inspects the destination and prints the seams it finds: a missing
`Cargo.toml`, a kept `.gitignore` that doesn't ignore `/.luarc.json`, or a kept
`docs/design/quality-bar.md` whose claims the starter proofs may not find. A parent archetype that
composes it as a library gets these as warnings and no announcement. The notes are advice, not
behavior, so they carry no claim.
