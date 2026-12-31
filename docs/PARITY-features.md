# World generation: features (framework, ores, trees)

Owner of `src/decorate.s` (framework), `src/feat_eval.s` (modifiers, predicates, providers), `src/feat_surv.s` (survival, shapes), `src/feat_pset.s` (position sets), `src/feat_ore.s` (ores, disk, spring, simple block, block column, selectors, top layer), `src/feat_tree.s` (trunks, roots), `src/feat_leaf.s` (foliage), `src/feat_tdec.s` (tree decorators), `src/inc/feature.inc`, `featpriv.inc`, `treepriv.inc` (private), `test/t_decorate*.s`, `test/deco_order.py`, `test/deco_chunks.py`. All other feature types: `docs/PARITY-features2.md`. Structures: `src/structure.s`.
Source: `reference/horizon/crates/horizon-world/src/worldgen`. What is proven and what is not: end of this file.

## Entry points (called by worldgen.s)

| Function | |
|---|---|
| `_dc_make(x0 WG*)` | once per world, main thread, after `_wg_make`. Compiles all JSON, sets `WG_DECO` |
| `_dc_new(x0 WT*) -> DW*` | once per worker |
| `_dc_chunk(x0 DW*, w1 cx, w2 cz, x3 PC*[9])` | decorates `table[4]`, may write to all nine |

Order of work in `_dc_make`: `_sg_make` (or `_tpl_make`) must have run, because fossils and wells look up templates at init. For tests and tools `_dc_chunk` is also there in parts: `_dc_begin(DW*, w1 cx, w2 cz, x3 PC*[9])`, `_dc_seed(DW*, w1 index, w2 step)`, `_dc_run(DW*, PF*, w2 x, w3 y, w4 z) -> w0 placed or 0, w1 anything placed`.

A source file that includes `blk.inc` must include it **before** `worldgen.inc` and `feature.inc`: both define `PC_FLAGS` and `PC_SIZE`, the last one wins, and the assembler says nothing.

Before the features of each step it calls `_sg_place(x0 DW*, w1 cx, w2 cz, w3 step, x4 table)` if that is linked.

## Conventions

- World functions: `x0 = DW*, w1 = x, w2 = y, w3 = z`, more from `w4` on. Block coordinates of the world, not of the chunk.
- Everything that evaluates something compiled: `x0 = DW*, x1 = XR*, x2 = object, w3 = x, w4 = y, w5 = z`, more from `w6` on. So a feature can hand its own arguments through. What a kind does not use is ignored (a predicate draws nothing, an int provider has no position).
- Ordinary ABI: `x0`-`x17` and `d0`-`d7`, `d16`-`d31` are lost in every call.
- A place function keeps nothing in globals. Scratch: its stack (keep a frame under 64 KB) or `_dc_tmp`.
- A compile function takes memory only from `_fc_alloc`. It panics with a clear text on JSON it does not know (`_jd_need`, `_rt_panic`), so nothing is dropped silently.
- Errors. Horizon stops a feature when it **reads** outside the 3x3 chunks; its earlier writes stay and decoration goes on with the next feature. `_dc_fail(DW*)` does that: it does not return. The world functions call it themselves. For this reason do not `malloc` in a place function.
- `XR*` is a `WorldgenRandom`: use only `_wr_*` on it, never `_xr_*`.

## Registering a type

```
FEATURE "spike", _spike_compile, _spike_place
```
`compile(x0 DD*, x1 JN*) -> x0 cfg*` gets the feature's JSON object (the fields lie beside `type`). `place(x0 DW*, x1 XR*, x2 cfg*, w3 x, w4 y, w5 z) -> w0 1/0`. No list to edit: the macro puts a record into a section that `_dc_make` reads. The same JSON may be compiled more than once.

## At init (main thread, inside a compile function)

All take `x0 = DD*, x1 = JN*` and return in `x0`. A missing optional key gives `JN* = NULL` from `_jd_get`; NULL is allowed only where stated.

