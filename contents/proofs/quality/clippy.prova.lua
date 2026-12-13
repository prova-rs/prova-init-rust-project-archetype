-- Quality gate: clippy is clean at -D warnings across the whole workspace — findings as a red
-- condition, one runner, one wall.
--
-- HEAVY: clippy recompiles the workspace, so this must never fire because a person typed `prova`.
-- It sits behind the `quality` switch — off unless thrown. `prova run quality` throws it;
-- `prova -s quality` is the ad-hoc door. Plain local runs hold it back, reported on the
-- switched-off summary line.
--
-- The lints the census counts (unwrap.prova.lua) are its to judge, and asked for here too, so the second of the two
-- reads what the first one built.

local lib = require("lib")

prova.test("clippy is clean (-D warnings, whole workspace)", {
	covers = "docs/design/quality-bar.md#quality-floors",
	switch = "quality",
	-- Compiles the workspace: a writer under the cargo house rule (prova learn locks).
	locks = { prova.writes("cargo") },
}, function(t)
	local r = shell.run(lib.clippy("--all-targets", "--message-format=json"), { cwd = prova.root })
	local found = lib.clippy_findings(r.stdout or "")
	t:expect(#found, "clippy reported warnings or errors:\n" .. table.concat(found, "\n")):equals(0)
	-- A crate that did not build was never checked.
	t:expect(r.code, "cargo clippy did not run clean:\n" .. (r.stderr or "")):equals(0)
end)
