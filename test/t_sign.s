; Test of the sign editor (screens.s _ui_sign) on a sign of our own making: what is written, what does not fit, lines, selection, clicks,
; what a server would be sent, when it closes by itself. Pictures build/t_sign/<name>.bmp.
;   TN=sign tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx ime ../test/stub_gui
; needs the player's install and build/pack/26.4.1.pack (SKIP without).
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.set CAP, 60000
.set MOD_SHIFT, 1
.set VK_ESC, 53
.set VK_RETURN, 36
.set VK_TAB, 48
.set VK_LEFT, 123
.set VK_RIGHT, 124
.set VK_DOWN, 125
.set VK_UP, 126
.set VK_DELETE, 51
.set VK_A, 0
.set VK_C, 8
.set VK_V, 9
.set VK_K, 40
; input methods (ime.s): FOCUS 1 = a field would take a composition; CARET where it would be drawn, in GUI pixels.
; Build with ime added to the modules
.globl _win_state
.zerofill __DATA,__bss,_win_state,192,4
.macro FOCUS name, want
    CKCALL _ui_text_focus
    cmp w0, #\want
    cset x0, eq
    CHECK "\name", x0
.endm
.macro CARET name, x, y, h
    adrp x9, _ime_state@GOTPAGE
    ldr x9, [x9, _ime_state@GOTPAGEOFF]
    ldp w10, w11, [x9, #60]
    ldr w12, [x9, #68]
    mov w13, \x
    mov w14, \y
    cmp w10, w13
    ccmp w11, w14, #0, eq
    ccmp w12, #\h, #0, eq
    cset x0, eq
    orr x9, x10, x11, lsl #32
    CHECK "\name", x9
.endm
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,mouse,8,3
.zerofill __DATA,__bss,pl,512,4
.zerofill __DATA,__bss,state,4,2            ; the block at 10, 64, -7
.zerofill __DATA,__bss,has_be,4,2
.zerofill __DATA,__bss,style,12,2           ; dye, glows, waxed
.zerofill __DATA,__bss,text,8*64,3          ; [2 sides][4 lines]
.zerofill __DATA,__bss,sent,4*2048,3
.zerofill __DATA,__bss,sent_n,16,3          ; how often, front, x, z
.zerofill __DATA,__bss,sets,4,2
.macro GETX r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro PUTX r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro UIW r, off
    adrp x17, _ui@GOTPAGE
    ldr x17, [x17, _ui@GOTPAGEOFF]
    str \r, [x17, #\off]
.endm
.macro IS name, a, b
    mov w9, \a
    cmp w9, \b
    cset x0, eq
    CHECK "\name", x9
.endm
.macro SAME name, at, off, want
    ADR x0, \at
    mov w9, #\off
    add x0, x0, x9
    CSTR x1, "\want"
    bl _strcmp
    IS "\name", w0, #0
.endm
.macro TOP name, sc
    CKCALL _ui_top
    IS "\name", w0, #\sc
.endm
.macro KEY k, mods=0
    mov w0, #\k
    mov w1, #\mods
    bl key
.endm
.macro TYPE s
    CSTR x0, "\s"
    bl type
.endm
.macro BLOCK name
    CSTR x0, "minecraft:\name"
    bl block
.endm
.macro SHOT name
    CSTR x0, "\name"
    bl shot
.endm
.text
.p2align 2
FN _lvl_get
    ldr x9, [x0]
    cmp x9, #77
    b.ne 1f
    cmp w1, #10
    b.ne 1f
    cmp w2, #64
    b.ne 1f
    cmn w3, #7
    b.ne 1f
    GETX w0, state
    ret
1:  mov w0, #0
    ret
FN _lvl_be
    GETX w9, has_be
    ADR x10, style
    cmp w9, #0
    csel x0, x10, xzr, ne
    ret
FN _be_sign_style
    ldp w0, w10, [x0]
    ADR x9, style
    ldr w2, [x9, #8]
    mov w1, w10
    ret
FN _be_sign_line
    ADR x9, text
    add w2, w2, w1, lsl #2
    add x0, x9, x2, lsl #6
    ret
FN _be_sign_set
    ADR x9, sets
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, text
    add w2, w2, w1, lsl #2
    add x0, x9, x2, lsl #6
    mov x1, x3
    mov x2, #64
    b _strlcpy
FN _combat_block_reach
    fmov d0, #4.5
    ret
FN _rm_sign
    ENTER
    ADR x9, sent_n
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w2, [x9]
    ldr w10, [x0]
    ldr w11, [x0, #8]
    stp w10, w11, [x9, #8]
    mov x19, x1
    ADR x20, sent
    mov w21, #4
1:  ldr x1, [x19], #8
    mov x0, x20
    mov x2, #2048
    bl _strlcpy
    add x20, x20, #2048
    subs w21, w21, #1
    b.ne 1b
    LEAVE
.section __DATA,__data
.p2align 3
level: .quad 77
.text
begin:
    ENTER
    GETX x7, now
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    ADR x9, mouse
    ldp w5, w6, [x9]
    CKCALL _gui_begin
    LEAVE
shot:
    ENTER 16
    mov x19, x0
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    CKCALL _gui_upload
    mov x0, x20
    bl _gfx_frame
    str x19, [sp]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_sign/%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
; press(w0 x, w1 y in GUI pixels, w2 MOD_*): the left button
press:
    ENTER
    mov w19, w2
    lsl w0, w0, #1
    lsl w1, w1, #1
    ADR x9, mouse
    stp w0, w1, [x9]
    bl begin
    ADR x9, mouse
    ldp w3, w4, [x9]
    mov w0, #0
    mov w1, #1
    mov w2, w19
    CKCALL _ui_mouse
    ADR x9, mouse
    ldp w3, w4, [x9]
    mov w0, #0
    mov w1, #0
    mov w2, #0
    CKCALL _ui_mouse
    LEAVE
key:
    ENTER
    mov w19, w0
    mov w20, w1
    bl begin
    mov w0, w19
    mov w1, w20
    CKCALL _ui_key
    LEAVE
type:                               ; as the window does it: a key, then its character
    ENTER
    mov x19, x0
    bl begin
1:  ldrb w20, [x19], #1
    cbz w20, 9f
    mov w0, #0x7f
    mov w1, #0
    CKCALL _ui_key
    mov w0, w20
    CKCALL _ui_char
    b 1b
9:  LEAVE
block:                              ; (cstr) its first state is there
    ENTER
    bl _blk_find
    tbnz w0, #31, 9f
    mov w19, w0
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    mov w9, #BK_SIZE
    umaddl x9, w19, w9, x0
    ldr w0, [x9, #BK_FIRST]
    PUTX w0, state
    b 8f
9:  CHECK "the block is known", #0
8:  LEAVE
open:                               ; (w0 1 = the back) -> w0
    ENTER
    mov w4, w0
    ADR x0, level
    mov w1, #10
    mov w2, #64
    mov w3, #-7
    CKCALL _ui_sign
    LEAVE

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
    CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f800000
    str w9, [x19, #FP_DAY]
    MOV32 w9, 0x3e99999a
    stp w9, w9, [x19, #FP_FOG]
    stp w9, w9, [x19, #FP_SKYTOP]
    MOV64 x9, 100000000000
    PUTX x9, now
    ADR x9, iv
    UIW x9, UI_INV
    ADR x9, vit
    UIW x9, UI_VIT
    ADR x20, pl
    fmov d0, #10.0
    MOV64 x9, 0x4050000000000000    ; 64
    fmov d1, x9
    stp d0, d1, [x20, #PL_POS]
    fmov d0, #-5.0
    str d0, [x20, #PL_POS+16]
    fmov s0, #1.5
    str s0, [x20, #PL_EYE]
    GOT x9, _ent_g
    str x20, [x9, #240]
    mov w9, #15
    PUTX w9, style

    BLOCK stone
    mov w0, #0
    bl open
    IS "no editor on stone", w0, #0
    FOCUS "no screen, no text", 0
    BLOCK oak_sign
    ADR x9, style
    mov w10, #1
    str w10, [x9, #8]
    PUTX w10, has_be
    mov w0, #0
    bl open
    IS "none on a waxed sign", w0, #0
    TOP "and no screen", SC_NONE
    ADR x9, style
    str wzr, [x9, #8]
    ADR x0, text
    CSTR x1, "old"
    mov x2, #64
    bl _strlcpy
    ; ---- a standing sign
    mov w0, #0
    bl open
    IS "opened", w0, #1
    TOP "the editor", SC_SIGN
    TYPE " one"
    SAME "at the end of what was there", text, 0, "old one"
    KEY VK_RETURN
    TYPE "Second line"
    SAME "Return goes down", text, 64, "Second line"
    KEY VK_DOWN
    TYPE "12345678901234567890"
    SAME "as much as fits, 15 of 6", text, 128, "123456789012345"
    KEY VK_DOWN
    KEY VK_DOWN
    TYPE "!"
    SAME "below the last comes the first", text, 0, "old one!"
    KEY VK_UP
    TYPE "last"
    SAME "and the other way round", text, 192, "last"
    KEY VK_TAB
    KEY 49                          ; Space: the key, then its character
    TYPE " x"
    TOP "Tab goes nowhere", SC_SIGN
    SAME "a blank", text, 192, "last x"
    KEY VK_DELETE
    KEY VK_DELETE
    SAME "taken back", text, 192, "last"
    KEY VK_LEFT, MOD_SHIFT
    KEY VK_LEFT, MOD_SHIFT
    SHOT standing
    FOCUS "a sign takes text", 1
    CARET "at its line", #213, #100, 10       ; 427/2 - 19/2 + 9 behind "la"; 90 + 3*10 - 20
    TYPE "k"
    SAME "over the selection", text, 192, "lak"
    KEY VK_A, 2
    KEY VK_C, 2
    KEY VK_DOWN
    KEY VK_A, 2
    KEY VK_V, 2
    SAME "copied over another line", text, 0, "lak"
    KEY VK_UP
    KEY VK_UP                       ; the full one
    KEY VK_V, 2
    SAME "what does not fit is not pasted at all", text, 128, "123456789012345"
    KEY VK_DELETE
    TYPE "6"
    SAME "and the field is as it was", text, 128, "123456789012346"
    ; a click on the e of the second line: 57 wide, so it starts at 213 - 28, the S is 6; lines from 70, 10 high
    mov w0, #192
    mov w1, #84
    mov w2, #0
    bl press
    TYPE "_"
    SAME "a click puts the cursor there", text, 64, "S_econd line"
    TOP "it is still open", SC_SIGN
    GETX w9, sent_n
    IS "nothing was sent", w9, #0
    ; Done: 200 wide in the middle, a quarter of 240 and 144
    mov w0, #213
    mov w1, #214
    mov w2, #0
    bl press
    TOP "Done closes", SC_NONE
    GETX w9, sent_n
    IS "sent once", w9, #1
    ADR x9, sent_n
    ldr w9, [x9, #4]
    IS "for the front", w9, #1
    ADR x9, sent_n
    ldr w9, [x9, #12]
    cmn w9, #7
    cset x0, eq
    CHECK "where it is", x9
    SAME "line one", sent, 0, "lak"
    SAME "line two", sent, 2048, "S_econd line"
    SAME "line three", sent, 4096, "123456789012346"
    SAME "line four", sent, 6144, "lak"
    ; ---- a hanging one, its back, lit up in red
    BLOCK spruce_wall_hanging_sign
    ADR x9, style
    mov w10, #14
    mov w11, #1
    stp w10, w11, [x9]
    mov w0, #1
    bl open
    TYPE "12345678901234567890"
    SAME "60 wide: 10 of 6", text, 256, "1234567890"
    KEY VK_DOWN
    TYPE "red"
    SHOT hanging
    KEY VK_ESC
    TOP "Escape closes", SC_NONE
    ADR x9, sent_n
    ldp w10, w11, [x9]
    IS "and sends", w10, #2
    ADR x9, sent_n
    ldr w9, [x9, #4]
    IS "for the back", w9, #0
    SAME "the front is as it was", text, 0, "lak"
    ; ---- on a wall, blue
    BLOCK birch_wall_sign
    ADR x9, style
    mov w10, #11
    stp w10, wzr, [x9]
    mov w0, #0
    bl open
    SHOT wall
    CKCALL _ui_tick
    TOP "a tick changes nothing", SC_SIGN
    ADR x20, pl
    fmov d0, #1.5                   ; the box ends at -6: 7.5 away with the eye 0.5 above it, 8.5 are allowed
    str d0, [x20, #PL_POS+16]
    CKCALL _ui_tick
    TOP "just near enough", SC_SIGN
    fmov d0, #3.0
    str d0, [x20, #PL_POS+16]
    CKCALL _ui_tick
    TOP "too far away", SC_NONE
    fmov d0, #-5.0
    str d0, [x20, #PL_POS+16]
    mov w0, #0
    bl open
    TYPE "gone"
    PUTX wzr, state
    PUTX wzr, has_be
    CKCALL _ui_tick
    TOP "the sign is gone", SC_NONE
    GETX w9, sent_n
    IS "what was written is sent all the same", w9, #4
    SAME "with its text", sent, 0, "lakgone"
    ; ---- a server's sign whose data has not come yet
    BLOCK oak_sign
    mov w0, #0
    bl open
    IS "a sign without data", w0, #1
    TYPE "new"
    KEY VK_ESC
    SAME "is sent", sent, 0, "new"
    SAME "and nothing else", sent, 2048, ""
99: CSTR x0, "sign"
    bl _t_done
    LEAVE
