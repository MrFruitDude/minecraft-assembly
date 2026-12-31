# Structures: `structure.s`, `template.s`, `jigsaw.s`, `pieces.s`, `sgplace.s`

All 52 structures and 21 sets of the pack in the three dimensions: placement, starts, references, terrain adaptation, blocks, block entities, entities, `/locate`, the `structures` tag of a save. From `horizon-world/src/worldgen/structure/`, `generator_structures.rs`, `terrain.rs`.
`structure.s` places and finds, `sgplace.s` places into the running world, `template.s` sets templates with their processors, `jigsaw.s` lays out villages, outposts, bastions, ancient cities, trail ruins, trial chambers and camps, `pieces.s` everything built by code. `tools/pack/structure.py` writes **section 29** of the pack (`SEC_TPL`) in binary: nothing is parsed at run time. Layouts: `inc/structure.inc`; `inc/piecetab.inc` holds the rooms as lists of boxes.

## Exports
*Worker*: a thread with its own WT, never between a chunk's `_sg_begin` and its end. *Any*: while the world exists. The rest (`_tpl_*`, `_jig_*`, `_sp_*`, `_beard_*`) is internal or for features.

| Function | Thread |
|---|---|
| `_sg_make(WG*)`: after `_wg_make`. `_dc_make` must run before the first `_sg_begin` | main |
| `_sg_begin(WT*, w1 cx, w2 cz)`: before a chunk's terrain. `_sg_place(DW*, w1 cx, w2 cz, w3 step, x4 PC*[9])`: decorate.s calls it | worker |
| `_sg_find(const WG*, cstr name)` -> number or -1. `_sg_name(const WG*, w1 number)` -> cstr. `_sg_want(const WG*, cstr name or "#minecraft:tag", u8 want[SG_NSD])` -> how many | any |
| `_sg_locate(WT*, want, w2 x, w3 z, w4 radius, x5 skip(arg, w1 structure, w2 cx, w3 cz) or 0, x6 arg, i32 out[4])` -> 1: structure, x, y, z. Radius 100 for `/locate`, 50 for maps. 0: none, -1: stopped | worker |
| `_sg_locate_stop(WT*, x1 const u32 *stop)`: the next `_sg_locate` of this WT ends once the word is not 0 | worker |
| `_sg_nearest_stronghold(const LVL*, w1 x, w2 z, i32 out[3])` -> 1: where an eye of ender flies; 0: none in this dimension. 15 ms at most | main |
| `_sg_worker(WT*)` -> SW* for `_sg_biome`. `_gen_lend()` -> x0 WT*, x1 handle, `_gen_return(x0 handle)`: weak, one worker for the main thread; worldgen.s may define its own | worker, main |
| `_sg_refs(WT*, w1 cx, w2 cz, {i32 structure, cx, cz}[] out, w4 room)` -> count. Also inside a chunk | worker |
| `_jig_layout(SW*, cstr pool, cstr target, w3 levels, const i32 pos[3])` -> 1: SW_PC, SW_NPC; `_jig_put(SW*, DW*, w2 piece, pos, const i32 box[6], w5 keep jigsaws)` -> 1: jigsaw blocks, `/place jigsaw`. `_sg_start(SW*, w1 structure, w2 cx, w3 cz)` -> SR*, `_sg_start_put(SW*, DW*, SR*, box of a chunk)`, `_sg_start_free(SR*)`: `/place structure`. `sgplace.s` uses them | the WT's own, between chunks |
| `_sg_place_jigsaw(LVL*, cstr pool, cstr target, w3 levels, const i32 pos[3], w5 keep jigsaws)` -> 1/0; `_sg_place_structure(LVL*, w1 number of _sg_find, w2 cx, w3 cz)` -> 1, 0, -1 a chunk is not loaded (`sgplace.s`): `/place`, Generate, in the running world with block entities, ticks and mobs. 2 to 50 ms. Pieces are built into copies of the chunks, then every block is set again in the level in the same order (`_sg_set`, `_sg_note`) | main |
| `_sg_inside(const WG*, w1 structure, w2 cx, w3 cz, const i32 pos[3])` -> bits: 1 in the start's box, 2 in a piece; -1: call `_sg_hold(WT*, w1 structure, w2 cx, w3 cz)` on a worker first | any |
| `_sg_save(WT*, w1 cx, w2 cz, NW*)`: the compound `structures` {`starts`, `References`} into the open one | worker |
| `_sg_chunk(WT*, chunk*)`: worldgen.s calls it for a finished chunk: `structures` and missing block entities (campfires, sculk) into `CH_SIDE`, 0.07 to 0.3 ms | worker |
| `_sg_flush()`: stream.s calls it after `_save_chunk`: starts whose pieces changed go into the record of their chunk, an unfinished one if there is none | any |
| `_sg_spawns(LVL*, w1 category, w2 x, w3 y, w4 z, w5 bricks below)` -> list, count: `_spawn_structure_fn`, set by `_sg_make`. 2 ns where no structure is, 6 inside one; no lock, no search. `_sg_seen(chunk*, nbt, len)` (save.s) and `_sg_loaded(chunk*)` (stream.s) take the references of a saved chunk (0.03 ms, 0.1 at most; making a start 3 ms at most), `_sg_chunk` those of a new one | main; worker |

