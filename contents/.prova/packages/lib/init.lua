-- The project's shared library package. Anything reused across proof suites — helpers, shared
-- fixtures, topologies — lives here, and `require("lib")` reaches it from any proof.
--
-- The retrofit ships it with the structure-discovery surface the quality legs stand on: this
-- overlay carries NO preconceived notion of the project's layout, so everything that needs to
-- know the shape asks `cargo metadata` — the project's own account of itself — at runtime. A
-- single crate and a many-member workspace answer the same questions.

local lib = {}

--- `cargo metadata` for this workspace, decoded. Workspace members only (`--no-deps`), so the
--- packages listed are exactly the code this project owns.
function lib.read_metadata()
	local r = shell.run(
		{ "cargo", "metadata", "--no-deps", "--format-version", "1" },
		{ cwd = prova.root, timeout = "120s" }
	)
	if r.code ~= 0 then
		error("cargo metadata failed — is this a Rust project?\n" .. (r.stderr or ""))
	end
	return json.decode(r.stdout)
end

lib.metadata = prova.fixture("cargo.metadata", Scope.File, lib.read_metadata)

--- The targets the census and `lib.build` select, so each builds the units its sibling already built: `--lib` when a
--- member has a library (it refuses a workspace with none), and `--bins --examples` always (they select nothing and
--- refuse nothing). Cargo turns a dev-dependency's features on for any run whose targets need them, so a run at the
--- default targets (lib and bins) compiles every workspace crate again beside the clippy wall's `--all-targets` or
--- nextest's tests, in every run, with nothing changed. `--examples` asks for the dev-dependencies too. Pure.
---@param meta table a decoded `lib.metadata` value
---@return string[]
function lib.production_targets(meta)
	local flags = {}
	for _, pkg in ipairs(meta.packages or {}) do
		for _, target in ipairs(pkg.targets or {}) do
			for _, kind in ipairs(target.kind or {}) do
				if kind == "lib" or kind == "rlib" or kind == "dylib" or kind == "cdylib" or kind == "staticlib"
					or kind == "proc-macro" then
					flags[1] = "--lib"
				end
			end
		end
	end
	flags[#flags + 1] = "--bins"
	flags[#flags + 1] = "--examples"
	return flags
end

--- The census's counts from clippy's `--message-format=json` stream, as `{ [lint] = n }` for each of CENSUS_LINTS:
--- warnings only, each place once, and none whose target kind is example. The census means libraries and binaries;
--- building examples is only how it shares the wall's units. Pure.
---@param stdout string
---@return table<string, integer>
function lib.census_counts(stdout)
	local counts, seen = {}, {}
	for _, lint in ipairs(lib.CENSUS_LINTS) do
		counts[lint] = 0
	end
	for line in (stdout or ""):gmatch("[^\n]+") do
		local ok, said = pcall(json.decode, line)
		local msg = ok and type(said) == "table" and said.reason == "compiler-message" and said.message or nil
		local code = msg and type(msg.code) == "table" and msg.code.code or nil
		local example = false
		for _, kind in ipairs(msg and said.target and said.target.kind or {}) do
			example = example or kind == "example"
		end
		if code and counts[code] and msg.level == "warning" and not example then
			local at
			for _, span in ipairs(msg.spans or {}) do
				if span.is_primary then
					at = ("%s:%d:%d"):format(span.file_name, span.line_start, span.column_start)
					break
				end
			end
			if at and not seen[at .. code] then
				seen[at .. code] = true
				counts[code] = counts[code] + 1
			end
		end
	end
	return counts
end

--- The workspace members' source roots (absolute `…/src` dirs), derived from metadata rather
--- than assumed. This is what the file-size and duplication gates scan: production source,
--- never target/ or vendored deps.
---@param meta table a decoded `lib.metadata` value
---@return string[]
function lib.src_roots(meta)
	local roots, seen = {}, {}
	for _, pkg in ipairs(meta.packages or {}) do
		local dir = pkg.manifest_path:match("^(.*)/Cargo%.toml$")
		if dir then
			local root = dir .. "/src"
			if not seen[root] and fs.exists(root) then
				seen[root] = true
				roots[#roots + 1] = root
			end
		end
	end
	return roots
end

--- The lints the census (proofs/quality/unwrap.prova.lua) counts. The clippy wall asks for them too and leaves their
--- warnings to the census: clippy rebuilds every workspace crate when the flags after `--` change, so two proofs that
--- asked for different lints would each undo the build the other had left, in every run, with nothing changed.
lib.CENSUS_LINTS = { "clippy::unwrap_used", "clippy::expect_used", "clippy::too_many_lines" }

--- A clippy command line asking for the census's lints. The flags before `--` may differ from one proof to the next.
---@param ... string flags that go before `--`
---@return string[]
function lib.clippy(...)
	local argv = { "cargo", "clippy", "--workspace", "--all-features", ... }
	argv[#argv + 1] = "--"
	for _, lint in ipairs(lib.CENSUS_LINTS) do
		argv[#argv + 1] = "-W"
		argv[#argv + 1] = lint
	end
	return argv
end

--- What the wall holds at zero: each warning and error in clippy's `--message-format=json` stream, as it was printed.
--- A census lint's warning is left out; one the source denies is an error, and is kept. A finding compiled for two
--- targets (a library and its tests) is said once, and the "N warnings emitted" line, with no lint and no place, never.
---@param stdout string
---@return string[]
function lib.clippy_findings(stdout)
	local counted = {}
	for _, lint in ipairs(lib.CENSUS_LINTS) do
		counted[lint] = true
	end
	local found, seen = {}, {}
	for line in stdout:gmatch("[^\n]+") do
		local ok, said = pcall(json.decode, line)
		local msg = ok and type(said) == "table" and said.reason == "compiler-message" and said.message
		if msg and (msg.level == "warning" or msg.level:find("^error")) then
			local code = type(msg.code) == "table" and msg.code.code or ""
			local text = msg.rendered or msg.message
			local summary = code == "" and #(msg.spans or {}) == 0
			if not summary and not (msg.level == "warning" and counted[code]) and not seen[text] then
				seen[text] = true
				found[#found + 1] = text
			end
		end
	end
	return found
end

--- The workspace's own programs that proofs start, each run once after `lib.build` as `<name> --version`: an operating
--- system may hold a fresh program for many seconds at its first start (macOS does).
{% if first_run %}
lib.FIRST_RUN = { {{ first_run_list }} }
{% else %}
lib.FIRST_RUN = {}
{% endif %}

--- Build the workspace once per proof file that asks, so black-box proofs drive the SAME
--- artifacts a user would run. Grow this into your project's real boot surface (build + start
--- the service, hand back its address, defer the shutdown). Its targets are `lib.production_targets`, so it builds
--- what nextest's test build already built, and the binary a proof drives is that one build every run, never
--- whichever of the two ran last. A dev-dependency's `testing` feature is on in it, which is sound while `testing`
--- only adds what a Rust test calls and never changes what a running binary does.
---
--- prova.cargo builds it, so each program in `lib.FIRST_RUN` is run once before a proof times it. One the host holds past
--- the bound (120s unless prova.cargo's `first_run_within` says another) is said as the host's, never as a proof's red.
lib.build = prova.fixture("cargo.build", Scope.File, function()
	local cargo = require("prova.cargo")
	if #lib.FIRST_RUN > 0 then -- none named here leaves what a suite file said
		cargo.configure { first_run = lib.FIRST_RUN }
	end
	cargo.build { args = lib.production_targets(lib.read_metadata()) }
end)

--- Path to a named binary in the debug target dir — pair with `t:use(lib.build)`, e.g.
--- `shell.run({ lib.bin("my-server"), "--port", "0" })`. The target dir is where lib.build's cargo
--- wrote: `$CARGO_TARGET_DIR` when set (CI and gate runners often relocate it), else `<root>/target`.
--- Reading `<root>/target` while cargo built elsewhere drives a stale binary, or none at all.
---@param name string the binary's name (a [[bin]] target)
---@return string
function lib.bin(name)
	local target = os.getenv("CARGO_TARGET_DIR")
	if target == nil or target == "" then
		target = prova.root .. "/target"
	elseif target:sub(1, 1) ~= "/" then
		target = prova.root .. "/" .. target
	end
	return target .. "/debug/" .. name
end

return lib
