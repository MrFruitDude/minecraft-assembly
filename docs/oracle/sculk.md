# Oracle request: sculk, vibrations and catalysts

For the owner of `tools/oracle2`. Horizon already has the recorder: `HORIZON_SCULK_FIXTURE=SCENARIOS,OUTPUT`
(`reference/horizon/crates/horizon-client/src/game/blocks/sculk_fixture.rs`). It is part of the game binary, so it needs
the `client` build and the `--resources` folder, no window interaction.

- Input, ready: `build/fixtures2/blocks/sculk_scenarios.txt` (201 scenarios, 0.4 MB). It is written by Horizon's own
  `tools/test_sculk_parity.py` (`scenarios(120, 1)`), all at origin 512, 0.
- Command: `HORIZON_SCULK_FIXTURE=<root>/build/fixtures2/blocks/sculk_scenarios.txt,<root>/build/fixtures2/sculk.txt horizon-client --resources RES`
- Output wanted: `build/fixtures2/sculk.txt`, text as the recorder writes it. One `== name` block per scenario, then
  `TICK blk|set|warn|new|level|sound|rng ...` lines for every tick on which something changed.

What it proves for us: which sensor hears what and when, power and comparator, resonance, calibrated filters, shrieker
warnings and cooldowns, darkness, where a warden is tried, catalyst blooms, every block the spreader changes, and the
level random after every tick.

Scenarios to drop if they panic: tell me the name. If the client build is too expensive now, the part with the most value
is everything whose name starts with `sensor`, `calibrated`, `shrieker` or `catalyst`.

Done: the recording is there and `build/t_sculk/run.sh` replays it. Result in docs/PARITY-blocks.md: 201 of 201 scenarios.
