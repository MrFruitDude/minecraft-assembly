; The way through the wormhole's throat, dl^2 + rho^2 dOmega^2, in blocks and doubles. Pure: no symbol of the game, so test/t_whway.cpp links it alone.
; A straight way there is l going on evenly while n runs on a great circle, and all he carries turns with n: the exact geodesic and parallel
; transport of a cylinder over a sphere, whatever the length of the step. In his own axes neither his speed nor the direction of n ever change.
;   _whw_move(WS*, const WQ*, d0 part of the tick)       on by that much
;   _whw_rate(const WS*, const WQ*) -> d0                how much l grows in a whole tick, evenly
;   _whw_swap(WS*, const f32 m[12] of _whg_matrix)       the same place, called by the other side
;   _whw_enter(f64 p[3], f64 way[3], d0 rho) -> d0       at which part of his way p + t way meets the sphere from outside, 2: not at all
;   _whw_look(const f64 F[9], f32 {yaw, pitch}, f32 out[3])   degrees: yaw, pitch and roll in the world of what is yaw and pitch in his axes
;   _whw_upright(const f64 F[9], f64 out[3])             the turn that sets him upright
.include "macros.inc"
.include "whway.inc"

; Ldir(x0 out[3], x1 F[9], x2 v[3]): out = F v. Leaf, clobbers d0-d7, d16-d18
Ldir:
    ldp d0, d1, [x2]
    ldr d2, [x2, #16]
    ldp d3, d4, [x1]
    ldp d5, d6, [x1, #16]
    ldp d7, d16, [x1, #32]
    ldp d17, d18, [x1, #48]
    fmul d3, d3, d0
    fmadd d3, d4, d1, d3
    fmadd d3, d5, d2, d3
    fmul d6, d6, d0
    fmadd d6, d7, d1, d6
    fmadd d6, d16, d2, d6
    fmul d17, d17, d0
    fmadd d17, d18, d1, d17
    ldr d18, [x1, #64]
    fmadd d17, d18, d2, d17
    stp d3, d6, [x0]
    str d17, [x0, #16]
    ret

; Lturn(x0 WS*, x1 f64 rotation vector[3], w2 1: n too): F, and n, turned about it
.set LT_R, 0
.set LT_OUT, 72
.set LT_SIZE, 176
Lturn:
    ENTER LT_SIZE
    mov x19, x0
    mov w20, w2
    ldp d8, d9, [x1]
    ldr d10, [x1, #16]
    fmul d0, d8, d8
    fmadd d0, d9, d9, d0
    fmadd d0, d10, d10, d0
    fsqrt d11, d0
    fcmp d11, #0.0
    b.eq 9f
    fmov d0, d11
    bl ___sincos_stret                  ; d0 sine, d1 cosine
    fdiv d8, d8, d11
    fdiv d9, d9, d11
    fdiv d10, d10, d11
    fmov d2, #0.5                       ; 1 - cos without loss
    fmul d2, d2, d11
    fmov d12, d0
    fmov d13, d1
    fmov d0, d2
    bl _sin
    fmul d0, d0, d0
    fadd d14, d0, d0
    fmov d15, #1.0
    fmul d0, d8, d8                     ; R = cos + sin [k]x + (1 - cos) k k'
    fmadd d0, d0, d14, d13
    fmul d1, d8, d9
    fmul d1, d1, d14
    fmul d2, d10, d12
    fsub d3, d1, d2                     ; 01
    fadd d4, d1, d2                     ; 10
    fmul d1, d8, d10
    fmul d1, d1, d14
    fmul d2, d9, d12
    fadd d5, d1, d2                     ; 02
    fsub d6, d1, d2                     ; 20
    fmul d1, d9, d10
    fmul d1, d1, d14
    fmul d2, d8, d12
    fsub d7, d1, d2                     ; 12
    fadd d16, d1, d2                    ; 21
    fmul d1, d9, d9
    fmadd d1, d1, d14, d13
    fmul d2, d10, d10
    fmadd d2, d2, d14, d13
    stp d0, d3, [sp]
    stp d5, d4, [sp, #16]
    stp d1, d7, [sp, #32]
    stp d6, d16, [sp, #48]
    str d2, [sp, #64]
    mov w21, #0
1:  add x9, x19, x21, lsl #3
    ldr d0, [x9, #WS_F]                 ; a column
    ldr d1, [x9, #WS_F+24]
    ldr d2, [x9, #WS_F+48]
    add x2, sp, #LT_OUT
    stp d0, d1, [x2]
    str d2, [x2, #16]
    mov x0, x2
    mov x1, sp
    bl Ldir
    ldp d0, d1, [sp, #LT_OUT]
    ldr d2, [sp, #LT_OUT+16]
    add x9, x19, x21, lsl #3
    str d0, [x9, #WS_F]
    str d1, [x9, #WS_F+24]
    str d2, [x9, #WS_F+48]
    add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    cbz w20, 9f
    add x0, x19, #WS_N
    mov x1, sp
    add x2, x19, #WS_N
    bl Ldir
    ldp d0, d1, [x19, #WS_N]
    ldr d2, [x19, #WS_N+16]
    fmul d3, d0, d0
    fmadd d3, d1, d1, d3
    fmadd d3, d2, d2, d3
    fsqrt d3, d3
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    stp d0, d1, [x19, #WS_N]
    str d2, [x19, #WS_N+16]
9:  LEAVE

; Lstep(x0 WS*, x1 WQ*, x2 f64 out[3]) -> d0 how much l grows, out the turn, both for a whole tick
Lstep:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, sp
    add x1, x19, #WS_F
    add x2, x20, #WQ_V
    bl Ldir
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    ldp d3, d4, [x19, #WS_N]
    ldr d5, [x19, #WS_N+16]
    ldr d6, [x20, #WQ_RHO]
    ldr w9, [x20, #WQ_WALK]
    cbz w9, 1f
    ; on his feet: as far as he goes, but level, on the circle of his height
    fmul d7, d0, d0
    fmadd d7, d2, d2, d7
    fmul d16, d1, d1
    fadd d16, d16, d7
    movi d1, #0
    fcmp d7, #0.0
    b.eq 2f
    fdiv d16, d16, d7
    fsqrt d16, d16
    fmul d0, d0, d16
    fmul d2, d2, d16
2:  fmul d7, d3, d3
    fmadd d7, d5, d5, d7
    fsqrt d7, d7
    fdiv d3, d3, d7
    fdiv d5, d5, d7
    movi d4, #0
    fmul d6, d6, d7
1:  fmul d7, d0, d3
    fmadd d7, d1, d4, d7
    fmadd d7, d2, d5, d7                ; along n: l
    fmul d16, d4, d2                    ; n x way / rho
    fmsub d16, d5, d1, d16
    fmul d17, d5, d0
    fmsub d17, d3, d2, d17
    fmul d18, d3, d1
    fmsub d18, d4, d0, d18
    fdiv d16, d16, d6
    fdiv d17, d17, d6
    fdiv d18, d18, d6
    stp d16, d17, [x21]
    str d18, [x21, #16]
    fmov d0, d7
    LEAVE

FN _whw_rate
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    add x2, sp, #16
    bl Lstep
    ldp x29, x30, [sp], #48
    ret

FN _whw_move
    ENTER 32
    fmov d8, d0
    mov x19, x0
    mov x20, x1
    mov x2, sp
    bl Lstep
    ldr d1, [x19, #WS_L]
    fmadd d1, d0, d8, d1
    str d1, [x19, #WS_L]
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fmul d0, d0, d8
    fmul d1, d1, d8
    fmul d2, d2, d8
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x0, x19
    mov x1, sp
    mov w2, #1
    bl Lturn
    ldr w9, [x20, #WQ_WALK]
    cbz w9, 1f
    ldr d0, [x19, #WS_N+8]
    bl _asin
    ldr d1, [x20, #WQ_DE]
    fmadd d0, d1, d8, d0
    bl ___sincos_stret
    ldr d2, [x19, #WS_N]
    ldr d3, [x19, #WS_N+16]
    fmul d4, d2, d2
    fmadd d4, d3, d3, d4
    fsqrt d4, d4
    fdiv d1, d1, d4
    fmul d2, d2, d1
    fmul d3, d3, d1
    stp d2, d0, [x19, #WS_N]
    str d3, [x19, #WS_N+16]
1:  ldp d0, d1, [x20, #WQ_UP]
    ldr d2, [x20, #WQ_UP+16]
    fmul d0, d0, d8
    fmul d1, d1, d8
    fmul d2, d2, d8
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x0, x19
    mov x1, sp
    mov w2, #0
    bl Lturn
    LEAVE

; What goes outwards here goes inwards there: for directions the matrix, which has the determinant -1, comes after a mirror across n
; Lm(x0 f64[3], x1 f32 m[12]): by the matrix. Leaf
Lm: ldp d0, d1, [x0]
    ldr d2, [x0, #16]
.irp r, 0, 1, 2
    ldr s3, [x1, #4*\r]
    ldr s4, [x1, #16+4*\r]
    ldr s5, [x1, #32+4*\r]
    fcvt d3, s3
    fcvt d4, s4
    fcvt d5, s5
    fmul d3, d3, d0
    fmadd d3, d4, d1, d3
    fmadd d3, d5, d2, d3
    str d3, [x0, #8*\r]
.endr
    ret
FN _whw_swap
    ENTER 32
    mov x19, x0
    mov x20, x1
    ldr d0, [x19, #WS_L]
    fneg d0, d0
    str d0, [x19, #WS_L]
    mov w21, #0
1:  add x22, x19, x21, lsl #3
    ldr d0, [x22, #WS_F]
    ldr d1, [x22, #WS_F+24]
    ldr d2, [x22, #WS_F+48]
    ldp d3, d4, [x19, #WS_N]
    ldr d5, [x19, #WS_N+16]
    fmul d6, d0, d3
    fmadd d6, d1, d4, d6
    fmadd d6, d2, d5, d6
    fadd d6, d6, d6
    fmsub d0, d6, d3, d0
    fmsub d1, d6, d4, d1
    fmsub d2, d6, d5, d2
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x0, sp
    mov x1, x20
    bl Lm
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    str d0, [x22, #WS_F]
    str d1, [x22, #WS_F+24]
    str d2, [x22, #WS_F+48]
    add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    add x0, x19, #WS_N
    mov x1, x20
    bl Lm
    LEAVE

FN _whw_enter
    ldp d1, d2, [x0]
    ldr d3, [x0, #16]
    ldp d4, d5, [x1]
    ldr d6, [x1, #16]
    fmul d16, d1, d4
    fmadd d16, d2, d5, d16
    fmadd d16, d3, d6, d16              ; p . way
    fmul d17, d4, d4
    fmadd d17, d5, d5, d17
    fmadd d17, d6, d6, d17
    fmul d18, d1, d1
    fmadd d18, d2, d2, d18
    fmadd d18, d3, d3, d18
    fsqrt d18, d18                      ; how far he is
    fsub d19, d18, d0
    fadd d20, d18, d0
    fcmp d16, #0.0                      ; only inwards
    b.pl 8f
    movi d7, #0                         ; on it but for a rounding: now
    MOV64 x9, 0x3e45798ee2308c3a        ; 1e-8
    fmov d21, x9
    fabs d22, d19
    fcmp d22, d21
    b.ls 7f
    fcmp d19, #0.0                      ; he is within: not this way
    b.mi 8f
    fmul d19, d19, d20                  ; p^2 - rho^2
    fmul d20, d16, d16
    fmsub d20, d17, d19, d20
    fcmp d20, #0.0
    b.mi 8f
    fsqrt d20, d20
    fsub d20, d20, d16
    fdiv d7, d19, d20                   ; the nearer root, without cancellation
    fmov d21, #1.0
    fcmp d7, d21
    b.hi 8f
7:  fmov d0, d7
    ret
8:  fmov d0, #2.0
    ret

.set LK_F, 0                            ; f64[3] forwards, up, right
.set LK_U, 24
.set LK_R, 48
.set LK_SIZE, 80
.macro RAD d
    MOV64 x9, 0x3f91df46a2529d39        ; pi / 180
    fmov d31, x9
    fmul \d, \d, d31
.endm
FN _whw_look
    ENTER LK_SIZE
    mov x19, x0
    mov x20, x2
    ldp s0, s1, [x1]
    fcvt d8, s0
    fcvt d0, s1
    RAD d0
    bl ___sincos_stret
    fmov d10, d0                        ; of the pitch
    fmov d11, d1
    fmov d0, d8
    RAD d0
    bl ___sincos_stret
    fmov d8, d0                         ; of the yaw
    fmov d9, d1
    fnmul d0, d8, d11                   ; as _mat_view's rows
    fneg d1, d10
    fmul d2, d9, d11
    stp d0, d1, [sp, #LK_F]
    str d2, [sp, #LK_F+16]
    fnmul d0, d8, d10
    fmul d2, d9, d10
    stp d0, d11, [sp, #LK_U]
    str d2, [sp, #LK_U+16]
    fneg d0, d9
    fneg d2, d8
    movi d7, #0
    stp d0, d7, [sp, #LK_R]
    str d2, [sp, #LK_R+16]
.irp o, LK_F, LK_U, LK_R
    add x0, sp, #\o
    mov x1, x19
    mov x2, x0
    bl Ldir
.endr
    ldp d8, d9, [sp, #LK_F]
    ldr d10, [sp, #LK_F+16]
    fmul d0, d8, d8
    fmadd d0, d10, d10, d0
    fsqrt d11, d0                       ; the cosine of the pitch there
    MOV64 x9, 0x3e7ad7f29abcaf48        ; 1e-7
    fmov d0, x9
    fcmp d11, d0
    b.hi 1f
    ; straight up or down: what is up on the screen says the yaw
    ldr d8, [sp, #LK_U]
    ldr d10, [sp, #LK_U+16]
    fcmp d9, #0.0
    b.mi 1f
    fneg d8, d8
    fneg d10, d10
1:  fneg d0, d8
    fmov d1, d10
    bl _atan2
    fmov d12, d0
    fneg d0, d9
    fmov d1, d11
    bl _atan2
    fmov d13, d0
    bl ___sincos_stret
    fmov d10, d0
    fmov d11, d1
    fmov d0, d12
    bl ___sincos_stret
    ldp d2, d3, [sp, #LK_R]
    ldr d4, [sp, #LK_R+16]
    fmul d5, d2, d1                     ; along the right of a level view, and its up
    fmadd d5, d4, d0, d5
    fneg d5, d5
    fmul d6, d4, d1
    fmsub d6, d2, d0, d6
    fmul d6, d6, d10
    fmadd d6, d3, d11, d6
    fmov d0, d6
    fmov d1, d5
    bl _atan2
    MOV64 x9, 0x404ca5dc1a63c1f8        ; 180 / pi
    fmov d1, x9
    fmul d0, d0, d1
    fmul d12, d12, d1
    fmul d13, d13, d1
    fcvt s0, d0
    fcvt s1, d12
    fcvt s2, d13
    stp s1, s2, [x20]
    str s0, [x20, #8]
    LEAVE

FN _whw_upright
    ENTER
    mov x19, x1
    ldr d8, [x0, #8]                    ; F's second column: where his up is
    ldr d0, [x0, #32]
    ldr d9, [x0, #56]
    fmul d1, d8, d8
    fmadd d1, d9, d9, d1
    fsqrt d10, d1
    fmov d1, d0
    fmov d0, d10
    bl _atan2
    MOV64 x9, 0x3d719799812dea11        ; 1e-12
    fmov d1, x9
    fcmp d10, d1
    movi d7, #0
    b.hi 1f
    fcmp d0, d1                         ; upright, or on his head: over any axis
    fcsel d0, d0, d7, hi
    stp d0, d7, [x19]
    str d7, [x19, #16]
    b 9f
1:  fdiv d0, d0, d10
    fnmul d1, d9, d0
    fmul d2, d8, d0
    stp d1, d7, [x19]
    str d2, [x19, #16]
9:  LEAVE
