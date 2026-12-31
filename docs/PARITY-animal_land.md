# Land animals (src/animal_land*.s)

Sources: `reference/horizon/crates/horizon-client/src/mobs/{ai,finalize,species,bee,fox,panda,goat,parrot,turtle,polar_bear,
farm,tame,armadillo,sniffer,copper_golem,transport_items,animal_brain,sulfur_cube,cube,wolf}.rs`,
`horizon-gameplay/src/{foxes,pandas}.rs`, `game/mobs/creatures/`.

| Module | What |
|---|---|
| `animal_land_ops` | table entity type -> functions (`AO_*`) that alive, spawn, entsave, itemuse and blkgame ask first |
| `animal_land` | what the species share: constructor, age, love, food, breeding, group spawning, damage, saving |
| `animal_land_bee`, `_fox`, `_panda`, `_goat`, `_parrot`, `_turtle`, `_bear` | one `LS` record each with goals and hooks. A species whose file is not linked is left out |
| `_mooshroom`, `_ocelot`, `_armadillo`, `_sniffer`, `_golem` (copper golem), `_cube` (sulfur cube) | the same. Sniffer and golem run on the brain engine of `animal_water_brain.s` |
| `animal_land_wolfarmor` | wolf armor for the wolf of `passive.s` |
| `animal_land_cat` | `_gl_cat_relax` for the cat of `passive.s`: lies on the bed of its sleeping owner, brings the morning gift |
| `mobstep` | footsteps, swim strokes and the amethyst chime of every mob, called by `_ent_move` |

Another module may add a species: a row in `_land_rows` (weak, `NOROW`) and an `LS` record.

