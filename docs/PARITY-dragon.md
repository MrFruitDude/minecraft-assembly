# The ender dragon and the end crystals (`src/dragon.s`)

Sources: `game/mobs/dragon.rs`, `game/mobs/dragon/{path,walls,death,crystal}.rs`, `mobs/dragon_contacts.rs`,
`mobs/path_heap.rs`, `game/network/remote_projectiles.rs` (the cloud's particles). Tests: `test/t_dragon.s` (its head has
the command) with `test/dragon_flight.inc`, written by `test/dragon_flight.py`.

## Calls

| Function | When |
|---|---|
| `_drg_init()` | once, after `_bg_init` and the other mob inits; `_boss_init` calls it |
| `_drg_in_box(LVL*, const f64 box[6], EN **out, w3 cap, w4) -> w0` | like `_ent_in_box`, and behind it the body parts of our dragons that meet the box. `w4` 1 leaves the dragon itself out: for whoever aims at something. A part is a record like an entity's; `_ent_hurt` takes it |
| `_drg_is_part(EN*) -> w0`, `_drg_whole(EN*) -> EN*` | is it such a part; the dragon of a part. Only x16, x17 are lost |
| `_drg_healer(EN *dragon) -> EN*` or 0 | the crystal whose beam it hangs on, for the renderer |
| `_drg_phase(EN*) -> w0`, `_drg_set_phase(EN*, w1)`, `_drg_part(EN*, w1) -> EN*` | phases 0 to 10 as in `DragonPhase`; parts: head, neck, body, tail 1 to 3, wings |
| `_drg_puffs(EN *cloud)` | each tick of a cloud with `PJF_BREATH`: what a client sees of it |
| `_drg_crystal_gone(EN *dragon, w1 id, w2 by a player, w3)` | the fight tells its dragon that a crystal is gone |
| `_drg_killed(EN*)` | before `/kill` removes something: a crystal tells the fight (`kill_crystal`); nothing for other types |
| `_drg_end(EN*)` | the dragon is gone, and with it the fight if it was the fight's |

What the fight around it knows is asked through weak functions at the file's end (`_ef_own`, `_ef_first`, `_ef_here`,
`_ef_killed`, `_ef_respawner`, `_ef_crystal_gone`, `_ef_init`); `src/endfight.s` has the real ones. Without it no dragon is the
fight's: it chooses its way as if no crystal stood, gives 500 experience, and opens no portal.

## Bytes

The state of a dragon (`DR`: phase, path, 64 ticks of flight history, eight parts) lies outside its record, at
`EN_EXTRA`+0. `EN_DATA0`: +0 pose, +4 distance to the podium, +16 flap now and before, as entmodel.s reads them.
A crystal: `EN_EXTRA`+4 has a beam, +8 its target (three i32); its base is a flag bit at `EN_DATA0`+36.

## State

