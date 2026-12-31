# Raids, raiders, patrols, the wandering trader, sieges

| File | What it holds |
|---|---|
| `src/raid.s`, `src/inc/raid.inc` | The rules of raids and their saved form. Knows nothing about the game: the level answers through a table (`RL`), and what has to happen comes back as a list (`AC`) |
| `src/raiders.s` | Raids in the running game: omens, spawning, bar, bells, hero of the village, saving; what every raider knows and does (patrols, banners, celebrating, healing witches) |
| `src/illager.s` | Ravager, evoker with vexes and fangs, illusioner, giant |
| `src/cspawn.s` | The overworld's custom spawners: the trader's clock, patrols, cats of villages, sieges |
| `src/trader.s` | The wandering trader itself. Its offers, menu and voice in a trade are `villager.s` |

Horizon's side, in `reference/horizon/crates/horizon-client/src`: `raid.rs`, `game/mobs/raids/mod.rs`, `mobs/raider.rs`, `patrol.rs`,
`mobs/{illager,illusioner,ravager,vex,witch,trader}.rs`, `game/mobs/{fangs,custom_spawners}.rs`; in `horizon-gameplay/src`:
`wandering_trader.rs`, `cat_spawner.rs`, `village_siege.rs`. The calls are listed at the head of each file.

## How it hangs together

- `_rdr_init` runs last in `_al_init`. It lets `_ill_init` register its types, then wraps tick, hurt and death of all six raiders.
  What a raider knows (raid, wave, patrol target, healing pause) is a record `SR` behind `EN_SR`, made for raiders only.
- All raids tick first (`_raid_run`), then the list of actions is carried out in its order. Raids tick and are saved in the order
  of Java's hash maps, because that order decides the random draws and the file.
- `_rdr_keeps` answers `spawn.s`, which judges despawning between the ticks: a raider in a raid stays, a patrol stays within 128 blocks.
- The custom spawners run once a tick after natural spawning, in the overworld only, in the order trader, patrol, cat, siege. Every
  draw comes from the level's random in the reference's order, also the draw of one player out of one.
- The trader registers after `villager.s`, and its read and write call `_vil_trades_read` and `_vil_trades_write` first.
- In a test build `spawning N` with N above 1 lets only the custom spawners run, and from 3 on their clocks run N times as fast.
  A normal build has neither.

## What is proven, and how

| What | How | Result |
|---|---|---|
| Rules, waves, places, bar, victory, loss, `raids.dat` | `test/raid_ref.py`: a second implementation in Python, every field after every tick, 100 made-up levels and 2000 files | no difference |
| A raid from start to victory, saved and opened in the middle | `test/e2e_raid.py`, in the game | passed |
| Members of all waves on normal (5) and hard (7), a witch healing | `test/e2e_raidhard.py normal`, `hard` | passed, with who rides; pictures looked at |
| Defeat, raiders celebrate | `test/e2e_raidhard.py loss` | passed, pictures looked at |
| Ravager: bite, roar, stun, leaves, shield | `test/e2e_ravager.py` | passed |
| Evoker, vexes, fangs, wololo, illusioner, saving | `test/e2e_evoker.py` | passed |
| Captain drops in 26.4.1 | `test/e2e_evoker.py` checks pillagers and evokers with and without the banner. Only the pillager captain drops an ominous bottle. Both evokers drop a totem. | passed |
| Giant: no goals, sounds, 5 experience, peaceful; far monsters vanish at the right pace | `test/e2e_giant.py` | passed, picture looked at |
| Villagers hide, ring, celebrate | `test/e2e_villagerraid.py`, owned by Villagers | see `PARITY-villager.md` |
| Patrols, the trader's visit and life, the bell's glow, cats, sieges | `test/e2e_spawners.py`, in the game with fast clocks | passed, 30 checks |

The expected numbers of the game tests are read from Horizon's source, not from a running Horizon. The waves' exact places and
draws in the game are proven only through the rules' comparison.

## Known differences and gaps

- **Riders.** On hard, ravagers of wave 5 and 7 carry a pillager, vindicator or evoker. The seat and the steering are `mobride.s`
  (Vehicles); `illager.s` calls its `_ride_drive` before the ravager's own goals, not while it is stunned or roars. Seen in the
  game: a pillager rides in wave 5 on normal and hard, an evoker and a vindicator in wave 7 on hard. They stay on while it walks
  and stand on the ground when it is dead. That they still sit there after a save and a load was not tested.
- **The trader comes without its llamas** until `_csp_llama_fn` is set by the owner of mounts.
- Cats of swamp huts do not come: the running world cannot ask where its structures are.
- The top of a column is vanilla's `MOTION_BLOCKING_NO_LEAVES`. Horizon asks for a full collision shape or a fluid and a name that does
  not end in "leaves"; the two differ for a few blocks.
- Whether a biome lets patrols come is asked of the biome at the block as spawning sees it; Horizon takes the chunk's raw biome.
- The early game (no patrols) is the constant 120000 ticks, not read from the timeline.
- Cheering vindicators and evokers raise their arms (`HDF_CHEER` for `entmodel.s`, the evoker's own pose word); the others only
  jump and shout, as in the reference.
- Missing: the trigger `voluntary_exile`, the flight of a picked-up banner into the hand, raids for guests over LAN, the
  illusioner's celebration sound.
- The crit particles of fangs are shown as vanilla does; Horizon shows them to LAN guests only.
- `/raid` is a developer's command in vanilla and stays out. `_raid_command` exists for tests.
- Not measured: speed and memory of the spawners; villages with more than two villagers in a raid.

## Traps

- A wave may come up to 104 blocks away. A test floor that ends before that lets raiders land far below; more than 112 blocks from
  the centre they leave the raid, and the next wave follows at once. That is the reference's rule. `e2e_raidhard.py` uses 128.
- With the clock frozen at 18000 the siege's one in ten is drawn anew every tick.
- Patrols need a clock of at least 120000 and daylight, for example `time set 121000`.
- `LITS` in `entity.s` takes the bit pattern of a float, not a decimal number.
