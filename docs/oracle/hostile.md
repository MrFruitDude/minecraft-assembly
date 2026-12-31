# Fixtures wanted by hostile.s

Little-endian, no header, fixed-size records, floats as raw bits. No player data needed.

## 1. host_final.bin: spawn finalisation (most useful, cheap)
Function: `mobs/finalize.rs` `Ctx::finalize`, called as in `mobs/spawning.rs` tests (`run_finalize_in`, the same test
`Level`: plains, no biome tags, `create` answers None, no free chicken, not Halloween), but with two separate randoms:
the context random is `LegacyRandom::new(seed)`, the mob's own is `LegacyRandom::new(seed + 1000)`. Group None.

Every combination of
- species: zombie, husk, drowned, zombie_villager, zombified_piglin, skeleton, stray, bogged, parched,
  wither_skeleton, creeper, spider, cave_spider, enderman, witch, silverfish, phantom, slime, magma_cube, pillager,
  vindicator, piglin, hoglin, blaze, ghast, guardian
- seed 1..64
- difficulty: `LocalDifficulty::new(2, 0, 0, 1.0)`, `new(3, 0, 0, 1.0)`, `new(3, 1_512_000, 3_600_000, 1.0)`
- reason: Natural, SpawnItemUse

Record, 128 bytes:
`u32 species (index above); u32 seed; u32 difficulty (0..2); u32 reason (0, 1);`
`u32 flags (1 baby, 2 left handed, 4 can_break_doors, 8 pick_up_loot, 16 patrol leader); i32 size (extra.size);`
`u32 item[6]` crc32 of the item id for main, off, feet, legs, chest, head, 0 = none;
`f64 follow_range; f64 knockback_resistance; f64 spawn_reinforcements; f64 max_health; f32 health; u32 n_enchantments
(sum over all slots); u64 context random state after; u64 own random state after; u32 crc32 of the infinite effect or 0; u32 0`

## 2. host_trace.bin: the scenarios of tools/test_mob_ai_parity.py
The Rust side of that harness, its scenarios unchanged: `zombie_player`, `skeleton_player`, `creeper_player`,
`spider_player` with seeds 1..4 (200 ticks each), and `skeleton_day_burn` with its seed (120 ticks). Plus one new one,
`zombie_wall`: as `zombie_player` with a stone wall x = 3, y = -60..-58, z = -3..3 between the two.

Record per tick, 128 bytes, state after the tick:
`u32 scenario (order above, 5 = zombie_wall); u32 seed; u32 tick (1..); u32 flags (1 on ground, 2 horizontal
collision, 4 aggressive, 8 has target, 16 alive, 32 using item); f64 pos[3]; f64 vel[3]; f32 yaw; f32 head yaw;
f32 pitch; f32 health; i32 swell; i32 fire ticks; i32 bow use ticks; u32 events this tick (1 hit the player,
2 arrow shot, 4 exploded, 8 path recomputed); u64 own random state after; f32 player damage this tick; u32 0; u64 0`

## 3. host_nether.bin: zoglin, breeze and shulker in the scene of 2.
As `host_trace.bin`, the same record and scene, with `zoglin`, `breeze` and `shulker` in place of the zombie, seeds 1..4, 400 ticks each
(scenarios 6, 7, 8). For the breeze the event bits are 1 shot, 2 started a long jump, 4 landed, 8 slide began, and `swell` holds the pose number.
For the shulker 1 bullet shot, 2 teleported, 4 peek changed, and `swell` holds the peek 0..100.
Records 6 to 8 of `host_final.bin`'s kind for these three as well, if it costs nothing: species 26, 27, 28.
