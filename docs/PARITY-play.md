# Client play state and chunk wire format (`play.s`, `chunkwire.s`)

Protocol 779 (26.4.1). All 145 packets to the client are decoded and checked to their last byte. A packet is
applied as a whole or not at all. Layouts are from `horizon-protocol/src`, behaviour from `horizon-client/src/net.rs`,
`player_sync.rs` and `game/network/remote*`.

## What main has to do

1. `Makefile`: add `play chunkwire` to `MODS` (they need `net netbuf nbt pack item entity jmath rng`).
2. Once, after `_pack_open`, `_jm_init`, `_ent_init`: fill a PCB (below) and call `_play_init(PCB*)`. The PCB is copied; the
   CWC, VT and IV it points to must stay. Before each connection: `_play_reset`, then `_net_connect`.
3. Every frame: `_play_poll(most packets)`. -1 = over: show the text from `PT_DISCONNECT`, call `_net_close`.
4. Every tick, in this order:
   - `_play_tick_start` -> 1 when the player may move. 0: still loading, keep the loading screen, skip the player's tick
   - the player's own tick. It reads and writes `_play_me` (PM_POS .. PM_GLIDING, and PM_V* when driving)
   - `_play_send_state`
   - `_play_tick_entities`
   - `_play_tick_end`
5. On `PS_REGISTRIES`: set CWC_NBIOMES from `_net_reg("worldgen/biome")`, and give each `chat_type` entry to `_play_chat_type`
   (without it chat reads `<name> text`). Server biome and dimension numbers are positions in these registries, not pack ids.
   Usually `_net_reg_entry` gives only the name and w1 = 0, because both sides know the vanilla pack. Then read the client's own file:
   `_json_file("chat_type/chat")` (`chat.translation_key`, `chat.parameters`), `_json_file("dimension_type/overworld")` (`height`, `min_y`).
   `_play_chat_type(w0 id, cstr translation key, w2 parameters)`: two bits per parameter from the lowest up, 0 sender, 1 target, 2 content, then 3
   to end; sender and content = 0b111000. The key is not copied: it must stay, and end with a 0.
6. In PCB_ENTER: make the world, set CWC_NSECT to its height / 16, return its LVL. CWC_NSTATES is the number of ST records.
   CWC_CTX and the three sizes are read again for every chunk packet, so CTX may be the LVL. The functions in the CWC are fixed at `_play_init`.
7. On `PS_CONFIGURE`: drop the world. The entities are gone already (PCB_REMOVE was called for each).
8. **Run our own light engine on every PCB_SET.** The server sends new light only for chunks on the border of the view; everywhere else the
   client lights the changed blocks itself (`lan/hub/block_changes.rs`). LIGHT gives the light a chunk arrives with and those border updates.
   A sky section that never came takes the lowest layer of the next section above that did, or 15. A block section that never came is 0.
9. Before `_play_dig`, `_play_use*`, `_play_attack`, `_play_interact`: check reach, border, spectator mode. They only send and predict.
   After `_play_dig` bit 0: `_play_swing` and the arm animation.

## PCB: what the game gives

Every callback may be NULL. ctx is PCB_CTX. Pointers are valid during the call only. Everything runs on the main thread.
Other files get all constants with `.set PLAY_DEFS_ONLY, 1` and `.include "../play.s"`.

