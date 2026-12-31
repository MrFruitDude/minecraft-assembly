# What Horizon's client has and no file of ours covers

Made on 2026-12-29 by going through `reference/horizon/crates` and the module lists of `horizon-client/src` and
`horizon-client/src/game/interface`, against `docs/PARITY*.md` and `src/`. Only read, nothing here was run. Owners as of the lead's list of the same day. "Vanilla" = the
game of Mojang has it too, so it counts for parity. "Extra" = Horizon's own; those named in `docs/extras.md` and `docs/pvp.md`
there are off by default, so a fresh Horizon does not show them. Files without a path are in `horizon-client/src`,
`gi/` is `horizon-client/src/game/interface/`.

## Vanilla, can be built without an account or an outside service

| Area | What Horizon does | Files | Here | Owner |
|---|---|---|---|---|
| **Dialogs** | A server shows a window made of text, items, inputs and buttons: five kinds (notice, confirmation, multi_action, server_links, dialog_list), four inputs (text, checkbox, choice, slider). They come by packet in play and in configuration, by a `show_dialog` click in chat, book, sign or another dialog, from two rows of the pause menu and from the Quick Actions key (G). A button opens a link, runs a command with the inputs filled in, or sends a `custom` packet. A corner button always leads to a warning with "Disconnect"; an action may leave a "waiting" screen whose Back works after five seconds | `dialog.rs`, `dialog_screen.rs`, `gi/dialogs.rs`, `gi/quick_actions.rs`, `gi/screens.rs` | `dialog.s`, `dialogui.s`, `dlgcmd.s`, ready as a patch, played; no signs, data packs or LAN guests (`PARITY-dialog.md`) | Death messages |
| **Narrator** | Reads chat, system messages and the open screen aloud with macOS's own voice (`NSSpeechSynthesizer`) on a thread of its own. Four settings, Ctrl+B (Cmd+B) changes them with a toast. Every screen records per frame which widgets it drew; a driver works out what is new under the mouse or the focus and when to say it. Speech needs no service | `horizon-narrator` (`lib.rs`, `screen.rs`, `speech/mac.rs`), `screen_narrator.rs`, `gi/narrator.rs`, `gi/screen_info.rs`, `horizon-client-render/src/widgets.rs` | the option is kept, nothing speaks | Particles and weather |
| **Tutorial** | Hints for a new player as toasts: move, look, find a tree, punch it, open the inventory, craft planks. The step is kept in options.txt | `gi/tutorial.rs` | the option only | Natural mob spawning |
| **Locator bar** | In place of the experience bar: a dot for every waypoint the server tracks within 60 degrees of the view, with an arrow when it is above or below | `locator_bar.rs`, `gi/locator_bar.rs` | packet 142 is decoded, nothing draws it | Particles and weather |
| **End poem and credits** | Text rolls up under the logo after the first way out of the End, or from Credits & Attribution. The texts are the player's own files | `win_screen.rs` | missing (`PARITY-dimension.md`) | Natural mob spawning |
| **Game rules screen** | Rules by category with a search box; from Create New World and from World Options, which asks before changes are lost | `game_rules_screen.rs` | `rulesui.s`, ready as a patch (`PARITY-opui.md`) | Villagers and trading |
| **World Options** | From the pause menu: difficulty and its lock, game modes, commands, game rules; below that the multiplayer part: open to the local network, port, what guests may do | `game/network/lan_screen.rs` | `worldui.s`, ready as a patch, played alone and on a server (`PARITY-opui.md`) | Villagers and trading |
| **F3 screen, whole** | Titled groups of facts in two columns, three charts (F3+1, 2, 3), the maps of light and chunks, an options screen (F3+F6) with a profile file | `debug_layout.rs`, `debug_overlay.rs`, `debug_entries.rs`, `debug_chart.rs`, `debug_widgets.rs`, `gi/debug_options.rs` | `hud.s` has a short text of its own | Sky |
| **F3 keys** | F3 with a letter: hitboxes, chunk borders, reload, copy place, advanced tooltips and more; the coloured lines for them | `gi/debug_keys.rs`, `gizmos.rs`, `gi/debug_renderers.rs` | F3+F4 (`gamemode.s`); the others were not checked one by one | Sky |
| **Screens of operator blocks** | Command block, structure block, jigsaw, test block and test instance: edit screens with the box preview | `gi/block_editor.rs`, `game/administration/command_blocks.rs` | `opui.s`, `opbox.s`, ready as a patch: command, structure with its box, jigsaw, test block. No test instance (`PARITY-opui.md`) | Villagers and trading |
| **Social Interactions** | Players of the server in three tabs, search, a button to hide a player's chat. "Blocked" comes from the account and stays empty without it | `social_screen.rs` | `social.s`, ready as a patch, played (`PARITY-dialog.md`) | Death messages |
| **Code of Conduct** | The server's text in a scrolling field, "do not show again", Acknowledge, Disconnect | `gi/code_of_conduct.rs` | `conduct.s`, ready as a patch, played (`PARITY-dialog.md`) | Death messages |
| **Report details, reset chat, server links** (configuration) | Kept for crash reports and for the links dialog; reset chat empties the chat | `net.rs`, `gi/screens.rs` | links and reset chat ready as a patch, the links played; report details are only for Horizon's crash reports, nothing built (`PARITY-dialog.md`) | Death messages |
| **Input methods** | Text from an input method (accents, Chinese, Japanese) goes into the focused field; asked for only while one has the focus | `gi/ime.rs` | written: `ime.s`, `docs/PARITY-ime.md`; its hooks wait in `ime-lead.patch` and `ime-screens.patch` | Entity models |
| **Debug world** | World preset with every block state on a grid | `debugworld.rs` | missing | free |

