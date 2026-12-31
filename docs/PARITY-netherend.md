# World generation: the ground of the Nether and the End

Owner: features 2. Files: `src/endportal.s`, `src/inc/endportal.inc`, `test/t_dims.s`, `test/t_gendim.s`, `test/dims.inc`, `test/dim_check.py`, `test/dim_chunks.json`, `test/gendim_many.py`, `test/t_dimorder.s`, `test/dim_saved.py`, `test/t_endportal.s`, `test/endportal_check.py`. The features themselves: `docs/PARITY-features2.md`.

## What makes it

There is no second generator. The general modules take the dimension from `_wg_make(seed, w1 dim, 0, 0)`: 0 overworld, 1 nether, 2 end. The pack lacks no table.

| Part | Where |
|---|---|
| Noise settings, density functions, the End's island noise | density.s, vterrain.s |
| Nether biomes by climate points, End biomes by island noise | climate.s |
| Surface rules, bedrock, soul sand, basalt | surface.s |
| Nether carvers | carver.s |
| Lava seas (Nether, y 31 and below) | vterrain.s |
| Order, seeds and placement of the features | decorate.s |
| Fungi, vines, deltas, columns, blobs, glowstone, fire | feat_nether.s and the core features |
| Obsidian spikes, islands, chorus, gateways, platform, exit portal | feat_end.s |
| Fortresses, bastions, fossils, ruined portals, end cities | structure.s, jigsaw.s, pieces.s (structures agent) |

Both have y 0 to 255; the Nether's ground ends at 127.

## In the game

**State: in `src/worldgen.s` since 29 December 2026.** The switch between dimensions is `docs/PARITY-dimension.md`. It stays closed for players until its tests pass (decided by the lead).

| Function | |
|---|---|
| `_gen_has(w0 dim) -> w0 1/0` | whether there is a generator. Starts nothing |
| `_gen_init_dim(i64 seed, w1 dim) -> w0 1/0` | as `_gen_init`, for any of the three. 0: no generator, and nothing was freed |
| `_gen_init(i64 seed)` | the overworld, as before |

All other calls stay the same (`docs/PARITY-worldgen.md`).
- A chunk always starts at y -64. The dimension's blocks are in y 0..255, with air below and above.
- `_gen_biomes` fills those layers only and leaves the others alone.
- **Each dimension needs its own file for `_gen_store`**: the records hold only x and z.
- Only one world exists at a time. `_gen_free` returns all of its memory.

## Exit portal and platform: `src/endportal.s`

For the running level, where the features cannot be used. Blocks are read and set through the three calls of an `EO` (endportal.inc). It keeps no state.

| Function | Horizon (`game/world/end.rs`, `end_podium.rs`) |
|---|---|
| `_eport_ensure(EO*, w1 won, i32 place[3])` -> 0 found, 1 built | `ensure_exit_portal` |
| `_eport_open(EO*, w1 known, i32 place[3])` | opens it after the fight. known 1: `place` is given; 0: looks for it and fills `place`; -1: not known and the chunks are not there, so 0 61 0 |
| `_eport_place(EO*, x, y, z, w4 open)` | the podium itself |
| `_eport_level`, `_eport_ground` | the height of one that stands; the height for a new one |
| `_eport_platform(EO*)` -> blocks changed | the 5x5 obsidian platform; what stood there drops |

## Proof

"Second version": Python written by the same agent from the Rust. It finds slips, but not a misreading made twice.