**For `/locate` and maps:** a search that finds nothing took 4.0 s at radius 100 for a monument, 1.8 s for a plains village, 0.5 s for a mansion (docs/OPTIMISE.md); nothing at all when no biome of the dimension has the structure. On a worker, with `_sg_locate_stop`; the job must have ended before `_gen_free`.
## Tests
`sh test/sg_build.sh NAME`, then `build/t_sg/NAME`. Reference: worlds and `/locate` answers of a Horizon server (20fba7c), seeds 1234 and -9077, in `build/mpserver/sg0` (deleted for space) and `sg1`; `test/sg_server.py SEED...` makes them again. `sg_compare.py` (needs `t_sgchunk` built) and features 2's `dim_saved.py` read them.

| Test | Result |
|---|---|
| `t_structloc` | 102 of 102 `/locate` answers; 800 of 800 eye positions equal a search through all rings; 4 of 4 strongholds where vanilla has them |
| `t_structure`, `t_jigsaw` | 3,840 of 3,840 columns' first free height; 76 of 76 saved jigsaw layouts, 5,538 pieces; 245 of 245 saved starts again through `_sg_start`, 2 of 2 cities through `_jig_layout` |
| `tools/pack/check_structure.py` | 1,511 templates, 249 pools, 2,287 elements, 52 structures, 21 sets: 0 wrong |
| `sg_compare.py`: references of a chunk, in order | 6,689 equal, 0 unequal |
| saved starts; their pieces, every field | 279 equal, 1 unequal; 18,545 equal, 1 unequal |
| blocks inside pieces | 4,062,275 equal, 579 unequal |
| block entities with loot table and seed, temple cellars included | 3,042 equal, 107 unequal |
| entities at the same place | 555 of 580 saved; others had moved |
| `dim_saved.py`, whole chunks (features 2) | nether 968 of 968, End 242 of 242, overworld 10,868 of 10,890 |
| `sg_spawns.py` (`t_sgspawn`): lists of all 52 structures; which list holds at every block of 25 chunks around 12 starts, 8 categories, over bricks or not, new and loaded | 0 different; against `_sg_inside`, not against Horizon |
| `sg_save.py`: 102 places built in one go or with a restart in between | 0 differ; 10 of 54 do when the saved structures are thrown away |

