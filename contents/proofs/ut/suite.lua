-- The whole ut leg is one opt-in class: conducting the deputy compiles the workspace, so it must
-- never fire because a person typed `prova`. One declaration gates every proof in this directory;
-- the `ut` profile throws it (`prova run ut`), `-s ut` is the ad-hoc door.
suite.config { switch = "ut" }

-- Do your tests start a program this workspace builds? Name it here, and it is run once, as
-- `<name> --version`, after the build and before any test. An operating system may examine a fresh
-- program the first time it starts (macOS can take many seconds), and a test that meets that wait
-- reads a slow machine as a broken program. An entry may be an argv instead: { "mydaemon", "help" }.
{% if first_run %}
require("prova.cargo").configure { first_run = { {{ first_run_list }} } }
{% else %}
--
--   require("prova.cargo").configure { first_run = { "mydaemon" } }
{% endif %}
