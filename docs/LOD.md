# Distant terrain

Full chunks end at 24 chunks (`MAX_RADIUS`). Beyond them, `src/lod.s` can draw simplified terrain up to 1,024 chunks away, made
straight from the seed. It is off by default, like Horizon's `lodDistance` 0.

State on 2026-12-29: it runs in the game, up to 1,000 chunks. Numbers below say whether they are measured or worked out.

Switch it on for tests with `MCASM_LOD=<chunks>`, or call `_lod_set(chunks)`. `MCASM_LOD_LOG=1` prints how long the first whole view
took and what it holds. `MCASM_LOD_WAIT=1` makes a frame wait for all its tiles, for repeatable pictures. There is no slider yet.

## Why not more full chunks

A full chunk takes 296,576 bytes. A radius of 1,000 chunks is about 3.1 million chunks, or 936 GB. Distant terrain needs neither
the blocks underground nor one block per block: at 16,000 blocks, one pixel of a 1080p picture covers about 21 blocks.

## How Horizon does it, and what is ported

`horizon-worldgen/src/lod.rs` samples columns, `horizon-client-render/src/lod.rs` plans and meshes, `gfx/lod.rs` draws.

| Horizon | here |
| --- | --- |
| Tiles of 16 x 16 columns, one per `1 << level` blocks. A tile splits within 8 of its sides (4 in Reduced) | same, levels 0 to 7, always 8 |
| Levels to 22, for its larger distances | 7 is enough for 1,024 chunks |
| A coarse tile is drawn until its four children are there | same |
| Heightmap from level 6, below that solid layers with caves | heightmap at every level |
| Overworld, Nether and End, also from saved chunks | the overworld of an own world, from the seed |
| Trees and other decoration up to level 2 | trees up to level 2, then the biome's mean (see Trees); no other decoration |
| Tiles fade in with a dither, 10 instead of 8 sides to join again | missing: tiles change at once |
| Far water is translucent | opaque, painted with the floor under it (see Water) |
| Quads of 24 and 12 bytes, up to 512 MiB kept | 12 bytes, 64 MiB at most |
| Disk cache, 512 MiB by default | none |
| Up to 8 threads | 1 to 3 |

Order of the work: 1 the sampler with its test, 2 store, plan, workers and draw, 3 run and measure it (next), 4 seam from loaded
heights, 5 slider and saved option, 6 (done: trees), 7 fades, 8 (done: water), 9 layers up to level 2, 10 disk cache
if filling proves too slow, 11 Nether and End.

## The sampler

`_lg_tile` gives 256 cells: height, top block, biome, water. Cells of 8 blocks and more stand for the
column in their middle, smaller ones for their first.

- **Height.** The terrain is a linear interpolation between densities at the corners of 4 x 8 x 4 blocks. `_dg_corners` finds the
  function under that interpolation. The sampler starts around the preliminary surface and looks for the highest change of sign. That takes 8
  to 12 densities a column, where a chunk computes all of them.
- **Biome.** The climate at the column, without the small jitter at biome borders.
- **Block.** `_sf_point` runs the generator's own surface rules for one column. It knows no slope, no badlands pillars and no icebergs.
- **Water.** Sea level only. Lakes from aquifers are missing.

Measured against `_wt_begin`, `_cm_begin` and `_sf_chunk` at 14 places of different biomes, seed 1234, 3,584 columns for each width
(896 at 32). Caves by carvers, trees and structures are in neither side.

| blocks a cell | height exact | within 4 | mean error | worst | block | biome | sea |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 97.4 % | 98.3 % | 0.40 | 87 | 97.2 % | 96.9 % | 99.2 % |
| 2 | 96.5 % | 97.0 % | 0.57 | 86 | 96.5 % | 97.5 % | 98.1 % |
| 4 | 96.4 % | 97.4 % | 0.46 | 37 | 94.4 % | 94.7 % | 98.5 % |
| 8 | 96.5 % | 98.0 % | 0.37 | 39 | 95.4 % | 95.4 % | 98.5 % |
| 32 | 97.4 % | 98.7 % | 0.25 | 33 | 97.2 % | 94.5 % | 98.3 % |

