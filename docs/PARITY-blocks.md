# Block behaviour: blockplace.s, blocktick.s, fluidtick.s, redstone.s, blkgame.s, grow.s

Vanilla's server side block behaviour (Minecraft 26.4.1) after Horizon's `crates/horizon-world/src/level/`. Everything runs on the main thread. Shared macros and layouts: `src/inc/blk.inc`. Positions inside the modules are packed: `P = x<<38 | (z+2^25)<<12 | (y+2048)`.

| File | What is in it |
|---|---|
| `blockplace.s` | init, tables, class dispatch; placement, survival, replacing; blocks used by hand, tools, buckets, bone meal |
| `blocktick.s` | `Level.setBlock` with its neighbour and shape updates; shape rules, scheduled and random ticks, block events, breaking, falling blocks landing |
| `fluidtick.s` | water and lava: ticks, spreading, mixing |
| `redstone.s` | wire, torches, diodes, plates, observers, pistons with their moving blocks, rails, signals |
| `blkgame.s` | the glue to the running game: answers to a click, what blocks hold, dispensers, beds and respawning, steps, brushing, components of placed blocks, the hooks of `_blk_fx` |
| `sculk.s` | game events and who hears them, sculk sensors, shriekers, catalysts and their spreading |
| `trial.s` | spawners, vaults, trial spawners |
| `cmdblock.s` | command blocks |
| `strblock.s` | structure blocks, their templates in memory and in the world's folder, jigsaw blocks (data and edit), test blocks |
| `sulfur.s` | potent sulfur |
| `blkuse.s` | shelves, conduits, locks of containers, a compass on a lodestone, the debug stick |
| `grow.s` | saplings, mushrooms, fungi and bone meal on the ground, through the world generator's own features |

## How a behaviour is found
Every block has its most specific Java class. A handler is registered with `ON name, METHOD, Class, ...` (a record in the section `__DATA,__blkreg`). `_blk_init` builds one table per method: for each class the handler of the nearest ancestor that has one. `DISP` jumps through it with the class of the state in w1; `SUP name` is Java's `super`. Nothing is looked up by name after init. `_blk_missing` counts names the pack does not know (blocks, items, sounds, tags); the test wants 0.

## Pack section 28 (SEC_BEHAVE), made by `tools/pack/behave.py`
Header: 12 u32: magic `BEH1`, 0, then {offset, count} for classes, blocks, signals, items, strings.
- class: {u32 name, i32 parent or -1}
- block (`BH_*`, 48 bytes): u16 class, u16 interfaces (`BI_*`), u16 link +1 (concrete, fruit, potted plant, dead coral, candle, required block, base block), u16 link2 +1 (stem and attached stem), u32 support tag, u32 fruit support tag, u8 flags (`BF_*`), u8 copper age, u16 sound on +1, u16 sound off +1, u16 0, i32 button ticks, i32 max weight, u32 feature or tree grower, f64 grow chance
- signal: per state 2 u32, one nibble per direction: weak, direct
- item (`IB_*`, 8 bytes): u16 block +1, u16 wall block +1, u8 kind (`IBK_*`), u8 attachment, u8 needs an operator, u8 0
- `ST` bytes 44-47 (`ST_RIGID`, `ST_CENTER`, `ST_XBITS`, `ST_INSTR`): rigid and centre faces, conductor 1, signal source 2, analog output 4, suffocates 8, note block instrument. Horizon's own "suffocates" flag is wrong for 2,927 states: use bit 8.

## Exports
Arguments start with `LVL*, w1 x, w2 y, w3 z` where `...` stands.

**Setup:** `_blk_init()` -> 0 or -1, once, after `_pack_open` and `_jm_init`. `_blk_forget(LVL*)`: the level is gone.

**Slots of `_lvl_hooks`:** 0 `_blk_set`, 1 `_blk_tick`, 2 `_blk_fluid`, 3 `_blk_random`, 4 `_blk_event`.

**Placing**
- `_place_block(LVL*, w1 item, const HT*, const PL*, w4 flags)` -> state or -1. Second halves, updates and sound included. `_place_pos` i32[3] says where.
- `_place_state(...)` the same without writing. `_place_limit`: the top y when scaffolding or a block would pass it, else 0
- `_place_limit_fn` fn(w0 top y), or 0: `_place_block` calls it when scaffolding would pass the top (`blkgame.s` shows the message). Not on a client's level
- `_bx_po` (blocktick.s): the frame that `_bx_portal` describes. Heights: `LVL_DMINY`/`LVL_DHEIGHT` say where blocks may be (`_bx_inworld`, so also `_lvl_set`), `LVL_MINY`/`LVL_HEIGHT` only how a level is stored. A test that fills its own LVL needs both
- `_place_dir(..., via w1 item, w2-w4 position, w5 face, w6 direction)`, `_place_dirstate`: dispensers and falling blocks

