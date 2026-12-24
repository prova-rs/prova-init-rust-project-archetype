-- The proof that `prova init rust-project` RETROFITS a working quality surface onto an existing
-- Rust project — promptless, layout-agnostic, and safe over the project's own files. Black-box
-- throughout: build a host project in a tempdir, render the archetype over it exactly as
-- `prova init` would (headless, no answers — promptlessness is itself under proof), then drive
-- the retrofitted project's own `prova` and read its report.
--
-- Two hosts, two claims:
--   * a LEGACY single-crate app with real debt (a production .unwrap(), an oversized file, its
--     own README and .gitignore) — the retrofit preserves what the project owns, and the ritual
--     turns the existing debt into ratcheted floors instead of a wall of red;
--   * a WORKSPACE with two members and its own .config/nextest.toml — the gates discover every
--     member's source at runtime, and the ut leg's junit profile composes as nextest TOOL config
--     without touching the project's.
--
-- The nested runs use `$PROVA_BIN` if set (so a dev can pin the binary under test), else `prova`
-- on PATH — the version a real user would have installed.

local ARCHETYPE = prova.root -- this repo *is* the archetype under test
local PROVA = os.getenv("PROVA_BIN") or "prova"

-- ── The legacy-app host ─────────────────────────────────────────────────

local HOST_README = "# legacy-app\n\nThe project's own README — a retrofit must never touch it.\n"
local HOST_GITIGNORE = "/target\n"

--- Distinct filler lines, so the oversized file doesn't also read as one giant jscpd clone.
local function filler(lines)
	local out = {}
	for i = 1, lines do
		out[i] = "// filler line " .. i
	end
	return table.concat(out, "\n") .. "\n"
end

local app = prova.fixture("legacy-app", Scope.File, function(ctx)
	local dir = ctx:tempdir()
	fs.mkdir(dir .. "/src")
	fs.write(dir .. "/README.md", HOST_README)
	fs.write(dir .. "/.gitignore", HOST_GITIGNORE)
	fs.write(dir .. "/Cargo.toml", table.concat({
		"[package]",
		'name = "legacy-app"',
		'version = "0.1.0"',
		'edition = "2021"',
		"",
		"[dependencies]",
		"",
	}, "\n"))
	fs.write(dir .. "/src/lib.rs", table.concat({
		"pub fn greeting(name: &str) -> String {",
		'    format!("hello, {name}")',
		"}",
		"",
		"#[cfg(test)]",
		"mod tests {",
		"    #[test]",
		"    fn greets() {",
		'        assert_eq!(super::greeting("prova"), "hello, prova");',
		"    }",
		"}",
		"",
	}, "\n"))
	-- The debt the ritual must absorb: one production .unwrap() (the census floor lands at 1,
	-- not 0), and one file past the 1500-line limit (the oversized floor lands at 1).
	fs.write(dir .. "/src/main.rs", table.concat({
		"fn main() {",
		"    let name = std::env::args().nth(1).unwrap();",
		"    println!(\"{}\", legacy_app::greeting(&name));",
		"}",
		"",
	}, "\n"))
	fs.write(dir .. "/src/big.rs", filler(1600))

	return archetect.render({
		source = ARCHETYPE,
		destination = dir, -- rendered OVER the host, exactly as `prova init` runs in a project
	})
end)

-- The design docs this suite discharges (docs/design/). Each proof names its claims with `covers`.
local R = "docs/design/retrofit.md#"
local L = "docs/design/lanes.md#"
local C = "docs/design/ci.md#"
local S = "docs/design/spec-chain.md#"

-- What a render writes. Every fixture here renders headlessly with no answers, so a prompt added
-- to the archetype reds this proof first.
local EXPECTED_FILES = {
	"clippy.toml",
	".prova/prova.toml",
	".prova/nextest.toml",
	".prova/README.md",
	".prova/packages/lib/init.lua",
	".prova/packages/lib/prova.toml",
	"proofs/blackbox.prova.lua",
	"proofs/quality/clippy.prova.lua",
	"proofs/quality/unwrap.prova.lua",
	"proofs/quality/file_size.prova.lua",
	"proofs/quality/duplication.prova.lua",
	"proofs/ut/suite.lua",
	"proofs/ut/nextest.prova.lua",
	"proofs/coverage/suite.lua",
	"proofs/coverage/coverage.prova.lua",
	"docs/design/quality-bar.md",
	".github/workflows/proofs.yaml",
}

prova.test("a headless render lays out the quality surface, fully rendered", {
	covers = { R .. "promptless", R .. "layout", R .. "fully-rendered" },
}, function(t)
	local tree = t:use(app)
	for _, rel in ipairs(EXPECTED_FILES) do
		local path = tree.path .. "/" .. rel
		t:expect(path, rel .. " was rendered"):is_file()
		-- File by file, not the whole tree: the host's own files and build output are not ours.
		t:expect(path, rel .. " carries no template marker"):is_fully_rendered()
	end
end)

