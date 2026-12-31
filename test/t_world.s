; Chunk table, block access, heights and dirty marks against values worked out by hand.
;   tools/t.sh world blocks pack
.include "test.inc"
.include "testold.inc"

.zerofill __DATA,__bss,grid,25*8,3      ; 5x5 chunks around the one under test, by dz then dx
.zerofill __DATA,__bss,heights,512,4
.zerofill __DATA,__bss,shadow,98304,4
.zerofill __DATA,__bss,now_old,98304,4

.section __TEXT,__const
.p2align 2
; Dirty marks. Local x, y, local z of the block, section bits, then which of the nine chunks get
; them, in _world_neighbors order: north-west, north, north-east, west, centre, ...
.macro D x, y, z, bits, c0, c1, c2, c3, c4, c5, c6, c7, c8
    .long \x, \y, \z, \bits
    .byte \c0, \c1, \c2, \c3, \c4, \c5, \c6, \c7, \c8, 0, 0, 0
.endm
dirty_rows:
    ; inside: only this section
    D 8, 8, 8,       0x000010,  0,0,0, 0,1,0, 0,0,0
    D 1, 1, 1,       0x000010,  0,0,0, 0,1,0, 0,0,0
    D 14, 14, 14,    0x000010,  0,0,0, 0,1,0, 0,0,0
    ; sides
    D 0, 8, 8,       0x000010,  0,0,0, 1,1,0, 0,0,0
    D 15, 8, 8,      0x000010,  0,0,0, 0,1,1, 0,0,0
    D 8, 8, 0,       0x000010,  0,1,0, 0,1,0, 0,0,0
    D 8, 8, 15,      0x000010,  0,0,0, 0,1,0, 0,1,0
    ; vertical edges
    D 0, 8, 0,       0x000010,  1,1,0, 1,1,0, 0,0,0
    D 15, 8, 0,      0x000010,  0,1,1, 0,1,1, 0,0,0
    D 0, 8, 15,      0x000010,  0,0,0, 1,1,0, 1,1,0
    D 15, 8, 15,     0x000010,  0,0,0, 0,1,1, 0,1,1
    ; section borders: y=0 is the bottom of section 4, y=15 its top
    D 8, 0, 8,       0x000018,  0,0,0, 0,1,0, 0,0,0
    D 8, 15, 8,      0x000030,  0,0,0, 0,1,0, 0,0,0
    D 8, -1, 8,      0x000018,  0,0,0, 0,1,0, 0,0,0
    D 8, -48, 8,     0x000003,  0,0,0, 0,1,0, 0,0,0
    D 8, -49, 8,     0x000003,  0,0,0, 0,1,0, 0,0,0
    ; world bottom and top have no section beyond
    D 8, -64, 8,     0x000001,  0,0,0, 0,1,0, 0,0,0
    D 8, 319, 8,     0x800000,  0,0,0, 0,1,0, 0,0,0
    D 8, 304, 8,     0xC00000,  0,0,0, 0,1,0, 0,0,0
    D 8, 303, 8,     0xC00000,  0,0,0, 0,1,0, 0,0,0
    ; horizontal edges and the eight corners of a section
    D 0, 0, 8,       0x000018,  0,0,0, 1,1,0, 0,0,0
    D 8, 15, 15,     0x000030,  0,0,0, 0,1,0, 0,1,0
    D 0, 0, 0,       0x000018,  1,1,0, 1,1,0, 0,0,0
    D 15, 0, 0,      0x000018,  0,1,1, 0,1,1, 0,0,0
    D 0, 0, 15,      0x000018,  0,0,0, 1,1,0, 1,1,0
    D 15, 0, 15,     0x000018,  0,0,0, 0,1,1, 0,1,1
    D 0, 15, 0,      0x000030,  1,1,0, 1,1,0, 0,0,0
    D 15, 15, 0,     0x000030,  0,1,1, 0,1,1, 0,0,0
    D 0, 15, 15,     0x000030,  0,0,0, 1,1,0, 1,1,0
    D 15, 15, 15,    0x000030,  0,0,0, 0,1,1, 0,1,1
    D 0, -64, 0,     0x000001,  1,1,0, 1,1,0, 0,0,0
top_corner:
    D 15, 319, 15,   0x800000,  0,0,0, 0,1,1, 0,1,1
