; Stand-ins for what passive.s calls, until the real modules are linked: entities without physics, an
; AI record without a brain, and sounds that are remembered. The level is test/stub_level.s.
;   _stub_seed     i64, the seed of the next entity's own random (then + 1)
;   _stub_drops    u32 count, u32 drops to reject, then at +16 per successful drop: EN*
;   _stub_sounds   u32 count, then at +16 per sound: i32 id, f32 volume, f32 pitch, 0 (the last 64)
.set AI_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
; The level's own _lvl_sound only counts. Ours records, so the included one gets another name.
.purgem FN
.macro FN name
    .text
    .p2align 2
.ifc \name,_lvl_sound
_stub_lvl_sound:
.else
    .globl \name
\name:
.endif
.endm
.include "../../test/stub_level.s"
.purgem FN
.macro FN name
    .text
    .p2align 2
    .globl \name
\name:
.endm

.set LG_VOICE, 128              ; i32 hurt sound of the last _ent_living_hurt
.set LG_DAMAGES, 132            ; u32
.set LG_ADDED, 136              ; u32 _ai_goal_add calls
.set LG_SPEED, 140              ; f32 of the last _ai_set_speed
.set LG_STEPS, 144              ; u32 _ai_step calls
.set LG_NAVSTART, 148           ; u32
.set LG_WANT, 160               ; f64[3], f64 speed of the last _ai_want
.set LG_LAND, 192               ; f64[3] what _ai_rand_land answers, u32 whether it finds one

.set POOLREC, 1024              ; entity.s keeps fields of its own behind EN_SIZE
.zerofill __DATA,__bss,Lpool,POOLREC*64,4
.zerofill __DATA,__bss,Lai,AI_SIZE*64,4
.zerofill __DATA,__bss,_stub_drops,16+64*8,4
.zerofill __DATA,__bss,_stub_sounds,16+64*16,4
.zerofill __DATA,__bss,_stub_seed,8,3
.zerofill __DATA,__bss,_stub_used,8,3
.zerofill __DATA,__bss,_stub_registered,8,3
.zerofill __DATA,__bss,_stub_hits,8,3
.globl _stub_drops, _stub_sounds, _stub_seed, _stub_used, _stub_registered, _stub_hits

; _stub_clear(): no entities, drops or sounds
FN _stub_clear
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _stub_used
    str xzr, [x9]
    ADR x9, _stub_drops
    str xzr, [x9]
    ADR x9, _stub_sounds
    str xzr, [x9]
    bl _stub_reset
    ldp x29, x30, [sp], #16
    ret

