; decorate.s, feat_eval.s, feat_surv.s: the three dimensions compiled from the pack with their feature order, block
; access with heightmaps over nine flat chunks, guards, ticks, seeds.
;   sh test/t_decorate.sh t_decorate && build/t_decorate/t_decorate
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.include "featpriv.inc"
.zerofill __DATA,__bss,tab,72,3
.zerofill __DATA,__bss,_sb_dummy,8,3
.text
; mkworld(w0 dimension) -> x0 DW*. Fills tab with nine flat chunks around (3, -2): stone to y 62, grass at 63
FN mkworld
    ENTER
    mov w20, w0
    bl _wa_open
    mov x0, #1234
    mov w1, w20
    mov x2, #0
    mov x3, #0
    bl _wg_make
    mov x19, x0
    CKCALL _sg_make                 ; loads the templates that features use
    mov x0, x19
    CKCALL _dc_make
    mov x0, x19
    bl _wt_new
    CKCALL _dc_new
    mov x19, x0
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w23, w0
    CSTR x0, "minecraft:grass_block"
    bl _st_find
    mov w24, w0
    ADR x21, tab
    mov w22, #0
1:  mov x0, #1
    MOV32 x1, PC_SIZE
    bl _calloc
    str x0, [x21, w22, uxtw #3]
    mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w11, w11, #2
    sub w10, w10, #3
    stp w11, w10, [x0, #PC_X]
    ldr x9, [x19, #DW_WG]
    ldp w10, w11, [x9, #WG_DMINY]
    stp w10, w11, [x0, #PC_MINY]
    add x12, x0, #PC_BLOCKS
    mov w13, #63
    sub w13, w13, w10               ; layers of stone
    lsl w13, w13, #8
2:  strh w23, [x12], #2
    subs w13, w13, #1
    b.ne 2b
    mov w13, #256
3:  strh w24, [x12], #2
    subs w13, w13, #1
    b.ne 3b
    add x12, x0, #PC_MAPS
    mov w13, #6*256
    mov w14, #64
4:  strh w14, [x12], #2
    subs w13, w13, #1
    b.ne 4b
    add w22, w22, #1
    cmp w22, #9
    b.ne 1b
    mov x0, x19
    mov w1, #3
    mov w2, #-2
    ADR x3, tab
    CKCALL _dc_begin
    mov x0, x19
    LEAVE

; porder(DD*, w1 dimension): the feature order as text
FN porder
    ENTER 64
    mov x19, x0
    str x1, [sp]
    add x0, sp, #16
    mov x1, #48
    CSTR x2, "build/t_decorate/order_%ld.txt"
    bl _snprintf
    add x0, sp, #16
    CSTR x1, "w"
    bl _fopen
    mov x20, x0
    ldr w21, [x19, #DD_NSTEPS]
    ldr x22, [x19, #DD_STEPS]
    mov w23, #0
    mov x25, #0
1:  cmp w23, w21
    b.hs 9f
    ldr w24, [x22, #DS_N]
    ldr x26, [x22, #DS_LIST]
    mov w27, #0
2:  cmp w27, w24
    b.hs 3f
    ldr x9, [x26, w27, uxtw #3]
    ldr x9, [x9, #PF_NAME]
    stp x23, x9, [sp]
    mov x0, x20
    CSTR x1, "%ld %s\n"
    bl _fprintf
    add w27, w27, #1
    add x25, x25, #1
    b 2b
3:  add x22, x22, #DS_SIZE
    add w23, w23, #1
    b 1b
9:  mov x0, x20
    bl _fclose
    stp x21, x25, [sp]
    ldr x9, [x19, #DD_MEM]
    str x9, [sp, #16]
    CSTR x0, "steps %ld, features %ld, bytes %ld\n"
    bl _printf
    LEAVE

; thrower(DW*, ctx): takes scratch, then fails when ctx is 1
thrower:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x1, #1000
    bl _dc_tmp
    ldp x0, x1, [sp, #16]
    cbz x1, 1f
    mov x19, #77
    mov x25, #78
    fmov d9, #2.0
    MOV32 w1, 100000
    mov w2, #0
    mov w3, #0
    bl _dc_get
1:  mov w0, #5
    ldp x29, x30, [sp], #32
    ret

.macro SET x, y, z, st, fl
    mov x0, x19
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w4, \st
    mov w5, #\fl
    CKCALL _dc_set
.endm
.macro HAS x, y, z, st
    mov x0, x19
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    CKCALL _dc_get
    cmp w0, \st
    cset w0, eq
.endm
.macro MAP kind, x, z, want, name
    mov x0, x19
    mov w1, #\kind
    mov w2, #\x
    mov w3, #\z
    CKCALL _dc_heightat
    mov w20, w0
    mov w9, #\want
    cmp w0, w9
    cset w0, eq
    CHECK "\name", x20
.endm
.macro ST r, name
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov \r, w0
.endm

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
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    mov w21, #2
2:  mov w0, w21
    bl mkworld
    mov x19, x0
    ldr x0, [x19, #DW_DD]
    mov w1, w21
    bl porder
    subs w21, w21, #1
    b.pl 2b
    ; types without code
    ADR x20, _dc_missing
3:  ldrb w9, [x20]
    cbz w9, 4f
    str x20, [sp]
    CSTR x0, "not ported: %s\n"
    bl _printf
    add x20, x20, #64
    b 3b
4:  ; x19 = the overworld's worker, chunk (3, -2): x 48..63, z -32..-17
    ST w22, stone
    ST w23, oak_leaves
    ST w24, water
    ST w25, short_grass
    ST w26, chest
    ST w27, brown_mushroom
    ST w28, grass_block
    HAS 50, 63, -20, w28
    CHECK "grass on top", xzr
    HAS 32, 10, -48, w22
    CHECK "stone in the corner chunk", xzr
    HAS 50, 400, -20, w0
    ldr x9, [x19, #DW_DD]
    ldr w9, [x9, #DD_VOID]
    str w9, [sp, #16]
    mov x0, x19
    mov w1, #50
    mov w2, #400
    mov w3, #-20
    bl _dc_get
    ldr w9, [sp, #16]
    cmp w0, w9
    cset w0, eq
    CHECK "void air above", xzr
    SET 50, 70, -20, w22, 2
    CHECK "set in the middle", xzr
    HAS 50, 70, -20, w22
    CHECK "reads back", xzr
    MAP PH_SURFACE, 50, -20, 71, "surface after stone"
    MAP PH_FLOOR, 50, -20, 71, "floor after stone"
    MAP PH_NOLEAVES, 50, -20, 71, "no leaves after stone"
    MAP PH_SURFACE_WG, 50, -20, 64, "surface wg is frozen"
    SET 50, 75, -20, w23, 2
    MAP PH_MOTION, 50, -20, 76, "motion after leaves"
    MAP PH_NOLEAVES, 50, -20, 71, "no leaves after leaves"
    SET 50, 76, -20, w24, 2
    MAP PH_MOTION, 50, -20, 77, "motion after water"
    MAP PH_FLOOR, 50, -20, 76, "floor after water"
    SET 50, 78, -20, w25, 2
    MAP PH_SURFACE, 50, -20, 79, "surface after grass"
    MAP PH_MOTION, 50, -20, 77, "motion after grass"
    ldr x9, [x19, #DW_DD]
    ldr w21, [x9, #DD_AIR]
    SET 50, 78, -20, w21, 2
    SET 50, 76, -20, w21, 2
    SET 50, 75, -20, w21, 2
    MAP PH_SURFACE, 50, -20, 71, "surface after air"
    MAP PH_MOTION, 50, -20, 71, "motion after air"
    SET 50, 70, -20, w21, 2
    MAP PH_SURFACE, 50, -20, 64, "surface back"
    MAP PH_FLOOR, 50, -20, 64, "floor back"
    SET 100, 70, -20, w22, 2
    cmp w0, #0
    cset w0, eq
    CHECK "set outside the nine chunks is refused", xzr
    ; survival and faces
.macro SURV y, st, want, name
    mov x0, x19
    mov w1, #50
    mov w2, #\y
    mov w3, #-20
    mov w4, \st
    CKCALL _dc_survives
    cmp w0, #\want
    cset w0, eq
    CHECK "\name", xzr
.endm
    SURV 64, w25, 1, "short grass on grass"
    SURV 65, w25, 0, "short grass on air"
    SURV 40, w25, 0, "short grass in stone"
    SURV 64, w27, 1, "mushroom without light"
    mov x0, x19
    mov w1, #50
    mov w2, #63
    mov w3, #-20
    mov w4, #1
    CKCALL _dc_sturdy
    CHECK "grass is sturdy", xzr
    mov x0, x19
    mov w1, #50
    mov w2, #64
    mov w3, #-20
    mov w4, #1
    CKCALL _dc_sturdy
    eor w0, w0, #1
    CHECK "air is not", xzr
    ; two leaves side by side and a log: the distances and their ticks
    ST w20, oak_log
    SET 50, 80, -20, w20, 19
    SET 51, 80, -20, w23, 19
    mov x0, x19
    mov w1, #50
    mov w2, #80
    mov w3, #-20
    mov w4, #5
    mov w5, #3
    CKCALL _dc_shapeface
    ADR x9, tab
    ldr x9, [x9, #32]
    ldr w0, [x9, #PC_BTICKS+8]
    str w0, [sp, #16]
    cmp w0, #1
    cset w0, eq
    CHECK "one tick for the leaf", xzr
    ; guards
    str x19, [sp, #24]
    mov x20, #0
5:  mov x0, x19
    ldr x21, [x19, #DW_TMPTOP]
    ADR x1, thrower
    mov x2, x20
    CKCALL _dc_guard
    eor w9, w20, #1
    cmp w0, w9
    cset w0, eq
    CHECK "guard's answer", x20
    ldr x9, [x19, #DW_TMPTOP]
    cmp x9, x21
    cset w0, eq
    CHECK "guard gives scratch back", x20
    add x20, x20, #1
    cmp x20, #2
    b.ne 5b
    CSTR x0, "decorate"
    bl _t_done
    LEAVE
