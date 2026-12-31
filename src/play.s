; The client's play state, protocol 779: every clientbound packet is decoded, checked to its last byte
; and applied; every serverbound packet the client needs is built here.
; Sources in reference/horizon/crates: horizon-protocol/src/{packets/play.rs, packets/play/.., ids.rs,
; entity_data.rs, buf.rs, secure_chat.rs}, horizon-world/src/stepped_interpolation.rs,
; horizon-client/src/{net.rs, player_sync.rs, game/network/remote/.., game/network/remote_*.rs}.
; The interface (callbacks, fields per packet, what is ignored) is docs/PARITY-play.md.
; Everything here is MT. Reading and writing wire types is netbuf.s, chunks are chunkwire.s.
;
; Another file gets only the constants with
;     .set PLAY_DEFS_ONLY, 1
;     .include "../play.s"
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "needle.inc"
.ifndef PLAY_INC
.set PLAY_INC, 1

; ---------------------------------------------------------------- what the game gives us: PCB
; Every callback may be NULL. ctx is PCB_CTX. A callback may use any caller-saved register.
.set PCB_CTX, 0
.set PCB_ENTER, 8       ; (ctx, cstr dimension, w2 dimension type id, w3 0 login, 1 other world, 2 same world) -> LVL*
.set PCB_GET, 16        ; (ctx, x, y, z) -> w0 state
.set PCB_SET, 24        ; (ctx, x, y, z, w4 state, w5 0 from the server, 1 predicted, 2 prediction undone)
.set PCB_HITS, 32       ; (ctx, x, y, z, w4 state) -> 1 if that block's collision meets the player's box
.set PCB_BROKEN, 40     ; (ctx, x, y, z, w4 state) -> w0 the state left after breaking it. NULL: air
.set PCB_HAVE, 48       ; (ctx, cx, cz) -> 1 when the player's chunk is there and drawn. NULL: when it came
.set PCB_CHAT, 56       ; (ctx, w1 PC_*, utf8, x3 len, const u64 uuid[2] or NULL)
.set PCB_TEXT, 64       ; (ctx, w1 PT_*, utf8, x3 len)
.set PCB_SLOT, 72       ; (ctx, w1 container, w2 slot, const SK*, w4 state id): copy it, the SK is ours
.set PCB_SPAWN, 80      ; (ctx, EN*, w2 data)
.set PCB_REMOVE, 88     ; (ctx, EN*): still valid during the call
.set PCB_META, 96       ; (ctx, EN* or NULL for the own player, w2 index, w3 serializer, const u64 fields[])
.set PCB_MOVED, 104     ; (ctx, w1 PV_*): the server moved or turned the own player, see _play_me
.set PCB_STATE, 112     ; (ctx, w1 PS_*, x2 value)
.set PCB_CWC, 120       ; const CWC*: where chunks go (chunkwire.s). BLOCK and BEGIN are handled here
.set PCB_VT, 128        ; VT* vitals of the own player
.set PCB_IV, 136        ; IV* inventory of the own player
.set PCB_ON, 144        ; const fn[145]: (ctx, const u64 fields[], u32 id) after our own handling
.set PCB_SIZE, 160
; chat kinds
.set PC_SYSTEM, 0
.set PC_PLAYER, 1
.set PC_DISGUISED, 2
.set PC_ERROR, 3
; texts
.set PT_TITLE, 0
.set PT_SUBTITLE, 1
.set PT_ACTIONBAR, 2
.set PT_HEADER, 3
.set PT_FOOTER, 4
.set PT_DISCONNECT, 5
.set PT_DEATH, 6
.set PT_MENU, 7
.set PT_MOTD, 8
; why the player moved
.set PV_TELEPORT, 0
.set PV_LOOK, 1
.set PV_VELOCITY, 2
.set PV_UNDO, 3          ; put back out of a block that a prediction had removed
.set PV_VEHICLE, 4
; states
.set PS_LOADED, 0        ; the world is ready: the loading screen can go
.set PS_CONFIGURE, 1     ; the server went back to the configuration state
.set PS_CLOSED, 2        ; disconnected. The text came with PT_DISCONNECT if there was one
.set PS_MODE, 3          ; x2 game mode
.set PS_DEAD, 4          ; health reached 0
.set PS_RIDE, 5          ; x2 vehicle entity id or -1
.set PS_REGISTRIES, 7    ; the configuration is over: _net_reg_* and _net_tag_* have the server's data
.set PS_MENU, 6          ; x2 open container id, 0 = the server closed it

; ---------------------------------------------------------------- the own player: _play_me
.set PM_ID, 0           ; i32 entity id
.set PM_MODE, 4         ; i32 GM_*
.set PM_PREVMODE, 8     ; i32, -1 none
.set PM_FLAGS, 12       ; u32 PMF_*
.set PM_POS, 16         ; f64[3] feet. The game writes POS..GLIDING before _play_send_state
.set PM_PREV, 40        ; f64[3]
.set PM_VEL, 64         ; f64[3]
.set PM_YAW, 88         ; f32
.set PM_PITCH, 92
.set PM_PYAW, 96
.set PM_PPITCH, 100
.set PM_GROUND, 104     ; u32 1 on the ground, 2 horizontal collision
.set PM_INPUT, 108      ; u32 IN_*
.set PM_SPRINT, 112     ; u32
.set PM_FLYING, 116     ; u32
.set PM_GLIDING, 120    ; u32
.set PM_VEHICLE, 124    ; i32 entity id or -1
.set PM_DRIVING, 128    ; u32 1 = this client moves the vehicle
.set PM_PADDLES, 132    ; u32 1 left, 2 right, 4 = in a boat
.set PM_VPOS, 136       ; f64[3] vehicle, when driving
.set PM_VYAW, 160       ; f32
.set PM_VPITCH, 164
.set PM_VGROUND, 168    ; u32
.set PM_ABIL, 172       ; u32 1 invulnerable, 2 flying, 4 may fly, 8 instabuild
.set PM_FLYSPEED, 176   ; f32
.set PM_WALKSPEED, 180  ; f32
.set PM_SEL, 184        ; i32 hotbar slot
.set PM_SEQ, 188        ; i32 last prediction sequence
.set PM_TELESEQ, 192    ; i32 sequence at the last teleport
.set PM_CAMERA, 196     ; i32 entity id the camera follows
.set PM_RADIUS, 200     ; i32 chunk radius
.set PM_SIMDIST, 204
.set PM_CCX, 208        ; i32 chunk cache centre
.set PM_CCZ, 212
.set PM_MENU, 216       ; i32 open container, 0 = none
.set PM_ISTATE, 220     ; i32 state id of the inventory
.set PM_MSTATE, 224     ; i32 state id of the open container
.set PM_DIFF, 228       ; i32 difficulty
.set PM_LVL, 232        ; LVL*
.set PM_TIME, 240       ; i64 game time
.set PM_DAYTIME, 248    ; i64 total ticks of the first clock
.set PM_RAIN, 256       ; f32
.set PM_THUNDER, 260
.set PM_SPAWN, 264      ; i32[3]
.set PM_SPYAW, 276      ; f32
.set PM_SPPITCH, 280
.set PM_SEALEVEL, 284
.set PM_EYE, 288        ; f32 eye height, written by the game
.set PM_MAXPL, 292
.set PM_TICKRATE, 296   ; f32
.set PM_FROZEN, 300     ; u32 the server froze its ticks
.set PM_HURTYAW, 304    ; f32
.set PM_DEADTICKS, 308  ; u32
.set PM_DIFFLOCK, 312   ; u32 1 = the server's difficulty is locked
.set PM_SIZE, 320
.set PMF_HARDCORE, 1
.set PMF_REDUCED, 2
.set PMF_DEATHSCREEN, 4
.set PMF_LIMITED, 8
.set PMF_WORLD, 32      ; in a world
.set PMF_LOADED, 64     ; PlayerLoaded was sent
.set PMF_CHUNKS, 128    ; the server said its chunks are coming
.set PMF_OWNCHUNK, 256  ; the player's own chunk arrived
.set PMF_DEAD, 512
.set PMF_NORESPAWN, 1024 ; immediate respawn is on

; one known player: PI
.set PI_NEXT, 0
.set PI_UUID, 8         ; u64[2]
.set PI_NAME, 24        ; utf-8, NUL at the end
.set PI_MODE, 80        ; i32
.set PI_LATENCY, 84
.set PI_LISTED, 88
.set PI_ORDER, 92
.set PI_HAT, 96
.set PI_NPROPS, 100     ; i32 profile properties
.set PI_DISP, 104       ; cstr or NULL
.set PI_PROPS, 112      ; copy of the properties as sent: per entry name, value, ?signature
.set PI_PROPLEN, 120
.set PI_SIZE, 128
.endif

.ifndef PLAY_DEFS_ONLY
; netbuf.s
.set RB_PTR, 0
.set RB_END, 8
.set RB_ERR, 16
.set RB_SIZE, 32
.set WB_BUF, 0
.set WB_LEN, 8
.set WB_SIZE, 32
.set NV_SIZE, 48
; chunkwire.s
.set CWC_BEGIN, 8
.set CWC_END, 56
.set CWC_BLOCK, 64
.set CWC_FORGET, 72
.set CWC_NSTATES, 80
.set CWC_NSECT, 88
.set CWC_SIZE, 96
.set CWB_SIZE, 40

.set MAXF, 64                   ; fields one packet or list element can have
.set MAXPRED, 1024
.set TEXTCAP, 32768

; one remote entity: RE
.set RE_NEXT, 0
.set RE_EN, 8
.set RE_ID, 16
.set RE_KIND, 20                ; 0 stepped (living), 1 linear over 3 ticks, 2 at once
.set RE_BASE, 24                ; f64[3] what the short deltas count from
.set RE_INTERVAL, 48            ; i32 update interval of the type
.set RE_STEPS, 52               ; i32
.set RE_HSTEPS, 56              ; i32 head turn, ticks left
.set RE_HYAW, 60                ; f32
.set RE_TOTAL, 64               ; f32 total weight
.set RE_REMAIN, 68              ; f32 ticks left
.set RE_TARGET, 72              ; PosRot: f64[3], f32 yaw, f32 pitch
.set RE_LAST, 104               ; PosRot
.set RE_Q, 136                  ; {PosRot, f32 weight, pad}[QCAP]
.set RE_QCAP, 144               ; u32
.set RE_QHEAD, 148
.set RE_QLEN, 152
.set RE_LHEAD, 156              ; f32 body control: the head yaw it last followed
.set RE_HTIME, 160              ; i32 and for how long
.set RE_HOOK, 164                ; u32 1 = a fishing hook: HookLerp of items/fishing.rs
.set RE_SIZE, 176
.set QE_SIZE, 40
.set QE_WEIGHT, 32

; one prediction: PR
.set PD_POS, 0
.set PD_SEQ, 12
.set PD_STATE, 16
.set PD_PLAYER, 24              ; f64[3]
.set PD_SIZE, 48

.zerofill __DATA,__bss,ops,128*16,3
.zerofill __DATA,__bss,part_prog,512*8,3
.zerofill __DATA,__bss,arg_prog,256*8,3
.zerofill __DATA,__bss,ident_buf,32832,4
.zerofill __DATA,__bss,cb,PCB_SIZE,3
.zerofill __DATA,__bss,cwc,CWC_SIZE,3
.zerofill __DATA,__bss,batch,CWB_SIZE,3
.zerofill __DATA,__bss,sw,WB_SIZE,3             ; the packet being written
.zerofill __DATA,__bss,bundle,WB_SIZE,3         ; packets waiting for the end of a bundle
.zerofill __DATA,__bss,textbuf,TEXTCAP,4
; During PCB_CHAT: which stretches of its text came from which components of the packet (PP and PE of ui.inc). chatlink.s
.set PP_MAX, 4
.set PE_SIZE, 24                    ; const u8 *component, u32 length, u32 from, u32 to
.globl _play_parts
.zerofill __DATA,__common,_play_parts,8+PP_MAX*PE_SIZE,3
.zerofill __DATA,__bss,dectags,3*16,3       ; the components of decorate's sender, target, content: pointer or 0, length
.zerofill __DATA,__bss,textbuf2,TEXTCAP,4
.zerofill __DATA,__bss,linebuf,TEXTCAP*2,4
.zerofill __DATA,__bss,dimname,512,3
.zerofill __DATA,__bss,ents,1024*8,3            ; RE chains by id
.zerofill __DATA,__bss,infos,1024*8,3           ; PI chains by uuid
.zerofill __DATA,__bss,preds,MAXPRED*PD_SIZE,3
.zerofill __DATA,__bss,chattypes,256*32,3       ; {u32 set, params, cstr key, ...}
.zerofill __DATA,__bss,cookies,8,3              ; list of {next, name, len, bytes}
.globl _play_me, _play_gone_fn
.zerofill __DATA,__bss,_play_gone_fn,8,3 ; fn(const PI*) or 0: an entry is about to leave the list
.zerofill __DATA,__common,_play_me,PM_SIZE,4
.globl _play_stat_fn
.zerofill __DATA,__common,_play_stat_fn,8,3 ; fn(w0 number in minecraft:stat_type, w1 id, w2 count); w0 -1: a new player, all 0
; everything else
.zerofill __DATA,__bss,g,256,4
.set G_READY, 0
.set G_INBUNDLE, 4
.set G_NBUNDLE, 8
.set G_NINFO, 12
.set G_NENT, 16
.set G_NPRED, 20
.set G_PLAYER, 24               ; entity type ids
.set G_SHULKER, 28
.set G_CHATINDEX, 32            ; i32 next player chat index
.set G_PENDING, 36              ; signed messages not acknowledged
.set G_SENTSEL, 40              ; i32 hotbar slot last sent
.set G_REMIND, 44               ; position reminder
.set G_LPOS, 48                 ; f64[3] last sent
.set G_LYAW, 72
.set G_LPITCH, 76
.set G_LGROUND, 80
.set G_LINPUT, 84
.set G_LSPRINT, 88
.set G_LFLYING, 92
.set G_LGLIDE, 96
.set G_LOADT, 104               ; u64 ns when loading began, 0 = not loading
.set G_DIGHAVE, 112             ; there is a target
.set G_DIGPOS, 116              ; i32[3]
.set G_DIGFACE, 128
.set G_DIGDONE, 132             ; f32
.set G_DIGRUN, 136
.set G_DIGDELAY, 140
.set G_NCOOKIE, 144
.set G_SALT, 152
.set G_CLOSED, 160
.set G_NPACKETS, 168            ; u64 applied
.set G_NBAD, 176                ; u64 refused
.set G_NPART, 184
.set G_NARG, 188
.set G_NTYPES, 192
.set G_ETS, 200                 ; ET[]
.set G_ORB, 208

; ================================================================ packet layouts
; One string per packet, read by `elem` below. A letter reads one value and gives it a fixed number of
; u64 fields; values that are absent on the wire give zeros, so a field's number never changes.
;   v VarInt (sign-extended)  D the same, not 0  V VarLong  b u8  B bool  c i8  h i16  i i32  l i64  f f32 bits  d f64 bits
;   S string: pointer, length (a number after it is the limit)      I the same, checked as an identifier
;   N network NBT: pointer, length (N1: with the size limit of untrusted data)
;   P position x, y, z    U uuid high, low    L low-precision vector, 3 f64    o optional VarInt, -1 none
;   K item stack, T item template: pointer, length    R the rest: pointer, length
;   y byte array: pointer, length    F<n> fixed bytes: pointer    A long array: pointer, count
;   # holder set: count + 1 or 0 for a tag, pointer, length    g packed signature: id or -1, pointer
;   Q particle: id, pointer, length    E entity data: pointer, length    e equipment: pointer, length
;   k typed item components: pointer, length    X movement steps    C command tree
; Structure:
;   ?e  a bool, then e if it was true: presence, e's fields     (...) a group
;   [n ...] a list of at most n: count, pointer, length of the elements (read them with _play_each)
;   @e  a holder: id, or -1 and then e inline
;   $   remember the last scalar; &m e: e if remembered & m; =m e: e if bit `remembered` of m is set;
;   ~m e: e if it is not
;   {a|b|c} choose by the last scalar, anything else is an error    %x a recursive layout: pointer, length
.section __TEXT,__cstring,cstring_literals
.macro PKT id, h, text
    .section __TEXT,__cstring,cstring_literals
.ifc "\text","0"
    .section __DATA,__const
    .quad 0, 0
.else
Lpk\id: .asciz "\text"
    .section __DATA,__const
    .quad Lpk\id, \h
.endif
.endm
.section __DATA,__const
.p2align 3
packets:
PKT 0, 0, ""                            ; bundle delimiter: handled in the receive loop
PKT 1, h_add_entity, "vUvdddLcccv"      ; id, uuid, type, pos, velocity, pitch, yaw, head yaw, data
PKT 2, h_add_motion, "vL"
PKT 3, 0, "vb"                          ; animate: id, action
PKT 4, h_stats, "[vvv]"                 ; award stats: type, what, how often
PKT 5, h_ack, "v"
PKT 6, 0, "vPb"                         ; block destruction: id, pos, stage
PKT 7, 0, "PvN"                         ; block entity data
PKT 8, 0, "Pbbv"                        ; block event
PKT 9, 0, 0                             ; block update: chunkwire.s
PKT 10, 0, "Uv{Nfvvb||f|N|vv|b}"        ; boss event
PKT 11, h_difficulty, "vB"
PKT 12, h_batch_end, "v"
PKT 13, h_batch_start, ""
PKT 14, 0, 0                            ; biomes: chunkwire.s
PKT 15, 0, "B"                          ; clear titles
PKT 16, 0, "vvv[S?N]"                   ; command suggestions
PKT 17, 0, "C"
PKT 18, h_close, "v"
PKT 19, h_content, "vv[K]K"
PKT 20, 0, "vhh"                        ; container data
PKT 21, h_slot, "vvhK"
PKT 22, h_cookie, "I"
PKT 23, 0, "Iv"                         ; cooldown
PKT 24, 0, "v[S]"                       ; chat completions
PKT 25, 0, "IR"                         ; custom payload
PKT 26, h_damage, "vvoo?(ddd)"
PKT 27, 0, "PD?R"                       ; debug values: block, chunk, entity
PKT 28, 0, "lD?R"
PKT 29, 0, "vD?R"
PKT 30, 0, "DR"                         ; debug event
PKT 31, 0, "Av"                         ; debug sample
PKT 32, 0, "g"                          ; delete chat
PKT 33, h_disconnect, "N"
PKT 34, h_disguised, "N@(S[v]NS[v]N)N?N"
PKT 35, h_entity_event, "ic"
PKT 36, h_sync, "vv$=2([dddv]B)~2(ddd)fffB"
PKT 37, 0, "dddfi?Q?@(S?f)[Qffv]"
PKT 38, 0, "Pv"                         ; transient block
PKT 39, 0, 0                            ; forget chunk: chunkwire.s
PKT 40, h_game_event, "bf"
PKT 41, 0, "[IS]"                       ; game rules
PKT 42, 0, "PP"
PKT 43, h_mount_open, "vvi"
PKT 44, h_hurt, "vf"
PKT 45, 0, "ddddVvvv"                   ; world border
PKT 46, h_keepalive, "l"
PKT 47, 0, 0                            ; chunk: chunkwire.s
PKT 48, 0, "iPiB"                       ; level event
PKT 49, 0, "QBBdddffffffvv"             ; particles
PKT 50, 0, 0                            ; light: chunkwire.s
PKT 51, h_login, "iB[I]vvvBBBvIvoB?(IP)vvBB"
PKT 52, 0, ""
PKT 53, 0, "vcB?[vccc?N]b$&255(bbby)"   ; map
PKT 54, 0, "v[vvkK1?(vvk)Biiiifi]vvBB"   ; trades
PKT 55, h_move, "vvX"
PKT 56, h_move_rot, "vvXcc"
PKT 57, h_minecart, "v[ddddddccf]"
PKT 58, h_rot, "vBcc"
PKT 59, h_vehicle, "dddff"
PKT 60, 0, "v"                          ; open book: hand
PKT 61, h_open, "vvN"
PKT 62, 0, "Pv"                         ; sign editor
PKT 63, h_ping, "i"
PKT 64, 0, "l"                          ; pong
PKT 65, 0, "v%r"                        ; ghost recipe
PKT 66, h_abilities, "cff"
PKT 67, h_player_chat, "vUv?F256S256ll[g]?Nv$=4A@(S[v]NS[v]N)N?N"
PKT 68, 0, "v"                          ; combat end
PKT 69, 0, ""
PKT 70, h_kill, "vN"
PKT 71, h_info_remove, "[U]"
PKT 72, h_info, "b$[U&1(S16[16S64S?S1024])&2?(Uly512y4096)&4v&8B&16v&32?N&64v&128B]"
PKT 73, h_lookat, "vddd?(vv)"
PKT 74, h_teleport, "vddddddffi"
PKT 75, h_rotation, "fBfB"
PKT 76, 0, "[v%rov?[#]b]B"              ; recipe book add
PKT 77, 0, "[v]"
PKT 78, 0, "BBBBBBBB"
PKT 79, h_remove, "[v]"
PKT 80, h_effect_gone, "vv"
PKT 81, 0, "S?S"                        ; reset score
PKT 82, 0, "?U"                         ; resource pack pop
PKT 83, h_respack, "USS40B?N"
PKT 84, 0, "[I]"                        ; post effects
PKT 85, h_respawn, "vIvoB?(IP)vvc"
PKT 86, h_head, "vc"
PKT 87, 0, 0                            ; section blocks: chunkwire.s
PKT 88, 0, "?I"
PKT 89, h_motd, "N?y"
PKT 90, h_actionbar, "N"
PKT 91, 0, "dd"                         ; border centre
PKT 92, 0, "ddV"                        ; border lerp
PKT 93, 0, "d"                          ; border size
PKT 94, 0, "v"                          ; border warning delay
PKT 95, 0, "v"                          ; border warning distance
PKT 96, h_camera, "v"
PKT 97, h_center, "vv"
PKT 98, h_radius, "v"
PKT 99, h_cursor, "K"
PKT 100, h_spawnpos, "IPff"
PKT 101, 0, "vS"                        ; display objective
PKT 102, h_data, "vE"
PKT 103, 0, "ii"                        ; leash
PKT 104, h_motion, "vL"
PKT 105, h_equipment, "ve"
PKT 106, h_xp, "fvv"
PKT 107, h_health, "fvf"
PKT 108, h_held, "v"
PKT 109, 0, "Sb$=5(Nv?(v{|N|N}))"       ; objective
PKT 110, h_passengers, "v[v]"
PKT 111, h_invslot, "vK"
PKT 112, 0, "Sb$=5(NNNvv?vb)=25[S]"     ; team
PKT 113, 0, "SSv?N?(v{|N|N})"           ; score
PKT 114, h_simdist, "v"
PKT 115, h_subtitle, "N"
PKT 116, h_time, "l[vVff]"
PKT 117, h_title, "N"
PKT 118, 0, "iii"                       ; title times
PKT 119, 0, "@(S?f)vvffl"               ; sound at an entity
PKT 120, 0, "@(S?f)viiiffl"             ; sound: pos * 8
PKT 121, h_configure, ""
PKT 122, 0, "b$&1(v{||||||||||})&2S"    ; stop sound
PKT 123, h_store_cookie, "Iy5120"
PKT 124, h_swing, "vvvv"
PKT 125, h_system_chat, "NB"
PKT 126, h_tablist, "NN"
PKT 127, 0, "vN1"                       ; tag query answer
PKT 128, h_take, "vvv"
PKT 129, h_teleport_entity, "vddddddffiB"
PKT 130, 0, "N?(vvv)"
PKT 131, h_ticking, "fB"
PKT 132, 0, "v"                         ; tick steps
PKT 133, h_transfer, "Sv[SS]"
PKT 134, 0, "B[S?S?(NNTvi$&1S)[[S]]Bff][S][S[S?l]]B"
PKT 135, 0, "v[vd[Idv]]"                ; attributes
PKT 136, h_effect, "vvvvb"
PKT 137, 0, "[S[v]][#%s]"               ; recipes
PKT 138, h_tags, "[I[I[v]]]"                 ; tags
PKT 139, h_projectile, "vd"
PKT 140, 0, "R"                         ; report details: play.rs keeps it as unknown bytes
PKT 141, 0, "[B{N|v}S]"                 ; server links
PKT 142, 0, "v{||}B{S|U}I?(bbb)v{|vvv|vv|f}" ; waypoint
PKT 143, 0, ""
PKT 144, 0, "@N"                        ; dialog
.set NPACKETS, 145

.macro SUBP name, text
    .section __TEXT,__cstring,cstring_literals
\name: .asciz "\text"
.endm
; recipe displays and slot displays (packets/recipes.rs)
SUBP sub_r, "v{[%s]%s%s|vv[%s]%s%s|%s%s%s%svf|%s%s%s|%s%s%s%s%s}"
SUBP sub_s, "v{||%s|%sv|v|T|#|%s%s|%s%s@(SNB)|%s%s|[%s]}"
SUBP p_property, "S64S?S1024"
SUBP p_info, "U&1(S16[16S64S?S1024])&2?(Uly512y4096)&4v&8B&16v&32?N&64v&128B"
SUBP p_v, "v"
SUBP p_vvv, "vvv"
SUBP p_U, "U"
SUBP p_K, "K"
SUBP p_clock, "vVff"
SUBP p_step, "dddv"
SUBP p_move, "vhhh"
SUBP p_cart, "ddddddccf"

; entity data serializers in wire order (entity_data.rs)
.macro SER text
    .section __TEXT,__cstring,cstring_literals
Lser\@: .asciz "\text"
    .section __DATA,__const
    .quad Lser\@
.endm
.section __DATA,__const
.p2align 3
serializers:
SER "b"         ; 0 byte
SER "v"
SER "V"
SER "f"
SER "S"
SER "N"
SER "?N"
SER "K"
SER "B"
SER "fff"
SER "P"         ; 10
SER "?P"
SER "v"
SER "?U"
SER "v"
SER "v"
SER "Q"
SER "[65536Q]"
SER "vvv"
SER "v"
SER "v"         ; 20 pose
.rept 12
SER "v"
.endr
SER "?(IP)"     ; 33
SER "v"
SER "v"
SER "v"
SER "v"
SER "v"
SER "fff"       ; 39
SER "ffff"
SER "B{?S16?U|US16}[16S64S?S1024]?S?S?S?B" ; 41 profile
SER "v"
SER "v"
.set NSER, 44

; particle options by name (entity_data.rs Particle::read), argument properties (play/commands.rs)
.macro NAMED name, text
    .section __TEXT,__cstring,cstring_literals
