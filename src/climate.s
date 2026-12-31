; Biomes: the climate search over the player's biome parameter tables, the End's rule, the biomes of a chunk's
; quarters and the zoom from quarters to blocks.
; Port of horizon-world/src/worldgen/climate.rs, climate/index.rs, biome_source.rs, biome_chunk.rs and
; horizon-core/src/biome.rs.
; Vanilla's search tree decides ties: the first nearest leaf in tree order wins, unless the previous result is
; as near. The tree is built once for that order. The search itself is another one with the same answer: the
; tables hold few depth intervals, and within a column only the depth changes, so it finds the nearest leaf
; without the depth once per column and depth interval and adds the depth afterwards.
.include "macros.inc"
.include "contract.inc"
.include "worldgen.inc"

.set MAXK, 16           ; depth intervals, CL_KEYS for others
.set RADIX, 19          ; children of a tree node

; CL: a generator's biome source (WG_CLIM)
.set CL_KIND, 0         ; u32 0 climate table, 1 the End
.set CL_K, 4            ; u32 depth intervals
.set CL_BIOMES, 8       ; u16* biome of a leaf
.set CL_ZSEED, 16       ; i64 obfuscated seed
.set CL_LEAVES, 24      ; LF* in tree order
.set CL_N, 32           ; u32 leaves
.set CL_END, 36         ; u32[5]: center, highlands, midlands, small islands, barrens
.set CL_CLASS, 64       ; CK[MAXK]
.set CL_SIZE, 64 + MAXK*32
; CK: the leaves of one depth interval
.set CK_MIN, 0          ; i32 depth
.set CK_MAX, 4          ; i32, less one as in all boxes here: distances count from there
.set CK_FIRST, 8        ; u32 its first leaf
.set CK_COUNT, 12       ; u32
.set CK_GROUPS, 16      ; BG* of four leaves each, a multiple of 8
.set CK_BOXES, 24       ; BG* of four boxes around 8 groups each
; LF: one leaf. Axes: temperature, humidity, continentalness, erosion, weirdness.
.set LF_MIN, 0          ; i32[5]
.set LF_MAX, 20         ; i32[5]
.set LF_OFF, 40         ; u32 squared distance of the offset
.set LF_CLASS, 44       ; u32
.set LF_SIZE, 48
; BG: four boxes side by side: per axis i32 min[4], max[4], then u32 offset[4], leaf[4]
.set BG_OFF, 160
.set BG_LEAF, 176
.set BG_SIZE, 192

; WC: a worker's part (WT_CLIM)
.set WC_NQ, 0           ; u32 quarter rows of a chunk
.set WC_GRID, 8         ; u16* biomes of the 6 x 6 quarter columns in and around the chunk
.set WC_TAB, 16         ; u8* 64 chunks: {i32 cx, cz, used, pad, u16 biome[16*rows]}
.set WC_STRIDE, 24      ; u32 bytes of one of them
.set WC_ORG, 32         ; {i32 cx, cz, biome, used}[1024] of carver origins
.set WC_HINT, 64        ; u32[MAXK] leaves the last column was nearest to
.set WC_OHINT, 128      ; the same for origins
.set WC_JIT, 192        ; cell of the last zoom: i32 x, y, z, used, then i32 jitter[3][8]
.set WC_SIZE, 320

; TN: a leaf or bucket while the tree is built
.set TN_MIN, 0          ; i64[7]
.set TN_MAX, 56         ; i64[7]
.set TN_CEN, 112        ; i64[14] centers, twice
.set TN_ABS, 224        ; i64 sum of the centers' distances from 0
.set TN_A, 232          ; u32 entry, or first leaf of a bucket
.set TN_B, 236          ; u32 leaves of a bucket
.set TN_SIZE, 240

.section __TEXT,__cstring,cstring_literals
Lcl_o: .asciz "reports/biome_parameters/overworld"
Lcl_n: .asciz "reports/biome_parameters/nether"
Lcl_e0: .asciz "minecraft:the_end"
Lcl_e1: .asciz "minecraft:end_highlands"
Lcl_e2: .asciz "minecraft:end_midlands"
Lcl_e3: .asciz "minecraft:small_end_islands"
Lcl_e4: .asciz "minecraft:end_barrens"
Lcl_p0: .asciz "temperature"
Lcl_p1: .asciz "humidity"
Lcl_p2: .asciz "continentalness"
Lcl_p3: .asciz "erosion"
Lcl_p4: .asciz "depth"
Lcl_p5: .asciz "weirdness"
Lcl_p6: .asciz "offset"
.section __DATA,__const
.p2align 3
Lcl_end: .quad Lcl_e0, Lcl_e1, Lcl_e2, Lcl_e3, Lcl_e4
Lcl_params: .quad Lcl_p0, Lcl_p1, Lcl_p2, Lcl_p3, Lcl_p4, Lcl_p5, Lcl_p6
.macro CMPTAB s
.irp a, 0, 1, 2, 3, 4, 5, 6
    .quad cmp_\s\a
.endr
.endm
Lcl_cmp: CMPTAB c
Lcl_cmpabs: CMPTAB m
.section __TEXT,__const
.p2align 4
; router fields of the five axes that do not depend on the height
Lcl_fields: .long RF_TEMPERATURE, RF_VEGETATION, RF_CONTINENTS, RF_EROSION, RF_RIDGES
; box axis -> parameter
Lcl_axes: .byte 0, 1, 2, 3, 5
.p2align 4
Lcl_cornx: .long 0, 0, 0, 0, 1, 1, 1, 1
Lcl_corny: .long 0, 0, 1, 1, 0, 0, 1, 1
Lcl_cornz: .long 0, 1, 0, 1, 0, 1, 0, 1
Lcl_bits: .long 1, 2, 4, 8, 16, 32, 64, 128
.text

; ---------------------------------------------------------------------------------------------------
; Tree order
; ---------------------------------------------------------------------------------------------------

; Comparison functions for _mergesort on TN*: seven centers from an axis on, or their magnitudes
.macro CMPFN a
cmp_c\a:
    ldr x0, [x0]
    ldr x1, [x1]
    add x0, x0, #TN_CEN + 8*\a
    add x1, x1, #TN_CEN + 8*\a
    mov w2, #7
1:  ldr x3, [x0], #8
    ldr x4, [x1], #8
    cmp x3, x4
    b.ne 2f
    subs w2, w2, #1
    b.ne 1b
2:  cset w0, gt
    csinv w0, w0, wzr, ge
    ret
cmp_m\a:
    ldr x0, [x0]
    ldr x1, [x1]
    add x0, x0, #TN_CEN + 8*\a
    add x1, x1, #TN_CEN + 8*\a
    mov w2, #7
1:  ldr x3, [x0], #8
    ldr x4, [x1], #8
    cmp x3, #0
    cneg x3, x3, mi
    cmp x4, #0
    cneg x4, x4, mi
    cmp x3, x4
    b.ne 2f
    subs w2, w2, #1
    b.ne 1b
