; Sounds of the player's own movement: footsteps, swimming and the chimes of amethyst.
; After Horizon: horizon-world/src/movement_emission.rs with the player's bindings in horizon-client/src/motion.rs,
; and ground_support.rs for the block that carries the player. Main thread.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "sound.inc"
.set PLAY_DEFS_ONLY, 1
.include "../play.s"

.set F_0_6, 0x3f19999a
.set F_0_4, 0x3ecccccd
.set F_0_2, 0x3e4ccccd
.set F_0_35, 0x3eb33333
.set F_0_07, 0x3d8f5c29
.set F_0_1, 0x3dcccccd
.set F_1_2, 0x3f99999a
.set F_1E5, 0x3727c5ac
.set JUMPED, 0x4020000000000000     ; 8.0: nobody moves further in a tick, so they were put there

; Tags
.set W_CLIMB, 0
.set W_COMBI, 4                     ; its step is heard with the one of the block below it: carpets, snow
.set W_INSIDE, 8                    ; its step is heard instead
.set W_CRYSTAL, 12
.set W_FENCES, 16
.set W_WALLS, 20
.set W_GATES, 24
.set NTAGS, 7

.data
.p2align 3
tags:       .zero NTAGS*4+4
random:     .zero 32                ; LR
.globl _se_walked
; For tests and for whoever wants to show steps: distance walked, distance moved, where the next step is due, and the
; strength of the chimes, the tick of the last one and the ticks so far
_se_walked: .float 0.0, 0.0, 1.0, 0.0
last_chime: .long 0
ticks:      .long 0
unsupported:.long 0                 ; on the ground, but on no block (a boat, say), since the last tick
world:      .long 0                 ; _se_worlds when this began
ready:      .long 0
.zerofill __DATA,__bss,ev_swim,4,2
.zerofill __DATA,__bss,ev_chime,4,2
.set WD_MOVED, 0
.set WD_FLOWN, 4
.set WD_NEXT, 8
.set WD_CHIME, 12
.set WD_LAST, 16
.set WD_TICKS, 20
.set WD_NOBLOCK, 24
.set WD_WORLD, 28
.set WD_READY, 32

.section __TEXT,__const
.p2align 3
half:       .double 0.30000001192092896     ; of the width, an f32
foot_depth: .double 1.0e-6
decay:      .double 0.997
tag_names:
    .asciz "minecraft:climbable"
    .asciz "minecraft:combination_step_sound_blocks"
    .asciz "minecraft:inside_step_sound_blocks"
    .asciz "minecraft:crystal_sound_blocks"
    .asciz "minecraft:fences"
    .asciz "minecraft:walls"
    .asciz "minecraft:fence_gates"
.text

.macro LITS reg, bits
    MOV32 w17, \bits
    fmov \reg, w17
.endm
; f32 constant as a double
.macro LITSD n, bits
    MOV32 w17, \bits
    fmov s\n, w17
    fcvt d\n, s\n
.endm