| Function | Returns |
|---|---|
| `_fc_alloc(DD*, x1 bytes)` | zeroed memory, 16-aligned, lives as long as the world |
| `_fc_state` | `w0` state id from `"minecraft:x"` or `{id, properties}`; the default state fills the rest |
| `_fc_prov` | block state provider: a state as above, a named provider, or any provider type. NULL -> NULL |
| `_fc_pred` | block predicate. NULL -> always true |
| `_fc_rule` | rule test |
| `_fc_int`, `_fc_float`, `_fc_height` | providers; a bare number is a constant |
| `_fc_blocks` | block set from `"#tag"`, a name or an array. Test a state with `BSHAS`. NULL -> empty |
| `_fc_blocklist` | `{u32 count, u32 block ids...}` in vanilla's order (for a random member of a tag) |
| `_fc_placed` | placed feature: a name or `{feature, placement}`. NULL -> NULL |
| `_fc_feature` | configured feature: a name or an object |
| `_fc_find_placed(DD*, x1 cstr)` | the same by name, `"minecraft:oak"`; 0 when the pack has none. Also after `_dc_make`, main thread |
| `_fc_find_feature(DD*, x1 cstr)` | configured feature by name, or 0 |

## Evaluating

| Function | |
|---|---|
| `_fe_state` -> `w0` | the provider's state at the position; the block already there when the provider has none |
| `_fe_state_opt` -> `w0` | the same, but -1 when it has none |
| `_fe_pred` -> `w0` | 1 or 0 |
| `_fe_rule(.., w6 state)` -> `w0` | rule test on a state at the position |
| `_fe_int` -> `w0`, `_fe_float` -> `s0`, `_fe_height` -> `w0` | a sample |
| `_fe_int_min`, `_fe_int_max`, `_fe_float_min`, `_fe_float_max` | bounds, `x2` = object, no draw |
| `_fe_place` -> `w0` | places a placed feature: runs its modifiers from the position, 1 if anything was placed |
| `_fe_feature` -> `w0` | places a configured feature exactly at the position |

`_fe_place` is also what the pool element `feature_pool_element` needs: `_fc_find_placed` at init, then `_fe_place(DW*, XR* the structure's random, PF*, x, y, z)`. The structure's random must then be a `WorldgenRandom` on Xoroshiro; for another kind tell me.

## Random (additions to `_wr_*` of rng.s; `x0 = XR*`)

`_wr_int` -> w0 any 32 bits. `_wr_bool` -> w0. `_wr_gauss` -> d0. `_wr_between(w1 min, w2 max)` -> w0, both ends included. `_wr_reseed(x1 seed)`: set_seed, which keeps a pending gaussian (unlike `_xr_seed`). `_dc_shuffle(XR*, x1 array, w2 count, w3 bytes per entry: 4, 8, 12 or 16)`: Util.shuffle.

## World

