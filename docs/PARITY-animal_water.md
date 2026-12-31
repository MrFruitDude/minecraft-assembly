# Water and flying animals (`src/animal_water*.s`)

Modules: `animal_water.s` (fish, squid, buckets, what all share), `animal_water_brain.s` (brains: memories, sensors,
behaviours, gates), `animal_water_axolotl.s` (axolotl, tadpole), `animal_water_dolphin.s`, `animal_water_frog.s` (needs
`animal_land_goat.s` for the arc of its leap and the flight from what hurts it), `animal_water_allay.s`, `animal_water_nautilus.s`
(both nautiluses), `animal_water_ghast.s` (happy ghast and ghastling).

Sources: `horizon-client/src/mobs/aquatic.rs`, `mobs/axolotl.rs`, `mobs/animal_brain.rs`, `mobs/dolphin.rs`, `mobs/frog.rs`, `mobs/allay.rs`, `horizon-gameplay/src/allays.rs`, `mobs/nautilus.rs`, `game/mobs/nautili.rs`, `mobs/happy_ghast.rs`, `game/mobs/ghasts.rs`, `mobs/finalize.rs`, `mobs/spawn_selection.rs`, `entity_nbt.rs`,
`game/mobs/pufferfish_player.rs`, `game/mobs/natural_spawning.rs`.

Tests:

- `test/t_animal_water.s` (module; its reference for the packs comes from `test/animal_water_ref.py`)
- `test/t_animal_water_axolotl.s` (module; packs, hits and births against `test/animal_water_ref.py`, the rest arithmetic
  from the Rust source)
- `test/t_animal_water_dolphin.s`, `test/t_animal_water_frog.s`, `test/t_animal_water_allay.s`, `test/t_animal_water_nautilus.s` (module; arithmetic from the Rust source)
- `test/t_animal_water_ghast.s` (module; `test/ghast_reach.inc` holds 160 questions "is the way clear" with the answers of a second
  version written in Python from the Rust source; the rest arithmetic from that source)
- `test/e2e_animal_water.py OUTDIR [PART.. | all]` (the running game, needs the harness build; without parts the short round)
- The module tests were also run from 60 to 100 other random starts each (2026-12-29). What still fails now and then there is the scene, not the
  animal: a frog that strolls out of the slime's sight or needs a second try, a nautilus just above the surface, a ghast beyond the test
  world's edge at 32 blocks. With the fixed start of the tests all pass.
- `test/t_animal_water_trace.s` (module; recordings of Horizon itself, laid out in `docs/oracle/animal_water.md`):
  - `build/fixtures2/aw_trace.bin`: one animal alone for 400 ticks, two seeds each: tropical fish, glow squid and axolotl in water
    and on land, pufferfish, tadpole, dolphin, frog, allay, both nautiluses, happy ghast, ghastling. Position, motion, turning,
    health, air and the state of both randoms are the same bits in every tick (2026-12-29); only an angle of -0 counts as 0.
    The cod of `passive.s` is played too, 300 ticks, and is the same as well since its three fixes there.
  - `build/fixtures2/aw_final.bin`: 704 natural packs of four: left hand, looks, age, sight and the random afterwards are the same.
  - The brain engine also plays the land animals' recordings of sniffer and copper golem (their report, 2026-12-29). Those exercise gate,
    look, move, count, nothing, sometimes, stroll, love, tempt and the sensors living, players, tempt. They do not exercise `_bv_panic`,
    `_bv_swim`, `_bv_walklook`, `_bv_seeplayer` and `_bs_hurt`: there these only stayed quiet.
  - Not in the recordings: fights, food, births, buckets, players using items, brains with something to hunt.

## Calls

