; Biome colours as in Horizon (biome.rs, mesher.rs Tints, game.rs around the camera): grass, foliage, dry foliage
; and water blended over the biome blend, and the sky, fog and water fog around the camera. The colours are the
; player's own pack's; tools/pack has already put grass and foliage through the colormaps and the biome's rule.
; A column's CH_BIOME is one of our BIOME_*, or BC_PACK + a biome id of the pack.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"

.set BC_PACK, 10            ; CH_BIOME from here on: biome id of the pack + BC_PACK
.set BC_MAXR, 7
.set BI_GRASS2, 40          ; u32 swamp grass where the noise is low
.set BI_DRY, 44             ; u32
.set BIF_SWAMP, 4

; Planes of _mesh_set_tints, then what only the camera needs
.set RES_GRASS, 0
.set RES_FOLIAGE, 1
.set RES_WATER, 2
.set RES_DRY, 3
.set RES_GRASS2, 4
.set RES_SKY, 5             ; from here on 0xRRGGBB
.set RES_FOG, 6
.set RES_WATERFOG, 7
.set NRES, 8

.zerofill __DATA,__bss,cols,NRES*1024,4     ; u32[NRES][256] by CH_BIOME, the planes as bytes red, green, blue, 255
.zerofill __DATA,__bss,swamp,256,4          ; u8: grass follows the noise
.zerofill __DATA,__bss,ends,1024,4          ; f32: the biome's share of the water fog's 96 blocks
.zerofill __DATA,__bss,noise,PN_SIZE,4      ; BIOME_INFO_NOISE
.zerofill __DATA,__bss,fixed,1024,4         ; u32[256] by TINT_*
.zerofill __DATA,__bss,vision,4,2           ; ticks the eye has been in water, 0..600
.section __DATA,__data
.p2align 2
blend: .long 2                              ; biomeBlendRadius

.section __TEXT,__const
.p2align 3
c_noise: .double 0.0225, -0.1
kernel: .double 0, 1, 4, 6, 4, 1, 0         ; GaussianSampler
res_field: .byte BI_GRASS, BI_FOLIAGE, BI_WATER, BI_DRY, BI_GRASS2, BI_SKY, BI_FOG, BI_WATERFOG
names:                                      ; BIOME_*, as in spawn.s
    .asciz "minecraft:ocean"
    .asciz "minecraft:beach"
    .asciz "minecraft:plains"
    .asciz "minecraft:forest"
    .asciz "minecraft:birch_forest"
    .asciz "minecraft:taiga"
    .asciz "minecraft:desert"
    .asciz "minecraft:snowy_plains"
    .asciz "minecraft:windswept_hills"
    .asciz "minecraft:swamp"
.text

; _bc_init(void) -> 0, or -1 without biomes in the pack: the mesher keeps the colours of the plains. After
; _pack_open, on the main thread, before the first mesh job.
FN _bc_init
    ENTER 64
    str wzr, [sp, #56]
    mov w0, #SEC_BIOMES
    add x1, sp, #48
    bl _pack_sec
    cbz x0, 9f
    mov x19, x0
    ldr x9, [sp, #48]
    mov x10, #BI_SIZE
    udiv x20, x9, x10               ; biomes
    ADR x0, names+32                ; plains stands in for what the pack lacks
    bl _biome_find
    tbnz w0, #31, 9f
    mov w24, w0
    bl maps_open
    ADR x21, names
    ADR x22, cols
    mov w23, #0
1:  sub w0, w23, #BC_PACK
    cmp w23, #BC_PACK
    b.hs 2f
    mov x0, x21
    bl _biome_find
    mov w25, w0
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    mov w0, w25
2:  cmp w0, w20
    csel w0, w0, w24, lo
    add x9, x19, x0, lsl #6         ; BI_SIZE
.if BI_SIZE - 64
    .error "BI_SIZE is not 64"
.endif
    ldr w10, [x9, #BI_FLAGS]
    ubfx w10, w10, #2, #1           ; BIF_SWAMP
    ADR x11, swamp
    strb w10, [x11, w23, uxtw]
    ADR x11, res_field
    add x12, x22, w23, uxtw #2
    mov w13, #0
3:  ldrb w14, [x11, w13, uxtw]
    ldr w14, [x9, x14]
    cmp w13, #RES_SKY
    b.hs 4f
    rev w14, w14                    ; 0xRRGGBB to bytes red, green, blue, 255
    lsr w14, w14, #8
    orr w14, w14, #0xff000000
4:  str w14, [x12]
    add x12, x12, #1024
    add w13, w13, #1
    cmp w13, #NRES
    b.ne 3b
    ADR x10, cm_on
    ldr w10, [x10]
    cbz w10, 31f
    mov x26, x9
    mov x0, x9
    mov w1, w23
    bl recolour
    mov x9, x26
31: ldr w0, [x9, #BI_NAME]
    bl water_end
    ADR x9, ends
    str s0, [x9, w23, uxtw #2]
    add w23, w23, #1
    cmp w23, #256
    b.ne 1b
    bl maps_close
    ; SimplexNoise(LegacyRandom(2345)) whose offsets are drawn but not used
    mov x0, sp
    mov x1, #2345
    mov w2, #1
    bl _gr_seed
    ADR x0, noise
    mov x1, sp
    movi d0, #0
    bl _pn_init
    ; Tints that no biome changes; the entries of the biome tints are not looked at
    ADR x20, fixed
    mov w19, #0
5:  mov w0, w19
    bl _model_tint_rgb
    rev w0, w0
    lsr w0, w0, #8
    orr w0, w0, #0xff000000
    str w0, [x20, w19, uxtw #2]
    add w19, w19, #1
    cmp w19, #256
    b.ne 5b
    ADR x0, _bc_plane
    ADR x1, fixed
    bl _mesh_set_tints
    mov x0, #0
    LEAVE
9:  mov x0, #-1
    LEAVE

; _bc_colours() -> x0 u32[NRES][256], for tests
FN _bc_colours
    ADR x0, cols
    ret

; ---- colour maps of resource packs. tools/pack has read the game's own; a pack's change what no biome sets itself
.zerofill __DATA,__bss,cm_on,4,2                ; one of them is there
.zerofill __DATA,__bss,cm_px,32,3               ; RGBA by RES_GRASS, RES_FOLIAGE, -, RES_DRY, or 0
.zerofill __DATA,__bss,cm_n,32,3                ; its texels
.section __DATA,__const
.p2align 3
cm_tab:                                         ; file, the key in the biome's effects, colour past the map's end
    .quad cm_f0, cm_k0, 0xff00ff
    .quad cm_f1, cm_k1, 0x48b518
    .quad 0, 0, 0
    .quad cm_f3, cm_k3, 0x5d4930
.section __TEXT,__cstring,cstring_literals
cm_f0: .asciz "assets/minecraft/textures/colormap/grass.png"
cm_f1: .asciz "assets/minecraft/textures/colormap/foliage.png"
cm_f3: .asciz "assets/minecraft/textures/colormap/dry_foliage.png"
cm_k0: .asciz "effects|grass_color"
cm_k1: .asciz "effects|foliage_color"
cm_k3: .asciz "effects|dry_foliage_color"
; Where respack.s is not in the build
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
cm_filler:
    nop
.globl _rp_active
.weak_definition _rp_active
_rp_active:
    mov w0, #0
    ret
.globl _rp_image
.weak_definition _rp_image
_rp_image:
    mov x0, #0
    ret
.text
.p2align 2
maps_open:
    ENTER 16
    ADR x19, cm_on
    str wzr, [x19]
    bl _rp_active
    cbz w0, 9f
    ADR x20, cm_tab
    ADR x21, cm_px
    ADR x22, cm_n
    mov w23, #4
1:  ldr x0, [x20], #24
    cbz x0, 2f
    mov x1, sp
    add x2, sp, #4
    bl _rp_image
    str x0, [x21]
    cbz x0, 2f
    ldp w9, w10, [sp]
    umull x9, w9, w10
    str x9, [x22]
    mov w9, #1
    str w9, [x19]
2:  add x21, x21, #8
    add x22, x22, #8
    subs w23, w23, #1
    b.ne 1b
9:  LEAVE
maps_close:
    ENTER
    ADR x19, cm_px
    mov w20, #4
1:  ldr x0, [x19]
    str xzr, [x19], #8
    bl _free
    subs w20, w20, #1
    b.ne 1b
    LEAVE

; recolour(x0 BI*, w1 its CH_BIOME): grass, foliage and dry foliage from the packs' maps (biome.rs from_json, sample)
.set RC_JV, 0
.set RC_LEN, 40
.set RC_TEXT, 48
recolour:
    ENTER 224
    mov x19, x0
    mov w20, w1
    ldr w0, [x19, #BI_NAME]
    bl _pack_str
    mov x21, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x21, x21, x0, eq
    add x0, sp, #RC_TEXT
    mov x1, #160
    CSTR x2, "worldgen/biome/%s"
    sub sp, sp, #16
    str x21, [sp]
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #RC_TEXT
    add x1, sp, #RC_LEN
    bl _json_file
    cbz x0, 9f
    mov x21, x0
    ; the place in a map (GrassColor.get)
    ldp s0, s1, [x19, #BI_TEMP]     ; and BI_DOWNFALL
    movi d2, #0
    fmov s3, #1.0
    fmaxnm s0, s0, s2
    fminnm s0, s0, s3
    fmaxnm s1, s1, s2
    fminnm s1, s1, s3
    fcvt d0, s0
    fcvt d1, s1
    fmul d1, d1, d0
    fmov d3, #1.0
    MOV64 x9, 0x406fe00000000000    ; 255
    fmov d4, x9
    fsub d0, d3, d0
    fmul d0, d0, d4
    fsub d1, d3, d1
    fmul d1, d1, d4
    fcvtzs w9, d0
    fcvtzs w10, d1
    orr w22, w9, w10, lsl #8
    mov w23, #0
1:  ADR x24, cm_px
    ldr x24, [x24, w23, uxtw #3]
    cbz x24, 8f
    ADR x25, cm_tab
    mov w9, #24
    umaddl x25, w23, w9, x25
    mov x0, x21
    ldr x1, [sp, #RC_LEN]
    ldr x2, [x25, #8]
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.eq 8f                         ; the biome has its own
    ldr w26, [x25, #16]
    ADR x9, cm_n
    ldr x9, [x9, w23, uxtw #3]
    cmp x22, x9
    b.hs 2f
    ldr w26, [x24, w22, uxtw #2]    ; bytes red, green, blue
    rev w26, w26
    lsr w26, w26, #8
2:  cbnz w23, 4f
    mov x0, x21                     ; grass: the biome's modifier
    ldr x1, [sp, #RC_LEN]
    CSTR x2, "effects|grass_color_modifier"
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 4f
    ldr x9, [sp, #RC_JV+JV_PTR]
    ldrb w10, [x9]
    cmp w10, #'"'
    cinc x9, x9, eq
    ldrb w10, [x9]
    cmp w10, #'s'
    b.eq 8f                         ; swamp has two fixed colours
    cmp w10, #'d'
    b.ne 4f
    MOV32 w9, 0xfefefe              ; dark_forest
    and w26, w26, w9
    MOV32 w9, 0x28340a
    add w26, w26, w9
    lsr w26, w26, #1
4:  rev w26, w26
    lsr w26, w26, #8
    orr w26, w26, #0xff000000
    ADR x9, cols
    add x9, x9, x23, lsl #10
    str w26, [x9, w20, uxtw #2]
8:  add w23, w23, #1
    cmp w23, #4
    b.lo 1b
9:  LEAVE

; water_end(w0 name in the pack) -> s0: visual/water_fog_end_distance of the biome when it multiplies, else 1
.set WE_JV, 0
.set WE_LEN, 40
.set WE_TEXT, 48
.p2align 2
water_end:
    stp x29, x30, [sp, #-256]!
    mov x29, sp
    str x19, [sp, #240]
    bl _pack_str
    mov x19, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x19, x19, x0, eq
    sub sp, sp, #16
    str x19, [sp]
    add x0, x29, #16+WE_TEXT
    mov x1, #160
    CSTR x2, "worldgen/biome/%s"
    bl _snprintf
    add sp, sp, #16
    add x0, x29, #16+WE_TEXT
    add x1, x29, #16+WE_LEN
    bl _json_file
    cbz x0, 1f
    mov x19, x0
    ldr x1, [x29, #16+WE_LEN]
    CSTR x2, "attributes|minecraft:visual/water_fog_end_distance|modifier"
    add x3, x29, #16+WE_JV
    bl _json_find
    cmp w0, #1
    b.ne 1f
    ldr x0, [x29, #16+WE_JV+JV_PTR]
    ldrb w9, [x0]
    cmp w9, #'"'
    cinc x0, x0, eq
    CSTR x1, "multiply"
    mov x2, #8
    bl _memcmp
    cbnz w0, 1f
    mov x0, x19
    ldr x1, [x29, #16+WE_LEN]
    CSTR x2, "attributes|minecraft:visual/water_fog_end_distance|argument"
    add x3, x29, #16+WE_JV
    bl _json_find
    cmp w0, #1
    b.ne 1f
    ldr x0, [x29, #16+WE_JV+JV_PTR]
    mov x1, #0
    bl _strtof
    b 2f
1:  fmov s0, #1.0
2:  ldr x19, [sp, #240]
    ldp x29, x30, [sp], #256
    ret

; _bc_set_blend(w0 radius 0..7) -> w0 1 if that is new: _stream_remesh_all follows. Main thread.
FN _bc_set_blend
    mov w9, #BC_MAXR
    cmp w0, w9
    csel w0, w0, w9, ls
    ADR x9, blend
    ldr w10, [x9]
    str w0, [x9]
    cmp w0, w10
    cset w0, ne
    ret

; swamp_low(d0 block x, d1 block z) -> flags lt where swamp grass has its second colour
.p2align 2
swamp_low:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, c_noise
    ldr d2, [x9]
    fmul d0, d0, d2
    fmul d1, d1, d2
    ADR x0, noise
    bl _simplex_get2
    ADR x9, c_noise
    ldr d1, [x9, #8]
    fcmp d0, d1
    cset w9, mi
    cmp w9, #1                      ; eq = low
    ldp x29, x30, [sp], #16
    ret

; _bc_plane(chunk *n[9], w1 plane, u32 out[256], w3 world y): ClientLevel.calculateBlockTint for a layer: the mean
; of the (2r+1)^2 colours around each block, every channel summed and divided. Any thread. While a column has
; one biome the height does not matter; with a biome per 4x4x4 cell only the filling of BP_BIO changes.
.set BP_BIO, 0              ; u8[30][48]: rows z = -r.., x = -16..31
.set BP_COL, 30*48          ; u16[4][30]: one row of colours
.set BP_SUM, BP_COL + 240   ; u16[4][16][30]: sums along x
.set BP_KEEP, BP_SUM + 30*128 ; u32
.set BP_SIZE, BP_KEEP + 16
FN _bc_plane
    ENTER BP_SIZE
    mov x19, x0
    mov w20, w1
    mov x21, x2
    ADR x9, blend
    ldr w22, [x9]                   ; r
    lsl w23, w22, #1
    add w23, w23, #16               ; side of the square that counts
    ; Biomes
    mov x10, sp
    neg w11, w22
    mov w12, w23
1:  asr w13, w11, #4                ; -1, 0, 1
    add w13, w13, #1
    add w13, w13, w13, lsl #1
    add x13, x19, w13, uxtw #3
    ldp x14, x15, [x13]
    ldr x16, [x13, #16]
    and w17, w11, #15
    lsl w17, w17, #4
    add w17, w17, #CH_BIOME
    ldr q0, [x14, x17]
    ldr q1, [x15, x17]
    ldr q2, [x16, x17]
    stp q0, q1, [x10], #32
    str q2, [x10], #16
    add w11, w11, #1
    subs w12, w12, #1
    b.ne 1b
    ; One biome everywhere: its colour, unless that changes from block to block
    mov w9, #16
    sub w9, w9, w22
    add x24, sp, x9                 ; first biome that counts
    ldrb w25, [x24]
    dup v0.16b, w25
    movi v1.2d, #0
    mov x10, x24
    lsl w11, w22, #1
    mov w12, w23
2:  ldr q2, [x10]
    ldr q3, [x10, x11]
    eor v2.16b, v2.16b, v0.16b
    eor v3.16b, v3.16b, v0.16b
    orr v1.16b, v1.16b, v2.16b
    orr v1.16b, v1.16b, v3.16b
    add x10, x10, #48
    subs w12, w12, #1
    b.ne 2b
    ADR x26, cols
    add x26, x26, x20, lsl #10      ; colours of the plane
    umaxv b1, v1.16b
    fmov w9, s1
    cbnz w9, 4f
    cbnz w20, 3f
    ADR x9, swamp
    ldrb w9, [x9, x25]
    cbnz w9, 4f
3:  ldr w9, [x26, x25, lsl #2]
    dup v0.4s, w9
    mov w10, #16
31: stp q0, q0, [x21], #32
    stp q0, q0, [x21], #32
    subs w10, w10, #1
    b.ne 31b
    LEAVE
    ; Sums along x, row by row
4:  ldr x9, [x19, #4*8]
    ldp w10, w11, [x9]              ; CH_X, CH_Z
    lsl w10, w10, #4
    lsl w11, w11, #4
    sub w10, w10, w22
    sub w11, w11, w22
    scvtf d8, w10                   ; block x and z of the first biome
    scvtf d9, w11
    fmov d11, #1.0
    add x27, sp, #BP_SUM
    mov w28, w23
5:  add x19, sp, #BP_COL            ; the chunks are done with
    mov w25, #0
    fmov d10, d8
6:  ldrb w9, [x24, x25]
    ldr w0, [x26, x9, lsl #2]
    cbnz w20, 7f
    ADR x10, swamp
    ldrb w10, [x10, x9]
    cbz w10, 7f
    str w9, [sp, #BP_KEEP]
    fmov d0, d10
    fmov d1, d9
    bl swamp_low
    ldr w9, [sp, #BP_KEEP]
    ldr w0, [x26, x9, lsl #2]
    b.ne 7f
    add x10, x26, #RES_GRASS2*1024
    ldr w0, [x10, x9, lsl #2]
7:  fmov s0, w0
    ushll v0.8h, v0.8b, #0
    str d0, [x19, x25, lsl #3]
    fadd d10, d10, d11
    add w25, w25, #1
    cmp w25, w23
    b.ne 6b
    fadd d9, d9, d11
    add x24, x24, #48
    ; A window of 2r+1 colours slides along the row
    movi v0.2d, #0
    mov w9, #0
    lsl w10, w22, #1
8:  ldr d1, [x19, x9, lsl #3]
    add v0.4h, v0.4h, v1.4h
    add w9, w9, #1
    cmp w9, w10
    b.ls 8b
    add x10, x19, x9, lsl #3        ; enters
    mov x11, x19                    ; leaves
    mov w12, #15
9:  str d0, [x27], #8
    cbz w12, 10f
    ldr d1, [x10], #8
    ldr d2, [x11], #8
    add v0.4h, v0.4h, v1.4h
    sub v0.4h, v0.4h, v2.4h
    sub w12, w12, #1
    b 9b
10: subs w28, w28, #1
    b.ne 5b
    ; The same along z, two blocks at a time, then the mean. 225 * 255 still fits 16 bits, and the quotient of
    ; such whole numbers never rounds up to the next one.
    lsl w9, w22, #1
    add w9, w9, #1
    mul w10, w9, w9
    ucvtf s7, w10
    dup v7.4s, v7.s[0]
    mov w12, #8
    add x13, sp, #BP_SUM
11: movi v0.2d, #0
    mov x10, x13
    mov w14, w9
12: ldr q1, [x10]
    add v0.8h, v0.8h, v1.8h
    add x10, x10, #128
    subs w14, w14, #1
    b.ne 12b
    mov x11, x13
    mov x15, x21
    mov w14, #16
13: ushll v2.4s, v0.4h, #0
    ushll2 v3.4s, v0.8h, #0
    ucvtf v2.4s, v2.4s
    ucvtf v3.4s, v3.4s
    fdiv v2.4s, v2.4s, v7.4s
    fdiv v3.4s, v3.4s, v7.4s
    fcvtzu v2.4s, v2.4s
    fcvtzu v3.4s, v3.4s
    xtn v2.4h, v2.4s
    xtn2 v2.8h, v3.4s
    xtn v2.8b, v2.8h
    str d2, [x15], #64
    subs w14, w14, #1
    b.eq 14f
    ldr q1, [x10], #128
    ldr q3, [x11], #128
    add v0.8h, v0.8h, v1.8h
    sub v0.8h, v0.8h, v3.8h
    b 13b
14: add x13, x13, #16
    add x21, x21, #8
    subs w12, w12, #1
    b.ne 11b
    LEAVE

; column_biome(w0 block x, w1 block z) -> w0 CH_BIOME, plains where no chunk is
.p2align 2
column_biome:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    asr w0, w0, #4
    asr w1, w1, #4
    bl _world_get_chunk
    ldp w9, w10, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz x0, 1f
    and w9, w9, #15
    bfi w9, w10, #4, #4
    add x0, x0, #CH_BIOME
    ldrb w0, [x0, w9, uxtw]
    ret
1:  mov w0, #BIOME_PLAINS
    ret

; _bc_tint(w0 x, w1 y, w2 z, w3 TINT_*) -> w0 0xRRGGBB of a block in the world: a biome tint blended as in its mesh,
; else what _model_tint_rgb says. For particles, falling blocks and the like. Main thread, after _bc_init.
FN _bc_tint
    sub w9, w3, #1
    cmp w9, #TINT_DRYFOLIAGE-1
    b.hi 1f
    mov w10, #0x27                  ; grass, foliage, water, dry foliage
    lsr w10, w10, w9
    tbnz w10, #0, 2f
1:  mov w0, w3
    b _model_tint_rgb
2:  ENTER
    mov w19, w0
    mov w20, w2
    mov w10, #3
    cmp w9, w10
    csel w21, w9, w10, lo           ; plane
    ADR x9, blend
    ldr w22, [x9]
    mov w25, #0                     ; sums of red, green, blue
    mov w26, #0
    mov w27, #0
    neg w23, w22
3:  neg w24, w22
4:  add w0, w19, w24
    add w1, w20, w23
    bl column_biome
    mov w28, w0
    ADR x9, cols
    add x9, x9, x21, lsl #10
    cbnz w21, 5f
    ADR x10, swamp
    ldrb w10, [x10, w28, uxtw]
    cbz w10, 5f
    add w0, w19, w24
    add w1, w20, w23
    scvtf d0, w0
    scvtf d1, w1
    bl swamp_low
    ADR x9, cols
    add x10, x9, #RES_GRASS2*1024
    csel x9, x10, x9, eq
5:  ldr w9, [x9, w28, uxtw #2]
    and w10, w9, #255
    add w25, w25, w10
    ubfx w10, w9, #8, #8
    add w26, w26, w10
    ubfx w10, w9, #16, #8
    add w27, w27, w10
    add w24, w24, #1
    cmp w24, w22
    b.le 4b
    add w23, w23, #1
    cmp w23, w22
    b.le 3b
    lsl w9, w22, #1
    add w9, w9, #1
    mul w9, w9, w9
    udiv w25, w25, w9
    udiv w26, w26, w9
    udiv w0, w27, w9
    orr w0, w0, w26, lsl #8
    orr w0, w0, w25, lsl #16
    LEAVE

; _bc_tick(w0 the eye is in water, w1 spectator): LocalPlayer.aiStep's water vision. Once per game tick.
FN _bc_tick
    ADR x9, vision
    ldr w10, [x9]
    mov w11, #10
    cmp w1, #0
    csinc w12, w11, wzr, ne
    add w12, w10, w12
    mov w13, #600
    cmp w12, w13
    csel w12, w12, w13, lo
    subs w10, w10, w11
    csel w10, w10, wzr, hs
    cmp w0, #0
    csel w10, w12, w10, ne
    str w10, [x9]
    ret

; _bc_camera(f64 eye[3], float out[12]): the colours of the biomes around the eye, 0..1 each: [0] sky, [4] fog,
; [8] water fog as bright as the eye has got used to it, [11] where the water fog ends (it starts at -8; swamps end it sooner).
; Horizon's gaussian_weights and blend_rgb: 6x6x6 cells of 4 blocks. The weights along y add up to 16 at any
; height, so columns with one biome need no third loop. Main thread, once per frame.
.set BC_WT, 0               ; f64[32]: weights of the biomes met, in order
.set BC_ID, 256             ; u8[32]
.set BC_SIZE, 304
FN _bc_camera
    ENTER BC_SIZE
    mov x19, x1
    mov x20, x0
    ldr d0, [x20]
    ldr d1, [x20, #16]
    fcvtms w0, d0
    fcvtms w1, d1
    bl column_biome                 ; the water's range is that of the eye's own biome
    ADR x9, ends
    ldr s12, [x9, w0, uxtw #2]
    ldr d0, [x20]
    ldr d1, [x20, #16]
    fmov d2, #0.25
    fmov d3, #0.5
    fmul d0, d0, d2
    fmul d1, d1, d2
    fsub d0, d0, d3
    fsub d1, d1, d3
    fcvtms w20, d0
    fcvtms w21, d1
    scvtf d2, w20
    scvtf d3, w21
    fsub d8, d0, d2                 ; how far into the cell
    fsub d9, d1, d3
    mov w22, #0                     ; biomes met
    ADR x26, kernel
    mov w23, #0                     ; z
1:  add x9, x26, w23, uxtw #3
    ldp d0, d1, [x9]
    fsub d0, d0, d1
    fmadd d10, d9, d0, d1
    mov w24, #0                     ; x
2:  add x9, x26, w24, uxtw #3
    ldp d0, d1, [x9]
    fsub d0, d0, d1
    fmadd d11, d8, d0, d1
    fmul d11, d11, d10
    add w0, w20, w24
    add w1, w21, w23
    sub w0, w0, #2
    sub w1, w1, #2
    lsl w0, w0, #2
    lsl w1, w1, #2
    add w0, w0, #2
    add w1, w1, #2
    bl column_biome
    add x10, sp, #BC_ID
    mov w9, #0
3:  cmp w9, w22
    b.eq 4f
    ldrb w11, [x10, w9, uxtw]
    cmp w11, w0
    b.eq 5f
    add w9, w9, #1
    b 3b
4:  cmp w22, #32                    ; 36 cells: more biomes than that do not meet
    b.hs 6f
    strb w0, [x10, w9, uxtw]
    str xzr, [sp, x9, lsl #3]
    add w22, w22, #1
5:  ldr d0, [sp, x9, lsl #3]
    fadd d0, d0, d11
    str d0, [sp, x9, lsl #3]
6:  add w24, w24, #1
    cmp w24, #6
    b.ne 2b
    add w23, w23, #1
    cmp w23, #6
    b.ne 1b
    ; Each biome's colour is mixed into those before it by its share so far
    ADR x20, cols + RES_SKY*1024
    mov w21, #3
    MOV32 w9, 0x437f0000            ; 255
    dup v7.4s, w9
    mov x13, x19
7:  movi v0.2d, #0
    movi d1, #0
    mov w9, #0
8:  add x10, sp, #BC_ID
    ldrb w10, [x10, w9, uxtw]
    ldr w10, [x20, x10, lsl #2]
    rev w10, w10
    lsr w10, w10, #8                ; red first
    fmov s2, w10
    ushll v2.8h, v2.8b, #0
    ushll v2.4s, v2.4h, #0
    ucvtf v2.4s, v2.4s
    fdiv v2.4s, v2.4s, v7.4s
    ldr d3, [sp, x9, lsl #3]
    fadd d1, d1, d3
    fdiv d3, d3, d1
    fcvt s3, d3
    fsub v2.4s, v2.4s, v0.4s
    fmul v2.4s, v2.4s, v3.s[0]
    fadd v0.4s, v0.4s, v2.4s
    add w9, w9, #1
    cmp w9, w22
    b.ne 8b
    str q0, [x13], #16
    add x20, x20, #1024
    subs w21, w21, #1
    b.ne 7b
    ; Water vision: 0.6 in five seconds, the rest in 25 more
    ADR x9, vision
    ldr w9, [x9]
    ucvtf s1, w9
    fmov s2, #1.0
    cmp w9, #600
    b.hs 9f
    MOV32 w10, 0x42c80000           ; 100
    fmov s3, w10
    MOV32 w10, 0x43fa0000           ; 500
    fmov s4, w10
    fsub s5, s1, s3
    fdiv s1, s1, s3
    fminnm s1, s1, s2
    movi d6, #0
    fmaxnm s5, s5, s6
    fdiv s5, s5, s4
    MOV32 w10, 0x3f19999a           ; 0.6
    fmov s3, w10
    MOV32 w10, 0x3ecccccc           ; 0.39999998
    fmov s4, w10
    fmul s1, s1, s3
    fmul s5, s5, s4
    fadd s2, s1, s5
9:  ; Brightened towards its strongest channel at 1, if no channel is 0
    fcmeq v3.4s, v0.4s, #0.0
    mov v3.s[3], wzr
    umaxv s3, v3.4s
    fmov w9, s3
    cbnz w9, 10f
    mov v3.16b, v0.16b
    mov v3.s[3], wzr
    fmaxnmv s3, v3.4s
    fmov s4, #1.0
    fdiv s3, s4, s3
    fmul v3.4s, v0.4s, v3.s[0]
    fsub v3.4s, v3.4s, v0.4s
    fmul v3.4s, v3.4s, v2.s[0]
    fadd v0.4s, v0.4s, v3.4s
10: fmov s3, #0.25
    fmaxnm s2, s2, s3
    MOV32 w10, 0x42c00000           ; 96
    fmov s3, w10
    fmul s3, s3, s12
    fmul s2, s3, s2
    mov v0.s[3], v2.s[0]
    str q0, [x19, #32]
    LEAVE
