; Caves and canyons: the mask of blocks that carvers starting up to 8 chunks away take from a chunk.
; Port of horizon-world/src/worldgen/carver.rs, carver/generation.rs, carver/canyon.rs, height_provider.rs,
; value_provider.rs and horizon-core/src/carving/ellipsoid.rs.
; Every walk runs anew for each chunk and stops where it can no longer reach it. Horizon keeps walks between
; chunks; the blocks are the same, because a tunnel's random numbers do not depend on the chunk being carved.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"

.set MAXCR, 16          ; carvers
.set MAXLIST, 7         ; carvers of one biome

; FP: a random float. Constant: a. Uniform: r*b + a. Trapezoid: (a + r*b) + r*c.
.set FP_KIND, 0         ; u32 draws
.set FP_A, 4
.set FP_B, 8
.set FP_C, 12
.set FP_SIZE, 16
; IP: a random int. Kinds 0 constant, 1 uniform, 2 biased to the bottom, 3 very biased
.set IP_KIND, 0
.set IP_MIN, 4
.set IP_MAX, 8
.set IP_SIZE, 16

; CR: a carver
.set CR_CANYON, 0       ; u32
.set CR_PROB, 4         ; f32
.set CR_WEIRD, 8        ; u32 caves only: some tunnels are thicker
.set CR_SMOOTH, 12      ; i32 canyons only: width_smoothness
.set CR_VDEF, 16        ; f32 canyons only: vertical radius factors
.set CR_VCEN, 20
.set CR_Y, 32           ; IP
.set CR_COUNT, 48       ; IP
.set CR_THICK, 64       ; FP
.set CR_ROOM, 80        ; FP caves
.set CR_HORI, 96
.set CR_VERT, 112
.set CR_START, 128
.set CR_FLOOR, 144
.set CR_ROT, 80         ; FP canyons
.set CR_DIST, 96
.set CR_HFAC, 112
.set CR_YSCALE, 128
.set CR_SIZE, 160

; CV: a generator's carvers (WG_CARV)
.set CV_N, 0            ; u32
.set CV_MUL, 16         ; {i64 seed, x factor, z factor, 0}[MAXLIST]: of the i-th carver of a biome
.set CV_LIST, CV_MUL + MAXLIST*32       ; per biome u8 count, u8 carver[MAXLIST]
.set CV_CR, CV_LIST + 256*8
.set CV_NAME, CV_CR + MAXCR*CR_SIZE     ; char name[64]
.set CV_SIZE, CV_NAME + MAXCR*64

; CW: what a walk needs to know, on the stack
.set CW_MASK, 0         ; u8* mask row of the noise's lowest y
.set CW_LOW, 8          ; i32 lowest and highest y that may be carved (the lowest is left out)
.set CW_HIGH, 12
.set CW_BX, 16          ; i32 first block of the chunk
.set CW_BZ, 20
.set CW_MX, 24          ; f64 middle of the chunk
.set CW_MZ, 32
.set CW_MINY, 40        ; i32
.set CW_HEIGHT, 44
.set CW_CELLS, 48       ; u64 blocks carved, counting repeats
.set CW_LR, 64          ; LR of the origin
.set CW_FLOOR, 96       ; f64 where caves have their floor
.set CW_HORI, 104       ; f64
.set CW_VERT, 112
.set CW_WIDTH, 120      ; f32* canyon's width factors by y, NULL in a cave
.set CW_SIZE, 128

.set PI_BITS, 0x40490fdb
.set TAU_BITS, 0x40c90fdb
.set HALFPI_BITS, 0x3fc90fdb

.section __TEXT,__cstring,cstring_literals
Lcv_bad: .asciz "carver: unknown provider or missing data"
.text

; ---------------------------------------------------------------------------------------------------
; Reading
; ---------------------------------------------------------------------------------------------------
Lcv_panic:
    ADR x0, Lcv_bad
    b _rt_panic

; is(x19 = JN with a type, name) -> flags ne when it is that type
.macro KIND name
    mov x0, x19
    CSTR x1, "type"
    bl _jd_need
    CSTR x1, "minecraft:\name"
    bl _jd_is
    cmp w0, #0
.endm
.macro NUM key
    mov x0, x19
    CSTR x1, "\key"
    bl _jd_need
.endm

