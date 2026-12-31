# gamemode.s, glide.s, and climbing, swimming and poses in player.s

Rules from Horizon: `game/interface/{game_mode,spectator,gamemode_switcher,debug_keys}.rs`, `spectator_menu.rs`, `game_mode_switcher.rs`, `game/items/hand.rs`, `play_input.rs` (all in `crates/horizon-client/src`). Signatures are in the comments above each `FN`.

## What a mode may do
| | survival 0 | creative 1 | adventure 2 | spectator 3 |
|---|---|---|---|---|
| damage, hunger, burning, falls | yes | no | yes | no |
| flying | no | may | no | always, through blocks |
| breaking, placing | yes | at once, items stay | `can_break`, `can_place_on` of the item | no |
| using blocks (doors, levers, chests) | yes | yes | yes | only looks into menus |
| attacking, picking up, pushing | yes | yes | yes | no |
| seen by mobs | yes | not as a target | yes | no |
| hand, hearts, hotbar | yes | hand and hotbar | yes | no: the spectator's menu |
| block outline | yes | yes | only what the item may break or be placed on, and blocks that open | only blocks with a menu |

A check for creative elsewhere means one of three things: invulnerable or may fly (1, 3), items are not used up (1), may build (0, 1). Ask for the right one.

## Changing the mode
`_sv_set_mode(w0)` -> 1 when it changed. The only way to change it: commands, F3+N, F3+F4, the hardcore respawn and packets. It sets PL_MODE, the flags of the player, of entity.s and the previous mode (`_gm_prev`, saved as `previousPlayerGameType`, left out when there was none). `_gm_load(mode, prev or -1)` sets both without a change, for a save or a login packet.

F3+N: spectator and back to the previous mode (creative if none). F3+F4: the switcher; F4 again moves on, letting go of F3 takes it, Escape leaves. Both need cheats (or `_gm_perm_fn`).

## Spectator
- The wheel changes the flying speed (0 to 0.2 in steps of 0.005) while the menu is closed. The middle button or a number key opens the menu; the wheel and numbers move in it, the middle button takes the entry.
- A click on an entity looks through its eyes until sneak, its death or a teleport. `_gm_cam` is the EN* or 0; `_gm_set_camera(EN* or 0)`.
- In a world of one's own Horizon has the camera for LAN guests only. Here it works there too, as in vanilla.

## On a server (remote.s)
1. Login and respawn packets: `_gm_load(mode, previous)`. Game event 3: `_sv_set_mode(mode)`.
2. `_gm_item_fn` (fn(SK*) -> SK*, 0: the item itself) gives the held item with `can_break` and `can_place_on` as NBT; the outline and `_gm_may_break` use it. It stays 0: a server's items carry both themselves since itemwire.s, so the slot is read directly.
3. After joining set `_gm_remote_fn` (0 ask for mode x1, 1 teleport to the player with the uuid at x1, 2 clicked EN* x1) and `_gm_perm_fn` (1 when allowed). Set both to 0 when leaving.
4. SetCamera packet: `_gm_set_camera`. Send no movement while `_gm_cam` is not 0.

## Seats: a guest in an opened world (serve.s)
- `_gm_seat` lists what belongs to one player: the mode before, the watched entity (`_gm_cam`, `cam_on`, `cam_at`) and `_player_fly_speed`. The switcher and the spectator's menu belong to the screen.
- `_gm_chat_fn(cstr, w1 1)` and `_gm_action_fn(cstr)` replace `_ui_chat` and `_ui_action` while a guest's seat is in; 0 otherwise. While `_gm_chat_fn` is set, a change of mode leaves the host's switcher and menu open.
- `_sv_set_mode` may run in a guest's seat. With the guest's inventory open it can call `_sv_open_inventory`, and that `_sv_menu_fn`.
- `_player_sense(PL*, const double from[3])` (player.s): a tick for a player whose client moves it. The caller first sets `PL_POS`, `PF_GROUND`, `PF_SPRINT`, `PF_GLIDE`, `PF_FLY` and the sneak key. It finds fluids, swimming, fall distance, damage of a landing (off `PL_HEALTH`), climbing (`PF_CLIMB`), powder snow, pose and eye height, and changes neither place nor speed. `_player_tick` runs the same code (`Lbase`, `Lafter`, `Lsettle`).
- It takes a tick as one way. Horizon goes through every move a client sent in the tick (guest_body.rs), so a jump and a landing within one tick are not told apart. Portals and tags that end a fall (`fallDamageResettingHack`) and the wear of a guest's elytra are not in it.

