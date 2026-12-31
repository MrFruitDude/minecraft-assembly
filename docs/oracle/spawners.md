# Oracle request: spawners, trial spawners, vaults

Done: `build/fixtures2/spawners.txt` is there and `test/spawner_cases.py` with `test/t_trial.s` replays it. 1249 cases compared, all
the same; what is left out and why stands in `docs/PARITY-blocks.md` under spawners. The request as it was:

For the owner of `tools/oracle2`. Horizon already has the recorder: the probe `natural_spawn_fixture`
(`reference/horizon/crates/horizon-client/examples/probe/natural_spawn_fixture.rs`), part of the example `client_probe` of
the package `horizon-client-lib`. `build/oracle2-in/natural.txt` looks like an input for the same probe, so it may be built.

- Input, ready: `build/fixtures2/blocks/spawner_cases.txt` (1700 lines, 1.2 MB): 700 spawner, 500 trial spawner and 500 vault
  cases from Horizon's own `corpus()` in `tools/test_spawner_parity.py`, `test_trial_spawner_parity.py` and
  `test_vault_parity.py`. The mode is in each line.
- Command: `client_probe natural_spawn_fixture RESOURCES build/fixtures2/blocks/spawner_cases.txt build/fixtures2/spawners.txt`
- Output wanted: `build/fixtures2/spawners.txt`, text as the probe writes it, one line per case. No Java run is needed: Horizon's
  scripts compare the same lines with vanilla.

What it proves for us: every tick's delay, spawn position and turn, block state, event, reward and player seen, the saved data at
the end, and the next draw of the level's random, which pins all draws before it. finalizeSpawn runs with a fixed random there.

Cases to drop if they panic: tell me the name. If time is short, `trial` and `vault` first.
