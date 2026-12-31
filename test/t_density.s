; density.s against Horizon: noise kernels (perlin.bin, normal.bin), bulk against single values for every
; router function, and the oracle's wg_scalar, wg_volume, wg_named, wg_noise and wg_final files.
;   tools/t.sh density noise rng pack
.include "test.inc"
.include "worldgen.inc"
.zerofill __DATA,__bss,ns,NS_LAYERS+32*NSL_SIZE,4
.zerofill __DATA,__bss,nn,NN_SIZE,4
.zerofill __DATA,__bss,buf1,98304*4+64,4
.zerofill __DATA,__bss,buf2,98304*4+64,4
.zerofill __DATA,__bss,roots,RF_COUNT*4,4
.section __TEXT,__const
.p2align 3
amps0: .double 1, 1, 2, 2, 2, 1, 1, 1, 1
amps1: .double 1, 1, 1, 1
amps2: .double 1
amps3: .double 1, 0, 0, 1
amps4: .double 1, 1
configs:                            ; normal.bin: base octave, count, amplitudes
    .quad -9, 9, amps0 - configs
    .quad -7, 4, amps1 - configs
    .quad -3, 1, amps2 - configs
    .quad -8, 4, amps3 - configs
    .quad -6, 2, amps4 - configs
; volumes for the comparison of bulk and single values: sizes, first block, steps
vols:
    .long 5, 9, 5, -1600, -64, 3200, 4, 8, 4
    .long 4, 12, 4, 112, 0, -208, 4, 4, 4
    .long 16, 16, 16, -30000, 48, 25600, 1, 1, 1
    .long 3, 5, 2, 17, 3, -2, 7, 3, 5
    .long 9, 7, 6, -3, 5, 1, 1, 1, 1
    .long 1, 24, 1, 5, 0, 9, 1, 1, 1
    .long 1, 1, 1, 8, 16, -24, 1, 1, 1
    .long 0
.section __DATA,__const
.p2align 3
dims: .quad Ld0, Ld1, Ld2
.section __TEXT,__cstring,cstring_literals
Ld0: .asciz "minecraft:overworld"
Ld1: .asciz "minecraft:nether"
Ld2: .asciz "minecraft:end"
.text

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl Tperlin
    bl Tnormal
    mov w19, #0
2:  mov w0, w19
    bl Tbulk
    add w19, w19, #1
    cmp w19, #3
    b.ne 2b
    bl Tscalar
    bl Tvolume
    bl Tnoise
    bl Tnamed
    bl Tfinal
    CSTR x0, "density"
    bl _t_done
    LEAVE

