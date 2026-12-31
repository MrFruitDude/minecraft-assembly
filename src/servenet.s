; The network side of hosting: listens, answers the server list, takes players through login and configuration,
; and hands their packets to the main thread. serve.s decides what they mean.
; Source: horizon-client/src/lan/conn.rs (serve_connection, serve_status, serve_login, authenticate, configure, PlayConn),
; lan/mod.rs (Shared: limits, admission, status), horizon-protocol/src/login_server.rs and frame.rs.
;
; One thread serves every connection with poll. Only the question to the session service blocks: each gets a thread for
; itself, which holds nothing of the connection but its record CK.
; `lock` guards what both sides use: CN_Q, CN_INQ, CN_NIN, CN_VIS, CN_KICK, CN_QFULL, CN_PLACE, a slot's state FREE, and
; CK_DONE and CK_GONE. Everything else of a connection belongs to the network thread until CN_VIS says it can be read.
;
; Who may host: nobody in a LOCAL_INSTALL build. Otherwise _auth_is_owner has to say 1, when it opens and every second
; after. The HARNESS build has no sign-in and skips that. HARNESS and TEST_ENDPOINTS listen on 127.0.0.1 only and never
; ask the real session service. Nothing at run time can change any of this.
.include "macros.inc"
.include "parity.inc"

.ifdef HARNESS
.set LOOP_ONLY, 1
.endif
.ifdef TEST_ENDPOINTS
.set LOOP_ONLY, 1
.endif

.set PROTOCOL, 779                  ; horizon-protocol/src/lib.rs PROTOCOL_VERSION
.set PROTO_1_20_5, 754              ; below: "outdated client" (conn.rs serve_connection)

; ids of horizon-protocol/src/ids.rs
.set HS_INTENTION, 0
.set ST_C_RESPONSE, 0
.set ST_C_PONG, 1
.set ST_S_REQUEST, 0
.set ST_S_PING, 1
.set LG_C_DISCONNECT, 0
.set LG_C_KEY, 1
.set LG_C_FINISHED, 2
.set LG_C_COMPRESSION, 3
.set LG_C_OPTIONS, 6
.set LG_S_HELLO, 0
.set LG_S_KEY, 1
.set LG_S_QUERY, 2
.set LG_S_ACK, 3
.set LG_S_COOKIE, 4
.set LG_S_APPLIED, 5
.set CF_C_PAYLOAD, 1
.set CF_C_DISCONNECT, 2
.set CF_C_FINISH, 3
.set CF_C_REGISTRY, 7
.set CF_C_FEATURES, 13
.set CF_C_TAGS, 14
.set CF_C_PACKS, 15
.set CF_S_INFO, 0
.set CF_S_COOKIE, 1
.set CF_S_PAYLOAD, 2
.set CF_S_FINISH, 3
.set CF_S_PACKS, 7
.set CF_S_LAST, 9
.set PL_C_DISCONNECT, 33
.set PL_C_ALIVE, 46
.set PL_S_COOKIE, 21
.set PL_S_ALIVE, 28
; crypto/session.rs
.set OPTION_ENCRYPTION, 1
.set OPTION_COMPRESSION, 2

; netbuf.s, netcrypt.s, http.s, json.s
.set RB_ERR, 16
.set RB_SIZE, 32
.set WB_LEN, 8
.set WB_CAP, 16
.set WB_SIZE, 32
.set CF_SIZE, 192
.set NK_SHARED, 0
.set NK_SALT, 32
.set NK_PROTO, 40
.set NK_ANAME, 48
.set NK_AKEY, 64
.set NK_BNAME, 80
.set NK_BKEY, 96
.set NK_A2B, 112
.set NK_B2A, 128
.set NK_DIGEST, 208
.set NK_IVIN, 240                   ; server -> client: what goes out here
.set NK_IVOUT, 256
.set NK_JOIN, 272
.set NK_SIZE, 320
.set HR_STATUS, 0
.set HR_BODY, 8
.set Z_NEXT_IN, 0
.set Z_AVAIL_IN, 8
.set Z_NEXT_OUT, 24
.set Z_AVAIL_OUT, 32
.set Z_TOTAL_OUT, 40
.set Z_SIZE, 112

; SO: what _sn_open is told
.set SO_PORT, 0                     ; u32, 0 = any free one
.set SO_FLAGS, 4                    ; u32
.set SNF_OFFLINE, 1                 ; no online check: names are taken on trust
.set SO_MAX, 8                      ; u32 players with the host, 0 = 8
.set SO_THRESHOLD, 12               ; i32 compression from this size on, -1 = none
.set SO_MOTD, 16                    ; cstr
.set SO_HNAME, 24                   ; cstr, 0 = nobody plays here (a server without a window)
.set SO_HUUID, 32                   ; u8[16], big-endian

; states of a connection
.set S_FREE, 0
.set S_HAND, 1                      ; awaits the handshake
.set S_STATUS, 2
.set S_HELLO, 3                     ; awaits the name
.set S_KEY, 4                       ; awaits the client's key
.set S_CHECK, 5                     ; the session service is asked. Nothing is read.
.set S_APPLIED, 6                   ; awaits "encryption is on"
.set S_ADMIT, 7                     ; waits for a place. Nothing is read.
.set S_ACK, 8                       ; awaits the end of the login
.set S_CONF, 9                      ; awaits the client's packs
.set S_FINISH, 10                   ; awaits the end of the configuration
.set S_PLAY, 11
.set S_CLOSING, 12                  ; the last words are on their way
.set S_LEFT, 13                     ; no socket; the main thread has not let go yet

; what the main thread sees
.set SNV_NONE, 0
.set SNV_JOIN, 1                    ; ready to play, _sn_accept takes it in
.set SNV_PLAY, 2
.set SNV_LEFT, 3                    ; gone, _sn_release frees the place

; CN. From CN_LATENCY to CN_BRAND is for serve.s as well.
.set CN_STATE, 0
.set CN_FD, 4
.set CN_SINCE, 8                    ; ns
.set CN_DEAD, 16                    ; ns when this step has to be over, 0 = never
.set CN_LAST, 24                    ; ns of the last bytes that came
.set CN_WLAST, 32                   ; ns since when the socket takes nothing
.set CN_KASENT, 40
.set CN_KAID, 48
.set CN_KAPEND, 56
.set CN_ITHR, 60                    ; i32 compression in, -1 off
.set CN_OTHR, 64
.set CN_ICRYPT, 68
.set CN_OCRYPT, 72
.set CN_PUBLIC, 76                  ; not a local or private address
.set CN_WAIT, 80                    ; counts among its address's connections before play
.set CN_PLACE, 84                   ; has a player's place
.set CN_ASKED, 88                   ; status: the list has its answer
.set CN_EOF, 92                     ; 1 the other side ended, 2 so do we
.set CN_SHUT, 96
.set CN_REV, 100                    ; what poll said
.set CN_ADDR, 104                   ; u8[16]
.set CN_IBUF, 120
.set CN_IPOS, 128
.set CN_ILEN, 136
.set CN_ICAP, 144
.set CN_WOUT, 152                   ; WB of frames
.set CN_WPOS, 184
.set CN_CHECK, 192                  ; CK
.set CN_Q, 200                      ; WB {u32 length, packet}...
.set CN_INQ, 232                    ; WB {u32 id, u32 length, bytes}...
.set CN_NIN, 264
.set CN_VIS, 268
.set CN_KICK, 272                   ; malloc'd JSON text
.set CN_QFULL, 280
.set CN_LATENCY, 284                ; ms
.set CN_UUID, 288                   ; u8[16], big-endian
.set CN_NAME, 304                   ; cstr, at most 16
.set CN_PROPS, 328                  ; WB: the profile's properties as GameProfile has them
.set CN_INFO, 360                   ; the client's settings
.set CI_LANG, 0                     ; cstr
.set CI_VIEW, 52                    ; i32
.set CI_CHAT, 56
.set CI_COLORS, 60
.set CI_SKIN, 64
.set CI_HAND, 68
.set CI_FILTER, 72
.set CI_LISTED, 76
.set CI_PARTICLES, 80
.set CI_SIZE, 88
.set CN_BRAND, 448                  ; cstr[48]
.set CN_CDER, 496                   ; the client's key as it came, a malloc'd copy, and its length
.set CN_CFIN, 512
.set CN_CFOUT, CN_CFIN + CF_SIZE
.set CN_NK, CN_CFOUT + CF_SIZE
.set CN_SIZE, CN_NK + NK_SIZE
.set NCONN, 128

; CK: one question to the session service
.set CK_DONE, 0
.set CK_GONE, 4
.set CK_RESULT, 8                   ; 1 yes, 2 no, 3 nobody answered
.set CK_NAME, 16
.set CK_DIGEST, 40
.set CK_UUID, 88
.set CK_PROPS, 104                  ; WB
.set CK_SIZE, 136

.set MAX_FRAME, 0x1fffff            ; frame.rs
.set EARLY_FRAME, 128 << 10         ; before play: no packet there is this long
.set MAX_QUEUE, 16 << 20            ; waiting for a guest who reads too slowly. As much again may be framed already.
.set MAX_WIRE, 256 << 10            ; framed ahead of the socket
.set MAX_INPACKETS, 4000            ; hub.rs PACKETS_PER_TICK * 10: more waits in the socket
.set MAX_INBYTES, 4 << 20
.set SPARE, 64                      ; mod.rs SPARE_CONNECTIONS
.set PER_ADDRESS, 10                ; mod.rs
.set BEFORE_PLAY, 3                 ; mod.rs BEFORE_PLAY_PER_ADDRESS
.set MAX_PROPS, 16                  ; conn.rs MAX_LOGIN_PROPERTIES and what follows
.set CHUNK, 65536

.set EINTR, 4
.set EAGAIN, 35

; SV
.set SV_ON, 0
.set SV_STOP, 4
.set SV_THREAD, 8
.set SV_LFD, 16
.set SV_PIPE, 20
.set SV_MAX, 28
.set SV_THR, 32
.set SV_FLAGS, 36
.set SV_NOW, 40
.set SV_OWNED, 48                   ; ns of the last look at the ownership
.set SV_PORT, 56
.set SV_HOST, 60                    ; somebody plays here
.set SV_PRIV, 64
.set SV_DER, 96                     ; 44
.set SV_HUUID, 144
.set SV_HNAME, 160                  ; 24
.set SV_BUILT, 184
.set SV_STAT, 192
.set SV_TMP, 224                    ; a packet in the making
.set SV_CFG1, 256                   ; up to the question for packs
.set SV_CFG2, 288                   ; the rest of the configuration
.set SV_TAKE, 320                   ; WB
.set SV_ZBUF, 352                   ; what the last packet inflated to
.set SV_ZCAP, 360
.set SV_ENDING, 368                 ; ns when all has to be over, 0 = open
.set SV_LOST, 376                   ; ended by itself
.set SV_ZIN, 384
.set SV_ZOUT, SV_ZIN + Z_SIZE
.set SV_MOTD, SV_ZOUT + Z_SIZE      ; 1024
.set SV_PAUSE, SV_MOTD + 1024       ; ns until which nobody is let in: no more files
.set SV_SIZE, SV_PAUSE + 8

.data
.p2align 3
lock:
    .quad 0x32AAABA7
    .space 56
.globl _sn_error
_sn_error: .quad 0                  ; cstr: why _sn_open refused, or why hosting ended
; seconds as in conn.rs and mod.rs, in ns
.ifdef TEST_ENDPOINTS
.globl _sn_test_http, _sn_test_public, _sn_test_v6, _sn_times
_sn_test_http: .quad 0              ; port of a session service on 127.0.0.1
_sn_test_public: .quad 0            ; 1: count 127.0.0.1 as an address from outside
_sn_test_v6: .quad 0                ; the listener of the normal build, but on ::1 (1) or on ::ffff:127.0.0.1 (2)
_sn_times:
.endif
times:
T_LOGIN:   .quad 10000000000        ; READ_TIMEOUT of each step before the configuration
T_CHECK:   .quad 45000000000        ; two requests of http.s
T_ADMIT:   .quad 30000000000        ; for the place of the same player who still plays
T_CONF:    .quad 120000000000       ; ConfigurationLimits::automatic
T_SILENCE: .quad 30000000000
T_WRITE:   .quad 30000000000        ; WRITE_TIMEOUT
T_ALIVE:   .quad 15000000000        ; KEEP_ALIVE_EVERY
T_ROOM:    .quad 2000000000         ; MAKE_ROOM_AFTER
T_CLOSE:   .quad 2000000000
T_STATUS:  .quad 5000000000         ; STATUS_EXPIRE
.zerofill __DATA,__bss,sv,SV_SIZE,4
.zerofill __DATA,__bss,conns,CN_SIZE*NCONN,4
.zerofill __DATA,__bss,fds,8*(NCONN+2),3

.section __DATA,__const
.p2align 3
; lan/data.rs SYNCHRONIZED, in its order
.macro REG n
    .section __TEXT,__cstring,cstring_literals
Lr\@: .asciz "minecraft:\n"
    .section __DATA,__const
    .quad Lr\@
