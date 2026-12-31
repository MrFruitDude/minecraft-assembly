# Hardware ray traced light

`MCASM_RT=1` turns it on. Without it (or with `MCASM_RT=0`) nothing of it runs: no shader is compiled, and what the game
draws stays the same byte for byte. It needs a GPU with ray tracing (every Apple silicon Mac; the M3 and later do it in hardware). If the Mac cannot do it, the game says so in its log and goes on as without it.

| variable | |
|---|---|
| `MCASM_RT=1` | on |
| `MCASM_RT_WATER=1` | ripples as square as the blocks, in place of smooth waves |
| `MCASM_RT_INNER=1080` | how many lines the picture has that the world is drawn in |
| `MCASM_RT_NEAR=6` | so many chunks each way are met block by block; beyond them rays meet the height of the land |
| `MCASM_RT_GLASS=0` | light goes through glass as if it were not there, and glass looks as the game draws it: to compare |
| `MCASM_RT_WAIT=1` | for pictures and tests: every frame builds all missing structures at once, not about a millisecond of them |

## What language is it

All code that runs on the CPU is hand-written ARM64 assembly: `src/rthw.s`, `src/rtmend.s`, `src/rtlamp.s` and `src/rtplant.s`, which call Metal by `objc_msgSend`.
**The shaders are Metal source** (`src/shaders/rtworld.metal`, `rtframe.metal`, `rtlod.metal`), as all shaders of the game are. There is no documented way to
give Metal machine code of one's own for Apple's GPU. Apple's tools can also assemble the intermediate form (AIR) that the Metal
compiler writes; measured, it is no faster (0.351 against 0.349 ms), as the driver compiles the machine code from it either way, and Apple
documents neither its language nor its stability. So the game does not use it.

## What the rays meet

- One primitive acceleration structure for each mesh of opaque and cutout quads. It reads the game's own vertices; there is no copy.
  Solid and cutout quads are two geometries. Solid ones end a ray in hardware; only cutouts (leaves, grass) ask the block picture for
  holes, by `intersection_query`.
- One instance structure for all sections up to 6 chunks each way, also behind the camera. It is made again only when a mesh
  has come or gone or the camera has changed its chunk. Four of them take turns.
- Places are relative to an anchor at the camera's chunk and height, so that they stay exact far from the origin. It moves with the chunk, and when he is more than 8 below or 24 above it: the lamps' cells reach 128 blocks from it.
- What is given up (a mesh that was replaced, a chunk that was left) is kept until the third frame after it.
- Mobs, things, chests and the player ("beings" in the code) get a structure of their own each frame, over the quads the game draws. The
  instance structure has a place for four of them, each with its own bit in the mask. So a frame only refits a copy of it, which takes
  about a ninth of the time a new one takes (0.05 against 0.45 ms, measured apart from the game). Alone in the first person the own body
  is built for the rays and left out of the picture (`_hr_self`). Mobs out of sight are built too, as their shadows may be in sight.
- **Farther away the height of the land stands in**: 1024 x 1024 columns about the camera, from the game's own height maps, 32 chunks brought up to date a frame. A ray
  that leaves the structures steps from chunk to chunk by their highest column, and only where it is lower than that from column to column. It throws the shadows of hills and
  far trees (as pillars).
- **Beyond the loaded chunks distant terrain goes on** (`rt_distant`, only with `MCASM_LOD`): the tops and colours of its tiles, as they are drawn, in a buffer of 12 MiB. A ray
  steps from cell to cell, 96 at most (144 in mirrors), and over 4 x 4 cells, a tile or 4 x 4 tiles at once where it is higher than they are. Where haze leaves less than 3 % of distant land
  no ray goes to the sun (three quarters of its light stand in), and far water that would show less than 1 % of a mirror image shows the sky; both fade in up to 8 and 3 %. So hills throw shadows on each other, and water, near and far, mirrors
  distant land. It needs no structures, so the pass that draws distant terrain can ask it too, without the memory the driver takes for rays in a render pipeline.
- Glass, stained glass, their panes and tinted glass have structures of their own, with a bit of their own in the mask: see *Glass*.
- Not in it: particles, clouds, water, ice, slime, honey, portals.

## A frame

The world is drawn smaller inside: half the width and height from 2000 lines on (4K: 1920x1080), two thirds from 1200 on, the full size below. Many frames together bring it to the full size. The HUD
and all text are drawn at the full size after it.

1. `_hr_prepass`: releases what is old, lists the sections, builds new structures (24,576 quads a frame at most), gathers the lamps, works
   out the sky's table and the light (`rt_sky_cs`, `rt_air_cs`). The camera is moved by a part of a pixel, another one in each of 32 frames.
