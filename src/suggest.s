; What the chat screen shows while a command is typed: the list of completions, the colors of the line, what may
; follow and what is wrong with it.
; Source: horizon-client-render/src/chat.rs (ChatScreen, SuggestionList: update_command_info, update_usage_info,
; show_suggestions, select, cycle, use_suggestion, suggestions_key, click_event, scroll, format, draw_list),
; horizon-command/src/lib.rs (suggestion_context, smart_usage, suggest_matching, ParseResults::error), args.rs
; (matches_sub_str).
; screens.s calls through _ui_sugg, which _sugg_init sets. Main thread.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "command.inc"

; what screens.s asks: w0
.set SG_OPEN, 0                     ; the chat opened
.set SG_EDITED, 1                   ; its text changed
.set SG_RECALL, 2                   ; an older line was put in
.set SG_KEY, 3                      ; w1 virtual key, w2 MOD_* -> 1 used
.set SG_DOWN, 4                     ; the left button, mouse in _gui -> 1 used
.set SG_SCROLL, 5                   ; s0 lines -> 1 used
.set SG_DRAW, 6
.set SG_CLOSE, 7
.set SG_LAST, 7

.set TE_BUF, 0                      ; text.s
.set TE_LEN, 12
.set TE_CUR, 16
.set TE_SEL, 20
.set TE_X, 32
.set TE_W, 40
.set TF_SHADOW, 1
.set GU_W, 32                       ; gui.s
.set GU_H, 36
.set GU_MX, 40
.set LK_STR, 0                      ; command.s _cmd_look
.set LK_LAST, 8
.set LK_CUR, 16
.set LK_START, 24
.set LK_ROOT, 32
.set LK_NERR, 36
.set LK_ERR, 40
.set VK_TAB, 48
.set VK_ESC, 53
.set VK_UP, 126
.set VK_DOWN, 125
.set MOD_SHIFT, 1

.set MAX_SG, 4096
.set POOL, 0x80000
.set LINE, 1040                     ; a chat line: 256 characters
.set ROWS, 10                       ; SuggestLayout::CHAT line_limit
.set FILL, 0xd0000000               ; behind the list and the hints
.set GRAY, 0xffaaaaaa
.set YELLOW, 0xff55ffff
.set RED, 0xff5555ff
.set PICKED, 0xff00ffff             ; the chosen one
.set MAX_USE, 8
.set USE_SIZE, 512
.set MAX_RUN, 64

.macro VAR name, bytes, align=2
    .zerofill __DATA,__bss,\name,\bytes,\align
.endm
.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm

VAR sg_te, 8, 3                     ; the chat's text field
VAR sg_cx, 8, 3                     ; a parser of our own
VAR sg_lk, 48, 3
VAR sg_parsed, 4                    ; sg_lk is of the text as it is
VAR sg_allow, 4                     ; something was typed: the list may come by itself
VAR sg_keep, 4
; the completions at the cursor
VAR pn_n, 4
VAR pn_start, 4                     ; bytes of the text they replace
VAR pn_end, 4
VAR pn_at, MAX_SG*4, 4              ; u32 into pool
VAR pool, POOL, 4
; the list on the screen
VAR ls_on, 4
VAR ls_order, MAX_SG*2, 4
VAR ls_orig, LINE, 4                ; the text it was made for
VAR ls_off, 4
VAR ls_cur, 4
VAR ls_tab, 4                       ; Tab goes on to the next one
VAR ls_mouse, 8, 3
VAR ls_x, 4
VAR ls_w, 4
VAR ghost, LINE*2, 4                ; the text with the chosen one in it
; hints above the line
VAR us_n, 4
VAR us_x, 4
VAR us_w, 4
VAR us_color, MAX_USE*4, 4
VAR us_text, MAX_USE*USE_SIZE, 4
VAR runs, MAX_RUN*8, 4
VAR runs_n, 4
VAR word, LINE, 4

.section __TEXT,__const
.p2align 2
argcolors:                          ; aqua, yellow, green, light purple, gold
    .long 0xffffff55, 0xff55ffff, 0xff55ff55, 0xffff55ff, 0xff00aaff
