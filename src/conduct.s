; A server's Code of Conduct: the text in a scrolling field, "do not notify again", Acknowledge and Disconnect. The server
; waits in its configuration until the answer. The same as game/interface/code_of_conduct.rs of Horizon.
;   _cdt_join(cstr address)      the address that is joined, as typed without the spaces around it
;   _ui_conduct(cstr rules) -> w0 1 it is open, 2 these were accepted for good before, 0 no memory. remote.s asks, and the
;                                answer goes to its _rm_conduct
;   _cdt_ui(w0 DQ_*, w1, w2, s0) -> w0   the screen, through _dlgui while _cdt_open is 1
;   _cdt_gone()                  something else closed the screen: no answer
;   _cdt_hash(cstr) -> w0        String.hashCode, what servers.dat keeps
; Not as in Horizon: no narrator. Main thread.
.include "macros.inc"
.include "contract.inc"
.include "ui.inc"
.include "dialog.inc"

.set GU_W, 32                       ; gui.s
.set GU_H, 36
.set TL_SIZE, 24                    ; text.s
.set TF_SHADOW, 1
.set TF_BOLD, 2
.set LINE, 9
.set GAP, 8
.set MARGIN, 12
.set PAD, 4
.set BOX, 17
.set COLUMN, 308                    ; two buttons of 150 and 8 between them

.globl _cdt_open, _cdt_addr
.zerofill __DATA,__common,_cdt_open,4,2
.zerofill __DATA,__common,_cdt_addr,256,3  ; the server's, also for social.s
.zerofill __DATA,__bss,cd_text,8,3          ; its own copy
.zerofill __DATA,__bss,cd_lines,8,3         ; TL for every line
.zerofill __DATA,__bss,cd_n,4,2
.zerofill __DATA,__bss,cd_col,4,2           ; the width they are made for, 0 = not yet
.zerofill __DATA,__bss,cd_hash,4,2
.zerofill __DATA,__bss,cd_tick,4,2          ; the box
.zerofill __DATA,__bss,cd_scroll,4,2        ; f32

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm

.text
.p2align 2
FN _cdt_join
    mov x1, x0
    ADR x0, _cdt_addr
    mov x2, #256
    b _strlcpy

FN _cdt_hash
    mov w9, #0
    mov w13, #31
1:  ldrb w10, [x0], #1
    cbz w10, 9f
    cmp w10, #0x80
    b.lo 5f
    mov w12, #1                     ; bytes that follow
    and w11, w10, #0x1f
    cmp w10, #0xe0
    b.lo 2f
    mov w12, #2
    and w11, w10, #0x0f
    cmp w10, #0xf0
    b.lo 2f
    mov w12, #3
    and w11, w10, #0x07
2:  ldrb w10, [x0]
    cbz w10, 9f
    add x0, x0, #1
    and w10, w10, #0x3f
    orr w11, w10, w11, lsl #6
    subs w12, w12, #1
    b.ne 2b
    mov w10, w11
    lsr w12, w10, #16
    cbz w12, 5f
    sub w10, w10, #0x10, lsl #12    ; two halves
    lsr w11, w10, #10
    mov w12, #0xd800
    add w11, w11, w12
    madd w9, w9, w13, w11
    and w10, w10, #0x3ff
    mov w12, #0xdc00
    add w10, w10, w12
5:  madd w9, w9, w13, w10
    b 1b
9:  mov w0, w9
    ret

FN _ui_conduct
    ENTER
    mov x19, x0
    bl _cdt_hash
    STV w0, cd_hash
    mov w20, w0
    ADR x0, _cdt_addr               ; an entry without one counts as 0, as in Horizon
    bl _lists_conduct
    cbz w1, 1f
    cmp w0, w20
    mov w0, #2
    b.eq 9f
1:  bl _cdt_gone
    mov x0, x19
    bl _strlen
    add x0, x0, #2                  ; as many lines at the most
    mov w9, #TL_SIZE
    mul x0, x0, x9
    bl _malloc
    cbz x0, 9f
    STV x0, cd_lines
    mov x0, x19
    bl _strdup
    STV x0, cd_text
    cbz x0, 8f
    mov w9, #1
    STV w9, _cdt_open
    bl _dlgui_open
    mov w0, #1
    b 9f
8:  bl _cdt_gone
    mov w0, #0
9:  LEAVE

FN _cdt_gone
    ENTER
    STV wzr, _cdt_open
    STV wzr, cd_tick
    STV wzr, cd_scroll
    STV wzr, cd_col
    STV wzr, cd_n
    LDV x0, cd_text
    STV xzr, cd_text
    bl _free
    LDV x0, cd_lines
    STV xzr, cd_lines
    bl _free
    LEAVE

