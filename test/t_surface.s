; surface.s: a picture in numbers of what the rules put down, time per chunk, and wg_surface of the oracle.
; Whole chunks are compared in t_carver.s, since vanilla carves in the same pass.
;   tools/t.sh surface climate vterrain density noise rng jmath pack json
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "test/wgtest.inc"
.zerofill __DATA,__bss,blocks,98304*2,4
.zerofill __DATA,__bss,marks,12288,4
.zerofill __DATA,__bss,counts,65536*8,4
.section __DATA,__const
.p2align 3
dimn: .quad Ld0, Ld1, Ld2
.section __TEXT,__cstring,cstring_literals
Ld0: .asciz "overworld"
Ld1: .asciz "nether"
Ld2: .asciz "end"
.text
.include "test/wgbiome.inc"
Linit:
    ENTER
    mov x19, x0
    bl Lclimate
    mov x0, x19
    CKCALL _sf_init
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
1:  mov w19, #0
2:  mov w0, w19
    bl Ttime
    add w19, w19, #1
    cmp w19, #3
    b.ne 2b
    bl Tbands
    bl Tcolumns
    CSTR x0, "surface"
    bl _t_done
    LEAVE

; w0 = dimension: 8 x 8 chunks, printing time and the blocks they hold
Ttime:
    ENTER 64
    mov w20, w0
    mov x0, #1234
    mov w1, w20
    bl Lworld
    mov x21, x0
    mov x22, x1
    ADR x0, counts
    mov x1, #65536*8
    bl _bzero
    mov x26, #0
    mov x27, #0
    mov x25, #0                     ; marks
    mov x24, #0
1:  mov x0, x22
    and w1, w24, #7
    lsr w2, w24, #3
    sub w2, w2, #60
    CKCALL _wt_begin
    mov x0, x22
    CKCALL _cm_begin
    bl _rt_time_ns
    mov x28, x0
    mov x0, x22
    ADR x1, blocks
    mov x2, #0
    ADR x3, marks
    CKCALL _sf_chunk
    bl _rt_time_ns
    sub x9, x0, x28
    add x27, x27, x9
    ADR x9, blocks
    ldr w10, [x21, #WG_DHEIGHT]
    lsl w10, w10, #8
    ADR x11, counts
2:  ldrh w13, [x9], #2
    ldr x14, [x11, x13, lsl #3]
    add x14, x14, #1
    str x14, [x11, x13, lsl #3]
    subs w10, w10, #1
    b.ne 2b
    add w24, w24, #1
    cmp w24, #64
    b.ne 1b
    ADR x9, dimn
    ldr x9, [x9, w20, uxtw #3]
    lsr x27, x27, #6
    stp x9, x27, [sp]
    CSTR x0, "%s: surface pass %ld ns per chunk. Blocks in 64 chunks:"
    bl _printf
    ADR x23, counts
    mov x24, #0
3:  ldr x25, [x23, x24, lsl #3]
    cbz x25, 4f
    mov w0, w24
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    CSTR x0, "minecraft:block"
    bl _reg_name
    add x9, x0, #10
    stp x9, x25, [sp]
    CSTR x0, " %s=%ld"
    bl _printf
4:  add x24, x24, #1
    cmp x24, #65536
    b.ne 3b
    CSTR x0, "\n"
    bl _printf
    LEAVE

; surface depth, preliminary level, secondary depth and band of single columns
Tcolumns:
    ENTER 64
    bl Lstates
    cbz w0, 9f
    CSTR x0, "wg_surface.bin"
    mov x1, #40
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
1:  ldr x0, [x19]
    mov w1, #0
    bl Lworld
    mov x21, x1
    mov x0, x1
    CKCALL _dn_reset_wt
    mov x0, x21
    ldp w1, w2, [x19, #8]
    mov x3, sp
    CKCALL _sf_column
    fmov x23, d0
    ldp w0, w9, [x19, #16]
    ldr w10, [sp]
    cmp w0, w10
    cset w0, eq
    CHECK "surface depth", x20
    ldp w9, w10, [x19, #16]
    ldr w10, [sp, #4]
    ldr w9, [x19, #20]
    cmp w9, w10
    cset w0, eq
    CHECK "preliminary surface", x20
    ldr x9, [x19, #24]
    cmp x9, x23
    cset w0, eq
    CHECK "secondary depth", x20
    ldr w9, [x19, #32]
    ADR x10, wg_map
    ldr w9, [x10, w9, uxtw #2]
    ldr w10, [sp, #8]
    cmp w9, w10
    cset w0, eq
    CHECK "clay band", x20
    add x19, x19, #40
    subs x20, x20, #1
    b.ne 1b
9:  LEAVE
_dn_reset_wt:
    ldr x0, [x0, #WT_SC]
    b _dn_reset

; surface.s takes for granted that the terracotta of the bands can be carved and is no fluid
Tbands:
    ENTER
    mov w0, #0
    CSTR x1, "minecraft:uncarvable"
    bl _tag_find
    mov w19, w0
    mvn w0, w0
    lsr w0, w0, #31
    CHECK "tag uncarvable", x19
.irp name, terracotta, orange_terracotta, yellow_terracotta, brown_terracotta, red_terracotta, white_terracotta, light_gray_terracotta
    CSTR x0, "minecraft:\name"
    bl _blk_find
    mov w1, w0
    mov w0, w19
    bl _tag_has
    eor w0, w0, #1
    CHECK "\name can be carved", x19
.endr
    LEAVE