The rest is badlands pillars, icebergs, noise caves that open the surface, swamp water and aquifers.

Cost per column on one thread, median of five runs on a busy machine: 0.6 us at one block a cell, 5.3 to 5.9 us at 4 and 8, 6.3 to
7.0 us from 16 to 64. At 2 blocks the runs were too uneven for a median worth giving, the quietest took 1.6 us. A later run at a load of 37 on 14 cores took 10 to 34 us from 8 on, so filling takes several
times longer on a loaded machine. Meshing takes 3 to 5 us a tile. Making a generator takes about 10 ms.

## Sizes

Worked out by running the plan in Python with 24 full chunks around the camera, and the measured quads and costs per level. The
inner tiles are the coarse ones that stand in while finer ones are made, and they stay in memory while there is room.

| distance | drawn tiles | cells | quads | quads drawn | with inner tiles | CPU time | on 3 workers |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 64 chunks | 1,461 | 374,016 | 336,638 | 3.9 MiB | 6.1 MiB | 1.9 s | 0.6 s |
| 256 chunks | 3,187 | 815,872 | 1,014,619 | 11.6 MiB | 17.0 MiB | 5.3 s | 1.8 s |
| 1,000 chunks | 4,889 | 1,251,584 | 1,888,477 | 21.6 MiB | 29.8 MiB | 9.0 s | 3.0 s |

The last column assumes three workers with a core each. They run behind everything else, so loading full chunks makes it longer.
Splitting at 4 sides, Horizon's Reduced, would need 1,392 tiles, 605,000 quads, 6.9 MiB and 2.8 s at 1,000 chunks. It is the first
thing to try if the GPU cannot take 1.9 million quads. No GPU time is known yet: full terrain at 24 chunks costs 1.90 ms.

## Budgets

Fixed, whatever the distance:

| what | size |
| --- | ---: |
| Store of quads, one shared Metal buffer, pages of 64 quads | 64 MiB |
| Tiles of the frame, four frames of 8,192 | 0.5 MiB |
| Tables: 16,384 tiles, pages, wish list, colours of 65,536 states | 1.6 MiB |
| Generator and up to 3 samplers | test process with one: 18.4 MB in all |
| Stacks | 3 MiB |
| Disk | 0 |

That should stay near 100 MiB, which the first run has to confirm. While it is off, nothing is allocated, compiled or started. The
tables are zero pages that nobody touches.

A tile's pages return to the store four frames after it was given up, because the GPU may still read them. Above 7/8 of the pages or
tiles, those not wanted for 64 plans go first, then all that the present plan does not want.

## Threads

A quarter of the cores, 1 to 3 threads, in the class `utility`. The game, its ticks and the chunk workers are above that class, so
macOS gives them the cores first. The workers have their own generator in their own zone and never touch a world. One mutex guards
plan and store. A worker holds it to pick a tile and to copy its quads in, not while it samples.

The main thread plans when the camera has moved 8 blocks, at most every 8 frames while tiles arrive, and every 64 frames otherwise.
The coarsest tiles are made first, so the whole view is there early, then those that stand in for the largest pieces on the screen.

Switching it on stops the main thread once: the shader compiles and the generator is made.

## The edge to the full chunks

- `_stream_meshed` gives a mask of 64 x 64 bits of the chunks the full renderer draws, new in every frame. A tile is not drawn when
  its chunks and all around them are full ones. Tiles beside full chunks use a second fragment shader that drops pixels over them. So
  nothing is drawn twice, and a chunk that is not meshed yet shows distant terrain instead of a hole.
- The draw looks at the mask of its frame, so an older plan never covers a full chunk. A changed mask asks for a new plan after at
  most 8 frames. A plan takes 0.34 ms (median of 504 at 1,000 chunks, busy machine), too much for each frame while chunks load.
- A tile with a full chunk in it splits down to single chunks. So the edge always runs along borders of tiles, where walls are, and
  is one block fine. Coarser tiles stand in while those are made.
