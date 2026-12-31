# Villagers

- `src/villager.s`: trading. From Horizon's `merchant.rs`, `merchant/offer.rs`, `game/items/trading.rs`, `menu.rs`.
- `src/vilbrain.s`: the brain. From `mobs/villager_brain.rs`, `villager_jobs.rs`, `villager_secondary.rs`, `village_index.rs`.
- `src/vilfolk.s`: gossip, food, what they carry, children, golems. From `gossip.rs`, `mobs/villager.rs`, `villagers.rs`.
- `src/vilfarm.s`: farm work. From `villager_brain.rs`, `villagers.rs`, `game/blocks/composter.rs`.

`villager.s` links without the other three; a villager then only wanders and trades. Trades, food values and tags come from
the player's own pack. A pack without `IT_VFOOD` works, but nothing counts as food.

## Works in the game

- Trading: offers of all professions and levels, prices with demand and Hero of the Village, level-ups, used-up offers,
  experience, names in the title, statistics, the offers of a server's merchant.
- Job sites: finding one, taking it up, sharing two between two villagers, losing it. A profession with experience stays.
- The daily schedule: work, meeting, free time, night. Working at the site and restocking there, with demand.
- Demand over several days (`e2e_villagerdays.py`): an offer bought out twice a day gets dearer from day to day, one left
  alone cheaper again. Six days, every price paid. As in Horizon the day of the last look at the stock is not saved, so
  right after loading a new day only counts once the villager has looked again.
- Beds: finding one, lying in it, getting up in the morning or when hit. No trading while asleep.
- Picking up food, handing over half of a big stack, a child with a bed of its own.
- Gossip: a hit makes everything dearer; it fades and is saved.
- Frightened villagers call an iron golem.
- Farmers: harvesting, sowing, bone meal, bread, the composter. With `mobGriefing` off they do not harvest.
- Children play tag (they run away only within a village) and jump on beds. A stray villager walks to the village.
- A hero of the village gets gifts from the pack's tables, the first after 600 ticks in sight. As in Horizon, a villager
  stops at five blocks but throws only from less than five, so a hero at exactly five gets nothing that time.
- Golems attack a player whom a villager near them thinks of as -100 or worse, go back to the village and walk about in
  it. Whoever sees a villager murdered remembers it.
- A villager killed by a zombie, husk, drowned or another of their kind rises as a zombie villager: always on Hard, half the
  time on Normal. Job, level, trades, experience and gossip stay through that and through the cure, also when saved between.
  Who cured it gets better prices. What it had picked up falls.
- For several players (`serve.s`): `_vil_seat` is what belongs to a player; `_vil_resume()` after a seat came in;
  `_vil_held(EN*)` the uuid of who trades with it, everybody else is refused until `_menu_close`. Tested in `t_villager.s` only.
- The bell sends everybody within 32 blocks to a bed for 15 seconds. Before a raid's wave they go to the bell and ring it,
  while a wave is out they hide in a house, after a victory they come out, cheer and launch rockets,
  and throw gifts to whoever fought in the raid.
- The wandering trader: nine offers (two it buys, two rare, five common), sold out for good, saved with it.
  Its spawning and its mind are the raids agent's `cspawn.s` and `trader.s`.
- Explorer maps: a cartographer offers them, they cost emeralds and a compass, and show the place a real server's `/locate`
  gave for the same world. Opening the offers with a search takes 17 to 49 ms
  (Workstations' measurement; 30 to 100 ms in `e2e_villagermap.py`). A search that finds nothing takes longer: monument 4.0 s,
  village 1.8 s, mansion 0.5 s, swamp hut 0.2 s (`OPTIMISE.md`, radius 100, one run each). The window keeps drawing meanwhile
  (`mapfind.s`), the world's ticks wait. There is no time limit, as in Horizon (the lead's decision). As in Horizon the search goes ring by ring from the region the villager stands in, which is not always
  the nearest place.
- A generated village: 10 villagers, 6 found work, 9 a bed; at night all 9 slept, in the afternoon they met at the bell.
  All of them together cost about 0.1 ms a tick.
- 30 villagers with beds, work and a bell (`e2e_villagermany.py`, five runs on a busy MacBook): together about 0.15 ms a tick
  by day, 0.2 on the way to bed, 0.1 asleep, 5 microseconds each; the highest figure was 0.29. A tick has 50 ms.
- The advancements for a trade and for a cure are awarded and saved.
- Infection and cure keep the seat on what it rides, and who rides it. A piece with Curse of Binding goes into the cured
  villager's pocket, as in Horizon.
- `/damage ... by` a zombie infects nobody. Horizon has it so too (`zombie_killed` is called for mobs' own hits only).
- Who dies asleep gets up first, so that the bed is free for another.
- Saved and loaded: everything above, with `Brain`, `Gossips`, `Inventory`, `FoodLevel` and `sleeping_pos`.

## Tests

- `tools/t.sh villager menu item nbt json snbt loot recipe pack rng`: 2,856 rolls against a second implementation in Python,
  prices and restocking against the values of Horizon's own tests.
- `test/t_vilfolk.s`: 6,000 random gossip cases against Python, hand-made cases for the rest. It includes `vilfolk.s` itself.
- `test/e2e_villager.py`, `e2e_villagerjobs.py`, `e2e_villagerfolk.py`, `e2e_villagerfarm.py`,
  `e2e_villagervillage.py`, `e2e_villagercure.py`, `e2e_villagerraid.py`, `e2e_villagertrader.py`, `e2e_villagertown.py`,
  `e2e_villagerrest.py`, `e2e_villagermany.py`, `e2e_villagerdays.py`, each with OUTDIR, in the off-screen build. All passed on 2026-12-29.
- Two villagers without work who meet stand and talk, sometimes for 2,000 ticks, as Horizon's rules have it. That is no freeze.
- A stroll needs firm ground below its goal: on a floor one block thick villagers hardly move. Test floors are eight deep.

- `test/e2e_villagermap.py`: buying explorer maps with the mouse, level-ups, the maps' files, saved and loaded.
- `test/vil_replay.sh OBJECTS [scenes]`: villagers and golems tick by tick against a running Horizon's recording of
  `docs/oracle/villager.scn`. All 47 scenes are the same on every tick. Not compared: the own random of a dead mob that is
  neither villager nor golem (`hostile.s` rolls for the idle sound before the base tick, Horizon after it and only for the living).
- `test/vil_replay.sh OBJECTS trade`: 12,800 steps of trading against Horizon's recording, no difference.

Nothing was compared with vanilla.

## Written, but not tried in the game

- Whether a golem's walks inside the village lead to villagers and their places as often as they should.

## Missing

- Not tried: a real second player, a cure
  whose player is in another dimension, 30 villagers in a raid.

## For other modules

- `_vil_sections`, `_vil_pois`, `_vil_centers`, `_vil_bell`: villages, sites, beds and bells near a place (`vilbrain.s`).
- `_vil_trades_write`, `_vil_trades_read`: the offers of a villager or a trader, for whoever saves it (`villager.s`).
- `_vil_reputation`: what a villager thinks of the player (`vilfolk.s`).
- Bytes 1632 to 1635 of a chunk's header say that its list of sites is current (`CH_POI`).
- Slot 9 of `_lvl_hooks` and the death hook of `_ent_g` are chained: whoever was there before is still called.