**By hand** (one click: `_use_block`; on `USE_PASS` then `_use_bucket` with the bucket's own ray, `_use_tool`, `_place_block`)
- `_use_block(LVL*, const HT*, w2 item or 0, w3 UCF_ flags, s0 yaw, x4 UR*)` -> `USE_PASS`, `USE_SUCCESS` (swing the arm), `USE_CONSUME` (do not)
- `_use_tool(same)` -> `USE_*`: axe, hoe, shovel, honeycomb, flint and steel, fire charge, bone meal
- `_use_bucket(same)` -> `USE_SUCCESS` with `UR_ITEM` the bucket it becomes, `USE_FAIL`, `USE_PASS` for another item. A powder snow bucket passes too: `_place_block` places it with the bucket's sound, and the caller hands back an empty bucket
- `_blk_attack(...)`: mining starts: note, ore glow, dragon egg. `_blk_break(..., w4 1 creative | 2 right tool)` -> old state or -1
- Without a player: `_blk_bonemeal(..., w4 face or -1)`, `_blk_bucket_fill(..., w4 creative)` -> item or -1, `_blk_bucket_empty(..., w4 item, w5 face or -1, w6 UCF_)`, `_blk_ignite(..., w4 forward)`, `_blk_compost(..., w4 layers)`, `_blk_door_open(..., w4 open)`, `_blk_candle_out(...)`

**World:** `_blk_landed(..., w4 state, w5 flags)`, `_blk_precip(..., w4 freeze/snow bits, w5 falling)`, `_blk_lightning(...)`

**Redstone:** `_blk_signal(...)` -> 0..15; `_blk_inside(...)` for each block an entity's box touches, each tick; `_blk_daylight(..., w4 sky light)` every 20 ticks per daylight detector; `_blk_target(..., d0-d2 hit, w4 face, w5 arrow)`; `_blk_contents(...)` when a container changes; `_blk_openers(...)` for trapped chests; `_blk_book(..., w4 has a book)`, `_blk_page(...)` for lecterns; `_blk_comparator(..., w4 output or -1)` for saving

**Pistons:** `_blk_pistons(LVL*)` once a tick after `_lvl_tick`; `_blk_piston(...)` -> MP* for drawing and colliding; `_blk_piston_load(...)`; `_blk_pistonboxes`, `_blk_npistons`, `_blk_pushdir`: what stands in the way of a moving block; `_blk_piston_nth(w0 i)` -> the i-th moving block of all levels or 0, for drawing

**For particles:** `_blk_note_fn(x, y, z, note)` and `_blk_ore_fn` are pointers another module fills; `_blk_oredust(LVL*, x, y, z)` calls the second.

**Sculk (`sculk.s`):** a module that makes something happen includes `ge.inc` and `sculkweak.inc` and calls `_ge_post(LVL*, w1 GE_, x2 0 nobody / 1 the player / EN*, x3 owner of a projectile or 0, w4 state or -1, d0-d2 where)`; block handlers use `GEV xp, event[, state]` and `GEV0` (nobody did it). `_ge_act(x0)` says who acts. `_ge_mob_fn`: a pointer for mobs that listen. `_sculk_tick(LVL*)` once a tick.

**The running game (`blkgame.s`)**, all wired in `survive.s` and `main.s`:
- `_bg_init(SQ* or 0)` -> 0 or -1, after every other init that fills hooks; `_bg_leave(LVL*)` when a level closes
- For two loaded levels: `_bg_level`, `_blk_level`, `_grow_level`, `_sculk_level` list what belongs to one level ({address, bytes}, ended by 0), to be exchanged while another level ticks. `_bg_level_end()` frees that part for the level in place. Checked in `_t_levels`, and by the dimensions agent in a run that loads and drops a second level and swaps 4,096 times. Blocks do not tick in a second level yet
- `_bg_tick(LVL*)` once a tick after `_lvl_tick`: pistons, plates and wires under feet, step rules, the brush, daylight detectors, songs
- `_bg_use_block`, `_bg_use_item(LVL*, HT*, w2 hand)`, `_bg_use_air(LVL*, eye, dir, w3 hand)` -> 0 nothing, 1 done and swing, 2 done without
- `_bg_placed(LVL*, x, y, z, SK*)` after `_place_block`: the block entity takes the stack's components; `_bg_kept(...)` -> CM* for the drop
- `_bg_mine_start(x, y, z)`, `_bg_break(x, y, z, flags)`, `_bg_mined(SK* tool, x, y, z, state)`, `_bg_landed(...)`
- `_bg_viewers(x, y, z, n)` when a container's screen opens or closes
- `_bg_sleep_tick()` -> 1 while asleep, `_bg_wake`, `_bg_respawn(PL*, world spawn)`, `_bg_sleeping`, `_bg_sleep_timer`

**A world with guests (`blkgame.s`, for `serve.s`)**; without them nothing changes:
- `_bg_brush(LVL*)`: once a tick in a guest's turn while they may be brushing (`_bg_tick` calls it for the host). `_bg_hitdir(BE*)` -> 0..5 the side a suspicious block is brushed from, -1 none. A guest's `_bg_use_item` has bit 1 of w2 for the packet that means the block alone
- `_bg_sign_fn`, `_bg_opblock_fn`: as `_ui_sign`, `_ui_opblock`, for a guest's screen, 0 = this one
- `_bg_seat`: {address, bytes} of what belongs to one player, 36 bytes, ended by 0
- `_bg_chat_fn(cstr, w1)`, `_bg_action_fn(cstr)`: where messages go, 0 = this screen. `_bg_chat`, `_bg_action`: what my modules call
- `_bg_shared` u32 1: nobody's `_bg_sleep_tick` ends the night. `_bg_morning(LVL*, w1 players, w2 in bed, w3 of those for 100 ticks)` -> 1 when enough have slept: time and weather are set, everybody is to wake with `_bg_wake(0)`. `_bg_needed(w0 players)` -> how many have to sleep

**For things that are made from an item or moved by a block:**
- `_trial_egg_item(LVL*, w1 x, w2 y, w3 z, w4 entity type, x5 const SK*)` -> w0 0 no spawner there, 1 it spawns that from now on, 2 spawners are switched off; `_trial_egg` is the same without the egg's data
- `_bg_eggdata(EN* just made, x1 const SK* egg)` -> x0 EN*, another one when it was read again: name, custom data and entity data
- `_bg_op()` -> w0 1 when it is the host's turn and the host may use commands
- `_bg_merge(NW*, x1 const NV *base, x2 const NV *more)`: the entries of both, compounds merged, `more` wins

**Growing (`grow.s`, not in `MODS` before `worldgen.patch` and `grow.patch`):** `_grow_init()`, `_grow_leave()`, `_grow_feature(LVL*, x, y, z, cstr)` -> 1 placed. Without the module nothing grows into a tree.

**Spawners, trial spawners and vaults on somebody else's server (`trial.s`)**, where `LVL_AUTH` is 0 and nothing may spawn, open or be saved. `remote.s` calls them:
- `_trial_client_be(BE*)` after `_be_load` and `_lvl_be_add`, for a new block entity and for new data of an old one
- `_trial_client_tick(LVL*)` once per tick unless the server has frozen the game: turning, the item shown, particles
- `_trial_client_event(LVL*, w1 x, w2 y, w3 z, w4 kind, w5 data)`: kind 0 a block event, kind 1 level event 3015

**Potent sulfur (`sulfur.s`)**, a chain behind `trial.s` and `strblock.s`: `_sulfur_init()`, `_sulfur_be_tick(BE*)`, `_sulfur_be_save(BE*)`, `_sulfur_client(BE*)` (what is only seen, also on servers), `_sulfur_erupts(BE*)`, `_sulfur_reset(BE*)`.

**Shelves, conduits, locks, lodestone, debug stick (`blkuse.s`)**, called by `blkgame.s` unless named otherwise:
- `_bu_init()`; `_bu_shelf(LVL*, HT*, SK*, IV*, w4 creative)`; `_bu_conduit(BE*)` and `_bu_compasses(LVL*)` once a tick
- `_bu_lodestone(LVL*, HT*, SK*, PL*, IV*, w5 creative)`, `_bu_stick_use(LVL*, HT*, SK*, w3 may, w4 sneaks)`, `_bu_stick_hit(LVL*, x, y, z)`
- `_bu_locked(BE*)` -> 1 its lock keeps the player out, said and heard (`survive.s`, before a container opens); `_bu_keeps()` -> 1 the hand holds a debug stick (`main.s`, before a block breaks)
- `_bg_shove(LVL*, x1 EN* or 0 the player, w2 axis 0 x 1 y 2 z, d0 how far)` (`blkgame.s`): a push like a piston's without its limit of 0.51 a tick, for a shulker's lid
- `_blk_shelves(x0 P, x1 P[5])` (`redstone.s`) -> how many powered shelves hang together there, left to right
- A shelf's stacks are `BE_ITEMS[0..2]`, left to right from the front, `BE_NITEMS` 3; `align_items_to_bottom` stays in `BE_RAW`. It needs `TYPE "shelf"` in `blockent.s`. `entmodel.s` draws them

The flow vector for entities is `_ent_flow` in entity.s.

## What a click hands back
`UCF_*` (bit numbers): BUILD 0 (not adventure mode), EAT 1, MASTER 2 (operator in creative), RESPAWN 3 (this anchor is already the respawn point), SNEAK 4, CREATIVE 5, SHIELD 6, OFFHAND 8. The caller decides beforehand that a sneaking player with something in hand skips `_use_block`.

`UR` (40 bytes, zeroed by the call): `UR_EFFECT` 0, `UR_ARG` 4, `UR_X/Y/Z` 8, `UR_STATE` 20, `UR_BRANCH` 24 (1: the empty hand answered), `UR_DAMAGE` 28, `UR_CONSUME` 32, `UR_ITEM` 36. The caller damages or takes the item, not in creative mode.

| `UR_EFFECT` | The caller |
|---|---|
| `UE_MENU` | opens the block's screen (a sign: its editor) |
| `UE_CAKE` | feeds the player one slice |
| `UE_GIVE` | gives item `UR_ARG` (out of a flower pot) |
| `UE_SLEEP` | tries to sleep; `UR_X..` is the bed's head |
| `UE_ANCHOR` | sets the respawn point, or explodes outside the nether |
| `UE_DISC` | takes the record out of the jukebox |
| `UE_BOOK` | slot `UR_ARG` of a chiseled bookshelf was clicked |
| `UE_POT` | a decorated pot was clicked |

## `_blk_fx`: what the rest of the game does
One pointer each, 0 = not there. Arguments are in `blk.inc`.
- Needed for survival: `DROP`, `POP`, `FALL`, `TNT`, `UNOBSTRUCTED`, `ENTCOUNT`, `ILOOT`, `SPILL`, `ANALOG`, `DISPENSE`
- Growth: `TREE`, `TREECAN`, `FEATURE`, `BIOMEFLOWER`, `CORALS`. Without `TREECAN` saplings and huge mushrooms refuse bone meal
- Surroundings: `SKYDARKEN`, `SUNANGLE`, `RAINAT`, `BIOMESNOW`, `BORDER`, `GAMERULE`
- Block entities: `SHULKER`, `RECHECK`, `CMDPOWER`, `VIEWED`, `LECTERN`, `BESIGNAL`, `FRAME`
- The rest: `STATECHANGE`, `SOUND` (0: `_lvl_sound`), `NOTIFY` with an `NF_*` number, `PUSHENT` for pistons

## Classes with their own handler
| Method | Java | Classes |
|---|---|---|
| `SURVIVE` | canSurvive | AbstractCrystalCluster AmethystCluster BambooSapling BambooStalk Banner BaseCoralPlantType BaseCoralWallFan BasePressurePlate BaseRail BaseTorch Bell BigDripleaf BigDripleafStem Block BubbleColumn Cactus Cake Candle CandleCake Carpet CeilingHangingSign ChorusFlower ChorusPlant Cocoa Crop Diode Door DoublePlant FaceAttachedHorizontalDirectional Farmland Fire Frogspawn Grindstone GrowingPlant HangingMoss HangingRoots Ladder Lantern LeafLitter MangrovePropagule MossyCarpet Multiface Mushroom Path PistonHead PitcherCrop RedstoneWallTorch RedstoneWire Scaffolding SeaPickle ShelfMushroom SmallDripleaf SnowLayer SoulFire Speleothem SporeBlossom StandingSign SugarCane TallSeagrass TripWireHook Vegetation Vine WallBanner WallSign WallTorch |
| `MAYPLACE` | mayPlaceOn | AttachedStem Azalea CactusFlower Crop DryVegetation LilyPad MangrovePropagule Mushroom NetherFungus NetherRoots NetherSprouts NetherWart PitcherCrop SeaPickle Seagrass SmallDripleaf Stem TallSeagrass Vegetation WitherRose |
| `SHAPE` | updateShape | AbstractBed AbstractCrystalCluster AmethystCluster AttachedStem BambooSapling BambooStalk Banner Barrier BaseCoralPlantType BaseCoralWallFan BasePressurePlate BaseRail BaseTorch Bell BigDripleaf BigDripleafStem Block Brushable BubbleColumn Cactus Cake Campfire Candle CandleCake Carpet CeilingHangingSign Chain Chest ChorusFlower ChorusPlant Cocoa Comparator ConcretePowder Conduit CopperChest CopperGolemStatue Coral CoralFan CoralPlant CoralWallFan CreakingHeart DecoratedPot Door DoublePlant DriedGhast EnderChest FaceAttachedHorizontalDirectional Falling Farmland Fence FenceGate Fire FlowerPot Frogspawn GrowingPlantBody GrowingPlantHead HangingMoss HangingRoots HeavyCore HugeMushroom IronBars Jukebox Ladder Lantern Leaves Light LightningRod Liquid MangrovePropagule MangroveRoots MossyCarpet Multiface NetherPortal Note Observer Path PistonHead PitcherCrop PotentSulfur RedstoneWallTorch RedstoneWire Repeater Scaffolding SculkSensor SculkShrieker SeaPickle Seagrass Shelf ShelfMushroom Sign Slab SmallDripleaf SnowLayer Snowy SoulFire Speleothem SporeBlossom Stair StandingSign SugarCane TrapDoor TripWire TripWireHook Vegetation Vine Wall WallBanner WallHangingSign WallSign WallTorch WaterloggedTransparent |
| `REPLACE` | canBeReplaced | Block Candle FlowerBed GrowingPlantBody LeafLitter Multiface PitcherCrop Scaffolding SeaPickle Slab SnowLayer TurtleEgg Vine |
| `PLACE` | getStateForPlacement | AbstractBed AbstractCrystalCluster AbstractFurnace AbstractSkull AmethystCluster Anvil BambooStalk Banner Barrel Barrier BaseCoralPlantType BaseCoralWallFan BaseFire BaseRail Beehive Bell BigDripleaf Block CalibratedSculkSensor Campfire Candle CarvedPumpkin CeilingHangingSign Chain Chest ChiseledBookShelf ChorusPlant Cocoa Command ConcretePowder Conduit CopperGolemStatue Coral Crafter CreakingHeart DecoratedPot Diode Dispenser Door DoublePlant DriedGhast EndPortalFrame EndRod EnderChest FaceAttachedHorizontalDirectional Farmland Fence FenceGate Fire FlowerBed GlazedTerracotta GrowingPlant HangingRoots HeavyCore Hopper HugeMushroom Icicle InfestedRotatedPillar IronBars Jigsaw Kelp Ladder Lantern LeafLitter Leaves Lectern LightningRod Loom MangrovePropagule MangroveRoots MossyCarpet Multiface Note Observer Path PistonBase PitcherCrop PotentSulfur RedstoneLamp RedstoneWallTorch RedstoneWire Repeater RotatedPillar Scaffolding SculkSensor SculkShrieker SeaPickle Seagrass Shelf ShelfMushroom ShulkerBox Skull Slab SmallDripleaf SnowLayer Snowy SoulFire Speleothem Stair StandingSign Stonecutter TallSeagrass TrapDoor TripWire TripWireHook TurtleEgg Vault Vine Wall WallBanner WallHangingSign WallSign WallSkull WallTorch WaterloggedTransparent |
| `SETPLACED` | setPlacedBy | AbstractSkull Crafter Diode DriedGhast MossyCarpet PistonBase TripWireHook |
| `ONPLACE` | onPlace | BaseFire BaseRail Brushable CarvedPumpkin Composter CopperBulb CoralFan CoralPlant CoralWallFan Diode Falling Fire Frogspawn FrostedIce Hopper LightningRod Liquid Observer PistonBase PotentSulfur RedstoneTorch RedstoneWire Scaffolding SculkSensor Shelf SnifferEgg Sponge Target Tnt TripWire TurtleEgg WetSponge |
| `REMOVED` | affectNeighborsAfterRemoval | AbstractFurnace Barrel BasePressurePlate BaseRail BrewingStand Button Chest ChiseledBookShelf CopperGolemStatue Crafter CreakingHeart DecoratedPot Diode Dispenser Hopper Jukebox Lectern Lever LightningRod Observer PistonHead RedstoneTorch RedstoneWire SculkSensor Shelf ShulkerBox TripWire TripWireHook |
| `NEIGHBOR` | neighborChanged | AbstractSkull BaseRail Bell BigDripleaf Command CopperBulb Crafter Diode Dispenser Door FenceGate FrostedIce Hopper Jukebox Liquid Note PistonBase PistonHead RedstoneLamp RedstoneTorch RedstoneWire Shelf Sponge Structure Test Tnt TrapDoor |
| `TICK` | tick | AbstractCauldron BambooStalk Barrel BasePressurePlate BigDripleaf BigDripleafStem Brushable BubbleColumn Button Cactus Chest ChorusFlower ChorusPlant Command Composter Coral CoralFan CoralPlant CoralWallFan Crafter CreakingHeart DetectorRail Diode Dispenser DriedGhast EnderChest Eyeblossom Falling Farmland Fire Frogspawn FrostedIce GrowingPlant HangingMoss Leaves Lectern LightningRod Liquid Observer Path RedstoneLamp RedstoneTorch Scaffolding SculkCatalyst SculkSensor SculkShrieker SnifferEgg Speleothem SugarCane Target Test TripWire TripWireHook |
| `RANDOM` | randomTick | BambooSapling BambooStalk Beetroot Block BuddingAmethyst Cactus ChorusFlower Cocoa Crop DriedGhast Eyeblossom Farmland FlowerPot GrowingPlantHead Ice Leaves Liquid MangrovePropagule Mushroom NetherPortal NetherWart Nylium PitcherCrop RedStoneOre Sapling SnowLayer Speleothem SpreadingSnowy Stem SugarCane SweetBerryBush TorchflowerCrop TurtleEgg Vine WeatheringCopperFull |
| `EVENT` | triggerEvent | Bell Note PistonBase PotentSulfur |
| `SIGNAL` | getSignal | Block Comparator Jukebox RedstoneWire Test TrappedChest |
| `DIRECT` | getDirectSignal | Block Comparator RedstoneWire TrappedChest |
| `ANALOG` | getAnalogOutputSignal | Beehive Block Cake CandleCake Composter CopperBulb CopperGolemStatue EndPortalFrame LavaCauldron LayeredCauldron RespawnAnchor |
| `USE` | useWithoutItem | AbstractBed AbstractFurnace Anvil Barrel Beacon Bell BrewingStand Button Cake CandleCake CartographyTable CaveVines CaveVinesPlant Chest ChiseledBookShelf Command Comparator Composter CopperChest Crafter CraftingTable DaylightDetector DecoratedPot Dispenser Door DragonEgg Dropper EnchantingTable EnderChest FenceGate FlowerPot Grindstone Hopper Jigsaw Jukebox Lectern Lever Light Loom MovingPiston Note RedstoneWire Repeater RespawnAnchor ShulkerBox Sign SmithingTable Stonecutter Structure SweetBerryBush Test TestInstance TrapDoor TrappedChest |
| `USEITEM` | useItemOn | Cake Campfire Candle CandleCake CopperGolemStatue FlowerPot Note RedStoneOre RespawnAnchor SweetBerryBush |
| `BONEMEAL` | performBonemeal | Azalea BambooSapling BambooStalk BigDripleaf BigDripleafStem BonemealableFeaturePlacer Bush CaveVines CaveVinesPlant Cocoa Crop FireflyBush FlowerBed GlowLichen Grass GrowingPlantBody GrowingPlantHead HangingMoss MangroveLeaves MangrovePropagule MossyCarpet Mushroom NetherFungus Netherrack Nylium PitcherCrop RootedDirt Sapling SeaPickle Seagrass ShelfMushroom ShortDryGrass SmallDripleaf Stem SweetBerryBush TallDryGrass TallFlower TallGrass |

`Block` is the default handler of a method. Fluids are not dispatched by class: `_blk_fluid` and `Liquid`.

## Tested
`build/t_blocks/build.sh` (about 3 s; needs `build/pack` and `build/fixtures2/blocks`). "From Horizon" compares the full text of changes, ticks, drops, sounds, level events and the next random number with what Horizon's own `world_probe` recorded.

| Test | Cases | Expected from | Different |
|---|---|---|---|
| `t_blockplace` survive: shape and survival | 30,000 | Horizon | 0 |
| `t_blockplace` place | 30,044 | Horizon | 0 |
| `t_blockplace` hand: clicks, mining, dispenser buckets | 71 | values in Horizon's unit tests | 0 |
| `t_blockplace` hand: bone meal 268, fire 15, flint, fire charge and bone meal in hand 21, buckets in hand 16, whole placements 7, exports for books, composters, doors, candles 15 | 342 | written by hand from Horizon's source, a few from `growth_tests.rs`; only the listed lines are compared | 0 |
| `t_blockplace` hand: axe, hoe, shovel, honeycomb on every state they change, a sample of the others | 31,238 | the game's `block_transformer` data | 0 |
| `t_blockplace` use: clicks, bone meal, buckets, fire | 41,999 | Horizon; 4 clicks on redstone ore by hand, from `sculk.rs` `use_redstone_ore`, which the recorder does not reach | 0 |
| `t_blocktick` shape 32,000, neighbour 16,000 | 48,000 | Horizon | 0 |
| `t_blocktick` random 36,000, scheduled 12,000 | 48,000 | Horizon | 0 |
| `t_fluidtick` single ticks 12,000, scenes over time 1,500 | 13,500 | Horizon | 0 |
| `t_redstone` circuits 3,007, piston events 100, others 9 | 3,116 | Horizon | 0 |
| `t_blklevel` (`build/t_blocks/lvl.sh`): on the real level.s: hooks, water, sand, a lamp circuit, pistons to the end of their move, plates, daylight, targets, comparators, broken doors, landing blocks, frost, lightning | 61 checks | Horizon's piston tests, the rest from its source | 0 |

By hand but with few cases: bone meal on nylium and coral, whatever `_blk_precip` does to cauldrons.

**In the running game:** `build/t_blkgame/build.sh` (the glue on every real module, no window) and `test/e2e_blocks.py OUTDIR [PART..]`, which plays with keys and buttons. Expected values are read from Horizon's source, not recorded from it. 29 December 2026, all passed:

| Parts | What they do | Checks |
|---|---|---|
| bed fill hold hives | sleeping, waking, respawning and after a restart; cauldron, composter; jukebox, lectern, bookshelf, pot, shulker box and banner round trip; a lily pad, a sign that runs its command; hive, pumpkin, anchor. The picture `pot` shows the pot leaning in its wobble | 44 |
| steps basic power | ore, brittle ice, turtle eggs under feet, ice, eggs and infested stone mined; doors, levers, buttons, notes, buckets, tools, TNT; pistons against player, item and pig, plates, dispensers | 51 |
| dispense | armour on player, stand and mob, boat, stand, minecart, heads that build golems, snow golem and sheep shorn | 17 |
| adventure | `can_place_on` and `can_break` for tools, blocks and buckets | 7 |
| odds | brush, end portal ring, trapped chest, wax by dispenser and hand, dye, ink and wax on signs, daylight detector and barrel after a restart | 27 |
| crafter | crafting by pulse, ejecting, chest and crafter in front, slots switched off and on by hand, comparator, hopper, shift and number keys, saving, breaking | 24 |
| trees bigtrees grow | every sapling but the poplar, mushrooms, fungi, ground plants, a sapling left alone | 29 |
| sculk | sensors, shriekers, catalysts in the running game | 20 |
| spawner | a spawner, a vault and a trial spawner, each found again in the middle of its work | 30 |
| eggs | eggs with a name and data, on the ground and in a spawner; a trial spawner whose configuration is in a data pack | 9 |
| heard | a sculk sensor hears projectiles, eating and explosions; needs `ge-vitals.patch` | 10 |
| `e2e_cartcmd.py`, and `command` of `e2e_mount.py` (build with `mounts-2.patch`) | the minecart with a command block: its screen; an activator rail runs it every four ticks, comparator, saving | 15 + 10 |
| command | signals, clocks, chains, conditions, a comparator, saving | 17 |
| campfire | four pieces of beef, cooking, a cold one, flint and shovel, hoppers, a restart, breaking | 12 |
| handy | shelves by hand and with power, a conduit's power, a lock, a lodestone, the debug stick, `/setblock` dropping nothing | 20 |
| geyser | potent sulfur dormant and erupting, over lava and stone, a pig and the player thrown, the gas | 8 |
| structure | `igloo/top` by a signal, every cell compared with the player's jar; saved by a signal and turned; a file written by Python read after a restart | 11 |

Structure blocks also have 150 or so checks in `test/t_blkgame.s` (`structures`, `jigblocks`); `test/structure_file.py` reads what was saved with code of its own. The values for the box, the limits and the corners are those of Horizon's unit tests, the ones for seeds are worked out by hand from `java.util.Random`.

Growing takes about as long as an idle tick (median 2.6 to 3.4 ms against 2.6 to 2.8, n = 8 each); one oak took 7.3 ms.

## Simplified or missing
- Signs (`sp_sign`, `sg_click` in `blkgame.s`, `_cb_player` in `cmdblock.s`, from `sign_edit.rs` and `signs.rs`): dyes, inks, wax, the editor, `run_command` and `show_dialog` of the side in front, chains of hanging signs, a side whose lines are more than text is not opened. A command runs as the player, silent, with permission 2. Checked in `signs` of `t_blkgame` against the rules in the source, not with a recording. Differences: a guest is shown no dialog, `custom` does nothing (Horizon only logs it), the line about switched-off click actions is red for the host too, where Horizon colours it for guests only. Missing in `blockent.s`: a line that is edited loses its colour and click event, Horizon keeps the old line's style (`SignText::message`).
- WITHER and GOLEM are answered by `boss.s`, BEEHIVE by `blkgame.s` and the bees. GHASTLING by `animal_water_ghast.s` as soon as that is in the Makefile, SULFUR by `sulfur.s`. The creaking heart (its tick, what is saved, its comparator, its end) asks `creaking.s` (`_creak_*`, weak: without that module a heart does nothing).
- Hives: no game events yet, a hive picked up in creative loses its name, only the first four bees inside get older, the rain test does not ask the dimension. Not tested with live bees in the running game.
- Droppers and crafters put things into containers, chest and hopper carts and chest boats in front (tested with a barrel and a chest cart). A composter or a decorated pot in front takes nothing (it is thrown out).
- Dispensers: equipment goes onto the player, armour stands (with DisabledSlots and ShowArms), villagers and mobs of `hostile.s` that pick up loot. Saddles and horse armour go onto tame horses, harnesses onto happy ghasts (`animal_water_ghast.s`, not tested); what a mob was given drops for certain (`_gear_set_chance`). Missing: saddles for pigs, striders, camels and nautili, armour of llamas and nautili (nobody here can wear them), the sound of each piece of armour (all make the generic one), an item's own `allowed_entities` for a mob. A minecart out of a dispenser (`_veh_cart_new`) lands on the rail in part `dispense`; a chest put on a donkey by a dispenser, and a cart pushed by a piston, have not been played. Waiting for other modules, and doing what Horizon does when nothing is there to take the item: chests for donkeys (`_veh_chest`), blocks for sulfur cubes and flint and steel for one with TNT (`_cube_takes`, `_cube_feed`, `_cube_ignite` of `animal_land_cube.s`; tested with that module linked in, not in a game). Shears and brushes go to `_animal_shear` and `_animal_brush`; shears cut leads first (`_lead_shears`), for the whole block before any wool, where Horizon goes entity by entity. `entity_data` of an item is not given to the stand, boat or cart; its name is. Entities in front are asked in the order they joined, Horizon goes by chunk section first.
- Adventure mode: `can_place_on` for items used on blocks and buckets, `can_break` for lighting TNT, through `gamemode.s`.
- Brushing: item, dust, wear and refilling are Horizon's rules. The dust has its own random, and assumes a right-handed player. Walking is not slowed while brushing, nor while eating or drawing (player.s has no such rule).
- A composter's chance is one number per item. A jukebox has no playlist mode.
- Pistons, against `piston_push.rs`: shulker lids push nothing; other entities (boats, shulkers) and the world border do not stop what is pushed; primed TNT and falling blocks get no fall distance from a push; an arrow whose block is pushed away falls a tick later; honey takes the player along only with the middle over it. Displays, interactions and clouds being left alone is not tested. The numbers in `_t_pushes` are Horizon's own tests' where it names one, the rest is worked out by hand; there is no recording to compare with.
- Fish from a bucket lose name and health; hatchlings have no home; a zombified piglin out of a portal has no cooldown.
- A chest with `container_loot` in its item drops that beside its items. Of the advancements only those for sleeping, for a broken hive's bees and for a crafter's work are told from here; what else is missing is in PARITY-advance.md.
- Beds: no "Leave Bed" button, the world border is ignored when looking for a place to stand, no respawning in another dimension.
- Growing: the tree's random is seeded from the level's, so the chances are Horizon's but not the same tree. What lies outside the copied layers reads as air, height maps are not filled, and flowers inside nested selectors are not found. Bees in a grown nest are not checked. The limits at the bottom and top of all three dimensions are played by `test/e2e_heights.py` (Dimensions agent, 38 checks): blocks, pistons, sand, water, a sapling, a huge fungus that stops at 255 in the Nether.
- Sculk (`sculk.s`, `ge.inc`): vibrations, sensors, shriekers with their warnings, catalysts and spreading are ported. The warden is boss.s's. Block entities tick in the chunk's list order, not the order they were placed. Compared with a recording of Horizon (`build/t_sculk/run.sh`): 201 scenarios, blocks, power, warnings, level events and the level's random after every tick are the same in all of them, each in at least one of two places: 200 with the scene moved so that the chunk's list order is the order of placing, and `catalyst_random_15` only where Horizon had it (unmoved 191 are the same, 10 differ in that order only). The test gives new mobs a fixed seed: a warden first looks for prey after a random delay, and one that looks in the tick it appears sniffs at once and draws once more from the level's random.
- Shelves, conduits, locks, lodestone, debug stick (`blkuse.s`, from `shelf.rs`, `block_entity_anims.rs`, `refuse_locked_container`, `use_lodestone_compass`, `debug_stick.rs`): only the host's own player gets conduit power; compasses that mobs or containers hold are not looked at; a lodestone works in the three dimensions of the game only; using an item is not felt by sculk (`interact_vibrations`) for the item tag `spears`, which are the seven items Horizon's `items.json` has it off for, unless the stack says otherwise. About 90 checks in `_t_use`, worked out by hand from the source; there is no recording to compare with.
- Game events: what projectiles and mobs tell is in `projectile.s` and `hostile.s`; eating and items in use (`build/patches/ge-vitals.patch`) and the player's own armour (`survive-equip.patch`) still wait; explosions are live. Mobs that eat post nothing. The wind burst of a mace names nobody, and a player's trident is heard a tick late.
- Redstone experiments, rail and TNT duplication guards, and Horizon's hooks for mods are left out.
- A piston's moving block gives no support before it has arrived, as in Horizon. Blocks with a block entity do not move: Horizon carries them only for mods (`piston_carries_block_entity`), and no vanilla block needs it.
- `STATECHANGE` is called right after each change; Horizon waits until the outermost one ends.
- No prediction on a client's level: `_blk_set` only stores there.
- Not ported: the eyeblossom's trail particle, gates and doors opened by wind charges.
- Collision in entity.s ignores the sideways offset of bamboo, pointed dripstone and sulfur spikes: the pack's shapes are centred.
- Command blocks (`cmdblock.s`): not compared with a recording of Horizon. The minecart with one is made by `build/patches/mounts-2.patch` (`src/inc/cartcmd.inc` at the end of `cmdblock.s`: `_cb_cart_run`, `_cb_cart_view`, `_cb_cart_edit`, `_cb_cart_count`); with it `t_blkgame` checks the values of Horizon's own test (35 checks), without it that part prints SKIP. The screens are `opui.s` (`_ui_opblock`), the cart's is in `opui.s` as well; `opui.s` is not in the Makefile yet and the cart itself needs `mounts-2.patch`. A guest's edit of a cart (`lan_set_command_minecart`) and a cart on somebody else's server (its packet) are not there.
- Potent sulfur (`sulfur.s`, from `potent_sulfur.rs`): gas, countdown, eruptions, the push, clouds, plume and sound. Guests get no nausea from the host and their fall distance is not cut (their games push them). The push runs with the block entities, where Horizon runs it between the moving pistons. Moving pistons and open shulker boxes count as passable. Not compared with a recording of Horizon.
- Campfires (cooking in `blkgame.s`, the four pieces and what falls out in `blockent.s`): items that a data pack or an experiment has switched off are not refused, hooks for mods are left out. Not compared with a recording of Horizon.
- Guests on a host's world: Horizon lets them edit structure, jigsaw and command blocks (`lan_set_structure_block`, `lan_set_jigsaw_block`, `lan_jigsaw_generate`). Ours answer the host's player only: that player's mode, chat and name are used.
- Structure blocks show no debug fill.
- Spawners, vaults, trial spawners (`trial.s`): on a host's world only the host's player counts, body armour and saddles of what spawns are left out, a loaded trial spawner waits up to 40 ticks for its mobs, guests do not see the ominous item spawner. A configuration in a data pack that cannot be read gives the defaults and a line in the log, where Horizon refuses to open the world. Configurations of packs are read through `_fn_trial` of `func.s`. Compared with a recording of Horizon (`docs/oracle/spawners.md`, `test/spawner_cases.py`, `test/t_trial.s`): 1249 of its 1700 cases, 566 spawners, 364 trial spawners and 319 vaults, are the same in every tick's events, the saved data at the end and the level's next random number. The other 451 are not compared: 395 with more than one player that counts, 24 with another player's key, 32 with sky light in the Nether, which only the recorder reads. In the test's copy of `trial.s` new mobs get no `finalizeSpawn`, a trial spawner's mobs get UUIDs in order, it does not wait for them after loading, the player does not stand in a mob's way, and the order of events within a tick, a random turn of the head and the ambient sounds are not looked at.
- Spawn eggs with data (`_bg_eggdata`, `_trial_egg_item`): name, custom data and entity data, the last only for the type it names, on spawners and for `falling_block`, `command_block_minecart` and `spawner_minecart` only from a host with commands. What the mob writes is laid under the egg's data and read again. An egg used by hand goes the same way (`itemuse.s`).
- Structure blocks (`strblock.s`): everything `structure_blocks.rs`, `structure_block.rs` and `place_template` do but these. Files of older games are read without the datafixer, so blocks that have been renamed since are air. Templates of data packs are not found. A template with several palettes is saved with its first. A signal acts with the block events of the same tick. A block further than 32768 from its template's corner is dropped. Not compared with a recording of Horizon.
- Jigsaw blocks: data, screen's view and Done. GENERATE is `_sg_place_jigsaw` of `sgplace.s`, called by `opui.s`; both modules have to be in `MODS`, without `sgplace` the button only sets the block. Not run in a game yet.
- Test blocks (`_tb_view`, `_tb_edit` in `strblock.s`, from `test_block.rs` and `test_blocks.rs`): mode, message, power, signal, placing by hand, and the log block's line in the log (stderr). The signal is read at the neighbour's change, where Horizon reads it once the updates are over. Nothing starts a start block and nobody asks whether the others were triggered: that is the game test runner, which is missing with `/test` and the test instance block (no data, no functions). Checked in `testblocks` of `t_blkgame` against the values of Horizon's own tests, not with a recording. The screen, placing by hand in all four modes and the message have been played in a game (`test/e2e_testblock.py`, the villagers agent's); stepping the mode backwards with Shift has not.
