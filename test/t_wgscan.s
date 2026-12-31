; Which blocks a wide scan of chunks holds, and the chunk with the most of each: shows that rare terrain (ore veins,
; badlands, icebergs) is reached and where to compare it. Prints, and checks only that the rare blocks turn up.
;   TN=wgscan tools/t.sh carver surface climate vterrain density rng noise jmath pack json
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "test/wgtest.inc"
.include "test/wgbiome.inc"
.set SIDE, 28                       ; chunks per side of a scan
.zerofill __DATA,__bss,blocks,98304*2,4
.zerofill __DATA,__bss,marks,12288,4
.zerofill __DATA,__bss,mask,12288,4
.zerofill __DATA,__bss,here,65536*4,4           ; blocks of the chunk by block id
.zerofill __DATA,__bss,most,65536*32,4          ; by block id {i64 all, u32 most in a chunk, u32 chunks, i32 cx, cz, i64 seed}
.zerofill __DATA,__bss,biomes,256*32,4          ; the same for the biome above the chunk's middle
.section __DATA,__const
.p2align 3
seeds: .quad 0, 1, 1234, -99
.section __TEXT,__cstring,cstring_literals
.text
Linit:
    ENTER
    mov x19, x0
    bl Lclimate
    mov x0, x19
    bl _sf_init
    mov x0, x19
    bl _cv_init
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _jm_init
    mov w0, #0
    mov w1, #211
    bl Lscan
.irp name, copper_ore, raw_copper_block, granite, deepslate_iron_ore, raw_iron_block, tuff, terracotta, packed_ice, snow_block
    CSTR x0, "minecraft:\name"
    bl Lfound
    CHECK "\name", xzr
.endr
    mov w0, #1
    mov w1, #211
    bl Lscan
.irp name, basalt, blackstone, crimson_nylium, warped_nylium, soul_sand
    CSTR x0, "minecraft:\name"
    bl Lfound
    CHECK "\name", xzr
.endr
    mov w0, #2
    mov w1, #1
    bl Lscan
    CSTR x0, "minecraft:end_stone"
    bl Lfound
    CHECK "end_stone", xzr
    CSTR x0, "wgscan"
    bl _t_done
    LEAVE

; x0 = block name -> w0 = 1 if the last scan had it
Lfound:
    stp x29, x30, [sp, #-16]!
    bl _blk_find
    ADR x9, most
    add x9, x9, w0, uxtw #4
    add x9, x9, w0, uxtw #4
    ldr x9, [x9]
    cmp x9, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret

; adds w1 blocks in the chunk w20 w21 of seed x22 to the record at x0
Ladd:
    ldr x9, [x0]
    add x9, x9, x1
    str x9, [x0]
    ldp w9, w10, [x0, #8]
    add w10, w10, #1
    str w10, [x0, #12]
    cmp w1, w9
    b.ls 1f
    str w1, [x0, #8]
    stp w20, w21, [x0, #16]
    str x22, [x0, #24]
1:  ret

; w0 = dimension, w1 = distance between the chunks
Lscan:
    ENTER 96
    str w0, [sp, #64]
    str w1, [sp, #68]
    ADR x0, most
    MOV32 w1, 65536*32
    bl _bzero
    ADR x0, biomes
    mov x1, #256*32
    bl _bzero
    mov w19, #0
1:  mov w9, #SIDE*SIDE
    udiv w10, w19, w9
    msub w11, w10, w9, w19
    ADR x12, seeds
    ldr x22, [x12, x10, lsl #3]
    mov w9, #SIDE
    udiv w20, w11, w9
    msub w21, w20, w9, w11
    sub w20, w20, #SIDE/2
    sub w21, w21, #SIDE/2
    ldr w9, [sp, #68]
    mul w20, w20, w9
    mul w21, w21, w9
    mov x0, x22
    ldr w1, [sp, #64]
    bl Lworld
    mov x23, x0
    mov x24, x1
    mov x0, x24
    mov w1, w20
    mov w2, w21
    ADR x3, blocks
    ADR x4, marks
    ADR x5, mask
    CKCALL _wg_chunk
    ldr w25, [x23, #WG_DHEIGHT]
    lsl w25, w25, #8
    mov w26, #0
2:  ADR x9, blocks
    ldrh w0, [x9, x26, lsl #1]
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, here
    ldr w11, [x10, x9, lsl #2]
    add w11, w11, #1
    str w11, [x10, x9, lsl #2]
    add w26, w26, #1
    cmp w26, w25
    b.ne 2b
    mov w26, #0
3:  ADR x10, here
    ldr w1, [x10, x26, lsl #2]
    cbz w1, 4f
    str wzr, [x10, x26, lsl #2]
    ADR x0, most
    add x0, x0, x26, lsl #5
    bl Ladd
4:  add w26, w26, #1
    cmp w26, #4096
    b.ne 3b
    mov x0, x24
    lsl w1, w20, #4
    add w1, w1, #8
    mov w2, #64
    lsl w3, w21, #4
    add w3, w3, #8
    CKCALL _cl_at
    ADR x9, biomes
    add x0, x9, x0, lsl #5
    mov w1, #1
    bl Ladd
    add w19, w19, #1
    cmp w19, #SIDE*SIDE*4
    b.ne 1b
    ldr w9, [sp, #64]
    str x9, [sp]
    CSTR x0, "dimension %ld\n"
    bl _printf
    ADR x27, most
    CSTR x28, "minecraft:block"
    mov w26, #4096
    bl Lprint
    ADR x27, biomes
    CSTR x28, "minecraft:worldgen/biome"
    mov w26, #256
    bl Lprint
    LEAVE
Lprint:
    ENTER 64
    mov w19, #0
1:  add x20, x27, x19, lsl #5
    ldr x9, [x20]
    cbz x9, 2f
    mov x0, x28
    mov w1, w19
    bl _reg_name
    ldr x9, [x20]
    stp x0, x9, [sp]
    ldp w9, w10, [x20, #8]
    stp x10, x9, [sp, #16]
    ldr x9, [x20, #24]
    ldpsw x10, x11, [x20, #16]
    stp x9, x10, [sp, #32]
    str x11, [sp, #48]
    CSTR x0, "  %-32s %9ld in %5ld chunks, most %6ld: seed %ld chunk %ld %ld\n"
    bl _printf
2:  add w19, w19, #1
    cmp w19, w26
    b.ne 1b
    LEAVE
