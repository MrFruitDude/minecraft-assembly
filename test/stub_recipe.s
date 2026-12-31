; Stand-in for recipe.s with five shapeless recipes and the cooking recipes of t_menu, over
; stub_items.s. It keeps a ledger: how many of each item crafting made (+) and used up (-), so a test
; can check that clicks neither create nor lose anything.
.include "macros.inc"
.comm _recipe_map_made_fn, 8, 3                 ; menu.s asks for it
.include "parity.inc"
.section __DATA,__data
.p2align 3
.macro R name                       ; 0 = none
    .ifb \name
    .quad 0
    .else
    .section __TEXT,__cstring,cstring_literals
Lr\@: .asciz "minecraft:\name"
    .section __DATA,__data
    .quad Lr\@
    .endif
.endm
.macro MAKE a, b, out, count
    R \a
    R \b
    R \out
    .quad \count
.endm
recipes:
    MAKE oak_log, , oak_planks, 4
    MAKE oak_planks, oak_planks, stick, 4
    MAKE test_tool, , diamond, 1        ; its remainder is itself with one more damage, 4 at most
    MAKE water_bucket, dirt, cobblestone, 1
    MAKE test_catalyst, dirt, iron_ingot, 3
.set NRECIPES, 5
cooks:                                  ; RT_*, item
.macro COOK type, item
    .quad \type
    R \item
.endm
    COOK RT_SMELTING, raw_iron
    COOK RT_SMELTING, oak_log
    COOK RT_SMELTING, potato
    COOK RT_BLASTING, raw_iron
    COOK RT_SMOKING, potato
.set NCOOKS, 5
.zerofill __DATA,__bss,ids,NRECIPES*16,4        ; a, b, out, count
.zerofill __DATA,__bss,cookids,NCOOKS*8,4       ; type, item
.zerofill __DATA,__bss,tool,4,2
.globl _ts_ledger
.zerofill __DATA,__common,_ts_ledger,4*64,4

; _recipe_init(): looks the names up
FN _recipe_init
    ENTER
    ADR x19, recipes
    ADR x20, ids
    mov w21, #NRECIPES*4
1:  ldr x0, [x19], #8
    and w9, w21, #3
    cmp w9, #1
    b.eq 2f                         ; the count, 4 words per recipe counting down to 1
    cbz x0, 2f
    bl _item_find
2:  str w0, [x20], #4
    subs w21, w21, #1
    b.ne 1b
    ADR x19, cooks
    ADR x20, cookids
    mov w21, #NCOOKS
3:  ldr x9, [x19], #8
    str w9, [x20], #4
    ldr x0, [x19], #8
    bl _item_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 3b
    CSTR x0, "minecraft:test_tool"
    bl _item_find
    ADR x9, tool
    str w0, [x9]
    LEAVE

; _recipe_match(const SK *grid, w1 w, w2 h, SK *result or NULL) -> index or -1
FN _recipe_match
    ENTER
    mov x19, x3
    mul w1, w1, w2
    mov w20, #0                     ; the two items found, in any order
    mov w21, #0
    mov w22, #0                     ; how many
1:  ldp w9, w10, [x0], #SK_SIZE
    cmp w10, #0
    b.le 2f
    cbz w9, 2f
    add w22, w22, #1
    cmp w22, #1
    csel w20, w9, w20, eq
    csel w21, w21, w9, eq
2:  subs w1, w1, #1
    b.ne 1b
    cmp w22, #2
    b.hi 8f
    ADR x23, ids
    mov w0, #0
3:  ldp w9, w10, [x23]
    cbz w20, 8f
    cmp w9, w20
    ccmp w10, w21, #0, eq
    b.eq 4f
    cmp w9, w21
    ccmp w10, w20, #0, eq
    b.eq 4f
    add x23, x23, #16
    add w0, w0, #1
    cmp w0, #NRECIPES
    b.lo 3b
8:  mov w0, #-1
    cbz x19, 9f
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    b 9f
4:  cbz x19, 9f
    ldp w9, w10, [x23, #8]
    stp w9, w10, [x19]
    stp xzr, xzr, [x19, #8]
    str xzr, [x19, #24]
9:  LEAVE

; _recipe_remainders(const SK *grid, w1 cells, w2 recipe, SK *out)
FN _recipe_remainders
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x3
    ADR x22, _ts_ledger
    tbnz w2, #31, 1f
    ADR x9, ids
    add x9, x9, w2, uxtw #4
    ldp w10, w11, [x9, #8]
    ldr w12, [x22, w10, uxtw #2]
    add w12, w12, w11
    str w12, [x22, w10, uxtw #2]
1:  stp xzr, xzr, [x21]
    stp xzr, xzr, [x21, #16]
    ldp w23, w10, [x19]
    cmp w10, #0
    b.le 3f
    cbz w23, 3f
    ldr w12, [x22, w23, uxtw #2]    ; one used up
    sub w12, w12, #1
    str w12, [x22, w23, uxtw #2]
    ADR x9, tool
    ldr w9, [x9]
    cmp w9, w23
    b.ne 2f
    ldr w24, [x19, #SK_DAMAGE]
    cmp w24, #4
    b.ge 3f
    mov x0, x21
    mov x1, x19
    bl _item_copy
    mov w9, #1
    add w10, w24, #1
    stp w9, w10, [x21, #SK_COUNT]
    b 4f
2:  mov w0, w23
    bl _item_rec
    ldrh w9, [x0, #IT_REMAINDER]
    cbz w9, 3f
    mov w10, #1
    stp w9, w10, [x21]
4:  ldr w9, [x21]
    ldr w12, [x22, w9, uxtw #2]
    add w12, w12, #1
    str w12, [x22, w9, uxtw #2]
3:  add x19, x19, #SK_SIZE
    add x21, x21, #SK_SIZE
    subs w20, w20, #1
    b.ne 1b
    LEAVE

; _recipe_cook(w0 RT_*, const SK*) -> index or -1
FN _recipe_cook
    ldr w9, [x1]
    ADR x10, cookids
    mov w11, #0
1:  ldp w12, w13, [x10], #8
    cmp w12, w0
    ccmp w13, w9, #0, eq
    b.eq 2f
    add w11, w11, #1
    cmp w11, #NCOOKS
    b.lo 1b
    mov w11, #-1
2:  mov w0, w11
    ret
