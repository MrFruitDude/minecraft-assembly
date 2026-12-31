; Cave features: geodes, monster rooms, speleothems, underwater magma, root systems, vegetation patches,
; multiface growth and sculk patches. Port of horizon-world/src/worldgen. See docs/PARITY-features2.md.
.include "feat2.inc"
.include "structure.inc"

.set NONE, 0x80000000               ; no floor or ceiling
; b.ne = the flags in w9 have air or the block water
.macro AIRWATER
    mov w16, #(SFL_AIR | SFL_WATERBLOCK)
    tst w9, w16
.endm
; cfg[off] = fn(JSON value of key), or fn of the JSON text \json when the key is missing
.macro CFGDEF fn, key, off, json
    mov x0, x20
    CSTR x1, "\key"
    bl _jd_get
    CSTR x2, "\json"
    mov x1, x0
    mov x0, x19
    adrp x3, \fn@PAGE
    add x3, x3, \fn@PAGEOFF
    bl Lcfg_def
    str x0, [x21, #\off]
.endm
; cfg[off] = number of key in the object \obj, or the default given by its bits
.macro CFGF64DEF obj, key, off, bits
    mov x0, \obj
    CSTR x1, "\key"
    MOV64 x2, \bits
    bl Lcfg_f64
    str d0, [x21, #\off]
.endm
.macro CFGI32DEF obj, key, off, def
    mov x0, \obj
    CSTR x1, "\key"
    mov w2, #\def
    bl Lcfg_i32
    str w0, [x21, #\off]
.endm
.text
; x0 DD*, x1 JN* or NULL, x2 JSON text of the default, x3 fn -> x0
Lcfg_def:
    cbz x1, 1f
    br x3
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x3
    mov x21, x2
    mov x0, x2
    bl _strlen
    mov x1, x0
    mov x0, x21
    bl _jd_parse
    mov x21, x0
    mov x1, x0
    mov x0, x19
    blr x20
    mov x19, x0
    mov x0, x21
    bl _free
    mov x0, x19
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; x0 object, x1 key, x2 bits of the default -> d0
Lcfg_f64:
    stp x29, x30, [sp, #-32]!
    str x2, [sp, #16]
    bl _jd_get
    cbz x0, 1f
    bl _jd_f64
    b 2f
1:  ldr d0, [sp, #16]
2:  ldp x29, x30, [sp], #32
    ret
; x0 object, x1 key, w2 default -> w0
Lcfg_i32:
    stp x29, x30, [sp, #-32]!
    str w2, [sp, #16]
    bl _jd_get
    cbz x0, 1f
    bl _jd_i32
    b 2f
1:  ldr w0, [sp, #16]
2:  ldp x29, x30, [sp], #32
    ret

.section __DATA_CONST,__const
.p2align 3
.globl _f2_dirname
_f2_dirname: .quad Ldn0, Ldn1, Ldn2, Ldn3, Ldn4, Ldn5
.section __TEXT,__cstring,cstring_literals
Ldn0: .asciz "down"
Ldn1: .asciz "up"
Ldn2: .asciz "north"
Ldn3: .asciz "south"
Ldn4: .asciz "west"
Ldn5: .asciz "east"
.text

; _f2_default(w0 state) -> w0 default state of its block
FN _f2_default
    stp x29, x30, [sp, #-32]!
    BLOCKOF 9, 0, 10
    str x9, [sp, #16]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr x9, [sp, #16]
    add x0, x0, x9, lsl #6
    ldr w0, [x0, #BK_DEFAULT]
    ldp x29, x30, [sp], #32
    ret

; _f2_with(w0 state, x1 property, x2 value) -> w0 state, or -1 when it has no such property or value. Init.
FN _f2_with
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    bl _st_with
    str w0, [sp, #32]
    ldr x1, [sp, #16]
    bl _st_get_str
    cbz x0, 1f
    ldr x1, [sp, #24]
    bl _strcmp
    cbnz w0, 1f
    ldr w0, [sp, #32]
    b 2f
1:  mov w0, #-1
2:  ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- geode (cave.rs)
.set GE_FILL, 0
.set GE_INNER, 8
.set GE_ALT, 16
.set GE_MIDDLE, 24
.set GE_OUTER, 32
.set GE_CANNOT, 40
.set GE_INVALID, 48
.set GE_WALL, 56
.set GE_POINTS, 64
.set GE_OFFSET, 72
.set GE_NOISE, 80
.set GE_LAYERS, 88                  ; f64[4] filling, inner, middle, outer
.set GE_CRACK, 120                  ; f64 chance, size
.set GE_CRACKSIZE, 128
.set GE_POTCHANCE, 136
.set GE_ALTCHANCE, 144
.set GE_NMUL, 152
.set GE_CRACKOFF, 160               ; i32
.set GE_REQALT, 164
.set GE_LO, 168
.set GE_HI, 172
.set GE_THRESH, 176
.set GE_NPLACE, 180
.set GE_PLACE, 184                  ; u32 [n][6 facings][dry, waterlogged]
.set GE_AIR, 192
.set GE_SIZE, 208
FEATURE "geode", _geode_compile, _geode_place
FN _geode_compile
    COMPILE GE_SIZE
    mov x25, x20                    ; the feature
    mov x0, x20
    CSTR x1, "blocks"
    bl _jd_need
    mov x20, x0
    CFG _fc_prov, "filling_provider", GE_FILL
    CFG _fc_prov, "inner_layer_provider", GE_INNER
    CFG _fc_prov, "alternate_inner_layer_provider", GE_ALT
    CFG _fc_prov, "middle_layer_provider", GE_MIDDLE
    CFG _fc_prov, "outer_layer_provider", GE_OUTER
    CFG _fc_blocks, "cannot_replace", GE_CANNOT
    CFG _fc_blocks, "invalid_blocks", GE_INVALID
    CFGST "minecraft:air", GE_AIR
    ; every form of the crystals
    mov x0, x20
    CSTR x1, "inner_placements"
    bl _jd_need
    ldr w9, [x0, #JN_COUNT]
    str w9, [x21, #GE_NPLACE]
    ldr x22, [x0, #JN_CHILD]
    mov w10, #48
    umull x1, w9, w10
    mov x0, x19
    bl _fc_alloc
    str x0, [x21, #GE_PLACE]
    mov x23, x0
1:  cbz x22, 4f
    mov x0, x19
    mov x1, x22
    bl _fc_state
    mov w26, w0
    mov w24, #0
2:  ADR x9, _f2_dirname
    ldr x2, [x9, w24, uxtw #3]
    mov w0, w26
    CSTR x1, "facing"
    bl _st_with
    mov w27, w0
    CSTR x1, "waterlogged"
    CSTR x2, "false"
    bl _st_with
    str w0, [x23], #4
    mov w0, w27
    CSTR x1, "waterlogged"
    CSTR x2, "true"
    bl _st_with
    str w0, [x23], #4
    add w24, w24, #1
    cmp w24, #6
    b.lo 2b
    ldr x22, [x22, #JN_NEXT]
    b 1b
4:  mov x20, x25
    CFGDEF _fc_int, "outer_wall_distance", GE_WALL, "{\"type\":\"minecraft:uniform\",\"min_inclusive\":4,\"max_inclusive\":5}"
    CFGDEF _fc_int, "distribution_points", GE_POINTS, "{\"type\":\"minecraft:uniform\",\"min_inclusive\":3,\"max_inclusive\":4}"
    CFGDEF _fc_int, "point_offset", GE_OFFSET, "{\"type\":\"minecraft:uniform\",\"min_inclusive\":1,\"max_inclusive\":2}"
    mov x0, #0
    mov x1, #0
    ldr x2, [x21, #GE_POINTS]
    bl _fe_int_max
    cmp w0, #20
    b.gt 9f
    mov x0, x20
    CSTR x1, "layers"
    bl _jd_need
    mov x22, x0
    CFGF64DEF x22, "filling", GE_LAYERS, 0x3ffb333333333333                  ; 1.7
    CFGF64DEF x22, "inner_layer", (GE_LAYERS + 8), 0x400199999999999a        ; 2.2
    CFGF64DEF x22, "middle_layer", (GE_LAYERS + 16), 0x400999999999999a      ; 3.2
    CFGF64DEF x22, "outer_layer", (GE_LAYERS + 24), 0x4010cccccccccccd       ; 4.2
    mov x0, x20
    CSTR x1, "crack"
    bl _jd_need
    mov x22, x0
    CFGF64DEF x22, "generate_crack_chance", GE_CRACK, 0x3ff0000000000000     ; 1
    CFGF64DEF x22, "base_crack_size", GE_CRACKSIZE, 0x4000000000000000       ; 2
    CFGI32DEF x22, "crack_point_offset", GE_CRACKOFF, 2
    CFGF64DEF x20, "use_potential_placements_chance", GE_POTCHANCE, 0x3fd6666666666666 ; 0.35
    CFGF64DEF x20, "use_alternate_layer0_chance", GE_ALTCHANCE, 0
    CFGF64DEF x20, "noise_multiplier", GE_NMUL, 0x3fa999999999999a           ; 0.05
    CFGI32DEF x20, "min_gen_offset", GE_LO, -16
    CFGI32DEF x20, "max_gen_offset", GE_HI, 16
    CFGNUM _jd_i32, "invalid_blocks_threshold", GE_THRESH, w0
    mov x0, x20
    CSTR x1, "placements_require_layer0_alternate"
    bl _jd_get
    mov w9, #1
    cbz x0, 5f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w9, eq
5:  str w9, [x21, #GE_REQALT]
    ; NormalNoise::create_parity(-4, [1.0]) on LegacyRandom(world seed): the same for every geode
    CFGDEF Lgeode_noise, "no such key", GE_NOISE, "{\"base_octave\":-4,\"base_amplitude\":0.955388882960065}"
    COMPILED
9:  CSTR x0, "geode: more than 20 points"
    bl _rt_panic
Lgeode_noise:                       ; x0 DD*, x1 JN* -> NS*
    stp x29, x30, [sp, #-(32 + GR_SIZE)]!
    str x1, [sp, #16]
    ldr x9, [x0, #DD_WG]
    ldr x1, [x9, #WG_SEED]
    add x0, sp, #32
    mov w2, #1
    bl _gr_seed
    ldr x0, [sp, #16]
    add x1, sp, #32
    bl _ns_json
    ldp x29, x30, [sp], #(32 + GR_SIZE)
    ret

.set GL_P, 0                        ; i32 x, y, z
.set GL_INVAL, 12
.set GL_NPTS, 16                    ; u32
.set GL_CRACKED, 20
.set GL_INDEX, 24                   ; u32 bit of the block
.set GL_NBITS, 28
.set GL_INAIR, 32                   ; f64
.set GL_INMOST, 40
.set GL_INCRUST, 48
.set GL_CSIZE, 56
.set GL_NOISEBUF, 64                ; ptrs
.set GL_NEAR, 72
.set GL_TOTAL, 80
.set GL_BITS, 88
.set GL_VOL, 96
.set GL_CPTS, 144                   ; i32 x, y, z, 0 [3]
.set GL_PTS, 192                    ; i32 x, y, z, offset [20]
.set GL_SIZE, 512
; w1, w2, w3 = the block being filled
.macro GEPOS
    ldp w1, w2, [sp, #GL_P]
    ldr w3, [sp, #(GL_P + 8)]
.endm
; w4 = \prov's state at the block, then stored unless something there must stay
.macro GEPLACE prov
    ldp w3, w4, [sp, #GL_P]
    ldr w5, [sp, #(GL_P + 8)]
    EVAL _fe_state, \prov, w3, w4, w5
    mov w4, w0
    GEPOS
    bl Lge_safe
.endm
; safe_set(w1, w2, w3, w4 state)
Lge_safe:
    stp x29, x30, [sp, #-32]!
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    mov x0, x19
    bl _dc_get
    ldr x9, [x21, #GE_CANNOT]
    BSHAS x9, 0, 10, 11
    b.ne 1f
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    mov w5, #2
    mov x0, x19
    bl _dc_set
1:  ldp x29, x30, [sp], #32
    ret
; d = 1 / sqrt(d)
.macro RSQRT d
    fsqrt \d, \d
    fmov d31, #1.0
    fdiv \d, d31, \d
.endm

FN _geode_place
    PLACE GL_SIZE
    EVAL _fe_int, GE_POINTS
    mov w25, w0
    str w0, [sp, #GL_NPTS]
    EVAL _fe_int_max, GE_WALL
    scvtf d0, w25
    scvtf d1, w0
    fdiv d8, d0, d1                 ; crack_adjust
    ldp d0, d1, [x21, #GE_LAYERS]
    RSQRT d0
    fadd d1, d1, d8
    RSQRT d1
    stp d0, d1, [sp, #GL_INAIR]
    ldp d0, d1, [x21, #(GE_LAYERS + 16)]
    fadd d0, d0, d8
    RSQRT d0
    str d0, [sp, #GL_INCRUST]
    fadd d9, d1, d8
    RSQRT d9                        ; outer crust
    mov x0, x20
    bl _wr_double
    fmov d1, #0.5
    fmul d0, d0, d1
    ldr d1, [x21, #GE_CRACKSIZE]
    fadd d0, d1, d0
    movi d1, #0
    cmp w25, #3
    fcsel d1, d8, d1, gt
    fadd d0, d0, d1
    RSQRT d0
    str d0, [sp, #GL_CSIZE]
    RFLOAT
    fcvt d0, s0
    ldr d1, [x21, #GE_CRACK]
    fcmp d0, d1
    cset w9, mi
    str w9, [sp, #GL_CRACKED]
    str wzr, [sp, #GL_INVAL]
    add x26, sp, #GL_PTS            ; point
1:  cbz w25, 4f
    EVAL _fe_int, GE_WALL
    add w9, w22, w0
    str w9, [x26]
    EVAL _fe_int, GE_WALL
    add w9, w23, w0
    str w9, [x26, #4]
    EVAL _fe_int, GE_WALL
    add w3, w24, w0
    str w3, [x26, #8]
    ldp w1, w2, [x26]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbnz w9, #0, 2f                 ; SFL_AIR
    ldr x9, [x21, #GE_INVALID]
    BSHAS x9, 0, 10, 11
    b.eq 3f
2:  ldr w9, [sp, #GL_INVAL]
    add w9, w9, #1
    str w9, [sp, #GL_INVAL]
    ldr w10, [x21, #GE_THRESH]
    cmp w9, w10
    b.le 3f
    RETURN 0
3:  EVAL _fe_int, GE_OFFSET
    str w0, [x26, #12]
    add x26, x26, #16
    sub w25, w25, #1
    b 1b
4:  ldr w9, [sp, #GL_CRACKED]
    cbz w9, 6f
    RBOUND #4
    ldr w9, [sp, #GL_NPTS]
    lsl w9, w9, #1
    add w9, w9, #1                  ; o
    ; x: 0, 2 -> o; z: 1, 2 -> o
    tst w0, #1
    csel w10, w9, wzr, eq
    sub w11, w0, #1
    cmp w11, #2
    csel w11, w9, wzr, lo
    add w10, w22, w10
    add w11, w24, w11
    add x12, sp, #GL_CPTS
.irp y, 7, 5, 1
    add w13, w23, #\y
    stp w10, w13, [x12], #8
    stp w11, wzr, [x12], #8
.endr

6:  ldp w9, w10, [x21, #GE_LO]
    sub w28, w10, w9
    adds w28, w28, #1               ; side
    b.le Lge_done
    umull x25, w28, w28
    lsl x1, x25, #2
    mov x0, x19
    bl _dc_tmp
    str x0, [sp, #GL_NOISEBUF]
    ldr w9, [sp, #GL_NPTS]
    umull x9, w9, w28
    lsl x1, x9, #3
    mov x0, x19
    bl _dc_tmp
    str x0, [sp, #GL_NEAR]
    lsl x1, x28, #3
    mov x0, x19
    bl _dc_tmp
    str x0, [sp, #GL_TOTAL]
    mul x9, x25, x28
    str w9, [sp, #GL_NBITS]
    add x9, x9, #63
    lsr x26, x9, #6
    lsl x1, x26, #3
    mov x0, x19
    bl _dc_tmp
    str x0, [sp, #GL_BITS]
    lsl x1, x26, #3
    bl _bzero
    str wzr, [sp, #GL_INDEX]
    ldr d10, [x21, #GE_NMUL]
    mov w25, #0                     ; z of the cube

Lge_z:
    ldr x0, [sp, #GL_NOISEBUF]
    umull x1, w28, w28
    lsl x1, x1, #2
    bl _bzero
    add x2, sp, #GL_VOL
    mov w9, #1
    stp w28, w28, [x2, #VOL_SX]
    str w9, [x2, #VOL_SZ]
    stp w9, w9, [x2, #VOL_DX]
    str w9, [x2, #VOL_DZ]
    ldr w9, [x21, #GE_LO]
    add w10, w22, w9
    add w11, w23, w9
    stp w10, w11, [x2, #VOL_MX]
    add w10, w24, w9
    add w10, w10, w25
    str w10, [x2, #VOL_MZ]
    str w10, [sp, #(GL_P + 8)]
    ldr x0, [x21, #GE_NOISE]
    ldr x1, [sp, #GL_NOISEBUF]
    fmov d0, #1.0
    fmov d1, #1.0
    fmov s2, #1.0
    bl _ns_vol
    ; how much the noise of this layer can add at most
    ldr x9, [sp, #GL_NOISEBUF]
    umull x10, w28, w28
    movi d0, #0
1:  ldr s1, [x9], #4
    fmaxnm s0, s0, s1
    subs x10, x10, #1
    b.ne 1b
    fcvt d0, s0
    fmul d0, d0, d10
    ldr w9, [sp, #GL_NPTS]
    scvtf d1, w9
    fmul d0, d0, d1
    F64 d1, 0x3eb0c6f7a0b5ed8d      ; 1e-6
    fadd d13, d0, d1
    mov w26, #0                     ; y
Lge_y:
    ldr w9, [x21, #GE_LO]
    add w10, w23, w9
    add w10, w10, w26
    str w10, [sp, #(GL_P + 4)]
    ; as if every point were in this row's x
    ldr w11, [sp, #GL_NPTS]
    ldr w12, [sp, #(GL_P + 8)]
    add x13, sp, #GL_PTS
    movi d0, #0
    cbz w11, 2f
1:  ldp w14, w15, [x13, #4]
    ldr w16, [x13, #12]
    sub w14, w10, w14
    sub w15, w12, w15
    scvtf d1, w14
    scvtf d2, w15
    scvtf d3, w16
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d1, d1, d2
    fadd d1, d1, d3
    RSQRT d1
    fadd d0, d0, d1
    add x13, x13, #16
    subs w11, w11, #1
    b.ne 1b
2:  fadd d0, d0, d13
    fcmp d0, d9
    b.mi Lge_nexty
    ; nearness of every block of the row to every point
    ldr x0, [sp, #GL_TOTAL]
    mov w9, w28
3:  str xzr, [x0], #8
    subs w9, w9, #1
    b.ne 3b
    ldr w11, [sp, #GL_NPTS]
    add x13, sp, #GL_PTS
    ldr x14, [sp, #GL_NEAR]
    fmov v29.2d, #1.0
    fmov v28.2d, #2.0
    mov x9, #0x3ff0000000000000
    movi v27.2d, #0
    ins v27.d[1], x9                ; 0, 1
4:  ldp w15, w16, [x13]
    ldp w17, w9, [x13, #8]
    ldr w10, [sp, #(GL_P + 4)]
    sub w16, w10, w16
    scvtf d1, w16
    fmul d1, d1, d1                 ; y
    sub w17, w12, w17
    scvtf d2, w17
    fmul d2, d2, d2                 ; z
    scvtf d3, w9                    ; offset
    dup v1.2d, v1.d[0]
    dup v2.2d, v2.d[0]
    dup v3.2d, v3.d[0]
    ldr w9, [x21, #GE_LO]
    add w9, w22, w9
    sub w9, w9, w15
    scvtf d4, w9
    dup v4.2d, v4.d[0]
    fadd v4.2d, v4.2d, v27.2d       ; x distance of two blocks
    ldr x0, [sp, #GL_TOTAL]
    mov w9, w28
5:  fmul v5.2d, v4.2d, v4.2d
    fadd v5.2d, v5.2d, v1.2d
    fadd v5.2d, v5.2d, v2.2d
    fadd v5.2d, v5.2d, v3.2d
    fsqrt v5.2d, v5.2d
    fdiv v5.2d, v29.2d, v5.2d
    fadd v4.2d, v4.2d, v28.2d
    cmp w9, #1
    b.eq 6f
    str q5, [x14], #16
    ldr q6, [x0]
    fadd v6.2d, v6.2d, v5.2d
    str q6, [x0], #16
    subs w9, w9, #2
    b.ne 5b
    b 7f
6:  str d5, [x14], #8
    ldr d6, [x0]
    fadd d6, d6, d5
    str d6, [x0]
7:  add x13, x13, #16
    subs w11, w11, #1
    b.ne 4b

    mov w27, #0                     ; x
Lge_x:
    ldr x9, [sp, #GL_TOTAL]
    ldr d0, [x9, w27, uxtw #3]
    fadd d0, d0, d13
    fcmp d0, d9
    b.mi Lge_nextx
    ldr x9, [sp, #GL_NOISEBUF]
    madd w10, w27, w28, w26
    ldr s0, [x9, w10, uxtw #2]
    fcvt d0, s0
    fmul d12, d0, d10               ; noise_offset
    movi d11, #0                    ; shell
    ldr x9, [sp, #GL_NEAR]
    add x9, x9, w27, uxtw #3
    ldr w10, [sp, #GL_NPTS]
1:  ldr d1, [x9]
    add x9, x9, w28, uxtw #3
    fadd d1, d1, d12
    fadd d11, d11, d1
    subs w10, w10, #1
    b.ne 1b
    fcmp d11, d9
    b.mi Lge_nextx
    ldr w9, [x21, #GE_LO]
    add w9, w9, w22
    add w9, w9, w27
    str w9, [sp, #GL_P]
    ldr d0, [sp, #GL_INAIR]
    fcmp d11, d0
    b.lt 2f
    GEPLACE GE_FILL
    b Lge_nextx
2:  ldr w9, [sp, #GL_CRACKED]
    cbz w9, 5f
    add x10, sp, #GL_CPTS
    movi d0, #0
    ldr w11, [x21, #GE_CRACKOFF]
    scvtf d7, w11
    GEPOS
    mov w11, #3
3:  ldp w12, w13, [x10]
    ldr w14, [x10, #8]
    add x10, x10, #16
    sub w12, w1, w12
    sub w13, w2, w13
    sub w14, w3, w14
    scvtf d1, w12
    scvtf d2, w13
    scvtf d3, w14
    fmul d1, d1, d1
    fmul d2, d2, d2
    fmul d3, d3, d3
    fadd d1, d1, d2
    fadd d1, d1, d3
    fadd d1, d1, d7
    RSQRT d1
    fadd d1, d1, d12
    fadd d0, d0, d1
    subs w11, w11, #1
    b.ne 3b
    ldr d1, [sp, #GL_CSIZE]
    fcmp d0, d1
    b.lt 5f
    ldr w4, [x21, #GE_AIR]
    bl Lge_safe
    str wzr, [sp, #GL_INVAL]        ; direction
4:  ldr w10, [sp, #GL_INVAL]
    ldp w11, w12, [sp, #GL_P]
    ldr w13, [sp, #(GL_P + 8)]
    GETDIR x10, w11, w12, w13
    SFLAGS 9, 0, x19
    tbz w9, #16, 41f                ; SFL_FLUID
    ubfx w4, w9, #15, #1            ; SFL_LAVA
    add w4, w4, #1
    ldr w10, [sp, #GL_INVAL]
    ldp w11, w12, [sp, #GL_P]
    ldr w13, [sp, #(GL_P + 8)]
    STEP x10, w11, w12, w13
    mov w5, #0
    mov x0, x19
    bl _dc_ftick
41: ldr w9, [sp, #GL_INVAL]
    add w9, w9, #1
    str w9, [sp, #GL_INVAL]
    cmp w9, #6
    b.lo 4b
    b Lge_nextx
5:  ldr d0, [sp, #GL_INMOST]
    fcmp d11, d0
    b.lt 8f
    RFLOAT
    fcvt d0, s0
    ldr d1, [x21, #GE_ALTCHANCE]
    fcmp d0, d1
    b.mi 6f
    GEPLACE GE_INNER
    ldr w9, [x21, #GE_REQALT]
    cbnz w9, Lge_nextx
    b 7f
6:  GEPLACE GE_ALT
7:  RFLOAT
    fcvt d0, s0
    ldr d1, [x21, #GE_POTCHANCE]
    fcmp d0, d1
    b.pl Lge_nextx
    ldr w9, [sp, #GL_INDEX]         ; a crystal may grow here
    add w9, w9, w27
    ldr x10, [sp, #GL_BITS]
    lsr w11, w9, #6
    ldr x12, [x10, w11, uxtw #3]
    mov x13, #1
    lsl x13, x13, x9
    orr x12, x12, x13
    str x12, [x10, w11, uxtw #3]
    b Lge_nextx
8:  ldr d0, [sp, #GL_INCRUST]
    fcmp d11, d0
    b.lt 9f
    GEPLACE GE_MIDDLE
    b Lge_nextx
9:  GEPLACE GE_OUTER
Lge_nextx:
    add w27, w27, #1
    cmp w27, w28
    b.lo Lge_x
Lge_nexty:
    ldr w9, [sp, #GL_INDEX]
    add w9, w9, w28
    str w9, [sp, #GL_INDEX]
    add w26, w26, #1
    cmp w26, w28
    b.lo Lge_y
    add w25, w25, #1
    cmp w25, w28
    b.lo Lge_z

    mov w25, #0                     ; the crystals, in the order found
1:  ldr w9, [sp, #GL_NBITS]
    cmp w25, w9
    b.hs Lge_done
    ldr x10, [sp, #GL_BITS]
    lsr w11, w25, #6
    ldr x12, [x10, w11, uxtw #3]
    lsr x12, x12, x25
    cbnz x12, 2f
    add w25, w25, #64
    and w25, w25, #~63
    b 1b
2:  rbit x12, x12
    clz x12, x12
    add w25, w25, w12
    udiv w9, w25, w28
    msub w10, w9, w28, w25          ; x
    udiv w11, w9, w28               ; z
    msub w12, w11, w28, w9          ; y
    add w25, w25, #1
    ldr w9, [x21, #GE_LO]
    add w10, w10, w9
    add w12, w12, w9
    add w11, w11, w9
    add w10, w10, w22
    add w12, w12, w23
    add w11, w11, w24
    stp w10, w12, [sp, #GL_P]
    str w11, [sp, #(GL_P + 8)]
    ldr w9, [x21, #GE_NPLACE]
    RBOUND w9
    mov w9, #48
    ldr x10, [x21, #GE_PLACE]
    umaddl x26, w0, w9, x10
    mov w27, #0
3:  ldp w10, w11, [sp, #GL_P]
    ldr w12, [sp, #(GL_P + 8)]
    GETDIR x27, w10, w11, w12
    SFLAGS 9, 0, x19
    ubfx w10, w9, #26, #1           ; SFL_FLUIDSRC
    tbnz w9, #0, 4f                 ; SFL_AIR
    MOV32 w11, (SFL_WATERBLOCK | SFL_FLUID8)
    bics wzr, w11, w9
    b.ne 5f
4:  add w10, w10, w27, lsl #1
    ldr w4, [x26, w10, uxtw #2]
    ldp w10, w11, [sp, #GL_P]
    ldr w12, [sp, #(GL_P + 8)]
    STEP x27, w10, w11, w12
    bl Lge_safe
    b 1b
5:  add w27, w27, #1
    cmp w27, #6
    b.lo 3b
    b 1b
Lge_done:
    RETURN 1

; ---------------------------------------------------------------- monster_room (cave.rs)
.set MR_CAVEAIR, 0
.set MR_COBBLE, 4
.set MR_MOSSY, 8
.set MR_CHEST, 12
.set MR_SPAWNER, 16
.set MR_LOCK, 20                    ; direction of the default chest
.set MR_FACING, 24                  ; u32 chest by direction
FEATURE "monster_room", _monster_room_compile, _monster_room_place
FN _monster_room_compile
    COMPILE 48
    CFGST "minecraft:cave_air", MR_CAVEAIR
    CFGST "minecraft:cobblestone", MR_COBBLE
    CFGST "minecraft:mossy_cobblestone", MR_MOSSY
    CFGST "minecraft:chest", MR_CHEST
    CFGST "minecraft:spawner", MR_SPAWNER
    mov x22, #2
1:  ADR x9, _f2_dirname
    ldr x2, [x9, x22, lsl #3]
    ldr w0, [x21, #MR_CHEST]
    CSTR x1, "facing"
    bl _st_with
    add x9, x21, #MR_FACING
    str w0, [x9, x22, lsl #2]
    ldr w10, [x21, #MR_CHEST]
    cmp w0, w10
    b.ne 2f
    str w22, [x21, #MR_LOCK]
2:  add x22, x22, #1
    cmp x22, #6
    b.lo 1b
    COMPILED

; w0 = 1 if the block at w1, w2, w3 is solid (all from x22-x24, dx w1, dy w2, dz w3)
Lmr_solid:
    stp x29, x30, [sp, #-16]!
    add w1, w22, w1
    add w2, w23, w2
    add w3, w24, w3
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    ubfx w0, w9, #14, #1            ; SFL_SOLID
    ldp x29, x30, [sp], #16
    ret
; safe_set at offsets w1, w2, w3: w4 unless the block there is in features_cannot_replace
Lmr_safe:
    stp x29, x30, [sp, #-32]!
    add w1, w22, w1
    add w2, w23, w2
    add w3, w24, w3
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbnz w9, #23, 1f                ; SFL_CANNOTREPL
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    mov w5, #2
    mov x0, x19
    bl _dc_set
1:  ldp x29, x30, [sp], #32
    ret

.set ML_DY, 0
.set ML_HOLES, 4
.set ML_WALLS, 8
.set ML_TRY, 12
.set ML_ROUND, 16
.set ML_SIZE, 32
FN _monster_room_place
    PLACE ML_SIZE
    RBOUND #2
    add w25, w0, #3                 ; walls at +- w25, +- w26
    RBOUND #2
    add w26, w0, #3
    str wzr, [sp, #ML_HOLES]
    neg w27, w25
1:  neg w28, w26
2:  add w1, w22, w27
    add w3, w24, w28
    GET w1, w23, w3
    SFLAGS 9, 0, x19
    tbz w9, #0, 3f
    add w1, w22, w27
    add w2, w23, #1
    add w3, w24, w28
    GET w1, w2, w3
    SFLAGS 9, 0, x19
    tbz w9, #0, 3f
    ldr w9, [sp, #ML_HOLES]
    add w9, w9, #1
    str w9, [sp, #ML_HOLES]
3:  cmp w27, w25                    ; the inside of the room is skipped
    ccmn w27, w25, #4, ne
    lsl w9, w26, #1
    csinc w9, w9, wzr, ne
    add w28, w28, w9
    cmp w28, w26
    b.le 2b
    add w27, w27, #1
    cmp w27, w25
    b.le 1b
    ldr w9, [sp, #ML_HOLES]
    sub w9, w9, #1
    cmp w9, #5
    b.lo 4f
Lmr_no:
    RETURN 0
4:  neg w27, w25                    ; floor and ceiling
5:  mov w9, #-1
    str w9, [sp, #ML_DY]
6:  neg w28, w26
7:  mov w1, w27
    ldr w2, [sp, #ML_DY]
    mov w3, w28
    bl Lmr_solid
    cbz w0, Lmr_no
    add w28, w28, #1
    cmp w28, w26
    b.le 7b
    ldr w9, [sp, #ML_DY]
    add w9, w9, #5
    str w9, [sp, #ML_DY]
    cmp w9, #4
    b.le 6b
    add w27, w27, #1
    cmp w27, w25
    b.le 5b

    neg w27, w25
Lmr_x:
    mov w9, #3
    str w9, [sp, #ML_DY]
Lmr_y:
    neg w28, w26
Lmr_z:
    ldr w2, [sp, #ML_DY]
    add w1, w22, w27
    add w2, w23, w2
    add w3, w24, w28
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    str w9, [sp, #ML_WALLS]
    ldr w2, [sp, #ML_DY]
    cmp w27, w25
    ccmn w27, w25, #4, ne
    ccmp w28, w26, #4, ne
    ccmn w28, w26, #4, ne
    ccmn w2, #1, #4, ne
    b.ne 5f
    add w9, w23, w2                 ; a wall or the floor
    ldr w10, [x19, #DW_MINY]
    cmp w9, w10
    b.lt 1f
    mov w1, w27
    sub w2, w2, #1
    mov w3, w28
    bl Lmr_solid
    cbnz w0, 1f
    ldr w2, [sp, #ML_DY]
    add w1, w22, w27
    add w2, w23, w2
    add w3, w24, w28
    ldr w4, [x21, #MR_CAVEAIR]
    mov w5, #2
    mov x0, x19
    bl _dc_set
    b Lmr_next
1:  ldr w9, [sp, #ML_WALLS]
    tbz w9, #14, Lmr_next           ; SFL_SOLID
    tbnz w9, #24, Lmr_next          ; SFL_CHEST
    ldr w4, [x21, #MR_COBBLE]
    ldr w9, [sp, #ML_DY]
    tbz w9, #31, 2f
    RBOUND #4
    ldp w9, w10, [x21, #MR_COBBLE]
    cmp w0, #0
    csel w4, w9, w10, eq
2:  b 6f
5:  ldr w9, [sp, #ML_WALLS]
    tst w9, #(SFL_CHEST | SFL_SPAWNER)
    b.ne Lmr_next
    ldr w4, [x21, #MR_CAVEAIR]
6:  mov w1, w27
    ldr w2, [sp, #ML_DY]
    mov w3, w28
    bl Lmr_safe
Lmr_next:
    add w28, w28, #1
    cmp w28, w26
    b.le Lmr_z
    ldr w9, [sp, #ML_DY]
    sub w9, w9, #1
    str w9, [sp, #ML_DY]
    cmn w9, #1
    b.ge Lmr_y
    add w27, w27, #1
    cmp w27, w25
    b.le Lmr_x

    mov w9, #2                      ; two chests, three tries each
    str w9, [sp, #ML_ROUND]
Lmr_chest:
    mov w9, #3
    str w9, [sp, #ML_TRY]
1:  sub w9, w25, #1                 ; radius of the inside
    lsl w9, w9, #1
    add w9, w9, #1
    RBOUND w9
    sub w9, w25, #1
    sub w27, w0, w9                 ; dx
    sub w9, w26, #1
    lsl w9, w9, #1
    add w9, w9, #1
    RBOUND w9
    sub w9, w26, #1
    sub w28, w0, w9                 ; dz
    add w1, w22, w27
    add w3, w24, w28
    GET w1, w23, w3
    SFLAGS 9, 0, x19
    tbz w9, #0, 4f
    stp wzr, wzr, [sp, #ML_DY]      ; direction, walls
2:  ldr w10, [sp, #ML_DY]
    HORIZ w10, x10
    add w11, w22, w27
    add w12, w24, w28
    GETDIR x10, w11, w23, w12
    SFLAGS 9, 0, x19
    ubfx w9, w9, #14, #1
    ldp w10, w11, [sp, #ML_DY]
    add w11, w11, w9
    add w10, w10, #1
    stp w10, w11, [sp, #ML_DY]
    cmp w10, #4
    b.lo 2b
    cmp w11, #1
    b.ne 4f
    bl Lmr_reorient
    mov w4, w0
    mov w1, w27
    mov w2, #0
    mov w3, w28
    bl Lmr_safe
    add w1, w22, w27
    mov w2, w23
    add w3, w24, w28
    mov x4, x20
    CSTR x5, "minecraft:chests/simple_dungeon"
    mov x0, x19
    bl _f2_loot
    b 5f
4:  ldr w9, [sp, #ML_TRY]
    subs w9, w9, #1
    str w9, [sp, #ML_TRY]
    b.ne 1b
5:  ldr w9, [sp, #ML_ROUND]
    subs w9, w9, #1
    str w9, [sp, #ML_ROUND]
    b.ne Lmr_chest

    mov w1, #0
    mov w2, #0
    mov w3, #0
    ldr w4, [x21, #MR_SPAWNER]
    bl Lmr_safe
    GET w22, w23, w24
    ldr w9, [x21, #MR_SPAWNER]
    cmp w0, w9
    b.ne 6f
    RBOUND #4
    CSTR x9, "minecraft:zombie"
    CSTR x10, "minecraft:skeleton"
    CSTR x11, "minecraft:spider"
    cmp w0, #0
    csel x4, x10, x9, eq
    cmp w0, #3
    csel x4, x11, x4, eq
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov x0, x19
    bl _f2_spawner
6:  RETURN 1

; StructurePiece.reorient: w0 = the chest for the block at w27, w28
Lmr_reorient:
    stp x29, x30, [sp, #-32]!
    mov w9, #-1
    stp wzr, w9, [sp, #16]          ; index, the one solid neighbour
1:  ldr w10, [sp, #16]
    HORIZ w10, x10
    str w10, [sp, #24]
    add w11, w22, w27
    add w12, w24, w28
    GETDIR x10, w11, w23, w12
    SFLAGS 9, 0, x19
    tbz w9, #24, 2f                 ; SFL_CHEST
    ldr w0, [x21, #MR_CHEST]
    b 9f
2:  tbz w9, #10, 3f                 ; SFL_SOLIDRENDER
    ldr w9, [sp, #20]
    tbz w9, #31, 4f                 ; a second one
    ldr w9, [sp, #24]
    str w9, [sp, #20]
3:  ldr w9, [sp, #16]
    add w9, w9, #1
    str w9, [sp, #16]
    cmp w9, #4
    b.lo 1b
    ldr w9, [sp, #20]
    tbnz w9, #31, 5f
    eor w9, w9, #1
    b 8f
4:
5:  ldr w9, [x21, #MR_LOCK]
    str w9, [sp, #20]
    bl 7f
    cbz w0, 6f
    ldr w9, [sp, #20]
    eor w9, w9, #1
    str w9, [sp, #20]
6:  bl 7f
    cbz w0, 61f
    ldr w10, [sp, #20]
    TURN w9, x10, 0
    str w9, [sp, #20]
61: bl 7f
    ldr w9, [sp, #20]
    eor w9, w9, w0
8:  add x10, x21, #MR_FACING
    ldr w0, [x10, w9, uxtw #2]
9:  ldp x29, x30, [sp], #32
    ret
7:  ldr w10, [sp, #20]              ; w0 = 1 when the block in front is a full one
    str x30, [sp, #-16]!
    add w11, w22, w27
    add w12, w24, w28
    GETDIR x10, w11, w23, w12
    SFLAGS 9, 0, x19
    ubfx w0, w9, #10, #1
    ldr x30, [sp], #16
    ret

; _f2_spawner(x0 DW*, w1 x, w2 y, w3 z, x4 entity id cstr): the spawner's block entity (dungeon_spawner_nbt)
FN _f2_spawner
    ENTER 256
    mov x19, x0
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov x20, x4
    mov x0, sp
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    CSTR x1, "minecraft:mob_spawner"
    bl _f2_nstr
    mov w1, #10
    CSTR x2, "SpawnData"
    bl _f2_ntag
    mov w1, #10
    CSTR x2, "entity"
    bl _f2_ntag
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    mov x1, x20
    bl _f2_nstr
    strh wzr, [x0], #2              ; ends of entity and SpawnData
    mov w1, #9
    CSTR x2, "SpawnPotentials"
    bl _f2_ntag
    str wzr, [x0], #4               ; no elements of type 0
    strh wzr, [x0], #2              ; .. and the end of the compound
    mov x4, sp
    sub x5, x0, x4
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov x0, x19
    bl _dc_be
    LEAVE

; ---------------------------------------------------------------- speleothems (speleothem.rs, dripstone.rs)
; Every configuration starts with these.
.set SH_BASE, 0                     ; u32 default state of the base block
.set SH_BASEBLK, 4                  ; block ids
.set SH_PTBLK, 8
.set SH_MASK, 12                    ; SFL_* of the blocks one may grow through
.set SH_REPL, 16                    ; BS* replaceable
.set SH_PT, 24                      ; u32 [up, down][thickness][plain, attached][dry, waterlogged], -1 none
.set SH_EDGE, 184                   ; 1: only the base block, replaceable blocks and lava end a column
.set SH_SIZE, 192
.set TH_TIP, 0
.set TH_FRUSTUM, 1
.set TH_BASE, 2
.set TH_MIDDLE, 3
.set TH_MERGE, 4
.section __DATA_CONST,__const
.p2align 3
Lth_names: .quad Lth0, Lth1, Lth2, Lth3, Lth4
.section __TEXT,__cstring,cstring_literals
Lth0: .asciz "tip"
Lth1: .asciz "frustum"
Lth2: .asciz "base"
Lth3: .asciz "middle"
Lth4: .asciz "tip_merge"
.text
; x19 DD*, x20 JN*, x21 cfg*; w0 = pointed block's state. Fills the SH_ part.
Lsh_compile:
    stp x29, x30, [sp, #-16]!
    bl _f2_default
    mov w22, w0
    BLOCKOF 9, 0, 10
    str w9, [x21, #SH_PTBLK]
    CFG _fc_state, "base_block", SH_BASE, w0
    ldr w0, [x21, #SH_BASE]
    bl _f2_default
    str w0, [x21, #SH_BASE]
    BLOCKOF 9, 0, 10
    str w9, [x21, #SH_BASEBLK]
    CFG _fc_blocks, "replaceable_blocks", SH_REPL
    mov w9, #(SFL_AIR | SFL_WATERBLOCK)
    str w9, [x21, #SH_MASK]
    add x23, x21, #SH_PT
    mov w24, #0                     ; (down * 5 + thickness) * 2 + attached
1:  mov w0, w22
    CSTR x1, "vertical_direction"
    CSTR x2, "up"
    CSTR x3, "down"
    cmp w24, #10
    csel x2, x2, x3, lo
    bl _f2_with
    tbnz w0, #31, 3f
    lsr w9, w24, #1
    cmp w9, #5
    sub w10, w9, #5
    csel w9, w9, w10, lo
    ADR x10, Lth_names
    ldr x2, [x10, w9, uxtw #3]
    CSTR x1, "thickness"
    bl _f2_with
    tbnz w0, #31, 3f
    tbz w24, #0, 2f
    CSTR x1, "attached"
    CSTR x2, "true"
    bl _st_with
2:  mov w25, w0
    CSTR x1, "waterlogged"
    CSTR x2, "false"
    bl _st_with
    str w0, [x23]
    mov w0, w25
    CSTR x1, "waterlogged"
    CSTR x2, "true"
    bl _st_with
    str w0, [x23, #4]
    b 4f
3:  mov w9, #-1
    stp w9, w9, [x23]
4:  add x23, x23, #8
    add w24, w24, #1
    cmp w24, #20
    b.lo 1b
    ldp x29, x30, [sp], #16
    ret

; w0 state -> w0 1 when it is the base block or replaceable. Leaf, clobbers x9-x11.
Lsh_isbase:
    BLOCKOF 9, 0, 10
    ldr w10, [x21, #SH_BASEBLK]
    cmp w9, w10
    b.eq 1f
    ldr x9, [x21, #SH_REPL]
    BSHAS x9, 0, 10, 11
    cset w0, ne
    ret
1:  mov w0, #1
    ret
; placeBaseBlockIfPossible at w1, w2, w3 -> w0 1 replaced
Lsh_putbase:
    stp x29, x30, [sp, #-32]!
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov x0, x19
    bl _dc_get
    ldr x9, [x21, #SH_REPL]
    BSHAS x9, 0, 10, 11
    mov w0, #0
    b.eq 1f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    ldr w4, [x21, #SH_BASE]
    mov w5, #2
    mov x0, x19
    bl _dc_set
    mov w0, #1
1:  ldp x29, x30, [sp], #32
    ret
; w4 = pointed state for w9 = (down * 5 + thickness) * 2 + attached and the water at w1, w2, w3, stored there
; with flags 2. A state the block does not have stops the feature.
Lsh_putpoint:
    stp x29, x30, [sp, #-32]!
    stp w1, w2, [sp, #16]
    stp w3, w9, [sp, #24]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    ubfx w10, w9, #8, #1            ; SFL_WATER
    ldp w3, w9, [sp, #24]
    add w10, w10, w9, lsl #1
    add x9, x21, #SH_PT
    ldr w4, [x9, w10, uxtw #2]
    tbnz w4, #31, 9f
    ldp w1, w2, [sp, #16]
    mov w5, #2
    mov x0, x19
    bl _dc_set
    ldp x29, x30, [sp], #32
    ret
9:  mov x0, x19
    bl _dc_fail

; ---- speleothem: one small one
.set SP_CHANCE, SH_SIZE             ; f32[4] taller, directional spread, spread 2, spread 3
FEATURE "speleothem", _speleothem_compile, _speleothem_place
FN _speleothem_compile
    COMPILE (SH_SIZE + 16)
    mov x0, x20
    CSTR x1, "pointed_block"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl _fc_state
    bl Lsh_compile
    CFGF64DEF x20, "chance_of_taller_generation", SP_CHANCE, 0x3fc999999999999a      ; 0.2
    fcvt s0, d0
    str s0, [x21, #SP_CHANCE]
    CFGF64DEF x20, "chance_of_directional_spread", (SP_CHANCE + 8), 0x3fe6666666666666 ; 0.7
    fcvt s0, d0
    str s0, [x21, #(SP_CHANCE + 4)]
    CFGF64DEF x20, "chance_of_spread_radius2", (SP_CHANCE + 8), 0x3fe0000000000000   ; 0.5
    fcvt s0, d0
    fmov w22, s0
    mov x0, x20
    CSTR x1, "chance_of_spread_radius3"
    MOV64 x2, 0x3fe0000000000000
    bl Lcfg_f64
    fcvt s0, d0
    str w22, [x21, #(SP_CHANCE + 8)]
    str s0, [x21, #(SP_CHANCE + 12)]
    COMPILED

FN _speleothem_place
    PLACE 16
    add w9, w23, #1
    GET w22, w9, w24
    bl Lsh_isbase
    mov w25, w0                     ; a ceiling
    sub w9, w23, #1
    GET w22, w9, w24
    bl Lsh_isbase
    cmp w25, w0
    b.eq 1f
    eor w25, w25, #1                ; direction: ceiling down (0), floor up (1)
    b 2f
1:  cbnz w0, 11f
    RETURN 0
11: RBOOL
    eor w25, w0, #1                 ; true: down
2:  lsl w26, w25, #1
    sub w26, w26, #1                ; step
    sub w27, w23, w26               ; y of the base
    mov w1, w22
    mov w2, w27
    mov w3, w24
    bl Lsh_putbase
    mov x28, #0
3:  RFLOAT
    ldr s1, [x21, #(SP_CHANCE + 4)]
    fcmp s0, s1
    b.gt 6f
    HORIZ w10, x28
    STEP x10, w22, w27, w24
    stp w1, w2, [sp]
    str w3, [sp, #8]
    bl Lsh_putbase
    str wzr, [sp, #12]
4:  RFLOAT
    ldr w9, [sp, #12]
    add x10, x21, #(SP_CHANCE + 8)
    ldr s1, [x10, w9, uxtw #2]
    fcmp s0, s1
    b.gt 6f
    RBOUND #6
    mov w10, w0
    ldp w11, w12, [sp]
    ldr w13, [sp, #8]
    STEP x10, w11, w12, w13
    stp w1, w2, [sp]
    str w3, [sp, #8]
    bl Lsh_putbase
    ldr w9, [sp, #12]
    add w9, w9, #1
    str w9, [sp, #12]
    cmp w9, #2
    b.lo 4b
6:  add x28, x28, #1
    cmp x28, #4
    b.lo 3b
    mov w28, #0                     ; tall
    RFLOAT
    ldr s1, [x21, #SP_CHANCE]
    fcmp s0, s1
    b.pl 7f
    add w9, w23, w26
    GET w22, w9, w24
    SFLAGS 9, 0, x19
    AIRWATER
    cset w28, ne
7:  GET w22, w27, w24
    bl Lsh_isbase
    cbz w0, 9f
    eor w9, w25, #1                 ; 1: down
    mov w10, #10
    mul w27, w9, w10
    cbz w28, 8f
    add w9, w27, #(TH_FRUSTUM * 2)
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl Lsh_putpoint
    add w23, w23, w26
8:  mov w9, w27
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl Lsh_putpoint
9:  RETURN 1

; ---- helpers of the cluster and the large one (own frames; x19-x21 as in PLACE)
; Column.scan(w1 x, w2 y, w3 z, w4 range) -> w0 1 or 0 (nothing to grow through at the start), w1 floor,
; w2 ceiling, each NONE when missing
Lsh_scan:
    ENTER
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov w25, w4
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    ldr w10, [x21, #SH_MASK]
    tst w9, w10
    b.ne 1f
    RETURN 0
1:  mov w28, #1                     ; first up, then down
2:  mov w26, w23
    mov w27, #1
3:  cmp w27, w25
    b.ge 4f
    GET w22, w26, w24
    SFLAGS 9, 0, x19
    ldr w10, [x21, #SH_MASK]
    tst w9, w10
    b.eq 4f
    add w26, w26, w28
    add w27, w27, #1
    b 3b
4:  GET w22, w26, w24
    SFLAGS 9, 0, x19
    ldr w10, [x21, #SH_EDGE]
    cbnz w10, 5f
    AIRWATER
    cset w0, eq
    b 6f
5:  tbz w9, #15, 51f                ; SFL_LAVA
    mov w0, #1
    b 6f
51: bl Lsh_isbase
6:  mov w9, #NONE
    cmp w0, #0
    csel w26, w26, w9, ne
    tbnz w28, #31, 7f
    str w26, [x29, #160]
    mov w28, #-1
    b 2b
7:  mov w1, w26
    ldr w2, [x29, #160]
    mov w0, #1
    LEAVE

; getAvailableSpeleothemHeight(w1 x, w2 y, w3 z, w4 step, w5 most) -> w0
Lsh_room:
    ENTER
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov w25, w4
    mov w26, w5
    mov w27, #0
1:  cmp w27, w26
    b.ge 2f
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    ldr w10, [x21, #SH_MASK]
    tst w9, w10
    b.eq 2f
    add w27, w27, #1
    add w23, w23, w25
    b 1b
2:  mov w0, w27
    LEAVE

; growSpeleothem(w1 x, w2 y, w3 z, w4 0 up 1 down, w5 height, w6 merged, w7 attach the first)
Lsh_grow:
    ENTER
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov w25, w4
    mov w26, w5
    mov w27, w6
    mov w28, w7
    mov w9, #1
    sub w9, w9, w4, lsl #1
    str w9, [x29, #160]             ; step
    sub w2, w2, w9
    mov x0, x19
    bl _dc_get
    bl Lsh_isbase
    cbz w0, 9f
    str wzr, [x29, #164]            ; how many are done
1:  cmp w26, #1                     ; w26 = still to do
    b.lt 9f
    mov w9, #TH_MIDDLE
    mov w11, #TH_BASE
    ldr w10, [x29, #164]
    cmp w10, #0
    csel w9, w11, w9, eq
    mov w11, #TH_FRUSTUM
    cmp w26, #2
    csel w9, w11, w9, eq
    lsl w11, w27, #2                ; TH_TIP or TH_MERGE
    cmp w26, #1
    csel w9, w11, w9, eq
    add w9, w9, w25, lsl #2
    add w9, w9, w25                 ; + down * 5
    lsl w9, w9, #1
    cmp w10, #0
    csel w11, w28, wzr, eq
    add w9, w9, w11
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl Lsh_putpoint
    ldp w9, w10, [x29, #160]
    add w23, w23, w9
    add w10, w10, #1
    str w10, [x29, #164]
    sub w26, w26, #1
    b 1b
9:  LEAVE

; ---- speleothem_cluster
.set SC_HEIGHT, SH_SIZE             ; IP*
.set SC_RADIUS, SH_SIZE + 8
.set SC_LAYER, SH_SIZE + 16
.set SC_DENSITY, SH_SIZE + 24       ; FP*
.set SC_WETNESS, SH_SIZE + 32
.set SC_RANGE, SH_SIZE + 40         ; i32
.set SC_MAXDIFF, SH_SIZE + 44
.set SC_DEV, SH_SIZE + 48
.set SC_FARCHANCE, SH_SIZE + 52     ; f32
.set SC_EDGEDIST, SH_SIZE + 56      ; i32
.set SC_CENTREDIST, SH_SIZE + 60
.set SC_MODE, SH_SIZE + 64          ; 0 both, 1 floor only, 2 ceiling only
.set SC_ATTACH, SH_SIZE + 68
.set SC_WATER, SH_SIZE + 72         ; u32 state
FEATURE "speleothem_cluster", _speleothem_cluster_compile, _speleothem_cluster_place
FN _speleothem_cluster_compile
    COMPILE (SH_SIZE + 80)
    mov x0, x20
    CSTR x1, "pointed_block"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl _fc_state
    bl Lsh_compile
    CFG _fc_int, "height", SC_HEIGHT
    CFG _fc_int, "radius", SC_RADIUS
    CFG _fc_int, "speleothem_block_layer_thickness", SC_LAYER
    CFG _fc_float, "density", SC_DENSITY
    CFG _fc_float, "wetness", SC_WETNESS
    CFGNUM _jd_i32, "floor_to_ceiling_search_range", SC_RANGE, w0
    CFGNUM _jd_i32, "max_stalagmite_stalactite_height_diff", SC_MAXDIFF, w0
    CFGNUM _jd_i32, "height_deviation", SC_DEV, w0
    CFGF32 "chance_of_speleothem_at_max_distance_from_center", SC_FARCHANCE
    CFGNUM _jd_i32, "max_distance_from_edge_affecting_chance_of_speleothem", SC_EDGEDIST, w0
    CFGNUM _jd_i32, "max_distance_from_center_affecting_height_bias", SC_CENTREDIST, w0
    CFGST "minecraft:water", SC_WATER
    mov x0, x20
    CSTR x1, "placement_options"
    bl _jd_get
    cbz x0, 9f
    mov x20, x0
    CSTR x1, "placement_mode"
    bl _jd_need
    mov x22, x0
    CSTR x1, "floor_only"
    bl _jd_is
    mov w23, w0
    mov x0, x22
    CSTR x1, "ceiling_only"
    bl _jd_is
    add w9, w23, w0, lsl #1
    str w9, [x21, #SC_MODE]
    mov x0, x20
    CSTR x1, "base_block_transformer"
    bl _jd_need
    CSTR x1, "set_attached"
    bl _jd_is
    str w0, [x21, #SC_ATTACH]
    mov x0, x20
    CSTR x1, "allow_water_placement"
    bl _jd_need
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    b.eq 9f
    mov w9, #SFL_AIR
    str w9, [x21, #SH_MASK]
9:  COMPILED

.set CX_HEIGHT, 0
.set CX_WET, 4                      ; f32
.set CX_DENS, 8
.set CX_DX, 12
.set CX_DZ, 16
.set CX_XR, 20
.set CX_ZR, 24
.set CX_CHANCE, 32                  ; f64
FN _speleothem_cluster_place
    PLACE 48
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    AIRWATER
    b.ne 1f
    RETURN 0
1:  EVAL _fe_int, SC_HEIGHT
    str w0, [sp, #CX_HEIGHT]
    EVAL _fe_float, SC_WETNESS
    str s0, [sp, #CX_WET]
    EVAL _fe_float, SC_DENSITY
    str s0, [sp, #CX_DENS]
    EVAL _fe_int, SC_RADIUS
    mov w25, w0
    str w0, [sp, #CX_XR]
    EVAL _fe_int, SC_RADIUS
    mov w26, w0
    str w0, [sp, #CX_ZR]
    neg w27, w25
2:  neg w28, w26
3:  cmp w27, #0
    cneg w9, w27, lt
    cmp w28, #0
    cneg w10, w28, lt
    sub w9, w25, w9
    sub w10, w26, w10
    cmp w9, w10
    csel w9, w9, w10, lt            ; distance from the edge
    scvtf s0, w9
    ldr w10, [x21, #SC_EDGEDIST]
    scvtf s1, w10
    fdiv s0, s0, s1
    ldr s2, [x21, #SC_FARCHANCE]
    fmov s3, #1.0
    fsub s4, s3, s2
    fmul s4, s0, s4
    fadd s4, s2, s4
    fcmp s0, #0.0
    fcsel s4, s2, s4, mi
    fcmp s0, s3
    fcsel s4, s3, s4, gt
    fcvt d4, s4
    str d4, [sp, #CX_CHANCE]
    stp w27, w28, [sp, #CX_DX]
    mov x0, sp
    add w1, w22, w27
    mov w2, w23
    add w3, w24, w28
    bl Lsc_column
    add w28, w28, #1
    cmp w28, w26
    b.le 3b
    add w27, w27, #1
    cmp w27, w25
    b.le 2b
    RETURN 1

; replace_with_base(w1 x, w2 y, w3 z, w4 count, w5 step)
Lsc_layers:
    ENTER
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov w25, w4
    mov w26, w5
1:  cmp w25, #0
    b.le 2f
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl Lsh_putbase
    cbz w0, 2f
    add w23, w23, w26
    sub w25, w25, #1
    b 1b
2:  LEAVE

; getSpeleothemHeight(w1 max height; x28 CX*) -> w0
Lsc_height:
    stp x29, x30, [sp, #-32]!
    str w1, [sp, #16]
    RFLOAT
    ldr s1, [x28, #CX_DENS]
    fcmp s0, s1
    mov w0, #0
    b.gt 9f
    ldp w9, w10, [x28, #CX_DX]
    cmp w9, #0
    cneg w9, w9, lt
    cmp w10, #0
    cneg w10, w10, lt
    add w9, w9, w10
    scvtf d0, w9
    ldr w10, [x21, #SC_CENTREDIST]
    scvtf d1, w10
    fdiv d0, d0, d1                 ; factor
    ldr w9, [sp, #16]
    scvtf d2, w9
    fmov d3, #0.5
    fmul d2, d2, d3                 ; from max / 2 down to 0
    movi d4, #0
    fsub d5, d4, d2
    fmul d5, d0, d5
    fadd d5, d2, d5
    fmov d3, #1.0
    fcmp d0, d3
    fcsel d5, d4, d5, gt
    fcvt s5, d5
    str s5, [sp, #20]
    mov x0, x20
    bl _wr_gauss
    fcvt s0, d0
    ldr w9, [x21, #SC_DEV]
    scvtf s1, w9
    fmul s0, s0, s1
    ldp w9, w10, [sp, #16]
    fmov s1, w10
    fadd s0, s1, s0
    scvtf s1, w9
    fminnm s1, s0, s1
    movi d2, #0
    fcmp s0, #0.0
    fcsel s0, s2, s1, mi
    fcvtzs w0, s0
9:  ldp x29, x30, [sp], #32
    ret

.set SL_BFLOOR, 0                   ; the column as scanned
.set SL_BCEIL, 4
.set SL_BOTTOM, 8                   ; height of the stalagmite
.set SL_FREE, 12                    ; floor to ceiling, or -1
; one column: x0 CX*, w1 x, w2 y, w3 z
Lsc_column:
    ENTER 16
    mov x28, x0
    mov w22, w1
    mov w23, w2
    mov w24, w3
    ldr w4, [x21, #SC_RANGE]
    bl Lsh_scan
    cbz w0, 99f
    stp w1, w2, [sp, #SL_BFLOOR]
    mov w9, #NONE
    ldr w10, [x21, #SC_MODE]
    cmp w10, #1
    csel w25, w9, w2, eq            ; ceiling
    cmp w10, #2
    csel w26, w9, w1, eq            ; floor
    cmp w25, w9
    ccmp w26, w9, #0, eq
    b.eq 99f
    RFLOAT
    ldr s1, [x28, #CX_WET]
    fcmp s0, s1
    b.pl 1f
    mov w9, #NONE
    cmp w26, w9
    b.eq 1f
    bl Lsc_pool
    cbz w0, 1f
    ldr w4, [x21, #SC_WATER]
    SET w22, w26, w24, w4, 2
    sub w26, w26, #1
1:  ; the stalactite
    mov w27, #0
    mov x0, x20
    bl _wr_double
    ldr d1, [x28, #CX_CHANCE]
    fcmp d0, d1
    b.pl 3f
    mov w9, #NONE
    cmp w25, w9
    b.eq 3f
    GET w22, w25, w24
    SFLAGS 9, 0, x19
    tbnz w9, #15, 3f                ; SFL_LAVA
    EVAL _fe_int, SC_LAYER
    mov w4, w0
    mov w1, w22
    mov w2, w25
    mov w3, w24
    mov w5, #1
    bl Lsc_layers
    bl Lsc_most
    ldr w9, [x21, #SC_MODE]
    cbnz w9, 2f
    mov w9, #NONE
    cmp w26, w9
    b.eq 2f
    ldr w1, [x28, #CX_HEIGHT]
    sub w9, w25, w26
    cmp w1, w9
    csel w1, w1, w9, lt
2:  bl Lsc_height
    mov w27, w0
3:  ; the stalagmite
    str wzr, [sp, #SL_BOTTOM]
    mov x0, x20
    bl _wr_double
    ldr d1, [x28, #CX_CHANCE]
    fcmp d0, d1
    b.pl 5f
    mov w9, #NONE
    cmp w26, w9
    b.eq 5f
    GET w22, w26, w24
    SFLAGS 9, 0, x19
    tbnz w9, #15, 5f                ; SFL_LAVA
    EVAL _fe_int, SC_LAYER
    mov w4, w0
    mov w1, w22
    mov w2, w26
    mov w3, w24
    mov w5, #-1
    bl Lsc_layers
    mov w9, #NONE
    cmp w25, w9
    b.eq 4f
    ldr w9, [x21, #SC_MAXDIFF]
    lsl w9, w9, #1
    add w9, w9, #1
    RBOUND w9
    ldr w9, [x21, #SC_MAXDIFF]
    add w0, w0, w27
    subs w0, w0, w9
    csel w0, w0, wzr, gt
    b 41f
4:  bl Lsc_most
    bl Lsc_height
41: str w0, [sp, #SL_BOTTOM]
5:  ; where they meet
    mov w9, #-1
    str w9, [sp, #SL_FREE]
    mov w9, #NONE
    cmp w25, w9
    ccmp w26, w9, #4, ne
    b.eq 6f
    sub w9, w25, w26
    sub w9, w9, #1
    str w9, [sp, #SL_FREE]
    ldr w10, [sp, #SL_BOTTOM]
    sub w9, w25, w27                ; lower end of the stalactite
    add w10, w26, w10               ; upper end of the stalagmite
    cmp w9, w10
    b.gt 6f
    add w11, w26, #1
    cmp w9, w11
    csel w9, w9, w11, gt            ; lowest bottom
    sub w11, w25, #1
    cmp w10, w11
    csel w10, w10, w11, lt          ; highest top
    mov w27, w9
    sub w9, w10, w9
    add w9, w9, #2
    RBOUND w9
    add w9, w0, w27                 ; bottom
    sub w27, w25, w9
    sub w9, w9, #1
    sub w9, w9, w26
    str w9, [sp, #SL_BOTTOM]
6:  mov w9, #NONE
    cmp w25, w9
    b.eq 7f
    mov w1, w22
    sub w2, w25, #1
    mov w3, w24
    mov w4, #-1
    mov w5, w27
    bl Lsh_room
    mov w27, w0
7:  mov w9, #NONE
    cmp w26, w9
    b.eq 8f
    mov w1, w22
    add w2, w26, #1
    mov w3, w24
    mov w4, #1
    ldr w5, [sp, #SL_BOTTOM]
    bl Lsh_room
    str w0, [sp, #SL_BOTTOM]
8:  RBOOL
    ldp w10, w11, [sp, #SL_BOTTOM]  ; and the free height
    cmp w27, #0
    ccmp w10, #0, #4, gt
    csel w0, w0, wzr, gt
    add w9, w27, w10
    cmp w9, w11
    csel w23, w0, wzr, eq           ; merged
    mov w9, #NONE
    cmp w25, w9
    b.eq 9f
    mov w1, w22
    sub w2, w25, #1
    mov w3, w24
    mov w4, #1
    mov w5, w27
    mov w6, w23
    ldr w7, [x21, #SC_ATTACH]
    bl Lsh_grow
9:  mov w9, #NONE
    cmp w26, w9
    b.eq 99f
    mov w1, w22
    add w2, w26, #1
    mov w3, w24
    mov w4, #0
    ldr w5, [sp, #SL_BOTTOM]
    mov w6, w23
    ldr w7, [x21, #SC_ATTACH]
    bl Lsh_grow
99: LEAVE

; getMaxHeightForThisColumn: w1, from the column at [sp] and x28 CX*. Leaf.
Lsc_most:
    ldr w1, [x28, #CX_HEIGHT]
    ldr w9, [x21, #SC_MODE]
    cbz w9, 1f
    ldp w10, w11, [sp, #SL_BFLOOR]
    mov w9, #NONE
    cmp w10, w9
    ccmp w11, w9, #4, ne
    b.eq 1f
    sub w9, w11, w10
    sub w9, w9, #1
    cmp w1, w9
    csel w1, w1, w9, lt
1:  ret

; canPlacePool at w22, w26, w24 -> w0
Lsc_pool:
    stp x29, x30, [sp, #-32]!
    GET w22, w26, w24
    SFLAGS 9, 0, x19
    tbnz w9, #6, 8f                 ; SFL_WATERBLOCK
    BLOCKOF 9, 0, 10
    ldp w10, w11, [x21, #SH_BASEBLK]
    cmp w9, w10
    ccmp w9, w11, #4, ne
    b.eq 8f
    add w9, w26, #1
    GET w22, w9, w24
    SFLAGS 9, 0, x19
    tbnz w9, #8, 8f                 ; SFL_WATER
    str xzr, [sp, #16]
1:  ldr x10, [sp, #16]
    HORIZ w10, x10
    GETDIR x10, w22, w26, w24
    SFLAGS 9, 0, x19
    tst w9, #(SFL_BASESTONE)
    b.ne 2f
    tbz w9, #8, 8f
2:  ldr x10, [sp, #16]
    add x10, x10, #1
    str x10, [sp, #16]
    cmp x10, #4
    b.lo 1b
    sub w9, w26, #1
    GET w22, w9, w24
    SFLAGS 9, 0, x19
    ubfx w0, w9, #28, #1            ; SFL_BASESTONE
    ubfx w10, w9, #8, #1
    orr w0, w0, w10
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; ---- large_speleothem
.set LG_RADIUS, SH_SIZE             ; IP*
.set LG_SCALE, SH_SIZE + 8          ; FP*
.set LG_TOPBLUNT, SH_SIZE + 16
.set LG_BOTBLUNT, SH_SIZE + 24
.set LG_WIND, SH_SIZE + 32
.set LG_RANGE, SH_SIZE + 40         ; i32
.set LG_RATIO, SH_SIZE + 44         ; f32
.set LG_MINWINDR, SH_SIZE + 48      ; i32
.set LG_MINWINDB, SH_SIZE + 52      ; f32
FEATURE "large_speleothem", _large_speleothem_compile, _large_speleothem_place
FN _large_speleothem_compile
    COMPILE (SH_SIZE + 64)
    CSTR x0, "minecraft:pointed_dripstone"
    bl _f2_state
    bl Lsh_compile
    mov w9, #1
    str w9, [x21, #SH_EDGE]
    CFG _fc_int, "column_radius", LG_RADIUS
    CFG _fc_float, "height_scale", LG_SCALE
    CFG _fc_float, "stalactite_bluntness", LG_TOPBLUNT
    CFG _fc_float, "stalagmite_bluntness", LG_BOTBLUNT
    CFG _fc_float, "wind_speed", LG_WIND
    CFGI32DEF x20, "floor_to_ceiling_search_range", LG_RANGE, 30
    CFGNUM _jd_f32, "max_column_radius_to_cave_height_ratio", LG_RATIO, s0
    CFGNUM _jd_i32, "min_radius_for_wind", LG_MINWINDR, w0
    CFGNUM _jd_f32, "min_bluntness_for_wind", LG_MINWINDB, s0
    COMPILED

; one of the two
.set LS_X, 0
.set LS_Y, 4
.set LS_Z, 8
.set LS_STEP, 12                    ; 1 grows up, -1 down
.set LS_RADIUS, 16
.set LS_BLUNT, 24                   ; f64
.set LS_SCALE, 32
.set LS_SIZE, 40
.set LW_ORIGINY, 80                 ; wind
.set LW_MAX, 84
.set LW_ON, 88
.set LW_X, 96                       ; f64
.set LW_Z, 104
.set LW_SIZE, 112
.section __TEXT,__const
.p2align 3
Lls_const:
    .quad 0x3fd89374bc6a7efa        ; 0.384
    .quad 0x3ff5555555555555        ; 4/3
    .quad 0x3fe5555555555555        ; 2/3
    .quad 0x3fd5555555555555        ; 1/3
.text
; height_at(s0 radius, x25 LS*) -> w0
Lls_height:
    stp x29, x30, [sp, #-16]!
    stp d8, d9, [sp, #-32]!
    stp d10, d11, [sp, #16]
    fcvt d0, s0
    ldr d1, [x25, #LS_BLUNT]
    fcmp d0, d1
    fcsel d0, d1, d0, mi
    ldr w9, [x25, #LS_RADIUS]
    scvtf d1, w9
    fdiv d0, d0, d1
    ADR x9, Lls_const
    ldp d2, d1, [x9]
    fmul d8, d0, d2                 ; r
    fmov d0, d8
    bl _fj_pow
    fmov d1, #0.75
    fmul d9, d1, d0
    fmov d0, d8
    ADR x9, Lls_const
    ldr d1, [x9, #16]
    bl _fj_pow
    fmov d10, d0
    fmov d0, d8
    bl _rng_log
    ADR x9, Lls_const
    ldr d1, [x9, #24]
    fmul d0, d1, d0
    fsub d1, d9, d10
    fsub d1, d1, d0
    ldr d2, [x25, #LS_SCALE]
    fmul d0, d2, d1
    movi d1, #0
    fmaxnm d0, d0, d1
    ADR x9, Lls_const
    ldr d1, [x9]
    fdiv d0, d0, d1
    ldr w9, [x25, #LS_RADIUS]
    scvtf d1, w9
    fmul d0, d0, d1
    fcvtzs w0, d0
    ldp d10, d11, [sp, #16]
    ldp d8, d9, [sp], #32
    ldp x29, x30, [sp], #16
    ret
; wind.offset: moves w1, w3 at height w2; x26 = the frame with LW_*. Leaf, clobbers w9-w11, d0-d2.
Lls_wind:
    ldr w9, [x26, #LW_ON]
    cbz w9, 1f
    ldp w9, w10, [x26, #LW_ORIGINY]
    sub w9, w9, w2
    scvtf d0, w9
    ldp d1, d2, [x26, #LW_X]
    fmul d1, d1, d0
    fmul d2, d2, d0
    fcvtms w9, d1
    fcvtms w11, d2
    neg w12, w10
    cmp w9, w10
    csel w9, w9, w10, lt
    cmp w9, w12
    csel w9, w9, w12, gt
    cmp w11, w10
    csel w11, w11, w10, lt
    cmp w11, w12
    csel w11, w11, w12, gt
    add w1, w1, w9
    add w3, w3, w11
1:  ret

FN _large_speleothem_place
    PLACE LW_SIZE
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    AIRWATER
    b.eq Lls_no
    mov w1, w22
    mov w2, w23
    mov w3, w24
    ldr w4, [x21, #LG_RANGE]
    bl Lsh_scan
    cbz w0, Lls_no
    mov w9, #NONE
    cmp w1, w9
    ccmp w2, w9, #4, ne
    b.eq Lls_no
    sub w9, w2, w1
    sub w28, w9, #1                 ; height
    cmp w28, #4
    b.ge 1f
Lls_no:
    RETURN 0
1:  sub w9, w2, #1
    stp w22, w9, [sp]
    mov w10, #-1
    stp w24, w10, [sp, #LS_Z]
    add w9, w1, #1
    stp w22, w9, [sp, #LS_SIZE]
    mov w10, #1
    stp w24, w10, [sp, #(LS_SIZE + LS_Z)]
    scvtf s0, w28
    ldr s1, [x21, #LG_RATIO]
    fmul s0, s0, s1
    fcvtzs w27, s0                  ; by height
    EVAL _fe_int_max, LG_RADIUS
    mov w28, w0
    EVAL _fe_int_min, LG_RADIUS
    mov w26, w0
    cmp w27, w28
    csel w9, w27, w28, lt
    cmp w27, w26
    csel w9, w26, w9, lt
    sub w9, w9, w26
    add w9, w9, #1
    RBOUND w9
    add w27, w0, w26                ; radius
    str w27, [sp, #LS_RADIUS]
    str w27, [sp, #(LS_SIZE + LS_RADIUS)]
    EVAL _fe_float, LG_TOPBLUNT
    fcvt d0, s0
    str d0, [sp, #LS_BLUNT]
    EVAL _fe_float, LG_SCALE
    fcvt d0, s0
    str d0, [sp, #LS_SCALE]
    EVAL _fe_float, LG_BOTBLUNT
    fcvt d0, s0
    str d0, [sp, #(LS_SIZE + LS_BLUNT)]
    EVAL _fe_float, LG_SCALE
    fcvt d0, s0
    str d0, [sp, #(LS_SIZE + LS_SCALE)]
    str wzr, [sp, #LW_ON]
    ldr w9, [x21, #LG_MINWINDR]
    cmp w27, w9
    b.lt 2f
    ldr s2, [x21, #LG_MINWINDB]
    fcvt d2, s2
    ldr d0, [sp, #LS_BLUNT]
    ldr d1, [sp, #(LS_SIZE + LS_BLUNT)]
    fcmp d0, d2
    b.mi 2f
    fcmp d1, d2
    b.mi 2f
    mov w9, #1
    str w9, [sp, #LW_ON]
    mov w9, #16
    sub w9, w9, w27
    stp w23, w9, [sp, #LW_ORIGINY]
    EVAL _fe_float, LG_WIND
    fmov s8, s0
    RFLOAT
    F32 s1, 0x40490fdb              ; pi
    fmul s0, s0, s1
    fcvt d9, s0
    fmov d0, d9
    bl _jm_cos
    fmul s0, s0, s8
    fcvt d0, s0
    str d0, [sp, #LW_X]
    fmov d0, d9
    bl _jm_sin
    fmul s0, s0, s8
    fcvt d0, s0
    str d0, [sp, #LW_Z]
2:  mov x26, sp
    mov x25, sp
    bl Lls_back
    mov w28, w0
    add x25, sp, #LS_SIZE
    bl Lls_back
    mov w27, w0
    cbz w28, 3f
    mov x25, sp
    bl Lls_place
3:  cbz w27, 4f
    add x25, sp, #LS_SIZE
    bl Lls_place
4:  RETURN 1

; moveBackUntilBaseIsInsideStoneAndShrinkRadiusIfNecessary: x25 LS*, x26 wind -> w0
Lls_back:
    ENTER
1:  ldr w9, [x25, #LS_RADIUS]
    cmp w9, #1
    b.le 8f
    ldp w22, w23, [x25, #LS_X]
    ldr w24, [x25, #LS_Z]
    movi d0, #0
    bl Lls_height
    mov w9, #10
    cmp w0, w9
    csel w27, w0, w9, lt            ; tries
2:  cmp w27, #0
    b.le 4f
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    tbnz w9, #15, 8f                ; SFL_LAVA
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl Lls_wind
    ldr w4, [x25, #LS_RADIUS]
    bl Lls_embedded
    cbnz w0, 3f
    ldr w9, [x25, #LS_STEP]
    sub w23, w23, w9
    sub w27, w27, #1
    b 2b
3:  str w23, [x25, #LS_Y]
    RETURN 1
4:  ldr w9, [x25, #LS_RADIUS]
    lsr w9, w9, #1
    str w9, [x25, #LS_RADIUS]
    b 1b
8:  RETURN 0

; isCircleMostlyEmbeddedInStone(w1 x, w2 y, w3 z, w4 radius) -> w0
Lls_embedded:
    ENTER
    mov w22, w1
    mov w23, w2
    mov w24, w3
    scvtf s8, w4
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    MOV32 w28, (SFL_AIR | SFL_WATERBLOCK | SFL_LAVA)
    tst w9, w28
    b.ne 8f
    fmov s0, #6.0
    fdiv s9, s0, s8                 ; increment
    movi d10, #0                    ; angle
    F32 s11, 0x40c90fdb             ; 2 pi
1:  fcvt d0, s10
    bl _jm_cos
    fmul s0, s0, s8
    fcvtzs w25, s0
    fcvt d0, s10
    bl _jm_sin
    fmul s0, s0, s8
    fcvtzs w26, s0
    add w1, w22, w25
    add w3, w24, w26
    GET w1, w23, w3
    SFLAGS 9, 0, x19
    tst w9, w28
    b.ne 8f
    fadd s10, s10, s9
    fcmp s10, s11
    b.mi 1b
    RETURN 1
8:  RETURN 0

; placeBlocks: x25 LS*, x26 wind
Lls_place:
    ENTER 32
    ldr w27, [x25, #LS_RADIUS]
    neg w22, w27                    ; dx
1:  neg w23, w27                    ; dz
2:  mul w9, w22, w22
    madd w9, w23, w23, w9
    scvtf s0, w9
    fsqrt s0, s0
    scvtf s1, w27
    fcmp s0, s1
    b.gt 9f
    bl Lls_height
    cmp w0, #0
    b.le 9f
    mov w28, w0                     ; height
    RFLOAT
    fcvt d0, s0
    F64 d1, 0x3fc999999999999a      ; 0.2
    fcmp d0, d1
    b.pl 3f
    RFLOAT
    F32 s1, 0x3f4ccccd              ; 0.8
    fmov s2, #1.0
    fsub s2, s2, s1
    fmul s0, s0, s2
    fadd s0, s0, s1
    scvtf s1, w28
    fmul s0, s1, s0
    fcvtzs w28, s0
3:  ldp w9, w10, [x25, #LS_X]
    ldr w11, [x25, #LS_Z]
    add w9, w9, w22
    add w11, w11, w23
    stp w9, w10, [sp]               ; x, y, z, the end in y
    mov w12, #0x7fffffff
    stp w11, w12, [sp, #8]
    str wzr, [sp, #16]              ; out of stone
    ldr w10, [x25, #LS_STEP]
    tbnz w10, #31, 4f
    mov w1, #PH_SURFACE_WG
    mov w2, w9
    mov w3, w11
    mov x0, x19
    bl _dc_heightat
    str w0, [sp, #12]
4:  cmp w28, #0
    b.le 9f
    ldp w1, w2, [sp]
    ldp w3, w9, [sp, #8]
    cmp w2, w9
    b.ge 9f
    bl Lls_wind
    stp w1, w3, [sp, #20]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    MOV32 w10, (SFL_AIR | SFL_WATERBLOCK | SFL_LAVA)
    tst w9, w10
    b.eq 5f
    mov w9, #1
    str w9, [sp, #16]
    ldp w1, w3, [sp, #20]
    ldr w2, [sp, #4]
    ldr w4, [x21, #SH_BASE]
    mov w5, #2
    mov x0, x19
    bl _dc_set
    b 6f
5:  ldr w10, [sp, #16]
    cbz w10, 6f
    tbnz w9, #28, 9f                ; SFL_BASESTONE
6:  ldr w9, [sp, #4]
    ldr w10, [x25, #LS_STEP]
    add w9, w9, w10
    str w9, [sp, #4]
    sub w28, w28, #1
    b 4b
9:  add w23, w23, #1
    cmp w23, w27
    b.le 2b
    add w22, w22, #1
    cmp w22, w27
    b.le 1b
    LEAVE

; ---------------------------------------------------------------- underwater_magma (underwater_magma.rs)
.set UM_SEARCH, 0
.set UM_RADIUS, 4
.set UM_PROB, 8
.set UM_MAGMA, 12
FEATURE "underwater_magma", _underwater_magma_compile, _underwater_magma_place
FN _underwater_magma_compile
    COMPILE 16
    CFGNUM _jd_i32, "floor_search_range", UM_SEARCH, w0
    CFGNUM _jd_i32, "placement_radius_around_floor", UM_RADIUS, w0
    CFGF32 "placement_probability_per_valid_position", UM_PROB
    CFGST "minecraft:magma_block", UM_MAGMA
    COMPILED

; Goes from the origin in steps of w25 through water: w0 = the y where it ends, or NONE when still in water
Lum_scan:
    stp x29, x30, [sp, #-16]!
    mov w26, w23
    ldr w27, [x21, #UM_SEARCH]
1:  GET w22, w26, w24
    SFLAGS 9, 0, x19
    tbz w9, #6, 2f                  ; SFL_WATERBLOCK
    sub w27, w27, #1
    cmp w27, #0
    b.le 3f
    add w26, w26, w25
    b 1b
2:  mov w0, w26
    b 4f
3:  mov w0, #NONE
4:  ldp x29, x30, [sp], #16
    ret

FN _underwater_magma_place
    PLACE 16
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    tbz w9, #6, 1f
    mov w25, #1
    bl Lum_scan
    mov w25, #-1
    bl Lum_scan
    mov w9, #NONE
    cmp w0, w9
    b.ne 2f
1:  RETURN 0
2:  mov w23, w0                     ; the floor
    str wzr, [sp]                   ; any
    ldr w28, [x21, #UM_RADIUS]
    neg w27, w28                    ; dz, dy, dx: x runs fastest
3:  neg w26, w28
4:  neg w25, w28
5:  RFLOAT
    ldr s1, [x21, #UM_PROB]
    fcmp s0, s1
    b.pl 8f
    add w9, w22, w25
    add w10, w23, w26
    add w11, w24, w27
    stp w9, w10, [sp, #4]
    str w11, [sp, #12]
    GET w9, w10, w11
    SFLAGS 9, 0, x19
    AIRWATER
    b.ne 8f
    ldp w1, w2, [sp, #4]
    ldr w3, [sp, #12]
    sub w2, w2, #1
    mov w4, #1
    mov x0, x19
    bl _dc_occludes
    cbz w0, 8f
.irp d, 2, 5, 3, 4
    mov x10, #\d
    ldp w11, w12, [sp, #4]
    ldr w13, [sp, #12]
    STEP x10, w11, w12, w13
    mov w4, #(\d ^ 1)
    mov x0, x19
    bl _dc_occludes
    cbz w0, 8f
.endr
    ldp w1, w2, [sp, #4]
    ldr w3, [sp, #12]
    ldr w4, [x21, #UM_MAGMA]
    mov w5, #2
    mov x0, x19
    bl _dc_set
    mov w9, #1
    str w9, [sp]
8:  add w25, w25, #1
    cmp w25, w28
    b.le 5b
    add w26, w26, #1
    cmp w26, w28
    b.le 4b
    add w27, w27, #1
    cmp w27, w28
    b.le 3b
    ldr w0, [sp]
    LEAVE

; ---------------------------------------------------------------- root_system (root_system.rs)
.set RS_TREE, 0                     ; PF*
.set RS_REPL, 8                     ; BS*
.set RS_ROOT, 16                    ; SP*
.set RS_HANGING, 24
.set RS_ALLOWED, 32                 ; BP*
.set RS_SPACE, 40                   ; i32
.set RS_LEVELDIST, 44
.set RS_LEVELDEV, 48
.set RS_RADIUS, 52
.set RS_ATTEMPTS, 56
.set RS_MAXHEIGHT, 60
.set RS_HRADIUS, 64
.set RS_HSPAN, 68
.set RS_HATTEMPTS, 72
.set RS_WATER, 76
FEATURE "root_system", _root_system_compile, _root_system_place
FN _root_system_compile
    COMPILE 80
    CFG _fc_placed, "feature", RS_TREE
    CFG _fc_blocks, "root_replaceable", RS_REPL
    CFG _fc_prov, "root_state_provider", RS_ROOT
    CFG _fc_prov, "hanging_root_state_provider", RS_HANGING
    CFG _fc_pred, "allowed_tree_position", RS_ALLOWED
    CFGNUM _jd_i32, "required_vertical_space_for_tree", RS_SPACE, w0
    CFGNUM _jd_i32, "level_test_distance", RS_LEVELDIST, w0
    CFGNUM _jd_i32, "max_level_deviation", RS_LEVELDEV, w0
    CFGNUM _jd_i32, "root_radius", RS_RADIUS, w0
    CFGNUM _jd_i32, "root_placement_attempts", RS_ATTEMPTS, w0
    CFGNUM _jd_i32, "root_column_max_height", RS_MAXHEIGHT, w0
    CFGNUM _jd_i32, "hanging_root_radius", RS_HRADIUS, w0
    CFGNUM _jd_i32, "hanging_roots_vertical_span", RS_HSPAN, w0
    CFGNUM _jd_i32, "hanging_root_placement_attempts", RS_HATTEMPTS, w0
    CFGNUM _jd_i32, "allowed_vertical_water_for_tree", RS_WATER, w0
    COMPILED

; w0 = nextInt(n) - nextInt(n); the radius is at cfg + \off. Clobbers w28.
.macro RSPREAD off
    ldr w9, [x21, #\off]
    RBOUND w9
    mov w28, w0
    ldr w9, [x21, #\off]
    RBOUND w9
    sub w0, w28, w0
.endm
FN _root_system_place
    PLACE 16
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    tbnz w9, #0, 1f                 ; SFL_AIR
    RETURN 0
1:  mov w25, w23                    ; y of the tree
    mov w26, #0
2:  ldr w9, [x21, #RS_MAXHEIGHT]
    cmp w26, w9
    b.ge Lrs_end
    add w25, w25, #1
    mov w1, #PH_SURFACE
    mov w2, w22
    mov w3, w24
    mov x0, x19
    bl _dc_heightat
    cmp w0, w25
    b.lt Lrs_end
    EVAL _fe_pred, RS_ALLOWED, w22, w25, w24
    cbz w0, 3f
    bl Lrs_space
    cbz w0, 3f
    sub w9, w25, #1
    GET w22, w9, w24
    SFLAGS 9, 0, x19
    tbnz w9, #15, Lrs_end           ; SFL_LAVA
    tbz w9, #14, Lrs_end            ; SFL_SOLID
    EVAL _fe_place, RS_TREE, w22, w25, w24
    cbnz w0, 4f
3:  add w26, w26, #1
    b 2b

4:  add w26, w26, w23               ; rooted dirt from the origin up to here
    mov w25, w23
5:  cmp w25, w26
    b.ge 8f
    ldr w27, [x21, #RS_ATTEMPTS]
6:  RSPREAD RS_RADIUS
    add w9, w22, w0
    str w9, [sp]
    RSPREAD RS_RADIUS
    add w3, w24, w0
    str w3, [sp, #4]
    ldr w1, [sp]
    GET w1, w25, w3
    ldr x9, [x21, #RS_REPL]
    BSHAS x9, 0, 10, 11
    b.eq 7f
    ldp w3, w5, [sp]
    EVAL _fe_state, RS_ROOT, w3, w25, w5
    mov w4, w0
    ldp w1, w3, [sp]
    SET w1, w25, w3, w4, 2
7:  subs w27, w27, #1
    b.ne 6b
    add w25, w25, #1
    b 5b

8:  ldr w27, [x21, #RS_HATTEMPTS]   ; hanging roots
9:  RSPREAD RS_HRADIUS
    add w9, w22, w0
    str w9, [sp]
    RSPREAD RS_HSPAN
    add w9, w23, w0
    str w9, [sp, #4]
    RSPREAD RS_HRADIUS
    add w3, w24, w0
    str w3, [sp, #8]
    ldp w1, w2, [sp]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbz w9, #0, 10f
    ldp w3, w4, [sp]
    ldr w5, [sp, #8]
    EVAL _fe_state, RS_HANGING, w3, w4, w5
    str w0, [sp, #12]
    mov w4, w0
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    mov x0, x19
    bl _dc_survives
    cbz w0, 10f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w2, w2, #1
    mov w4, #0
    mov x0, x19
    bl _dc_sturdy
    cbz w0, 10f
    ldp w1, w2, [sp]
    ldp w3, w4, [sp, #8]
    mov w5, #2
    mov x0, x19
    bl _dc_set
10: subs w27, w27, #1
    b.ne 9b
Lrs_end:
    RETURN 1

; spaceForTree at w22, w25, w24 -> w0
Lrs_space:
    stp x29, x30, [sp, #-32]!
    str x27, [sp, #16]
    mov w27, #1
1:  ldr w9, [x21, #RS_SPACE]
    cmp w27, w9
    b.gt 3f
    add w9, w25, w27
    GET w22, w9, w24
    SFLAGS 9, 0, x19
    tbnz w9, #0, 2f                 ; SFL_AIR
    ldr w10, [x21, #RS_WATER]
    cmp w27, w10
    b.ge 8f
    tbz w9, #8, 8f                  ; SFL_WATER
2:  add w27, w27, #1
    b 1b
3:  ldr w9, [x21, #RS_LEVELDIST]
    cmp w9, #0
    b.le 7f
    mov w27, #0                     ; south, west, north, east
4:  bl 6f
    ldr w9, [x21, #RS_LEVELDEV]
    sub w2, w25, w9
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbnz w9, #0, 8f
    bl 6f
    ldr w9, [x21, #RS_LEVELDEV]
    add w2, w25, w9
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbz w9, #0, 8f
    add w27, w27, #1
    cmp w27, #4
    b.lo 4b
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldr x27, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
6:  ldr w9, [x21, #RS_LEVELDIST]    ; w1, w3 = the corner in direction w27
    neg w10, w9
    mov w1, w22
    mov w3, w24
    cmp w27, #1
    csel w11, w10, wzr, eq
    cmp w27, #3
    csel w11, w9, w11, eq
    add w1, w1, w11
    cmp w27, #0
    csel w11, w9, wzr, eq
    cmp w27, #2
    csel w11, w10, w11, eq
    add w3, w3, w11
    ret

; ---------------------------------------------------------------- vegetation patches (vegetation.rs)
.set VG_REPL, 0                     ; BS*
.set VG_GROUND, 8                   ; SP*
.set VG_PLANT, 16                   ; PF*
.set VG_DEPTH, 24                   ; IP*
.set VG_RADIUS, 32
.set VG_INWARDS, 40                 ; i32 step: -1 floor, 1 ceiling
.set VG_RANGE, 44
.set VG_BOTTOM, 48                  ; f32
.set VG_CHANCE, 52
.set VG_EDGE, 56
.set VG_WET, 60
.set VG_WATER, 64                   ; u32 state
FEATURE "vegetation_patch", _vegetation_patch_compile, _vegetation_patch_place
FEATURE "waterlogged_vegetation_patch", _waterlogged_patch_compile, _vegetation_patch_place
FN _vegetation_patch_compile
    mov w2, #0
    b Lvg_compile
FN _waterlogged_patch_compile
    mov w2, #1
Lvg_compile:
    COMPILE 80, w2
    str w23, [x21, #VG_WET]
    CFG _fc_blocks, "replaceable", VG_REPL
    CFG _fc_prov, "ground_state", VG_GROUND
    CFG _fc_placed, "vegetation_feature", VG_PLANT
    CFG _fc_int, "depth", VG_DEPTH
    CFG _fc_int, "xz_radius", VG_RADIUS
    CFGNUM _jd_i32, "vertical_range", VG_RANGE, w0
    CFGF32 "extra_bottom_block_chance", VG_BOTTOM
    CFGF32 "vegetation_chance", VG_CHANCE
    CFGF32 "extra_edge_column_chance", VG_EDGE
    CFGST "minecraft:water", VG_WATER
    mov x0, x20
    CSTR x1, "surface"
    bl _jd_need
    CSTR x1, "ceiling"
    bl _jd_is
    lsl w9, w0, #1
    sub w9, w9, #1
    str w9, [x21, #VG_INWARDS]
    COMPILED

.set VL_SET, 0                      ; PS
.set VL_DX, 64
.set VL_DZ, 68
.set VL_DEPTH, 72
.set VL_I, 76
.set VL_SIZE, 80
FN _vegetation_patch_place
    PLACE VL_SIZE
    mov x0, sp
    mov x1, x19
    bl _ps_init
    EVAL _fe_int, VG_RADIUS
    add w25, w0, #1
    EVAL _fe_int, VG_RADIUS
    add w26, w0, #1
    neg w9, w25
    str w9, [sp, #VL_DX]
Lvg_x:
    neg w9, w26
    str w9, [sp, #VL_DZ]
Lvg_z:
    cmp w25, #0                     ; a negative radius has no columns
    b.lt Lvg_scanned
    cmp w26, #0
    b.lt Lvg_nextx
    ldp w9, w10, [sp, #VL_DX]
    cmp w9, w25
    ccmn w9, w25, #4, ne
    cset w11, eq
    cmp w10, w26
    ccmn w10, w26, #4, ne
    cset w12, eq
    tst w11, w12
    b.ne Lvg_nextz                  ; a corner
    orr w11, w11, w12
    cbz w11, 1f
    ldr s0, [x21, #VG_EDGE]
    fcmp s0, #0.0
    b.eq Lvg_nextz
    RFLOAT
    ldr s1, [x21, #VG_EDGE]
    fcmp s0, s1
    b.gt Lvg_nextz
    ; to the first block that is not air, then back to the first air. w28 = y, w0 = its state
1:  mov w28, w23
    mov w27, #0
2:  bl Lvg_get
    ldr w10, [x21, #VG_RANGE]
    tbz w9, #0, 3f
    cmp w27, w10
    b.ge 3f
    ldr w10, [x21, #VG_INWARDS]
    add w28, w28, w10
    add w27, w27, #1
    b 2b
3:  mov w27, #0
4:  ldr w10, [x21, #VG_RANGE]       ; w9 = flags at w28
    tbnz w9, #0, 5f
    cmp w27, w10
    b.ge 5f
    ldr w10, [x21, #VG_INWARDS]
    sub w28, w28, w10
    add w27, w27, #1
    bl Lvg_get
    b 4b
5:  ldr w10, [x21, #VG_INWARDS]
    add w28, w28, w10               ; the ground
    mov w27, w9
    bl Lvg_get
    tbz w27, #0, Lvg_nextz
    ldp w9, w10, [sp, #VL_DX]
    add w1, w22, w9
    mov w2, w28
    add w3, w24, w10
    ldr w9, [x21, #VG_INWARDS]
    lsr w4, w9, #31                 ; its face towards the air: up on a floor, down on a ceiling
    mov x0, x19
    bl _dc_sturdy
    cbz w0, Lvg_nextz
    EVAL _fe_int, VG_DEPTH
    str w0, [sp, #VL_DEPTH]
    ldr s0, [x21, #VG_BOTTOM]
    fcmp s0, #0.0
    b.le 6f
    RFLOAT
    ldr s1, [x21, #VG_BOTTOM]
    fcmp s0, s1
    b.pl 6f
    ldr w9, [sp, #VL_DEPTH]
    add w9, w9, #1
    str w9, [sp, #VL_DEPTH]
    ; place_ground
6:  str w28, [x29, #160]            ; the block that counts as surface
    str wzr, [sp, #VL_I]
7:  ldp w9, w10, [sp, #VL_DEPTH]
    cmp w10, w9
    b.ge 9f
    ldp w9, w10, [sp, #VL_DX]
    add w3, w22, w9
    add w5, w24, w10
    EVAL _fe_state, VG_GROUND, w3, w28, w5
    mov w27, w0
    bl Lvg_get
    BLOCKOF 9, 0, 10
    BLOCKOF 11, 27, 10
    cmp w9, w11
    b.eq 8f
    ldr x9, [x21, #VG_REPL]
    BSHAS x9, 0, 10, 11
    b.ne 71f
    ldr w9, [sp, #VL_I]             ; stopped: counts when something was placed
    cbz w9, Lvg_nextz
    b 9f
71: ldp w9, w10, [sp, #VL_DX]
    add w1, w22, w9
    add w3, w24, w10
    SET w1, w28, w3, w27, 2
    ldr w9, [x21, #VG_INWARDS]
    add w28, w28, w9
8:  ldr w9, [sp, #VL_I]
    add w9, w9, #1
    str w9, [sp, #VL_I]
    b 7b
9:  ldp w9, w10, [sp, #VL_DX]
    add w1, w22, w9
    ldr w2, [x29, #160]
    add w3, w24, w10
    mov x0, sp
    bl _ps_add
Lvg_nextz:
    ldr w9, [sp, #VL_DZ]
    add w9, w9, #1
    str w9, [sp, #VL_DZ]
    cmp w9, w26
    b.le Lvg_z
Lvg_nextx:
    ldr w9, [sp, #VL_DX]
    add w9, w9, #1
    str w9, [sp, #VL_DX]
    cmp w9, w25
    b.le Lvg_x
Lvg_scanned:
    bl Lvg_list
    ldr w9, [x21, #VG_WET]
    cbz w9, Lvg_plants
    ; waterlogged: blocks with a closed side all around become water
    mov x0, sp
    mov x1, x19
    bl _ps_init
    str wzr, [sp, #VL_I]
1:  ldr w9, [sp, #VL_I]
    cmp w9, w26
    b.hs 4f
    add x27, x25, w9, uxtw #4
    mov w28, #0                     ; north, east, south, west, down
2:  mov w10, #0
    cmp w28, #4
    b.eq 21f
    HORIZ w10, x28
21: ldp w11, w12, [x27]
    ldr w13, [x27, #8]
    eor w4, w10, #1
    STEP x10, w11, w12, w13
    mov x0, x19
    bl _dc_sturdy
    cbz w0, 3f
    add w28, w28, #1
    cmp w28, #5
    b.lo 2b
    ldp w1, w2, [x27]
    ldr w3, [x27, #8]
    mov x0, sp
    bl _ps_add
3:  ldr w9, [sp, #VL_I]
    add w9, w9, #1
    str w9, [sp, #VL_I]
    b 1b
4:  bl Lvg_list
    mov w27, #0
5:  cmp w27, w26
    b.hs Lvg_plants
    add x9, x25, w27, uxtw #4
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    ldr w4, [x21, #VG_WATER]
    mov w5, #2
    mov x0, x19
    bl _dc_set
    add w27, w27, #1
    b 5b

Lvg_plants:
    mov w27, #0
1:  cmp w27, w26
    b.hs 9f
    ldr s0, [x21, #VG_CHANCE]
    fcmp s0, #0.0
    b.le 9f                         ; never draws
    RFLOAT
    ldr s1, [x21, #VG_CHANCE]
    fcmp s0, s1
    b.pl 3f
    add x28, x25, w27, uxtw #4
    ldp w3, w4, [x28]
    ldr w5, [x28, #8]
    ldr w9, [x21, #VG_INWARDS]
    sub w4, w4, w9
    ldr w10, [x21, #VG_WET]
    sub w4, w4, w10                 ; waterlogged: seen from the block below
    EVAL _fe_place, VG_PLANT, w3, w4, w5
    cbz w0, 3f
    ldr w10, [x21, #VG_WET]
    cbz w10, 3f
    ldp w1, w2, [x28]
    ldr w3, [x28, #8]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbz w9, #13, 3f                 ; SFL_WATERLOGGABLE
    tbnz w9, #29, 3f                ; SFL_WATERLOGGED
    CSTR x1, "waterlogged"
    CSTR x2, "true"
    bl _st_with
    mov w4, w0
    ldp w1, w2, [x28]
    ldr w3, [x28, #8]
    mov w5, #2
    mov x0, x19
    bl _dc_set
3:  add w27, w27, #1
    b 1b
9:  cmp w26, #0
    cset w0, ne
    LEAVE

; w0 = state, w9 = its flags, in the column at height w28
Lvg_get:
    stp x29, x30, [sp, #-16]!
    ldp w9, w10, [sp, #(16 + VL_DX)]
    add w1, w22, w9
    mov w2, w28
    add w3, w24, w10
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    ldp x29, x30, [sp], #16
    ret
; x25 = the positions of the set in Java's order, w26 = how many
Lvg_list:
    stp x29, x30, [sp, #-16]!
    ldr w9, [sp, #(16 + PS_N)]
    lsl x1, x9, #4
    add x1, x1, #16
    mov x0, x19
    bl _dc_tmp
    mov x25, x0
    mov x1, x0
    add x0, sp, #16
    bl _ps_list
    mov w26, w0
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- faces of glow lichen and sculk vein
; MF: every state of a multiface block. Bits 0..5 = faces by direction, bit 6 = waterlogged
.set MF_FIRST, 0                    ; u32 first state
.set MF_COUNT, 4
.set MF_BITS, 8                     ; u8[128] of state first + i
.set MF_STATE, 136                  ; u32[128] by bits
.set MF_PLAIN, 648                  ; u32 bits of the default state
.set MF_SIZE, 656
; _f2_multiface(x0 DD*, w1 default state) -> x0 MF*
FN _f2_multiface
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w1, #MF_SIZE
    bl _fc_alloc
    mov x21, x0
    add x9, x21, #MF_STATE
    movi v0.16b, #0xff
    mov w10, #16
1:  stp q0, q0, [x9], #32
    subs w10, w10, #1
    b.ne 1b
    BLOCKOF 22, 20, 9
    mov w23, w20                    ; first state
2:  cbz w23, 3f
    sub w9, w23, #1
    BLOCKOF 10, 9, 11
    cmp w10, w22
    b.ne 3f
    mov w23, w9
    b 2b
3:  str w23, [x21, #MF_FIRST]
    mov w24, #0
4:  add w9, w23, w24
    ldr w10, [x19, #DD_NSTATES]
    cmp w9, w10
    b.hs 7f
    BLOCKOF 10, 9, 11
    cmp w10, w22
    b.ne 7f
    cmp w24, #128
    b.hs 9f
    mov w25, #0                     ; bits
    mov w26, #0
5:  ADR x9, _f2_dirname
    ldr x1, [x9, w26, uxtw #3]
    CSTR x9, "waterlogged"
    cmp w26, #6
    csel x1, x1, x9, lo
    add w0, w23, w24
    bl _st_get_str
    cbz x0, 6f
    CSTR x1, "true"
    bl _strcmp
    cmp w0, #0
    cset w9, eq
    lsl w9, w9, w26
    orr w25, w25, w9
6:  add w26, w26, #1
    cmp w26, #7
    b.lo 5b
    add x9, x21, #MF_BITS
    strb w25, [x9, w24, uxtw]
    add w10, w23, w24
    add x9, x21, #MF_STATE
    str w10, [x9, w25, uxtw #2]
    cmp w10, w20
    b.ne 61f
    str w25, [x21, #MF_PLAIN]
61: add w24, w24, #1
    b 4b
7:  str w24, [x21, #MF_COUNT]
    mov x0, x21
    LEAVE
9:  CSTR x0, "features: a multiface block with more than 128 states"
    bl _rt_panic

; w\r = bits of the state w\st, or -1 when it is another block; \mf = MF*
.macro MFBITS r, st, mf
    ldp w\r, w16, [\mf, #MF_FIRST]
    sub w17, w\st, w\r
    cmp w17, w16
    add x16, \mf, #MF_BITS
    mov w\r, #-1
    b.hs 777f
    ldrb w\r, [x16, w17, uxtw]
777:
.endm

; ---------------------------------------------------------------- multiface_growth (vegetation.rs)
.set MG_ON, 0                       ; BS*
.set MG_FACES, 8                    ; MF*
.set MG_SCULK, 16                   ; 1: spreads as sculk veins do
.set MG_RANGE, 20
.set MG_CHANCE, 24                  ; f32
.set MG_NDIRS, 28
.set MG_DIRS, 32                    ; u32[6]
FEATURE "multiface_growth", _multiface_growth_compile, _multiface_growth_place
FN _multiface_growth_compile
    COMPILE 64
    CFG _fc_blocks, "can_be_placed_on", MG_ON
    mov x0, x20
    CSTR x1, "block"
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl _fc_state
    bl _f2_default
    mov w22, w0
    mov w1, w0
    mov x0, x19
    bl _f2_multiface
    str x0, [x21, #MG_FACES]
    CSTR x0, "minecraft:sculk_vein"
    bl _f2_state
    cmp w0, w22
    cset w9, eq
    str w9, [x21, #MG_SCULK]
    CFGI32DEF x20, "search_range", MG_RANGE, 10
    mov x0, x20
    CSTR x1, "chance_of_spreading"
    MOV64 x2, 0x3fe0000000000000    ; 0.5
    bl Lcfg_f64
    fcvt s0, d0
    str s0, [x21, #MG_CHANCE]
    add x23, x21, #MG_DIRS
    mov x0, x20
    CSTR x1, "can_place_on_ceiling"
    bl Lmg_flag
    cbz w0, 1f
    mov w9, #1
    str w9, [x23], #4
1:  mov x0, x20
    CSTR x1, "can_place_on_floor"
    bl Lmg_flag
    cbz w0, 2f
    str wzr, [x23], #4
2:  mov x0, x20
    CSTR x1, "can_place_on_wall"
    bl Lmg_flag
    cbz w0, 3f
    mov w9, #2
    mov w10, #5
    stp w9, w10, [x23], #8
    mov w9, #3
    mov w10, #4
    stp w9, w10, [x23], #8
3:  add x9, x21, #MG_DIRS
    sub x9, x23, x9
    lsr x9, x9, #2
    str w9, [x21, #MG_NDIRS]
    COMPILED
Lmg_flag:                           ; x0 object, x1 key -> w0
    stp x29, x30, [sp, #-16]!
    bl _jd_get
    cbz x0, 1f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w0, eq
1:  ldp x29, x30, [sp], #16
    ret

.set MU_DIRS, 0                     ; u32[6] shuffled
.set MU_SIDE, 24                    ; u32[6] directions for one search
.set MU_NSIDE, 48
.set MU_LEFT, 52
.set MU_I, 56
FN _multiface_growth_place
    PLACE 64
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    AIRWATER
    b.eq Lmg_no
    ldp x9, x10, [x21, #MG_DIRS]
    ldr x11, [x21, #(MG_DIRS + 16)]
    stp x9, x10, [sp, #MU_DIRS]
    str x11, [sp, #(MU_DIRS + 16)]
    mov x0, x20
    mov x1, sp
    ldr w2, [x21, #MG_NDIRS]
    mov w3, #4
    bl _dc_shuffle
    GET w22, w23, w24
    mov w4, w0
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov x5, sp
    ldr w6, [x21, #MG_NDIRS]
    bl Lmg_grow
    cbnz w0, Lmg_yes
    str wzr, [sp, #MU_I]
1:  ldr w9, [sp, #MU_I]
    ldr w10, [x21, #MG_NDIRS]
    cmp w9, w10
    b.hs Lmg_no
    ldr w28, [sp, w9, uxtw #2]      ; where to search
    add x9, x21, #MG_DIRS
    add x10, sp, #MU_SIDE
    ldr w11, [x21, #MG_NDIRS]
    mov w2, #0
2:  ldr w12, [x9], #4
    eor w13, w12, #1
    cmp w13, w28
    b.eq 3f
    str w12, [x10], #4
    add w2, w2, #1
3:  subs w11, w11, #1
    b.ne 2b
    str w2, [sp, #MU_NSIDE]
    mov x0, x20
    add x1, sp, #MU_SIDE
    mov w3, #4
    bl _dc_shuffle
    STEP x28, w22, w23, w24
    mov w25, w1
    mov w26, w2
    mov w27, w3
    ldr w9, [x21, #MG_RANGE]
    str w9, [sp, #MU_LEFT]
4:  GET w25, w26, w27               ; always the same neighbour, as vanilla
    SFLAGS 9, 0, x19
    AIRWATER
    b.ne 5f
    ldr x9, [x21, #MG_FACES]
    MFBITS 10, 0, x9
    tbnz w10, #31, 6f
5:  mov w4, w0
    mov w1, w25
    mov w2, w26
    mov w3, w27
    add x5, sp, #MU_SIDE
    ldr w6, [sp, #MU_NSIDE]
    bl Lmg_grow
    cbnz w0, Lmg_yes
    ldr w9, [sp, #MU_LEFT]
    subs w9, w9, #1
    str w9, [sp, #MU_LEFT]
    b.ne 4b
6:  ldr w9, [sp, #MU_I]
    add w9, w9, #1
    str w9, [sp, #MU_I]
    b 1b
Lmg_no:
    RETURN 0
Lmg_yes:
    RETURN 1

; place_growth(w1 x, w2 y, w3 z, w4 state there, x5 u32 directions, w6 count) -> w0
Lmg_grow:
    ENTER 48
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov w25, w4
    mov x26, x5
    mov w27, w6
1:  cbz w27, 8f
    ldr w28, [x26], #4
    GETDIR x28, w22, w23, w24
    ldr x9, [x21, #MG_ON]
    BSHAS x9, 0, 10, 11
    b.ne 2f
    sub w27, w27, #1
    b 1b
2:  mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w25
    mov w5, w28
    bl Lmg_state
    tbnz w0, #31, 8f
    mov w25, w0                     ; the new state
    SET w22, w23, w24, w25, 3
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov x0, x19
    bl _dc_mark
    RFLOAT
    ldr s1, [x21, #MG_CHANCE]
    fcmp s0, s1
    b.pl 7f
    mov w9, #0
    mov w10, #1
    stp w9, w10, [sp]
    mov w9, #2
    mov w10, #3
    stp w9, w10, [sp, #8]
    mov w9, #4
    mov w10, #5
    stp w9, w10, [sp, #16]
    mov x0, x20
    mov x1, sp
    mov w2, #6
    mov w3, #4
    bl _dc_shuffle
    mov w27, #0
3:  mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w25
    mov w5, w28
    ldr w6, [sp, w27, uxtw #2]
    bl Lmg_spread
    cbnz w0, 7f
    add w27, w27, #1
    cmp w27, #6
    b.lo 3b
7:  RETURN 1
8:  RETURN 0

; state_for_placement(w1 x, w2 y, w3 z, w4 old state, w5 face) -> w0 state or -1
Lmg_state:
    stp x29, x30, [sp, #-48]!
    ldr x9, [x21, #MG_FACES]
    MFBITS 10, 4, x9
    tbz w10, #31, 1f
    ldr w10, [x9, #MF_PLAIN]
    SFLAGS 11, 4, x19
    ubfx w11, w11, #7, #1           ; SFL_WATERSRC
    orr w10, w10, w11, lsl #6
    b 2f
1:  lsr w11, w10, w5
    tbnz w11, #0, 8f                ; has that face already
2:  mov w11, #1
    lsl w11, w11, w5
    orr w10, w10, w11
    str w10, [sp, #16]
    mov w4, w5
    mov x0, x19
    bl _f2_attach
    cbz w0, 8f
    ldr w10, [sp, #16]
    ldr x9, [x21, #MG_FACES]
    add x9, x9, #MF_STATE
    ldr w0, [x9, w10, uxtw #2]
    tbz w0, #31, 9f
    mov x0, x19
    bl _dc_fail
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #48
    ret

.set MS_WAY, 0                      ; 0 same position, 1 same plane, 2 around the corner
; spreadFromFaceTowardDirection(w1 x, w2 y, w3 z, w4 state, w5 from, w6 direction) -> w0
Lmg_spread:
    ENTER 16
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov w27, w5
    mov w28, w6
    eor w9, w5, w6
    cmp w9, #1
    b.ls 8f                         ; the same axis
    ldr x9, [x21, #MG_FACES]
    MFBITS 10, 4, x9                ; always this block here
    lsr w11, w10, w5
    tbz w11, #0, 8f
    lsr w11, w10, w6
    tbnz w11, #0, 8f
    str wzr, [sp, #MS_WAY]
1:  ldr w9, [sp, #MS_WAY]           ; target in w25, w26, w20 and its face in w21 of the callee's frame
    mov w0, w9
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w27
    mov w5, w28
    bl Lmg_target                   ; -> w1, w2, w3, w4 face
    str w4, [sp, #4]
    stp w1, w2, [sp, #8]
    str w3, [x29, #160]
    ldr w0, [sp, #MS_WAY]
    bl Lmg_into
    tbnz w0, #31, 2f
    mov w4, w0
    ldp w1, w2, [sp, #8]
    ldr w3, [x29, #160]
    ldr w5, [sp, #4]
    bl Lmg_state
    tbnz w0, #31, 8f
    mov w25, w0
    ldp w1, w2, [sp, #8]
    ldr w3, [x29, #160]
    mov x0, x19
    bl _dc_mark
    ldp w1, w2, [sp, #8]
    ldr w3, [x29, #160]
    mov w4, w25
    mov w5, #2
    mov x0, x19
    bl _dc_set
    LEAVE
2:  ldr w9, [sp, #MS_WAY]
    add w9, w9, #1
    str w9, [sp, #MS_WAY]
    cmp w9, #3
    b.lo 1b
8:  RETURN 0

; Where a spread lands. w0 way, w1 x, w2 y, w3 z, w4 from, w5 direction -> w1, w2, w3, w4 face. Leaf.
Lmg_target:
    cbnz w0, 1f
    mov w4, w5
    ret
1:  ADR x9, _f2_dirs
    add x10, x9, w5, uxtw #4
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    add w1, w1, w11
    add w2, w2, w12
    add w3, w3, w13
    cmp w0, #1
    b.eq 2f
    add x10, x9, w4, uxtw #4
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    add w1, w1, w11
    add w2, w2, w12
    add w3, w3, w13
    eor w4, w5, #1
2:  ret

; can_spread_into(w0 way, w1 x, w2 y, w3 z, w4 face; x22-x24 the source) -> w0 state there, or -1
Lmg_into:
    stp x29, x30, [sp, #-48]!
    stp w0, w1, [sp, #16]
    stp w2, w3, [sp, #24]
    str w4, [sp, #32]
    mov x0, x19
    bl _dc_get
    str w0, [sp, #36]
    ldr w9, [x21, #MG_SCULK]
    cbz w9, 4f
    ldp w11, w12, [sp, #20]
    ldp w13, w10, [sp, #28]
    GETDIR x10, w11, w12, w13
    SFLAGS 9, 0, x19
    tbnz w9, #20, 8f                ; SFL_SCULKBLOCK
    ldr w9, [sp, #16]
    cmp w9, #2
    b.ne 3f
    ldr w10, [sp, #32]              ; around a corner: not through a full face
    eor w10, w10, #1
    STEP x10, w22, w23, w24
    ldr w4, [sp, #32]
    mov x0, x19
    bl _dc_sturdy
    cbnz w0, 8f
3:  ldr w0, [sp, #36]
    SFLAGS 9, 0, x19
    tbz w9, #16, 31f                ; SFL_FLUID
    tbz w9, #7, 8f                  ; SFL_WATERSRC
31: tbnz w9, #19, 8f                ; SFL_FIRE
    tbnz w9, #9, 5f                 ; SFL_REPLACEABLE
4:  ldr w0, [sp, #36]
    SFLAGS 9, 0, x19
    tbnz w9, #0, 5f                 ; SFL_AIR
    mov w10, #(SFL_WATERBLOCK | SFL_WATERSRC)
    bics wzr, w10, w9
    b.eq 5f
    ldr x9, [x21, #MG_FACES]
    MFBITS 10, 0, x9
    tbnz w10, #31, 8f
5:  ldr w0, [sp, #36]               ; valid_for_placement
    ldr w5, [sp, #32]
    ldr x9, [x21, #MG_FACES]
    MFBITS 10, 0, x9
    tbnz w10, #31, 6f
    lsr w10, w10, w5
    tbnz w10, #0, 8f
6:  ldp w1, w2, [sp, #20]
    ldp w3, w4, [sp, #28]
    mov x0, x19
    bl _f2_attach
    cbz w0, 8f
    ldr w0, [sp, #36]
    b 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- sculk_patch (sculk.rs)
.set SK_REPLWG, 0                   ; BS* sculk_replaceable_world_gen
.set SK_FACES, 8                    ; MF* of the vein. Same place as MG_FACES: Lmg_state serves both
.set SK_REPL, 16                    ; BS* sculk_replaceable
.set SK_INHIB, 24                   ; BS* sculk_growth_inhibitors
.set SK_CHARGES, 32                 ; i32
.set SK_AMOUNT, 36
.set SK_ATTEMPTS, 40
.set SK_GROWTH, 44
.set SK_SPREAD, 48
.set SK_SCULK, 52                   ; u32 states
.set SK_SCULKBLK, 56                ; block id
.set SK_WATER, 60
.set SK_AIR, 64
.set SK_SHRIEKER, 68                ; dry, waterlogged
.set SK_SENSOR, 76
FEATURE "sculk_patch", _sculk_patch_compile, _sculk_patch_place
FN _sculk_patch_compile
    COMPILE 96
    CFGSET "#minecraft:sculk_replaceable_world_gen", SK_REPLWG
    CFGSET "#minecraft:sculk_replaceable", SK_REPL
    CFGSET "#minecraft:sculk_growth_inhibitors", SK_INHIB
    CFGNUM _jd_i32, "charge_count", SK_CHARGES, w0
    CFGNUM _jd_i32, "amount_per_charge", SK_AMOUNT, w0
    CFGNUM _jd_i32, "spread_attempts", SK_ATTEMPTS, w0
    CFGNUM _jd_i32, "growth_rounds", SK_GROWTH, w0
    CFGNUM _jd_i32, "spread_rounds", SK_SPREAD, w0
    CFGST "minecraft:sculk", SK_SCULK
    BLOCKOF 9, 0, 10
    str w9, [x21, #SK_SCULKBLK]
    CFGST "minecraft:water", SK_WATER
    CFGST "minecraft:air", SK_AIR
    CFGST "minecraft:sculk_shrieker[can_summon=true,waterlogged=false]", SK_SHRIEKER
    CFGST "minecraft:sculk_shrieker[can_summon=true,waterlogged=true]", (SK_SHRIEKER + 4)
    CFGST "minecraft:sculk_sensor[waterlogged=false]", SK_SENSOR
    CFGST "minecraft:sculk_sensor[waterlogged=true]", (SK_SENSOR + 4)
    CSTR x0, "minecraft:sculk_vein"
    bl _f2_state
    mov w1, w0
    mov x0, x19
    bl _f2_multiface
    str x0, [x21, #SK_FACES]
    COMPILED

; Offsets of the 18 neighbours that are no corners: x fastest, then y, then z. i8 x, y, z, axes that differ
.section __TEXT,__const
Lsk_around:
    .byte 0,-1,-1,2, -1,0,-1,2, 0,0,-1,1, 1,0,-1,2, 0,1,-1,2
    .byte -1,-1,0,2, 0,-1,0,1, 1,-1,0,2, -1,0,0,1, 1,0,0,1, -1,1,0,2, 0,1,0,1, 1,1,0,2
    .byte 0,-1,1,2, -1,0,1,2, 0,0,1,1, 1,0,1,2, 0,1,1,2
.text

; w9 = 0 other block, 1 sculk, 2 vein for the state in w0; w10 = its faces (0 unless vein). Leaf.
Lsk_kind:
    ldr x9, [x21, #SK_FACES]
    MFBITS 10, 0, x9
    tbnz w10, #31, 1f
    mov w9, #2
    ret
1:  BLOCKOF 9, 0, 10
    ldr w10, [x21, #SK_SCULKBLK]
    cmp w9, w10
    cset w9, eq
    mov w10, #0
    ret

; a cursor
.set CU_X, 0
.set CU_Y, 4
.set CU_Z, 8
.set CU_CHARGE, 12
.set CU_DELAY, 16
.set CU_DECAY, 20
.set CU_FACES, 24                   ; faces the charge came along, -1 none known
.set CU_SIZE, 32
.set CU_MAX, 32
.set SKL_ORIGIN, 0                  ; i32[3]
.set SKL_ROUND, 12
.set SKL_TRY, 16
.set SKL_VEINS, 20
.set SKL_CURS, 32
FN _sculk_patch_place
    PLACE (SKL_CURS + CU_SIZE * CU_MAX)
    stp w22, w23, [sp, #SKL_ORIGIN]
    str w24, [sp, #(SKL_ORIGIN + 8)]
    GET w22, w23, w24
    mov w25, w0
    bl Lsk_kind
    cbnz w9, 2f
    SFLAGS 9, 25, x19
    tbnz w9, #0, 1f                 ; SFL_AIR
    MOV32 w10, (SFL_WATERBLOCK | SFL_FLUIDSRC)
    bics wzr, w10, w9
    b.ne 8f
1:  mov w25, #0                     ; something full beside it?
11: GETDIR x25, w22, w23, w24
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    tbnz w9, #1, 2f                 ; SF_FULLCOLL
    add w25, w25, #1
    cmp w25, #6
    b.lo 11b
8:  RETURN 0
2:  str wzr, [sp, #SKL_ROUND]
Lsk_round:
    ldr w9, [sp, #SKL_ROUND]
    ldp w10, w11, [x21, #SK_GROWTH]
    add w10, w10, w11
    cmp w9, w10
    b.ge 9f
    cmp w9, w11
    cset w9, lt
    str w9, [sp, #SKL_VEINS]
    ldp w25, w10, [x21, #SK_CHARGES] ; one cursor per charge: at most 500 each
    cmp w25, #CU_MAX
    b.gt Lsk_fail
    add x11, sp, #SKL_CURS
    mov w12, w25
    mov w13, #1
    mov w14, #-1
1:  cbz w12, 2f
    stp w22, w23, [x11, #CU_X]
    stp w24, w10, [x11, #CU_Z]
    stp wzr, w13, [x11, #CU_DELAY]
    str w14, [x11, #CU_FACES]
    add x11, x11, #CU_SIZE
    sub w12, w12, #1
    b 1b
2:  str wzr, [sp, #SKL_TRY]
3:  add x26, sp, #SKL_CURS          ; read
    mov x27, x26                    ; keep
    mov w28, w25
    mov w25, #0
4:  cbz w28, 6f
    mov x0, x26
    mov x1, sp
    bl Lsk_update
    ldr w9, [x26, #CU_CHARGE]
    cmp w9, #0
    b.le 5f
    ldp q0, q1, [x26]
    stp q0, q1, [x27], #CU_SIZE
    add w25, w25, #1
5:  add x26, x26, #CU_SIZE
    sub w28, w28, #1
    b 4b
6:  ldr w9, [sp, #SKL_TRY]
    add w9, w9, #1
    str w9, [sp, #SKL_TRY]
    ldr w10, [x21, #SK_ATTEMPTS]
    cmp w9, w10
    b.lt 3b
    ldr w9, [sp, #SKL_ROUND]
    add w9, w9, #1
    str w9, [sp, #SKL_ROUND]
    b Lsk_round
9:  RETURN 1
Lsk_fail:
    mov x0, x19
    bl _dc_fail

; ChargeCursor.update(x0 cursor, x1 SKL_*)
Lsk_update:
    ENTER
    mov x25, x0
    mov x26, x1
    ldr w9, [x25, #CU_DELAY]
    cbz w9, 1f
    sub w9, w9, #1
    str w9, [x25, #CU_DELAY]
    LEAVE
1:  ldp w22, w23, [x25, #CU_X]
    ldr w24, [x25, #CU_Z]
    GET w22, w23, w24
    mov w27, w0                     ; state
    bl Lsk_kind
    mov w28, w9                     ; its kind, kept to the end
    ldr w9, [x26, #SKL_VEINS]
    cbz w9, 2f
    bl Lsk_spreadvein
    cbz w0, 2f
    cmp w28, #1
    b.eq 2f
    GET w22, w23, w24
    mov w27, w0
    bl Lsk_kind
    mov w28, w9
2:  bl Lsk_use
    str w0, [x25, #CU_CHARGE]
    cmp w0, #0
    b.gt 3f
    bl Lsk_leave
    LEAVE
3:  bl Lsk_move                     ; -> w0 1, w1, w2, w3
    cbnz w0, 4f
    str wzr, [x25, #CU_CHARGE]
    bl Lsk_leave
    LEAVE
4:  stp w1, w2, [x25, #CU_X]
    str w3, [x25, #CU_Z]
    bl Lsk_leave
    ldp w1, w2, [x25, #CU_X]
    ldr w3, [x25, #CU_Z]
    mov x0, x19
    bl _dc_get
    bl Lsk_kind
    cbz w9, 5f
    and w10, w10, #63
    str w10, [x25, #CU_FACES]
5:  mov w10, #1
    cbnz w28, 6f
    ldr w10, [x25, #CU_DECAY]
    subs w10, w10, #1
    csel w10, w10, wzr, gt
6:  mov w9, #1
    stp w9, w10, [x25, #CU_DELAY]
    LEAVE

; onDischarged for the cursor's block (w22-w24, state w27, kind w28)
Lsk_leave:
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w27
    cmp w28, #2
    b.eq Lsk_discharge
    ret
; onDischarged of a vein: w1 x, w2 y, w3 z, w4 state. Faces on sculk go; without faces the block goes.
Lsk_discharge:
    ENTER
    mov w22, w1
    mov w23, w2
    mov w24, w3
    ldr x9, [x21, #SK_FACES]
    MFBITS 25, 4, x9
    tbnz w25, #31, 9f
    mov w26, #0
1:  lsr w9, w25, w26
    tbz w9, #0, 2f
    GETDIR x26, w22, w23, w24
    BLOCKOF 9, 0, 10
    ldr w10, [x21, #SK_SCULKBLK]
    cmp w9, w10
    b.ne 2f
    mov w9, #1
    lsl w9, w9, w26
    bic w25, w25, w9
2:  add w26, w26, #1
    cmp w26, #6
    b.lo 1b
    tst w25, #63
    b.eq 3f
    ldr x9, [x21, #SK_FACES]
    add x9, x9, #MF_STATE
    ldr w4, [x9, w25, uxtw #2]
    b 4f
3:  GET w22, w23, w24
    SFLAGS 9, 0, x19
    ldp w10, w11, [x21, #SK_WATER]
    tst w9, #SFL_FLUID
    csel w4, w10, w11, ne
4:  SET w22, w23, w24, w4, 3
9:  LEAVE

; attemptSpreadVein for the cursor's block -> w0
Lsk_spreadvein:
    stp x29, x30, [sp, #-32]!
    cbnz w28, 3f
    ldr w9, [x25, #CU_FACES]
    tbz w9, #31, 1f
    mov w1, w22                     ; no faces known: only into the block itself
    mov w2, w23
    mov w3, w24
    mov w4, w27
    mov w5, #1
    b 4f
1:  cbz w9, 3f
    SFLAGS 10, 27, x19              ; regrow
    tbnz w10, #0, 2f                ; SFL_AIR
    tbz w10, #7, 8f                 ; SFL_WATERSRC
2:  stp w9, wzr, [sp, #16]
    str wzr, [sp, #24]              ; faces left, new faces, direction
21: ldp w9, w10, [sp, #16]
    ldr w4, [sp, #24]
    lsr w9, w9, w4
    tbz w9, #0, 22f
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov x0, x19
    bl _f2_attach
    ldr w4, [sp, #24]
    lsl w9, w0, w4
    ldr w10, [sp, #20]
    orr w10, w10, w9
    str w10, [sp, #20]
22: add w4, w4, #1
    str w4, [sp, #24]
    cmp w4, #6
    b.lo 21b
    ldr w10, [sp, #20]
    cbz w10, 8f
    ldr x9, [x21, #SK_FACES]
    ldr w11, [x9, #MF_PLAIN]
    orr w10, w10, w11
    SFLAGS 11, 27, x19
    ubfx w11, w11, #16, #1          ; SFL_FLUID
    orr w10, w10, w11, lsl #6
    add x9, x9, #MF_STATE
    ldr w4, [x9, w10, uxtw #2]
    SET w22, w23, w24, w4, 3
    mov w0, #1
    b 9f
3:  mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w27
    mov w5, #2
4:  bl Lsk_spreadall
    cmp w0, #0
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; ---- MultifaceSpreader.spreadAll(w1 x, w2 y, w3 z, w4 state, w5 1: same position only, 2: every way) -> w0 count
.set NE_STATES, 0                   ; u32[27], cell (y+1)*9 + (z+1)*3 + (x+1); blocks out of reach are air
.set NE_OPEN, 108                   ; bit per cell: a vein may go there
.set NE_WAY, 112
.set NE_TX, 116                     ; offset of the target
.set NE_TY, 120
.set NE_TZ, 124
.set NE_TFACE, 128
.set NE_SIZE, 144
Lsk_spreadall:
    ENTER NE_SIZE
    mov w22, w1
    mov w23, w2
    mov w24, w3
    str w5, [x29, #160]
    ldr x9, [x21, #SK_FACES]
    MFBITS 25, 4, x9                ; -1: another block, which spreads from every face
    mov w28, #0
    bl Lsk_near
    mov w26, #0                     ; face
1:  ldr w9, [sp, #NE_OPEN]
    cbz w9, 9f
    tbnz w25, #31, 2f
    lsr w9, w25, w26
    tbz w9, #0, 8f
2:  mov w27, #0                     ; direction
3:  eor w9, w26, w27
    cmp w9, #1
    b.ls 7f
    tbnz w25, #31, 4f
    lsr w9, w25, w27
    tbnz w9, #0, 7f
4:  str wzr, [sp, #NE_WAY]
5:  ldr w0, [sp, #NE_WAY]
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, w26
    mov w5, w27
    bl Lmg_target
    stp w1, w2, [sp, #NE_TX]
    stp w3, w4, [sp, #NE_TZ]
    mov w10, w1
    mov w11, w2
    mov w12, w3
    bl Lsk_cell
    ldr w9, [sp, #NE_OPEN]
    lsr w9, w9, w13
    tbz w9, #0, 6f
    ldr w10, [sp, #NE_TFACE]        ; what it would hold on to
    ldp w11, w12, [sp, #NE_TX]
    ldr w13, [sp, #NE_TZ]
    STEP x10, w11, w12, w13
    mov w10, w1
    mov w11, w2
    mov w12, w3
    bl Lsk_cell
    ldr w0, [sp, w13, uxtw #2]
    SFLAGS 9, 0, x19
    tbnz w9, #20, 6f                ; SFL_SCULKBLOCK
    ldr w9, [sp, #NE_WAY]
    cmp w9, #2
    b.ne 51f
    ldr w4, [sp, #NE_TFACE]
    eor w10, w4, #1
    STEP x10, w22, w23, w24
    mov x0, x19
    bl _dc_sturdy
    cbnz w0, 6f
51: ldp w10, w11, [sp, #NE_TX]
    ldp w12, w5, [sp, #NE_TZ]
    bl Lsk_cell
    ldr w4, [sp, w13, uxtw #2]
    add w1, w22, w10
    add w2, w23, w11
    add w3, w24, w12
    bl Lmg_state
    tbz w0, #31, 61f
6:  ldr w9, [sp, #NE_WAY]
    add w9, w9, #1
    str w9, [sp, #NE_WAY]
    ldr w10, [x29, #160]
    cmp w10, #1
    b.eq 7f
    cmp w9, #3
    b.lo 5b
    b 7f
61: str w0, [sp, #NE_WAY]           ; the new vein
    ldp w10, w11, [sp, #NE_TX]
    ldr w12, [sp, #NE_TZ]
    add w1, w22, w10
    add w2, w23, w11
    add w3, w24, w12
    mov x0, x19
    bl _dc_mark
    ldp w10, w11, [sp, #NE_TX]
    ldr w12, [sp, #NE_TZ]
    add w1, w22, w10
    add w2, w23, w11
    add w3, w24, w12
    ldr w4, [sp, #NE_WAY]
    mov w5, #2
    mov x0, x19
    bl _dc_set
    add w28, w28, w0
    bl Lsk_near
7:  add w27, w27, #1
    cmp w27, #6
    b.lo 3b
8:  add w26, w26, #1
    cmp w26, #6
    b.lo 1b
9:  mov w0, w28
    LEAVE
; w13 = cell of the offset w10, w11, w12. Leaf, clobbers nothing else.
Lsk_cell:
    add w13, w11, #1
    add w13, w13, w13, lsl #1
    add w13, w13, w12
    add w13, w13, #1
    add w13, w13, w13, lsl #1
    add w13, w13, w10
    add w13, w13, #1
    ret
; Fills NE_STATES and NE_OPEN of the frame of Lsk_spreadall around w22, w23, w24
Lsk_near:
    stp x29, x30, [sp, #-48]!
    stp x25, x26, [sp, #16]
    stp x27, x28, [sp, #32]
    ldr w28, [x29, #160]            ; how far
    mov w26, #0                     ; cell
    mov w27, #0                     ; open
1:  mov w9, #9
    udiv w10, w26, w9
    msub w11, w10, w9, w26
    mov w9, #3
    udiv w12, w11, w9
    msub w13, w12, w9, w11
    sub w10, w10, #1                ; y
    sub w12, w12, #1                ; z
    sub w13, w13, #1                ; x
    cmp w10, #0
    cneg w9, w10, lt
    cmp w12, #0
    cneg w11, w12, lt
    add w9, w9, w11
    cmp w13, #0
    cneg w11, w13, lt
    add w9, w9, w11
    cmp w9, w28
    ldr w0, [x21, #SK_AIR]
    b.gt 3f
    add w1, w22, w13
    add w2, w23, w10
    add w3, w24, w12
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19                ; takes_vein
    tbz w9, #16, 2f                 ; SFL_FLUID
    tbz w9, #7, 3f                  ; SFL_WATERSRC
2:  tbnz w9, #19, 3f                ; SFL_FIRE
    tst w9, #SFL_REPLACEABLE
    b.ne 22f
    tbnz w9, #0, 22f                ; SFL_AIR
    mov w10, #(SFL_WATERBLOCK | SFL_WATERSRC)
    bics wzr, w10, w9
    b.eq 22f
    ldr x9, [x21, #SK_FACES]
    MFBITS 10, 0, x9
    tbnz w10, #31, 3f
22: mov w9, #1
    lsl w9, w9, w26
    orr w27, w27, w9
3:  add x9, sp, #48
    str w0, [x9, w26, uxtw #2]
    add w26, w26, #1
    cmp w26, #27
    b.lo 1b
    str w27, [sp, #(48 + NE_OPEN)]
    ldp x25, x26, [sp, #16]
    ldp x27, x28, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; attemptUseCharge for the cursor's block -> w0 charge
Lsk_use:
    ENTER
    ldr w27, [x25, #CU_CHARGE]
    cmp w28, #1
    b.eq 2f
    b.hi 1f
    ldr w9, [x25, #CU_DECAY]
    cmp w9, #0
    csel w0, w27, wzr, gt
    LEAVE
1:  ldr w9, [x26, #SKL_VEINS]       ; vein
    cbz w9, 11f
    bl Lsk_putsculk
    cbz w0, 11f
    sub w0, w27, #1
    LEAVE
11: RBOUND #5
    cmp w0, #0
    lsr w9, w27, #1                 ; floor(charge * 0.5)
    csel w0, w9, w27, eq
    LEAVE
2:  RBOUND #5                       ; sculk
    cbnz w0, 8f
    ldp w9, w10, [x26, #SKL_ORIGIN]
    ldr w11, [x26, #(SKL_ORIGIN + 8)]
    sub w9, w22, w9
    sub w10, w23, w10
    sub w11, w24, w11
    mul w9, w9, w9
    madd w9, w10, w10, w9
    madd w25, w11, w11, w9          ; squared distance (the cursor is not needed any more)
    cbz w25, 5f
    bl Lsk_growth
    cbz w0, 5f
    RBOUND #50
    cmp w0, w27
    b.ge 4f
    RBOUND #11
    add x28, x21, #SK_SENSOR
    add x9, x21, #SK_SHRIEKER
    cmp w0, #0
    csel x28, x9, x28, eq
    add w9, w23, #1
    GET w22, w9, w24
    SFLAGS 9, 0, x19
    ubfx x9, x9, #16, #1            ; SFL_FLUID
    ldr w4, [x28, x9, lsl #2]
    add w9, w23, #1
    SET w22, w9, w24, w4, 3
4:  subs w0, w27, #50
    csel w0, w0, wzr, gt
    LEAVE
5:  RBOUND #10
    cbnz w0, 8f
    mov w9, #1                      ; penalty
    cbz w25, 7f
    scvtf d0, w25
    fsqrt d0, d0
    fcvt s0, d0
    fmov s1, #1.0
    fsub s0, s0, s1
    fmul s0, s0, s0
    mov w10, #529                   ; (24 - 1) squared
    scvtf s2, w10
    fdiv s0, s0, s2
    fminnm s0, s1, s0
    scvtf s2, w27
    fmul s0, s2, s0
    fmov s1, #0.5
    fmul s0, s0, s1
    fcvtzs w10, s0
    cmp w10, #1
    csel w9, w10, w9, gt
7:  sub w0, w27, w9
    LEAVE
8:  mov w0, w27
    LEAVE

; canPlaceGrowth above w22, w23, w24 -> w0
Lsk_growth:
    ENTER
    add w9, w23, #1
    GET w22, w9, w24
    SFLAGS 9, 0, x19
    tbnz w9, #0, 1f
    mov w10, #(SFL_WATERBLOCK | SFL_WATERSRC)
    bics wzr, w10, w9
    b.ne 8f
1:  mov w28, #0
    mov w27, #-4                    ; z
2:  mov w26, #0                     ; y
3:  mov w25, #-4                    ; x
4:  add w9, w22, w25
    add w10, w23, w26
    add w11, w24, w27
    GET w9, w10, w11
    ldr x9, [x21, #SK_INHIB]
    BSHAS x9, 0, 10, 11
    b.eq 5f
    add w28, w28, #1
    cmp w28, #3
    b.eq 8f
5:  add w25, w25, #1
    cmp w25, #4
    b.le 4b
    add w26, w26, #1
    cmp w26, #2
    b.le 3b
    add w27, w27, #1
    cmp w27, #4
    b.le 2b
    RETURN 1
8:  RETURN 0

; attemptPlaceSculk for the vein at w22, w23, w24 -> w0
Lsk_putsculk:
    ENTER 32
    mov w9, #0
    mov w10, #1
    stp w9, w10, [sp]
    mov w9, #2
    mov w10, #3
    stp w9, w10, [sp, #8]
    mov w9, #4
    mov w10, #5
    stp w9, w10, [sp, #16]
    GET w22, w23, w24
    bl Lsk_kind
    mov w25, w10                    ; faces
    mov x0, x20
    mov x1, sp
    mov w2, #6
    mov w3, #4
    bl _dc_shuffle
    mov w26, #0
1:  ldr w28, [sp, w26, uxtw #2]
    lsr w9, w25, w28
    tbz w9, #0, 2f
    GETDIR x28, w22, w23, w24
    ldr x9, [x21, #SK_REPLWG]
    BSHAS x9, 0, 10, 11
    b.ne 3f
2:  add w26, w26, #1
    cmp w26, #6
    b.lo 1b
    RETURN 0
3:  STEP x28, w22, w23, w24         ; the block it sits on becomes sculk
    mov w22, w1
    mov w23, w2
    mov w24, w3
    ldr w4, [x21, #SK_SCULK]
    SET w22, w23, w24, w4, 3
    mov w1, w22
    mov w2, w23
    mov w3, w24
    ldr w4, [x21, #SK_SCULK]
    mov w5, #2
    bl Lsk_spreadall
    mov w26, #0
4:  eor w9, w28, #1
    cmp w9, w26
    b.eq 5f
    GETDIR x26, w22, w23, w24
    mov w25, w0
    bl Lsk_kind
    cmp w9, #2
    b.ne 5f
    STEP x26, w22, w23, w24
    mov w4, w25
    bl Lsk_discharge
5:  add w26, w26, #1
    cmp w26, #6
    b.lo 4b
    RETURN 1

; getValidMovementPos from w22, w23, w24; x26 SKL_* -> w0 1 and w1, w2, w3, or 0
Lsk_move:
    ENTER 96
    mov w9, #0
1:  str w9, [sp, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #18
    b.lo 1b
    mov x0, x20
    mov x1, sp
    mov w2, #18
    mov w3, #4
    bl _dc_shuffle
    str wzr, [sp, #92]              ; 1: found
    mov w25, #0
2:  ldr w9, [sp, w25, uxtw #2]
    ADR x10, Lsk_around
    add x28, x10, x9, lsl #2        ; the step
    ldrsb w9, [x28]
    ldrsb w10, [x28, #1]
    ldrsb w11, [x28, #2]
    add w9, w22, w9
    add w10, w23, w10
    add w11, w24, w11
    stp w9, w10, [sp, #72]
    str w11, [sp, #80]
    ldr w12, [x26, #SKL_ORIGIN]
    ldr w13, [x26, #(SKL_ORIGIN + 8)]
    sub w12, w12, w9
    sub w13, w13, w11
    mul w12, w12, w12
    madd w12, w13, w13, w12
    cmp w12, #144
    b.gt 7f
    GET w9, w10, w11
    bl Lsk_kind
    cbz w9, 7f
    stp w9, w10, [sp, #84]
    bl Lsk_free
    cbz w0, 7f
    ldp w9, w10, [sp, #72]          ; the best one so far
    ldr w11, [sp, #80]
    stp w9, w10, [x29, #160]
    str w11, [x29, #168]
    mov w9, #1
    str w9, [sp, #92]
    ldp w9, w27, [sp, #84]
    cmp w9, #2
    b.ne 7f
    str wzr, [sp, #84]              ; a vein with something left to eat ends the search
3:  ldr w10, [sp, #84]
    lsr w9, w27, w10
    tbz w9, #0, 4f
    ldp w11, w12, [sp, #72]
    ldr w13, [sp, #80]
    GETDIR x10, w11, w12, w13
    ldr x9, [x21, #SK_REPL]
    BSHAS x9, 0, 10, 11
    b.ne 8f
4:  ldr w10, [sp, #84]
    add w10, w10, #1
    str w10, [sp, #84]
    cmp w10, #6
    b.lo 3b
7:  add w25, w25, #1
    cmp w25, #18
    b.lo 2b
8:  ldr w0, [sp, #92]
    ldp w1, w2, [x29, #160]
    ldr w3, [x29, #168]
    LEAVE

; isMovementUnobstructed: from w22, w23, w24 by the step at x28 -> w0
Lsk_free:
    stp x29, x30, [sp, #-32]!
    ldrb w9, [x28, #3]
    mov w0, #1
    cmp w9, #1
    b.eq 9f
    ldrsb w9, [x28]
    ldrsb w10, [x28, #1]
    ldrsb w11, [x28, #2]
    mov w12, #5                     ; x: west 4, east 5
    sub w12, w12, w9, lsr #31
    lsr w13, w10, #31               ; y: down 0, up 1
    eor w13, w13, #1
    lsr w14, w11, #31               ; z: north 2, south 3
    eor w14, w14, #3
    cmp w9, #0
    csel w15, w13, w12, eq          ; first of the two axes
    cmp w11, #0
    csel w16, w13, w14, eq          ; second
    str w16, [sp, #16]
    mov w10, w15
    bl 1f
    cbnz w0, 9f
    ldr w10, [sp, #16]
    bl 1f
9:  ldp x29, x30, [sp], #32
    ret
1:  str x30, [sp, #-16]!            ; 1 when the block in direction w10 has no full face towards us
    eor w4, w10, #1
    STEP x10, w22, w23, w24
    mov x0, x19
    bl _dc_sturdy
    eor w0, w0, #1
    ldr x30, [sp], #16
    ret

; ---------------------------------------------------------------- fossil (structure/features.rs, over template.s)
.set FO_PROCS, 0                    ; PLI* of the bones, of the ore over them
.set FO_MAX, 16                     ; i32 max_empty_corners_allowed
.set FO_N, 20
.set FO_LIST, 24                    ; {TPL* bones, TPL* ore}
FEATURE "fossil", _fossil_compile, _fossil_place
FN _fossil_compile
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "fossil_structures"
    bl _jd_need
    mov x22, x0
    mov x0, x20
    CSTR x1, "overlay_structures"
    bl _jd_need
    mov x23, x0
    ldr w24, [x22, #JN_COUNT]
    ldr w9, [x23, #JN_COUNT]
    cbz w24, 8f
    cmp w9, w24
    b.ne 8f
    lsl w1, w24, #4
    add w1, w1, #FO_LIST
    mov x0, x19
    bl _fc_alloc
    mov x21, x0
    str w24, [x21, #FO_N]
    add x25, x21, #FO_LIST
    ldr x22, [x22, #JN_CHILD]
    ldr x23, [x23, #JN_CHILD]
1:  mov x0, x22
    bl _f2_tpl
    str x0, [x25], #8
    mov x0, x23
    bl _f2_tpl
    str x0, [x25], #8
    ldr x22, [x22, #JN_NEXT]
    ldr x23, [x23, #JN_NEXT]
    subs w24, w24, #1
    b.ne 1b
    mov x0, x20
    CSTR x1, "fossil_processors"
    bl _jd_need
    CSTR x1, "(processors inside a fossil)"
    bl _f2_procs
    str x0, [x21, #FO_PROCS]
    mov x0, x20
    CSTR x1, "overlay_processors"
    bl _jd_need
    CSTR x1, "(processors inside a fossil)"
    bl _f2_procs
    str x0, [x21, #FO_PROCS+8]
    mov x0, x20
    CSTR x1, "max_empty_corners_allowed"
    bl _jd_get
    cbz x0, 2f
    bl _jd_i32
    str w0, [x21, #FO_MAX]
2:  COMPILED
8:  CSTR x0, "features: a fossil's structure lists do not match"
    bl _rt_panic

FN _fossil_place
    PLACE 144
    RBOUND 4
    mov w25, w0                     ; rotation
    ldr w1, [x21, #FO_N]
    RBOUND w1
    add x26, x21, #FO_LIST
    add x26, x26, x0, lsl #4        ; x26 = the pair
    ldr x0, [x26]
    mov w1, w25
    bl _tpl_size
    stp w0, w2, [sp, #136]
    sub w27, w22, w0, lsr #1        ; low corner
    sub w28, w24, w2, lsr #1
    stp w27, w28, [sp, #96]
    ; the lowest ground under it
    add w9, w27, w0
    add w10, w28, w2
    stp w9, w10, [sp, #128]
1:  mov w1, #PH_FLOOR_WG
    mov w2, w27
    mov w3, w28
    mov x0, x19
    bl _dc_heightat
    cmp w0, w23
    csel w23, w0, w23, lt
    add w28, w28, #1
    ldr w9, [sp, #132]
    cmp w28, w9
    b.lt 1b
    ldr w28, [sp, #100]
    add w27, w27, #1
    ldr w9, [sp, #128]
    cmp w27, w9
    b.lt 1b
    RBOUND 10
    sub w9, w23, #15
    sub w9, w9, w0
    ldr w10, [x19, #DW_MINY]
    add w10, w10, #10
    cmp w9, w10
    csel w9, w9, w10, gt
    ldp w27, w28, [sp, #96]
    stp w27, w9, [sp, #96]
    str w28, [sp, #104]
    ; TP
    movi v0.2d, #0
    stp q0, q0, [sp]
    stp q0, q0, [sp, #32]
    stp q0, q0, [sp, #64]
    ldr x9, [x26]
    ldrh w4, [x9, #TPL_SIZE]
    ldrh w5, [x9, #TPL_SIZE+4]
    add x0, sp, #TP_POS
    add x1, sp, #96
    mov w2, #0
    mov w3, w25
    bl _tpl_zero
    ldr x9, [sp, #TP_POS]
    ldr w10, [sp, #TP_POS+8]
    stur x9, [sp, #TP_REF]
    str w10, [sp, #TP_REF+8]
    ; corners in the open
    add x0, sp, #96
    ldr x1, [x26]
    add x2, sp, #TP_POS
    mov w3, w25
    mov x4, #0
    mov w5, #0
    bl _tpl_box
    mov w27, #0                     ; corner
    mov w28, #0                     ; open ones
2:  add x9, sp, #96
    add x10, sp, #108
    tst w27, #1
    csel x11, x9, x10, eq
    ldr w1, [x11]
    tst w27, #2
    csel x11, x9, x10, eq
    ldr w2, [x11, #4]
    tst w27, #4
    csel x11, x9, x10, eq
    ldr w3, [x11, #8]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    MOV32 w10, 0x400001
    tst w9, w10
    cinc w28, w28, ne
    add w27, w27, #1
    cmp w27, #8
    b.lo 2b
    ldr w9, [x21, #FO_MAX]
    cmp w28, w9
    b.gt 8f
    ; the chunk and one around it
    and w9, w22, #~15
    and w10, w24, #~15
    ldp w11, w12, [x19, #DW_MINY]
    sub w12, w12, #1
    sub w13, w9, #16
    sub w14, w10, #16
    add w9, w9, #31
    add w10, w10, #31
    add x15, sp, #TP_BOX
    stp w13, w11, [x15]
    stp w14, w9, [x15, #8]
    stp w12, w10, [x15, #16]
    strb w25, [sp, #TP_ROT]
    mov w9, #(TPF_WET | TPF_BOX)
    strb w9, [sp, #TP_FLAGS]
    mov w9, #260
    str w9, [sp, #TP_UPD]
    str x20, [sp, #TP_RAND]
    mov x27, #0
3:  mov x0, sp
    ldr x1, [x21, x27, lsl #3]      ; FO_PROCS
    bl _tpl_use
    mov x0, x19
    ldr x1, [x26, x27, lsl #3]
    mov x2, sp
    bl _tpl_place
    add x27, x27, #1
    cmp x27, #2
    b.lo 3b
    RETURN 1
8:  RETURN 0
