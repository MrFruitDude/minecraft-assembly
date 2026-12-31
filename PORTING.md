# What is ported from Horizon

The target is parity with [Horizon](https://github.com/horizon-rust/horizon) at commit 20fba7c (Minecraft 26.4.1, protocol 779). Horizon is about 4.2 million lines of Rust in 92 crates. The rows are the 40 areas of its `docs/architecture.md`, plus a few it does not list.

- **exact**: in the game, and tested bit for bit against values produced by Horizon's own code
- **works**: in the game and tested, but simplified or not compared with Horizon
- **building** means some features still need integration or in-game checks
- **missing**: nothing exists

A row only leaves "building" when the feature works in the running game, not when its module passes its own test.

| # | Area | State | Notes |
|---|---|---|---|
| 1 | Game loop, tick order, frame pacing | works | 20 Hz tick, autosave, clean quit. Not Horizon's tick order |
| 2 | Mob spawning | works | Natural spawning by biome, light and caps for the ported species. Longer statistical runs are still queued |
| 3 | World save and load | works | 26.4.1 folder layout, all block states, chests and the like, player, mobs, scoreboard. Worlds of Minecraft 26.4.1 and Horizon open; flat, amplified and older ones are refused |
| 4 | World generation | works | With the same chunk order, 6 blocks differed across the tested areas in 52 of 68 biomes. Walking can change generation order and the placement of overlapping trees. Portals reach the Nether and the End. |
| 5 | Multiplayer client | works | Joined and played on Horizon's own server on this Mac. Account servers need the sign-in, which is untested |
| 6 | Agent control (`horizon-ctl`) | missing | The test build has its own script commands |
| 7 | CI and release | missing | |
| 8 | LAN host | building | The test build can host a world. The player menu still lacks the hosting controls. |
| 9 | Renderer core | works | Metal, frustum culling, translucency, distant terrain (`docs/LOD.md`). No occlusion culling |
| 10 | Launcher | missing | Only the Microsoft sign-in and ownership check |
| 11 | Mob types and species | works | Includes farm animals, pets, bees, foxes, parrots, pandas, dolphins, frogs and axolotls. Species coverage is incomplete. |
| 12 | Guests' actions on a server | building | [Local hosting tests](docs/PARITY-serve.md) cover movement, chat, digging, inventory and lighting updates. |
| 13 | Mods and modpacks | missing | Horizon's mods are Rust code or content packs |
| 14 | Mob AI | works | Path finding, goals, targets, attacks |
| 15 | Items and item use | works | Food, buckets, tools, bows, crossbows, tridents, throwables, potions, spawn eggs and leads. Rocket boosts while gliding still need a play test. |
| 16 | Options and settings | works | Options screens and options.txt |
| 17 | HUD, chat, tab list | works | Vanilla HUD, chat, boss bars, titles, player list, sidebar |
| 18 | Command execution | works | Most commands work, with scoreboard and teams. Gaps are listed in docs/PARITY-gamecmd.md |
| 19 | Chunk streaming, light | works | Sky and block light. Tickets: missing |
| 20 | Mob models and animation | works | All models from the player's jar, with armor, held items and player skins. Skins on servers: untested |
| 21 | Block behaviour | works | Doors, beds, redstone, pistons, fluids, fire, crops, containers, TNT, growing trees and more |
| 22 | Player movement and collision | exact | Collision and step resolution exact; walking, swimming and flying tested but not compared |
| 23 | Resource packs and models | works | Block and item models from the player's install, local pack switching and [server pack prompts](docs/PARITY-respack.md). |
| 24 | Container menus and inventory | works | Inventory, chests, furnaces, creative tabs |
| 25 | Workstations | works | Rules and screens of enchanting, anvil, brewing, grindstone, smithing, stonecutter, loom, cartography, also on servers. Beacon effects, lectern pages, crafter, new maps: building |
| 26 | Crafting and recipe book | works | In our own worlds and on servers. Recipe toasts: missing |
| 27 | Vehicles and mounts | works | Boats, rafts, chest boats, minecarts and riding saddled horses. |
| 28 | Villagers, trading, raids | works | Villagers take jobs, trade and restock. Raids continue after saving and reopening a world. |
| 29 | Title, worlds, startup | works | Title panorama, world list and new world creation. |
| 30 | Dedicated server | missing | |
| 31 | Particles and client effects | works | Block, mining, combat, explosion and water particles. From servers: untested. Rain and snow: building |
| 32 | Bosses and the End | works | Dragon fights, gateways, the exit portal and wardens. Leaving the End skips the credits. |
| 33 | Protocol and packets | works | Protocol 779 with encryption and compression; most packets compared with recordings |
| 34 | Multiplayer screens, friends | works | Server list, direct connect. Friends: missing |
| 35 | Dispensers | works | Dispensers and droppers; not every special item |
| 36 | Audio and music | works | Sound events and music from the player's own files |
| 37 | Integrated server and levels | building | [One dimension runs at a time](docs/PARITY-dimension.md). Switching saves the current dimension and loads the destination. |
| 38 | Command parsing | works | With suggestions in our own worlds |
| 39 | Benchmarks | building | Three-way comparison with Horizon and Minecraft Java |
| 40 | Explosions and TNT | works | TNT, creepers, beds and anchors |
| | Loot tables, mining speed, durability | works | Mining and block drops; loot of chests in structures not compared yet |
| | Health, hunger, effects, combat | works | With death messages |
| | Random generators, `Math`, noise | exact | |
| | Block picking, collision of moving boxes | exact | |
| | NBT | exact | |
| | Splitscreen, controllers, narrator, HDR, shaders, Discord, cosmetics, telemetry | missing | |
| | Windows, Linux, Intel | missing | ARM64 macOS only |

## Not in Horizon

Off by default, so that the game and its benchmarks stay as they are without them.

- [Nether wormholes](docs/WORMHOLES.md)
- [Hardware ray traced light](docs/RAYTRACING.md)
