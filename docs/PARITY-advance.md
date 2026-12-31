# Advancements

`src/advance.s`: what the player has of them, the criteria and their tests, rewards, and `players/advancements/<uuid>.json` of the world. `src/toast.s`: the boxes at the top right. `src/advcmd.s` ("Commands") is `/advancement`; `src/advui.s` and `src/advown.s` ("GUI") are the screen.
Ported from `reference/horizon/crates/horizon-client/src`: `advancements.rs`, `game/interface/advancements/mod.rs`, `toasts.rs`, `game/items/recipe_book.rs` (`recipe_toast`), `recipe_book.rs` (`RecipeIndex`).

The definitions come from the pack: row `mcasm/advancements`, made by `tools/pack/advance.py` from the player's own jar. **The pack did not have this table**; `build/patches/advance-pack.patch` adds it. With an older pack everything here does nothing, there are no toasts, and `_book_tick` teaches the recipes as before. Conditions are compiled to small programs (`AH_*`, `AD_*`, `CR_*`, `OP_*` in `src/inc/advance.inc`). `advcmd.s` and `advown.s` read the rows directly: tell their owners when the layout changes.

On a server `advance.s` does nothing: the server keeps the progress.

## Interface
```
_adv_init()                                once, after _pack_open, _loot_init, _recipe_init
_adv_open(cstr player's name)              a world of our own is entered. Marks read before by _adv_nbt_read stay
_adv_tick(PL*, LVL*, IV*, VT*) -> 1        after the player's tick; 0 = no advancements: call _book_tick instead
_adv_save() -> 0 or -1                     beside _stat_save
_adv_close()                               the world is left
_adv_nbt_write(NW*), _adv_nbt_read(NV*)    entered_nether_pos and last_explosion_impact_pos of the player's data
_adv_count, _adv_rec, _adv_kids, _adv_find, _adv_criterion, _adv_done, _adv_has, _adv_progress, _adv_title, _adv_icon
_adv_grant(adv, criterion or -1), _adv_revoke(...)
_adv_recipes(const u32[], n)               recipes just learned by other means (_book_learn said 1)
_adv_teach(const u32[], n) -> new ones     learns them (awardRecipes), with toast and recipe_unlocked
_adv_made(recipe, SK ingredients[], n)     the player took what a recipe makes: recipe_crafted, then it is learned
_adv_station(SK inputs[], n, chosen)       the same for a smithing table (n = 3) or a stonecutter (n = 1)
_adv_quiet                                 1 = no toasts: while a command grants
_adv_hold(1), _adv_hold(0)                 around a guest's turn in a hosted world (serve.s): nothing in between counts for the host
_adv_structure_fn                          asked whether a place is in a structure. Nobody sets it yet

_toast_draw()                              once a frame, over everything, before _gui_end
_toast_advancement(frame, SK *icon, cstr title), _toast_recipes(const u32[], n), _toast_clear()      for a server
_toast_system(SY_*, title, message or 0, SYT_*, colour)      a toast of the system, with or without a world; src/inc/toast.inc
```

## What a module calls
Include `advance.inc` for `TR_*`, and `advweak.inc` as the last line of the file when the module is also linked without `advance.s`: its calls do nothing then. An entity is an `EN*`, 1 for the player, 0 for nobody. All calls are cheap when nothing waits for that trigger. Call them only for something **this player** did.

In a patch or done:

| Trigger | Call | Where |
|---|---|---|
| inventory_changed, tick, location, enter_block (water), levitation, fall_from_height, nether_travel, ride_entity_in_lava, fall_after_explosion, effects_changed | inside `_adv_tick` | survive.s |
| lightning_strike, channeled_lightning | `_adv_bolt`, `_adv_channeled` | lightning.s, projectile.s; played in the game by its owner (`test/e2e_lightning.py`) |
| summoned_entity | `_adv_entity` | boss.s (iron golem and wither played by its owner), endfight.s (the dragon called back, not seen in the game) |
| cured_zombie_villager, villager_trade | `_adv_entity`, `_adv_item_entity` | vilfolk.s, villager.s |
| thrown_item_picked_up_by_entity | `_adv_item_entity` | mobgear.s, some mobs only, unit test only |
| allay_drop_item_on_block | `_adv_block` | animal_water_allay.s |
| recipe_unlocked | inside `advance.s`, `_adv_recipes` | |
| placed_block, item_used_on_block, player_generates_container_loot | `_adv_block`, `_adv_block_was`, `_adv_loot` | survive.s |
| changed_dimension | `_adv_dimension` | main.s |
| player_interacted_with_entity, filled_bucket (animals) | `_adv_item_entity`, `_adv_item` | alive.s |
| consume_item, using_item, used_totem, entity_hurt_player, entity_killed_player, slide_down_block | `_adv_item`, `_adv_hurt_me`, `_adv_killed`, `_adv_state` | vitals.s |
| recipe_crafted, and learning what one made | `_adv_made` (grid), `_adv_station` (smithing table, stonecutter) | menu.s |
| the same for what was smelted | `_be_furnace_used`, `_adv_teach`, `_adv_crafted` | survive.s, blockent.s |
| brewed_potion | `_adv_item` | menu.s |
| enchanted_item, construct_beacon | `_adv_item`, `_adv_num` | work.s (there already) |
| kill_mob_near_sculk_catalyst | `_adv_killed` | alive.s (there already) |
| player_killed_entity | `_adv_killed` | gamecmd.s |
| player_hurt_entity | `_adv_hurt` | entity.s |
| what hit, when it was a projectile | `_adv_shot(EN*)` before `_ent_hurt`, `_adv_shot(0)` after | projectile.s `Lt_hurt` |
| the blast for fall_after_explosion | `_adv_blast` | explode.s |
| avoid_vibration | `_adv_player` | sculk.s (there already) |
| hero_of_the_village | `_adv_player` | raiders.s (there already) |
| bred_animals | `_adv_bred`, only when the player fed one of the two; an egg or a pregnancy has child 0 | passive.s `_passive_breed`, animal_land.s, animal_land_turtle.s, animal_water_axolotl.s, _frog.s, _nautilus.s |
| tame_animal | `_adv_entity` | passive.s (wolf, cat), animal_land_parrot.s, animal_water_nautilus.s |
| player_sheared_equipment | `_adv_item_entity` | animal_land_wolfarmor.s, by its owner |
| effects_changed with a source | `_adv_effects_by` | animal_water.s (axolotl, pufferfish), by its owner |
| started_riding | `_adv_player` | vehicle.s; nothing gets in while the player sits in it, so this is the only place |
| slept_in_bed | `_adv_player` | blkgame.s `bg_sleep`, not for a straw bed |
| bee_nest_destroyed | `_adv_bees` | blkgame.s `_bg_mined`; the bees inside count with silk touch only |
| crafter_recipe_crafted | `_adv_crafted` | blkgame.s, only when the result is thrown out, not into a container |
| target_hit | `_adv_target` | itemuse.s, when the player shot it |
| shot_crossbow | `_adv_item` | itemuse.s, unless the volley broke it |
| spear_mobs | `_adv_num` | spear.s, by its owner |
| fishing_rod_hooked | `_adv_item_entity` for who hangs on the hook, `_adv_item` for each item caught | fishing.s, by its owner |
| killed_by_arrow | `_adv_arrow` | projectile.s. The arrow knows only which item shot it (`PJ_WEAPON`), not its components, and forgets it when saved; a victim gone from the list is not counted again |

Still to be called, by the owner of the file:

| File | Place | Call |
|---|---|---|
| mount.s | a horse or its kin gives in to its rider; wild horses never do yet | `_adv_entity(TR_TAME_ANIMAL, EN*)` |
| who gives the player items (survive.s) | an allay's gift is picked up by the player | `_adv_item_entity(TR_THROWN_ITEM_PICKED_UP_BY_PLAYER, SK*, EN*)` |
| vehicle.s | the stick with warped fungus gets a point of damage on a strider | `_adv_durability(SK*, new damage)` before it |
| the other mobs that pick up items (piglins, foxes, pandas, villagers ...); mobgear.s has it for zombies, skeletons, zombified piglins and brutes | a mob takes an item that the player threw: bit 0 of `IE_BITS`, and `IE_THROWER` is `_passive_player_uuid` | `_adv_item_entity(TR_THROWN_ITEM_PICKED_UP_BY_ENTITY, SK* the whole stack, EN*)`; nether/distract_piglin needs it for thrown gold (gold given by hand is told by alive.s) |
| not in the game yet | gateway; return from the End | `_adv_state(TR_ENTER_BLOCK, state)`; `_adv_dimension(1, 0, 0)` |

## Toasts
Five places of 32 pixels, the rest wait. 600 ms in and out, shown 5 s times the option `notificationDisplayTime`; new recipes join the recipe toast and take turns in it; F1 hides them while their time goes on. With several displays (map cloning) a recipe counts once for each, as in Horizon.

