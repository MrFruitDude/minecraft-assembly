# Resource packs: respack.s, rpload.s, rplang.s, mip.s, tiles.s, srvpack.s

After `horizon-client-render/src/packs.rs`, `horizon-assets/src/zip.rs`, `horizon-client-core/src/lang.rs`,
`horizon-client/src/server_packs.rs` and `server_packs/download.rs`. Nothing of Mojang's is in the repo; the test packs
are made by the tests.

| File | What it does |
|---|---|
| `respack.s`, `inc/respack.inc` | finds packs, reads `pack.mcmeta`, keeps the choice, gives files by resource path |
| `rpload.s` | reads everything again between two frames; falls back when packs are of no use |
| `rplang.s` | English texts of packs over the game's own |
| `tiles.s`, `mip.s`, `inc/mip.inc` | block and item pictures of any size, with the game's mip levels |
| `srvpack.s`, `inc/srvpack.inc` | packs a server offers: question, download, hash, answers |

Without a chosen pack `_assets_over` is 0: `_assets_read` takes one load and one branch more than before, no folder is
looked at, and the old tile path runs. Every export has its arguments at the head of its file.

## Reading files (any thread)
- `_assets_read(path, &size)`: as always. With packs it is the highest pack's file, else the jar's. Nobody has to change
  a read. `_assets_read_jar` is the jar alone.
- `_rp_layers(path) -> n`, `_rp_layer(path, i, &size)`: every version, for files that add up. 0 is the jar.
- `_rp_list(prefix, fn, ctx)`: names below a folder. `_rp_spaces(rest, out)`: the same file in every name space.
- `_rp_over`, `_rp_image`: packs only. `_rp_hides`: a pack's filter hides the jar's file. `_rp_jar_size`: size of the
  jar's picture, for interface pictures that keep their logical size.

## For the main program
- `_rl_open(data folder, OPT*)` after `_assets_open` and `_opt_load`, then `_rl_models()` in place of `_model_init` and
  the tile upload. `_tiles_update` in place of `_gfx_tile_update`.
- `_rl_step(w0 in a world)` once a frame, between two frames: a requested reload, and what servers want.
- `_rl_state()`: 0 nothing, else the loading screen has to stay. `_rl_failed()`: 1 once after packs were put away.
  `_rl_server_failed()`: the same for a server's. `_rl_ms`: how long the last one took.
- It calls, when they are linked: `_lang_reload`, `_lng_reload`, `_entm_reload`, `_pw_reload`, `_sky_reload`,
  `_beam_reload`, `_text_reload`, `_gui_reload`, `_skinui_reload`, `_se_reload`, `_stream_remesh_all`.

## For the screen that chooses packs (main thread)
`_rp_scan` when it opens, `_rp_count(side)`, `_rp_info(side, row) -> RI*`, `_rp_icon`, `_rp_select`, `_rp_unselect`,
`_rp_move`. "Done": `_rp_commit`; when it says 1, `_cl_save_options` and `_rl_start`. Escape: `_rp_cancel`.
The options are `resourcePacks` and `incompatibleResourcePacks`, written as the game writes them.

## For servers
`net.s` calls `_srp_connect`, `_srp_push`, `_srp_pop`, `_srp_reply`, `_srp_disconnect` (any thread). The screen sets
`_srp_can_ask` and uses `_srp_ask`, `_srp_answer`, `_srp_progress` (main thread). `_srp_world(folder)` when a world of
one's own opens takes its `resourcepacks/resources.zip` without a question, `_srp_disconnect` when it closes.
- **Asked with every connection.** While nobody has set `_srp_can_ask`, every pack is declined.
- **Hash.** SHA-1 while it comes in. The file gets its name only when the hash is right; a stored one is checked again
  before use. Without a hash from the server a file is never taken from the store.
- **Limits.** 250 MiB a pack, http and https only, at most 5 redirects, 30 s of silence, 1 h in all, 128 packs. 512 MiB
  of the disk stay free.
- **Kept apart** in `<data folder>/downloads/<pack id>/<sha1>`, never in the options, gone from what is active on
  leaving. The newest 20 files stay. The server's texts and names never become part of a path.
- Sent along: what the game itself sends, the player's name and id, the versions.

