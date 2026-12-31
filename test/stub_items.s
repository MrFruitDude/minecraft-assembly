; Stand-in for pack.s with a few items, blocks, tags and cooking recipes, for t_item and t_menu, plus
; a text form of stacks for the test tables. Ids are this file's own; tests find items by name.
; Stack text: item*count[/damage][+component letter], without "minecraft:". Letters: see _ts_comps.
.include "macros.inc"
.include "parity.inc"

.macro STR label, text
\label: .asciz "\text"
.endm

.ifndef REAL                        ; -defsym REAL=1: the real pack.s and recipe.s instead
.section __DATA,__data
.p2align 4
Lstrings:
    .byte 0
STR Lc_block, "Block"
STR Lc_shulker, "ShulkerBoxBlock"
STR Lc_chest, "ChestBlock"
Lstrings_items:
; Every item: name, stack size, durability, IT_EQSLOT, remainder id, burn ticks, block id + 1
.macro ITEMS m
    \m air, 64, 0, 0, 0, 0, 0
    \m stone, 64, 0, 0, 0, 0, 1
    \m dirt, 64, 0, 0, 0, 0, 1
    \m cobblestone, 64, 0, 0, 0, 0, 1
    \m oak_log, 64, 0, 0, 0, 300, 1
    \m oak_planks, 64, 0, 0, 0, 300, 1
    \m coal, 64, 0, 0, 0, 1600, 0
    \m stick, 64, 0, 0, 0, 100, 0
    \m diamond, 64, 0, 0, 0, 0, 0
    \m raw_iron, 64, 0, 0, 0, 0, 0
    \m iron_ingot, 64, 0, 0, 0, 0, 0
    \m bucket, 16, 0, 0, 0, 0, 0
    \m lava_bucket, 1, 0, 0, Lid_bucket, 20000, 0
    \m water_bucket, 1, 0, 0, Lid_bucket, 0, 0
    \m iron_helmet, 1, 165, 4, 0, 0, 0
    \m diamond_chestplate, 1, 528, 3, 0, 0, 0
    \m leather_leggings, 1, 75, 2, 0, 0, 0
    \m iron_boots, 1, 195, 1, 0, 0, 0
    \m shield, 1, 336, 6, 0, 0, 0
    \m carved_pumpkin, 64, 0, 4, 0, 0, 1
    \m diamond_pickaxe, 1, 1561, 0, 0, 0, 0
    \m shulker_box, 1, 0, 0, 0, 0, 2
    \m chest, 64, 0, 0, 0, 300, 3
    \m potion, 1, 0, 0, 0, 0, 0
    \m snowball, 16, 0, 0, 0, 0, 0
    \m test_tool, 1, 5, 0, 0, 0, 0
    \m test_catalyst, 64, 0, 0, Lid_test_catalyst, 0, 0
    \m potato, 64, 0, 0, 0, 0, 0
.endm
.macro IDNAME name, a, b, c, d, e, f
.set Lid_\name, Lnitems
.set Lnitems, Lnitems+1
Lname_\name: .asciz "minecraft:\name"
.endm
.set Lnitems, 0
    ITEMS IDNAME
    .p2align 4
.macro IDREC name, stack, dmg, eq, rem, burn, block
    .long Lname_\name - Lstrings
    .short \block, \stack
    .long \dmg
    .space 24
    .byte \eq, 0
    .short \rem
    .long \burn, 0
    .space 16
.endm
Litems:
    ITEMS IDREC
Lblocks:                            ; ids 0..2, only their class
.macro BLOCK class
    .space BK_CLASS
    .long \class - Lstrings
    .space BK_SIZE - BK_CLASS - 4
.endm
    BLOCK Lc_block
    BLOCK Lc_shulker
    BLOCK Lc_chest
.macro RECIPE type, ing
    .long 0
    .byte \type, 0, 0, 1
    .long \ing
    .space RC_SIZE - 12
.endm
Lrecipes:
    RECIPE RT_SHAPED, 1
    RECIPE RT_SMELTING, 1           ; raw iron
    RECIPE RT_SMELTING, 2           ; tag 0: logs
    RECIPE RT_SMELTING, 3           ; potato
    RECIPE RT_BLASTING, 1
    RECIPE RT_SMOKING, 3
Lrecipes_end:
Lrecdata:                           ; ingredient words at 1..3, their lists after them
    .long 0, 4, 0x80000000, 6
    .long 1, Lid_raw_iron
    .long 1, Lid_potato
Lrecdata_end:

.endif

; Component letters: name, kind, text, value. See Lcomp.
.section __DATA,__data
.p2align 3
.macro COMP letter, name, kind, text, value
    .section __TEXT,__cstring,cstring_literals
