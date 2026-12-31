; What the particles cost: nanoseconds of a tick and of a frame with 0, 1,000 and 16,000 of them alive, and of the
; 1,334 blocks looked at each tick. Prints only; the middle and the 95th of 200 samples.
;   TN=ptbench tools/t.sh particle ../test/stub_level blocks pack player jmath rng assets json model textures
.include "test.inc"
.include "parity.inc"
.set SAMPLES, 200
.set MAXN, 16384
.section __DATA,__const
.p2align 3
wanted: .long 0, 1000, 16000, -1
; smoke, flame, block, portal, falling dust, happy villager, crit, cloud, snowflake, enchant
names:
.macro NM n
    .section __TEXT,__cstring,cstring_literals
Ln\@: .asciz "minecraft:\n"
    .section __DATA,__const
    .quad Ln\@
.endm
NM smoke
NM flame
NM block
NM portal
NM falling_dust
NM happy_villager
NM crit
NM cloud
NM snowflake
NM enchant
.set NKIND, 10
vp:                                 ; as in t_particle.s
    .single -0.595015005, 0.249850405, 0, -0.572048623, 0, 1.12763114, 0, 0.342020143, -0.456571072, -0.325611388, 0, 0.74550828, 0, 0, 0.05, 0
cam: .double 0.5, 4.0, 0.5
.zerofill __DATA,__bss,kinds,NKIND*4,3
.zerofill __DATA,__bss,po,112,4
.zerofill __DATA,__bss,times,SAMPLES*8,3
.zerofill __DATA,__bss,quads,MAXN*2*64,4
.zerofill __DATA,__bss,counts,8,3
.zerofill __DATA,__bss,pa,40,3
.zerofill __DATA,__bss,rnd,8,3
.text
.p2align 2
; -> d0 in -1..1
r1: ADR x9, rnd
    ldr x10, [x9]
    MOV64 x11, 6364136223846793005
    mul x10, x10, x11
    add x10, x10, #1
    str x10, [x9]
    asr x10, x10, #11
    scvtf d0, x10
    MOV64 x11, 0x3cb0000000000000   ; 2^-52
    fmov d1, x11
    fmul d0, d0, d1
    ret
; every living particle gets a long life
forever:
    ENTER
    mov w0, #0
    bl _pt_debug
    ldr w20, [x0, #164]
    mov w0, #1
    bl _pt_debug
    mov x21, x0
    mov w0, #2
    bl _pt_debug
    MOV32 w9, 1000000
1:  cbz w20, 2f
    ldrh w10, [x0], #2
    add x10, x21, x10, lsl #8
    str w9, [x10, #132]
    sub w20, w20, #1
    b 1b
2:  LEAVE
; adds w0 particles around the camera
more:
    ENTER
    mov w19, w0
    mov w20, #0
1:  cbz w19, 9f
    bl r1
    fmov d8, #12.0
    fmul d8, d0, d8
    bl r1
    fmov d9, #3.5
    fmul d9, d0, d9
    fmov d1, #5.0
    fadd d9, d9, d1
    bl r1
    fmov d10, #12.0
    fmul d10, d0, d10
    bl r1
    fmov d11, #0.125
    fmul d11, d0, d11
    ADR x9, kinds
    ldr w0, [x9, w20, uxtw #2]
    ADR x1, po
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov d3, d11
    fmov d4, #0.125
    fmov d5, d11
    bl _pt_add
    add w20, w20, #1
    cmp w20, #NKIND
    csel w20, w20, wzr, lo
    sub w19, w19, #1
    b 1b
9:  LEAVE
cmpq:
    ldr x0, [x0]
    ldr x1, [x1]
    cmp x0, x1
    cset w0, hi
    cneg w0, w0, lo
    ret
; x0 name, w1 number, w2 calls per sample: sorts the times and prints them
show:
    ENTER 48
    stp x0, x1, [sp, #32]
    mov w19, w2
    ADR x0, times
    mov x1, #SAMPLES
    mov x2, #8
    adrp x3, cmpq@PAGE
    add x3, x3, cmpq@PAGEOFF
    bl _qsort
    ADR x9, times
    ldr x10, [x9, #8*SAMPLES/2]
    ldr x11, [x9, #8*(SAMPLES*95/100)]
    ucvtf d0, x10
    ucvtf d1, x11
    ucvtf d2, w19
    fdiv d0, d0, d2
    fdiv d1, d1, d2
    ldp x0, x1, [sp, #32]
    stp x0, x1, [sp]
    stp d0, d1, [sp, #16]
    CSTR x0, "%-28s %6ld alive  middle %10.1f ns   95th %10.1f ns\n"
    bl _printf
    LEAVE
; fills times with SAMPLES of: x0 function, w1 calls per sample, w2 1 keeps them alive before each
measure:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, #0
1:  cbz w21, 2f
    bl forever
2:  bl _rt_time_ns
    mov x23, x0
    mov w24, w20
3:  blr x19
    subs w24, w24, #1
    b.ne 3b
    bl _rt_time_ns
    sub x0, x0, x23
    ADR x9, times
    str x0, [x9, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, #SAMPLES
    b.ne 1b
    LEAVE
tick:
    ADR x0, _stub_level
    b _pt_tick
frame:
    mov x3, #0
    b 1f
framev:
    ADR x3, vp
1:  ADR x0, quads
    mov w1, #MAXN*2
    ADR x2, cam
    ADR x4, counts
    fmov s0, #30.0
    fmov s1, #-20.0
    fmov s2, #0.5
    b _pt_quads
around:
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #4
    mov w3, #0
    ADR x4, pa
    b _pt_animate

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    bl _jm_init
    bl _assets_open
    bl _model_init
    bl _rt_time_ns
    mov x19, x0
    bl _pt_init
    bl _rt_time_ns
    sub x0, x0, x19
    mov x9, #1000
    udiv x0, x0, x9
    str x0, [sp, #-16]!
    CSTR x0, "start: %ld us\n"
    bl _printf
    add sp, sp, #16
    mov w19, #0
1:  ADR x9, names
    ldr x1, [x9, w19, uxtw #3]
    CSTR x0, "minecraft:particle_type"
    bl _reg_find
    bl _pt_type
    ADR x9, kinds
    str w0, [x9, w19, uxtw #2]
    add w19, w19, #1
    cmp w19, #NKIND
    b.ne 1b
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w20, w0
    mov w1, w0
    ADR x0, po
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl _pt_po_block
    mov w21, #-32                   ; a floor
2:  mov w22, #-32
3:  ADR x0, _stub_level
    mov w1, w21
    mov w2, #0
    mov w3, w22
    mov w4, w20
    mov w5, #0
    bl _lvl_set
    add w22, w22, #1
    cmp w22, #32
    b.ne 3b
    add w21, w21, #1
    cmp w21, #32
    b.ne 2b
    ADR x19, wanted
4:  ldr w20, [x19], #4
    tbnz w20, #31, 8f
    bl _pt_clear
    mov w0, #1
    mov w1, #2
    mov w2, #3
    mov w3, #4
    bl _pt_seed
    ADR x0, cam
    mov x1, #0
    mov x2, #0
    bl _pt_view
    mov w21, #3000                  ; near the limit few of the new ones are let in
5:  bl _pt_count
    subs w9, w20, w0
    b.le 6f
    cbz w21, 6f
    sub w21, w21, #1
    mov w0, #4000
    cmp w9, w0
    csel w0, w9, w0, lo
    MOV32 w10, 12000
    cmp w20, w10
    mov w9, #4000
    csel w0, w9, w0, hi
    bl more
    bl tick
    bl forever
    b 5b
6:  mov w22, #1                     ; calls per sample
    mov w9, #1000
    cmp w20, #0
    csel w22, w9, w22, eq
    adrp x0, tick@PAGE
    add x0, x0, tick@PAGEOFF
    mov w1, w22
    mov w2, #1
    bl measure
    bl _pt_count
    mov w1, w0
    CSTR x0, "tick"
    mov w2, w22
    bl show
    adrp x0, frame@PAGE
    add x0, x0, frame@PAGEOFF
    mov w1, w22
    mov w2, #0
    bl measure
    ADR x9, counts
    ldp w1, w9, [x9]
    add w1, w1, w9
    CSTR x0, "frame, all drawn: quads"
    mov w2, w22
    bl show
    adrp x0, framev@PAGE
    add x0, x0, framev@PAGEOFF
    mov w1, w22
    mov w2, #0
    bl measure
    ADR x9, counts
    ldp w1, w9, [x9]
    add w1, w1, w9
    CSTR x0, "frame, those in view: quads"
    mov w2, w22
    bl show
    b 4b
8:  bl _pt_clear
    adrp x0, around@PAGE
    add x0, x0, around@PAGEOFF
    mov w1, #1
    mov w2, #0
    bl measure
    bl _pt_count
    mov w1, w0
    CSTR x0, "blocks around, bare floor"
    mov w2, #1
    bl show
    CSTR x0, "minecraft:torch"
    bl _st_find
    mov w20, w0
    mov w21, #-10
2:  mov w22, #-10
3:  ADR x0, _stub_level
    mov w1, w21
    mov w2, #1
    mov w3, w22
    mov w4, w20
    mov w5, #0
    bl _lvl_set
    add w22, w22, #1
    cmp w22, #10
    b.ne 3b
    add w21, w21, #1
    cmp w21, #10
    b.ne 2b
    adrp x0, around@PAGE
    add x0, x0, around@PAGEOFF
    mov w1, #1
    mov w2, #0
    bl measure
    mov w1, #0
    CSTR x0, "blocks around, 400 torches"
    mov w2, #1
    bl show
    mov w0, #0
    LEAVE

FN _bc_tint
    mov w0, #0xffffff
    ret
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_chunk
    mov x0, #0
    ret
.zerofill __DATA,__common,_font_widths,256,3
.globl _font_widths
.zerofill __DATA,__common,_blk_npistons,4,2
.globl _blk_npistons
.zerofill __DATA,__common,_lvl_main,LVL_SIZE,4
.globl _lvl_main
FN _blk_pistonboxes
    mov w0, #0
    ret
