# Fixtures wanted by mount.s

`veh_horse.bin` already agrees bit for bit (up to block 31, where the test's stub level ends). The same recorder with other
animals would cover the rest. Output: `build/fixtures2/veh_mounts.bin`, little-endian, fixed records, floats as raw bits.

## 10 scenarios x 200 ticks

As for `veh_horse.bin`: `tick_mount_riding` with the keys, then `Mob::tick`, then the rider's seat; keys, `turns(t)` and the
player's view as there. The animal is an adult, tame where that exists, with a saddle (harness for the ghast, none for the
llama), health 20, velocity 0, no other entities. Yaw at tick t: `37.5 + 1.9 t`; pitch: `20 sin(t / 15)` in f64, cast to f32.
Clocks that draw random numbers are held, or the run ends where one fires (say where).

Terrain: `stone` y 0, x and z -31..31; `stone_slab[type=bottom]` y 1, x -4..4, z 6; `stone` y 1, x -4..4, z 7..9;
`lava[level=0]` y 0, x 12..28, z -28..28 with `stone` y -1 below; for scenarios 5, 7 and 9 `water[level=0]` y 1..12 over the
whole floor.

| Scenario | animal | start pos | set | keys |
|---|---|---|---|---|
| 0 | `pig` | 0.5, 1, -20.3 | speed 0.25; stick in hand; `boost()` before tick 20 with total 273 | 0 |
| 1 | `strider` | 20.5, 1, -20.3 | speed 0.175; fungus on a stick in hand; boost as in 0 | 0 |
| 2 | `strider` | 0.5, 1, -20.3 | the same on cold stone, no boost | 0 |
| 3 | `donkey` | 0.31, 1, -20.2 | speed 0.175, jump strength 0.5 | turns(t) |
| 4 | `camel` | 0.31, 1, -20.2 | speed 0.09, jump strength 0.42, standing; sprint held while t % 50 < 25 | turns(t) |
| 5 | `skeleton_horse` | 0.31, 1, -20.2 | speed 0.2, jump strength 0.7 | turns(t) |
| 6 | `llama` | 0.31, 1, -20.2 | the player sits on it and does not steer; the llama has no targets | turns(t) |
| 7 | `nautilus` | 0.31, 5, -20.2 | speed 1.0 | turns(t) |
| 8 | `happy_ghast` | 0.31, 6, -20.2 | flying speed 0.05 | turns(t) |
| 9 | `horse` | 0.31, 1, -20.2 | as in `veh_horse.bin`, but in water: write the tick the rider is thrown off, then stop | turns(t) |

Record (120 bytes), state after the tick:
`u32 scenario; u32 tick; f64 pos[3]; f64 vel[3]; f64 rider_pos[3]; f32 yaw; f32 stand_anim; f32 jump_scale; u32 keys;
u32 on_ground; u32 counter; u32 boost_ticks; u32 dash_cooldown` (0 where the animal has no such value)

## Where a rider gets off (8 cases, one line of text each: `veh_dismount.txt`)

The game's own dismount for a standing player, yaw 0, on a horse at 0.5, 1, 0.5 with yaw 0; the answer is the position to 17
digits and the pose. Floor `stone` y 0. Extra blocks: none | `stone` at x -2..0, y 1..2 | `stone_slab` around, y 1 |
`oak_fence` at x -2, y 1 | a hole x -2..-1, y 0, 3 deep | `lava` at x -2, y 0 | walls y 1..3 on all sides, one block away |
the same walls with a roof at y 2.5 (top slabs).
