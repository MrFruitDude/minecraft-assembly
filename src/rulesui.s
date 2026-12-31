; rulesui.s: the Game Rules screen: every rule by category under a search box, a switch or a number box each
; Horizon: horizon-client/src/game_rules_screen.rs, title.rs (close_rules), game/network/lan_screen.rs (close_game_rules)
; screens.s has the stack, the widgets and the list; the functions of the screen SC_RULES are here. Main thread only.
;   _rui_open(w0 0 = for a world that is being created, 1 = the rules of the world that runs, 2 = of the server the player is on:
;                              they are asked for, and until the answer comes the screen is empty and Escape leaves it)
;   _rui_fresh()               Create New World opens: its rules are the defaults again
;   _rui_given() -> i32*       after _rui_fresh: that world has rules already, the caller writes all of them there (Re-Create)
;   _rui_made()                that world is asked for: the next _rui_take gives its rules
;   _rui_take(i32 *vals)       _sv_enter, after _rules_init
;   _rui_build, _rui_over, _rui_act(w0 id), _rui_key(w0 key, w1 mods) -> 1 used    of the table of screens
;   _rui_edited(w0 id)         a field's text changed -> w0 1 = the list goes back to its top
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.ifndef SC_RULES
.error "ui.inc has no SC_RULES: its patch is not in"
.endif

.set RL_NAME, 0                     ; options.s
.set RL_CAT, 8
.set RL_TYPE, 16                    ; u32 0 switch, 1 number
.set RL_DEF, 20
.set RL_MIN, 24
.set RL_MAX, 28
.set WK_BUTTON, 1                   ; screens.s
.set WK_CTEXT, 3
.set WK_TEXT, 4
.set WK_FIELD, 5
.set WF_OFF, 1
.set WF_LIST, 2
.set WF_IDLE, 8
.set WG_COLOR, 40
.set VK_ESC, 53
.set GU_W, 32                       ; gui.s
.set GU_H, 36
.set GU_MX, 40
.set GU_MY, 44
.set TL_PTR, 0                      ; text.s
.set TL_LEN, 8
.set TL_SIZE, 24
.set TE_FLAGS, 28
.set TE_HINT, 56
.set TE_SIZE, 64
.set TEF_RED, 16                    ; its text is red

.set MAXR, 64                       ; rules
.set TOP, 36                        ; HeaderAndFooterLayout(36, 33)
.set FOOT, 33
.set ROW, 24
.set ROW_W, 220
.set NUM_CHARS, 32                  ; EditBox: characters unless told otherwise
.set NUM_CAP, 4*NUM_CHARS+8
.set FIND_CAP, 4*NUM_CHARS+8
.set LABEL_CAP, 128                 ; a category's heading, a line of a rule's name
.set TIPS, 24                       ; lines of a tooltip
.set TIP_CAP, 256
.set ID_FIND, 1
.set ID_CANCEL, 2
.set ID_DONE, 10
.set ID_RULE, 100

