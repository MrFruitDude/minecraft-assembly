; The box of a structure block and the marks in it: what gizmos.s is given. Everything around opbox.s is made here, so the numbers
; are those of Horizon's structure_blocks.rs bounding_box_gizmos and gizmos.rs bounding_box, worked out by hand.
;   test/opbox.sh
.include "test.inc"
.set OB_TEST, 1
.include "../opbox.s"
.set MAXREC, 20480
.zerofill __DATA,__bss,rec,MAXREC*64,3          ; f64[6], ARGB, width, on top
.zerofill __DATA,__bss,nrec,4,2
.zerofill __DATA,__bss,top,4,2
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,ch,CH_SIZE,4
.zerofill __DATA,__bss,bes,2*64,3
.zerofill __DATA,__bss,strec,ST_SIZE*16,3
.zerofill __DATA,__bss,right,4,2
.zerofill __DATA,__bss,hollow,4,2               ; 1: air everywhere
.zerofill __DATA,__bss,_ent_g,1024,4
.globl _ent_g, _blk_find, _st_rec, _lvl_get, _world_get_chunk, _sbk_box, _gm_allowed, _gz_ontop, _gz_cuboid
.section __DATA,__data
.p2align 3
cam: .double 10.0, 70.0, -20.0
boxes:                              ; for each block: what _sbk_box says, then its numbers
    .long 2, 1, -2, 3, 7, 1, 1, 0
    .long 0, 0, 0, 0, 0, 0, 0, 0
names: .quad n0, n1, n2, n3, n4, n5, 0
.section __TEXT,__cstring,cstring_literals
n0: .asciz "minecraft:air"
n1: .asciz "minecraft:cave_air"
n2: .asciz "minecraft:void_air"
n3: .asciz "minecraft:structure_void"
n4: .asciz "minecraft:barrier"
n5: .asciz "minecraft:light"
.text
.p2align 2
_blk_find:                          ; 10 on, in that order
    ENTER
    mov x19, x0
    ADR x20, names
    mov w21, #10
1:  ldr x1, [x20], #8
    cbz x1, 2f
    mov x0, x19
    bl _strcmp
    cbz w0, 3f
    add w21, w21, #1
    b 1b
2:  mov w21, #-1
3:  mov w0, w21
    LEAVE