2. One pass draws what is solid, once: colour, the game's light, two normals (of the face, and with relief), motion, how near water is, depth.
   Mobs give their own motion, from the last frame's quads. Block pictures use finer levels, as all frames together have the detail.
3. `_hr_light`, kernels: exposure; for one pixel of four the sun and the three strongest lamps; the places of the bounce; then the light of all
   pixels, which take from their neighbours on the same ground what those have found, and send a ray of their own where there are none (edges,
   grass, leaves); then the water and what glass mirrors at half size, and at half size too what
   distant water mirrors (`rt_far_water_cs`).
4. A pass for what one can see through, on top: water (from its half-size picture), glass, clouds, particles, distant terrain, the hand.
5. `_hr_finish`, kernels: how each pixel has moved and which colours are about it (`rt_around_cs`), the full size (`rt_up_cs`), glow; a last pass
   for the tone curve on the game's own picture.

**To the full size.** Own method, after Karis 2014 and Yang and others 2020: the last picture is read where the place was then (16 texels, Catmull-Rom),
held to the colours now about it, and gets as much of the new frame as a sample lies near the pixel. MetalFX's temporal upscaler was measured for
comparison: 2.3 to 2.45 ms against about 0.8 to 1.0 here, and 400 MB of its own.

**Noise.** Only the direction within the sun's disc is random, so shadows are soft far from what throws them; the frames average it. Lamps, bounce and water have no
random numbers.

## The light

- Colours are linear. The picture holds the 1/2.2nd power, so that what the game draws itself blends as it always did.
- **Sun and moon**: a ray to somewhere in the disc, for one pixel of four and wherever its neighbours cannot use that. Plants let the sun through: they take it from both sides, and one less than 0.8 blocks
  away throws no shadow on them.
