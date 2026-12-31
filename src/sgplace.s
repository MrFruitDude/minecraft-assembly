; Structures into the running world: the jigsaw block's Generate button, /place jigsaw and /place structure.
; The pieces are laid out by jigsaw.s and structure.s and placed, by the code that world generation uses, into copies of the
; chunks; what changed goes into the level at the end. Main thread, where /fill and /summon may run too.
; Rules: reference/horizon/crates/horizon-world/src/level/growth.rs, place_jigsaw and place_structure; level/feature_world.rs;
; horizon-client/src/game/administration/jigsaw_blocks.rs and commands/place.rs
;
; Unlike Horizon: a piece too wide for 3x3 chunks is placed chunk by chunk, so its chances come in another order; the level is
; written once at the end and not block by block: a later piece does not see yet what an earlier one did to the blocks around it.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "blk.inc"                  ; before worldgen.inc: it has a PC_SIZE of its own
.include "worldgen.inc"
.include "feature.inc"
.include "featpriv.inc"             ; DW_BX, the block rules' state of a worker (feat_surv.s)
.include "structure.inc"

.set FAR, 100000                    ; blocks up and down that no world reaches
.set MARGIN, 2                      ; chunks around the box: a table of nine reaches one further than its middle
.set MAXSIDE, 64                    ; chunks of the grid to a side

; the work in hand, on the stack
.set P_LVL, 0
.set P_SW, 8
.set P_DW, 16
.set P_WT, 24
.set P_LENT, 32                     ; what _gen_return wants
.set P_WG, 40
.set P_X0, 48                       ; i32 first chunk of the grid
.set P_Z0, 52
.set P_NX, 56                       ; u32 chunks
.set P_NZ, 60
.set P_MEM, 64                      ; PC[NZ][NX], then the entries GE, then the changes
.set P_LEN, 72                      ; bytes of it
.set P_GE, 80
.set P_LIST, 88
.set P_END, 96
.set P_SEEDED, 104                  ; u32 the streams below are set
.set P_FLAGS, 108                   ; u32 UPD_* the blocks are set with
.set P_XR, 112                      ; XR of the pieces between two of them
.set P_GR, 144                      ; GR of the level
.set P_BOX, 192                     ; i32[6]
.set P_TAB, 216                     ; PC*[9]
.set P_NW, 288
.set P_NV, P_NW + NW_SIZE
.set P_LOG, P_NV + NV_SIZE          ; SL[]: the pieces' blocks in their order (_sg_set), or 0
.set P_OLDGEN, P_LOG + 8            ; the functions the worker's block rules read with, and those for now: they see the level's light
.set P_GEN, P_LOG + 16              ; fn[5] as sv_gen in feat_surv.s, then the LVL*
.set P_SIZE, (P_GEN + 48 + 15) & ~15
.set LOGLEN, 1 << 28                ; bytes; only what is written takes memory

; GE: one chunk of the grid
.set GE_CH, 0                       ; chunk*, 0 not loaded
.set GE_DONE, 8                     ; u32 copied
.set GE_SHIFT, 4
.text