Order I would build them in, by what a player notices: dialogs, code of conduct (it locks players out of servers), tutorial,
locator bar, credits, game rules screen, narrator, F3, operator blocks, social screen. Input methods matter to everyone who types
accents, and are small if `win.s` can pass the text on.

## Needs an account or an outside service: described only

- **Friends ("Play with Friends")**: the host opens the world to LAN and gets an invite code; a friend types it in. The code holds
  the host's addresses and an 80 bit secret; the two games talk through a tunnel encrypted end to end, straight if possible. To be
  reachable the host asks the home router for a port (PCP, NAT-PMP, UPnP), public STUN servers for its address, and may use a relay.
  No account, but outside servers and an open port in the router. `horizon-friends` (13 files), `horizon-relay`, `gi/../network/friends`.
- **Realms**: Mojang's rented servers: list, invites, backups, uploads. Every request needs the signed-in account and first asks if
  this client may use Realms at all. `realms.rs`, `realms/`, `docs/realms-availability.md`. An unofficial client should not ask.
- **Blocked players and chat reports**: from the account's service. `social_screen.rs`; the report button is off in Horizon too.
- **Cosmetics and the Horizon mark**: a service of Horizon is asked by player UUID. `horizon-cosmetics`, `gi/cosmetics`.
- **Discord presence**: `horizon-discord` speaks to a running Discord on this computer, under Horizon's own app id.
- **Browsers for packs and mods**: Modrinth's interface. `horizon-pack-browser`, `horizon-modrinth`, `gi/mod_browser.rs`.
- **Data collection, heartbeat, sharing of measurements**: opt-in uploads, and a ping that is on by default. `horizon-telemetry`,
  `horizon-heartbeat`, `horizon-perf-share`. I advise against copying these.

## Horizon's extras: no service needed, not vanilla

| Area | In one line | Files |
|---|---|---|
| Controllers | Pads in play and in menus with a cursor, glyphs, rumble, an on-screen keyboard; also Apple's GameController | `horizon-controllers`, `horizon-gamecontroller`, `horizon-dualsense`, `gi/pad*.rs`, `osk.rs` |
| Splitscreen | Several players in one window | `horizon-splitscreen`, `game/` |
| PvP & HUD | Widgets for speed, reach, armor, potions; hit colour, clear water | `horizon-pvp-hud`, `gi/hud_editor.rs` |
| Own name tag | The own name over the head in the third person | `horizon-name-tag`, `gi/names.rs` `own_name_tag` |
| Fullbright, dynamic lights | Full brightness; held lights light up what is near | `dynamic_light.rs` in `horizon-client-render`, `gi/dynamic_lights.rs` |
| Mouse Tweaks, sorting, smooth chat, music page, auto-reconnect, `/pregen` | Small conveniences | `docs/extras.md`, `reconnect.rs`, `gi/extras/` |
| Far terrain | Coarse land beyond the view distance, also from a Horizon server (`horizon:lod`) | `lod_net.rs`, `lod` in `horizon-client-render` |
| Shader packs, HDR | Own WGSL packs and the Iris/OptiFine format; HDR output | `horizon-shader-api`, `horizon-shaders`, `horizon-hdr` |
| OptiFine and Polytone packs | Connected textures, random mobs, custom skies and colours | `horizon-optifine`, `horizon-polytone`, `horizon-pack-formats` |
| Mods | Rust and wasm mods, NeoForge data, modpacks | `horizon-mod-*`, `horizon-port-pack` |
| Recordings | Record and play back (`.mcpr`), camera paths | `studio/`, `packet_source.rs` |
| Measuring | Captures, F3 charts of them, the benchmark run | `horizon-client-perf`, `horizon-perf*`, `benchmark.rs` |
| Server side | Anticheat, chat filter, item ledger, server tools | `horizon-anticheat`, `horizon-chat-filter`, `horizon-antidupe`, `horizon-server*` |

Own name tag is nearly free here: `client.s` already makes the plate and `score.s` the text.
