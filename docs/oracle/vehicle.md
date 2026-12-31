# Fixtures wanted by vehicle.s

Output: `build/fixtures2/veh_boat.bin`, `veh_cart.bin`. Little-endian, no header, fixed-size records, floats as raw
bits. No world file, pack or player data is needed: the terrain uses vanilla block states by name.

Until they exist, `test/t_vehicle.s` compares with `test/vehicle_ref.py`, which the author of vehicle.s wrote from the
same source. That finds slips, not misreadings; these files would.

## Terrain for the boats (later lines overwrite earlier ones, coordinates inclusive, air elsewhere)

| Blocks | x | y | z |
|---|---|---|---|
| `stone` | -30..30 | 0 | -30..30 |
| `stone` | -28..-6 | -4 | -28..28 |
| `water[level=0]` | -28..-6 | -3..0 | -28..28 |
| `ice` | 4..12 | 0 | -28..28 |
| `stone` | 16 | 1..4 | -28..28 |
| `water[level=0]` | 18 | 1 | 10..14 |
| `water[level=1]` to `water[level=6]`, one per x | 19..24 | 1 | 10..14 |
| `stone` | 18..25 | 1..2 | 9 |
| `stone` | 18..25 | 1..2 | 15 |
| `water[level=1]` | 18..25 | 1..5 | -20..-12 |
| `cobweb` | -2..0 | 1 | 20..22 |
| `powder_snow` | -2..0 | 1..2 | -22..-20 |

Static: no fluid ticks, no random ticks, no other entities, no border in reach, overworld.

## veh_boat.bin: 9 scenarios x 300 ticks
An `oak_boat`, velocity 0. Per tick only `Game::tick_boat(boat, controlled)`; after it, `boat.input` is set to the keys
of this tick (as `remote_ride` does), so they count from the next tick on.
Bits of the keys: 1 left, 2 right, 4 forward, 8 back.

`turns(t)` = entry `(t / 17) % 10` of `[4, 5, 4, 6, 2, 1, 8, 10, 4, 0]`.

| Scenario | start pos | yaw | keys at tick t (0..299) | controlled |
|---|---|---|---|---|
| 0 | -17.3, 3.2, 1.7 | 33.5 | turns(t) | yes |
| 1 | -17.5, 1.5, -20.25 | 0 | 0 | no |
| 2 | 6.4, 1.6, -20.3 | -12 | 4, and 6 while t % 40 < 4 | yes |
| 3 | 2.1, 1.0, 3.3 | -88 | 4 | yes |
| 4 | -12.2, 0.4, 9.6 | -95 | 4 | yes |
| 5 | -15.5, -2.8, 12.3 | 200 | turns(t) | yes |
| 6 | 19.7, 1.4, 12.4 | 10 | 0 | no |
| 7 | -1.2, 1.3, 14.1 | 3 | 4 | yes |
| 8 | 21.6, 1.7, -16.2 | 40 | turns(t) | yes |

Record (76 bytes), state after the tick:
`u32 scenario; u32 tick; f64 pos[3]; f64 vel[3]; f32 yaw; f32 delta_rotation; u32 status; u32 keys; u32 on_ground`
status: 0 InWater, 1 UnderWater, 2 UnderFlowingWater, 3 OnLand, 4 InAir.

## veh_cart.bin
`python3 test/vehicle_ref.py` writes `build/t_vehicle/cart_ref.bin`. It holds the scene and the start of every run, so a program
over Horizon can read them from there and write the same file with its own ticks. Little endian:

`u32 blocks; {i32 x, y, z, state}[blocks]; u32 runs;` then for each run `u32 carts, ticks; START[carts]; TICK[ticks][carts]`

- state: 1 stone, soul sand and water as in the boat scene; 40 + shape `rail`, 50 + shape `powered_rail` powered, 60 + shape
  `powered_rail` not powered. shape: the order of `RailShape` (north_south, east_west, ascending_east, _west, _north, _south,
  south_east, south_west, north_west, north_east). Everything else is air.
- START (108 bytes): `f64 pos[3], vel[3], lean x, lean z, push[3]; f32 yaw; u32 kind, ridden, in_water, load`.
  kind 0 plain, 1 chest, 2 furnace with 3600 ticks of fuel. lean: what the rider's keys add. load: items in the chest, by 64.
- TICK (56 bytes), after the tick: `f64 pos[3], vel[3]; f32 yaw; u32 bits` (1 on the ground, 2 flipped).
- One cart: only its move. Several: move, push and pick up of each in turn, as `tick_carts` does. No player, no mobs.

## veh_horse.bin: 4 scenarios x 200 ticks
A tame adult `horse` with a saddle, health 20, `movement_speed` 0.225, `jump_strength` 0.7 (f64), velocity 0, the player on it.
Terrain: `stone` y 0, x and z -40..40; `stone_slab[type=bottom]` y 1, x -4..4, z 6; `stone` y 1, x -4..4, z 7..9; `ice` y 0,
x 10..14, z -40..40; `soul_sand` y 0, x -14..-10, z -40..40; air elsewhere.
Per tick: `tick_mount_riding` with the keys, then the horse's own mob tick, then the rider's seat. The random clocks for
grazing and rearing must not fire (hold their counters). Bits of the keys: 1 left, 2 right, 4 forward, 8 back, 16 jump.
`turns(t)` = entry `(t / 13) % 10` of `[4, 5, 20, 4, 2, 8, 9, 22, 0, 4]`.

| Scenario | start pos | player's yaw at tick t | keys |
|---|---|---|---|
| 0 | 0.5, 1, 0.5 | 0 | 4 |
| 1 | 0.31, 1, -20.2 | 37.5 + 3.7 t | turns(t) |
| 2 | 12.3, 1, -20.2 | 12 | turns(t) |
| 3 | -12.3, 1, -20.2 | -9 | turns(t) |

Record (100 bytes), state after the tick:
`u32 scenario; u32 tick; f64 pos[3]; f64 vel[3]; f64 rider_pos[3]; f32 stand_anim; f32 jump_scale; u32 keys; u32 on_ground; u32 standing_ticks`
