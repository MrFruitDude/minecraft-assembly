; The loaded chunks of a level and raw block access.
;
; A level (LVL) reaches its chunks through LVL_CHUNKS, a 64x64 table indexed by the low 6 bits of the
; chunk coordinates, so chunks 64 apart share a slot: the slot has the first, the others hang on it by CH_CHAIN.
; Every lookup compares CH_X and CH_Z and only then follows CH_CHAIN, and who goes through all slots has to follow
; it too. Table and chains are written and read on the main thread. _lvl_main is the level in place and
; _world_chunks its table; the _world_* names work on it.
;
; An empty column has CH_HEIGHT LVL_MINY and an empty chunk CH_MAXY LVL_MINY. _chunk_new sets that too,
; so that _lvl_put starts from correct values.
;
; This file only stores. Neighbour updates, block entities and ticks are in level.s: the game changes
; blocks with _lvl_set, never with _lvl_put or _world_set_block.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.globl _world_chunks, _lvl_main, _chunk_drop_fn, _chunk_nothing
.zerofill __DATA,__common,_world_chunks,MAP_DIM*MAP_DIM*8,4
.section __DATA,__data
.p2align 4
_lvl_main:
    .long MIN_Y, WORLD_H, 0, 1      ; overworld, simulated here
    .long 1, 2                      ; skylight, normal
    .zero LVL_CHUNKS-24
    .quad _world_chunks
    .zero LVL_DMINY-LVL_CHUNKS-8
    .long MIN_Y, WORLD_H, WORLD_H, 0
    .double 1.0
    .zero LVL_SIZE-LVL_SCALE-8
; Called by _chunk_free with the chunk before its memory goes, if set (level.s: block entities, ticks)
_chunk_drop_fn: .quad 0
; The CH_SNAP of a chunk without block entities and ticks: an empty root compound. Never freed.
_chunk_nothing: .quad 4
    .byte 10, 0, 0, 0
    .p2align 3
; What a new chunk is made of: zeros in the program's file, not .zerofill. The system counts pages that come from a file once,
; however many chunks show them, but memory without a file once per chunk. Nobody writes here.
.section __CHUNK,__air
.p2align 14
chunk_air: .space CH_MAPSIZE*CH_COPIES
.text

