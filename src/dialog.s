; dialog.s: a server's dialogs: what one holds, the values of its inputs, the click its buttons make of them, and where
; everything goes. Nothing here draws, sends or opens anything.
; Horizon: horizon-client/src/dialog.rs, horizon-client/src/dialog_screen.rs (Layout)
;   _dlg_parse(const NV *dialog) -> DG*, or 0 when a field cannot be read: then there is no dialog at all
;   _dlg_parse_tag(const u8 *tag, x1 len) -> the same for a tag as in a packet: type byte and payload
;   _dlg_free(DG* or 0)
;   _dlg_resolve(DG*)                    a dialog_list: a button for each dialog it names. Once, before the layout
;   _dlg_layout(DG*, w1 width, w2 height)  fills DG_PARTS; keeps them while the size stays. DG_LW 0 asks for it again
;   _dlg_click(DG*, const DB*, LK *out) -> w0 1: what the button does, as complink.s gives a click (with _link_extra);
;                                        0 = nothing. Valid until the next _dlg_click and _link_at
;   _dlg_cancel(DG*) -> DB* or 0         the button whose action Escape runs
;   _dlg_message(const DI*, out, x2 cap) what stands on an option's or a number's control, with codes
;   _dlg_entry(const RG* or 0, cstr id, NV *out) -> w0 1, _dlg_at(RG*, w1 id, NV *out) -> x0 name, w1 1: a dialog of the
;                                        server's registry, or of the game's own data when the server left it out
;   _dlg_links(w0 how many, const u8 *entries, x2 length), _dlg_nlinks() -> w0   the links of the server, for a dialog of the
;                                        type server_links; how many of them may be opened
;   _dlg_label(const NV *dialog, out, x2 cap) -> w0 1   what stands on a button that opens it
;   _dlg_own(cstr id, NV *out) -> w0 1   a dialog of the game's own data
;   _dlg_scaled(const DI*) -> s0         the number a slider stands for
;   _dlg_number(out[32], s0) -> x0 length  whole numbers without a fraction, others as Float.toString
; Records: inc/dialog.inc. Main thread.
; Not as in Horizon: a text input holds at most 8192 characters; what goes to the server keeps the order the additions
; came in (Horizon sorts, vanilla has none).
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "score.inc"
.include "dialog.inc"

.set LK_HOVER, 0                    ; complink.s
.set LK_CLICK, 4
.set LK_HTEXT, 8
.set LK_CTEXT, 24
.set LKC_URL, 1
.set LKC_RUN, 2
.set LKC_PAGE, 5
.set LKC_DIALOG, 6
.set LKC_CUSTOM, 7
.set LX_TAG, 8
.set LX_TAGLEN, 16
.set RB_ERR, 16                     ; netbuf.s
.set RB_SIZE, 32
.set NV_PTR, 0                      ; nbt.s
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set TL_PTR, 0                      ; text.s
.set TL_LEN, 8
.set TL_COLOR, 12
.set TL_FLAGS, 16
.set TL_SIZE, 24
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set MAXTEXT, 8192
.set EL_W, 0                        ; an element of the body: i32 width, height, u32 its first part and the one behind it
.set EL_H, 4
.set EL_FIRST, 8
.set EL_END, 12
.set EL_SIZE, 16

.macro LDV reg, sym
    adrp x16, \sym@PAGE
    ldr \reg, [x16, \sym@PAGEOFF]
.endm
.macro STV reg, sym
    adrp x16, \sym@PAGE
    str \reg, [x16, \sym@PAGEOFF]
.endm
.macro NAMES label, list:vararg
    .section __TEXT,__cstring,cstring_literals
    .irp v, \list
\label\()_\@_\v: .asciz "\v"
    .endr
    .section __DATA,__const
    .p2align 3
\label:
    .irp v, \list
    .quad \label\()_\@_\v
    .endr
    .quad 0
    .text
.endm
NAMES Lkinds, notice, confirmation, multi_action, server_links, dialog_list
NAMES Lafters, close, none, wait_for_response
NAMES Lbodies, plain_message, item
NAMES Lcontrols, text, boolean, single_option, number_range
.section __TEXT,__cstring,cstring_literals
Lt1: .asciz "open_url"
Lt2: .asciz "run_command"
Lt3: .asciz "suggest_command"
Lt4: .asciz "copy_to_clipboard"
Lt5: .asciz "change_page"
Lt6: .asciz "show_dialog"
Lt7: .asciz "custom"
Lt8: .asciz "dynamic/run_command"
Lt9: .asciz "dynamic/custom"
Lk_url: .asciz "url"
Lk_command: .asciz "command"
Lk_value: .asciz "value"
Lk_id: .asciz "id"
Lk_template: .asciz "template"
Lk_dialog: .asciz "dialog"
Lk_payload: .asciz "payload"
Lk_additions: .asciz "additions"
Lk_reg: .asciz "minecraft:dialog"
.section __DATA,__const
.p2align 3
Lactions: .quad Lt1, Lt2, Lt3, Lt4, Lt5, Lt6, Lt7, Lt8, Lt9, 0      ; in the order of LKC_*, then DBA_*
Lacttext: .quad Lk_url, Lk_command, Lk_command, Lk_value, 0, 0, Lk_id, Lk_template, Lk_id
Lacttag: .quad 0, 0, 0, 0, 0, Lk_dialog, Lk_payload, 0, Lk_additions
.text
.p2align 2

; ---------------------------------------------------------------- memory

