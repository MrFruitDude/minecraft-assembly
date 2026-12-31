; gfx.s and world.metal: the rays of a dying dragon (Horizon's entity.wgsl overlay 37, the pipeline "Dragon death rays") and
; the skin that dissolves (overlay 38). Left half: a made up skin with alpha 100 over a wall, its mask 4 times x. Right half,
; from front to back: a ray seen from behind, one from the front, a smaller one that it hides, one behind the wall. Once
; without fog and once in it. Leaves build/t_rays/{clear,fog}.bmp for test/rays_ref.py.
;   sh build/t_entmodel/crystal.sh, or, with rays.patch in: TN=rays tools/t.sh gfx && python3 -I test/rays_ref.py
.include "test.inc"
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,quads,6*4*EV_SIZE,4
.zerofill __DATA,__bss,pic,64*64*4,4
.set BARE, 1<<26                            ; neither light nor fog
.set SOLID, (1<<17)|BARE
.set SKIN, (1<<30)|(1<<8)|BARE|1            ; dissolves, page 1
.set MASK, (3+32)|((1+32)<<6)               ; from cell 2, 1 of page 1 to cell 5, 2 of page 0
.section __DATA,__const
.p2align 2
; x, y, z, u, v and layer, colour, light. The skin lies at 128, 64 of 2048
.macro C x, y, z, u, v, l, c, w
    .float \x, \y, \z, \u, \v
    .long \l, \c, \w
.endm
.macro TRI z, a, b, x1, y1, x2, y2, x3, y3  ; as a ray's side: its last corner twice
    C \x1, \y1, \z, 0, 0, 0, \a, 0
    C \x2, \y2, \z, 0, 0, 0, \b, 0
    C \x3, \y3, \z, 0, 0, 0, \b, 0
    C \x3, \y3, \z, 0, 0, 0, \b, 0
.endm
scene:
    C -1, -1, .5, 0, 0, SOLID, 0xFF302010, 0
    C 1, -1, .5, 0, 0, SOLID, 0xFF302010, 0
    C 1, 1, .5, 0, 0, SOLID, 0xFF302010, 0
    C -1, 1, .5, 0, 0, SOLID, 0xFF302010, 0
    C -1, -1, .6, .0625, .0625, SKIN, 0x64FFFFFF, MASK<<16
    C 0, -1, .6, .09375, .0625, SKIN, 0x64FFFFFF, MASK<<16
    C 0, 1, .6, .09375, .03125, SKIN, 0x64FFFFFF, MASK<<16
    C -1, 1, .6, .0625, .03125, SKIN, 0x64FFFFFF, MASK<<16
scene_rays:
    TRI .8, 0xFFFFFFFF, 0xFFFFFFFF, 0, -1, 1, 1, 1, -1
    TRI .75, 0x80FFFFFF, 0x00FF00FF, 0, -1, 1, -1, 1, 1
    TRI .7, 0xFF00FF00, 0xFF00FF00, .25, -.75, .9, -.9, .9, .5
    TRI .25, 0xFFFFFFFF, 0xFFFFFFFF, 0, -1, 1, 1, 0, 1
scene_end:
.text
.macro SHOT name
    ADR x0, frame
    CKCALL _gfx_frame
    cmp w0, #0
    cset w0, eq
    CHECK "\name drawn", #0
    CSTR x0, "build/t_rays/\name\().bmp"
    CKCALL _gfx_capture
    cmp w0, #0
    cset w0, eq
    CHECK "\name kept", #0
.endm
; upload(w0 page, w1 x, w2 y): pic is 64 by 64
upload:
    stp x29, x30, [sp, #-16]!
    mov w3, #64
    mov w4, #64
    ADR x5, pic
    bl _gfx_skin_upload
    ldp x29, x30, [sp], #16
    ret
FN _main
    ENTER
    mov x0, #0
    mov w1, #128
    mov w2, #64
    CKCALL _gfx_init
    ADR x5, pic                             ; texel x, y of the skin: red 4 x, green 4 y, blue 200
    mov w9, #0
1:  and w10, w9, #63
    lsr w11, w9, #6
    lsl w12, w10, #2
    bfi w12, w11, #10, #6
    movk w12, #0xFFC8, lsl #16
    str w12, [x5, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #64*64
    b.lo 1b
    mov w0, #1
    mov w1, #128
    mov w2, #64
    bl upload
    ADR x5, pic                             ; the mask: alpha 4 x
    mov w9, #0
2:  and w10, w9, #63
    lsl w12, w10, #26
    str w12, [x5, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #64*64
    b.lo 2b
    mov w0, #0
    mov w1, #320
    mov w2, #128
    bl upload
    ADR x19, frame
    fmov s0, #1.0
.irp i, 0, 5, 10, 15
    str s0, [x19, #FP_VIEWPROJ+\i*4]
.endr
    ADR x0, quads
    ADR x1, scene
    mov x2, #(2+4)*4*EV_SIZE
    bl _memcpy
    ADR x20, quads
    str x20, [x19, #FP_ENT]
    mov w9, #2
    str w9, [x19, #FP_ENTQUADS]
    add x20, x20, #2*4*EV_SIZE
    str x20, [x19, #FP_RAYS]
    mov w9, #4
    str w9, [x19, #FP_RAYQUADS]
    MOV32 w9, 0x447a0000                    ; 1000: no fog here
    str w9, [x19, #FP_FOGSTART]
    MOV32 w9, 0x44fa0000
    str w9, [x19, #FP_FOGEND]
    SHOT clear
    fmov s0, #0.5
    fmov s1, #1.5
    str s0, [x19, #FP_FOGSTART]
    str s1, [x19, #FP_FOGEND]
    SHOT fog
    CSTR x0, "rays"
    bl _t_done
    LEAVE
