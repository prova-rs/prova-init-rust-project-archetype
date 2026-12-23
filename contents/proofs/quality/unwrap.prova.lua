-- Quality gate: production code does not sprout new .unwrap()/.expect() calls — both are latent
-- panics. Test code uses them freely (idiomatic), so we count only lib+bin targets via clippy's
-- restriction lints, which exclude tests, and ratchet the counts against the committed baseline in
-- .prova/baselines/quality.json (lower is better). No new ones allowed; removing them is welcome —
-- run `prova run quality --update-baseline` to tighten the floor once you have. The ritual
-- establishes the floors wherever the project stands: zero on a fresh tree, the honest count on a
-- legacy one — existing debt becomes ratcheted standing debt, not a wall of red.
--
-- To SCHEDULE a paydown, add a `goal` beside the metric's value in the baseline file
-- (`"goal": 15.0`): the ratchet then FAILS the run when the goal is reached, demanding you bank
-- the gain and retire or lower the goal — reaching a target is a decision point, never a silent
-- pass. It is how a standing count becomes a burndown with a deadline someone actually hits.
--
-- A panic that IS the design exits the census through a targeted #[allow(clippy::unwrap_used)] /
-- #[allow(clippy::expect_used)] on the item, carrying its argument in a comment — never a blanket
-- allow. Two shapes have earned it: a build-script panic is a build failure (exactly the right
-- outcome for a missing cargo-provided variable), and an invariant where panicking beats a silent
-- wrong result — the vacuous green this whole surface exists to prevent. The allow suppresses the
-- lint, so a documented exception never inflates the count you are ratcheting down: the floor
-- keeps measuring the debt, not the design.
--
-- HEAVY: behind the `quality` switch, same as the clippy wall, and asking clippy for the same lints, so whichever runs
-- second reads what the first one built. One clippy invocation feeds all three counts via a file-scoped fixture.

local lib = require("lib")

-- The targets are lib.production_targets: `--lib` only where a member has a library (it refuses a workspace with
-- none, and an error read as output once counted 0 of everything: a vacuous green on Herald's main until 2026-11-11),
-- `--bins --examples` always, so the census builds the wall's units and never compiles the workspace a second time.
-- An example's diagnostics are left out of the count, which means libraries and binaries. A clippy that did not run
-- clean is a failure, never a count.
local restrict = prova.fixture("clippy_restrict", Scope.File, function()
	local flags = lib.production_targets(lib.read_metadata())
	flags[#flags + 1] = "--message-format=json"
	local r = shell.run(lib.clippy(table.unpack(flags)), { cwd = prova.root })
	if r.code ~= 0 then
		error("cargo clippy did not run clean (exit " .. tostring(r.code) .. "), so nothing can be counted:\n" .. (r.stderr or ""))
	end
	return lib.census_counts(r.stdout or "")
end)

prova.test("production .unwrap() count does not regress past the baseline", {
	covers = "docs/design/quality-bar.md#quality-floors",
	switch = "quality", locks = { prova.writes("cargo") },
}, function(t)
	measure.ratchet(t, "rust.unwrap.production", t:use(restrict)["clippy::unwrap_used"], { set = "quality" })
end)

prova.test("production .expect() count does not regress past the baseline", {
	covers = "docs/design/quality-bar.md#quality-floors",
	switch = "quality", locks = { prova.writes("cargo") },
}, function(t)
	measure.ratchet(t, "rust.expect.production", t:use(restrict)["clippy::expect_used"], { set = "quality" })
end)

prova.test("oversized functions (clippy::too_many_lines) do not multiply past the baseline", {
	covers = "docs/design/quality-bar.md#quality-floors",
	switch = "quality", locks = { prova.writes("cargo") },
}, function(t)
	-- The file-size gate's sibling at function granularity (threshold in clippy.toml): the count of
	-- functions past the line limit is standing debt — ratcheted, paid down, never quietly grown.
	measure.ratchet(t, "rust.functions.too_long", t:use(restrict)["clippy::too_many_lines"], { set = "quality" })
end)