| Function (`DW*, x, y, z`, ..) | |
|---|---|
| `_dc_get` -> `w0` | state. Void air above and below the world. Outside the 3x3: `_dc_fail` |
| `_dc_set(.., w4 state, w5 UPD_*)` -> `w0` | 1 written, 0 outside the 3x3 chunks. Updates the four live heightmaps, drops the block entity of a replaced block, marks mushrooms, soul sand and magma |
| `_dc_setraw(.., w4 state)` | only the block, as ores do. No heightmaps |
| `_dc_destroy` -> `w0` | destroyBlock without entity: 0 on air |
| `_dc_heightat(DW*, w1 PH_*, w2 x, w3 z)` -> `w0` | first free y. The two `_WG` maps are frozen after the terrain |
| `_dc_biome` -> `w0` | biome id at the block, with the zoom |
| `_dc_warmb(.., w4 biome)`, `_dc_freezesb(.., w4 edge, w5 biome)`, `_dc_snowsb(.., w4 biome)` | the three below for a caller that knows the biome. `_dc_warmb` reads only `DW_WG` and `DW_DD` |
| `_dc_warm(.., )` -> `w0` | 1: too warm for snow and ice at this position (`warmEnoughToRain`) |
| `_dc_freezes(.., w4 edge)` -> `w0` | `shouldFreeze`; edge 1: only beside something that is not water |
| `_dc_snows` -> `w0` | `shouldSnow` |
| `_dc_info2(DW*, d0 x, d1 z)` -> `d0` | `Biome.BIOME_INFO_NOISE` |
| `_dc_mark` | mark for post-processing |
| `_dc_markabove` | `markAboveForPostProcessing`: up to two blocks above, stops at air |
| `_dc_put(.., w4 state, w5 UPD_*)` -> `w0` | places a block with what belongs to it: both halves of a double plant, the sides of a pale moss carpet |
| `_dc_guard(DW*, x1 fn, x2 ctx)` -> `w0`, `w1` | runs `fn(DW*, ctx)`; `w0` 0 when `_dc_fail` stopped it, else 1 and `w1` its result. Guards nest |
| `_dc_btick(.., w4 state, w5 delay)`, `_dc_ftick(.., w4 1 water or 2 lava, w5 delay)` | scheduled ticks, in order. Inside `_dc_chunk` the delay is stored as 0, as Horizon's proto chunks do |
| `_dc_be(.., x4 NBT, x5 bytes)` | block entity record, copied: the payload of its compound with the end byte (`PX`). One `free` of the PX frees both |
| `_dc_ent(.., x4 NBT, x5 bytes)` | entity record, the same way |
| `_dc_survives(.., w4 state)` -> `w0` | `canSurvive` |
| `_dc_sturdy(.., w4 direction)` -> `w0` | `isFaceSturdy` (full) of the block there |
| `_dc_attach(.., w4 direction)` -> `w0` | the block there holds a multiface block on that face (`canAttachTo`) |
| `_dc_occludes(DW*, x, y, z)` -> `w0` | `canOcclude` of the block there; it takes no direction |
| `_dc_shapeface(.., w4 direction, w5 UPD_*)` | `updateShapeAtEdge` for one face pair |
| `_dc_fromshapes(.., w4 state)` -> `w0` | `updateFromNeighbourShapes`: returns the state, writes nothing |
| `_dc_tmp(DW*, x1 bytes)` -> `x0` | scratch, not cleared, 16-aligned. Freed when the top-level feature ends |
| `_dc_tmpmark(DW*)` -> `x0`, `_dc_tmpfree(DW*, x1 mark)` | give scratch back earlier |

NBT for `_dc_be` and `_dc_ent` is made by whoever places the thing (loot table and its seed, spawner, gateway: features 2). `_dc_be` replaces an earlier record at the position.

