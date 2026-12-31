; What the potions of Oozing, Weaving, Wind Charging and Infestation do: slimes, cobwebs and a gust when their bearer dies,
; silverfish when it is hurt. Reference: horizon-client/src/game/items/potions.rs effects_on_death, player_infested,
; spawn_infested, and mobs.rs infested_silverfish. Main thread only. docs/PARITY-enchfx.md says who calls what.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

; as in explode.s
.set XB_TRIGGER, 3
.set XF_WIND, 128
.set XF_BLOCKLIKE, 2048
.set XF_BREEZE, 4096                    ; the breeze's sound
.set XF_MUTE, 8192                      ; no sound
.set XC_PLAYER, 32
.set XC_CAUSER, 40
.set XC_KNOCK, 72
.set XC_SPARE, 80
.set XC_SIZE, 96
.set XP_FLAGS, 36
.set XP_SIZE, 96
.set RSN_COMMAND, 8                     ; a plain spawn finalizes as a summoned one

; ids, looked up once
.set PQ_READY, 0
.set PQ_EFF, 4                          ; effects: oozing, weaving, wind_charged, infested
.set PQ_SLIME, 20                       ; entity types
.set PQ_FISH, 24
.set PQ_HURT, 28                        ; sound
.set PQ_WEB, 32                         ; block state
.set PQ_BYTES, 48
.zerofill __DATA,__bss,pq,PQ_BYTES,4
.set MAXNEAR, 1024
.zerofill __DATA,__bss,pq_near,MAXNEAR*8,3
; the player's: what they had when they died, a bit for each of the first three effects
.zerofill __DATA,__bss,pq_died,8,3

.section __DATA,__const
.p2align 3
.globl _potfx_seat                      ; docs/seat.txt
_potfx_seat:
    .quad pq_died, 8
    .quad 0

.section __TEXT,__const
pq_names:
    .asciz "minecraft:oozing"
    .asciz "minecraft:weaving"
    .asciz "minecraft:wind_charged"
    .asciz "minecraft:infested"

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _spawn_finalize_any, _cube_sized
.globl \f
.weak_definition \f
\f:
    ret
.endr
.text
.p2align 2

.macro FC reg, bits
    MOV32 w9, \bits
    fmov \reg, w9
.endm

