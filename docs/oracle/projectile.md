# Fixtures wanted by explode.s and projectile.s

Output: `build/fixtures2/proj_math.bin`, `proj_shoot.bin`, `proj_arrow.bin`, `proj_thrown.bin`, `proj_bullet.bin`,
`expl_blocks.bin`, `expl_seen.bin`. Little-endian, no header, fixed-size records, record count = file size / record
size. Floats as raw bits. No world file, pack or player data: the terrain below uses vanilla states by name.

Until they exist the tests use numbers from Horizon's own tests and separate Python models. The files are not read
by the tests yet.

## Terrain (every scenario, later lines overwrite earlier ones, inclusive)

| Blocks | x | y | z |
|---|---|---|---|
| `stone` | -24..24 | 0 | -24..24 |
| `dirt` | -24..24 | 1..3 | -24..24 |
| `stone` | 20 | 4..20 | -24..24 |
| `stone_slab[type=bottom,waterlogged=false]` | 8..9 | 4 | -24..24 |
| `oak_fence` (no connections) | 14 | 4 | 0 |
| `obsidian` | -6 | 4..8 | -3..3 |
| `water[level=0]` | -16..-10 | 1..3 | -4..4 |

Air elsewhere. Level bottom -64, clear weather, no fluid or random ticks, no player, normal difficulty, mob griefing on.

## proj_math.bin
`atan2` of `horizon-core/src/geometry/trig.rs`. First all 257 table entries, then 4096 pairs from
`LegacyRandom::new(1)`: `y = nextDouble() * 20 - 10`, `x = nextDouble() * 20 - 10`.
Record (24 bytes): `f64 a; f64 b; f64 c`. Table: `i / 256, asin[i], cos[i]`. Pairs: `y, x, atan2(y, x)`.

## proj_shoot.bin
`shoot` and `shoot_from_rotation` for seeds 0..255 (`LegacyRandom::new(seed)` as the projectile's own random).
Pitch = seed * 7 % 181 - 90, yaw = seed * 37 % 360 - 180, speed 3.0 when even, 1.5 when odd, uncertainty 1.0, the
shooter moving (0.1, -0.2, 0.05), on the ground when `seed % 4 == 0`.
Record (48 bytes): `u32 seed; u32 0; f64 vel[3]; f32 yaw; f32 pitch; u64 random state after`.

## proj_arrow.bin: 8 scenarios x 100 ticks
A plain arrow, id 1, own random `LegacyRandom::new(7)`, base 2.0, no owner, `arrows.rs Ticker::tick`.

| Scenario | start | velocity |
|---|---|---|
| 0 | 0.5, 30, 0.5 | 1.5, 1.0, 0.3 |
| 1 | 0.5, 10, 0.5 | 3, 0.1, 0 (the wall) |
| 2 | 0.5, 8, 0.5 | 0.8, 0.2, 0 (the slab) |
| 3 | 10.5, 5.2, 0.5 | 1.0, 0, 0 (the fence) |
| 4 | -8.5, 6, 0.5 | -0.6, -0.4, 0 (the pool) |
| 5 | 0.5, 6, 0.5 | -2, 0, 0 (the obsidian) |
| 6 | as 1; the wall becomes air before tick 20 | |
| 7 | as 0, but a trident | |

Record (80 bytes), after the tick; repeat the last state once it is gone: `u32 scenario; u32 tick; f64 pos[3];
f64 vel[3]; f32 yaw; f32 pitch; i32 shake; u32 flags (1 in ground, 2 was in water, 4 gone); u64 random state`.

## proj_thrown.bin: 12 scenarios x 100 ticks
`projectiles.rs tick_inner`, from (0.5, 30, 0.5) with velocity (0.7, 0.4, -0.2), no owner, in this order: snowball,
experience bottle, splash potion, llama spit, small fireball, fireball, wither skull, dangerous wither skull, wind
charge, dragon fireball, firework rocket (flight 2, 0 stars, own start velocity), snowball from (-8.5, 6, 0.5) with
(-0.6, -0.4, 0) into the pool. The record of proj_arrow.bin with shake 0.

## proj_bullet.bin: 4 seeds x 200 ticks
A shulker bullet from (0.5, 8.5, 0.5), first direction up, own random `LegacyRandom::new(seed)`, target box
(12.05, 12, 6.05)..(12.95, 12.9, 6.95) that never moves. Draw the direction from that random, as vanilla does, not
from Horizon's xorshift. Record (72 bytes): `u32 seed; u32 tick; f64 pos[3]; f64 vel[3]; i32 dir; i32 steps;
u64 random state`.

## expl_blocks.bin
The blocks an explosion breaks, in the order they are handled after the shuffle, with fresh terrain each time and
the level's random `LegacyRandom::new(seed)`.

| Scenario | centre | power | fire |
|---|---|---|---|
| 0 | 0.5, 4.0612, 0.5 | 4 (TNT) | no |
| 1 | 0.5, 5.5, 0.5 | 3 (creeper) | no |
| 2 | -4.3, 6.1, 0.2 | 6 (charged creeper) | no |
| 3 | 18.9, 9.5, 0.5 | 1 (fireball) | yes |
| 4 | -9.5, 4.5, 0.5 | 5 (bed) | yes |
| 5 | 0.5, 4.5, 0.5 | 7 (wither) | no |

Seeds 1..4 each. Records (24 bytes): `u32 scenario; u32 seed; i32 x; i32 y; i32 z; u32 kind`. Kind 0 = a cell of the
blast, 1 = fire placed there. After each run one record with kind 2 and `x, y` = low and high half of the level
random's state, `z` = number of cells.

## expl_seen.bin
`seen_percent` and the damage of one explosion of power 4 at (0.5, 5.0, 0.5) on 1024 boxes: from
`LegacyRandom::new(3)`, feet `x = nextDouble() * 16 - 8`, `y = 4 + nextDouble() * 4`, `z = nextDouble() * 16 - 8`,
0.6 wide, 1.8 high, eyes 1.62. Record (72 bytes): `f64 feet[3]; f32 seen; f32 damage; f64 push[3]; u64 0; u64 0`.
