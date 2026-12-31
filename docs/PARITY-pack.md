# The data pack

`src/pack.s` reads it, `tools/pack/` builds it. `docs/PARITY.md` lists the functions and `src/inc/parity.inc` the records. This file has the rest: how to build, the bytes and lists parity.inc leaves open, and what is simplified.

## Building
`tools/pack/build.sh` is the only command. It exports from the game with Java (cached until the jar or an exporter changes), then writes `build/pack/26.4.1.pack` through a temporary file and a rename. `tools/pack/build.sh --no-export` skips Java and takes about a second: use it after a change in Python. A part that fails leaves its section empty, prints `INCOMPLETE:` and makes the command exit 2; the rest is still published.

`python3 -I tools/pack/check.py` compares the pack with Mojang's data reports, the jar and Horizon's prepared facts, using its own reader. It also writes `build/pack/t_pack.fix`, which `tools/t.sh pack` needs. Run both after a build.

The export uses the official client jar (SHA-1 checked) and the libraries its version file pins, from the player's install (`MCASM_MINECRAFT_DIR` overrides the folder, `MCASM_JDK` the JDK 25). Nothing is downloaded and nothing there is written.

## Hooks for other modules
Plain Python 3, standard library only, loaded from `tools/pack/` if they exist.

- `loot.py`: `compile(ctx)` -> `(data, spans)`. `data` is SEC_LOOTDATA. `spans` is a list of `(byte offset, length)`, one per name in `ctx.loot_names`, in that order. `build.py` writes the LT records.
- `entmodel.py`: `compile(ctx)` -> bytes of SEC_ENTMODELS. Without a `compile`, `build.py` calls `build(models, animations)[0]` with the two exports below.
- `behave.py`: `compile(ctx)` -> bytes of section 28 (SEC_BEHAVE, docs/PARITY-blocks.md).

`ctx` has:
- `ctx.s(text)` -> string offset in SEC_STRINGS (interned)
- `ctx.block(name)`, `ctx.item(name)`, `ctx.ent(name)`, `ctx.reg(registry, name)` -> id, KeyError when unknown
- `ctx.tag(reg, name)` -> TG index; `reg` is the TG_REG number, `name` without `#`
- `ctx.ingredient(json value)` -> ingredient word; `ctx.words(list_of_u32)` -> word index of the list appended to SEC_RECDATA
- `ctx.read(entry)` -> bytes of a file in the client jar; `ctx.names(prefix)` -> sorted entry names
- `ctx.loot_names` -> `["minecraft:blocks/acacia_button", ...]`, the LT order; `ctx.loot_json(name)` -> parsed JSON
- `ctx.export(file)` -> parsed JSON from `build/pack/export`: `core.json` and `states.json` (PackExport), and Horizon's `block-behaviours.json`, `entity-models.json`, `mob-data.json`

Java: every `tools/pack/java/*Export.java` (default package) is compiled against the jar, its libraries and Horizon's test sources, and run as `main({output folder})`. `dev.horizonlab.parity.ParityData.init()` loads the vanilla data pack, tags included. Horizon exporters that write one file are listed in `HORIZON_EXPORTS` in `export.py`.

Horizon's `block-behaviours.json` is made without tags. Its "suffocates" flag (64) is therefore missing for 2,927 states whose block is in `#causes_suffocation`. Use ST+46 bit 8.

## Lookups in pack.s
- Names are full names: `minecraft:stone`, `minecraft:block`. `_json_file` takes the path under `data/minecraft` without `.json`; its text ends with a NUL.
- `_blk_find` and the others use a hash table built at open. `_tag_find`, `_lang_get` and `_json_file` are binary searches. `_st_find`, `_st_get`, `_st_get_str` and `_st_with` compare strings.
- Out of range: `_st_rec` and `_item_rec` give record 0 (air), `_pack_str` gives "", `_tag_has(-1, id)` gives 0, `_pack_sec` gives NULL and length 0 (also for an empty section).
- `_st_find` gives -1 for unknown names, properties and values, bad syntax, and text of 512 bytes or more.
- `_pack_open` checks the header, every section's bounds, whole records, string offsets, first/count pairs, default states, and the block, item, shape, food and tool references. It does not check anything that leads into or out of SEC_RECDATA (RC_ING, RC_RESULT, FD_EFFECTS, EF +12, ingredient lists), tool rules, the other single ids (BK_ITEM, BK_LOOT, BK_SND*, ET_LOOT, ST_SOUND, IT_REMAINDER), or the insides of LOOTDATA, ENTMODELS and BEHAVE. A module that follows those trusts the pack. After a failed open no pack is open.

## Bytes parity.inc leaves open
**ST**
- ST_FLAGS 32768: the outline moves with the block's random offset. 65536: the collision shape moves too. Shapes are stored without the offset.
- ST_COLL, ST_OUTL: coordinates are snapped to 1/64 where they are that close.
- ST_SOUND: sound set id + 1, 0 = none. The set's name is `_reg_name("minecraft:block_sound_set", ST_SOUND - 1)`. BK_SND* is what you normally want.
- ST_RENDER 2: has a block entity and its models have no elements, so only the block entity renderer draws it.
- ST_MAPCOLOR: MapColor id.
- +44 u8: faces with RIGID support, +45 u8: faces with CENTER support (bits as ST_STURDY, which is FULL).
- +46 u8: 1 redstone conductor, 2 signal source, 4 analog output, 8 suffocates, 16/32/64 pathfindable by LAND/WATER/AIR.
- +47 u8: note block instrument, by enum order.

