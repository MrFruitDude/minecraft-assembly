; What the edit screens of the operator blocks make of a text: identifiers, whole numbers, the integrity, and which characters
; a structure's name takes. The rules are those of Horizon's block_editor.rs, jigsaw_edit.rs and structure_edit.rs (Rust's own
; parse for i32, i64 and f32). The screens themselves: test/e2e_opblocks.py.
;   test/opui.sh OBJECTS
.include "test.inc"
.set OU_TEST, 1                     ; the test block is here, at the end
.include "../opui.s"
.macro NAME text, want
    CSTR x0, "\text"
    bl ident
    cmp w0, #\want
    cset w0, eq
    CHECK "identifier \text", 0
.endm
.macro NUM text, most, want
    CSTR x0, "\text"
    MOV64 x1, \most
    bl whole
    MOV64 x9, \want
    cmp x0, x9
    cset w0, eq
    CHECK "number \text", x0
.endm
.macro DEC text, bits, shown
    CSTR x0, "\text"
    bl decimal
    fmov w0, s0
    MOV32 w9, \bits
    cmp w0, w9
    cset w0, eq
    CHECK "integrity \text", 0
    MOV32 w9, \bits
    fmov s0, w9
    bl share
    CSTR x1, "\shown"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "shown as \shown", 0
