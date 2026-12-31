# Animals (`src/passive.s`)

Status: all 14 types are written: pig, cow, sheep, chicken, wolf, cat, rabbit, squid, cod, salmon, bat, horse (not ridden), villager (a placeholder that stands, strolls and flees) and iron golem. Tested on stand-ins, and the main scenarios again over the real `entity.s`, `itement.s`, `item.s`, `loot.s`, `aicore.s` and `path.s`. Not compared with an oracle fixture: "H" in the tests marks values from Horizon's own tests, the rest was worked out from the source.

Another file gets the layout with `.set PASSIVE_DEFS_ONLY, 1` and `.include "../passive.s"`.

## Exports
| Function | Meaning |
|---|---|
| `_passive_init(void)` | Once, after `_pack_open`, `_jm_init`, the entity and AI init. Looks up every name and registers the 14 types |
| `_passive_new(EN*)` -> EN* | The constructor's part. Runs by itself at the first tick, click, finalize or load. Safe to repeat |
| `_passive_finalize(EN*, LVL*, w2 reason)` | Spawn finalisation of a lone animal. Not for a loaded one |
| `_passive_finalize_g(EN*, LVL*, w2 reason, x3 group)` | The same for a pack: 32 bytes, zeroed before the first member, then passed to each |
| `_passive_interact(EN*, const SK *held or NULL, LVL*)` -> w0 | A player's click, codes below |
| `_passive_tick(EN*)`, `_passive_hurt(EN*, w1, s0, x2)` | Registered with entity.s |
| `_passive_breed(EN *parent, EN *partner)` -> EN* child | The end of the breeding goal |
| `_passive_shear(EN *sheep)` | For a player's shears. Does not check that the sheep has wool, or is grown |
| `_passive_try_shear(EN*, fn(name) -> XR*)` | A dispenser checks the species, age and wool. Returns 1 on success |
| `_passive_set_age(EN*, w1)`, `_passive_age_up(EN*, w1 seconds, w2 forced)` | Below 0 is a baby, above 0 a breeding pause |
| `_passive_voice(EN*, w1 K_*)` | A sound of its species, variant and age, at the drawn pitch |
| `_passive_owns(w0 type)` -> 1 | It runs that entity type. For a dispatcher between this file and hostile.s |
| `_passive_xp(EN*)` -> w0 | Experience for a kill by a player, drawn from its random: 1..3, 10 for a chicken jockey's chicken, 0 for babies, bat, villager, golem |
| `_passive_set_tame(EN*, w1)` | Tame or wild, with the health that goes with it |
| `_passive_rabbit_kind(EN*, w1 0..5 or 99)`, `_passive_salmon_size(EN*)` | After a change of the variant: the killer's armor and goals, the salmon's box |
| `_passive_nbt_write(EN*, NW*)`, `_passive_nbt_read(EN*, const NV*)` | The species' own fields in the open compound |

Results of `_passive_interact`. The caller leaves a creative player's stack alone.
| Code | Meaning |
|---|---|
| 0 | pass on |
| 1 | used: swing |
| 2 | consumed: swing, take one item |
| 3 | swapped: swing, take one item, hand over the stack in `_passive_give` |
| 4 | tool: swing, wear the held tool by 1 |
| 5 | the click ends without a swing |

## What main.s may set
| Symbol | Meaning | Default |
|---|---|---|
| `_passive_biome_fn` | fn(LVL*, w1 x, w2 y, w3 z) -> biome id or -1. PARITY.md has no biome lookup | none: temperate animals |
| `_passive_orb_fn` | fn(LVL*, w1 amount, d0 x, d1 y, d2 z): an experience orb | none: no orb |
| `_passive_event_fn` | fn(EN*, w1 entity event): 18 hearts, 10 a sheep lowers its head, 1 rabbit hop, 4 golem swings, 6 and 7 taming, 8 and 56 a wet wolf starts and stops shaking, 11 and 34 poppy, 19 squid | none |
| `_passive_hurt_player_fn` | fn(x0 1, w1 damage type, s0 amount, x2 EN *attacker) -> 1 if it hurt | none: no harm to players |
| `_passive_toss_player_fn` | fn(d0): a golem's blow adds d0 * (1 - knockback resistance) to the player's upward speed | none |
| `_passive_owner` | OW: what the owner's pets know of them, see `OW_*` in the file | 0: nobody |
| `_passive_player_uuid` | 16 bytes like EN_UUID: who clicks | 0 |
| `_passive_mob_drops`, `_passive_mob_griefing` | u32 game rules | 1 |

## State in EN_DATA0
| Offset | Type | Meaning |
|---|---|---|
| 280 | u8 | species + 1, 0 = not constructed |
| 281 | u8 | variant: pig, cow, chicken 0 temperate, 1 warm, 2 cold; wolf, cat, rabbit, horse coat; salmon size |
| 282 | u8 | horse markings |
| 283 | u8 | sound variant, in registry order |
| 284 | u8 | wool or collar colour, DyeColor order |
| 288 | u32 | 1 sheared, 2 tame, 4 ordered to sit, 8 sits, 16 age locked, 32 left handed, 64 has an owner, 128 has a feeder, 256 bred, 512 built by a player, 1024 chicken jockey, 2048 from a bucket |
| 292 | i32 | age |
| 296 | i32 | love ticks |
| 300, 304, 308 | i32 | forced age, forced age particles, golden dandelion ticks |
| 312, 316 | i32 | ambient sound timer, anger ticks |