Fluid and collision questions have no function: `SFLAGS` gives the fluid flags of a state, `STATEREC` the rest (`SF_FULLCOLL`, `SF_COLLIDES` clear = no collision, `SF_SOLIDRENDER`, `ST_FLEVEL`). `DW_MINY`, `DW_TOPY`, `WG_SEA`, `WG_SEED`, `WG_MINY` and `WG_HEIGHT` (the generator's heights) are fields.

## Set of positions in Java's order (`src/feat_pset.s`)

`_ps_init(PS*, DW*)`, `_ps_add(PS*, w1 x, w2 y, w3 z) -> w0 1 new`, `_ps_has(PS*, x, y, z) -> w0`, `_ps_list(PS*, x1 i32[4] out) -> w0 count`: x, y, z, 0 per position in the iteration order of `HashSet<BlockPos>`. `PS` lies on the caller's stack (`PS_SIZE`), its table in the scratch of the DW. The code comes from features 2.

## State

Everything in the brief is written: decoration order of features and seeds, all placement modifiers, predicates and providers, ores, disk, spring, simple block, block column, selectors, top layer, and every trunk, foliage and root placer and tree decorator. No feature type of this part is reported as unported at init in any dimension.

### The order of chunks decides the result

A chunk's features read what its neighbours' features left, and a failed tree or a blocked ore changes every later draw of that feature in that chunk. In dense forest this runs on from chunk to chunk. So a comparison in any other order than the server's says nothing, and two runs of Horizon with one seed can differ (up to about 20,000 blocks in 121 chunks of seed 5).

- Around a player the order is `vanilla_order` (`decoration_order.rs`), which the server's threads do not keep exactly: a few chunks are decorated later.
- `/forceload` loads one chunk after the other and waits for each (`set_forced_loaded`), x outer, z inner. So the order is that of one ticket at a time, not `forced_order` over the whole square. It is exactly repeatable, which makes such worlds the best reference: `-f 1` in `test/deco_chunks.py`.
- No state goes from one chunk to the next inside a worker: 169 chunks for each of 5 seeds stay the same when unrelated chunks are decorated in between.

### Compared with chunks that real Horizon servers saved

`test/deco_chunks.py` makes whole chunks (terrain, carvers, structures, features) and compares every block. What the running world did afterwards is counted apart, not as unequal: fluids that ran, leaves that ticked, grass that spread, sand that fell, fences that joined, and blocks marked for post-processing (glow lichen or a bush whose support a later feature removed). These classes are recognised by the pair of blocks (`kind` in the script), so a wrong block that looks like one of them would be hidden there.

**World loaded with `/forceload`, seed 1234. The order is known, nothing is fitted.** Areas of 11x11 chunks, 11.9 million blocks each in the overworld, 7.9 million in the Nether.

| Area (middle chunk) | Chunks equal apart from later world changes | Unequal blocks |
|---|---|---|
| Overworld, 24 areas alone: -108,75; -13,-107; -16,51; -23,-10; -254,-629 (pale garden); -29,-25; -403,-179 (pine taiga); -66,129 (swamp); -67,-23; -79,35; -84,419 (badlands); -94,-24 (spruce taiga); -98,123 (snowy); 125,-72 (bamboo jungle); 175,-87 (jungle); 3,-59; 5,60; 56,160 (cherry); 60,-16 (savanna); 64,-182 (dappled forest); -154,402 (desert temple); 131,-54 (jungle temple); 8,-127 (mansion); 86,-162 | 121 of 121 each | 0 |
| 5,60 and 13,60, which touch, in the order they were loaded | 209 of 209 | 0 |
| Seven areas around spawn that touch, in the order they were loaded (monument) | 566 of 566 | 0 of 55.6 million |
| 125,-72, then 136,-71 (bamboo jungle), which touch | 242 of 242 | 0 |
| 560,0 | 119 of 121 | 4: moss carpet and azalea here, water there |
| 138,96 | 119 of 121 | 2: orange tulip here, water there |
| Nether -26,-27 (basalt deltas, wastes) | 121 of 121 | 0 |
| Nether 14,8 (fortress), then 4,-4 (wastes, crimson forest, soul sand valley), which touch | 242 of 242 | 0 |
| End -57,-55 (highlands, midlands, barrens, small islands, End city) | 121 of 121 | 0 |

Examples of what is counted apart, and of the chunks equal without that:

| Area | Equal in every block | Counted apart |
|---|---|---|
| 3,-59 | 81 of 121 | 274 fluid ran, 59 joined |
| 86,-162 | 104 of 121 | 20 fluid ran, 39 joined |
| 125,-72 then 136,-71 | 229 of 242 | 29 fluid ran, 14 joined, 6 marked |
| Nether 14,8 then 4,-4 | 208 of 242 | 581 joined |

"Joined" are fences, walls, panes and stairs of structures that take their shape from a neighbour later. In six runs (3,-59; 86,-162; 131,-54; 8,-127; Nether 14,8 then 4,-4; End -57,-55) all 723 of them carry a mark in `PC_MARKS`, so the game is told to join them. Fluids that ran depend on the scheduled ticks, whose lists were not compared in these worlds; the ones without a mark are bubble columns over magma or soul sand, and water that spread.

The 6 blocks left look like water that ran over a plant; that was not followed further.

Areas that touch must be made in the order they were loaded: `-c 14,8,3:4,-4,3` (middle and radius of each). The other way round, the two Nether areas have 34 unequal blocks and the two bamboo jungles 87,098.

**Worlds a player walked in. The order is only known roughly**, so these say less. "Order found" means that `build/t_decorate/front.py` moved single chunks in the order until the saved blocks came out: a fit to the saved result.

| Seed | Chunks equal, documented order | Order found |
|---|---|---|
| -7 | 144 of 169 | 169, the same as below, 17 blocks left |
| 987654321 | 114 of 169 | 169, up to 6 blocks allowed per chunk, 14 blocks left |
| 1891623539983467248 | 151 of 169 | 168, the same, 28 blocks left |
| 42 | 82 of 169 | 152 when the search was stopped |
| 77 | 107 to 114 of 169 | not searched |

A section without any block other than air reads as plain `air` in Horizon, also where a carver or a cave feature stored `cave_air` (`terrain.rs`, `non_air == 0`). `_dc_get` does the same; the stored `PC_BLOCKS` keep the `cave_air`. The comparison reads them by that rule. It concerned 87 blocks in one section of area 86,-162.

### Speed

Milliseconds per decorated chunk on one thread, structures included, 7 runs each: seed -7 0.33 to 0.34, seed 987654321 0.44 to 0.46, seed 42 0.45 to 0.47. Nether 0.07 to 0.10.

### Against Horizon's own features (`fc_*.bin`, 2026-12-29)

Horizon placed the same features on the same terrain, without structures; every changed block, scheduled tick, mark and block entity and the next random number were compared (`docs/oracle/features.md`).

| What | Compared | Different |
|---|---|---|
| Order of features per step | 239 | 0 |
| Sine, cosine, square, root as the features use them | 16,512 values | 0 |
| One placed feature alone on real terrain, 80 chunks of all biomes but eroded badlands | 3,714 runs, 432,119 blocks, 16,218 ticks and marks | 0 |
| One configured feature in a small made-up world, 169 features | 3,082 runs, 264,824 blocks | 0 |
| Whole chunks, 60 alone and 6 areas of nine | 477,091 blocks, 13,982 ticks and marks | 0 |
| The four heightmaps of those 66 middle chunks | 67,584 heights | 0 |

Two mistakes came out and are corrected: a chunk being generated must keep no tick delay (we kept 1 for leaves and 5 for water; `DW_GEN`; the level runs a tick whose time is now or past, read in `level.s`, not watched in the game), and `no_op` counts as placed. The bees in a nest are compared by `test/feat_bees.py` (348 trees with a chance of bees, 49 nests, all equal), because the fixture lists bees one by one.

### Not tested

- Features that placed nothing in any run, so that only their random numbers and their refusal are compared. Alone on terrain 153 of 236 placed something; most of the others did in the made-up worlds. In neither: `spring_lava_frozen`, `spring_open`, `spring_delta`, `disk_grass`, `patch_soul_fire`, `warm_ocean_vegetation`.
- The NBT of block entities beyond what the fixtures hold (loot table and seed, spawner, gateway, bees).
- What the running game does with the marked blocks (`PC_MARKS`).
- Eroded badlands: in no compared chunk. The fixtures cover every other biome with one or two chunks, the saved worlds 52 of 68 with many.
- The exact order of chunks around a player.

### Tests

```
sh test/t_decorate.sh t_decorate && build/t_decorate/t_decorate   # t_decorate: 0 failures. All three dimensions compiled, block access, guards, ticks, seeds
sh test/feat_fc.sh                                   # everything against Horizon's fc_*.bin: all equal (15 s, no slot needed)
python3 -I test/deco_order.py                        # order of features per step: 197, 37 and 5 features equal
sh test/t_decorate.sh t_decorate_chunks
uv run --no-project --with numpy python3 test/deco_chunks.py -w sg0/server/world -d 0 -a 125,-72 -m 5 -f 1   # whole chunks against a saved world; options in the script
```

Live heightmaps: the four of every decorated chunk equal a fresh count over its blocks (173,056 heights per area, 763,904 around spawn, 0 wrong; leaving out one map's update gives 490 wrong).