; Lready() -> x9 pq. Keeps nothing else
Lready:
    ADR x9, pq
    ldr w10, [x9, #PQ_READY]
    cbz w10, 1f
    ret
1:  ENTER
    mov x19, x9
    ADR x20, pq_names
    mov w21, #0
2:  mov x0, x20
    bl _eff_find
    add x9, x19, #PQ_EFF
    str w0, [x9, w21, uxtw #2]
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    add w21, w21, #1
    cmp w21, #4
    b.lo 2b
    CSTR x0, "minecraft:slime"
    bl _ent_find
    str w0, [x19, #PQ_SLIME]
    CSTR x0, "minecraft:silverfish"
    bl _ent_find
    str w0, [x19, #PQ_FISH]
    CSTR x0, "minecraft:entity.silverfish.hurt"
    bl _snd_find
    str w0, [x19, #PQ_HURT]
    CSTR x0, "minecraft:cobweb"
    bl _st_find
    str w0, [x19, #PQ_WEB]
    mov w9, #1
    str w9, [x19, #PQ_READY]
    mov x9, x19
    LEAVE

; Lhas(x0 const EI*, w1 how many, x9 pq) -> w0 bit 0 oozing, 1 weaving, 2 wind_charged, 3 infested. Leaf
Lhas:
    mov w10, #0
1:  cbz w1, 3f
    ldr w11, [x0], #EI_SIZE
    sub w1, w1, #1
    mov w12, #0
    add x13, x9, #PQ_EFF
2:  ldr w14, [x13], #4
    mov w15, #1
    lsl w15, w15, w12
    cmp w14, w11
    csel w15, w15, wzr, eq
    orr w10, w10, w15
    add w12, w12, #1
    cmp w12, #4
    b.lo 2b
    b 1b
3:  mov w0, w10
    ret

; Lplbox(const PL*, x1 double box[6]) -> s0 its height. Leaf, clobbers w9, w10, d0-d7
Lplbox:
    FC s0, 0x3fe66666                   ; 1.8 high, 1.5 when sneaking, 0.6 lying
    fmov s1, #1.5
    FC s2, 0x3f19999a
    ldr w10, [x0, #PL_FLAGS]
    tst w10, #PF_SNEAK
    fcsel s0, s1, s0, ne
    tst w10, #PF_LOW
    fcsel s0, s2, s0, ne
    fcvt d2, s2                         ; f64::from(width) / 2.0
    fmov d3, #0.5
    fmul d2, d2, d3
    fcvt d1, s0
    ldp d3, d4, [x0, #PL_POS]
    ldr d5, [x0, #PL_POS+16]
    fsub d6, d3, d2
    stp d6, d4, [x1]
    fsub d6, d5, d2
    fadd d7, d3, d2
    stp d6, d7, [x1, #16]
    fadd d6, d4, d1
    fadd d7, d5, d2
    stp d6, d7, [x1, #32]
    ret

; Lspawn(LVL*, w1 type, d0-d2) -> EN* or 0: a mob where it is told, with its yaw from the level's random. spawn_mob, Plain
Lspawn:
    ENTER
    mov x19, x0
    mov w20, w1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    add x0, x19, #LVL_RNG
    bl _lr_float
    FC s1, 0x43b40000                   ; 360
    fmul s11, s0, s1
    mov x0, x19
    mov w1, w20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_spawn
    mov x21, x0
    cbz x0, 9f
    str s11, [x0, #EN_YAW]
    str s11, [x0, #EN_PYAW]
    stp s11, s11, [x0, #EN_HEADYAW]
    stp s11, s11, [x0, #EN_PHEADYAW]
    mov x1, x19
    mov w2, #RSN_COMMAND
    mov x3, #0
    bl _spawn_finalize_any
9:  mov x0, x21
    LEAVE

; Lgone(LVL*, EN* or 0 the player, LR* its random, const double box[6], w4 Lhas, x5 PL* or 0). effects_on_death
.set GN_NEAR, 0                         ; f64[6]
.set GN_WEBS, 48                        ; i32[3][3]
.set GN_XC, 96
.set GN_XP, GN_XC+XC_SIZE
.set GN_SIZE, GN_XP+XP_SIZE
Lgone:
    ENTER GN_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov w23, w4
    mov x24, x5
    ldp d0, d9, [x22]                   ; bottom_center: feet in d8, d9, d10, half the height up in d11
    ldp d2, d3, [x22, #16]
    ldp d4, d5, [x22, #32]
    fmov d6, #0.5
    fsub d7, d3, d0
    fmul d7, d6, d7
    fadd d8, d0, d7
    fsub d7, d5, d2
    fmul d7, d6, d7
    fadd d10, d2, d7
    fsub d7, d4, d9
    fmul d7, d7, d6
    fadd d11, d9, d7
    bl Lready
    mov x25, x9
; ---- two slimes, fewer when those close by already fill the cramming limit
    tbz w23, #0, 5f
    mov w26, #2
    ADR x9, _ent_g
    ldr w27, [x9, #G_CRAMMING]
    cmp w27, #1
    b.lt 3f
    fmov d6, #2.0
    ldp d0, d1, [x22]
    ldp d2, d3, [x22, #16]
    ldp d4, d5, [x22, #32]
    fsub d0, d0, d6
    fsub d1, d1, d6
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    stp d0, d1, [sp, #GN_NEAR]
    stp d2, d3, [sp, #GN_NEAR+16]
    stp d4, d5, [sp, #GN_NEAR+32]
    mov x0, x19
    add x1, sp, #GN_NEAR
    ADR x2, pq_near
    mov w3, #MAXNEAR
    bl _ent_in_box
    ADR x9, pq_near
    ldr w10, [x25, #PQ_SLIME]
    mov w11, #0
1:  cbz w0, 2f
    ldr x12, [x9], #8
    sub w0, w0, #1
    cmp x12, x20
    b.eq 1b
    ldp w13, w14, [x12, #EN_ID]         ; and EN_TYPE
    cmp w14, w10
    b.ne 1b
    ldr w13, [x12, #EN_FLAGS]
    tst w13, #EF2_REMOVED
    cinc w11, w11, eq
    b 1b
2:  cmp w11, w27
    csel w11, w11, w27, lt
    sub w9, w27, w11
    cmp w9, w26
    csel w26, w9, w26, lt
3:  cmp w26, #0
    b.le 5f
4:  mov x0, x19
    ldr w1, [x25, #PQ_SLIME]
    fmov d0, d8
    fmov d1, #0.5
    fadd d1, d9, d1
    fmov d2, d10
    bl Lspawn
    cbz x0, 41f
    mov w1, #2
    bl _cube_sized
41: subs w26, w26, #1
    b.ne 4b
; ---- two or three cobwebs in free places with a floor, among 15 places within a block. A mob needs mob griefing for it
5:  tbz w23, #1, 7f
    cbz x20, 51f
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, 7f
51: mov x0, x21
    mov w1, #2
    bl _lr_bound
    add w26, w0, #2                     ; wanted
    mov w27, #0                         ; chosen
    mov w28, #15
52: fcvtms w9, d8
    fcvtms w10, d9
    fcvtms w11, d10
    add x12, sp, #GN_WEBS
    add w13, w27, w27, lsl #1
    add x12, x12, w13, uxtw #2          ; the next free row
    sub w9, w9, #1
    sub w10, w10, #1
    sub w11, w11, #1
    stp w9, w10, [x12]
    str w11, [x12, #8]
    mov x22, x12                        ; the box is not needed any more
.irp k, 0, 4, 8
    mov x0, x21
    mov w1, #3
    bl _lr_bound
    ldr w9, [x22, #\k]
    add w9, w9, w0
    str w9, [x22, #\k]
.endr
    mov w9, #0
    add x10, sp, #GN_WEBS
    ldp w11, w12, [x22]
    ldr w13, [x22, #8]
53: cmp w9, w27
    b.hs 54f
    ldp w14, w15, [x10]
    ldr w16, [x10, #8]
    add x10, x10, #12
    add w9, w9, #1
    cmp w14, w11
    ccmp w15, w12, #0, eq
    ccmp w16, w13, #0, eq
    b.ne 53b
    b 55f
54: mov x0, x19
    ldp w1, w2, [x22]
    ldr w3, [x22, #8]
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_REPLACEABLE
    b.eq 55f
    mov x0, x19
    ldp w1, w2, [x22]
    ldr w3, [x22, #8]
    sub w2, w2, #1
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_STURDY]
    tbz w9, #FACE_UP, 55f
    add w27, w27, #1
    cmp w27, w26
    b.hs 56f
55: subs w28, w28, #1
    b.ne 52b
56: add x22, sp, #GN_WEBS
57: cbz w27, 7f
    mov x0, x19
    ldp w1, w2, [x22]
    ldr w3, [x22, #8]
    ldr w4, [x25, #PQ_WEB]
    mov w5, #UPD_ALL
    bl _lvl_set
    tbnz w0, #31, 58f
    mov x0, x19
    mov w1, #3018
    ldp w2, w3, [x22]
    ldr w4, [x22, #8]
    mov w5, #0
    bl _lvl_event
58: add x22, x22, #12
    sub w27, w27, #1
    b 57b
; ---- a gust from the middle, radius 3 to 5
7:  tbz w23, #2, 9f
    mov x0, x21
    bl _lr_float
    fmov s1, #2.0
    fmul s0, s0, s1
    fmov s1, #3.0
    fadd s12, s1, s0
    ADR x9, _xpl_cb
    ldr x9, [x9]
    add x10, sp, #GN_XC
    movi v0.16b, #0
.irp k, 0, 32, 64
    stp q0, q0, [x10, #\k]
.endr
    cbz x9, 71f
.irp k, 0, 32, 64
    ldp q0, q1, [x9, #\k]
    stp q0, q1, [x10, #\k]
.endr
71: fmov s0, #1.0
    str s0, [x10, #XC_KNOCK]
    mov w1, #(XB_TRIGGER | XF_WIND)
    orr w1, w1, #XF_BLOCKLIKE
    orr w1, w1, #XF_BREEZE
    cbz x20, 72f
    ADR x9, pf_spare
    str x9, [x10, #XC_SPARE]
    str xzr, [x10, #XC_CAUSER]
    ldr w9, [x20, #E_PF]
    tst w9, #32768                      ; PF_SILENT
    orr w9, w1, #XF_MUTE
    csel w1, w9, w1, ne
    b 74f
72: str xzr, [x10, #XC_SPARE]
    mov x9, #1
    str x9, [x10, #XC_CAUSER]
    ldr x9, [x10, #XC_PLAYER]           ; the dead player set it off: it leaves them alone
    cbz x9, 74f
    add x11, sp, #GN_XP
.irp k, 0, 32, 64
    ldp q0, q1, [x9, #\k]
    stp q0, q1, [x11, #\k]
.endr
    ldr w9, [x11, #XP_FLAGS]
    orr w9, w9, #4
    str w9, [x11, #XP_FLAGS]
    str x11, [x10, #XC_PLAYER]
74: mov x0, x19
    mov x2, x20
    mov x3, x10
    fmov d0, d8
    fmov d1, d11
    fmov d2, d10
    fmov s3, s12
    bl _explode
9:  LEAVE

; pf_spare(ctx, EN*) -> w0 1: boats and minecarts ignore what a mob set off while mob griefing is off
pf_spare:
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, 1f
    mov w0, #0
    ret
1:  ENTER
    ldr w1, [x1, #EN_TYPE]
    CSTR x0, "minecraft:entity_type"
    bl _reg_name
    mov x19, x0
    cbz x0, 8f
.irp s, "_boat", "_raft", "minecart"
    mov x0, x19
    CSTR x1, \s
    bl _strstr
    cbnz x0, 7f
.endr
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE

; _potfx_mob_gone(EN*): a mob that died is about to leave the level, 20 ticks later
FN _potfx_mob_gone
    ldr w1, [x0, #E_NEFF]
    cbz w1, 9f
    ldr x9, [x0, #EN_LEVEL]
    cbz x9, 9f
    ldr w9, [x9, #LVL_AUTH]
    cbz w9, 9f
    ENTER 48
    mov x19, x0
    bl Lready
    add x0, x19, #E_EFF
    ldr w1, [x19, #E_NEFF]
    bl Lhas
    ands w20, w0, #7
    b.eq 1f
    mov x0, x19
    mov x1, sp
    bl _ent_box
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x19
    add x2, x19, #EN_RNG
    mov x3, sp
    mov w4, w20
    mov x5, #0
    bl Lgone
1:  LEAVE
9:  ret

; _potfx_player_died(const VT*): the player dies: remembers their effects, which end now
FN _potfx_player_died
    ENTER
    mov x19, x0
    bl Lready
    add x0, x19, #VT_EFF
    ldr w1, [x19, #VT_NEFF]
    bl Lhas
    and w0, w0, #7
    ADR x9, pq_died
    str w0, [x9]
    LEAVE

; _potfx_player_gone(PL*, LVL*): once a tick while the player is dead. Horizon does it in the tick after the blow
FN _potfx_player_gone
    ADR x9, pq_died
    ldr w4, [x9]
    cbz w4, 9f
    str wzr, [x9]
    cbz x1, 9f
    ldr w9, [x1, #LVL_AUTH]
    cbz w9, 9f
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov w21, w4
    mov x1, sp
    bl Lplbox
    mov x0, x20
    mov x1, #0
    add x2, x20, #LVL_RNG
    mov x3, sp
    mov w4, w21
    mov x5, x19
    bl Lgone
    LEAVE
9:  ret

; _potfx_player_back(): the player lives. What they died with is forgotten. Leaf
FN _potfx_player_back
    ADR x9, pq_died
    str wzr, [x9]
    ret

; _potfx_mob_hurt(EN*): the end of a blow that counted. LivingEntity.hurtServer, onMobHurt
FN _potfx_mob_hurt
    ldr w1, [x0, #E_NEFF]
    cbz w1, 9f
    ldr x9, [x0, #EN_LEVEL]
    cbz x9, 9f
    ldr w9, [x9, #LVL_AUTH]
    cbz w9, 9f
    ENTER 32
    mov x19, x0
    bl Lready
    add x0, x19, #E_EFF
    ldr w1, [x19, #E_NEFF]
    bl Lhas
    tbz w0, #3, 1f
    mov x0, sp
    ldr s0, [x19, #EN_PPITCH]           ; getViewVector: as it looked a tick ago
    ldr s1, [x19, #EN_PHEADYAW]
    bl Lview
    ldr x0, [x19, #EN_LEVEL]
    add x1, x19, #EN_RNG
    mov x2, sp
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #EN_HEIGHT]
    bl Linfested
1:  LEAVE
9:  ret

; _potfx_player_hurt(const VT*, PL*, LVL*): the player took a blow that was not blocked whole, before what dying ends
FN _potfx_player_hurt
    ldr w9, [x0, #VT_NEFF]
    cbz w9, 9f
    cbz x1, 9f
    cbz x2, 9f
    ldr w9, [x2, #LVL_AUTH]
    cbz w9, 9f
    ENTER 80
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl Lready
    add x0, x19, #VT_EFF
    ldr w1, [x19, #VT_NEFF]
    bl Lhas
    tbz w0, #3, 1f
    mov x0, sp
    ldr s0, [x20, #PL_PITCH]
    ldr s1, [x20, #PL_YAW]
    bl Lview
    mov x0, x20
    add x1, sp, #32
    bl Lplbox
    fmov s3, s0
    mov x0, x21
    add x1, x21, #LVL_RNG
    mov x2, sp
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    bl Linfested
1:  LEAVE
9:  ret

; Linfested(LVL*, LR*, const double look[3], d0-d2 feet, s3 height): once in ten times one or two silverfish leap out where the
; bearer looks, a quarter turn to each side at most. All of the bearer's draws come before the first silverfish
Linfested:
    ENTER 48
    mov x19, x0
    fmov d8, d0
    fcvt d3, s3
    fmov d4, #0.5
    fmul d3, d3, d4
    fadd d9, d1, d3
    fmov d10, d2
    mov x0, x1
    mov x1, x2
    mov x2, sp
    bl _potfx_leaps
    mov w22, w0
    cbz w0, 9f
    mov x24, sp
    bl Lready
    mov x25, x9
2:  mov x0, x19
    ldr w1, [x25, #PQ_FISH]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lspawn
    cbz x0, 3f
    ldp d0, d1, [x24]
    ldr d2, [x24, #16]
    stp d0, d1, [x0, #EN_VEL]
    str d2, [x0, #EN_VEL+16]
3:  mov x0, x19
    ldr w1, [x25, #PQ_HURT]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
    add x24, x24, #24
    subs w22, w22, #1
    b.ne 2b
9:  LEAVE

; _potfx_leaps(LR*, const double look[3], double out[2][3]) -> w0 how many silverfish, 0 to 2, and how each of them leaps
FN _potfx_leaps
    ENTER
    mov x20, x0
    mov x21, x1
    mov x25, x2
    mov w22, #0
    mov x0, x20
    bl _lr_float
    FC s1, 0x3dcccccd                   ; 0.1
    fcmp s0, s1
    b.gt 9f
    mov x0, x20
    mov w1, #2
    bl _lr_bound
    add w22, w0, #1
    mov w23, #0
    mov x24, x25
1:  mov x0, x20
    bl _lr_float
    FC s1, 0x40490fdb                   ; PI
    fmul s0, s0, s1
    FC s1, 0x3fc90fdb                   ; PI / 2
    fsub s11, s0, s1
    fcvt d0, s11
    bl _sin
    fcvt s0, d0                         ; the sine
    fmov s1, #1.0                       ; cos_from_sin
    fmul s2, s0, s0
    fsub s2, s1, s2
    fsqrt s1, s2
    FC s2, 0x3fc90fdb
    fadd s2, s11, s2
    FC s3, 0x40c90fdb                   ; 2 PI
    fdiv s4, s2, s3
    fcvtzs w9, s4
    scvtf s4, w9
    fmul s4, s4, s3
    fsub s2, s2, s4
    fadd s4, s2, s3
    fcmp s2, #0.0
    fcsel s2, s4, s2, mi
    FC s3, 0x40490fdb
    fcmp s2, s3
    fneg s4, s1
    fcsel s1, s4, s1, ge
    FC s5, 0x3e99999a                   ; 0.3
    ldp d2, d3, [x21]
    ldr d4, [x21, #16]
    fcvt s2, d2
    fcvt s3, d3
    fcvt s4, d4
    fmul s2, s2, s5
    fmul s3, s3, s5
    fmov s6, #1.5
    fmul s3, s3, s6
    fmul s4, s4, s5
    fmul s5, s2, s1                     ; x cos + z sin
    fmul s6, s4, s0
    fadd s5, s5, s6
    fneg s2, s2                         ; -x sin + z cos
    fmul s2, s2, s0
    fmul s4, s4, s1
    fadd s4, s2, s4
    fcvt d5, s5
    fcvt d3, s3
    fcvt d4, s4
    stp d5, d3, [x24]
    str d4, [x24, #16]
    add x24, x24, #24
    add w23, w23, #1
    cmp w23, w22
    b.lo 1b
    mov w0, w22
    LEAVE
9:  mov w0, #0
    LEAVE

; Lview(double out[3], s0 pitch, s1 yaw): view_direction.rs view_vector
Lview:
    ENTER
    mov x19, x0
    FC s2, 0x3c8efa35                   ; PI / 180
    fmul s0, s0, s2
    fneg s1, s1
    fmul s1, s1, s2
    fcvt d8, s0
    fcvt d9, s1
    fmov d0, d9
    bl _jm_cos
    fmov s10, s0
    fmov d0, d9
    bl _jm_sin
    fmov s11, s0
    fmov d0, d8
    bl _jm_cos
    fmul s11, s11, s0
    fmul s10, s10, s0
    fmov d0, d8
    bl _jm_sin
    fneg s0, s0
    fcvt d1, s11
    fcvt d0, s0
    fcvt d2, s10
    stp d1, d0, [x19]
    str d2, [x19, #16]
    LEAVE

