; complink.s: what lies under the mouse in a line of text: hover_event and click_event of a component
; Horizon: horizon-client-core/src/text.rs (Style, ClickEvent, HoverEvent), horizon-client/src/game/interface/chat.rs
; (chat_click, entity_tooltip_lines)
;   _link_at(const u8 *tag, x1 len, x2 at, LK *out) -> w0 1 a hover, 2 a click, 3 both, 0 nothing
;       tag, len: the component as in a packet. at: the byte in its text without section-sign codes
;       + 4 in the result: an insertion. It and what a click carries as NBT stand in _link_extra (LX_*)
; What LK and _link_extra point to is valid until the next call. Main thread. Nothing here opens or runs anything.
; A path (open_file) is never handed out: only the game's own messages may have one, and none does. A link must begin
; with http:// or https://. The old names clickEvent and hoverEvent, with `value` or `contents`, are read as well.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "score.inc"

.set LK_HOVER, 0            ; u32 LKH_*
.set LK_CLICK, 4            ; u32 LKC_*
.set LK_HTEXT, 8            ; cstr with codes, perhaps in several lines: LKH_TEXT, LKH_ENTITY
.set LK_ITEM, 16            ; const SK*: LKH_ITEM
.set LK_CTEXT, 24           ; cstr: the link, command or text of the click
.set LK_SIZE, 32
.set LKH_TEXT, 1
.set LKH_ITEM, 2
.set LKH_ENTITY, 3          ; vanilla shows it only with advanced tooltips (F3 + H)
.set LKC_URL, 1             ; ask before it is opened
.set LKC_RUN, 2             ; a command, perhaps with a slash; not kept in the history
.set LKC_SUGGEST, 3         ; into the text field, in place of what is there
.set LKC_COPY, 4            ; to the clipboard
.set LKC_PAGE, 5            ; to a page of the book: its number from 1, as text
.set LKC_DIALOG, 6          ; LX_TAG: a dialog, or a string: its id. dialog.s _dlg_show_ref
.set LKC_CUSTOM, 7          ; to the server: the text is an identifier, LX_TAG what goes with it, or 0. dialog.s _dlg_custom
.set LX_INSERT, 0           ; cstr or 0: Shift and a click put it into the chat's field, and no click counts then
.set LX_TAG, 8              ; const u8* or 0: a tag as in a packet, its type and its payload
.set LX_TAGLEN, 16          ; u32
.set LX_SIZE, 24
.set LKC_PAGE, 5            ; to a page of the book: its number from 1, as text

.set TEXTCAP, 8192
.set RB_SIZE, 32
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48

.zerofill __DATA,__bss,lk_text,TEXTCAP,3
.zerofill __DATA,__bss,lk_hover,TEXTCAP,3
.zerofill __DATA,__bss,lk_click,TEXTCAP,3
.zerofill __DATA,__bss,lk_item,SK_SIZE,3
.zerofill __DATA,__bss,lk_insert,TEXTCAP,3
.globl _link_extra
.zerofill __DATA,__common,_link_extra,LX_SIZE,3
.section __TEXT,__cstring,cstring_literals
La0: .asciz "open_url"
La1: .asciz "run_command"
La2: .asciz "suggest_command"
La3: .asciz "copy_to_clipboard"
La4: .asciz "change_page"
La5: .asciz "show_dialog"
La6: .asciz "custom"
Lf0: .asciz "url"
Lf1: .asciz "command"
Lf3: .asciz "value"
Lf4: .asciz "page"
Lf5: .asciz "dialog"
Lf6: .asciz "id"
.section __DATA,__const
.p2align 3
; action, its field and the field's old name; in the order of LKC_*
Lclicks: .quad La0, Lf0, Lf3,  La1, Lf1, Lf3,  La2, Lf1, Lf3,  La3, Lf3, 0,  La4, Lf4, Lf3,  La5, Lf5, 0,  La6, Lf6, 0,  0
.text
.p2align 2

