; The cat and its sleeping owner: it comes to the foot of the bed, lies down there, and may leave a gift in the morning.
; Everything else about cats is passive.s's, whose goal list names _gl_cat_relax. Ported from CatRelaxOnOwner and
; give_morning_gift of reference/horizon/crates/horizon-client/src/mobs/tame.rs and random_teleport of mobs/living.rs.
; Horizon also refuses a place where a boat stands (noCollision); here only blocks are in the way.
;
;   _land_hop(EN*, cstr block tag it avoids, d0 x, d1 y, d2 z) -> w0 1 when it stands there now
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"

.set P_BITS, EN_DATA0+8         ; as in passive.s: u32 PB_*, the owner's UUID, the cat's two poses
.set PB_TAME, 2
.set PB_SIT, 4
.set PB_SITPOSE, 8
.set PB_OWNED, 64
.set U_LYING, EN_EXTRA+40
.set U_RELAX, EN_EXTRA+44

.set CR_AT, 0                   ; the goal's state: i32[3] the foot of the bed
.set CR_TICKS, 12               ; u32 goal ticks beside the owner
.set MANYCATS, 64

.comm _bg_sleeping, 4, 2        ; blkgame.s
.comm _bg_sleep_timer, 4, 2

.text
.p2align 2
GOALDEF _gl_cat_relax, 0, Lcr_use, Lcr_cont, Lcr_start, Lcr_stop, Lcr_tick