; has(w0 state, w1 W_*) -> flags ne when its block is in the tag
.p2align 2
has:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl _st_rec
    ldr w9, [sp, #16]
    cbz x0, 1f
    ldrh w1, [x0, #ST_BLOCK]
    ADR x10, tags
    ldr w0, [x10, w9, uxtw]
    bl _tag_has
1:  cmp w0, #0
    ldp x29, x30, [sp], #32
    ret

; prepare(): the tags and the sounds, once
.p2align 2
prepare:
    ENTER
    mov w19, #0
    ADR x20, tag_names
    ADR x21, tags
1:  mov w0, #0                      ; blocks
    mov x1, x20
    bl _tag_find
    str w0, [x21, w19, uxtw #2]
2:  ldrb w9, [x20], #1
    cbnz w9, 2b
    add w19, w19, #1
    cmp w19, #NTAGS
    b.lo 1b
    CSTR x0, "minecraft:powder_snow"
    bl _st_find
    bl _st_rec
    mov w9, #-1
    cbz x0, 3f
    ldrh w9, [x0, #ST_BLOCK]
3:  str w9, [x21, #NTAGS*4]
    CSTR x0, "minecraft:entity.player.swim"
    bl _snd_find
    ADR x9, ev_swim
    str w0, [x9]
    CSTR x0, "minecraft:block.amethyst_block.chime"
    bl _snd_find
    ADR x9, ev_chime
    str w0, [x9]
    bl _rt_time_ns
    mov x1, x0
    ADR x0, random
    bl _lr_seed
    LEAVE

; _se_walk_seed(x0): the random numbers of pitch from now on, for tests
FN _se_walk_seed
    mov x1, x0
    ADR x0, random
    b _lr_seed

; The frame of _se_walk. Its helpers share x19 = PL and x20 = the frame.
.set WK_OLD, 0                      ; f64[3] where the player was
.set WK_FOOT, 24                    ; f64[6] the box under the feet
.set WK_SUP, 72                     ; i32[3] the block that carries the player
.set WK_HAS, 84                     ; u32 there is one
.set WK_BOXES, 96
.set WK_SIZE, WK_BOXES+48*BOX_MAX

; carrier() -> w0 1 and WK_SUP: the block colliding with WK_FOOT whose middle is closest to the player. On a tie the
; greater (y, z, x) wins.
.p2align 2
carrier:
    ENTER
    ldp d0, d1, [x20, #WK_FOOT]
    ldp d2, d3, [x20, #WK_FOOT+16]
    ldr d4, [x20, #WK_FOOT+40]
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    fcvtps w24, d3
    fcvtps w25, d4
    sub w22, w22, #1                ; a fence is higher than its block
    ldr d5, [x20, #WK_FOOT+32]
    fcvtps w26, d5
    str wzr, [x20, #WK_HAS]
    MOV64 x9, 0x7fefffffffffffff
    fmov d8, x9
Ly: mov w27, w23
Lz: mov w28, w21
Lx: mov w0, w28
    mov w1, w22
    mov w2, w27
    bl _world_get_block
    cbz w0, Lnext
    mov w1, w0
    add x0, x20, #WK_BOXES
    mov w2, w28
    mov w3, w22
    mov w4, w27
    bl _block_boxes
    add x9, x20, #WK_BOXES
1:  cbz w0, Lnext
    sub w0, w0, #1
    ldp d16, d17, [x20, #WK_FOOT]
    ldp d18, d19, [x20, #WK_FOOT+16]
    ldp d20, d21, [x20, #WK_FOOT+32]
    ldp d24, d25, [x9]
    ldp d26, d27, [x9, #16]
    ldp d28, d29, [x9, #32]
    add x9, x9, #48
    fcmp d16, d27
    b.pl 1b
    fcmp d19, d24
    b.le 1b
    fcmp d17, d28
    b.pl 1b
    fcmp d20, d25
    b.le 1b
    fcmp d18, d29
    b.pl 1b
    fcmp d21, d26
    b.le 1b
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fmov d6, #0.5
    scvtf d3, w28
    scvtf d4, w22
    scvtf d5, w27
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    fcmp d3, d8
    b.hi Lnext
    fmov d8, d3
    stp w28, w22, [x20, #WK_SUP]
    mov w9, #1
    stp w27, w9, [x20, #WK_SUP+8]
Lnext:
    add w28, w28, #1
    cmp w28, w24
    b.lt Lx
    add w27, w27, #1
    cmp w27, w25
    b.lt Lz
    add w22, w22, #1
    cmp w22, w26
    b.lt Ly
    ldr w0, [x20, #WK_HAS]
    LEAVE

; swim_sound(): Entity.waterSwimSound. d8-d10 the move
.p2align 2
swim_sound:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp d11, d12, [sp, #16]
    LITSD 3, F_0_2
    fmul d0, d8, d8
    fmul d0, d0, d3
    fmul d1, d9, d9
    fadd d0, d0, d1
    fmul d1, d10, d10
    fmul d1, d1, d3
    fadd d0, d0, d1
    fsqrt d0, d0
    fcvt s0, d0
    LITS s1, F_0_35
    fmul s0, s0, s1
    fmov s1, #1.0
    fmin s11, s0, s1
    ADR x0, random
    bl _lr_float
    fmov s12, s0
    ADR x0, random
    bl _lr_float
    fsub s0, s12, s0
    LITS s1, F_0_4
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s4, s0, s1
    fmov s3, s11
    ADR x9, ev_swim
    ldr w0, [x9]
    bl at_feet
    ldp d11, d12, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; at_feet(w0 event, s3 volume, s4 pitch)
.p2align 2
at_feet:
    tbnz w0, #31, 1f
    mov w1, #CAT_PLAYERS
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    b _se_play
1:  ret

; step_of(w0 state, w1 kind of _se_block)
.p2align 2
step_of:
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    b _se_block

; step_sound(w0 state, w1 x, w2 y, w3 z, w4 in water): Player.playStepSound and the chime of Entity.walkingStepSound
.p2align 2
step_sound:
    ENTER
    mov w21, w0
    cbz w4, 1f
    bl swim_sound
    mov w0, w21
    mov w1, #5                      ; muffled
    bl step_of
    b 4f
1:  mov w0, w1
    add w1, w2, #1
    mov w2, w3
    bl _world_get_block
    mov w22, w0
    mov w1, #W_COMBI
    bl has
    cset w23, ne
    b.ne 2f
    mov w0, w22
    mov w1, #W_INSIDE
    bl has
    b.eq 3f
2:  mov w0, w22
    mov w1, #1
    bl step_of
    cbz w23, 4f
    mov w0, w21                     ; both: the one below is muffled
    mov w1, #5
    bl step_of
    b 4f
3:  mov w0, w21
    mov w1, #1
    bl step_of
4:  mov w0, w21
    mov w1, #W_CRYSTAL
    bl has
    b.eq 9f
    ADR x24, _se_walked
    ldp w9, w25, [x24, #WD_LAST]
    sub w9, w25, w9
    cmp w9, #20
    b.lt 9f
    scvtf d1, w9
    ADR x9, decay
    ldr d0, [x9]
    bl _pow
    fcvt s0, d0
    ldr s1, [x24, #WD_CHIME]
    fmul s0, s1, s0
    LITS s1, F_0_07
    fadd s0, s0, s1
    fmov s1, #1.0
    fmin s8, s0, s1
    str s8, [x24, #WD_CHIME]
    str w25, [x24, #WD_LAST]
    ADR x0, random
    bl _lr_float
    fmul s0, s8, s0
    LITS s2, F_1_2
    fmul s0, s0, s2
    fmov s1, #0.5
    fadd s4, s1, s0
    fmul s3, s8, s2
    LITS s1, F_0_1
    fadd s3, s1, s3
    ADR x9, ev_chime
    ldr w0, [x9]
    bl at_feet
9:  LEAVE

; _se_walk(PL*, d0-d2 where they were before the tick, w1 PL_FLAGS then): after every tick of the player that moved them
; themselves, not while they ride something. Plays what it sounds like.
FN _se_walk
    ENTER WK_SIZE
    mov x19, x0
    mov x20, sp
    mov w21, w1
    stp d0, d1, [x20, #WK_OLD]
    str d2, [x20, #WK_OLD+16]
    bl _audio_enabled
    cbz w0, Ldone
    ADR x22, _se_walked
    ldr w9, [x22, #WD_READY]
    cbnz w9, 1f
    mov w9, #1
    str w9, [x22, #WD_READY]
    bl prepare
1:  ADR x9, _se_worlds              ; someone new in another world
    ldr w9, [x9]
    ldr w10, [x22, #WD_WORLD]
    cmp w9, w10
    b.eq 2f
    stp xzr, xzr, [x22]
    stp xzr, xzr, [x22, #16]
    fmov s0, #1.0
    str s0, [x22, #WD_NEXT]
    str w9, [x22, #WD_WORLD]
2:  ldr w9, [x22, #WD_TICKS]
    add w9, w9, #1
    str w9, [x22, #WD_TICKS]

    ADR x9, _play_me                ; on a server: what carries the player makes no steps
    ldr w10, [x9, #PM_FLAGS]
    tst w10, #PMF_WORLD
    b.eq 3f
    ldr w10, [x9, #PM_VEHICLE]
    tbz w10, #31, Ldone
3:
    ; The move
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldp d3, d4, [x20, #WK_OLD]
    ldr d5, [x20, #WK_OLD+16]
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    fmul d3, d8, d8
    fmul d4, d9, d9
    fmul d5, d10, d10
    fadd d6, d3, d4
    fadd d6, d6, d5
    fsqrt d6, d6                    ; its length
    fadd d7, d3, d5
    fsqrt d7, d7                    ; on the map
    MOV64 x9, JUMPED
    fmov d3, x9
    fcmp d6, d3
    b.pl Ldone                      ; put somewhere else, or not a number
    LITSD 3, F_0_6
    fmul d6, d6, d3
    fmul d7, d7, d3
    fcvt s11, d6
    fcvt s12, d7

    ; Which block carries them
    ldr w23, [x19, #PL_FLAGS]
    str wzr, [x20, #WK_HAS]
    tbz w23, #0, 4f                 ; PF_GROUND
    ADR x9, half
    ldp d3, d4, [x9]                ; and foot_depth
    fsub d5, d0, d3
    fsub d6, d1, d4
    stp d5, d6, [x20, #WK_FOOT]
    fsub d5, d2, d3
    fadd d6, d0, d3
    stp d5, d6, [x20, #WK_FOOT+16]
    fadd d5, d2, d3
    stp d1, d5, [x20, #WK_FOOT+32]
    bl carrier
    cbnz w0, 5f
    ldr w9, [x22, #WD_NOBLOCK]
    cbnz w9, 5f
    ldp d0, d1, [x20, #WK_FOOT]     ; walked off its edge in this tick: where they were
    ldp d2, d3, [x20, #WK_FOOT+16]
    ldr d5, [x20, #WK_FOOT+40]
    fsub d0, d0, d8
    fsub d2, d2, d10
    fsub d3, d3, d8
    fsub d5, d5, d10
    str d0, [x20, #WK_FOOT]
    stp d2, d3, [x20, #WK_FOOT+16]
    str d5, [x20, #WK_FOOT+40]
    bl carrier
5:  eor w9, w0, #1
    str w9, [x22, #WD_NOBLOCK]
    b 6f
4:  str wzr, [x22, #WD_NOBLOCK]
6:
    ; Player.getMovementEmission: silent while flying, and sneaking on the ground. Landing ends a flight only after the move.
    tbnz w23, #1, Ldone             ; PF_FLY
    tbz w23, #0, 1f
    tbnz w21, #1, Ldone
    ldr w9, [x19, #PL_INPUT]
    tbnz w9, #5, Ldone              ; IN_SNEAK
1:
    ; The block at the feet (w24, x25 x and y, w26 z) and the one that sounds (w27, WK_FOOT)
    LITSD 6, F_1E5
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fsub d3, d1, d6
    fcvtms w9, d0
    fcvtms w10, d3
    fcvtms w11, d2
    LITSD 6, F_0_2
    fsub d3, d1, d6
    fcvtms w12, d3
    stp w9, w12, [x20, #WK_FOOT]
    str w11, [x20, #WK_FOOT+8]
    ldr w13, [x20, #WK_HAS]
    cbz w13, 2f
    ldp w9, w10, [x20, #WK_SUP]
    ldr w11, [x20, #WK_SUP+8]
    str w9, [x20, #WK_FOOT]
    str w11, [x20, #WK_FOOT+8]
2:  mov w25, w9
    mov w28, w10
    mov w26, w11
    mov w0, w9
    mov w1, w10
    mov w2, w11
    bl _world_get_block
    mov w24, w0
    ldr w13, [x20, #WK_HAS]
    cbz w13, 3f
    mov w1, #W_FENCES               ; those are higher than their block
    bl has
    b.ne 4f
    mov w0, w24
    mov w1, #W_WALLS
    bl has
    b.ne 4f
    mov w0, w24
    mov w1, #W_GATES
    bl has
    b.eq 3f
4:  str w28, [x20, #WK_FOOT+4]
3:
    ; How far they have come
    mov w0, w24
    bl climbs
    fcsel s12, s11, s12, ne
    ldp s0, s1, [x22]
    fadd s0, s0, s12
    fadd s1, s1, s11
    stp s0, s1, [x22]
    ldr s2, [x22, #WD_NEXT]
    fcmp s0, s2
    b.le Ldone
    mov w0, w24
    bl is_air
    b.ne Ldone
    ldp w0, w1, [x20, #WK_FOOT]
    ldr w2, [x20, #WK_FOOT+8]
    bl _world_get_block
    mov w27, w0
    bl steps_on
    cbz w0, 5f
    mov w0, w27
    ldp w1, w2, [x20, #WK_FOOT]
    ldr w3, [x20, #WK_FOOT+8]
    ubfx w4, w21, #4, #1            ; PF_INWATER
    bl step_sound
    b 7f
5:  mov w0, w24                     ; the block at the feet makes no sound itself, but it counts
    bl steps_on
    cbnz w0, 7f
    tbz w21, #4, Ldone
    bl next_step
    bl swim_sound
    b Ldone
7:  bl next_step
Ldone:
    LEAVE

; is_air(w0 state) -> flags ne when it is
.p2align 2
is_air:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_rec
    cbz x0, 1f
    ldr w0, [x0, #ST_FLAGS]
1:  tst w0, #SF_AIR
    ldp x29, x30, [sp], #16
    ret

; climbs(w0 state) -> flags ne when it can be climbed
.p2align 2
climbs:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w1, #W_CLIMB
    bl has
    b.ne 1f
    ldr w0, [sp, #16]
    bl _st_rec
    cbz x0, 2f
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, tags
    ldr w10, [x10, #NTAGS*4]        ; powder snow
    cmp w9, w10
    cset w0, eq
2:  cmp w0, #0
1:  ldp x29, x30, [sp], #32
    ret

; steps_on(w0 state) -> 1 when a step on it counts. w21 flags before the tick, w23 now, d9 the move upwards
.p2align 2
steps_on:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    bl is_air
    mov w0, #0
    b.ne 9f
    tbnz w23, #0, 1f                ; PF_GROUND
    tst w21, #PF_SNEAK
    b.eq 2f
    fcmp d9, #0.0
    b.eq 1f
2:  ldr w0, [sp, #16]
    bl climbs
    cset w0, ne
    b 9f
1:  mov w0, #1
9:  ldp x29, x30, [sp], #32
    ret

; next_step(): one more than the whole blocks so far
.p2align 2
next_step:
    ldr s0, [x22]
    fcvtzs w9, s0
    add w9, w9, #1
    scvtf s0, w9
    str s0, [x22, #WD_NEXT]
    ret