## Flight begun on the ground (player.s)
Whoever starts to fly with the jump key while standing jumps off the ground (player_init.rs `creative_flight_toggle`), or the ground would end the flight in the same tick. Flight a server or a command gives does not jump. Values in `test/t_player.s` are worked out by hand.

## Climbing (player.s)
From `living_air.rs`, `entity_move.rs`, `edge_backoff.rs`, `move_gate.rs`. Blocks come from the tag `#minecraft:climbable`, by name.
- On a climbable block: sideways and falling speed at most 0.15, 0.2 up when pushing against something or jumping, sneaking holds still (not on scaffolding), the fall starts over. An open trapdoor over a ladder with the same facing counts.
- Scaffolding: a floor from above unless sneaking. Powder snow: a floor and climbable with leather boots; else, as cobweb and sweet berry bush, it slows the next move and ends the fall.
- `_player_on_climbable(PL*)` -> w0. PF_CLIMB (bit 21 of PL_FLAGS) says the same for the last tick: vitals.s ends its fall by it, combat.s gives no critical hit.

## An item in use (player.s)
`_player_use_fn`, set by `_sv_enter` for both kinds of world, is asked once a tick. While VT_USETICKS is not 0 the input is multiplied by the item's `use_effects` speed (0.2 when it has none of its own) before the sneaking factor, and no sprint starts; one that runs goes on. The spears' own values (1.0, may sprint) are not in the pack: nothing can use a spear yet.

## Swimming, crawling and poses (player.s)
From `pose.rs`, `sprint.rs`, `motion.rs`, `environment.rs`.
- `PL_POSE`: 0 standing, 1 gliding, 3 swimming or crawling, 4 Riptide spin, 5 crouching. All but 0 and 5 set PF_LOW (bit 25): the box is 0.6 high, the eyes 0.4. PF_SWIM (26) is `isSwimming`. A pose that does not fit gives way to crouching, then to swimming: that is crawling.
- **Do not read the height from PF_SNEAK or 1.8.** `_player_height(PL*)` -> s0 body, s1 eyes at rest. PF_SNEAK is off while crawling, also with the key held.
- `_player_use_fn` answers bit 2 when no sprint is possible (6 food or less, blindness).
- A double tap on jump does not start flying while swimming.

## Gliding (player.s, glide.s)
- `_glide_enter(LVL*, PL*)` sets `_player_glide_fn`; without it nobody glides. PF_GLIDE (bit 27) is shared flag 7. Jump in the air starts it; ground, water, a ladder, a vehicle, Levitation or a broken elytra end it.
- glide.s has the elytra's wear, the damage of flying into a wall and the pull of a rocket (`_proj_pull_fn`). On a server it leaves wear, damage and the end to the server.
- Only an elytra in the chest slot glides, not an item made a glider by its components.

## Riptide (player.s)
`_player_spin` points at the ticks left (itemuse.s). The pose is 4 while ticks are left and no wall was hit. itemuse.s counts after the pose is chosen, so it asks for the pose again (`_player_repose`) when the spin hits a living thing.