.endm
; CH "text", cursor, char, 1 it is refused
.macro CH text, cur, ch, want
    ADR x0, ou_te
    CSTR x1, "\text"
    bl _textedit_set
    ADR x9, ou_te
    mov w10, #\cur
    str w10, [x9, #TE_CUR]
    mov w0, #OU_CHAR
    mov w1, #ID_FIELD
    mov w2, #\ch
    CKCALL _oui_ask
    cmp w0, #\want
    cset w0, eq
    CHECK "character \ch in \text at \cur", 0
.endm
.text
.p2align 2
FN _t_opui
    ENTER
    NAME "minecraft:empty", 1
    NAME "empty", 1
    NAME "", 1
    NAME ":", 1
    NAME ":a/b", 1
    NAME "my.mod_1-x:a/b.c", 1
    NAME "a/b:c", 0
    NAME "a:b:c", 0
    NAME "..:a", 0
    NAME "...:a", 1
    NAME "a:..", 1
    NAME "Up", 0
    NAME "a b", 0
    NUM "7", 0x7fffffff, 7
    NUM "+7", 0x7fffffff, 7
    NUM "-7", 0x7fffffff, 0xfffffffffffffff9
    NUM "2147483647", 0x7fffffff, 2147483647
    NUM "2147483648", 0x7fffffff, 0
    NUM "-2147483648", 0x7fffffff, 0xffffffff80000000
    NUM "-2147483649", 0x7fffffff, 0
    NUM "9223372036854775807", 0x7fffffffffffffff, 0x7fffffffffffffff
    NUM "9223372036854775808", 0x7fffffffffffffff, 0
    NUM "-9223372036854775808", 0x7fffffffffffffff, 0x8000000000000000
    NUM "99999999999999999999", 0x7fffffffffffffff, 0
    NUM "0000000000000000000000000012", 0x7fffffff, 12
    NUM "", 0x7fffffff, 0
    NUM "-", 0x7fffffff, 0
    NUM "+-1", 0x7fffffff, 0
    NUM " 1", 0x7fffffff, 0
    NUM "1.0", 0x7fffffff, 0
    DEC "1", 0x3f800000, "1.0"
    DEC " 0.5 ", 0x3f000000, "0.5"
    DEC ".25", 0x3e800000, "0.25"
    DEC "0", 0, "0.0"
    DEC "1e-1", 0x3dcccccd, "0.1"
    DEC "10", 0x41200000, "10.0"
    DEC "", 0x3f800000, "1.0"
    DEC "half", 0x3f800000, "1.0"
    DEC "0.5x", 0x3f800000, "1.0"
    DEC "0x1", 0x3f800000, "1.0"
    DEC "1e", 0x3f800000, "1.0"
    DEC "0.5 0", 0x3f800000, "1.0"
    mov w0, #OK_STR
    ADR x9, ou_kind
    str w0, [x9]
    mov w0, #F_NAME
    mov w1, #128
    CSTR x2, ""
    bl make
    CH "ab", 2, 'c', 0
    CH "ab", 2, 'C', 1
    CH "ab", 2, ' ', 1
    CH "ab", 2, 233, 1
    CH "ab", 2, ':', 0
    CH "a:b", 3, ':', 1
    CH "ab", 2, '/', 0
    CH "a:b", 3, '/', 0
    CH "a:b", 1, '/', 1
    CH "a/b", 1, ':', 0
    CH "a/b", 2, ':', 1
    ; the mode button: CYC from, Option key or 0, MOD_SHIFT or 0, to
.macro CYC from, key, mods, to
    ADR x9, ou_sb
    mov w10, #\from
    str w10, [x9, #SB_MODE]
    ADR x9, _win_state
    mov w10, #0
    .if \key
    mov w10, #1<<(\key&7)
    .endif
    strb w10, [x9, #7]
    mov w0, #0x7f
    mov w1, #\mods
    bl _ui_key                      ; sets what _ui_mods says
    mov w0, #B_MODE
    CKCALL _oui_act
    ADR x9, ou_sb
    ldr w9, [x9, #SB_MODE]
    cmp w9, #\to
    cset w0, eq
    CHECK "mode \from, key \key, shift \mods: \to", 0
.endm
    CYC 0, 0, 0, 1
    CYC 1, 0, 0, 2
    CYC 2, 0, 0, 0
    CYC 0, 0, 1, 2
    CYC 2, 0, 1, 1
    CYC 2, 58, 0, 3
    CYC 3, 61, 0, 0
    CYC 0, 58, 1, 3
    CYC 3, 0, 0, 0                  ; not in the list without the key: from before its start
    CYC 3, 0, 1, 1
    ; the test block: TCY from, MOD_SHIFT or 0, to
.macro TCY from, mods, to
    ADR x9, ou_tv
    mov w10, #\from
    str w10, [x9, #TV_MODE]
    mov w0, #0x7f
    mov w1, #\mods
    bl _ui_key
    mov w0, #B_MODE
    CKCALL _oui_act
    ADR x9, ou_tv
    ldr w9, [x9, #TV_MODE]
    cmp w9, #\to
    cset w0, eq
    CHECK "test block, mode \from, shift \mods: \to", 0
.endm
    ADR x9, ou_pos
    mov w10, #4
    mov w11, #5
    mov w12, #6
    stp w10, w11, [x9]
    str w12, [x9, #8]
    ADR x9, ou_kind
    mov w10, #OK_TEST
    str w10, [x9]
    bl look
    cmp w0, #0
    cset w0, eq
    CHECK "no test block, no screen", 0
    ADR x9, tb_there
    mov w10, #1
    str w10, [x9]
    bl look
    cmp w0, #1
    cset w0, eq
    CHECK "the test block is found", 0
    CKCALL open_test
    mov w0, #F_CMD
    bl txt
    CSTR x1, "hello"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "with its message", 0
    ADR x9, ou_tv
    ldr w9, [x9, #TV_MODE]
    cmp w9, #1
    cset w0, eq
    CHECK "and its mode", 0
    TCY 0, 0, 1
    TCY 1, 0, 2
    TCY 2, 0, 3
    TCY 3, 0, 0
    TCY 0, 1, 3
    TCY 3, 1, 2
    TCY 1, 0, 2
    mov w0, #VK_RETURN
    mov w1, #0
    CKCALL _oui_key
    ADR x9, tb_got
    ldr w9, [x9]
    cmp w9, #0
    ccmp w0, #1, #0, eq
    cset w0, eq
    CHECK "Enter is not Done", 0
    ADR x0, ou_te
    CSTR x1, "good bye"
    bl _textedit_set
    mov w0, #B_DONE
    CKCALL _oui_act
    ADR x19, tb_got
    ldr w9, [x19]
    cmp w9, #1
    cset w0, eq
    CHECK "Done sends once", 0
    ldp w9, w10, [x19, #4]
    ldp w11, w12, [x19, #12]
    cmp w9, #4
    ccmp w10, #5, #0, eq
    ccmp w11, #6, #0, eq
    ccmp w12, #2, #0, eq
    cset w0, eq
    CHECK "the place and the mode", 0
    add x0, x19, #24
    CSTR x1, "good bye"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "and the message", 0
    CSTR x0, "opui"
    bl _t_done
    LEAVE

; a test block at 4 5 6. Not global: the game has functions of these names
.zerofill __DATA,__bss,tb_there,4,2
.zerofill __DATA,__bss,tb_got,24+256,3          ; how often, x, y, z, mode; the message
.p2align 2
_tb_view:
    ADR x9, tb_there
    ldr w0, [x9]
    cbz w0, 1f
    CSTR x9, "hello"
    mov w10, #1
    str x9, [x4]
    str w10, [x4, #8]
1:  ret
.p2align 2
_tb_edit:
    ENTER
    ADR x9, tb_got
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    stp w1, w2, [x9, #4]
    ldr w10, [x4, #8]
    stp w3, w10, [x9, #12]
    add x0, x9, #24
    ldr x1, [x4]
    mov x2, #256
    bl _strlcpy
    mov w0, #1
    LEAVE
