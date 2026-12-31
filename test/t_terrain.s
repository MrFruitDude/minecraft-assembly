; Test of terrain.s. Run: tools/t.sh terrain noise rng world blocks jobs pack
; Defines its own _features_apply, so features.s must not be linked in.
;
; The binary also draws pictures for looking at the terrain:
;   build/t_terrain/run map SEED X Z STEP FILE.ppm      1024x1024 from above, STEP blocks per pixel.
;       STEP 1 draws the generated blocks, a larger one the biomes and heights of _terrain_surface.
;   build/t_terrain/run slice SEED X Z FILE.ppm         1024 blocks along x, y -64..255
; and writes both for seed 42 into build/ at the end of the test.
.include "test.inc"
.include "testold.inc"

; r = a double constant. Clobbers x9.
.macro F64T r, v
    .section __TEXT,__literal8,8byte_literals
Lt64_\@: .double \v
    .text
    adrp x9, Lt64_\@@PAGE
    ldr \r, [x9, Lt64_\@@PAGEOFF]
.endm

.set RDIM, 12                       ; the region for the block rules: RDIM x RDIM chunks
.set NSCAT, 40                      ; scattered chunks per seed
.set NDET, 96                       ; chunks for the determinism test
.set NTIME, 400
.set MAPW, 1024
.set SLICEH, 320
.set CLOCK_THREAD_CPUTIME_ID, 16

.zerofill __DATA,__bss,region,RDIM*RDIM*8,4
.zerofill __DATA,__bss,hash_a,NDET*8,4
.zerofill __DATA,__bss,hash_b,NDET*8,4
.zerofill __DATA,__bss,times,NTIME*8,4
.zerofill __DATA,__bss,layer_hits,WORLD_H*4,4
.zerofill __DATA,__bss,stone_hits,WORLD_H*4,4
.zerofill __DATA,__bss,hollow_hits,WORLD_H*4,4      ; over all regions
.zerofill __DATA,__bss,biome_hits,16*4,4
.zerofill __DATA,__bss,feat_calls,8,3
.zerofill __DATA,__bss,feat_seed,8,3
.zerofill __DATA,__bss,feat_bad,8,3

.section __TEXT,__const
.p2align 3
seeds:  .quad 42, 0, -98765, 1234567890123, -9223372036854775808
.set NSEEDS, 5
.p2align 2
; Colours by block id: r, g, b, unused
colors:
    .byte 255,0,255,0,  125,125,125,0, 108,158,70,0,  134,96,67,0,   110,110,110,0
    .byte 160,130,80,0, 60,60,60,0,    52,92,200,0,   219,207,160,0, 136,126,124,0
    .fill 4*(B_SANDSTONE-10), 1, 0
    .byte 200,188,130,0, 246,250,252,0, 160,190,250,0, 160,166,180,0, 78,78,84,0, 230,100,20,0
    .fill 4*(B_SNOWY_GRASS-B_LAVA-1), 1, 0
    .byte 236,242,246,0
    .fill 4*(NUM_BLOCKS-B_SNOWY_GRASS-1), 1, 0
biome_colors:
    .byte 48,84,190,0,  219,207,150,0, 140,190,90,0,  60,130,50,0,  120,170,110,0
    .byte 50,100,80,0,  235,190,90,0,  240,245,250,0, 130,125,125,0, 95,110,55,0
.text

