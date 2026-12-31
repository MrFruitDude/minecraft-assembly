# Hosting a world for others: design

Status: step A (`servenet.s`, `lanfind.s`) is built and tested, see "What step A is". Step B is built and tested in the real game (`src/serve.s`, `servechunk.s`, `serveent.s`; not in `MODS` until `build/patches/serve-main-*.patch` are in), see "What step B is". C to F are design; the design is approved. Follows Horizon's `horizon-client/src/lan/` (server side of protocol 779), `horizon-client/src/game/network/lan*` (its ties to the game), `horizon-protocol/src/login_server.rs` and `horizon-gameplay/src/commands/publish.rs`. `horizon-server` itself is only supervision and administration.

## The idea in three sentences
1. **Seats.** Our rules keep "the player" in fixed globals. Every player gets a seat, a copy of those globals. To let a guest act, serve.s copies the host's out and the guest's in, makes the same calls the local player makes (`_sv_use`, `_sv_break`, `_sv_click`, `_vit_tick`, ...), and copies back. All on the main thread, inside one tick.
2. **Events become packets.** `_lvl_hooks` (blocks, block entities, sounds, level events), the entity pool and a comparison of each seat with what was last sent give all outgoing play packets.
3. **Nothing changes for one player.** Without an open world there is one seat, no copy and no hook.

## Files (all new, mine)
| File | Content | Thread |
|---|---|---|
| `src/servenet.s` | listener, handshake, status, login, encryption, online check, compression, configuration, keep-alive, limits; hands over decoded frames | own |
| `src/serve.s` | open/close, seats, joining and leaving, tick order, movement checks, serverbound play packets into calls, chat, commands, menus | main |
| `src/serveent.s` | tracking per guest, entity data, movement deltas, equipment, effects, passengers | main |
| `src/servechunk.s` | chunk choice and batches, block and light changes, block entities; encoding is `chunkwire.s` | main |
| `src/lanfind.s` | announcement and the list that finds it | own |
| `test/t_servenet.s`, `t_serve.s`, `t_serveent.s`, `t_lanfind.s`, `test/serve_client.py`, `test/e2e_serve.py` | tests | |

