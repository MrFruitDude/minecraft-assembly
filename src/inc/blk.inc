; Shared by blockplace.s, blocktick.s, fluidtick.s and redstone.s: names, the behaviour context and the macros
; block handlers are written with. Nobody else needs it. See docs/PARITY-blocks.md.
.ifndef BLK_INC
.set BLK_INC, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

; ---------------------------------------------------------------- name lists
; Every list is a macro calling \op prefix, names... so it can make numbers here and strings in blockplace.s.
.macro ELIST pfx, names:vararg
.irp n, \names
.set \pfx\()_\n, ecnt
.set ecnt, ecnt+1
.endr
.endm
.macro SLIST pfx, names:vararg
.irp n, \names
    .asciz "\n"
.endr
.endm

; Vanilla block classes without the "Block" suffix (reference: level/classes.rs)
.macro BLK_CLASSES op
\op C, Block, Air, AmethystCluster, Anvil, AttachedStem, Azalea, BambooSapling, BambooStalk, AbstractBanner, Banner
\op C, WallBanner, Barrel, BaseCoralPlantType, BaseCoralPlant, BaseCoralFan, BaseCoralWallFan, CoralPlant, CoralFan
\op C, CoralWallFan, Coral, BaseEntity, BaseFire, Fire, SoulFire, BasePressurePlate, PressurePlate, WeightedPressurePlate
\op C, BaseRail, Rail, PoweredRail, DetectorRail, BaseTorch, Torch, WallTorch, RedstoneTorch, RedstoneWallTorch
\op C, AbstractBed, Bed, StrawBed, Beehive, Beetroot, Bell, BigDripleaf, BigDripleafStem, BonemealableFeaturePlacer
\op C, BubbleColumn, BuddingAmethyst, Bush, Button, Cactus, CactusFlower, Cake, Campfire, AbstractCandle, Candle
\op C, CandleCake, Carpet, WoolCarpet, MossyCarpet, Carrot, CarvedPumpkin, AbstractCauldron, Cauldron, LavaCauldron
\op C, LayeredCauldron, GrowingPlant, GrowingPlantHead, GrowingPlantBody, CaveVines, CaveVinesPlant, Kelp, KelpPlant
\op C, TwistingVines, TwistingVinesPlant, WeepingVines, WeepingVinesPlant, Sign, StandingSign, WallSign
\op C, CeilingHangingSign, WallHangingSign, RotatedPillar, Chain, AbstractChest, Chest, TrappedChest, CopperChest
\op C, EnderChest, ChiseledBookShelf, ChorusFlower, ChorusPlant, Pipe, Cocoa, Falling, ColoredFalling, Sand
\op C, ConcretePowder, DragonEgg, Comparator, Repeater, Diode, Composter, CopperBulb, Crafter, CraftingTable
\op C, CreakingHeart, Crop, CrossCollision, DaylightDetector, DecoratedPot, Directional, Dispenser, Dropper, Door
\op C, DoublePlant, DriedGhast, DropExperience, DryVegetation, ShortDryGrass, TallDryGrass, EndPortalFrame, Rod, EndRod
\op C, LightningRod, Flower, Eyeblossom, WitherRose, FaceAttachedHorizontalDirectional, Farmland, Fence, FenceGate
\op C, FireflyBush, FlowerBed, FlowerPot, Frogspawn, Ice, FrostedIce, BrittleIce, AbstractFurnace, GlazedTerracotta
\op C, Multiface, MultifaceSpreadeable, GlowLichen, SculkVein, Snowy, SpreadingSnowy, Grass, Mycelium, Grindstone
\op C, HalfTransparent, HangingMoss, HangingRoots, Hay, Hopper, HorizontalDirectional, HugeMushroom, Infested
\op C, InfestedRotatedPillar, IronBars, StainedGlassPane, Jukebox, Ladder, Lantern, LeafLitter, Leaves, MangroveLeaves
\op C, Lectern, Lever, Light, LilyPad, Liquid, Loom, Magma, MangrovePropagule, MangroveRoots, MovingPiston, Mud
\op C, Mushroom, NetherFungus, NetherPortal, NetherRoots, NetherSprouts, NetherWart, Note, Nylium, Observer, Path
\op C, AbstractSkull, Skull, WallSkull, PistonBase, PistonHead, PitcherCrop, Speleothem, PointedDripstone, SulfurSpike
\op C, Potato, PowderSnow, Powered, Pumpkin, RedStoneOre, RedstoneLamp, RedstoneWire, RespawnAnchor, RootedDirt
\op C, Sapling, Scaffolding, SculkSensor, CalibratedSculkSensor, SculkShrieker, SeaPickle, Seagrass, Shelf
\op C, ShelfMushroom, ShulkerBox, Slab, SmallDripleaf, SnifferEgg, SnowLayer, SoulSand, Sponge, WetSponge, SporeBlossom
\op C, Stair, Stem, Stonecutter, SugarCane, SweetBerryBush, TallFlower, TallGrass, TallSeagrass, Target, Tnt
\op C, TorchflowerCrop, TrapDoor, TripWire, TripWireHook, TurtleEgg, Vegetation, Vine, Wall, WaterloggedTransparent
\op C, WeatheringCopperFull, Web, CopperGolemStatue, Beacon, BrewingStand, Brushable, Conduit, EnchantingTable
\op C, EndGateway, EndPortal, Spawner, TrialSpawner, Vault, Barrier, StructureVoid, Command, Structure, Jigsaw, Test
\op C, TestInstance, SmithingTable, CartographyTable, Netherrack, Sculk, SculkCatalyst, PotentSulfur, Honey, Slime
\op C, HeavyCore, CryingObsidian, Icicle, AbstractCrystalCluster, Transparent, StainedGlass, TintedGlass
\op C, WeatheringCopperGrate, WeatheringCopperBars
.endm
; Every block state property
.macro BLK_KEYS op
\op K, waterlogged, facing, half, shape, open, powered, hinge, in_wall, axis, age, level, layers, snowy, north, south
\op K, east, west, up, down, distance, persistent, moisture, face, lit, power, delay, locked, mode, triggered, extended
\op K, type, part, occupied, hanging, attached, candles, pickles, eggs, hatch, note, instrument, bites, rotation, stage
\op K, leaves, bottom, drag, tilt, attachment, vertical_direction, thickness, berries, flower_amount, segment_amount
\op K, charges, eye, has_bottle_0, has_bottle_1, has_bottle_2, disarmed, inverted, enabled, conditional, short, unstable
\op K, tip, honey_level, bloom, natural, creaking_heart_state, cracked, has_book, has_record, playlist_mode, signal_fire
\op K, orientation, crafting, side_chain, slot_0_occupied, slot_1_occupied, slot_2_occupied, slot_3_occupied
\op K, slot_4_occupied, slot_5_occupied, copper_golem_pose, sculk_sensor_phase, shrieking, can_summon
\op K, potent_sulfur_state, dusted, hydration, ominous, trial_spawner_state, vault_state
.endm
; Blocks vanilla names in code (reference: level/data.rs named_blocks)
.macro BLK_NAMED op
\op N, air, cave_air, void_air, water, lava, stone, cobblestone, obsidian, basalt, soul_soil, wither_skeleton_skull
\op N, wither_skeleton_wall_skull, blue_ice, ice, frosted_ice, brittle_ice, snow, snow_block, powder_snow, dirt
\op N, grass_block, mycelium, podzol, farmland, dirt_path, mud, clay, sponge, wet_sponge, fire, soul_fire, redstone_wire
\op N, comparator, repeater, redstone_torch, redstone_wall_torch, redstone_block, redstone_lamp, observer, piston
\op N, sticky_piston, piston_head, moving_piston, tnt, magma_block, soul_sand, bubble_column, kelp, kelp_plant, seagrass
\op N, tall_seagrass, cactus, cactus_flower, sugar_cane, bamboo, bamboo_sapling, scaffolding, melon, pumpkin
\op N, carved_pumpkin, jack_o_lantern, barrier, cake, flower_pot, cauldron, water_cauldron, lava_cauldron
\op N, powder_snow_cauldron, dragon_egg, tripwire, tripwire_hook, slime_block, honey_block, hopper, note_block
\op N, chorus_plant, chorus_flower, end_stone, vine, lily_pad, small_dripleaf, big_dripleaf, big_dripleaf_stem
\op N, pointed_dripstone, ladder, sweet_berry_bush, torchflower, pitcher_plant, pitcher_crop, short_grass, tall_grass
\op N, fern, large_fern, dead_bush, netherrack, soul_campfire, campfire, light, sculk_sensor, calibrated_sculk_sensor
\op N, sculk_shrieker, sculk_catalyst, sculk, sculk_vein, lectern, target, daylight_detector, lever, beehive, bee_nest
\op N, composter, respawn_anchor, end_portal_frame, crafter, glow_lichen, hanging_roots, mangrove_roots, nether_portal
\op N, chain_command_block, command_block, repeating_command_block, frogspawn, turtle_egg, sniffer_egg, sea_pickle, coarse_dirt, rooted_dirt, crimson_nylium
\op N, warped_nylium, hay_block, wall_torch, packed_ice, bedrock, budding_amethyst, small_amethyst_bud
\op N, medium_amethyst_bud, large_amethyst_bud, amethyst_cluster, red_sand, packed_mud, muddy_mangrove_roots
\op N, brown_mushroom, red_mushroom, wheat, moss_block, pale_moss_block, open_eyeblossom, closed_eyeblossom
\op N, potted_open_eyeblossom, potted_closed_eyeblossom, tall_dry_grass, short_dry_grass, mangrove_propagule, structure_void
.endm
; Block tags (reference: level/data.rs tags and the hot tags of level/mod.rs)
.macro BLK_TAGS op
\op T, leaves, logs, prevents_nearby_leaf_decay, walls, fences, wooden_fences, fence_gates, stairs, slabs, doors
\op T, trapdoors, rails, beds, wall_post_override, wall_side_shape_override, replaceable, dirt, sand, ice, snow
\op T, soul_fire_base_blocks, washed_away_by_fluids, blocks_fluid_flow, blocks_motion, unstable_bottom_center
\op T, cannot_support_snow_layer, support_override_snow_layer, maintains_farmland, supports_vegetation, supports_crops
\op T, supports_cactus, supports_sugar_cane, supports_sugar_cane_adjacently, supports_bamboo, supports_cocoa
\op T, supports_azalea, supports_dry_vegetation, supports_nether_sprouts, supports_nether_wart, supports_wither_rose
\op T, supports_lily_pad, supports_frogspawn, supports_big_dripleaf, supports_small_dripleaf
\op T, supports_mangrove_propagule, supports_hanging_mangrove_propagule, supports_chorus_plant, supports_chorus_flower
\op T, support_override_cactus_flower, cannot_support_seagrass, cannot_support_kelp
\op T, overrides_mushroom_light_requirement, enables_bubble_column_push_up, enables_bubble_column_drag_down
\op T, shulker_boxes, pale_oak_logs, convertible_to_mud, grows_crops, candles, candle_cakes, campfires, buttons
\op T, pressure_plates, wool, crops, small_flowers, flowers, saplings, anvil, lanterns, climbable, nylium
\op T, mushroom_grow_block, copper, copper_chests, copper_golem_statues, jukebox_containers, fire
\op T, blocks_lava_fire_spread, all_hanging_signs, wall_hanging_signs, speleothems
\op T, causes_continuous_geyser_eruptions, causes_periodic_geyser_eruptions, infiniburn_overworld, infiniburn_nether
\op T, infiniburn_end, nether_portal_frame, sniffer_egg_hatch_boost, melts_icicle_above, wooden_shelves
\op T, wall_corals, underwater_bonemeals, coral_blocks, turns_into_farmland, turns_into_dirt_path, invalid_spawn_inside
\op T, dampens_vibrations, occludes_vibration_signals, vibration_resonators, sculk_replaceable, sculk_growth_inhibitors
.endm
; Fluid tags
.macro BLK_FTAGS op
\op FT, water, lava, supports_frogspawn, supports_lily_pad, supports_sugar_cane_adjacently, bubble_column_can_occupy
.endm
; Items named in code
.macro BLK_ITEMS op
\op I, bone_meal, glowstone, honeycomb, flint_and_steel, fire_charge, bucket, water_bucket, lava_bucket
\op I, powder_snow_bucket, cod_bucket, salmon_bucket, pufferfish_bucket, tropical_fish_bucket, axolotl_bucket
\op I, tadpole_bucket, sulfur_cube_bucket, shears
.endm

