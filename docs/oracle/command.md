# Oracle request: command parser

It turns the expected errors in `test/t_command.s`, which were read off the Rust source, into proven ones. Not needed to go on.

- Probe: Horizon's own `command_parse_fixture` (crates/horizon-client/examples/probe/command_parse_fixture.rs), unchanged.
- `command_parse_fixture EMPTY docs/oracle/command.json docs/oracle/command.scn 4 build/fixtures2/command_parse.jsonl`
- EMPTY is an empty folder in place of the resources. With no language loaded a message is its own key, which is what the test compares, and no text of the game is involved.
- `command.scn`: 1017 lines, one command each, in the test's order; some end in a space that matters.
- `command.json`: the registries of `test/stub_cmd.s`, made up for the test, with one player "Player".
- Result: the probe's JSON lines as they are. The comparison with the test's rows is ours.

Commands our parser does not have, and completions at the root, may differ; only rows of the test count.