2:  cset w0, gt
    csinv w0, w0, wzr, ge
    ret
.endm
.irp a, 0, 1, 2, 3, 4, 5, 6
    CMPFN \a
.endr
cmp_abs:
    ldr x0, [x0]
    ldr x1, [x1]
    ldr x3, [x0, #TN_ABS]
    ldr x4, [x1, #TN_ABS]
    cmp x3, x4
    cset w0, gt
    csinv w0, w0, wzr, ge
    ret

; tn_finish(TN*): centers from the bounds. Leaf, clobbers x9-x14.
tn_finish:
    mov w9, #0
    mov x14, #0
1:  add x10, x0, x9, lsl #3
    ldr x11, [x10, #TN_MIN]
    ldr x12, [x10, #TN_MAX]
    add x11, x11, x12
    add x11, x11, x11, lsr #63      ; half, rounded toward 0
    asr x11, x11, #1
    str x11, [x10, #TN_CEN]
    str x11, [x10, #TN_CEN + 56]
    cmp x11, #0
    cneg x11, x11, mi
    add x14, x14, x11
    add w9, w9, #1
    cmp w9, #7
    b.ne 1b
    str x14, [x0, #TN_ABS]
    ret

; tn_box(TN *out, TN **items, w2 n) -> x0 sum of the side lengths. Leaf.
tn_box:
    mov w9, #0
    mov x15, #0
1:  mov x10, #0
    ldr x11, [x1]
    add x11, x11, x9, lsl #3
    ldr x12, [x11, #TN_MIN]
    ldr x13, [x11, #TN_MAX]
2:  ldr x11, [x1, x10, lsl #3]
    add x11, x11, x9, lsl #3
    ldr x14, [x11, #TN_MIN]
    cmp x14, x12
    csel x12, x14, x12, lt
    ldr x14, [x11, #TN_MAX]
    cmp x14, x13
    csel x13, x14, x13, gt
    add x10, x10, #1
    cmp w10, w2
    b.ne 2b
    add x11, x0, x9, lsl #3
    str x12, [x11, #TN_MIN]
    str x13, [x11, #TN_MAX]
    subs x12, x13, x12
    cneg x12, x12, mi
    add x15, x15, x12
    add w9, w9, #1
    cmp w9, #7
    b.ne 1b
    mov x0, x15
    ret

; tn_order(TN **items, w1 n, u32 **cursor): appends the entries in the order of the tree's leaves (build).
; Reorders items. Recursive.
.set TO_BOX, 32
.set TO_BEST, TO_BOX + RADIX*TN_SIZE
.set TO_PTR, TO_BEST + RADIX*TN_SIZE
.set TO_SIZE, TO_PTR + RADIX*8 + 8
tn_order:
    ENTER TO_SIZE
    mov x19, x0
    mov w20, w1
    mov x21, x2
    cmp w20, #1
    b.eq 1f
    cmp w20, #RADIX
    b.hi 3f
    mov x1, x20
    mov x2, #8
    ADR x3, cmp_abs
    bl _mergesort
1:  ldr x9, [x21]
2:  ldr x10, [x19], #8
    ldr w10, [x10, #TN_A]
    str w10, [x9], #4
    subs w20, w20, #1
    b.ne 2b
    str x9, [x21]
    LEAVE
3:  mov w22, #1                     ; bucket size
    mov w10, #RADIX
4:  mul w9, w22, w10
    cmp w9, w20
    csel w22, w9, w22, lo
    b.lo 4b
    lsl x0, x20, #3
    bl _wa_malloc
    cbz x0, Lcl_oom
    mov x23, x0                     ; items of the best axis
    MOV64 x24, 0x7fffffffffffffff   ; its cost
    mov w25, #0                     ; axis
5:  mov x0, x19
    mov x1, x20
    mov x2, #8
    ADR x3, Lcl_cmp
    ldr x3, [x3, x25, lsl #3]
    bl _mergesort
    mov w26, #0                     ; bucket
    mov w27, #0                     ; first item
    mov x28, #0
6:  mov w9, #TN_SIZE
    add x0, sp, #TO_BOX
    umaddl x0, w26, w9, x0
    sub w2, w20, w27
    cmp w2, w22
    csel w2, w2, w22, lo
    stp w27, w2, [x0, #TN_A]
    add x1, x19, x27, lsl #3
    add w27, w27, w2
    bl tn_box
    add x28, x28, x0
    add w26, w26, #1
    cmp w27, w20
    b.ne 6b
    cmp x24, x28
    b.le 7f
    mov x24, x28
    str x25, [sp]
    mov x0, x23
    mov x1, x19
    lsl x2, x20, #3
    bl _memcpy
    add x1, sp, #TO_BOX
    mov x9, #TO_BEST - TO_BOX
    add x0, x1, x9
    mov x2, #RADIX*TN_SIZE
    bl _memcpy
7:  add w25, w25, #1
    cmp w25, #7
    b.ne 5b
    ; the buckets by the magnitude of their centers
    mov x9, #TO_PTR
    add x24, sp, x9
    mov w25, #0
    mov x9, #TO_BEST
    add x27, sp, x9
8:  mov x0, x27
    str x0, [x24, x25, lsl #3]
    bl tn_finish
    add x27, x27, #TN_SIZE
    add w25, w25, #1
    cmp w25, w26
    b.ne 8b
    mov x0, x24
    mov x1, x26
    mov x2, #8
    ldr x9, [sp]
    ADR x3, Lcl_cmpabs
    ldr x3, [x3, x9, lsl #3]
    bl _mergesort
9:  ldr x9, [x24], #8
    ldp w10, w1, [x9, #TN_A]
    add x0, x23, x10, lsl #3
    mov x2, x21
    bl tn_order
    subs w26, w26, #1
    b.ne 9b
    mov x0, x23
    bl _free
    LEAVE
Lcl_oom:
    CSTR x0, "biomes: out of memory"
    b _rt_panic

; ---------------------------------------------------------------------------------------------------
; Table
; ---------------------------------------------------------------------------------------------------

; cl_quant(s0) -> x0: quantize
.macro QUANT x, s
    fmul \s, \s, s31                ; s31 = 10000
    fcvtzs \x, \s
.endm

; _cm_init(WG*, const char *text or NULL, u64 length): the generator's biome source. The overworld and the
; nether read the parameter table of vanilla's biome report, by default "reports/biome_parameters/<dimension>"
; of the pack.
FN _cm_init
    ENTER 160
    mov x19, x0
    mov x21, x1
    str x2, [sp]
    mov w0, #1
    mov w1, #CL_SIZE
    bl _wa_calloc
    cbz x0, Lcl_oom
    mov x20, x0
    str x0, [x19, #WG_CLIM]
    add x0, x19, #WG_SEED           ; little-endian bytes of the seed
    mov w1, #8
    add x2, sp, #32
    bl _CC_SHA256
    ldr x9, [sp, #32]
    str x9, [x20, #CL_ZSEED]
    ldr w22, [x19, #WG_DIM]
    cmp w22, #2
    b.ne 2f
    mov w9, #1
    str w9, [x20, #CL_KIND]
    mov w23, #0
1:  ADR x9, Lcl_end
    ldr x0, [x9, x23, lsl #3]
    bl _biome_find
    tbnz w0, #31, Lcl_bad
    add x9, x20, x23, lsl #2
    str w0, [x9, #CL_END]
    add w23, w23, #1
    cmp w23, #5
    b.ne 1b
    LEAVE
2:  ; the search below needs climates that do not depend on the height
    ldr x9, [x19, #WG_DG]
    ldr x9, [x9]                    ; DG_NODES: 64 bytes each, the second one the axes
    ADR x10, Lcl_fields
    mov w11, #5
3:  ldr w12, [x10], #4
    add x12, x19, x12, lsl #2
    ldr w12, [x12, #WG_NODES]
    add x12, x9, x12, lsl #6
    ldrb w12, [x12, #1]
    tbnz w12, #1, Lcl_bad
    subs w11, w11, #1
    b.ne 3b
    cbnz x21, 4f
    ADR x0, Lcl_o
    ADR x9, Lcl_n
    cmp w22, #0
    csel x0, x0, x9, eq
    mov x1, sp
    bl _json_file
    cbz x0, Lcl_bad
    mov x21, x0
4:  mov x0, x21
    ldr x1, [sp]
    bl _jd_parse
    mov x21, x0
    CSTR x1, "biomes"
    bl _jd_need
    ldr w22, [x0, #JN_COUNT]
    ldr x24, [x0, #JN_CHILD]
    str w22, [x20, #CL_N]
    sub w9, w22, #1
    cmp w9, #0xfff, lsl #12
    b.hs Lcl_bad
    lsr w9, w22, #16                ; leaves are numbered with 16 bits
    cbnz w9, Lcl_bad
    ; TN[n], TN*[n], u32 order[n], u16 biome[n]
    mov w9, #TN_SIZE + 16
    umull x0, w22, w9
    bl _wa_malloc
    cbz x0, Lcl_oom
    mov x23, x0
    mov w9, #TN_SIZE
    umaddl x26, w22, w9, x0         ; pointers
    add x27, x26, x22, lsl #3       ; order
    add x28, x27, x22, lsl #2       ; biomes in file order
    mov w25, #0
5:  mov w9, #TN_SIZE
    umaddl x9, w25, w9, x23
    str x9, [x26, x25, lsl #3]
    str x9, [sp, #8]
    str w25, [x9, #TN_A]
    mov x0, x24
    CSTR x1, "biome"
    bl _jd_need
    add x1, sp, #32
    mov w2, #120
    bl _jd_id
    bl _biome_find
    tbnz w0, #31, Lcl_bad
    strh w0, [x28, x25, lsl #1]
    mov x0, x24
    CSTR x1, "parameters"
    bl _jd_need
    str x0, [sp, #16]
    str xzr, [sp, #24]
6:  ldr x9, [sp, #24]
    ADR x1, Lcl_params
    ldr x1, [x1, x9, lsl #3]
    ldr x0, [sp, #16]
    bl _jd_need
    mov x1, x0
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_ARR
    b.ne 7f
    ldr x0, [x0, #JN_CHILD]
    cbz x0, Lcl_bad
    ldr x1, [x0, #JN_NEXT]
7:  str x1, [sp, #32]
    bl _jd_f32
    MOV32 w9, 0x461c4000
    fmov s31, w9
    QUANT x0, s0
    ldr x9, [sp, #8]
    ldr x10, [sp, #24]
    str x0, [x9, x10, lsl #3]       ; TN_MIN
    ldr x0, [sp, #32]
    bl _jd_f32
    MOV32 w9, 0x461c4000
    fmov s31, w9
    QUANT x0, s0
    ldr x9, [sp, #8]
    ldr x10, [sp, #24]
    add x9, x9, x10, lsl #3
    str x0, [x9, #TN_MAX]
    add x10, x10, #1
    str x10, [sp, #24]
    cmp x10, #7
    b.ne 6b
    ldr x0, [sp, #8]
    bl tn_finish
    ldr x24, [x24, #JN_NEXT]
    add w25, w25, #1
    cmp w25, w22
    b.ne 5b
    mov x0, x21
    bl _free
    str x27, [sp, #8]
    mov x0, x26
    mov w1, w22
    add x2, sp, #8
    bl tn_order
    ; leaves in tree order
    mov w9, #LF_SIZE + 2
    umull x0, w22, w9
    bl _wa_malloc
    cbz x0, Lcl_oom
    mov w9, #LF_SIZE
    umaddl x21, w22, w9, x0
    str x0, [x20, #CL_LEAVES]
    str x21, [x20, #CL_BIOMES]
    mov x24, x0
    mov w25, #0
8:  ldr w9, [x27, x25, lsl #2]
    ldrh w10, [x28, x9, lsl #1]
    strh w10, [x21, x25, lsl #1]
    mov w10, #TN_SIZE
    umaddl x9, w9, w10, x23
    ADR x10, Lcl_axes
    mov w11, #0
9:  ldrb w12, [x10, x11]
    add x12, x9, x12, lsl #3
    ldr x13, [x12, #TN_MIN]
    ldr x14, [x12, #TN_MAX]
    sub x14, x14, #1
    add x12, x24, x11, lsl #2
    str w13, [x12, #LF_MIN]
    str w14, [x12, #LF_MAX]
    add w11, w11, #1
    cmp w11, #5
    b.ne 9b
    ldr x13, [x9, #TN_MIN + 48]     ; offset
    ldr x14, [x9, #TN_MAX + 48]
    mov w12, #1
    subs x14, x12, x14              ; 0 - max + 1
    csel x14, x14, xzr, gt
    cmp x13, x14
    csel x13, x13, x14, gt
    mul x13, x13, x13
    str w13, [x24, #LF_OFF]
    ; its depth interval
    ldr x13, [x9, #TN_MIN + 32]
    ldr x14, [x9, #TN_MAX + 32]
    sub w14, w14, #1
    ldr w15, [x20, #CL_K]
    add x12, x20, #CL_CLASS
    mov w11, #0
10: cmp w11, w15
    b.eq 11f
    ldp w16, w17, [x12]
    cmp w16, w13
    ccmp w17, w14, #0, eq
    b.eq 12f
    add x12, x12, #32
    add w11, w11, #1
    b 10b
11: cmp w11, #MAXK
    b.eq Lcl_bad
    stp w13, w14, [x12]
    str w25, [x12, #CK_FIRST]
    add w15, w15, #1
    str w15, [x20, #CL_K]
12: ldr w13, [x12, #CK_COUNT]
    add w13, w13, #1
    str w13, [x12, #CK_COUNT]
    str w11, [x24, #LF_CLASS]
    add x24, x24, #LF_SIZE
    add w25, w25, #1
    cmp w25, w22
    b.ne 8b
    mov x0, x23
    bl _free
    mov w23, #0
13: mov x0, x20
    mov w1, w23
    bl cl_groups
    add w23, w23, #1
    ldr w9, [x20, #CL_K]
    cmp w23, w9
    b.ne 13b
    LEAVE
Lcl_bad:
    CSTR x0, "biomes: the data pack lacks the biome parameter report, or it has an unknown shape"
    b _rt_panic

; cl_groups(CL*, w1 class): lays the class's leaves out in fours and boxes around them
cl_groups:
    ENTER
    mov x19, x0
    mov w20, w1
    add x21, x0, #CL_CLASS
    add x21, x21, x1, lsl #5
    ldr w9, [x21, #CK_COUNT]
    add w9, w9, #31
    lsr w22, w9, #5                 ; boxes of 32 leaves
    add w9, w22, #3
    lsr w23, w9, #2                 ; groups of boxes
    lsl w9, w22, #3
    add w9, w9, w23
    mov w10, #BG_SIZE
    umull x24, w9, w10
    mov x0, x24
    bl _wa_malloc
    cbz x0, Lcl_oom
    str x0, [x21, #CK_GROUPS]
    mov w10, #8*BG_SIZE
    umaddl x25, w22, w10, x0
    str x25, [x21, #CK_BOXES]
    ; far away everywhere to begin with
    MOV32 w9, 0x3fffff
    dup v0.4s, w9
    add x24, x0, x24
    mov x9, x0
1:  str q0, [x9], #16
    cmp x9, x24
    b.ne 1b
    mov w9, #0xffff
    dup v0.4s, w9
    mov x9, x0
2:  str q0, [x9, #BG_LEAF]
    str wzr, [x9, #BG_OFF]
    str wzr, [x9, #BG_OFF + 4]
    str wzr, [x9, #BG_OFF + 8]
    str wzr, [x9, #BG_OFF + 12]
    add x9, x9, #BG_SIZE
    cmp x9, x24
    b.ne 2b
    ldr x9, [x19, #CL_LEAVES]
    ldr w10, [x19, #CL_N]
    mov w11, #0                     ; leaf
    mov w12, #0                     ; its number in the class
3:  ldr w13, [x9, #LF_CLASS]
    cmp w13, w20
    b.ne 6f
    lsr w13, w12, #2
    mov w14, #BG_SIZE
    umaddl x13, w13, w14, x0
    and w14, w12, #3
    add x13, x13, x14, lsl #2       ; its lane
    lsr w15, w12, #7
    mov w14, #BG_SIZE
    umaddl x15, w15, w14, x25
    ubfx w14, w12, #5, #2
    add x15, x15, x14, lsl #2       ; its box's lane
    tst w12, #31
    cset w16, eq                    ; first leaf of the box
    mov w14, #0
4:  add x17, x9, x14, lsl #2
    ldr w1, [x17, #LF_MIN]
    ldr w2, [x17, #LF_MAX]
    str w1, [x13]
    str w2, [x13, #16]
    ldr w3, [x15]
    ldr w4, [x15, #16]
    cbz w16, 5f
    mov w3, w1
    mov w4, w2
5:  cmp w1, w3
    csel w1, w1, w3, lt
    cmp w2, w4
    csel w2, w2, w4, gt
    str w1, [x15]
    str w2, [x15, #16]
    add x13, x13, #32
    add x15, x15, #32
    add w14, w14, #1
    cmp w14, #5
    b.ne 4b
    ldr w1, [x9, #LF_OFF]
    str w1, [x13]                   ; BG_OFF; a box keeps 0
    str w11, [x13, #16]
    add w12, w12, #1
6:  add x9, x9, #LF_SIZE
    add w11, w11, #1
    cmp w11, w10
    b.ne 3b
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Search
; ---------------------------------------------------------------------------------------------------

; x0 = squared distance of leaf w1 from the five values at x2, without the depth. x3 = CL. Leaf, x9-x16.
cl_dist:
    ldr x9, [x3, #CL_LEAVES]
    mov w10, #LF_SIZE
    umaddl x9, w1, w10, x9
    ldr w0, [x9, #LF_OFF]
.irp a, 0, 4, 8, 12, 16
    ldr w10, [x2, #\a]
    ldr w11, [x9, #LF_MIN + \a]
    ldr w12, [x9, #LF_MAX + \a]
    sub w12, w10, w12
    subs w11, w11, w10
    csel w11, w11, wzr, gt
    cmp w12, w11
    csel w11, w12, w11, gt
    umaddl x0, w11, w11, x0
.endr
    ret

; v16, v17 = distances of the four boxes at g from v0-v4, << 16. v31 = 0. Clobbers v20-v22.
.macro BOXAX g, o, v
    ldp q20, q21, [\g, #\o]
    sub v21.4s, \v\().4s, v21.4s
    sub v20.4s, v20.4s, \v\().4s
    smax v20.4s, v20.4s, v21.4s
    smax v20.4s, v20.4s, v31.4s
    umlal v16.2d, v20.2s, v20.2s
    umlal2 v17.2d, v20.4s, v20.4s
.endm
.macro BOXES g
    ldr q20, [\g, #BG_OFF]
    uxtl v16.2d, v20.2s
    uxtl2 v17.2d, v20.4s
    BOXAX \g, 0, v0
    BOXAX \g, 32, v1
    BOXAX \g, 64, v2
    BOXAX \g, 96, v3
    BOXAX \g, 128, v4
    shl v16.2d, v16.2d, #16
    shl v17.2d, v17.2d, #16
.endm

; cl_column(x3 = CL, const i32 *values[5], u32 *hints, u64 *keys) in x0, x1, x2 order after x3: for every
; depth interval the leaf nearest without the depth, as distance << 16 | leaf: the first in tree order.
; hints: leaves to try first, updated. Leaf, clobbers x0-x17 and v0-v7, v16-v31.
cl_column:
    mov x17, x30
    mov x4, x1                      ; hints
    mov x5, x2                      ; keys
    mov x2, x0
    ld1r {v0.4s}, [x0], #4
    ld1r {v1.4s}, [x0], #4
    ld1r {v2.4s}, [x0], #4
    ld1r {v3.4s}, [x0], #4
    ld1r {v4.4s}, [x0]
    movi v31.4s, #0
    add x6, x3, #CL_CLASS
    ldr w7, [x3, #CL_K]
1:  ldr w1, [x4]
    bl cl_dist
    orr x0, x1, x0, lsl #16         ; best so far
    dup v7.2d, x0
    ldr w8, [x6, #CK_COUNT]
    ldp x9, x10, [x6, #CK_GROUPS]
    add w8, w8, #31
    lsr w8, w8, #5                  ; boxes left
2:  BOXES x10
    cmhi v16.2d, v7.2d, v16.2d
    cmhi v17.2d, v7.2d, v17.2d
    uzp1 v16.4s, v16.4s, v17.4s
    xtn v16.4h, v16.4s
    fmov x11, d16                   ; 16 bits for each box that may hold a nearer leaf
    cbz x11, 7f
3:  rbit x12, x11
    clz x12, x12
    lsr w12, w12, #4                ; box
    lsl w13, w12, #4
    mov x14, #0xffff
    lsl x14, x14, x13
    bic x11, x11, x14
    mov w13, #8*BG_SIZE
    umaddl x12, w12, w13, x9
    mov w13, #8
4:  BOXES x12
    ldr q20, [x12, #BG_LEAF]
    uxtl v21.2d, v20.2s
    uxtl2 v22.2d, v20.4s
    orr v16.16b, v16.16b, v21.16b
    orr v17.16b, v17.16b, v22.16b
    cmhi v18.2d, v7.2d, v16.2d
    cmhi v19.2d, v7.2d, v17.2d
    orr v18.16b, v18.16b, v19.16b
    umaxp v18.4s, v18.4s, v18.4s
    fmov x14, d18
    cbz x14, 5f
    fmov x14, d16
    cmp x14, x0
    csel x0, x14, x0, lo
    umov x14, v16.d[1]
    cmp x14, x0
    csel x0, x14, x0, lo
    fmov x14, d17
    cmp x14, x0
    csel x0, x14, x0, lo
    umov x14, v17.d[1]
    cmp x14, x0
    csel x0, x14, x0, lo
    dup v7.2d, x0
5:  add x12, x12, #BG_SIZE
    subs w13, w13, #1
    b.ne 4b
    cbnz x11, 3b
7:  add x10, x10, #BG_SIZE
    add x9, x9, #4*8*BG_SIZE - 4095
    add x9, x9, #4095
    subs w8, w8, #4
    b.gt 2b
    str x0, [x5], #8
    and w0, w0, #0xffff
    str w0, [x4], #4
    add x6, x6, #32
    subs w7, w7, #1
    b.ne 1b
    ret x17

; key x0 = least of the keys at x5 with the depth w6 added, x3 = CL. Clobbers x7-x15.
.macro DEPTHS
    add x7, x3, #CL_CLASS
    ldr w8, [x3, #CL_K]
    mov x9, x5
    mov x0, #-1
71: ldp w10, w11, [x7], #32
    ldr x12, [x9], #8
    sub w11, w6, w11
    subs w10, w10, w6
    csel w10, w10, wzr, gt
    cmp w11, w10
    csel w10, w11, w10, gt
    umull x10, w10, w10
    add x12, x12, x10, lsl #16
    cmp x12, x0
    csel x0, x12, x0, lo
    subs w8, w8, #1
    b.ne 71b
.endm

; w = climate value s, quantized and kept within +-2^20 (vanilla's are far smaller)
.macro CLIMATE w, x, s
    QUANT \x, \s
    mov x16, #0x100000
    cmp \x, x16
    csel \x, \x, x16, lt
    cmn \x, x16
    csneg \x, \x, x16, gt
.endm

; _cl_search(WG*, const i32 target[6]) -> w0 biome: the nearest entry to temperature, humidity,
; continentalness, erosion, weirdness, depth (in this order), each times 10000, without a previous result.
; In two halves for whoever asks at many heights of one column, where only the depth changes:
; _cl_keys(WG*, const i32 target[5], u64 keys[CL_KEYS]), then _cl_depth(WG*, const u64 *keys, w2 depth) -> w0 biome
FN _cl_search
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    sub sp, sp, #MAXK*8
    mov x19, x0
    mov x20, x1
    mov x2, sp
    bl _cl_keys
    mov x0, x19
    mov x1, sp
    ldr w2, [x20, #20]
    bl _cl_depth
    mov sp, x29
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
FN _cl_keys
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #MAXK*4
    ldr x3, [x0, #WG_CLIM]
    mov w9, #MAXK
    mov x10, sp
    add x11, x3, #CL_CLASS + CK_FIRST
1:  ldr w12, [x11], #32
    str w12, [x10], #4
    subs w9, w9, #1
    b.ne 1b
    mov x0, x1
    mov x1, sp
    bl cl_column
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
FN _cl_depth
    ldr x3, [x0, #WG_CLIM]
    mov x5, x1
    mov w6, w2
    DEPTHS
    ldr x9, [x3, #CL_BIOMES]
    and x0, x0, #0xffff
    ldrh w0, [x9, x0, lsl #1]
    ret

; ---------------------------------------------------------------------------------------------------
; Chunks
; ---------------------------------------------------------------------------------------------------

; wc_get(WT*) -> x0 WC*, made on first use
wc_get:
    ldr x9, [x0, #WT_CLIM]
    cbz x9, 1f
    mov x0, x9
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    ldr x20, [x0, #WT_WG]
    mov w0, #1
    mov w1, #WC_SIZE + 1024*16
    bl _wa_calloc
    cbz x0, Lcl_oom
    mov x21, x0
    str x0, [x19, #WT_CLIM]
    add x9, x0, #WC_SIZE
    str x9, [x0, #WC_ORG]
    ldr w9, [x20, #WG_DHEIGHT]
    lsr w9, w9, #2
    str w9, [x0, #WC_NQ]
    lsl w9, w9, #5
    add w9, w9, #16
    str w9, [x0, #WC_STRIDE]
    lsl w1, w9, #6
    mov w0, #1
    bl _wa_calloc
    cbz x0, Lcl_oom
    str x0, [x21, #WC_TAB]
    ldr w9, [x21, #WC_NQ]
    mov w10, #36*2
    mul w0, w9, w10
    bl _wa_malloc
    cbz x0, Lcl_oom
    str x0, [x21, #WC_GRID]
    ldr x9, [x20, #WG_CLIM]
    add x9, x9, #CL_CLASS + CK_FIRST
    mov w10, #0
2:  ldr w11, [x9], #32
    add x12, x21, x10, lsl #2
    str w11, [x12, #WC_HINT]
    str w11, [x12, #WC_OHINT]
    add w10, w10, #1
    cmp w10, #MAXK
    b.ne 2b
    mov x0, x21
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _cl_chunk(WT*, w1 cx, w2 cz) -> const u16 *: the biomes of the chunk's quarters over the height of the
; dimension, index (qy*4 + z)*4 + x, qy from the bottom. Valid until 64 other chunks were asked for.
FN _cl_chunk
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl wc_get
    and w9, w20, #7
    bfi w9, w21, #3, #3
    ldr x10, [x0, #WC_TAB]
    ldr w11, [x0, #WC_STRIDE]
    umaddl x3, w9, w11, x10
    ldp w9, w10, [x3]
    ldr w11, [x3, #8]
    cmp w9, w20
    ccmp w10, w21, #0, eq
    ccmp w11, #1, #0, eq
    b.eq 1f
    stp w20, w21, [x3]
    mov w9, #1
    str w9, [x3, #8]
    mov x1, x0
    mov x0, x19
    add x2, x3, #16
    mov x19, x2
    mov w3, w20
    mov w4, w21
    bl cl_fill
    mov x0, x19
    b 2f
1:  add x0, x3, #16
2:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; cl_fill(WT*, WC*, u16 *out, w3 cx, w4 cz): BiomeChunk::fill
.set CF_VOL, 0
.set CF_KEYS, 48        ; u64[16][MAXK]
.set CF_VALS, CF_KEYS + 16*MAXK*8       ; i32[16][8]
.set CF_SIZE, CF_VALS + 16*32
cl_fill:
    ENTER CF_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x22, [x0, #WT_WG]
    ldr x23, [x22, #WG_CLIM]
    ldr w9, [x23, #CL_KIND]
    cbnz w9, Lcf_end
    mov w9, #4
    mov w10, #1
    stp w9, w10, [sp, #VOL_SX]
    lsl w11, w3, #4
    stp w9, w11, [sp, #VOL_SZ]
    ldr w11, [x22, #WG_DMINY]
    lsl w12, w4, #4
    stp w11, w12, [sp, #VOL_MY]
    stp w9, w9, [sp, #VOL_DX]
    str w9, [sp, #VOL_DZ]
    ldr x0, [x19, #WT_SCB]
    bl _dn_reset
    ldr x0, [x19, #WT_SCB]
    bl _dn_mark
    mov x28, x0
    ldr w24, [x20, #WC_NQ]
    lsl w1, w24, #6                 ; 16 columns
    ldr x0, [x19, #WT_SCB]
    bl _dn_alloc
    mov x25, x0
    ; the five fields that are the same at all heights
    mov w26, #0
1:  ldr x0, [x19, #WT_SCB]
    ADR x9, Lcl_fields
    ldr w9, [x9, x26, lsl #2]
    add x9, x22, x9, lsl #2
    ldr w1, [x9, #WG_NODES]
    mov x2, sp
    mov x3, x25
    bl _den_volume
    MOV32 w9, 0x461c4000
    fmov s31, w9
    add x10, sp, #CF_VALS - CF_VALS % 4096
    add x10, x10, #CF_VALS % 4096
    add x10, x10, x26, lsl #2
    mov w11, #0
2:  ldr s0, [x25, x11, lsl #2]
    CLIMATE w12, x12, s0
    str w12, [x10], #32
    add w11, w11, #1
    cmp w11, #16
    b.ne 2b
    add w26, w26, #1
    cmp w26, #5
    b.ne 1b
    str w24, [sp, #VOL_SY]
    ldr x0, [x19, #WT_SCB]
    ldr w1, [x22, #WG_NODES + 4*RF_DEPTH]
    mov x2, sp
    mov x3, x25
    bl _den_volume
    mov w26, #0
3:  mov x3, x23
    add x0, sp, #CF_VALS - CF_VALS % 4096
    add x0, x0, #CF_VALS % 4096
    add x0, x0, x26, lsl #5
    add x1, x20, #WC_HINT
    add x2, sp, #CF_KEYS
    add x2, x2, x26, lsl #7
    bl cl_column
    add w26, w26, #1
    cmp w26, #16
    b.ne 3b
    ; quarters in vanilla's order: section, x, y, z
    mov x3, x23
    MOV32 w9, 0x461c4000
    fmov s31, w9
    mov w20, #-1                    ; previous result
    mov w26, #0                     ; section * 4
4:  mov w27, #0                     ; x*16 + y*4 + z
5:  and w9, w27, #3
    ubfx w10, w27, #4, #2
    add w4, w9, w10, lsl #2         ; column
    ubfx w10, w27, #2, #2
    add w10, w10, w26               ; row
    madd w11, w4, w24, w10
    ldr s0, [x25, x11, lsl #2]
    CLIMATE w6, x6, s0
    add x5, sp, #CF_KEYS
    add x5, x5, x4, lsl #7
    DEPTHS
    and w1, w0, #0xffff
    cmp w1, w20
    b.eq 6f
    tbnz w20, #31, 7f
    ; the previous result stays when it is as near
    lsr x7, x0, #16
    mov w8, w1
    mov w1, w20
    add x2, sp, #CF_VALS - CF_VALS % 4096
    add x2, x2, #CF_VALS % 4096
    add x2, x2, x4, lsl #5
    bl cl_dist
    ldr w10, [x9, #LF_CLASS]
    add x9, x3, #CL_CLASS
    add x9, x9, x10, lsl #5
    ldp w10, w11, [x9]
    sub w11, w6, w11
    subs w10, w10, w6
    csel w10, w10, wzr, gt
    cmp w11, w10
    csel w10, w11, w10, gt
    umaddl x0, w10, w10, x0
    cmp x0, x7
    csel w1, w20, w8, eq
7:  mov w20, w1
6:  ldr x9, [x3, #CL_BIOMES]
    ldrh w0, [x9, x1, lsl #1]
    ubfx w10, w27, #2, #2
    add w10, w10, w26
    and w11, w27, #3
    add w10, w11, w10, lsl #2
    ubfx w11, w27, #4, #2
    add w10, w11, w10, lsl #2
    strh w0, [x21, x10, lsl #1]
    add w27, w27, #1
    cmp w27, #64
    b.ne 5b
    add w26, w26, #4
    cmp w26, w24
    b.ne 4b
    ldr x0, [x19, #WT_SCB]
    mov x1, x28
    bl _dn_release
    LEAVE
Lcf_end:
    mov w24, w3
    mov w25, w4
    ldr x0, [x19, #WT_SCB]
    bl _dn_reset
    ldr w26, [x20, #WC_NQ]
    ldr w27, [x22, #WG_DMINY]
1:  mov x0, x22
    ldr x1, [x19, #WT_SCB]
    mov w2, w24
    mov w3, w27
    mov w4, w25
    bl cl_theend
    dup v0.8h, w0
    stp q0, q0, [x21], #32
    add w27, w27, #4
    subs w26, w26, #1
    b.ne 1b
    LEAVE

; cl_theend(WG*, SC*, w2 cx, w3 block y, w4 cz) -> w0 biome: EndBiomeSource, the same for a whole chunk
cl_theend:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x9, [x0, #WG_CLIM]
    str x9, [sp, #16]
    smull x10, w2, w2
    smaddl x10, w4, w4, x10
    cmp x10, #1, lsl #12
    b.gt 1f
    ldr w0, [x9, #CL_END]
    b 3f
1:  mov x9, x0
    mov x0, x1
    ldr w1, [x9, #WG_NODES + 4*RF_EROSION]
    lsl w2, w2, #4
    add w2, w2, #8
    lsl w4, w4, #4
    add w4, w4, #8
    bl _den_value
    ldr x9, [sp, #16]
    fmov s1, #0.25
    mov w10, #1
    fcmp s0, s1
    b.gt 2f
    MOV32 w11, 0xbd800000           ; -0.0625
    fmov s1, w11
    mov w10, #2
    fcmp s0, s1
    b.ge 2f
    MOV32 w11, 0xbe600000           ; -0.21875
    fmov s1, w11
    fcmp s0, s1
    mov w10, #4
    mov w11, #3
    csel w10, w11, w10, mi
2:  add x9, x9, x10, lsl #2
    ldr w0, [x9, #CL_END]
3:  ldp x29, x30, [sp], #32
    ret

; _cl_origin(WT*, w1 cx, w2 cz) -> w0 biome that decides the carvers starting in a chunk: the one of its
; first quarter at y 0, by itself
FN _cl_origin
    ENTER 32 + MAXK*8
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl wc_get
    mov x22, x0
    ldr x9, [x0, #WC_ORG]
    and w10, w20, #31
    bfi w10, w21, #5, #5
    add x23, x9, x10, lsl #4
    ldp w9, w10, [x23]
    ldp w0, w11, [x23, #8]
    cmp w9, w20
    ccmp w10, w21, #0, eq
    ccmp w11, #1, #0, eq
    b.eq 9f
    ldr x24, [x19, #WT_WG]
    ldr x25, [x24, #WG_CLIM]
    ldr w9, [x25, #CL_KIND]
    cbz w9, 1f
    mov x0, x24
    ldr x1, [x19, #WT_SCC]
    mov w2, w20
    mov w3, #0
    mov w4, w21
    bl cl_theend
    b 8f
1:  mov w26, #0
2:  ADR x9, Lcl_fields
    ldr w9, [x9, x26, lsl #2]
    mov w10, #RF_DEPTH
    cmp w26, #5
    csel w9, w9, w10, ne
    add x9, x24, x9, lsl #2
    ldr w1, [x9, #WG_NODES]
    ldr x0, [x19, #WT_SCC]
    lsl w2, w20, #4
    mov w3, #0
    lsl w4, w21, #4
    bl _den_value
    MOV32 w9, 0x461c4000
    fmov s31, w9
    CLIMATE w12, x12, s0
    str w12, [sp, x26, lsl #2]
    add w26, w26, #1
    cmp w26, #6
    b.ne 2b
    mov x3, x25
    mov x0, sp
    add x1, x22, #WC_OHINT
    add x2, sp, #32
    bl cl_column
    mov x3, x25
    add x5, sp, #32
    ldr w6, [sp, #20]
    DEPTHS
    ldr x9, [x3, #CL_BIOMES]
    and x0, x0, #0xffff
    ldrh w0, [x9, x0, lsl #1]
8:  mov w9, #1
    stp w20, w21, [x23]
    stp w0, w9, [x23, #8]
9:  LEAVE

; ---------------------------------------------------------------------------------------------------
; Zoom
; ---------------------------------------------------------------------------------------------------

; m = m * (m * x15 + x16)
.macro MIX m, t
    madd \t, \m, x15, x16
    mul \m, \m, \t
.endm
; zoom_cell(x0 zoom seed, w1, w2, w3 the cell: (block - 2) >> 2, x4 = i32[3][8] out): per axis and corner the
; jitter less the corner's offset, in 1/10240 of a quarter. Leaf, clobbers x1-x17.
zoom_cell:
    MOV64 x15, 6364136223846793005
    MOV64 x16, 1442695040888963407
    sxtw x1, w1
    sxtw x2, w2
    sxtw x3, w3
    mov w5, #0
1:  ubfx x6, x5, #2, #1
    ubfx x7, x5, #1, #1
    and x8, x5, #1
    add x9, x1, x6
    add x10, x2, x7
    add x11, x3, x8
    mov x12, x0
.rept 2
.irp c, x9, x10, x11
    MIX x12, x13
    add x12, x12, \c
.endr
.endr
    mov w17, #10240
.irp o, x6, x7, x8
    ubfx x13, x12, #24, #10
    sub x13, x13, #512
    add x13, x13, x13, lsl #3
    msub x13, \o, x17, x13
    .ifc \o, x6
    str w13, [x4]
    .endif
    .ifc \o, x7
    str w13, [x4, #32]
    .endif
    .ifc \o, x8
    str w13, [x4, #64]
    .else
    MIX x12, x13
    add x12, x12, x0
    .endif
.endr
    add x4, x4, #4
    add w5, w5, #1
    cmp w5, #8
    b.ne 1b
    ret

; zoom_pick(x4 = jitter of the cell, w1, w2, w3 the block) -> w0 corner x*4 + y*2 + z. Leaf.
zoom_pick:
    ld1 {v0.4s-v3.4s}, [x4]
    ldp q4, q5, [x4, #64]
.irp r, w1, w2, w3
    sub \r, \r, #2
    and \r, \r, #3
.endr
    mov w9, #2560
    mul w10, w1, w9
    mul w11, w2, w9
    mul w12, w3, w9
    dup v16.4s, w10
    dup v17.4s, w11
    dup v18.4s, w12
    add v0.4s, v0.4s, v16.4s
    add v1.4s, v1.4s, v16.4s
    add v2.4s, v2.4s, v17.4s
    add v3.4s, v3.4s, v17.4s
    add v4.4s, v4.4s, v18.4s
    add v5.4s, v5.4s, v18.4s
    mul v6.4s, v0.4s, v0.4s
    mul v7.4s, v1.4s, v1.4s
    mla v6.4s, v2.4s, v2.4s
    mla v7.4s, v3.4s, v3.4s
    mla v6.4s, v4.4s, v4.4s
    mla v7.4s, v5.4s, v5.4s
    smin v16.4s, v6.4s, v7.4s
    sminv s16, v16.4s
    dup v16.4s, v16.s[0]
    cmeq v6.4s, v6.4s, v16.4s
    cmeq v7.4s, v7.4s, v16.4s
    ADR x9, Lcl_bits
    ldp q17, q18, [x9]
    and v6.16b, v6.16b, v17.16b
    and v7.16b, v7.16b, v18.16b
    orr v6.16b, v6.16b, v7.16b
    addv s6, v6.4s
    fmov w10, s6
    sub w11, w10, #1
    tst w10, w11
    b.ne 1f
    rbit w10, w10
    clz w0, w10
    ret
1:  ; equally near in whole numbers: vanilla's own arithmetic decides
    MOV64 x9, 0x7ff0000000000000
    fmov d16, x9
    fmov d17, #0.5
    ADR x9, Lcl_c09
    ldr d18, [x9]
    mov w5, #0
    mov w0, #0
2:  movi d19, #0
    ; z*z + y*y + x*x
.irp a, 2, 1, 0
    .if \a == 2
    mov w6, w3
    and w7, w5, #1
    .elseif \a == 1
    mov w6, w2
    ubfx w7, w5, #1, #1
    .else
    mov w6, w1
    ubfx w7, w5, #2, #1
    .endif
    add x8, x4, x5, lsl #2
    ldr w8, [x8, #32*\a]
    mov w9, #10240
    madd w8, w7, w9, w8             ; 9 * (k - 512)
    mov w9, #9
    sdiv w8, w8, w9
    add w8, w8, #512
    scvtf d20, w8
    mov w9, #1024
    scvtf d21, w9
    fdiv d20, d20, d21
    fsub d20, d20, d17
    fmul d20, d20, d18              ; fiddle
    scvtf d21, w6
    fmov d22, #4.0
    fdiv d21, d21, d22
    scvtf d22, w7
    fsub d21, d21, d22
    fadd d20, d21, d20
    fmul d20, d20, d20
    .if \a == 2
    fmov d19, d20
    .else
    fadd d19, d19, d20
    .endif
.endr
    fcmp d16, d19
    b.le 3f
    fmov d16, d19
    mov w0, w5
3:  add w5, w5, #1
    cmp w5, #8
    b.ne 2b
    ret
.section __TEXT,__const
.p2align 3
Lcl_c09: .double 0.9
.text

; _cl_zoom(WG*, w1 x, w2 y, w3 z, i32 out[3]): the quarter whose biome the block has
FN _cl_zoom
    stp x29, x30, [sp, #-160]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov w19, w1
    mov w20, w2
    mov w21, w3
    mov x22, x4
    ldr x0, [x0, #WG_CLIM]
    ldr x0, [x0, #CL_ZSEED]
    sub w1, w1, #2
    sub w2, w2, #2
    sub w3, w3, #2
    asr w1, w1, #2
    asr w2, w2, #2
    asr w3, w3, #2
    stp w1, w2, [x22]
    str w3, [x22, #8]
    add x4, sp, #64
    bl zoom_cell
    add x4, sp, #64
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl zoom_pick
    ldp w1, w2, [x22]
    ldr w3, [x22, #8]
    add w1, w1, w0, lsr #2
    ubfx w9, w0, #1, #1
    add w2, w2, w9
    and w9, w0, #1
    add w3, w3, w9
    stp w1, w2, [x22]
    str w3, [x22, #8]
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #160
    ret

; _cm_begin(WT*): fetches the biomes in and around the worker's chunk (WT_CX, WT_CZ), for _cl_at
FN _cm_begin
    ENTER
    mov x19, x0
    bl wc_get
    mov x20, x0
    ldr w21, [x0, #WC_NQ]
    ldr x22, [x0, #WC_GRID]
    mov w23, #0                     ; x of the quarter column, 0 is one before the chunk
1:  mov w24, #0
2:  ldp w1, w2, [x19, #WT_CX]
    sub w9, w23, #1
    sub w10, w24, #1
    add w1, w1, w9, asr #2
    add w2, w2, w10, asr #2
    and w25, w9, #3
    and w10, w10, #3
    add w25, w25, w10, lsl #2
    mov x0, x19
    bl _cl_chunk
    add x0, x0, x25, lsl #1
    mov w9, w21
3:  ldrh w10, [x0], #32
    strh w10, [x22], #2
    subs w9, w9, #1
    b.ne 3b
    add w24, w24, #1
    cmp w24, #6
    b.ne 2b
    add w23, w23, #1
    cmp w23, #6
    b.ne 1b
    LEAVE

; _cm_quarts(WT*, u16 *out): copies those biomes, index ((qx + 1)*6 + qz + 1)*rows + qy. After _cm_begin.
FN _cm_quarts
    ldr x9, [x0, #WT_CLIM]
    mov x0, x1
    ldr x1, [x9, #WC_GRID]
    ldr w9, [x9, #WC_NQ]
    mov w10, #36*2
    umull x2, w9, w10
    b _memcpy

; _cl_at(WT*, w1 x, w2 y, w3 z) -> w0 biome of a block of the worker's chunk, after _cm_begin
FN _cl_at
    ldr x9, [x0, #WT_CLIM]
    ldr x10, [x0, #WT_WG]
    ldp w11, w12, [x0, #WT_CX]
    sub w4, w1, #2
    sub w5, w2, #2
    sub w6, w3, #2
    asr w4, w4, #2
    asr w5, w5, #2
    asr w6, w6, #2                  ; the cell
    sub w11, w4, w11, lsl #2
    sub w12, w6, w12, lsl #2
    add w11, w11, #1
    add w12, w12, #1
    ldr w13, [x9, #WC_NQ]
    add w14, w11, w11, lsl #1
    add w14, w12, w14, lsl #1
    mul w14, w14, w13               ; column of corners
    ldr x15, [x9, #WC_GRID]
    add x14, x15, x14, lsl #1
    ldr w15, [x10, #WG_DMINY]
    sub w15, w5, w15, asr #2
    sub w16, w13, #1
    add w17, w15, #1
    cmp w15, #0
    csel w15, w15, wzr, ge
    cmp w15, w16
    csel w15, w15, w16, lt
    cmp w17, #0
    csel w17, w17, wzr, ge
    cmp w17, w16
    csel w17, w17, w16, lt          ; rows, kept inside the chunk
    lsl w13, w13, #1                ; next z
    add w16, w13, w13, lsl #1
    lsl w16, w16, #1                ; next x
    add x11, x14, x15, lsl #1
    add x12, x14, x17, lsl #1
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    ldrh w7, [x11]
    ldrh w8, [x11, x13]
    strh w7, [sp, #16]
    strh w8, [sp, #18]
    ldrh w14, [x12]
    ldrh w15, [x12, x13]
    strh w14, [sp, #20]
    strh w15, [sp, #22]
    add x11, x11, x16
    add x12, x12, x16
    cmp w7, w8
    ccmp w7, w14, #0, eq
    ccmp w7, w15, #0, eq
    cset w17, eq
    ldrh w8, [x11]
    ldrh w14, [x11, x13]
    strh w8, [sp, #24]
    strh w14, [sp, #26]
    cmp w7, w8
    ccmp w7, w14, #0, eq
    ldrh w8, [x12]
    ldrh w14, [x12, x13]
    strh w8, [sp, #28]
    strh w14, [sp, #30]
    ccmp w7, w8, #0, eq
    ccmp w7, w14, #0, eq
    ccmp w17, #0, #4, eq
    b.eq 1f
    mov w0, w7
    ldp x29, x30, [sp], #48
    ret
1:  ; the corners differ
    add x9, x9, #WC_JIT
    ldp w11, w12, [x9]
    ldp w13, w14, [x9, #8]
    cmp w11, w4
    ccmp w12, w5, #0, eq
    ccmp w13, w6, #0, eq
    ccmp w14, #1, #0, eq
    b.eq 2f
    stp w4, w5, [x9]
    mov w14, #1
    stp w6, w14, [x9, #8]
    stp w1, w2, [sp, #32]
    str w3, [sp, #40]
    ldr x0, [x10, #WG_CLIM]
    ldr x0, [x0, #CL_ZSEED]
    mov w1, w4
    mov w2, w5
    mov w3, w6
    add x4, x9, #16
    mov x9, x4
    str x9, [sp, #-16]!
    bl zoom_cell
    ldr x4, [sp], #16
    ldp w1, w2, [sp, #32]
    ldr w3, [sp, #40]
    b 3f
2:  add x4, x9, #16
3:  bl zoom_pick
    add x9, sp, #16
    ldrh w0, [x9, w0, uxtw #1]
    ldp x29, x30, [sp], #48
    ret