| Function | When |
|---|---|
| `_awater_init()` | after `_passive_init` and `_hostile_init`: ids by name, ticks through `_ent_register`, the rest through `_animal_ops_set` |
| `_awater_player()` | each tick after the entities: a blown up pufferfish stings the local player |
| `_awater_alone(EN*) -> w0` | after each mob of a natural pack: 1 ends the pack |
| `_awater_nbt_read`, `_awater_nbt_write` | for `_entsave_register_named` with `ESF_ANIMAL` (32); the axolotl also with `ESF_BRAIN` (64): it writes its own `Brain` |
| `_brain_killed(EN*, x1 attacker)` | from the death hook: an axolotl thanks the player who killed its prey |
| `_brain_support_fn` | set by alive.s: that thanks: regeneration, no mining fatigue |
| `_hghast_hatch(LVL*, x, y, z, facing) -> EN*` | blkgame.s, when a dried ghast has been wet for long enough |
| `_hghast_still(EN*) -> w0` | 1 while a grown one stands still, so that others can stand on it |
| `_lead_ghast(EN *holder)`, `_hghast_holds(EN*) -> w0` | lead.s: something hangs on it by four ends; 1 while so and four ticks after |
| `_hghast_boarded(EN*)`, `_hghast_left(EN*)` | somebody got on, got off |
| `_ent_flat_voice` (entity.s) | the type whose voice has no random pitch and takes no draw |
| `_sky_clouds(w0 dimension) -> s0, s1` (sky.s) | height and alpha of the clouds |
| `_awater_hurt_player_fn`, `_awater_poison_fn`, `_awater_pt_fn` | set by alive.s: hurt the player, poison them, one particle |

Everything else is reached through the table of `animal_land_ops.s` (new, finalize, interact, age, experience, spawn egg
babies, ambient call, bucket).

## State

| Part | State |
|---|---|
| Tropical fish: looks, 22 common kinds, 10 % loners, schools, a loner ends its pack | ported |
| Pufferfish: three sizes, blowing up and down, stings for mobs and the player, poison, tag `not_scary_for_pufferfish` | ported |
| Glow squid: swimming, flight, sparks, ink, 100 dark ticks after a blow by somebody, young from eggs | ported |
| Fish out of water: hopping, sound, suffocating | ported |
| Buckets for cod, salmon, tropical fish, pufferfish: filling, emptying by hand and by dispenser, name, health, flags, looks, size | ported |
| Saving: `Variant`, `PuffState`, `DarkTicksRemaining`, `FromBucket`, age | ported |
| Axolotl: brain, five colours (blue one birth in 1200), hunting and the 2400 ticks without, playing dead, healing, thanks to the player, air on land, breeding, young, golden dandelion, animation words | ported |
| Tadpole: fish goals beside its brain, food, growing, frog with its name after 24000 ticks | ported |
| Buckets for axolotl and tadpole: colour, age, lock, hunger, health, name | ported |
| Dolphin: swimming, leaps, air, drying out, fish as food, leading to treasure, Dolphin's Grace, playing with items, young, hunting in a group when hit | ported |
| Frog: three colours by biome, croak, leap (lily pads and dripleaves preferred), tongue, froglights by colour, food, frogspawn instead of young, steps, saving | ported |
| Allay: item by hand, collecting and bringing to its player or note block, vibrations of note blocks and jukeboxes, dancing, doubling with an amethyst shard, healing, saving | ported |
| Nautilus: taming, food, love, young, air on land, anger, hunting pufferfish, charging, home of a tame one, bubbles, voices, saving | ported |
| Zombie nautilus: as above, never a baby, looks by biome, burning in daylight | ported |
| Happy ghast: floating about, home of 64 or 32 blocks, looking for a clear way for its whole box, snowballs and harnesses as lures, standing still, healing (faster in rain, snow and clouds), voices, saving | ported |
| Ghastling: brain (temptation, following grown animals and players, strolling, panic), food, growing, breathing everywhere, hatching from a dried ghast in water | ported |

## Known differences

