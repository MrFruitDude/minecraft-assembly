;   tools/t.sh noise rng
.include "test.inc"
.zerofill __DATA,__bss,pn,PN_SIZE,4
.zerofill __DATA,__bss,pn2,PN_SIZE,4
.zerofill __DATA,__bss,nn,NN_SIZE,4
.zerofill __DATA,__bss,nn2,NN_SIZE,4

.section __TEXT,__const
.p2align 3
amps0: .double 1, 1, 2, 2, 2, 1, 1, 1, 1
amps1: .double 1, 1, 1, 1
amps2: .double 1
amps3: .double 1, 0, 0, 1
amps4: .double 1, 1
; normal.bin configurations: base octave, count, amplitudes
.p2align 3
configs:
    .quad -9, 9, amps0 - configs
    .quad -7, 4, amps1 - configs
    .quad -3, 1, amps2 - configs
    .quad -8, 4, amps3 - configs
    .quad -6, 2, amps4 - configs
amps_zero: .double 0, 0, 0
; Pairs of coordinates that wrap to the same place: period 2^25, range [-2^24, 2^24)
wraps:
    .double 0.5, 33554432.5
    .double -3.25, -33554435.25
    .double 1000.125, -335543319.875        ; 1000.125 - 10 * 2^25
    .double -16777216.0, 16777216.0
    .double -16777216.0, -50331648.0
    .double -16777215.5, 16777216.5
    .quad 0xc170000000000000, 0x416fffffffffffff ; the double below 2^24 rounds to the far edge
    .double 0.0, 1.0e20                     ; a multiple of 2^25 once rounded
.set NWRAPS, 8
.text

; java.util.Random, written here so that the literal vectors below do not depend on rng.s.
; x0 = state pointer, w1 = bits -> w0
Ljbits:
    ldr x9, [x0]
    MOV64 x10, 0x5deece66d
    mul x9, x9, x10
    add x9, x9, #11
    and x9, x9, #0xffffffffffff
    str x9, [x0]
    mov w10, #48
    sub w10, w10, w1
    lsr x0, x9, x10
    ret
; x0 = state pointer -> x0 = nextLong
Ljlong:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w1, #32
    bl Ljbits
    lsl x20, x0, #32
    mov x0, x19
    mov w1, #32
    bl Ljbits
    add x0, x20, w0, sxtw
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; GradientTable::new over java.util.Random. x0 = PN, x1 = state pointer, d0 = offset scale
Ljtable:
    ENTER 16
    fmov d8, d0
    mov x19, x0
    mov x20, x1
    mov x21, #0