; CL: where everything is, i32
.set CL_TX, 0
.set CL_TY, 4
.set CL_AX, 8                       ; the field
.set CL_AY, 12
.set CL_AW, 16
.set CL_AH, 20
.set CL_CONTENT, 24
.set CL_KX, 28                      ; the box and its label
.set CL_KY, 32
.set CL_KW, 36
.set CL_BX, 40
.set CL_BY, 44
.set CL_SIZE, 48
; lay(CL*): Prompt::layout. Lines are made again when the width is another one; the scroll stays within the content
lay:
    ENTER
    mov x19, x0
    ADR x9, _gui
    ldp w20, w21, [x9, #GU_W]
    sub w22, w20, #100
    mov w9, #COLUMN
    cmp w22, w9
    csel w22, w22, w9, gt
    LDV w9, cd_col
    cmp w9, w22
    b.eq 1f
    STV w22, cd_col
    LDV x0, cd_text
    bl _strlen
    add w2, w0, #1
    LDV x0, cd_text
    sub w1, w22, #2*PAD
    LDV x3, cd_lines
    bl _text_wrap
    STV w0, cd_n
1:  LDV w9, cd_n
    add w23, w9, w9, lsl #3
    add w23, w23, #2*PAD            ; content
    sub w10, w21, #100
    mov w11, #LINE+2*PAD
    cmp w10, w11
    csel w10, w10, w11, gt
    cmp w23, w10
    csel w24, w23, w10, lt          ; the field's height
    sub w9, w21, #LINE+GAP+MARGIN+MARGIN+GAP+BOX+GAP+20
    sub w9, w9, w24
    mov w28, #2
    sdiv w25, w9, w28
    str w25, [x19, #CL_TY]
    sub w9, w20, w22
    sdiv w9, w9, w28
    add w10, w25, #LINE+GAP+MARGIN
    stp w9, w10, [x19, #CL_AX]
    stp w22, w24, [x19, #CL_AW]
    str w23, [x19, #CL_CONTENT]
    add w26, w10, w24
    add w26, w26, #MARGIN+GAP
    str w26, [x19, #CL_KY]
    CSTR x0, "multiplayer.codeOfConduct.check"
    bl _gui_tr
    bl _text_width
    add w0, w0, #BOX+4
    str w0, [x19, #CL_KW]
    sub w9, w20, w0
    sdiv w9, w9, w28
    str w9, [x19, #CL_KX]
    mov w9, #COLUMN
    sub w9, w20, w9
    sdiv w9, w9, w28
    add w10, w26, #BOX+GAP
    stp w9, w10, [x19, #CL_BX]
    CSTR x0, "multiplayer.codeOfConduct.title"
    bl _gui_tr
    mov w1, #TF_BOLD
    bl _text_width_f
    sub w9, w20, w0
    sdiv w9, w9, w28
    str w9, [x19, #CL_TX]
    subs w9, w23, w24
    csel w9, w9, wzr, gt
    scvtf s1, w9
    LDV s0, cd_scroll
    fmin s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    STV s0, cd_scroll
    LEAVE

FN _cdt_ui
    cmp w0, #DQ_DRAW
    b.eq draw
    cmp w0, #DQ_DOWN
    b.eq down
    cmp w0, #DQ_WHEEL
    b.eq wheel
    cmp w0, #DQ_KEY                 ; the keyboard does nothing here, Escape neither
    ccmp w0, #DQ_CHAR, #4, ne
    ccmp w0, #DQ_PAUSES, #4, ne
    cset w0, eq
    ret

wheel:
    ENTER CL_SIZE
    fmov s8, s0
    fmov s1, #10.0
    LDV s2, cd_scroll
    fmsub s0, s8, s1, s2
    STV s0, cd_scroll
    mov x0, sp
    bl lay
    mov w0, #1
    LEAVE

draw:
    ENTER CL_SIZE
    mov x0, sp
    bl lay
    CSTR x0, "multiplayer.codeOfConduct.title"
    bl _gui_tr
    ldp w1, w2, [sp, #CL_TX]
    mov w3, #-1
    mov w4, #TF_SHADOW|TF_BOLD
    bl _text_draw
    CSTR x0, "gui/sprites/widget/text_field"
    bl _gui_tex
    ldp w1, w2, [sp, #CL_AX]
    ldp w3, w4, [sp, #CL_AW]
    mov w5, #-1
    bl _gui_sprite
    bl _gui_push
    ldp w0, w1, [sp, #CL_AX]
    ldp w2, w3, [sp, #CL_AW]
    add w0, w0, #1
    add w1, w1, #1
    sub w2, w2, #2
    sub w3, w3, #2
    bl _gui_clip
    LDV s0, cd_scroll
    fcvtas w28, s0
    LDV x19, cd_lines
    LDV w20, cd_n
    ldp w21, w22, [sp, #CL_AX]
    ldr w23, [sp, #CL_AH]
    add w23, w23, w22               ; its lower edge
    sub w24, w22, #LINE
    add w21, w21, #PAD
    add w22, w22, #PAD
    sub w22, w22, w28
1:  cbz w20, 3f
    cmp w22, w23
    b.ge 3f
    cmp w22, w24
    b.lt 2f
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_line
2:  add x19, x19, #TL_SIZE
    add w22, w22, #LINE
    sub w20, w20, #1
    b 1b
3:  bl _gui_pop
    ldr w3, [sp, #CL_CONTENT]
    ldp w10, w9, [sp, #CL_AW]
    cmp w3, w9
    b.le 4f
    ldp w0, w1, [sp, #CL_AX]
    add w0, w0, w10
    add w2, w1, w9
    mov w4, w28
    bl _gui_scrollbar
4:  bl on_box
    LDV w9, cd_tick
    CSTR x1, "gui/sprites/widget/checkbox"
    CSTR x10, "gui/sprites/widget/checkbox_highlighted"
    CSTR x11, "gui/sprites/widget/checkbox_selected"
    CSTR x12, "gui/sprites/widget/checkbox_selected_highlighted"
    cmp w0, #0
    csel x1, x10, x1, ne
    csel x11, x12, x11, ne
    cmp w9, #0
    csel x0, x11, x1, ne
    bl _gui_tex
    ldp w1, w2, [sp, #CL_KX]
    mov w3, #BOX
    mov w4, #BOX
    mov w5, #-1
    bl _gui_sprite
    CSTR x0, "multiplayer.codeOfConduct.check"
    bl _gui_tr
    ldp w1, w2, [sp, #CL_KX]
    add w1, w1, #BOX+4
    add w2, w2, #4
    MOV32 w3, 0xffe0e0e0
    mov w4, #TF_SHADOW
    bl _text_draw
    CSTR x0, "gui.acknowledge"
    mov w19, #0
5:  bl _gui_tr
    mov x20, x0
    mov w0, w19
    bl on_button
    add w5, w0, #1
    mov x0, x20
    ldp w1, w2, [sp, #CL_BX]
    add w1, w1, w19
    mov w3, #150
    mov w4, #20
    bl _gui_button
    cbnz w19, 9f
    mov w19, #150+GAP
    CSTR x0, "menu.disconnect"
    b 5b
9:  mov w0, #0
    LEAVE
; on_box() -> w0 1 the mouse is on the box or its label. on_button(w0 how far right) -> w0. The caller's sp = CL. No frame
on_box:
    ldp w0, w1, [sp, #CL_KX]
    ldr w2, [sp, #CL_KW]
    mov w3, #BOX
    b _gui_hover
on_button:
    ldp w9, w1, [sp, #CL_BX]
    add w0, w0, w9
    mov w2, #150
    mov w3, #20
    b _gui_hover

down:
    ENTER CL_SIZE
    mov x0, sp
    bl lay
    bl on_box
    cbz w0, 2f
    bl clack
    LDV w9, cd_tick
    eor w9, w9, #1
    STV w9, cd_tick
    b 9f
2:  mov w0, #0
    bl on_button
    cbz w0, 3f
    bl clack
    LDV w1, cd_hash                 ; kept only with the box ticked, else what was kept is forgotten
    LDV w9, cd_tick
    cmp w9, #0
    csel w1, w1, wzr, ne
    bl answered
    mov w0, #1
    bl _rm_conduct
    b 9f
3:  mov w0, #150+GAP
    bl on_button
    cbz w0, 9f
    bl clack
    mov w1, #0
    bl answered
    mov w0, #0
    bl _rm_conduct                  ; leaves the server
9:  mov w0, #1
    LEAVE
; answered(w1 hash): _dlgui closes the screen in the next frame
answered:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _cdt_addr
    bl _lists_conduct_set
    bl _cdt_gone
    ldp x29, x30, [sp], #16
    ret
; clack(): the sound of a button
clack:
    ADR x9, _ui
    ldr x9, [x9, #UI_ACTION]
    cbz x9, 1f
    mov w0, #UA_CLICK
    br x9
1:  ret
