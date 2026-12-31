# Fixtures of the second stage

`tools/oracle2` links Horizon's own crates and writes `build/fixtures2/`. Everything is little-endian, without a header, in fixed-size records:
record count = file size / record size. Floats are raw bits, unused bytes 0. Every file was dumped twice and published only when both dumps agreed.
Ids are vanilla registry ids of 26.4.1; a recipe index is its position in `SEC_RECIPES` of the pack.
`build/fixtures2/` is not in the repo (it is derived from the player's own data). Rebuild it with `tools/oracle2/run.sh` (see the end).

`Stack8` = `u16 item, u16 count, u16 damage, u16 flags` (1: has other components). Empty = 8 zero bytes.

<!-- table -->
| File | Bytes | Record | Count |
|---|---|---|---|
| ai_atan2.bin | 400000 | 20 | 20000 |
| ai_steps.bin | 2049024 | 128 | 16008 |
| al_final.bin | 229376 | 64 | 3584 |
| al_trace.bin | 6078208 | 128 | 47486 |
| aw_final.bin | 159744 | 48 | 3328 |
| aw_trace.bin | 1361920 | 128 | 10640 |
| be_furnace.bin | 1731840 | 64 | 27060 |
| dm_biome_names.bin | 640 | 64 | 10 |
| dm_biomes.bin | 530784 | 3104 | 171 |
| dm_chunks.bin | 542896 | see below |  |
| dm_ground.bin | 22418784 | 131104 | 171 |
| dm_states.bin | 8448 | 128 | 66 |
| efx_infested.bin | 216000 | 72 | 3000 |
| efx_smash.bin | 3456 | 48 | 72 |
| efx_values.bin | 736 | 16 | 46 |
| em_hand.bin | 27648 | 128 | 216 |
| em_pose.bin | 2708736 | see below |  |
| ent_items.bin | 86400 | 80 | 1080 |
| ent_living.bin | 163200 | 136 | 1200 |
| ent_orbs.bin | 43200 | 72 | 600 |
| ent_tnt.bin | 11520 | 72 | 160 |
| expl_blocks.bin | 576864 | 24 | 24036 |
| expl_seen.bin | 73728 | 72 | 1024 |
| f2_cases.bin | 7183632 | see below |  |
| f2_math.bin | 294912 | 24 | 12288 |
| f2_names.bin | 4352 | 64 | 68 |
| f2_states.bin | 42880 | 128 | 335 |
| fc_case.bin | 13173024 | see below |  |
| fc_chunks.bin | 6251076 | see below |  |
| fc_maps.bin | 675840 | 40 | 16896 |
| fc_math.bin | 396288 | 24 | 16512 |
| fc_names.bin | 10816 | 64 | 169 |
| fc_order.bin | 19120 | 80 | 239 |
| fc_solo.bin | 6343796 | see below |  |
| fc_states.bin | 65664 | 128 | 513 |
| host_final.bin | 1198080 | 120 | 9984 |
| host_final2.bin | 138240 | 120 | 1152 |
| host_nether.bin | 614400 | 128 | 4800 |
| host_trace.bin | 527360 | 128 | 4120 |
| loot_blocks.bin | 2183552 | 128 | 17059 |
| loot_entities.bin | 687616 | 136 | 5056 |
| loot_fill.bin | 189312 | 408 | 464 |
| loot_xp.bin | 576 | 24 | 24 |
| mdl_item.bin | 599104 | 176 | 3404 |
| mdl_particle.bin | 3027200 | 80 | 37840 |
| mdl_quads.bin | 2263680 | 192 | 11790 |
| mdl_select.bin | 1311104 | 32 | 40972 |
| menu_all.bin | 1817264 | 848 | 2143 |
| menu_clicks.bin | 5429760 | 12928 | 420 |
| mine_speed.bin | 377568 | 24 | 15732 |
| path_cases.bin | 2273280 | 1184 | 1920 |
| path_states.bin | 302720 | 8 | 37840 |
| path_terrain.bin | 786432 | 16384 | 48 |
| play_chunks.bin | 1931416 | see below |  |
| play_codec.bin | 163840 | 80 | 2048 |
| play_frames.bin | 196608 | 4096 | 48 |
| play_interp.bin | 40960 | 128 | 320 |
| play_packets.bin | 614400 | 1024 | 600 |
| play_packets2.bin | 3047424 | 8192 | 372 |
| play_uuid.bin | 672 | 96 | 7 |
| proj_arrow.bin | 64000 | 80 | 800 |
| proj_math.bin | 104472 | 24 | 4353 |
| proj_shoot.bin | 12288 | 48 | 256 |
| proj_thrown.bin | 88000 | 80 | 1100 |
| rc_grid.bin | 2000000 | 200 | 10000 |
| rc_place.bin | 1228800 | 1024 | 1200 |
| recipe_cook.bin | 215680 | 32 | 6740 |
| recipe_fuel.bin | 53920 | 32 | 1685 |
| recipe_smith.bin | 9600 | 40 | 240 |
| recipe_stonecut.bin | 9168 | 24 | 382 |
| spawn_difficulty.bin | 19200 | 32 | 600 |
| spawn_order.bin | 900620 | 4 | 225155 |
| spawn_rules.bin | 1181648 | 152 | 7774 |
| veh_boat.bin | 205200 | 76 | 2700 |
| veh_cart.bin | 468352 | 1 | 468352 |
| veh_horse.bin | 80000 | 100 | 800 |
| veh_mounts.bin | 216120 | 120 | 1801 |
| vil_trade.bin | 1433600 | 112 | 12800 |
| vit_armor.bin | 207360 | 32 | 6480 |
| vit_effects.bin | 201600 | 48 | 4200 |
| vit_fall.bin | 240000 | 40 | 6000 |
| vit_food.bin | 512000 | 32 | 16000 |
| vit_hurt.bin | 57600 | 48 | 1200 |
| vit_launch.bin | 288000 | 80 | 3600 |
| wg_biome_names.bin | 4032 | 64 | 63 |
| wg_biomes.bin | 459392 | 3104 | 148 |
| wg_blocks.bin | 6292480 | 196640 | 32 |
| wg_climate.bin | 163840 | 80 | 2048 |
| wg_final.bin | 1572992 | 393248 | 4 |
| wg_heights.bin | 307840 | 2080 | 148 |
| wg_mask.bin | 480480 | 12320 | 39 |
| wg_named.bin | 245520 | 2232 | 110 |
| wg_noise.bin | 147840 | 560 | 264 |
| wg_post.bin | 787968 | 16416 | 48 |
| wg_scalar.bin | 245760 | 32 | 7680 |
| wg_states.bin | 4480 | 128 | 35 |
| wg_surface.bin | 40960 | 40 | 1024 |
| wg_volume.bin | 1069120 | 16448 | 65 |
| wg_zoom.bin | 98304 | 48 | 2048 |
<!-- end -->

## Play packets (`oracle2`, `src/quick/packets.rs`)

**play_packets.bin**, 1024 bytes. Every listed packet with 4 random contents, encoded by `horizon_protocol::packets::*::encode` and decoded back.
`char name[32]` (Horizon's variant name); `u8 state` (0 handshake, 1 status, 2 login, 3 configuration, 4 play); `u8 dir` (0 to the client, 1 to the server);
`i16 id; u16 body_len; u8 nints; u8 nfloats; i64 ints[24]; f64 floats[12]; char text[160]; u8 body[536]`.
`body` starts with the VarInt id. The packet's fields follow in the order of Horizon's struct (`reference/horizon/crates/horizon-protocol/src/packets/`), split by type:
- integers and booleans into `ints`, f32 and f64 into `floats`, strings and text components (plain NBT strings) into `text`, each ended by a 0 byte
- UUID: high half, low half. Option: 0, or 1 and the value. List: its length, then the elements. Array and tuple: the elements
- item stack: item, count, damage component or -1. Hashed stack: item, count, number of added components, each (type, hash)
- position path: 0 and the end, or 1, the steps (position, ticks) and `start_immediately`
- the three entity moves: id, on_ground, then the delta (0, dx, dy, dz; or the step count, each step dx, dy, dz, ticks, then `start_immediately`), then yaw, pitch

Not covered here: chunks, entity data, particles, recipe book, commands and advancements (the two files below); login encryption (nowhere).

**play_codec.bin**, 80 bytes: `u32 kind; u32 len; u8 wire[24]; i64 ints[3]; f64 floats[3]`, 256 of each kind.
0 VarInt, 1 VarLong (`Writer`), 2 `pack_block_pos` (big endian), 3 `LpVec3::quantize` (floats = the decoded vector), 4 the same wire with the vector that was written,
5 `pack_degrees` (ints[0] = byte, floats = degrees in, `unpack_degrees` out), 6 and 7 `VecDelta::apply` (ints = the delta; floats = base in 6, result in 7).

**play_uuid.bin**, 96 bytes: `char name[40]; u8 uuid[16]` (big endian)`; char text[40]`. `crypto::offline_uuid`, `uuid_string`.

**play_frames.bin**, 4096 bytes: `i32 threshold` (-1 none)`; u32 body_len; u32 frame_len; u32 0; u8 body[2032]; u8 frame[2048]`. `horizon_protocol::frame`.
Compressed bytes may differ between deflate implementations: inflate them, do not compare them.

**play_packets2.bin**, 8192 bytes, `src/quick/packets2.rs`: the packets of `docs/oracle/play.md` that the first file leaves out. Each record was encoded, decoded and encoded again; bytes and struct had to be equal.
`char name[32]; u8 state` (4)`; u8 dir` (0)`; i16 id; u16 body_len; u16 nints; u16 nfloats; u16 ntext; u32 0; i64 ints[256]; f64 floats[64]; char text[1024]; u8 body[4560]`.
Fields as above, in the struct's declared order, with these additions:
- identifiers are text. Raw bytes and any NBT that is not a plain string: only their number of bytes on the wire (NBT with its type byte)
- option: 0, or 1 and the value, also where the wire has no flag of its own (objective display, team parameters, stop sound)
- map patch: width, height, start x, start y, number of colours. Waypoint id: 1 uuid, 0 name. Server link kind: 1 known id, 0 own text
- packed signature: index, or -1 and 256. Sound: id, or -1, name, optional range. Filter mask: kind, and for kind 2 the count and the longs
- PlayerInfoUpdate: actions, count, then per entry the uuid and only the fields of the set actions, in bit order
- particle: type id, then its options, without a flag. Item stack as above
- entity data: entity id, count, then index, serializer, value. Fixed groups of numbers have no count; resolvable profile = name, uuid, properties, body, cape, elytra, slim options; painting = the raw holder (id + 1); optional unsigned int = the raw wire value
- item components: count, each (type, value). Recipe group = the raw wire value
- Commands: node count, each node (kind, executable, restricted, children, redirect option, name; for an argument the parser id, its properties, then suggestions 0, or 1 and the type's wire id, 4 = a literal followed by its list), then the root
Not covered: packets 16 (COMMAND_SUGGESTIONS) and 140 (CUSTOM_REPORT_DETAILS); Horizon's play `Clientbound` does not have them.

**play_chunks.bin**, variable: `u32 body_len; u32 sections` (4)`; i32 cx, cz; u32 sky_mask, block_mask; u32 nblock_entities; u32 0; u16 states[sections * 4096]; u16 biomes[sections * 4096]; u8 sky[6 * 2048]; u8 block[6 * 2048]; u8 body[body_len]`, padded to 8. `src/quick/chunks.rs`, 16 records.
Biomes are one per block, as `CWC_BIOME` gives them (not 64 per section as in the request). 64 biomes need 6 bits, so biomes stored directly never occur. Records 2 and 10 have three block entities, 5 and 13 no light.
The two counters of a section (not air, fluids) are only in the body. Heightmaps 1 and 4: cell i = `(i * 7 + type) % 65`, 7 bits, 9 per long.

**play_interp.bin**, 128 bytes, `src/client/interp.rs`, 2 runs of 4 kinds of 40 ticks: `u32 kind` (0 zombie, 1 player, 2 boat, 3 arrow)`; u32 tick; u32 body_len; i32 packet id` or -1`; f64 pos[3]; f32 yaw, pitch, head_yaw, body_yaw; f32 walk_pos, walk_speed; u8 body[64]`.
The packet is handled first, then the tick; the values are those after the tick. Every sequence starts with entity 77 at (10.5, 64, -3.25), yaw 157.5, pitch 11.25, head and body 146.25. Run 0 stays near; run 1 has jumps of more than 64 blocks, a stepped move that starts at once, and turns alone.
Boat and arrow have head, body and walk 0. The boat eases over 3 ticks and keeps its pitch; the arrow is placed at once, its own flight is left out.
Horizon's own code: `SteppedInterpolation`, `Mob::body_rotation_tick`, `Mob::update_walk_animation`, the packet codecs. Repeated here because it is private: `stepped_move`, `place_interpolated`, `remote_player_head_turn`, the head turn.

## Food, armour, damage, effects, throws (`src/quick/vitals.rs`, `src/client/vitals.rs`)

Layouts and scenarios as in `docs/oracle/vitals.md`. What that file leaves open:

- **vit_food.bin** (32), `horizon_world::food::FoodData::tick`: health is a plain `f32`, healed up to 20 and hurt down to 0. Ticks count from 1.
- **vit_armor.bin** (32), `damage_reduction::{after_armor, after_magic}`: the lists of the request nested in its order, the first one outermost.
- **vit_hurt.bin** (48), Horizon's player body (`PlayerMotion::hurt_caused_by`, the whole player hit). Ticks count from 1: the clock goes down, then `tick % step == 0` hits.
  Hit n takes source n and amount n of the lists, from 0. Taken (1) and refused (2) are the function's own answer; a hit the shield stops whole counts as refused.
  Written by hand, not read from Horizon's data: armour points and toughness of a full set (iron 15/0, diamond 20/8, netherite 20/12, leather 7/0), protection points (Protection IV four times 16,
  Blast Protection IV 8 against `explosion` only), the shield's numbers (90 degrees, everything blocked, wear from 3 damage on) and the wear of a piece, `max(1, damage / 4)`.
  The absorption of scenario 4 needs `max_absorption` 8, which is set. When health reaches 0 it is back at 20 in the same record.
- **vit_effects.bin** (48), `effects::PlayerEffects` and the player body. Ticks count from 0; what is given at tick t is added before that tick's effects run.
  The steps around the effect list (heal, hurt, attribute modifiers, absorption) are copied from Horizon's `Game`, which is in another crate. The food tick does not run: exhaustion only adds up.
  Duration is 0 once the effect is gone.
- **vit_launch.bin** (80), `Projectile::shoot_from_rotation`. Loops: kind, seed, yaw, pitch, in the air then on the ground. The two crossbow kinds use `shoot` along the view vector and,
  as in Horizon, do not add the shooter's movement. The rocket's random state holds only the draws of the shot, not those of its lifetime.
- **vit_attack.bin** is missing: the melee code is private to Horizon's full game crate.

**vit_fall.bin**, 40 bytes: `f64 distance, safe_distance, multiplier_attribute; f32 block_multiplier; u32 immune; i32 damage; u32 hurt`. `horizon_world::living_fall`.

## Recipes, crafting, furnaces, fuel (`oracle2-client`, `src/client/recipes.rs`)

**rc_grid.bin**, 200 bytes. 9000 grids (recipes chosen at random, some with a cell changed so that nothing or another recipe matches) and 1000 pairs for the repair recipe.
`i32 recipe` (-1 none)`; u32 result item; i32 result count, damage; u32 cell item[9]; i32 cell count[9]; i32 cell damage[9]; u32 remainder item[9]; i32 remainder count[9]; u32 0`.
Horizon's `crafting::Recipes` match, assemble and remaining items. Results with other components (books, fireworks, dyes) show only item, count and damage.

**rc_place.bin**, 1024 bytes: the recipe book's click, `Menu`'s place code.
`u32 recipe, grid size (2, 3), use_max, creative, ghost, selected slot, 0, 0`; before `{u16 inventory item[36]; u8 inventory count[36]; u16 grid item[9]; u8 grid count[9]}`; after, the same; pad.

**be_furnace.bin**, 64 bytes. 60 runs of 451 rows, tick 0 is the initial state. `FurnaceCooking::tick`.
`u16 run, tick, kind, lit; u32 items[3]; i32 counts[3]; i32 lit_left, lit_total, cook_progress, cook_total; f32 speed; u32 recipes used so far; u64 0`.

**recipe_cook.bin**, 32: `u32 kind; u32 item; u32 found; f32 experience; u32 time; i32 recipe; Stack8 result`. Every item in every cooking kind.
**recipe_stonecut.bin**, 24: `u32 item, index in its list, length of the list; i32 recipe; Stack8 result`.
**recipe_smith.bin**, 40: `Stack8 template, base, addition, result; i32 recipe; u32 0`.
**recipe_fuel.bin**, 32: `u32 item; i32 burn time; i32 burn time in a blast furnace or smoker; f32 speed; f32 speed there; u32 0; Stack8 remainder`.

## Menus (`oracle2-client`, `src/client/menus.rs`)

**menu_clicks.bin**, 12928 bytes, layout exactly as in `docs/oracle/menu.md`. `horizon_client::menu::Menu::click` and `settle`. Differences from the request:
420 records (30 for each of the 14 menus) in place of 2000, which would be 25.8 MB; Horizon's `XoroshiroRandom::new(26)` in place of Python's generator, so the
cases are other ones with the same proportions. Creative in every fourth round of the 14 menus. A slot never starts with a stack its menu would refuse there.

**menu_all.bin**, 848 bytes. Shorter click sequences on the inventory and the workstations, the whole menu after every click.
`u32 case, step, menu, rows; i32 slot, button, mode` (vanilla's `ContainerInput` 0..6; -1 = menu button, or the initial state at step 0)`; u32 flags` (1 creative, 2 the click threw)`, nslots, ndrops;`
`Stack8 drops[4]; Stack8 carried; i32 data[10]; u64 0; Stack8 slots[90]`.
`menu` is the `MK_*` value of `parity.inc`: inventory, stonecutter, anvil, enchanting, brewing, grindstone, smithing. Trading, loom, cartography, beacon, lectern and crafter menus are not covered.

## Explosions, arrows, thrown things (`oracle2-client`, `src/client/projectile.rs`)

Layouts, terrain and scenarios as in `docs/oracle/projectile.md`. Reader: `test/t_projectile_oracle.s`. What that file leaves open:

- **expl_blocks.bin** (24): the rays are Horizon's own step by step reference (its test holds the faster version to it), copied because it is private, over Horizon's blocks, resistances, `JavaHashMap` and random.
  Kind 0 lists every cell of the blast after the shuffle, air too. No entities, no drops.
- **expl_seen.bin** (72): `push` is direction times strength, before knockback resistance. Out of reach (feet farther than 8 blocks) everything is 0. The rays go through `world_ray::clip_world`.
- **proj_arrow.bin** (80), `arrows::tick`; **proj_thrown.bin** (80), `Projectile::tick` in the game's own `ProjWorld`. 100 records per scenario, tick from 1. Scenario 10 of `proj_thrown`, the firework
  rocket, is missing: it is not a `Projectile` in Horizon. Impacts change nothing in the world.
- **proj_math.bin** (24), **proj_shoot.bin** (48).
- **proj_bullet.bin** is missing: Horizon draws a bullet's direction from its own xorshift, the request asks for vanilla's draw, so there is no expected value to take.

## Paths and mob controls (`oracle2-client`, `src/client/path.rs`)

Layouts exactly as in `docs/oracle/path.md`: **path_states.bin** (8), **path_terrain.bin** (16384), **path_cases.bin** (1184), **ai_atan2.bin** (20), **ai_steps.bin** (128; row 0 of each run is the initial state, so 2001 rows).

## Loot and mining (`oracle2-client`, `src/client/loot.rs`)

Layouts as in `docs/oracle/loot.md`; `rng` is the generator's 48-bit state.
- **loot_blocks.bin** (128), `Items::block_drops` + `split_stacks`: one seed per (state, tool) out of 1, 2, 12345; states other than the default only for tables that look at the state.
- **loot_fill.bin** (408), `LootData::roll_container_with` + `place_container_loot`.
- **loot_entities.bin** (136), `LootData::roll_entity`. `this` stands at 0.5, 64.5, 0.5. Assumed facts: sheep tables use the colour in their name, the plain one white, not sheared; slime, magma cube and sulfur cube size 1;
  chicken variant temperate; no captain, no frog attacker; `gameplay/` tables have a player as `this`, so the open-water condition of fishing fails.
- **loot_xp.bin** (24), `break_experience`; for a spawner min and max are 15 and 43.
- **mine_speed.bin** (24), `Items::mining_speed`, `has_correct_tool_for_drops`, `destroy_speed`, `destroy_progress`.

## Items, orbs, TNT, a plain living mob (`oracle2-client`, `src/client/entity.rs`)

Layouts and scenarios as in `docs/oracle/entity.md`: **ent_items.bin** (80), **ent_orbs.bin** (72), **ent_tnt.bin** (72), **ent_living.bin** (136).
`move_alone` and `Mob::update_fluids` are private in Horizon, so their calls are repeated here in the same order (for the mob without the splash, which only makes sound and particles).
A gone item keeps its last state; it counts as gone below y = -128.

## Boats and minecarts (`oracle2-client`, `src/client/boat.rs`, `cart.rs`)

- **veh_boat.bin** (76), exactly as in `docs/oracle/vehicle.md`: 9 scenarios of 300 ticks, `Game::tick_boat` and its helpers. They are private to the game, so `harness.py` cuts them out of Horizon's source unchanged and `src/client/boat.rs` compiles them on a small stand-in: no other entities, no leads, no mods, the default border.

- **veh_cart.bin** (no fixed record), the layout of `build/t_vehicle/cart_ref.bin` in `docs/oracle/vehicle.md`: blocks and starts are read from that file (`python3 test/vehicle_ref.py` writes it), the ticks are Horizon's. `Game::tick_cart` with the track, move and push functions it calls, cut out of the source in the same way; the state is taken after each cart's own turn. The stand-in answers for stone, soul sand, water and rails only: no plates, fire, cactus, mobs, players or explosions, and the old cart movement (no `minecart_improvements`). The chest's load is stone in stacks of 64. The scene has no water: the start's `in_water` is set again before each cart's turn, where the game asks the world after every tick.
- **veh_horse.bin** (100 bytes), 4 scenarios of 200 ticks, `client/horse.rs`, layout and scenarios in `docs/oracle/vehicle.md`. `Game::tick_mount_riding` with `charge_mount_jump` cut out of the source in the same way, then the library's `Mob::tick`, then the seat (`seat_of` of `riders::type_attachment` plus the turned `equine::rear_offset`, which uses the stand animation of the tick before). The horse starts with `on_ground` false; yaw is computed in f32 as `37.5 + 3.7 * t`, pitch 0, no sprint key. The random rearing cannot come up in 200 ticks, so no counter is held; the horse does not buck or graze (checked). Every run is made twice, with the player on its back and with a player far away in the mobs' view, and is written only when both are equal. In scenario 0 the horse leaves the floor at tick 88 and rears from tick 158 on because the void hurts it.
- **veh_mounts.bin** (120 bytes), 1,801 records, `client/mounts.rs`, scenarios 0 to 9 of `docs/oracle/mount.md`; the recorder of `veh_horse.bin` with other animals. All of 0 to 8 are kept for the full 200 ticks. `u32 scenario, tick; f64 pos[3], vel[3], rider_pos[3]; f32 yaw, stand_anim, jump_scale; u32 keys, on_ground, counter, boost_ticks, dash_cooldown, thrown, 0`. The request's fields give 112 bytes: `thrown` (1 on the tick the rider is thrown off) and a zero were added at the end. `stand_anim` and `counter` are 0 for animals that are no equines; bit 64 of `keys` is the sprint key; `boost_ticks` counts up while the boost runs. Each ride was made with 16 seeds with the player near and once more with the player 5,000 blocks away, and is written as far as at least three other seeds and the far one agree. The llama (6) agrees for 9 of 16 seeds, the horse in water (9) for 13, all others for all 16. Scenario 9 is one record: the horse throws its rider at tick 0.
- **veh_dismount.txt**, 30 lines `line animal x y z pose`, 17 digits. Ten worlds for a horse (0 to 9), a pig (10 to 19) and a strider (20 to 29), all at 0.5, 1, 0.5 with yaw 0. The first eight are the request's, in its order; the last two have an `oak_fence` and `lava` at x -1. Read as: slabs over x and z -2..2 without the animal's block; the first `stone`, and the hole, over z -2..2, with `stone` under the hole at y -3; walls at x and z +-2; the roof's top slabs at y 2 over x and z -1..1.

## Water and air animals (`oracle2-client`, `src/client/water.rs`)

A file exists only when the table above lists it. Layouts as in `docs/oracle/animal_water.md`:
- **aw_trace.bin** (128): the calls of `host_trace.bin` in the same world with the basin. Every run is compared with Horizon's `mob_ai_probe` (position, motion, health, own random state); a run that differs or cannot run is left out and named in the output. As in that probe, after `set_seed(seed)` tropical fish and cod draw the first delay of following their flock again (`FollowFlockLeader::next_start_tick`), and axolotl, tadpole and happy ghast build their brain again (`animal_brain::init(m, seed)`: one `nextInt(20)` per sensor; the shuffles use `seed`).
  Own values: pufferfish `extra.size`, `counter`, `counter2`; squids `anim.v[0]`, `[4]`, `[5]`, `[2]`.
- **aw_final.bin** (48): `finalize::Ctx::finalize` four times with one random and the returned group, ids 1 to 4, difficulty `LocalDifficulty::new(2, 0, 0, 1.0)`, plains.
  The follow range value is the amount of `random_spawn_bonus`, or the base value when there is no such modifier. A leader is only set for a fish that follows another one, not for the first of a school.

## Spawning (`oracle2-client`, `src/client/spawn.rs`)

- **spawn_difficulty.bin** (32), as in `docs/oracle/spawn.md`, `LocalDifficulty::new`.
- **host_final.bin** (120: the listed fields end there), as in `docs/oracle/hostile.md`, `finalize::Ctx::finalize`. The two random states are the 48-bit `LegacyRandom` states.
- **host_trace.bin** (128, the fields end at 120, then 0), as in `docs/oracle/hostile.md`, from the calls of Horizon's `mob_ai_probe`; the run stops if position, motion, health or random state differ from that probe's own output.
- **host_nether.bin** (128), **host_final2.bin** (120): item 3 of the same request, zoglin, breeze and shulker (scenarios 6 to 8, species 26 to 28), layouts as the two above. The brains are built again after `set_seed` as in that probe (`monster_brain::init(m, seed)`). A shot is any projectile the mob starts; landed means the jumping pose ended. A run that differs from the probe is left out and named in the output.
  "Path recomputed" = the path's nodes or target differ from before the tick. Player damage = the raw amount of the hit. A removed mob keeps its last state without the alive bit.
- **spawn_rules.bin** (152, the fields end at 144, then 0), as in `docs/oracle/spawn.md`, Horizon's `spawn_rules_fixture` on the cases of `tools/test_spawn_rules_parity.py`. The spare `cells[5]` is 1 when something stands in the way
  (`unobstructed=0`); answer bit 4 = signal source. Cases whose number of draws cannot be told from the output are left out: 106 of 7880, so 7774 records.
- **spawn_order.bin** (stream of u32), as in `docs/oracle/spawn.md`, `spawn_chunk_order_fixture`.
- **spawn_chunk/<n>.txt**, 300 files: the input line and Horizon's answer, `natural_spawn_fixture`.
- Item 6 of `docs/oracle/spawn.md` (`entities/r.0.0.mca`) is not made.

## Block and item models (`oracle2-client`, `src/client/models.rs`)

Layouts as in `docs/oracle/model.md`. Cut down for size:
- **mdl_quads.bin** (192): whole bakes, picked by the hash of their name, about 12000 quads. From the loaded `StateModels`.
- **mdl_select.bin** (32): one position (`state % 5`) for a state that is the same at all five, else all five. `StateModels::collect`, `offset_at`.
- **mdl_particle.bin** (80): every state in order. Where sprites share one texture layer, the smallest name.
- **mdl_item.bin** (176): gui for every item, and one of ground, firstperson_righthand and thirdperson_lefthand in turn. An item without layers is one record with `layers` 0.
  For flat items the hash covers the north and south quads. Kind 2 has no quads and hash 0.

## Posed models (`oracle2-client`, `src/client/entmodel.rs`)

- **em_pose.bin** (header 512, then n parts of 96), as in `docs/oracle/entmodel.md`. A `Mob` with the inputs set, then `anim::state`, `anim::setup`, `render::base_transform` (camera 0), `render::part_matrix`: the calls the renderer makes for a body.
  24 cases per species, then the keyframe cases, species after species in the order of the request. Walk position = `limb_position` as stored (the renderer goes back by speed * (1 - partial), and takes it three times for a baby). Swing: t of six ticks, attack = t / 6 now, (t - 1) / 6 a tick ago.
  Height is `Mob::height`. The part `root` is the model itself. The pieces Horizon splits limbs into for mods are left out; a name occurs once.
  `m.anim.v` has 8 slots in Horizon; 0 to 7 are those (axolotl: 0 to 3 the four factors now and a tick ago). The other slots of the two arrays hold inputs the header has no field for, as floats:
  8 flap, 9 flap speed, 10 swell (all: now, a tick ago); 11 `anim_ticks`; 12 ticks of using an item, in the second array the use animation (1 eat, 2 drink, 3 block, 4 bow, 5 trident, 6 crossbow, 7 spyglass, 8 horn, 9 brush); 13 swim amount (now, a tick ago);
  14 to 16 velocity; 17 to 22 `extra.ints[0..6]`; 23 bits: 1 carries a block, 2 has a chest, 4 crossbow loaded, 8 uses the off hand, 16 crouching cat, 32 bat at rest, 64 swimming pose, 128 swimming in water; bits 16 and up: ticks since the animation at 464 started.
  The name at 464 is also set in the 24 random cases of the bat (one of its two animations always runs) and for random baby axolotls whose animation runs.
  A player is never aggressive. Pillagers and piglins with a crossbow in the main hand: some draw it (using an item, 1 to 25 ticks), some hold a loaded one (bit 4).
  An animation name longer than 48 bytes is cut at its start. The keyframe cases have no swing, hurt or death.
  Not covered: giant and armor_stand; ridden striders and horses with reins; goats without horns or ramming; pandas other than standing; an armadillo inside its shell without its animation; stung or angry bees; dancing parrots; gliding and sleeping.
- **em_hand.bin** (128), as in `docs/oracle/entmodel.md`: `render::held_item_transform`, for a spyglass in use `held_to_eye_matrix`. `left`: bit 0 the left arm (the item is in the off hand), bit 1 the item is in use, for 20 ticks.
  Partial 1, position 0, id 1, age 0, not walking, aggressive except for the player; a piglin with a golden sword in the left hand admires it. A species that does not show the item in that arm has no record.

## Enchantment effects (`oracle2-client`, `src/client/enchfx.rs`)

Layouts, cases and order as in `docs/oracle/enchfx.md`.

- **efx_values.bin** (16, 46 records): `Enchantments::modify_value`. Kind, then level, then start value. Kind 1 (impaling on a zombie) leaves every value alone.
- **efx_infested.bin** (72, 3,000): `mobs::infested_silverfish`. The seeds are n * 2654435761 mod 2^32 for n 0 to 999, not 0 to 999: the first float of every small seed is near 0.73, so none of those passes the 10% chance. The seed is in the record.
- **efx_smash.bin** (48, 72): `stack_smash_damage` (48 records, `index` numbers the falls) and `smash_push` (24), cut unchanged out of the game's `items/mace.rs`. Unused fields of `out` are 0.

## Spawners, trial spawners and vaults (`oracle2-client`, `src/client/probes.rs`)

- **spawners.txt**: Horizon's own probe `natural_spawn_fixture` on `blocks/spawner_cases.txt`, 1,700 lines (700 spawner, 500 trial, 500 vault), one per case with the names and order of the input, as the probe writes it. None was left out; a case the probe panics on would be missing and named in the log. See `docs/oracle/spawners.md`.
  The recorder's world differs from the game in two points (found by the Blocks agent): it reads sky light in the Nether, and it lets mobs spawn inside a player.

## World generation (`oracle2`, `src/quick/worldgen.rs`)

Layouts as in `docs/oracle/worldgen.md`, seeds 0, 1, 1234, -99. Cut down for size:
- **wg_scalar** (32), **wg_named** (2232), **wg_noise** (560), **wg_zoom** (48), **wg_climate** (80), **wg_heights** (2080), **wg_biomes** (3104), **wg_biome_names** (64), **wg_states** (128), **wg_surface** (40): as asked.
- **wg_volume** (16448): every fourth combination of 4 pairs of seed and chunk with the fields.
- **wg_final** (393248) and **wg_blocks** (196640): 4 chunks: seed 0 (0, 0), seed 1234 (-40, 25), nether seed 1 (-1, -1), end seed -99 (7, -13). `wg_blocks` has stages 0 and 3 only.
- The twelve chunks of section 14 of the request (rare terrain) follow at the end of **wg_blocks** (stages 0 and 3), **wg_biomes**, **wg_heights**, **wg_post** and **wg_mask** (not the end chunk, which has no carvers), in the order of its table.
- **wg_mask** (12320) and **wg_post** (16416): every fourth chunk of the list. The biomes of `wg_biomes` come from the finished chunk.

## Features (`oracle2`, `src/quick/features.rs`, `features2.rs`, `feature_world.rs`)

A file exists only when the table above lists it. Layouts as in `docs/oracle/features.md` and `docs/oracle/features2.md`, with these additions:
- **fc_order.bin** (80): `build_features_per_step` for the three dimensions.
- **fc_math.bin** (24): fn 4 is `pow(x, 2.0)`: that is what the fancy trunk placer calls (x = h / 13 for h 1..64, then 2048 values over 0..5). fn 5 `sqrt`, 2048 values over 0..400.
- **f2_math.bin** (24): as asked, 12288 records.
- **fc_chunks.bin**, **fc_maps.bin** (40): Horizon's own `GeneratorWorker::decorate`. The effects are sorted by kind, y, z, x. Case A: the first 40 / 15 / 10 chosen chunks. The maps are those of the centre chunk.
- **fc_solo.bin**, **fc_case.bin**, **f2_cases.bin**: Horizon's `LiveFeatures` and `FeaturePlacer` in a world of this crate that records the changes. For every chosen chunk this world is first compared with `GeneratorWorker::decorate`
  (blocks, ticks, marks, block entities, errors); `fc_solo` and `fc_case` are only written when all of them agree. Effects are in the order they happen; a tick asked for twice in one shape update is listed once.
- `fc_case` and `f2_cases` share one record. The listed fields need 56 bytes, so the header ends with **u32 0[6]**, not 0[3], and stays 80 bytes. Features are indices into **fc_names.bin** / **f2_names.bin** (64), states into **fc_states.bin** / **f2_states.bin** (128), each family has its own.
- Recorded on 2026-12-29: **fc_solo** 3,714 records (3,437 overworld, 245 nether, 32 end) from 60, 10 and 10 chunks; only `eroded_badlands` was not found. **fc_chunks** case A 40, 10, 10 and case B 4, 1, 1; no feature failed. **fc_case** 3,082 records of 169 features, 2,448 of them place something, no error. These 12 place nothing in any of their setups, so their records only test the random and the refusal: the six springs, `disk_grass`, `nylium_bonemeal`, `patch_soul_fire`, `spore_blossom`, `waterlily`, `coral/block_decoration`. The oracle's world agreed with `GeneratorWorker::decorate` in all 80 chunks.
- More effect kinds: 8 a bee in a nest (a = index, b = its ticks), 9 other block entity data. Kind 4: b = -1 is a table the request does not name. Kind 6: a missing exit gives no effect at all.
- Choice of chunks: every biome once, then a second time, at most 60 per dimension and up to ring 200. The biome is the one at the middle of the chunk at y 64, or y -32 in the overworld for cave biomes. 60 chunks cannot hold every overworld biome twice.
- Row 22: when fewer than 12 cases place anything there is an extra run with setup 7 and the tunnel as edits.

## Nether and End (`oracle2`, `features::dims` in `src/quick/features.rs`)

A file exists only when the table above lists it. Layouts and chunks as in `docs/oracle/dims.md`:
- **dm_chunks.bin**: `GeneratorWorker::decorate` on list L, same record as `fc_chunks.bin`, case A; effects sorted by kind, y, z, x.
- **dm_ground.bin** (131104), **dm_biomes.bin** (3104): `generate_proto` for list L, then grid G (nether seed 42, 1234, then end; z, then x ascending). States in **dm_states.bin** (128), biomes in **dm_biome_names.bin** (64).
- `dm_podium.bin` is not possible: `podium_level` and `ensure_exit_portal` are private in the client's `game` module.

## Villagers (`oracle2-client`, groups `trade` and `village` in `src/client/land.rs`)

- **vil_trace.txt.gz**: the text of Horizon's `mob_ai_probe` for the scenes of `docs/oracle/villager.scn`, unchanged (`== name`, then its lines). Each scene is run on its own; the file is one gzip member per scene, which every gzip reader joins.
- **vil_trade.bin** (112): `merchant::Trader::should_restock`, `restock`, `merchant::update_special_prices` and `MerchantOffer::cost_a_count`, seeds 1 to 64 with 200 steps each. i64 time, last_restock, check_day; i32 restocks_today, should, reputation, hero (-1 none); four times i32 uses, demand, special_price_diff, cost count; u64 state of the random. The values are those after the step.

## Structures (`oracle2`, `src/quick/structure.rs`)

A file exists only when the table above lists it. Layouts as in `docs/oracle/structure.md`. **Batch 1**: one start per structure and dimension, not four per seed. The seeds take turns (`SEEDS[id % 3]`, then the next one when that seed has none up to ring 400).
- **sg_place.bin** (24): `is_structure_chunk`; per dimension only the sets that hold a structure possible there. **sg_rings.bin** (16): `ring_positions`.
- **sg_height.bin** (32): `base_height` is not public. The heights come from `surface_column`: the top of the first run, and of the first run that is neither water nor lava. An empty column gives -64 / 0 / 0.
- **sg_starts.bin**: the start's listed fields need 48 bytes, so its header ends with **u32 0[4]** and stays 64 bytes. Legacy template pieces have rotation -1 and their saved TPX, TPY, TPZ as position.
- **sg_nbt.txt**: `seed dim structure nbt cx cz {...}`, or `... unsaved cx cz name` for a start without a saved form.
- **sg_refs.bin**: `structure_references` (starts whose box reaches the chunk), in Horizon's order.
- **sg_beard.bin** (16416), **sg_beardpt.bin** (32): the first two chunks with a beardifier among the start's own and its +x, +z, -x, -z neighbours.
- **sg_blocks.bin**, **sg_states.bin** (128), **sg_be.txt**: every chunk that `pieces_bounding_box` touches. The terrain of a chunk is made once and copied (`copy_without_starts`), the starts are fresh for each; the first chunk of every start is also done with a new generator and must agree.

## Block behaviour (`world_probe`)

`build/fixtures2/blocks/<family>.txt`: Horizon's own example `world_probe` on the cases in `<family>.jsonl` next to it (made by `tools/blk_cases.py`, format in `docs/oracle/blocks.md`).

`blocks/portal.txt` comes from the same example (`portal_travel_fixture`) on `portal.jsonl`, which `tools/portal_cases.py` makes: 1728 cases in order, 602 of travel and 1126 of frame shapes, no panics. Format in `docs/oracle/portal.md`.

**al_trace.bin** (128 bytes), **al_trace.txt.gz**, **al_final.bin** (64 bytes) (`client/land.rs`, group `land`): layouts in `docs/oracle/animal_land.md`. The trace is the output of Horizon's own `mob_ai_probe` on `docs/oracle/animal_land.scn`, packed line by line; `scene` is the number in that file as it was when the run started, a removed mob has only scene, tick, mob and flag 4. The requested fields end at 120, then 8 zero bytes. Scenes that do not run are missing in both files. In the text, lines whose second word is no number (sounds, hives, chests) have no record. `al_final`: `finalize::Ctx::finalize`, difficulty normal at time 0, moon 1.0, position 0.5 64 0.5, plains without biome tags, species 13 in a snowy taiga with its tags. The published run has all 88 scenes.

**sculk.txt** (text, `run.sh` stage `sculk`): Horizon's own recorder `sculk_fixture.rs` on the 201 scenarios of `blocks/sculk_scenarios.txt`, format in `docs/oracle/sculk.md`. Run with the finished client of 2026-12-28 next to the prepared resources, not built from `reference/horizon`: its sculk rules, recorder and scenario tool are the same; the files that differ are about placement by mods, caches and drawing. All 201 scenarios ran, none failed.

**blocks_use.txt** (text, `oracle2`, `src/quick/block_use.rs`, written by the blocks agent): one `case N` block per line of `blocks/use.jsonl`, 41999 cases: clicks, attacks, bone meal, buckets, fire. Lines as in the second request of `docs/oracle/blocks.md`. A case in which Horizon panics has the single line `panic`.

## Commands (`oracle2-client`, Horizon's own `command_parse_fixture`)

- **command_parse.jsonl**, 1,017 lines, one for each line of `docs/oracle/command.scn`, as the probe writes it: `in`, `parse` (`ok` and `nodes`, or `error` and `cursor`), `sugg` (`start`, `end`, `list`). The registries are those of `docs/oracle/command.json`, the permission level is 4. No language is loaded, so every `error` (513) is a key, not a sentence.

## Rebuilding

`tools/oracle2/run.sh quick <groups>` or `... run.sh client <groups>`; the groups are listed at the end of `run.sh`, without groups all of them are made.
Every group is made twice and only published when both runs agree. The script starts with at least 2150 MB free on the system disk and stops itself when less than 2048 MB stay free for half a minute, or at once below 1500 MB. What it built goes to the external scratch folder noted in `build/oracle2-scratch` (made anew when it is gone; delete it when finished); dumps stay in `build/`. A full build of the client binary needs more, 2650 MB: although all it writes goes to the external folder, the system disk fell by about 600 MB while the client library compiled, and a run started at 2150 stopped itself at 1598. The folder is deleted now, so the next client run is a full build. A module that does not compile is left out and named in the output.