FN _lvl_sound
    ADR x9, _stub_sounds
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    and w10, w10, #63
    add x9, x9, w10, uxtw #4
    str w1, [x9, #16]
    stp s3, s4, [x9, #20]
    ret

.ifndef REAL_ENTITY
FN _ent_register
    ADR x9, _stub_registered
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret

.endif
; _ent_spawn(LVL*, w1 type, d0, d1, d2) -> EN*: size and health from the pack, random from _stub_seed
.ifndef REAL_ENTITY
FN _ent_spawn
    ENTER
    mov x19, x0
    mov w20, w1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ADR x9, _stub_used
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    and w10, w10, #63
    ADR x21, Lpool
    mov w9, #POOLREC
    umaddl x21, w10, w9, x21
    mov w22, w11
    mov x0, x21
    mov x1, #POOLREC
    bl _bzero
    mov w9, #EF2_ALIVE
    stp w22, w20, [x21, #EN_ID]
    str w9, [x21, #EN_FLAGS]
    str x19, [x21, #EN_LEVEL]
    stp d8, d9, [x21, #EN_POS]
    str d10, [x21, #EN_POS+16]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    mov w9, #ET_SIZE
    umaddl x9, w20, w9, x0
    ldp s0, s1, [x9, #ET_WIDTH]
    stp s0, s1, [x21, #EN_WIDTH]
    ldr s0, [x9, #ET_HEALTH]
    stp s0, s0, [x21, #EN_HEALTH]
    ADR x9, _stub_seed
    ldr x1, [x9]
    add x10, x1, #1
    str x10, [x9]
    add x0, x21, #EN_RNG
    bl _lr_seed
    mov x0, x21
    LEAVE

.endif
; _ent_drop(LVL*, const SK*, d0, d1, d2) -> EN*
.ifndef REAL_ENTITY
FN _ent_drop
    ADR x9, _stub_drops
    ldr w10, [x9, #4]
    cbz w10, 1f
    sub w10, w10, #1
    str w10, [x9, #4]
    mov x0, #0
    ret
1:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    mov w1, #0
    bl _ent_spawn
    ldr x1, [sp, #16]
    ldp q0, q1, [x1]
    stp q0, q1, [x0, #EN_STACK]
    ADR x9, _stub_drops
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    and w10, w10, #63
    add x9, x9, w10, uxtw #3
    str x0, [x9, #16]
    ldp x29, x30, [sp], #32
    ret

.endif
.ifndef REAL_ENTITY
FN _ent_set_size
    stp s0, s1, [x0, #EN_WIDTH]
    ret
.endif
; _ent_living_tick(EN*, fn or 0): ages it and calls what takes the place of _ai_step
.ifndef REAL_ENTITY
.comm _ent_ambient_fn,8,3
FN _ent_living_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w9, [x0, #EN_AGE]
    add w9, w9, #1
    str w9, [x0, #EN_AGE]
    str x1, [sp, #24]
    adrp x9, _ent_ambient_fn@PAGE       ; the idle sound's draw comes after the ageing, as in entity.s
    add x9, x9, _ent_ambient_fn@PAGEOFF
    ldr x10, [x9]
    str xzr, [x9]
    cbz x10, 9f
    blr x10
9:  ldp x0, x1, [sp, #16]
    adrp x9, _ai_step@PAGE
    add x9, x9, _ai_step@PAGEOFF
    cmp x1, #0
    csel x1, x9, x1, eq
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    blr x1
1:  ldr x0, [sp, #16]
    ldr w9, [x0, #E_JDELAY]
    subs w9, w9, #1
    b.lt 2f
    str w9, [x0, #E_JDELAY]
2:  ldr x9, [x0, #E_TRAVEL]
    cbz x9, 3f
    blr x9
3:  ldp x29, x30, [sp], #32
    ret
.endif
; _ent_living_hurt: counts, and plays the hurt sound its type has in _ent_g, as entity.s does. It takes
; the damage off the health when _stub_log's LG_DAMAGES is set
.ifndef REAL_ENTITY
FN _ent_living_hurt
    ldr w9, [x0, #EN_TYPE]
    ADR x10, Ltsnd
    add x10, x10, w9, uxtw #3
    ldr w10, [x10]
    ADR x11, _stub_log
    str w10, [x11, #LG_VOICE]
    ldr w9, [x11, #LG_DAMAGES]
    cbz w9, 1f
    ldr s1, [x0, #EN_HEALTH]
    fsub s1, s1, s0
    str s1, [x0, #EN_HEALTH]
1:
    ADR x9, _stub_hits
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov w0, #1
    ret

.endif
; An AI record without a brain, one per entity slot. _stub_log says what the module asked for.
.set LG_NAVSTOP, 0              ; u32 calls
.set LG_MOVETO, 4
.set LG_MOVEWHO, 8
.set LG_LOOK, 12
.set LG_HURT, 16
.set LG_AMOUNT, 20              ; f32 of the last _ent_hurt
.set LG_NAVDONE, 24             ; u32 what _nav_done answers
.set LG_SKY, 28                 ; u32 what _ai_sky answers
.set LG_TO, 32                  ; f64[3], f64 speed of the last _nav_move_to
.set LG_WHO, 64                 ; u64, then f64 speed of the last _nav_move_who
.set LG_WHOSPD, 72
.set LG_AT, 80                  ; f64[3] of the last look
.set LG_HURTWHO, 104            ; EN* of the last _ent_hurt
.set LG_HURTBY, 112
.set LG_TRAVEL, 120             ; u32 calls of travel parts
.set LG_JUMP, 124
.zerofill __DATA,__bss,_stub_log,256,4
.globl _stub_log
.ifndef REAL_AI
.zerofill __DATA,__bss,_ai_player,PV_SIZE,4
.zerofill __DATA,__bss,_ai_world,AW_SIZE,4
.globl _ai_player, _ai_world

FN _ai_new
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    ldr w9, [x0, #EN_ID]
    and w9, w9, #63
    ADR x21, Lai
    mov w10, #AI_SIZE
    umaddl x21, w9, w10, x21
    mov x0, x21
    mov x1, #AI_SIZE
    bl _bzero
    str x19, [x21, #AI_EN]
    ldr w9, [x19, #EN_ID]
    str w9, [x21, #AI_ID]
    str x20, [x21, #AI_SPEC]
    str x21, [x19, #EN_AI]
    mov x0, x21
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
FN _nav_stop
    ADR x9, _stub_log
    ldr w10, [x9, #LG_NAVSTOP]
    add w10, w10, #1
    str w10, [x9, #LG_NAVSTOP]
    ret
FN _nav_done
    ADR x9, _stub_log
    ldr w0, [x9, #LG_NAVDONE]
    ret
FN _nav_move_to
    ADR x9, _stub_log
    ldr w10, [x9, #LG_MOVETO]
    add w10, w10, #1
    str w10, [x9, #LG_MOVETO]
    stp d0, d1, [x9, #LG_TO]
    stp d2, d3, [x9, #LG_TO+16]
    mov w0, #1
    ret
FN _nav_move_who
    ADR x9, _stub_log
    ldr w10, [x9, #LG_MOVEWHO]
    add w10, w10, #1
    str w10, [x9, #LG_MOVEWHO]
    str x1, [x9, #LG_WHO]
    str d0, [x9, #LG_WHOSPD]
    mov w0, #1
    ret
FN _ai_look_speed
    ADR x9, _stub_log
    ldr w10, [x9, #LG_LOOK]
    add w10, w10, #1
    str w10, [x9, #LG_LOOK]
    stp d0, d1, [x9, #LG_AT]
    str d2, [x9, #LG_AT+16]
    ret
FN _ai_sky
    ADR x9, _stub_log
    ldr w0, [x9, #LG_SKY]
    ret
FN _ai_remember
    str x1, [x0]
    cmp x1, #1
    b.ls 1f
    ldr w9, [x1, #EN_ID]
    str w9, [x0, #WH_ID]
1:  ret
FN _ai_who
    ldr x9, [x0]
    ldr w10, [x0, #WH_ID]
    mov x0, x9
    cmp x9, #1
    b.ls 1f
    ldr w11, [x9, #EN_ID]
    ldr w12, [x9, #EN_FLAGS]
    cmp w10, w11
    csel x0, x9, xzr, eq
    tst w12, #EF2_REMOVED
    csel x0, x0, xzr, eq
1:  ret
FN _ai_set_target
    ldr x9, [x0, #EN_AI]
    str x1, [x0, #EN_TARGET]
    add x0, x9, #AI_TGT
    b _ai_remember
FN _ai_target
    ldr x9, [x0, #EN_AI]
    add x0, x9, #AI_TGT
    b _ai_who
; position, eye height and flags only
FN _ai_info
    cbz x0, 2f
    str x0, [x1, #TI_WHO]
    cmp x0, #1
    b.ne 1f
    ADR x9, _ai_player
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    ldr d3, [x9, #PV_EYEY]
    ldr w10, [x9, #PV_FLAGS]
    b 3f
1:  ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fmov d3, d1
    ldr w10, [x0, #EN_FLAGS]
    and w10, w10, #TIF_ALIVE
3:  stp d0, d1, [x1, #TI_POS]
    str d2, [x1, #TI_POS+16]
    str d3, [x1, #TI_EYEY]
    str w10, [x1, #TI_FLAGS]
    mov w0, #1
2:  ret
FN _ai_types
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
1:  ldr x0, [x20], #8
    cbz x0, 2f
    bl _ent_find
    tbnz w0, #31, 1b
    add w21, w21, #1
    str w0, [x19, w21, uxtw #2]
    b 1b
2:  str w21, [x19]
    LEAVE
.endif

.ifndef REAL_ENTITY
FN _ent_set_pos
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS+16]
    ret
.endif
; hits land, nothing else happens
.ifndef REAL_ENTITY
FN _ent_hurt
    ADR x9, _stub_log
    ldr w10, [x9, #LG_HURT]
    add w10, w10, #1
    str w10, [x9, #LG_HURT]
    str s0, [x9, #LG_AMOUNT]
    stp x0, x2, [x9, #LG_HURTWHO]
    mov w0, #1
    ret
.endif
; _ent_boxes(LVL*, const f64 bounds[6], ...) -> cells with collision the box overlaps
.ifndef REAL_ENTITY
FN _ent_boxes
    ENTER 32
    mov x19, x0
    ldp d0, d1, [x1]
    ldp d2, d3, [x1, #16]
    ldp d4, d5, [x1, #32]
    fcvtms w20, d0                  ; x
    fcvtms w21, d1                  ; y
    fcvtms w22, d2                  ; z
    fcvtps w23, d3
    fcvtps w24, d4
    fcvtps w25, d5
    mov w26, #0
1:  mov w27, w21
2:  mov w28, w22
3:  mov x0, x19
    mov w1, w20
    mov w2, w27
    mov w3, w28
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    and w9, w9, #SF_COLLIDES
    add w26, w26, w9
    add w28, w28, #1
    cmp w28, w25
    b.lt 3b
    add w27, w27, #1
    cmp w27, w24
    b.lt 2b
    add w20, w20, #1
    cmp w20, w23
    b.lt 1b
    mov w0, w26
    LEAVE

.endif
; What the kinds after the cat need. Movement is counted, a move goes through without collision.
.zerofill __DATA,__bss,Ltsnd,8*512,4
.zerofill __DATA,__bss,Lpath,PH_NODES+64*32,4
.ifndef REAL_ENTITY
.section __DATA,__data
.globl _ent_g
.p2align 4
_ent_g: .space G_TSND
    .quad Ltsnd
    .space 1024
.endif
.text
.ifndef REAL_ENTITY
FN _ent_move
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp d3, d4, [x0, #EN_VEL]
    ldr d5, [x0, #EN_VEL+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS+16]
    ret
.endif
.ifndef REAL_ENTITY
FN _ent_travel_air
FN _ent_travel_fluid
    ADR x9, _stub_log
    ldr w10, [x9, #LG_TRAVEL]
    add w10, w10, #1
    str w10, [x9, #LG_TRAVEL]
    ret
.endif
; _ent_move_relative(EN*, s0): the real rule, for a mob that faces yaw 0
.ifndef REAL_ENTITY
FN _ent_move_relative
    ldp s1, s2, [x0, #EN_MOVE]
    ldr s3, [x0, #EN_MOVE+8]
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    fcvt d3, s3
    fmul d4, d1, d1
    fmul d5, d2, d2
    fmul d6, d3, d3
    fadd d4, d4, d5
    fadd d4, d4, d6
    fmov d5, #1.0
    fsqrt d4, d4
    fmaxnm d4, d4, d5
    fdiv d0, d0, d4
    fmul d1, d1, d0
    fmul d2, d2, d0
    fmul d3, d3, d0
    ldp d4, d5, [x0, #EN_VEL]
    ldr d6, [x0, #EN_VEL+16]
    fadd d4, d4, d1
    fadd d5, d5, d2
    fadd d6, d6, d3
    stp d4, d5, [x0, #EN_VEL]
    str d6, [x0, #EN_VEL+16]
    ret
.endif
.ifndef REAL_ENTITY
FN _ent_jump
    ADR x9, _stub_log
    ldr w10, [x9, #LG_JUMP]
    add w10, w10, #1
    str w10, [x9, #LG_JUMP]
    ADR x9, Ljump
    ldr s0, [x9]
    fcvt d0, s0
    ldr d1, [x0, #EN_VEL+8]
    fmaxnm d0, d0, d1
    str d0, [x0, #EN_VEL+8]
    ret
    .p2align 2
Ljump: .long 0x3ed70a3d            ; 0.42
.endif
.ifndef REAL_ENTITY
FN _ent_effect
    mov w0, #-1
    ret
.endif
.ifndef REAL_ENTITY
FN _ent_gravity
    ADR x9, Lgrav
    ldr d0, [x9]
    ret
    .p2align 3
Lgrav: .double 0.08
.endif
.ifndef REAL_ENTITY
FN _ent_remove
    mov w9, #EF2_REMOVED
    str w9, [x0, #EN_FLAGS]
    ret
.endif
; _ent_in_box(LVL*, box[6], out, w3 cap): the living entities of the pool, oldest first
.ifndef REAL_ENTITY
FN _ent_in_box
    ENTER
    mov x19, x1
    mov x20, x2
    mov w21, w3
    mov w22, #0
    ADR x9, _stub_used
    ldr w23, [x9]
    ADR x24, Lpool
    mov w25, #POOLREC
1:  cbz w23, 3f
    cmp w22, w21
    b.hs 3f
    ldr w9, [x24, #EN_FLAGS]
    tbz w9, #0, 2f
    ldp s0, s1, [x24, #EN_WIDTH]
    fcvt d0, s0
    fmov d6, #0.5
    fmul d0, d0, d6
    fcvt d1, s1
    ldp d2, d3, [x24, #EN_POS]
    ldr d4, [x24, #EN_POS+16]
    ldp d16, d17, [x19]
    ldp d18, d19, [x19, #16]
    ldp d20, d21, [x19, #32]
    fadd d5, d2, d0
    fcmp d5, d16
    b.le 2f
    fsub d5, d2, d0
    fcmp d5, d19
    b.ge 2f
    fadd d5, d3, d1
    fcmp d5, d17
    b.le 2f
    fcmp d3, d20
    b.ge 2f
    fadd d5, d4, d0
    fcmp d5, d18
    b.le 2f
    fsub d5, d4, d0
    fcmp d5, d21
    b.ge 2f
    str x24, [x20, w22, uxtw #3]
    add w22, w22, #1
2:  add x24, x24, x25
    sub w23, w23, #1
    b 1b
3:  mov w0, w22
    LEAVE
.endif
.ifndef REAL_AI
; _ai_step: the species' own AI part and move control, then the plain jump control
FN _ai_step
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ADR x9, _stub_log
    ldr w10, [x9, #LG_STEPS]
    add w10, w10, #1
    str w10, [x9, #LG_STEPS]
    ldr x20, [x0, #EN_AI]
    ldr x9, [x20, #AI_SPEC]
    ldr x9, [x9, #SP_CUSTOM]
    cbz x9, 1f
    mov x1, x20
    blr x9
1:  ldr x9, [x20, #AI_SPEC]
    ldr x9, [x9, #SP_MOVEFN]
    cbz x9, 2f
    mov x0, x19
    mov x1, x20
    blr x9
2:  ldr w9, [x20, #AI_FLAGS]
    bfi w9, w9, #1, #1
    and w9, w9, #0xfffffffe
    str w9, [x20, #AI_FLAGS]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
FN _ai_set_speed
    ADR x9, _stub_log
    str s0, [x9, #LG_SPEED]
    ret
FN _ai_want
    ADR x9, _stub_log
    stp d0, d1, [x9, #LG_WANT]
    stp d2, d3, [x9, #LG_WANT+16]
    ldr x9, [x0, #EN_AI]
    stp d0, d1, [x9, #AI_MW]
    stp d2, d3, [x9, #AI_MW+16]
    mov w10, #MOP_MOVE
    str w10, [x9, #AI_MOP]
    ret
FN _ai_rand_land
    mov x4, x3
FN _ai_rand_towards
    ADR x9, _stub_log
    ldp d0, d1, [x9, #LG_LAND]
    ldr d2, [x9, #LG_LAND+16]
    stp d0, d1, [x4]
    str d2, [x4, #16]
    ldr w0, [x9, #LG_LAND+24]
    ret
FN _ai_sees
    mov w0, #1
    ret
FN _ai_goal_add
    ADR x9, _stub_log
    ldr w0, [x9, #LG_ADDED]
    add w10, w0, #1
    str w10, [x9, #LG_ADDED]
    ret
FN _nav_create
    ADR x0, Lpath
    ret
FN _nav_start
    ADR x9, _stub_log
    ldr w10, [x9, #LG_NAVSTART]
    add w10, w10, #1
    str w10, [x9, #LG_NAVSTART]
    mov w0, #1
    ret
.endif

FN _proj_atan2                      ; the real one reads a table; close enough for signs and quadrants
    b _atan2

.ifndef REAL_AI
.macro NOGOAL list:vararg
    .irp g, \list
    .globl \g
\g: .space 64
    .endr
.endm
.section __DATA,__const
.p2align 3
NOGOAL _gl_float, _gl_panic, _gl_breed, _gl_tempt, _gl_follow_parent, _gl_stroll, _gl_look_player, _gl_look_around
NOGOAL _gl_avoid, _gl_hurt_by, _gl_leap, _gl_melee, _gl_nearest
.text
.endif

; With the real entity.s and itement.s: what those want from vitals.s
.ifdef REAL_ENTITY
FN _vit_hurt
FN _vit_xp_add
FN _vit_hurt_by
FN _vit_hurt_from
    mov w0, #0
    ret
.endif