Lk\@: .asciz "\name"
Lt\@: .asciz "\text"
    .section __DATA,__data
    .quad Lk\@, Lt\@
    .long \letter, \kind, \value, 0
.set NCOMPS, NCOMPS+1
.endm
.set NCOMPS, 0
.globl _ts_comps
_ts_comps:                          ; kinds: 0 {}, 1 int, 2 string, 3 {text: value}, 4 {slot: head, allowed_entities: text}
                                    ; 5 {text: water}, 6 {burn_time: value, speed_multiplier: 1}, 7 {slot: text}, 8 the same for nobody
    COMP 'a', "!minecraft:max_stack_size", 0, "", 0
    COMP 'b', "minecraft:max_damage", 1, "", 20
    COMP 'c', "minecraft:unbreakable", 0, "", 0
    COMP 'd', "!minecraft:max_damage", 0, "", 0
    COMP 'e', "minecraft:equippable", 4, "", 0
    COMP 'f', "minecraft:equippable", 4, "minecraft:horse", 0
    COMP 'g', "minecraft:enchantments", 3, "minecraft:binding_curse", 1
    COMP 'h', "minecraft:custom_name", 2, "Bob", 0
    COMP 'i', "minecraft:max_stack_size", 1, "", 16
    COMP 'j', "minecraft:potion_contents", 5, "potion", 0
    COMP 'k', "minecraft:max_stack_size", 1, "", 99
    COMP 'l', "minecraft:equippable", 4, "#minecraft:riders", 0
    COMP 'm', "minecraft:enchantments", 3, "minecraft:unbreaking", 3
    COMP 'n', "minecraft:cooking_fuel", 6, "", 20
    COMP 'o', "!minecraft:cooking_fuel", 0, "", 0
    COMP 'p', "!minecraft:equippable", 0, "", 0
    COMP 'q', "minecraft:equippable", 7, "feet", 0
    COMP 'r', "minecraft:equippable", 8, "head", 0
    COMP 's', "minecraft:equippable", 4, "player", 0

.zerofill __DATA,__bss,Lsamples,1024,4  ; SK by letter index

.ifndef REAL
; _pack_str(w0 offset) -> cstr
FN _pack_str
    ADR x9, Lstrings
    add x0, x9, w0, uxtw
    ret

; _pack_sec(w0 section, u64 *bytes or NULL) -> pointer
FN _pack_sec
    mov x10, #0
    cmp w0, #SEC_BLOCKS
    b.ne 1f
    ADR x9, Lblocks
    mov x10, #3*BK_SIZE
1:  cmp w0, #SEC_ITEMS
    b.ne 2f
    ADR x9, Litems
    mov x10, #Lnitems*IT_SIZE
2:  cmp w0, #SEC_RECIPES
    b.ne 3f
    ADR x9, Lrecipes
    mov x10, #Lrecipes_end-Lrecipes
3:  cmp w0, #SEC_RECDATA
    b.ne 4f
    ADR x9, Lrecdata
    mov x10, #Lrecdata_end-Lrecdata
4:  cbnz x10, 5f
    CSTR x0, "stub_items: no such section"
    bl _rt_panic
5:  cbz x1, 6f
    str x10, [x1]
6:  mov x0, x9
    ret

; _item_rec(w0 item) -> IT*
FN _item_rec
    cmp w0, #Lnitems
    b.hs 1f
    lsl w10, w0, #6
    ADR x9, Litems
    add x0, x9, x10
    ret
1:  CSTR x0, "stub_items: item id out of range"
    bl _rt_panic

; _item_find(cstr name) -> id or -1
FN _item_find
    ENTER
    mov x19, x0
    mov w20, #0
1:  mov w0, w20
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add w20, w20, #1
    cmp w20, #Lnitems
    b.lo 1b
    mov w20, #-1
2:  mov w0, w20
    LEAVE

; _ent_find(cstr) -> 7 for the player, else -1
FN _ent_find
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, "minecraft:player"
    bl _strcmp
    cmp w0, #0
    mov w9, #7
    csinv w0, w9, wzr, eq
    ldp x29, x30, [sp], #16
    ret