| Offset | Name | Call |
|---|---|---|
| 0 | CTX | |
| 8 | ENTER | (cstr dimension, w2 dimension type id, w3 0 login, 1 other world, 2 same world) -> LVL* |
| 16 | GET | (x, y, z) -> w0 state |
| 24 | SET | (x, y, z, w4 state, w5 0 server, 1 predicted, 2 prediction undone) |
| 32 | HITS | (x, y, z, w4 state) -> 1 if its collision meets the player's box |
| 40 | BROKEN | (x, y, z, w4 state) -> state left after breaking, e.g. water. NULL: air |
| 48 | HAVE | (cx, cz) -> 1 when the player's chunk is there and drawn. NULL: when it came |
| 56 | CHAT | (w1 PC_*, utf8, x3 len, u64 uuid[2] or NULL). PC_: 0 system, 1 player, 2 disguised, 3 error |
| 64 | TEXT | (w1 PT_*, utf8, x3 len). PT_: 0 title, 1 subtitle, 2 action bar, 3 header, 4 footer, 5 disconnect, 6 death, 7 menu title, 8 MOTD |
| 72 | SLOT | (w1 container, w2 slot, SK*, w4 state id). Container -1: the cursor, -2: slot as in SET_PLAYER_INVENTORY. Copy the stack |
| 80 | SPAWN | (EN*, w2 data) |
| 88 | REMOVE | (EN*) |
| 96 | META | (EN* or NULL for the own player, w2 index, w3 serializer, fields) |
| 104 | MOVED | (w1 PV_*): the server moved the own player. 0 teleport, 1 look, 2 velocity, 3 out of a block, 4 vehicle |
| 112 | STATE | (w1 PS_*, x2 value). 0 loaded, 1 configure, 2 closed, 3 mode, 4 dead, 5 vehicle or -1, 6 menu or 0, 7 registries |
| 120 | CWC | chunk callbacks, below |
| 128 | VT | the own player's vitals: health, food, XP and effects are written there |
| 136 | IV | the own inventory: window 0 and SET_PLAYER_INVENTORY are written there |
| 144 | ON | `fn[145]`: (ctx, u64 fields[], w2 id), called for each packet of that id after our own handling (TAKE_ITEM_ENTITY: before) |

`_play_me` (PM_*) and PI (known players) are described field by field at the top of `play.s`.

## CWC: chunks (`chunkwire.s`)

| Offset | Name | Call |
|---|---|---|
| 0 | CTX | |
| 8 | BEGIN | (cx, cz, w3 0 chunk, 1 light, 2 biomes) -> 0 to take it. Always first |
| 16 | SECTION | (w1 section from the bottom, u16 states[4096] in y z x order, w3 not air, w4 fluids) |
| 24 | BIOME | (w1 section, u16 biomes[4096]), one per block |
| 32 | LIGHT | (w1 section -1..n, sky or 0, block or 0), 2048 nibble bytes each; 0 = unchanged |
| 40 | HEIGHT | (w1 heightmap type, u16 heights[256]) |
| 48 | BLOCKENT | (x, y, z, w4 type, network NBT, x6 bytes) |
| 56 | END | (cx, cz, w3 0 chunk, 1 light, 2 biomes) |
| 64 | BLOCK | not used with `play.s`: PCB_SET gets these |
| 72 | FORGET | (cx, cz) |
| 80, 84, 88 | NSTATES, NBIOMES, NSECT | u32 |

With `play.s` a chunk outside of the server's radius + 3 is checked like any other and then dropped before BEGIN.
Decoders, each `(CWC*, packet, x2 bytes)` -> 0, or -1 for a bad packet, in which case nothing was called: `_cw_chunk`, `_cw_light`, `_cw_biomes`,
`_cw_section_blocks`, `_cw_block`, `_cw_forget`. `_cw_nbt_skip(p, end)` -> the byte after one NBT value or 0.
Batches: `_cw_batch_init(CWB*)`, `_cw_batch_start(CWB*, now)`, `_cw_batch_poll_start`, `_cw_batch_poll_end`, `_cw_batch_finish(CWB*, w1 chunks, now)` -> s0.
For hosting: `_cw_enc_chunk(CWE*, out, cap)`, `_cw_enc_light`, `_cw_enc_section_blocks`, `_cw_enc_paletted` -> bytes or -1.
CWE is described at the top of the file.

## Functions

Receiving: `_play_init(PCB*)`, `_play_reset()`, `_play_poll(w0 most)` -> n or -1, `_play_packet(w0 id, data, len)` -> 0 applied,
1 unknown, -1 refused, -2 over.
Reading: `_play_decode(w0 id, data, len, fields)`, `_play_layout(w0 id)`, `_play_each(layout, p, len, w3 count, fn(ctx, fields, w2 index), ctx,
remembered)`, `_play_text(out, cap, nbt, len)`, `_play_sublayout(w0 which, w1 id)` -> the layout of what a letter leaves as bytes: 0 the options of
particle type w1, 1 the value of entity data serializer w1, 2 the properties of argument parser w1, 3 a recipe display, 4 a slot display.
Asking: `_play_ent(w0 server id)` -> EN*, `_play_info(uuid*)` -> PI*, `_play_info_each(fn(ctx, PI*), ctx)`, `_play_inv_slot(w0 slot of window 0)`,
`_play_count(w0 what)`.
Tick: `_play_tick_start`, `_play_send_state`, `_play_tick_entities`, `_play_tick_end`.

| Doing | |
|---|---|
| `_play_select(w0 slot)` | hotbar |
| `_play_dig(w0 1 click 0 held, pos*, w2 face, s0 progress per tick)` -> 1 swing, 2 broken | also `_play_dig_stop`, `_play_dig_progress` -> s0 |
| `_play_use(w0 hand)`, `_play_use_on(w0 hand, pos*, w2 face, s0-s2 hit, w3 inside)` -> sequence | then `_play_predict(x, y, z, w3 state)` for what it places |
| `_play_attack(w0 id)`, `_play_interact(w0 id, w1 hand, d0-d2)`, `_play_swing()` | |
| `_play_change_mode(w0 mode)`, `_play_spectate(w0 id or -1)`, `_play_spectate_to(const u64 uuid[2])` | packets 5, 63, 64; the server decides |
| `_play_hand(w0)` | 4 drop stack, 5 drop one, 6 release, 8 swap hands, 9 stab |
| `_play_click(w0 slot, w1 button, w2 input, {i64 slot, SK*}[], w4 n, SK *carried, w6 container)` | call after `_menu_click` with the changed slots |
| `_play_close`, `_play_button(w0)`, `_play_creative(w0 slot, SK*)`, `_play_rename(cstr)`, `_play_trade(w0)` | |
| `_play_pick_block(pos*, w1 data)`, `_play_pick_entity(w0 id, w1 data)`, `_play_sign(pos*, cstr[4], w2 front)` | |
| `_play_chat(cstr)` | a leading `/` makes it a command; also `_play_chat_command(cstr)` |
| `_play_respawn()`, `_play_client_command(w0)`, `_play_command(w0 action, w1 data)` | 1 = ask for statistics |
| `_play_settings(cstr language, w1 view, w2 chat, w3 skin parts, w4 hand, w5 particles)` | |

## Packets to the client

"yes": applied here, then ON. "chunks": goes to the CWC, no ON. "ON": decoded and checked, and **nothing else happens** unless the game
puts a function into PCB_ON: this is the "ignored" list, 67 of 145.

`fields` are u64, numbered by walking the layout from left to right. The number of a field never changes: absent values are 0, and
every branch of `{..|..}` has its own fields. Letters: `v V o` VarInt, VarLong, optional VarInt (-1 none); `D` VarInt that is not 0;
`b B c h i l` integers; `f d` raw float bits; `S I N y R k K T` text, identifier, NBT, bytes, rest, components, item stack (`K1`: not empty), item template: pointer and length;
`P` x, y, z; `U` high, low; `L` 3 f64; `#` holder set: count + 1 or 0 for a tag, pointer, length; `g` signature: id or -1, pointer; `Q` particle: id, pointer, length;
`X` steps; `C` commands; `E e` entity data, equipment: pointer, length; `A` longs: pointer, count; `F` pointer; `%x` pointer, length.
`?e` presence, then e. `[e]` count, pointer, length: read the elements with `_play_each("e", ...)`. `@e` holder id, or -1 and e.
`$` remembers a value, `&m e` e if it has a bit of m, `=m e` e if bit number `value` of m is set, `~m e` if not.

