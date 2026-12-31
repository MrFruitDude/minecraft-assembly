# view.s: third person

F5 goes from the player's eyes to behind, to the front and back. Ported from Horizon: `horizon-client-render/src/camera.rs`, `horizon-client/src/game/interface/perspective.rs`, `mobs/world.rs` (visual_shape), `mobs/riders.rs` (solve_body_rot), `horizon-core/src/geometry/shape.rs` (clip_boxes), `game.rs` (lie_in_bed).

| Export | |
|---|---|
| `_view_mode` | u32: 0 eyes, 1 from behind, 2 from the front |
| `_view_pl` | PL: a copy of the player that looks as the camera does. For everything that turns towards the camera |
| `_view_init()` | once, after the pack is open |
| `_view_cycle()`, `_view_set(w0)` | F5. Both keep `UF_THIRD` in `_ui` |
| `_view_camera(FP*, const PL*, s0 partial, s1 field of view, s2 width / height)` -> s0, w0 | moves `FP_CAMX..Z` from the eyes to the camera; the field of view to draw with; `PL_FLAGS` with the camera's own `PF_EYEWATER` |
| `_view_tick(const PL*)` | once a tick after the player and the hands |
| `_view_body(s0 partial)` -> EN* or 0 | the own body, when it is seen. In no level: nothing finds, hits or saves it |

`build/patches/view.applied` has the lines for `main.s` and `client.s`; `Makefile` needs the module `view`. The crosshair's ray, the reach and what is dug stay with the eyes (`G_EYE`). The listener of the sounds moves with the camera.

## Ported

- Distance 4 blocks, the mount's own when that is more (ghast 8, dragon and giant 16); eight rays from the corners of a cube as large as the near plane, against each block's visual shape: glass, bars, panes and powder snow do not stop the camera, soul sand and mud count as full.
- The field of view and the fog follow the water the camera is in, not the eyes.
- The body: turning after the head and while walking, the steps, swimming, crouching, gliding with elytra, swinging either arm, items in use, armour, cape, skin parts from the options, left-handedness, riding (boats and living mounts), sleeping in all four directions, freezing, burning, hurt colour, invisible, glowing, a Riptide spin with its two boxes. Light from where the eyes are.
- Asleep the body is seen through the own eyes too, and lying down levels the look.
- No hands and no flames before the eyes in third person. The dead and those who watch another entity have no body.

## Tested

`sh build/t_entmodel/view.sh` (`test/t_view.s` against `test/view_ref.py`, a second implementation by the same author from the same source): 400 cameras among 1482 boxes, 112 of them pulled in, 21 in other water than the eyes, worst 3.1e-5 blocks; 600 ticks of the body, worst 1.6e-6; the order of F5, who is seen when, the four beds, a rider's turn, the bits of a Riptide spin and of a jab with a spear, arrows and stingers falling out after the ticks of Horizon's tests (`stuck.rs`). 0 failures.

In the real game, offscreen, with F5 as a pressed key, checked by eye: behind, front, sneaking, walking, shield raised, bow drawn, against glass and stone, elytra folded and gliding from both sides, boat from both sides, burning, under water, glowing, invisible, in bed from outside and through the eyes. Not seen in the game: a living mount, on a server.

## Missing or simplified

- Quick Charge in the pose of a crossbow being drawn (always 25 ticks), 1.8 sword blocking.
- Shoulder parrots are drawn from `_view_shoulders`, which a server's data set (`remote.s`); in a world of our own from `_land_shoulder_en` of `animal_land_parrot.s`, asked twice a frame while the own body is seen.
- The attributes `scale` and `camera_distance` of the player.
- On a server: flags and pose that only the server knows of the own player (glowing or invisible without an effect).
- Horses and chickens set their rider's body straight every tick; here it turns like on any mount.
- The spyglass: its picture, narrow field of view and slow look belong to first person only. `overlay.s` and `spyglass.patch` do not ask `_view_mode` yet.
