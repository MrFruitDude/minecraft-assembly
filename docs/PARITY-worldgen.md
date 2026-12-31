# World generation

## In the game: `src/worldgen.s`

It makes the chunks the game loads: terrain, biomes, surface, carvers, features and structures of the overworld.

| Function | |
|---|---|
| `_gen_init(i64 seed)` | `_gen_init_dim` for the overworld: starts a world and ends the one before. Main thread, no thread in `_gen_chunk` |
| `_gen_init_dim(i64 seed, w1 dim) -> w0 1/0` | the same for 0 overworld, 1 nether, 2 end. The running world before it ends. 0: no such dimension, or it is open beside the running one, which goes on |
| `_gen_has(w0 dim) -> w0 1/0` | whether `_gen_init_dim` makes its ground. Starts nothing |
| `_gen_world() -> WG*` | the world of the dimension the thread works for (`_dim_here` in rt.s), 0 when its generator is not open. Any thread, no lock |
| `_gen_store(cstr path) -> 0/-1` | the file for unfinished chunks, a different one for each dimension: records are found by x and z only. After `_gen_init`. Without it they are lost when the player leaves them |
| `_gen_spawn(i32 out[3], w1 view distance)` | the world spawn of a new world. After `_gen_store`, before the stream starts |
| `_gen_center(w0 cx, w1 cz, w2 radius)` | the player's chunk and view distance: they decide the order of decoration. Radius up to 26, or -1: nobody is there, only the areas count. Whenever one changes. Does nothing without a world |
| `_gen_areas(const i32 *list, w1 n)` | more places: chunk x, z, radius each (1 to 26, 0 = free). Any number, any distance apart. For guests of an open world, portals, the dragon's island. The whole list whenever one changes; an area that keeps its index and its numbers costs nothing. `n` 0 when all have gone |
| `_gen_chunk(chunk*) -> w0` | 1: blocks, heights, `CH_MAXY`, biomes, `CH_DIM` and `CH_SIDE` are filled. 0: too far from the centre by now, nothing written. Any thread; the dimension is the one it works for, and the game stops when that one is not open |
| `_gen_free()` | writes what must be kept and gives all memory back. After `_stream_shutdown`, before `_save_close` |
| `_gen_pack()` | packs all unfinished chunks nobody uses. Happens by itself 10 to 20 s after the last chunk; the call is for tests |
| `_gen_lend() -> x0 WT*, x1 ticket`, `_gen_return(x0 ticket)` | a worker for a question outside a chunk, such as `/locate`. Any thread that holds none. x0 0 without a generator. Both before the next `_gen_free` |
| `_gen_stats(u32[7])` | unfinished chunks now, at most, made, decorations, lost, written to the file, read back |
| `_gen_biome_hook(fn **)` | puts `_gen_biome` into `_spawn_biome_fn`. Before `_al_init`, which copies the pointer |
| `_gen_biome(LVL*, w1 x, w2 y, w3 z) -> w0` | the pack's biome of a block, caves included. Main thread. A chunk that brought its own biomes keeps them (`_save_biome`) |
| `_gen_biomes(w0 cx, w1 cz, u16 *out) -> w0 1/0` | the biome of every block of a chunk, for save.s. Any thread. 0.33 ms |

### Several generators at once

Up to three can be open, one for each dimension, and work at the same time. A `GEN*` names one.

| Function | |
|---|---|
| `_gen_open(i64 seed, w1 dim) -> GEN*` | opens one beside the others. 0: no such dimension, or it is open already. Main thread; the others may be at work |
| `_gen_close(GEN*)` | writes what it must keep, gives its memory back. Main thread, when no job of that dimension is left; the others may be at work |
| `_gen_use(GEN*)` | which one is "the running one" for the names without a GEN* on the main thread |
| `_gen_chunk_of(GEN*, chunk*)`, `_gen_center_of(GEN*, cx, cz, radius)`, `_gen_areas_of(GEN*, list, n)`, `_gen_store_of(GEN*, path)`, `_gen_biomes_of(GEN*, cx, cz, out)`, `_gen_lend_of(GEN*)`, `_gen_stats_of(GEN*, out)`, `_gen_pack_of(GEN*)` | as the names without `_of`, for that one. `_gen_return` gives a worker back to its owner by itself |