## Checked
| Test | What | Result |
|---|---|---|
| `test/respack_run.py` | version ranges, overlays, filters, order, choice, options; 60 damaged archives | 0 failures |
| `… models 150` | sizes 16 to 512, animations, block states, own name spaces, 150 packs with changed content | 0 failures |
| `… colours` | the three colour maps against own calculation | 0 failures |
| `… lang 150` | 6,000 changed language files against a Python model, 12,000 texts | 0 failures |
| `… sounds` | `sounds.json` layers and `replace`, `.ogg` of packs, damage | 0 failures |
| `test/srvpack_run.py 400` | own web server: hashes, limits, redirects, cuts, 400 random sequences against a model | 452 checks, 0 failures |
| `test/netpack_run.py` | a real connection to `tools/mock_mc_server.py`, with the changed net.s | 5 checks, 0 failures |

In the game itself (offscreen, 854x480, radius 6, own test packs that replace 11 block pictures), before the
changes to main.s, client.s, net.s and gui.s were merged:

| Change to | Pause | Seen |
|---|---|---|
| a 32x pack | 99 ms | its pictures on every block it has |
| a 128x pack and a second one | 101 ms | its pictures; from this far they look like the 32x ones, their size is only checked by `models` |
| no packs | 103 ms | the game's own pictures again |
| a pack that asks too much | 163 ms | all are off, the game goes on, the game's own pictures |

Without packs, with those changes and without them: the same picture to the last pixel; start on average 29.2 against 28.7 ms
and peak memory 622.5 against 621.7 MB in the middle (seven starts each, radius 2, in a world that exists). That is within what repeats differ by.
Cutout tiles stop at the mip level of 4 x 4 texels, whatever their size: `Lcuts` in gfx.s gives each array its sampler.

Also in the game: started with packs that options.txt names, good and broken ones; an unusable pack is put away with its
toast. A choice made in the game is there after a restart, with the same picture to the last pixel. A world with
`resourcepacks/resources.zip` shows its pack without a question and drops it when it is left. 20 and 40 reloads in one
game peak at the same memory (736 MB each).

With `respack-atlas.patch` in the game: packs that enlarge every interface picture 1x, 2x and 4x without changing it give the
same HUD, inventory and menu to the last pixel. Without packs the pictures are the same with and without the patch. A full
32x pack chosen while playing was there after 146 ms. `_gui_keep` was changed after that run (256 pictures, 0 when full);
that part is only checked by `test/t_guireload.s`, 0 failures.

Texts and fonts in the game: two packs with a glyph and menu texts each, changed while the menu was open. Each glyph and
each text came from the pack it belongs to, the upper pack won where both had one, and without packs the game's own were back. 82 to 85 ms each.
`test/e2e_packtoast.py` (0 failures, pictures looked at): the toast of a real download of 5 s comes in and counts up; the tab list has the same name and
head after two changes of packs in a world of one's own, and the same name on a server without account checks, where the game shows no heads.
The screens agent's own game checks, the pack list and the question of a server (`e2e_packs`, `e2e_packask`), pass too.

The pause is what `_rl_now` takes; meshes of the world are built after it and are not in it. A full pack takes longer, see
the table below.

To run several kinds at once: one run without a kind, then `RP_BUILT=1` for the others. The 60 damaged
archives and every eighth pack with changed content are read with guarded memory (libgmalloc), the others are not. A test with the hash check taken out fails 21 times, so it does see it.

| Block and item pictures | Time | Peak memory of the test |
|---|---|---|
| no pack | 72 ms | 96 MB |
| full 32x pack | 84 ms | 105 MB |
| full 128x pack | 431 ms | 337 MB |
| full 512x pack (drawn at 128) | 2.9 s | 490 MB |

Twenty readings in a row peak at 44.5 MB; before `_model_init` gave its memory back it was 154 MB. 12,000 texts take 3 ms.
Sounds start in 2 to 3 ms without packs, 3.7 to 4.9 ms with four.

## What holds the memory
For the optimisation pass. New world, seed 1, 854x480 offscreen, no sound, one start each unless it says otherwise. "Footprint" is what
macOS counts (`vmmap -summary`).

The table is from the source of 03:44. The source of 04:27 has 673 to 677 MB at the peak and 515 to 522 at rest (four starts, kernel's own peak
counter, which misses nothing; the 591 below are samples and may be too low).

| Radius 2 | No pack, at the peak | No pack, at rest |
|---|---|---|
| Footprint | 591 MB | 510 MB |
| Graphics, not mapped in the game ("owned unmapped (graphics)") | 361 MB, 201 of it dirty | 265 MB, 217 of it dirty |
| Graphics, mapped (our textures and buffers) | 92 MB | 75 MB |
| Freed large blocks that malloc keeps | 45 MB | 45 MB |

The peak comes in the first seconds, about when the world appears. The rest at the peak: 28 MB large and 30 MB small malloc blocks in use, 20 MB
from mmap, 5 MB `__DATA`. These are single samples, taken every half second.

