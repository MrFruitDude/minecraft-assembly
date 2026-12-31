# Fixtures wanted by entmodel.s

Posed part matrices for given inputs. Output into `build/fixtures2/`, little-endian, floats as raw bits. Source: Horizon's code with the exports `entity-models.json` and `mob-data.json`. Nothing goes into the repo.

em_pose.bin and em_hand.bin exist and are compared by `test/t_entfix.s`. Where they have no case, and for em_object.bin, `test/entm_ref.py` is the reference: a second implementation written from the same Rust source by the same agent. It catches slips in the assembly, not a misread source.

## em_pose.bin
For each species and case below: `Mob` with the inputs set, then exactly what the renderer does: `State` at `partial`, `Poses` of the body model, the species' `anim`, `base_transform_at`, `part_matrix`.

Header per case, 512 bytes:
| Offset | Type | |
|---|---|---|
| 0 | char[32] | species without `minecraft:` |
| 32 | char[48] | model key as in the export (`zombie#main`) |
| 80 | f32 | partial |
| 84 | u32 | n, parts that follow |
| 88 | f64[3], f64[3] | position now, position a tick ago (the camera is at 0, 0, 0) |
| 136 | f32[6] | body yaw, head yaw, pitch, then the same three a tick ago |
| 160 | f32[4] | walk position, walk speed, walk speed a tick ago, attack progress at `partial` |
| 176 | i32[5] | age, network id, hurt ticks, death ticks, swing ticks |
| 196 | f32[3] | health, max health, height |
| 208 | u32 | 1 baby, 2 sneaking, 4 sprinting, 8 aggressive, 16 in water, 32 on ground, 64 left-handed, 128 riding, 256 sitting, 512 angry or charging, 1024 tame |
| 212 | u32[6] | item ids + 1: main hand, off hand, feet, legs, chest, head |
| 236 | i32[8] | `extra.variant`, `variant2`, `variant3`, `size`, `counter`, `counter2`, `flag`, `flag2` |
| 268 | u32 | overlay: white column 0..15, 16 = hurt |
| 272 | f32[2][24] | `m.anim.v` now and a tick ago, the first 24 slots |
| 464 | | zero |

Then n records of 96 bytes in the model's own order (children by name, parents first): `char name[28]`; `u32` 1 hidden, 2 skipped; `f32 matrix[16]`, column-major, camera-relative, blocks.

Cases, 24 per species, seeded by name and number so a rerun gives the same file: positions within 4 blocks of 0, yaws in +-180, pitch in +-90, walk speed 0..1, age 0..5000, partial 0, 0.5 and random; every fourth case hurt, every eighth dying, a third of the species that have one a baby.

In this order; the first line alone is already useful:
1. player, zombie, skeleton, creeper, spider, pig, cow, sheep, chicken, enderman, slime
2. everything in the reference that has formulas of its own: magma_cube, blaze, ghast, iron_golem, witch, ravager, villager, wolf, cat, ocelot, skeleton_horse, donkey, squid, cod, salmon, tropical_fish, pufferfish, dolphin, hoglin, zombified_piglin, vex, phantom, elder_guardian, strider, turtle, goat, polar_bear, silverfish, endermite, snow_golem, parrot, bee, rabbit, fox, panda, llama, camel, axolotl, frog, armadillo, sniffer, bat, allay, warden, breeze, creaking, copper_golem, nautilus, shulker, wither, evoker
3. **not in the reference today**: happy_ghast, sulfur_cube, pillager, vindicator, illusioner, piglin, giant, armor_stand, horse, mule, zombie_horse, tadpole; drowned (swimming) has only one hand-computed value

For species with keyframe animations give each animation once, started 0, 7 and 33 ticks ago, and name it in the bytes at 464.

## em_hand.bin
What the item in a hand is drawn with (`posed_hand` before the item's own display transform), 128 bytes: `char species[32]`; `u32 left`; `u32 item + 1`; `f32 inputs[6]` as at 136; `f32 matrix[16]`. For player (bow, crossbow, shield, trident, spyglass, horn, brush, plain), zombie, skeleton, pillager, vindicator, piglin, vex, fox, witch, copper_golem, allay.

## em_object.bin
Quads of what is not a living entity, 128 bytes each, camera at 0, 0, 0: `char type[24]`; `u32 case`; `u32 quad`; `f32 pos[4][3]`; `f32 uv[4][2]`; `u32 light`; `u32 color`; 8 bytes 0. Types: item (stacks of 1, 2, 17, 33, 49 of stick and stone), experience_orb (every size), arrow, trident, tnt (fuse 80, 9, 4), falling_block (sand, anvil), oak_boat, oak_chest_boat, bamboo_raft, minecart, tnt_minecart, end_crystal, evoker_fangs, ender_dragon, chest (single, both halves, openness 0, 0.5, 1), shulker_box.