- **Which one the old names mean.** `_gen_chunk`, `_gen_world`, `_gen_lend`, `_gen_biomes`: that of the dimension the thread works for. `_gen_biome`: that of `LVL_DIM`. `_gen_init`, `_gen_free`, `_gen_store`, `_gen_center`, `_gen_areas`, `_gen_origin`, `_gen_spawn`, `_gen_pack`, `_gen_stats`: the running one. A test that opens the nether or the end calls `_dim_as(dim)` first.
- **Inside worldgen.s** x28 is the GEN* everywhere below the entry points. The three blocks are static, because the timer that packs unfinished chunks can come back to one that was closed.
- **Memory.** Each world has its own malloc zone. A thread takes from the zone of the worker it holds (`_wa_as`, done by `gw_take` and `gw_give`), else from that of the dimension it works for. A worker goes back on the thread that borrowed it.
- **Shared by all worlds**: tables that depend on the pack alone. They are filled once, or under a lock of their own (`dk_sets`).

## Wiring (one step)

1. `patch -p1 < build/patches/worldgen.patch`. It is made against the files of the moment by `python3 build/t_worldgen/mkpatch.py`; when one of them has changed, run that again first. It stops with a message when a place it looks for has gone.
2. `terrain.s` and `features.s` leave MODS, so `_terrain_surface` and the old generator are gone. MODS gains `worldgen vterrain climate surface carver decorate feat_cave feat_end feat_eval feat_leaf feat_misc feat_nether feat_ore feat_pset feat_surv feat_tdec feat_tree template structure jigsaw pieces` (`density` is there already). INC gains `worldgen.inc`, `feature.inc`, `feat2.inc`, `featpriv.inc`, `treepriv.inc`, `structure.inc` and `piecetab.inc`.
3. What the patch changes:
   - main.s: `_gen_biome_hook` before `_al_init`; `Lgen_world` (generator + file of unfinished chunks) for new worlds, opened ones and those another player began (`Lworld_guest`); the spawn of the save, else vanilla's; `_gen_free` after `_stream_shutdown`; `_lvl_sim` from the option `simulationDistance` before each `_lvl_tick`. It was never set, so blocks ticked in the whole view. It has one centre, the local player: with players from outside, `level.s` needs a list (PARITY-serve.md).
   - stream.s: a new chunk is saved at once by the thread that made it; `_gen_center` when the centre moves; `_gen_chunk` may answer 0; the hurry for changed light holds for the 49 nearest chunks only; light buffers are freed when no light is due; freed memory goes back to the system once after loading.
   - tests: `t_stream.s` and `t_besave.s` get the new entry points; `e2e_survival.py` looks for its places (`e2e_places.py`) instead of having them fixed.

**Worlds of the old generator** keep their chunks. New ones begin beside them with a step.

`CH_BIOME` is the pack's biome id + 10, at the top block of each column. All memory of a world is in one malloc zone (`_wa_malloc` and `_wa_calloc` in density.s; plain `free` and `realloc` work on it), so modules need no free function.

**Decorators.** `_dc_make`, `_dc_new`, `_dc_chunk`, `_sg_make` and `_sg_begin` are called through weak stubs. Linking decorate.s or structure.s is enough. Without a decorator the terrain goes straight into the chunk and nothing below is used.

**Store.** Decoration writes into the eight neighbours, so a chunk is finished when it and all eight are decorated. Until then it is a proto chunk (`PC` in worldgen.inc). A thread that wants a chunk makes whatever is missing, one step at a time, and sleeps only while others hold everything it could do. Decorated: up to ring 3 of the stream; protos: to ring 4; dropped outside ring 5.

**Order.** A chunk waits for each undecorated chunk within two of it that comes earlier in vanilla's order around the player (`decoration_order.rs`), so the number of threads cannot change a block. As in vanilla, the way the player walks can.

