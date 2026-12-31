# Loot and mining

Files: `tools/pack/loot.py` (compiler), `src/loot.s` (interpreter), `src/mining.s`, tests `test/t_loot.s`,
`test/t_mining.s`. Rules come from `reference/horizon`: `crates/horizon-world/src/loot.rs`, `loot/fill.rs`,
`loot_conditions.rs`, `level/removal.rs`, `crates/horizon-items/src/{items,mining,random_sequences}.rs`,
`crates/horizon-client-render/src/effects.rs`, `crates/horizon-client/src/game/{items/hand,blocks/block_breaking}.rs`.

## 1. Using it

Once, after `_pack_open`: `_loot_init()`, then `_mine_init()`. Both return 0, or -1 without a usable pack.

### In every context
Start with `_loot_ctx_init(LC)` and set `LC_LEVEL`, `LC_POS` with `LCF_POS`, `LC_SEQS` and `LC_BIOME` (the biome at that
position). Without them location and biome checks are false, and without any random the roll returns -1. Tables with
exploration maps (some chests, trades) also need `LC_MAPFN`.

### A player breaks a block
While digging, add up `_mine_progress(state, tool, head, VT*, flags)` every tick; the block breaks at >= 1.

The order of the break matters, because wear and experience draw from the same level random and the drops must see the
tool before it wore. From Horizon's `game.rs` `break_block_as_player`, `blocks/player_destroy.rs`, `blocks/spill.rs`
`block_dropped`:
```
1  copy the held stack with _item_copy             this copy is `held` below
2  keep the block entity's components (LC_BECOMPS) and sherds (LC_DYN), while it still stands
3  double plants only: roll _loot_block now        the table looks at the other half
4  remove the block
   creative: stop here, no drops, no wear
5  harvest = _mine_harvest(held stack, state)      before it wears
6  _mine_hurt(held stack, state, level random, 0)  2 = it broke
7  if harvest: _loot_block(LC) with LC_TOOL = held, LC_STATE, LC_THIS = the player, LC_POS = the block's middle
8     spawn the stacks: each position draws from the level random. So collect them first, spawn after the roll
9     _mine_xp(state, held, level random), split with _xp_orb until nothing is left
10 _item_clear the copy
```
emit must copy each stack with `_item_copy`. An explosion sets `LC_RADIUS` and no tool.

### A mob dies
`_loot_entity(LE, EN)` for the victim, the attacker and the direct attacker (the arrow). Fill in the facts an EN does not
carry (cube size, colour, variant, captain, sheared, open water, vehicle). Set `LC_THIS`, `LC_ATTACKER`, `LC_DIRECT`,
`LC_DAMAGE`, and `LCF_PLAYER` if a player hurt it recently. The table is `ET_LOOT - 1`; sheep, chickens and the like
reach their sub-tables by themselves.

### A chest is opened for the first time
`_loot_fill(LC, _loot_find("minecraft:chests/..."), slots, n)` with `LC_THIS` and `LC_LUCK` of the player. It uses
only empty slots, up to 256. A chest whose `LootTableSeed` is not 0 passes an LR seeded with it in
`LC_RNG` (`game/world/container_loot.rs`).

### Empty stacks
Vanilla's splitter hands on stacks whose count came to 0 or below, and every receiver ignores them. Here emit only gets
real stacks. `LCF_EMPTY` turns the others on, as Horizon's `roll_entity` returns them; the fixture test uses it.
`_loot_fill` always ignores them. They cost no draws either way.

### Which random
`LC_RNG` if set (`LC_RNGKIND` 0 = LR, 1 = XR). Otherwise the table's `random_sequence` from `LC_SEQS`. Otherwise the
random of `LC_LEVEL`. With none of them the result is -1. `LC_SEQS` belongs to the world: `_loot_seq_init(SQ, seed)`,
save with `_loot_seq_each`, load with `_loot_seq_put(SQ, id, lo, hi)`, end with `_loot_seq_free`. An SQ is not locked:
use it from one thread.

### Ownership
Emitted stacks and their components are on loan until emit returns. Everything the context points at stays the
caller's and is only read. `_loot_fill` gives the stacks to the slots. A running roll keeps all its state on the
caller's stack or in blocks it frees, so rolls may nest and run on several threads (with separate randoms).
`_loot_bind`, and so `_loot_init`, follows every reference, string, count and list of all programs once and refuses the
pack if one leads outside; rolls trust them after that. `_mine_init` checks that every tool's rules lie in SEC_TOOLRULES.

## 2. Exports

