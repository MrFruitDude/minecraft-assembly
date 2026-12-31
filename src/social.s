; The Social Interactions screen: the players of the server in three tabs, a search box, and a button for each that hides or
; shows what they say. The same as social_screen.rs and game/network/social.rs of Horizon.
;   _soc_show()                  opens it, from the game or over the pause menu
;   _soc_key()                   the key for it: opens it on a server, else says why not above the hotbar
;   _soc_ui(w0 DQ_*, w1, w2, s0) -> w0   the screen, through _dlgui while _soc_open is 1 and no dialog is there
;   _soc_gone()                  something else closed the screen
;   _soc_drops(w0 PC_*, cstr text, const u64 uuid[2] or 0) -> w0 1 when this chat line is from somebody hidden
; Hidden players stay so until the program ends. Not as in Horizon: the players somebody has blocked in their account are not
; asked for, so that tab is empty; no narrator; not for one's own world when it is open to the LAN. Names compare without
; regard to case only in ASCII. Main thread.
.include "macros.inc"
.include "contract.inc"
.include "ui.inc"
.include "dialog.inc"

.set GU_W, 32                       ; gui.s
.set GU_H, 36
.set GU_MX, 40
.set GU_NOW, 48
.set VK_ESC, 53
.set MOD_SHIFT, 1
.set PI_UUID, 8                     ; play.s
.set PI_NAME, 24
.set PI_LISTED, 88
.set PC_SYSTEM, 0
.set PC_DISGUISED, 2
.set TE_SINCE, 48                   ; text.s
.set TE_SIZE, 64
.set TF_SHADOW, 1
.set TF_ITALIC, 4
.set LIST, 88                       ; the list's top
.set ROW, 36
.set FIND_MAX, 16
.set NAME_CAP, 56

; SE: a player
.set SE_UUID, 0                     ; u64[2]
.set SE_NAME, 16                    ; utf-8
.set SE_FLAGS, 72                   ; u32 SF_*
.set SE_SIZE, 80
.set SF_HIDDEN, 1
.set SF_GONE, 2                     ; not on the server any more
.set SF_ME, 4

