; opui.s: the edit screens of command blocks, structure blocks, jigsaw blocks and test blocks.
; Horizon (horizon-client/src/game): interface/block_editor.rs, administration/command_blocks.rs (the screen: buttons, label,
; draw_command_block, command_block_key_code), administration/structure_edit.rs, administration/jigsaw_edit.rs,
; administration/test_block_edit.rs.
; What a block is set to comes from cmdblock.s, strblock.s and the owner of the test block (_cb_view, _sbk_view, _sbk_jview,
; _tb_view) and goes back on Done (_cb_edit, _sbk_edit, _sbk_jedit, _tb_edit): they check the player and say in the chat what happened. Nothing changes in the world before.
; screens.s has the stack and the widgets; its row for SC_OPS names the functions here. Main thread.
;   _ui_opblock(LVL*, w1 x, w2 y, w3 z, w4 state) -> w0 1: the screen of the block there is open, 0 none has one
;   _cb_cart_open(w0 EN_ID) -> w0 1: the screen of the command block minecart is open: a command block's without the modes
;   _oui_build, _oui_over, _oui_act(w0 id), _oui_key(w0 key, w1 mods) -> 1 used, _oui_close
;   _oui_ask(w0 OU_*, w1, w2, s0) -> w0: what else screens.s asks of this screen
; Not here yet: test instances (nothing behind that block), a server's blocks and command block minecarts (packets).
; Generate of the jigsaw screen builds with _sg_place_jigsaw of sgplace.s (weak here: without it the block is only set).
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.ifndef SC_OPS
.error "ui.inc has no SC_OPS: its patch is not in"
.endif

.set WK_BUTTON, 1                   ; screens.s
.set WK_SLIDER, 2
.set WK_CTEXT, 3
.set WK_TEXT, 4
.set WK_FIELD, 5
.set WF_OFF, 1
.set WG_VAL, 28
.set WG_COLOR, 40
.set WG_TIP, 48
.set SG_EDITED, 1                   ; suggest.s
.set SG_KEY, 3
.set SG_DOWN, 4
.set SG_SCROLL, 5
.set SG_DRAW, 6
.set SG_CLOSE, 7
.set VK_ESC, 53
.set VK_RETURN, 36
.set VK_ENTER, 76
.set VK_TAB, 48
.set MOD_SHIFT, 1
.set GU_W, 32                       ; gui.s
.set GU_H, 36
.set TE_BUF, 0                      ; text.s
.set TE_LEN, 12
.set TE_CUR, 16
.set TE_SIZE, 64
.set LABEL, 0xffa0a0a0

.set CV_CMD, 0                      ; cmdblock.s
.set CV_OUT, 8
.set CV_MODE, 16
.set CV_COND, 20
.set CV_AUTO, 24
.set CV_TRACK, 28
.set CV_SIZE, 32
.set SB_NAME, 0                     ; strblock.s
.set SB_META, 16
.set SB_POS, 24
.set SB_SIZE, 36
.set SB_MODE, 48
.set SB_MIRROR, 52
.set SB_ROT, 56
.set SB_FLAGS, 60
.set SB_INTEG, 64
.set SB_SEED, 72
.set SB_SIZEOF, 80
.set SM_SAVE, 0
.set SM_LOAD, 1
.set SM_CORNER, 2
.set SM_DATA, 3
.set SBF_NOENT, 0
.set SBF_STRICT, 1
.set SBF_AIR, 3
.set SBF_BOX, 4
.set JB_NAME, 0
.set JB_TARGET, 8
.set JB_POOL, 16
.set JB_FINAL, 24
.set JB_JOINT, 32
.set JB_PLACE, 36
.set JB_SELECT, 40
.set JB_VERT, 44
.set JB_SIZE, 48

.set TV_TEXT, 0                     ; the test block's: _tb_view
.set TV_MODE, 8
.set TV_SIZE, 16
.set TM_START, 0

.set OK_CMD, 1                      ; ou_kind
.set OK_STR, 2
.set OK_JIG, 3
.set OK_TEST, 4
.set FIELDS, 10
.set FCAP, 256*4+8                  ; bytes of a field; the command has its own
.set CMDMAX, 32500
.set ID_FIELD, 100                  ; + the field
; the fields
.set F_CMD, 0
.set F_OUT, 1
.set F_NAME, 0                      ; of a structure block
.set F_POS, 1
.set F_SIZE, 4
.set F_INTEG, 7
.set F_SEED, 8
.set F_DATA, 9
.set J_POOL, 0                      ; of a jigsaw block
.set J_NAME, 1
.set J_TARGET, 2
.set J_FINAL, 3
.set J_SELECT, 4
.set J_PLACE, 5
; the buttons
.set B_DONE, 10
.set B_CANCEL, 11
.set B_TRACK, 12                    ; command block
.set B_MODE, 13
.set B_COND, 14
.set B_AUTO, 15
.set B_SAVE, 20                     ; structure block
.set B_LOAD, 21
.set B_DETECT, 22
.set B_NOENT, 23
.set B_STRICT, 24
.set B_MIRROR, 25
.set B_AIR, 26
.set B_BOX, 27
.set B_ROT, 30                      ; to 33
.set B_JOINT, 40                    ; jigsaw block
.set B_LEVELS, 41
.set B_KEEP, 42
.set B_GEN, 43

