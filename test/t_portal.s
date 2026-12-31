; portal.s and the frames of blocktick.s against Horizon's answers: 602 ways through a Nether portal (entry, place in it, exit found or
; built, arrival) and 1126 frames, all cells and all bits compared. docs/oracle/portal.md; packed by tools/portal_cases.py.
;   TN=portal tools/t.sh portal dimension ... (build/vw/portal.sh)
.include "test.inc"
.include "blk.inc"
.include "portal.inc"
.set PC_NETHER, 0               ; u32 out of the Nether
.set PC_KEEP, 4                 ; u32
.set PC_LOGICAL, 8              ; i32 or 0
.set PC_NSRC, 12                ; u32 lists: source, target, portal blocks, changed cells, chunks here, chunks there
.set PC_NTGT, 16
.set PC_NPOI, 20
.set PC_NSET, 24
.set PC_NHERE, 28
.set PC_NTHERE, 32
.set PC_FOUND, 36               ; u32
.set PC_STANDS, 40              ; u32 there is an exit
.set PC_FOUNDAT, 44             ; i32[3]
.set PC_ENTRY, 56               ; i32[3]
.set PC_RECT, 68                ; i32[5]
.set PC_ABOUT, 88               ; i32[3]
.set PC_W, 100                  ; f32[2]
.set PC_TURN, 108               ; f32
.set PC_BORDER, 112             ; f64[4]
.set PC_AT, 144                 ; f64[3]
.set PC_OFF, 168                ; f64[3]
.set PC_DEST, 192               ; f64[3]
.set PC_LISTS, 216
.set SC_POS, 0                  ; i32[3], u32 along x
.set SC_NSRC, 16
.set SC_NSET, 20
.set SC_NNEAR, 24
.set SC_SOME, 28                ; u32 an empty frame is there
.set SC_SHAPE, 32               ; i32[9] along x, right, bottom left[3], width, height, portal blocks, 0 no 1 valid 2 filled
.set SC_EMPTY, 68
.set SC_LISTS, 104
.zerofill __DATA,__bss,size,8,3
.zerofill __DATA,__bss,snap,8,3
.zerofill __DATA,__bss,pois,8*PT_MAXLIST,3
.zerofill __DATA,__bss,pt,PT_SIZE,3
.zerofill __DATA,__bss,rc,RC_SIZE,3
.zerofill __DATA,__bss,at,24,3
.zerofill __DATA,__bss,near,16,3
.zerofill __DATA,__bss,slow,24,3        ; ns of the search, of building, of the place
.text
; chunks(x0 i32[2] list, w1 n, w2 1 make them, 0 take them away) -> x0 behind the list
chunks:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
1:  cbz w20, 9f
    ldp w0, w1, [x19], #8
    sub w20, w20, #1
    cbz w21, 2f
    bl _chunk_new
    mov w9, #CS_GENERATED
    str w9, [x0, #CH_STATE]
    bl _world_insert
    b 1b
2:  bl _world_remove
    bl _chunk_free
    b 1b
9:  mov x0, x19
    LEAVE
; cells(x0 i32[4] list, w1 n, w2 case) -> x0 behind it. Straight into the chunks.
cells:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
1:  cbz w20, 9f
    sub w20, w20, #1
    ldp w22, w23, [x19], #16
    ldp w24, w25, [x19, #-8]
    asr w0, w22, #4
    asr w1, w24, #4
    bl _world_get_chunk
    cbz x0, 8f
    add w9, w23, #64
    cmp w9, #384
    b.hs 8f
    ldr w10, [x0, #CH_MAXY]
    add w11, w23, #1
    cmp w10, w11
    csel w10, w10, w11, gt
    str w10, [x0, #CH_MAXY]
    lsl w9, w9, #4
    and w10, w24, #15
    orr w9, w9, w10
    lsl w9, w9, #4
    and w10, w22, #15
    orr w9, w9, w10
    add x0, x0, #CH_BLOCKS
    strh w25, [x0, w9, uxtw #1]
    b 1b
8:  mov w0, #0
    CHECK "the case has room for its cells", x21
    b 1b
9:  mov x0, x19
    LEAVE
; same(x0 changed cells, w1 n, x2 chunks, w3 n, w4 case): the chunks are what they were at keep() with the changes
.macro BYTES
    .set NBYTES, 384*256*2
.endm
BYTES
keep:                                   ; (x0 chunks, w1 n)
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x9, snap
    ldr x21, [x9]
1:  cbz w20, 9f
    sub w20, w20, #1
    ldp w0, w1, [x19], #8
    bl _world_get_chunk
    add x1, x0, #CH_BLOCKS
    mov x0, x21
    MOV32 x2, NBYTES
    bl _memcpy
    MOV32 x9, NBYTES
    add x21, x21, x9
    b 1b
9:  LEAVE
same:
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    ADR x9, snap
    ldr x24, [x9]
1:  cbz w20, 4f                         ; the changes into the copy
    sub w20, w20, #1
    ldp w9, w10, [x19], #16
    ldp w11, w12, [x19, #-8]
    asr w13, w9, #4
    asr w14, w11, #4
    mov w15, #0
2:  cmp w15, w22
    b.hs 1b
    add x17, x21, w15, uxtw #3
    ldp w16, w17, [x17]
    cmp w16, w13
    ccmp w17, w14, #0, eq
    b.eq 3f
    add w15, w15, #1
    b 2b
3:  MOV32 x16, NBYTES
    umaddl x16, w15, w16, x24
    add w10, w10, #64
    lsl w10, w10, #4
    and w11, w11, #15
    orr w10, w10, w11
    lsl w10, w10, #4
    and w9, w9, #15
    orr w10, w10, w9
    strh w12, [x16, w10, uxtw #1]
    b 1b
4:  mov w25, #1
5:  cbz w22, 8f
    sub w22, w22, #1
    ldp w0, w1, [x21], #8
    bl _world_get_chunk
    add x0, x0, #CH_BLOCKS
    mov x1, x24
    MOV32 x2, NBYTES
    bl _memcmp
    cmp w0, #0
    csel w25, w25, wzr, eq
    MOV32 x9, NBYTES
    add x24, x24, x9
    b 5b
8:  mov w0, w25
    CHECK "the changed cells", x23
    LEAVE
.macro SAME3 a, b, off, what            ; three words
    mov x15, \a
    ldp w9, w10, [x15]
    ldr w11, [x15, #8]
    ldp w12, w13, [\b, #\off]
    ldr w14, [\b, #\off+8]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    ccmp w11, w14, #0, eq
    cset x0, eq
    CHECK "\what", x20
.endm
.macro BITS3 a, b, off, what            ; three doubles
    mov x15, \a
    ldp x9, x10, [x15]
    ldr x11, [x15, #16]
    ldp x12, x13, [\b, #\off]
    ldr x14, [\b, #\off+16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    cset x0, eq
    CHECK "\what", x20
.endm
.macro CLOCK n                          ; the longest of its kind
    mov w0, #8
    bl _clock_gettime_nsec_np
    ADR x9, slow
    ldr x10, [x9, #\n*8]
    sub x0, x0, x25
    cmp x0, x10
    csel x0, x0, x10, hi
    str x0, [x9, #\n*8]
.endm
.macro TIME
    mov w0, #8
    bl _clock_gettime_nsec_np
    mov x25, x0
.endm

; way(x0 case, w1 number)
way:
    ENTER
    mov x19, x0
    mov w20, w1
    add x21, x19, #PC_LISTS             ; source, target, portal blocks, changes, chunks
    ldr w9, [x19, #PC_NSRC]
    add x22, x21, x9, lsl #4
    ldr w9, [x19, #PC_NTGT]
    add x23, x22, x9, lsl #4
    ldr w9, [x19, #PC_NPOI]
    add x24, x23, x9, lsl #4
    ldr w9, [x19, #PC_NSET]
    add x26, x24, x9, lsl #4
    ldr w9, [x19, #PC_NHERE]
    add x27, x26, x9, lsl #3
    ADR x9, _port_border
    ldp q0, q1, [x19, #PC_BORDER]
    stp q0, q1, [x9]
    ADR x0, _lvl_main                   ; where he leaves
    ldr w1, [x19, #PC_NETHER]
    bl _dim_set
    cmp w0, #0
    cset x0, eq
    CHECK "the dimension", x20
    mov x0, x26
    ldr w1, [x19, #PC_NHERE]
    mov w2, #1
    bl chunks
    mov x0, x21
    ldr w1, [x19, #PC_NSRC]
    mov w2, w20
    bl cells
    ADR x0, _lvl_main
    add x1, x19, #PC_ENTRY
    ADR x2, rc
    CKCALL _port_rect
    ADR x9, rc
    SAME3 x9, x19, PC_RECT, "the portal he went into"
    ADR x9, rc
    ldr x10, [x9, #RC_W]
    ldr w11, [x19, #PC_RECT+12]
    ldr w12, [x19, #PC_RECT+16]
    orr x11, x11, x12, lsl #32
    cmp x10, x11
    cset x0, eq
    CHECK "and its size", x20
    ADR x0, _lvl_main
    add x1, x19, #PC_ENTRY
    add x2, x19, #PC_AT
    ADR x3, pt
    ldr w4, [x19, #PC_KEEP]
    ldp s0, s1, [x19, #PC_W]
    CKCALL _port_plan
    ldr w9, [x19, #PC_NETHER]
    eor w9, w9, #1
    ADR x10, pt
    ldr w10, [x10, #PT_DIM]
    cmp w9, w10
    ccmp w0, #0, #0, eq
    cset x0, eq
    CHECK "a way to the other one", x20
    ADR x9, pt+PT_OFF
    BITS3 x9, x19, PC_OFF, "his place in it"
    ADR x9, pt+PT_AT
    SAME3 x9, x19, PC_ABOUT, "about where"
    mov x0, x26
    ldr w1, [x19, #PC_NHERE]
    mov w2, #0
    bl chunks
    ; the other side
    ADR x0, _lvl_main
    ldr w1, [x19, #PC_NETHER]
    eor w1, w1, #1
    bl _dim_set
    ldr w9, [x19, #PC_LOGICAL]
    cbz w9, 1f
    ADR x10, _lvl_main
    str w9, [x10, #LVL_LOGICAL]
1:  mov x0, x27
    ldr w1, [x19, #PC_NTHERE]
    mov w2, #1
    bl chunks
    mov x0, x22
    ldr w1, [x19, #PC_NTGT]
    mov w2, w20
    bl cells
    mov x0, x27
    ldr w1, [x19, #PC_NTHERE]
    bl keep
    ADR x10, pois
    ldr w9, [x19, #PC_NPOI]
2:  cbz w9, 3f
    sub w9, w9, #1
    ldp w11, w12, [x23], #16
    ldr w13, [x23, #-8]
    ADR x14, _lvl_main                  ; the chunks have nothing above and below the dimension
    ldp w15, w16, [x14, #LVL_DMINY]
    sub w15, w12, w15
    cmp w15, w16
    b.hs 2b
    PK x14, w11, w12, w13
    str x14, [x10], #8
    b 2b
3:  ADR x9, pois
    sub x9, x10, x9
    lsr w26, w9, #3
    TIME
    ADR x0, pt
    ADR x1, pois
    mov w2, w26
    ADR x3, near
    CKCALL _port_near
    mov w28, w0
    CLOCK 0
    ldr w9, [x19, #PC_FOUND]
    cmp w9, w28
    cset x0, eq
    CHECK "whether one is there", x20
    cbz w28, 4f
    ADR x9, near
    SAME3 x9, x19, PC_FOUNDAT, "which one"
    ADR x0, _lvl_main
    ADR x1, near
    ADR x2, rc
    CKCALL _port_rect
    b 5f
4:  TIME
    ADR x0, _lvl_main
    ADR x1, pt
    ADR x2, rc
    CKCALL _port_build
    mov w28, w0
    CLOCK 1
    mov w0, w28
5:  ldr w9, [x19, #PC_STANDS]
    mov w28, w9
    cmp w0, w9
    cset x0, eq
    CHECK "whether there is an exit", x20
    mov x0, x24
    ldr w1, [x19, #PC_NSET]
    mov x2, x27
    ldr w3, [x19, #PC_NTHERE]
    mov w4, w20
    bl same
    cbz w28, 6f
    TIME
    ADR x0, _lvl_main
    ADR x1, pt
    ADR x2, rc
    ADR x3, at
    CKCALL _port_place
    fmov s8, s0
    CLOCK 2
    ldr s1, [x19, #PC_TURN]
    fcmp s8, s1
    cset x0, eq
    CHECK "how he turns", x20
    ADR x9, at
    BITS3 x9, x19, PC_DEST, "where he stands"
6:  mov x0, x27
    ldr w1, [x19, #PC_NTHERE]
    mov w2, #0
    bl chunks
    LEAVE

; frame(x0 case, w1 number)
.macro PO, off                          ; _bx_po against i32[9]
    ADR x9, _bx_po
    ldr x10, [x9, #8]
    UNP x10
    ldr w4, [x9]
    ldr w5, [x9, #4]
    ldp w6, w7, [x9, #16]
    ldr w10, [x9, #24]
    add x9, x19, #\off
    ldp w11, w12, [x9]
    cmp w4, w11
    ccmp w5, w12, #0, eq
    ldp w11, w12, [x9, #8]
    ccmp w1, w11, #0, eq
    ccmp w2, w12, #0, eq
    ldp w11, w12, [x9, #16]
    ccmp w3, w11, #0, eq
    ccmp w6, w12, #0, eq
    ldp w11, w12, [x9, #24]
    ccmp w7, w11, #0, eq
    ccmp w10, w12, #0, eq
    cset x0, eq
.endm
frame:
    ENTER
    mov x19, x0
    mov w20, w1
    adrp x28, _bx@PAGE
    add x28, x28, _bx@PAGEOFF
    ADR x0, _lvl_main
    str x0, [x28, #BX_LVL]
    mov w1, #0
    bl _dim_set
    add x21, x19, #SC_LISTS
    ldr w9, [x19, #SC_NSRC]
    add x22, x21, x9, lsl #4
    ldr w9, [x19, #SC_NSET]
    add x23, x22, x9, lsl #4
    mov x0, x23
    ldr w1, [x19, #SC_NNEAR]
    mov w2, #1
    bl chunks
    mov x0, x21
    ldr w1, [x19, #SC_NSRC]
    mov w2, w20
    bl cells
    ldp w9, w10, [x19]
    ldr w11, [x19, #8]
    PK x24, w9, w10, w11
    mov x0, x24
    ldr w1, [x19, #12]
    bl _bx_portal
    ldr w9, [x19, #SC_SHAPE+32]
    cmp w0, w9
    cset x0, eq
    CHECK "whether a frame is there", x20
    ldr w9, [x19, #SC_SHAPE+32]
    cbz w9, 1f
    PO SC_SHAPE
    CHECK "the frame", x20
1:  mov x0, x23
    ldr w1, [x19, #SC_NNEAR]
    bl keep
    mov x0, x24
    ldr w1, [x19, #12]
    bl _bx_portal_empty
    mov w25, w0
    ldr w9, [x19, #SC_SOME]
    cmp w0, w9
    cset x0, eq
    CHECK "whether it is empty", x20
    cbz w25, 2f
    PO SC_EMPTY
    CHECK "the empty frame", x20
    bl _bx_portal_fill
2:  mov x0, x22
    ldr w1, [x19, #SC_NSET]
    mov x2, x23
    ldr w3, [x19, #SC_NNEAR]
    mov w4, w20
    bl same
    mov x0, x23
    ldr w1, [x19, #SC_NNEAR]
    mov w2, #0
    bl chunks
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 8f
    CSTR x0, "build/fixtures2/blocks/portal.bin"
    ADR x1, size
    bl _rt_read_file
    mov x19, x0
    cbz x0, 8f
    bl _jm_init
    bl _blk_init
    cmp w0, #0
    cset x0, eq
    CHECK "the block modules start", #0
    ADR x9, _lvl_hooks
.irp f, _blk_set, _blk_tick, _blk_fluid, _blk_random, _blk_event
    ADR x10, \f
    str x10, [x9], #8
.endr
    MOV32 x0, NBYTES*400
    bl _malloc
    ADR x9, snap
    str x0, [x9]
    ldr w20, [x19], #8
    mov w21, #0
1:  cmp w21, w20
    b.hs 7f
    ldp w9, w22, [x19]
    add x0, x19, #8
    mov w1, w21
    cbnz w9, 2f
    bl way
    b 3f
2:  bl frame
3:  add x19, x19, x22
    add w21, w21, #1
    b 1b
7:  ADR x9, slow
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    str x20, [sp]
    stp x10, x11, [sp, #8]
    str x12, [sp, #24]
    CSTR x0, "portal: %lld cases; slowest search %lld ns, building %lld ns, place %lld ns\n"
    bl _printf
    b 9f
8:  CSTR x0, "SKIP portal: no pack or no cases\n"
    bl _printf
9:  CSTR x0, "portal"
    bl _t_done
    LEAVE
