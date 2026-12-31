; Tests for rng.s. Literals come from Horizon's unit tests (random.rs, random/hash.rs, jmath.rs and
; random/worldgen/oracle_tests.rs), whose values were read from Java. The replay tests redo Java's
; and Lemire's bounded draw here from the raw draws.
.include "test.inc"

; x0 == want, as 64 bits
.macro EQ name, idx, want
    MOV64 x9, \want
    cmp x0, x9
    cset x0, eq
    CHECK "\name", \idx
.endm
; w0 == want, as 32 bits
.macro EQW name, idx, want
    MOV32 w9, \want
    cmp w0, w9
    cset x0, eq
    CHECK "\name", \idx
.endm
; x0 == a register
.macro EQR name, idx, r
    cmp x0, \r
    cset x0, eq
    CHECK "\name", \idx
.endm
; \f(state at sp)
.macro ON_SP f
    mov x0, sp
    CKCALL \f
.endm
.macro BOUND f, b
    mov x0, sp
    MOV32 w1, \b
    CKCALL \f
.endm
.macro SEED f, r
    mov x0, sp
    mov x1, \r
    CKCALL \f
.endm

.section __TEXT,__const
.p2align 3
seeds:  .quad 0, 1, -1, 42, 0x5EED2026, 0x8000000000000000, 0x7fffffffffffffff
.set NSEEDS, 7
bounds: .long 1, 2, 3, 5, 6, 7, 16, 17, 33, 100, 129, 1000, 1 << 30, (1 << 30) + 1, 715827883, 0x7fffffff
.set NBOUNDS, 16
; seed, four gaussians, then three from a fork. Horizon's own table is one ulp away in four
; seed 42 values: they need a correctly rounded log (probably read from x86 Java), while jmath::log on
; aarch64 is fdlibm. Those four here are from java.util.Random on an arm64 JDK, which agrees with fdlibm.
.p2align 3
gauss_lr:
    .quad 0, 0x3fe9ae59d1d6f861, 0xbfecd9772eb2e0c8, 0x4000a5b9cca3a4b8, 0x3fe870cf65026a96
    .quad 0x3fd869e63cbd17c0, 0x3feff985c795ea37, 0xbff0395cc4afc729
    .quad 42, 0x3ff2453e82115d86, 0x3fed6bca38120847, 0xbfee654eb7a040c2, 0xbff1b63b72513280
    .quad 0x3fb9f1cf58233c9d, 0xbffb87dfa90f6220, 0xbff80034e6c0adad
    .quad -1, 0x3ffc90b7b3790a3a, 0xbfed740e27d7f93c, 0x3fdf2a0338e45a13, 0x3fdd3daa8a1780ed
    .quad 0xbfeafc2d6c3854f0, 0xbff7843c956d8637, 0x3fe0bccf87ef924a
gauss_xr:
    .quad 0, 0xbfdf10e821b3b757, 0x3fdbc687897270ba, 0xbfd5034d41ee3932, 0xbfe02b016f6cd997
    .quad 0xbff0bec17b36ddb4, 0x3fd277e2c2b98435, 0xbfd831338003ed50
    .quad 42, 0x3ff77d684b3757f5, 0xbfe386819688b030, 0x3fe326927277ed25, 0xbff8b2091c41d9ce
    .quad 0x3ff3ea1c8d001a96, 0x3ff00497eed6d3c6, 0xc007114a38fe6514
    .quad -1, 0x3fa4ce4899270884, 0x3fe3ddcabef94609, 0x3fd440a29f6f5899, 0x3fe90e23f3ce43a6
    .quad 0x40073879a949ae03, 0x3ff34618a8e43866, 0xbfe7970b8ccd8c43
; argument and logarithm: fdlibm literals from jmath.rs and jmath/fdlibm.rs, then edges
logs:
    .quad 0x40569150fe105e6f, 0x401202e102f27b78
    .quad 0x3ff5dec70f518390, 0x3fd4009cda1f8856
    .quad 0x3feb3d17325d493e, 0xbfc49ee8c4866f84
    .quad 0x3fe735a40edf77ba, 0xbfd48e1816b18bf2
    .quad 0x0006204cc2b51c13, 0xc0862ad9fbcaf99b
    .quad 0x3feffffffffffd15, 0xbd37580000000110
    .quad 0x3fe0000000000000, 0xbfe62e42fefa39ef
    .quad 0x4000000000000000, 0x3fe62e42fefa39ef
    .quad 0x3ff0000000000000, 0
    .quad 0, 0xfff0000000000000
    .quad 0x8000000000000000, 0xfff0000000000000
    .quad 0xbff0000000000000, 0x7ff8000000000000
    .quad 0x7ff0000000000000, 0x7ff0000000000000
