# Fixtures wanted by animal_water*.s

Little-endian, no header, fixed-size records, floats as raw bits. No player data needed.

## 1. aw_trace.bin: one water or air animal, tick by tick (most useful)
The harness of `host_trace.bin` (`tools/oracle2/src/client/host.rs`): same flat world, same `Mob::new(100_000, ..)`,
`persistent`, `m.random.set_seed(seed)`, same tick order, level random `TestLevel::new(0)`. No finalize. New in the
world, no fluid ticks:
- `stone` x -9..9, z -9..9, y -60..-55, and inside it
- `water[level=0]` x -8..8, z -8..8, y -60..-55

"Far" = the player 5000 blocks east, as in scenario 4 there.

| Scenario | Species | Start | Player | Ticks |
|---|---|---|---|---|
| 0 | tropical_fish | 0.5, -57.5, 0.5 | far | 300 |
| 1 | tropical_fish | 12.5, -60, 0.5 (on the grass) | far | 60 |
| 2 | pufferfish | 0.5, -57.5, 0.5 | 1.5, -58, 0.5 | 300 |
| 3 | glow_squid | 0.5, -57.5, 0.5 | far | 300 |
| 4 | glow_squid | 12.5, -60, 0.5 | far | 60 |
| 5 | cod | 0.5, -57.5, 0.5 | 6.5, -58, 0.5 | 300 |
| 6 | axolotl | 0.5, -57.5, 0.5 | far | 400 |
| 7 | axolotl | 12.5, -60, 0.5 | far | 400 |
| 8 | tadpole | 0.5, -57.5, 0.5 | far | 400 |
| 9 | dolphin | 0.5, -57.5, 0.5 | far | 400 |
| 10 | frog | 12.5, -60, 0.5 | far | 400 |
| 11 | allay | 12.5, -58, 0.5 | far | 400 |
| 12 | nautilus | 0.5, -57.5, 0.5 | far | 400 |
| 13 | zombie_nautilus | 0.5, -57.5, 0.5 | far | 400 |
| 14 | happy_ghast | 12.5, -50, 0.5 | far | 400 |
| 15 | happy_ghast, age -24000 | 12.5, -50, 0.5 | far | 400 |

Seeds 1 and 2 of each. Scenarios 0 to 5 first; if a later one does not run in the harness, leave it out and say so.

Record per tick, 128 bytes, state after the tick:
`u32 scenario; u32 seed; u32 tick (1..); u32 flags (1 on ground, 2 horizontal collision, 4 in water, 8 has path,
16 alive, 32 baby); f64 pos[3]; f64 vel[3]; f32 yaw; f32 body yaw; f32 head yaw; f32 pitch; f32 health; i32 air;`
`i32 own[4]; u64 own random state; u64 level random state`
own: puffer state, inflate, deflate, 0; squids tentacle movement, tentacle speed, rotate speed, x body rotation (f32
bits); all others 0. Then 8 zero bytes.

## 2. aw_final.bin: finalize of a pack
As `host_final.bin` 1. (context random `seed`, own random `seed + 1000`), but four animals in a row that share the
group, each a new mob with own random `seed + 1000 + i`; reason Natural; seeds 1..64; species: tropical_fish,
pufferfish, glow_squid, cod, salmon, axolotl, dolphin, frog, tadpole, nautilus, zombie_nautilus, happy_ghast, allay.
Goes on after a "lone" tropical fish too.

Record, 48 bytes: `u32 species (index above); u32 seed; u32 i; u32 flags (1 left handed, 2 lone, 4 has a leader);
i32 variant; i32 variant2; i32 variant3; i32 age; f64 follow range base value or modifier amount; u64 context random
state after`
