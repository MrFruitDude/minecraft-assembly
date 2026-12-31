; lodgen.s against the generator's own columns: heights, blocks, biomes and sea, by width of a cell, at places of many
; biomes. The reference is _wt_begin + _cm_begin + _sf_chunk: it has aquifers, pillars and icebergs, but no carvers,
; features or structures. Then the quads against the cells they came from, and the cost of a column.
;   tools/t.sh lodgen surface climate vterrain density noise rng jmath pack json
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "lod.inc"
.include "test/wgtest.inc"
.set SITES, 14
.set SEED, 1234
.zerofill __DATA,__bss,blocks,98304*2,4
.zerofill __DATA,__bss,marks,12288,4
.zerofill __DATA,__bss,cells,LC_SIZE*256,4
.zerofill __DATA,__bss,done,256,4
.zerofill __DATA,__bss,quads,LQ_SIZE*(LOD_MAXQUADS + 8),4
.zerofill __DATA,__bss,sites,16*SITES,4         ; i32 x, z, 1 when found, biome
.zerofill __DATA,__bss,stat,128,4
; stat
.set S_N, 0
.set S_EXACT, 8
.set S_ONE, 16
.set S_FOUR, 24
.set S_SUM, 32
.set S_WORST, 40
.set S_WX, 48
.set S_WZ, 56
.set S_BLOCK, 64
.set S_BIOME, 72
.set S_SEA, 80
.set S_DRYBLOCK, 88
.set S_DRY, 96
.section __DATA,__const
.p2align 3
want: .quad Lb0, Lb1, Lb2, Lb3, Lb4, Lb5, Lb6, Lb7, Lb8, Lb9, Lb10, Lb11, Lb12, Lb13
.section __TEXT,__cstring,cstring_literals
Lb0: .asciz "minecraft:plains"
Lb1: .asciz "minecraft:forest"
Lb2: .asciz "minecraft:jagged_peaks"
Lb3: .asciz "minecraft:frozen_peaks"
Lb4: .asciz "minecraft:snowy_plains"
Lb5: .asciz "minecraft:badlands"
Lb6: .asciz "minecraft:eroded_badlands"
Lb7: .asciz "minecraft:deep_ocean"
Lb8: .asciz "minecraft:frozen_ocean"
Lb9: .asciz "minecraft:river"
Lb10: .asciz "minecraft:desert"
Lb11: .asciz "minecraft:swamp"
Lb12: .asciz "minecraft:windswept_hills"
Lb13: .asciz "minecraft:beach"
.text
.include "test/wgbiome.inc"
Linit:
    ENTER
    mov x19, x0
    bl Lclimate
    mov x0, x19
    CKCALL _sf_init
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _rt_time_ns
    mov x23, x0
    mov x0, #SEED
    mov w1, #0
    bl Lworld
    mov x19, x0
    mov x20, x1
    bl _rt_time_ns
    sub x0, x0, x23
    mov x9, #1000
    udiv x0, x0, x9
    str x0, [sp]
    CSTR x0, "generator ready after %ld us\n"
    bl _printf
    mov x0, x19
    CKCALL _lg_new
    mov x21, x0
    mov w9, #1
    str w9, [x21, #LG_FLOOR]
    bl Tsites
    ADR x22, levels
2:  ldrb w1, [x22], #1
    cmp w1, #255
    b.eq 3f
    mov w0, w1
    bl Tlevel
    b 2b
3:  mov w23, #4
4:  mov w0, w23
    mov w1, #4
    bl Tcost
    lsl w23, w23, #1
    cmp w23, #16
    b.ls 4b
    str wzr, [x21, #LG_FLOOR]
    mov w23, #0
5:  mov w0, #4
    mov w1, w23
    bl Tcost
    add w23, w23, #1
    cmp w23, #LOD_MAXLEVEL
    b.ls 5b
    CSTR x0, "lodgen"
    bl _t_done
    LEAVE
.section __TEXT,__const
levels: .byte 0, 1, 2, 3, 5, 255
.text

; x19 = WG*, x20 = WT* of the reference, x21 = LG* from here on

; the first place of each biome in WANT, looking at cells of 128 blocks
Tsites:
    ENTER 64
    mov w22, #0                     ; tile
1:  and w1, w22, #15
    lsr w2, w22, #4
    sub w1, w1, #8
    sub w2, w2, #8
    lsl w1, w1, #11
    lsl w2, w2, #11
    stp w1, w2, [sp, #32]
    mov x0, x21
    mov w3, #7
    ADR x4, cells
    CKCALL _lg_tile
    mov w23, #0
2:  mov w24, #0
3:  ADR x25, sites
    add x25, x25, w24, uxtw #4
    ldr w9, [x25, #8]
    cbnz w9, 4f
    ADR x9, want
    ldr x0, [x9, w24, uxtw #3]
    bl _biome_find
    ADR x9, cells
    add x9, x9, w23, uxtw #4
    ldrb w10, [x9, #LC_BIOME]
    cmp w10, w0
    b.ne 4f
    ldp w11, w12, [sp, #32]
    and w13, w23, #15
    lsr w14, w23, #4
    add w11, w11, w13, lsl #7
    add w12, w12, w14, lsl #7
    add w11, w11, #64
    add w12, w12, #64
    stp w11, w12, [x25]
    mov w13, #1
    stp w13, w0, [x25, #8]
4:  add w24, w24, #1
    cmp w24, #SITES
    b.ne 3b
    add w23, w23, #1
    cmp w23, #256
    b.ne 2b
    add w22, w22, #1
    cmp w22, #256
    b.ne 1b
    mov w24, #0
5:  ADR x25, sites
    add x25, x25, w24, uxtw #4
    ADR x9, want
    ldr x9, [x9, w24, uxtw #3]
    ldp w10, w11, [x25]
    ldr w12, [x25, #8]
    sxtw x10, w10
    sxtw x11, w11
    stp x9, x10, [sp]
    str x11, [sp, #16]
    CSTR x0, "site %s at %ld %ld\n"
    cbnz w12, 6f
    CSTR x0, "site %s not found\n"
6:  bl _printf
    add w24, w24, #1
    cmp w24, #SITES
    b.ne 5b
    LEAVE

; w0 = level: the tile around each site against the reference
Tlevel:
    ENTER 128
    mov w22, w0
    ADR x0, stat
    mov x1, #128
    bl _bzero
    mov w23, #0                     ; site
1:  ADR x9, sites
    add x9, x9, w23, uxtw #4
    ldp w24, w25, [x9]
    ldr w10, [x9, #8]
    cbz w10, 9f
    mov w10, #16
    lsl w10, w10, w22
    neg w10, w10
    and w24, w24, w10
    and w25, w25, w10
    mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w22
    ADR x4, cells
    CKCALL _lg_tile
    ADR x0, done
    mov x1, #256
    bl _bzero
    ; wide cells have a chunk each: every second one in both ways
    mov w26, #0
2:  ADR x9, done
    ldrb w9, [x9, w26, uxtw]
    cbnz w9, 8f
    cmp w22, #4
    b.lo 3f
    mov w9, #0x11
    tst w26, w9
    b.ne 8f
3:  mov w0, w26
    bl Lplace
    asr w27, w0, #4
    asr w28, w1, #4
    mov x0, x20
    mov w1, w27
    mov w2, w28
    bl _wt_begin
    mov x0, x20
    bl _cm_begin
    mov x0, x20
    ADR x1, blocks
    mov x2, #0
    ADR x3, marks
    bl _sf_chunk
    str w26, [sp, #96]
4:  mov w0, w26
    bl Lplace
    cmp w27, w0, asr #4
    b.ne 5f
    cmp w28, w1, asr #4
    b.ne 5f
    bl Lcompare
5:  add w26, w26, #1
    cmp w26, #256
    b.ne 4b
    ldr w26, [sp, #96]
8:  add w26, w26, #1
    cmp w26, #256
    b.ne 2b
9:  add w23, w23, #1
    cmp w23, #SITES
    b.ne 1b
    ADR x25, stat
    mov w9, #1
    lsl w9, w9, w22
    ldr x10, [x25, #S_N]
    stp x9, x10, [sp]
    scvtf d8, x10
    mov x9, #100
    scvtf d9, x9
.macro PCT f, slot
    ldr d0, [x25, #\f]
    scvtf d0, d0
    fmul d0, d0, d9
    fdiv d0, d0, d8
    str d0, [sp, #\slot]
.endm
    PCT S_EXACT, 16
    PCT S_ONE, 24
    PCT S_FOUR, 32
    ldr d0, [x25, #S_SUM]
    scvtf d0, d0
    fdiv d0, d0, d8
    str d0, [sp, #40]
    ldp x9, x10, [x25, #S_WORST]
    ldr x11, [x25, #S_WZ]
    stp x9, x10, [sp, #48]
    str x11, [sp, #64]
    PCT S_BLOCK, 72
    PCT S_BIOME, 80
    PCT S_SEA, 88
    CSTR x0, "width %ld: %ld columns, height exact %.2f%%, within 1 %.2f%%, within 4 %.2f%%, mean error %.3f, worst %ld at %ld %ld; block %.2f%%, biome %.2f%%, sea %.2f%%\n"
    bl _printf
    ; what the measurement found, with room: a slip in the sampler costs far more
    ldp x9, x10, [x25]
    mov x11, #100
    mul x12, x10, x11
    mov x13, #90
    mul x13, x9, x13
    cmp x12, x13
    cset w0, ge
    CHECK "heights", x22
    ldr x10, [x25, #S_BLOCK]
    mul x12, x10, x11
    mov x13, #80
    mul x13, x9, x13
    cmp x12, x13
    cset w0, ge
    CHECK "blocks", x22
    ldr x10, [x25, #S_BIOME]
    mul x12, x10, x11
    cmp x12, x13
    cset w0, ge
    CHECK "biomes", x22
    LEAVE

; w0 = cell of the tile w24, w25 of level w22 -> w0, w1 the block column it was sampled at
Lplace:
    and w9, w0, #15
    lsr w10, w0, #4
    lsl w9, w9, w22
    lsl w10, w10, w22
    mov w11, #1
    lsl w11, w11, w22
    lsr w11, w11, #1
    cmp w22, #3
    csel w11, w11, wzr, hs
    add w9, w9, w11
    add w10, w10, w11
    add w0, w24, w9
    add w1, w25, w10
    ret

.macro INC f
    ldr x10, [x24, #\f]
    add x10, x10, #1
    str x10, [x24, #\f]
.endm
; w0, w1 = block column, w26 = cell. The chunk is in blocks and in the worker x20
Lcompare:
    ENTER
    mov w22, w0
    mov w23, w1
    ADR x9, done
    mov w10, #1
    strb w10, [x9, w26, uxtw]
    ADR x24, stat
    ADR x25, cells
    add x25, x25, w26, uxtw #4
    ; from the top: the first fluid and the first rock
    and w9, w22, #15
    and w10, w23, #15
    add w9, w9, w10, lsl #4
    ldr w10, [x19, #WG_DHEIGHT]
    ldr w11, [x19, #WG_DMINY]
    ldr w13, [x19, #WG_AIR]
    ldr w14, [x19, #WG_WATER]
    ldr w15, [x19, #WG_LAVA]
    ADR x12, blocks
    mov w27, #LC_DRY
1:  sub w10, w10, #1
    add w16, w9, w10, lsl #8
    ldrh w28, [x12, w16, uxtw #1]
    cmp w28, w13
    b.eq 2f
    cmp w28, w14
    ccmp w28, w15, #4, ne       ; water or lava: equal
    b.ne 3f
    mov w16, #LC_DRY
    cmp w27, w16
    b.ne 2f
    add w27, w10, w11
    add w27, w27, #1
2:  cbnz w10, 1b
3:  add w21, w10, w11               ; reference: height w21, block w28, water w27
    INC S_N
    ldrsh w9, [x25, #LC_TOP]
    subs w9, w9, w21
    cneg w9, w9, mi
    ldr x10, [x24, #S_SUM]
    add x10, x10, w9, uxtw
    str x10, [x24, #S_SUM]
    cbnz w9, 4f
    INC S_EXACT
4:  cmp w9, #1
    b.hi 5f
    INC S_ONE
5:  cmp w9, #4
    b.hi 6f
    INC S_FOUR
6:  ldr x10, [x24, #S_WORST]
    cmp x10, w9, uxtw
    b.hs 7f
    sxtw x11, w22
    sxtw x12, w23
    stp x9, x11, [x24, #S_WORST]
    str x12, [x24, #S_WZ]
7:  ldrh w9, [x25, #LC_STATE]
    cmp w9, w28
    b.ne 8f
    INC S_BLOCK
8:  ldrsh w9, [x25, #LC_WATER]
    cmp w9, w27
    b.ne 9f
    INC S_SEA
9:  mov x0, x20
    mov w1, w22
    mov w2, w21
    mov w3, w23
    bl _cl_at
    ldrb w9, [x25, #LC_BIOME]
    cmp w9, w0
    b.ne 10f
    INC S_BIOME
10: LEAVE

; w0 = columns that share a height band, w1 = level: 4 tiles at each site
Tcost:
    ENTER 96
    str w0, [x21, #LG_GROUP]
    mov w22, w1
    mov w23, #0                     ; site * 4 + tile
    mov x24, #0                     ; quads
    mov x25, #0                     ; most in a tile
    mov x26, #0                     ; tiles
    mov x28, #0                     ; meshing
1:  cbnz w23, 2f                    ; the first tile is a warm-up
    add x0, x21, #LG_NS
    mov x1, #48
    bl _bzero
    stp xzr, xzr, [x21, #LG_POINTS]
2:  ADR x9, sites
    lsr w10, w23, #2
    add x9, x9, w10, uxtw #4
    ldp w1, w2, [x9]
    ldr w10, [x9, #8]
    cbz w10, 4f
    mov w10, #16
    lsl w10, w10, w22
    neg w11, w10
    and w1, w1, w11
    and w2, w2, w11
    tst w23, #1
    csel w12, w10, wzr, ne
    add w1, w1, w12
    tst w23, #2
    csel w12, w10, wzr, ne
    add w2, w2, w12
    mov w9, #1
    str w9, [x21, #LG_TIMED]
    mov x0, x21
    mov w3, w22
    ADR x4, cells
    CKCALL _lg_tile
    str wzr, [x21, #LG_TIMED]
    ; a colour for each block and biome
    ADR x9, cells
    mov w10, #256
3:  ldr w11, [x9, #LC_STATE]
    str w11, [x9, #LC_CTOP]
    and w11, w11, #0xffff
    str w11, [x9, #LC_CSIDE]
    add x9, x9, #LC_SIZE
    subs w10, w10, #1
    b.ne 3b
    bl _rt_time_ns
    mov x27, x0
    ADR x0, cells
    ADR x1, quads
    add x2, sp, #80
    CKCALL _lg_mesh
    mov w9, w0
    str x9, [sp, #88]
    bl _rt_time_ns
    sub x0, x0, x27
    add x28, x28, x0
    ldr x9, [sp, #88]
    add x24, x24, x9
    cmp x9, x25
    csel x25, x9, x25, hi
    add x26, x26, #1
    mov w0, w9
    bl Lquads
4:  add w23, w23, #1
    cmp w23, #SITES*4
    b.ne 1b
    mov w9, #1
    lsl w9, w9, w22
    ldrsw x10, [x21, #LG_GROUP]
    stp x9, x10, [sp]
    ldp x9, x10, [x21, #LG_NS]
    ldr x11, [x21, #LG_NS + 16]
    lsl x12, x26, #8                ; columns
    udiv x9, x9, x12
    udiv x10, x10, x12
    udiv x11, x11, x12
    add x13, x9, x10
    add x13, x13, x11
    stp x13, x9, [sp, #16]
    stp x10, x11, [sp, #32]
    ldr x9, [x21, #LG_POINTS]
    udiv x9, x9, x12
    udiv x10, x24, x26
    stp x9, x10, [sp, #48]
    udiv x9, x28, x26
    stp x25, x9, [sp, #64]
    CSTR x0, "width %ld, group %ld: %ld ns a column (climate and noise %ld, densities %ld, cells %ld), %ld density samples; quads a tile %ld, most %ld, meshing %ld ns\n"
    bl _printf
    LEAVE

; w0 = quads in QUADS: every cell of CELLS has one top and each side it needs once, with the right heights and colours
Lquads:
    ENTER 1312
    ; surfaces with their border
    mov x9, sp
    mov w10, #324
    mov w11, #-64
1:  str w11, [x9], #4
    subs w10, w10, #1
    b.ne 1b
    mov w9, #0
    ADR x10, cells
2:  lsr w11, w9, #4
    add w11, w9, w11, lsl #1
    add w11, w11, #19
    ldrsh w12, [x10, #LC_TOP]
    ldrsh w13, [x10, #LC_WATER]
    add w12, w12, #1
    cmp w12, w13
    csel w12, w12, w13, gt
    str w12, [sp, w11, uxtw #2]
    add x10, x10, #LC_SIZE
    add w9, w9, #1
    cmp w9, #256
    b.ne 2b
    ADR x20, quads
    ADR x21, cells
    ADR x25, cover
    mov w22, w0
    mov x23, #0                     ; faces the quads cover, one bit each: must all be new
    mov w24, #1                     ; still right
    mov x0, x25
    mov x1, #256
    bl _bzero
    cbz w22, 8f
3:  ldr w9, [x20, #LQ_AT]
    and w10, w9, #31                ; x
    ubfx w11, w9, #5, #5            ; z
    ubfx w12, w9, #10, #5           ; lengths
    ubfx w13, w9, #15, #5
    ubfx w14, w9, #20, #3           ; face
    ldrsh w15, [x20, #LQ_Y0]
    ldrsh w16, [x20, #LQ_Y1]
    ldr w17, [x20, #LQ_COLOR]
    mov w1, #0
4:  mov w2, #0
5:  add w3, w10, w2
    add w4, w11, w1
    orr w5, w3, w4
    cmp w5, #15
    csel w24, w24, wzr, ls
    add w5, w3, w4, lsl #4
    ldrb w6, [x25, w5, uxtw]
    lsr w7, w6, w14
    tst w7, #1
    csel w24, w24, wzr, eq
    mov w7, #1
    lsl w7, w7, w14
    orr w6, w6, w7
    strb w6, [x25, w5, uxtw]
    add x23, x23, #1
    add w6, w5, w4, lsl #1
    add w6, w6, #19
    ldr w7, [sp, w6, uxtw #2]
    cmp w7, w16
    csel w24, w24, wzr, eq
    add x8, x21, w5, uxtw #4
    cbnz w14, 6f
    ldr w7, [x8, #LC_CTOP]
    cmp w7, w17
    csel w24, w24, wzr, eq
    ldrsh w7, [x8, #LC_STATE]
    cmp w7, w15
    csel w24, w24, wzr, eq
    b 7f
6:  ldr w7, [x8, #LC_CSIDE]
    cmp w7, w17
    csel w24, w24, wzr, eq
    ADR x7, toward
    ldrsb w7, [x7, w14, uxtw]
    add w6, w6, w7
    ldr w7, [sp, w6, uxtw #2]
    cmp w7, w15
    csel w24, w24, wzr, eq
7:  add w2, w2, #1
    cmp w2, w12
    b.lo 5b
    add w1, w1, #1
    cmp w1, w13
    b.lo 4b
    add x20, x20, #LQ_SIZE
    subs w22, w22, #1
    b.ne 3b
    ; as many as there should be
8:  mov w9, #0
9:  lsr w10, w9, #4
    add w10, w9, w10, lsl #1
    add w10, w10, #19
    ldr w11, [sp, w10, uxtw #2]
    sub x23, x23, #1
    mov w12, #1
10: ADR x13, toward
    ldrsb w13, [x13, w12, uxtw]
    add w13, w13, w10
    ldr w13, [sp, w13, uxtw #2]
    cmp w11, w13
    cset w13, gt
    sub x23, x23, x13
    add w12, w12, #1
    cmp w12, #5
    b.ne 10b
    add w9, w9, #1
    cmp w9, #256
    b.ne 9b
    cmp x23, #0
    csel w0, w24, wzr, eq
    CHECK "quads cover the cells", x23
    LEAVE
.section __TEXT,__const
toward: .byte 0, -1, 1, -18, 18
.zerofill __DATA,__bss,cover,256,4
