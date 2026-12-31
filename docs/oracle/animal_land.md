# Recordings wanted by animal_land*.s

Little-endian, no header, fixed-size records, floats as raw bits. No player data needed.

## 1. al_trace.bin: land animals, tick by tick (most useful)
The input for Horizon's `mob_ai_probe` is ready: `docs/oracle/animal_land.scn`, 88 scenes in the probe's own language, many of
them copied from `tools/test_mob_ai_parity.py`. Wanted is the probe's own output on that file, packed. No new harness.
Scenes 0 to 37 (bee, fox, panda) first. A scene that does not run is left out and named.

One record of 128 bytes per line of the output (every mob, tick 0 included):
`u32 scene (its number in the file, from 0); u32 tick; u32 mob (from 0); u32 flags (1 on ground, 2 horizontal collision,
4 removed, 8 has a path that is not done, 16 jumping, 32 target is the player, 64 target is a mob); f64 pos[3]; f64 vel[3];
f32 yaw; f32 head pitch; f32 head yaw; f32 body yaw; f32 health; i32 age (0 without); u64 own random state;
i32 bee[4] (flags, anger, ticks without nectar, flower cooldown; else 0); u32 path next; u32 path nodes`
A removed mob: position to the end 0.

And the text itself as `al_trace.txt.gz`: the names of the running goals are what finds a mistake fastest.

## 2. al_final.bin: finalize of a pack
As `aw_final.bin` in `docs/oracle/animal_water.md` (four in a row that share the group, context random `seed`, own random
`seed + 1000 + i`, Natural, seeds 1..64), species: bee, fox, panda, goat, parrot, turtle, polar_bear, mooshroom, ocelot,
armadillo, sniffer, copper_golem, sulfur_cube. Fox once more in `minecraft:snowy_taiga` as species 13.

Record, 64 bytes: `u32 species (index above); u32 seed; u32 i; u32 flags (1 left handed, 2 baby, 4 screaming goat, 8 left horn
lost, 16 right horn lost, 32 has a main hand item); i32 variant; i32 variant2; i32 variant3; i32 age; i32 size; f32 health;
f64 max health; u64 context random state after; u64 own random state after`