- Every tile has walls down to y -64 on its border. They hide the steps between tiles of different levels.
- A full chunk has no side faces towards a neighbour that is loaded and not drawn. There the side of the distant tile that lies over
  the full chunk is kept: a side goes only when both of its chunks are full ones. Distant terrain lies a ten-thousandth deeper, so
  that real faces win.
- **Known gap.** In the first second or two of a world, or after a far jump, tiles of 2,048 blocks stand in. Where full chunks cut
  through them there is no wall, and spots of sky can show below their edge.

## Colours

The mean of the block's picture. The side of grass has the tinted fringe laid over it, by the share it covers; under snow a white rim.
Real slopes are darker in the corners of steps, and real grass has plants on it. Measured on the same view with real chunks and with
tiles, before there were far trees: far ground was 6 to 15 % too bright, so sides are drawn at 0.85 of their shade and grass at 0.94. After that
five places differ by 0 to 6 %.

## Water

Near water is blended over the sea floor, which gets one step of sky light less for each block of water. Far water is one opaque
surface that computes the same in the vertex shader: `mix(floor * light(depth), water * light(15), share)`. The share is the mean
alpha of the water's picture. A top quad carries the water's colour, the floor's colour (5, 6 and 5 bits in `LQ_Y0`) and the light
of the floor (`LCK_WET`). Below 15 blocks no light is left and all floors count as gravel, which keeps the quads of deep sea large.
Colours are means of squares, close to the linear light that mip levels are made with.

- The walls of water cells are only seen through the near water at the edge. They have the colour of the lit floor, as if it went on.
- Far water lies 0.2 blocks lower, where the waves of near water are lowest. Otherwise the wall looks over them as dark dots.
- Ice is one colour, worked out over dark water.

To judge it, `MCASM_LOD_WAIT=1` and the same view at `--radius 24` and `--radius 12`: real chunks and far tiles in the same ring.
At 1,000 chunks and radius 16: 1,651,998 quads and 29.8 MiB, 1,458,293 and 27.1 MiB before.
Trees make it 1,721,596 quads and 30.8 MiB.

## Trees

They are not the trees of the world, but as many, as high and in the same colours. `lod_paint` puts them on the cells, so the sampler
and its test know nothing of them.

- **Where.** Each place of 4 x 4 blocks has one tree or none, by a hash of its position and the seed. The same seed gives the same
  trees at every level and each time a tile is made. A column takes the crown over it, and its own ground and biome, so tiles need nothing from
  their neighbours.
- **How many.** `biomes` in `lod.s` has up to four kinds of trees for each biome. The numbers are the tries a chunk of the game's features,
  less those that fail because a crown is there already: `256/A * (1 - exp(-tries * A / 256))` for crowns of A blocks.
- **How big.** `kinds` has the height, its spread, and how the crown falls off from the trunk. These are set by hand from the features.
- **Not on** water, ice, rock, sand, or ground steeper than 3 blocks in 2. There the crowns would hang down the slope as green stripes. For single trees the slope is
  taken over 4 blocks between columns that all their levels sample, so a tree does not come or go with the level.
- **Cells of 8 blocks and more** show no single trees: one crown a cell would be a box of leaves 8 blocks wide that comes and goes with the level. They get the mean:
  as much leaf colour as one sees from the side, `1 - (1 - share)^2`, and are higher by that share of the mean height of the crowns.
- A tree is a block of leaves down to the ground. There are no trunks and no gap under the crown, so trunks of birches do not show.
- Trees change to the real ones when a full chunk comes in.

Measured on the same view with real chunks and with tiles: five forests are 1 to 7 % darker, most of it in red,
the colour of trunks and bare earth that are missing. Forests drawn with single trees and
with the mean differ by 0 to 6 % in the same place, measured in clear air at 1,000 chunks. At 1,000 chunks and four places: 4 to 14 % more quads, and the store peaks at 52 MiB
after three far jumps, as without trees.

