; Tests for src/jmath.s: hand cases first, then the Horizon fixtures (SKIP while they are missing).
;   tools/t.sh jmath
.include "test.inc"

; Check n records at x19 (x20 = one past the last one) with the body between RECORDS and ENDRECORDS.
; x19 = record, x21 = index.
.macro RECORDS
    mov x21, #0
90: cmp x19, x20
    b.hs 91f
.endm
.macro ENDRECORDS size
    add x19, x19, #\size
    add x21, x21, #1
    b 90b
91:
.endm
; x0 = 1 if the 64-bit (or 32-bit) values a and b are the same bits
.macro SAME a, b
    cmp \a, \b
    cset x0, eq
.endm
; Runs a record checker over the hand cases between two labels
.macro CASES fn, label
    ADR x0, \label
    ADR x1, \label\()_end
    bl \fn
.endm
; Runs a record checker over a fixture
.macro FIXTURE fn, name, size
    ADR x0, \fn
    CSTR x1, "\name"
    CSTR x2, "test/fixtures/\name"
    mov x3, #\size
    bl run_fixture
.endm
; _t_near on two float arrays
.macro NEAR a, b, count, eps, name
    ADR x0, \a
    ADR x1, \b
    mov x2, #\count
    ADR x3, \eps
    CSTR x4, "\name"
    bl near
.endm