Lnm\@: .asciz "minecraft:\name"
Lnp\@: .asciz "\text"
    .section __DATA,__const
    .quad Lnm\@, Lnp\@
.endm
.section __DATA,__const
.p2align 3
part_names:
NAMED block, "v"
NAMED block_marker, "v"
NAMED falling_dust, "v"
NAMED dust_pillar, "v"
NAMED block_crumble, "v"
NAMED entity_effect, "i"
NAMED tinted_leaves, "i"
NAMED flash, "i"
NAMED dust, "if"
NAMED dust_color_transition, "iif"
NAMED effect, "if"
NAMED instant_effect, "if"
NAMED dragon_breath, "f"
NAMED sculk_charge, "f"
NAMED bubble_column_up, "f"
NAMED current_down, "f"
NAMED shriek, "v"
NAMED trail, "dddiv"
NAMED item, "T"
NAMED vibration, "v{P|vf}v"
NAMED geyser, "i"
NAMED geyser_plume, "i"
NAMED geyser_base, "if"
NAMED geyser_poof, "if"
    .quad 0
arg_names:
NAMED integer, "b$&1i&2i"
NAMED float, "b$&1f&2f"
NAMED time, "b$&1i&2i"
NAMED long, "b$&1l&2l"
NAMED double, "b$&1d&2d"
NAMED entity, "b"
NAMED score_holder, "B"
NAMED resource, "S"
NAMED resource_or_tag, "S"
NAMED resource_selector, "S"
NAMED vec2, "B"
NAMED vec3, "B"
NAMED pattern, "S?N"
NAMED context_float_provider, "v"
NAMED context_int_provider, "v"
NAMED loot_modifier, "v"
NAMED loot_predicate, "v"
NAMED loot_table, "v"
NAMED slot_source, "v"
    .quad 0

; letters: character, fields, reader. 255 fields = structure, which also runs over absent values
.macro OP ch, n, fn
    .quad \ch | \n << 8, \fn
.endm
.p2align 3
op_list:
OP 'v', 1, o_v
OP 'D', 1, o_D
OP 'V', 1, o_V
OP 'b', 1, o_b
OP 'B', 1, o_B
OP 'c', 1, o_c
OP 'h', 1, o_h
OP 'i', 1, o_i
OP 'l', 1, o_l
OP 'f', 1, o_f
OP 'd', 1, o_d
OP 'S', 2, o_S
OP 'I', 2, o_I
OP 'N', 2, o_N
OP 'P', 3, o_P
OP 'U', 2, o_U
OP 'L', 3, o_L
OP 'o', 1, o_o
OP 'K', 2, o_K
OP 'T', 2, o_T
OP 'R', 2, o_R
OP 'y', 2, o_y
OP 'F', 1, o_F
OP 'A', 2, o_A
OP '#', 3, o_set
OP 'g', 2, o_sig
OP 'Q', 3, o_Q
OP 'E', 2, o_E
OP 'e', 2, o_equip
OP 'k', 2, o_comps
OP 'X', 7, o_X
OP 'C', 3, o_C
OP '?', 255, o_opt
OP '(', 255, o_group
OP '[', 255, o_list
OP '@', 255, o_holder
OP '$', 255, o_mark
OP '&', 255, o_and
OP '=', 255, o_bit
OP '~', 255, o_notbit
OP '{', 255, o_switch
OP '%', 255, o_sub
    .quad 0
.text

; ================================================================ the layout reader
; x19 = RB, x20 = layout, x21 = next field or 0, x22 = last scalar, x23 = remembered scalar,
; w24 = 1 while passing over absent values, w25 = recursion depth, w27 = the number after the letter or
; -1, x28 = ops. An error sticks in RB_ERR; the reader then runs on over zeros to the end of the layout.
.macro PUSH
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POP
    ldp x29, x30, [sp], #16
    ret
.endm
.macro OUT r
    cbz x21, 77f
    str \r, [x21], #8