**Several players.** `_gen_areas` adds places to the centre. Ground there is decorated in the order it would have if its player were alone. Where two areas touch, the centre's order holds, so a chunk between them can differ from both. Areas may lie any distance apart, also 64 chunks or a multiple: chunks that share a place in the table of unfinished chunks hang in a chain there. Each area has its own order, made when a chunk near it is first wanted. A radius above 26 stops the game with a message. The caller is `_stream_area` in stream.s (`build/patches/stream-area.patch`): slots 0 to 7 for guests, 8 for the level itself. Ticks: `_lvl_sim_more`, in level.s.

**Rest.** When no chunk was wanted for 10 s, a system thread packs the unfinished chunks in memory (zlib, 60 to 200 KB become about 5) and gives the workers' scratch memory back. `make` unpacks what is needed again. It stops as soon as a chunk is wanted. A thread that only waits holds no worker.

**File.** An unfinished chunk that already holds a neighbour's blocks cannot be made again alone. When the player leaves, it goes to `horizon_asm_unfinished.bin` in the world folder and comes back from there. Horizon keeps such chunks in the regions; other programs do not read this file, so in vanilla a tree at such a rim is cut. Free records are used again.

**Saving.** The worker that generated a chunk saves it at once, for the same reason.

**Updates.** Marked blocks go into `CH_SIDE` as the list "PostProcessing", as in Minecraft's files; postgen.s handles them once the chunk is lit and has all neighbours. Ticks that features order themselves stay in `fluid_ticks` and `block_ticks`. See "Marked blocks".

**Old worlds.** A chunk that is in the save is loaded as it is. At its edge the new terrain begins with a step; there is no blending.

**Nether and end.** Chunks always start at y -64, the generator's blocks at the dimension's lowest layer (0 in both). `GS_SHIFT` is the difference. Layers outside the dimension are air. `_gen_biomes` leaves those layers of its buffer alone. Written by the features 2 agent, checked and installed by world generation.

| what | result |
|---|---|
| `test/t_dimsave.s`: 9 chunks made and saved, world closed, 16 more made around them in a second session, against 25 made in one go; dimensions 0, 1, 2, 0 in one process; in both sessions everything unfinished is packed after each chunk | 5 places (3 since the packing), all blocks equal, biomes of the files too |
| `test/t_gens.s`: up to three dimensions at work at the same time, opened and closed while others work, files of unfinished chunks, borrowed workers | five places, 24 rounds each at four of them, with the packing timer at 10 s and at 1 ms: every chunk has the blocks, heights, marks and block entities it has when its generator is alone, 0 failures |
| the same test against three faults made on purpose | one memory zone for all and workers given to the running world: noticed every time. One work area for the order: noticed in 2 of 3 runs, it depends on timing |
| the running game with these files against the one before (seed 42, view distance 4, nether, end twice, overworld) | End 274 of 274 chunks equal; overworld 26 blocks and nether 6 blocks differ, all of them growth, fire or nylium, as between two runs of one build |
| the same, before and after areas could lie anywhere | End 274 of 274 chunks equal; overworld 12 blocks and nether 16 blocks differ, all of them growth or nylium |
| cost in the running game (seed 42, view distance 12; 6 runs of each build in changing order, median and range): before both changes, several generators, areas anywhere | peak memory 1,007 (1,001 to 1,014), 1,012 (996 to 1,017), 1,010 MB (1,000 to 1,018); ready 678, 716, 697 ms (557 to 1,062 over all); CPU while standing 43, 44, 44 %. No difference outside the noise |
| `test/t_gendim.s` with `test/gendim_many.py`: against the modules called one by one | 364 places (48 overworld, 48 nether, 268 end), all equal; run again with the worldgen.s of 02:07 |
| Nether and End of the running game against Horizon's own (one visit to 8,8 in the nether, 100,0 and 1208,40 in the end; view distance 4; seeds 42 and 1234; `dims.sh`, `dimcmp.sh`) | End: 548 of 548 chunks equal. Nether, before the marks were handled: 178 of 274 equal, 850 blocks differ, 466 of them fences. Since then, seed 42 alone: 94 of 137 equal, 203 blocks differ: lava that flows, nylium that ticks, one weeping vine, and 32 fences that wait, see "Marked blocks". Seed 1234: 99 of 137 equal, 212 blocks differ: lava and nylium, no fences |
| The switch in the running game, seed 42: 0-1-0-1-2-1-0-2-2 against one visit | the same ground: End 274 of 274 equal, nether apart from 94 blocks of lava and nylium. Arrival 0.01 to 0.45 s. Memory 748 MB at most, 603 at the end |