The full run came before the last change (rings nearest first); temples and strongholds were run again after it, with the same result. After the faster search (climate.s, structure.s) 250 chunks around ten structures were the same bytes as before it, and 714 searches the same answers.
**The 579 blocks**, causes read from the kind of block, not proven one by one: 351 bubble columns, 93 glow lichen (post-processing), 29 plants, snow and flowing water (a running server); 46 in a mineshaft at the world spawn and 1 beside it (loading order not known; also 2 block entities and the unequal start and piece), 59 in player worlds (order roughly known). Counted apart, not as equal: 2,868 fences and stairs and 181 fluids updated after placing. The other 105 block entities were campfires and sculk blocks without one; `_sg_chunk` adds them since, the 107 was not counted again.
## In the running game
`e2e_structure.py OUTDIR PART...` (seed 1234, `DIM_OPEN=1`). Every part makes its own world and ends by itself; seconds: killed 4, village 4, outpost 4, outpost_loaded 4, bastion 3, fortress 6, fortress_loaded 6, monument 5, hut 18, city 5, chambers 5, locate 2, proto 3 (needs `build/mpserver/sg1`). `sg_load.py OUTDIR` after `village`.
- Village: 10 villagers, golem, cat, 3 chest minecarts, each once after a kill before the first save, after saving and after reopening. Outpost: 2 allays, 1 golem. Bastion: 24 piglins, 6 brutes. Two unfinished chunks of a Horizon world finish, their minecarts once.
- Who spawns: outpost 9 to 23 pillagers at a time, new and loaded chunks. Fortress, new and loaded: 71 and 76 wither skeletons and blazes in 4,000 ticks, 71 and 75 first seen inside a piece (other mobs removed every 100 ticks; left alone, zombified piglins fill the cap). Monument: 159 guardians, none outside its box, 3 elders. Hut: witch and cat at the start, 11 more witches in 18,000 ticks at night and nothing else in it. Ancient city: 0 monsters in it, 1,556 around it in 1,200 ticks. Trial chambers: 0 in its pieces, 2,074 around; 16 trial spawners, 25 vaults, a spawner's mob came. `/locate`: the same distance as the Horizon server for 46 of 46 overworld structures of seed 1234.
- `sg_kill.py`, the game killed at random moments around the first batch of a village's entities, twice a trial: 32 trials, 64 kills, 0 lost, 0 twice; save.s without the fix loses some (6 trials, 4 failed, 27 lost). save.s now carries a record's old entity list over until the entities are on disk themselves.
- The Horizon server opens the world: 67 chunks with equal `structures`, 15 of 15 entities in the chunks it loaded once; 1 of 6,615 blocks of a pyramid differs (a plant).

- `sg_place.py` (a test build with `t_sghook.s`): `/place` in the running world next to the Horizon server, same seed and places. Same answer 9 of 9: seven placed (two villages, city, igloo, hut, monument, mansion), outpost and pyramid refused by both. In 11 x 11 chunks around each, 6,000 to 86,000 natural blocks (trees, plants, ores, dripstone: random from run to run) were set aside; next to a structure's own blocks these are only such things too. Of the rest differ: hut 0, city 25, monument 54, mansion 78, village 148, taiga village 262, igloo 348: by their kinds paths over random plants, the monument's random columns and sponges, an igloo one tree higher, foundations over seagrass, a dungeon beside it; of fences, walls and ladders one fence, beside a tree. Mobs are the same but for what moved. Block entities: ours also has empty entries (campfire, comparator), a banner's empty `patterns`, trial spawners' `spawn_data`; the mansion's chests have their `LootTable` and the server's have none, because it was frozen before it handled them (read from the code).
- Also there: twice at one place, unknown names, not loaded, jigsaw blocks kept, a Nether fortress (46 chunks with its fences where none was), saved and opened again. Chunks made afterwards by the same worker equal those of a game that placed nothing, but for the state of 8 leaves.
## Missing, not tested
- Missing: chunk aliases and mods' structure types. Where two structures with lists for the same category overlap, a new and a loaded chunk may order them differently.
- Mobs are finalized when the chunk is first shown, with the game's random and not the generator's, so equipment and variants are not vanilla's for the seed. Camps' cushions are no entity of the game yet: their NBT is kept as the generator made it, without UUID.
- `/place jigsaw` from a command block, inside a tick: one small pool (an iron golem) worked, run by the commands agent. Not tested: `/place structure` that way, either from a function; the light after placing against Horizon's; a bastion placed by its pool (only that the call returns); badlands mineshafts, desert wells; the store of starts with several threads or full; what the loot tables roll; a world opened in Minecraft itself.