; mine(EN*) -> w0 1: the local player owns it. Leaf
Lmine:
    ldr w9, [x0, #P_BITS]
    tbz w9, #6, 8f                      ; PB_OWNED
    LLDP x9, x10, x0, LX_U1
    ADR x11, _passive_player_uuid
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    ret
8:  mov w0, #0
    ret

; asleep(EN*) -> w0 1: it is tame, not told to sit, and its owner sleeps in its level. Leaf
Lasleep:
    LDG w9, _bg_sleeping
    cbz w9, 8b
    ldr w9, [x0, #P_BITS]
    and w9, w9, #(PB_TAME | PB_SIT)
    cmp w9, #PB_TAME
    b.ne 8b
    ADR x9, _ai_player
    ldr x9, [x9, #PV_LEVEL]
    ldr x10, [x0, #EN_LEVEL]
    cmp x9, x10
    b.ne 8b
    b Lmine

; far(EN*) -> d0: the square of its distance to the player. Leaf
Lfar:
    ADR x9, _ai_player+PV_POS
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; occupied(x19 EN*, x21 state) -> w0 1: another cat lies within two blocks of the place
Loccupied:
    ENTER 48 + 8*MANYCATS
    ldp w9, w10, [x21, #CR_AT]
    ldr w11, [x21, #CR_AT+8]
    .irp r, w9, w10, w11
    sub \r, \r, #2
    .endr
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d6, #5.0
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #MANYCATS
    bl _ent_in_box
    ldr w10, [x19, #EN_TYPE]
    add x11, sp, #48
1:  subs w0, w0, #1
    b.mi 8f
    ldr x9, [x11], #8
    cmp x9, x19
    b.eq 1b
    ldr w12, [x9, #EN_TYPE]
    cmp w12, w10
    b.ne 1b
    ldr w12, [x9, #U_LYING]
    cbz w12, 1b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

Lcr_use:
    LDG w9, _bg_sleeping                ; the usual answer costs nothing
    cbnz w9, 1f
    mov w0, #0
    ret
1:  LBEGIN
    bl Lasleep
    cbz w0, 9f
    mov x0, x19
    bl Lfar
    MOV64 x9, 0x4059000000000000        ; 100
    fmov d1, x9
    fcmp d0, d1
    b.gt 8f
    ADR x9, _ai_player+PV_POS
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fcvtms w22, d0
    fcvtms w23, d1
    fcvtms w24, d2
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _lvl_get
    mov w25, w0
    CSTR x1, "minecraft:cats_can_lie_on"
    bl Lis
    cbz w0, 9f
    mov w0, w25                         ; the foot lies against where the bed faces
    CSTR x1, "facing"
    bl _st_get_str
    cbz x0, 2f
    ldrb w9, [x0]
    cmp w9, #'n'
    cinc w24, w24, eq
    cmp w9, #'s'
    cset w10, eq
    sub w24, w24, w10
    cmp w9, #'w'
    cinc w22, w22, eq
    cmp w9, #'e'
    cset w10, eq
    sub w22, w22, w10
    cmp w9, #'d'
    cinc w23, w23, eq
    cmp w9, #'u'
    cset w10, eq
    sub w23, w23, w10
2:  stp w22, w23, [x21, #CR_AT]
    str w24, [x21, #CR_AT+8]
    bl Loccupied
    eor w0, w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

Lcr_cont:
    LBEGIN
    bl Lasleep
    cbz w0, 9f
    bl Loccupied
    eor w0, w0, #1
9:  LEAVE

Lcr_start:
; go(EN*, -, state): up from sitting and on to the place
Lgo:
    ldr w9, [x0, #P_BITS]
    and w9, w9, #~PB_SITPOSE
    str w9, [x0, #P_BITS]
    ldp w9, w10, [x2, #CR_AT]
    ldr w11, [x2, #CR_AT+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    MOV64 x9, 0x3ff199999999999a        ; 1.1
    fmov d3, x9
    b _nav_move_to

Lcr_tick:
    LBEGIN
    bl Lgo
    mov x0, x19
    bl Lfar
    fmov d1, #2.5
    fcmp d0, d1
    b.mi 1f
    str wzr, [x19, #U_LYING]
    b 9f
1:  ldr w9, [x21, #CR_TICKS]
    add w9, w9, #1
    str w9, [x21, #CR_TICKS]
    cmp w9, #8                          ; 16 ticks
    b.le 2f
    mov w9, #1
    str w9, [x19, #U_LYING]
    str wzr, [x19, #U_RELAX]
    b 9f
2:  ADR x9, _ai_player
    ldr d0, [x9, #PV_POS]
    ldr d1, [x9, #PV_EYEY]
    ldr d2, [x9, #PV_POS+16]
    MOV32 w10, 0x42340000               ; 45
    fmov s3, w10
    fmov s4, w10
    mov x0, x19
    bl _ai_look_speed
    mov w9, #1
    str w9, [x19, #U_RELAX]
9:  LEAVE

Lcr_stop:
    LBEGIN
    str wzr, [x19, #U_LYING]
    bl Lmine
    cbz w0, 8f
    LDG w9, _bg_sleep_timer             ; slept through
    cmp w9, #100
    b.lt 8f
    add x0, x19, #EN_RNG
    bl _lr_float
    ldr x9, [x19, #EN_LEVEL]            ; cat_waking_up_gift_chance of the day timeline: around sunrise
    ldr w10, [x9, #LVL_DIM]
    cbnz w10, 8f
    ldr x9, [x9, #LVL_DAYTIME]
    mov w10, #24000
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cmp x9, #0
    add x11, x9, x10
    csel x9, x11, x9, lt
    mov w10, #23667
    cmp x9, x10
    b.ge 6f
    cmp x9, #362
    b.ge 8f
6:  MOV32 w9, 0x3f333333                ; 0.7
    fmov s1, w9
    fcmp s0, s1
    b.pl 8f
    mov x0, x19
    bl Lgift
8:  str wzr, [x21, #CR_TICKS]
    str wzr, [x19, #U_RELAX]
    mov x0, x19
    bl _nav_stop
    LEAVE

; gift(EN*): giveMorningGift: a hop to within five blocks of itself, or of who holds its lead, and the gift before its feet
Lgift:
    ENTER
    mov x19, x0
    add x20, x0, #EN_POS
    bl _lead_on
    sub w9, w0, #1
    cmp w9, #2
    b.hi 2f
    cbnz w9, 1f
    ADR x20, _ai_player+PV_POS
    b 2f
1:  mov w0, w1
    bl _ent_by_id
    add x9, x0, #EN_POS
    cmp x0, #0
    csel x20, x9, x20, ne
2:  .irp n, 0, 1, 2
    add x0, x19, #EN_RNG
    .if \n == 1
    mov w1, #5
    .else
    mov w1, #11
    .endif
    bl _lr_bound
    ldr d0, [x20, #8*\n]
    fcvtms w9, d0
    add w9, w9, w0
    .if \n == 1
    sub w9, w9, #2
    .else
    sub w9, w9, #5
    .endif
    scvtf d1\n, w9
    .endr
    mov x0, x19
    CSTR x1, "minecraft:cat_does_not_teleport_to"
    fmov d0, d10
    fmov d1, d11
    fmov d2, d12
    bl _land_hop
    ldr s0, [x19, #EN_BODYYAW]
    MOV32 w9, 0x3c8efa35                ; pi / 180
    fmov s1, w9
    fmul s0, s0, s1
    fcvt d8, s0
    fmov d0, d8
    bl _jm_sin
    fcvt d9, s0
    fmov d0, d8
    bl _jm_cos
    fcvt d2, s0
    ldp d0, d1, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    frintm d0, d0
    frintm d1, d1
    frintm d3, d3
    fsub d0, d0, d9
    fadd d2, d3, d2
    mov x0, x19
    CSTR x1, "minecraft:gameplay/cat_morning_gift"
    bl _land_gift_at
    LEAVE

; is(w0 state, cstr block tag) -> w0
Lis:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    str w9, [sp, #24]
    mov w0, #0
    ldr x1, [sp, #16]
    bl _tag_find
    ldr w1, [sp, #24]
    ldp x29, x30, [sp], #32
    b _tag_has

; _land_hop: LivingEntity.randomTeleport without particles: kept inside the world border, then down to a block of
; entities_can_teleport_to. It keeps its motion
FN _land_hop
    ENTER 64
    mov x19, x0
    mov x28, x1
    ldr x20, [x0, #EN_LEVEL]
    fmov d9, d1
    ADR x9, _port_border
    ldp d4, d5, [x9]
    ldp d6, d7, [x9, #16]
    MOV32 w10, 0x3727c5ac               ; 1.0E-5F
    fmov s3, w10
    fcvt d3, s3
    fsub d6, d6, d3
    fsub d7, d7, d3
    fmin d8, d0, d6
    fcmp d0, d4
    fcsel d8, d4, d8, mi
    fmin d10, d2, d7
    fcmp d2, d5
    fcsel d10, d5, d10, mi
    fcvtms w21, d8
    fcvtms w22, d9
    fcvtms w23, d10
    mov x0, x20
    mov w1, w21
    mov w2, w23
    bl _lvl_loaded
    cbz w0, 9f
1:  ldr w9, [x20, #LVL_MINY]
    cmp w22, w9
    b.le 8f
    sub w22, w22, #1
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    mov w24, w0
    CSTR x1, "minecraft:entities_can_teleport_to"
    bl Lis
    cbnz w0, 2f
    fmov d0, #1.0
    fsub d9, d9, d0
    b 1b
2:  mov w0, w24
    mov x1, x28
    bl Lis
    cbnz w0, 8f
    ldp s0, s1, [x19, #EN_WIDTH]
    fcvt d0, s0
    fmov d2, #0.5
    fmul d0, d0, d2
    fcvt d1, s1
    fsub d3, d8, d0
    fsub d4, d10, d0
    fadd d5, d8, d0
    fadd d6, d9, d1
    fadd d7, d10, d0
    stp d3, d9, [sp]
    stp d4, d5, [sp, #16]
    stp d6, d7, [sp, #32]
    fcvtms w21, d3                      ; the cells it would stand in, ends included
    fcvtms w9, d9
    fcvtms w10, d4
    stp w9, w10, [sp, #48]
    fcvtms w22, d5
    fcvtms w23, d6
    fcvtms w24, d7
    mov x0, x20
    mov x1, sp
    mov x2, #0
    mov w3, #1
    mov x4, #0
    bl _ent_boxes
    cbnz w0, 8f
3:  ldr w25, [sp, #48]
4:  ldr w26, [sp, #52]
5:  mov x0, x20                         ; no fluid and nothing it avoids in them
    mov w1, w21
    mov w2, w25
    mov w3, w26
    bl _lvl_get
    mov w27, w0
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cbnz w9, 8f
    mov w0, w27
    mov x1, x28
    bl Lis
    cbnz w0, 8f
    add w26, w26, #1
    cmp w26, w24
    b.le 5b
    add w25, w25, #1
    cmp w25, w23
    b.le 4b
    add w21, w21, #1
    cmp w21, w22
    b.le 3b
    stp d8, d9, [x19, #EN_POS]
    str d10, [x19, #EN_POS+16]
    stp d8, d9, [x19, #EN_PREV]
    str d10, [x19, #EN_PREV+16]
    mov x0, x19
    bl _ent_moved
    mov x0, x19
    bl _nav_stop
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