Tests: `TN=worldgen tools/t.sh worldgen carver surface climate vterrain density rng noise jmath pack json world blocks nbt`

| what | result |
|---|---|
| blocks through `_gen_chunk` against the oracle | 1,081,344 of 1,081,344 (11 chunks) |
| six heightmaps of a proto | 91,136 of 91,136 columns |
| marked fluids handed over as ticks (`build/t_worldgen/sides.py`) | 1,774 of 1,774 (29 chunks) |
| order of decoration against a separate Python version | 8 centres, every place |
| store with 1, 2, 4, 8 threads and a test decorator, against a serial run | 137 of 137 chunks each |
| walking away, closing the world, coming back (6 visits, 3 sessions), everything packed in between | 221 of 221 chunks hold each neighbour's blocks once |
| eight threads while the player walks and jumps, `_gen_pack` at each step | nothing hangs, 123 protos at once |
| the list `PostProcessing` of post.patch against the ticks of today, seeds 42 and 1234 (`post/run.sh`) | 150 chunks, 6,865 marks (6,220 overworld, 645 nether, none in the end): each mark once in the list and nowhere else, the features' own ticks still there. In the tree since 04:39 |
| `test/t_areas.s`: 9 chunks around each of two players, against each alone (`build/t_worldgen/ar.sh`) | 4 pairs of places 38 to 40 chunks apart, dimensions 0, 1, 2: equal; also exactly 64 apart. 8 apart: one of 18 chunks differs, see "Several players" |
| `test/t_far.s`: 6 places on the same spots of the table (64, 128, 320 chunks apart), an area that moves, 3 threads while a seventh area comes and goes, and 1,000 areas (`build/t_worldgen/far/one.sh`) | 7 places, dimensions 0, 1, 2: every chunk as with a player alone, 294 unfinished chunks made in both cases. Place by place it takes the same time as alone. Changing the place after every chunk costs up to 10 % in the overworld and about 60 % in the End (0.6 ms per chunk). The version before: 1,938 to 2,058 made, 6 to 7 times as long as alone, wrong chunks. Among 1,000 areas a chunk takes as long as without them |
| 8 worlds one after another | no growth |

## The whole game against Horizon

New worlds of the real test build (offscreen), five seeds: 42, 1234, -7, 987654321, 1891623539983467248. Horizon's worlds are those of the released program nightly-2026-12-28 (`build/t_worldgen/ref/game/saves/ref<seed>`), which is a little older than our reference source.

| what | result |
|---|---|
| world spawn | 5 of 5 equal |
| biome of every block in the saved files (`cmpb.py`) | 685 of 685 chunks equal (137 per seed) |
| the same biomes after loading, and after saving and loading again (`test/t_biosave.s`) | 101 + 137 + 137 chunks, every block (seeds 42, 1234, -7) |
| ores in 49 chunks around spawn, seed 42 | the numbers of all seven kinds equal |
| blocks, 81 chunks around spawn, without what a running world changes later (`three.py`) | see below |
| game against the decorator alone (`test/deco_chunks.py`) | 0, 0, 0, 2 and 8 blocks, all from fluids or growth |
| two runs of one seed, 698 chunks each | seed 42: 26 blocks, seed 1234: 13; all growth (kelp, cave vines, grass) |
| `e2e_survival.py`, seeds 42 and 1234 | all passed: tree, tools, furnace, night, save and return |
| `e2e_iron.py`, seeds 42 and 1234 | all passed: iron found in a cave, dug, picked up |

Blocks that differ from Horizon in 81 chunks (7,962,624 blocks): 1234: 13. 1891623539983467248: 7. -7: 1,723. 987654321: 1,562. 42: 10,072.

