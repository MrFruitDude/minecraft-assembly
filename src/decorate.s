; Decoration: the framework that places features in proto chunks. Reading and writing blocks over 3x3 chunks,
; placement modifiers, placed and configured features, selectors, the order of features, freezing and snow.
; Interface in docs/PARITY-features.md, constants in inc/feature.inc.
; Horizon: worldgen/decoration.rs, feature_sort.rs, generator_decoration.rs, feature_region.rs, placement.rs,
; placement/chain.rs, placement/layer.rs, feature_graph.rs, biome_temperature.rs, biome_weather.rs.
.include "featpriv.inc"

.set TMP_BYTES, 0x800000        ; address space for scratch. Only pages that a feature touches get memory

; Finds the chunk of a block. x0 = DW*, w1 = x, w3 = z -> x9 = PC*, w10 = z*16 + x in the chunk.
; Jumps to \out when it is not one of the nine. Uses x11.
.macro CHUNKOF out
    ldp w9, w10, [x0, #DW_X0]
    sub w9, w1, w9
    sub w10, w3, w10
    mov w11, #48
    cmp w9, w11
    ccmp w10, w11, #2, lo
    b.hs \out
    lsr w11, w9, #4                 ; column and row of the table
    and w9, w9, #15
    bfi w9, w10, #4, #4             ; z*16 + x
    lsr w10, w10, #4
    add w10, w10, w10, lsl #1
    add w11, w11, w10
    mov w10, w9
    add x9, x0, #DW_TAB
    ldr x9, [x9, w11, uxtw #3]
.endm
; \i (w register) = layers above the lowest block; jumps to \out for a y outside the world. Uses x11, x12.
.macro LAYER i, out
    ldp w11, w12, [x0, #DW_MINY]
    sub w12, w12, w11
    sub w11, w2, w11
    cmp w11, w12
    b.hs \out
    mov \i, w11
.endm

; ---------------------------------------------------------------------------------------------------
; Blocks
; ---------------------------------------------------------------------------------------------------

; _dc_get(DW*, x, y, z) -> w0 state. Void air above and below the world. A section without any block reads as air
; even where cave air is stored, as in ProtoChunk. Keeps x1-x8. Leaf.
FN _dc_get
    CHUNKOF 8f
    LAYER w12, 7f
    add w10, w10, w12, lsl #8
    add x9, x9, #PC_BLOCKS
    ldrh w11, [x9, w10, uxtw #1]
    ldr w12, [x0, #DW_CAVE]
    cmp w11, w12
    b.eq 1f
    mov w0, w11
    ret
1:  ; cave air: is there any block in the section?
    lsr w10, w10, #12
    add x9, x9, x10, lsl #13
    ldp w12, w13, [x0, #DW_CAVE]
    mov w10, #4096
2:  ldrh w11, [x9], #2
    cmp w11, w12
    ccmp w11, w13, #4, ne
    b.ne 3f
    subs w10, w10, #1
    b.ne 2b
    mov w0, w13
    ret
3:  mov w0, w12
    ret
7:  ldr x9, [x0, #DW_DD]
    ldr w0, [x9, #DD_VOID]
    ret
8:  b _dc_fail

; _dc_setraw(DW*, x, y, z, w4 state): the stored block alone. Leaf.
FN _dc_setraw
    CHUNKOF 8b
    ldr w11, [x9, #PC_FLAGS]
    tbnz w11, #1, 7f                ; PCF_FULL
    LAYER w12, 7f
    add w10, w10, w12, lsl #8
    add x9, x9, #PC_BLOCKS
    strh w4, [x9, w10, uxtw #1]
7:  ret

; One heightmap after a write. x5 = the column's entry in map 0, w2 = y, w6 = map bits of the new state,
; x9 = the block's address, w12 = layer. Uses w13-w17, x7, x8.
.macro HMAP kind
    ldrsh w13, [x5, #\kind*512]
    sub w14, w13, #2
    cmp w2, w14
    b.le Lh3_\@                         ; far below the top
    tbz w6, #\kind, Lh1_\@
    cmp w2, w13
    b.lt Lh3_\@
    add w14, w2, #1
    b Lh2_\@
Lh1_\@:  sub w14, w13, #1
    cmp w2, w14
    b.ne Lh3_\@
    ; the top block has gone: the next one below that counts, or the bottom
    mov x15, x9
    mov w14, w2
    mov w16, w12
Lh4_\@:  cbz w16, Lh2_\@
    sub x15, x15, #512              ; one layer down
    ldrh w17, [x15]
    ldrb w17, [x7, w17, uxtw]
    sub w16, w16, #1
    tbnz w17, #\kind, Lh5_\@
    sub w14, w14, #1
    b Lh4_\@
Lh5_\@:
Lh2_\@:  strh w14, [x5, #\kind*512]
Lh3_\@:
.endm

; _dc_set(DW*, x, y, z, w4 state, w5 UPD_*) -> w0 1 written, 0 outside the nine chunks. World.set_block:
; block, live heightmaps, block entity, marks for post-processing. Keeps x1 and x3.
FN _dc_set
    CHUNKOF 8f
    ldr w11, [x9, #PC_FLAGS]
    tbnz w11, #1, 7f                ; a finished chunk takes nothing but says yes
    mov x16, x9
    mov w17, w5
    LAYER w12, 5f
    add x5, x9, #PC_MAPS
    add x5, x5, w10, uxtw #1
    add w10, w10, w12, lsl #8
    add x9, x9, #PC_BLOCKS
    add x9, x9, w10, uxtw #1
    ldrh w15, [x9]                  ; old state
    ldp w13, w14, [x0, #DW_CAVE]
    cmp w15, w13
    ccmp w4, w14, #0, eq
    b.eq 9f                         ; air into cave air
2:  strh w4, [x9]
    stp x16, x17, [sp, #-32]!
    str w15, [sp, #16]
    ldr x7, [x0, #DW_DD]
    ldr x7, [x7, #DD_OPQ]
    ldrb w6, [x7, w4, uxtw]
    HMAP PH_SURFACE
    HMAP PH_FLOOR
    HMAP PH_MOTION
    HMAP PH_NOLEAVES
    ldr w15, [sp, #16]
    ldp x16, x17, [sp], #32
    ldr x11, [x16, #PC_BE]
    cbnz x11, 6f
5:  ; mushrooms mark their own position, soul sand and magma the one above
    tbnz w17, #4, 7f                ; UPD_KNOWNSHAPE
    SFLAGS 11, 4, x0
    tst w11, #(SFL_PPSELF | SFL_PPABOVE)
    b.eq 7f
    add w12, w2, w11, lsr #31       ; SFL_PPABOVE is bit 31
    mov x9, x16
    b dc_markat
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret
6:  ; a block entity stays when the block is the same with other properties
    ldr x12, [x0, #DW_DD]
    ldr x12, [x12, #DD_STATES]
    mov w13, #ST_SIZE
    umaddl x14, w15, w13, x12
    ldrh w14, [x14, #ST_BLOCK]
    umaddl x13, w4, w13, x12
    ldrh w13, [x13, #ST_BLOCK]
    cmp w13, w14
    b.eq 5b
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    stp x4, x17, [sp, #48]
    mov x0, x16
    bl dc_bedrop
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x4, x17, [sp, #48]
    ldp x29, x30, [sp], #64
    mov x16, x9
    b 5b
9:  ; air into cave air changes nothing in a section without blocks
    mov w6, w10
    lsr w6, w6, #12
    add x7, x16, #PC_BLOCKS
    add x7, x7, x6, lsl #13
    mov w6, #4096
1:  ldrh w8, [x7], #2
    cmp w8, w13
    ccmp w8, w14, #4, ne
    b.ne 2b
    subs w6, w6, #1
    b.ne 1b
    b 7b

; dc_markat(x9 PC*, w1 x, w12 y, w3 z, x0 DW*) -> w0 1: sets the bit in PC_MARKS. Nothing outside the world. Leaf.
dc_markat:
    ldp w10, w11, [x0, #DW_MINY]
    sub w11, w11, w10
    sub w12, w12, w10
    mov w0, #1
    cmp w12, w11
    b.hs 1f
    and w10, w1, #15
    bfi w10, w3, #4, #4
    add w10, w10, w12, lsl #8
    add x9, x9, #PC_MARKS & 0xfff000
    add x9, x9, #PC_MARKS & 0xfff
    lsr w11, w10, #3
    ldrb w12, [x9, w11, uxtw]
    and w10, w10, #7
    lsl w10, w0, w10
    orr w12, w12, w10
    strb w12, [x9, w11, uxtw]
1:  ret

; _dc_mark(DW*, x, y, z): marks a block for post-processing
FN _dc_mark
    CHUNKOF Lgofail
    mov w12, w2
    b dc_markat
Lgofail:
    b _dc_fail

; _dc_destroy(DW*, x, y, z) -> w0: destroyBlock without an entity, 0 when there is only air
FN _dc_destroy
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _dc_get                      ; keeps x1-x8
    ldr x9, [sp, #16]
    SFLAGS 10, 0, x9
    mov x0, x9
    ldp x29, x30, [sp], #32
    tbnz w10, #0, 1f                ; SFL_AIR
    ldr w4, [x0, #DW_AIR]
    mov w5, #UPD_ALL
    b _dc_set
1:  mov w0, #0
    ret

; _dc_heightat(DW*, w1 PH_*, w2 x, w3 z) -> w0 first free y. Keeps x4-x8. Leaf.
FN _dc_heightat
    mov w12, w1
    mov w1, w2
    CHUNKOF Lgofail
    add w10, w10, w12, lsl #8
    add x9, x9, #PC_MAPS
    ldrsh w0, [x9, w10, uxtw #1]
    ret

; ---------------------------------------------------------------------------------------------------
; What features leave beside blocks
; ---------------------------------------------------------------------------------------------------

; dc_bedrop(PC*, w1 x, w2 y, w3 z) -> x9 the PC*: removes the block entity at a position
dc_bedrop:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    add x23, x19, #PC_BE
1:  ldr x0, [x23]
    cbz x0, 9f
    ldp w9, w10, [x0, #PX_X]
    ldr w11, [x0, #PX_Z]
    cmp w9, w20
    ccmp w10, w21, #0, eq
    ccmp w11, w22, #0, eq
    b.eq 2f
    add x23, x0, #PX_NEXT
    b 1b
2:  ldr x9, [x0, #PX_NEXT]
    str x9, [x23]
    ldr w9, [x19, #PC_NBT]
    cbz w9, 3f
3:  bl _free
    b 1b
9:  mov x9, x19
    LEAVE

; px_new(x1 list head, w2 x, w3 y, w4 z, x5 data, x6 bytes): appends a record with a copy of the data
px_new:
    ENTER
    mov x19, x1
    mov w20, w2
    mov w21, w3
    mov w22, w4
    mov x23, x5
    mov x24, x6
    add x0, x24, #PX_DATA + 8
    bl _malloc
    cbz x0, 9f
    mov x25, x0
    stp w20, w21, [x25, #PX_X]
    str w22, [x25, #PX_Z]
    str xzr, [x25, #PX_NEXT]
    add x0, x25, #PX_DATA + 8
    stp x24, x0, [x25, #PX_LEN]
    mov x1, x23
    mov x2, x24
    bl _memcpy
1:  ldr x9, [x19]
    cbz x9, 2f
    add x19, x9, #PX_NEXT
    b 1b
2:  str x25, [x19]
    LEAVE
9:  CSTR x0, "decoration: out of memory"
    b _rt_panic

; _dc_be(DW*, x, y, z, x4 NBT, x5 bytes): the block entity at a position, in place of an earlier one
FN _dc_be
    CHUNKOF Lgofail
    ldr w11, [x9, #PC_FLAGS]
    tbz w11, #1, 1f
    ret
1:  stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x9, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    stp x4, x5, [sp, #48]
    mov x0, x9
    bl dc_bedrop
    ldp x1, x2, [sp, #16]
    ldp x3, x4, [sp, #32]
    ldp x5, x6, [sp, #48]
    ldp x29, x30, [sp], #64
    add x1, x1, #PC_BE
    b px_new

; _dc_ent(DW*, x, y, z, x4 NBT, x5 bytes): an entity
FN _dc_ent
    CHUNKOF Lgofail
    ldr w11, [x9, #PC_FLAGS]
    tbz w11, #1, 1f
    ret
1:  mov x6, x5
    mov x5, x4
    mov w4, w3
    mov w3, w2
    mov w2, w1
    add x1, x9, #PC_ENT
    b px_new

; _dc_ftick(DW*, x, y, z, w4 1 water or 2 lava, w5 delay)
FN _dc_ftick
    mov w6, w4
    mov w7, #PC_FTICKS
    b dc_tick
; _dc_btick(DW*, x, y, z, w4 state, w5 delay)
FN _dc_btick
    ldr x9, [x0, #DW_DD]
    ldr x9, [x9, #DD_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w4, w10, x9
    ldrh w6, [x9, #ST_BLOCK]
    mov w7, #PC_BTICKS
; dc_tick(DW*, x, y, z, w5 delay, w6 kind, w7 offset of the list): one per position and kind, in order. A chunk being
; generated keeps no delay (ProtoChunkTicks::schedule stores 0); features placed in a live level do (grow.s)
dc_tick:
    ldr w8, [x0, #DW_GEN]
    cmp w8, #0
    csel w5, w5, wzr, eq
    CHUNKOF Lgofail
    ldr w11, [x9, #PC_FLAGS]
    tbnz w11, #1, 9f
    add x10, x9, w7, uxtw           ; TICK*, then count and room
    ldr x11, [x10]
    ldp w12, w13, [x10, #8]
    mov w14, w12
    mov x15, x11
1:  cbz w14, 2f
    ldp w8, w16, [x15, #TICK_X]
    ldr w17, [x15, #TICK_Z]
    cmp w8, w1
    ccmp w16, w2, #0, eq
    ccmp w17, w3, #0, eq
    ldr w8, [x15, #TICK_KIND]
    ccmp w8, w6, #0, eq
    b.eq 9f
    add x15, x15, #TICK_SIZE
    sub w14, w14, #1
    b 1b
2:  cmp w12, w13
    b.lo 3f
    ; make room
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    stp x3, x5, [sp, #32]
    stp x6, x10, [sp, #48]
    lsl w13, w13, #1
    cmp w13, #16
    mov w9, #16
    csel w13, w13, w9, hi
    str w13, [sp, #64]
    mov x0, x11
    mov w9, #TICK_SIZE
    umull x1, w13, w9
    bl _realloc
    cbz x0, 8f
    mov x11, x0
    ldp x1, x2, [sp, #16]
    ldp x3, x5, [sp, #32]
    ldp x6, x10, [sp, #48]
    ldr w13, [sp, #64]
    ldp x29, x30, [sp], #80
    str x11, [x10]
    ldr w12, [x10, #8]
    str w13, [x10, #12]
3:  mov w9, #TICK_SIZE
    umaddl x15, w12, w9, x11
    stp w1, w2, [x15, #TICK_X]
    str w3, [x15, #TICK_Z]
    str w6, [x15, #TICK_KIND]
    str w5, [x15, #TICK_DELAY]
    str wzr, [x15, #TICK_PRIO]
    add w12, w12, #1
    str w12, [x10, #8]
9:  ret
8:  CSTR x0, "decoration: out of memory"
    b _rt_panic

; ---------------------------------------------------------------------------------------------------
; Scratch and early ends
; ---------------------------------------------------------------------------------------------------

; _dc_tmp(DW*, x1 bytes) -> scratch, not cleared, 16-aligned. Keeps x2-x8. Leaf.
FN _dc_tmp
    ldp x9, x10, [x0, #DW_TMPTOP]
    add x1, x1, #15
    and x1, x1, #~15
    add x11, x9, x1
    cmp x11, x10
    b.hi 1f
    str x11, [x0, #DW_TMPTOP]
    mov x0, x9
    ret
1:  CSTR x0, "decoration: a feature needs more scratch than there is"
    b _rt_panic
FN _dc_tmpmark
    ldr x0, [x0, #DW_TMPTOP]
    ret
FN _dc_tmpfree
    str x1, [x0, #DW_TMPTOP]
    ret

; _dc_guard(DW*, x1 fn, x2 ctx) -> w0 1 when fn(DW*, ctx) returned, 0 when _dc_fail stopped it. x1 = fn's w0.
; Guards nest. Scratch taken inside is given back.
FN _dc_guard
    ENTER 32
    mov x19, x0
    ldr x9, [x19, #DW_FP]
    ldr x10, [x19, #DW_TMPTOP]
    stp x9, x10, [sp]
    str x19, [sp, #16]
    str x29, [x19, #DW_FP]
    mov x16, x1
    mov x1, x2
    blr x16
    mov w1, w0
    mov w0, #1
dc_unguard:
    ldp x9, x10, [sp]
    str x9, [x19, #DW_FP]
    str x10, [x19, #DW_TMPTOP]
    LEAVE

; _dc_fail(DW*): ends the innermost guard. Does not return.
FN _dc_fail
    ldr x9, [x0, #DW_FP]
    cbz x9, 1f
    mov x29, x9
    sub sp, x29, #32
    ldr x19, [sp, #16]
    mov w1, #0
    mov w0, #0
    b dc_unguard
1:  CSTR x0, "decoration: _dc_fail outside a guard"
    b _rt_panic

; ---------------------------------------------------------------------------------------------------
; Biomes, freezing and snow
; ---------------------------------------------------------------------------------------------------

; _dc_biome(DW*, x, y, z) -> w0 biome id at a block, y clamped to the world
FN _dc_biome
    CHUNKOF Lgofail
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x9, [sp, #16]
    ldp w10, w11, [x0, #DW_MINY]
    sub w11, w11, #1
    cmp w2, w10
    csel w2, w2, w10, gt
    cmp w2, w11
    csel w2, w2, w11, lt
    ldr x0, [x0, #DW_WG]
    add x4, sp, #24
    bl _cl_zoom
    ldr x9, [sp, #16]
    ldp w1, w2, [sp, #24]
    ldr w3, [sp, #32]
    ldp x29, x30, [sp], #48
    ldp w10, w11, [x9, #PC_X]
    sub w1, w1, w10, lsl #2
    sub w3, w3, w11, lsl #2
    add w1, w1, #1
    add w3, w3, #1
    ldp w10, w11, [x9, #PC_MINY]
    sub w2, w2, w10, asr #2
    lsr w11, w11, #2                ; quarters per column
    sub w12, w11, #1
    cmp w2, #0
    csel w2, w2, wzr, gt
    cmp w2, w12
    csel w2, w2, w12, lt
    mov w12, #6
    madd w1, w1, w12, w3
    madd w1, w1, w11, w2
    add x9, x9, #PC_QUARTS
    ldrh w0, [x9, w1, uxtw #1]
    ret

.section __TEXT,__const
.p2align 3
Lcd:
.set K_005, 0
    .double 0.05
.set K_02, 8
    .double 0.2
.set K_03, 16
    .double 0.3
.set K_009, 24
    .double 0.09
.set K_08, 32
    .double 0.8
.set K_200, 40
    .double 200.0
.set KF_015, 48
    .float 0.15
.set KF_02, 52
    .float 0.2
.set KF_005, 56
    .float 0.05
.set KF_40, 60
    .float 40.0
.set KF_1_7, 64                     ; 1/7, 2/7, 4/7
    .float 0.14285714924335479736, 0.28571429848670959473, 0.57142859697341918945
    .text

; _dc_info2(DW*, d0 x, d1 z) -> d0: biome info noise, an f32 widened
FN _dc_info2
    ldr x0, [x0, #DW_DD]
    ldr x0, [x0, #DD_TEMP]
    add x0, x0, #TN_INFO
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _simplex_get2
    ldp x29, x30, [sp], #16
    fcvt s0, d0
    fcvt d0, s0
    ret

; dc_temp(DW*, w1 x, w2 y, w3 z, w4 biome) -> s0: height_adjusted
dc_temp:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr x23, [x19, #DW_DD]
    ldr x9, [x23, #DD_BIOMES]
    ubfiz x11, x4, #6, #32          ; BI_SIZE
    add x9, x9, x11
    ldr s12, [x9, #BI_TEMP]
    ldr w9, [x9, #BI_FLAGS]
    ldr x24, [x23, #DD_TEMP]
    ADR x25, Lcd
    scvtf d8, w20
    scvtf d9, w22
    tbz w9, #1, 3f
    ; the frozen modifier: patches of 0.2
    ldr d0, [x25, #K_005]
    fmul d10, d8, d0
    fmul d11, d9, d0
    fmov s13, wzr
    mov w26, #0
1:  mov w9, #PN_SIZE
    umaddl x0, w26, w9, x24
    mov w9, #1
    lsl w9, w9, w26
    scvtf d3, w9
    fmov d2, #1.0
    fdiv d3, d2, d3                 ; frequency 1, 1/2, 1/4
    fmul d0, d10, d3
    fmul d1, d11, d3
    bl _simplex_get2
    fcvt s0, d0
    add x9, x25, #KF_1_7
    ldr s1, [x9, w26, uxtw #2]
    fmul s0, s1, s0
    fadd s13, s13, s0
    add w26, w26, #1
    cmp w26, #3
    b.ne 1b
    fmov s1, #7.0
    fmul s13, s13, s1
    ldr d2, [x25, #K_02]
    fmul d0, d8, d2
    fmul d1, d9, d2
    mov x0, x19
    bl _dc_info2
    fcvt d1, s13
    fadd d0, d1, d0
    ldr d1, [x25, #K_03]
    fcmp d0, d1
    b.pl 3f
    ldr d2, [x25, #K_009]
    fmul d0, d8, d2
    fmul d1, d9, d2
    mov x0, x19
    bl _dc_info2
    ldr d1, [x25, #K_08]
    fcmp d0, d1
    b.pl 3f
    ldr s12, [x25, #KF_02]
3:  ; colder from 17 above the sea on
    ldr w9, [x23, #DD_CTX + 8]
    add w26, w9, #17
    cmp w21, w26
    b.le 4f
    scvtf s0, w20
    scvtf s1, w22
    fmov s2, #8.0
    fdiv s0, s0, s2
    fdiv s1, s1, s2
    fcvt d0, s0
    fcvt d1, s1
    add x0, x24, #TN_HEIGHT
    bl _simplex_get2
    fcvt s0, d0
    fmov s1, #8.0
    fmul s0, s0, s1
    scvtf s1, w21
    fadd s0, s0, s1
    scvtf s1, w26
    fsub s0, s0, s1
    ldp s1, s2, [x25, #KF_005]
    fmul s0, s0, s1
    fdiv s0, s0, s2
    fsub s12, s12, s0
4:  fmov s0, s12
    LEAVE

; _dc_warmb(DW*, x, y, z, w4 biome) -> w0 1 warm enough to rain. The common case needs no noise.
; Only DW_WG and DW_DD of the DW are read, so a caller without a worker may pass a made-up one.
FN _dc_warmb
dc_warm:
    ldr x9, [x0, #DW_DD]
    ldr w10, [x9, #DD_CTX + 8]
    ldr x9, [x9, #DD_BIOMES]
    ubfiz x11, x4, #6, #32          ; BI_SIZE
    add x9, x9, x11
    ldr s0, [x9, #BI_TEMP]
    ldr w9, [x9, #BI_FLAGS]
    add w10, w10, #17
    cmp w2, w10
    b.gt 1f
    tbz w9, #1, 2f
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl dc_temp
    ldp x29, x30, [sp], #16
2:  ADR x9, Lcd
    ldr s1, [x9, #KF_015]
    fcmp s0, s1
    cset w0, ge
    ret

; _dc_warm(DW*, x, y, z) -> w0: warmEnoughToRain for the biome there
FN _dc_warm
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    bl _dc_biome
    mov w4, w0
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
    b dc_warm

; _dc_freezes(DW*, x, y, z, w4 edge) -> w0: shouldFreeze with the biome at the position
FN _dc_freezes
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    bl _dc_biome
    mov w5, w0
    mov w4, w23
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _dc_freezesb
    LEAVE
; _dc_freezesb(DW*, x, y, z, w4 edge, w5 biome) -> w0: the same with a biome the caller has looked up
FN _dc_freezesb
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w4, w5
    bl dc_warm
    cbnz w0, 8f
    ldp w9, w10, [x19, #DW_MINY]
    cmp w21, w9
    b.lt 8f
    cmp w21, w10
    b.ge 8f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _dc_get
    SFLAGS 9, 0, x19
    tst w9, #SFL_WATER
    b.eq 8f
    tst w9, #SFL_LIQUID
    b.eq 8f
    cbz w23, 7f
    ; at the edge: one of the four neighbours is not water. West, east, north, south
    mov w24, #0
1:  ADR x9, Ledge
    add x9, x9, w24, uxtw #1
    ldrsb w1, [x9]
    ldrsb w3, [x9, #1]
    add w1, w1, w20
    add w3, w3, w22
    mov w2, w21
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tst w9, #SFL_WATER
    b.eq 7f
    add w24, w24, #1
    cmp w24, #4
    b.ne 1b
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE
    .section __TEXT,__const
Ledge: .byte -1, 0, 1, 0, 0, -1, 0, 1
    .text

; _dc_snows(DW*, x, y, z) -> w0: shouldSnow with the biome at the position
FN _dc_snows
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _dc_biome
    mov w4, w0
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _dc_snowsb
    LEAVE
; _dc_snowsb(DW*, x, y, z, w4 biome) -> w0
FN _dc_snowsb
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr x23, [x19, #DW_DD]
    ldr x9, [x23, #DD_BIOMES]
    ubfiz x11, x4, #6, #32          ; BI_SIZE
    add x9, x9, x11
    ldr w9, [x9, #BI_FLAGS]
    tbz w9, #0, 8f                  ; no precipitation
    bl dc_warm
    cbnz w0, 8f
    ldp w9, w10, [x19, #DW_MINY]
    cmp w21, w9
    b.lt 8f
    cmp w21, w10
    b.ge 8f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _dc_get
    SFLAGS 9, 0, x19
    ldr w4, [x23, #DD_SNOW]
    tbnz w9, #0, 1f                 ; air
    ldr x10, [x23, #DD_STATES]
    mov w11, #ST_SIZE
    umaddl x9, w0, w11, x10
    ldrh w9, [x9, #ST_BLOCK]
    umaddl x12, w4, w11, x10
    ldrh w12, [x12, #ST_BLOCK]
    cmp w9, w12
    b.ne 8f
1:  mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _dc_survives
    LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Placement modifiers. PL_* in featpriv.inc
; ---------------------------------------------------------------------------------------------------

; pl_next(DW*, XR*, -, x, y, z, x6 PL*, w7 number) -> w0 1 if anything was placed: runs that modifier, or the
; feature behind the last one
pl_next:
    ldr x9, [x6, #PL_PF]
    ldr w10, [x9, #PF_NMODS]
    cmp w7, w10
    b.hs 1f
    add x10, x9, #PF_MODS
    ldr x2, [x10, w7, uxtw #3]
    add w7, w7, #1
    ldr x16, [x2]
    br x16
1:  ldr x9, [x9, #PF_CF]
    ldp x16, x2, [x9]               ; CF_PLACE, CF_CFG
    br x16

; _fe_place(DW*, XR*, PF*, x, y, z) -> w0: a placed feature inside another feature or a structure
FN _fe_place
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x2, xzr, [sp, #16]
    add x6, sp, #16
    mov w7, #0
    bl pl_next
    ldp x29, x30, [sp], #32
    ret

; _fe_feature(DW*, XR*, CF*, x, y, z) -> w0: a configured feature
FN _fe_feature
    ldp x16, x2, [x2]
    br x16

; Frames of modifiers: PLSAVE keeps everything pl_next needs over a call, PLBACK gets it back
.macro PLSAVE
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp w3, w4, [sp, #32]
    stp w5, w7, [sp, #40]
    stp x6, x2, [sp, #48]
.endm
.macro PLBACK
    ldp x0, x1, [sp, #16]
    ldp w3, w4, [sp, #32]
    ldp w5, w7, [sp, #40]
    ldp x6, x2, [sp, #48]
    ldp x29, x30, [sp], #64
.endm
pl_none:
    mov w0, #0
    ret

.set PM_OBJ, 16         ; provider or predicate
.set PM_OBJ2, 24
.set PM_OBJ3, 32
.set PM_A, 40           ; two i32
.set PM_B, 44
.set PM_D, 48           ; two f64
.set PM_E, 56
.set PM_SIZE, 64

; biome: the feature is one of those of the biome at the position. An error without a top-level feature
pm_biome:
    PLSAVE
    ldr x9, [x6, #PL_TOP]
    cbz x9, 1f
    mov w1, w3
    mov w2, w4
    mov w3, w5
    bl _dc_biome
    mov w8, w0
    PLBACK
    ldr x9, [x6, #PL_TOP]
    add x9, x9, #PF_BIOMES
    lsr w10, w8, #6
    ldr x10, [x9, w10, uxtw #3]
    lsr x10, x10, x8
    tbz w10, #0, pl_none
    b pl_next
1:  b _dc_fail
pm_pred:
    PLSAVE
    ldr x2, [x2, #PM_OBJ]
    bl _fe_pred
    mov w8, w0
    PLBACK
    cbz w8, pl_none
    b pl_next
; environment_scan: PM_OBJ target, PM_OBJ2 allowed, PM_A steps, PM_B direction 1 or -1
pm_scan:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    str x6, [sp]
    str w7, [sp, #8]
    ldr w25, [x21, #PM_A]
.macro SCANTEST what
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #\what]
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl _fe_pred
.endm
    SCANTEST PM_OBJ2
    cbz w0, 9f
1:  SCANTEST PM_OBJ
    cbnz w0, 2f
    ldr w9, [x21, #PM_B]
    add w23, w23, w9
    ldp w9, w10, [x19, #DW_MINY]
    cmp w23, w9
    b.lt 8f
    cmp w23, w10
    b.ge 8f
    SCANTEST PM_OBJ2
    cbz w0, 3f
    subs w25, w25, #1
    b.ne 1b
3:  SCANTEST PM_OBJ
    cbz w0, 9f
2:  mov x0, x19
    mov x1, x20
    mov w3, w22
    mov w4, w23
    mov w5, w24
    ldr x6, [sp]
    ldr w7, [sp, #8]
    bl pl_next
9:  LEAVE
8:  mov w0, #0
    LEAVE
; heightmap: PM_A kind
pm_height:
    PLSAVE
    ldr w1, [x2, #PM_A]
    mov w2, w3
    mov w3, w5
    bl _dc_heightat
    mov w8, w0
    PLBACK
    ldr w9, [x0, #DW_MINY]
    cmp w8, w9
    b.le pl_none
    mov w4, w8
    b pl_next
; surface_relative_threshold_filter: PM_A kind, PM_D and PM_E i64 bounds
pm_relative:
    PLSAVE
    ldr w1, [x2, #PM_A]
    mov w2, w3
    mov w3, w5
    bl _dc_heightat
    sxtw x8, w0
    PLBACK
    ldp x9, x10, [x2, #PM_D]
    add x9, x9, x8
    add x10, x10, x8
    cmp x9, w4, sxtw
    b.gt pl_none
    cmp x10, w4, sxtw
    b.lt pl_none
    b pl_next
; surface_water_depth_filter: PM_A most
pm_depth:
    PLSAVE
    mov w1, #PH_FLOOR
    mov w2, w3
    mov w3, w5
    bl _dc_heightat
    mov w8, w0
    ldr x0, [sp, #16]
    mov w1, #PH_SURFACE
    ldr w2, [sp, #32]
    ldr w3, [sp, #40]
    bl _dc_heightat                 ; keeps w8
    sub w8, w0, w8
    PLBACK
    ldr w9, [x2, #PM_A]
    cmp w8, w9
    b.gt pl_none
    b pl_next
; count: PM_OBJ provider
pm_count:
    PLSAVE
    ldr x2, [x2, #PM_OBJ]
    bl _fe_int
    mov w8, w0
    PLBACK
; the position w8 times
pl_repeat:
    cmp w8, #1
    b.lt pl_none
    b.eq pl_next
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w3
    mov w22, w4
    mov w23, w5
    mov x24, x6
    mov w25, w7
    mov w26, w8
    mov w27, #0
1:  mov x0, x19
    mov x1, x20
    mov w3, w21
    mov w4, w22
    mov w5, w23
    mov x6, x24
    mov w7, w25
    bl pl_next
    orr w27, w27, w0
    subs w26, w26, #1
    b.ne 1b
    mov w0, w27
    LEAVE
; noise_based_count: PM_A ratio, PM_D factor, PM_E offset
pm_noisecount:
    PLSAVE
    scvtf d0, w3
    scvtf d1, w5
    ldr d2, [x2, #PM_D]
    fdiv d0, d0, d2
    fdiv d1, d1, d2
    bl _dc_info2
    ldr x2, [sp, #56]
    ldr d1, [x2, #PM_E]
    fadd d0, d0, d1
    ldr w9, [x2, #PM_A]
    scvtf d1, w9
    fmul d0, d0, d1
    fcvtps w8, d0
    PLBACK
    b pl_repeat
; noise_threshold_count: PM_A below, PM_B above, PM_D level
pm_threshold:
    PLSAVE
    scvtf d0, w3
    scvtf d1, w5
    ADR x9, Lcd
    ldr d2, [x9, #K_200]
    fdiv d0, d0, d2
    fdiv d1, d1, d2
    bl _dc_info2
    ldr x2, [sp, #56]
    ldr d1, [x2, #PM_D]
    ldp w8, w9, [x2, #PM_A]
    fcmp d0, d1
    csel w8, w8, w9, mi
    PLBACK
    b pl_repeat
; in_square: bounds are 16, x first
pm_square:
    XRN x12, x1
    lsr x12, x12, #60
    add w3, w3, w12
    XRN x12, x1
    lsr x12, x12, #60
    add w5, w5, w12
    b pl_next
; rarity_filter and random_chance: PM_A f32 chance
pm_chance:
    XRN x12, x1
    lsr x12, x12, #40
    ucvtf s0, w12, #24
    ldr s1, [x2, #PM_A]
    fcmp s0, s1
    b.pl pl_none
    b pl_next
; height_range: PM_OBJ
pm_range:
    PLSAVE
    ldr x2, [x2, #PM_OBJ]
    bl _fe_height
    mov w8, w0
    PLBACK
    mov w4, w8
    b pl_next
; offset: PM_OBJ, PM_OBJ2, PM_OBJ3 for x, y, z
pm_offset:
    PLSAVE
    ldr x2, [x2, #PM_OBJ]
    bl _fe_int
    ldr w9, [sp, #32]
    add w9, w9, w0
    str w9, [sp, #32]
    ldp x0, x1, [sp, #16]
    ldr x2, [sp, #56]
    ldr x2, [x2, #PM_OBJ2]
    bl _fe_int
    ldr w9, [sp, #36]
    add w9, w9, w0
    str w9, [sp, #36]
    ldp x0, x1, [sp, #16]
    ldr x2, [sp, #56]
    ldr x2, [x2, #PM_OBJ3]
    bl _fe_int
    ldr w9, [sp, #40]
    add w9, w9, w0
    str w9, [sp, #40]
    PLBACK
    b pl_next
; fixed_placement: PM_A count, positions behind the object. Those in the chunk of the position
pm_fixed:
    ENTER
    mov x19, x0
    mov x20, x1
    asr w21, w3, #4
    asr w22, w5, #4
    mov x24, x6
    mov w25, w7
    ldr w26, [x2, #PM_A]
    add x23, x2, #PM_SIZE
    mov w27, #0
1:  cbz w26, 2f
    sub w26, w26, #1
    ldp w3, w4, [x23]
    ldr w5, [x23, #8]
    add x23, x23, #12
    asr w9, w3, #4
    asr w10, w5, #4
    cmp w9, w21
    ccmp w10, w22, #0, eq
    b.ne 1b
    mov x0, x19
    mov x1, x20
    mov x6, x24
    mov w7, w25
    bl pl_next
    orr w27, w27, w0
    b 1b
2:  mov w0, w27
    LEAVE
; randomly_selected: BP_DX count, objects at BP_LIST: one of them, with one draw
pm_oneof:
    mov x17, x30
    mov x16, x0
    mov x0, x1
    mov x8, x1
    ldr w1, [x2, #8]
    bl _dk_bound                    ; keeps x1-x8, x16 and x17
    add x2, x2, #16
    ldr x2, [x2, w0, uxtw #3]
    mov x0, x16
    mov x1, x8
    mov x30, x17
    ldr x16, [x2]
    br x16
; cuboid: PM_OBJ xz size, PM_OBJ2 y size, PM_A 1 with edges, PM_B 1 with the inside
pm_cuboid:
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov x21, x2
    stp w3, w4, [sp]
    stp w5, w7, [sp, #8]
    str x6, [sp, #16]
    ldr x2, [x21, #PM_OBJ2]
    bl _fe_int
    mov w23, w0                     ; y size
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #PM_OBJ]
    bl _fe_int
    mov w22, w0                     ; x size
    mov x0, x19
    mov x1, x20
    ldr x2, [x21, #PM_OBJ]
    bl _fe_int
    mov w24, w0                     ; z size
    mov w28, #0
    cmp w22, #1
    b.lt 9f
    cmp w23, #1
    b.lt 9f
    cmp w24, #1
    b.lt 9f
    mov w25, #0
1:  mov w26, #0
2:  mov w27, #0
3:  ; on how many faces does it lie?
.macro FACE i, n
    sub w10, \n, #1
    cmp \i, #0
    ccmp \i, w10, #4, ne
    cinc w9, w9, eq
.endm
    mov w9, #0
    FACE w25, w22
    FACE w26, w23
    FACE w27, w24
    ldp w10, w11, [x21, #PM_A]
    cmp w9, #2
    ccmp w10, #0, #0, hs
    b.eq 4f                         ; an edge, not wanted
    orr w9, w9, w11
    cbz w9, 4f                      ; inside, not wanted
    mov x0, x19
    mov x1, x20
    ldp w3, w4, [sp]
    ldp w5, w7, [sp, #8]
    ldr x6, [sp, #16]
    add w3, w3, w25
    add w4, w4, w26
    add w5, w5, w27
    bl pl_next
    orr w28, w28, w0
4:  add w27, w27, #1
    cmp w27, w24
    b.ne 3b
    add w26, w26, #1
    cmp w26, w23
    b.ne 2b
    add w25, w25, #1
    cmp w25, w22
    b.ne 1b
9:  mov w0, w28
    LEAVE

; count_on_every_layer: PM_OBJ. All positions are found before anything is placed: later draws of this modifier and
; its look at the world come first.
pm_layers:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    stp w3, w5, [sp]
    str w7, [sp, #8]
    str x6, [sp, #16]
    bl _dc_tmpmark
    str x0, [sp, #24]
    mov w22, #0                     ; layer
    mov w23, #0                     ; positions
    mov x24, #0                     ; their list, 12 bytes each in 16
1:  mov w25, #0                     ; found one in this layer
    mov w26, #0                     ; attempt
2:  mov x0, x19
    mov x1, x20
    ldr x2, [x21, #PM_OBJ]
    bl _fe_int                      ; drawn at every check
    cmp w26, w0
    b.ge 3f
    XRN x12, x20
    lsr x12, x12, #60
    ldr w9, [sp]
    add w27, w9, w12
    XRN x12, x20
    lsr x12, x12, #60
    ldr w9, [sp, #4]
    add w28, w9, w12
    mov x0, x19
    mov w1, #PH_MOTION
    mov w2, w27
    mov w3, w28
    bl _dc_heightat
    mov w2, w0
    mov x0, x19
    mov w1, w27
    mov w3, w28
    mov w4, w22
    bl pl_ground
    add w26, w26, #1
    cbz w1, 2b
    mov w25, w0
    mov x0, x19
    mov x1, #16
    bl _dc_tmp
    cmp x24, #0
    csel x24, x0, x24, eq
    stp w27, w25, [x0]
    str w28, [x0, #8]
    add w23, w23, #1
    mov w25, #1
    b 2b
3:  add w22, w22, #1
    cbnz w25, 1b
    ; now place
    mov w28, #0
4:  cbz w23, 5f
    sub w23, w23, #1
    ldp w3, w4, [x24]
    ldr w5, [x24, #8]
    add x24, x24, #16
    mov x0, x19
    mov x1, x20
    ldr x6, [sp, #16]
    ldr w7, [sp, #8]
    bl pl_next
    orr w28, w28, w0
    b 4b
5:  mov x0, x19
    ldr x1, [sp, #24]
    bl _dc_tmpfree
    mov w0, w28
    LEAVE
; pl_ground(DW*, w1 x, w2 y, w3 z, w4 layer) -> w0 y, w1 1 found: the layer-th place from above with ground below
; and nothing in it
pl_ground:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    bl pl_layer
    mov w24, w0
1:  ldr w9, [x19, #DW_MINY]
    cmp w21, w9
    b.le 8f
    mov x0, x19
    mov w1, w20
    sub w2, w21, #1
    mov w3, w22
    bl pl_layer
    cmp w0, #1                      ; ground
    ccmp w24, #0, #0, eq            ; below nothing
    b.ne 2f
    cbz w23, 7f
    sub w23, w23, #1
2:  mov w24, w0
    sub w21, w21, #1
    b 1b
7:  mov w0, w21
    mov w1, #1
    LEAVE
8:  mov w1, #0
    LEAVE
; pl_layer(DW*, x, y, z) -> w0 0 empty (air, water, lava), 2 bedrock, 1 anything else
pl_layer:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _dc_get
    ldr x9, [sp, #16]
    ldp x29, x30, [sp], #32
    SFLAGS 10, 0, x9
    tbnz w10, #0, 1f                ; air
    tst w10, #SFL_LIQUID
    b.ne 1f
    ldr x9, [x9, #DW_DD]
    ldr w10, [x9, #DD_BEDROCK]
    cmp w0, w10
    mov w0, #1
    cinc w0, w0, eq
    ret
1:  mov w0, #0
    ret

; ---- compiling them: (DD*, JN*) -> object
    .section __DATA,__const
    .p2align 3
pm_types:
    TYP "biome", qc_biome
    TYP "block_predicate_filter", qc_pred
    TYP "environment_scan", qc_scan
    TYP "heightmap", qc_height
    TYP "surface_relative_threshold_filter", qc_relative
    TYP "surface_water_depth_filter", qc_depth
    TYP "noise_based_count", qc_noisecount
    TYP "noise_threshold_count", qc_threshold
    TYP "count_on_every_layer", qc_layers
    TYP "count", qc_count
    TYP "in_square", qc_square
    TYP "cuboid", qc_cuboid
    TYP "offset", qc_offset
    TYP "height_range", qc_range
    TYP "rarity_filter", qc_rarity
    TYP "random_chance", qc_chance
    TYP "fixed_placement", qc_fixed
    TYP "randomly_selected", qc_oneof
    TYPEND

; _dk_modifier(DD*, JN*) -> object
FN _dk_modifier
    ADR x2, pm_types
    CSTR x3, "placement modifier"
    CSTR x4, "type"
    b _dk_type

; x19 = DD*, x20 = JN*, x21 = new object
.macro PMNEW fn
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, PM_SIZE, \fn
    mov x21, x0
.endm
.macro PMEND
    mov x0, x21
    LEAVE
.endm
.macro PMFIELD key, fn, at
    JARG x19, x20, "\key"
    bl \fn
    str x0, [x21, #\at]
.endm
.macro PMNUM key, at
    JGET x20, "\key", _jd_i32
    str w0, [x21, #\at]
.endm
qc_biome:
    PMNEW pm_biome
    PMEND
qc_square:
    PMNEW pm_square
    PMEND
qc_pred:
    PMNEW pm_pred
    PMFIELD "predicate", _fc_pred, PM_OBJ
    PMEND
qc_scan:
    PMNEW pm_scan
    PMFIELD "target_condition", _fc_pred, PM_OBJ
    JOPT x20, "allowed_search_condition"
    mov x1, x0
    mov x0, x19
    bl _fc_pred
    str x0, [x21, #PM_OBJ2]
    PMNUM "max_steps", PM_A
    JGET x20, "direction_of_search", _dk_dir
    cmp w0, #1
    mov w9, #1
    cneg w9, w9, ne
    str w9, [x21, #PM_B]
    PMEND
qc_height:
    PMNEW pm_height
    JGET x20, "heightmap", _dk_heightmap
    str w0, [x21, #PM_A]
    PMEND
qc_relative:
    PMNEW pm_relative
    JGET x20, "heightmap", _dk_heightmap
    str w0, [x21, #PM_A]
    MOV32 w9, 0x80000000
    sxtw x9, w9
    mov w10, #0x7fffffff
    stp x9, x10, [x21, #PM_D]
    JOPT x20, "min_inclusive"
    cbz x0, 1f
    bl _jd_i32
    sxtw x0, w0
    str x0, [x21, #PM_D]
1:  JOPT x20, "max_inclusive"
    cbz x0, 2f
    bl _jd_i32
    sxtw x0, w0
    str x0, [x21, #PM_E]
2:  PMEND
qc_depth:
    PMNEW pm_depth
    PMNUM "max_water_depth", PM_A
    PMEND
qc_noisecount:
    PMNEW pm_noisecount
    PMNUM "noise_to_count_ratio", PM_A
    JGET x20, "noise_factor", _jd_f64
    str d0, [x21, #PM_D]
    JOPT x20, "noise_offset"
    cbz x0, 1f
    bl _jd_f64
    str d0, [x21, #PM_E]
1:  PMEND
qc_threshold:
    PMNEW pm_threshold
    JGET x20, "noise_level", _jd_f64
    str d0, [x21, #PM_D]
    PMNUM "below_noise", PM_A
    PMNUM "above_noise", PM_B
    PMEND
qc_layers:
    PMNEW pm_layers
    PMFIELD "count", _fc_int, PM_OBJ
    PMEND
qc_count:
    PMNEW pm_count
    PMFIELD "count", _fc_int, PM_OBJ
    PMEND
qc_range:
    PMNEW pm_range
    PMFIELD "height", _fc_height, PM_OBJ
    PMEND
qc_offset:
    PMNEW pm_offset
    PMFIELD "x", _fc_int, PM_OBJ
    PMFIELD "y", _fc_int, PM_OBJ2
    PMFIELD "z", _fc_int, PM_OBJ3
    PMEND
qc_cuboid:
    PMNEW pm_cuboid
    PMFIELD "xz_size", _fc_int, PM_OBJ
    PMFIELD "y_size", _fc_int, PM_OBJ2
    JOPT x20, "include_edges"
    bl jn_true
    str w0, [x21, #PM_A]
    JOPT x20, "include_interior"
    bl jn_true
    str w0, [x21, #PM_B]
    PMEND
; jn_true(JN* or NULL) -> w0: 0 only for false
jn_true:
    cbz x0, 1f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_FALSE
    cset w0, ne
    ret
1:  mov w0, #1
    ret
qc_rarity:                          ; 1 / chance, in f32
    PMNEW pm_chance
    JGET x20, "chance", _jd_i32
    scvtf s0, w0
    fmov s1, #1.0
    fdiv s0, s1, s0
    str s0, [x21, #PM_A]
    PMEND
qc_chance:
    PMNEW pm_chance
    JGET x20, "chance", _jd_f32
    str s0, [x21, #PM_A]
    PMEND
qc_fixed:
    ENTER
    mov x19, x0
    mov x0, x1
    CSTR x1, "positions"
    bl _jd_need
    mov x20, x0
    ldr w9, [x20, #JN_COUNT]
    mov w10, #12
    mul w9, w9, w10
    add w1, w9, #PM_SIZE
    mov x0, x19
    ADR x2, pm_fixed
    bl _dk_obj
    mov x21, x0
    ldr w9, [x20, #JN_COUNT]
    str w9, [x21, #PM_A]
    add x22, x21, #PM_SIZE
    ldr x20, [x20, #JN_CHILD]
1:  cbz x20, 2f
    mov x0, x20
    mov x1, x22
    bl _dk_vec
    add x22, x22, #12
    ldr x20, [x20, #JN_NEXT]
    b 1b
2:  PMEND
qc_oneof:
    ADR x2, pm_oneof
    ADR x3, _dk_modifier
    CSTR x4, "placements"
    b _dk_oblist

; ---------------------------------------------------------------------------------------------------
; Placed and configured features from JSON
; ---------------------------------------------------------------------------------------------------

; _fc_placed(DD*, JN* name, {feature, placement} or NULL) -> PF* or NULL
FN _fc_placed
    cbnz x1, 1f
    mov x0, #0
    ret
1:  ENTER 128
    mov x19, x0
    mov x20, x1
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_STR
    b.eq 5f
    mov x0, x20
    CSTR x1, "placement"
    bl _jd_get
    mov x22, x0
    mov w23, #0
    cbz x22, 2f
    ldr w23, [x22, #JN_COUNT]
2:  add w1, w23, #PF_MODS/8
    lsl w1, w1, #3
    mov x0, x19
    bl _fc_alloc
    mov x21, x0
    str w23, [x21, #PF_NMODS]
    JARG x19, x20, "feature"
    bl _fc_feature
    str x0, [x21, #PF_CF]
    cbz x22, 4f
    add x23, x21, #PF_MODS
    ldr x22, [x22, #JN_CHILD]
3:  cbz x22, 4f
    mov x0, x19
    mov x1, x22
    bl _dk_modifier
    str x0, [x23], #8
    ldr x22, [x22, #JN_NEXT]
    b 3b
4:  mov x0, x21
    LEAVE
5:  ; by name
    mov x0, x20
    mov x1, sp
    mov w2, #128
    bl _jd_id
    mov x0, x19
    mov x1, sp
    bl _fc_find_placed
    cbz x0, Lnofeat
    LEAVE
Lnofeat:
    mov x0, sp
    bl _rt_log
    CSTR x0, "decoration: a feature is missing from the data pack"
    b _rt_panic

; _fc_find_placed(DD*, cstr name) -> PF* or 0
FN _fc_find_placed
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x0, "minecraft:worldgen/placed_feature"
    bl _reg_find
    tbnz w0, #31, 8f
    cmp w0, #MAXREG
    b.hs 8f
    ldr x9, [x19, #DD_PLACED]
    add x21, x9, w0, uxtw #3
    ldr x0, [x21]
    cbnz x0, 9f
    CSTR x0, "placed_feature"
    mov x1, x20
    bl _jd_file_opt
    cbz x0, 9f
    mov x22, x0
    mov x1, x0
    mov x0, x19
    bl _fc_placed
    str x0, [x21]
    mov x23, x0
    mov x0, x20
    bl _strlen
    add x24, x0, #1
    mov x0, x19
    mov x1, x24
    bl _fc_alloc
    str x0, [x23, #PF_NAME]
    mov x1, x20
    mov x2, x24
    bl _memcpy
    mov x0, x22
    bl _free
    mov x0, x23
    b 9f
8:  mov x0, #0
9:  LEAVE

; _fc_feature(DD*, JN* name or object) -> CF*
FN _fc_feature
    ENTER 128
    mov x19, x0
    mov x20, x1
    cbz x1, Lnofeat
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_STR
    b.eq 5f
    mov x0, x19
    mov x1, #CF_SIZE
    bl _fc_alloc
    mov x21, x0
    mov x0, x20
    CSTR x1, "type"
    bl _jd_need
    mov x1, sp
    mov w2, #128
    bl _jd_id
    ; the registered types: every object file adds to the section
    adrp x22, section$start$__DATA$__featreg@PAGE
    add x22, x22, section$start$__DATA$__featreg@PAGEOFF
    adrp x23, section$end$__DATA$__featreg@PAGE
    add x23, x23, section$end$__DATA$__featreg@PAGEOFF
1:  cmp x22, x23
    b.hs 3f
    ldr x0, [x22, #FR_NAME]
    mov x1, sp
    bl _strcmp
    cbz w0, 2f
    add x22, x22, #FR_SIZE
    b 1b
2:  ldp x16, x9, [x22, #FR_COMPILE]
    str x9, [x21, #CF_PLACE]
    ldr x9, [x22, #FR_NAME]
    str x9, [x21, #CF_NAME]
    mov x0, x19
    mov x1, x20
    blr x16
    str x0, [x21, #CF_CFG]
    mov x0, x21
    LEAVE
3:  ; not ported: it keeps its place and does nothing
    ADR x9, cf_nothing
    str x9, [x21, #CF_PLACE]
    mov x0, sp
    bl cf_report
    mov x0, x21
    LEAVE
5:  mov x0, x20
    mov x1, sp
    mov w2, #128
    bl _jd_id
    mov x0, x19
    mov x1, sp
    bl _fc_find_feature
    cbz x0, Lnofeat
    LEAVE
cf_nothing:
    mov w0, #0
    ret
cf_noop:                                ; feature_graph.rs: NoOp counts as placed
    mov w0, #1
    ret

; cf_report(cstr type): logs a type that nobody has registered, once
.zerofill __DATA,__bss,_dc_missing,4096,3   ; names of 64 bytes, for tests
.globl _dc_missing
cf_report:
    ENTER
    mov x19, x0
    ADR x20, _dc_missing
    mov w21, #63
1:  ldrb w9, [x20]
    cbz w9, 2f
    mov x0, x20
    mov x1, x19
    bl _strcmp
    cbz w0, 9f
    add x20, x20, #64
    subs w21, w21, #1
    b.ne 1b
    b 9f
2:  mov x0, x20
    mov x1, x19
    mov x2, #64
    bl _strlcpy
    CSTR x0, "decoration: this feature type is not ported and places nothing:"
    bl _rt_log
    mov x0, x19
    bl _rt_log
    CSTR x0, "\n"
    bl _rt_log
9:  LEAVE

; _fc_find_feature(DD*, cstr name) -> CF* or 0
FN _fc_find_feature
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x0, "minecraft:worldgen/feature"
    bl _reg_find
    tbnz w0, #31, 8f
    cmp w0, #MAXREG
    b.hs 8f
    ldr x9, [x19, #DD_FEATS]
    add x21, x9, w0, uxtw #3
    ldr x0, [x21]
    cbnz x0, 9f
    CSTR x0, "feature"
    mov x1, x20
    bl _jd_file_opt
    cbz x0, 9f
    mov x22, x0
    mov x1, x0
    mov x0, x19
    bl _fc_feature
    str x0, [x21]
    mov x23, x0
    mov x0, x22
    bl _free
    mov x0, x23
    b 9f
8:  mov x0, #0
9:  LEAVE

; ---------------------------------------------------------------------------------------------------
; Selectors (feature_graph.rs)
; ---------------------------------------------------------------------------------------------------
FEATURE "no_op", fc_noop, cf_noop
FEATURE "sequence", fc_sequence, fp_sequence
FEATURE "overlay", fc_overlay, fp_overlay
FEATURE "simple_random_selector", fc_simple, fp_simple
FEATURE "random_boolean_selector", fc_boolean, fp_boolean
FEATURE "random_selector", fc_random, fp_random
FEATURE "weighted_random_selector", fc_weighted, fp_weighted

fc_noop:
    mov x1, #16
    b _fc_alloc
fc_sequence:
fc_overlay:
fc_simple:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    CSTR x1, "features"
    bl _jd_need
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_ARR
    b.eq 1f
    mov x20, x0                     ; one feature without the list around it (nylium_bonemeal)
    mov x0, x19
    mov w1, #24                    ; count at +8, PF* from +16
    ADR x2, cf_nothing
    bl _dk_obj
    mov x21, x0
    mov w9, #1
    str w9, [x21, #8]
    mov x0, x19
    mov x1, x20
    bl _fc_placed
    str x0, [x21, #16]
    mov x0, x21
    LEAVE
1:  mov x0, x19
    mov x1, x20
    ADR x2, cf_nothing
    ADR x3, _fc_placed
    CSTR x4, "features"
    bl _dk_oblist
    LEAVE
; lists: count at +8, PF* from +16
; sequence: stops with the first that places nothing. overlay: all, 1 if any placed
fp_sequence:
    mov w7, #1
    b 1f
fp_overlay:
    mov w7, #0
1:  ENTER
    mov x19, x0
    mov x20, x1
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w7
    ldr w26, [x2, #8]
    add x21, x2, #16
    mov w27, w7
2:  cbz w26, 3f
    sub w26, w26, #1
    mov x0, x19
    mov x1, x20
    ldr x2, [x21], #8
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl _fe_place
    cbz w25, 4f
    cbnz w0, 2b
    LEAVE
4:  orr w27, w27, w0
    b 2b
3:  mov w0, w27
    LEAVE
fp_simple:
    mov x17, x30
    mov x16, x0
    mov x8, x1
    mov x0, x1
    ldr w1, [x2, #8]
    bl _dk_bound
    add x2, x2, #16
    ldr x2, [x2, w0, uxtw #3]
    mov x0, x16
    mov x1, x8
    mov x30, x17
    b _fe_place
fc_boolean:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x1, #16
    bl _fc_alloc
    mov x21, x0
    PMFIELD "feature_false", _fc_placed, 0
    PMFIELD "feature_true", _fc_placed, 8
    PMEND
fp_boolean:
    XRN x12, x1
    lsr x12, x12, #63
    ldr x2, [x2, x12, lsl #3]
    b _fe_place
; random_selector: count, default, then {f32 chance, PF*} from +16
fc_random:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "features"
    bl _jd_need
    mov x22, x0
    ldr w9, [x22, #JN_COUNT]
    add w1, w9, #1
    lsl w1, w1, #4
    mov x0, x19
    bl _fc_alloc
    mov x21, x0
    ldr w9, [x22, #JN_COUNT]
    str w9, [x21]
    PMFIELD "default", _fc_placed, 8
    add x23, x21, #16
    ldr x22, [x22, #JN_CHILD]
1:  cbz x22, 2f
    JGET x22, "chance", _jd_f32
    str s0, [x23]
    JARG x19, x22, "feature"
    bl _fc_placed
    str x0, [x23, #8]
    add x23, x23, #16
    ldr x22, [x22, #JN_NEXT]
    b 1b
2:  PMEND
fp_random:
    ldr w6, [x2]
    add x7, x2, #16
1:  cbz w6, 2f
    sub w6, w6, #1
    XRN x12, x1
    lsr x12, x12, #40
    ucvtf s0, w12, #24
    ldr s1, [x7]
    ldr x8, [x7, #8]
    add x7, x7, #16
    fcmp s0, s1
    b.pl 1b
    mov x2, x8
    b _fe_place
2:  ldr x2, [x2, #8]
    b _fe_place
fc_weighted:
    ENTER
    mov x19, x0
    JARG x19, x1, "features"
    ADR x2, cf_nothing
    ADR x3, _fc_placed
    mov w4, #0
    bl _dk_wlist
    LEAVE
fp_weighted:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _dk_wpick
    ldp x29, x30, [sp], #16
    ldr x2, [x9, #8]
    b _fe_place

; ---------------------------------------------------------------------------------------------------
; One world: the features of every biome and their order
; ---------------------------------------------------------------------------------------------------

; Work area of the sort, all from calloc and gone afterwards
.set SW_NB, 0           ; u32 biomes
.set SW_NF, 4           ; u32 features met so far
.set SW_STEPS, 8        ; u32
.set SW_NN, 12          ; u32 nodes
.set SW_BIOME, 16       ; u32[256] biome ids in order
.set SW_FEAT, 1040      ; PF*[MAXREG] by index
.set SW_LISTS, 9232     ; u16*[256*MAXSTEP]: per biome and step {count, indices...}
.set MAXSTEP, 16
.set SW_NODE, SW_LISTS + 256*MAXSTEP*8  ; u16[MAXSTEP*MAXREG]: node number + 1 by step*MAXREG + index
.set SW_KEY, SW_NODE + MAXSTEP*MAXREG*2 ; u16[4096]: that key by node
.set SW_SIZE, SW_KEY + 8192

; _dc_make(WG*): compiles the decoration of a world into WG_DECO
FN _dc_make
    ENTER
    mov x20, x0
    mov x0, #1
    mov x1, #DD_SIZE
    bl _wa_calloc
    cbz x0, Loom
    mov x19, x0
    str x20, [x19, #DD_WG]
    bl _dk_tables
    mov x0, x19
    bl _dc_makesurv
.macro STATEOF name, at
    CSTR x0, "minecraft:\name"
    bl _st_find
    str w0, [x19, #\at]
.endm
    STATEOF "cave_air", DD_CAVE
    STATEOF "snow", DD_SNOW
    STATEOF "bedrock", DD_BEDROCK
    mov x0, x19
    mov x1, #MAXREG*8
    bl _fc_alloc
    str x0, [x19, #DD_PLACED]
    mov x0, x19
    mov x1, #MAXREG*8
    bl _fc_alloc
    str x0, [x19, #DD_FEATS]
    mov x0, x19
    bl dk_noises
    mov x0, #1
    MOV32 x1, SW_SIZE
    bl _calloc
    cbz x0, Loom
    mov x21, x0
    mov x0, x19
    mov x1, x21
    bl dk_biomes
    mov x0, x19
    mov x1, x21
    bl dk_lists
    mov x0, x19
    mov x1, x21
    bl dk_sort
    ; free the lists
    add x22, x21, #SW_LISTS & 0xfff
    add x22, x22, #SW_LISTS & 0xfff000
    mov w23, #256*MAXSTEP
1:  ldr x0, [x22], #8
    bl _free
    subs w23, w23, #1
    b.ne 1b
    mov x0, x21
    bl _free
    str x19, [x20, #WG_DECO]
    LEAVE
Loom:
    CSTR x0, "decoration: out of memory"
    b _rt_panic

; dk_noises(DD*): DD_TEMP
dk_noises:
    ENTER GR_SIZE
    mov x19, x0
    mov x1, #TN_SIZE
    bl _fc_alloc
    str x0, [x19, #DD_TEMP]
    mov x20, x0
    mov w21, #0
1:  ; seeds: 3456 for the first three together, 2345, 1234
    mov w1, #3456
    cbz w21, 2f
    mov w1, #2345
    cmp w21, #3
    b.eq 2f
    b.lo 3f
    mov w1, #1234
2:  mov x0, sp
    mov w2, #1
    bl _gr_seed
3:  mov x0, x20
    mov x1, sp
    movi d0, #0
    bl _pn_init
    add x20, x20, #PN_SIZE
    add w21, w21, #1
    cmp w21, #5
    b.ne 1b
    LEAVE

; dk_biomes(DD*, SW*): the possible biomes in the order the generator meets them
dk_biomes:
    ENTER 48
    mov x19, x0
    mov x20, x1
    ldr x9, [x19, #DD_WG]
    ldr w9, [x9, #WG_DIM]
    cmp w9, #2
    b.eq 5f
    CSTR x0, "reports/biome_parameters/overworld"
    CSTR x1, "reports/biome_parameters/nether"
    cmp w9, #0
    csel x0, x0, x1, eq
    add x1, sp, #0
    bl _json_file
    cbz x0, 9f
    ldr x1, [sp]
    bl _jd_parse
    mov x21, x0
    CSTR x1, "biomes"
    bl _jd_need
    ldr x22, [x0, #JN_CHILD]
    mov x23, #0                     ; the text of the last one: neighbours in the table often agree
    mov w24, #0
1:  cbz x22, 4f
    mov x0, x22
    CSTR x1, "biome"
    bl _jd_need
    ldr w9, [x0, #JN_LEN]
    ldr x10, [x0, #JN_PTR]
    cmp w9, w24
    b.ne 2f
    mov x25, x10
    mov x0, x10
    mov x1, x23
    mov x2, x9
    bl _memcmp
    cbz w0, 3f
    mov x10, x25
    mov w9, w24
2:  mov x23, x10
    mov w24, w9
    cmp w9, #40
    b.hs 9f
    add x0, sp, #0
    mov x1, x10
    mov x2, x9
    strb wzr, [x0, x9]
    bl _memcpy
    add x0, sp, #0
    bl _biome_find
    mov x1, x20
    bl dk_addbiome
3:  ldr x22, [x22, #JN_NEXT]
    b 1b
4:  mov x0, x21
    bl _free
    LEAVE
5:  ADR x21, Lendnames
6:  ldr x0, [x21], #8
    cbz x0, 7f
    bl _biome_find
    mov x1, x20
    bl dk_addbiome
    b 6b
7:  LEAVE
9:  CSTR x0, "decoration: bad biome table"
    b _rt_panic
; dk_addbiome(w0 id, SW*): appends it unless it is there. Leaf.
dk_addbiome:
    cmp w0, #256
    b.hs 9b
    ldr w9, [x1, #SW_NB]
    add x10, x1, #SW_BIOME
    mov w11, #0
1:  cmp w11, w9
    b.eq 2f
    ldr w12, [x10, w11, uxtw #2]
    cmp w12, w0
    b.eq 3f
    add w11, w11, #1
    b 1b
2:  str w0, [x10, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x1, #SW_NB]
3:  ret
    .section __DATA,__const
    .p2align 3
Lendnames:
    .quad Len0, Len1, Len2, Len3, Len4, 0
.section __TEXT,__cstring,cstring_literals
Len0: .asciz "minecraft:the_end"
Len1: .asciz "minecraft:end_highlands"
Len2: .asciz "minecraft:end_midlands"
Len3: .asciz "minecraft:small_end_islands"
Len4: .asciz "minecraft:end_barrens"
    .text

; dk_lists(DD*, SW*): reads the feature lists of the biomes, compiles each feature and numbers it when it comes first
dk_lists:
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov w21, #0
1:  ldr w9, [x20, #SW_NB]
    cmp w21, w9
    b.hs 9f
    add x9, x20, #SW_BIOME
    ldr w22, [x9, w21, uxtw #2]     ; biome id
    CSTR x0, "minecraft:worldgen/biome"
    mov w1, w22
    bl _reg_name
    cbz x0, 8f
    mov x1, x0
    CSTR x0, "biome"
    bl _jd_file
    str x0, [sp, #64]
    CSTR x1, "features"
    bl _jd_get
    cbz x0, 7f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_ARR
    b.ne 8f
    ldr w9, [x0, #JN_COUNT]
    cmp w9, #MAXSTEP
    b.hi 8f
    ldr w10, [x20, #SW_STEPS]
    cmp w9, w10
    csel w10, w9, w10, hi
    str w10, [x20, #SW_STEPS]
    ldr x23, [x0, #JN_CHILD]
    mov w24, #0                     ; step
2:  cbz x23, 7f
    ldrb w9, [x23, #JN_TYPE]
    cmp w9, #JT_ARR                 ; vanilla's biomes have lists of names here
    b.ne 8f
    ldr w9, [x23, #JN_COUNT]
    add w0, w9, #1
    lsl w0, w0, #1
    bl _malloc
    cbz x0, Loom
    mov x25, x0
    ldr w9, [x23, #JN_COUNT]
    strh w9, [x25], #2
    add w9, w24, w21, lsl #4        ; MAXSTEP
    add x10, x20, #SW_LISTS & 0xfff
    add x10, x10, #SW_LISTS & 0xfff000
    str x0, [x10, w9, uxtw #3]
    ldr x26, [x23, #JN_CHILD]
3:  cbz x26, 6f
    mov x0, x19
    mov x1, x26
    bl _fc_placed
    ; the biome lists it
    lsr w9, w22, #6
    add x10, x0, #PF_BIOMES
    ldr x11, [x10, w9, uxtw #3]
    mov x12, #1
    lsl x12, x12, x22
    orr x11, x11, x12
    str x11, [x10, w9, uxtw #3]
    ldr w9, [x0, #PF_INDEX]         ; its number + 1
    cbnz w9, 4f
    ldr w9, [x20, #SW_NF]
    add x10, x20, #SW_FEAT
    str x0, [x10, w9, uxtw #3]
    add w9, w9, #1
    cmp w9, #MAXREG
    b.hs 8f
    str w9, [x20, #SW_NF]
    str w9, [x0, #PF_INDEX]
4:  sub w9, w9, #1
    strh w9, [x25], #2
    ldr x26, [x26, #JN_NEXT]
    b 3b
6:  add w24, w24, #1
    ldr x23, [x23, #JN_NEXT]
    b 2b
7:  ldr x0, [sp, #64]
    bl _free
    add w21, w21, #1
    b 1b
9:  LEAVE
8:  CSTR x0, "decoration: bad feature list in a biome"
    b _rt_panic

; dk_sort(DD*, SW*): build_features_per_step. Every node is a pair (step, feature); each one precedes the next one of
; the same biome. The result is the reverse of the order in which a depth-first search finishes the nodes.
dk_sort:
    ENTER 32
    mov x19, x0
    mov x20, x1
    MOV32 x9, SW_NODE
    add x21, x20, x9                ; node numbers by key
    MOV32 x9, SW_KEY
    add x22, x20, x9
    ; which nodes are there
    mov w23, #0                     ; biome
1:  ldr w9, [x20, #SW_NB]
    cmp w23, w9
    b.hs 4f
    mov w24, #0
2:  mov w1, w23
    mov w2, w24
    bl sw_list
    cbz w0, 3f
21: ldrh w9, [x1], #2
    add w9, w9, w24, lsl #10        ; MAXREG
    mov w10, #1
    strh w10, [x21, w9, uxtw #1]
    subs w0, w0, #1
    b.ne 21b
3:  add w24, w24, #1
    cmp w24, #MAXSTEP
    b.ne 2b
    add w23, w23, #1
    b 1b
4:  ; number them in the order of their keys
    mov w9, #0
    mov w10, #0
5:  ldrh w11, [x21, w9, uxtw #1]
    cbz w11, 6f
    cmp w10, #4096
    b.hs 99f
    strh w9, [x22, w10, uxtw #1]
    add w10, w10, #1
    strh w10, [x21, w9, uxtw #1]
6:  add w9, w9, #1
    cmp w9, #MAXSTEP*MAXREG
    b.ne 5b
    str w10, [x20, #SW_NN]
    ; edges as a bit matrix, then the colours, the finish order and the stack
    add w9, w10, #63
    lsr w25, w9, #6                 ; words per row
    mul w9, w25, w10
    lsl x26, x9, #3                 ; bytes of the matrix
    str x26, [sp, #8]
    MOV32 x9, 4096*4 + 65536*4
    add x0, x26, x9
    mov x1, #1
    bl _calloc
    cbz x0, Loom
    str x0, [sp]
    mov x26, x0
    mov w23, #0
7:  ldr w9, [x20, #SW_NB]
    cmp w23, w9
    b.hs 11f
    mov w24, #0
    mov w27, #0                     ; node before, + 1
8:  mov w1, w23
    mov w2, w24
    bl sw_list
    cbz w0, 10f
9:  ldrh w9, [x1], #2
    add w9, w9, w24, lsl #10
    ldrh w9, [x21, w9, uxtw #1]     ; node + 1
    cbz w27, 91f
    sub w10, w27, #1
    mul w10, w10, w25
    sub w11, w9, #1
    add w10, w10, w11, lsr #6
    ldr x12, [x26, w10, uxtw #3]
    mov x13, #1
    lsl x13, x13, x11
    orr x12, x12, x13
    str x12, [x26, w10, uxtw #3]
91: mov w27, w9
    subs w0, w0, #1
    b.ne 9b
10: add w24, w24, #1
    cmp w24, #MAXSTEP
    b.ne 8b
    add w23, w23, #1
    b 7b
11: ; the search
    ldr x9, [sp, #8]
    add x27, x26, x9                ; u8 colours[4096], u16 order[4096] behind them
    add x28, x27, #0x4000           ; stack of u32: node, bit 31 = finish
    ldr w8, [x20, #SW_NN]
    add x7, x27, #0x1000            ; order
    mov w6, #0                      ; finished
    mov w5, #0                      ; root
12: cmp w5, w8
    b.eq 20f
    mov x4, x28
    str w5, [x4], #4
13: cmp x4, x28
    b.eq 19f
    ldr w3, [x4, #-4]!
    tbz w3, #31, 14f
    and w3, w3, #0x7fffffff
    mov w9, #2
    strb w9, [x27, w3, uxtw]
    strh w3, [x7, w6, uxtw #1]
    add w6, w6, #1
    b 13b
14: ldrb w9, [x27, w3, uxtw]
    cmp w9, #2
    b.eq 13b
    cmp w9, #1
    b.eq 98f
    mov w9, #1
    strb w9, [x27, w3, uxtw]
    orr w9, w3, #0x80000000
    str w9, [x4], #4
    ; its successors, the highest first
    mul w9, w3, w25
    add x10, x26, w9, uxtw #3
    mov w11, w25
15: cbz w11, 13b
    sub w11, w11, #1
    ldr x12, [x10, w11, uxtw #3]
16: cbz x12, 15b
    clz x13, x12
    mov w14, #63
    sub w13, w14, w13
    mov x14, #1
    lsl x14, x14, x13
    bic x12, x12, x14
    add w13, w13, w11, lsl #6
    str w13, [x4], #4
    b 16b
19: add w5, w5, #1
    b 12b
20: ; per step: count, then the list in reverse order of finishing
    str x7, [sp, #16]
    str w6, [sp, #24]
    ldr w24, [x20, #SW_STEPS]
    str w24, [x19, #DD_NSTEPS]
    mov x0, x19
    lsl x1, x24, #4                 ; DS_SIZE
    bl _fc_alloc
    str x0, [x19, #DD_STEPS]
    mov x23, x0
    ldr x7, [sp, #16]
    ldr w6, [sp, #24]
    mov w9, #0
    mov w5, #0                      ; longest step
22: cmp w9, w6
    b.eq 23f
    ldrh w10, [x7, w9, uxtw #1]
    ldrh w10, [x22, w10, uxtw #1]   ; key
    lsr w10, w10, #10
    add x10, x23, w10, uxtw #4
    ldr w11, [x10]
    add w11, w11, #1
    str w11, [x10]
    cmp w11, w5
    csel w5, w11, w5, hi
    add w9, w9, #1
    b 22b
23: add w5, w5, #63
    lsr w5, w5, #6
    str w5, [x19, #DD_BWORDS]
    mov w24, #0
24: ldr w9, [x19, #DD_NSTEPS]
    cmp w24, w9
    b.eq 25f
    add x28, x23, w24, uxtw #4
    ldr w1, [x28]
    str wzr, [x28]
    add w1, w1, #1
    lsl x1, x1, #3
    mov x0, x19
    bl _fc_alloc
    str x0, [x28, #DS_LIST]
    add w24, w24, #1
    b 24b
25: ; fill the lists; the node number table now gives the place in the step
    ldr x7, [sp, #16]
    ldr w6, [sp, #24]
26: cbz w6, 27f
    sub w6, w6, #1
    ldrh w10, [x7, w6, uxtw #1]
    ldrh w10, [x22, w10, uxtw #1]
    lsr w11, w10, #10
    and w12, w10, #MAXREG-1
    add x13, x20, #SW_FEAT
    ldr x12, [x13, w12, uxtw #3]    ; PF*
    add x11, x23, w11, uxtw #4
    ldr w13, [x11]
    ldr x14, [x11, #DS_LIST]
    str x12, [x14, w13, uxtw #3]
    strh w13, [x21, w10, uxtw #1]
    add w13, w13, #1
    str w13, [x11]
    b 26b
27: ; the features of each biome as bits
    ldr w9, [x19, #DD_NBIOMES]
    ldp w10, w11, [x19, #DD_NSTATES]    ; steps in w11
    ldr w12, [x19, #DD_BWORDS]
    mul w9, w9, w11
    mul w9, w9, w12
    lsl x1, x9, #3
    mov x0, x19
    bl _fc_alloc
    str x0, [x19, #DD_BMASK]
    mov w23, #0
28: ldr w9, [x20, #SW_NB]
    cmp w23, w9
    b.eq 31f
    mov w24, #0
29: mov w1, w23
    mov w2, w24
    bl sw_list
    cbz w0, 30f
    add x9, x20, #SW_BIOME
    ldr w9, [x9, w23, uxtw #2]
    ldr w10, [x19, #DD_NSTEPS]
    madd w9, w9, w10, w24
    ldr w10, [x19, #DD_BWORDS]
    mul w9, w9, w10
    ldr x10, [x19, #DD_BMASK]
    add x10, x10, w9, uxtw #3
32: ldrh w9, [x1], #2
    add w9, w9, w24, lsl #10
    ldrh w9, [x21, w9, uxtw #1]
    lsr w11, w9, #6
    ldr x12, [x10, w11, uxtw #3]
    mov x13, #1
    lsl x13, x13, x9
    orr x12, x12, x13
    str x12, [x10, w11, uxtw #3]
    subs w0, w0, #1
    b.ne 32b
30: add w24, w24, #1
    cmp w24, #MAXSTEP
    b.ne 29b
    add w23, w23, #1
    b 28b
31: ldr x0, [sp]
    bl _free
    LEAVE
98: CSTR x0, "decoration: the biomes contradict each other in the order of features"
    b _rt_panic
99: CSTR x0, "decoration: too many features"
    b _rt_panic
; sw_list(x20 SW*, w1 biome number, w2 step) -> w0 count, x1 u16 indices. Leaf, uses x9.
sw_list:
    add w2, w2, w1, lsl #4
    add x9, x20, #SW_LISTS & 0xfff
    add x9, x9, #SW_LISTS & 0xfff000
    ldr x1, [x9, w2, uxtw #3]
    mov w0, #0
    cbz x1, 1f
    ldrh w0, [x1], #2
1:  ret

; ---------------------------------------------------------------------------------------------------
; One worker, one chunk
; ---------------------------------------------------------------------------------------------------

; _dc_new(WT*) -> DW*
FN _dc_new
    ENTER
    mov x20, x0
    mov x0, #1
    mov x1, #DW_SIZE
    bl _wa_calloc
    cbz x0, Loom
    mov x19, x0
    ldr x9, [x20, #WT_WG]
    stp x20, x9, [x19]              ; DW_WT, DW_WG
    ldr x10, [x9, #WG_DECO]
    ldr x11, [x10, #DD_SF]
    stp x10, x11, [x19, #DW_DD]
    ldp w11, w12, [x9, #WG_DMINY]
    add w12, w12, w11
    stp w11, w12, [x19, #DW_MINY]
    ldr w11, [x10, #DD_CAVE]
    ldr w12, [x10, #DD_AIR]
    stp w11, w12, [x19, #DW_CAVE]
    MOV32 x0, TMP_BYTES
    bl _wa_malloc
    cbz x0, Loom
    MOV32 x9, TMP_BYTES
    add x9, x0, x9
    str x0, [x19, #DW_TMP]
    stp x0, x9, [x19, #DW_TMPTOP]
    mov x0, x19
    bl _dc_newsurv
    mov x0, x19
    LEAVE

; _dc_begin(DW*, w1 cx, w2 cz, x3 PC*[9]): makes the nine chunks the world that _dc_get and the others see, and
; seeds the random streams. For _dc_chunk and tests.
FN _dc_begin
    ENTER GR_SIZE + PR_SIZE
    mov x19, x0
    mov w20, w1
    mov w21, w2
    stp w20, w21, [x19, #DW_CX]
    lsl w9, w20, #4
    lsl w10, w21, #4
    sub w9, w9, #16
    sub w10, w10, #16
    stp w9, w10, [x19, #DW_X0]
    add x9, x19, #DW_TAB
    mov w10, #9
1:  ldr x11, [x3], #8
    str x11, [x9], #8
    subs w10, w10, #1
    b.ne 1b
    str wzr, [x19, #DW_ERRS]
    str wzr, [x19, #DW_GEN]
    str xzr, [x19, #DW_FP]
    ldr x9, [x19, #DW_TMP]
    str x9, [x19, #DW_TMPTOP]
    ; the features' stream: WorldgenRandom(Xoroshiro(0)), then the decoration seed
    add x0, x19, #DW_RND
    mov x1, #0
    str xzr, [x0, #XR_G]
    str xzr, [x0, #XR_HASG]
    bl _xr_seed
    add x0, x19, #DW_RND
    ldr x9, [x19, #DW_WG]
    ldr x1, [x9, #WG_SEED]
    lsl w2, w20, #4
    lsl w3, w21, #4
    bl _wr_decoration_seed
    str x0, [x19, #DW_SEED]
    ; the level's own: worldgen_region_random at the chunk's corner
    mov x0, sp
    ldr x1, [x19, #DW_WG]
    add x1, x1, #WG_ROOT
    CSTR x2, "minecraft:worldgen_region_random"
    bl _pr_hash
    mov x0, sp
    add x1, sp, #GR_SIZE
    bl _gr_fork
    add x0, x19, #DW_LRND
    add x1, sp, #GR_SIZE
    lsl w2, w20, #4
    mov w3, #0
    lsl w4, w21, #4
    bl _pr_at
    LEAVE

; _dc_seed(DW*, w1 index, w2 step): set_feature_seed on DW_RND. For features, structures and tests.
FN _dc_seed
    ldr x9, [x0, #DW_SEED]
    add x9, x9, w1, sxtw
    mov w10, #10000
    smaddl x1, w2, w10, x9
    add x0, x0, #DW_RND
    b _wr_reseed

; _dc_run(DW*, PF*, w2 x, w3 y, w4 z) -> w0 1 or 0, w1 anything placed: a top-level feature, with the biome filter
; bound to it. 0 when _dc_fail stopped it.
FN _dc_run
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x1, [sp, #16]
    stp w2, w3, [sp, #24]
    str w4, [sp, #32]
    add x2, sp, #16
    ADR x1, 1f
    bl _dc_guard
    ldp x29, x30, [sp], #48
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x9, [x1]
    stp x9, x9, [sp, #16]           ; PL_PF, PL_TOP
    ldp w3, w4, [x1, #8]
    ldr w5, [x1, #16]
    add x1, x0, #DW_RND
    add x6, sp, #16
    mov w7, #0
    bl pl_next
    ldp x29, x30, [sp], #32
    ret

; _dc_chunk(DW*, w1 cx, w2 cz, x3 PC*[9]): decorates the chunk in the middle. Per step first the structures, then the
; features of all biomes that occur in the nine chunks, in the order of the sort (decorate_salted).
FN _dc_chunk
    ENTER 96
    mov x19, x0
    ldr x9, [x3, #4*8]
    ldr w9, [x9, #PC_FLAGS]
    tbnz w9, #0, 9f                 ; PCF_DECORATED
    str x3, [sp, #72]
    bl _dc_begin
    mov w9, #1
    str w9, [x19, #DW_GEN]
    ldr x20, [x19, #DW_DD]
    ; biomes that occur
    movi v0.2d, #0
    movi v1.2d, #0
    add x9, x19, #DW_TAB
    mov w10, #9
1:  ldr x11, [x9], #8
    ldp q2, q3, [x11, #PC_BIOSET]
    orr v0.16b, v0.16b, v2.16b
    orr v1.16b, v1.16b, v3.16b
    subs w10, w10, #1
    b.ne 1b
    stp q0, q1, [sp, #32]
    mov w21, #0                     ; step
2:  str w21, [x19, #DW_STEP]
    mov x0, x19
    ldp w1, w2, [x19, #DW_CX]
    mov w3, w21
    ldr x4, [sp, #72]
    GOT x16, _sg_place                 ; a direct call would stay with the weak stub below
    blr x16
    ldr w9, [x20, #DD_NSTEPS]
    cmp w21, w9
    b.hs 8f
    ; their features in this step
    ldr w22, [x20, #DD_BWORDS]
    cbz w22, 8f
    mov w23, #0                     ; word of the feature bits
3:  mov x24, #0
    mov w10, #0
4:  add x9, sp, #32
    ldr x11, [x9, w10, uxtw #3]
5:  cbz x11, 6f
    rbit x12, x11
    clz x12, x12
    sub x13, x11, #1
    and x11, x11, x13
    add w12, w12, w10, lsl #6       ; biome
    ldr w13, [x20, #DD_NSTEPS]
    madd w12, w12, w13, w21
    madd w12, w12, w22, w23
    ldr x13, [x20, #DD_BMASK]
    ldr x12, [x13, w12, uxtw #3]
    orr x24, x24, x12
    b 5b
6:  add w10, w10, #1
    cmp w10, #4
    b.ne 4b
    ldr x25, [x20, #DD_STEPS]
    add x25, x25, w21, uxtw #4
    ldr x25, [x25, #DS_LIST]
7:  cbz x24, 71f
    rbit x26, x24
    clz x26, x26
    sub x9, x24, #1
    and x24, x24, x9
    add w26, w26, w23, lsl #6       ; index
    mov x0, x19
    mov w1, w26
    mov w2, w21
    bl _dc_seed
    mov x0, x19
    ldr x1, [x25, w26, uxtw #3]
    ldp w2, w4, [x19, #DW_CX]
    lsl w2, w2, #4
    lsl w4, w4, #4
    ldr w3, [x19, #DW_MINY]
    and w3, w3, #~15
    bl _dc_run
    ldr w9, [x19, #DW_ERRS]
    cmp w0, #0
    cinc w9, w9, eq
    str w9, [x19, #DW_ERRS]
    ldr x9, [x19, #DW_NFEAT]
    add x9, x9, #1
    str x9, [x19, #DW_NFEAT]
    b 7b
71: add w23, w23, #1
    cmp w23, w22
    b.ne 3b
8:  add w21, w21, #1
    ldr w9, [x20, #DD_NSTEPS]
    cmp w21, w9
    b.lo 2b
    cmp w21, #11                    ; structures have eleven steps
    b.lo 2b
    ldr x9, [x19, #DW_TAB + 4*8]
    ldr w10, [x9, #PC_FLAGS]
    orr w10, w10, #PCF_DECORATED
    str w10, [x9, #PC_FLAGS]
    ldr x9, [x19, #DW_CHUNKS]
    add x9, x9, #1
    str x9, [x19, #DW_CHUNKS]
9:  LEAVE

; stands in for structure.s where that is not linked
.globl _sg_place
.weak_definition _sg_place
_sg_place:
    ret
.globl _sg_note
.weak_definition _sg_note
_sg_note:                                ; template.s, only for a list that sgplace.s asked for
    ret
.globl _sg_set
.weak_definition _sg_set
_sg_set:                                 ; template.s sets its blocks with it
    b _dc_set
