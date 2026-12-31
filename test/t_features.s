; Tests _features_apply.
;   tools/t.sh features rng jmath blocks pack world            own base terrain and _terrain_surface
;   ASFLAGS="-Wa,-defsym,REAL_TERRAIN=1" tools/t.sh features rng jmath blocks noise world terrain pack
;
; Regions of 8x8 chunks are generated one by one, stitched together and then checked cell by cell
; against the base terrain: what may replace what, support, and whole trees across chunk borders.
; The expected averages come from separate Python models of Horizon's code (a torus of chunks,
; 7200 chunks per ore), not from this module. They hold for the stub's level worlds only.
.include "test.inc"
.include "testold.inc"

.set RN, 8                          ; chunks per side of a region
.set RCH, RN*RN
.set RW, RN*16
.set RLAYER, RW*RW
.set RCELLS, RLAYER*WORLD_H
.set CHB, WORLD_H*256
.set EDGE, 8                        ; outer blocks of a region that are not checked
.set THREADS, 4

.set M_HILLS, 0                     ; slopes, steps, lakes, small biomes that ignore chunk borders
.set M_SOLID, 1                     ; rock up to y 100
.set M_LATTICE, 2                   ; the same with every fourth block missing
.set M_FLAT, 3                      ; level ground at flat_y in flat_biome

.zerofill __DATA,__bss,world,RCELLS,4
.zerofill __DATA,__bss,wbase,RCELLS,4
.zerofill __DATA,__bss,wbiome,RLAYER,4
.zerofill __DATA,__bss,trunks,RLAYER,4
.zerofill __DATA,__bss,hashes,RCH*8,3
.zerofill __DATA,__bss,basehash,RCH*8,3
.zerofill __DATA,__bss,times,RCH*8,3
.zerofill __DATA,__bss,hist,256*8,3
.zerofill __DATA,__bss,ylow,256*4,3
.zerofill __DATA,__bss,yhigh,256*4,3
.zerofill __DATA,__bss,chunk0,8,3
.zerofill __DATA,__bss,threads,THREADS*8,3
.zerofill __DATA,__bss,n_trunks,8,3
.zerofill __DATA,__bss,n_forced,8,3
.zerofill __DATA,__bss,n_pumpkins,8,3
.zerofill __DATA,__bss,n_flat,8,3
.zerofill __DATA,__bss,slowest,8,3
.zerofill __DATA,__bss,surf_ns,8,3
.data
.p2align 3
seed:       .quad 12345
region_x:   .long -4                ; first chunk of the region
region_z:   .long -4
mode:       .long M_HILLS
flat_y:     .long 70
flat_biome: .long BIOME_PLAINS
.section __TEXT,__const
.p2align 1
; first y of a snow layer: 80 + (temperature - 0.15) / 0.00125 + 1, by hand
snow_line:  .short 361, 601, 601, 521, 441, 161, 32767, -64, 121, 601
.text

.macro LOADW r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STOREW r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
; hist[id] * 1000 / chunks (w-register) must be in lo..hi thousandths
.macro AVERAGE name, id, lo, hi
    mov w0, #\id
    MOV32 w1, \lo
    MOV32 w2, \hi
    CSTR x3, "\name"
    bl average
