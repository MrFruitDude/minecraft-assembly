# What mobs wear, carry and pick up (src/mobgear.s)

Sources: horizon-client/src/game/mobs/ (finish_death, equipment drops, pick-up of items), the pack's
`enchantment/looting.json`. Tested by test/t_mobgear.s and a session in the real game.

## Ported
- Drop chances per slot: 0.085 when nothing else is said, a vex's main hand 0, a raider's white banner 2.0,
  saddle and body 2.0. A chance above 1 means the piece is kept whole and drops for certain.
- They are saved as `drop_chances` with the mob, and only when one differs from the default.
- A dead mob's pieces fall in Horizon's order. A piece with an ordinary chance needs a player as the killer
  (or the player's arrow); Looting in the player's main hand adds what the pack says (0.01 a level).
  Curse of Vanishing destroys the piece. An ordinary piece falls with random wear.
- An enderman's carried block falls as from a diamond axe with Silk Touch, through the block's loot table.
- Picking up: zombies, skeletons, zombified piglins and piglin brutes that may (`CanPickUpLoot`), with the
  rule `mobGriefing` on. Armour and weapons are taken when better than the old piece; the old one may fall.
  A mob that took something no longer disappears, and drops it for certain.

- `thrown_item_picked_up_by_entity` when the item's `Thrower` is the player (needs survive.s to name them: build/t_boss/thrower.patch).

## Simplified
- Of the enchantments only Vanishing, Binding and Looting are read, by name; a data pack's own are not.
- A stack's own `attribute_modifiers` are ignored when two weapons are compared.
- At most 64 entities near a mob are looked at in one tick.

## Missing
- The item does not fly to the mob. The `equip` game event is posted (`t_mobgear.s`; not tried in the game).
- Piglins and their gold, villagers, foxes, dolphins, pandas, allays, pillagers: they have rules of their own
  and belong to their modules (the fox's mouth is done in animal_land_fox.s).
- hostile.s still counts a piece that would drop for certain but stayed (Curse of Vanishing) as experience, and does not yet mark the
  Halloween pumpkin (0.0) and a drowned's off hand (2.0). `_gear_chance` and `_gear_set_chance` are for that.

## Seen in the real game
- A zombie allowed to pick up took an iron sword and a diamond chestplate lying beside it, wore them, and dropped
  both when killed by a command. A golden helmet with chance 2.0 fell too; a stone sword with the ordinary chance did not.
- An enderman's grass block fell as a grass block.
- Four pieces with chance 1.0 on a zombie the player killed: all four fell, each worn. On a zombie a command
  killed: none. A piece can come out fully worn and is then gone, as in Horizon (seen once, about 1 in 15 for a helmet).
- A zombie that took a sword was saved with `drop_chances`, came back after reopening, and dropped the sword undamaged.