.comm _soc_open, 4, 2
.zerofill __DATA,__bss,so_rows,8,3          ; SE of the page
.zerofill __DATA,__bss,so_cap,4,2
.zerofill __DATA,__bss,so_n,4,2
.zerofill __DATA,__bss,so_hid,8,3           ; SE of the hidden ones
.zerofill __DATA,__bss,so_hcap,4,2
.zerofill __DATA,__bss,so_hn,4,2
.zerofill __DATA,__bss,so_online,4,2
.zerofill __DATA,__bss,so_page,4,2          ; 0 all, 1 hidden, 2 blocked
.zerofill __DATA,__bss,so_scroll,4,2        ; f32
.zerofill __DATA,__bss,so_me,16,3
.zerofill __DATA,__bss,so_te,TE_SIZE,3
.zerofill __DATA,__bss,so_find,4*FIND_MAX+8,3
.zerofill __DATA,__bss,so_tip,24,3          ; whose button the mouse is on, and which: 0 = none
.zerofill __DATA,__bss,so_since,8,3         ; since when, ns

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
FN _soc_show
    ENTER
    STV wzr, so_page
    STV wzr, so_scroll
    ADR x9, so_tip
    str wzr, [x9, #16]
    ADR x0, so_te
    ADR x1, so_find
    mov w2, #FIND_MAX
    mov w3, #0
    mov w4, #74
    mov w5, #200
    mov w6, #15
    mov w7, #1|4                    ; bordered, white
    bl _textedit_init
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    ADR x10, so_te
    str x9, [x10, #TE_SINCE]
    mov w9, #1
    STV w9, _soc_open
    bl _dlgui_open
    LEAVE

FN _soc_key
    ADR x9, _ui
    ldr w9, [x9, #UI_FLAGS]
    tst w9, #UF_SERVER
    b.eq 1f
    b _soc_show
1:  ENTER
    CSTR x0, "multiplayer.socialInteractions.not_available"
    bl _gui_tr
    bl _ui_action
    LEAVE

FN _soc_gone
    STV wzr, _soc_open
    ret

; ---------------------------------------------------------------- the players

; room(SE **list, u32 *cap, w2 n) -> x0 place number n, or 0
room:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr x0, [x19]
    ldr w9, [x20]
    cmp w21, w9
    b.lo 1f
    lsl w9, w9, #1
    mov w10, #32
    cmp w9, w10
    csel w22, w9, w10, hi
    mov w10, #SE_SIZE
    umull x1, w22, w10
    bl _realloc
    cbz x0, 9f
    str x0, [x19]
    str w22, [x20]
1:  mov w10, #SE_SIZE
    umaddl x0, w21, w10, x0
9:  LEAVE

; hid(const u64 uuid[2]) -> x0 SE* among the hidden ones, or 0. Leaf, x9-x15
hid:
    ldp x9, x10, [x0]
    LDV x0, so_hid
    LDV w11, so_hn
1:  cbz w11, 2f
    ldp x12, x13, [x0, #SE_UUID]
    cmp x12, x9
    ccmp x13, x10, #0, eq
    b.eq 3f
    add x0, x0, #SE_SIZE
    sub w11, w11, #1
    b 1b
2:  mov x0, #0
3:  ret

; add(const u64 uuid[2], cstr name, w2 SF_*): a row, when the search lets it through
add:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ADR x1, so_find
    ldrb w9, [x1]
    cbz w9, 1f
    mov x0, x20
    bl _strcasestr
    cbz x0, 9f
1:  ADR x0, so_rows
    ADR x1, so_cap
    LDV w2, so_n
    bl room
    cbz x0, 9f
    mov x22, x0
    ldp x9, x10, [x19]
    stp x9, x10, [x22, #SE_UUID]
    ADR x11, so_me
    ldp x12, x13, [x11]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    orr w11, w21, #SF_ME
    csel w21, w11, w21, eq
    str w21, [x22, #SE_FLAGS]
    add x0, x22, #SE_NAME
    mov x1, x20
    mov x2, #NAME_CAP
    bl _strlcpy
    LDV w9, so_n
    add w9, w9, #1
    STV w9, so_n
9:  LEAVE

one:                                ; (ctx, PI*)
    ENTER
    mov x19, x1
    ldr w9, [x19, #PI_LISTED]
    cbz w9, 9f
    LDV w9, so_online
    add w9, w9, #1
    STV w9, so_online
    add x0, x19, #PI_UUID
    bl hid
    mov x20, x0
    cbz x0, 1f
    add x0, x20, #SE_NAME           ; the name it has now stays when the player goes
    add x1, x19, #PI_NAME
    mov x2, #NAME_CAP
    bl _strlcpy
1:  LDV w9, so_page
    cmp w9, #1
    b.hi 9f
    cset w2, eq
    cmp x20, #0
    cset w10, ne
    cmp w2, w10                     ; the second page has only the hidden ones
    b.hi 9f
    mov w2, w10
    add x0, x19, #PI_UUID
    add x1, x19, #PI_NAME
    bl add
9:  LEAVE

; plain(SE*) -> w0 1 when the name starts with a letter, a digit or _. Leaf, w9 w10
plain:
    ldrb w9, [x0, #SE_NAME]
    mov w0, #1
    cmp w9, #'_'
    b.eq 1f
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 1f
    orr w10, w9, #0x20
    sub w10, w10, #'a'
    cmp w10, #26
    cset w0, lo
1:  ret
; order(SE*, SE*) -> w0: oneself, the plain names, the others, each by name
order:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #SE_FLAGS]
    ldr w10, [x20, #SE_FLAGS]
    and w9, w9, #SF_ME
    and w10, w10, #SF_ME
    subs w0, w10, w9
    b.ne 9f
    mov x0, x20
    bl plain
    mov w21, w0
    mov x0, x19
    bl plain
    subs w0, w21, w0
    b.ne 9f
    add x0, x19, #SE_NAME
    add x1, x20, #SE_NAME
    bl _strcasecmp
    cbnz w0, 9f
    ldp x9, x10, [x19, #SE_UUID]    ; always the same order
    ldp x11, x12, [x20, #SE_UUID]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.eq 9f
    cmp x9, x11
    b.ne 1f
    cmp x10, x12
1:  mov w0, #1
    cneg w0, w0, lo
9:  LEAVE

; collect(): the rows of the page as the server has them now, and the scroll within them
collect:
    ENTER 16
    STV wzr, so_n
    STV wzr, so_online
    stp xzr, xzr, [sp]
    mov x0, sp
    bl _net_uuid
    ldp x9, x10, [sp]
    rev x9, x9
    rev x10, x10
    ADR x11, so_me
    stp x9, x10, [x11]
    ADR x0, one
    mov x1, #0
    bl _play_info_each
    LDV w9, so_page
    cmp w9, #1
    b.ne 3f
    LDV x19, so_hid                 ; and those who left
    LDV w20, so_hn
1:  cbz w20, 3f
    add x0, x19, #SE_UUID
    bl _play_info
    cbz x0, 2f
    ldr w9, [x0, #PI_LISTED]
    cbnz w9, 21f
2:  add x0, x19, #SE_UUID
    add x1, x19, #SE_NAME
    mov w2, #SF_HIDDEN|SF_GONE
    bl add
21: add x19, x19, #SE_SIZE
    sub w20, w20, #1
    b 1b
3:  LDV w1, so_n
    cmp w1, #2
    b.lo 4f
    LDV x0, so_rows
    mov x2, #SE_SIZE
    ADR x3, order
    bl _qsort
4:  bl geo
    LDV w9, so_n
    mov w10, #ROW
    mov w11, #4+LIST
    madd w9, w9, w10, w11
    subs w9, w9, w1
    csel w9, w9, wzr, gt
    scvtf s1, w9
    LDV s0, so_scroll
    fmin s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    STV s0, so_scroll
    LEAVE

; geo() -> w0 left edge of the rows, w1 end of the list, w2 w3 the screen. Leaf, x9
geo:
    ADR x9, _gui
    ldp w2, w3, [x9, #GU_W]
    sub w0, w2, #220
    asr w0, w0, #1
    sub w1, w3, #144
    mov w9, #52
    cmp w1, w9
    csel w1, w1, w9, gt
    add w1, w1, #72
    ret

; row(w0 number) -> x0 SE*, w1 its top, w2 1 when it is seen. Leaf, but for w9-w11
row:
    LDV s0, so_scroll
    fcvtas w9, s0
    mov w10, #ROW
    mov w11, #LIST+2
    sub w11, w11, w9
    madd w1, w0, w10, w11
    LDV x9, so_rows
    mov w10, #SE_SIZE
    umaddl x10, w0, w10, x9
    ADR x9, _gui
    ldr w2, [x9, #GU_H]
    sub w2, w2, #144
    mov w9, #52
    cmp w2, w9
    csel w2, w2, w9, gt
    add w2, w2, #72
    cmp w1, w2
    mov w9, #LIST+4-ROW
    ccmp w1, w9, #4, lt
    cset w2, gt
    mov x0, x10
    ret

; under() -> x0 the SE* whose button the mouse is on, or 0, w1 1 its hide button, 2 the one to report
under:
    ENTER
    bl geo
    mov w19, w0
    sub w3, w1, #LIST
    mov w0, #0
    mov w1, #LIST
    bl _gui_hover
    cbz w0, 9f
    mov w20, #0
1:  LDV w9, so_n
    cmp w20, w9
    b.hs 8f
    mov w0, w20
    add w20, w20, #1
    bl row
    cbz w2, 1b
    mov x21, x0
    add w22, w1, #8
    ldr w9, [x21, #SE_FLAGS]
    tbnz w9, #2, 1b
    mov w23, #1
    add w0, w19, #170
2:  mov w1, w22
    mov w2, #20
    mov w3, #20
    bl _gui_hover
    cbnz w0, 3f
    cmp w23, #2
    b.eq 1b
    mov w23, #2
    add w0, w19, #194
    b 2b
3:  mov x0, x21
    mov w1, w23
    LEAVE
8:  mov x0, #0
9:  mov w1, #0
    LEAVE

; ---------------------------------------------------------------- the screen

FN _soc_ui
    cmp w0, #DQ_DRAW
    b.eq draw
    cmp w0, #DQ_DOWN
    b.eq down
    cmp w0, #DQ_WHEEL
    b.eq wheel
    cmp w0, #DQ_KEY
    b.eq key
    cmp w0, #DQ_CHAR
    b.eq char
    mov w0, #0                      ; a server's world goes on
    ret

wheel:
    ENTER
    fmov s1, #18.0
    LDV s2, so_scroll
    fmsub s0, s0, s1, s2
    STV s0, so_scroll
    bl collect
    mov w0, #1
    LEAVE
key:
    ENTER
    cmp w1, #VK_ESC
    b.ne 1f
    bl _soc_gone                    ; _dlgui closes the screen in the next frame
    b 9f
1:  ADR x0, so_te
    bl _textedit_key
    STV wzr, so_scroll
9:  mov w0, #1
    LEAVE
char:
    ENTER
    ADR x0, so_te
    bl _textedit_char
    STV wzr, so_scroll
    mov w0, #1
    LEAVE

; place(): the search box, for the window as it is
place:
    ADR x9, _gui
    ldr w1, [x9, #GU_W]
    sub w1, w1, #238
    asr w1, w1, #1
    add w1, w1, #28
    ADR x0, so_te
    mov w2, #74
    mov w3, #200
    b _textedit_place

.set SOC_BUF, 1024
draw:
    ENTER SOC_BUF
    bl collect
    bl place
    bl geo
    mov w19, w0                     ; left
    mov w20, w1                     ; end
    mov w27, w2
    mov w28, w3
    sub w21, w27, #238
    asr w21, w21, #1                ; margin
    CSTR x0, "gui/sprites/social_interactions/background"
    bl _gui_tex
    add w1, w21, #3
    mov w2, #64
    mov w3, #236
    sub w4, w20, #72-16
    mov w5, #-1
    bl _gui_sprite
    CSTR x0, "gui/sprites/icon/search"
    bl _gui_tex
    add w1, w21, #13
    mov w2, #76
    mov w3, #12
    mov w4, #12
    mov w5, #-1
    bl _gui_sprite
    CSTR x0, "gui.socialInteractions.title"
    bl _gui_tr
    mov x22, x0
    bl _text_width
    sub w1, w27, w0
    asr w1, w1, #1
    mov x0, x22
    mov w2, #15
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
    ; where one is, and how many are there
    LDV w9, so_online
    str x9, [sp]
    add x0, sp, #32
    mov x1, #16
    CSTR x2, "%u"
    bl _snprintf
    CSTR x0, "gui.socialInteractions.server_label.single"
    CSTR x1, "gui.socialInteractions.server_label.multiple"
    LDV w9, so_online
    cmp w9, #1
    csel x0, x1, x0, hi
    bl _gui_tr
    mov x2, x0
    ADR x9, _cdt_addr
    add x10, sp, #32
    stp x9, x10, [sp, #16]
    add x0, sp, #64
    mov x1, #SOC_BUF-64
    add x3, sp, #16
    mov w4, #2
    bl _gui_fmt
    add x0, sp, #64
    add w1, w21, #8
    mov w2, #35
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
    ; the tabs
    mov w22, #0
1:  mov w0, w22
    bl tab_key
    bl _gui_tr
    mov x23, x0
    LDV w9, so_page
    cmp w9, w22
    b.ne 2f
    add x0, sp, #64
    CSTR x1, "\302\247n"
    mov x2, #256
    bl _strlcpy
    add x0, sp, #64
    mov x1, x23
    mov x2, #256
    bl _strlcat
    add x23, sp, #64
2:  mov w0, w22
    bl on_tab
    add w5, w0, #1
    mov x0, x23
    mov w9, #74
    madd w1, w22, w9, w19
    mov w2, #45
    mov w3, #73
    mov w4, #20
    bl _gui_button
    add w22, w22, #1
    cmp w22, #3
    b.lo 1b
    ADR x0, so_te
    mov w1, #1
    bl _textedit_draw
    ; the rows
    bl _gui_push
    mov w0, #0
    mov w1, #LIST+4
    mov w2, w27
    sub w3, w20, #LIST+4
    bl _gui_clip
    mov w22, #0
3:  LDV w9, so_n
    cmp w22, w9
    b.hs 4f
    mov w0, w22
    add w22, w22, #1
    bl row
    cbz w2, 3b
    mov w2, w19
    bl player
    b 3b
4:  bl _gui_pop
    LDV w9, so_n
    mov w10, #ROW
    mov w11, #4
    madd w3, w9, w10, w11
    sub w9, w20, #LIST
    cmp w3, w9
    b.le 5f
    LDV s0, so_scroll
    fcvtas w4, s0
    add w0, w19, #228
    mov w1, #LIST
    mov w2, w20
    bl _gui_scrollbar
5:  CSTR x0, "gui.done"
    bl _gui_tr
    mov x23, x0
    bl on_done
    add w5, w0, #1
    mov x0, x23
    asr w1, w27, #1
    sub w1, w1, #100
    sub w2, w28, #27
    mov w3, #200
    mov w4, #20
    bl _gui_button
    LDV w9, so_n
    cbnz w9, 6f
    CSTR x0, "gui.socialInteractions.search_empty"
    ADR x9, so_find
    ldrb w9, [x9]
    cbnz w9, 51f
    CSTR x0, "gui.socialInteractions.empty_hidden"
    LDV w9, so_page
    cbz w9, 6f
    cmp w9, #1
    b.eq 51f
    CSTR x0, "gui.socialInteractions.empty_blocked"
51: bl _gui_tr
    mov x23, x0
    bl _text_width
    sub w1, w27, w0
    asr w1, w1, #1
    mov x0, x23
    add w2, w20, #72
    asr w2, w2, #1
    MOV32 w3, 0xffaaaaaa
    mov w4, #TF_SHADOW
    bl _text_draw
6:  bl tooltip
    mov w0, #0
    LEAVE

tab_key:                            ; (w0 tab) -> x0 cstr. Leaf
    CSTR x9, "gui.socialInteractions.tab_all"
    CSTR x10, "gui.socialInteractions.tab_hidden"
    CSTR x11, "gui.socialInteractions.tab_blocked"
    cmp w0, #1
    csel x0, x9, x10, lo
    csel x0, x11, x0, hi
    ret
on_tab:                             ; (w0 tab) -> w0. No frame
    ADR x9, _gui
    ldr w9, [x9, #GU_W]
    sub w9, w9, #220
    asr w9, w9, #1
    mov w10, #74
    madd w0, w0, w10, w9
    mov w1, #45
    mov w2, #73
    mov w3, #20
    b _gui_hover
on_done:
    ADR x9, _gui
    ldp w0, w1, [x9, #GU_W]
    asr w0, w0, #1
    sub w0, w0, #100
    sub w1, w1, #27
    mov w2, #200
    mov w3, #20
    b _gui_hover

; player(SE*, w1 y, w2 left edge): one row
player:
    ENTER
    mov x19, x0
    mov w20, w1
    add w21, w2, #2
    ldr w22, [x19, #SE_FLAGS]
    mov x23, #0
    ands w9, w22, #SF_HIDDEN|SF_GONE
    b.eq 1f
    CSTR x0, "gui.socialInteractions.status_hidden"
    CSTR x1, "gui.socialInteractions.status_offline"
    CSTR x2, "gui.socialInteractions.status_hidden_offline"
    cmp w9, #SF_GONE
    csel x0, x1, x0, eq
    csel x0, x2, x0, hi
    bl _gui_tr
    mov x23, x0
1:  mov w0, w21
    mov w1, w20
    mov w2, #216
    mov w3, #32
    MOV32 w4, 0xff4a4a4a
    MOV32 w5, 0xff303030
    cmp x23, #0
    csel w4, w5, w4, ne
    bl _gui_fill
    add x0, x19, #SE_UUID
    add w1, w21, #4
    add w2, w20, #4
    mov w3, #24
    mov w4, #-1
    mov w5, #1
    bl _tab_face
    tbz w22, #1, 2f
    add w0, w21, #4
    add w1, w20, #4
    mov w2, #24
    mov w3, #24
    MOV32 w4, 0xbe000000
    bl _gui_fill
2:  add x0, x19, #SE_NAME
    add w1, w21, #32
    mov w9, #11
    mov w10, #7
    cmp x23, #0
    csel w9, w9, w10, eq
    add w2, w20, w9
    mov w3, #-1
    mov w4, #0
    bl _text_draw
    cbz x23, 3f
    mov x0, x23
    add w1, w21, #32
    add w2, w20, #19
    MOV32 w3, 0x8cffffff
    mov w4, #TF_ITALIC
    bl _text_draw
3:  tbnz w22, #2, 9f
    add w0, w21, #168
    add w1, w20, #8
    mov w2, #20
    mov w3, #20
    bl _gui_hover
    CSTR x1, "gui/sprites/social_interactions/mute_button"
    CSTR x2, "gui/sprites/social_interactions/mute_button_highlighted"
    CSTR x3, "gui/sprites/social_interactions/unmute_button"
    CSTR x4, "gui/sprites/social_interactions/unmute_button_highlighted"
    cmp w0, #0
    csel x1, x2, x1, ne
    csel x3, x4, x3, ne
    tst w22, #SF_HIDDEN
    csel x0, x3, x1, ne
    add w1, w21, #168
    bl button
    CSTR x0, "gui/sprites/social_interactions/report_button_disabled"
    add w1, w21, #192
    bl button
9:  LEAVE
button:                             ; (cstr, w1 x), with player's w20
    ENTER
    mov w19, w1
    bl _gui_tex
    mov w1, w19
    add w2, w20, #8
    mov w3, #20
    mov w4, #20
    mov w5, #-1
    bl _gui_sprite
    LEAVE

; tooltip(): that of a row's button, once the mouse has been on it for half a second
tooltip:
    ENTER
    bl under
    ADR x19, so_tip
    cbnz x0, 1f
    str wzr, [x19, #16]
    b 9f
1:  ldr w9, [x0, #SE_FLAGS]
    and w9, w9, #SF_HIDDEN
    add w20, w1, w9, lsl #2         ; 1 hide, 5 show, 2 or 6 report
    tst w1, #2
    mov w9, #2
    csel w20, w9, w20, ne
    ldp x9, x10, [x0, #SE_UUID]
    ldp x11, x12, [x19]
    ldr w13, [x19, #16]
    ADR x14, _gui
    ldr x21, [x14, #GU_NOW]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ccmp w20, w13, #0, eq
    b.eq 2f
    stp x9, x10, [x19]
    str w20, [x19, #16]
    STV x21, so_since
    b 9f
2:  LDV x9, so_since
    sub x9, x21, x9
    MOV32 w10, 500000000
    cmp x9, x10
    b.ls 9f
    CSTR x0, "gui.socialInteractions.tooltip.report.disabled"
    CSTR x1, "gui.socialInteractions.tooltip.hide"
    CSTR x2, "gui.socialInteractions.tooltip.show"
    cmp w20, #2
    csel x0, x1, x0, lo
    csel x0, x2, x0, hi
    bl _gui_tr
    bl _ui_tip
9:  LEAVE

down:
    ENTER
    mov w19, w1
    bl collect
    bl place
    mov w1, #74                     ; the search box first
    mov w2, #200
    mov w3, #15
    ADR x10, _gui
    ldr w0, [x10, #GU_W]
    sub w0, w0, #238
    asr w0, w0, #1
    add w0, w0, #28
    bl _gui_hover
    cbz w0, 1f
    ADR x0, so_te
    ADR x9, _gui
    ldr w1, [x9, #GU_MX]
    tst w19, #MOD_SHIFT
    cset w2, ne
    bl _textedit_click
    b 9f
1:  mov w20, #0
2:  mov w0, w20
    bl on_tab
    cbz w0, 3f
    STV w20, so_page
    STV wzr, so_scroll
    bl clack
    b 9f
3:  add w20, w20, #1
    cmp w20, #3
    b.lo 2b
    bl on_done
    cbz w0, 4f
    bl clack
    bl _soc_gone
    b 9f
4:  bl under
    cmp w1, #1
    b.ne 9f
    mov x20, x0
    bl clack
    mov x0, x20
    bl toggle
9:  mov w0, #1
    LEAVE

; toggle(SE* of a row): hides the player, or shows them again, and says so in the chat
toggle:
    ENTER SOC_BUF
    mov x19, x0
    CSTR x21, "gui.socialInteractions.shown_in_chat"
    add x0, x19, #SE_UUID
    bl hid
    cbz x0, 1f
    LDV w9, so_hn                   ; the last one takes the place
    sub w9, w9, #1
    STV w9, so_hn
    LDV x10, so_hid
    mov w11, #SE_SIZE
    umaddl x1, w9, w11, x10
    cmp x0, x1
    b.eq 2f
    mov x2, #SE_SIZE
    bl _memcpy
    b 2f
1:  CSTR x21, "gui.socialInteractions.hidden_in_chat"
    ADR x0, so_hid
    ADR x1, so_hcap
    LDV w2, so_hn
    bl room
    cbz x0, 9f
    mov x1, x19
    mov x2, #SE_SIZE
    bl _memcpy
    LDV w9, so_hn
    add w9, w9, #1
    STV w9, so_hn
2:  add x9, x19, #SE_NAME
    str x9, [sp]
    mov x0, x21
    bl _gui_tr
    mov x2, x0
    add x0, sp, #16
    mov x1, #SOC_BUF-16
    mov x3, sp
    mov w4, #1
    bl _gui_fmt
    add x0, sp, #16
    mov w1, #1
    bl _ui_chat
9:  LEAVE

; clack(): the sound of a button
clack:
    ADR x9, _ui
    ldr x9, [x9, #UI_ACTION]
    cbz x9, 1f
    mov w0, #UA_CLICK
    br x9
1:  ret

; ---------------------------------------------------------------- the chat

FN _soc_drops
    LDV w9, so_hn
    cbz w9, 1f
    cbz w0, 2f
    cmp w0, #PC_DISGUISED
    b.eq 1f
    cbz x2, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x2
    bl hid
    cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret
2:  ENTER 128                       ; a line of the server's own: the name between < and >
    mov x19, x1
    CSTR x0, "hideMatchedNames"
    bl _cl_opt_i
    cbz w0, 9f
    mov w10, #-1                    ; how long the name is, -1 before the <
    mov x11, sp
3:  ldrb w9, [x19], #1
    cbz w9, 8f
    cmp w9, #0xc2                   ; a section sign and what follows it are no text
    b.ne 4f
    ldrb w12, [x19]
    cmp w12, #0xa7
    b.ne 4f
    ldrb w12, [x19, #1]
    cbz w12, 8f
    add x19, x19, #2
    b 3b
4:  tbz w10, #31, 5f
    cmp w9, #'<'
    csel w10, w10, wzr, ne
    b 3b
5:  cmp w9, #'>'
    b.eq 6f
    cmp w10, #120
    b.hs 8f
    strb w9, [x11, w10, uxtw]
    add w10, w10, #1
    b 3b
6:  strb wzr, [x11, w10, uxtw]
    LDV x20, so_hid
    LDV w21, so_hn
7:  cbz w21, 8f
    mov x0, sp
    add x1, x20, #SE_NAME
    bl _strcmp
    cbz w0, 71f
    add x20, x20, #SE_SIZE
    sub w21, w21, #1
    b 7b
71: mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE
