# Optimisation pass: the rules

Starts when crafting, enemies and multiplayer work in the running game. The goals: minimal RAM, maximal FPS, minimal
CPU and GPU use, with visuals and gameplay kept 1:1.

1. **1:1 comes first.** Same pictures, same block states, same random draws, same saves, same packets. A change that alters
   any of these is a bug, however fast it is. No lower render distance, detail, tick rate or precision.
2. **Work per frame and per tick is the measure.** FPS and low CPU/GPU use only agree when each frame costs less. Report:
   CPU ms and GPU ms per frame, ms per tick, peak and steady memory (physical footprint), startup, chunks per second,
   FPS uncapped, and CPU/GPU load at the display's own rate and in the pause menu.
3. **Before and after, same machine state, several runs, median and spread.** A gain inside the noise is no gain: revert it.
4. **Proof with every change:** the module's tests, the fixtures, and equal pictures and world hashes from the scripted runs.
5. **One owner per file.** Baseline binary and pictures are frozen before the first change.
6. Memory and speed can conflict (tables, caches). Give both numbers; do not trade silently.

## Before the final benchmarks

Horizon's data under `build/bench` is stored compressed to save disk (`tools/squeeze.py`). Put it back first, or its
start-up is measured with extra work: `python3 tools/squeeze.py --undo build/bench` (needs about 400 MB more).

- Villagers, measured 2026-12-29: 30 of them cost about 0.15 ms a tick together (0.09 asleep to 0.29 at work), the empty world about 0.3 ms. test/e2e_villagermany.py, off-screen, medians of five runs, view distance 3, flat floor, other jobs running. Not measured: panic, raids, generated villages with long ways. Low priority for the pass.

- Memory, measured 2026-12-29 on the source of 03:14: a game without packs peaked at 832 and 864 MB (radius 6, new worlds); 622 MB earlier was radius 2 in an existing world, so the two are not comparable. 40 pack reloads: level at 736 MB. Breakdown: docs/PARITY-respack.md, "What holds the memory". High priority: find out what holds it, then compare with Horizon at the same radius and world.
- Where the memory goes (radius 2, new world, no pack; details in `docs/PARITY-respack.md`, "What holds the memory"): peak 673 to 677 MB, at rest 515 to 522, three starts. Horizon's release under the same conditions 1,450 to 1,457 and 1,376 to 1,378, but it simulates more, so not equal work. 197 MB is Metal's own and comes with the first picture drawn, whatever its size and the number of pipelines. 163 MB of the peak was one call, `generateMipmapsForTexture:` for the 64 x 64 tiles: gone since 2026-12-29 04:50 (gfx-tile-mips, the same bytes), peak 517 and 520 in two starts. Of 45 MB retained by malloc, 42 MB came from temporary panorama buffers. They now use dedicated pages. The interface atlas is shared. See the later measurements below for both changes. The generators' 430 to 530 MB in malloc_history are reserved only (about 24 MB used): no work there. A full 32x pack adds 204 MB of uncompressed tiles. Starts differ by more than 100 MB at radius 6: compare several. The larger radii are covered below. A real window's drawables remain unmeasured.
- Structure search (`_sg_locate`), measured 2026-12-29 on seed 1234, other jobs running, one run each. A search that finds nothing, every start passed over. Radius 100 (cartographers, `/locate`): monument 26 s, a village 17 s, ocean ruin 5.6 s, mansion 5.3 s, desert pyramid 5.1 s, swamp hut and jungle temple 4.9 s, trial chambers and ancient city 0.1 s. Radius 50 (loot tables without their own): monument 7.4 s, a village 4.2 s, desert pyramid, ocean ruin, mansion 1.3 to 1.5 s. One that finds its place: 17 to 49 ms nearby, up to 0.38 s seen. Map searches still run on the main thread. Frames continue during local searches, including typed commands. Simulation waits for the result. Guest commands can still stall rendering. Use `t_structloc minecraft:monument 100` for timing and `test/e2e_say.py` to compare queued and immediate commands with identical level random seeds.