dirty_end:
; Edits at the same top corner. New state, clear previous marks first, expected light request.
light_edits:
    .long B_GLASS, 1, 0             ; transparent, but the top of the chunk changes
    .long B_AIR,   1, 0
    .long B_TORCH, 1, 1             ; only emission changes
    .long B_AIR,   1, 1
    .long B_WATER, 1, 1             ; only dampening changes
    .long B_STONE, 1, 1
    .long B_DIRT,  0, 1             ; keep the request for the previous edit
    .long B_STONE, 1, 0             ; a new mesh and save, same light
light_edits_end:
; Centre chunks for the runs above: plain, negative, and across the wrap of the table
.zerofill __DATA,__bss,three,24,3
centres: .long 0, 0, -1, -1, 63, -64, -1875000, 1874999
centres_end:

; Edits of chunk (-2,3), which starts empty: local x, y, local z, id,
; then the old id, the height of that column and CH_MAXY afterwards
height_rows:
    .long 3, -20, 4, B_STONE,        B_AIR,   -19, -19
    .long 3, 10, 4, B_GLASS,         B_AIR,   -19, 11       ; opacity 0: only MAXY
    .long 3, 12, 4, B_WATER,         B_AIR,   13, 13        ; opacity 1 counts
    .long 3, 12, 4, B_AIR,           B_WATER, -19, 11       ; falls past the glass
    .long 3, 12, 4, B_TORCH,         B_AIR,   -19, 13
    .long 3, 12, 4, B_STONE,         B_TORCH, 13, 13
    .long 3, 12, 4, B_STONE,         B_STONE, 13, 13        ; no change
    .long 9, 12, 9, B_STONE,         B_AIR,   13, 13        ; second column, same top
    .long 3, 12, 4, B_GLASS,         B_STONE, -19, 13       ; opaque to clear
    .long 3, 12, 4, B_AIR,           B_GLASS, -19, 13       ; the other column still holds MAXY
    .long 9, 12, 9, B_AIR,           B_STONE, -64, 11       ; its column is empty now
    .long 3, 10, 4, B_AIR,           B_GLASS, -19, -19
    .long 3, -30, 4, B_DIRT,         B_AIR,   -19, -19      ; below the top
    .long 3, -30, 4, B_AIR,          B_DIRT,  -19, -19
    .long 3, -64, 4, B_BEDROCK,      B_AIR,   -19, -19
    .long 3, -20, 4, B_AIR,          B_STONE, -63, -63
    .long 3, -64, 4, B_AIR,          B_BEDROCK, -64, -64    ; empty again
    .long 15, 319, 15, B_STONE,      B_AIR,   320, 320
    .long 0, -64, 0, B_LAVA,         B_AIR,   -63, 320
    .long 15, 319, 15, B_OAK_LEAVES, B_STONE, 320, 320
    .long 15, 319, 15, B_SHORT_GRASS, B_OAK_LEAVES, -64, 320
    .long 15, 319, 15, B_AIR,        B_SHORT_GRASS, -64, -63 ; scans the whole world height
    .long 0, -64, 0, B_OAK_SLAB,     B_LAVA,  -64, -63      ; slab lets light pass
    .long 0, -64, 0, B_AIR,          B_OAK_SLAB, -64, -64
height_end:

; Positions outside the world, y only
bad_y:  .long -65, 320, 384, -2147483648, 2147483647
bad_y_end:
.text

; Replaces the 5x5 grid of chunks: (w0 cx, w1 cz) of the middle one
new_grid:
    ENTER
    mov w19, w0
    mov w20, w1
    ADR x21, grid
    ; Remove the entire old grid first. When two grids overlap, removing an old
    ; coordinate after inserting its replacement would remove the new chunk.
    mov w22, #25
Lgrid_free:
    ldr x24, [x21], #8
    cbz x24, Lgrid_next
    ldp w0, w1, [x24]
    bl _world_remove
    mov x0, x24
    bl _chunk_free
Lgrid_next:
    subs w22, w22, #1
    b.ne Lgrid_free
    ADR x21, grid
    mov w22, #-2
1:  mov w23, #-2
2:  add w0, w19, w23
    add w1, w20, w22
    bl _chunk_new
    str x0, [x21], #8
    bl _world_insert
    add w23, w23, #1
    cmp w23, #2
    b.le 2b
    add w22, w22, #1
    cmp w22, #2
    b.le 1b
    LEAVE

