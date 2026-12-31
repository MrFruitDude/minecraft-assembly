; What a guest of the open world is told of the others in it: that somebody is there, how he looks, where he goes. Used by
; serve.s, on the main thread. First the players (_st_*), then everything else (_so_*).
; Sources in reference/horizon/crates: horizon-client/src/lan/entity.rs (pairing, send_changes, try_encode),
; horizon-protocol/src/{ids.rs, entity_data.rs, packets/play.rs}. The entity data of a player: entity.rs player_meta.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set SERVE_DEFS_ONLY, 1
.include "../serve.s"

.set MAXTK, 16
; TK: one that this guest knows of
.set TK_ID, 0           ; i32
.set TK_ON, 4           ; u32
.set TK_STAMP, 8        ; u32 the last tick it was there
.set TK_AGE, 12         ; u32 ticks it is told
.set TK_BASE, 16        ; f64[3] the position he knows
.set TK_YAW, 40         ; i32 as sent, a 256th of a turn
.set TK_PITCH, 44
.set TK_HEAD, 48
.set TK_GROUND, 52
.set TK_DELAY, 56       ; u32 since the last whole position
.set TK_SHARED, 60      ; entity data as sent, in this order
.set TK_POSE, 64
.set TK_LIVING, 68
.set TK_HEALTH, 72      ; f32
.set TK_ARM, 76
.set TK_SKIN, 80
.set TK_CREATIVE, 84
.set TK_RODE, 88         ; u32 wasRiding
.set TK_SIZE, 96
; ids.rs play::clientbound
.set C_ADD_ENTITY, 1
.set C_ENTITY_POSITION_SYNC, 36
.set C_MOVE_ENTITY_POS, 55
.set C_MOVE_ENTITY_POS_ROT, 56
.set C_MOVE_ENTITY_ROT, 58
.set C_REMOVE_ENTITIES, 79
.set C_ROTATE_HEAD, 86
.set C_SET_ENTITY_DATA, 102
.set C_SET_EQUIPMENT, 105
.set C_SWING_ANIMATION, 124
.set C_UPDATE_ATTRIBUTES, 135
; entity_data.rs
.set D_BYTE, 0
.set D_FLOAT, 3
.set D_POSE, 20
.set D_ARM, 42
.set WB_SIZE, 32

.zerofill __DATA,__bss,st_w,WB_SIZE,3
.section __TEXT,__const
.p2align 3
Lnear:   .quad 0x3EE0000000000000       ; 7.6293945E-6, ServerEntity
Lattrs:  .double 0.10000000149011612, 4.5, 3.0
.text
.macro PUSH
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POP
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
.endm
.macro W f
    ADR x0, st_w
    bl _nw_\f
.endm
.macro VAR v
    mov w1, \v
    W varint
.endm
.macro BYTE v
    mov w1, \v
    W u8
.endm
.macro PKT id
    mov w0, #\id
    bl pkt
.endm
pkt:
    PUSH
    str w0, [sp, #-16]!
    ADR x0, st_w
    bl _nw_reset
    ldr w1, [sp], #16
    W varint
    POP
send: ; to x19, a guest
    ldr w0, [x19, #SG_CONN]
send_to:
    ADR x9, st_w
    ldp x1, x2, [x9]
    b _sn_send

; _st_new() -> ST*: TK[MAXTK], nobody known. _st_free(ST* or 0)
FN _st_new
    mov x0, #MAXTK
    mov x1, #TK_SIZE
    b _calloc
FN _st_free
    b _free

; _st_attributes(w0 connection, w1 entity id, w2 GM_*): how fast a player walks and how far he reaches
.macro ATTR key, off
    CSTR x0, "minecraft:attribute"
    CSTR x1, "minecraft:\key"
    bl _reg_find
    VAR w0
    ADR x9, Lattrs
    ldr d0, [x9, #\off]
    W f64
.endm
.macro EXTRA key, amount                ; in creative mode he reaches farther
    cmp w21, #GM_CREATIVE
    b.ne 1f
    BYTE #1
    CSTR x1, "minecraft:\key"
    W str
    fmov d0, #\amount
    W f64
1:  BYTE #0                             ; no modifiers, or "add_value"
.endm
FN _st_attributes
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    PKT C_UPDATE_ATTRIBUTES
    VAR w20
    VAR #3
    ATTR movement_speed, 0
    BYTE #0
    ATTR block_interaction_range, 8
    EXTRA creative_mode_block_range, 0.5
    ATTR entity_interaction_range, 16
    EXTRA creative_mode_entity_range, 2.0
    mov w0, w19
    bl send_to
    LEAVE

; angle(s0 degrees) -> w0 -128..127. entity.rs pack_degrees
angle:
    mov w9, #256
    scvtf s1, w9
    mov w9, #360
    scvtf s2, w9
    fmul s0, s0, s1
    fdiv s0, s0, s2
    fcvtms w0, s0
    sxtb w0, w0
    ret

; _st_knows(SG*, w1 entity id) -> w0 1: a player he has been told of
FN _st_knows
    ldr x9, [x0, #SG_SEES]
    mov w0, #0
    cbz x9, 9f
    mov w10, #MAXTK
1:  ldp w11, w12, [x9], #TK_SIZE
    cmp w11, w1
    ccmp w12, #0, #4, eq
    b.ne 2f
    subs w10, w10, #1
    b.ne 1b
9:  ret
2:  mov w0, #1
    ret

; _st_gone(SG*, w1 entity id): it is not there any more
FN _st_gone
    ENTER
    mov x19, x0
    mov w20, w1
    ldr x21, [x19, #SG_SEES]
    cbz x21, 9f
    mov w22, #MAXTK
1:  ldp w9, w10, [x21]
    cmp w9, w20
    ccmp w10, #0, #4, eq
    b.ne 2f
    add x21, x21, #TK_SIZE
    subs w22, w22, #1
    b.ne 1b
    LEAVE
2:  mov x0, x21
    bl forget
9:  LEAVE
forget: ; (TK*) of x19
    PUSH
    str x0, [sp, #-16]!
    PKT C_REMOVE_ENTITIES
    VAR #1
    ldr x9, [sp], #16
    str wzr, [x9, #TK_ON]
    ldr w1, [x9, #TK_ID]
    W varint
    bl send
    POP

; _st_tick(SG*, const ES *all, w2 how many, w3 tick): what this guest is told this tick
FN _st_tick
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
1:  cbz w21, 5f
    sub w21, w21, #1
    ldr w9, [x20, #ES_CONN]
    ldr w10, [x19, #SG_CONN]
    cmp w9, w10
    b.eq 4f                             ; himself
    ldr w9, [x20, #ES_DEATH]
    cmp w9, #20
    b.hs 4f                             ; dead for a second
    bl sees
    cbz w0, 4f
    ; its TK, or a free one
    ldr x23, [x19, #SG_SEES]
    mov w9, #MAXTK
    mov x24, #0
    ldr w12, [x20, #ES_ID]
2:  ldp w10, w11, [x23]
    cbnz w11, 21f
    cmp x24, #0
    csel x24, x23, x24, eq
    b 22f
21: cmp w10, w12
    b.eq 3f
22: add x23, x23, #TK_SIZE
    subs w9, w9, #1
    b.ne 2b
    cbz x24, 4f                         ; MAXTK is more than there can be
    mov x23, x24
    bl pair
3:  str w22, [x23, #TK_STAMP]
    bl changes
4:  add x20, x20, #ES_SIZE
    b 1b
5:  ; who was not there this time
    ldr x23, [x19, #SG_SEES]
    mov w21, #MAXTK
6:  ldr w9, [x23, #TK_ON]
    cbz w9, 7f
    ldr w9, [x23, #TK_STAMP]
    cmp w9, w22
    b.eq 7f
    mov x0, x23
    bl forget
7:  add x23, x23, #TK_SIZE
    subs w21, w21, #1
    b.ne 6b
    LEAVE

; sees() -> w0: guest x19 is to know of ES x20: within 32 chunks and his view, in a chunk he has. ChunkMap.TrackedEntity
sees:
    ENTER
    ldr x21, [x19, #SG_PL]
    ldr d0, [x20, #ES_POS]
    ldr d1, [x20, #ES_POS + 16]
    ldr d2, [x21, #PL_POS]
    ldr d3, [x21, #PL_POS + 16]
    fsub d2, d2, d0
    fsub d3, d3, d1
    fmul d2, d2, d2
    fmadd d2, d3, d3, d2
    ldr w9, [x19, #SG_VIEW]
    cmp w9, #2
    mov w10, #2
    csel w9, w9, w10, ge
    ADR x10, _srv_view
    ldr w10, [x10]
    cmp w9, w10
    csel w9, w9, w10, lo
    mov w10, #32
    cmp w9, w10
    csel w9, w9, w10, lo
    lsl w9, w9, #4
    mul w9, w9, w9
    ucvtf d3, w9
    mov w0, #0
    fcmp d2, d3
    b.hi 9f
    fcvtms w1, d0
    fcvtms w2, d1
    asr w1, w1, #4
    asr w2, w2, #4
    ldr x0, [x19, #SG_CHUNKS]
    bl _sc_has
9:  LEAVE

; pair(x19, x20 ES, x23 TK): he learns of it. entity.rs pairing
pair:
    ENTER
    mov x0, x23
    mov x1, #TK_SIZE
    bl _bzero
    ldr w9, [x20, #ES_ID]
    mov w10, #1
    stp w9, w10, [x23]
    ldp d0, d1, [x20, #ES_POS]
    ldr d2, [x20, #ES_POS + 16]
    stp d0, d1, [x23, #TK_BASE]
    str d2, [x23, #TK_BASE + 16]
    bl angles
    ldr w9, [x20, #ES_GROUND]
    str w9, [x23, #TK_GROUND]
    PKT C_ADD_ENTITY
    ldr w1, [x20, #ES_ID]
    W varint
    add x1, x20, #ES_UUID
    W uuid
    ldr w1, [x20, #ES_TYPE]
    W varint
.irp k, 0, 8, 16
    ldr d0, [x20, #ES_POS + \k]
    W f64
.endr
    add x1, x20, #ES_VEL
    W lpvec3
    ldr w1, [x23, #TK_PITCH]
    W u8
    ldr w1, [x23, #TK_YAW]
    W u8
    ldr w1, [x23, #TK_HEAD]
    W u8
    VAR #0                              ; nothing more of a player
    bl send
    ; what is not as in a new player
    mov w9, #1
    str w9, [x23, #TK_ARM]
    ldr s0, [x20, #ES_HEALTH]
    str s0, [x23, #TK_HEALTH]
    fmov s1, #20.0
    fcmp s0, s1
    b.eq 1f
    str wzr, [x23, #TK_HEALTH]
1:  mov w9, #-1                         ; hub.rs player_state: always there
    str w9, [x23, #TK_LIVING]
    bl data
    ldr w0, [x19, #SG_CONN]
    ldr w1, [x20, #ES_ID]
    ldr w2, [x20, #ES_MODE]
    cmp w2, #GM_CREATIVE
    cset w9, eq
    str w9, [x23, #TK_CREATIVE]
    bl _st_attributes
    mov w21, #0                         ; and all he wears
    mov w22, #0
    ldr x24, [x20, #ES_GEAR]
1:  mov x0, x24
    bl _item_empty
    eor w0, w0, #1
    lsl w0, w0, w22
    orr w21, w21, w0
    add x24, x24, #SK_SIZE
    add w22, w22, #1
    cmp w22, #6
    b.lo 1b
    mov w0, w21
    bl equipment
    bl host_seat
    LEAVE
; equipment(x19, x20 ES, w0 a bit for each slot to tell of): ClientboundSetEquipment: v id; u8 slot | 128 while more follow, stack
equipment:
    cbz w0, 9f
    PUSH
    bl gear_packet
    bl send
    POP
9:  ret
gear_packet: ; the same, only into st_w
    ENTER
    mov w21, w0
    PKT C_SET_EQUIPMENT
    ldr w1, [x20, #ES_ID]
    W varint
1:  rbit w22, w21
    clz w22, w22
    sub w9, w21, #1
    and w21, w21, w9
    cmp w21, #0
    mov w9, #128
    csel w9, w9, wzr, ne
    orr w1, w22, w9
    W u8
    ldr x1, [x20, #ES_GEAR]
    ubfiz x16, x22, #5, #32
    add x1, x1, x16
    ADR x0, st_w
    bl _srv_slot
    cbnz w21, 1b
    LEAVE
angles: ; x20's into x23. -> w0, w1 how he was turned before
    PUSH
    ldr s0, [x20, #ES_YAW]
    bl angle
    str w0, [x23, #TK_YAW]
    ldr s0, [x20, #ES_PITCH]
    bl angle
    str w0, [x23, #TK_PITCH]
    ldr s0, [x20, #ES_HEAD]
    bl angle
    str w0, [x23, #TK_HEAD]
    POP

; data(x19, x20, x23): the entity data that is not as he knows it, if any
data:
    ENTER
    mov w21, #0                         ; entries
.macro ITEM index, type, es, tk
    ldr w9, [x20, #\es]
    ldr w10, [x23, #\tk]
    cmp w9, w10
    b.eq 2f
    str w9, [x23, #\tk]
    bl begin
    BYTE #\index
    VAR #\type
    ldr w1, [x20, #\es]
.endm
    ITEM 0, D_BYTE, ES_SHARED, TK_SHARED
    W u8
2:  ITEM 6, D_POSE, ES_POSE, TK_POSE
    W varint
2:  ITEM 8, D_BYTE, ES_LIVING, TK_LIVING
    W u8
2:  ITEM 9, D_FLOAT, ES_HEALTH, TK_HEALTH
    W i32
2:  ITEM 15, D_ARM, ES_ARM, TK_ARM
    W varint
2:  ITEM 16, D_BYTE, ES_SKIN, TK_SKIN
    W u8
2:  cbz w21, 9f
    BYTE #0xff
    bl send
9:  LEAVE
begin: ; the packet, with the first entry
    cbnz w21, 1f
    mov w21, #1
    PUSH
    PKT C_SET_ENTITY_DATA
    ldr w1, [x20, #ES_ID]
    W varint
    POP
1:  ret

; same_data(x20, x23) -> eq
same_data:
    ldr w9, [x20, #ES_SHARED]
    ldr w10, [x23, #TK_SHARED]
    cmp w9, w10
.macro ALSO es, tk
    ldr w9, [x20, #\es]
    ldr w10, [x23, #\tk]
    ccmp w9, w10, #0, eq
.endm
    ALSO ES_POSE, TK_POSE
    ALSO ES_LIVING, TK_LIVING
    ALSO ES_HEALTH, TK_HEALTH
    ALSO ES_ARM, TK_ARM
    ALSO ES_SKIN, TK_SKIN
    ret

; changes(x19, x20, x23): entity.rs send_changes for one that has no steps, rides nothing and is told every second tick
changes:
    ENTER 32
    ldr w9, [x23, #TK_AGE]
    cbz w9, 1f                          ; paired just now
    ldr w0, [x20, #ES_NEWGEAR]
    bl equipment
1:
    bl same_data
    b.ne 1f
    ldr w9, [x23, #TK_AGE]
    tbnz w9, #0, 8f
1:  ldr s0, [x20, #ES_YAW]
    bl angle
    mov w24, w0
    ldr s0, [x20, #ES_PITCH]
    bl angle
    mov w25, w0
    ldp w9, w10, [x23, #TK_YAW]
    cmp w9, w24
    ccmp w10, w25, #0, eq
    cset w26, ne                        ; turned
    bl host_rides
    cbz w0, 11f
    mov w9, #1                          ; the vehicle has the place
    str w9, [x23, #TK_RODE]
    bl keep_place
    b 4f
11: ldr w9, [x23, #TK_RODE]
    str wzr, [x23, #TK_RODE]
    cbnz w9, 5f
    ldr w9, [x23, #TK_DELAY]
    add w9, w9, #1
    str w9, [x23, #TK_DELAY]
    cmp w9, #400
    b.hi 5f
    ldr w10, [x20, #ES_GROUND]
    ldr w11, [x23, #TK_GROUND]
    cmp w10, w11
    b.ne 5f
    ; how far, and in 4096ths
    movi d3, #0
    mov w27, #0                         ; does not fit
    mov x28, sp
    fmov d6, #0.5
    mov x9, #0x40b0000000000000         ; 4096.0
    fmov d7, x9
.irp k, 0, 8, 16
    ldr d0, [x20, #ES_POS + \k]
    ldr d1, [x23, #TK_BASE + \k]
    fsub d2, d0, d1
    fmadd d3, d2, d2, d3
    fmadd d0, d0, d7, d6                ; Math.round
    fmadd d1, d1, d7, d6
    fcvtms x9, d0
    fcvtms x10, d1
    sub x9, x9, x10
    cmp x9, w9, sxth
    csinc w27, w27, wzr, eq
    str w9, [x28], #4
.endr
    ADR x9, Lnear
    ldr d4, [x9]
    fcmp d3, d4
    cset w9, ge
    ldr w10, [x23, #TK_AGE]             ; and once in 60 ticks in any case
    mov w11, #60
    udiv w12, w10, w11
    msub w10, w12, w11, w10
    cmp w10, #0
    csinc w9, w9, wzr, ne
    cbz w9, 4f
    cbnz w27, 5f
    cbz w26, 2f
    PKT C_MOVE_ENTITY_POS_ROT
    b 3f
2:  PKT C_MOVE_ENTITY_POS
3:  ldr w1, [x20, #ES_ID]
    W varint
    ldr w1, [x20, #ES_GROUND]           ; and no steps
    W varint
.irp k, 0, 4, 8
    ldr w1, [sp, #\k]
    W u16
.endr
    bl keep_place
    cbz w26, 6f
    b 41f
4:  cbz w26, 7f
    PKT C_MOVE_ENTITY_ROT
    ldr w1, [x20, #ES_ID]
    W varint
    ldr w1, [x20, #ES_GROUND]
    W bool
41: stp w24, w25, [x23, #TK_YAW]
    mov w1, w24
    W u8
    mov w1, w25
    W u8
    b 6f
5:  ; all of it
    ldr w9, [x20, #ES_GROUND]
    stp w9, wzr, [x23, #TK_GROUND]      ; and TK_DELAY
    stp w24, w25, [x23, #TK_YAW]
    bl keep_place
    PKT C_ENTITY_POSITION_SYNC
    ldr w1, [x20, #ES_ID]
    W varint
    VAR #0                              ; PositionPath: a line
.irp k, 0, 8, 16
    ldr d0, [x20, #ES_POS + \k]
    W f64
.endr
.irp k, ES_YAW, ES_PITCH, ES_HEAD
    ldr s0, [x20, #\k]
    W f32
.endr
    ldr w1, [x20, #ES_GROUND]
    W bool
6:  bl send
7:  bl data
    ldr s0, [x20, #ES_HEAD]
    bl angle
    ldr w9, [x23, #TK_HEAD]
    cmp w0, w9
    b.eq 8f
    str w0, [x23, #TK_HEAD]
    PKT C_ROTATE_HEAD
    ldr w1, [x20, #ES_ID]
    W varint
    ldr w1, [x23, #TK_HEAD]
    W u8
    bl send
8:  ldr w9, [x23, #TK_AGE]
    add w9, w9, #1
    str w9, [x23, #TK_AGE]
    ldr w2, [x20, #ES_MODE]
    cmp w2, #GM_CREATIVE
    cset w9, eq
    ldr w10, [x23, #TK_CREATIVE]
    cmp w9, w10
    b.eq 81f
    str w9, [x23, #TK_CREATIVE]
    ldr w0, [x19, #SG_CONN]
    ldr w1, [x20, #ES_ID]
    bl _st_attributes
81: ldr w9, [x20, #ES_SWING]
    cbz w9, 9f
    PKT C_SWING_ANIMATION
    ldr w1, [x20, #ES_ID]
    W varint
    VAR #0                              ; the main hand
    VAR #1                              ; a whack
    VAR #6                              ; ticks. With what is in the hand: step C
    bl send
9:  LEAVE
keep_place:
    ldp d0, d1, [x20, #ES_POS]
    ldr d2, [x20, #ES_POS + 16]
    stp d0, d1, [x23, #TK_BASE]
    str d2, [x23, #TK_BASE + 16]
    ret

; ---------------------------------------------------------------- everything that is no player
; Items, orbs, mobs. entity.rs Entities.track: one record for each that somebody knows, with what was last sent; its changes
; are written once and go to all who know it. Whoever comes later is told the last sent place, so the steps after it fit.
; What the record does not have is not sent anew: an entity nobody sees has none.
; This only reads the entities. By id, never by address: the pool uses its places again.
.set MAXV, 8                        ; MAXG
.set SEBUCKET, 1024
; SE
.set SE_NEXT, 0
.set SE_ID, 8
.set SE_STAMP, 12                   ; u32 the last tick somebody saw it
.set SE_MASK, 16                    ; u32 a bit for each guest who knows it
.set SE_TICK, 20                    ; u32 ServerEntity.tickCount
.set SE_DELAY, 24                   ; u32 teleportDelay
.set SE_GROUND, 28
.set SE_BASE, 32                    ; f64[3] as sent
.set SE_VEL, 56                     ; f64[3] as sent
.set SE_YAW, 80                     ; i32 as sent
.set SE_PITCH, 84
.set SE_HEAD, 88
.set SE_HURT, 92                    ; i32 EN_HURTTIME of the last tick
.set SE_GEAR, 96                    ; u64[6] what the stacks were, 0 = empty
.set SE_META, 144                   ; u64[32] what each entry of the data was
.set SE_RIDERS, SE_META + 32*8      ; u64 who sits on it, in one number, 0 = nobody
.set SE_LINK, SE_RIDERS + 8         ; i32 who holds its lead, 0 = nobody
.set SE_RODE, SE_RIDERS + 12        ; u32 wasRiding
.set SE_SWING, SE_RIDERS + 16       ; i32 EN_SWING of the last tick
.set SE_DEAD, SE_RIDERS + 20        ; u32 1 = its death was told
.set SE_DEATH, SE_RIDERS + 24       ; i32 EN_DEATHTIME of the last tick
.set SE_HIT, SE_RIDERS + 28         ; i32 armor stand: SD_HIT of the last tick
.set SE_SIZE, SE_RIDERS + 32
; SPECIES, a kind of entity: its entries (ro_*), its pose (p_*) or 0, how it keeps the left hand (LH_*), which entry its youth
; is or 0, what keeps its age (AL_*), what is told of its place (p_*) or 0, its names
.set PLAYER_ID, 0x7fffffff
.set PJ_FLAGS, EN_EXTRA
.set PJ_ACCEL, EN_EXTRA+24
.set PJ_PIERCE, EN_EXTRA+32
.set PJ_PUNCH, EN_EXTRA+36
.set SI_ROWS, 0
.set SI_POSE, 8
.set SI_HAND, 16
.set SI_BABY, 20
.set SI_LOCKED, 24
.set SI_PLACE, 32                       ; p_*: what is told of its place
.set SI_NAMES, 40
.set LH_PASSIVE, 1
.set LH_HOSTILE, 2
.set LH_OWN, 3
.set LH_STAND, 4                        ; no mob
; so_at: the entity at hand as ServerEntity sees it. What hangs on a wall is told by its block
.set AT_POS, 0                      ; f64[3]
.set AT_YAW, 24                     ; f32
.set AT_PITCH, 28
.set AT_HEAD, 32
.set AT_DATA, 36                    ; i32 getAddEntityPacket's number
.set AT_EXACT, 40                   ; u32 1 = always the whole place
.set AT_ON, 44                      ; i32 what it rides, 0 = nothing
.set AT_LINK, 48                    ; i32 who holds its lead
.set AT_QUIET, 52                   ; u32 1 = it dies in its own way
.set AT_SIZE, 56
.set MAXON, 16                      ; riders told of one vehicle
.set MAXTAKEN, 64
; VW: a guest who looks
.set VW_SC, 0                       ; SC*, 0 = nobody
.set VW_X, 8
.set VW_Z, 16
.set VW_FAR, 24                     ; f64 blocks
.set VW_CONN, 32
.set VW_SIZE, 40
; ME: an entry of the data as it is now
.set ME_INDEX, 0                    ; u32
.set ME_USUAL, 4                    ; u32 1 = what a client starts with
.set ME_OFF, 8                      ; u32, u32: where in so_b, how long
.set ME_LEN, 12
.set ME_HASH, 16                    ; u64
.set ME_SIZE, 24
.set MAXME, 32
; so_tf, by entity type
.set TF_NOT, 1                      ; a player: he is an ES
.set TF_NODELTA, 2                  ; tracking.rs: no motion
.set TF_ARROW, 4
.set TF_LIVING, 8
.set TF_BOAT, 16                    ; its height is told on the grid of the steps
.set TF_ITEM, 32
.set TF_ORB, 64
.set TF_POWER, 128                  ; AbstractHurtingProjectile: its motion goes with its power
.set C_BUNDLE_DELIMITER, 0
.set C_DAMAGE_EVENT, 26
.set C_ENTITY_EVENT, 35
.set C_SET_ENTITY_LINK, 103
.set C_SET_PASSENGERS, 110
.set C_TAKE_ITEM_ENTITY, 128
.set C_PROJECTILE_POWER, 139
.set C_SET_ENTITY_MOTION, 104
; entity.s
.set E_PF, 696
.set E_LASTDMG, 716
.set E_FROZEN, 976
.set E_AIRMAX, 980
; entity_data.rs
.set D_INT, 1
.set D_OPTTEXT, 6
.set D_STACK, 7
.set D_BOOL, 8

.zerofill __DATA,__bss,so_table,SEBUCKET*8,3
.zerofill __DATA,__bss,so_view,MAXV*VW_SIZE,3
.zerofill __DATA,__bss,so_me,MAXME*ME_SIZE,3
.zerofill __DATA,__bss,so_n,4,2
.zerofill __DATA,__bss,so_now,4,2           ; the tick
.zerofill __DATA,__bss,so_b,WB_SIZE,3       ; the entries of so_me
.zerofill __DATA,__bss,so_types,8,3         ; the pack's ET[]
.zerofill __DATA,__bss,so_tf,256,0
.zerofill __DATA,__bss,so_at,AT_SIZE,3
.zerofill __DATA,__bss,so_host,4,2          ; i32 the host's number for the others
.zerofill __DATA,__bss,so_ab,MAXON*4+8,3    ; i32 who sits on it, by the numbers the others know
.zerofill __DATA,__bss,so_taken,MAXTAKEN*12,3   ; i32 item, i32 by whom, i32 how many: picked up since the last tick
.zerofill __DATA,__bss,so_ntaken,4,2
.zerofill __DATA,__bss,so_took,8,3          ; what _itement_taken was before
.section __TEXT,__const
; names for so_tf: a flag, then its types, 0 at the end; another 0 ends it all
so_names:
.macro TYPES flag, names:vararg
    .byte \flag
.irp n, \names
    .asciz "minecraft:\n"
.endr
    .byte 0
.endm
    TYPES TF_NOT, player, marker
    TYPES TF_NODELTA, bat, cushion, end_crystal, evoker_fangs, glow_item_frame, item_frame, leash_knot, llama_spit, painting, wither
    TYPES TF_ARROW, arrow, spectral_arrow, trident
    TYPES TF_ITEM, item
    TYPES TF_ORB, experience_orb
    TYPES TF_POWER, fireball, small_fireball, dragon_fireball, wither_skull, wind_charge, breeze_wind_charge
    .byte 0
.p2align 3
Lgrid:   .quad 0x3f30000000000000   ; 1/4096
Lmoved:  .quad 0x3e7ad7f29abcaf48   ; 1.0E-7
.text
.p2align 2
; so_init(): the types. Once
so_init:
    ENTER 80
    ADR x19, so_types
    ldr x9, [x19]
    cbnz x9, 91f
    mov w0, #SEC_ENTTYPES
    mov x1, sp
    bl _pack_sec
    str x0, [x19]
    mov x20, x0
    ; the living ones, and the boats
    ldr w21, [sp]
    lsr w21, w21, #6
    mov w22, #0
1:  cmp w22, w21
    b.hs 3f
    cmp w22, #256
    b.hs 3f
    add x23, x20, x22, lsl #6           ; ET_SIZE
    mov w24, #0
    ldr s0, [x23, #ET_HEALTH]
    fcmp s0, #0.0
    mov w9, #TF_LIVING
    csel w24, w9, w24, gt
    ldr w0, [x23, #ET_NAME]
    bl _pack_str
    mov x25, x0
    bl _strlen
    add x25, x25, x0
    cmp x0, #5
    b.lo 2f
    ldur w9, [x25, #-4]
    MOV32 w10, 0x74616f62               ; "boat"
    cmp w9, w10
    MOV32 w10, 0x74666172               ; "raft"
    ccmp w9, w10, #4, ne
    b.ne 2f
    orr w24, w24, #TF_BOAT
2:  ADR x9, so_tf
    strb w24, [x9, w22, uxtw]
    add w22, w22, #1
    b 1b
3:  ADR x19, so_names
4:  ldrb w20, [x19], #1
    cbz w20, 9f
5:  ldrb w9, [x19]
    cbz w9, 6f
    mov x0, x19
    bl _ent_find
    mov w21, w0
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    cmp w21, #256
    b.hs 5b
    ADR x9, so_tf
    ldrb w10, [x9, w21, uxtw]
    orr w10, w10, w20
    strb w10, [x9, w21, uxtw]
    b 5b
6:  add x19, x19, #1
    b 4b
9:  bl so_kinds
91: LEAVE

; _so_tick(SG *guests, LVL*, w2 tick, w3 the host's number): what they are told this tick of all that is no player
FN _so_tick
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x9, so_now
    str w2, [x9]
    ADR x9, so_host
    str w3, [x9]
    bl so_init
    ADR x21, so_view
    mov w22, #MAXV
    mov w23, #0
1:  str xzr, [x21, #VW_SC]
    ldr w9, [x19, #SG_ON]
    cbz w9, 2f
    ldr x9, [x19, #SG_CHUNKS]
    str x9, [x21, #VW_SC]
    ldr x9, [x19, #SG_PL]
    ldr d0, [x9, #PL_POS]
    ldr d1, [x9, #PL_POS + 16]
    stp d0, d1, [x21, #VW_X]
    bl far
    lsl w0, w0, #4
    ucvtf d0, w0
    str d0, [x21, #VW_FAR]
    ldr w9, [x19, #SG_CONN]
    str w9, [x21, #VW_CONN]
    mov w23, #1
2:  add x19, x19, #SG_SIZE
    add x21, x21, #VW_SIZE
    subs w22, w22, #1
    b.ne 1b
    bl takes
    cbz w23, 3f
    mov x0, x20
    ADR x1, one
    mov x2, #0
    bl _ent_each
3:  ; what is gone, or seen by nobody any more
    ADR x19, so_table
    mov w20, #SEBUCKET
    ADR x9, so_now
    ldr w21, [x9]
4:  mov x22, x19
5:  ldr x23, [x22]
    cbz x23, 7f
    ldr w9, [x23, #SE_STAMP]
    ldr w0, [x23, #SE_MASK]
    cmp w9, w21
    ccmp w0, #0, #4, eq
    b.eq 6f
    mov x22, x23                        ; SE_NEXT is 0
    b 5b
6:  ldr w9, [x23, #SE_DEATH]            ; LivingEntity.tickDeath: a puff, and it is gone
    cmp w9, #19
    b.lt 61f
    cbz w0, 61f
    mov w24, w0
    ldr w1, [x23, #SE_ID]
    mov w2, #60
    bl event
    mov w0, w24
61: ldr w1, [x23, #SE_ID]
    bl unpair
    ldr x9, [x23]
    str x9, [x22]
    mov x0, x23
    bl _free
    b 5b
7:  add x19, x19, #8
    subs w20, w20, #1
    b.ne 4b
    LEAVE
; far(x19 SG*) -> w0 how many chunks he is shown. Leaf
far:
    ldr w9, [x19, #SG_VIEW]
    cmp w9, #2
    mov w10, #2
    csel w9, w9, w10, ge
    ADR x10, _srv_view
    ldr w10, [x10]
    cmp w9, w10
    csel w0, w9, w10, lo
    ret

; _so_left(w0 number of a guest): he has none of them any more
FN _so_left
    mov w10, #1
    lsl w10, w10, w0
    ADR x11, so_table
    mov w12, #SEBUCKET
1:  ldr x13, [x11], #8
2:  cbz x13, 3f
    ldr w9, [x13, #SE_MASK]
    bic w9, w9, w10
    str w9, [x13, #SE_MASK]
    ldr x13, [x13]
    b 2b
3:  subs w12, w12, #1
    b.ne 1b
    ret
; _so_free(): the world closes
FN _so_free
    ENTER
    ADR x19, so_table
    mov w20, #SEBUCKET
1:  ldr x21, [x19]
    str xzr, [x19], #8
2:  cbz x21, 3f
    mov x0, x21
    ldr x21, [x21]
    bl _free
    b 2b
3:  subs w20, w20, #1
    b.ne 1b
    ADR x0, so_b
    bl _nw_free
    LEAVE

; to(w0 a bit for each guest): st_w goes to them
to:
    ENTER
    mov w19, w0
    ADR x20, so_view
1:  cbz w19, 9f
    tbz w19, #0, 2f
    ldr w0, [x20, #VW_CONN]
    bl send_to
2:  lsr w19, w19, #1
    add x20, x20, #VW_SIZE
    b 1b
9:  LEAVE
; unpair(w0 whom, w1 entity id)
unpair:
    cbz w0, 1f
    ENTER
    mov w19, w0
    mov w20, w1
    PKT C_REMOVE_ENTITIES
    VAR #1
    VAR w20
    mov w0, w19
    bl to
    LEAVE
1:  ret

; event(w0 whom, w1 entity id, w2 number): entity_event
event:
    cbz w0, 1f
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    PKT C_ENTITY_EVENT
    mov w1, w20
    W i32
    BYTE w21
    mov w0, w19
    bl to
    LEAVE
1:  ret
; found(w0 entity id) -> x0 SE* or 0. Leaf
found:
    and w10, w0, #(SEBUCKET - 1)
    ADR x9, so_table
    ldr x9, [x9, w10, uxtw #3]
1:  cbz x9, 2f
    ldr w10, [x9, #SE_ID]
    cmp w10, w0
    b.eq 2f
    ldr x9, [x9]
    b 1b
2:  mov x0, x9
    ret
; theirs(w2 id as our modules note it) -> w2 as the others know it: the host's own is PLAYER_ID, or -1. Leaf, x9
theirs:
    MOV32 w9, PLAYER_ID
    cmp w2, w9
    ccmn w2, #1, #4, ne
    b.ne 1f
    ADR x9, so_host
    ldr w2, [x9]
1:  ret

; _so_hook(w0 1 in, 0 out): hears of what is picked up. _so_taken: fn of _itement_taken
FN _so_hook
    ADR x9, _itement_taken
    ADR x10, so_took
    cbz w0, 1f
    ldr x11, [x9]
    ADR x12, _so_taken
    cmp x11, x12
    b.eq 2f
    str x11, [x10]
    str x12, [x9]
    ret
1:  ldr x11, [x9]                       ; only what is ours goes out
    ADR x12, _so_taken
    cmp x11, x12
    b.ne 2f
    ldr x11, [x10]
    str x11, [x9]
    ADR x9, so_ntaken
    str wzr, [x9]
2:  ret
FN _so_taken
    ADR x9, so_ntaken
    ldr w10, [x9]
    cmp w10, #MAXTAKEN
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x11, so_taken
    mov w12, #12
    umaddl x11, w10, w12, x11
    ldr w12, [x0, #EN_ID]
    ADR x13, _srv_who
    ldr w13, [x13]
    stp w12, w13, [x11]
    str w2, [x11, #8]
1:  ADR x9, so_took
    ldr x9, [x9]
    cbz x9, 2f
    br x9
2:  ret
; takes(): LivingEntity.take: it flies to whoever took it
takes:
    ENTER
    ADR x19, so_taken
    ADR x9, so_ntaken
    ldr w20, [x9]
    str wzr, [x9]
1:  cbz w20, 9f
    sub w20, w20, #1
    ldr w0, [x19]
    bl found
    cbz x0, 2f
    ldr w21, [x0, #SE_MASK]
    cbz w21, 2f
    PKT C_TAKE_ITEM_ENTITY
    ldr w1, [x19]
    W varint
    ldr w1, [x19, #4]
    ADR x9, so_host
    ldr w9, [x9]
    cmp w1, #0
    csel w1, w9, w1, eq
    W varint
    ldr w1, [x19, #8]
    W varint
    mov w0, w21
    bl to
2:  add x19, x19, #12
    b 1b
9:  LEAVE

; lead.s has the real one; without it nothing is on a lead
.globl _lead_on
.weak_definition _lead_on
.p2align 2
_lead_on:
    mov w0, #0
    mov w1, #0
    ret
; placed(x19, w24): so_at, but for what it rides and its lead. tied(x19): those two
placed:
    PUSH
    ADR x16, so_at
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    stp d0, d1, [x16, #AT_POS]
    str d2, [x16, #AT_POS + 16]
    ldr s0, [x19, #EN_YAW]
    ldr s1, [x19, #EN_PITCH]
    stp s0, s1, [x16, #AT_YAW]
    ldr s0, [x19, #EN_HEADYAW]          ; Entity.getYHeadRot is 0 for what is not alive
    tbnz w24, #3, 1f                    ; TF_LIVING
    movi d0, #0
1:  str s0, [x16, #AT_HEAD]
    str wzr, [x16, #AT_DATA]
    str xzr, [x16, #AT_EXACT]           ; and AT_ON
    str xzr, [x16, #AT_LINK]            ; and AT_QUIET
    ldr w9, [x19, #EN_TYPE]
    ADR x10, so_spec
    ldr x9, [x10, x9, lsl #3]
    cbz x9, 2f
    ldr x9, [x9, #SI_PLACE]
    cbz x9, 2f
    blr x9
2:  POP
tied:
    PUSH
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    ADR x9, so_at
    str w0, [x9, #AT_ON]
    mov x0, x19
    bl _lead_on
    cbz w0, 1f
    mov w2, w1
    cmp w0, #1                          ; LDK_PLAYER
    b.ne 2f
    mov w2, #-1
2:  bl theirs
    ADR x9, so_at
    str w2, [x9, #AT_LINK]
1:  POP
; what the types have of their own there: x16 so_at, x19. Leaves, x9-x15 and d0-d3
p_owner:                                ; Projectile.getAddEntityPacket
    ldr w2, [x19, #EN_OWNER]
    MOV32 w9, PLAYER_ID
    cmp w2, w9
    b.ne 1f
    ADR x9, so_host
    ldr w2, [x9]
1:  cmp w2, #0
    csel w2, w2, wzr, gt
    str w2, [x16, #AT_DATA]
    ret
p_state:                                ; FallingBlockEntity
    ldr w9, [x19, #EN_DATA0]            ; FE_STATE
    str w9, [x16, #AT_DATA]
    ret
p_exact:                                ; PrimedTnt on the ground
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #1, #1                 ; EF2_GROUND
    str w9, [x16, #AT_EXACT]
    ret
p_face:                                 ; HangingEntity: HG_POS, HG_FACE
    add x12, x19, #EN_DATA0
    ldp w9, w10, [x12]
    ldp w11, w12, [x12, #8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    stp d0, d1, [x16, #AT_POS]
    str d2, [x16, #AT_POS + 16]
    str w12, [x16, #AT_DATA]
    movi d0, #0
    movi d1, #0
    mov w9, #90
    scvtf s2, w9
    cmp w12, #0
    fcsel s1, s2, s1, eq                ; down
    cmp w12, #1
    fneg s3, s2
    fcsel s1, s3, s1, eq                ; up
    cmp w12, #4
    fcsel s0, s2, s0, eq                ; west
    fadd s3, s2, s2
    cmp w12, #2
    fcsel s0, s3, s0, eq                ; north
    fadd s3, s3, s2
    cmp w12, #5
    fcsel s0, s3, s0, eq                ; east
    stp s0, s1, [x16, #AT_YAW]
    ret
p_knot:                                 ; LeashFenceKnotEntity: the fence's block
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    stp d0, d1, [x16, #AT_POS]
    str d2, [x16, #AT_POS + 16]
    ret
p_flat:                                 ; no head of its own: ArmorStand, EnderDragon
    ldr w9, [x16, #AT_YAW]
    str w9, [x16, #AT_HEAD]
    ret
p_dragon:
    mov w9, #1
    str w9, [x16, #AT_QUIET]
    b p_flat

; aboard(x0 EN*) -> w0 how many sit on it, x1 the same in one number, 0 = nobody. so_ab has them. A player sits in front
aboard:
    ENTER MAXON*8
    mov x19, x0
    mov w20, #0
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    cbz w0, 9f
    ADR x21, so_ab
    cbz w1, 1f
    ADR x9, so_host
    ldr w9, [x9]
    str w9, [x21]
    mov w20, #1
1:  mov x0, x19
    mov x1, sp
    mov w2, #MAXON
    bl _veh_riders
    mov x22, sp
2:  cbz w0, 3f
    sub w0, w0, #1
    ldr x9, [x22], #8
    ldr w9, [x9, #EN_ID]
    str w9, [x21, w20, uxtw #2]
    add w20, w20, #1
    b 2b
3:  MOV64 x1, 0xcbf29ce484222325
    MOV64 x10, 0x100000001b3
    mov w11, w20
4:  cbz w11, 9f
    ldr w9, [x21], #4
    eor x1, x1, x9
    mul x1, x1, x10
    sub w11, w11, #1
    b 4b
9:  mov w0, w20
    cmp w0, #0
    csel x1, x1, xzr, ne
    LEAVE
; seats(w0 whom, w1 vehicle, w2 how many of so_ab): set_passengers. Only seats_packet: into st_w
seats:
    cbz w0, 1f
    ENTER
    mov w19, w0
    mov w0, w1
    mov w1, w2
    bl seats_packet
    mov w0, w19
    bl to
    LEAVE
1:  ret
seats_packet:
    ENTER
    mov w19, w0
    mov w20, w1
    PKT C_SET_PASSENGERS
    VAR w19
    VAR w20
    ADR x19, so_ab
1:  cbz w20, 9f
    ldr w1, [x19], #4
    W varint
    sub w20, w20, #1
    b 1b
9:  LEAVE
; of_vehicle(w0 whom, w1 vehicle): those of them who know the vehicle hear who sits on it
of_vehicle:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w0, w1
    bl found
    cbz x0, 9f
    ldr w9, [x0, #SE_MASK]
    ands w19, w19, w9
    b.eq 9f
    mov w0, w20
    bl _ent_by_id
    cbz x0, 9f
    bl aboard
    mov w2, w0
    mov w0, w19
    mov w1, w20
    bl seats
9:  LEAVE
; host_rides(x20 ES) -> w0 the vehicle when this is the host and they ride one, else 0
host_rides:
    PUSH
    ldr w0, [x20, #ES_ID]
    ADR x9, so_host
    ldr w9, [x9]
    cmp w0, w9
    mov w0, #0
    b.ne 1f
    MOV32 w0, PLAYER_ID
    bl _veh_of
1:  POP
; host_seat(x19 SG*, x20 ES): this guest has just learned of the host
host_seat:
    PUSH
    bl host_rides
    cbz w0, 9f
    mov w1, w0
    ldr w9, [x19, #SG_CONN]
    ADR x10, so_view
    mov w11, #0
    mov w12, #1
1:  ldr x13, [x10, #VW_SC]
    ldr w14, [x10, #VW_CONN]
    cmp x13, #0
    ccmp w14, w9, #0, ne
    b.eq 2f
    add x10, x10, #VW_SIZE
    lsl w12, w12, #1
    add w11, w11, #1
    cmp w11, #MAXV
    b.lo 1b
    b 9f
2:  mov w0, w12
    bl of_vehicle
9:  POP

; link(w0 whom, x20): set_entity_link: who holds it
link:
    cbz w0, 1f
    ENTER
    mov w19, w0
    PKT C_SET_ENTITY_LINK
    ldr w1, [x20, #SE_ID]
    W i32
    ldr w1, [x20, #SE_LINK]
    W i32
    mov w0, w19
    bl to
    LEAVE
1:  ret

; happened(w21 whom, x19, x20, w24, w28 its id, w0 1 = it was hit): what the game says at once
happened:
    PUSH
    tbz w24, #3, 9f                     ; TF_LIVING
    cbz w0, 1f
    ldr w9, [x19, #E_LASTDMG]
    tbnz w9, #31, 1f
    PKT C_DAMAGE_EVENT                  ; ServerLevel.broadcastDamageEvent
    VAR w28
    ldr w1, [x19, #E_LASTDMG]
    W varint
    VAR #0                              ; by whom and with what: our modules do not note it
    VAR #0
    BYTE #0
    mov w0, w21
    bl to
1:  ldr w9, [x19, #EN_DEATHTIME]
    ADR x10, so_at
    ldr w10, [x10, #AT_QUIET]
    cmp w10, #0
    csel w9, w9, wzr, eq
    str w9, [x20, #SE_DEATH]
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    cset w9, ls
    ldr w11, [x20, #SE_DEAD]
    str w9, [x20, #SE_DEAD]
    bic w9, w9, w11
    bic w9, w9, w10
    cbz w9, 2f
    mov w0, w21                         ; LivingEntity.die
    mov w1, w28
    mov w2, #3
    bl event
2:  ldr w9, [x19, #EN_SWING]            ; LivingEntity.swing
    ldr w10, [x20, #SE_SWING]
    str w9, [x20, #SE_SWING]
    cbz w9, 3f
    cmp w10, #0
    ccmp w9, w10, #0, ne
    b.ge 21f
    b 22f
21: cbnz w10, 3f
22: cbz w21, 3f
    PKT C_SWING_ANIMATION
    VAR w28
    VAR #0                              ; as for players: the main hand, a whack, 6 ticks
    VAR #1
    VAR #6
    mov w0, w21
    bl to
3:  ldr w9, [x19, #EN_TYPE]
    ADR x10, so_spec
    ldr x9, [x10, x9, lsl #3]
    cbz x9, 9f
    ldr w9, [x9, #SI_HAND]
    cmp w9, #LH_STAND
    b.ne 9f
    ldr w9, [x19, #EN_DATA0]            ; SD_HIT: ticks since + 1
    ldr w10, [x20, #SE_HIT]
    str w9, [x20, #SE_HIT]
    cbz w9, 9f
    cbz w10, 4f
    cmp w9, w10
    b.ge 9f
4:  mov w0, w21
    mov w1, w28
    mov w2, #32
    bl event
9:  POP

; one(EN*): an entity of the level
one:
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_TYPE]
    cmp w9, #256
    b.hs 9f
    ADR x10, so_tf
    ldrb w24, [x10, w9, uxtw]
    tbnz w24, #0, 9f                    ; TF_NOT
    ADR x10, so_types
    ldr x10, [x10]
    add x10, x10, x9, lsl #6
    ldrh w11, [x10, #ET_TRACK]
    cbz w11, 9f
    lsl w11, w11, #4
    ucvtf d8, w11
    bl placed
    ADR x9, so_at
    ldr d9, [x9, #AT_POS]
    ldr d10, [x9, #AT_POS + 16]
    fcvtms w25, d9
    fcvtms w26, d10
    asr w25, w25, #4
    asr w26, w26, #4
    mov w22, #0                         ; who is to know it
    mov w27, #0
    ADR x28, so_view
1:  ldr x0, [x28, #VW_SC]
    cbz x0, 2f
    ldp d0, d1, [x28, #VW_X]
    ldr d2, [x28, #VW_FAR]
    fmin d2, d2, d8
    fmul d2, d2, d2
    fsub d0, d0, d9
    fsub d1, d1, d10
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fcmp d0, d2
    b.hi 2f
    mov w1, w25
    mov w2, w26
    bl _sc_has
    cmp w0, #0
    cset w9, ne
    lsl w9, w9, w27
    orr w22, w22, w9
2:  add x28, x28, #VW_SIZE
    add w27, w27, #1
    cmp w27, #MAXV
    b.lo 1b
    ; its record
    ldr w9, [x19, #EN_ID]
    and w10, w9, #(SEBUCKET - 1)
    ADR x21, so_table
    add x21, x21, w10, uxtw #3
    ldr x20, [x21]
3:  cbz x20, 4f
    ldr w10, [x20, #SE_ID]
    cmp w10, w9
    b.eq 5f
    ldr x20, [x20]
    b 3b
4:  cbz w22, 9f
    mov w23, #0
    bl tied
    bl fresh
    bl metas
    mov w0, #0
    bl told_data                        ; that is what they are told now
    b 6f
5:  ldr w23, [x20, #SE_MASK]
    bic w0, w23, w22
    ldr w1, [x20, #SE_ID]
    bl unpair
    cbz w22, 7f
    bl tied
    bl metas
    and w0, w22, w23
    bl change
6:  bic w0, w22, w23
    bl introduce
7:  str w22, [x20, #SE_MASK]
    ADR x9, so_now
    ldr w9, [x9]
    str w9, [x20, #SE_STAMP]
9:  LEAVE

; fresh(x19 EN, x21 its bucket) -> x20 SE*: ServerEntity::new
fresh:
    PUSH
    mov x0, #1
    mov x1, #SE_SIZE
    bl _calloc
    mov x20, x0
    ldr x9, [x21]
    str x9, [x20]
    str x20, [x21]
    ldr w9, [x19, #EN_ID]
    str w9, [x20, #SE_ID]
    bl keep_base
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL + 16]
    stp d0, d1, [x20, #SE_VEL]
    str d2, [x20, #SE_VEL + 16]
    ADR x9, so_at
    ldr s0, [x9, #AT_YAW]
    bl angle
    str w0, [x20, #SE_YAW]
    ADR x9, so_at
    ldr s0, [x9, #AT_PITCH]
    bl angle
    str w0, [x20, #SE_PITCH]
    bl head_yaw
    bl angle
    str w0, [x20, #SE_HEAD]
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #1, #1                 ; EF2_GROUND
    str w9, [x20, #SE_GROUND]
    ldr w9, [x19, #EN_HURTTIME]
    str w9, [x20, #SE_HURT]
    ldr w9, [x19, #EN_SWING]
    str w9, [x20, #SE_SWING]
    ldr w9, [x19, #EN_DATA0]
    str w9, [x20, #SE_HIT]
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    cset w9, ls
    str w9, [x20, #SE_DEAD]
    bl geared
    mov x0, x19
    bl aboard
    str x1, [x20, #SE_RIDERS]
    ADR x9, so_at
    ldr w10, [x9, #AT_LINK]
    str w10, [x20, #SE_LINK]
    ldr w10, [x9, #AT_ON]
    cmp w10, #0
    cset w10, ne
    str w10, [x20, #SE_RODE]
    POP
keep_base:
    ADR x9, so_at
    ldp d0, d1, [x9, #AT_POS]
    ldr d2, [x9, #AT_POS + 16]
    stp d0, d1, [x20, #SE_BASE]
    str d2, [x20, #SE_BASE + 16]
    ret
head_yaw: ; -> s0
    ADR x9, so_at
    ldr s0, [x9, #AT_HEAD]
    ret

; ---- the data
.macro P f                          ; as W, for the entries
    ADR x0, so_b
    bl _nw_\f
.endm

; ---- what the types have besides: lan/mod.rs mob_variant_meta, mob_meta_sync, mob_raider_meta, mob_freeze_meta. The
; words are those of the modules that keep the mobs; test/e2e_serve.py summons each with values of its own and looks
; what a guest reads. A type without a row, or whose owner does not keep the value, shows what a client begins with
.set D_LONG, 2
.set D_OPTBED, 11
.set D_ROT, 9
.set D_OPTPOS, 11
.set D_FACE, 12
.set D_STATE, 14
.set D_PARTICLE, 16
.set D_OPTUINT, 19
.set D_PAINTING, 34
.set D_DYE, 43
.set D_OWNER, 13
.set D_OPTSTATE, 15
.set D_VILLAGER, 18
; a row, 16 bytes: u8 index, u8 serializer, u8 what, u8 bit, u16 offset, u16 -, then i32 usual or a pointer
.set RO_WORD, 0
.set RO_BYTE, 1
.set RO_POS, 2          ; true above 0
.set RO_FLAG, 3         ; the bit goes to bit "usual" of a byte that RO_OUT writes
.set RO_OUT, 4
.set RO_BIT, 5          ; a bit as a boolean; usual 1: the reverse
.set RO_NAME, 6         ; u8 -> so_lists
.set RO_CALL, 7
.set RO_FLOAT, 8
.set RO_ELSE, 9         ; a word, 0 stands for the usual one
.set RO_ITEM, 10        ; EN_STACK; usual is what a client begins with: a number in so_ids, -1 = no item
.set RO_END, 255
.macro ROW ix, ser, what, bit, off, usual
    .byte \ix, \ser, \what, \bit
    .short \off, 0
    .long \usual, 0
.endm
.macro WORD ix, ser, off, usual=0
    ROW \ix, \ser, RO_WORD, 0, \off, \usual
.endm
.macro OCTET ix, ser, off, usual=0
    ROW \ix, \ser, RO_BYTE, 0, \off, \usual
.endm
.macro ABOVE ix, off
    ROW \ix, 0, RO_POS, 0, \off, 0
.endm
.macro FLAG off, bit, to
    ROW 0, 0, RO_FLAG, \bit, \off, \to
.endm
.macro OUT ix, usual=0
    ROW \ix, 0, RO_OUT, 0, 0, \usual
.endm
.macro BIT ix, off, bit, not=0
    ROW \ix, 0, RO_BIT, \bit, \off, \not
.endm
.macro NAMED ix, ser, off, list
    ROW \ix, \ser, RO_NAME, 0, \off, \list
.endm
.macro CALL fn
    .byte 0, 0, RO_CALL, 0
    .short 0, 0
    .quad \fn
.endm
.macro FLOATS ix, off, usual=0
    ROW \ix, D_FLOAT, RO_FLOAT, 0, \off, \usual
.endm
.macro ELSE ix, ser, off, usual
    ROW \ix, \ser, RO_ELSE, 0, \off, \usual
.endm
.macro HOLDS ix, usual=-1
    ROW \ix, D_STACK, RO_ITEM, 0, EN_STACK, \usual
.endm
.macro DONE
    .byte RO_END, 0, 0, 0
    .long 0, 0, 0
.endm
; where the types keep things. passive.s and hostile.s:
.set SA_VAR, EN_DATA0+1
.set SA_VAR2, EN_DATA0+2
.set SA_COLOR, EN_DATA0+4
.set SA_BITS, EN_DATA0+8                ; both
.set SA_ANGER, EN_DATA0+36
.set SA_OWNER, EN_EXTRA
.set SA_U, EN_EXTRA+40
.set SH_A, EN_DATA0
.set SH_B, EN_DATA0+4
.set SH_C, EN_DATA0+12
.set SH_D, EN_DATA0+16
.set SH_E, EN_DATA0+20
.set SH_DIR, 588                        ; HX_DIR
; the others (animal_land.s, animal_water.s, entmodel.s):
.set SO_D0, EN_DATA0
.set SO_D1, EN_DATA0+4
.set SO_FLAGS, EN_DATA0+36
.set SO_LAND, EN_EXTRA+58               ; LX_BITS
.set SO_OWN, EN_EXTRA+60                ; LX_OWN
.set SO_WATER, EN_EXTRA+4               ; W_BITS
.set SO_WU, EN_EXTRA+40                 ; W_U
.set AI_USER, 672                       ; aicore.s

.section __TEXT,__const
.macro LIST label, registry, names:vararg
    .set \label, so_nid
    .asciz "minecraft:\registry"
.irp n, \names
    .asciz "minecraft:\n"
    .set so_nid, so_nid + 1
.endr
    .byte 0
.endm
.set so_nid, 0
so_names2:                              ; so_ids has the number of each, in this order. The order in a list is the owner's
    LIST NL_FARMP, "pig_variant", temperate, warm, cold
    LIST NL_FARMW, "cow_variant", temperate, warm, cold
    LIST NL_FARMC, "chicken_variant", temperate, warm, cold
    LIST NL_FROG, "frog_variant", temperate, warm, cold
    LIST NL_NAUT, "zombie_nautilus_variant", temperate, warm
    LIST NL_WOLF, "wolf_variant", pale, spotted, snowy, black, ashen, rusty, woods, chestnut, striped
    LIST NL_CAT, "cat_variant", tabby, black, red, siamese, british_shorthair, calico, persian, ragdoll, white, jellie, all_black
    LIST NL_TYPE, "villager_type", plains, desert, jungle, savanna, snow, swamp, taiga
    LIST NL_JOB, "villager_profession", none, armorer, butcher, cartographer, cleric, farmer, fisherman, fletcher, leatherworker, librarian, mason, nitwit, shepherd, toolsmith, weaponsmith
    LIST NL_ITEM, "item", snowball, egg, ender_pearl, experience_bottle, splash_potion, lingering_potion, fire_charge, ender_eye, firework_rocket, ice_ball
    LIST NL_PUFF, "particle_type", entity_effect, dragon_breath
    .byte 0
.set NI_SNOWBALL, NL_ITEM
.set NI_EGG, NL_ITEM + 1
.set NI_PEARL, NL_ITEM + 2
.set NI_BOTTLE, NL_ITEM + 3
.set NI_SPLASH, NL_ITEM + 4
.set NI_LINGER, NL_ITEM + 5
.set NI_CHARGE, NL_ITEM + 6
.set NI_EYE, NL_ITEM + 7
.set NI_ROCKET, NL_ITEM + 8
.set NI_ICEBALL, NL_ITEM + 9
.set NNAMES, so_nid
.zerofill __DATA,__bss,so_ids,NNAMES*4,2
.zerofill __DATA,__bss,so_spec,256*8,3
.zerofill __DATA,__bss,so_plain,SK_SIZE,3

.section __DATA,__const
.p2align 3
ro_none: DONE
ro_pig: NAMED 19, 28, SA_VAR, NL_FARMP
    DONE
ro_cow: NAMED 18, 23, SA_VAR, NL_FARMW
    DONE
ro_chicken: NAMED 18, 30, SA_VAR, NL_FARMC
    DONE
ro_sheep: CALL v_sheep
    DONE
ro_rabbit: OCTET 18, D_INT, SA_VAR
    DONE
ro_cat:
    CALL v_owner
    FLAG SA_BITS, 3, 0                  ; PB_SITPOSE
    FLAG SA_BITS, 1, 2                  ; PB_TAME
    OUT 18
    NAMED 20, 21, SA_VAR, NL_CAT
    ABOVE 21, SA_U                      ; U_LYING
    ABOVE 22, SA_U+4                    ; U_RELAX
    OCTET 23, D_INT, SA_COLOR, 14       ; red
    DONE
ro_wolf:
    CALL v_owner
    FLAG SA_BITS, 3, 0
    FLAG SA_BITS, 1, 2
    OUT 18
    ABOVE 20, SA_U                      ; U_BEG
    OCTET 21, D_INT, SA_COLOR, 14
    CALL v_wolfanger
    NAMED 23, 25, SA_VAR, NL_WOLF
    DONE
ro_horse:
    FLAG SA_BITS, 1, 1                  ; tame 2
    FLAG SA_U+12, 0, 4                  ; U_GRAZING: 16
    CALL v_rears                        ; 32
    OUT 18
    CALL v_coat
    DONE
ro_bat: FLAG SA_U, 0, 0                 ; U_HANGS
    OUT 16
    DONE
ro_salmon: OCTET 17, D_INT, SA_VAR, -1  ; always told
    DONE
ro_villager:
    WORD 18, D_INT, EN_EXTRA+48         ; P_SHAKE
    CALL v_villager
    DONE
ro_snowgolem: CALL v_pumpkin
    DONE
ro_mooshroom: WORD 18, D_INT, SO_D0
    DONE
ro_fox:
    WORD 18, D_INT, SO_D0
    FLAG SO_FLAGS, 7, 0                 ; sits
    FLAG SO_FLAGS, 13, 2                ; crouches
    FLAG SO_FLAGS, 20, 3                ; interested
    FLAG SO_FLAGS, 12, 4                ; pounces
    FLAG SO_FLAGS, 14, 5                ; sleeps
    FLAG SO_FLAGS, 15, 6                ; on its face
    FLAG SO_FLAGS, 21, 7                ; defends
    OUT 19
    DONE
ro_panda:
    WORD 18, D_INT, SO_OWN+8            ; LX_UNHAPPY
    WORD 19, D_INT, SO_D1               ; LD_D1: its sneeze
    WORD 20, D_INT, SO_OWN+4            ; LX_EAT
    OCTET 21, D_BYTE, SO_OWN
    OCTET 22, D_BYTE, SO_OWN+1
    FLAG SO_FLAGS, 14, 1
    FLAG SO_FLAGS, 20, 2
    FLAG SO_FLAGS, 7, 3
    FLAG SO_FLAGS, 21, 4
    OUT 23
    DONE
ro_bear: BIT 18, SO_FLAGS, 13
    DONE
ro_turtle:
    BIT 18, SO_FLAGS, 14
    BIT 19, SO_FLAGS, 13
    DONE
ro_goat:
    BIT 19, SO_FLAGS, 13, 1
    BIT 20, SO_FLAGS, 14, 1
    DONE
ro_axolotl:
    WORD 18, D_INT, SO_D0
    CALL v_dead
    DONE
ro_parrot:
    CALL v_landowner
    FLAG SA_BITS, 3, 0
    FLAG SA_BITS, 1, 2
    OUT 18
    WORD 20, D_INT, SO_D0
    DONE
ro_nautilus:
    CALL v_waterowner
    FLAG SA_BITS, 3, 0
    FLAG SA_BITS, 1, 2
    OUT 18
    DONE
ro_znautilus:
    CALL v_waterowner
    FLAG SA_BITS, 3, 0
    FLAG SA_BITS, 1, 2
    OUT 18
    NAMED 21, 32, SO_D0, NL_NAUT
    DONE
ro_frog: NAMED 18, 27, SO_D0, NL_FROG
    DONE
ro_armadillo: OCTET 18, 36, SO_OWN+16   ; AM_STATE
    DONE
ro_sniffer: OCTET 18, 35, SO_OWN+4      ; SN_STATE
    DONE
ro_ocelot: BIT 18, SO_LAND, 8           ; LXB_TRUSTS
    DONE
ro_bee:
    FLAG SO_FLAGS, 14, 2
    FLAG SO_FLAGS, 13, 3
    OUT 18
    CALL v_beeanger
    DONE
ro_allay:
    BIT 16, SO_FLAGS, 16                ; DF_DANCE
    CALL v_twice
    DONE
ro_glowsquid: WORD 18, D_INT, SO_D1
    DONE
ro_puffer: WORD 17, D_INT, SO_D0
    DONE
ro_tropical: CALL v_tropical
    DONE
ro_tadpole: BIT 17, SO_WATER, 1
    DONE
ro_ghastling: ABOVE 19, SO_WU+4         ; HG_STILL
    DONE
ro_coppergolem:
    WORD 16, 38, SO_D0
    OCTET 17, 37, EN_EXTRA+12           ; GG_STATE
    DONE
ro_cube: WORD 18, D_INT, SH_A, 1
    DONE
ro_phantom: WORD 16, D_INT, SH_A
    DONE
ro_creeper:
    WORD 16, D_INT, SH_DIR, 0x7fffffff  ; always told
    BIT 17, SA_BITS, 0
    BIT 18, SA_BITS, 1
    DONE
ro_enderman:
    WORD 16, D_OPTSTATE, SH_A
    BIT 17, SA_BITS, 5                  ; HDF_ANGRY: the open mouth
    BIT 18, SA_BITS, 11                 ; HDF_STARED
    DONE
ro_blaze: FLAG SA_BITS, 0, 0
    OUT 16
    DONE
ro_vex: FLAG SO_FLAGS, 4, 0
    OUT 16
    DONE
ro_ghast: BIT 16, SA_BITS, 0
    DONE
ro_zombie:
    ABOVE 18, SH_A
    ABOVE 19, SH_E
    DONE
ro_skeleton: ABOVE 16, SH_A
    DONE
ro_bogged: BIT 16, SA_BITS, 7
    DONE
ro_zvillager:
    ABOVE 20, SH_A
    CALL v_zvillager
    DONE
ro_hoglin: BIT 18, SA_BITS, 20
    DONE
ro_piglin:
    BIT 16, SA_BITS, 20
    BIT 18, SA_BITS, 9
    DONE
ro_brute: BIT 16, SA_BITS, 20
    DONE
ro_raider: CALL v_cheers
    DONE
ro_witch: CALL v_cheers
    BIT 17, SA_BITS, 14
    DONE
ro_pillager: CALL v_cheers
    BIT 17, SA_BITS, 9
    DONE
ro_caster: CALL v_cheers
    OCTET 17, D_BYTE, EN_EXTRA+4        ; EV_SPELL
    DONE
ro_guardian:
    BIT 16, SA_BITS, 18
    CALL v_beam
    DONE
ro_wither:
    CALL v_heads
    WORD 19, D_INT, SO_D1               ; W_COUNT
    DONE
ro_shulker:
    WORD 16, D_FACE, SH_B
    OCTET 17, D_BYTE, SH_C
    OCTET 18, D_BYTE, SH_A, 16
    DONE
ro_warden: CALL v_warden
    DONE

; what is no mob: lan_entities.rs. vehicle.s, stand.s, hanging.s, explode.s, projectile.s, dragon.s
.set SV_HURT, EN_DATA0
.set SV_DIR, EN_DATA0+4
.set SV_SHOW, EN_DATA0+8
.set SV_OFF, EN_DATA0+12
.set SV_DMG, EN_DATA0+16
.macro WOBBLE
    WORD 8, D_INT, SV_HURT
    ELSE 9, D_INT, SV_DIR, 1
    FLOATS 10, SV_DMG
.endm
.macro CART offset
    WOBBLE
    CALL v_show
    ELSE 12, D_INT, SV_OFF, \offset
.endm
.macro ARROW
    FLAG PJ_FLAGS, 2, 0                 ; PJF_CRIT
    FLAG PJ_FLAGS, 8, 1                 ; PJF_NOPHYS
    OUT 8
    OCTET 9, D_BYTE, PJ_PIERCE
    BIT 10, PJ_FLAGS, 0                 ; PJF_GROUND
.endm
ro_boat: WOBBLE
    BIT 11, SO_FLAGS, 13                ; V_BITS
    BIT 12, SO_FLAGS, 14
    WORD 13, D_INT, EN_EXTRA+40         ; B_BTIME
    DONE
ro_cart: CART 6
    DONE
ro_chestcart: CART 8
    DONE
ro_hoppercart: CART 1
    DONE
ro_furnacecart: CART 6
    ABOVE 13, EN_EXTRA+4                ; C_FUEL
    DONE
ro_stand: FLAG EN_FLAGS, 7, 0           ; EF2_BABY
    FLAG SO_FLAGS, 13, 2                ; SD_ARMS
    FLAG SO_FLAGS, 14, 3                ; SD_NOPLATE
    FLAG EN_EXTRA+76, 0, 4              ; SD_MARK
    OUT 15
    CALL v_poses
    DONE
ro_dragon: CALL v_phase
    DONE
ro_frame: WORD 8, D_FACE, EN_DATA0+12, 3    ; HG_FACE
    HOLDS 9
    WORD 10, D_INT, EN_DATA0+16         ; HG_TURN
    DONE
ro_painting: WORD 8, D_FACE, EN_DATA0+12, 3
    CALL v_canvas
    DONE
ro_cushion: WORD 8, D_DYE, SO_D0
    DONE
ro_spawner: HOLDS 8
    DONE
ro_tnt: WORD 8, D_INT, EN_DATA0, 80
    DONE
ro_arrow: ARROW
    CALL v_tip
    DONE
ro_spectral: ARROW
    DONE
ro_trident: ARROW
    OCTET 11, D_BYTE, PJ_PUNCH
    CALL v_foil
    DONE
ro_skull: BIT 8, PJ_FLAGS, 7            ; PJF_DANGEROUS
    DONE
ro_snowball: HOLDS 8, NI_SNOWBALL
    DONE
ro_iceball: HOLDS 8, NI_ICEBALL
    DONE
ro_egg: HOLDS 8, NI_EGG
    DONE
ro_pearl: HOLDS 8, NI_PEARL
    DONE
ro_bottle: HOLDS 8, NI_BOTTLE
    DONE
ro_splash: HOLDS 8, NI_SPLASH
    DONE
ro_linger: HOLDS 8, NI_LINGER
    DONE
ro_fireball: HOLDS 8, NI_CHARGE
    DONE
ro_eye: HOLDS 8, NI_EYE
    DONE
ro_rocket: HOLDS 8, NI_ROCKET
    CALL v_tow
    BIT 10, PJ_FLAGS, 9                 ; PJF_ANGLED
    DONE
ro_crystal: CALL v_target
    CALL v_plate
    DONE
ro_cloud: FLOATS 8, EN_DATA0, 0xffffffff    ; PC_RADIUS, always told
    CALL v_cloud
    DONE

; its rows; how it keeps the left hand; which entry its youth is, 0 none; what keeps its age (or none); its pose, or 0
.set AL_PASSIVE, 1
.set AL_LAND, 2
.set AL_WATER, 3
.set AL_HOSTILE, 4                      ; nobody notes it, but the entry is there
.macro SPECIES rows, hand, baby, locked, pose, names:vararg
    KIND \rows, \hand, \baby, \locked, \pose, 0, \names
.endm
.macro OBJECT rows, place, names:vararg
    KIND \rows, 0, 0, 0, 0, \place, \names
.endm
.macro KIND rows, hand, baby, locked, pose, place, names:vararg
    .quad \rows, \pose
    .long \hand, \baby, \locked, 0
    .quad \place
.irp n, \names
    .section __TEXT,__cstring,cstring_literals
Lsp_\n: .asciz "minecraft:\n"
    .section __DATA,__const
    .quad Lsp_\n
.endr
    .quad 0
.endm
so_species:
    SPECIES ro_pig, LH_PASSIVE, 16, AL_PASSIVE, 0, pig
    SPECIES ro_cow, LH_PASSIVE, 16, AL_PASSIVE, 0, cow
    SPECIES ro_chicken, LH_PASSIVE, 16, AL_PASSIVE, 0, chicken
    SPECIES ro_sheep, LH_PASSIVE, 16, AL_PASSIVE, 0, sheep
    SPECIES ro_rabbit, LH_PASSIVE, 16, AL_PASSIVE, 0, rabbit
    SPECIES ro_cat, LH_PASSIVE, 16, AL_PASSIVE, 0, cat
    SPECIES ro_wolf, LH_PASSIVE, 16, AL_PASSIVE, 0, wolf
    SPECIES ro_horse, LH_PASSIVE, 16, AL_PASSIVE, 0, horse
    SPECIES ro_none, LH_PASSIVE, 16, AL_PASSIVE, 0, squid
    SPECIES ro_none, LH_PASSIVE, 0, 0, 0, cod, iron_golem
    SPECIES ro_bat, LH_PASSIVE, 0, 0, 0, bat
    SPECIES ro_salmon, LH_PASSIVE, 0, 0, 0, salmon
    SPECIES ro_villager, LH_PASSIVE, 16, AL_PASSIVE, p_villager, villager
    SPECIES ro_none, LH_OWN, 16, 0, 0, wandering_trader
    SPECIES ro_mooshroom, LH_OWN, 16, AL_LAND, 0, mooshroom
    SPECIES ro_fox, LH_OWN, 16, AL_LAND, 0, fox
    SPECIES ro_panda, LH_OWN, 16, AL_LAND, 0, panda
    SPECIES ro_bear, LH_OWN, 16, AL_LAND, 0, polar_bear
    SPECIES ro_turtle, LH_OWN, 16, AL_LAND, 0, turtle
    SPECIES ro_goat, LH_OWN, 16, AL_LAND, 0, goat
    SPECIES ro_parrot, LH_OWN, 16, AL_LAND, 0, parrot
    SPECIES ro_armadillo, LH_OWN, 16, AL_LAND, 0, armadillo
    SPECIES ro_sniffer, LH_OWN, 16, AL_LAND, 0, sniffer
    SPECIES ro_ocelot, LH_OWN, 16, AL_LAND, 0, ocelot
    SPECIES ro_bee, LH_OWN, 16, AL_LAND, 0, bee
    SPECIES ro_none, LH_OWN, 16, 0, 0, skeleton_horse, zombie_horse, donkey, mule, llama, trader_llama, camel, camel_husk, strider, sulfur_cube
    SPECIES ro_snowgolem, LH_OWN, 0, 0, 0, snow_golem
    SPECIES ro_coppergolem, LH_OWN, 0, 0, 0, copper_golem
    SPECIES ro_axolotl, LH_OWN, 16, AL_WATER, 0, axolotl
    SPECIES ro_frog, LH_OWN, 16, AL_WATER, p_frog, frog
    SPECIES ro_glowsquid, LH_OWN, 16, AL_WATER, 0, glow_squid
    SPECIES ro_none, LH_OWN, 16, AL_WATER, 0, dolphin
    SPECIES ro_nautilus, LH_OWN, 16, 0, 0, nautilus
    SPECIES ro_znautilus, LH_OWN, 16, 0, 0, zombie_nautilus
    SPECIES ro_ghastling, LH_OWN, 16, 0, 0, happy_ghast
    SPECIES ro_allay, LH_OWN, 0, 0, 0, allay
    SPECIES ro_puffer, LH_OWN, 0, 0, 0, pufferfish
    SPECIES ro_tropical, LH_OWN, 0, 0, 0, tropical_fish
    SPECIES ro_tadpole, LH_OWN, 0, 0, 0, tadpole
    SPECIES ro_cube, LH_HOSTILE, 16, 0, 0, slime, magma_cube
    SPECIES ro_phantom, LH_HOSTILE, 0, 0, 0, phantom
    SPECIES ro_creeper, LH_HOSTILE, 0, 0, 0, creeper
    SPECIES ro_enderman, LH_HOSTILE, 0, 0, 0, enderman
    SPECIES ro_blaze, LH_HOSTILE, 0, 0, 0, blaze
    SPECIES ro_ghast, LH_HOSTILE, 0, 0, 0, ghast
    SPECIES ro_zombie, LH_HOSTILE, 16, 0, 0, zombie, husk, drowned, frostbite
    SPECIES ro_none, LH_HOSTILE, 16, 0, 0, zombified_piglin, zoglin
    SPECIES ro_zvillager, LH_HOSTILE, 16, 0, 0, zombie_villager
    SPECIES ro_skeleton, LH_HOSTILE, 0, 0, 0, skeleton
    SPECIES ro_bogged, LH_HOSTILE, 0, 0, 0, bogged
    SPECIES ro_hoglin, LH_HOSTILE, 16, 0, 0, hoglin
    SPECIES ro_piglin, LH_HOSTILE, 17, 0, 0, piglin
    SPECIES ro_brute, LH_HOSTILE, 0, 0, 0, piglin_brute
    SPECIES ro_witch, LH_HOSTILE, 0, 0, 0, witch
    SPECIES ro_pillager, LH_HOSTILE, 0, 0, 0, pillager
    SPECIES ro_raider, LH_HOSTILE, 0, 0, 0, vindicator
    SPECIES ro_raider, LH_OWN, 0, 0, 0, ravager
    SPECIES ro_caster, LH_OWN, 0, 0, 0, evoker, illusioner
    SPECIES ro_vex, LH_OWN, 0, 0, 0, vex
    SPECIES ro_guardian, LH_HOSTILE, 0, 0, 0, guardian, elder_guardian
    SPECIES ro_wither, LH_OWN, 0, 0, 0, wither
    SPECIES ro_shulker, LH_HOSTILE, 0, 0, 0, shulker
    SPECIES ro_warden, LH_OWN, 0, 0, p_warden, warden
    SPECIES ro_none, LH_HOSTILE, 0, 0, p_breeze, breeze
    SPECIES ro_none, LH_HOSTILE, 0, 0, 0, stray, parched, wither_skeleton, spider, cave_spider, silverfish, endermite, giant
    KIND ro_stand, LH_STAND, 0, 0, 0, p_flat, armor_stand
    KIND ro_dragon, 0, 0, 0, 0, p_dragon, ender_dragon
    OBJECT ro_boat, 0, oak_boat, spruce_boat, birch_boat, jungle_boat, acacia_boat, cherry_boat, dark_oak_boat, pale_oak_boat, mangrove_boat, bamboo_raft
    OBJECT ro_boat, 0, oak_chest_boat, spruce_chest_boat, birch_chest_boat, jungle_chest_boat, acacia_chest_boat, cherry_chest_boat, dark_oak_chest_boat, pale_oak_chest_boat, mangrove_chest_boat, bamboo_chest_raft
    OBJECT ro_cart, 0, minecart, tnt_minecart, spawner_minecart, command_block_minecart
    OBJECT ro_chestcart, 0, chest_minecart
    OBJECT ro_hoppercart, 0, hopper_minecart
    OBJECT ro_furnacecart, 0, furnace_minecart
    OBJECT ro_frame, p_face, item_frame, glow_item_frame
    OBJECT ro_painting, p_face, painting
    OBJECT ro_none, p_knot, leash_knot
    OBJECT ro_cushion, 0, cushion
    OBJECT ro_spawner, 0, ominous_item_spawner
    OBJECT ro_tnt, p_exact, tnt
    OBJECT ro_none, p_state, falling_block
    OBJECT ro_arrow, p_owner, arrow
    OBJECT ro_spectral, p_owner, spectral_arrow
    OBJECT ro_trident, p_owner, trident
    OBJECT ro_skull, p_owner, wither_skull
    OBJECT ro_snowball, p_owner, snowball
    OBJECT ro_iceball, p_owner, ice_ball
    OBJECT ro_egg, p_owner, egg
    OBJECT ro_pearl, p_owner, ender_pearl
    OBJECT ro_bottle, p_owner, experience_bottle
    OBJECT ro_splash, p_owner, splash_potion
    OBJECT ro_linger, p_owner, lingering_potion
    OBJECT ro_fireball, p_owner, fireball, small_fireball
    OBJECT ro_none, p_owner, dragon_fireball, wind_charge, breeze_wind_charge, llama_spit, shulker_bullet
    OBJECT ro_rocket, p_owner, firework_rocket
    OBJECT ro_eye, 0, eye_of_ender
    OBJECT ro_crystal, 0, end_crystal
    OBJECT ro_cloud, 0, area_effect_cloud
    .quad -1
.text
.p2align 2
; so_kinds(): so_ids and so_spec. Once
so_kinds:
    ENTER
    ADR x19, so_names2
    ADR x20, so_ids
1:  ldrb w9, [x19]
    cbz w9, 4f
    mov x21, x19                        ; the registry
2:  mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    ldrb w9, [x19]
    cbz w9, 3f
    mov x0, x21
    mov x1, x19
    bl _reg_find
    str w0, [x20], #4
    b 2b
3:  add x19, x19, #1
    b 1b
4:  ADR x19, so_species
5:  ldr x9, [x19]
    cmn x9, #1
    b.eq 9f
    mov x20, x19
    add x19, x19, #SI_NAMES
6:  ldr x0, [x19], #8
    cbz x0, 5b
    bl _ent_find
    cmp w0, #256
    b.hs 6b
    ADR x9, so_spec
    str x20, [x9, w0, uxtw #3]
    b 6b
9:  LEAVE

; own(x19, x20 SPECIES): the entries of its own
own:
    ENTER
    ldr w0, [x20, #SI_BABY]
    cbz w0, 2f
    ldr w9, [x19, #EN_FLAGS]
    ubfx w2, w9, #7, #1                 ; EF2_BABY
    mov w3, #0
    bl m_bool
    ldr w9, [x20, #SI_LOCKED]
    cbz w9, 2f
    ldr w10, [x19, #SA_BITS]
    ubfx w2, w10, #4, #1                ; PB_LOCKED
    cmp w9, #AL_PASSIVE
    b.eq 1f
    add x10, x19, #SO_LAND
    ldrh w10, [x10]
    and w2, w10, #1                     ; LXB_LOCKED
    cmp w9, #AL_LAND
    b.eq 1f
    ldr w10, [x19, #SO_WATER]
    ubfx w2, w10, #1, #1                ; WB_LOCKED
1:  mov w0, #17                         ; AgeableMob.AGE_LOCKED
    mov w3, #0
    bl m_bool
2:  ldr x21, [x20, #SI_ROWS]
    mov w22, #0                         ; the byte that RO_FLAG makes
3:  ldrb w0, [x21]
    cmp w0, #RO_END
    b.eq 9f
    ldrb w1, [x21, #1]
    ldrb w9, [x21, #2]
    ldrb w10, [x21, #3]
    ldrh w11, [x21, #4]
    add x11, x19, x11
    ldr w3, [x21, #8]
    cmp w9, #RO_WORD
    b.eq 10f
    cmp w9, #RO_BYTE
    b.eq 11f
    cmp w9, #RO_POS
    b.eq 12f
    cmp w9, #RO_FLAG
    b.eq 13f
    cmp w9, #RO_OUT
    b.eq 14f
    cmp w9, #RO_BIT
    b.eq 15f
    cmp w9, #RO_NAME
    b.eq 16f
    cmp w9, #RO_FLOAT
    b.eq 17f
    cmp w9, #RO_ELSE
    b.eq 18f
    cmp w9, #RO_ITEM
    b.eq 19f
    ldr x9, [x21, #8]
    blr x9
    b 8f
17: ldr w2, [x11]
    bl m_float
    b 8f
18: ldr w2, [x11]
    cmp w2, #0
    csel w2, w3, w2, eq
    bl m_int
    b 8f
19: bl m_stack
    b 8f
10: ldr w2, [x11]
    bl m_int
    b 8f
11: ldrb w2, [x11]
    cbz w1, 111f                        ; D_BYTE
    bl m_int
    b 8f
111: bl m_byte
    b 8f
12: ldr w9, [x11]
    cmp w9, #0
    cset w2, gt
    bl m_bool
    b 8f
13: ldr w9, [x11]
    lsr w9, w9, w10
    and w9, w9, #1
    lsl w9, w9, w3
    orr w22, w22, w9
    b 8f
14: mov w2, w22
    mov w22, #0
    bl m_byte
    b 8f
15: ldr w9, [x11]
    lsr w9, w9, w10
    and w9, w9, #1
    eor w2, w9, w3
    bl m_bool
    b 8f
16: ldrb w9, [x11]
    add w9, w9, w3
    ADR x10, so_ids
    ldr w2, [x10, w9, uxtw #2]
    tbnz w2, #31, 8f                    ; a pack that has none of this name
    ldr w11, [x10, w3, uxtw #2]         ; "temperate" is what a client begins with; coats are always told
    cmp w3, #NL_WOLF
    csinv w3, w11, wzr, lo
    bl m_int
8:  add x21, x21, #16
    b 3b
9:  LEAVE

; v_*(x19, w22 the byte so far): one or two entries, or w22 with more bits
v_sheep:                                ; Sheep.DATA_WOOL_ID
    ldrb w2, [x19, #SA_COLOR]
    and w2, w2, #15
    ldr w9, [x19, #SA_BITS]
    bfi w2, w9, #4, #1                  ; PB_SHEARED
    mov w0, #18
    mov w3, #0
    b m_byte
v_rears:
    ldr w9, [x19, #SA_U + 4]            ; U_STAND
    cmp w9, #0
    cset w9, gt
    orr w22, w22, w9, lsl #5
    ret
v_coat:
    ldrb w2, [x19, #SA_VAR]
    ldrb w9, [x19, #SA_VAR2]
    orr w2, w2, w9, lsl #8
    mov w0, #19
    mov w1, #D_INT
    mov w3, #0
    b m_int
v_pumpkin:
    ldr w9, [x19, #SO_FLAGS]
    mvn w9, w9
    ubfx w2, w9, #11, #1
    lsl w2, w2, #4
    mov w0, #16
    mov w3, #16
    b m_byte
v_tropical:
    add x16, x19, #SO_D0
    ldp w9, w10, [x16]                  ; shape, body, pattern's colour, pattern
    ldp w11, w12, [x16, #8]
    orr w2, w9, w12, lsl #8
    orr w2, w2, w10, lsl #16
    orr w2, w2, w11, lsl #24
    mov w0, #17
    mov w1, #D_INT
    mov w3, #0
    b m_int
v_twice:                                ; Allay.DATA_CAN_DUPLICATE
    ldr w9, [x19, #SO_WU + 16]          ; AL_DUP
    cmp w9, #0
    cset w2, le
    mov w0, #17
    mov w3, #1
    b m_bool
v_dead:
    PUSH
    mov x0, x19
    bl _brain_dead
    cmp w0, #0
    cset w2, ne
    mov w0, #19
    mov w3, #0
    bl m_bool
    POP
v_cheers:                               ; Raider.IS_CELEBRATING
    PUSH
    mov x0, x19
    bl _raid_cheers
    mov w2, w0
    mov w0, #16
    mov w3, #0
    bl m_bool
    POP
v_warden:                               ; Warden.CLIENT_ANGER_LEVEL
    PUSH
    mov x0, x19
    bl _warden_anger
    mov w2, w0
    mov w0, #16
    mov w1, #D_INT
    mov w3, #0
    bl m_int
    POP
; TamableAnimal.DATA_OWNERUUID_ID, u64[2]
v_waterowner:
    add x9, x19, #SO_WU
    b 1f
v_owner:
v_landowner:
    add x9, x19, #SA_OWNER              ; and LX_U1
1:  ldr w10, [x19, #SA_BITS]
    ubfx w10, w10, #6, #1               ; PB_OWNED
    PUSH
    stp x9, x10, [sp, #-16]!
    mov w0, #19
    mov w1, #D_OWNER
    bl m_open
    ldr w1, [sp, #8]
    P u8
    ldp x1, x9, [sp]
    cbz w9, 2f
    P uuid
2:  ldr w9, [sp, #8]
    eor w0, w9, #1
    bl m_shut
    POP
; m_long(w0 index, x2 value, x3 the usual one)
m_long:
    PUSH
    stp x2, x3, [sp, #-16]!
    mov w1, #D_LONG
    bl m_open
    ldr x1, [sp]
    P varlong
    ldp x9, x10, [sp]
    cmp x9, x10
    cset w0, eq
    bl m_shut
    POP
v_wolfanger:                            ; Wolf.DATA_ANGER_END_TIME
    ldrsw x9, [x19, #SA_ANGER]
    ldr x10, [x19, #EN_LEVEL]
    ldr x10, [x10, #LVL_TIME]
    add x10, x10, x9
    mov x3, #-1
    cmp x9, #0
    csel x2, x10, x3, gt
    mov w0, #22
    b m_long
v_beeanger:
    mov x3, #-1
    mov x2, x3
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    add x9, x9, #AI_USER
    ldr x2, [x9, #32]                   ; BU_END
1:  mov w0, #19
    b m_long
v_beam:                                 ; Guardian.DATA_ID_ATTACK_TARGET, while the beam is on
    PUSH
    mov w2, #0
    ldr w9, [x19, #SA_BITS]
    tbz w9, #0, 2f                      ; HDF_CHARGED
    ldr x9, [x19, #EN_AI]
    cbz x9, 2f
    mov x0, x19
    bl _ai_target
    mov w2, #0
    cbz x0, 2f
    mov w2, #-1
    cmp x0, #1
    b.eq 1f
    ldr w2, [x0, #EN_ID]
1:  bl theirs
2:  mov w0, #17
    mov w1, #D_INT
    mov w3, #0
    bl m_int
    POP
v_heads:                                ; WitherBoss.DATA_TARGET_B and _C
    PUSH
    mov w0, #17
    ldr w2, [x19, #EN_EXTRA + 4]        ; W_SIDE
    bl 1f
    mov w0, #18
    ldr w2, [x19, #EN_EXTRA + 8]
    bl 1f
    POP
1:  PUSH
    str x0, [sp, #-16]!
    bl theirs
    ldr x0, [sp]
    mov w1, #D_INT
    mov w3, #0
    bl m_int
    POP
; what is no mob
v_show:                                 ; AbstractMinecart.DATA_ID_CUSTOM_DISPLAY_BLOCK
    ldr w9, [x19, #EN_EXTRA]            ; C_FLAGS
    ldr w2, [x19, #SV_SHOW]
    tst w9, #256                        ; CF_SHOWN
    ccmp w2, #0, #4, ne
    csel w2, w2, wzr, gt
    mov w0, #11
    mov w1, #D_OPTSTATE
    mov w3, #0
    b m_int
v_poses:                                ; ArmorStand.DATA_HEAD_POSE to DATA_RIGHT_LEG_POSE
    ENTER
    ADR x20, Lposes
    add x21, x19, #EN_EXTRA             ; SD_POSE
    ldr w9, [x19, #SO_FLAGS]
    tst w9, #(1 << 15)                  ; SD_POSED
    csel x21, x21, x20, ne
    mov w22, #16
1:  mov w0, w22
    mov w1, #D_ROT
    bl m_open
.irp k, 0, 4, 8
    ldr s0, [x21, #\k]
    P f32
.endr
    ldr x9, [x20], #8
    ldr w10, [x20], #4
    ldr x11, [x21], #8
    ldr w12, [x21], #4
    cmp x9, x11
    ccmp w10, w12, #0, eq
    cset w0, eq
    bl m_shut
    add w22, w22, #1
    cmp w22, #22
    b.lo 1b
    LEAVE
v_phase:                                ; EnderDragon.DATA_PHASE
    PUSH
    mov w2, #10
    ldr x9, [x19, #EN_EXTRA]            ; X_DR
    cbz x9, 1f
    ldr w2, [x9, #20]                   ; DR_PHASE
1:  mov w0, #16
    mov w1, #D_INT
    mov w3, #10
    bl m_int
    POP
v_canvas:                               ; Painting.DATA_PAINTING_VARIANT_ID, a holder
    PUSH
    mov w2, #1
    ldr x1, [x19, #EN_DATA0 + 16]       ; HG_VARIANT
    cbz x1, 1f
    CSTR x0, "minecraft:painting_variant"
    bl _reg_find
    add w2, w0, #1
    cmp w2, #1
    csinc w2, w2, wzr, gt
1:  mov w0, #9
    mov w1, #D_PAINTING
    mov w3, #1
    bl m_int
    POP
v_tip:                                  ; Arrow.ID_EFFECT_COLOR
    PUSH
    mov w2, #-1
    ldr w9, [x19, #PJ_FLAGS]
    tbz w9, #5, 1f                      ; PJF_TIPPED
    bl potion
    mov w2, w1
1:  mov w0, #11
    mov w1, #D_INT
    mov w3, #-1
    bl m_int
    POP
; potion(x19) -> w1 the colour of the potion in EN_STACK, opaque
potion:
    PUSH
    sub sp, sp, #(EI_SIZE * 16)
    mov x0, #0
    add x1, x19, #EN_STACK
    mov x2, sp
    bl _iu_potion
    orr w1, w1, #0xff000000
    POP
v_foil:                                 ; ThrownTrident.ID_FOIL
    PUSH
    add x0, x19, #EN_STACK
    bl _item_enchanted
    cmp w0, #0
    cset w2, ne
    mov w0, #12
    mov w3, #0
    bl m_bool
    POP
v_tow:                                  ; FireworkRocketEntity.DATA_ATTACHED_TO_TARGET: the number + 1, 0 = nobody
    PUSH
    ldr w2, [x19, #EN_DATA0 + 12]       ; PR_HOLDER
    cbz w2, 1f
    bl theirs
    add w2, w2, #1
1:  mov w0, #9
    mov w1, #D_OPTUINT
    mov w3, #0
    bl m_int
    POP
v_target:                               ; EndCrystal.DATA_BEAM_TARGET
    mov w0, #8
    add x1, x19, #(EN_EXTRA + 8)        ; C_TARGET
    ldr w2, [x19, #EN_EXTRA + 4]        ; C_BEAM
    b m_opt
v_plate:                                ; EndCrystal.DATA_SHOW_BOTTOM
    ldr w9, [x19, #SO_FLAGS]
    ubfx w2, w9, #13, #1                ; CF_BASE
    mov w0, #9
    mov w3, #1
    b m_bool
v_cloud:                                ; AreaEffectCloud.DATA_WAITING, DATA_PARTICLE
    ENTER
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x19, #EN_DATA0 + 4]       ; PC_WAIT
    cmp w9, w10
    cset w2, lt
    mov w0, #9
    mov w3, #0
    bl m_bool
    ldr w9, [x19, #PJ_FLAGS]
    ubfx w20, w9, #10, #1               ; PJF_BREATH
    mov w21, #0
    cbnz w20, 1f
    bl potion
    mov w21, w1
1:  mov w0, #10
    mov w1, #D_PARTICLE
    bl m_open
    ADR x9, so_ids
    add w10, w20, #NL_PUFF
    ldr w1, [x9, w10, uxtw #2]
    P varint
    cbnz w20, 2f
    mov w1, w21                         ; entity_effect: its colour
    P i32
    b 3f
2:  fmov s0, #1.0                       ; dragon_breath: its strength
    P f32
3:  mov w0, #0
    bl m_shut
    LEAVE
.section __TEXT,__const
.p2align 3
Lposes:                                 ; ArmorStand::DEFAULT_POSE
    .float 0, 0, 0,  0, 0, 0,  -10, 0, -10,  -15, 0, 10,  -1, 0, -1,  1, 0, 1
.text
.p2align 2
; three numbers: the type, the profession, the level. w0 index, w1 row of the type, w2 of the profession, w3 level
v_villager:
    ldrb w1, [x19, #SA_VAR]
    ldrb w2, [x19, #SA_VAR2]
    ldrb w3, [x19, #SA_COLOR]
    mov w0, #19
    b 1f
v_zvillager:
    ldr w1, [x19, #SH_D]
    ldr w2, [x19, #SH_C]
    cmp w2, #0
    csinc w2, w2, wzr, ne
    sub w2, w2, #1
    ldr w3, [x19, #SH_B]
    mov w0, #21
1:  PUSH
    cmp w3, #1
    csinc w3, w3, wzr, gt
    ADR x9, so_ids
    add x10, x9, #4*NL_TYPE
    ldr w1, [x10, w1, uxtw #2]
    add x10, x9, #4*NL_JOB
    ldr w2, [x10, w2, uxtw #2]
    stp w1, w2, [sp, #-16]!
    str w3, [sp, #8]
    mov w1, #D_VILLAGER
    bl m_open
    ldr w1, [sp]
    P varint
    ldr w1, [sp, #4]
    P varint
    ldr w1, [sp, #8]
    P varint
    mov w0, #0                          ; always told
    bl m_shut
    POP

; p_*(x19) -> w0 the pose, sync.rs pose_id
p_villager:
    PUSH
    mov x0, x19
    bl _vbr_asleep
    cmp w0, #0
    mov w9, #2                          ; SLEEPING
    csel w0, w9, wzr, ne
    POP
p_frog:
    ldr w9, [x19, #SO_WU + 8]           ; FR_POSE: leaps, croaks, its tongue
    and w9, w9, #3
    MOV32 w10, 0x09080600
    lsl w9, w9, #3
    lsr w10, w10, w9
    and w0, w10, #255
    ret
p_breeze:
    ldr w9, [x19, #SH_A]                ; BP_*
    and w9, w9, #7
    MOV64 x10, 0x0f06111000
    lsl w9, w9, #3
    lsr x10, x10, x9
    and w0, w10, #255
    ret
p_warden:
    ldr x9, [x19, #EN_AI]
    mov w0, #0
    cbz x9, 1f
    add x9, x9, #AI_USER
    ldr x9, [x9]                        ; its WR
    cbz x9, 1f
    ldr w0, [x9, #48]                   ; WR_POSE: a pose's own number
1:  ret

; m_open(w0 index, w1 serializer): an entry begins, its value follows with P. m_shut(w0 1 = as usual): it is complete
m_open:
    PUSH
    stp w0, w1, [sp, #-16]!
    ADR x9, so_n
    ldr w9, [x9]
    mov w10, #ME_SIZE
    ADR x11, so_me
    umaddl x11, w9, w10, x11
    ADR x9, so_b
    ldr x9, [x9, #8]
    str w0, [x11, #ME_INDEX]
    str w9, [x11, #ME_OFF]
    mov w1, w0
    P u8
    ldr w1, [sp, #4]
    P varint
    POP
m_shut:
    ADR x9, so_n
    ldr w10, [x9]
    mov w11, #ME_SIZE
    ADR x12, so_me
    umaddl x12, w10, w11, x12
    add w10, w10, #1
    str w10, [x9]
    str w0, [x12, #ME_USUAL]
    ADR x9, so_b
    ldp x10, x11, [x9]
    ldr w13, [x12, #ME_OFF]
    add x10, x10, x13
    sub w11, w11, w13
    str w11, [x12, #ME_LEN]
    ; FNV-1a
    MOV64 x14, 0xcbf29ce484222325
    MOV64 x15, 0x100000001b3
1:  ldrb w16, [x10], #1
    eor x14, x14, x16
    mul x14, x14, x15
    subs w11, w11, #1
    b.ne 1b
    str x14, [x12, #ME_HASH]
    ret
; m_int(w0 index, w1 serializer, w2 value, w3 the usual one): a varint. m_byte(w0 index, w2, w3), m_bool the same
m_int:
    PUSH
    stp x2, x3, [sp, #-16]!
    bl m_open
    ldr w1, [sp]
    P varint
    b 1f
m_byte:
    PUSH
    stp x2, x3, [sp, #-16]!
    mov w1, #D_BYTE
    b 2f
m_bool:
    PUSH
    stp x2, x3, [sp, #-16]!
    mov w1, #D_BOOL
2:  bl m_open
    ldr w1, [sp]
    P u8
1:  ldr w9, [sp]
    ldr w10, [sp, #8]
    cmp w9, w10
    cset w0, eq
    bl m_shut
    POP
; m_float(w0 index, w2 its bits, w3 the usual ones). m_opt(w0 index, w2 1 = there is one, x1 i32[3]): a block or none
m_float:
    PUSH
    stp x2, x3, [sp, #-16]!
    mov w1, #D_FLOAT
    bl m_open
    ldr s0, [sp]
    P f32
    b 1b
m_opt:
    PUSH
    stp x1, x2, [sp, #-16]!
    mov w1, #D_OPTPOS
    bl m_open
    ldr w1, [sp, #8]
    P u8
    ldp x9, x10, [sp]
    cbz w10, 1f
    mov x1, x9
    P pos
1:  ldr w9, [sp, #8]
    eor w0, w9, #1
    bl m_shut
    POP
; m_stack(w0 index, x11 SK*, w3 the item a client begins with, in so_ids, or -1)
m_stack:
    ENTER
    mov x19, x11
    mov w20, w0
    mov w21, w3
    ldp w9, w10, [x19]
    cmp w10, #0
    ccmp w9, #0, #4, gt
    b.eq 1f                             ; none
    mov w22, #0
    tbnz w21, #31, 2f
    ADR x11, so_ids
    ldr w11, [x11, w21, uxtw #2]
    cmp w9, w11
    ccmp w10, #1, #0, eq
    b.ne 2f
    ldr w12, [x19, #SK_DAMAGE]
    ldr x13, [x19, #SK_COMP]
    cmp w12, #0
    ccmp x13, #0, #0, eq
    b.ne 2f
1:  mov w22, #1
2:  mov w0, w20
    mov w1, #D_STACK
    bl m_open
    cbz w22, 3f
    tbnz w21, #31, 3f                   ; back to the plain one
    ADR x0, so_plain
    ADR x11, so_ids
    ldr w11, [x11, w21, uxtw #2]
    mov w12, #1
    stp w11, w12, [x0]
    mov x1, x0
    b 4f
3:  mov x1, x19
4:  ADR x0, so_b
    bl _srv_slot
    mov w0, w22
    bl m_shut
    LEAVE
; metas(x19, w24): so_me, all of its data. lan/mod.rs mob_meta_sync and the loops over items and orbs
metas:
    ENTER 48
    ADR x9, so_n
    str wzr, [x9]
    ADR x0, so_b
    bl _nw_reset
    ; Entity.DATA_SHARED_FLAGS_ID
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #EN_FIRE]
    cmp w10, #0
    cset w2, gt
    ubfx w10, w9, #12, #1               ; EF2_SPRINT
    orr w2, w2, w10, lsl #3
    ubfx w10, w9, #13, #1               ; EF2_INVISIBLE
    orr w2, w2, w10, lsl #5
    ubfx w10, w9, #14, #1               ; EF2_GLOWING
    orr w2, w2, w10, lsl #6
    mov w0, #0
    mov w3, #0
    bl m_byte
    mov w0, #5                          ; DATA_NO_GRAVITY
    ldr w9, [x19, #EN_FLAGS]
    ubfx w2, w9, #6, #1                 ; EF2_NOGRAV
    mov w3, #0
    bl m_bool
    ; DATA_CUSTOM_NAME and its visibility
    mov w0, #2
    mov w1, #D_OPTTEXT
    bl m_open
    mov w20, #0
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #16, 74f                     ; EF2_NAMED
    mov x0, x19
    CSTR x1, "CustomName"
    mov x2, sp
    bl _entsave_nbt
    cbz w0, 74f
    ldr w9, [sp, #16]                   ; NV_TYPE: a string, a list or a compound, with what stands before its first element
    mov x21, #2
    cmp w9, #8
    b.eq 73f
    mov x21, #5
    cmp w9, #9
    b.eq 73f
    mov x21, #0
    cmp w9, #10
    b.ne 74f
73: mov w20, #1
74:  mov w1, w20
    P u8
    cbz w20, 75f
    ldr w1, [sp, #16]
    P u8
    ldp x1, x2, [sp]
    sub x1, x1, x21
    sub x2, x2, x1
    P bytes
75:  eor w0, w20, #1
    bl m_shut
    mov w0, #3
    ldr w9, [x19, #EN_FLAGS]
    ubfx w2, w9, #17, #1                ; EF2_NAMESHOWN
    mov w3, #0
    bl m_bool
    tbnz w24, #3, 3f                    ; TF_LIVING
    tbnz w24, #5, 1f                    ; TF_ITEM
    tbnz w24, #6, 2f                    ; TF_ORB
    ldr w9, [x19, #EN_TYPE]
    ADR x10, so_spec
    ldr x20, [x10, x9, lsl #3]
    cbz x20, 11f
    bl own
11: LEAVE
1:  mov w0, #8                          ; ItemEntity.DATA_ITEM
    mov w1, #D_STACK
    bl m_open
    ADR x0, so_b
    add x1, x19, #EN_STACK
    bl _srv_slot
    mov w0, #0
    bl m_shut
    LEAVE
2:  mov w0, #8                          ; ExperienceOrb.DATA_VALUE
    mov w1, #D_INT
    ldr w2, [x19, #EN_DATA0]
    mov w3, #-1                         ; always there
    bl m_int
    LEAVE
3:  ; a living thing. LivingEntity.DATA_POSE
    ldr w9, [x19, #EN_TYPE]
    ADR x10, so_spec
    ldr x25, [x10, x9, lsl #3]          ; SPECIES or 0
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    mov w2, #7                          ; DYING
    b.le 30f
    mov w2, #0
    cbz x25, 30f
    ldr x9, [x25, #SI_POSE]
    cbz x9, 30f
    blr x9
    mov w2, w0
30: mov w0, #6
    mov w1, #D_POSE
    mov w3, #0
    bl m_int
    mov w0, #7                          ; DATA_TICKS_FROZEN
    mov w1, #D_INT
    ldr w2, [x19, #E_FROZEN]
    mov w3, #0
    bl m_int
    ldr w9, [x19, #E_AIRMAX]            ; DATA_AIR_SUPPLY_ID
    mov w3, #300
    cmp w9, #0
    csel w3, w3, w9, eq
    mov w0, #1
    mov w1, #D_INT
    ldr w2, [x19, #EN_AIR]
    bl m_int
    mov w0, #9                          ; DATA_HEALTH_ID
    mov w1, #D_FLOAT
    bl m_open
    ldr s0, [x19, #EN_HEALTH]
    movi d1, #0
    fmaxnm s0, s0, s1
    str s0, [sp]
    P f32
    ldr s0, [sp]
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, eq
    bl m_shut
    ; Mob.DATA_MOB_FLAGS_ID
    ldr w9, [x19, #E_PF]
    ubfx w2, w9, #11, #1                ; PF_NOAI
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #10, #1                ; EF2_AGGRESSIVE
    orr w2, w2, w9, lsl #2
    cbz x25, 6f
    ldr w10, [x25, #SI_HAND]
    cmp w10, #LH_STAND                  ; no mob, and has another 15
    b.eq 61f
    ldr w9, [x19, #SA_BITS]
    ubfx w11, w9, #5, #1                ; PB_LEFT
    ubfx w12, w9, #2, #1                ; HDF_LEFT
    cmp w10, #LH_HOSTILE
    csel w11, w12, w11, eq
    ldr w9, [x19, #SO_FLAGS]
    ubfx w12, w9, #1, #1
    cmp w10, #LH_OWN
    csel w11, w12, w11, eq
    orr w2, w2, w11, lsl #1
6:  mov w0, #15
    mov w3, #0
    bl m_byte
    cbz x25, 7f
61: mov x20, x25
    bl own
7:  LEAVE
; told_data(x20, w0 1 = all but the usual, 0 = what is new) -> w0 1 when st_w is a packet with it. All of it counts as told
told_data:
    ENTER
    mov w21, w0
    mov w22, #0
    ADR x23, so_me
    ADR x9, so_n
    ldr w24, [x9]
1:  cbz w24, 5f
    ldr w25, [x23, #ME_INDEX]
    ldr x26, [x23, #ME_HASH]
    add x27, x20, #SE_META
    ldr x9, [x27, x25, lsl #3]
    str x26, [x27, x25, lsl #3]
    cbz w21, 2f
    ldr w9, [x23, #ME_USUAL]
    cbnz w9, 4f
    b 3f
2:  cmp x9, x26
    b.eq 4f
3:  cbnz w22, 31f
    mov w22, #1
    PKT C_SET_ENTITY_DATA
    VAR w28
31: ADR x9, so_b
    ldr x1, [x9]
    ldp w9, w2, [x23, #ME_OFF]
    add x1, x1, x9
    W bytes
4:  add x23, x23, #ME_SIZE
    sub w24, w24, #1
    b 1b
5:  cbz w22, 9f
    BYTE #0xff
9:  mov w0, w22
    LEAVE
; is_new(x20) -> w0 1: some of the data is not as told. Leaf
is_new:
    ADR x9, so_me
    ADR x10, so_n
    ldr w10, [x10]
    add x11, x20, #SE_META
1:  cbz w10, 2f
    ldr w12, [x9, #ME_INDEX]
    ldr x13, [x9, #ME_HASH]
    ldr x14, [x11, x12, lsl #3]
    add x9, x9, #ME_SIZE
    sub w10, w10, #1
    cmp x13, x14
    b.eq 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret

; ---- what it wears and holds
; stack_hash(x0 SK*) -> x0, 0 when it is empty. Leaf
stack_hash:
    ldp w9, w10, [x0]
    cmp w10, #0
    ccmp w9, #0, #4, gt
    b.eq 1f
    ldr w11, [x0, #SK_DAMAGE]
    ldr x12, [x0, #SK_COMP]
    mov x13, #0
    cbz x12, 2f
    ldr x13, [x12, #CM_HASH]
2:  orr x9, x9, x10, lsl #32
    MOV64 x14, 0x9e3779b97f4a7c15
    add x9, x9, x14
    mul x9, x9, x14
    eor x9, x9, x9, lsr #29
    add x9, x9, x11
    mul x9, x9, x14
    eor x9, x9, x9, lsr #32
    add x9, x9, x13
    mul x9, x9, x14
    orr x0, x9, #1
    ret
1:  mov x0, #0
    ret
; geared(x19, x20, w24) -> w0 a bit for each slot that is not as told, w1 for each that is not empty. Now they are told
geared:
    ENTER
    mov w21, #0
    mov w22, #0
    mov w23, #0
    tbz w24, #3, 2f                     ; TF_LIVING
1:  add x0, x19, #EN_EQUIP
    ubfiz x9, x23, #5, #32
    add x0, x0, x9
    bl stack_hash
    add x9, x20, #SE_GEAR
    ldr x10, [x9, x23, lsl #3]
    str x0, [x9, x23, lsl #3]
    mov w11, #1
    lsl w11, w11, w23
    cmp x0, x10
    csel w12, wzr, w11, eq
    orr w21, w21, w12
    cmp x0, #0
    csel w12, wzr, w11, eq
    orr w22, w22, w12
    add w23, w23, #1
    cmp w23, #6
    b.lo 1b
2:  mov w0, w21
    mov w1, w22
    LEAVE

; introduce(w0 whom, x19, x20, w24): ServerEntity.sendPairingData, as it was last sent
introduce:
    cbz w0, 1f
    ENTER
    mov w21, w0
    PKT C_ADD_ENTITY
    ldr w1, [x20, #SE_ID]
    W varint
    add x1, x19, #EN_UUID
    W uuid
    ldr w1, [x19, #EN_TYPE]
    W varint
    ldr d0, [x20, #SE_BASE]
    W f64
    ldr d0, [x20, #SE_BASE + 8]
    bl standable
    W f64
    ldr d0, [x20, #SE_BASE + 16]
    W f64
    add x1, x20, #SE_VEL
    W lpvec3
.irp k, SE_PITCH, SE_YAW, SE_HEAD
    ldr w1, [x20, #\k]
    W u8
.endr
    ADR x9, so_at
    ldr w1, [x9, #AT_DATA]
    W varint
    mov w0, w21
    bl to
    ldr w28, [x20, #SE_ID]
    mov w0, #1
    bl told_data
    cbz w0, 2f
    mov w0, w21
    bl to
2:  bl geared
    mov w0, w21
    bl gear
    ldr x9, [x20, #SE_RIDERS]
    cbz x9, 3f
    mov x0, x19
    bl aboard
    mov w2, w0
    mov w0, w21
    mov w1, w28
    bl seats
3:  ADR x9, so_at
    ldr w1, [x9, #AT_ON]
    cbz w1, 4f
    mov w0, w21
    bl of_vehicle
4:  ldr w9, [x20, #SE_LINK]
    cbz w9, 5f
    mov w0, w21
    bl link
5:  LEAVE
1:  ret
; gear(w0 whom, w1 slots, x19)
gear:
    cbz w1, 1f
    cbz w0, 1f
    ENTER ES_SIZE
    mov w21, w0
    ldr w9, [x19, #EN_ID]
    str w9, [sp, #ES_ID]
    add x9, x19, #EN_EQUIP
    str x9, [sp, #ES_GEAR]
    mov x20, sp
    mov w0, w1
    bl gear_packet
    mov w0, w21
    bl to
    LEAVE
1:  ret
; standable(d0 height, w24) -> d0: a boat's is told on the grid of the steps
standable:
    tbz w24, #4, 1f                     ; TF_BOAT
    ADR x9, Lgrid
    ldr d1, [x9]
    fdiv d0, d0, d1
    fmov d2, #0.5
    fadd d0, d0, d2
    frintm d0, d0
    fmul d0, d0, d1
1:  ret

; change(w0 whom, x19, x20, w24): ServerEntity.sendChanges
.set X_STEP, 0                      ; i32[3]
.set X_NEEDS, 16                    ; u32 Entity.needsSync
change:
    ENTER 32
    mov w21, w0
    ldr w28, [x20, #SE_ID]
    ldr w9, [x19, #EN_HURTTIME]         ; a blow that knocks back asks for it
    ldr w10, [x20, #SE_HURT]
    str w9, [x20, #SE_HURT]
    cmp w9, w10
    cset w9, gt
    str w9, [sp, #X_NEEDS]
    mov w0, w9
    bl happened
    mov x0, x19
    bl aboard
    ldr x9, [x20, #SE_RIDERS]
    cmp x1, x9
    b.eq 11f
    str x1, [x20, #SE_RIDERS]
    mov w2, w0
    mov w0, w21
    mov w1, w28
    bl seats
11: ADR x9, so_at
    ldr w9, [x9, #AT_LINK]
    ldr w10, [x20, #SE_LINK]
    cmp w9, w10
    b.eq 12f
    str w9, [x20, #SE_LINK]
    mov w0, w21
    bl link
12: bl is_new
    mov w22, w0
    ldr w9, [x19, #EN_TYPE]
    ADR x10, so_types
    ldr x10, [x10]
    add x10, x10, x9, lsl #6
    ldrh w10, [x10, #ET_INTERVAL]
    cbz w10, 1f                         ; never, unless something changes
    mov w9, #0xffff
    cmp w10, w9
    b.eq 1f
    ldr w9, [x20, #SE_TICK]
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbz w11, 2f
1:  ldr w9, [sp, #X_NEEDS]
    orr w9, w9, w22
    cbz w9, 8f
2:  ADR x9, so_at
    ldr s0, [x9, #AT_YAW]
    bl angle
    mov w25, w0
    ADR x9, so_at
    ldr s0, [x9, #AT_PITCH]
    bl angle
    mov w26, w0
    ldp w9, w10, [x20, #SE_YAW]
    cmp w9, w25
    ccmp w10, w26, #0, eq
    cset w27, ne                        ; turned
    ubfx w9, w24, #2, #1                ; TF_ARROW
    orr w27, w27, w9
    ADR x9, so_at
    ldr w9, [x9, #AT_ON]
    cbz w9, 21f
    mov w9, #1                          ; one who rides: how it is turned, no more
    str w9, [x20, #SE_RODE]
    bl keep_base
    cbz w27, 7f
    b 53f
21: ldr w9, [x20, #SE_DELAY]
    add w9, w9, #1
    str w9, [x20, #SE_DELAY]
    ; w23 what goes out: 0 nothing, 1 a step, 2 a step and a turn, 3 a turn, 4 all of it
    mov w23, #4
    cmp w9, #400
    b.hi 4f
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #1, #1               ; EF2_GROUND
    ldr w11, [x20, #SE_GROUND]
    cmp w10, w11
    b.ne 4f
    ldr w10, [x20, #SE_RODE]
    ADR x9, so_at
    ldr w9, [x9, #AT_EXACT]
    orr w9, w9, w10
    cbnz w9, 4f
    bl step                             ; -> w0 1 it fits, d3 how far
    tbnz w24, #2, 3f
    ADR x9, Lnear
    ldr d4, [x9]
    fcmp d3, d4
    b.ge 3f
    ldr w10, [x20, #SE_TICK]
    mov w11, #60
    udiv w12, w10, w11
    msub w10, w12, w11, w10
    cbz w10, 3f
    cmp w27, #0                         ; only a turn, or nothing
    mov w23, #3
    csel w23, w23, wzr, ne
    b 4f
3:  cbz w0, 4f
    add w23, w27, #1
4:  ; the motion comes first
    ldr w9, [sp, #X_NEEDS]
    cbnz w9, 41f
    tbnz w24, #1, 5f                    ; TF_NODELTA
41: ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL + 16]
    ldp d3, d4, [x20, #SE_VEL]
    ldr d5, [x20, #SE_VEL + 16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmadd d3, d4, d4, d3
    fmadd d3, d5, d5, d3
    ADR x9, Lmoved
    ldr d4, [x9]
    fcmp d3, d4
    b.gt 42f
    fcmp d3, #0.0
    b.le 5f
    movi d3, #0
    fcmp d0, d3
    fccmp d1, d3, #0, eq
    fccmp d2, d3, #0, eq
    b.ne 5f
42: stp d0, d1, [x20, #SE_VEL]
    str d2, [x20, #SE_VEL + 16]
    tbz w24, #7, 43f                    ; TF_POWER
    PKT C_BUNDLE_DELIMITER
    mov w0, w21
    bl to
43: PKT C_SET_ENTITY_MOTION
    VAR w28
    add x1, x20, #SE_VEL
    W lpvec3
    mov w0, w21
    bl to
    tbz w24, #7, 5f
    PKT C_PROJECTILE_POWER
    VAR w28
    ldr d0, [x19, #PJ_ACCEL]
    W f64
    mov w0, w21
    bl to
    PKT C_BUNDLE_DELIMITER
    mov w0, w21
    bl to
5:  cbz w23, 7f
    cmp w23, #3
    b.eq 53f
    b.hi 54f
    cmp w23, #2
    b.eq 51f
    PKT C_MOVE_ENTITY_POS
    b 52f
51: PKT C_MOVE_ENTITY_POS_ROT
52: VAR w28
    ldr w1, [x20, #SE_GROUND]           ; and no steps in between
    W varint
.irp k, 0, 4, 8
    ldr w1, [sp, #X_STEP + \k]
    W u16
.endr
    bl keep_base
    cmp w23, #2
    b.ne 6f
    b 55f
53: PKT C_MOVE_ENTITY_ROT
    VAR w28
    ldr w1, [x19, #EN_FLAGS]
    ubfx w1, w1, #1, #1                 ; EF2_GROUND
    W bool
55: mov w1, w25
    W u8
    mov w1, w26
    W u8
    stp w25, w26, [x20, #SE_YAW]
    b 6f
54: ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #1, #1
    str w9, [x20, #SE_GROUND]
    str wzr, [x20, #SE_DELAY]
    str wzr, [x20, #SE_RODE]
    stp w25, w26, [x20, #SE_YAW]
    bl keep_base
    PKT C_ENTITY_POSITION_SYNC
    VAR w28
    VAR #0                              ; PositionPath: a line
    ldr d0, [x20, #SE_BASE]
    W f64
    ldr d0, [x20, #SE_BASE + 8]
    bl standable
    W f64
    ldr d0, [x20, #SE_BASE + 16]
    W f64
    ADR x9, so_at
    ldr s0, [x9, #AT_YAW]
    W f32
    ADR x9, so_at
    ldr s0, [x9, #AT_PITCH]
    W f32
    bl head_yaw
    W f32
    ldr w1, [x20, #SE_GROUND]
    W bool
6:  mov w0, w21
    bl to
7:  cbz w22, 71f
    mov w0, #0
    bl told_data
    cbz w0, 71f
    mov w0, w21
    bl to
71: bl head_yaw
    bl angle
    ldr w9, [x20, #SE_HEAD]
    cmp w0, w9
    b.eq 8f
    str w0, [x20, #SE_HEAD]
    PKT C_ROTATE_HEAD
    VAR w28
    ldr w1, [x20, #SE_HEAD]
    W u8
    mov w0, w21
    bl to
8:  ldr w9, [x20, #SE_TICK]
    add w9, w9, #1
    str w9, [x20, #SE_TICK]
    bl geared
    mov w1, w0
    mov w0, w21
    bl gear
    LEAVE
; step(x19, x20, w24; x29 change's frame is not used: x16 = where X_STEP is) -> w0 1: SE_BASE to EN_POS fits in 4096ths, and
; is exact enough for an item that stopped at a block (full_precision_required); d3 the distance squared
step:
    mov x16, sp
    ADR x17, so_at
    movi d3, #0
    mov w0, #1
    mov w13, #0                         ; axes that moved
    mov w14, #0                         ; axes whose 4096th is not the place itself
    mov w15, #1
    fmov d6, #0.5
    mov x9, #0x40b0000000000000         ; 4096.0
    fmov d7, x9
.irp k, 0, 8, 16
    ldr d0, [x17, #AT_POS + \k]
    ldr d1, [x20, #SE_BASE + \k]
    fsub d2, d0, d1
    fmadd d3, d2, d2, d3
    fmul d4, d0, d7
    fmadd d5, d0, d7, d6                ; Math.round
    fmadd d1, d1, d7, d6
    frintm d5, d5
    fcvtzs x9, d5
    fcvtms x10, d1
    fcmp d5, d4
    csel w12, wzr, w15, eq
    orr w14, w14, w12
    subs x9, x9, x10
    csel w12, wzr, w15, eq
    orr w13, w13, w12
    cmp x9, w9, sxth
    csel w0, w0, wzr, eq
    str w9, [x16], #4
    lsl w15, w15, #1
.endr
    tbz w24, #5, 1f                     ; TF_ITEM
    ; stopped from below or above: an axis that moved is not exact. From the side: the other one is not
    ldr w9, [x19, #EN_FLAGS]
    and w10, w13, w14
    mov w11, #0b101
    tst w10, w11
    cset w10, ne
    tst w9, #EF2_VCOLLIDE
    csel w10, w10, wzr, ne
    ubfx w11, w13, #2, #1               ; z moved and x is not exact, or the other way round
    ubfx w12, w14, #2, #1
    and w11, w11, w14
    and w12, w12, w13
    orr w11, w11, w12
    and w11, w11, #1
    tst w9, #EF2_HCOLLIDE
    csel w11, w11, wzr, ne
    orr w10, w10, w11
    cmp w10, #0
    csel w0, w0, wzr, eq
1:  ret
