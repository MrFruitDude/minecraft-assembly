; Makes whole finished chunks in a given order of decoration, for test/deco_chunks.py, and times decoration.
;   build/t_decorate/t_decorate_chunks job.bin > made.bin
; job: i64 seed, i32 dimension, i32 count, i32 x0, z0, width, depth of the terrain, then count times i32 x, z: the
; chunks to decorate, in order. Each needs its eight neighbours inside the terrain.
; Output, z then x, every chunk of the terrain that was decorated: i32 x, z, lowest y, layers, u32 block entities,
; entities, 0, bytes of marks, then u16 blocks[layers*256], marks. Times go to stderr.
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.zerofill __DATA,__bss,marks,384*32,4
.zerofill __DATA,__bss,mask,384*32,4
.zerofill __DATA,__bss,stdo,8,3
.text

; hmcheck(x0 PC*, x1 u8 *map bits by state, w2 wrong so far) -> w0: adds the entries of the four live heightmaps that
; differ from a fresh count over the blocks. Leaf.
hmcheck:
    mov w3, #PH_SURFACE
1:  mov w4, #0
2:  ldr w5, [x0, #PC_HEIGHT]
    add x6, x0, #PC_BLOCKS
3:  cbz w5, 4f
    sub w5, w5, #1
    lsl w7, w5, #8
    add w7, w7, w4
    ldrh w7, [x6, w7, uxtw #1]
    ldrb w7, [x1, x7]
    lsr w7, w7, w3
    tbz w7, #0, 3b
    add w5, w5, #1
4:  ldr w6, [x0, #PC_MINY]
    add w5, w5, w6
    add x6, x0, #PC_MAPS
    add w7, w4, w3, lsl #8
    ldrsh w7, [x6, w7, uxtw #1]
    cmp w5, w7
    cinc w2, w2, ne
    add w4, w4, #1
    cmp w4, #256
    b.ne 2b
    add w3, w3, #1
    cmp w3, #PH_FLOOR_WG
    cinc w3, w3, eq
    cmp w3, #6
    b.ne 1b
    mov w0, w2
    ret

; proto(x0 WT*, x1 DW*, w2 x, w3 z) -> x0 PC* with terrain, heightmaps and biomes
proto:
    ENTER
    mov x22, x0
    mov x26, x1
    mov w20, w2
    mov w21, w3
    mov x0, #1
    MOV32 x1, PC_SIZE
    bl _calloc
    mov x19, x0
    stp w20, w21, [x19, #PC_X]
    ldr x9, [x26, #DW_WG]
    ldp w10, w11, [x9, #WG_DMINY]
    stp w10, w11, [x19, #PC_MINY]
    mov x0, x22
    mov w1, w20
    mov w2, w21
    CKCALL _sg_begin
    mov x0, x22
    mov w1, w20
    mov w2, w21
    add x3, x19, #PC_BLOCKS
    ADR x4, marks
    ADR x5, mask
    bl _wg_chunk
    ldr x9, [x26, #DW_DD]
    ldr x23, [x9, #DD_OPQ]
    mov w24, #0                     ; map
1:  mov w25, #0                     ; column
2:  ldr w9, [x19, #PC_HEIGHT]
    add x10, x19, #PC_BLOCKS
3:  cbz w9, 4f
    sub w9, w9, #1
    lsl w11, w9, #8
    add w11, w11, w25
    ldrh w11, [x10, w11, uxtw #1]
    ldrb w11, [x23, x11]
    lsr w11, w11, w24
    tbz w11, #0, 3b
    add w9, w9, #1
4:  ldr w10, [x19, #PC_MINY]
    add w9, w9, w10
    add x10, x19, #PC_MAPS
    add w11, w25, w24, lsl #8
    strh w9, [x10, w11, uxtw #1]
    add w25, w25, #1
    cmp w25, #256
    b.ne 2b
    add w24, w24, #1
    cmp w24, #6
    b.ne 1b
    mov x0, x22
    add x1, x19, #PC_QUARTS
    bl _cm_quarts
    ldr w11, [x19, #PC_HEIGHT]
    lsr w11, w11, #2
    add x9, x19, #PC_BIOSET
    mov w12, #1
5:  mov w13, #1
6:  mov w14, #6
    madd w14, w12, w14, w13
    mul w14, w14, w11
    add x10, x19, #PC_QUARTS
    add x14, x10, x14, lsl #1
    mov w15, w11
7:  ldrh w16, [x14], #2
    lsr w17, w16, #6
    mov x0, #1
    lsl x0, x0, x16
    ldr x1, [x9, w17, uxtw #3]
    orr x1, x1, x0
    str x1, [x9, w17, uxtw #3]
    subs w15, w15, #1
    b.ne 7b
    add w13, w13, #1
    cmp w13, #5
    b.ne 6b
    add w12, w12, #1
    cmp w12, #5
    b.ne 5b
    mov x0, x19
    LEAVE

; count(PX*) -> w1. Leaf.
count:
    mov w1, #0
1:  cbz x0, 2f
    ldr x0, [x0]
    add w1, w1, #1
    b 1b
2:  ret

.set L_JOB, 0           ; the head of the job, 32 bytes
.set L_TAB, 32          ; PC*[9]
.set L_AT, 104          ; i32 x, z
.set L_OUT, 112         ; 32 bytes
FN _main
    ENTER 160
    ldr x20, [x1, #8]
    mov w0, #1
    bl _dup                         ; prints go to stderr, the chunks to the old stdout
    CSTR x1, "wb"
    bl _fdopen
    ADR x9, stdo
    str x0, [x9]
    mov w0, #2
    mov w1, #1
    bl _dup2
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    mov x0, x20
    CSTR x1, "rb"
    bl _fopen
    mov x28, x0                     ; the job
    mov x0, sp
    mov x1, #32
    mov x2, #1
    mov x3, x28
    bl _fread
    bl _wa_open
    ldr x0, [sp]
    ldr w1, [sp, #8]
    mov x2, #0
    mov x3, #0
    bl _wg_make
    mov x19, x0
    CKCALL _sg_make
    mov x0, x19
    CKCALL _dc_make
    mov x0, x19
    bl _wt_new
    mov x20, x0
    CKCALL _dc_new
    mov x21, x0                     ; DW*
    ldp w22, w23, [sp, #24]         ; width, depth
    mul w0, w22, w23
    mov x1, #8
    bl _calloc
    mov x24, x0                     ; the grid
    mov w25, #0
1:  udiv w9, w25, w22
    msub w10, w9, w22, w25
    ldp w2, w3, [sp, #16]
    add w2, w2, w10
    add w3, w3, w9
    mov x0, x20
    mov x1, x21
    bl proto
    str x0, [x24, x25, lsl #3]
    add w25, w25, #1
    mul w9, w22, w23
    cmp w25, w9
    b.ne 1b
    ; decoration
    mov w0, #8                      ; CLOCK_UPTIME_RAW
    bl _clock_gettime_nsec_np
    mov x27, x0
    ldr w26, [sp, #12]
2:  cbz w26, 4f
    sub w26, w26, #1
    add x0, sp, #L_AT
    mov x1, #8
    mov x2, #1
    mov x3, x28
    bl _fread
    ldp w1, w2, [sp, #L_AT]
    ldp w9, w10, [sp, #16]
    sub w9, w1, w9
    sub w10, w2, w10
    sub w9, w9, #1
    sub w10, w10, #1
    madd w9, w10, w22, w9
    add x9, x24, w9, uxtw #3        ; the corner of the nine
    add x3, sp, #L_TAB
    mov x10, x3
    mov w11, #3
3:  ldp x12, x13, [x9]
    ldr x14, [x9, #16]
    stp x12, x13, [x10], #16
    str x14, [x10], #8
    add x9, x9, w22, uxtw #3
    subs w11, w11, #1
    b.ne 3b
    mov x0, x21
    CKCALL _dc_chunk
    b 2b
4:  mov w0, #8
    bl _clock_gettime_nsec_np
    sub x9, x0, x27
    ldr w10, [sp, #12]
    scvtf d0, x9
    MOV32 w11, 1000000
    scvtf d1, w11
    fdiv d0, d0, d1
    scvtf d1, w10
    fdiv d1, d0, d1
    sub sp, sp, #32
    str x10, [sp]
    stp d0, d1, [sp, #8]
    GOT x9, ___stderrp
    ldr x0, [x9]
    CSTR x1, "decorated %d chunks in %.2f ms, %.3f ms each\n"
    bl _fprintf
    add sp, sp, #32
    mov w25, #0
    mov w27, #0                     ; wrong heights
    mov w28, #0                     ; chunks
7:  ldr x0, [x24, x25, lsl #3]
    ldr w9, [x0, #PC_FLAGS]
    tbz w9, #0, 8f
    ldr x9, [x21, #DW_DD]
    ldr x1, [x9, #DD_OPQ]
    mov w2, w27
    bl hmcheck
    mov w27, w0
    add w28, w28, #1
8:  add w25, w25, #1
    mul w9, w22, w23
    cmp w25, w9
    b.ne 7b
    lsl w28, w28, #10
    sub sp, sp, #16
    stp x28, x27, [sp]
    GOT x9, ___stderrp
    ldr x0, [x9]
    CSTR x1, "heightmaps: %d heights, %d wrong\n"
    bl _fprintf
    add sp, sp, #16
    ; what came out
    mov w25, #0
5:  ldr x26, [x24, x25, lsl #3]
    ldr w9, [x26, #PC_FLAGS]
    tbz w9, #0, 6f                  ; PCF_DECORATED
    ldp x9, x10, [x26, #PC_X]
    ldr w9, [x26, #PC_X]
    ldr w10, [x26, #PC_Z]
    stp w9, w10, [sp, #L_OUT]
    ldp w9, w10, [x26, #PC_MINY]
    stp w9, w10, [sp, #L_OUT+8]
    ldr x0, [x26, #PC_BE]
    bl count
    str w1, [sp, #L_OUT+16]
    ldr x0, [x26, #PC_ENT]
    bl count
    str w1, [sp, #L_OUT+20]
    ldr w9, [sp, #L_OUT+12]
    lsl w9, w9, #5                  ; a bit per block: updated once the neighbours are there
    stp wzr, w9, [sp, #L_OUT+24]
    add x0, sp, #L_OUT
    mov x1, #32
    mov x2, #1
    ADR x3, stdo
    ldr x3, [x3]
    bl _fwrite
    add x0, x26, #PC_BLOCKS
    ldr w1, [x26, #PC_HEIGHT]
    lsl x1, x1, #9
    mov x2, #1
    ADR x3, stdo
    ldr x3, [x3]
    bl _fwrite
    mov w9, #PC_MARKS
    add x0, x26, x9
    ldr w1, [x26, #PC_HEIGHT]
    lsl x1, x1, #5
    mov x2, #1
    ADR x3, stdo
    ldr x3, [x3]
    bl _fwrite
6:  add w25, w25, #1
    mul w9, w22, w23
    cmp w25, w9
    b.ne 5b
    ADR x9, stdo
    ldr x0, [x9]
    bl _fclose
    mov w0, #0
    LEAVE