.zerofill __DATA,__bss,ru_ready,4,2
.zerofill __DATA,__bss,ru_n,4,2
.zerofill __DATA,__bss,ru_order,MAXR,2          ; u8 rules by category, then by name
.zerofill __DATA,__bss,ru_nrow,4,2
.zerofill __DATA,__bss,ru_rows,2*MAXR,2         ; u8 what is shown: a rule, or HEAD with a rule of the category that begins
.zerofill __DATA,__bss,ru_text,MAXR*8,3         ; cstr of a rule: its name, what it does (or 0), its category
.zerofill __DATA,__bss,ru_desc,MAXR*8,3
.zerofill __DATA,__bss,ru_cat,MAXR*8,3
.zerofill __DATA,__bss,ru_world,4,2             ; 1 = of the world that runs, 2 = of a server
.zerofill __DATA,__bss,ru_wait,4,2              ; 1 = the server has not said them yet
.zerofill __DATA,__bss,ru_pairs,MAXR*16,3       ; what is sent to it: cstr name, cstr value
.set PAIR_CAP, 128                  ; the value from PAIR_VAL on
.set PAIR_VAL, 96
.zerofill __DATA,__bss,ru_ptext,MAXR*PAIR_CAP,3
.zerofill __DATA,__bss,ru_vals,MAXR*4,3         ; as they are on the screen
.zerofill __DATA,__bss,ru_was,MAXR*4,3          ; when it opened
.zerofill __DATA,__bss,ru_new,MAXR*4,3          ; of the world that is being created
.zerofill __DATA,__bss,ru_have,4,2              ; 1 = ru_new holds something
.zerofill __DATA,__bss,ru_pend,4,2              ; 1 = the next world that is entered gets it
.zerofill __DATA,__bss,ru_find,TE_SIZE,4
.zerofill __DATA,__bss,ru_findb,FIND_CAP,3
.zerofill __DATA,__bss,ru_te,MAXR*TE_SIZE,4
.zerofill __DATA,__bss,ru_teb,MAXR*NUM_CAP,3
.zerofill __DATA,__bss,ru_lines,128*LABEL_CAP,3 ; the texts of the rows in sight
.zerofill __DATA,__bss,ru_line,4,2
.zerofill __DATA,__bss,ru_hint,LABEL_CAP,3
.zerofill __DATA,__bss,ru_tip,TIPS*TIP_CAP,3
.zerofill __DATA,__bss,ru_tips,TIPS*8,3
.set HEAD, 0x80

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

.text
.p2align 2
; ru_init(): the rules in the order they are shown in. Once
ru_init:
    ENTER
    LDV w9, ru_ready
    cbnz w9, 9f
    mov w9, #1
    STV w9, ru_ready
    bl _rule_count
    cmp w0, #MAXR
    mov w9, #MAXR
    csel w19, w0, w9, lo
    STV w19, ru_n
    ADR x20, ru_order
    mov w21, #0                     ; put in where it belongs
1:  cmp w21, w19
    b.hs 9f
    mov w22, w21
2:  cbz w22, 4f
    sub w9, w22, #1
    ldrb w23, [x20, w9, uxtw]
    mov w0, w21
    mov w1, w23
    bl ru_before
    cbz w0, 4f
    strb w23, [x20, w22, uxtw]
    sub w22, w22, #1
    b 2b
4:  strb w21, [x20, w22, uxtw]
    add w21, w21, #1
    b 1b
