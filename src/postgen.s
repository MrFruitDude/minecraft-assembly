; Blocks the generator has marked: LevelChunk.postProcessGeneration. A fluid ticks, every other block takes the shape its neighbours
; give it. Once for each mark, when the chunk is lit and the eight around it are there, before the level's first tick after that,
; however far away the player is. Main thread.
;   _pg_take(chunk*, const NV *root, w2 first section): takes the marks out of a chunk's side data or record, where they are
;       "PostProcessing": a list for each section of the dimension, from the lowest up, of shorts x | y << 4 | z << 8
;   _pg_put(const chunk*, NW*, w2 first section, w3 end) : writes those that still wait like that
;   _save_post(chunk*): handles all marks of a chunk
;   _pg_tick(LVL*): handles those of all chunks that are ready, by x, then z
; CH_POST: {u32 n, 0, u32 index in CH_BLOCKS [n]} or 0.
; Horizon (horizon-client/src/game/world/postprocess.rs) keeps marks only in unfinished chunks and as long as the game runs; Minecraft, and
; we, also in finished ones that were saved before their neighbours were there.
.include "macros.inc"
.include "contract.inc"
.include "blk.inc"

.set NV_PTR, 0                  ; nbt.s
.set NV_END, 8
.set NV_COUNT, 20
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_SHORT, 2
.set TAG_LIST, 9
.set FLAGS, 276                 ; UPDATE_INVISIBLE | UPDATE_KNOWN_SHAPE | UPDATE_SKIP_BLOCK_ENTITY_SIDEEFFECTS
.set READY, 1024                ; chunks in one tick; the rest with the next

.zerofill __DATA,__bss,waiting,4,2              ; there may be a chunk with marks
.zerofill __DATA,__bss,ready,8*READY,3
.text