### loot.s
| function | result |
|---|---|
| `_loot_init()` | 0, or -1 without usable tables |
| `_loot_bind(const LT*, w1 n, data, x3 bytes, names)` | 0 or -1. Tables from elsewhere (tests) |
| `_loot_find(cstr)` | table index or -1 |
| `_loot_ctx_init(LC*)` | nothing known |
| `_loot_entity(LE*, const EN*)` | type, living, on fire, baby, main hand |
| `_loot_run(const LC*, w1 table, fn emit(ctx, const SK*), ctx)` | 0 done, 1 cut short (where vanilla throws), -1 no table or no random |
| `_loot_block(const LC*, emit, ctx)` | the same for the block of `LC_STATE`; 0 if it has no table |
| `_loot_fill(const LC*, w1 table, SK *slots, w3 n)` | stacks placed, or -1 |
| `_loot_seq_init(SQ*, i64 seed)`, `_loot_seq_free(SQ*)` | |
| `_loot_seq_get(SQ*, cstr)` | XR*, made at first use |
| `_loot_seq_put(SQ*, cstr, u64 lo, u64 hi)` | |
| `_loot_seq_each(SQ*, fn(ctx, cstr, const XR*), ctx)` | |
| `_loot_xp_rule(w0 block)` | `{u32 block, u32 kind, i32 min, i32 max}*` or NULL |

### mining.s
A NULL or empty tool is a bare hand. Flags: `MF_SUBMERGED` 1 (eyes in water), `MF_GROUND` 2 (standing).
| function | result |
|---|---|
| `_mine_init()` | 0 or -1 |
| `_mine_tool_speed(const SK*, w1 state)` | s0, the tool's rule, 1.0 for a hand |
| `_mine_correct(const SK*, w1 state)` | 1 if the tool's rules make it drop |
| `_mine_harvest(const SK*, w1 state)` | 1 if it drops with this (no tool needed, or correct) |
| `_mine_mods(MM*, const SK *tool, const SK *head, const VT*, w4 flags)` | fills MM |
| `_mine_speed(s0 tool speed, const MM*)` | s0 |
| `_mine_rate(s0 hardness, w0 harvest, s1 speed)` | s0 progress per tick |
| `_mine_progress(w0 state, const SK *tool, const SK *head, const VT*, w4 flags)` | s0 progress per tick, all of the above |
| `_mine_ticks(s0 progress)` | ticks, 0 = at once, -1 = never |
| `_mine_submerged(LVL*, d0, d1, d2 eye)` | 1 if the eyes are in water |
| `_mine_wear(const SK*, w1 state)` | points lost, before unbreaking |
| `_mine_unbreak(const SK*, w1 points, LR*)` | points left |
| `_mine_hurt(SK*, w1 state, LR*, w3 creative)` | as `_item_hurt`: 0 unchanged, 1 damaged, 2 broke |
| `_mine_xp(w0 state, const SK *tool, LR*)` | experience, 0 = none |
| `_xp_orb(w0 value)` | size of the next orb |

MM (32 B): `EFF` f32 0, `HASTE` f32 4, `FATIGUE` f32 8, `BREAK` f32 12 (block_break_speed, 1.0), `SUBMERGED` f32 16,
`FLAGS` u32 20.

## 3. Structures of loot.s
The symbols are at the top of `src/loot.s`; copy the ones you need.

**LC**, loot context, 160 B
| offset | symbol | meaning |
|---|---|---|
| 0 | `LC_LEVEL` | LVL*: location checks and the last choice of random |
| 8 | `LC_POS` | f64[3], needs `LCF_POS` |
| 32 | `LC_RNG` | LR* or XR* or NULL |
| 40 | `LC_RNGKIND` | u32 0 = LR, 1 = XR |
| 44 | `LC_STATE` | i32 block state, -1 none |
| 48 | `LC_TOOL` | const SK* or NULL |
| 56 | `LC_LUCK` | f32 |
| 60 | `LC_RADIUS` | f32 explosion radius, 0 = no explosion |
| 64 | `LC_BIOME` | i32 biome id, -1 unknown |
| 68 | `LC_DAMAGE` | i32 damage type id, -1 none |
| 72 | `LC_FLAGS` | `LCF_POS` 1, `LCF_PLAYER` 2 (killed by a player), `LCF_EMPTY` 4 (emit also gets empty stacks, see below) |
| 80 | `LC_THIS` | const LE*: the entity, or who opened the chest or broke the block |
| 88 | `LC_ATTACKER` | const LE*: the killer |
| 96 | `LC_DIRECT` | const LE*: the arrow, or the killer again |
| 104 | `LC_BECOMPS` | const CM*: components of the block entity |
| 112, 120 | `LC_DYN`, `LC_NDYN` | const SK*, u32: sherds of a decorated pot |
| 128, 136 | `LC_MAPFN`, `LC_MAPCTX` | fn(ctx, const LM*, SK *out) -> 1 if found, and its ctx |
| 144 | `LC_SEQS` | SQ* or NULL |