-- A fresh render must not start life on retired surface: prova warns on every retired manifest key,
-- and a brand-new project that warns on its first run teaches its owner to ignore the warning.
-- (v0.30 retired the `config` companion this archetype rendered until then.) `run --list` parses
-- the manifest and runs nothing.
prova.test("a fresh render uses no retired prova surface", {
	covers = { R .. "no-retired-surface", R .. "requires-floor" },
}, function(t)
	local tree = t:use(app)
	local r = shell.run({ PROVA, "run", "--list" }, { cwd = tree.path, merge_stderr = true, timeout = "120s" })
	t:expect(r.code, "`prova run --list` on the render: " .. (r.stdout or "")):equals(0)
	t:expect((r.stdout or ""):find("deprecated", 1, true), "no deprecation warning:\n" .. (r.stdout or "")):is_nil()

	-- The floor that makes an older prova refuse up front: a `>=` range, never a bare version.
	local manifest = fs.read(tree.path .. "/.prova/prova.toml")
	t:expect(manifest:match("\n%[requires%]\nprova = \">= 0%.30%.30\"\n") ~= nil,
		"the manifest declares [requires] prova = \">= 0.30.30\""):is_true()
end)

prova.test("the project's own files survive the render untouched", {
	covers = R .. "project-files-win",
}, function(t)
	local tree = t:use(app)
	t:expect(fs.read(tree.path .. "/README.md"), "README.md is the project's, never ours"):equals(HOST_README)
	t:expect(fs.read(tree.path .. "/.gitignore"), ".gitignore is preserved, not merged"):equals(HOST_GITIGNORE)
end)

-- The legs a render's CI runs: job id → the profile its run-action step runs.
local LEGS = { proofs = "ci", quality = "quality", ut = "ut", coverage = "coverage" }

--- The rendered Proofs workflow, decoded.
local function workflow(tree)
	return yaml.decode(fs.read(tree.path .. "/.github/workflows/proofs.yaml"))
end

--- The `run:` script of the step named `name` in the rendered `Prova` gate job.
local function gate_step(tree, name)
	for _, step in ipairs(workflow(tree).jobs.prova.steps) do
		if step.name == name then
			return step.run
		end
	end
	return nil
end

--- Run a gate step's script as its job would, with `env` over the job's: `prova` on PATH is the
--- binary under test.
local function run_gate_step(tree, name, env)
	local script = gate_step(tree, name)
	local path = os.getenv("PATH") or ""
	if PROVA:find("/", 1, true) then
		path = PROVA:match("^(.*)/[^/]*$") .. ":" .. path
	end
	env = env or {}
	env.PATH = path
	return shell.run({ "bash", "-c", script }, { cwd = tree.path, env = env, merge_stderr = true, timeout = "300s" })
end

--- Where a leg's record lands, laid out as the gate's download step lays out the run's artifacts.
local function record_path(root, job)
	local dir = root .. "/records/prova-results-" .. job .. "-Linux-X64"
	shell.run({ "mkdir", "-p", dir })
	return dir .. "/last-run.json"
end

-- The chain lands whole: the manifest declares the spec, the starter doc anchors the claims, and
-- every starter proof covers one. Static, so it runs on a machine with no cargo.
prova.test("the rendered project carries the spec chain, every proof backed", {
	covers = { S .. "spec-source", S .. "every-proof-backed" },
}, function(t)
	local tree = t:use(app)
	local manifest = fs.read(tree.path .. "/.prova/prova.toml")
	t:expect(manifest:match('\n%[%[specs%.source%]%]\ntype = "directory"\npath = "docs/design"\n') ~= nil,
		"the manifest declares docs/design as a directory spec source"):is_true()
	t:expect(tree.path .. "/docs/design/quality-bar.md", "the starter spec landed"):is_file()

	local bf = shell.run({ PROVA, "specs", "backfill" }, { cwd = tree.path, merge_stderr = true, timeout = "120s" })
	t:expect(bf.code, "`prova specs backfill` on a fresh render:\n" .. (bf.stdout or "")):equals(0)
	local owed = shell.run({ PROVA, "owed" }, { cwd = tree.path, merge_stderr = true, timeout = "120s" })
	t:expect(owed.stdout or ""):never():contains("UNPROVEN")
	t:expect(owed.stdout or ""):never():contains("DANGLING")
	-- The placeholder's obligation is listed, cold, until the project writes its own claims.
	t:expect(owed.stdout or ""):contains("BACKLOGGED")
end)

-- The negative control: a gate proven only on green trees is a rubber stamp. A fresh render (no
-- cargo needed) takes an unbacked proof, and attest meets a claim whose proof never ran.
prova.test("the rendered gates bite: an unbacked proof, an unrun claim", {
	covers = S .. "gates-bite",
}, function(t)
	local dir = t:tempdir()
	fs.write(dir .. "/Cargo.toml", '[package]\nname = "bites"\nversion = "0.1.0"\nedition = "2021"\n')
	archetect.render({ source = ARCHETYPE, destination = dir })

	local a = shell.run({ PROVA, "attest", "workspace-builds" }, { cwd = dir, merge_stderr = true, timeout = "120s" })
	t:expect(a.code ~= 0, "attest passed a claim whose proof never ran:\n" .. (a.stdout or "")):is_true()

	fs.write(dir .. "/proofs/unbacked.prova.lua", 'prova.test("an unbacked proof", function(t) end)\n')
	local bf = shell.run({ PROVA, "specs", "backfill" }, { cwd = dir, merge_stderr = true, timeout = "120s" })
	t:expect(bf.code ~= 0, "backfill passed an unbacked proof:\n" .. (bf.stdout or "")):is_true()
	t:expect(bf.stdout or ""):contains("an unbacked proof")
end)

