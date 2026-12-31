# World generation: features 2

Owner of `src/feat_misc.s`, `src/feat_cave.s`, `src/feat_nether.s`, `src/feat_end.s`, `test/t_feat*.s`. The framework, placement, ores and trees are in `docs/PARITY-features.md` (features core).

Source of the list: every `type` in `worldgen/feature/*.json` (261 files) and the features nested in them, in `build/pack/26.4.1.pack`.
States: **proven**: equal to Horizon's own output in the cases of the last column, and to a second version in Python that the same agent wrote from the Rust (`test/feat_model.py`) in those of the column before. Unequal ones are 0 everywhere.

**Against Horizon (29 December 2026):** `f2_math.bin`: 12,288 of 12,288 values equal. The cases (`f2_cases.bin`, final, two identical runs of the oracle): 1,247 of 1,247 equal, 68 features, 452,446 blocks, with the next random number, result, ticks, marks, loot seeds and block entities. The last command under Tests repeats it.

## Types of the core agent

`ore`, `scattered_ore`, `disk`, `spring_feature`, `simple_block`, `block_column`, `freeze_top_layer`, `tree`, `fallen_tree`, `random_selector`, `random_boolean_selector`, `simple_random_selector`, `weighted_random_selector`, `sequence`, `overlay`, `no_op`.

Kelp, seagrass, sea pickles, cactus, sugar cane, twisting vines, the hanging part of weeping vines, cave vines, dripleaf and nether vegetation are not types of their own in 26.4: they are data over `block_column`, `simple_block` and the selectors.
`fill_layer` and `replace_single_block` exist in Horizon, but no vanilla file uses them. Nobody has them.

## Types of this agent