; Sound events named in code: \op id, text
.macro BLK_SOUNDS op
\op block_barrel_close, "block.barrel.close"
\op block_barrel_open, "block.barrel.open"
\op block_bell_use, "block.bell.use"
\op block_big_dripleaf_tilt_down, "block.big_dripleaf.tilt_down"
\op block_big_dripleaf_tilt_up, "block.big_dripleaf.tilt_up"
\op block_brittle_ice_crack, "block.brittle_ice.crack"
\op block_cake_add_candle, "block.cake.add_candle"
\op block_candle_extinguish, "block.candle.extinguish"
\op block_cave_vines_pick_berries, "block.cave_vines.pick_berries"
\op block_comparator_click, "block.comparator.click"
\op block_composter_empty, "block.composter.empty"
\op block_composter_fill, "block.composter.fill"
\op block_composter_fill_success, "block.composter.fill_success"
\op block_composter_ready, "block.composter.ready"
\op block_copper_bulb_turn_off, "block.copper_bulb.turn_off"
\op block_copper_bulb_turn_on, "block.copper_bulb.turn_on"
\op block_dried_ghast_place, "block.dried_ghast.place"
\op block_dried_ghast_place_in_water, "block.dried_ghast.place_in_water"
\op block_fire_extinguish, "block.fire.extinguish"
\op block_lever_click, "block.lever.click"
\op block_piston_contract, "block.piston.contract"
\op block_piston_extend, "block.piston.extend"
\op block_potent_sulfur_geyser_continuous_eruption, "block.potent_sulfur.geyser_continuous_eruption"
\op block_potent_sulfur_geyser_eruption, "block.potent_sulfur.geyser_eruption"
\op block_respawn_anchor_charge, "block.respawn_anchor.charge"
\op block_sculk_spread, "block.sculk.spread"
\op block_sculk_catalyst_bloom, "block.sculk_catalyst.bloom"
\op block_amethyst_block_resonate, "block.amethyst_block.resonate"
\op entity_warden_nearby_close, "entity.warden.nearby_close"
\op entity_warden_nearby_closer, "entity.warden.nearby_closer"
\op entity_warden_nearby_closest, "entity.warden.nearby_closest"
\op entity_warden_listening_angry, "entity.warden.listening_angry"
\op entity_warden_agitated, "entity.warden.agitated"
\op block_sculk_sensor_clicking, "block.sculk_sensor.clicking"
\op block_sculk_sensor_clicking_stop, "block.sculk_sensor.clicking_stop"
\op block_shelf_activate, "block.shelf.activate"
\op block_shelf_deactivate, "block.shelf.deactivate"
\op block_sweet_berry_bush_pick_berries, "block.sweet_berry_bush.pick_berries"
\op block_tripwire_attach, "block.tripwire.attach"
\op block_tripwire_click_off, "block.tripwire.click_off"
\op block_tripwire_click_on, "block.tripwire.click_on"
\op block_tripwire_detach, "block.tripwire.detach"
\op entity_generic_extinguish_fire, "entity.generic.extinguish_fire"
\op entity_tnt_primed, "entity.tnt.primed"
\op block_eyeblossom_open_long, "block.eyeblossom.open_long"
\op block_eyeblossom_open, "block.eyeblossom.open"
\op block_eyeblossom_close_long, "block.eyeblossom.close_long"
\op block_eyeblossom_close, "block.eyeblossom.close"
\op block_dried_ghast_transition, "block.dried_ghast.transition"
\op block_sniffer_egg_crack, "block.sniffer_egg.crack"
\op block_sniffer_egg_hatch, "block.sniffer_egg.hatch"
\op entity_turtle_egg_crack, "entity.turtle.egg_crack"
\op entity_turtle_egg_hatch, "entity.turtle.egg_hatch"
\op entity_turtle_egg_break, "entity.turtle.egg_break"
\op block_sponge_absorb, "block.sponge.absorb"
\op block_wet_sponge_dries, "block.wet_sponge.dries"
\op item_bucket_empty, "item.bucket.empty"
\op item_bucket_empty_lava, "item.bucket.empty_lava"
\op item_bucket_fill, "item.bucket.fill"
\op item_bucket_fill_lava, "item.bucket.fill_lava"
\op item_bucket_fill_powder_snow, "item.bucket.fill_powder_snow"
\op item_bucket_empty_powder_snow, "item.bucket.empty_powder_snow"
\op item_bucket_empty_fish, "item.bucket.empty_fish"
\op item_bucket_empty_axolotl, "item.bucket.empty_axolotl"
\op item_bucket_empty_tadpole, "item.bucket.empty_tadpole"
\op item_bucket_empty_sulfur_cube, "item.bucket.empty_sulfur_cube"
\op item_axe_strip, "item.axe.strip"
\op item_axe_scrape, "item.axe.scrape"
\op item_axe_wax_off, "item.axe.wax_off"
\op item_hoe_till, "item.hoe.till"
\op item_shovel_flatten, "item.shovel.flatten"
\op item_honeycomb_wax_on, "item.honeycomb.wax_on"
\op block_growing_plant_crop, "block.growing_plant.crop"
\op item_flintandsteel_use, "item.flintandsteel.use"
\op item_firecharge_use, "item.firecharge.use"
\op entity_copper_golem_become_statue, "entity.copper_golem_become_statue"
\op note_harp, "block.note_block.harp"
\op note_basedrum, "block.note_block.basedrum"
\op note_snare, "block.note_block.snare"
\op note_hat, "block.note_block.hat"
\op note_bass, "block.note_block.bass"
\op note_flute, "block.note_block.flute"
\op note_bell, "block.note_block.bell"
\op note_guitar, "block.note_block.guitar"
\op note_chime, "block.note_block.chime"
\op note_xylophone, "block.note_block.xylophone"
\op note_iron_xylophone, "block.note_block.iron_xylophone"
\op note_cow_bell, "block.note_block.cow_bell"
\op note_didgeridoo, "block.note_block.didgeridoo"
\op note_bit, "block.note_block.bit"
\op note_banjo, "block.note_block.banjo"
\op note_pling, "block.note_block.pling"
\op note_trumpet, "block.note_block.trumpet"
\op note_trumpet_exposed, "block.note_block.trumpet_exposed"
\op note_trumpet_oxidized, "block.note_block.trumpet_oxidized"
\op note_trumpet_weathered, "block.note_block.trumpet_weathered"
\op note_zombie, "block.note_block.imitate.zombie"
\op note_skeleton, "block.note_block.imitate.skeleton"
\op note_creeper, "block.note_block.imitate.creeper"
\op note_ender_dragon, "block.note_block.imitate.ender_dragon"
\op note_wither_skeleton, "block.note_block.imitate.wither_skeleton"
\op note_piglin, "block.note_block.imitate.piglin"
.endm
.macro SNDE id, text
.set SND_\id, ecnt
.set ecnt, ecnt+1
.endm
.macro SNDS id, text
    .asciz "\text"
