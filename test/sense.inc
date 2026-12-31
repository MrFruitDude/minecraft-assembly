; A second player that somebody else moves, for the tests of player.s: after every _player_tick of the first, _player_sense gets only
; what a client sends (place, ground, sprinting, gliding, flying, wall, keys) and must find out the rest alike. By the rules of
; guest_body.rs some things differ on purpose: a way up and something to climb at the new place end the fall at once; lava halves it by the
; new place; a glide limits it by the way and not by the speed; and swimming is decided from the new place, a tick earlier or later than
; the player itself does (then the poses are not compared, but counted).
;   SENSE_INIT after _player_init, SENSE_BEFORE before the tick, SENSE_AFTER after it (x19 PL); SENSE_END at the end
.set SG_SAYS, PF_GROUND | PF_FLY | PF_SPRINT | PF_GLIDE | PF_HCOLLIDE
.ifndef SG_APART
.set SG_APART, 2                        ; at most so many ticks in a row
.endif
.set SG_BITS, PF_INWATER | PF_INLAVA | PF_EYEWATER | 1 << 24    ; the last: SNOW_BIT of player.s
.zerofill __DATA,__bss,sg_pl,PL_SIZE,4
.zerofill __DATA,__bss,sg_hp,8,3
.zerofill __DATA,__bss,sg_eye,4,2       ; bit 0: the eyes were alike in the last tick; bit 1: there was none
.zerofill __DATA,__bss,sg_n,32,3        ; u32 ticks, poses apart, climbing, damage, in fluid, swims, snow; in a row with poses apart
.text
.p2align 2
.macro SGCOUNT i
    ADR x9, sg_n
    ldr w10, [x9, #4*\i]
    add w10, w10, #1
    str w10, [x9, #4*\i]
.endm
.macro SENSE_INIT
    bl sg_init
.endm
.macro SENSE_BEFORE
    ldr s0, [x19, #PL_HEALTH]
    ADR x9, sg_hp
    str s0, [x9]
    ldr w10, [x19, #PL_FLAGS]
    str w10, [x9, #4]
.endm
.macro SENSE_AFTER
    bl sg_after
.endm
sg_init:
    ADR x9, sg_eye
    mov w10, #3
    str w10, [x9]
    ADR x0, sg_pl
    mov x1, x19
    mov x2, #PL_SIZE
    b _memcpy
sg_after:
    ENTER 64
    ADR x20, sg_pl
    SGCOUNT 0
    ldr w9, [x19, #PL_FLAGS]        ; what the first one climbed from was there when the last tick ended
    ldr w10, [x20, #PL_FLAGS]
    tst w9, #PF_CLIMB
    b.eq 1f
    ADR x11, sg_eye                 ; not in the first tick: nothing was sensed before
    ldr w11, [x11]
    tbnz w11, #1, 1f
    tst w10, #PF_CLIMB
    cset x0, ne
    CHECK "sense: something to climb", #0
1:  MOV32 w11, SG_SAYS
    and w9, w9, w11
    bic w10, w10, w11
    orr w9, w9, w10
    str w9, [x20, #PL_FLAGS]
    ldr w9, [x19, #PL_INPUT]
    str w9, [x20, #PL_INPUT]
    ldr w9, [x19, #PL_MODE]
    str w9, [x20, #PL_MODE]
    ldr x9, [x19, #PL_YAW]
    str x9, [x20, #PL_YAW]
    ADR x9, sg_hp
    ldr w9, [x9]
    str w9, [x20, #PL_HEALTH]
    ldp x9, x10, [x19, #PL_POS]
    ldr x11, [x19, #PL_POS+16]
    stp x9, x10, [x20, #PL_POS]
    str x11, [x20, #PL_POS+16]
    mov x9, #0x1234
    stp x9, x9, [x20, #PL_VEL]
    str x9, [x20, #PL_VEL+16]
    ldr w9, [x20, #PL_FALL]
    str w9, [sp, #24]
    ldp x9, x10, [x19, #PL_PREV]
    ldr x11, [x19, #PL_PREV+16]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    mov x0, x20
    mov x1, sp
    CKCALL _player_sense
    ldp x9, x10, [x19, #PL_POS]
    ldr x11, [x19, #PL_POS+16]
    ldp x12, x13, [x20, #PL_POS]
    ldr x14, [x20, #PL_POS+16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    ldp x12, x13, [x20, #PL_VEL]
    ldr x14, [x20, #PL_VEL+16]
    mov x9, #0x1234
    ccmp x12, x9, #0, eq
    ccmp x13, x9, #0, eq
    ccmp x14, x9, #0, eq
    cset x0, eq
    CHECK "sense: moves nothing", #0
    ldr w21, [x19, #PL_FLAGS]
    ldr w22, [x20, #PL_FLAGS]
    tst w22, #(3 << 22)             ; STUCK_BIT of player.s: the client slows itself
    cset x0, eq
    CHECK "sense: not held", #0
    tst w22, #PF_CLIMB
    b.eq 2f
    SGCOUNT 2
2:  mov w9, #(PF_INWATER | PF_INLAVA)
    tst w22, w9
    b.eq 2f
    SGCOUNT 4
2:  tbz w22, #26, 2f                ; PF_SWIM
    SGCOUNT 5
2:  tbz w22, #24, 2f
    SGCOUNT 6
2:  ldr w9, [x19, #PL_POSE]
    ldr w10, [x20, #PL_POSE]
    and w9, w9, #0xff
    and w10, w10, #0xff
    cmp w9, w10
    b.eq 3f
    SGCOUNT 1
    SGCOUNT 7
    cmp w10, #SG_APART
    cset x0, ls
    CHECK "sense: ticks in a row with another pose", #0
    ADR x9, sg_eye
    str wzr, [x9]
    eor w9, w21, w22                ; only the swimming may be apart, or what it left behind
    b 4f
3:  ADR x9, sg_n
    str wzr, [x9, #28]
    eor w9, w21, w22
    MOV32 w10, SG_BITS
    ands w9, w9, w10
    cset x0, eq
    CHECK "sense: water, lava, eyes, snow", x9
    ldr w9, [x19, #PL_EYE]          ; alike, and alike before: alike now
    ldr w10, [x20, #PL_EYE]
    ADR x11, sg_eye
    ldr w12, [x11]
    cmp w9, w10
    cset w13, eq
    str w13, [x11]
    tbz w12, #0, 4f
    mov x0, x13
    CHECK "sense: height of the eyes", #0
4:  ldr s0, [x19, #PL_FALL]         ; the fall
    movi d1, #0
    ldr d2, [x19, #PL_POS+8]
    ldr d3, [x19, #PL_PREV+8]
    ADR x9, sg_hp
    ldr w9, [x9, #4]
    eor w10, w9, w22                ; lava, before and now
    tbz w10, #7, 43f
    fmov s4, #0.5
    fmov s5, #2.0
    tst w22, #PF_INLAVA
    fcsel s4, s4, s5, ne
    fmul s0, s0, s4
43: tbz w22, #27, 44f               ; PF_GLIDE
    ADR x9, _player_fx
    ldr w9, [x9, #24]               ; MV_BITS: Slow Falling has ended the fall anyway
    tbnz w9, #0, 44f
    fcmp s0, #0.0
    b.eq 44f
    fsub d6, d2, d3
    ldr s0, [sp, #24]
    fmov d4, #-0.5
    fcmp d6, d4
    b.le 45f
    fmov s5, #1.0
    fminnm s0, s0, s5
45: fcvt d0, s0
    fsub d7, d0, d6
    fcmp d6, #0.0
    fcsel d0, d7, d0, mi
    fcvt s0, d0
44: fcmp d2, d3
    fcsel s0, s1, s0, gt
    tst w22, #PF_CLIMB
    fcsel s0, s1, s0, ne
    ldr s1, [x20, #PL_FALL]
    fcmp s0, s1
    cset x0, eq
    ldr w9, [x19, #PL_POS+4]
    CHECK "sense: fall", x9
    ldr s0, [x19, #PL_FALL]         ; and on from there, but for what differs
    MOV32 w9, (PF_CLIMB | PF_GLIDE)
    tst w22, w9
    b.ne 46f
    str s0, [x20, #PL_FALL]
46:
    ldr s0, [x19, #PL_HEALTH]
    ldr s1, [x20, #PL_HEALTH]
    ADR x9, sg_hp
    ldr w9, [x9]
    fmov s2, w9
    fcmp s0, s2
    b.eq 5f
    SGCOUNT 3
5:  fcmp s0, s1
    cset x0, eq
    CHECK "sense: damage of a landing", #0
    LEAVE
.macro SENSE_END
    ADR x9, sg_n
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    ldp w14, w15, [x9, #16]
    ldr w16, [x9, #24]
    sub sp, sp, #64
    stp x10, x11, [sp]
    stp x12, x13, [sp, #16]
    stp x14, x15, [sp, #32]
    str x16, [sp, #48]
    CSTR x0, "  _player_sense followed %d ticks: %d poses apart, %d climbing, %d with damage, %d in fluid, %d swimming, %d in snow\n"
    bl _printf
    add sp, sp, #64
.endm
