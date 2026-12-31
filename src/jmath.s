; Horizon's exact float math (table sine, floor, look vector, input vector) and the camera
; matrices. Everything is reentrant once _jm_init has run.
; Matrices are 16 floats, column-major, applied to column vectors.
.include "macros.inc"

.zerofill __DATA,__bss,Lsine_table,262144,6

.section __TEXT,__literal8,8byte_literals
.p2align 3
Lscale:     .double 10430.378350470453  ; table entries per radian, trig.rs SCALE
L16384:     .double 16384.0             ; a quarter turn in table entries
Lepsilon:   .double 1.0e-7              ; input_vector's threshold on the squared length
L180:       .double 180.0
.text
.set DEG_TO_RAD_BITS, 0x3c8efa35
.set PI_BITS, 0x40490fdb

; d = one of the literals above. Clobbers x17.
.macro LITD d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm

; Number n: s<n> = table sine of d<n>. Needs x9 = table, d6 = SCALE, d7 = 0.5. Clobbers x10, d5.
; Negative and NaN angles negate the entry, so -tiny gives -0.0, as in trig.rs.
.macro TSIN n
    fabs d5, d\n
    fmul d5, d5, d6
    fadd d5, d5, d7
    fcvtzs x10, d5
    and x10, x10, #0xffff
    fcmp d\n, #0.0
    ldr s\n, [x9, x10, lsl #2]
    fneg s5, s\n
    fcsel s\n, s\n, s5, ge
.endm
; Number n: s<n> = table cosine of d<n>. Also needs d4 = 16384.0. The two additions stay separate.
.macro TCOS n
    fabs d5, d\n
    fmul d5, d5, d6
    fadd d5, d5, d4
    fadd d5, d5, d7
    fcvtzs x10, d5
    and x10, x10, #0xffff
    ldr s\n, [x9, x10, lsl #2]
.endm
.macro TRIG_CONSTANTS
    ADR x9, Lsine_table
    LITD d6, Lscale
    fmov d7, #0.5
.endm

; _jm_init(): fills the sine table. Main thread, once, before anything else here.
FN _jm_init
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d8, [sp, #32]
    ADR x19, Lsine_table
    mov w20, #0
    LITD d8, Lscale
1:  ucvtf d0, w20
    fdiv d0, d0, d8
    bl _sin
    fcvt s0, d0
    str s0, [x19, w20, uxtw #2]
    add w20, w20, #1
    cmp w20, #16, lsl #12
    b.ne 1b
    ; The four cardinal entries are pinned: 0, 1, 0, -1.
    fmov s0, #1.0
    fmov s1, #-1.0
    str wzr, [x19]
    add x9, x19, #16, lsl #12       ; 65536 bytes = 16384 entries further
    str s0, [x9]
    add x9, x9, #16, lsl #12
    str wzr, [x9]
    add x9, x9, #16, lsl #12
    str s1, [x9]
    ldr d8, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _jm_sin(d0 radians) -> s0
FN _jm_sin
    TRIG_CONSTANTS
    TSIN 0
    ret

; _jm_cos(d0 radians) -> s0
FN _jm_cos
    TRIG_CONSTANTS
    LITD d4, L16384
    TCOS 0
    ret

; _jm_floor(d0) -> w0, saturating, NaN gives 0
FN _jm_floor
    fcvtms w0, d0
    ret

; _jm_floor64(d0) -> x0, saturating, NaN gives 0
FN _jm_floor64
    fcvtms x0, d0
    ret

; _jm_look(double out[3], s0 pitch, s1 yaw): unit look vector, degrees.
; f32 throughout, widened only for the table lookups and the result.
FN _jm_look
    TRIG_CONSTANTS
    LITD d4, L16384
    MOV32 w11, DEG_TO_RAD_BITS
    MOV32 w12, PI_BITS
    fmov s16, w11
    fmov s17, w12
    fneg s1, s1                     ; yaw radians = -yaw * DEG_TO_RAD - PI
    fmul s1, s1, s16
    fsub s1, s1, s17
    fneg s0, s0                     ; pitch radians = -pitch * DEG_TO_RAD
    fmul s0, s0, s16
    fcvt d1, s1
    fcvt d0, s0
    fmov d2, d1
    fmov d3, d0
    TCOS 1                          ; cy
    TSIN 2                          ; sy
    TCOS 3
    TSIN 0                          ; sp, the y component
    fneg s3, s3                     ; cp = -cos(pitch)
    fmul s2, s2, s3
    fmul s1, s1, s3
    fcvt d2, s2
    fcvt d0, s0
    fcvt d1, s1
    stp d2, d0, [x0]
    str d1, [x0, #16]
    ret

; _jm_input_vector(double out[3], const double in[3], s0 speed, s1 yaw degrees)
; Scales the movement input by speed and turns it by yaw. Tiny input gives +0, input longer
; than 1 is normalized first.
FN _jm_input_vector
    ldp d16, d17, [x1]
    ldr d18, [x1, #16]
    fmul d19, d16, d16
    fmul d20, d17, d17
    fmul d21, d18, d18
    fadd d19, d19, d20
    fadd d19, d19, d21              ; squared length
    LITD d20, Lepsilon
    fcmp d19, d20
    b.mi 2f                         ; false for NaN, which passes through like in Rust
    fmov d20, #1.0
    fcmp d19, d20
    b.le 1f                         ; NaN goes the same way as 'not above 1'
    fsqrt d19, d19                  ; above 1, so normalize()'s own zero case cannot happen
    fdiv d16, d16, d19
    fdiv d17, d17, d19
    fdiv d18, d18, d19
1:  fcvt d0, s0
    fmul d16, d16, d0
    fmul d17, d17, d0
    fmul d18, d18, d0
    MOV32 w11, DEG_TO_RAD_BITS
    fmov s2, w11
    fmul s1, s1, s2
    fcvt d1, s1
    fmov d2, d1
    TRIG_CONSTANTS
    LITD d4, L16384
    TSIN 1
    TCOS 2
    fcvt d1, s1                     ; sin
    fcvt d2, s2                     ; cos
    fmul d3, d16, d2                ; x*cos - z*sin
    fmul d4, d18, d1
    fsub d3, d3, d4
    fmul d5, d18, d2                ; z*cos + x*sin
    fmul d6, d16, d1
    fadd d5, d5, d6
    stp d3, d17, [x0]
    str d5, [x0, #16]
    ret
2:  stp xzr, xzr, [x0]
    str xzr, [x0, #16]
    ret

; _mat_mul(float out[16], a, b): out = a*b. out may be a or b.
FN _mat_mul
    ld1 {v0.4s-v3.4s}, [x1]
    ld1 {v4.4s-v7.4s}, [x2]
    ; Each result column is a's columns weighted by one column of b.
.macro MULCOL o, b
    fmul v\o\().4s, v0.4s, v\b\().s[0]
    fmla v\o\().4s, v1.4s, v\b\().s[1]
    fmla v\o\().4s, v2.4s, v\b\().s[2]
    fmla v\o\().4s, v3.4s, v\b\().s[3]
.endm
    MULCOL 16, 4
    MULCOL 17, 5
    MULCOL 18, 6
    MULCOL 19, 7
    st1 {v16.4s-v19.4s}, [x0]
    ret

; _mat_inverse(float out[16], m): adjugate over determinant, computed in f64 because a
; projection with a far plane loses too much in f32. out may be m. A singular m gives inf/NaN.
FN _mat_inverse
    stp d8, d9, [sp, #-64]!
    stp d10, d11, [sp, #16]
    stp d12, d13, [sp, #32]
    stp d14, d15, [sp, #48]
    ; d16-d31 = m[0..15], written below as a[i][j] = m[4i+j]
    ldp q0, q1, [x1]
    ldp q2, q3, [x1, #32]
.macro WIDEN q, a, b, c, d
    fcvtl v\a\().2d, v\q\().2s
    fcvtl2 v\c\().2d, v\q\().4s
    mov d\b, v\a\().d[1]
    mov d\d, v\c\().d[1]
.endm
    WIDEN 0, 16, 17, 18, 19
    WIDEN 1, 20, 21, 22, 23
    WIDEN 2, 24, 25, 26, 27
    WIDEN 3, 28, 29, 30, 31
    ; r = p*q - s*t
.macro DET2 r, p, q, s, t
    fmul d\r, d\p, d\q
    fmsub d\r, d\s, d\t, d\r
.endm
    DET2 0, 16, 21, 20, 17          ; s0..s5 in d0-d5: 2x2 minors of rows 0 and 1
    DET2 1, 16, 22, 20, 18
    DET2 2, 16, 23, 20, 19
    DET2 3, 17, 22, 21, 18
    DET2 4, 17, 23, 21, 19
    DET2 5, 18, 23, 22, 19
    DET2 8, 24, 29, 28, 25          ; c0..c5 in d8-d13: of rows 2 and 3
    DET2 9, 24, 30, 28, 26
    DET2 10, 24, 31, 28, 27
    DET2 11, 25, 30, 29, 26
    DET2 12, 25, 31, 29, 27
    DET2 13, 26, 31, 30, 27
    fmul d6, d0, d13                ; det = s0c5 - s1c4 + s2c3 + s3c2 - s4c1 + s5c0
    fmsub d6, d1, d12, d6
    fmadd d6, d2, d11, d6
    fmadd d6, d3, d10, d6
    fmsub d6, d4, d9, d6
    fmadd d6, d5, d8, d6
    fmov d7, #1.0
    fdiv d14, d7, d6                ; +1/det and -1/det give the checkerboard signs
    fneg d15, d14
    ; out[i] = (x*sx - y*sy + z*sz) * sign/det
.macro COF i, sign, x, sx, y, sy, z, sz
    fmul d6, d\x, d\sx
    fmsub d6, d\y, d\sy, d6
    fmadd d6, d\z, d\sz, d6
    fmul d6, d6, d\sign
    fcvt s6, d6
    str s6, [x0, #4*\i]
.endm
    COF 0, 14, 21, 13, 22, 12, 23, 11
    COF 1, 15, 17, 13, 18, 12, 19, 11
    COF 2, 14, 29, 5, 30, 4, 31, 3
    COF 3, 15, 25, 5, 26, 4, 27, 3
    COF 4, 15, 20, 13, 22, 10, 23, 9
    COF 5, 14, 16, 13, 18, 10, 19, 9
    COF 6, 15, 28, 5, 30, 2, 31, 1
    COF 7, 14, 24, 5, 26, 2, 27, 1
    COF 8, 14, 20, 12, 21, 10, 23, 8
    COF 9, 15, 16, 12, 17, 10, 19, 8
    COF 10, 14, 28, 4, 29, 2, 31, 0
    COF 11, 15, 24, 4, 25, 2, 27, 0
    COF 12, 15, 20, 11, 21, 9, 22, 8
    COF 13, 14, 16, 11, 17, 9, 18, 8
    COF 14, 15, 28, 3, 29, 1, 30, 0
    COF 15, 14, 24, 3, 25, 1, 26, 0
    ldp d10, d11, [sp, #16]
    ldp d12, d13, [sp, #32]
    ldp d14, d15, [sp, #48]
    ldp d8, d9, [sp], #64
    ret

; _mat_perspective(float out[16], s0 fovy radians, s1 aspect, s2 near, s3 far)
; Right-handed (view space looks along -Z), z/w is 1 at near and 0 at far. far may be infinite.
FN _mat_perspective
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    stp d8, d9, [sp, #24]
    str d10, [sp, #40]
    mov x19, x0
    fcvt d8, s1
    fcvt d9, s2
    fcvt d10, s3
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    bl _tan
    fmov d1, #1.0
    fdiv d0, d1, d0                 ; y scale = 1/tan(fovy/2)
    fdiv d2, d0, d8                 ; x scale = y scale / aspect
    ; clip z = A*z + B, clip w = -z: B = n*f/(f-n) = n/(1 - n/f), A = n/(f-n) = B/f
    fdiv d3, d9, d10
    fsub d3, d1, d3
    fdiv d3, d9, d3
    fdiv d4, d3, d10
    fcvt s0, d0
    fcvt s2, d2
    fcvt s3, d3
    fcvt s4, d4
    fmov s5, #-1.0
    movi v6.2d, #0
    stp q6, q6, [x19]
    stp q6, q6, [x19, #32]
    str s2, [x19]
    str s0, [x19, #20]
    stp s4, s5, [x19, #40]
    str s3, [x19, #56]
    ldr x19, [sp, #16]
    ldp d8, d9, [sp, #24]
    ldr d10, [sp, #40]
    ldp x29, x30, [sp], #48
    ret

; _mat_view(float out[16], s0 pitch, s1 yaw degrees): world to view rotation. Rows are
;   right = (-cy, 0, -sy)   up = (-sy*sp, cp, cy*sp)   back = (sy*cp, sp, -cy*cp)
; It uses libm's smooth sine, not the table, so the camera turns without steps. sincospi is exact at multiples of 90 degrees.
FN _mat_view
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    stp d8, d9, [sp, #24]
    str d10, [sp, #40]
    mov x19, x0
    LITD d10, L180
    fcvt d8, s1
    fcvt d0, s0
    fdiv d0, d0, d10
    bl ___sincospi_stret            ; d0 = sin, d1 = cos
    fdiv d2, d8, d10
    fmov d8, d0                     ; sp
    fmov d9, d1                     ; cp
    fmov d0, d2
    bl ___sincospi_stret            ; d0 = sy, d1 = cy
    fneg d2, d1
    fnmul d3, d0, d8
    fmul d4, d0, d9
    fcvt s2, d2
    fcvt s3, d3
    fcvt s4, d4
    stp s2, s3, [x19]               ; column 0: right.x, up.x, back.x, 0
    str s4, [x19, #8]
    str wzr, [x19, #12]
    fcvt s5, d9
    fcvt s6, d8
    str wzr, [x19, #16]             ; column 1: 0, cp, sp, 0
    stp s5, s6, [x19, #20]
    str wzr, [x19, #28]
    fneg d2, d0
    fmul d3, d1, d8
    fnmul d4, d1, d9
    fcvt s2, d2
    fcvt s3, d3
    fcvt s4, d4
    stp s2, s3, [x19, #32]          ; column 2: right.z, up.z, back.z, 0
    str s4, [x19, #40]
    fmov s5, #1.0
    str wzr, [x19, #44]
    stp xzr, xzr, [x19, #48]        ; column 3: 0, 0, 0, 1
    str s5, [x19, #60]
    ldr x19, [sp, #16]
    ldp d8, d9, [sp, #24]
    ldr d10, [sp, #40]
    ldp x29, x30, [sp], #48
    ret

; _frustum_extract(float out[24], const float viewproj[16])
; Planes left, right, bottom, top, near, far as a,b,c,d. a*x+b*y+c*z+d >= 0 is inside.
; Not normalized: only the sign is meaningful, not the distance.
FN _frustum_extract
    ld4 {v0.4s-v3.4s}, [x1]         ; the four rows
    fadd v16.4s, v3.4s, v0.4s       ; -w <= x <= w
    fsub v17.4s, v3.4s, v0.4s
    fadd v18.4s, v3.4s, v1.4s       ; -w <= y <= w
    fsub v19.4s, v3.4s, v1.4s
    fsub v20.4s, v3.4s, v2.4s       ; z <= w is the near plane, depth is reversed
    st1 {v16.4s-v19.4s}, [x0], #64
    stp q20, q2, [x0]               ; z >= 0 is the far plane
    ret

; _frustum_box(const float planes[24], const float min[3], const float max[3]) -> w0
; 0 only when the whole box is outside one plane. Boxes near a frustum corner can pass.
FN _frustum_box
    ldp s0, s1, [x1]
    ldr s2, [x1, #8]
    ldp s3, s4, [x2]
    ldr s5, [x2, #8]
    ; Each plane is tested at the box corner farthest along its normal, which is the larger of
    ; the two products on every axis. Planes 0-3 go in 4 lanes, 4 and 5 in 2 lanes.
    ld4 {v16.4s-v19.4s}, [x0], #64
    ld4 {v20.2s-v23.2s}, [x0]
.macro FARTHEST sum, abc, lo, hi, w
    fmul v6.\w, v\abc\().\w, v\lo\().s[0]
    fmul v7.\w, v\abc\().\w, v\hi\().s[0]
    fmax v6.\w, v6.\w, v7.\w
    fadd v\sum\().\w, v\sum\().\w, v6.\w
.endm
    FARTHEST 19, 16, 0, 3, 4s
    FARTHEST 19, 17, 1, 4, 4s
    FARTHEST 19, 18, 2, 5, 4s
    FARTHEST 23, 20, 0, 3, 2s
    FARTHEST 23, 21, 1, 4, 2s
    FARTHEST 23, 22, 2, 5, 2s
    fcmlt v19.4s, v19.4s, #0.0
    fcmlt v23.2s, v23.2s, #0.0
    umaxv s19, v19.4s
    fmov w9, s19
    fmov x10, d23
    orr x9, x9, x10
    cmp x9, #0
    cset w0, eq
    ret