_st_rec:                            ; state n is block 10 + n
    ADR x9, strec
    mov w10, #ST_SIZE
    umull x11, w0, w10
    add w12, w0, #10
    add x0, x9, x11
    strh w12, [x0, #ST_BLOCK]
    ret
_lvl_get:                           ; along x from 12 on: air, cave air, void air, structure void, barrier, light, stone
    ADR x9, hollow
    ldr w9, [x9]
    sub w0, w1, #12
    cmp w9, #0
    csel w0, w0, wzr, eq
    ret
_world_get_chunk:                   ; all of them in the chunk 0, -2
    cmp w0, #0
    ccmn w1, #2, #0, eq
    ADR x0, ch
    csel x0, x0, xzr, eq
    ret
_sbk_box:
    ADR x9, bes
    sub x9, x0, x9
    lsr x9, x9, #6
    ADR x10, boxes
    add x10, x10, x9, lsl #5
    ldr w0, [x10], #4
    ldp x11, x12, [x10]
    ldr x13, [x10, #16]
    stp x11, x12, [x1]
    str x13, [x1, #16]
    ret
_gm_allowed:
    ADR x9, right
    ldr w0, [x9]
    ret
_gz_ontop:
    ADR x9, top
    str w0, [x9]
    ret
_gz_cuboid:
    ADR x9, nrec
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, rec
    add x9, x9, x10, lsl #6
    ldp q1, q2, [x0]
    ldr q3, [x0, #32]
    stp q1, q2, [x9]
    str q3, [x9, #32]
    ADR x10, top
    ldr w10, [x10]
    str w1, [x9, #48]
    str s0, [x9, #52]
    str w10, [x9, #56]
    ret
hook:
    ADR x9, _gz_more_fn
    ldr x16, [x9]
    br x16
draw:                               ; -> w0 how many
    ENTER
    ADR x9, nrec
    str wzr, [x9]
    ADR x1, cam
    fmov s0, #0.5
    CKCALL hook
    ADR x9, nrec
    ldr w0, [x9]
    LEAVE
; R number, x0, y0, z0, x1, y1, z1, colour, on top, "what"
.macro R i, a, b, c, d, e, f, argb, over, what
    ADR x9, rec+64*\i
    ADR x10, want\@
    mov w11, #0
    mov x12, #0
1:  ldr x13, [x9, x11, lsl #3]
    ldr x14, [x10, x11, lsl #3]
    eor x13, x13, x14
    orr x12, x12, x13
    add w11, w11, #1
    cmp w11, #8
    b.lo 1b
    cmp x12, #0
    cset w0, eq
    CHECK "\what", x12
    .section __DATA,__const
    .p2align 3
want\@: .double \a, \b, \c, \d, \e, \f
    .long \argb
    .float 2.5
    .long \over, 0
    .text
.endm
.macro N want, what
    bl draw
    mov w9, w0
    MOV32 w10, \want
    cmp w0, w10
    cset w0, eq
    CHECK "\what", x9
.endm
.macro PUT at, v
    ADR x9, \at
    mov w10, #\v
    str w10, [x9]
.endm
FN _t_opbox
    ENTER
    ADR x9, _ent_g
    ADR x10, pl
    str x10, [x9, #G_PLAYER]
    ADR x9, ch
    mov w10, #CS_LIT
    str w10, [x9, #CH_STATE]
    ADR x10, bes
    str x10, [x9, #CH_BE]
    add x11, x10, #64
    str x11, [x10, #BE_NEXT]
    mov w12, #11                    ; at 11, 66, -20
    mov w13, #66
    mov w14, #-20
    stp w12, w13, [x10, #BE_POS]
    str w14, [x10, #BE_POS+8]
    stp w12, w13, [x11, #BE_POS]
    str w14, [x11, #BE_POS+8]
    PUT pl+PL_MODE, GM_CREATIVE
    N 0, "nothing without the right"
    PUT right, 1
    N 7, "a box and six marks: stone has none"
    R 0, 12.0, 64.0, -17.0, 19.0, 65.0, -16.0, 0xFFE5E5E5, 1, "the box, over everything"
    ; air: 0.45 - 0.05 is 0.4 and 0.55 + 0.05 is 0.6 as f32; at 12 the sums are the nearest f32 of 12.4 and 12.6
    R 1, 12.3999996185302734375, 64.40000152587890625, -16.6000003814697265625, 12.6000003814697265625, 64.59999847412109375, -16.3999996185302734375, 0xFF7F7FFF, 0, "air: bigger, not over everything"
    R 2, 13.3999996185302734375, 64.40000152587890625, -16.6000003814697265625, 13.6000003814697265625, 64.59999847412109375, -16.3999996185302734375, 0xFF7F7FFF, 0, "cave air"
    R 4, 15.44999980926513671875, 64.4499969482421875, -16.549999237060546875, 15.55000019073486328125, 64.5500030517578125, -16.450000762939453125, 0xFFFFBFBF, 0, "a structure void"
    R 5, 16.450000762939453125, 64.4499969482421875, -16.549999237060546875, 16.549999237060546875, 64.5500030517578125, -16.450000762939453125, 0xFFFF0000, 0, "a barrier"
    R 6, 17.450000762939453125, 64.4499969482421875, -16.549999237060546875, 17.549999237060546875, 64.5500030517578125, -16.450000762939453125, 0xFFFFFF00, 0, "light"
    PUT boxes, 1
    N 1, "the box alone"
    PUT boxes+32, 1
    N 2, "two blocks"
    PUT boxes+32, -1
    N 1, "another block entity"
    PUT boxes+32, 0
    PUT pl+PL_MODE, GM_SURVIVAL
    N 0, "not in survival"
    PUT right, 0
    PUT pl+PL_MODE, GM_SPECTATOR
    N 1, "spectators see it without the right"
    ; the middle of the block is at 11.5, 66.5, -19.5; the camera 96 away in y alone, then a little closer
    ADR x9, cam
    MOV64 x10, 0x4027000000000000   ; 11.5
    MOV64 x11, 0x4064500000000000   ; 162.5
    MOV64 x12, 0xc033800000000000   ; -19.5
    stp x10, x11, [x9]
    str x12, [x9, #16]
    N 0, "96 blocks away it is gone"
    ADR x9, cam
    MOV64 x11, 0x40644e6666666666   ; 162.45
    str x11, [x9, #8]
    N 1, "a little closer it is there"
    ; 20 x 20 x 20 of air: as many marks as there is room for
    PUT boxes, 2
    PUT hollow, 1
    PUT boxes+16, 20
    PUT boxes+20, 20
    PUT boxes+24, 20
    N 5462, "the marks end where the lines do"
    PUT boxes+32, 2
    PUT boxes+48, 20
    PUT boxes+52, 20
    PUT boxes+56, 20
    N 5463, "a second block gets its box, and no marks once they are used up"
    CSTR x0, "opbox"
    bl _t_done
    LEAVE
