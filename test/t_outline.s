; gfx.s and world.metal: the outline of what glows. Draws two silhouettes over each other and one alone into 96 x 64
; pixels, twice in different sizes, and leaves build/t_outline/{a,b,none}.bmp for test/outline_ref.py, which works the
; pictures out from the formulas of horizon-client-render/src/gfx/entity_outline.wgsl.
;   sh build/t_entmodel/outline.sh, or, with outline.patch in: TN=outline tools/t.sh gfx && python3 -I test/outline_ref.py
.include "test.inc"
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,quads,8*4*EV_SIZE,4
.set SOLID, (1<<17)|(1<<26)                 ; no picture, neither light nor fog
.section __TEXT,__const
.p2align 2
; left, bottom, right, top in the view's -1..1; colour; all of them farther than the wall drawn before
rects:
    .float -0.5, -0.5, 0.0, 0.5
    .long 0xFF5555FF
    .float -0.25, -0.25, 0.25, 0.75
    .long 0xFF00AAFF
    .float 0.5, -0.5, 0.75, 0.0
    .long 0xFFFFFFFF
wall:
    .float -1.0, -1.0, 1.0, 1.0
    .long 0xFF804020
one: .float 1.0
half: .float 0.5
near: .float 0.9
.text
; quad(x0 EV*, x1 rect, s2 depth) -> x0 the next
quad:
    ldp s3, s4, [x1]
    ldp s5, s6, [x1, #8]
    ldr w9, [x1, #16]
    MOV32 w10, SOLID
.macro V x, y
    stp \x, \y, [x0]
    str s2, [x0, #8]
    stp wzr, wzr, [x0, #EV_U]
    stp w10, w9, [x0, #EV_LAYER]
    str wzr, [x0, #EV_LIGHT]
    add x0, x0, #EV_SIZE
.endm
    V s3, s4
    V s5, s4
    V s5, s6
    V s3, s6
    ret
.macro SHOT name
    ADR x0, frame
    CKCALL _gfx_frame
    cmp w0, #0
    cset w0, eq
    CHECK "\name drawn", #0
    CSTR x0, "build/t_outline/\name\().bmp"
    CKCALL _gfx_capture
    cmp w0, #0
    cset w0, eq
    CHECK "\name kept", #0
.endm
FN _main
    ENTER
    mov x0, #0
    mov w1, #96
    mov w2, #64
    CKCALL _gfx_init
    ADR x19, frame
    ADR x9, one
    ldr s0, [x9]
.irp i, 0, 5, 10, 15
    str s0, [x19, #FP_VIEWPROJ+\i*4]
.endr
    ADR x20, quads
    ADR x9, near
    ldr s2, [x9]
    mov x0, x20
    ADR x1, wall
    bl quad
    mov x21, x0
    ADR x9, half
    ldr s2, [x9]
    ADR x22, rects
    mov w23, #3
1:  mov x1, x22
    bl quad
    add x22, x22, #20
    subs w23, w23, #1
    b.ne 1b
    str x20, [x19, #FP_ENT]
    mov w9, #1
    str w9, [x19, #FP_ENTQUADS]
    SHOT none
    str x21, [x19, #FP_GLOW]
    mov w9, #3
    str w9, [x19, #FP_GLOWQUADS]
    SHOT a
    mov w0, #160
    mov w1, #96
    CKCALL _gfx_resize
    SHOT b
    str wzr, [x19, #FP_GLOWQUADS]
    SHOT gone
.ifdef FP_MASK                              ; a boat's hull right before the camera: no pixel of it is seen
    str x21, [x19, #FP_MASK]
    mov w9, #3
    str w9, [x19, #FP_MASKQUADS]
    SHOT mask
.endif
    CSTR x0, "outline"
    bl _t_done
    LEAVE