; run_fixture(checker, name, path, record size): checker(begin, end), or prints SKIP
run_fixture:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x3
    mov x0, x2
    add x1, sp, #16
    bl _rt_read_file
    cbz x0, 8f
    mov x22, x0
    ldr x23, [sp, #16]
    udiv x9, x23, x21               ; whole records only, and at least one
    msub x10, x9, x21, x23
    cmp x9, #0
    ccmp x10, #0, #0, ne
    cset x0, eq
    CHECK "fixture size", x23
    udiv x9, x23, x21
    stp x20, x9, [sp]
    CSTR x0, "ran %s: %ld records\n"
    bl _printf
    mov x0, x22
    add x1, x22, x23
    blr x19
    mov x0, x22
    bl _free
    b 9f
8:  str x20, [sp]
    CSTR x0, "SKIP %s\n"
    bl _printf
9:  LEAVE

; near(a, b, count, const float *eps, name)
near:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr s8, [x3]
    mov x22, x4
    mov x23, #0
1:  ldr s0, [x19, x23, lsl #2]
    ldr s1, [x20, x23, lsl #2]
    fabd s0, s0, s1
    fcmp s0, s8
    cset x0, ls                     ; false for NaN
    mov x1, x22
    mov x2, x23
    bl _t_check
    add x23, x23, #1
    cmp x23, x21
    b.ne 1b
    LEAVE

; xform(float out[4], m, s0 x, s1 y, s2 z): m * (x,y,z,1), written without NEON so that it does
; not share a mistake with _mat_mul
xform:
    mov x9, #4
1:  ldr s3, [x1]
    ldr s4, [x1, #16]
    ldr s5, [x1, #32]
    ldr s6, [x1, #48]
    fmadd s6, s3, s0, s6
    fmadd s6, s4, s1, s6
    fmadd s6, s5, s2, s6
    str s6, [x0], #4
    add x1, x1, #4
    subs x9, x9, #1
    b.ne 1b
    ret

; ---- record checkers, called as fn(begin, end), layouts as in docs/FIXTURES.md ----
check_table:
    ENTER
    mov x19, x0
    mov x20, x1
    sub x0, x1, x0
    cmp x0, #64, lsl #12
    cset x0, eq
    CHECK "sine_table size", #0
    ; The table is private. The angle i / SCALE reads entry i back.
    RECORDS
    ucvtf d0, x21
    ADR x9, Lscale
    ldr d1, [x9]
    fdiv d0, d0, d1
    CKCALL _jm_sin
    fmov w9, s0
    ldr w10, [x19]
    SAME w9, w10
    CHECK "sine table", x21
    ENDRECORDS 4
    LEAVE
check_trig:
    ENTER
    mov x19, x0
    mov x20, x1
    RECORDS
    ldr d0, [x19]
    CKCALL _jm_sin
    fmov w9, s0
    ldr w10, [x19, #8]
    SAME w9, w10
    CHECK "sin", x21
    ldr d0, [x19]
    CKCALL _jm_cos
    fmov w9, s0
    ldr w10, [x19, #12]
    SAME w9, w10
    CHECK "cos", x21
    ENDRECORDS 16
    LEAVE
check_floor:
    ENTER
    mov x19, x0
    mov x20, x1
    RECORDS
    ldr d0, [x19]
    CKCALL _jm_floor
    ldr w10, [x19, #8]
    SAME w0, w10
    CHECK "floor", x21
    ENDRECORDS 16
    LEAVE
check_floor64:
    ENTER
    mov x19, x0
    mov x20, x1
    RECORDS
    ldr d0, [x19]
    CKCALL _jm_floor64
    ldr x10, [x19, #8]
    SAME x0, x10
    CHECK "floor64", x21
    ENDRECORDS 16
    LEAVE
; Compares three doubles at sp with the ones at x19 + offset
.macro SAME3 offset, name
    ldp x9, x10, [sp]
    ldr x11, [sp, #16]
    ldp x12, x13, [x19, #\offset]
    ldr x14, [x19, #\offset + 16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    cset x0, eq
    CHECK "\name", x21
.endm
check_look:
    ENTER 32
    mov x19, x0
    mov x20, x1
    RECORDS
    mov x0, sp
    ldp s0, s1, [x19]
    CKCALL _jm_look
    SAME3 8, "look"
    ENDRECORDS 32
    LEAVE
check_input:
    ENTER 32
    mov x19, x0
    mov x20, x1
    RECORDS
    mov x0, sp
    mov x1, x19
    ldp s0, s1, [x19, #24]
    CKCALL _jm_input_vector
    SAME3 32, "input_vector"
    ENDRECORDS 56
    LEAVE

; ---- matrices ----
.zerofill __DATA,__bss,M1,64,4
.zerofill __DATA,__bss,M2,64,4
.zerofill __DATA,__bss,M3,64,4
.zerofill __DATA,__bss,PLANES,96,4

test_mul:
    ENTER
.macro COPYM dst, src
    ADR x9, \dst
    ADR x10, \src
    ldp q0, q1, [x10]
    ldp q2, q3, [x10, #32]
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
.endm
.macro MUL out, a, b
    ADR x0, \out
    ADR x1, \a
    ADR x2, \b
    CKCALL _mat_mul
.endm
    MUL M1, La, Lb
    NEAR M1, Lab, 16, Lzero, "mul"
    COPYM M1, La
    MUL M1, M1, Lb
    NEAR M1, Lab, 16, Lzero, "mul out=a"
    COPYM M1, Lb
    MUL M1, La, M1
    NEAR M1, Lab, 16, Lzero, "mul out=b"
    COPYM M1, La
    MUL M1, M1, M1
    NEAR M1, Laa, 16, Lzero, "mul all one matrix"
    LEAVE

.macro PERSP out, params
    ADR x0, \out
    ADR x9, \params
    ldp s0, s1, [x9]
    ldp s2, s3, [x9, #8]
    CKCALL _mat_perspective
.endm
.macro VIEW out, pitch, yaw
    ADR x0, \out
    fmov s0, \pitch
    fmov s1, \yaw
    CKCALL _mat_view
.endm
test_perspective:
    ENTER 16
    PERSP M1, Lproj_hand
    NEAR M1, Lproj_hand_out, 16, Leps6, "perspective"
    ; near plane -> depth 1, far plane -> depth 0, and a point on the right and top edge -> 1, 1
    mov x19, #0
1:  mov x0, sp
    ADR x1, M1
    ADR x9, Lproj_points
    add x9, x9, x19, lsl #5
    ldp s0, s1, [x9]
    ldr s2, [x9, #8]
    bl xform
    ldp s0, s1, [sp]
    ldp s2, s3, [sp, #8]
    fdiv s0, s0, s3
    fdiv s1, s1, s3
    fdiv s2, s2, s3
    stp s0, s1, [sp]
    str s2, [sp, #8]                ; ndc xyz, then the untouched w
    mov x0, sp
    ADR x1, Lproj_points
    add x1, x1, x19, lsl #5
    add x1, x1, #16
    mov x2, #4
    ADR x3, Leps5
    CSTR x4, "perspective point"
    bl near
    add x19, x19, #1
    cmp x19, #3
    b.ne 1b
    PERSP M1, Lproj_inf
    NEAR M1, Lproj_inf_out, 16, Leps6, "perspective, infinite far"
    LEAVE

test_view:
    ENTER 48
    ADR x19, Lview_cases
    ADR x20, Lview_cases_end
    RECORDS
    ldp s0, s1, [x19]
    ADR x0, M1
    CKCALL _mat_view
    mov x0, sp
    ADR x1, M1
    ldp s0, s1, [x19, #8]
    ldr s2, [x19, #16]
    bl xform
    ldr s0, [sp, #12]
    fmov s1, #1.0
    fcmp s0, s1
    cset x0, eq
    CHECK "view w", x21
    mov x0, sp
    add x1, x19, #20
    mov x2, #3
    ADR x3, Leps6
    CSTR x4, "view direction"
    bl near
    ENDRECORDS 32
    ; The camera must look where _jm_look points. The table sine is good to about 1e-4.
    ADR x19, Llook_cases
    ADR x20, Llook_cases_end
    RECORDS
    ldp s0, s1, [x19]
    ADR x0, M1
    CKCALL _mat_view
    add x0, sp, #16
    ldp s0, s1, [x19]
    CKCALL _jm_look
    ldp d0, d1, [sp, #16]
    ldr d2, [sp, #32]
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    mov x0, sp
    ADR x1, M1
    bl xform
    mov x0, sp
    ADR x1, Lforward
    mov x2, #3
    ADR x3, Leps_table
    CSTR x4, "view agrees with look"
    bl near
    ENDRECORDS 32
    LEAVE

.macro INVERSE out, m
    ADR x0, \out
    ADR x1, \m
    CKCALL _mat_inverse
.endm
test_inverse:
    ENTER
    INVERSE M1, Ltrs                ; scale 2,4,8 then translate 3,5,-7
    NEAR M1, Ltrs_inv, 16, Lzero, "inverse by hand"
    COPYM M1, Ltrs
    INVERSE M1, M1
    NEAR M1, Ltrs_inv, 16, Lzero, "inverse in place"
    INVERSE M1, Lb
    MUL M2, M1, Lb
    NEAR M2, Lident, 16, Leps5, "inverse(b)*b"
    MUL M2, Lb, M1
    NEAR M2, Lident, 16, Leps5, "b*inverse(b)"
    PERSP M1, Lproj_real
    INVERSE M2, M1
    MUL M3, M2, M1
    NEAR M3, Lident, 16, Leps5, "inverse(p)*p"
    ; A real camera: pitch 23, yaw -13 (fmov immediates), near 0.05, far 1000
    VIEW M2, #23.0, #-13.0
    MUL M1, M1, M2
    INVERSE M2, M1
    MUL M3, M2, M1
    NEAR M3, Lident, 16, Leps5, "inverse(vp)*vp"
    MUL M3, M1, M2
    NEAR M3, Lident, 16, Leps5, "vp*inverse(vp)"
    LEAVE

; check_boxes(begin, end) against PLANES. Record: float min[3], max[3]; int visible
check_boxes:
    ENTER
    mov x19, x0
    mov x20, x1
    RECORDS
    ADR x0, PLANES
    mov x1, x19
    add x2, x19, #12
    CKCALL _frustum_box
    ldr w9, [x19, #24]
    SAME w0, w9
    CHECK "frustum box", x21
    ENDRECORDS 28
    LEAVE
.macro FRUSTUM pitch, yaw        ; as f32 bits
    PERSP M1, Lproj_square
    ADR x0, M2
    MOV32 w9, \pitch
    MOV32 w10, \yaw
    fmov s0, w9
    fmov s1, w10
    CKCALL _mat_view
    MUL M1, M1, M2
    ADR x0, PLANES
    ADR x1, M1
    CKCALL _frustum_extract
.endm
test_frustum:
    ENTER
    FRUSTUM 0, 0
    CASES check_boxes, Lboxes_south
    FRUSTUM 0, 0x42b40000           ; yaw 90
    CASES check_boxes, Lboxes_west
    FRUSTUM 0x42b40000, 0           ; pitch 90
    CASES check_boxes, Lboxes_down
    LEAVE

; NaN in x reaches x and z like in Rust, y stays y*speed
test_nan:
    ENTER 32
    mov x0, sp
    ADR x1, Lnan_input
    fmov s0, #0.5
    fmov s1, #10.0
    CKCALL _jm_input_vector
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcmp d0, d0
    cset x0, vs
    CHECK "input_vector NaN x", #0
    fcmp d2, d2
    cset x0, vs
    CHECK "input_vector NaN z", #0
    fmov d3, #1.0
    fcmp d1, d3
    cset x0, eq
    CHECK "input_vector NaN y", #0
    LEAVE

FN _main
    ENTER
    CKCALL _jm_init
    CASES check_trig, Ltrig_exact
    CASES check_trig, Ltrig_cases
    CASES check_floor, Lfloor_cases
    CASES check_floor64, Lfloor64_cases
    CASES check_look, Llook_exact
    CASES check_look, Llook_cases
    CASES check_input, Linput_cases
    bl test_nan
    bl test_mul
    bl test_perspective
    bl test_view
    bl test_inverse
    bl test_frustum
    FIXTURE check_table, "sine_table.bin", 4
    FIXTURE check_trig, "trig.bin", 16
    FIXTURE check_floor, "floor.bin", 16
    FIXTURE check_look, "look.bin", 32
    FIXTURE check_input, "input_vector.bin", 56
    CSTR x0, "jmath"
    bl _t_done
    LEAVE

.data
.p2align 4
Lscale:     .double 10430.378350470453
Lzero:      .float 0
Leps6:      .float 1e-6
Leps5:      .float 1e-5
Leps_table: .float 2e-4
Lforward:   .float 0, 0, -1

.p2align 3
; Cardinal angles read the pinned entries. A negative or NaN angle negates, so the zeros are signed.
Ltrig_exact:
    .quad 0x0000000000000000 %% .long 0x00000000, 0x3f800000   ; 0
    .quad 0x8000000000000000 %% .long 0x00000000, 0x3f800000   ; -0 >= 0 holds
    .quad 0x3ff921fb54442d18 %% .long 0x3f800000, 0x00000000   ; pi/2
    .quad 0xbff921fb54442d18 %% .long 0xbf800000, 0x00000000   ; -pi/2
    .quad 0x400921fb54442d18 %% .long 0x00000000, 0xbf800000   ; pi
    .quad 0xc00921fb54442d18 %% .long 0x80000000, 0xbf800000   ; -pi
    .quad 0x7ff8000000000000 %% .long 0x80000000, 0x00000000   ; NaN casts to entry 0
Ltrig_exact_end:
; The next three tables were computed from the formulas in trig.rs, geometry/mod.rs and
; living_air.rs with a separate Python model.
Ltrig_cases:
    .quad 0x3ff0000000000000 %% .long 0x3f57695c, 0x3f0a5341   ; 1.0
    .quad 0xbff0000000000000 %% .long 0xbf57695c, 0x3f0a5341   ; -1.0
    .quad 0x3fe0000000000000 %% .long 0x3ef5752e, 0x3f60a9d2   ; 0.5
    .quad 0xc004000000000000 %% .long 0xbf193533, 0xbf4d17f4   ; -2.5
    .quad 0x3ee4f8b588e368f1 %% .long 0x00000000, 0x3f800000   ; 1e-05
    .quad 0xbee4f8b588e368f1 %% .long 0x80000000, 0x3f800000   ; -1e-05
    .quad 0x40fe240c9fbe76c9 %% .long 0xbf7fa884, 0x3d539214   ; 123456.789
    .quad 0xc0f81cd6e9e1b08a %% .long 0xbd2d20f3, 0x3f7fc56f   ; -98765.4321
    .quad 0x41e65a0bc0000000 %% .long 0x3f7cacb7, 0xbe248319   ; 3000000000.0
    .quad 0xc1e65a0bc0000000 %% .long 0xbf7cacb7, 0xbe248319   ; -3000000000.0
    .quad 0x401921fb53c8d4f1 %% .long 0x00000000, 0x3f800000   ; 6.2831853
    .quad 0x7e37e43c8800759c %% .long 0xb8c90fdb, 0xb8c90fdb   ; 1e+300
    .quad 0x7ff0000000000000 %% .long 0xb8c90fdb, 0xb8c90fdb   ; inf
    .quad 0xfff0000000000000 %% .long 0x38c90fdb, 0xb8c90fdb   ; -inf
Ltrig_cases_end:
Llook_cases:
    .long 0x41480000, 0x42050000 %% .quad 0xbfe1211f20000000, 0xbfcbb5a800000000, 0x3fea206420000000
    .long 0xc23d3333, 0xc2f16666 %% .quad 0x3fe2a8af00000000, 0x3fe7849440000000, 0xbfd628aaa0000000
    .long 0x42b3cccd, 0x43b3f333 %% .quad 0x3ec8fb7f60000000, 0xbfeffffce0000000, 0x3f5c463720000000
    .long 0xc2b3cccd, 0xbdcccccd %% .quad 0x3ec8fb7f60000000, 0x3feffffce0000000, 0x3f5c463720000000
    .long 0x40533333, 0x44356000 %% .quad 0xbfb87d6580000000, 0xbfad7c35e0000000, 0x3fefccc580000000
    .long 0x3a83126f, 0xba83126f %% .quad 0x0000000000000000, 0x8000000000000000, 0x3ff0000000000000
    .long 0x42700000, 0xc47a1000 %% .quad 0xbfdf7ccf20000000, 0xbfebb69c60000000, 0x3fb6c6ab40000000
    .long 0xc1f00000, 0x4333fd71 %% .quad 0xbf25c41820000000, 0x3fdfff8be0000000, 0xbfebb69c60000000
Llook_cases_end:
Linput_cases:
    .quad 0x3fef5c28f5c28f5c, 0x0000000000000000, 0x3fef5c28f5c28f5c %% .long 0x3dcccccd, 0x42160000 %% .quad 0x3f8ab9abe289de6c, 0x0000000000000000, 0x3fb9618f75cbf0da
    .quad 0x3fef5c28f5c28f5c, 0x0000000000000000, 0x0000000000000000 %% .long 0x3ca3d70a, 0xc3484000 %% .quad 0xbf92d4841d64a202, 0x0000000000000000, 0x3f7bc8b06d2f2924
    .quad 0x0000000000000000, 0x0000000000000000, 0x3fef5c28f5c28f5c %% .long 0x3e051eb8, 0x42b40000 %% .quad 0xbfc04ea49eb851eb, 0x0000000000000000, 0x0000000000000000
    .quad 0xbfd3333333333333, 0x3fc999999999999a, 0x3fb999999999999a %% .long 0x3f333333, 0xc2360000 %% .quad 0xbfb8e64873c40e66, 0x3fc1eb851999999a, 0x3fc973c9739ba067
    .quad 0x4008000000000000, 0x4010000000000000, 0xc028000000000000 %% .long 0x3e570a3d, 0x44000800 %% .quad 0x3fa877252ab79358, 0x3fb08aa23b13b13b, 0x3fc8d575b8e64568
    .quad 0x3ff0000000000000, 0x0000000000000000, 0x0000000000000000 %% .long 0x3dcccccd, 0x41200000 %% .quad 0x3fb93615b980b8a0, 0x0000000000000000, 0x3f91c6fb9e0b5880
    .quad 0x3f1a36e2eb1c432d, 0x3f1a36e2eb1c432d, 0xbf1a36e2eb1c432d %% .long 0x3f000000, 0x41a00000 %% .quad 0x0000000000000000, 0x0000000000000000, 0x0000000000000000
    .quad 0x3f33a92a30553261, 0x8000000000000000, 0x3f23a92a30553261 %% .long 0x3f000000, 0x41a00000 %% .quad 0x3f1e39b98c7e2823, 0x8000000000000000, 0x3f1fec990ff97246
    .quad 0xbf34f8b588e368f1, 0x0000000000000000, 0x0000000000000000 %% .long 0x3f000000, 0x41a00000 %% .quad 0xbf23b4eab367a0f9, 0x0000000000000000, 0xbf0cb10abb44e50d
    .quad 0xbe112e0be826d695, 0xbe112e0be826d695, 0x8000000000000000 %% .long 0x3f800000, 0x42340000 %% .quad 0x0000000000000000, 0x0000000000000000, 0x0000000000000000
    .quad 0x6974e718d7d7625a, 0x6974e718d7d7625a, 0x0000000000000000 %% .long 0x3f800000, 0x41f00000 %% .quad 0x0000000000000000, 0x0000000000000000, 0x0000000000000000
Linput_cases_end:
Llook_exact:                        ; yaw 0 is +Z, 90 is -X, pitch 90 is down
    .float 0, 0      %% .quad 0x0000000000000000, 0x0000000000000000, 0x3ff0000000000000
    .float 0, 90     %% .quad 0xbff0000000000000, 0x0000000000000000, 0x8000000000000000
    .float 90, 0     %% .quad 0x0000000000000000, 0xbff0000000000000, 0x0000000000000000
Llook_exact_end:

Lfloor_cases:
.macro FL v, r
    .double \v
    .long \r, 0
.endm
    FL 0.0, 0
    FL -0.0, 0
    FL 0.5, 0
    FL -0.5, -1
    FL -1.0, -1
    FL -1.5, -2
    FL 319.999, 319
    FL -64.0001, -65
    FL -1e-300, -1
    FL 2147483647.0, 0x7fffffff
    FL 2147483647.5, 0x7fffffff
    FL 2147483648.0, 0x7fffffff
    FL -2147483647.5, 0x80000000
    FL -2147483648.0, 0x80000000
    FL -2147483648.5, 0x80000000
    FL 1e300, 0x7fffffff
    FL -1e300, 0x80000000
    .quad 0x7ff8000000000000, 0
    .quad 0x7ff0000000000000, 0x7fffffff
    .quad 0xfff0000000000000, 0x80000000
Lfloor_cases_end:
Lfloor64_cases:
.macro FL64 v, r
    .double \v
    .quad \r
.endm
    FL64 0.0, 0
    FL64 -0.0, 0
    FL64 -0.5, -1
    FL64 -1.0, -1
    FL64 2147483648.5, 2147483648
    FL64 -2147483648.5, -2147483649
    FL64 4503599627370495.5, 4503599627370495
    FL64 -4503599627370495.5, -4503599627370496
    FL64 1e300, 0x7fffffffffffffff
    FL64 -1e300, 0x8000000000000000
    .quad 0x7ff8000000000000, 0
Lfloor64_cases_end:
Lnan_input: .quad 0x7ff8000000000000, 0x4000000000000000, 0x3ff0000000000000

La:  .float 1,2,3,4, 5,6,7,8, 9,10,11,12, 13,14,15,16
Lb:  .float 2,0,-1,3, 1,5,0,-2, 0,1,1,0, -3,4,2,7
Lab: .float 32,36,40,44, 0,4,8,12, 14,16,18,20, 126,136,146,156
Laa: .float 90,100,110,120, 202,228,254,280, 314,356,398,440, 426,484,542,600
Lident: .float 1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1
Ltrs:     .float 2,0,0,0, 0,4,0,0, 0,0,8,0, 3,5,-7,1
Ltrs_inv: .float 0.5,0,0,0, 0,0.25,0,0, 0,0,0.125,0, -1.5,-1.25,0.875,1

; fovy, aspect, near, far
Lproj_hand:   .float 1.5707963267948966, 2, 0.5, 100
Lproj_inf:    .long 0x3fc90fdb, 0x3f800000, 0x3e800000, 0x7f800000  ; near 0.25
Lproj_real:   .float 1.2217304763960306, 1.7777778, 0.05, 1000
Lproj_square: .float 1.5707963267948966, 1, 0.1, 100
; tan(45 deg) = 1. A = 0.5/99.5, B = 50/99.5
Lproj_hand_out: .float 0.5,0,0,0, 0,1,0,0, 0,0,0.005025125628,-1, 0,0,0.502512562814,0
Lproj_inf_out:  .float 1,0,0,0, 0,1,0,0, 0,0,0,-1, 0,0,0.25,0
; view-space point, 0, then ndc x, y, depth and clip w
Lproj_points:
    .float 0, 0, -0.5, 0,     0, 0, 1, 0.5
    .float 0, 0, -100, 0,     0, 0, 0, 100
    .float 20, 10, -10, 0,    1, 1, 0.045226130653, 10   ; (B - 10A)/10 = 45/995

; pitch, yaw, world direction, view direction (x right, y up, looking along -z)
Lview_cases:
    .float 0, 0,      0, 0, 1,      0, 0, -1    ; south ahead
    .float 0, 0,     -1, 0, 0,      1, 0, 0     ; west on the right
    .float 0, 0,      1, 0, 0,     -1, 0, 0     ; east on the left
    .float 0, 0,      0, 1, 0,      0, 1, 0
    .float 0, 90,    -1, 0, 0,      0, 0, -1    ; west ahead
    .float 0, 90,     0, 0, -1,     1, 0, 0     ; north on the right
    .float 0, 180,    0, 0, -1,     0, 0, -1
    .float 0, 180,    1, 0, 0,      1, 0, 0     ; facing north, east on the right
    .float 90, 0,     0, -1, 0,     0, 0, -1    ; straight down
    .float 90, 0,     0, 0, 1,      0, 1, 0     ; south at the top of the screen
    .float 90, 0,    -1, 0, 0,      1, 0, 0
    .float -90, 0,    0, 1, 0,      0, 0, -1    ; straight up
    .float -90, 0,    0, 0, 1,      0, -1, 0
    .float 45, 0,     0, -0.70710678, 0.70710678,   0, 0, -1
    .float 30, -90,   0.86602540, -0.5, 0,          0, 0, -1
    .float 30, -90,   0, 0, 1,      1, 0, 0     ; facing east, south on the right
Lview_cases_end:

.macro BOX x0, y0, z0, x1, y1, z1, visible
    .float \x0, \y0, \z0, \x1, \y1, \z1
    .long \visible
.endm
; 90 degree square view, near 0.1, far 100, looking at +Z
Lboxes_south:
    BOX -1, -1, 5,       1, 1, 7,        1      ; in front
    BOX -1, -1, -7,      1, 1, -5,       0      ; behind
    BOX -30, -1, 5,     -20, 1, 7,       0      ; west
    BOX 20, -1, 5,       30, 1, 7,       0      ; east
    BOX -1, 20, 5,       1, 30, 7,       0      ; above
    BOX -1, -30, 5,      1, -20, 7,      0      ; below
    BOX -30, -1, 5,     -6, 1, 7,        1      ; crosses the west edge
    BOX 6, -1, 5,        30, 1, 7,       1      ; crosses the east edge
    BOX -1, 6, 5,        1, 30, 7,       1      ; crosses the top
    BOX -1, -30, 5,      1, -6, 7,       1      ; crosses the bottom
    BOX -1, -1, 101,     1, 1, 110,      0      ; past the far plane
    BOX -1, -1, 99,      1, 1, 101,      1      ; crosses it
    BOX -0.01, -0.01, 0, 0.01, 0.01, 0.05, 0    ; before the near plane
    BOX -1, -1, -1,      1, 1, 1,        1      ; around the camera
    BOX -500, -500, -500, 500, 500, 500, 1      ; around everything
Lboxes_south_end:
Lboxes_west:
    BOX -7, -1, -1,     -5, 1, 1,        1
    BOX 5, -1, -1,       7, 1, 1,        0
    BOX -1, -1, 5,       1, 1, 7,        0
    BOX -1, -1, -7,      1, 1, -5,       0
Lboxes_west_end:
Lboxes_down:
    BOX -1, -7, -1,      1, -5, 1,       1
    BOX -1, 5, -1,       1, 7, 1,        0
    BOX -1, -1, 5,       1, 1, 7,        0
Lboxes_down_end:
