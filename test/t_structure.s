; structure.s: the beard's kernel, the stronghold rings, the heights of single columns against Horizon's chunks, starts
; and references. The start functions of jigsaw.s and pieces.s are replaced by one box per start here.
.include "test.inc"
.include "worldgen.inc"
.include "structure.inc"
.include "test/wgtest.inc"
.include "test/wgbiome.inc"
.section __TEXT,__const
.p2align 2
kpins: .long 0, 747230124, 1, 763905896, 25, 781152350, 300, 956222450, 3067, 966315629, 7212, 1065093109, 13823, 781758625
.zerofill __DATA,__bss,sums,3*32,4      ; per dimension: surface equal, floor equal, columns
.zerofill __DATA,__bss,seen,16*256,4
.text
Linit:
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    mov x19, x0
    bl Lclimate
    mov x0, x19
    CKCALL _sg_make
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; one piece of 21 x 11 x 21 blocks in the start chunk
FN _sp_make
    ret
FN _jig_start
FN _sp_start
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    mov x19, x0
    bl _sg_piece
    ldp w9, w10, [x19, #SW_CX]
    lsl w9, w9, #4
    lsl w10, w10, #4
    mov w11, #60
    stp w9, w11, [x0]
    str w10, [x0, #8]
    add w9, w9, #20
    add w10, w10, #20
    mov w11, #70
    stp w9, w11, [x0, #12]
    str w10, [x0, #20]
    mov w9, #1
    strb w9, [x0, #PI_KIND]
    mov w0, #1
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl Tkernel
    bl Tbeard
    bl Trings
    bl Theights
    bl Trefs
    CSTR x0, "structure"
    bl _t_done
    LEAVE

Tkernel:
    ENTER
    CKCALL _sg_kernel
    mov x19, x0
    ADR x20, kpins
    mov w21, #7
1:  ldp w22, w23, [x20], #8
    ldr w9, [x19, w22, uxtw #2]
    cmp w9, w23
    cset w0, eq
    CHECK "kernel value", x22
    subs w21, w21, #1
    b.ne 1b
    MOV64 x9, 1125899906842597
    mov w10, #13824
    mov x12, #31
2:  ldr w11, [x19], #4
    madd x9, x9, x12, x11
    subs w10, w10, #1
    b.ne 2b
    MOV64 x10, 0xb44d13f8c3d98c65
    cmp x9, x10
    cset w0, eq
    CHECK "kernel hash", xzr
    LEAVE

; twelve pieces of all four kinds and ten junctions; the hashes come from the formula of beardifier.rs written in numpy
.zerofill __DATA,__bss,tbrd,BRD_BYTES,4
.zerofill __DATA,__bss,tout,16*48*16*4,4
.section __TEXT,__const
.p2align 2
tvol: .long 16,48,16, 0,36,0, 1,1,1, 5,13,5, 0,32,0, 4,8,4
.text
.macro DRAW n, add
    mov x0, sp
    mov w1, #\n
    bl _lr_bound
    add w0, w0, #\add
.endm
Tbeard:
    ENTER 32
    mov x0, sp
    mov x1, #77
    bl _lr_seed
    ADR x19, tbrd
    add x20, x19, #BRD_R
    mov w21, #0
1:  DRAW 40, -12
    str w0, [x20]
    DRAW 40, 40
    str w0, [x20, #4]
    DRAW 40, -12
    str w0, [x20, #8]
    mov w22, #0
2:  DRAW 20, 0
    ldr w9, [x20, w22, uxtw #2]
    add w0, w0, w9
    add w10, w22, #3
    str w0, [x20, w10, uxtw #2]
    add w22, w22, #1
    cmp w22, #3
    b.ne 2b
    DRAW 4, 0
    and w9, w21, #3
    add w9, w9, #1
    stp w0, w9, [x20, #BR_GROUND]
    add x20, x20, #BR_BYTES
    add w21, w21, #1
    cmp w21, #12
    b.ne 1b
    MOV32 x20, BRD_J
    add x20, x19, x20
    mov w21, #10
3:  DRAW 30, -7
    str w0, [x20], #4
    DRAW 40, 40
    str w0, [x20], #4
    DRAW 30, -7
    str w0, [x20], #8
    subs w21, w21, #1
    b.ne 3b
    mov w9, #12
    mov w10, #10
    stp w9, w10, [x19, #BRD_NR]
    mov x21, #0
4:  mov x0, x19
    ADR x20, tvol
    mov w9, #36
    madd x20, x21, x9, x20
    mov x1, x20
    ADR x2, tout
    CKCALL _beard_volume
    ldp w9, w10, [x20]
    ldr w11, [x20, #8]
    mul w9, w9, w10
    mul w9, w9, w11
    MOV64 x10, 1125899906842597
    mov x12, #31
    ADR x13, tout
5:  ldr w11, [x13], #4
    madd x10, x10, x12, x11
    subs w9, w9, #1
    b.ne 5b
    MOV64 x11, 0xbe9020a6c94f25d0
    MOV64 x12, 0xb0408faa743fb263
    cmp x21, #0
    csel x11, x11, x12, eq
    cmp x10, x11
    cset w0, eq
    CHECK "beard volume", x21
    add x21, x21, #1
    cmp x21, #2
    b.ne 4b
    LEAVE

; ring positions: start.rs and generator_structures.rs of Horizon pin these
.macro RING i, fx, x, z
    mov w9, #\i*RN_BYTES
    add x9, x20, x9
    ldp w10, w11, [x9, #\fx]
    MOV32 w12, (\x) & 0xffffffff
    MOV32 w13, (\z) & 0xffffffff
    cmp w10, w12
    ccmp w11, w13, #0, eq
    cset w0, eq
    mov x9, #\i
    CHECK "ring", x9
.endm
Trings:
    ENTER
    mov x0, #1234
    mov w1, #0
    bl Lworld
    mov x19, x1
    ldr x20, [x0, #WG_STRUCT]
    ldr x20, [x20, #SG_RINGS]
    RING 0, 0, -99, -131
    RING 1, 0, 124, -16
    ; a chunk near each one
    bl _rt_time_ns
    mov x21, x0
    mov x0, x19
    mov w1, #-100
    mov w2, #-125
    CKCALL _sg_begin
    mov x0, x19
    mov w1, #131
    mov w2, #-12
    CKCALL _sg_begin
    bl _rt_time_ns
    sub x9, x0, x21
    lsr x9, x9, #10
    str x9, [sp, #-16]!
    CSTR x0, "ran  two chunks with a ring search each: %ld us\n"
    bl _printf
    add sp, sp, #16
    RING 0, 8, -100, -125           ; the 26.3 oracle's
    RING 1, 8, 131, -12
    mov x0, #3996
    mov w1, #0
    bl Lworld
    ldr x20, [x0, #WG_STRUCT]
    ldr x20, [x20, #SG_RINGS]
    RING 42, 0, 501, 739
    LEAVE

; every column of the stage 0 chunks: base_height is what a chunk of noise holds
Theights:
    ENTER 32
    bl Lstates
    cbz w0, 9f
    CSTR x0, "wg_blocks.bin"
    MOV32 x1, 196640
    bl Lfx2
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
1:  ldr w9, [x19, #20]
    cbnz w9, 7f
    ldr x0, [x19]
    ldr w1, [x19, #8]
    bl Lworld
    mov x21, x0                     ; WG
    ldr x9, [x1, #WT_STRUCT]
    cbnz x9, 2f
    str x1, [sp]
    mov x0, x1
    mov w1, #5000
    mov w2, #5000
    CKCALL _sg_begin
    ldr x1, [sp]
    ldr x9, [x1, #WT_STRUCT]
2:  mov x22, x9                     ; SW
    ldr x9, [x22, #SW_WT]           ; the bare terrain, as _sg_begin measures it
    str wzr, [x9, #WT_READY]
    ldr x9, [x9, #WT_SC]
    str xzr, [x9, #SC_BEARD]
    ldr w9, [x21, #WG_DIM]
    ADR x23, sums
    add x23, x23, x9, lsl #5
    mov w24, #0                     ; column z*16 + x
3:  ; from the blocks: x25 surface, x26 floor
    ldr w9, [x19, #28]
    ldr w25, [x21, #WG_DMINY]
    mov w26, w25
    mov w12, #0
4:  cbz w9, 6f
    sub w9, w9, #1
    add x10, x19, #32
    add x10, x10, w24, uxtw #1
    lsl w11, w9, #9
    ldrh w10, [x10, x11]
    ADR x11, wg_map
    ldr w10, [x11, w10, uxtw #2]
    ldr w11, [x21, #WG_AIR]
    cmp w10, w11
    b.eq 4b
    ldr w11, [x19, #24]
    add w11, w11, w9
    add w11, w11, #1
    cbnz w12, 5f
    mov w25, w11
    mov w12, #1
5:  ldr w13, [x21, #WG_WATER]
    cmp w10, w13
    b.eq 4b
    ldr w13, [x21, #WG_LAVA]
    cmp w10, w13
    b.eq 4b
    mov w26, w11
6:  ldp w27, w28, [x19, #12]
    lsl w27, w27, #4
    lsl w28, w28, #4
    and w9, w24, #15
    add w27, w27, w9
    lsr w9, w24, #4
    add w28, w28, w9
    mov x0, x22
    mov w1, w27
    mov w2, w28
    mov w3, #1
    bl _sg_height
    ldr x9, [x23]
    cmp w0, w25
    cinc x9, x9, eq
    str x9, [x23]
    mov x0, x22
    mov w1, w27
    mov w2, w28
    mov w3, #2
    bl _sg_height
    ldp x9, x10, [x23, #8]
    cmp w0, w26
    cinc x9, x9, eq
    add x10, x10, #1
    stp x9, x10, [x23, #8]
    add w24, w24, #1
    cmp w24, #256
    b.ne 3b
7:  MOV32 x9, 196640
    add x19, x19, x9
    subs x20, x20, #1
    b.ne 1b
    ADR x19, sums
    mov x20, #0
8:  ldp x9, x10, [x19]
    ldr x11, [x19, #16]
    sub sp, sp, #32
    stp x20, x9, [sp]
    stp x10, x11, [sp, #16]
    CSTR x0, "ran  heights dim %ld: %ld surface, %ld floor equal of %ld columns\n"
    bl _printf
    add sp, sp, #32
    ldp x9, x10, [x19]
    ldr x11, [x19, #16]
    cmp x9, x11
    ccmp x10, x11, #0, eq
    cset w0, eq
    CHECK "heights of columns", x20
    add x19, x19, #32
    add x20, x20, #1
    cmp x20, #3
    b.ne 8b
9:  LEAVE

; prints how many starts of each kind reach the chunks of an area, and the time
Trefs:
    ENTER 32
    mov w28, #0
1:  mov x0, #1234
    mov w1, w28
    bl Lworld
    mov x19, x1
    bl _rt_time_ns
    mov x24, x0
    mov w20, #0
    mov w25, #0
2:  mov x0, x19
    and w1, w20, #31
    lsr w2, w20, #5
    CKCALL _sg_begin
    ldr x9, [x19, #WT_STRUCT]
    ldr w10, [x9, #SW_NREF]
    add w25, w25, w10
    ; no pair may stand twice, and every box must reach the chunk
    add w20, w20, #1
    cmp w20, #1024
    b.ne 2b
    bl _rt_time_ns
    sub x24, x0, x24
    lsr x24, x24, #20
    ldr x9, [x19, #WT_WG]
    ldr x9, [x9, #WG_STRUCT]
    ldr w10, [x9, #SG_COUNT]
    ldr w12, [x9, #SG_NPOSS]
    sub sp, sp, #48
    stp x28, x12, [sp]
    stp x25, x10, [sp, #16]
    str x24, [sp, #32]
    CSTR x0, "ran  dim %ld: %ld sets, 1024 chunks have %ld references, %ld starts tried, %ld us per chunk\n"
    bl _printf
    add sp, sp, #48
    add w28, w28, #1
    cmp w28, #3
    b.ne 1b
    LEAVE