**BK**
- BK_SND*: 65535 = silent. BK_FIRECATCH = ignite odds, BK_FIREBURN = burn odds. BK_LOOT = LT index + 1. BK_BETYPE = block entity type id + 1.
- +56 f32: largest horizontal random offset, +60 f32: largest vertical one (0 = horizontal only).

**IT**
- IT_FLAGS 4: this tool cannot break blocks in creative.
- IT_BURN is for a furnace. Blast furnace and smoker use half, rounded down.
- IT_LANGKEY: the item's own key (`block.minecraft.stone` for blocks). Potions and tipped arrows are named by their contents instead.
- +56 u8: compost chance in percent. +57 u8: durability lost per attack. +58 u8: brewing fuel uses.

**FD** also covers consumables that are not food (potions, milk); they have FD_ALWAYS = 1 and nutrition 0.
- FD_EFFECTS is a word index into SEC_RECDATA, see below.
- +20 u32: sound id + 1. +24 u8: use animation, by enum order. +25 u8: has particles. +26 u8: 1 for food. +28 u32: item id left over, 0 = none.

**BI**: BI_FLAGS 4 = swamp grass: at block x, z the colour is +40 where the biome info noise at (x * 0.0225, z * 0.0225) is below -0.1, and BI_GRASS elsewhere. +40 u32: that second colour, equal to BI_GRASS in other biomes. +44 u32: dry foliage. A biome without its own sky, fog or water fog colour has its dimension's, then the game's default. Dark forest and badlands grass already have their modifier applied.

**EF** +12 u32: word index into SEC_RECDATA of `instant, n, n x {attribute id, operation, f64 amount as lo, hi}`; the amount is for amplifier 0 and is multiplied by amplifier + 1.

**TG**: ids are ascending, for `_tag_has`. Vanilla's own order, which matters wherever a tag is listed or drawn from (enchanting, tag entries in loot), is in SEC_RECDATA, see below. Registry 7: every other registry's tags, named `registry#name`, for example `minecraft:potion#minecraft:tradeable`.

**SEC_REGISTRIES** has all registries, those from data files too, and `mcasm:creative/<tab>`: what each creative tab shows, in order. `_reg_name("mcasm:creative/building_blocks", 0)` is its first item. `op_blocks` is what an operator with that option on sees; `search` is without it, append `op_blocks` then.

**SEC_JSON** has every JSON file under `data/minecraft` except advancement, loot_table, recipe, structure, tags and datapacks. Whitespace between tokens is removed.

## SEC_RECDATA
u32 words. Word 0 is reserved. Words 1 to 7 are a directory; words 1 and 2 are used so far.

**Potions**: word 1 is the index of `{n, n x index}`, by potion id. Each index leads to `{count, count x {effect id, ticks, amplifier, flags}}` with flags 1 ambient, 2 particles, 4 icon.

**Tag order**: word 2 is the index of `{n, n x index}`, by TG index. Each index leads to `{count, ids in vanilla's order}`; 0 means the ascending order in SEC_TAGIDS is vanilla's.

**Consume effects** (FD_EFFECTS): `{n, n x {kind, payload words, payload}}`

| kind | payload |
|---|---|
| 1 give effects | f32 probability, count, count x {effect id, ticks, amplifier, flags} |
| 2 remove effects | count, effect ids |
| 3 clear all | none |
| 4 teleport randomly | f32 diameter, 1 for directional particles |
| 5 play a sound | sound id |

**Recipes**: at RC_ING come RC_NING ingredient words (parity.inc), then one word with the string offset of the result's components as JSON (0 = none), then for some types:
- smithing trim: trim pattern id
- transmute: min and max material count, 1 if the count adds to the result
- brewing: input potion, reagent potion, output potion, each id + 1 (0 = any or none)

Shaped recipes have empty rows and columns at the edges removed. Smithing always has three ingredients: template, base, addition. RT_SPECIAL stands for every type without an RT number; RC_SPECIAL names it, and `SPECIAL` in `build.py` gives the order of its ingredients. RC_CATEGORY is the enum order.

## SEC_ENCHANTS
n = length / 68. First n u32 name offsets, by enchantment id. Then n records of 64 bytes, all u32:

| at | field |
|---|---|
| 0, 4 | weight, highest level |
| 8, 12 | lowest cost: base, per level above the first |
| 16, 20 | highest cost: base, per level above the first |
| 24 | anvil cost |
| 28 | slot mask: 1 main hand, 2 off hand, 4 feet, 8 legs, 16 chest, 32 head, 64 body, 128 saddle |
| 32, 36 | supported items, primary items: ingredient words (0 = none given) |
| 40 | exclusive set: ingredient word whose tag or ids are enchantments, 0 = none |
| 44 | string offset of the language key |
| 48 | string offset of the name for `_json_file`, for the effects |
| 52 to 60 | 0 |

## Simplified or missing
- Shapes that depend on who touches them use the empty context: scaffolding, powder snow. Shulker boxes are closed. A moving piston has no shape. Their real rules belong in blocks.s.
- `decorated_pot` sounds depend on the state (cracked). BK_SND* has the default state's; ST_SOUND has each state's set.
- Creative tab lists have item ids only. Items that appear once per potion, enchantment or painting repeat without their data.
- Item modifiers other than flat attack, armour, toughness and knockback resistance have no IT field. In this version that is only the locator bar range of 8 head items.
- Enchantment effects stay JSON.
- Parity fields left at 0 for lack of data: none.