.endm
.set ecnt, 0
BLK_SOUNDS SNDE
.set NSND, ecnt

.set ecnt, 0
BLK_CLASSES ELIST
.set NC, ecnt
.set ecnt, 0
BLK_KEYS ELIST
.set NK, ecnt
.set ecnt, 0
BLK_NAMED ELIST
.set NN, ecnt
.set ecnt, 0
BLK_TAGS ELIST
.set NT, ecnt
.set ecnt, 0
BLK_FTAGS ELIST
.set NFT, ecnt
.set ecnt, 0
BLK_ITEMS ELIST
.set NIT, ecnt

; Methods a class can have. Arguments after x0 = P (packed position), w1 = state:
.set ecnt, 0
ELIST M, SURVIVE    ; -> 1 canSurvive
ELIST M, MAYPLACE   ; x0 = P of the ground, w2 ground state -> 1 mayPlaceOn
ELIST M, SHAPE      ; w2 dir, x3 neighbour P, w4 neighbour state -> state (updateShape)
ELIST M, REPLACE    ; x2 PC* -> 1 canBeReplaced
ELIST M, PLACE      ; x0 = PC*, w1 = default state -> state or -1 (getStateForPlacement)
ELIST M, ONPLACE    ; w2 old state, w3 moved
ELIST M, REMOVED    ; w2 moved (affectNeighborsAfterRemoval)
ELIST M, NEIGHBOR   ; w2 source block, w3 moved (neighborChanged)
ELIST M, TICK
ELIST M, RANDOM
ELIST M, SIGNAL     ; w2 dir -> 0..15 (getSignal)
ELIST M, DIRECT     ; w2 dir -> 0..15 (getDirectSignal)
ELIST M, ANALOG     ; w2 dir -> 0..15 (getAnalogOutputSignal)
ELIST M, SETPLACED  ; x2 PC* or 0 (setPlacedBy)
ELIST M, EVENT      ; w2 a, w3 b -> 1 handled (triggerEvent)
ELIST M, USE        ; x2 UC* -> USE_ result (useWithoutItem)
ELIST M, USEITEM    ; x2 UC* -> USE_ result, 0 = try with an empty hand (useItemOn)
ELIST M, BMVALID    ; -> 1 isValidBonemealTarget
ELIST M, BONEMEAL   ; performBonemeal
.set NM, ecnt

