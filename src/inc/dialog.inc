; Records of dialog.s. Everything in one is valid until _dlg_free. Coordinates and sizes are i32 GUI pixels.
.ifndef DIALOG_INC
.set DIALOG_INC, 1

; DG: a dialog
.set DG_BLOCKS, 0       ; its memory
.set DG_LBLOCKS, 8      ; and that of its layout
.set DG_TITLE, 16       ; CT*
.set DG_EXT, 24         ; CT* external_title, or 0
.set DG_KIND, 32        ; u32 DGK_*
.set DG_ESC, 36         ; u32 can_close_with_escape
.set DG_PAUSE, 40       ; u32
.set DG_AFTER, 44       ; u32 DGA_*
.set DG_COLS, 48        ; i32 columns
.set DG_BWIDTH, 52      ; i32 button_width
.set DG_NBODY, 56       ; u32
.set DG_NIN, 60         ; u32
.set DG_BODY, 64        ; DY*
.set DG_IN, 72          ; DI*
.set DG_BTN, 80         ; DB*: those in the list, then those of the footer
.set DG_NLIST, 88       ; u32 how many are in the list
.set DG_NBTN, 92        ; u32 all
.set DG_OUT, 96         ; char*: what _dlg_click made last
.set DG_LIST, 104       ; NV: `dialogs` of a dialog_list
.set DG_ROOT, 152       ; NV: all of it
.set DG_LW, 200         ; i32 the screen it is laid out for, 0 = not yet
.set DG_LH, 204
.set DG_PARTS, 208      ; DP*: the body's, from its top, then the footer's, from the screen's top
.set DG_NPART, 216      ; u32
.set DG_NBODYPART, 220  ; u32 how many are the body's
.set DG_CPART, 224      ; u32 there is room for
.set DG_TX, 228         ; i32 the title
.set DG_TY, 232
.set DG_WX, 236         ; i32 the warning button, 20 by 20
.set DG_WY, 240
.set DG_AX, 244         ; i32 the visible part of the body
.set DG_AY, 248
.set DG_AW, 252
.set DG_AH, 256
.set DG_CONTENT, 260    ; i32 the body's height
.set DG_SIZE, 272
.set DGK_NOTICE, 0
.set DGK_CONFIRM, 1
.set DGK_MULTI, 2
.set DGK_LINKS, 3
.set DGK_LIST, 4
.set DGA_CLOSE, 0
.set DGA_NONE, 1
.set DGA_WAIT, 2

; DB: a button and what it does
.set DB_LABEL, 0        ; CT*
.set DB_TIP, 8          ; CT* or 0
.set DB_WIDTH, 16       ; i32
.set DB_ACT, 20         ; u32 LKC_* of complink.s, DBA_*, or 0
.set DB_TEXT, 24        ; cstr: the link, command, template, identifier
.set DB_NV, 32          ; NV: the dialog, payload or additions; type 0 when there is none
.set DB_SIZE, 80
.set DBA_TEMPLATE, 8    ; dynamic/run_command
.set DBA_ALL, 9         ; dynamic/custom

; DY: a piece of the body
.set DY_ITEM, 0         ; SK*, 0 for a message
.set DY_TEXT, 8         ; CT*: the message, or what stands beside the item, or 0
.set DY_TWIDTH, 16      ; i32 its width
.set DY_W, 20           ; i32 the item's
.set DY_H, 24
.set DY_FLAGS, 28       ; u32 1 show_decorations, 2 show_tooltip, 4 it is an item
.set DY_SIZE, 32

; DI: an input
.set DI_KEY, 0          ; cstr
.set DI_LABEL, 8        ; CT*
.set DI_KIND, 16        ; u32 DIK_*
.set DI_WIDTH, 20       ; i32
.set DI_SHOWN, 24       ; u32 label_visible
.set DI_MAX, 28         ; u32 max_length
.set DI_TEXT, 32        ; char*: what is typed, room for 4 * DI_MAX + 1 bytes
.set DI_ON, 40          ; cstr on_true; number_range: label_format
.set DI_OFF, 48         ; cstr on_false
.set DI_OPTS, 56        ; DO*
.set DI_NOPT, 64        ; u32
.set DI_MULTI, 68       ; u32 1 = several lines
.set DI_LINES, 72       ; i32 max_lines, -1 none
.set DI_HEIGHT, 76      ; i32 the box
.set DI_START, 80       ; f32
.set DI_END, 84
.set DI_FIRST, 88       ; f32 initial, or the middle
.set DI_STEP, 92        ; f32
.set DI_HASSTEP, 96     ; u32
.set DI_VAL, 100        ; u32 on or off, or the option; f32 the slider, 0 to 1
.set DI_SIZE, 104
.set DIK_TEXT, 0
.set DIK_BOOL, 1
.set DIK_OPTION, 2
.set DIK_NUMBER, 3
.set DO_ID, 0           ; cstr
.set DO_NAME, 8         ; CT* or 0
.set DO_SIZE, 16

; DP: a piece of the layout
.set DP_KIND, 0         ; u32 DPK_*
.set DP_IDX, 4          ; u32 the input, button or piece of the body. A line: 1 = a click on it does nothing
.set DP_X, 8            ; i32
.set DP_Y, 12
.set DP_W, 16
.set DP_H, 20
.set DP_LINE, 24        ; const TL* of text.s
.set DP_COMP, 32        ; CT* the line is from
.set DP_SIZE, 40
.set DPK_LINE, 0
.set DPK_FIELD, 1
.set DPK_CHECK, 2
.set DPK_BUTTON, 3
.set DPK_CYCLE, 4
.set DPK_SLIDER, 5
.set DPK_ITEM, 6

; What screens.s asks dialogui.s: _dlgui(w0 DQ_*, w1, w2, s0) -> w0
.set DQ_WARNING, 0      ; 1 = the question whether to leave the server is over the dialog: widgets of screens.s, 10 yes, 11 no
.set DQ_DRAW, 1
.set DQ_DOWN, 2         ; w1 MOD_*: the left button. 1 = used
.set DQ_UP, 3
.set DQ_WHEEL, 4        ; s0 lines, up positive
.set DQ_KEY, 5          ; w1 key, w2 MOD_*. 1 = used
.set DQ_CHAR, 6         ; w1 code point
.set DQ_GONE, 7         ; the screen closed, or the connection ended
.set DQ_PAUSES, 8       ; 1 = a single player's world stands still
.set DQ_ANSWER, 9       ; w1 button of that question
.set DQ_SENT, 10        ; w1 0: the player agreed to the command that was asked about
.set DQ_POLL, 11        ; once a frame, before anything is drawn
.endif