- Structure search that finds nothing, steps 1 and 2 are in since 2026-12-29 04:44 (structures agent; seed 1234, from 0, 0, other jobs running; "before" radius 40, so 6,561 cells instead of 40,401; radius 40 is five runs each, spread under 4 %, 100 one run). `sample` says 88 to 91 % of the time is one function: the search for the nearest biome entry over the five climate values that do not depend on the height. It ran again for each height of a column, up to 96 times, with the same answer.
  1. Keep that half per column, only the depth is added per height (`_cl_keys`, `_cl_depth` in climate.s, used by `_sg_biome`).
  2. Structures no biome of the dimension has are not looked for, inside `_sg_locate`, so for every caller.

  | nothing found | before, 40 | with 1 and 2, 40 | with 1 and 2, 100 | was, 100 |
  |---|---|---|---|---|
  | monument | 4.10 s | 0.65 s | 3.96 s | 26 s |
  | village | 2.68 s | 0.31 s | 1.76 s | 17 s |
  | mansion | 0.80 s | 0.08 s | 0.47 s | 5.3 s |
  | swamp hut | 0.77 s | 0.03 s | 0.17 s | 4.9 s |
  | nether ruined portal, overworld | 6.53 s | 2 us | 19 us | 55 s |

  Same results: 102 answers of a Horizon server and 612 more searches equal between old and new; climate.s against the oracle 2,048 points and 148 chunks, 0 different; 250 chunks around ten structures the same bytes (44.7 MB); t_worldgen, t_structure, t_jigsaw, sg_spawns 0 failures. In the running game (`e2e_structure.py OUTDIR locate`) `/locate` gives a Horizon server's distance for all 46 overworld structures: median 3 ms, slowest 396 ms (desert portal, 7 km away), structures of the Nether 1 ms. Commands: `sh test/sg_build.sh t_structloc; build/t_sg/t_structloc minecraft:monument 40`, and `SG_MORE=1 build/t_sg/t_structloc` before and after, compared without the times. The villages here are `village_plains`; "was" is the entry above, measured by others.
  3. Not done: the monument's rest is the climate of 15 x 15 columns around each place. It must hold everywhere, so looking first where it fails most often gives the same answer sooner. "Every start passed over" is also harder than play: with no monument near, most places fail at the first column.

## Where a frame's time and memory go (measured 2026-12-29 05:00, source of 05:00, nothing changed yet)

Repeat: `python3 -B bench/frame.py` (5 minutes, 70 MB under `build/bench/frame`), the tables again: `python3 -B bench/frame.py --report`. It builds its own copy with clocks (`bench/frame_probe.*`); the game contains none of it. M4 Max, 1920x1080 off the screen, uncapped, seed 1234, noon, no mobs. Three starts, each the median of its frames; in brackets lowest and highest start. No other heavy job, but agents were working (load 6.6), so small differences mean nothing. View distance 32 was not run: `MAX_RADIUS` is 24 (stream.s).

| forest, standing still | 12 | 24 |
|---|---|---|
| CPU work of a frame, ms | 0.20 (0.19-0.22) | 0.90 (0.78-0.91) |
| of it encoding the opaque terrain | 0.11 | 0.55 |
| encoding the translucent terrain, and once more for the veil | 0.02 + 0.02 | 0.09 + 0.09 |
| `_stream_draws` | 0.007 | 0.069 |
| `_cl_ents`, HUD, sky, particles together | 0.012 | 0.023 |
| GPU, one frame alone on it, ms | 1.61 (1.27-1.63) | 3.66 (2.86-3.68) |
| of it vertices / pixels | 0.96 / 0.65 | 2.51 / 1.13 |
| GPU ms saved without the opaque terrain | 1.34 | 3.29 |
| without clouds | 0.08 (0.03-0.12) | 0.56 (0.32-0.99) |
| without sky | 0.00 (-0.02-0.18) | 0.28 (-0.04-0.45) |
| opaque draws / quads | 1,091 / 761,000 | 4,104 / 2,576,000 |
| translucent draws / quads | 210 / 20,000 | 775 / 81,000 |

- The terrain is nearly everything: more than four fifths of the GPU's time and, with the translucent lists, three quarters to four fifths of the CPU's. Sky, clouds, entities and HUD are not worth starting with; what they save lies mostly inside the spread.
- The GPU spends more time on vertices than on pixels, and all quads of a section are drawn, also those that face away. **Idea, not tested:** the mesher sorts a section's quads by direction, and `_stream_draws` leaves out the directions that cannot be seen from the camera. The picture must stay the same byte for byte; it could take away up to about half of the quads.
- Encoding costs about 0.13 us a draw at 24. **Idea, not tested:** meshes in a few large buffers and one indirect or instanced call for many sections.
- Flying, `_stream_update` has single frames of 3 to 7 ms at 12 and 5 to 13 ms at 24 (its median is 0.003 and 0.024). For even frames this matters more than the averages.
- **Done:** crossing a chunk border at 24, 43 to 53 finished chunks went into the map within one frame, 0.11 ms each (0.16 with rays), up to 7.0 to 8.4 ms together. `_stream_update` now puts in as many as fit into 1 ms, nearest first, and those within 2 chunks at once. That flight at 3840x2160 and 24 without rays, 8 rounds: longest frame 7.7 ms (6.9 to 8.7) before, 3.3 (3.1 to 3.5) after, frames over 6 ms 4 and 0, one in a hundred over 1.8 and 2.1 as the work is spread, and the land around him as complete as before.