; ---------------------------------------------------------------- canonical property values
; true 1, false 0; directions D0 U1 N2 S3 W4 E5; numbers as they are; x 0, y 1, z 2; other words by their
; place in the value list (printed by tools from the pack):
.set HALF_UPPER, 0
.set HALF_LOWER, 1
.set HALF_TOP, 0
.set HALF_BOTTOM, 1
.set SLAB_TOP, 0
.set SLAB_BOTTOM, 1
.set SLAB_DOUBLE, 2
.set CHEST_SINGLE, 0
.set CHEST_LEFT, 1
.set CHEST_RIGHT, 2
.set HINGE_LEFT, 0
.set HINGE_RIGHT, 1
.set FACE_FLOOR, 0
.set FACE_WALL, 1
.set FACE_CEILING, 2
.set PART_HEAD, 0
.set PART_FOOT, 1
.set WIRE_UP, 0
.set WIRE_SIDE, 1
.set WIRE_NONE, 2
.set WALL_NONE, 0
.set WALL_LOW, 1
.set WALL_TALL, 2
.set STAIR_STRAIGHT, 0
.set STAIR_INNER_LEFT, 1
.set STAIR_INNER_RIGHT, 2
.set STAIR_OUTER_LEFT, 3
.set STAIR_OUTER_RIGHT, 4
.set BELL_FLOOR, 0
.set BELL_CEILING, 1
.set BELL_SINGLE, 2
.set BELL_DOUBLE, 3
.set THICK_MERGE, 0
.set THICK_TIP, 1
.set THICK_FRUSTUM, 2
.set THICK_MIDDLE, 3
.set THICK_BASE, 4
.set HEART_UPROOTED, 0
.set HEART_DORMANT, 1
.set HEART_AWAKE, 2
.set SULFUR_DRY, 0
.set SULFUR_WET, 1
.set SULFUR_DORMANT, 2
.set SULFUR_ERUPTING, 3
.set SULFUR_CONTINUOUS, 4
.set LEAVES_NONE, 0
.set LEAVES_SMALL, 1
.set LEAVES_LARGE, 2
.set RAIL_NS, 0
.set RAIL_EW, 1
.set RAIL_ASC_E, 2
.set RAIL_ASC_W, 3
.set RAIL_ASC_N, 4
.set RAIL_ASC_S, 5
.set RAIL_SE, 6
.set RAIL_SW, 7
.set RAIL_NW, 8
.set RAIL_NE, 9
.set MODE_COMPARE, 0
.set MODE_SUBTRACT, 1
.set TILT_NONE, 0
.set TILT_UNSTABLE, 1
.set TILT_PARTIAL, 2
.set TILT_FULL, 3
.set PHASE_INACTIVE, 0
.set PHASE_ACTIVE, 1
.set PHASE_COOLDOWN, 2
.set SIDE_UNCONNECTED, 0
.set SIDE_RIGHT, 1
.set SIDE_CENTER, 2
.set SIDE_LEFT, 3
.set PISTON_NORMAL, 0
.set PISTON_STICKY, 1