77:
.endm
; the pointer and length of everything read since x9
.macro OUTSPAN from
    ldr x10, [x19, #RB_PTR]
    sub x10, x10, \from
    cbz x21, 77f
    stp \from, x10, [x21], #16
77:
.endm

elem:
    ldrb w9, [x20], #1
    mov w27, #-1
1:  ldrb w10, [x20]
    sub w11, w10, #'0'
    cmp w11, #9
    b.hi 2f
    add x20, x20, #1
    cmp w27, #0
    csel w27, wzr, w27, lt
    add w27, w27, w27, lsl #2
    add w27, w11, w27, lsl #1
    b 1b
2:  add x10, x28, w9, uxtw #4
    ldp x12, x11, [x10]
    cbz x11, bad_layout
    lsr w12, w12, #8
    cmp w12, #255
    b.eq 5f
    cbz w24, 5f
    cbz x21, 4f
3:  str xzr, [x21], #8
    subs w12, w12, #1
    b.ne 3b
4:  ret
5:  br x11
bad_layout:
    CSTR x0, "play: bad packet layout"
    b _rt_panic

; reads elements up to the end of a group, which stays at x20
seq:
    PUSH
1:  ldrb w9, [x20]
    cbz w9, 2f
    cmp w9, #')'
    b.eq 2f
    cmp w9, #']'
    b.eq 2f
    cmp w9, #'|'
    b.eq 2f
    cmp w9, #'}'
    b.eq 2f
    bl elem
    b 1b
2:  POP

.macro SCALAR name, fn, conv, dst, src
\name:
    PUSH
    mov x0, x19
    bl \fn
    \conv \dst, \src
    mov x22, x0
    OUT x0
    POP
.endm
SCALAR o_v, _nb_varint, sxtw, x0, w0
o_D: ; debug.rs value_subscription: number 0, the tick time, has no value and is refused
    PUSH
    mov x0, x19
    bl _nb_varint
    sxtw x22, w0
    OUT x22
    cbnz w0, 1f
    mov x0, x19
    CSTR x1, "this subscription has no value"
    bl _nb_fail
1:  POP
SCALAR o_V, _nb_varlong, mov, x0, x0
SCALAR o_b, _nb_u8, uxtb, w0, w0
SCALAR o_B, _nb_bool, uxtb, w0, w0
SCALAR o_c, _nb_u8, sxtb, x0, w0
SCALAR o_h, _nb_u16, sxth, x0, w0
SCALAR o_i, _nb_i32, sxtw, x0, w0
SCALAR o_l, _nb_i64, mov, x0, x0
SCALAR o_f, _nb_f32, fmov, w0, s0
SCALAR o_d, _nb_f64, fmov, x0, d0

o_S:
    PUSH
    sub sp, sp, #16
    mov w1, #32767
    cmp w27, #0
    csel w1, w27, w1, ge
    mov x0, x19
    mov x2, sp
    str xzr, [sp]
    bl _nb_str
    ldr x1, [sp]
    add sp, sp, #16
out2:
    cbz x21, 1f
    stp x0, x1, [x21], #16
1:  POP
o_I: ; find the bytes with a copy of the reader, then let the real one check them
    PUSH
    sub sp, sp, #RB_SIZE + 16
    ldp x9, x10, [x19]
    stp x9, x10, [sp]
    ldp x9, x10, [x19, #16]
    stp x9, x10, [sp, #16]
    str xzr, [sp, #RB_SIZE]
    mov x0, sp
    mov w1, #32767
    add x2, sp, #RB_SIZE
    bl _nb_str
    str x0, [sp, #RB_SIZE + 8]
    mov x0, x19
    ADR x1, ident_buf
    mov w2, #32800
    bl _nb_ident
    ADR x9, ident_buf               ; a namespace of two dots is none (identifier.rs from_parts)
    ldr w9, [x9]
    and w9, w9, #0xffffff
    MOV32 w10, 0x3a2e2e             ; "..:"
    cmp w9, w10
    b.ne 1f
    mov x0, x19
    CSTR x1, "bad namespace"
    bl _nb_fail
1:  ldp x1, x0, [sp, #RB_SIZE]
    add sp, sp, #RB_SIZE + 16
    b out2
o_N:
    PUSH
    stp x26, x25, [sp, #-16]!
    ldr x26, [x19, #RB_PTR]
    mov x0, x19
    mov x1, #0
    tbz w27, #31, 1f
    bl _nb_nbt_trusted
    b 2f
1:  bl _nb_nbt
2:  OUTSPAN x26
    ldp x26, x25, [sp], #16
    POP
o_P:
    PUSH
    sub sp, sp, #16
    mov x0, x19
    mov x1, sp
    stp xzr, xzr, [sp]
    bl _nb_pos
    cbz x21, 1f
    ldpsw x0, x1, [sp]
    ldrsw x2, [sp, #8]
    stp x0, x1, [x21], #16
    str x2, [x21], #8
1:  add sp, sp, #16
    POP
o_U:
    PUSH
    sub sp, sp, #16
    mov x0, x19
    mov x1, sp
    stp xzr, xzr, [sp]
    bl _nb_uuid
    ldp x0, x1, [sp], #16
    b out2
o_L:
    PUSH
    sub sp, sp, #32
    mov x0, x19
    mov x1, sp
    stp xzr, xzr, [sp]
    str xzr, [sp, #16]
    bl _nb_lpvec3
    cbz x21, 1f
    ldp x0, x1, [sp]
    ldr x2, [sp, #16]
    stp x0, x1, [x21], #16
    str x2, [x21], #8
1:  add sp, sp, #32
    POP
o_o:
    PUSH
    sub sp, sp, #16
    mov x0, x19
    mov x1, sp
    str xzr, [sp]
    bl _nb_optvarint
    ldrsw x1, [sp], #16
    cmp w0, #0
    csinv x0, x1, xzr, ne
    OUT x0
    POP
o_K:
    ADR x11, _nb_slot
    b slotbytes
o_T:
    ADR x11, _nb_template
slotbytes: ; decodes the stack to check it and lets it go; the bytes are the field
    PUSH
    sub sp, sp, #SK_SIZE
    stp x26, x25, [sp, #-16]!
    ldr x26, [x19, #RB_PTR]
    mov x0, x19
    add x1, sp, #16
    blr x11
    ldr x0, [sp, #16 + SK_COMP]
    bl _item_comp_release
    cmp w27, #1                     ; K1: not an empty stack
    b.ne 1f
    ldr w9, [sp, #16 + SK_COUNT]
    cmp w9, #0
    b.gt 1f
    bl fail_value
1:  OUTSPAN x26
    ldp x26, x25, [sp], #16
    add sp, sp, #SK_SIZE
    POP
o_R:
    PUSH
    sub sp, sp, #16
    mov x0, x19
    mov x1, sp
    str xzr, [sp]
    bl _nb_rest
    ldr x1, [sp], #16
    b out2
o_y:
    PUSH
    sub sp, sp, #16
    mov x0, x19
    MOV32 w1, 0x7fffffff
    cmp w27, #0
    csel w1, w27, w1, ge
    mov x2, sp
    str xzr, [sp]
    bl _nb_byte_array
    ldr x1, [sp], #16
    b out2
o_F:
    PUSH
    mov x0, x19
    mov w1, w27
    bl _nb_bytes
    OUT x0
    POP
o_A:
    PUSH
    sub sp, sp, #16
    mov x0, x19
    mov x1, sp
    str xzr, [sp]
    bl _nb_longs
    ldr x1, [sp], #16
    b out2
fail_value:
    mov x0, x19
    CSTR x1, "value out of range"
    b _nb_fail
o_set: ; ByteBufCodecs.holderSet: 0 and a tag name, or count + 1 and ids
    PUSH
    stp x26, x25, [sp, #-16]!
    mov x0, x19
    bl _nb_varint
    mov w26, w0
    sxtw x0, w0
    OUT x0
    tbz w26, #31, 1f
    bl fail_value
1:  ldr x25, [x19, #RB_PTR]
    cbnz w26, 2f
    str x21, [sp, #-16]!
    mov x21, #0
    bl o_I
    ldr x21, [sp], #16
    b 4f
2:  subs w26, w26, #1
    b.ls 4f
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 4f
    mov x0, x19
    bl _nb_varint
    b 2b
4:  OUTSPAN x25
    ldp x26, x25, [sp], #16
    POP
o_sig: ; MessageSignature.Packed
    PUSH
    mov x0, x19
    bl _nb_varint
    tbz w0, #31, 1f
    bl fail_value
1:  sub w9, w0, #1
    sxtw x9, w9
    OUT x9
    mov x1, x0
    mov x0, #0
    cbnz w1, 2f
    mov x0, x19
    mov w1, #256
    bl _nb_bytes
2:  OUT x0
    POP

; run(x0 layout): the elements of another layout, without fields
run:
    PUSH
    stp x20, x21, [sp, #-16]!
    stp x22, x23, [sp, #-16]!
    mov x20, x0
    mov x21, #0
    bl seq
    ldp x22, x23, [sp], #16
    ldp x20, x21, [sp], #16
    POP

o_Q:
    PUSH
    stp x26, x25, [sp, #-16]!
    mov x0, x19
    bl _nb_varint
    mov w26, w0
    sxtw x0, w0
    OUT x0
    ldr x25, [x19, #RB_PTR]
    CSTR x0, "S"
    cmn w26, #1
    b.eq 1f
    CSTR x0, "Sffff"
    cmn w26, #4
    b.eq 1f
    ADR x9, g
    ldr w9, [x9, #G_NPART]
    cmp w26, w9
    b.hs 3f
    ADR x9, part_prog
    ldr x0, [x9, w26, uxtw #3]
    cbz x0, 2f
1:  bl run
2:  OUTSPAN x25
    ldp x26, x25, [sp], #16
    POP
3:  bl fail_value
    b 2b

o_E: ; SynchedEntityData: index, serializer, value until 0xff. An unknown serializer ends the list there
    PUSH
    stp x26, x25, [sp, #-16]!
    sub sp, sp, #16
    ldr x26, [x19, #RB_PTR]
1:  ldr x9, [x19, #RB_PTR]
    str x9, [sp]
    mov x0, x19
    bl _nb_u8
    cmp w0, #255
    b.eq 2f
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 2f
    mov x0, x19
    bl _nb_varint
    cmp w0, #NSER
    b.hs 3f
    ADR x9, serializers
    ldr x0, [x9, w0, uxtw #3]
    bl run
    b 1b
3:  mov x0, x19
    add x1, sp, #8
    bl _nb_rest
2:  ldr x10, [sp]                   ; the fields end before the terminator
    sub x10, x10, x26
    cbz x21, 4f
    stp x26, x10, [x21], #16
4:  add sp, sp, #16
    ldp x26, x25, [sp], #16
    POP

o_equip: ; ClientboundSetEquipmentPacket: slot | 128 while more follow, stack
    PUSH
    stp x26, x25, [sp, #-16]!
    ldr x26, [x19, #RB_PTR]
1:  mov x0, x19
    bl _nb_u8
    mov w25, w0
    CSTR x0, "K"
    bl run
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 2f
    tbnz w25, #7, 1b
2:  OUTSPAN x26
    ldp x26, x25, [sp], #16
    POP

o_comps: ; a list of typed components (merchant.rs). netbuf.s reads components only inside a stack, so a
    ; stack is put around the bytes that are left and its reader tells how far it got
    PUSH
    stp x26, x25, [sp, #-16]!
    sub sp, sp, #WB_SIZE + RB_SIZE + SK_SIZE
    ldr x26, [x19, #RB_PTR]
    mov x0, x19
    bl _nb_list
    mov w25, w0
    mov x0, sp
    bl _nw_init
    mov x0, sp
    mov w1, #1
    bl _nw_u8                       ; count
    mov x0, sp
    mov w1, #1
    bl _nw_u8                       ; item
    mov x0, sp
    mov w1, w25
    bl _nw_varint
    mov x0, sp
    mov w1, #0
    bl _nw_u8                       ; nothing removed
    ldr x25, [sp, #WB_LEN]
    ldp x1, x2, [x19]
    sub x2, x2, x1
    mov x0, sp
    bl _nw_bytes
    add x0, sp, #WB_SIZE
    ldp x1, x2, [sp, #WB_BUF]
    bl _nb_init
    add x0, sp, #WB_SIZE
    add x1, sp, #WB_SIZE + RB_SIZE
    bl _nb_slot
    ldr x0, [sp, #WB_SIZE + RB_SIZE + SK_COMP]
    bl _item_comp_release
    ldr x9, [sp, #WB_SIZE + RB_ERR]
    cbz x9, 1f
    bl fail_value
    b 2f
1:  ldr x9, [sp, #WB_SIZE + RB_PTR]
    ldr x10, [sp, #WB_BUF]
    sub x9, x9, x10
    sub x1, x9, x25
    mov x0, x19
    bl _nb_bytes
2:  mov x0, sp
    bl _nw_free
    add sp, sp, #WB_SIZE + RB_SIZE + SK_SIZE
    OUTSPAN x26
    ldp x26, x25, [sp], #16
    POP

o_X: ; VecDelta: the last scalar holds on ground | steps << 1.
    ; Fields: steps, start at once, pointer, length of the steps, or for no steps dx, dy, dz
    PUSH
    stp x26, x25, [sp, #-16]!
    lsr w26, w22, #1
    mov x0, x26
    OUT x0
    mov x25, #0
    cbz w26, 2f
    mov x0, x19
    bl _nb_bool
    mov w25, w0
2:  OUT x25
    ldr x25, [x19, #RB_PTR]
    cbz w26, 4f
    ldr x9, [x19, #RB_END]
    sub x9, x9, x25
    mov x10, #7
    udiv x9, x9, x10
    cmp x26, x9
    b.ls 3f
    bl fail_value
3:  ldr x9, [x19, #RB_ERR]
    cbnz x9, 5f
    CSTR x0, "vhhh"
    bl run
    subs w26, w26, #1
    b.ne 3b
5:  OUTSPAN x25
    OUT xzr
    OUT xzr
    OUT xzr
    b 9f
4:  OUT xzr
    OUT xzr
    mov w26, #3
6:  mov x0, x19
    bl _nb_u16
    sxth x0, w0
    OUT x0
    subs w26, w26, #1
    b.ne 6b
9:  ldp x26, x25, [sp], #16
    POP

o_C: ; the command tree: node count, pointer, root index
    PUSH
    stp x26, x25, [sp, #-16]!
    sub sp, sp, #16
    mov x0, x19
    MOV32 w1, 262144
    bl _nb_count
    mov w26, w0
    str w0, [sp]
    OUT x0
    ldr x0, [x19, #RB_PTR]
    OUT x0
1:  cbz w26, 8f
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 8f
    sub w26, w26, #1
    mov x0, x19
    bl _nb_u8
    mov w25, w0
    CSTR x0, "[v]"
    bl run
    tbz w25, #3, 2f
    CSTR x0, "v"
    bl run
2:  ands w9, w25, #3
    b.eq 1b
    cmp w9, #3
    b.eq 7f
    CSTR x0, "S"
    bl run
    tbz w25, #1, 1b
    mov x0, x19                     ; an argument: its parser and the parser's properties
    bl _nb_varint
    ADR x9, g
    ldr w9, [x9, #G_NARG]
    cmp w0, w9
    b.hs 7f
    ADR x9, arg_prog
    ldr x0, [x9, w0, uxtw #3]
    cbz x0, 3f
    bl run
3:  tbz w25, #4, 1b
    mov x0, x19                     ; suggestion type, 4 is a literal list
    bl _nb_varint
    cmp w0, #4
    b.hi 7f
    b.ne 1b
    CSTR x0, "[S]"
    bl run
    b 1b
7:  bl fail_value
8:  mov x0, x19
    bl _nb_varint
    ldr w9, [sp]
    cmp w0, w9
    b.lo 9f
    str w0, [sp, #4]
    bl fail_value
    ldr w0, [sp, #4]
9:  OUT x0
    add sp, sp, #16
    ldp x26, x25, [sp], #16
    POP

o_group:
    PUSH
    bl seq
    add x20, x20, #1
    POP
; runs one element, as absent when w0 is 0
elem_if:
    PUSH
    str x24, [sp, #-16]!
    cmp w0, #0
    csinc w24, w24, wzr, ne
    bl elem
    ldr x24, [sp], #16
    POP
o_opt:
    PUSH
    mov w0, #0
    cbnz w24, 1f
    mov x0, x19
    bl _nb_bool
    uxtb w0, w0
1:  OUT x0
    bl elem_if
    POP
o_holder:
    PUSH
    mov w0, #1
    mov x9, #0
    cbnz w24, 1f
    mov x0, x19
    bl _nb_varint
    tbz w0, #31, 2f
    bl fail_value
2:  sub w9, w0, #1
    sxtw x9, w9
1:  OUT x9
    cmp w0, #0
    cset w0, eq
    bl elem_if
    POP
o_mark:
    mov x23, x22
    ret
o_and:
    PUSH
    tst w23, w27
    cset w0, ne
    bl elem_if
    POP
o_bit:
    PUSH
    lsr w0, w27, w23
    cmp w23, #31
    csel w0, w0, wzr, ls
    and w0, w0, #1
    bl elem_if
    POP
o_notbit:
    PUSH
    lsr w0, w27, w23
    cmp w23, #31
    csel w0, w0, wzr, ls
    and w0, w0, #1
    eor w0, w0, #1
    bl elem_if
    POP
o_switch: ; [x29]: 16 absent, 24 choice, 32 left to count
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x24, x22, [sp, #16]
    str x22, [sp, #32]
1:  ldr x9, [x29, #32]
    ldr x24, [x29, #16]
    cmp x9, #0                      ; this one?
    csinc w24, w24, wzr, eq
    sub x9, x9, #1
    str x9, [x29, #32]
    bl seq
    ldrb w9, [x20], #1
    cmp w9, #'|'
    b.eq 1b
    ldr x24, [x29, #16]
    cbnz w24, 2f
    ldp x9, x10, [x29, #24]
    tbnz x9, #63, 3f                ; a negative choice
    tbnz x10, #63, 2f               ; counted past it: it was among them
3:  bl fail_value
2:  ldp x29, x30, [sp], #48
    ret
o_sub: ; %x: SlotDisplay and RecipeDisplay, at most 32 deep
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldrb w9, [x20], #1
    mov x10, #0
    cbnz w24, 2f
    str w25, [sp, #16]
    ldr x10, [x19, #RB_PTR]
    str x10, [sp, #24]
    ADR x0, sub_r
    ADR x10, sub_s
    cmp w9, #'r'
    csel x0, x0, x10, eq
    cmp w25, #32
    b.hs 3f
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 1f
    add w25, w25, #1
    bl run
1:  ldr w25, [sp, #16]
    ldr x9, [sp, #24]
    OUTSPAN x9
    ldp x29, x30, [sp], #32
    ret
2:  OUT xzr
    OUT xzr
    ldp x29, x30, [sp], #32
    ret
3:  bl fail_value
    b 1b
o_list: ; [x29]: 16 x26, 24 remembered, 32 body, 40 fields, 48 last scalar, 56 absent, 64 start
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x26, x23, [sp, #16]
    stp x20, x21, [sp, #32]
    stp x22, x24, [sp, #48]
    str xzr, [sp, #64]
    mov w26, #0
    cbnz w24, 1f
    mov x0, x19
    mov w1, w27
    tbnz w27, #31, 2f
    bl _nb_count
    b 3f
2:  bl _nb_list
3:  mov w26, w0
    ldr x9, [x19, #RB_PTR]
    str x9, [x29, #64]
1:  mov w9, w26
    OUT x9
    str x21, [x29, #40]
    mov x21, #0
    cbnz w26, 5f
    mov w24, #1                     ; none: only pass over the layout
    bl seq
    b 7f
5:  ldr x20, [x29, #32]
    ldr x23, [x29, #24]
    bl seq
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 7f
    subs w26, w26, #1
    b.ne 5b
7:  add x20, x20, #1
    ldr x21, [x29, #40]
    ldp x22, x24, [x29, #48]
    cbz x21, 9f
    ldr x9, [x29, #64]
    mov x10, #0
    cbnz w24, 8f
    ldr x10, [x19, #RB_PTR]
    sub x10, x10, x9
8:  stp x9, x10, [x21], #16
9:  ldp x26, x23, [x29, #16]
    ldp x29, x30, [sp], #80
    ret

; ---------------------------------------------------------------- decoding
; decode(x0 RB*, x1 layout, x2 fields or 0, x3 remembered scalar) -> x0 how many fields
decode:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x26, x2
    mov x22, #0
    mov x23, x3
    mov w24, #0
    mov w25, #0
    ADR x28, ops
    bl seq
    ldrb w9, [x20]
    cmp w9, #']'                    ; or the elements of a list inside of a longer layout
    ccmp w9, #0, #4, ne
    b.ne bad_layout
    sub x0, x21, x26
    lsr x0, x0, #3
    LEAVE

; _play_decode(w0 packet id, const u8 *data, x2 len, u64 *fields) -> x0 = number of fields, or -1 for bytes
; that are not that packet (also when some are left over), or -2 for an id without a layout here
FN _play_decode
    ENTER RB_SIZE
    mov x22, x3
    cmp w0, #NPACKETS
    b.hs 8f
    ADR x9, packets
    add x9, x9, w0, uxtw #4
    ldr x21, [x9]
    cbz x21, 8f
    mov x0, sp
    bl _nb_init
    mov x0, sp
    mov x1, x21
    mov x2, x22
    mov x3, #0
    bl decode
    mov x23, x0
    mov x0, sp
    bl _nb_done
    cmp w0, #0
    csinv x0, x23, xzr, eq
    LEAVE
8:  mov x0, #-2
    LEAVE

; _play_layout(w0 packet id) -> cstr: its layout, or NULL. For tests and for listeners that read lists
FN _play_layout
    mov x9, #0
    cmp w0, #NPACKETS
    b.hs 1f
    ADR x9, packets
    add x9, x9, w0, uxtw #4
    ldr x9, [x9]
1:  mov x0, x9
    ret

; _play_sublayout(w0 which, w1 id) -> cstr or NULL: the layout of what a letter leaves as bytes. 0 the options
; of particle type w1 (Q), 1 the value of entity data serializer w1 (E), 2 the properties of argument parser
; w1 (C), 3 a recipe display (%r), 4 a slot display (%s). NULL: there is nothing to read, or no such id
FN _play_sublayout
    ADR x9, g
    ADR x10, part_prog
    ldr w11, [x9, #G_NPART]
    cbz w0, 1f
    ADR x10, serializers
    mov w11, #NSER
    cmp w0, #1
    b.eq 1f
    ADR x10, arg_prog
    ldr w11, [x9, #G_NARG]
    cmp w0, #2
    b.eq 1f
    ADR x10, sub_r
    ADR x9, sub_s
    cmp w0, #3
    csel x0, x10, x9, eq
    ret
1:  mov x0, #0
    cmp w1, w11
    b.hs 2f
    ldr x0, [x10, w1, uxtw #3]
2:  ret

; _play_each(cstr layout, const u8 *elements, x2 bytes, w3 count, fn(ctx, const u64 *fields, w2 index),
; x5 ctx, x6 remembered scalar) -> 0 or -1: reads the elements of a list field again, one by one
FN _play_each
    ENTER RB_SIZE + MAXF*8
    mov x19, x0
    mov w20, w3
    mov x21, x4
    mov x22, x5
    mov x23, x6
    mov w24, #0
    mov x0, sp
    bl _nb_init
1:  cmp w24, w20
    b.hs 2f
    mov x0, sp
    mov x1, x19
    add x2, sp, #RB_SIZE
    mov x3, x23
    bl decode
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 3f
    mov x0, x22
    add x1, sp, #RB_SIZE
    mov w2, w24
    blr x21
    add w24, w24, #1
    b 1b
2:  mov w0, #0
    LEAVE
3:  mov w0, #-1
    LEAVE

; _play_text(char *out, x1 cap, const u8 *nbt, x3 len) -> x0 length: a text field as plain UTF-8
FN _play_text
    ENTER RB_SIZE + NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x0, sp
    mov x1, x2
    mov x2, x3
    bl _nb_init
    strb wzr, [x19]
    mov x0, sp
    add x1, sp, #RB_SIZE
    bl _nb_nbt_trusted
    cbz w0, 9f
    mov x0, x19
    mov x1, x20
    add x2, sp, #RB_SIZE
    mov x3, #0
    mov w4, #0
    bl _nb_text
    LEAVE
9:  mov x0, #0
    LEAVE

; ================================================================ start
; _play_init(const PCB*): copies the callbacks and looks up the names. Once, after _pack_open
FN _play_init
    ENTER
    mov x19, x0
    ADR x0, cb
    mov x1, x19
    mov x2, #PCB_SIZE
    bl _memcpy
    ADR x9, op_list
    ADR x10, ops
1:  ldp x11, x12, [x9], #16
    cbz x11, 2f
    and w13, w11, #255
    add x13, x10, x13, lsl #4
    stp x11, x12, [x13]
    b 1b
2:  ADR x20, g
    ldr w9, [x20, #G_READY]
    cbnz w9, 3f
    ADR x0, sw
    bl _nw_init
    ADR x0, bundle
    bl _nw_init
3:  mov w9, #1
    str w9, [x20, #G_READY]
    CSTR x21, "minecraft:particle_type"
    ADR x22, part_names
    ADR x23, part_prog
    mov w24, #512
    bl names
    str w0, [x20, #G_NPART]
    CSTR x21, "minecraft:command_argument_type"
    ADR x22, arg_names
    ADR x23, arg_prog
    mov w24, #256
    bl names
    str w0, [x20, #G_NARG]
    CSTR x0, "minecraft:player"
    bl _ent_find
    str w0, [x20, #G_PLAYER]
    CSTR x0, "minecraft:shulker"
    bl _ent_find
    str w0, [x20, #G_SHULKER]
    CSTR x0, "minecraft:experience_orb"
    bl _ent_find
    str w0, [x20, #G_ORB]
    str xzr, [sp, #-16]!
    mov w0, #SEC_ENTTYPES
    mov x1, sp
    bl _pack_sec
    ldr x1, [sp], #16
    str x0, [x20, #G_ETS]
    lsr x1, x1, #6                  ; ET_SIZE
    str w1, [x20, #G_NTYPES]
    ; chunk callbacks: ours in front of the game's
    ldr x1, [x19, #PCB_CWC]
    ADR x0, cwc
    mov x2, #CWC_SIZE
    cbz x1, 4f
    bl _memcpy
4:  ADR x0, cwc
    ADR x9, on_begin
    str x9, [x0, #CWC_BEGIN]
    ADR x9, on_end
    str x9, [x0, #CWC_END]
    ADR x9, on_block
    str x9, [x0, #CWC_BLOCK]
    bl _rt_time_ns
    str x0, [x20, #G_SALT]
    bl _play_reset
    LEAVE
; x21 = registry, x22 = {name, layout}[], x23 = table by id, w24 = its size -> w0 how many ids there are
names:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
1:  ldp x1, x9, [x22], #16
    cbz x1, 2f
    str x9, [sp, #16]
    mov x0, x21
    bl _reg_find
    cmp w0, w24
    b.hs 1b
    ldr x9, [sp, #16]
    str x9, [x23, w0, uxtw #3]
    b 1b
2:  mov w22, #0
3:  mov x0, x21                     ; the registry's size
    mov w1, w22
    bl _reg_name
    cbz x0, 4f
    add w22, w22, #1
    cmp w22, w24
    b.lo 3b
4:  mov w0, w22
    ldp x29, x30, [sp], #32
    ret

; _play_reset(): forgets the world, for a new connection
FN _play_reset
    ENTER
    bl forget_world
    ADR x19, infos
    mov w20, #1024
1:  ldr x21, [x19]
    str xzr, [x19], #8
2:  cbz x21, 3f
    ldr x22, [x21, #PI_NEXT]
    mov x0, x21
    bl free_info
    mov x21, x22
    b 2b
3:  subs w20, w20, #1
    b.ne 1b
    ADR x0, _play_me
    mov x1, #PM_SIZE
    bl _bzero
    ADR x20, g
    stp xzr, xzr, [x20, #G_LPOS]
    str xzr, [x20, #G_LPOS+16]
    str xzr, [x20, #G_INBUNDLE]
    stp wzr, wzr, [x20, #G_NINFO]
    stp wzr, wzr, [x20, #G_CHATINDEX]
    str wzr, [x20, #G_CLOSED]
    stp xzr, xzr, [x20, #G_NPACKETS]
    str xzr, [x20, #G_LOADT]
    ADR x19, _play_me
    mov w9, #-1
    str w9, [x19, #PM_VEHICLE]
    str w9, [x19, #PM_PREVMODE]
    fmov s0, #20.0
    str s0, [x19, #PM_TICKRATE]
    MOV32 w9, 0x3fcf5c29            ; 1.62
    str w9, [x19, #PM_EYE]
    ADR x0, bundle
    bl _nw_reset
    ADR x0, batch                   ; the average belongs to one connection
    bl _cw_batch_init
    LEAVE
free_info:
    PUSH
    str x0, [sp, #-16]!
    mov x9, x0
    ldr x0, [x9, #PI_DISP]
    bl _rt_free
    ldr x9, [sp]
    ldr x0, [x9, #PI_PROPS]
    bl _rt_free
    ldr x0, [sp], #16
    bl _rt_free
    POP

; removes every remote entity and prediction
forget_world:
    ENTER
    ADR x19, ents
    mov w20, #1024
1:  ldr x9, [x19]
    cbz x9, 2f
    ldr w0, [x9, #RE_ID]
    bl drop_ent
    b 1b
2:  add x19, x19, #8
    subs w20, w20, #1
    b.ne 1b
    ADR x9, g
    str wzr, [x9, #G_NPRED]
    str wzr, [x9, #G_DIGHAVE]
    str wzr, [x9, #G_DIGRUN]
    str wzr, [x9, #G_DIGDELAY]
    LEAVE

; ================================================================ callbacks
; CALL PCB_x: calls the game with x0 = ctx if it listens. x1.. are set. Clobbers x9
.macro CALL which
    ADR x9, cb
    ldr x0, [x9]
    ldr x9, [x9, #\which]
    cbz x9, 78f
    blr x9
78:
.endm
; say(w1 PT_*, x2 nbt, x3 len)
say:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ADR x0, textbuf
    mov x1, #TEXTCAP
    .comm _play_coded, 8, 3         ; chatlink.s: as _play_text, with codes for colors and styles; or 0
    ADR x9, _play_coded
    ldr x9, [x9]
    ADR x10, _play_text
    cmp x9, #0
    csel x9, x10, x9, eq
    blr x9
    mov x3, x0
    ldr x1, [sp, #16]
    ADR x2, textbuf
    CALL PCB_TEXT
    ldp x29, x30, [sp], #32
    ret
; state(w1 PS_*, x2 value)
state:
    PUSH
    CALL PCB_STATE
    POP

; ================================================================ the receive loop (net.rs)
; _play_poll(w0 most packets) -> packets handled, or -1 when the connection is over. A bundle is applied
; as a whole once its end is there
FN _play_poll
    ENTER 32
    mov w19, w0
    mov w20, #0
    ADR x21, g
    bl _rt_time_ns
    mov x1, x0
    ADR x0, batch
    bl _cw_batch_poll_start
1:  cmp w20, w19
    b.hs 5f
    ldr w9, [x21, #G_CLOSED]
    cbnz w9, 9f
    add x0, sp, #0
    add x1, sp, #8
    add x2, sp, #16
    bl _net_poll
    cbz w0, 8f
    add w20, w20, #1
    ldr w0, [sp]
    ldp x1, x2, [sp, #8]
    bl _play_packet
    cmn w0, #2
    b.eq 9f
    b 1b
8:  bl _net_state
    cmp w0, #5                      ; closed, and everything was read
    b.ne 5f
    bl _net_error
    bl hang_up
9:  mov w20, #-1
5:  bl _rt_time_ns
    mov x1, x0
    ADR x0, batch
    bl _cw_batch_poll_end
    mov w0, w20
    LEAVE

; _play_packet(w0 id, const u8 *data, x2 len) -> 0 applied, 1 ignored (unknown id), -1 refused (bad
; bytes: nothing was applied), -2 the connection is over. What _play_poll does per packet
FN _play_packet
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    ADR x22, g
    lsr w9, w19, #16
    cbnz w9, 9f
    ldr w9, [x22, #G_INBUNDLE]
    cbz w19, 5f                     ; the delimiter opens and closes a bundle
    cbnz w9, 3f
    bl apply
    LEAVE
3:  cmp w19, #121                   ; no configuration inside a bundle
    b.eq 8f
    ldr w9, [x22, #G_NBUNDLE]
    cmp w9, #4096
    b.hs 8f
    add w9, w9, #1
    str w9, [x22, #G_NBUNDLE]
    ADR x0, bundle
    mov w1, w19
    bl _nw_i32
    ADR x0, bundle
    mov w1, w21
    bl _nw_i32
    ADR x0, bundle
    mov x1, x20
    mov x2, x21
    bl _nw_bytes
    mov w0, #0
    LEAVE
5:  cbnz x21, 7f
    cbnz w9, 6f
    mov w9, #1
    stp w9, wzr, [x22, #G_INBUNDLE]
    ADR x0, bundle
    bl _nw_reset
    mov w0, #0
    LEAVE
6:  stp wzr, wzr, [x22, #G_INBUNDLE]
    ADR x9, bundle
    ldp x20, x21, [x9]
    add x21, x20, x21
61: cmp x20, x21
    b.hs 62f
    ldp w0, w2, [x20], #8
    rev w0, w0
    rev w2, w2
    mov x1, x20
    add x20, x20, w2, uxtw
    bl apply
    cmn w0, #2
    b.ne 61b
    LEAVE
62: mov w0, #0
    LEAVE
7:  mov w0, #-1
    LEAVE
8:  CSTR x0, "bad bundle"
    bl hang_up
    mov w0, #-2
    LEAVE
9:  ; events of net.s
    str xzr, [x22, #G_INBUNDLE]
    tbz w19, #0, 91f
    bl configure
    mov w0, #0
    LEAVE
91: mov w1, #PS_REGISTRIES
    mov x2, #0
    bl state
    mov w0, #0
    LEAVE

; hang_up(x0 reason): ends the connection from this side
hang_up:
    ENTER
    mov x19, x0
    bl _strlen
    mov x3, x0
    mov x2, x19
    mov w1, #PT_DISCONNECT
    CALL PCB_TEXT
    ADR x9, g
    mov w10, #1
    str w10, [x9, #G_CLOSED]
    mov w1, #PS_CLOSED
    mov x2, #0
    bl state
    LEAVE

; apply(w0 id, x1 data, x2 len) -> as _play_packet
apply:
    ENTER MAXF*8
    mov w19, w0
    mov x20, x1
    mov x21, x2
    ADR x22, g
    cmp w19, #NPACKETS
    b.hs 6f
    mov x3, sp
    bl _play_decode
    cmn x0, #1
    b.eq 7f
    tbnz x0, #63, 3f
    ADR x9, packets
    add x9, x9, w19, uxtw #4
    ldr x9, [x9, #8]
    cbz x9, 2f
    cmp w19, #128                   ; TakeItem: the listener first
    b.ne 11f
    mov x23, x9
    bl listen
    mov x0, sp
    blr x23
    b 1f
11: mov x0, sp
    blr x9
    ldr w9, [x22, #G_CLOSED]
    cbnz w9, 8f
2:  bl listen
1:  ldr x9, [x22, #G_NPACKETS]
    add x9, x9, #1
    str x9, [x22, #G_NPACKETS]
    mov w0, #0
    LEAVE
3:  ; the chunk packets. The game's ctx and sizes are read each time: biomes come with the configuration, the
    ; height and most likely the ctx with the world
    ADR x0, cwc
    ADR x9, cb
    ldr x9, [x9, #PCB_CWC]
    cbz x9, 30f
    ldr x10, [x9]                   ; CWC_CTX
    str x10, [x0]
    ldr x10, [x9, #CWC_NSTATES]
    ldr w11, [x9, #CWC_NSECT]
    str x10, [x0, #CWC_NSTATES]
    str w11, [x0, #CWC_NSECT]
30:
    mov x1, x20
    mov x2, x21
    cmp w19, #9
    b.eq 31f
    cmp w19, #14
    b.eq 32f
    cmp w19, #39
    b.eq 33f
    cmp w19, #47
    b.eq 34f
    cmp w19, #50
    b.eq 35f
    bl _cw_section_blocks
    b 4f
31: bl _cw_block
    b 4f
32: bl _cw_biomes
    b 4f
33: bl _cw_forget
    b 4f
34: bl _cw_chunk
    b 4f
35: bl _cw_light
4:  cbz w0, 1b
7:  ldr x9, [x22, #G_NBAD]
    add x9, x9, #1
    str x9, [x22, #G_NBAD]
    cmp w19, #25                    ; a bad custom payload ends the connection, others are left out
    b.eq 9f
    mov w0, #-1
    LEAVE
6:  mov w0, #1
    LEAVE
9:  CSTR x0, "bad custom payload"
    bl hang_up
8:  mov w0, #-2
    LEAVE
; w19 = id, fields at x29 - MAXF*8: the game's own listener
listen:
    PUSH
    ADR x9, cb
    ldp x0, x10, [x9]
    ldr x9, [x9, #PCB_ON]
    cbz x9, 1f
    ldr x9, [x9, w19, uxtw #3]
    cbz x9, 1f
    ldr x1, [x29]                   ; apply's frame
    sub x1, x1, #MAXF*8
    mov w2, w19
    blr x9
1:  POP

; ================================================================ sending
; the packet being written is x0 = sw after SEND_BEGIN; SEND_END id sends it
.macro SEND_BEGIN
    ADR x0, sw
    bl _nw_reset
.endm
.macro W fn, reg, v
    ADR x0, sw
.ifnb \reg
    mov \reg, \v
.endif
    bl _nw_\fn
.endm
.macro WF v                         ; f32
    fmov s0, \v
    ADR x0, sw
    bl _nw_f32
.endm
.macro WD v                         ; f64
    fmov d0, \v
    ADR x0, sw
    bl _nw_f64
.endm
.macro SEND_END id
    mov w0, #\id
    bl send_sw
.endm
send_sw:
    ADR x9, sw
    ldp x1, x2, [x9]
    b _net_send
; one VarInt / one i64 in a packet of its own: w0 = id
send_varint: ; (w0 id, w1 value)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    SEND_BEGIN
    ldr x1, [sp, #24]
    W varint
    ldr x0, [sp, #16]
    bl send_sw
    ldp x29, x30, [sp], #32
    ret
send_empty: ; (w0 id)
    ADR x1, sw
    mov x2, #0
    ldr x1, [x1]
    b _net_send

; ================================================================ connection packets
h_keepalive:
    PUSH
    ldr x9, [x0]
    str x9, [sp, #-16]!
    SEND_BEGIN
    ldr x1, [sp], #16
    W i64
    SEND_END 28
    POP
h_ping:
    PUSH
    ldr x9, [x0]
    str x9, [sp, #-16]!
    SEND_BEGIN
    ldr x1, [sp], #16
    W i32
    SEND_END 45
    POP
h_batch_start:
    PUSH
    bl _rt_time_ns
    mov x1, x0
    ADR x0, batch
    bl _cw_batch_start
    POP
h_batch_end:
    PUSH
    ldr x9, [x0]
    str x9, [sp, #-16]!
    bl _rt_time_ns
    mov x2, x0
    ldr x1, [sp]
    ADR x0, batch
    bl _cw_batch_finish
    str s0, [sp]
    SEND_BEGIN
    ldr s0, [sp], #16
    ADR x0, sw
    bl _nw_f32
    SEND_END 11
    POP
h_disconnect:
    PUSH
    ldp x2, x3, [x0]
    mov w1, #PT_DISCONNECT
    bl say
over:
    ADR x9, g
    mov w10, #1
    str w10, [x9, #G_CLOSED]
    mov w1, #PS_CLOSED
    mov x2, #0
    bl state
    POP
h_transfer: ; the address is for the listener, which connects anew (cookies are kept)
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    ADR x9, cb
    ldr x0, [x9]
    ldr x9, [x9, #PCB_ON]
    cbz x9, over
    ldr x9, [x9, #133*8]
    cbz x9, over
    mov w2, #133
    blr x9
    b over
h_configure: ; back to configuration: acknowledge, no play packet until the next login. net.s does this
    ; itself and sends its event 0x10001 instead of the packet, which starts at `configure`
    PUSH
    mov w0, #16
    bl send_empty
    b 1f
configure:
    PUSH
1:  bl forget_world
    ADR x9, _play_me
    ldr w10, [x9, #PM_FLAGS]
    mov w11, #PMF_WORLD | PMF_LOADED | PMF_CHUNKS | PMF_OWNCHUNK
    bic w10, w10, w11
    str w10, [x9, #PM_FLAGS]
    mov w1, #PS_CONFIGURE
    mov x2, #0
    bl state
    POP
; cookies: at most 256 (client/net.rs)
find_cookie: ; (x0 name, x1 len) -> x0 entry or 0
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x9, cookies
    ldr x21, [x9]
1:  cbz x21, 2f
    ldr x9, [x21, #16]
    cmp x9, x20
    b.ne 3f
    ldr x0, [x21, #8]
    mov x1, x19
    mov x2, x20
    bl _memcmp
    cbz w0, 2f
3:  ldr x21, [x21]
    b 1b
2:  mov x0, x21
    LEAVE
h_store_cookie: ; {next, name, name len, bytes, len}
    ENTER
    mov x19, x0
    ldp x0, x1, [x19]
    bl find_cookie
    mov x20, x0
    cbnz x20, 1f
    ADR x22, g
    ldr w9, [x22, #G_NCOOKIE]
    cmp w9, #256
    b.hs 9f
    add w9, w9, #1
    str w9, [x22, #G_NCOOKIE]
    mov x0, #48
    bl _rt_alloc
    mov x20, x0
    ADR x9, cookies
    ldr x10, [x9]
    str x10, [x20]
    str x20, [x9]
    ldp x1, x2, [x19]
    str x2, [x20, #16]
    bl dup
    str x0, [x20, #8]
1:  ldr x0, [x20, #24]
    bl _rt_free
    ldp x1, x2, [x19, #16]
    str x2, [x20, #32]
    bl dup
    str x0, [x20, #24]
9:  LEAVE
dup: ; (x1 bytes, x2 len) -> x0 a copy with a NUL behind it
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    add x0, x2, #1
    bl _rt_alloc
    ldp x1, x2, [sp, #16]
    bl _memcpy
    ldp x29, x30, [sp], #32
    ret
h_cookie:
    ENTER
    mov x19, x0
    ldp x0, x1, [x19]
    bl find_cookie
    mov x20, x0
    SEND_BEGIN
    ldp x1, x2, [x19]
    W byte_array
    cmp x20, #0
    cset w1, ne
    W bool
    cbz x20, 1f
    ldp x1, x2, [x20, #24]
    W byte_array
1:  SEND_END 21
    LEAVE
h_respack: ; resource packs are not loaded: say so (ServerboundResourcePack: 1 declined)
    ENTER
    mov x19, x0
    SEND_BEGIN
    mov x1, x19
    W uuid
    W varint, w1, #1
    SEND_END 50
    LEAVE

h_tags: ; new tags of the server's registries: apply's x20, x21 are the packet's bytes
    mov x0, x20
    mov x1, x21
    b _net_tags_apply

; ================================================================ the world
; apply_packet.rs AwardStats
h_stats: ; [v type, v what, v count]
    ldr w3, [x0]
    ldp x1, x2, [x0, #8]
    ADR x0, p_vvv
    ADR x4, Lstat
    mov x6, #0
    b _play_each
Lstat:
    ldr w0, [x1]
    ldr w2, [x1, #16]
    ldr w1, [x1, #8]
    tbnz w0, #31, 1f
Lstat_fn:
    ADR x9, _play_stat_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret
h_login:
    ENTER
    mov x19, x0
    mov w0, #-1
    bl Lstat_fn
    ADR x20, _play_me
    ADR x21, g
    ldr w9, [x19]
    str w9, [x20, #PM_ID]
    str w9, [x20, #PM_CAMERA]
    ldr w10, [x19, #1*8]
    ldr w11, [x19, #8*8]
    orr w10, w10, w11, lsl #1
    ldr w11, [x19, #9*8]
    orr w10, w10, w11, lsl #2
    cbnz w11, 1f
    orr w10, w10, #PMF_NORESPAWN
1:  ldr w11, [x19, #10*8]
    orr w10, w10, w11, lsl #3
    str w10, [x20, #PM_FLAGS]
    ldr w9, [x19, #5*8]
    str w9, [x20, #PM_MAXPL]
    ldr w9, [x19, #6*8]
    str w9, [x20, #PM_RADIUS]
    ldr w9, [x19, #7*8]
    str w9, [x20, #PM_SIMDIST]
    ADR x9, _play_dims
    str wzr, [x9, #4]
    str wzr, [x20, #PM_ABIL]
    str wzr, [x20, #PM_SEL]
    str wzr, [x20, #PM_SEQ]
    str wzr, [x20, #PM_TELESEQ]
    str wzr, [x20, #PM_MENU]
    str wzr, [x20, #PM_ISTATE]
    str wzr, [x21, #G_SENTSEL]
    stp wzr, wzr, [x21, #G_CHATINDEX]
    str wzr, [x21, #G_LINPUT]
    str wzr, [x21, #G_LSPRINT]
    str wzr, [x21, #G_LFLYING]
    str wzr, [x21, #G_LGLIDE]
    bl clear_effects
    add x0, x19, #11*8
    mov w1, #0
    bl enter
    LEAVE

DIMKEY_FN
; enter(x0 SpawnInfo fields, w1 why): v type, I name, v mode, o previous, B flat, ?(I P) the last death, v cooldown, v sea
enter:
    ENTER
    mov x19, x0
    mov w22, w1
    ADR x23, _play_dims             ; for the compasses
    ldp x0, x1, [x19, #1*8]
    bl dimkey
    str w0, [x23]
    mov w0, #0
    ldr w9, [x19, #6*8]
    cbz w9, 1f
    ldp x0, x1, [x19, #7*8]
    bl dimkey
    ldr w9, [x19, #9*8]
    ldr w10, [x19, #10*8]
    ldr w11, [x19, #11*8]
    stp w9, w10, [x23, #12]
    str w11, [x23, #20]
1:  str w0, [x23, #8]
    ADR x20, _play_me
    ADR x21, g
    ldr w9, [x19, #3*8]
    str w9, [x20, #PM_MODE]
    ldr w9, [x19, #4*8]
    str w9, [x20, #PM_PREVMODE]
    ldr w9, [x19, #13*8]
    str w9, [x20, #PM_SEALEVEL]
    mov w9, #-1
    str w9, [x20, #PM_VEHICLE]
    str wzr, [x20, #PM_DEADTICKS]
    stp xzr, xzr, [x20, #PM_VEL]
    str xzr, [x20, #PM_VEL+16]
    cmp w22, #2
    b.eq 2f
    bl forget_world                 ; another world: nothing of the old one stays
    str xzr, [x20, #PM_CCX]
    str wzr, [x20, #PM_SEQ]
    str wzr, [x20, #PM_TELESEQ]
    str xzr, [x20, #PM_RAIN]
2:  str wzr, [x21, #G_NPRED]
    str wzr, [x21, #G_DIGRUN]
    str wzr, [x21, #G_DIGHAVE]
    ; what was last sent starts at zero again (PositionSender)
    stp xzr, xzr, [x21, #G_LPOS]
    str xzr, [x21, #G_LPOS+16]
    str xzr, [x21, #G_LYAW]
    str wzr, [x21, #G_LGROUND]
    str wzr, [x21, #G_REMIND]
    ldr w9, [x20, #PM_FLAGS]
    mov w10, #PMF_LOADED | PMF_CHUNKS | PMF_DEAD
    cmp w22, #2
    b.eq 3f
    orr w10, w10, #PMF_OWNCHUNK
3:  bic w9, w9, w10
    orr w9, w9, #PMF_WORLD
    str w9, [x20, #PM_FLAGS]
    bl _rt_time_ns
    str x0, [x21, #G_LOADT]
    ADR x0, dimname
    mov x1, #512
    ldp x2, x3, [x19, #1*8]
    bl _nb_utf8
    ADR x1, dimname
    ldr w2, [x19]
    mov w3, w22
    ADR x9, cb
    ldr x0, [x9]
    ldr x9, [x9, #PCB_ENTER]
    cbz x9, 4f
    blr x9
    str x0, [x20, #PM_LVL]
4:  mov w1, #PS_MODE
    ldrsw x2, [x20, #PM_MODE]
    bl state
    LEAVE

clear_effects:
    ADR x9, cb
    ldr x9, [x9, #PCB_VT]
    cbz x9, 1f
    str wzr, [x9, #VT_NEFF]
1:  ret

h_respawn: ; SpawnInfo, keep: 1 attributes, 2 entity data
    ENTER 512
    mov x19, x0
    ADR x20, _play_me
    ADR x21, g
    ldr w1, [x20, #PM_MENU]
    cbz w1, 1f
    bl _play_close
1:  bl clear_effects
    ldr w9, [x19, #14*8]
    tbnz w9, #1, 2f
    str wzr, [x21, #G_LINPUT]
    str wzr, [x21, #G_LSPRINT]
    ADR x9, cb
    ldr x9, [x9, #PCB_VT]
    cbz x9, 2f
    str wzr, [x9, #VT_SCORE]
    mov w10, #300                   ; a new player: full of air, neither burning nor frozen
    str w10, [x9, #VT_AIR]
    str wzr, [x9, #VT_FIRE]
    str wzr, [x9, #VT_FROZEN]
2:  ldr w9, [x20, #PM_ID]
    str w9, [x20, #PM_CAMERA]
    ; the same world when the name is the same
    mov x0, sp
    mov x1, #512
    ldp x2, x3, [x19, #1*8]
    bl _nb_utf8
    mov x0, sp
    ADR x1, dimname
    bl _strcmp
    cmp w0, #0
    mov w1, #1
    cinc w1, w1, eq
    mov x0, x19
    bl enter
    ADR x9, cb
    ldr x9, [x9, #PCB_VT]
    cbz x9, 3f
    fmov s0, #20.0
    mov w10, #20
    fmov s1, #5.0
    str s0, [x9, #VT_HEALTH]
    str w10, [x9, #VT_FOOD]
    str s1, [x9, #VT_SAT]
    str wzr, [x9, #VT_DEATHTIME]
    str wzr, [x9, #VT_HURTTIME]
3:  LEAVE

h_difficulty:
    ldr w9, [x0]
    ADR x10, _play_me
    str w9, [x10, #PM_DIFF]
    ldr w9, [x0, #8]
    str w9, [x10, #PM_DIFFLOCK]
    ret
h_center:
    ldr w9, [x0]
    ldr w11, [x0, #8]
    ADR x10, _play_me
    stp w9, w11, [x10, #PM_CCX]
    ret
h_radius:
    ldr w9, [x0]
    ADR x10, _play_me
    str w9, [x10, #PM_RADIUS]
    ret
h_simdist:
    ldr w9, [x0]
    ADR x10, _play_me
    str w9, [x10, #PM_SIMDIST]
    ret
h_spawnpos: ; I name, P, f yaw, f pitch
    ADR x10, _play_me
    ldr w9, [x0, #16]
    str w9, [x10, #PM_SPAWN]
    ldr w9, [x0, #24]
    str w9, [x10, #PM_SPAWN+4]
    ldr w9, [x0, #32]
    str w9, [x10, #PM_SPAWN+8]
    ldr w9, [x0, #40]
    str w9, [x10, #PM_SPYAW]
    ldr w9, [x0, #48]
    str w9, [x10, #PM_SPPITCH]
    mov x15, x30
    ldp x0, x1, [x0]
    bl dimkey
    ADR x9, _play_dims
    str w0, [x9, #4]
    ret x15
h_time: ; game time, clocks
    ENTER
    ADR x20, _play_me
    ldr x9, [x0]
    str x9, [x20, #PM_TIME]
    ldr w3, [x0, #8]
    cbz w3, 1f
    mov w3, #1                      ; the first clock is the world's own
    ldp x1, x2, [x0, #16]
    ADR x0, p_clock
    ADR x4, first_clock
    mov x5, x20
    mov x6, #0
    bl _play_each
1:  ldr x9, [x20, #PM_LVL]
    cbz x9, 2f
    ldp x10, x11, [x20, #PM_TIME]
    stp x10, x11, [x9, #LVL_TIME]
2:  LEAVE
first_clock:
    ldr x9, [x1, #8]
    str x9, [x0, #PM_DAYTIME]
    ret
h_ticking:
    ldr w9, [x0]
    ldr w11, [x0, #8]
    ADR x10, _play_me
    str w9, [x10, #PM_TICKRATE]
    str w11, [x10, #PM_FROZEN]
    ret

h_game_event: ; remote/level_state.rs: 1, 2 rain; 3 mode; 4 the End poem; 6, 9 sounds; 7, 8 levels; 11 respawn; 12 crafting; 13 chunks
    ENTER
    mov x19, x0
    ldr w9, [x19]
    ldr s8, [x19, #8]
    ADR x20, _play_me
    cmp w9, #1
    b.eq 1f
    cmp w9, #2
    b.eq 2f
    cmp w9, #3
    b.eq 3f
    cmp w9, #4
    b.eq 4f
    cmp w9, #6
    b.eq 6f
    cmp w9, #9
    b.eq 6f
    cmp w9, #7
    b.eq 7f
    cmp w9, #8
    b.eq 8f
    cmp w9, #11
    b.eq 11f
    cmp w9, #12
    b.eq 12f
    cmp w9, #13
    b.eq 13f
    LEAVE
4:  bl _win_remote                  ; WIN_GAME: the End poem, and PERFORM_RESPAWN behind it
    LEAVE
1:  str wzr, [x20, #PM_RAIN]
    b weather
2:  fmov s0, #1.0
    str s0, [x20, #PM_RAIN]
    b weather
6:  mov w0, w9                       ; an arrow of theirs hurt a player; a puffer fish stung them: enchfx.s
    bl _server_sound
    LEAVE
7:  bl clamp01
    str s0, [x20, #PM_RAIN]
    b weather
8:  bl clamp01
    str s0, [x20, #PM_THUNDER]
weather:
    ldr x9, [x20, #PM_LVL]
    cbz x9, 9f
    ldr x10, [x20, #PM_RAIN]
    str x10, [x9, #LVL_RAIN]
9:  LEAVE
3:  fcvtms w9, s8
    ldr w10, [x20, #PM_MODE]
    cmp w9, w10
    b.eq 31f
    str w10, [x20, #PM_PREVMODE]
31: str w9, [x20, #PM_MODE]
    mov w1, #PS_MODE
    sxtw x2, w9
    bl state
    LEAVE
11: mov w10, #PMF_NORESPAWN
    fcmp s8, #0.0
    b setflag
12: mov w10, #PMF_LIMITED
    fcmp s8, #0.0
setflag:
    ldr w9, [x20, #PM_FLAGS]
    bic w9, w9, w10
    csel w10, wzr, w10, eq
    orr w9, w9, w10
    str w9, [x20, #PM_FLAGS]
    LEAVE
13: ldr w9, [x20, #PM_FLAGS]
    orr w9, w9, #PMF_CHUNKS
    str w9, [x20, #PM_FLAGS]
    LEAVE
clamp01:
    movi d0, #0
    fmaxnm s0, s8, s0
    fmov s1, #1.0
    fminnm s0, s0, s1
    ret

; ---------------------------------------------------------------- chunks and single blocks
; in range: max(radius, 2) + 3 around the centre (remote_chunks.rs, vanilla's storage range)
on_begin: ; (ctx, cx, cz, w3 what) -> 0 to take it
    ADR x9, _play_me
    ldr w10, [x9, #PM_RADIUS]
    mov w11, #2
    cmp w10, w11
    csel w10, w10, w11, gt
    add w10, w10, #3
    ldp w11, w12, [x9, #PM_CCX]
    subs w11, w11, w1
    cneg w11, w11, mi
    subs w12, w12, w2
    cneg w12, w12, mi
    cmp w11, w10
    ccmp w12, w10, #0, ls
    b.hi 1f
    ADR x9, cb
    ldr x9, [x9, #PCB_CWC]
    cbz x9, 1f
    ldr x9, [x9, #CWC_BEGIN]
    mov w10, w0
    cbz x9, 2f
    br x9
2:  mov w0, #0
    ret
1:  mov w0, #1
    ret
on_end: ; (ctx, cx, cz, w3 what)
    cbnz w3, 1f
    ADR x9, _play_me
    ldr d0, [x9, #PM_POS]
    ldr d1, [x9, #PM_POS+16]
    fcvtms w10, d0
    fcvtms w11, d1
    asr w10, w10, #4
    asr w11, w11, #4
    cmp w1, w10
    ccmp w2, w11, #0, eq
    b.ne 1f
    ldr w10, [x9, #PM_FLAGS]
    orr w10, w10, #PMF_OWNCHUNK
    str w10, [x9, #PM_FLAGS]
1:  ADR x9, cb
    ldr x9, [x9, #PCB_CWC]
    cbz x9, 2f
    ldr x9, [x9, #CWC_END]
    cbz x9, 2f
    br x9
2:  ret
on_block: ; (ctx, x, y, z, state): a predicted block only learns what the server has (prediction.rs)
    ADR x9, g
    ldr w10, [x9, #G_NPRED]
    ADR x11, preds
1:  cbz w10, 2f
    ldp w12, w13, [x11]
    ldr w14, [x11, #8]
    cmp w12, w1
    ccmp w13, w2, #0, eq
    ccmp w14, w3, #0, eq
    b.eq 3f
    add x11, x11, #PD_SIZE
    sub w10, w10, #1
    b 1b
3:  str w4, [x11, #PD_STATE]
    ret
2:  mov w5, #0
    ADR x9, cb
    ldr x0, [x9]
    ldr x9, [x9, #PCB_SET]
    cbz x9, 4f
    br x9
4:  ret

; next_seq() -> w0
next_seq:
    ADR x9, _play_me
    ldr w0, [x9, #PM_SEQ]
    add w0, w0, #1
    str w0, [x9, #PM_SEQ]
    ret

; _play_predict(w0 x, w1 y, w2 z, w3 new state): changes a block ahead of the server, under the current
; sequence number. The server's state comes back with its acknowledgement if it differs
FN _play_predict
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ADR x23, g
    ADR x24, _play_me
    ldr w10, [x23, #G_NPRED]
    ADR x25, preds
1:  cbz w10, 2f
    ldp w12, w13, [x25]
    ldr w14, [x25, #8]
    cmp w12, w19
    ccmp w13, w20, #0, eq
    ccmp w14, w21, #0, eq
    b.eq 3f
    add x25, x25, #PD_SIZE
    sub w10, w10, #1
    b 1b
2:  ldr w10, [x23, #G_NPRED]
    cmp w10, #MAXPRED
    b.hs 9f                         ; too many open: leave the block to the server
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w0, #0
    CALL PCB_GET
    str w0, [x25, #PD_STATE]
    stp w19, w20, [x25]
    str w21, [x25, #8]
    ldp x9, x10, [x24, #PM_POS]
    stp x9, x10, [x25, #PD_PLAYER]
    ldr x9, [x24, #PM_POS+16]
    str x9, [x25, #PD_PLAYER+16]
    ldr w10, [x23, #G_NPRED]
    add w10, w10, #1
    str w10, [x23, #G_NPRED]
3:  ldr w9, [x24, #PM_SEQ]
    str w9, [x25, #PD_SEQ]
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w4, w22
    mov w5, #1
    CALL PCB_SET
9:  LEAVE

h_ack: ; ClientLevel.handleBlockChangedAck / BlockStatePredictionHandler.endPredictionsUpTo
    ENTER
    ldr w19, [x0]
    ADR x20, g
    ADR x21, preds
    mov w22, #0                     ; index
1:  ldr w9, [x20, #G_NPRED]
    cmp w22, w9
    b.hs 9f
    ldr w10, [x21, #PD_SEQ]
    cmp w10, w19
    b.gt 5f
    ldp w23, w24, [x21]             ; take it out: the last one fills the hole
    ldr w25, [x21, #8]
    ldr w26, [x21, #PD_STATE]
    ldp d8, d9, [x21, #PD_PLAYER]
    ldr d10, [x21, #PD_PLAYER+16]
    sub w9, w9, #1
    str w9, [x20, #G_NPRED]
    ADR x10, preds
    mov w11, #PD_SIZE
    umaddl x10, w9, w11, x10
    ldp q0, q1, [x10]
    ldr q2, [x10, #32]
    stp q0, q1, [x21]
    str q2, [x21, #32]
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w0, #0
    CALL PCB_GET
    cmp w0, w26
    b.eq 1b
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, w26
    mov w5, #2
    CALL PCB_SET
    ADR x27, _play_me
    ldr w9, [x27, #PM_TELESEQ]      ; a teleport since then has the last word
    cmp w9, w19
    b.ge 1b
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, w26
    ADR x9, cb
    ldr x0, [x9]
    ldr x9, [x9, #PCB_HITS]
    cbz x9, 1b
    blr x9
    cbz w0, 1b
    stp d8, d9, [x27, #PM_POS]
    str d10, [x27, #PM_POS+16]
    mov w1, #PV_UNDO
    CALL PCB_MOVED
    b 1b
5:  add x21, x21, #PD_SIZE
    add w22, w22, #1
    b 1b
9:  LEAVE

; ================================================================ the own player
h_teleport: ; ClientboundPlayerPosition (entity_updates.rs remote_teleport, player_sync.rs)
    ENTER
    mov x19, x0
    ADR x20, _play_me
    ldr w9, [x20, #PM_SEQ]
    str w9, [x20, #PM_TELESEQ]
    ldr w9, [x20, #PM_VEHICLE]
    tbz w9, #31, 7f                 ; riding: only confirm where we are
    ldr w21, [x19, #9*8]            ; relatives
    ldr s8, [x19, #7*8]             ; yaw
    ldr s9, [x19, #8*8]             ; pitch
    ldp s10, s11, [x20, #PM_YAW]
    ldp s12, s13, [x20, #PM_PYAW]
    ; previous rotation and pitch follow the same rule
    tbz w21, #3, 1f
    fadd s12, s12, s8
    fadd s8, s8, s10
    b 2f
1:  fmov s12, s8
2:  fmov s0, s13
    bl tele_pitch
    fmov s13, s0
    fmov s0, s11
    bl tele_pitch
    fmov s9, s0
    ; velocity: turned with the view if asked, then per axis added or replaced
    ldp d0, d1, [x20, #PM_VEL]
    ldr d2, [x20, #PM_VEL+16]
    fmov s3, s10
    fmov s4, s11
    fmov s5, s8
    fmov s6, s9
    add x0, x19, #4*8
    mov w1, w21
    bl relative_velocity
    stp d0, d1, [x20, #PM_VEL]
    str d2, [x20, #PM_VEL+16]
    ; position and previous position
    mov x10, #0
3:  add x11, x20, x10, lsl #3
    add x12, x19, x10, lsl #3
    ldr d1, [x12, #1*8]
    lsr w9, w21, w10
    ldr d0, [x11, #PM_POS]
    fadd d2, d0, d1
    tst w9, #1
    fcsel d2, d2, d1, ne
    str d2, [x11, #PM_POS]
    ldr d0, [x11, #PM_PREV]
    fadd d2, d0, d1
    fcsel d2, d2, d1, ne
    str d2, [x11, #PM_PREV]
    add x10, x10, #1
    cmp x10, #3
    b.lo 3b
    stp s8, s9, [x20, #PM_YAW]
    stp s12, s13, [x20, #PM_PYAW]
    mov w1, #PV_TELEPORT
    CALL PCB_MOVED
7:  SEND_BEGIN
    ldr w1, [x19]
    W varint
    ldr d8, [x20, #PM_POS]
    WD d8
    ldr d8, [x20, #PM_POS+8]
    WD d8
    ldr d8, [x20, #PM_POS+16]
    WD d8
    ldr s8, [x20, #PM_YAW]
    WF s8
    ldr s8, [x20, #PM_PITCH]
    WF s8
    SEND_END 0
    bl _play_dig_stop
    ADR x9, g
    str wzr, [x9, #G_DIGHAVE]
    LEAVE
; s0 = pitch now, s9 = packet's, w21 -> s0: clamp((relative ? now : 0) + packet, -90, 90)
tele_pitch:
    movi d1, #0
    tst w21, #16
    fcsel s0, s0, s1, ne
    fadd s0, s0, s9
clamp90:
    MOV32 w9, 0x42b40000            ; 90
    fmov s1, w9
    fminnm s0, s0, s1
    fneg s1, s1
    fmaxnm s0, s0, s1
    ret
; relative_velocity(d0-d2 velocity, s3 s4 old yaw pitch, s5 s6 new, const f64 delta[3], w1 relatives)
; -> d0-d2 (player_sync.rs)
relative_velocity:
    ENTER
    mov x19, x0
    mov w20, w1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    tbz w20, #8, 1f
    MOV64 x9, 0x3f91df46a2529d39    ; pi / 180
    fmov d15, x9
    fsub s7, s3, s5
    fcvt d7, s7
    fmul d7, d7, d15
    fcvt s14, d7                    ; yaw difference, radians
    fsub s7, s4, s6
    fcvt d7, s7
    fmul d7, d7, d15
    fcvt s13, d7
    fcvt d0, s13                    ; Vec3.xRot
    bl _jm_cos
    fcvt d11, s0
    fcvt d0, s13
    bl _jm_sin
    fcvt d12, s0
    fmul d0, d9, d11
    fmul d1, d10, d12
    fadd d0, d0, d1
    fmul d1, d10, d11
    fmul d2, d9, d12
    fsub d10, d1, d2
    fmov d9, d0
    fcvt d0, s14                    ; Vec3.yRot
    bl _jm_cos
    fcvt d11, s0
    fcvt d0, s14
    bl _jm_sin
    fcvt d12, s0
    fmul d0, d8, d11
    fmul d1, d10, d12
    fadd d0, d0, d1
    fmul d1, d10, d11
    fmul d2, d8, d12
    fsub d10, d1, d2
    fmov d8, d0
1:  ldp d3, d4, [x19]
    ldr d5, [x19, #16]
    fadd d0, d8, d3
    fadd d1, d9, d4
    fadd d2, d10, d5
    tst w20, #32
    fcsel d0, d0, d3, ne
    tst w20, #64
    fcsel d1, d1, d4, ne
    tst w20, #128
    fcsel d2, d2, d5, ne
    LEAVE

h_rotation: ; f yaw, B relative, f pitch, B relative
    PUSH
    ADR x9, _play_me
    ldp s2, s3, [x9, #PM_YAW]
    ldr s0, [x0]
    ldr w10, [x0, #8]
    fadd s1, s2, s0
    cmp w10, #0
    fcsel s0, s1, s0, ne
    str s0, [x9, #PM_YAW]
    str s0, [x9, #PM_PYAW]
    ldr s0, [x0, #16]
    ldr w10, [x0, #24]
    fadd s1, s3, s0
    cmp w10, #0
    fcsel s0, s1, s0, ne
    mov x11, x9
    bl clamp90
    str s0, [x11, #PM_PITCH]
    str s0, [x11, #PM_PPITCH]
    SEND_BEGIN                      ; Rot with neither ground nor collision (handleRotatePlayer)
    ADR x9, _play_me
    ldr s0, [x9, #PM_YAW]
    W f32
    ADR x9, _play_me
    ldr s0, [x9, #PM_PITCH]
    W f32
    W u8, w1, #0
    SEND_END 32
    mov w1, #PV_LOOK
    CALL PCB_MOVED
    POP
h_lookat: ; v from (1 eyes), target, ?(entity, its anchor)
    ENTER
    mov x19, x0
    ADR x20, _play_me
    ldp d8, d9, [x19, #8]
    ldr d10, [x19, #24]
    ldr w9, [x19, #4*8]
    cbz w9, 1f
    ldr w0, [x19, #5*8]
    bl find_ent
    cbz x0, 1f
    ldr x21, [x0, #RE_EN]
    ldp d8, d9, [x21, #EN_POS]
    ldr d10, [x21, #EN_POS+16]
    ldr w9, [x19, #6*8]
    cmp w9, #1
    b.ne 1f
    ldr w9, [x21, #EN_TYPE]
    bl type_rec
    cbz x0, 1f
    ldr s0, [x0, #ET_EYE]
    fcvt d0, s0
    fadd d9, d9, d0
1:  ldp d0, d1, [x20, #PM_POS]
    ldr d2, [x20, #PM_POS+16]
    ldr w9, [x19]
    cmp w9, #1
    b.ne 2f
    ldr s3, [x20, #PM_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
2:  fsub d8, d8, d0
    fsub d9, d9, d1
    fsub d10, d10, d2
    MOV32 w9, 0x42652ee0            ; Mth.RAD_TO_DEG, 180f / (float) PI
    fmov s15, w9
    fcvt d15, s15
    fmul d0, d8, d8
    fmul d1, d10, d10
    fadd d0, d0, d1
    fsqrt d1, d0
    fmov d0, d9
    bl _proj_atan2
    fmul d0, d0, d15
    fcvt s0, d0
    fneg s0, s0
    bl wrap
    fmov s11, s0
    fmov d0, d10
    fmov d1, d8
    bl _proj_atan2
    fmul d0, d0, d15
    fcvt s0, d0
    MOV32 w9, 0x42b40000
    fmov s1, w9
    fsub s0, s0, s1
    bl wrap
    stp s0, s11, [x20, #PM_YAW]
    stp s0, s11, [x20, #PM_PYAW]
    mov w1, #PV_LOOK
    CALL PCB_MOVED
    LEAVE
; wrap(s0 degrees) -> s0 in [-180, 180). Clobbers s1-s3, x9. Mth.wrapDegrees
wrap:
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    fdiv s2, s0, s1                 ; the remainder is exact while the quotient is small, else fmodf
    fabs s3, s2
    fmov s2, #1.0
    fcmp s3, s2
    b.lo 1f
    b.vs 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _fmodf
    ldp x29, x30, [sp], #16
    MOV32 w9, 0x43b40000
    fmov s1, w9
1:  MOV32 w9, 0x43340000            ; 180
    fmov s2, w9
    fcmp s0, s2
    b.lt 2f
    fsub s0, s0, s1
2:  fneg s2, s2
    fcmp s0, s2
    b.ge 3f
    fadd s0, s0, s1
3:  ret
h_abilities: ; c flags, f fly, f walk
    ADR x9, _play_me
    ldr w10, [x0]
    ldr w11, [x0, #8]
    ldr w12, [x0, #16]
    stp w10, w11, [x9, #PM_ABIL]
    str w12, [x9, #PM_WALKSPEED]
    ubfx w10, w10, #1, #1
    str w10, [x9, #PM_FLYING]
    ADR x9, g
    str w10, [x9, #G_LFLYING]
    ret
h_health: ; f health, v food, f saturation
    PUSH
    ADR x9, cb
    ldr x9, [x9, #PCB_VT]
    ldr s0, [x0]
    ldr w10, [x0, #8]
    ldr w11, [x0, #16]
    movi d1, #0
    fmaxnm s0, s0, s1
    cbz x9, 1f
    str s0, [x9, #VT_HEALTH]
    str w10, [x9, #VT_FOOD]
    str w11, [x9, #VT_SAT]
1:  fcmp s0, #0.0
    ADR x9, _play_me
    ldr w10, [x9, #PM_FLAGS]
    b.hi 2f
    tbnz w10, #9, 3f                ; PMF_DEAD: known
    orr w10, w10, #PMF_DEAD
    str w10, [x9, #PM_FLAGS]
    str w10, [sp, #-16]!
    mov w1, #PS_DEAD
    mov x2, #0
    bl state
    ldr w10, [sp], #16
    tbz w10, #10, 3f                ; PMF_NORESPAWN: no death screen
    bl _play_respawn
    b 3f
2:  bic w10, w10, #PMF_DEAD
    str w10, [x9, #PM_FLAGS]
    str wzr, [x9, #PM_DEADTICKS]
3:  POP
h_xp: ; f progress, v level, v total
    ADR x9, cb
    ldr x9, [x9, #PCB_VT]
    cbz x9, 1f
    ldr w10, [x0]
    str w10, [x9, #VT_XPPROG]
    ldr w10, [x0, #8]
    str w10, [x9, #VT_XPLEVEL]
    ldr w10, [x0, #16]
    str w10, [x9, #VT_XPTOTAL]
1:  ret
h_held:
    ldr w9, [x0]
    cmp w9, #8
    b.hi 1f
    ADR x10, _play_me
    str w9, [x10, #PM_SEL]
    ADR x10, cb
    ldr x10, [x10, #PCB_IV]
    cbz x10, 1f
    str w9, [x10, #IV_SELECTED]
1:  ret
h_camera: ; an entity that is not here changes nothing (remote_camera.rs camera_after_packet)
    PUSH
    ldr w0, [x0]
    ADR x10, _play_me
    ldr w9, [x10, #PM_ID]
    cmp w0, w9
    b.eq 1f
    str x0, [sp, #-16]!
    bl _play_ent
    mov x9, x0
    ldr x0, [sp], #16
    cbz x9, 2f
1:  ADR x10, _play_me
    str w0, [x10, #PM_CAMERA]
2:  POP
h_vehicle: ; ddd, f yaw, f pitch: the server puts the driven vehicle somewhere: confirm it (handleMoveVehicle)
    ENTER
    mov x19, x0
    ADR x20, _play_me
    ldr w9, [x20, #PM_DRIVING]
    cbz w9, 9f
    ldr w0, [x20, #PM_VEHICLE]
    bl _play_ent
    cbz x0, 1f
    mov x21, x0
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    ldp d3, d4, [x21, #EN_POS]      ; within 1.0e-5 of there it stays
    ldr d5, [x21, #EN_POS+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    MOV64 x9, 0x3ee4f8b588e368f1    ; 1.0e-5
    fmov d4, x9
    fcmp d3, d4
    b.le 2f
    ldr s3, [x19, #24]
    ldr s4, [x19, #32]
    bl snap_vehicle
2:  mov x0, x21
    bl _play_vehicle_at
    b 3f
1:  ldp x9, x10, [x19]              ; not one of play.s' entities: as it is told
    stp x9, x10, [x20, #PM_VPOS]
    ldr x9, [x19, #16]
    str x9, [x20, #PM_VPOS+16]
    ldr w9, [x19, #24]
    str w9, [x20, #PM_VYAW]
    ldr w9, [x19, #32]
    str w9, [x20, #PM_VPITCH]
3:  mov w1, #PV_VEHICLE
    CALL PCB_MOVED
    bl send_vehicle
9:  LEAVE
; snap_vehicle(x21 EN, d0-d2, s3 yaw, s4 pitch): Entity.absSnapTo: there at once; its motion stays
snap_vehicle:
    ENTER
    fmov s8, s3
    MOV64 x9, 0x417c9c3800000000    ; 3.0e7
    fmov d5, x9
    fneg d6, d5
    fminnm d0, d0, d5
    fmaxnm d0, d0, d6
    fminnm d2, d2, d5
    fmaxnm d2, d2, d6
    stp d0, d1, [x21, #EN_POS]
    str d2, [x21, #EN_POS+16]
    stp d0, d1, [x21, #EN_PREV]
    str d2, [x21, #EN_PREV+16]
    fmov s0, s4
    fcmp s0, s0
    b.vs 1f
    bl clamp90
    str s0, [x21, #EN_PITCH]
    str s0, [x21, #EN_PPITCH]
1:  fmov s0, s8
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    bl _fmodf
    fcmp s0, s0
    b.vs 2f
    str s0, [x21, #EN_YAW]
    str s0, [x21, #EN_PYAW]
2:  mov x0, x21
    bl _ent_moved
    LEAVE
; _play_vehicle_at(EN*): what is said of the vehicle that this client moves. Leaf
FN _play_vehicle_at
    ADR x9, _play_me
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    stp d0, d1, [x9, #PM_VPOS]
    str d2, [x9, #PM_VPOS+16]
    ldr w10, [x0, #EN_YAW]
    ldr w11, [x0, #EN_PITCH]
    stp w10, w11, [x9, #PM_VYAW]
    ldr w10, [x0, #EN_FLAGS]
    ubfx w10, w10, #1, #1           ; EF2_GROUND
    str w10, [x9, #PM_VGROUND]
    ret
; ours(x20 RE) -> w0 1: this client moves it. Leaf
ours:
    ADR x9, _play_me
    ldp w10, w11, [x9, #PM_VEHICLE] ; and PM_DRIVING
    ldr w12, [x20, #RE_ID]
    cmp w11, #0
    ccmp w10, w12, #0, ne
    cset w0, eq
    ret
h_kill: ; own death: v id, N message
    PUSH
    ADR x9, _play_me
    ldr w10, [x9, #PM_ID]
    ldr w11, [x0]
    cmp w10, w11
    b.ne 1f
    ldp x2, x3, [x0, #8]
    mov w1, #PT_DEATH
    bl say
1:  POP
h_effect: ; v id, v effect, v amplifier, v duration, b flags (1 ambient, 2 particles, 4 icon)
    ADR x9, _play_me
    ldr w10, [x9, #PM_ID]
    ldr w11, [x0]
    cmp w10, w11
    b.ne 9f
    ADR x9, cb
    ldr x9, [x9, #PCB_VT]
    cbz x9, 9f
    ldr w10, [x0, #8]
    ldr w11, [x9, #VT_NEFF]
    add x12, x9, #VT_EFF
    mov w13, w11
1:  cbz w13, 2f
    ldr w14, [x12]
    cmp w14, w10
    b.eq 3f
    add x12, x12, #EI_SIZE
    sub w13, w13, #1
    b 1b
2:  cmp w11, #16
    b.hs 9f
    add w11, w11, #1
    str w11, [x9, #VT_NEFF]
3:  ldr w11, [x0, #16]
    ldr w13, [x0, #24]
    ldr w14, [x0, #32]
    and w14, w14, #7
    stp w10, w11, [x12]
    stp w13, w14, [x12, #8]
9:  ret
h_effect_gone:
    ADR x9, _play_me
    ldr w10, [x9, #PM_ID]
    ldr w11, [x0]
    cmp w10, w11
    b.ne 9f
    ADR x9, cb
    ldr x9, [x9, #PCB_VT]
    cbz x9, 9f
    ldr w10, [x0, #8]
    ldr w11, [x9, #VT_NEFF]
    add x12, x9, #VT_EFF
    mov w13, w11
1:  cbz w13, 9f
    ldr w14, [x12]
    cmp w14, w10
    b.eq 3f
    add x12, x12, #EI_SIZE
    sub w13, w13, #1
    b 1b
3:  sub w11, w11, #1                ; the last one takes its place
    str w11, [x9, #VT_NEFF]
    add x13, x9, #VT_EFF
    ldr q0, [x13, w11, uxtw #4]
    str q0, [x12]
9:  ret

; ================================================================ texts and chat
.macro SAYS name, which, at
\name:
    PUSH
    ldp x2, x3, [x0, #\at]
    mov w1, #\which
    bl say
    POP
.endm
SAYS h_title, PT_TITLE, 0
SAYS h_subtitle, PT_SUBTITLE, 0
SAYS h_actionbar, PT_ACTIONBAR, 0
SAYS h_motd, PT_MOTD, 0
h_tablist:
    ENTER
    mov x19, x0
    ldp x2, x3, [x19]
    mov w1, #PT_HEADER
    bl say
    ldp x2, x3, [x19, #16]
    mov w1, #PT_FOOTER
    bl say
    LEAVE
h_system_chat: ; N, B overlay
    ENTER
    mov x19, x0
    ldr w9, [x0, #16]
    ldp x2, x3, [x0]
    mov w1, #PT_ACTIONBAR
    cbz w9, 1f
    bl say
    LEAVE
1:  ADR x0, textbuf
    mov x1, #TEXTCAP
    bl _play_text
    mov x3, x0
    ADR x9, _play_parts             ; all of it is one component
    mov w10, #1
    str w10, [x9], #8
    ldp x10, x11, [x19]
    str x10, [x9]
    stp w11, wzr, [x9, #8]
    str w0, [x9, #16]
    ADR x2, textbuf
    mov w1, #PC_SYSTEM
    mov x4, #0
    CALL PCB_CHAT
    LEAVE

; _play_chat_type(w0 id, cstr translation key, w2 parameters): one minecraft:chat_type entry of the
; configuration's registry data. Parameters: two bits each from the first %s on, 0 sender, 1 target,
; 2 content; 3 ends them. Without it a type reads "<sender> content"
FN _play_chat_type
    cmp w0, #256
    b.hs 1f
    ADR x9, chattypes
    add x9, x9, w0, uxtw #4
    mov w10, #1
    stp w10, w2, [x9]
    str x1, [x9, #8]
1:  ret

; decorate(w0 chat type id or -1, x1 sender, x2 target, x3 content) -> x0 = linebuf, x1 length
decorate:
    ENTER 32
    stp x1, x2, [sp]
    str x3, [sp, #16]
    ADR x24, _play_parts
    str wzr, [x24]
    mov w20, #0b1000                ; sender, content
    orr w20, w20, #0b110000
    CSTR x19, "<%s> %s"
    cmp w0, #256
    b.hs 1f
    ADR x9, chattypes
    add x9, x9, w0, uxtw #4
    ldp w10, w11, [x9]
    cbz w10, 1f
    mov w20, w11
    ldr x21, [x9, #8]
    mov x0, x21
    bl _lang_get
    cmp x0, #0
    csel x19, x21, x0, eq
1:  ADR x21, linebuf
    add x22, x21, #TEXTCAP
    mov w23, #0                     ; parameters used
2:  ldrb w9, [x19], #1
    cbz w9, 9f
    cmp w9, #'%'
    b.ne 5f
    ldrb w9, [x19], #1
    cmp w9, #'%'
    b.eq 5f
    cmp w9, #'s'
    b.eq 3f
    sub w10, w9, #'1'               ; %n$s
    cmp w10, #8
    b.hi 9f
    add x19, x19, #2
    b 4f
3:  mov w10, w23
    add w23, w23, #1
4:  lsl w10, w10, #1
    lsr w10, w20, w10
    and w10, w10, #3
    cmp w10, #3
    b.eq 2b
    ADR x25, dectags
    add x25, x25, x10, lsl #4
    ldr x10, [sp, w10, uxtw #3]
    cbz x10, 2b
    mov x26, x21
41: ldrb w9, [x10], #1
    cbz w9, 42f
    cmp x21, x22
    b.hs 42f
    strb w9, [x21], #1
    b 41b
42: ldp x10, x11, [x25]             ; the parameter's component and its place in the text
    ldr w12, [x24]
    cbz x10, 2b
    cmp w12, #PP_MAX
    b.hs 2b
    add w13, w12, #1
    str w13, [x24]
    mov w13, #PE_SIZE
    umaddl x12, w12, w13, x24
    ADR x13, linebuf
    str x10, [x12, #8]
    sub x14, x26, x13
    sub x15, x21, x13
    stp w11, w14, [x12, #16]
    str w15, [x12, #24]
    b 2b
5:  cmp x21, x22
    b.hs 9f
    strb w9, [x21], #1
    b 2b
9:  strb wzr, [x21]
    ADR x0, linebuf
    sub x1, x21, x0
    LEAVE

; ChatTypeBound at x0: @(S[v]NS[v]N) N ?N. names(x0) -> x1 sender, x2 target or 0, as text in the frame
.set CT_NAME, 15*8
.set CT_HAS, 17*8
.set CT_TARGET, 18*8
.set CT_CAP, 1024
bound: ; (x19 = its fields, x20 = 2 * CT_CAP bytes)
    PUSH
    mov x0, x20
    mov x1, #CT_CAP
    ldp x2, x3, [x19, #CT_NAME]
    bl _play_text
    strb wzr, [x20, #CT_CAP]
    ldr w9, [x19, #CT_HAS]
    cbz w9, 1f
    add x0, x20, #CT_CAP
    mov x1, #CT_CAP
    ldp x2, x3, [x19, #CT_TARGET]
    bl _play_text
1:  POP
; dectag(x19 the fields of a ChatTypeBound, x0 component of the content or 0, x1 its length): for decorate. Leaf
dectag:
    ADR x9, dectags
    ldp x10, x11, [x19, #CT_NAME]
    stp x10, x11, [x9]
    ldp x10, x11, [x19, #CT_TARGET]
    ldr w12, [x19, #CT_HAS]
    cmp w12, #0
    csel x10, xzr, x10, eq
    stp x10, x11, [x9, #16]
    stp x0, x1, [x9, #32]
    ret
h_disguised: ; N message, ChatTypeBound
    ENTER 2*CT_CAP
    mov x21, x0
    add x19, x0, #16
    mov x20, sp
    bl bound
    ADR x0, textbuf
    mov x1, #TEXTCAP
    ldp x2, x3, [x21]
    bl _play_text
    ldp x0, x1, [x21]
    bl dectag
    ldr w0, [x19]
    mov x1, x20
    add x2, x20, #CT_CAP
    ADR x3, textbuf
    bl decorate
    mov x2, x0
    mov x3, x1
    mov w1, #PC_DISGUISED
    mov x4, #0
    CALL PCB_CHAT
    LEAVE
h_player_chat: ; v global, U sender, v index, ?signature, S content, l time, l salt, [g] seen, ?N unsigned,
    ; v filter + bits, ChatTypeBound (chat_received.rs)
    ENTER 2*CT_CAP
    mov x21, x0
    ADR x22, g
    ldr w9, [x21]
    ldr w10, [x22, #G_CHATINDEX]
    add w11, w10, #1
    str w11, [x22, #G_CHATINDEX]
    cmp w9, w10
    b.eq 1f
    CSTR x0, "chat messages out of order"
    bl hang_up
    LEAVE
1:  ldr w9, [x21, #4*8]
    cbz w9, 2f
    ldr w9, [x22, #G_PENDING]       ; signed: acknowledge them in bulk
    add w9, w9, #1
    str w9, [x22, #G_PENDING]
    cmp w9, #64
    b.ls 2f
    str wzr, [x22, #G_PENDING]
    mov w0, #6
    mov w1, w9
    bl send_varint
2:  add x0, x21, #1*8
    bl _play_info
    cbnz x0, 3f
    CSTR x2, "Unknown player sent a chat message"
    mov x3, #34
    mov w1, #PC_ERROR
    ADR x9, _play_parts
    str wzr, [x9]
    add x4, x21, #1*8
    CALL PCB_CHAT
    LEAVE
3:  add x19, x21, #19*8
    mov x20, sp
    bl bound
    ldr w9, [x21, #13*8]
    cbz w9, 4f
    ADR x0, textbuf
    mov x1, #TEXTCAP
    ldp x2, x3, [x21, #14*8]
    bl _play_text
    b 5f
4:  ADR x0, textbuf
    mov x1, #TEXTCAP
    ldp x2, x3, [x21, #6*8]
    bl _nb_utf8
5:  ldr w9, [x21, #16*8]            ; 1: the server filtered all of it
    cmp w9, #1
    b.eq 9f
    ldr w9, [x21, #13*8]
    ldp x0, x1, [x21, #14*8]
    cmp w9, #0
    csel x0, xzr, x0, eq            ; a signed text is plain: it has no links
    bl dectag
    ldr w0, [x19]
    mov x1, x20
    add x2, x20, #CT_CAP
    ADR x3, textbuf
    bl decorate
    mov x2, x0
    mov x3, x1
    mov w1, #PC_PLAYER
    add x4, x21, #1*8
    CALL PCB_CHAT
9:  LEAVE

; ---------------------------------------------------------------- the player list
info_slot: ; (x0 u64 uuid[2]) -> x9 the chain
    ldp x9, x10, [x0]
    eor x9, x9, x10
    eor x9, x9, x9, lsr #32
    eor x9, x9, x9, lsr #13
    and x9, x9, #1023
    ADR x10, infos
    add x9, x10, x9, lsl #3
    ret
; _play_info(const u64 uuid[2]) -> PI* or NULL
FN _play_info
    mov x12, x30
    bl info_slot
    ldr x9, [x9]
    ldp x10, x11, [x0]
1:  cbz x9, 2f
    ldp x13, x14, [x9, #PI_UUID]
    cmp x13, x10
    ccmp x14, x11, #0, eq
    b.eq 2f
    ldr x9, [x9, #PI_NEXT]
    b 1b
2:  mov x0, x9
    mov x30, x12
    ret
; _play_info_each(fn(ctx, PI*), ctx): in no particular order
FN _play_info_each
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x21, infos
    mov w22, #1024
1:  ldr x23, [x21], #8
2:  cbz x23, 3f
    mov x0, x20
    mov x1, x23
    ldr x23, [x23, #PI_NEXT]
    blr x19
    b 2b
3:  subs w22, w22, #1
    b.ne 1b
    LEAVE
h_info_remove:
    PUSH
    ldr w3, [x0]
    ldp x1, x2, [x0, #8]
    ADR x0, p_U
    ADR x4, info_gone
    bl _play_each
    POP
info_gone: ; (ctx, uuid)
    PUSH
    mov x0, x1
    bl info_slot
    ldp x10, x11, [x0]
1:  ldr x0, [x9]
    cbz x0, 2f
    ldp x13, x14, [x0, #PI_UUID]
    cmp x13, x10
    ccmp x14, x11, #0, eq
    b.eq 3f
    add x9, x0, #PI_NEXT
    b 1b
3:  ldr x10, [x0, #PI_NEXT]
    str x10, [x9]
    ADR x9, g
    ldr w10, [x9, #G_NINFO]
    sub w10, w10, #1
    str w10, [x9, #G_NINFO]
    ADR x9, _play_gone_fn
    ldr x9, [x9]
    cbz x9, 4f
    str x0, [sp, #-16]!
    blr x9
    ldr x0, [sp], #16
4:  bl free_info
2:  POP
h_info: ; b actions, list
    PUSH
    ldr x5, [x0]
    mov x6, x5
    ldr w3, [x0, #8]
    ldp x1, x2, [x0, #16]
    ADR x0, p_info
    ADR x4, info_one
    bl _play_each
    POP
; 0 uuid, 2 name, 4 properties, 7 session, 15 mode, 16 listed, 17 latency, 18 has name, 19 name, 21 order,
; 22 hat. x0 = actions
info_one:
    ENTER
    mov w19, w0
    mov x20, x1
    mov x0, x20
    bl _play_info
    mov x21, x0
    cbnz x21, 1f
    tbz w19, #0, 9f                 ; only "add player" makes new ones
    ADR x22, g
    ldr w9, [x22, #G_NINFO]
    cmp w9, #8192
    b.hs 9f
    add w9, w9, #1
    str w9, [x22, #G_NINFO]
    mov x0, #PI_SIZE
    bl _rt_alloc
    mov x21, x0
    ldp x9, x10, [x20]
    stp x9, x10, [x21, #PI_UUID]
    mov w9, #1
    str w9, [x21, #PI_HAT]
    mov x0, x20
    bl info_slot
    ldr x10, [x9]
    str x10, [x21, #PI_NEXT]
    str x21, [x9]
    add x0, x21, #PI_NAME
    mov x1, #PI_MODE - PI_NAME
    ldp x2, x3, [x20, #2*8]
    bl _nb_utf8
    ldr w9, [x20, #4*8]
    str w9, [x21, #PI_NPROPS]
    ldp x1, x2, [x20, #5*8]
    str x2, [x21, #PI_PROPLEN]
    bl dup
    str x0, [x21, #PI_PROPS]
1:  tbz w19, #2, 2f
    ldr w9, [x20, #15*8]
    str w9, [x21, #PI_MODE]
2:  tbz w19, #3, 3f
    ldr w9, [x20, #16*8]
    str w9, [x21, #PI_LISTED]
3:  tbz w19, #4, 4f
    ldr w9, [x20, #17*8]
    str w9, [x21, #PI_LATENCY]
4:  tbz w19, #5, 5f
    ldr x0, [x21, #PI_DISP]
    str xzr, [x21, #PI_DISP]
    bl _rt_free
    ldr w9, [x20, #18*8]
    cbz w9, 5f
    ADR x0, textbuf
    mov x1, #TEXTCAP
    ldp x2, x3, [x20, #19*8]
    bl _play_text
    mov x2, x0
    ADR x1, textbuf
    bl dup
    str x0, [x21, #PI_DISP]
5:  tbz w19, #6, 6f
    ldr w9, [x20, #21*8]
    str w9, [x21, #PI_ORDER]
6:  tbz w19, #7, 9f
    ldr w9, [x20, #22*8]
    str w9, [x21, #PI_HAT]
9:  LEAVE

; ================================================================ remote entities
find_ent: ; (w0 id) -> x0 RE or 0. Leaf, clobbers x9, x10
    ADR x9, ents
    and w10, w0, #1023
    ldr x9, [x9, w10, uxtw #3]
1:  cbz x9, 2f
    ldr w10, [x9, #RE_ID]
    cmp w10, w0
    b.eq 2f
    ldr x9, [x9]
    b 1b
2:  mov x0, x9
    ret
type_rec: ; (w9 type) -> x0 ET or 0. Leaf
    ADR x10, g
    ldr w11, [x10, #G_NTYPES]
    ldr x0, [x10, #G_ETS]
    cmp w9, w11
    csel x0, xzr, x0, hs
    cbz x0, 1f
    add x0, x0, w9, uxtw #4
    add x0, x0, w9, uxtw #4
    add x0, x0, w9, uxtw #4
    add x0, x0, w9, uxtw #4
1:  ret

; _play_ent(w0 server entity id) -> EN* or NULL
FN _play_ent
    PUSH
    bl find_ent
    cbz x0, 1f
    ldr x0, [x0, #RE_EN]
1:  POP

; _play_carry(EN*, d0-d2): what it has moved by itself in this tick carries along the place it glides to. HookLerp::moved
FN _play_carry
    ENTER 32
    mov x19, x0
    stp d0, d1, [sp]
    str d2, [sp, #16]
    ldr w0, [x19, #EN_ID]
    bl find_ent
    cbz x0, 1f
    ldr s3, [x0, #RE_REMAIN]
    fcmp s3, #0.0
    b.le 1f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    ldp d3, d4, [x0, #RE_TARGET]
    ldr d5, [x0, #RE_TARGET+16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x0, #RE_TARGET]
    str d5, [x0, #RE_TARGET+16]
1:  mov x0, x19
    bl _ent_moved
    LEAVE

drop_ent: ; (w0 id): the entity goes, if it is there
    ENTER
    mov w19, w0
    ADR x20, ents
    and w9, w19, #1023
    add x20, x20, x9, lsl #3
1:  ldr x21, [x20]
    cbz x21, 9f
    ldr w9, [x21, #RE_ID]
    cmp w9, w19
    b.eq 2f
    mov x20, x21
    b 1b
2:  ldr x9, [x21]
    str x9, [x20]
    ADR x9, g
    ldr w10, [x9, #G_NENT]
    sub w10, w10, #1
    str w10, [x9, #G_NENT]
    ldr x22, [x21, #RE_EN]
    mov x1, x22
    CALL PCB_REMOVE
    ldr x0, [x22, #EN_STACK + SK_COMP]
    str xzr, [x22, #EN_STACK + SK_COMP]
    bl _item_comp_release
    mov w23, #0
3:  add x9, x22, #EN_EQUIP
    add x9, x9, x23, lsl #5
    ldr x0, [x9, #SK_COMP]
    stp xzr, xzr, [x9]
    str xzr, [x9, #SK_COMP]
    bl _item_comp_release
    add w23, w23, #1
    cmp w23, #6
    b.lo 3b
    mov x0, x22
    bl _ent_forget
    ldr x0, [x21, #RE_Q]
    bl _rt_free
    mov x0, x21
    bl _rt_free
    ; whoever rode it stands on its own again
    ADR x20, _play_me
    ldr w9, [x20, #PM_VEHICLE]
    cmp w9, w19
    b.ne 4f
    mov w9, #-1
    str w9, [x20, #PM_VEHICLE]
    str wzr, [x20, #PM_DRIVING]
    mov w1, #PS_RIDE
    mov x2, #-1
    bl state
4:  ldr w9, [x20, #PM_CAMERA]
    cmp w9, w19
    b.ne 9f
    ldr w9, [x20, #PM_ID]
    str w9, [x20, #PM_CAMERA]
9:  LEAVE

.macro ANGLE s, base, off           ; i8 field -> degrees, exact
    ldr w9, [\base, #\off]
    scvtf \s, w9
    MOV32 w9, 0x3fb40000            ; 360 / 256
    fmov s31, w9
    fmul \s, \s, s31
.endm

h_add_entity: ; v id, U, v type, ddd, L, c pitch, c yaw, c head yaw, v data (entities.rs)
    ENTER
    mov x19, x0
    ADR x20, _play_me
    ldr w21, [x19]
    ldr w9, [x20, #PM_ID]
    cmp w9, w21
    b.eq 9f
    ldr x9, [x20, #PM_LVL]
    cbz x9, 9f
    ADR x22, g
    ldr w9, [x19, #3*8]
    ldr w10, [x22, #G_PLAYER]
    cmp w9, w10
    b.ne 1f
    add x0, x19, #8                 ; a player must be in the list first
    bl _play_info
    cbz x0, 9f
1:  ldp x23, x24, [x19, #8]         ; the same UUID under another id: refused
    ADR x25, ents
    mov w26, #1024
2:  ldr x9, [x25], #8
3:  cbz x9, 4f
    ldr x10, [x9, #RE_EN]
    ldp x11, x12, [x10, #EN_UUID]
    ldr w13, [x9, #RE_ID]
    ldr x9, [x9]
    cmp x11, x23
    ccmp x12, x24, #0, eq
    b.ne 3b
    cmp w13, w21
    b.ne 9f
    b 3b
4:  subs w26, w26, #1
    b.ne 2b
    mov w0, w21
    bl drop_ent
    ldr w9, [x22, #G_NENT]
    mov w10, #65536
    cmp w9, w10
    b.hs 9f
    ldr x0, [x20, #PM_LVL]
    ldr w1, [x19, #3*8]
    ldp d0, d1, [x19, #4*8]
    ldr d2, [x19, #6*8]
    bl _ent_spawn
    cbz x0, 9f
    mov x23, x0
    mov w1, w21
    bl _ent_set_id
    ldp x9, x10, [x19, #8]
    stp x9, x10, [x23, #EN_UUID]
    ldp x9, x10, [x19, #7*8]
    stp x9, x10, [x23, #EN_VEL]
    ldr x9, [x19, #9*8]
    str x9, [x23, #EN_VEL+16]
    ldp q0, q1, [x19, #4*8]
    str q0, [x23, #EN_PREV]
    str d1, [x23, #EN_PREV+16]
    ANGLE s0, x19, 10*8
    ANGLE s1, x19, 11*8
    ANGLE s2, x19, 12*8
    str s0, [x23, #EN_PITCH]
    str s0, [x23, #EN_PPITCH]
    str s1, [x23, #EN_YAW]
    str s1, [x23, #EN_PYAW]
    str s2, [x23, #EN_HEADYAW]
    str s2, [x23, #EN_PHEADYAW]
    str s2, [x23, #EN_BODYYAW]
    str s2, [x23, #EN_PBODYYAW]
    ldr w9, [x23, #EN_FLAGS]
    orr w9, w9, #EF2_REMOTE
    str w9, [x23, #EN_FLAGS]
    mov x0, #RE_SIZE
    bl _rt_alloc
    mov x24, x0
    str x23, [x24, #RE_EN]
    str w21, [x24, #RE_ID]
    ldp x9, x10, [x19, #4*8]
    stp x9, x10, [x24, #RE_BASE]
    ldr x9, [x19, #6*8]
    str x9, [x24, #RE_BASE+16]
    ldr w9, [x23, #EN_HEADYAW]
    str w9, [x24, #RE_LHEAD]
    bl classify
    ADR x9, ents
    and w10, w21, #1023
    add x9, x9, x10, lsl #3
    ldr x10, [x9]
    str x10, [x24]
    str x24, [x9]
    ldr w9, [x22, #G_NENT]
    add w9, w9, #1
    str w9, [x22, #G_NENT]
    mov x1, x23
    ldr w2, [x19, #13*8]
    CALL PCB_SPAWN
9:  LEAVE

; classify(x23 EN, x24 RE): how it moves between packets (entities.rs, lan/tracking.rs)
classify:
    PUSH
    ldr w9, [x23, #EN_TYPE]
    bl type_rec
    mov w9, #2
    str w9, [x24, #RE_KIND]
    cbz x0, 9f
    ldrh w9, [x0, #ET_INTERVAL]
    str w9, [x24, #RE_INTERVAL]
    str w9, [x24, #RE_STEPS]
    ldr s0, [x0, #ET_HEALTH]
    ADR x10, g
    ldr w11, [x23, #EN_TYPE]
    fcmp s0, #0.0
    b.gt 5f                         ; living
    ldr w12, [x10, #G_ORB]
    cmp w11, w12
    b.eq 4f
    ldr w0, [x0, #ET_NAME]
    bl _pack_str
    mov x25, x0
    CSTR x1, "fishing_bobber"
    bl _strstr
    cmp x0, #0
    cset w9, ne
    str w9, [x24, #RE_HOOK]
    b.ne 4f
    mov x0, x25
    CSTR x1, "boat"
    bl _strstr
    cbnz x0, 4f
    mov x0, x25
    CSTR x1, "_raft"
    bl _strstr
    cbnz x0, 4f
    mov x0, x25
    CSTR x1, "minecart"
    bl _strstr
    cbz x0, 9f                      ; a display is put there at once: display.s glides
4:  mov w9, #1                      ; over three ticks
    str w9, [x24, #RE_KIND]
    mov w9, #3
    str w9, [x24, #RE_STEPS]
    POP
5:  ldr w12, [x10, #G_SHULKER]
    cmp w11, w12
    b.eq 9f
    str wzr, [x24, #RE_KIND]
    ldr w12, [x10, #G_PLAYER]
    cmp w11, w12
    b.ne 9f
    mov w9, #3
    str w9, [x24, #RE_STEPS]
9:  POP

h_remove: ; [v]
    PUSH
    ldr w3, [x0]
    ldp x1, x2, [x0, #8]
    ADR x0, p_v
    ADR x4, gone
    bl _play_each
    POP
gone:
    ldr w0, [x1]
    b drop_ent

; ---------------------------------------------------------------- movement (stepped_interpolation.rs)
; One move for `go`, on the stack of its handler:
.set MV_HASPOS, 0
.set MV_N, 4                    ; steps, 0 = a straight move to END
.set MV_NOW, 8                  ; start at once
.set MV_HASROT, 12
.set MV_YAW, 16
.set MV_PITCH, 20
.set MV_GROUND, 24
.set MV_WHAT, 28                ; 0 move, 1 position sync, 2 teleport
.set MV_END, 32                 ; f64[3]
.set MV_STEPS, 56               ; {f64[3], i32, pad}[N]
.set MV_SIZE, 64

; delta(x1 i16-as-u64[3]) added to the base at x0: a component of 0 keeps the base's bits (VecDelta.apply)
apply_delta:
    MOV64 x9, 0x40b0000000000000    ; 4096
    fmov d3, x9
    fmov d4, #0.5
    mov w10, #3
1:  ldr x9, [x1], #8
    cbz x9, 2f
    ldr d0, [x0]
    fmul d0, d0, d3
    fadd d0, d0, d4                 ; Math.round: floor(x + 0.5)
    fcvtms x11, d0
    add x11, x11, x9
    scvtf d0, x11
    fdiv d0, d0, d3
    str d0, [x0]
2:  add x0, x0, #8
    subs w10, w10, #1
    b.ne 1b
    ret

h_move: ; v id, v properties, X
    mov w1, #0
    b move_delta
h_move_rot: ; ..., c yaw, c pitch
    mov w1, #1
move_delta:
    ENTER MV_SIZE
    mov x19, x0
    ldr w0, [x19]
    mov w22, w1
    bl find_ent
    cbz x0, 9f
    mov x20, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    str xzr, [sp, #MV_STEPS]
    mov w9, #1
    str w9, [sp, #MV_HASPOS]
    ldr w9, [x19, #8]
    and w9, w9, #1
    str w9, [sp, #MV_GROUND]
    str w22, [sp, #MV_HASROT]
    ANGLE s0, x19, 9*8
    ANGLE s1, x19, 10*8
    stp s0, s1, [sp, #MV_YAW]
    ldr w21, [x19, #2*8]
    cbnz w21, 1f
    add x0, x20, #RE_BASE
    add x1, x19, #6*8
    bl apply_delta
    b 3f
1:  str w21, [sp, #MV_N]
    ldr w9, [x19, #3*8]
    str w9, [sp, #MV_NOW]
    lsl x0, x21, #5
    bl _rt_alloc
    str x0, [sp, #MV_STEPS]
    ADR x0, p_move
    ldp x1, x2, [x19, #4*8]
    mov w3, w21
    ADR x4, delta_step
    mov x5, sp
    mov x6, #0
    str x20, [sp, #MV_END]          ; the callback finds the entity here
    bl _play_each
3:  ldp x9, x10, [x20, #RE_BASE]
    stp x9, x10, [sp, #MV_END]
    ldr x9, [x20, #RE_BASE+16]
    str x9, [sp, #MV_END+16]
    mov x0, sp
    bl go
    ldr x0, [sp, #MV_STEPS]
    bl _rt_free
9:  LEAVE
delta_step: ; (MV, {ticks, dx, dy, dz}, index)
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr x22, [x19, #MV_END]
    add x0, x22, #RE_BASE
    add x1, x20, #8
    bl apply_delta
    ldr x9, [x19, #MV_STEPS]
    add x9, x9, x21, lsl #5
    ldp x10, x11, [x22, #RE_BASE]
    stp x10, x11, [x9]
    ldr x10, [x22, #RE_BASE+16]
    ldr w11, [x20]
    str x10, [x9, #16]
    str w11, [x9, #24]
    LEAVE
h_rot: ; v id, B ground, c yaw, c pitch
    ENTER MV_SIZE
    mov x19, x0
    ldr w0, [x19]
    bl find_ent
    cbz x0, 9f
    mov x20, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w9, #1
    str w9, [sp, #MV_HASROT]
    ldr w9, [x19, #8]
    str w9, [sp, #MV_GROUND]
    ANGLE s0, x19, 16
    ANGLE s1, x19, 24
    stp s0, s1, [sp, #MV_YAW]
    mov x0, sp
    bl go
9:  LEAVE
h_sync: ; v id, v path kind, [dddv], B at once, ddd, f yaw, f pitch, f head, B ground
    ENTER MV_SIZE
    mov x19, x0
    ldr w0, [x19]
    bl find_ent
    cbz x0, 9f
    mov x20, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    str xzr, [sp, #MV_STEPS]
    mov w9, #1
    str w9, [sp, #MV_HASPOS]
    str w9, [sp, #MV_HASROT]
    str w9, [sp, #MV_WHAT]
    ldr w9, [x19, #9*8]
    ldr w10, [x19, #10*8]
    stp w9, w10, [sp, #MV_YAW]
    ldr w9, [x19, #12*8]
    str w9, [sp, #MV_GROUND]
    ldp x9, x10, [x19, #6*8]
    stp x9, x10, [sp, #MV_END]
    ldr x9, [x19, #8*8]
    str x9, [sp, #MV_END+16]
    ldr w21, [x19, #2*8]
    cbz w21, 1f
    str w21, [sp, #MV_N]
    ldr w9, [x19, #5*8]
    str w9, [sp, #MV_NOW]
    lsl x0, x21, #5
    bl _rt_alloc
    str x0, [sp, #MV_STEPS]
    mov x5, x0
    ADR x0, p_step
    ldp x1, x2, [x19, #3*8]
    mov w3, w21
    ADR x4, sync_step
    mov x6, #0
    bl _play_each
    ldr x9, [sp, #MV_STEPS]
    add x9, x9, x21, lsl #5
    ldp x10, x11, [x9, #-32]
    stp x10, x11, [sp, #MV_END]
    ldr x10, [x9, #-16]
    str x10, [sp, #MV_END+16]
1:  ldp x9, x10, [sp, #MV_END]
    stp x9, x10, [x20, #RE_BASE]
    ldr x9, [sp, #MV_END+16]
    str x9, [x20, #RE_BASE+16]
    ldr w9, [x19, #11*8]            ; the head turns over three ticks
    str w9, [x20, #RE_HYAW]
    mov w9, #3
    str w9, [x20, #RE_HSTEPS]
    mov x0, sp
    bl go
    ldr x0, [sp, #MV_STEPS]
    bl _rt_free
9:  LEAVE
sync_step: ; (steps, {x, y, z, ticks}, index)
    add x0, x0, x2, lsl #5
    ldp q0, q1, [x1]
    stp q0, q1, [x0]
    ret
h_minecart: ; v id, [ddd ddd c c f]: the end of the track is where it glides to
    ENTER MV_SIZE + 64
    mov x19, x0
    ldr w0, [x19]
    bl find_ent
    cbz x0, 9f
    mov x20, x0
    ldr w3, [x19, #8]
    cbz w3, 9f
    ldp x1, x2, [x19, #16]
    ADR x0, p_cart
    ADR x4, cart_step
    add x5, sp, #MV_SIZE
    mov x6, #0
    bl _play_each
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w9, #1
    str w9, [sp, #MV_HASPOS]
    str w9, [sp, #MV_HASROT]
    ldp x9, x10, [sp, #MV_SIZE]
    stp x9, x10, [sp, #MV_END]
    ldr x9, [sp, #MV_SIZE+16]
    str x9, [sp, #MV_END+16]
    ldr x9, [sp, #MV_SIZE+48]
    str x9, [sp, #MV_YAW]
    ldr x21, [x20, #RE_EN]
    ldur q0, [sp, #MV_SIZE+24]
    str q0, [x21, #EN_VEL]
    ldr x9, [sp, #MV_SIZE+40]
    str x9, [x21, #EN_VEL+16]
    ldr w9, [x21, #EN_FLAGS]
    ubfx w9, w9, #1, #1
    str w9, [sp, #MV_GROUND]
    mov x0, sp
    bl go
9:  LEAVE
cart_step: ; keeps the last one: pos, movement, yaw, pitch
    ldp q0, q1, [x1]
    ldr q2, [x1, #32]
    stp q0, q1, [x0]
    str q2, [x0, #32]
    ANGLE s0, x1, 48
    ANGLE s1, x1, 56
    stp s0, s1, [x0, #48]
    ret
h_teleport_entity: ; v id, ddd, ddd, f yaw, f pitch, i relatives, B ground
    ENTER MV_SIZE + 16
    mov x19, x0
    ldr w0, [x19]
    bl find_ent
    cbz x0, 9f
    mov x20, x0
    ldr x21, [x20, #RE_EN]
    ldr w22, [x19, #9*8]
    bl ours
    mov w23, w0
    cbz w23, 1f                     ; what we move ourselves counts from where it is
    ldp d0, d1, [x21, #EN_POS]
    ldr d2, [x21, #EN_POS+16]
    stp d0, d1, [x20, #RE_BASE]
    str d2, [x20, #RE_BASE+16]
1:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w9, #1
    str w9, [sp, #MV_HASPOS]
    str w9, [sp, #MV_HASROT]
    mov w9, #2
    str w9, [sp, #MV_WHAT]
    ldr w9, [x19, #10*8]
    str w9, [sp, #MV_GROUND]
    ; relative to where the server last had it
    ldp d0, d1, [x20, #RE_BASE]
    ldr d2, [x20, #RE_BASE+16]
    ldp d3, d4, [x19, #8]
    ldr d5, [x19, #24]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    tst w22, #1
    fcsel d0, d0, d3, ne
    tst w22, #2
    fcsel d1, d1, d4, ne
    tst w22, #4
    fcsel d2, d2, d5, ne
    stp d0, d1, [sp, #MV_END]
    str d2, [sp, #MV_END+16]
    stp d0, d1, [x20, #RE_BASE]
    str d2, [x20, #RE_BASE+16]
    ldr s3, [x21, #EN_YAW]
    ldr s4, [x21, #EN_PITCH]
    ldr s5, [x19, #7*8]
    ldr s6, [x19, #8*8]
    fadd s0, s3, s5
    tst w22, #8
    fcsel s5, s0, s5, ne
    fadd s0, s4, s6
    tst w22, #16
    fcsel s6, s0, s6, ne
    stp s5, s6, [sp, #MV_YAW]
    ldp d0, d1, [x21, #EN_VEL]
    ldr d2, [x21, #EN_VEL+16]
    add x0, x19, #4*8
    mov w1, w22
    bl relative_velocity
    stp d0, d1, [x21, #EN_VEL]
    str d2, [x21, #EN_VEL+16]
    cbnz w23, 2f
    mov x0, sp
    bl go
    b 9f
2:  ldp d0, d1, [sp, #MV_END]
    ldr d2, [sp, #MV_END+16]
    ldp s3, s4, [sp, #MV_YAW]
    bl snap_vehicle
    mov x0, x21
    bl _play_vehicle_at
    bl send_vehicle
9:  LEAVE

; entity_at(x21 EN, x0 PosRot out)
entity_at:
    ldp x9, x10, [x21, #EN_POS]
    stp x9, x10, [x0]
    ldr x9, [x21, #EN_POS+16]
    str x9, [x0, #16]
    ldr w9, [x21, #EN_YAW]
    ldr w10, [x21, #EN_PITCH]
    stp w9, w10, [x0, #24]
    ret

; go(x0 MV, x20 RE): one move for an entity. remote_moved + stepped_move + SteppedInterpolation
go:
    ENTER 96
    mov x19, x0
    ldr x21, [x20, #RE_EN]
    bl ours
    cbnz w0, 9f                     ; the server only repeats what we have said
    ldr w9, [x19, #MV_GROUND]
    ldr w10, [x20, #RE_HOOK]
    cbz w10, 10f
    ldr w10, [x19, #MV_HASPOS]      ; a hook does not turn
    cbz w10, 9f
    cbnz w9, 10f                    ; one that rests stays so while it is not lifted: the flag can come a tick late
    ldr w10, [x21, #EN_FLAGS]
    tbz w10, #1, 10f
    ldr d0, [x21, #EN_POS+8]
    MOV64 x10, 0x3f50624dd2f1a9fc   ; 0.001
    fmov d1, x10
    fadd d0, d0, d1
    ldr d1, [x19, #MV_END+8]
    fcmp d1, d0
    cset w9, ls
10:
    ldr w10, [x21, #EN_FLAGS]
    bfi w10, w9, #1, #1             ; EF2_GROUND
    str w10, [x21, #EN_FLAGS]
    ; [sp] = the entity now, [sp+32] = where it heads
    mov x0, sp
    bl entity_at
    ldp q0, q1, [sp]
    ldr s2, [x20, #RE_REMAIN]
    fcmp s2, #0.0
    b.le 1f
    ldr q0, [x20, #RE_TARGET]
    ldr q1, [x20, #RE_TARGET+16]
1:  stp q0, q1, [sp, #32]
    ; [sp+64] = the new end: what the packet leaves out stays as it heads
    stp q0, q1, [sp, #64]
    ldr w9, [x19, #MV_HASPOS]
    cbz w9, 2f
    ldp x9, x10, [x19, #MV_END]
    stp x9, x10, [sp, #64]
    ldr x9, [x19, #MV_END+16]
    str x9, [sp, #80]
2:  ldr w9, [x19, #MV_HASROT]
    cbz w9, 3f
    ldr x9, [x19, #MV_YAW]
    str x9, [sp, #88]
3:  ldr w22, [x20, #RE_KIND]
    cmp w22, #2
    b.eq 8f
    ldr w23, [x20, #RE_STEPS]
    ldr w9, [x20, #RE_HOOK]
    cbz w9, 4f
    ldr s2, [x20, #RE_REMAIN]       ; a hook's steps do not start again for the same place
    fcmp s2, #0.0
    b.le 7f
    ldp d0, d1, [x20, #RE_TARGET]
    ldr d2, [x20, #RE_TARGET+16]
    ldp d3, d4, [sp, #64]
    ldr d5, [sp, #80]
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    b.eq 9f
    b 7f
4:  cmp w22, #1                     ; boats, carts, orbs: always anew, however far, also to the same place
    b.eq 7f
    ldr w9, [x19, #MV_WHAT]
    cbz w9, 5f
    mov x10, sp                     ; a sync counts from the entity, a teleport from its heading
    add x11, sp, #32
    cmp w9, #1
    csel x10, x10, x11, eq
    ldp d0, d1, [x10]
    ldr d2, [x10, #16]
    ldp d3, d4, [sp, #64]
    ldr d5, [sp, #80]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    MOV64 x9, 0x40b0000000000000    ; 64 blocks squared
    fmov d1, x9
    fcmp d0, d1
    b.gt 8f
5:  cbz w23, 8f
    ; unchanged?
    ldr s2, [x20, #RE_REMAIN]
    fcmp s2, #0.0
    b.le 6f
    ldp x9, x10, [x20, #RE_TARGET]
    ldp x11, x12, [sp, #64]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ldr x9, [x20, #RE_TARGET+16]
    ldr x11, [sp, #80]
    ccmp x9, x11, #0, eq
    b.ne 6f
    ldp s0, s1, [x20, #RE_TARGET+24]
    ldp s2, s3, [sp, #88]
    fcmp s0, s2
    fccmp s1, s3, #0, eq
    b.eq 9f
6:  ldr w9, [x19, #MV_N]
    ldr w10, [x19, #MV_NOW]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.eq 61f
    bl cancel
61: ldr s2, [x20, #RE_REMAIN]
    fcmp s2, #0.0
    b.gt 62f
    ldp q0, q1, [sp]
    str q0, [x20, #RE_LAST]
    str q1, [x20, #RE_LAST+16]
62: ldp x9, x10, [x20, #RE_TARGET]
    ldp x11, x12, [sp, #64]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ldr x9, [x20, #RE_TARGET+16]
    ldr x11, [sp, #80]
    ccmp x9, x11, #0, eq
    b.eq 63f
    ldr w9, [x19, #MV_N]
    cbz w9, 63f
    bl add_steps
    b 7f
63: add x0, sp, #64
    ldr w1, [x20, #RE_INTERVAL]
    bl add_step
7:  ldp q0, q1, [sp, #64]
    str q0, [x20, #RE_TARGET]
    str q1, [x20, #RE_TARGET+16]
    scvtf s0, w23
    str s0, [x20, #RE_REMAIN]
    LEAVE
8:  ; put there at once, the previous state too
    bl cancel
    add x0, sp, #64
    bl place
    ldp x9, x10, [x21, #EN_POS]
    ldr x11, [x21, #EN_POS+16]
    ldr w12, [x21, #EN_YAW]
    ldr w13, [x21, #EN_PITCH]
    cbz w22, 81f                    ; an entity that never glides keeps its last tick for drawing
    ldr w14, [x19, #MV_WHAT]
    cbz w14, 9f
81: stp x9, x10, [x21, #EN_PREV]
    str x11, [x21, #EN_PREV+16]
    str w12, [x21, #EN_PYAW]
    str w13, [x21, #EN_PPITCH]
9:  LEAVE
cancel: ; (x20 RE). Leaf
    str wzr, [x20, #RE_QLEN]
    str wzr, [x20, #RE_QHEAD]
    stp wzr, wzr, [x20, #RE_TOTAL]
    ret
; place(x0 PosRot, x21 EN): place_interpolated: yaw the short way, pitch clamped
place:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldp x9, x10, [x0]
    stp x9, x10, [x21, #EN_POS]
    ldr x9, [x0, #16]
    str x9, [x21, #EN_POS+16]
    ldr s0, [x0, #24]
    ldr s1, [x21, #EN_YAW]
    fsub s0, s0, s1
    bl wrap
    ldr s1, [x21, #EN_YAW]
    fadd s0, s1, s0
    str s0, [x21, #EN_YAW]
    ldr x0, [sp, #16]
    ldr s0, [x0, #28]
    MOV32 w9, 0x43b40000
    fmov s1, w9
    bl _fmodf
    bl clamp90
    str s0, [x21, #EN_PITCH]
    mov x0, x21
    bl _ent_moved
    ldp x29, x30, [sp], #32
    ret
; add_step(x0 PosRot, w1 ticks, x20 RE)
add_step:
    ENTER
    mov x19, x0
    mov w22, w1
    ldp w9, w10, [x20, #RE_QHEAD]   ; head, length
    ldr w11, [x20, #RE_QCAP]
    add w12, w9, w10
    cmp w12, w11
    b.lo 3f
    ; no room behind: a queue twice as long, from its start
    add w23, w10, #1
    lsl w23, w23, #1
    cmp w23, #8
    mov w9, #8
    csel w23, w23, w9, gt
    mov w9, #QE_SIZE
    umull x0, w23, w9
    bl _rt_alloc
    mov x24, x0
    ldr x1, [x20, #RE_Q]
    ldp w9, w10, [x20, #RE_QHEAD]
    mov w11, #QE_SIZE
    umaddl x1, w9, w11, x1
    umull x2, w10, w11
    cbz x2, 2f
    bl _memcpy
2:  ldr x0, [x20, #RE_Q]
    bl _rt_free
    str x24, [x20, #RE_Q]
    str w23, [x20, #RE_QCAP]
    str wzr, [x20, #RE_QHEAD]
    ldr w12, [x20, #RE_QLEN]
3:  ldr x9, [x20, #RE_Q]
    mov w11, #QE_SIZE
    umaddl x9, w12, w11, x9
    ldp q0, q1, [x19]
    stp q0, q1, [x9]
    scvtf s0, w22
    str s0, [x9, #QE_WEIGHT]
    ldr s1, [x20, #RE_TOTAL]
    fadd s1, s1, s0
    str s1, [x20, #RE_TOTAL]
    ldr w9, [x20, #RE_QLEN]
    add w9, w9, #1
    str w9, [x20, #RE_QLEN]
    LEAVE
; add_steps: the steps of the move at x19 to the new end (go's frame at x0), turning along
add_steps:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, sp, #16
    bl add_steps1
    ldp x29, x30, [sp], #16
    ret
add_steps1: ; x0 = go's [sp]: +88 yaw, pitch
    ENTER 32
    mov x24, x0
    ldr w22, [x19, #MV_N]
    ldr x23, [x19, #MV_STEPS]
    ldp s8, s9, [x20, #RE_TARGET+24]
    ldp s10, s11, [x24, #88]
    mov x9, x23                     ; total ticks
    mov w10, w22
    mov x25, #0
1:  ldrsw x11, [x9, #24]
    add x25, x25, x11
    add x9, x9, #32
    subs w10, w10, #1
    b.ne 1b
    mov x26, #0
2:  ldrsw x11, [x23, #24]
    add x26, x26, x11
    fmov s12, s10
    fmov s13, s11
    fcmp s8, s10
    fccmp s9, s11, #0, eq
    b.eq 3f
    fmov s14, #1.0
    cbz x25, 21f
    scvtf s14, x26
    scvtf s0, x25
    fdiv s14, s14, s0
21: fsub s0, s10, s8
    bl wrap
    fmul s0, s14, s0
    fadd s12, s8, s0
    fsub s0, s11, s9
    fmul s0, s14, s0
    fadd s13, s9, s0
3:  ldp x9, x10, [x23]
    stp x9, x10, [sp]
    ldr x9, [x23, #16]
    str x9, [sp, #16]
    stp s12, s13, [sp, #24]
    mov x0, sp
    ldr w1, [x23, #24]
    bl add_step
    add x23, x23, #32
    subs w22, w22, #1
    b.ne 2b
    LEAVE

; lerp3(x9 from+to f64[3], x10 to, d0 share): from += (to - from) * share
lerp3:
    mov w11, #3
1:  ldr d1, [x9]
    ldr d2, [x10], #8
    fsub d2, d2, d1
    fmul d2, d2, d0
    fadd d1, d1, d2
    str d1, [x9], #8
    subs w11, w11, #1
    b.ne 1b
    ret

; interpolate(x20 RE, x21 EN) -> 1 with RE_LAST where it is now, 0 when nothing is left to do. One tick
interpolate:
    ENTER
    ldr s8, [x20, #RE_REMAIN]
    fcmp s8, #0.0
    b.gt 1f
    bl cancel
    mov w0, #0
    LEAVE
1:  ldr w9, [x20, #RE_KIND]
    cbnz w9, 5f
    ; weighted: this tick's share of everything that is queued
    ldr s9, [x20, #RE_TOTAL]
    fdiv s10, s9, s8                ; moved
    fsub s9, s9, s10
    str s9, [x20, #RE_TOTAL]
    fmov s0, #1.0
    fsub s8, s8, s0
    str s8, [x20, #RE_REMAIN]
2:  ldp w9, w10, [x20, #RE_QHEAD]
    cbz w10, 4f
    ldr x22, [x20, #RE_Q]
    mov w11, #QE_SIZE
    umaddl x22, w9, w11, x22
    ldr s11, [x22, #QE_WEIGHT]
    fcmp s10, s11
    b.lo 3f
    fsub s10, s10, s11
    ldp q0, q1, [x22]
    str q0, [x20, #RE_LAST]
    str q1, [x20, #RE_LAST+16]
    add w9, w9, #1
    sub w10, w10, #1
    stp w9, w10, [x20, #RE_QHEAD]
    b 2b
3:  fdiv s12, s10, s11
    fcmp s12, #0.0
    b.le 31f
    add x9, x20, #RE_LAST
    mov x10, x22
    fcvt d0, s12
    bl lerp3
    ldp s13, s14, [x20, #RE_LAST+24]
    ldr s0, [x22, #24]
    fsub s0, s0, s13
    bl wrap
    fmul s0, s12, s0
    fadd s13, s13, s0
    ldr s0, [x22, #28]
    fsub s0, s0, s14
    fmul s0, s12, s0
    fadd s14, s14, s0
    stp s13, s14, [x20, #RE_LAST+24]
31: fsub s11, s11, s10
    str s11, [x22, #QE_WEIGHT]
    mov w0, #1
    LEAVE
4:  bl cancel
    mov w0, #1
    LEAVE
5:  ; linear over the ticks that are left: `step` and lerp_yaw_step of tick_entities.rs and
    ; remote_objects.rs. The pitch stays. It moves the entity itself and answers 0
    fcvt d9, s8
    mov w9, #3
    add x10, x20, #RE_TARGET
    add x11, x21, #EN_POS
51: ldr d0, [x10], #8
    ldr d1, [x11]
    fsub d0, d0, d1
    fdiv d0, d0, d9
    fadd d1, d1, d0
    str d1, [x11], #8
    subs w9, w9, #1
    b.ne 51b
    ldr s0, [x20, #RE_TARGET+24]
    ldr s1, [x21, #EN_YAW]
    fsub s0, s0, s1
    bl wrap
    fmov s1, #1.0
    fdiv s1, s1, s8
    fmul s0, s1, s0
    ldr s1, [x21, #EN_YAW]
    fadd s1, s1, s0
    str s1, [x21, #EN_YAW]
    fmov s0, #1.0
    fsub s8, s8, s0
    str s8, [x20, #RE_REMAIN]
    mov x0, x21
    bl _ent_moved
    mov w0, #0
    LEAVE

; _play_tick_entities(): one client tick for every remote entity (tick_entities.rs): previous state,
; age, hurt, death and swing counters, movement, head, body, walk animation
FN _play_tick_entities
    ENTER
    ADR x19, ents
    mov w22, #1024
1:  ldr x20, [x19], #8
2:  cbz x20, 3f
    ldr x21, [x20, #RE_EN]
    bl tick_ent
    ldr x20, [x20]
    b 2b
3:  subs w22, w22, #1
    b.ne 1b
    LEAVE
tick_ent: ; (x20 RE, x21 EN)
    ENTER 16
    bl ours                         ; ridewire.s has moved it in this tick
    mov w24, w0
    cbnz w24, 11f
    ldp x9, x10, [x21, #EN_POS]
    stp x9, x10, [x21, #EN_PREV]
    ldr x9, [x21, #EN_POS+16]
    str x9, [x21, #EN_PREV+16]
    ldp q0, q1, [x21, #EN_YAW - 8]  ; yaw pitch head body -> their previous values
    ldr w9, [x21, #EN_YAW]
    str w9, [x21, #EN_PYAW]
    ldr w9, [x21, #EN_PITCH]
    str w9, [x21, #EN_PPITCH]
    ldr w9, [x21, #EN_HEADYAW]
    str w9, [x21, #EN_PHEADYAW]
    ldr w9, [x21, #EN_BODYYAW]
    str w9, [x21, #EN_PBODYYAW]
11: ldr w9, [x21, #EN_LIMBSPD]
    str w9, [x21, #EN_LIMBPSPD]
    ldr w9, [x21, #EN_AGE]
    add w9, w9, #1
    str w9, [x21, #EN_AGE]
    ldr w9, [x21, #EN_HURTTIME]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x21, #EN_HURTTIME]
1:  ldr w23, [x20, #RE_KIND]
    ldr s0, [x21, #EN_HEALTH]
    fcmp s0, #0.0
    b.gt 2f
    ldr s1, [x21, #EN_MAXHP]
    fcmp s1, #0.0
    b.le 2f
    ldr w9, [x21, #EN_DEATHTIME]
    add w9, w9, #1
    str w9, [x21, #EN_DEATHTIME]
2:  ldr w9, [x21, #EN_SWING]        ; ticks | length << 8 | kind << 16 | hand << 18, as entmodel.s reads it
    cbz w9, 3f
    and w10, w9, #0xFF
    add w10, w10, #1                ; 255 when it came: the first tick is 0 (ai.rs tick_swing)
    bfi w9, w10, #0, #8
    and w10, w10, #0xFF
    ubfx w11, w9, #8, #8
    cmp w10, w11
    csel w9, w9, wzr, ls
    str w9, [x21, #EN_SWING]
3:  cbz w24, 31f
    bl cancel
    str wzr, [x20, #RE_HSTEPS]
    b 5f
31: cmp w23, #2
    b.eq 4f
    bl interpolate
    cbz w0, 4f
    add x0, x20, #RE_LAST
    bl place
4:  ldr w22, [x20, #RE_HSTEPS]
    cmp w22, #0
    b.le 5f
    ldr s0, [x20, #RE_HYAW]
    ldr s1, [x21, #EN_HEADYAW]
    fsub s0, s0, s1
    bl wrap
    scvtf s1, w22
    fdiv s0, s0, s1
    ldr s1, [x21, #EN_HEADYAW]
    fadd s1, s1, s0
    str s1, [x21, #EN_HEADYAW]
    sub w22, w22, #1
    str w22, [x20, #RE_HSTEPS]
5:  cbnz w23, 9f
    ; living: body and legs follow the way it went
    ldr d8, [x21, #EN_POS]
    ldr d0, [x21, #EN_PREV]
    fsub d8, d8, d0
    ldr d9, [x21, #EN_POS+16]
    ldr d0, [x21, #EN_PREV+16]
    fsub d9, d9, d0
    ADR x9, g
    ldr w9, [x9, #G_PLAYER]
    ldr w10, [x21, #EN_TYPE]
    cmp w9, w10
    b.eq 6f
    cbnz w24, 7f
    ldr s0, [x21, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 7f
    bl turn_mob
    b 7f
6:  bl turn_player
7:  fmov d0, d8
    fmov d1, d9
    bl _hypot
    fcvt s0, d0
    fmov s1, #4.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    ldp s1, s2, [x21, #EN_LIMB]     ; position, speed
    fsub s0, s0, s2
    MOV32 w9, 0x3ecccccd            ; 0.4
    fmov s3, w9
    fmul s0, s0, s3
    fadd s2, s2, s0
    fadd s1, s1, s2
    stp s1, s2, [x21, #EN_LIMB]
9:  LEAVE

; rotate_if(s0 value, s1 target, s2 max) -> s0: target - clamp(wrap(target - value), -max, max)
rotate_if:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s1, s2, [sp, #16]
    fsub s0, s1, s0
    bl wrap
    ldp s1, s2, [sp, #16]
    fminnm s0, s0, s2
    fneg s2, s2
    fmaxnm s0, s0, s2
    fsub s0, s1, s0
    ldp x29, x30, [sp], #32
    ret
; mobs/control.rs body_rotation_tick with the usual limit of 75 degrees. d8 d9 = the way it went
turn_mob:
    PUSH
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    ADR x9, arrived
    ldr d1, [x9]
    MOV32 w9, 0x42960000            ; 75
    fmov s2, w9
    fcmp d0, d1
    b.gt 1f
    ldr s0, [x21, #EN_HEADYAW]
    ldr s1, [x20, #RE_LHEAD]
    fabd s1, s0, s1
    fmov s3, #15.0
    fcmp s1, s3
    b.gt 2f
    ldr w9, [x20, #RE_HTIME]
    add w9, w9, #1
    str w9, [x20, #RE_HTIME]
    subs w9, w9, #10
    b.le 9f
    scvtf s1, w9
    fmov s3, #10.0
    fdiv s1, s1, s3
    fmov s3, #1.0
    fminnm s1, s1, s3
    fsub s1, s3, s1
    fmul s2, s2, s1
    fmov s1, s0
    b 3f
1:  ldr s1, [x21, #EN_YAW]
    str s1, [x21, #EN_BODYYAW]
    ldr s0, [x21, #EN_HEADYAW]
    bl rotate_if
    str s0, [x21, #EN_HEADYAW]
    str s0, [x20, #RE_LHEAD]
    str wzr, [x20, #RE_HTIME]
    POP
2:  str wzr, [x20, #RE_HTIME]
    str s0, [x20, #RE_LHEAD]
    fmov s1, s0
3:  ldr s0, [x21, #EN_BODYYAW]
    bl rotate_if
    str s0, [x21, #EN_BODYYAW]
9:  POP
; remote/mod.rs remote_player_head_turn
turn_player:
    ENTER
    ldr s10, [x21, #EN_BODYYAW]     ; target
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    fcvt s0, d0
    MOV32 w9, 0x3b23d70b            ; 0.0025000002
    fmov s1, w9
    fcmp s0, s1
    b.le 2f
    fmov d0, d9
    fmov d1, d8
    bl _atan2
    fcvt s0, d0
    MOV32 w9, 0x42652ee1            ; f32 to_degrees
    fmov s1, w9
    fmul s0, s0, s1
    MOV32 w9, 0x42b40000
    fmov s1, w9
    fsub s10, s0, s1
    ldr s0, [x21, #EN_YAW]
    bl wrap
    fabd s0, s0, s10
    MOV32 w9, 0x42be0000            ; 95
    fmov s1, w9
    MOV32 w9, 0x43848000            ; 265
    fmov s2, w9
    fcmp s0, s1
    b.le 2f
    fcmp s0, s2
    b.ge 2f
    MOV32 w9, 0x43340000
    fmov s1, w9
    fsub s10, s10, s1
2:  ldr w9, [x21, #EN_SWING]
    and w9, w9, #0xFF
    ldr s0, [x21, #EN_YAW]
    cmp w9, #0
    fcsel s10, s0, s10, gt
    ldr s11, [x21, #EN_BODYYAW]
    fsub s0, s10, s11
    bl wrap
    MOV32 w9, 0x3e99999a            ; 0.3
    fmov s1, w9
    fmul s0, s0, s1
    fadd s11, s11, s0
    ldr s0, [x21, #EN_YAW]
    fsub s0, s0, s11
    bl wrap
    fabs s1, s0
    MOV32 w9, 0x42480000            ; 50
    fmov s2, w9
    fcmp s1, s2
    b.le 3f
    fneg s3, s2
    fcmp s0, #0.0
    fcsel s2, s3, s2, lt
    fsub s0, s0, s2
    fadd s11, s11, s0
3:  str s11, [x21, #EN_BODYYAW]
    LEAVE
.section __TEXT,__const
.p2align 3
arrived: .double 2.500000277905201e-7
.text

; ---------------------------------------------------------------- the other entity packets
h_head: ; v id, c yaw
    PUSH
    mov x11, x0
    ldr w0, [x0]
    bl find_ent
    cbz x0, 1f
    ANGLE s0, x11, 8
    str s0, [x0, #RE_HYAW]
    mov w9, #3
    str w9, [x0, #RE_HSTEPS]
1:  POP
h_add_motion:
    mov w1, #1
    b motion
h_motion: ; v id, L velocity
    mov w1, #0
motion:
    PUSH
    mov x11, x0
    ADR x12, _play_me
    ldr w9, [x0]
    ldr w10, [x12, #PM_ID]
    add x13, x12, #PM_VEL
    mov w14, #1
    cmp w9, w10
    b.eq 1f
    mov w0, w9
    bl find_ent
    cbz x0, 9f
    ldr x13, [x0, #RE_EN]
    add x13, x13, #EN_VEL
    mov w14, #0
1:  ldp d0, d1, [x11, #8]
    ldr d2, [x11, #24]
    cbz w1, 2f
    ldp d3, d4, [x13]
    ldr d5, [x13, #16]
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
2:  stp d0, d1, [x13]
    str d2, [x13, #16]
    cbz w14, 9f
    mov w1, #PV_VELOCITY
    CALL PCB_MOVED
9:  POP
h_projectile: ; v id, d power: the direction it flies in is kept, only its push changes
    ret
h_hurt: ; v id, f yaw
    PUSH
    ADR x12, _play_me
    ldr w9, [x0]
    ldr w10, [x12, #PM_ID]
    cmp w9, w10
    b.ne 1f
    ldr w9, [x0, #8]
    str w9, [x12, #PM_HURTYAW]
    POP
1:  mov w0, w9
    bl find_ent
    cbz x0, 2f
    ldr x9, [x0, #RE_EN]
    mov w10, #10
    str w10, [x9, #EN_HURTTIME]
2:  POP
h_damage: ; v id, v type, cause, direct, ?ddd: limbs jerk, red for ten ticks
    PUSH
    ldr w0, [x0]
    ADR x12, _play_me
    ldr w10, [x12, #PM_ID]
    cmp w0, w10
    b.ne 1f
    ADR x9, cb
    ldr x9, [x9, #PCB_VT]
    cbz x9, 2f
    mov w10, #10
    str w10, [x9, #VT_HURTTIME]
    POP
1:  bl find_ent
    cbz x0, 2f
    ldr x9, [x0, #RE_EN]
    fmov s0, #1.5
    str s0, [x9, #EN_LIMBSPD]
    mov w10, #10
    str w10, [x9, #EN_HURTTIME]
2:  POP
h_entity_event: ; i id, c event: 3 = it died. Everything else is the listener's
    PUSH
    ldr w10, [x0, #8]
    ldr w0, [x0]
    cmp w10, #3
    b.ne 1f
    str x10, [sp, #-16]!
    bl find_ent
    add sp, sp, #16
    cbz x0, 1f
    ldr x9, [x0, #RE_EN]
    str wzr, [x9, #EN_HEALTH]
1:  POP
h_swing: ; v id, v hand, v kind, v duration
    PUSH
    mov x11, x0
    ldr w0, [x0]
    bl find_ent
    cbz x0, 1f
    ldr x9, [x0, #RE_EN]
    ldr w12, [x9, #EN_SWING]        ; LivingEntity.swing: not in the first half of the last one (ai.rs start_swing)
    cbz w12, 2f
    and w13, w12, #0xFF
    ubfx w12, w12, #9, #7           ; half its length
    add w13, w13, #1
    and w13, w13, #0xFF
    cbz w13, 2f
    cmp w13, w12
    b.ls 1f
2:  ldr w10, [x11, #24]
    mov w12, #254
    cmp w10, #1
    csinc w10, w10, wzr, ge
    cmp w10, w12
    csel w10, w10, w12, ls
    mov w13, #0xFF
    bfi w13, w10, #8, #8
    ldr w10, [x11, #16]             ; 0 none, 1 as ever, 2 a jab
    mov w12, #1
    cmp w10, #2
    csel w10, w10, w12, ls
    bfi w13, w10, #16, #2
    ldr w10, [x11, #8]
    cmp w10, #1
    cset w10, eq
    bfi w13, w10, #18, #1
    str w13, [x9, #EN_SWING]
1:  POP
h_take: ; v item, v player, v amount: the stack shrinks, gone when empty. Runs after the listener, which
    ; still finds the item to draw its way to the player
    PUSH
    mov x11, x0
    ldr w0, [x0]
    bl find_ent
    cbz x0, 1f
    ldr x9, [x0, #RE_EN]
    ldr w10, [x9, #EN_STACK + SK_COUNT]
    ldr w12, [x11, #16]
    subs w10, w10, w12
    csel w10, wzr, w10, lt
    str w10, [x9, #EN_STACK + SK_COUNT]
    cbnz w10, 1f
    ldr w0, [x11]
    bl drop_ent
1:  POP
h_passengers: ; v vehicle, [v]
    ENTER
    mov x19, x0
    ADR x20, _play_me
    str wzr, [sp, #-16]!
    ldr w3, [x19, #8]
    ldp x1, x2, [x19, #16]
    ADR x0, p_v
    ADR x4, is_me
    mov x5, sp
    mov x6, #0
    bl _play_each
    ldr w21, [sp], #16
    ldr w9, [x20, #PM_VEHICLE]
    ldr w10, [x19]
    cbz w21, 1f
    cmp w9, w10
    b.eq 9f
    str w10, [x20, #PM_VEHICLE]
    b 2f
1:  cmp w9, w10
    b.ne 9f
    mov w9, #-1
    str w9, [x20, #PM_VEHICLE]
    str wzr, [x20, #PM_DRIVING]
2:  mov w1, #PS_RIDE
    ldrsw x2, [x20, #PM_VEHICLE]
    bl state
9:  LEAVE
is_me:
    ldr w9, [x1]
    ADR x10, _play_me
    ldr w10, [x10, #PM_ID]
    cmp w9, w10
    b.ne 1f
    mov w9, #1
    str w9, [x0]
1:  ret

; slot_at(x0 bytes, x1 len, x2 SK out)
slot_at:
    ENTER RB_SIZE
    mov x19, x2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nb_init
    mov x0, sp
    mov x1, x19
    bl _nb_slot
    mov x0, x19
    bl _iw_item                     ; its components under their saved names as well
    LEAVE
; put_stack(x0 SK where, x1 SK new): the new one moves in, the old one is let go
put_stack:
    PUSH
    ldr x9, [x0, #SK_COMP]
    ldp q0, q1, [x1]
    stp q0, q1, [x0]
    mov x0, x9
    bl _item_comp_release
    POP

h_equipment: ; v id, e: slots 0 main hand, 1 off hand, 2 feet, 3 legs, 4 chest, 5 head, 6 body, 7 saddle
    ENTER RB_SIZE + SK_SIZE
    mov x19, x0
    ldr w0, [x19]
    bl find_ent
    cbz x0, 9f
    ldr x20, [x0, #RE_EN]
    ldp x1, x2, [x19, #8]
    mov x0, sp
    bl _nb_init
1:  mov x0, sp
    bl _nb_u8
    mov w21, w0
    mov x0, sp
    add x1, sp, #RB_SIZE
    bl _nb_slot
    add x0, sp, #RB_SIZE
    bl _iw_item
    and w22, w21, #127
    cmp w22, #6
    b.hi 2f
    mov w9, #4                      ; what it wears on its body lies where entmodel.s looks for it
    csel w22, w9, w22, eq
    add x0, x20, #EN_EQUIP
    add x0, x0, x22, lsl #5
    add x1, sp, #RB_SIZE
    bl put_stack
    b 3f
2:  ldr x0, [sp, #RB_SIZE + SK_COMP]
    bl _item_comp_release
3:  tbnz w21, #7, 1b
9:  LEAVE

; Entity data. What every entity has is applied to the EN; each entry also goes to PCB_META
h_data: ; v id, E
    ENTER RB_SIZE + SK_SIZE + MAXF*8
    mov x19, x0
    ldr w0, [x19]
    mov x20, #0
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
    cmp w9, w0
    b.eq 1f
    bl find_ent
    cbz x0, 9f
    mov x26, x0
    ldr x20, [x0, #RE_EN]
1:  ldp x1, x2, [x19, #8]
    mov x0, sp
    bl _nb_init
2:  ldp x9, x10, [sp]
    cmp x9, x10
    b.hs 9f
    mov x0, sp
    bl _nb_u8
    mov w21, w0
    mov x0, sp
    bl _nb_varint
    mov w22, w0
    ADR x9, serializers
    ldr x1, [x9, w22, uxtw #3]
    mov x0, sp
    add x2, sp, #RB_SIZE + SK_SIZE
    mov x3, #0
    bl decode
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 9f
    cbz x20, 6f
    ldr x9, [sp, #RB_SIZE + SK_SIZE]
    ldr w10, [x20, #EN_FLAGS]
    cbz w21, 3f
    cmp w21, #1
    b.ne 21f
    cmp w22, #1
    b.ne 6f
    str w9, [x20, #EN_AIR]
    b 6f
21: cmp w21, #5
    b.ne 22f
    bfi w10, w9, #6, #1             ; EF2_NOGRAV
    str w10, [x20, #EN_FLAGS]
    b 6f
22: cmp w21, #8
    b.ne 23f
    cmp w22, #7                     ; the stack of a dropped item
    b.ne 6f
24: ldp x0, x1, [sp, #RB_SIZE + SK_SIZE]
    add x2, sp, #RB_SIZE
    bl slot_at
    add x0, x20, #EN_STACK
    add x1, sp, #RB_SIZE
    bl put_stack
    b 6f
23: cmp w21, #23                    ; the stack of an item display
    ccmp w22, #7, #0, eq
    b.eq 24b
    cmp w21, #9
    b.ne 6f
    cmp w22, #7                     ; the item in a frame
    b.eq 24b
    cmp w22, #3                     ; health of the living
    b.ne 6f
    ldr w11, [x26, #RE_KIND]
    ldr s0, [x20, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 6f
    str w9, [x20, #EN_HEALTH]
    b 6f
3:  ; shared flags: 1 fire, 2 crouch, 8 sprint, 32 invisible, 64 glowing
    ubfx w11, w9, #1, #1
    bfi w10, w11, #11, #1           ; EF2_SNEAK
    ubfx w11, w9, #3, #1
    bfi w10, w11, #12, #1           ; EF2_SPRINT
    ubfx w11, w9, #5, #1
    bfi w10, w11, #13, #1           ; EF2_INVISIBLE
    ubfx w11, w9, #6, #1
    bfi w10, w11, #14, #1           ; EF2_GLOWING
    str w10, [x20, #EN_FLAGS]
    and w11, w9, #1
    str w11, [x20, #EN_FIRE]
6:  mov x1, x20
    mov w2, w21
    mov w3, w22
    add x4, sp, #RB_SIZE + SK_SIZE
    CALL PCB_META
    b 2b
9:  LEAVE

; ================================================================ containers
; slot(w1 container, w2 slot, x3 SK*): tells the game and keeps the inventory. Consumes the stack
give_slot:
    ENTER
    mov w19, w1
    mov w20, w2
    mov x21, x3
    ADR x22, _play_me
    ldr w4, [x22, #PM_ISTATE]
    cbz w19, 1f
    ldr w4, [x22, #PM_MSTATE]
1:  CALL PCB_SLOT
    ADR x9, cb
    ldr x22, [x9, #PCB_IV]
    cbz x22, 3f
    mov w0, w20
    cbz w19, 2f                     ; 0: the inventory's own window
    cmn w19, #2                     ; -2: inventory numbering
    b.ne 3f
    cmp w20, #41
    b.hs 3f
    b 21f
2:  bl _play_inv_slot
    tbnz w0, #31, 3f
21: ubfiz x0, x0, #5, #32
    add x0, x0, x22
    mov x1, x21
    bl put_stack
    ldr w9, [x22, #IV_CHANGED]
    add w9, w9, #1
    str w9, [x22, #IV_CHANGED]
    LEAVE
3:  ldr x0, [x21, #SK_COMP]
    bl _item_comp_release
    LEAVE

; _play_inv_slot(w0 slot of window 0) -> w0 IV slot, -1 for the crafting slots (0..4)
FN _play_inv_slot
    mov w9, w0
    mov w0, #-1
    cmp w9, #5
    b.lo 9f
    cmp w9, #45
    b.hi 9f
    b.eq 3f
    cmp w9, #9
    b.lo 1f
    mov w0, w9
    subs w9, w9, #36
    csel w0, w9, w0, hs
    ret
1:  mov w10, #44                    ; 5 head .. 8 feet -> 39 .. 36
    sub w0, w10, w9
    ret
3:  mov w0, #40
9:  ret

h_open: ; v container, v menu type, N title
    PUSH
    ldr w9, [x0]
    ADR x10, _play_me
    str w9, [x10, #PM_MENU]
    str wzr, [x10, #PM_MSTATE]
    ldp x2, x3, [x0, #16]
    mov w1, #PT_MENU
    bl say
    ADR x10, _play_me
    ldrsw x2, [x10, #PM_MENU]
    mov w1, #PS_MENU
    bl state
    POP
h_mount_open: ; v container, v columns, i entity
    PUSH
    ldrsw x2, [x0]
    ADR x10, _play_me
    str w2, [x10, #PM_MENU]
    str wzr, [x10, #PM_MSTATE]
    mov w1, #PS_MENU
    bl state
    POP
h_close:
    PUSH
    ADR x10, _play_me
    str wzr, [x10, #PM_MENU]
    mov w1, #PS_MENU
    mov x2, #0
    bl state
    POP
; w9 = container -> eq when it is the inventory or the open one, its state id becomes w10
known:
    ADR x11, _play_me
    cbz w9, 1f
    ldr w12, [x11, #PM_MENU]
    cmp w9, w12
    b.ne 2f
    str w10, [x11, #PM_MSTATE]
    ret
1:  str w10, [x11, #PM_ISTATE]
    cmp w9, w9
2:  ret
h_content: ; v container, v state, [K], K carried
    ENTER SK_SIZE
    mov x19, x0
    ldr w9, [x19]
    ldr w10, [x19, #8]
    bl known
    b.ne 9f
    ADR x0, p_K
    ldp x1, x2, [x19, #24]
    ldr w3, [x19, #16]
    ADR x4, one_slot
    mov x5, x19
    mov x6, #0
    bl _play_each
    ldp x0, x1, [x19, #40]
    b carried
one_slot: ; (packet fields, {bytes, len}, index)
    ENTER SK_SIZE
    mov x19, x0
    mov w20, w2
    ldp x0, x1, [x1]
    mov x2, sp
    bl slot_at
    ldr w1, [x19]
    mov w2, w20
    mov x3, sp
    bl give_slot
    LEAVE
h_cursor: ; K
    ENTER SK_SIZE
    ldp x0, x1, [x0]
carried:
    mov x2, sp
    bl slot_at
    mov w1, #-1
    mov w2, #-1
    mov x3, sp
    bl give_slot
9:  LEAVE
h_slot: ; v container, v state, h slot, K
    ENTER SK_SIZE
    mov x19, x0
    ldr w9, [x19]
    ldr w10, [x19, #8]
    bl known
    b.ne 9f
    ldp x0, x1, [x19, #24]
    mov x2, sp
    bl slot_at
    ldr w1, [x19]
    ldr w2, [x19, #16]
    mov x3, sp
    bl give_slot
9:  LEAVE
h_invslot: ; v slot (0..35, 36..39 armour from the feet, 40 off hand), K
    ENTER SK_SIZE
    mov x19, x0
    ldp x0, x1, [x19, #8]
    mov x2, sp
    bl slot_at
    mov w1, #-2
    ldr w2, [x19]
    mov x3, sp
    bl give_slot
    LEAVE

; ================================================================ what the player does
; _play_select(w0 hotbar slot): the packet goes out with the next tick or action
FN _play_select
    cmp w0, #8
    b.hi 1f
    ADR x9, _play_me
    str w0, [x9, #PM_SEL]
1:  ret
; ensureHasSentCarriedItem
send_held:
    PUSH
    ADR x9, _play_me
    ldr w1, [x9, #PM_SEL]
    ADR x10, g
    ldr w11, [x10, #G_SENTSEL]
    cmp w1, w11
    b.eq 1f
    str w1, [x10, #G_SENTSEL]
    str x1, [sp, #-16]!
    SEND_BEGIN
    ldr x1, [sp], #16
    W u16
    SEND_END 52+2
1:  POP

; _play_tick_start(): first thing in a tick: the held slot, and PlayerLoaded once the world is there
; -> w0 1 when the player may move (the world has loaded), 0 while loading or without a world
FN _play_tick_start
    ENTER
    ADR x19, _play_me
    ADR x20, g
    ldr w21, [x19, #PM_FLAGS]
    tbz w21, #5, 8f                 ; PMF_WORLD
    tbnz w21, #6, 7f                ; PMF_LOADED
    ; loading: wait for the server's word (at most 30 s), then for the player's own chunk
    bl _rt_time_ns
    ldr x9, [x20, #G_LOADT]
    sub x0, x0, x9
    MOV64 x9, 30000000000
    cmp x0, x9
    b.hs 6f
    tbz w21, #7, 8f                 ; PMF_CHUNKS
    ldr w9, [x19, #PM_MODE]
    cmp w9, #3
    b.eq 6f                         ; spectators do not wait
    tbnz w21, #9, 6f                ; nor do the dead
    ldr x9, [x19, #PM_LVL]
    cbz x9, 1f
    ldr d0, [x19, #PM_POS+8]        ; nor anyone outside of the build height
    fcvtms w10, d0
    ldp w11, w12, [x9]
    subs w10, w10, w11
    b.lt 6f
    cmp w10, w12
    b.ge 6f
1:  ADR x9, cb
    ldp x0, x10, [x9]
    ldr x9, [x9, #PCB_HAVE]
    cbz x9, 2f
    ldr d0, [x19, #PM_POS]
    ldr d1, [x19, #PM_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    asr w1, w1, #4
    asr w2, w2, #4
    blr x9
    cbz w0, 8f
    b 6f
2:  tbz w21, #8, 8f                 ; PMF_OWNCHUNK
6:  orr w21, w21, #PMF_LOADED
    str w21, [x19, #PM_FLAGS]
    mov w0, #44
    bl send_empty
    mov w1, #PS_LOADED
    mov x2, #0
    bl state
7:  bl send_held
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _play_tick_end(): last thing in a tick: ClientTickEnd while there is a world
FN _play_tick_end
    ADR x9, _play_me
    ldr w9, [x9, #PM_FLAGS]
    tbz w9, #5, 1f
    mov w0, #13
    b send_empty
1:  ret

command: ; (w1 action): ServerboundPlayerCommand
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    SEND_BEGIN
    ADR x9, _play_me
    ldr w1, [x9, #PM_ID]
    W varint
    ldr x1, [sp, #16]
    W varint
    W varint, w1, #0
    SEND_END 42
    ldp x29, x30, [sp], #32
    ret
; _play_command(w0 action: 0 leave bed, 3 riding jump starts, 4 stops, 5 vehicle inventory, w1 data)
FN _play_command
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    SEND_BEGIN
    ADR x9, _play_me
    ldr w1, [x9, #PM_ID]
    W varint
    ldr x1, [sp, #16]
    W varint
    ldr x1, [sp, #24]
    W varint
    SEND_END 42
    ldp x29, x30, [sp], #32
    ret

send_vehicle: ; ServerboundMoveVehicle from PM_VPOS..
    ENTER
    ADR x19, _play_me
    SEND_BEGIN
    ldr d8, [x19, #PM_VPOS]
    WD d8
    ldr d8, [x19, #PM_VPOS+8]
    WD d8
    ldr d8, [x19, #PM_VPOS+16]
    WD d8
    ldr s8, [x19, #PM_VYAW]
    WF s8
    ldr s8, [x19, #PM_VPITCH]
    WF s8
    ldr w1, [x19, #PM_VGROUND]
    W bool
    SEND_END 34
    LEAVE

; _play_send_state(): after the player's tick, from _play_me: abilities, gliding, paddles, input, sprint,
; position (tick.rs remote_send_state, player_sync.rs PositionSender)
FN _play_send_state
    ENTER
    ADR x19, _play_me
    ADR x20, g
    ldr w9, [x19, #PM_FLAGS]
    tbz w9, #6, 99f
    ldr w10, [x19, #PM_DEADTICKS]   ; twenty ticks after death nothing more is sent
    tbz w9, #9, 1f
    add w10, w10, #1
    str w10, [x19, #PM_DEADTICKS]
    cmp w10, #20
    b.hi 99f
1:  ldr w9, [x19, #PM_FLYING]
    ldr w10, [x20, #G_LFLYING]
    cmp w9, w10
    b.eq 2f
    str w9, [x20, #G_LFLYING]
    ldr w10, [x19, #PM_ABIL]
    bfi w10, w9, #1, #1
    str w10, [x19, #PM_ABIL]
    SEND_BEGIN
    ldr w1, [x19, #PM_ABIL]
    and w1, w1, #2
    W u8
    SEND_END 40
2:  ldr w9, [x19, #PM_GLIDING]
    ldr w10, [x20, #G_LGLIDE]
    str w9, [x20, #G_LGLIDE]
    cbz w9, 3f
    cbnz w10, 3f
    mov w1, #6
    bl command
3:  ldr w21, [x19, #PM_VEHICLE]
    tbnz w21, #31, 4f
    ldr w22, [x19, #PM_PADDLES]
    tbz w22, #2, 4f
    SEND_BEGIN
    and w1, w22, #1
    W bool
    ubfx w1, w22, #1, #1
    W bool
    SEND_END 35
4:  ldr w22, [x19, #PM_INPUT]
    ldr w9, [x20, #G_LINPUT]
    cmp w22, w9
    b.eq 5f
    str w22, [x20, #G_LINPUT]
    SEND_BEGIN
    mov w1, w22
    W u8
    SEND_END 43
5:  tbz w21, #31, 20f
    ldr w9, [x19, #PM_SPRINT]
    ldr w10, [x20, #G_LSPRINT]
    cmp w9, w10
    b.eq 6f
    str w9, [x20, #G_LSPRINT]
    cmp w9, #0
    mov w1, #2
    csinc w1, w1, wzr, eq           ; 1 start, 2 stop
    bl command
6:  ; the position goes out when it moved by more than 2.0e-4 or for the 20th tick, the rotation when it
    ; changed; with neither only a change of ground or collision
    ldr w9, [x19, #PM_CAMERA]
    ldr w10, [x19, #PM_ID]
    cmp w9, w10
    b.ne 99f
    ldr w9, [x20, #G_REMIND]
    add w9, w9, #1
    str w9, [x20, #G_REMIND]
    ldp d8, d9, [x19, #PM_POS]
    ldr d10, [x19, #PM_POS+16]
    ldp d0, d1, [x20, #G_LPOS]
    ldr d2, [x20, #G_LPOS+16]
    fsub d0, d8, d0
    fsub d1, d9, d1
    fsub d2, d10, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    MOV64 x10, 0x3f2a36e2eb1c432d   ; 2.0e-4
    fmov d1, x10
    fmul d1, d1, d1
    fcmp d0, d1
    cset w21, gt
    cmp w9, #20
    csinc w21, w21, wzr, lt
    ldp s11, s12, [x19, #PM_YAW]
    ldp s0, s1, [x20, #G_LYAW]
    fcmp s11, s0
    fccmp s12, s1, #0, eq
    cset w22, ne
    ldr w23, [x19, #PM_GROUND]
    and w23, w23, #3
    ldr w24, [x20, #G_LGROUND]
    str w23, [x20, #G_LGROUND]
    cbz w21, 7f
    stp d8, d9, [x20, #G_LPOS]
    str d10, [x20, #G_LPOS+16]
    str wzr, [x20, #G_REMIND]
7:  cbz w22, 8f
    stp s11, s12, [x20, #G_LYAW]
8:  orr w25, w21, w22
    cmp w23, w24
    cset w9, ne
    orr w25, w25, w9
    cbz w25, 99f
    mov w26, #33                    ; ground and collision only
    SEND_BEGIN
    cbz w21, 9f
    mov w26, #30
    WD d8
    WD d9
    WD d10
9:  cbz w22, 10f
    add w26, w26, #1                ; 31 with the position
    cmp w21, #0
    mov w9, #32
    csel w26, w26, w9, ne
    WF s11
    WF s12
10: mov w1, w23
    W u8
    mov w0, w26
    bl send_sw
99: LEAVE
20: ; riding: the rotation every tick, and the vehicle if it is ours to move
    SEND_BEGIN
    ldr s8, [x19, #PM_YAW]
    WF s8
    ldr s8, [x19, #PM_PITCH]
    WF s8
    ldr w1, [x19, #PM_GROUND]
    and w1, w1, #3
    W u8
    SEND_END 32
    ldr w9, [x19, #PM_DRIVING]
    cbz w9, 99b
    bl send_vehicle
    LEAVE

; _play_swing(): the main hand swings (ServerboundPunch)
FN _play_swing
    mov w0, #46
    b send_empty
; _play_attack(w0 entity id): attack, then swing
FN _play_attack
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl send_held
    mov w0, #1
    ldr x1, [sp, #16]
    bl send_varint
    bl _play_swing
    ldp x29, x30, [sp], #32
    ret
; _play_spectate(w0 entity id, or -1 for a click at nothing): a spectator's left button (ServerboundSpectatorAction)
FN _play_spectate
    add w1, w0, #1                  ; optional VarInt
    mov w0, #63
    b send_varint
; _play_spectate_to(const u64 uuid[2]): the spectator menu's teleport to a player (ServerboundTeleportToEntity)
FN _play_spectate_to
    PUSH
    str x0, [sp, #-16]!
    SEND_BEGIN
    ldr x1, [sp], #16
    W uuid
    SEND_END 64
    POP
; _play_change_mode(w0 mode): asks for a game mode, for operators (ServerboundChangeGameMode)
FN _play_change_mode
    mov w1, w0
    mov w0, #5
    b send_varint
; _play_interact(w0 entity id, w1 hand, d0-d2 where on it, relative to its feet)
FN _play_interact
    ENTER 32
    mov w19, w0
    mov w20, w1
    stp d0, d1, [sp]
    str d2, [sp, #16]
    bl send_held
    SEND_BEGIN
    mov w1, w19
    W varint
    mov w1, w20
    W varint
    mov x1, sp
    W lpvec3
    ADR x9, g
    ldr w1, [x9, #G_LINPUT]
    ubfx w1, w1, #5, #1             ; sneaking
    W bool
    SEND_END 26
    LEAVE
; _play_use(w0 hand): use the held item in the air. Not for spectators or an empty hand
FN _play_use
    ENTER
    mov w19, w0
    bl send_held
    bl next_seq
    mov w20, w0
    ADR x21, _play_me
    SEND_BEGIN
    mov w1, w19
    W varint
    mov w1, w20
    W varint
    ldr s8, [x21, #PM_YAW]
    WF s8
    ldr s8, [x21, #PM_PITCH]
    WF s8
    SEND_END 67
    mov w0, w20
    LEAVE
; _play_use_on(w0 hand, const i32 pos[3], w2 face, s0-s2 hit point inside the block, w3 eye in the block)
; -> w0 the sequence number; _play_predict what it places afterwards. Not outside of the world border
FN _play_use_on
    ENTER
    mov w19, w0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    fmov s8, s0
    fmov s9, s1
    fmov s10, s2
    bl send_held
    bl next_seq
    mov w23, w0
    SEND_BEGIN
    mov w1, w19
    W varint
    mov x1, x20
    W pos
    mov w1, w21
    W varint
    WF s8
    WF s9
    WF s10
    mov w1, w22
    W bool
    W bool, w1, #0
    mov w1, w23
    W varint
    SEND_END 66
    mov w0, w23
    LEAVE

; action(w0 action, const i32 pos[3], w2 face, w3 sequence): ServerboundPlayerAction
action:
    ENTER
    mov w19, w0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    SEND_BEGIN
    mov w1, w19
    W varint
    mov x1, x20
    W pos
    mov w1, w21
    W u8
    mov w1, w22
    W varint
    SEND_END 41
    LEAVE
.section __TEXT,__const
.p2align 2
nowhere: .long 0, 0, 0
.text
; _play_hand(w0 action: 4 drop the stack, 5 drop one, 6 release the used item, 8 swap hands, 9 stab)
FN _play_hand
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    cmp w0, #8
    b.eq 1f
    bl send_held
1:  ldr x0, [sp, #16]
    ADR x1, nowhere
    mov w2, #0
    mov w3, #0
    bl action
    ldp x29, x30, [sp], #32
    ret

; dug(x1 const i32 pos[3], s0): the tutorial hears how far the block there is, -1 = given up. tutorial_destroy
dug:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    ldr w3, [x1, #8]
    ldp w1, w2, [x1]
    mov w0, #0
    CALL PCB_GET
    ldr s0, [sp, #16]
    bl _tut_dig
    ldp x29, x30, [sp], #32
    ret

; Digging (mining.rs). _play_dig(w0 1 on the click and 0 while held, const i32 pos[3], w2 face, s0 progress
; per tick) -> w0: 1 swing the arm, 2 the block is gone (the prediction has been made). Only for a block
; that is not air, inside of the border, that the held item may break
FN _play_dig
    ENTER
    mov w19, w0
    mov x20, x1
    mov w21, w2
    fmov s8, s0
    ADR x22, g
    ADR x23, _play_me
    cbnz w19, 1f
    ldr w9, [x22, #G_DIGDELAY]
    cbz w9, 1f
    sub w9, w9, #1
    str w9, [x22, #G_DIGDELAY]
    mov w0, #1
    LEAVE
1:  ldr w9, [x23, #PM_MODE]
    cmp w9, #GM_CREATIVE
    b.ne 2f
    bl next_seq
    mov w24, w0
    bl broken
    mov w0, #0
    mov x1, x20
    mov w2, w21
    mov w3, w24
    bl action
    mov w9, #5
    str w9, [x22, #G_DIGDELAY]
    mov w0, #3
    LEAVE
2:  ; the same block as before?
    ldr w25, [x22, #G_DIGHAVE]
    ldp w9, w10, [x20]
    ldr w11, [x20, #8]
    ldp w12, w13, [x22, #G_DIGPOS]
    ldr w14, [x22, #G_DIGPOS+8]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    ccmp w11, w14, #0, eq
    csel w25, w25, wzr, eq
    ldr w26, [x22, #G_DIGRUN]
    cbz w19, 3f
    tst w25, w26
    b.ne 8f                         ; a second click on it changes nothing
    b 4f
3:  cbnz w25, 6f
4:  cbz w26, 5f                     ; another one: give the old one up first
    add x1, x22, #G_DIGPOS
    fmov s0, #-1.0
    bl dug
    mov w0, #2
    add x1, x22, #G_DIGPOS
    mov w2, w21
    mov w3, #0
    bl action
5:  bl next_seq
    mov w24, w0
    mov w0, #0
    mov x1, x20
    mov w2, w21
    mov w3, w24
    bl action
    mov x1, x20
    movi d0, #0
    bl dug
    fmov s0, #1.0
    fcmp s8, s0
    b.lt 51f
    bl broken
    mov w0, #3
    LEAVE
51: ldp w9, w10, [x20]
    ldr w11, [x20, #8]
    stp w9, w10, [x22, #G_DIGPOS]
    str w11, [x22, #G_DIGPOS+8]
    str w21, [x22, #G_DIGFACE]
    str wzr, [x22, #G_DIGDONE]
    mov w9, #1
    str w9, [x22, #G_DIGHAVE]
    str w9, [x22, #G_DIGRUN]
    b 8f
6:  ldr s0, [x22, #G_DIGDONE]
    fadd s8, s0, s8
    fmov s0, #1.0
    fminnm s0, s8, s0
    mov x1, x20
    bl dug
    fmov s0, #1.0
    fcmp s8, s0
    b.lt 7f
    bl next_seq
    mov w24, w0
    bl broken
    mov w0, #3
    mov x1, x20
    mov w2, w21
    mov w3, w24
    bl action
    str wzr, [x22, #G_DIGDONE]
    str wzr, [x22, #G_DIGRUN]
    str w21, [x22, #G_DIGFACE]
    mov w9, #5
    str w9, [x22, #G_DIGDELAY]
    mov w0, #3
    LEAVE
7:  str s8, [x22, #G_DIGDONE]
    ldr w9, [x22, #G_DIGFACE]
    cmp w9, w21
    b.eq 8f
    str w21, [x22, #G_DIGFACE]
    mov w0, #1
    mov x1, x20
    mov w2, w21
    mov w3, #0
    bl action
8:  mov w0, #1
    LEAVE
broken: ; (x20 pos): predicts the block's end
    ENTER
    mov x1, x20
    fmov s0, #1.0
    bl dug
    ldp w1, w2, [x20]
    ldr w3, [x20, #8]
    mov w0, #0
    CALL PCB_GET
    mov w4, w0
    ldp w1, w2, [x20]
    ldr w3, [x20, #8]
    mov w5, #0
    ADR x9, cb
    ldr x0, [x9]
    ldr x9, [x9, #PCB_BROKEN]
    cbz x9, 1f
    blr x9
    mov w5, w0
1:  ldp w0, w1, [x20]
    ldr w2, [x20, #8]
    mov w3, w5
    bl _play_predict
    LEAVE
; _play_dig_stop(): the button is up or the player looks elsewhere
FN _play_dig_stop
    PUSH
    ADR x9, g
    ldr w10, [x9, #G_DIGRUN]
    cbz w10, 1f
    add x1, x9, #G_DIGPOS
    fmov s0, #-1.0
    bl dug
    ADR x9, g
    str wzr, [x9, #G_DIGRUN]
    str wzr, [x9, #G_DIGDONE]
    mov w0, #2
    add x1, x9, #G_DIGPOS
    mov w2, #0
    mov w3, #0
    bl action
1:  POP
; _play_dig_progress() -> s0 how far the block is broken, 0..1
FN _play_dig_progress
    ADR x9, g
    ldr s0, [x9, #G_DIGDONE]
    ret

; _play_click(w0 slot or -999, w1 button, w2 input CK_*, const {i64 slot, const SK*} changed[], w4 how many,
; const SK *carried after the click, w6 container): ServerboundContainerClick
FN _play_click
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov w23, w4
    mov x24, x5
    mov w25, w6
    ADR x26, _play_me
    SEND_BEGIN
    mov w1, w25
    W varint
    ldr w1, [x26, #PM_ISTATE]
    ldr w9, [x26, #PM_MSTATE]
    cmp w25, #0
    csel w1, w1, w9, eq
    W varint
    mov w1, w19
    W u16
    mov w1, w20
    W u8
    mov w1, w21
    W varint
    mov w9, #128
    cmp w23, w9
    csel w23, w23, w9, lo
    mov w1, w23
    W varint
1:  cbz w23, 2f
    sub w23, w23, #1
    ldr w1, [x22]
    W u16
    ldr x1, [x22, #8]
    bl hashed
    add x22, x22, #16
    b 1b
2:  mov x1, x24
    bl hashed
    SEND_END 18
    LEAVE
; own_stack(x1 const SK*, x2 writer): the stack goes out by that writer, one of our own with its components
hashed:
    ADR x2, _nw_hashed
own_stack:
    stp x29, x30, [sp, #-64]!
    str x2, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    add x0, sp, #32
    bl _item_copy                   ; the slot itself keeps equal to others like it
    add x0, sp, #32
    bl _iw_net
    ADR x0, sw
    add x1, sp, #32
    ldr x9, [sp, #16]
    blr x9
    add x0, sp, #32
    bl _item_clear
    ldp x29, x30, [sp], #64
    ret
; _play_close(): the open container, or the inventory
FN _play_close
    PUSH
    ADR x9, _play_me
    ldr w1, [x9, #PM_MENU]
    str wzr, [x9, #PM_MENU]
    mov w0, #19
    bl send_varint
    POP
; _play_button(w0 button): a button of the open container (enchanting, stonecutter, lectern)
FN _play_button
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x9, _play_me
    ldr w9, [x9, #PM_MENU]
    cbz w9, 1f
    SEND_BEGIN
    ADR x9, _play_me
    ldr w1, [x9, #PM_MENU]
    W varint
    ldr x1, [sp, #16]
    W varint
    SEND_END 17
1:  ldp x29, x30, [sp], #32
    ret
; _play_creative(w0 slot of window 0, or -1 to drop, const SK*)
FN _play_creative
    ENTER
    mov w19, w0
    mov x20, x1
    SEND_BEGIN
    mov w1, w19
    W u16
    mov x1, x20
    ADR x2, _nw_slot_delim
    bl own_stack
    SEND_END 57
    LEAVE
; _play_rename(cstr): the anvil's text field
FN _play_rename
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    SEND_BEGIN
    ldr x1, [sp, #16]
    W str
    SEND_END 49
    ldp x29, x30, [sp], #32
    ret
; _play_edit_book(w0 slot, const cstr *pages, w2 how many, const cstr title or 0): what was written into a book and quill, with a
; title it is signed. packets/play.rs EditBook: slot 0..8 or 40, at most 100 pages
FN _play_edit_book
    ENTER
    mov w19, w0
    mov x20, x1
    mov w9, #100
    cmp w2, w9
    csel w21, w2, w9, lo
    mov x22, x3
    SEND_BEGIN
    mov w1, w19
    W varint
    mov w1, w21
    W varint
1:  cbz w21, 2f
    ldr x1, [x20], #8
    W str
    sub w21, w21, #1
    b 1b
2:  cmp x22, #0
    cset w1, ne
    W bool
    cbz x22, 3f
    mov x1, x22
    W str
3:  SEND_END 24
    LEAVE
; _play_beacon(w0 primary, w1 secondary effect: registry id + 1, 0 none). packets/play.rs SetBeacon
FN _play_beacon
    ENTER
    mov w19, w0
    mov w20, w1
    SEND_BEGIN
    mov w21, #2
1:  cmp w19, #0
    cset w1, ne
    W bool
    cbz w19, 2f
    sub w1, w19, #1
    W varint
2:  mov w19, w20
    subs w21, w21, #1
    b.ne 1b
    SEND_END 53
    LEAVE
; _play_slot_state(w0 slot, w1 container id, w2 1 on 0 off): a crafter's. packets/play.rs ContainerSlotStateChanged
FN _play_slot_state
    ENTER
    mov w19, w1
    mov w20, w2
    mov w21, w0
    SEND_BEGIN
    mov w1, w21
    W varint
    mov w1, w19
    W varint
    mov w1, w20
    W bool
    SEND_END 20
    LEAVE
; _play_bundle(w0 slot of the open menu, w1 index or -1): the stack chosen in a bundle (ServerboundSelectBundleItem)
FN _play_bundle
    ENTER
    mov w19, w0
    mov w20, w1
    SEND_BEGIN
    mov w1, w19
    W varint
    mov w1, w20
    W varint
    SEND_END 3
    LEAVE
; _play_trade(w0 offer)
FN _play_trade
    mov w1, w0
    mov w0, #52
    b send_varint
; _play_pick_block(const i32 pos[3], w1 with block entity data), _play_pick_entity(w0 id, w1 with data)
FN _play_pick_block
    ENTER
    mov x19, x0
    mov w20, w1
    SEND_BEGIN
    mov x1, x19
    W pos
    mov w1, w20
    W bool
    SEND_END 36
    LEAVE
FN _play_pick_entity
    ENTER
    mov w19, w0
    mov w20, w1
    SEND_BEGIN
    mov w1, w19
    W varint
    mov w1, w20
    W bool
    SEND_END 37
    LEAVE
; _play_sign(const i32 pos[3], const cstr lines[4], w2 front)
FN _play_sign
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    SEND_BEGIN
    mov x1, x19
    W pos
    mov w22, #4
1:  ldr x1, [x20], #8
    W str
    subs w22, w22, #1
    b.ne 1b
    mov w1, w21
    W varint
    SEND_END 62
    LEAVE
; The options of somebody else's world. The server only listens to a gamemaster (its operator level 2 or more), so ask that first.
; _play_difficulty(w0 0..3): change it. _play_difficulty_lock(): for good
FN _play_difficulty
    mov w1, w0
    mov w0, #4
    b send_varint
FN _play_difficulty_lock
    PUSH
    SEND_BEGIN
    W u8, w1, #1
    SEND_END 29
    POP
; _play_rules_set(const {cstr name, cstr value}[], w1 how many): changed game rules, names with their namespace, 256 at most,
; values of at most 64 characters. ServerboundSetGameRulePacket
FN _play_rules_set
    ENTER
    mov x19, x0
    mov w20, w1
    cbz w20, 9f
    cmp w20, #256
    b.hi 9f
    SEND_BEGIN
    mov w1, w20
    W varint
1:  CSTR x0, "minecraft:game_rule"
    ldr x1, [x19]
    bl _reg_find
    mov w1, w0
    tbz w0, #31, 3f
    mov w21, #0                     ; a rule the game does not know: the number after the last, then its name
2:  CSTR x0, "minecraft:game_rule"
    mov w1, w21
    bl _reg_name
    cbz x0, 21f
    add w21, w21, #1
    b 2b
21: mov w1, w21
    W varint
    ldr x1, [x19]
    W str
    b 4f
3:  W varint
4:  ldr x1, [x19, #8]
    W str
    add x19, x19, #16
    subs w20, w20, #1
    b.ne 1b
    SEND_END 58
9:  LEAVE
; _play_respawn(): leave the death screen. _play_client_command(w0: 0 respawn, 1 ask for statistics, 2 for the game rules)
FN _play_respawn
    mov w0, #0
FN _play_client_command
    mov w1, w0
    mov w0, #12
    b send_varint

; the unsigned chat tail: LastSeenMessages.Update with nothing acknowledged. Checksum of no messages: 1
last_seen:
    PUSH
    ADR x9, g
    ldr w1, [x9, #G_PENDING]
    str wzr, [x9, #G_PENDING]
    W varint
    W u8, w1, #0
    W u8, w1, #0
    W u8, w1, #0
    W u8, w1, #1
    POP
; _play_chat(cstr utf8): a message, cut at 256 UTF-16 units; one that starts with / is a command
FN _play_chat
    ENTER
    mov x19, x0
    ldrb w9, [x19]
    cbz w9, 9f
    cmp w9, #'/'
    b.ne 1f
    add x0, x19, #1
    bl _play_chat_command
    LEAVE
1:  mov x20, x19                    ; how many whole characters fit
    mov w21, #256
2:  ldrb w9, [x20]
    cbz w9, 3f
    mov w10, #1                     ; bytes
    mov w11, #1                     ; units
    cmp w9, #0xc0
    b.lo 21f
    mov w10, #2
    cmp w9, #0xe0
    b.lo 21f
    mov w10, #3
    cmp w9, #0xf0
    b.lo 21f
    mov w10, #4
    mov w11, #2
21: subs w21, w21, w11
    b.lt 3f
22: ldrb w9, [x20], #1              ; not past a NUL inside of a broken character
    cbz w9, 23f
    subs w10, w10, #1
    b.ne 22b
    b 2b
23: sub x20, x20, #1
3:  SEND_BEGIN
    mov x1, x19
    sub x2, x20, x19
    W byte_array
    bl now_ms
    mov x1, x0
    W i64
    bl salt
    mov x1, x0
    W i64
    W bool, w1, #0
    bl last_seen
    SEND_END 9
9:  LEAVE
now_ms: ; -> x0 milliseconds since 1970
    PUSH
    sub sp, sp, #16
    mov x0, sp
    mov x1, #0
    bl _gettimeofday
    ldr x9, [sp]
    ldr w10, [sp, #8]
    mov x11, #1000
    mul x0, x9, x11
    udiv w10, w10, w11
    add x0, x0, w10, uxtw
    add sp, sp, #16
    POP
salt:
    PUSH
    sub sp, sp, #16
    mov x0, sp
    mov x1, #8
    bl _arc4random_buf
    ldr x0, [sp], #16
    POP
; _play_chat_command(cstr without the slash)
FN _play_chat_command
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    SEND_BEGIN
    ldr x1, [sp, #16]
    W str
    SEND_END 7
    ldp x29, x30, [sp], #32
    ret
; _play_settings(cstr language, w1 view distance, w2 chat 0 all 1 commands 2 none, w3 skin parts, w4 main hand
; 0 left 1 right, w5 particles 0 all 1 fewer 2 minimal): ServerboundClientInformation
FN _play_settings
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    SEND_BEGIN
    mov x1, x19
    W str
    mov w1, w20
    W u8
    mov w1, w21
    W varint
    W bool, w1, #1                  ; colours
    mov w1, w22
    W u8
    mov w1, w23
    W varint
    W bool, w1, #0                  ; text filtering
    W bool, w1, #1                  ; listed
    mov w1, w24
    W varint
    SEND_END 14
    LEAVE

; _play_count(w0 0 packets applied, 1 packets refused, 2 remote entities, 3 known players, 4 open
; predictions) -> x0
FN _play_count
    ADR x9, g
    cmp w0, #1
    b.eq 1f
    b.hi 2f
    ldr x0, [x9, #G_NPACKETS]
    ret
1:  ldr x0, [x9, #G_NBAD]
    ret
2:  cmp w0, #3
    b.eq 3f
    b.hi 4f
    ldr w0, [x9, #G_NENT]
    ret
3:  ldr w0, [x9, #G_NINFO]
    ret
4:  ldr w0, [x9, #G_NPRED]
    ret

.include "enchweak.inc"

; a program without credits.s or tutorial.s: no poem, and nobody hears of the digging
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _win_remote, _tut_dig
.globl \f
.weak_definition \f
\f:
    mov w0, #0
    ret
.endr
.text
.endif