**Why the last three differ.** Trees and structures that overlap depend on the order of decoration. For -7 a single chunk, 3 west and 4 north of the middle, was decorated later in Horizon's world than its source says; with that one moved, 5 blocks remain. For 987654321 and 42 single chunks explain most of it too (647 and 2,603 remain), not all. We follow the source. The cause of the late chunks is not known. Horizon repeats -7 exactly, but two of its own runs of seed 42 differ in 4,189 blocks at the rim.

**Going on with a world of Horizon** (copies of the seed 42 and 1234 worlds, opened with a wrong `--seed`): seed, spawn and player come from the save. All its finished chunks (169 and 845) stay as they are, apart from leaf distances and fluids (`cmpw.py`). New chunks six or more away from them equal those of a fresh world (`ring.py`): 347 of 349 chunks, 4 blocks of growth. Only the world of seed 42 has such chunks; around the other everything new lies within four. 

**The seam beside them is closed** since save.s has `_save_load_proto` (its own test: `test/t_proto.s`). Horizon keeps what spilled over in its unfinished chunks (status `features` and `terrain`). `pc_make` now goes on with those: blocks, marks, ticks, block entities and entities (`pc_resume`, after `restore_proto` in vanillagen.rs); structures are found again from the seed, and so are the biomes: Horizon takes `noise_biomes` from such a chunk, we do not, which differs only if another generator made it. Measured in a full build of 02:19, 29 December. Tree blocks that end exactly at the border of Horizon's finished chunks (seed 42, `seam.py`): 77 % before, 34 % now, and 34 % one block further inside. Blocks that differ from a fresh world in rings 1 to 4: 141,812 before, 90,035 now (42), 69,124 before, 22,643 now (1234). No ore is among the most frequent ones any more; what is left is trees whose order differs, as between any world of ours and Horizon's. All 19 block entities of those chunks are there again, but for one suspicious gravel that fell, as in vanilla. A second opening changes only running water. Worlds of Minecraft itself were not tried.

**Changed in `e2e_survival.py`:** after death nothing may be missing, more is allowed (once two arrows lay there too). The wait for a zombie that stands alone on level ground is 24,000 ticks instead of 7,200.

**Not measured:** frame times while flying fast through new terrain.

**Not compared with Horizon:** desert_well, sulfur_spring, both fossils, rooted_sulfur_spring, rooted_azalea_tree (no chunk of ours had one); features and structures of nether and end; the content of chests; places far from spawn, except for terrain (the oracle's chunks).

### The order in areas loaded with `/forceload` (features 2, 29 December 2026)

`test/dim_saved.py` compares all 102 areas that two Horizon servers saved (seeds 1234 and -9077, 11x11 chunks each, structures included). The rule that gives their order, with nothing fitted: the areas in the server's sequence (`build/t_sg/located_*.json`), and inside an area **each forced chunk ranked by itself**, x outer, z inner (`rank_forced` of one chunk), not the square at once (`forced_order`).

| | Chunks equal | Blocks unequal |
|---|---|---|
| Nether, 8 areas | 968 of 968 | 0 |
| End, 2 areas | 242 of 242 | 0 |
| Overworld, 90 areas | 10,868 of 10,890 | 34 |
| Overworld, chunk -5,1 (seed 1234): the world spawn | 79 of 121 | 4,574 |
| Overworld, 136,-71 (seed 1234), bamboo jungle, made after 125,-72, which it touches (`test/deco_chunks.py`) | 242 of 242 (both areas) | 0 |

- **Spawn:** something was loaded there before. With a player's order around chunk -1,-1 and view distance 2 first (`PLAYER=-1,-1,2`), 95 of 121 are equal. So the order at the spawn is close to that, but not found.
- **Jungle:** loading order. Its area touches 125,-72, which the server loaded 25 seconds earlier. Made alone (`dim_saved.py`), only 1 of 121 chunks is equal. Areas that touch have to be made in the server's order. The 34 blocks above were not looked at again with this in mind.
- A section of 16 layers that holds only kinds of air is saved without its `cave_air` (141 blocks in two chunks).
- For a player (seeds 42 and 987654321) this rule does not apply directly. What it shows: Horizon keeps a rank once given, and when the ranks are given decides the order. A player's area may have been ranked several times, for a smaller view distance or an earlier place first. Not tested.

### Marked blocks: fences that join (closed 29 December, 04:39)

Features and structures mark blocks for `postProcessGeneration`. Vanilla and Horizon (`postprocess.rs`) go over them once, when the chunk is lit and its eight neighbours are there: a fluid gets a tick, any other block the shape its neighbours give it. `extras` writes the marks as "PostProcessing" into CH_SIDE, as in Minecraft's files (list 0 is the dimension's lowest section). `_pg_tick` and `_save_post` in postgen.s (owner of save.s) handle them in the live world. Before, each mark became a tick at once, which does nothing for a fence.

