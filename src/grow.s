; Growth that places a feature of the world generator in the running level: saplings and azaleas (TreeGrower), huge
; mushrooms, nether fungi, moss, and what bone meal puts on grass and nylium. Fills TREE, FEATURE, TREECAN, BIOMEFLOWER
; and CORALS of _blk_fx.
; The features know proto chunks alone, so the layers around the place are copied into nine of them, the feature runs
; there as in world generation (decorate.s), and what it changed goes into the level with the flags features use. Memory
; is taken for the moment of growing only. Main thread.
; Ported from reference/horizon/crates/horizon-world/src: level/growth.rs, level/feature_world.rs, level/bonemeal.rs,
; worldgen/live.rs.
.include "treepriv.inc"
.include "structure.inc"
.set TAG_COMPOUND, 10                   ; nbt.s
.set NW_BUF, 0
.set NW_SIZE, 32
.set NV_SIZE, 48
.set SET_FEATURE, UPD_ALL|UPD_KNOWNSHAPE ; tree.rs: flags of its blocks (19)
.set SET_NONE, 260                      ; flags::UPDATE_NONE
.set SET_SAPLING, 818                   ; UPDATE_SKIP_ALL_SIDEEFFECTS | UPDATE_CLIENTS

; ---------------------------------------------------------------- TreeGrower (growth.rs GROWERS)
; A grower: name, trees, mega trees, trees with a flower near, the shortest (or 0). Lists: count, then name and weight
.macro GLIST label, args:vararg
    .section __DATA,__const
    .p2align 3
\label: .quad (9f - 8f) / 16
8:  GPAIRS \args
9:
.endm
.macro GPAIRS name, weight, more:vararg
    .section __TEXT,__cstring,cstring_literals
Lgn\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lgn\@, \weight
.ifnb \more
    GPAIRS \more
.endif
.endm
    .section __DATA,__const
    .p2align 3
gl_none: .quad 0
GLIST gl_oak, oak, 9, fancy_oak, 1
GLIST gl_oakb, oak_bees_005, 9, fancy_oak_bees_005, 1
GLIST gl_spruce, spruce, 1
GLIST gl_spruce2, mega_spruce, 1, mega_pine, 1
GLIST gl_mangrove, mangrove, 15, tall_mangrove, 85
GLIST gl_azalea, azalea_tree, 1
GLIST gl_birch, birch, 1
GLIST gl_birchb, birch_bees_005, 1
GLIST gl_jungle, jungle_tree_no_vine, 1
GLIST gl_jungle2, mega_jungle_tree, 1
GLIST gl_acacia, acacia, 1
GLIST gl_cherry, cherry, 1
GLIST gl_cherryb, cherry_bees_005, 1
GLIST gl_dark, dark_oak, 1
GLIST gl_pale, pale_oak_bonemeal, 1
GLIST gl_poplar, red_poplar, 1, orange_poplar, 1, yellow_poplar, 1
.set GW_NAME, 0
.set GW_TREES, 8
.set GW_MEGA, 16
.set GW_FLOWER, 24
.set GW_SIZE, 32
.macro GROWER name, trees, mega, flower
    .section __TEXT,__cstring,cstring_literals
Lgw\@: .asciz "\name"
    .section __DATA,__const
    .quad Lgw\@, \trees, \mega, \flower
.endm
    .section __DATA,__const
    .p2align 3
growers:
    GROWER oak, gl_oak, gl_none, gl_oakb
    GROWER spruce, gl_spruce, gl_spruce2, gl_none
    GROWER mangrove, gl_mangrove, gl_none, gl_none
    GROWER azalea, gl_azalea, gl_none, gl_none
    GROWER birch, gl_birch, gl_none, gl_birchb
    GROWER jungle, gl_jungle, gl_jungle2, gl_none
    GROWER acacia, gl_acacia, gl_none, gl_none
    GROWER cherry, gl_cherry, gl_none, gl_cherryb
    GROWER dark_oak, gl_none, gl_dark, gl_none
    GROWER pale_oak, gl_none, gl_pale, gl_none
    GROWER poplar, gl_poplar, gl_none, gl_none
    .quad 0
.set NGROW, 11
.set IX_AZALEA, 3

