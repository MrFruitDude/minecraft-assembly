; recipe.s. Two parts:
;   1. The sweep: every shaped and shapeless recipe of the pack must match itself at every offset and
;      mirrored, and must not match with one ingredient missing or swapped for an item it does not take.
;   2. Values worked by hand or taken from the tests of reference/horizon (menu/place.rs, picker.rs,
;      crafting.rs, dye_mix.rs) over the small tables of stub_recpack.s.
; Run:  tools/t.sh recipe nbt json item
; With the real pack (sweep only, SKIP if it is missing):
;       ASFLAGS="-Wa,-defsym,REALPACK=1" tools/t.sh recipe nbt json item pack
.include "test.inc"
.include "parity.inc"
.ifndef REALPACK
.include "test/stub_recpack.s"            ; the hand-made pack, included for its I_ and R_ constants
.endif
.set NV_COUNT, 20
.set NV_ELEM, 24

.zerofill __DATA,__bss,grid,SK_SIZE*9,4
.zerofill __DATA,__bss,out,SK_SIZE*9,4
.zerofill __DATA,__bss,inv,IV_SIZE,4
.zerofill __DATA,__bss,drops,SK_SIZE*10,4
.zerofill __DATA,__bss,ndrops,8,3
.zerofill __DATA,__bss,stock,520,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,nv2,48,4
.zerofill __DATA,__bss,flags,16384,4
.zerofill __DATA,__bss,counts,64,4     ; u32 recipes, layouts, removals, swaps, other recipe first

; grid[cell] = {item, count}
.macro PUT cell, item, count=1
    ADR x9, grid+(\cell)*SK_SIZE
    MOV32 w10, \item
    mov w11, #\count
    stp w10, w11, [x9]