| New world, seed 1, still, at rest, before the shared atlas and the panorama patch | 12 | 24 |
|---|---|---|
| Footprint, three starts | 977 to 981 MB | 2,106 to 2,117 MB |
| Small malloc blocks in use: chunks (289 KB each) above all | 271 | 767 |
| Mesh buffers and textures, mapped | 198 | 595 |
| "owned unmapped", grows with the terrain drawn | 71 | 271 |
| "owned unmapped (graphics)", Metal's own above all | 217 | 217 |
| Freed small blocks that malloc keeps | 62 | 62 |
| Freed large blocks that malloc keeps | 45 | 45 |

So from 12 on **the chunks** hold the most, then the meshes. The table by parts is one start each. Idea for the chunks: docs/OPTIMISE.md, "Where a frame's time
and memory go".

- **At radius 2 the largest part is the unmapped graphics memory. It has two causes, both proven** (M4 Max, macOS 27.2) with a program that holds only
  gfx.s, and seen again in the log of the game:
  1. **197 MB: Metal's own; nothing we tried moves it.** They come when the GPU runs the first render pass of the process, even an
     empty one. Same with 1 pipeline and with 27, with and without the memoryless depth (stored: +2 MB). 197 MB at 16x16, 199 at
     854x480, 206 at 1920x1080, 234 at 3840x2160. The blur behind a menu adds 4 MB. Three runs each, in the small program only.
  2. **163 MB: one call of ours, `generateMipmapsForTexture:` in `_gfx_set_tiles`** (the 61 tiles of 64x64, at the start and again when
     the player goes back to no packs; with packs tiles.s makes the levels itself). The driver marks
     them as free about 1 s later, but by then the peak is set. That is most of the gap between peak and rest.
     **Way out with identical pictures:** make the four levels on the processor, each from the one above, per channel
     `(a+b+c+d + 2 - ((a+b+c+d) >> 9)) >> 2` (nearest; halves up below 128, down from 128 on). Against the GPU's own levels read back: 0 of
     331,840 bytes differ, in four sets, one of them with every possible sum. Other GPUs may round halves differently; only the M4 Max was checked.
     Merged on 2026-12-29 (gfx.s). Measured in the game: peak 678 MB before, 517 and 520 with it; at
     rest 521 before, 515 and 520 with it. One picture is identical to the last pixel, in the other two animals had appeared (172 pixels);
     the proof is the comparison of the bytes above. **Larger radii**, three starts each: at 12 the peak goes from 1,128-1,131 MB
     to 984-1,004; at 24 there is no gain (2,113-2,118 before, 2,109-2,121 with it), because the terrain that arrives later is larger than that peak.
- **What the game draws** (one start each, graphics memory at rest, 291 MB with everything): without entities 36 MB less, without terrain
  14, with nothing drawn 62. Without HUD, sky, blur or panorama no difference. 214x120 and 1708x960 differ by 8 MB. Two starts alike differ by 0 to 4 MB.
