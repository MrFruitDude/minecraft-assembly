; The Game Rules screen drawn and used with the mouse and the keys, without a world: pictures go to build/t_rulesui, *.bmp.
;   test/rulesui.sh OBJECTS pictures
.include "test.inc"
.include "parity.inc"
.include "../rulesui.s"
.macro SHOTDIR
    CSTR x2, "build/t_rulesui/%d_%s.bmp"
.endm
.include "uishot.inc"
.macro IS name, rule, value
    CSTR x0, "\rule"
    bl _rule_find
    ADR x9, ru_vals
    ldr w9, [x9, w0, uxtw #2]
    cmp w9, #\value
    cset w0, eq
    CHECK "\name", x9
.endm

.set FAR_N, 6
.section __DATA,__const
.p2align 3
far_pairs:
.macro FAR t
    .section __TEXT,__cstring,cstring_literals
Lfar\@: .asciz "\t"
    .section __DATA,__const
    .quad Lfar\@
.endm
.irp t, "minecraft:keep_inventory", "true", "minecraft:random_tick_speed", "7", "mymod:rule", "5", "minecraft:spawn_mobs", "yes", "minecraft:pvp", "false", "minecraft:random_tick_speed", "x"
    FAR "\t"
.endr
.text
.p2align 2
far_right:
    mov w0, #1
    ret
; far_set(w0 rule, w1 value): as it is after a click or a number
far_set:
    ADR x9, ru_vals
    str w1, [x9, w0, uxtw #2]
    ret
.globl _t_rulesshot
_t_rulesshot:
    ENTER
    bl ui_start
    cbz w0, 99f
    ; from Create New World
    mov w0, #SC_CREATE
    bl _ui_only
    bl frame
    CLICK 337, 10                   ; More
    AT 5, 200
    SHOT "create"
    CLICK 213, 51                   ; the first button of the tab
    AT 5, 200
    TOP "Game Rules opens", SC_RULES
    SHOT "rules"
    AT 150, 75                      ; the first rule: rows are 24 high from 38 on
    SHOT "tip"
    ; its switch: 44 wide from 213-108+216-45 = 276 on
    CLICK 298, 75
    IS "the first switch", command_block_output, 0
    CLICK 298, 75
    IS "and back", command_block_output, 1
    WHEEL -2.0
    bl _ui_scrolled
    cmp w0, #24
    mov w9, w0
    cset w0, eq
    CHECK "two lines of the wheel are a row", x9
    AT 298, 75
    CLICK 298, 75                   ; the row after
    IS "the switch that came there", log_admin_commands, 0
    WHEEL -31.0
    WHEEL -31.0
    WHEEL -31.0
    WHEEL -31.0
    AT 5, 200
    SHOT "end"
    bl _ui_scrolled
    MOV32 w9, 65*24+4-(240-36-33)
    cmp w0, w9
    mov w9, w0
    cset w0, eq
    CHECK "the end of the list", x9
    ; a search goes to the top
    CLICK 213, 24
    TYPE "random_tick"
    bl _ui_scrolled
    cmp w0, #0
    mov w9, w0
    cset w0, eq
    CHECK "a search begins at the top", x9
    LDV w9, ru_nrow
    cmp w9, #2
    cset w0, eq
    CHECK "one rule and its category", x9
    SHOT "search"
    ; its number
    CLICK 298, 75
    KEY 0, 2                        ; Cmd A
    TYPE "12"
    IS "a number typed", random_tick_speed, 12
    SHOT "number"
    TYPE "x"
    IS "a wrong one changes nothing", random_tick_speed, 12
    bl ru_invalid
    CHECK "and is wrong", 0
    SHOT "wrong"
    CLICK 130, 223                  ; Done
    TOP "Done is off", SC_RULES
    CLICK 298, 75
    KEY 0, 2
    TYPE "40"
    CLICK 130, 223
    TOP "Done", SC_CREATE
    CLICK 213, 51
    IS "it was kept", random_tick_speed, 40
    IS "that too", log_admin_commands, 0
    KEY VK_ESC
    TOP "Escape leaves", SC_CREATE
    ; in a world: a question
    ADR x0, _sv_rules
    bl _rules_init
    mov w0, #1
    CKCALL _rui_open
    bl frame
    KEY VK_ESC
    TOP "nothing changed, no question", SC_CREATE
    mov w0, #1
    bl _rui_open
    bl frame
    CLICK 298, 75
    CLICK 290, 223                  ; Cancel
    AT 5, 200
    SHOT "question"
    bl _ui_top
    cmp w0, #SC_RULES
    mov w9, w0
    cset w0, ne
    CHECK "a question", x9
    CLICK 293, 154                  ; No, the right one of two
    TOP "No goes back to the rules", SC_RULES
    IS "with the change", command_block_output, 0
    KEY VK_ESC
    bl frame
    CLICK 135, 154                  ; Yes
    TOP "Yes drops them", SC_CREATE
    ; Done in a world: with commands allowed its rules change, else not
    mov w20, #0
1:  adrp x9, _save_ws@GOTPAGE
    ldr x9, [x9, _save_ws@GOTPAGEOFF]
    str w20, [x9, #WS_COMMANDS]
    mov w0, #1
    bl _rui_open
    bl frame
    CLICK 298, 75
    CLICK 130, 223
    TOP "Done in a world", SC_CREATE
    CSTR x0, "command_block_output"
    bl _rule_find
    ADR x9, _sv_rules
    ldr w9, [x9, w0, uxtw #2]
    eor w10, w9, w20
    cmp w10, #1
    cset w0, eq
    CHECK "the world's rule", x20
    add w20, w20, #1
    cmp w20, #2
    b.lo 1b
    ; ------------------------------------------------ a server's rules: nothing until it answers, then its values
    ADR x9, far_right
    GOT x10, _gm_perm_fn
    str x9, [x10]
    mov w0, #2
    bl _rui_open
    bl frame
    TOP "opened before the answer", SC_RULES
    AT 130, 80
    SHOT "far_waiting"
    CLICK 298, 75
    CLICK 130, 223
    TOP "nothing to click yet", SC_RULES
    KEY VK_ESC
    TOP "Escape leaves at once", SC_CREATE
    ADR x0, far_pairs               ; the answer comes too late
    mov w1, #FAR_N
    bl ru_got
    TOP "which opens nothing", SC_CREATE
    mov w0, #2
    bl _rui_open
    ADR x0, far_pairs
    mov w1, #FAR_N
    bl ru_got
    bl frame
    IS "a switch of the server", keep_inventory, 1
    IS "a number", random_tick_speed, 7
    IS "one it does not name", command_block_output, 1
    IS "one it says wrong", spawn_mobs, 1
    LDV w9, ru_wait
    cmp w9, #0
    cset w0, eq
    CHECK "the wait is over", x9
    bl ru_changed
    cmp w0, #0
    cset w0, eq
    CHECK "nothing is changed yet", 0
    AT 5, 200
    SHOT "far"
    bl ru_send
    LDV x9, ru_pairs
    cmp x9, #0
    cset w0, eq
    CHECK "and nothing to send", 0
    TYPE "random"
    CSTR x0, "random_tick_speed"
    bl _rule_find
    mov w1, #41
    bl far_set
    CSTR x0, "keep_inventory"
    bl _rule_find
    mov w1, #0
    bl far_set
    KEY VK_ESC
    TOP "changes are asked about", SC_ASK
    KEY VK_ESC
    TOP "and stay", SC_RULES
    CLICK 130, 223
    TOP "Done", SC_CREATE
    ADR x21, ru_pairs               ; by the order of the rules
    mov w22, #0
2:  ldp x0, x23, [x21], #16
    cbz x0, 4f
    mov x24, x0
    CSTR x1, "minecraft:keep_inventory"
    bl _strcmp
    cbnz w0, 3f
    mov x0, x23
    CSTR x1, "false"
    bl _strcmp
    cbnz w0, 3f
    orr w22, w22, #1
3:  mov x0, x24
    CSTR x1, "minecraft:random_tick_speed"
    bl _strcmp
    cbnz w0, 31f
    mov x0, x23
    CSTR x1, "41"
    bl _strcmp
    cbnz w0, 31f
    orr w22, w22, #2
31: add w22, w22, #0x100            ; how many
    b 2b
4:  mov w9, #0x203
    cmp w22, w9
    cset w0, eq
    CHECK "only the two that changed are sent", x22
    GOT x9, _gm_perm_fn
    str xzr, [x9]
99: CSTR x0, "rulesshot"
    bl _t_done
    LEAVE