.endm
synced:
    REG "worldgen/biome"
    REG "chat_type"
    REG "trim_pattern"
    REG "trim_material"
    REG "wolf_variant"
    REG "wolf_sound_variant"
    REG "pig_variant"
    REG "pig_sound_variant"
    REG "frog_variant"
    REG "cat_variant"
    REG "cat_sound_variant"
    REG "cow_variant"
    REG "cow_sound_variant"
    REG "chicken_variant"
    REG "chicken_sound_variant"
    REG "zombie_nautilus_variant"
    REG "painting_variant"
    REG "sulfur_cube_archetype"
    REG "dimension_type"
    REG "damage_type"
    REG "banner_pattern"
    REG "enchantment"
    REG "jukebox_song"
    REG "instrument"
    REG "test_environment"
    REG "test_instance"
    REG "dialog"
    REG "world_clock"
    REG "timeline"
    REG "decorated_pot_pattern"
    REG "block_transformer"
    REG "worldgen/block_state_provider"
    REG "block_sound_set"
    REG "dispense_behavior"
    .quad 0
tag_regs:                           ; TG_REG 0..6 (parity.inc)
    REG "block"
    REG "item"
    REG "entity_type"
    REG "fluid"
    REG "worldgen/biome"
    REG "damage_type"
    REG "enchantment"
local_regs:                         ; read from data files and neither built in nor synchronized: a client has no such
                                    ; registry, so their tags stay here (data.rs load_tags)
    REG "advancement"
    REG "context_float_provider"
    REG "context_int_provider"
    REG "enchantment_provider"
    REG "item_modifier"
    REG "loot_table"
    REG "predicate"
    REG "recipe"
    REG "slot_source"
    REG "trade_set"
    REG "trial_spawner"
    REG "villager_trade"
    REG "worldgen/carver"
    REG "worldgen/density_function"
    REG "worldgen/feature"
    REG "worldgen/flat_level_generator_preset"
    REG "worldgen/material_condition"
    REG "worldgen/material_rule"
    REG "worldgen/multi_noise_biome_source_parameter_list"
    REG "worldgen/noise"
    REG "worldgen/noise_settings"
    REG "worldgen/placed_feature"
    REG "worldgen/processor_list"
    REG "worldgen/structure"
    REG "worldgen/structure_set"
    REG "worldgen/template_pool"
    REG "worldgen/world_preset"
    .quad 0
core_pack:                          ; data.rs CORE_PACK
    .quad Lcp1, Lcp2, Lcp3
.section __TEXT,__cstring,cstring_literals
Lcp1: .asciz "minecraft"
Lcp2: .asciz "core"
Lcp3: .asciz "26.4.1"
.text

.macro LOCK
    ADR x0, lock
    bl _pthread_mutex_lock
.endm
.macro UNLOCK
    ADR x0, lock
    bl _pthread_mutex_unlock