| Type | Used by | Horizon (worldgen/) | File | State | Proof | Horizon |
|---|---|---|---|---|---|---|
| bamboo | bamboo_no_podzol, bamboo_some_podzol | bamboo.rs | feat_misc | proven | 240 cases, 3,051 blocks | 48 cases, 596 blocks |
| block_blob | forest_rock | block_blob.rs | feat_misc | proven | 120 cases, 1,547 blocks | 24 cases, 301 blocks |
| block_pile | pile_hay, _ice, _melon, _pumpkin, _snow | block_pile.rs | feat_misc | proven | 600 cases, 5,834 blocks | 60 cases, 566 blocks |
| blue_ice | blue_ice | blue_ice.rs | feat_misc | proven | 120 cases, 6,816 blocks | 12 cases, 673 blocks |
| bonus_chest | bonus_chest | bonus_chest.rs | feat_misc | proven | 120 cases, 557 blocks | 12 cases, 54 blocks |
| coral_tree, coral_claw | warm_ocean_vegetation (5 each) | vegetation.rs | feat_misc | proven | 120 cases, 3,261 blocks | 24 cases, 715 blocks |
| crevasse (new) | ice_crevasse | crevasse.rs | feat_misc | proven | 120 cases, 28,570 blocks | 27 cases, 6,461 blocks |
| huge_brown_mushroom, huge_red_mushroom | same names | vegetation.rs | feat_misc | proven | 240 cases, 12,086 blocks | 24 cases, 1,214 blocks |
| iceberg | iceberg_blue, iceberg_packed | iceberg.rs | feat_misc | proven | 240 cases, 191,640 blocks | 48 cases, 40,626 blocks |
| lake | lake_lava, sulfur_pool | cave.rs | feat_misc | proven | 480 cases, 45,241 blocks | 84 cases, 27,183 blocks |
| spike | ice_spike | spike.rs | feat_misc | proven | 120 cases, 12,881 blocks | 24 cases, 2,465 blocks |
| vines | vines | vines.rs | feat_misc | proven | 120 cases, 120 blocks | 12 cases, 12 blocks |
| void_start_platform | same name | feature.rs | feat_misc | proven | 120 cases, 8,712 blocks | 15 cases, 1,433 blocks |
| template | desert_well, sulfur_spring | structure/features.rs | feat_misc | proven | 240 cases, 77,654 blocks | 24 cases, 7,937 blocks |
| fossil | fossil_coal, fossil_diamonds | structure/features.rs | feat_cave | proven | 240 cases, 15,890 blocks | 24 cases, 1,894 blocks |
| geode | amethyst_geode | cave.rs | feat_cave | proven | 120 cases, 280,186 blocks | 24 cases, 57,938 blocks |
| monster_room | monster_room | cave.rs | feat_cave | proven | 240 cases, 38,480 blocks | 27 cases, 7,588 blocks |
| multiface_growth | glow_lichen, sculk_vein | vegetation.rs | feat_cave | proven | 480 cases, 713 blocks | 51 cases, 78 blocks |
| sculk_patch | sculk_patch_ancient_city, _deep_dark | sculk.rs | feat_cave | proven | 240 cases, 67,690 blocks | 36 cases, 9,862 blocks |
| speleothem | pointed_dripstone, sulfur_spike | speleothem.rs | feat_cave | proven | 240 cases, 821 blocks | 36 cases, 158 blocks |
| speleothem_cluster | dripstone_cluster, icicle_cluster, sulfur_spike_cluster | dripstone.rs | feat_cave | proven | 360 cases, 71,491 blocks | 48 cases, 12,514 blocks |
| large_speleothem | large_dripstone, large_icicle | dripstone.rs | feat_cave | proven | 240 cases, 22,478 blocks | 36 cases, 2,463 blocks |
| root_system | rooted_azalea_tree, rooted_sulfur_spring | root_system.rs | feat_cave | proven | 360 cases, 172,835 blocks | 40 cases, 22,960 blocks |
| underwater_magma | same name | underwater_magma.rs | feat_cave | proven | 120 cases, 582 blocks | 15 cases, 69 blocks |
| vegetation_patch | moss_patch, _bonemeal, _ceiling, pale_moss_patch, _bonemeal, clay_with_dripleaves | vegetation.rs | feat_cave | proven | 720 cases, 169,946 blocks | 130 cases, 33,094 blocks |
| waterlogged_vegetation_patch | clay_pool_with_dripleaves | vegetation.rs | feat_cave | proven | 120 cases, 84,731 blocks | 24 cases, 16,659 blocks |
| delta_feature | delta | delta.rs | feat_nether | proven | 120 cases, 872 blocks | 27 cases, 241 blocks |
| huge_fungus | crimson_fungus, warped_fungus, both _planted | fungus.rs | feat_nether | proven | 480 cases, 38,178 blocks | 72 cases, 5,847 blocks |
| netherrack_replace_blobs | basalt_blobs, blackstone_blobs | replace_blobs.rs | feat_nether | proven | 240 cases, 52,590 blocks | 24 cases, 4,424 blocks |
| random_neighbor_spread | glowstone_extra, weeping_vines | feature_graph.rs | feat_nether | proven | 240 cases, 15,806 blocks | 24 cases, 1,429 blocks |
| single_block_pillar | basalt_pillar (5) | feature_graph.rs | feat_nether | proven | 120 cases, 11,896 blocks | 12 cases, 1,172 blocks |
| projected_random_patchy_square | basalt_pillar | projected.rs | feat_nether | proven | 120 cases, 11,896 blocks | 12 cases, 1,172 blocks |
| stepped_column_cluster | small_basalt_columns, large_basalt_columns | projected.rs | feat_nether | proven | 240 cases, 59,648 blocks | 54 cases, 16,405 blocks |
| chorus_plant | chorus_plant | chorus_plant.rs | feat_end | proven | 120 cases, 3,420 blocks | 24 cases, 623 blocks |
| end_gateway | end_gateway_delayed, end_gateway_return | end_gateway.rs | feat_end | proven | 240 cases, 5,992 blocks | 6 cases, 156 blocks |
| end_island | end_island | feature.rs | feat_end | proven | 120 cases, 35,290 blocks | 12 cases, 3,274 blocks |
| end_platform | end_platform | feature.rs | feat_end | proven | 120 cases, 3,690 blocks | 3 cases, 95 blocks |
| end_podium | end_podium_active, _inactive | end_podium.rs | feat_end | proven | 240 cases, 15,308 blocks | 6 cases, 365 blocks |
| end_spike | end_spike | end_spike.rs | feat_end | proven | 120 cases, 421,254 blocks | 40 cases, 162,660 blocks |