## Effects, currents and blocks that slow (player.s, glide.s)
- `_player_fx` (MV_*, layout in player.s) is what effects, boots and the cold do to movement. `_player_fx_fn(PL*)` fills it at the start of each tick; in the game that is glide.s `_move_fx`, set by `_glide_enter`. Speed and Slowness come through the attribute (`_vit_attr` 0), Depth Strider's numbers from its file in the pack.
- `_player_flow_fn(x, y, z, double out[3])` gives a fluid block's direction: entity.s `_ent_flow`. A player gets the average of all the cells it touches, times 0.014 in water, 0.00233 in lava, 0.007 in lava where water evaporates. Nobody who flies is pushed.
- Bubble columns push in `Linside`, once per cell and tick, harder at the top. Soul sand and honey slow the walk (`Lfactor`), honey also the jump; `movement_efficiency` takes that away.
- `_player_repose(PL*)`: chooses the pose again. For code that ends a pose after `_player_tick` in the same tick; itemuse.s calls it when a Riptide spin hits something.

## Slime, beds, honey (player.s)
From `movement_restitution.rs`, `entities.rs` (`slime_step_on_scale`), `motion.rs` (`honey_block_inside`).
- How far a block throws back and what it leaves of a fall is the pack's row `mcasm/bounce` (tools/pack): with a pack without that row nothing throws back. `_blk_bounce(w0 state)` reads it. entity.s and itement.s have the same for mobs and items (`_ent_bounce`), vitals.s the harm.
- PL_GLIDEBITS (byte 141 of PL) says what the last tick did: 4 slid down honey, 8 bounced off a shelf mushroom, 16 over a `#soul_speed_blocks` block, 32 landed. `_player_tick` clears them when it begins.

## Soul Speed, Swift Sneak (glide.s)
From `enchant_effects.rs` (`tick_soul_speed`, `soul_speed_tick`), the numbers from the enchantments' files in the pack.
- `_player_end_fn(PL*)` runs at the end of `_player_tick`: `_soul_tick` turns Soul Speed on or off, wears the boots, shows the souls and lets the slide down honey be heard. `_move_fx` puts what is in force into MV_ADD and `movement_efficiency` for the next tick.
- On a server only the slide's sound is ours; the rest comes with its packets.