**LE**, one entity, 48 B: `TYPE` u32 0, `FLAGS` u32 4 (`LIVING` 1, `FIRE` 2, `BABY` 4, `CAPTAIN` 8, `SHEARED` 16,
`OPENWATER` 32), `CUBE` i32 8 (size 1, 2, 4), `COLOR` u32 12 (dye order), `VARIANT` u32 16 (chicken, frog: 0
temperate, 1 warm, 2 cold; mooshroom: 0 red, 1 brown), `MAIN` const SK* 24, `VEHICLE` const LE* 32.

**LM**, a map to look for: `DEST` cstr 0 (structure or #tag), `DECOR` cstr 8, `ZOOM` u32 16, `RADIUS` u32 20 (chunks),
`SKIP` u32 24 (skip known chunks).

**SQ**, random sequences, 32 B: `SEED` i64 0, `SALT` i32 8, `FLAGS` u32 12 (1 world seed, 2 sequence id), `HEAD` 16.

## 4. The compiler
- `compile(ctx) -> (data, spans)`: the hook of `tools/pack/build.py`, table order from `ctx.loot_names`.
- `compile_loot(jar_path, ids=None) -> (names, data, spans)`: names sorted by their bytes; spans are (byte offset,
  bytes) for `LT_OFF`, `LT_LEN`.
- Tags are stored in vanilla's own order, worked out from the JSON. It is the order SEC_RECDATA lists (directory word
  2); all 761 block, item, entity type, biome, damage type and enchantment tags were compared once. loot.s never
  draws from the sorted SEC_TAGIDS.
- `python3 tools/pack/loot.py [--jar JAR] [--json FILE] [--pack-ids] [--list] [--dump TABLE] [--xp] [--bundle OUT]`.
  Output derives from the player's jar: below `build/` only.

`ids` needs `ids.id(registry, name) -> int` for item, entity_type, enchantment, biome, damage_type, and
`ids.block(name) -> (id, first state, state count, [(property, [values], stride)])`. None makes ids up.
Anything loot.s cannot run raises `Unsupported` and fails the whole compile; nothing is dropped silently.

## 5. SEC_LOOTDATA
Little-endian u32 words, then strings and blobs. A *reference* is a word index from the start, 0 = none. A *string* is a
byte offset into the program's own strings (not SEC_STR). A node only refers to nodes written before it, except by
table index, so there are no loops; the checker relies on it. A *list* is `[n, items...]`. f32 are stored as bits. Equal
nodes are shared, except tables: the interpreter recognises a table inside itself by its address.

Header, 24 words: 0 magic `LOOT` (0x544f4f4c), 1 version (1), 2 words, 3 byte offset of the strings, 4 their length,
5-6 enchantments (reference, n), 7-8 smelting (reference, n), 9-10 block experience (reference, n), 11 most candidates
of any pool, 12 book, 13 enchanted_book, 14 suspicious_stew, 15 goat_horn (item ids), 16 the instrument a goat horn
has by itself (string), rest 0.

- Enchantment, 12 words, by id: name, weight, max level, min cost base, per level, max cost base, per level, items
  list, primary items list or 0, exclusive list, 1 if it works in a hand, 0.
- Smelting row: item, result, count; sorted by item. Block experience row: block, kind, min, max. Kind 0 = min +
  bound(max - min + 1), 1 = always min, 2 = spawner. These rows are read from the constants in the jar's `Blocks` class.

**Table** `[functions, sequence name or 0, n, pools...]`, what `LT_OFF` points at.
**Pool** `[condition, functions, rolls, bonus rolls or 0, n, entries...]`.
**Entry** `[op, condition, functions, weight, quality, args...]`

| op | entry | args |
|---|---|---|
| 0 | empty | |
| 1 | item | item |
| 2 | tag | item list, expand |
| 3 | loot table | table *index* |
| 4 | inline table | table reference |
| 5 | dynamic (sherds) | 0 |
| 6, 7, 8 | alternatives, sequence, group | n, entries... |

**Number** `[op, a, b]`: 0 int constant, 1 int uniform (min, max), 2 binomial (n, p), 3 float constant, 4 float
uniform (min, max). The compiler picks int or float by the field, because they draw differently.

**Condition** `[op, args...]`, reference 0 = always