- Stings ignore teams. The vehicle's box does not count when the player is stung aboard one.
- The pufferfish does not check whether an armour stand is invisible or a marker.
- Dead fish do not hop.
- Animals from a bucket are kept by `EF2_PERSIST`, so they are saved with `PersistenceRequired` as well as `FromBucket`.
- An animal poured out by a player or dispenser stands exactly in the cell; Horizon looks for the floor first.
- `minecraft:entity_data` and `custom_data` of a bucket are not applied.
- Filling a bucket does not drop a lead and triggers no advancement.
- The squid's event for other players (its beat starts again) is not sent.
- Dolphin's Grace works in the game, by `/effect` and from a dolphin: 0.3205 blocks a tick after 26 ticks, 0.1833 without (`test/e2e_bounce.py`, 2026-12-29).
- The dolphin's search for treasure runs on the main thread. Measured over 4,000 random places in 8 overworld seeds (radius of 50
  regions, 2026-12-29): 0.22 ms on average, 2.2 ms at most; the Nether and the End 0.01 ms. A search that finds nothing would take
  358 ms, but no overworld that the game makes is without ocean structures. Loading of the terrain was not going on beside it.
- The draw for the idle sound comes after the damage, air and effects of the base tick and only while the animal lives, with AI and
  without (`_ent_ambient_fn`), as in `ai.rs` `finish_base_tick`. Only `_lead_tick` comes before it in `entity.s`, after it in Horizon.
- An axolotl that swims when it begins to play dead glides on: its move control rests, the drive only fades by 0.98 a tick (`ai.rs`).
- An axolotl finds no way down to a fish that lies on a flat floor: the cells above a floor are WATER_BORDER, and a path leads down only
  into WATER (`path.rs`). It swims about above it until the fish moves.
- Without a player within 32 blocks an animal strolls no more after 100 ticks. The module tests have no `spawn.s`, which resets that
  clock; where it matters they do it themselves.
- A dolphin that begins to stroll while it is in the air takes a path of one point up there. Its speed is 0 then, and so the path never
  times out (`nav.rs` `do_stuck_detection`): it leaps at that point for good. 1 of 60 in a tank of 15 by 7. By the source the same in
  Horizon; not seen there in a run.
- The angles of a frog's leap are tried in an order of chance that Horizon does not seed: there two games differ as well.
- A frog's spawn egg with the component `minecraft:frog/variant` gives the colour of the biome.
- Frogs and dolphins of another player's world are drawn, but their poses there have not been checked.
- A tadpole that is fed shows no green particles.
- An arrow that nobody shot does not count as an attacker when an axolotl may play dead.
- Of a loaded axolotl's `Brain.memories` only those that Horizon restores are kept: playing dead, the hunting and the
  tempting cooldown.
- An allay picks up an item right after its own tick, not in the later pass of Horizon, and without the flight of the item to it.
- A jukebox's vibration comes at most 19 ticks earlier or later than in Horizon (`blkgame.s` counts from the end of the disc).
- Allay: a note block in a custom dimension is forgotten on saving; who caused a vibration on its way is not saved.
- On a lead a tame nautilus and a happy ghast do not renew their home (`_lead_on`). That the lead itself sets it is `lead.s`'s part.
- Saddle, armour, screen, riding and dash of a nautilus belong to `mount.s` and `mount_nautilus.s`. A drowned that rides one steers it through
  `_jockey_drive` (`jockey.s`); not tested together yet. While somebody steers it, its brain rests.
- Happy ghast: harness, shears, goggles, riding, its four seats and standing on top of it belong to the vehicles' modules; until they are
  in, players, items and mobs fall through it. That it holds a lead with four ends is known (`_hghast_holds`), and `entmodel.s` draws the
  ropes over its harness (`happy_ghast_ropes`).
- A happy ghast in love does not exist, as in Horizon: only a ghastling takes food.
- An allay gives the player who threw an item no credit for it, as in Horizon; a dolphin does. That the player picks up an allay's gift
  is told to the advancements by whoever gives the player items (`survive.s`).
