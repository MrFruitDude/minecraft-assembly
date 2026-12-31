; The Game Rules screen without a picture: rows and their order, the search, numbers, what counts as a change, and the way
; to a new world. The cases are Horizon's own (tests of game_rules_screen.rs). Clicks and pictures: test/e2e_gamerules.py.
;   test/rulesui.sh OBJECTS
.include "test.inc"
.include "../rulesui.s"
.zerofill __DATA,__bss,world,MAXR*4,3
.section __TEXT,__const
.p2align 2
; EACH "name", ... as a list that ends with an empty one
.macro EACH l, names:vararg
\l:
.irp t, \names
    .asciz "\t"
.endr
    .byte 0
.endm
    EACH cats, chat, drops, misc, mobs, player, spawning, updates
    EACH none, "x", "+3", " 3", "3 ", "3.0", "-", "--1", "1-", "4294967304", "99999999999999999999", "9", "-1"
.text
; the rule by name: RULE w19, "pvp"
.macro RULE r, name
    CSTR x0, "\name"
    bl _rule_find
    mov \r, w0
.endm
; search(x0 cstr): as if it were typed
search:
    stp x29, x30, [sp, #-16]!
    mov x1, x0
    ADR x0, ru_find
    bl _textedit_set
    mov w0, #ID_FIND
    bl _rui_edited
    CHECK "a search sends the list to its top", 0
    bl ru_filter
    ldp x29, x30, [sp], #16
    ret
; put(w0 rule, x1 cstr): a number is typed
put:
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    bl ru_field
    ldr x1, [sp, #24]
    bl _textedit_set
    ldr w0, [sp, #16]
    add w0, w0, #ID_RULE
    CKCALL _rui_edited
    cmp w0, #0
    cset w0, eq
    CHECK "a number leaves the list where it is", 0
    ldp x29, x30, [sp], #32
    ret
; ROWS "text", count
.macro ROWS text, count
    CSTR x0, "\text"
    bl search
    LDV w9, ru_nrow
    cmp w9, #\count
    cset w0, eq
    mov w20, w9
    CHECK "rows for '\text'", x20
.endm
; NUM rule in w19, "text", 1 and the number, or 0
.macro PARSE text, ok, value=0
    mov w0, w19
    bl _rule_info
    mov x1, x0
    CSTR x0, "\text"
    bl ru_parse
    cmp w0, #\ok
    .if \ok
    MOV64 x9, (\value) & 0xffffffff
    ccmp w1, w9, #0, eq
    .endif
    cset w0, eq
    CHECK "the number '\text'", x19
.endm
.globl _t_rulesui
_t_rulesui:
    ENTER
    mov w0, #0                      ; for a new world
    CKCALL _rui_open
    CKCALL ru_filter
    LDV w9, ru_n
    LDV w10, ru_nrow
    add w9, w9, #7
    cmp w9, w10
    cset w0, eq
    CHECK "every rule and seven categories", x10
    ; the order: categories by id, rules by name
    ADR x20, ru_rows
    ADR x21, cats
    mov w22, #0                     ; row
    mov x23, #0                     ; the rule before
1:  LDV w9, ru_nrow
    cmp w22, w9
    b.hs 3f
    ldrb w24, [x20, w22, uxtw]
    and w0, w24, #HEAD-1
    bl _rule_info
    mov x25, x0
    tbz w24, #7, 2f
    ldr x0, [x25, #RL_CAT]
    mov x1, x21
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "the next category", x22
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    mov x23, #0
    add w22, w22, #1
    b 1b
2:  cbz x23, 21f
    ldr x0, [x23, #RL_NAME]
    ldr x1, [x25, #RL_NAME]
    bl _strcmp
    lsr w0, w0, #31
    CHECK "rules by name", x22
    ldr x0, [x23, #RL_CAT]
    ldr x1, [x25, #RL_CAT]
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "and in their category", x22
21: mov x23, x25
    add w22, w22, #1
    b 1b
3:  ldrb w9, [x21]
    cmp w9, #0
    cset w0, eq
    CHECK "all seven", 0
    ; the search
    ROWS "random_tick_speed", 2
    ADR x9, ru_rows
    ldrb w19, [x9, #1]
    RULE w20, "random_tick_speed"
    cmp w19, w20
    cset w0, eq
    CHECK "the rule that was searched for", x19
    ROWS "RANDOM_TICK_SPEED", 2
    ROWS "minecraft:updates", 0
    ROWS "minecraft:pvp", 2
    ROWS "", 65
    ; numbers
    RULE w19, "max_snow_accumulation_height"
    PARSE "8", 1, 8
    PARSE "0", 1, 0
    PARSE "007", 1, 7
    PARSE "-0", 1, 0
    ADR x20, none
4:  mov w0, w19
    bl _rule_info
    mov x1, x0
    mov x0, x20
    bl ru_parse
    cmp w0, #0
    cset w0, eq
    ldrb w9, [x20]
    CHECK "not a number of this rule", x9
    ldrb w9, [x20]
    cbz w9, 5f                      ; the empty text is the last of them
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    b 4b
5:  RULE w19, "fire_spread_radius_around_player"
    PARSE "-1", 1, -1
    PARSE "-2", 0
    PARSE "2147483647", 1, 2147483647
    PARSE "2147483648", 0
    ; changes
    bl ru_changed
    cmp w0, #0
    cset w0, eq
    CHECK "nothing has changed yet", 0
    RULE w19, "random_tick_speed"
    ADR x21, ru_vals
    mov w0, w19
    CSTR x1, "10"
    bl put
    ldr w9, [x21, w19, uxtw #2]
    cmp w9, #10
    cset w0, eq
    CHECK "ten", x9
    bl ru_changed
    CHECK "is a change", 0
    mov w0, w19
    CSTR x1, "ten"
    bl put
    ldr w9, [x21, w19, uxtw #2]
    cmp w9, #10
    cset w0, eq
    CHECK "a wrong number leaves the last good one", x9
    CKCALL ru_invalid
    CHECK "and holds Done", 0
    mov w0, #ID_DONE
    CKCALL _rui_act
    ADR x9, ru_new
    ldr w9, [x9, w19, uxtw #2]
    cmp w9, #3
    cset w0, eq
    CHECK "Done does nothing then", x9
    mov w0, w19
    CSTR x1, "12"
    bl put
    bl ru_invalid
    cmp w0, #0
    cset w0, eq
    CHECK "a good number again", 0
    ; a switch, there and back
    RULE w20, "pvp"
    add w0, w20, #ID_RULE
    CKCALL _rui_act
    ldr w9, [x21, w20, uxtw #2]
    cmp w9, #0
    cset w0, eq
    CHECK "off", x9
    add w0, w20, #ID_RULE
    bl _rui_act
    ldr w9, [x21, w20, uxtw #2]
    cmp w9, #1
    cset w0, eq
    CHECK "on", x9
    ; Done keeps them for the world, which gets them once
    mov w0, #ID_DONE
    CKCALL _rui_act
    bl world_enters
    cmp w0, #3
    cset w0, eq
    CHECK "a world that is only opened has its own", 0
    CKCALL _rui_made
    bl world_enters
    cmp w0, #12
    cset w0, eq
    CHECK "the new world has them", 0
    bl world_enters
    cmp w0, #3
    cset w0, eq
    CHECK "the next one hasn't", 0
    ; opened again they are still there, Cancel drops what came after
    mov w0, #0
    bl _rui_open
    ldr w9, [x21, w19, uxtw #2]
    cmp w9, #12
    cset w0, eq
    CHECK "opened again", x9
    mov w0, w19
    CSTR x1, "77"
    bl put
    mov w0, #ID_CANCEL
    CKCALL _rui_act
    bl _rui_made
    bl world_enters
    cmp w0, #12
    cset w0, eq
    CHECK "Cancel", 0
    CKCALL _rui_fresh
    bl _rui_made
    bl world_enters
    cmp w0, #3
    cset w0, eq
    CHECK "the next Create New World begins with the defaults", 0
    CSTR x0, "rulesui"
    bl _t_done
    LEAVE
; world_enters() -> w0 its random_tick_speed (rule w19)
world_enters:
    stp x29, x30, [sp, #-16]!
    ADR x0, world
    bl _rules_init
    ADR x0, world
    CKCALL _rui_take
    ADR x9, world
    ldr w0, [x9, w19, uxtw #2]
    ldp x29, x30, [sp], #16
    ret
