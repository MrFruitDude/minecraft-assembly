# Fixtures wanted by blockplace.s, blocktick.s, fluidtick.s and redstone.s

No new Rust is needed. Horizon already has the two programs, and the inputs are already generated:
`tools/blk_cases.py gen` wrote `build/fixtures2/blocks/<family>.jsonl` with the generators of Horizon's own parity
harnesses and fixed seeds. The `.jsonl` lists were removed after recording to save disk: `gen` makes them again in 20 s, byte for byte.

Please build Horizon's example `world_probe` of the crate `horizon-world` (target directory in a scratch folder, never in
`reference/horizon`) and run, with `RES` = the prepared resources folder and `F` = `build/fixtures2/blocks`:

| Command | Cases |
|---|---|
| `world_probe level_place_fixture  RES F/place.jsonl    F/place.txt`    | about 30000 placements in random 5x5x5 surroundings |
| `world_probe block_update_fixture RES F/update.jsonl   F/update.txt`   | 48000 `updateShape` and `neighborChanged` |
| `world_probe block_update_fixture RES F/random.jsonl   F/random.txt`   | 48000 random and scheduled ticks |
| `world_probe block_update_fixture RES F/redstone.jsonl F/redstone.txt` | 3000 circuits, state after every tick, torch burnout, pistons |
| `world_probe block_update_fixture RES F/fluid.jsonl    F/fluid.txt`    | 12000 single fluid ticks, 1500 water and lava scenes over time |

If one run panics on a case, tell me the case number; I will drop that case from the generator.

Also wanted, because the placement program does not cover it: `F/survive.txt` from
`world_probe level_shape_fixture RES F/survive.jsonl F/survive.txt` (30000 cases, `updateShape` plus `canSurvive`).

I turn the text into binary records myself (`tools/blk_cases.py pack`), so nothing else is needed. Everything stays in
`build/`: the files hold state ids and block names only.

## Second request: blocks used by hand

Horizon has no program for clicks, tools, buckets and bone meal, so this one is new. The Rust is ready:
`build/oracle2-in/block_use.rs` is Horizon's own `block_update_fixture.rs` with other modes (made by
`build/t_blocks/mkprobe.py`). It needs `horizon-core`, `horizon-world` and `serde_json` only, so it fits the `quick` binary:

1. Copy it to `tools/oracle2/src/quick/block_use.rs` and add `mod block_use;`.
2. Add a group: `if want("blockuse") { block_use::run(&args[1], <root>/build/fixtures2/blocks/use.jsonl, dir + "/blocks_use.txt").unwrap(); }`
3. Run `run.sh quick blockuse`. Result: `build/fixtures2/blocks_use.txt`, 41999 cases (one `case N` block each).

Cases: `tools/blk_cases.py gen use`. Modes: `use` (`Behaviours::use_item_on_branch`), `attack`, `bonemeal` (`use_bone_meal`),
`pickup` and `empty` (buckets), `fire` (`fire_can_be_placed_at`, then the fire is set). Features are not installed, so
saplings and huge mushrooms are refused there and nylium and grass place nothing: that is expected.

Spawners, trial spawners and vaults have their own page: [spawners.md](spawners.md).
