; Terrain of one chunk as a proto, made with the parts of the generator and not by worldgen.s. For t_dims.s and t_gendim.s.
.zerofill __DATA,__bss,marks,12288,4
.zerofill __DATA,__bss,mask,12288,4
.text
; Lprime(x0 PC*, x1 DD*): the six maps
Lprime:
    ldr x2, [x1, #DD_OPQ]
    ldp w3, w4, [x0, #PC_MINY]
    MOV32 x5, PC_BLOCKS
    add x5, x0, x5
    add x6, x0, #PC_MAPS
    mov w7, #0                      ; map
1:  mov w8, #0                      ; column
2:  mov w9, w4
3:  cbz w9, 4f
    sub w10, w9, #1
    lsl w10, w10, #8
    add w10, w10, w8
    ldrh w10, [x5, w10, uxtw #1]
    ldrb w10, [x2, x10]
    lsr w10, w10, w7
    tbnz w10, #0, 4f
    sub w9, w9, #1
    b 3b
4:  add w9, w9, w3
    strh w9, [x6], #2
    add w8, w8, #1
    cmp w8, #256
    b.ne 2b
    add w7, w7, #1
    cmp w7, #6
    b.ne 1b
    ret
; Lproto(x0 PC*, x1 DW*, w2 cx, w3 cz): new terrain, maps and biomes
Lproto:
    ENTER
    mov x19, x0
    mov x20, x1
    stp w2, w3, [sp, #-16]!
    ; what the one before left behind
.irp list, PC_BE, PC_ENT
    ldr x21, [x19, #\list]
1:  cbz x21, 2f
    mov x0, x21
    ldr x21, [x21, #PX_NEXT]
    bl _free
    b 1b
2:
.endr
    ldr x0, [x19, #PC_BTICKS]
    bl _free
    ldr x0, [x19, #PC_FTICKS]
    bl _free
    mov x0, x19
    MOV32 x1, PC_SIZE
    bl _bzero
    ldp w22, w23, [sp], #16
    stp w22, w23, [x19, #PC_X]
    ldr x9, [x20, #DW_WG]
    ldp w10, w11, [x9, #WG_DMINY]
    stp w10, w11, [x19, #PC_MINY]
    ldr x0, [x20, #DW_WT]
    mov w1, w22
    mov w2, w23
    GOT x16, _sg_begin                  ; does nothing without structure.s
    blr x16
    ldr x0, [x20, #DW_WT]
    mov w1, w22
    mov w2, w23
    MOV32 x3, PC_BLOCKS
    add x3, x19, x3
    ADR x4, marks
    ADR x5, mask
    bl _wg_chunk
    mov x0, x19
    ldr x1, [x20, #DW_DD]
    bl Lprime
    ldr x0, [x20, #DW_WT]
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
    LEAVE