; The stand-in for features.s. Checks that the base terrain is there, and puts a block high up
; that _gen_chunk's rescan has to find.
FN _features_apply
    ADR x9, feat_calls
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    ADR x9, feat_seed
    str x1, [x9]
    ldrb w10, [x0, #CH_BLOCKS]
    cmp w10, #B_BEDROCK
    b.eq 1f
    ADR x9, feat_bad
    mov x10, #1
    str x10, [x9]
1:  add x0, x0, #CH_BLOCKS
    MOV32 x9, (300-MIN_Y)*256+37
    mov w10, #B_STONE
    strb w10, [x0, x9]
    ret

; top_solid(x0 chunk, w1 column) -> w0 = y of the topmost block that is not air, water, lava or ice,
; read from the blocks alone. Leaf.
top_solid:
    add x2, x0, #CH_BLOCKS
    add x2, x2, w1, uxtw
    MOV32 x3, (WORLD_H-1)*256
    add x2, x2, x3
    mov w0, #MAX_Y-1
1:  ldrb w3, [x2], #-256
    cmp w3, #B_AIR
    ccmp w3, #B_WATER, #4, ne
    ccmp w3, #B_LAVA, #4, ne
    ccmp w3, #B_ICE, #4, ne
    b.ne 2f
    sub w0, w0, #1
    cmp w0, #MIN_Y
    b.ge 1b
2:  ret

; scatter(w0 i) -> w0 cx, w1 cz: chunks near the origin, on both sides of it, and far out. Leaf.
scatter:
    MOV32 w9, 2654435761
    mul w9, w0, w9
    add w10, w0, #1
    MOV32 w11, 1103515245
    mul w10, w10, w11
    eor w10, w10, w10, lsr #15
    asr w1, w9, #22                 ; -512..511
    asr w2, w10, #22
    tst w0, #3
    b.ne 1f
    asr w1, w9, #11                 ; about +-1 million, 16 million blocks out
    asr w2, w10, #11
1:  cmp w0, #4
    b.hs 2f
    sub w1, w0, #2                  ; and four around the origin
    neg w2, w1
2:  mov w0, w1
    mov w1, w2
    ret

; hash_chunk(chunk) -> x0: over the heights, biomes and blocks
hash_chunk:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    add x0, x0, #CH_MAXY
    mov x1, #(CH_BIOME + 256 - CH_MAXY)
    bl _rt_hash64
    ldr x9, [sp, #16]
    str x0, [sp, #24]
    add x0, x9, #CH_BLOCKS
    MOV32 x1, WORLD_H*256
    bl _rt_hash64
    ldr x9, [sp, #24]
    eor x0, x0, x9, ror #17
    ldp x29, x30, [sp], #32
    ret

; det_job(w0 i, x1 output) -> 0: hashes chunk i and 64 surfaces around it. Runs on workers.
det_job:
    ENTER 0
    mov x19, x0
    mov x20, x1
    bl scatter
    mov w21, w0
    mov w22, w1
    bl _chunk_new
    mov x23, x0
    ; old content must not matter
    add x0, x23, #CH_BLOCKS
    mov w1, #0xAA
    MOV32 x2, WORLD_H*256
    bl _memset
    mov x24, #0
    mov w25, #0
    tbz w19, #0, 2f                 ; odd ones ask for the surface first
1:  and w9, w25, #7
    lsr w10, w25, #3
    lsl w0, w21, #4
    lsl w1, w22, #4
    add w0, w0, w9, lsl #2
    sub w0, w0, #8
    add w1, w1, w10, lsl #2
    sub w1, w1, #8
    bl _terrain_surface
    ror x24, x24, #7
    eor x24, x24, x0, lsl #8
    eor x24, x24, x1
    add w25, w25, #1
    cmp w25, #64
    b.ne 1b
    tbz w19, #0, 3f
2:  mov x0, x23
    bl _terrain_base
    mov x0, x23
    bl hash_chunk
    mov x26, x0
    cbz w25, 1b
3:  eor x9, x26, x24, ror #3
    str x9, [x20]
    mov x0, x23
    bl _chunk_free
    mov x0, #0
    LEAVE

; compare(x0 a, x1 b) -> 1 if both hash lists are equal
compare:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, #NDET*8
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    ldp x29, x30, [sp], #16
    ret

test_determinism:
    ENTER JB_SIZE+16
    mov x0, #42
    CKCALL _gen_init
    ADR x19, hash_a
    mov w20, #0
1:  mov w0, w20
    add x1, x19, w20, uxtw #3
    bl det_job
    add w20, w20, #1
    cmp w20, #NDET
    b.ne 1b
    ; another seed is really different, and coming back gives the same again, in reverse order
    mov x0, #43
    CKCALL _gen_init
    ADR x21, hash_b
    mov w0, #5
    mov x1, x21
    bl det_job
    ldr x9, [x19, #40]
    ldr x10, [x21]
    cmp x9, x10
    cset x0, ne
    CHECK "seed matters", #43
    mov x0, #42
    CKCALL _gen_init
    mov w20, #NDET-1
2:  mov w0, w20
    add x1, x21, w20, uxtw #3
    bl det_job
    subs w20, w20, #1
    b.pl 2b
    mov x0, x19
    mov x1, x21
    bl compare
    CHECK "reverse order", #0
    ; twelve threads at once
    mov x0, x21
    mov x1, #NDET*8
    bl _bzero
    mov w0, #12
    bl _jobs_init
    mov w20, #0
3:  ADR x0, det_job
    mov w9, #37
    mul w9, w20, w9
    mov w10, #NDET
    udiv w11, w9, w10
    msub w1, w11, w10, w9           ; (37 * i) mod NDET, a shuffled order
    add x2, x21, w1, uxtw #3
    mov x3, #0
    mov w4, #1
    bl _jobs_submit
    add w20, w20, #1
    cmp w20, #NDET
    b.ne 3b
4:  mov x0, sp
    bl _jobs_poll
    cbnz x0, 5f
    mov w0, #200
    bl _usleep
    b 4b
5:  subs w20, w20, #1
    b.ne 4b
    bl _jobs_shutdown
    mov x0, x19
    mov x1, x21
    bl compare
    CHECK "threads", #0
    LEAVE

; _terrain_surface against the blocks of _terrain_base, and the rules every column has to follow
test_agreement:
    ENTER 32
    mov w0, #0
    mov w1, #0
    bl _chunk_new
    mov x19, x0
    mov w20, #0                     ; seed
1:  ADR x9, seeds
    ldr x0, [x9, w20, uxtw #3]
    CKCALL _gen_init
    mov w21, #0                     ; chunk
2:  mov w0, w21
    bl scatter
    stp w0, w1, [x19, #CH_X]
    mov x0, x19
    CKCALL _terrain_base
    mov w22, #0                     ; column
3:  mov x0, x19
    mov w1, w22
    bl top_solid
    mov w23, w0
    ldp w0, w1, [x19, #CH_X]
    lsl w0, w0, #4
    lsl w1, w1, #4
    and w9, w22, #15
    add w0, w0, w9
    add w1, w1, w22, lsr #4
    CKCALL _terrain_surface
    mov w24, w0
    mov w25, w1
    mov w26, w21
    mov w9, #1000
    mul w9, w20, w9
    add w26, w26, w9                ; seed * 1000 + chunk
    cmp w24, w23
    cset x0, eq
    CHECK "surface y", x26
    add x9, x19, w22, uxtw
    ldrb w9, [x9, #CH_BIOME]
    cmp w25, w9
    cset x0, eq
    CHECK "surface biome", x26
    ; w27 = topmost solid block, w28 = block at y 62
    add x9, x19, #CH_BLOCKS
    add x9, x9, w22, uxtw
    add w10, w23, #-MIN_Y
    lsl w10, w10, #8
    ldrb w27, [x9, w10, uxtw]
    mov w10, #(SEA_LEVEL-1-MIN_Y)*256
    ldrb w28, [x9, w10, uxtw]
    ; open water has the ocean or swamp biome, dry land never has the ocean's
    cmp w23, #SEA_LEVEL-1
    b.ge 4f
    cmp w28, #B_WATER
    ccmp w28, #B_ICE, #4, ne
    b.ne 6f                         ; an open shaft on land
    cmp w25, #BIOME_OCEAN
    ccmp w25, #BIOME_SWAMP, #4, ne
    cset x0, eq
    CHECK "water biome", x26
    b 6f
4:  cmp w25, #BIOME_OCEAN
    cset x0, ne
    CHECK "ocean on land", x26
    ; the top block follows from the biome
    mov w9, #B_SAND
    cmp w25, #BIOME_BEACH
    ccmp w25, #BIOME_DESERT, #4, ne
    b.eq 5f
    cmp w25, #BIOME_MOUNTAINS
    b.eq 6f
    mov w9, #B_SNOWY_GRASS
    cmp w25, #BIOME_SNOWY
    b.eq 5f
    mov w9, #B_GRASS_BLOCK
5:  cmp w27, w9
    cset x0, eq
    CHECK "top block", x26
6:  add w22, w22, #1
    cmp w22, #256
    b.ne 3b
    ; heights of the blocks: the same after another rescan
    mov x0, x19
    bl _o_widen
    mov x0, x19
    bl _chunk_rescan
    mov x0, x19
    bl hash_chunk
    mov x22, x0
    mov x0, x19
    bl _chunk_rescan
    mov x0, x19
    bl hash_chunk
    cmp x0, x22
    cset x0, eq
    CHECK "rescan", x26
    add w21, w21, #1
    cmp w21, #NSCAT
    b.ne 2b
    add w20, w20, #1
    cmp w20, #NSEEDS
    b.ne 1b
    mov x0, x19
    bl _chunk_free
    LEAVE

; rblock(w0 x, w1 layer, w2 z) -> w0 = block of the region, x and z from 0. Leaf.
rblock:
    ADR x9, region
    lsr w10, w0, #4
    lsr w11, w2, #4
    mov w12, #RDIM
    madd w10, w11, w12, w10
    ldr x9, [x9, w10, uxtw #3]
    add x9, x9, #CH_BLOCKS
    and w10, w0, #15
    bfi w10, w2, #4, #4
    bfi w10, w1, #8, #9
    ldrb w0, [x9, w10, uxtw]
    ret

; make_region(w0 first cx, w1 first cz)
make_region:
    ENTER 0
    mov w20, w0
    mov w21, w1
    ADR x19, region
    mov w22, #0
1:  mov w9, #RDIM
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w0, w20, w11
    add w1, w21, w10
    ldr x23, [x19, w22, uxtw #3]
    cbz x23, 2f
    stp w0, w1, [x23, #CH_X]
    b 3f
2:  bl _chunk_new
    mov x23, x0
    str x23, [x19, w22, uxtw #3]
3:  mov x0, x23
    bl _terrain_base
    add w22, w22, #1
    cmp w22, #RDIM*RDIM
    b.ne 1b
    LEAVE

; Water, lava, ice and bedrock in regions of neighbouring chunks, borders included
test_blocks:
    ENTER 48
    str xzr, [sp, #16]              ; hollow blocks below y 40, and all blocks there
    str xzr, [sp, #24]
    str xzr, [sp, #32]              ; blocks of water
    mov w20, #0
1:  ADR x9, seeds
    ldr x0, [x9, w20, uxtw #3]
    CKCALL _gen_init
    ADR x9, region_at
    add x9, x9, w20, uxtw #3
    ldp w0, w1, [x9]
    bl make_region
    ADR x0, layer_hits
    mov x1, #WORLD_H*4
    bl _bzero
    ADR x0, stone_hits
    mov x1, #WORLD_H*4
    bl _bzero
    mov w21, #0                     ; layer
2:  mov w22, #0                     ; z
3:  mov w23, #0                     ; x
4:  mov w0, w23
    mov w1, w21
    mov w2, w22
    bl rblock
    mov w24, w0
    cmp w21, #40-MIN_Y
    b.hs 5f
    ldp x9, x10, [sp, #16]
    cmp w24, #B_AIR
    ccmp w24, #B_LAVA, #4, ne
    cset w11, eq
    add x9, x9, x11
    add x10, x10, #1
    stp x9, x10, [sp, #16]
    ADR x9, hollow_hits
    ldr w10, [x9, w21, uxtw #2]
    add w10, w10, w11
    str w10, [x9, w21, uxtw #2]
5:  cmp w24, #B_BEDROCK
    b.eq 51f
    cmp w24, #B_DEEPSLATE
    b.ne 52f
    cmp w21, #-MIN_Y
    b.ls 6f
51: ADR x9, layer_hits              ; bedrock, and deepslate above y 0
    ldr w10, [x9, w21, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w21, uxtw #2]
    b 6f
52: cmp w24, #B_STONE
    b.ne 6f
    ADR x9, stone_hits
    ldr w10, [x9, w21, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w21, uxtw #2]
    cmp w21, #-MIN_Y
    cset x0, hi
    CHECK "stone below y 1", x21

6:  cmp w24, #B_WATER
    b.eq 7f
    cmp w24, #B_ICE
    b.eq 65f
    cmp w24, #B_LAVA
    b.ne 9f
    cmp w21, #-55-MIN_Y
    cset x0, ls
    CHECK "lava too high", x21
    b 8f
65: cmp w21, #SEA_LEVEL-1-MIN_Y
    cset x0, eq
    CHECK "ice height", x21
    mov w0, w23
    sub w1, w21, #1
    mov w2, w22
    bl rblock
    cmp w0, #B_AIR
    cset x0, ne
    CHECK "ice on air", x21
    b 8f
7:  cmp w21, #SEA_LEVEL-MIN_Y
    cset x0, lo
    CHECK "water too high", x21
    ldr x9, [sp, #32]
    add x9, x9, #1
    str x9, [sp, #32]
8:  ; a liquid never has air beside or below it
.irp d, 0, 1, 2, 3, 4
    mov w0, w23
    mov w1, w21
    mov w2, w22
.if \d == 0
    sub w0, w0, #1
    cmp w0, #0
    b.lt 81f
.elseif \d == 1
    add w0, w0, #1
    cmp w0, #RDIM*16
    b.ge 81f
.elseif \d == 2
    sub w2, w2, #1
    cmp w2, #0
    b.lt 81f
.elseif \d == 3
    add w2, w2, #1
    cmp w2, #RDIM*16
    b.ge 81f
.else
    sub w1, w1, #1
    cmp w1, #0
    b.lt 81f
.endif
    bl rblock
    cmp w0, #B_AIR
    cset x0, ne
    CHECK "liquid next to air", x21
81:
.endr
9:  add w23, w23, #1
    cmp w23, #RDIM*16
    b.ne 4b
    add w22, w22, #1
    cmp w22, #RDIM*16
    b.ne 3b
    add w21, w21, #1
    cmp w21, #WORLD_H
    b.ne 2b

    ; bedrock: all of layer 0, none from layer 5, and 80, 60, 40, 20 % between. Deepslate: 7/8 of
    ; the stone at y 1 down to 1/8 at y 7, none from y 8.
    ADR x22, layer_hits
    mov w21, #0
10: ldr w9, [x22, w21, uxtw #2]
    mov w10, #100
    mul w9, w9, w10
    mov w10, #RDIM*RDIM*256
    ADR x12, stone_hits
    ldr w12, [x12, w21, uxtw #2]
    ldr w11, [x22, w21, uxtw #2]
    add w11, w11, w12
    cmp w21, #5
    csel w10, w10, w11, lo          ; deepslate: of the deepslate and stone in the layer
    udiv w9, w9, w10                ; percent
    mov w10, #0                     ; expected, at most
    mov w11, #0                     ; tolerance
    cmp w21, #5
    b.hs 11f
    mov w12, #20
    mov w13, #5
    sub w13, w13, w21
    mul w10, w13, w12
    mov w11, #2
    cmp w21, #0
    csel w11, wzr, w11, eq
    b 12f
11: sub w12, w21, #-MIN_Y
    cmp w12, #1
    b.lt 12f
    cmp w12, #8
    b.ge 12f
    mov w13, #8
    sub w13, w13, w12
    mov w12, #25
    mul w10, w13, w12
    lsr w10, w10, #1
    mov w11, #2
12: sub w9, w10, w9                 ; expected - measured: -2 .. tolerance
    cmp w11, #0
    mov w12, #-2
    csel w12, w12, wzr, ne
    cmp w9, w12
    ccmp w9, w11, #0, ge
    cset x0, le
    CHECK "gradient layer", x21
    add w21, w21, #1
    cmp w21, #WORLD_H
    b.ne 10b
    bl border_steps
    add w20, w20, #1
    cmp w20, #NSEEDS
    b.ne 1b
    ldp x9, x10, [sp, #16]
    mov x11, #1000
    mul x9, x9, x11
    udiv x19, x9, x10
    ldr x9, [sp, #32]
    stp x19, x9, [sp]
    CSTR x0, "caves below y 40: %ld per mille, %ld water blocks checked\n"
    bl _printf
    sub x9, x19, #20
    cmp x9, #130
    cset x0, ls
    CHECK "2 to 15 percent of the underground is hollow", x19
    ; Hollow share by layer: none in the bedrock, and no layer near the bottom stands out, which would
    ; show caves that the fade-out itself makes
    ADR x20, hollow_hits
    CSTR x0, "hollow per mille, y -64 up:"
    bl _printf
    mov w21, #0
1:  ldr w9, [x20, w21, uxtw #2]
    mov w10, #1000
    umull x9, w9, w10
    MOV32 x10, NSEEDS*RDIM*RDIM*256
    udiv x22, x9, x10
    str x22, [sp]
    CSTR x0, " %ld"
    bl _printf
    add x9, x19, x19, lsr #1        ; at most 1.5 times the mean
    cmp w21, #5
    csel x9, xzr, x9, lo
    cmp x22, x9
    cset x0, ls
    CHECK "hollow layer", x21
    add w21, w21, #1
    cmp w21, #24
    b.ne 1b
    CSTR x0, "\n"
    bl _printf
    LEAVE
.section __TEXT,__const
.p2align 2
region_at: .long -6, -6,  -40, 25,  100, -90,  -300, -211,  7, 7
.text

; The land is as smooth across chunk borders as inside chunks: mean height step along x at border
; columns against all others in the region
border_steps:
    ENTER 32
    stp xzr, xzr, [sp]              ; sum of steps inside, at borders
    mov w21, #0                     ; z
1:  mov w22, #0                     ; x
    mov w24, #0
2:  ADR x9, region
    lsr w10, w22, #4
    lsr w11, w21, #4
    mov w12, #RDIM
    madd w10, w11, w12, w10
    ldr x0, [x9, w10, uxtw #3]
    and w1, w22, #15
    bfi w1, w21, #4, #4
    bl top_solid
    cbz w22, 3f
    subs w9, w0, w24
    cneg w9, w9, mi
    tst w22, #15
    cset w10, eq
    mov x11, sp
    ldr x12, [x11, w10, uxtw #3]
    add x12, x12, x9
    str x12, [x11, w10, uxtw #3]
3:  mov w24, w0
    add w22, w22, #1
    cmp w22, #RDIM*16
    b.ne 2b
    add w21, w21, #1
    cmp w21, #RDIM*16
    b.ne 1b
    ; borders: RDIM-1 steps per row, inside: 15*RDIM. Allow 1.5 times plus 0.1.
    ldp x9, x10, [sp]
    ucvtf d0, x9
    ucvtf d1, x10
    mov w9, #15*RDIM*RDIM*16
    ucvtf d2, w9
    fdiv d0, d0, d2
    mov w9, #(RDIM-1)*RDIM*16
    ucvtf d2, w9
    fdiv d1, d1, d2
    fmov d2, #1.5
    fmul d2, d0, d2
    F64T d3, 0.1
    fadd d2, d2, d3
    fcmp d1, d2
    cset x19, mi
    stp d0, d1, [sp]
    CSTR x0, "mean height step inside chunks %.3f, at borders %.3f\n"
    bl _printf
    mov x0, x19
    CHECK "border step", #0
    LEAVE

; All biomes within 3000 blocks for most seeds, and the range of heights
test_biomes:
    ENTER 80
    mov w20, #0                     ; seed
    mov w27, #0                     ; seeds with all ten
    mov w25, #1000                  ; lowest and highest ground
    mov w26, #-1000
    CSTR x0, "biomes in percent: ocean beach plains forest birch taiga desert snowy mount swamp\n"
    bl _printf
1:  sxtw x0, w20
    CKCALL _gen_init
    ADR x0, biome_hits
    mov x1, #64
    bl _bzero
    mov w21, #-3000
2:  mov w22, #-3000
3:  mov w0, w21
    mov w1, w22
    bl _terrain_surface
    ADR x9, biome_hits
    ldr w10, [x9, w1, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w1, uxtw #2]
    cmp w0, w25
    csel w25, w0, w25, lt
    cmp w0, w26
    csel w26, w0, w26, gt
    add w22, w22, #60
    cmp w22, #3000
    b.le 3b
    add w21, w21, #60
    cmp w21, #3000
    b.le 2b
    mov w28, #1
    mov w23, #0
4:  ADR x9, biome_hits
    ldr w10, [x9, w23, uxtw #2]
    cmp w10, #0
    csel w28, wzr, w28, eq
    ucvtf d0, w10
    F64T d1, 102.01                 ; 101 * 101 samples
    fdiv d0, d0, d1
    str d0, [sp]
    CSTR x0, "%6.1f"
    bl _printf
    add w23, w23, #1
    cmp w23, #10
    b.ne 4b
    CSTR x0, "\n"
    bl _printf
    add w27, w27, w28
    add w20, w20, #1
    cmp w20, #16
    b.ne 1b
    stp x25, x26, [sp]
    str x27, [sp, #16]
    CSTR x0, "ground from y %d to %d, all biomes in %d of 16 seeds\n"
    bl _printf
    cmp w27, #13
    cset x0, ge
    CHECK "biome variety", x27
    cmp w25, #40
    cset x0, le
    CHECK "deep sea", x25
    cmp w26, #150
    cset x0, ge
    CHECK "high mountains", x26
    cmp w26, #MAX_Y-30
    cset x0, le
    CHECK "room above", x26
    LEAVE

test_gen_chunk:
    ENTER 0
    mov x0, #-7
    CKCALL _gen_init
    mov w0, #-3
    mov w1, #5
    bl _chunk_new
    mov x19, x0
    CKCALL _gen_chunk
    ADR x9, feat_calls
    ldr x9, [x9]
    cmp x9, #1
    cset x0, eq
    CHECK "features called once", x9
    ADR x9, feat_seed
    ldr x9, [x9]
    cmn x9, #7
    cset x0, eq
    CHECK "features seed", x9
    ADR x9, feat_bad
    ldr x9, [x9]
    cmp x9, #0
    cset x0, eq
    CHECK "features after base", #0
    MOV32 w9, 301
    ldr w10, [x19, #CH_MAXY]
    ldrsh w11, [x19, #CH_HEIGHT+37*2]
    cmp w10, w9
    ccmp w11, w9, #0, eq
    cset x0, eq
    CHECK "rescan after features", x10
    ldr w9, [x19, #CH_STATE]
    cmp w9, #CS_NEW
    cset x0, eq
    CHECK "state untouched", #0
    mov x0, x19
    bl _chunk_free
    LEAVE

; now() -> x0: this thread's CPU time in ns, which other programs do not disturb much
now:
    mov w0, #CLOCK_THREAD_CPUTIME_ID
    b _clock_gettime_nsec_np

; report(x0 text): sorts `times` and prints min, median and 95 % in microseconds -> x0 median ns
compare_u64:
    ldr x2, [x0]
    ldr x3, [x1]
    cmp x2, x3
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret
report:
    ENTER 48
    mov x20, x0
    ADR x19, times
    mov x0, x19
    mov x1, #NTIME
    mov x2, #8
    ADR x3, compare_u64
    bl _qsort
    ldr x9, [x19]
    ldr x21, [x19, #NTIME/2*8]
    ldr x11, [x19, #NTIME*95/100*8]
    ucvtf d0, x9
    ucvtf d1, x21
    ucvtf d2, x11
    F64T d3, 1000.0
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    stp d0, d1, [sp, #8]
    str d2, [sp, #24]
    str x20, [sp]
    CSTR x0, "%s: min %.2f, median %.2f, 95%% %.2f us CPU\n"
    bl _printf
    mov x0, x21
    LEAVE

test_time:
    ENTER 0
    mov x0, #42
    bl _gen_init
    mov w0, #0
    mov w1, #0
    bl _chunk_new
    mov x19, x0
    ADR x20, times
    mov w21, #0
1:  mov w0, w21
    bl scatter                      ; far apart: nothing cached
    stp w0, w1, [x19, #CH_X]
    bl now
    mov x22, x0
    mov x0, x19
    bl _terrain_base
    bl now
    sub x0, x0, x22
    str x0, [x20, w21, uxtw #3]
    add w21, w21, #1
    cmp w21, #NTIME
    b.ne 1b
    CSTR x0, "_terrain_base"
    bl report
    MOV32 x9, 8000000
    cmp x0, x9
    cset x0, lo
    CHECK "below 8 ms", #0
    ; the ring of 8 blocks around a chunk just made: 32*32 - 16*16 = 768 columns
    mov w21, #0
2:  mov w0, w21
    bl scatter
    stp w0, w1, [x19, #CH_X]
    mov x0, x19
    bl _terrain_base
    ldp w23, w24, [x19, #CH_X]
    lsl w23, w23, #4
    lsl w24, w24, #4
    bl now
    mov x22, x0
    mov w25, #-8
3:  mov w26, #-8
4:  cmp w25, #16
    ccmp w26, #16, #2, lo
    b.lo 5f
    add w0, w23, w26
    add w1, w24, w25
    bl _terrain_surface
5:  add w26, w26, #1
    cmp w26, #24
    b.ne 4b
    add w25, w25, #1
    cmp w25, #24
    b.ne 3b
    bl now
    sub x0, x0, x22
    str x0, [x20, w21, uxtw #3]
    add w21, w21, #1
    cmp w21, #NTIME
    b.ne 2b
    CSTR x0, "768 _terrain_surface around a chunk"
    bl report
    ; single calls far apart
    mov w21, #0
6:  mov w0, w21
    bl scatter
    mov w23, w0
    mov w24, w1
    bl now
    mov x22, x0
    lsl w0, w23, #4
    lsl w1, w24, #4
    bl _terrain_surface
    bl now
    sub x0, x0, x22
    str x0, [x20, w21, uxtw #3]
    add w21, w21, #1
    cmp w21, #NTIME
    b.ne 6b
    CSTR x0, "one _terrain_surface, nothing cached"
    bl report
    mov x0, x19
    bl _chunk_free
    LEAVE

; write_ppm(x0 path, x1 pixels rgb, w2 width, w3 height). The pixels start 32 bytes into their buffer.
write_ppm:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    stp x21, x22, [sp]
    sub x23, x20, #32
    mov x0, x23
    mov x1, #32
    CSTR x2, "P6%13d%12d 25"          ; 30 characters and the end
    bl _snprintf
    mov w9, #'5'
    strb w9, [x20, #-2]
    mov w9, #10
    strb w9, [x20, #-1]
    mul w9, w21, w22
    add w9, w9, w9, lsl #1
    add x2, x9, #32
    mov x0, x19
    mov x1, x23
    bl _rt_write_file
    LEAVE

; map(x0 seed, w1 x, w2 z, w3 blocks per pixel, x4 path)
map:
    ENTER 32
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov x23, x4
    bl _gen_init
    MOV32 x0, MAPW*MAPW*3+32
    bl _rt_alloc
    add x19, x0, #32
    MOV32 x0, MAPW*MAPW*4           ; per pixel: i16 y, i16 colour index
    bl _rt_alloc
    mov x24, x0
    cmp w22, #1
    b.ne 5f
    ; blocks
    mov w0, #0
    mov w1, #0
    bl _chunk_new
    mov x25, x0
    mov w26, #0                     ; chunk number
1:  and w9, w26, #MAPW/16-1
    lsr w10, w26, #6
    add w9, w9, w20, asr #4
    add w10, w10, w21, asr #4
    stp w9, w10, [x25, #CH_X]
    mov x0, x25
    bl _terrain_base
    mov w27, #0
2:  mov x0, x25
    mov w1, w27
    bl top_solid
    add w9, w0, #-MIN_Y
    lsl w9, w9, #8
    add w9, w9, w27
    add x10, x25, #CH_BLOCKS
    ldrb w11, [x10, w9, uxtw]
    mov w9, #(SEA_LEVEL-1-MIN_Y)*256
    add w9, w9, w27
    ldrb w12, [x10, w9, uxtw]
    cmp w0, #SEA_LEVEL-1
    ccmp w12, #B_AIR, #4, lt
    csel w11, w12, w11, ne
    and w9, w26, #MAPW/16-1
    lsl w9, w9, #4
    and w10, w27, #15
    add w9, w9, w10
    lsr w10, w26, #6
    lsl w10, w10, #4
    add w10, w10, w27, lsr #4
    add w9, w9, w10, lsl #10
    add x9, x24, w9, uxtw #2
    strh w0, [x9]
    strh w11, [x9, #2]
    add w27, w27, #1
    cmp w27, #256
    b.ne 2b
    add w26, w26, #1
    cmp w26, #MAPW*MAPW/256
    b.ne 1b
    ADR x28, colors
    b 7f
5:  ; biomes
    mov w26, #0
6:  and w0, w26, #MAPW-1
    lsr w1, w26, #10
    madd w0, w0, w22, w20
    madd w1, w1, w22, w21
    bl _terrain_surface
    add x9, x24, w26, uxtw #2
    strh w0, [x9]
    strh w1, [x9, #2]
    add w26, w26, #1
    cmp w26, #MAPW*MAPW
    b.ne 6b
    ADR x28, biome_colors
7:  ; shade by the height difference to the north-west, water by its depth
    mov w26, #0
8:  add x9, x24, w26, uxtw #2
    ldrsh w10, [x9]                 ; y
    ldrh w11, [x9, #2]
    mov w12, #0
    cmp w26, #MAPW+1
    b.lo 9f
    sub x9, x9, #MAPW*4 %% sub x9, x9, #4
    ldrsh w12, [x9]
    sub w12, w10, w12
9:  mov w13, #22
    cmp w22, #1
    b.eq 91f
    mov w13, #6
91: mul w12, w12, w13
    mov w13, #90
    cmp w12, w13
    csel w12, w12, w13, lt
    cmn w12, #90
    csneg w12, w12, w13, gt
    add w12, w12, #230              ; brightness of 256
    cmp w10, #SEA_LEVEL-1
    b.ge 10f
    mov w12, #SEA_LEVEL-1
    sub w12, w12, w10               ; depth
    lsl w12, w12, #2
    mov w13, #250
    subs w12, w13, w12
    mov w13, #90
    cmp w12, w13
    csel w12, w12, w13, gt
10: ldr w11, [x28, w11, uxtw #2]
    add w13, w26, w26, lsl #1
    add x13, x19, x13
.irp n, 0, 1, 2
    ubfx w14, w11, #8*\n, #8
    mul w14, w14, w12
    lsr w14, w14, #8
    mov w15, #255
    cmp w14, w15
    csel w14, w14, w15, lo
    strb w14, [x13, #\n]
.endr
    add w26, w26, #1
    cmp w26, #MAPW*MAPW
    b.ne 8b
    mov x0, x23
    mov x1, x19
    mov w2, #MAPW
    mov w3, #MAPW
    bl write_ppm
    LEAVE

; slice(x0 seed, w1 x, w2 z, x3 path)
slice:
    ENTER 0
    mov w20, w1
    mov w21, w2
    mov x23, x3
    bl _gen_init
    MOV32 x0, MAPW*SLICEH*3+32
    bl _rt_alloc
    add x19, x0, #32
    mov w0, #0
    asr w1, w21, #4
    bl _chunk_new
    mov x25, x0
    mov w26, #0                     ; chunk
1:  add w9, w26, w20, asr #4
    str w9, [x25, #CH_X]
    mov x0, x25
    bl _terrain_base
    mov w27, #0                     ; layer
2:  mov w28, #0                     ; x
3:  add x9, x25, #CH_BLOCKS
    lsl w10, w27, #8
    and w11, w21, #15
    add w10, w10, w11, lsl #4
    add w10, w10, w28
    ldrb w11, [x9, w10, uxtw]
    ADR x9, colors
    ldr w12, [x9, w11, uxtw #2]
    MOV32 w13, 0xF0D8B8
    cmp w11, #B_AIR
    csel w12, w13, w12, eq
    ; hollow blocks below their column's top are dark
    b.ne 4f
    add x9, x25, #CH_HEIGHT
    and w10, w10, #255
    ldrsh w9, [x9, w10, uxtw #1]
    sub w10, w27, #-MIN_Y
    cmp w10, w9
    MOV32 w13, 0x201010
    csel w12, w13, w12, lt
4:  mov w9, #SLICEH-1
    sub w9, w9, w27
    lsl w9, w9, #10
    add w9, w9, w26, lsl #4
    add w9, w9, w28
    add w9, w9, w9, lsl #1
    add x9, x19, w9, uxtw
    strh w12, [x9]
    lsr w12, w12, #16
    strb w12, [x9, #2]
    add w28, w28, #1
    cmp w28, #16
    b.ne 3b
    add w27, w27, #1
    cmp w27, #SLICEH
    b.ne 2b
    add w26, w26, #1
    cmp w26, #MAPW/16
    b.ne 1b
    mov x0, x23
    mov x1, x19
    mov w2, #MAPW
    mov w3, #SLICEH
    bl write_ppm
    LEAVE

; pictures(w0 argc, x1 argv)
pictures:
    ENTER 0
    mov x19, x1
    mov w28, w0
.irp n, 2, 3, 4, 5
    ldr x0, [x19, #8*\n]
    mov x1, #0
    mov w2, #10
.if \n == 5
    mov x23, #0
    cmp w28, #7
    b.ne 1f
.endif
    bl _strtoll
.if \n == 2
    mov x20, x0
.elseif \n == 3
    mov x21, x0
.elseif \n == 4
    mov x22, x0
.else
    mov x23, x0
.endif
.endr
1:  mov x0, x20
    mov w1, w21
    mov w2, w22
    cbz x23, 2f
    mov w3, w23
    ldr x4, [x19, #48]
    bl map
    b 3f
2:  ldr x3, [x19, #40]
    bl slice
3:  mov w0, #0
    LEAVE

FN _main
    ENTER 0
    bl _o_init
    cmp w0, #5
    b.gt pictures_main
    bl test_determinism
    bl test_agreement
    bl test_blocks
    bl test_biomes
    bl test_gen_chunk
    bl test_time
    mov x0, #42
    mov w1, #-512
    mov w2, #-512
    mov w3, #1
    CSTR x4, "build/terrain_map.ppm"
    bl map
    mov x0, #42
    mov w1, #-512
    mov w2, #0
    CSTR x3, "build/terrain_slice.ppm"
    bl slice
    CSTR x0, "terrain"
    bl _t_done
    LEAVE
pictures_main:
    bl pictures
    LEAVE