| What | Against | Result |
|---|---|---|
| **Whole finished Nether chunks**, structures included: 8 areas | chunks real Horizon servers saved | **968 of 968 equal, 63.4 million blocks, 0 unequal** |
| **Whole finished End chunks**, structures included: 2 areas, an end city in each | the same | **242 of 242 equal, 0 unequal** |
| **Terrain before the features**, 166 chunks, both dimensions, seeds 42 and 1234 (`dm_ground.bin`) | Horizon | 10,878,976 blocks, 0 unequal |
| **Biomes** of the same chunks (`dm_biomes.bin`) | Horizon | 169,984, 0 unequal |
| **Decorated chunks without structures**, 23 (11 Nether, 12 End; `dm_chunks.bin`) | Horizon | 44,704 changed blocks, 0 unequal; its 167 recorded effects (85 fluid ticks, 82 marks for postprocessing) also equal. No gateway, loot or spawner is among them |
| The features one by one | Horizon (draft) | `docs/PARITY-features2.md` |
| Decorated chunks without structures: 2,132 Nether, 7,334 End, every biome | second version | about 6.5 million blocks, 0 unequal |
| Game path against chunks put together by hand, without structures | own modules | 22 places of 9 chunks, 0 unequal |
| The same with structures on the installed worldgen.s: 48 random places per dimension and 220 where an end city may stand (27 have one) | own modules | 0 unequal |
| Three dimensions in turn in one process | fresh processes | 36 chunks identical, no growth |
| Made, saved, world closed, loaded and continued, in the order 0, 1, 2, 0: 5 places (`test/t_dimsave.s`, by the owner of worldgen.s) | own modules | equal |
| endportal.s, 3,000 made-up worlds | second version | 194,383 calls, 0 unequal |

Seeds 42 and 1234, for the game path also -99. The rows "own modules" test order, height and biomes of the game path. Whether a structure is right shows in the comparison with Horizon.

### Against saved Horizon worlds

`test/dim_saved.py` makes the chunks that two Horizon servers saved (seeds 1234 and -9077, `build/mpserver/sg0` and `sg1`; sg0 was deleted for space on Dec 29, `python3 test/sg_server.py 1234` inside a ticket makes it again) in the order those servers decorated them, and compares every block. Nothing is fitted. The order matters because a chunk's features read what its neighbours' left:
- the areas one after another, as the server loaded them;
- inside an area **every forced chunk is ranked by itself**, x outer, z inner. Ranking the whole square at once, as `forced_order` does, gives only 775 of the 968 Nether chunks. The areas were built with the first rule; Horizon's present source ranks `/forceload` by the second.

1,012 Nether blocks are counted apart: the running world changed them later (fences that joined, fluids that ran, blocks marked for an update). The same test on the overworld: `docs/PARITY-worldgen.md`.

One wrong block in each of the three recordings is found. Planted errors: the 23 chunks of `dim_chunks.json` found 8 of 8, endportal_check.py 5 of 5.

**Not proven or not tested**
- Block entities, entities and ticks of whole Nether and End chunks with structures against Horizon: only blocks are compared there.
- endportal.s against Horizon: its functions are private there, so the oracle could not record them (no `dm_podium.bin`). Never run in the game.
- Several threads at once in the Nether and the End; memory after each switch in the real game.
- Anything on screen.

## Cost (M4 Max, under load)

| | Overworld | Nether | End |
|---|---|---|---|
| Nine first chunks with their neighbours, one thread, without structures | 82 to 96 ms | 25 to 65 ms | 6 to 11 ms |
| Peak memory of a process that makes a few chunks | 23.2 MB | 10.3 MB | 9.8 MB |

Memory over many changes of dimension, with structures: the live allocations after 12 worlds are the same as after 1 (1,559 pieces, 73.4 MB with the test's own buffers), and `leaks` finds none.

An empty process takes 3.7 MB. The tables of a world are 0.35 to 1.3 MB.

## Tests

From the project root. Each takes about 100 MB at most. Do not use lldb on them: it loads AppKit's symbols and takes over 1 GB.

```
sh test/t_feat.sh t_dims
uv run --no-project --with numpy python3 test/dim_check.py                      # the 23 chunks
uv run --no-project --with numpy python3 test/dim_check.py grid 1 42 10 1       # dimension, seed, radius, step
uv run --no-project --with numpy python3 test/dim_check.py cycle
uv run --no-project --with numpy python3 test/dim_check.py ref                  # against Horizon, build/fixtures2/dm_*, 2 s
sh test/t_feat.sh t_endportal && uv run --no-project --with numpy python3 test/endportal_check.py 3000
X="structure jigsaw pieces" sh test/t_feat.sh t_gendim                          # with structures
python3 test/gendim_many.py 0/2 & python3 test/gendim_many.py 1/2; wait       # 40 s
X="structure jigsaw pieces" sh test/t_feat.sh t_dimorder
for d in 1 2; do uv run --no-project --with numpy python3 test/dim_saved.py -d $d; done     # saved Horizon worlds, 5 s
build/t_feat/t_gendim 1 42 0 0 2 42 -178 -16                                    # dimension, seed, chunk x, z
```