| memory, forest, still | 12 | 24 |
|---|---|---|
| physical footprint in the timed starts | 1,035 to 1,067 MB | 2,379 to 2,630 MB |
| peak | 1,094 to 1,130 | 2,432 to 2,733 |
| loaded chunks and other small blocks (Malloc Small) | 332 | 780 |
| mesh buffers held / asked for | 178 / 157 (4,807 buffers) | 583 / 511 (17,059) |
| "owned unmapped", only while terrain is drawn | 138 | 426 |
| "owned unmapped (graphics)", also with nothing drawn (then 186) | 218 | 218 |
| entity pictures, interface atlas, colour target, tiles, the rest | 66 | 66 |

- Each chunk reserves 296,576 bytes (`CH_SIZE`), including air sections. The view is circular. At 24, `ring_in` in stream.s includes 1,793 chunks in the view and 2,201 after adding both generation rings. This reserves 623 MiB for chunk records. The 780 MB measurement also includes other allocations. A moving player can keep additional chunks in the third ring.
- "owned unmapped" is 3 MB when nothing is drawn, and grows with the quads (about 165 to 180 bytes each). I take it for the GPU's own list of the triangles of a frame; not proven. If so, fewer quads save this too.
- Mesh buffers lose 12 % by rounding up to whole pages: large shared buffers would save about 20 MB at 12 and 70 at 24.
- A radius of 32 would generate 3,745 chunks (1,059 MiB of chunk records). A radius of 1,000 would generate 3,157,573 chunks (936 GB before meshes). These estimates assume the current full-detail layout. Neither radius fits the 64 by 64 chunk map. Run `python3 -B test/view_distance.py` with a built harness to check the command line and reproduce the 24 and 1,000 counts without loading a world.
- **Gap to Horizon:** its view distance goes to 32 in one's own world (`clamp(2, 32)`, crates/horizon-client/src/game.rs) and the option itself to 128 (`MAX_RENDER_DISTANCE`, for servers), ours stops at 24 (`MAX_RADIUS`, stream.s). Raise it after chunks take less memory (sections of one block, palettes), then measure 32 as well.
- For a windowed FPS check, see [Uncapped rendering](#uncapped-rendering).
- Interface atlas shared instead of copied (gui-atlas-share.patch, 2026-12-29 06:06): 13 pictures with 0 different pixels. The repeated measurements below replace the earlier single start. Mips patch at larger radii, three starts each: peak at 12 from 1,128-1,131 to 984-1,004 MB, at 24 no gain (2,109-2,121: the terrain itself is larger than that peak).
- Three starts each at radius 2 (sound/packs agent, 2026-12-29 06:28): at rest 518-529 MB before the shared atlas, 490-501 with it, 457-465 with panorama-pages.patch too (live 06:28); peaks 520-531, 493-503, 459-470. At radius 12, one start each, 954 to 918 MB at rest. These replace the older radius 2 numbers in this file. From radius 12 on the chunks hold the most (767 MB of small blocks at 24), then meshes and textures (595). 30 to 62 MB of small freed blocks remain, the largest being the light's working buffers.
- **To look into first (stream.s):** at radius 12 in a new world the light of chunks was computed 26,465 times in 7 s for about 660 chunks, and still about 3,000 times a second at the end with the player standing still. A comment in stream.s names water flowing in new terrain; not checked that it is the cause here. Reported by the sound/packs agent.

## Lighting work after block edits, 2026-12-29

`_lvl_put` compares emission and dampening in `FS_LIGHT`. When either changes, only chunks within 14 horizontal steps of the edit need new light. Full skylight can fall straight down. A horizontal step always costs at least one of the 15 available levels. The axis distances to the nearest block in each neighbouring chunk are added. Pending requests survive, and edits still mark touching sections for meshing.

The baseline links the previous `world.s` with the same harness and other objects. The job counter exists only in the harness. On the MacBook, `bench/relight.py BEFORE AFTER` ran three pairs, reversing the order each time. Each run used a fresh world at seed 1234, view distance 12, level random seed 77, noon, no new mob spawning and a 320×180 offscreen target. The player stayed at spawn for 140 ticks. Recording began after initial loading and ended once the stream settled, before saving.

| Median of three runs | Previous | Updated |
|---|---:|---:|
| Chunk lighting jobs | 5,974 | 5,072 |
| Process CPU time across threads | 2.40 s | 2.20 s |
| Elapsed time | 475 ms | 460 ms |

Every pair had the same player position and 3×3 block and light hashes before and after the 140 ticks. Scheduling and entities can vary between runs. The CPU and elapsed times cover the whole scripted workload. They do not measure windowed FPS, GPU time or memory. The earlier seven-second observation used a different workload.

In `test/e2e_relight.py`, eight edits to the same corner block needed 16 lighting jobs, down from 72. All eight captures and hashes matched the baseline. The first simulation tick puts the world on screen before the edits. Each capture checks the block under the crosshair. The test runs without further ticks.

### 1080p at spawn

The first 1080p comparison stopped on the second pair. The previous binary produced two different final hashes from identical starting hashes. The level seed leaves one source of variation in place. `_lvl_random_pos` chooses blocks for random ticks from a separate seed. The controlled run disabled random block ticks on both builds and kept scheduled updates, including flowing water. All five pairs matched at the start and finish.

```sh
python3 -B bench/relight.py BEFORE AFTER --size 1920 1080 --no-random-ticks --trials 5 > build/relight.jsonl
python3 -B bench/relight.py --report build/relight.jsonl
```

The report checks every pair before calculating medians. Parentheses show the full range of the five runs.

| Metric | Previous | Updated |
|---|---:|---:|
| Chunk lighting jobs | 5,947 (5,871 to 6,025) | 5,087 (5,036 to 5,101) |
| CPU time across threads, s | 2.38 (2.36 to 2.41) | 2.17 (2.13 to 2.19) |
| Elapsed time including outstanding work, ms | 434 (426 to 442) | 415 (402 to 417) |
| Offscreen frames per second | 361.6 (358.7 to 369.1) | 381.4 (378.7 to 393.3) |
| Physical footprint after settling, MiB | 917.8 (914.6 to 923.0) | 914.7 (911.5 to 918.0) |
| Peak physical footprint including startup, MiB | 918.1 (915.1 to 923.8) | 917.7 (912.6 to 943.8) |

The harness draws one frame per simulation tick without pacing. FPS covers the 140 ticks alone. CPU and elapsed time also include the wait for remaining work. The macOS physical footprint readings overlap between builds. The largest peak was 943.8 MiB on the updated build. These results show no clear memory saving and give no measurement of GPU time or windowed play.

## What a new chunk costs, 2026-12-29 (structures agent; seed 1234, view distance 12, M4 Max, other programs open)

Measured only, nothing changed. Three runs each, median (lowest to highest). Both games without a window; "second place" is a teleport far away into land that does not exist yet.

| | ours | Horizon |
|---|---|---|
| start until the whole view is there | 0.92 s (0.78 to 1.12), from launching the program | 1.05 s (1.00 to 1.24), from the title screen, which itself takes 1.70 s |
| second place, whole view | 0.62 s (0.58 to 0.70), 657 chunks | 1.56 s (1.47 to 2.50), 637 chunks |
| CPU time for the second place | 3.87 s (3.82 to 3.97), about 5.9 ms a chunk | 6.19 s (6.06 to 6.90), with its frames: it draws without a limit and uses 2.6 s of CPU a second at rest, so this is no figure for chunks alone |
| memory, highest / 25 s after | 1,071 / 633 MB | 1,594 / 1,507 MB |

Memory of our generator alone (81 chunks, `t_sgmem`, footprint after them / at rest): 1 worker 34 / 19 MB, 2: 38 / 20, 4: 46 / 24, 8: 62 / 32. So about 4 MB for each more worker, 2 MB when it rests.

CPU time of a new chunk by step (`sample`, 1 ms, 657 chunks, 4.09 s of CPU time, two runs; shares of samples, so good to about one point):

| step | ours, ms a chunk | share | busiest functions, % of all |
|---|---|---|---|
| terrain, with biomes and climate | 2.1 | 34 % | `ns_vol` 8 to 9, `den_volume` 5 to 6, `cl_column` 4, `ns_get3` 4, `aq_at` 3 |
| saving, all of it on workers | 1.8 | 29 to 30 % | zlib 12, `save_level_get` 3, `open` 2.5, `cl_column` 2, `pwrite` 1 to 2, `nbtw_longs` 1.5 |
| surface | 0.7 | 11 % | `sf_apply` 8 |
| features | 0.6 | 9 to 10 % | `or_place` 3, `zoom_cell` 1 |
| carvers / hand-over (`stream.s`, `world.s`) | 0.26 / 0.26 | 4 % each | |
| light / structures / meshing | 0.20 / 0.11 / 0.12 | 3 / 2 / 2 % | meshing only of what came into sight in that time |

Beside this, workers wait in `save.s`'s write barrier (`F_BARRIERFSYNC`) for as many samples again as 16 to 18 % of the CPU ones: 0.9 ms of waiting and 0.02 ms of CPU for one after 8 KiB. It costs time on a worker, not CPU.
Horizon by step (one run): features 23, meshing 21, saving 20, surface 11, light 10, terrain 10, structures 2, carvers 2 % of the samples that could be given to a step. No times and not to be set against ours line by line: the samples also cover 25 s before, in which it only draws, and about a third of its workers' samples have no step.

Repeat, with `E2E_BIN` a test build and `SG_OBJS` the folder of its objects: `python3 test/sg_cost.py asm|horizon time 3`, `... steps 2` (CPU time by step, from `sample`); `sh test/sg_build.sh t_sgmem; SG_THREADS=8 build/t_sg/t_sgmem`.

## Uncapped rendering

Turn VSync off and set Max Framerate to Unlimited (260 in the options file). A numeric cap waits on the Mach clock. VSync controls the Metal layer independently.

While the compositor holds a buffer, `nextDrawable` can block even with VSync off. In Unlimited mode the renderer requests one replacement on a worker. Until it arrives, each new frame can replace the previous view in the same unpresented drawable. All rendering stays on the same ordered command queue. A drawable scheduled for presentation is never reused. The renderer gives up waiting for a replacement after 40 ms and submits the current picture. If no drawable is available, the loop backs off. No additional screen-sized texture is allocated for this path.

F3 shows full render submissions and presentation requests per second. The latter can differ from physical display refresh. Both counts exclude skipped frames and include the frames rendered during a map search. GPU work is still bounded by three frames in flight. Uncapped rendering can consume more power even after reducing the cost of each frame.

Set `MCASM_LOG_FPS=1` to log one line per second to stderr. Process CPU time includes workers. GPU time comes from completed command buffers and lags by three submissions. Both are microseconds per rendered frame. The report includes the current layer sync setting, timer period in Mach ticks, terrain counts, tick number and process footprint.

Run `python3 -B test/window_fps.py` with a local build and the local pack. It uses an isolated save, a stationary camera and a background window with sound off. It waits for a meshed 24-chunk view and reports five later samples with the simulation advancing. Use the same display and camera for comparisons. For live resize and mode changes, run `MTL_DEBUG_LAYER=1 TN=present sh tools/t.sh win gfx jmath`.

### CPU and memory checks on the MacBook, 2026-12-29

- Caching 63 key codes adds 126 bytes per options object. The median time for 28 lookups fell from 8.20 to 0.023 microseconds across five paired trials. The options tests compare every binding with the string decoder after changes, resets and reloads.
- Reusing the horizontal parts of the six camera planes reduced median draw-list construction time from 34.56 to 20.13 microseconds for a synthetic 24-chunk view. All 7,167,822 draw records matched over 1,981 cameras. The loop retains the original order of floating-point operations.
- A shared 16-bit index table requests 196,596 bytes instead of 1,572,864. Lists over 16,383 quads use additional draws with a base vertex. Eleven test images matched byte for byte, including the five split cases.
- Each frame slot now stores 16 bytes per terrain draw in its reusable dynamic buffer. The 2,000-draw benchmark's best encoding time per run had a median of 0.204 ms before and 0.179 ms after across three runs each. This is an encoding measurement only.
- Detaching the final outline texture from the pass descriptor freed 8,486,912 bytes after outlines disappeared at 1920×1080. Eight captures matched byte for byte. Consecutive idle or glowing frames allocated no new textures.
- Sharing empty terrain pages failed the footprint check. After reading all 256 synthetic chunks back, the process held 77.84 MiB versus 77.83 MiB before. This experiment is excluded.
- Final check of the build with these changes, 2026-12-29 15:19 (`test/window_fps.py`, one start, seed 1234, 2560×1440, view distance 24, all 2,201 chunks loaded, five samples after settling). Render FPS median 416 (412 to 430), GPU 1.90 ms a frame, process CPU 3.06 ms a frame, footprint 2,538 MiB. This is the baseline for the next changes. Faster readings from the first seconds (457 to 478) were taken without waiting for the settled view.