; cv_float(JN*, FP*)
cv_float:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp d8, d9, [sp, #32]
    mov x19, x0
    mov x20, x1
    stp xzr, xzr, [x1]
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_NUM
    b.eq 1f
    KIND constant
    b.eq 2f
    NUM value
1:  bl _jd_f32
    fmov s1, wzr
    fcmp s0, #0.0
    fcsel s0, s1, s0, eq            ; -0 becomes 0
    str s0, [x20, #FP_A]
    b 9f
2:  KIND uniform
    b.eq 3f
    NUM min_inclusive
    bl _jd_f32
    fmov s8, s0
    NUM max_exclusive
    bl _jd_f32
    fsub s0, s0, s8
    mov w9, #1
    str w9, [x20, #FP_KIND]
    stp s8, s0, [x20, #FP_A]
    b 9f
3:  KIND trapezoid
    b.eq Lcv_panic
    NUM min
    bl _jd_f32
    fmov s8, s0
    NUM max
    bl _jd_f32
    fsub s9, s0, s8                 ; range
    NUM plateau
    bl _jd_f32
    fsub s0, s9, s0
    fmov s1, #2.0
    fdiv s0, s0, s1                 ; slope
    fsub s1, s9, s0                 ; middle
    mov w9, #2
    str w9, [x20, #FP_KIND]
    stp s8, s1, [x20, #FP_A]
    str s0, [x20, #FP_C]
9:  ldp x19, x20, [sp, #16]
    ldp d8, d9, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; cv_int(JN*, IP*): IntProvider
cv_int:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    stp xzr, xzr, [x1]
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_NUM
    b.eq 1f
    KIND constant
    b.eq 2f
    NUM value
1:  bl _jd_i32
    str w0, [x20, #IP_MIN]
    b 9f
2:  KIND uniform
    mov w9, #1
    b.ne 3f
    KIND biased_to_bottom
    mov w9, #2
    b.ne 3f
    KIND very_biased_to_bottom
    b.eq Lcv_panic
    mov w9, #3
3:  str w9, [x20, #IP_KIND]
    NUM min_inclusive
    bl _jd_i32
    str w0, [x20, #IP_MIN]
    NUM max_inclusive
    bl _jd_i32
    str w0, [x20, #IP_MAX]
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; cv_anchor(WG*, JN*) -> w0 y, or x1 = 0 when it is no anchor
cv_anchor:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x20, x0
    mov x19, x1
    mov w21, #0
    mov x0, x19
    CSTR x1, "absolute"
    bl _jd_get
    cbnz x0, 1f
    ldr w21, [x20, #WG_MINY]
    mov x0, x19
    CSTR x1, "above_bottom"
    bl _jd_get
    cbnz x0, 1f
    ldr w9, [x20, #WG_HEIGHT]
    add w21, w21, w9
    sub w21, w21, #1
    mov x0, x19
    CSTR x1, "below_top"
    bl _jd_get
    mov x1, x0
    cbz x0, 2f
    bl _jd_i32
    sub w0, w21, w0
    mov x1, #1
    b 2f
1:  bl _jd_i32
    add w0, w0, w21
    mov x1, #1
2:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; cv_height(WG*, JN*, IP*): HeightProvider, constant and uniform
cv_height:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x21, x0
    mov x19, x1
    mov x20, x2
    stp xzr, xzr, [x2]
    bl cv_anchor
    cbnz x1, 1f
    KIND constant
    b.eq 2f
    NUM value
    mov x1, x0
    mov x0, x21
    bl cv_anchor
    cbz x1, Lcv_panic
1:  str w0, [x20, #IP_MIN]
    b 9f
2:  KIND uniform
    b.eq Lcv_panic
    NUM min_inclusive
    mov x1, x0
    mov x0, x21
    bl cv_anchor
    cbz x1, Lcv_panic
    str w0, [x20, #IP_MIN]
    NUM max_inclusive
    mov x1, x0
    mov x0, x21
    bl cv_anchor
    cbz x1, Lcv_panic
    str w0, [x20, #IP_MAX]
    ldr w9, [x20, #IP_MIN]
    cmp w9, w0
    cset w9, le                     ; an empty range gives its minimum and draws nothing
    str w9, [x20, #IP_KIND]
9:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; cv_carver(WG*, cstr id) -> w0 number, reading worldgen/carver/<id> on first use
cv_carver:
    ENTER
    mov x21, x0
    mov x22, x1
    ldr x23, [x0, #WG_CARV]
    ldr w24, [x23, #CV_N]
    mov w25, #CV_NAME
    add x25, x23, x25
    mov w20, #0
1:  cmp w20, w24
    b.eq 2f
    mov x0, x25
    mov x1, x22
    bl _strcmp
    cbz w0, 9f
    add x25, x25, #64
    add w20, w20, #1
    b 1b
2:  cmp w20, #MAXCR
    b.eq Lcv_panic
    add w9, w20, #1
    str w9, [x23, #CV_N]
    mov x0, x25
    mov x1, x22
    mov x2, #64
    bl _strlcpy
    mov w9, #CR_SIZE
    umaddl x24, w20, w9, x23
    add x24, x24, #CV_CR
    CSTR x0, "carver"
    mov x1, x22
    bl _jd_file
    mov x19, x0
    mov x26, x0
.macro F32 o, key
    NUM \key
    bl _jd_f32
    str s0, [x24, #\o]
.endm
.macro FLOATS o, key
    NUM \key
    add x1, x24, #\o
    bl cv_float
.endm
    F32 CR_PROB, probability
    NUM y
    mov x1, x0
    mov x0, x21
    add x2, x24, #CR_Y
    bl cv_height
    KIND cave
    b.eq 4f
    NUM count
    add x1, x24, #CR_COUNT
    bl cv_int
    FLOATS CR_THICK, thickness
    FLOATS CR_ROOM, room_vertical_radius_multiplier
    FLOATS CR_HORI, horizontal_radius_multiplier
    FLOATS CR_VERT, vertical_radius_multiplier
    FLOATS CR_FLOOR, floor_level
    fmov s0, #1.0
    str s0, [x24, #CR_START + FP_A]
    mov x0, x19
    CSTR x1, "start_vertical_radius_multiplier"
    bl _jd_get
    cbz x0, 3f
    add x1, x24, #CR_START
    bl cv_float
3:  mov x0, x19
    CSTR x1, "weird_thickness_bias"
    bl _jd_get
    cbz x0, 8f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w9, eq
    str w9, [x24, #CR_WEIRD]
    b 8f
4:  KIND canyon
    b.eq Lcv_panic
    mov w9, #1
    str w9, [x24, #CR_CANYON]
    FLOATS CR_ROT, vertical_rotation
    NUM shape
    mov x19, x0
    FLOATS CR_DIST, distance_factor
    FLOATS CR_THICK, thickness
    FLOATS CR_HFAC, horizontal_radius_factor
    FLOATS CR_YSCALE, y_scale
    F32 CR_VDEF, vertical_radius_default_factor
    F32 CR_VCEN, vertical_radius_center_factor
    NUM width_smoothness
    bl _jd_i32
    str w0, [x24, #CR_SMOOTH]
8:  mov x0, x26
    bl _free
9:  mov w0, w20
    LEAVE

; _cv_init(WG*): reads the carvers of every biome in the pack. After _cm_init (the biome of a chunk decides) and
; _jm_init (sine table).
FN _cv_init
    ENTER 176
    mov x19, x0
    mov w0, #1
    mov w1, #CV_SIZE
    bl _wa_calloc
    cbz x0, Lcv_panic
    mov x20, x0
    str x0, [x19, #WG_CARV]
    mov w21, #0
1:  ; WorldgenRandom.setLargeFeatureSeed's factors: the same for all chunks
    ldr x9, [x19, #WG_SEED]
    add x9, x9, x21
    add x22, x20, x21, lsl #5
    add x22, x22, #CV_MUL
    str x9, [x22]
    mov x0, sp
    mov x1, x9
    bl _lr_seed
    mov x0, sp
    bl _lr_long
    str x0, [x22, #8]
    mov x0, sp
    bl _lr_long
    str x0, [x22, #16]
    add w21, w21, #1
    cmp w21, #MAXLIST
    b.ne 1b
    mov w21, #0                     ; biome
2:  mov w1, w21
    CSTR x0, "minecraft:worldgen/biome"
    bl _reg_name
    cbz x0, 9f
    mov x26, x0
    bl _biome_find
    cmp w0, w21                     ; both number the biomes alike
    b.ne Lcv_panic
    mov x1, x26
    CSTR x0, "biome"
    bl _jd_file
    mov x22, x0
    CSTR x1, "carvers"
    bl _jd_get
    add x23, x20, x21, lsl #3
    add x23, x23, #CV_LIST
    cbz x0, 5f
    mov x24, x0
    mov w25, #0
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_ARR
    b.ne 3f
    mov w25, #1
    ldr x24, [x0, #JN_CHILD]
3:  cbz x24, 5f
    ldrb w9, [x24, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne Lcv_panic
    mov x0, x24
    add x1, sp, #48
    mov w2, #128
    bl _jd_id
    mov x1, x0
    mov x0, x19
    bl cv_carver
    ldrb w9, [x23]
    cmp w9, #MAXLIST
    b.eq Lcv_panic
    add w9, w9, #1
    strb w9, [x23]
    strb w0, [x23, x9]
    cbz w25, 5f
    ldr x24, [x24, #JN_NEXT]
    b 3b
5:  mov x0, x22
    bl _free
    add w21, w21, #1
    cmp w21, #256
    b.ne 2b
9:  cbz w21, Lcv_panic
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Drawing. x28 = CW*, x27 = LR* of the walk
; ---------------------------------------------------------------------------------------------------

; cv_draw(FP*, x27 = LR*) -> s0. Keeps nothing but x19 up and d8 up.
cv_draw:
    ldr w9, [x0, #FP_KIND]
    ldr s0, [x0, #FP_A]
    cbnz w9, 1f
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x0, [sp, #16]
    str w9, [sp, #24]
    mov x0, x27
    bl _lr_float
    ldr x0, [sp, #16]
    ldp s1, s2, [x0, #FP_A]
    fmul s0, s0, s2
    fadd s0, s1, s0
    ldr w9, [sp, #24]
    cmp w9, #1
    b.eq 2f
    str s0, [sp, #28]
    mov x0, x27
    bl _lr_float
    ldr x0, [sp, #16]
    ldr s1, [x0, #FP_C]
    fmul s0, s0, s1
    ldr s1, [sp, #28]
    fadd s0, s1, s0
2:  ldp x29, x30, [sp], #48
    ret

; cv_drawi(IP*, x27 = LR*) -> w0
cv_drawi:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w20, [x0, #IP_KIND]
    ldr w0, [x0, #IP_MIN]
    cbz w20, 9f
    ldr w1, [x19, #IP_MAX]
    sub w0, w1, w0
1:  add w1, w0, #1
    mov x0, x27
    bl _lr_bound
    subs w20, w20, #1
    b.ne 1b
    ldr w9, [x19, #IP_MIN]
    add w0, w0, w9
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; cv_reach(x28 = CW*, d0 x, d1 z, w0 steps left, s2 thickness) -> flags: ls when the walk can still reach the chunk
.macro REACH
    ldp d3, d4, [x28, #CW_MX]
    fsub d3, d0, d3
    fsub d4, d1, d4
    fmul d3, d3, d3
    fmul d4, d4, d4
    fadd d3, d3, d4
    scvtf d5, w0
    fmul d5, d5, d5
    fsub d3, d3, d5
    fmov s6, #2.0
    fmov s7, #16.0
    fadd s6, s2, s6
    fadd s6, s6, s7
    fcvt d6, s6
    fmul d6, d6, d6
    fcmp d3, d6
.endm

; cv_ellipsoid(x28 = CW*, d0 x, d1 y, d2 z, d3 horizontal, d4 vertical radius): marks the blocks of an ellipsoid in the
; chunk. A leaf. Clobbers x0-x17, d0-d7, d16-d31.
cv_ellipsoid:
    ldp d5, d6, [x28, #CW_MX]
    fsub d5, d0, d5
    fsub d6, d2, d6
    fabs d7, d3
    fmov d16, #11.0
    fadd d7, d16, d7
    fmul d7, d7, d7
    fmul d16, d5, d5
    fmul d17, d6, d6
    fadd d16, d16, d17
    fcmp d16, d7
    b.gt 9f
    fadd d7, d3, d3
    fmov d16, #16.0
    fadd d7, d16, d7
    fabs d5, d5
    fabs d6, d6
    fcmp d5, d7
    b.gt 9f
    fcmp d6, d7
    b.gt 9f
    ldp w1, w2, [x28, #CW_BX]
.macro SPAN lo, hi, c, base
    fsub d16, \c, d3
    fcvtms \lo, d16
    sub \lo, \lo, \base
    sub \lo, \lo, #1
    cmp \lo, #0
    csel \lo, \lo, wzr, gt
    fadd d16, \c, d3
    fcvtms \hi, d16
    sub \hi, \hi, \base
    mov w17, #15
    cmp \hi, w17
    csel \hi, \hi, w17, lt
.endm
    SPAN w3, w4, d0, w1
    SPAN w5, w6, d2, w2
    ldp w9, w10, [x28, #CW_LOW]
    fsub d16, d1, d4
    fcvtms w7, d16
    sub w7, w7, #1
    cmp w7, w9
    csel w7, w7, w9, gt
    fadd d16, d1, d4
    fcvtms w8, d16
    add w8, w8, #1
    cmp w8, w10
    csel w8, w8, w10, lt
    cmp w8, w7
    b.le 9f
    ldr x11, [x28, #CW_MASK]
    ldr w9, [x28, #CW_MINY]
    sub w10, w8, w9
    sxtw x9, w10
    add x11, x11, x9, lsl #5        ; row of the highest y
    ldr d18, [x28, #CW_FLOOR]
    ldr x12, [x28, #CW_WIDTH]
    cbz x12, 1f
    add x12, x12, w10, sxtw #2
    sub x12, x12, #4                ; width factor of the highest y
1:  fmov d19, #0.5
    fmov d20, #1.0
    fmov d21, #6.0
    ldr x0, [x28, #CW_CELLS]
2:  cmp w3, w4
    b.gt 8f
    add w9, w1, w3
    scvtf d5, w9
    fadd d5, d5, d19
    fsub d5, d5, d0
    fdiv d5, d5, d3
    fmul d5, d5, d5                 ; x squared
    mov w13, w5
3:  cmp w13, w6
    b.gt 7f
    add w9, w2, w13
    scvtf d6, w9
    fadd d6, d6, d19
    fsub d6, d6, d2
    fdiv d6, d6, d3
    fmul d6, d6, d6
    fadd d7, d5, d6                 ; x squared + z squared
    fcmp d7, d20
    b.ge 6f
    add w9, w3, w13, lsl #4
    lsr w10, w9, #3
    add x14, x11, x10
    and w9, w9, #7
    mov w15, #1
    lsl w15, w15, w9
    mov w16, w8
    mov x17, x12
    cbnz x12, 5f
4:  ; cave: above the floor and inside
    scvtf d16, w16
    fsub d16, d16, d19
    fsub d16, d16, d1
    fdiv d16, d16, d4
    fcmp d16, d18
    b.le 41f
    fmul d16, d16, d16
    fadd d16, d5, d16
    fadd d16, d16, d6
    fcmp d16, d20
    b.ge 41f
    ldrb w9, [x14]
    orr w9, w9, w15
    strb w9, [x14]
    add x0, x0, #1
41: sub x14, x14, #32
    sub w16, w16, #1
    cmp w16, w7
    b.gt 4b
    b 6f
5:  ; canyon: every height has its own width
    scvtf d16, w16
    fsub d16, d16, d19
    fsub d16, d16, d1
    fdiv d16, d16, d4
    ldr s17, [x17], #-4
    fcvt d17, s17
    fmul d17, d7, d17
    fmul d16, d16, d16
    fdiv d16, d16, d21
    fadd d16, d17, d16
    fcmp d16, d20
    b.ge 51f
    ldrb w9, [x14]
    orr w9, w9, w15
    strb w9, [x14]
    add x0, x0, #1
51: sub x14, x14, #32
    sub w16, w16, #1
    cmp w16, w7
    b.gt 5b
6:  add w13, w13, #1
    b 3b
7:  add w3, w3, #1
    b 2b
8:  str x0, [x28, #CW_CELLS]
9:  ret

; the change of a direction: s0 = (r - r)*r * f, LR* x27. d8-d15 stay.
.macro WOBBLE f
    mov x0, x27
    bl _lr_float
    str s0, [sp, #TU_TMP]
    mov x0, x27
    bl _lr_float
    ldr s1, [sp, #TU_TMP]
    fsub s0, s1, s0
    str s0, [sp, #TU_TMP]
    mov x0, x27
    bl _lr_float
    ldr s1, [sp, #TU_TMP]
    fmul s0, s1, s0
    fmov s1, #\f
    fmul s0, s0, s1
.endm

; the next position: d8, d9, d10 += direction of the yaw s11 and pitch s12
.macro ADVANCE
    fcvt d0, s12
    bl _jm_cos
    str s0, [sp, #TU_TMP]
    fcvt d0, s12
    bl _jm_sin
    str s0, [sp, #TU_TMP + 4]
    fcvt d0, s11
    bl _jm_cos
    ldr s1, [sp, #TU_TMP]
    fmul s0, s0, s1
    fcvt d0, s0
    fadd d8, d8, d0
    ldr s0, [sp, #TU_TMP + 4]
    fcvt d0, s0
    fadd d9, d9, d0
    fcvt d0, s11
    bl _jm_sin
    ldr s1, [sp, #TU_TMP]
    fmul s0, s0, s1
    fcvt d0, s0
    fadd d10, d10, d0
.endm

; cv_tunnel(x28 = CW*, x0 = seed, d0 x, d1 y, d2 z, s3 thickness, s4 yaw, s5 pitch, w1 start, w2 end, d6 vertical scale)
.set TU_LR, 0
.set TU_TMP, 32
.set TU_SCALE, 48       ; f64
.set TU_GENTLE, 56      ; f32 what stays of the pitch
.set TU_K, 60           ; f32 0.1, 0.9, 0.75
.set TU_LOCALS, 80
cv_tunnel:
    ENTER TU_LOCALS
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov s13, s3
    fmov s11, s4
    fmov s12, s5
    mov w20, w1
    mov w21, w2
    str d6, [sp, #TU_SCALE]
    mov x27, sp
    mov x1, x0
    mov x0, x27
    bl _lr_seed
    lsr w1, w21, #1
    mov x0, x27
    bl _lr_bound
    add w22, w0, w21, lsr #2        ; where it splits
    mov x0, x27
    mov w1, #6
    bl _lr_bound
    MOV32 w9, 0x3f6b851f            ; 0.92
    MOV32 w10, 0x3f333333           ; 0.7
    cmp w0, #0
    csel w9, w9, w10, eq
    str w9, [sp, #TU_GENTLE]
    MOV32 w9, 0x3dcccccd            ; 0.1
    MOV32 w10, 0x3f666666           ; 0.9
    str w9, [sp, #TU_K]
    str w10, [sp, #TU_K + 4]
    movi d14, #0                    ; change of the yaw
    movi d15, #0                    ; and of the pitch
1:  cmp w20, w21
    b.ge 9f
    ADVANCE
    ldr s0, [sp, #TU_GENTLE]
    fmul s12, s12, s0
    ldp s1, s2, [sp, #TU_K]
    fmul s0, s15, s1
    fadd s12, s12, s0
    fmul s0, s14, s1
    fadd s11, s11, s0
    fmul s15, s15, s2
    fmov s0, #0.75
    fmul s14, s14, s0
    WOBBLE 2.0
    fadd s15, s15, s0
    WOBBLE 4.0
    fadd s14, s14, s0
    cmp w20, w22
    b.ne 2f
    fmov s0, #1.0
    fcmp s13, s0
    b.le 2f
    ; two thinner tunnels to the sides
    mov w23, #0
11: mov x0, x27
    bl _lr_long
    mov x24, x0
    mov x0, x27
    bl _lr_float
    fmov s1, #0.5
    fmul s0, s0, s1
    fadd s3, s0, s1
    MOV32 w9, HALFPI_BITS
    fmov s0, w9
    fneg s1, s0
    cmp w23, #0
    fcsel s0, s1, s0, eq
    fadd s4, s11, s0
    fmov s0, #3.0
    fdiv s5, s12, s0
    mov x0, x24
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov d6, #1.0
    mov w1, w20
    mov w2, w21
    bl cv_tunnel
    add w23, w23, #1
    cmp w23, #2
    b.ne 11b
    b 9f
2:  mov x0, x27
    mov w1, #4
    bl _lr_bound
    cbz w0, 3f
    fmov d0, d8
    fmov d1, d10
    fmov s2, s13
    sub w0, w21, w20
    REACH
    b.hi 9f
    MOV32 w9, PI_BITS
    fmov s0, w9
    scvtf s1, w20
    fmul s0, s0, s1
    scvtf s1, w21
    fdiv s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    fmul s0, s0, s13
    fcvt d0, s0
    fmov d1, #1.5
    fadd d3, d1, d0                 ; radius
    ldr d4, [sp, #TU_SCALE]
    fmul d4, d3, d4
    ldp d0, d1, [x28, #CW_HORI]
    fmul d3, d3, d0
    fmul d4, d4, d1
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl cv_ellipsoid
3:  add w20, w20, #1
    b 1b
9:  LEAVE

; cv_cave(x28 = CW*, x0 = CR*, w1, w2 = origin chunk): the caves starting in a chunk. CW_LR is past the start test.
cv_cave:
    ENTER 32
    mov x19, x0
    lsl w20, w1, #4
    lsl w21, w2, #4
    add x27, x28, #CW_LR
    str xzr, [x28, #CW_WIDTH]
    add x0, x19, #CR_COUNT
    bl cv_drawi
    mov w22, w0
1:  cmp w22, #0
    b.le 9f
    mov x0, x27
    mov w1, #16
    bl _lr_bound
    add w0, w0, w20
    scvtf d8, w0
    add x0, x19, #CR_Y
    bl cv_drawi
    scvtf d9, w0
    mov x0, x27
    mov w1, #16
    bl _lr_bound
    add w0, w0, w21
    scvtf d10, w0
    add x0, x19, #CR_HORI
    bl cv_draw
    fcvt d0, s0
    str d0, [x28, #CW_HORI]
    add x0, x19, #CR_VERT
    bl cv_draw
    fcvt d0, s0
    str d0, [x28, #CW_VERT]
    add x0, x19, #CR_START
    bl cv_draw
    fcvt d11, s0
    add x0, x19, #CR_FLOOR
    bl cv_draw
    fcvt d0, s0
    str d0, [x28, #CW_FLOOR]
    mov w23, #1                     ; tunnels
    mov x0, x27
    mov w1, #4
    bl _lr_bound
    cbnz w0, 2f
    ; a room
    add x0, x19, #CR_ROOM
    bl cv_draw
    fcvt d12, s0
    mov x0, x27
    bl _lr_float
    fmov s1, #6.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s13, s1, s0
    MOV32 w9, HALFPI_BITS
    fmov s0, w9
    fcvt d0, s0
    bl _jm_sin
    fmul s0, s0, s13
    fcvt d0, s0
    fmov d1, #1.5
    fadd d3, d1, d0
    fmul d4, d3, d12
    fmov d0, #1.0
    fadd d0, d8, d0
    fmov d1, d9
    fmov d2, d10
    bl cv_ellipsoid
    mov x0, x27
    mov w1, #4
    bl _lr_bound
    add w23, w23, w0
2:  mov x0, x27
    bl _lr_float
    MOV32 w9, TAU_BITS
    fmov s1, w9
    fmul s12, s0, s1                ; yaw
    mov x0, x27
    bl _lr_float
    fmov s1, #0.5
    fsub s0, s0, s1
    fmov s1, #4.0
    fdiv s13, s0, s1                ; pitch
    add x0, x19, #CR_THICK
    bl cv_draw
    fmov s14, s0
    ldr w9, [x19, #CR_WEIRD]
    cbz w9, 3f
    mov x0, x27
    mov w1, #10
    bl _lr_bound
    cbnz w0, 3f
    mov x0, x27
    bl _lr_float
    fmov s15, s0
    mov x0, x27
    bl _lr_float
    fmul s0, s15, s0
    fmov s1, #3.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    fmul s14, s14, s0
3:  mov x0, x27
    mov w1, #28
    bl _lr_bound
    mov w9, #112
    sub w24, w9, w0
    mov x0, x27
    bl _lr_long
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, s14
    fmov s4, s12
    fmov s5, s13
    mov w1, #0
    mov w2, w24
    fmov d6, d11
    bl cv_tunnel
    subs w23, w23, #1
    b.ne 2b
    sub w22, w22, #1
    b 1b
9:  LEAVE

; cv_canyon(x28 = CW*, x0 = CR*, w1, w2 = origin chunk)
.set CA_YSCALE, 64      ; f64
.set CA_PITCH, 72       ; f32 0.7, 0.05, 0.8
.set CA_WIDTH, 96
.set CA_LOCALS, CA_WIDTH + 384*4 + 16
cv_canyon:
    ENTER CA_LOCALS
    mov x19, x0
    lsl w20, w1, #4
    lsl w21, w2, #4
    add x27, x28, #CW_LR
    mov x0, x27
    mov w1, #16
    bl _lr_bound
    add w0, w0, w20
    scvtf d8, w0
    add x0, x19, #CR_Y
    bl cv_drawi
    scvtf d9, w0
    mov x0, x27
    mov w1, #16
    bl _lr_bound
    add w0, w0, w21
    scvtf d10, w0
    mov x0, x27
    bl _lr_float
    MOV32 w9, TAU_BITS
    fmov s1, w9
    fmul s11, s0, s1
    add x0, x19, #CR_ROT
    bl cv_draw
    fmov s12, s0
    add x0, x19, #CR_YSCALE
    bl cv_draw
    fcvt d0, s0
    str d0, [sp, #CA_YSCALE]
    add x0, x19, #CR_THICK
    bl cv_draw
    fmov s13, s0
    add x0, x19, #CR_DIST
    bl cv_draw
    mov w9, #112
    scvtf s1, w9
    fmul s0, s1, s0
    fcvtzs w21, s0                  ; end
    mov x0, x27
    bl _lr_long
    mov x1, x0
    mov x27, sp
    mov x0, x27
    bl _lr_seed
    ldr w22, [x28, #CW_HEIGHT]
    cmp w22, #384
    b.gt Lcv_panic
    add x23, sp, #CA_WIDTH
    str x23, [x28, #CW_WIDTH]
    mov w20, #0
1:  cbz w20, 2f
    mov x0, x27
    ldr w1, [x19, #CR_SMOOTH]
    bl _lr_bound
    cbnz w0, 3f
2:  mov x0, x27
    bl _lr_float
    fmov s14, s0
    mov x0, x27
    bl _lr_float
    fmul s0, s14, s0
    fmov s1, #1.0
    fadd s15, s1, s0
3:  fmul s0, s15, s15
    str s0, [x23, x20, lsl #2]
    add w20, w20, #1
    cmp w20, w22
    b.ne 1b
    MOV32 w9, 0x3f333333            ; 0.7
    MOV32 w10, 0x3d4ccccd           ; 0.05
    stp w9, w10, [sp, #CA_PITCH]
    MOV32 w9, 0x3f4ccccd            ; 0.8
    str w9, [sp, #CA_PITCH + 8]
    movi d14, #0                    ; change of the yaw
    movi d15, #0
    mov w20, #0
4:  cmp w20, w21
    b.ge 9f
    MOV32 w9, PI_BITS
    fmov s0, w9
    scvtf s1, w20
    fmul s0, s1, s0
    scvtf s1, w21
    fdiv s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    fmul s0, s0, s13
    fcvt d0, s0
    fmov d1, #1.5
    fadd d0, d1, d0                 ; horizontal
    ldr d1, [sp, #CA_YSCALE]
    fmul d1, d0, d1                 ; vertical
    stp d0, d1, [sp, #48]
    add x0, x19, #CR_HFAC
    bl cv_draw
    fcvt d1, s0
    ldr d0, [sp, #48]
    fmul d0, d0, d1
    str d0, [sp, #48]
    mov x0, x27
    bl _lr_float
    fmov s1, #0.25
    fmul s0, s0, s1
    fmov s1, #0.75
    fadd s0, s0, s1
    fcvt d0, s0
    scvtf s1, w20
    scvtf s2, w21
    fdiv s1, s1, s2
    fmov s2, #0.5
    fsub s1, s2, s1
    fabs s1, s1
    fmov s2, #2.0
    fmul s1, s1, s2
    fmov s2, #1.0
    fsub s1, s2, s1                 ; 1 in the middle, 0 at the ends
    ldp s2, s3, [x19, #CR_VDEF]
    fmul s1, s3, s1
    fadd s1, s2, s1
    fcvt d1, s1
    ldr d2, [sp, #56]
    fmul d1, d1, d2
    fmul d0, d1, d0
    str d0, [sp, #56]
    ADVANCE
    ldp s0, s1, [sp, #CA_PITCH]
    ldr s2, [sp, #CA_PITCH + 8]
    fmul s12, s12, s0
    fmul s0, s15, s1
    fadd s12, s12, s0
    fmul s0, s14, s1
    fadd s11, s11, s0
    fmul s15, s15, s2
    fmov s0, #0.5
    fmul s14, s14, s0
    WOBBLE 2.0
    fadd s15, s15, s0
    WOBBLE 4.0
    fadd s14, s14, s0
    mov x0, x27
    mov w1, #4
    bl _lr_bound
    cbz w0, 5f
    fmov d0, d8
    fmov d1, d10
    fmov s2, s13
    sub w0, w21, w20
    REACH
    b.hi 9f
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldp d3, d4, [sp, #48]
    bl cv_ellipsoid
5:  add w20, w20, #1
    b 4b
9:  LEAVE

; _cv_mask(WT*, w1 cx, w2 cz, u8 *mask) -> x0 blocks carved, repeats included (0 = nothing): fills the mask of
; WG_DHEIGHT*32 bytes, bit i & 7 of byte i >> 3 with i = (y - bottom)*256 + z*16 + x
FN _cv_mask
    ENTER CW_SIZE
    mov x28, sp
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    ldr x23, [x0, #WT_WG]
    ldr x24, [x23, #WG_CARV]
    mov x0, x3
    ldr w9, [x23, #WG_DHEIGHT]
    lsl w1, w9, #5
    bl _bzero
    ldp w9, w10, [x23, #WG_MINY]
    ldr w11, [x23, #WG_DMINY]
    sub w11, w9, w11
    sxtw x11, w11
    add x11, x22, x11, lsl #5
    str x11, [x28, #CW_MASK]
    add w12, w9, #1
    add w13, w9, w10
    sub w13, w13, #8
    stp w12, w13, [x28, #CW_LOW]
    stp w9, w10, [x28, #CW_MINY]
    lsl w9, w20, #4
    lsl w10, w21, #4
    stp w9, w10, [x28, #CW_BX]
    add w9, w9, #8
    add w10, w10, #8
    scvtf d0, w9
    scvtf d1, w10
    stp d0, d1, [x28, #CW_MX]
    str xzr, [x28, #CW_CELLS]
    ldr w9, [x24, #CV_N]
    cbz w9, 9f
    mov w25, #0                     ; origin (x + 8)*17 + z + 8
1:  mov w9, #17
    udiv w10, w25, w9
    msub w11, w10, w9, w25
    add w26, w20, w10
    sub w26, w26, #8
    add w27, w21, w11
    sub w27, w27, #8
    mov x0, x19
    mov w1, w26
    mov w2, w27
    bl _cl_origin
    add x22, x24, w0, uxtw #3
    add x22, x22, #CV_LIST
    mov w23, #0
2:  ldrb w9, [x22]
    cmp w23, w9
    b.hs 5f
    add x9, x24, x23, lsl #5
    add x9, x9, #CV_MUL
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    sxtw x13, w26
    sxtw x14, w27
    mul x13, x13, x11
    mul x14, x14, x12
    eor x13, x13, x14
    eor x1, x13, x10
    add x0, x28, #CW_LR
    bl _lr_seed
    add w23, w23, #1
    ldrb w9, [x22, x23]
    mov w10, #CR_SIZE
    umaddl x9, w9, w10, x24
    add x9, x9, #CV_CR
    str x9, [x28, #CW_FLOOR]        ; free until the walk
    add x0, x28, #CW_LR
    bl _lr_float
    ldr x0, [x28, #CW_FLOOR]
    ldr s1, [x0, #CR_PROB]
    fcmp s0, s1
    b.hi 2b
    ldr w9, [x0, #CR_CANYON]
    mov w1, w26
    mov w2, w27
    cbnz w9, 3f
    bl cv_cave
    b 2b
3:  bl cv_canyon
    b 2b
5:  add w25, w25, #1
    cmp w25, #17*17
    b.ne 1b
9:  ldr x0, [x28, #CW_CELLS]
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Everything together
; ---------------------------------------------------------------------------------------------------

; _wg_make(i64 seed, w1 dimension 0 overworld, 1 nether, 2 end, const char *biome report or NULL, u64 length) -> WG*
; ready for _wt_new. One thread, after _pack_open and _jm_init. NULL takes the report from the pack.
FN _wg_make
    ENTER
    mov x20, x2
    mov x21, x3
    bl _wg_new
    mov x19, x0
    mov x1, x20
    mov x2, x21
    bl _cm_init
    mov x0, x19
    bl _sf_init
    mov x0, x19
    bl _cv_init
    mov x0, x19
    LEAVE

; _wg_chunk(WT*, w1 cx, w2 cz, u16 *blocks, u8 *marks, u8 *mask): a finished chunk without features and structures
; (OverworldGenerator::generate_proto without structures). blocks: WG_DHEIGHT*256 states, index (y - bottom)*256 +
; z*16 + x. marks: WG_DHEIGHT*32 bytes, bit i & 7 of byte i >> 3: this fluid block must get an update once its
; neighbours exist. mask: as large, for the caller to throw away. Any thread, with a WT of its own.
FN _wg_chunk
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov x23, x4
    mov x24, x5
    bl _wt_begin
    mov x0, x19
    bl _cm_begin
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov x3, x24
    bl _cv_mask
    cmp x0, #0
    csel x2, x24, xzr, ne
    mov x0, x19
    mov x1, x22
    mov x3, x23
    bl _sf_chunk
    LEAVE
