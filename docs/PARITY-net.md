# Network client up to the play state

Protocol 779 (26.4.1). Files: `src/netbuf.s` (wire types), `src/netcrypt.s` (cryptography), `src/net.s`
(connection, login, configuration, server list). Play packets belong to `src/play.s`.

Tested against `tools/mock_mc_server.py`, a recorded Horizon session and a running Horizon server (2026-12-28,
offline mode, 127.0.0.1), there also together with `play.s`. Encryption and the join of an online server were only
ever tested against the mock: the local server has no online mode.

## Differs from the brief

The brief asked for RSA PKCS#1 v1.5. **Protocol 779 has no RSA** (`crypto/session.rs`): both sides make an
X25519 key, HKDF-SHA256 derives an AES-128 key and an IV for each direction, and an HMAC digest takes the place
of the encrypted token. Horizon has RSA only in its adapter for older servers, which is not ported. The signed
SHA-1 hex form is there (`_nc_java_hex`, `_nc_server_hash`), but this protocol's join does not use it.

## What the lead has to do

- `Makefile`: add `net netbuf netcrypt` to `MODS`. `http`, `json`, `nbt`, `rng`, `pack` (`_lang_get`) are needed too.
- `main.s`: `_net_connect`, then `_play_poll` every frame (it calls `_net_poll`). Show `_net_state` while it
  is 1 to 3, `_net_error` at 5, then `_net_close`.
- While `_net_state` is 3, ask `_net_conduct` each frame. If it returns text, show it, then call
  `_net_conduct_accept` or `_net_close`. Without this the player waits forever on servers that have rules.
- Before `_net_connect`: set `_net_view_distance` (default 12). For online servers set `_net_join_token` and
  `_net_join_uuid` from our own sign-in (`auth.s`). Both are copied. NULL ends with a message that asks to sign in.

- Split `host:port` before the call (`server_status.rs` `split_address`) and pass 25565 when no port was typed. Only
  with port 25565 does a join ask for the SRV record `_minecraft._tcp.<host>`; IP addresses and `localhost` never do
  (`resolver.rs`). One redirect at most. A status request always keeps the typed address.

## Who answers what in play

`net.s` answers these itself and `_net_poll` never shows them: KEEP_ALIVE, PING, COOKIE_REQUEST, STORE_COOKIE,
RESOURCE_PACK_PUSH (declined), RESOURCE_PACK_POP, TRANSFER, DISCONNECT, START_CONFIGURATION (acknowledged; `_net_poll` then gives
0x10001). CUSTOM_PAYLOAD `minecraft:brand` is remembered and still handed on. Everything else goes to `play.s`,
bundle delimiters included.

## net.s

Main thread only, none of them blocks. A name may leave out `minecraft:`.

| Function | |
|---|---|
| `_net_connect(cstr host, w1 port, cstr name)` -> 0 | Starts connecting; closes an open connection first |
| `_net_close()` | Ends it at once; safe without one |
| `_net_state()` -> w0 | 0 none, 1 connecting, 2 login, 3 configuration, 4 play, 5 closed. 5 only after everything was polled |
| `_net_error()` -> cstr | Why it ended, `""` before |
| `_net_poll(u32 *id, const u8 **data, u64 *len)` -> 1/0 | Next play packet or event; bytes valid until the next call |
| `_net_send(w0 id, const u8 *body, len)` -> 0/-1 | Copies. -1 outside play, or before the last 0x10000 was polled |
| `_net_uuid(u8 out[16])`, `_net_brand(char *out, x1 cap)` | Player id from the server; the server's brand |
| `_net_conduct()` -> cstr/NULL, `_net_conduct_accept()` | The server's rules |
| `_net_reg_at(w0 i)`, `_net_reg(cstr)` -> RG* | Registries as sent |
| `_net_reg_entry(RG*, w1 id, NV *out)` -> x0 name, w1 has data | w1 0: use the client's own data pack |
| `_net_reg_index(RG*, cstr)` -> w0 id or -1 | |
| `_net_tag_at(w0 i)` -> TG*, `_net_tag(cstr registry, cstr tag, u32 *count)` -> u32 ids | Linear search: look up once |
| `_net_tags_apply(body, len)` -> 0/-1 | Play UPDATE_TAGS |
| `_net_feature(cstr)` -> 1/0 | |
| `_net_status(cstr host, w1 port)` -> handle | Server list ping, any number at once |
| `_net_status_poll(handle, NSR*)` -> 0 asking, 1 done, -1 failed | Pointers live as long as the handle |
| `_net_status_free(handle)` | At any time |
| `_net_srv_parse(reply, len, w2 id, out[264], u32 *port)` | 1 found, 0 none, -1 unusable, -2 cut |

