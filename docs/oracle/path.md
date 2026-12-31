# Fixtures wanted by path.s and aicore.s

Output: `build/fixtures2/path_states.bin`, `path_terrain.bin`, `path_cases.bin`, `ai_atan2.bin`, `ai_steps.bin`. Little-endian, no header, fixed-size records. Floats as raw bits. Most wanted first.

## 1. path_states.bin: every block state
The same three values as `mob-data.json` (`VanillaMobDataExporter.java`), in state id order, 8 bytes each:
`u8 path type (PathType ordinal of WalkNodeEvaluator.getPathTypeFromState); u8 flags; u16 0; f32 top`
flags: 1 pathfindable LAND, 2 pathfindable WATER, 4 pathfindable AIR. `top` is the exporter's collision top.
aicore.s and path.s derive these from the block class, tags, fluid and shape. Horizon's Rust reads them from the export, so **this is the only proof the derivation is right**.

## 2. path_terrain.bin: 48 random terrains
Each is 32 x 16 x 32 bytes, index `(y * 32 + z) * 32 + x`, one u8 palette index per block. World position: x - 16, y + 0, z - 16. Everything outside is air, but loaded (put chunks -2..1 around it). Level: bottom y -64, height 384, sea level 63, overworld.

Palette (index = line, defaults where no property is given):
```
0 air                          8 oak_fence            16 rail
1 stone                        9 oak_fence_gate[open=false]  17 honey_block
2 water[level=0]              10 oak_door[half=lower,open=false] 18 powder_snow
3 lava[level=0]               11 oak_door[half=upper,open=false] 19 oak_trapdoor[open=false,half=bottom]
4 stone_slab[type=bottom]     12 iron_door[half=lower,open=false] 20 cobblestone_wall
5 oak_leaves                  13 iron_door[half=upper,open=false] 21 campfire[lit=true]
6 cactus                      14 magma_block          22 sweet_berry_bush[age=3]
7 fire                        15 white_carpet         23 oak_door[half=lower,open=true]
```
Any generator with your own seed, for example: floor height per column 3 + a random walk of -1, 0, 1; stone up to it; about 12 % of the columns get one random palette block on top (doors get both halves); three pools of water and one of lava, 3 to 6 wide and 2 deep; about 40 pillars of stone 2 high. The test reads the bytes, so the generator does not have to be described.

## 3. path_cases.bin: 40 searches per terrain
`Finder::new(w, &mob, evaluator).horizontal_step_cost(h).with_random(&mut LegacyRandom::new(seed)).find(targets, max_len, reach, max_visited)` with random starts and targets inside the terrain. Mix all four evaluators evenly (walk, swim with and without breach, fly, amphibious with and without shallow), widths from 0.4, 0.6, 0.9, 1.4, 2.0 and heights 0.6, 0.9, 1.8, 2.7. Start on or in a cell the kind can stand in for two of three cases, anywhere for the rest. Random flags. `malus` all None, except `Water` = 0 for swim and amphibious, and -1 for every second fly case.

Record (1184 bytes):
```
u32 terrain; u32 kind (0 walk, 2 swim, 3 fly, 4 amphibious)
u32 flags (1 on_ground, 2 in_water, 4 can_float, 8 can_open_doors, 16 can_pass_doors, 32 can_walk_over_fences,
           64 stands_on_lava, 128 home set, 256 horizontal step cost, 512 breach, 1024 prefers shallow)
i32 reach; f32 max_len; i32 max_visited; f32 width; f32 height; f32 max_up_step; i32 max_fall_distance
f32 water_malus (NaN = None); u32 number of targets (1 or 2)
i64 seed; f64 position[3]; i32 home[3]; i32 targets[2][3]; i32 0
u32 found; u32 reached; u32 nodes; f32 dist_to_target; i32 target[3]; u32 0
i64 next_long of the random after the search
{i32 x, y, z, u32 PathType}[64]        (first 64 nodes, rest 0)
```

## 4. ai_atan2.bin: 20,000 records of 20 bytes
`f64 y; f64 x; u32 bits of trig::atan2_degrees(y, x)`; random in -100..100, plus every sign combination of 0, 1e-9, 1 and 1e6.

## 5. ai_steps.bin: goals and controls without physics
One `Mob` on terrain 0..3 (start at the highest standable cell of the middle column, on_ground, `EntityRandom::own(LegacyRandom::new(terrain + 7))`, id 2, age 0), 2,000 ticks each. Per tick, nothing else:
1. `previous = position` and the previous rotations, age += 1, `seen_cache.clear()`, game time += 1
2. targets and goals as `server_ai_step` does (its odd/even rule), then `nav_tick`, `move_control_tick`, `look_control_tick`, `jump_control_tick`
3. replacement for travel: if the path is not done, with n the next node: d = (n.x + 0.5 - pos.x, n.z + 0.5 - pos.z), l = sqrt(dx*dx + dz*dz); if l > 0.15 then pos.x += dx / l * 0.15 and pos.z += dz / l * 0.15, else pos = (n.x + 0.5, n.y, n.z + 0.5)
4. `body_rotation_tick`

The player stands still at the start position + (5, 0, 3), survival, alive, eye height 1.62, visibility 1. Daylight, normal difficulty.

| Scenario | Type | Goals (priority, goal) | Targets |
|---|---|---|---|
| 0 | cow | 0 Float, 5 Stroll::avoiding_water(1.0), 6 LookAtPlayer(6.0), 7 RandomLookAround | none |
| 1 | zombie | 2 MeleeAttack(1.0, false).zombie(), 7 Stroll::avoiding_water(1.0), 8 LookAtPlayer(8.0), 8 RandomLookAround | 2 NearestTarget::player(true) |

`do_hurt_target` may do nothing. Record (128 bytes), state after the tick:
```
u32 scenario; u32 terrain; u32 tick; u32 flags (1 jumping, 2 aggressive, 4 path not done, 8 has a target)
f64 pos[3]; f64 wanted[3] (move control)
f32 yaw, pitch, head yaw, body yaw, speed, xxa, yya, zza
i64 seed of the mob's random; u32 bit i = goal i is running; u32 the same for targets
u8 pad to 128
```

## 6. Optional: ai_animals.bin and rand_pos.bin
Sections 1 to 5 exist and all agree. These two would turn hand-worked tests into proof.
- **ai_animals.bin**: the record and the rules of section 5, 1,000 ticks on terrain 0..3 each. The player holds wheat and walks +0.05 in x per tick from tick 300. 10: a cow with 0 Float, 1 Panic(2.0), 2 Breed(1.0), 3 Tempt(1.25, wheat, false), 4 FollowParent(1.25), 5 Stroll, 6 LookAtPlayer(6.0), 7 RandomLookAround, hurt by a cactus at tick 100. 11: a skeleton with a bow: 4 BowAttack(1.0, 20, 15.0), 5 Stroll, 6 LookAtPlayer(8.0), 6 RandomLookAround, target 2 NearestTarget::player(true).
- **rand_pos.bin**: 500 draws per terrain of `default_random_pos_away(16, 7)`, the hover position, the air and water position and the swimmable position, 48 bytes each: `u32 terrain; u32 kind; u32 found; u32 0; f64 pos[3]; i64 seed afterwards`, mob seed = terrain + 7, one after the other.
