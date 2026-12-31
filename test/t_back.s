; Test of what stands behind the menus: the title's panorama, the blur, and who asks for them (screens.s, gfx.s).
; Pictures go to build/t_back/<name>.bmp; test/back_ref.py works them out again and compares.
;   TN=back tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx ../test/stub_gui
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.set CAP, 20000
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.set W, 1280
.set H, 720
.text
; ZERO name: x0 is 0
.macro ZERO name
    cmp x0, #0
    cset x0, eq
    CHECK "\name", xzr
.endm
; shot(cstr)
shot:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #-16]!
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_back/%s.bmp"
    bl _snprintf
    add sp, sp, #16
    ADR x0, path
    bl _gfx_capture
    ZERO "captured"
    ldp x29, x30, [sp], #32
    ret
; frame(): the open screen
frame:
    ENTER
    ADR x0, verts
    mov w1, #CAP
    mov w2, #W
    mov w3, #H
    mov w4, #2
    mov w5, #5
    mov w6, #5
    ADR x7, now
    ldr x7, [x7]
    bl _gui_begin
    ADR x9, _ui
    ldr w9, [x9, #UI_FLAGS]
    tbz w9, #0, 1f
    bl _ui_hud
1:  bl _ui_draw
    bl _gui_end
    ADR x9, fpar
    str w0, [x9, #FP_HUDQUADS]
    ADR x10, verts
    str x10, [x9, #FP_HUD]
    mov x0, x9
    bl _gfx_frame
    ZERO "drawn"
    LEAVE
; bare(w0 blur): the panorama alone
bare:
    ENTER
    ADR x9, _gfx_back
    str w0, [x9, #GB_BLUR]
    str wzr, [x9, #GB_AT]
    ADR x0, fpar
    str wzr, [x0, #FP_HUDQUADS]
    bl _gfx_frame
    LEAVE
.macro STATE r
    ADR x9, _gfx_back
    ldr \r, [x9, #GB_PANO]
.endm
FN _main
    ENTER 32
    mov w0, #60
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 2f
    CSTR x0, "SKIP: no pack"
    bl _puts
    b 99f
2:  bl _recipe_init
    bl _model_init
    bl _gui_open
    bl _text_open
    bl _ui_open
    mov x0, #0
    mov w1, #W
    mov w2, #H
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f000000
    stp w9, wzr, [x19, #FP_FOG]
    str w9, [x19, #FP_FOG+8]
    ADR x20, _ui
    ADR x9, iv
    str x9, [x20, #UI_INV]
    ADR x9, vit
    str x9, [x20, #UI_VIT]
    MOV32 w10, 0x41a00000
    str w10, [x9, #VT_HEALTH]
    mov w10, #20
    str w10, [x9, #VT_FOOD]
    MOV64 x9, 12000000000           ; twelve seconds in: the cube has turned by 24 degrees
    ADR x10, now
    str x9, [x10]
    ; the title
    mov w0, #SC_TITLE
    bl _ui_only
    bl _rt_time_ns
    mov x21, x0
    mov w22, #0
3:  bl frame
    ADR x9, _ui_pano
    ldr w9, [x9]
    cmp w9, #2
    b.eq 4f
    mov w0, #1000
    bl _usleep
    add w22, w22, #1
    cmp w22, #4000
    b.lo 3b
4:  bl _rt_time_ns
    sub x9, x0, x21
    mov x10, #1000
    udiv x9, x9, x10
    stp x9, x22, [sp]
    CSTR x0, "panorama there after %lld us, %lld frames\n"
    bl _printf
    cmp w22, #4000
    cset x0, hs
    ZERO "the panorama comes"
    STATE w9
    cmp w9, #1
    cset x0, ne
    ZERO "the title asks for it"
    bl frame
    CSTR x0, "title"
    bl shot
    mov w0, #0
    bl bare
    CSTR x0, "sharp"
    bl shot
    ADR x9, _gfx_back               ; the other faces: turned by three radians, then by one with a look the other way
    ldr x24, [x9, #GB_YAW]
    MOV32 w10, 0x40400000
    str w10, [x9, #GB_YAW]
    mov w0, #0
    bl bare
    CSTR x0, "far"
    bl shot
    ADR x9, _gfx_back
    MOV32 w10, 0x3f800000
    MOV32 w11, 0xbf800000
    stp w10, w11, [x9, #GB_YAW]
    mov w0, #0
    bl bare
    CSTR x0, "other"
    bl shot
    ADR x9, _gfx_back
    str x24, [x9, #GB_YAW]
    mov w0, #5
    bl bare
    CSTR x0, "blur5"
    bl shot
    mov w0, #10
    bl bare
    CSTR x0, "blur10"
    bl shot
    mov w0, #0
    bl bare
    CSTR x0, "again"
    bl shot
    mov w0, #SC_OPTIONS
    bl _ui_show
    bl frame
    CSTR x0, "options"
    bl shot
    mov w0, #SC_CREATE
    bl _ui_only
    bl frame
    CSTR x0, "create"
    bl shot
    ; in a world
    mov w9, #UF_WORLD
    str w9, [x20, #UI_FLAGS]
    mov w0, #SC_PAUSE
    bl _ui_only
    bl frame
    STATE w0
    ZERO "no panorama over a world"
    ADR x9, _ui_pano
    ldr w0, [x9]
    ZERO "and its memory given back"
    CSTR x0, "pause"
    bl shot
    mov w0, #SC_NONE
    bl _ui_only
    bl frame
    CSTR x0, "playing"
    bl shot
    ; an autosave: fades in, and out when it is done
    mov w9, #1
    ADR x10, _ui_saving
    str w9, [x10]
    mov w9, #15
    str w9, [x20, #UI_TICK]
    bl frame
    CSTR x0, "saving"
    bl shot
    ADR x9, fpar
    ldr w21, [x9, #FP_HUDQUADS]
    ADR x10, _ui_saving
    str wzr, [x10]
    mov w9, #18
    str w9, [x20, #UI_TICK]
    bl frame
    CSTR x0, "saved"
    bl shot
    mov w9, #60
    str w9, [x20, #UI_TICK]
    bl frame
    ADR x9, fpar
    ldr w9, [x9, #FP_HUDQUADS]
    cmp w9, w21
    cset x0, hs
    ZERO "the word is gone after a while"
    str wzr, [x20, #UI_FLAGS]
    mov w0, #SC_TITLE
    bl _ui_only
    bl frame
    ADR x9, _ui_pano
    ldr w9, [x9]
    cmp w9, #1
    cset x0, lo
    ZERO "back on the title it is read again"
    ; a hundred frames each, for the time on the GPU
    mov w23, #0
5:  mov w22, #100
6:  mov w0, w23
    bl bare
    subs w22, w22, #1
    b.ne 6b
    ADR x9, _gfx_gpu_ms
    ldr x9, [x9]
    mov w10, w23
    stp x10, x9, [sp]
    CSTR x0, "blur %d: %.3f ms on the GPU\n"
    bl _printf
    add w23, w23, #5
    cmp w23, #10
    b.ls 5b
99: CSTR x0, "back"
    bl _t_done
    LEAVE