.zerofill __DATA,__bss,ou_kind,4,2
.zerofill __DATA,__bss,ou_lvl,8,3
.zerofill __DATA,__bss,ou_cart,4,2              ; EN_ID of the command block minecart it is about, 0 a block
.zerofill __DATA,__bss,ou_pos,12,2
.zerofill __DATA,__bss,ou_te,FIELDS*TE_SIZE,3
.zerofill __DATA,__bss,ou_buf,FIELDS*FCAP,3
.zerofill __DATA,__bss,ou_cmdb,CMDMAX*4+8,3
.zerofill __DATA,__bss,ou_outb,CMDMAX+8,3
.zerofill __DATA,__bss,ou_last,CMDMAX+8,3       ; the output as it was when the screen opened: the block's own goes with its next run
.zerofill __DATA,__bss,ou_cv,CV_SIZE,3
.zerofill __DATA,__bss,ou_sb,SB_SIZEOF,3
.zerofill __DATA,__bss,ou_jb,JB_SIZE,3
.zerofill __DATA,__bss,ou_tv,TV_SIZE,3
.zerofill __DATA,__bss,ou_focus,4,2             ; the field that has the keyboard: a click on a button does not take it
.zerofill __DATA,__bss,ou_tab,16,2              ; u8 the fields there are, in the order Tab takes
.zerofill __DATA,__bss,ou_ntab,4,2
.zerofill __DATA,__bss,ou_slide,4,2             ; f32
.zerofill __DATA,__bss,ou_levels,4,2
.zerofill __DATA,__bss,ou_keep,4,2
.zerofill __DATA,__bss,ou_text,2*256,3          ; labels made here

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro TR r, key
    CSTR x0, "\key"
    bl _gui_tr
    mov \r, x0
.endm
; the widgets, x counted from the middle of the window (w26)
.macro BT id, key, x, y, w
    TR x2, "\key"
    BTX \id, \x, \y, \w
.endm
.macro BTX id, x, y, w, flags=#0            ; the label in x2
    mov w7, \flags
    mov w1, #\id
    mov w3, #\x
    mov w4, #\y
    mov w5, #\w
    bl button
.endm
.macro LB key, x, y                         ; a label
    TR x2, "\key"
    mov w3, #\x
    mov w4, #\y
    bl label
.endm
.macro LR key, x, y                         ; one that ends there
    TR x2, "\key"
    mov w3, #\x
    mov w4, #\y
    bl label_right
.endm
.macro ED f, x, y, w
    mov w1, #\f
    mov w3, #\x
    mov w4, #\y
    mov w5, #\w
    bl edit
.endm
.macro ONOFF bit                            ; x2 the word for that bit of w22
    ubfx w0, w22, #\bit, #1
    bl onoff
.endm

.text
.p2align 2
; te(w0 field) -> x0 TE*. Leaf
te:
    ADR x9, ou_te
    ubfiz x0, x0, #6, #32
    add x0, x9, x0
    ret
; txt(w0 field) -> x0 its text. Leaf
txt:
    ADR x9, ou_te
    ubfiz x0, x0, #6, #32
    ldr x0, [x9, x0]
    ret
; make(w0 field, w1 most characters, x2 cstr): a field with that text
make:
    ENTER
    mov w20, w1
    mov x21, x2
    mov w22, w0
    bl te
    mov x19, x0
    mov w9, #FCAP
    ADR x10, ou_buf
    umaddl x1, w22, w9, x10
    mov w2, w20
    mov w3, #0
    mov w4, #0
    mov w5, #80
    mov w6, #20
    mov w7, #1
    bl _textedit_init
    mov x0, x19
    mov x1, x21
    bl _textedit_set
    LEAVE
; make_n(w0 field, w1 most characters, x2 i64)
make_n:
    ENTER 32
    mov w19, w0
    mov w20, w1
    mov x1, x2
    mov x0, sp
    bl _rt_itoa
    mov w0, w19
    mov w1, w20
    mov x2, sp
    bl make
    LEAVE

; ---------------------------------------------------------------- opening