The system's (`SystemToast`, `server_packs.rs`): title over message, both wrapped at 200, the box as wide and high as they need, 5 or 10 s, new text starts the time again. The packs of a server (`_srp_progress`) and `resourcePack.load_fail` (`_rl_failed`) are asked for once a frame, in the title screen too. As in Horizon a high one takes one place of 32 pixels, so the next one covers its lower rows.
Differences: what happened between two frames counts as one step, so when a pack's last bytes and the next pack's start fall into the same frame, the toast keeps the bytes it showed last; a download that is over within a frame makes no toast, while Horizon makes one that nobody sees.

## Tested
- `TN=advance`: 94 `/advancement` and `/give` results recorded from the real server, 25 files of the real game read and written again byte for byte, every hook once.
- `test/advance_cases.py` with `test/t_advance_eval.s`: random events, a second evaluator in Python over the original JSON. 10 seeds, 40,000 cases, all 395 criteria reached, 0 unequal; the last two with the source as it is now.
- `test/toast_ref.py` with `test/t_toast.s`: random days of toasts against a second implementation of the timing in Python (written from Horizon's source, not Horizon itself): 4 seeds, about 86,000 frames, places, portion bit for bit, sounds and turns, 0 unequal. Every recipe with a display has a station and a result. Eight pictures looked at.
- The same test with the system's toasts, downloads and failures mixed in (03:13): 8 seeds, about 170,000 frames, also the texts by checksum (1,500 to 2,200 different ones in each seed), 0 unequal. The download is played by the test: no real server's pack was loaded with it. Rows and sizes by five fixtures, one picture looked at. Not yet run in the game.
- The suites of vitals, blockent, menu, explode and entity with the patched files (`build/t_advance/owner.sh`): 0 failures.
- `test/e2e_advance.py` in the real game: see the state below.

## State of the game test
Build of Dec 29, 06:21 (`build/t_advance/pbuild.sh`): the live tree, the waiting `animal_water.patch`, and the calls in passive.s, vehicle.s, projectile.s and blkgame.s as patches. `test/e2e_advance.py` in three parts, three games side by side: 94 checks, 0 failed, 4.3 s. `test/e2e_menus.py` and `test/e2e_stats.py`: all passed.
Parts a and b: having, eating, placing, chests, shield, totem, a kill, an arrow, waxing, a cod in a bucket, crafting, smithing, brewing (and that a potion from elsewhere is not brewed), smelting, honey, levitation, `/advancement`, the Nether and back, dying, the screen behind its key, and the file after the next start.
Part c (`build/patches/advcalls-e2e.patch` until all those calls are live): young ones of rabbits nobody fed (nothing), cows fed by hand, pig, goat, fox, turtle, sniffer, axolotl, nautilus and frog; taming wolf, cat, parrot and nautilus; a boat alone and with a goat; a straw bed and a red one; a target hit by nobody's arrow and by the player's; the crossbow, two phantoms with one arrow, five sorts with one arrow and not four; a nest without silk touch, with two bees and with three; a crafter into a chest and into the air; stonecutter, enchanting, beacon, sculk catalyst, a wind charge.
All calls are live since 06:24 except those in the waiting `animal_water.patch`. The bed, the nest and the crafter were seen with this module's own patch of blkgame.s; the owner's merged file has the same lines but was not yet run with part c. Pictures of the toasts and of the screen looked at. With a pack that lacks the table the game runs as before, without advancements.
A tick in which nothing changes takes about 63 ns (`TN=advance`, full inventory, a stand-in for the level).
Not tried in the game: spears, fishing, the shears on a wolf's armour, the effects an axolotl or a pufferfish gives, a thrown item picked up by a mob, and the dragon called back.

After a change in the files that call `advance.s`: `python3 build/t_advance/clobber.py <files>` says which registers a call destroys that the code behind it still reads. Two such mistakes were in the patch before.

## Left out and simplified
- Brushing an armadillo and the like wait for those animals.
- Only the own player's progress. Guests of an open world have none.
- Files of versions before 26.4.1 are not upgraded; their entries are kept as unknown where they do not fit.
- Data packs of a world can not bring advancements.
- The hover text of a title in the chat is missing.
- `_adv_structure_fn` is empty, so five criteria that ask for a structure stay open.
- Who quits while the other dimension loads loses that `changed_dimension`.
- entity_killed_player counts the last attacker, not an earlier one who would get the credit.
- Toasts of the tutorial and of music are not here. Those of the system: `_toast_system` shows them, but only the two of packs have a caller (disk, chunks, insecure server, narrator and world backups: not told by anybody yet).