.set DD, 0
.set DU, 1
.set DN, 2
.set DS, 3
.set DW, 4
.set DE, 5

; ---------------------------------------------------------------- BX: the context, x28 in every handler
.set MAXB, 1536                 ; blocks
.set TAGW, MAXB/8               ; bytes per block set
.set MAXCLS, 384
.set ISAW, 40                   ; bytes per class set
.set BX_DELTA, 0        ; i64[6] packed position step by direction
.set BX_CW, 48          ; u8[8] clockwise by direction
.set BX_CCW, 56         ; u8[8]
.set BX_FROM2D, 64      ; u8[8] S W N E
.set BX_TO2D, 72        ; i8[8] by direction, -1 vertical
.set BX_LVL, 80
.set BX_ST, 88          ; ST base
.set BX_BK, 96          ; BK base
.set BX_PTAB, 104       ; [block][key] {u16 stride, u8 values, u8 list}
.set BX_I2C, 112        ; [list][32] value index -> canonical
.set BX_C2I, 120        ; [list][32] canonical -> value index, 0xff none
.set BX_BCLS, 128       ; u16 class by block
.set BX_ISA, 136        ; [class][ISAW] C_ bits
.set BX_BEH, 144        ; behaviour records by block (section 28), 48 bytes
.set BX_SIG, 152        ; {u32 weak, u32 strong} by state
.set BX_ITB, 160        ; item bindings, 8 bytes
.set BX_PAR, 168        ; class records {name, i32 parent}
.set BX_SHF, 176        ; shape facts {u8 full faces, u8 non-empty faces, u8 wall cover, u8 bounds}
.set BX_TAGB, 184       ; [T_][TAGW] block bits
.set BX_SH, 192         ; SH base
.set BX_BOX, 200        ; box base
.set BX_BSTR, 208       ; section 28 string pool
.set BX_NST, 216        ; u32 states
.set BX_NB, 220         ; u32 blocks
.set BX_NI, 224         ; u32 items
.set BX_AIRST, 228      ; u32 default state of air
.set BX_READY, 232      ; u32
.set BX_CNT, 236        ; u32 updates since the outermost one began (updater count)
.set BX_NSTK, 240       ; u32 update stack
.set BX_NADD, 244       ; u32 updates added while one runs
.set BX_STK, 248        ; stack base
.set BX_ADD, 256        ; added base
.set BX_WIRESIG, 264    ; u32 1 = redstone wire gives signals (RedStoneWireBlock.shouldSignal)
.set BX_COMPAN, 272     ; i64 position of a second half being placed, for hooks
.set BX_GEN, 280        ; 0, or a table of functions for a private copy of _bx on a worker (world generation): reads and
                        ; ticks go there. +0 get(x0 P) -> w0 state, +8 loaded(x0 P) -> w0, +16 light(x0 P) -> w0 sky<<4 |
                        ; block, +24 tick(x0 P, w1 block, w2 delay), +32 ftick(x0 P, w1 fluid, w2 delay). They keep x28
.set BX_HT, 288         ; pointer per method to its table by class
.set BX_NBL, BX_HT+8*NM ; u16 block id by N_
.set BX_FTM, BX_NBL+2*NN; u8 mask by FT_: 1 water, 2 flowing water, 4 lava, 8 flowing lava
.set BX_SIZE, (BX_FTM+NFT+63)&~63

; Behaviour record (tools/pack/behave.py)
.set BH_CLASS, 0        ; u16
.set BH_IFACE, 2        ; u16 IF_*
.set BH_LINK, 4         ; u16 +1
.set BH_LINK2, 6        ; u16 +1
.set BH_SUP, 8          ; u32 tag name
.set BH_SUP2, 12
.set BH_FLAGS, 16       ; u8 BF_*
.set BH_WAGE, 17        ; u8 copper age
.set BH_SNDON, 18       ; u16 +1
.set BH_SNDOFF, 20      ; u16 +1
.set BH_PRESS, 24       ; i32
.set BH_MAXW, 28        ; i32
.set BH_FEATURE, 32     ; u32 name
.set BH_GROWP, 36       ; f64, unaligned
.set BH_SIZE, 48
.set BI_WATERLOG, 0
.set BI_CONTAINER, 1
.set BI_PICKUP, 2
.set BI_BONEMEAL, 3
.set BI_FALLABLE, 4
.set BI_ENTITY, 5
.set BI_COPPER, 6
.set BI_CAVEVINES, 7
.set BF_DYNAMIC, 0      ; bit numbers
.set BF_FLUIDTICK, 1
.set BF_GROWDOWN, 2
.set BF_NOLOOT, 3
.set BF_HAND, 4
.set BF_WIND, 5
.set BF_ARROW, 6
.set BF_MOBS, 7
; Item binding
.set IB_BLOCK, 0        ; u16 +1
.set IB_WALL, 2         ; u16 +1
.set IB_KIND, 4         ; u8
.set IB_ATTACH, 5       ; u8
.set IB_MASTER, 6       ; u8
.set IBK_BLOCK, 0
.set IBK_DOUBLE, 1
.set IBK_WALL, 2
.set IBK_SCAFFOLD, 3
.set IBK_WATER, 4
.set IBK_HANGING, 5
.set IBK_SOLIDBUCKET, 6
; extra ST bytes written by tools/pack
.set ST_RIGID, 44
.set ST_CENTER, 45
.set ST_XBITS, 46       ; 1 conductor, 2 signal source, 4 analog output, 8 suffocates
.set ST_INSTR, 47

