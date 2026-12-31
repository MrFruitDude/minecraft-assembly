; Player physics: collision against hand-worked cases and Horizon's fixture, then movement in a
; flat test world against vanilla's known speeds.
;   tools/t.sh player ../test/stub_piston world blocks pack jmath
.include "test.inc"
.include "testold.inc"

; ---- Collision cases in the layout of collide.bin: box, move, on_ground, n, 24 boxes, plain
; result, step result. The first ones are movement.rs's own tests.
.set REC, 1280
.section __DATA,__data
.p2align 3
.macro BOXES n:req, rest:vararg
    .double \rest
    .space (24-\n)*48
.endm
Lcases:
    ; a wall: the move slides along it
    .double -0.6, 0, 0.2, -0.2, 1.8, 0.8,  1, 0, 0.1
    .long 0, 1
    BOXES 1, 0, 0, 0, 1, 1, 1
    .double 0.2, 0, 0.1,  0.2, 0, 0.1
    ; a full block is too high to step on
    .double -0.6, 0, 0.2, -0.2, 1.8, 0.8,  1, 0, 0.1
    .long 1, 1
    BOXES 1, 0, 0, 0, 1, 1, 1
    .double 0.2, 0, 0.1,  0.2, 0, 0.1
    ; half a block is not
    .double -0.6, 0, 0.2, -0.2, 1.8, 0.8,  1, 0, 0
    .long 1, 1
    BOXES 1, 0, 0, 0, 1, 0.5, 1
    .double 0.2, 0, 0,  1, 0.5, 0
    ; unless in the air
    .double -0.6, 0, 0.2, -0.2, 1.8, 0.8,  1, 0, 0
    .long 0, 1
    BOXES 1, 0, 0, 0, 1, 0.5, 1
    .double 0.2, 0, 0,  0.2, 0, 0
    ; signed zeros: kept without boxes and by the zero-length shortcut, dropped otherwise
    .double -0.6, 0, 0.2, -0.2, 1.8, 0.8,  -0.0, -0.0, -0.0
    .long 1, 1
    BOXES 1, 0, 0, 0, 1, 1, 1
    .double 0, 0, 0,  -0.0, -0.0, -0.0
    .double -0.6, 0, 0.2, -0.2, 1.8, 0.8,  -0.0, -0.0, -0.0
    .long 1, 0
    .space 24*48
    .double -0.0, -0.0, -0.0,  -0.0, -0.0, -0.0
    ; a move whose square underflows skips the query
    .double 0, 0, 0, 1, 1, 1,  -0.0, 1e-200, -0.0
    .long 1, 1
    BOXES 1, 0, 1, 0, 1, 2, 1
    .double 0, 0, 0,  -0.0, 1e-200, -0.0
    ; landing 0.25 below and stepping up 0.5 from there in the same move
    .double -0.6, 0.25, 0.2, -0.2, 2.05, 0.8,  1, -0.5, 0
    .long 0, 2
    BOXES 2, -1, -1, 0, 0, 0, 1,  0, 0, 0, 1, 0.5, 1
    .double 0.2, -0.25, 0,  1, 0.25, 0
    ; negative coordinates, moving west
    .double -9.8, -60, -20.8, -9.2, -58.2, -20.2,  -1, 0, 0
    .long 1, 1
    BOXES 1, -11, -60, -21, -10, -59, -20
    .double -0.1999999999999993, 0, 0,  -0.1999999999999993, 0, 0
    ; a box touching the player's side is not in the way
    .double 0, 0, 0, 1, 1, 1,  0, 0, 1
    .long 1, 1
    BOXES 1, 1, 0, 1, 2, 1, 2
    .double 0, 0, 1,  0, 0, 1
Lcases_end:

.set CX0, -3
.set CX1, 3
.set CZ0, -4
.set CZ1, 9
.zerofill __DATA,__bss,pl,PL_SIZE,4
.text

; ---- helpers