.set BIOMES, 256
.set FLOWERS, 7                         ; most a biome may have: two today
.zerofill __DATA,__bss,g_dw,8,3         ; DW* of the running world, 0 until something grows
.zerofill __DATA,__bss,g_wt,WT_SIZE,4   ; all the worker it needs: WT_WG
; {address, bytes} of what belongs to the level in place, ended by 0: another loaded level's takes its place while that
; one ticks (dimension.s). Every other variable here is the same for all levels, or lives only within one call
.section __DATA,__const
.p2align 3
.globl _grow_level
_grow_level:
    .quad g_dw, 8
    .quad g_wt, WT_SIZE
    .quad 0
.zerofill __DATA,__bss,g_base,NGROW*4,2 ; 1 + trunk base height of each grower's shortest tree, 0 = not read yet
.zerofill __DATA,__bss,g_shroom,2*8,3   ; feature name and 1 + foliage radius, of the last mushroom asked for
.zerofill __DATA,__bss,g_flowers,BIOMES*2*(FLOWERS+1),2 ; u16 per biome: 1 + how many (0 = not read yet), their ids
.zerofill __DATA,__bss,g_tcoral,4,2     ; tags
.zerofill __DATA,__bss,g_tflower,4,2
.text

; _grow_init(): fills the hooks. After the pack is open. Again is fine
FN _grow_init
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #4
    CSTR x1, "minecraft:produces_corals_from_bonemeal"
    bl _tag_find
    ADR x9, g_tcoral
    str w0, [x9]
    mov w0, #7
    CSTR x1, "minecraft:worldgen/feature#minecraft:can_spawn_from_bone_meal"
    bl _tag_find
    ADR x9, g_tflower
    str w0, [x9]
    ADR x9, _blk_fx