Reused unchanged: `netbuf.s` (reads and writes every wire type), `netcrypt.s` (`_nc_session` gives both directions' keys, the server uses them swapped), `chunkwire.s` (`_cw_enc_*`), `http.s`, `nbt.s`, `json.s`, `command.s`, `score.s`. `net.s` is a client connection only. Its framing is private, so servenet.s has its own unless the Multiplayer agent wants to export it.

Exports of servenet.s: `_sn_open(SO)` -> port or -1 with `_sn_error`, `_sn_close`, `_sn_running`, `_sn_motd`, `_sn_conn(i)`, `_sn_state(i)`, `_sn_accept(i)`, `_sn_take(i, WB)`, `_sn_send(i, packet, len)`, `_sn_flush`, `_sn_kick(i, json)`, `_sn_release(i)`, `_sn_address`. Of lanfind.s: `_lanf_start`, `_lanf_list`, `_lanf_shown`, `_lanf_stop`, `_lanf_announce`, `_lanf_announce_stop`. Arguments are in each function's header.

Planned in serve.s: `_srv_open(w0 port or 0, w1 flags)` -> port or -1 with `_srv_error`; `_srv_close()`; `_srv_tick_begin()`, `_srv_tick_end()`; `_srv_active` u32; `_srv_each_seat(fn, ctx)`.

## Connection
- (Built.) One network thread with `poll` for all sockets (read, decrypt, inflate; deflate, encrypt, write). Only the online check blocks, so it gets a short-lived thread per login. Not two threads per connection as in net.s: up to 64 strangers may be connected.
- Order: handshake -> status, or Hello -> Key (X25519, no RSA) -> hasJoined -> encryption -> compression (threshold 256) -> LoginFinished -> configuration: brand, features, known packs, registries, tags, finish -> play.
- Registries: checked against Horizon's recorded join `session_lan_stand.bin`: the pack has all 34 synchronized registries with the same names in the same order, and all 807 tags sent there with the same ids. Vanilla's order inside a tag is in SEC_RECDATA (PARITY-pack.md). **First version only for clients that know the pack `minecraft:core` of 26.4.1**, as the game itself does; others are sent away with a text. Sending the contents too (219,792 instead of 13,801 bytes in the recording) comes later.
- Limits from Horizon: 8 players with the host, 10 connections per address, 3 of them before play, 64 spare; frames of 2 MiB; 400 packets a tick; 16 MiB queued per guest, and as much again already packed for the socket, so about 32 MiB is the real ceiling; login 10 s, configuration 120 s, silence 30 s, keep-alive every 15 s.
- The limits per address do not hold for private and local addresses (`_sn_address`).
- Announcement: 224.0.2.60:4445 every 1.5 s, `[MOTD]..[/MOTD][AD]port[/AD]`. The list keeps at most 64 and joins the sender's address, never one from the text.

## Safety
- `_srv_open` refuses unless `_auth_is_owner` answers 1, and closes the world to guests when that ends. The `make local` build has no signed-in owner and never hosts (lead's decision).
- Online check on by default. Off only by an explicit flag, as `online-mode` is; no screen offers it.
- The harness build has no sign-in: it skips the ownership check, and it has no code to ask a session service, so an online login there always fails. TEST_ENDPOINTS keeps the ownership check and asks only the mock on 127.0.0.1. `serve_client.py` tests opening, refusal and closing with the real `auth.s` against `mock_auth.py`; `t_servenet` does it with a stand-in for `auth.s`.
- Builds with HARNESS or TEST_ENDPOINTS bind 127.0.0.1 only and announce through the loopback interface with TTL 0. That is decided in the code, not by a test's argument. The session service is then the mock.
- Every serverbound packet is checked to its last byte; a bad one ends that connection only. Positions, slots, reach and menu numbers are checked before a seat is switched.

## A seat
| Part | Bytes | Part | Bytes |
|---|---|---|---|
| `_sv_inv` | 1,344 | itemuse `Liu` | 592 |
| `_sv_vit` | 384 | combat `Lq`, `Llast` | 180 |
| `_sv_menu` | 2,688 | itement `Lite` | 128 |
| ender chest | 864 | blkgame `bg` + sleep | 232 |
| PL, `_sv_hand`, `sv_*` | about 370 | `_veh_ride`, gamemode, `_passive_owner`, `_passive_player_uuid`, `_itement_uuid`, `_ew_rest` | about 200 |
| vitals `Lvst` | 1,232 | `_ai_player` (PV) | 192 |
| | | `_book_known` | 4,096 |

The table above was the plan. **What really belongs to a player is in `docs/seat.txt`**, found by test 5: 31,088 bytes, one change of seat takes about 0.7 to 1.2 microseconds (MacBook, 100,000 in a row). New against the plan: `_gm_prev`, the open trade (`_vil_ts`, `vil_title`), the workstations (`_work_wv`, parts of `wk`, the stonecutter's list), `sb_rec`, `gc_nar` with its attributes, `veh_pending`, and what the recipe book saw last (`tk_seen`, `tk_has`, 8 KB).
`_srv_seat_swap(seat)` lets the variables and a seat change places. Each module lists its part in a table `_<module>_seat` ({address, bytes}, ended by 0). There so far: survive.s, vitals.s, alive.s, score.s, combat.s, itement.s, entity.s, work.s, gamemode.s; `seat.py` compares them with the list. The lead's files have theirs too (survive, vitals, alive, score). Asked: the owners of itemuse, blkgame, vehicle, villager, gamecmd, book, boss.
`_sv_menu` points into `_sv_inv`, which stays valid because the contents move, not the addresses.

**Memory per guest:** seat 12.5 KB, connection buffers and tracking tables below 1 MB (estimate), queue at most 16 MiB. **Chunks are what costs:** 296,576 bytes each. A guest near the host needs none of their own. One far away needs 25 x 25 at view distance 10 = 185 MB; at 24 it would be 833 MB. First version: areas around guests at most 10 (gap 1).

**Every player has a body**, an EN of type player with an entity id, the host too. While a seat is in, that player is `_ent_g`'s G_PLAYER and the own body must not count, or arrows, pushes and explosions meet the same player twice. The others are met as bodies. So entity.s needs one variable, the body to pass over in `_ent_each`, `_ent_in_box`, `_ent_push` and picking. The host's body is not drawn on the host's screen. A hit on a body goes to the owner's seat.

**What a guest's turn must not do to the host.** Found by searching the rules for calls that leave them:
| Call | In a guest's seat |
|---|---|
| `_sv_menu_fn` (is `_cl_menu`: opens the screen) | serve.s's own function: OpenScreen to the guest |
| `_ui_chat`, `_ui_action` (blkgame, gamemode), `_pw_hit` | these modules call them directly: a function pointer, or a flag they ask. To the guest as a message, or dropped |
| `_stat_*`, `_vit_died_fn`, `_itement_taken` | would count in the host's file. A flag in stats.s that stops counting (`st_on` is private) |
| `_sb_*` with `_sb_me` | the seat has the guest's name, so scores go to the right player |
| `_book_*` | `_book_known` is in the seat, its lists for drawing are rebuilt for the host |
| `_gc_respawn_point`, `_vit_hooks` (death texts) | the guest's own point in the seat; the text goes to everyone |

Traps: `sv_be`, `_veh_ride` and the attacker in `Lvst` are pointers that can die while the seat is out. serve.s looks them up again by position or entity id when it switches in. Statistics are not kept for guests at first.

## What assumes one player today, and what I ask of its owner
Owner in brackets: L lead (gets patches), S "Saving", W "World generation", N "Natural mob spawning", B "Block behaviour", G "Game modes", H "Hostile", A "Animals: land", V "Villagers", C "Commands", U "GUI", me = I may make small proven changes. Not in the table: vehicle.s is "Vehicles", itemuse.s H, boss.s N, combat.s and itement.s me. net.s, netbuf.s, netcrypt.s, play.s and remote.s are the Multiplayer agent's and need no change.
Each owner of a private block exports `{address, size}` of its per-player part (vitals, itemuse, combat, itement, blkgame, vehicle, gamemode, passive, book). If a block also holds things of the world (`Lite` has a random generator, `bg` maybe), the owner says which part is the player's.

| Where | Today | Needed |
|---|---|---|
| `survive.s` `_sv_tick` (L) | player's part and the world's entity tick in one | parts to call alone, same order for one player: player before (vitals, death), world (`_ent_tick_all`, hoppers, block entities), player after (pickups, menu, book) |
| `alive.s` `_al_before`, `_al_after` (L) | the first half of `_al_before` fills the player's PV and XP, the second runs loading, spawning and despawning; `_al_after` is the player's (explosion push, arrows) | PV and XP filling as its own call, once per seat; `_al_after` once per seat; the rest once, with a list of players instead of `al_players` and count 1 |
| `main.s` `Ltick` (L) | skips the entities while the host's own chunk is missing | the world's part runs anyway while open; `_srv_tick_begin` before the player's part, `_srv_tick_end` after `_lvl_tick`; no pause while open |
| `player.s` (G) | `_player_tick` moves and senses at once | the sensing alone (water, ground, climbing, fall) for a guest whose client moves |
| `entity.s` (me) | `_ent_hurt(.., 1)` = the player; one G_PLAYER | a function pointer called before each entity's tick; a byte in EN for the seat; a function pointer when a body is hurt; the body to pass over |
| `aicore.s`, `hostile.s`, `passive.s`, `projectile.s`, `villager.s` (me, H, A, H, V) | see only `_ai_player`; 1 = the player in targets and owners | nothing at first, see below |
| `explode.s` (me) | hurts and pushes one player | that part once per seat (`_srv_each_seat`) |
| `level.s` `_lvl_sim` (S) | one centre and radius | done by W as `_lvl_sim_more` (up to 8 more), in the tree |
| `blkgame.s` `BG_VIEW` (B) | room for 4 blocks that somebody looks into | more: every guest may have a double chest open |
| `entworld.s` `ew_center`, `entsave.s` (S, N) | one centre; one owner UUID for pets and arrows | a list; the UUID of the body or seat that owns the thing, or a guest's pet is saved as the host's |
| `dimension.s` (S) | one level in memory, the host's | see below |
| `worldgen.s` (W) | `_gen_areas`: up to 8 more players | nothing, done |
| `stream.s`, `world.s` (S) | one centre; chunk table 64 x 64, one place per chunk | extra areas; a second table, see below |
| `save.s` (S) | one player file | read and write `players/data/<uuid>.dat` from the seat that is in |
| `_lvl_hooks` | one function per slot | nothing: serve.s calls the one it replaced and puts it back |
| `gamecmd.s` (C) | `gc_pl`, tag 0 = the player | who runs a command, names of all players in selectors, `/publish`, `/unpublish`, guests' permission level |
| `screens.s`, `lists.s` (U) | | World Options screen (26.x has it in place of "Open to LAN"), LAN rows in the server list |

**Mobs without touching about 40 places.** Before an entity ticks, serve.s puts in the seat of the player it deals with: the one it is after, otherwise the nearest. "1 = the player" is then right in all the code that runs. Hurting a mob gives it the attacker's seat. Deviation: a mob knows one player at a time, so it can not be angry at one and follow another. `_ai_player` as a list can replace this later.

**Two players far apart.** The chunk table (and stream.s's records) use the low 6 bits of x and z, so two areas push each other out. With distances R1 and R2 this is safe while two players are at most 57 - R1 - R2 chunks apart on each axis, for every pair (number from World generation, whose workers read further out than the loaded area): 37 chunks (592 blocks) at 10 and 10, only 23 (368 blocks) when the host sees 24. Above 53 - R1 - R2 the generator gets slow. First version: a guest farther away gets no new chunks and is held in place. Then: chunks outside the host's area go into a hash table that is asked only when the first table misses, so the host's path stays as fast. This needs the owner of stream.s and is the largest change outside my files.

**Dimensions.** Only one level is in memory (PARITY-dimension.md), and no tick runs while it is changed. First version: everybody is where the host is. `dimension.s` closes one dimension and opens the other (since 01:56 on 29 December). Until steps B and C have the respawn packet, the host's switch is refused while guests are there, with a message: that is the safe choice. After that the guests are taken along with a respawn packet, to the same exit. A guest's portal does nothing and says so. Vanilla and Horizon let each player be elsewhere (gap 3).

## Tick while open
read guests' packets (each in its seat) -> host's player part -> each guest's player part before -> world's entities -> each player's part after -> `_lvl_tick` -> tracking, blocks, light, sounds, inventories compared and sent -> flush.
Horizon runs guests before the host's world step in the same way (`tick_lan`). The exact order of each packet will be taken from it while building.

## Tests, all on 127.0.0.1
1. `t_servenet` + `serve_client.py`: status, login with and without encryption, mock session service (yes, no, down), wrong version, full, too slow, damaged streams, 64 idle strangers.
2. The registry and tag packets we build, compared with Horizon's recorded ones byte for byte (tags and registries in any order of names).
3. Every packet we send goes through `_play_decode`, which checks it to its last byte. That shows a valid form, not the right content; content is compared with the eight recorded sessions.
4. `e2e_serve.py`: the harness game hosts, `t_netplay` is the guest: join, walk, dig, place, chest from both sides, fight, die, respawn, chat, leave, come back with the same inventory.
5. (Built: `python3 -B test/seat.py`, about 10 s.) Is the seat complete? Take the host's state, run a guest's turn that differs in everything (hurt, eating, riding, chest open, other inventory, dead), switch back, and compare **all writable data of the game** (`__data`, `__bss`, `__common`) with before. Every changed address is named with `nm` and must be in a seat, in the guest's own record or on a short list of things of the world. This finds forgotten globals without knowing them. Besides: a world with nobody else plays bit for bit as today.
   Result: about 68 calls of a player (menus with naming, loom, stonecutter, map table; clicks, items, brushing, mobs, boat, chest cart, gliding, bed, harm, death) change 87 variables, all known. The host is compared after every single call of the guest and once more at the end: none of the host's variables is different. Before the last change of seat every byte of the guest's seat is flipped, so the two players differ in every part. `seat.py forget` leaves each part out once: noticed every time (49 of 49, before gamemode.s added four). Without the flip it is 39: for the other ten the calls here end in the same value for both players. One open leak: lying down writes to the host's chat (Block behaviour is asked).
   Limits: it knows only what these calls touch (not yet: a spectator looking through a mob, commands by a guest), and it does not see memory from malloc (statistics, attributes behind a pointer).
6. `t_lanfind`: announcement and list over loopback.
7. Not covered by any of these: Mojang's client. That needs a person with the game.

## Order
A. servenet.s and lanfind.s: need nothing from others. B. seats, join, chunks, walking, seeing each other, chat, leaving. C. digging, placing, menus, items, entities, damage. D. mobs, explosions, commands, screen, `/publish`, player files. E. far apart, view distance as the host's setting. F. the server without a window: seat 0 empty, no meshes, console.

## Left out
Chat signing (accepted, not checked or passed on), transfers, resource packs, code of conduct, Horizon's own channels, anticheat, mods, regions, vanilla's older versions.

## Gaps of the first version
Step E removes 1 and 2. 3 is a step of its own after E, in Horizon's way (decided by the lead); how two dimensions stay open is to be agreed with "Saving".
1. **At most 10 chunks around a guest.** Horizon uses the host's setting for everybody and loads one chunk more (`view_distance + 1`, `game/network/lan/mod.rs`).
2. **Two players at most 57 - R1 - R2 chunks apart** on each axis, R = view + 2 for a guest. Removed by a hash table for the chunks far from the host.
3. **Everybody is in the host's dimension.** Horizon keeps a level per dimension (`game/world/levels.rs`): the tick code reads one level, the one in place. The others are kept aside, and each one with players or forced chunks is swapped into place for its tick, as a guest is swapped in for a turn. `ticket_levels.rs` holds the chunk tickets. Shared by all levels: game time, day time, weather, game rules, scoreboard, maps and entities waiting to arrive through a portal. The same way fits us, because our rules also read one `LVL`.
4. Only clients that know the core pack of 26.4.1. Others are sent away with a text.
5. No icon in the server list answer.
6. Inflated packets up to 2 MiB in play and 128 KiB before it; vanilla allows 8 MiB.
7. The server calls itself "vanilla"; Horizon says "horizon" (`lan/conn.rs`) and switches its own channels on by that name.
8. No statistics for guests, and a mob knows one player at a time (see above).

Added by step B, until the step named:
9. `update_recipes` and `commands` are sent empty (C, D). Everything a guest does with blocks, items, menus and entities is read and ignored (C); commands are not run (D).
10. Done in step C (see "A guest's own tick"). His speed is told to others as that of one who stands, and counts as 0 in "moved too quickly".
11. Floating is never counted while he is in a chunk he has not got.
12. The host's screen shows guests without their names and skins, and guests see the host without the skin's properties, with all skin parts and the right hand. The host's arm does not swing for them (C).
13. Block entity data is made from our saved form by the names of `chunks.rs` `entity_tag` (servechunk.s `sc_rows`). A structure block that was set with half of its data is told with that half; Horizon always tells all of it. Changes without a change of the block need `_lvl_data_fn` in level.s (`build/patches/serve-level-data.patch`, asked of "Saving"); until then they arrive with the next change of the block.
14. The world border is always the largest one.
15. A guest who joins where the world's spawn is not loaded, or while the host is in another dimension, stands beside the host.
16. All guests' chunks together get 3 ms a tick (one takes about 0.2 ms, its biomes 0.4 ms the first time), at least one each. No encoded chunk is kept for the next guest.
17. `/kill`, `/damage`, `/tp`, `/effect` and blows on a guest do nothing to him yet (C, D). Commands know the host only.
18. While the host waits for chunks (a new life, another dimension) the world stands still, for guests too.

19. **Everybody's surroundings are loaded** (serve.s `loads`, stream.s `_stream_area`), but nobody waits for them: a guest who flies faster than the generator works moves on through chunks he does not have yet, as in the game. Beyond the reach of gap 2 he gets nothing new, stays connected, and finds everything again when he comes back. Above 53 - R1 - R2 the generator writes unfinished chunks out and back again and again.

20. **Step C so far: digging, the inventory, clicks in the own inventory, everything else that lives or moves is shown.** Not there yet:
   - The host does not see a guest's cracks (the others do). Guests get level events but no other sounds of the world.
   - Using an item or a block, and so every menu but the own inventory. What a guest opens, and his action bar, is dropped (`not_him` in serve.s).
   - Statistics and advancements stand still during his turn. A refused block that has a block entity comes back without its data.
   - His hand swap also ends the host's use in progress until itemuse.s has a seat table.
   - Creative: slots 1 to 4 of the inventory are ignored; picking an entity, and picking a block with its data, do nothing.
   - A click whose item has components we cannot hash is answered by sending the slot again. Clicks in the recipe book and choosing in a bundle are ignored.
   - What a guest carries is lost when he leaves, until player files exist (step D).

22. **A guest's own tick.** Missing:
   - His attributes go out as one number each, with all modifiers but the sprint worked into the base; vanilla sends the base and each modifier.
   - He has no bed, anchor or spawn point of his own: a new life starts at the world's spawn, or beside the host when that is more than 640 blocks from the host or in another dimension.
   - His speed, as the rules read it (exhaustion, elytra wear, powder snow), is what he moved since the last tick, not his client's own number.
   - `damage_event` names the kind of damage, not who did it. Arrows in the body, parrots on the shoulders and the drawn bow are not told.
   - The soul particles and sounds of an elytra start are the host's only; `gl_soul` in glide.s is not in a seat yet.
   - The place of his last death and the game mode before are told at a new life, not yet at a join: player files (step D) have to fill `SG_LDEATH` and `SG_PREV` before the login goes out.

21. **Entities as guests see them.** Missing:
   - Values no module of ours keeps, or that serveent.s does not read yet: the rolling bee, the goat's leap, the frog's tongue, a dancing piglin, a brute's immunity, the boost of a ridden pig or strider, the bow being drawn (living flag 8), arrows and stingers stuck in a body, particles of effects, a villager's bed, the trader's unhappy counter, the block a TNT looks like, where a falling block started, name and last output of a command block minecart, clouds with a particle of their own.
   - Displays, interactions and mannequins arrive without their data; donkeys, mules, llamas, camels, striders and skeleton horses with only what all animals have.
   - Attributes (greatest health, size, speed) and minecarts in small steps (an experiment of the game).
   - `damage_event` does not say by whom. A swing is always the main hand's. Of the `entity_event`s only dying (3), the puff (60) and a hit armor stand (32) are sent: no hearts, no shaking wolf, no eating sheep.
   - Particles and sounds of the world (see 20).
   - Leads: written, not tested, because lead.s is not in the game yet. `cushion`, `leash_knot`, `interaction` are not tested either, `/summon` does not know them.
   - A projectile of the host's names the host as its owner, as the game itself does; Horizon sends 0 there.

`_stream_area(w0 slot 0..7, w1 cx, w2 cz, w3 radius) -> w0` is in stream.s; serve.s calls it (`loads`) with the guest's view + 2: stream.s loads a circle, and the furthest chunk of ChunkTrackingView is less than view + the root of 2 away. Main thread, every tick for every slot, radius 0 = none (also when a guest leaves). Answer 0: served, or none asked for. -1: held back, more than 57 - R1 - R2 chunks on either axis from the host or from a served guest in a lower slot; the slot keeps the last area it had, and the wanted one starts by itself as soon as it fits. While no world runs the answer is -1, so just keep calling after a change of world. Light to R, chunks to R + 1, kept to R + 2, no meshes. stream.s calls `_gen_areas` itself, serve.s must not, not even after a 0.

**Dimensions until they are a step of their own** (`_srv_dim`): while guests are there, a portal or a command does not take the host to another dimension; a red line in the chat says so. A new life may not fail, so when it is in another dimension the guests are sent away with a text and may join again. With nobody there the host goes, and the world stays open.

A refusal between LoginFinished and the client's answer goes out in the configuration form. Horizon sends the login form there.

## What step A is
servenet.s and lanfind.s link with all 135 modules of the tree in all four builds, with no symbol missing or defined twice. They are in `MODS`; the game does not call them yet.

| Test | Result |
|---|---|
| `python3 -B test/serve_client.py` | 453 checks, 0 failures |
| `test/t_servenet.s` (registers kept, who may open) | 0 failures |
| `test/t_lanfind.s` (announcement and list over loopback) | 0 failures |
| errors built in on purpose | servenet 16 of 16 noticed; lanfind 5 of 6, the sixth (one unused poll entry more) has no effect |

serve_client.py checks:
- All 34 registries and 807 tags against Horizon's recorded join, in both directions and in order.
- Login offline and online, with the session service saying yes, no and nothing.
- 600 packets each way in 4 ways of sending and at 3 compression thresholds.
- Limits, time-outs, damaged streams, and a full server.
- The rule for addresses by table, and IPv6 on the loopback interface.
- The real `auth.s` against `mock_auth.py`: an owner opens, and the server closes by itself after signing out; a non-owner is refused.
- Our own `net.s` as the guest, offline and online, with keep-alives.

Not tested: the normal build's listener for the whole network (only its code, on ::1 and ::ffff:127.0.0.1), Microsoft's real session service, Mojang's client.

## What step B is
Links with all modules in the four builds. The script commands `share` and `unshare` are in the test build only.

Players join, get the world around the host, walk, see each other and the host, chat and leave. `_world_share(port, mode)` in main.s opens the world that is being played; nothing calls it yet but a command of the test build. The screen and `/publish` are step D.

| `python3 -B test/e2e_serve.py`, part | What it checks | Result |
|---|---|---|
| join | order and contents of a join against Horizon's recorded one (`session_lan_stand.bin`), without id, name, UUID and the state of the world | 28 checks, 0 failures |
| chunks | blocks, heights, biomes, light, block entities, changes and light at the edge | 829, 0 |
| move | walking, too quick, into a block, floating, teleports | 16, 0 |
| players | who sees whom, and when no more | 15, 0 |
| chat | both ways, broken text, forbidden characters | 14, 0 |
| host | no variable of the host changes by a guest's turn | 1, 0 |
| far, noise | distance limits; over 350 damaged packets | 8, 0 and 2, 0 |
| edge | the real game: a guest 30 chunks away from a host who has 3: 201 chunks come, 49 of them the same blocks and light as when the host is there himself; a block set and dug there; another guest elsewhere; 61 chunks away (out of reach) and back | 2981, 0 |
| ours | our own `net.s` and `play.s` as the guest | 10, 0 |
| game | the real game: opens on 127.0.0.1 only, ticks, chat, 15 s alive, saving with a guest there, the host's blows, `/kill`, `/damage`, `/tp` and a portal on the guest's body, Nether, new life, closing, opening again, leaving | 55, 0 |
| light | the real game: chunks sent before their light was done are right in the end | 474 chunks at all heights, 20 of them late, 0 failures |

`game` needs the six `serve-main-*.patch` and `light` needs `serve-stream.patch` as well; without the second a chunk can keep old light until the next change beside it.

Single player with and without the `serve-main` patches, with fixed chance in a quiet world: 41 answers (places, health, items, entities, block hashes), 2 pictures and all player and entity files are the same. Region files differ as they do between two runs of the old game, level.dat in the time of saving only.

Not tested: a window (the pause and the chat screen there), Mojang's client, two machines, the online check with step B (step A has it with the mock).

## Step C: a guest's turn
`turn_in` and `turn_out` in serve.s frame every call of the rules for a guest: the seat, `_srv_who` (his entity id, 0 = the host), the functions that would reach the host's screen, statistics and advancements. **Never one turn within another**: while a guest is in, the host's variables lie in that guest's seat, and `SG_PL` points at the host's. `pl_of` finds a guest's PL in both cases. When a block entity goes, `be_gone` closes the menu of everybody else who looks into it.

Digging follows `lan_actions/packets.rs`, `mining.rs` and `tick.rs`: 4.5 (creative 5) + 1 blocks, 70 % at the stop, the delayed destroy with its rate * (start + 1), cracks within 32 blocks, level events within 64, numbers acknowledged after the changes were sent. Not compared with a recording: Horizon has none of a guest who digs.

| Part | What it checks | Result |
|---|---|---|
| dig | hand, one hit, given up, too early, too far, bedrock, creative, spectator, adventure, leaving, the host's open chest, what others see and hear | 30 checks, 0 failures |
| things | the inventory: sent at the join and on change, creative slots, what is refused, held item, dropping, swapping hands, picking a block, armour and hands as others see them | 31, 0 |
| menus | clicks in the own inventory: taking, halves, number and off hand keys, double click, dragging, throwing, the 2x2 grid, armour, wrong hashes and states, slots and windows that are not there, closing | 27, 0 |
| mobs | items, orbs and mobs: a guest who adds up what he is told has each where the host has it, also after walking away, dying, coming late | 19, 0 |
| looks | 41 species with values of their own, and that 32 plain ones say nothing out of place | 75, 0 |
| objects | 23 things that are no mob, frames and paintings, a fireball's bundle, riders (a mob, the host; for early and late guests), a hit, dying, lightning, the host picking something up | 44, 0 |
| data | 23 blocks with something in them, in the chunk and alone: the names told are Horizon's, no loot table, registered player, command or chest content among them; changes of the data only; the same data is not told twice | 57 checks, 0 failures (2 fail without the level.s patch) |
| falls | three blocks cost nothing, ten cost 7; the kind of damage, the speed and the health as he and the other are told; healing after food; down and up again between two ticks is a landing; the host feels nothing | 9 checks, 0 failures |
| harm | fire and water, air running out and coming back, powder snow and thawing, a wither rose: health, flags, air, frost and effects as they are told | 11, 0 |
| glide | elytra: start, wear, second start, landing; a boat of the host's is not his; the host hurt, dying and living again as guests see it | 13, 0 |
| death | picking up, experience, hunger by sprinting, death by falling: his screen, the chat, his things on the ground, gone after 20 ticks; the order of a new life as in `respawn_with`, with the place of his death; all chunks again. The host's own last death stays empty | 21, 0 |
| crowd | 300 mobs, four guests: the end of a tick takes 6 us without guests and 66 to 80 us with them | 3, 0 |
| seats | the seat **of the linked game** has every P variable of seat.txt but the ones asked for: itemuse, vehicle, gamecmd, book, boss, sculk, glide | 2, 0 |

In every tick of these tests a checksum over all entities is taken before and after `_srv_tick_end`: showing them changes none.

**A guest's own tick.** `_srv_tick_end` has two halves. `_srv_live` gives each guest his tick (`_sv_tick_guest` in his turn: hunger, air, fire, effects, picking up) and takes away the bodies 20 ticks after death. `_srv_tell` then says what came of it and changes nothing in the world, which every test checks each tick. Moves are judged when they arrive: `way` lets `_vit_way` (vitals.s) count the fall, the landing and the exhaustion of that one move, because a client may send several between two ticks. The order of what he is told is `hub.rs` `sync_player_state`.

`serveent.s` keeps one record for each entity that some guest knows (`SE`), with what was last sent; its changes are written once and go to all who know it. `so_at` is the entity as it is told (what hangs on a wall, by its block). What a type has besides is a table: `ro_*` rows, `so_species`. Hits, death and swings are read from the entity's own counters, so no module had to change.

Clicks follow the packet's number of the last state and compare the guest's hashes with ours; what differs is sent again. There is no recording of a guest who clicks either.

The player's own tick is split so that a guest can have one: `_al_player` (alive.s), `_sv_tick_guest` (survive.s) and `_vit_way` (vitals.s), as patches for the lead. `python3 -B test/split.py DIR` compares the game with and without them, one player, fixed chance, tick by tick: identical over 1,660 ticks in three scenes (mobs, body, end). One changed bit in the player's height is noticed in all three.

## Decisions of the lead
`make local` never hosts. The normal build listens on the network only after the owner chose to open the world, never by itself. Hosting needs `_auth_is_owner` = 1, with the online check on by default; only the harness build tests with the mock, on 127.0.0.1. Gaps 1 to 3 are accepted for the first version. main.s, survive.s, alive.s, client.s, vitals.s and stats.s change only through small patches to the lead, single player bit for bit as today.
