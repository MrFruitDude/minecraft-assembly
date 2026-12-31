; TN=present sh tools/t.sh win gfx jmath
; Exercise a real layer, including changing modes and resizing while a
; replacement may be outstanding. The window stays behind other applications.
.include "test.inc"
.zerofill __DATA,__bss,params,FP_SIZE,4
.zerofill __DATA,__bss,snap,128,4

FN _main
    ENTER 32
    mov w0, #15
    bl _alarm
    bl _objc_autoreleasePoolPush
    mov x27, x0
    CSTR x0, "MCASM_NO_ACTIVATE"
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    mov w0, #240
    mov w1, #144
    CSTR x2, "Presentation test"
    CKCALL _win_init
    mov x19, x0
    ADR x0, snap
    CKCALL _win_poll
    ADR x9, snap
    ldp w1, w2, [x9, #IS_WIDTH]
    mov x0, x19
    CKCALL _gfx_init
    cmp w0, #0
    cset x0, eq
    CHECK "init", #0
    mov w20, #0
Lmode:
    ; Unlimited, numeric, Unlimited, sync on. Cap and VSync both use
    ; one presentation per successful render even during a transition.
    and w21, w20, #1
    cmp w20, #3
    cset w0, eq
    mov w1, #260
    mov w9, #100
    cmp w20, #1
    csel w1, w9, w1, eq
    CKCALL _win_video
    ADR x9, _gfx_unlimited
    ldr w9, [x9]
    eor w9, w9, w21
    cmp w9, #1
    cset x0, eq
    CHECK "mode follows controls", x20
    mov w22, #0
    mov w23, #0
    mov w24, #0
    bl _rt_time_ns
    mov x25, x0
Lloop:
    ADR x0, snap
    CKCALL _win_poll
    cbnz w21, Lrender
    cmp w22, #5
    b.ne Lrender
    mov w0, #320
    add w0, w0, w20, lsl #5
    mov w1, #200
    CKCALL _gfx_resize
Lrender:
    ADR x0, params
    and w9, w22, #15
    ucvtf s0, w9, #4
    str s0, [x0, #FP_FOG]
    CKCALL _gfx_frame
    ADR x9, _gfx_presented
    ldr w9, [x9]
    cbz w0, Lrendered
    cbz w9, Lbackoff
    mov x0, #0
    CHECK "skipped frame cannot present", x20
Lbackoff:
    mov w0, #8000
    bl _usleep
    b Lnext
Lrendered:
    add w23, w23, #1
    add w24, w24, w9
    CKCALL _win_pace
Lnext:
    add w22, w22, #1
    bl _rt_time_ns
    sub x0, x0, x25
    MOV32 x9, 350000000
    cmp x0, x9
    b.lo Lloop
    stp x20, x23, [sp]
    str x24, [sp, #16]
    CSTR x0, "mode %d, %u rendered, %u presented\n"
    bl _printf
    cmp w24, #2
    cset x0, hs
    CHECK "presentations continue", x24
    cmp w24, w23
    cset x0, ls
    CHECK "no duplicate presentations", x20
    cbz w21, Lstep
    cmp w24, w23
    cset x0, eq
    CHECK "capped or synced submits each frame", x20
Lstep:
    add w20, w20, #1
    cmp w20, #4
    b.lo Lmode
    mov x0, x27
    bl _objc_autoreleasePoolPop
    CSTR x0, "present"
    bl _t_done
    LEAVE