## State
- `EN_DATA0` (40 bytes) is what `entmodel.s` draws: words D0-D7, then the flags at +36 (`LDF_*`; bits from 20 on are the species' own).
- `EN_EXTRA` (80 bytes) is saved state: a UUID, who fed it, follow range bonus, age, love, 20 bytes of the species.
- `AI_USER` (128 bytes of the AI block): what is not saved. An animal without AI has none.

## Hooks of an `LS` record that are not obvious
`begin`: before the living tick, also without AI; 0 = it is gone (the cube's fuse). `gone`: the dead body has just been removed
(the cube splits). `struck`: inside the hit, before its sound. `bucket`: let out of a bucket. `hurt` may answer 2: the hit counts,
but costs no health. `LSF_NOAGEUP`: no `ageUp` from food. `PR_BRUSH` (6): the click wore a brush by 16.

What others ask: `_land_gift(_at)` (a loot table at its feet or a place), `_land_rest` (love ends without a child), `_land_credit`
(did this player feed the parents), `_animal_shear`, `_animal_brush`, `_golem_*` (boss.s builds one, blockplace.s wakes a statue,
passive.s gives the poppy, alive.s closes forgotten chests), `_cube_*` (entity.s: bounce, friction, drag, knockback; explode.s;
dispensers), `_wolf_click`, `_wolf_plate`.
What advance.s is told: bred (`_land_credit`), tamed (parrot), armor sheared off a wolf, and through `_land_picked(EN *item, EN
*animal)` that a fox, panda or sulfur cube took what the player threw.

On a lead (`_lead_on` of lead.s, 1 to 3): a parrot neither lands on a shoulder nor steers after another mob, an armadillo does not
stay rolled up, a sniffer does not sniff, a copper golem does not carry. A bee drops its lead before it enters a hive, a golem that
becomes a statue under `entity_drops`. Shears cut a lead before they shear, so a mooshroom is shorn with the second click; it hands
effects, age and flags to the cow. In passive.s: pets
do not go to their owner while tied up or riding, a rabbit does not idle.

## Set at the start of the program
`_land_init` ends with `_cube_init` and `_golem_init` (weak): they name the slot that a cube's block and a golem's flower are saved in
(`_mount_kind`). It must be known before the first of them is read from a save or a command. What sets an animal's state right after
`_ent_spawn` calls `_land_new` first, or the constructor clears it later.

## Order of the random draws
- Tick: the base tick's own draws -> 1 of 1000 (ambient sound, own random, every tick, through `_ent_ambient_fn`) -> AI -> the growth and heart particles' draws -> the species' step.
- `finalizeSpawn`, level random: species (panda: two genes of 16; fox: one float for the mouth, then what) -> float for a baby
  (not for the first of a group) -> two doubles for the follow range -> float for the left hand.
- Breeding: 1 to 7 experience from the parent's random before the child (fox: after it), then the child's constructor, then
  inheritance (panda: from the child's own random: whose main gene, one of two genes each, 1 of 32 for a new one each).
- Panda tick: sneeze loot -> 1 of 80 to start eating -> each fifth tick 1 of 2, two floats, 36 floats of the crumbs -> past 80: 1 of 20.
- Panda and food on the ground: in its first tick it knows of none (Horizon looks after the mobs' ticks). It looks for the way only once,
  when the sit goal starts, and in the first tick it does not stand on the ground yet: a lazy one would wait there for about 2000 ticks.

## Missing or simpler than Horizon
All: crumbs and other item particles are drawn from the random but not shown; the "take" animation of a pickup; Looting does not
raise the chance of a held item's drop.

Mooshroom: a flower's effects are kept for up to three effects, more only in an edited save.

Armadillo: `_armadillo_scared` is there for the spider's flight, which hostile.s does not ask yet.

Sniffer: a dimension of a data pack counts as the overworld in the list of explored places.

Copper golem: until `mount.s` knows `MK_ANTENNA` (32) a flower that comes from a save or `/summon` is not shown, shorn or dropped (it stays in
the save), and one from an iron golem is not saved. A statue forgets the golem's name; a flower that came from `/summon` always drops at death; a double chest whose golem
went away closes up to 4 ticks later than in Horizon. As in Horizon, a trapped chest it opens gives no power.

Sulfur cube: a projectile's own direction is unknown to it, so it flies away from the shooter, and a burning arrow does not light
it; what it swallows disappears at once, without the short flight; mob effects do not end up in the young when a fuse, not a blow,
killed it. Whether it stays because of its block alone is saved as `PersistenceRequired`.

Wolf armor: it always drops at death, also when `/summon` put it on with the default chance. `/enchant` effects on it are ignored.

Cat: only the player of this program counts as a sleeping owner, not a guest; when it hops off to leave its gift, boats in the way are
not looked at.

Bee: remembers at most 7 flowers it could not reach; the night that sends it home counts only in the overworld; a saved
`angry_at` mob is looked for within 48 blocks every 16 ticks; without AI it saves none of its own fields. Flying speed 0.6 is
vanilla's number, not found in Horizon's source.

Fox: no villages (`StrollThroughVillage` only draws), no climbing on powder snow, others push a sleeping one, chorus fruit
does not teleport it and consume effects other than status effects do nothing; the leash's height is unchecked.

Panda: `PandaSneezed`'s particle is not shown; only the item and count in its mouth are tested to survive a save.

Goat: when ramming it ignores the world border, an axolotl playing dead, a shield that halves the push and invulnerable armor
stands; a grown box after landing tries 8 shifts to the side; no climbing while gliding; `/attribute` changes of attack damage
and jump strength do nothing.

Parrot: drawn on the shoulder at its own size, not 15/16; the flap is no game event. With guests (serve.s) `_land_seat` holds what is the player's: the shoulders, the time of the last landing and the hurt time; `_mobstep_seat` the count of the gallop. Not tried with two players.

Polar bear: the taller box while it rears does not count for hits. The shared target goals do not ask "can it be reached".

Steps (`mobstep`): a ridden horse's gallop counter is not reset on mounting; no flap game events. Camels are untested: summoned
ones did not walk at all.

## Tests
**Against Horizon's own recording** (`test/al_replay.sh OBJECTS [scenes]`, about a second): 88 scenes of its `mob_ai_probe`, tick
by tick: random state, position, velocity, angles, health and age bit for bit, for bees also the nectar and flower counters. All
88 match in full length, except eight that `test/al_scenes.py`
ends early and says why: the probe creates no child (five scenes end at the birth), does not apply the ram's own push (two) and
leaves a picked berry bush ripe (one).
The scenes do not cover everything: in those of sniffer and golem nobody is hurt, there is no water and no young, so panic, swimming
and the young's own behaviours are not compared.
`al_final.bin` (natural spawning's finalize): 14 cases (13 species, the fox also in snow) with 64 seeds each, packs of four: both
random states, hand, baby, genes, horns, coat, held item, age, health and size are equal in all 3584 records.

**Against Horizon's own test values and arithmetic**, in the same program: `cube_launch` (launch_tests.rs, to 1e-9), `cube_rules`
(immune_tests.rs, tnt_rule_tests.rs, two falls with bounces against the independent model `test/cube_fall.py`), `wolf_rules`
(wolf_armor_tests.rs, with the piece's 11 points of armor), `view_rules` (`_land_view`: Entity.calculateViewVector with Horizon's
steps of the sine table; fox and cube use it, the fox with the angles of a tick ago), `cat_rules` (when it comes, where it lies, 60
mornings with gifts, against Horizon's order of draws worked out by hand), `panda_rules` (food that lay there first), `walk_rules`
(cats go on to a bed or chest while it is good).

**In the running game**: `E2E_BIN=<test build> python3 test/e2e_animal_land.py OUTDIR [part..]`, 46 parts, one game after another.
Not played: bee: pollination by itself, crops; fox: defending a trusted player, lying in snow, screech; panda: lying on its back,
sneezing; on a lead: sniffer, rabbit and a parrot's steering. Two players at once. Natural spawning of all of them is untested.
