# Gaps against Horizon, second search

Made by the oracle agent on 2026-12-29 by reading Horizon's files against the code in `src/*.s`, not against the owners' lists.
Nothing was run. "No code" means: neither the name nor a function that does it is in any `src/*.s`; where a line is given, I read it.
Files are in `horizon-client/src/game/` unless they begin with `mobs/` (then `horizon-client/src/mobs/`).

**State: both halves are written.** Rows 1 to 31 are the first half (04:55), 32 and up the second (06:20). The second half covers mobs, `entities`,
`world`, `runtime`, `host`, `creatures` and `horizon-gameplay`. Where I took a gap from an owner's own list, I looked for the code first; many of those
lists are older than the code. `runtime` is almost only Horizon's own machinery (regions, agents, captures), so it gives no row.

Size: small = up to about 200 lines, medium = up to about 800, large = more. The owner is my guess from who wrote the file.
Left out: mod support, Horizon's extras, and what is assigned already (fishing, End credits, wolf armor, spears, copper golem, sulfur cube,
nautilus, happy ghast, allay, books from the hand, dialogs, F3, game rules screen, operator block screens, narrator, tutorial, leads,
skeleton trap).

## Worst for a player first

| # | Behaviour | Horizon | What ours does | Size | Likely owner | Given to (05:15) |
|---|---|---|---|---|---|---|
| 1 | **Striders, llamas, trader llamas, donkeys, mules, camels, zombie horses, camel husks** | `mobs/{strider,llama,caravan,equine,camel}.rs` | No behaviour of their own: `animal_land.s:303-306` has empty rows for them and no file fills these. The first five and camels are in the spawn lists of biomes, so a player meets them; an owner's test says summoned camels "did not walk at all". Riding, feeding, chests and spitting are missing with it | large | Animals land with Vehicles and mounts (the riding seems to be in work there: they asked for recordings) | Vehicles |
| 2 | **Piglins: bartering with gold**, admiring, picking gold up, anger at opened chests and mined gold, hunting, retreat, fear of soul fire | `mobs/piglin.rs`, `mobs/piglins.rs` | Fight only; the comment at `hostile.s:9844` says so. A gold ingot thrown to one does nothing | large | Hostile | Hostile (written; waits as `piglin-*.patch`) |
| 3 | **Piglin brutes** in bastions | `mobs/piglin.rs` | No row in the table of species (`hostile.s:13575-13604`): no goals, no attack | medium | Hostile | Hostile (written; waits as `piglin-*.patch`) |
| 4 | **Frostbite**, the new zombie of the snow biomes | `mobs/undead.rs`, `mobs/finalize.rs` | Spawns by itself in nine cold biomes (`spawn.s:318`), but has no row in the table of species: no goals, no attack, no ice balls | medium | Hostile | Hostile (live) |
| 5 | **Mending** | `items/enchant_effects.rs` `xp_repair` | No code; orbs only give experience (`itement.s:2151` says so) | small | whoever owns `itement.s` | Enchantments |
| 6 | **Compass and clock never move** in the inventory, the hotbar and the hand | `interface/item_draw.rs`, `items/inventory_tick.rs` | `_gui_compass` and `_gui_clock` (`gui.s:2268`) are read, and nobody ever writes them. Lodestone and recovery compass have no needle target either; using a compass on a lodestone does nothing | medium, the plain two are small | GUI; the lodestone Blocks | GUI, lodestone: Blocks |
| 7 | **Bundles** | `items/bundles.rs`, `blocks/stations.rs`, `blocks/block_breaking.rs` | The item exists and that is all: no putting in or taking out by click, no choice with the wheel, no emptying with the right button, no bar for how full it is (`model.s`: `bundle/fullness` is always 0) | medium | menus (`menu.s`) and GUI | Workstations |
| 8 | **Mace**: smash attack, no fall damage after it, the push around it, its sounds and dust, Density, Breach, Wind Burst | `items/mace.rs` | A plain weapon: `_combat_attack` never asks for the fall distance | medium | owner of `combat.s` | Enchantments |
| 9 | **Creaking and creaking heart** | `mobs/creaking.rs`, `mobs/{creaking,creaking_heart,monster_brain}.rs` | The heart changes its state by day and night, but calls nobody; no creaking appears, no resin. The mob has no behaviour when summoned | large | Hostile, the heart Blocks | Bosses |
| 10 | **Shelves**: putting items in, taking them out, swapping with the hotbar when powered, the items shown on them | `blocks/shelf.rs` | No click handler (`uh_shelf` at `blockplace.s:5067` is the chiseled bookshelf); they only connect and get power. Nothing draws their items | medium | Blocks, drawing: entity models | Blocks; drawing: Entity models (live since 10:14) |
| 11 | **Conduit**: Conduit Power for players near, damage to monsters, sounds | `blocks/block_entity_anims.rs` `tick_conduit_servers` | Is only drawn. The effect itself works once a player has it | medium | Blocks | Blocks |
| 12 | **Thorns on the player's armor** | `items/enchant_effects.rs` `player_thorns` | The attacker is not hurt, the armor does not wear | small | owner of `vitals.s` | Enchantments |
| 13 | **Frost Walker**: ice under the feet, no damage on magma | `items/enchant_effects.rs`, `mobs/mob_location_effects.rs` | No code | small | owner of `glide.s` (it has Soul Speed) | Enchantments |
| 14 | **Goat horn**: the call, its cooldown, others hear it | `items/using_item.rs` `use_instrument` | Drops and lies in the hand; the right button does nothing | small | item use | Enchantments |
| 15 | **Suspicious stew** gives no effect | `items/consume.rs` | Mooshrooms and recipes write the flower's effects into it, `_vit_eat` (`vitals.s:3291`) never reads them | small | owner of `vitals.s` | Enchantments |
| 16 | **Impaling**, and the slowness that Bane of Arthropods gives | `items/enchant_effects.rs` | Impaling: no code. Bane adds damage only | small | owner of `combat.s`, `projectile.s` | Enchantments |
| 17 | **Endermites** | `mobs/species.rs`, `mobs/ai.rs` | No row in the table of species: one that is summoned has no behaviour, also not when a pearl makes it | small | Hostile | Hostile (live) |
| 18 | **Potions of Oozing, Weaving, Wind Charging and Infestation** | `items/potions.rs` `effects_on_death`, `spawn_infested` | They can be brewed and have their particles. No slimes, no cobwebs, no burst of wind at a death, no silverfish at a hit. Weaving's faster walk in cobwebs is there | medium | owner of `vitals.s`, Hostile | Enchantments |
| 19 | **Cushions**: placing, sitting, dyeing, breaking | `entities/cushions.rs` | Drawn only (`entmodel.s:9887`); the item does nothing | medium | Vehicles and mounts, or whoever owns `hanging.s` | Vehicles |
| 20 | **Totem of undying**: the large turning totem on the screen | `items/totem.rs` `item_activation_geometry` | It saves, sounds and makes particles; the picture is missing | small | GUI (`overlay.s`) | GUI |
| 21 | **Warped fungus on a stick**: steering and boosting striders | `mobs/mounts.rs` `use_steering_stick` | The item is named nowhere. Comes with 1 | small | Vehicles and mounts | Vehicles |
| 22 | **Food on a campfire is not seen** | `blocks/campfire.rs` | Cooks and drops, but no model lies on it | small | entity models | Entity models (live since 10:14) |
| 23 | **Decorated pot** does not wobble when something goes in, no dust | `blocks/decorated_pot.rs` | Storing works | small | entity models, particles | Entity models and Blocks: done, live, seen in a game |
| 24 | **"Leave Bed" button** | `blocks/beds.rs`, `interface/` | Only sneaking gets the player up | small | GUI | GUI |
| 25 | **Containers with a lock** open without the key | `blocks/stations.rs`, `blocks/machines/mod.rs` | The lock is stored (`blkgame.s:6403`) and never asked; no "is locked" message or sound | small | Blocks | Blocks |
| 26 | **Dispensers**: saddles and body armor onto mobs | `blocks/dispenser.rs` | Everything else in its list is there; these stay in or fall out | small | Blocks | Blocks (written) |
| 27 | **Debug stick** (operators) | `blocks/debug_stick.rs` | No code | small | Blocks | Blocks |
| 28 | **Illusioner, giant** (only by command) | `mobs/illusioner.rs` | No behaviour | small | Hostile | Raids |
| 29 | Sounds that nobody plays: choosing a pattern in the loom or a recipe in the stonecutter, the hit of an arrow told to its shooter | `blocks/loom.rs`, `blocks/stations.rs` | Names are not in `src` | small | GUI, projectiles | Workstations, arrow: Enchantments |
| 30 | Game rules that can be set and change nothing: `universal_anger`, `forgive_dead_players`, `projectiles_can_break_blocks`, `pvp`, `respawn_radius`, `ender_pearls_vanish_on_death`, `global_sound_events`, `max_minecart_speed` | several | No line in `gamecmd.s` `gc_rows`, no other reader | small each | Commands with the owner of each | Commands |
| 31 | Item attributes without effect: `attack_knockback`, `burning_time`, `oxygen_bonus`, `explosion_knockback_resistance`, `sweeping_damage_ratio`, `camera_distance`, `tempt_range` | `items/enchant_effects.rs`, `mobs/living_attributes.rs` | Their names are read nowhere outside `/attribute`. Respiration, Blast Protection and Sweeping Edge are worked out from the enchantment instead, so only commands and data packs show the difference | small | owner of `vitals.s` | Enchantments |