## Through the eyes of a creeper, a spider, an enderman (postfx.s, gfx.s, `look_fs` in world.metal)
From `spectator_shaders.rs`, `post_chain.rs`, `post_chain.wgsl`, `remote_camera.rs` (`check_entity_post_effect`), `perspective.rs`.
- `_gm_set_camera` tells `_pfx_watch` the type of who is watched, `Lcam_off` tells it -1. Creeper: chain `creeper`; spider and cave spider: `spider`; enderman: `invert`. In a guest's turn nothing happens: the host's screen is not theirs.
- The effect is looked up, and switched on, when the camera moves to somebody and when F5 comes back to first person. Seen from outside there is none. F4 (`key.toggleSpectatorShaderEffects`) switches it off and on until the next look-up. With F3 held F4 belongs to the switcher alone, also where commands are not allowed: `_gm_keys` takes the press out of the snapshot (`Ltake`), as it does with F3+N.
- The chain is read from `assets/minecraft/post_effect/<name>.json` each time it is looked up, a resource pack's first. No number of it is in the source. `_pfx_load` makes a list of passes (PX in `postfx.inc`), `_pfx_frame` puts it into `_gfx_look` before each frame.
- gfx.s draws the world into a picture of its own, runs the passes and goes on with the HUD, which stays as it is. Vignette, pumpkin and the like lie over them too, as in Horizon (`gfx.rs`: post effects, then `frame.screen`), and so does a menu's blur. The pictures between the passes have eight bits without sRGB, as Horizon's ordinary frame; its HDR frame has not been looked at. Without effects a frame goes the old way and the pictures are given back.
- Not done: the other chains Horizon runs over the world before this one (`requested_post_effects`): a pack's `end_of_frame` and the effects a server asks for.
- Not done: a pack's own shaders, its targets with a size, textures and depth as inputs, uniforms other than float and vec2 to vec4. Such a chain is not drawn at all. A `box_blur` radius below 0.5 should take the menu's blur radius and takes none; the three chains have no such pass. A pack that is switched on while somebody is watched counts from the next look-up.
- `bits` reads the pixel in the corner of each square. Horizon reads at the exact edge between two, where the graphics card decides.
- `spider`'s first pass reads exactly between two rows of the world's picture. The upper one is meant (Horizon's pictures have their lowest row first), rounding on the graphics card takes the other in about 2 of 100 pixels.

## Tests
- `test/t_player_bounce.s`: 42246 ticks in 270 cases with Horizon's code, equal to the bit; 18 deliberate mistakes were all found. It needs a pack with `mcasm/bounce`, as does `test/t_ent_bounce.s` (172 landings of mobs and items).
- `test/t_soul.s`: 4000 ticks through Horizon's own `tick_soul_speed` (`test/soul_oracle.rs`), both randoms included, and Swift Sneak 0 to 5.
- In the game: `test/e2e_bounce.py`, `test/e2e_soul.py`.
- `test/t_postfx.s`: 16 chains (the three of the player's jar, a made-up one, twelve broken ones; `test/postfx_files.py` makes them and packs the expected lists by other code) and when they are on. 47 deliberate mistakes were all found. `test/e2e_look.py` (320x240): the game's frame against Horizon's formulas worked out in Python from the same frame without the effect: `creeper` and `invert` equal in every pixel, `spider` within 1 when either row counts at such an edge. It also checks F4, F5, the HUD, a menu's blur, a cow, sneaking and another mode. It runs with the option `vignette` off: the vignette stays with the HUD hidden and would lie over the picture without the effect, too. Nothing was compared with a picture made by Horizon itself.
- `test/t_player_fx.s`: 17454 ticks in 99 cases, 60 of them random ground, pools, keys and effects, recorded with Horizon's code and equal to the bit. It links the real entity.s (`test/stub_flow.s` for what is never called).
- `test/t_gamemode.s`: rules, menu, switcher, camera and save, against values read from the source.
- `test/t_player_climb.s`: 2075 ticks in 25 cases (the last three walk with an item in use), recorded with Horizon's own movement code (`test/climb_oracle.rs`), equal to the bit in position, speed and ground; the fall distance within 1e-5. Nine deliberate mistakes in the climbing code were all found by it.
- `test/t_player_swim.s`: 1515 ticks in 15 cases, `test/t_player_glide.s`: 2069 ticks in 16 cases (four of them Riptide), both recorded with Horizon's code (`test/climb_oracle.rs`) and equal to the bit. In the Riptide cases the test and the recorder count the spin themselves; hitting something is not in them.
- `test/t_player.s`: two checks changed, because one may sprint under water now. All of them need `test/stub_piston.s`, gliding also `test/stub_glide.s`.

- `test/sense.inc`, in the four recorded tests: a second player follows the first through `_player_sense` alone, 23,113 ticks. Fluids, falls, damage, eyes and pose are equal, except where guest_body.rs differs on purpose (named in the file); in 64 ticks the pose changes a tick or two apart. This compares with our own player, not with a recording of Horizon's guest.

## Not there
- The particles on top of a bubble column. Boots of a guest in an opened world: neither Soul Speed nor its wear.
- A rocket does not drop leads. What an attached rocket's blast does to the player is not checked.
- The predicate `nbt` in `can_break` and `can_place_on` never holds. The teams page of the menu is empty.
- The other F3 keys do nothing. F3+N and F3+F4 wait until a screen is closed.
- A spectator does not open chest minecarts and chest boats.
- `/attribute` in one's own world does not reach the movement (`_player_attr`): only a server's attributes, Soul Speed, Swift Sneak and Depth Strider do.