| op | condition | args |
|---|---|---|
| 0, 1 | all, any (stop early) | n, conditions... |
| 2 | not | condition |
| 3 | survives_explosion | |
| 4 | random_chance | float number |
| 5 | table_bonus | enchantment, n, chances... |
| 6 | block | first state, states, n, {stride, values, index}... |
| 7 | tool item | item list |
| 8 | tool enchantment | enchantment list, min, max |
| 9 | entity | 0 this, 1 attacker, 2 direct attacker; predicate |
| 10 | block at offset | dx, dy, dz, block condition |
| 11 | biome | biome list |
| 12 | killed_by_player | |
| 13 | chance with enchantment | enchantment, chance without, base, per level above first |
| 14 | damage source | direct predicate or 0, source predicate or 0, n, {damage type list, expected}... |

**Predicate** `[op, args...]`: 0 all (n, predicates), 1 type (list), 2 flags (mask, wanted), 3 main hand enchantment
(list, min, max), 4 vehicle (predicate), 5 cube size (min, max), 6 colour, 7 variant. The compiler puts a type test in front
of the colour, variant and sheared tests: on any other entity the component is missing and nothing matches.

**Function** `[op, condition, args...]`

| op | function | args |
|---|---|---|
| 0 | set_count | number, add |
| 1 | explosion_decay | |
| 2 | apply_bonus ore_drops | enchantment |
| 3 | apply_bonus uniform | enchantment, multiplier |
| 4 | apply_bonus binomial | enchantment, extra, probability |
| 5 | limit_count | min, max |
| 6 | copy_components (block entity) | n, names... |
| 7 | copy_state | first state, states, n, {name, stride, values, value names}... |
| 8 | set_stew_effect | n, {effect, ticks per unit, number}... |
| 9 | constant component (set_potion, set_name, set_components) | name, NBT type, blob, bytes |
| 10 | enchant_randomly | enchantment list, only compatible |
| 11 | enchant_with_levels | enchantment list, number |
| 12 | set_enchantments | add, n, {enchantment, number}... |
| 13 | set_damage | float number, add |
| 14 | exploration_map | destination, decoration, zoom, radius, skip |
| 15 | filtered (is it a filled map) | functions on pass, functions on fail |
| 16 | discard | |
| 17 | set_instrument | n, names... |
| 18 | set_ominous_bottle_amplifier | number |
| 19 | enchanted_count_increase | enchantment, float number, limit |
| 20 | furnace_smelt | |

## 6. What is proven, and by what
- **By values from Horizon's own tests**: some chest fills, sequences and drops (`loot_fill_tests.rs`, `loot.rs`,
  `loot_query_tests.rs`) and the break times of `mining.rs`. The tests name the source beside each value.
- **By a second reading of the same rules**: `test/t_loot_ref.py` walks the jar's JSON in Python. Each table is
  rolled in 13 contexts; stacks, enchantments, damage and the final random state must agree. The same script checks
  every block against 12 tools. This proves the assembly does what I read in Horizon, **not** that Horizon does it.
- **By Horizon itself**: `docs/oracle/loot.md`, recorded by `tools/oracle2/src/client/loot.rs` into `build/fixtures2/`. All
  17,059 block drops, 464 chest fills and 5,024 of 5,056 entity, gameplay and shearing rolls agree in stacks, order,
  damage, number of components, enchantments, potions and final random state. The 32 left out are `shearing/mooshroom`,
  see below. The experience of all 24 blocks that give some, and speed, drops and progress of all 15,732 block and tool
  pairs agree too. Not covered by these files: component contents other than enchantments and potions, luck, block
  entities, biomes other than plains, frogs as killers, captains, open water, haste, fatigue, water, wear.
- **Memory**: in the comparison the programs lie against an unreadable page, once at their end and once at their
  start. The invented programs were also bound with one bit of each
  word flipped (bits 0, 1, 3, 30, 31). Every one accepted with a low bit wrong was rolled without a fault. Those accepted
  with bit 30 or 31 wrong were not rolled: they may ask for billions of items.

## 7. Differences and gaps
- `apply_bonus` draws even without a tool (level 0), as Horizon does. Vanilla skips it.
- The mooshroom variant predicate works. Horizon answers false, so the fixture comparison leaves those tables out.
- Vanilla throws when enchantment weights add up to more than an i32. Not checked; its own data cannot reach it.
- Enchantments of an attacker are read from the main hand only.
- `location_check` without level or position is false.
- `exploration_map` needs `LC_MAPFN`. Without it no map is found, and vanilla's tables then discard the item.
- Mods: no global loot modifiers, no hooks, and only what vanilla's tables use. Data packs need a new compile.
- mining: a `minecraft:tool` component on the stack itself is ignored, only the item's default counts.
- mining: `block_break_speed` is 1.0 unless the caller changes `MM_BREAK`.
- `_mine_ticks` is ceil(1 / progress). A client adding up f32 progress may differ by one tick.
- Statistics (blocks mined, items broken) are not counted here.