; PC: placement context (BlockPlaceContext after resolving the replaced block)
.set PC_POS, 0          ; P where the block goes
.set PC_HITPOS, 8       ; P clicked
.set PC_HIT, 16         ; f64[3]
.set PC_FACE, 40        ; u32
.set PC_FLAGS, 44       ; u32 PCF_*
.set PC_YAW, 48         ; f32
.set PC_PITCH, 52       ; f32
.set PC_DIR, 56         ; u32 of a DirectionalPlaceContext
.set PC_ITEM, 60        ; u32 item id, 0 none
.set PC_HDIR, 64        ; u32 getHorizontalDirection
.set PC_NEAR0, 68       ; u32 getNearestLookingDirection
.set PC_NEAR, 72        ; u8[6] getNearestLookingDirections
.set PC_ROT, 80         ; f32 getRotation
.set PC_SIZE, 96
.set PCF_SNEAK, 0       ; bit numbers
.set PCF_DIRECT, 1
.set PCF_INSIDE, 2
.set PCF_REPLACE, 3     ; replacingClickedOnBlock
.set PCF_MASTER, 4      ; may place command blocks

; UC: a player's click on a block. UR: what the caller still has to do for the player. Both 0 where unused
.set UC_YAW, 0          ; f32
.set UC_FLAGS, 4        ; u32 UCF_*
.set UC_ITEM, 8         ; u32 item id, 0 empty hand
.set UC_FACE, 12        ; u32
.set UC_HIT, 16         ; f64[3]
.set UC_OUT, 40         ; UR*
.set UC_SIZE, 48
.set UCF_BUILD, 0       ; bit numbers: may build (not adventure mode)
.set UCF_EAT, 1         ; may eat cake (hungry, or creative)
.set UCF_MASTER, 2      ; operator in creative mode
.set UCF_RESPAWN, 3     ; the clicked anchor is already the player's respawn point
.set UCF_SNEAK, 4
.set UCF_CREATIVE, 5
.set UCF_SHIELD, 6      ; the player would raise a shield: no stripping, tilling, digging paths and waxing
.set UCF_OFFHAND, 8     ; the off hand's turn: only the item part
.set UR_EFFECT, 0       ; u32 UE_*
.set UR_ARG, 4          ; u32 UE_GIVE: item; UE_BOOK: slot
.set UR_X, 8            ; i32[3] where: the block, a bed's head, or where a bucket went
.set UR_Y, 12
.set UR_Z, 16
.set UR_STATE, 20       ; u32 the state there before it changed
.set UR_BRANCH, 24      ; u32 0 the item answered, 1 the empty hand did (which advancement trigger)
.set UR_DAMAGE, 28      ; u32 durability the held item loses
.set UR_CONSUME, 32     ; u32 items used up (not in creative mode)
.set UR_ITEM, 36        ; u32 item a bucket turns into, 0 none
.set UR_SIZE, 40
.set ecnt, 0
ELIST UE, NONE, MENU, CAKE, GIVE, SLEEP, ANCHOR, DISC, BOOK, POT
.set USE_PASS, 0
.set USE_SUCCESS, 1     ; swings the arm
.set USE_CONSUME, 2     ; does not
.set USE_FAIL, 3
.set USE_ITEM, 4        ; only from USEITEM handlers: neither the block nor the empty hand, use the item

; FX: what the rest of the game does for block behaviour. _blk_fx holds one function pointer each, 0 = nothing.
.set ecnt, 0
ELIST FX, DROP          ; (LVL*, x, y, z, w4 state): spawn the block's loot (dropResources)
ELIST FX, FALL          ; (LVL*, x, y, z, w4 state, s0 damage per block or -1): a falling block entity
ELIST FX, TNT           ; (LVL*, x, y, z, d0 push angle): a primed TNT entity
ELIST FX, POP           ; (LVL*, x, y, z, w4 item, w5 count, w6 direction or -1): popResource
ELIST FX, TREE          ; (LVL*, x, y, z, w4 state) -> 1 grown: TreeGrower.growTree
ELIST FX, FEATURE       ; (LVL*, x, y, z, x4 cstr configured feature) -> 1 placed. "minecraft:grass_bonemeal" is a placed one
ELIST FX, UNOBSTRUCTED  ; (LVL*, x, y, z, w4 state) -> 1 when no entity blocks it; 0 pointer = never blocked
ELIST FX, ENTCOUNT      ; (LVL*, d0-d5 box, w1 what) -> count: 0 any, 1 living, 2 arrows, 3 minecarts, 4 items
ELIST FX, DISPENSE      ; (LVL*, x, y, z, w4 state): a dispenser, dropper or crafter was triggered
ELIST FX, ANALOG        ; (LVL*, x, y, z, w4 state) -> comparator reading of a container
ELIST FX, SHULKER       ; (LVL*, x, y, z) -> s0 lid progress 0..1
ELIST FX, SKYDARKEN     ; (LVL*) -> how much weather and night darken the sky, 0..11
ELIST FX, SUNANGLE      ; (LVL*) -> s0 degrees, 0 at noon
ELIST FX, RAINAT        ; (LVL*, x, y, z) -> 1 when rain falls there
ELIST FX, GAMERULE      ; (LVL*, w1 GR_*) -> value; 0 pointer = vanilla's default
ELIST FX, STATECHANGE   ; (LVL*, x, y, z, w4 old, w5 new): after Level.setBlock's updates (points of interest)
ELIST FX, SOUND         ; (LVL*, x, y, z, w4 sound id, s0 volume, s1 pitch): 0 pointer = _lvl_sound
ELIST FX, NOTIFY        ; (LVL*, x, y, z, w4 state, w5 NF_*): rare events, see docs
ELIST FX, PUSHENT       ; (LVL*, x, y, z, w4 direction it moves, w5 moved state, w6 1 extending | 2 the piston's own part,
                        ; s0 progress now, s1 progress next): PistonMovingBlockEntity.moveCollidedEntities
ELIST FX, BIOMESNOW     ; (LVL*, x, y, z) -> 1 cold enough to snow at that height
ELIST FX, SPILL         ; (LVL*, x, y, z, w4 old state, w5 1 = drop what it holds) -> times neighbours hear of it (a
                        ; playing jukebox: 1): a block entity is about to go (preRemoveSideEffects, setRemoved)
