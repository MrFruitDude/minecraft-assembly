# Piglins, piglin brutes, hoglins (`src/piglin.s`, `src/pigtrade.s`, `src/inc/piglin.inc`)

`piglin.s` is their mind: what they see and remember, whom they are angry at and run from, the hunt, visits, riding, love of hoglins, and the
goals made of it. `pigtrade.s` is the gold: picking up, admiring, trades, eating, the pack. The rows in the table of species, spawn gear, the
change outside the nether and the hoglin's throw are in `hostile.s`. Ported from Horizon's `mobs/piglin.rs`, `game/mobs/piglins.rs` and
`horizon-gameplay/src/piglins.rs`. Main thread. A mob's memories are a record `PR_*` in `_piglin_recs`, whose number is at EN byte 312.

## Exports
| Function | Meaning |
|---|---|
| `_piglin_guarded(LVL*, w1 block state, w2)` | the player mines (w2 0: all around) or opens (w2 1: those that see it) that block: angers idle piglins within 16 blocks when it is in `#guarded_by_piglins` |
| `_piglin_anger(LVL*, w1)` | the same without a block: carts and boats with a chest. w1 1 = only those that see the player |
| `_piglin_give(EN*, SK*, LVL*)`, `_hoglin_give(EN*, SK*, LVL*)` -> w0 | a click with an item, as the type's `AO_INTERACT` |
| `_piglin_death(EN*)`, `_piglin_drops(EN*)` | what falls at a death (called by `mobgear.s`) and at the change of kind |
| `_piglin_write`, `_piglin_read` | their part of the save, from `hostile.s` |

Everything else is called by `hostile.s` only. New there: `_hostile_grow(EN*, w1 age)`, `_hostile_ready(EN*)`, `_hostile_voice(EN*, w1 sound)`,
`_hostile_zombifies(EN*)`.

## What the others must do
Patches in `build/patches`, all to be applied in one go with `piglin pigtrade` in `MODS`: without the modules piglins and hoglins have no mind.
- `piglin-hostile.patch`: the hooks. `piglin-mobgear.patch`: `_gear_beats`, `_gear_put`, the piglins' preferred weapons, the pack at a death.
- `piglin-alive.patch`: brutes, frostbites and endermites are saved with their own fields.
- `piglin-survive.patch`: mined gold, opened chests. Carts and boats with a chest are in `mounts-2.patch`; without that one, `piglin-vehicle.patch`.

## Differences from Horizon
- A brute's home is read back from the save.
- At a trade the main arm swings: `EN_SWING` knows no other for own mobs.
- An item that is picked up does not fly to the piglin.
- The loot table of a trade is rolled without the entity. The game's own table does not ask for it.
- What lies on the ground is listed once a tick: an item that appears later in the same tick is seen in the next.
- A rider gets off to where `vehicle.s` puts everybody, not by the piglin's own rule.
- Hoglins: `ForcedAge` is saved as 0, `InLove` only while there is love; no golden dandelion; hearts are not drawn.
- They walk about as rarely as Horizon's do, which is less than in the game.
- How long it has looked at an ingot is not saved, as in Horizon: loaded again it holds the ingot until it is hit or dies. In the game it trades.
- A guest in somebody's world counts neither as a wearer of gold nor as a thief: the minds know the local player.

## Tested
`test/t_piglin.s` with the real entity, aicore, path, vitals, combat, item, loot and save modules; 0 failures. **Horizon has recorded nothing for
these three**. 15 scenes are its own unit tests with their numbers (`mobs/piglin.rs`, `game/mobs/piglins.rs`, `melee_cooldown_tests.rs`): who is
told, the hoglins' call, universal anger, what is sensed, a hurt piglin, retreat, repellents, the fight and its cooldown, pursuit, hunting, the
choice of a target, activities, home, idling. 19 more are its rules, worked out by hand: a brute's fight, turning, calling others; gold armour; flight from
zombified piglins and up to 14 blocks from a soul torch; hoglins; saving; 100 ingots give 100 trades; a trade flies after 119 ticks from the
ground and from the hand; the ingot of a hit piglin; reach, walking to gold; eating again after 200 ticks; the pack; anger at gold in eight
cases; three hunters, a hoglin and the dance of 300 ticks; a baby on a hoglin; two hoglins and their child.
