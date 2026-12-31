; dialogui.s: the screen of a server's dialog, the one that waits for its answer, and what its buttons and links do
; Horizon: horizon-client/src/game/interface/dialogs.rs
; screens.s has the screen itself (SC_DIALOG) and hands on what happens there: _dlgui(DQ_*), see inc/dialog.inc
;   _dlgui_show(const NV *dialog) -> w0 1        opens it in place of the one that is open, 0 = it cannot be read
;   _dlgui_ref(const u8 *tag, x1 length) -> w0   the dialog of a click event: its name in the server's registry, or all of it
;   _dlgui_holder(w0 id or -1, const u8 *tag, x2 length) -> w0   the same for the packet of play: id of the registry
;   _dlgui_clear()                               ClientboundClearDialogPacket
;   _dlgui_close()                               all of it goes, also the warning: the server opens a menu
;   _dlgui_link(const LK*) -> w0 1               a click of a chat or a book that shows a dialog or tells the server
;   _dlgui_quick() -> w0 1                       key.quickActions: the dialogs of the tag minecraft:quick_actions
;   While _cdt_open is 1 the screen is that of conduct.s
;   _dlgui_open()                                opens the screen for social.s: while _soc_open is 1 and no dialog is there it is its own
;   _dlgui_pause_label() -> x0 cstr or 0, _dlgui_pause()   the pause menu's button: the server's own dialogs, or its links
; Records: inc/dialog.inc. Main thread.
; Not as in Horizon: an input of several lines is edited like one of a single line; no narrator; a link answers over the whole
; height of its line, not only where its letters are.
.include "macros.inc"
.include "contract.inc"
.include "ui.inc"
.include "score.inc"
.include "dialog.inc"

.ifndef SC_DIALOG
.set SC_DIALOG, 36                  ; ui.inc
.endif

.set LK_HOVER, 0                    ; complink.s
.set LK_CLICK, 4
.set LK_CTEXT, 24
.set LK_SIZE, 32
.set LKC_URL, 1
.set LKC_RUN, 2
.set LKC_SUGGEST, 3
.set LKC_COPY, 4
.set LKC_PAGE, 5
.set LKC_DIALOG, 6
.set LKC_CUSTOM, 7
.set LX_TAG, 8
.set LX_TAGLEN, 16
.set RB_SIZE, 32                    ; netbuf.s
.set NV_TYPE, 16                    ; nbt.s
.set NV_COUNT, 20
.set NV_SIZE, 48
.set TAG_STRING, 8
.set TE_SINCE, 48                   ; text.s
.set TE_SIZE, 64
.set TL_PTR, 0
.set VK_TAB, 48
.set VK_ESC, 53
.set VK_LEFT, 123
.set VK_RIGHT, 124
.set MOD_SHIFT, 1
.set GU_W, 32                       ; gui.s
.set GU_H, 36
.set GU_MX, 40
.set GU_NOW, 48
.set MAXNAME, 4096
.set NET_CONFIG, 3                  ; net.s _net_state

.zerofill __DATA,__bss,du_dg,8,3            ; DG*, or 0
.zerofill __DATA,__bss,du_dead,8,3          ; the one before: a click may still use its texts
.zerofill __DATA,__bss,du_te,8,3            ; TE for each input
.zerofill __DATA,__bss,du_wait,8,3          ; since when it waits for the server, GU_NOW + 1, or 0
.zerofill __DATA,__bss,du_warn,4,2
.zerofill __DATA,__bss,du_scroll,4,2        ; f32
.zerofill __DATA,__bss,du_shown,4,2         ; 1 = the screen is among the open ones
.zerofill __DATA,__bss,du_conf,4,2          ; 1 = it lies over the loading screen of a server that configures
.zerofill __DATA,__bss,du_pend,4,2          ; DGA_* + 1 for when a command is sent, or 0
.zerofill __DATA,__bss,du_plinks,4,2        ; pausing() found the server's links, not a dialog of its own
.zerofill __DATA,__bss,du_links,4,2         ; 1 = that list is open: ConfirmLinkScreen leads back to it, whatever the answer
.zerofill __DATA,__bss,du_lk,LK_SIZE,3
.section __DATA,__data
.p2align 2
du_focus: .long -1                          ; input
du_drag: .long -1                           ; input whose slider is held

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
; ---------------------------------------------------------------- what is open