.set NLOGS, 13
.text

; Gaussian table test: \table rows against \g after \seed. \fork reseeds the state at sp from itself.
.macro GAUSS_TABLE name, table, seed, g, fork
    ADR x19, \table
    mov x20, #0
1:  ldr x1, [x19], #8
    mov x0, sp
    CKCALL \seed
    mov x21, #0
2:  cmp x21, #4
    b.ne 3f
    \fork
3:  ON_SP \g
    fmov x0, d0
    ldr x9, [x19], #8
    EQR "\name", x20, x9
    add x20, x20, #1
    add x21, x21, #1
    cmp x21, #7
    b.ne 2b
    cmp x20, #21
    b.ne 1b
.endm
.macro FORK_LR
    ON_SP _lr_long
    mov x22, x0
    SEED _lr_seed, x22
.endm
.macro FORK_XR
    ON_SP _xr_long
    mov x22, x0
    ON_SP _xr_long
    mov x2, x0
    SEED _xr_from_state, x22
.endm

; Replays \f(bound) over every seed and bound. \replay sets w22 to the expected value from the second
; state at sp+32, for the bound in w26, and counts redraws in x27.
.macro REPLAY name, seed, f, replay
    mov x19, #0
    mov x27, #0
1:  ADR x9, seeds
    ldr x25, [x9, x19, lsl #3]
    mov x20, #0
2:  ADR x9, bounds
    ldr w26, [x9, x20, lsl #2]
    SEED \seed, x25
    add x0, sp, #32
    mov x1, x25
    CKCALL \seed
    mov x21, #64
3:  mov x0, sp
    mov w1, w26
    CKCALL \f
    mov w23, w0
    bl \replay
    cmp w23, w22
    cset x0, eq
    CHECK "\name", x26
    subs x21, x21, #1
    b.ne 3b
    ldp x9, x10, [sp]               ; same state, so the same number of draws
    ldp x11, x12, [sp, #32]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset x0, eq
    CHECK "\name state", x26
    add x20, x20, #1
    cmp x20, #NBOUNDS
    b.ne 2b
    add x19, x19, #1
    cmp x19, #NSEEDS
    b.ne 1b
    cmp x27, #100                   ; the redraw path was really taken
    cset x0, hi
    CHECK "\name redraws", x27
.endm

; w22 = Java's nextInt(w26) over 31-bit draws from \draw (called with x0 = second state)
.macro JAVA_REPLAY label, draw, shift
\label:
    stp x29, x30, [sp, #-16]!
1:  add x0, sp, #48
    bl \draw
    lsr x9, x0, #\shift             ; 31 bits
    sub w10, w26, #1
    tst w26, w10
    b.ne 2f
    mul x9, x9, x26
    lsr x22, x9, #31
    b 3f
2:  udiv x11, x9, x26
    msub x22, x11, x26, x9
    sub x11, x9, x22
    add x11, x11, x10
    lsr x11, x11, #31               ; past i32::MAX: redraw
    cbz x11, 3f
    add x27, x27, #1
    b 1b
3:  ldp x29, x30, [sp], #16
    ret
.endm
lr_bits32:                          ; _lr_int zero-extended
    stp x29, x30, [sp, #-16]!
    bl _lr_int
    mov w0, w0
    ldp x29, x30, [sp], #16
    ret
JAVA_REPLAY replay_lr, lr_bits32, 1
JAVA_REPLAY replay_wr, _xr_long, 33
replay_xr:                          ; Lemire, with 2^32 % bound taken in 64 bits
    stp x29, x30, [sp, #-16]!
1:  add x0, sp, #48
    bl _xr_long
    mov w9, w0
    mul x9, x9, x26
    lsr x22, x9, #32
    mov w9, w9
    mov x10, #0x100000000
    udiv x11, x10, x26
    msub x10, x11, x26, x10
    cmp x9, x10
    b.hs 2f
    add x27, x27, #1
    b 1b
2:  ldp x29, x30, [sp], #16
    ret

; fixture(name, exact size) -> bytes, or NULL after printing SKIP. A wrong size is a failure.
fixture:
    ENTER 544
    mov x19, x0
    mov x20, x1
    str x0, [sp]
    add x0, sp, #16
    mov x1, #512
    CSTR x2, "test/fixtures/%s"
    bl _snprintf
    add x0, sp, #16
    add x1, sp, #528
    bl _rt_read_file
    mov x21, x0
    str x19, [sp]
    cbnz x0, 1f
    CSTR x0, "SKIP %s\n"
    bl _printf
    b 2f
1:  CSTR x0, "ran %s\n"
    bl _printf
    ldr x9, [sp, #528]
    cmp x9, x20
    cset x0, eq
    CHECK "fixture size", x9
    ldr x9, [sp, #528]
    cmp x9, x20
    csel x21, x21, xzr, eq
2:  mov x0, x21
    LEAVE

; One group of 8 draws of a stream fixture: reseed, then compare each with the record at x19
.macro GROUP name, seed, off, size, call, ret
    ldr x1, [x19]
    mov x0, sp
    CKCALL \seed
    mov x21, #0
1:  mov x0, sp
    ADR x9, bounds8
    ldr w1, [x9, x21, lsl #2]
    CKCALL \call
    \ret
    add x9, x19, #\off
.if \size == 8
    ldr x9, [x9, x21, lsl #3]
.else
    mov w0, w0
    ldr w9, [x9, x21, lsl #2]
.endif
    EQR "\name", x20, x9
    add x21, x21, #1
    cmp x21, #8
    b.ne 1b
.endm
.macro R_X
.endm
.macro R_S
    fmov w0, s0
.endm
.macro R_D
    fmov x0, d0
.endm
; A whole rng_xoro.bin / rng_legacy.bin. \p is xr or lr.
.macro STREAM p, file
    CSTR x0, "\file"
    mov x1, #16*264
    bl fixture
    cbz x0, 9f
    mov x19, x0
    mov x20, #0
2:  GROUP "\p long", _\p\()_seed, 8, 8, _\p\()_long, R_X
    GROUP "\p bound", _\p\()_seed, 72, 4, _\p\()_bound, R_X
    GROUP "\p float", _\p\()_seed, 104, 4, _\p\()_float, R_S
    GROUP "\p double", _\p\()_seed, 136, 8, _\p\()_double, R_D
    GROUP "\p gauss", _\p\()_seed, 200, 8, _\p\()_gauss, R_D
    add x19, x19, #264
    add x20, x20, #1
    cmp x20, #16
    b.ne 2b
9:
.endm
.section __TEXT,__const
.p2align 2
bounds8: .long 1, 2, 3, 7, 10, 100, 256, 1000003
.text

FN _main
    ENTER 128
    ; Uninitialised state: seeding must overwrite all of it
    mov x9, #-1
    stp x9, x9, [sp]
    stp x9, x9, [sp, #16]
    stp x9, x9, [sp, #32]
    stp x9, x9, [sp, #48]

    ; java.util.Random
    SEED _lr_seed, #0
    ON_SP _lr_int
    EQW "lr int", #0, -1155484576
    ON_SP _lr_int
    EQW "lr int", #1, -723955400
    SEED _lr_seed, #42
    ON_SP _lr_int
    EQW "lr int", #2, -1170105035
    SEED _lr_seed, #0
    ON_SP _lr_long
    EQ "lr long", #0, -4962768465676381896
    SEED _lr_seed, #0
    BOUND _lr_bound, 1
    EQW "lr bound", #0, 0
    BOUND _lr_bound, 16
    EQW "lr bound", #1, 13
    BOUND _lr_bound, 16
    EQW "lr bound", #2, 3
    ON_SP _lr_long
    EQ "lr long", #1, -7261648964369397258
    REPLAY "lr replay", _lr_seed, _lr_bound, replay_lr

    ; Float, double and bool against the ints of the same stream
    mov x19, #0
1:  ADR x9, seeds
    ldr x25, [x9, x19, lsl #3]
    SEED _lr_seed, x25
    ON_SP _lr_int
    mov w20, w0
    ON_SP _lr_int
    mov w21, w0
    SEED _lr_seed, x25
    ON_SP _lr_float
    lsr w9, w20, #8
    scvtf s1, w9
    MOV32 w9, 0x33800000            ; 2^-24
    fmov s2, w9
    fmul s1, s1, s2
    fmov w0, s0
    fmov w9, s1
    cmp w0, w9
    cset x0, eq
    CHECK "lr float", x19
    SEED _lr_seed, x25
    ON_SP _lr_double
    lsr w9, w20, #6
    lsr w10, w21, #5
    add x9, x10, x9, lsl #27
    scvtf d1, x9
    MOV64 x9, 0x3ca0000000000000    ; 2^-53
    fmov d2, x9
    fmul d1, d1, d2
    fmov x0, d0
    fmov x9, d1
    EQR "lr double", x19, x9
    SEED _lr_seed, x25
    ON_SP _lr_bool
    cmp w0, w20, lsr #31
    cset x0, eq
    CHECK "lr bool", x19

    ; The same for Xoroshiro and its worldgen adapter
    SEED _xr_seed, x25
    ON_SP _xr_long
    mov x20, x0
    ON_SP _xr_long
    mov x21, x0
    SEED _xr_seed, x25
    ON_SP _xr_int
    cmp w0, w20
    cset x0, eq
    CHECK "xr int", x19
    ON_SP _xr_bool
    and w9, w21, #1
    cmp w0, w9
    cset x0, eq
    CHECK "xr bool", x19
    SEED _xr_seed, x25
    ON_SP _xr_float
    lsr x9, x20, #40
    scvtf s1, w9
    MOV32 w9, 0x33800000
    fmov s2, w9
    fmul s1, s1, s2
    fmov w22, s1
    fmov w0, s0
    cmp w0, w22
    cset x0, eq
    CHECK "xr float", x19
    SEED _xr_seed, x25
    ON_SP _wr_float
    fmov w0, s0
    cmp w0, w22
    cset x0, eq
    CHECK "wr float", x19
    SEED _xr_seed, x25
    ON_SP _xr_double
    lsr x9, x20, #11
    scvtf d1, x9
    MOV64 x9, 0x3ca0000000000000
    fmov d2, x9
    fmul d1, d1, d2
    fmov x0, d0
    fmov x9, d1
    EQR "xr double", x19, x9
    SEED _xr_seed, x25
    ON_SP _wr_double
    lsr x9, x20, #38
    lsr x10, x21, #37
    add x9, x10, x9, lsl #27
    scvtf d1, x9
    MOV64 x9, 0x3ca0000000000000
    fmov d2, x9
    fmul d1, d1, d2
    fmov x0, d0
    fmov x9, d1
    EQR "wr double", x19, x9
    SEED _xr_seed, x25              ; the positional factory is the next two longs
    mov x0, sp
    add x1, sp, #64
    CKCALL _xr_fork_pos
    ldp x9, x10, [sp, #64]
    cmp x9, x20
    ccmp x10, x21, #0, eq
    cset x0, eq
    CHECK "fork_pos", x19
    add x19, x19, #1
    cmp x19, #NSEEDS
    b.ne 1b

    ; Xoroshiro and WorldgenRandom values from the jar
    SEED _xr_seed, #0
    BOUND _xr_bound, 1
    EQW "xr bound", #0, 0
    BOUND _xr_bound, 16
    EQW "xr bound", #1, 2
    BOUND _xr_bound, 16
    EQW "xr bound", #2, 2
    ON_SP _xr_long
    EQ "xr long", #0, 2160572957309072155
    REPLAY "xr replay", _xr_seed, _xr_bound, replay_xr
    SEED _xr_seed, #0
    BOUND _wr_bound, 1
    EQW "wr bound", #0, 0
    BOUND _wr_bound, 16
    EQW "wr bound", #1, 12
    BOUND _wr_bound, 16
    EQW "wr bound", #2, 4
    ON_SP _wr_long
    EQ "wr long", #0, 2160572956399813066
    REPLAY "wr replay", _xr_seed, _wr_bound, replay_wr
    mov x0, sp
    mov x1, #0
    mov w2, #16
    mov w3, #-32
    CKCALL _wr_decoration_seed
    mov x19, x0
    EQ "decoration seed", #0, -7422581477381670832
    mov x0, sp
    mov x1, x19
    mov w2, #3
    mov w3, #2
    CKCALL _wr_feature_seed
    BOUND _wr_bound, 16
    EQW "feature seed", #0, 4
    BOUND _wr_bound, 16
    EQW "feature seed", #1, 9

    ; A bound that is not positive returns 0 and draws nothing
    SEED _xr_seed, #7
    SEED _lr_seed, #7
    ldr x19, [sp]
    BOUND _lr_bound, 0
    EQW "lr bound 0", #0, 0
    BOUND _lr_bound, 0x80000000
    EQW "lr bound min", #0, 0
    ldr x0, [sp]
    EQR "lr bound 0 state", #0, x19
    SEED _xr_seed, #7
    ldp x19, x20, [sp]
    BOUND _xr_bound, 0
    EQW "xr bound 0", #0, 0
    BOUND _wr_bound, -1
    EQW "wr bound -1", #0, 0
    ldp x0, x9, [sp]
    cmp x9, x20
    ccmp x0, x19, #0, eq
    cset x0, eq
    CHECK "xr bound 0 state", #0

    ; The all-zero state is replaced
    mov x0, sp
    mov x1, #0
    mov x2, #0
    CKCALL _xr_from_state
    ldr x0, [sp]
    EQ "zero state lo", #0, 0x9e3779b97f4a7c15
    ldr x0, [sp, #8]
    EQ "zero state hi", #0, 0x6a09e667f3bcc909

    ; Positional: with a zero factory the state's low word is Mth.getSeed itself. Expected values
    ; were worked out from the formula with big integers.
.macro AT x, y, z, want
    mov x9, #5
    stp xzr, x9, [sp, #64]
    mov x0, sp
    add x1, sp, #64
    MOV32 w2, \x
    MOV32 w3, \y
    MOV32 w4, \z
    CKCALL _xr_at
    ldr x0, [sp]
    EQ "at lo", #\y, \want
    ldr x0, [sp, #8]
    EQ "at hi", #\y, 5
.endm
    AT 0, 0, 0, 0
    AT 1, 0, 0, 0x7908515f475b
    AT -1000, 320, 5000, 0x8deded1a510
    AT 123456, -64, -654321, 0xffffe72a5298b961
    AT -2147483648, -1, 2147483647, 0x7ba2d040b4bb

    ; Named: RFC 1321 vectors, read big-endian and mixed with the factory
.macro HASH idx, text, lo, hi
    mov x9, #1
    mov x10, #2
    stp x9, x10, [sp, #64]
    mov x0, sp
    add x1, sp, #64
    CSTR x2, "\text"
    CKCALL _xr_hash
    ldr x0, [sp]
    EQ "hash lo", #\idx, (\lo ^ 1)
    ldr x0, [sp, #8]
    EQ "hash hi", #\idx, (\hi ^ 2)
.endm
    HASH 0, "", 0xd41d8cd98f00b204, 0xe9800998ecf8427e
    HASH 1, "abc", 0x900150983cd24fb0, 0xd6963f7d28e17f72
    HASH 2, "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789", 0xd174ab98d277d9f5, 0xa5611c2c9f419d9f

    ; Logarithm and gaussians
    ADR x19, logs
    mov x20, #0
1:  ldr d0, [x19], #8
    CKCALL _rng_log
    fmov x0, d0
    ldr x9, [x19], #8
    EQR "log", x20, x9
    add x20, x20, #1
    cmp x20, #NLOGS
    b.ne 1b
    GAUSS_TABLE "lr gauss table", gauss_lr, _lr_seed, _lr_gauss, FORK_LR
    GAUSS_TABLE "xr gauss table", gauss_xr, _xr_seed, _xr_gauss, FORK_XR
    ; Reseeding drops the pending second value (the tables end on an odd draw, so one is pending)
    SEED _xr_seed, #0
    ON_SP _xr_gauss
    fmov x0, d0
    EQ "xr reseed", #0, 0xbfdf10e821b3b757
    SEED _lr_seed, #0
    ON_SP _lr_gauss
    SEED _lr_seed, #0
    ON_SP _lr_gauss
    fmov x0, d0
    EQ "lr reseed", #0, 0x3fe9ae59d1d6f861

    ; Bulk checks: h = h*31 + bits over 200000 results, against java.util.Random and StrictMath.log
.macro SWEEP name, seed, want, draw:vararg
    SEED _lr_seed, #\seed
    MOV32 w19, 200000
    mov x20, #0
1:  \draw
    fmov x9, d0
    lsl x10, x20, #5
    sub x20, x10, x20
    add x20, x20, x9
    subs x19, x19, #1
    b.ne 1b
    mov x0, x20
    EQ "\name", #0, \want
.endm
.macro D_GAUSS
    ON_SP _lr_gauss
.endm
.macro D_WIDE                       ; any positive double
    ON_SP _lr_long
    and x0, x0, #0x7fffffffffffffff
    and x0, x0, #0xffefffffffffffff
    fmov d0, x0
    CKCALL _rng_log
.endm
.macro D_NEAR                       ; 0.5 to 2
    ON_SP _lr_double
    fmov d1, #1.5
    fmov d2, #0.5
    fmul d0, d0, d1
    fadd d0, d0, d2
    CKCALL _rng_log
.endm
.macro D_TINY                       ; 1 +- 2^-21, the short series
    ON_SP _lr_double
    fmov d1, #0.5
    MOV64 x9, 0x3eb0000000000000
    fmov d2, x9
    fmov d3, #1.0
    fsub d0, d0, d1
    fmul d0, d0, d2
    fadd d0, d0, d3
    CKCALL _rng_log
.endm
.macro D_SUB                        ; subnormals
    ON_SP _lr_long
    lsr x0, x0, #12
    fmov d0, x0
    CKCALL _rng_log
.endm
    SWEEP "gauss sweep", 12345, 0x3c60d63dbb5a3e85, D_GAUSS
    SWEEP "log sweep wide", 1, 0x8666f583f6b5fea1, D_WIDE
    SWEEP "log sweep near 1", 2, 0x99f3da2438839623, D_NEAR
    SWEEP "log sweep series", 3, 0x6945f815073c9e23, D_TINY
    SWEEP "log sweep subnormal", 4, 0x6200e377c8d728ac, D_SUB

    ; Fixtures
    STREAM xr, "rng_xoro.bin"
    STREAM lr, "rng_legacy.bin"

    CSTR x0, "rng_at.bin"
    mov x1, #512*32
    bl fixture
    cbz x0, 9f
    mov x19, x0
    mov x20, #0
1:  ldr x25, [x19]
    SEED _xr_seed, x25
    mov x0, sp
    add x1, sp, #64
    CKCALL _xr_fork_pos
    add x0, sp, #32
    add x1, sp, #64
    ldp w2, w3, [x19, #8]
    ldr w4, [x19, #16]
    CKCALL _xr_at
    add x0, sp, #32
    CKCALL _xr_long
    ldr x9, [x19, #24]
    EQR "at", x20, x9
    add x19, x19, #32
    add x20, x20, #1
    cmp x20, #512
    b.ne 1b
9:
    CSTR x0, "rng_hash.bin"
    mov x1, #96*48
    bl fixture
    cbz x0, 9f
    mov x19, x0
    mov x20, #0
1:  ldr x25, [x19]
    SEED _xr_seed, x25
    mov x0, sp
    add x1, sp, #64
    CKCALL _xr_fork_pos
    add x0, sp, #32
    add x1, sp, #64
    add x2, x19, #8
    CKCALL _xr_hash
    add x0, sp, #32
    CKCALL _xr_long
    ldr x9, [x19, #32]
    EQR "hash first", x20, x9
    add x0, sp, #32
    CKCALL _xr_long
    ldr x9, [x19, #40]
    EQR "hash second", x20, x9
    add x19, x19, #48
    add x20, x20, #1
    cmp x20, #96
    b.ne 1b
9:
    CSTR x0, "rng_decoration.bin"
    mov x1, #512*56
    bl fixture
    cbz x0, 9f
    mov x19, x0
    mov x20, #0
1:  mov x0, sp
    ldr x1, [x19]
    ldp w2, w3, [x19, #8]
    CKCALL _wr_decoration_seed
    ldr x9, [x19, #16]
    EQR "decoration", x20, x9
    mov x0, sp
    ldr x1, [x19, #16]
    mov w2, #3
    mov w3, #9
    CKCALL _wr_feature_seed
.irp i, 0, 1, 2, 3
    mov x0, sp
    ADR x9, deco_bounds
    ldr w1, [x9, #4*\i]
    CKCALL _wr_bound
    mov w0, w0
    ldr w9, [x19, #24+4*\i]
    EQR "decoration bound", x20, x9
.endr
    ON_SP _wr_float
    fmov w0, s0
    ldr w9, [x19, #40]
    EQR "decoration float", x20, x9
    ON_SP _wr_double
    fmov x0, d0
    ldr x9, [x19, #48]
    EQR "decoration double", x20, x9
    add x19, x19, #56
    add x20, x20, #1
    cmp x20, #512
    b.ne 1b
9:
    CSTR x0, "rng"
    bl _t_done
    LEAVE
.section __TEXT,__const
.p2align 2
deco_bounds: .long 16, 16, 5, 100