; x0 = file in build/fixtures2, x1 = record size -> x0 = bytes or 0 after a SKIP line, x1 = records
Lfx2:
    ENTER 544
    mov x19, x0
    mov x21, x1
    str x0, [sp]
    add x0, sp, #32
    mov x1, #512
    CSTR x2, "build/fixtures2/%s"
    bl _snprintf
    add x0, sp, #32
    add x1, sp, #16
    bl _rt_read_file
    mov x20, x0
    ldr x9, [sp, #16]
    udiv x22, x9, x21
    stp x19, x22, [sp]
    CSTR x0, "SKIP %s\n"
    cbz x20, 1f
    CSTR x0, "ran  %s (%ld records)\n"
1:  bl _printf
    mov x0, x20
    mov x1, x22
    LEAVE

; prints name x0: x1 of x2 equal
Lshare:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #32
    stp x0, x1, [sp]
    str x2, [sp, #16]
    CSTR x0, "%s: %ld of %ld values have the same bits\n"
    bl _printf
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret

; x0 = seed, w1 = dim -> x0 = DG*, with _roots filled in
Lgraph:
    ENTER
    mov x19, x0
    mov w20, w1
    CSTR x0, "noise_settings"
    ADR x9, dims
    ldr x1, [x9, w20, uxtw #3]
    bl _jd_file
    mov x21, x0
    CSTR x1, "legacy_random_source"
    bl _jd_need
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w1, eq
    mov x0, x19
    CKCALL _dg_new
    mov x22, x0
    mov x1, x21
    ADR x2, roots
    CKCALL _dg_router
    mov x0, x21
    bl _free
    mov x0, x22
    LEAVE

Tperlin:
    ENTER 48
    CSTR x0, "perlin.bin"
    mov x1, sp
    bl _t_fixture
    mov x19, x0
    ldr x9, [sp]
    mov x10, #40
    udiv x20, x9, x10
    mov x21, #0
    ADR x22, ns
    mov w9, #1
    str w9, [x22, #NS_COUNT]
    fmov d0, #1.0
    str d0, [x22, #NS_LAYERS+NSL_FREQ]
    fmov s0, #1.0
    str s0, [x22, #NS_LAYERS+NSL_AMP]
1:  add x0, sp, #16
    ldr x1, [x19]
    bl _xr_seed
    add x0, x22, #NS_LAYERS+NSL_PN
    add x1, sp, #16
    bl _perlin_init
    mov x0, x22
    ldp d0, d1, [x19, #8]
    ldr d2, [x19, #24]
    CKCALL _ns_get3
    fmov w9, s0
    ldr w10, [x19, #32]
    cmp w9, w10
    cset x0, eq
    CHECK "perlin get3", x21
    mov x0, x22
    ldr d0, [x19, #8]
    ldr d1, [x19, #24]
    CKCALL _ns_get2
    fmov w9, s0
    ldr w10, [x19, #36]
    cmp w9, w10
    cset x0, eq
    CHECK "perlin get2", x21
    add x19, x19, #40
    add x21, x21, #1
    cmp x21, x20
    b.ne 1b
    LEAVE

Tnormal:
    ENTER 48
    CSTR x0, "normal.bin"
    mov x1, sp
    bl _t_fixture
    mov x19, x0
    ldr x9, [sp]
    mov x10, #48
    udiv x20, x9, x10
    mov x21, #0
    ADR x22, ns
    ADR x23, nn
1:  add x0, sp, #16
    ldr x1, [x19]
    bl _xr_seed
    ldr w9, [x19, #8]
    ADR x10, configs
    mov w11, #24
    umaddl x9, w9, w11, x10
    ldr w2, [x9]
    ldr w4, [x9, #8]
    ldr x3, [x9, #16]
    add x3, x3, x10
    mov x0, x23
    add x1, sp, #16
    bl _normal_init
    ; the same layers as an NS
    ldr x9, [x23, #NN_COUNT]
    str w9, [x22, #NS_COUNT]
    str wzr, [x22, #NS_SMEAR]
    add x24, x23, #NN_LAYERS
    add x25, x22, #NS_LAYERS
    mov x26, x9
2:  ldr d0, [x24, #NL_FREQ]
    str d0, [x25, #NSL_FREQ]
    ldr s0, [x24, #NL_AMP]
    str s0, [x25, #NSL_AMP]
    add x0, x25, #NSL_PN
    add x1, x24, #NL_PERLIN
    mov x2, #PN_SIZE
    bl _memcpy
    add x24, x24, #NL_SIZE
    add x25, x25, #NSL_SIZE
    subs x26, x26, #1
    b.ne 2b
    mov x0, x22
    ldp d0, d1, [x19, #16]
    ldr d2, [x19, #32]
    bl _ns_get3
    fmov w9, s0
    ldr w10, [x19, #40]
    cmp w9, w10
    cset x0, eq
    CHECK "normal get3", x21
    add x19, x19, #48
    add x21, x21, #1
    cmp x21, x20
    b.ne 1b
    LEAVE

; w0 = dimension: every router function over a few volumes, against single values in a fresh context.
; Functions with noises scaled by other than powers of two may differ in the last bits (see the docs), so
; this prints the share, and only fails on a relative difference above 1e-4.
Tbulk:
    ENTER 64
    mov w19, w0
    mov x0, #1234
    mov w1, w19
    bl Lgraph
    CKCALL _dn_new
    mov x20, x0
    mov w21, #0                     ; function
1:  mov x27, #0                     ; same
    mov x28, #0                     ; points
    ADR x22, vols
2:  ldr w9, [x22]
    cbz w9, 6f
    mov x0, x20
    bl _dn_reset
    mov x0, x20
    ADR x9, roots
    ldr w1, [x9, w21, uxtw #2]
    mov x2, x22
    ADR x3, buf1
    CKCALL _den_volume
    mov x0, x20
    bl _dn_reset
    ADR x23, buf1
    mov w24, #0
3:  mov w25, #0
4:  mov w26, #0
5:  ldp w9, w10, [x22, #VOL_DX]
    ldr w11, [x22, #VOL_DZ]
    ldp w2, w3, [x22, #VOL_MX]
    ldr w4, [x22, #VOL_MZ]
    madd w2, w24, w9, w2
    madd w3, w26, w10, w3
    madd w4, w25, w11, w4
    mov x0, x20
    ADR x9, roots
    ldr w1, [x9, w21, uxtw #2]
    CKCALL _den_value
    ldr s1, [x23], #4
    add x28, x28, #1
    fmov w9, s0
    fmov w10, s1
    cmp w9, w10
    cinc x27, x27, eq
    fabd s2, s0, s1
    fabs s3, s0
    fmov s4, #1.0
    fadd s3, s3, s4
    fdiv s2, s2, s3
    MOV32 w9, 0x38d1b717            ; 1e-4
    fmov s4, w9
    fcmp s2, s4
    cset x0, mi
    CHECK "bulk near single", x28
    add w26, w26, #1
    ldr w9, [x22, #VOL_SY]
    cmp w26, w9
    b.ne 5b
    add w25, w25, #1
    ldr w9, [x22, #VOL_SZ]
    cmp w25, w9
    b.ne 4b
    add w24, w24, #1
    ldr w9, [x22, #VOL_SX]
    cmp w24, w9
    b.ne 3b
    add x22, x22, #36
    b 2b
6:  sub sp, sp, #32
    stp x19, x21, [sp]
    stp x27, x28, [sp, #16]
    CSTR x0, "dim %ld function %ld: bulk = single for %ld of %ld\n"
    bl _printf
    add sp, sp, #32
    add w21, w21, #1
    cmp w21, #RF_COUNT
    b.ne 1b
    mov x0, x20
    bl _dn_free
    LEAVE

; Keeps the graph of the last seed and dimension: x0 = seed, w1 = dim -> x0 = SC*
.zerofill __DATA,__bss,lastkey,32,3
Lctx:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, lastkey
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    cmp x10, x0
    ccmp w11, w1, #0, eq
    b.ne 1f
    cbz x12, 1f
    mov x0, x12
    b 2f
1:  stp x0, x1, [x9]
    bl Lgraph
    bl _dn_new
    ADR x9, lastkey
    str x0, [x9, #16]
2:  str x0, [sp, #16]
    bl _dn_reset
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; wg_scalar.bin: i64 seed; u16 dim, field; i32 x, y, z; f32 value
Tscalar:
    ENTER
    CSTR x0, "wg_scalar.bin"
    mov x1, #32
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x21, #0
    mov x22, #0
1:  ldr x0, [x19]
    ldrh w1, [x19, #8]
    bl Lctx
    ldrh w9, [x19, #10]
    ADR x10, roots
    ldr w1, [x10, x9, lsl #2]
    ldp w2, w3, [x19, #12]
    ldr w4, [x19, #20]
    bl _den_value
    fmov w9, s0
    ldr w10, [x19, #24]
    cmp w9, w10
    cset x0, eq
    add x22, x22, x0
    ldrh w11, [x19, #10]
    mov w12, #1000
    madd w11, w11, w12, wzr
    ldrh w12, [x19, #8]
    add w11, w11, w12               ; field * 1000 + dim
    CHECK "wg_scalar (field * 1000 + dim)", x11
    add x19, x19, #32
    add x21, x21, #1
    cmp x21, x20
    b.ne 1b
    CSTR x0, "wg_scalar"
    mov x1, x22
    mov x2, x20
    bl Lshare
9:  LEAVE

; compares w2 floats at x0 and x1 -> x0 = how many are equal
Lcount:
    mov x9, #0
    cbz w2, 2f
1:  ldr w10, [x0], #4
    ldr w11, [x1], #4
    cmp w10, w11
    cinc x9, x9, eq
    subs w2, w2, #1
    b.ne 1b
2:  mov x0, x9
    ret

; wg_volume.bin
Tvolume:
    ENTER
    CSTR x0, "wg_volume.bin"
    mov x1, #16448
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x22, #0
    mov x23, #0
1:  ldr x0, [x19]
    ldrh w1, [x19, #8]
    bl Lctx
    ldrh w9, [x19, #10]
    ADR x10, roots
    ldr w1, [x10, x9, lsl #2]
    add x2, x19, #16
    ADR x3, buf1
    bl _den_volume
    ADR x0, buf1
    add x1, x19, #64
    ldr w2, [x19, #52]
    add x23, x23, x2
    mov x24, x2
    bl Lcount
    add x22, x22, x0
    cmp x0, x24
    cset x0, eq
    ldrh w11, [x19, #10]
    mov w12, #1000
    mul w11, w11, w12
    ldrh w12, [x19, #8]
    add w11, w11, w12
    ldr w12, [x19, #12]
    mov w13, #10
    madd w11, w12, w13, w11         ; field * 1000 + shape * 10 + dim
    CHECK "wg_volume (field * 1000 + shape * 10 + dim)", x11
    mov x9, #16448
    add x19, x19, x9
    subs x20, x20, #1
    b.ne 1b
    CSTR x0, "wg_volume"
    mov x1, x22
    mov x2, x23
    bl Lshare
9:  LEAVE

; wg_final.bin
Tfinal:
    ENTER 64
    CSTR x0, "wg_final.bin"
    MOV32 w1, 393248
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x22, #0
    mov x23, #0
    mov x25, #0
    mov x26, x1
1:  ldr x0, [x19]
    ldr w1, [x19, #8]
    bl Lctx
    mov x21, x0
    ldp w9, w10, [x19, #12]
    ldp w11, w12, [x19, #20]
    mov w13, #16
    stp w13, w11, [sp, #VOL_SX]
    lsl w9, w9, #4
    lsl w10, w10, #4
    stp w13, w9, [sp, #VOL_SZ]
    stp w12, w10, [sp, #VOL_MY]
    mov w13, #1
    stp w13, w13, [sp, #VOL_DX]
    str w13, [sp, #VOL_DZ]
    lsl w24, w11, #8
    bl _rt_time_ns
    sub x25, x25, x0
    mov x0, x21
    ADR x9, roots
    ldr w1, [x9, #4*RF_FINAL]
    mov x2, sp
    ADR x3, buf1
    bl _den_volume
    bl _rt_time_ns
    add x25, x25, x0
    ADR x0, buf1
    add x1, x19, #32
    mov w2, w24
    bl Lcount
    add x22, x22, x0
    add x23, x23, x24
    cmp x0, x24
    cset x0, eq
    CHECK "wg_final", x20
    MOV32 w9, 393248
    add x19, x19, x9
    subs x20, x20, #1
    b.ne 1b
    CSTR x0, "wg_final"
    mov x1, x22
    mov x2, x23
    bl Lshare
    udiv x25, x25, x26
    sub sp, sp, #16
    str x25, [sp]
    CSTR x0, "final density: %ld ns per chunk\n"
    bl _printf
    add sp, sp, #16
9:  LEAVE

; wg_noise.bin: char name[64]; i64 seed; i32 mode, 0; f32 point[8]; f32 range[2], pad[2]; f32 volume[108]
Tnoise:
    ENTER 64
    CSTR x0, "wg_noise.bin"
    mov x1, #560
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x22, #0
    mov x23, #0
1:  ldr x24, [x19, #64]
    ldr w25, [x19, #72]
    ; the two nether climate noises only make sense in mode 2, and vegetation adds 1 to the seed
    mov x0, x19
    CSTR x1, "minecraft:nether/temperature"
    bl _strcmp
    cbz w0, 2f
    mov x0, x19
    CSTR x1, "minecraft:nether/vegetation"
    bl _strcmp
    cbnz w0, 3f
    sub x24, x24, #1
2:  cmp w25, #2
    b.ne 8f
3:  mov x0, x24
    cmp w25, #0
    cset w1, ne
    CKCALL _dg_new
    mov x1, x19
    CKCALL _dg_noise
    mov x26, x0
    mov w27, #0
4:  mov w0, w27
    mov w1, #-64
    mov w2, #384
    bl Lpoint
    MOV64 x9, 0x3fd7ae147ae147ae    ; 0.37
    fmov d3, x9
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    mov x0, x26
    CKCALL _ns_get3
    add x9, x19, #80
    ldr w10, [x9, w27, uxtw #2]
    fmov w9, s0
    cmp w9, w10
    cset x0, eq
    add x22, x22, x0
    add x23, x23, #1
    CHECK "wg_noise point", x20
    add w27, w27, #1
    cmp w27, #8
    b.ne 4b
    ADR x0, buf1
    mov x1, #108*4
    bl _bzero
    ADR x2, noisevol
    MOV64 x9, 0x3fe6666666666666    ; 0.7
    fmov d0, x9
    MOV64 x9, 0x3ff4cccccccccccd    ; 1.3
    fmov d1, x9
    fmov s2, #1.0
    mov x0, x26
    ADR x1, buf1
    CKCALL _ns_vol
    ADR x0, buf1
    add x1, x19, #128
    mov w2, #108
    bl Lcount
    add x22, x22, x0
    add x23, x23, #108
    cmp x0, #108
    cset x0, eq
    CHECK "wg_noise volume", x20
8:  add x19, x19, #560
    subs x20, x20, #1
    b.ne 1b
    CSTR x0, "wg_noise"
    mov x1, x22
    mov x2, x23
    bl Lshare
9:  LEAVE
.section __TEXT,__const
.p2align 2
noisevol: .long 3, 12, 3, -7, -20, 9, 1, 1, 1
densevol: .long 7, 7, 7, 13, 61, -5, 1, 1, 1
.text

; point w0 of the brief's list, w1 = min y, w2 = height -> w0 x, w1 y, w2 z
Lpoint:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w6, w0
    mov w7, #3
    mul w7, w7, w6
    MOV64 x8, 0x9e3779b97f4a7c15
    MOV64 x9, 0xd6e8feb86659fd93
    mov w10, #40001
    mov w11, #20000
    mov w3, w1
    mov w4, w2
.macro MIX r, k
    add x\r, x7, #\k
    mul x\r, x\r, x8
    eor x\r, x\r, x\r, lsr #32
    mul x\r, x\r, x9
    eor x\r, x\r, x\r, lsr #32
.endm
    MIX 12, 0
    MIX 13, 1
    MIX 14, 2
    udiv x15, x12, x10
    msub x12, x15, x10, x12
    udiv x15, x13, x10
    msub x13, x15, x10, x13
    uxtw x4, w4
    udiv x15, x14, x4
    msub x14, x15, x4, x14
    sub w0, w12, w11
    sub w2, w13, w11
    add w1, w3, w14
    tst w6, #3
    b.ne 1f
    and w0, w0, #~3
    and w2, w2, #~3
    and w1, w1, #~7
1:  ldp x29, x30, [sp], #16
    ret

; wg_named.bin: char name[80]; i64 seed; i32 sizes[3], min[3], steps[3], legacy; f32 volume[54], dense[343];
; i32 0; 32 times { i32 x, y, z; f32 value }
Tnamed:
    ENTER 64
    CSTR x0, "wg_named.bin"
    mov x1, #2232
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    mov x22, #0
    mov x23, #0
1:  mov x27, #0                     ; same in this record
    ldr x0, [x19, #80]
    ldr w1, [x19, #124]
    bl _dg_new
    mov x24, x0
    mov x1, x19
    bl _dg_named
    mov w25, w0
    mov x0, x24
    bl _dn_new
    mov x26, x0
    mov w1, w25
    add x2, x19, #88
    ADR x3, buf1
    bl _den_volume
    ADR x0, buf1
    add x1, x19, #128
    mov w2, #54
    bl Lcount
    str x0, [sp]
    mov x0, x26
    bl _dn_reset
    mov x0, x26
    mov w1, w25
    ADR x2, densevol
    ADR x3, buf1
    bl _den_volume
    ADR x0, buf1
    add x1, x19, #344
    mov w2, #343
    bl Lcount
    str x0, [sp, #8]
    add x28, x19, #1720
    mov w21, #32
2:  mov x0, x26
    bl _dn_reset
    mov x0, x26
    mov w1, w25
    ldp w2, w3, [x28]
    ldr w4, [x28, #8]
    bl _den_value
    fmov w9, s0
    ldr w10, [x28, #12]
    cmp w9, w10
    cinc x27, x27, eq
    add x28, x28, #16
    subs w21, w21, #1
    b.ne 2b
    ldp x9, x10, [sp]
    add x11, x9, x10
    add x11, x11, x27
    add x22, x22, x11
    add x23, x23, #54+343+32
    cmp x11, #54+343+32
    b.eq 3f
    sub sp, sp, #32
    stp x19, x9, [sp]
    stp x10, x27, [sp, #16]
    CSTR x0, "  %s: volume %ld of 54, dense %ld of 343, single %ld of 32\n"
    bl _printf
    add sp, sp, #32
    mov x0, #0
    CHECK "wg_named", x20
3:  mov x0, x26
    bl _dn_free
    mov x9, #2232
    add x19, x19, x9
    subs x20, x20, #1
    b.ne 1b
    CSTR x0, "wg_named"
    mov x1, x22
    mov x2, x23
    bl Lshare
9:  LEAVE