FN _ui_opblock
    ENTER
    STV x0, ou_lvl
    ADR x9, ou_pos
    stp w1, w2, [x9]
    str w3, [x9, #8]
    STV wzr, ou_cart
    mov w19, #0
1:  add w19, w19, #1
    cmp w19, #OK_TEST
    b.hi 8f
    STV w19, ou_kind
    bl look
    cbz w0, 1b
2:                                  ; and from _cb_cart_open
    ADR x9, starts
    sub w10, w19, #1
    ldrsw x10, [x9, w10, uxtw #2]
    add x9, x9, x10
    blr x9
    mov w9, #ID_FIELD
    STV w9, ou_focus
    mov w0, #SC_OPS
    bl _ui_show
    LDV w9, ou_kind
    cmp w9, #OK_CMD
    b.ne 3f
    ADR x0, ou_te                   ; its completions are there from the start
    bl _sugg_box
3:  mov w0, #1
    LEAVE
8:  STV wzr, ou_kind
    STV wzr, ou_cart
    mov w0, #0
    LEAVE
; _cb_cart_open(w0 EN_ID): openMinecartCommandBlock. From vehicle.s, when an operator clicks it
FN _cb_cart_open
    ENTER                           ; the frame of _ui_opblock, which goes on with it
    STV w0, ou_cart
    mov w19, #OK_CMD
    STV w19, ou_kind
    bl look
    cbz w0, 8b
    b 2b
.p2align 2
starts: .long open_cmd-starts, open_str-starts, open_jig-starts, open_test-starts

; look() -> w0 1: a block of ou_kind is there; what it is set to is in x20 = ou_cv, ou_sb, ou_jb or ou_tv. Not kept: a copy, asked again
; while the screen is open only to see that the block still is there
look:
    ENTER JB_SIZE+CV_SIZE+SB_SIZEOF
    mov x4, sp
    LDV x0, ou_lvl
    ADR x9, ou_pos
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    LDV w19, ou_kind
    cmp w19, #OK_STR
    b.hi 3f
    b.eq 2f
    bl view_cmd
    b 9f
2:  bl _sbk_view
    b 9f
3:  cmp w19, #OK_JIG
    b.hi 4f
    bl _sbk_jview
    b 9f
4:  GOT x16, _tb_view               ; a direct call would stay with the weak stub
    blr x16
9:  LEAVE
; view_cmd(x0-x3 as where(), x4 CV*) -> w0: what the command block there or the one in the cart is set to
view_cmd:
    LDV w9, ou_cart
    cbz w9, 1f
    mov w0, w9
    mov x1, x4
    GOT x16, _cb_cart_view
    br x16
1:  b _cb_view
; where(): x0 LVL*, w1, w2, w3 the block. Leaf
where:
    LDV x0, ou_lvl
    ADR x9, ou_pos
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    ret

open_cmd:
    ENTER
    bl where
    ADR x4, ou_cv
    mov x20, x4
    bl view_cmd
    ADR x0, ou_last
    ldr x1, [x20, #CV_OUT]
    str x0, [x20, #CV_OUT]
    MOV32 w2, CMDMAX+8
    bl _strlcpy
    ADR x19, ou_te
    mov x0, x19
    ADR x1, ou_cmdb
    MOV32 w2, CMDMAX
    ADR x9, _gui                    ; where it will be: the completions go below it at once
    ldr w3, [x9, #GU_W]
    lsr w3, w3, #1
    sub w3, w3, #150
    mov w4, #50
    mov w5, #300
    mov w6, #20
    mov w7, #1
    bl _textedit_init
    mov x0, x19
    ldr x1, [x20, #CV_CMD]
    bl _textedit_set
    add x0, x19, #TE_SIZE
    ADR x1, ou_outb
    MOV32 w2, CMDMAX/4              ; so many characters surely fit
    mov w3, #0
    mov w4, #135
    mov w5, #276
    mov w6, #20
    mov w7, #3                      ; and cannot be edited
    bl _textedit_init
    bl show_out
    LEAVE
; show_out(): updatePreviousOutput
show_out:
    stp x29, x30, [sp, #-16]!
    ADR x9, ou_cv
    ldr x1, [x9, #CV_OUT]
    ldr w10, [x9, #CV_TRACK]
    CSTR x11, "-"
    cmp w10, #0
    csel x1, x1, x11, ne
    ADR x0, ou_te
    add x0, x0, #TE_SIZE
    bl _textedit_set
    ldp x29, x30, [sp], #16
    ret

open_str:
    ENTER
    bl where
    ADR x4, ou_sb
    mov x20, x4
    bl _sbk_view
    mov w0, #F_NAME
    mov w1, #128
    ldr x2, [x20, #SB_NAME]
    bl make
    mov w19, #0
1:  add w0, w19, #F_POS
    mov w1, #15
    add x9, x20, #SB_POS
    ldrsw x2, [x9, w19, uxtw #2]
    bl make_n
    add w0, w19, #F_SIZE
    mov w1, #15
    add x9, x20, #SB_SIZE
    ldrsw x2, [x9, w19, uxtw #2]
    bl make_n
    add w19, w19, #1
    cmp w19, #3
    b.lo 1b
    ldr s0, [x20, #SB_INTEG]
    bl share
    mov x2, x0
    mov w0, #F_INTEG
    mov w1, #15
    bl make
    mov w0, #F_SEED
    mov w1, #31
    ldr x2, [x20, #SB_SEED]
    bl make_n
    mov w0, #F_DATA
    mov w1, #128
    ldr x2, [x20, #SB_META]
    bl make
    LEAVE
; share(s0) -> x0 cstr: up to four digits behind the point, one at least. DecimalFormat("0.0###")
share:
    ENTER 16
    fcvt d0, s0
    str d0, [sp]
    ADR x19, ou_text
    mov x0, x19
    mov x1, #256
    CSTR x2, "%.4f"
    bl _snprintf
    mov x0, x19
    bl _strlen
    add x9, x19, x0
1:  ldrb w10, [x9, #-1]
    cmp w10, #'0'
    b.ne 2f
    ldrb w10, [x9, #-2]             ; the first digit stays
    cmp w10, #'.'
    b.eq 2f
    strb wzr, [x9, #-1]!
    b 1b
2:  mov x0, x19
    LEAVE

open_jig:
    ENTER
    bl where
    ADR x4, ou_jb
    mov x20, x4
    bl _sbk_jview
.irp f, POOL, NAME, TARGET
    mov w0, #J_\f
    mov w1, #128
    ldr x2, [x20, #JB_\f]
    bl make
.endr
    mov w0, #J_FINAL
    mov w1, #256
    ldr x2, [x20, #JB_FINAL]
    bl make
    mov w0, #J_SELECT
    mov w1, #3
    ldrsw x2, [x20, #JB_SELECT]
    bl make_n
    mov w0, #J_PLACE
    mov w1, #3
    ldrsw x2, [x20, #JB_PLACE]
    bl make_n
    STV wzr, ou_slide
    STV wzr, ou_levels
    mov w9, #1
    STV w9, ou_keep
    LEAVE

open_test:
    ENTER
    bl where
    ADR x4, ou_tv
    mov x20, x4
    GOT x16, _tb_view
    blr x16
    mov w0, #F_CMD
    mov w1, #128
    ldr x2, [x20, #TV_TEXT]
    bl make
    LEAVE

; ---------------------------------------------------------------- widgets

; button(w1 id, x2 label, w3 x from the middle, w4 y, w5 w, w7 flags)
button:
    mov w0, #WK_BUTTON
    add w3, w3, w26
    mov w6, #20
    b _ui_wg
label:
    stp x29, x30, [sp, #-16]!
    add w3, w3, w26
1:  mov w0, #WK_TEXT
    mov w1, #-1
    mov w5, #0
    mov w6, #9
    mov w7, #0
    bl _ui_wg
    MOV32 w9, LABEL
    str w9, [x0, #WG_COLOR]
    ldp x29, x30, [sp], #16
    ret
label_right:
    stp x29, x30, [sp, #-16]!
    stp x2, x3, [sp, #-32]!
    str w4, [sp, #16]
    mov x0, x2
    bl _text_width
    mov w9, w0
    ldr w4, [sp, #16]
    ldp x2, x3, [sp], #32
    add w3, w3, w26
    sub w3, w3, w9
    b 1b
; title(x2 cstr, w4 y)
title:
    mov w0, #WK_CTEXT
    mov w1, #-1
    mov w3, w26
    mov w5, #0
    mov w6, #9
    mov w7, #0
    b _ui_wg
; edit(w1 field, w3 x, w4 y, w5 w) -> WG*
edit:
    ADR x9, ou_ntab
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, ou_tab
    strb w1, [x9, w10, uxtw]
edit_only:                                  ; one that Tab passes by
    mov w0, w1
    ADR x9, ou_te
    ubfiz x2, x1, #6, #32
    add x2, x9, x2
    add w1, w0, #ID_FIELD
    mov w0, #WK_FIELD
    add w3, w3, w26
    mov w6, #20
    mov w7, #0
    b _ui_wg
; onoff(w0) -> x2 options.on or options.off
onoff:
    stp x29, x30, [sp, #-16]!
    cbz w0, 1f
    TR x2, "options.on"
    b 2f
1:  TR x2, "options.off"
2:  ldp x29, x30, [sp], #16
    ret
; pick(w0 which, x1 table of offsets to keys) -> x2 its text
pick:
    stp x29, x30, [sp, #-16]!
    ldrsw x9, [x1, w0, uxtw #2]
    add x0, x1, x9
    bl _gui_trd
    mov x2, x0
    ldp x29, x30, [sp], #16
    ret
.section __TEXT,__const
.macro WORDS name, words:vararg
.p2align 2
\name:
.irp w, \words
    .long \name\()_\w-\name
.endr
.endm
.macro WORD name, w, key
\name\()_\w: .asciz "\key"
.endm
WORDS cm_mode, seq, auto, red
WORD cm_mode, seq, "advMode.mode.sequence"
WORD cm_mode, auto, "advMode.mode.auto"
WORD cm_mode, red, "advMode.mode.redstone"
WORDS sm_mode, save, load, corner, data
WORD sm_mode, save, "structure_block.mode.save"
WORD sm_mode, load, "structure_block.mode.load"
WORD sm_mode, corner, "structure_block.mode.corner"
WORD sm_mode, data, "structure_block.mode.data"
WORDS sm_info, save, load, corner, data
WORD sm_info, save, "structure_block.mode_info.save"
WORD sm_info, load, "structure_block.mode_info.load"
WORD sm_info, corner, "structure_block.mode_info.corner"
WORD sm_info, data, "structure_block.mode_info.data"
WORDS sm_mir, none, lr, fb
WORD sm_mir, none, "mirror.none"
WORD sm_mir, lr, "mirror.left_right"
WORD sm_mir, fb, "mirror.front_back"
WORDS tm_mode, start, log, fail, accept
WORD tm_mode, start, "test_block.mode.start"
WORD tm_mode, log, "test_block.mode.log"
WORD tm_mode, fail, "test_block.mode.fail"
WORD tm_mode, accept, "test_block.mode.accept"
WORDS tm_info, start, log, fail, accept
WORD tm_info, start, "test_block.mode_info.start"
WORD tm_info, log, "test_block.mode_info.log"
WORD tm_info, fail, "test_block.mode_info.fail"
WORD tm_info, accept, "test_block.mode_info.accept"
WORDS jm_joint, roll, align
WORD jm_joint, roll, "jigsaw_block.joint.rollable"
WORD jm_joint, align, "jigsaw_block.joint.aligned"
.p2align 2
rot_x:  .long -101, -61, 21, 62             ; the four buttons of the rotation
rot_t:  .asciz "0\0\0\00090\0\000180\000270"
.text

FN _oui_build
    ENTER
    ADR x9, _gui
    ldp w27, w28, [x9, #GU_W]
    lsr w26, w27, #1
    STV wzr, ou_ntab
    bl _ui_focused                  ; the last field the player chose has the keyboard
    sub w9, w0, #ID_FIELD
    cmp w9, #FIELDS
    b.hs 1f
    LDV w10, ou_kind                ; the last output takes none
    cmp w10, #OK_CMD
    ccmp w9, #F_OUT, #0, eq
    b.eq 1f
    STV w0, ou_focus
1:  LDV w0, ou_focus
    bl _ui_focus
    LDV w9, ou_kind
    cmp w9, #OK_STR
    b.eq 2f
    b.hi 3f
    cbz w9, 9f
    bl build_cmd
    b 9f
2:  bl build_str
    b 9f
3:  cmp w9, #OK_JIG
    b.hi 4f
    bl build_jig
    b 9f
4:  bl build_test
9:  LEAVE

build_cmd:                                  ; w26 the middle, w28 the window's height
    ENTER
    ADR x20, ou_cv
    LDV w23, ou_cart
    cmp w23, #0
    mov w9, #15
    csel w24, w9, wzr, ne           ; getPreviousY: a cart's last output is lower, in the place of the modes
    TR x2, "advMode.setCommand"
    mov w4, #20
    bl title
    LB "advMode.command", -149, 40
    ED F_CMD, -150, 50, 300
    ADR x9, ou_te
    ldr w9, [x9, #TE_SIZE+TE_LEN]
    cbz w9, 1f
    TR x2, "advMode.previousOutput"
    mov w3, #-149
    add w4, w24, #125
    bl label
    mov w1, #F_OUT
    mov w3, #-150
    add w4, w24, #135
    mov w5, #276
    bl edit_only
1:  ldr w9, [x20, #CV_TRACK]
    CSTR x2, "X"
    CSTR x10, "O"
    cmp w9, #0
    csel x2, x10, x2, ne
    mov w1, #B_TRACK
    mov w3, #130
    add w4, w24, #135
    mov w5, #20
    mov w7, #0
    bl button
    cbnz w23, 6f                    ; a cart has no modes
    ldr w0, [x20, #CV_MODE]
    ADR x1, cm_mode
    bl pick
    BTX B_MODE, -154, 165, 100
    ldr w9, [x20, #CV_COND]
    cbz w9, 2f
    TR x2, "advMode.mode.conditional"
    b 3f
2:  TR x2, "advMode.mode.unconditional"
3:  BTX B_COND, -50, 165, 100
    ldr w9, [x20, #CV_AUTO]
    cbz w9, 4f
    TR x2, "advMode.mode.autoexec.bat"
    b 5f
4:  TR x2, "advMode.mode.redstoneTriggered"
5:  BTX B_AUTO, 54, 165, 100
6:  lsr w22, w28, #2
    add w22, w22, #132
    TR x2, "gui.done"
    mov w1, #B_DONE
    mov w3, #-154
    mov w4, w22
    mov w5, #150
    mov w7, #0
    bl button
    TR x2, "gui.cancel"
    mov w1, #B_CANCEL
    mov w3, #4
    mov w4, w22
    mov w5, #150
    mov w7, #0
    bl button
    LEAVE

build_str:
    ENTER
    ADR x20, ou_sb
    ldr w21, [x20, #SB_MODE]
    ldr w22, [x20, #SB_FLAGS]
    BT B_DONE, "gui.done", -154, 210, 150
    BT B_CANCEL, "gui.cancel", 4, 210, 150
    mov w0, w21
    ADR x1, sm_mode
    bl pick
    BTX B_MODE, -154, 185, 50
    cbnz w21, 2f                    ; SM_SAVE
    BT B_SAVE, "structure_block.button.save", 104, 185, 50
    BT B_DETECT, "structure_block.button.detect_size", 104, 120, 50
    ONOFF SBF_AIR
    BTX B_AIR, 104, 80, 50
2:  cmp w21, #SM_LOAD
    b.ne 5f
    BT B_LOAD, "structure_block.button.load", 104, 185, 50
    ONOFF SBF_STRICT
    BTX B_STRICT, 104, 120, 50
    ldr w0, [x20, #SB_MIRROR]
    ADR x1, sm_mir
    bl pick
    BTX B_MIRROR, -20, 185, 40
    ONOFF SBF_BOX
    BTX B_BOX, 104, 80, 50
    mov w23, #0
3:  ADR x2, rot_t
    add x2, x2, w23, uxtw #2
    add w1, w23, #B_ROT
    ADR x9, rot_x
    ldr w3, [x9, w23, uxtw #2]
    mov w4, #185
    mov w5, #40
    ldr w9, [x20, #SB_ROT]
    cmp w9, w23                     ; the one it has cannot be pressed
    cset w7, eq
    bl button
    add w23, w23, #1
    cmp w23, #4
    b.lo 3b
5:  cmp w21, #SM_LOAD
    b.hi 6f
    eor w22, w22, #1<<SBF_NOENT
    ONOFF SBF_NOENT
    BTX B_NOENT, 104, 160, 50
6:  TR x2, "block.minecraft.structure_block"
    mov w4, #10
    bl title
    cmp w21, #SM_DATA
    b.eq 7f
    LB "structure_block.structure_name", -153, 30
    ED F_NAME, -152, 40, 300
7:  cmp w21, #SM_LOAD
    b.hi 8f
    LB "structure_block.position", -153, 70
    ED F_POS, -152, 80, 80
    ED F_POS+1, -72, 80, 80
    ED F_POS+2, 8, 80, 80
    LR "structure_block.include_entities", 154, 150
8:  cbnz w21, 10f
    LB "structure_block.size", -153, 110
    ED F_SIZE, -152, 120, 80
    ED F_SIZE+1, -72, 120, 80
    ED F_SIZE+2, 8, 120, 80
    LR "structure_block.detect_size", 154, 110
    LR "structure_block.show_air", 154, 70
10: cmp w21, #SM_LOAD
    b.ne 11f
    LB "structure_block.integrity", -153, 110
    ED F_INTEG, -152, 120, 80
    ED F_SEED, -72, 120, 80
    LR "structure_block.strict", 154, 110
    LR "structure_block.show_boundingbox", 154, 70
11: cmp w21, #SM_DATA
    b.ne 12f
    LB "structure_block.custom_data", -153, 110
    ED F_DATA, -152, 120, 240
12: mov w0, w21
    ADR x1, sm_info
    bl pick
    mov w3, #-153
    mov w4, #174
    bl label
    LEAVE

build_jig:
    ENTER 32
    ADR x20, ou_jb
    bl jig_ok
    eor w22, w0, #1                 ; WF_OFF of what needs three good names
    ldr w23, [x20, #JB_VERT]
    cbz w23, 1f
    ldr w0, [x20, #JB_JOINT]
    ADR x1, jm_joint
    bl pick
    BTX B_JOINT, 54, 160, 100
1:  LDV w1, ou_levels               ; the slider
    ADR x19, ou_text
    add x0, x19, #224
    sxtw x1, w1
    bl _rt_itoa
    add x9, x19, #224
    str x9, [sp]
    TR x2, "jigsaw_block.levels"
    mov x0, x19
    mov x1, #224
    mov x3, sp
    mov w4, #1
    bl _gui_fmt
    mov x2, x19
    mov w0, #WK_SLIDER
    mov w1, #B_LEVELS
    sub w3, w26, #154
    mov w4, #185
    mov w5, #100
    mov w6, #20
    mov w7, #0
    bl _ui_wg
    LDV w9, ou_slide
    str w9, [x0, #WG_VAL]
    TR x9, "jigsaw_block.keep_jigsaws"
    str x9, [sp]
    LDV w0, ou_keep
    bl onoff
    str x2, [sp, #8]
    TR x2, "options.generic_value"
    add x0, x19, #256
    mov x1, #256
    mov x3, sp
    mov w4, #2
    bl _gui_fmt
    add x2, x19, #256
    BTX B_KEEP, -50, 185, 100
    TR x2, "jigsaw_block.generate"
    BTX B_GEN, 54, 185, 100, w22
    TR x2, "gui.done"
    BTX B_DONE, -154, 210, 150, w22
    BT B_CANCEL, "gui.cancel", 4, 210, 150
    LB "jigsaw_block.pool", -153, 10
    ED J_POOL, -153, 20, 300
    LB "jigsaw_block.name", -153, 45
    ED J_NAME, -153, 55, 300
    LB "jigsaw_block.target", -153, 80
    ED J_TARGET, -153, 90, 300
    LB "jigsaw_block.final_state", -153, 115
    ED J_FINAL, -153, 125, 300
    LB "jigsaw_block.selection_priority", -153, 150
    ED J_PLACE, -50, 160, 98
    mov x24, x0
    TR x9, "jigsaw_block.placement_priority.tooltip"
    str x9, [x24, #WG_TIP]
    LB "jigsaw_block.placement_priority", -50, 150
    ED J_SELECT, -153, 160, 98
    mov x24, x0
    TR x9, "jigsaw_block.selection_priority.tooltip"
    str x9, [x24, #WG_TIP]
    cbz w23, 9f
    LB "jigsaw_block.joint_label", 53, 150
9:  LEAVE

build_test:
    ENTER
    ADR x20, ou_tv
    ldr w19, [x20, #TV_MODE]
    cbz w19, 1f                     ; the block that starts tests has no message
    ED F_CMD, -152, 80, 240
1:  mov w0, w19
    ADR x1, tm_mode
    bl pick
    BTX B_MODE, -154, 185, 50
    BT B_DONE, "gui.done", -154, 210, 150
    BT B_CANCEL, "gui.cancel", 4, 210, 150
    TR x2, "block.minecraft.test_block"
    mov w4, #10
    bl title
    cbz w19, 2f
    LB "test_block.message", -153, 70
2:  mov w0, w19
    ADR x1, tm_info
    bl pick
    mov w3, #-153
    mov w4, #174
    bl label
    LEAVE

; ---------------------------------------------------------------- what the fields say

; name_char(w0) -> w0 1: a character of a namespace. Leaf, uses w9, w10
name_char:
    sub w9, w0, #'a'
    cmp w9, #26
    b.lo 1f
    sub w9, w0, #'0'
    cmp w9, #10
    b.lo 1f
    cmp w0, #'_'
    mov w9, #'-'
    ccmp w0, w9, #4, ne
    mov w9, #'.'
    ccmp w0, w9, #4, ne
    cset w0, eq
    ret
1:  mov w0, #1
    ret
; ident(x0 cstr) -> w0 1 when it is an identifier: structure_block.rs parse_identifier
ident:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x0
1:  ldrb w9, [x20]                  ; the first colon ends the namespace
    cbz w9, 4f
    cmp w9, #':'
    b.eq 2f
    add x20, x20, #1
    b 1b
2:  sub x9, x20, x19
    cmp x9, #2                      ; ".." is none
    b.ne 3f
    ldrh w9, [x19]
    mov w10, #0x2e2e
    cmp w9, w10
    b.eq 8f
3:  cmp x19, x20
    b.eq 31f
    ldrb w0, [x19], #1
    bl name_char
    cbz w0, 8f
    b 3b
31: add x19, x20, #1
4:  ldrb w0, [x19], #1
    cbz w0, 7f
    cmp w0, #'/'
    b.eq 4b
    bl name_char
    cbnz w0, 4b
8:  mov w0, #0
    b 9f
7:  mov w0, #1
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; jig_ok() -> w0 1: name, target and pool are identifiers. updateValidity
jig_ok:
    ENTER
    mov w19, #J_POOL
1:  mov w0, w19
    bl txt
    bl ident
    cbz w0, 9f
    add w19, w19, #1
    cmp w19, #J_TARGET
    b.ls 1b
9:  LEAVE

; whole(x0 cstr, x1 the largest number) -> x0: that number, or 0 when it is none or out of -x1-1..x1. str::parse. Leaf
whole:
    ldrb w9, [x0]
    mov w12, #0
    cmp w9, #'+'
    b.eq 1f
    cmp w9, #'-'
    b.ne 2f
    mov w12, #1
1:  add x0, x0, #1
2:  add x13, x1, x12                ; the largest size it may have
    mov x10, #0
    ldrb w9, [x0]
    cbz w9, 8f
3:  ldrb w9, [x0], #1
    cbz w9, 5f
    sub w9, w9, #'0'
    cmp w9, #9
    b.hi 8f
    lsr x11, x10, #60               ; ten times that is too much for certain
    cbnz x11, 8f
    add x10, x10, x10, lsl #2
    add x10, x9, x10, lsl #1
    cmp x10, x13
    b.hi 8f
    b 3b
5:  cmp w12, #0
    cneg x0, x10, ne
    ret
8:  mov x0, #0
    ret
; whole32(w0 field) -> w0
whole32:
    stp x29, x30, [sp, #-16]!
    bl txt
    mov w1, #0x7fffffff
    bl whole
    ldp x29, x30, [sp], #16
    ret
; decimal(x0 cstr) -> s0: a number with spaces around it or 1. trim().parse::<f32>().unwrap_or(1.0)
decimal:
    ENTER 16
    mov x19, x0
    mov x9, x0
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    orr w10, w10, #32
    cmp w10, #'x'                   ; hexadecimal, which strtof knows, and nan(...)
    mov w11, #'('
    ccmp w10, w11, #4, ne
    b.eq 8f
    b 1b
2:  mov x0, x19
    mov x1, sp
    bl _strtof
    ldr x9, [sp]
    cmp x9, x19
    b.eq 8f
3:  ldrb w10, [x9], #1
    cmp w10, #' '
    b.eq 3b
    cbz w10, 9f
8:  fmov s0, #1.0
9:  LEAVE

; ---------------------------------------------------------------- what is pressed

; next(w0 value, w1 how many) -> w0 the next one, with Shift the one before. cycle
next:
    stp x29, x30, [sp, #-32]!
    stp w0, w1, [sp, #16]
    bl _ui_mods
    tst w0, #MOD_SHIFT
    ldp w0, w1, [sp, #16]
    mov w9, #1
    sub w10, w1, #1
    csel w9, w9, w10, eq
    add w0, w0, w9
    udiv w9, w0, w1
    msub w0, w9, w1, w0
    ldp x29, x30, [sp], #32
    ret
; alt() -> w0 1: an Option key is held, the left (58) or the right one (61). Leaf
alt:
    ADR x9, _win_state              ; a bit for each virtual key
    ldrb w9, [x9, #58>>3]
    mov w10, #1<<(58&7)|1<<(61&7)
    tst w9, w10
    cset w0, ne
    ret

FN _oui_act
    ENTER
    mov w19, w0
    cmp w19, #B_CANCEL
    b.eq 8f
    cmp w19, #B_DONE
    b.ne 1f
    mov w0, #0
    bl done
    b 9f
1:  LDV w9, ou_kind
    cmp w9, #OK_STR
    b.eq act_str
    b.hi act_jig
    ; a command block
    ADR x20, ou_cv
    mov w10, #CV_TRACK
    cmp w19, #B_TRACK
    b.eq 3f
    mov w10, #CV_COND
    cmp w19, #B_COND
    b.eq 3f
    mov w10, #CV_AUTO
    cmp w19, #B_AUTO
    b.eq 3f
    cmp w19, #B_MODE
    b.ne 9f
    ldr w9, [x20, #CV_MODE]         ; Mode::next: Shift does nothing here
    add w9, w9, #1
    cmp w9, #3
    csel w9, wzr, w9, hs
    str w9, [x20, #CV_MODE]
    b 9f
3:  ldr w9, [x20, w10, uxtw]
    cmp w9, #0
    cset w9, eq
    str w9, [x20, w10, uxtw]
    cmp w19, #B_TRACK
    b.ne 9f
    bl show_out
    b 9f
8:  bl _ui_back
9:  LEAVE
act_str:                                    ; in _oui_act
    ADR x20, ou_sb
    sub w0, w19, #B_SAVE-1          ; SAVE 1, LOAD 2, DETECT 3 of _sbk_edit
    sub w9, w0, #1
    cmp w9, #3
    b.hs 1f
    bl done
    b 9b
1:  sub w9, w19, #B_ROT
    cmp w9, #4
    b.hs 2f
    str w9, [x20, #SB_ROT]
    b 9b
2:  cmp w19, #B_MIRROR
    b.ne 3f
    ldr w0, [x20, #SB_MIRROR]
    mov w1, #3
    bl next
    str w0, [x20, #SB_MIRROR]
    b 9b
3:  cmp w19, #B_MODE
    b.ne 5f
    bl alt                          ; with it the data mode too
    add w1, w0, #3
    ldr w0, [x20, #SB_MODE]
    cmp w0, w1
    b.lo 4f
    bl _ui_mods                     ; one that is not in the list steps from before its start
    tst w0, #MOD_SHIFT
    mov w0, #SM_SAVE
    mov w9, #SM_LOAD
    csel w0, w0, w9, eq
    b 41f
4:  bl next
41: str w0, [x20, #SB_MODE]
    b 9b
5:  mov w10, #1<<SBF_NOENT
    cmp w19, #B_NOENT
    b.eq 6f
    mov w10, #1<<SBF_STRICT
    cmp w19, #B_STRICT
    b.eq 6f
    mov w10, #1<<SBF_AIR
    cmp w19, #B_AIR
    b.eq 6f
    mov w10, #1<<SBF_BOX
    cmp w19, #B_BOX
    b.ne 9b
6:  ldr w9, [x20, #SB_FLAGS]
    eor w9, w9, w10
    str w9, [x20, #SB_FLAGS]
    b 9b
act_jig:                                    ; in _oui_act
    cmp w9, #OK_TEST
    b.eq act_test
    cmp w19, #B_KEEP
    b.ne 1f
    LDV w9, ou_keep
    eor w9, w9, #1
    STV w9, ou_keep
    b 9b
1:  cmp w19, #B_JOINT
    b.ne 2f
    ADR x9, ou_jb
    ldr w10, [x9, #JB_JOINT]
    eor w10, w10, #1
    str w10, [x9, #JB_JOINT]
    b 9b
2:  cmp w19, #B_GEN
    b.ne 9b
    bl generate
    b 9b

act_test:                                   ; in _oui_act
    cmp w19, #B_MODE
    b.ne 9b
    ADR x20, ou_tv
    ldr w0, [x20, #TV_MODE]
    mov w1, #4
    bl next
    str w0, [x20, #TV_MODE]
    b 9b

; generate(): the block gets what the screen has, then the pool is built from the block in front of it. generate_jigsaw_block of
; administration/jigsaw_blocks.rs
generate:
    ENTER JB_SIZE+16
    bl where                        ; the screen forgets it as it closes
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    LDV w24, ou_levels
    LDV w25, ou_keep
    mov w0, #0
    bl done
    cbz w0, 9f                      ; the player may not, or the block is gone
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov x4, sp
    bl _sbk_jview
    cbz w0, 9f
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    CSTR x1, "orientation"
    bl _st_get_str
    cbz x0, 9f
    ldrb w9, [x0]                   ; down_, up_, north_, south_, west_, east_: its front
    cmp w9, #'d'
    cset w10, eq
    sub w22, w22, w10
    cmp w9, #'u'
    cinc w22, w22, eq
    cmp w9, #'n'
    cset w10, eq
    sub w23, w23, w10
    cmp w9, #'s'
    cinc w23, w23, eq
    cmp w9, #'w'
    cset w10, eq
    sub w21, w21, w10
    cmp w9, #'e'
    cinc w21, w21, eq
    add x4, sp, #JB_SIZE
    stp w21, w22, [x4]
    str w23, [x4, #8]
    ldr x1, [sp, #JB_POOL]
    ldr x2, [sp, #JB_TARGET]
    mov x0, x20
    mov w3, w24
    mov w5, w25
    GOT x16, _sg_place_jigsaw
    blr x16
9:  LEAVE

; done(w0 of a structure block: 0 Done, 1 SAVE, 2 LOAD, 3 DETECT) -> w0 1: the block got what the screen has. The screen closes
done:
    ENTER
    mov w21, w0
    LDV w9, ou_kind
    cmp w9, #OK_STR
    b.eq 2f
    b.hi 3f
    ADR x20, ou_cv
    mov w0, #F_CMD
    bl txt
    str x0, [x20, #CV_CMD]
    LDV w0, ou_cart
    cbz w0, 1f
    mov x1, x20
    GOT x16, _cb_cart_edit
    blr x16
    b 8f
1:  bl where
    mov x4, x20
    bl _cb_edit
    b 8f
2:  ADR x20, ou_sb
    mov w0, #F_NAME
    bl txt
    str x0, [x20, #SB_NAME]
    mov w0, #F_DATA
    bl txt
    str x0, [x20, #SB_META]
    mov w19, #0
21: add w0, w19, #F_POS
    bl whole32
    add x9, x20, #SB_POS
    str w0, [x9, w19, uxtw #2]
    add w0, w19, #F_SIZE
    bl whole32
    add x9, x20, #SB_SIZE
    str w0, [x9, w19, uxtw #2]
    add w19, w19, #1
    cmp w19, #3
    b.lo 21b
    mov w0, #F_INTEG
    bl txt
    bl decimal
    str s0, [x20, #SB_INTEG]
    mov w0, #F_SEED
    bl txt
    mov x1, #0x7fffffffffffffff
    bl whole
    str x0, [x20, #SB_SEED]
    bl where
    mov x4, x20
    mov w5, w21
    bl _sbk_edit
    b 8f
3:  cmp w9, #OK_TEST
    b.eq 4f
    bl jig_ok                       ; Enter works only while Done does
    cbz w0, 9f
    ADR x20, ou_jb
.irp f, POOL, NAME, TARGET, FINAL
    mov w0, #J_\f
    bl txt
    str x0, [x20, #JB_\f]
.endr
    mov w0, #J_SELECT
    bl whole32
    str w0, [x20, #JB_SELECT]
    mov w0, #J_PLACE
    bl whole32
    str w0, [x20, #JB_PLACE]
    bl where
    mov x4, x20
    bl _sbk_jedit
    b 8f
4:  ADR x20, ou_tv
    mov w0, #F_CMD
    bl txt
    str x0, [x20, #TV_TEXT]
    bl where
    mov x4, x20
    GOT x16, _tb_edit
    blr x16
8:  mov w21, w0
    bl _ui_back
    mov w0, w21
9:  LEAVE

; ---------------------------------------------------------------- keys, and what else is asked

; sugg(w0 SG_*, w1, w2, s0) -> w0: suggest.s, for the command
sugg:
    LDV w9, ou_kind
    cmp w9, #OK_CMD
    b.ne 1f
    ADR x9, _ui_sugg
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  mov w0, #0
    ret

FN _oui_key
    ENTER
    mov w19, w0
    mov w20, w1
    mov w0, #SG_KEY
    mov w1, w19
    mov w2, w20
    bl sugg
    cbnz w0, 9f
    cmp w19, #VK_ESC
    b.ne 1f
    bl _ui_back
    b 8f
1:  cmp w19, #VK_RETURN
    b.eq 2f
    cmp w19, #VK_ENTER
    b.ne 3f
2:  LDV w9, ou_kind
    cmp w9, #OK_TEST                ; its screen has no key for Done
    b.eq 8f
    mov w0, #0
    bl done
    b 8f
3:  mov w0, #0
    cmp w19, #VK_TAB
    b.ne 9f
    LDV w10, ou_ntab                ; from field to field, and around
    cbz w10, 8f
    LDV w11, ou_focus
    sub w11, w11, #ID_FIELD
    ADR x12, ou_tab
    mov w9, #0
4:  ldrb w13, [x12, w9, uxtw]
    cmp w13, w11
    b.eq 5f
    add w9, w9, #1
    cmp w9, w10
    b.lo 4b
    mov w9, #0                      ; the one it had is not on the screen
    b 6f
5:  tst w20, #MOD_SHIFT
    sub w13, w10, #1
    csinc w13, w13, wzr, ne
    add w9, w9, w13
    udiv w13, w9, w10
    msub w9, w13, w10, w9
6:  ldrb w0, [x12, w9, uxtw]
    add w0, w0, #ID_FIELD
    STV w0, ou_focus
    bl _ui_focus
8:  mov w0, #1
9:  LEAVE

FN _oui_ask
    cmp w0, #OU_CHAR
    b.eq ask_char
    cmp w0, #OU_SLIDE
    b.eq ask_slide
    mov w9, w0
    mov w0, #SG_EDITED
    cmp w9, #OU_EDITED
    b.eq sugg
    mov w0, #SG_DOWN
    cmp w9, #OU_DOWN
    b.eq sugg
    mov w0, #SG_SCROLL
    cmp w9, #OU_WHEEL
    b.eq sugg
    mov w0, #0
    ret
; the levels, 0 to 20: floor(clamp(value) * 20)
ask_slide:
    cmp w1, #B_LEVELS
    b.ne 1f
    movi d1, #0
    fmov s2, #1.0
    fmax s0, s0, s1
    fmin s0, s0, s2
    STV s0, ou_slide
    fmov s1, #20.0
    fmul s0, s0, s1
    fcvtms w9, s0
    STV w9, ou_levels
1:  mov w0, #0
    ret
; is that character refused in the field w1? Only a structure's name is choosy: Screen.isValidCharacterForName
ask_char:
    LDV w9, ou_kind
    cmp w9, #OK_STR
    mov w10, #ID_FIELD+F_NAME
    ccmp w1, w10, #0, eq
    b.ne 8f
    stp x29, x30, [sp, #-16]!
    ADR x9, ou_te
    ldr x10, [x9, #TE_BUF]
    ldr w11, [x9, #TE_CUR]
    mov w12, #-1                    ; the first colon and the first slash
    mov w13, #-1
    mov w14, #0
1:  ldrb w9, [x10, w14, uxtw]
    cbz w9, 3f
    cmp w9, #':'
    ccmn w12, #1, #0, eq
    csel w12, w14, w12, eq
    cmp w9, #'/'
    ccmn w13, #1, #0, eq
    csel w13, w14, w13, eq
    add w14, w14, #1
    b 1b
3:  cmp w2, #'/'
    b.eq 5f
    cmp w2, #':'
    b.eq 4f
    mov w0, w2
    cmp w2, #128
    b.hs 7f
    bl name_char
    eor w0, w0, #1
    b 9f
4:  cmn w12, #1                     ; one colon, before any slash
    b.ne 7f
    cmn w13, #1
    b.eq 6f
    cmp w11, w13
    b.ls 6f
    b 7f
5:  cmp w12, w11                    ; a slash only behind the colon
    b.ge 7f
6:  mov w0, #0
    b 9f
7:  mov w0, #1
9:  ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    ret

FN _oui_over                                ; over the widgets: the completions. Then: is the block still there?
    ENTER
    mov w0, #SG_DRAW
    bl sugg
    bl look
    cbnz w0, 9f
    bl _ui_back
9:  LEAVE
FN _oui_close
    ENTER
    mov w0, #SG_CLOSE
    bl sugg
    STV wzr, ou_kind
    STV wzr, ou_cart
    LEAVE

; ---------------------------------------------------------------- without sgplace.s, and before cmdblock.s has carts
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; (the linker takes the first label of a block for a strong one)
.irp f, _sg_place_jigsaw, _cb_cart_view, _cb_cart_edit
.globl \f
.weak_definition \f
\f:
    mov w0, #0
    ret
.endr
