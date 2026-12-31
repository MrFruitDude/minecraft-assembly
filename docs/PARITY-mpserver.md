# Local multiplayer test against real Horizon

A real `horizon-server` on 127.0.0.1 in offline mode, a second player that acts on command, and recordings
of everything the server sends. For whoever writes `src/net.s`, `src/netbuf.s` and `src/play.s`.

The recordings are in `build/fixtures2/session_<name>.*` (not in git: they hold registry data).

## Start, act, stop

One run is one heavy job, so it goes through the queue. The server lives as long as the command behind `--`:

```sh
tools/mpserver/start.sh --seed 5 --mode survival --port 25599 -- ./my_test.sh
```

`my_test.sh` gets `MP_PORT`, `MP_CONTROL`, `MP_NAME` and `MP_ARENA` (x,y,z of the middle). `start.sh` prints the
port and the control file when the server can be joined. Without `--` it returns and leaves the server running;
`tools/mpserver/stop.sh` ends it. Port 0 (the default) picks a free one.

Every start makes a new world: a stone floor of 25 x 25 with 8 blocks of air above, the spawn on its middle, noon,
no weather, no new mobs. Animals and monsters that came with the terrain are still there.

`python3 tools/mpserver/server.py do ...` acts on the running server:

| Action | What it does |
|---|---|
| `player STEP...` | A second player called Other joins, does the steps and leaves. Steps: `"goto X Y Z"`, `jump`, `sneak`, `"place X Y Z ITEM"`, `"break X Y Z"`, `"chat TEXT"`, `"drop ITEM"`, `"open X Y Z"`, `"wait SECONDS"` |
| `zombie X Y Z` | Summon a zombie |
| `item X Y Z [ITEM [COUNT]]` | An item lying there |
| `chest X Y Z [ITEM COUNT...]` | A filled chest |
| `say TEXT`, `command TEXT` | Any console command, with what it answered |
| `info` | The server's status and its players |

The control file (`build/mpserver/server/server/.horizon/engine.json`) holds a port and a token. Send
`auth TOKEN`, then `console COMMAND` lines; each gets one line of JSON back.

## Record and check

```sh
python3 tools/mpserver/record.py                 # all sessions, about 2 minutes
python3 tools/mpserver/record.py --sessions chest
python3 tools/mpserver/check.py                                            # recordings against the facts
python3 tools/mpserver/check.py --counts stand chest                       # the table below
```

| File | Content |
|---|---|
| `session_X.bin` | Every clientbound packet: `{u32 state, u32 id, u32 length, bytes}`, little-endian. State 2 login, 3 configuration, 4 play. The bytes are the body after the id, already decompressed |
| `session_X.txt` | The index: number, file offset, ms since connecting, state, id, name, length |
| `session_X.json` | The expected facts, from the server's console and log, never from the recorder's own parser |
| `session_X.sent.bin` | What the client sent, in the same format (state 0 is the handshake) |
| `session_X.wire` | The raw TCP bytes from the server, framed and compressed |

## The sessions

Recorded 2026-12-28 with seed 5, view distance 6, nightly 2026-12-28 of Horizon. All of them agree with the
server's own facts (`check.py`).

| Session | What happens |
|---|---|
| `stand` | Join and stand for 20 s in survival, among the mobs the terrain came with |
| `other_player` | A second client joins, walks a corner, jumps, sneaks, places two blocks, breaks one, chats, drops a diamond and leaves; the server fills 18 blocks and says a line |
| `other_player_by_other` | The same minutes seen by the second client |
| `zombie_item` | A zombie and an item are summoned nearby; the zombie is killed by command; the client picks up three apples |
| `chest` | The client opens a filled chest, one slot changes while it is open, the client closes it |
| `death` | A zombie kills the client in six hits; the client respawns |
| `full_registries` | A join that knows no data pack, so every registry entry comes whole (219,792 bytes instead of 13,801) |
| `lan_stand` | `stand` on a world opened to LAN from the game; the very first recording |

## How often each packet occurs