Seed 42 in the real game against Horizon, view distance 4 (`fen.sh`, `left.py`): differing fences in the nether 466 before, 32 now, in overworld chunks near spawn 35 before, 4 now. All 32 and one of the 4 are in outer chunks that have not had all neighbours yet: their marks are in the save and wait. Three oak fences of a mineshaft at (4, 3) and (4, -1) stay different, cause unknown.

## Cost

New world, view distance 12 (657 chunks), 20 ticks a second, one run each, alone in the machine's job queue. The old one is a build of the whole game from before this step, so small parts of the difference belong to other modules:

| | old, seed 42 | this one, seed 42 | old, seed 1234 | this one, seed 1234 |
|---|---|---|---|---|
| ready | 0.13 s | 0.95 s | 0.09 s | 1.29 s |
| chunks per second | 5,170 | 690 | 7,260 | 510 |
| memory at most | 834 MB | 1,251 MB | 851 MB | 1,047 MB |
| memory after loading | 674 MB | 1,244 MB | 693 MB | 1,043 MB |
| quads | 248,000 | 655,000 | 239,000 | 396,000 |
| CPU of one core, first second | 3 % | 68 % | 2 % | 50 % |
| CPU of one core, after 23 s | 2 % (after 15 s) | 24 % | 2 % (after 15 s) | 19 % |

The CPU use was still falling when the measurement ended, so its final value at this distance is not known.

View distance 16 (1,077 chunks), seed 1234, measured while other jobs ran on the machine, so times are upper bounds:

| | old generator | this one |
|---|---|---|
| ready | 0.16 to 0.28 s | 1.4 to 3.1 s |
| chunks per second | 3,800 to 6,700 | 350 to 790 |
| memory at most | 1,057 MB | 1,465 MB |
| memory after loading | 907 MB | 1,265 MB |
| CPU of one core while playing | 3 to 5 % | 50 to 70 % for the first half minute, then about 11 % |

- Longer loading and more memory come from the landscape: caves and trees give 853,000 quads instead of 460,000 at view distance 16, about 95 MB. Unfinished chunks at the rim hold about 80 MB.
- After loading, springs flow for about half a minute. Then a tick takes about 5.5 ms at simulation distance 12.
- **Less since 29 December, 01:48.** In the tree: sections with only kinds of air are plain air, no scratch chunk for a place the save does not know, packing at rest. In save.s, stream.s and mesher.s since 04:35: no waiting for another chunk's disk barrier, meshes of exact size, far meshes one by one. Blocks of 842 chunks (seeds 42 and 1234) are the same as before. All together, view distance 12, in the machine's job queue, medians of 3 (memory, CPU over 3 s after loading) and 7 (ready):

| | before, seed 42 | after, seed 42 | before, seed 1234 | after, seed 1234 |
|---|---|---|---|---|
| memory while playing | 1,276 MB | 1,075 MB | 1,065 MB (first run) | 957 MB (first run) |
| memory after 29 s (2 runs) | 1,050 MB | 1,019 MB | | |
| CPU of one core, water flowing | 58 % | 51 % | 44 % | 32 % |
| ready | 2.2 s | 1.0 s | 0.72 s | 0.68 s |

  Ready times spread widely (0.9 to 2.7 s before, 0.6 to 1.5 s after, seed 42). In the later runs of seed 1234 the system had taken memory from the games, so only the first one counts for memory. For seed 1234 the gain in ready is inside the noise.