ELIST FX, RECHECK       ; (LVL*, x, y, z) -> openers of a container: before | now << 16, -1 without one
ELIST FX, CMDPOWER      ; (LVL*, x, y, z, w4 powered) -> command block before: 1 powered, 2 automatic, -1 none
ELIST FX, VIEWED        ; (LVL*, x, y, z) -> 1 while a player looks into the chest
ELIST FX, LECTERN       ; (LVL*, x, y, z) -> page signal 0..15 of the book on a lectern
ELIST FX, BORDER        ; (LVL*, x, y, z) -> 1 inside the world border; 0 pointer = everywhere
ELIST FX, BESIGNAL      ; (LVL*, x, y, z, w4 state, w5 dir) -> 0..15 what a trapped chest (openers), a jukebox (playing:
                        ; 15) or a test block gives off
ELIST FX, FRAME         ; (LVL*, x, y, z, w4 facing) -> 0..15 of the item frame there with that facing, -1 without one
ELIST FX, ILOOT         ; (LVL*, x, y, z, w4 state, x5 cstr loot table, w6 direction or -1): rolls it, pops the items
ELIST FX, TREECAN       ; (LVL*, x, y, z, w4 sapling, azalea or mushroom) -> blocks above y the smallest growth needs, -1 when
                        ; it cannot grow here (dark oak alone); 0 pointer = never. A mushroom: 4 + foliage radius
ELIST FX, BIOMEFLOWER   ; (LVL*, x, y, z) -> 1 placed: one of the biome's bone meal features (flower patches)
ELIST FX, CORALS        ; (LVL*, x, y, z) -> 1 in a biome of #produces_corals_from_bonemeal
.set NFX, ecnt
; what FX_NOTIFY reports
.set ecnt, 0
ELIST NF, WITHER, GOLEM, HATCH_FROGS, HATCH_SNIFFER, HATCH_TURTLES, GHASTLING, CANDLE_SMOKE, NOTE, NOTE_HEAD, PORTAL_MOB
ELIST NF, SHRIEK, COMMAND, BRUSHABLE, STRUCTURE, TEST, TEST_TICK, PUSH_UP, SULFUR_RESET, SULFUR_ERUPT, VAULT, SPAWNER
ELIST NF, FALL_LANDED, CHEST_RECHECK, BELL, BEEHIVE, CREAKING, SKULL_POWER, LIGHTNING, STRUCTURE_GO
.set GR_BLOCKDROPS, 0
.set GR_WATERSOURCE, 1
.set GR_LAVASOURCE, 2
.set GR_TNT, 3
.set GR_SNOWLAYERS, 4
.set GR_FIRETICK, 5
.set GR_VINES, 6
.set GR_RANDOMTICK, 7