| State | Packet | stand | other_player | other_player_by_other | zombie_item | chest | death | full_registries | Largest body |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| login | login_finished | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 45 |
| login | setup_compression | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 2 |
| configuration | registry_data | 34 | 34 | 34 | 34 | 34 | 34 | 34 | 46644 |
| configuration | custom_payload | 3 | 3 | 3 | 3 | 3 | 3 | 3 | 44 |
| configuration | finish_configuration | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 0 |
| configuration | select_known_packs | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 23 |
| configuration | update_enabled_features | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 19 |
| configuration | update_tags | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 60905 |
| play | section_blocks_update | 437 | 776 | 539 | 19 | 11 | 34 | 6 | 60 |
| play | level_chunk_with_light | 213 | 213 | 213 | 213 | 213 | 426 | 213 | 63063 |
| play | ping | 425 | 330 | 256 | 143 | 121 | 272 | 65 | 4 |
| play | set_entity_motion | 636 | 500 | 222 | 16 |  | 41 |  | 8 |
| play | block_update | 262 | 608 | 378 | 22 | 24 | 43 | 9 | 11 |
| play | move_entity_pos | 270 | 273 | 127 | 12 | 1 | 16 |  | 11 |
| play | rotate_head | 328 | 149 | 116 | 8 |  | 15 |  | 3 |
| play | move_entity_pos_rot | 297 | 124 | 99 | 7 |  | 23 |  | 13 |
| play | light_update | 92 | 114 | 75 | 8 | 9 | 9 | 2 | 20517 |
| play | entity_position_sync | 27 | 135 | 17 | 1 |  | 1 |  | 43 |
| play | set_entity_data | 12 | 110 | 16 | 9 | 3 | 9 | 2 | 13 |
| play | level_event | 3 | 69 | 49 | 3 | 2 | 3 | 3 | 17 |
| play | add_entity | 14 | 98 | 10 | 4 | 1 | 2 |  | 54 |
| play | chunk_batch_finished | 12 | 12 | 12 | 12 | 12 | 24 | 12 | 1 |
| play | chunk_batch_start | 12 | 12 | 12 | 12 | 12 | 24 | 12 | 0 |
| play | set_time | 22 | 18 | 14 | 10 | 7 | 17 | 4 | 31 |
| play | update_attributes | 6 | 7 | 7 | 3 | 1 | 4 | 1 | 33 |
| play | remove_entities |  | 16 | 1 | 4 | 1 | 2 |  | 92 |
| play | set_health | 1 | 1 | 1 | 1 | 1 | 18 | 1 | 9 |
| play | block_destruction |  | 22 |  |  |  |  |  | 11 |
| play | sound |  | 7 |  | 3 | 2 | 7 |  | 31 |
| play | player_info_update | 3 | 3 | 2 | 2 | 3 | 2 | 2 | 37 |
| play | swing_animation |  | 11 |  |  |  | 6 |  | 5 |
| play | entity_event | 1 | 1 | 1 | 5 | 1 | 6 | 1 | 5 |
| play | recipe_book_add | 2 | 2 | 4 | 2 | 2 | 2 | 2 | 1700 |
| play | waypoint |  | 15 | 1 |  |  |  |  | 41 |
| play | change_difficulty | 1 | 1 | 1 | 1 | 1 | 4 | 1 | 2 |
| play | update_advancements | 1 | 1 | 3 | 1 | 1 | 2 | 1 | 22658 |
| play | container_set_content | 1 | 1 | 1 | 1 | 2 | 2 | 1 | 79 |
| play | set_default_spawn_position | 1 | 1 | 1 | 1 | 1 | 3 | 1 | 36 |
| play | add_transient_block |  | 8 |  |  |  |  |  | 9 |
| play | commands | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 244 |
| play | container_set_slot |  |  | 6 | 1 | 1 |  |  | 9 |
| play | game_event | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 5 |
| play | initialize_border | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 40 |
| play | player_abilities | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 9 |
| play | player_position | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 61 |
| play | post_effects | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 1 |
| play | set_chunk_cache_center | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 2 |
| play | set_experience | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 6 |
| play | ticking_state | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 5 |
| play | ticking_step | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 1 |
| play | login | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 100 |
| play | recipe_book_settings | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 8 |
| play | server_data | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 22 |
| play | set_equipment |  | 7 |  |  |  |  |  | 8 |
| play | set_held_slot | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 |
| play | update_recipes | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 4038 |
| play | damage_event |  |  |  |  |  | 6 |  | 6 |
| play | hurt_animation |  |  |  |  |  | 6 |  | 6 |
| play | block_changed_ack |  |  | 4 |  | 1 |  |  | 1 |
| play | move_entity_rot |  | 4 |  |  |  | 1 |  | 5 |
| play | system_chat |  | 3 | 1 |  |  | 1 |  | 587 |
| play | block_event |  |  |  |  | 2 |  |  | 12 |
| play | disguised_chat |  | 1 | 1 |  |  |  |  | 35 |
| play | keep_alive | 1 | 1 |  |  |  |  |  | 8 |
| play | player_chat |  | 1 | 1 |  |  |  |  | 281 |
| play | block_entity_data |  |  |  |  | 1 |  |  | 11 |
| play | open_screen |  |  |  |  | 1 |  |  | 33 |
| play | player_combat_end |  |  |  |  |  | 1 |  | 1 |
| play | player_combat_enter |  |  |  |  |  | 1 |  | 0 |
| play | player_combat_kill |  |  |  |  |  | 1 |  | 314 |
| play | player_info_remove |  | 1 |  |  |  |  |  | 17 |
| play | respawn |  |  |  |  |  | 1 |  | 56 |
| play | take_item_entity |  |  |  | 1 |  |  |  | 5 |

## Limits

- The client is not a full game: it has no gravity or collision, so knockback and pushes reach it as packets but
  do not move it. It walks in straight lines on flat ground.
- Chat is unsigned, as offline mode allows. Encryption never occurs: it belongs to online mode.
- Chunks, light, entity data and components are recorded but not checked against facts. Checked are joining,
  positions, block changes, entity spawns, chat, chest contents, health, death and respawn.
- Entity ids, timing and the mobs of the terrain differ from one recording to the next. Compare with the facts of
  the same recording.
- The other player's `RecOther` stream has no facts of its own.

## Safety

- The server listens on 127.0.0.1 only; so does its control port. Offline mode, no whitelist, no web panel, no
  backups, no update check. Mojang's server EULA is yours to accept: `MC_EULA=1`.
- Server and game run under `sandbox-exec`: no traffic off this machine, writes only to their own folder in
  `build/mpserver` and the system's temporary folders, no reading of the launcher's account files. At start
  Horizon asks Mojang for a public key; the sandbox refuses that and the log says `Failed to request Minecraft
  Services public key`. It does no harm in offline mode.
- The release in `build/bench` is only read.

## Fallback: a world opened to LAN

`tools/mpserver/start.sh --lan` and `stop.sh --lan` run the game itself, offscreen and silent, with a world opened to
LAN; `python3 tools/mpserver/host.py do help` lists what its player can do. It needs no account:
`OnlineMode::lan` in `reference/horizon/crates/horizon-client/src/lan/mod.rs` runs a host that is not signed in in
offline mode. `record.py` works with the dedicated server only.
