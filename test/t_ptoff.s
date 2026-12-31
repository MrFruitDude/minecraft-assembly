; _pt_off of particle.s: what happens in a level without the player shows nothing, not even a tick later. sh test/ptoff.sh
.include "test.inc"
.set WORLD, 0x20000
.zerofill __DATA,__bss,world,WORLD,4
.text
.p2align 2
; put(w0 which): one of the ways, near the camera
put:
    ENTER
    mov w19, w0
    fmov d0, #1.0
    fmov d1, #1.0
    fmov d2, #1.0
    cbnz w19, 1f
    mov w0, #-1                     ; only the debris
    mov x1, #0
    mov w2, #40
    mov x3, #0
    mov w4, #2
    fmov s3, #4.0
    CKCALL _pt_explosion
    b 9f
1:  cmp w19, #1
    b.ne 2f
    CSTR x0, "minecraft:crit"
    bl kind
    mov x1, #0
    mov w2, #-1
    mov w3, #3
    fmov d3, #1.0
    fmov d4, #1.0
    CKCALL _pt_tracking
    b 9f
2:  mov w1, #1
    mov w2, #1
    mov w3, #1
    CKCALL _pt_pot
9:  LEAVE
kind:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    CSTR x0, "minecraft:particle_type"
    bl _reg_find
    bl _pt_type
    ldp x29, x30, [sp], #16
    ret
FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    bl _jm_init
    bl _assets_open
    bl _model_init
    bl _pt_init
    mov w19, #0                     ; the way, twice: with the switch and without
1:  bl _pt_clear
    and w9, w19, #1
    eor w9, w9, #1
    ADR x10, _pt_off
    str w9, [x10]
    lsr w0, w19, #1
    bl put
    ADR x10, _pt_off
    str wzr, [x10]                  ; the player's own level goes on
    bl _pt_count
    mov w20, w0
    ADR x0, world
    bl _pt_tick
    bl _pt_count
    add w20, w20, w0
    cmp w20, #0
    cset w9, ne
    and w10, w19, #1
    cmp w9, w10
    cset w0, eq
    CHECK "particles only without _pt_off", x19
    add w19, w19, #1
    cmp w19, #6
    b.lo 1b
    CSTR x0, "ptoff"
    bl _t_done
    LEAVE

; what the linked modules want of others
.macro NONE n
FN \n
    mov x0, #0
    ret
.endm
NONE _bc_tint
NONE _blk_pistonboxes
NONE _world_get_block
NONE _world_get_chunk
.globl _font_widths, _blk_npistons, _lvl_main
.zerofill __DATA,__common,_font_widths,256,3
.zerofill __DATA,__common,_blk_npistons,4,2
.zerofill __DATA,__common,_lvl_main,0x20000,4