; ---------------------------------------------------------------- frames
; A handler runs with x28 = _bx and may use x19-x27. PRO saves them; every handler leaves through one of the
; exits EXITS makes in its file: Lret (w0 as is), Lret0, Lret1, LretS (w20, the state), LretA (air), LretN (-1).
.macro PRO locals=0
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    str x27, [sp, #80]
.if \locals
    sub sp, sp, #\locals
.endif
.endm
.macro EXITS
    .p2align 2
LretA:
    ldr w0, [x28, #BX_AIRST]
    b Lret
LretS:
    mov w0, w20
    b Lret
Lret0:
    mov w0, #0
    b Lret
LretN:
    mov w0, #-1
    b Lret
Lret1:
    mov w0, #1
Lret:
    mov sp, x29
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp x25, x26, [sp, #64]
    ldr x27, [sp, #80]
    ldp x29, x30, [sp], #96
    ret
.endm
; Arguments of a method into x19, w20, w21, x22, w23
.macro ARGS
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    mov w23, w4
.endm
; ON name, method, classes...: starts a handler and registers it for its classes
.macro ON name, m, cls:vararg
    .section __DATA,__blkreg,regular,no_dead_strip
    .p2align 3
.irp c, \cls
    .quad \name
    .long M_\m, C_\c
.endr
    .text
    .p2align 2
.set curm, M_\m
\name:
.endm
; The same with the frame and arguments done
.macro ONF name, m, cls:vararg
    ON \name, \m, \cls
    PRO
    ARGS
.endm
; Java's super call from a handler that kept its arguments: SUP name
.macro SUP name
    mov x0, x19
    mov w1, w20
    mov x2, x21
    mov x3, x22
    mov w4, w23
    adrp x16, \name@PAGE
    add x16, x16, \name@PAGEOFF
    mov w17, #curm
    bl _bx_super
.endm

; ---------------------------------------------------------------- positions
; P = x<<38 | (z + 2^25)<<12 | (y + 2048)
.macro PK xd, wx, wy, wz
    add w16, \wy, #2048
    mov w17, #0x2000000
    add w17, w17, \wz
    add x16, x16, x17, lsl #12
    sxtw x17, \wx
    add \xd, x16, x17, lsl #38
.endm
; w1, w2, w3 = x, y, z of P in \xp (not x1-x3)
.macro UNP xp
    asr x1, \xp, #38
    and x2, \xp, #0xfff
    sub w2, w2, #2048
    ubfx x3, \xp, #12, #26
    mov w16, #0x2000000
    sub w3, w3, w16
.endm
.macro NB xd, xp, wdir
    ldr x16, [x28, \wdir, uxtw #3]
    add \xd, \xp, x16
.endm
.macro NBI xd, xp, dir
    ldr x16, [x28, #(\dir)*8]
    add \xd, \xp, x16
.endm
; w0 = state at P, at its neighbour in a register direction, in a constant direction
.macro GET xp
    mov x0, \xp
    bl _bx_get
.endm
.macro GETN xp, wdir
    NB x0, \xp, \wdir
    bl _bx_get
.endm
.macro GETI xp, dir
    NBI x0, \xp, \dir
    bl _bx_get
.endm
.macro CW wd, ws
    add x16, x28, #BX_CW
    ldrb \wd, [x16, \ws, uxtw]
.endm
.macro CCW wd, ws
    add x16, x28, #BX_CCW
    ldrb \wd, [x16, \ws, uxtw]
.endm

; ---------------------------------------------------------------- states. These use x16, x17 besides the operands
.macro STREC xd, ws
    ldr x16, [x28, #BX_ST]
    mov w17, #ST_SIZE
    umaddl \xd, \ws, w17, x16
.endm
.macro BLKOF wd, ws
    STREC x16, \ws
    ldrh \wd, [x16, #ST_BLOCK]
.endm
.macro FLGS wd, ws
    STREC x16, \ws
    ldr \wd, [x16, #ST_FLAGS]
.endm
; low byte 0 none 1 water 2 lava, high byte amount | 128 falling. Source = high byte 8. Equal = same FluidState
.macro FLU wd, ws
    STREC x16, \ws
    ldrh \wd, [x16, #ST_FLUID]
.endm
.macro NBLK wd, n
    ldrh \wd, [x28, #BX_NBL+2*N_\n]
.endm
; branch when \ws is / is not the named block
.macro BEQB ws, n, lab
    BLKOF w16, \ws
    NBLK w17, \n
    cmp w16, w17
    b.eq \lab
.endm
.macro BNEB ws, n, lab
    BLKOF w16, \ws
    NBLK w17, \n
    cmp w16, w17
    b.ne \lab
.endm
; flags: do two states belong to the same block
.macro SAMEB wa, wb
    BLKOF w0, \wa
    BLKOF w1, \wb
    cmp w0, w1
.endm
; tbz and tbnz reach 32 KB only: these reach the exits of a long file
.macro TBNZ w, bit, lab
    tbz \w, \bit, 77f
    b \lab
77:
.endm
.macro TBZ w, bit, lab
    tbnz \w, \bit, 77f
    b \lab
77:
.endm
; \r = a float constant that fmov cannot make
.macro LF r, v
    ldr \r, 77f
    b 78f
    .p2align 2
77: .float \v
78:
.endm
; branch when \ws has / lacks a flag of ST_FLAGS (SF_ value)
.macro BSF ws, flag, lab
    FLGS w16, \ws
    tst w16, #\flag
    b.ne \lab
.endm
.macro BNSF ws, flag, lab
    FLGS w16, \ws
    tst w16, #\flag
    b.eq \lab
.endm
; w0 = property value (-1 when missing); \ws = \ws with a value; default state of a named block
.macro GP ws, k
    mov w0, \ws
    mov w1, #K_\k
    bl _bx_pget
.endm
.macro SP ws, k, val
    mov w2, \val
    mov w0, \ws
    mov w1, #K_\k
    bl _bx_pset
    mov \ws, w0
.endm
.macro DEFN wd, n
    NBLK w16, \n
    ldr x17, [x28, #BX_BK]
    add x16, x17, x16, lsl #6
    ldr \wd, [x16, #BK_DEFAULT]
.endm
; wd = default state of block wb
.macro DEFB wd, wb
    lsl w16, \wb, #6
    ldr x17, [x28, #BX_BK]
    add x16, x17, w16, uxtw
    ldr \wd, [x16, #BK_DEFAULT]
.endm
; branch when \ws is / is not an instance of a class
.macro BISA ws, c, lab
    mov w0, \ws
    mov w1, #C_\c
    bl _bx_isa
    cbnz w0, \lab
.endm
.macro BNISA ws, c, lab
    mov w0, \ws
    mov w1, #C_\c
    bl _bx_isa
    cbz w0, \lab
.endm
; branch when \ws is / is not in a block tag
.macro BTAG ws, t, lab
    mov w0, \ws
    mov w1, #T_\t
    bl _bx_tag
    cbnz w0, \lab
.endm
.macro BNTAG ws, t, lab
    mov w0, \ws
    mov w1, #T_\t
    bl _bx_tag
    cbz w0, \lab
.endm
; branch when the fluid of \ws is / is not in a fluid tag
.macro BFTAG ws, t, lab
    mov w0, \ws
    bl _bx_fmask
    ldrb w16, [x28, #BX_FTM+FT_\t]
    tst w0, w16
    b.ne \lab
.endm
.macro BNFTAG ws, t, lab
    mov w0, \ws
    bl _bx_fmask
    ldrb w16, [x28, #BX_FTM+FT_\t]
    tst w0, w16
    b.eq \lab
.endm
; branch when face \wdir of \ws is / is not sturdy (FULL, from the state alone)
.macro BSTUR ws, wdir, lab
    STREC x16, \ws
    ldrb w16, [x16, #ST_STURDY]
    lsr w16, w16, \wdir
    tst w16, #1
    b.ne \lab
.endm
.macro BNSTUR ws, wdir, lab
    STREC x16, \ws
    ldrb w16, [x16, #ST_STURDY]
    lsr w16, w16, \wdir
    tst w16, #1
    b.eq \lab
.endm
; behaviour record of the block of \ws
.macro BEH xd, ws
    BLKOF w16, \ws
    ldr x17, [x28, #BX_BEH]
    add x16, x16, x16, lsl #1
    add \xd, x17, x16, lsl #4
.endm
; jump through the method table: w1 = state, other arguments ready, does not return
.macro DISP m
    ldr x9, [x28, #BX_ST]
    mov w10, #ST_SIZE
    umaddl x9, w1, w10, x9
    ldrh w9, [x9]
    ldr x10, [x28, #BX_BCLS]
    ldrh w9, [x10, w9, uxtw #1]
    ldr x10, [x28, #BX_HT+8*M_\m]
    ldr x16, [x10, w9, uxtw #3]
    br x16
.endm
; call FX function: BFXZ loads it into x16 and branches when absent; then blr x16
.macro GENF off                     ; in world generation: the table's function instead. Clobbers x16
    ldr x16, [x28, #BX_GEN]
    cbz x16, 79f
    ldr x16, [x16, #\off]
    br x16
79:
.endm
.macro FXP n, lab
    adrp x16, _blk_fx@PAGE
    add x16, x16, _blk_fx@PAGEOFF
    ldr x16, [x16, #8*FX_\n]
    cbz x16, \lab
.endm
; exported function prologue: x28 = _bx, level noted. Arguments stay.
.macro BXENTER locals=0
    ENTER \locals
    adrp x28, _bx@PAGE
    add x28, x28, _bx@PAGEOFF
    str x0, [x28, #BX_LVL]
.endm
.endif