FN _link_at
    ENTER RB_SIZE + 4*NV_SIZE
    .set L_NV, RB_SIZE              ; the component
    .set L_EV, RB_SIZE + NV_SIZE    ; its two events and its insertion
    mov x19, x3
    mov x20, x2
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    ADR x21, _link_extra
    ldr x22, [x21, #LX_TAG]
    stp xzr, xzr, [x21, #LX_INSERT]
    str xzr, [x21, #LX_TAGLEN]
    str wzr, [sp, #L_EV + 2*NV_SIZE + NV_TYPE]
    mov x23, x1
    mov x24, x0
    mov x0, x22
    bl _free
    mov x0, x24
    mov x1, x23
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nb_init
    mov x0, sp
    add x1, sp, #L_NV
    bl _nb_nbt_trusted
    cbz w0, 9f
    ; codes that stand in the text itself are not counted by the caller
    ADR x0, lk_text
    mov x1, #TEXTCAP
    add x2, sp, #L_NV
    mov x3, #0
    mov w4, #0
    bl _nb_text
    ADR x9, lk_text
    mov x10, x9
1:  ldrb w11, [x9]
    cbz w11, 9f                     ; behind the end
    cmp w11, #0xc2
    b.ne 2f
    ldrb w12, [x9, #1]
    cmp w12, #0xa7
    b.ne 2f
    ldrb w12, [x9, #2]!
    cbz w12, 9f
    add x9, x9, #1
    b 1b
2:  cbz x20, 3f
    sub x20, x20, #1
    add x9, x9, #1
    b 1b
3:  sub x3, x9, x10
    mov x0, x10
    mov x1, #TEXTCAP
    add x2, sp, #L_NV
    add x4, sp, #L_EV
    bl _nb_text_at
    cbz w0, 9f
    ldr w9, [sp, #L_EV + NV_TYPE]
    cmp w9, #10
    b.ne 4f
    add x0, sp, #L_EV
    bl Lhover
4:  ldr w9, [sp, #L_EV + NV_SIZE + NV_TYPE]
    cmp w9, #10
    b.ne 5f
    add x0, sp, #L_EV + NV_SIZE
    bl Lclick
5:  add x0, sp, #L_EV + 2*NV_SIZE
    ADR x1, lk_insert
    mov x2, #TEXTCAP
    bl _nbtr_str
    tbnz x0, #63, 6f
    ADR x9, lk_insert
    str x9, [x21, #LX_INSERT]
6:  ldp w9, w10, [x19]
    cmp w9, #0
    cset w0, ne
    cmp w10, #0
    cset w9, ne
    orr w0, w0, w9, lsl #1
    ldr x9, [x21, #LX_INSERT]
    cmp x9, #0
    cset w9, ne
    orr w0, w0, w9, lsl #2
    LEAVE
9:  mov w0, #0
    LEAVE

; Lclick(x19 LK*, x0 const NV *event)
Lclick:
    ENTER NV_SIZE
    mov x20, x0
    mov x0, sp
    mov x1, x20
    CSTR x2, "action"
    bl _nbtr_get
    cmp w0, #8
    b.ne 9f
    ADR x21, Lclicks
    mov w22, #0
1:  ldr x1, [x21]
    cbz x1, 9f
    add w22, w22, #1
    mov x0, sp
    bl _nbtr_is
    cbnz w0, 2f
    add x21, x21, #24
    b 1b
2:  str wzr, [sp, #NV_TYPE]
    mov x0, sp
    mov x1, x20
    ldr x2, [x21, #8]
    bl _nbtr_get
    cmp w22, #LKC_DIALOG
    b.eq 6f
    cmp w22, #LKC_PAGE
    b.eq 4f
    cmp w0, #8
    b.eq 21f
    ldr x2, [x21, #16]
    cbz x2, 9f
    mov x0, sp
    mov x1, x20
    bl _nbtr_get
    cmp w0, #8
    b.ne 9f
21: mov x0, sp
    ADR x1, lk_click
    mov x2, #TEXTCAP
    bl _nbtr_str
    tbnz x0, #63, 9f
    cmp w22, #LKC_CUSTOM
    b.eq 7f
    cmp w22, #LKC_URL
    b.ne 3f
    ADR x0, lk_click
    CSTR x1, "http://"
    mov x2, #7
    bl _strncasecmp
    cbz w0, 3f
    ADR x0, lk_click
    CSTR x1, "https://"
    mov x2, #8
    bl _strncasecmp
    cbnz w0, 9f
3:  str w22, [x19, #LK_CLICK]
    ADR x9, lk_click
    str x9, [x19, #LK_CTEXT]
9:  LEAVE
4:  sub w9, w0, #1                  ; a page: a whole number, or the old field with one, also as text
    cmp w9, #4
    b.lo 41f
    mov x0, sp
    mov x1, x20
    ldr x2, [x21, #16]
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #4
    b.lo 41f
    cmp w0, #8
    b.ne 9b
    mov x0, sp
    ADR x1, lk_click
    mov x2, #64
    bl _nbtr_str
    cmp x0, #1
    b.lt 9b
    ADR x9, lk_click                ; a sign and digits, nothing else
    ldrb w10, [x9]
    cmp w10, #'+'
    cinc x9, x9, eq
    mov x1, #0
    ldrb w10, [x9]
    cbz w10, 9b
40: ldrb w10, [x9], #1
    cbz w10, 42f
    sub w10, w10, #'0'
    cmp w10, #9
    b.hi 9b
    add x1, x1, x1, lsl #2
    add x1, x10, x1, lsl #1
    lsr x10, x1, #31
    cbnz x10, 9b
    b 40b
41: mov x0, sp
    bl _nbtr_int
    mov x1, x0
42: cmp x1, #1                      ; 1 to 2^31 - 1
    b.lt 9b
    lsr x9, x1, #31
    cbnz x9, 9b
    ADR x0, lk_click
    bl _rt_itoa
    b 3b
6:  cbz w0, 9b
    mov x0, sp
    bl Ltag
    cbz w0, 9b
    ADR x9, lk_click
    strb wzr, [x9]
    b 3b
7:  ADR x0, lk_click
    bl Lident
    cbz w0, 9b
    str wzr, [sp, #NV_TYPE]
    mov x0, sp
    mov x1, x20
    CSTR x2, "payload"
    bl _nbtr_get
    cbz w0, 3b
    mov x0, sp
    bl Ltag
    b 3b

; Ltag(const NV*) -> w0 1: a copy of the value in LX_TAG
Ltag:
    ENTER
    ldr w19, [x0, #NV_TYPE]         ; NV_PTR of a string and of an array is behind their length, of a list also behind its type
    mov w9, #0
    mov w10, #2
    cmp w19, #8
    csel w9, w10, w9, eq
    mov w10, #5
    cmp w19, #9
    csel w9, w10, w9, eq
    mov w10, #4
    cmp w19, #7
    ccmp w19, #11, #4, ne
    ccmp w19, #12, #4, ne
    csel w9, w10, w9, eq
    ldp x20, x21, [x0, #NV_PTR]
    sub x20, x20, x9
    sub x21, x21, x20
    add x0, x21, #1
    bl _malloc
    cbz x0, 9f
    ADR x9, _link_extra
    str x0, [x9, #LX_TAG]
    add w10, w21, #1
    str w10, [x9, #LX_TAGLEN]
    strb w19, [x0], #1
    mov x1, x20
    mov x2, x21
    bl _memcpy
    mov w0, #1
9:  LEAVE

; Lident(x0 cstr with room for ten more bytes) -> w0 1: Identifier.parse, minecraft: in front when there is no namespace
Lident:
    ENTER
    mov x19, x0
    mov x9, x0
    mov x20, #0                     ; the first colon
1:  ldrb w10, [x9]
    cbz w10, 3f
    sub w11, w10, #'a'
    cmp w11, #26
    b.lo 2f
    sub w11, w10, #'-'              ; - . / 0..9 :
    cmp w11, #13
    b.hi 21f
    cmp w10, #':'
    b.eq 22f
    b 2f
21: cmp w10, #'_'
    b.ne 8f
    b 2f
22: cbnz x20, 8f
    mov x20, x9
2:  add x9, x9, #1
    b 1b
3:  cbz x20, 5f
    cmp x20, x19
    b.eq 4f
    mov x10, x19                    ; a namespace: no slash in it, and not ".."
31: ldrb w11, [x10], #1
    cmp w11, #'/'
    b.eq 8f
    cmp w11, #':'
    b.ne 31b
    ldrh w10, [x19]
    MOV32 w11, 0x2e2e
    sub x12, x20, x19
    cmp w10, w11
    ccmp x12, #2, #0, eq
    b.eq 8f
    b 7f
4:  add x1, x19, #1
    b 6f
5:  mov x1, x19
6:  mov x20, x1
    mov x0, x1
    bl _strlen
    cmp x0, #TEXTCAP >> 1 >> 1
    b.hi 8f
    add x2, x0, #1
    add x0, x19, #10
    mov x1, x20
    bl _memmove
    CSTR x1, "minecraft:"
    mov x0, x19
    mov x2, #10
    bl _memcpy
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lhover(x19 LK*, x0 const NV *event)
Lhover:
    ENTER 2*NV_SIZE
    mov x20, x0
    mov x0, sp
    mov x1, x20
    CSTR x2, "action"
    bl _nbtr_get
    cmp w0, #8
    b.ne 9f
    mov x0, sp
    CSTR x1, "show_text"
    bl _nbtr_is
    cbnz w0, 1f
    mov x0, sp
    CSTR x1, "show_item"
    bl _nbtr_is
    cbnz w0, 2f
    mov x0, sp
    CSTR x1, "show_entity"
    bl _nbtr_is
    cbz w0, 9f
    mov x0, x20
    bl Lentity
    cbz w0, 9f
    mov w22, #LKH_ENTITY
    b 8f
1:  mov x0, sp
    mov x1, x20
    CSTR x2, "value"
    bl _nbtr_get
    cbnz w0, 11f
    mov x0, sp
    mov x1, x20
    CSTR x2, "contents"
    bl _nbtr_get
    cbnz w0, 11f
    mov x0, sp
    mov x1, x20
    CSTR x2, "text"
    bl _nbtr_get
    cbz w0, 9f
11: mov x0, sp
    bl _name_comp
    cbz x0, 9f
    mov x21, x0
    ADR x0, lk_hover
    ldr x1, [x21, #CT_TEXT]
    mov x2, #TEXTCAP
    bl _strlcpy
    mov x0, x21
    bl _sb_comp_free
    mov w22, #LKH_TEXT
8:  ADR x9, lk_hover
    str x9, [x19, #LK_HTEXT]
    str w22, [x19, #LK_HOVER]
    LEAVE
2:  ADR x21, lk_item                ; ItemStackTemplate: id, count (1 when it is missing), components
    mov x0, x21
    mov x1, x20
    bl _item_nbt_read
    cbz w0, 9f
    str x21, [x19, #LK_ITEM]
    mov w9, #LKH_ITEM
    str w9, [x19, #LK_HOVER]
9:  LEAVE

; Lentity(x0 const NV *event) -> w0 1, lk_hover: its name when the event has one, its type, its UUID
Lentity:
    ENTER 2*NV_SIZE + 256
    .set N_ARG, 2*NV_SIZE           ; cstr[1], then text
    .set N_BUF, 2*NV_SIZE + 16
    mov x20, x0
    ADR x21, lk_hover
    strb wzr, [x21]
    mov x0, sp
    mov x1, x20
    CSTR x2, "name"
    bl _nbtr_get
    cbz w0, 1f
    mov x0, sp
    bl _name_comp
    cbz x0, 1f
    mov x22, x0
    mov x0, x21
    ldr x1, [x22, #CT_TEXT]
    mov x2, #TEXTCAP - 512
    bl _strlcpy
    mov x0, x22
    bl _sb_comp_free
    mov x0, x21
    CSTR x1, "\n"
    mov x2, #TEXTCAP
    bl _strlcat
1:  add x9, sp, #N_BUF
    CSTR x10, "entity."
    ldr x11, [x10]
    str x11, [x9]
    mov x0, sp
    mov x1, x20
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #8
    b.ne 8f
    mov x0, sp
    add x1, sp, #N_BUF + 7
    mov x2, #200
    bl _nbtr_str
    tbnz x0, #63, 8f
    add x9, sp, #N_BUF
2:  ldrb w10, [x9], #1
    cbz w10, 3f
    cmp w10, #':'
    b.ne 2b
    mov w10, #'.'
    strb w10, [x9, #-1]
    b 2b
3:  add x0, sp, #N_BUF
    bl _gui_trd
    str x0, [sp, #N_ARG]
    CSTR x0, "gui.entity_tooltip.type"
    bl _gui_trd
    mov x23, x0
    mov x0, x21
    bl _strlen
    mov x2, x23
    add x0, x21, x0
    mov x1, #400
    add x3, sp, #N_ARG
    mov w4, #1
    bl _gui_fmt
    mov x0, sp
    mov x1, x20
    CSTR x2, "uuid"
    bl _nbtr_get
    cmp w0, #8
    b.eq 4f
    cmp w0, #11
    b.ne 7f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #4
    b.ne 7f
    ldr x9, [sp, #NV_PTR]           ; big endian: the bytes in their order
    ldp x10, x11, [x9]
    rev x10, x10
    rev x11, x11
    lsr x12, x10, #32
    ubfx x13, x10, #16, #16
    and x14, x10, #0xffff
    lsr x15, x11, #48
    and x16, x11, #0xffffffffffff
    sub sp, sp, #48
    stp x12, x13, [sp]
    stp x14, x15, [sp, #16]
    str x16, [sp, #32]
    add x0, sp, #48 + N_BUF
    mov x1, #64
    CSTR x2, "%08lx-%04lx-%04lx-%04lx-%012lx"
    bl _snprintf
    add sp, sp, #48
    b 5f
4:  mov x0, sp
    add x1, sp, #N_BUF
    mov x2, #64
    bl _nbtr_str
    tbnz x0, #63, 7f
5:  mov x0, x21
    CSTR x1, "\n"
    mov x2, #TEXTCAP
    bl _strlcat
    mov x0, x21
    add x1, sp, #N_BUF
    mov x2, #TEXTCAP
    bl _strlcat
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