; Lalloc(x0 the list it belongs to, x1 bytes) -> x0 zeroed
Lalloc:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    add x1, x1, #16
    mov x0, #1
    bl _calloc
    cbz x0, 9f
    ldr x9, [sp, #16]
    ldr x10, [x9]
    str x10, [x0]
    str x0, [x9]
    add x0, x0, #16
    ldp x29, x30, [sp], #32
    ret
9:  brk #1
; Lkeep(x0 the list, x1 CT*) -> x0 the CT*, freed with the list
Lkeep:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    mov x1, #0
    bl Lalloc
    ldr x1, [sp, #16]
    stur x1, [x0, #-8]
    mov x0, x1
    ldp x29, x30, [sp], #32
    ret
; Ldrop(x0 the list)
Ldrop:
    ENTER
    ldr x19, [x0]
    str xzr, [x0]
1:  cbz x19, 9f
    ldr x0, [x19, #8]
    cbz x0, 2f
    bl _sb_comp_free
2:  mov x0, x19
    ldr x19, [x19]
    bl _free
    b 1b
9:  LEAVE

FN _dlg_free
    cbz x0, 9f
    ENTER
    mov x19, x0
    add x0, x19, #DG_BLOCKS
    bl Ldrop
    add x0, x19, #DG_LBLOCKS
    bl Ldrop
    ldr x0, [x19, #DG_PARTS]
    bl _free
    ldr x0, [x19, #DG_OUT]
    bl _free
    mov x0, x19
    bl _free
    LEAVE
9:  ret

; ---------------------------------------------------------------- fields

; Lhead(w0 type) -> x0 bytes between the type byte and NV_PTR. Leaf
Lhead:
    mov w9, w0
    mov x0, #0
    mov x10, #2
    cmp w9, #TAG_STRING
    csel x0, x10, x0, eq
    mov x10, #5
    cmp w9, #TAG_LIST
    csel x0, x10, x0, eq
    mov x10, #4
    cmp w9, #7
    ccmp w9, #11, #4, ne
    ccmp w9, #12, #4, ne
    csel x0, x10, x0, eq
    ret

; Lown(x0 DG*, x1 const NV*, x2 NV *out): a copy that belongs to the dialog
Lown:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr w0, [x20, #NV_TYPE]
    bl Lhead
    mov x22, x0
    ldp x23, x24, [x20, #NV_PTR]
    sub x23, x23, x22
    sub x24, x24, x23               ; bytes
    add x0, x19, #DG_BLOCKS
    add x1, x24, #1
    bl Lalloc
    mov x25, x0
    mov x1, x23
    mov x2, x24
    bl _memcpy
    ldp q0, q1, [x20]
    ldr q2, [x20, #32]
    stp q0, q1, [x21]
    str q2, [x21, #32]
    add x9, x25, x22
    add x10, x25, x24
    stp x9, x10, [x21, #NV_PTR]
    str wzr, [x21, #NV_KEYLEN]
    str xzr, [x21, #NV_KEY]
    LEAVE

; Lcomp(x0 DG*, x1 const NV*) -> CT*: a text; an empty one when it is no component
Lcomp:
    ENTER
    mov x19, x0
    mov x0, x1
    bl _name_comp
    cbnz x0, 1f
    CSTR x0, ""
    bl _sb_literal
1:  mov x1, x0
    add x0, x19, #DG_BLOCKS
    bl Lkeep
    LEAVE
; Lcompf(x0 DG*, x1 const NV *compound, x2 key) -> CT*, or 0 when it is not there
Lcompf:
    ENTER NV_SIZE
    mov x19, x0
    mov x0, sp
    bl _nbtr_get
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl Lcomp
    LEAVE
9:  mov x0, #0
    LEAVE
; Lstr(x0 DG*, x1 const NV*) -> cstr, or 0 when it is no string
Lstr:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.ne 9f
    ldr w21, [x20, #NV_COUNT]
    add x21, x21, #1
    add x0, x19, #DG_BLOCKS
    mov x1, x21
    bl Lalloc
    mov x22, x0
    mov x0, x20
    mov x1, x22
    mov x2, x21
    bl _nbtr_str
    mov x0, x22
    LEAVE
9:  mov x0, #0
    LEAVE
; Lstrf(x0 DG*, x1 const NV *compound, x2 key) -> cstr or 0
Lstrf:
    ENTER NV_SIZE
    mov x19, x0
    mov x0, sp
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 9f
    mov x0, x19
    mov x1, sp
    bl Lstr
    LEAVE
9:  mov x0, #0
    LEAVE
; Lnum(x0 const NV *compound, x1 key) -> w0 1 when a number is there, d0
Lnum:
    ENTER NV_SIZE
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #5
    b.hi 9f
    mov x0, sp
    bl _nbtr_num
    mov w0, #1
    LEAVE
9:  movi d0, #0
    mov w0, #0
    LEAVE
; Lint(x0 const NV *compound, x1 key, w2 when it is not there) -> w0
Lint:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w2, [sp, #16]
    bl Lnum
    ldr w9, [sp, #16]
    fcvtzs w10, d0
    cmp w0, #0
    csel w0, w9, w10, eq
    ldp x29, x30, [sp], #32
    ret
; Lsize: the same for a width or a height, which stays within 2^20
Lsize:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lint
    mov w9, #0x100000
    cmp w0, w9
    csel w0, w0, w9, le
    neg w9, w9
    cmp w0, w9
    csel w0, w0, w9, ge
    ldp x29, x30, [sp], #16
    ret
; Lbool(x0 const NV *compound, x1 key, w2 when it is not there) -> w0 0 or 1
Lbool:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w2, [sp, #16]
    bl Lnum
    ldr w9, [sp, #16]
    fcmp d0, #0.0
    cset w10, ne
    cmp w0, #0
    csel w0, w9, w10, eq
    ldp x29, x30, [sp], #32
    ret
; Lkind(x0 const NV *compound, x1 key, x2 names, w3 1 = "minecraft:" may stand in front) -> w0 which one, or -1
Lkind:
    ENTER NV_SIZE + 64
    mov x19, x2
    mov w21, w3
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 9f
    mov x0, sp
    add x1, sp, #NV_SIZE
    mov x2, #64
    bl _nbtr_str
    tbnz x0, #63, 9f
    add x20, sp, #NV_SIZE
    cbz w21, 1f
    mov x0, x20
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 1f
    add x20, x20, #10
1:  mov w21, #0
2:  ldr x1, [x19, w21, uxtw #3]
    cbz x1, 9f
    mov x0, x20
    bl _strcmp
    cbz w0, 3f
    add w21, w21, #1
    b 2b
3:  mov w0, w21
    LEAVE
9:  mov w0, #-1
    LEAVE

; ---------------------------------------------------------------- reading

FN _dlg_parse_tag
    ENTER RB_SIZE + NV_SIZE
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nb_init
    mov x0, sp
    add x1, sp, #RB_SIZE
    bl _nb_nbt_trusted
    cbz w0, 9f
    add x0, sp, #RB_SIZE
    bl _dlg_parse
9:  LEAVE

FN _dlg_parse
    ENTER NV_SIZE + NI_SIZE
    mov x20, x0
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 98f
    mov x0, #1
    mov x1, #DG_SIZE
    bl _calloc
    cbz x0, 98f
    mov x19, x0
    mov x1, x20
    add x2, x19, #DG_ROOT
    bl Lown
    add x20, x19, #DG_ROOT
    mov x0, x20
    CSTR x1, "type"
    ADR x2, Lkinds
    mov w3, #1
    bl Lkind
    tbnz w0, #31, 9f
    str w0, [x19, #DG_KIND]
    mov x0, x19
    mov x1, x20
    CSTR x2, "title"
    bl Lcompf
    cbz x0, 9f
    str x0, [x19, #DG_TITLE]
    mov x0, x19
    mov x1, x20
    CSTR x2, "external_title"
    bl Lcompf
    str x0, [x19, #DG_EXT]
    mov x0, x20
    CSTR x1, "can_close_with_escape"
    mov w2, #1
    bl Lbool
    str w0, [x19, #DG_ESC]
    mov x0, x20
    CSTR x1, "pause"
    mov w2, #1
    bl Lbool
    str w0, [x19, #DG_PAUSE]
    mov x0, x20
    CSTR x1, "after_action"
    ADR x2, Lafters
    mov w3, #0
    bl Lkind
    bic w0, w0, w0, asr #31         ; anything else is close
    str w0, [x19, #DG_AFTER]
    mov x0, x20
    CSTR x1, "columns"
    mov w2, #2
    bl Lint
    str w0, [x19, #DG_COLS]
    mov x0, x20
    CSTR x1, "button_width"
    mov w2, #150
    bl Lsize
    str w0, [x19, #DG_BWIDTH]
    ldr w9, [x19, #DG_KIND]
    cmp w9, #DGK_MULTI
    b.lo 1f
    ldr w10, [x19, #DG_COLS]
    cmp w10, #0
    b.le 9f
1:  mov x0, x19
    bl Lbuttons
    cbz w0, 9f
    ; the body: one piece or a list
    mov x0, sp
    mov x1, x20
    CSTR x2, "body"
    bl _nbtr_get
    cbz w0, 3f
    mov w21, #1
    cmp w0, #TAG_LIST
    b.ne 2f
    ldr w21, [sp, #NV_COUNT]
2:  str w21, [x19, #DG_NBODY]
    add x0, x19, #DG_BLOCKS
    mov w9, #DY_SIZE
    umull x1, w21, w9
    bl Lalloc
    str x0, [x19, #DG_BODY]
    mov x22, x0
    ldr w9, [sp, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.eq 21f
    mov x0, x19
    mov x1, sp
    mov x2, x22
    bl Lbody
    cbz w0, 9f
    b 3f
21: add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_iter
22: cbz w21, 3f
    sub w21, w21, #1
    add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    mov x2, x22
    bl Lbody
    cbz w0, 9f
    add x22, x22, #DY_SIZE
    b 22b
3:  mov x0, sp
    mov x1, x20
    CSTR x2, "inputs"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 5f
    ldr w21, [sp, #NV_COUNT]
    str w21, [x19, #DG_NIN]
    add x0, x19, #DG_BLOCKS
    mov w9, #DI_SIZE
    umull x1, w21, w9
    bl Lalloc
    str x0, [x19, #DG_IN]
    mov x22, x0
    add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_iter
4:  cbz w21, 5f
    sub w21, w21, #1
    add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    mov x2, x22
    bl Linput
    cbz w0, 9f
    add x22, x22, #DI_SIZE
    b 4b
5:  mov x0, x19
    LEAVE
9:  mov x0, x19
    bl _dlg_free
98: mov x0, #0
    LEAVE

; Lbuttons(x0 DG*) -> w0 1: DG_BTN of its kind
Lbuttons:
    ENTER NV_SIZE + NI_SIZE
    mov x19, x0
    add x20, x19, #DG_ROOT
    ldr w21, [x19, #DG_KIND]
    mov w22, #0                     ; listed
    cmp w21, #DGK_LIST
    b.eq 1f
    cmp w21, #DGK_MULTI
    b.ne 2f
    mov x0, sp
    mov x1, x20
    CSTR x2, "actions"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    ldr w22, [sp, #NV_COUNT]
    cbz w22, 9f
    b 2f
1:  add x0, x19, #DG_LIST
    mov x1, x20
    CSTR x2, "dialogs"
    bl _nbtr_get
    cbz w0, 9f
2:  str w22, [x19, #DG_NLIST]
    add x0, x19, #DG_BLOCKS
    add w9, w22, #2
    mov w10, #DB_SIZE
    umull x1, w9, w10
    bl Lalloc
    str x0, [x19, #DG_BTN]
    mov x23, x0
    cbz w21, 5f
    cmp w21, #DGK_CONFIRM
    b.eq 7f
    cbz w22, 4f
    add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_iter
    mov w24, w22
3:  add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    mov x2, x23
    bl Lbutton
    cbz w0, 9f
    add x23, x23, #DB_SIZE
    subs w24, w24, #1
    b.ne 3b
4:  ; the footer's: none when it is not there or cannot be read
    mov x0, x19
    CSTR x1, "exit_action"
    mov x2, x23
    bl Lbuttonf
    add w22, w22, w0
    b 8f
5:  mov x0, sp                      ; a notice: "OK" when it names none
    mov x1, x20
    CSTR x2, "action"
    bl _nbtr_get
    cbz w0, 6f
    mov w22, #1
    mov x0, x19
    mov x1, sp
    mov x2, x23
    bl Lbutton
    cbz w0, 9f
    b 8f
6:  CSTR x0, "gui.ok"
    bl _gui_tr
    bl _sb_literal
    mov x1, x0
    add x0, x19, #DG_BLOCKS
    bl Lkeep
    str x0, [x23, #DB_LABEL]
    mov w9, #150
    str w9, [x23, #DB_WIDTH]
    mov w22, #1
    b 8f
7:  mov x0, x19
    CSTR x1, "yes"
    mov x2, x23
    bl Lbuttonf
    cbz w0, 9f
    mov x0, x19
    CSTR x1, "no"
    add x2, x23, #DB_SIZE
    bl Lbuttonf
    cbz w0, 9f
    mov w22, #2
8:  str w22, [x19, #DG_NBTN]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Lbuttonf(x0 DG*, x1 key, x2 DB *out) -> w0 1: the button of a field of the dialog
Lbuttonf:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x2
    mov x2, x1
    add x1, x19, #DG_ROOT
    mov x0, sp
    bl _nbtr_get
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    mov x2, x20
    bl Lbutton
9:  LEAVE

; Lbutton(x0 DG*, x1 const NV*, x2 DB *out) -> w0 1, or 0 when it has no label
Lbutton:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    CSTR x2, "label"
    bl Lcompf
    str x0, [x21, #DB_LABEL]
    cbz x0, 9f
    mov x0, x19
    mov x1, x20
    CSTR x2, "tooltip"
    bl Lcompf
    str x0, [x21, #DB_TIP]
    mov x0, x20
    CSTR x1, "width"
    mov w2, #150
    bl Lsize
    str w0, [x21, #DB_WIDTH]
    mov x0, sp
    mov x1, x20
    CSTR x2, "action"
    bl _nbtr_get
    cbz w0, 8f
    mov x0, x19
    mov x1, sp
    mov x2, x21
    bl Laction
    str w0, [x21, #DB_ACT]          ; one that cannot be read does nothing
8:  mov w0, #1
9:  LEAVE

; Laction(x0 DG*, x1 const NV*, x2 DB *out) -> w0 LKC_*, DBA_* or 0
Laction:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x20
    CSTR x1, "type"
    ADR x2, Lactions
    mov w3, #1
    bl Lkind
    adds w22, w0, #1
    b.eq 9f
    ADR x9, Lacttext
    add x9, x9, w22, uxtw #3
    ldur x2, [x9, #-8]
    cbz x2, 1f
    mov x0, x19
    mov x1, x20
    bl Lstrf
    cbz x0, 9f
    str x0, [x21, #DB_TEXT]
1:  ADR x9, Lacttag
    add x9, x9, w22, uxtw #3
    ldur x2, [x9, #-8]
    cbz x2, 2f
    add x0, x21, #DB_NV             ; into the dialog's own copy
    mov x1, x20
    bl _nbtr_get
    cbnz w0, 2f
    cmp w22, #LKC_DIALOG
    b.eq 9f
2:  cmp w22, #LKC_URL
    b.ne 3f
    ldr x0, [x21, #DB_TEXT]
    CSTR x1, "http://"
    mov x2, #7
    bl _strncasecmp
    cbz w0, 8f
    ldr x0, [x21, #DB_TEXT]
    CSTR x1, "https://"
    mov x2, #8
    bl _strncasecmp
    cbnz w0, 9f
3:  cmp w22, #LKC_PAGE
    b.ne 8f
    mov x0, x20
    CSTR x1, "page"
    mov w2, #1
    bl Lint
    mov w23, w0
    add x0, x19, #DG_BLOCKS
    mov x1, #16
    bl Lalloc
    str x0, [x21, #DB_TEXT]
    sxtw x9, w23
    str x9, [sp]
    mov x1, #16
    CSTR x2, "%ld"
    bl _snprintf
8:  mov w0, w22
    LEAVE
9:  mov w0, #0
    LEAVE

; Lwords(x0 DG*, x1 const NV*, x2 DY *out): a message: the full form or just its contents
Lwords:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w9, #200
    str w9, [x21, #DY_TWIDTH]
    CSTR x2, "contents"
    bl Lcompf
    cbnz x0, 1f
    mov x0, x19
    mov x1, x20
    bl Lcomp
    str x0, [x21, #DY_TEXT]
    LEAVE
1:  str x0, [x21, #DY_TEXT]
    mov x0, x20
    CSTR x1, "width"
    mov w2, #200
    bl Lsize
    str w0, [x21, #DY_TWIDTH]
    LEAVE

; Lbody(x0 DG*, x1 const NV*, x2 DY *out) -> w0 1
Lbody:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x20
    CSTR x1, "type"
    ADR x2, Lbodies
    mov w3, #1
    bl Lkind
    tbnz w0, #31, 9f
    cbnz w0, 1f
    mov x0, x19
    mov x1, x20
    mov x2, x21
    bl Lwords
    b 8f
1:  mov w9, #4
    str w9, [x21, #DY_FLAGS]
    mov x0, sp
    mov x1, x20
    CSTR x2, "item"
    bl _nbtr_get
    cbz w0, 9f
    add x0, x19, #DG_BLOCKS
    mov x1, #SK_SIZE
    bl Lalloc
    str x0, [x21, #DY_ITEM]
    mov x1, sp
    bl _item_nbt_read
    mov x0, sp
    mov x1, x20
    CSTR x2, "description"
    bl _nbtr_get
    cbz w0, 2f
    mov x0, x19
    mov x1, sp
    mov x2, x21
    bl Lwords
2:  mov x0, x20
    CSTR x1, "show_decorations"
    mov w2, #1
    bl Lbool
    mov w22, w0
    mov x0, x20
    CSTR x1, "show_tooltip"
    mov w2, #1
    bl Lbool
    orr w22, w22, w0, lsl #1
    orr w22, w22, #4
    str w22, [x21, #DY_FLAGS]
    mov x0, x20
    CSTR x1, "width"
    mov w2, #16
    bl Lsize
    str w0, [x21, #DY_W]
    mov x0, x20
    CSTR x1, "height"
    mov w2, #16
    bl Lsize
    str w0, [x21, #DY_H]
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Linput(x0 DG*, x1 const NV*, x2 DI *out) -> w0 1
Linput:
    ENTER 2*NV_SIZE + NI_SIZE
    .set IN_LIST, NV_SIZE
    .set IN_NI, 2*NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    CSTR x2, "key"
    bl Lstrf
    str x0, [x21, #DI_KEY]
    cbz x0, 9f
    mov x0, x20
    CSTR x1, "type"
    ADR x2, Lcontrols
    mov w3, #1
    bl Lkind
    tbnz w0, #31, 9f
    str w0, [x21, #DI_KIND]
    mov w22, w0
    mov x0, x19
    mov x1, x20
    CSTR x2, "label"
    bl Lcompf
    str x0, [x21, #DI_LABEL]
    cbz x0, 9f
    mov x0, x20
    CSTR x1, "width"
    mov w2, #200
    bl Lsize
    str w0, [x21, #DI_WIDTH]
    mov x0, x20
    CSTR x1, "label_visible"
    mov w2, #1
    bl Lbool
    str w0, [x21, #DI_SHOWN]
    cmp w22, #DIK_BOOL
    b.lo 1f
    b.eq 3f
    cmp w22, #DIK_OPTION
    b.eq 4f
    b 7f

1:  ; text
    mov x0, x19
    mov x1, x20
    CSTR x2, "initial"
    bl Lstrf
    CSTR x9, ""
    cmp x0, #0
    csel x23, x9, x0, eq
    mov x0, x20
    CSTR x1, "max_length"
    mov w2, #32
    bl Lint
    bic w24, w0, w0, asr #31
    mov w9, #0                      ; UTF-16 units
    mov w11, #0                     ; characters
    mov x10, x23
11: ldrb w12, [x10], #1
    cbz w12, 12f
    and w13, w12, #0xc0
    cmp w13, #0x80
    b.eq 11b
    add w11, w11, #1
    add w9, w9, #1
    cmp w12, #0xf0
    cinc w9, w9, hs
    b 11b
12: cmp w9, w24
    b.hi 9f
    mov w9, #MAXTEXT
    cmp w24, w9
    csel w24, w24, w9, ls
    cmp w24, w11
    csel w24, w24, w11, hs
    cmp w24, #1
    csinc w24, w24, wzr, hi
    str w24, [x21, #DI_MAX]
    add x0, x19, #DG_BLOCKS
    lsl x1, x24, #2
    add x1, x1, #1
    bl Lalloc
    str x0, [x21, #DI_TEXT]
    mov x1, x23
    bl _strcpy
    mov w9, #20
    str w9, [x21, #DI_HEIGHT]
    mov w9, #-1
    str w9, [x21, #DI_LINES]
    mov x0, sp
    mov x1, x20
    CSTR x2, "multiline"
    bl _nbtr_get
    cbz w0, 8f
    mov w9, #1
    str w9, [x21, #DI_MULTI]
    mov x0, sp
    CSTR x1, "max_lines"
    mov w2, #-1
    bl Lint
    str w0, [x21, #DI_LINES]
    ; 9 a line and 8 around them, at most 512, unless it says how high
    cmp w0, #0
    mov w9, #4
    csel w0, w9, w0, lt
    mov w9, #56
    cmp w0, w9
    csel w0, w0, w9, lo
    add w0, w0, w0, lsl #3
    add w23, w0, #8
    mov x0, sp
    CSTR x1, "height"
    mov w2, w23
    bl Lsize
    str w0, [x21, #DI_HEIGHT]
    b 8f

3:  ; boolean
    mov x0, x20
    CSTR x1, "initial"
    mov w2, #0
    bl Lbool
    str w0, [x21, #DI_VAL]
    mov x0, x19
    mov x1, x20
    CSTR x2, "on_true"
    bl Lstrf
    CSTR x9, "true"
    cmp x0, #0
    csel x0, x9, x0, eq
    str x0, [x21, #DI_ON]
    mov x0, x19
    mov x1, x20
    CSTR x2, "on_false"
    bl Lstrf
    CSTR x9, "false"
    cmp x0, #0
    csel x0, x9, x0, eq
    str x0, [x21, #DI_OFF]
    b 8f

4:  ; one of several: at least one, and at most one that is the first choice
    add x0, sp, #IN_LIST
    mov x1, x20
    CSTR x2, "options"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    ldr w23, [sp, #IN_LIST + NV_COUNT]
    cbz w23, 9f
    str w23, [x21, #DI_NOPT]
    add x0, x19, #DG_BLOCKS
    lsl x1, x23, #4
    bl Lalloc
    str x0, [x21, #DI_OPTS]
    mov x24, x0
    add x0, sp, #IN_NI
    add x1, sp, #IN_LIST
    bl _nbtr_iter
    mov w25, #0
    mov w26, #0                     ; first choices
5:  add x0, sp, #IN_NI
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_STRING
    b.ne 51f
    mov x0, x19
    mov x1, sp
    bl Lstr
    str x0, [x24, #DO_ID]
    b 52f
51: mov x0, x19
    mov x1, sp
    ADR x2, Lk_id
    bl Lstrf
    str x0, [x24, #DO_ID]
    cbz x0, 9f
    mov x0, x19
    mov x1, sp
    CSTR x2, "display"
    bl Lcompf
    str x0, [x24, #DO_NAME]
    mov x0, sp
    CSTR x1, "initial"
    mov w2, #0
    bl Lbool
    cbz w0, 52f
    str w25, [x21, #DI_VAL]
    add w26, w26, #1
52: add x24, x24, #DO_SIZE
    add w25, w25, #1
    cmp w25, w23
    b.ne 5b
    cmp w26, #1
    b.hi 9f
    b 8f

7:  ; a number
    mov x0, x19
    mov x1, x20
    CSTR x2, "label_format"
    bl Lstrf
    CSTR x9, "options.generic_value"
    cmp x0, #0
    csel x0, x9, x0, eq
    str x0, [x21, #DI_ON]
    mov x0, x20
    CSTR x1, "start"
    bl Lnum
    cbz w0, 9f
    fcvt s8, d0
    str s8, [x21, #DI_START]
    mov x0, x20
    CSTR x1, "end"
    bl Lnum
    cbz w0, 9f
    fcvt s9, d0
    str s9, [x21, #DI_END]
    mov x0, x20
    CSTR x1, "step"
    bl Lnum
    str w0, [x21, #DI_HASSTEP]
    fcvt s0, d0
    str s0, [x21, #DI_STEP]
    mov x0, x20
    CSTR x1, "initial"
    bl Lnum
    fcvt s0, d0
    fadd s1, s8, s9
    fmov s2, #0.5
    fmul s1, s1, s2
    cmp w0, #0
    fcsel s0, s1, s0, eq
    str s0, [x21, #DI_FIRST]
    fmov s1, s8
    fmov s2, s9
    bl Lslider
    str s0, [x21, #DI_VAL]
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- lists of dialogs

FN _dlg_resolve
    ENTER 2*NV_SIZE + NI_SIZE + 16
    .set RS_NV, 0
    .set RS_LIST, NV_SIZE
    .set RS_NI, 2*NV_SIZE
    .set RS_N, 2*NV_SIZE + NI_SIZE
    mov x19, x0
    ldr w9, [x19, #DG_KIND]
    cmp w9, #DGK_LINKS
    b.eq 8f
    cmp w9, #DGK_LIST
    b.ne 9f
    ADR x0, Lk_reg
    bl _net_reg
    mov x20, x0
    add x21, x19, #DG_LIST
    ldr w9, [x21, #NV_TYPE]
    mov w22, #1                     ; how many there may be
    mov x23, #0                     ; the entries of a tag
    cmp w9, #TAG_LIST
    b.eq 1f
    cmp w9, #TAG_STRING
    b.ne 2f
    mov x0, x19
    mov x1, x21
    bl Lstr
    ldrb w9, [x0], #1
    cmp w9, #'#'
    b.ne 2f
    mov x1, x0
    ADR x0, Lk_reg
    add x2, sp, #RS_N
    str wzr, [x2]
    bl _net_tag
    mov x23, x0
    ldr w22, [sp, #RS_N]
    cbz x23, 9f
    b 2f
1:  ldr w22, [x21, #NV_COUNT]
    add x0, sp, #RS_NI
    mov x1, x21
    bl _nbtr_iter
2:  add x0, x19, #DG_BLOCKS
    add w9, w22, #1
    mov w10, #DB_SIZE
    umull x1, w9, w10
    bl Lalloc
    mov x24, x0
    mov x25, x0                     ; the next button
    mov w26, #0
3:  cmp w26, w22
    b.hs 7f
    cbz x23, 4f
    ldr w1, [x23, w26, uxtw #2]
    mov x0, x20
    add x2, sp, #RS_NV
    bl _dlg_at
    b 5f
4:  ldr w9, [x21, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.eq 41f
    ldp q0, q1, [x21]
    ldr q2, [x21, #32]
    stp q0, q1, [sp, #RS_NV]
    str q2, [sp, #RS_NV + 32]
    b 42f
41: add x0, sp, #RS_NI
    add x1, sp, #RS_NV
    bl _nbtr_next
    cbz w0, 7f
42: ldr w9, [sp, #RS_NV + NV_TYPE]
    mov w1, #1
    cmp w9, #TAG_STRING
    b.ne 5f
    mov x0, x19
    add x1, sp, #RS_NV
    bl Lstr
    mov x1, x0
    mov x0, x20
    add x2, sp, #RS_NV
    bl _dlg_entry
    mov w1, w0
5:  add w26, w26, #1
    cbz w1, 3b
    mov x0, x19
    add x1, sp, #RS_NV
    mov x2, x25
    bl Lentry
    cbz w0, 3b
    add x25, x25, #DB_SIZE
    b 3b
7:  ; then the footer's
    sub x9, x25, x24
    mov x10, #DB_SIZE
    udiv x9, x9, x10
    ldp w10, w11, [x19, #DG_NLIST]
    ldr x12, [x19, #DG_BTN]
    stp x24, xzr, [x19, #DG_BTN]
    str w9, [x19, #DG_NLIST]
    subs w11, w11, w10
    add w9, w9, w11
    str w9, [x19, #DG_NBTN]
    b.eq 9f
    mov w13, #DB_SIZE
    umaddl x1, w10, w13, x12
    mov x0, x25
    mov x2, #DB_SIZE
    bl _memcpy
9:  LEAVE
8:  LDV w22, dl_nlink               ; the server's links stand where another list has its dialogs
    cbz w22, 9b
    mov w9, #DGK_LIST
    str w9, [x19, #DG_KIND]
    add x0, x19, #DG_BLOCKS
    add w9, w22, #1
    mov w10, #DB_SIZE
    umull x1, w9, w10
    bl Lalloc
    mov x24, x0
    mov x25, x0
    add x0, sp, #RS_NI
    LDV x1, dl_links
    LDV x2, dl_linklen
    bl _nb_init
81: mov x0, x19
    add x1, sp, #RS_NI
    mov x2, x25
    bl Llink
    cmp w0, #1
    b.lt 7b                         ; cannot be read: it and what follows are not there
    b.gt 82f
    add x25, x25, #DB_SIZE
82: subs w22, w22, #1
    b.ne 81b
    b 7b

; Llink(x0 DG*, x1 RB*, x2 DB*) -> w0 1 a button, 2 not a link that may be opened, 0 cannot be read.
; server_links.rs link_label, valid_untrusted_uri
Llink:
    ENTER NV_SIZE + 64 + 16
    .set LL_KEY, NV_SIZE
    .set LL_LEN, NV_SIZE + 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x20
    bl _nb_bool
    cbz w0, 1f
    mov x0, x20
    bl _nb_varint
    cmp w0, #10
    csel w0, w0, wzr, lo            ; ByIdMap.ZERO
    ADR x9, Lknown
    ldr x9, [x9, w0, uxtw #3]
    str x9, [sp, #-16]!
    add x0, sp, #16 + LL_KEY
    mov x1, #64
    CSTR x2, "known_server_link.%s"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #LL_KEY
    bl _lang_get
    add x9, sp, #LL_KEY
    cmp x0, #0
    csel x0, x0, x9, ne
    bl _sb_literal
    mov x1, x0
    add x0, x19, #DG_BLOCKS
    bl Lkeep
    b 2f
1:  mov x0, x20
    mov x1, sp
    bl _nb_nbt_trusted
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl Lcomp
2:  mov x22, x0
    mov x0, x20
    mov w1, #32767
    add x2, sp, #LL_LEN
    bl _nb_str
    ldr x9, [x20, #RB_ERR]
    cbnz x9, 9f
    cbz x0, 9f
    mov x23, x0
    ldr x24, [sp, #LL_LEN]
    mov x1, x24
    bl Lmayopen
    cbz w0, 8f
    add x0, x19, #DG_BLOCKS
    add x1, x24, #1
    bl Lalloc
    mov x25, x0
    mov x1, x23
    mov x2, x24
    bl _memcpy
    strb wzr, [x25, x24]
    stp x22, xzr, [x21, #DB_LABEL]
    ldr w9, [x19, #DG_BWIDTH]
    mov w10, #LKC_URL
    stp w9, w10, [x21, #DB_WIDTH]
    str x25, [x21, #DB_TEXT]
    mov w0, #1
    LEAVE
8:  mov w0, #2
    LEAVE
9:  mov w0, #0
    LEAVE
; Lmayopen(x0 text, x1 length) -> w0 1: http or https, without a space or a control character. Leaf
Lmayopen:
    cmp x1, #5
    b.lo 9f
    ldr w9, [x0]                    ; "http", in any case
    orr w9, w9, #0x20202020
    MOV32 w10, 0x70747468
    cmp w9, w10
    b.ne 9f
    ldrb w9, [x0, #4]
    cmp w9, #':'
    b.eq 1f
    orr w9, w9, #0x20
    cmp w9, #'s'
    b.ne 9f
    cmp x1, #6
    b.lo 9f
    ldrb w9, [x0, #5]
    cmp w9, #':'
    b.ne 9f
1:  ldrb w9, [x0], #1
    cmp w9, #' '
    b.ls 9f
    cmp w9, #127
    b.eq 9f
    cmp w9, #0xc2                   ; U+0080 to U+009F
    b.ne 2f
    cmp x1, #1
    b.ls 2f
    ldrb w10, [x0]
    cmp w10, #0xa0
    b.lo 9f
2:  subs x1, x1, #1
    b.ne 1b
    mov w0, #1
    ret
9:  mov w0, #0
    ret
; ServerLinks.KnownLinkType
NAMES Lknown, report_bug, community_guidelines, support, status, feedback, community, website, forums, news, announcements
.text
.zerofill __DATA,__bss,dl_links,8,3
.zerofill __DATA,__bss,dl_linklen,8,3
.zerofill __DATA,__bss,dl_nlink,4,2     ; as many as the server says
.zerofill __DATA,__bss,dl_nopen,4,2     ; of them, may be opened
; _dlg_links(w0 how many, const u8 *entries, x2 length): the links of ClientboundServerLinksPacket, copied; 0 forgets them
FN _dlg_links
    ENTER RB_SIZE + DB_SIZE
    mov w19, w0
    mov x20, x1
    mov x21, x2
    ADR x22, dl_links
    ldr x0, [x22]
    str xzr, [x22]
    STV wzr, dl_nlink
    STV wzr, dl_nopen
    bl _free
    cbz w19, 9f
    cbz x21, 9f
    mov x0, x21
    bl _malloc
    cbz x0, 9f
    str x0, [x22]
    mov x1, x20
    mov x2, x21
    bl _memcpy
    STV x21, dl_linklen
    STV w19, dl_nlink
    mov x0, #1                      ; which of them count, with a dialog that is not kept
    mov x1, #DG_SIZE
    bl _calloc
    cbz x0, 9f
    mov x23, x0
    mov x0, sp
    ldr x1, [x22]
    mov x2, x21
    bl _nb_init
    mov w24, #0
1:  mov x0, x23
    mov x1, sp
    add x2, sp, #RB_SIZE
    bl Llink
    cbz w0, 2f
    cmp w0, #1
    cinc w24, w24, eq
    subs w19, w19, #1
    b.ne 1b
2:  STV w24, dl_nopen
    mov x0, x23
    bl _dlg_free
9:  LEAVE
; _dlg_label(const NV *dialog, out, x2 cap) -> w0 1: CommonDialogData.computeExternalTitle, with codes; 0 = it cannot be read
FN _dlg_label
    ENTER
    mov x20, x0
    mov x21, x1
    mov x22, x2
    bl _dlg_parse
    cbz x0, 9f
    mov x19, x0
    mov x1, x20
    CSTR x2, "external_title"
    bl Lcompf
    cbnz x0, 1f
    ldr x0, [x19, #DG_TITLE]
1:  ldr x1, [x0, #CT_TEXT]
    mov x0, x21
    mov x2, x22
    bl _strlcpy
    mov x0, x19
    bl _dlg_free
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
; _dlg_nlinks() -> w0 how many links the server has that may be opened
FN _dlg_nlinks
    LDV w0, dl_nopen
    ret

; KN: a dialog of the game's own data, read from the jar once and kept
.set KN_NEXT, 0
.set KN_ID, 8                       ; cstr as the server names it
.set KN_TAG, 16                     ; NW: the type and what it holds
.set KN_SIZE, KN_TAG + NW_SIZE
.zerofill __DATA,__bss,dl_known,8,3
; _dlg_at(const RG* or 0, w1 id, NV *out) -> x0 its name, 0 past the end; w1 1 = out holds the dialog. A server leaves out
; what the game's own data pack has too: known_packs.rs fill_known_entries
FN _dlg_at
    ENTER
    mov x20, x2
    bl _net_reg_entry
    mov x19, x0
    cbz x0, 9f
    cbnz w1, 9f
    mov x1, x20
    bl _dlg_own
    mov w1, w0
    mov x0, x19
9:  LEAVE
; _dlg_own(cstr id, NV *out) -> w0 1: a dialog of the game's own data
FN _dlg_own
    ENTER 512
    mov x19, x0
    mov x20, x1
    ADR x21, dl_known
1:  ldr x21, [x21, #KN_NEXT]
    cbz x21, 2f
    ldr x0, [x21, #KN_ID]
    mov x1, x19
    bl _strcmp
    cbnz w0, 1b
    b 7f
2:  mov x10, x19                    ; data/<namespace>/dialog/<path>.json
    mov w11, #0                     ; bytes of the namespace, 0 = there is none
3:  ldrb w9, [x10], #1
    cbz w9, 4f
    cmp w9, #':'
    b.ne 31f
    cbnz w11, 8f
    sub x11, x10, x19
    sub x11, x11, #1
    cbz x11, 8f
    b 3b
31: sub w12, w9, #'a'
    cmp w12, #26
    b.lo 3b
    sub w12, w9, #'0'
    cmp w12, #10
    b.lo 3b
    cmp w9, #'_'
    b.eq 3b
    sub w12, w9, #'-'               ; - . /
    cmp w12, #3
    b.lo 3b
    b 8f
4:  sub x9, x10, x19
    cmp x9, #400
    b.hs 8f
    mov x22, x19                    ; the path
    CSTR x12, "minecraft"
    mov x13, #9
    cbz x11, 5f
    add x22, x19, x11
    add x22, x22, #1
    mov x12, x19
    mov x13, x11
5:  sub sp, sp, #32
    stp x13, x12, [sp]
    str x22, [sp, #16]
    add x0, sp, #32
    mov x1, #512
    CSTR x2, "data/%.*s/dialog/%s.json"
    bl _snprintf
    add sp, sp, #32
    mov x0, sp
    add x1, sp, #504
    bl _assets_read_jar
    cbz x0, 8f
    mov x22, x0
    mov x0, #1
    mov x1, #KN_SIZE
    bl _calloc
    cbz x0, 8f
    mov x21, x0
    add x0, x21, #KN_TAG
    bl _nw_init
    add x0, x21, #KN_TAG
    mov x1, x22
    ldr x2, [sp, #504]
    bl _nb_json_nbt
    mov w23, w0
    mov x0, x22
    bl _free
    cbz w23, 6f
    str xzr, [x21, #KN_TAG+NW_LEN]  ; no JSON: it is not asked for again either
6:  mov x0, x19
    bl _strdup
    str x0, [x21, #KN_ID]
    ADR x9, dl_known
    ldr x10, [x9]
    str x10, [x21, #KN_NEXT]
    str x21, [x9]
7:  ldp x1, x2, [x21, #KN_TAG]
    cbz x2, 8f
    mov x0, sp
    bl _nb_init
    mov x0, sp
    mov x1, x20
    bl _nb_nbt_trusted
    cmp w0, #0
    cset w0, ne
    LEAVE
8:  mov w0, #0
    LEAVE
; _dlg_entry(const RG* or 0, cstr id, NV *out) -> w0 1: a dialog of the server's registry; without one, in a world of one's
; own, of the game's own data
FN _dlg_entry
    ENTER
    mov x19, x0
    mov x20, x2
    cbnz x0, 1f
    mov x0, x1
    mov x1, x2
    bl _dlg_own
    LEAVE
1:
    bl _net_reg_index
    tbnz w0, #31, 9f
    mov w1, w0
    mov x0, x19
    mov x2, x20
    bl _dlg_at
    mov w0, w1
    LEAVE
9:  mov w0, #0
    LEAVE

; Lentry(x0 DG*, x1 const NV *dialog, x2 DB *out) -> w0 1: the button that opens it
Lentry:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x20
    bl _dlg_parse
    cbz x0, 9f
    bl _dlg_free
    mov x0, x19
    mov x1, x20
    add x2, x21, #DB_NV
    bl Lown
    mov x0, x19
    add x1, x21, #DB_NV
    CSTR x2, "external_title"
    bl Lcompf
    cbnz x0, 1f
    mov x0, x19
    add x1, x21, #DB_NV
    CSTR x2, "title"
    bl Lcompf
1:  str x0, [x21, #DB_LABEL]
    ldr w9, [x19, #DG_BWIDTH]
    mov w10, #LKC_DIALOG
    stp w9, w10, [x21, #DB_WIDTH]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- values

; Lslider(s0 value, s1 start, s2 end) -> s0 its place. Leaf
Lslider:
    fcmp s1, s2
    b.eq 1f
    fsub s0, s0, s1
    fsub s2, s2, s1
    fdiv s0, s0, s2
    ret
1:  fmov s0, #0.5
    ret

FN _dlg_scaled
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp s1, s2, [x0, #DI_START]
    ldr s0, [x0, #DI_VAL]
    fsub s3, s2, s1
    fmul s3, s0, s3
    fadd s3, s1, s3                 ; in the range
    ldr w9, [x0, #DI_HASSTEP]
    cbz w9, 8f
    ldp s4, s5, [x0, #DI_FIRST]     ; and the step
    fsub s6, s3, s4
    fdiv s6, s6, s5
    fmov s7, #0.5
    fadd s6, s6, s7
    fcvtms w9, s6
    scvtf s6, w9
    fmul s6, s6, s5
    fadd s3, s4, s6
    fmov s0, s3
    bl Lslider                      ; leaves s3 and up alone
    fcmp s0, #0.0
    b.lt 1f
    b.vs 1f
    fmov s1, #1.0
    fcmp s0, s1
    b.ls 8f
1:  cmp w9, #0                      ; out of the range: one step less
    cset w10, gt
    csinv w10, w10, wzr, ge
    sub w9, w9, w10
    scvtf s6, w9
    fmul s6, s6, s5
    fadd s3, s4, s6
8:  fmov s0, s3
    ldp x29, x30, [sp], #16
    ret

FN _dlg_number
    fcvtzs w9, s0
    scvtf s1, w9
    fcmp s0, s1
    b.eq 1f
    b _num_ftoa
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    sxtw x9, w9
    str x9, [sp, #-16]!
    mov x1, #32
    CSTR x2, "%ld"
    bl _snprintf
    sxtw x0, w0
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret

FN _dlg_message
    ENTER 2*MAXTEXT + 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, sp
    ldr x9, [x19, #DI_LABEL]
    ldr x2, [x9, #CT_TEXT]
    bl Largument
    ldr w9, [x19, #DI_KIND]
    cmp w9, #DIK_OPTION
    b.ne 2f
    ldr w9, [x19, #DI_VAL]
    ldr x10, [x19, #DI_OPTS]
    add x10, x10, w9, uxtw #4
    ldp x2, x9, [x10]               ; its name, or else its id
    cbz x9, 1f
    ldr x2, [x9, #CT_TEXT]
1:  ldr w9, [x19, #DI_SHOWN]
    cbz w9, 3f
    add x0, sp, #MAXTEXT >> 12, lsl #12
    bl Largument
    CSTR x0, "options.generic_value"
    b 5f
2:  mov x0, x19
    bl _dlg_scaled
    add x0, sp, #MAXTEXT >> 12, lsl #12
    bl _dlg_number
    ldr x0, [x19, #DI_ON]
5:  bl _gui_trd
    mov x2, x0
    mov x9, sp
    add x10, sp, #MAXTEXT >> 12, lsl #12
    add x3, sp, #2*MAXTEXT >> 12, lsl #12
    stp x9, x10, [x3]
    mov x0, x20
    mov x1, x21
    mov w4, #2
    bl _gui_fmt
    LEAVE
3:  mov x0, x20
    mov x1, x2
    mov x2, x21
    bl _strlcpy
    LEAVE
; Largument(x0 out[MAXTEXT], x2 cstr): a text that ends its codes, so that what follows has none of them
Largument:
    ENTER
    mov x19, x0
    mov x20, x2
    mov x1, x20
    mov x2, #MAXTEXT - 8
    bl _strlcpy
    mov x0, x19
    CSTR x1, "\302\247"
    bl _strstr
    cbz x0, 9f
    mov x0, x19
    CSTR x1, "\302\247r"
    mov x2, #MAXTEXT
    bl _strlcat
9:  LEAVE

; ---------------------------------------------------------------- what a button does

FN _dlg_cancel
    ldr w9, [x0, #DG_KIND]
    ldr x10, [x0, #DG_BTN]
    ldp w11, w12, [x0, #DG_NLIST]
    cmp w9, #DGK_CONFIRM
    cset w9, eq                     ; "no"
    add w11, w11, w9
    mov w13, #DB_SIZE
    umaddl x10, w11, w13, x10
    cmp w12, w11
    csel x0, x10, xzr, hi
    ret

; Lcopy(x0 const NV*): as LX_TAG
Lcopy:
    ENTER
    mov x19, x0
    ldr w0, [x19, #NV_TYPE]
    cbz w0, 9f
    bl Lhead
    ldp x20, x21, [x19, #NV_PTR]
    sub x20, x20, x0
    sub x21, x21, x20
    add x0, x21, #1
    bl _malloc
    cbz x0, 9f
    ADR x9, _link_extra
    str x0, [x9, #LX_TAG]
    add w10, w21, #1
    str w10, [x9, #LX_TAGLEN]
    ldr w10, [x19, #NV_TYPE]
    strb w10, [x0], #1
    mov x1, x20
    mov x2, x21
    bl _memcpy
9:  LEAVE

FN _dlg_click
    ENTER NW_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    stp xzr, xzr, [x21]
    stp xzr, xzr, [x21, #16]
    ADR x22, _link_extra
    ldr x0, [x22, #LX_TAG]
    str xzr, [x22]
    str xzr, [x22, #LX_TAG]
    str wzr, [x22, #LX_TAGLEN]
    bl _free
    cbz x20, 9f
    ldr w23, [x20, #DB_ACT]
    cbz w23, 9f
    ldr x24, [x20, #DB_TEXT]
    cmp w23, #DBA_TEMPLATE
    b.eq 1f
    cmp w23, #DBA_ALL
    b.eq 2f
    add x0, x20, #DB_NV
    bl Lcopy
    b 8f
1:  mov x0, sp
    bl _nbtw_init
    mov x0, x19
    mov x1, x24
    mov x2, sp
    bl Lfill
    mov x0, sp
    CSTR x1, ""
    mov x2, #1
    bl _nbtw_raw
    ldr x0, [x19, #DG_OUT]
    bl _free
    ldr x24, [sp, #NW_BUF]          ; stays until the next one
    str x24, [x19, #DG_OUT]
    mov w23, #LKC_RUN
    b 8f
2:  mov x0, sp
    bl _nbtw_init
    mov x0, x19
    add x1, x20, #DB_NV
    mov x2, sp
    bl Lvalues
    ldp x25, x26, [sp, #NW_BUF]     ; type, an empty name, the payload
    sub x26, x26, #2
    mov x0, x26
    bl _malloc
    stp x0, x26, [x22, #LX_TAG]
    mov w9, #TAG_COMPOUND
    strb w9, [x0], #1
    add x1, x25, #3
    sub x2, x26, #1
    bl _memcpy
    mov x0, sp
    bl _nbtw_free
    mov w23, #LKC_CUSTOM
8:  str w23, [x21, #LK_CLICK]
    str x24, [x21, #LK_CTEXT]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Lvalues(x0 DG*, x1 const NV *additions, x2 NW*): a compound of them and of every input's value
Lvalues:
    ENTER NV_SIZE + NI_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x21
    CSTR x1, ""
    bl _nbtw_begin
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 3f
    add x0, sp, #NV_SIZE
    mov x1, x20
    bl _nbtr_iter
1:  add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    cbz w0, 3f
    mov x0, x19                     ; an input's value takes the place of an addition
    ldr x1, [sp, #NV_KEY]
    ldr w2, [sp, #NV_KEYLEN]
    mov w3, #0
    bl Lfind
    cbnz x0, 1b
    ldr x1, [sp, #NV_KEY]
    sub x1, x1, #3
    ldr x2, [sp, #NV_END]
    sub x2, x2, x1
    mov x0, x21
    bl _nbtw_raw
    b 1b
3:  ldr w22, [x19, #DG_NIN]
    ldr x23, [x19, #DG_IN]
    mov w24, #0
4:  cmp w24, w22
    b.hs 9f
    add w24, w24, #1
    ldr x0, [x23, #DI_KEY]          ; the last of the same name counts
    bl _strlen
    mov x2, x0
    mov x0, x19
    ldr x1, [x23, #DI_KEY]
    mov w3, w24
    bl Lfind
    cbnz x0, 8f
    ldr w9, [x23, #DI_KIND]
    ldr x2, [x23, #DI_TEXT]
    cmp w9, #DIK_BOOL
    b.lo 6f
    b.eq 5f
    cmp w9, #DIK_OPTION
    b.ne 7f
    ldr w9, [x23, #DI_VAL]
    ldr x10, [x23, #DI_OPTS]
    add x10, x10, w9, uxtw #4
    ldr x2, [x10, #DO_ID]
6:  mov x0, x21
    ldr x1, [x23, #DI_KEY]
    bl _nbtw_string
    b 8f
5:  mov x0, x21
    ldr x1, [x23, #DI_KEY]
    ldr w2, [x23, #DI_VAL]
    bl _nbtw_byte
    b 8f
7:  mov x0, x23
    bl _dlg_scaled
    mov x0, x21
    ldr x1, [x23, #DI_KEY]
    bl _nbtw_float
8:  add x23, x23, #DI_SIZE
    b 4b
9:  mov x0, x21
    bl _nbtw_end
    LEAVE

; Lfind(x0 DG*, x1 key, x2 its bytes, w3 from this input on) -> x0 DI* or 0
Lfind:
    ENTER
    mov x19, x1
    mov x20, x2
    mov w21, w3
    ldr w22, [x0, #DG_NIN]
    ldr x9, [x0, #DG_IN]
    mov w10, #DI_SIZE
    umaddl x23, w21, w10, x9
1:  cmp w21, w22
    b.hs 9f
    ldr x0, [x23, #DI_KEY]
    bl _strlen
    cmp x0, x20
    b.ne 2f
    ldr x0, [x23, #DI_KEY]
    mov x1, x19
    mov x2, x20
    bl _memcmp
    cbz w0, 3f
2:  add x23, x23, #DI_SIZE
    add w21, w21, #1
    b 1b
3:  mov x0, x23
    LEAVE
9:  mov x0, #0
    LEAVE

; Lfill(x0 DG*, x1 template, x2 NW*): each $(key) becomes its value, or nothing when no input has that key
Lfill:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
1:  mov x0, x20
    CSTR x1, "$("
    bl _strstr
    cbz x0, 9f
    mov x22, x0
    mov w1, #')'
    bl _strchr
    cbz x0, 9f
    mov x23, x0
    mov x0, x21
    mov x1, x20
    sub x2, x22, x20
    bl _nbtw_raw
    add x20, x23, #1
    mov x0, x19
    add x1, x22, #2
    sub x2, x23, x1
    mov w3, #0
    bl Lfind
    cbz x0, 1b
    mov x1, x21
    bl Lsubst
    b 1b
9:  mov x0, x20
    bl _strlen
    mov x2, x0
    mov x0, x21
    mov x1, x20
    bl _nbtw_raw
    LEAVE

; Lsubst(x0 const DI*, x1 NW*): its value in a command
Lsubst:
    ENTER 32
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #DI_KIND]
    ldr w10, [x19, #DI_VAL]
    cmp w9, #DIK_BOOL
    b.lo 5f
    b.eq 1f
    cmp w9, #DIK_OPTION
    b.ne 2f
    ldr x9, [x19, #DI_OPTS]
    add x9, x9, w10, uxtw #4
    ldr x21, [x9, #DO_ID]
    b 3f
1:  ldp x9, x11, [x19, #DI_ON]
    cmp w10, #0
    csel x21, x9, x11, ne
    b 3f
2:  bl _dlg_scaled
    mov x0, sp
    bl _dlg_number
    mov x21, sp
3:  mov x0, x21
    bl _strlen
    mov x2, x0
    mov x0, x20
    mov x1, x21
    bl _nbtw_raw
    LEAVE
5:  ldr x21, [x19, #DI_TEXT]        ; as StringTag.escapeWithoutQuotes
6:  ldrb w9, [x21], #1
    cbz w9, 9f
    mov w10, #'\\'
    strb w10, [sp]
    strb w9, [sp, #1]
    mov x2, #2
    cmp w9, #'"'
    b.eq 8f
    cmp w9, #'\''
    b.eq 8f
    cmp w9, #'\\'
    b.eq 8f
    cmp w9, #' '
    b.lo 7f
    strb w9, [sp]
    mov x2, #1
    b 8f
7:  sub w10, w9, #8                 ; \b \t \n, not \v, \f \r
    CSTR x11, "btn.fr"
    cmp w10, #5
    b.hi 71f
    cmp w10, #3
    b.eq 71f
    ldrb w9, [x11, w10, uxtw]
    strb w9, [sp, #1]
    b 8f
71: CSTR x11, "0123456789ABCDEF"
    lsr w10, w9, #4
    ldrb w10, [x11, w10, uxtw]
    and w9, w9, #15
    ldrb w9, [x11, w9, uxtw]
    mov w12, #'x'
    strb w12, [sp, #1]
    strb w10, [sp, #2]
    strb w9, [sp, #3]
    mov x2, #4
8:  mov x0, x20
    mov x1, sp
    bl _nbtw_raw
    b 6b
9:  LEAVE

; ---------------------------------------------------------------- layout

; r = the offset that centres \i in \o
.macro CENTRE r, o, i
    sub \r, \o, \i
    add \r, \r, \r, lsr #31
    asr \r, \r, #1
.endm

; Lnew(x0 DG*) -> DP*: one more part, zeroed. Earlier ones may move
Lnew:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w9, [x0, #DG_NPART]
    ldr w10, [x0, #DG_CPART]
    cmp w9, w10
    b.lo 1f
    lsl w10, w10, #1
    add w10, w10, #32
    str w10, [x0, #DG_CPART]
    mov w11, #DP_SIZE
    umull x1, w10, w11
    ldr x0, [x0, #DG_PARTS]
    bl _realloc
    cbz x0, 9f
    ldr x9, [sp, #16]
    str x0, [x9, #DG_PARTS]
    mov x0, x9
1:  ldr w9, [x0, #DG_NPART]
    add w10, w9, #1
    str w10, [x0, #DG_NPART]
    ldr x10, [x0, #DG_PARTS]
    mov w11, #DP_SIZE
    umaddl x0, w9, w11, x10
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    str xzr, [x0, #32]
    ldp x29, x30, [sp], #32
    ret
9:  brk #1

; Lmove(x0 DG*, w1 first part, w2 the one behind the last, w3 dx, w4 dy). Leaf
Lmove:
    ldr x9, [x0, #DG_PARTS]
    mov w10, #DP_SIZE
    umaddl x9, w1, w10, x9
1:  cmp w1, w2
    b.hs 2f
    ldp w10, w11, [x9, #DP_X]
    add w10, w10, w3
    add w11, w11, w4
    stp w10, w11, [x9, #DP_X]
    add x9, x9, #DP_SIZE
    add w1, w1, #1
    b 1b
2:  ret

; Lmessage(x0 DG*, x1 CT*, w2 width, w3 dx) -> w0 width, w1 height: a text in the middle, wrapped, 4 around it
Lmessage:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    ldr x0, [x20, #CT_TEXT]
    bl _strlen
    add x23, x0, #2
    mov w9, #TL_SIZE
    umull x0, w23, w9
    bl _malloc
    cbz x0, 8f
    mov x24, x0
    ldr x0, [x20, #CT_TEXT]
    subs w1, w21, #8
    csinc w1, w1, wzr, gt
    mov w2, w23
    mov x3, x24
    bl _text_wrap
    mov w23, w0
    cbz w23, 3f
    ; the reference has no line for what is empty behind a wrapped line, only behind a line feed
    sub w9, w23, #1
    mov w10, #TL_SIZE
    umaddl x9, w9, w10, x24
    ldr x10, [x9, #TL_PTR]
    ldr w11, [x9, #TL_LEN]
    add x11, x10, x11
    mov x12, x10
1:  cmp x12, x11
    b.hs 2f
    ldrb w13, [x12]
    cmp w13, #0xc2
    b.ne 3f
    ldrb w13, [x12, #1]
    cmp w13, #0xa7
    b.ne 3f
    add x12, x12, #3
    b 1b
2:  cmp w23, #1
    b.eq 21f
    ldurb w13, [x10, #-1]
    cmp w13, #'\n'
    b.eq 3f
21: sub w23, w23, #1
3:  add x0, x19, #DG_LBLOCKS
    mov w9, #TL_SIZE
    umull x1, w23, w9
    mov x25, x1
    bl Lalloc
    mov x26, x0
    mov x1, x24
    mov x2, x25
    bl _memcpy
    mov x0, x24
    bl _free
    mov w24, #0
    mov w9, #2
    sdiv w9, w21, w9
    add w22, w22, w9                ; the middle
4:  cmp w24, w23
    b.hs 5f
    mov x0, x26
    bl _text_line_width
    mov w25, w0
    mov x0, x19
    bl Lnew
    lsr w9, w25, #1
    sub w9, w22, w9
    add w10, w24, w24, lsl #3
    add w10, w10, #4
    stp w9, w10, [x0, #DP_X]
    mov w9, #9
    stp w25, w9, [x0, #DP_W]
    stp x26, x20, [x0, #DP_LINE]
    add x26, x26, #TL_SIZE
    add w24, w24, #1
    b 4b
5:  mov w0, w21
    add w1, w23, w23, lsl #3
    add w1, w1, #8
    LEAVE
8:  brk #1

; Lcontrol(x0 DG*, w1 input) -> w0 width, w1 height
Lcontrol:
    ENTER
    mov x19, x0
    mov w20, w1
    ldr x9, [x19, #DG_IN]
    mov w10, #DI_SIZE
    umaddl x21, w20, w10, x9
    ldr w22, [x21, #DI_KIND]
    ldr w23, [x21, #DI_WIDTH]
    mov w24, #20
    mov w26, #0                     ; y
    cbz w22, 1f
    cmp w22, #DIK_BOOL
    b.eq 3f
    cmp w22, #DIK_OPTION
    mov w25, #DPK_CYCLE
    cinc w25, w25, ne
    b 5f
1:  mov w25, #DPK_FIELD
    ldr w24, [x21, #DI_HEIGHT]
    ldr w9, [x21, #DI_SHOWN]
    cbz w9, 5f
    ; the label above it, 4 between them. A click on it does nothing
    add x0, x19, #DG_LBLOCKS
    mov x1, #TL_SIZE
    bl Lalloc
    mov x27, x0
    ldr x9, [x21, #DI_LABEL]
    ldr x0, [x9, #CT_TEXT]
    str x0, [x27, #TL_PTR]
    bl _strlen
    stp w0, wzr, [x27, #TL_LEN]
    mov w9, #-1
    str w9, [x27, #TL_FLAGS]
    mov x0, x27
    bl _text_line_width
    mov w28, w0
    mov x0, x19
    bl Lnew
    mov w9, #1
    str w9, [x0, #DP_IDX]
    mov w9, #9
    stp w28, w9, [x0, #DP_W]
    ldr x9, [x21, #DI_LABEL]
    stp x27, x9, [x0, #DP_LINE]
    mov w26, #13
    b 5f
3:  mov w25, #DPK_CHECK
    ldr x9, [x21, #DI_LABEL]
    ldr x0, [x9, #CT_TEXT]
    bl _text_width
    add w23, w0, #17 + 4
    mov w24, #17
5:  mov x0, x19
    bl Lnew
    stp w25, w20, [x0, #DP_KIND]
    str w26, [x0, #DP_Y]
    stp w23, w24, [x0, #DP_W]
    cbz w26, 6f
    cmp w23, w28
    csel w23, w23, w28, ge
6:  mov w0, w23
    add w1, w24, w26
    LEAVE

; Lgrid(x0 DG*) -> w0 width, w1 height: the buttons of the list, 2 apart: full rows, and what is left in the middle
Lgrid:
    ENTER
    mov x19, x0
    ldr w20, [x19, #DG_NLIST]
    ldr x21, [x19, #DG_BTN]
    ldr w22, [x19, #DG_COLS]
    cmp w20, #1
    csinc w9, w20, wzr, hi
    cmp w22, w9
    csel w22, w22, w9, lo
    udiv w23, w20, w22
    mul w23, w23, w22               ; in full rows
    add x0, x19, #DG_LBLOCKS
    lsl x1, x22, #2
    bl Lalloc
    mov x24, x0                     ; the columns' widths
    mov w9, #0
    mov x10, x21
1:  cmp w9, w23
    b.hs 2f
    udiv w11, w9, w22
    msub w11, w11, w22, w9
    ldr w12, [x10, #DB_WIDTH]
    ldr w13, [x24, w11, uxtw #2]
    cmp w12, w13
    csel w12, w12, w13, gt
    str w12, [x24, w11, uxtw #2]
    add x10, x10, #DB_SIZE
    add w9, w9, #1
    b 1b
2:  subs w25, w20, w23              ; left over
    b.eq 4f
    sub w26, w25, #1                ; how wide they are together
    lsl w26, w26, #1
    mov x11, x10
    mov w9, w25
21: ldr w12, [x11, #DB_WIDTH]
    add w26, w26, w12
    add x11, x11, #DB_SIZE
    subs w9, w9, #1
    b.ne 21b
    sub w12, w22, #1                ; that is spread over the columns
    sub w12, w26, w12, lsl #1
    sdiv w13, w12, w22
    msub w14, w13, w22, w12         ; the rest, one for each of the first
    cmp w14, #0
    cset w15, lt
    sub w13, w13, w15
    mov w9, #0
3:  cmp w9, w14
    cinc w15, w13, lt
    ldr w16, [x24, w9, uxtw #2]
    cmp w15, w16
    csel w15, w15, w16, gt
    str w15, [x24, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, w22
    b.ne 3b
4:  ; the buttons
    mov w27, #0                     ; which
    mov w28, #0                     ; y
5:  cmp w27, w23
    b.hs 7f
    stp xzr, xzr, [sp, #-16]!       ; column, x
6:  mov x0, x19
    bl Lnew
    ldp w9, w10, [sp]
    ldr w11, [x24, w9, uxtw #2]
    ldr w12, [x21, #DB_WIDTH]
    CENTRE w13, w11, w12
    add w13, w13, w10
    mov w14, #DPK_BUTTON
    stp w14, w27, [x0, #DP_KIND]
    stp w13, w28, [x0, #DP_X]
    mov w14, #20
    stp w12, w14, [x0, #DP_W]
    add w10, w10, w11
    add w10, w10, #2
    add w9, w9, #1
    stp w9, w10, [sp]
    add x21, x21, #DB_SIZE
    add w27, w27, #1
    cmp w9, w22
    b.ne 6b
    add sp, sp, #16
    add w28, w28, #22
    b 5b
7:  mov w9, #0                      ; the whole width
    lsl w10, w22, #1
    sub w10, w10, #2
71: ldr w11, [x24, w9, uxtw #2]
    add w10, w10, w11
    add w9, w9, #1
    cmp w9, w22
    b.ne 71b
    mov w24, w10
    cbz w25, 9f
    CENTRE w23, w24, w26
8:  mov x0, x19
    bl Lnew
    ldr w12, [x21, #DB_WIDTH]
    mov w14, #DPK_BUTTON
    stp w14, w27, [x0, #DP_KIND]
    stp w23, w28, [x0, #DP_X]
    mov w14, #20
    stp w12, w14, [x0, #DP_W]
    add w23, w23, w12
    add w23, w23, #2
    add x21, x21, #DB_SIZE
    add w27, w27, #1
    subs w25, w25, #1
    b.ne 8b
    add w28, w28, #22
9:  mov w0, w24
    subs w1, w28, #2
    csel w1, w1, wzr, gt
    LEAVE

FN _dlg_layout
    ldp w9, w10, [x0, #DG_LW]
    cmp w9, w1
    ccmp w10, w2, #0, eq
    b.ne 1f
    ret
1:  ENTER 32
    .set LA_EL, 0                   ; EL*
    .set LA_FOOT, 8                 ; the footer's height
    mov x19, x0
    mov w20, w1
    mov w21, w2
    stp w20, w21, [x19, #DG_LW]
    str wzr, [x19, #DG_NPART]
    add x0, x19, #DG_LBLOCKS
    bl Ldrop
    ; the title, and 10 behind it the button with the warning
    ldr x9, [x19, #DG_TITLE]
    ldr x0, [x9, #CT_TEXT]
    bl _text_width
    add w9, w0, #30
    CENTRE w10, w20, w9
    mov w11, #6 + 5
    stp w10, w11, [x19, #DG_TX]
    add w10, w10, w0
    add w10, w10, #10
    mov w11, #6
    sub w12, w20, #20
    sub w13, w21, #20
    tbnz w10, #31, 2f
    cmp w10, w12
    b.gt 2f
    cmp w11, w13
    b.le 3f
2:  subs w10, w20, #40
    csel w10, w10, wzr, gt
    mov w11, #5
    cmp w21, w11
    csel w11, w21, w11, lt
3:  stp w10, w11, [x19, #DG_WX]
    ; the elements by themselves
    ldp w22, w23, [x19, #DG_NBODY]
    add w9, w22, w23
    add x0, x19, #DG_LBLOCKS
    add w1, w9, #1
    lsl x1, x1, #4
    bl Lalloc
    str x0, [sp, #LA_EL]
    mov x24, x0
    ldr x25, [x19, #DG_BODY]
    mov w26, #0
4:  cmp w26, w22
    b.hs 5f
    ldr w9, [x19, #DG_NPART]
    str w9, [x24, #EL_FIRST]
    ldr w9, [x25, #DY_FLAGS]
    tbnz w9, #2, 41f
    mov x0, x19
    ldr x1, [x25, #DY_TEXT]
    ldr w2, [x25, #DY_TWIDTH]
    mov w3, #0
    bl Lmessage
    b 43f
41: mov x0, x19                     ; an item, and 2 beside it what it says
    bl Lnew
    mov w9, #DPK_ITEM
    stp w9, w26, [x0, #DP_KIND]
    ldp w10, w11, [x25, #DY_W]
    stp w10, w11, [x0, #DP_W]
    mov w0, w10
    mov w1, w11
    ldr x9, [x25, #DY_TEXT]
    cbz x9, 43f
    mov x0, x19
    mov x1, x9
    ldr w2, [x25, #DY_TWIDTH]
    add w3, w10, #2
    bl Lmessage
    ldp w10, w11, [x25, #DY_W]
    add w27, w0, w10
    add w27, w27, #2
    cmp w1, w11
    csel w28, w1, w11, gt           ; the higher of the two
    CENTRE w4, w28, w1
    ldr w1, [x24, #EL_FIRST]
    add w1, w1, #1
    ldr w2, [x19, #DG_NPART]
    mov x0, x19
    mov w3, #0
    bl Lmove
    ldr w11, [x25, #DY_H]
    CENTRE w4, w28, w11
    ldr w1, [x24, #EL_FIRST]
    add w2, w1, #1
    mov x0, x19
    mov w3, #0
    bl Lmove
    mov w0, w27
    mov w1, w28
43: stp w0, w1, [x24, #EL_W]
    ldr w9, [x19, #DG_NPART]
    str w9, [x24, #EL_END]
    add x24, x24, #EL_SIZE
    add x25, x25, #DY_SIZE
    add w26, w26, #1
    b 4b
5:  mov w26, #0
51: cmp w26, w23
    b.hs 52f
    ldr w9, [x19, #DG_NPART]
    str w9, [x24, #EL_FIRST]
    mov x0, x19
    mov w1, w26
    bl Lcontrol
    stp w0, w1, [x24, #EL_W]
    ldr w9, [x19, #DG_NPART]
    str w9, [x24, #EL_END]
    add x24, x24, #EL_SIZE
    add w26, w26, #1
    b 51b
52: ldr w9, [x19, #DG_KIND]
    ldp w10, w11, [x19, #DG_NLIST]
    mov w12, #33
    mov w13, #5
    cmp w9, #DGK_CONFIRM            ; those two always have a footer
    ccmp w11, w10, #0, hi
    csel w12, w12, w13, hi
    b.hi 53f
    mov w13, #33
    cmp w9, #DGK_CONFIRM
    csel w12, w13, w12, ls
53: str w12, [sp, #LA_FOOT]
    cmp w9, #DGK_MULTI
    ccmp w9, #DGK_LIST, #4, ne
    b.ne 6f
    ldr w9, [x19, #DG_NPART]
    str w9, [x24, #EL_FIRST]
    mov x0, x19
    bl Lgrid
    stp w0, w1, [x24, #EL_W]
    ldr w9, [x19, #DG_NPART]
    str w9, [x24, #EL_END]
    add x24, x24, #EL_SIZE
6:  ; under each other, 10 apart, each in the middle
    ldr x25, [sp, #LA_EL]
    mov x9, x25
    mov w22, #0                     ; the widest
    mov w23, #0                     ; all their heights
61: cmp x9, x24
    b.eq 62f
    ldp w10, w11, [x9, #EL_W]
    cmp w10, w22
    csel w22, w10, w22, gt
    cmp x9, x25
    add w12, w11, #10
    csel w11, w11, w12, eq
    add w23, w23, w11
    add x9, x9, #EL_SIZE
    b 61b
62: str w23, [x19, #DG_CONTENT]
    ldr w12, [sp, #LA_FOOT]
    sub w9, w21, #33
    sub w9, w9, w12
    cmp w23, w9
    csel w9, w23, w9, lt
    bic w9, w9, w9, asr #31         ; the visible height
    add w10, w22, #20               ; room for a scroll bar on both sides
    stp w10, w9, [x19, #DG_AW]
    CENTRE w26, w20, w10
    sub w11, w21, w12
    sub w11, w11, w9
    mov w12, #63
    cmp w11, w12
    csel w11, w11, w12, lt
    stp w26, w11, [x19, #DG_AX]
    add w26, w26, #10
    mov w27, #0
63: cmp x25, x24
    b.eq 64f
    ldr w9, [x25, #EL_W]
    CENTRE w3, w22, w9
    add w3, w3, w26
    mov w4, w27
    mov x0, x19
    ldp w1, w2, [x25, #EL_FIRST]
    bl Lmove
    ldr w9, [x25, #EL_H]
    add w27, w27, w9
    add w27, w27, #10
    add x25, x25, #EL_SIZE
    b 63b
64: ldr w9, [x19, #DG_NPART]
    str w9, [x19, #DG_NBODYPART]
    ; the footer: its buttons 8 apart
    ldp w22, w23, [x19, #DG_NLIST]
    ldr x24, [x19, #DG_BTN]
    mov w9, #DB_SIZE
    umaddl x24, w22, w9, x24
    subs w9, w23, w22
    b.eq 9f
    lsl w10, w9, #3
    sub w10, w10, #8
    mov x11, x24
7:  ldr w12, [x11, #DB_WIDTH]
    add w10, w10, w12
    add x11, x11, #DB_SIZE
    subs w9, w9, #1
    b.ne 7b
    CENTRE w25, w20, w10
    ldr w12, [sp, #LA_FOOT]
    sub w26, w21, w12
    add w26, w26, #6                ; 20 in the middle of 33
8:  mov x0, x19
    bl Lnew
    mov w9, #DPK_BUTTON
    stp w9, w22, [x0, #DP_KIND]
    stp w25, w26, [x0, #DP_X]
    ldr w10, [x24, #DB_WIDTH]
    mov w11, #20
    stp w10, w11, [x0, #DP_W]
    add w25, w25, w10
    add w25, w25, #8
    add x24, x24, #DB_SIZE
    add w22, w22, #1
    cmp w22, w23
    b.ne 8b
9:  LEAVE