; \out = chunk at chunk coordinates (\cx,\cz), or a jump to \miss. Clobbers \t, \u.
.macro LOOKUP out, cx, cz, base, t, u, miss
    and w\t, \cx, #(MAP_DIM-1)
    bfi w\t, \cz, #6, #6
    ldr \out, [\base, x\t, lsl #3]
    cbz \out, \miss
21: ldp w\t, w\u, [\out]            ; CH_X, CH_Z
    cmp w\t, \cx
    ccmp w\u, \cz, #0, eq
    b.eq 22f
    ldr \out, [\out, #CH_CHAIN]     ; another one in this slot
    cbnz \out, 21b
    b \miss
22:
.endm

; Lowers \h (a world y) to just above the highest layer that is not all air. \p points to the
; blocks of layer \h-1, \min is the lowest y. Clobbers \p, x\t, v0-v7.
.macro TOP_LAYER h, p, min, t
11: cmp \h, \min
    b.eq 12f
    movi v7.2d, #0
    mov x\t, \p
.rept 8
    ldp q0, q1, [x\t], #32
    ldp q2, q3, [x\t], #32
    orr v0.16b, v0.16b, v1.16b
    orr v2.16b, v2.16b, v3.16b
    orr v7.16b, v7.16b, v0.16b
    orr v7.16b, v7.16b, v2.16b
.endr
    umaxv b0, v7.16b
    fmov w\t, s0
    cbnz w\t, 12f
    sub \p, \p, #512
    sub \h, \h, #1
    b 11b
12:
.endm

; Lowers \h to just above the highest block of one column that dims light. \p points to the block
; at \h-1, \fast to _st_fast, \min is the lowest y. Clobbers \p, w\t.
.macro TOP_OPAQUE h, p, fast, min, t
11: cmp \h, \min
    b.eq 12f
    ldrh w\t, [\p]
    ldr w\t, [\fast, x\t, lsl #2]
    tst w\t, #15                    ; the dampening of FS_LIGHT
    b.ne 12f
    sub \p, \p, #512
    sub \h, \h, #1
    b 11b
12:
.endm

; _lvl_chunk(LVL*, w1 cx, w2 cz) -> chunk or NULL
FN _lvl_chunk
    ldr x8, [x0, #LVL_CHUNKS]
    LOOKUP x5, w1, w2, x8, 3, 4, 9f
    mov x0, x5
    ret
9:  mov x0, #0
    ret

; _world_get_chunk(w0 cx, w1 cz) -> chunk or NULL
FN _world_get_chunk
    mov w2, w1
    mov w1, w0
    ADR x0, _lvl_main
    b _lvl_chunk

; _world_insert(chunk) -> the chunk that was in the slot before, or NULL. It is not freed. For a map without chains: tests and tools.
; _world_add(chunk) -> NULL, or the chunk of the same place that was in the map. Others in the slot stay, behind this one or before it: the
; first is found fastest. _world_first(chunk in the map): it becomes that. Main thread
FN _world_add
    ADR x8, _world_chunks
    ldp w1, w2, [x0]
    and w3, w1, #(MAP_DIM-1)
    bfi w3, w2, #6, #6
    add x8, x8, x3, lsl #3
1:  ldr x3, [x8]
    cbz x3, 2f
    ldp w4, w5, [x3]
    cmp w4, w1
    ccmp w5, w2, #0, eq
    b.eq 3f
    add x8, x3, #CH_CHAIN
    b 1b
2:  str xzr, [x0, #CH_CHAIN]
    str x0, [x8]
    mov x0, #0
    ret
3:  ldr x4, [x3, #CH_CHAIN]
    str x4, [x0, #CH_CHAIN]
    str x0, [x8]
    str xzr, [x3, #CH_CHAIN]
    mov x0, x3
    ret
FN _world_first
    ADR x8, _world_chunks
    ldp w1, w2, [x0]
    and w3, w1, #(MAP_DIM-1)
    bfi w3, w2, #6, #6
    add x8, x8, x3, lsl #3
    mov x4, x8
1:  ldr x3, [x4]
    cbz x3, 9f
    cmp x3, x0
    b.eq 2f
    add x4, x3, #CH_CHAIN
    b 1b
2:  cmp x4, x8
    b.eq 9f
    ldr x5, [x0, #CH_CHAIN]
    str x5, [x4]
    ldr x5, [x8]
    str x5, [x0, #CH_CHAIN]
    str x0, [x8]
9:  ret

FN _world_insert
    ADR x8, _world_chunks
    ldp w1, w2, [x0]
    and w1, w1, #(MAP_DIM-1)
    bfi w1, w2, #6, #6
    ldr x3, [x8, x1, lsl #3]
    str x0, [x8, x1, lsl #3]
    mov x0, x3
    ret

; _world_remove(w0 cx, w1 cz) -> the chunk, not freed, or NULL if it is not loaded
FN _world_remove
    ADR x8, _world_chunks
    LOOKUP x2, w0, w1, x8, 3, 4, 9f
    and w3, w0, #(MAP_DIM-1)
    bfi w3, w1, #6, #6
    add x8, x8, x3, lsl #3
1:  ldr x3, [x8]
    cmp x3, x2
    b.eq 2f
    add x8, x3, #CH_CHAIN
    b 1b
2:  ldr x3, [x2, #CH_CHAIN]
    str x3, [x8]
    str xzr, [x2, #CH_CHAIN]
    mov x0, x2
    ret
9:  mov x0, #0
    ret

; _chunk_new(w0 cx, w1 cz) -> an empty chunk of _lvl_main, not in the table yet
FN _chunk_new
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w2, w1
    mov w1, w0
    ADR x0, _lvl_main
    bl _lvl_chunk_new
    str x0, [sp, #16]
    bl _dim_here                    ; on a worker that of its job: another level may be in place
    ldr x9, [sp, #16]
    str w0, [x9, #CH_DIM]
    mov x0, x9
    ldp x29, x30, [sp], #32
    ret
.p2align 2
; _lvl_chunk_new(LVL*, w1 cx, w2 cz) -> an empty chunk of that level, not in its table yet
FN _lvl_chunk_new
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str x0, [sp, #24]
    mov x0, #0
    ldp w9, w10, [sp, #16]
    CH_COPY 9, 9, 10
    ADR x1, chunk_air
    MOV32 x2, CH_MAPSIZE
    madd x1, x9, x2, x1
    bl _chunk_map
    cbz x0, 2f
    lsr x9, x0, #14
    str w9, [x0, #CH_MAPPED]
    b 3f
2:  MOV32 x0, CH_SIZE               ; no more mappings: ordinary memory does as well
    bl _rt_alloc
3:  ldp w1, w2, [sp, #16]
    ldr x3, [sp, #24]
    stp w1, w2, [x0]
    str x3, [x0, #CH_LVL]
    ldr w4, [x3, #LVL_DIM]
    str w4, [x0, #CH_DIM]
    ldr w4, [x3, #LVL_FLAGS]
    str w4, [x0, #CH_LFLAGS]
    ldr w3, [x3, #LVL_MINY]
    str w3, [x0, #CH_MAXY]
    dup v0.8h, w3
    add x1, x0, #CH_HEIGHT
    mov w2, #16
1:  stp q0, q0, [x1], #32
    subs w2, w2, #1
    b.ne 1b
    ldp x29, x30, [sp], #32
    ret

; _chunk_map(x0 address, 0 = anywhere, x1 pages of the program's file, x2 bytes) -> address, or 0 and nothing has changed. The pages
; become private copies of those at x1, made one by one when they are written to. All whole pages. What was at x0 is gone. MT.
; For memory nobody has written to: pages replaced after a write leave the count of this process, but the system keeps them until
; the whole chunk goes.
FN _chunk_map
    sub sp, sp, #64
    stp x29, x30, [sp, #48]
    add x29, sp, #48
    str x0, [sp, #24]
    cmp x0, #0
    mov w4, #0x4000                 ; VM_FLAGS_FIXED | VM_FLAGS_OVERWRITE
    csinc w4, w4, wzr, ne           ; or VM_FLAGS_ANYWHERE, 1
    mov x6, x1
    add x9, sp, #32                 ; the protection it has, and may have
    add x10, sp, #36
    stp x9, x10, [sp]
    mov w9, #1                      ; VM_INHERIT_COPY
    str w9, [sp, #16]
    GOT x9, _mach_task_self_
    ldr w0, [x9]
    mov w5, w0
    add x1, sp, #24
    mov x3, #0
    mov w7, #1                      ; copy on write
    bl _vm_remap
    cbnz w0, 8f
    ldr w9, [sp, #32]
    and w9, w9, #3
    cmp w9, #3                      ; read and write, as the section has it
    b.ne 7f
    ldr x0, [sp, #24]
    b 9f
7:  CSTR x0, "chunk pages cannot be written"
    bl _rt_panic
8:  mov x0, #0
9:  ldp x29, x30, [sp, #48]
    add sp, sp, #64
    ret

; _chunk_copy(dst, src, x2 bytes, a multiple of 16): as memcpy, but pages of dst that stay all zero are not written, so a new chunk goes
; on sharing them. For blocks that come in bulk.
FN _chunk_copy
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
1:  cbz x21, 9f
    and x9, x19, #(CH_PAGE-1)
    mov w22, #CH_PAGE
    sub x22, x22, x9                ; to the end of this page of dst
    cmp x22, x21
    csel x22, x22, x21, lo
    mov x3, x20                     ; the source first: a page that is written anyway need not come in twice
    bl Lzeros
    cbnz x4, 2f
    mov x3, x19
    bl Lzeros
    cbz x4, 3f
2:  mov x0, x19
    mov x1, x20
    mov x2, x22
    bl _memcpy
3:  add x19, x19, x22
    add x20, x20, x22
    sub x21, x21, x22
    b 1b
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; x4 = 0 if the x22 bytes at x3 are all zero. Clobbers x3, x5, x6.
Lzeros:
    add x6, x3, x22
1:  ldp x4, x5, [x3], #16
    orr x4, x4, x5
    cbnz x4, 2f
    cmp x3, x6
    b.lo 1b
2:  ret

; _chunk_free(chunk or NULL)
FN _chunk_free
    cbz x0, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ADR x1, _chunk_drop_fn
    ldr x1, [x1]
    cbz x1, 1f
    blr x1
1:  ldr x0, [x19, #CH_SIDE]
    bl _free
    ldr x0, [x19, #CH_BIOMES]
    bl _free
    ldr x0, [x19, #CH_POST]
    bl _free
    ldr x0, [x19, #CH_SNAP]
    bl _chunk_bytes_free
    ldr x20, [x19, #CH_KEPT]
2:  cbz x20, 3f
    mov x0, x20
    ldr x20, [x20, #KE_NEXT]
    bl _free
    b 2b
3:  mov x0, x19
    CH_ISMAPPED 0, 9, 10
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    b.ne 4f
    MOV32 x1, CH_MAPSIZE
    b _munmap
4:  b _rt_free
9:  ret

; _chunk_bytes_free(a CH_SNAP block or NULL)
FN _chunk_bytes_free
    ADR x9, _chunk_nothing
    cmp x0, x9
    b.eq 1f
    b _free
1:  ret

; _chunk_kept(chunk, w1 x, w2 y, w3 z) -> KE* or NULL, x1 = where the pointer to it is. Leaf.
FN _chunk_kept
    add x4, x0, #CH_KEPT
1:  ldr x0, [x4]
    cbz x0, 2f
    ldp w5, w6, [x0, #KE_X]
    ldr w7, [x0, #KE_Z]
    cmp w5, w1
    ccmp w6, w2, #0, eq
    ccmp w7, w3, #0, eq
    b.eq 2f
    mov x4, x0                      ; KE_NEXT is 0
    b 1b
2:  mov x1, x4
    ret

; _chunk_unkeep(chunk, w1 x, w2 y, w3 z): forgets the kept block entity there, if any
FN _chunk_unkeep
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _chunk_kept
    cbz x0, 1f
    ldr x9, [x0, #KE_NEXT]
    str x9, [x1]
    bl _free
1:  ldp x29, x30, [sp], #16
    ret

; _world_get_block(w0 x, w1 y, w2 z) -> state, 0 outside the world or in a missing chunk
FN _world_get_block
    mov w3, w2
    mov w2, w1
    mov w1, w0
    ADR x0, _lvl_main
; _lvl_get(LVL*, w1 x, w2 y, w3 z) -> state id, 0 (air) outside the world or in a missing chunk
FN _lvl_get
    ldp w8, w9, [x0, #LVL_MINY]
    sub w2, w2, w8
    cmp w2, w9
    b.hs 9f
    ldr x8, [x0, #LVL_CHUNKS]
    asr w4, w1, #4
    asr w5, w3, #4
    LOOKUP x9, w4, w5, x8, 6, 7, 9f
    and w0, w1, #15
    bfi w0, w3, #4, #4
    bfi w0, w2, #8, #9
    add x9, x9, #CH_BLOCKS
    ldrh w0, [x9, x0, lsl #1]
    ret
9:  mov w0, #0
    ret

; _world_get_light(w0 x, w1 y, w2 z): _lvl_light of _lvl_main
FN _world_get_light
    mov w3, w2
    mov w2, w1
    mov w1, w0
    ADR x0, _lvl_main
; _lvl_light(LVL*, w1 x, w2 y, w3 z) -> sky<<4 | block. Above the level and in missing chunks 0xF0,
; or 0 in a level without skylight; 0 below a loaded chunk.
FN _lvl_light
    ldp w8, w9, [x0, #LVL_MINY]
    ldr w10, [x0, #LVL_FLAGS]
    sbfx w10, w10, #0, #1
    and w10, w10, #0xF0
    add w11, w8, w9
    cmp w2, w11
    b.ge 9f
    sub w2, w2, w8
    ldr x8, [x0, #LVL_CHUNKS]
    asr w4, w1, #4
    asr w5, w3, #4
    LOOKUP x9, w4, w5, x8, 6, 7, 9f
    tbnz w2, #31, 8f
    and w0, w1, #15
    bfi w0, w3, #4, #4
    bfi w0, w2, #8, #9
    add x9, x9, #(CH_LIGHT >> 12), lsl #12
    add x9, x9, #(CH_LIGHT & 0xfff)
    ldrb w0, [x9, x0]
    ret
8:  mov w0, #0
    ret
9:  mov w0, w10
    ret

; _world_set_block(w0 x, w1 y, w2 z, w3 state): _lvl_put on _lvl_main
FN _world_set_block
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, w0
    ADR x0, _lvl_main
; _lvl_put(LVL*, w1 x, w2 y, w3 z, w4 state) -> old state, or -1 outside the level, in a missing chunk or
; for an invalid state. Writes the block, heights and dirty flags, nothing else. Setting the state that is
; already there changes and marks nothing.
FN _lvl_put
    ldp w17, w9, [x0, #LVL_MINY]    ; w17 = lowest y
    sub w10, w2, w17                ; w10 = layer
    cmp w10, w9
    b.hs 9f
    ADR x11, _st_count
    ldr w11, [x11]
    cmp w4, w11
    b.hs 9f
    ldr x8, [x0, #LVL_CHUNKS]
    lsr w0, w9, #4                  ; w0 = sections
    asr w5, w1, #4
    asr w6, w3, #4
    LOOKUP x7, w5, w6, x8, 11, 12, 9f

    and w12, w1, #15
    bfi w12, w3, #4, #4             ; w12 = column
    add x9, x7, #CH_BLOCKS
    add x9, x9, x10, lsl #9
    add x13, x9, x12, lsl #1        ; x13 = the block, x9 = its layer
    ldrh w11, [x13]
    cmp w11, w4
    b.eq 8f
    strh w4, [x13]
    str w11, [sp, #-16]!            ; the result
    mov w11, #1
    str w11, [x7, #CH_MODIFIED]

    ; Column height: raised by a block that dims light, lowered when the top one went away
    ADR x16, _st_fast
    ldr x16, [x16]
    add x11, x7, x12, lsl #1
    ldrsh w14, [x11, #CH_HEIGHT]
    add w15, w2, #1                 ; w15 = y just above the block
    ldr w12, [x16, w4, uxtw #2]
    ldr w2, [sp]                    ; old state. The world y is now in w15 as y + 1.
    ldr w2, [x16, w2, uxtw #2]
    eor w2, w2, w12
    ubfx w2, w2, #(8*FS_LIGHT), #8  ; only emission and dampening affect the light solver
    tst w12, #15
    b.eq 1f
    cmp w15, w14
    b.le 3f
    mov w14, w15
    b 2f
1:  cmp w15, w14
    b.ne 3f
    TOP_OPAQUE w14, x13, x16, w17, 12
2:  strh w14, [x11, #CH_HEIGHT]

    ; The same for the highest non-air block of the chunk
3:  ldr w14, [x7, #CH_MAXY]
    cbz w4, 4f
    cmp w15, w14
    csel w14, w15, w14, gt
    b 5f
4:  cmp w15, w14
    b.ne 5f
    TOP_LAYER w14, x9, w17, 12
5:  str w14, [x7, #CH_MAXY]

    ; w9 = bits of the section and of the one above or below when the block touches it
    lsr w11, w10, #4
    mov w12, #1
    lsl w9, w12, w11
    lsl w12, w12, w0
    sub w12, w12, #1                ; all sections
    and w11, w10, #15
    cbnz w11, 1f
    orr w9, w9, w9, lsr #1
1:  cmp w11, #15
    b.ne 2f
    orr w9, w9, w9, lsl #1
    and w9, w9, w12

    ; Pack the distances to the nearest block in the three chunks on each axis, one byte each.
    ; From local coordinate i these are i+1, 0 and 16-i, including at negative world coordinates.
2:  and w4, w1, #15
    and w7, w3, #15
    mov w16, #16
    sub w17, w16, w4
    sub w16, w16, w7
    add w4, w4, #1
    add w7, w7, #1
    orr w4, w4, w17, lsl #16
    orr w7, w7, w16, lsl #16

    ; Only direct sky can travel without loss, straight down the edited column. Every horizontal
    ; step costs at least one level out of 15. Mesh neighbours are at most one step on each axis.
    cmp w2, #0
    mov w1, #14
    mov w3, #2
    csel w1, w3, w1, eq
    mov w11, #-1                    ; dz
3:  uxtb w0, w7                     ; z distance for this row
    mov w10, w4
    mov w12, #-1                    ; dx
4:  add w13, w0, w10, uxtb          ; minimum horizontal steps to this chunk
    cmp w13, w1
    b.hi 5f
    add w13, w5, w12
    add w14, w6, w11
    LOOKUP x15, w13, w14, x8, 16, 17, 5f
    cbz w2, Lput_mesh               ; preserve any previous light request
    mov w16, #1
    str w16, [x15, #CH_LDIRTY]
Lput_mesh:
    orr w16, w0, w10
    tst w16, #0xfe                  ; both distances must be 0 or 1
    b.ne 5f
    ldr w16, [x15, #CH_DIRTY]
    orr w16, w16, w9
    str w16, [x15, #CH_DIRTY]
5:  lsr w10, w10, #8
    add w12, w12, #1
    cmp w12, #1
    b.le 4b
    lsr w7, w7, #8
    add w11, w11, #1
    cmp w11, #1
    b.le 3b
    ldr w0, [sp], #16
    ret
8:  mov w0, w11
    ret
9:  mov w0, #-1
    ret

; _chunk_rescan(chunk): recomputes CH_HEIGHT and CH_MAXY from the blocks
FN _chunk_rescan
    ADR x8, _st_fast
    ldr x8, [x8]
    ADR x9, _lvl_main
    ldr x10, [x0, #CH_LVL]
    cmp x10, #0
    csel x9, x9, x10, eq
    ldp w9, w10, [x9, #LVL_MINY]    ; w9 = lowest y
    add w1, w9, w10
    add x2, x0, #CH_BLOCKS
    sub w10, w10, #1
    add x2, x2, x10, lsl #9         ; the top layer
    TOP_LAYER w1, x2, w9, 3
    str w1, [x0, #CH_MAXY]
    ; Each column starts below the highest non-air block of the chunk. For an empty chunk x2 points
    ; below the first layer, but then nothing is read.
    add x4, x0, #CH_HEIGHT
    mov w5, #256
1:  mov w6, w1
    mov x7, x2
    TOP_OPAQUE w6, x7, x8, w9, 3
    strh w6, [x4], #2
    add x2, x2, #2
    subs w5, w5, #1
    b.ne 1b
    ret

; _world_neighbors(w0 cx, w1 cz, chunk *out[9]) -> 1 if all nine exist and are at least
; CS_GENERATED. out[(dz+1)*3+(dx+1)] is always filled, with NULL for a missing chunk.
FN _world_neighbors
    ADR x8, _world_chunks
    mov w3, #1                      ; result
    mov w4, #-1                     ; dz
1:  mov w5, #-1                     ; dx
2:  add w6, w0, w5
    add w7, w1, w4
    LOOKUP x9, w6, w7, x8, 10, 11, 3f
    ldr w10, [x9, #CH_STATE]
    cmp w10, #CS_GENERATED
    csel w3, w3, wzr, hs
    b 4f
3:  mov x9, #0
    mov w3, #0
4:  str x9, [x2], #8
    add w5, w5, #1
    cmp w5, #1
    b.le 2b
    add w4, w4, #1
    cmp w4, #1
    b.le 1b
    mov w0, w3
    ret

; What is a level's own: {address, bytes}, ended by 0. _dim_enter exchanges it, so no worker may use it. Time,
; weather, difficulty and seed are shared; LVL_MINY and LVL_HEIGHT are the same in all levels of ours, and jobs read them
.section __DATA,__const
.p2align 3
.globl _world_level
_world_level:
    .quad _world_chunks, MAP_DIM*MAP_DIM*8
    .quad _lvl_main+LVL_DIM, 4
    .quad _lvl_main+LVL_FLAGS, 4
    .quad _lvl_main+LVL_RNG, 32
    .quad _lvl_main+LVL_ENTS, 8 + (1 << 32)        ; allocated, and goes with the level
    .quad _lvl_main+LVL_DMINY, LVL_SCALE+8-LVL_DMINY
    .quad 0
.text