## Second half, worst for a player first

| # | Behaviour | Horizon | What ours does | Size | Likely owner | Given to |
|---|---|---|---|---|---|---|
| 32 | **Create New World: world type, structures, bonus chest** | `horizon-client/src/title/create_world.rs`, `flatgen.rs` | All three can be chosen and are then ignored: `Lask_create` (`main.s:3646`) hands on name, seed, mode, difficulty and cheats only. Whoever picks Superflat gets a normal world without a word | structures and chest small; flat, large biomes, amplified, single biome medium | Main or GUI, world types: World generation. Until then the button should be grey | World generation (structures and chest first) |
| 33 | **Worlds of older versions** | `horizon-world/src/datafix/` | Refused with a message (`main.s:1294`); Horizon converts them | large | Saving | lead: a new agent when the rate limit allows |
| 34 | **Worlds that are flat, amplified, large biomes, single biome, and dimensions of data packs** | `flatgen.rs`, `game/world/levels.rs` | Refused with a message (`main.s:1291`) | medium after 32 | World generation | World generation, after 32 |
| 35 | **The other dimension stands still** while the player is away: no furnace, farm or chunk kept by a portal goes on | `world/levels.rs` | One level in memory (`PARITY-dimension.md`) | large | Dimensions | Dimensions, in work |
| 36 | **World Options**: changing and locking the difficulty of a world | `network/lan_screen.rs` | The button is grey (`screens.s:5336`); `/difficulty` works, there is no lock | small | GUI, with the game rules screen | Villagers, in work |
| 37 | **Things do not fly to who takes them**: items, orbs, arrows, tridents, also when a mob takes them | `entities/pickups.rs` | They vanish at once. Seen at every single pickup | small | owner of `itement.s`, drawing: entity models | Entity models: drawing and `itement.s` are live, shown once `take-client.patch` is in. Other takers: `take-*.patch` |
| 38 | **Riders**: baby zombies on chickens, skeletons on spiders, drowned on nautili, husks on camel husks | `horizon-client/src/mobs/finalize.rs` | The random numbers are drawn, nobody rides (`hostile.s:1406`, `1606`, `1641`, `1555`). `mobride.s` could carry them now | medium | Hostile with Vehicles and mounts | Vehicles (jockey.s, written) |
| 39 | **Commands that do not exist**: `tick`, `random`, `ride`, `rotate`, `spectate`, `swing`, `place`, `fillbiome`, `forceload`, `spreadplayers`, `bossbar`, `stopwatch`, `publish`, `unpublish`, `fetchprofile`, `waypoint`, `transfer`, and the operator's `kick`, `ban`, `op`, `whitelist`, `save-all` with their relatives | `horizon-command/src/tree_{misc,world,extra}.rs` | Unknown command | small each, `place` and `tick` medium | Commands | Commands |
| 40 | **Subtitles** for sounds | `interface/subtitle_hud.rs` | No option and no drawing; `_se_last` in `soundev.s` has the data | small | Sound with GUI | Sound with GUI |
| 41 | **Option "Music Frequency"** | `interface/music.rs` | Can be set and does nothing: `soundev.s:4769` always takes the default. "Music Toast" likewise | small | Sound | Sound |
| 42 | **Shulkers and happy ghasts are not solid** for the player | `mobs/ghasts.rs` `stops_movers` | `_veh_boxes` (`vehicle.s:2687`) gives boats only; `_hghast_still` waits for a caller | small | Vehicles and mounts | Vehicles |
| 43 | **Saved hotbars** in the creative inventory (C or X with a number) | `items/creative_hotbar.rs` | Only the keys are in the options | small | GUI | GUI |
| 44 | **Cats** bring no gift in the morning; **wild wolves** do not flee from llamas | `horizon-client/src/mobs/tame.rs` | No code | small | Animals land | Animals land |
| 45 | **Creeper with a potion effect** leaves no cloud | `mobs/creatures/mod.rs` | No code (`hostile.s:3682`); `_cloud_spawn` is there | small | Hostile | Hostile |
| 46 | **Zombies do not walk through villages**, mobs do not climb out of powder snow, the door a zombie breaks shows no cracks | `horizon-client/src/mobs/{goals,undead}.rs` | No code (`hostile.s:13701`, `13819`, `aicore.s:6916`) | small | Hostile | Hostile |
| 47 | **A new life** begins exactly at the world's spawn, not at a free place around it | `world/initial_spawn.rs` | No search; the rule `respawn_radius` is not read | small | Dimensions | Dimensions |
| 48 | **Rules `immediate_respawn` and `limited_crafting`** in one's own world | `interface/screens.rs`, `blocks/stations.rs` | Only told to guests (`serve.s:928`) | small | Commands with GUI | Commands |
| 49 | **Riding through an End portal or a gateway**; things and mobs through a gateway nobody has used yet | `entities/vehicle_teleport.rs`, `world/end.rs` | Rider and vehicle part or stay | medium | Dimensions with Vehicles | Dimensions with Vehicles |
| 50 | **The dragon's arena is not kept loaded**: with a small view distance the dragon flies out and waits | `mobs/dragon.rs` | `PARITY-dimension.md`, not measured by me | small | Dimensions | Dimensions |
| 51 | **What a destroyed shulker box or bundle held** does not fall out of the burnt item | `items/item_entities.rs` | Gone with it (`itement.s:1073`) | small | owner of `itement.s` | Enchantments agent |
| 52 | **Carts with a spawner or a command block** do nothing | `entities/minecarts.rs` | Drawn, no code behind | small | Vehicles | Vehicles (command block: in work) |
| 53 | **Cactus** does not wear down boats, carts and orbs | `entities/nonliving_hurt.rs` | No code in `vehicle.s` | small | Vehicles | Vehicles |
| 54 | **Recovery compass**: the place of the last death | `horizon-client/src/save.rs` | `LastDeathLocation` is neither set nor saved. Belongs to row 6 | small | Blocks | Blocks |
| 55 | **Advancements that ask for a structure** cannot be won (five criteria) | `interface/advancements/` | `_adv_structure_fn` is asked and nobody sets it (`advance.s:1063`) | small | Structures with Advancements | Structures |
| 56 | **Input methods**: accents by dead keys, Chinese, Japanese | `interface/ime.rs` | `ime.s` is written, its hooks wait in `ime-lead.patch` and `ime-screens.patch` (`PARITY-ime.md`) | medium | GUI | Entity models |
| 57 | **Spectating a creeper, spider or enderman** changes no colours | `network/remote_camera.rs` | No code | small | Game modes | Game modes |
| 58 | **Largest view distance**: ours 24 chunks. Vanilla ends at 32, Horizon at 128 | `horizon-client-render/src/options_file.rs` `MAX_RENDER_DISTANCE` | The slider goes to 128, `main.s:3775` cuts at 24 without a word. Noted by the lead for the optimisation pass | medium | Optimisation pass | optimisation pass |
| 59 | **World list and creation, grey buttons**: Re-Create, Customize (flat layers, single biome), Data Packs, Experiments, Make Backup, Open Folder, Optimize, Reset Icon | `horizon-client/src/title/{flat,buffet,preset_editors,experiments,edit_world}.rs` | Grey in `screens.s` | medium | GUI; Customize after 32 | Villagers, after 36; Customize after 32 |
| 60 | **Debug world** (Shift on the world type) | `horizon-client/src/debugworld.rs` | Missing | small | free | World generation, last |
| 61 | **`/attribute` and the player's movement**: in our own worlds a changed movement attribute (speed, jump strength, gravity, step height, friction and the like) does not reach the movement | the client's movement code reads the attributes | Found by Game modes, 2026-12-29 | small | Commands with Game modes | Commands, after its command patches |
| 62 | **Guests**: no Soul Speed and no wear of the boots from it | `items/enchant_effects.rs` | Found by Game modes, 2026-12-29 | small | Hosting | Hosting |
| 63 | **Bubble column**: no particles on top of it | not looked up yet | Found by Game modes, 2026-12-29 | small | Particles | Particles |
| 64 | **Guests**: experience orbs do not fly to them, only to the host. Who touches one gets it | `mobs/xp_orb_targeting.rs` | `itement.s _orb_tick` asks for the local player alone. Seen by Entity models with two games, 2026-12-29 | small | Hosting | free |