Events of `_net_poll`: `0x10000` configuration finished, `_net_reg_*`, `_net_tag_*` and `_net_feature` read its data
from now on. `0x10001` the server went back to configuration or sent us elsewhere: drop the world.

```
.set RG_NAME, 0
.set RG_ENTRIES, 8
.set RG_COUNT, 16
.set TG_REG, 0
.set TG_NAME, 8            ; 0 = replaced, skip it
.set TG_IDS, 16
.set TG_COUNT, 24
.set NSR_LATENCY, 16       ; u32 ms
.set NSR_PROTOCOL, 20      ; i32, -1 when not sent; the counts likewise
.set NSR_ONLINE, 24
.set NSR_MAX, 28
.set NSR_VERSION, 32       ; 64 bytes
.set NSR_MOTD, 96          ; 512 bytes
.set NSR_SPANS, 608        ; 16 TS
.set NSR_NSPANS, 864
.set NSR_FAVICON, 872      ; cstr, base64 PNG, or 0
.set NSR_ERROR, 880        ; cstr or 0
.set NSR_SIZE, 896
```

Limits: frame 2 MiB, inflated packet 8 MiB (both `frame.rs`), 64 MiB waiting for the main thread, 256 MiB of
configuration data, 256 cookies and 1 MiB of cookies, connecting 10 s, silence 30 s. When the 64 MiB are full the
reader waits, and then keep-alives wait too: a main thread that stops polling loses its connection in the end.

## netbuf.s

Reader RB, errors stick: read everything, then ask `_nb_done` once (0, or -1 with the text in RB_ERR). Loops over a
count must stop when RB_ERR is set. Writer WB grows. Signatures are above each function in the file.

```
.set RB_PTR, 0
.set RB_END, 8
.set RB_ERR, 16            ; cstr or 0
.set RB_SIZE, 32
.set WB_BUF, 0
.set WB_LEN, 8
.set WB_SIZE, 32
.set TS_START, 0           ; TS: a run of text with one style
.set TS_LEN, 4
.set TS_COLOR, 8           ; RGB, -1 not set
.set TS_FLAGS, 12          ; 1 bold, 2 italic, 4 underlined, 8 strikethrough, 16 obfuscated
.set TS_SIZE, 16
```

- `_nb_`: `init fail left done u8 i8 bool u16 i16 i32 i64 f32 f64 angle uuid varint varlong optvarint count list bytes rest
  byte_array longs bitset bit pos sectionpos chunkpos lpvec3 str utf8 str_copy ident nbt nbt_trusted slot slot_delim
  template comp_find text text_json json_nbt`
- `_nw_`: `init reset free room u8 u16 i32 i64 bool f32 f64 angle uuid varint varlong bytes byte_array str optvarint pos
  sectionpos chunkpos bitset lpvec3 slot slot_delim template hashed`

**Item stacks.** `_nb_slot` fills an SK. Damage goes to SK_DAMAGE. Every other component stays as its original bytes
in SK's component blob, an NBT compound with one byte array `net`, so `_nw_slot` sends it back unchanged.
`_nb_comp_find(SK*, w1 type, RB *out)` opens one component's value.

## netcrypt.s

X25519, key schedule (`_nc_session`), AES-128-CFB8 with the ARMv8 instructions, SHA-1 hex forms, offline player id.
Hashes and HMAC are CommonCrypto from libSystem. `net.s` is the only user; signatures are in the file.

