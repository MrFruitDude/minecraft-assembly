; Random number generators, bit-exact with Horizon (horizon-core/src/random.rs and its random folder).
;   _xr_*  Xoroshiro128++          _lr_*  java.util.Random (48-bit LCG)
;   _wr_*  WorldgenRandom over Xoroshiro: every draw takes the top bits of one whole long
; All state lives in the caller's struct, so everything is callable from any thread.
; A bound <= 0 is an error in Horizon. Here it returns 0 and draws nothing, as there.
.include "macros.inc"
.include "contract.inc"

.set GOLDEN_RATIO, 0x9e3779b97f4a7c15
.set SILVER_RATIO, 0x6a09e667f3bcc909
.set LCG_MUL, 0x5deece66d
.set LCG_MASK, 0xffffffffffff

; out = next Xoroshiro128++ long of the state at p. Uses x9-x11.
.macro XR_NEXT out, p
    ldp x9, x10, [\p, #XR_LO]
    add \out, x9, x10
    ror \out, \out, #(64-17)
    add \out, \out, x9
    eor x10, x10, x9
    ror x11, x9, #(64-49)
    eor x11, x11, x10
    eor x11, x11, x10, lsl #21
    ror x10, x10, #(64-28)
    stp x11, x10, [\p, #XR_LO]
.endm

; Loads the LCG constants into x10 and x11 for LR_NEXT.
.macro LR_CONSTS
    MOV64 x10, LCG_MUL
    mov x11, #11
.endm
; out = the new 48-bit state after one step of the generator at p.
.macro LR_NEXT out, p
    ldr \out, [\p, #LR_STATE]
    madd \out, \out, x10, x11
    and \out, \out, #LCG_MASK
    str \out, [\p, #LR_STATE]
.endm

; v = mix_stafford13(v), with its multipliers in x10 and x11.
.macro MIX13 v
    eor \v, \v, \v, lsr #30
    mul \v, \v, x10
    eor \v, \v, \v, lsr #27
    mul \v, \v, x11
    eor \v, \v, \v, lsr #31
.endm

; _xr_seed(XR*, i64 seed). Keeps x0 and x2-x8 (the worldgen seeding relies on that).
FN _xr_seed
    MOV64 x9, SILVER_RATIO
    eor x1, x1, x9
    MOV64 x9, GOLDEN_RATIO
    add x9, x1, x9
    MOV64 x10, 0xbf58476d1ce4e5b9
    MOV64 x11, 0x94d049bb133111eb
    MIX13 x1
    MIX13 x9
    b Lstore_state

; _xr_from_state(XR*, u64 lo, u64 hi)
FN _xr_from_state
    mov x9, x2
; Stores lo = x1, hi = x9 at x0 with no pending gaussian. The all-zero state would stay zero
; forever, so it is replaced as in vanilla. Keeps x0 and x2-x8.
Lstore_state:
    orr x10, x1, x9
    cbnz x10, 1f
    MOV64 x1, GOLDEN_RATIO
    MOV64 x9, SILVER_RATIO
1:  stp x1, x9, [x0, #XR_LO]
    stp xzr, xzr, [x0, #XR_G]
    ret

; _xr_long(XR*) -> x0
FN _xr_long
    XR_NEXT x12, x0
    mov x0, x12
    ret

; _xr_int(XR*) -> w0, the low half of a long
FN _xr_int
    XR_NEXT x12, x0
    mov w0, w12
    ret

; _xr_bound(XR*, w1 bound) -> w0 in 0..bound-1
; Lemire's method: the high half of draw * bound, redrawn while the low half is under
; 2^32 % bound. That threshold is below bound, so the division is only needed when low < bound.
FN _xr_bound
    cmp w1, #0
    b.le 3f
1:  XR_NEXT x12, x0
    umull x13, w12, w1
    cmp w13, w1
    b.lo 2f
    lsr x0, x13, #32
    ret
2:  neg w14, w1
    udiv w15, w14, w1
    msub w14, w15, w1, w14
    cmp w13, w14
    b.lo 1b
    lsr x0, x13, #32
    ret
3:  mov w0, #0
    ret

; _xr_bool(XR*) -> 0 or 1
FN _xr_bool
    XR_NEXT x12, x0
    and w0, w12, #1
    ret

; _xr_float(XR*) -> s0 in [0,1): the top 24 bits / 2^24, exact
FN _xr_float
    XR_NEXT x12, x0
    lsr x12, x12, #40
    ucvtf s0, w12, #24
    ret

; _xr_double(XR*) -> d0 in [0,1): the top 53 bits / 2^53, exact
FN _xr_double
    XR_NEXT x12, x0
    lsr x12, x12, #11
    ucvtf d0, x12, #53
    ret

; _xr_fork_pos(XR*, u64 pos[2]): the factory for positional generators, two longs
FN _xr_fork_pos
    XR_NEXT x12, x0
    XR_NEXT x13, x0
    stp x12, x13, [x1]
    ret

; _xr_at(XR *out, const u64 pos[2], w2 x, w3 y, w4 z)
; Mth.getSeed: the product with x is a wrapped 32-bit one, the one with z is 64-bit.
FN _xr_at
    MOV32 w9, 3129871
    mul w9, w9, w2
    sxtw x9, w9
    MOV32 w10, 116129781
    smull x10, w4, w10
    eor x9, x9, x10
    sxtw x3, w3
    eor x9, x9, x3
    MOV32 w10, 42317861
    mul x11, x9, x9
    mul x11, x11, x10
    mov x10, #11
    madd x11, x9, x10, x11
    ldp x1, x9, [x1]
    eor x1, x1, x11, asr #16
    b Lstore_state

; _xr_hash(XR *out, const u64 pos[2], cstr name): seeded by the MD5 of the name, read as two
; big-endian words
FN _xr_hash
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x2
    bl _strlen
    mov x1, x0
    mov x0, x21
    add x2, sp, #48
    bl _CC_MD5
    ldp x1, x9, [sp, #48]
    rev x1, x1
    rev x9, x9
    ldp x10, x11, [x20]
    eor x1, x1, x10
    eor x9, x9, x11
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #64
    b Lstore_state

; _lr_seed(LR*, i64 seed)
FN _lr_seed
    MOV64 x9, LCG_MUL
    eor x1, x1, x9
    and x1, x1, #LCG_MASK
    str x1, [x0, #LR_STATE]
    stp xzr, xzr, [x0, #LR_G]
    ret

; _lr_int(LR*) -> w0, the top 32 bits of the state
FN _lr_int
    LR_CONSTS
    LR_NEXT x12, x0
    lsr x0, x12, #16
    ret

; _lr_bound(LR*, w1 bound) -> w0. Java's nextInt(bound) over 31-bit draws.
FN _lr_bound
    cmp w1, #0
    b.le 3f
    LR_CONSTS
    sub w13, w1, #1
    tst w1, w13
    b.eq 2f
1:  LR_NEXT x12, x0
    lsr x12, x12, #17
    udiv w14, w12, w1
    msub w14, w14, w1, w12          ; value = bits % bound
    sub w15, w12, w14
    adds w15, w15, w13              ; redraw when bits - value + bound - 1 leaves i32
    b.mi 1b
    mov w0, w14
    ret
2:  LR_NEXT x12, x0                 ; power of two: the top bits
    lsr x12, x12, #17
    umull x12, w12, w1
    lsr x0, x12, #31
    ret
3:  mov w0, #0
    ret

; _lr_long(LR*) -> x0. The low int is sign-extended and added, as in Java.
FN _lr_long
    LR_CONSTS
    LR_NEXT x12, x0
    LR_NEXT x13, x0
    lsr x12, x12, #16
    lsr x13, x13, #16
    sxtw x13, w13
    add x0, x13, x12, lsl #32
    ret

; _lr_bool(LR*) -> 0 or 1, the top bit
FN _lr_bool
    LR_CONSTS
    LR_NEXT x12, x0
    lsr x0, x12, #47
    ret

; _lr_float(LR*) -> s0: 24 bits / 2^24
FN _lr_float
    LR_CONSTS
    LR_NEXT x12, x0
    lsr x12, x12, #24
    ucvtf s0, w12, #24
    ret

; d0 = nextDouble of the LR at x0: (26 bits << 27) + 27 bits, / 2^53. Needs LR_CONSTS.
.macro LR_DOUBLE
    LR_NEXT x12, x0
    LR_NEXT x13, x0
    lsr x12, x12, #22
    lsr x13, x13, #21
    add x12, x13, x12, lsl #27
    ucvtf d0, x12, #53
.endm

; _lr_double(LR*) -> d0
FN _lr_double
    LR_CONSTS
    LR_DOUBLE
    ret

.macro XR_DOUBLE
    XR_NEXT x12, x0
    lsr x12, x12, #11
    ucvtf d0, x12, #53
.endm

; Body of nextGaussian over the state at x0: Marsaglia's polar method. It makes two values at a
; time and keeps the second one in the state. XR and LR share the offsets of G and HASG.
; Relies on _rng_log leaving x0 and v24-v31 alone.
.macro GAUSSIAN draw, consts
    ldr x9, [x0, #XR_HASG]
    cbz x9, 1f
    ldr d0, [x0, #XR_G]
    str xzr, [x0, #XR_HASG]
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    fmov d26, #1.0
    fmov d27, #2.0
2:  \consts
    \draw
    fmul d28, d0, d27
    fsub d28, d28, d26              ; x = 2 * draw - 1
    \draw
    fmul d29, d0, d27
    fsub d29, d29, d26              ; y
    fmul d0, d28, d28
    fmul d1, d29, d29
    fadd d30, d0, d1                ; radius, squared
    fcmp d30, d26
    b.ge 2b
    fcmp d30, #0.0
    b.eq 2b
    fmov d0, d30
    bl _rng_log
    fmov d1, #-2.0
    fmul d0, d0, d1
    fdiv d0, d0, d30
    fsqrt d1, d0
    fmul d2, d29, d1
    str d2, [x0, #XR_G]
    mov x9, #1
    str x9, [x0, #XR_HASG]
    fmul d0, d28, d1
    ldp x29, x30, [sp], #16
    ret
.endm

.macro NO_CONSTS
.endm

; _xr_gauss(XR*) -> d0
FN _xr_gauss
    GAUSSIAN XR_DOUBLE, NO_CONSTS

; _lr_gauss(LR*) -> d0
FN _lr_gauss
    GAUSSIAN LR_DOUBLE, LR_CONSTS

; Constants of fdlibm's e_log.c, in the order _rng_log loads them
.section __TEXT,__const
.p2align 3
Llog_consts:
    .quad 0x3fe62e42fee00000        ; ln 2, high part
    .quad 0x3dea39ef35793c76        ; ln 2, low part
    .quad 0x3fe5555555555593        ; LG1
    .quad 0x3fd999999997fa04        ; LG2
    .quad 0x3fd2492494229359        ; LG3
    .quad 0x3fcc71c51d8e78af        ; LG4
    .quad 0x3fc7466496cb03de        ; LG5
    .quad 0x3fc39a09d078c69f        ; LG6
    .quad 0x3fc2f112df3e5244        ; LG7
.text

; _rng_log(d0) -> d0: natural logarithm as fdlibm 5.3 computes it, which is what
; horizon-core's jmath::log is on aarch64. libm's log can differ in the last bit.
; Uses only x9-x13, v0-v7 and v16-v23. The operations and their order are fdlibm's, unfused.
FN _rng_log
    fmov x9, d0
    asr x10, x9, #32                ; hx, the high word
    mov w11, #0                     ; k
    cmp w10, #0x100, lsl #12
    b.ge 1f
    lsl x12, x9, #1                 ; zero, negative or subnormal
    cbz x12, 7f
    tbnz w10, #31, 8f
    MOV64 x12, 0x4350000000000000   ; scale a subnormal up by 2^54
    fmov d1, x12
    fmul d0, d0, d1
    fmov x9, d0
    asr x10, x9, #32
    mov w11, #-54
1:  mov w12, #0x7ff00000
    cmp w10, w12
    b.ge 9f
    ; x = 2^k * (1 + f) with sqrt(2)/2 < 1 + f < sqrt(2)
    add w11, w11, w10, asr #20
    sub w11, w11, #1023
    and w10, w10, #0xfffff
    MOV32 w12, 0x95f64
    add w12, w12, w10
    and w12, w12, #0x100000
    add w11, w11, w12, lsr #20
    eor w12, w12, #0x3ff00000
    orr w12, w12, w10
    bfi x9, x12, #32, #32
    fmov d0, x9
    fmov d1, #1.0
    fsub d1, d0, d1                 ; f
    adrp x12, Llog_consts@PAGE
    add x12, x12, Llog_consts@PAGEOFF
    ldp d16, d17, [x12]             ; ln 2
    scvtf d2, w11                   ; k as a double
    fmul d18, d2, d16               ; k * ln2_hi
    fmul d19, d2, d17               ; k * ln2_lo
    add w13, w10, #2
    and w13, w13, #0xfffff
    cmp w13, #3
    b.lo 5f

    fmov d3, #2.0
    fadd d3, d3, d1
    fdiv d3, d1, d3                 ; s = f / (2 + f)
    fmul d4, d3, d3                 ; z = s^2
    fmul d5, d4, d4                 ; w = z^2
    ldp d20, d21, [x12, #16]        ; LG1, LG2
    ldp d22, d23, [x12, #32]        ; LG3, LG4
    ldp d6, d7, [x12, #48]          ; LG5, LG6
    ldr d0, [x12, #64]              ; LG7
    fmul d7, d5, d7                 ; t1 = w * (LG2 + w * (LG4 + w * LG6))
    fadd d7, d23, d7
    fmul d7, d5, d7
    fadd d7, d21, d7
    fmul d7, d5, d7
    fmul d0, d5, d0                 ; t2 = z * (LG1 + w * (LG3 + w * (LG5 + w * LG7)))
    fadd d0, d6, d0
    fmul d0, d5, d0
    fadd d0, d22, d0
    fmul d0, d5, d0
    fadd d0, d20, d0
    fmul d0, d4, d0
    fadd d4, d0, d7                 ; r = t2 + t1
    ; Mantissas in 0x6147a..0x6b851 keep f^2/2 apart
    MOV32 w12, 0x6147a
    sub w12, w10, w12
    MOV32 w13, 0x6b851
    sub w13, w13, w10
    orr w12, w12, w13
    cmp w12, #0
    b.le 3f
    fmov d5, #0.5
    fmul d5, d5, d1
    fmul d5, d5, d1                 ; hfsq = 0.5 * f * f
    fadd d6, d5, d4
    fmul d6, d3, d6                 ; s * (hfsq + r)
    cbz w11, 2f
    fadd d6, d6, d19                ; k ln2_hi - ((hfsq - (s*(hfsq+r) + k ln2_lo)) - f)
    fsub d6, d5, d6
    fsub d6, d6, d1
    fsub d0, d18, d6
    ret
2:  fsub d6, d5, d6                 ; f - (hfsq - s*(hfsq+r))
    fsub d0, d1, d6
    ret
3:  fsub d5, d1, d4
    fmul d5, d3, d5                 ; s * (f - r)
    cbz w11, 4f
    fsub d5, d5, d19                ; k ln2_hi - ((s*(f-r) - k ln2_lo) - f)
    fsub d5, d5, d1
    fsub d0, d18, d5
    ret
4:  fsub d0, d1, d5
    ret

5:  fcmp d1, #0.0                   ; |f| < 2^-20: a short series
    b.ne 6f
    movi d0, #0
    cbz w11, 10f
    fadd d0, d18, d19
    ret
6:  MOV64 x12, 0x3fd5555555555555   ; 1/3
    fmov d3, x12
    fmul d3, d3, d1
    fmov d4, #0.5
    fsub d3, d4, d3
    fmul d4, d1, d1
    fmul d3, d4, d3                 ; r = f * f * (0.5 - f / 3)
    fsub d0, d1, d3
    cbz w11, 10f
    fsub d3, d3, d19                ; k ln2_hi - ((r - k ln2_lo) - f)
    fsub d3, d3, d1
    fsub d0, d18, d3
10: ret
7:  MOV64 x9, 0xfff0000000000000    ; log(0) = -inf
    fmov d0, x9
    ret
8:  MOV64 x9, 0x7ff8000000000000    ; log(negative) = NaN
    fmov d0, x9
    ret
9:  fadd d0, d0, d0                 ; inf or NaN
    ret

; _wr_long(XR*) -> x0: two draws of 32 bits, the second one sign-extended and added.
; Keeps x1-x8 and x14-x17.
FN _wr_long
    XR_NEXT x12, x0
    XR_NEXT x13, x0
    and x12, x12, #0xffffffff00000000
    add x0, x12, x13, asr #32
    ret

; _wr_bound(XR*, w1 bound) -> w0. Java's nextInt(bound), with the top 31 bits of a long as draw.
FN _wr_bound
    cmp w1, #0
    b.le 3f
    sub w13, w1, #1
    tst w1, w13
    b.eq 2f
1:  XR_NEXT x12, x0
    lsr x12, x12, #33
    udiv w14, w12, w1
    msub w14, w14, w1, w12
    sub w15, w12, w14
    adds w15, w15, w13
    b.mi 1b
    mov w0, w14
    ret
2:  XR_NEXT x12, x0
    lsr x12, x12, #33
    umull x12, w12, w1
    lsr x0, x12, #31
    ret
3:  mov w0, #0
    ret

; _wr_float(XR*) -> s0: the top 24 bits of a long, so the same as _xr_float
FN _wr_float
    b _xr_float

; _wr_double(XR*) -> d0: 26 bits of one long and 27 of the next
FN _wr_double
    XR_NEXT x12, x0
    XR_NEXT x13, x0
    lsr x12, x12, #38
    lsr x13, x13, #37
    add x12, x13, x12, lsl #27
    ucvtf d0, x12, #53
    ret

; _wr_decoration_seed(XR*, i64 seed, w2 x, w3 z) -> x0: seeds the generator for a chunk's
; features (x, z are the chunk's minimum block coordinates) and returns that seed
FN _wr_decoration_seed
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x4, x0
    mov x5, x1
    bl _xr_seed
    bl _wr_long
    orr x6, x0, #1
    mov x0, x4
    bl _wr_long
    orr x7, x0, #1
    sxtw x2, w2
    sxtw x3, w3
    mul x6, x6, x2
    madd x6, x7, x3, x6
    eor x5, x5, x6
    mov x0, x4
    mov x1, x5
    bl _xr_seed
    mov x0, x5
    ldp x29, x30, [sp], #16
    ret

; _wr_feature_seed(XR*, i64 decoration seed, w2 index, w3 step)
FN _wr_feature_seed
    mov w9, #10000
    mul w9, w9, w3
    add x1, x1, w2, sxtw
    add x1, x1, w9, sxtw
    b _xr_seed
