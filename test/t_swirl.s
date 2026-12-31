; gfx.s and world.metal: the shell of charged creepers (Horizon's entity.wgsl fs_energy_swirl). A made up picture of 64 x 32
; at 128, 64 of a skins' page over the whole view, moved by a quarter and three eighths, once before a coloured wall and
; once behind it. Leaves build/t_swirl/{front,behind}.bmp for test/swirl_ref.py.
;   sh build/t_entmodel/swirl.sh, or, with swirl.patch in: TN=swirl tools/t.sh gfx && python3 -I test/swirl_ref.py
.include "test.inc"
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,quads,4*4*EV_SIZE,4
.zerofill __DATA,__bss,pic,64*32*4,4
.set SOLID, (1<<17)|(1<<26)                 ; no picture, neither light nor fog
.set MOVED, 16384|24576<<16
.set CELL, 2|1<<5|2<<10|1<<13               ; 128 / 64, 64 / 64, log2 64 - 4, log2 32 - 4
.section __TEXT,__const
.p2align 2
uvs: .float 0.0625, 0.03125, 0.09375, 0.046875     ; 128 / 2048, 64 / 2048, 192 / 2048, 96 / 2048
.text
; quad(x0 EV*, s2 depth, w1 layer, w2 colour, w3 light) -> x0 the next: all of the view
quad:
    fmov s5, #1.0
    fmov s4, #-1.0
    ADR x9, uvs
    ldp s16, s17, [x9]
    ldp s18, s19, [x9, #8]
.macro V x, y, u, v
    stp \x, \y, [x0]
    str s2, [x0, #8]
    stp \u, \v, [x0, #EV_U]
    stp w1, w2, [x0, #EV_LAYER]
    str w3, [x0, #EV_LIGHT]
    add x0, x0, #EV_SIZE
.endm
    V s4, s4, s16, s19
    V s5, s4, s18, s19
    V s5, s5, s18, s17
    V s4, s5, s16, s17
    ret
.macro SHOT name
    ADR x0, frame
    CKCALL _gfx_frame
    cmp w0, #0
    cset w0, eq
    CHECK "\name drawn", #0
    CSTR x0, "build/t_swirl/\name\().bmp"
    CKCALL _gfx_capture
    cmp w0, #0
    cset w0, eq
    CHECK "\name kept", #0
.endm
FN _main
    ENTER
    mov x0, #0
    mov w1, #128
    mov w2, #64
    CKCALL _gfx_init
    ; texel x, y: red 4 x, green 8 y, blue 128; every eighth column clear
    ADR x5, pic
    mov w9, #0
1:  and w10, w9, #63
    lsr w11, w9, #6
    lsl w12, w10, #2
    bfi w12, w11, #11, #5
    movk w12, #0x80, lsl #16
    and w10, w10, #7
    cmp w10, #7
    orr w13, w12, #0xff000000
    csel w12, w12, w13, eq
    str w12, [x5, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #64*32
    b.lo 1b
    mov w0, #1
    mov w1, #128
    mov w2, #64
    mov w3, #64
    mov w4, #32
    CKCALL _gfx_skin_upload
    ADR x19, frame
    fmov s0, #1.0
.irp i, 0, 5, 10, 15
    str s0, [x19, #FP_VIEWPROJ+\i*4]
.endr
    ADR x20, quads
    mov x0, x20
    fmov s2, #0.5
    MOV32 w1, SOLID
    MOV32 w2, 0xFF804020
    mov w3, #0
    bl quad
    mov x21, x0
    fmov s2, #0.75
    MOV32 w1, (1<<30|1<<24|1)
    MOV32 w2, MOVED
    MOV32 w3, (CELL<<16|255)
    bl quad
    mov x22, x0
    fmov s2, #0.25
    bl quad
    str x20, [x19, #FP_ENT]
    mov w9, #1
    str w9, [x19, #FP_ENTQUADS]
    str w9, [x19, #FP_SWIRLQUADS]
    str x21, [x19, #FP_SWIRL]
    MOV32 w9, 0x447a0000                    ; 1000: no fog here
    str w9, [x19, #FP_FOGSTART]
    MOV32 w9, 0x44fa0000
    str w9, [x19, #FP_FOGEND]
    SHOT front
    str x22, [x19, #FP_SWIRL]
    SHOT behind
    CSTR x0, "swirl"
    bl _t_done
    LEAVE