9:  LEAVE
; ru_before(w0 rule, w1 rule) -> w0 1 when the first comes first: by category, then by name
ru_before:
    ENTER
    mov w21, w1
    bl _rule_info
    mov x19, x0
    mov w0, w21
    bl _rule_info
    mov x20, x0
    ldr x0, [x19, #RL_CAT]
    ldr x1, [x20, #RL_CAT]
    bl _strcmp
    cbnz w0, 1f
    ldr x0, [x19, #RL_NAME]
    ldr x1, [x20, #RL_NAME]
    bl _strcmp
1:  lsr w0, w0, #31
    LEAVE

; ru_texts(): the words for each rule, in the language of now
ru_texts:
    ENTER 256
    mov w19, #0
1:  LDV w9, ru_n
    cmp w19, w9
    b.hs 9f
    mov w0, w19
    bl _rule_info
    mov x20, x0
    CSTR x2, "gamerule.minecraft.%s"
    ldr x9, [x20, #RL_NAME]
    bl 5f
    add x0, sp, #16
    bl _gui_tr_or0
    cbnz x0, 2f
    CSTR x2, "gamerule.minecraft.%s"        ; the key itself, as nothing translates it
    ldr x0, [x20, #RL_NAME]
2:  ADR x9, ru_text
    str x0, [x9, w19, uxtw #3]
    CSTR x2, "gamerule.minecraft.%s.description"
    ldr x9, [x20, #RL_NAME]
    bl 5f
    add x0, sp, #16
    bl _gui_tr_or0
    ADR x9, ru_desc
    str x0, [x9, w19, uxtw #3]
    CSTR x2, "gamerule.category.minecraft.%s"
    ldr x9, [x20, #RL_CAT]
    bl 5f
    add x0, sp, #16
    bl _gui_tr_or0
    cbnz x0, 3f
    ldr x0, [x20, #RL_CAT]
3:  ADR x9, ru_cat
    str x0, [x9, w19, uxtw #3]
    add w19, w19, #1
    b 1b
9:  LEAVE
5:  str x9, [sp]                    ; the caller's locals: the argument, then 240 bytes
    mov x28, x30
    add x0, sp, #16
    mov x1, #240
    bl _snprintf
    ret x28

FN _rui_fresh
    STV wzr, ru_have
    STV wzr, ru_pend
    ret
FN _rui_made
    LDV w9, ru_have
    STV w9, ru_pend
    ret
FN _rui_take
    LDV w9, ru_pend
    cbz w9, 1f
    STV wzr, ru_pend
    stp x29, x30, [sp, #-16]!
    ADR x1, ru_new
    LDV w2, ru_n
    lsl x2, x2, #2
    bl _memcpy
    ldp x29, x30, [sp], #16
1:  ret

FN _rui_given
    ENTER
    bl ru_init                      ; ru_n: how many _rui_take copies
    mov w9, #1
    STV w9, ru_have
    ADR x0, ru_new
    LEAVE

FN _rui_open
    ENTER 32
    STV w0, ru_world
    mov w19, w0
    bl ru_init
    bl ru_texts
    cmp w19, #2
    cset w9, eq
    STV w9, ru_wait
    ADR x20, ru_vals                ; a server's: the defaults, until it says them
    b.ne 11f
    mov x0, x20
    bl _rules_init
    ADR x9, ru_got
    GOT x10, _rm_rules_fn
    str x9, [x10]
    mov w0, #2
    bl _play_client_command
    b 1f
11: ADR x20, _sv_rules
    cbnz w19, 1f
    ADR x20, ru_new
    LDV w9, ru_have
    cbnz w9, 1f
    mov x0, x20
    bl _rules_init
    mov w9, #1
    STV w9, ru_have
1:  LDV w21, ru_n
    ADR x0, ru_vals
    mov x1, x20
    lsl x2, x21, #2
    bl _memmove
    bl ru_begin
    mov w0, #SC_RULES
    bl _ui_show
    LEAVE

; ru_begin(): the screen as it is with ru_vals: nothing changed, nothing searched for, the numbers in their boxes
ru_begin:
    ENTER 32
    LDV w21, ru_n
    ADR x0, ru_was
    ADR x1, ru_vals
    lsl x2, x21, #2
    bl _memcpy
    ADR x0, ru_find
    ADR x1, ru_findb
    mov w2, #NUM_CHARS
    mov w3, #0
    mov w4, #0
    mov w5, #200
    mov w6, #15
    mov w7, #1
    bl _textedit_init
    ADR x0, ru_hint                 ; EditBox.SEARCH_HINT_STYLE: gray and italic
    CSTR x1, "\xc2\xa7\067\xc2\xa7o"
    mov x2, #LABEL_CAP
    bl _strlcpy
    TR x1, "gui.game_rule.search"
    ADR x0, ru_hint
    mov x2, #LABEL_CAP
    bl _strlcat
    ADR x9, ru_hint
    ADR x10, ru_find
    str x9, [x10, #TE_HINT]
    mov w22, #0
2:  cmp w22, w21
    b.hs 3f
    mov w0, w22
    bl ru_field
    mov x23, x0
    mov w9, #NUM_CAP
    ADR x10, ru_teb
    umaddl x1, w22, w9, x10
    mov w2, #NUM_CHARS
    mov w3, #0
    mov w4, #0
    mov w5, #44
    mov w6, #20
    mov w7, #1
    bl _textedit_init
    ADR x9, ru_vals
    ldrsw x1, [x9, w22, uxtw #2]
    mov x0, sp
    bl _rt_itoa
    mov x0, x23
    mov x1, sp
    bl _textedit_set
    add w22, w22, #1
    b 2b
3:  LEAVE

; ru_got(const {cstr name, cstr value}[], w1 count): _rm_rules_fn, the server's answer. Only for this screen, as in
; remote_world_options_rules; a rule it does not name has its default, one we do not know is left out
ru_got:
    ENTER
    mov x19, x0
    mov w20, w1
    LDV w9, ru_world
    cmp w9, #2
    b.ne 9f
    bl _ui_top
    cmp w0, #SC_RULES
    b.ne 9f
    ADR x0, ru_vals
    bl _rules_init
1:  cbz w20, 5f
    sub w20, w20, #1
    ldp x0, x23, [x19], #16
    bl _rule_find
    tbnz w0, #31, 1b
    mov w21, w0
    bl _rule_info
    mov x22, x0
    ldr w9, [x22, #RL_TYPE]
    cbz w9, 2f
    mov x0, x23
    mov x1, x22
    bl ru_parse
    cbz w0, 1b
    mov w24, w1
    b 4f
2:  mov x0, x23
    CSTR x1, "true"
    bl _strcmp
    cmp w0, #0
    cset w24, eq
    b.eq 4f
    mov x0, x23
    CSTR x1, "false"
    bl _strcmp
    cbnz w0, 1b
4:  ADR x9, ru_vals
    str w24, [x9, w21, uxtw #2]
    b 1b
5:  STV wzr, ru_wait
    bl ru_begin
    mov w0, #ID_FIND
    bl _ui_focus
9:  LEAVE
; ru_field(w0 rule) -> x0 its TE. Leaf
ru_field:
    ADR x9, ru_te
    ubfiz x0, x0, #6, #32           ; TE_SIZE
    add x0, x9, x0
    ret

; ru_parse(cstr, const RL*) -> w0 1 and w1 the number, or 0: digits and a minus before them, in the rule's range
ru_parse:
    ldrb w9, [x0]
    cmp w9, #'-'
    cset w10, eq
    cinc x0, x0, eq
    mov x2, #0
    ldrb w9, [x0]
    cbz w9, 8f                      ; no digit at all
1:  ldrb w9, [x0], #1
    cbz w9, 2f
    sub w9, w9, #'0'
    cmp w9, #9
    b.hi 8f
    add x2, x2, x2, lsl #2
    add x2, x9, x2, lsl #1
    lsr x9, x2, #32
    cbnz x9, 8f                     ; more than any i32
    b 1b
2:  cmp w10, #0
    cneg x2, x2, ne
    ldpsw x9, x10, [x1, #RL_MIN]
    cmp x2, x9
    b.lt 8f
    cmp x2, x10
    b.gt 8f
    mov w1, w2
    mov w0, #1
    ret
8:  mov w0, #0
    ret

FN _rui_edited
    ENTER
    cmp w0, #ID_FIND
    b.eq 8f
    sub w19, w0, #ID_RULE
    LDV w9, ru_n
    cmp w19, w9
    b.hs 7f
    mov w0, w19
    bl _rule_info
    mov x20, x0
    mov w0, w19
    bl ru_field
    mov x21, x0
    ldr x0, [x21]
    mov x1, x20
    bl ru_parse
    ldr w9, [x21, #TE_FLAGS]
    orr w10, w9, #TEF_RED
    and w9, w9, #~TEF_RED
    cmp w0, #0
    csel w9, w10, w9, eq
    str w9, [x21, #TE_FLAGS]
    b.eq 7f                         ; the last good number stays the rule's
    ADR x9, ru_vals
    str w1, [x9, w19, uxtw #2]
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; ru_invalid() -> w0 1 when a number is wrong. Leaf
ru_invalid:
    ADR x9, ru_te
    LDV w10, ru_n
    mov w0, #0
1:  cbz w10, 2f
    ldr w11, [x9, #TE_FLAGS]
    add x9, x9, #TE_SIZE
    orr w0, w0, w11
    sub w10, w10, #1
    b 1b
2:  ubfx w0, w0, #4, #1             ; TEF_RED
    ret
; ru_changed() -> w0 1 when a rule is not what it was. Leaf
ru_changed:
    ADR x9, ru_vals
    ADR x10, ru_was
    LDV w11, ru_n
    mov w0, #0
1:  cbz w11, 2f
    ldr w12, [x9], #4
    ldr w13, [x10], #4
    cmp w12, w13
    csinc w0, w0, wzr, eq
    sub w11, w11, #1
    b 1b
2:  ret

; ru_has(cstr or 0) -> w0 1 when it holds what is searched for
ru_has:
    cbz x0, 1f
    ADR x1, ru_findb
    ldrb w9, [x1]
    cbz w9, 2f
    stp x29, x30, [sp, #-16]!
    bl _strcasestr
    cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
2:  mov w0, #1
1:  ret
; ru_filter(): ru_rows by the search: a rule's id, name, category or description
ru_filter:
    ENTER 128
    ADR x19, ru_order
    LDV w20, ru_n
    ADR x21, ru_rows
    mov w22, #0                     ; rows
    mov x23, #0                     ; the category they are in
1:  cbz w20, 9f
    sub w20, w20, #1
    ldrb w24, [x19], #1
    mov w0, w24
    bl _rule_info
    mov x25, x0
    mov x0, sp
    CSTR x1, "minecraft:"
    mov x2, #128
    bl _strlcpy
    mov x0, sp
    ldr x1, [x25, #RL_NAME]
    mov x2, #128
    bl _strlcat
    mov x0, sp
    bl ru_has
    cbnz w0, 2f
    ADR x9, ru_text
    ldr x0, [x9, w24, uxtw #3]
    bl ru_has
    cbnz w0, 2f
    ADR x9, ru_cat
    ldr x0, [x9, w24, uxtw #3]
    bl ru_has
    cbnz w0, 2f
    ADR x9, ru_desc
    ldr x0, [x9, w24, uxtw #3]
    bl ru_has
    cbz w0, 1b
2:  ldr x26, [x25, #RL_CAT]
    cbz x23, 3f
    mov x0, x23
    mov x1, x26
    bl _strcmp
    cbz w0, 4f
3:  mov x23, x26
    orr w9, w24, #HEAD
    strb w9, [x21, w22, uxtw]
    add w22, w22, #1
4:  strb w24, [x21, w22, uxtw]
    add w22, w22, #1
    b 1b
9:  STV w22, ru_nrow
    LEAVE

; ru_put(x0 bytes, w1 length, cstr before) -> cstr in ru_lines
ru_put:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x22, x2
    ADR x9, ru_line
    ldr w10, [x9]
    add w11, w10, #1
    and w11, w11, #127
    str w11, [x9]
    ADR x21, ru_lines
    mov w11, #LABEL_CAP
    umaddl x21, w10, w11, x21
    mov x0, x21
    mov x1, x22
    mov x2, #LABEL_CAP
    bl _strlcpy
    mov w9, #LABEL_CAP-1
    sub w9, w9, w0
    cmp w20, w9
    csel w2, w20, w9, lo
    add x0, x21, x0
    strb wzr, [x0, x2]
    mov x1, x19
    bl _memcpy
    mov x0, x21
    LEAVE

FN _rui_build
    ENTER 16*TL_SIZE
    ADR x9, _gui
    ldp w27, w28, [x9, #GU_W]
    lsr w26, w27, #1
    STV wzr, ru_line
    LDV w9, ru_wait
    cbz w9, 11f
    mov w0, #-100                   ; an empty screen: no list either
    mov w1, #-100
    mov w2, #0
    mov w3, #-100
    bl _ui_list
    LEAVE
11: bl ru_filter
    LDV w19, ru_nrow
    mov w0, #TOP
    sub w1, w28, #FOOT
    mov w9, #ROW
    mul w2, w19, w9
    add w2, w2, #4
    add w3, w26, #118               ; 6 right of the rows and 2 more
    bl _ui_list
    mov w25, w0                     ; how far it is scrolled
    mov w0, #WK_FIELD
    mov w1, #ID_FIND
    ADR x2, ru_find
    sub w3, w27, #200
    asr w3, w3, #1
    mov w4, #17
    mov w5, #200
    mov w6, #15
    mov w7, #0
    bl _ui_wg
    TR x2, "editGamerule.title"
    mov w0, #WK_CTEXT
    mov w1, #-1
    mov w3, w26
    mov w4, #4
    mov w5, #0
    mov w6, #9
    mov w7, #0
    bl _ui_wg
    sub w20, w26, #108              ; the rows' left, and 2 more
    mov w21, #0
1:  cmp w21, w19
    b.hs 9f
    mov w9, #ROW
    mul w22, w21, w9
    add w22, w22, #4                ; the row's top in the list, and 2 more
    sub w9, w22, w25
    cmn w9, #ROW                    ; not in sight
    b.lt 8f
    sub w10, w28, #TOP+FOOT
    cmp w9, w10
    b.gt 9f
    ADR x9, ru_rows
    ldrb w23, [x9, w21, uxtw]
    tbz w23, #7, 2f
    and w23, w23, #HEAD-1
    ADR x9, ru_cat
    ldr x24, [x9, w23, uxtw #3]
    mov x0, x24
    bl _strlen
    mov w1, w0
    mov x0, x24
    CSTR x2, "\xc2\xa7l\xc2\xa7n"
    bl ru_put
    mov x2, x0
    mov w0, #WK_CTEXT
    mov w1, #-1
    mov w3, w26
    add w4, w22, #6
    mov w5, #0
    mov w6, #9
    mov w7, #WF_LIST
    bl _ui_wg
    MOV32 w9, 0xff55ffff            ; yellow
    str w9, [x0, #WG_COLOR]
    b 8f
2:  ADR x9, ru_text                 ; its name, in two lines at most
    ldr x0, [x9, w23, uxtw #3]
    mov w1, #170
    mov w2, #16
    mov x3, sp
    bl _text_wrap
    cbz w0, 4f
    cmp w0, #1
    mov w9, #5
    csel w24, w9, wzr, eq
    str w0, [sp, #15*TL_SIZE]
    mov x0, sp
    bl 6f
    ldr w9, [sp, #15*TL_SIZE]
    cmp w9, #2
    b.lo 4f
    mov w24, #10
    add x0, sp, #TL_SIZE
    bl 6f
4:  mov w0, w23
    bl _rule_info
    ldr w9, [x0, #RL_TYPE]
    cbnz w9, 5f
    ADR x9, ru_vals
    ldr w9, [x9, w23, uxtw #2]
    cbnz w9, 41f
    TR x2, "options.off"
    b 42f
41: TR x2, "options.on"
42: mov w0, #WK_BUTTON
    mov w7, #WF_LIST
    b 7f
5:  mov w0, w23
    bl ru_field
    mov x2, x0
    mov w0, #WK_FIELD
    mov w7, #WF_LIST|WF_IDLE
7:  add w1, w23, #ID_RULE
    add w3, w20, #ROW_W-4-45
    mov w4, w22
    mov w5, #44
    mov w6, #20
    bl _ui_wg
8:  add w21, w21, #1
    b 1b
9:  bl ru_invalid
    mov w19, w0
    TR x2, "gui.done"
    mov w0, #WK_BUTTON
    mov w1, #ID_DONE
    sub w20, w27, #308
    asr w20, w20, #1
    mov w3, w20
    sub w4, w28, #FOOT-6
    mov w5, #150
    mov w6, #20
    mov w7, w19                     ; WF_OFF
    bl _ui_wg
    TR x2, "gui.cancel"
    mov w0, #WK_BUTTON
    mov w1, #ID_CANCEL
    add w3, w20, #158
    sub w4, w28, #FOOT-6
    mov w5, #150
    mov w6, #20
    mov w7, #0
    bl _ui_wg
    LEAVE
6:  mov x28, x30                    ; one line, w24 below the row's. x28 is loaded again below
    ldr w1, [x0, #TL_LEN]
    ldr x0, [x0, #TL_PTR]
    CSTR x2, ""
    bl ru_put
    mov x2, x0
    mov w0, #WK_TEXT
    mov w1, #-1
    mov w3, w20
    add w4, w22, w24
    mov w5, #0
    mov w6, #9
    mov w7, #WF_LIST
    bl _ui_wg
    mov x9, x28
    ADR x10, _gui
    ldr w28, [x10, #GU_H]
    ret x9

; ru_hover() -> w0 the rule under the mouse, or -1. The whole row counts. Leaf
ru_hover:
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    ldp w12, w13, [x9, #GU_MX]
    LDV w14, ru_wait
    mov w0, #-1
    cbnz w14, 1f
    cmp w13, #TOP
    b.lt 1f
    sub w11, w11, #FOOT
    cmp w13, w11
    b.ge 1f
    lsr w10, w10, #1
    sub w10, w10, #ROW_W/2
    sub w12, w12, w10
    cmp w12, #ROW_W
    b.hs 1f
    stp x29, x30, [sp, #-32]!
    str w13, [sp, #16]
    bl _ui_scrolled
    ldr w13, [sp, #16]
    ldp x29, x30, [sp], #32
    add w13, w13, w0
    mov w0, #-1
    subs w13, w13, #TOP+2
    b.lt 1f
    mov w9, #ROW
    udiv w13, w13, w9
    LDV w9, ru_nrow
    cmp w13, w9
    b.hs 1f
    ADR x9, ru_rows
    ldrb w9, [x9, w13, uxtw]
    tst w9, #HEAD
    csel w0, w9, w0, eq
1:  ret
; the tooltip of the row under the mouse: the rule's id, what it does, its default
FN _rui_over
    ENTER TIPS*TL_SIZE+16
    bl ru_hover
    tbnz w0, #31, 9f
    mov w19, w0
    bl _rule_info
    mov x20, x0
    ADR x21, ru_tip
    ADR x22, ru_tips
    mov x0, x21
    CSTR x1, "\xc2\xa7\145minecraft:"       ; yellow
    mov x2, #TIP_CAP
    bl _strlcpy
    mov x0, x21
    ldr x1, [x20, #RL_NAME]
    mov x2, #TIP_CAP
    bl _strlcat
    str x21, [x22], #8
    add x21, x21, #TIP_CAP
    mov w23, #1                     ; lines
    ADR x9, ru_desc
    ldr x0, [x9, w19, uxtw #3]
    cbz x0, 3f
    mov w1, #150
    mov w2, #TIPS-2
    mov x3, sp
    bl _text_wrap
    mov w24, w0
    mov x25, sp
1:  cbz w24, 3f
    ldr x1, [x25, #TL_PTR]
    ldr w2, [x25, #TL_LEN]
    mov w9, #TIP_CAP-1
    cmp w2, w9
    csel w2, w9, w2, hi
    strb wzr, [x21, x2]
    mov x0, x21
    bl _memcpy
    str x21, [x22], #8
    add x21, x21, #TIP_CAP
    add x25, x25, #TL_SIZE
    add w23, w23, #1
    sub w24, w24, #1
    b 1b
3:  ldrsw x1, [x20, #RL_DEF]
    ldr w9, [x20, #RL_TYPE]
    mov x0, sp
    bl ru_word
    mov x9, sp
    str x9, [sp, #64]
    mov w9, #0xa7c2                 ; gray
    strh w9, [x21]
    mov w9, #'7'
    strb w9, [x21, #2]
    TR x2, "editGamerule.default"
    add x0, x21, #3
    mov x1, #TIP_CAP-3
    add x3, sp, #64
    mov w4, #1
    bl _gui_fmt
    str x21, [x22]
    add w23, w23, #1
    ADR x0, ru_tips
    mov w1, w23
    ADR x9, _gui
    ldp w2, w3, [x9, #GU_MX]
    bl _gui_tooltip
9:  LEAVE
; ru_word(char out[32], x1 value, w9 type): true, false or the number
ru_word:
    cbz w9, 1f
    b _rt_itoa
1:
    cmp x1, #0
    CSTR x1, "true"
    CSTR x9, "false"
    csel x1, x1, x9, ne
    mov x2, #32
    b _strlcpy

FN _rui_act
    ENTER
    mov w19, w0
    cmp w19, #ID_CANCEL
    b.eq 5f
    cmp w19, #ID_DONE
    b.eq 6f
    sub w19, w19, #ID_RULE
    LDV w9, ru_n
    cmp w19, w9
    b.hs 9f
    mov w0, w19
    bl _rule_info
    ldr w9, [x0, #RL_TYPE]
    cbnz w9, 9f
    ADR x9, ru_vals
    ldr w10, [x9, w19, uxtw #2]
    cmp w10, #0
    cset w10, eq
    str w10, [x9, w19, uxtw #2]
    b 9f
5:  bl ru_close
    b 9f
6:  bl ru_invalid
    cbnz w0, 9f
    bl ru_apply
    bl _ui_back
9:  LEAVE
FN _rui_key
    cmp w0, #VK_ESC
    mov w0, #0
    b.ne 1f
    stp x29, x30, [sp, #-16]!
    bl ru_close
    mov w0, #1
    ldp x29, x30, [sp], #16
1:  ret
; ru_close(): Cancel and Escape. In a world changes are not dropped without a question
ru_close:
    stp x29, x30, [sp, #-32]!
    LDV w9, ru_world
    cbz w9, 1f
    LDV w9, ru_wait
    cbnz w9, 1f
    bl ru_changed
    cbz w0, 1f
    TR x9, "editGamerule.inGame.discardChanges.title"
    str x9, [sp, #16]
    TR x1, "editGamerule.inGame.discardChanges.message"
    ldr x0, [sp, #16]
    ADR x2, ru_answer
    bl _ui_confirm
    b 2f
1:  bl _ui_back
2:  ldp x29, x30, [sp], #32
    ret
ru_answer:                          ; 0 = yes; the question is closed already
    cbnz w0, 1f
    b _ui_back
1:  ret
; ru_send(): the changed rules, to the server. It tells its operators itself
ru_send:
    ENTER
    bl _gm_allowed
    cbz w0, 9f
    ADR x23, ru_pairs
    ADR x24, ru_ptext
    mov w19, #0
    mov w20, #0                     ; how many
1:  LDV w9, ru_n
    cmp w19, w9
    b.hs 8f
    ADR x9, ru_vals
    ldrsw x22, [x9, w19, uxtw #2]
    ADR x9, ru_was
    ldr w10, [x9, w19, uxtw #2]
    cmp w22, w10
    b.eq 2f
    mov w0, w19
    bl _rule_info
    mov x21, x0
    add x9, x24, #PAIR_VAL
    stp x24, x9, [x23], #16
    mov x0, x24
    CSTR x1, "minecraft:"
    mov x2, #PAIR_VAL
    bl _strlcpy
    mov x0, x24
    ldr x1, [x21, #RL_NAME]
    mov x2, #PAIR_VAL
    bl _strlcat
    ldr w9, [x21, #RL_TYPE]
    mov x1, x22
    add x0, x24, #PAIR_VAL
    bl ru_word
    add x24, x24, #PAIR_CAP
    add w20, w20, #1
2:  add w19, w19, #1
    b 1b
8:  ADR x0, ru_pairs
    mov w1, w20
    bl _play_rules_set
9:  LEAVE
; ru_apply(): Done. In a world each change is said in the chat
ru_apply:
    ENTER 512
    LDV w9, ru_world
    cbnz w9, 1f
    ADR x0, ru_new
    ADR x1, ru_vals
    LDV w2, ru_n
    lsl x2, x2, #2
    bl _memcpy
    LEAVE
1:  bl ru_changed
    cbz w0, 9f
    LDV w9, ru_world
    cmp w9, #2
    b.ne 11f
    bl ru_send
    LEAVE
11: ADR x9, _save_ws                ; allow_commands
    ldr w9, [x9, #WS_COMMANDS]
    cbz w9, 9f
    ADR x20, ru_vals
    ADR x21, ru_was
    mov w19, #0
2:  LDV w9, ru_n
    cmp w19, w9
    b.hs 8f
    ldrsw x22, [x20, w19, uxtw #2]
    ldr w9, [x21, w19, uxtw #2]
    cmp w22, w9
    b.eq 3f
    ADR x0, _sv_rules
    mov w1, w19
    mov x2, x22
    bl _rule_set
    mov w0, w19
    bl _rule_info
    mov x23, x0
    ldr w9, [x23, #RL_TYPE]
    mov x1, x22
    add x0, sp, #16
    bl ru_word
    add x0, sp, #64
    CSTR x1, "minecraft:"
    mov x2, #128
    bl _strlcpy
    add x0, sp, #64
    ldr x1, [x23, #RL_NAME]
    mov x2, #128
    bl _strlcat
    add x9, sp, #64
    add x10, sp, #16
    stp x9, x10, [sp]
    TR x2, "commands.gamerule.set"
    add x0, sp, #192
    mov x1, #320
    mov x3, sp
    mov w4, #2
    bl _gui_fmt
    add x0, sp, #192
    mov w1, #1
    bl _ui_chat
3:  add w19, w19, #1
    b 2b
8:  bl _gc_apply_rules
9:  LEAVE
