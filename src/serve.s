; Hosts the open world for others: docs/PARITY-serve.md. Players join, walk, see each other, chat and leave.
; Our rules keep "the player" in fixed variables. A seat is a copy of all of them. While a guest's seat is in, every
; call of the rules means that guest; what docs/seat.txt marks with P is what has to change places.
; Main thread only. servenet.s has the connections, servechunk.s the blocks, serveent.s what moves.
; Sources in reference/horizon/crates: horizon-client/src/lan/{hub.rs, hub/chat.rs, hub/tab_list.rs, hub/move_collision.rs,
; border.rs, guest.rs}, horizon-protocol/src/{ids.rs, packets/play.rs, packets/play/player_info.rs}.
;
; Another file gets only the constants with
;     .set SERVE_DEFS_ONLY, 1
;     .include "../serve.s"
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.ifndef SERVE_INC
.set SERVE_INC, 1

; what _srv_open is given
.set HO_PORT, 0         ; u32, 0 = any free one
.set HO_FLAGS, 4        ; u32 1 = no online check
.set HO_MAX, 8          ; u32 players with the host, 0 = 8
.set HO_VIEW, 12        ; u32 the host's view distance
.set HO_SIM, 16         ; u32 simulation distance
.set HO_MODE, 20        ; u32 GM_* of new players
.set HO_MOTD, 24        ; cstr
.set HO_NAME, 32        ; cstr
.set HO_UUID, 40        ; u8[16], big-endian
.set HO_PL, 56          ; PL* of the host
.set HO_LVL, 64         ; LVL*
.set HO_SPAWN, 72       ; const f64[3] the world's spawn
.set HO_SIZE, 80

; SG: a guest
.set MAXG, 8            ; as many as _lvl_sim_more holds
.set SG_ON, 0           ; u32
.set SG_CONN, 4
.set SG_ID, 8           ; i32 entity id
.set SG_TPID, 12        ; the last teleport's number
.set SG_UUID, 16        ; u64[2], high half first
.set SG_UB, 32          ; the same as bytes
.set SG_NAME, 48        ; cstr[32]
.set SG_SEAT, 80
.set SG_PL, 88          ; his PL, VT and IV inside the seat
.set SG_VT, 96
.set SG_IV, 104
.set SG_TPPOS, 112      ; f64[3]
.set SG_TPTICK, 136     ; u32 tick of the last teleport
.set SG_FLAGS, 140
.set SF_AWAIT, 1        ; the teleport is not answered
.set SF_LOADED, 2       ; PlayerLoaded came
.set SF_POSNOW, 4       ; a position came in this tick of the client
.set SF_SPRINT, 8
.set SF_GROUND, 16
.set SF_SNEAK, 32
.set SF_FLOATS, 64      ; the last move left him in the air without a reason
.set SF_STANDS, 128
.set SF_OUT, 256        ; he has been sent away: nothing of his counts any more
.set SG_SINCE, 144      ; u32 ticks since he was placed
.set SG_RECV, 148       ; u32 moves, all and up to the last tick
.set SG_KNOWN, 152
.set SG_FLOAT, 156      ; u32 ticks in the air
.set SG_FIRST, 160      ; f64[3] where the tick began
.set SG_VIEW, 184       ; u32 chunks he wants to see
.set SG_SKIN, 188
.set SG_ARM, 192        ; 0 left, 1 right
.set SG_CHATVIS, 196
.set SG_GIDX, 200       ; u32 player messages sent to him
.set SG_SWING, 204      ; u32 1 = his arm swung since the last tracking
.set SG_CHUNKS, 208     ; SC*, servechunk.s
.set SG_SEES, 216       ; ST*, serveent.s
.set SG_DIG, 224        ; his digging: lan_actions/shared.rs GuestPlay
.set SD_ON, 0           ; u32 1 = he holds the button on SD_POS
.set SD_POS, 4          ; i32[3]
.set SD_FACE, 16        ; u32 direction
.set SD_SHOWN, 20       ; i32 last_progress: the crack others were told of, -1 none
.set SD_HAS, 24         ; u32 1 = SD_DPOS counts
.set SD_DPOS, 28        ; i32[3] destroy_pos: what the last START named
.set SD_START, 40       ; u32 dig_start, in SD_TICKS
.set SD_TICKS, 44       ; u32 game_ticks
.set SD_LATE, 48        ; u32 1 = a delayed destroy of SD_LPOS stands
.set SD_LPOS, 52        ; i32[3]
.set SD_LSTART, 64      ; u32
.set SD_MINING, 68      ; u32 1 = the next two count
.set SD_RATE, 72        ; f32 per_tick
.set SD_COUNT, 76       ; u32 ticks of this dig
.set SD_ACK, 80         ; i32 the highest number to acknowledge, -1 none
.set SD_SIZE, 96
.set SG_MENU, SG_DIG + SD_SIZE       ; SM*: the slots as he was told of them
.set SG_NEWGEAR, SG_MENU + 8        ; u32 bits of what he wears and holds that is new in this tick
.set SG_THROWN, SG_MENU + 12        ; u32 how fast he throws out of the creative screen
.set SG_GEAR, SG_MENU + 16          ; SK[6] main hand, off hand, feet, legs, chest, head as the others were told
.set SG_ATTR, SG_GEAR + 6*SK_SIZE    ; f64[12] his attributes, as AT_* in vitals.s; 7 is mining_efficiency
.set SG_ME, SG_ATTR + 96            ; what he knows of himself
.set ME_XP, 0           ; level, progress, all
.set ME_HEALTH, 12      ; f32, i32 food
.set ME_FOOD, 16        ; -1 = nothing sent yet
.set ME_SAT0, 20
.set ME_AIR, 24         ; his entity data
.set ME_FROZEN, 28
.set ME_ABSORB, 32
.set ME_SHARED, 36
.set ME_POSE, 40
.set ME_SCORE, 44
.set ME_SPRINT, 48
.set ME_SKIN, 52
.set ME_ARM, 56
.set ME_NFX, 60         ; u32 how many of ME_FX
.set ME_ATTR, 64        ; f64[12]
.set ME_FX, 160         ; EI[16]
.set ME_SIZE, 416
.set SG_WAYS, SG_ME + ME_SIZE       ; u32 moves since his last tick
.set SG_INVUL, SG_WAYS + 4          ; u32 VT_INVUL when it was last looked at
.set SG_MINE, SG_WAYS + 8           ; u32 entries in the data packet that is being built
.set SG_PREV, SG_WAYS + 12          ; u32 the game mode before + 1, 0 = none, as his last life ended
.set SG_LDEATH, SG_WAYS + 16        ; as _vit_lastdeath: {i32 dimension + 1 or 0, i32[3] block}
.set SG_SIZE, SG_WAYS + 32

; ES: how somebody or something looks this tick, for serveent.s
.set ES_ID, 0
.set ES_TYPE, 4
.set ES_UUID, 8         ; u64[2]
.set ES_POS, 24         ; f64[3]
.set ES_VEL, 48         ; f64[3]
.set ES_YAW, 72         ; f32
.set ES_PITCH, 76
.set ES_HEAD, 80
.set ES_GROUND, 84      ; u32
.set ES_SHARED, 88      ; u32 entity data 0
.set ES_POSE, 92        ; u32 entity data 6
.set ES_HEALTH, 96      ; f32
.set ES_LIVING, 100     ; u32 entity data 8
.set ES_ARM, 104
.set ES_SKIN, 108
.set ES_MODE, 112       ; GM_*
.set ES_CONN, 116       ; i32 connection of the player it is, -1 = nobody's
.set ES_SWING, 120
.set ES_NEWGEAR, 124    ; u32 which of ES_GEAR are new in this tick
.set ES_GEAR, 128       ; SK*: 6 of them
.set ES_DEATH, 136       ; u32 ticks since the death; from 20 on he is gone
.set ES_SIZE, 144

.ifndef SERVE_DEFS_ONLY
; servenet.s
.set SO_PORT, 0
.set SO_FLAGS, 4
.set SO_MAX, 8
.set SO_THRESHOLD, 12
.set SO_MOTD, 16
.set SO_HNAME, 24
.set SO_HUUID, 32
.set SO_SIZE, 48
.set SNV_JOIN, 1
.set SNV_PLAY, 2
.set SNV_LEFT, 3
.set CN_LATENCY, 284
.set CN_UUID, 288
.set CN_NAME, 304
.set CN_PROPS, 328
.set CN_INFO, 360
.set CI_VIEW, 52
.set CI_CHAT, 56
.set CI_SKIN, 64
.set CI_HAND, 68
.set NCONN, 128
; netbuf.s
.set WB_BUF, 0
.set WB_LEN, 8
.set WB_SIZE, 32
.set RB_SIZE, 32
.set RB_ERR, 16
; entity.s
.set G_STATES, 0
.set G_NEXTID, 104
.set G_REMOTEHOOK, 288
.set BODY_SIZE, 1024    ; E_STRIDE: entity.s keeps words of its own behind EN_SIZE
.set MAXBOX, 64

; ids.rs play::clientbound
.set C_BLOCK_CHANGED_ACK, 5
.set C_BLOCK_DESTRUCTION, 6
.set C_BLOCK_UPDATE, 9
.set C_CHANGE_DIFFICULTY, 11
.set C_COMMANDS, 17
.set C_CONTAINER_SET_CONTENT, 19
.set C_CONTAINER_SET_SLOT, 21
.set C_DISGUISED_CHAT, 34
.set C_ENTITY_EVENT, 35
.set C_GAME_EVENT, 40
.set C_INITIALIZE_BORDER, 45
.set C_LEVEL_EVENT, 48
.set C_LOGIN, 51
.set C_PONG_RESPONSE, 64
.set C_PLAYER_ABILITIES, 66
.set C_PLAYER_CHAT, 67
.set C_PLAYER_INFO_REMOVE, 71
.set C_PLAYER_INFO_UPDATE, 72
.set C_PLAYER_POSITION, 74
.set C_RECIPE_BOOK_ADD, 76
.set C_RECIPE_BOOK_SETTINGS, 78
.set C_POST_EFFECTS, 84
.set C_SERVER_DATA, 89
.set C_SET_DEFAULT_SPAWN_POSITION, 100
.set C_SET_CURSOR_ITEM, 99
.set C_SET_ENTITY_DATA, 102
.set C_SET_EXPERIENCE, 106
.set C_SET_HEALTH, 107
.set C_SET_HELD_SLOT, 108
.set C_SET_TIME, 116
.set C_SOUND_ENTITY, 119
.set C_SYSTEM_CHAT, 125
.set C_TICKING_STATE, 131
.set C_TICKING_STEP, 132
.set C_UPDATE_ATTRIBUTES, 135
.set C_UPDATE_RECIPES, 137
; play::serverbound
.set S_ACCEPT_TELEPORTATION, 0
.set S_CHAT_COMMAND, 7
.set S_CHAT_COMMAND_SIGNED, 8
.set S_CHAT, 9
.set S_CHUNK_BATCH_RECEIVED, 11
.set S_CLIENT_TICK_END, 13
.set S_CLIENT_INFORMATION, 14
.set S_CONTAINER_CLICK, 18
.set S_CONTAINER_CLOSE, 19
.set S_MOVE_PLAYER_POS, 30
.set S_MOVE_PLAYER_POS_ROT, 31
.set S_MOVE_PLAYER_ROT, 32
.set S_MOVE_PLAYER_STATUS, 33
.set S_PICK_ITEM_FROM_BLOCK, 36
.set S_PING_REQUEST, 38
.set S_PLAYER_ACTION, 41
.set S_PLAYER_COMMAND, 42
.set S_PLAYER_INPUT, 43
.set S_PLAYER_LOADED, 44
.set S_PUNCH, 46
.set S_SET_CARRIED_ITEM, 54
.set S_SET_CREATIVE_MODE_SLOT, 57
.set S_ATTACK, 1
.set S_CLIENT_COMMAND, 12
.set S_INTERACT, 26
.set S_PLAYER_ABILITIES, 40
.set S_USE_ITEM_ON, 66
.set S_USE_ITEM, 67
.set C_DAMAGE_EVENT, 26
.set C_PLAYER_COMBAT_KILL, 70
.set C_REMOVE_MOB_EFFECT, 80
.set C_RESPAWN, 85
.set C_SET_ENTITY_MOTION, 104
.set C_UPDATE_MOB_EFFECT, 136
.set D_BYTE, 0                      ; entity data types, as in serveent.s
.set D_INT, 1
.set D_FLOAT, 3
.set D_POSE, 20
.set D_ARM, 42
.set AT_DIG, 7                      ; vitals.s
.set VR_SIZE, 64                    ; vehicle.s
.set MM_SIZE, 32                    ; mining.s, with room to spare
; hub.rs game_event
.set GE_START_RAINING, 1
.set GE_STOP_RAINING, 2
.set GE_RAIN_LEVEL, 7
.set GE_THUNDER_LEVEL, 8
.set GE_LOAD_START, 13