| Part | State |
|---|---|
| 24 nodes and the way between them (A* with vanilla's heap order) | ported, tested against values worked out by hand |
| Flight: steering, tilt, drag, history, parts, body rotation, flapping | ported. Two flights with three stops each are the same bit by bit as a second translation in Python. No recording of the game exists |
| All 11 phases, breath, fireballs, charge | ported. Seen in the game: circling, strafing with fireballs, landing, breath, charge. A sitting dragon's breath takes 3 points, a fireball's cloud 6 every 20 ticks |
| Damage: a quarter plus one except at the head, none by arrows while it sits, thrown out of sitting after 50, only by players and blasts | ported, tested with Horizon's test values |
| A fireball may burst on its own dragon's parts when that flies into it | as in Horizon, where the parts are targets with ids of their own (`special_targets`, `can_hit_entity`) |
| Contacts: wings push and hurt by 5, head and neck by 10 | ported, tested; seen in the game |
| Blocks in its way: `#dragon_immune`, `#dragon_transparent`, mob griefing | ported, tested. In the game a hovering dragon cleared 315 of 765 blocks around it. At most 256 blocks per body part and tick |
| Death: 200 ticks, 500 or 12000 experience in portions, sound for everyone, blasts | ported, tested |
| Crystals: turning, fire in the End, healing, blast 6, chain without a second blast, 10 damage to the dragon it heals | ported, tested |
| Saving: `DragonPhase`, `DragonDeathTime`, `sitting_damage_received`, `ShowBottom`, `beam_target` | ported, tested; the dragon was there again after reopening |
| Particles of breath, clouds, blasts | ported; their own random, so the places differ from vanilla's as they do in Horizon |

## Missing

- Beam and rays of light are entmodel.s's (docs/PARITY-entmodel.md). Looked at in the game on 2026-12-29: the four beams, the rays, the
  dragon dissolving; not compared with a picture of Horizon's.
- `/kill` on a crystal tells the dragon: gamecmd.s calls `_drg_killed`. In the game it loses 10 (`test/e2e_shots.py`).
- A player pushed by a wing is pushed at once, not through the network's order of a server.
- Other players of a shared world are no targets: `_drg` knows one player per level, as the other mobs here do.

# The fight in the End (`src/endfight.s`)

Sources: `Fight` and what works on it in `game/mobs/dragon.rs`, portal and gateways in `game/world/end.rs`,
`game/interface/bossbars.rs`. Tests: `test/t_endfight.s`; links with `dragon`, `endportal`, the modules in the head of
`test/t_dragon.s`, and `_f2_spikes`, `_save_path`, `_ui_boss`, `_fj_*` as stand-ins (its head has the command).

| Function | When |
|---|---|
| `_ef_tick(LVL*)` | every tick of our own world, after the entities; `_boss_tick` calls it. The first one in the End loads the fight, the first one elsewhere saves and forgets it |
| `_ef_bars(LVL*)` | the bar of one more player whose seat is in (`_boss_bars` calls it); near the fight they keep it going when the first player is away |
| `_drg_enter(LVL*)` | not needed; loads the fight before the first tick |
| `_drg_save(LVL*) -> w0` 0, -1 not taken | `_ew_save` calls it for every batch. Puts the file into that batch when something changed and the End is open; any other x0 does nothing. After -1 the next batch has it |
| `_drg_leave()` | after the last batch; `_ew_close` calls it. Takes the bar away and forgets, saves nothing. Twice is fine |
| `_ef_use(LVL*, const SK*, const HT* or 0) -> w0` | right click with an item: 0 not an end crystal or no block, 1 it stands (one item less), 3 refused |
| `_ef_flags() -> w0` | 6 (music, fog) while the bar is shown; `_boss_flags` adds the wither's |
| `_ef_init()` | `_drg_init` calls it |

Its file is `<the End's folder>/data/minecraft/ender_dragon_fight.dat` with Horizon's keys. `horizon_respawn_crystals`, the
places of the four in older Horizon worlds, is not read: such a summoning breaks off.

| Part | State |
|---|---|
| One dragon per End: a new one over the podium, found again by its UUID, a new one after 1200 ticks without | ported, tested; seen in the game over several openings |
| The world without that file: an open portal means it was won | ported, tested |
| Win: portal, egg after the first one only, next gateway of the shuffled twenty | ported, tested: four seeds against a separate java.util.Random, all twenty places against Python; seen in the game |
| A gateway whose chunks are not there waits | ported, tested, also through the file |
| Summoning: four crystals, 604 ticks, beams, growls, spikes blown up and rebuilt with cages, the four blow up | ported; ticks, growls, one spike and its cage tested against numbers worked out by hand; saved and reopened in the middle |
| A crystal of the four breaks: it ends, the portal opens | ported, tested, seen in the game |
| Bar: name, custom name (looked at once a second), health, music, fog, within 192 blocks | ported, tested; seen in the game |
| The whole round: ten crystals broken, win, egg, gateway, a summoning broken off, one saved in the middle, second dragon without egg, second gateway, home | seen in the game: `test/e2e_dragon.py` |
| Placing a crystal: obsidian or bedrock, air above, nobody in the two cells (an experience orb counts) | ported, tested; seen in the game |
| Advancement for the summoned dragon | called (`_adv_entity`), not checked in the game |

Game events for sculk sensors: `flap` at a beat of the wings (`t_dragon.s`; not tried in the game), `entity_die` once, after the
fight has heard of a death but before it for `/kill`, `entity_place` for a crystal put down by hand. A catalyst near a dying dragon blooms without
its experience. The last three are also seen in the game (`test/e2e_bosshear.py`, the death there by `/kill`). When the death is
told the dragon is already out of the level, so the event carries no UUID of it.

Horizon keeps dragon and crystals outside of the chunks. Here they are in the chunks' records like every mob, so the fight
waits (`_ew_here` of entworld.s) until the entities of chunks -2..1 are in the level. The spikes are rebuilt only while -4..3
are there, and a lost dragon is replaced only while -6..5 are. A dragon whose chunk is unloaded stands still in its record
until the chunk comes back. With a render distance under 4 a summoning therefore stops at the spikes, and under 6 a
lost dragon is not replaced.

The fight's file goes to disk in the batch of the entities, so a killed game has dragon and fight of the same moment
(`test/e2e_fight.py` kills it after a save, while the dragon dies, right after the win and after the save behind it).
The blocks are a save of their own, before or after it. So the file also says (`mcasm_unsaved_blocks`: a number, 1 portal, 2 egg, then
x y z of gateways) which of the fight's blocks may not be on disk yet; when a killed game is opened again, those that are missing are put
back. If the blocks were first and the win is not in the file, the dragon dies again, and no egg is put on an egg. This is ours, not from Horizon. `test/e2e_fightkill.py`
kills the game at random moments around the win, with a plain save and with the one the pause screen starts: 144 times without a dragon, egg,
portal or gateway too many or too few; before this, 24 of 72 lost something, and one of 80 with the plain save had two eggs.
Different or missing: a summoning has no such list: a game killed in the middle of one may be opened with a portal still open or a spike not
rebuilt. An egg that was picked up and saved, but whose win is not in the file yet, comes a second time. The dragon's ring needs the chunks -4..3: a node whose chunk is not there counts as 73, the least
there is, until it has come; Horizon measures all of them on the first use. `mob_spawn` of mods and other players: as above.