.endm
.macro COMP cell, reg
    ADR x9, grid+(\cell)*SK_SIZE
    str \reg, [x9, #SK_COMP]
.endm
.macro DAMAGE cell, n
    ADR x9, grid+(\cell)*SK_SIZE
    mov w10, #\n
    str w10, [x9, #SK_DAMAGE]
.endm
; x0 = (w-register == value)
.macro EQ reg, value
    MOV32 w9, (\value)
    cmp \reg, w9
    cset x0, eq
.endm
; matches the grid, checks the recipe index and leaves it in w0
.macro MATCH name, w, h, recipe
    ADR x0, grid
    mov w1, #\w
    mov w2, #\h
    ADR x3, out
    CKCALL _recipe_match
    mov w20, w0
    MOV32 w9, (\recipe)
    cmp w0, w9
    cset x0, eq
    sxtw x21, w20
    CHECK "\name: recipe", x21
.endm
.macro RESULT name, item, count, damage=0
    ADR x9, out
    ldp w10, w11, [x9]
    ldr w12, [x9, #SK_DAMAGE]
    MOV32 w13, (\item)
    cmp w10, w13
    ccmp w11, #\count, #0, eq
    mov w13, #\damage
    ccmp w12, w13, #0, eq
    cset x0, eq
    bfi x10, x11, #16, #16
    mov x21, x10
    CHECK "\name: result", x21
.endm

FN _main
    ENTER
.ifdef REALPACK
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP recipe: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:
.endif
    CKCALL _recipe_init
    bl sweep
.ifndef REALPACK
    bl plain
    bl specials
    bl stations
    bl book
.else
    bl others
    bl realpack
.endif
    CSTR x0, "recipe"
    bl _t_done
    LEAVE

clear:
    ADR x0, grid
    mov w1, #0
    mov x2, #SK_SIZE*9
    b _memset

; outcomp(x1 key) -> w0 type of out's component, x1 = nv holding it
outcomp:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x1
    ADR x9, out
    ldr x1, [x9, #SK_COMP]
    bl compget
    ldp x29, x30, [sp], #16
    ret
; compget(x1 CM*, x2 key) -> w0 type, x1 = nv
compget:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    mov w0, #0
    cbz x1, 1f
    ADR x0, nv2
    ldr w2, [x1, #CM_LEN]
    add x1, x1, #CM_BYTES
    bl _nbtr_root
    cbz w0, 1f
    ADR x0, nv
    ADR x1, nv2
    ldr x2, [sp, #16]
    bl _nbtr_get
1:  ADR x1, nv
    ldp x29, x30, [sp], #32
    ret
; firstelem(): nv = first element of the list or compound in nv
firstelem:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    add x0, sp, #16
    ADR x1, nv
    bl _nbtr_iter
    add x0, sp, #16
    ADR x1, nv
    bl _nbtr_next
    ldp x29, x30, [sp], #48
    ret
; sub(x1 key) -> w0 type; nv = nv[key]
sub:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x1
    ADR x0, nv2
    ADR x1, nv
    ldp q0, q1, [x1]
    stp q0, q1, [x0]
    ldr q0, [x1, #32]
    str q0, [x0, #32]
    ADR x0, nv
    ADR x1, nv2
    bl _nbtr_get
    ldp x29, x30, [sp], #16
    ret
; subint(x1 key) -> integer value of nv[key], nv unchanged; -99 if absent
subint:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x1
    ADR x0, nv2
    ADR x1, nv
    bl _nbtr_get
    cbz w0, 1f
    ADR x0, nv2
    bl _nbtr_int
    b 2f
1:  mov x0, #-99
2:  ldp x29, x30, [sp], #16
    ret
; elemint(w0 n) -> n-th int of the list in nv
elemint:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str x19, [sp, #56]
    mov w19, w0
    add x0, sp, #16
    ADR x1, nv
    bl _nbtr_iter
1:  add x0, sp, #16
    ADR x1, nv2
    bl _nbtr_next
    subs w19, w19, #1
    b.ge 1b
    ADR x0, nv2
    bl _nbtr_int
    ldr x19, [sp, #56]
    ldp x29, x30, [sp], #64
    ret

; release(): drops out's components
release:
    ADR x9, out
    ldr x0, [x9, #SK_COMP]
    str xzr, [x9, #SK_COMP]
    b _item_comp_release

; ---------------------------------------------------------------- sweep

; ids(w0 word) -> x0 list, w1 count
ids:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x1, sp, #16
    bl _recipe_ing_ids
    ldr w1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; bad(x0 words, w1 count) -> an item none of the words take
bad:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, #1
1:  mov w22, #0
2:  cmp w22, w20
    b.hs 4f
    ldr w0, [x19, w22, uxtw #2]
    bl ids
3:  cbz w1, 31f
    sub w1, w1, #1
    ldr w9, [x0], #4
    cmp w9, w21
    b.ne 3b
    add w21, w21, #1                ; taken: try the next item
    b 1b
31: add w22, w22, #1
    b 2b
4:  mov w0, w21
    LEAVE

; test(w19 recipe) -> w0
test_grid:
    mov w0, w19
    ADR x1, grid
    mov w2, #3
    mov w3, #3
    b _recipe_test

sweep:
    ENTER 64                        ; u32 cells[9] of the layout
    mov w0, #SEC_RECIPES
    add x1, sp, #48
    bl _pack_sec
    mov x23, x0
    ldr x24, [sp, #48]
    mov w9, #RC_SIZE
    udiv x24, x24, x9
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    mov x25, x0
    mov w19, #0
sw_recipe:
    cmp w19, w24
    b.hs sw_done
    mov w9, #RC_SIZE
    umaddl x20, w19, w9, x23
    ldrb w9, [x20, #RC_TYPE]
    cmp w9, #RT_SHAPELESS
    b.hi sw_next
    ADR x10, counts
    ldr w11, [x10]
    add w11, w11, #1
    str w11, [x10]
    ldr w10, [x20, #RC_ING]
    add x21, x25, w10, uxtw #2      ; words
    ldrb w26, [x20, #RC_W]
    ldrb w27, [x20, #RC_H]
    cbz w9, 1f
    ldrb w26, [x20, #RC_NING]       ; shapeless: one row after another
    mov w27, #0
1:  mov w28, #0                     ; offset number: bits 0-1 x, 2-3 y, 4 mirrored
sw_layout:
    bl clear
    ubfx w9, w28, #0, #2
    ubfx w10, w28, #2, #2
    cbz w27, 3f
    add w11, w9, w26
    cmp w11, #3
    b.hi sw_nextlayout
    add w11, w10, w27
    cmp w11, #3
    b.hi sw_nextlayout
    mov w22, #0                     ; shaped cell
2:  udiv w11, w22, w26
    msub w12, w11, w26, w22
    ubfx w9, w28, #0, #2
    ubfx w10, w28, #2, #2
    tbz w28, #4, 21f
    sub w12, w26, w12
    sub w12, w12, #1
21: add w12, w12, w9
    add w11, w11, w10
    mov w13, #3
    madd w12, w11, w13, w12
    ldr w0, [x21, w22, uxtw #2]
    str w12, [sp, w22, uxtw #2]
    cbz w0, 22f
    bl ids
    ldr w10, [x0]
    ldr w12, [sp, w22, uxtw #2]
    ADR x9, grid
    add x9, x9, x12, lsl #5
    mov w11, #1
    stp w10, w11, [x9]
22: add w22, w22, #1
    mul w9, w26, w27
    cmp w22, w9
    b.lo 2b
    b 5f
3:  ; shapeless: rotated by the offset, or backwards
    cmp w28, #9
    b.hs sw_nextlayout
    mov w22, #0
4:  add w12, w22, w28
    mov w13, #9
    udiv w11, w12, w13
    msub w12, w11, w13, w12
    str w12, [sp, w22, uxtw #2]
    ldr w0, [x21, w22, uxtw #2]
    bl ids
    ldr w10, [x0]
    ldr w12, [sp, w22, uxtw #2]
    ADR x9, grid
    add x9, x9, x12, lsl #5
    mov w11, #1
    stp w10, w11, [x9]
    add w22, w22, #1
    cmp w22, w26
    b.lo 4b
5:  ADR x10, counts
    ldr w11, [x10, #4]
    add w11, w11, #1
    str w11, [x10, #4]
    bl test_grid
    CHECK "a recipe matches itself", x19
    ; the search finds it, or an earlier recipe that takes the same items
    ADR x0, grid
    mov w1, #3
    mov w2, #3
    ADR x3, out
    bl _recipe_match
    mov w22, w0
    cmp w22, w19
    b.eq 6f
    cset x0, lo
    CHECK "the search finds a recipe at or before it", x19
    ADR x10, counts
    ldr w11, [x10, #16]
    add w11, w11, #1
    str w11, [x10, #16]
    mov w0, w22
    ADR x1, grid
    mov w2, #3
    mov w3, #3
    bl _recipe_test
    CHECK "and that one matches too", x19
.ifdef REALPACK
    cbnz w28, 6f                    ; say which, once
    mov w9, #RC_SIZE
    umaddl x9, w22, w9, x23
    ldr w0, [x9, #RC_NAME]
    bl _pack_str
    str x0, [x29, #160]
    ldr w0, [x20, #RC_NAME]
    bl _pack_str
    ldr x1, [x29, #160]
    sub sp, sp, #16
    stp x0, x1, [sp]
    CSTR x0, "  %s: %s comes first\n"
    bl _printf
    add sp, sp, #16
.endif
6:  ldr x0, [x29, #160]
    ADR x9, out
    ldr x0, [x9, #SK_COMP]
    bl _item_comp_release
    ; without one ingredient, and with a wrong one
    mov x0, x21
    mov w1, w26
    cbz w27, 7f
    mul w1, w26, w27
7:  str w1, [x29, #160]
    bl bad
    str w0, [x29, #164]
    mov w22, #0
8:  ldr w9, [x29, #160]
    cmp w22, w9
    b.hs sw_nextlayout
    ldr w12, [sp, w22, uxtw #2]
    ADR x9, grid
    add x9, x9, x12, lsl #5
    ldr w10, [x9]
    cbz w10, 9f
    str w10, [x29, #168]
    ldr w10, [x29, #164]
    str w10, [x9]
    bl test_grid
    cmp w0, #0
    cset x0, eq
    CHECK "a wrong item does not match", x19
    ldr w12, [sp, w22, uxtw #2]
    ADR x9, grid
    add x9, x9, x12, lsl #5
    str xzr, [x9]
    bl test_grid
    cmp w0, #0
    cset x0, eq
    CHECK "a missing item does not match", x19
    ldr w12, [sp, w22, uxtw #2]
    ADR x9, grid
    add x9, x9, x12, lsl #5
    ldr w10, [x29, #168]
    mov w11, #1
    stp w10, w11, [x9]
    ADR x10, counts
    ldp w11, w12, [x10, #8]
    add w11, w11, #1
    add w12, w12, #1
    stp w11, w12, [x10, #8]
9:  add w22, w22, #1
    b 8b
sw_nextlayout:
    add w28, w28, #1
    cmp w28, #32
    b.lo sw_layout
sw_next:
    add w19, w19, #1
    b sw_recipe
sw_done:
    ADR x9, counts
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    ldr w14, [x9, #16]
    cmp w10, #0
    cset x0, ne
    CHECK "the pack has crafting recipes", x24
    ADR x9, counts
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    ldr w14, [x9, #16]
    sub sp, sp, #48
    stp x10, x11, [sp]
    stp x12, x13, [sp, #16]
    str x14, [sp, #32]
    CSTR x0, "recipe sweep: %ld recipes, %ld layouts, %ld removals, %ld swaps, %ld found an earlier recipe\n"
    bl _printf
    LEAVE

.ifdef REALPACK

; Every cooking, stonecutting, smithing and transmute recipe is found from its first ingredients, and
; every stew has its effect
.zerofill __DATA,__bss,scount,64,4     ; cooking, cooking found another first, cutting, smithing, transmute, stews
.macro COUNT n
    ADR x9, scount+4*\n
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
.endm
; first(w22 n) -> puts the first item of ingredient n of recipe x20 into cell n
first:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x21, w22, uxtw #2]
    bl ids
    ldr w10, [x0]
    ADR x9, grid
    add x9, x9, x22, lsl #5
    mov w11, #1
    stp w10, w11, [x9]
    ldp x29, x30, [sp], #16
    ret
others:
    ENTER 2064
    mov w0, #SEC_RECIPES
    add x1, sp, #0
    bl _pack_sec
    mov x23, x0
    ldr x24, [sp]
    mov w9, #RC_SIZE
    udiv x24, x24, x9
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    mov x25, x0
    mov w19, #0
ot_next:
    cmp w19, w24
    b.hs ot_done
    bl clear
    mov w9, #RC_SIZE
    umaddl x20, w19, w9, x23
    ldr w10, [x20, #RC_ING]
    add x21, x25, w10, uxtw #2
    mov w22, #0
    ldrb w26, [x20, #RC_TYPE]
    cmp w26, #RT_SHAPELESS
    b.eq ot_stew
    b.lo ot_skip
    cmp w26, #RT_CAMPFIRE
    b.ls ot_cook
    cmp w26, #RT_STONECUTTING
    b.eq ot_stone
    cmp w26, #RT_SMITHING_TRIM
    b.ls ot_smith
    cmp w26, #RT_TRANSMUTE
    b.eq ot_trans
    b ot_skip
ot_cook:
    bl first
    mov w0, w26
    ADR x1, grid
    bl _recipe_cook
    COUNT 0
    cmp w0, w19
    b.eq ot_skip
    cset x0, lo
    CHECK "a cooking recipe or an earlier one", x19
    COUNT 1
    b ot_skip
ot_stone:
    bl first
    ADR x0, grid
    mov x1, sp
    mov w2, #512
    bl _recipe_stonecut
    COUNT 2
    mov x9, sp
1:  cbz w0, 2f
    sub w0, w0, #1
    ldr w10, [x9], #4
    cmp w10, w19
    b.ne 1b
    mov w0, #1
2:  CHECK "a cutting recipe is in the list", x19
    b ot_skip
ot_smith:
    bl first
    mov w22, #1
    bl first
    mov w22, #2
    bl first
    ADR x0, grid
    ADR x1, grid+SK_SIZE
    ADR x2, grid+2*SK_SIZE
    ADR x3, out
    bl _recipe_smith
    mov w27, w0
    COUNT 3
    cmp w27, w19
    cset x0, eq
    CHECK "a smithing recipe is found", x19
    bl release
    b ot_skip
ot_trans:
    bl first
    mov w22, #1
    bl first
    ; shulker boxes and the like: the first input may already have the result's colour
    ldr w9, [x20, #RC_RESULT]
    ADR x10, grid
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1f
    ldr w0, [x21]
    bl ids
    ldr w10, [x0, #4]
    ADR x9, grid
    str w10, [x9]
1:  bl test_grid
    COUNT 4
    CHECK "a transmute recipe matches", x19
    b ot_skip
ot_stew:
    ldrb w9, [x20, #RC_NING]
    ldr w9, [x21, w9, uxtw #2]
    cbz w9, ot_skip
    COUNT 5
    mov w0, w19
    ADR x1, out
    bl _recipe_result
    CSTR x1, "minecraft:suspicious_stew_effects"
    bl outcomp
    cmp w0, #9
    cset x0, eq
    CHECK "a stew has its effects", x19
    bl firstelem
    CSTR x1, "duration"
    bl subint
    cmp w0, #0
    cset x0, gt
    CHECK "and a duration", x19
    CSTR x1, "id"
    bl sub
    cmp w0, #8
    cset x0, eq
    CHECK "and an effect id", x19
    bl release
ot_skip:
    add w19, w19, #1
    b ot_next
ot_done:
    ADR x9, scount
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    ldp w14, w15, [x9, #16]
    sub sp, sp, #48
    stp x10, x11, [sp]
    stp x12, x13, [sp, #16]
    stp x14, x15, [sp, #32]
    CSTR x0, "stations: %ld cooking (%ld with an earlier recipe), %ld cutting, %ld smithing, %ld transmute, %ld stews\n"
    bl _printf
    LEAVE
; Things the real pack must have for recipe.s to work
realpack:
    ENTER
.macro HAVE name
    CSTR x0, "minecraft:\name"
    bl _recipe_find
    cmp w0, #0
    cset x0, ge
    CHECK "\name is in the pack", x0
.endm
    HAVE crafting_table
    HAVE map_cloning
    HAVE leather_helmet_dyed
    HAVE repair_item
    HAVE decorated_pot
    ; the first smithing word is the template
    ADR x0, grid
    bl clear
.macro GRIDITEM cell, name
    CSTR x0, "minecraft:\name"
    bl _item_find
    ADR x9, grid+(\cell)*SK_SIZE
    mov w10, #1
    stp w0, w10, [x9]
.endm
    GRIDITEM 0, netherite_upgrade_smithing_template
    GRIDITEM 1, diamond_sword
    GRIDITEM 2, netherite_ingot
    ADR x0, grid
    ADR x1, grid+SK_SIZE
    ADR x2, grid+2*SK_SIZE
    ADR x3, out
    CKCALL _recipe_smith
    cmp w0, #0
    cset x0, ge
    CHECK "smithing a netherite sword", x0
    bl clear
    GRIDITEM 0, leather_helmet
    GRIDITEM 1, red_dye
    ADR x0, grid
    mov w1, #3
    mov w2, #3
    ADR x3, out
    CKCALL _recipe_match
    cmp w0, #0
    cset x0, ge
    CHECK "dyeing a helmet", x0
    CSTR x0, "minecraft:coal"
    bl _item_find
    CKCALL _recipe_fuel
    EQ w0, 1600
    CHECK "coal burns 1600 ticks", x0
    LEAVE
.else

; ---------------------------------------------------------------- plain recipes

plain:
    ENTER
    ; planks of two woods
    bl clear
    PUT 4, I_oak_planks, 5
    PUT 5, I_birch_planks
    PUT 7, I_birch_planks
    PUT 8, I_oak_planks
    MATCH "crafting table", 3, 3, R_crafting_table
    RESULT "crafting table", I_crafting_table, 1
    ; the inventory's 2x2 grid
    bl clear
    PUT 0, I_oak_planks
    PUT 2, I_oak_planks
    MATCH "sticks in 2x2", 2, 2, R_stick
    RESULT "sticks in 2x2", I_stick, 4
    ; an axe the other way round is an axe, upside down it is nothing
    bl clear
    PUT 0, I_iron_ingot
    PUT 1, I_iron_ingot
    PUT 4, I_iron_ingot
    PUT 3, I_stick
    PUT 6, I_stick
    MATCH "mirrored axe", 3, 3, R_iron_axe
    bl clear
    PUT 6, I_iron_ingot
    PUT 7, I_iron_ingot
    PUT 3, I_iron_ingot
    PUT 4, I_stick
    PUT 1, I_stick
    MATCH "upside-down axe", 3, 3, -1
    RESULT "upside-down axe", 0, 0
    ; stick + bone: the ingredient that takes both must take the bone, in either order
    bl clear
    PUT 0, I_stick
    PUT 1, I_bone
    MATCH "stick and bone", 3, 3, R_bones
    bl clear
    PUT 0, I_bone
    PUT 1, I_stick
    MATCH "bone and stick", 3, 3, R_bones
    bl clear
    PUT 0, I_bone
    PUT 1, I_bone
    MATCH "two bones", 3, 3, -1
    ; three of the four ingredients take sticks: two steps of reassigning
    bl clear
    PUT 8, I_stick
    PUT 0, I_bone
    PUT 4, I_stick
    PUT 2, I_cobblestone
    MATCH "stick, bone, stick, cobble", 3, 3, R_stones
    bl clear
    PUT 8, I_stick
    PUT 0, I_bone
    PUT 4, I_bone
    PUT 2, I_bone
    MATCH "no cobble", 3, 3, -1
    ; empty grid, and an item with count 0
    bl clear
    MATCH "empty grid", 3, 3, -1
    PUT 0, I_oak_planks, 0
    MATCH "empty stack", 3, 3, -1
    ; a hint wins over the order only if it matches
    bl clear
    PUT 0, I_oak_planks
    PUT 3, I_oak_planks
    ADR x0, grid
    mov w1, #3
    mov w2, #3
    ADR x3, out
    mov w4, #R_crafting_table
    CKCALL _recipe_match_hint
    EQ w0, R_stick
    CHECK "a hint that does not match", x0
    ADR x0, grid
    mov w1, #3
    mov w2, #3
    mov x3, #0
    mov w4, #R_stick
    CKCALL _recipe_match_hint
    EQ w0, R_stick
    CHECK "a hint that matches, no result wanted", x0
    ; buckets stay
    bl clear
    PUT 0, I_milk_bucket
    PUT 1, I_milk_bucket
    PUT 2, I_milk_bucket
    MATCH "cake", 3, 3, R_cake
    ADR x0, grid
    mov w1, #9
    mov w2, w20
    ADR x3, out
    CKCALL _recipe_remainders
    ADR x9, out
    ldp w10, w11, [x9, #2*SK_SIZE]
    ldr w12, [x9, #3*SK_SIZE]
    cmp w10, #I_bucket
    ccmp w11, #1, #0, eq
    ccmp w12, #0, #0, eq
    cset x0, eq
    CHECK "empty buckets stay in the grid", x11
    ; the stew's effect comes from the recipe file
    bl clear
    PUT 0, I_bowl
    PUT 1, I_red_mushroom
    PUT 2, I_brown_mushroom
    PUT 3, I_poppy
    MATCH "stew", 3, 3, R_suspicious_stew_from_poppy
    RESULT "stew", I_suspicious_stew, 1
    CSTR x1, "minecraft:suspicious_stew_effects"
    bl outcomp
    cmp w0, #9
    ldr w9, [x1, #NV_COUNT]
    ccmp w9, #1, #0, eq
    cset x0, eq
    CHECK "the stew has one effect", x9
    bl firstelem
    CSTR x1, "duration"
    bl subint
    EQ w0, 77
    CHECK "its duration", x0
    bl release
    LEAVE

; component builder: open() ... close() -> x0 CM* with one reference
open:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ldp x29, x30, [sp], #16
    ret
close:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x0, nw
    bl _nbtw_end
    ADR x9, nw
    ldr x0, [x9, #8]
    add x0, x0, #CM_BYTES
    bl _rt_alloc
    str x0, [sp, #16]
    ADR x9, nw
    ldp x1, x2, [x9]
    mov w10, #1
    stp w10, w2, [x0]
    add x0, x0, #CM_BYTES
    bl _memcpy
    ADR x0, nw
    bl _nbtw_free
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.macro WINT name, value
    ADR x0, nw
    CSTR x1, "\name"
    MOV32 w2, \value
    sxtw x2, w2
    bl _nbtw_int
.endm
.macro WSTR name, value
    ADR x0, nw
    CSTR x1, "\name"
    CSTR x2, "\value"
    bl _nbtw_string
.endm
.macro WBEGIN name
    ADR x0, nw
    CSTR x1, "\name"
    bl _nbtw_begin
.endm
.macro WEND
    ADR x0, nw
    bl _nbtw_end
.endm

; layers(w0 n) -> CM* with n banner layers
layers:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w19, w0
    bl open
    ADR x0, nw
    CSTR x1, "minecraft:banner_patterns"
    mov w2, #10
    mov w3, w19
    bl _nbtw_list
1:  cbz w19, 2f
    ADR x0, nw
    mov x1, #0
    bl _nbtw_begin
    WSTR "color", "red"
    WSTR "pattern", "minecraft:cross"
    WEND
    sub w19, w19, #1
    b 1b
2:  bl close
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- special recipes

.macro COLOUR name, value
    CSTR x1, "minecraft:dyed_color"
    bl outcomp
    ADR x0, nv
    bl _nbtr_int
    mov w22, w0
    EQ w0, \value
    CHECK "\name", x22
.endm

specials:
    ENTER
    ; one dye gives its own colour (Horizon: 0xB02E26, 0x3C44AA)
    bl clear
    PUT 1, I_leather_helmet
    DAMAGE 1, 7
    PUT 5, I_red_dye
    MATCH "red helmet", 3, 3, R_leather_helmet_dyed
    RESULT "red helmet", I_leather_helmet, 1, 7
    COLOUR "red helmet: colour", 0xB02E26
    ; red and blue: means (118,57,104), brightest 173 / 118 -> 173, 83, 152
    bl release
    PUT 6, I_blue_dye
    MATCH "red and blue helmet", 3, 3, R_leather_helmet_dyed
    COLOUR "red and blue helmet: colour", 0xAD5398
    ; dyed again with red, and a name that must stay: (174,64,95) * 174.5 / 174 -> 174, 64, 95
    bl release
    bl open
    WINT "minecraft:dyed_color", 0xAD5398
    WSTR "minecraft:custom_name", "Hat"
    bl close
    mov x23, x0
    COMP 1, x23
    PUT 6, 0, 0
    MATCH "dyed again", 3, 3, R_leather_helmet_dyed
    COLOUR "dyed again: colour", 0xAE405F
    CSTR x1, "minecraft:custom_name"
    bl outcomp
    cmp w0, #8
    cset x0, eq
    CHECK "dyed again: the name stays", x0
    ldr w9, [x23]
    cmp w9, #1
    cset x0, eq
    CHECK "dyed again: the input's components are untouched", x9
    bl release
    COMP 1, xzr
    ; two helmets are not one
    PUT 0, I_leather_helmet
    MATCH "two helmets and a dye", 3, 3, -1

    ; repair: 50 + 150 + 250*5/100 = 212 uses left, damage 38
    bl clear
    PUT 0, I_iron_pickaxe
    DAMAGE 0, 200
    PUT 8, I_iron_pickaxe
    DAMAGE 8, 100
    bl open
    WBEGIN "minecraft:enchantments"
    WINT "minecraft:sharpness", 3
    WINT "minecraft:vanishing_curse", 1
    WEND
    bl close
    COMP 0, x0
    bl open
    WBEGIN "minecraft:enchantments"
    WINT "minecraft:vanishing_curse", 2
    WINT "minecraft:binding_curse", 1
    WEND
    WSTR "minecraft:custom_name", "Pick"
    bl close
    COMP 8, x0
    MATCH "repair", 3, 3, R_repair_item
    RESULT "repair", I_iron_pickaxe, 1, 38
    CSTR x1, "minecraft:custom_name"
    bl outcomp
    cmp w0, #0
    cset x0, eq
    CHECK "repair: the name is lost", x0
    CSTR x1, "minecraft:enchantments"
    bl outcomp
    CSTR x1, "minecraft:vanishing_curse"
    bl subint
    EQ w0, 2
    CHECK "repair: the higher curse level", x0
    CSTR x1, "minecraft:binding_curse"
    bl subint
    EQ w0, 1
    CHECK "repair: the other curse", x0
    CSTR x1, "minecraft:sharpness"
    bl subint
    cmn x0, #99
    cset x0, eq
    CHECK "repair: enchantments are lost", x0
    bl release
    ; two new ones: damage 0, no components
    bl clear
    PUT 0, I_iron_pickaxe
    PUT 1, I_iron_pickaxe
    MATCH "repair new ones", 3, 3, R_repair_item
    RESULT "repair new ones", I_iron_pickaxe, 1, 0
    ADR x9, out
    ldr x9, [x9, #SK_COMP]
    cmp x9, #0
    cset x0, eq
    CHECK "repair new ones: no components", x9
    PUT 1, I_iron_axe
    MATCH "repair different items", 3, 3, -1
    PUT 0, I_stone
    PUT 1, I_stone
    MATCH "repair stones", 3, 3, -1

    ; fireworks
    bl clear
    PUT 0, I_paper
    PUT 1, I_gunpowder
    MATCH "plain rocket", 3, 3, R_firework_rocket
    RESULT "plain rocket", I_firework_rocket, 3
    ADR x9, out
    ldr x9, [x9, #SK_COMP]
    cmp x9, #0
    cset x0, eq
    CHECK "plain rocket: no components", x9
    PUT 2, I_gunpowder
    PUT 3, I_firework_star
    bl open
    WBEGIN "minecraft:firework_explosion"
    WSTR "shape", "burst"
    WEND
    bl close
    COMP 3, x0
    PUT 4, I_firework_star          ; a star without an explosion adds none
    MATCH "rocket", 3, 3, R_firework_rocket
    CSTR x1, "minecraft:fireworks"
    bl outcomp
    CSTR x1, "flight_duration"
    bl subint
    EQ w0, 2
    CHECK "rocket: two flights", x0
    CSTR x1, "explosions"
    bl sub
    ADR x9, nv
    ldr w9, [x9, #NV_COUNT]
    cmp w9, #1
    cset x0, eq
    CHECK "rocket: one explosion", x9
    bl firstelem
    CSTR x1, "shape"
    bl sub
    ADR x0, nv
    CSTR x1, "burst"
    bl _nbtr_is
    CHECK "rocket: the explosion is the star's", x0
    bl release
    PUT 5, I_gunpowder
    PUT 6, I_gunpowder
    MATCH "four gunpowder", 3, 3, -1
    ; a star with everything
    bl clear
    PUT 0, I_red_dye
    PUT 1, I_gunpowder
    PUT 2, I_diamond
    PUT 3, I_fire_charge
    PUT 4, I_blue_dye
    MATCH "star", 3, 3, R_firework_star
    CSTR x1, "minecraft:firework_explosion"
    bl outcomp
    CSTR x1, "has_trail"
    bl subint
    EQ w0, 1
    CHECK "star: trail", x0
    CSTR x1, "has_twinkle"
    bl subint
    cmn x0, #99
    cset x0, eq
    CHECK "star: no twinkle", x0
    CSTR x1, "colors"
    bl sub
    mov w0, #0
    bl elemint
    EQ w0, 0xB3312C
    CHECK "star: first colour", x0
    mov w0, #1
    bl elemint
    EQ w0, 0x253192
    CHECK "star: second colour", x0
    CSTR x1, "minecraft:firework_explosion"
    bl outcomp
    CSTR x1, "shape"
    bl sub
    ADR x0, nv
    CSTR x1, "large_ball"
    bl _nbtr_is
    CHECK "star: shape", x0
    bl release
    PUT 5, I_diamond
    MATCH "star with two diamonds", 3, 3, -1
    ; fade colours on that star
    bl clear
    ADR x9, out
    bl open
    WBEGIN "minecraft:firework_explosion"
    WSTR "shape", "star"
    WEND
    bl close
    PUT 0, I_firework_star
    COMP 0, x0
    PUT 1, I_white_dye
    MATCH "fade", 3, 3, R_firework_star_fade
    CSTR x1, "minecraft:firework_explosion"
    bl outcomp
    CSTR x1, "fade_colors"
    bl sub
    mov w0, #0
    bl elemint
    EQ w0, 0xF0F0F0
    CHECK "fade: colour", x0
    CSTR x1, "minecraft:firework_explosion"
    bl outcomp
    CSTR x1, "shape"
    bl sub
    ADR x0, nv
    CSTR x1, "star"
    bl _nbtr_is
    CHECK "fade: the shape stays", x0
    bl release

    ; banners: the copy has the patterns, the original stays
    bl clear
    PUT 0, I_white_banner
    PUT 1, I_white_banner
    mov w0, #6
    bl layers
    COMP 1, x0
    MATCH "banner copy", 3, 3, R_white_banner_duplicate
    RESULT "banner copy", I_white_banner, 1
    CSTR x1, "minecraft:banner_patterns"
    bl outcomp
    ADR x9, nv
    ldr w9, [x9, #NV_COUNT]
    cmp w9, #6
    cset x0, eq
    CHECK "banner copy: six layers", x9
    bl release
    ADR x0, grid
    mov w1, #9
    mov w2, #R_white_banner_duplicate
    ADR x3, out
    CKCALL _recipe_remainders
    ADR x9, out
    ldr w10, [x9]
    ldp w11, w12, [x9, #SK_SIZE]
    ldr x13, [x9, #SK_SIZE+SK_COMP]
    cmp w10, #0
    ccmp w11, #I_white_banner, #0, eq
    ccmp w12, #1, #0, eq
    ccmp x13, #0, #4, eq
    cset x0, ne
    CHECK "banner copy: the patterned one stays", x11
    mov w0, #7
    bl layers
    COMP 1, x0
    MATCH "seven layers", 3, 3, -1
    ; shield
    bl clear
    PUT 0, I_shield
    DAMAGE 0, 12
    PUT 1, I_red_banner
    mov w0, #2
    bl layers
    COMP 1, x0
    MATCH "shield", 3, 3, R_shield_decoration
    RESULT "shield", I_shield, 1, 12
    CSTR x1, "minecraft:base_color"
    bl outcomp
    ADR x0, nv
    CSTR x1, "red"
    bl _nbtr_is
    CHECK "shield: base colour", x0
    CSTR x1, "minecraft:banner_patterns"
    bl outcomp
    ADR x9, nv
    ldr w9, [x9, #NV_COUNT]
    cmp w9, #2
    cset x0, eq
    CHECK "shield: patterns", x9
    bl release

    ; books
    bl clear
    PUT 0, I_written_book
    PUT 1, I_writable_book
    PUT 2, I_writable_book
    PUT 3, I_writable_book
    bl open
    WBEGIN "minecraft:written_book_content"
    WSTR "author", "me"
    WEND
    bl close
    COMP 0, x0
    MATCH "book copies", 3, 3, R_book_cloning
    RESULT "book copies", I_written_book, 3
    CSTR x1, "minecraft:written_book_content"
    bl outcomp
    CSTR x1, "generation"
    bl subint
    EQ w0, 1
    CHECK "book copies: generation", x0
    CSTR x1, "author"
    bl sub
    cmp w0, #8
    cset x0, eq
    CHECK "book copies: author", x0
    bl release
    ADR x0, grid
    mov w1, #9
    mov w2, #R_book_cloning
    ADR x3, out
    CKCALL _recipe_remainders
    ADR x9, out
    ldp w10, w11, [x9]
    ldr w12, [x9, #SK_SIZE]
    cmp w10, #I_written_book
    ccmp w11, #1, #0, eq
    ccmp w12, #0, #0, eq
    cset x0, eq
    CHECK "book copies: the original stays", x10
    bl open
    WBEGIN "minecraft:written_book_content"
    WINT "generation", 2
    WEND
    bl close
    COMP 0, x0
    MATCH "copy of a copy", 3, 3, -1

    ; tipped arrows
    bl clear
.irp c, 0, 1, 2, 3, 5, 6, 7, 8
    PUT \c, I_arrow
.endr
    PUT 4, I_lingering_potion
    bl open
    WSTR "minecraft:custom_name", "Splash"
    WBEGIN "minecraft:potion_contents"
    WSTR "potion", "minecraft:swiftness"
    WEND
    bl close
    COMP 4, x0
    MATCH "tipped arrows", 3, 3, R_tipped_arrow
    RESULT "tipped arrows", I_tipped_arrow, 8
    CSTR x1, "minecraft:potion_contents"
    bl outcomp
    cmp w0, #10
    cset x0, eq
    CHECK "tipped arrows: potion", x0
    CSTR x1, "minecraft:custom_name"
    bl outcomp
    cmp w0, #0
    cset x0, eq
    CHECK "tipped arrows: nothing else", x0
    bl release

    ; pots
    bl clear
    PUT 1, I_brick
    PUT 3, I_brick
    PUT 5, I_brick
    PUT 7, I_brick
    MATCH "brick pot", 3, 3, R_decorated_pot
    ADR x9, out
    ldr x9, [x9, #SK_COMP]
    cmp x9, #0
    cset x0, eq
    CHECK "brick pot: no components", x9
    PUT 3, I_angler_pottery_sherd
    MATCH "pot", 3, 3, R_decorated_pot
    CSTR x1, "minecraft:pot_decorations"
    bl outcomp
    CSTR x1, "left"
    bl sub
    CSTR x1, "id"
    bl sub
    ADR x0, nv
    CSTR x1, "minecraft:angler_pottery_sherd"
    bl _nbtr_is
    CHECK "pot: the sherd is on the left", x0
    bl release

    ; transmute: the box keeps its contents, a box of that colour stays what it is
    bl clear
    PUT 0, I_white_shulker_box
    PUT 1, I_red_dye
    bl open
    WINT "minecraft:test", 5
    bl close
    mov x23, x0
    COMP 0, x0
    MATCH "red box", 3, 3, R_red_shulker_box
    RESULT "red box", I_red_shulker_box, 1
    ADR x9, out
    ldr x9, [x9, #SK_COMP]
    ldr w10, [x23]
    cmp x9, x23
    ccmp w10, #2, #0, eq
    cset x0, eq
    CHECK "red box: shares the components", x10
    bl release
    PUT 0, I_red_shulker_box
    MATCH "red box again", 3, 3, -1
    ; maps: one more copy per blank map
    bl clear
    PUT 0, I_filled_map
    PUT 4, I_map
    PUT 5, I_map
    PUT 8, I_map
    MATCH "map copies", 3, 3, R_map_cloning
    RESULT "map copies", I_filled_map, 4
    ; a map ringed with paper, by the scale the map module tells
    bl clear
.irp c, 0, 1, 2, 3, 5, 6, 7, 8
    PUT \c, I_paper
.endr
    PUT 4, I_filled_map
    bl open
    WINT "minecraft:map_id", 41
    bl close
    COMP 4, x0
    MATCH "map without a scale", 3, 3, -1
    ADR x9, scale3
    ADR x10, _recipe_map_scale_fn
    str x9, [x10]
    MATCH "map of scale 3", 3, 3, R_map_extending
    CSTR x1, "minecraft:map_post_processing"
    bl outcomp
    ADR x0, nv
    bl _nbtr_int
    EQ w0, 1
    CHECK "map of scale 3: marked", x0
    bl release
    ADR x9, scale4
    ADR x10, _recipe_map_scale_fn
    str x9, [x10]
    MATCH "map of scale 4", 3, 3, -1
    LEAVE
; the map's id must arrive
scale3:
    cmp w0, #41
    mov w9, #3
    csinv w0, w9, wzr, eq
    ret
scale4:
    mov w0, #4
    ret

; ---------------------------------------------------------------- stations

stations:
    ENTER 32
.macro COOKS name, type, item, recipe
    PUT 0, \item
    mov w0, #\type
    ADR x1, grid
    CKCALL _recipe_cook
    sxtw x21, w0
    EQ w0, \recipe
    CHECK "\name", x21
.endm
    bl clear
    COOKS "smelt iron", RT_SMELTING, I_raw_iron, R_iron_smelting
    COOKS "blast iron", RT_BLASTING, I_raw_iron, R_iron_blasting
    COOKS "smoke iron", RT_SMOKING, I_raw_iron, -1
    COOKS "the first recipe of an item wins", RT_SMELTING, I_cobblestone, R_stone_smelting
    COOKS "nothing to smelt", RT_SMELTING, I_dirt, -1
    COOKS "empty furnace", RT_SMELTING, 0, -1
    mov w0, #I_coal
    CKCALL _recipe_fuel
    EQ w0, 1600
    CHECK "coal", x0
    mov w0, #I_dirt
    CKCALL _recipe_fuel
    EQ w0, 0
    CHECK "dirt is no fuel", x0
    ; stonecutter: both recipes of stone in order, and the count when there is no room
    PUT 0, I_stone
    ADR x0, grid
    mov x1, sp
    mov w2, #4
    CKCALL _recipe_stonecut
    ldp w9, w10, [sp]
    cmp w0, #2
    ccmp w9, #R_stone_slab_cut, #0, eq
    ccmp w10, #R_stone_stairs_cut, #0, eq
    cset x0, eq
    CHECK "stonecutter list", x9
    mov w0, #R_stone_slab_cut
    ADR x1, out
    CKCALL _recipe_result
    RESULT "stonecutter", I_stone_slab, 2
    ; smithing keeps damage and components
    bl clear
    PUT 0, I_netherite_upgrade_smithing_template
    PUT 1, I_diamond_sword
    DAMAGE 1, 300
    PUT 2, I_netherite_ingot
    bl open
    WSTR "minecraft:custom_name", "Sting"
    bl close
    COMP 1, x0
.macro SMITH name, recipe
    ADR x0, grid
    ADR x1, grid+SK_SIZE
    ADR x2, grid+2*SK_SIZE
    ADR x3, out
    CKCALL _recipe_smith
    sxtw x21, w0
    EQ w0, \recipe
    CHECK "\name", x21
.endm
    SMITH "upgrade", R_netherite_sword
    RESULT "upgrade", I_netherite_sword, 1, 300
    CSTR x1, "minecraft:custom_name"
    bl outcomp
    cmp w0, #8
    cset x0, eq
    CHECK "upgrade: name", x0
    bl release
    PUT 0, 0, 0
    SMITH "no template", -1
    ; trims: amethyst-like names lose their ending, quartz keeps its name
    PUT 0, I_sentry_armor_trim_smithing_template
    PUT 1, I_iron_chestplate
    PUT 2, I_iron_ingot
    SMITH "trim", R_sentry_trim
    RESULT "trim", I_iron_chestplate, 1, 300
    CSTR x1, "minecraft:trim"
    bl outcomp
    CSTR x1, "material"
    bl sub
    ADR x0, nv
    CSTR x1, "minecraft:iron"
    bl _nbtr_is
    CHECK "trim: material", x0
    CSTR x1, "minecraft:trim"
    bl outcomp
    CSTR x1, "pattern"
    bl sub
    ADR x0, nv
    CSTR x1, "minecraft:sentry"
    bl _nbtr_is
    CHECK "trim: pattern", x0
    ; the same trim again is refused, another material is not
    ADR x9, out
    ldr x10, [x9, #SK_COMP]
    COMP 1, x10
    SMITH "same trim", -1
    PUT 2, I_quartz
    SMITH "other material", R_sentry_trim
    bl release
    CSTR x0, "minecraft:sponge"
    CKCALL _recipe_find
    EQ w0, R_sponge
    CHECK "find a recipe by name", x0
    LEAVE

; ---------------------------------------------------------------- the book

; inv[slot] = {item, count}
.macro INV slot, item, count
    ADR x9, inv+(\slot)*SK_SIZE
    MOV32 w10, \item
    mov w11, #\count
    stp w10, w11, [x9]
.endm
.macro CELL name, slot, item, count
    ADR x9, grid+(\slot)*SK_SIZE
    ldp w10, w11, [x9]
    MOV32 w12, \item
    cmp w10, w12
    ccmp w11, #\count, #0, eq
    cset x0, eq
    bfi x10, x11, #16, #16
    mov x21, x10
    CHECK "\name", x21
.endm
.macro SLOT name, slot, item, count
    ADR x9, inv+(\slot)*SK_SIZE
    ldp w10, w11, [x9]
    MOV32 w12, \item
    cmp w10, w12
    mov w12, #\count
    ccmp w11, w12, #0, eq
    cset x0, eq
    bfi x10, x11, #16, #16
    mov x21, x10
    CHECK "\name", x21
.endm
.macro CAN name, recipe, times
    ADR x0, stock
    mov w1, #\recipe
    CKCALL _recipe_can_craft
    mov w21, w0
    EQ w0, \times
    CHECK "\name", x21
.endm
.macro PLACE name, w, recipe, flags, want
    ADR x0, inv
    ADR x1, grid
    mov w2, #\w
    mov w3, #\w
    mov w4, #\recipe
    mov w5, #\flags
    ADR x6, drops
    ADR x7, ndrops
    CKCALL _recipe_place
    mov w21, w0
    EQ w0, \want
    CHECK "\name", x21
.endm

count:                              ; stock = the inventory
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, stock
    mov w1, #0
    mov x2, #520
    bl _memset
    ADR x0, stock
    ADR x1, inv
    mov w2, #36
    mov w3, #0
    CKCALL _recipe_stock_add
    ldp x29, x30, [sp], #16
    ret
empty_inv:
    ADR x0, inv
    mov w1, #0
    mov x2, #IV_SIZE
    b _memset

book:
    ENTER 32
    ; menu/place.rs a_single_item_can_fill_several_ingredients
    bl empty_inv
    INV 3, I_oak_planks, 2
    INV 9, I_birch_planks, 2
    bl count
    CAN "2 oak and 2 birch make one table", R_crafting_table, 1
    INV 3, I_oak_planks, 64
    INV 9, 0, 0
    bl count
    CAN "64 oak make 16 tables", R_crafting_table, 16
    CAN "and 32 times sticks", R_stick, 32
    CAN "but no axe", R_iron_axe, 0
    CAN "special recipes are not placed", R_firework_star, 0
    ; the_matching_reassigns_flexible_ingredients
    bl empty_inv
    INV 0, I_stick, 1
    bl count
    CAN "one stick is not enough", R_bones, 0
    INV 1, I_bone, 1
    bl count
    CAN "stick and bone", R_bones, 1
    ; damaged, enchanted and renamed stacks are not counted
    bl open
    WSTR "minecraft:custom_name", "x"
    bl close
    ADR x9, inv
    str x0, [x9, #SK_COMP]
    bl count
    CAN "a renamed stick is not counted", R_bones, 0

    ; what the book shows for a 2x2 grid
    bl empty_inv
    INV 0, I_oak_planks, 4
    bl count
    ADR x0, stock
    mov w1, #2
    mov w2, #2
    ADR x3, flags
    CKCALL _recipe_book
    ADR x9, flags
    ldrb w10, [x9, #R_crafting_table]
    ldrb w11, [x9, #R_iron_axe]
    ldrb w12, [x9, #R_bones]
    ldrb w13, [x9, #R_iron_smelting]
    cmp w10, #2
    ccmp w11, #0, #0, eq
    ccmp w12, #1, #0, eq
    ccmp w13, #0, #0, eq
    cset x0, eq
    CHECK "book in the inventory", x10

    ; place: one set, one more on the next click, then all
    bl clear
    bl empty_inv
    INV 5, I_oak_planks, 10
    INV 20, I_birch_planks, 64
    PLACE "place a table", 3, R_crafting_table, 0, 1
    CELL "place a table: cell 0", 0, I_oak_planks, 1
    CELL "place a table: cell 1", 1, I_oak_planks, 1
    CELL "place a table: cell 2", 2, 0, 0
    CELL "place a table: cell 4", 4, I_oak_planks, 1
    SLOT "place a table: taken", 5, I_oak_planks, 6
    PLACE "place another", 3, R_crafting_table, 0, 1
    CELL "place another: cell 0", 0, I_oak_planks, 2
    SLOT "place another: taken", 5, I_oak_planks, 2
    ; all: 74 planks. A cell holds one kind: birch 64/16 = 4 cells of 16
    PLACE "place all", 3, R_crafting_table, 1, 1
    CELL "place all: cell 0", 0, I_birch_planks, 16
    CELL "place all: cell 4", 4, I_birch_planks, 16
    SLOT "place all: oak back", 5, I_oak_planks, 10
    SLOT "place all: birch used", 20, 0, 0
    ; not enough: the grid is cleared and the recipe shown as a ghost
    PLACE "ghost", 3, R_iron_axe, 0, 2
    CELL "ghost: cleared", 0, 0, 0
    ; a narrow recipe goes to the middle column of a 3x3 grid
    PLACE "place sticks", 3, R_stick, 0, 1
    ; the birch went back to slot 0, so it is the first kind counted now
    CELL "place sticks: cell 1", 1, I_birch_planks, 1
    CELL "place sticks: cell 4", 4, I_birch_planks, 1
    SLOT "place sticks: taken", 0, I_birch_planks, 62
    CELL "place sticks: cell 0", 0, 0, 0
    ; a 3x3 recipe has no room in 2x2
    bl clear
    PLACE "too large", 2, R_iron_pickaxe, 0, 0
    ; a full inventory cannot take the grid back
    bl empty_inv
    mov w22, #0
1:  ADR x9, inv
    add x9, x9, x22, lsl #5
    mov w10, #I_dirt
    mov w11, #64
    stp w10, w11, [x9]
    add w22, w22, #1
    cmp w22, #36
    b.lo 1b
    INV 0, I_oak_planks, 64
    PUT 0, I_stone, 3
    PLACE "no room", 3, R_crafting_table, 0, 0
    CELL "no room: grid kept", 0, I_stone, 3
    ; in creative it drops
    PLACE "creative", 3, R_crafting_table, 2, 1
    ADR x9, ndrops
    ldr w10, [x9]
    ADR x9, drops
    ldp w11, w12, [x9]
    cmp w10, #1
    ccmp w11, #I_stone, #0, eq
    ccmp w12, #3, #0, eq
    cset x0, eq
    CHECK "creative: the stones drop", x10
    CELL "creative: placed", 0, I_oak_planks, 1
    ; a furnace: raw iron to the input, the old input back
    bl clear
    bl empty_inv
    INV 0, I_raw_iron, 9
    PUT 0, I_cobblestone, 4
    PUT 1, I_coal, 2
    PLACE "furnace", 1, R_iron_smelting, 1, 1
    CELL "furnace: input", 0, I_raw_iron, 9
    CELL "furnace: the fuel stays", 1, I_coal, 2
    SLOT "furnace: old input back", 0, 0, 0
    SLOT "furnace: old input in a free slot", 1, I_cobblestone, 4

    ; recipe_book.rs place_cells: 1x1 in 3x3 goes to the middle, 3x1 to the middle row, 2x2 to the corner
.macro CELLS name, gw, rw, rh, want:vararg
    mov w0, #\gw
    mov w1, #\gw
    mov w2, #\rw
    mov w3, #\rh
    mov w4, #(\rw)*(\rh)
    mov x5, sp
    str xzr, [sp]
    CKCALL _recipe_cells
    ldr x21, [sp]
    ADR x9, 9f
    ldr x9, [x9]
    cmp x9, x21
    ccmp w0, #(\rw)*(\rh), #0, eq
    cset x0, eq
    .data
    .p2align 3
9:  .byte \want
    .p2align 3
    .text
    CHECK "\name", x21
.endm
    CELLS "1x1 in 3x3", 3, 1, 1, 4, 0, 0, 0, 0, 0, 0, 0
    CELLS "3x1 in 3x3", 3, 3, 1, 3, 4, 5, 0, 0, 0, 0, 0
    CELLS "1x3 in 3x3", 3, 1, 3, 1, 4, 7, 0, 0, 0, 0, 0
    CELLS "2x2 in 3x3", 3, 2, 2, 0, 1, 3, 4, 0, 0, 0, 0
    CELLS "2x3 in 3x3", 3, 2, 3, 0, 1, 3, 4, 6, 7, 0, 0
    CELLS "1x1 in 2x2", 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0
    CELLS "1x2 in 2x2", 2, 1, 2, 0, 2, 0, 0, 0, 0, 0, 0
    LEAVE
.endif