EN_EXTRA: owner UUID +0, feeder UUID +16, follow range bonus f64 +32, then 40 bytes per species from +40. The `U_*` names at the top of `src/passive.s` give the layout of each, with what a model needs: wings, head and jump clocks, tentacles, the bat's hanging, rearing, arm swing and poppy.

A new animal has `EN_SPEED` 0 until its AI sets it, also after loading. A speed of 0.7 (cod, salmon, squid, bat) is the exact double, not the widened float.

## What main.s must do
1. In this order: `_pack_open`, `_jm_init`, `_proj_init` (the squid uses its atan2 table), `_ent_init`, `_itement_init`, `_ai_init`, `_passive_init`.
2. Register the save functions: `_entsave_register_named("pig cow sheep chicken wolf cat rabbit squid cod salmon bat horse villager iron_golem", _passive_nbt_read, _passive_nbt_write, 2)`.
3. `_spawn_finalize_fn` points at `_hostile_finalize` alone. Give it a function that asks `_passive_owns(EN_TYPE)` and calls `_passive_finalize` for these types. It gets no group, so the members of a natural herd are finalised one by one. For vanilla's shared herd data `spawn.s` would have to keep 32 zeroed bytes per pack and pass them to `_passive_finalize_g`.
4. Before the entities tick: `_ai_player`, `_ai_world`, `_passive_owner`, `_passive_player_uuid`.
5. On a right click: `_passive_interact`, then act on its code. Level time (`LVL_TIME`) must advance: melee and anger count on it.
6. On a death (`_ent_g` + `G_DEATHHOOK`), unless it is a baby or `_passive_mob_drops` is 0: roll as "A mob dies" in PARITY-loot.md says, with attacker, direct attacker, damage type and `LCF_PLAYER`. After `_loot_entity` add `LE_COLOR` = byte 284, `LE_VARIANT` = byte 281, and `LEF_SHEARED` when 288 has the bit 1. Set `LC_SEQS` and leave `LC_RNG` NULL, or the draw order is wrong. `_passive_xp` gives the experience, and draws from the animal's own random. `ondeath` in `test/t_passive.s` is a small test hook without attacker, player and sequences, not a template.
7. Take `mobs.s` out of the build and send its callers here.

## Simplified or missing
- Pets: the wolf's fear of llamas (the cat on its sleeping owner is in `animal_land_cat.s`), the open-chest check for a cat's seat, biome weather when a wolf gets wet, `angry_at` in the save.
- Rabbit: the goal that climbs powder snow, and the name "The Killer Bunny".
- Bat: hangs from every full block. Vanilla wants a redstone conductor, and the pack has no such flag, so glass counts too.
- Squid: the ink is drawn from its random but not shown.
- Horse: no riding, saddle, armor or inventory. Those clicks pass on. The reader and writer here handle the base values of speed, jump and health. `entsave.s` merges the list `attributes` with its own (see PARITY-spawn.md), not tested together.
- Villager: goals in place of its brain. No trades, job, bed or gossip. It writes no tags, so `entsave.s` keeps a real villager's data.
- Golem: no village: no MoveBackToVillage, DefendVillage or stroll to villagers. ResetUniversalAnger and the copper golem's flower are missing too. What it touches is checked after the shared tick and not inside it.
- Hurt and death sounds play at volume 1, because entity.s fixes the volume. Vanilla: 0.4 for cow, wolf and squid, 0.8 horse, 0.1 bat.
- Fish flop after the shared tick has dropped tiny motions, vanilla before it.

## Tests
The shearing test checks both random streams and wool velocities. A player's shears draw from the level. A dispenser draws the count from `minecraft:shearing/sheep` for every colour, then takes five floats from the sheep for each successful drop. The test rejects the first drop to check that a failed spawn consumes no push draws.

Expected values and their origin are at the top of `test/t_passive.s`. It needs `build/pack/26.4.1.pack` and prints SKIP without it.
```
tools/t.sh passive nbt rng jmath json pack ../test/stub_passive
ASFLAGS="-Wa,-defsym,REAL_ENTITY=1" tools/t.sh passive nbt rng jmath json pack entity itement item loot player ../test/stub_piston blocks ../test/stub_passive ../test/stub_world
ASFLAGS="-Wa,-defsym,REAL_ENTITY=1 -Wa,-defsym,REAL_AI=1" tools/t.sh passive nbt rng jmath json pack entity itement item loot player ../test/stub_piston blocks aicore path ray ../test/stub_passive ../test/stub_world
```
The last two use the entities' real randoms. Their seed is 1, or the number in the environment variable `PSEED`. Drops are checked as ranges over 40 deaths each.

Not linked in any of them: `projectile.s` (libm's atan2 stands in for its table), `entsave.s`, `spawn.s`, `level.s`, `vitals.s`. The save fields are tested with this file's own writer and reader only.
