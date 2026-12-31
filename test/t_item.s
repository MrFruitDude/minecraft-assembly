; item.s: stacks, components, inventory, durability and NBT, over test/stub_items.s.
;   tools/t.sh item nbt ../test/stub_items
; Cases named after Horizon's tests take their values from crates/horizon-client/src/menu.rs (tests
; module) and crates/horizon-items/src/item_nbt.rs. The others are worked out by hand from the rules.
.include "test.inc"
.include "parity.inc"
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,sa,SK_SIZE,4
.zerofill __DATA,__bss,sb,SK_SIZE,4
.zerofill __DATA,__bss,text,8192,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,nv2,48,4

.macro S text                       ; pointer to a string, in a data table
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "\text"
    .section __DATA,__data
    .quad Ls\@
.endm
.section __DATA,__data
.p2align 3
.macro SAME a, b, want
    S "\a"
    S "\b"
    .quad \want
.endm
same:
    SAME "stone*1", "stone*64", 1
    SAME "stone*1", "dirt*1", 0
    SAME "diamond_pickaxe*1/3", "diamond_pickaxe*1/3", 1
    SAME "diamond_pickaxe*1/3", "diamond_pickaxe*1", 0
    SAME "stone*1+h", "stone*1", 0
    SAME "stone*1", "stone*1+h", 0
    SAME "stone*1+h", "stone*5+h", 1
    SAME "stone*1+h", "stone*1+c", 0
    SAME "air*0", "air*0", 1
    SAME "stone*0", "air*0", 1
    SAME "stone*1", "stone*0", 0
    .quad 0
; stack: max, damageable, damaged, stackable, slot worn in, wearable, fuel
.macro PROP a, max, able, dmg, stk, eq, ok, fuel
    S "\a"
    .long \max, \able, \dmg, \stk, \eq, \ok, \fuel, 0
.endm
props:
    PROP "stone*1", 64, 0, 0, 1, 0, 1, 0
    PROP "snowball*1", 16, 0, 0, 1, 0, 1, 0
    PROP "stone*1+a", 1, 0, 0, 0, 0, 1, 0
    PROP "stone*1+i", 16, 0, 0, 1, 0, 1, 0
    PROP "diamond_pickaxe*1+k", 99, 1, 0, 1, 0, 1, 0
    PROP "diamond_pickaxe*1", 1, 1, 0, 0, 0, 1, 0
    PROP "diamond_pickaxe*1/5", 1, 1, 1, 0, 0, 1, 0
    PROP "diamond_pickaxe*1/5+c", 1, 0, 0, 0, 0, 1, 0
    PROP "diamond_pickaxe*1/5+d", 1, 0, 0, 0, 0, 1, 0
    PROP "stick*1/3+b", 64, 1, 1, 0, 0, 1, 100
    PROP "stick*1+b", 64, 0, 0, 1, 0, 1, 100
    PROP "stick*1/3", 64, 0, 0, 1, 0, 1, 100
    PROP "iron_boots*1", 1, 1, 0, 0, 1, 1, 0
    PROP "shield*1", 1, 1, 0, 0, 6, 1, 0
    PROP "stone*1+e", 64, 0, 0, 1, 4, 1, 0
    PROP "stone*1+f", 64, 0, 0, 1, 4, 0, 0
    PROP "stone*1+l", 64, 0, 0, 1, 4, 1, 0
    PROP "lava_bucket*1", 1, 0, 0, 0, 0, 1, 20000
    PROP "stone*2+n", 64, 0, 0, 1, 0, 1, 20
    PROP "coal*2+o", 64, 0, 0, 1, 0, 1, 0
    .quad 0
; stack, amount, flags -> result, stack after
.macro HURT a, amount, flags, ret, after
    S "\a"
    S "\after"
    .long \amount, \flags, \ret, 0
.endm
hurts:
    HURT "diamond_pickaxe*1", 1, 0, 1, "diamond_pickaxe*1/1"
    HURT "diamond_pickaxe*1/1559", 1, 0, 1, "diamond_pickaxe*1/1560"
    HURT "diamond_pickaxe*1/1560", 1, 0, 2, "-"
    HURT "diamond_pickaxe*1/1550", 100, 0, 2, "-"
    HURT "diamond_pickaxe*1/1550", 100, 2, 1, "diamond_pickaxe*1/1560"
    HURT "diamond_pickaxe*1/1560", 1, 2, 0, "diamond_pickaxe*1/1560"
    HURT "diamond_pickaxe*1", 1, 1, 0, "diamond_pickaxe*1"
    HURT "diamond_pickaxe*1", 0, 0, 0, "diamond_pickaxe*1"
    HURT "diamond_pickaxe*1+c", 9, 0, 0, "diamond_pickaxe*1+c"
    HURT "diamond_pickaxe*1/5", -3, 0, 1, "diamond_pickaxe*1/2"
    HURT "stone*5", 1, 0, 0, "stone*5"
    HURT "stick*5/19+b", 1, 0, 2, "stick*4/20+b"
    .quad 0
; inventory, stack, selected, creative -> result, inventory, what is left
.macro ADD inv, a, sel, creative, ret, after, left
    S "\inv"
    S "\a"
    S "\after"
    S "\left"
    .long \sel, \creative, \ret, 0
.endm
adds:
    ; inventory_add_respects_component_cap_and_remainder
    ADD "0=stone*15+i 1-35=dirt*64", "stone*8+i", 0, 0, 0, "0=stone*16+i 1-35=dirt*64", "stone*7+i"
    ; inventory_add_rejects_air_and_empty_stacks
    ADD "", "air*0", 0, 0, 0, "", "-"
    ADD "", "stone*0", 0, 0, 0, "", "-"
    ; inventory_add_merging_follows_the_stacks_own_durability_components
    ADD "0=stick*5/3+b", "stick*5/3+b", 0, 0, 1, "0-1=stick*5/3+b", "-"
    ; the selected slot, then the offhand, then 0..35 (Inventory.getSlotWithRemainingSpace)
    ADD "0=stone*1 4=stone*1 40=stone*1", "stone*2", 4, 0, 1, "0=stone*1 4=stone*3 40=stone*1", "-"
    ADD "0=stone*1 4=stone*64 40=stone*1", "stone*2", 4, 0, 1, "0=stone*1 4=stone*64 40=stone*3", "-"
    ADD "3=stone*60 4=stone*63 40=stone*62", "stone*10", 4, 0, 1, "0=stone*3 3-4=stone*64 40=stone*64", "-"
    ADD "0-35=dirt*64", "stone*3", 0, 0, 0, "0-35=dirt*64", "stone*3"
    ADD "0-35=dirt*64", "stone*3", 0, 1, 1, "0-35=dirt*64", "-"
    ADD "0-35=dirt*64", "diamond_pickaxe*1/3", 0, 1, 1, "0-35=dirt*64", "-"
    ADD "0-35=dirt*64", "diamond_pickaxe*1/3", 0, 0, 0, "0-35=dirt*64", "diamond_pickaxe*1/3"
    ADD "0-34=dirt*64", "diamond_pickaxe*1/3", 0, 0, 1, "0-34=dirt*64 35=diamond_pickaxe*1/3", "-"
    ADD "0=snowball*15", "snowball*20", 0, 0, 1, "0-1=snowball*16 2=snowball*3", "-"
    .quad 0
; inventory, selected, slot -> selected, inventory (crates/horizon-world/src/player_inventory.rs pick_slot)
.macro PICK inv, sel, slot, sel2, after
    S "\inv"
    S "\after"
    .long \sel, \slot, \sel2, 0
.endm
picks:
    PICK "0=dirt*1 20=stone*5", 0, 20, 1, "0=dirt*1 1=stone*5"
    PICK "0-8=dirt*1 20=stone*5", 3, 20, 3, "0-2=dirt*1 3=stone*5 4-8=dirt*1 20=dirt*1"
    PICK "0-8=dirt*1 3=stick*1+m 4=stick*1+m 20=stone*5", 3, 20, 5, "0-2=dirt*1 3-4=stick*1+m 5=stone*5 6-8=dirt*1 20=dirt*1"
    PICK "0-7=dirt*1 20=stone*5", 6, 20, 8, "0-7=dirt*1 8=stone*5"
    PICK "0-8=stick*1+m 20=stone*5", 7, 20, 7, "0-6=stick*1+m 7=stone*5 8=stick*1+m 20=stick*1+m"
    .quad 0
; id -> item text ("-" none)
.macro ID id, want
    S "\id"
    S "\want"
.endm
ids:
    ID "minecraft:stone", "stone*1"
    ID "stone", "stone*1"
    ID ":stone", "stone*1"
    ID "Stone", "-"
    ID "minecraft:air", "-"
    ID "", "-"
    ID "other:stone", "-"
    ID "minecraft:no_such_item", "-"
    .quad 0
.p2align 3
; count tag type (0 none), value or float bits, wanted count (item_nbt.rs count table; float 64 from
; nbt_value.rs number, which cuts the fraction)
counts:
    .long 0, 0, 1,  3, -1, 1,  3, 0, 1,  3, 1, 1,  3, 2, 2,  3, 64, 64,  3, 99, 99,  3, 100, 1
    .long 3, 255, 1,  3, 256, 1,  3, 0x7fffffff, 1,  1, 1, 1,  5, 0x3fc00000, 1,  8, 0, 1
    .long 5, 0x42800000, 64,  4, 5, 5,  2, 7, 7,  -1, 0, 0

; A stack with components in no order, some without a namespace, damage among them, a duplicate-free
; nested compound out of order, and a list of mixed types with its wrappers. Hand-made bytes.
.macro KEY type, len, text
    .byte \type, 0, \len
    .ascii "\text"
.endm
messy:
    .byte 10, 0, 0
    KEY 8, 2, "id"
    .byte 0, 15
    .ascii "minecraft:stick"
    KEY 1, 5, "count"
    .byte 7
    KEY 10, 10, "components"
    KEY 10, 21, "minecraft:custom_data"
    KEY 1, 1, "z"
    .byte 1
    KEY 9, 1, "a"
    .byte 10, 0, 0, 0, 3            ; [1b, "x", {"": 2b}] as vanilla wraps it
    KEY 1, 0, ""
    .byte 1, 0
    KEY 8, 0, ""
    .byte 0, 1, 'x', 0
    KEY 10, 0, ""
    KEY 1, 0, ""
    .byte 2, 0, 0
    .byte 0
    KEY 3, 6, "damage"
    .byte 0, 0, 0, 9
    KEY 3, 14, "max_stack_size"     ; the item's own value: left out
    .byte 0, 0, 0, 64
    KEY 3, 10, "max_damage"
    .byte 0, 0, 0, 20
    KEY 10, 7, "!lodged"
    .byte 0
    .byte 0
    .byte 0
messy_end:
; What must come out: sorted keys, damage last
clean:
    .byte 10, 0, 0
    KEY 10, 0, ""
    KEY 8, 2, "id"
    .byte 0, 15
    .ascii "minecraft:stick"
    KEY 3, 5, "count"
    .byte 0, 0, 0, 7
    KEY 10, 10, "components"
    KEY 10, 17, "!minecraft:lodged"
    .byte 0
    KEY 10, 21, "minecraft:custom_data"
    KEY 9, 1, "a"
    .byte 10, 0, 0, 0, 3
    KEY 1, 0, ""
    .byte 1, 0
    KEY 8, 0, ""
    .byte 0, 1, 'x', 0
    KEY 10, 0, ""
    KEY 1, 0, ""
    .byte 2, 0, 0
    KEY 1, 1, "z"
    .byte 1, 0
    KEY 3, 20, "minecraft:max_damage"
    .byte 0, 0, 0, 20
    KEY 3, 16, "minecraft:damage"
    .byte 0, 0, 0, 9
    .byte 0
    .byte 0
    .byte 0
clean_end:
.text

; slot function of the inventory for _ts_load and _ts_dump
invslot:
    lsl w9, w1, #5
    add x0, x0, x9
    ret

FN _main
    ENTER 32
    bl _ts_init

    ; ---- equality
    ADR x19, same
    mov w20, #0
1:  ldr x1, [x19]
    cbz x1, 2f
    ADR x0, sa
    bl _ts_parse
    ldr x1, [x19, #8]
    ADR x0, sb
    bl _ts_parse
    ADR x0, sa
    ADR x1, sb
    CKCALL _item_same
    ldr x9, [x19, #16]
    cmp x9, w0, uxtw
    cset w0, eq
    CHECK "same", x20
    add x19, x19, #24
    add w20, w20, #1
    b 1b

    ; ---- properties
2:  ADR x19, props
    mov w20, #0
    ADR x21, sa
1:  ldr x1, [x19]
    cbz x1, 2f
    mov x0, x21
    bl _ts_parse
.macro PCHECK fn, off, what
    mov x0, x21
    CKCALL \fn
    ldr w9, [x19, #\off]
    cmp w0, w9
    cset w0, eq
    CHECK "\what", x20
.endm
    PCHECK _item_max, 8, "max"
    PCHECK _item_damageable, 12, "damageable"
    PCHECK _item_damaged, 16, "damaged"
    PCHECK _item_stackable, 20, "stackable"
    PCHECK _item_eqslot, 24, "slot worn in"
    mov x0, x21
    bl _item_eqslot
    ldr w9, [x19, #28]
    cmp w1, w9
    cset w0, eq
    CHECK "wearable", x20
    PCHECK _item_fuel, 32, "fuel"
    add x19, x19, #40
    add w20, w20, #1
    b 1b

    ; ---- durability
2:  ADR x19, hurts
    mov w20, #0
1:  ldr x1, [x19]
    cbz x1, 2f
    ADR x0, sa
    bl _ts_parse
    ADR x0, sa
    ldp w1, w2, [x19, #16]
    CKCALL _item_hurt
    ldr w9, [x19, #24]
    cmp w0, w9
    cset w0, eq
    CHECK "hurt result", x20
    ADR x0, text
    ADR x1, sa
    bl _ts_print
    ADR x0, text
    ldr x1, [x19, #8]
    CSTR x2, "hurt"
    mov w3, w20
    bl _ts_check
    add x19, x19, #32
    add w20, w20, #1
    b 1b

    ; ---- adding to the inventory
2:  ADR x19, adds
    mov w20, #0
    ADR x21, iv
1:  ldr x22, [x19]
    cbz x22, 2f
    mov x0, x21
    CKCALL _inv_clear
    ldr w9, [x19, #32]
    str w9, [x21, #IV_SELECTED]
    mov x0, x21
    ADR x1, invslot
    mov x2, x22
    bl _ts_load
    ADR x0, sa
    ldr x1, [x19, #8]
    bl _ts_parse
    mov x0, x21
    ADR x1, sa
    ldr w2, [x19, #36]
    CKCALL _inv_give
    ldr w9, [x19, #40]
    cmp w0, w9
    cset w0, eq
    CHECK "add result", x20
    ADR x0, text
    mov x1, x21
    ADR x2, invslot
    mov w3, #IV_N
    bl _ts_dump
    ADR x0, text
    ldr x1, [x19, #16]
    CSTR x2, "add"
    mov w3, w20
    bl _ts_check
    ADR x0, text
    ADR x1, sa
    bl _ts_print
    ADR x0, text
    ldr x1, [x19, #24]
    CSTR x2, "add leftover"
    mov w3, w20
    bl _ts_check
    add x19, x19, #48
    add w20, w20, #1
    b 1b

    ; ---- picking a slot into the hotbar
2:  ADR x19, picks
    mov w20, #0
1:  ldr x22, [x19]
    cbz x22, 2f
    mov x0, x21
    bl _inv_clear
    ldr w9, [x19, #16]
    str w9, [x21, #IV_SELECTED]
    mov x0, x21
    ADR x1, invslot
    mov x2, x22
    bl _ts_load
    mov x0, x21
    ldr w1, [x19, #20]
    CKCALL _inv_pick
    ldr w9, [x21, #IV_SELECTED]
    ldr w10, [x19, #24]
    cmp w9, w10
    cset w0, eq
    CHECK "picked hotbar slot", x20
    ADR x0, text
    mov x1, x21
    ADR x2, invslot
    mov w3, #IV_N
    bl _ts_dump
    ADR x0, text
    ldr x1, [x19, #8]
    CSTR x2, "pick"
    mov w3, w20
    bl _ts_check
    add x19, x19, #32
    add w20, w20, #1
    b 1b

    ; ---- split, merge, swap, consume, find, count and references
2:  mov x0, x21
    bl _inv_clear
    mov x0, x21
    ADR x1, invslot
    CSTR x2, "3=stone*10+h"
    bl _ts_load
    ldr x22, [x21, #3*SK_SIZE+SK_COMP]
    mov x0, x21
    mov w1, #3
    mov w2, #4
    ADR x3, sa
    CKCALL _inv_remove
    ldr w9, [x22, #CM_REFS]
    cmp w9, #2
    cset w0, eq
    CHECK "references after a split", xzr
    ADR x0, sb
    ADR x1, sa
    CKCALL _item_copy
    ldr w9, [x22, #CM_REFS]
    cmp w9, #3
    cset w0, eq
    CHECK "references after a copy", xzr
    ADR x0, sb
    ADR x1, sb
    CKCALL _item_copy
    ldr w9, [x22, #CM_REFS]
    cmp w9, #3
    cset w0, eq
    CHECK "references after a copy onto itself", xzr
    add x0, x21, #3*SK_SIZE
    ADR x1, sa
    mov w2, #64
    CKCALL _item_merge
    cmp w0, #4
    cset w0, eq
    CHECK "merged count", xzr
    ldr w9, [x22, #CM_REFS]
    cmp w9, #2
    cset w0, eq
    CHECK "references after a merge", xzr
    add x0, x21, #3*SK_SIZE
    ADR x1, sb
    mov w2, #12
    CKCALL _item_merge
    cmp w0, #2
    cset w0, eq
    CHECK "merged up to a limit", xzr
    mov x0, x21
    ADR x1, sb
    CKCALL _inv_find
    cmp w0, #3
    cset w0, eq
    CHECK "find", xzr
    ldr w1, [x21, #3*SK_SIZE]
    mov x0, x21
    CKCALL _inv_count
    cmp w0, #12
    cset w0, eq
    CHECK "count", xzr
    mov x0, x21
    mov w1, #3
    mov w2, #40
    CKCALL _inv_swap
    mov x0, x21
    mov w1, #40
    mov w2, #0
    CKCALL _inv_consume
    mov x0, x21
    mov w1, #40
    mov w2, #1
    CKCALL _inv_consume
    ADR x0, text
    mov x1, x21
    ADR x2, invslot
    mov w3, #IV_N
    bl _ts_dump
    ADR x0, text
    CSTR x1, "40=stone*11+h"
    CSTR x2, "swap and consume"
    mov w3, #0
    bl _ts_check
    mov x0, x21                     ; add and pick: the old hotbar stack moves to a free slot
    bl _inv_clear
    str wzr, [x21, #IV_SELECTED]
    mov x0, x21
    ADR x1, invslot
    CSTR x2, "0-8=dirt*1"
    bl _ts_load
    mov x0, x21
    ADR x1, sb
    CKCALL _inv_add_pick
    ADR x0, text
    mov x1, x21
    ADR x2, invslot
    mov w3, #IV_N
    bl _ts_dump
    ADR x0, text
    CSTR x1, "0=stone*2+h 1-9=dirt*1"
    CSTR x2, "add and pick"
    mov w3, #0
    bl _ts_check
    ldr w9, [x22, #CM_REFS]
    cmp w9, #1
    cset w0, eq
    CHECK "references at the end", xzr
    mov x0, #0
    CKCALL _item_comp_release
    mov x0, #0
    CKCALL _item_comp_retain

    ; ---- NBT: ids
    ADR x19, ids
    mov w20, #0
1:  ldr x22, [x19]
    cbz x22, 2f
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, nw
    CSTR x1, "id"
    mov x2, x22
    bl _nbtw_string
    bl readback
    ADR x0, text
    ADR x1, sa
    bl _ts_print
    ADR x0, text
    ldr x1, [x19, #8]
    CSTR x2, "id"
    mov w3, w20
    bl _ts_check
    add x19, x19, #16
    add w20, w20, #1
    b 1b

    ; ---- NBT: counts, under both names
2:  mov w23, #0
3:  ADR x19, counts
    mov w20, #0
    CSTR x24, "count"
    CSTR x9, "Count"
    cmp w23, #0
    csel x24, x24, x9, eq
1:  ldr w22, [x19]
    tbnz w22, #31, 2f
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, nw
    CSTR x1, "id"
    CSTR x2, "minecraft:stone"
    bl _nbtw_string
    ADR x0, nw
    mov x1, x24
    ldrsw x2, [x19, #4]
    cbz w22, 5f
    cmp w22, #1
    b.eq 11f
    cmp w22, #2
    b.eq 12f
    cmp w22, #3
    b.eq 13f
    cmp w22, #4
    b.eq 14f
    cmp w22, #5
    b.eq 15f
    CSTR x2, "1"
    bl _nbtw_string
    b 5f
11: bl _nbtw_byte
    b 5f
12: bl _nbtw_short
    b 5f
13: bl _nbtw_int
    b 5f
14: bl _nbtw_long
    b 5f
15: fmov s0, w2
    bl _nbtw_float
5:  bl readback
    ADR x9, sa
    ldr w9, [x9, #SK_COUNT]
    ldr w10, [x19, #8]
    cmp w9, w10
    cset w0, eq
    CHECK "NBT count", x20
    add x19, x19, #12
    add w20, w20, #1
    b 1b
2:  add w23, w23, #1
    cmp w23, #2
    b.lo 3b

    ; ---- NBT: a messy stack comes out clean, byte for byte
    ADR x0, nv
    ADR x1, messy
    ADR x2, messy_end
    sub x2, x2, x1
    bl _nbtr_root
    CHECK "messy is NBT", xzr
    ADR x0, sa
    ADR x1, nv
    CKCALL _item_nbt_read
    CHECK "messy read", xzr
    ADR x9, sa
    ldr w9, [x9, #SK_DAMAGE]
    cmp w9, #9
    cset w0, eq
    CHECK "messy damage", xzr
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, nw
    CSTR x1, ""
    ADR x2, sa
    CKCALL _item_nbt_write
    ADR x0, nw
    bl _nbtw_end
    ADR x9, nw
    ldp x0, x10, [x9]
    ADR x1, clean
    ADR x9, clean_end
    sub x9, x9, x1
    cmp x10, x9
    cset w22, eq
    b.ne 1f
    ADR x1, clean
    mov x2, x10
    bl _memcmp
    cmp w0, #0
    cset w22, eq
1:  mov w0, w22
    CHECK "clean bytes", xzr
    ADR x0, nv                      ; read again: the same stack
    ADR x9, nw
    ldp x1, x2, [x9]
    bl _nbtr_root
    ADR x0, nv2
    ADR x1, nv
    CSTR x2, ""
    bl _nbtr_get
    ADR x0, sb
    ADR x1, nv2
    bl _item_nbt_read
    ADR x0, sa
    ADR x1, sb
    bl _item_same
    CHECK "read back the same", xzr
    ADR x0, sa
    CSTR x1, "!minecraft:lodged"
    ADR x2, nv
    CKCALL _item_comp_get
    cmp w0, #10
    cset w0, eq
    CHECK "component lookup", xzr
    ADR x0, nw
    bl _nbtw_free

    ; ---- NBT: the player's inventory and equipment there and back
    mov x0, x21
    bl _inv_clear
    mov x0, x21
    ADR x1, invslot
    CSTR x2, "0=stone*64 5=stick*5/3+b 35=potion*1+j 36=iron_boots*1/4 39=carved_pumpkin*1+g 40=shield*1"
    bl _ts_load
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, nw
    mov x1, x21
    CKCALL _inv_nbt_write
    ADR x0, nw
    bl _nbtw_end
    ADR x0, nv
    ADR x9, nw
    ldp x1, x2, [x9]
    bl _nbtr_root
    CHECK "inventory is NBT", xzr
    ADR x0, nv2
    ADR x1, nv
    CSTR x2, "Inventory"
    bl _nbtr_get
    ADR x9, nv2
    ldr w9, [x9, #20]
    cmp w9, #3
    cset w0, eq
    CHECK "inventory list length", xzr
    mov x0, x21
    bl _inv_clear
    mov x0, x21
    ADR x1, invslot
    CSTR x2, "1-40=dirt*1"
    bl _ts_load
    mov x0, x21
    ADR x1, nv
    CKCALL _inv_nbt_read
    ADR x0, text
    mov x1, x21
    ADR x2, invslot
    mov w3, #IV_N
    bl _ts_dump
    ADR x0, text
    CSTR x1, "0=stone*64 5=stick*5/3+b 35=potion*1+j 36=iron_boots*1/4 39=carved_pumpkin*1+g 40=shield*1"
    CSTR x2, "inventory there and back"
    mov w3, #0
    bl _ts_check
    ADR x0, nw
    bl _nbtw_free

    CSTR x0, "item"
    bl _t_done
    LEAVE

; ends the root in nw, reads it as a stack into sa and frees it
readback:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, nw
    bl _nbtw_end
    ADR x0, nv
    ADR x9, nw
    ldp x1, x2, [x9]
    bl _nbtr_root
    ADR x0, sa
    ADR x1, nv
    CKCALL _item_nbt_read
    ADR x0, nw
    bl _nbtw_free
    ldp x29, x30, [sp], #16
    ret