.endm
.macro HEIGHTS name, id, lo, hi
    ADR x9, ylow
    ldr w10, [x9, #\id*4]
    ADR x9, yhigh
    ldr w11, [x9, #\id*4]
    mov w12, #\lo
    mov w13, #\hi
    cmp w10, w12
    ccmp w11, w13, #0, ge
    cset x0, le
    CHECK "height range of \name", #\id
.endm

.ifndef REAL_TERRAIN
; r = |((v + 2^30) mod m) - m/2|, a triangle wave. Clobbers w9, w10.
.macro WAVE r, v, m
    mov w9, #0x40000000
    add w9, w9, \v
    mov w10, #\m
    udiv \r, w9, w10
    msub \r, \r, w10, w9
    subs \r, \r, #\m/2
    cneg \r, \r, mi
.endm
; _terrain_surface(w0 x, w1 z) -> w0 y of the topmost solid block, w1 biome
FN _terrain_surface
    LOADW w8, mode
    cmp w8, #M_FLAT
    b.ne 1f
    LOADW w0, flat_y
    LOADW w1, flat_biome
    ret
1:  cbz w8, 2f
    mov w0, #100
    mov w1, #BIOME_OCEAN
    ret
2:  ; hills: 54..85, with steps of 3 blocks
    WAVE w2, w0, 71
    WAVE w3, w1, 90
    mov w4, #3
    udiv w3, w3, w4
    add w2, w3, w2, lsr #1
    add w2, w2, #54
    asr w3, w0, #3
    eor w3, w3, w1, asr #3
    tst w3, #7
    add w3, w2, #3
    csel w2, w3, w2, eq
    ; a biome per cell of 23x19 blocks
    mov w9, #0x40000000
    add w3, w0, w9
    add w4, w1, w9
    mov w5, #23
    udiv w3, w3, w5
    mov w5, #19
    udiv w4, w4, w5
    MOV32 w5, 0x9e3779b1
    mul w3, w3, w5
    add w3, w3, w4
    MOV32 w5, 0x85ebca77
    mul w3, w3, w5
    eor w3, w3, w3, lsr #15
    mul w3, w3, w5
    lsr w3, w3, #20
    mov w5, #9
    udiv w4, w3, w5
    msub w3, w4, w5, w3
    add w1, w3, #1
    mov w0, w2
    cmp w0, #SEA_LEVEL-1
    b.ge 3f
    cmp w1, #BIOME_SWAMP
    csel w1, w1, wzr, eq            ; ocean
3:  ret

; make_base(chunk): blocks and biomes to go with the stub
make_base:
    ENTER
    mov x19, x0
    ldp w20, w21, [x19, #CH_X]
    lsl w20, w20, #4
    lsl w21, w21, #4
    LOADW w28, mode
    mov w22, #0                     ; column
1:  and w0, w22, #15
    add w23, w20, w0
    add w24, w21, w22, lsr #4
    mov w0, w23
    mov w1, w24
    bl _terrain_surface
    mov w25, w0
    mov w26, w1
    add x2, x19, #CH_BIOME
    strb w26, [x2, w22, uxtw]
    add x2, x19, #CH_BLOCKS
    add x2, x2, w22, uxtw
    mov w3, #MIN_Y
2:  mov w4, #B_AIR
    cmp w3, w25
    b.gt 5f
    ; rock, or the layer on top
    cmp w3, #0
    mov w4, #B_STONE
    mov w5, #B_DEEPSLATE
    csel w4, w5, w4, lt
    cmp w28, #M_SOLID
    b.eq 6f
    cmp w28, #M_LATTICE
    b.ne 3f
    add w5, w23, w24
    add w5, w5, w3
    tst w5, #3
    csel w4, wzr, w4, eq
    b 6f
3:  sub w5, w25, w3                 ; depth
    cmp w5, #4
    b.hs 4f
    cmp w26, #BIOME_DESERT
    ccmp w26, #BIOME_BEACH, #4, ne
    mov w4, #B_SAND
    b.eq 6f
    mov w4, #B_DIRT
    cbnz w5, 6f
    cmp w25, #SEA_LEVEL-1
    b.lt 6f
    mov w4, #B_GRASS_BLOCK
    cmp w26, #BIOME_SNOWY
    mov w5, #B_SNOWY_GRASS
    csel w4, w5, w4, eq
    b 6f
4:  cmp w5, #7                      ; some caves in the hills
    b.lo 6f
    cbnz w28, 6f
    lsl w5, w23, #3
    sub w5, w5, w23
    add w6, w24, w24, lsl #1
    add w5, w5, w6
    add w6, w3, w3, lsl #2
    add w5, w5, w6
    and w5, w5, #63
    cmp w5, #7
    csel w4, wzr, w4, lo
    b 6f
5:  cmp w3, #SEA_LEVEL-1
    b.gt 6f
    mov w4, #B_WATER
6:  strb w4, [x2]
    add x2, x2, #256
    add w3, w3, #1
    cmp w3, #MAX_Y
    b.lt 2b
    add w22, w22, #1
    cmp w22, #256
    b.lo 1b
    LEAVE
.else
make_base:
    b _terrain_base
.endif

; new_chunk(w0 cx, w1 cz) -> a zeroed chunk
new_chunk:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    MOV32 x0, CH_SIZE
    bl _rt_alloc
    ldp w1, w2, [sp, #16]
    stp w1, w2, [x0, #CH_X]
    ldp x29, x30, [sp], #32
    ret

; region_xz(w0 index) -> w0 cx, w1 cz
region_xz:
    LOADW w1, region_x
    LOADW w2, region_z
    and w3, w0, #RN-1
    add w1, w1, w3
    add w2, w2, w0, lsr #3
    mov w0, w1
    mov w1, w2
    ret

; stitch(x0 region array, x1 chunk, w2 index): copies the chunk's blocks to their place
stitch:
    and w3, w2, #RN-1
    lsr w4, w2, #3
    lsl w4, w4, #11                 ; z * 16 * RW
    add w4, w4, w3, lsl #4
    add x0, x0, x4
    add x1, x1, #CH_BLOCKS
    mov w5, #WORLD_H
1:  mov w6, #16
    mov x7, x0
2:  ldr q0, [x1], #16
    str q0, [x7], #RW
    subs w6, w6, #1
    b.ne 2b
    add x0, x0, #RLAYER>>12, lsl #12
    subs w5, w5, #1
    b.ne 1b
    ret

; worker(x0 multiplier): makes all chunks of the region in an order of its own -> mismatches, plus
; 1000 for each chunk whose base terrain already differed
worker:
    ENTER
    mov x19, x0
    mov w0, #0
    mov w1, #0
    bl new_chunk
    mov x20, x0
    mov w21, #0
    mov x23, #0
1:  mul w22, w21, w19
    add w22, w22, w19
    and w22, w22, #RCH-1
    mov w0, w22
    bl region_xz
    stp w0, w1, [x20, #CH_X]
    mov x0, x20
    bl make_base
    add x0, x20, #CH_BLOCKS
    MOV32 x1, CHB
    bl _rt_hash64
    ADR x1, basehash
    ldr x1, [x1, w22, uxtw #3]
    add x2, x23, #1000
    cmp x0, x1
    csel x23, x23, x2, eq
    mov x0, x20
    LOADW x1, seed
    bl _features_apply
    add x0, x20, #CH_BLOCKS
    MOV32 x1, CHB
    bl _rt_hash64
    ADR x1, hashes
    ldr x1, [x1, w22, uxtw #3]
    cmp x0, x1
    cinc x23, x23, ne
    add w21, w21, #1
    cmp w21, #RCH
    b.lo 1b
    mov x0, x20
    bl _rt_free
    mov x0, x23
    LEAVE

; do_region: generates the region, checks repeatability and then the content
do_region:
    ENTER 32
    LOADW x19, chunk0
    ; In order, with times and hashes
    mov w20, #0
1:  mov w0, w20
    bl region_xz
    stp w0, w1, [x19, #CH_X]
    mov x0, x19
    bl make_base
    ADR x0, wbase
    mov x1, x19
    mov w2, w20
    bl stitch
    add x0, x19, #CH_BLOCKS
    MOV32 x1, CHB
    bl _rt_hash64
    ADR x1, basehash
    str x0, [x1, w20, uxtw #3]
    ; biomes
    ADR x0, wbiome
    and w3, w20, #RN-1
    lsr w4, w20, #3
    lsl w4, w4, #11
    add w4, w4, w3, lsl #4
    add x0, x0, x4
    add x1, x19, #CH_BIOME
    mov w2, #16
2:  ldr q0, [x1], #16
    str q0, [x0], #RW
    subs w2, w2, #1
    b.ne 2b
    ; Everything but blocks must stay as it is: fill it with a pattern
    add x0, x19, #CH_STATE
    mov w1, #0xa5
    mov x2, #CH_BIOME-CH_STATE
    bl _memset
    MOV32 x0, CH_LIGHT
    add x0, x19, x0
    mov w1, #0x3c
    MOV32 x2, CHB
    bl _memset
    mov x0, x19
    mov x1, #CH_BLOCKS
    bl _rt_hash64
    mov x21, x0
    MOV32 x0, CH_LIGHT
    add x0, x19, x0
    MOV32 x1, CHB
    bl _rt_hash64
    mov x22, x0
    bl _rt_time_ns
    mov x23, x0
    mov x0, x19
    LOADW x1, seed
    CKCALL _features_apply
    bl _rt_time_ns
    sub x0, x0, x23
    ADR x1, times
    str x0, [x1, w20, uxtw #3]
    mov x0, x19
    mov x1, #CH_BLOCKS
    bl _rt_hash64
    cmp x0, x21
    cset x0, eq
    CHECK "writes only blocks (header)", x20
    MOV32 x0, CH_LIGHT
    add x0, x19, x0
    MOV32 x1, CHB
    bl _rt_hash64
    cmp x0, x22
    cset x0, eq
    CHECK "writes only blocks (light)", x20
    ADR x0, world
    mov x1, x19
    mov w2, w20
    bl stitch
    add x0, x19, #CH_BLOCKS
    MOV32 x1, CHB
    bl _rt_hash64
    ADR x1, hashes
    str x0, [x1, w20, uxtw #3]
    add w20, w20, #1
    cmp w20, #RCH
    b.lo 1b

    ; In four other orders at the same time
    mov w20, #0
3:  ADR x0, threads
    add x0, x0, w20, uxtw #3
    mov x1, #0
    ADR x2, worker
    mov w3, #14
    mul w3, w3, w20
    add w3, w3, #21
    bl _pthread_create
    add w20, w20, #1
    cmp w20, #THREADS
    b.lo 3b
    mov w20, #0
4:  ADR x0, threads
    ldr x0, [x0, w20, uxtw #3]
    mov x1, sp
    bl _pthread_join
    ldr x24, [sp]
    cmp x24, #0
    cset x0, eq
    CHECK "same chunks in any order, on any thread (count)", x24
    add w20, w20, #1
    cmp w20, #THREADS
    b.lo 4b

    bl sort_times
    ADR x0, times
    ldr x1, [x0, #RCH*4]            ; median
    ldr x2, [x0, #RCH*8-8]
    mov x3, #1000
    udiv x1, x1, x3
    udiv x2, x2, x3
    LOADW x3, slowest
    cmp x1, x3
    csel x3, x1, x3, hi
    STOREW x3, slowest
    stp x1, x2, [sp]
    bl check_region
    LOADW x0, n_trunks
    str x0, [sp, #16]
    CSTR x0, "  region: median %ld us, slowest %ld us, %ld trunks so far\n"
    bl _printf
    LEAVE

sort_times:
    ADR x0, times
    mov x1, #1
1:  ldr x2, [x0, x1, lsl #3]
    mov x3, x1
2:  sub x4, x3, #1
    ldr x5, [x0, x4, lsl #3]
    cmp x5, x2
    b.ls 3f
    str x5, [x0, x3, lsl #3]
    mov x3, x4
    cbnz x3, 2b
3:  str x2, [x0, x3, lsl #3]
    add x1, x1, #1
    cmp x1, #RCH
    b.lo 1b
    ret

; Flags for block ids in x-register n: w<n> = 1 if solid
.macro SOLID n
    ADR x9, _block_props
    add x9, x9, x\n, lsl #5
    ldr w\n, [x9]
    and w\n, w\n, #BF_SOLID
.endm

; check_region: x19 cell of world, x20 the same cell of wbase, w21 x, w22 z, w23 y + 64
check_region:
    ENTER
    ; Where the trunks stand. A trunk begins at a log without a log below.
    ADR x0, trunks
    mov x1, #RLAYER
    bl _bzero
    ADR x1, world
    ADR x2, trunks
    MOV32 x3, RCELLS-RLAYER
    mov x4, #RLAYER
1:  add x5, x1, x4
    ldrb w6, [x5]
    bl is_log
    b.ne 2f
    sub x7, x5, #RLAYER>>12, lsl #12
    ldrb w7, [x7]
    cmp w7, w6
    b.eq 2f
    and x7, x4, #RLAYER-1
    strb w6, [x2, x7]
2:  add x4, x4, #1
    cmp x4, x3
    b.lo 1b

    mov w23, #1
3:  mov w22, #EDGE
4:  mov w21, #EDGE
5:  add w0, w21, w22, lsl #7
    add w0, w0, w23, lsl #14
    ADR x19, world
    ADR x20, wbase
    add x19, x19, x0
    add x20, x20, x0
    ldrb w24, [x19]
    ldrb w25, [x20]
    cbz w24, 6f
    bl check_cell
    b 7f
6:  cmp w25, #0                     ; nothing may be removed
    cset x0, eq
    CHECK "block removed", x23
7:  add w21, w21, #1
    cmp w21, #RW-EDGE
    b.lo 5b
    add w22, w22, #1
    cmp w22, #RW-EDGE
    b.lo 4b
    add w23, w23, #1
    cmp w23, #WORLD_H-1
    b.lo 3b
    LEAVE

; is_log: eq when the id in w6 is a log. Keeps everything else.
is_log:
    cmp w6, #B_OAK_LOG
    b.eq 1f
    cmp w6, #B_BIRCH_LOG
    b.eq 1f
    cmp w6, #B_SPRUCE_LOG
1:  ret

; ok = 1 if the id in w is one of the listed ids. Clobbers x0, x9, x10.
.macro ONEOF w, ids:vararg
    mov w10, #0
.irp id, \ids
    mov w9, #\id
    cmp \w, w9
    cset w9, eq
    orr w10, w10, w9
.endr
    mov w0, w10
.endm

; check_cell: a cell that is not air, in check_region's registers: w24 now, w25 before
check_cell:
    ENTER
    sub x26, x19, #RLAYER>>12, lsl #12
    ldrb w26, [x26]                 ; below
    add x27, x19, #RLAYER>>12, lsl #12
    ldrb w27, [x27]                 ; above
    ADR x0, hist
    ldr x1, [x0, w24, uxtw #3]
    add x1, x1, #1
    str x1, [x0, w24, uxtw #3]

    ; What may replace what
    cmp w24, w25
    b.eq 10f
    cbz w25, 1f
    mov w6, w27
    bl is_log
    b.eq 3f
    cmp w25, #B_STONE
    ccmp w25, #B_DEEPSLATE, #4, ne
    b.eq 2f
    cmp w25, #B_DIRT
    b.eq 4f
    ONEOF w25, B_GRASS_BLOCK, B_SNOWY_GRASS
    mov w28, w0
    ONEOF w24, B_GRASS_BLOCK, B_SNOWY_GRASS
    and w0, w0, w28
    CHECK "only grass turns snowy and back", x25
    b 10f
1:  ONEOF w24, B_OAK_LOG, B_OAK_LEAVES, B_BIRCH_LOG, B_BIRCH_LEAVES, B_SPRUCE_LOG, B_SPRUCE_LEAVES, B_SHORT_GRASS, B_DANDELION, B_POPPY, B_CACTUS, B_PUMPKIN, B_SNOW
    CHECK "only plants, trees and snow go into air", x24
    b 10f
2:  cmp w24, #B_CLAY                ; a dirt blob that a clay disk met
    b.eq 4f
    ONEOF w24, B_COAL_ORE, B_IRON_ORE, B_GOLD_ORE, B_DIAMOND_ORE, B_REDSTONE_ORE, B_LAPIS_ORE, B_COPPER_ORE, B_DIRT, B_GRAVEL
    CHECK "only ores, dirt and gravel go into rock", x24
    b 10f
3:  ; below a trunk
    cmp w24, #B_DIRT
    cset x0, eq
    CHECK "dirt below a trunk", x24
    ONEOF w25, B_GRASS_BLOCK, B_SNOWY_GRASS, B_DIRT
    cbnz w0, 10f
    LOADW x0, n_forced              ; grew on something else than soil
    add x0, x0, #1
    STOREW x0, n_forced
    b 10f
4:  ; Clay disks have their centre in the water, at most one block up or down and three aside. They
    ; may run on under the shore.
    mov w28, #0
    sub x1, x19, #RLAYER>>12, lsl #12
    mov w2, #3
5:  mov w3, #-3
51: mov w4, #-3
52: add w5, w4, w3, lsl #7
    ldrb w5, [x1, w5, sxtw]
    cmp w5, #B_WATER
    csinc w28, w28, wzr, ne
    add w4, w4, #1
    cmp w4, #3
    b.le 52b
    add w3, w3, #1
    cmp w3, #3
    b.le 51b
    add x1, x1, #RLAYER>>12, lsl #12
    subs w2, w2, #1
    b.ne 5b
    cmp w24, #B_CLAY
    csel w0, w28, wzr, eq
    CHECK "clay replaces dirt near water", x23

10: mov w6, w24
    bl is_log
    b.eq 20f
    ONEOF w24, B_OAK_LEAVES, B_BIRCH_LEAVES, B_SPRUCE_LEAVES
    cbnz w0, 30f
    ONEOF w24, B_SHORT_GRASS, B_DANDELION, B_POPPY
    cbnz w0, 40f
    cmp w24, #B_PUMPKIN
    b.eq 41f
    cmp w24, #B_CACTUS
    b.eq 42f
    cmp w24, #B_SNOW
    b.eq 43f
    mov w9, #B_SNOWY_GRASS
    cmp w24, w9
    b.eq 44f
    cmp w24, #B_GRASS_BLOCK
    b.ne 99f
    cmp w27, #B_SNOW
    cset x0, ne
    CHECK "grass under snow is snowy", x23
    b 99f

20: ; A log stands on its own kind or on dirt out of the water, and leads to leaves
    cmp w26, w24
    b.eq 21f
    cmp w26, #B_DIRT
    cset w0, eq
    cmp w23, #SEA_LEVEL+64
    csel w0, w0, wzr, ge
    CHECK "a trunk starts on dry dirt", x23
    LOADW x0, n_trunks
    add x0, x0, #1
    STOREW x0, n_trunks
21: cmp w27, w24
    b.eq 99f
    ONEOF w27, B_OAK_LEAVES, B_BIRCH_LEAVES, B_SPRUCE_LEAVES
    CHECK "leaves on top of a trunk", x23
    cmp w24, #B_SPRUCE_LOG
    b.eq 25f
    ; Oak and birch: the two wide layers beside the top of the trunk lack at most their corners
    mov w0, #1
    sub x1, x19, #RLAYER>>12, lsl #12       ; one below the top log
    sub x1, x1, #RLAYER>>12, lsl #12
    mov w2, #2
22: mov w3, #-2                     ; dz
23: mov w4, #-2                     ; dx
24: mul w5, w3, w4
    cmp w5, #4
    b.eq 245f
    cmn w5, #4
    b.eq 245f
    add w5, w4, w3, lsl #7
    ldrb w5, [x1, w5, sxtw]
    cmp w5, #0
    csel w0, w0, wzr, ne
245: add w4, w4, #1
    cmp w4, #2
    b.le 24b
    add w3, w3, #1
    cmp w3, #2
    b.le 23b
    add x1, x1, #RLAYER>>12, lsl #12
    subs w2, w2, #1
    b.ne 22b
    CHECK "oak and birch crowns are whole", x21
    b 99f
25: ; Spruces: every leaf straight beside the trunk that no other spruce can explain has a
    ; counterpart on the other three sides
    sub x26, x19, #RLAYER>>12, lsl #12
    sub x26, x26, #RLAYER>>12, lsl #12      ; from two below the top log to one above
    mov w27, #4
26: mov w28, #1                     ; distance
27: mov w0, w28
    mov x1, x26
    bl spruce_ring
    CHECK "spruce crowns are whole", x21
    add w28, w28, #1
    cmp w28, #3
    b.le 27b
    add x26, x26, #RLAYER>>12, lsl #12
    subs w27, w27, #1
    b.ne 26b
    b 99f

30: ; A leaf has a trunk of its kind within three blocks
    sub w0, w24, #1
    mov w1, w21
    mov w2, w22
    mov w3, #-1
    bl trunk_near
    CHECK "a leaf belongs to a tree", x21
    b 99f

40: ONEOF w26, B_GRASS_BLOCK, B_SNOWY_GRASS, B_DIRT
    CHECK "plants stand on soil", x24
    b 99f
41: ONEOF w26, B_GRASS_BLOCK, B_SNOWY_GRASS
    CHECK "pumpkins stand on grass", x26
    b 99f
42: ONEOF w26, B_SAND, B_CACTUS
    CHECK "a cactus stands on sand", x26
    ldrb w1, [x19, #-1]
    ldrb w2, [x19, #1]
    ldrb w3, [x19, #RW]
    ldurb w4, [x19, #-RW]
    SOLID 1
    SOLID 2
    SOLID 3
    SOLID 4
    orr w0, w1, w2
    orr w0, w0, w3
    orr w0, w0, w4
    eor w0, w0, #1
    CHECK "nothing solid beside a cactus", x21
    b 99f
43: ; snow
    ADR x9, _block_props
    add x9, x9, x26, lsl #5
    ldrb w0, [x9, #BP_SHAPE]
    cmp w0, #SH_CUBE
    ccmp w26, #B_ICE, #4, eq
    cset x0, ne
    CHECK "snow lies on full blocks", x26
    cmp w27, #0
    cset x0, eq
    CHECK "nothing on snow", x27
    ADR x9, wbiome
    add w10, w21, w22, lsl #7
    ldrb w10, [x9, w10, uxtw]
    ADR x9, snow_line
    ldrsh w9, [x9, w10, uxtw #1]
    sub w10, w23, #64
    cmp w10, w9
    cset x0, ge
    CHECK "snow only where it is cold", x23
    b 99f
44: cmp w27, #B_SNOW
    cset x0, eq
    CHECK "snowy grass has snow on it", x23
99: LEAVE

; trunk_near(w0 log id, w1 x, w2 z, w3 column z<<7|x to ignore or -1) -> 1 if such a trunk stands
; within three blocks. Keeps w1-w3.
trunk_near:
    ADR x9, trunks
    sub w10, w2, #3
1:  sub w11, w1, #3
2:  add w12, w11, w10, lsl #7
    cmp w12, w3
    b.eq 3f
    ldrb w13, [x9, w12, uxtw]
    cmp w13, w0
    b.eq 4f
3:  add w11, w11, #1
    add w13, w1, #3
    cmp w11, w13
    b.le 2b
    add w10, w10, #1
    add w13, w2, #3
    cmp w10, w13
    b.le 1b
    mov w0, #0
    ret
4:  mov w0, #1
    ret

; spruce_ring(w0 distance, x1 trunk cell of the layer), w21/w22 the trunk -> 1 if the four cells
; agree. Leaves another spruce may have placed prove nothing.
spruce_ring:
    ENTER 32
    mov w25, w0
    mov x26, x1
    mov w23, #0                     ; cells that are not air
    mov w24, #0                     ; 1 if this tree has leaves at this distance
    mov w27, #0
1:  mov w1, w21
    mov w2, w22
    neg w3, w25
    tst w27, #1
    csel w3, w3, w25, ne
    tbnz w27, #1, 2f
    add w1, w1, w3
    b 3f
2:  add w2, w2, w3
3:  sub w4, w1, w21
    sub w5, w2, w22
    add w4, w4, w5, lsl #7
    ldrb w28, [x26, w4, sxtw]
    cbz w28, 4f
    add w23, w23, #1
    cmp w28, #B_SPRUCE_LEAVES
    b.ne 4f
    mov w0, #B_SPRUCE_LOG
    add w3, w21, w22, lsl #7
    bl trunk_near
    cbnz w0, 4f
    mov w24, #1
4:  add w27, w27, #1
    cmp w27, #4
    b.lo 1b
    cmp w23, #4
    ccmp w24, #0, #4, ne
    cset x0, eq
    LEAVE

.ifndef REAL_TERRAIN
; run_flat(w0 chunks per side): applies the features to a square of chunks around the origin and
; fills hist, ylow, yhigh and n_trunks
run_flat:
    ENTER
    mov w20, w0
    mul w1, w0, w0
    STOREW x1, n_flat
    STOREW xzr, n_trunks
    ADR x0, hist
    mov x1, #256*8
    bl _bzero
    ADR x0, ylow
    mov w1, #0x7f
    mov x2, #1024
    bl _memset
    ADR x0, yhigh
    mov w1, #0x80
    mov x2, #1024
    bl _memset
    mov w0, #0
    mov w1, #0
    bl new_chunk
    mov x19, x0
    mul w21, w20, w20
1:  sub w21, w21, #1
    udiv w1, w21, w20
    msub w0, w1, w20, w21
    sub w0, w0, w20, lsr #1
    sub w1, w1, w20, lsr #1
    stp w0, w1, [x19, #CH_X]
    mov x0, x19
    bl make_base
    mov x0, x19
    LOADW x1, seed
    bl _features_apply
    add x0, x19, #CH_BLOCKS
    ADR x1, hist
    ADR x2, ylow
    ADR x3, yhigh
    mov w4, #0
    MOV32 w5, CHB
2:  ldrb w6, [x0], #1
    cbz w6, 4f
    ldr x7, [x1, w6, uxtw #3]
    add x7, x7, #1
    str x7, [x1, w6, uxtw #3]
    lsr w7, w4, #8
    sub w7, w7, #64
    ldr w8, [x2, w6, uxtw #2]
    cmp w7, w8
    csel w8, w7, w8, lt
    str w8, [x2, w6, uxtw #2]
    ldr w8, [x3, w6, uxtw #2]
    cmp w7, w8
    csel w8, w7, w8, gt
    str w8, [x3, w6, uxtw #2]
    bl is_log
    b.ne 4f
    sub x8, x0, #257
    ldrb w7, [x8]
    cmp w7, w6
    b.eq 4f
    LOADW x7, n_trunks
    add x7, x7, #1
    STOREW x7, n_trunks
4:  add w4, w4, #1
    cmp w4, w5
    b.lo 2b
    cbnz w21, 1b
    ADR x1, hist
    ldr x0, [x1, #B_PUMPKIN*8]
    LOADW x2, n_pumpkins
    add x2, x2, x0
    STOREW x2, n_pumpkins
    mov x0, x19
    bl _rt_free
    LEAVE

; average(w0 id or 255 for trunks, w1 low, w2 high, x3 name)
average:
    ENTER 32
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    ADR x9, hist
    ldr x23, [x9, w19, uxtw #3]
    LOADW x10, n_trunks
    cmp w19, #255
    csel x23, x10, x23, eq
    mov x9, #1000
    mul x23, x23, x9
    LOADW x9, n_flat
    udiv x23, x23, x9
    stp x22, x23, [sp]
    stp x20, x21, [sp, #16]
    CSTR x0, "  %-16s %8ld per 1000 chunks, expected %ld..%ld\n"
    bl _printf
    cmp x23, x20
    ccmp x23, x21, #2, hs
    cset x0, ls
    mov x1, x22
    mov x2, x23
    bl _t_check
    LEAVE

; flat(w0 biome, w1 y, w2 chunks per side): each run has another seed
flat:
    LOADW x9, seed
    add x9, x9, #1
    STOREW x9, seed
    mov w9, #M_FLAT
    STOREW w9, mode
    STOREW w0, flat_biome
    STOREW w1, flat_y
    mov w0, w2
    b run_flat
.endif

FN _main
    ENTER 32
    bl _o_init
    bl _jm_init
    mov w0, #0
    mov w1, #0
    bl new_chunk
    STOREW x0, chunk0

.ifndef REAL_TERRAIN
    ; Regions: across the origin, far out, another seed
    bl do_region
    MOV32 w0, -1000003
    STOREW w0, region_x
    MOV32 w0, 777777
    STOREW w0, region_z
    bl do_region
    MOV64 x0, -987654321012345
    STOREW x0, seed
    bl do_region
    LOADW x0, n_forced
    cmp x0, #0
    cset x0, eq
    CHECK "trees only grow on soil", #0
    ; every kind of thing showed up
    ADR x19, hist
.irp id, B_COAL_ORE, B_IRON_ORE, B_GOLD_ORE, B_DIAMOND_ORE, B_REDSTONE_ORE, B_LAPIS_ORE, B_COPPER_ORE, B_CLAY, B_OAK_LOG, B_BIRCH_LOG, B_SPRUCE_LOG, B_CACTUS, B_SHORT_GRASS, B_DANDELION, B_POPPY, B_SNOW
    ldr x0, [x19, #\id*8]
    cmp x0, #0
    cset x0, ne
    CHECK "present in the hills", #\id
.endr

    ; Ores in solid rock: averages per 1000 chunks, 4 % (the rare ones 6 %) around the model's
    mov w0, #M_SOLID
    STOREW w0, mode
    mov w0, #30
    bl run_flat
    AVERAGE "dirt", B_DIRT, 474000, 513000
    AVERAGE "gravel", B_GRAVEL, 628000, 681000
    AVERAGE "coal", B_COAL_ORE, 227500, 246500
    AVERAGE "iron", B_IRON_ORE, 87800, 95100
    AVERAGE "copper", B_COPPER_ORE, 121600, 131700
    AVERAGE "gold", B_GOLD_ORE, 28200, 30600
    AVERAGE "redstone", B_REDSTONE_ORE, 41300, 44800
    AVERAGE "diamond", B_DIAMOND_ORE, 26900, 30300
    AVERAGE "lapis", B_LAPIS_ORE, 27300, 29600
    ; Highest and lowest origin, less 2 and the radius below, plus the radius above
    HEIGHTS "coal", B_COAL_ORE, -4, 100
    HEIGHTS "iron", B_IRON_ORE, -64, 100
    HEIGHTS "copper", B_COPPER_ORE, -20, 100
    HEIGHTS "gold", B_GOLD_ORE, -64, 34
    HEIGHTS "redstone", B_REDSTONE_ORE, -64, 16
    HEIGHTS "diamond", B_DIAMOND_ORE, -64, 18
    HEIGHTS "lapis", B_LAPIS_ORE, -64, 65

    ; With air in the rock, the ores that shun air get rarer
    mov w0, #M_LATTICE
    STOREW w0, mode
    mov w0, #30
    bl run_flat
    AVERAGE "coal, holes", B_COAL_ORE, 114300, 123900
    AVERAGE "iron, holes", B_IRON_ORE, 65900, 71400
    AVERAGE "gold, holes", B_GOLD_ORE, 13900, 15700
    AVERAGE "diamond, holes", B_DIAMOND_ORE, 10900, 12400
    AVERAGE "lapis, holes", B_LAPIS_ORE, 11400, 12500

    ; Densities on level ground. The model puts vanilla's trees at 6859 (forest), 6838 (birch),
    ; 6387 (taiga), 100 (snowy), 49 (plains), 103 (mountains) and 1849 (swamp) per 1000 chunks.
    mov w0, #BIOME_FOREST
    mov w1, #70
    mov w2, #50
    bl flat
    AVERAGE "forest trees", 255, 6300, 7000
    AVERAGE "forest grass", B_SHORT_GRASS, 13500, 15900
    ADR x19, hist
    ldr x0, [x19, #B_BIRCH_LOG*8]
    ldr x1, [x19, #B_OAK_LOG*8]
    add x1, x1, x0
    mov x2, #100
    mul x0, x0, x2
    udiv x0, x0, x1                 ; 20 % of the trees, 6 of 5.8 logs each
    sub x0, x0, #20
    cmp x0, #6
    cset x0, ls
    CHECK "a fifth of the forest is birch", #0
    mov w0, #BIOME_BIRCH_FOREST
    mov w1, #70
    mov w2, #20
    bl flat
    AVERAGE "birch trees", 255, 6200, 7000
    AVERAGE "no oaks there", B_OAK_LOG, 0, 0
    mov w0, #BIOME_TAIGA
    mov w1, #70
    mov w2, #20
    bl flat
    AVERAGE "taiga trees", 255, 5700, 6500
    mov w0, #BIOME_SNOWY
    mov w1, #70
    mov w2, #50
    bl flat
    AVERAGE "snowy trees", 255, 75, 125
    AVERAGE "snow", B_SNOW, 246000, 253000
    mov w0, #BIOME_PLAINS
    mov w1, #70
    mov w2, #50
    bl flat
    AVERAGE "plains trees", 255, 36, 66
    AVERAGE "plains grass", B_SHORT_GRASS, 65000, 69500
    ADR x19, hist
    ldr x0, [x19, #B_POPPY*8]
    ldr x1, [x19, #B_DANDELION*8]
    add x0, x0, x1
    str x0, [x19, #250*8]
    AVERAGE "plains flowers", 250, 1900, 2900
    mov w0, #BIOME_MOUNTAINS
    mov w1, #70
    mov w2, #50
    bl flat
    AVERAGE "mountain trees", 255, 75, 130
    mov w0, #BIOME_SWAMP
    mov w1, #70
    mov w2, #20
    bl flat
    AVERAGE "swamp trees", 255, 1650, 2050
    AVERAGE "swamp grass", B_SHORT_GRASS, 34500, 38000
    mov w0, #BIOME_DESERT
    mov w1, #70
    mov w2, #60
    bl flat
    AVERAGE "desert trees", 255, 0, 0
    AVERAGE "desert grass", B_SHORT_GRASS, 0, 0
    AVERAGE "cactus blocks", B_CACTUS, 330, 600
    ; pumpkins over the 11200 chunks with grass so far
    LOADW x0, n_pumpkins
    ADR x1, hist
    str x0, [x1, #251*8]
    mov w0, #11200
    STOREW x0, n_flat
    AVERAGE "pumpkins", 251, 35, 110

    ; Snow in the mountains starts with the layer at y 121. No trees that high.
    mov w0, #BIOME_MOUNTAINS
    mov w1, #119
    mov w2, #10
    bl flat
    AVERAGE "snow at 120", B_SNOW, 0, 2000   ; only on pumpkins, which are a block higher
    mov w0, #BIOME_MOUNTAINS
    mov w1, #120
    mov w2, #10
    bl flat
    AVERAGE "snow at 121", B_SNOW, 246000, 256000
    AVERAGE "trees up there", 255, 0, 0
    ; No trees with their feet in the water
    mov w0, #BIOME_FOREST
    mov w1, #61
    mov w2, #10
    bl flat
    AVERAGE "trees in water", 255, 0, 0
    AVERAGE "grass in water", B_SHORT_GRASS, 0, 0
    mov w0, #BIOME_FOREST
    mov w1, #62
    mov w2, #10
    bl flat
    AVERAGE "trees on shore", 255, 5900, 7300
.else
    LOADW x0, seed
    bl _gen_init
    mov w19, #0
1:  ; Regions along a spiral arm, so that many biomes are seen
    mov w1, #37
    mul w0, w19, w1
    sub w0, w0, #200
    STOREW w0, region_x
    mov w1, #-53
    mul w0, w19, w1
    add w0, w0, #90
    STOREW w0, region_z
    bl do_region
    add w19, w19, #1
    cmp w19, #12
    b.lo 1b
    ; Cost of the terrain's half, for comparison
    LOADW x19, chunk0
    bl _rt_time_ns
    mov x20, x0
    mov w21, #0
2:  mov w0, w21
    mov w1, #500
    bl _terrain_surface
    add w21, w21, #1
    cmp w21, #4096
    b.lo 2b
    bl _rt_time_ns
    sub x0, x0, x20
    lsr x0, x0, #12
    LOADW x1, n_forced
    stp x0, x1, [sp]
    CSTR x0, "  _terrain_surface %ld ns per column, %ld trunks on ground that was not soil\n"
    bl _printf
    ADR x19, hist
    mov w20, #0
3:  ldr x0, [x19, w20, uxtw #3]
    cbz x0, 4f
    ADR x1, _block_props
    add x1, x1, x20, lsl #5
    ldr x1, [x1, #BP_NAME]
    stp x1, x0, [sp]
    CSTR x0, "  %-28s %ld\n"
    bl _printf
4:  add w20, w20, #1
    cmp w20, #NUM_BLOCKS
    b.lo 3b
.endif
    ; The median of the slowest region. The limit is 3 ms.
    LOADW x1, slowest
    mov x2, #3000
    cmp x1, x2
    cset x0, lo
    CHECK "under 3 ms per chunk", x1
    CSTR x0, "features"
    bl _t_done
    LEAVE