Totals of the last full run (final build): 8,880 cases, 1,987,757 changed blocks, 0 unequal. The next random number, the result, block and fluid ticks, block entities (with loot seeds) and marks for post-processing are equal too.

What this does not cover:
- The tree of `rooted_azalea_tree` belongs to the core agent and is not in the Python version, so its blocks are compared only with Horizon's 28 cases of the feature (all equal). Its root column and hanging roots are compared (113 cases, 28,915 blocks); there the random number after the tree is taken from the recorded result.
- Rare paths. Of 9 deliberate errors in the Python version, 5 were caught. Not caught: a chorus limit of 7 blocks instead of 8 (branches end at depth 4, so neither seems reachable), a position set growing one entry too early (no patch ends on that size; seven of the sets in `test/feat_pset.py` do), a dry upper half of small dripleaf in water, and a merged spike tip in a template.
- Placement in real terrain: the cases stand in made-up columns (`runs` in test/feat_cases.py). Whole chunks: `docs/PARITY-worldgen.md` for the overworld, `docs/PARITY-netherend.md` for the Nether and the End.

## Tests

From the project root; the player's data has to be in `build/pack`.

```
python3 -I test/feat_cases.py make 120      # 8,880 cases into build/t_feat/ (28 MB with the output)
sh test/t_feat.sh t_feat_cases && build/t_feat/t_feat_cases own
python3 -I test/feat_cases.py show          # per feature: cases, changed blocks, longest time
uv run --no-project --with numpy python3 test/feat_model.py ['moss*' ...] [-v]     # the comparison; split it by name to run parts side by side
python3 -I test/feat_pset.py; sh test/t_feat.sh t_feat && build/t_feat/t_feat      # sin, cos, pow; order of position sets
build/t_feat/t_feat_cases && python3 -I test/feat_cases.py cmp                     # against Horizon; F2=path/f2_ for another folder
```

Two runs give the same results. Longest medians on an M4 Max under load: geode 0.31 ms, sculk patch 0.23 ms, iceberg 0.08 ms, sulfur spring 0.07 ms, all others under 0.05 ms.

## Wiring

- `_tpl_make` has to run before `_dc_make`: templates and fossils look up their structure templates while they are compiled. The desert well uses the pack's processor list `minecraft:desert_well/suspicious_sand#processors`.
- `src/inc/feat2.inc` holds the macros the four files share.
- `_f2_spikes` gives the ten spikes of a world seed; the dragon fight needs the same list.
- A gateway without an exit makes no entry in the list below; its block entity is empty.

## Exact arithmetic

- `jmath::pow(v, 2)` is `v * v` (the special case in the `libm` crate). Only `large_speleothem` needs the general `pow` (exponents 4/3 and 2/3); its log is `_rng_log`.
- `jmath::sin/cos` on aarch64 are fdlibm's with fused multiply-adds, not the 65536-entry table of `_jm_sin/_jm_cos` and not the system's.
- The random of all features is `WorldgenRandom<XoroshiroRandom>`.
- `generation().height` is the generator's height, not the dimension's.

## Block entities and entities the wiring has to create

| From | What |
|---|---|
| monster_room | chests with loot table `chests/simple_dungeon` and seed; spawner with one of skeleton, zombie, zombie, spider |
| bonus_chest | chest with loot table `chests/spawn_bonus_chest` and seed |
| template (desert_well) | suspicious sand with loot table `archaeology/desert_well` and seed |
| end_gateway | gateway with exit position and exact flag, or without exit (delayed) |
| end_spike | end crystal (an entity) with yaw, beam target, invulnerable |

The loot seed is drawn from the feature's random only if the block really placed there is in the exported list `loot_containers`. Suspicious sand is not in it: its seed comes from the processor rule's own random at the block's position.