1:  mov x0, x20
    mov w1, #26
    bl Ljbits
    uxtw x22, w0
    mov x0, x20
    mov w1, #27
    bl Ljbits
    add x0, x0, x22, lsl #27
    ucvtf d0, x0
    mov x9, #0x3ca0000000000000     ; 2^-53
    fmov d1, x9
    fmul d0, d0, d1
    fmul d0, d0, d8
    str d0, [x19, x21, lsl #3]
    add x21, x21, #1
    cmp x21, #3
    b.ne 1b
    add x19, x19, #PN_PERM
    mov x21, #0
2:  strb w21, [x19, x21]
    add x21, x21, #1
    cmp x21, #256
    b.ne 2b
    mov x21, #0
3:  mov w22, #256
    sub w22, w22, w21               ; bound
4:  mov x0, x20
    mov w1, #31
    bl Ljbits
    sub w9, w22, #1
    tst w22, w9
    b.ne 5f
    mul x0, x0, x22                 ; power of two
    lsr x0, x0, #31
    b 6f
5:  udiv w10, w0, w22
    msub w10, w10, w22, w0
    sub w11, w0, w10
    adds w11, w11, w9
    b.mi 4b
    mov w0, w10
6:  add x9, x21, w0, uxtw
    ldrb w10, [x19, x21]
    ldrb w11, [x19, x9]
    strb w11, [x19, x21]
    strb w10, [x19, x9]
    add x21, x21, #1
    cmp x21, #256
    b.ne 3b
    ldrb w9, [x19]
    strb w9, [x19, #256]
    LEAVE

; Ljseed(state pointer, x1 seed)
Ljseed:
    MOV64 x9, 0x5deece66d
    eor x9, x9, x1
    and x9, x9, #0xffffffffffff
    str x9, [x0]
    ret

; x0 = fixture name -> x0 = bytes or 0 with a SKIP line, x1 = size
Lload:
    ENTER 528
    mov x19, x0
    str x0, [sp]
    add x0, sp, #16
    mov x1, #512
    CSTR x2, "test/fixtures/%s"
    bl _snprintf
    add x0, sp, #16
    add x1, sp, #8
    bl _rt_read_file
    mov x20, x0
    str x19, [sp]
    CSTR x0, "SKIP %s\n"
    cbz x20, 1f                     ; the size is the second vararg already
    CSTR x0, "ran  %s (%ld bytes)\n"
1:  bl _printf
    mov x0, x20
    ldr x1, [sp, #8]
    LEAVE

; Compares s0/d0 with an expected bit pattern
.macro CHECKS bits, name, idx
    fmov w9, s0
    MOV32 w10, \bits
    cmp w9, w10
    cset x0, eq
    CHECK "\name", \idx
.endm

; Values from the unit tests in noise/mod.rs, captured there from the vanilla server
Lliterals:
    ENTER 48
    ADR x19, pn
    mov x0, sp
    mov x1, #0
    bl Ljseed
    mov x0, x19
    mov x1, sp
    mov x9, #0x4070000000000000
    fmov d0, x9
    bl Ljtable
    mov x0, sp                      ; the table took the right number of draws
    bl Ljlong
    MOV64 x9, -6819959017335327829
    cmp x0, x9
    cset x0, eq
    CHECK "java stream", #0
    mov x0, x19
    movi d0, #0
    movi d1, #0
    movi d2, #0
    CKCALL _perlin_get3
    CHECKS 3183733582, "perlin literal", #0
    mov x0, x19
    movi d0, #0
    movi d1, #0
    CKCALL _perlin_get2
    CHECKS 3183733582, "perlin literal", #1
    mov x0, x19
    movi d0, #0
    fneg d0, d0
    fmov d1, d0
    fmov d2, d0
    CKCALL _perlin_get3
    CHECKS 3183733582, "perlin literal", #2
    ; simplex on the same table without offsets
    stp xzr, xzr, [x19]
    str xzr, [x19, #16]
    mov x0, x19
    fmov d0, #0.25
    fmov d1, #0.75
    CKCALL _simplex_get2
    fcvt s0, d0
    CHECKS 3146180247, "simplex literal", #0
    ; Normal noise over java.util.Random: octaves -3 and -1 with weights 4/7 and 1/7. Generators
    ; are seeded with the fork's seed xor String.hashCode of the name (31-polynomial, by loop).
    ADR x20, nn
    mov x9, #4
    str x9, [x20, #NN_COUNT]
    mov x0, sp
    mov x1, #0
    bl Ljseed
    mov x0, sp
    bl Ljlong
    str x0, [sp, #16]
    mov x0, sp
    bl Ljlong
    str x0, [sp, #24]
    mov x0, sp
    bl Ljlong
    MOV64 x9, -6688467811848818630
    cmp x0, x9
    cset x0, eq
    CHECK "two forks", #0
    mov x21, #0                     ; layer: bit 0 = fork, bit 1 = octave
1:  CSTR x9, "octave_-3"
    CSTR x10, "octave_-1"
    tst x21, #2
    csel x9, x9, x10, eq
    fmov d0, #4.0
    fmov d1, #1.0
    fcsel d8, d0, d1, eq
    fmov d2, #0.125
    fmov d3, #0.5
    fcsel d9, d2, d3, eq            ; frequency
    mov w1, #0
    mov w11, #31
2:  ldrb w10, [x9], #1
    cbz w10, 3f
    madd w1, w1, w11, w10
    b 2b
3:  sxtw x1, w1
    and x10, x21, #1
    add x9, sp, #16
    ldr x9, [x9, x10, lsl #3]
    eor x1, x1, x9
    add x0, sp, #8
    bl Ljseed
    mov w9, #NL_SIZE
    mul x9, x9, x21
    add x22, x20, #NN_LAYERS
    add x22, x22, x9
    tbz x21, #0, 4f
    MOV64 x9, 0x3ff04a3f6b8128fe    ; 1.0181268882175227
    fmov d0, x9
    fmul d9, d9, d0
4:  str d9, [x22, #NL_FREQ]
    fmov d0, #7.0
    fdiv d8, d8, d0
    MOV64 x9, 4607442513526237848   ; the factor given in the unit test
    fmov d0, x9
    fmul d0, d0, d8
    fcvt s0, d0
    str s0, [x22, #NL_AMP]
    add x0, x22, #NL_PERLIN
    add x1, sp, #8
    mov x9, #0x4070000000000000
    fmov d0, x9
    bl Ljtable
    add x21, x21, #1
    cmp x21, #4
    b.ne 1b
    mov x0, x20
    movi d0, #0
    movi d1, #0
    movi d2, #0
    CKCALL _normal_get3
    CHECKS 1042650710, "normal literal", #0
    mov x0, x20
    movi d0, #0
    movi d1, #0
    CKCALL _normal_get2
    CHECKS 1042650710, "normal literal", #1
    LEAVE

; Tables, far coordinates and special values
Ledges:
    ENTER 304
    add x0, sp, #0
    mov x1, #42
    bl _xr_seed
    ADR x19, pn
    mov x0, x19
    mov x1, sp
    CKCALL _perlin_init
    ; each byte once, the first repeated at the end, offsets in 0..256
    add x0, sp, #32
    mov x1, #256
    bl _bzero
    mov x9, #0
    mov w12, #1
    add x10, x19, #PN_PERM
    add x13, sp, #32
1:  ldrb w11, [x10, x9]
    strb w12, [x13, x11]
    add x9, x9, #1
    cmp x9, #256
    b.ne 1b
    mov x9, #0
    mov x14, #0
2:  ldrb w11, [x13, x9]
    add x14, x14, x11
    add x9, x9, #1
    cmp x9, #256
    b.ne 2b
    ldrb w11, [x10]
    ldrb w12, [x10, #256]
    cmp w11, w12
    mov x9, #256
    ccmp x14, x9, #0, eq
    cset x0, eq
    CHECK "permutation", #0
    mov x20, #0
3:  ldr d0, [x19, x20, lsl #3]
    fcvtzs x9, d0
    cmp x9, #256
    cset x0, lo
    CHECK "offset", x20
    add x20, x20, #1
    cmp x20, #3
    b.ne 3b
    ; simplex uses the same table
    mov x0, sp
    mov x1, #42
    bl _xr_seed
    ADR x0, pn2
    mov x1, sp
    CKCALL _simplex_init
    ADR x0, pn2
    mov x1, x19
    mov x2, #281
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "simplex table", #0
    ; the same place reached from far away, on each axis
    ADR x21, wraps
    mov x20, #0
4:  ldp d8, d9, [x21], #16
    mov x22, #0
5:  fmov d0, #0.75
    fmov d1, #1.25
    fmov d2, #-2.5
    fmov d10, d0
    fmov d11, d1
    fmov d12, d2
    cmp x22, #0
    fcsel d0, d8, d0, eq
    fcsel d10, d9, d10, eq
    cmp x22, #1
    fcsel d1, d8, d1, eq
    fcsel d11, d9, d11, eq
    cmp x22, #2
    fcsel d2, d8, d2, eq
    fcsel d12, d9, d12, eq
    mov x0, x19
    CKCALL _perlin_get3
    fmov w23, s0
    mov x0, x19
    fmov d0, d10
    fmov d1, d11
    fmov d2, d12
    CKCALL _perlin_get3
    fmov w9, s0
    cmp w9, w23
    cset x0, eq
    CHECK "wrap", x20
    add x22, x22, #1
    cmp x22, #3
    b.ne 5b
    add x20, x20, #1
    cmp x20, #NWRAPS
    b.ne 4b
    ; on a lattice point every corner but one drops out and that one is zero
    mov x0, x19
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    fneg d0, d0
    fneg d1, d1
    fneg d2, d2
    CKCALL _perlin_get3
    fcmp s0, #0.0
    cset x0, eq
    CHECK "lattice", #0
    ; NaN and infinity give NaN. Simplex at infinity gives 0: every attenuation is -infinity.
    mov x9, #0x7ff8000000000000
    fmov d8, x9
    mov x9, #0x7ff0000000000000
    fmov d9, x9
    mov x20, #0
6:  tst x20, #1
    fcsel d0, d8, d9, eq
    fmov d1, #1.0
    fmov d2, #2.0
    cmp x20, #2
    b.hs 7f
    mov x0, x19
    CKCALL _perlin_get3
    b 8f
7:  mov x0, x19
    CKCALL _simplex_get2
    fcvt s0, d0
8:  fcmp s0, s0
    cset x0, vs
    fmov w9, s0
    cmp w9, #0
    cset x9, eq
    cmp x20, #3
    csel x0, x9, x0, eq
    CHECK "NaN", x20
    add x20, x20, #1
    cmp x20, #4
    b.ne 6b
    ; all amplitudes zero: no layers, value 0, but both forks (four longs) are drawn
    mov x0, sp
    mov x1, #42
    bl _xr_seed
    ADR x0, nn2
    mov x1, sp
    mov w2, #-3
    ADR x3, amps_zero
    mov w4, #3
    CKCALL _normal_init
    ADR x0, nn2
    ldr x20, [x0, #NN_COUNT]
    fmov d0, #1.0
    fmov d1, #1.0
    fmov d2, #1.0
    CKCALL _normal_get3
    fmov w9, s0
    orr x9, x20, x9
    cmp x9, #0
    cset x0, eq
    CHECK "empty normal", #0
    mov x0, sp
    bl _xr_long
    mov x20, x0
    add x0, sp, #32
    mov x1, #42
    bl _xr_seed
    mov x21, #5
9:  add x0, sp, #32
    bl _xr_long
    subs x21, x21, #1
    b.ne 9b
    cmp x0, x20
    cset x0, eq
    CHECK "empty normal draws", #0
    LEAVE

; perlin.bin: i64 seed; f64 x, y, z; f32 get3, get2
Lperlin_bin:
    ENTER 32
    CSTR x0, "perlin.bin"
    bl Lload
    cbz x0, 9f
    mov x19, x0
    mov x9, #40
    udiv x20, x1, x9
    mov x21, #0
1:  ldr x1, [x19]
    cbz x21, 2f
    ldr x9, [x19, #-40]
    cmp x9, x1
    b.eq 3f
2:  mov x0, sp
    bl _xr_seed
    ADR x0, pn
    mov x1, sp
    CKCALL _perlin_init
3:  ADR x0, pn
    ldp d0, d1, [x19, #8]
    ldr d2, [x19, #24]
    CKCALL _perlin_get3
    fmov w9, s0
    ldr w10, [x19, #32]
    cmp w9, w10
    cset x0, eq
    CHECK "perlin get3", x21
    ADR x0, pn
    ldr d0, [x19, #8]
    ldr d1, [x19, #24]
    CKCALL _perlin_get2
    fmov w9, s0
    ldr w10, [x19, #36]
    cmp w9, w10
    cset x0, eq
    CHECK "perlin get2", x21
    add x19, x19, #40
    add x21, x21, #1
    cmp x21, x20
    b.lo 1b
    cmp x20, #0
    cset x0, ne
    CHECK "perlin.bin has records", #0
9:  LEAVE

; simplex.bin: i64 seed; f64 x, y; f64 value
Lsimplex_bin:
    ENTER 32
    CSTR x0, "simplex.bin"
    bl Lload
    cbz x0, 9f
    mov x19, x0
    lsr x20, x1, #5
    mov x21, #0
1:  ldr x1, [x19]
    cbz x21, 2f
    ldr x9, [x19, #-32]
    cmp x9, x1
    b.eq 3f
2:  mov x0, sp
    bl _xr_seed
    ADR x0, pn
    mov x1, sp
    CKCALL _simplex_init
3:  ADR x0, pn
    ldp d0, d1, [x19, #8]
    CKCALL _simplex_get2
    fmov x9, d0
    ldr x10, [x19, #24]
    cmp x9, x10
    cset x0, eq
    CHECK "simplex get2", x21
    add x19, x19, #32
    add x21, x21, #1
    cmp x21, x20
    b.lo 1b
    cmp x20, #0
    cset x0, ne
    CHECK "simplex.bin has records", #0
9:  LEAVE

; normal.bin: i64 seed; u32 config, 0; f64 x, y, z; f32 get3, get2
Lnormal_bin:
    ENTER 32
    CSTR x0, "normal.bin"
    bl Lload
    cbz x0, 9f
    mov x19, x0
    mov x9, #48
    udiv x20, x1, x9
    mov x21, #0
1:  ldp x1, x11, [x19]
    cbz x21, 2f
    ldp x9, x10, [x19, #-48]
    cmp x9, x1
    ccmp x10, x11, #0, eq
    b.eq 3f
2:  mov w22, w11
    mov x0, sp
    bl _xr_seed
    ADR x9, configs
    mov x10, #24
    madd x10, x22, x10, x9
    ldp x2, x4, [x10]
    ldr x3, [x10, #16]
    add x3, x3, x9
    ADR x0, nn
    mov x1, sp
    CKCALL _normal_init
3:  ADR x0, nn
    ldp d0, d1, [x19, #16]
    ldr d2, [x19, #32]
    CKCALL _normal_get3
    fmov w9, s0
    ldr w10, [x19, #40]
    cmp w9, w10
    cset x0, eq
    CHECK "normal get3", x21
    ADR x0, nn
    ldr d0, [x19, #16]
    ldr d1, [x19, #32]
    CKCALL _normal_get2
    fmov w9, s0
    ldr w10, [x19, #44]
    cmp w9, w10
    cset x0, eq
    CHECK "normal get2", x21
    add x19, x19, #48
    add x21, x21, #1
    cmp x21, x20
    b.lo 1b
    cmp x20, #0
    cset x0, ne
    CHECK "normal.bin has records", #0
9:  LEAVE

; Best of 5 runs of 1M calls. x0 = function, x1 = noise, w2 = 1 to feed each result into the next x
Lbench:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w27, w2
    mov x24, #-1
    mov x23, #5
1:  bl _rt_time_ns
    mov x25, x0
    MOV32 w21, 1000000
    fmov d8, #0.5
    fmov d9, #1.0
    fmov d10, #-1.5
    mov x9, #0x3fd5000000000000     ; 0.328125
    fmov d11, x9
    movi d12, #0
2:  mov x0, x20
    fadd d0, d8, d12
    fmov d1, d9
    fmov d2, d10
    blr x19
    cbz w27, 3f                     ; a branch, so that no data dependency remains
    fcvt d12, s0
3:  fadd d8, d8, d11
    fadd d9, d9, d11
    fsub d10, d10, d11
    subs w21, w21, #1
    b.ne 2b
    bl _rt_time_ns
    sub x0, x0, x25
    cmp x0, x24
    csel x24, x0, x24, lo
    subs x23, x23, #1
    b.ne 1b
    ucvtf d0, x24
    MOV32 w9, 1000000
    ucvtf d1, w9
    fdiv d0, d0, d1
    LEAVE

Ltimes:
    ENTER 48
    add x0, sp, #16
    mov x1, #7
    bl _xr_seed
    ADR x0, pn
    add x1, sp, #16
    bl _perlin_init
    ADR x0, nn
    add x1, sp, #16
    mov w2, #-9
    ADR x3, amps0
    mov w4, #9
    bl _normal_init
    ADR x0, _perlin_get3
    ADR x1, pn
    mov w2, #0
    bl Lbench
    str d0, [sp]
    CSTR x0, "perlin_get3: %.2f ns per call\n"
    bl _printf
    ADR x0, _perlin_get3
    ADR x1, pn
    mov w2, #1
    bl Lbench
    str d0, [sp]
    CSTR x0, "perlin_get3, each call waiting for the last: %.2f ns\n"
    bl _printf
    ADR x0, _normal_get3
    ADR x1, nn
    mov w2, #0
    bl Lbench
    str d0, [sp]
    CSTR x0, "normal_get3, 18 layers: %.2f ns per call\n"
    bl _printf
    LEAVE

FN _main
    ENTER
    bl Lliterals
    bl Ledges
    bl Lperlin_bin
    bl Lsimplex_bin
    bl Lnormal_bin
    bl Ltimes
    CSTR x0, "noise"
    bl _t_done
    LEAVE
