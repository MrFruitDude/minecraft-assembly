; Decorates one area again and again in other orders, for test/dim_saved.py. The terrain is made once; every order runs in a
; forked copy of the process, so nothing of a trial stays (structures change their starts while they are placed).
;   build/t_feat/t_dimorder < words > blocks            building: X="structure jigsaw pieces" sh test/t_feat.sh t_dimorder
; words: i64 seed; i32 dimension, x0, z0, width, depth of the terrain, 0. Then per order: i32 n, m; n times i32 x, z: the
; chunks to decorate; m times i32 x, z: the chunks to give back. Out: per chunk u16 blocks[layers*256], u8 marks[layers*32].
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.zerofill __DATA,__bss,_sb_dummy,8,3
.zerofill __DATA,__bss,words,65536*8,3
.include "dims.inc"
; get(x0 to, x1 bytes) -> w0 1, 0 at the end
get:
    ENTER
    mov x19, x0
    mov x20, x1
1:  mov w0, #0
    mov x1, x19
    mov x2, x20
    bl _read
    cmp x0, #0
    b.le 2f
    add x19, x19, x0
    subs x20, x20, x0
    b.ne 1b
    mov w0, #1
    LEAVE
2:  mov w0, #0
    LEAVE
; put(x0 from, x1 bytes) to the old stdout
put:
    ENTER
    mov x19, x0
    mov x20, x1
1:  mov w0, #3
    mov x1, x19
    mov x2, x20
    bl _write
    cmp x0, #0
    b.le 2f
    add x19, x19, x0
    subs x20, x20, x0
    b.ne 1b
    LEAVE
2:  mov w0, #1
    bl __exit
.set M_HEAD, 0                      ; 32 bytes
.set M_TAB, 32                      ; PC*[9]
.set M_NM, 104
.set M_ST, 112
FN _main
    ENTER 128
    mov w0, #1
    mov w1, #3
    bl _dup2                        ; blocks to 3, prints to stderr
    mov w0, #2
    mov w1, #1
    bl _dup2
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    mov x0, sp
    mov x1, #32
    bl get
    cbz w0, 9f
    bl _wa_open
    ldr x0, [sp]
    ldr w1, [sp, #8]
    mov x2, #0
    mov x3, #0
    bl _wg_make
    mov x19, x0
    bl _tpl_make
    mov x0, x19
    CKCALL _sg_make
    mov x0, x19
    CKCALL _dc_make
    mov x0, x19
    bl _wt_new
    CKCALL _dc_new
    mov x21, x0
    ldp w22, w23, [sp, #20]         ; width, depth
    mul w26, w22, w23
    mov x0, x26
    mov x1, #8
    bl _calloc
    mov x24, x0
    mov w25, #0
1:  mov x0, #1
    MOV32 x1, PC_SIZE
    bl _calloc
    str x0, [x24, x25, lsl #3]
    mov x1, x21
    udiv w9, w25, w22
    msub w10, w9, w22, w25
    ldp w2, w3, [sp, #12]
    add w2, w2, w10
    add w3, w3, w9
    bl Lproto
    add w25, w25, #1
    cmp w25, w26
    b.ne 1b
2:  add x0, sp, #M_NM
    mov x1, #8
    bl get
    cbz w0, 9f
    ldp w27, w28, [sp, #M_NM]
    add w1, w27, w28
    lsl x1, x1, #3
    ADR x0, words
    bl get
    cbz w0, 9f
    bl _fork
    cbz w0, 3f
    add x1, sp, #M_ST
    mov w2, #0
    bl _waitpid
    ldr w9, [sp, #M_ST]
    cbz w9, 2b
    mov w0, #1                      ; the copy died
    bl _exit
    ; the copy
3:  ADR x26, words
4:  cbz w27, 6f
    sub w27, w27, #1
    ldp w1, w2, [x26], #8
    ldp w9, w10, [sp, #12]
    sub w9, w1, w9
    sub w10, w2, w10
    sub w9, w9, #1
    sub w10, w10, #1
    madd w9, w10, w22, w9
    add x9, x24, w9, uxtw #3        ; the corner of the nine
    add x3, sp, #M_TAB
    mov x10, x3
    mov w11, #3
5:  ldp x12, x13, [x9]
    ldr x14, [x9, #16]
    stp x12, x13, [x10], #16
    str x14, [x10], #8
    add x9, x9, w22, uxtw #3
    subs w11, w11, #1
    b.ne 5b
    mov x0, x21
    CKCALL _dc_chunk
    b 4b
6:  cbz w28, 7f
    sub w28, w28, #1
    ldp w1, w2, [x26], #8
    ldp w9, w10, [sp, #12]
    sub w9, w1, w9
    sub w10, w2, w10
    madd w9, w10, w22, w9
    ldr x25, [x24, w9, uxtw #3]
    MOV32 x0, PC_BLOCKS
    add x0, x25, x0
    ldr w1, [x25, #PC_HEIGHT]
    lsl x1, x1, #9
    bl put
    mov w9, #PC_MARKS
    add x0, x25, x9
    ldr w1, [x25, #PC_HEIGHT]
    lsl x1, x1, #5
    bl put
    b 6b
7:  mov w0, #0
    bl __exit
9:  mov w0, #0
    LEAVE
