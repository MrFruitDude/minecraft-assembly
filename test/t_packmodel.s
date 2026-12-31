; model.s with resource packs. Run: python3 -I test/respack_run.py models
; Needs the data pack and the player's jar; the packs are made by respack_run.py in RP_HOME. Lines of standard input:
;   load            _model_init and what came out: result, layers of the three arrays, their sides
;   apply           _rp_apply before it
;   tile NAME       width, height, side it is drawn with, array, top left texel, 1 = animated
;   state NAME      the pictures of its quads, each with how many
;   item NAME       layers, quads, pictures
;   mem  time       most memory so far in MB, microseconds of the last load
.include "test.inc"
.include "parity.inc"
.ifndef TI_SIZE                 ; docs/PARITY-model.md
.set TI_NAME, 0
.set TI_FLAGS, 8
.set TI_W, 20
.set TI_H, 22
.set IL_COUNT, 8
.set IL_NFLAT, 113
.set IL_PARTICLE, 114
.set IL_FLAT, 116
.set IL_SIZE, 160
.endif
.zerofill __DATA,__bss,home,8,3
.zerofill __DATA,__bss,opts,8,3
.zerofill __DATA,__bss,line,4096,3
.zerofill __DATA,__bss,mq,272,4
.zerofill __DATA,__bss,il,(16 * IL_SIZE),4
.zerofill __DATA,__bss,took,8,3
.zerofill __DATA,__bss,rgba,32,3
.text
.macro PRINT fmt, a=xzr, b=xzr, c=xzr, d=xzr, e=xzr, f=xzr
    stp \e, \f, [sp, #-16]!
    stp \c, \d, [sp, #-16]!
    stp \a, \b, [sp, #-16]!
    CSTR x0, "\fmt"
    bl _printf
    add sp, sp, #48
.endm
.macro IS word, to
    mov x0, x19
    CSTR x1, "\word"
    bl _strcmp
    cbz w0, \to
.endm
.p2align 2
script:
    ENTER 160
1:  ADR x19, line
    GOT x9, ___stdinp
    ldr x2, [x9]
    mov x0, x19
    mov w1, #4096
    bl _fgets
    cbz x0, 9f
    mov x0, x19
    CSTR x1, "\n"
    bl _strcspn
    strb wzr, [x19, x0]
    PRINT "%s =", x19
    mov x0, x19
    mov w1, #' '
    bl _strchr
    cbz x0, 2f
    strb wzr, [x0], #1
2:  mov x20, x0
    IS "load", Lload
    IS "apply", Lapply
    IS "tile", Ltile
    IS "state", Lstate
    IS "item", Litem
    IS "mem", Lmem
    IS "jar", Ljar
    IS "time", Ltime
    PRINT " ?"
Lend:
    PRINT "\n"
    b 1b
9:  LEAVE
Lapply:
    bl _rp_apply
Lload:
    ADR x22, rgba                   ; pictures of the last load
    mov w21, #0
1:  ldr x0, [x22, w21, uxtw #3]
    str xzr, [x22, w21, uxtw #3]
    bl _free
    add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    bl _rt_time_ns
    mov x21, x0
    CKCALL _model_init
    mov w23, w0
    bl _rt_time_ns
    sub x21, x0, x21
    mov x9, #1000
    udiv x21, x21, x9
    ADR x9, took
    str x21, [x9]
    sxtw x23, w23
    PRINT " %d", x23
    tbnz w23, #31, Lend
    mov x0, sp
    bl _model_tiles
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    PRINT " %d %d %d", x9, x10, x11
    mov w21, #0
2:  mov w0, w21
    CKCALL _model_tile_side
    mov w24, w0
    PRINT " %d", x24
    mul w24, w24, w24
    ldr w9, [sp, w21, uxtw #2]
    umull x0, w9, w24
    lsl x0, x0, #2
    add x0, x0, #4
    bl _malloc
    str x0, [x22, w21, uxtw #3]
    mov x1, x0
    mov w0, w21
    bl _model_tile_rgba
    add w21, w21, #1
    cmp w21, #3
    b.lo 2b
    b Lend
Ltile:
    mov x0, x20
    CKCALL _model_tile_find
    tbnz w0, #31, 1f
    mov w21, w0
    bl _model_tile_info
    mov x22, x0
    lsr w23, w21, #14
    mov w0, w23
    bl _model_tile_side
    mov w24, w0
    mul w9, w24, w24
    and w10, w21, #0x3fff
    umull x9, w9, w10
    ADR x10, rgba
    ldr x10, [x10, w23, uxtw #3]
    ldr w9, [x10, x9, lsl #2]
    rev w9, w9
    ldrh w10, [x22, #TI_W]
    ldrh w11, [x22, #TI_H]
    ldr w12, [x22, #TI_FLAGS]
    ubfx w12, w12, #2, #1
    PRINT " %d %d %d %d %08x %d", x10, x11, x24, x23, x9, x12
    b Lend
1:  PRINT " -"
    b Lend
; name(w0 tile, w1 how many)
name:
    ENTER
    mov w19, w1
    bl _model_tile_info
    ldr x9, [x0, #TI_NAME]
    PRINT " %s:%d", x9, x19
    LEAVE
Lstate:
    mov x0, x20
    bl _st_find
    tbnz w0, #31, 9f
    mov w1, #0
    mov w2, #0
    mov w3, #0
    ADR x4, mq
    CKCALL _model_quads
    mov w22, w0
    ADR x23, mq
    add x23, x23, #16
1:  cbz w22, Lend
    ldp x24, x25, [x23], #16
    sub w22, w22, #1
2:  cbz w25, 1b
    ldrh w26, [x24, #BQ_TILE]
    mov w27, #0
3:  add w27, w27, #1
    add x24, x24, #BQ_SIZE
    subs w25, w25, #1
    b.eq 4f
    ldrh w9, [x24, #BQ_TILE]
    cmp w9, w26
    b.eq 3b
4:  mov w0, w26
    mov w1, w27
    bl name
    b 2b
9:  PRINT " no such state"
    b Lend
Litem:
    mov x0, x20
    bl _item_find
    tbnz w0, #31, 9b
    mov w1, #5
    mov x2, #0
    ADR x3, il
    mov w4, #16
    CKCALL _model_item
    mov w22, w0
    PRINT " %d", x22
    ADR x23, il
1:  cbz w22, Lend
    ldrb w9, [x23, #IL_NFLAT]
    ldrh w0, [x23, #IL_FLAT]
    ldrh w10, [x23, #IL_PARTICLE]
    cmp w9, #0
    csel w0, w0, w10, ne
    ldr w1, [x23, #IL_COUNT]
    bl name
    add x23, x23, #IL_SIZE
    sub w22, w22, #1
    b 1b
Lmem:
    mov w0, #0
    mov x1, sp
    bl _getrusage
    ldr x9, [sp, #32]
    lsr x9, x9, #20
    PRINT " %ld", x9
    b Lend
Ljar:
    bl _assets_jar
    PRINT " %s", x0
    b Lend
Ltime:
    ADR x9, took
    ldr x9, [x9]
    PRINT " %ld", x9
    b Lend

.globl _main
.p2align 2
_main:
    ENTER 1040
    CSTR x0, "RP_HOME"
    bl _getenv
    ADR x9, home
    str x0, [x9]
    cbz x0, 9f
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _assets_open
    cbnz w0, 8f
    bl _opt_new
    ADR x9, opts
    str x0, [x9]
    ADR x9, home
    ldr x9, [x9]
    stp x9, xzr, [sp, #-16]!
    add x0, sp, #16
    mov x1, #1024
    CSTR x2, "%s/options.txt"
    bl _snprintf
    add sp, sp, #16
    mov x1, sp
    ADR x0, opts
    ldr x0, [x0]
    bl _opt_load
    ADR x0, home
    ldr x0, [x0]
    ADR x1, opts
    ldr x1, [x1]
    bl _rp_init
    bl script
    GOT x9, _t_failures
    ldr x0, [x9]
    LEAVE
8:  PRINT "SKIP, no data pack or no Minecraft on this Mac\n"
9:  mov w0, #0
    LEAVE