.macro FXSET n, f
    ADR x10, \f
    str x10, [x9, #8*FX_\n]
.endm
    FXSET TREE, g_tree
    FXSET FEATURE, _grow_feature
    FXSET TREECAN, g_treecan
    FXSET BIOMEFLOWER, g_flower
    FXSET CORALS, g_coral
    ldp x29, x30, [sp], #16
    ret

; _grow_leave(): the world is closed. What this module holds of it goes with the world's own memory (_wa_close)
FN _grow_leave
    ADR x9, g_dw
    str xzr, [x9]
    ret

; ---------------------------------------------------------------- one feature
; What is copied and how far a feature may see. A tree takes 32 layers below (mangrove roots, hanging things) and 64 above
.set PT_LVL, 0
.set PT_POS, 8              ; i32[3]
.set PT_LO, 20              ; i32 layers copied: first and one past the last, from the level's floor
.set PT_HI, 24
.set PT_KIND, 28            ; u32 1 a placed feature
.set PT_F, 32               ; PF* or CF*
.set PT_MEM, 40             ; the nine protos, then the list of changes
.set PT_DID, 48             ; u32
.set PT_NCH, 52             ; u32 changes
.set PT_TAB, 56             ; PC*[9]
.set PT_CH, 128             ; chunk*[9], 0 where nothing was copied
.set PT_NW, 208
.set PT_NV, 240
.set PT_SIZE, 288
.set MEM_PROTOS, 9*PC_SIZE
.set MEM_LIST, 0x200000     ; 8 bytes per change, more than nine chunks of 97 layers could need
.set MEM_ALL, MEM_PROTOS + MEM_LIST

; g_place(LVL*, w1 x, w2 y, w3 z, x4 PF* or CF*, w5 1 placed, w6 reach in blocks, w7 layers below, w8 above) -> w0 1
; placed. growth.rs place_live_feature. The level's random seeds the feature's stream; Horizon draws from the level's
; own, so the same chances come in another order.
g_place:
    ENTER PT_SIZE
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w6
    str x0, [sp, #PT_LVL]
    stp w1, w2, [sp, #PT_POS]
    str w3, [sp, #PT_POS+8]
    str x4, [sp, #PT_F]
    str w5, [sp, #PT_KIND]
    stp wzr, wzr, [sp, #PT_DID]
    ldp w9, w10, [x19, #LVL_MINY]
    sub w11, w21, w9
    sub w12, w11, w7
    cmp w12, #0
    csel w12, w12, wzr, gt
    add w13, w11, w8
    cmp w13, w10
    csel w13, w13, w10, lt
    stp w12, w13, [sp, #PT_LO]
    cmp w12, w13
    b.ge 99f
    mov x0, #0
    MOV32 x1, MEM_ALL
    mov w2, #3                      ; PROT_READ | PROT_WRITE
    mov w3, #0x1002                 ; MAP_PRIVATE | MAP_ANON: only touched pages get memory
    mov w4, #-1
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq 99f
    str x0, [sp, #PT_MEM]
    ; the nine: a copy where the feature can get to, elsewhere a finished chunk of air, which takes nothing
    mov w24, #0
1:  mov w9, #3
    udiv w10, w24, w9
    msub w11, w10, w9, w24
    asr w25, w20, #4
    asr w26, w22, #4
    add w25, w25, w11
    add w26, w26, w10
    sub w25, w25, #1
    sub w26, w26, #1
    ldr x27, [sp, #PT_MEM]
    MOV32 x9, PC_SIZE
    umaddl x27, w24, w9, x27
    add x9, sp, #PT_TAB
    str x27, [x9, w24, uxtw #3]
    add x9, sp, #PT_CH
    str xzr, [x9, w24, uxtw #3]
    stp w25, w26, [x27, #PC_X]
    ldp w9, w10, [x19, #LVL_MINY]
    stp w9, w10, [x27, #PC_MINY]
    mov w9, #PCF_FULL
    str w9, [x27, #PC_FLAGS]
.macro INREACH c, p                 ; the chunk's columns c*16..+15 against p-reach..p+reach
    lsl w9, \c, #4
    add w10, \p, w23
    cmp w10, w9
    b.lt 2f
    add w9, w9, #15
    sub w10, \p, w23
    cmp w10, w9
    b.gt 2f
.endm
    INREACH w25, w20
    INREACH w26, w22
    mov x0, x19
    mov w1, w25
    mov w2, w26
    bl _lvl_chunk
    cbz x0, 2f
    add x9, sp, #PT_CH
    str x0, [x9, w24, uxtw #3]
    str wzr, [x27, #PC_FLAGS]
    ldp w10, w11, [sp, #PT_LO]
    sub w2, w11, w10
    lsl w2, w2, #9
    lsl w10, w10, #9
    add x1, x0, #CH_BLOCKS
    add x1, x1, w10, uxtw
    add x0, x27, #PC_BLOCKS
    add x0, x0, w10, uxtw
    bl _memcpy
2:  add w24, w24, #1
    cmp w24, #9
    b.ne 1b
    ; the generator's state for one worker, made when it is needed first
    ADR x9, g_dw
    ldr x23, [x9]
    cbnz x23, 3f
    bl _gen_world
    cbz x0, 90f
    ldr x9, [x0, #WG_DECO]
    cbz x9, 90f
    ADR x9, g_wt
    str x0, [x9, #WT_WG]
    mov x0, x9
    bl _dc_new
    mov x23, x0
    ADR x9, g_dw
    str x23, [x9]
3:  ldr w9, [x19, #LVL_MINY]        ; the copy starts at the store's bottom, but ends for the feature where the
    ldp w10, w11, [x19, #LVL_DMINY] ; dimension does: a tree that does not fit does not grow
    add w10, w10, w11
    stp w9, w10, [x23, #DW_MINY]
    mov x0, x23
    asr w1, w20, #4
    asr w2, w22, #4
    add x3, sp, #PT_TAB
    bl _dc_begin
    add x0, x19, #LVL_RNG
    bl _lr_long
    mov x1, x0
    add x0, x23, #DW_RND
    bl _wr_reseed
    mov x0, x23
    ADR x1, g_run
    mov x2, sp
    bl _dc_guard
    cmp w0, #0
    csel w9, w1, wzr, ne
    str w9, [sp, #PT_DID]
    ; What changed, all of it before the first block goes into the level: neighbours react to those at once
    ldr x26, [sp, #PT_MEM]
    MOV32 x9, MEM_PROTOS
    add x26, x26, x9
    mov x27, x26
    mov w24, #0
4:  add x9, sp, #PT_CH
    ldr x10, [x9, w24, uxtw #3]
    cbz x10, 7f
    add x9, sp, #PT_TAB
    ldr x11, [x9, w24, uxtw #3]
    ldp w12, w13, [sp, #PT_LO]
    lsl w12, w12, #8                ; index of a block
    lsl w13, w13, #8
    add x14, x10, #CH_BLOCKS
    add x15, x11, #PC_BLOCKS
5:  add x9, x14, w12, uxtw #1
    ldp q0, q1, [x9]
    add x9, x15, w12, uxtw #1
    ldp q2, q3, [x9]
    cmeq v0.8h, v0.8h, v2.8h
    cmeq v1.8h, v1.8h, v3.8h
    and v0.16b, v0.16b, v1.16b
    uminv h0, v0.8h
    fmov w9, s0
    cbnz w9, 6f
    mov w16, #16
51: ldrh w9, [x14, w12, uxtw #1]
    ldrh w17, [x15, w12, uxtw #1]
    cmp w9, w17
    b.eq 52f
    bfi w12, w24, #20, #4           ; chunk << 20 | index, state
    stp w12, w17, [x27], #8
    and w12, w12, #0xfffff
52: add w12, w12, #1
    subs w16, w16, #1
    b.ne 51b
    b 61f
6:  add w12, w12, #16
61: cmp w12, w13
    b.lo 5b
7:  add w24, w24, #1
    cmp w24, #9
    b.ne 4b
    ; into the level. feature_world.rs set_block
8:  cmp x26, x27
    b.hs 9f
    ldp w9, w4, [x26], #8
    lsr w10, w9, #20
    add x11, sp, #PT_TAB
    ldr x11, [x11, w10, uxtw #3]
    ldp w1, w3, [x11, #PC_X]
    lsl w1, w1, #4
    lsl w3, w3, #4
    and w10, w9, #15
    add w1, w1, w10
    ubfx w10, w9, #4, #4
    add w3, w3, w10
    ubfx w2, w9, #8, #12
    ldr w10, [x19, #LVL_MINY]
    add w2, w2, w10
    mov w5, #SET_FEATURE
    mov x0, x19
    bl _lvl_set
    b 8b
9:  ; what goes with the blocks: bees in a nest, ticks of water
    mov w24, #0
10: add x9, sp, #PT_TAB
    ldr x25, [x9, w24, uxtw #3]
    ldr x26, [x25, #PC_BE]
11: cbz x26, 12f
    bl g_bedata
    mov x0, x26
    ldr x26, [x26, #PX_NEXT]
    bl _free
    b 11b
12: ldr x26, [x25, #PC_ENT]
13: cbz x26, 14f                    ; none of these adds an entity
    mov x0, x26
    ldr x26, [x26, #PX_NEXT]
    bl _free
    b 13b
14:
.irp what, B, F
    ldr x26, [x25, #PC_\what\()TICKS]
    ldr w27, [x25, #PC_N\what\()T]
15: cbz w27, 16f
    sub w27, w27, #1
    ldp w1, w2, [x26, #TICK_X]
    ldp w3, w4, [x26, #TICK_Z]
    ldp w5, w6, [x26, #TICK_DELAY]
    add x26, x26, #TICK_SIZE
.ifc \what, B
    mov w7, #0
.else
    mov w7, #1
.endif
    mov x0, x19
    bl _lvl_schedule_any
    b 15b
16: ldr x0, [x25, #PC_\what\()TICKS]
    bl _free
.endr
    add w24, w24, #1
    cmp w24, #9
    b.ne 10b
90: ldr x0, [sp, #PT_MEM]
    MOV32 x1, MEM_ALL
    bl _munmap
99: ldr w0, [sp, #PT_DID]
    LEAVE

; g_run(DW*, frame of g_place) -> w0: under _dc_guard
g_run:
    mov x9, x1
    ldp w3, w4, [x9, #PT_POS]
    ldr w5, [x9, #PT_POS+8]
    ldr x2, [x9, #PT_F]
    ldr w10, [x9, #PT_KIND]
    add x1, x0, #DW_RND
    cbz w10, 1f
    b _fe_place
1:  b _fe_feature

; g_bedata(x19 LVL*, x26 PX*, sp of g_place): the saved form into the block entity that is there now
; (level.load_block_entity)
g_bedata:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    add x21, sp, #32
    mov x0, x19
    ldp w1, w2, [x26, #PX_X]
    ldr w3, [x26, #PX_Z]
    bl _lvl_be
    mov x20, x0
    cbz x0, 9f
    add x0, x21, #PT_NW
    bl _nbtw_init
    add x0, x21, #PT_NW
    CSTR x1, ""
    bl _nbtw_begin
    add x0, x21, #PT_NW
    ldp x2, x1, [x26, #PX_LEN]
    bl _nbtw_raw                    ; its entries and the end
    add x0, x21, #PT_NV
    ldp x1, x2, [x21, #PT_NW+NW_BUF]
    bl _nbtr_root
    cbz w0, 8f
    mov x0, x20
    add x1, x21, #PT_NV
    bl _be_load
    mov x0, x20
    bl _lvl_be_changed
8:  add x0, x21, #PT_NW
    bl _nbtw_free
9:  ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; g_find(x0 cstr, w1 1 placed) -> x0 PF* or CF*, 0 when there is no such feature or no generator. What nobody has asked
; for is compiled now; jigsaw.s does the same on its threads under SG_LOCK
g_find:
    ENTER
    mov x19, x0
    mov w20, w1
    bl _gen_world
    cbz x0, 9f
    ldr x21, [x0, #WG_DECO]
    ldr x22, [x0, #WG_STRUCT]
    mov x0, #0
    cbz x21, 9f
    cbz x22, 1f
    add x0, x22, #SG_LOCK
    bl _pthread_mutex_lock
1:  mov x0, x21
    mov x1, x19
    cbz w20, 2f
    bl _fc_find_placed
    b 3f
2:  bl _fc_find_feature
3:  mov x23, x0
    cbz x22, 4f
    add x0, x22, #SG_LOCK
    bl _pthread_mutex_unlock
4:  mov x0, x23
9:  LEAVE

; _grow_feature(LVL*, w1 x, w2 y, w3 z, x4 cstr configured feature) -> w0 1 placed. FX_FEATURE. "minecraft:grass_bonemeal"
; is the one placed feature behaviour asks for (bonemeal.rs grass_bonemeal_effect), and stays at its place
FN _grow_feature
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov x23, x4
    mov x0, x4
    CSTR x1, "minecraft:grass_bonemeal"
    bl _strcmp
    cmp w0, #0
    cset w24, eq
    mov x0, x23
    mov w1, w24
    bl g_find
    cbz x0, 9f
    mov x4, x0
    mov w5, w24
    cmp w24, #0
    mov w9, #16
    csinc w6, w9, wzr, eq
    mov w9, #32
    mov w10, #4
    csel w7, w9, w10, eq
    mov w9, #64
    csel w8, w9, w10, eq
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl g_place
9:  LEAVE

; ---------------------------------------------------------------- trees

; g_grower(w0 state; x28 _bx) -> x0 grower or 0, w1 its number. An azalea names none (bonemeal.rs Kind::Azalea)
g_grower:
    ENTER
    BEH x9, w0
    ldr w9, [x9, #BH_FEATURE]
    ldr x19, [x28, #BX_BSTR]
    add x19, x19, x9
    ADR x20, growers
    mov w21, #0
    ldrb w9, [x19]
    cbnz w9, 1f
    mov w21, #IX_AZALEA
    add x20, x20, #IX_AZALEA*GW_SIZE
    b 2f
1:  ldr x0, [x20, #GW_NAME]
    cbz x0, 9f
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add x20, x20, #GW_SIZE
    add w21, w21, #1
    b 1b
2:  mov x0, x20
    mov w1, w21
9:  LEAVE

; g_weighted(x19 LVL*, x0 list) -> x0 cstr or 0: WeightedList.getRandom, no draw for an empty one
g_weighted:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x9, [x0], #8
    cbz x9, 8f
    str x0, [sp, #16]
    mov w1, #0
1:  ldr x10, [x0, #8]
    add w1, w1, w10
    add x0, x0, #16
    subs x9, x9, #1
    b.ne 1b
    add x0, x19, #LVL_RNG
    bl _lr_bound
    ldr x9, [sp, #16]
2:  ldp x10, x11, [x9], #16
    cmp w0, w11
    b.lo 3f
    sub w0, w0, w11
    b 2b
3:  mov x0, x10
    ldp x29, x30, [sp], #32
    ret
8:  mov x0, #0
    ldp x29, x30, [sp], #32
    ret

; g_near(x19 LVL*, w20-w22 place) -> w0 1: hasFlowers, a flower within two blocks and one layer
g_near:
    ENTER
    mov w23, #-1
1:  mov w24, #-2
2:  mov w25, #-2
3:  mov x0, x19
    add w1, w20, w25
    add w2, w21, w23
    add w3, w22, w24
    bl _lvl_get
    cbz w0, 4f
    BTAG w0, flowers, 8f
4:  add w25, w25, #1
    cmp w25, #3
    b.ne 3b
    add w24, w24, #1
    cmp w24, #3
    b.ne 2b
    add w23, w23, #1
    cmp w23, #2
    b.ne 1b
    mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; g_square(x19 LVL*, w20-w22 place, w0 state) -> w0 1 and x1, x2 the corner: findTwoByTwoSaplingPos
g_square:
    ENTER
    BLKOF w23, w0
    mov w24, #0                     ; the corner: 0 here, 1 one north, 2 one west, 3 both
1:  sub w25, w20, w24, lsr #1
    and w9, w24, #1
    sub w26, w22, w9
    mov w27, #0
2:  mov x0, x19
    and w9, w27, #1
    add w1, w25, w9
    mov w2, w21
    add w3, w26, w27, lsr #1
    bl _lvl_get
    BLKOF w9, w0
    cmp w9, w23
    b.ne 3f
    add w27, w27, #1
    cmp w27, #4
    b.ne 2b
    mov w1, w25
    mov w2, w26
    mov w0, #1
    LEAVE
3:  add w24, w24, #1
    cmp w24, #4
    b.ne 1b
    mov w0, #0
    LEAVE

; g_unplant(x19 LVL*, w1 x, w2 y, w3 z): removeSapling: the water it stood in stays
g_unplant:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    mov x0, x19
    bl _lvl_get
    FLU w9, w0
    ldr w4, [x28, #BX_AIRST]
    cbz w9, 1f
    CSTR x0, "minecraft:water"
    bl _st_find
    mov w4, w0
1:  mov x0, x19
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    mov w5, #SET_SAPLING
    bl _lvl_set
    ldp x29, x30, [sp], #32
    ret

; g_tree(LVL*, w1 x, w2 y, w3 z, w4 state) -> w0 1 grown: TreeGrower.growTree. FX_TREE
.set GT_WAS, 0              ; u32[4] the saplings of a square
.set GT_SIZE, 16
g_tree:
    ENTER GT_SIZE
    ADR x28, _bx
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w0, w4
    bl g_grower
    cbz x0, 90f
    mov x24, x0
    ; four in a square
    ldr x0, [x24, #GW_MEGA]
    bl g_weighted
    cbz x0, 5f
    mov w1, #0
    bl g_find
    cbz x0, 5f
    mov x25, x0
    mov w0, w23
    bl g_square
    cbz w0, 5f
    mov w26, w1
    mov w27, w2
    mov w24, #0
1:  mov x0, x19
    and w9, w24, #1
    add w1, w26, w9
    mov w2, w21
    add w3, w27, w24, lsr #1
    bl _lvl_get
    mov x9, sp
    str w0, [x9, w24, uxtw #2]
    and w9, w24, #1
    add w1, w26, w9
    mov w2, w21
    add w3, w27, w24, lsr #1
    bl g_unplant
    add w24, w24, #1
    cmp w24, #4
    b.ne 1b
    mov x0, x19
    mov w1, w26
    mov w2, w21
    mov w3, w27
    mov x4, x25
    bl g_big
    cbnz w0, 99f
    mov w24, #0                     ; no room: they stand again
2:  mov x0, x19
    and w9, w24, #1
    add w1, w26, w9
    mov w2, w21
    add w3, w27, w24, lsr #1
    mov x9, sp
    ldr w4, [x9, w24, uxtw #2]
    mov w5, #SET_NONE
    bl _lvl_set
    add w24, w24, #1
    cmp w24, #4
    b.ne 2b
    b 90f
5:  ; one alone
    mov x0, x24
    bl g_pick
    cbz x0, 90f
    mov w1, #0
    bl g_find
    cbz x0, 90f
    mov x25, x0
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl g_unplant
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov x4, x25
    bl g_big
    cbnz w0, 99f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w23
    mov w5, #SET_NONE
    bl _lvl_set
90: mov w0, #0
99: LEAVE
; g_big(LVL*, x, y, z, x4 CF*) -> w0: a feature with room for a tree
g_big:
    mov w5, #0
    mov w6, #16
    mov w7, #32
    mov w8, #64
    b g_place
; g_pick(x0 grower, x19 LVL*, w20-w22 place) -> x0 cstr or 0: one of its trees, those with bees when flowers are near
g_pick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x9, [x0, #GW_FLOWER]
    ldr x9, [x9]
    mov w0, #0
    cbz x9, 1f
    bl g_near
1:  ldr x9, [sp, #16]
    ldr x10, [x9, #GW_FLOWER]
    ldr x11, [x9, #GW_TREES]
    cmp w0, #0
    csel x0, x10, x11, ne
    ldp x29, x30, [sp], #32
    b g_weighted

; g_treecan(LVL*, w1 x, w2 y, w3 z, w4 state) -> w0 blocks above y the smallest growth needs, -1 when it cannot grow.
; bonemeal.rs bonemeal_valid of saplings, azaleas and mushrooms; growth.rs tree_can_grow, tree_minimum_height. FX_TREECAN
g_treecan:
    ENTER
    ADR x28, _bx
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    bl _gen_world
    cbz x0, 90f
    mov w0, w23
    bl g_grower
    cbz x0, 5f
    mov x24, x0
    mov w25, w1
    cmp w25, #IX_AZALEA
    b.eq 1f
    bl g_pick
    mov x26, x0
    ldr x0, [x24, #GW_MEGA]
    bl g_weighted
    cbnz x26, 1f
    cbz x0, 1f
    mov w0, w23
    bl g_square
    cbz w0, 90f
1:  ; the trunk of the shortest, which is the first of the list; nothing to go by without one
    ldr x9, [x24, #GW_TREES]
    ldr x10, [x9]
    mov w0, #0
    cbz x10, 99f
    ldr x1, [x9, #8]
    ADR x26, g_base
    add x26, x26, w25, uxtw #2
    ldr w0, [x26]
    cbnz w0, 4f
    CSTR x0, "feature"
    bl _jd_file_opt
    mov x27, x0
    mov w24, #0
    cbz x0, 3f
    CSTR x1, "type"
    bl _jd_get
    CSTR x1, "minecraft:tree"
    bl _jd_is
    cbz w0, 2f
    mov x0, x27
    CSTR x1, "trunk_placer"
    bl _jd_get
    CSTR x1, "base_height"
    bl _jd_get
    cbz x0, 2f
    bl _jd_i32
    mov w24, w0
2:  mov x0, x27
    bl _free
3:  add w0, w24, #1
    str w0, [x26]
4:  sub w0, w0, #1
    b 99f
5:  ; a mushroom: 4 and the radius of its cap, if its feature is a huge one
    BEH x9, w23
    ldr w9, [x9, #BH_FEATURE]
    ldr x24, [x28, #BX_BSTR]
    add x24, x24, x9
    ADR x26, g_shroom
    ldp x9, x0, [x26]
    cmp x9, x24
    b.eq 8f
    CSTR x0, "feature"
    mov x1, x24
    bl _jd_file_opt
    cbz x0, 90f
    mov x27, x0
    mov w25, #0
    CSTR x1, "type"
    bl _jd_get
    mov x23, x0
    CSTR x1, "minecraft:huge_red_mushroom"
    bl _jd_is
    cbnz w0, 6f
    mov x0, x23
    CSTR x1, "minecraft:huge_brown_mushroom"
    bl _jd_is
    cbz w0, 7f
6:  mov x0, x27
    CSTR x1, "foliage_radius"
    bl _jd_get
    mov w25, #3
    cbz x0, 7f
    bl _jd_i32
    add w25, w0, #1
7:  mov x0, x27
    bl _free
    uxtw x0, w25
    stp x24, x0, [x26]
8:  cbz w0, 90f
    add w0, w0, #3
    b 99f
90: mov w0, #-1
99: LEAVE

; ---------------------------------------------------------------- what depends on the biome

; g_biome(LVL*, w1 x, w2 y, w3 z) -> w0 the pack's biome id
g_biome:
    ADR x9, _spawn_biome_fn
    ldr x9, [x9]
    br x9

; g_coral(LVL*, x, y, z) -> w0 1 where bone meal makes corals (tag produces_corals_from_bonemeal). FX_CORALS
g_coral:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl g_biome
    mov w1, w0
    ADR x9, g_tcoral
    ldr w0, [x9]
    bl _tag_has
    ldp x29, x30, [sp], #16
    ret

; g_flower(LVL*, w1 x, w2 y, w3 z) -> w0 1 placed: one of the biome's flowers. bonemeal.rs place_biome_bone_meal_feature.
; FX_BIOMEFLOWER
g_flower:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl g_biome
    cmp w0, #BIOMES
    b.hs 90f
    ADR x23, g_flowers
    add x23, x23, w0, uxtw #4       ; 2 * (FLOWERS + 1)
    ldrh w9, [x23]
    cbnz w9, 1f
    mov x1, x23
    bl g_readbiome
    ldrh w9, [x23]
1:  subs w1, w9, #1
    b.eq 90f
    add x0, x19, #LVL_RNG
    bl _lr_bound
    add x9, x23, #2
    ldrh w1, [x9, w0, uxtw #1]
    CSTR x0, "minecraft:worldgen/feature"
    bl _reg_name
    cbz x0, 90f
    mov w1, #0
    bl g_find
    cbz x0, 90f
    mov x4, x0
    mov w5, #0
    mov w6, #1
    mov w7, #4
    mov w8, #4
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl g_place
    LEAVE
90: mov w0, #0
    LEAVE

; g_readbiome(w0 biome, x1 u16 out[8]): BiomeGenerationSettings.getBoneMealFeatures: of its placed features, step by step,
; those whose feature has the tag can_spawn_from_bone_meal. live.rs also looks inside selectors, where no such feature is
; in the game's own data.
g_readbiome:
    ENTER 128
    mov x19, x1
    mov w1, w0
    mov w20, #0                     ; found
    CSTR x0, "minecraft:worldgen/biome"
    bl _reg_name
    cbz x0, 9f
    mov x1, x0
    CSTR x0, "biome"
    bl _jd_file_opt
    cbz x0, 9f
    mov x21, x0
    CSTR x1, "features"
    bl _jd_get
    cbz x0, 8f
    ldr x22, [x0, #JN_CHILD]
1:  cbz x22, 8f                     ; a step: a list of names or one name
    mov x23, x22
    ldrb w9, [x22, #JN_TYPE]
    cmp w9, #JT_STR
    cset w24, eq
    b.eq 2f
    ldr x23, [x22, #JN_CHILD]
2:  cbz x23, 7f
    ldrb w9, [x23, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne 6f
    ldr x9, [x23, #JN_PTR]
    ldrb w9, [x9]
    cmp w9, #'#'
    b.eq 6f
    mov x0, x23
    mov x1, sp
    mov w2, #128
    bl _jd_id
    CSTR x0, "placed_feature"
    mov x1, sp
    bl _jd_file_opt
    cbz x0, 6f
    mov x25, x0
    CSTR x1, "feature"
    bl _jd_get
    cbz x0, 5f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne 5f
    mov x1, sp
    mov w2, #128
    bl _jd_id
    CSTR x0, "minecraft:worldgen/feature"
    mov x1, sp
    bl _reg_find
    tbnz w0, #31, 5f
    mov w26, w0
    mov w1, w0
    ADR x9, g_tflower
    ldr w0, [x9]
    bl _tag_has
    cbz w0, 5f
    cmp w20, #FLOWERS
    b.hs 5f
    add w20, w20, #1
    strh w26, [x19, w20, uxtw #1]
5:  mov x0, x25
    bl _free
6:  cbnz w24, 7f
    ldr x23, [x23, #JN_NEXT]
    b 2b
7:  ldr x22, [x22, #JN_NEXT]
    b 1b
8:  mov x0, x21
    bl _free
9:  add w20, w20, #1
    strh w20, [x19]
    LEAVE