; open(x19 P*, x0 LVL*) -> w0 1: a worker of the generator
open:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str x0, [x19, #P_LVL]
    str xzr, [x19, #P_MEM]
    str xzr, [x19, #P_LOG]
    str wzr, [x19, #P_SEEDED]
    bl _gen_lend
    cbz x0, 9f
    stp x0, x1, [x19, #P_WT]
    ldr x9, [x0, #WT_WG]
    str x9, [x19, #P_WG]
    ldr x10, [x0, #WT_DECO]
    str x10, [x19, #P_DW]
    cbz x10, 8f
    bl _sg_worker
    str x0, [x19, #P_SW]
    cbz x0, 8f
    ldr x9, [x19, #P_DW]
    ldr x9, [x9, #DW_BX]
    ldr x10, [x9, #BX_GEN]
    str x10, [x19, #P_OLDGEN]
    add x11, x19, #P_GEN
    ldp q0, q1, [x10]
    ldr x12, [x10, #32]
    stp q0, q1, [x11]
    ldr x13, [x19, #P_LVL]
    stp x12, x13, [x11, #32]
    ADR x12, light
    str x12, [x11, #16]
    str x11, [x9, #BX_GEN]
    mov w0, #1
    b 9f
8:  ldr x0, [x19, #P_LENT]
    bl _gen_return
    mov w0, #0
9:  ldp x29, x30, [sp], #16
    ret

; light(x0 P) -> w0 sky << 4 | block, of the level: it is as it was before the first piece, as Horizon's, whose light follows later.
; x28 = the block rules' state, BX_GEN is P_GEN
light:
    UNP x0
    ldr x0, [x28, #BX_GEN]
    ldr x0, [x0, #40]
    b _lvl_light

; note(x19 P*): from now on _sg_set notes what it sets
note:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, #0
    MOV32 x1, LOGLEN
    mov w2, #3
    mov w3, #0x1042
    mov w4, #-1
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq 1f
    str x0, [x19, #P_LOG]
    ADR x9, _sg_log
    MOV32 x10, LOGLEN
    add x10, x0, x10
    stp x0, x10, [x9, #8]
    ldr x10, [x19, #P_DW]
    str x10, [x9]
1:  ldp x29, x30, [sp], #16
    ret

; own(x19 P*): the noted blocks are not among the changes that are looked for: in the copies they become what the level has
own:
    ENTER
    ldr x20, [x19, #P_LOG]
    cbz x20, 9f
    ADR x9, _sg_log
    ldr x21, [x9, #8]
1:  cmp x20, x21
    b.hs 9f
    ldp w22, w23, [x20]
    ldr w24, [x20, #8]
    bl 5f
    ldrh w9, [x20, #12]
    mov w10, #SGN_FACE
    cmp w9, w10
    b.ne 2f
    ldrh w9, [x20, #14]             ; and the block at that face
    ubfx w9, w9, #8, #3
    mov w10, #1
    tst w9, #1
    cneg w10, w10, eq
    lsr w9, w9, #1
    cmp w9, #1
    csel w11, w10, wzr, lo
    csel w12, w10, wzr, eq
    csel w13, w10, wzr, hi
    add w23, w23, w11
    add w24, w24, w12
    add w22, w22, w13
    bl 5f
2:  add x20, x20, #16
    b 1b
9:  LEAVE
5:  mov x26, x30
    ldp w9, w10, [x19, #P_X0]
    ldp w11, w12, [x19, #P_NX]
    asr w13, w22, #4
    asr w14, w24, #4
    sub w13, w13, w9
    sub w14, w14, w10
    cmp w13, w11
    ccmp w14, w12, #2, lo
    b.hs 6f
    madd w12, w14, w11, w13
    MOV32 x9, PC_SIZE
    ldr x25, [x19, #P_MEM]
    umaddl x25, w12, w9, x25
    ldp w9, w11, [x25, #PC_MINY]
    sub w2, w23, w9
    cmp w2, w11                     ; _dc_set also says yes above and below the world
    b.hs 6f
    and w1, w22, #15
    bfi w1, w24, #4, #4
    orr w1, w1, w2, lsl #8
    add x25, x25, #PC_BLOCKS
    add x25, x25, w1, uxtw #1
    ldr x0, [x19, #P_LVL]
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _lvl_get
    strh w0, [x25]
6:  ret x26

; replay(x19 P*): the noted blocks into the level, each with its own flags
replay:
    ENTER
    ldr x20, [x19, #P_LOG]
    cbz x20, 9f
    ADR x9, _sg_log
    ldr x21, [x9, #8]
1:  cmp x20, x21
    b.hs 9f
    ldp w1, w2, [x20]
    ldr w3, [x20, #8]
    ldrh w4, [x20, #12]
    ldrh w5, [x20, #14]
    ldr x0, [x19, #P_LVL]
    add x20, x20, #16
    mov w9, #SGN_FACE
    cmp w4, w9
    b.hs 2f
    bl _lvl_set
    b 1b
2:  bl settle
    b 1b
9:  LEAVE

; settle(LVL*, x, y, z, w4 SGN_*, w5 flags | direction << 8): shapes in the level (template.s; processor.rs update_shape_at_edge,
; update_from_neighbour_shapes)
settle:
    BXENTER
    PK x19, w1, w2, w3
    mov w20, w4
    ubfx w21, w5, #8, #3
    and w22, w5, #0xff
    GET x19
    mov w23, w0
    mov w9, #SGN_FACE
    cmp w20, w9
    b.eq 1f
    mov x0, x19
    mov w1, w23
    bl _bx_fromshapes
    cmp w0, w23
    b.eq 9f
    b 8f
1:  NB x24, x19, w21
    GET x24
    mov w25, w0
    mov x0, x19
    mov w1, w23
    mov w2, w21
    mov x3, x24
    mov w4, w25
    bl _bx_shape
    mov w26, w0
    cmp w0, w23
    b.eq 2f
    mov w1, w0
    mov x0, x19
    mov w2, w22
    bl _bx_set
2:  mov x0, x24
    mov w1, w25
    eor w2, w21, #1
    mov x3, x19
    mov w4, w26
    bl _bx_shape
    cmp w0, w25
    b.eq 9f
    mov x19, x24
8:  mov w1, w0
    mov x0, x19
    mov w2, w22
    bl _bx_set
9:  LEAVE

; grid(x19 P*, x0 const i32 box[6]) -> w0 1: room for the chunks of the box and MARGIN around them. Pages nobody touches cost nothing
grid:
    ENTER
    ldp w9, w10, [x0]
    ldp w11, w12, [x0, #8]
    ldr w13, [x0, #20]
    asr w9, w9, #4
    asr w11, w11, #4
    asr w12, w12, #4
    asr w13, w13, #4
    sub w9, w9, #MARGIN
    sub w11, w11, #MARGIN
    add w12, w12, #MARGIN + 1
    add w13, w13, #MARGIN + 1
    sub w20, w12, w9
    sub w21, w13, w11
    stp w9, w11, [x19, #P_X0]
    stp w20, w21, [x19, #P_NX]
    mov w9, #MAXSIDE
    cmp w20, w9
    ccmp w21, w9, #2, ls
    b.hi 9f
    mul w22, w20, w21
    MOV32 x9, PC_SIZE
    mul x23, x22, x9
    add x24, x23, x22, lsl #GE_SHIFT
    MOV32 x9, WORLD_H*256*8         ; a change of 8 bytes for every block
    madd x1, x22, x9, x24
    str x1, [x19, #P_LEN]
    mov x0, #0
    mov w2, #3                      ; PROT_READ | PROT_WRITE
    mov w3, #0x1042                 ; MAP_PRIVATE | MAP_ANON | MAP_NORESERVE
    mov w4, #-1
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq 9f
    str x0, [x19, #P_MEM]
    add x9, x0, x23
    add x10, x0, x24
    stp x9, x10, [x19, #P_GE]
    str x10, [x19, #P_END]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; fetch(x19 P*, w0 index in the grid) -> x0 PC*: the chunk as a proto chunk, copied when it is wanted first. One that is not
; loaded, or lies in the outermost row, is a finished chunk of air: it takes nothing
fetch:
    ENTER
    mov w20, w0
    ldr x21, [x19, #P_MEM]
    MOV32 x9, PC_SIZE
    umaddl x21, w20, w9, x21
    ldr x22, [x19, #P_GE]
    add x22, x22, w20, uxtw #GE_SHIFT
    ldr w9, [x22, #GE_DONE]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x22, #GE_DONE]
    ldp w9, w10, [x19, #P_NX]
    udiv w11, w20, w9
    msub w12, w11, w9, w20
    ldp w13, w14, [x19, #P_X0]
    add w23, w13, w12
    add w24, w14, w11
    stp w23, w24, [x21, #PC_X]
    ldr x15, [x19, #P_WG]
    ldp w16, w17, [x15, #WG_DMINY]
    stp w16, w17, [x21, #PC_MINY]
    ldr x0, [x19, #P_LVL]
    mov w1, w23
    mov w2, w24
    bl _lvl_chunk
    str x0, [x22, #GE_CH]
    cbnz x0, 1f
    mov w9, #PCF_FULL
    str w9, [x21, #PC_FLAGS]
    b 9f
1:  ldp w9, w10, [x21, #PC_MINY]
    ldr x11, [x19, #P_LVL]
    ldr w11, [x11, #LVL_MINY]
    sub w9, w9, w11                 ; layers of a chunk below the dimension
    add x25, x0, #CH_BLOCKS
    add x25, x25, x9, lsl #9
    ; up to the highest block; above it the pages stay untouched
    lsl w26, w10, #9
2:  sub w26, w26, #32
    add x9, x25, w26, uxtw
    ldp q0, q1, [x9]
    orr v0.16b, v0.16b, v1.16b
    umaxv s0, v0.4s
    fmov w9, s0
    cbnz w9, 3f
    cbnz w26, 2b
3:  add w26, w26, #511
    lsr w26, w26, #9
    add w26, w26, #1                ; layers
    add x0, x21, #PC_BLOCKS
    mov x1, x25
    lsl w2, w26, #9
    ldr w10, [x21, #PC_HEIGHT]
    lsl w10, w10, #9
    cmp w2, w10
    csel w2, w2, w10, lo
    lsr w26, w2, #9
    bl _memcpy
    bl heights
    ldr x0, [x19, #P_WT]            ; the generator's biomes, as for a chunk from the save (worldgen.s pc_make)
    stp w23, w24, [x0, #WT_CX]
    str wzr, [x0, #WT_READY]
    bl _cm_begin
    ldr x0, [x19, #P_WT]
    add x1, x21, #PC_QUARTS
    bl _cm_quarts
9:  mov x0, x21
    LEAVE

; heights(x19 P*, x21 PC*, w26 layers that may hold something): all six heightmaps. heightmap.rs. Leaf
heights:
    ldr x6, [x19, #P_DW]
    ldr x6, [x6, #DW_DD]
    ldr x6, [x6, #DD_OPQ]
    add x1, x21, #PC_BLOCKS
    add x5, x21, #PC_MAPS
    ldr w2, [x21, #PC_MINY]
    mov w7, #0                      ; column
3:  mov w8, #63                     ; maps without a value
    mov w9, w26
    add x10, x1, x26, lsl #9
    add x10, x10, w7, uxtw #1
4:  cbz w9, 6f
    sub x10, x10, #512
    ldrh w11, [x10]
    ldrb w11, [x6, w11, uxtw]
    ands w11, w11, w8
    b.eq 5f
    bic w8, w8, w11
    add w12, w2, w9
7:  rbit w13, w11
    clz w13, w13
    add w14, w7, w13, lsl #8
    strh w12, [x5, w14, uxtw #1]
    sub w13, w11, #1
    ands w11, w11, w13
    b.ne 7b
    cbz w8, 8f
5:  sub w9, w9, #1
    b 4b
6:  rbit w13, w8                    ; nothing down to the bottom
    clz w13, w13
    add w14, w7, w13, lsl #8
    strh w2, [x5, w14, uxtw #1]
    sub w13, w8, #1
    ands w8, w8, w13
    b.ne 6b
8:  add w7, w7, #1
    cmp w7, #256
    b.ne 3b
    ret

; window(x19 P*, w0 cx, w1 cz): the nine chunks around it become the world of the DW. The streams run on from piece to piece, and
; the maps frozen in world generation are those of now: Level.getHeight looks at the blocks there are
window:
    ENTER
    mov w20, w0
    mov w21, w1
    mov w22, #0
1:  mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    ldp w12, w13, [x19, #P_X0]
    add w11, w11, w20
    add w10, w10, w21
    sub w11, w11, #1
    sub w10, w10, #1
    sub w11, w11, w12
    sub w10, w10, w13
    ldr w9, [x19, #P_NX]
    madd w0, w10, w9, w11
    bl fetch
    add x9, x19, #P_TAB
    str x0, [x9, w22, uxtw #3]
.irp map, PH_SURFACE, PH_FLOOR      ; each to the _WG one before it
    add x9, x0, #PC_MAPS + \map*512
    sub x10, x9, #512
    mov w11, #16
2:  ldp q0, q1, [x9], #32
    stp q0, q1, [x10], #32
    subs w11, w11, #1
    b.ne 2b
.endr
    add w22, w22, #1
    cmp w22, #9
    b.ne 1b
    ldr x0, [x19, #P_DW]
    mov w1, w20
    mov w2, w21
    add x3, x19, #P_TAB
    bl _dc_begin
    ldr x22, [x19, #P_DW]
    ldr w9, [x19, #P_SEEDED]
    cbnz w9, 3f
    mov w9, #1
    str w9, [x19, #P_SEEDED]
    ldr x0, [x19, #P_LVL]
    add x0, x0, #LVL_RNG
    bl _lr_long
    mov x1, x0
    add x0, x22, #DW_RND
    bl _wr_reseed
    ldr x0, [x19, #P_LVL]
    add x0, x0, #LVL_RNG
    bl _lr_long
    mov x1, x0
    add x0, x22, #DW_LRND
    ldr w2, [x0, #GR_KIND]
    bl _gr_seed
    LEAVE
3:  ldp q0, q1, [x19, #P_XR]
    stp q0, q1, [x22, #DW_RND]
    ldp q0, q1, [x19, #P_GR]
    ldr q2, [x19, #P_GR+32]
    add x9, x22, #DW_LRND
    stp q0, q1, [x9]
    str q2, [x9, #32]
    LEAVE

; after(x19 P*): keeps the streams for the next window. Leaf
after:
    ldr x10, [x19, #P_DW]
    ldp q0, q1, [x10, #DW_RND]
    stp q0, q1, [x19, #P_XR]
    add x9, x10, #DW_LRND
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    stp q0, q1, [x19, #P_GR]
    str q2, [x19, #P_GR+32]
    ret

; chunkbox(x19 P*, w0 cx, w1 cz, w2 chunks beside it that belong to it): P_BOX. Leaf
chunkbox:
    sub w9, w0, w2
    sub w10, w1, w2
    add w11, w0, w2
    add w12, w1, w2
    lsl w9, w9, #4
    lsl w10, w10, #4
    lsl w11, w11, #4
    lsl w12, w12, #4
    add w11, w11, #15
    add w12, w12, #15
    MOV32 w13, FAR
    neg w14, w13
    stp w9, w14, [x19, #P_BOX]
    stp w10, w11, [x19, #P_BOX+8]
    stp w13, w12, [x19, #P_BOX+16]
    ret

; write(x19 P*): what the pieces left goes into the level: blocks, block entities, ticks, entities
write:
    ENTER
    bl own
    ldr x20, [x19, #P_LVL]
    ldp w9, w10, [x19, #P_NX]
    mul w28, w9, w10
    ; all changes first: a block that is set may do something to others
    mov w22, #0
1:  ldr x23, [x19, #P_GE]
    add x23, x23, w22, uxtw #GE_SHIFT
    ldr x24, [x23, #GE_CH]
    cbz x24, 5f
    ldr x25, [x19, #P_MEM]
    MOV32 x9, PC_SIZE
    umaddl x25, w22, w9, x25
    ldp w9, w10, [x25, #PC_MINY]
    ldr w11, [x20, #LVL_MINY]
    sub w9, w9, w11
    add x12, x24, #CH_BLOCKS
    add x12, x12, x9, lsl #9
    add x13, x25, #PC_BLOCKS
    lsl w10, w10, #8                ; blocks
    mov w14, #0
    ldr x15, [x19, #P_END]
2:  add x9, x12, w14, uxtw #1
    ldp q0, q1, [x9]
    add x9, x13, w14, uxtw #1
    ldp q2, q3, [x9]
    cmeq v0.8h, v0.8h, v2.8h
    cmeq v1.8h, v1.8h, v3.8h
    and v0.16b, v0.16b, v1.16b
    uminv h0, v0.8h
    fmov w9, s0
    cbnz w9, 4f
    mov w16, #16
3:  ldrh w9, [x12, w14, uxtw #1]
    ldrh w17, [x13, w14, uxtw #1]
    cmp w9, w17
    b.eq 31f
    bfi w17, w22, #16, #16          ; grid index << 16 | state, then the block's index
    stp w17, w14, [x15], #8
31: add w14, w14, #1
    subs w16, w16, #1
    b.ne 3b
    b 41f
4:  add w14, w14, #16
41: cmp w14, w10
    b.lo 2b
    str x15, [x19, #P_END]
5:  add w22, w22, #1
    cmp w22, w28
    b.ne 1b
    bl replay
    ldr x26, [x19, #P_LIST]
6:  ldr x9, [x19, #P_END]
    cmp x26, x9
    b.hs 7f
    ldp w9, w10, [x26], #8
    lsr w11, w9, #16
    and w4, w9, #0xffff
    ldr x12, [x19, #P_MEM]
    MOV32 x13, PC_SIZE
    umaddl x12, w11, w13, x12
    ldp w1, w3, [x12, #PC_X]
    lsl w1, w1, #4
    lsl w3, w3, #4
    and w13, w10, #15
    add w1, w1, w13
    ubfx w13, w10, #4, #4
    add w3, w3, w13
    ldr w2, [x12, #PC_MINY]
    add w2, w2, w10, lsr #8
    ldr w5, [x19, #P_FLAGS]
    mov x0, x20
    bl _lvl_set
    b 6b
    ; what goes with the blocks, and then who lives there
7:  mov w22, #0
8:  ldr x23, [x19, #P_GE]
    add x23, x23, w22, uxtw #GE_SHIFT
    ldr x24, [x23, #GE_CH]
    cbz x24, 14f
    ldr x25, [x19, #P_MEM]
    MOV32 x9, PC_SIZE
    umaddl x25, w22, w9, x25
    ldr x26, [x25, #PC_BE]
9:  cbz x26, 10f
    bl put_be
    ldr x26, [x26, #PX_NEXT]
    b 9b
10:
.irp what, B, F
    ldr x26, [x25, #PC_\what\()TICKS]
    ldr w27, [x25, #PC_N\what\()T]
11: cbz w27, 12f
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
    mov x0, x20
    bl _lvl_schedule_any
    b 11b
12: ldr x0, [x25, #PC_\what\()TICKS]
    bl _free
.endr
14: add w22, w22, #1
    cmp w22, w28
    b.ne 8b
    mov w22, #0
15: ldr x25, [x19, #P_MEM]
    MOV32 x9, PC_SIZE
    umaddl x25, w22, w9, x25
    ldr x9, [x19, #P_GE]
    add x9, x9, w22, uxtw #GE_SHIFT
    ldr x9, [x9, #GE_CH]
    cbz x9, 19f
    ldr x26, [x25, #PC_ENT]
16: cbz x26, 17f
    bl put_ent
    ldr x26, [x26, #PX_NEXT]
    b 16b
17:
.irp list, PC_BE, PC_ENT
    ldr x26, [x25, #\list]
18: cbz x26, 181f
    mov x0, x26
    ldr x26, [x26, #PX_NEXT]
    bl _free
    b 18b
181:
.endr
19: add w22, w22, #1
    cmp w22, w28
    b.ne 15b
    LEAVE

; px_open(x19 P*, x26 PX*) -> w0 1: its compound in P_NV, until px_close
px_open:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #P_NW
    bl _nbtw_init
    add x0, x19, #P_NW
    CSTR x1, ""
    bl _nbtw_begin
    add x0, x19, #P_NW
    ldp x2, x1, [x26, #PX_LEN]
    bl _nbtw_raw                    ; its entries and the end
    add x0, x19, #P_NV
    ldp x1, x2, [x19, #P_NW+NW_BUF]
    bl _nbtr_root
    ldp x29, x30, [sp], #16
    ret
px_close:
    add x0, x19, #P_NW
    b _nbtw_free

; put_be(x19 P*, x20 LVL*, x26 PX*): the saved form into the block entity that is there now (feature_world.rs set_block_entity)
put_be:
    ENTER
    bl px_open
    cbz w0, 9f
    mov x0, x20
    ldp w1, w2, [x26, #PX_X]
    ldr w3, [x26, #PX_Z]
    bl _lvl_be
    cbz x0, 9f
    mov x21, x0
    add x1, x19, #P_NV
    bl _be_load
    mov x0, x21
    bl _lvl_be_changed
9:  bl px_close
    LEAVE

; put_ent(x19 P*, x20 LVL*, x26 PX*): an entity comes into the level, and what the generator marks with "horizon:finalize" becomes a
; whole mob, as one that is read from its chunk (data.rs spawn_entity_from_nbt). _entsave_summon only takes the mark away
put_ent:
    ENTER NV_SIZE
    bl px_open
    cbz w0, 9f
    mov x0, sp
    add x1, x19, #P_NV
    CSTR x2, "horizon:finalize"
    bl _nbtr_get
    mov w21, w0
    mov x0, x20
    add x1, x19, #P_NV
    bl _entsave_summon
    cmp x0, #0
    b.le 9f
    cbz w21, 9f
    GOT x9, _spawn_finalize_fn
    ldr x9, [x9]
    cbz x9, 9f
    ldr x1, [x0, #EN_LEVEL]
    mov w2, #6                      ; STRUCTURE, horizon-mod-vocab/src/world/types.rs SpawnReason
    mov x3, #0
    blr x9
9:  bl px_close
    LEAVE

; close(x19 P*)
close:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x9, [x19, #P_DW]
    ldr x9, [x9, #DW_BX]
    ldr x10, [x19, #P_OLDGEN]
    str x10, [x9, #BX_GEN]
    ADR x9, _sg_log
    str xzr, [x9]
    ldr x0, [x19, #P_MEM]
    cbz x0, 1f
    ldr x1, [x19, #P_LEN]
    bl _munmap
1:  ldr x0, [x19, #P_LOG]
    cbz x0, 2f
    MOV32 x1, LOGLEN
    bl _munmap
2:  ldr x0, [x19, #P_LENT]
    bl _gen_return
    ldp x29, x30, [sp], #16
    ret

; _sg_place_jigsaw(LVL*, x1 cstr pool, x2 cstr target, w3 levels, x4 const i32 pos[3], w5 1 = the jigsaw blocks stay) -> w0 1 there
; were pieces, 0 none: no such pool, an empty element, no jigsaw of that name. pos of a jigsaw block is the block in front of it
FN _sg_place_jigsaw
    ENTER P_SIZE + 16
    mov x19, sp
    mov x21, x1
    mov x22, x2
    mov w23, w3
    ldr d0, [x4]
    ldr w9, [x4, #8]
    str d0, [sp, #P_SIZE]
    str w9, [sp, #P_SIZE+8]
    mov w24, w5
    bl open
    cbz w0, 9f
    ldr x0, [x19, #P_SW]
    mov x1, x21
    mov x2, x22
    mov w3, w23
    add x4, sp, #P_SIZE
    bl _jig_layout
    mov w20, #0
    cbz w0, 8f
    ldr x9, [x19, #P_SW]
    ldr w21, [x9, #SW_NPC]
    cbz w21, 8f
    ldr x22, [x9, #SW_PC]
    ; all of their boxes
    ldr q0, [x22, #PI_BOX]
    ldr d1, [x22, #PI_BOX+16]
    str q0, [x19, #P_BOX]
    str d1, [x19, #P_BOX+16]
    mov w9, w21
    mov x10, x22
1:  .irp o, 0, 4, 8
    ldr w11, [x10, #PI_BOX+\o]
    ldr w12, [x19, #P_BOX+\o]
    cmp w11, w12
    csel w11, w11, w12, lt
    str w11, [x19, #P_BOX+\o]
    .endr
    .irp o, 12, 16, 20
    ldr w11, [x10, #PI_BOX+\o]
    ldr w12, [x19, #P_BOX+\o]
    cmp w11, w12
    csel w11, w11, w12, gt
    str w11, [x19, #P_BOX+\o]
    .endr
    add x10, x10, #PI_BYTES
    subs w9, w9, #1
    b.ne 1b
    add x0, x19, #P_BOX
    bl grid
    cbz w0, 8f
    mov w20, #1
    mov w9, #UPD_CLIENTS | UPD_KNOWNSHAPE       ; jigsaw.rs place_element: 18
    str w9, [x19, #P_FLAGS]
    mov w23, #0                     ; piece
2:  ldp w9, w10, [x22, #PI_BOX]
    ldp w11, w12, [x22, #PI_BOX+8]
    ldr w13, [x22, #PI_BOX+20]
    sub w25, w9, #1                 ; with the blocks beside it, which it looks at
    sub w27, w11, #1
    add w26, w12, #1
    add w28, w13, #1
    asr w25, w25, #4
    asr w26, w26, #4
    asr w27, w27, #4
    asr w28, w28, #4
    sub w14, w26, w25
    sub w15, w28, w27
    cmp w14, #2
    ccmp w15, #2, #0, le
    b.gt 3f
    add w0, w9, w12                 ; it fits: the chunk in its middle
    asr w0, w0, #5
    add w1, w11, w13
    asr w1, w1, #5
    mov w2, #1
    bl jig_one
    b 6f
3:  asr w25, w9, #4                 ; chunk by chunk
    asr w26, w12, #4
    asr w28, w13, #4
4:  ldr w27, [x22, #PI_BOX+8]
    asr w27, w27, #4
5:  mov w0, w25
    mov w1, w27
    mov w2, #0
    bl jig_one
    add w27, w27, #1
    cmp w27, w28
    b.le 5b
    add w25, w25, #1
    cmp w25, w26
    b.le 4b
6:  add x22, x22, #PI_BYTES
    add w23, w23, #1
    cmp w23, w21
    b.ne 2b
    bl write
8:  bl close
    mov w0, w20
    LEAVE
9:  mov w0, #0
    LEAVE

; jig_one(x19 P* with the position behind it, w23 piece, w24 keep, w0 cx, w1 cz, w2 as for chunkbox)
jig_one:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    bl chunkbox
    ldp w0, w1, [sp, #16]
    bl window
    ldp x0, x1, [x19, #P_SW]
    mov w2, w23
    add x3, x19, #P_SIZE
    add x4, x19, #P_BOX
    mov w5, w24
    bl _jig_put                     ; one that stops early is left as it is, and the others follow
    bl after
    ldp x29, x30, [sp], #32
    ret

; _sg_place_structure(LVL*, w1 number of _sg_find, w2 cx, w3 cz) -> w0 1, 0 it cannot stand there, -1 a chunk it reaches is not
; loaded. Any biome will do
FN _sg_place_structure
    ENTER P_SIZE
    mov x19, sp
    mov w21, w1
    mov w22, w2
    mov w23, w3
    bl open
    cbz w0, 9f
    ldr x0, [x19, #P_SW]
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _sg_start
    mov w20, #0
    cbz x0, 8f
    mov x24, x0
    ldp w9, w10, [x24, #SR_BOX]
    ldp w11, w12, [x24, #SR_BOX+8]
    ldr w13, [x24, #SR_BOX+20]
    asr w25, w9, #4
    asr w26, w12, #4
    asr w27, w11, #4
    asr w28, w13, #4
    mov w20, #-1
    mov w21, w25                    ; place.rs place_check_loaded
1:  mov w22, w27
2:  ldr x0, [x19, #P_LVL]
    mov w1, w21
    mov w2, w22
    bl _lvl_chunk
    cbz x0, 7f
    add w22, w22, #1
    cmp w22, w28
    b.le 2b
    add w21, w21, #1
    cmp w21, w26
    b.le 1b
    mov w20, #0
    add x0, x24, #SR_BOX
    bl grid
    cbz w0, 7f
    mov w20, #1
    ldr x9, [x24, #SR_PC]
    ldrb w9, [x9, #PI_KIND]
    cmp w9, #0
    mov w9, #UPD_CLIENTS            ; pieces built by code let their neighbours connect (StructurePiece.placeBlock)
    mov w10, #UPD_CLIENTS | UPD_KNOWNSHAPE
    csel w9, w10, w9, eq
    str w9, [x19, #P_FLAGS]
    bl note
    mov w21, w25
3:  mov w22, w27
4:  mov w0, w21
    mov w1, w22
    mov w2, #0
    bl chunkbox
    mov w0, w21
    mov w1, w22
    bl window
    ldp x0, x1, [x19, #P_SW]
    mov x2, x24
    add x3, x19, #P_BOX
    bl _sg_start_put
    cmp w0, #0
    csel w20, w20, wzr, ne
    bl after
    add w22, w22, #1
    cmp w22, w28
    b.le 4b
    add w21, w21, #1
    cmp w21, w26
    b.le 3b
    bl write
7:  mov x0, x24
    bl _sg_start_free
8:  bl close
    mov w0, w20
    LEAVE
9:  mov w0, #0
    LEAVE