## Suspects that are there

I read these far enough to see the code and where it is called from: brushing (`blkgame.s`), trident throw, Loyalty, Riptide and
Channeling (`itemuse.s`, `lightning.s`), snow golem, iron golem and wither (`boss.s`, `passive.s`), spyglass (`overlay.s`), totem (all but its picture),
crossbow with fireworks, dispensers (all but saddles and body armor), potent sulfur (`blocktick.s`), decorated pots, the other combat enchantments
(Sharpness, Smite, Bane's damage, Knockback, Fire Aspect, Sweeping Edge, Unbreaking, Looting, the bow's and crossbow's), lingering clouds, sleeping, time and
weather, a rocket that pulls a gliding player (`glide.s` `_glide_boost`; `PARITY-itemuse.md` still says it is missing), the thrown ender eye
(`PARITY-blocks.md` still says it is missing).

Difficulty: asked by hunger, monsters' damage, spawning, fire, doors, bees and the wither. Not compared line by line.

From the second half I found code for, and did not list: village sieges, patrols, the trader and its despawning, cats of villages, phantoms, zombie
reinforcements, breaking doors, lightning's changes of mobs, falling stalactites and anvils, glowing outlines, loot of chest minecarts, item despawning,
fluids that begin to run after generation, the bonus chest's feature itself, solid boats, the world border, spectator menu, F3+F4, death screens,
raids, silverfish out of blocks, endermen carrying blocks, dolphins' treasure, bees' pollination, frogs' tongues, rabbits in gardens, "Johnny",
"Dinnerbone" and "jeb_", beds that end the night.
