# World border, others' cracks, notes and pistons on a server

Modules: `src/border.s`, `src/cracks.s`; the client's half of block events in `src/redstone.s`, `src/blocktick.s`, `src/blockplace.s`.

## Ported
| What | Horizon | Here |
|---|---|---|
| Extent, still or on its way, per dimension | `horizon-core/src/geometry/border.rs` | `_bd_tick`, `_bd_fields` |
| Packets 45 and 91 to 95 of a server | `game/network/remote/apply_packet.rs` | `_bd_on_packet` |
| What stands in the player's own way | `horizon-client-render/src/collisions.rs` | `_player_boxes_fn` chain |
| The wall: color still, growing, shrinking; fading with distance | `worldborder.rs`, `border_render.rs` | `_bd_frame`, `Lborder` in gfx.s, `border_vs/fs` |
| Red edge of the screen | `hud_overlays.rs border_warning` | `_ov_border` |
| Damage outside (own world) | `terrain_cmds.rs border_damage` | `_bd_tick(PL*)` |
| Nothing broken or built beyond it | `BlockPos` test of `isWithinBounds` | `_bd_in` in main.s and remote.s |
| `/worldborder get add set center damage warning` | `horizon-gameplay/src/commands/worldborder.rs` | `_bd_run`, command.s |
| `world_border.dat` in each dimension's folder | `interface/scoreboard/mod.rs load_border, save_border` | `_bd_save`, `Lensure` |
| Cracks others make (packet 6), within 32 blocks, gone after 400 ticks | `block_breaking.rs`, `frame_geometry.rs` | `src/cracks.s` |
| Note block and piston events of a server (packet 8) | `horizon-world/src/level/pistons.rs client_block_event, client_tick_block_entities` | `_blk_client_event`, `_blk_client_pistons` |

## Simpler or missing
- The wall's picture has one mip level, and it is as high as the larger of 2048 and 64 blocks per chunk drawn. Its vertices are made anew each frame.
- A new player's spawn is not moved inside the border. Damage in a wall and outside the border at once: which comes first is not checked.
- Guests of our own world are told a default border. `_bd_fields` and `_bd_version` hold what serve.s would have to send.
- Cracks: six faces around the block's outline, not the faces of its model. A block we mine ourselves shows only our own.
  Guests' cracks in our own world need a call of `_crk_set` by serve.s.
- Copper bulbs, sculk and other blocks have no client half: they are drawn as the server sends their states.

## Tested
- `python3 -B test/remote_border.py`, no server: fields, what is inside, what stands in the way, warning, color, corners, packets whole and cut. All passed.
- `test/e2e_border.py`, the game itself in a world of our own, 2026-12-29 04:54: 38 of 39 checks: every form of `/worldborder`, stopped at the wall, nothing broken or built beyond it, damage, a file for each dimension, all of it still there after a second start. The one that failed wanted 14.5 health or less after two hits of 3; it was 14.83, for food had healed 0.83. The check allows that now: 39 of 39 at 05:29.
- `test/e2e_remote.py border`, on a server: 7 of 7.
- Looked at: blue wall, still; greenish, growing; red, shrinking; the red edge within the warning distance; cracks another player makes, with the player beside them.
- The block engine's own tests (redstone, blocktick, blockplace, fluidtick) and gamecmd's: 0 failures with and without the change.
- Pistons and slime: offline only. The first live check stood on stone, which slime takes along, so that nothing could move; the test is corrected.