; Tags: 0 item logs = {oak_log}, 1 entity riders = {player}
FN _tag_find
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x1
    CSTR x1, "minecraft:riders"
    bl _strcmp
    cbz w0, 1f
    ldr x0, [sp, #24]
    CSTR x1, "minecraft:logs"
    bl _strcmp
    cmp w0, #0
    csetm w0, ne
    b 2f
1:  mov w0, #1
2:  ldp x29, x30, [sp], #32
    ret
FN _tag_has
    mov w9, #7
    mov w10, #Lid_oak_log
    cmp w0, #0
    csel w9, w10, w9, eq
    cmp w1, w9
    cset w0, eq
    ret

.endif
; ---------------------------------------------------------------- stacks as text
.text
.p2align 2

; comp(SK*, w1 letter index): gives a stack that letter's components
Lcomp:
    ENTER 80
    ; [sp] NW, [sp,#32] NV
    mov x19, x0
    ADR x20, _ts_comps
    add x20, x20, w1, uxtw #4
    add x20, x20, w1, uxtw #4
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    ldr w21, [x20, #20]
    ldr x1, [x20]
    mov x0, sp
    cmp w21, #1
    b.eq 1f
    cmp w21, #2
    b.eq 2f
    bl _nbtw_begin
    cbz w21, 8f
    cmp w21, #3
    b.eq 3f
    cmp w21, #5
    b.eq 5f
    cmp w21, #6
    b.eq 6f
    b.hi 7f
    mov x0, sp
    CSTR x1, "slot"
    CSTR x2, "head"
    bl _nbtw_string
    ldr x2, [x20, #8]
    ldrb w9, [x2]
    cbz w9, 8f
    mov x0, sp
    CSTR x1, "allowed_entities"
    bl _nbtw_string
    b 8f
1:  ldrsw x2, [x20, #24]
    bl _nbtw_int
    b 9f
2:  ldr x2, [x20, #8]
    bl _nbtw_string
    b 9f
3:  mov x0, sp
    ldr x1, [x20, #8]
    ldrsw x2, [x20, #24]
    bl _nbtw_int
    b 8f
5:  mov x0, sp
    ldr x1, [x20, #8]
    CSTR x2, "minecraft:water"
    bl _nbtw_string
    b 8f
6:  mov x0, sp
    CSTR x1, "burn_time"
    ldrsw x2, [x20, #24]
    bl _nbtw_int
    mov x0, sp
    CSTR x1, "speed_multiplier"
    fmov s0, #1.0
    bl _nbtw_float
    b 8f
7:  mov x0, sp
    CSTR x1, "slot"
    ldr x2, [x20, #8]
    bl _nbtw_string
    cmp w21, #7
    b.eq 8f
    mov x0, sp
    CSTR x1, "allowed_entities"
    mov w2, #0
    mov w3, #0
    bl _nbtw_list
8:  mov x0, sp
    bl _nbtw_end
9:  mov x0, sp
    bl _nbtw_end
    add x0, sp, #32
    ldp x1, x2, [sp]
    bl _nbtr_root
    mov x0, x19
    add x1, sp, #32
    bl _item_comp_set
    mov x0, sp
    bl _nbtw_free
    LEAVE

; _ts_init: makes a sample of every letter, to name components when stacks are printed
FN _ts_init
    ENTER
    ADR x19, Lsamples
    mov w20, #0
1:  CSTR x0, "minecraft:diamond_pickaxe"    ; an item whose own values none of the letters repeat
    bl _item_find
    mov w1, w0
    mov x0, x19
    mov w2, #1
    bl _item_set
    mov x0, x19
    mov w1, w20
    bl Lcomp
    add x19, x19, #SK_SIZE
    add w20, w20, #1
    cmp w20, #NCOMPS
    b.lo 1b
    LEAVE

; _ts_parse(SK*, cstr) -> the text after the stack. The old stack is released.
FN _ts_parse
    ENTER 80
    mov x19, x0
    mov x20, x1
    bl _item_clear
    mov x0, sp
    CSTR x1, "minecraft:"
    mov x2, #80
    bl _strlcpy
    add x9, sp, #10
1:  ldrb w10, [x20], #1
    cmp w10, #'*'
    b.eq 2f
    cbz w10, 8f
    strb w10, [x9], #1
    b 1b
2:  strb wzr, [x9]
    mov x0, sp
    bl _item_find
    tbnz w0, #31, 8f
    mov w21, w0
    mov x0, x20
    add x1, sp, #72
    mov w2, #10
    bl _strtol
    mov x2, x0
    ldr x20, [sp, #72]
    mov x0, x19
    mov w1, w21
    bl _item_set
    mov w22, #0
    ldrb w9, [x20]
    cmp w9, #'/'
    b.ne 3f
    add x0, x20, #1
    add x1, sp, #72
    mov w2, #10
    bl _strtol
    mov w22, w0
    ldr x20, [sp, #72]
3:  ldrb w9, [x20]
    cmp w9, #'+'
    b.ne 4f
    ldrb w1, [x20, #1]
    sub w1, w1, #'a'
    add x20, x20, #2
    mov x0, x19
    bl Lcomp
4:  str w22, [x19, #SK_DAMAGE]
    mov x0, x20
    LEAVE
8:  CSTR x0, "stub_items: bad stack text"
    bl _rt_panic

; _ts_print(char *out, const SK*) -> the end of the text, NUL-terminated. "-" when empty.
FN _ts_print
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl _item_empty
    cbz w0, 1f
    mov w9, #'-'
    strh w9, [x19], #1
    b 9f
1:  ldr w0, [x20, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    add x9, x0, #10
    ldr w10, [x20, #SK_COUNT]
    stp x9, x10, [sp]
    mov x0, x19
    mov x1, #64
    CSTR x2, "%s*%d"
    bl _snprintf
    add x19, x19, w0, uxtw
    ldr w9, [x20, #SK_DAMAGE]
    cbz w9, 2f
    str x9, [sp]
    mov x0, x19
    mov x1, #16
    CSTR x2, "/%d"
    bl _snprintf
    add x19, x19, w0, uxtw
2:  ldr x21, [x20, #SK_COMP]
    cbz x21, 9f
    ldr x21, [x21, #CM_HASH]
    ADR x22, Lsamples
    mov w23, #0
3:  ldr x9, [x22, #SK_COMP]
    ldr x9, [x9, #CM_HASH]
    cmp x9, x21
    b.eq 4f
    add x22, x22, #SK_SIZE
    add w23, w23, #1
    cmp w23, #NCOMPS
    b.lo 3b
    mov w23, #'?'-'a'
4:  mov w9, #'+'
    strb w9, [x19], #1
    add w23, w23, #'a'
    strb w23, [x19], #1
    strb wzr, [x19]
9:  mov x0, x19
    LEAVE

; Slot lists as text: "0=stone*15 1-35=dirt*64". slot(ctx, w1 index) -> SK* gives the stacks.
; _ts_load(ctx, slot fn, cstr): sets the named slots. A range only fills slots that are empty.
FN _ts_load
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
1:  ldrb w9, [x21]
    cbz w9, 9f
    cmp w9, #' '
    b.ne 2f
    add x21, x21, #1
    b 1b
2:  mov x0, x21
    mov x1, sp
    mov w2, #10
    bl _strtol
    mov w22, w0                     ; first
    mov w23, w0                     ; last
    ldr x21, [sp]
    mov w24, #0
    ldrb w9, [x21]
    cmp w9, #'-'
    b.ne 3f
    add x0, x21, #1
    mov x1, sp
    mov w2, #10
    bl _strtol
    mov w23, w0
    mov w24, #1
    ldr x21, [sp]
3:  add x25, x21, #1                ; past "="
    mov x21, x25
4:  mov x0, x19
    mov w1, w22
    blr x20
    mov x26, x0
    cbz w24, 5f
    bl _item_empty
    cbz w0, 6f
5:  mov x0, x26
    mov x1, x25
    bl _ts_parse
    mov x21, x0
6:  add w22, w22, #1
    cmp w22, w23
    b.le 4b
    b 1b
9:  LEAVE

; _ts_dump(char *out, ctx, slot fn, w3 n) -> the end of the text. Equal neighbours make a range.
FN _ts_dump
    ENTER 224
    ; [sp] varargs, [sp,#32] this stack, [sp,#128] the next one
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, #0
    mov x27, x0
    strb wzr, [x19]
1:  cmp w23, w22
    b.hs 9f
    mov w1, w23
    mov x0, x20
    blr x21
    mov x24, x0
    bl _item_empty
    cbnz w0, 8f
    add x0, sp, #32
    mov x1, x24
    bl _ts_print
    mov w25, w23                    ; last slot of the run
2:  add w26, w25, #1
    cmp w26, w22
    b.hs 3f
    mov x0, x20
    mov w1, w26
    blr x21
    mov x1, x0
    add x0, sp, #128
    bl _ts_print
    add x0, sp, #32
    add x1, sp, #128
    bl _strcmp
    cbnz w0, 3f
    mov w25, w26
    b 2b
3:  cmp x19, x27
    b.eq 4f
    mov w9, #' '
    strb w9, [x19], #1
4:  cmp w25, w23
    b.eq 5f
    stp x23, x25, [sp]
    add x9, sp, #32
    str x9, [sp, #16]
    mov x0, x19
    mov x1, #128
    CSTR x2, "%d-%d=%s"
    bl _snprintf
    b 6f
5:  add x9, sp, #32
    stp x23, x9, [sp]
    mov x0, x19
    mov x1, #128
    CSTR x2, "%d=%s"
    bl _snprintf
6:  add x19, x19, w0, uxtw
    mov w23, w25
8:  add w23, w23, #1
    b 1b
9:  mov x0, x19
    LEAVE

; _ts_check(const char *got, const char *want, cstr what, w3 index): a CHECK that shows both texts
FN _ts_check
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    bl _strcmp
    cmp w0, #0
    cset w23, eq
    b.eq 1f
    stp x20, x19, [sp]
    CSTR x0, "want %s\n got %s\n"
    bl _printf
1:  mov w0, w23
    mov x1, x21
    mov w2, w22
    bl _t_check
    LEAVE