; check_cases(x0 records, x1 count): compares bits
check_cases:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, #0
1:  cmp x21, x20
    b.eq 9f
    mov x0, sp
    mov x1, x19
    add x2, x19, #48
    add x3, x19, #80
    ldr w4, [x19, #76]
    CKCALL _phys_collide
    add x1, x19, #1232
    bl same3
    CHECK "collide", x21
    mov x0, sp
    mov x1, x19
    add x2, x19, #48
    add x3, x19, #80
    ldr w4, [x19, #76]
    ldr w5, [x19, #72]
    CKCALL _phys_step
    add x1, x19, #1256
    bl same3
    CHECK "step", x21
    ldp q0, q1, [x19, #48]          ; the result may overwrite the move
    stp q0, q1, [sp]
    mov x0, sp
    mov x1, x19
    mov x2, sp
    add x3, x19, #80
    ldr w4, [x19, #76]
    ldr w5, [x19, #72]
    CKCALL _phys_step
    add x1, x19, #1256
    bl same3
    CHECK "step in place", x21
    add x19, x19, #REC
    add x21, x21, #1
    b 1b
9:  LEAVE
same3:                              ; [sp of the caller] against [x1]
    ldp x9, x10, [sp]
    ldr x11, [sp, #16]
    ldp x12, x13, [x1]
    ldr x14, [x1, #16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    cset x0, eq
    ret

; reset(): every chunk empty but for stone at y = 63, so the ground is at 64
reset:
    ENTER
    mov w19, #CX0
1:  mov w20, #CZ0
2:  mov w0, w19
    mov w1, w20
    bl _world_get_chunk
    cbnz x0, 3f
    mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _world_insert
    mov x0, x21
3:  mov x21, x0
    mov w9, #CS_GENERATED
    str w9, [x21, #CH_STATE]
    add x0, x21, #CH_BLOCKS
    mov w1, #0
    MOV32 w2, 2*98304
    bl _memset
    mov x0, x21
    mov x1, #127 << 8
    mov x2, #256
    mov w3, #B_STONE
    bl _o_fill
    add w20, w20, #1
    cmp w20, #CZ1
    b.le 2b
    add w19, w19, #1
    cmp w19, #CX1
    b.le 1b
    LEAVE

; fill(w0 x0, w1 x1, w2 y0, w3 y1, w4 z0, w5 z1, w6 id), inclusive
fill:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w6
1:  mov w26, w21
2:  mov w27, w23
3:  mov w0, w19
    mov w1, w26
    mov w2, w27
    mov w3, w25
    bl _o_set
    add w27, w27, #1
    cmp w27, w24
    b.le 3b
    add w26, w26, #1
    cmp w26, w22
    b.le 2b
    add w19, w19, #1
    cmp w19, w20
    b.le 1b
    LEAVE
.macro FILL x0, x1, y0, y1, z0, z1, id
    mov w0, #\x0
    mov w1, #\x1
    mov w2, #\y0
    mov w3, #\y1
    mov w4, #\z0
    mov w5, #\z1
    mov w6, #\id
    bl fill
.endm

; r = a double constant
.macro DBL r, v
    .section __TEXT,__literal8,8byte_literals
    .p2align 3
Ldbl\@: .double \v
    .text
    adrp x9, Ldbl\@@PAGE
    ldr \r, [x9, Ldbl\@@PAGEOFF]
.endm
; x19 = the player throughout main. A fresh player at x, y, z looking along yaw
.macro SPAWN x, y, z, yaw=0
    mov x0, x19
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    CKCALL _player_init
    DBL d0, \yaw
    fcvt s0, d0
    str s0, [x19, #PL_YAW]
.endm
.macro TICKS n, input
    mov w0, #\n
    mov w1, #(\input)
    bl ticks
.endm
; |d0 - want| <= tol
.macro NEAR what, want, tol
    DBL d1, \want
    DBL d2, \tol
    fabd d0, d0, d1
    fcmp d0, d2
    cset x0, ls
    CHECK "\what", #0
.endm
.macro POSNEAR what, axis, want, tol
    ldr d0, [x19, #PL_POS+8*\axis]
    NEAR "\what", \want, \tol
.endm
.macro HEALTH what, want
    ldr s0, [x19, #PL_HEALTH]
    fcvt d0, s0
    NEAR "\what", \want, 0
.endm
; flag bit set or clear
.macro FLAG what, bit, want
    ldr w0, [x19, #PL_FLAGS]
    tst w0, #\bit
    cset w0, ne
    cmp w0, #\want
    cset x0, eq
    CHECK "\what", #0
.endm
.macro SETFLY
    ldr w9, [x19, #PL_FLAGS]
    orr w9, w9, #PF_FLY
    str w9, [x19, #PL_FLAGS]
.endm
; Horizontal speed over the next 20 ticks, in d0 and printed
.macro SPEED name, input
    mov w0, #(\input)
    CSTR x1, "\name"
    bl speed
.endm

; ticks(w0 n, w1 input)
ticks:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov w20, w0
    str w1, [x19, #PL_INPUT]
1:  mov x0, x19
    CKCALL _player_tick
    subs w20, w20, #1
    b.ne 1b
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

speed:
    ENTER 16
    ADR x19, pl
    mov x21, x1
    ldr d8, [x19, #PL_POS]
    ldr d9, [x19, #PL_POS+16]
    mov w1, w0
    mov w0, #20
    bl ticks
    ldr d0, [x19, #PL_POS]
    ldr d1, [x19, #PL_POS+16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d8, d0
    str x21, [sp]
    str d8, [sp, #8]
    CSTR x0, "  %-22s %.4f m/s\n"
    bl _printf
    fmov d0, d8
    LEAVE
; value(x0 name, d0): prints a measurement, returns it
value:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    sub sp, sp, #16
    str d0, [x29, #16]
    str x0, [sp]
    str d0, [sp, #8]
    CSTR x0, "  %-22s %.5f\n"
    bl _printf
    ldr d0, [x29, #16]
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret
.macro VALUE name
    CSTR x0, "\name"
    bl value
.endm

FN _main
    ENTER 32
    bl _o_init
    bl _jm_init
    ADR x0, Lcases
    mov x1, #(Lcases_end-Lcases)/REC
    bl check_cases
    CSTR x0, "test/fixtures/collide.bin"
    add x1, sp, #16
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP collide.bin\n"
    bl _printf
    b 2f
1:  ldr x1, [sp, #16]
    mov x9, #REC
    udiv x1, x1, x9
    mov x20, x0
    str x1, [sp]
    mov x21, x1
    CSTR x0, "  collide.bin            %ld records\n"
    bl _printf
    cmp x21, #0
    cset x0, ne
    CHECK "fixture not empty", #0
    mov x0, x20
    mov x1, x21
    bl check_cases
2:  ADR x19, pl
    bl reset

    ; ---- speeds on flat ground, over chunk borders and negative coordinates
    SPAWN 0.5, 64, 0.5
    TICKS 40, IN_FWD
    SPEED "walk", IN_FWD
    NEAR "walk speed", 4.317, 0.001
    POSNEAR "stays on the ground", 1, 64, 0
    POSNEAR "walks straight", 0, 0.5, 0
    FLAG "on ground", PF_GROUND, 1
    SPAWN -0.5, 64, 20.5, 180
    TICKS 60, IN_FWD
    SPEED "walk north", IN_FWD
    NEAR "walk speed north", 4.317, 0.001
    POSNEAR "ground north", 1, 64, 0
    SPAWN 0.5, 64, 0.5
    TICKS 40, IN_FWD | IN_LEFT
    SPEED "walk diagonally", IN_FWD | IN_LEFT
    NEAR "diagonal speed", 4.4053, 0.001
    ldr d0, [x19, #PL_POS]
    fcmp d0, #0.0
    cset x0, gt
    CHECK "left of south is east", #0
    SPAWN 0.5, 64, 0.5
    TICKS 40, IN_FWD | IN_SPRINT
    FLAG "sprinting", PF_SPRINT, 1
    SPEED "sprint, key released", IN_FWD
    NEAR "sprint speed", 5.612, 0.001
    TICKS 1, IN_BACK
    FLAG "backwards ends a sprint", PF_SPRINT, 0
    SPAWN 0.5, 64, 0.5
    TICKS 2, IN_SNEAK
    TICKS 40, IN_FWD | IN_SNEAK | IN_SPRINT
    SPEED "sneak", IN_FWD | IN_SNEAK
    NEAR "sneak speed", 1.295, 0.001
    FLAG "no sprint while sneaking", PF_SPRINT, 0
    SPAWN 0.5, 64, 0.5
    TICKS 40, IN_FWD | IN_BACK | IN_LEFT | IN_RIGHT
    POSNEAR "opposite keys cancel", 2, 0.5, 0
    FILL -3, 3, 63, 63, 0, 60, B_ICE
    SPAWN 0.5, 64, 0.5
    TICKS 120, IN_FWD
    SPEED "walk on ice", IN_FWD
    NEAR "ice speed", 4.1576, 0.001

    ; ---- jump
    bl reset
    SPAWN 0.5, 64, 0.5
    TICKS 5, 0
    TICKS 1, IN_JUMP
    movi d8, #0
    mov w20, #20
1:  ldr d0, [x19, #PL_POS+8]
    fmax d8, d8, d0
    TICKS 1, 0
    subs w20, w20, #1
    b.ne 1b
    DBL d0, 64
    fsub d0, d8, d0
    VALUE "jump height"
    NEAR "jump height", 1.2522, 0.0001
    FLAG "landed", PF_GROUND, 1
    ; sprint jumping covers more ground than sprinting
    SPAWN 0.5, 64, 0.5
    TICKS 60, IN_FWD | IN_SPRINT | IN_JUMP
    SPEED "sprint jumping", IN_FWD | IN_SPRINT | IN_JUMP
    DBL d1, 6.5
    fcmp d0, d1
    cset x0, gt
    CHECK "sprint jump speed", #0
    ; under a ceiling a held jump repeats every 10 ticks
    FILL -1, 1, 66, 66, -1, 1, B_STONE
    SPAWN 0.5, 64, 0.5
    TICKS 5, 0
    mov w20, #100
    mov w21, #0
1:  ldr w22, [x19, #PL_FLAGS]
    TICKS 1, IN_JUMP
    ldr w9, [x19, #PL_FLAGS]
    bic w9, w22, w9
    and w9, w9, #PF_GROUND
    add w21, w21, w9
    subs w20, w20, #1
    b.ne 1b
    cmp w21, #10
    cset x0, eq
    CHECK "jump cooldown", x21

    ; ---- falling
    SPAWN 0.5, 6000, 0.5
    mov w9, #GM_CREATIVE
    str w9, [x19, #PL_MODE]
    TICKS 900, 0
    ldr d0, [x19, #PL_PREV+8]
    ldr d1, [x19, #PL_POS+8]
    fsub d0, d0, d1
    VALUE "terminal blocks/tick"
    NEAR "terminal velocity", 3.92, 0.00001
.macro DROP what, from, mode, want
    SPAWN 10.5, \from, 10.5
    mov w9, #\mode
    str w9, [x19, #PL_MODE]
    TICKS 100, 0
    POSNEAR "\what: lands", 1, 64, 0
    HEALTH "\what", \want
.endm
    DROP "falling 10", 74, GM_SURVIVAL, 13
    ldr s0, [x19, #PL_FALL]
    fcmp s0, #0.0
    cset x0, eq
    CHECK "fall distance reset", #0
    DROP "falling 3", 67, GM_SURVIVAL, 20
    DROP "falling 4", 68, GM_SURVIVAL, 19
    DROP "falling 23", 87, GM_SURVIVAL, 0
    DROP "falling 40", 104, GM_SURVIVAL, 0
    DROP "creative fall", 104, GM_CREATIVE, 20
    TICKS 1, 0
    ; the dead do not move
    DROP "dead", 104, GM_SURVIVAL, 0
    TICKS 20, IN_FWD | IN_JUMP
    POSNEAR "dead: stays", 2, 10.5, 0
    POSNEAR "dead: no jump", 1, 64, 0

    ; ---- walls and steps
    FILL -10, 40, 64, 66, 10, 10, B_STONE
    SPAWN 0.5, 64, 5.5, -45
    TICKS 60, IN_FWD
    POSNEAR "stopped by the wall", 2, 9.7, 0.0000001
    FLAG "horizontal collision", PF_HCOLLIDE, 1
    SPEED "sliding along a wall", IN_FWD
    NEAR "slide speed", 3.0525, 0.001       ; 4.317 * cos 45
    SPAWN 0.5, 64, 9, 0
    TICKS 5, IN_FWD | IN_SPRINT
    TICKS 1, IN_FWD
    TICKS 1, IN_FWD
    FLAG "a wall ends a sprint", PF_SPRINT, 0
    SPAWN 0.5, 64, 9.6, -85
    TICKS 30, IN_FWD | IN_SPRINT
    TICKS 5, IN_FWD
    FLAG "graze: touching", PF_HCOLLIDE, 1
    FLAG "a graze keeps a sprint", PF_SPRINT, 1
    bl reset
    FILL -1, 1, 64, 64, 4, 40, B_OAK_SLAB
    SPAWN 0.5, 64, 0.5
    TICKS 40, IN_FWD
    POSNEAR "slab climbed", 1, 64.5, 0
    FLAG "on the slab", PF_GROUND, 1
    FILL -1, 1, 64, 64, 4, 40, B_STONE
    SPAWN 0.5, 64, 0.5
    TICKS 40, IN_FWD
    POSNEAR "full block not climbed", 1, 64, 0
    POSNEAR "full block stops", 2, 3.7, 0.0000001
    TICKS 30, IN_FWD | IN_JUMP
    ldr d0, [x19, #PL_POS+16]
    DBL d1, 4.5
    fcmp d0, d1
    cset x0, gt
    CHECK "jumped onto the block", #0

    ; ---- sneaking
    bl reset
    FILL 0, 2, 79, 79, 0, 2, B_STONE
    SPAWN 1.5, 80, 1.5
    TICKS 100, IN_FWD | IN_SNEAK
    POSNEAR "sneak stays up", 1, 80, 0
    ldr d0, [x19, #PL_POS+16]
    VALUE "sneak edge z (< 3.3)"
    NEAR "sneak edge", 3.275, 0.0251
    SPAWN 1.5, 80, 1.5, -45
    TICKS 150, IN_FWD | IN_SNEAK
    POSNEAR "sneak stays on a corner", 1, 80, 0
    SPAWN 1.5, 80, 1.5
    TICKS 100, IN_FWD
    POSNEAR "walking falls off", 1, 64, 0
    SPAWN 0.5, 64, 0.5
    TICKS 1, 0
    TICKS 1, IN_SNEAK
    ldr s0, [x19, #PL_EYE]
    fcvt d0, s0
    NEAR "eye halfway down", 1.445, 0.000001
    ldr s0, [x19, #PL_EYEPREV]
    fcvt d0, s0
    NEAR "eye before", 1.62, 0.000001
    TICKS 30, IN_SNEAK
    ldr s0, [x19, #PL_EYE]
    fcvt d0, s0
    NEAR "eye sneaking", 1.27, 0.000001
    TICKS 1, 0
    FLAG "stands up", PF_SNEAK, 0
    ; 1.5 of room between a slab and a ceiling: crouched even without the key
    FILL -2, 2, 64, 64, -2, 2, B_OAK_SLAB
    FILL -2, 2, 66, 66, -2, 2, B_STONE
    SPAWN 0.5, 64.5, 0.5
    TICKS 2, IN_SNEAK
    TICKS 5, 0
    FLAG "no room to stand", PF_SNEAK, 1

    ; ---- water and lava
    bl reset
    FILL 9, 11, 64, 64, 9, 11, B_WATER
    DROP "falling into water", 104, GM_SURVIVAL, 20
    FLAG "in water", PF_INWATER, 1
    FLAG "eyes above water", PF_EYEWATER, 0
    FILL 0, 6, 64, 73, 0, 6, B_WATER
    SPAWN 3.5, 72, 3.5
    TICKS 60, 0
    ldr d8, [x19, #PL_POS+8]
    TICKS 20, 0
    ldr d0, [x19, #PL_POS+8]
    fsub d0, d8, d0
    VALUE "sinking, 20 ticks"
    NEAR "sinks 0.025 a tick", 0.5, 0.0001
    FLAG "eyes under water", PF_EYEWATER, 1
    TICKS 200, IN_JUMP
    ldr d0, [x19, #PL_POS+8]
    VALUE "floating at (top 74)"
    NEAR "floats at the surface", 73.889, 0.3     ; bobs, 0.175 a tick at most
    SPAWN 3.5, 70, 0.5
    TICKS 40, IN_FWD | IN_SPRINT
    FLAG "sprints under water", PF_SPRINT, 1    ; and swims: t_player_swim.s. sprint.rs can_start
    SPAWN 3.5, 70, 0.5
    TICKS 40, IN_FWD
    FLAG "no sprint without the key", PF_SPRINT, 0
    SPEED "wading under water", IN_FWD
    NEAR "swim speed", 1.96, 0.001          ; 0.02 * 0.98 / 0.2 * 20
    ; a bank as high as the water
    FILL 0, 6, 64, 73, 7, 40, B_STONE
    SPAWN 3.5, 73, 5.5
    TICKS 60, IN_FWD | IN_JUMP
    TICKS 20, 0
    POSNEAR "climbs out on the bank", 1, 74, 0
    ldr d0, [x19, #PL_POS+16]
    fmov d1, #7.0
    fcmp d0, d1
    cset x0, gt
    CHECK "on the bank", #0
    bl reset
    FILL 0, 6, 64, 73, 0, 6, B_LAVA
    SPAWN 3.5, 72, 3.5
    TICKS 40, 0
    ldr d8, [x19, #PL_POS+8]
    TICKS 20, 0
    ldr d0, [x19, #PL_POS+8]
    fsub d0, d8, d0
    NEAR "sinks 0.04 a tick in lava", 0.8, 0.0001
    FLAG "in lava", PF_INLAVA, 1

    ; ---- flight
    bl reset
    SPAWN 0.5, 80, 0.5
    SETFLY
    TICKS 120, IN_FWD
    SPEED "fly", IN_FWD
    NEAR "fly speed", 10.889, 0.001
    POSNEAR "flight holds its height", 1, 80, 0
    SPAWN 0.5, 80, 0.5
    SETFLY
    TICKS 80, IN_FWD | IN_SPRINT
    ldr d0, [x19, #PL_POS+16]
    ldr d1, [x19, #PL_PREV+16]
    fsub d0, d0, d1
    fmov d1, #20.0
    fmul d0, d0, d1
    VALUE "sprint flying m/s"
    NEAR "sprint fly speed", 21.778, 0.02   ; still 0.05% short after 80 ticks
    SPAWN 0.5, 80, 0.5
    SETFLY
    TICKS 30, IN_JUMP
    ldr d0, [x19, #PL_POS+8]
    ldr d1, [x19, #PL_PREV+8]
    fsub d0, d0, d1
    NEAR "rises 0.375 a tick", 0.375, 0.00001
    TICKS 200, IN_SNEAK
    POSNEAR "flies down", 1, 64, 0
    FLAG "landing ends flight", PF_FLY, 0
    HEALTH "no damage from flight", 20

    ; flight begun on the ground (player_init.rs creative_flight_toggle): the jump's 0.42 and the key's 0.05*3, then 0.6 of it
    SPAWN 0.5, 64, 0.5
    TICKS 5, 0
    mov w9, #GM_CREATIVE
    str w9, [x19, #PL_MODE]
    ldr w9, [x19, #PL_FLAGS]
    orr w9, w9, #PF_FLY
    str w9, [x19, #PL_FLAGS]
    TICKS 1, IN_JUMP
    POSNEAR "flight begins with a jump", 1, 64.57, 0.0000001
    FLAG "and goes on", PF_FLY, 1
    ldr d0, [x19, #PL_VEL+8]
    NEAR "its speed", 0.342, 0.0000001
    TICKS 1, IN_JUMP
    POSNEAR "no second jump", 1, 65.062, 0.0000001
    SPAWN 0.5, 64, 0.5
    TICKS 5, 0
    ldr w9, [x19, #PL_FLAGS]
    orr w9, w9, #PF_FLY
    str w9, [x19, #PL_FLAGS]
    TICKS 1, 0
    POSNEAR "without the key no jump", 1, 64, 0

    ; ---- the frame before, missing and unfinished chunks
    SPAWN 0.5, 80, 0.5
    TICKS 3, 0
    ldr d8, [x19, #PL_POS+8]
    TICKS 1, 0
    ldr d0, [x19, #PL_PREV+8]
    fcmp d0, d8
    cset x0, eq
    CHECK "previous position", #0
    SPAWN 1000.5, 80, 0.5
    TICKS 10, IN_FWD
    POSNEAR "still without a chunk", 1, 80, 0
    POSNEAR "still without a chunk, z", 2, 0.5, 0
    mov w0, #0
    mov w1, #0
    bl _world_get_chunk
    mov w9, #CS_GENERATING
    str w9, [x0, #CH_STATE]
    SPAWN 0.5, 80, 0.5
    TICKS 10, IN_FWD
    POSNEAR "still in an unfinished chunk", 1, 80, 0

    CSTR x0, "player"
    bl _t_done
    LEAVE
