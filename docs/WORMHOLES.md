# Nether wormholes

An optional mod for the ARM64 game, off unless `MCASM_WORMHOLES=1` is in the environment. Off, portals, pictures and saves are those of the game without it. On, the mouth stands in place of the portal and its frame, see [The portal is hidden](#the-portal-is-hidden). He walks or flies into it, through a throat 8 radii long (`/wormhole throat N` makes it another length) and is in the other dimension without a loading screen, see [Walking through](#walking-through).

Approach a lit Nether portal and see a spherical mouth anchored to its frame. Walk sideways and near blocks shift against the distant landscape. A single landmark appears several times in narrowing rings near the rim. Walk into the throat, stop, turn around and see the Overworld behind you and the Nether ahead. Backing out should be as continuous as walking through.

The reference is [Wormhole Traversal Visualized](https://youtu.be/Xo3u0zl7gMQ). Jackson Veigel describes the [renderer and equations](https://www.overvieweffekt.com/explore/wormhole-traversal). Use the traversable wormhole model in [James, von Tunzelmann, Franklin and Thorne](https://arxiv.org/abs/1502.03809). Correctness here means agreement with that model.

## Implementation order

1. **Make both sides available.** The [current dimension switch](PARITY-dimension.md) unloads the source. Keep a bounded set of destination chunks lit and ready while the source remains visible. Reuse the portal search in `src/portal.s`. Apply the 8-to-1 horizontal world scale to locating the exit only. Local distances and speeds stay in blocks and blocks per second. Looking through a mouth must leave the save untouched.
2. **Check the geometry.** Use a double-precision reference solver with independent controls for mouth radius, throat length and lensing width. Trace rays from the camera in either world or inside the throat. For an inward ray from outside, compare its impact parameter with the throat radius. Below it the ray crosses, above it the ray turns back, and equality is the limiting orbit. Handle that limit explicitly.
3. **Build a dedicated Metal pass.** Trace curved paths against nearby blocks and entities on both sides. Use the first visible surface along each path. A sky lookup works only for rays that escape. Keep foreground occlusion, hands and HUD correct. Cache repeated ray calculations by symmetry, refine at the rim and reuse GPU buffers. Release destination resources when no longer needed.
4. **Move through the same geometry.** Use the actual linked frames to orient the camera and motion. Keep one authoritative player throughout. Commit the crossing once, allow reversals and handle a missing or obstructed exit without losing the player or inventory.

## Acceptance checks

- Compare Metal against the reference solver on an asymmetric grid, in both directions, at the center, both ends and close to the rim. Check the destination, angular error, image orientation and first hit. Report unresolved rays separately.
- For radius 1 and throat length 2, a ray with impact parameter 0.6 turns **1.5 radians inside the throat**. A radial ray turns zero. These checks exclude the bends outside the throat.
- Walk, stop, look back and reverse through aligned and perpendicular frames. Test negative coordinates, an obstructed exit, a broken link, repeated crossings and save/reload. Watch for camera jumps, duplicate entities and frame stalls.
- Compare frame time, FPS, CPU time, GPU time and peak RAM with the mod disabled, enabled out of view, near a mouth and during traversal. Use the same seed, camera path, resolution and view distance. Verify the disabled build against the [base game](../PORTING.md).

## Status

Written 2026-12-29. All four steps are done, and near blocks of the far side are seen from the right place while he is close to an end of the throat ([Close to an end](#close-to-an-end)).

| part | where | checked |
|---|---|---|
| geometry, double precision | `test/wormhole_ref.hpp` | `test/wormhole.sh`, about a minute, no game. 15 planted faults have to be noticed |
| bent light, the picture | `src/shaders/wormhole.metal` | the same script: `test/t_whlens.mm`, against a picture made without any of its code |
| radius, orientation, cube faces | `src/whgeo.s` | the same script: `test/t_wormhole.mm` |
| portal, how it is hidden, destination chunks, cube maps, the frame that is bent | `src/wormhole.s` | the same, between stand-ins for the game (`test/wormhole_mock.hpp`) |
| in the game: off is the game without it, on saves nothing, the hidden portal, travel, pictures | `test/e2e_wormhole.py` | the script itself, 18 parts, under two minutes on an idle machine |
| the way through the throat | `src/whway.s` | `test/wormhole.sh`: `test/t_whway.cpp`, against an integrator that knows none of its formulas |
| walking through | `src/whcross.s`, `_dim_swap` and `_dim_look` in `src/dimension.s` | `test/e2e_whcross.py`, some minutes; `test/lvljobs.sh OBJECTS lvlswap`, `test/lvlcross.py` |

### Geometry

The paper's metric (equations 5 and 7): `r = rho` in the throat, `|l| <= a`. Outside it `r = rho + M (x atan x - ln(1 + x^2) / 2)`, `x = 2 (|l| - a) / (pi M)`, and lensing width `W = 1.42953 M`. The paper's footnote prints 1.42053, but its own formula gives 1.42953. In the world `r` is the distance from the mouth's centre, everywhere: space is bent all around, the farther the less.

`whg_outside` and `whg_trace` in the shader know a place where flat space begins. They are only for the test now, the picture uses the whole metric.

Angles of the largest difference between the shader (32-bit floats) and the solver, by how close the impact parameter `b` is to the throat radius:

| distance from the limit, abs(1 - b/rho) | from outside, radians | from the far side or within the throat |
|---|---|---|
| 0.1 and more | 0.0000088 | 0.0000036 |
| 0.01 | 0.00022 | 0.000073 |
| 0.001 | 0.0033 | 0.0016 |
| 0.0001 | 0.18 | 0.021 |
| 0.00001 | 1.9 | 0.2 |

At the limit the angle itself grows without end, so a float's last digit decides where such a ray goes. No sampled ray came out on the wrong side and none was left unresolved.

**Which way is up there.** Both frames stand upright, so the far world is glued on with one mirror: along the way through. Going in to the north one comes out to the north, with right on the right. Between perpendicular frames x and z change places. From x to z that is the ordinary portal's turn of 90 degrees. From z to x it is -90, the way back undone, where the ordinary portal turns by +90 both ways. A ray that goes through beside the axis without bending comes out mirrored about it, which no upright gluing avoids.

### The figures

With the mouth's radius `rho` as 1 the throat is 8 long and the lensing width 0.05. The film's throat is 0.01, which leaves no way to go through.

The length, 0.01 to 32 radii: `/wormhole throat 12` in the chat, at once, also for one who is within (he stays at the same part of the way), and remembered as the option `horizonWormholeThroat` (hundredths; not in `options.txt` while it is 800). `/wormhole throat` says what it is. `MCASM_WORMHOLE_THROAT` comes before the option when the game starts. `MCASM_WORMHOLE_LENSING`, in radii, changes the bend outside. The page's live view has 0.5 and 0.1. Lensing 0 is flat space with a hard edge, a glass ball. With `MCASM_WORMHOLE_AT="x y z radius"` the test build puts the mouth anywhere, for pictures.

From 6 radii a far landmark appears again and again towards the rim. The page gives how thick these images are, the integrator of `test/t_whlens.mm` finds:

| throat | first, degrees | second | third |
|---|---|---|---|
| 0.01 | 8.199 (page 8.2) | 0.256 (0.26) | 0.00034 (0.0003) |
| 1 | 6.547 (6.5) | 1.549 (1.5) | 0.243 (0.24) |
| 4 | 3.946 (3.9) | 2.349 (2.3) | 1.065 (1.1) |

The same integrator gives the whole angle of Ellis's wormhole, `r^2 = l^2 + rho^2`, which is an elliptic integral, to 6e-9 radians.

### How the picture is made

A ray stays in one plane through the centre, so it is an angle over `r`: the straight line's plus a small rest that depends only on the impact parameter and `r`. A table of that rest is made once, on the GPU. It gives the bent path itself, not only where it ends. Against the page's equations it is off by at most 0.0001 radians. For every frame a small picture (64 x 362, `wormhole_paths`) then holds how far each ray has turned at each place, for the camera's distance: a step along a ray is one look into that.

- **Below the critical impact parameter** the path goes on in the far world. A cube map around the exit, 512 x 512 a face, has the distance beside the colour, and the path is followed until it meets what the map shows. So near things shift when one steps aside.
- `wh_scene` and `wh_cube` look for the place first and refine it afterwards, outside that loop. The GPU does 32 pixels at once, and one that refined within the loop held up the others. That alone is a sixth of the pass, 1.55 to 1.29 ms near the mouth and 0.87 to 0.72 ms from 25 blocks at 1920 x 1080, with the same picture.
- A frame in which no pixel is bent is drawn as if there were no mouth, straight into its own target (`Lunbent`): from 3 radii when the whole picture is more than 1.95 radians from the way to the centre, from 18 radii also when all within 16 radii of the mouth is beside the picture. The cube maps then get a new face only every 32nd frame. Nearer than 3 radii his own world is bent behind him too, so the pass stays.
- **Above it** the path comes back into the own world. While a mouth is to be seen the world is drawn into a picture of its own, without the mouth, and `_wh_compose` draws the frame from it, following each path through picture and depth. What is not on the screen or hidden there comes from a second cube map, around the mouth on this side, with sky, clouds and water.
- Hand, names and interface are drawn afterwards and stay straight. What stands before the mouth hides it. Water, glass and rain before it are drawn over it once more. Since water writes its own depth, a copy of the depth before it is kept, only when translucent terrain is as near as the mouth.
- On the rim itself a pixel takes 8 rays, beside it up to 6, and the map's smaller copies follow from the angle between them. When the camera moves by 0.01 blocks the picture changes as much as the reference does (0.35 and 0.39 of 255 from 6.8 radii, 1.49 and 1.50 from 2.2): nothing sparkles. Nothing is tinted, brightened or darkened.

**Where it stops.** The bend goes on for ever and is about `2 M / b` radians: 0.5 degrees at 8 radii from the centre's line, 0.25 at 16. Between these it is faded to nothing. Who looks away from the mouth, more than 90 degrees, sees it fade too, up to 112, once he is 3 radii away. After the portal opens it grows for 60 frames.

**Close to it and within.** He is in bent space from the start, so nothing changes when he comes nearer. On the ball he is at the throat's end, `r = rho`. Within it the shader gets his `n` and `l` ([Where he is](#walking-through)) instead of a place (`WM_AT`): a ray with impact parameter `b` turns by `(a - l) b / sqrt(rho^2 - b^2)` more on its way out of his own end and by `(a + l) b / sqrt(rho^2 - b^2)` to the other. Ahead is the far world, behind him his own, each repeated in rings, the closer the nearer to the middle between them. In the middle he changes worlds, and the same two are there with their names exchanged. The walking sway moves the camera within the throat too, and over its end before or after he himself is there (`wh_dist`), so it makes no jump.

**Dense rings.** In a long throat the outermost rings are thinner than a pixel. Where a ray turns by more than 0.8 to 2.4 radians from one pixel to the next `wh_cube` goes over to the mean of eight looks around the circle, which is what so many rings look like: no pattern and no sparkle.

**Against the reference**, a checkered scene of boxes for which every ray is integrated in double precision and stopped by the first box on its bent path, 960 x 540, 9 rays a pixel. Mean difference of 255, in brackets the same without any bend:

| camera, radii from the centre | through | ring, up to 1.2 radii | up to 8 radii |
|---|---|---|---|
| 2.2 | 1.9 (81) | 4.2 (25) | 1.3 (12) |
| 2.5, at the rim | 2.5 (87) | 8.7 (45) | 1.6 (16) |
| 6.8 | 2.5 (71) | 10.2 (48) | 1.4 (3.7) |
| 6.3, from the side | 2.4 (61) | 6.7 (34) | 1.5 (4.2) |
| 20 | 1.7 (22) | 4.8 (19) | 2.9 (4.8) |

At the end of a throat of 8 radii, 160 x 90 with 25 rays: the far side 4.1 (85), the own side 3.8 to 4.9 (35 to 52), and from outside through it 4.2 (75). At 32 radii 5.0, 4.0 to 5.3 and 4.7. Close to the exit's own surroundings more pixels are off: a cube map does not know what its centre does not see.

What is left are edges of checks and boxes, and the places no picture has: hidden from the camera and from the mouth's centre. There the colour from beside stands in. In flat space or with the bend at 1e-7 the frame outside the mouth is the ordinary one, byte for byte.

A mouth of radius `min(width, height) / 2 + 1.25` of the opening, at most 8: 2.25 for the usual frame of 4 by 5 blocks.

### What is wrong with it

- Close to an end of the throat the corners of near blocks are still a little frayed: what lies beyond the edges of the screen comes from a cube map ([Close to an end](#close-to-an-end)).
- With `MCASM_WORMHOLE_LENSING=0` the picture from within the throat is not right: the pass that draws it runs only with a bend.
- The far side has terrain, water, sky and clouds, as far as its meshes go, but no entities or portals. Where it is the overworld it has distant terrain too, with `MCASM_LOD`. One face is drawn again every fourth frame.
- When he leaves the ball the picture ahead widens within a few frames, by about a seventh: the bend at the throat's end.
- The own side's cube map has no entities, so these are missing in the narrow ring at the rim. Everywhere else they are bent. It has all loaded chunks and, with `MCASM_LOD` and in the overworld, distant terrain (`_lod_face`). That has one plan, of the overworld, so whoever draws a picture says of which side it is; before that, grass of the overworld stood in the Nether within the throat and at its mouth. Test: part `sides` of `test/e2e_whcross.py`, which counts what each side's pictures get.
- What is seen through water or glass before the mouth, beside the ball, is not bent.
- Only an exit that exists and whose surroundings are saved is shown, 3 chunks around it at least. From 32 blocks on it is loaded as far as he sees, where that is saved, and from 10 blocks on also where it has to be made: so walking up to a portal can generate chunks on the other side. Looking from farther away generates nothing. Otherwise the portal is the ordinary one, block for block.
- The first look will stop the game for a moment, not measured: the shader is compiled, and the exit is searched for. The same search for a teleport took 20 ms with 361 saved chunks ([PARITY-dimension.md](PARITY-dimension.md)).
- Memory while a portal is near: two cube maps with distances, together 29 MB, a third pair of pictures of about 15 MB for the ends of the throat, and a second picture with one or two depths as large as the frame, 16 to 24 MB at 1920 x 1080.
- Opening a dimension opens the generator's file `horizon_asm_unfinished.bin`. If it was missing it is there afterwards, empty.

### Hooks

`src/main.s` `Lframe`: `_wh_update` after `Lready`. `src/gfx.s` `_gfx_frame`: `_wh_prepass` after `Lglow`, `_wh_draw` before the translucent terrain, `_wh_compose` after the rain and the world's border, and at the end weak stand-ins for the three, `_gfx_pass`, `_gfx_handles` and `_gfx_terrain`. `Makefile`: `whgeo wormhole` in `MODS`. For hiding the portal: `Lveil` in `src/mesher.s`, `_stream_touch` and `R_VEIL` in `src/stream.s`, `_wh_hides` in `src/particle.s`. For the player in the hidden frame: `Lboxes` in `src/player.s`, `Lwall` in `src/vitals.s`, `eye_block` and the swirl in `src/overlay.s`, the outline in `src/main.s`. For walking through: `_whx_begin`, `_whx_lift`, `_whx_tick`, `_whx_frame`, `_whx_eye`, `_whx_look`, `_whx_roll`, `_whx_saved`, `_whx_command` and `_whx_view` in `src/main.s`, `_wh_in` in `src/view.s` and `src/player.s`, `_whx_hand` in `src/entmodel.s`, the option in `src/options.s`, `_wh_holds` in `src/portal.s`, `_whx_light` in `src/client.s`, `_view_turn` in `src/view.s`, `_clouds_other` in `src/clouds.s`, `_stream_reach` and `_stream_place` in `src/stream.s`, the distance and time budget of a looked-at level in `_ew_pump` (`src/entworld.s`). Switched off each hook costs a load and a branch.

## The portal is hidden

No block changes. The world, what is saved, what a server is told and the portal's own rules see the obsidian and the portal as always. Only the mesher draws them as something else.

- **What is hidden**: the portal's blocks and the obsidian directly around them, corners included when they are obsidian. A side that another portal shares stays. Other obsidian stays, also when it touches the frame.
- **As what**: air. The lowest row, where it is sunk into the ground, looks like the ground before or behind it (whichever has nothing solid upon it), so there is no trench. Dirt under a standing frame looks like the grass beside it, because grass dies under a frame.
- **How**: `Lveil` in `src/mesher.s` replaces those states in the mesher's copy of the blocks, before any face is chosen. Neighbours therefore get the faces they lacked, and corners are shaded as if nothing were there. A cell that was opaque had no light: it takes the brighter light of the two cells before and behind it. The portal itself still gives light.
- **On both sides**: the exit's portal and frame are left out of the picture of the far side by the same rule, so no dark ring is seen through the mouth.
- **When**: all six faces of the far side's cube map have to be there. The own side's six are all drawn in the first frame of the mouth, because before that the old portal would be in them. Then the new meshes are asked for, and the mouth is drawn from the very frame in which they are in place (`W_SHOWN`, `_wh_shown`). When it ends, the ordinary meshes are asked for and the mouth is drawn until the frame in which they are back. `_stream_touch` says when: `R_VEIL` marks a chunk until a mesh begun after the mark is in place. Beyond the 49 chunks nearest to the player meshes come one by one, so it opens within 44 blocks.
- **Purple particles** at the portal live on, unseen (`_wh_hides`). Its sound stays.
- **When not**: no saved exit, the End, a world on a server, more than 64 blocks away. Of several portals only one is a mouth at a time, the others are ordinary.
- **Cost**: switched off, one load and one branch per meshed section and one call per portal particle.

**What the hidden blocks still do.** Without this one would run into an invisible wall. It holds for this player alone, and only while the mouth is drawn (`_player_pass_fn` in `src/player.s`, `Lpass` in `src/wormhole.s`):

- As soon as his eyes meet the ball he is in the throat, and no block is in his way, from whichever side, also from above. The rest is for the parts of a tall or wide frame that stick out of its ball.
- He walks through the sides and the top row. The lowest row carries whoever is above it, as scaffolding does. A frame in the air, or sunk, keeps that row solid.
- Hidden obsidian neither suffocates him nor covers his view, and the purple swirl on the screen is left out (`_wh_unseen`, `ov_hush`).
- If the mouth goes while he stands in the frame, the obsidian is there again at once: he can walk out, and in survival it hurts while his head is in it.
- Aiming at a hidden block draws no outline, but the block is hit: it can be mined, with cracks and sound, and blocks can be placed against it. Mining one breaks the portal as always, and the rest of the frame is seen again.
- In the cell of a side column the hand is dark: the light there is still that of obsidian.
- Mobs, items, arrows and other players meet the blocks as always.

Distant terrain (`MCASM_LOD`) is not touched: within 44 blocks the portal's chunks have real meshes. What it draws of a portal farther away stays as it was.

## Walking through

`src/whcross.s`. Between two frames he is in the other level, at the same place of the same way.

**Where he is.** From the moment his eyes meet the ball, from whichever side, he is in the throat and no longer among blocks. The throat is `dl^2 + rho^2 dn^2`, a cylinder over a sphere. His place is `l`, `a` at the end he came in by and `-a` at the other, and `n`, a direction. `F` turns his own axes, those he had when he came in, into the world's at his place; it is carried along without turning, as his body is.

- **A step** (`_whw_move`): the way `v` of a tick, as his keys, sprinting, flying and slowing down give it, is followed as an exact geodesic: `l` changes by `v.n`, `n` and `F` turn together by `|v - (v.n) n| / rho` about the axis across both. So one block of flight is one block of throat, at any length, and a long throat takes longer. His speed keeps its angle to `n`, and in his own axes his view does not turn at all. What he sees turning is the world outside.
- **The middle**, `l = 0`: the other level becomes his. `l` changes its sign and `n` and `F` go over with the matrix of the two frames. This is exact at `l = 0` whatever `n` is, so it needs no plane and no centre.
- **The end**: he is outside at `centre + rho n` with the rest of the tick's way, and his speed and view are turned by `F` once. What roll is left of it (a slanting way turns the horizon) fades within half a second.
- He can stop, turn round and leave by the end he came in by.

**It is sensitive, and that is the physics.** Whoever meets the ball beside its axis goes slantwise and winds round the throat, by `T tan(slant)` with `T` the length in radii. For the usual portal, by how far his eyes pass the centre:

| length | 0.1 blocks | 0.25 blocks | 0.5 blocks |
|---|---|---|---|
| 2 radii | 5 degrees | 13 | 26 |
| 8 | 20 | 51 | 104 |
| 32 | 82 | 205 | 418 |

So one who flies in a quarter of a block too high comes out near the top of the other mouth.

**Where it is not physical, on purpose.**

- On his feet there is no floor in a throat. He is kept upright and level: his height goes gently from that of the floor here to that of the floor over there (`Lstand`), his way is as long as he walks. A jump does nothing. So whoever walks in straight comes out straight.
- Gravity rests within. Who falls or glides in goes on as fast as he came (`C_FREE`) and can push himself a little with the keys.
- Nothing solid is within. At the end his body needs room (`Lfits`): if there is none he is led to the nearest place on the ball that has some, over the last part of his way (`Llead`). If the whole mouth is built up that end is a wall, and he can go back.
- For everybody else, mobs, sounds, saves, he stands on the ball at `centre + rho n` of the side he is on. Nothing can be mined, placed or hit from within, and there is no third person view.

**Before it.** The far level is there with its own meshes (`_dim_look`), made by the ordinary jobs as if he stood at the exit, but at rest: nothing ticks in it for the look. 5 chunks around the exit are enough for the mouth to open, then it grows to his own render distance. At radius 16 that is about 200 MB more near a portal and 400 to 600 MB more after going through (1.57 GB far from it, 1.77 near it, 1.95 to 2.15 afterwards).

**The frame.** Coming in, the exchange and going out all happen in the very frame in which they are due, not at the end of a tick (`Lgo`):

1. `_whx_tick`, after he has moved: does his way meet the ball (`_whw_enter`)? Within, `_whx_lift` has put him high up in the air before `_player_tick`, so that his ordinary tick meets nothing, and what it moves him by is the step.
2. `_whx_frame`, in that frame, or `_whx_begin` before the next tick: in the middle `_dim_swap` makes the other level his, without saving, loading or waiting, 0.035 ms on average. `_wh_exchange` turns the pair of mouths round with both cube maps, so the mouth is never opened anew.
3. `_whx_eye`, `_whx_look` and `_whx_roll` give the camera its place and its turn, also between two ticks. The hand keeps his own axes (`_whx_hand`).
4. Health, hunger, inventory, keys held and open screens stay, but a container of the other level is closed.
5. The light on his hands changes within 12 ticks. If the other level has not all its meshes yet he sees as far as they go, and the distance grows ring by ring (`_whx_view`).

There is no delay before the way back, and no limit how often.

**Early enough.** Loading over there begins 80 blocks before the portal and has the streamer's better turn (`_stream_ahead`), the mouth is shown from 44 blocks on. At radius 16 on a busy machine five approaches of five, sprinting and in sprinting flight (22 blocks a second), found it open, ready 44 to 63 blocks before the portal. Before, sprinting flight arrived too early and made the ordinary trip. Not tried with elytra and rockets, which are faster.

**Distant terrain** (`MCASM_LOD`) of the overworld is planned around the far mouth while he is in another dimension (`_lod_beside_fn`), so it is in the picture ahead, in the first frame after the exchange (`_lod_through`) and after that.

**The portal over there** goes on for 300 ticks after he came out of it, as after an ordinary trip (`_tkt_rect`), and the level he left not beyond its own 300. An open chest, lectern or sign is closed before the exchange, so what is on the cursor goes back into his inventory.

**Closed while within** he is saved beside the ball, on the side and in the direction he was, where there is room (`_whx_saved`), and stands there when the world is opened. He is not taken by the portal while the mouth is not there yet (`_port_cool`).

**Taken out of it.** A command that puts him elsewhere, a death, a broken portal or a mouth that closes ends the throat at once: he is where he was put, or beside the ball. Thrown into the ball by a command he is at its near end.

**Who does not go through.** In a boat, minecart or on an animal he goes past it: as in the game without the mod, no portal takes riders. On a server, and for mobs and things, the ordinary portal works as always. A portal whose other side was never visited makes the ordinary trip once. While the mouth is there the ordinary portal does not take him, however long he stands in it (`_wh_holds`).

**Saving.** 40 ticks after it, not while he is within, at most every 600 ticks for this, and at every autosave: both levels, their beings and the player are saved in the background as one set, as they are in one moment (`_sset_*`, `src/saveset.s`). What dies with the game before a set is complete leaves the one before it: nothing is there twice or gone.

- *The moment.* The changed chunks are written as ever, a few with each frame, and those that changed meanwhile again, until at most 8 are left (or 8 rounds, or 3000 frames). Then, between two ticks and in one frame, these are copied, the beings of all levels go into one batch, and the bytes of `level.dat`, the player and the world's small files are made. A worker writes them, in that order (`_set_later_begin`, `src/rt.s`); who asks for one of these files meanwhile waits until it is written. What the disk refuses stays in the list for the next save. Until all of that is in the set nothing newer is written (`_set_hold`).
- *The set.* With the mod on nothing goes straight to its place in the world's folder. It goes to `horizon_asm_set.new/` in there, under its path with `!` for `/`: a file that is changed in part as a clone of what was there (`clonefile`, takes no room), a deleted one as an empty file. Who reads looks there first (`_fs_open` and its like, `src/rt.s`). When all of it is on the disk (a barrier for each file) the folder is renamed to `horizon_asm_set`. That is the mark: from then on it counts. Its files then go to their places by renaming, `level.dat` last.
- *When the world is opened*, before anything of it is read and with the mod off too (`_set_open`): a set without the mark is thrown away, one with it is finished. Each step can be done again, so it does not matter if the game dies in the middle of that. The set has the hashes of the `level.dat` it was made for and of its own (`!was`), so it is finished as well when `level.dat` is in its place already; this file goes when nothing else is left. If a third `level.dat` is there, a version that knows no sets went on with the world: then that state is what one sees, and the set is put aside whole, as `horizon_asm_unplaced_save_<date>_<time>/` in the world's folder, with a line in the log. The newest two are kept. If it cannot be moved it stays where it is, none of it is placed, and until the next start the world is saved as with the mod off. A set whose `!was` is missing or damaged is not touched, and the world does not open.
- **Before an older version opens the world** after a crash, open it once with this one. An older version does not know a set that is finished but not in its place yet: it sees some files of before and some of after, and things can be lost or doubled in it.
- *When the disk is full* no mark is made, the old state stays, what was to be written stays in memory, and the next save tries it again. If a complete set cannot be finished the world does not open until there is room; the game says so and that nothing is lost, and the set stays.
- With the mod off the files are written as before, straight to their places. A path of more than 240 characters or with a `!` in it, and the generator's `horizon_asm_unfinished.bin`, are always written so.
- Test: `test/set_kill.py` with `test/t_set.s` (built by `test/setjobs.sh`), without graphics: things move between player, chests, floor and walls of both levels while it saves, and it is killed at every step of that. `test/set_same.py` compares what two builds save with the mod off, by content, with time and chance standing still (`test/fixed.s`).

**With rays** (`MCASM_RT=1`) both cube maps are drawn in the light of the frame: `docs/RAYTRACING.md`, A wormhole's mouth.

### Measured

On 2026-12-29, MacBook, while other programs used the machine too, 1920 x 1080, 16 chunks, flying through. Milliseconds a frame, tick included, in brackets the longest:

| length, looking | before the ball, median | within, median | within, 1 in 100 over |
|---|---|---|---|
| past the ball, for comparison | 0.8 | | 3.2 (4) |
| 8 radii, ahead | 2.2 | 1.5 | 2.8 (4) |
| 8 radii, sideways | 1.2 | 2.8 | 4.4 (5) |
| 32 radii, ahead | 2.6 | 1.6 | 3.0 (4) |
| 32 radii, sideways | 1.2 | 3.6 | 5.7 (9) |

That is with little else on the GPU. While other tests draw it is about twice as much, 1 frame in 100 over 9 to 14 ms, and then the part `time` of `test/e2e_whcross.py` fails: it wants 8 ms or twice what the way past the ball takes. The version without a way within had 10.3 there at the same hour. Now and then one frame at 32 radii took 0.05 to 0.5 seconds, once ten. In a probe of 24 runs all four of these fell into the six minutes in which another program made the GPU hang again and again, which costs every program its frames. The 15 runs before and after that had none over 40 ms, whichever way he looked first and whether it saved or not.

- **Is one block of flight one block of throat?** Measured in the game tick for tick, before the ball, coming in and within, at 2, 4.5, 8 and 32 radii, straight and at 5 and 12 degrees: off by at most 0.000004 blocks. Where there is no room at the exit he is led aside in the last 60 ticks, up to 0.02 blocks a tick. Outside again the game's flight brakes a way up or down more than a level one, so who comes out aslant slows down there.
- **Does the winding fit?** Six slanting ways of 25 to 125 degrees agree with `T tan(slant)`.
- **Is there a jump?** The picture just before and just after each of the three moments differs by less than 1.3 times what two frames in a row there do. At the exchange the shade of the held block changes, by about 15 of 255 within 12 ticks.
- **Thin rings while moving** (480 x 270, against 16 rays a pixel): 0.32 of 255 from outside at 8 and 32 radii, 0.30 at 0.01. Within 2.2 to 3.8, where a perfect picture has 1.1 to 3.5.

### Close to an end

A cube map from the mouth's centre does not know what the centre does not see, and a texel of rock half a block from the ball is large. So rock beside the exit had bites in its edges and smears beside them until he was out. The plan was to draw the far level once more with the frame's projection. That is not needed: since the levels change in the middle of the throat, the frame itself already looks from his eyes' place on the ball. Missing is only what lies beyond the edges of the screen, and that a cube map can give if it is drawn from the right place.

`d` radii before the end a ray at the small angle `t` to the axis leaves the ball `d t` beside `n` and goes on at `(1 + d) t`. So all of them seem to come from one place on the axis, `1 / (1 + d)` of the radius from the centre: far away from the centre, in the end from the ball's surface, where his eyes are. `Lwant` gives that place for both ends, from 5 radii before each on, fully from 3 on, and until he is a radius outside. `Lmove` draws a new cube map from there into a third pair of pictures, a face a frame, and when all six are done it takes the old one's place. Meanwhile the ordinary refresh rests. It aims at where he will be nine frames later (`WH_AHEAD`), and nothing is drawn as long as he moves less than 0.02 radii. The shader (`wh_seen`) follows the ray as before, but asks the map from its own place.

`MCASM_WORMHOLE_EXIT=0` draws from the centres again. Test: `test/t_whlens.mm`, option `--centre 1` for comparison, and the stand-ins of `test/wormhole.sh`. Mean difference from the exact picture, of 255, and pixels far off, maps from the centre and from there:

| throat, place | from the centre | from there |
|---|---|---|
| 0.01 radii, just in | 3.90, 3.6 % | 1.72, 1.0 % |
| 0.01, middle | 4.47, 4.1 % | 1.59, 0.5 % |
| 0.01, behind the middle | 2.75, 1.7 % | 1.89, 0.8 % |
| 2, half way in | 2.38, 1.5 % | 1.94, 0.8 % |
| 2, middle | 1.92, 1.5 % | 1.35, 0.7 % |
| 8, half way in, looking back | 3.90, 3.8 % | 3.69, 3.2 % |

Cost on 2026-12-30, 3456 x 2234, 16 chunks, flying through, milliseconds a frame with the tick, median and in brackets what 1 frame in 100 is over, maps from the centre and from there: in the last two radii and just outside with rays 5.5 (7.7) and 5.8 (7.7), in the whole throat 4.4 (7.3) and 4.7 (7.2). Without rays, with more else on the GPU, 3.9 (7.2) and 3.7 (5.8): the difference is less than that between two runs. The third pair of pictures takes about 15 MB, with rays about 23.
