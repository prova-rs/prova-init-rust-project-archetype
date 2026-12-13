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
lib.metadata = prova.fixture("cargo.metadata", Scope.File, function()
	local r = shell.run(
		{ "cargo", "metadata", "--no-deps", "--format-version", "1" },
		{ cwd = prova.root, timeout = "120s" }
	)
	if r.code ~= 0 then
		error("cargo metadata failed — is this a Rust project?\n" .. (r.stderr or ""))
	end
	return json.decode(r.stdout)
end)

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

--- Build the workspace once per proof file that asks, so black-box proofs drive the SAME
--- artifacts a user would run. Grow this into your project's real boot surface (build + start
--- the service, hand back its address, defer the shutdown).
lib.build = prova.fixture("cargo.build", Scope.File, function()
	local r = shell.run(
		{ "cargo", "build", "--workspace" },
		{ cwd = prova.root, merge_stderr = true, timeout = "1800s" }
	)
	if r.code ~= 0 then
		error("cargo build failed:\n" .. (r.stdout or ""))
	end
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