- **Light that comes back** (one bounce and, as the places light each other's surroundings, all after it): 32 x 16 x 32 places about the
  camera, 2 blocks apart, and as many 8 apart. Each has the light of six directions, from 48 rays that always go the same ways, and how
  far it is to something solid along the axes. 256 of the 32,768 places are worked out again each frame, so light follows a change within
  a second or two (at once after `/time set` or a night in bed); nothing is random, so there is no noise. A pixel takes the eight places around it and leaves out those behind a wall.
  Farther away than some 115 blocks, and where all eight are inside of blocks, a guess stands in. `rt_probe`, `rt_bounce`.
- **Relief**: the normal of a texel leans by how bright its neighbours are in the block's own picture. No other pictures are needed. It
  fades out between 14 and 44 blocks. `rt_relief`.
- **Lamps**: `_hl_scan` looks for blocks that give light when a section gets its structure. Lava counts by its surface in parts of 8x8x8
  blocks, light that fills whole blocks in parts of 4x4x4; the ray goes to the nearest of these blocks. They go into cells of 8x8x8 blocks about the camera, 32 lamps a cell. A pixel asks for
  the three strongest of its cell with a ray, or its neighbours; the others count by what the game's light map says of the way there. No random numbers, so there is no
  noise. Farther away than about 90 blocks the light map alone decides. Eight colours: flame, soul fire, redstone, lava, sea
  lantern, glowstone, portal, green.
- **Sky**: scattering once, summed up in a table by direction, and an estimate of the rest. In twilight the colour is changed by eye.
  From it come the light on the six sides of a cube, the haze, and exposure; in caves the exposure rises (`rt_open_cs`).
- **Water**: eight waves. The mirror looks along its way through the picture first and sends a ray only if that does not show it. What lies below comes from
  the picture, where the bent look meets the ground, with loss by depth and light drawn together by the waves on the floor. The mirror is a little stronger than Fresnel's, by eye. Under a high sun the water keeps
  more of the light, or a lake looks like a pool. One of two places of the mirror is worked out a frame, in a checkerboard. 
- **Under water**: the surface from below is a window to the sky and around it a mirror of the ground, the picture first, then a ray. Light on the ground is
  drawn together by the waves. Shafts of light have a closed form, the integral of a sum of sines along the line of sight, so they need
  neither steps nor rays; for the same reason nothing throws a shadow into them.
- **Rain**: the sky is even and grey, there is no sun, the haze is thicker, and the streaks take the light of the sky (`weather_rt_fs`).
- **Shade in corners** and how much of the sky reaches a place are the game's own.

- **Distant terrain** (`rtlod.metal`) takes sun, sky and haze from the same functions as near land. The sun's shadow has a soft edge by how closely the ray passes the land, without
  random numbers, as nothing averages these pixels over time. A faint pattern by place stands in for the block pictures and fades out where it would be finer than a pixel. Its water has waves, floor and mirror as near water has.
  The mirror is made before the land is drawn (`rt_far_water_cs`, no structures): where the line of sight meets the level of the sea, nothing near is before it and the tiles have no land there.
  It lies in the picture of the near water's mirror, where that has nothing to say. A pixel that finds nothing in it, at an edge, walks for itself.

## A wormhole's mouth

What a wormhole bends comes from the frame's picture where that has it, and else from two cube maps (`docs/WORMHOLES.md`). Those are drawn in the frame's light, or a rectangle is seen where the
frame's picture ends.

- `_hr_side` puts the air of one side in place while a face of a map is drawn. The other side has its own `RtAir` and table of the sky, seen from under the open sky.
- `mouth_rt_fs` lights the terrain in them: relief, sky, haze, exposure, light that comes back, the sun. **It sends no rays**: a pipeline of the picture that does costs 1.2 GB. Shadows come from the
  land's heights (`rt_distant`, at most 96 steps), and only on his own side, as only its heights are kept. `_wh_heights` takes the hidden portal out of them. There are no shadows of single leaves,
  beings or coloured glass in a map, and lamps are the game's light map.
- Exposure changes with time and a map's faces are of different times: `WhLight` keeps what each was drawn with, and the shader brings it to that of today.
- When he passes the middle, `_hr_exchange` makes the other side's air his and his the other side's. So nothing gets lighter or darker there, and then his eyes get used to the place.
- **In the throat** the frame's camera stands still at the ball while he goes on. `RU_WITHIN` says how far he has come, else `rt_up_cs` would take everything for resting and mix it with where it was before.

## Glass

- When a mesh of translucent quads is new, `_hp_glass` (`src/rtplant.s`) marks the quads that are glass, in the spare byte that plants use too. Only a mesh with such
  quads gets a structure, and it holds these alone. The rest of the translucent quads (water, ice, slime) is never met by a ray.
- **Rays that look for something solid never see glass.** Only after one has met nothing solid does `rt_stained` ask for glass, and only if the ray crosses the box that holds
  all glass with a colour near the camera (`stain_low`, `stain_high`; `pane_low`, `pane_high` hold all glass).
- **The mere way to that question makes kernels slower**, also where no ray takes it: with glass 40 blocks away and none on any ray's way a frame at 4K cost 0.5 ms more. So the four
  kernels that ask are made twice, by the function constant `GLASS`, and the one with it runs only when it can matter: `stains_seen` (`src/rthw.s`) looks whether the box of coloured glass,
  and where its light goes, is in the picture at all.
- **These kernels are made beside the game** (`glass_ready`) when glass first comes near, and stay: they take about 50 MB. Until they are there everything is as with `MCASM_RT_GLASS=0`.
  Compiling them takes over 2 s, but macOS keeps the result. So where there is no glass about they are made once all the same, without haste, and thrown away.
- **Clear glass** lets all light through but for its frame. Its frame shadows the sun and the moon only within `clear_far` (24 blocks) of the eye and fades over the last 8, as villages are
  full of it: only sections that near have the bit sun rays ask for (`clear_low`, `clear_high`). Lamps, the bounce and the sun in mirrors pass it by. Mirrors show it, and it is a mirror.
- What goes through a pane has the hue of the texel; dark colours and the frame let less through. Several panes multiply. A block of glass counts once: by the side where the light comes in
  or the one where it leaves, whichever takes more, as the mesh leaves out sides that touch something solid. Tinted glass lets nothing through. After 24 sides it is dark.
- The colours of the sun's share and of the three named lamps' are in a picture of their own (`PIC_PANE`, 16 bits each), which only kernels with `GLASS` write and read. The bounce goes
  through the same function.
- **Mirrors**: `rt_glazed` lays the four nearest panes on the way over what a mirror ray has found, for the water and for glass.
- **Glass as a mirror**: `rt_pane_cs` finds the nearest pane of a pixel, at half size and one of two places a frame, and what it mirrors: the picture first, then a ray. It keeps how far
  the pane is. `translucent_rt_fs` takes the image where that distance is its own, 4 % of it straight on and more at a flat angle (Schlick). The kernel runs only for the part of the picture where the box of all glass is (`panes_seen`), and writes into the picture that had the colours.
- Seen through a pane, things take its colour (`rt_pane`), weaker than the light it throws, by eye.
- A pane behind another has no mirror image, and glass farther away than `MCASM_RT_NEAR` looks as the game draws it.

## Plants that move

Leaves, vines, grass, flowers, crops, kelp and hanging things sway by place and time, all by one function, `rt_sway`. Gusts travel over the land; rain
strengthens them; what stands in water follows a slow current. The time is that of the game's frame, so a paused game stands still.

- `_hp_mark` (`src/rtplant.s`) says of each quad once, when its mesh gets a structure, how it moves (stands, leaves, hangs, in water, on water) and how many blocks it is
  from its hold. This goes into a spare byte of the quad. Roots stay fixed, plants of several blocks join, and leaves move by their place alone, so neighbours do not tear.
- The vertex stage moves the corners. **The structures do not move and are not built again.** Where a ray comes across a plant's quad at rest, the shader asks how far that place has swayed and
  reads the block picture there. So shadows and mirrors follow for nothing but this one sum for each such quad.
- What a plant leans out beyond its own quad is missed by rays: a thin strip at the edge of its shadow, wider for tall kelp.
- The motion of each pixel is computed from the same function, for this frame and the last one, so the picture does not smear.
- With rays off no plant is marked, and the picture is the game's.
- Bamboo and big dripleaf stand still on purpose.

## Memory

At 4K in the test program, noon: 1.08 GB above the same view without rays. About 110 MB are structures (194 bytes a quad, 0.56 million quads; all chunks of a render distance of
16 would be 2.9 million), 183 MB pictures, 20 MB buffers. The rest, about 765 MB, is set aside by the driver and does not appear in Metal's own count:
about 450 MB as soon as one kernel that sends rays is used, however many follow, and about 117 MB with the first structure. If a render pipeline sends them it is 1.2 GB; that is why only kernels do.

Merging faces for the rays was measured and left out: whole faces of the same picture merge only about 2.2 to one, and cutouts not at all. The nearer limit with the height of the land saves more than twice that.

## When the GPU hangs

macOS now and then ends a frame with rays as hung. Why is not known yet; without rays our tests never saw it (44 starts). That frame is lost and the next ones come,
but of a program that hangs twice within seconds macOS may take nothing more, and its picture stands still. `src/rtmend.s` looks at how each frame ended:

- **A hang of our own**: rays pause for 10 s, the second time for a minute, the third time until the game is started again. After ten minutes without one it counts from the start.
- **A frame lost to the hang of another program**: rays stay. The game waits for the frames on their way, throws away all structures and builds them anew, as after a pause, so shadows and mirrors are not
  whole for a moment. Without that, frames after a lost one read where nothing is ("GPU Address Fault"): seen six times, each time just after a lost frame, probably from a structure left half built.
- **An address fault** of a frame that was on its way with a lost one belongs to that. Any other counts as a hang of our own.
- **macOS turns our frames down**: the game makes a new command queue, and rays pause for a minute. In the one real case looked at, the old queue was turned down 12 times in 8 s
  and a new one was taken each time. If the new one is turned down as well, rays stay off, a new queue is tried every second, and at the third a notice of macOS's own says so, as nothing the game draws is seen.
  This part works without rays too.

The chat says each of these. While rays pause the world is drawn as without them, into a picture of 16-bit colour, as the pipelines are made for it, so a value can be off by 1. Afterwards
all structures are built again, since the lost frame may have left some half done.

The test program can make up such errors, and nothing hangs: `MCASM_GPU_FAULT=800h900i3` says that frame 800 hung and that from 900 on all are turned down until there have been three new queues (`v`: the hang of
another program, `p`: an address fault); `MCASM_GPU_PAUSE` is the first pause in ms.

## Files

`src/rthw.s`, `src/rtmend.s` (hangs), `src/rtlamp.s`, `src/rtplant.s`, `src/shaders/rtworld.metal` (light and rays), `src/shaders/rtframe.metal` (passes and kernels of a frame), `src/shaders/rtlod.metal`; hooks in `src/client.s` and `src/entmodel.s` (the own body, no round
shadows), `src/gfx.s` (`_hr_*`, through weak symbols:
programs that link gfx.s without rthw.s work), `src/lod.s`, `src/wormhole.s`, and in `src/stream.s` `_stream_solid`, which lists the meshes, and `_stream_heights`.

## Sources

Apple, *Metal ray tracing* and *Metal Shading Language Specification*. Schlick 1994, *An inexpensive BRDF model for physically-based
rendering*. Nishita and others 1993, *Display of the earth taking into account atmospheric scattering*. Bruneton and Neyret 2008,
*Precomputed atmospheric scattering* (the numbers of the air). Hillaire 2020, *A scalable and production ready sky and atmosphere rendering
technique* (the table by direction). Henyey and Greenstein 1941. Cigolle and others 2014, *Survey of efficient representations for
independent unit vectors*. Majercik and others 2019, *Dynamic diffuse global illumination with ray-traced irradiance fields* (the places). McTaggart
2004, *Half-Life 2 / Valve Source shading* (six sides of a cube). Karis 2014, *High quality temporal
supersampling*. Yang, Liu and Salvi 2020, *A survey of temporal antialiasing techniques*. Jimenez 2014, *Next generation post processing in Call of Duty: Advanced
Warfare* (the noise). McGuire and Mara 2014, *Efficient GPU screen-space ray tracing* (looking through the picture). Nothing has been taken from a shader pack or from Iris.