-- The CI half of "works out of the box": valid YAML, and every leg wired to run-action with the
-- profile it claims — a `{% raw %}` slip or a renamed action would leave plausible-looking files
-- and the CI silently doing nothing.
prova.test("the generated CI runs every leg through run-action, and one Prova job gates them", {
	covers = { C .. "ci-legs", C .. "ci-attests" },
}, function(t)
	local tree = t:use(app)
	t:expect(tree.path .. "/.github/workflows/coverage.yaml", "coverage is a leg, not a nightly"):never():exists()

	local doc = workflow(tree)
	t:expect(doc.name):equals("Proofs")
	t:expect(doc.on.pull_request ~= nil, "must run on pull requests"):equals(true)
	t:expect(doc.on.push.branches):equals({ "main" })
	t:expect(doc.env.PROVA_VERSION:match("^v%d+%.%d+%.%d+$") ~= nil, "one pinned prova: " .. tostring(doc.env.PROVA_VERSION))
		:is_true()

	for id, profile in pairs(LEGS) do
		local job = doc.jobs[id]
		t:expect(job ~= nil, "a job " .. id .. " runs the " .. profile .. " leg"):is_true()
		t:expect(job.name):equals("Prova (" .. profile .. ")")
		local leg, after = nil, {}
		for _, step in ipairs(job.steps) do
			if leg and step.run then
				after[#after + 1] = step.run
			end
			if step.uses and step.uses:find("^prova%-rs/run%-action@") then
				leg = step
			end
		end
		t:expect(leg ~= nil and leg["with"].profile, id .. " runs run-action"):equals(profile)
		t:expect(leg["with"].version, id .. " runs the pinned prova"):equals("${{ env.PROVA_VERSION }}")
		t:expect(after, id .. " runs nothing after its leg: the gate attests"):equals({})
	end

	local gate = doc.jobs.prova
	t:expect(gate.name, "the one check to require"):equals("Prova")
	t:expect(gate["if"], "a failed leg reports here, never skips it"):equals("always()")
	local needs = {}
	for _, n in ipairs(gate.needs) do
		needs[n] = true
	end
	t:expect(needs):equals({ proofs = true, quality = true, ut = true, coverage = true })
	local download
	for _, step in ipairs(gate.steps) do
		if step.uses and step.uses:find("^actions/download%-artifact@") then
			download = step
		end
	end
	t:expect(download ~= nil and download["with"].pattern, "the gate takes every leg's record"):equals("prova-results-*")
	local check = gate_step(tree, "Every claim proven, every proof backed") or ""
	t:expect(check):contains('prova attest "${records[@]}"')
	t:expect(check):contains("--record")
	t:expect(check):contains("prova specs backfill")

	-- No un-rendered template markers survived the `{% raw %}` wrapper.
	t:expect(fs.read(tree.path .. "/.github/workflows/proofs.yaml")):never():contains("{%")
end)

-- The gate's own scripts, run as its job runs them: a leg that did not succeed fails the first, and
-- a missing record fails the second before anything is attested. Static: no cargo, no records read.
prova.test("the rendered gate wants every leg: a failed leg or a missing record is red", {
	covers = S .. "gate-wants-every-leg",
}, function(t)
	local tree = t:use(app)
	local legs = "Every leg passed"
	t:expect(run_gate_step(tree, legs, { RESULTS = "success success success success" }).code):equals(0)
	t:expect(run_gate_step(tree, legs, { RESULTS = "success failure success success" }).code ~= 0, "a failed leg")
		:is_true()
	t:expect(run_gate_step(tree, legs, { RESULTS = "success cancelled success success" }).code ~= 0, "a cancelled leg")
		:is_true()

	local root = t:tempdir()
	for _, job in ipairs({ "proofs", "quality", "ut" }) do
		fs.write(record_path(root, job), "{}")
	end
	local r = run_gate_step(tree, "Every claim proven, every proof backed", { RUNNER_TEMP = root })
	t:expect(r.code ~= 0, "three records of four passed:\n" .. (r.stdout or "")):is_true()
	t:expect(r.stdout or ""):contains("expected 4 run records")
	local none = run_gate_step(tree, "Every claim proven, every proof backed", { RUNNER_TEMP = t:tempdir() })
	t:expect(none.code ~= 0, "no records passed:\n" .. (none.stdout or "")):is_true()
end)

--- Run the retrofitted project's prova with `argv_tail` appended, in JSON mode, and return the
--- raw result plus the `run_finished` summary event (or nil).
local function run_suite(dir, argv_tail)
	local cmd = PROVA .. " " .. (argv_tail and (argv_tail .. " ") or "") .. "--format json"
	local r = shell.run(cmd, { cwd = dir, timeout = "1800s" })
	local summary
	for line in (r.stdout or ""):gmatch("[^\n]+") do
		local ok, ev = pcall(json.decode, line)
		if ok and type(ev) == "table" and ev.type == "run_finished" then
			summary = ev
		end
	end
	return r, summary
end

--- The committed-floors file of a retrofitted project, decoded (nil when absent).
local function baselines(tree)
	local path = tree.path .. "/.prova/baselines/quality.json"
	if not fs.exists(path) then
		return nil
	end
	return json.decode(fs.read(path))
end

prova.describe("the retrofitted legacy app", function()
	-- Zero friction, immediately: plain `prova` is green on a project the retrofit knows nothing
	-- about — the build smoke passes, and the placeholder reports as PROMISED (green by design,
	-- visible in `prova owed`), never as a failure.
	prova.test("plain `prova` runs green: build smoke passes, the black-box placeholder is PROMISED", {
		covers = L .. "inner-loop-green",
		requires = { "cargo" },
	}, function(t)
		local tree = t:use(app)
		local r, summary = run_suite(tree.path, nil)
		t:expect(r.code, "prova exited non-zero:\n" .. (r.stderr or "")):equals(0)
		t:expect(summary ~= nil, "no run_finished event in prova output"):equals(true)
		t:expect(summary.failed, "the retrofitted suite had failures"):equals(0)
		t:expect(summary.passed >= 1, "the build smoke passes"):equals(true)
		t:expect(summary.promised, "the placeholder reports as PROMISED, not red"):equals(1)
	end)

	-- The retrofit-on-legacy claim, held to the letter: the establishing pass is RED while it
	-- writes the floors, and the floors land where the project STANDS — the pre-existing
	-- .unwrap() and the 1600-line file become ratcheted standing debt (1 and 1), not a wall of
	-- red. The very next run is the green ratchet.
	prova.test("the quality ritual absorbs existing debt into floors, then the gate holds green", {
		covers = L .. "ritual-absorbs-debt",
		requires = { "cargo" },
	}, function(t)
		local tree = t:use(app)

		local establish = run_suite(tree.path, "run quality --update-baseline")
		t:expect(establish.code ~= 0, "the establishing pass must report red while it writes the floors"):equals(true)

		local base = baselines(tree)
		t:expect(base ~= nil, "the ritual wrote .prova/baselines/quality.json"):equals(true)
		local floors = {
			["rust.unwrap.production"] = 1, -- the legacy .unwrap() in main.rs, counted honestly
			["rust.expect.production"] = 0,
			["rust.functions.too_long"] = 0,
			["rust.files.oversized"] = 1, -- src/big.rs, absorbed as standing debt
		}
		for metric, want in pairs(floors) do
			local m = base.metrics[metric]
			t:expect(m ~= nil, metric .. " was established"):equals(true)
			t:expect(m.value, metric .. " floor lands where the project stands"):equals(want)
		end

		local r, summary = run_suite(tree.path, "run quality")
		t:expect(r.code, "prova run quality exited non-zero after the ritual:\n" .. (r.stderr or "")):equals(0)
		t:expect(summary.failed, "the quality gate had failures after the ritual"):equals(0)
	end)

	-- Clippy rebuilds a workspace's crates when its lint flags change, so a wall and a census that ask for different
	-- lints rebuild the project twice in every run. The compiler is wrapped in a script that keeps each call.
	prova.test("a second `prova run quality` with nothing changed compiles nothing", {
		covers = L .. "clippy-builds-once",
		requires = { "cargo", "jscpd" },
	}, function(t)
		local tree = t:use(app)
		local dir = t:tempdir()
		local calls, wrapper = dir .. "/calls", dir .. "/rustc"
		fs.write(wrapper, '#!/bin/sh\ncase "$*" in *"--crate-name legacy_app"*) echo "$*" >> "' .. calls .. '" ;; esac\nexec "$@"\n')
		shell.run({ "chmod", "+x", wrapper })
		local function quality()
			return shell.run(PROVA .. " run quality --update-baseline",
				{ cwd = tree.path, merge_stderr = true, timeout = "1800s", env = { RUSTC_WRAPPER = wrapper } })
		end
		-- Written again, so this run has something to compile whatever ran before it.
		local lib = tree.path .. "/src/lib.rs"
		fs.write(lib, fs.read(lib))
		quality()
		t:expect(fs.exists(calls), "the wrapper sees the compiler's calls"):is_true()
		fs.write(calls, "")
		local again = quality()
		t:expect(again.code, "still green: " .. (again.stdout or "")):equals(0)
		t:expect(fs.read(calls), "compiled again with nothing changed"):equals("")
	end)

	-- A pre-push check: `prova run precheck` runs exactly the proofs that
	-- read the tree and never compile, tagged `static` (the file-size and duplication ratchets), within
	-- its 60s budget, so a cheap red costs seconds. Run after the ritual, where the floors exist.
	prova.test("`prova run precheck` runs exactly the static proofs, within its budget", {
		covers = L .. "precheck-static",
		requires = { "cargo", "jscpd" },
	}, function(t)
		local tree = t:use(app)
		run_suite(tree.path, "run quality --update-baseline")
		local r = shell.run(PROVA .. " run precheck --format json", { cwd = tree.path, timeout = "120s" })
		t:expect(r.code, "prova run precheck exited non-zero:\n" .. (r.stdout or "") .. (r.stderr or "")):equals(0)
		local ran = {}
		for line in (r.stdout or ""):gmatch("[^\n]+") do
			local ok, ev = pcall(json.decode, line)
			if ok and type(ev) == "table" and ev.type == "node_finished" and ev.outcome ~= "skipped" then
				ran[#ran + 1] = ev.path .. " (" .. tostring(ev.outcome) .. ")"
			end
		end
		table.sort(ran)
		local said = table.concat(ran, "; ")
		t:expect(#ran, "the static proofs, and nothing that compiles: " .. said):equals(2)
		t:expect(said):contains("oversized source files")
		t:expect(said):contains("token-level clone count")
	end)

	-- The deputed leg: one nextest conduct, every case adopted — and the junit artifact where the
	-- nook's tool config says it lands.
	prova.test("`prova run ut` conducts nextest and adopts the account", {
		covers = L .. "ut-adopts",
		requires = { "cargo", "cargo-nextest" },
	}, function(t)
		local tree = t:use(app)
		local r, summary = run_suite(tree.path, "run ut")
		t:expect(r.code, "prova run ut exited non-zero:\n" .. (r.stderr or "")):equals(0)
		t:expect(summary.failed, "the ut leg had failures"):equals(0)
		t:expect(fs.exists(tree.path .. "/target/nextest/prova/junit.xml"),
			"the junit artifact landed where .prova/nextest.toml declares"):equals(true)
	end)

	-- The coverage ratchet, same ritual shape: establish (red, writes the floor), then hold.
	prova.test("`prova run coverage` establishes its floor, then ratchets green", {
		covers = L .. "coverage-ratchet",
		requires = { "cargo", "cargo-llvm-cov", "cargo-nextest" },
	}, function(t)
		local tree = t:use(app)

		local establish = run_suite(tree.path, "run coverage --update-baseline")
		t:expect(establish.code ~= 0, "the establishing pass must report red while it writes the floor"):equals(true)

		local base = baselines(tree)
		local m = base and base.metrics["rust.coverage.lines"]
		t:expect(m ~= nil, "rust.coverage.lines was established"):equals(true)
		t:expect(m.direction):equals("higher_is_better")
		t:expect(m.value > 0, "the host's unit test produces measurable coverage"):equals(true)

		local r, summary = run_suite(tree.path, "run coverage")
		t:expect(r.code, "prova run coverage exited non-zero after the ritual:\n" .. (r.stderr or "")):equals(0)
		t:expect(summary.failed, "the coverage leg had failures after the ritual"):equals(0)
	end)

	-- The reader's path: each leg run as its job runs it, its record laid out as the run's artifacts
	-- are, then the rendered gate's own script over them. The ritual comes first: the ratchets refuse
	-- a run with no floors.
	prova.test("after the ritual, the rendered gate attests every claim over one record per leg", {
		covers = S .. "gate-attests",
		requires = { "cargo", "cargo-nextest", "cargo-llvm-cov", "jscpd", "git" },
	}, function(t)
		local tree = t:use(app)
		run_suite(tree.path, "run quality --update-baseline")
		run_suite(tree.path, "run coverage --update-baseline")
		-- Records join only over one tree, and a run records the tree of the checkout it ran in: the
		-- project is committed, as CI's checkout is, before its legs run.
		local git = { "git", "-C", tree.path, "-c", "user.name=prova", "-c", "user.email=prova@example.com",
			"-c", "commit.gpgsign=false" }
		local function g(...)
			local argv = { table.unpack(git) }
			for _, a in ipairs({ ... }) do
				argv[#argv + 1] = a
			end
			local r = shell.run(argv, { merge_stderr = true })
			t:expect(r.code, table.concat(argv, " ") .. ":\n" .. (r.stdout or "")):equals(0)
		end
		if not fs.exists(tree.path .. "/.git") then
			g("init", "-q")
		end
		g("add", "-A")
		g("commit", "-q", "--allow-empty", "-m", "the retrofit, after the ritual")
		local root = t:tempdir()
		for job, profile in pairs(LEGS) do
			local r, summary = run_suite(tree.path, "--profile " .. profile .. " --record " .. record_path(root, job))
			t:expect(r.code, "the " .. profile .. " leg:\n" .. (r.stderr or "")):equals(0)
			t:expect(summary.failed, "the " .. profile .. " leg had failures"):equals(0)
		end
		local gate = run_gate_step(tree, "Every claim proven, every proof backed", { RUNNER_TEMP = root })
		t:expect(gate.code, "the rendered gate over every leg's record:\n" .. (gate.stdout or "")):equals(0)
		t:expect(gate.stdout or ""):contains("4 of 4 attested")
	end)
end)

-- ── The workspace host ──────────────────────────────────────────────────

local HOST_NEXTEST = "# the project's own nextest config — the retrofit must not touch it\n"
	.. "[profile.default]\nretries = 0\n"

local workspace = prova.fixture("workspace-host", Scope.File, function(ctx)
	local dir = ctx:tempdir()
	fs.write(dir .. "/Cargo.toml", '[workspace]\nresolver = "2"\nmembers = ["alpha", "beta"]\n')
	fs.mkdir(dir .. "/.config")
	fs.write(dir .. "/.config/nextest.toml", HOST_NEXTEST)

	fs.mkdir(dir .. "/alpha/src")
	fs.write(dir .. "/alpha/Cargo.toml",
		'[package]\nname = "alpha"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\n')
	fs.write(dir .. "/alpha/src/lib.rs", table.concat({
		"pub fn add(a: i64, b: i64) -> i64 {",
		"    a + b",
		"}",
		"",
		"#[cfg(test)]",
		"mod tests {",
		"    #[test]",
		"    fn adds() {",
		"        assert_eq!(super::add(2, 2), 4);",
		"    }",
		"}",
		"",
	}, "\n"))

	fs.mkdir(dir .. "/beta/src")
	fs.write(dir .. "/beta/Cargo.toml",
		'[package]\nname = "beta"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\n')
	fs.write(dir .. "/beta/src/lib.rs", "pub fn noop() {}\n")
	-- Oversized debt in the SECOND member: the file-size floor landing at 1 proves discovery
	-- reached beta/src through cargo metadata, not through an assumed src/ at the root.
	fs.write(dir .. "/beta/src/big.rs", filler(1600))

	return archetect.render({
		source = ARCHETYPE,
		destination = dir,
	})
end)

prova.describe("the retrofitted workspace", function()
	prova.test("the project's own nextest config is preserved, byte for byte", {
		covers = R .. "nextest-config-preserved",
	}, function(t)
		local tree = t:use(workspace)
		t:expect(fs.read(tree.path .. "/.config/nextest.toml")):equals(HOST_NEXTEST)
	end)

	-- Layout-agnosticism, proven: the gates found BOTH members' src roots via cargo metadata —
	-- the oversized file hiding in beta/ lands in the floor.
	prova.test("the quality gates discover every workspace member's source", {
		covers = L .. "layout-agnostic",
		requires = { "cargo" },
	}, function(t)
		local tree = t:use(workspace)
		local establish = run_suite(tree.path, "run quality --update-baseline")
		t:expect(establish.code ~= 0, "the establishing pass must report red while it writes the floors"):equals(true)

		local base = baselines(tree)
		t:expect(base ~= nil, "the ritual wrote .prova/baselines/quality.json"):equals(true)
		t:expect(base.metrics["rust.files.oversized"].value,
			"beta/src/big.rs was found through metadata discovery"):equals(1)
		t:expect(base.metrics["rust.unwrap.production"].value):equals(0)
	end)

	-- The composition claim from the nextest seam: the ut leg works WITHOUT touching the
	-- project's own .config/nextest.toml, because the junit profile rides in as tool config.
	prova.test("`prova run ut` adopts the account despite the project's own nextest config", {
		covers = L .. "ut-composes",
		requires = { "cargo", "cargo-nextest" },
	}, function(t)
		local tree = t:use(workspace)
		local r, summary = run_suite(tree.path, "run ut")
		t:expect(r.code, "prova run ut exited non-zero:\n" .. (r.stderr or "")):equals(0)
		t:expect(summary.failed, "the ut leg had failures"):equals(0)
		t:expect(fs.exists(tree.path .. "/target/nextest/prova/junit.xml"),
			"the junit artifact landed at the tool-config profile's path"):equals(true)
	end)
end)

-- A project whose integration test starts its own daemon. The daemon keeps a line for each start, and the test is green
-- only if one came before its own.
local daemon_app = prova.fixture("daemon-app", Scope.File, function(ctx)
	local dir = ctx:tempdir()
	fs.mkdir(dir .. "/src")
	fs.mkdir(dir .. "/tests")
	fs.write(dir .. "/Cargo.toml", '[package]\nname = "demod"\nversion = "0.1.0"\nedition = "2021"\n')
	fs.write(dir .. "/src/main.rs", table.concat({
		"use std::io::Write;",
		"fn main() {",
		'    let starts = concat!(env!("CARGO_MANIFEST_DIR"), "/starts");',
		"    let mut kept = std::fs::OpenOptions::new().create(true).append(true).open(starts).expect(\"starts\");",
		'    writeln!(kept, "{:?}", std::env::args().skip(1).collect::<Vec<_>>()).expect("written");',
		"}",
		"",
	}, "\n"))
	fs.write(dir .. "/tests/starts.rs", table.concat({
		"#[test]",
		"fn a_start_came_before_this_one() {",
		'    let starts = std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/starts")).unwrap_or_default();',
		'    assert_eq!(starts, "[\\"--version\\"]\\n", "started once before any test");',
		'    assert!(std::process::Command::new(env!("CARGO_BIN_EXE_demod")).status().expect("starts").success());',
		"}",
		"",
	}, "\n"))
	return archetect.render({ source = ARCHETYPE, destination = dir })
end)

prova.test("a program named in first_run starts once before any test does", {
	covers = L .. "ut-first-run",
	requires = { "cargo", "cargo-nextest" },
}, function(t)
	local tree = t:use(daemon_app)
	local r, summary = run_suite(tree.path, "run ut")
	t:expect(r.code, "with nothing named the test is the first to start it"):never():equals(0)
	t:expect(summary.failed > 0, "and says so"):is_true()
	fs.remove_all(tree.path .. "/starts")
	local suite = tree.path .. "/proofs/ut/suite.lua"
	fs.write(suite, fs.read(suite) .. '\nrequire("prova.cargo").configure { first_run = { "demod" } }\n')
	r, summary = run_suite(tree.path, "run ut")
	t:expect(r.code, "prova run ut exited non-zero:\n" .. (r.stdout or "") .. (r.stderr or "")):equals(0)
	t:expect(summary.failed, "failures"):equals(0)
end)

-- The wall reads clippy's findings itself, so each kind it must refuse is planted: a compiler warning, a clippy lint, and
-- one in test code. An unwrap beside them is the census's.
prova.test("a clippy warning fails the quality run by name, and an unwrap is left to the census", {
	covers = L .. "clippy-wall",
	requires = { "cargo" },
}, function(t)
	local dir = t:tempdir()
	fs.mkdir(dir .. "/src")
	fs.write(dir .. "/Cargo.toml", '[package]\nname = "warned"\nversion = "0.1.0"\nedition = "2021"\n')
	local clean = 'pub fn first(of: &str) -> char {\n    of.chars().next().unwrap()\n}\n'
	fs.write(dir .. "/src/lib.rs", clean)
	archetect.render({ source = ARCHETYPE, destination = dir })
	local function wall()
		return shell.run({ PROVA, "-s", "quality", "proofs/quality/clippy.prova.lua" },
			{ cwd = dir, merge_stderr = true, timeout = "1800s" })
	end
	local r = wall()
	t:expect(r.code, "an unwrap alone is the census's to count: " .. (r.stdout or "")):equals(0)
	for lint, planted in pairs({
		["unused variable"] = "pub fn idle() {\n    let spare = 1;\n}\n",
		["needless_return"] = "pub fn two() -> u8 {\n    return 2;\n}\n",
		["bool_assert_comparison"] = "#[cfg(test)]\nmod tests {\n    #[test]\n    fn t() {\n        assert_eq!(super::first(\"a\") == 'a', true);\n    }\n}\n",
	}) do
		fs.write(dir .. "/src/lib.rs", clean .. "\n" .. planted)
		r = wall()
		t:expect(r.code, lint .. " is refused"):never():equals(0)
		t:expect(r.stdout or "", "and named"):contains(lint)
	end
end)

-- The answer a parent hands in writes the same line the proof above adds by hand.
prova.test("the first_run answer names the program from the start", { covers = L .. "ut-first-run" }, function(t)
	local line = '\nrequire("prova.cargo").configure { first_run = { "demod" } }\n'
	local suite = "/proofs/ut/suite.lua"
	local dir = t:tempdir() -- one per test, however often it is asked for
	fs.mkdir(dir .. "/named")
	fs.mkdir(dir .. "/bare")
	local named = archetect.render({ source = ARCHETYPE, destination = dir .. "/named", answers = { first_run = "demod" } })
	t:expect(fs.read(named.path .. suite):find(line, 1, true) ~= nil, "named"):is_true()
	local bare = archetect.render({ source = ARCHETYPE, destination = dir .. "/bare" })
	t:expect(fs.read(bare.path .. suite):find("\nrequire", 1, true), "nothing named, nothing configured"):is_nil()
end)

prova.test("lib.build starts each named program once before a proof does, and several are named with spaces", {
	covers = L .. "build-first-run",
	requires = { "cargo" },
}, function(t)
	local tree = t:use(daemon_app)
	local both = t:tempdir()
	archetect.render({ source = ARCHETYPE, destination = both, answers = { first_run = "demod demo" } })
	t:expect(fs.read(both .. "/.prova/packages/lib/init.lua"), "lib.build names both")
		:contains('\nlib.FIRST_RUN = { "demod", "demo" }\n')
	t:expect(fs.read(both .. "/proofs/ut/suite.lua"), "and the ut leg does")
		:contains('configure { first_run = { "demod", "demo" } }')
	-- The project as its parent would have named it.
	local lib = tree.path .. "/.prova/packages/lib/init.lua"
	local bare = fs.read(lib)
	t:defer(function()
		fs.write(lib, bare)
		fs.remove_all(tree.path .. "/starts")
	end)
	fs.remove_all(tree.path .. "/starts")
	local r = run_suite(tree.path, "proofs/blackbox.prova.lua")
	t:expect(r.code, "with nothing named it builds: " .. (r.stdout or "")):equals(0)
	t:expect(fs.exists(tree.path .. "/starts"), "and starts nothing"):is_false()
	fs.write(lib, (bare:gsub("lib%.FIRST_RUN = {}", 'lib.FIRST_RUN = { "demod" }')))
	r = run_suite(tree.path, "proofs/blackbox.prova.lua")
	t:expect(r.code, "the build smoke: " .. (r.stdout or "")):equals(0)
	t:expect(fs.exists(tree.path .. "/starts") and fs.read(tree.path .. "/starts"), "started once, by lib.build")
		:equals('["--version"]\n')
end)

-- A binary-only project: no library target. `cargo clippy --lib --bins` errors there ("no library
-- targets found"), and the census once counted that error as 0 of everything, a vacuous green.
-- The census must count the binary's .unwrap(), and a clippy that
-- did not run clean must fail, never read as zero.
local bin_only = prova.fixture("bin-only-app", Scope.File, function(ctx)
	local dir = ctx:tempdir()
	fs.mkdir(dir .. "/src")
	fs.write(dir .. "/README.md", HOST_README)
	fs.write(dir .. "/.gitignore", HOST_GITIGNORE)
	fs.write(dir .. "/Cargo.toml", table.concat({
		"[package]",
		'name = "bin-only-app"',
		'version = "0.1.0"',
		'edition = "2021"',
		"",
		"[dependencies]",
		"",
	}, "\n"))
	fs.write(dir .. "/src/main.rs", table.concat({
		"fn main() {",
		"    let name = std::env::args().nth(1).unwrap();",
		'    println!("hello, {name}");',
		"}",
		"",
	}, "\n"))
	return archetect.render({ source = ARCHETYPE, destination = dir })
end)

prova.test("a binary-only project's census counts its binary, never an error as zero", {
	covers = L .. "census-counts-binaries",
	requires = { "cargo" },
}, function(t)
	local tree = t:use(bin_only)
	run_suite(tree.path, "run quality --update-baseline")
	local base = baselines(tree)
	t:expect(base ~= nil, "the ritual wrote .prova/baselines/quality.json"):equals(true)
	local m = base.metrics["rust.unwrap.production"]
	t:expect(m ~= nil, "rust.unwrap.production was established"):equals(true)
	t:expect(m.value, "the binary's .unwrap() is counted, not read as 0 from a clippy error"):equals(1)
end)

-- A parent whose projects are gated by something other than GitHub Actions composes this with the
-- `no-ci` switch: the quality surface lands whole, and no workflow does. Red with the switch ignored.
prova.test("the no-ci switch renders the quality surface and no .github", {
	covers = { C .. "no-ci", S .. "spec-source" },
}, function(t)
	local dir = t:tempdir()
	fs.write(dir .. "/Cargo.toml", '[package]\nname = "gated-elsewhere"\nversion = "0.1.0"\nedition = "2021"\n')
	archetect.render({ source = ARCHETYPE, destination = dir, switches = { "no-ci" } })
	t:expect(dir .. "/.prova/prova.toml", "the profile surface still lands"):exists()
	t:expect(dir .. "/proofs/ut/nextest.prova.lua", "and its legs"):exists()
	t:expect(dir .. "/docs/design/quality-bar.md", "and the spec its proofs cover"):exists()
	t:expect(dir .. "/.github", "no workflow, no .github"):never():exists()
end)

-- ── A dev-dependency that turns a feature on ───────────────────────────

-- A dependency outside the project whose `testing` feature only the project's dev-dependency turns on.
-- Cargo unifies a dev-dependency's features into every target set that holds a test or an example,
-- so a census or a build over the default targets compiles the project without it. The census then
-- undoes the wall's build, and the build smoke undoes nextest's. The wrapper keeps each compile of
-- the project's own crate, so a split build shows as a call.
local split_app = prova.fixture("split-app", Scope.File, function(ctx)
	-- One tempdir per fixture: the dependency and the project sit side by side in it.
	local root = ctx:tempdir()
	local side, dir = root .. "/side", root .. "/app"
	fs.mkdir(side)
	fs.mkdir(side .. "/src")
	fs.write(side .. "/Cargo.toml",
		'[package]\nname = "side"\nversion = "0.1.0"\nedition = "2021"\n\n[features]\ntesting = []\n')
	fs.write(side .. "/src/lib.rs", 'pub fn testing_on() -> bool {\n    cfg!(feature = "testing")\n}\n')
	fs.mkdir(dir)
	fs.mkdir(dir .. "/src")
	fs.write(dir .. "/Cargo.toml", table.concat({
		"[package]",
		'name = "split-app"',
		'version = "0.1.0"',
		'edition = "2021"',
		"",
		"[dependencies]",
		'side = { path = "' .. side .. '" }',
		"",
		"[dev-dependencies]",
		'side = { path = "' .. side .. '", features = ["testing"] }',
		"",
	}, "\n"))
	fs.write(dir .. "/src/lib.rs", "pub fn on() -> bool {\n    side::testing_on()\n}\n\n#[cfg(test)]\nmod tests {\n    #[test]\n    fn runs() {\n        let _ = super::on();\n    }\n}\n")
	fs.write(dir .. "/src/main.rs", 'fn main() {\n    println!("{}", split_app::on());\n}\n')
	-- An integration test, so nextest's build holds the binary too: cargo builds a package's binaries for
	-- any integration test, as it does for a product's.
	fs.mkdir(dir .. "/tests")
	fs.write(dir .. "/tests/binary.rs", table.concat({
		"#[test]",
		"fn the_library_answers() {",
		"    let _ = split_app::on();",
		"}",
		"",
	}, "\n"))
	archetect.render({ source = ARCHETYPE, destination = dir })
	local calls, wrapper = root .. "/calls", root .. "/rustc"
	fs.write(wrapper, '#!/bin/sh\ncase "$*" in *"--crate-name split_app"*) echo "$*" >> "' .. calls .. '" ;; esac\nexec "$@"\n')
	shell.run({ "chmod", "+x", wrapper })
	return { path = dir, calls = calls, wrapper = wrapper }
end)

prova.describe("a project whose dev-dependency turns a feature on", function()
	-- Each run under the same wrapper, so the wrapper itself moves no fingerprint.
	local function under_wrapper(tree, argv_tail)
		return shell.run(PROVA .. " " .. argv_tail,
			{ cwd = tree.path, merge_stderr = true, timeout = "1800s", env = { RUSTC_WRAPPER = tree.wrapper } })
	end

	prova.test("`prova run quality` checks each unit once, and run again compiles nothing: the census builds the wall's units", {
		covers = L .. "one-build-per-unit",
		requires = { "cargo", "jscpd" },
	}, function(t)
		local tree = t:use(split_app)
		local first = under_wrapper(tree, "run quality --update-baseline")
		t:expect(fs.exists(tree.calls), "the wrapper sees the compiler's calls: " .. (first.stdout or "")):is_true()
		-- The census and the wall each check the library and the binary: once between them, never once a
		-- feature set. Judged on the first run, since a cargo that keeps both feature sets side by side
		-- leaves a second run with nothing to do either way; one that keeps one unit per target
		-- thrashes, and the run below sees that too.
		local seen = {}
		for line in fs.read(tree.calls):gmatch("[^\n]+") do
			local src = line:match(" (src/[%w_]+%.rs) ")
			if src and not line:find(" %-%-test ") then
				seen[src] = (seen[src] or 0) + 1
			end
		end
		t:expect(seen["src/lib.rs"], "the library checked once: " .. json.encode(seen)):equals(1)
		t:expect(seen["src/main.rs"], "the binary checked once: " .. json.encode(seen)):equals(1)
		fs.write(tree.calls, "")
		local again = under_wrapper(tree, "run quality")
		t:expect(again.code, "still green: " .. (again.stdout or "")):equals(0)
		t:expect(fs.read(tree.calls), "the census or the wall undid the other's build"):equals("")
	end)

	prova.test("the build smoke after `prova run ut` compiles nothing: lib.build builds nextest's units", {
		covers = L .. "one-build-per-unit",
		requires = { "cargo", "cargo-nextest" },
	}, function(t)
		local tree = t:use(split_app)
		local ut = under_wrapper(tree, "run ut")
		t:expect(ut.code, "prova run ut: " .. (ut.stdout or "")):equals(0)
		fs.write(tree.calls, "")
		local smoke = under_wrapper(tree, "proofs/blackbox.prova.lua")
		t:expect(smoke.code, "the build smoke: " .. (smoke.stdout or "")):equals(0)
		t:expect(fs.read(tree.calls), "lib.build undid nextest's build"):equals("")
	end)
end)