.text
.p2align 2

; _sugg_init(TE* chat's text field): once, after _gc_init and _ui_open. _ui_chat_field() gives the field
FN _sugg_init
    ENTER
    STV x0, sg_te
    bl _cmd_new
    STV x0, sg_cx
    ADR x9, _ui_sugg
    ADR x10, asked
    str x10, [x9]
    LEAVE
asked:
    cmp w0, #SG_LAST
    b.hi 1f
    ADR x9, asks
    ldrsw x10, [x9, w0, uxtw #2]
    add x9, x9, x10
    br x9
1:  mov w0, #0
    ret
.p2align 2
asks:
.irp f, a_open, a_edited, a_recall, a_key, a_down, a_scroll, a_draw, a_close
    .long \f-asks
.endr

a_open:
    STV wzr, sg_allow
    b update
a_edited:
    mov w9, #1
    STV w9, sg_allow
    b update
a_recall:
    stp x29, x30, [sp, #-16]!
    bl a_edited
    STV wzr, sg_allow
    STV wzr, ls_on
    ldp x29, x30, [sp], #16
    ret
a_close:
    STV wzr, ls_on
    STV wzr, us_n
    STV wzr, pn_n
    mov x0, #0
    mov x1, #0
    mov w2, #0
    mov x3, #0
    b _textedit_style

; style(x0 rest or 0): the field's colors
style:
    mov x3, x0
    LDV x0, sg_te
    ADR x1, runs
    LDV w2, runs_n
    b _textedit_style

; ---------------------------------------------------------------- what the text means

; update(). update_command_info
update:
    ENTER
    STV wzr, sg_parsed
    STV wzr, us_n
    STV wzr, runs_n
    LDV w20, sg_keep
    LDV w9, ls_on
    and w20, w20, w9                ; 1 = the list stays as it is
    cbnz w20, 1f
    STV wzr, ls_on
    ADR x9, ghost
    strb wzr, [x9]
    STV wzr, pn_n
1:  mov x0, #0
    bl style
    LDV x19, sg_te
    ldr x21, [x19, #TE_BUF]
    ldr w22, [x19, #TE_CUR]
    ldrb w9, [x21]
    cmp w9, #'/'
    b.ne 5f
    ADR x9, _ui+UI_FLAGS
    ldr w9, [x9]
    tbnz w9, #4, 9f                 ; UF_SERVER: it knows its commands, we do not
    LDV x0, sg_cx
    mov x1, x21
    bl level
    ADR x3, sg_lk
    bl _cmd_look
    ADR x9, sg_lk
    ldr x9, [x9]
    cbz x9, 9f
    mov w9, #1
    STV w9, sg_parsed
    bl colors
    mov x0, #0
    bl style
    cbz w22, 9f
    cbnz w20, 9f
    bl gather
    bl usage
    b 9f
5:  cbnz w20, 9f
    bl names
9:  LEAVE

; level() -> w2 permission level, as gamecmd.s. Leaf
level:
    ADR x9, _save_ws
    ldr w9, [x9, #WS_COMMANDS]
    cmp w9, #0
    mov w2, #2
    csel w2, w2, wzr, ne
    ret

; gather(x21 text, w22 cursor): the completions there
gather:
    ENTER
    ADR x19, word
    mov x0, x19
    mov x1, x21
    add x2, x22, #1
    bl _strlcpy
    mov x0, x19
    bl _gc_suggest
    mov w20, w0
    bl _gc_suggest_start
    STV w0, pn_start
    STV w22, pn_end
    cmp w0, w22
    b.hi 9f
    mov w9, #MAX_SG
    cmp w20, w9
    csel w20, w20, w9, lo
    mov w23, #0
    mov w24, #0                     ; bytes in the pool
    ADR x25, pool
1:  cmp w23, w20
    b.hs 2f
    mov w0, w23
    bl _gc_suggestion
    cbz x0, 2f
    mov x1, x0
    bl keep
    cbz w0, 2f
    b 1b
2:  STV w23, pn_n
9:  LEAVE
; keep(x1 cstr): one more in the pool. w23 how many, w24 bytes, x25 pool -> w0 1, or 0 when it is full
keep:
    stp x29, x30, [sp, #-16]!
    mov w9, #POOL
    sub w2, w9, w24
    add x0, x25, w24, uxtw
    ADR x9, pn_at
    str w24, [x9, w23, uxtw #2]
    mov w26, w2
    bl _strlcpy
    cmp x0, w26, uxtw
    b.hs 1f
    add w24, w24, w0
    add w24, w24, #1
    add w23, w23, #1
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret

; names(x21 text, w22 cursor): plain chat completes players, only when Tab asks. In our own world there is one
names:
    ENTER
    mov x9, x21
1:  ldrb w10, [x9], #1
    cbz w10, 9f                     ; nothing but spaces
    cmp w10, #' '
    b.eq 1b
    bl last_word
    STV w0, pn_start
    STV w22, pn_end
    ADR x9, _ui+UI_FLAGS
    ldr w9, [x9]
    tbnz w9, #4, 9f
    ADR x9, _ui+UI_NAME
    ldr x19, [x9]
    cbz x19, 9f
    add x20, x21, w0, uxtw          ; the word before the cursor, anywhere after . _ /
    sub w23, w22, w0
    mov x24, x19
2:  mov x0, x24
    mov x1, x20
    mov x2, x23
    bl _strncasecmp
    cbz w0, 4f
3:  ldrb w9, [x24], #1
    cbz w9, 9f
    cmp w9, #'.'
    b.eq 2b
    cmp w9, #'/'
    b.eq 2b
    cmp w9, #'_'
    b.eq 2b
    b 3b
4:  mov x0, x19                     ; what is there already is no suggestion
    bl _strlen
    cmp x0, x23
    b.ne 5f
    mov x0, x19
    mov x1, x20
    mov x2, x23
    bl _strncmp
    cbz w0, 9f
5:  mov w23, #0
    mov w24, #0
    ADR x25, pool
    mov x1, x19
    bl keep
    STV w23, pn_n
9:  LEAVE
; last_word(x21 text, w22 cursor) -> w0 where the word before the cursor starts. get_last_word_index. Leaf
last_word:
    mov w0, #0
    mov w9, #0
    mov w11, #0                     ; the one before was a space
1:  cmp w9, w22
    b.hs 3f
    ldrb w10, [x21, w9, uxtw]
    cmp w10, #' '
    ccmp w11, #0, #4, ne
    csel w0, w9, w0, ne
    cmp w10, #' '
    cset w11, eq
    add w9, w9, #1
    b 1b
3:  cmp w11, #0
    csel w0, w22, w0, ne
    ret

; colors(): runs, from the parse: gray, the arguments of the last context in turn, red from where it stopped. format
colors:
    ENTER 0
    ADR x19, sg_lk
    ldp x20, x21, [x19]             ; text, last node
    ldr x22, [x19, #LK_START]
    ; the arguments, newest first
    sub sp, sp, #MAX_RUN*8
    mov w23, #0
1:  cbz x21, 2f
    ldr x9, [x21, #AV_S]
    cmp x9, x22
    b.lo 2f
    ldr w0, [x21, #AV_NODE]
    bl _cmd_node
    cmp w2, #2
    b.ne 11f
    cmp w23, #MAX_RUN
    b.hs 11f
    str x21, [sp, w23, uxtw #3]
    add w23, w23, #1
11: ldr x21, [x21, #AV_PREV]
    b 1b
2:  mov w24, #0                     ; which color
    mov w25, #0                     ; runs
    ADR x26, runs
3:  cbz w23, 4f
    cmp w25, #MAX_RUN-4
    b.hs 4f
    sub w23, w23, #1
    ldr x9, [sp, w23, uxtw #3]
    ldp x10, x11, [x9, #AV_S]
    sub x10, x10, x20
    sub x11, x11, x20
    MOV32 w12, GRAY
    add x13, x26, w25, uxtw #3
    stp w10, w12, [x13]
    ADR x14, argcolors
    ldr w12, [x14, w24, uxtw #2]
    stp w11, w12, [x13, #8]
    add w25, w25, #2
    add w24, w24, #1
    cmp w24, #5
    csel w24, wzr, w24, eq
    b 3b
4:  add x13, x26, w25, uxtw #3
    ldr x10, [x19, #LK_CUR]
    sub x10, x10, x20
    MOV32 w12, GRAY
    stp w10, w12, [x13]
    MOV32 w12, RED
    mov w10, #0x7fffffff
    stp w10, w12, [x13, #8]
    add w25, w25, #2
    STV w25, runs_n
    LEAVE

; ---------------------------------------------------------------- hints

; here(w22 cursor) -> w0 node whose children come there, w1 byte it starts at. Context::suggestion_context
here:
    ENTER
    ADR x19, sg_lk
    ldp x20, x21, [x19]
    add x22, x20, w22, uxtw         ; the cursor in the copy
    ldr x23, [x19, #LK_START]
    ldr w24, [x19, #LK_ROOT]
    cbz x21, 8f
    ldr x9, [x21, #AV_S]            ; the last context has no node yet
    cmp x9, x23
    b.hs 1f
    cmp x23, x22
    b.ls 8f
1:  ldp x9, x10, [x21, #AV_S]
    cmp x10, x22
    b.hs 2f
    ldr w24, [x21, #AV_NODE]        ; after the last node
    add x23, x10, #1
    b 8f
2:  ; the node the cursor is in or behind: from the end to the one that starts before it
    ldp x9, x10, [x21, #AV_S]
    cmp x9, x22
    b.ls 3f
    ldr x9, [x21, #AV_PREV]
    cbz x9, 3f
    mov x21, x9
    b 2b
3:  ldr x23, [x21, #AV_S]
    ldr w24, [x21, #AV_ROOT]
    ldr w9, [x21, #AV_CTX]
    cbnz w9, 8f
    ldr x9, [x21, #AV_PREV]
    cbz x9, 8f
    ldr w24, [x9, #AV_NODE]
8:  mov w0, w24
    sub x1, x23, x20
    LEAVE

; usage(w22 cursor): what may follow, or what is wrong. update_usage_info
usage:
    ENTER
    ADR x19, sg_lk
    LDV x20, sg_te
    ldp x9, x10, [x19]
    ldr x10, [x19, #LK_CUR]
    ldrb w24, [x10]                 ; not 0: something was left over
    mov w21, #0                     ; trailing
    ldr w9, [x20, #TE_LEN]
    cmp w22, w9
    b.ne 2f
    LDV w9, pn_n
    ldr w10, [x19, #LK_NERR]
    cmp w9, #0
    ccmp w10, #0, #4, eq
    b.eq 1f
    cbnz w9, 1f
    ldr x27, [x19, #LK_ERR]             ; every one of them. None is ever an unknown word: parse_nodes only tries
11: cbz x27, 2f                         ; a literal that is there
    LDV x0, sg_cx
    mov x1, x27
    bl _cmd_error_at
    mov x27, x1
    bl wrong
    b 11b
1:  cmp w24, #0
    cset w21, ne
2:  bl here
    mov w23, w1
    LDV w9, us_n
    cbnz w9, 5f
    bl _cmd_node                    ; its children; a literal is in the list anyway
    mov w25, w0
    mov w26, w3                     ; they may be left out
3:  cbz w25, 4f
    mov w27, w25
    mov w0, w25
    bl _cmd_node
    mov w25, w1
    cmp w2, #2
    b.ne 3b
    LDV w28, us_n
    cmp w28, #MAX_USE
    b.hs 4f
    bl level
    mov w5, w2
    mov w1, w27
    mov w2, w26
    ADR x3, us_text
    mov w4, #USE_SIZE
    umaddl x3, w28, w4, x3
    LDV x0, sg_cx
    bl _cmd_usage
    cbz w0, 3b
    MOV32 w9, GRAY
    ADR x10, us_color
    str w9, [x10, w28, uxtw #2]
    add w28, w28, #1
    STV w28, us_n
    b 3b
4:  LDV w9, us_n
    cbnz w9, 5f
    cbz w21, 5f
    LDV x0, sg_cx
    bl _cmd_error
    bl wrong
5:  ; where they stand
    mov w25, #0
    mov w26, #0
    LDV w28, us_n
6:  cmp w25, w28
    b.hs 7f
    ADR x0, us_text
    mov w9, #USE_SIZE
    umaddl x0, w25, w9, x0
    bl _text_width
    cmp w0, w26
    csel w26, w0, w26, gt
    add w25, w25, #1
    b 6b
7:  STV w26, us_w
    ldr x0, [x20, #TE_BUF]
    mov w1, w23
    mov w2, w26
    bl place
    STV w0, us_x
    STV wzr, ls_on
    LDV w9, sg_allow
    cbz w9, 9f
    bl auto
    cbz w0, 9f
    bl show
9:  LEAVE

; wrong(x0 KM* the parser's current error or NULL): one more hint
wrong:
    ENTER
    LDV w20, us_n
    cbz x0, 9f
    cmp w20, #MAX_USE
    b.hs 9f
    ADR x1, us_text
    mov w2, #USE_SIZE
    umaddl x1, w20, w2, x1
    LDV x0, sg_cx
    bl _cmd_error_text
    mov w9, #-1
    ADR x10, us_color
    str w9, [x10, w20, uxtw #2]
    add w20, w20, #1
    STV w20, us_n
9:  LEAVE

; place(x0 text, w1 byte, w2 width) -> w0 x: below that byte, but not past the field's end. clamp(screen_x)
place:
    ENTER
    mov w20, w2
    LDV x21, sg_te
    ADR x19, word
    add x2, x1, #1
    mov x1, x0
    mov x0, x19
    mov x9, #LINE
    cmp x2, x9
    csel x2, x2, x9, lo
    bl _strlcpy
    mov x0, x19
    bl _text_width
    ldr w9, [x21, #TE_X]
    add w0, w0, w9
    ldr w10, [x21, #TE_W]
    add w9, w9, w10
    subs w9, w9, w20
    csel w9, w9, wzr, gt
    cmp w0, w9
    csel w0, w0, w9, lt
    LEAVE

; auto() -> w0 option autoSuggestions
auto:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _ui+UI_OPT
    ldr x9, [x9]
    mov w0, #1
    cbz x9, 1f
    CSTR x0, "autoSuggestions"
    bl _opt_find
    mov w1, w0
    ADR x9, _ui+UI_OPT
    ldr x0, [x9]
    tbnz w1, #31, 2f
    bl _opt_i
1:  ldp x29, x30, [sp], #16
    ret
2:  mov w0, #1
    b 1b

; ---------------------------------------------------------------- the list

; one(w0 place in the list) -> x0 cstr. Leaf
one:
    ADR x9, ls_order
    ldrh w9, [x9, w0, uxtw #1]
    ADR x10, pn_at
    ldr w9, [x10, w9, uxtw #2]
    ADR x0, pool
    add x0, x0, w9, uxtw
    ret

; show(): the list for the completions there are. show_suggestions
show:
    ENTER
    LDV w19, pn_n
    cbz w19, 9f
    LDV x20, sg_te
    ldr x21, [x20, #TE_BUF]
    ADR x0, ls_orig
    mov x1, x21
    mov x2, #LINE
    bl _strlcpy
    ldr w22, [x20, #TE_CUR]
    bl last_word
    ADR x23, word                   ; the word at the cursor, small letters
    sub w24, w22, w0
    add x1, x21, w0, uxtw
    mov w9, #0
1:  cmp w9, w24
    b.hs 2f
    ldrb w10, [x1, w9, uxtw]
    sub w11, w10, #'A'
    add w12, w10, #32
    cmp w11, #26
    csel w10, w12, w10, lo
    strb w10, [x23, w9, uxtw]
    add w9, w9, #1
    b 1b
2:  strb wzr, [x23, w24, uxtw]
    ; those that start with it first
    mov w25, #0                     ; pass: 0 they do, 1 the rest
    mov w26, #0
    ADR x28, ls_order
3:  mov w27, #0
4:  cmp w27, w19
    b.hs 5f
    ADR x9, pn_at
    ldr w9, [x9, w27, uxtw #2]
    ADR x0, pool
    add x0, x0, w9, uxtw
    bl starts
    cmp w0, w25
    b.eq 41f
    strh w27, [x28, w26, uxtw #1]
    add w26, w26, #1
41: add w27, w27, #1
    b 4b
5:  add w25, w25, #1
    cmp w25, #2
    b.lo 3b
    mov w25, #0                     ; the widest
    mov w27, #0
6:  cmp w27, w19
    b.hs 7f
    mov w0, w27
    bl one
    bl _text_width
    cmp w0, w25
    csel w25, w0, w25, gt
    add w27, w27, #1
    b 6b
7:  mov x0, x21
    LDV w1, pn_start
    mov w2, w25
    bl place
    sub w0, w0, #1
    STV w0, ls_x
    add w25, w25, #1
    STV w25, ls_w
    STV wzr, ls_off
    STV wzr, ls_tab
    STV xzr, ls_mouse
    mov w9, #1
    STV w9, ls_on
    mov w0, #0
    bl select
9:  LEAVE
; starts(x0 cstr, x23 word, w24 its length) -> w0 1 when it starts with the word or minecraft: and the word
starts:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x23
    mov w2, w24
    bl _strncmp
    cbz w0, 1f
    ldr x0, [sp, #16]
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 2f
    ldr x0, [sp, #16]
    add x0, x0, #10
    mov x1, x23
    mov w2, w24
    bl _strncmp
    cbnz w0, 2f
1:  mov w0, #1
    ldp x29, x30, [sp], #32
    ret
2:  mov w0, #0
    ldp x29, x30, [sp], #32
    ret

; select(w0 index): and the gray rest behind the text
select:
    ENTER
    LDV w9, pn_n
    tbz w0, #31, 1f
    add w0, w0, w9
1:  cmp w0, w9
    b.lo 2f
    sub w0, w0, w9
2:  STV w0, ls_cur
    bl one
    mov x22, x0
    ADR x19, ghost                  ; the text with it: Suggestion::apply
    ADR x20, ls_orig
    LDV w21, pn_start
    mov x0, x19
    mov x1, x20
    mov x2, x21
    bl _memcpy
    add x0, x19, x21
    mov x1, x22
    mov x2, #LINE
    bl _strlcpy
    mov x9, #LINE-1
    cmp x0, x9
    csel x0, x0, x9, lo
    add x0, x0, x21
    add x0, x19, x0
    LDV w9, pn_end
    add x1, x20, w9, uxtw
    add x2, x19, #LINE*2
    sub x2, x2, x0
    bl _strlcpy
    LDV x9, sg_te
    ldr x20, [x9, #TE_BUF]
    ldr w21, [x9, #TE_LEN]
    mov x0, x19
    mov x1, x20
    mov x2, x21
    bl _strncmp
    cmp w0, #0
    add x9, x19, x21
    csel x0, x9, xzr, eq
    bl style
    LEAVE

; cycle(w0 -1 or 1)
cycle:
    ENTER
    LDV w9, ls_cur
    add w0, w9, w0
    bl select
    LDV w9, ls_cur
    LDV w10, ls_off
    LDV w11, pn_n
    subs w11, w11, #ROWS
    csel w11, w11, wzr, gt          ; furthest offset
    cmp w9, w10
    b.lt 1f
    add w12, w10, #ROWS
    cmp w9, w12
    b.lt 9f
    sub w9, w9, #ROWS-1
1:  cmp w9, w11
    csel w9, w9, w11, lt
    STV w9, ls_off
9:  LEAVE

; use(): the chosen one goes into the text. use_suggestion
use:
    ENTER
    LDV w0, ls_cur
    bl one
    bl _strlen
    LDV w9, pn_start
    add w20, w0, w9
    mov w9, #1
    STV w9, sg_keep
    LDV w0, ls_cur
    bl select
    LDV x19, sg_te
    mov x0, x19
    ADR x1, ghost
    bl _textedit_set
    bl a_edited
    ldr w9, [x19, #TE_LEN]
    cmp w20, w9
    csel w20, w20, w9, lo
    stp w20, w20, [x19, #TE_CUR]
    LDV w0, ls_cur
    bl select
    STV wzr, sg_keep
    mov w9, #1
    STV w9, ls_tab
    LEAVE

; ---------------------------------------------------------------- keys and mouse

; a_key(-, w1 virtual key, w2 MOD_*) -> 1 used. suggestions_key
a_key:
    ENTER
    mov w20, w2
    LDV w9, ls_on
    cbz w9, 5f
    mov w0, #-1
    cmp w1, #VK_UP
    b.eq 1f
    mov w0, #1
    cmp w1, #VK_DOWN
    b.eq 1f
    cmp w1, #VK_TAB
    b.eq 2f
    cmp w1, #VK_ESC
    b.ne 8f
    STV wzr, ls_on
    mov x0, #0
    bl style
    b 9f
1:  bl cycle
    STV wzr, ls_tab
    b 9f
2:  LDV w9, ls_tab
    cbz w9, 3f
    tst w20, #MOD_SHIFT
    mov w0, #1
    cneg w0, w0, ne
    bl cycle
3:  bl use
    b 9f
5:  cmp w1, #VK_TAB
    b.ne 8f
    bl show
9:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; rect() -> w0 x, w1 y, w2 w, w3 h, w4 rows of the list. Leaf
rect:
    LDV w4, pn_n
    mov w9, #ROWS
    cmp w4, w9
    csel w4, w4, w9, lo
    add w3, w4, w4, lsl #1
    lsl w3, w3, #2
    ADR x9, _gui
    ldr w1, [x9, #GU_H]
    sub w1, w1, #15
    sub w1, w1, w3
    LDV w0, ls_x
    LDV w2, ls_w
    ret
; inside() -> eq when the mouse is on the list; w5 x, w6 y of the mouse
inside:
    stp x29, x30, [sp, #-16]!
    LDV w9, ls_on
    cmp w9, #1
    b.ne 1f
    bl rect
    ADR x9, _gui
    ldp w5, w6, [x9, #GU_MX]
    sub w9, w5, w0
    sub w10, w6, w1
    cmp w9, w2
    ccmp w10, w3, #2, ls
    cset w9, ls
    cmp w9, #1
1:  ldp x29, x30, [sp], #16
    ret

a_down:
    ENTER
    bl inside
    b.ne 8f
    sub w9, w6, w1
    mov w10, #12
    udiv w9, w9, w10
    LDV w10, ls_off
    add w0, w9, w10
    LDV w10, pn_n
    cmp w0, w10
    b.hs 9f
    bl select
    bl use
9:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
a_scroll:
    ENTER
    bl inside
    b.ne 8b
    fmov s1, #1.0
    fmov s2, #-1.0
    fminnm s0, s0, s1
    fmaxnm s0, s0, s2
    LDV w9, ls_off
    scvtf s1, w9
    fsub s0, s1, s0
    fcvtas w9, s0
    LDV w10, pn_n
    subs w10, w10, #ROWS
    csel w10, w10, wzr, gt
    cmp w9, #0
    csel w9, w9, wzr, gt
    cmp w9, w10
    csel w9, w9, w10, lt
    STV w9, ls_off
    b 9b

; ---------------------------------------------------------------- drawing

; a_draw(): over the text line. draw, draw_list
a_draw:
    ENTER
    LDV w9, ls_on
    cbnz w9, 5f
    mov w19, #0
    LDV w20, us_n
    LDV w21, us_x
    LDV w22, us_w
    ADR x9, _gui
    ldr w23, [x9, #GU_H]
    sub w23, w23, #27
1:  cmp w19, w20
    b.hs 9f
    sub w0, w21, #1
    mov w1, w23
    add w2, w22, #2
    mov w3, #12
    MOV32 w4, FILL
    bl _gui_fill
    ADR x0, us_text
    mov w9, #USE_SIZE
    umaddl x0, w19, w9, x0
    mov w1, w21
    add w2, w23, #2
    ADR x9, us_color
    ldr w3, [x9, w19, uxtw #2]
    mov w4, #TF_SHADOW
    bl _text_draw
    sub w23, w23, #12
    add w19, w19, #1
    b 1b
5:  bl rect
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    ADR x9, _gui                    ; a mouse that moves chooses
    ldr x10, [x9, #GU_MX]
    LDV x11, ls_mouse
    cmp x10, x11
    b.eq 6f
    STV x10, ls_mouse
    lsr x11, x10, #32               ; y
    sub w10, w10, w19
    sub w11, w11, w20
    sub w9, w10, #1
    sub w12, w21, #1
    cmp w9, w12
    b.hs 6f
    cmp w11, w22
    b.hs 6f
    mov w12, #12
    udiv w9, w11, w12
    msub w11, w9, w12, w11
    cbz w11, 6f                     ; between two
    LDV w10, ls_off
    add w0, w9, w10
    bl select
6:  LDV w24, ls_off
    LDV w9, pn_n
    add w10, w24, w23
    cmp w9, w10
    cset w25, hi                    ; more below
    cmp w24, #0
    csinc w9, w25, wzr, eq
    cbz w9, 7f
    mov w0, w19
    sub w1, w20, #1
    mov w2, w21
    mov w3, #1
    MOV32 w4, FILL
    bl _gui_fill
    mov w0, w19
    add w1, w20, w22
    mov w2, w21
    mov w3, #1
    MOV32 w4, FILL
    bl _gui_fill
    cbz w24, 61f
    sub w0, w20, #1
    bl dots
61: cbz w25, 7f
    add w0, w20, w22
    bl dots
7:  mov w0, w19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    MOV32 w4, FILL
    bl _gui_fill
    mov w26, #0
8:  cmp w26, w23
    b.hs 9f
    add w0, w26, w24
    LDV w9, ls_cur
    cmp w0, w9
    MOV32 w3, PICKED
    MOV32 w10, GRAY
    csel w27, w3, w10, eq
    bl one
    add w1, w19, #1
    add w2, w26, w26, lsl #1
    add w2, w20, w2, lsl #2
    add w2, w2, #2
    mov w3, w27
    mov w4, #TF_SHADOW
    bl _text_draw
    add w26, w26, #1
    b 8b
9:  LEAVE
; dots(w0 y): every other pixel, there is more that way
dots:
    ENTER
    mov w22, w0
    mov w23, #0
1:  cmp w23, w21
    b.hs 9f
    add w0, w19, w23
    mov w1, w22
    mov w2, #1
    mov w3, #1
    mov w4, #-1
    bl _gui_fill
    add w23, w23, #2
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- for tests

; _sugg_shown() -> w0 completions in the list on the screen or 0, w1 the chosen one, w2 the first in view
FN _sugg_shown
    LDV w0, pn_n
    LDV w9, ls_on
    cmp w9, #0
    csel w0, w0, wzr, ne
    LDV w1, ls_cur
    LDV w2, ls_off
    ret
; _sugg_text(w0 place in the list) -> cstr
FN _sugg_text
    b one
; _sugg_hint(w0 line) -> cstr or NULL, w1 color
FN _sugg_hint
    LDV w9, us_n
    cmp w0, w9
    b.hs 1f
    ADR x9, us_color
    ldr w1, [x9, w0, uxtw #2]
    ADR x9, us_text
    mov w10, #USE_SIZE
    umaddl x0, w0, w10, x9
    ret
1:  mov x0, #0
    ret
; _sugg_runs() -> x0 const {u32 end, u32 color}[], w1 how many
FN _sugg_runs
    ADR x0, runs
    LDV w1, runs_n
    ret
; _sugg_rect() -> w0 x, w1 y, w2 w, w3 h of the list
FN _sugg_rect
    b rect
; _sugg_place() -> w0 x, w1 width, w2 how many: the hints
FN _sugg_place
    LDV w0, us_x
    LDV w1, us_w
    LDV w2, us_n
    ret
