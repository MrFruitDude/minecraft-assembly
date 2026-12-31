; Stacks for the loot and mining tests, on the real item.s and nbt.s.
.include "macros.inc"
.include "parity.inc"

; _mk_stack(SK*, cstr item, w2 count, cstr enchantment or NULL, w4 level): replaces what is in SK.
; Stops the test when the item does not exist.
FN _mk_stack
    ENTER 96
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov w23, w4
    bl _item_clear
    mov x0, x20
    bl _item_find
    tbnz w0, #31, 8f
    mov w1, w0
    mov x0, x19
    mov w2, w21
    bl _item_set
    cbz x22, 9f
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:enchantments"
    bl _nbtw_begin
    mov x0, sp
    mov x1, x22
    mov x2, x23
    bl _nbtw_int
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    add x0, sp, #32
    ldp x1, x2, [sp]
    bl _nbtr_root
    mov x0, x19
    add x1, sp, #32
    bl _item_comp_set
    mov x0, sp
    bl _nbtw_free
    b 9f
8:  mov x0, x20
    bl _puts
    CSTR x0, "no such item in the pack"
    bl _rt_panic
9:  LEAVE