.set P_LIST, 0
.set P_SEC, NV_SIZE
.set P_E, 2*NV_SIZE
.set P_NI, 3*NV_SIZE
.set P_NI2, P_NI+NI_SIZE
FN _pg_take
    ENTER P_NI2+NI_SIZE+16
    mov x19, x0
    mov w20, w2
    mov x0, sp
    CSTR x2, "PostProcessing"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    ldp x9, x10, [sp, #P_LIST+NV_PTR]   ; no more marks than its bytes hold
    sub x9, x10, x9
    add x0, x9, x9
    add x0, x0, #8
    bl _rt_alloc
    mov x21, x0
    mov w22, #0
    add x0, sp, #P_NI
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #P_NI
    add x1, sp, #P_SEC
    bl _nbtr_next
    cbz w0, 5f
    cmp w0, #TAG_LIST
    b.ne 4f
    cmp w20, #WORLD_H/16
    b.hs 4f
    add x0, sp, #P_NI2
    add x1, sp, #P_SEC
    bl _nbtr_iter
2:  add x0, sp, #P_NI2
    add x1, sp, #P_E
    bl _nbtr_next
    cbz w0, 4f
    cmp w0, #TAG_SHORT
    b.ne 2b
    add x0, sp, #P_E
    bl _nbtr_int
    and w9, w0, #15
    ubfx w10, w0, #8, #4
    orr w9, w9, w10, lsl #4
    ubfx w10, w0, #4, #4
    orr w9, w9, w10, lsl #8
    orr w9, w9, w20, lsl #12
    add x10, x21, #8
    str w9, [x10, w22, uxtw #2]
    add w22, w22, #1
    b 2b
4:  add w20, w20, #1
    b 1b
5:  cbz w22, 8f
    str w22, [x21]
    ldr x0, [x19, #CH_POST]
    str x21, [x19, #CH_POST]
    mov x21, x0
    ADR x9, waiting
    mov w10, #1
    str w10, [x9]
8:  mov x0, x21
    bl _free
9:  LEAVE

FN _pg_put
    ENTER
    mov x20, x1
    mov w21, w2
    mov w22, w3
    ldr x19, [x0, #CH_POST]
    cbz x19, 9f
    ldr w23, [x19], #8
    mov x0, x20
    CSTR x1, "PostProcessing"
    mov w2, #TAG_LIST
    sub w3, w22, w21
    bl _nbtw_list
1:  mov w9, #0                          ; how many of this section
    mov w3, #0
2:  ldr w10, [x19, w9, uxtw #2]
    cmp w21, w10, lsr #12
    cinc w3, w3, eq
    add w9, w9, #1
    cmp w9, w23
    b.lo 2b
    mov x0, x20
    mov x1, #0
    mov w2, #TAG_SHORT
    cmp w3, #0
    csel w2, w2, wzr, ne
    bl _nbtw_list
    mov w24, #0
3:  ldr w10, [x19, w24, uxtw #2]
    cmp w21, w10, lsr #12
    b.ne 4f
    and w2, w10, #15
    ubfx w9, w10, #8, #4
    orr w2, w2, w9, lsl #4
    ubfx w9, w10, #4, #4
    orr w2, w2, w9, lsl #8
    mov x0, x20
    mov x1, #0
    bl _nbtw_short
4:  add w24, w24, #1
    cmp w24, w23
    b.lo 3b
    add w21, w21, #1
    cmp w21, w22
    b.lo 1b
9:  LEAVE

FN _save_post
    ENTER 16
    mov x19, x0
    ldr x20, [x19, #CH_POST]
    cbz x20, 9f
    str xzr, [x19, #CH_POST]
    CH_TOUCH 19, 9                     ; saved without them from now on
    ldr x26, [x19, #CH_LVL]
    adrp x28, _bx@PAGE
    add x28, x28, _bx@PAGEOFF
    ldr w27, [x20]
    add x21, x20, #8
1:  str x26, [x28, #BX_LVL]
    ldr w9, [x21], #4
    ldp w10, w11, [x19, #CH_X]
    and w22, w9, #15
    add w22, w22, w10, lsl #4
    ubfx w24, w9, #4, #4
    add w24, w24, w11, lsl #4
    lsr w23, w9, #8
    sub w23, w23, #-(MIN_Y)
    add x10, x19, #CH_BLOCKS
    ldrh w25, [x10, w9, uxtw #1]
    STATEREC 9, 25, 10
    ldrb w4, [x9, #ST_FLUID]
    cbz w4, 3f
    mov w9, #1
    bl Lrun
    ; of water or lava itself the block's tick too: bubble columns over soul sand and magma
    BEQB w25, water, 2f
    BNEB w25, lava, 3f
2:  STATEREC 9, 25, 10
    ldrh w4, [x9, #ST_BLOCK]
    mov w9, #0
    bl Lrun
    b 4f
3:  PK x0, w22, w23, w24
    str x0, [sp]
    mov w1, w25
    bl _bx_fromshapes
    cmp w0, w25
    b.eq 4f
    mov w1, w0
    ldr x0, [sp]
    mov w2, #FLAGS
    bl _bx_set
4:  subs w27, w27, #1
    b.ne 1b
    mov x0, x20
    bl _free
9:  LEAVE

; run(w9 0 a block's, 1 a fluid's tick, w4 which): now. x26 LVL*, w22, w23, w24 where
Lrun:
    ADR x10, _lvl_hooks+8
    ldr x16, [x10, w9, uxtw #3]
    cbz x16, 1f
    mov x0, x26
    mov w1, w22
    mov w2, w23
    mov w3, w24
    br x16
1:  ret

FN _pg_tick
    ADR x9, waiting
    ldr w10, [x9]
    cbnz w10, 1f
    ret
1:  ENTER
    mov x20, x0
    str wzr, [x9]
    ldr x21, [x20, #LVL_CHUNKS]
    mov w22, #MAP_DIM*MAP_DIM
    mov w23, #0                         ; how many are ready
2:  ldr x19, [x21], #8
21: cbz x19, 61f
    ldr x9, [x19, #CH_POST]
    cbz x9, 6f
    ADR x9, waiting
    mov w10, #1
    str w10, [x9]
    ldr w9, [x19, #CH_STATE]
    cmp w9, #CS_LIT
    b.lt 6f
    cmp w23, #READY
    b.hs 7f
    mov w24, #-1
3:  mov w25, #-1
4:  mov x0, x20
    ldp w1, w2, [x19, #CH_X]
    add w1, w1, w24
    add w2, w2, w25
    bl _lvl_chunk
    cbz x0, 6f
    add w25, w25, #1
    cmp w25, #1
    b.le 4b
    add w24, w24, #1
    cmp w24, #1
    b.le 3b
    ldp w9, w10, [x19, #CH_X]           ; in its place among them
    ADR x11, ready
    add x12, x11, x23, lsl #3
5:  cmp x12, x11
    b.eq 51f
    ldr x13, [x12, #-8]
    ldp w14, w15, [x13, #CH_X]
    cmp w14, w9
    ccmp w15, w10, #0, eq
    b.lt 51f
    str x13, [x12], #-8
    b 5b
51: str x19, [x12]
    add w23, w23, #1
6:  ldr x19, [x19, #CH_CHAIN]
    b 21b
61: subs w22, w22, #1
    b.ne 2b
7:  ADR x21, ready
8:  cbz w23, 9f
    ldr x0, [x21], #8
    bl _save_post
    sub w23, w23, #1
    b 8b
9:  LEAVE

; What is a level's own: {address, bytes}, ended by 0. _dim_enter exchanges it, so no worker may use it
.section __DATA,__const
.p2align 3
.globl _pg_level
_pg_level:
    .quad waiting, 4
    .quad ready, 8*READY
    .quad 0
.text