## Simplified or missing

- Item components are kept but not interpreted: names, enchantments and the like need `_nb_comp_find` and a decoder.
- `_nw_hashed` (container clicks) hashes damage and components 1, 2, 3, 4, 10, 19, 21, 34, 35, 49. Others are left out,
  so a server sends the slot again after a click on such an item.
- Text: selectors and scores show nothing; click and hover events are dropped. Keybinds and translations go
  through `_lang_get`.
- Configuration: dialogs, server links, custom report details and chat resets are read past. Server resource
  packs are always declined, so a server that requires one will disconnect.
- Client information is fixed except for the view distance: language en_us, all skin parts, right hand, chat on.
- Status: the ping from before 1.7 (`ping_legacy`) is missing, so very old servers show as failed. A server that
  answers but never returns the ping counts as failed too, as in Horizon.
- No older or newer protocol versions, no proxy, no LAN discovery, no chat signing.
- Duplicate NBT keys count against the memory quota as new keys, stricter than Horizon.

## Tests

```sh
tools/t.sh netbuf netcrypt nbt rng
ASFLAGS="-Wa,-defsym,TEST_ENDPOINTS=1" tools/t.sh net netbuf netcrypt nbt rng json http
```

`t_net` takes about 5 s. `MCASM_NET_PART` = `net`, `status`, `fuzz` or `build` picks a part; `MCASM_NET_VERBOSE=1`
lists the scripts. The player name picks the mock's script (`on_<name>` in the mock).

- The mock has its own key schedule and ciphers, written from Horizon's source and not from the assembly.
  Both sides compare a CRC over every play packet.
- `netbuf`: FIPS-197, SP 800-38A and RFC 7748 vectors, values of Horizon's tests, every cut of 10 packets,
  180,000 random rounds against a guard page.
- `net`: 51 scripted connections: split and merged segments, encryption, compression, transfer, 3 reconfigurations,
  a drop at 7 stages, 15 kinds of bad packets. The recorded Horizon session (11,646 play packets) runs plain, and again
  encrypted and cut at places that ignore packet borders; its registries and tags match a separate parser.
- Server list: a good answer, nonsense, a hang-up at 3 stages, texts too long for their fields, a refused port.
- 300 rounds of a connection and a status request closed after 0 to 127 polls (a fixed spread over some
  milliseconds, not random); no connection and no descriptor is left.
- 160,000 damaged streams through the login, configuration, play and status loops, one in eight of them compressed.
- All of it also under libgmalloc (the fuzz with 6,000 streams). It aligns to 16 bytes, so an overrun of a few bytes
  can stay unseen.

## Live tests

Both programs are built first; one ticket then runs both tests. `play` in place of `live` runs only the second.

```sh
export ASFLAGS="-Wa,-defsym,TEST_ENDPOINTS=1"
MCASM_NET_PART=build tools/t.sh net netbuf netcrypt nbt rng json http
TN=netplay tools/t.sh net play chunkwire netbuf netcrypt nbt rng json http pack item entity ../test/stub_piston jmath
tools/mpserver/start.sh --seed 5 -- python3 -B tools/mock_mc_server.py live
```

- `net.s` alone (`t_net.s`, 10 of 10 checks): 50 s in play, 213 chunks, 3 of 3 keep-alives answered with their number,
  a clean end. A relay that decodes by its own rules is the witness. It drops the answers of a second client, which the
  server kicks after 30 s ("Timed out").
- With `play.s` (`t_netplay.s`, a player that takes commands on stdin; 3 joins, 75 of 75 checks): each fact is asked from
  the server's console. Position, health, food, mode; a walk without a correction; 390 blocks around the spawn by
  their full state; one block broken, one placed, one out of reach refused and undone; the item in the hand; a second
  player's name, place, chat and leaving; chat both ways; a clean end. No packet was refused.
- Not covered live: light, biomes, block entities, `_play_chat_type`, containers, fighting, death, other dimensions.

With `TEST_ENDPOINTS` the session service is 127.0.0.1 and `_net_test_*` exist. The normal build has neither.