- Not done, main.s: starting with `MallocLargeCache=0` in the environment (setenv and execve) gives 140 MB more back (1,075 to 936 MB, seed 42), and costs CPU: 51 to 60 %.
- About 530 MB of the memory are not terrain (textures, buffers of a fixed size).
- Tried without gain: suballocating mesh buffers, returning memory with MADV_FREE_REUSABLE for protos, larger first buffers, reusable light buffers (13 MB, not worth the code).
- `sin` and `cos` in features come from the system's library, Horizon's from its own port of fdlibm. No difference has been seen.

# The modules: density, terrain, biomes, surface, carvers

Files: `src/density.s`, `src/vterrain.s`, `src/climate.s`, `src/surface.s`, `src/carver.s`, shared layouts in `src/inc/worldgen.inc`. They port vanilla's chunk up to the TERRAIN status (Horizon's `generate_proto` without structures) for the overworld, nether and end. Features: `docs/PARITY-features.md`.

## Using it
Main thread, after `_pack_open` and `_jm_init`:
```
_wg_make(i64 seed, w1 dim, report or NULL, length) -> WG*      ; dim 0 overworld, 1 nether, 2 end
```
Each worker thread, once per WG: `_wt_new(WG*) -> WT*`. Then per chunk:
```
_wg_chunk(WT*, w1 cx, w2 cz, u16 *blocks, u8 *marks, u8 *mask)
```
- `blocks`: `WG_DHEIGHT*256` block states, index `(y - WG_DMINY)*256 + z*16 + x`. `marks` and `mask`: `WG_DHEIGHT*32` bytes, bit `i & 7` of byte `i >> 3` with the same `i`.
- `marks`: fluid blocks that get a fluid update once the chunk and its neighbours are in the world. `mask` is scratch.
- Biomes: `_cl_chunk(WT*, cx, cz)` -> `u16[4 * 4 * height/4]`, index `(qy*4 + z)*4 + x`, valid until the worker's 64-chunk cache drops it. `_cm_quarts(WT*, u16*)` gives the quarters of the chunk and one around it. Block biomes with vanilla's zoom: `_cm_begin(WT*)` then `_cl_at(WT*, x, y, z)` inside the worker's chunk.
- A WG is read-only after `_wg_make`. A WT belongs to one thread. Nothing is allocated per chunk once a worker's buffers have grown.
- A WG or WT is freed with its world's memory zone (`_wa_close`).

The biome table (`reports/biome_parameters/overworld` and `.../nether`) comes from Mojang's data generator, not from the jar. `_wg_make(.., NULL, 0)` reads it from the pack and panics when it is not there.

## How values are made equal
Floats are compared by bits, so the order of every addition is Horizon's.

**Slicing.** A node that does not depend on an axis is evaluated at coordinate 0 with size 1 on it and spread. Constants and gradients are not sliced.

**Upscale (4x8x4 cells).** On the lattice, a scalar read gives the input's scalar. Off it, the 2x2x2 corners are read in bulk and joined with `(1-a)*f + a*s` along x, z, then y. A bulk read with all points on the lattice gives the input. With steps of 1 it fills blocks: lerp in x, then in z, or `near + ((far-near)*inv_z)*z` when y is aligned, then `low + inc*y`.

**Scalar and bulk noise differ.** Bulk multiplies `xz_scale*frequency` first, scalar `(x*scale)*frequency`. They agree when every scale is 0 or a power of two.

**Caches.** For that reason caches are plain memory for everything except four functions: `sloped_cheese`, `caves/pillars`, `ore_vein/toggle` and `ore_vein/mask`. These are always sampled in bulk, in the volumes Horizon uses.

**Random numbers.** Named noises: `from_hash_of(name)` on the positional fork of Xoroshiro(seed), or Legacy(seed) where the settings say `legacy_random_source`. `nether/temperature` and `nether/vegetation` use the legacy seeds +0 and +1.

Node types handled: add, sub, mul, div, min, max, noise, shifted noise, shift_a/b, cache markers, gradient, lerp, range_choice, clamp, upscale, abs, negate, square, cube, squeeze, half/quarter_negative, spline, find_top_surface, old_blended_noise, interval_select, slice, distance_to_point, end_outer_islands. Any other type stops the program at init with a message.

