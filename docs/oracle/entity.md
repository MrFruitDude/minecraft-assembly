# Fixtures wanted by entity.s and itement.s

Output: `build/fixtures2/ent_items.bin`, `ent_living.bin`, `ent_orbs.bin`, `ent_tnt.bin`. Little-endian, no header, fixed-size
records, record count = file size / record size. All floats as raw bits. No world file, pack or player data
is needed: the terrain below uses vanilla block states by name.

## Terrain (same for every scenario)
Air everywhere except, in this order (later lines overwrite earlier ones), coordinates inclusive:

| Blocks | x | y | z |
|---|---|---|---|
| `stone` | -24..24 | 0 | -24..24 |
| `ice` | 4..8 | 0 | -24..24 |
| `stone_slab[type=bottom,waterlogged=false]` | -6..-5 | 1 | -24..24 |
| `stone` | 12 | 1..3 | -24..24 |
| `stone` | -13..-8 | -2 | -5..4 |
| `stone` | -13..-8 | -1 | -5..4 |
| `water[level=0]` | -12..-9 | -1..0 | -4..3 |

So the pool is 4 x 8 blocks, 2 deep, closed on all sides, its surface at y = 8/9. Please keep it static: no fluid
ticks, no random ticks, no other entities, no player, no border in reach, clear weather, overworld (`fast_lava`
false), mob griefing irrelevant. Level bottom y = -64.

## ent_items.bin: 6 scenarios x 200 ticks
Function: what `Game::tick_dropped_items` does for one item with no player and no mods, i.e. for each tick
`inside_block` -> escape speed, `ItemTables::move_item`, `ItemTables::settle_item` (`game/entities/ahead.rs`,
`move_alone` is exactly this). Item: 1 `minecraft:stone`, age 0, pickup delay 10, id 1 (it decides the
"every 4th tick" move), own random `LegacyRandom::new(7)`.

| Scenario | start pos | start velocity |
|---|---|---|
| 0 | 0.5, 5.0, 0.5 | 0.1, 0.2, 0.05 |
| 1 | 2.3, 1.5, -3.7 | 0.35, 0.1, 0.0 (slides over ice) |
| 2 | -3.5, 2.5, 6.5 | -0.2, 0.0, 0.03 (onto the slab) |
| 3 | -10.4, 3.0, -0.6 | 0.02, 0.0, 0.05 (into the pool, floats up) |
| 4 | 10.7, 2.2, 1.5 | 0.4, 0.3, 0.1 (against the wall) |
| 5 | 23.6, 1.6, 0.5 | 0.3, 0.1, 0.0 (over the edge, then the void) |

Record (72 bytes), state after the tick; keep writing the last state if the item is gone:
`u32 scenario; u32 tick (1..200); f64 pos[3]; f64 vel[3]; f64 fall_distance; i32 age; u32 flags`
flags: 1 on_ground, 2 was_touching_water, 4 no_physics this tick, 8 gone.

## ent_living.bin: 6 scenarios x 200 ticks
A `minecraft:cow`-sized plain living mob with fixed inputs and no brain. Please use a real `Mob` of type
`minecraft:cow` (adult, movement speed attribute at its default) with own random `LegacyRandom::new(7)`, and per tick run only:

1. previous position/rotation = current
2. `update_fluids` (fluid state, currents, fall reset in water)
3. `if no_jump_delay > 0 { no_jump_delay -= 1 }`, then `drop_tiny_motion`
4. set the inputs from the table: `ai.xxa`, `ai.zza`, `ai.jumping`, `yaw`, `ai.speed` (after the 0.98 decay of
   `ai_step`, so the decay does not touch them), `ai.yya = 0`, `ai.nav.can_float = true`
5. `handle_jumping`
6. `travel(input)`
7. `apply_effects_from_blocks`
8. `update_walk_animation`

That is `mobs/ai.rs` `ai_step` without goals, pushes, freezing and species steps. Invulnerable, so that falls do not end the run.

| Scenario | start pos | yaw | xxa, zza | jumping | ai.speed | 
|---|---|---|---|---|---|
| 0 | 0.5, 1.0, 0.5 | 0 | 0, 0.2 | never | 0.2 |
| 1 | 0.5, 6.0, 0.5 | -90 | 0, 0.2 | never | 0.2 (falls, crosses the ice, reaches the wall) |
| 2 | -2.5, 1.0, 2.5 | 90 | 0, 0.2 | never | 0.2 (steps on the slab, then the pool) |
| 3 | 9.5, 1.0, -6.5 | -75 | 0.1, 0.25 | always | 0.25 (jumps at the wall) |
| 4 | -10.5, 0.2, -0.5 | 30 | 0, 0.2 | always | 0.2 (swims, tries to leave the pool) |
| 5 | 0.5, 1.0, -9.5 | 200 | 0.15, 0.15 | ticks 20..29 of every 40 (tick % 40) | 0.3 |

Record (136 bytes), state after the tick:
`u32 scenario; u32 tick (1..200); f64 pos[3]; f64 vel[3]; f64 fall_distance; f64 water_height; f64 lava_height;`
`f32 limb_position; f32 limb_speed; f32 previous_limb_speed; i32 no_jump_delay; i32 supporting[3]; u32 flags;`
`f32 width; f32 height; f32 step_height; f32 eye_height; f64 gravity`
flags: 1 on_ground, 2 horizontal_collision, 4 vertical_collision, 8 in_water, 16 in_lava, 32 supporting is set.
The last five fields repeat in every record so the test can set up an entity without the data pack.

## ent_orbs.bin: 3 scenarios x 200 ticks
`ExperienceOrb::tick_among` on the server side, no entities, value 7, id 1, `next_float` from `LegacyRandom::new(7)`.

| Scenario | start pos | start velocity | player position passed in |
|---|---|---|---|
| 0 | 0.5, 4.0, 0.5 | 0.1, 0.2, -0.05 | none |
| 1 | -10.5, 2.0, -0.5 | 0, 0, 0 | none (floats) |
| 2 | 1.5, 1.0, 5.5 | 0, 0, 0 | 6.5, 1.8, 7.5 |

Record (72 bytes): `u32 scenario; u32 tick; f64 pos[3]; f64 vel[3]; i32 age; u32 flags` (1 on_ground, 8 gone).

## ent_tnt.bin: 2 scenarios x 80 ticks
`horizon_gameplay::tnt::PrimedTnt::tick` with real `blocks`, no entities, fuse 80.
Scenario 0: pos 0.5, 3.0, 0.5, velocity 0.02, f64(0.2f32), 0.01. Scenario 1: pos -10.5, 1.5, -0.5, velocity 0, 0, 0.

Record (72 bytes): `u32 scenario; u32 tick; f64 pos[3]; f64 vel[3]; i32 fuse; u32 flags` (1 on_ground, 2 in_water).