| Id | Name | Applied | Layout | Fields |
|---|---|---|---|---|
| 0 | BUNDLE_DELIMITER | yes |  | handled in the receive loop |
| 1 | ADD_ENTITY | yes | `` vUvdddLcccv `` | id, uuid, kind, position, velocity, pitch, yaw, head_yaw, data |
| 2 | ADD_ENTITY_MOTION | yes | `` vL `` | id, impulse |
| 3 | ANIMATE | ON | `` vb `` | id, action |
| 4 | AWARD_STATS | ON | `` [vvv] `` | stats |
| 5 | BLOCK_CHANGED_ACK | yes | `` v `` | sequence |
| 6 | BLOCK_DESTRUCTION | ON | `` vPb `` | id, pos, progress |
| 7 | BLOCK_ENTITY_DATA | ON | `` PvN `` | pos, kind, tag |
| 8 | BLOCK_EVENT | ON | `` Pbbv `` | pos, b0, b1, block |
| 9 | BLOCK_UPDATE | chunks |  | pos, state: `_cw_block` |
| 10 | BOSS_EVENT | ON | `` Uv{Nfvvb\|\|f\|N\|vv\|b} `` | id, action {0 add: name, progress, color, overlay, flags; 1 remove; 2 progress; 3 name; 4 color, overlay; 5 flags}. Flags 1 darken, 2 music, 4 fog |
| 11 | CHANGE_DIFFICULTY | yes | `` vB `` | difficulty, locked |
| 12 | CHUNK_BATCH_FINISHED | yes | `` v `` | size |
| 13 | CHUNK_BATCH_START | yes |  |  |
| 14 | CHUNKS_BIOMES | chunks |  | `_cw_biomes` |
| 15 | CLEAR_TITLES | ON | `` B `` | value |
| 16 | COMMAND_SUGGESTIONS | ON | `` vvv[S?N] `` | id, start, length, suggestions (text, tooltip) |
| 17 | COMMANDS | ON | `` C `` | nodes, root |
| 18 | CONTAINER_CLOSE | yes | `` v `` | container |
| 19 | CONTAINER_SET_CONTENT | yes | `` vv[K]K `` | container, state, items, carried |
| 20 | CONTAINER_SET_DATA | ON | `` vhh `` | container, id, value |
| 21 | CONTAINER_SET_SLOT | yes | `` vvhK `` | container, state, slot, item |
| 22 | COOKIE_REQUEST | yes | `` I `` | key |
| 23 | COOLDOWN | ON | `` Iv `` | group, duration |
| 24 | CUSTOM_CHAT_COMPLETIONS | ON | `` v[S] `` | action, entries |
| 25 | CUSTOM_PAYLOAD | ON | `` IR `` | channel, data |
| 26 | DAMAGE_EVENT | yes | `` vvoo?(ddd) `` | id, source_type, cause, direct, position |
| 27 | DEBUG_BLOCK_VALUE | ON | `` PD?R `` | pos, update |
| 28 | DEBUG_CHUNK_VALUE | ON | `` lD?R `` | pos, update |
| 29 | DEBUG_ENTITY_VALUE | ON | `` vD?R `` | entity_id, update |
| 30 | DEBUG_EVENT | ON | `` DR `` | event |
| 31 | DEBUG_SAMPLE | ON | `` Av `` | sample, kind |
| 32 | DELETE_CHAT | ON | `` g `` | signature |
| 33 | DISCONNECT | yes | `` N `` | reason |
| 34 | DISGUISED_CHAT | yes | `` N@(S[v]NS[v]N)N?N `` | message, chat_type |
| 35 | ENTITY_EVENT | yes | `` ic `` | id, event |
| 36 | ENTITY_POSITION_SYNC | yes | `` vv$=2([dddv]B)~2(ddd)fffB `` | id, path kind, path steps or end position, yaw, pitch, head yaw, on ground |
| 37 | EXPLODE | ON | `` dddfi?Q?@(S?f)[Qffv] `` | center, radius, block_count, particle, sound, block_particles |
| 38 | ADD_TRANSIENT_BLOCK | ON | `` Pv `` | pos, state |
| 39 | FORGET_LEVEL_CHUNK | chunks |  | `_cw_forget` |
| 40 | GAME_EVENT | yes | `` bf `` | event, param |
| 41 | GAME_RULE_VALUES | ON | `` [IS] `` | entries |
| 42 | GAME_TEST_HIGHLIGHT_POS | ON | `` PP `` | absolute, relative |
| 43 | MOUNT_SCREEN_OPEN | yes | `` vvi `` | container, columns, entity |
| 44 | HURT_ANIMATION | yes | `` vf `` | id, yaw |
| 45 | INITIALIZE_BORDER | ON | `` ddddVvvv `` | center_x, center_z, old_size, new_size, lerp_time, absolute_max_size, warning_blocks, warning_time |
| 46 | KEEP_ALIVE | yes | `` l `` | id |
| 47 | LEVEL_CHUNK_WITH_LIGHT | chunks |  | `_cw_chunk` |
| 48 | LEVEL_EVENT | ON | `` iPiB `` | kind, pos, data, global |
| 49 | LEVEL_PARTICLES | ON | `` QBBdddffffffvv `` | particle, override_limiter, always_show, pos, dist, max_speed, count, randomization |
| 50 | LIGHT_UPDATE | chunks |  | `_cw_light` |
| 51 | LOGIN | yes | `` iB[I]vvvBBBvIvoB?(IP)vvBB `` | player_id, hardcore, levels, max_players, chunk_radius, simulation_distance, reduced_debug_info, show_death_screen, limited_crafting, spawn, online_mode, enforces_secure_chat |
| 52 | LOW_DISK_SPACE_WARNING | ON |  |  |
| 53 | MAP_ITEM_DATA | ON | `` vcB?[vccc?N]b$&255(bbby) `` | map_id, scale, locked, decorations, patch |
| 54 | MERCHANT_OFFERS | ON | `` v[vvkK1?(vvk)Biiiifi]vvBB `` | container, offers, level, xp, show_progress, can_restock |
| 55 | MOVE_ENTITY_POS | yes | `` vvX `` |  |
| 56 | MOVE_ENTITY_POS_ROT | yes | `` vvXcc `` |  |
| 57 | MOVE_MINECART_ALONG_TRACK | yes | `` v[ddddddccf] `` | id, steps |
| 58 | MOVE_ENTITY_ROT | yes | `` vBcc `` |  |
| 59 | MOVE_VEHICLE | yes | `` dddff `` | position, yaw, pitch |
| 60 | OPEN_BOOK | ON | `` v `` | hand |
| 61 | OPEN_SCREEN | yes | `` vvN `` | container, menu, title |
| 62 | OPEN_SIGN_EDITOR | ON | `` Pv `` | pos, front |
| 63 | PING | yes | `` i `` | id |
| 64 | PONG_RESPONSE | ON | `` l `` | id |
| 65 | PLACE_GHOST_RECIPE | ON | `` v%r `` | container, display |
| 66 | PLAYER_ABILITIES | yes | `` cff `` | flags, flying_speed, walking_speed |
| 67 | PLAYER_CHAT | yes | `` vUv?F256S256ll[g]?Nv$=4A@(S[v]NS[v]N)N?N `` | global_index, sender, index, signature, content, timestamp, salt, last_seen, unsigned_content, filter, chat_type |
| 68 | PLAYER_COMBAT_END | ON | `` v `` | duration |
| 69 | PLAYER_COMBAT_ENTER | ON |  |  |
| 70 | PLAYER_COMBAT_KILL | yes | `` vN `` | id, message |
| 71 | PLAYER_INFO_REMOVE | yes | `` [U] `` | uuids |
| 72 | PLAYER_INFO_UPDATE | yes | `` b$[U&1(S16[16S64S?S1024])&2?(Uly512y4096)&4v&8B&16v&32?N&64v&128B] `` | actions, entries |
| 73 | PLAYER_LOOK_AT | yes | `` vddd?(vv) `` | from, target, entity |
| 74 | PLAYER_POSITION | yes | `` vddddddffi `` | teleport, position, delta, yaw, pitch, relatives |
| 75 | PLAYER_ROTATION | yes | `` fBfB `` | yaw, relative_yaw, pitch, relative_pitch |
| 76 | RECIPE_BOOK_ADD | ON | `` [v%rov?[#]b]B `` | entries, replace |
| 77 | RECIPE_BOOK_REMOVE | ON | `` [v] `` | ids |
| 78 | RECIPE_BOOK_SETTINGS | ON | `` BBBBBBBB `` | books |
| 79 | REMOVE_ENTITIES | yes | `` [v] `` | ids |
| 80 | REMOVE_MOB_EFFECT | yes | `` vv `` | id, effect |
| 81 | RESET_SCORE | ON | `` S?S `` | owner, objective |
| 82 | RESOURCE_PACK_POP | ON | `` ?U `` | id |
| 83 | RESOURCE_PACK_PUSH | yes | `` USS40B?N `` | id, url, hash, required, prompt |
| 84 | POST_EFFECTS | ON | `` [I] `` | effects |
| 85 | RESPAWN | yes | `` vIvoB?(IP)vvc `` | spawn, keep |
| 86 | ROTATE_HEAD | yes | `` vc `` | id, head_yaw |
| 87 | SECTION_BLOCKS_UPDATE | chunks |  | `_cw_section_blocks` |
| 88 | SELECT_ADVANCEMENTS_TAB | ON | `` ?I `` | tab |
| 89 | SERVER_DATA | yes | `` N?y `` | motd, icon |
| 90 | SET_ACTION_BAR_TEXT | yes | `` N `` | text |
| 91 | SET_BORDER_CENTER | ON | `` dd `` | x, z |
| 92 | SET_BORDER_LERP_SIZE | ON | `` ddV `` | old_size, new_size, lerp_time |
| 93 | SET_BORDER_SIZE | ON | `` d `` | size |
| 94 | SET_BORDER_WARNING_DELAY | ON | `` v `` | delay |
| 95 | SET_BORDER_WARNING_DISTANCE | ON | `` v `` | blocks |
| 96 | SET_CAMERA | yes | `` v `` | camera_id; one that is not here changes nothing |
| 97 | SET_CHUNK_CACHE_CENTER | yes | `` vv `` | x, z |
| 98 | SET_CHUNK_CACHE_RADIUS | yes | `` v `` | distance |
| 99 | SET_CURSOR_ITEM | yes | `` K `` | item |
| 100 | SET_DEFAULT_SPAWN_POSITION | yes | `` IPff `` | pos, yaw, pitch |
| 101 | SET_DISPLAY_OBJECTIVE | ON | `` vS `` | slot, objective |
| 102 | SET_ENTITY_DATA | yes | `` vE `` | id, values |
| 103 | SET_ENTITY_LINK | ON | `` ii `` | source, dest |
| 104 | SET_ENTITY_MOTION | yes | `` vL `` | id, velocity |
| 105 | SET_EQUIPMENT | yes | `` ve `` | id, slots |
| 106 | SET_EXPERIENCE | yes | `` fvv `` | progress, level, total |
| 107 | SET_HEALTH | yes | `` fvf `` | health, food, saturation |
| 108 | SET_HELD_SLOT | yes | `` v `` | slot |
| 109 | SET_OBJECTIVE | ON | `` Sb$=5(Nv?(v{\|N\|N})) `` | name, method, display |
| 110 | SET_PASSENGERS | yes | `` v[v] `` | vehicle, passengers |
| 111 | SET_PLAYER_INVENTORY | yes | `` vK `` | slot, item |
| 112 | SET_PLAYER_TEAM | ON | `` Sb$=5(NNNvv?vb)=25[S] `` | name, method, parameters, players |
| 113 | SET_SCORE | ON | `` SSv?N?(v{\|N\|N}) `` | owner, objective, score, display, number_format |
| 114 | SET_SIMULATION_DISTANCE | yes | `` v `` | distance |
| 115 | SET_SUBTITLE_TEXT | yes | `` N `` | text |
| 116 | SET_TIME | yes | `` l[vVff] `` | game_time, clocks |
| 117 | SET_TITLE_TEXT | yes | `` N `` | text |
| 118 | SET_TITLES_ANIMATION | ON | `` iii `` | fade_in, stay, fade_out |
| 119 | SOUND_ENTITY | ON | `` @(S?f)vvffl `` | sound, source, id, volume, pitch, seed |
| 120 | SOUND | ON | `` @(S?f)viiiffl `` | sound, source, x, y, z, volume, pitch, seed |
| 121 | START_CONFIGURATION | yes |  |  |
| 122 | STOP_SOUND | ON | `` b$&1(v{\|\|\|\|\|\|\|\|\|\|})&2S `` | source, sound |
| 123 | STORE_COOKIE | yes | `` Iy5120 `` | key, payload |
| 124 | SWING_ANIMATION | yes | `` vvvv `` | id, hand, kind, duration |
| 125 | SYSTEM_CHAT | yes | `` NB `` | content, overlay |
| 126 | TAB_LIST | yes | `` NN `` | header, footer |
| 127 | TAG_QUERY | ON | `` vN1 `` | transaction, tag |
| 128 | TAKE_ITEM_ENTITY | yes | `` vvv `` | item, player, amount |
| 129 | TELEPORT_ENTITY | yes | `` vddddddffiB `` | id, position, delta, yaw, pitch, relatives, on_ground |
| 130 | TEST_INSTANCE_BLOCK_STATUS | ON | `` N?(vvv) `` | status, size |
| 131 | TICKING_STATE | yes | `` fB `` | rate, frozen |
| 132 | TICKING_STEP | ON | `` v `` | steps |
| 133 | TRANSFER | yes | `` Sv[SS] `` | host, port, properties |
| 134 | UPDATE_ADVANCEMENTS | ON | `` B[S?S?(NNTvi$&1S)[[S]]Bff][S][S[S?l]]B `` | reset, added, removed, progress, show |
| 135 | UPDATE_ATTRIBUTES | ON | `` v[vd[Idv]] `` | id, values |
| 136 | UPDATE_MOB_EFFECT | yes | `` vvvvb `` | id, effect, amplifier, duration, flags |
| 137 | UPDATE_RECIPES | ON | `` [S[v]][#%s] `` | properties, stonecutter |
| 138 | UPDATE_TAGS | yes | `` [I[I[v]]] `` | registries |
| 139 | PROJECTILE_POWER | yes | `` vd `` | id, power |
| 140 | CUSTOM_REPORT_DETAILS | ON | `` R `` | kept as bytes |
| 141 | SERVER_LINKS | ON | `` [B{N\|v}S] `` | links |
| 142 | WAYPOINT | ON | `` v{\|\|}B{S\|U}I?(bbb)v{\|vvv\|vv\|f} `` | operation, id, style, color, target |
| 143 | CLEAR_DIALOG | ON |  |  |
| 144 | SHOW_DIALOG | ON | `` @N `` | dialog |

`net.s` answers 22, 33, 46, 63, 82, 83, 121, 123 and 133 itself and never hands them on. The handlers here serve tests and other transports.

## Rules that are ported

- **Movement**: position when moved more than 2.0e-4 or on the 20th tick, rotation when changed, else ground and collision only when changed.
  Input, sprint, flying and gliding on change. Riding: rotation every tick, vehicle when driving. Nothing 20 ticks after death.
- **Teleports** are confirmed at once, relative flags included, and answered with a full position.
- **Loading**: PLAYER_LOADED once the server announced its chunks and the own one is there; 30 s at most; not for spectators and the dead.
- **Prediction**: up to 1024 open blocks; the server's state comes back with the acknowledgement; the player is put out of a block that returned.
- **Chunk batches**: vanilla's running average, new for each connection, answer 0.01 to 64 chunks per tick.
- **Remote entities**: EN with EF2_REMOTE, EN_ID is the server's id. Living ones use the stepped queue, players and boats, rafts, minecarts, displays
  and orbs their three ticks (as Horizon: a new three with every packet, however far it is, and the pitch stays), the rest moves at once. Head, body, swing, hurt, death and walk animation run in `_play_tick_entities`.
- **Bundles** apply together, 4096 packets at most.

## Simplified or missing

- Text is plain: colors, click and hover events are lost. Signed chat is shown, not verified; our own messages are unsigned.
- Entity data: shared flags, air, pose, health and the like go into EN; every entry also goes to PCB_META, from which remote.s takes the species data into EN.
- Mob body turning uses 75 degrees for every type.
- Minecarts glide straight to the last step of the track. Vehicles driven by this client jump on a stepped teleport.
- Heightmaps of a wrong length are skipped, not refused.
- Not checked: width x height of shaped recipe displays, cycles in the command tree, contents of debug values and dialogs, exact nesting limit of
  recipe slot displays, the 2 MiB NBT memory quota in chunks.
- Resource packs are declined. Container clicks hash only the components that `_nw_hashed` knows.

## Tests

`tools/t.sh play netbuf nbt pack item entity ../test/stub_piston chunkwire jmath rng` (about 1 s) and `tools/t.sh chunkwire`. `test/stub_net.s` stands in for `net.s`.
`play.s` and the real `net.s` have played on the local Horizon server together (offline mode): see "Live tests" in `PARITY-net.md`, which also says what that did not cover.

- `play_packets.bin`: 316 packets to the client decoded to Horizon's values; 94 packets from the client byte for byte.
- `play_packets2.bin`: all 372 packets of 62 more types decoded to Horizon's values: every particle with options, every entity data serializer, all recipe
  and slot displays, every command argument with properties, all boss, team, objective, waypoint and filter kinds. Of raw bytes (custom payload, book and
  map data, NBT that is not a plain text) the recording has the number only; of 14 the places of the chunks. One byte more is refused where the packet
  does not take the rest as it is. With one recorded value changed per packet the test fails for each of them (360 with integers, 73 with floats, 159 with text).
- `play_chunks.bin`: all 16 chunks with 1 to 4096 different states and 1 to 64 different biomes per section: blocks, biomes, block count, light layers, height
  maps and block entities are Horizon's. The count of fluids is not in the recording; the sessions below check it.
- 8 recorded Horizon sessions, their 23,026 **play** packets to the client (login and configuration packets are for `net.s` and are skipped here; its document
  names a replay of `lan_stand` only): none refused, no byte left over in any of them (also none behind the last section of a chunk), entity data
  always up to its end mark. Against each recording's own `.json`: joining, game mode, name and UUID, position, health and food at the end, the floor,
  placed, broken and filled blocks, the other player's path, jump, end and leaving, chat, the dropped item, zombie and item, the apples picked up, the chest's
  contents at first and at the end, its lid, all 14 health values, the death message. Batch answers and teleport confirmations are as recorded.
- What the recorder did not check: all 1,917 chunks (46,008 sections) have as many blocks and fluids as the server counted, fit their WORLD_SURFACE map, and
  have block entities only on such blocks. Light obeys the light rule in all 16,220,160 cells of each session's 165 chunks that have all four neighbours, sky and
  block, except 22 to 774 cells within 15 steps of a later block change: those are the client's to light.
- 200,000 damaged packets here and 135,000 in `chunkwire`, each ending at an unreadable page: no crash.
- Values of Horizon's own tests: chunk palettes, light masks, batch rate, stepped interpolation, relative teleports, predictions, chat signatures.
- **Not proven**: 142 of the 145 packets are proven field by field. 50 (light update) is read completely in the recordings and shares its reader with the
  chunk packet. Never compared with bytes from Horizon: **16** (command suggestions; ported from the Rust source) and **140** (report details; unknown bytes
  for Horizon too).
- **Moving entities**: `play_interp.bin`, 320 ticks of a zombie, a player, a boat and an arrow, two runs each: position, yaw, pitch, head, body and walk are the same bits. An arrow's
  yaw may be whole turns away from Horizon's (ours goes there the short way). Its flight, minecarts, orbs and armor stands are not in the trace. A minecart's yaw eases here like a
  boat's; `tick_remote_objects` of Horizon eases only its position. The trace found three faults of boats, corrected since: they jumped past 64 blocks, eased their pitch, and ignored a
  second packet to the same place.