; clack(): the sound of a button
clack:
    ADR x9, _ui
    ldr x9, [x9, #UI_ACTION]
    cbz x9, 1f
    mov w0, #UA_CLICK
    br x9
1:  ret

; left() -> w0 1 while there is something to show. Leaf
left:
    LDV x9, du_dg
    LDV x10, du_wait
    LDV w11, du_warn
    orr x9, x9, x10
    LDV w10, _cdt_open              ; conduct.s: a server's rules, over the dialogs
    orr x9, x9, x10
    LDV w10, _soc_open              ; social.s: the players, under them
    orr x9, x9, x10
    orr x9, x9, x11
    cmp x9, #0
    cset w0, ne
    ret

; retire(): the dialog goes. Its texts stay until the next one goes
retire:
    ENTER
    LDV x19, du_dg
    cbz x19, 9f
    STV xzr, du_dg
    LDV x0, du_dead
    STV x19, du_dead
    bl _dlg_free
    LDV x0, du_te
    STV xzr, du_te
    bl _free
    mov w9, #-1
    STV w9, du_focus
    STV w9, du_drag
    STV wzr, du_pend
9:  LEAVE

; settle(): closes the screen when it is on top and has nothing to show. One under another waits for DQ_POLL
settle:
    ENTER
    LDV w9, du_shown
    cbz w9, 9f
    bl left
    cbnz w0, 9f
    bl _ui_top
    cmp w0, #SC_DIALOG
    b.ne 9f
    bl _ui_back
9:  LEAVE

; raise(): opens the screen when it is not there yet. The one of a loading world goes first, but while a server configures
; that one is there too
raise:
    ENTER
    LDV w9, du_shown
    cbnz w9, 9f
    bl _ui_top
    cmp w0, #SC_LOADING
    b.ne 1f
    bl _net_state
    cmp w0, #NET_CONFIG
    b.ne 9f
    mov w9, #1
    STV w9, du_conf
1:  mov w9, #1
    STV w9, du_shown
    mov w0, #SC_DIALOG
    bl _ui_show
9:  LEAVE

; _dlgui_open(): opens it for _soc_open
FN _dlgui_open
    b raise
FN _dlgui_show
    ENTER
    bl _dlg_parse
    cbz x0, 9f
    mov x19, x0
    bl _dlg_resolve
    ldr w20, [x19, #DG_NIN]
    add w0, w20, #1
    mov x1, #TE_SIZE
    bl _calloc
    cbz x0, 8f
    mov x21, x0
    bl retire
    STV x19, du_dg
    STV x21, du_te
    STV xzr, du_wait
    STV wzr, du_links
    STV wzr, du_scroll
    ldr x22, [x19, #DG_IN]
1:  cbz w20, 3f
    ldr w9, [x22, #DI_KIND]
    cmp w9, #DIK_TEXT
    b.ne 2f
    ldr x0, [x22, #DI_TEXT]         ; it holds what the text is at first
    bl _strdup
    cbz x0, 2f
    mov x23, x0
    mov x0, x21
    ldr x1, [x22, #DI_TEXT]
    ldr w2, [x22, #DI_MAX]
    mov w3, #0
    mov w4, #0
    ldr w5, [x22, #DI_WIDTH]
    ldr w6, [x22, #DI_HEIGHT]
    mov w7, #1
    bl _textedit_init
    mov x0, x21
    mov x1, x23
    bl _textedit_set
    mov x0, x23
    bl _free
2:  add x21, x21, #TE_SIZE
    add x22, x22, #DI_SIZE
    sub w20, w20, #1
    b 1b
3:  bl raise
    mov w0, #1
    LEAVE
8:  mov x0, x19
    bl _dlg_free
9:  mov w0, #0
    LEAVE

FN _dlgui_ref
    ENTER RB_SIZE + NV_SIZE + MAXNAME
    cbz x0, 9f
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nb_init
    mov x0, sp
    add x1, sp, #RB_SIZE
    bl _nb_nbt_trusted
    cbz w0, 9f
    ldr w9, [sp, #RB_SIZE + NV_TYPE]
    cmp w9, #TAG_STRING
    b.ne 1f
    add x0, sp, #RB_SIZE
    add x1, sp, #RB_SIZE + NV_SIZE
    mov x2, #MAXNAME
    bl _nbtr_str
    tbnz x0, #63, 9f
    CSTR x0, "minecraft:dialog"
    bl _net_reg
    add x1, sp, #RB_SIZE + NV_SIZE
    add x2, sp, #RB_SIZE
    bl _dlg_entry
    cbz w0, 9f
1:  add x0, sp, #RB_SIZE
    bl _dlgui_show
    LEAVE
9:  mov w0, #0
    LEAVE

FN _dlgui_holder
    tbz w0, #31, 1f
    mov x0, x1
    mov x1, x2
    b _dlgui_ref
1:  ENTER NV_SIZE
    mov w19, w0
    CSTR x0, "minecraft:dialog"
    bl _net_reg
    mov w1, w19
    mov x2, sp
    bl _dlg_at
    cbz x0, 9f
    cbz w1, 9f
    mov x0, sp
    bl _dlgui_show
    LEAVE
9:  mov w0, #0
    LEAVE

FN _dlgui_clear
    ENTER
    LDV x9, du_dg
    cbz x9, 9f
    bl retire
    bl settle
9:  LEAVE

; every dialog goes, with the waiting and the warning: a menu of the server takes their place
FN _dlgui_close
    ENTER
    STV xzr, du_wait
    STV wzr, du_warn
    bl _soc_gone
    bl retire
    bl settle
    LEAVE

; quick_actions.rs: none opens nothing, one itself, several the dialog that lists them
FN _dlgui_quick
    ENTER NV_SIZE + 16
    str wzr, [sp, #NV_SIZE]
    CSTR x0, "minecraft:dialog"
    CSTR x1, "minecraft:quick_actions"
    add x2, sp, #NV_SIZE
    bl _net_tag
    cbz x0, 9f
    ldr w9, [sp, #NV_SIZE]
    cbz w9, 9f
    ldr w0, [x0]
    cmp w9, #1
    b.ne 1f
    tbnz w0, #31, 9f
    bl _dlgui_holder
    LEAVE
1:  CSTR x0, "minecraft:dialog"
    bl _net_reg
    CSTR x1, "minecraft:quick_actions"
    mov x2, sp
    bl _dlg_entry
    cbz w0, 9f
    mov x0, sp
    bl _dlgui_show
    LEAVE
9:  mov w0, #0
    LEAVE

; pausing(NV *out) -> w0 1: PauseScreen.getCustomAdditions: the one dialog of the tag minecraft:pause_screen_additions, the
; list of them when there are more, else the server's links when it has any
pausing:
    ENTER 16
    mov x19, x0
    STV wzr, du_plinks
    CSTR x0, "minecraft:dialog"
    bl _net_reg
    mov x20, x0
    str wzr, [sp]
    CSTR x0, "minecraft:dialog"
    CSTR x1, "minecraft:pause_screen_additions"
    mov x2, sp
    bl _net_tag
    ldr w9, [sp]
    cbz x0, 2f
    cbz w9, 2f
    CSTR x1, "minecraft:custom_options"
    cmp w9, #1
    b.ne 3f
    ldr w1, [x0]
    tbnz w1, #31, 9f
    mov x0, x20
    mov x2, x19
    bl _dlg_at
    cbz x0, 9f
    mov w0, w1
    LEAVE
2:  bl _dlg_nlinks
    cbz w0, 9f
    mov w9, #1
    STV w9, du_plinks
    CSTR x1, "minecraft:server_links"
3:  mov x0, x20
    mov x2, x19
    bl _dlg_entry
    LEAVE
9:  mov w0, #0
    LEAVE
.zerofill __DATA,__bss,du_plabel,1024,3
; _dlgui_pause_label() -> x0 what the pause menu's button says, or 0: it has none
FN _dlgui_pause_label
    ENTER NV_SIZE
    mov x0, sp
    bl pausing
    cbz w0, 9f
    mov x0, sp
    ADR x1, du_plabel
    mov x2, #1024
    bl _dlg_label
    cbz w0, 9f
    ADR x0, du_plabel
    LEAVE
9:  mov x0, #0
    LEAVE
; _dlgui_pause() -> w0 1: that button
FN _dlgui_pause
    ENTER NV_SIZE
    mov x0, sp
    bl pausing
    cbz w0, 9f
    mov x0, sp
    bl _dlgui_show
    cbz w0, 9f
    LDV w9, du_plinks
    STV w9, du_links
9:  LEAVE

; ---------------------------------------------------------------- actions

FN _dlgui_link
    ldr w9, [x0, #LK_CLICK]
    cmp w9, #LKC_CUSTOM
    b.eq 1f
    cmp w9, #LKC_DIALOG
    b.ne 2f
    ADR x9, _link_extra
    ldr x0, [x9, #LX_TAG]
    ldr x1, [x9, #LX_TAGLEN]
    b _dlgui_ref
1:  ldr x0, [x0, #LK_CTEXT]
    ADR x9, _link_extra
    ldr x1, [x9, #LX_TAG]
    ldr x2, [x9, #LX_TAGLEN]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _net_custom_click
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
2:  mov w0, #0
    ret

; after(w0 DGA_*): what becomes of the dialog
after:
    ENTER
    STV wzr, du_pend
    cmp w0, #DGA_NONE
    b.eq 9f
    b.lo 1f
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    add x9, x9, #1
    STV x9, du_wait
1:  bl retire
    bl settle
9:  LEAVE

; act(x0 const LK* or 0, w1 DGA_*): DialogScreen.runAction
act:
    ENTER
    mov x19, x0
    mov w20, w1
    cbz x19, 1f
    ldr w21, [x19, #LK_CLICK]
    cmp w21, #LKC_URL
    b.eq 2f
    cmp w21, #LKC_RUN
    b.eq 3f
1:  mov w0, w20                     ; the screen first
    bl after
    cbz x19, 9f
    cmp w21, #LKC_SUGGEST
    ccmp w21, #LKC_COPY, #4, ne
    b.eq 11f
    mov x0, x19
    bl _dlgui_link
    b 9f
11: mov x0, x19
    bl _ui_follow
    b 9f
2:  mov x0, x19                     ; a link that is not asked about leaves the dialog as it is
    bl _ui_follow
    cmp w0, #1
    b.ne 9f
    LDV w9, du_links                ; the list of the pause menu stays under the question
    cbnz w9, 9f
    mov w0, w20
    bl after
    b 9f
3:  ADR x9, _ui                     ; a command. In one's own world nobody is asked: what it opens comes after the dialog
    ldr w9, [x9, #UI_FLAGS]
    mov w10, #(UF_WORLD | UF_SERVER)
    and w9, w9, w10
    cmp w9, #UF_WORLD
    b.ne 5f
    mov w0, w20
    bl after
    b 11b
5:  mov x0, x19                     ; no leads back to the dialog, DQ_SENT is yes
    bl _ui_follow
    cmp w0, #1
    b.ne 4f
    add w9, w20, #1
    STV w9, du_pend
    b 9f
4:  mov w0, w20
    bl after
9:  LEAVE

; press(w0 button)
press:
    ENTER
    LDV x19, du_dg
    ldr x1, [x19, #DG_BTN]
    mov w9, #DB_SIZE
    umaddl x1, w0, w9, x1
    ldr w20, [x19, #DG_AFTER]
; the button x1 of x19, then w20
do_button:
    mov x0, x19
    ADR x2, du_lk
    bl _dlg_click
    ADR x9, du_lk
    cmp w0, #0
    csel x0, x9, xzr, ne
    mov w1, w20
    bl act
    LEAVE
; escape(): the action of the cancel button, and the dialog closes
escape:
    ENTER
    LDV x19, du_dg
    ldr w9, [x19, #DG_ESC]
    cbz w9, 9f
    mov w20, #DGA_CLOSE
    mov x0, x19
    bl _dlg_cancel
    mov x1, x0
    cbnz x0, do_button
    mov x0, #0
    mov w1, w20
    bl act
9:  LEAVE

; ---------------------------------------------------------------- where things are

; lay() -> x0 DG* laid out for the window, the scroll offset in its range
lay:
    ENTER
    LDV x19, du_dg
    ADR x9, _gui
    ldp w1, w2, [x9, #GU_W]
    mov x0, x19
    bl _dlg_layout
    ldr w9, [x19, #DG_CONTENT]
    ldr w10, [x19, #DG_AH]
    subs w9, w9, w10
    csel w9, w9, wzr, gt
    scvtf s1, w9
    LDV s0, du_scroll
    fmin s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    STV s0, du_scroll
    mov x0, x19
    LEAVE

; at(x19 DG*, x20 DP*, w21 its number) -> w22 x, w23 y, w24 width, w25 height, w26 1 when the mouse is on it. What is in
; the body moves with it and is there only as far as it is seen. Leaf
at:
    ldp w22, w23, [x20, #DP_X]
    ldp w24, w25, [x20, #DP_W]
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    mov w26, #1
    ldr w12, [x19, #DG_NBODYPART]
    cmp w21, w12
    b.hs 1f
    LDV s0, du_scroll
    fcvtas w13, s0
    ldr w12, [x19, #DG_AY]
    sub w13, w12, w13
    add w23, w23, w13
    sub w12, w11, w12
    ldr w13, [x19, #DG_AH]
    cmp w12, w13
    cset w26, lo
1:  sub w12, w10, w22
    cmp w12, w24
    csel w26, w26, wzr, lo
    sub w12, w11, w23
    cmp w12, w25
    csel w26, w26, wzr, lo
    ret

; hit(w0 1 a hover, 2 a click) -> x0 LK* of the last text with one that the mouse is on, or 0
hit:
    ENTER
    mov w28, w0
    LDV x19, du_dg
    ldr w21, [x19, #DG_NPART]
    ldr x20, [x19, #DG_PARTS]
    mov w9, #DP_SIZE
    umaddl x20, w21, w9, x20
1:  cbz w21, 8f
    sub w21, w21, #1
    sub x20, x20, #DP_SIZE
    ldp w9, w10, [x20, #DP_KIND]
    cbnz w9, 1b
    cmp w28, #2
    ccmp w10, #0, #4, eq
    b.ne 1b
    bl at
    cbz w26, 1b
    ADR x9, _gui
    ldr w10, [x9, #GU_MX]
    sub w10, w10, w22
    scvtf s0, w10
    ldr x0, [x20, #DP_LINE]
    bl _text_at
    cbz x0, 1b
    ldr x9, [x20, #DP_COMP]
    cbz x9, 1b
    ldr x10, [x9, #CT_TEXT]
    mov x2, #0                      ; bytes before it that are no codes
2:  cmp x10, x0
    b.hs 3f
    ldrb w12, [x10]
    cmp w12, #0xc2
    b.ne 21f
    ldrb w12, [x10, #1]
    cmp w12, #0xa7
    b.ne 21f
    ldrb w12, [x10, #2]
    cbz w12, 21f
    add x10, x10, #3
    b 2b
21: add x10, x10, #1
    add x2, x2, #1
    b 2b
3:  add x0, x9, #CT_DATA
    ldr w1, [x9, #CT_LEN]
    ADR x3, du_lk
    bl _link_at
    tst w0, w28
    b.eq 1b
    ADR x0, du_lk
    LEAVE
8:  mov x0, #0
    LEAVE

; input(w0 number) -> x0 DI*. field(w0 number) -> x0 TE*. Leaves
input:
    LDV x9, du_dg
    ldr x9, [x9, #DG_IN]
    mov w10, #DI_SIZE
    umaddl x0, w0, w10, x9
    ret
field:
    LDV x9, du_te
    ubfiz x10, x0, #6, #32
    add x0, x9, x10
    ret

; slide(x20 DP* of a slider, w22 its x, w24 its width): its value from the mouse. Leaf
slide:
    ADR x9, _gui
    ldr w10, [x9, #GU_MX]
    sub w10, w10, w22
    sub w10, w10, #4
    sub w11, w24, #8
    scvtf s0, w10
    scvtf s1, w11
    fdiv s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
    ldr x9, [x19, #DG_IN]
    ldr w10, [x20, #DP_IDX]
    mov w11, #DI_SIZE
    umaddl x9, w10, w11, x9
    str s0, [x9, #DI_VAL]
    ret

; cycle(w0 input, w1 1 the next, -1 the one before)
cycle:
    stp x29, x30, [sp, #-16]!
    bl input
    ldr w9, [x0, #DI_VAL]
    ldr w10, [x0, #DI_NOPT]
    cbz w10, 1f
    add w9, w9, w1
    cmp w9, #0
    csel w9, w9, w10, ge
    b.ge 2f
    sub w9, w10, #1
2:  cmp w9, w10
    csel w9, w9, wzr, lo
    str w9, [x0, #DI_VAL]
1:  ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the screen

.comm _soc_open, 4, 2
.globl _soc_ui, _soc_gone
.section __TEXT,__fallback,regular,pure_instructions
.weak_definition _soc_ui
.weak_definition _soc_gone
.p2align 2
    .long 0                         ; ld takes a weak name at the very start for a strong one
_soc_ui:
_soc_gone:                          ; without social.s
    mov w0, #0
    ret
.text
FN _dlgui
    LDV w9, _cdt_open
    cbz w9, 2f
    cmp w0, #DQ_GONE
    ccmp w0, #DQ_POLL, #4, ne
    b.eq 2f
    b _cdt_ui
2:  LDV w9, _soc_open
    cbz w9, 3f
    LDV x9, du_dg
    LDV x10, du_wait
    orr x9, x9, x10
    LDV w10, du_warn
    orr x9, x9, x10
    cbnz x9, 3f
    sub w9, w0, #DQ_DRAW            ; up to DQ_CHAR, and DQ_PAUSES
    cmp w9, #DQ_CHAR-DQ_DRAW
    ccmp w0, #DQ_PAUSES, #4, hi     ; equal: the second, or the first was true
    b.ne 3f
    b _soc_ui
3:  cmp w0, #DQ_POLL
    b.hi 1f
    ADR x9, Lwhat
    ldrsw x10, [x9, w0, uxtw #2]
    add x9, x9, x10
    br x9
1:  mov w0, #0
    ret
.p2align 2
Lwhat:
    .long q_warning - Lwhat, q_draw - Lwhat, q_down - Lwhat, q_up - Lwhat, q_wheel - Lwhat, q_key - Lwhat
    .long q_char - Lwhat, q_gone - Lwhat, q_pauses - Lwhat, q_answer - Lwhat, q_sent - Lwhat, q_poll - Lwhat

q_warning:
    LDV w0, du_warn
    ret
q_pauses:
    LDV w0, du_warn
    cbnz w0, 1f
    LDV x9, du_wait
    cbnz x9, 1f
    LDV x9, du_dg
    cbz x9, 1f
    ldr w0, [x9, #DG_PAUSE]
1:  ret
q_gone:
    ENTER
    STV wzr, du_shown
    STV wzr, du_conf
    STV wzr, du_warn
    STV xzr, du_wait
    bl _cdt_gone
    bl _soc_gone
    bl retire
    mov w0, #0
    LEAVE
q_poll:
    ENTER
    LDV w9, du_shown
    cbnz w9, 1f
    bl left
    cbz w0, 9f
    bl raise
    b 9f
1:  LDV w9, du_conf                 ; the world comes: every dialog goes, with a question over it (menus.rs)
    cbz w9, 2f
    bl _net_state
    cmp w0, #NET_CONFIG
    b.eq 2f
    mov x0, #0
    bl _ui_loading
    b 9f
2:  bl _ui_top                      ; back from a question whose answer was no
    cmp w0, #SC_DIALOG
    b.ne 9f
    STV wzr, du_pend
    bl settle
9:  mov w0, #0
    LEAVE
q_sent:
    ENTER
    LDV w9, du_pend
    cbz w9, 9f
    STV wzr, du_pend
    cbnz w1, 9f
    sub w0, w9, #1
    bl after
9:  LEAVE
q_answer:
    ENTER
    STV wzr, du_warn
    cbnz w1, 1f
    CSTR x0, "menu.custom_screen_info.disconnect"
    bl _gui_tr
    bl _ui_leave_for
    b 9f
1:  bl settle
9:  LEAVE

; waits() -> w0 seconds it has waited, 5 at most
waits:
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    LDV x10, du_wait
    sub x10, x10, #1
    subs x9, x9, x10
    csel x9, x9, xzr, hs
    MOV32 w10, 1000000000
    udiv x0, x9, x10
    cmp x0, #5
    mov w9, #5
    csel w0, w0, w9, lo
    ret
; spot(): where the button of the waiting screen is -> w0 x, w1 y, w2 width, w3 height. Leaf
spot:
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    mov w12, #2
    sub w0, w10, #200
    sdiv w0, w0, w12
    sub w1, w11, #53
    sdiv w1, w1, w12
    add w1, w1, #33
    mov w2, #200
    mov w3, #20
    ret
; waited(): the player goes back
waited:
    ENTER
    STV xzr, du_wait
    bl settle
    LEAVE

q_up:
    LDV w9, du_drag
    tbnz w9, #31, 1f
    mov w9, #-1
    STV w9, du_drag
    b clack
1:  ret

q_wheel:
    ENTER
    fmov s8, s0
    LDV w9, du_warn
    cbnz w9, 9f
    LDV x9, du_wait
    cbnz x9, 9f
    LDV x9, du_dg
    cbz x9, 9f
    bl lay
    mov x19, x0
    fcmp s8, #0.0
    b.eq 9f
    ldr x20, [x19, #DG_PARTS]
    mov w21, #0
1:  ldr w9, [x19, #DG_NBODYPART]
    cmp w21, w9
    b.hs 3f
    ldr w9, [x20, #DP_KIND]
    cmp w9, #DPK_CYCLE
    b.ne 2f
    bl at
    cbz w26, 2f
    fcmp s8, #0.0
    mov w1, #1
    cneg w1, w1, gt
    ldr w0, [x20, #DP_IDX]
    bl cycle
    b 9f
2:  add x20, x20, #DP_SIZE
    add w21, w21, #1
    b 1b
3:  LDV s0, du_scroll
    fmov s1, #10.0
    fmsub s0, s8, s1, s0
    STV s0, du_scroll
    bl lay
9:  mov w0, #1
    LEAVE

q_char:
    ENTER
    LDV w9, du_warn
    cbnz w9, 9f
    LDV x9, du_dg
    LDV x10, du_wait
    cbz x9, 9f
    cbnz x10, 9f
    LDV w0, du_focus
    tbnz w0, #31, 9f
    mov w19, w0
    mov w20, w1
    bl input
    ldr w9, [x0, #DI_KIND]
    cmp w9, #DIK_TEXT
    b.ne 9f
    mov w0, w19
    bl field
    mov w1, w20
    bl _textedit_char
9:  mov w0, #1
    LEAVE

q_key:
    ENTER
    mov w19, w1
    mov w20, w2
    LDV w9, du_warn
    cbz w9, 1f
    mov w0, #0                      ; its buttons are widgets
    cmp w19, #VK_ESC
    b.ne 99f
    STV wzr, du_warn
    bl settle
    b 98f
1:  LDV x9, du_wait
    cbz x9, 2f
    cmp w19, #VK_ESC
    b.ne 98f
    bl waits
    cmp w0, #5
    b.lo 98f
    bl waited
    b 98f
2:  LDV x21, du_dg
    cbz x21, 98f
    cmp w19, #VK_ESC
    b.ne 3f
    bl escape
    b 98f
3:  LDV w22, du_focus
    cmp w19, #VK_TAB
    b.ne 5f
    ldr w23, [x21, #DG_NIN]         ; the next text input, or with Shift the one before
    cbz w23, 98f
    tbnz w22, #31, 31f
    mov w0, w22
    bl input
    ldr w9, [x0, #DI_KIND]
    cmp w9, #DIK_TEXT
    csinv w22, w22, wzr, eq         ; a slider does not count
31: tst w20, #MOD_SHIFT
    mov w24, #1
    cneg w24, w24, ne
    sub w9, w23, #1
    csel w9, w9, wzr, eq            ; none has the focus: from the end or the start
    mov w25, w23
    tbz w22, #31, 4f
    tst w20, #MOD_SHIFT
    mov w22, w9
    csel w22, wzr, w22, ne
4:  cbz w25, 98f                    ; once round
    sub w25, w25, #1
    add w22, w22, w24
    cmp w22, w23
    csel w22, w22, wzr, ne
    cmp w22, #0
    b.ge 41f
    sub w22, w23, #1
41: mov w0, w22
    bl input
    ldr w9, [x0, #DI_KIND]
    cmp w9, #DIK_TEXT
    b.ne 4b
    STV w22, du_focus
    mov w0, w22
    bl field
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    str x9, [x0, #TE_SINCE]
    b 98f
5:  tbnz w22, #31, 98f
    mov w0, w22
    bl input
    ldr w9, [x0, #DI_KIND]
    cmp w9, #DIK_NUMBER
    b.eq 6f
    cmp w9, #DIK_TEXT
    b.ne 98f
    mov w0, w22
    bl field
    mov w1, w19
    mov w2, w20
    bl _textedit_key
    b 98f
6:  sub w9, w19, #VK_LEFT           ; or VK_RIGHT, the next one
    cmp w9, #1
    b.hi 98f
    ldr w9, [x0, #DI_HASSTEP]
    cbz w9, 61f
    ldp s1, s2, [x0, #DI_START]
    fabd s1, s2, s1
    ldr s0, [x0, #DI_STEP]
    fdiv s0, s0, s1
    fcmp s1, #0.0
    b.gt 62f
    MOV32 w9, 0x3c23d70a            ; 0.01
    fmov s0, w9
    b 62f
61: ldr w9, [x0, #DI_WIDTH]
    subs w9, w9, #8
    csinc w9, w9, wzr, gt
    scvtf s1, w9
    fmov s0, #1.0
    fdiv s0, s0, s1
62: cmp w19, #VK_RIGHT
    b.eq 63f
    fneg s0, s0
63: ldr s1, [x0, #DI_VAL]
    fadd s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
    str s0, [x0, #DI_VAL]
98: mov w0, #1
99: LEAVE

q_down:
    ENTER
    mov w28, w1
    mov w0, #0
    LDV w9, du_warn
    cbnz w9, 99f
    LDV x9, du_wait
    cbz x9, 1f
    bl waits
    cmp w0, #5
    b.lo 98f
    bl spot
    bl _gui_hover
    cbz w0, 98f
    bl clack
    bl waited
    b 98f
1:  LDV x9, du_dg
    cbz x9, 98f
    bl lay
    mov x19, x0
    ldp w0, w1, [x19, #DG_WX]
    mov w2, #20
    mov w3, #20
    bl _gui_hover
    cbz w0, 2f
    bl clack
    mov w9, #1
    STV w9, du_warn
    b 98f
2:  mov w9, #-1
    STV w9, du_focus
    mov w27, #-1                    ; the button, -2 = something else that clicks
    ldr x20, [x19, #DG_PARTS]
    mov w21, #0
3:  ldr w9, [x19, #DG_NPART]
    cmp w21, w9
    b.hs 8f
    bl at
    cbz w26, 7f
    ldp w9, w0, [x20, #DP_KIND]
    cmp w9, #DPK_FIELD
    b.ne 4f
    STV w0, du_focus
    bl field
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov x26, x0
    bl _textedit_place
    mov x0, x26
    ADR x9, _gui
    ldr w1, [x9, #GU_MX]
    mov w2, #0
    bl _textedit_click
    b 7f
4:  cmp w9, #DPK_CHECK
    b.ne 5f
    bl input
    ldr w9, [x0, #DI_VAL]
    eor w9, w9, #1
    str w9, [x0, #DI_VAL]
    mov w27, #-2
    b 7f
5:  cmp w9, #DPK_CYCLE
    b.ne 6f
    tst w28, #MOD_SHIFT
    mov w1, #1
    cneg w1, w1, ne
    bl cycle
    mov w27, #-2
    b 7f
6:  cmp w9, #DPK_SLIDER
    b.ne 61f
    STV w0, du_focus
    STV w0, du_drag
    bl slide
    b 7f
61: cmp w9, #DPK_BUTTON
    csel w27, w0, w27, eq
7:  add x20, x20, #DP_SIZE
    add w21, w21, #1
    b 3b
8:  cmn w27, #1
    b.eq 81f
    bl clack
    tbnz w27, #31, 98f
    mov w0, w27
    bl press
    b 98f
81: mov w0, #2                      ; a link in a text, without a sound
    bl hit
    cbz x0, 98f
    ldr w1, [x19, #DG_AFTER]
    bl act
98: mov w0, #1
99: LEAVE

; ---------------------------------------------------------------- drawing

.set LABEL, 2048
q_draw:
    ENTER LABEL + 16
    .set D_ITEM, LABEL              ; const SK* whose tooltip shows, or 0
    .set D_TIP, LABEL + 8           ; cstr
    LDV w9, du_warn
    cbnz w9, 99f
    LDV x9, du_wait
    cbnz x9, 80f
    LDV x9, du_dg
    cbz x9, 99f
    str xzr, [sp, #D_ITEM]
    str xzr, [sp, #D_TIP]
    bl lay
    mov x19, x0
    ldr x9, [x19, #DG_TITLE]
    ldr x0, [x9, #CT_TEXT]
    ldp w1, w2, [x19, #DG_TX]
    mov w3, #-1
    mov w4, #1
    bl _text_draw
    ldp w0, w1, [x19, #DG_WX]
    mov w2, #20
    mov w3, #20
    bl _gui_hover
    CSTR x9, "gui/sprites/dialog/warning_button"
    CSTR x10, "gui/sprites/dialog/warning_button_highlighted"
    cmp w0, #0
    csel x0, x10, x9, ne
    cset w28, ne
    bl _gui_tex
    ldp w1, w2, [x19, #DG_WX]
    mov w3, #20
    mov w4, #20
    mov w5, #-1
    bl _gui_sprite
    bl _gui_push
    ldp w0, w1, [x19, #DG_AX]
    ldp w2, w3, [x19, #DG_AW]
    bl _gui_clip
    ldr x20, [x19, #DG_PARTS]
    mov w21, #0
1:  ldr w9, [x19, #DG_NBODYPART]
    cmp w21, w9
    b.ne 2f
    bl _gui_pop                     ; the footer is not cut
2:  ldr w9, [x19, #DG_NPART]
    cmp w21, w9
    b.hs 40f
    ldp w9, w0, [x20, #DP_KIND]
    cmp w9, #DPK_SLIDER             ; one that is held follows the mouse
    b.ne 21f
    LDV w10, du_drag
    cmp w10, w0
    b.ne 21f
    bl at
    bl slide
21: bl at
    ldp w9, w0, [x20, #DP_KIND]
    ldr w10, [x19, #DG_NBODYPART]   ; what cannot be seen is not drawn
    cmp w21, w10
    b.hs 22f
    ldr w10, [x19, #DG_AY]
    add w11, w23, w25
    add w11, w11, #9
    cmp w11, w10
    b.lt 39f
    ldr w11, [x19, #DG_AH]
    add w10, w10, w11
    sub w11, w23, #9
    cmp w11, w10
    b.gt 39f
22: ADR x10, Lparts
    ldrsw x11, [x10, w9, uxtw #2]
    add x10, x10, x11
    br x10
.p2align 2
Lparts:
    .long 30f - Lparts, 31f - Lparts, 32f - Lparts, 33f - Lparts, 34f - Lparts, 35f - Lparts, 36f - Lparts
30: ldr x0, [x20, #DP_LINE]
    mov w1, w22
    mov w2, w23
    mov w3, #-1
    mov w4, #1
    bl _text_line
    b 39f
31: mov w27, w0
    bl field
    mov x26, x0
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _textedit_place
    mov x0, x26
    LDV w9, du_focus
    cmp w9, w27
    cset w1, eq
    bl _textedit_draw
    b 39f
32: bl input
    mov x27, x0
    ldr w9, [x27, #DI_VAL]
    CSTR x0, "gui/sprites/widget/checkbox"
    CSTR x10, "gui/sprites/widget/checkbox_highlighted"
    CSTR x11, "gui/sprites/widget/checkbox_selected"
    CSTR x12, "gui/sprites/widget/checkbox_selected_highlighted"
    cmp w26, #0
    csel x0, x10, x0, ne
    csel x11, x12, x11, ne
    cmp w9, #0
    csel x0, x11, x0, ne
    bl _gui_tex
    mov w1, w22
    mov w2, w23
    mov w3, #17
    mov w4, #17
    mov w5, #-1
    bl _gui_sprite
    ldr x9, [x27, #DI_LABEL]
    ldr x0, [x9, #CT_TEXT]
    add w1, w22, #21
    add w2, w23, #4
    MOV32 w3, 0xffe0e0e0
    mov w4, #1
    bl _text_draw
    b 39f
33: ldr x9, [x19, #DG_BTN]
    mov w10, #DB_SIZE
    umaddl x9, w0, w10, x9
    ldp x0, x10, [x9, #DB_LABEL]
    cbz w26, 331f
    cbz x10, 331f
    ldr x10, [x10, #CT_TEXT]
    str x10, [sp, #D_TIP]
331:cbz x0, 332f
    ldr x0, [x0, #CT_TEXT]
332:mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w25
    add w5, w26, #1
    bl _gui_button
    b 39f
34: bl input
    mov x1, sp
    mov x2, #LABEL
    bl _dlg_message
    mov x0, sp
    b 332b
35: LDV w9, du_drag
    cmp w9, w0
    csinc w26, w26, wzr, ne
    bl input
    ldr s8, [x0, #DI_VAL]
    mov x1, sp
    mov x2, #LABEL
    bl _dlg_message
    mov x0, sp
    mov w1, w22
    mov w2, w23
    mov w3, w24
    fmov s0, s8
    add w5, w26, #1
    bl _gui_slider
    b 39f
36: ldr x9, [x19, #DG_BODY]
    ubfiz x10, x0, #5, #32
    add x27, x9, x10
    ldr x0, [x27, #DY_ITEM]
    cbz x0, 39f
    ldr w9, [x27, #DY_FLAGS]
    tbz w9, #1, 361f
    cbz w26, 361f
    str x0, [sp, #D_ITEM]
361:mov w1, w22
    mov w2, w23
    bl _gui_item
    ldr w9, [x27, #DY_FLAGS]
    tbz w9, #0, 39f
    ldr x0, [x27, #DY_ITEM]
    mov w1, w22
    mov w2, w23
    movi d0, #0
    mov x3, #0
    bl _gui_item_marks
39: add x20, x20, #DP_SIZE
    add w21, w21, #1
    b 1b
40: ldr w3, [x19, #DG_CONTENT]
    ldr w9, [x19, #DG_AH]
    cmp w3, w9
    b.le 41f
    ldp w0, w1, [x19, #DG_AX]
    ldr w10, [x19, #DG_AW]
    add w0, w0, w10
    sub w0, w0, #6
    add w2, w1, w9
    LDV s0, du_scroll
    fcvtas w4, s0
    bl _gui_scrollbar
41: cbz w28, 42f
    CSTR x0, "menu.custom_screen_info.tooltip"
    bl _gui_tr
    str x0, [sp, #D_TIP]
42: ldr x0, [sp, #D_TIP]
    cbz x0, 43f
    bl _ui_tip
43: ldr x0, [sp, #D_ITEM]
    cbz x0, 44f
    mov x1, #0
    bl _ui_item_tip
44: mov w0, #1
    bl hit
    bl _ui_link_tip
    b 99f

80: ; WaitingForResponseScreen
    CSTR x0, "gui.waitingForResponse.title"
    bl _gui_tr
    mov x19, x0
    bl _text_width
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    sub w1, w10, w0
    mov w12, #2
    sdiv w1, w1, w12
    sub w2, w11, #53
    sdiv w2, w2, w12
    add w2, w2, #12
    mov x0, x19
    mov w3, #-1
    mov w4, #1
    bl _text_draw
    bl waits
    cbz w0, 99f
    mov w20, w0
    cmp w0, #5
    b.eq 81f
    mov w9, #'5'
    sub w9, w9, w0
    str x9, [sp, #D_TIP]            ; the seconds left
    CSTR x0, "gui.waitingForResponse.button.inactive"
    bl _gui_tr
    mov x2, x0
    add x9, sp, #D_TIP
    str x9, [sp, #D_ITEM]
    mov x0, sp
    mov x1, #LABEL
    add x3, sp, #D_ITEM
    mov w4, #1
    bl _gui_fmt
    mov x19, sp
    mov w21, #0
    b 82f
81: CSTR x0, "gui.back"
    bl _gui_tr
    mov x19, x0
    bl spot
    bl _gui_hover
    add w21, w0, #1
82: bl spot
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, w0
    mov x0, x19
    mov w5, w21
    bl _gui_button
99: mov w0, #0
    LEAVE