## Stages
1. `_wt_begin`: final density of the chunk and the aquifer's grid. `_aq_at` gives the aquifer's answer for one block; its cells are filled when first asked for.
2. `_cm_begin`: zoomed biomes.
3. `_cv_mask`: carvers of the 17x17 chunks around. Every walk runs anew for each chunk.
4. `_sf_chunk`: one pass per column, top down: rock/fluid/air from density and aquifer, badlands pillars, material rule (surface, deepslate, bedrock, ore veins), carving, icebergs. The rule JSON is compiled to a list of tests with jumps.

`_vt_fill` gives stage 0 alone (noise fill, no rules), for tests.

## What is proven so far
Against Horizon's own output (`docs/oracle/worldgen.md`), exactly equal, no exceptions:

| what | result |
|---|---|
| density, single points (every router and aquifer field, 4 seeds) | 7,680 of 7,680 |
| density, volumes | 71,353 of 71,353 (an earlier, larger file: 291,532 of 291,532) |
| every named density function | 47,190 of 47,190 |
| every noise | 29,696 of 29,696 |
| final density of whole chunks | 262,144 of 262,144 (4 chunks) |
| biome zoom | 2,048 of 2,048 |
| climate search, single points | 2,048 of 2,048 |
| biomes of whole chunks | 197,120 of 197,120 quarters (148 chunks) |
| blocks after the noise fill (stage 0) | overworld 1,081,344 (11 chunks), nether 98,304 (3), end 65,536 (2), all equal |
| surface depth, preliminary surface, band | 1,024 of 1,024 columns |
| carving mask | overworld 2,850,816 (29 chunks), nether 327,680 (10), all equal |
| finished blocks (stage 3) | overworld 1,081,344 (11 chunks), nether 196,608 (3), end 131,072 (2: one empty, one island chunk with 13,776 end stone), all equal |
| fluid updates | overworld 1,774 of 1,774 (29 chunks); none in nether (10) and end (9), as expected |
| top of the world | overworld 22,784 (89 chunks), nether 7,680 (30), end 7,424 (29), all equal |

Stages 1 and 2 (rules and carving apart) have no numbers of their own: vanilla does them in one pass, so only the finished blocks can be compared.

Without the oracle: the climate search equals a full scan of the table for 1,000 points each in overworld and nether. `_wg_make` with the report's text gives the same chunk as the parts called one by one (one overworld chunk). Its `NULL` form is what the game uses; the 11 chunks through `_gen_chunk` prove it. Four threads with their own workers make the same 64 chunks in each dimension. A scan of 3,136 chunks per dimension (`test/t_wgscan.s`) reaches both ore veins, terracotta bands, eroded badlands, icebergs, sulfur caves, all nether biomes' surfaces and the end islands. It shows that the rules fire, not that those blocks are right; the oracle's 12 rare-terrain chunks do that for the places they cover.

Time on one core, average of 64 chunks: overworld 1.5 ms (carvers 0.12), nether 0.6 ms (carvers 0.12), end 0.08 ms, both for empty chunks and for the main island.

## Simplified or missing
- Nether and end come through `_gen_chunk`, but the game does not go there yet. dimension.s has to call `_gen_init_dim` (its `_gen_init(seed, w1 dim)` always gives the overworld) and then `_gen_store` with a path of that dimension, also when it comes back to the overworld.
- No blending with old chunks: `blend_alpha` 1, `blend_offset` 0, `blend_density` passes through.
- Carver JSON: float providers constant, uniform, trapezoid; int providers constant, uniform, biased and very biased to the bottom; heights constant and uniform; biome lists by name. Vanilla's data uses nothing else. Others stop at init.
- Material rules: result blocks by name without properties, biome lists without tags, as in vanilla's data. At most 256 biomes, 192 in a biome test.
- Flat, single-biome, amplified and large-biome presets have no entry point. The noise settings are chosen by `dim`.
- Horizon keeps carver walks between chunks. Here they are repeated, which costs about 0.12 ms per chunk.