.endm
; the time a step may take, from now, into CN_DEAD
.macro WITHIN t
    ADR x9, \t
    ldr x9, [x9]
    ldr x10, [x20, #SV_NOW]
    add x9, x9, x10
    str x9, [x19, #CN_DEAD]
.endm
.macro STATE s
    mov w9, #\s
    str w9, [x19, #CN_STATE]
.endm
.macro BAD text
    CSTR x0, "\text"
    b bad
.endm
.macro KICK key
    CSTR x0, "\key"
    mov x1, #0
    bl kick
.endm

; ---------------------------------------------------------------- sending, on the network thread
; In all of it x19 = CN and x20 = sv.

; pkt(w0 id): begins a packet in SV_TMP
.p2align 2
pkt:
    str xzr, [x20, #SV_TMP + WB_LEN]
    mov w1, w0
    add x0, x20, #SV_TMP
    b _nw_varint
; put(): sends SV_TMP
put:
    ldp x0, x1, [x20, #SV_TMP]
; send_body(x0 packet, x1 len): frames, compresses and encrypts it behind what waits for the socket
.p2align 2
send_body:
    ENTER
    mov x21, x0
    mov x22, x1
    ldr x23, [x19, #CN_WOUT + WB_LEN]
    cbnz x23, 1f
    ldr x9, [x20, #SV_NOW]
    str x9, [x19, #CN_WLAST]
1:  ldr w24, [x19, #CN_OTHR]
    tbnz w24, #31, 2f
    cmp x22, x24
    b.hs 3f
    add x0, x19, #CN_WOUT           ; too short to compress: a 0 in front
    add w1, w22, #1
    bl _nw_varint
    add x0, x19, #CN_WOUT
    mov w1, #0
    bl _nw_u8
    b 21f
2:  add x0, x19, #CN_WOUT
    mov w1, w22
    bl _nw_varint
21: mov x9, #MAX_FRAME
    cmp x22, x9
    b.hi 8f
    add x0, x19, #CN_WOUT
    mov x1, x21
    mov x2, x22
    bl _nw_bytes
    b 6f
3:  add x25, x20, #SV_ZOUT
    mov x0, x25
    bl _deflateReset
    mov x0, x25
    mov x1, x22
    bl _deflateBound
    mov x26, x0
    add x1, x26, #8
    add x0, x19, #CN_WOUT
    bl _nw_room
    add x27, x0, #8                 ; the stream, behind room for its two lengths
    str x21, [x25, #Z_NEXT_IN]
    str w22, [x25, #Z_AVAIL_IN]
    str x27, [x25, #Z_NEXT_OUT]
    str w26, [x25, #Z_AVAIL_OUT]
    mov x0, x25
    mov w1, #4                      ; Z_FINISH
    bl _deflate
    str x23, [x19, #CN_WOUT + WB_LEN]
    cmp w0, #1
    b.ne 8f
    ldr x26, [x25, #Z_TOTAL_OUT]
    mov w9, #1
    lsr x10, x22, #7
4:  cbz x10, 5f
    add w9, w9, #1
    lsr x10, x10, #7
    b 4b
5:  add x1, x26, x9
    mov x9, #MAX_FRAME
    cmp x1, x9
    b.hi 8f
    add x0, x19, #CN_WOUT
    bl _nw_varint
    add x0, x19, #CN_WOUT
    mov w1, w22
    bl _nw_varint
    add x0, x19, #CN_WOUT
    mov x1, x26
    bl _nw_room
    mov x1, x27
    mov x2, x26
    bl _memmove
6:  ldr w9, [x19, #CN_OCRYPT]
    cbz w9, 9f
    ldp x9, x10, [x19, #CN_WOUT]
    add x0, x19, #CN_CFOUT
    add x1, x9, x23
    sub x2, x10, x23
    bl _nc_cfb8_enc
    b 9f
8:  str x23, [x19, #CN_WOUT + WB_LEN]
    mov w9, #2
    str w9, [x19, #CN_EOF]          ; a hole in the stream would be worse than an end
9:  LEAVE

; send_blob(x0 WB of {u32 length, packet}...)
send_blob:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    ldp x21, x22, [x0]
    add x22, x21, x22
1:  cmp x21, x22
    b.hs 2f
    ldr w1, [x21], #4
    mov x0, x21
    add x21, x21, x1
    bl send_body
    b 1b
2:  ldp x21, x22, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; take_queue(): frames what the main thread sent
take_queue:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LOCK
    ldr x9, [x19, #CN_Q + WB_LEN]
    cbz x9, 1f
    ldp x10, x11, [x20, #SV_TAKE + WB_CAP]
    ldr x12, [x20, #SV_TAKE]
    ldr x13, [x19, #CN_Q]
    ldp x14, x15, [x19, #CN_Q + WB_CAP]
    stp x13, x9, [x20, #SV_TAKE]
    stp x14, x15, [x20, #SV_TAKE + WB_CAP]
    stp x12, xzr, [x19, #CN_Q]
    stp x10, x11, [x19, #CN_Q + WB_CAP]
1:  UNLOCK
    ldr x9, [x20, #SV_TAKE + WB_LEN]
    cbz x9, 2f
    add x0, x20, #SV_TAKE
    bl send_blob
    str xzr, [x20, #SV_TAKE + WB_LEN]
    ldr x9, [x20, #SV_TAKE + WB_CAP]
    cmp x9, #1 << 20
    b.ls 2f
    add x0, x20, #SV_TAKE           ; one join must not keep megabytes for good
    bl _nw_free
    add x0, x20, #SV_TAKE
    bl _nw_init
2:  ldp x29, x30, [sp], #16
    ret

; kick(x0 translation key, x1 cstr that stands in the text, or 0): a disconnect in the game's own words
.p2align 2
kick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #528
    stp x0, x1, [sp]
    add x0, sp, #16
    mov x9, x1
    mov x1, #512
    CSTR x2, "{\"translate\":\"%s\"}"
    cbz x9, 1f
    CSTR x2, "{\"translate\":\"%s\",\"with\":[\"%s\"]}"
1:  bl _snprintf
    add x0, sp, #16
    bl kick_json
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
; bad(x0 text): this packet can not be. Before the configuration the connection just ends, as in conn.rs; later the
; client is told as Connection.exceptionCaught does.
bad:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x19, #CN_STATE]
    cmp w9, #S_CONF
    b.hs 1f
    mov w9, #2
    str w9, [x19, #CN_EOF]
    ldp x29, x30, [sp], #16
    ret
1:  sub sp, sp, #272
    str x0, [sp]
    add x0, sp, #16
    mov x1, #256
    CSTR x2, "Internal Exception: %s"
    bl _snprintf
    CSTR x0, "disconnect.genericReason"
    add x1, sp, #16
    bl kick
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
; kick_json(x0 text component as JSON): says it in the form of the state, then begins to close
kick_json:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x21, [sp, #16]
    mov x21, x0
    ldr w9, [x19, #CN_STATE]
    cmp w9, #S_CLOSING
    b.hs 9f
    cmp w9, #S_STATUS
    b.eq 8f
    cmp w9, #S_ACK
    b.hs 1f
    mov w0, #LG_C_DISCONNECT
    bl pkt
    add x0, x20, #SV_TMP
    mov x1, x21
    bl _nw_str
    b 7f
1:  cmp w9, #S_PLAY
    mov w0, #CF_C_DISCONNECT
    b.ne 2f
    bl take_queue                   ; what was said before comes before
    mov w0, #PL_C_DISCONNECT
2:  bl pkt
    mov x0, x21
    bl _strlen
    mov x2, x0
    add x0, x20, #SV_TMP
    mov x1, x21
    bl _nb_json_nbt
7:  bl put
8:  bl begin_close
9:  ldr x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; begin_close(): the rest is sent, the end announced, and what still comes is read until the other side ends too.
; Closing with something unread would reset the connection, and the client would never see the last packet.
begin_close:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    STATE S_CLOSING
    WITHIN T_CLOSE
    bl drop_check
    ldp x29, x30, [sp], #16
    ret

; drop_check(): lets go of the question to the session service, if there is one
drop_check:
    ldr x9, [x19, #CN_CHECK]
    cbz x9, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x21, [sp, #16]
    mov x21, x9
    str xzr, [x19, #CN_CHECK]
    LOCK
    ldr w9, [x21, #CK_DONE]
    mov w10, #1
    str w10, [x21, #CK_GONE]
    str w9, [sp, #24]
    UNLOCK
    ldr w9, [sp, #24]
    cbz w9, 1f                      ; else its thread frees it
    mov x0, x21
    bl ck_free
1:  ldr x21, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret
ck_free:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    add x0, x0, #CK_PROPS
    bl _nw_free
    ldr x0, [sp, #16]
    bl _free
    ldp x29, x30, [sp], #32
    ret

; finish(): the socket goes. A connection the main thread knows of keeps its place until _sn_release.
.p2align 2
finish:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x19, #CN_FD]
    bl _close
    bl drop_check
    ldr x0, [x19, #CN_IBUF]
    bl _free
    stp xzr, xzr, [x19, #CN_IBUF]
    stp xzr, xzr, [x19, #CN_ILEN]
    add x0, x19, #CN_WOUT
    bl _nw_free
    add x0, x19, #CN_WOUT
    bl _nw_init
    ldr x0, [x19, #CN_CDER]
    bl _free
    stp xzr, xzr, [x19, #CN_CDER]
    add x0, x19, #CN_CFIN           ; keys
    mov x1, #CN_SIZE - CN_CFIN
    mov w2, #0
    mov x3, #CN_SIZE - CN_CFIN
    bl _memset_s
    LOCK
    str wzr, [x19, #CN_WAIT]
    ldr w9, [x19, #CN_VIS]
    cbz w9, 1f
    mov w9, #SNV_LEFT
    str w9, [x19, #CN_VIS]
    STATE S_LEFT
    b 2f
1:  bl clear_slot
2:  UNLOCK
    ldp x29, x30, [sp], #16
    ret
; clear_slot(): x19 = CN without a socket. Under the lock.
clear_slot:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #CN_Q
    bl _nw_free
    add x0, x19, #CN_INQ
    bl _nw_free
    add x0, x19, #CN_PROPS
    bl _nw_free
    ldr x0, [x19, #CN_KICK]
    bl _free
    mov x0, x19
    mov x1, #CN_SIZE
    bl _bzero
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- receiving

; varint(x0 p, x1 end) -> w0 value, x1 behind it or 0 when it is cut off or too long
varint:
    mov w9, #0
    mov w10, #0
1:  cmp x0, x1
    b.hs 3f
    ldrb w11, [x0], #1
    and w12, w11, #0x7f
    lsl w12, w12, w10
    orr w9, w9, w12
    tbz w11, #7, 2f
    add w10, w10, #7
    cmp w10, #35
    b.lo 1b
3:  mov x1, #0
    ret
2:  mov x1, x0
    mov w0, w9
    ret

; receive(): takes what the socket has, at most CHUNK bytes, and decrypts it
.p2align 2
receive:
    ENTER
    ldp x21, x22, [x19, #CN_IBUF]   ; buffer, position
    ldp x23, x24, [x19, #CN_ILEN]
    cbz x22, 1f
    sub x23, x23, x22
    mov x0, x21
    add x1, x21, x22
    mov x2, x23
    bl _memmove
    stp xzr, x23, [x19, #CN_IPOS]
1:  add x9, x23, #CHUNK
    cmp x9, x24
    b.ls 2f
    add x24, x9, x23                ; twice what is there and some
    mov x0, x21
    mov x1, x24
    bl _realloc
    cbz x0, 8f
    mov x21, x0
    str x21, [x19, #CN_IBUF]
    str x24, [x19, #CN_ICAP]
2:  ldr w0, [x19, #CN_FD]
    add x1, x21, x23
    mov x2, #CHUNK
    mov w3, #0
    bl _recv
    cbz x0, 8f
    tbnz x0, #63, 6f
    mov x25, x0
    ldr x9, [x20, #SV_NOW]
    str x9, [x19, #CN_LAST]
    add x9, x23, x25
    str x9, [x19, #CN_ILEN]
    ldr w9, [x19, #CN_ICRYPT]
    cbz w9, 9f
    add x0, x19, #CN_CFIN
    add x1, x21, x23
    mov x2, x25
    bl _nc_cfb8_dec
    b 9f
6:  bl ___error
    ldr w9, [x0]
    cmp w9, #EAGAIN
    b.eq 9f
    cmp w9, #EINTR
    b.eq 9f
8:  mov w9, #1
    str w9, [x19, #CN_EOF]
9:  LEAVE

; holds() -> w0 1 while nothing is to be read: the login waits for something else, or the main thread is behind
holds:
    ldr w9, [x19, #CN_STATE]
    cmp w9, #S_CHECK
    b.eq 1f
    cmp w9, #S_ADMIT
    b.eq 1f
    cmp w9, #S_PLAY
    b.ne 2f
    ldr w9, [x19, #CN_NIN]          ; may be old by a packet or two, which does no harm
    cmp w9, #MAX_INPACKETS
    b.hs 1f
    ldr x9, [x19, #CN_INQ + WB_LEN]
    cmp x9, #MAX_INBYTES
    b.hs 1f
2:  mov w0, #0
    ret
1:  mov w0, #1
    ret

; process(): every whole packet that is there and wanted. After each the state may be another, and with it the
; framing and the cipher of what follows.
.p2align 2
process:
    ENTER
1:  ldr w21, [x19, #CN_STATE]
    cmp w21, #S_CLOSING
    b.lo 11f
    stp xzr, xzr, [x19, #CN_IPOS]   ; read and dropped
    b 99f
11: ldr w9, [x19, #CN_EOF]
    cmp w9, #2
    b.eq 99f
    bl holds
    cbnz w0, 99f
    ldp x9, x10, [x19, #CN_IBUF]
    ldr x11, [x19, #CN_ILEN]
    add x22, x9, x10
    add x23, x9, x11
    ; the length: at most three bytes
    mov w12, #0
    mov w13, #0
2:  cmp x22, x23
    b.hs 99f
    ldrb w14, [x22], #1
    and w15, w14, #0x7f
    lsl w15, w15, w13
    orr w12, w12, w15
    add w13, w13, #7
    tbz w14, #7, 3f
    cmp w13, #21
    b.lo 2b
    CSTR x0, "length wider than 21 bits"
    b 90f
3:  cbz w12, 80f
    cmp w21, #S_PLAY
    b.eq 4f
    cmp w12, #EARLY_FRAME
    b.hi 81f
4:  sub x9, x23, x22
    cmp x9, x12
    b.lo 99f
    add x23, x22, x12               ; x22..x23 this frame
    ldr x9, [x19, #CN_IBUF]
    sub x9, x23, x9
    str x9, [x19, #CN_IPOS]
    ldr w24, [x19, #CN_ITHR]
    tbnz w24, #31, 6f
    mov x0, x22
    mov x1, x23
    bl varint
    cbz x1, 82f
    mov x22, x1
    cbz w0, 6f
    ; compressed
    mov w25, w0
    cmp w25, w24
    b.lo 83f                        ; negative ones are huge here and end at the next test
    mov w9, #EARLY_FRAME
    mov w10, #MAX_FRAME
    cmp w21, #S_PLAY
    csel w9, w10, w9, eq
    cmp w25, w9
    b.hi 81f
    ldp x0, x9, [x20, #SV_ZBUF]
    cmp x9, x25
    b.hs 5f
    mov x1, x25
    str x25, [x20, #SV_ZCAP]
    bl _realloc
    cbz x0, 82f
    str x0, [x20, #SV_ZBUF]
5:  add x26, x20, #SV_ZIN
    mov x0, x26
    bl _inflateReset
    str x22, [x26, #Z_NEXT_IN]
    sub x9, x23, x22
    str w9, [x26, #Z_AVAIL_IN]
    ldr x22, [x20, #SV_ZBUF]
    str x22, [x26, #Z_NEXT_OUT]
    str w25, [x26, #Z_AVAIL_OUT]
    add x23, x22, x25
    mov x0, x26
    mov w1, #4                      ; Z_FINISH
    bl _inflate
    ldr w9, [x26, #Z_AVAIL_OUT]
    cmp w0, #1                      ; Z_STREAM_END
    ccmp w9, #0, #0, eq
    b.ne 82f
6:  mov x0, x22
    mov x1, x23
    bl varint
    cbz x1, 80f
    sub x2, x23, x1
    bl packet
    b 1b
80: CSTR x0, "Frame length cannot be zero"
    b 90f
81: CSTR x0, "packet too long"
    b 90f
82: CSTR x0, "Badly compressed packet"
    b 90f
83: CSTR x0, "Badly compressed packet - size below the threshold"
90: bl bad
    b 1b
99: LEAVE

; packet(w0 id, x1 data, x2 len): one packet, by state
; x21 = RB, w22 = id, x23 = data, x24 = len
.set PK_RB, 0
.set PK_LEN, 32                     ; what _nb_str says
.set PK_PTR, 40
.set PK_N, 48
.set PK_TEXT, 64                    ; 512
.set PK_SIZE, 576
.p2align 2
packet:
    ENTER PK_SIZE
    mov w22, w0
    mov x23, x1
    mov x24, x2
    mov x21, sp
    mov x0, x21
    bl _nb_init
    ldr w9, [x19, #CN_STATE]
    cmp w9, #S_HAND
    b.eq p_hand
    cmp w9, #S_STATUS
    b.eq p_status
    cmp w9, #S_HELLO
    b.eq p_hello
    cmp w9, #S_KEY
    b.eq p_key
    cmp w9, #S_APPLIED
    b.eq p_applied
    cmp w9, #S_ACK
    b.eq p_ack
    cmp w9, #S_PLAY
    b.eq p_play
    b p_conf
.macro RD what
    mov x0, x21
    bl _nb_\what
.endm
.macro ENDED                        ; the packet was read to its last byte, without an error
    RD done
    cbnz w0, p_malformed
.endm
p_malformed:
    ldr x0, [x21, #RB_ERR]
p_bad:
    bl bad
p_end:
    LEAVE
p_unexpected:
    CSTR x0, "unexpected packet"
    b p_bad

; ---- handshake
p_hand:
    cbnz w22, p_unexpected
    RD varint
    mov w25, w0
    mov w1, #1024
    add x2, sp, #PK_LEN
    RD str
    RD u16
    RD varint
    mov w26, w0
    ENDED
    WITHIN T_LOGIN
    cmp w26, #1
    b.eq 1f
    cmp w26, #2
    b.eq 2f
    cmp w26, #3
    b.ne p_unexpected
    KICK "multiplayer.disconnect.transfers_disabled"
    b p_end
1:  STATE S_STATUS
    b p_end
2:  cmp w25, #PROTOCOL
    b.ne 3f
    STATE S_HELLO
    b p_end
3:  CSTR x0, "multiplayer.disconnect.outdated_client"
    CSTR x9, "multiplayer.disconnect.incompatible"
    cmp w25, #PROTO_1_20_5
    csel x0, x0, x9, lt
    CSTR x1, "26.4.1"
    bl kick
    b p_end

; ---- server list
p_status:
    cmp w22, #ST_S_PING
    b.eq 2f
    cmp w22, #ST_S_REQUEST
    b.ne 8f
    ENDED
    ldr w9, [x19, #CN_ASKED]
    cbnz w9, 8f                     ; asking twice ends it
    mov w9, #1
    str w9, [x19, #CN_ASKED]
    bl status_json
    mov w0, #ST_C_RESPONSE
    bl pkt
    add x0, x20, #SV_TMP
    ldr x1, [x20, #SV_STAT]
    bl _nw_str
    bl put
    WITHIN T_LOGIN
    b p_end
2:  RD i64
    mov x25, x0
    ENDED
    mov w0, #ST_C_PONG
    bl pkt
    add x0, x20, #SV_TMP
    mov x1, x25
    bl _nw_i64
    bl put
8:  bl begin_close
    b p_end

; ---- login
p_hello:
    cbnz w22, p_unexpected
    mov w1, #16
    add x2, sp, #PK_LEN
    RD str
    mov x25, x0
    add x1, sp, #PK_TEXT
    RD uuid                         ; the client's own idea, not used
    ENDED
    ; valid_name (conn.rs): 1 to 16 printable ASCII characters without a space
    ldr x26, [sp, #PK_LEN]
    sub x9, x26, #1
    cmp x9, #16
    b.hs 3f
    mov x9, #0
    add x10, x19, #CN_NAME
1:  ldrb w11, [x25, x9]
    sub w12, w11, #33
    cmp w12, #126 - 33
    b.hi 3f
    strb w11, [x10, x9]
    add x9, x9, #1
    cmp x9, x26
    b.lo 1b
    strb wzr, [x10, x9]
    ldr w9, [x20, #SV_FLAGS]
    tbz w9, #0, 4f                  ; SNF_OFFLINE
    add x0, x19, #CN_UUID
    add x1, x19, #CN_NAME
    bl _nc_offline_uuid
    add x0, x19, #CN_PROPS
    mov w1, #0
    bl _nw_u8                       ; no properties
    STATE S_ADMIT
    WITHIN T_ADMIT
    b p_end
3:  CSTR x0, "disconnect.genericReason"
    CSTR x1, "Internal Exception: java.lang.IllegalStateException: Invalid characters in username"
    bl kick
    b p_end
4:  add x25, x19, #CN_NK            ; Key {salt, "server", our key, "ask the session service"}
    add x0, x25, #NK_SALT
    mov x1, #8
    bl _nc_random
    mov w0, #LG_C_KEY
    bl pkt
    add x0, x20, #SV_TMP
    ldr x1, [x25, #NK_SALT]
    bl _nw_i64
    add x0, x20, #SV_TMP
    CSTR x1, "server"
    bl _nw_str
    add x0, x20, #SV_TMP
    add x1, x20, #SV_DER
    mov x2, #44
    bl _nw_byte_array
    add x0, x20, #SV_TMP
    mov w1, #1
    bl _nw_u8
    bl put
    STATE S_KEY
    WITHIN T_LOGIN
    b p_end

p_key:
    cmp w22, #LG_S_KEY
    b.ne p_unexpected
    mov w1, #384
    add x2, sp, #PK_LEN
    RD byte_array
    mov x25, x0
    mov x1, #32
    RD bytes
    mov x26, x0
    ENDED
    ldr x28, [sp, #PK_LEN]
    mov x0, x28
    add x0, x0, #1
    bl _rt_alloc
    stp x0, x28, [x19, #CN_CDER]
    mov x1, x25
    mov x2, x28
    bl _memcpy
    ldr x0, [x19, #CN_CDER]
    mov x1, x28
    bl _nc_spki_key
    cbz x0, 7f
    add x27, x19, #CN_NK
    mov x2, x0
    add x0, x27, #NK_SHARED
    add x1, x20, #SV_PRIV
    bl _nc_x25519
    cbnz w0, 7f
    mov w9, #PROTOCOL
    mov w10, #1
    stp w9, w10, [x27, #NK_PROTO]
    CSTR x9, "server"
    mov x10, #6
    stp x9, x10, [x27, #NK_ANAME]
    add x9, x20, #SV_DER
    mov x10, #44
    stp x9, x10, [x27, #NK_AKEY]
    add x0, x19, #CN_NAME
    bl _strlen
    add x9, x19, #CN_NAME
    stp x9, x0, [x27, #NK_BNAME]
    ldp x9, x10, [x19, #CN_CDER]
    stp x9, x10, [x27, #NK_BKEY]
    mov x0, x27
    bl _nc_session
    cbnz w0, 7f
    add x0, x27, #NK_DIGEST         ; only who made the same keys knows it
    mov x1, x26
    mov x2, #32
    bl _timingsafe_bcmp
    cbnz w0, 7f
    bl ask
    b p_end
7:  CSTR x0, "Protocol error"
    b p_bad

p_applied:
    cmp w22, #LG_S_APPLIED
    b.ne p_unexpected
    ENDED
    add x25, x19, #CN_NK
    add x0, x19, #CN_CFIN
    add x1, x25, #NK_B2A
    add x2, x25, #NK_IVOUT
    bl _nc_cfb8_init
    add x0, x19, #CN_CFOUT
    add x1, x25, #NK_A2B
    add x2, x25, #NK_IVIN
    bl _nc_cfb8_init
    ldp x9, x10, [x19, #CN_IBUF]    ; what came along with this packet is encrypted already
    ldr x11, [x19, #CN_ILEN]
    add x0, x19, #CN_CFIN
    add x1, x9, x10
    sub x2, x11, x10
    bl _nc_cfb8_dec
    mov w9, #1
    stp w9, w9, [x19, #CN_ICRYPT]
    mov x0, x25
    mov x1, #NK_SIZE
    mov w2, #0
    mov x3, #NK_SIZE
    bl _memset_s
    STATE S_ADMIT
    WITHIN T_ADMIT
    b p_end

p_ack:
    cmp w22, #LG_S_ACK
    b.eq 1f
    cmp w22, #LG_S_QUERY
    b.eq p_cookie
    cmp w22, #LG_S_COOKIE
    b.ne p_unexpected
p_cookie:                           ; nobody asked
    KICK "multiplayer.disconnect.unexpected_query_response"
    b p_end
1:  ENDED
    ldr w9, [x20, #SV_THR]          ; this packet was the last one uncompressed
    str w9, [x19, #CN_ITHR]
    STATE S_CONF                    ; still on T_CONF
    add x0, x20, #SV_CFG1
    bl send_blob
    b p_end

; ---- configuration
p_conf:
    cmp w22, #CF_S_LAST
    b.hi p_unexpected
    cmp w22, #CF_S_INFO
    b.eq p_info
    cmp w22, #CF_S_COOKIE
    b.eq p_cookie
    cmp w22, #CF_S_PAYLOAD
    b.eq p_payload
    ldr w25, [x19, #CN_STATE]
    cmp w22, #CF_S_PACKS
    b.eq p_packs
    cmp w22, #CF_S_FINISH
    b.ne p_end
    cmp w25, #S_FINISH
    b.ne p_end
    ENDED
    STATE S_PLAY
    str xzr, [x19, #CN_DEAD]
    ldr x9, [x20, #SV_NOW]
    str x9, [x19, #CN_KASENT]
    LOCK
    mov w9, #SNV_JOIN
    str w9, [x19, #CN_VIS]
    UNLOCK
    b p_end

p_info:                             ; ClientInformation (packets/configuration.rs)
    add x25, x19, #CN_INFO
    mov w1, #16
    add x2, sp, #PK_TEXT
    mov x3, #52
    RD str_copy
    RD i8
    str w0, [sp, #PK_TEXT + CI_VIEW]
    RD varint
    str w0, [sp, #PK_TEXT + CI_CHAT]
    RD bool
    str w0, [sp, #PK_TEXT + CI_COLORS]
    RD u8
    str w0, [sp, #PK_TEXT + CI_SKIN]
    RD varint
    str w0, [sp, #PK_TEXT + CI_HAND]
    RD bool
    str w0, [sp, #PK_TEXT + CI_FILTER]
    RD bool
    str w0, [sp, #PK_TEXT + CI_LISTED]
    RD varint
    str w0, [sp, #PK_TEXT + CI_PARTICLES]
    ENDED
    mov x0, x25
    add x1, sp, #PK_TEXT
    mov x2, #CI_PARTICLES + 4
    bl _memcpy
    b p_end

p_payload:                          ; only the brand means something here
    add x1, sp, #PK_TEXT
    mov x2, #512
    RD ident
    ldr x9, [x21, #RB_ERR]
    cbnz x9, p_malformed
    mov w9, #32767
    cmp x24, x9
    b.hi p_long
    add x0, sp, #PK_TEXT
    CSTR x1, "minecraft:brand"
    bl _strcmp
    cbnz w0, p_end
    mov w1, #32767
    add x2, x19, #CN_BRAND
    mov x3, #48
    RD str_copy
    b p_end
p_long:
    CSTR x0, "Payload may not be larger than 32767 bytes"
    b p_bad

p_packs:                            ; SelectKnownPacks: exactly the one we named, or the client lacks our data
    cmp w25, #S_CONF
    b.eq 1f
    CSTR x0, "Unexpected request for task finish"
    b p_bad
1:  mov w1, #64
    RD count
    mov w26, w0
    mov w27, #1                     ; still the same
    mov w28, #0
    cmp w26, #1
    csel w27, w27, wzr, eq
2:  cmp w28, w26
    b.hs 4f
    mov w25, #0
3:  mov w1, #32767
    add x2, sp, #PK_TEXT
    mov x3, #64
    RD str_copy
    add x0, sp, #PK_TEXT
    ADR x9, core_pack
    ldr x1, [x9, w25, uxtw #3]
    bl _strcmp
    cmp w0, #0
    csel w27, w27, wzr, eq
    ldr x9, [x21, #RB_ERR]
    cbnz x9, p_malformed
    add w25, w25, #1
    cmp w25, #3
    b.lo 3b
    add w28, w28, #1
    b 2b
4:  ENDED
    cbnz w27, 5f
    CSTR x0, "{\"text\":\"This world can only be joined with the unmodified data of Minecraft 26.4.1.\"}"
    bl kick_json
    b p_end
5:  add x0, x20, #SV_CFG2
    bl send_blob
    STATE S_FINISH
    b p_end

; ---- play: everything goes to the main thread but the answers to our own keep-alives
p_play:
    cmp w22, #PL_S_ALIVE
    b.eq 1f
    cmp w22, #PL_S_COOKIE
    b.eq p_cookie
    LOCK
    add x0, x19, #CN_INQ
    add x1, x24, #8
    bl _nw_room
    stp w22, w24, [x0], #8
    mov x1, x23
    mov x2, x24
    bl _memcpy
    ldr w9, [x19, #CN_NIN]
    add w9, w9, #1
    str w9, [x19, #CN_NIN]
    UNLOCK
    b p_end
1:  RD i64
    mov x25, x0
    ENDED
    ldr w9, [x19, #CN_KAPEND]
    cbz w9, 2f
    ldr x9, [x19, #CN_KAID]
    cmp x9, x25
    b.ne 2f
    str wzr, [x19, #CN_KAPEND]
    ldr x9, [x20, #SV_NOW]          ; latency = (3 * latency + ms) / 4
    ldr x10, [x19, #CN_KASENT]
    sub x9, x9, x10
    MOV32 w10, 1000000
    udiv x9, x9, x10
    ldr w10, [x19, #CN_LATENCY]
    add w10, w10, w10, lsl #1
    add w9, w9, w10
    lsr w9, w9, #2
    str w9, [x19, #CN_LATENCY]
    b p_end
2:  KICK "disconnect.timeout"
    b p_end

; ---------------------------------------------------------------- the session service

; ask(): starts the question whether this name joined with these keys (hasJoinedServer)
.p2align 2
ask:
    ENTER 16
    mov x0, #CK_SIZE
    bl _rt_alloc
    mov x21, x0
    str x0, [x19, #CN_CHECK]
    add x0, x21, #CK_NAME
    add x1, x19, #CN_NAME
    mov x2, #20
    bl _strlcpy
    add x0, x21, #CK_DIGEST
    add x1, x19, #CN_NK + NK_JOIN
    mov x2, #48
    bl _strlcpy
    STATE S_CHECK
    WITHIN T_CHECK
    mov x0, sp
    mov x1, #0
    ADR x2, check_thread
    mov x3, x21
    bl _pthread_create
    cbnz w0, 1f
    ldr x0, [sp]
    bl _pthread_detach
    LEAVE
1:  mov w9, #3
    str w9, [x21, #CK_RESULT]
    mov w9, #1
    str w9, [x21, #CK_DONE]
    LEAVE

; urlenc(x0 out, x1 cstr) -> x0 its end. HttpDiscoveryService.buildQuery. Our names and digests are plain ASCII.
urlenc:
    ADR x12, hexdigits
1:  ldrb w9, [x1], #1
    cbz w9, 9f
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 2f
    orr w10, w9, #0x20
    sub w10, w10, #'a'
    cmp w10, #26
    b.lo 2f
    cmp w9, #'.'
    b.eq 2f
    cmp w9, #'-'
    b.eq 2f
    cmp w9, #'*'
    b.eq 2f
    cmp w9, #'_'
    b.eq 2f
    mov w10, #'%'
    strb w10, [x0], #1
    lsr w10, w9, #4
    ldrb w10, [x12, x10]
    strb w10, [x0], #1
    and w10, w9, #15
    ldrb w9, [x12, x10]
2:  strb w9, [x0], #1
    b 1b
9:  strb wzr, [x0]
    ret
.section __TEXT,__const
hexdigits: .ascii "0123456789ABCDEF"
.text

; parse_id(x0 cstr, x1 u8 out[16]) -> w0 1 for 32 hex digits, with or without dashes
parse_id:
    mov w9, #0                      ; digits
    mov w12, #0
1:  ldrb w10, [x0], #1
    cbz w10, 5f
    cmp w10, #'-'
    b.eq 1b
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 2f
    orr w10, w10, #0x20
    sub w11, w10, #'a'
    cmp w11, #6
    b.hs 6f
    add w11, w11, #10
2:  cmp w9, #32
    b.hs 6f
    orr w12, w11, w12, lsl #4
    add w9, w9, #1
    tbnz w9, #0, 1b
    strb w12, [x1], #1
    b 1b
5:  cmp w9, #32
    cset w0, eq
    ret
6:  mov w0, #0
    ret

; get(x0 url, x1 HR) -> w0 as _http_send. The one place where this module asks somebody.
get:
.ifdef TEST_ENDPOINTS
    .set ASKS, 1
.else
.ifdef HARNESS
    .set ASKS, 0
.else
    .set ASKS, 1
.endif
.endif
.if ASKS
    mov x6, x1
    mov x1, x0
    CSTR x0, "GET"
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov x5, #0
    b _http_send
.else
    mov w0, #-1                     ; the harness has no session service, and never the real one
    ret
.endif

; check_thread(CK*): auth.rs has_joined and parse_joined
.set CT_HR, 0
.set CT_JV, 32
.set CT_N, 64
.set CT_LEFT, 72
.set CT_WB, 80
.set CT_PATH, 112
.set CT_ID, 176                     ; 72
.set CT_URL, 256                    ; 1280
.set CT_SIZE, CT_URL + 1280
.p2align 2
check_thread:
    ENTER CT_SIZE
    mov x19, x0
    mov w28, #3
    CSTR x0, "serve-check"
    bl _pthread_setname_np
    str xzr, [sp, #CT_HR + HR_BODY]
.ifdef TEST_ENDPOINTS
    ADR x9, _sn_test_http
    ldr x9, [x9]
    cbz x9, 8f                      ; no port, no request
    str x9, [sp, #-16]!
    add x0, sp, #16 + CT_URL
    mov x1, #128
    CSTR x2, "http://127.0.0.1:%ld/minecraft/client"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #CT_URL
.else
    CSTR x0, "https://discovery.minecraftservices.com/minecraft/client"
.endif
    add x1, sp, #CT_HR
    bl get
    cbnz w0, 8f
    ldr w9, [sp, #CT_HR + HR_STATUS]
    sub w9, w9, #200
    cmp w9, #100
    b.hs 8f
    ldp x0, x1, [sp, #CT_HR + HR_BODY]
    CSTR x2, "discovery|session|endpoints|verify|uri"
    add x3, sp, #CT_JV
    bl _json_find
    cmp w0, #1
    b.ne 8f
    add x0, sp, #CT_JV
    add x1, sp, #CT_URL
    mov x2, #1000
    bl _json_str
    cmp x0, #0
    b.le 8f
    add x21, sp, #CT_URL
    add x21, x21, x0
    ldr x0, [sp, #CT_HR + HR_BODY]
    bl _free
    str xzr, [sp, #CT_HR + HR_BODY]
    add x0, sp, #CT_URL
    mov w1, #'?'
    bl _strchr
    mov w9, #'&'
    mov w10, #'?'
    cmp x0, #0
    csel w9, w10, w9, eq
    strb w9, [x21], #1
    mov x0, x21
    CSTR x1, "username="
    bl _stpcpy
    add x1, x19, #CK_NAME
    bl urlenc
    CSTR x1, "&serverId="
    bl _stpcpy
    add x1, x19, #CK_DIGEST
    bl urlenc
    add x0, sp, #CT_URL
    add x1, sp, #CT_HR
    bl get
    cbnz w0, 8f
    ldr w22, [sp, #CT_HR + HR_STATUS]
    sub w9, w22, #200
    cmp w9, #100
    b.lo 3f
    ; JoinError::from_response: known refusals and everything below 500 mean no
    mov w28, #2
    cmp w22, #500
    b.lo 8f
    mov w28, #3
    ldp x0, x1, [sp, #CT_HR + HR_BODY]
    CSTR x2, "error"
    add x3, sp, #CT_JV
    bl _json_find
    cmp w0, #1
    b.ne 8f
    add x0, sp, #CT_JV
    add x1, sp, #CT_URL
    mov x2, #128
    bl _json_str
.macro REFUSED text
    add x0, sp, #CT_URL
    CSTR x1, "\text"
    bl _strcmp
    cbz w0, 2f
.endm
    REFUSED "ForbiddenOperationException"
    REFUSED "multiplayer.access.banned"
    REFUSED "FORCED_USERNAME_CHANGE"
    REFUSED "InsufficientPrivilegesException"
    b 8f
2:  mov w28, #2
    b 8f
3:  mov w28, #2                     ; an answer without an id is a no
    ldp x0, x1, [sp, #CT_HR + HR_BODY]
    cbz x1, 8f
    CSTR x2, "id"
    add x3, sp, #CT_JV
    bl _json_find
    cmp w0, #1
    b.ne 8f
    add x0, sp, #CT_JV
    add x1, sp, #CT_ID
    mov x2, #72
    bl _json_str
    cmp x0, #0
    b.le 8f
    add x0, sp, #CT_ID
    add x1, x19, #CK_UUID
    bl parse_id
    cbz w0, 8f
    mov w28, #1
    ; properties: {name, value, signature or not}. One that does not fit GameProfile's limits is left out.
    add x0, sp, #CT_WB
    bl _nw_init
    mov w23, #0                     ; the number in the answer
    mov w24, #0                     ; taken
    MOV32 x0, 100000
    bl _rt_alloc
    mov x25, x0
.macro PROP part, cap
    str x23, [sp, #-16]!
    add x0, sp, #16 + CT_PATH
    mov x1, #64
    CSTR x2, "properties|%d\part"
    bl _snprintf
    add sp, sp, #16
    ldp x0, x1, [sp, #CT_HR + HR_BODY]
    add x2, sp, #CT_PATH
    add x3, sp, #CT_JV
    bl _json_find
.endm
.macro PSTR max
    add x0, sp, #CT_JV
    mov x1, x25
    MOV32 x2, 99999
    bl _json_str
    MOV32 x9, \max
    cmp x0, x9                      ; -1 is above it too
    b.hi 5f
.endm
4:  PROP ""
    cmp w0, #1
    b.ne 7f
    ldr x26, [sp, #CT_WB + WB_LEN]
    PROP "|name"
    cmp w0, #1
    b.ne 6f
    PSTR 64
    add x0, sp, #CT_WB
    mov x1, x25
    bl _nw_str
    PROP "|value"
    cmp w0, #1
    b.ne 5f
    PSTR 32767
    add x0, sp, #CT_WB
    mov x1, x25
    bl _nw_str
    PROP "|signature"
    cmp w0, #1
    b.ne 41f
    add x0, sp, #CT_JV
    mov x1, x25
    MOV32 x2, 99999
    bl _json_str
    tbnz x0, #63, 41f               ; null: none
    cmp x0, #1024
    b.hi 5f
    add x0, sp, #CT_WB
    mov w1, #1
    bl _nw_u8
    add x0, sp, #CT_WB
    mov x1, x25
    bl _nw_str
    b 42f
41: add x0, sp, #CT_WB
    mov w1, #0
    bl _nw_u8
42: add w24, w24, #1
    cmp w24, #MAX_PROPS
    b.hs 7f
    b 6f
5:  str x26, [sp, #CT_WB + WB_LEN]
6:  add w23, w23, #1
    cmp w23, #64
    b.lo 4b
7:  mov x0, x25
    bl _free
    add x0, x19, #CK_PROPS
    mov w1, w24
    bl _nw_varint
    add x0, x19, #CK_PROPS
    ldp x1, x2, [sp, #CT_WB]
    cbz x2, 71f
    bl _nw_bytes
71: add x0, sp, #CT_WB
    bl _nw_free
8:  ldr x0, [sp, #CT_HR + HR_BODY]
    bl _free
    str w28, [x19, #CK_RESULT]
    LOCK
    ldr w21, [x19, #CK_GONE]
    cbnz w21, 9f
    mov w9, #1
    str w9, [x19, #CK_DONE]
    bl wake                         ; the pipe is there: closing it needs CK_GONE first
9:  UNLOCK
    cbz w21, 10f
    mov x0, x19
    bl ck_free
10: mov x0, #0
    LEAVE

; wake(): the network thread looks at everything again now
wake:
    stp x29, x30, [sp, #-16]!
    ADR x9, sv
    ldr w0, [x9, #SV_PIPE + 4]
    ADR x1, hexdigits
    mov x2, #1
    bl _write
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the server list's answer

; cat(x0 cstr), quoted(x0 cstr): appended to SV_STAT, as it is or as a JSON string
cat:
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    bl _strlen
    mov x2, x0
    add x0, x20, #SV_STAT
    ldr x1, [sp, #16]
    bl _nw_bytes
    ldp x29, x30, [sp], #32
    ret
quoted:
    stp x29, x30, [sp, #-48]!
    stp x0, x21, [sp, #16]
    bl _strlen
    mov x9, #6
    mul x0, x0, x9
    add x1, x0, #3
    str x1, [sp, #32]
    ldr x21, [x20, #SV_STAT + WB_LEN]
    add x0, x20, #SV_STAT
    bl _nw_room
    ldr x1, [sp, #32]
    ldr x2, [sp, #16]
    bl _json_quote
    cmp x0, #0
    csel x0, x0, xzr, ge
    add x21, x21, x0
    str x21, [x20, #SV_STAT + WB_LEN]
    ldr x21, [sp, #24]
    ldp x29, x30, [sp], #48
    ret

; status_json(): SV_STAT is the answer as a C string. MinecraftServer.buildServerStatus with ServerStatus.CODEC
; (mod.rs build_status_parts, render_status), at most every 5 s.
.set SJ_TEXT, 0                     ; 256
.set SJ_LIST, 256                   ; u8 slots, 255 = the host
.p2align 2
status_json:
    ENTER 400
    ldr x9, [x20, #SV_BUILT]
    ldr x10, [x20, #SV_NOW]
    cbz x9, 1f
    sub x9, x10, x9
    ADR x11, T_STATUS
    ldr x11, [x11]
    cmp x9, x11
    b.lo 99f
1:  str x10, [x20, #SV_BUILT]
    str xzr, [x20, #SV_STAT + WB_LEN]
    ; who plays
    mov w21, #0
    add x22, sp, #SJ_LIST
    ldr w9, [x20, #SV_HOST]
    cbz w9, 2f
    mov w9, #255
    strb w9, [x22]
    mov w21, #1
2:  LOCK
    ADR x9, conns
    mov w10, #0
3:  ldr w11, [x9, #CN_VIS]
    cmp w11, #SNV_PLAY
    b.ne 4f
    strb w10, [x22, w21, uxtw]
    add w21, w21, #1
4:  add x9, x9, #CN_SIZE
    add w10, w10, #1
    cmp w10, #NCONN
    b.lo 3b
    UNLOCK
    CSTR x0, "{\"description\":"
    bl cat
    LOCK
    add x0, x20, #SV_MOTD
    bl quoted
    UNLOCK
    ldr w9, [x20, #SV_MAX]
    stp x9, x21, [sp, #-16]!
    add x0, sp, #16
    mov x1, #256
    CSTR x2, ",\"players\":{\"max\":%d,\"online\":%d"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    bl cat
    cbz w21, 8f
    ; twelve neighbours at a random place, shuffled
    mov w23, #12
    cmp w21, w23
    csel w23, w21, w23, lo
    sub w0, w21, w23
    add w0, w0, #1
    bl _arc4random_uniform
    add x22, x22, w0, uxtw
    sub w24, w23, #1
5:  cbz w24, 6f
    add w0, w24, #1
    bl _arc4random_uniform
    ldrb w9, [x22, w24, uxtw]
    ldrb w10, [x22, w0, uxtw]
    strb w10, [x22, w24, uxtw]
    strb w9, [x22, w0, uxtw]
    sub w24, w24, #1
    b 5b
6:  CSTR x0, ",\"sample\":["
    bl cat
    mov w24, #0
7:  cbz w24, 71f
    CSTR x0, ","
    bl cat
71: ldrb w9, [x22, w24, uxtw]
    add x26, x20, #SV_HUUID
    add x27, x20, #SV_HNAME
    cmp w9, #255
    b.eq 72f
    ADR x10, conns
    mov w11, #CN_SIZE
    umaddl x10, w9, w11, x10
    add x26, x10, #CN_UUID
    add x27, x10, #CN_NAME
    ldr w11, [x10, #CN_INFO + CI_LISTED]
    cbnz w11, 72f
    ADR x26, nobody
    CSTR x27, "Anonymous Player"
72: ldp x9, x10, [x26]
    rev x9, x9
    rev x10, x10
    lsr x11, x9, #32
    ubfx x12, x9, #16, #16
    and x13, x9, #0xffff
    lsr x14, x10, #48
    and x15, x10, #0xffffffffffff
    sub sp, sp, #48
    stp x11, x12, [sp]
    stp x13, x14, [sp, #16]
    str x15, [sp, #32]
    add x0, sp, #48
    mov x1, #256
    CSTR x2, "{\"id\":\"%08lx-%04lx-%04lx-%04lx-%012lx\",\"name\":"
    bl _snprintf
    add sp, sp, #48
    mov x0, sp
    bl cat
    mov x0, x27
    bl quoted
    CSTR x0, "}"
    bl cat
    add w24, w24, #1
    cmp w24, w23
    b.lo 7b
    CSTR x0, "]"
    bl cat
8:  CSTR x0, "},\"version\":{\"name\":\"26.4.1\",\"protocol\":779}}"
    bl cat
    add x0, x20, #SV_STAT
    mov w1, #0
    bl _nw_u8
99: LEAVE
.section __TEXT,__const
.p2align 3
nobody: .quad 0, 0
.text

; ---------------------------------------------------------------- a place for a player

; admit(): PlayerList.canPlayerLogin and what follows (mod.rs try_admit_counted). Asked again every round while a player
; of the same id still has to leave.
.p2align 2
admit:
    ENTER
    ldr w9, [x20, #SV_HOST]
    mov w21, w9                     ; places taken
    cbz w9, 1f
    add x0, x20, #SV_HNAME
    add x1, x19, #CN_NAME
    bl _strcasecmp
    cbz w0, 81f
    ldp x9, x10, [x20, #SV_HUUID]
    ldp x11, x12, [x19, #CN_UUID]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.eq 81f
1:  LOCK
    mov x22, #0                     ; the same player's connection
    ADR x23, conns
    mov w24, #NCONN
2:  ldr w9, [x23, #CN_PLACE]
    cbz w9, 3f
    add w21, w21, #1
    ldp x9, x10, [x23, #CN_UUID]
    ldp x11, x12, [x19, #CN_UUID]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    csel x22, x23, x22, eq
3:  add x23, x23, #CN_SIZE
    subs w24, w24, #1
    b.ne 2b
    ldr w9, [x20, #SV_MAX]
    cmp w21, w9
    b.hs 82f
    cbnz x22, 4f
    mov w9, #1
    str w9, [x19, #CN_PLACE]
    str wzr, [x19, #CN_WAIT]
    UNLOCK
    ; login_and_configure
    ldr w9, [x20, #SV_THR]
    tbnz w9, #31, 31f
    mov w0, #LG_C_COMPRESSION
    bl pkt
    add x0, x20, #SV_TMP
    ldr w1, [x20, #SV_THR]
    bl _nw_varint
    bl put
31: mov w0, #LG_C_FINISHED
    bl pkt
    add x0, x20, #SV_TMP
    add x1, x19, #CN_UUID
    mov x2, #16
    bl _nw_bytes
    add x0, x20, #SV_TMP
    add x1, x19, #CN_NAME
    bl _nw_str
    add x0, x20, #SV_TMP
    ldp x1, x2, [x19, #CN_PROPS]
    bl _nw_bytes
    add x0, x20, #SV_TMP            ; the session's id is the player's
    add x1, x19, #CN_UUID
    mov x2, #16
    bl _nw_bytes
    ldr w9, [x20, #SV_THR]
    mov w1, #OPTION_COMPRESSION
    cmp w9, #0
    csel w1, w1, wzr, ge
    add x0, x20, #SV_TMP
    bl _nw_u8
    bl put
    ldr w9, [x20, #SV_THR]          ; the client reads all that follows compressed and as configuration
    str w9, [x19, #CN_OTHR]
    STATE S_ACK
    WITHIN T_CONF
    b 99f
    ; the same player is here already
4:  ldr w25, [x22, #CN_VIS]
    UNLOCK
    cbz w25, 83f                    ; still on the way in: this one has to go
    ldr w9, [x22, #CN_STATE]
    cmp w9, #S_PLAY
    b.ne 99f                        ; on the way out: wait
    mov x26, x19
    mov x19, x22
    KICK "multiplayer.disconnect.duplicate_login"
    mov x19, x26
    b 99f
81: KICK "multiplayer.disconnect.name_taken"
    b 99f
82: UNLOCK
    KICK "multiplayer.disconnect.server_full"
    b 99f
83: KICK "multiplayer.disconnect.duplicate_login"
99: LEAVE

; ---------------------------------------------------------------- time

; LATE from, t, label: goes there when more than t has passed since the ns at from
.macro LATE from, t, label
    ldr x9, [x20, #SV_NOW]
    ldr x10, [x19, #\from]
    sub x9, x9, x10
    ADR x10, \t
    ldr x10, [x10]
    cmp x9, x10
    b.gt \label
.endm
; timers(): what is due on this connection
.p2align 2
timers:
    ENTER
    ldr w21, [x19, #CN_STATE]
    cmp w21, #S_CHECK
    b.ne 2f
    LOCK
    ldr x22, [x19, #CN_CHECK]
    ldr w23, [x22, #CK_DONE]
    UNLOCK
    cbz w23, 2f
    ldr w23, [x22, #CK_RESULT]
    cmp w23, #1
    b.eq 1f
    CSTR x0, "multiplayer.disconnect.unverified_username"
    CSTR x9, "multiplayer.disconnect.authservers_down"
    cmp w23, #2
    csel x0, x0, x9, eq
    mov x1, #0
    bl kick                         ; not encrypted yet; frees the answer
    b 99f
1:  ldp x9, x10, [x22, #CK_UUID]
    stp x9, x10, [x19, #CN_UUID]
    ldp x9, x10, [x22, #CK_PROPS]
    ldp x11, x12, [x22, #CK_PROPS + 16]
    stp x9, x10, [x19, #CN_PROPS]
    stp x11, x12, [x19, #CN_PROPS + 16]
    add x0, x22, #CK_PROPS
    bl _nw_init
    bl drop_check
    str wzr, [x19, #CN_WAIT]        ; verified: no longer one of its address's strangers
    mov w0, #LG_C_OPTIONS
    bl pkt
    add x0, x20, #SV_TMP
    mov w1, #OPTION_ENCRYPTION
    bl _nw_u8
    bl put
    STATE S_APPLIED
    WITHIN T_LOGIN
    b 99f
2:  cmp w21, #S_ADMIT
    b.ne 3f
    bl admit
    ldr w21, [x19, #CN_STATE]
3:  ldr x9, [x19, #CN_DEAD]
    cbz x9, 4f
    ldr x10, [x20, #SV_NOW]
    cmp x10, x9
    b.ls 4f
    ; too slow
    cmp w21, #S_CHECK
    b.eq 31f
    cmp w21, #S_ADMIT
    b.eq 32f
    sub w9, w21, #S_ACK
    cmp w9, #S_FINISH - S_ACK
    b.ls 85f
    b 90f
31: KICK "multiplayer.disconnect.authservers_down"
    b 99f
32: KICK "multiplayer.disconnect.slow_login"
    b 99f
4:  ldr x9, [x19, #CN_WOUT + WB_LEN]
    cbz x9, 5f
    LATE CN_WLAST, T_WRITE, 90f
5:  sub w9, w21, #S_ACK
    cmp w9, #S_PLAY - S_ACK
    b.hi 99f
    bl holds
    cbnz w0, 6f                     ; we do not listen: silence and missing answers are ours
    LATE CN_LAST, T_SILENCE, 85f
    cmp w21, #S_PLAY
    b.ne 99f
    LATE CN_KASENT, T_ALIVE, 51f
    b 6f
51: ldr w9, [x19, #CN_KAPEND]
    cbnz w9, 85f
    ldr x9, [x20, #SV_NOW]
    str x9, [x19, #CN_KASENT]
    MOV32 w10, 1000000
    udiv x22, x9, x10
    str x22, [x19, #CN_KAID]
    mov w9, #1
    str w9, [x19, #CN_KAPEND]
    mov w0, #PL_C_ALIVE
    bl pkt
    add x0, x20, #SV_TMP
    mov x1, x22
    bl _nw_i64
    bl put
6:  ; what the main thread wants
    cmp w21, #S_PLAY
    b.ne 99f
    LOCK
    ldr x22, [x19, #CN_KICK]
    ldr w23, [x19, #CN_QFULL]
    str xzr, [x19, #CN_KICK]
    UNLOCK
    cbz x22, 7f
    mov x0, x22
    bl kick_json
    mov x0, x22
    bl _free
    b 99f
7:  cbz w23, 99f
85: KICK "disconnect.timeout"
    b 99f
90: mov w9, #2
    str w9, [x19, #CN_EOF]
99: LEAVE

; pump(): gives the socket what it takes
.p2align 2
pump:
    ENTER
    ldr w9, [x19, #CN_STATE]
    cmp w9, #S_PLAY
    b.ne 1f
    ldr x9, [x19, #CN_WOUT + WB_LEN]
    ldr x10, [x19, #CN_WPOS]
    sub x9, x9, x10
    cmp x9, #MAX_WIRE
    b.hs 1f
    bl take_queue
1:  ldp x21, x22, [x19, #CN_WOUT]
    ldr x23, [x19, #CN_WPOS]
    subs x2, x22, x23
    b.eq 4f
    ldr w0, [x19, #CN_FD]
    add x1, x21, x23
    mov w3, #0
    bl _send
    tbnz x0, #63, 3f
    add x23, x23, x0
    str x23, [x19, #CN_WPOS]
    ldr x9, [x20, #SV_NOW]
    str x9, [x19, #CN_WLAST]
    cmp x23, x22
    b.lo 1b
    str xzr, [x19, #CN_WPOS]
    str xzr, [x19, #CN_WOUT + WB_LEN]
    ldr x9, [x19, #CN_WOUT + WB_CAP]
    cmp x9, #1 << 20
    b.ls 1b
    add x0, x19, #CN_WOUT
    bl _nw_free
    add x0, x19, #CN_WOUT
    bl _nw_init
    b 4f
3:  bl ___error
    ldr w9, [x0]
    cmp w9, #EINTR
    b.eq 1b
    cmp w9, #EAGAIN
    b.eq 31f
    mov w9, #2
    str w9, [x19, #CN_EOF]
    b 9f
31: cmp x23, #1 << 20               ; what is sent makes room
    b.lo 9f
    mov x0, x21
    add x1, x21, x23
    sub x2, x22, x23
    str x2, [x19, #CN_WOUT + WB_LEN]
    str xzr, [x19, #CN_WPOS]
    bl _memmove
    b 9f
4:  ldr w9, [x19, #CN_STATE]
    cmp w9, #S_CLOSING
    b.ne 9f
    ldr w9, [x19, #CN_SHUT]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x19, #CN_SHUT]
    ldr w0, [x19, #CN_FD]
    mov w1, #1                      ; SHUT_WR
    bl _shutdown
9:  LEAVE

; ---------------------------------------------------------------- connections

; _sn_address(const sockaddr*, u8 key[16]) -> w0 1 for an address from outside, 0 for this machine or the local network
; mod.rs shared_address and address_key: an IPv6 /64 counts as one address, a mapped IPv4 one as IPv4
FN _sn_address
    ldrb w9, [x0, #1]
    cmp w9, #30                     ; AF_INET6
    b.eq 1f
    ldr w10, [x0, #4]
    b 3f
1:  ldp x9, x11, [x0, #8]           ; the address, as it lies in memory
    MOV64 x12, 0xffff0000
    and x13, x11, #0xffffffff
    cmp x13, x12
    ccmp x9, #0, #0, eq
    b.eq 2f
    stp x9, xzr, [x1]
    mov x12, #1 << 56               ; ::1
    cmp x11, x12
    ccmp x9, #0, #0, eq
    b.eq 8f
    and w12, w9, #0xfe              ; fc00::/7
    cmp w12, #0xfc
    b.eq 8f
    mov w13, #0xc0ff                ; fe80::/10
    and w12, w9, w13
    mov w13, #0x80fe
    cmp w12, w13
    b.eq 8f
    b 9f
2:  lsr x10, x11, #32
3:  MOV64 x12, 0xffff0000
    orr x12, x12, x10, lsl #32
    stp xzr, x12, [x1]
    rev w10, w10
    lsr w12, w10, #24
    cmp w12, #127
    b.eq 8f
    cmp w12, #10
    b.eq 8f
    lsr w12, w10, #16
    mov w13, #0xc0a8                ; 192.168
    cmp w12, w13
    b.eq 8f
    mov w13, #0xa9fe                ; 169.254
    cmp w12, w13
    b.eq 8f
    lsr w12, w10, #20
    mov w13, #0xac1                 ; 172.16/12
    cmp w12, w13
    b.eq 8f
9:  mov w0, #1
    ret
8:  mov w0, #0
    ret

; option(w0 fd, w1 level, w2 name, w3 value)
option:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w3, [sp, #16]
    add x3, sp, #16
    mov w4, #4
    bl _setsockopt
    ldp x29, x30, [sp], #32
    ret
; nonblock(w0 fd)
nonblock:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x9, #4                      ; O_NONBLOCK
    str x9, [sp, #-16]!
    mov w1, #4                      ; F_SETFL
    bl _fcntl
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret

; accepting(): takes who knocks, at most 16 a round. mod.rs Shared.count
.set AC_SA, 0                       ; sockaddr, 128
.set AC_LEN, 128
.set AC_KEY, 144
.p2align 2
accepting:
    ENTER 160
    mov w28, #16
1:  mov w9, #128
    str w9, [sp, #AC_LEN]
    ldr w0, [x20, #SV_LFD]
    add x1, sp, #AC_SA
    add x2, sp, #AC_LEN
    bl _accept
    tbnz w0, #31, 8f
    mov w21, w0
    add x0, sp, #AC_SA
    add x1, sp, #AC_KEY
    bl _sn_address
    mov w22, w0
.ifdef TEST_ENDPOINTS
    ADR x9, _sn_test_public
    ldr w9, [x9]
    orr w22, w22, w9
.endif
    mov w23, #0                     ; of this address
    mov w24, #0                     ; of those before play
    mov w25, #0                     ; all
    mov x26, #0                     ; the oldest without a place
    mov x27, #0                     ; a free slot
    LOCK
    ADR x9, conns
    mov w10, #NCONN
    ldp x11, x12, [sp, #AC_KEY]
2:  ldr w13, [x9, #CN_STATE]
    cbnz w13, 3f
    cmp x27, #0
    csel x27, x9, x27, eq
    b 5f
3:  cmp w13, #S_LEFT
    b.eq 5f
    ldr w14, [x9, #CN_EOF]
    cmp w14, #2                     ; closed for another one a moment ago
    b.eq 5f
    add w25, w25, #1
    ldp x14, x15, [x9, #CN_ADDR]
    cmp x14, x11
    ccmp x15, x12, #0, eq
    b.ne 4f
    add w23, w23, #1
    ldr w14, [x9, #CN_WAIT]
    add w24, w24, w14
4:  ldr w14, [x9, #CN_PLACE]
    cbnz w14, 5f
    ldr x14, [x9, #CN_SINCE]
    cbz x26, 41f
    ldr x15, [x26, #CN_SINCE]
    cmp x14, x15
    b.hs 5f
41: mov x26, x9
5:  add x9, x9, #CN_SIZE
    subs w10, w10, #1
    b.ne 2b
    UNLOCK
    cbz w22, 6f
    cmp w23, #PER_ADDRESS
    b.hs 7f
    cmp w24, #BEFORE_PLAY
    b.hs 7f
6:  cbz x27, 61f
    ldr w9, [x20, #SV_MAX]
    add w9, w9, #SPARE
    cmp w25, w9
    b.lo 65f
61: ; full: the oldest that still has no place goes, when it had its time
    cbz x26, 7f
    ldr x9, [x26, #CN_SINCE]
    ldr x10, [x20, #SV_NOW]
    sub x10, x10, x9
    ADR x11, T_ROOM
    ldr x11, [x11]
    cmp x10, x11
    b.ls 7f
    cbz x27, 62f
    mov w9, #2
    str w9, [x26, #CN_EOF]          ; ends in this round
    b 65f
62: mov x19, x26
    bl finish
    mov x27, x26
65: ; in
    mov x19, x27
    mov w0, w21
    bl nonblock
    mov w0, w21
    mov w1, #6                      ; IPPROTO_TCP, TCP_NODELAY
    mov w2, #1
    mov w3, #1
    bl option
    mov w0, w21
    mov w1, #0xffff                 ; SOL_SOCKET, SO_NOSIGPIPE
    mov w2, #0x1022
    mov w3, #1
    bl option
    str w21, [x19, #CN_FD]
    str w22, [x19, #CN_PUBLIC]
    ldp x9, x10, [sp, #AC_KEY]
    str x9, [x19, #CN_ADDR]
    str x10, [x19, #CN_ADDR + 8]
    ldr x9, [x20, #SV_NOW]
    str x9, [x19, #CN_SINCE]
    stp x9, x9, [x19, #CN_LAST]
    mov w9, #-1
    stp w9, w9, [x19, #CN_ITHR]
    mov w9, #1
    str w9, [x19, #CN_WAIT]
    WITHIN T_LOGIN
    LOCK
    STATE S_HAND
    UNLOCK
    b 75f
7:  mov w0, w21
    bl _close
75: subs w28, w28, #1
    b.ne 1b
    b 99f
8:  bl ___error
    ldr w9, [x0]
    cmp w9, #EAGAIN
    b.eq 99f
    cmp w9, #EINTR
    b.eq 75b
    cmp w9, #53                     ; ECONNABORTED: gone before we came
    b.eq 75b
    ldr x9, [x20, #SV_NOW]          ; no files left: again in 100 ms
    MOV32 x10, 100000000
    add x9, x9, x10
    str x9, [x20, #SV_PAUSE]
99: LEAVE

; now(): SV_NOW
now:
    stp x29, x30, [sp, #-16]!
    mov w0, #8                      ; CLOCK_UPTIME_RAW, as Java's nanoTime
    bl _clock_gettime_nsec_np
    str x0, [x20, #SV_NOW]
    ldp x29, x30, [sp], #16
    ret

; ending(): no one new, and the last words to everybody
ending:
    ENTER
    ldr w0, [x20, #SV_LFD]
    tbnz w0, #31, 1f
    bl _close
    mov w9, #-1
    str w9, [x20, #SV_LFD]
1:  ldr x9, [x20, #SV_NOW]
    MOV32 x10, 1000000000
    add x9, x9, x10
    str x9, [x20, #SV_ENDING]
    ADR x19, conns
    mov w21, #NCONN
2:  ldr w9, [x19, #CN_STATE]
    cbz w9, 4f
    cmp w9, #S_LEFT
    b.eq 4f
    cmp w9, #S_STATUS
    b.hi 3f
    mov w9, #2
    str w9, [x19, #CN_EOF]
    b 4f
3:  KICK "multiplayer.disconnect.server_shutdown"
4:  add x19, x19, #CN_SIZE
    subs w21, w21, #1
    b.ne 2b
    LEAVE

; the thread
.p2align 2
net_thread:
    ENTER 64
    ADR x20, sv
    CSTR x0, "serve"
    bl _pthread_setname_np
    bl now
1:  ; still allowed, still wanted
.ifndef HARNESS
    ldr x9, [x20, #SV_NOW]
    ldr x10, [x20, #SV_OWNED]
    sub x10, x9, x10
    MOV32 x11, 1000000000
    cmp x10, x11
    b.lo 2f
    str x9, [x20, #SV_OWNED]
    bl _auth_is_owner
    cmp w0, #1
    b.eq 2f
    CSTR x9, "The ownership of the game could not be confirmed any more"
    ADR x10, _sn_error
    str x9, [x10]
    mov w9, #1
    str w9, [x20, #SV_LOST]
    str w9, [x20, #SV_STOP]
2:
.endif
    ldr w9, [x20, #SV_STOP]
    ldr x10, [x20, #SV_ENDING]
    cbz w9, 3f
    cbnz x10, 3f
    bl ending
3:  ; what to wait for
    ADR x21, fds
    ldr w9, [x20, #SV_PIPE]
    mov w10, #1                     ; POLLIN
    stp w9, w10, [x21]
    ldr w9, [x20, #SV_LFD]
    ldr x11, [x20, #SV_NOW]
    ldr x12, [x20, #SV_PAUSE]
    cmp x11, x12
    csinv w9, w9, wzr, hs
    stp w9, w10, [x21, #8]
    add x21, x21, #16
    ADR x19, conns
    mov w22, #NCONN
    mov w23, #0                     ; open ones
4:  mov w24, #-1
    mov w25, #0
    ldr w9, [x19, #CN_STATE]
    cbz w9, 5f
    cmp w9, #S_LEFT
    b.eq 5f
    add w23, w23, #1
    ldr w24, [x19, #CN_FD]
    mov w25, #0x10                  ; POLLHUP: without anything asked poll says nothing at all
    bl holds
    ldr w9, [x19, #CN_EOF]
    orr w9, w9, w0
    cbnz w9, 41f
    mov w25, #1
41: ldr x9, [x19, #CN_WOUT + WB_LEN]
    cbz x9, 5f
    orr w25, w25, #4                ; POLLOUT
5:  stp w24, w25, [x21], #8
    add x19, x19, #CN_SIZE
    subs w22, w22, #1
    b.ne 4b
    ldr x9, [x20, #SV_ENDING]
    cbz x9, 6f
    cbz w23, 99f
    ldr x10, [x20, #SV_NOW]
    cmp x10, x9
    b.hi 90f
6:  ADR x0, fds
    mov w1, #NCONN + 2
    mov w2, #1000
    mov w9, #50
    ldr x10, [x20, #SV_PAUSE]
    orr x10, x10, x23
    cmp x10, #0
    csel w2, w2, w9, eq
    bl _poll
    bl now
    ADR x21, fds
    ldrh w9, [x21, #6]
    cbz w9, 7f
    ldr w0, [x20, #SV_PIPE]
    mov x1, sp
    mov x2, #64
    bl _read
7:  ldrh w9, [x21, #8 + 6]
    ldr w10, [x21, #8]
    tbnz w10, #31, 8f
    cbz w9, 8f
    bl accepting                    ; a new one has no answer of poll yet: its entry says -1
8:  add x21, x21, #16
    ADR x19, conns
    mov w22, #NCONN
9:  ldr w9, [x19, #CN_STATE]
    cbz w9, 19f
    cmp w9, #S_LEFT
    b.eq 19f
    ldr w10, [x21]
    ldrh w24, [x21, #6]
    ldr w11, [x19, #CN_FD]
    cmp w10, w11
    csel w24, w24, wzr, eq
    ldr w25, [x19, #CN_EOF]
    cbnz w25, 11f
    tbnz w24, #0, 10f
    tst w24, #0x38                  ; POLLERR, POLLHUP, POLLNVAL
    b.eq 11f
    mov w9, #2
    str w9, [x19, #CN_EOF]
    b 11f
10: bl receive
11: bl holds
    cbz w0, 12f
    ldr x9, [x20, #SV_NOW]          ; silence that is ours does not count against the guest
    str x9, [x19, #CN_LAST]
    str x9, [x19, #CN_KASENT]
12: ldr w9, [x19, #CN_EOF]
    cmp w9, #2
    b.eq 18f
    bl process
    bl timers
    bl pump
    ldr w9, [x19, #CN_EOF]
    cbz w9, 19f
    cmp w9, #2
    b.eq 18f
    ldr w9, [x19, #CN_STATE]        ; it ended: we too, but what it asked for still goes out
    cmp w9, #S_CLOSING
    b.ne 18f
    ldr x9, [x19, #CN_WOUT + WB_LEN]
    cbnz x9, 19f
18: bl finish
19: add x21, x21, #8
    add x19, x19, #CN_SIZE
    subs w22, w22, #1
    b.ne 9b
    b 1b
90: ADR x19, conns                  ; time is up
    mov w22, #NCONN
91: ldr w9, [x19, #CN_STATE]
    cbz w9, 92f
    cmp w9, #S_LEFT
    b.eq 92f
    bl finish
92: add x19, x19, #CN_SIZE
    subs w22, w22, #1
    b.ne 91b
99: mov x0, #0
    LEAVE

; ---------------------------------------------------------------- for the main thread

; add_packet(): SV_TMP goes to the end of the blob x19
add_packet:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    mov x1, #4
    bl _nw_room
    ldp x1, x2, [x20, #SV_TMP]
    str w2, [x0]
    mov x0, x19
    bl _nw_bytes
    ldp x29, x30, [sp], #16
    ret
; tstr(x0 cstr), tvar(w0): into SV_TMP
tstr:
    mov x1, x0
    add x0, x20, #SV_TMP
    b _nw_str
tvar:
    mov w1, w0
    add x0, x20, #SV_TMP
    b _nw_varint

; build_config() -> w0 0, or -1 when the pack lacks something: data.rs configuration packets, as conn.rs configure
; sends them: brand, features, our pack; then the registries by name, every tag, the end
.p2align 2
build_config:
    ENTER 32
    add x19, x20, #SV_CFG1
    mov w0, #CF_C_PAYLOAD
    bl pkt
    CSTR x0, "minecraft:brand"
    bl tstr
    CSTR x0, "vanilla"
    bl tstr
    bl add_packet
    mov w0, #CF_C_FEATURES
    bl pkt
    mov w0, #1
    bl tvar
    CSTR x0, "minecraft:vanilla"
    bl tstr
    bl add_packet
    mov w0, #CF_C_PACKS
    bl pkt
    mov w0, #1
    bl tvar
    ADR x21, core_pack
    ldr x0, [x21]
    bl tstr
    ldr x0, [x21, #8]
    bl tstr
    ldr x0, [x21, #16]
    bl tstr
    bl add_packet
    add x19, x20, #SV_CFG2
    ADR x21, synced
1:  ldr x22, [x21], #8
    cbz x22, 4f
    mov w23, #0
2:  mov x0, x22
    mov w1, w23
    bl _reg_name
    cbz x0, 3f
    add w23, w23, #1
    b 2b
3:  cbz w23, 98f
    mov w0, #CF_C_REGISTRY
    bl pkt
    mov x0, x22
    bl tstr
    mov w0, w23
    bl tvar
    mov w24, #0
31: mov x0, x22
    mov w1, w24
    bl _reg_name
    bl tstr
    add x0, x20, #SV_TMP
    mov w1, #0                      ; the client has the contents
    bl _nw_u8
    add w24, w24, #1
    cmp w24, w23
    b.lo 31b
    bl add_packet
    b 1b
4:  bl tags
    cbnz w0, 98f
    bl add_packet
    mov w0, #CF_C_FINISH
    bl pkt
    bl add_packet
    mov w0, #0
    LEAVE
98: mov w0, #-1
    LEAVE

; tags() -> w0: UpdateTags into SV_TMP, {registry, {tag, ids in the game's own order}}
; x21 TG, x22 their number, x23 ids, x24 SEC_RECDATA, x25 the list of orders or 0
.set TA_BYTES, 0
.set TA_REG, 8                      ; cstr of the group
.set TA_LEN, 16                     ; its length
.set TA_KEY, 24                     ; TG_REG
.p2align 2
tags:
    ENTER 32
    mov w0, #SEC_TAGS
    add x1, sp, #TA_BYTES
    bl _pack_sec
    mov x21, x0
    ldr x22, [sp, #TA_BYTES]
    lsr x22, x22, #4                ; TG_SIZE
    cbz x0, 98f
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    mov x23, x0
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    mov x24, x0
    cbz x0, 98f
    ldr w9, [x24, #8]
    add x25, x24, w9, uxtw #2
    cmp w9, #0
    csel x25, xzr, x25, eq
    mov w0, #CF_C_TAGS
    bl pkt
    ; how many groups
    mov w26, #0
    mov w27, #0
1:  cmp w27, w22
    b.hs 2f
    mov w0, w27
    bl group
    mov w27, w0
    bl sent
    add w26, w26, w0
    b 1b
2:  mov w0, w26
    bl tvar
    mov w27, #0
3:  cmp w27, w22
    b.hs 97f
    mov w0, w27
    bl group
    mov w26, w0                     ; where the next one begins
    bl sent
    cbnz w0, 31f
    mov w27, w26
    b 3b
31:
    ; its name, not terminated when it stands before a #
    add x0, x20, #SV_TMP
    ldp x1, x2, [sp, #TA_REG]
    bl _nw_byte_array
    sub w0, w26, w27
    bl tvar
4:  add x28, x21, w27, uxtw #4
    ldr w0, [x28, #TG_NAME]
    bl _pack_str
    ldr w9, [sp, #TA_KEY]
    cmp w9, #7
    b.ne 5f
    ldr x9, [sp, #TA_LEN]
    add x0, x0, x9
    add x0, x0, #1
5:  bl tstr
    ldr w0, [x28, #TG_COUNT]
    bl tvar
    ldp w9, w10, [x28, #TG_FIRST]
    add x9, x23, w9, uxtw #2        ; ascending
    cbz x25, 6f
    ldr w11, [x25]
    cmp w27, w11
    b.hs 6f
    add x11, x25, w27, uxtw #2
    ldr w11, [x11, #4]
    cbz w11, 6f
    add x9, x24, w11, uxtw #2
    ldr w11, [x9], #4
    cmp w11, w10
    b.ne 98f
6:  mov x28, x9
    add x9, x28, w10, uxtw #2
    str x9, [sp, #TA_BYTES]
7:  ldr x9, [sp, #TA_BYTES]
    cmp x28, x9
    b.hs 8f
    ldr w0, [x28], #4
    bl tvar
    b 7b
8:  add w27, w27, #1
    cmp w27, w26
    b.lo 4b
    b 3b
97: mov w0, #0
    LEAVE
98: mov w0, #-1
    LEAVE
; sent() -> w0 1 when a client has the registry in the caller's TA_*
sent:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x26, [sp, #16]
    str x27, [sp, #32]
    ldp x26, x27, [sp, #48 + TA_REG]
    ADR x19, local_regs
1:  ldr x0, [x19], #8
    cbz x0, 2f
    mov x1, x26
    mov x2, x27
    bl _strncmp
    cbnz w0, 1b
    ldr x0, [x19, #-8]
    bl _strlen
    cmp x0, x27
    b.ne 1b
    mov w0, #0
    b 3f
2:  mov w0, #1
3:  ldp x19, x26, [sp, #16]
    ldr x27, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; group(w0 first tag) -> w0 the first one of the next registry; its name into the caller's TA_*
group:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x26, [sp, #16]
    stp x27, x28, [sp, #32]
    mov w19, w0
    add x9, x21, w19, uxtw #4
    ldp w28, w0, [x9]
    str w28, [sp, #64 + TA_KEY]
    cmp w28, #7
    b.eq 1f
    ADR x9, tag_regs
    ldr x26, [x9, w28, uxtw #3]
    mov x0, x26
    bl _strlen
    b 2f
1:  bl _pack_str
    mov x26, x0
    mov w1, #'#'
    bl _strchr
    sub x0, x0, x26
2:  mov x27, x0
    stp x26, x27, [sp, #64 + TA_REG]
3:  add w19, w19, #1
    cmp w19, w22
    b.hs 9f
    add x9, x21, w19, uxtw #4
    ldp w10, w0, [x9]
    cmp w10, w28
    b.ne 9f
    cmp w28, #7
    b.ne 3b
    bl _pack_str
    ldrb w9, [x0, x27]
    cmp w9, #'#'
    b.ne 9f
    mov x1, x26
    mov x2, x27
    bl _strncmp
    cbz w0, 3b
9:  mov w0, w19
    ldp x19, x26, [sp, #16]
    ldp x27, x28, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

; listener(w0 family 30 or 2, w1 port) -> w0 a listening socket or -1. SV_PORT says where.
.set LI_SA, 0
.set LI_LEN, 32
.p2align 2
listener:
    ENTER 48
    mov w21, w0
    mov w22, w1
    mov w1, #1
    mov w2, #0
    bl _socket
    mov w23, w0
    tbnz w0, #31, 9f
    mov w1, #0xffff
    mov w2, #4                      ; SO_REUSEADDR
    mov w3, #1
    bl option
    cmp w21, #30
    b.ne 1f
    mov w0, w23
    mov w1, #41                     ; IPPROTO_IPV6, IPV6_V6ONLY
    mov w2, #27
    mov w3, #0
    bl option
    cbnz w0, 8f
1:  stp xzr, xzr, [sp, #LI_SA]
    stp xzr, xzr, [sp, #LI_SA + 16]
    cmp w21, #30
    mov w24, #28
    mov w9, #16
    csel w24, w24, w9, eq
    strb w24, [sp, #LI_SA]
    strb w21, [sp, #LI_SA + 1]
    rev16 w9, w22
    strh w9, [sp, #LI_SA + 2]
.ifdef LOOP_ONLY
    MOV32 w9, 0x0100007f            ; 127.0.0.1
    str w9, [sp, #LI_SA + 4]
.endif
.ifdef TEST_ENDPOINTS
    cmp w21, #30
    b.ne 2f
    str wzr, [sp, #LI_SA + 4]
    mov x9, #1 << 56
    ADR x10, _sn_test_v6
    ldr x10, [x10]
    cmp x10, #2
    MOV64 x10, 0x0100007fffff0000
    csel x9, x10, x9, eq
    str x9, [sp, #LI_SA + 16]
2:
.endif
    mov w0, w23
    add x1, sp, #LI_SA
    mov w2, w24
    bl _bind
    cbnz w0, 8f
    mov w0, w23
    mov w1, #128
    bl _listen
    cbnz w0, 8f
    str w24, [sp, #LI_LEN]
    mov w0, w23
    add x1, sp, #LI_SA
    add x2, sp, #LI_LEN
    bl _getsockname
    cbnz w0, 8f
    ldrh w9, [sp, #LI_SA + 2]
    rev16 w9, w9
    str w9, [x20, #SV_PORT]
    mov w0, w23
    bl nonblock
    mov w0, w23
    b 9f
8:  mov w0, w23
    bl _close
    mov w0, #-1
9:  LEAVE

; _sn_open(const SO*) -> w0 the port, or -1 with the reason in _sn_error
FN _sn_open
    ENTER 32                        ; our public key
    mov x21, x0
    ADR x20, sv
    ADR x9, _sn_error
    str xzr, [x9]
.ifdef LOCAL_INSTALL
    CSTR x22, "This build plays from the local installation and can not open a game to others"
    b 97f
.else
    CSTR x22, "A game is open already"
    ldr w9, [x20, #SV_ON]
    cbnz w9, 97f
.ifndef HARNESS
    bl _auth_is_owner
    CSTR x22, "Sign in with an account that owns the game to open it to others"
    cmp w0, #1
    b.ne 97f
.endif
    mov x0, x20
    mov x1, #SV_SIZE
    bl _bzero
    ADR x0, conns
    MOV32 x1, CN_SIZE*NCONN
    bl _bzero
    mov w9, #-1
    str w9, [x20, #SV_LFD]
    str w9, [x20, #SV_PIPE]
    str w9, [x20, #SV_PIPE + 4]
    ldr w9, [x21, #SO_FLAGS]
    str w9, [x20, #SV_FLAGS]
    ldp w9, w10, [x21, #SO_MAX]
    mov w11, #8
    cmp w9, #0
    csel w9, w11, w9, eq
    stp w9, w10, [x20, #SV_MAX]
    ldr x1, [x21, #SO_HNAME]
    cbz x1, 1f
    mov w9, #1
    str w9, [x20, #SV_HOST]
    add x0, x20, #SV_HNAME
    mov x2, #17
    bl _strlcpy
    ldp x9, x10, [x21, #SO_HUUID]
    stp x9, x10, [x20, #SV_HUUID]
1:  ldr x1, [x21, #SO_MOTD]
    cbz x1, 2f
    add x0, x20, #SV_MOTD
    mov x2, #1024
    bl _strlcpy
2:  add x0, x20, #SV_PRIV
    mov x1, #32
    bl _nc_random
    mov x0, sp
    add x1, x20, #SV_PRIV
    bl _nc_x25519_base
    add x0, x20, #SV_DER
    mov x1, sp
    bl _nc_spki
    CSTR x22, "The game's data is not complete"
    bl build_config
    cbnz w0, 95f
    CSTR x22, "No memory to compress with"
    add x0, x20, #SV_ZIN
    CSTR x1, "1.2.12"
    mov w2, #Z_SIZE
    bl _inflateInit_
    cbnz w0, 95f
    add x0, x20, #SV_ZOUT
    mov w1, #2                      ; frame.rs COMPRESSION_LEVEL
    CSTR x2, "1.2.12"
    mov w3, #Z_SIZE
    bl _deflateInit_
    cbnz w0, 95f
    CSTR x22, "The port can not be opened"
.ifdef TEST_ENDPOINTS
    ADR x9, _sn_test_v6
    ldr x9, [x9]
    cbz x9, 25f
.endif
.ifndef LOOP_ONLY
.set BOTH, 1
.endif
.ifdef TEST_ENDPOINTS
.set BOTH, 1
.endif
.ifdef BOTH
    mov w0, #30                     ; IPv6 and IPv4 on one socket, or IPv4 alone where that fails (mod.rs bind_any)
    ldr w1, [x21, #SO_PORT]
    bl listener
    tbz w0, #31, 3f
.endif
25:
    mov w0, #2
    ldr w1, [x21, #SO_PORT]
    bl listener
    tbnz w0, #31, 95f
3:  str w0, [x20, #SV_LFD]
    add x0, x20, #SV_PIPE
    bl _pipe
    CSTR x22, "No more files can be opened"
    cbnz w0, 95f
    ldr w0, [x20, #SV_PIPE]
    bl nonblock
    ldr w0, [x20, #SV_PIPE + 4]     ; a full pipe wakes as well as one more byte
    bl nonblock
    bl now
    ldr x9, [x20, #SV_NOW]
    str x9, [x20, #SV_OWNED]
    add x0, x20, #SV_THREAD
    mov x1, #0
    ADR x2, net_thread
    mov x3, #0
    bl _pthread_create
    CSTR x22, "No thread could be started"
    cbnz w0, 95f
    mov w9, #1
    str w9, [x20, #SV_ON]
    ldr w0, [x20, #SV_PORT]
    LEAVE
95: bl discard
.endif
97: ADR x9, _sn_error
    str x22, [x9]
    mov w0, #-1
    LEAVE

; discard(): everything of SV, x20 = &sv, no thread any more
discard:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x21, [sp, #16]
    ADR x19, conns
    mov w21, #NCONN
    LOCK
1:  bl clear_slot
    add x19, x19, #CN_SIZE
    subs w21, w21, #1
    b.ne 1b
    UNLOCK
.irp f, SV_LFD, SV_PIPE, SV_PIPE + 4
    ldr w0, [x20, #\f]
    tbnz w0, #31, 2f
    bl _close
2:
.endr
.irp f, SV_STAT, SV_TMP, SV_CFG1, SV_CFG2, SV_TAKE
    add x0, x20, #\f
    bl _nw_free
.endr
    ldr x0, [x20, #SV_ZBUF]
    bl _free
    add x0, x20, #SV_ZIN            ; an untouched one is refused, which is fine
    bl _inflateEnd
    add x0, x20, #SV_ZOUT
    bl _deflateEnd
    mov x0, x20
    mov x1, #SV_SIZE
    mov w2, #0
    mov x3, #SV_SIZE
    bl _memset_s
    ldp x19, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _sn_close(): tells everybody, waits at most about a second, frees everything
FN _sn_close
    ENTER
    ADR x20, sv
    ldr w9, [x20, #SV_ON]
    cbz w9, 9f
    mov w9, #1
    str w9, [x20, #SV_STOP]
    bl wake
    ldr x0, [x20, #SV_THREAD]
    mov x1, #0
    bl _pthread_join
    bl discard
9:  LEAVE

; _sn_running() -> 1 while open; 0 also when it ended by itself (then _sn_error says why; _sn_close is still due)
FN _sn_running
    ADR x9, sv
    ldr w0, [x9, #SV_ON]
    ldr w10, [x9, #SV_LOST]
    bic w0, w0, w10
    ret

; _sn_motd(cstr)
FN _sn_motd
    ENTER
    mov x21, x0
    ADR x20, sv
    LOCK
    add x0, x20, #SV_MOTD
    mov x1, x21
    mov x2, #1024
    bl _strlcpy
    str xzr, [x20, #SV_BUILT]
    UNLOCK
    LEAVE

; _sn_conn(w0 i) -> CN. What serve.s may read there while the state is JOIN or PLAY: CN_LATENCY to CN_BRAND.
FN _sn_conn
    ADR x9, conns
    mov w10, #CN_SIZE
    umaddl x0, w0, w10, x9
    ret
; _sn_state(w0 i) -> SNV_*
FN _sn_state
    ADR x9, conns + CN_VIS
    mov w10, #CN_SIZE
    umaddl x9, w0, w10, x9
    ldar w0, [x9]
    ret

.macro CONN                         ; x19 = CN i
    ADR x19, conns
    mov w9, #CN_SIZE
    umaddl x19, w0, w9, x19
.endm
; _sn_accept(w0 i) -> 1: SNV_JOIN becomes SNV_PLAY
FN _sn_accept
    ENTER
    CONN
    LOCK
    ldr w9, [x19, #CN_VIS]
    cmp w9, #SNV_JOIN
    cset w21, eq
    b.ne 1f
    mov w9, #SNV_PLAY
    str w9, [x19, #CN_VIS]
1:  UNLOCK
    mov w0, w21
    LEAVE

; _sn_take(w0 i, WB *out) -> w0 packets {u32 id, u32 length, bytes}... now in out, whose old memory is used again
FN _sn_take
    ENTER
    CONN
    mov x21, x1
    LOCK
    ldr w22, [x19, #CN_NIN]
    ldr x23, [x19, #CN_INQ + WB_LEN]
    ldp x9, x10, [x21]
    ldp x11, x12, [x21, #WB_CAP]
    ldp x13, x14, [x19, #CN_INQ]
    ldp x15, x16, [x19, #CN_INQ + WB_CAP]
    stp x13, x14, [x21]
    stp x15, x16, [x21, #WB_CAP]
    stp x9, xzr, [x19, #CN_INQ]
    stp x11, x12, [x19, #CN_INQ + WB_CAP]
    str wzr, [x19, #CN_NIN]
    UNLOCK
    cmp w22, #MAX_INPACKETS
    b.hs 1f
    cmp x23, #MAX_INBYTES
    b.lo 2f
1:  bl wake                         ; it had stopped listening
2:  mov w0, w22
    LEAVE

; _sn_send(w0 i, const u8 *packet, x2 len): id and fields. Goes out at _sn_flush, or a little later.
FN _sn_send
    ENTER
    CONN
    mov x21, x1
    mov x22, x2
    LOCK
    ldr w10, [x19, #CN_VIS]
    sub w10, w10, #SNV_JOIN
    cmp w10, #SNV_PLAY - SNV_JOIN
    b.hi 9f
    ldr w9, [x19, #CN_QFULL]
    cbnz w9, 9f
    ldr x9, [x19, #CN_Q + WB_LEN]
    add x9, x9, x22
    mov x10, #MAX_QUEUE
    cmp x9, x10
    b.ls 1f
    mov w9, #1
    str w9, [x19, #CN_QFULL]
    b 9f
1:  add x0, x19, #CN_Q
    add x1, x22, #4
    bl _nw_room
    str w22, [x0], #4
    mov x1, x21
    mov x2, x22
    bl _memcpy
9:  UNLOCK
    LEAVE

; _sn_pending(w0 i) -> x0 bytes that wait to go out: servechunk.s sends less when the line is slow
FN _sn_pending
    ENTER
    CONN
    LOCK
    ldr x20, [x19, #CN_Q + WB_LEN]
    ldr x9, [x19, #CN_WOUT + WB_LEN]
    ldr x10, [x19, #CN_WPOS]
    add x20, x20, x9
    sub x20, x20, x10
    UNLOCK
    mov x0, x20
    LEAVE

; _sn_flush(): once a tick, after everything was sent
FN _sn_flush
    ADR x9, sv
    ldr w9, [x9, #SV_ON]
    cbnz w9, wake
    ret

; _sn_kick(w0 i, cstr text component as JSON): what was sent before still arrives
FN _sn_kick
    ENTER
    CONN
    mov x0, x1
    bl _strdup
    mov x21, x0
    LOCK
    ldr x9, [x19, #CN_KICK]
    ldr w10, [x19, #CN_VIS]
    sub w10, w10, #SNV_JOIN
    cmp w10, #SNV_PLAY - SNV_JOIN
    ccmp x9, #0, #0, ls
    b.ne 1f
    str x21, [x19, #CN_KICK]
    mov x21, #0
1:  UNLOCK
    mov x0, x21
    bl _free
    bl wake
    LEAVE

; _sn_release(w0 i) -> 1: the place of one that is SNV_LEFT is free again
FN _sn_release
    ENTER
    CONN
    LOCK
    ldr w9, [x19, #CN_VIS]
    cmp w9, #SNV_LEFT
    cset w21, eq
    b.ne 1f
    bl clear_slot
1:  UNLOCK
    mov w0, w21
    LEAVE