; Clears the marks of all 25 chunks
clear_marks:
    ADR x9, grid
    mov w10, #25
1:  ldr x11, [x9], #8
    str wzr, [x11, #CH_DIRTY]
    str wzr, [x11, #CH_LDIRTY]
    str wzr, [x11, #CH_MODIFIED]
    subs w10, w10, #1
    b.ne 1b
    ret

; Reference light mask for a local (w0 x, w1 z). Visit every column a level 15
; source can reach, marking the chunk of each one in the 5x5 grid.
light_mask:
    mov w2, #0
    mov w3, #-14                    ; dz
1:  add w4, w1, w3
    add w4, w4, #32
    lsr w4, w4, #4
    add w4, w4, w4, lsl #2          ; grid row * 5
    cmp w3, #0
    cneg w5, w3, lt
    sub w5, w5, #14                 ; first dx = |dz| - 14
    neg w6, w5                      ; last dx
2:  add w7, w0, w5
    add w7, w7, #32
    add w7, w4, w7, lsr #4
    mov w8, #1
    lsl w8, w8, w7
    orr w2, w2, w8
    add w5, w5, #1
    cmp w5, w6
    b.le 2b
    add w3, w3, #1
    cmp w3, #14
    b.le 1b
    mov w0, w2
    ret

; Checks the marks of all 25 chunks. x0 = dirty row, or NULL for "nothing marked". x1 = index.
check_marks:
    mov w2, #1
check_marks_light:                  ; w2 = expect light within reach of this edit
    ENTER
    mov x19, x0
    mov x20, x1
    mov w28, #0
    cbz x19, 4f
    cbz w2, 4f
    ldr w0, [x19]
    ldr w1, [x19, #8]
    bl light_mask
    mov w28, w0
4:  ADR x21, grid
    mov w22, #0                     ; dz+2
1:  mov w23, #0                     ; dx+2
2:  ldr x24, [x21], #8
    mov w25, #0                     ; expected DIRTY
    and w26, w28, #1                ; expected LDIRTY
    lsr w28, w28, #1
    mov w27, #0                     ; expected MODIFIED
    cbz x19, 3f
    sub w9, w22, #1                 ; index among the nine
    sub w10, w23, #1
    cmp w9, #3
    ccmp w10, #3, #2, lo
    b.hs 3f
    add w9, w9, w9, lsl #1
    add w9, w9, w10
    cmp w9, #4
    cset w27, eq
    add x10, x19, #16
    ldrb w10, [x10, w9, uxtw]
    ldr w25, [x19, #12]
    cmp w10, #0
    csel w25, w25, wzr, ne
3:  ldr w9, [x24, #CH_DIRTY]
    cmp w9, w25
    cset x0, eq
    CHECK "CH_DIRTY", x20
    ldr w9, [x24, #CH_LDIRTY]
    cmp w9, w26
    cset x0, eq
    CHECK "CH_LDIRTY", x20
    ldr w9, [x24, #CH_MODIFIED]
    cmp w9, w27
    cset x0, eq
    CHECK "CH_MODIFIED", x20
    add w23, w23, #1
    cmp w23, #5
    b.ne 2b
    add w22, w22, #1
    cmp w22, #5
    b.ne 1b
    LEAVE

; Every row for one centre chunk (w0, w1): place stone, then remove it
test_dirty:
    ENTER
    lsl w19, w0, #4
    lsl w20, w1, #4
    bl new_grid
    ADR x21, dirty_rows
    mov x22, #0
1:  ldp w23, w24, [x21]
    ldr w25, [x21, #8]
    add w23, w23, w19
    add w25, w25, w20
    mov w26, #B_STONE
2:  bl clear_marks
    mov w0, w23
    mov w1, w24
    mov w2, w25
    mov w3, w26
    CKCALL _o_set
    eor w9, w26, #B_STONE           ; placing finds air, removing finds stone
    cmp w0, w9
    cset x0, eq
    CHECK "old id", x22
    mov x0, x21
    mov x1, x22
    bl check_marks
    mov w0, w23
    mov w1, w24
    mov w2, w25
    CKCALL _o_get
    cmp w0, w26
    cset x0, eq
    CHECK "reads back", x22
    ; the same block again: nothing to do
    bl clear_marks
    mov w0, w23
    mov w1, w24
    mov w2, w25
    mov w3, w26
    CKCALL _o_set
    cmp w0, w26
    cset x0, eq
    CHECK "same id", x22
    mov x0, #0
    mov x1, x22
    bl check_marks
    cmp w26, #B_STONE
    mov w26, #B_AIR
    b.eq 2b
    add x22, x22, #1
    add x21, x21, #28
    ADR x9, dirty_end
    cmp x21, x9
    b.ne 1b
    LEAVE

; Every column in a negative chunk, including axial and diagonal distances
; 14 (last lit block) and 15 (dark). The last two edits accumulate across corners.
test_light_reach:
    ENTER
    mov w0, #-1
    mov w1, #-2
    bl new_grid
    mov w19, #0
1:  bl clear_marks
    and w20, w19, #15
    lsr w21, w19, #4
    sub w0, w20, #16
    mov w1, #8
    sub w2, w21, #32
    mov w3, #B_GLOWSTONE
    CKCALL _o_set
    cmp w0, #B_AIR
    cset x0, eq
    CHECK "column was air", x19
    mov w0, w20
    mov w1, w21
    bl light_mask
    mov w22, w0
    bl check_reach
    add w19, w19, #1
    cmp w19, #256
    b.ne 1b
    ; Leave the south-east request pending, then remove the north-west source.
    mov w0, #-16
    mov w1, #8
    mov w2, #-32
    mov w3, #B_AIR
    CKCALL _o_set
    mov w0, #0
    mov w1, #0
    bl light_mask
    orr w22, w22, w0
    bl check_reach
    LEAVE

; w19 = column index, w22 = expected grid mask
check_reach:
    ENTER
    ADR x20, grid
    mov w21, #0
1:  ldr x9, [x20], #8
    ldr w9, [x9, #CH_LDIRTY]
    and w10, w22, #1
    cmp w9, w10
    cset x0, eq
    CHECK "light reach", x19
    lsr w22, w22, #1
    add w21, w21, #1
    cmp w21, #25
    b.ne 1b
    LEAVE

test_light_edits:
    ENTER
    mov w0, #0
    mov w1, #0
    bl new_grid
    ADR x19, light_edits
    mov x20, #0
1:  ldr w9, [x19, #4]
    cbz w9, 2f
    bl clear_marks
2:  mov w0, #15
    mov w1, #319
    mov w2, #15
    ldr w3, [x19]
    CKCALL _o_set
    ADR x0, top_corner
    mov x1, x20
    ldr w2, [x19, #8]
    bl check_marks_light
    ADR x0, grid
    ldr x0, [x0, #12*8]
    mov x1, x20
    bl check_rescan
    add x20, x20, #1
    add x19, x19, #12
    ADR x9, light_edits_end
    cmp x19, x9
    b.ne 1b
    LEAVE

; Rescans the chunk x0 and checks that nothing changes. x1 = index
check_rescan:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x0, heights
    add x1, x19, #CH_HEIGHT
    mov x2, #512
    bl _memcpy
    ldr w21, [x19, #CH_MAXY]
    mov x0, x19
    CKCALL _chunk_rescan
    ldr w9, [x19, #CH_MAXY]
    cmp w9, w21
    cset x0, eq
    CHECK "MAXY equals a rescan", x20
    ADR x0, heights
    add x1, x19, #CH_HEIGHT
    mov x2, #512
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "heights equal a rescan", x20
    LEAVE

test_heights:
    ENTER
    mov w0, #-2
    mov w1, #3
    bl _chunk_new
    mov x19, x0
    bl _world_insert
    ADR x20, height_rows
    mov x21, #0
1:  ldp w0, w1, [x20]
    ldp w2, w3, [x20, #8]
    bfi w22, w0, #0, #4             ; column number
    bfi w22, w2, #4, #28
    sub w0, w0, #32                 ; chunk x -2, z 3
    add w2, w2, #48
    CKCALL _o_set
    ldp w9, w23, [x20, #16]
    cmp w0, w9
    cset x0, eq
    CHECK "height row: old id", x21
    add x9, x19, w22, uxtw #1
    ldrsh w9, [x9, #CH_HEIGHT]
    cmp w9, w23
    cset x0, eq
    CHECK "CH_HEIGHT", x21
    ldr w9, [x19, #CH_MAXY]
    ldr w10, [x20, #24]
    cmp w9, w10
    cset x0, eq
    CHECK "CH_MAXY", x21
    mov x0, x19
    mov x1, x21
    bl check_rescan
    add x21, x21, #1
    add x20, x20, #28
    ADR x9, height_end
    cmp x20, x9
    b.ne 1b
    mov w0, #-2
    mov w1, #3
    bl _world_remove
    bl _chunk_free
    LEAVE

; Rescan of blocks written straight into memory, over garbage heights
test_rescan:
    ENTER
    mov w0, #0
    mov w1, #0
    bl _chunk_new
    mov x19, x0
    add x0, x19, #CH_HEIGHT
    mov w1, #0x5a
    mov x2, #512
    bl _memset
    str wzr, [x19, #CH_MAXY]
    add x9, x19, #CH_BLOCKS
    OLDST 10, B_STONE
    strh w10, [x9]                  ; x 0, y -64, z 0
    MOV32 x11, 98303                ; x 15, y 319, z 15: a torch over nothing
    OLDST 12, B_TORCH
    strh w12, [x9, x11, lsl #1]
    MOV32 x11, (100*256+2*16+7)     ; x 7, y 36, z 2: leaves
    OLDST 12, B_OAK_LEAVES
    strh w12, [x9, x11, lsl #1]
    mov x0, x19
    CKCALL _chunk_rescan
    ldr w9, [x19, #CH_MAXY]
    cmp w9, #320
    cset x0, eq
    CHECK "rescan MAXY", #0
    mov x20, #0
1:  mov w10, #-64
    mov w11, #-63
    mov w12, #37
    cmp x20, #0
    csel w10, w11, w10, eq
    cmp x20, #39
    csel w10, w12, w10, eq
    add x9, x19, x20, lsl #1
    ldrsh w9, [x9, #CH_HEIGHT]
    cmp w9, w10
    cset x0, eq
    CHECK "rescan heights", x20
    add x20, x20, #1
    cmp x20, #256
    b.ne 1b
    mov x0, x19
    bl _chunk_free
    LEAVE

; Chunk table and _chunk_new
test_table:
    ENTER 80
.macro WANT what, value
    cmp x0, \value
    cset x0, eq
    CHECK "\what", #0
.endm
    mov w0, #-5
    mov w1, #7
    CKCALL _world_get_chunk
    WANT "empty slot", #0
    mov w0, #-5
    mov w1, #7
    CKCALL _world_remove
    WANT "remove from an empty slot", #0
    mov w0, #-5
    mov w1, #7
    CKCALL _chunk_new
    mov x19, x0
    ldp w9, w10, [x19]
    cmn w9, #5
    ccmp w10, #7, #0, eq
    cset x0, eq
    CHECK "new chunk position", #0
    ; Everything else is 0, except for CH_LVL, CH_LFLAGS and that all heights are -64
    ldr x9, [x19, #CH_LVL]
    ADR x10, _lvl_main
    cmp x9, x10
    cset x0, eq
    CHECK "new chunk level", #0
    str xzr, [x19, #CH_LVL]
    ldr w9, [x19, #CH_LFLAGS]
    ldr w10, [x10, #LVL_FLAGS]
    str wzr, [x19, #CH_LFLAGS]
    ldr w21, [x19, #CH_MAPPED]      ; its own address, which _chunk_free needs again
    str wzr, [x19, #CH_MAPPED]
    cmp w9, w10
    ccmp w9, #1, #0, eq
    cset x0, eq
    CHECK "new chunk flags of the level", #0
    mov w20, #0
    mov x9, #8
    MOV32 x11, CH_SIZE
1:  ldrb w10, [x19, x9]
    orr w20, w20, w10
    add x9, x9, #1
    cmp x9, #CH_MAXY
    b.ne 2f
    mov x9, #CH_BIOME
2:  cmp x9, x11
    b.ne 1b
    cmp w20, #0
    cset x0, eq
    CHECK "new chunk zeroed", #0
    str w21, [x19, #CH_MAPPED]
    ldr w20, [x19, #CH_MAXY]
    cmn w20, #64
    cset x20, eq
    mov x9, #0
3:  add x10, x19, x9, lsl #1
    ldrsh w10, [x10, #CH_HEIGHT]
    cmn w10, #64
    csel x20, x20, xzr, eq
    add x9, x9, #1
    cmp x9, #256
    b.ne 3b
    mov x0, x20
    CHECK "new chunk heights", #0
    mov x0, x19
    CKCALL _world_insert
    WANT "insert into an empty slot", #0
    ADR x9, _world_chunks           ; slot (7<<6)|(-5&63) = 507
    ldr x0, [x9, #507*8]
    WANT "slot number", x19
    mov w0, #-5
    mov w1, #7
    CKCALL _world_get_chunk
    WANT "get", x19
    mov w0, #59                     ; the same slot, another chunk
    mov w1, #7
    CKCALL _world_get_chunk
    WANT "alias in x", #0
    mov w0, #-5
    mov w1, #-57
    CKCALL _world_get_chunk
    WANT "alias in z", #0
    mov w0, #59
    mov w1, #7
    CKCALL _world_remove
    WANT "remove an alias", #0
    mov w0, #7
    mov w1, #-5
    CKCALL _world_get_chunk
    WANT "x and z swapped", #0
    mov w0, #59
    mov w1, #7
    bl _chunk_new
    mov x20, x0
    CKCALL _world_insert
    WANT "insert returns the displaced chunk", x19
    mov w0, #-5
    mov w1, #7
    CKCALL _world_get_chunk
    WANT "displaced", #0
    mov w0, #59
    mov w1, #7
    CKCALL _world_remove
    WANT "remove", x20
    mov w0, #59
    mov w1, #7
    CKCALL _world_get_chunk
    WANT "removed", #0
    mov x0, x19
    CKCALL _chunk_free
    mov x0, x20
    CKCALL _chunk_free

    ; Three in one slot, each taken out first, in the middle and last
    mov x23, #0                     ; the first to go
61: mov x22, #0
62: add w0, w22, w22, lsl #1        ; -5, 187, 379
    lsl w0, w0, #6
    sub w0, w0, #5
    mov w1, #7
    bl _chunk_new
    ADR x9, three
    str x0, [x9, x22, lsl #3]
    CKCALL _world_add
    WANT "a new place", #0
    add x22, x22, #1
    cmp x22, #3
    b.ne 62b
    mov x24, #0                     ; how many are gone
63: mov x22, #0
64: add w0, w22, w22, lsl #1
    lsl w0, w0, #6
    sub w0, w0, #5
    mov w1, #7
    CKCALL _world_get_chunk
    ADR x9, three
    ldr x9, [x9, x22, lsl #3]
    WANT "each of three", x9
    add x22, x22, #1
    cmp x22, #3
    b.ne 64b
    cmp x24, #3
    b.eq 65f
    add x22, x23, x24
    mov x9, #3
    udiv x10, x22, x9
    msub x22, x10, x9, x22
    add w0, w22, w22, lsl #1
    lsl w0, w0, #6
    sub w0, w0, #5
    mov w1, #7
    CKCALL _world_remove
    ADR x9, three
    ldr x20, [x9, x22, lsl #3]
    str xzr, [x9, x22, lsl #3]
    WANT "taken out", x20
    ldr x0, [x20, #CH_CHAIN]
    WANT "with nothing on it", #0
    mov x0, x20
    CKCALL _chunk_free
    add x24, x24, #1
    b 63b
65: add x23, x23, #1
    cmp x23, #3
    b.ne 61b

    ; Neighbours, around the wrap of the table
    mov w0, #64
    mov w1, #-1
    bl new_grid
    ADR x21, grid
    mov x22, #0
4:  ldr x9, [x21, x22, lsl #3]
    mov w10, #CS_GENERATED
    str w10, [x9, #CH_STATE]
    add x22, x22, #1
    cmp x22, #25
    b.ne 4b
    mov w0, #64
    mov w1, #-1
    mov x2, sp
    CKCALL _world_neighbors
    WANT "all nine ready", #1
    ; the nine are at 6,7,8, 11,12,13, 16,17,18 of the 5x5 grid
    mov x22, #0
5:  mov x9, #3
    udiv x10, x22, x9
    msub x11, x10, x9, x22
    add x10, x10, x10, lsl #2
    add x10, x10, x11
    add x10, x10, #6
    ldr x9, [x21, x10, lsl #3]
    ldr x10, [sp, x22, lsl #3]
    cmp x9, x10
    cset x0, eq
    CHECK "neighbour order", x22
    add x22, x22, #1
    cmp x22, #9
    b.ne 5b
    ldr x9, [x21, #18*8]
    mov w10, #CS_GENERATING
    str w10, [x9, #CH_STATE]
    mov w0, #64
    mov w1, #-1
    mov x2, sp
    CKCALL _world_neighbors
    WANT "one still generating", #0
    ldr x9, [x21, #18*8]
    mov w10, #CS_LIT
    str w10, [x9, #CH_STATE]
    mov w0, #64
    mov w1, #-1
    mov x2, sp
    CKCALL _world_neighbors
    WANT "lit counts", #1
    mov w0, #63                     ; take the north-west one out
    mov w1, #-2
    bl _world_remove
    mov x23, x0
    mov w0, #64
    mov w1, #-1
    mov x2, sp
    CKCALL _world_neighbors
    WANT "one missing", #0
    ldr x0, [sp]
    WANT "missing one is NULL", #0
    ldr x9, [sp, #64]
    ldr x10, [x21, #18*8]
    cmp x9, x10
    cset x0, eq
    CHECK "the others are filled", #0
    mov x0, x23
    bl _world_insert
    LEAVE

; Raw positions in memory, the light byte and everything outside
test_access:
    ENTER
    mov w0, #0
    mov w1, #0
    bl new_grid
    ADR x19, grid
.macro PUT x, y, z, id, slot, index
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    mov w3, #\id
    movk x0, #0xdead, lsl #48
    movk x1, #0xdead, lsl #48
    movk x2, #0xdead, lsl #48
    movk x3, #0xdead, lsl #48
    CKCALL _o_set
    ldr x20, [x19, #\slot*8]
    MOV32 x21, \index
    add x9, x20, #CH_BLOCKS
    ldrh w9, [x9, x21, lsl #1]
    OLDST 10, \id
    cmp w9, w10
    cset x0, eq
    CHECK "block position", x21
    MOV32 x9, CH_LIGHT
    add x9, x9, x21
    mov w10, #0x5c
    strb w10, [x20, x9]
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    movk x0, #0xdead, lsl #48
    movk x1, #0xdead, lsl #48
    movk x2, #0xdead, lsl #48
    CKCALL _world_get_light
    cmp w0, #0x5c
    cset x0, eq
    CHECK "light position", x21
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    movk x0, #0xdead, lsl #48
    movk x1, #0xdead, lsl #48
    movk x2, #0xdead, lsl #48
    CKCALL _o_get
    cmp w0, #\id
    cset x0, eq
    CHECK "block value", x21
.endm
    PUT 0, -64, 0, B_STONE, 12, 0
    PUT -1, -64, -1, B_DIRT, 6, 255
    PUT 0, 319, 0, B_SAND, 12, 98048
    PUT 15, 319, 15, B_PUMPKIN, 12, 98303
    PUT -14, 5, 17, B_CLAY, 16, 17682       ; (69<<8)|(1<<4)|2
    PUT -16, 0, -17, B_ICE, 1, 16624        ; chunk -1,-2: (64<<8)|(15<<4)|0

    ; Outside the world: nothing is written, read or marked
    bl clear_marks
    ADR x22, bad_y
1:  mov w0, #3
    ldr w1, [x22]
    mov w2, #3
    mov w3, #B_STONE
    CKCALL _o_set
    cmn w0, #1
    cset x0, eq
    CHECK "set outside", x22
    mov w0, #3
    ldr w1, [x22]
    mov w2, #3
    CKCALL _o_get
    cmp w0, #0
    cset x0, eq
    CHECK "get outside", x22
    mov w0, #3
    ldr w1, [x22]
    mov w2, #3
    CKCALL _world_get_light
    ldr w9, [x22], #4
    mov w10, #0xF0
    cmp w9, #0
    csel w10, w10, wzr, ge          ; above: full sky, below: dark
    cmp w0, w10
    cset x0, eq
    CHECK "light outside", x22
    ADR x9, bad_y_end
    cmp x22, x9
    b.ne 1b
    ; Missing chunk: x 48 is chunk 3, outside the grid
.macro MISSING x, z
    MOV32 w0, \x
    mov w1, #10
    MOV32 w2, \z
    mov w3, #B_STONE
    CKCALL _o_set
    cmn w0, #1
    cset x0, eq
    CHECK "set in a missing chunk", #0
    MOV32 w0, \x
    mov w1, #10
    MOV32 w2, \z
    CKCALL _o_get
    cmp w0, #0
    cset x0, eq
    CHECK "get in a missing chunk", #0
    MOV32 w0, \x
    mov w1, #10
    MOV32 w2, \z
    CKCALL _world_get_light
    cmp w0, #0xF0
    cset x0, eq
    CHECK "light in a missing chunk", #0
.endm
    MISSING 48, 0
    MISSING 1024, 0                 ; shares slot 0,0
    MISSING 0, -1024
    MISSING 0x7fffffff, 0x80000000
    ; Invalid ids
    mov w0, #3
    mov w1, #3
    mov w2, #3
    mov w3, #40000
    CKCALL _world_set_block
    cmn w0, #1
    cset x0, eq
    CHECK "invalid id", #0
    mov w0, #3
    mov w1, #3
    mov w2, #3
    mov w3, #-1
    CKCALL _world_set_block
    cmn w0, #1
    cset x0, eq
    CHECK "negative id", #0
    mov x0, #0
    mov x1, #0
    bl check_marks

    ; A chunk without any neighbour
    MOV32 w0, 1000
    MOV32 w1, -1000
    bl _chunk_new
    mov x20, x0
    bl _world_insert
    MOV32 w0, 16000
    mov w1, #0
    MOV32 w2, -16000
    mov w3, #B_STONE
    CKCALL _o_set
    ldr w9, [x20, #CH_DIRTY]
    ldr w10, [x20, #CH_LDIRTY]
    cmp w0, #0
    ccmp w9, #0x18, #0, eq
    ccmp w10, #1, #0, eq
    cset x0, eq
    CHECK "lone chunk", #0
    MOV32 w0, 1000
    MOV32 w1, -1000
    bl _world_remove
    bl _chunk_free
    LEAVE

; 60000 pseudo-random edits of chunk (0,0) against a plain copy of its blocks. Few columns and
; layers, so that tops are often removed.
test_random:
    ENTER
    mov w0, #0
    mov w1, #0
    bl new_grid
    ADR x19, grid
    ldr x19, [x19, #12*8]
    ADR x20, shadow
    mov w21, #12345
    mov x22, #0
1:  MOV32 w9, 1103515245
    MOV32 w10, 12345
    madd w21, w21, w9, w10
    ubfx w23, w21, #16, #2          ; x 0..3
    ubfx w24, w21, #18, #1          ; z 0..1
    ubfx w25, w21, #19, #5          ; layer 0..31, spread by 12: y -64..308
    mov w9, #12
    mul w25, w25, w9
    ubfx w26, w21, #24, #6          ; id, more than half air
    cmp w26, #NUM_BLOCKS
    csel w26, w26, wzr, lo
    tst w21, #0x40000000
    csel w26, w26, wzr, ne
    lsl w27, w25, #8
    orr w27, w27, w24, lsl #4
    orr w27, w27, w23
    mov w0, w23
    sub w1, w25, #64
    mov w2, w24
    mov w3, w26
    CKCALL _o_set
    ldrb w9, [x20, x27]
    strb w26, [x20, x27]
    cmp w0, w9
    cset x0, eq
    CHECK "random old id", x22
    and x9, x22, #15
    cbnz x9, 2f
    mov x0, x19
    mov x1, x22
    bl check_rescan
2:  add x22, x22, #1
    MOV32 x9, 60000
    cmp x22, x9
    b.ne 1b
    mov x0, x19
    ADR x1, now_old
    bl _o_bytes
    mov x0, x20
    ADR x1, now_old
    MOV32 x2, 98304
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "random blocks", #0
    LEAVE

FN _main
    ENTER
    bl _o_init
    bl test_table
    ADR x19, centres
1:  ldp w0, w1, [x19], #8
    bl test_dirty
    ADR x9, centres_end
    cmp x19, x9
    b.ne 1b
    bl test_heights
    bl test_light_edits
    bl test_light_reach
    bl test_rescan
    bl test_access
    bl test_random
    CSTR x0, "world"
    bl _t_done
    LEAVE