Cost of water, edge and trees together, against the version before them. 1,000 chunks, radius 24, 1920 x 1080 off the screen, in turns,
2026-12-29: 1,610,976 quads became 1,953,367 and the store 32.2 became 39.6 MiB. The view is full after 9.5 s in both (median of 3).
Median frames at three places: 1.72 to 1.79, 1.98 to 2.13 and 1.19 to 1.27 ms. Frames in a window have not been measured.

## With rays

`_lod_land` tells `rthw.s` of a buffer with the top, the height and the colour of each cell of the ready tiles, for `rt_distant` (`docs/RAYTRACING.md`). `lod_spread` fills it on the
main thread, 64 tiles a frame at most, and only then a tile counts for the rays. `lod_carpet` asks for tiles under the full chunks too, for this buffer only: they are never drawn.
With rays off there is neither buffer nor carpet.

Cost on the GPU, 3840 x 2160, 1,000 chunks, radius 16, 2026-12-30. The fastest 3 % of the frames of a start, median of three starts, builds in turns:

| | from 190 blocks up | at a lake |
| --- | --- | --- |
| as it is | 3.98 ms | 4.15 ms |
| the mirror of distant water at full size, as before | 4.38 | 4.38 |
| no walk over the heights: no shadows on distant land, no distant land in mirrors | 3.33 | 3.89 |

So the walks cost 0.66 and 0.26 ms. That is measured. What all of the light on distant terrain costs is an estimate from parts measured on different days: about 0.8 ms
from 190 blocks up, against the build that had none of it. The last row still has the light's colours, haze and pattern. Memory: 12 MiB for the buffer.

## Fog and depth

- The far plane becomes twice the distance: 32,000 blocks at 1,000 chunks. Depth is reversed in 32-bit float with near at 0.05, so at
  16,000 blocks one step is about 0.002 blocks. That moves no edge one can see. Near terrain gets other depth values, so with distant
  terrain on, near pictures are not byte-equal.
- The fog that hides the end of the terrain moves from the full distance to the distant one. The fog of the open air is stretched by
  distance / 1,024 blocks, never shrunk. Fog in water, lava, darkness and boss fights stays.
- Distant terrain is drawn after the full terrain and before the sky, so near hills hide it cheaply.

## Hooks

| file | change |
| --- | --- |
| `gfx.s` | `_gfx_far_fn`, 0 while off, called between terrain and sky |
| `main.s` | `_lod_far` after `_sky_far`; `_lod_frame` after `_sky_frame` |
| `stream.s` | `_stream_meshed`, reads only |
| `surface.s` | `_sf_point`, `_sf_noises`; `sf_apply` has a second entry with the biome given |
| `density.s` | `_dg_corners` |
| `Makefile` | modules `lodgen`, `lod`; `lod.inc` |
| `rpload.s` | `_lod_stop` before the pictures of the blocks change; the next frame starts anew |

## Where it is on

Only in the overworld of the player's own world. In other dimensions and on a server nothing is drawn, and fog and far plane stay as
they are without it. The workers never look at a world, so leaving one needs no care: at the title they finish what was wanted and
wait. The same seed goes on with its tiles, another seed starts anew. The memory stays until the game ends. All worlds that can be
opened have the default generator, so the seed is enough. `MCASM_LOD_LOG=1` says when it turns on or off, and for which seed.

## Tests

    tools/t.sh lodgen surface climate vterrain density noise rng jmath pack json
    tools/t.sh lod lodgen surface climate vterrain density carver noise rng jmath pack json

The first compares the sampler with the generator, and the quads with the cells. The second runs plan, workers and store with
stand-ins and checks that every place in reach is under exactly one tile, at 64, 256 and 1,000 chunks, after a flight and after a
change of the seed. It also runs the draw pass without an encoder.

    E2E_BIN=<test build> test/e2e_farnear.py OUTDIR      the ground near the camera is the same with and without it
    E2E_BIN=<test build> test/e2e_farworlds.py OUTDIR    packs, Nether, title, another seed, a server, quitting at work