- **Targets and pipelines:** depth is memoryless already. The two blur targets exist only while something is blurred, the two of the
  outline only while something glows. No MTLHeap; three frame buffers that grow as needed. All 27 pipelines are made at the start and each has a place in
  gfx.s that uses it; 27 instead of 1 cost about 1 MB. In a window up to three drawables come on top (macOS's default), not measured: these runs have no window.
- **Our textures:** entity pictures 32 MB, the title panorama 24 MB (only until the first picture of a world, screens.s
  releases it), interface atlas 16 MB (since `_gfx_share_gui` the only copy: the texture lies on
  the game's own pages), block tiles 7 MB.
- **Freed large blocks:** 45 MB, the same at radius 2, 12 and 24. Found with a log of every block from 256 KB up: 42 MB are the title
  panorama, six pictures of 4 MB and their raw rows of 3 MB, 12 blocks like the 12 regions the kernel shows. `malloc_zone_pressure_relief` does not
  help: 0 KB in under 1 microsecond, in the game twice and in a small program (12 freed blocks of 4 MB stay, also after 2 s). `MallocLargeCache=0` in the environment gives all of them
  back at once (tried in the small program only), but has to be set before the program starts. So these get pages of their own with
  `mmap` and give them back with `munmap`: `build/patches/panorama-pages.patch` (assets.s: raw rows from 1 MB up, and `_png_decode_map`; screens.s uses it). Same
  bytes as before in 4,151 files (all of the jar, 20 large ones of every kind, 120 broken ones). About 0.5 ms more per 1024x1024 picture, on the
  pictures' own threads. Frame times were not measured; the only frame it touches is the one that sends the panorama, with six `munmap` more.
- **Measured at radius 2, at rest, three starts each:** 518 to 529 MB without the shared atlas, 490 to 501 with it (merged), 457 to 465 with the panorama patch
  too. Peaks: 520 to 531, 493 to 503, 459 to 470. The atlas's
  copy explains 16 of its 28 MB (mapped graphics 76.9 to 61.1), the other 12 are measured but not explained. At 12 (one start each) the panorama patch takes 954 MB to 918.
- **Freed small blocks:** 30 to 39 MB at radius 2, 54 to 62 at 12 and 24. The largest we found (blocks from 32 KB up, radius 2) are working buffers of the light: 1.1 MB for
  each job at once (`_light_chunk`, 12.8 MB together) and the job records (`try_light`, 10.2). They are used again and again, 1,651 jobs in a few seconds, so
  giving them back each time should only cost time (reasoned, not measured). Left as they are.
- **World generators:** 9 to 11 with 48 MB each (`_dn_new`, 3 x 16 MB) look like 430 to 530 MB in `malloc_history`, but only touched
  pages count: about 24 MB for all of them. The same goes for the two reservations of 1 GB in the native compiler and the
  1 GB of the models. Not worth work.
- **Copies during a reload:** the old and the new tiles exist at the same time, so a change of packs needs both sizes for a moment.
  A decoded PNG lives only while it is read (12 MB for the largest group with a full 32x pack).

**Horizon's own release beside it** (Nightly 2026-12-28, a397cae, offscreen, seed 1, render distance 2, asked for 854x480 (not confirmed), no sound, fresh home, new world,
footprint and the kernel's peak counter):

| | Title | World, at rest | Peak |
|---|---|---|---|
| Horizon (three starts) | 1,127 to 1,165 MB | 1,376 to 1,378 MB | 1,450 to 1,457 MB |
| Ours (four starts of the source of 04:27; not measured at the title) | - | 515 to 522 MB | 673 to 677 MB |
| Ours with `gfx-tile-mips.patch` (two starts) | - | 515 and 520 MB | 517 and 520 MB |

802 MB of Horizon's are graphics memory that is not mapped in the process; ours has 305 to 321 of that kind. Not equal work: Horizon simulates 5 chunks
around the player (its smallest setting), had 49 chunks loaded, and does more than our game does.

With a full 32x pack: +204 MB at rest, nearly all of it the tile textures (211 MB with their mips instead of 7). They are
not compressed. 694 to 731 MB at rest, peak 732 to 741 MB (these with malloc logging, which adds about 55 MB; no pack in
the same setting: 521 to 528 and 654 to 676 MB).

Radius 6, new worlds: 700 to 895 MB at the peak without packs, 1,077 to 1,136 MB with the full pack. One start differs
from the next by more than 100 MB, so compare several.

To repeat: `MallocStackLogging=full` (with `1` the peak cannot be asked for), then
`malloc_history PID -callTree -highWaterMark`. That counts reserved memory, `vmmap -summary PID` counts what is used. The game
does not end on SIGTERM; use `kill -9`.

## Open gaps
**Pictures**
- **Entity pictures** wider than a page are made smaller (entmodel.s). The goal is their real size.
- **Tiles** share 256 MiB. When a pack needs more, the largest are halved until it fits, never below 64: a 512x pack is
  drawn at 128. The cracks of a block being broken and the simple font are made 16x16.
- **Fonts** (text.s): `font/<name>.json` of every pack counts, the highest first, at most 512 files and 256 providers in each. A sheet named
  `other:path` is looked for in `minecraft`, and one refused provider does not refuse its whole file as in Horizon.
- The option for mip map levels is not read here.
- One pause without a progress bar during a reload.

**Packs**
- One that stands below "Default" does nothing. `allowed_symlinks.txt` is not read: a pack with links is refused.
- Zip64 is read only as far as 4 GiB offsets.
- A filter that hides the game's own `en_us.json` does not hide it. Numbers written as texts in `sounds.json` count as
  absent. A broken `.ogg` of a pack is silent.
- When packs are put away because they cannot be read, the options in memory change, the file only with the next save.
- Not planned, agreed with the lead: Polytone, the pack browser, packs of mods.

**Servers**
- The answer is not kept in the server list ("Server resource packs: enabled"); it is asked every time.
- No `downloads/log.json`. One toast for all downloads of a batch.
- A pack from the server while the player edits the list of packs throws that editing away.
- When the game is shipped as an `.app`, macOS refuses `http://` downloads without an entry in `Info.plist`. Not tried.