.macro PUSH
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POP                              ; what was pushed on top is gone too
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
.endm
.macro LITD d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm
.macro LITS s, name, off=0
    adrp x17, \name@PAGE
    add x17, x17, \name@PAGEOFF
    ldr \s, [x17, #\off]
.endm

; Each module that keeps something of the player's lists it: {address, bytes}, ended by a 0 quad. A module that has no
; list yet, or is not linked, gets an empty one here.
; srv_tabs: the lists, ended by a 0 quad. A test brings its own (SEAT_TEST).
.zerofill __DATA,__bss,srv_bytes,8,3
.ifdef SEAT_TEST
.data
.p2align 3
srv_tabs:
    .quad _seat_table, 0
.else
.section __DATA,__fallback
.p2align 3
    .quad 0                             ; the linker takes the first label of a section as a strong one, weak or not
.p2align 3
.globl _veh_seat                        ; vehicle.s. Until it has its list: a guest does not ride, and the host's boat is not his
.weak_definition _veh_seat
_veh_seat:
    .quad _veh_ride, VR_SIZE
    .quad 0
.irp f, _sv_seat, _vit_seat, _al_seat, _sb_seat, _iu_seat, _bg_seat, _gm_seat, _vil_seat, _gc_seat, _book_seat, _boss_seat, _work_seat, _combat_seat, _itement_seat, _ent_seat, _save_seat, _port_seat, _land_seat, _ew_seat, _rdr_seat, _sculk_seat, _enchfx_seat, _mobstep_seat, _dm_seat, _potfx_seat, _win_seat
    .globl \f
    .weak_definition \f
\f:
    .quad 0
.endr
.globl sv_be                            ; survive.s: the block entities behind the open menu
.weak_definition sv_be
sv_be:  .quad 0, 0
.section __DATA,__const
.p2align 3
.globl _srv_tabs                        ; for test/e2e_serve.py seats
_srv_tabs:
srv_tabs:
    .quad srv_own, srv_plpart, _veh_seat
.irp f, _sv_seat, _vit_seat, _al_seat, _sb_seat, _iu_seat, _bg_seat, _gm_seat, _vil_seat, _gc_seat, _book_seat, _boss_seat, _work_seat, _combat_seat, _itement_seat, _ent_seat, _save_seat, _port_seat, _land_seat, _ew_seat, _rdr_seat, _sculk_seat, _enchfx_seat, _mobstep_seat, _dm_seat, _potfx_seat, _win_seat
    .quad \f
.endr
    .quad 0
srv_own:                                ; what their modules export anyway
    .quad _ai_player, 192               ; PV_SIZE
    .quad _passive_owner, 48            ; OW_SIZE
    .quad _passive_player_uuid, 16
    .quad _vit_lastdeath, 16
    .quad 0
.endif
.data
.p2align 3
srv_plpart:                             ; the PL is main.s's: _srv_open is told where
    .quad 0, PL_SIZE, 0
.text

.section __TEXT,__fallback,regular,pure_instructions
    ret
.irp f, _stat_hold, _adv_hold, _vit_way ; stats.s, advance.s: (w0 1 = a guest's turn, nothing counts, 0 = again); vitals.s: one move
    .globl \f
    .weak_definition \f
\f:
.endr
    ret
.text
.zerofill __DATA,__bss,srv_guests,MAXG*SG_SIZE,4
.zerofill __DATA,__bss,srv_w,WB_SIZE,3          ; the packet that is being built
.zerofill __DATA,__bss,srv_n,WB_SIZE,3          ; a text as NBT
.zerofill __DATA,__bss,srv_in,WB_SIZE,3         ; what a guest sent
.zerofill __DATA,__bss,srv_text,4096,3
.zerofill __DATA,__bss,srv_name1,1024,3
.zerofill __DATA,__bss,srv_name2,1024,3
.zerofill __DATA,__bss,srv_body,BODY_SIZE,4     ; a guest's body while his move is tried
.zerofill __DATA,__bss,srv_boxes,MAXBOX*48,4
.zerofill __DATA,__bss,srv_list,(MAXG+1)*ES_SIZE,4
.globl _srv_active, _srv_error, _srv_view, _srv_who
.zerofill __DATA,__common,_srv_who,4,2          ; i32 whose turn it is: 0 the host's, else the guest's entity id. turn_in, turn_out
.zerofill __DATA,__common,_srv_active,4,2       ; 1 while the world is open for others
.zerofill __DATA,__common,_srv_error,8,3        ; cstr: why it could not be opened
.zerofill __DATA,__common,_srv_view,4,2         ; the view distance of guests
; sr: what belongs to the open world
.set SR_HO, 0                       ; HO, its texts copied
.set SR_HID, HO_SIZE                ; i32 the host's entity id
.set SR_TICK, HO_SIZE + 4           ; u32
.set SR_HOOK, HO_SIZE + 8           ; what was in G_REMOTEHOOK
.set SR_HUUID, HO_SIZE + 16         ; u64[2] numbers
.set SR_PTYPE, HO_SIZE + 32         ; entity type of a player
.set SR_CHATTYPE, HO_SIZE + 36      ; minecraft:chat
.set SR_VIEW, HO_SIZE + 40          ; view distance of guests
.set SR_DAY, HO_SIZE + 48           ; i64 the day time as it was sent
.set SR_RATE, HO_SIZE + 56          ; f32 its speed
.set SR_RAIN, HO_SIZE + 64          ; f32[2] rain and thunder as they were sent
.set SR_HNAME, HO_SIZE + 80         ; cstr[64]
.set SR_MOTD, HO_SIZE + 144         ; cstr[256]
.set SR_HMODE, HO_SIZE + 400        ; u32 the host's mode as it was told
.set SR_LEVIT, HO_SIZE + 404        ; effect ids
.set SR_INVIS, HO_SIZE + 408
.set SR_GLOW, HO_SIZE + 412
.set SR_NOIMPACT, HO_SIZE + 416     ; tag of damage types
.set SR_INVUL, HO_SIZE + 420        ; as SG_INVUL, of the host
.set SR_HDEAD, HO_SIZE + 424        ; u32 1 = the guests saw him die
.set SR_SIZE, HO_SIZE + 432
.zerofill __DATA,__bss,sr,SR_SIZE,4
.zerofill __DATA,__bss,srv_gear,6*SK_SIZE,4     ; what the host wears and holds as the guests were told
.zerofill __DATA,__bss,srv_newgear,4,2

.section __TEXT,__const
.p2align 3
Lstanding: .double -0.0784000015258789  ; the recording has it: a tick's gravity, 0.08 * 0.98f
Lborder: .quad 0, 0, 0x00000000379c8c41, 0x00000000379c8c41  ; f64 middle, size and size to come: 59999968 as recorded, big endian
Llimits: .double 3.0e7, 2.0e7
Lfifth:  .double 0.0625
Leyes:   .double 1.62                     ; guest.rs eye_height
Leyes_low: .double 1.27
Lunder:  .double 0.55
Leps:    .quad 0x3EE4F8B580000000            ; (double)1.0E-5f
Lhover:  .double -0.03125
Lspeeds: .float 0.05, 0.1
.text

; ---------------------------------------------------------------- building packets. x19 = the guest it is for
.macro W f
    ADR x0, srv_w
    bl _nw_\f
.endm
.macro PKT id
    mov w0, #\id
    bl pkt
.endm
.macro VAR v
    mov w1, \v
    W varint
.endm
.macro BYTE v
    mov w1, \v
    W u8
.endm
.macro INT v
    mov w1, \v
    W i32
.endm
.macro LONG v
    mov x1, \v
    W i64
.endm
.macro SEND                         ; to x19
    bl send
.endm
pkt:
    PUSH
    str w0, [sp, #-16]!
    ADR x0, srv_w
    bl _nw_reset
    ldr w1, [sp], #16
    W varint
    POP
send:
    ldr w0, [x19, #SG_CONN]
    b send_to
send_to: ; w0 connection
    ADR x9, srv_w
    ldp x1, x2, [x9]
    b _sn_send
; send_all(w0 but not this connection, -1 = everybody): the packet to every guest who is there
send_all:
    ENTER
    mov w21, w0
    ADR x19, srv_guests
    mov w20, #MAXG
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    ldr w0, [x19, #SG_CONN]
    cmp w0, w21
    b.eq 2f
    bl send_to
2:  add x19, x19, #SG_SIZE
    subs w20, w20, #1
    b.ne 1b
    LEAVE
; nbt(cstr JSON): the text component at the end of the packet, and in srv_n
nbt:
    ENTER
    mov x19, x0
    ADR x0, srv_n
    bl _nw_reset
    mov x0, x19
    bl _strlen
    mov x2, x0
    mov x1, x19
    ADR x0, srv_n
    bl _nb_json_nbt
    ADR x9, srv_n
    ldp x1, x2, [x9]
    W bytes
    LEAVE
; name(char *out, cstr name, const u8 uuid[16]): a player's name as chat shows it, a JSON component. hub/chat.rs
; player_display_name; the recorded lines have the same entries in the same order
name:
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov x21, x2
    stp x20, x20, [sp]
    mov w22, #0
    add x23, sp, #16
1:  ldrb w9, [x21, x22]             ; the name twice, then 16 bytes as numbers
    str x9, [x23], #8
    add x22, x22, #1
    cmp x22, #12
    b.ne 1b
    ldr w9, [x21, #12]
    rev w9, w9
    str x9, [sp, #112]
    mov x0, x19
    mov x1, #1024
    CSTR x2, "{\"click_event\":{\"action\":\"suggest_command\",\"command\":\"/tell %s \"},\"hover_event\":{\"action\":\"show_entity\",\"id\":\"minecraft:player\",\"name\":\"%s\",\"uuid\":\"%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x"
    bl _snprintf
    mov x0, x19
    bl _strlen
    add x0, x19, x0
    ldr x9, [sp, #112]
    stp x9, x20, [sp]
    str x20, [sp, #16]
    mov x1, #512
    CSTR x2, "%08x\"},\"insertion\":\"%s\",\"text\":\"%s\"}"
    bl _snprintf
    LEAVE
; line(cstr key, SG* who, w2 not to this connection): a yellow line about a player for everybody, the host too
line:
    ENTER 32
    mov x21, x0
    mov x22, x1
    mov w23, w2
    ADR x0, srv_name1
    add x1, x22, #SG_NAME
    add x2, x22, #SG_UB
    bl name
    ADR x9, srv_name1
    stp x21, x9, [sp]
    ADR x0, srv_text
    mov x1, #4096
    CSTR x2, "{\"color\":\"yellow\",\"translate\":\"%s\",\"with\":[%s]}"
    bl _snprintf
    PKT C_SYSTEM_CHAT
    ADR x0, srv_text
    bl nbt
    BYTE #0
    mov w0, w23
    bl send_all
    MOV32 w0, 0xFFFF55              ; text.rs COLORS yellow
    bl host_says
    LEAVE
; host_says(w0 rgb): the text in srv_n on the host's screen
host_says:
    ENTER
    mov w19, w0
    ADR x9, _gc_say_fn
    ldr x20, [x9]
    cbz x20, 9f
    ADR x0, srv_text
    mov x1, #4096
    ADR x9, srv_n
    ldp x2, x3, [x9]
    bl _play_text
    ADR x0, srv_text
    mov w1, w19
    blr x20
9:  LEAVE
; reject(cstr key of a text): x19 is sent away
reject:
    PUSH
    str x0, [sp, #-16]!
    ADR x0, srv_text
    mov x1, #4096
    CSTR x2, "{\"translate\":\"%s\"}"
    bl _snprintf
    add sp, sp, #16
    bl reject_text
    POP
reject_text: ; the reason is in srv_text
    ldr w9, [x19, #SG_FLAGS]
    orr w9, w9, #SF_OUT
    str w9, [x19, #SG_FLAGS]
    ldr w0, [x19, #SG_CONN]
    ADR x1, srv_text
    b _sn_kick
.macro reach_axis d, w                  ; + the squared distance of d\d to \w..\w+1
    scvtf d5, w\w
    fadd d6, d5, d7
    fmaxnm d5, d\d, d5
    fminnm d5, d5, d6
    fsub d5, d5, d\d
    fmadd d16, d5, d5, d16
.endm
.macro KICK key
    CSTR x0, "\key"
    bl reject
.endm
; rule(cstr name) -> w0 the world's game rule
rule:
    PUSH
    bl _rule_find
    ADR x9, _sv_rules
    mov w10, w0
    mov w0, #0
    tbnz w10, #31, 1f
    ldr w0, [x9, w10, uxtw #2]
1:  POP

; ---------------------------------------------------------------- opening and closing
; _srv_open(const HO*) -> w0 the port, or -1 with the reason in _srv_error. servenet.s decides who may open and where it
; listens; see _sn_open.
FN _srv_open
    ENTER SO_SIZE
    mov x19, x0
    ADR x20, sr
    ADR x9, _srv_active
    ldr w9, [x9]
    CSTR x10, "the world is open already"
    cbnz w9, 98f
    mov x0, x20
    mov x1, x19
    mov x2, #HO_SIZE
    bl _memcpy
    add x0, x20, #SR_HNAME
    ldr x1, [x19, #HO_NAME]
    mov x2, #64
    bl _strlcpy
    add x0, x20, #SR_MOTD
    ldr x1, [x19, #HO_MOTD]
    mov x2, #256
    bl _strlcpy
    ldp x9, x10, [x19, #HO_UUID]
    rev x9, x9
    rev x10, x10
    stp x9, x10, [x20, #SR_HUUID]
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:player"
    bl _reg_find
    str w0, [x20, #SR_PTYPE]
    CSTR x0, "minecraft:chat_type"
    CSTR x1, "minecraft:chat"
    bl _reg_find
    str w0, [x20, #SR_CHATTYPE]
.macro FX name, to
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    str w0, [x20, #\to]
.endm
    FX levitation, SR_LEVIT
    FX invisibility, SR_INVIS
    FX glowing, SR_GLOW
    mov w0, #5
    CSTR x1, "minecraft:no_impact"
    bl _tag_find
    str w0, [x20, #SR_NOIMPACT]
    ldr w9, [x20, #HO_VIEW]
    mov w10, #10                    ; gap 1 of the first version
    cmp w9, w10
    csel w9, w9, w10, lo
    str w9, [x20, #SR_VIEW]
    ADR x10, _srv_view
    str w9, [x10]
    ADR x9, srv_plpart
    ldr x10, [x20, #HO_PL]
    str x10, [x9]
    ADR x9, srv_bytes
    str xzr, [x9]
    ldr w9, [x20, #HO_PORT]
    ldr w10, [x20, #HO_FLAGS]
    stp w9, w10, [sp, #SO_PORT]
    ldr w9, [x20, #HO_MAX]
    mov w10, #256
    stp w9, w10, [sp, #SO_MAX]
    add x9, x20, #SR_MOTD
    add x10, x20, #SR_HNAME
    stp x9, x10, [sp, #SO_MOTD]
    ldp x9, x10, [x20, #HO_UUID]
    stp x9, x10, [sp, #SO_HUUID]
    mov x0, sp
    bl _sn_open
    mov w21, w0
    ADR x9, _sn_error
    ldr x10, [x9]
    tbnz w0, #31, 98f
    ADR x9, _ent_g                  ; the host needs a number for the others
    ldr w10, [x9, #G_NEXTID]
    add w10, w10, #1
    str w10, [x9, #G_NEXTID]
    str w10, [x20, #SR_HID]
    ldr x10, [x9, #G_REMOTEHOOK]
    str x10, [x20, #SR_HOOK]
    ADR x10, body_tick
    str x10, [x9, #G_REMOTEHOOK]
    str wzr, [x20, #SR_TICK]
    ldr x9, [x20, #HO_PL]
    ldr w9, [x9, #PL_MODE]
    str w9, [x20, #SR_HMODE]
    ldr x9, [x20, #HO_LVL]
    ldr x10, [x9, #LVL_DAYTIME]
    str x10, [x20, #SR_DAY]
    ldr x10, [x9, #LVL_RAIN]
    str x10, [x20, #SR_RAIN]
    bl _gc_rate
    str s0, [x20, #SR_RATE]
    bl _sc_open
    bl hooks_in
    ADR x9, _srv_active
    mov w10, #1
    str w10, [x9]
    mov w0, w21
    LEAVE
98: ADR x9, _srv_error
    str x10, [x9]
    mov w0, #-1
    LEAVE

; _srv_share(w0 port or 0 for any, w1 GM_* of new players, x2 PL* of the host, x3 const f64 spawn[3]) -> w0 the port, or -1 with
; the reason in _srv_error: the world that is being played is opened for others. Only because its owner asked for it.
; integrated.rs: the MOTD is "player - world", 8 players
FN _srv_share
    ENTER HO_SIZE + 512
    stp w0, wzr, [sp, #HO_PORT]
.ifdef HARNESS
.ifndef TEST_ENDPOINTS
    mov w9, #1                          ; the test build has nobody to ask, and listens on 127.0.0.1 only
    str w9, [sp, #HO_FLAGS]
.endif
.endif
    str w1, [sp, #HO_MODE]
    str x2, [sp, #HO_PL]
    ADR x9, _lvl_main
    stp x9, x3, [sp, #HO_LVL]
    mov w9, #8
    str w9, [sp, #HO_MAX]
    CSTR x0, "renderDistance"
    bl _cl_opt_i
    str w0, [sp, #HO_VIEW]
    CSTR x0, "simulationDistance"
    bl _cl_opt_i
    str w0, [sp, #HO_SIM]
    CSTR x19, "Player"
    ADR x9, _ui
    ldr x9, [x9, #UI_NAME]
    cmp x9, #0
    csel x19, x19, x9, eq
    str x19, [sp, #HO_NAME]
    bl _save_owner_ids
    ldp x9, x10, [x0]
    stp x9, x10, [sp, #HO_UUID]
    add x0, sp, #HO_SIZE
    mov x1, #256
    bl _save_name
    add x9, sp, #HO_SIZE
    sub sp, sp, #16
    stp x19, x9, [sp]
    add x0, sp, #16 + HO_SIZE + 256
    mov x1, #256
    CSTR x2, "%s - %s"
    bl _snprintf
    add sp, sp, #16
    add x9, sp, #HO_SIZE + 256
    str x9, [sp, #HO_MOTD]
    mov x0, sp
    bl _srv_open
    LEAVE

; _srv_dim(w0 DTK_*) -> w0 1 when the host may go to another dimension now. Only one is loaded, so nobody can stay behind:
; while others are there portals and commands do nothing. A new life must not fail, so then the others are sent away and
; may join again where he is. Horizon keeps every dimension open; a step of its own after E
FN _srv_dim
    ENTER
    mov w20, w0
    ADR x9, _srv_active
    ldr w9, [x9]
    cbz w9, 8f
    bl how_many
    cbz w0, 8f
    cmp w20, #DTK_RESPAWN
    ccmp w20, #DTK_HOME, #4, ne
    b.eq 1f
    ADR x9, _gc_say_fn
    ldr x9, [x9]
    cbz x9, 7f
    CSTR x0, "While others play in your world you cannot go to another dimension"
    MOV32 w1, 0xFF5555
    blr x9
7:  mov w0, #0
    LEAVE
1:  ADR x19, srv_guests
    mov w21, #MAXG
2:  ldr w9, [x19, #SG_ON]
    cbz w9, 3f
    ADR x0, srv_text
    CSTR x1, "{\"text\":\"The host is in another dimension now. You can join again\"}"
    mov x2, #4096
    bl _strlcpy
    bl reject_text_f
    bl gone
3:  add x19, x19, #SG_SIZE
    subs w21, w21, #1
    b.ne 2b
    bl _sn_flush
8:  mov w0, #1
    LEAVE
reject_text_f:
    PUSH
    bl reject_text
    POP

; _srv_close(): everybody is sent away. Also when it is not open. Before the world is left
FN _srv_close
    ENTER
    ADR x9, _srv_active
    ldr w10, [x9]
    cbz w10, 9f
    str wzr, [x9]
    bl _sn_close
    ADR x19, srv_guests
    mov w20, #MAXG
1:  mov x0, x19
    bl free_guest
    add x19, x19, #SG_SIZE
    subs w20, w20, #1
    b.ne 1b
    mov w0, #0
    bl loads
    bl _sc_close
    bl _so_free
    bl hooks_out
    ADR x9, _ent_g
    ADR x10, sr
    ldr x10, [x10, #SR_HOOK]
    str x10, [x9, #G_REMOTEHOOK]
    ADR x9, _lvl_sim + 12
    str wzr, [x9]
    ADR x9, srv_plpart
    str xzr, [x9]
9:  LEAVE

; free_guest(SG*): all that is kept of him here. The one way out: left, sent away, closed
free_guest:
    ENTER
    mov x19, x0
    ldr w9, [x19, #SG_ON]
    cbz w9, 9f
    ldr w0, [x19, #SG_ID]
    bl _ent_by_id
    cbz x0, 1f
    bl _ent_remove
1:  ldr x0, [x19, #SG_CHUNKS]
    bl _sc_free
    ldr x0, [x19, #SG_SEES]
    bl _st_free
    ADR x9, srv_guests
    sub x9, x19, x9
    mov w10, #SG_SIZE
    udiv w0, w9, w10
    bl _so_left
    bl things_free
    ldr x0, [x19, #SG_SEAT]
    bl _free
    mov x0, x19
    mov x1, #SG_SIZE
    bl _bzero
9:  LEAVE

; in_seat(x0 seat, x1 address of a variable) -> x0 where its value is while the seat is out, or 0
in_seat:
    ADR x10, srv_tabs
1:  ldr x11, [x10], #8
    cbz x11, 8f
2:  ldr x12, [x11], #8
    cbz x12, 1b
    ldr x13, [x11], #8
    sub x14, x1, x12
    cmp x14, x13
    b.lo 7f
    add x13, x13, #15
    and x13, x13, #~15
    add x0, x0, x13
    b 2b
7:  add x0, x0, x14
    ret
8:  mov x0, #0
    ret

; _srv_guest(w0 i below MAXG) -> SG* or 0
FN _srv_guest
    mov x10, #0
    cmp w0, #MAXG
    b.hs 1f
    ADR x9, srv_guests
    mov w10, #SG_SIZE
    umaddl x9, w0, w10, x9
    ldr w10, [x9, #SG_ON]
    cmp w10, #0
    csel x10, x9, xzr, ne
1:  mov x0, x10
    ret

; ---------------------------------------------------------------- joining
; join(w0 connection): PlayerList.placeNewPlayer as hub.rs place_new_player_with has it, and what a recorded join shows
; after it. Order and form are compared with build/fixtures2/session_lan_stand.bin by test/t_serve.s
join:
    ENTER 32
    mov w21, w0
    ADR x20, sr
    ADR x19, srv_guests
    mov w22, #MAXG
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    add x19, x19, #SG_SIZE
    subs w22, w22, #1
    b.ne 1b
    mov w0, w21                     ; servenet.s counts the places, so this does not happen
    CSTR x1, "{\"translate\":\"multiplayer.disconnect.server_full\"}"
    bl _sn_kick
    LEAVE
2:  mov w0, w21
    bl _sn_conn
    mov x22, x0
    str w21, [x19, #SG_CONN]
    ldp x9, x10, [x22, #CN_UUID]
    stp x9, x10, [x19, #SG_UB]
    rev x9, x9
    rev x10, x10
    stp x9, x10, [x19, #SG_UUID]
    add x0, x19, #SG_NAME
    add x1, x22, #CN_NAME
    mov x2, #32
    bl _strlcpy
    add x9, x22, #CN_INFO
    ldr w10, [x9, #CI_VIEW]
    str w10, [x19, #SG_VIEW]
    ldr w10, [x9, #CI_SKIN]
    str w10, [x19, #SG_SKIN]
    ldr w10, [x9, #CI_HAND]
    str w10, [x19, #SG_ARM]
    ldr w10, [x9, #CI_CHAT]
    str w10, [x19, #SG_CHATVIS]
    ; the seat: a new player in it
    bl _srv_seat_bytes
    add x1, x0, #16
    mov x0, #1
    bl _calloc
    str x0, [x19, #SG_SEAT]
    ldr x1, [x20, #HO_PL]
    bl in_seat
    str x0, [x19, #SG_PL]
    ldr x0, [x19, #SG_SEAT]
    ADR x1, _sv_vit
    bl in_seat
    str x0, [x19, #SG_VT]
    ldr x0, [x19, #SG_SEAT]
    ADR x1, _sv_inv
    bl in_seat
    str x0, [x19, #SG_IV]
    bl place                        ; d0-d2 where he comes in
    stp d0, d1, [sp]
    str d2, [sp, #16]
    ldr x0, [x19, #SG_PL]
    bl _player_init
    ldr x9, [x19, #SG_PL]
    ldr w10, [x20, #HO_MODE]
    str w10, [x9, #PL_MODE]
    ldr x9, [x19, #SG_VT]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    mov w10, #20
    str w10, [x9, #VT_FOOD]
    fmov s0, #5.0
    str s0, [x9, #VT_SAT]
    mov w10, #300
    str w10, [x9, #VT_AIR]
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    stp d0, d1, [x19, #SG_FIRST]
    str d2, [x19, #SG_FIRST + 16]
    mov w9, #-1
    str w9, [x19, #SG_DIG + SD_SHOWN]
    str w9, [x19, #SG_DIG + SD_ACK]
    bl me_new
    bl body_new                     ; moved by body_tick
    cbz x0, 98f
    bl seat_new
    bl _sc_new
    str x0, [x19, #SG_CHUNKS]
    bl _st_new
    str x0, [x19, #SG_SEES]
    mov x0, #1
    mov x1, #SM_SIZE
    bl _calloc
    str x0, [x19, #SG_MENU]
    ldr w0, [x19, #SG_CONN]
    bl _sn_accept

    PKT C_LOGIN
    ldr w1, [x19, #SG_ID]
    W i32
    ADR x9, _save_ws
    ldr w1, [x9, #WS_HARDCORE]
    W bool
    VAR #3
    CSTR x1, "minecraft:overworld"  ; the levels as recorded
    W str
    CSTR x1, "minecraft:the_end"
    W str
    CSTR x1, "minecraft:the_nether"
    W str
    ldr w9, [x20, #HO_MAX]
    mov w1, #8
    cmp w9, #0
    csel w1, w1, w9, eq
    W varint
    ldr w1, [x20, #SR_VIEW]
    W varint
    ldr w1, [x20, #HO_SIM]
    W varint
    CSTR x0, "reduced_debug_info"
    bl rule
    mov w1, w0
    W bool
    CSTR x0, "immediate_respawn"
    bl rule
    eor w1, w0, #1
    W bool
    CSTR x0, "limited_crafting"
    bl rule
    mov w1, w0
    W bool
    bl spawn_info
    ldr w9, [x20, #HO_FLAGS]
    mvn w9, w9
    and w1, w9, #1
    W bool
    BYTE #0                         ; no signed chat asked for
    SEND
    bl difficulty
    bl abilities
    PKT C_SET_HELD_SLOT
    ldr x9, [x19, #SG_PL]
    ldr w1, [x9, #PL_SLOT]
    W varint
    SEND
    PKT C_UPDATE_RECIPES            ; no lists: which items fit an oven, a smithing table, a stonecutter. Gap 9
    BYTE #0
    BYTE #0
    SEND
    bl permission
    PKT C_RECIPE_BOOK_SETTINGS
    LONG #0
    SEND
    PKT C_RECIPE_BOOK_ADD
    BYTE #0
    BYTE #1
    SEND
    CSTR x0, "multiplayer.player.joined"
    mov x1, x19
    ldr w2, [x19, #SG_CONN]
    bl line                         ; he is not "there" yet, so it is only for the others
    ldr x9, [x19, #SG_PL]
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS + 16]
    bl teleport
    PKT C_SERVER_DATA
    BYTE #8                         ; NBT string
    add x0, x20, #SR_MOTD
    bl _strlen
    mov w1, w0
    W u16
    add x0, x20, #SR_MOTD
    bl _strlen
    mov x2, x0
    add x1, x20, #SR_MOTD
    W bytes
    BYTE #0
    SEND
    ; who is there, for him: the host, then the guests. Then he, for everybody
    PKT C_PLAYER_INFO_UPDATE
    BYTE #0xff
    bl how_many
    add w1, w0, #1
    W varint
    bl host_info
    ADR x23, srv_guests
    mov w24, #MAXG
3:  ldr w9, [x23, #SG_ON]
    cbz w9, 4f
    mov x0, x23
    bl guest_info
4:  add x23, x23, #SG_SIZE
    subs w24, w24, #1
    b.ne 3b
    SEND
    mov w9, #1
    str w9, [x19, #SG_ON]           ; from here on he is there
    PKT C_PLAYER_INFO_UPDATE
    BYTE #0xff
    VAR #1
    mov x0, x19
    bl guest_info
    mov w0, #-1
    bl send_all
    bl level_info
    bl center
    PKT C_POST_EFFECTS
    BYTE #0
    SEND
    bl inventory
    ; and what the recording shows in the same tick
    PKT C_SET_ENTITY_DATA           ; his own health
    ldr w1, [x19, #SG_ID]
    W varint
    BYTE #9
    BYTE #3                         ; FLOAT
    ldr x9, [x19, #SG_VT]
    ldr s0, [x9, #VT_HEALTH]
    W f32
    BYTE #0xff
    SEND
    ldr w0, [x19, #SG_CONN]
    ldr w1, [x19, #SG_ID]
    ldr x9, [x19, #SG_PL]
    ldr w2, [x9, #PL_MODE]
    bl _st_attributes
    PKT C_SET_ENTITY_DATA           ; his skin's parts
    ldr w1, [x19, #SG_ID]
    W varint
    BYTE #16
    BYTE #0                         ; BYTE
    ldr w1, [x19, #SG_SKIN]
    W u8
    BYTE #0xff
    SEND
    ldr w9, [x19, #SG_SKIN]
    str w9, [x19, #SG_ME + ME_SKIN]
    bl health
    bl experience
    bl sim_areas
    LEAVE
98: KICK "multiplayer.disconnect.generic"    ; no room for a body
    ldr x0, [x19, #SG_SEAT]
    bl _free
    mov x0, x19
    mov x1, #SG_SIZE
    bl _bzero
    LEAVE

difficulty:
    ENTER
    PKT C_CHANGE_DIFFICULTY
    ADR x9, _save_ws
    ldr w1, [x9, #WS_DIFFICULTY]
    W varint
    ADR x9, _save_ws
    ldr w1, [x9, #WS_LOCKED]
    W bool
    SEND
    LEAVE
permission:
    ENTER
    PKT C_ENTITY_EVENT              ; permission level 0
    ldr w1, [x19, #SG_ID]
    W i32
    BYTE #24
    SEND
    PKT C_COMMANDS                  ; only the root: guests' commands are step D
    VAR #1
    BYTE #0
    BYTE #0
    BYTE #0
    SEND
    LEAVE
; place() -> d0-d2: where a new player stands: the world's spawn, or beside the host when that is not loaded or he is in another dimension (gap)
place:
    ENTER
    ADR x20, sr
    ldr x9, [x20, #HO_SPAWN]
    ldp d8, d9, [x9]
    ldr d10, [x9, #16]
    ldr x0, [x20, #HO_LVL]
    ldr w9, [x0, #LVL_DIM]              ; the spawn is the overworld's
    cbnz w9, 2f
    fcvtms w1, d8
    fcvtms w2, d10
    bl _lvl_loaded
    cbnz w0, 1f
2:  ldr x9, [x20, #HO_PL]
    ldp d8, d9, [x9, #PL_POS]
    ldr d10, [x9, #PL_POS + 16]
1:  fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    LEAVE

; spawn_info(): hub/spawn_info.rs SpawnInfo
spawn_info:
    ENTER
    ADR x20, sr
    ldr x9, [x20, #HO_LVL]
    ldr w22, [x9, #LVL_DIM]
    CSTR x21, "minecraft:overworld"
    CSTR x9, "minecraft:the_nether"
    CSTR x10, "minecraft:the_end"
    cmp w22, #1
    csel x21, x9, x21, eq
    cmp w22, #2
    csel x21, x10, x21, eq
    CSTR x0, "minecraft:dimension_type"
    mov x1, x21
    bl _reg_find
    mov w1, w0
    W varint
    mov x1, x21
    W str
    ldr x9, [x19, #SG_PL]
    ldr w1, [x9, #PL_MODE]
    W varint
    ldr w23, [x19, #SG_PREV]        ; OptVarInt: the mode before
    VAR w23
    BYTE #0                         ; not flat
    add x23, x19, #SG_LDEATH        ; Option<GlobalPos>: Player.getLastDeathLocation
    ldr w9, [x23]
    cbz w9, 3f
    BYTE #1
    ldr w9, [x23]
    CSTR x1, "minecraft:overworld"
    CSTR x10, "minecraft:the_nether"
    CSTR x11, "minecraft:the_end"
    cmp w9, #2
    csel x1, x10, x1, eq
    cmp w9, #3
    csel x1, x11, x1, eq
    W str
    add x1, x23, #4
    W pos
    b 4f
3:  BYTE #0
4:
    BYTE #0                         ; portal cooldown
    mov w9, #63                     ; sea level, dimension by dimension. worldgen.s has it for the overworld only
    mov w10, #32
    cmp w22, #1
    csel w9, w10, w9, eq
    cmp w22, #2
    csel w1, wzr, w9, eq
    W varint
    LEAVE

how_many: ; -> w0 guests who are there
    ADR x9, srv_guests
    mov w10, #MAXG
    mov w0, #0
1:  ldr w11, [x9, #SG_ON]
    add w0, w0, w11
    add x9, x9, #SG_SIZE
    subs w10, w10, #1
    b.ne 1b
    ret

; info_rest(w1 mode, w2 latency): the entry of a PlayerInfoUpdate behind the properties
info_rest:
    ENTER
    mov w21, w1
    mov w22, w2
    BYTE #0                         ; no chat session
    VAR w21
    BYTE #1                         ; listed
    VAR w22
    BYTE #0                         ; no other name
    BYTE #0                         ; order
    BYTE #1                         ; hat
    LEAVE
host_info:
    ENTER
    ADR x20, sr
    add x1, x20, #HO_UUID
    mov x2, #16
    W bytes
    add x1, x20, #SR_HNAME
    W str
    BYTE #0                         ; the host's skin is not passed on yet: gap
    ldr x9, [x20, #HO_PL]
    ldr w1, [x9, #PL_MODE]
    mov w2, #0
    bl info_rest
    LEAVE
guest_info: ; (SG*)
    ENTER
    mov x21, x0
    add x1, x21, #SG_UB
    mov x2, #16
    W bytes
    add x1, x21, #SG_NAME
    W str
    ldr w0, [x21, #SG_CONN]
    bl _sn_conn
    mov x22, x0
    ldr x2, [x22, #CN_PROPS + WB_LEN]
    cbnz x2, 1f
    BYTE #0
    b 2f
1:  ldr x1, [x22, #CN_PROPS]        ; their count and all
    W bytes
2:  ldr x9, [x21, #SG_PL]
    ldr w1, [x9, #PL_MODE]
    ldr w2, [x22, #CN_LATENCY]
    bl info_rest
    LEAVE

abilities: ; to x19. PlayerAbilities: 1 invulnerable, 2 flying, 4 may fly, 8 builds at once
    ENTER
    PKT C_PLAYER_ABILITIES
    ldr x9, [x19, #SG_PL]
    ldr w9, [x9, #PL_MODE]
    mov w1, #0
    mov w10, #13
    cmp w9, #GM_CREATIVE
    csel w1, w10, w1, eq
    mov w10, #7
    cmp w9, #GM_SPECTATOR
    csel w1, w10, w1, eq
    W u8
    ADR x9, Lspeeds
    ldr s0, [x9]
    W f32
    ADR x9, Lspeeds
    ldr s0, [x9, #4]
    W f32
    SEND
    LEAVE
health:
    ENTER
    ldr x21, [x19, #SG_VT]
    PKT C_SET_HEALTH
    ldr s0, [x21, #VT_HEALTH]
    W f32
    ldr w1, [x21, #VT_FOOD]
    W varint
    ldr s0, [x21, #VT_SAT]
    W f32
    SEND
    ldr w9, [x21, #VT_HEALTH]
    ldr w10, [x21, #VT_FOOD]
    ldr s0, [x21, #VT_SAT]
    fcmp s0, #0.0
    cset w11, eq
    str w9, [x19, #SG_ME + ME_HEALTH]
    str w10, [x19, #SG_ME + ME_FOOD]
    str w11, [x19, #SG_ME + ME_SAT0]
    LEAVE
; level_info(): hub.rs send_level_info
level_info:
    ENTER
    ADR x20, sr
    ldr x21, [x20, #HO_LVL]
    PKT C_INITIALIZE_BORDER         ; there is no border of our own yet, these are vanilla's defaults
    ADR x1, Lborder
    mov x2, #32
    W bytes                         ; zeros, and two numbers the right way round already
    BYTE #0
    MOV32 w1, 29999984
    W varint
    VAR #5
    VAR #300
    SEND
    bl clocks
    SEND
    PKT C_SET_DEFAULT_SPAWN_POSITION
    CSTR x1, "minecraft:overworld"
    W str
    ldr x9, [x20, #HO_SPAWN]
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp, #-16]!
    str w11, [sp, #8]
    mov x1, sp
    W pos
    add sp, sp, #16
    ADR x9, _save_ws
    ldr s0, [x9, #WS_SPAWNROT]
    W f32
    ADR x9, _save_ws
    ldr s0, [x9, #WS_SPAWNROT + 4]
    W f32
    SEND
    ldr s0, [x21, #LVL_RAIN]
    LITS s1, Lrains
    fcmp s0, s1
    b.le 1f
    mov w0, #GE_START_RAINING
    movi d0, #0
    bl game_event
    SEND
    mov w0, #GE_RAIN_LEVEL
    ldr s0, [x21, #LVL_RAIN]
    bl game_event
    SEND
    mov w0, #GE_THUNDER_LEVEL
    ldr s0, [x21, #LVL_THUNDER]
    bl game_event
    SEND
1:  mov w0, #GE_LOAD_START
    movi d0, #0
    bl game_event
    SEND
    PKT C_TICKING_STATE
    fmov s0, #20.0
    W f32
    BYTE #0
    SEND
    PKT C_TICKING_STEP
    BYTE #0
    SEND
    LEAVE
game_event: ; (w0 event, s0)
    PUSH
    stp x0, xzr, [sp, #-16]!
    str s0, [sp, #8]
    PKT C_GAME_EVENT
    ldr w1, [sp]
    W u8
    ldr s0, [sp, #8]
    add sp, sp, #16
    W f32
    POP
; clocks(): a SetTime with both clocks
clocks:
    ENTER
    ADR x20, sr
    ldr x21, [x20, #HO_LVL]
    PKT C_SET_TIME
    ldr x1, [x21, #LVL_TIME]
    W i64
    VAR #2
    CSTR x0, "minecraft:world_clock"
    CSTR x1, "minecraft:overworld"
    bl _reg_find
    mov w1, w0
    W varint
    ldr x1, [x21, #LVL_DAYTIME]
    W varlong
    movi d0, #0
    W f32
    bl _gc_rate
    W f32
    CSTR x0, "minecraft:world_clock"
    CSTR x1, "minecraft:the_end"
    bl _reg_find
    mov w1, w0
    W varint
    bl _gc_end_clock
    mov x1, x0
    W varlong
    movi d0, #0
    W f32
    bl _gc_rate
    fmov s1, #1.0
    fcmp s0, #0.0
    movi d0, #0
    fcsel s0, s1, s0, gt
    W f32
    LEAVE

inventory: ; ServerPlayer.initInventoryMenu
    PUSH
    bl turn_in
    bl whole_menu
    bl turn_out
    POP

; ---------------------------------------------------------------- where he is
; teleport(d0-d2): to x19, who has to answer. hub.rs teleport_relative
teleport:
    ENTER
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ADR x20, sr
    ldr x21, [x19, #SG_PL]
    stp d8, d9, [x21, #PL_POS]
    str d10, [x21, #PL_POS + 16]
    stp d8, d9, [x19, #SG_TPPOS]
    str d10, [x19, #SG_TPPOS + 16]
    ldr w9, [x19, #SG_TPID]
    add w9, w9, #1
    and w9, w9, #0x7fffffff
    str w9, [x19, #SG_TPID]
    ldr w9, [x20, #SR_TICK]
    str w9, [x19, #SG_TPTICK]
    ldr w9, [x19, #SG_FLAGS]
    orr w9, w9, #SF_AWAIT
    bic w9, w9, #SF_FLOATS
    str w9, [x19, #SG_FLAGS]
    PKT C_PLAYER_POSITION
    ldr w1, [x19, #SG_TPID]
    W varint
    fmov d0, d8
    W f64
    fmov d0, d9
    W f64
    fmov d0, d10
    W f64
    LONG #0
    LONG #0
    LONG #0
    ldr s0, [x21, #PL_YAW]
    W f32
    ldr s0, [x21, #PL_PITCH]
    W f32
    INT #0
    SEND
    LEAVE
; chunk_of(x0 PL*) -> w1 cx, w2 cz. Leaf
chunk_of:
    ldr d0, [x0, #PL_POS]
    ldr d1, [x0, #PL_POS + 16]
    fcvtms w1, d0
    fcvtms w2, d1
    asr w1, w1, #4
    asr w2, w2, #4
    ret
; center(): servechunk.s learns where he is and how far he sees
center:
    PUSH
    ldr x0, [x19, #SG_PL]
    bl chunk_of
    ADR x9, sr
    ldr w3, [x9, #SR_VIEW]
    ldr w9, [x19, #SG_VIEW]
    cmp w9, #2
    mov w10, #2
    csel w9, w9, w10, ge
    cmp w3, w9
    csel w3, w3, w9, lt
    ldr x0, [x19, #SG_CHUNKS]
    ldr w4, [x19, #SG_CONN]
    bl _sc_view
    POP
; loads(w0 1; 0 = the world closes): each guest's surroundings are loaded, wherever he is. The furthest chunk
; he is sent is less than his view and the root of 2 away (ChunkTrackingView), stream.s loads a circle: his view and 2
loads:
    ENTER
    mov w23, w0
    ADR x19, srv_guests
    mov w22, #0
1:  mov w1, #0
    mov w2, #0
    mov w3, #0
    cbz w23, 2f
    ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    ldr x0, [x19, #SG_PL]
    bl chunk_of
    ADR x9, sr
    ldr w3, [x9, #SR_VIEW]
    ldr w9, [x19, #SG_VIEW]
    cmp w9, #2
    mov w10, #2
    csel w9, w9, w10, ge
    cmp w3, w9
    csel w3, w3, w9, lt
    add w3, w3, #2
2:  mov w0, w22
    bl _stream_area
    add x19, x19, #SG_SIZE
    add w22, w22, #1
    cmp w22, #MAXG
    b.lo 1b
    LEAVE
; sim_areas(): blocks tick around the guests too
sim_areas:
    ENTER
    ADR x20, sr
    ADR x19, srv_guests
    ADR x21, _lvl_sim_more
    mov w22, #MAXG
    mov w23, #0
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    ldr x0, [x19, #SG_PL]
    bl chunk_of
    stp w1, w2, [x21], #8
    ldr w9, [x20, #HO_SIM]
    str w9, [x21], #4
    add w23, w23, #1
2:  add x19, x19, #SG_SIZE
    subs w22, w22, #1
    b.ne 1b
    ADR x9, _lvl_sim
    str w23, [x9, #12]
    LEAVE

; body_tick(EN*): G_REMOTEHOOK. entity.s has kept the last position by now, so what is drawn between two ticks is smooth
body_tick:
    ENTER
    mov x21, x0
    ldr w9, [x21, #EN_ID]
    ADR x19, srv_guests
    mov w10, #MAXG
1:  ldp w11, w12, [x19]             ; SG_ON, SG_CONN
    ldr w12, [x19, #SG_ID]
    cmp w12, w9
    ccmp w11, #0, #4, eq
    b.ne 2f
    add x19, x19, #SG_SIZE
    subs w10, w10, #1
    b.ne 1b
    ADR x9, sr
    ldr x9, [x9, #SR_HOOK]
    cbz x9, 9f
    blr x9
9:  LEAVE
2:  ldr x20, [x19, #SG_PL]
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS + 16]
    ldp d3, d4, [x21, #EN_POS]
    ldr d5, [x21, #EN_POS + 16]
    stp d0, d1, [x21, #EN_POS]
    str d2, [x21, #EN_POS + 16]
    fsub d6, d0, d3
    fsub d7, d2, d5
    ldp s16, s17, [x20, #PL_YAW]
    stp s16, s17, [x21, #EN_YAW]
    str s16, [x21, #EN_HEADYAW]
    ldr w9, [x21, #EN_FLAGS]
    ldr w10, [x19, #SG_FLAGS]
    MOV32 w11, (EF2_GROUND | EF2_SNEAK | EF2_SPRINT)
    bic w9, w9, w11
    tst w10, #SF_GROUND
    mov w11, #EF2_GROUND
    csel w11, w11, wzr, ne
    orr w9, w9, w11
    tst w10, #SF_SNEAK
    mov w11, #EF2_SNEAK
    csel w11, w11, wzr, ne
    orr w9, w9, w11
    tst w10, #SF_SPRINT
    mov w11, #EF2_SPRINT
    csel w11, w11, wzr, ne
    orr w9, w9, w11
    str w9, [x21, #EN_FLAGS]
    ; LivingEntity.tick: the body turns to where he walks, and stays within 50 degrees of the head
    ldr s18, [x21, #EN_BODYYAW]
    fmul d3, d6, d6
    fmadd d3, d7, d7, d3
    ADR x9, Lwalks
    ldr d4, [x9]
    fcmp d3, d4
    b.le 3f
    fmov s18, s16                   ; close enough: remote.s turns it slower
3:  fsub s19, s16, s18
    fmov s0, s19
    bl wrap
    fmov s1, s0
    ldr s16, [x20, #PL_YAW]
    ldr s18, [x21, #EN_BODYYAW]
    mov w9, #50
    scvtf s2, w9
    fneg s3, s2
    fminnm s4, s1, s2
    fmaxnm s4, s4, s3
    fsub s16, s16, s4
    str s16, [x21, #EN_BODYYAW]
    LEAVE
.section __TEXT,__const
.p2align 3
Lwalks: .double 0.0025
.text
; wrap(s0 degrees) -> s0 in -180..180. hub.rs wrap_degrees
wrap:
    PUSH
    mov w9, #360
    scvtf s1, w9
    bl _fmodf
    mov w9, #180
    scvtf s1, w9
    mov w9, #360
    scvtf s2, w9
    fcmp s0, s1
    b.lt 1f
    fsub s0, s0, s2
1:  fneg s1, s1
    fcmp s0, s1
    b.pl 2f
    fadd s0, s0, s2
2:  POP

; ---------------------------------------------------------------- what a guest sends
.section __DATA,__const
.p2align 3
handlers:                               ; {id, function(x0 RB*), x19 = SG*}. Other packets are read past until step C
    .quad S_ACCEPT_TELEPORTATION, h_accept
    .quad S_CHAT_COMMAND, h_command
    .quad S_CHAT_COMMAND_SIGNED, h_command
    .quad S_CHAT, h_chat
    .quad S_CHUNK_BATCH_RECEIVED, h_batch
    .quad S_CLIENT_TICK_END, h_tickend
    .quad S_CLIENT_INFORMATION, h_info
    .quad S_CLIENT_COMMAND, h_client
    .quad S_CONTAINER_CLICK, h_click
    .quad S_CONTAINER_CLOSE, h_close
    .quad S_MOVE_PLAYER_POS, h_pos
    .quad S_MOVE_PLAYER_POS_ROT, h_posrot
    .quad S_MOVE_PLAYER_ROT, h_rot
    .quad S_MOVE_PLAYER_STATUS, h_status
    .quad S_PICK_ITEM_FROM_BLOCK, h_pick
    .quad S_PING_REQUEST, h_ping
    .quad S_PLAYER_ABILITIES, h_abilities
    .quad S_PLAYER_ACTION, h_dig
    .quad S_PLAYER_COMMAND, h_action
    .quad S_PLAYER_INPUT, h_input
    .quad S_PLAYER_LOADED, h_loaded
    .quad S_PUNCH, h_punch
    .quad S_SET_CARRIED_ITEM, h_slot
    .quad S_SET_CREATIVE_MODE_SLOT, h_creative
    .quad -1
.text
.macro R f                              ; reads from x20
    mov x0, x20
    bl _nb_\f
.endm
.macro FLAG w, set=0, clear=0
    ldr \w, [x19, #SG_FLAGS]
.if \clear
    bic \w, \w, #\clear
.endif
.if \set
    orr \w, \w, #\set
.endif
    str \w, [x19, #SG_FLAGS]
.endm

.set Ldead_not, 1<<S_ATTACK | 1<<S_INTERACT | 1<<S_MOVE_PLAYER_POS | 1<<S_MOVE_PLAYER_POS_ROT | 1<<S_MOVE_PLAYER_ROT | 1<<S_MOVE_PLAYER_STATUS | 1<<S_PLAYER_ACTION | 1<<S_PLAYER_COMMAND
; take(x19): the guest's packets, in order, until he is sent away
take:
    ENTER RB_SIZE
    ldr w0, [x19, #SG_CONN]
    ADR x1, srv_in
    bl _sn_take
    mov w22, w0
    ADR x9, srv_in
    ldr x23, [x9]
1:  cbz w22, 9f
    sub w22, w22, #1
    ldr w9, [x19, #SG_FLAGS]
    tst w9, #SF_OUT
    b.ne 9f
    ldp w24, w25, [x23], #8
    mov x0, sp
    mov x1, x23
    mov x2, x25
    bl _nb_init
    add x23, x23, x25
    ADR x9, handlers
2:  ldp x10, x11, [x9], #16
    tbnz x10, #63, 1b
    cmp x10, x24
    b.ne 2b
    ldr x12, [x19, #SG_VT]
    ldr s0, [x12, #VT_HEALTH]
    fcmp s0, #0.0
    b.hi 3f
    MOV64 x12, Ldead_not                ; packets.rs: a dead player neither moves nor does anything
    lsr x12, x12, x24
    tbnz x12, #0, 1b
    cmp w24, #S_USE_ITEM_ON
    b.hs 1b
    cmp w24, #S_CONTAINER_CLICK
    b.ne 3f
    bl inventory
    b 1b
3:  mov x0, sp
    mov x20, x0
    blr x11
    ldr w9, [x19, #SG_FLAGS]
    tst w9, #SF_OUT
    b.ne 9f
    mov x0, sp
    bl _nb_done
    cbz w0, 1b
    ldr x9, [sp, #RB_ERR]
    str x9, [sp, #-16]!
    ADR x0, srv_text
    mov x1, #4096
    CSTR x2, "{\"translate\":\"disconnect.genericReason\",\"with\":[\"Internal Exception: %s\"]}"
    bl _snprintf
    add sp, sp, #16
    bl reject_text
9:  LEAVE

h_accept:
    ENTER
    R varint
    mov w21, w0
    fmov d8, xzr
    mov w23, #3
1:  R f64
    fcmp d0, d0
    fmov d1, #1.0
    fcsel d8, d1, d8, vs                ; not a number
    subs w23, w23, #1
    b.ne 1b
    R f32
    fmov s11, s0
    R f32
    fmov s12, s0
    ldr x9, [x20, #RB_ERR]
    cbnz x9, 9f
    ldr w9, [x19, #SG_TPID]
    cmp w21, w9
    b.ne 9f
    ldr w9, [x19, #SG_FLAGS]
    tbz w9, #0, 8f                      ; SF_AWAIT
    fsub s0, s11, s11
    fsub s1, s12, s12
    fadd s0, s0, s1
    fcmp s0, #0.0
    b.ne 8f
    fcmp d8, #0.0
    b.ne 8f
    FLAG w9, 0, SF_AWAIT
    ; he is where he was sent, not where he says, looks as he says, and is in the air until he moves
    ldr x22, [x19, #SG_PL]
    ldp d8, d9, [x19, #SG_TPPOS]
    ldr d10, [x19, #SG_TPPOS + 16]
    stp d8, d9, [x22, #PL_POS]
    str d10, [x22, #PL_POS + 16]
    mov w21, #3
    mov w23, #0
    bl position_change
    LEAVE
8:  KICK "multiplayer.disconnect.invalid_player_movement"
9:  LEAVE
h_batch:
    PUSH
    R f32
    ldr x0, [x19, #SG_CHUNKS]
    bl _sc_ack
    POP
h_tickend:
    FLAG w9, 0, SF_POSNOW
    ret
h_loaded:
    FLAG w9, SF_LOADED
    ret
h_punch:
    mov w9, #1
    str w9, [x19, #SG_SWING]
    ret
h_slot:
    PUSH
    R i16
    cmp w0, #9
    b.hs 1f
    ldr x9, [x19, #SG_PL]
    str w0, [x9, #PL_SLOT]
1:  POP
h_ping:
    PUSH
    R i64
    str x0, [sp, #-16]!
    PKT C_PONG_RESPONSE
    ldr x1, [sp], #16
    W i64
    SEND
    POP
h_action: ; ServerboundPlayerCommand: 1 starts and 2 ends a sprint
    ENTER
    R varint
    R varint
    mov w21, w0
    R varint
    cmp w21, #1
    b.ne 1f
    FLAG w9, SF_SPRINT
    LEAVE
1:  cmp w21, #2
    b.ne 2f
    FLAG w9, 0, SF_SPRINT
2:  cmp w21, #6                         ; START_FALL_FLYING
    b.ne 9f
    bl h_glide
9:  LEAVE
h_input: ; 32 = sneaking
    PUSH
    R u8
    ldr w9, [x19, #SG_FLAGS]
    bic w9, w9, #SF_SNEAK
    and w10, w0, #32                    ; SF_SNEAK is the same bit
    orr w9, w9, w10
    str w9, [x19, #SG_FLAGS]
    POP
h_info:
    ENTER 16
    mov x0, x20
    mov w1, #16
    mov x2, sp
    bl _nb_str
    R i8
    str w0, [x19, #SG_VIEW]
    R varint
    str w0, [x19, #SG_CHATVIS]
    R bool
    R u8
    str w0, [x19, #SG_SKIN]
    R varint
    str w0, [x19, #SG_ARM]
    R bool
    R bool
    R varint
    LEAVE


; ---------------------------------------------------------------- a guest's turn
; turn_in(x19): from here to turn_out every call of the rules means this guest. Never one within another: the variables of
; the player who is out lie in the seat of the one who is in. While it is in, SG_PL, SG_VT and SG_IV are the host's.
turn_in:
    ENTER
    ADR x9, _srv_who
    ldr w10, [x9]
    cbnz w10, 98f
    ldr w10, [x19, #SG_ID]
    str w10, [x9]
    ldr x21, [x19, #SG_PL]              ; what the rules read of him and his packets do not say in this form
    ldr w9, [x19, #SG_FLAGS]
    ldr w10, [x21, #PL_FLAGS]
    MOV32 w11, (PF_GROUND | PF_SPRINT | PF_SNEAK)
    bic w10, w10, w11
    tst w9, #SF_GROUND
    mov w11, #PF_GROUND
    csel w11, w11, wzr, ne
    orr w10, w10, w11
    tst w9, #SF_SPRINT
    mov w11, #PF_SPRINT
    csel w11, w11, wzr, ne
    orr w10, w10, w11
    tst w9, #SF_SNEAK
    mov w11, #PF_SNEAK
    csel w11, w11, wzr, ne
    orr w10, w10, w11
    str w10, [x21, #PL_FLAGS]
    bl hooks_turn
    mov w0, #1
    bl _stat_hold
    mov w0, #1
    bl _adv_hold
    ldr x0, [x19, #SG_SEAT]
    bl _srv_seat_swap
    LEAVE
98: brk #0x51
; turn_out(x19): the host again. Changes no register but the scratch ones, d0 to d7 too
turn_out:
    ENTER 32
    stp x0, x1, [sp]
    str q0, [sp, #16]
    ldr x0, [x19, #SG_SEAT]
    bl _srv_seat_swap
    mov w0, #0
    bl _adv_hold
    mov w0, #0
    bl _stat_hold
    bl hooks_turn
    ADR x9, _srv_who
    str wzr, [x9]
    ldp x0, x1, [sp]
    ldr q0, [sp, #16]
    LEAVE
; hooks_turn(): what would reach the host's screen from a guest's turn, and what is in its place, change places
hooks_turn:
    ADR x10, sr_turn
.irp f, _sv_menu_fn, _gm_chat_fn, _gm_action_fn, _bg_chat_fn, _bg_action_fn
    ADR x9, \f
    ldr x11, [x9]
    ldr x12, [x10]
    str x12, [x9]
    str x11, [x10], #8
.endr
    ret
.section __DATA,__data
.p2align 3
sr_turn: .quad not_him, not_him, not_him, not_him, not_him
.text
not_him:                                ; a guest's menu, chat line or action bar: not on the host's screen (gap 20)
    ret
; seat_new(x19): what a new player's variables start with where that is not 0. survive.s _sv_enter
seat_new:
    ENTER 16
    bl turn_in
    mov x0, sp
    mov x1, #8
    bl _arc4random_buf
    ldr x0, [sp]
    bl _vit_seed
    ADR x20, sr
    ldr x0, [x20, #HO_PL]
    ldr x1, [x20, #HO_LVL]
    ADR x2, _sv_inv
    bl _vit_bind
    bl _gc_apply_rules
    bl _sv_respawn                      ; all that a new life starts with
    ADR x0, _sv_hand
    ldp x1, x2, [x19, #SG_UUID]
    bl _hand_init
    bl _vit_random                      ; work.s _work_enter
    bl _lr_int
    mov w21, w0
    bl _vit_xpseed
    str w21, [x0]
    ADR x9, _gm_prev
    mov w10, #-1
    str w10, [x9]
    ADR x9, _player_fly_speed
    MOV32 w10, 0x3d4ccccd               ; 0.05, player.s
    str w10, [x9]
    ldp x10, x11, [x19, #SG_UUID]
    ADR x9, _itement_uuid
    stp x10, x11, [x9]
    ADR x9, _passive_player_uuid
    stp x10, x11, [x9]
    ADR x0, _sb_me
    add x1, x19, #SG_NAME
    mov x2, #128
    bl _strlcpy
    bl turn_out
    LEAVE

; ---------------------------------------------------------------- his own tick. lan_actions/guest_body.rs, hub.rs sync_player_state
; Every move he sends counts by itself (way), as it is taken: down and up again between two ticks is a landing and a jump.
; Once a tick follows what does not hang on a move (live), and then he is told what is new (me).

; before(x19): what his PL has to say before the rules look at it; his turn or not
before:
    ldr x9, [x19, #SG_PL]
    ldr w10, [x19, #SG_FLAGS]
    mov w11, #IN_JUMP                   ; his client does not say that he jumps: up from the ground is a jump
    tst w10, #SF_SNEAK
    mov w12, #(IN_JUMP | IN_SNEAK)
    csel w11, w12, w11, ne
    str w11, [x9, #PL_INPUT]
    ldr w10, [x9, #PL_MODE]
    ldr w11, [x9, #PL_FLAGS]
    cmp w10, #GM_CREATIVE
    b.eq 1f
    cmp w10, #GM_SPECTATOR
    b.eq 1f
    and w11, w11, #~PF_FLY
1:  str w11, [x9, #PL_FLAGS]
    ret

; is_dead(x19) -> w0
is_dead:
    ldr x9, [x19, #SG_VT]
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    cset w0, ls
    ret

; is_here(x19) -> w0 1: his client has the world (or had 60 ticks for it) and the chunk he is in runs here. Player.isClientLoaded,
; touchingUnloadedChunk
is_here:
    ENTER
    mov w0, #0
    ldr w9, [x19, #SG_FLAGS]
    tst w9, #SF_OUT
    b.ne 9f
    tst w9, #SF_LOADED
    b.ne 1f
    ldr w9, [x19, #SG_SINCE]
    cmp w9, #60
    b.lo 9f
1:  ldr x0, [x19, #SG_PL]
    bl chunk_of
    lsl w1, w1, #4
    lsl w2, w2, #4
    ADR x9, sr
    ldr x0, [x9, #HO_LVL]
    bl _lvl_loaded
9:  LEAVE

; way(x19, x0 const f64 from[3]): he has moved from there to his PL_POS
way:
    ENTER
    mov x21, x0
    bl is_here
    cbz w0, 9f
    bl is_dead
    cbnz w0, 9f
    ldr w9, [x19, #SG_WAYS]
    add w9, w9, #1
    str w9, [x19, #SG_WAYS]
    bl before
    bl turn_in
    ADR x20, sr
    ldr x0, [x20, #HO_PL]
    mov x1, x21
    bl _player_sense
    ADR x0, _sv_vit
    ldr x1, [x20, #HO_PL]
    ldr x2, [x20, #HO_LVL]
    bl _vit_way
    ldr x9, [x20, #HO_PL]               ; handlePlayerPositionChange: a way up ends the fall
    ldr d0, [x9, #PL_POS + 8]
    ldr d1, [x9, #PL_PREV + 8]
    fcmp d0, d1
    b.le 1f
    bl _vit_fall_reset
1:  bl turn_out
9:  LEAVE

; live(x19): his tick
live:
    ENTER 32
    bl is_here
    cbz w0, 9f
    ADR x20, sr
    ldr x21, [x19, #SG_PL]
    ldp d0, d1, [x21, #PL_POS]          ; how fast he is: what he has moved since the last tick
    ldr d2, [x21, #PL_POS + 16]
    ldp d3, d4, [x19, #SG_FIRST]
    ldr d5, [x19, #SG_FIRST + 16]
    fsub d3, d0, d3
    fsub d4, d1, d4
    fsub d5, d2, d5
    ldr w9, [x19, #SG_FLAGS]
    tst w9, #SF_GROUND
    LITD d6, Lstanding
    fcsel d4, d6, d4, ne
    stp d3, d4, [x21, #PL_VEL]
    str d5, [x21, #PL_VEL + 16]
    stp d0, d1, [sp]
    str d2, [sp, #16]
    bl before
    bl turn_in
    bl _gc_apply_rules                  ; the rules are kept with each player's numbers
    ldr x21, [x20, #HO_PL]
    ldr w9, [x19, #SG_WAYS]
    str wzr, [x19, #SG_WAYS]
    cbnz w9, 1f
    mov x0, x21
    mov x1, sp
    bl _player_sense
1:  ldp x9, x10, [x21, #PL_POS]         ; the ways are paid for
    ldr x11, [x21, #PL_POS + 16]
    stp x9, x10, [x21, #PL_PREV]
    str x11, [x21, #PL_PREV + 16]
    bl glides
    bl _sv_tick_guest
    mov w22, w0
    bl numbers
    bl turn_out
    ldr x21, [x19, #SG_PL]
    bl pains
    cbz w22, 2f
    bl dies
2:  ldp x9, x10, [x21, #PL_POS]         ; a rule put him elsewhere: a chorus fruit
    ldr x11, [x21, #PL_POS + 16]
    ldp x12, x13, [sp]
    ldr x14, [sp, #16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    b.eq 9f
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS + 16]
    bl teleport
9:  LEAVE

; numbers(x19, in his turn): his attributes as they are now, in SG_ATTR
numbers:
    ENTER MM_SIZE
    add x20, x19, #SG_ATTR
    mov w21, #0
1:  ADR x0, _sv_vit
    mov w1, w21
    bl _vit_attr
    str d0, [x20, w21, uxtw #3]
    add w21, w21, #1
    cmp w21, #11
    b.lo 1b
    ADR x9, sr
    ldr x9, [x9, #HO_PL]
    ldr w9, [x9, #PL_SLOT]
    ADR x1, _sv_inv
    ubfiz x9, x9, #5, #32
    add x1, x1, x9
    mov x0, sp                          ; Efficiency: his client digs as fast as this tells it
    ADR x2, _sv_inv
    add x2, x2, #39*SK_SIZE
    ADR x3, _sv_vit
    mov w4, #0
    bl _mine_mods
    ldr s0, [sp]                        ; MM_EFF
    fcvt d0, s0
    str d0, [x20, #AT_DIG*8]            ; the factor for digging is no attribute, so its place is free
    LEAVE

; glides(x19, in his turn): LivingEntity.updateFallFlying, once a tick
glides:
    ENTER
    ADR x9, sr
    ldr x20, [x9, #HO_PL]
    ldr w21, [x20, #PL_FLAGS]
    MOV32 w9, PF_GLIDE
    tst w21, w9
    b.eq 8f
    bl can_glide
    cbz w0, 7f
    ldrh w22, [x20, #PL_GLIDETICKS]     ; _player_sense counts them
    mov w9, #20
    udiv w10, w22, w9
    msub w9, w10, w9, w22
    cbnz w9, 9f
    cbz w22, 9f
    ldr w9, [x20, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.eq 9f
    mov w0, #2                          ; the elytra wears
    mov x1, x20
    bl _glide_fn
    b 9f
7:  MOV32 w9, PF_GLIDE
    bic w21, w21, w9
    str w21, [x20, #PL_FLAGS]
8:  strh wzr, [x20, #PL_GLIDETICKS]
9:  LEAVE
; can_glide(x20 PL, in his turn) -> w0. Player.canGlide
can_glide:
    PUSH
    ldr w9, [x20, #PL_FLAGS]
    tst w9, #(PF_GROUND | PF_FLY)
    b.ne 8f
    mov w0, #0                          ; levitation is looked at there
    mov x1, x20
    bl _glide_fn
    and w0, w0, #1
    b 9f
8:  mov w0, #0
9:  POP
; h_glide(x19): START_FALL_FLYING. movement.rs lan_start_gliding: a second one ends it
h_glide:
    ENTER
    bl is_dead
    cbnz w0, 9f
    bl turn_in
    ADR x9, sr
    ldr x20, [x9, #HO_PL]
    mov w22, #0
    ldr w21, [x20, #PL_FLAGS]
    MOV32 w9, (PF_GLIDE | PF_INWATER | PF_INLAVA)
    tst w21, w9
    b.ne 1f
    bl can_glide
    mov w22, w0
1:  ldr w21, [x20, #PL_FLAGS]
    MOV32 w9, PF_GLIDE
    bic w21, w21, w9
    orr w9, w21, w9
    cmp w22, #0
    csel w21, w9, w21, ne
    str w21, [x20, #PL_FLAGS]
    bl turn_out
    cbnz w22, 9f
    ldr w9, [x19, #SG_ME + ME_SHARED]   ; refused: he is told anew
    eor w9, w9, #0x80
    str w9, [x19, #SG_ME + ME_SHARED]
9:  LEAVE
h_abilities: ; 2 = he flies, if he may
    PUSH
    R u8
    ldr x9, [x19, #SG_PL]
    ldr w10, [x9, #PL_MODE]
    ldr w11, [x9, #PL_FLAGS]
    and w12, w0, #2                     ; PF_FLY is the same bit
    cmp w10, #GM_SPECTATOR
    mov w13, #2
    csel w12, w13, w12, eq
    cmp w10, #GM_CREATIVE
    ccmp w10, #GM_SPECTATOR, #4, ne
    csel w12, w12, wzr, eq
    and w11, w11, #~PF_FLY
    orr w11, w11, w12
    str w11, [x9, #PL_FLAGS]
    POP

; ---- what the others see and he himself is told

; shared(x0 PL flags, x1 VT, w2 2 sneaks | 8 sprints) -> w0 entity data 0. hub.rs shared_flags
shared:
    ENTER
    mov x21, x1
    mov w22, w2
    ubfx w9, w0, #26, #1                ; PF_SWIM
    orr w22, w22, w9, lsl #4
    ubfx w9, w0, #27, #1                ; PF_GLIDE
    orr w22, w22, w9, lsl #7
    ldr w9, [x21, #VT_FIRE]
    cmp w9, #0
    cset w9, gt
    orr w22, w22, w9
    ADR x20, sr
    mov x0, x21
    ldr w1, [x20, #SR_INVIS]
    bl _vit_effect
    mvn w9, w0
    lsr w9, w9, #31
    orr w22, w22, w9, lsl #5
    mov x0, x21
    ldr w1, [x20, #SR_GLOW]
    bl _vit_effect
    mvn w9, w0
    lsr w9, w9, #31
    orr w0, w22, w9, lsl #6
    LEAVE

; around(w0 entity id, x1 SG* the player it is, or 0): the packet to those who know him and to himself. sendToTrackingPlayersAndSelf
around:
    ENTER
    mov w21, w0
    mov x22, x1
    ADR x19, srv_guests
    mov w23, #MAXG
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 3f
    cmp x19, x22
    b.eq 2f
    mov x0, x19
    mov w1, w21
    bl _st_knows
    cbz w0, 3f
2:  ldr w0, [x19, #SG_CONN]
    bl send_to
3:  add x19, x19, #SG_SIZE
    subs w23, w23, #1
    b.ne 1b
    LEAVE

; hurt(w0 entity id, x1 SG* or 0, w2 damage type): ServerLevel.broadcastDamageEvent
hurt:
    ENTER
    mov w21, w0
    mov x22, x1
    mov w23, w2
    PKT C_DAMAGE_EVENT
    VAR w21
    VAR w23
    VAR #0                              ; by whom and with what: step D
    VAR #0
    BYTE #0
    mov w0, w21
    mov x1, x22
    bl around
    LEAVE

; struck(x0 VT, x1 u32 what VT_INVUL was) -> w0 1: a new hit since then. vitals.s sets it to 20 with each, and counts it down
struck:
    ldr w9, [x0, #VT_INVUL]
    ldr w10, [x1]
    str w9, [x1]
    cmp w9, w10
    cset w0, gt
    ret

; pains(x19): he was hit: his body shows it, and all hear of it
pains:
    ENTER
    ldr x0, [x19, #SG_VT]
    add x1, x19, #SG_INVUL
    bl struck
    cbz w0, 9f
    ldr x21, [x19, #SG_VT]
    ldr w0, [x19, #SG_ID]
    bl _ent_by_id
    cbz x0, 1f
    mov w9, #10
    str w9, [x0, #EN_HURTTIME]
1:  ldr w0, [x19, #SG_ID]
    mov x1, x19
    ldr w2, [x21, #VT_CAUSE]
    bl hurt
    ADR x9, sr                          ; Entity.markHurt: he is told how fast he is now
    ldr w0, [x9, #SR_NOIMPACT]
    ldr w1, [x21, #VT_CAUSE]
    bl _tag_has
    cbnz w0, 9f
    PKT C_SET_ENTITY_MOTION
    ldr w1, [x19, #SG_ID]
    W varint
    ldr x1, [x19, #SG_PL]
    add x1, x1, #PL_VEL
    W lpvec3
    SEND
9:  LEAVE

; host_pains(): the same for the host
host_pains:
    ENTER
    ADR x20, sr
    ADR x0, _sv_vit
    add x1, x20, #SR_INVUL
    bl struck
    cbz w0, 1f
    ADR x9, _sv_vit
    ldr w2, [x9, #VT_CAUSE]
    ldr w0, [x20, #SR_HID]
    mov x1, #0
    bl hurt
1:  ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    cset w9, ls
    ldr w10, [x20, #SR_HDEAD]
    str w9, [x20, #SR_HDEAD]
    bic w11, w10, w9
    cbnz w11, 3f
    bic w9, w9, w10
    cbz w9, 9f
    ldr w0, [x20, #SR_HID]
    mov x1, #0
    bl falls_over
9:  LEAVE
3:  ldr w0, [x20, #SR_HID]              ; he lives again, in a new body
    mov x1, #0
    bl forgotten
    LEAVE
; forgotten(w0 entity id, x1 but not by this SG*)
forgotten:
    ENTER
    mov w21, w0
    mov x22, x1
    ADR x19, srv_guests
    mov w23, #MAXG
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    cmp x19, x22
    b.eq 2f
    mov x0, x19
    mov w1, w21
    bl _st_gone
2:  add x19, x19, #SG_SIZE
    subs w23, w23, #1
    b.ne 1b
    LEAVE
falls_over: ; (w0 entity id, x1 SG* or 0): LivingEntity.die, event 3
    ENTER
    mov w21, w0
    mov x22, x1
    PKT C_ENTITY_EVENT
    INT w21
    BYTE #3
    mov w0, w21
    mov x1, x22
    bl around
    LEAVE

; mine(w1 index, w2 type): one more of his own entity data; w21 counts them. mine_end(): they are sent
mine:
    ENTER
    mov w22, w1
    mov w23, w2
    ldr w9, [x19, #SG_MINE]
    add w10, w9, #1
    str w10, [x19, #SG_MINE]
    cbnz w9, 1f
    PKT C_SET_ENTITY_DATA
    ldr w1, [x19, #SG_ID]
    W varint
1:  BYTE w22
    VAR w23
    LEAVE
mine_end:
    ENTER
    ldr w9, [x19, #SG_MINE]
    str wzr, [x19, #SG_MINE]
    cbz w9, 9f
    BYTE #0xff
    SEND
9:  LEAVE

; me(x19): what is new about him, for himself. hub.rs sync_player_state in its order, then sync_effects
me:
    ENTER 16
    ldr x20, [x19, #SG_VT]
    add x24, x19, #SG_ME
    ldr x25, [x19, #SG_PL]
    ldr w9, [x24, #ME_FOOD]
    tbz w9, #31, 1f                     ; a new body: its health is entity data too, and how far he reaches
    mov w1, #9
    mov w2, #D_FLOAT
    bl mine
    ldr w1, [x20, #VT_HEALTH]
    W i32
    bl mine_end
    ldr w0, [x19, #SG_CONN]
    ldr w1, [x19, #SG_ID]
    ldr w2, [x25, #PL_MODE]
    bl _st_attributes
1:  bl told_numbers
.macro NEWS at, me, index, type, writer
    ldr w9, [x20, #\at]
    ldr w10, [x24, #\me]
    cmp w9, w10
    b.eq 1f
    str w9, [x24, #\me]
    mov w1, #\index
    mov w2, #\type
    bl mine
    ldr w1, [x20, #\at]
    W \writer
1:
.endm
    NEWS VT_AIR, ME_AIR, 1, D_INT, varint
    NEWS VT_FROZEN, ME_FROZEN, 7, D_INT, varint
    NEWS VT_ABSORB, ME_ABSORB, 17, D_FLOAT, i32
    bl mine_end
    ldr w0, [x25, #PL_FLAGS]
    mov x1, x20
    ldr w9, [x19, #SG_FLAGS]
    and w2, w9, #SF_SPRINT              ; the same bit
    tst w9, #SF_SNEAK
    mov w10, #2
    csel w10, w10, wzr, ne
    orr w2, w2, w10
    bl shared
    ldr w10, [x24, #ME_SHARED]
    cmp w0, w10
    b.eq 1f
    str w0, [x24, #ME_SHARED]
    mov w1, #0
    mov w2, #D_BYTE
    bl mine
    ldr w1, [x24, #ME_SHARED]
    W u8
    bl mine_end
1:  ldrb w9, [x25, #PL_POSE]            ; guest.rs own_pose: not when he swims
    ldr w10, [x24, #ME_POSE]
    cmp w9, w10
    b.eq 1f
    cmp w9, #1
    ccmp w9, #5, #4, hi
    b.ne 1f
    str w9, [x24, #ME_POSE]
    mov w1, #6
    mov w2, #D_POSE
    bl mine
    ldr w1, [x24, #ME_POSE]
    W varint
    bl mine_end
1:  ldr w9, [x19, #SG_ARM]
    ldr w10, [x24, #ME_ARM]
    cmp w9, w10
    b.eq 1f
    str w9, [x24, #ME_ARM]
    mov w1, #15
    mov w2, #D_ARM
    bl mine
    ldr w1, [x24, #ME_ARM]
    W varint
    bl mine_end
1:  ldr w9, [x19, #SG_SKIN]
    ldr w10, [x24, #ME_SKIN]
    cmp w9, w10
    b.eq 1f
    str w9, [x24, #ME_SKIN]
    mov w1, #16
    mov w2, #D_BYTE
    bl mine
    ldr w1, [x24, #ME_SKIN]
    W u8
    bl mine_end
1:  ldr w9, [x20, #VT_HEALTH]           ; ServerPlayer.doTick
    ldr w10, [x20, #VT_FOOD]
    ldr s0, [x20, #VT_SAT]
    fcmp s0, #0.0
    cset w11, eq
    ldp w12, w13, [x24, #ME_HEALTH]
    ldr w14, [x24, #ME_SAT0]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    ccmp w11, w14, #0, eq
    b.eq 1f
    bl health
1:  ldp w9, w10, [x20, #VT_XPLEVEL]     ; level, progress, all
    ldr w11, [x20, #VT_XPTOTAL]
    ldp w12, w13, [x24, #ME_XP]
    ldr w14, [x24, #ME_XP + 8]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    ccmp w11, w14, #0, eq
    b.eq 1f
    bl experience
1:  NEWS VT_SCORE, ME_SCORE, 18, D_INT, varint
    bl mine_end
    bl told_effects
    LEAVE

; experience(x19): and he knows it
experience:
    ENTER
    ldr x20, [x19, #SG_VT]
    PKT C_SET_EXPERIENCE
    ldr s0, [x20, #VT_XPPROG]
    W f32
    ldr w1, [x20, #VT_XPLEVEL]
    W varint
    ldr w1, [x20, #VT_XPTOTAL]
    W varint
    SEND
    ldp w9, w10, [x20, #VT_XPLEVEL]
    ldr w11, [x20, #VT_XPTOTAL]
    str w9, [x19, #SG_ME + ME_XP]
    str w10, [x19, #SG_ME + ME_XP + 4]
    str w11, [x19, #SG_ME + ME_XP + 8]
    LEAVE

; told_numbers(x19): ClientboundUpdateAttributes for himself: those that are not as he knows them. What effects and what he wears
; add is in the value already, as our rules work them out; only the sprint is a modifier of its own, his client takes it off itself
told_numbers:
    ENTER
    add x20, x19, #SG_ATTR
    add x21, x19, #SG_ME + ME_ATTR
    mov w22, #0                         ; bits
    mov w23, #0                         ; how many
    mov w24, #0
1:  ldr x9, [x20, w24, uxtw #3]
    ldr x10, [x21, w24, uxtw #3]
    str x9, [x21, w24, uxtw #3]
    cmp x9, x10
    cset w9, ne
    cbnz w24, 2f
    ldr w10, [x19, #SG_FLAGS]
    and w10, w10, #SF_SPRINT
    ldr w11, [x19, #SG_ME + ME_SPRINT]
    str w10, [x19, #SG_ME + ME_SPRINT]
    cmp w10, w11
    csinc w9, w9, wzr, eq
2:  add w23, w23, w9
    lsl w9, w9, w24
    orr w22, w22, w9
    add w24, w24, #1
    cmp w24, #11
    b.lo 1b
    cbz w23, 9f
    PKT C_UPDATE_ATTRIBUTES
    ldr w1, [x19, #SG_ID]
    W varint
    VAR w23
    mov w24, #0
3:  lsr w9, w22, w24
    tbz w9, #0, 5f
    CSTR x0, "minecraft:attribute"
    ADR x1, Lattr_names
    ldr x1, [x1, w24, uxtw #3]
    bl _reg_find
    VAR w0
    ldr d0, [x20, w24, uxtw #3]
    cbnz w24, 4f
    LITD d1, Lwalk                      ; vitals.s has it as a factor
    fmul d0, d0, d1
4:  W f64
    ldr w9, [x19, #SG_FLAGS]
    tst w9, #SF_SPRINT
    ccmp w24, #0, #0, ne
    b.eq 6f
    BYTE #0
5:  add w24, w24, #1
    cmp w24, #11
    b.lo 3b
    SEND
9:  LEAVE
6:  BYTE #1
    CSTR x1, "minecraft:sprinting"
    W str
    LITD d0, Lsprint
    W f64
    BYTE #2                             ; add_multiplied_total
    b 5b
.section __TEXT,__const
.p2align 3
Lwalk:   .double 0.10000000149011612
Lsprint: .double 0.30000001192092896    ; motion.rs, 0.3f
.section __TEXT,__cstring,cstring_literals
.irp n, movement_speed, attack_speed, attack_damage, max_health, max_absorption, safe_fall_distance, luck, mining_efficiency, armor, armor_toughness, knockback_resistance
Lan_\n: .asciz "minecraft:\n"
.endr
.section __DATA,__const
.p2align 3
Lattr_names:                            ; as AT_*, vitals.s _vit_attr
.irp n, movement_speed, attack_speed, attack_damage, max_health, max_absorption, safe_fall_distance, luck, mining_efficiency, armor, armor_toughness, knockback_resistance
    .quad Lan_\n
.endr
Lattr_new: .double 1.0, 4.0, 1.0, 20.0, 0.0, 3.0, 0.0, 0.0, 0.0, 0.0, 0.0  ; a new player's
.text

; told_effects(x19): hub.rs sync_effects: gone ones, then new and changed ones. An effect counts down at his client by itself
told_effects:
    ENTER 32
    ldr x20, [x19, #SG_VT]
    add x24, x19, #SG_ME
    mov w21, #0                         ; those he knows
    mov w26, #0                         ; kept
1:  ldr w9, [x24, #ME_NFX]
    cmp w21, w9
    b.hs 4f
    add x22, x24, #ME_FX
    ubfiz x9, x21, #4, #32
    add x22, x22, x9
    ldr w9, [x22, #EI_DUR]
    cmp w9, #0
    cset w10, gt
    sub w9, w9, w10
    str w9, [x22, #EI_DUR]
    ldr w0, [x22, #EI_ID]
    bl effect_now
    cbz x0, 2f
    ldp x9, x10, [x22]
    add x11, x24, #ME_FX
    ubfiz x12, x26, #4, #32
    add x11, x11, x12
    stp x9, x10, [x11]
    add w26, w26, #1
    b 3f
2:  PKT C_REMOVE_MOB_EFFECT
    ldr w1, [x19, #SG_ID]
    W varint
    ldr w1, [x22, #EI_ID]
    W varint
    SEND
3:  add w21, w21, #1
    b 1b
4:  str w26, [x24, #ME_NFX]
    mov w21, #0
5:  ldr w9, [x20, #VT_NEFF]
    cmp w21, w9
    b.hs 9f
    add x22, x20, #VT_EFF
    ubfiz x9, x21, #4, #32
    add x22, x22, x9
    add x23, x24, #ME_FX
    ldr w10, [x22, #EI_ID]
    mov w11, #0
6:  ldr w9, [x24, #ME_NFX]
    cmp w11, w9
    b.hs 7f
    ldr w9, [x23, #EI_ID]
    cmp w9, w10
    b.eq 61f
    add x23, x23, #EI_SIZE
    add w11, w11, #1
    b 6b
61: mov w25, #0
    ldp x9, x10, [x22]
    ldp x11, x12, [x23]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 71f
    ldr w9, [x22, #EI_DUR]
    cmp w9, #0
    b.le 8f
    mov w10, #600
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    cbnz w9, 8f
    b 71f
7:  cmp w11, #16
    b.hs 8f
    add w11, w11, #1
    str w11, [x24, #ME_NFX]
    mov w25, #8                         ; a new one fades in
71: ldp x9, x10, [x22]
    stp x9, x10, [x23]
    PKT C_UPDATE_MOB_EFFECT
    ldr w1, [x19, #SG_ID]
    W varint
    ldr w1, [x22, #EI_ID]
    W varint
    ldr w1, [x22, #EI_AMP]
    W varint
    ldr w1, [x22, #EI_DUR]
    W varint
    ldr w1, [x22, #EI_FLAGS]
    orr w1, w1, w25
    W u8
    SEND
8:  add w21, w21, #1
    b 5b
9:  LEAVE
; effect_now(x20 VT, w0 id) -> x0 its EI* or 0
effect_now:
    add x9, x20, #VT_EFF
    ldr w10, [x20, #VT_NEFF]
1:  cbz w10, 8f
    ldr w11, [x9, #EI_ID]
    cmp w11, w0
    b.eq 7f
    add x9, x9, #EI_SIZE
    sub w10, w10, #1
    b 1b
7:  mov x0, x9
    ret
8:  mov x0, #0
    ret

; me_new(x19): he knows of himself what a client starts with. hub.rs respawn_with
me_new:
    ENTER
    add x0, x19, #SG_ME
    mov x1, #ME_SIZE
    bl _bzero
    mov w9, #300
    str w9, [x19, #SG_ME + ME_AIR]
    mov w9, #1
    str w9, [x19, #SG_ME + ME_ARM]
    ADR x9, Lattr_new
    add x10, x19, #SG_ATTR
    add x11, x19, #SG_ME + ME_ATTR
    mov w12, #11
1:  ldr x13, [x9], #8
    str x13, [x10], #8
    str x13, [x11], #8
    subs w12, w12, #1
    b.ne 1b
    mov w9, #-1
    str w9, [x19, #SG_ME + ME_FOOD]     ; so it is sent
    LEAVE

; ---- death. lan_actions/respawn.rs, ServerPlayer.die. vitals.s and survive.s have dropped what he had in his turn

; dies(x19): the message for all, the packet for him, and he falls over
dies:
    ENTER 64
    add x23, sp, #0                     ; NW
    ADR x9, srv_name1
    strb wzr, [x9]
    bl turn_in                          ; his own fight
    ADR x0, srv_text
    mov x1, #4096
    add x2, x19, #SG_NAME
    bl _dm_message
    mov x0, x23
    bl _nbtw_init
    mov x0, x23
    bl _dm_tag
    bl turn_out
    CSTR x0, "show_death_messages"
    bl rule
    mov w24, w0
    PKT C_PLAYER_COMBAT_KILL
    ldr w1, [x19, #SG_ID]
    W varint
    cbz w24, 1f
    ldp x1, x2, [x23]
    W bytes
    b 2f
1:  BYTE #8                             ; without the rule his screen has no text: NBT string ""
    BYTE #0
    BYTE #0
2:  SEND
    ldr w0, [x19, #SG_ID]
    mov x1, x19
    bl falls_over
    cbz w24, 3f
    PKT C_SYSTEM_CHAT
    ldp x1, x2, [x23]
    W bytes
    BYTE #0
    mov w0, #-1
    bl send_all
    ADR x0, srv_n
    bl _nw_reset
    ADR x0, srv_n
    ldp x1, x2, [x23]
    bl _nw_bytes
    MOV32 w0, 0xFFFFFF
    bl host_says
3:  mov x0, x23
    bl _nbtw_free
    ldr w0, [x19, #SG_ID]
    bl _ent_by_id
    cbz x0, 4f
    str wzr, [x0, #EN_HEALTH]
    str wzr, [x0, #EN_DEATHTIME]
4:  str wzr, [x19, #SG_DIG + SD_ON]
    LEAVE

h_client: ; ServerboundClientCommand: 0 = the button on his death screen
    ENTER
    R varint
    ldr x9, [x20, #RB_ERR]
    cbnz x9, 9f
    cbnz w0, 9f
    bl is_dead
    cbz w0, 9f
    bl again
9:  LEAVE

; again(x19): PlayerList.respawn, hub.rs respawn_with: a new life at the world's spawn
again:
    ENTER 32
    ADR x20, sr
    ldr x21, [x19, #SG_PL]
    ldr w0, [x19, #SG_ID]               ; everybody forgets the old body
    bl _ent_by_id
    cbz x0, 1f
    bl _ent_remove
1:  ldr w0, [x19, #SG_ID]
    mov x1, x19
    bl forgotten
    ldr w22, [x21, #PL_MODE]
    ldr w23, [x21, #PL_SLOT]
    bl place_again                      ; -> d0-d2
    stp d0, d1, [sp]
    str d2, [sp, #16]
    bl turn_in
    ADR x9, _gm_prev
    ldr w9, [x9]
    add w9, w9, #1
    str w9, [x19, #SG_PREV]
    ADR x9, _vit_lastdeath
    ldr q0, [x9]
    add x9, x19, #SG_LDEATH
    str q0, [x9]
    bl _sv_respawn
    ldr x0, [x20, #HO_PL]
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl _player_init
    ldr x9, [x20, #HO_PL]
    str w22, [x9, #PL_MODE]
    str w23, [x9, #PL_SLOT]
    ADR x9, _save_ws                    ; one life only: from now on he watches
    ldr w9, [x9, #WS_HARDCORE]
    cbz w9, 4f
    mov w0, #GM_SPECTATOR
    bl _sv_set_mode
4:  bl turn_out
    ADR x9, _save_ws
    ldr s0, [x9, #WS_SPAWNROT]
    ldr s1, [x9, #WS_SPAWNROT + 4]
    stp s0, s1, [x21, #PL_YAW]
    ; his client starts from nothing: so does what we know of it
    mov w9, #(SF_LOADED | SF_AWAIT | SF_POSNOW | SF_SPRINT | SF_GROUND | SF_SNEAK | SF_FLOATS | SF_STANDS)
    ldr w10, [x19, #SG_FLAGS]
    bic w10, w10, w9
    str w10, [x19, #SG_FLAGS]
    str wzr, [x19, #SG_SINCE]
    str wzr, [x19, #SG_FLOAT]
    str wzr, [x19, #SG_WAYS]
    str wzr, [x19, #SG_INVUL]
    ldr w24, [x19, #SG_DIG + SD_ACK]
    add x0, x19, #SG_DIG
    mov x1, #SD_SIZE
    bl _bzero
    mov w9, #-1
    str w9, [x19, #SG_DIG + SD_SHOWN]
    str w24, [x19, #SG_DIG + SD_ACK]
    bl me_new
    ldr x0, [x19, #SG_CHUNKS]
    bl _sc_free
    bl _sc_new
    str x0, [x19, #SG_CHUNKS]
    ldr x0, [x19, #SG_SEES]
    bl _st_free
    bl _st_new
    str x0, [x19, #SG_SEES]
    ADR x9, srv_guests
    sub x9, x19, x9
    mov w10, #SG_SIZE
    udiv w0, w9, w10
    bl _so_left
    bl abilities
    PKT C_RESPAWN
    bl spawn_info
    BYTE #0                             ; nothing is kept
    SEND
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    stp d0, d1, [x19, #SG_FIRST]
    str d2, [x19, #SG_FIRST + 16]
    bl teleport
    bl difficulty
    bl experience
    PKT C_POST_EFFECTS
    BYTE #0
    SEND
    bl level_info
    bl permission
    bl center
    bl inventory
    bl body_there                       ; his new body, under the old number
    LEAVE
; place_again() -> d0-d2: the world's spawn. Where the areas of the world cannot reach it from the host (gap 2), or in another
; dimension, beside the host as for a new player
place_again:
    ENTER
    ADR x20, sr
    ldr x9, [x20, #HO_LVL]
    ldr w9, [x9, #LVL_DIM]
    cbnz w9, 1f
    ldr x21, [x20, #HO_SPAWN]
    ldr x9, [x20, #HO_PL]
    ldr d0, [x9, #PL_POS]
    ldr d1, [x9, #PL_POS + 16]
    ldr d2, [x21]
    ldr d3, [x21, #16]
    fabd d0, d0, d2
    fabd d1, d1, d3
    fmaxnm d0, d0, d1
    mov w9, #640                        ; 40 chunks
    scvtf d1, w9
    fcmp d0, d1
    b.hi 1f
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    LEAVE
1:  bl place
    LEAVE


; hooks_in(), hooks_out(): serve.s hears of block entities that go and of level events, and passes them on
hooks_in:
    ADR x9, _lvl_hooks
    ADR x10, sr_was
    ldp x11, x12, [x9, #48]             ; 6 block entity gone, 7 sound
    ldr x12, [x9, #64]                  ; 8 level event
    stp x11, x12, [x10]
    ADR x11, be_gone
    str x11, [x9, #48]
    ADR x11, level_event
    str x11, [x9, #64]
    mov w0, #1
    b _so_hook
hooks_out:
    ADR x9, _lvl_hooks
    ADR x10, sr_was
    ldp x11, x12, [x10]
    str x11, [x9, #48]
    str x12, [x9, #64]
    stp xzr, xzr, [x10]
    mov w0, #0
    b _so_hook
.zerofill __DATA,__bss,sr_was,16,3
; be_gone(BE*): _lvl_hooks slot 6. survive.s closes the menu of the player who is in when it shows this block entity; here
; everybody else who looks into it. Each seat holds one player who is out
be_gone:
    ENTER
    mov x20, x0
    ADR x9, _srv_who
    ldr w22, [x9]
    mov x23, #0                         ; whose turn it is
    ADR x21, srv_guests
    mov w24, #MAXG
1:  ldr w9, [x21, #SG_ON]
    ldr w10, [x21, #SG_ID]
    cbz w9, 2f
    cmp w10, w22
    csel x23, x21, x23, eq
2:  add x21, x21, #SG_SIZE
    subs w24, w24, #1
    b.ne 1b
    ADR x21, srv_guests
    mov w24, #MAXG
3:  ldr w9, [x21, #SG_ON]
    cbz w9, 5f
    ldr x0, [x21, #SG_SEAT]
    ADR x1, sv_be
    bl in_seat
    cbz x0, 5f
    ldp x9, x10, [x0]
    cmp x9, x20
    ccmp x10, x20, #4, ne
    b.ne 5f
    cbz x23, 4f
    mov x19, x23                        ; first the one who is in goes out: then the host is in
    bl turn_out
    cmp x23, x21
    b.ne 4f
    bl _sv_close
    bl turn_in
    b 5f
4:  mov x19, x21
    bl turn_in
    bl _sv_close
    bl turn_out
    cbz x23, 5f
    mov x19, x23
    bl turn_in
5:  add x21, x21, #SG_SIZE
    subs w24, w24, #1
    b.ne 3b
    ADR x9, sr_was
    ldr x9, [x9]
    cbz x9, 9f
    mov x0, x20
    blr x9
9:  LEAVE
; level_event(LVL*, w1 event, w2 x, w3 y, w4 z, w5 data): slot 8. lan/containers.rs level_event: 64 blocks. Whose turn it is
; has seen the break and the cracks on his own screen
level_event:
    ENTER 32
    stp x0, x1, [sp]
    stp w2, w3, [sp, #16]
    stp w4, w5, [sp, #24]
    ADR x9, sr_was
    ldr x9, [x9, #8]
    cbz x9, 1f
    blr x9
1:  ldr w21, [sp, #8]
    PKT C_LEVEL_EVENT
    INT w21
    add x1, sp, #16
    W pos
    ldr w1, [sp, #28]
    W i32
    BYTE #0                             ; not for the whole server
    mov w1, #0
    MOV32 w9, 2001
    cmp w21, w9
    b.eq 2f
    MOV32 w9, 2019
    sub w10, w21, w9
    cmp w10, #1
    b.hi 3f
2:  ADR x9, _srv_who
    ldr w1, [x9]
3:  add x0, sp, #16
    mov w2, #64
    bl send_near
    LEAVE
; _srv_horn(w0 sound event, x1 PL* whose, s0 volume): the others hear a goat horn, bound to who blows it, and he does not hear it
; twice. lan_actions/effects.rs guest_instrument_sound
FN _srv_horn
    ENTER 32
    mov w21, w0
    str s0, [sp, #16]
    ADR x20, sr
    ldr w9, [x20, #SR_HID]
    ADR x10, _srv_who
    ldr w22, [x10]
    cmp w22, #0
    csel w22, w9, w22, eq
    cbz w22, 9f                         ; nobody is asked in
    ldp d0, d1, [x1, #PL_POS]
    ldr d2, [x1, #PL_POS + 16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp]
    str w11, [sp, #8]
    PKT C_SOUND_ENTITY
    add w9, w21, #1                     ; its number, not its name
    VAR w9
    VAR #2                              ; records
    VAR w22
    ldr s0, [sp, #16]
    W f32
    fmov s0, #1.0
    W f32
    LONG #0
    mov x0, sp
    mov w1, w22
    ldr s0, [sp, #16]
    fmov s1, #1.0
    fmaxnm s0, s0, s1
    fcvtzs w2, s0
    lsl w2, w2, #4                      ; 16 blocks for each 1.0
    bl send_near
9:  LEAVE
; _srv_ding(w0 entity id): this guest's arrow hurt another player. lan_pvp.rs
FN _srv_ding
    ENTER
    ADR x19, srv_guests
    mov w20, #MAXG
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    ldr w9, [x19, #SG_ID]
    cmp w9, w0
    b.eq 3f
2:  add x19, x19, #SG_SIZE
    subs w20, w20, #1
    b.ne 1b
    LEAVE
3:  mov w0, #6
    movi d0, #0
    bl game_event
    SEND
    LEAVE
; send_near(const i32 pos[3], w1 not to this entity id, w2 blocks): lan/containers.rs broadcast_near
send_near:
    ENTER
    mov w22, w1
    ldp w9, w10, [x0]
    ldr w11, [x0, #8]
    scvtf d8, w9
    scvtf d9, w10
    scvtf d10, w11
    scvtf d11, w2
    fmul d11, d11, d11
    ADR x19, srv_guests
    mov w20, #MAXG
1:  ldp w9, w0, [x19]
    cbz w9, 2f
    ldr w9, [x19, #SG_ID]
    cmp w9, w22
    b.eq 2f
    bl pl_of
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS + 16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    fcmp d0, d11
    b.ge 2f
    ldr w0, [x19, #SG_CONN]
    bl send_to
2:  add x19, x19, #SG_SIZE
    subs w20, w20, #1
    b.ne 1b
    LEAVE
; pl_of(x19) -> x9 his PL, also while his seat is in. Changes x9 to x11 only
pl_of:
    ldr x9, [x19, #SG_PL]
    ADR x10, _srv_who
    ldr w10, [x10]
    ldr w11, [x19, #SG_ID]
    cmp w10, w11
    b.ne 1f
    ADR x10, sr
    ldr x9, [x10, #HO_PL]
1:  ret

; ---------------------------------------------------------------- digging. lan_actions/packets.rs, mining.rs, tick.rs
; h_dig: ServerboundPlayerAction: 0 start, 1 another face, 2 abort, 3 stop. The others are for items: item_action
h_dig:
    ENTER 32
    R varint
    mov w21, w0
    mov x0, x20
    add x1, sp, #0
    bl _nb_pos
    R u8
    mov w23, w0
    R varint
    mov w24, w0
    ldr x9, [x20, #RB_ERR]
    cbnz x9, 9f
    ldr w9, [x19, #SG_FLAGS]            ; hasClientLoaded, as for moves
    tst w9, #SF_LOADED
    b.ne 1f
    ldr w9, [x19, #SG_SINCE]
    cmp w9, #60
    b.lo 9f
1:  cmp w21, #3
    b.hi 40f
    add x22, x19, #SG_DIG
    tbnz w24, #31, 2f
    ldr w9, [x22, #SD_ACK]
    cmp w24, w9
    csel w9, w24, w9, gt
    str w9, [x22, #SD_ACK]
2:  mov x0, sp
    bl reaches
    mov w25, w0
    cbnz w25, 3f
    cmp w21, #2                         ; an abort counts from anywhere while he digs
    b.ne 9f
    ldr w9, [x22, #SD_ON]
    cbz w9, 9f
    b 20f
3:  ADR x9, sr
    ldr x9, [x9, #HO_LVL]
    ldp w10, w11, [x9, #LVL_MINY]       ; LVL_HEIGHT
    add w10, w10, w11
    ldr w9, [sp, #4]
    cmp w9, w10
    b.lt 4f
    mov x0, sp                          ; above the world: the block as it is
    bl correct
    b 9f
4:  cbz w21, 10f
    cmp w21, #2
    b.eq 20f
    b.hi 30f
    ldr w9, [x22, #SD_ON]               ; CHANGE_DESTROY_DIRECTION
    cbz w9, 9f
    str w23, [x22, #SD_FACE]
    b 9f
10: ; START
    bl pl_of
    ldr w25, [x9, #PL_MODE]
    cmp w25, #GM_SPECTATOR
    b.eq 9f
    bl turn_in
    cmp w25, #GM_CREATIVE
    b.ne 11f
    mov x0, sp
    bl break_at
    bl turn_out
    b 9f
11: mov x0, sp
    bl state_at
    mov w26, w0
    bl _gm_may_break
    cbnz w0, 12f
    bl turn_out                         ; adventure
    b 9f
12: mov w27, #0
    mov w0, w26
    bl air
    cbnz w0, 13f
    mov w27, #1
    ldp w0, w1, [sp]
    ldr w2, [sp, #8]
    bl _bg_mine_start                   ; attack_block
    mov x0, sp
    bl rate_at
    fmov s8, s0
13: bl turn_out
    mov w9, #1
    stp w9, w9, [x22, #SD_ON]
    ldp w10, w11, [sp]
    ldr w12, [sp, #8]
    stp w10, w11, [x22, #SD_POS]
    str w12, [x22, #SD_POS + 8]
    str w23, [x22, #SD_FACE]
    mov w9, #-1
    str w9, [x22, #SD_SHOWN]
    ldr w9, [x22, #SD_TICKS]
    str w9, [x22, #SD_START]
    mov w9, #1
    str w9, [x22, #SD_MINING]
    stp wzr, wzr, [x22, #SD_RATE]
    cbz w27, 14f
    str s8, [x22, #SD_RATE]
    fmov s1, #1.0
    fcmp s8, s1
    b.ge 9f                             ; one hit: dig_tick breaks it, and nothing stays for a later STOP
14: mov w9, #1
    str w9, [x22, #SD_HAS]
    stp w10, w11, [x22, #SD_DPOS]
    str w12, [x22, #SD_DPOS + 8]
    cbz w27, 9f
    bl feedback
    b 9f
20: ; ABORT
    str wzr, [x22, #SD_ON]
    str wzr, [x22, #SD_MINING]
    mov x0, sp
    mov w1, #-1
    bl crack
    b 9f
30: ; STOP: guest_stop_digging, stop_dig
    str wzr, [x22, #SD_ON]
    str wzr, [x22, #SD_MINING]
    ldr w9, [x22, #SD_HAS]
    cbz w9, 9f
    ldp w10, w11, [sp]
    ldr w12, [sp, #8]
    ldp w13, w14, [x22, #SD_DPOS]
    ldr w15, [x22, #SD_DPOS + 8]
    cmp w10, w13
    ccmp w11, w14, #0, eq
    ccmp w12, w15, #0, eq
    b.ne 9f
    mov x0, sp
    bl state_at
    bl air
    cbz w0, 31f
    mov x0, sp                          ; broken already
    mov w1, #-1
    bl crack
    b 9f
31: bl turn_in
    mov x0, sp
    bl rate_at
    bl turn_out
    ldp w9, w10, [x22, #SD_START]       ; SD_TICKS
    sub w9, w10, w9
    add w9, w9, #1
    scvtf s1, w9
    fmul s0, s0, s1
    MOV32 w9, 0x3f333333                ; 0.7
    fmov s1, w9
    fcmp s0, s1
    b.ge 32f
    ldr w9, [x22, #SD_LATE]             ; too early: his count here goes on without him
    cbnz w9, 9f
    mov w9, #1
    str w9, [x22, #SD_LATE]
    ldp w10, w11, [sp]
    ldr w12, [sp, #8]
    stp w10, w11, [x22, #SD_LPOS]
    str w12, [x22, #SD_LPOS + 8]
    ldr w9, [x22, #SD_START]
    str w9, [x22, #SD_LSTART]
    b 9f
32: bl turn_in
    mov x0, sp
    bl break_at
    bl turn_out
    mov x0, sp
    mov w1, #-1
    bl crack
    b 9f
40: bl item_action
9:  LEAVE

; dig_tick(x19): ServerPlayerGameMode.tick
dig_tick:
    ENTER
    add x22, x19, #SG_DIG
    ldr w9, [x22, #SD_TICKS]
    add w9, w9, #1
    str w9, [x22, #SD_TICKS]
    ldr w23, [x22, #SD_LATE]
    cbz w23, 3f
    ; guest_delayed_destroy: the progress is rate * (start + 1), as in 26.3
    add x0, x22, #SD_LPOS
    bl state_at
    bl air
    cbnz w0, 2f
    bl turn_in
    add x0, x22, #SD_LPOS
    bl rate_at
    bl turn_out
    ldr w9, [x22, #SD_LSTART]
    add w9, w9, #1
    ucvtf s1, w9
    fmul s8, s0, s1
    fmov s1, #10.0
    fmul s0, s8, s1
    fcvtzs w1, s0
    add x0, x22, #SD_LPOS
    bl stage
    fmov s1, #1.0
    fcmp s8, s1
    b.lt 3f
    bl turn_in
    add x0, x22, #SD_LPOS
    bl break_at
    bl turn_out
2:  str wzr, [x22, #SD_LATE]
3:  ldr w9, [x22, #SD_ON]
    cbz w9, 9f
    add x0, x22, #SD_POS
    bl state_at
    bl air
    cbz w0, 4f
    str wzr, [x22, #SD_ON]
    str wzr, [x22, #SD_MINING]
    b 9f
4:  ldr w9, [x22, #SD_MINING]
    cbz w9, 9f
    bl turn_in
    add x0, x22, #SD_POS
    bl rate_at
    bl turn_out
    str s0, [x22, #SD_RATE]
    ldr w24, [x22, #SD_COUNT]
    add w24, w24, #1
    str w24, [x22, #SD_COUNT]
    fmov s1, #1.0
    fcmp s0, s1
    b.lt 5f
    cmp w24, #1
    b.ne 5f
    str wzr, [x22, #SD_ON]              ; one hit is enough
    str wzr, [x22, #SD_MINING]
    bl turn_in
    add x0, x22, #SD_POS
    bl break_at
    bl turn_out
    b 9f
5:  cbnz w23, 9f                        ; while a delayed destroy stands the dig is not heard or seen
    bl turn_in                          ; destroy_progress_event: his own screen has it
    ADR x9, sr
    ldr x0, [x9, #HO_LVL]
    MOV32 w1, 2019
    tst w24, #3
    cinc w1, w1, eq
    ldp w2, w3, [x22, #SD_POS]
    ldr w4, [x22, #SD_POS + 8]
    ldr w5, [x22, #SD_FACE]
    bl _lvl_event
    bl turn_out
    bl feedback
9:  LEAVE

; feedback(x19, x22): guest_dig_feedback
feedback:
    ENTER
    ldr w9, [x22, #SD_ON]
    ldr w10, [x22, #SD_MINING]
    tst w9, w10
    b.eq 9f
    ldp w9, w10, [x22, #SD_START]
    sub w9, w10, w9
    add w9, w9, #1
    ucvtf s1, w9
    ldr s0, [x22, #SD_RATE]
    fmul s0, s0, s1
    fmov s1, #10.0
    fmul s0, s0, s1
    fcvtzs w1, s0
    add x0, x22, #SD_POS
    bl stage
9:  LEAVE
; stage(x19, x22, const i32 pos[3], w1 progress): a crack other than the last one told. guest_destroy_stage
stage:
    ldr w9, [x22, #SD_SHOWN]
    cmp w1, w9
    b.eq 1f
    tbnz w1, #31, 1f
    str w1, [x22, #SD_SHOWN]
    b crack
1:  ret
; crack(x19, const i32 pos[3], w1 progress, -1 = none): to the other guests closer than 32 blocks. The host does not see it yet
crack:
    ENTER
    mov x21, x0
    mov w22, w1
    PKT C_BLOCK_DESTRUCTION
    ldr w1, [x19, #SG_ID]
    W varint
    mov x1, x21
    W pos
    and w1, w22, #0xff
    W u8
    mov x0, x21
    ldr w1, [x19, #SG_ID]
    mov w2, #32
    bl send_near
    LEAVE
; correct(x19, const i32 pos[3]): hub/terrain.rs send_block_correction
correct:
    ENTER
    mov x21, x0
    bl state_at
    mov w22, w0
    PKT C_BLOCK_UPDATE
    mov x1, x21
    W pos
    VAR w22
    SEND
    LEAVE
; acks(): send_acknowledgements, after the changes were sent
acks:
    ENTER
    ADR x19, srv_guests
    mov w20, #MAXG
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    ldr w21, [x19, #SG_DIG + SD_ACK]
    tbnz w21, #31, 2f
    mov w9, #-1
    str w9, [x19, #SG_DIG + SD_ACK]
    PKT C_BLOCK_CHANGED_ACK
    VAR w21
    SEND
2:  add x19, x19, #SG_SIZE
    subs w20, w20, #1
    b.ne 1b
    LEAVE
; reaches(x19, const i32 pos[3]) -> w0 1: lan/reach.rs within_block_range with 4.5, creative 5, and 1 more. Not in a turn
reaches:
    ldr x9, [x19, #SG_PL]
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS + 16]
    ldr w10, [x19, #SG_FLAGS]
    LITD d3, Leyes
    tst w10, #SF_SNEAK
    b.eq 1f
    LITD d3, Leyes_low
1:  fadd d1, d1, d3
    ldr w10, [x9, #PL_MODE]
    fmov d4, #5.5
    fmov d5, #6.0
    cmp w10, #GM_CREATIVE
    fcsel d4, d5, d4, eq
    ldp w11, w12, [x0]
    ldr w13, [x0, #8]
    fmov d7, #1.0
    fmov d16, xzr
    reach_axis 0, 11
    reach_axis 1, 12
    reach_axis 2, 13
    fmul d4, d4, d4
    fcmp d16, d4
    cset w0, lt
    ret
; state_at(const i32 pos[3]) -> w0
state_at:
    ldp w1, w2, [x0]
    ldr w3, [x0, #8]
    ADR x9, sr
    ldr x0, [x9, #HO_LVL]
    b _lvl_get
; air(w0 state) -> w0 1
air:
    PUSH
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    ubfx w0, w9, #11, #1                ; SF_AIR
    POP
; in a turn. rate_at(const i32 pos[3]) -> s0 destroy_progress
rate_at:
    PUSH
    bl state_at
    ADR x9, sr
    ldr x9, [x9, #HO_PL]
    ldr w9, [x9, #PL_FLAGS]
    ubfx w1, w9, #6, #1                 ; PF_EYEWATER
    bfi w1, w9, #1, #1                  ; PF_GROUND
    bl _sv_dig
    POP
; break_at(const i32 pos[3])
break_at:
    ldp w9, w1, [x0]
    ldr w2, [x0, #8]
    mov w0, w9
    b _sv_break
; ---------------------------------------------------------------- a guest's things. lan/hub.rs send_inventory, tick_guest;
; lan/guest.rs told_selected; lan_actions/packets.rs
; SM: what he was last told of slots, so that only what is different goes out (AbstractContainerMenu.remoteSlots). A slot of
; his inventory has one place here in every menu, so that a menu that closes leaves behind what it told (transferState).
.set NSENT, 132
.set SM_KNOWN, 0                    ; u8[NSENT] 1 = he has what is in SM_SENT
.set SM_STATE, NSENT                ; u32 the state number of slot packets
.set SM_SENT, 144                   ; SK[NSENT]: the inventory's 41, 90 of a menu's own, what hangs on the mouse
.set SM_OWN, 41
.set SM_CARRIED, 131
.set SM_SIZE, SM_SENT + NSENT*SK_SIZE

; _srv_slot(WB*, const SK*): a stack at the end of a packet, with the components of one of our own
FN _srv_slot
    ENTER SK_SIZE
    mov x19, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    bl _item_copy
    mov x0, sp
    bl _iw_net
    mov x0, x19
    mov x1, sp
    bl _nw_slot
    mov x0, sp
    bl _item_clear
    LEAVE
; from_net(SK*) -> w0 1: a stack as the network left it becomes one of our own. 0 = there is no such item
from_net:
    ENTER 48
    mov x19, x0
    ldp w1, w9, [x19]
    cbz w1, 8f
    cmp w9, #0
    b.le 8f
    CSTR x0, "minecraft:item"
    bl _reg_name
    cbz x0, 9f
    ldr x9, [x19, #SK_COMP]
    cbz x9, 8f
    mov x0, x19
    bl _iw_item
    ldr w21, [x19, #SK_DAMAGE]
    ldr x20, [x19, #SK_COMP]
    str xzr, [x19, #SK_COMP]
    mov x0, sp
    add x1, x20, #CM_BYTES
    ldr w2, [x20, #CM_LEN]
    bl _nbtr_root
    cbz w0, 1f
    mov x0, x19
    mov x1, sp
    bl _item_comp_set
1:  mov x0, x20
    bl _item_comp_release
    str w21, [x19, #SK_DAMAGE]
8:  mov w0, #1
9:  LEAVE
; same_stack(const SK*, const SK*) -> w0 1: nothing to tell. ItemStack.matches
same_stack:
    ldp x9, x10, [x0]
    ldp x11, x12, [x1]
    ldr x13, [x0, #SK_COMP]
    ldr x14, [x1, #SK_COMP]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ccmp x13, x14, #0, eq
    b.eq 1f
    asr x10, x9, #32                ; counts
    asr x12, x11, #32
    cmp w9, #0                      ; empty is empty, whatever is left in it
    csel x10, xzr, x10, eq
    cmp w11, #0
    csel x12, xzr, x12, eq
    bic x10, x10, x10, asr #63
    bic x12, x12, x12, asr #63
    cmp x10, x12
    b.ne 2f
    cbz x10, 1f
    b _item_same
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret
; told(x20 SM*, w0 place, x1 SK*): he has this one there now
told:
    PUSH
    add x9, x20, #SM_KNOWN
    mov w10, #1
    strb w10, [x9, w0, uxtw]
    ubfiz x16, x0, #5, #32
    add x0, x20, x16
    add x0, x0, #SM_SENT
    bl _item_copy
    POP
; place_of(w0 slot of the menu he sees) -> x0 its SK*, w1 its place in SM. In his turn
place_of:
    PUSH
    ADR x9, _sv_open
    ldr w9, [x9]
    cbnz w9, 2f
    str x0, [sp, #-16]!
    bl _play_inv_slot
    ldr x1, [sp], #16
    tbnz w0, #31, 1f
    mov w1, w0
    ADR x9, _sv_inv
    ubfiz x16, x0, #5, #32
    add x0, x9, x16
    b 9f
1:  add w1, w1, #SM_OWN             ; the grid of a menu that is not open
    ADR x0, Lnothing
    b 9f
2:  ADR x9, _sv_menu + MN_SLOTS
    add x9, x9, w0, uxtw #4
    add w1, w0, #SM_OWN
    ldr x0, [x9, #MS_STACK]
    ADR x9, _sv_inv
    sub x9, x0, x9
    cmp x9, #IV_N*SK_SIZE
    b.hs 9f
    lsr x1, x9, #5
9:  POP
; how_many_slots() -> w0. In his turn
how_many_slots:
    ADR x9, _sv_open
    ldr w9, [x9]
    mov w0, #46
    cbz w9, 1f
    ADR x9, _sv_menu
    ldr w0, [x9, #MN_NSLOTS]
1:  ret
; carried() -> x0 what hangs on his mouse. In his turn
carried:
    ADR x9, _sv_open
    ldr w9, [x9]
    ADR x0, Lnothing
    cbz w9, 1f
    ADR x0, _sv_menu + MN_CARRIED
1:  ret
.section __TEXT,__const
.p2align 4
Lnothing: .space SK_SIZE
.text
next_state: ; x20 SM -> w1
    ldr w1, [x20, #SM_STATE]
    add w1, w1, #1
    and w1, w1, #0x7fff
    str w1, [x20, #SM_STATE]
    ret
; whole_menu(x19): every slot, in his turn. AbstractContainerMenu.sendAllDataToRemote
whole_menu:
    ENTER
    ldr x20, [x19, #SG_MENU]
    PKT C_CONTAINER_SET_CONTENT
    bl window
    VAR w0
    bl next_state
    W varint
    bl how_many_slots
    mov w22, w0
    VAR w22
    mov w21, #0
1:  mov w0, w21
    bl place_of
    mov x23, x0
    mov w0, w1
    mov x1, x23
    bl told
    ADR x0, srv_w
    mov x1, x23
    bl _srv_slot
    add w21, w21, #1
    cmp w21, w22
    b.lo 1b
    bl carried
    mov x23, x0
    mov w0, #SM_CARRIED
    mov x1, x23
    bl told
    ADR x0, srv_w
    mov x1, x23
    bl _srv_slot
    SEND
    LEAVE
; menu_changes(x19): the slots that are not as he was told, in his turn. AbstractContainerMenu.broadcastChanges
menu_changes:
    ENTER
    ldr x20, [x19, #SG_MENU]
    bl how_many_slots
    mov w22, w0
    mov w21, #0
1:  mov w0, w21
    bl place_of
    mov x23, x0
    mov w24, w1
    bl is_told
    cbnz w0, 2f
    PKT C_CONTAINER_SET_SLOT
    bl window
    VAR w0
    bl next_state
    W varint
    mov w1, w21
    W u16
    ADR x0, srv_w
    mov x1, x23
    bl _srv_slot
    SEND
    mov w0, w24
    mov x1, x23
    bl told
2:  add w21, w21, #1
    cmp w21, w22
    b.lo 1b
    bl carried
    mov x23, x0
    mov w24, #SM_CARRIED
    bl is_told
    cbnz w0, 9f
    PKT C_SET_CURSOR_ITEM
    ADR x0, srv_w
    mov x1, x23
    bl _srv_slot
    SEND
    mov w0, w24
    mov x1, x23
    bl told
9:  LEAVE
is_told: ; (x23 SK*, w24 place) -> w0
    add x9, x20, #SM_KNOWN
    ldrb w0, [x9, w24, uxtw]
    cbz w0, 1f
    mov x0, x23
    ubfiz x16, x24, #5, #32
    add x1, x20, x16
    add x1, x1, #SM_SENT
    b same_stack
1:  ret

; wears(x0 SK[6] as it was, x1 IV*, w2 the slot in the hand) -> w0 a bit for each that is another one now: main hand, off
; hand, feet, legs, chest, head. LivingEntity.collectEquipmentChanges
wears:
    ENTER
    mov x20, x0
    mov x21, x1
    mov w22, w2
    mov w23, #0
    mov w24, #0
1:  add w9, w23, #34                    ; 2..5 -> 36..39
    cmp w23, #1
    mov w10, #40
    csel w9, w10, w9, eq
    csel w9, w22, w9, lo
    ubfiz x16, x9, #5, #32
    add x25, x21, x16
    mov x0, x20
    mov x1, x25
    bl same_stack
    cbnz w0, 2f
    mov x0, x20
    mov x1, x25
    bl _item_copy
    mov w9, #1
    lsl w9, w9, w23
    orr w24, w24, w9
2:  add x20, x20, #SK_SIZE
    add w23, w23, #1
    cmp w23, #6
    b.lo 1b
    mov w0, w24
    LEAVE
; guest_wears(x19): the same for him, and his body on the host's screen has it on too
guest_wears:
    ENTER
    ldr x9, [x19, #SG_PL]
    ldr w2, [x9, #PL_SLOT]
    add x0, x19, #SG_GEAR
    ldr x1, [x19, #SG_IV]
    bl wears
    str w0, [x19, #SG_NEWGEAR]
    ldr w0, [x19, #SG_ID]
    bl _ent_by_id
    cbz x0, 9f
    add x20, x0, #EN_EQUIP
    add x21, x19, #SG_GEAR
    mov w22, #6
1:  mov x0, x20                         ; every tick: the body may be a new one
    mov x1, x21
    bl same_stack
    cbnz w0, 2f
    mov x0, x20
    mov x1, x21
    bl _item_copy
2:  add x20, x20, #SK_SIZE
    add x21, x21, #SK_SIZE
    subs w22, w22, #1
    b.ne 1b
9:  LEAVE
; things_tick(x19): the end of a tick
things_tick:
    ENTER
    ldr w9, [x19, #SG_THROWN]           ; TickThrottler
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    str w9, [x19, #SG_THROWN]
    bl guest_wears
    bl turn_in
    bl menu_changes
    bl turn_out
    LEAVE
; things_free(x19): he is gone, and what he had with him (gap: until players are saved)
things_free:
    ENTER
    ldr x20, [x19, #SG_MENU]
    cbz x20, 9f
    bl turn_in                          ; an open chest closes, what hangs on his mouse goes back
    bl _sv_close
    bl turn_out
    add x20, x20, #SM_SENT
    mov w21, #NSENT
1:  mov x0, x20
    bl _item_clear
    add x20, x20, #SK_SIZE
    subs w21, w21, #1
    b.ne 1b
    ldr x0, [x19, #SG_MENU]
    bl _free
    add x20, x19, #SG_GEAR
    mov w21, #6
2:  mov x0, x20
    bl _item_clear
    add x20, x20, #SK_SIZE
    subs w21, w21, #1
    b.ne 2b
    ldr x0, [x19, #SG_IV]
    bl _inv_clear
9:  LEAVE

; ---------------------------------------------------------------- menus. lan/containers.rs, lan_actions/packets.rs, menus.rs
; window() -> w0 the number of the menu he sees, 0 = his inventory. In his turn
window:
    ADR x9, _sv_open
    ldr w0, [x9]
    cbz w0, 1f
    ADR x9, _sv_menu
    ldp w10, w0, [x9]                   ; MN_KIND, MN_ID
    cmp w10, #MK_INVENTORY
    csel w0, wzr, w0, eq
1:  ret
; hashed(x20 RB*) -> x0 where a HashedStack begins, x1 its end; both 0 on an error
hashed:
    ENTER
    ldr x21, [x20]                      ; RB_PTR
    R bool
    cbz w0, 3f
    R varint
    R varint
    mov x0, x20
    mov w1, #256
    bl _nb_count
    mov w22, w0
1:  cbz w22, 2f
    sub w22, w22, #1
    R varint
    R i32
    b 1b
2:  mov x0, x20
    mov w1, #256
    bl _nb_count
    mov w22, w0
21: cbz w22, 3f
    sub w22, w22, #1
    R varint
    b 21b
3:  ldr x9, [x20, #RB_ERR]
    ldr x1, [x20]
    mov x0, x21
    cmp x9, #0
    csel x0, x0, xzr, eq
    csel x1, x1, xzr, eq
    LEAVE
; is_hashed(const SK*, x1 from, x2 to) -> w0 1: what he says he has there is this stack. A component whose hash nobody here can
; work out makes it 0: then he is told once more
is_hashed:
    ENTER SK_SIZE + RB_SIZE
    mov x19, x0
    mov x20, x1
    sub x21, x2, x1
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    mov x1, x19
    bl _item_copy
    mov x0, sp
    bl _iw_net
    mov w22, #0                         ; how many components it has
    ldr x9, [sp, #SK_COMP]
    cbz x9, 1f
    ADR x0, srv_n
    bl _nw_reset
    ADR x0, srv_n
    mov x1, sp
    bl _nw_slot
    ADR x9, srv_n
    ldp x1, x2, [x9]
    add x0, sp, #SK_SIZE
    bl _nb_init
    bl 9f
    bl 9f
    bl 9f
    mov w22, w0
    ldr w9, [sp, #SK_DAMAGE]
    cmp w9, #0
    cset w9, ne
    sub w22, w22, w9
1:  ADR x0, srv_n
    bl _nw_reset
    ADR x0, srv_n
    mov x1, sp
    bl _nw_hashed
    mov w23, #0
    ADR x9, srv_n
    ldp x1, x2, [x9]
    cmp x2, x21
    b.ne 8f
    mov x0, x20
    bl _memcmp
    cbnz w0, 8f
    mov w23, #1
    cbz w22, 8f
    ADR x9, srv_n
    ldp x1, x2, [x9]
    add x1, x1, #1
    sub x2, x2, #1
    add x0, sp, #SK_SIZE
    bl _nb_init
    bl 9f
    bl 9f
    bl 9f
    ldr w9, [sp, #SK_DAMAGE]
    cmp w9, #0
    cset w9, ne
    sub w0, w0, w9
    cmp w0, w22
    cset w23, eq
8:  mov x0, sp
    bl _item_clear
    mov w0, w23
    LEAVE
9:  add x0, sp, #SK_SIZE
    b _nb_varint
; claim(x19, x21 from, x22 to, x23 SK*, w24 place): he says he has that there. RemoteSlot.receive
claim:
    ENTER
    ldr x20, [x19, #SG_MENU]
    add x9, x20, #SM_KNOWN
    strb wzr, [x9, w24, uxtw]
    mov x0, x23
    mov x1, x21
    mov x2, x22
    bl is_hashed
    cbz w0, 9f
    mov w0, w24
    mov x1, x23
    bl told
9:  LEAVE

; h_click: ServerboundContainerClick: v window, v state, i16 slot, i8 button, v input CK_*, changed slots {i16, hashed}, hashed on
; the mouse. handleContainerClick
.set MAXCHANGED, 128
h_click:
    ENTER 32 + MAXCHANGED*24
    R varint
    str w0, [sp]
    R varint
    str w0, [sp, #4]
    R i16
    sxth w21, w0
    R i8
    sxtb w22, w0
    R varint
    mov w23, w0
    mov x0, x20
    mov w1, #MAXCHANGED
    bl _nb_count
    mov w24, w0
    add x25, sp, #32
    mov w26, w24
1:  cbz w26, 2f
    sub w26, w26, #1
    R i16
    sxth x0, w0
    str x0, [x25], #8
    bl hashed
    stp x0, x1, [x25], #16
    b 1b
2:  bl hashed
    stp x0, x1, [sp, #16]
    cmp w23, #CK_PICKUP_ALL             ; ContainerInput
    b.ls 3f
    mov x0, x20
    CSTR x1, "Failed to decode packet 'serverbound/minecraft:container_click'"
    bl _nb_fail
3:  ldr x9, [x20, #RB_ERR]
    cbnz x9, 99f
    bl turn_in
    bl window
    ldr w9, [sp]
    cmp w0, w9
    b.ne 98f
    ADR x9, _sv_dead
    ldr w9, [x9]
    cbnz w9, 97f
    bl _gm_spectator
    cbnz w0, 97f
    ADR x9, _sv_open                    ; he does not say when he opens his inventory
    ldr w9, [x9]
    cbnz w9, 4f
    bl _sv_open_inventory
    cbz x0, 98f
4:  bl how_many_slots
    cmn w21, #999
    b.eq 5f
    cmp w21, w0                         ; -1 too: on the frame
    b.hs 6f
5:  mov w0, w21
    mov w1, w22
    mov w2, w23
    bl _sv_click
6:  add x25, sp, #32                    ; what he believes
    ldr x20, [x19, #SG_MENU]
61: cbz w24, 62f
    sub w24, w24, #1
    ldr x26, [x25], #8
    ldp x27, x28, [x25], #16
    bl how_many_slots
    cmp w26, w0
    b.hs 61b
    mov w0, w26
    bl place_of
    bl 7f
    b 61b
62: bl carried
    mov w1, #SM_CARRIED
    ldp x27, x28, [sp, #16]
    bl 7f
    ldr w9, [sp, #4]
    ldr w10, [x20, #SM_STATE]
    cmp w9, w10
    b.ne 97f
    bl menu_changes
    b 98f
97: bl whole_menu
98: bl turn_out
99: LEAVE
7:  stp x29, x30, [sp, #-48]!
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    mov x21, x27
    mov x22, x28
    mov x23, x0
    mov w24, w1
    bl claim
    ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; h_close: ServerboundContainerClose: v window
h_close:
    ENTER
    R varint
    mov w21, w0
    bl turn_in
    bl window
    cmp w0, w21
    b.ne 1f
    bl _sv_close
1:  bl turn_out
    LEAVE

; item_action(x19, w21 4 drop the stack, 5 drop one, 8 swap hands): packets.rs. 6, 7 and 9 come with using items
item_action:
    ENTER
    cmp w21, #8
    b.eq 5f
    cmp w21, #5
    b.hi 9f
    bl turn_in
    cmp w21, #4
    cset w0, eq
    bl _sv_throw
    ldr x20, [x19, #SG_MENU]            ; told_selected: he has done it already
    ADR x9, _sv_inv
    ldr w0, [x9, #IV_SELECTED]
    ubfiz x16, x0, #5, #32
    add x1, x9, x16
    bl told
    bl turn_out
    LEAVE
5:  bl turn_in
    bl _sv_swap
    bl turn_out
9:  LEAVE
; h_creative: ServerboundSetCreativeModeSlot: v16 slot, a stack
h_creative:
    ENTER SK_SIZE
    R i16
    sxth w21, w0
    mov x0, x20
    mov x1, sp
    bl _nb_slot_delim
    ldr x9, [x20, #RB_ERR]
    cbnz x9, 9f
    ldr w9, [sp, #SK_COUNT]             ; validatedStreamCodec
    cmp w9, #99
    b.gt 7f
    mov x0, sp
    bl from_net
    cbz w0, 7f
    ldr x9, [x19, #SG_PL]
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.ne 9f
    mov x0, sp
    bl _item_empty
    mov w22, w0
    cbnz w22, 1f
    mov x0, sp
    bl _item_max
    ldr w9, [sp, #SK_COUNT]
    cmp w9, w0
    b.gt 9f
1:  tbnz w21, #31, 5f
    sub w9, w21, #5                     ; 1 to 4, his crafting grid: with menus
    cmp w9, #40
    b.hi 9f
    mov w0, w21
    bl _play_inv_slot
    mov w23, w0
    ldr x24, [x19, #SG_IV]
    ubfiz x16, x23, #5, #32
    add x0, x24, x16
    mov x1, sp
    bl _item_copy
    ldr w9, [x24, #IV_CHANGED]
    add w9, w9, #1
    str w9, [x24, #IV_CHANGED]
    ldr x20, [x19, #SG_MENU]            ; setRemoteSlot: he has it there
    mov w0, w23
    mov x1, sp
    bl told
    b 9f
5:  cbnz w22, 9f                        ; out of the window
    ldr w9, [x19, #SG_THROWN]
    cmp w9, #1480
    b.ge 9f
    add w9, w9, #20
    str w9, [x19, #SG_THROWN]
    bl turn_in
    ADR x9, sr
    ldr x0, [x9, #HO_LVL]
    ldr x2, [x9, #HO_PL]
    mov x1, sp
    mov w3, #0
    bl _item_throw
    bl turn_out
9:  mov x0, sp
    bl _item_clear
    LEAVE
7:  mov x0, x20
    CSTR x1, "Failed to decode packet 'serverbound/minecraft:set_creative_mode_slot'"
    bl _nb_fail
    b 9b
; h_pick: ServerboundPickItemFromBlock: position, u8 with the block entity's data (gap). handlePickItemFromBlock, tryPickItem
h_pick:
    ENTER 16
    mov x0, x20
    mov x1, sp
    bl _nb_pos
    R bool
    ldr x9, [x20, #RB_ERR]
    cbnz x9, 9f
    ADR x9, sr
    ldr x0, [x9, #HO_LVL]
    ldr w1, [sp]
    ldr w2, [sp, #8]
    bl _lvl_loaded
    cbz w0, 9f
    mov x0, sp
    bl reaches
    cbz w0, 9f
    mov x0, sp
    bl state_at
    mov w21, w0
    bl _st_rec
    ldrh w9, [x0, #ST_ITEM]
    cbz w9, 9f
    ldr x9, [x19, #SG_PL]
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 9f
    bl turn_in
    mov w0, w21
    bl _sv_pick
    bl turn_out
    PKT C_SET_HELD_SLOT
    ldr x9, [x19, #SG_PL]
    ldr w1, [x9, #PL_SLOT]
    W varint
    SEND
9:  LEAVE

; ---------------------------------------------------------------- moving. hub.rs move_player, position_change
h_pos:
    mov w1, #1
    b move
h_posrot:
    mov w1, #3
    b move
h_rot:
    mov w1, #2
    b move
h_status:
    mov w1, #0
move: ; x19, x20 = RB*, w1: 1 with a position, 2 with a look
    ENTER 80
    mov w21, w1
    ldr x22, [x19, #SG_PL]
    ldp d8, d9, [x22, #PL_POS]
    ldr d10, [x22, #PL_POS + 16]
    ldp s11, s12, [x22, #PL_YAW]
    tbz w21, #0, 1f
    R f64
    fmov d8, d0
    R f64
    fmov d9, d0
    R f64
    fmov d10, d0
1:  tbz w21, #1, 1f
    R f32
    fmov s11, s0
    R f32
    fmov s12, s0
1:  R u8
    mov w23, w0
    ldr x9, [x20, #RB_ERR]
    cbnz x9, 9f
    fcmp d8, d8
    b.vs 97f
    fcmp d9, d9
    b.vs 97f
    fcmp d10, d10
    b.vs 97f
    fsub s0, s11, s11                   ; not 0 for what is not finite
    fsub s1, s12, s12
    fadd s0, s0, s1
    fcmp s0, s0
    b.vs 97f
    ldr w9, [x19, #SG_FLAGS]
    tbz w21, #0, 1f
    tst w9, #SF_POSNOW                  ; a second one in a tick of his
    b.ne 97f
    orr w9, w9, #SF_POSNOW
    str w9, [x19, #SG_FLAGS]
1:  tst w9, #SF_LOADED
    b.ne 1f
    ldr w10, [x19, #SG_SINCE]
    cmp w10, #60
    b.lo 9f
1:  tst w9, #SF_AWAIT
    b.eq 2f
    ADR x9, sr
    ldr w9, [x9, #SR_TICK]
    ldr w10, [x19, #SG_TPTICK]
    sub w9, w9, w10
    cmp w9, #20
    b.ls 1f
    ldp d0, d1, [x19, #SG_TPPOS]
    ldr d2, [x19, #SG_TPPOS + 16]
    bl teleport
1:  tbz w21, #1, 9f
    bl look
    b 9f
2:  bl position_change
9:  LEAVE
97: KICK "multiplayer.disconnect.invalid_player_movement"
    LEAVE
; position_change(x19, x22 PL, d8-d10 where to, s11 yaw, s12 pitch, w21 1 position | 2 look, w23 1 = on the ground)
position_change:
    ENTER 112
    ADR x9, Llimits
    ldp d0, d1, [x9]
    fneg d2, d0
    fneg d3, d1
    fminnm d8, d8, d0
    fmaxnm d8, d8, d2
    fminnm d10, d10, d0
    fmaxnm d10, d10, d2
    fminnm d9, d9, d1
    fmaxnm d9, d9, d3
    ; moved too quickly: what he has done since the tick began, for the packets that came in it. How fast he was already
    ; counts as 0 until step C (hub.rs takes g.motion's velocity off)
    ldp w9, w10, [x19, #SG_RECV]
    add w9, w9, #1
    str w9, [x19, #SG_RECV]
    sub w9, w9, w10
    cmp w9, #5
    csinc w9, w9, wzr, ls               ; more than 5 count as 1
    ldp d0, d1, [x19, #SG_FIRST]
    ldr d2, [x19, #SG_FIRST + 16]
    fsub d0, d8, d0
    fsub d1, d9, d1
    fsub d2, d10, d2
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    mov w10, #100
    mul w9, w9, w10
    scvtf d1, w9
    fcmp d0, d1
    b.gt 96f
    ldr w9, [x22, #PL_MODE]
    mov w24, #0                         ; came down onto something
    cmp w9, #GM_SPECTATOR
    b.eq 5f
    bl body_copy                        ; -> x25 his body where he was
    cbz x25, 5f
    ldp d0, d1, [x22, #PL_POS]
    ldr d2, [x22, #PL_POS + 16]
    fsub d0, d8, d0
    fsub d1, d9, d1
    fsub d2, d10, d2
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x0, x25
    mov x1, sp
    add x2, sp, #24
    bl _ent_collide
    ldp d0, d1, [sp]
    ldp d2, d3, [sp, #16]               ; wanted z, moved x
    ldp d4, d5, [sp, #32]               ; moved y, z
    fcmp d1, d4
    cset w9, ne
    fcmp d1, #0.0
    csel w24, w9, wzr, mi
    fsub d0, d0, d3
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmadd d0, d2, d2, d0
    ldr w9, [x22, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.eq 3f
    LITD d1, Lfifth
    fcmp d0, d1
    b.le 3f
    movi d0, #0                         ; moved wrongly: back, unless he was stuck before
    ldp d1, d2, [x22, #PL_POS]
    ldr d3, [x22, #PL_POS + 16]
    bl body_boxes
    cbz w0, 96f
3:  LITD d0, Leps                       ; or into something he was not in
    fmov d1, d8
    fmov d2, d9
    fmov d3, d10
    bl body_boxes
    cbz w0, 5f
    mov w26, w0
    LITD d0, Leps
    ldp d1, d2, [x22, #PL_POS]
    ldr d3, [x22, #PL_POS + 16]
    add x0, sp, #32
    bl body_box
    ADR x27, srv_boxes
4:  add x9, sp, #32
    ld1 {v0.2d, v1.2d, v2.2d}, [x9]     ; low x y z, high x y z of the old box
    ld1 {v3.2d, v4.2d, v5.2d}, [x27], #48
    ext v6.16b, v1.16b, v2.16b, #8      ; high x y
    ext v7.16b, v4.16b, v5.16b, #8
    fcmgt v16.2d, v6.2d, v3.2d
    fcmgt v17.2d, v7.2d, v0.2d
    and v16.16b, v16.16b, v17.16b
    uminv s16, v16.4s
    fmov w9, s16
    mov d6, v2.d[1]
    mov d7, v5.d[1]
    fcmp d6, d4
    cset w10, gt
    fcmp d7, d1
    csel w10, w10, wzr, gt
    cmp w9, #0
    csel w10, w10, wzr, ne
    cbz w10, 96f
    subs w26, w26, #1
    b.ne 4b
5:  ; accepted. Does he float: not down, not onto something, nothing around him, and no right to
    mov w26, #0
    ldr d0, [x22, #PL_POS + 8]
    fsub d0, d9, d0
    LITD d1, Lhover
    fcmp d0, d1
    b.lt 6f
    cbnz w24, 6f
    ldr w9, [x22, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.eq 6f
    cmp w9, #GM_SPECTATOR
    b.eq 6f
    ldr w9, [x22, #PL_FLAGS]
    MOV32 w10, PF_GLIDE
    tst w9, w10
    b.ne 6f
    ldr x0, [x19, #SG_VT]
    ADR x9, sr
    ldr w1, [x9, #SR_LEVIT]
    bl _vit_effect
    tbz w0, #31, 6f
    bl air_around
    mov w26, w0
6:  ldp d0, d1, [x22, #PL_POS]
    ldr d2, [x22, #PL_POS + 16]
    stp d0, d1, [sp, #80]
    str d2, [sp, #96]
    stp d8, d9, [x22, #PL_POS]
    str d10, [x22, #PL_POS + 16]
    bl look
    ldr w9, [x19, #SG_FLAGS]
    mov w10, #(SF_GROUND | SF_FLOATS | SF_STANDS)
    bic w9, w9, w10
    ldr w11, [x22, #PL_FLAGS]
    bfi w11, w23, #0, #1                ; PF_GROUND
    str w11, [x22, #PL_FLAGS]
    tst w23, #1
    mov w10, #SF_GROUND
    csel w10, w10, wzr, ne
    orr w9, w9, w10
    orr w9, w9, w26, lsl #6             ; SF_FLOATS
    orr w9, w9, w24, lsl #7             ; SF_STANDS
    str w9, [x19, #SG_FLAGS]
    add x0, sp, #80
    bl way
9:  LEAVE
96: bl look
    ldp d0, d1, [x22, #PL_POS]
    ldr d2, [x22, #PL_POS + 16]
    bl teleport
    LEAVE
97: KICK "multiplayer.disconnect.invalid_player_movement"
    LEAVE
; look(s11 yaw, s12 pitch) into x22's PL. Entity.absSnapRotationTo
look:
    PUSH
    fmov s0, s11
    bl wrap
    str s0, [x22, #PL_YAW]
    fmov s0, s12
    bl wrap
    mov w9, #90
    scvtf s1, w9
    fneg s2, s1
    fminnm s0, s0, s1
    fmaxnm s0, s0, s2
    str s0, [x22, #PL_PITCH]
    POP
; body_copy() -> x25 a copy of his body, put where his PL is: several moves can come in one tick. 0 = he has none
body_copy:
    PUSH
    mov x25, #0
    ldr w0, [x19, #SG_ID]
    bl _ent_by_id
    cbz x0, 9f
    ADR x25, srv_body
    mov x1, x0
    mov x0, x25
    mov x2, #BODY_SIZE
    bl _memcpy
    ldp d0, d1, [x22, #PL_POS]
    ldr d2, [x22, #PL_POS + 16]
    stp d0, d1, [x25, #EN_POS]
    str d2, [x25, #EN_POS + 16]
    ldr w9, [x25, #EN_FLAGS]
    ldr w10, [x19, #SG_FLAGS]
    lsr w10, w10, #4                    ; SF_GROUND
    bfi w9, w10, #1, #1                 ; EF2_GROUND
    str w9, [x25, #EN_FLAGS]
    ldrb w9, [x22, #PL_POSE]
    LITS s0, Ltall
    LITS s1, Ltall + 4
    cmp w9, #5
    fcsel s0, s1, s0, eq
    str s0, [x25, #EN_HEIGHT]
9:  POP
.section __TEXT,__const
.p2align 2
Ltall: .float 1.8, 1.5                  ; EntityType PLAYER, Player.POSES crouching
.text
; body_box(f64 *out[6], d0 smaller by, d1-d3 at)
body_box:
    ADR x9, srv_body
    ldp s4, s5, [x9, #EN_WIDTH]
    fcvt d4, s4
    fcvt d5, s5
    fmov d6, #0.5
    fmul d4, d4, d6
    fsub d6, d1, d4
    fadd d6, d6, d0
    fadd d7, d2, d0
    stp d6, d7, [x0]
    fsub d6, d3, d4
    fadd d6, d6, d0
    fadd d7, d1, d4
    fsub d7, d7, d0
    stp d6, d7, [x0, #16]
    fadd d6, d2, d5
    fsub d6, d6, d0
    fadd d7, d3, d4
    fsub d7, d7, d0
    stp d6, d7, [x0, #32]
    ret
; body_boxes(d0 smaller by, d1-d3 at) -> w0 how many blocks' boxes are in his, in srv_boxes
body_boxes:
    ENTER 48
    mov x0, sp
    bl body_box
    ADR x9, sr
    ldr x0, [x9, #HO_LVL]
    mov x1, sp
    ADR x2, srv_boxes
    mov w3, #MAXBOX
    mov x4, #0
    bl _ent_boxes
    LEAVE
; air_around(d8-d10 at) -> w0 1: nothing but air around him. A chunk that is not there, or that he does not have yet, is
; no air. hub.rs no_blocks_around, hover_excused
air_around:
    ENTER 32
    fcvtms w1, d8
    fcvtms w2, d10
    asr w1, w1, #4
    asr w2, w2, #4
    ldr x0, [x19, #SG_CHUNKS]
    bl _sc_has
    cbz w0, 9f
    ADR x9, srv_body
    ldp s4, s5, [x9, #EN_WIDTH]
    fcvt d4, s4
    fcvt d5, s5
    LITD d6, Lfifth
    LITD d7, Lunder
    fmov d3, #0.5
    fmadd d4, d4, d3, d6                ; half + 0.0625
    fsub d0, d8, d4
    fcvtms w20, d0
    fadd d0, d8, d4
    fcvtms w21, d0
    fsub d0, d9, d6
    fsub d0, d0, d7
    fcvtms w22, d0
    fadd d0, d9, d5
    fadd d0, d0, d6
    fcvtms w23, d0
    fsub d0, d10, d4
    fcvtms w24, d0
    fadd d0, d10, d4
    fcvtms w25, d0
    ADR x9, sr
    ldr x26, [x9, #HO_LVL]
1:  mov w27, w24                        ; x
2:  mov x0, x26
    mov w1, w20
    mov w2, w27
    bl _lvl_loaded
    cbz w0, 9f
    mov w28, w22
3:  mov x0, x26
    mov w1, w20
    mov w2, w28
    mov w3, w27
    bl _ent_block
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldr w9, [x9, #ST_FLAGS]
    tst w9, #SF_AIR
    b.eq 8f
    add w28, w28, #1
    cmp w28, w23
    b.le 3b
    add w27, w27, #1
    cmp w27, w25
    b.le 2b
    add w20, w20, #1
    cmp w20, w21
    b.le 1b
    mov w0, #1
9:  LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- chat. hub/chat.rs
; jstr(char *out, x1 cap, const char *in, x3 len) -> x0 the end: a JSON string with its quotes
jstr:
    add x9, x0, x1
    sub x9, x9, #3                      ; room for an escape, a quote and the end
    mov w10, #'"'
    strb w10, [x0], #1
1:  cbz x3, 9f
    cmp x0, x9
    b.hs 9f
    sub x3, x3, #1
    ldrb w11, [x2], #1
    cbz w11, 9f
    cmp w11, #'"'
    mov w12, #'\\'
    ccmp w11, w12, #4, ne
    b.ne 2f
    strb w12, [x0], #1
2:  cmp w11, #32
    mov w12, #' '
    csel w11, w12, w11, lo
    strb w11, [x0], #1
    b 1b
9:  strb w10, [x0], #1
    strb wzr, [x0]
    ret
; red(cstr key): a red line for x19
red:
    PUSH
    str x0, [sp, #-16]!
    ADR x0, srv_text
    mov x1, #4096
    CSTR x2, "{\"color\":\"red\",\"translate\":\"%s\"}"
    bl _snprintf
    add sp, sp, #16
    PKT C_SYSTEM_CHAT
    ADR x0, srv_text
    bl nbt
    BYTE #0
    SEND
    POP
h_command: ; none for guests until step D
    PUSH
    sub sp, sp, #16
    mov x1, sp                          ; how many there are, for nobody
    R rest
    CSTR x0, "command.unknown.command"
    bl red
    POP
h_chat:
    ENTER 48 + 1040
    mov x0, x20
    mov w1, #256
    mov x2, sp
    bl _nb_str
    mov x21, x0
    ldr x22, [sp]
    R i64
    mov x23, x0                         ; time
    R i64
    mov x24, x0                         ; salt
    R bool
    cbz w0, 1f
    mov x0, x20
    mov x1, #256                        ; signed, though we asked for no signatures: passed on without
    bl _nb_bytes
1:  R varint                            ; LastSeenMessages.Update
    mov x0, x20
    mov x1, #4
    bl _nb_bytes
    ldr x9, [x20, #RB_ERR]
    cbnz x9, 9f
    mov x9, x21
    mov x10, x22
2:  cbz x10, 3f                         ; StringUtil.isAllowedChatCharacter
    sub x10, x10, #1
    ldrb w11, [x9], #1
    cmp w11, #32
    b.lo 96f
    cmp w11, #127
    b.eq 96f
    cmp w11, #0xc2
    b.ne 2b
    cbz x10, 3f
    ldrb w11, [x9]
    cmp w11, #0xa7                      ; the paragraph sign
    b.ne 2b
96: KICK "multiplayer.disconnect.illegal_characters"
    LEAVE
3: add x0, sp, #48                     ; broken UTF-8 becomes U+FFFD, as in Java
    mov x1, #1040
    mov x2, x21
    mov x3, x22
    bl _nb_utf8
    mov x22, x0
    add x21, sp, #48
    ldr w9, [x19, #SG_CHATVIS]
    cmp w9, #2
    b.ne 4f
    CSTR x0, "chat.disabled.options"
    bl red
    LEAVE
4:  bl name_nbt                         ; his name, in srv_n
    ADR x20, srv_guests
    mov w25, #MAXG
5:  ldr w9, [x20, #SG_ON]
    cbz w9, 6f
    ldr w9, [x20, #SG_CHATVIS]
    cbnz w9, 6f
    PKT C_PLAYER_CHAT
    ldr w1, [x20, #SG_GIDX]
    add w9, w1, #1
    str w9, [x20, #SG_GIDX]
    W varint
    add x1, x19, #SG_UB
    mov x2, #16
    W bytes
    BYTE #0                             ; index in his session
    BYTE #0                             ; no signature
    mov x1, x21
    mov x2, x22
    W byte_array
    mov x1, x23
    W i64
    mov x1, x24
    W i64
    BYTE #0                             ; seen: none
    BYTE #0                             ; no other content
    BYTE #0                             ; not filtered
    ADR x9, sr
    ldr w1, [x9, #SR_CHATTYPE]
    add w1, w1, #1
    W varint
    ADR x9, srv_n
    ldp x1, x2, [x9]
    W bytes
    BYTE #0                             ; no target
    ldr w0, [x20, #SG_CONN]
    bl send_to
6:  add x20, x20, #SG_SIZE
    subs w25, w25, #1
    b.ne 5b
    ADR x9, _gc_say_fn
    ldr x20, [x9]
    cbz x20, 9f
    add x9, x19, #SG_NAME
    stp x9, x22, [sp]
    str x21, [sp, #16]
    ADR x0, srv_text
    mov x1, #4096
    CSTR x2, "<%s> %.*s"
    bl _snprintf
    ADR x0, srv_text
    mov w1, #0xffffff
    blr x20
9:  LEAVE
; name_nbt(): x19's name into srv_n as recorded in a player's message, where the id is four numbers and no text
name_nbt:
    ENTER
    ADR x0, srv_name1
    add x1, x19, #SG_NAME
    add x2, x19, #SG_UB
    bl name
    ADR x0, srv_n
    bl _nw_reset
    ADR x0, srv_name1
    bl _strlen
    mov x2, x0
    ADR x1, srv_name1
    ADR x0, srv_n
    bl _nb_json_nbt
    ADR x20, srv_n
    ldp x21, x22, [x20]
    mov x0, x21
    mov x1, x22
    ADR x2, Luuidtag
    mov x3, #9
    bl _memmem
    cbz x0, 9f
    mov w9, #11                         ; TAG_Int_Array
    strb w9, [x0]
    add x23, x0, #7
    MOV32 w9, 0x04000000                ; four of them, big-endian
    str w9, [x23], #4
    ldp x9, x10, [x19, #SG_UB]
    stp x9, x10, [x23], #16
    add x1, x23, #18                    ; 2 + 36 were there
    add x9, x21, x22
    sub x2, x9, x1
    mov x0, x23
    bl _memmove
    ldr x9, [x20, #WB_LEN]
    sub x9, x9, #18
    str x9, [x20, #WB_LEN]
9:  LEAVE
.section __TEXT,__const
Luuidtag: .byte 8, 0, 4
    .ascii "uuid"
    .byte 0, 36
.text
; _srv_chat(cstr): a line the host has said, to the guests. hub.rs chat
FN _srv_chat
    ENTER
    mov x19, x0
    ADR x9, _srv_active
    ldr w9, [x9]
    cbz w9, 9f
    PKT C_DISGUISED_CHAT
    mov x0, x19
    bl _strlen
    mov x3, x0
    mov x2, x19
    bl literal
    ADR x20, sr
    ldr w1, [x20, #SR_CHATTYPE]
    add w1, w1, #1
    W varint
    add x2, x20, #SR_HNAME
    mov x3, #64
    bl literal
    BYTE #0
    mov w0, #-1
    bl send_all
9:  LEAVE
literal: ; (x2 text, x3 length) as NBT at the end of the packet
    PUSH
    ADR x0, srv_text
    mov x1, #4096
    bl jstr
    ADR x0, srv_text
    bl nbt
    POP

; ---------------------------------------------------------------- the two calls of a tick
; _srv_tick_begin(): who came, what they sent, who left. Before the world's tick
FN _srv_tick_begin
    ENTER
    ADR x9, _srv_active
    ldr w9, [x9]
    cbz w9, 9f
    bl _sn_running
    cbnz w0, 1f
    ADR x9, _sn_error
    ldr x9, [x9]
    ADR x10, _srv_error
    str x9, [x10]
    bl _srv_close
    LEAVE
1:  ADR x20, sr
    ldr w9, [x20, #SR_TICK]
    add w9, w9, #1
    str w9, [x20, #SR_TICK]
    mov w21, #0
2:  mov w0, w21
    bl _sn_state
    mov w22, w0
    cmp w22, #SNV_JOIN
    b.ne 3f
    mov w0, w21
    bl join
    b 5f
3:  bl of_conn                          ; -> x19 or 0
    cmp w22, #SNV_PLAY
    b.ne 4f
    cbz x19, 5f
    bl take
    b 5f
4:  cmp w22, #SNV_LEFT
    b.ne 5f
    cbz x19, 41f
    bl gone
41: mov w0, w21
    bl _sn_release
5:  add w21, w21, #1
    cmp w21, #NCONN
    b.lo 2b
    ADR x19, srv_guests                 ; lan_actions/tick.rs tick_guests_inner: before the world's tick
    mov w21, #MAXG
6:  ldp w9, w10, [x19]                  ; SG_ON
    cbz w9, 7f
    ldr w9, [x19, #SG_FLAGS]
    tst w9, #SF_OUT
    b.ne 7f
    bl dig_tick
7:  add x19, x19, #SG_SIZE
    subs w21, w21, #1
    b.ne 6b
9:  LEAVE
of_conn: ; w21 connection -> x19 its guest or 0
    ADR x19, srv_guests
    mov w9, #MAXG
1:  ldp w10, w11, [x19]
    cmp w11, w21
    ccmp w10, #0, #4, eq
    b.ne 2f
    add x19, x19, #SG_SIZE
    subs w9, w9, #1
    b.ne 1b
    mov x19, #0
2:  ret
; gone(x19): hub/tab_list.rs player_gone
gone:
    ENTER
    str wzr, [x19, #SG_ON]              ; for send_all
    PKT C_PLAYER_INFO_REMOVE
    BYTE #1
    add x1, x19, #SG_UB
    mov x2, #16
    W bytes
    mov w0, #-1
    bl send_all
    ADR x20, srv_guests
    mov w21, #MAXG
1:  ldr w9, [x20, #SG_ON]
    cbz w9, 2f
    mov x0, x20
    ldr w1, [x19, #SG_ID]
    bl _st_gone
2:  add x20, x20, #SG_SIZE
    subs w21, w21, #1
    b.ne 1b
    CSTR x0, "multiplayer.player.left"
    mov x1, x19
    mov w2, #-1
    bl line
    mov w9, #1
    str w9, [x19, #SG_ON]
    mov x0, x19
    bl free_guest
    bl sim_areas
    LEAVE

; _srv_tick_end(): what the tick has changed goes out. After the world's tick
FN _srv_tick_end
    PUSH
    bl _srv_live
    bl _srv_tell
    POP
; _srv_live(): the guests' own ticks. _srv_tell(): then all that is new, for everybody: changes nothing in the world
FN _srv_live
    ENTER
    ADR x9, _srv_active
    ldr w9, [x9]
    cbz w9, 9f
    ADR x19, srv_guests
    mov w21, #MAXG
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    bl live
    bl body_there
2:  add x19, x19, #SG_SIZE
    subs w21, w21, #1
    b.ne 1b
9:  LEAVE
FN _srv_tell
    ENTER
    ADR x9, _srv_active
    ldr w9, [x9]
    cbz w9, 9f
    ADR x20, sr
    bl sky
    bl modes
    bl host_pains
    ; each guest's own part of ServerGamePacketListenerImpl.tick
    ADR x19, srv_guests
    mov w21, #MAXG
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 5f
    ldr x22, [x19, #SG_PL]
    ldp d0, d1, [x22, #PL_POS]
    ldr d2, [x22, #PL_POS + 16]
    stp d0, d1, [x19, #SG_FIRST]
    str d2, [x19, #SG_FIRST + 16]
    ldp w9, w10, [x19, #SG_SINCE]
    add w9, w9, #1
    str w9, [x19, #SG_SINCE]
    str w10, [x19, #SG_KNOWN]
    bl is_dead                          ; the dead do not float
    ldr w9, [x19, #SG_FLAGS]
    cmp w0, #0
    mov w10, #SF_FLOATS
    csel w10, w10, wzr, eq
    tst w9, w10
    ldr w10, [x19, #SG_FLOAT]
    csinc w10, wzr, w10, eq
    str w10, [x19, #SG_FLOAT]
    cmp w10, #80                        ; getMaximumFlyingTicks with a player's gravity
    b.ls 2f
    tst w9, #SF_OUT
    b.ne 2f
    KICK "multiplayer.disconnect.flying"
2:  bl things_tick
    bl center
5:  add x19, x19, #SG_SIZE
    subs w21, w21, #1
    b.ne 1b
    bl sim_areas
    mov w0, #1
    bl loads
    ; blocks, then who moved
    bl _sc_flush
    bl acks
    bl looks                            ; -> w0 how many in srv_list
    mov w23, w0
    ADR x19, srv_guests
    mov w21, #MAXG
6:  ldr w9, [x19, #SG_ON]
    cbz w9, 7f
    ldr x0, [x19, #SG_CHUNKS]
    ldr w1, [x19, #SG_CONN]
    ldr w2, [x19, #SG_SINCE]
    bl _sc_tick
    mov x0, x19
    ADR x1, srv_list
    mov w2, w23
    ldr w3, [x20, #SR_TICK]
    bl _st_tick
    bl me
7:  add x19, x19, #SG_SIZE
    subs w21, w21, #1
    b.ne 6b
    ADR x0, srv_guests
    ldr x1, [x20, #HO_LVL]
    ldr w2, [x20, #SR_TICK]
    ldr w3, [x20, #SR_HID]
    bl _so_tick
    ADR x19, srv_guests
    mov w21, #MAXG
8:  str wzr, [x19, #SG_SWING]
    add x19, x19, #SG_SIZE
    subs w21, w21, #1
    b.ne 8b
    bl latencies
    bl _sn_flush
9:  LEAVE

; body_there(x19): somebody's command may have removed his body, or it is in a chunk that does not tick (body_tick has not
; moved it): then it comes to where he is, as soon as that is loaded
body_there:
    ENTER
    ldr w0, [x19, #SG_ID]
    bl _ent_by_id
    mov x22, x0
    ADR x20, sr
    ldr x21, [x19, #SG_PL]
    ldr x9, [x19, #SG_VT]
    ldr w9, [x9, #VT_DEATHTIME]
    cmp w9, #20
    b.hs 7f
    cbz x22, 1f
    ldp x9, x10, [x21, #PL_POS]
    ldr x11, [x21, #PL_POS + 16]
    ldp x12, x13, [x22, #EN_POS]
    ldr x14, [x22, #EN_POS + 16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    b.eq 9f
1:  mov x0, x21
    bl chunk_of
    lsl w1, w1, #4
    lsl w2, w2, #4
    ldr x0, [x20, #HO_LVL]
    bl _lvl_loaded
    cbz w0, 9f
    cbz x22, 2f
    mov x0, x22
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS + 16]
    bl _ent_set_pos
    LEAVE
2:  bl body_new
9:  LEAVE
7:  cbz x22, 9b                         ; LivingEntity.tickDeath: a second after his death he is gone, in smoke
    PKT C_ENTITY_EVENT
    ldr w1, [x19, #SG_ID]
    W i32
    BYTE #60
    ldr w0, [x19, #SG_ID]
    mov x1, x19
    bl around
    mov x0, x22
    bl _ent_remove
    LEAVE
; body_new(x19) -> x0 EN* where his PL is, or 0. SG_ID is set, or kept when there is one
body_new:
    ENTER
    ADR x20, sr
    ldr x21, [x19, #SG_PL]
    ldr x0, [x20, #HO_LVL]
    ldr w1, [x20, #SR_PTYPE]
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS + 16]
    bl _ent_spawn
    cbz x0, 9f
    mov x22, x0
    ldr w9, [x22, #EN_FLAGS]
    orr w9, w9, #EF2_REMOTE
    str w9, [x22, #EN_FLAGS]
    ldp x9, x10, [x19, #SG_UUID]
    stp x9, x10, [x22, #EN_UUID]
    ldr w1, [x19, #SG_ID]
    cbz w1, 1f
    bl _ent_set_id
1:  ldr w9, [x22, #EN_ID]
    str w9, [x19, #SG_ID]
    mov x0, x22
9:  LEAVE

; sky(): time and weather for everybody. hub.rs sync_world
sky:
    ENTER
    ADR x20, sr
    ldr x21, [x20, #HO_LVL]
    bl _gc_rate
    fmov s8, s0
    ldr x22, [x21, #LVL_DAYTIME]
    ldr x9, [x20, #SR_DAY]
    str x22, [x20, #SR_DAY]
    sub x9, x22, x9
    scvtf s1, x9
    fsub s1, s1, s8
    fabs s1, s1
    fmov s2, #1.0
    ldr s3, [x20, #SR_RATE]
    str s8, [x20, #SR_RATE]
    fcmp s1, s2                         ; the clock runs as told: less than a tick off
    fccmp s3, s8, #0, lt
    b.eq 1f
    bl clocks
    b 2f
1:  ldr w9, [x20, #SR_TICK]
    mov w10, #20
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    cbnz w9, 3f
    PKT C_SET_TIME
    ldr x1, [x21, #LVL_TIME]
    W i64
    BYTE #0
2:  mov w0, #-1
    bl send_all
3:  ; ServerLevel.advanceWeatherCycle
    ldp s8, s9, [x21, #LVL_RAIN]
    ldp s10, s11, [x20, #SR_RAIN]
    stp s8, s9, [x20, #SR_RAIN]
    LITS s12, Lrains
    fcmp s8, s12
    cset w22, gt
    fcmp s10, s12
    cset w23, gt
    fcmp s8, s10
    b.eq 4f
    mov w0, #GE_RAIN_LEVEL
    fmov s0, s8
    bl event_all
4:  fcmp s9, s11
    b.eq 5f
    mov w0, #GE_THUNDER_LEVEL
    fmov s0, s9
    bl event_all
5:  cmp w22, w23
    b.eq 9f
    mov w9, #GE_START_RAINING
    mov w10, #GE_STOP_RAINING
    cmp w22, #0
    csel w0, w9, w10, ne
    movi d0, #0
    bl event_all
    mov w0, #GE_RAIN_LEVEL
    fmov s0, s8
    bl event_all
    mov w0, #GE_THUNDER_LEVEL
    fmov s0, s9
    bl event_all
9:  LEAVE
.section __TEXT,__const
.p2align 2
Lrains: .float 0.2                      ; Level.isRaining
.text
event_all: ; (w0, s0)
    PUSH
    bl game_event
    mov w0, #-1
    bl send_all
    POP
; modes(): the host has another game mode
modes:
    ENTER
    ADR x20, sr
    ldr x9, [x20, #HO_PL]
    ldr w21, [x9, #PL_MODE]
    ldr w9, [x20, #SR_HMODE]
    cmp w9, w21
    b.eq 9f
    str w21, [x20, #SR_HMODE]
    PKT C_PLAYER_INFO_UPDATE
    BYTE #4                             ; UPDATE_GAME_MODE
    VAR #1
    add x1, x20, #HO_UUID
    mov x2, #16
    W bytes
    VAR w21
    mov w0, #-1
    bl send_all
9:  LEAVE
; latencies(): PlayerList.tick, every 601 ticks
latencies:
    ENTER
    ADR x20, sr
    ldr w9, [x20, #SR_TICK]
    mov w10, #601
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    cbnz w9, 9f
    bl how_many
    cbz w0, 9f
    mov w22, w0
    PKT C_PLAYER_INFO_UPDATE
    BYTE #16
    VAR w22
    ADR x19, srv_guests
    mov w21, #MAXG
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    add x1, x19, #SG_UB
    mov x2, #16
    W bytes
    ldr w0, [x19, #SG_CONN]
    bl _sn_conn
    ldr w1, [x0, #CN_LATENCY]
    W varint
2:  add x19, x19, #SG_SIZE
    subs w21, w21, #1
    b.ne 1b
    mov w0, #-1
    bl send_all
9:  LEAVE

; looks() -> w0: an ES for the host and each guest, in srv_list. LivingEntity's data in serveent.s
looks:
    ENTER
    ADR x20, sr
    ADR x21, srv_list
    mov w22, #0
    ldr x23, [x20, #HO_PL]
    ldr w9, [x20, #SR_HID]
    str w9, [x21, #ES_ID]
    ldp x9, x10, [x20, #SR_HUUID]
    stp x9, x10, [x21, #ES_UUID]
    mov w9, #-1
    str w9, [x21, #ES_CONN]
    str wzr, [x21, #ES_SWING]           ; the host's arm is step C
    mov w9, #1
    mov w10, #127                       ; as remote.s tells a server
    stp w9, w10, [x21, #ES_ARM]
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    str s0, [x21, #ES_HEALTH]
    ldr w9, [x9, #VT_DEATHTIME]
    str w9, [x21, #ES_DEATH]
    ldr w0, [x23, #PL_FLAGS]
    ubfx w11, w0, #0, #1                ; PF_GROUND
    str w11, [x21, #ES_GROUND]
    ADR x1, _sv_vit
    ubfx w11, w0, #3, #1                ; PF_SNEAK
    lsl w2, w11, #1
    ubfx w12, w0, #2, #1                ; PF_SPRINT
    orr w2, w2, w12, lsl #3
    bl shared
    str w0, [x21, #ES_SHARED]
    ADR x0, srv_gear
    str x0, [x21, #ES_GEAR]
    ADR x1, _sv_inv
    ldr w2, [x23, #PL_SLOT]
    bl wears
    str w0, [x21, #ES_NEWGEAR]
    bl look_of
    mov w22, #1
    ADR x19, srv_guests
    mov w24, #MAXG
1:  ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    add x21, x21, #ES_SIZE
    add w22, w22, #1
    ldr x23, [x19, #SG_PL]
    ldr w9, [x19, #SG_ID]
    str w9, [x21, #ES_ID]
    ldp x9, x10, [x19, #SG_UUID]
    stp x9, x10, [x21, #ES_UUID]
    ldr w9, [x19, #SG_CONN]
    str w9, [x21, #ES_CONN]
    ldr w9, [x19, #SG_SWING]
    str w9, [x21, #ES_SWING]
    add x9, x19, #SG_GEAR
    str x9, [x21, #ES_GEAR]
    ldr w9, [x19, #SG_NEWGEAR]
    str w9, [x21, #ES_NEWGEAR]
    ldr w9, [x19, #SG_ARM]
    ldr w10, [x19, #SG_SKIN]
    stp w9, w10, [x21, #ES_ARM]
    ldr x9, [x19, #SG_VT]
    ldr s0, [x9, #VT_HEALTH]
    str s0, [x21, #ES_HEALTH]
    ldr w10, [x9, #VT_DEATHTIME]
    str w10, [x21, #ES_DEATH]
    mov x1, x9
    ldr w0, [x23, #PL_FLAGS]
    ldr w10, [x19, #SG_FLAGS]
    ubfx w11, w10, #4, #1               ; SF_GROUND
    str w11, [x21, #ES_GROUND]
    ubfx w11, w10, #5, #1               ; SF_SNEAK
    lsl w11, w11, #1
    and w12, w10, #SF_SPRINT            ; the same bit
    orr w2, w11, w12
    bl shared
    str w0, [x21, #ES_SHARED]
    bl look_of
    ADR x9, Lstanding                   ; his own fall is not worked out here yet: as one who stands
    ldr d0, [x9]
    stp xzr, xzr, [x21, #ES_VEL]
    str d0, [x21, #ES_VEL + 8]
    str xzr, [x21, #ES_VEL + 16]
2:  add x19, x19, #SG_SIZE
    subs w24, w24, #1
    b.ne 1b
    mov w0, w22
    LEAVE
look_of: ; what both have in their PL (x23), into x21
    ldp d0, d1, [x23, #PL_POS]
    ldr d2, [x23, #PL_POS + 16]
    stp d0, d1, [x21, #ES_POS]
    str d2, [x21, #ES_POS + 16]
    ldp d0, d1, [x23, #PL_VEL]
    ldr d2, [x23, #PL_VEL + 16]
    stp d0, d1, [x21, #ES_VEL]
    str d2, [x21, #ES_VEL + 16]
    ldp s0, s1, [x23, #PL_YAW]
    stp s0, s1, [x21, #ES_YAW]
    str s0, [x21, #ES_HEAD]
    ldrb w9, [x23, #PL_POSE]
    str w9, [x21, #ES_POSE]
    str wzr, [x21, #ES_LIVING]
    ldr w9, [x23, #PL_MODE]
    str w9, [x21, #ES_MODE]
    ADR x9, sr
    ldr w9, [x9, #SR_PTYPE]
    str w9, [x21, #ES_TYPE]
    ret
; _srv_seat_bytes() -> x0 how large a seat is
FN _srv_seat_bytes
    ADR x9, srv_bytes
    ldr x0, [x9]
    cbnz x0, 3f
    ADR x10, srv_tabs
1:  ldr x11, [x10], #8
    cbz x11, 3f
2:  ldr x12, [x11], #8
    cbz x12, 1b
    ldr x13, [x11], #8
    add x13, x13, #15
    and x13, x13, #~15
    add x0, x0, x13
    str x0, [x9]
    b 2b
3:  ret

; _srv_seat_swap(void *seat): the player's variables and the seat change places. Twice is as before. Every part starts at
; a multiple of 16 in the seat. The pointers in it are the caller's business.
FN _srv_seat_swap
    ADR x10, srv_tabs
1:  ldr x11, [x10], #8
    cbz x11, 9f
2:  ldr x12, [x11], #8
    cbz x12, 1b
    ldr x13, [x11], #8
    add x14, x13, #15
    and x14, x14, #~15
    add x14, x0, x14                ; the next part
3:  subs x13, x13, #64
    b.lo 4f
    ldp q0, q1, [x12]
    ldp q2, q3, [x12, #32]
    ldp q4, q5, [x0]
    ldp q6, q7, [x0, #32]
    stp q0, q1, [x0], #32
    stp q2, q3, [x0], #32
    stp q4, q5, [x12], #32
    stp q6, q7, [x12], #32
    b 3b
4:  adds x13, x13, #64
    b.eq 6f
5:  ldrb w15, [x12]
    ldrb w16, [x0]
    strb w15, [x0], #1
    strb w16, [x12], #1
    subs x13, x13, #1
    b.ne 5b
6:  mov x0, x14
    b 2b
9:  ret
.endif
.endif
