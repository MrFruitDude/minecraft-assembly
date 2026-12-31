; The recipe book beside the inventory, the crafting table and the furnaces: which recipes are known, tabs,
; search, page, the faded recipe in the slots, and putting a recipe's items into the grid. Main thread only.
;
; Rules: crates/horizon-client/src/recipe_book.rs, recipe_book_screen.rs and game/items/recipe_book.rs of
; reference/horizon; order of the buttons: horizon-core/src/java_hash_map.rs. An entry is a recipe display:
; its number is the one a server of this version uses (RecipeIndex::from_source_refs), counted over all recipes
; in the pack's order. A transmute recipe has one per count of its material.
; screens.s calls this file only through _ui_book, which _book_init sets.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"

; screens.s: what _ui_book is asked, w0
.set BO_OPEN, 0                     ; a container opened
.set BO_SHIFT, 1                    ; -> w0 pixels the panel moves, w1 1 = the book covers it
.set BO_BACK, 2                     ; w1 MOD_*: draw the button, the faded recipe and the book
.set BO_OVER, 3                     ; draw what lies over the text field
.set BO_TIP, 4                      ; draw the tooltip of a button
.set BO_DOWN, 5                     ; w1 button, w2 slot under the mouse, w3 MOD_* -> BR_*
.set BO_AREA, 6                     ; -> 1 when the mouse is on the book
.set BO_KEY, 7                      ; w1 1 chat 2 repeat, w2 MOD_* -> BR_*
.set BO_ESC, 8                      ; -> 1 used
.set BO_FIELD, 9                    ; -> x0 the search field or 0, w1 x, w2 y
.set BO_EDITED, 10
.set BO_CRAFTED, 11                 ; w1 recipe
.set BO_GHOST, 12                   ; draw the tooltip of a faded item; w1 slot under the mouse
.set BO_LAST, 12
.set BR_USED, 1
.set BR_FIELD, 2                    ; the click is the text field's
.set BR_BLUR, 4                     ; the field loses the focus
.set BR_FOCUS, 8
; more actions for the game
.set UA_RECIPE, 28                  ; x1 display, x2 1 = as many as possible: 1 = a server does it
.set UA_BOOK, 29                    ; x1 book 0..3, x2 open, x3 only craftable: changed
.set UA_PLACED, 30                  ; x1 BE* of the furnace or 0, x2 const SK* its input before
; gui.s, text.s, menu.s
.set GU_W, 32
.set GU_H, 36
.set GU_MX, 40
.set GU_MY, 44
.set GU_NOW, 48
.set TE_BUF, 0
.set TE_HINT, 56
.set TE_SIZE, 64
.set MP_DROPFN, MN_SLOTS + 90*MS_SIZE
.set MP_DROPCTX, MP_DROPFN + 8
.set SB_BYTES, 520                  ; recipe.s
.set TF_SHADOW, 1
.set MOD_SHIFT, 1

; EB: an entry, one display of a recipe
.set EB_RECIPE, 0                   ; u32
.set EB_CAT, 4                      ; u8 0..9 as in recipe_book.rs Category, NOCAT = no tab shows it
.set EB_KIND, 5                     ; u8 EK_*
.set EB_N, 6                        ; u8 cells or ingredients
.set EB_W, 7
.set EB_H, 8
.set EB_GROUP, 12                   ; u32 string offset, 0 none
.set EB_RES, 16                     ; SK
.set EB_SIZE, 48
.set NOCAT, 255
.set EK_SHAPED, 0
.set EK_SHAPELESS, 1
.set EK_FURNACE, 2
.set MAX_ENT, 4096
.set MAX_ID, 8192                   ; a server's numbers
.set MAX_REC, 4096
.set WIDTH, 147
.set HEIGHT, 166
.set NARROW, 379
.set PAGE, 20
.set MAX_OVER, 256
.set MAX_FUEL, 1024
; GH: a slot of the faded recipe
.set GH_SLOT, 0
.set GH_N, 4                        ; items it goes through; 0: GH_SK
.set GH_IDS, 8                      ; const u32*
.set GH_SK, 16
.set GH_SIZE, 48
; nbt.s
.set TAG_BYTE, 1
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NV_SIZE, 48
.set NI_SIZE, 32
.set CRAFT, 0x8000                  ; in lists of entries: can be made now
.set NTAB, 5

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro UI r, f
    adrp x17, _ui@PAGE+\f
    ldr \r, [x17, _ui@PAGEOFF+\f]
.endm
.macro VAR name, bytes, align=2
    .zerofill __DATA,__bss,\name,\bytes,\align
.endm
.macro GLO name, bytes, align=2
    .globl \name
    .zerofill __DATA,__common,\name,\bytes,\align
.endm
; ENT r, w: r = EB* of entry w. Clobbers x17
.macro ENT r, w
    ADR x17, bk_ent
    mov w16, #EB_SIZE
    umaddl \r, \w, w16, x17
.endm

GLO _book_known, MAX_REC, 4         ; u8 per recipe: 1 known, 2 not yet looked at, 4 told to the list
GLO _book_open, 4                   ; u8 per book: crafting, furnace, blast furnace, smoker
GLO _book_filter, 4                 ; u8 per book: only what can be made
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _book_seat
_book_seat:
    .quad _book_known, MAX_REC
    .quad _book_open, 4
    .quad _book_filter, 4
    .quad tk_seen, 8                   ; 0 in a new one: _book_tick looks at everything again, and tk_has is made anew then
    .quad 0
VAR bk_ent, MAX_ENT*EB_SIZE, 4
VAR bk_n, 4
VAR bk_nrec, 4
VAR bk_first, MAX_REC*2             ; u16 first entry of each recipe
VAR bk_count, MAX_REC               ; u8 entries of each recipe
VAR bk_catid, 40                    ; registry id of each category
VAR kn_seq, MAX_ID*4, 4             ; when a display came, 0 = not known: ClientRecipeBook's HashMap
VAR kn_ent, MAX_ID*2, 4             ; its entry, 0xffff = none of ours
VAR kn_id, MAX_ENT*2, 4             ; the display number of an entry on this server
VAR kn_used, MAX_ENT, 4            ; u8 per entry: a server's number has it
VAR kn_next, 4
VAR kn_n, 4
VAR kn_cap, 4                       ; buckets
VAR kn_top, 4                       ; highest number so far + 1
VAR kn_ver, 4                       ; counts changes
VAR kn_remote, 4                    ; the list is a server's
VAR or_ver, 4                       ; the kn_ver or_list is of
VAR or_n, 4
VAR or_list, MAX_ENT*2, 4           ; entries in the map's order
VAR vw_key, 8, 3
VAR vw_tabs, 8                      ; u8 categories of the visible tabs, NOCAT = search
VAR vw_ntab, 4
VAR vw_nbt, 4                       ; buttons
VAR vw_bt, (MAX_ENT+1)*4, 4         ; u32 first item of each in vw_items; one more at the end
VAR vw_items, MAX_ENT*2, 4          ; u16 entry | CRAFT
VAR vw_sb, SB_BYTES+8, 4
VAR co_n, 4                         ; collections while building
VAR co_head, MAX_ENT*2, 4
VAR co_tail, MAX_ENT*2, 4
VAR co_next, MAX_ENT*2, 4           ; by entry, + 1
VAR co_cat, MAX_ENT, 4
VAR co_group, MAX_ENT*4, 4
VAR bk_tab, 4                       ; category + 1, 0 = search
VAR bk_page, 4
VAR bk_time, 4                      ; f32 ticks
VAR bk_last, 8, 3                   ; ns of the last frame
VAR bk_mods, 4
VAR bk_te, TE_SIZE, 4
VAR bk_text, 204, 4
VAR an_tab, NTAB*4, 2               ; f32 ticks left of the squeeze
VAR an_bt, PAGE*4, 2
VAR an_page, 4                      ; the page an_bt is of
VAR pl_last, 4                      ; entry placed last + 1
VAR pl_click, 4                     ; entry clicked last + 1
VAR ov_n, 4                         ; recipes in the choice of one button, 0 = closed
VAR ov_x, 4
VAR ov_y, 4
VAR ov_list, MAX_OVER*2, 2
VAR gh_n, 4
VAR gh_list, 11*GH_SIZE, 4
VAR fu_n, 4
VAR fu_list, MAX_FUEL*4, 4
VAR tk_seen, 8, 3                   ; the inventory _book_tick saw last
VAR tk_has, 8192, 4                 ; u8 per item
VAR sk_one, SK_SIZE, 4

.macro STRP text
    .section __TEXT,__cstring,cstring_literals
Lst\@: .asciz "\text"
    .section __DATA,__const
    .quad Lst\@
.endm
.section __DATA,__const
.p2align 3
cats:                               ; recipe_book.rs Category::name
.irp n, crafting_building_blocks, crafting_redstone, crafting_equipment, crafting_misc, furnace_food, furnace_blocks, furnace_misc, blast_furnace_blocks, blast_furnace_misc, smoker_food
    STRP "minecraft:\n"
.endr
icons:                              ; Tab::icons: two each, by category, then the search
.irp n, bricks, , redstone, , iron_axe, golden_sword, lava_bucket, apple, porkchop, , stone, , lava_bucket, emerald, redstone_ore, , iron_shovel, golden_leggings, porkchop, , compass,
    .ifb \n
    .quad 0
    .else
    STRP "minecraft:\n"
    .endif
.endr
toggles:                            ; what the filter shows when it is on
.irp n, craftable, smeltable, blastable, smokable
    STRP "gui.recipebook.toggleRecipes.\n"
.endr
keys_open:                          ; BookType::keys
.irp n, isGuiOpen, isFurnaceGuiOpen, isBlastingFurnaceGuiOpen, isSmokerGuiOpen
    STRP "\n"
.endr
keys_filter:
.irp n, isFilteringCraftable, isFurnaceFilteringCraftable, isBlastingFurnaceFilteringCraftable, isSmokerFilteringCraftable
    STRP "\n"
.endr
sl_names:                           ; by CRAFT 1, many 2
    STRP "gui/sprites/recipe_book/slot_uncraftable"
    STRP "gui/sprites/recipe_book/slot_craftable"
    STRP "gui/sprites/recipe_book/slot_many_uncraftable"
    STRP "gui/sprites/recipe_book/slot_many_craftable"
fi_names:                           ; furnace 4, on 2, under the mouse 1
.irp p, filter_disabled, filter_enabled, furnace_filter_disabled, furnace_filter_enabled
    STRP "gui/sprites/recipe_book/\p"
    STRP "gui/sprites/recipe_book/\p\()_highlighted"
.endr
ov_names:                           ; furnace 4, not possible 2, under the mouse 1
.irp p, crafting_overlay, crafting_overlay_disabled, furnace_overlay, furnace_overlay_disabled
    STRP "gui/sprites/recipe_book/\p"
    STRP "gui/sprites/recipe_book/\p\()_highlighted"
.endr
.p2align 2
tabs:                               ; BookType::tabs without the search, NOCAT ends
    .byte 2, 0, 3, 1, NOCAT, 0, 0, 0
    .byte 4, 5, 6, NOCAT, 0, 0, 0, 0
    .byte 7, 8, NOCAT, 0, 0, 0, 0, 0
    .byte 9, NOCAT, 0, 0, 0, 0, 0, 0
.text
.p2align 2

; ---------------------------------------------------------------- the entries

; rec(w0 recipe) -> x0 RC*. Leaf
rec:
    ADR x9, bk_recs
    ldr x9, [x9]
    mov w10, #RC_SIZE
    umaddl x0, w0, w10, x9
    ret
VAR bk_recs, 8, 3
VAR bk_data, 8, 3

; _book_init() -> number of displays. After _pack_open and _recipe_init. Lays out every recipe and lets
; screens.s know the book is there
FN _book_init
    ENTER 32
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    STV x0, bk_data
    mov w0, #SEC_RECIPES
    mov x1, sp
    bl _pack_sec
    STV x0, bk_recs
    mov w9, #0
    cbz x0, 1f
    ldr x9, [sp]
    mov w10, #RC_SIZE
    udiv x9, x9, x10
    cmp x9, #MAX_REC
    mov w10, #MAX_REC
    csel w9, w9, w10, lo
1:  STV w9, bk_nrec
    mov w20, w9
    mov w19, #0                     ; recipe
    mov w21, #0                     ; display
2:  cmp w19, w20
    b.hs 9f
    mov w0, w19
    bl rec
    mov x22, x0
    ldrb w23, [x22, #RC_TYPE]
    ADR x9, bk_first
    strh w21, [x9, w19, uxtw #1]
    mov w24, #1                     ; displays
    mov w25, #0                     ; ingredients of the first beside RC_NING
    cmp w23, #RT_BREWING
    b.eq 8f
    cmp w23, #RT_TRANSMUTE
    b.ne 3f
    LDV x9, bk_data                 ; words after two ingredients and the components: least, most, adds
    ldr w10, [x22, #RC_ING]
    add x9, x9, w10, uxtw #2
    ldp w25, w10, [x9, #12]
    ldr w28, [x9, #20]
    subs w24, w10, w25
    csinc w24, wzr, w24, lt
    b 4f
3:  cmp w23, #RT_SPECIAL
    b.ne 4f
    ldr w0, [x22, #RC_SPECIAL]
    bl _pack_str
    mov x26, x0
    CSTR x1, "minecraft:crafting_dye"
    bl _strcmp
    cbz w0, 4f
    mov x0, x26
    CSTR x1, "minecraft:crafting_imbue"
    bl _strcmp
    cbnz w0, 8f                     ; never learned, no display
4:  ADR x9, bk_count
    strb w24, [x9, w19, uxtw]
    mov w27, #0
5:  cmp w27, w24
    b.hs 8f
    mov w9, #MAX_ENT
    cmp w21, w9
    b.hs 9f
    ENT x26, w21
    str w19, [x26, #EB_RECIPE]
    ldr w9, [x22, #RC_GROUP]
    str w9, [x26, #EB_GROUP]
    mov x0, x22
    bl categ
    strb w0, [x26, #EB_CAT]
    ldrb w9, [x22, #RC_NING]
    mov w10, #EK_SHAPELESS
    cbnz w23, 51f
    mov w10, #EK_SHAPED
    ldrb w11, [x22, #RC_W]
    ldrb w12, [x22, #RC_H]
    strb w11, [x26, #EB_W]
    strb w12, [x26, #EB_H]
    b 53f
51: sub w11, w23, #RT_SMELTING
    cmp w11, #RT_CAMPFIRE-RT_SMELTING
    b.hi 52f
    mov w10, #EK_FURNACE
52: cmp w23, #RT_TRANSMUTE
    b.ne 521f
    add w9, w25, w27                ; the input and that many of the material
    add w9, w9, #1
521: cmp w23, #RT_SPECIAL
    b.ne 53f
    ldr w0, [x22, #RC_SPECIAL]      ; imbue fills the grid
    bl _pack_str
    CSTR x1, "minecraft:crafting_imbue"
    bl _strcmp
    cmp w0, #0
    mov w9, #9
    mov w10, #2
    csel w9, w9, w10, eq
    mov w10, #EK_SHAPELESS
53: strb w9, [x26, #EB_N]
    strb w10, [x26, #EB_KIND]
    mov w0, w19
    add x1, x26, #EB_RES
    bl _recipe_result
    cbnz w0, 6f
    ldrb w9, [x26, #EB_CAT]
    cmp w9, #NOCAT
    b.eq 7f
    mov w0, w21                     ; it keeps its first ingredient
    mov w1, #0
    mov x2, sp
    bl ingred
    ldr w9, [sp]
    cbz w9, 7f
    ldr w1, [x0]
    ldr w2, [x22, #RC_COUNT]
    cmp w2, #1
    csinc w2, w2, wzr, hi
    add x0, x26, #EB_RES
    bl _item_set
6:  cmp w23, #RT_TRANSMUTE
    b.ne 7f
    cbz w28, 7f
    ldr w9, [x26, #EB_RES+SK_COUNT]
    add w9, w9, w25
    add w9, w9, w27
    str w9, [x26, #EB_RES+SK_COUNT]
7:  add w21, w21, #1
    add w27, w27, #1
    b 5b
8:  add w19, w19, #1
    b 2b
9:  STV w21, bk_n
    mov w19, #0                     ; the categories' numbers in the registry
10: ADR x9, cats
    ldr x1, [x9, w19, uxtw #3]
    CSTR x0, "minecraft:recipe_book_category"
    bl _reg_find
    ADR x9, bk_catid
    str w0, [x9, w19, uxtw #2]
    add w19, w19, #1
    cmp w19, #10
    b.lo 10b
    ADR x0, bk_te
    ADR x1, bk_text
    mov w2, #50
    mov w3, #0
    mov w4, #0
    mov w5, #81
    mov w6, #14
    mov w7, #1
    bl _textedit_init
    bl fuels
    bl _book_reset
    ADR x9, _ui_book
    ADR x10, asked
    str x10, [x9]
    LDV w0, bk_n
    LEAVE

; categ(RC*) -> w0 category or NOCAT. Leaf. recipe_book.rs Book::build. RC_CATEGORY is vanilla's enum:
; building, redstone, equipment, misc for crafting, food, blocks, misc for cooking
categ:
    ldrb w9, [x0, #RC_TYPE]
    ldr w10, [x0, #RC_CATEGORY]
    cmp w9, #RT_SHAPELESS
    b.ls 1f
    cmp w9, #RT_TRANSMUTE
    b.hs 1f
    cmp w9, #RT_SMELTING
    b.eq 2f
    cmp w9, #RT_BLASTING
    b.eq 3f
    cmp w9, #RT_SMOKING
    mov w0, #9
    mov w11, #NOCAT
    csel w0, w0, w11, eq
    ret
1:  mov w0, #3
    cmp w10, #3
    csel w0, w10, w0, ls
    ret
2:  mov w0, #2
    cmp w10, #2
    csel w0, w10, w0, ls
    add w0, w0, #4
    ret
3:  cmp w10, #1
    mov w0, #7
    cinc w0, w0, ne
    ret

; word(w0 entry, w1 which ingredient, cells of a shaped one) -> w0 ingredient word, 0 = empty. Leaf
word:
    ENT x9, w0
    ldrb w10, [x9, #EB_N]
    cmp w1, w10
    b.hs 9f
    ldr w10, [x9, #EB_RECIPE]
    LDV x11, bk_recs
    mov w12, #RC_SIZE
    umaddl x11, w10, w12, x11
    ldrb w12, [x11, #RC_TYPE]
    ldr w13, [x11, #RC_ING]
    LDV x14, bk_data
    add x14, x14, w13, uxtw #2
    cmp w12, #RT_TRANSMUTE
    b.ne 1f
    cmp w1, #0                      ; the input, then only the material
    cset w1, ne
    b 2f
1:  cmp w12, #RT_SPECIAL
    b.ne 2f
    ldrb w10, [x9, #EB_N]
    cmp w10, #9
    b.ne 2f
    cmp w1, #4                      ; imbue: the source in the middle
    cset w1, ne
2:  ldr w0, [x14, w1, uxtw #2]
    ret
9:  mov w0, #0
    ret
; ingred(w0 entry, w1 which, u32 *n) -> const u32* items that fit
ingred:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    bl word
    ldr x1, [sp, #16]
    str wzr, [x1]
    cbz w0, 1f
    bl _recipe_ing_ids
1:  ldp x29, x30, [sp], #32
    ret

; fits(w0 entry, w1 side of the grid) -> 1. Entry::fits. Leaf
fits:
    ENT x9, w0
    ldrb w10, [x9, #EB_KIND]
    cmp w10, #EK_SHAPELESS
    b.hi 1f
    b.eq 2f
    ldrb w10, [x9, #EB_W]
    ldrb w11, [x9, #EB_H]
    cmp w10, w1
    ccmp w11, w1, #2, ls
    cset w0, ls
    ret
2:  ldrb w10, [x9, #EB_N]
    mul w11, w1, w1
    cmp w10, w11
    cset w0, ls
    ret
1:  mov w0, #1
    ret

; fuels(): what the fuel slot of a faded recipe goes through: items with the same burn time together, in
; the order of their first one. recipe_book.rs Book::ghost
fuels:
    ENTER
    mov w19, #0
    mov w0, #SEC_ITEMS
    sub sp, sp, #16
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    mov w10, #IT_SIZE
    udiv x20, x9, x10
    mov w21, #1
1:  cmp w21, w20
    b.hs 9f
    mov w0, w21
    bl _recipe_fuel
    cbz w0, 5f
    mov w22, w0
    mov w23, #1                     ; seen earlier?
2:  cmp w23, w21
    b.hs 3f
    mov w0, w23
    bl _recipe_fuel
    cmp w0, w22
    b.eq 5f
    add w23, w23, #1
    b 2b
3:  mov w0, w23
    bl _recipe_fuel
    cmp w0, w22
    b.ne 4f
    mov w9, #MAX_FUEL
    cmp w19, w9
    b.hs 9f
    ADR x9, fu_list
    str w23, [x9, w19, uxtw #2]
    add w19, w19, #1
4:  add w23, w23, #1
    cmp w23, w20
    b.lo 3b
5:  add w21, w21, #1
    b 1b
9:  STV w19, fu_n
    LEAVE

; ---------------------------------------------------------------- what is known

; _book_reset(): nothing is known, every book closed: before a world or a server is entered
FN _book_reset
    ENTER
    ADR x0, _book_known
    mov w1, #0
    mov x2, #MAX_REC
    bl _memset
    ADR x9, _book_open
    str wzr, [x9]
    ADR x9, _book_filter
    str wzr, [x9]
    STV wzr, kn_remote
    STV xzr, tk_seen
    STV wzr, kn_cap
    bl kn_clear
    bl shut
    LEAVE
; kn_clear(): the list is empty but keeps its buckets
kn_clear:
    stp x29, x30, [sp, #-16]!
    ADR x0, kn_seq
    mov w1, #0
    mov x2, #MAX_ID*4
    bl _memset
    ADR x0, kn_used
    mov w1, #0
    mov x2, #MAX_ENT
    bl _memset
    STV wzr, kn_next
    STV wzr, kn_n
    STV wzr, kn_top
    ADR x9, kn_id                   ; our own numbers
    mov w10, #0
1:  strh w10, [x9, w10, uxtw #1]
    add w10, w10, #1
    cmp w10, #MAX_ENT
    b.lo 1b
    LDV w9, kn_ver
    add w9, w9, #1
    STV w9, kn_ver
    ldp x29, x30, [sp], #16
    ret
; kn_add(w0 display number, w1 entry or 0xffff). java_hash_map.rs put
kn_add:
    cmp w0, #MAX_ID
    b.hs 9f
    ADR x9, kn_ent
    strh w1, [x9, w0, uxtw #1]
    cmp w1, #MAX_ENT
    b.hs 1f
    ADR x9, kn_id
    strh w0, [x9, w1, uxtw #1]
1:  LDV w10, kn_ver
    add w10, w10, #1
    STV w10, kn_ver
    ADR x9, kn_seq
    ldr w10, [x9, w0, uxtw #2]
    cbnz w10, 9f
    LDV w10, kn_next
    add w10, w10, #1
    STV w10, kn_next
    str w10, [x9, w0, uxtw #2]
    LDV w10, kn_top
    add w11, w0, #1
    cmp w10, w11
    csel w10, w10, w11, hi
    STV w10, kn_top
    LDV w10, kn_n
    add w10, w10, #1
    STV w10, kn_n
    LDV w11, kn_cap
    mov w12, #16
    cmp w11, #0
    csel w11, w12, w11, eq
    add w12, w11, w11, lsl #1
    cmp w10, w12, lsr #2
    b.ls 2f
    lsl w11, w11, #1
2:  STV w11, kn_cap
9:  ret
; kn_del(w0 display number)
kn_del:
    cmp w0, #MAX_ID
    b.hs 9f
    ADR x9, kn_seq
    ldr w10, [x9, w0, uxtw #2]
    cbz w10, 9f
    str wzr, [x9, w0, uxtw #2]
    LDV w10, kn_n
    sub w10, w10, #1
    STV w10, kn_n
    LDV w10, kn_ver
    add w10, w10, #1
    STV w10, kn_ver
9:  ret

; What a server says, from bookwire.s. game/items/recipe_book.rs remote_recipe_book_*, recipe_book.rs
; use_server_entries. Its entries are matched to ours: the same number when it makes the same item in the same
; category, else another one that does, else it is known but not shown.

; _book_srv_begin(w0 1 = this is the whole book)
FN _book_srv_begin
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDV w9, kn_remote
    mov w10, #1
    STV w10, kn_remote
    cbz w9, 1f                      ; what was known came from a world
    cbz w0, 2f
1:  bl kn_clear
    ADR x0, _book_known
    mov w1, #0
    mov x2, #MAX_REC
    bl _memset
2:  ldp x29, x30, [sp], #16
    ret
; _book_srv_add(w0 display number, w1 number of its category, w2 result item or -1, w3 flags: 2 = new) -> entry
; or 0xffff
FN _book_srv_add
    ENTER
    mov w19, w0
    mov w21, w2
    mov w22, w3
    cmp w0, #MAX_ID
    b.hs 8f
    ADR x9, bk_catid                ; our category, NOCAT when it has no tab
    mov w20, #0
1:  ldr w10, [x9, w20, uxtw #2]
    cmp w10, w1
    b.eq 2f
    add w20, w20, #1
    cmp w20, #10
    b.lo 1b
    mov w20, #NOCAT
2:  bl srv_free                     ; a number that comes again is judged afresh
    LDV w24, bk_n
    ADR x25, kn_used
    mov w23, w19
    cmp w20, #NOCAT
    b.eq 7f
    cmp w23, w24
    b.hs 3f
    bl srv_same
    b.eq 6f
3:  mov w23, #0
4:  cmp w23, w24
    b.hs 7f
    ldrb w9, [x25, w23, uxtw]
    cbnz w9, 5f
    cmn w21, #1                     ; without a result only the number can tell
    b.eq 5f
    bl srv_same
    b.eq 6f
5:  add w23, w23, #1
    b 4b
6:  ldrb w9, [x25, w23, uxtw]
    cbz w9, 61f
    ADR x9, kn_id                   ; the number that had it matched less well
    ldrh w9, [x9, w23, uxtw #1]
    ADR x10, kn_ent
    mov w11, #0xffff
    strh w11, [x10, w9, uxtw #1]
61: mov w9, #1
    strb w9, [x25, w23, uxtw]
    ENT x9, w23
    ldr w9, [x9, #EB_RECIPE]
    ADR x10, _book_known
    ldrb w11, [x10, w9, uxtw]
    and w12, w22, #2
    orr w11, w11, w12
    mov w12, #5
    orr w11, w11, w12
    strb w11, [x10, w9, uxtw]
    mov w0, w19
    mov w1, w23
    bl kn_add
    mov w0, w23
    LEAVE
7:  mov w0, w19
    mov w1, #0xffff
    bl kn_add
8:  mov w0, #0xffff
    LEAVE
; _book_srv_recipe(w0 display number, w1 result item or -1, w2 what _book_srv_add gave) -> w0 our recipe or -1.
; One that no tab shows (stonecutter, smithing) goes by its number, as recipe_of_display does, when it makes the same item
FN _book_srv_recipe
    LDV w9, bk_n
    cmp w2, w9
    b.lo 1f
    cmp w0, w9
    b.hs 8f
    mov w2, w0
    ENT x10, w2
    ldrb w9, [x10, #EB_CAT]
    cmp w9, #NOCAT
    b.ne 8f
    cmn w1, #1
    b.eq 1f
    ldr w9, [x10, #EB_RES+SK_ITEM]
    cmp w9, w1
    b.ne 8f
1:  ENT x10, w2
    ldr w0, [x10, #EB_RECIPE]
    ret
8:  mov w0, #-1
    ret
; srv_same: eq when entry w23 is of category w20 and makes item w21 (-1: any)
srv_same:
    ENT x9, w23
    ldrb w10, [x9, #EB_CAT]
    cmp w10, w20
    b.ne 1f
    cmn w21, #1
    b.eq 1f
    ldr w10, [x9, #EB_RES+SK_ITEM]
    cmp w10, w21
1:  ret
; srv_free: the entry of display number w19 is nobody's again
srv_free:
    ADR x9, kn_seq
    ldr w9, [x9, w19, uxtw #2]
    cbz w9, 1f
    ADR x9, kn_ent
    ldrh w9, [x9, w19, uxtw #1]
    cmp w9, #MAX_ENT
    b.hs 1f
    ADR x10, kn_used
    strb wzr, [x10, w9, uxtw]
    ENT x9, w9
    ldr w9, [x9, #EB_RECIPE]
    ADR x10, _book_known
    strb wzr, [x10, w9, uxtw]
1:  ret
; _book_srv_remove(w0 display number)
FN _book_srv_remove
    ENTER
    mov w19, w0
    cmp w0, #MAX_ID
    b.hs 9f
    bl srv_free
    mov w0, w19
    bl kn_del
9:  LEAVE
; _book_srv_settings(const u8[8]): open and filter of the four books
FN _book_srv_settings
    ADR x9, _book_open
    ADR x10, _book_filter
    mov x11, #0
1:  ldrb w12, [x0], #1
    strb w12, [x9, x11]
    ldrb w12, [x0], #1
    strb w12, [x10, x11]
    add x11, x11, #1
    cmp x11, #4
    b.lo 1b
    ret
; _book_srv_entry(w0 display number) -> its entry, 0xffff none of ours, -1 not known. For tests
FN _book_srv_entry
    cmp w0, #MAX_ID
    b.hs 1f
    ADR x9, kn_seq
    ldr w9, [x9, w0, uxtw #2]
    cbz w9, 1f
    ADR x9, kn_ent
    ldrh w0, [x9, w0, uxtw #1]
    ret
1:  mov w0, #-1
    ret
; _book_entry_recipe(w0 entry) -> its recipe. For tests
FN _book_entry_recipe
    ENT x9, w0
    ldr w0, [x9, #EB_RECIPE]
    ret
; _book_srv_count() -> numbers known, w1 of them shown. For tests
FN _book_srv_count
    ENTER
    bl order
    LDV w0, kn_n
    LDV w1, or_n
    LEAVE

; sync(): the list learns what _book_known has become. game/items/recipe_book.rs sync_client_book
sync:
    ENTER
    LDV w9, kn_remote
    cbnz w9, 9f
    LDV w20, bk_nrec
    mov w19, #0
    ADR x21, _book_known
1:  cmp w19, w20
    b.hs 9f
    ldrb w22, [x21, w19, uxtw]
    ubfx w9, w22, #2, #1
    and w10, w22, #1
    cmp w9, w10
    b.eq 4f
    eor w9, w22, #4
    strb w9, [x21, w19, uxtw]
    ADR x9, bk_first
    ldrh w23, [x9, w19, uxtw #1]
    ADR x9, bk_count
    ldrb w24, [x9, w19, uxtw]
2:  cbz w24, 4f
    sub w24, w24, #1
    mov w0, w23
    mov w1, w23
    add w23, w23, #1
    tbz w22, #0, 3f
    bl kn_add
    b 2b
3:  bl kn_del
    b 2b
4:  add w19, w19, #1
    b 1b
9:  LEAVE

; order(): or_list, the known entries as the HashMap walks them: bucket by bucket, in a bucket as they came
order:
    ENTER
    LDV w9, kn_ver
    LDV w10, or_ver
    cmp w9, w10
    b.eq 9f
    STV w9, or_ver
    LDV w19, kn_cap
    LDV w20, kn_top
    ADR x21, kn_seq
    ADR x22, kn_ent
    ADR x23, or_list
    mov w24, #0
    mov w25, #0                     ; bucket
1:  cmp w25, w19
    b.hs 8f
    cmp w25, w20
    b.hs 8f
    mov w26, #0                     ; the last one taken
2:  mov w10, #-1                    ; the next: least above w26
    mov w11, w25
3:  cmp w11, w20
    b.hs 4f
    ldr w12, [x21, w11, uxtw #2]
    cmp w12, w26
    ccmp w12, w10, #2, hi
    b.hs 31f
    mov w10, w12
    mov w13, w11
31: add w11, w11, w19
    b 3b
4:  cmn w10, #1
    b.eq 5f
    mov w26, w10
    ldrh w12, [x22, w13, uxtw #1]
    cmp w12, #MAX_ENT
    b.hs 2b
    cmp w24, #MAX_ENT
    b.hs 2b
    strh w12, [x23, w24, uxtw #1]
    add w24, w24, #1
    b 2b
5:  add w25, w25, #1
    b 1b
8:  STV w24, or_n
9:  LEAVE

; _book_learn(w0 recipe) -> 1 when it was new. Special ones are never learned. recipe_book.rs add_recipes
FN _book_learn
    LDV w9, bk_nrec
    cmp w0, w9
    b.hs 1f
    ADR x9, bk_count
    ldrb w9, [x9, w0, uxtw]
    cbz w9, 1f
    ADR x9, _book_known
    ldrb w10, [x9, w0, uxtw]
    tbnz w10, #0, 1f
    orr w10, w10, #3
    strb w10, [x9, w0, uxtw]
    mov w0, #1
    ret
1:  mov w0, #0
    ret
; _book_forget(w0 recipe) -> 1 when it was known
FN _book_forget
    LDV w9, bk_nrec
    cmp w0, w9
    b.hs 1b
    ADR x9, _book_known
    ldrb w10, [x9, w0, uxtw]
    tbz w10, #0, 1b
    and w10, w10, #4
    strb w10, [x9, w0, uxtw]
    mov w0, #1
    ret

; _book_tick(const IV*, w1 1 = the player touches water) -> recipes learned. Once a tick in a world of our own.
; The rows of mcasm/recipe_unlocks {u32 recipe, u32 kind, u32 value} are the recipes' advancements: 0 has that
; item, 1 has an item of that tag, 2 in water, 3 at once, 4 at least so many slots in use
FN _book_tick
    ENTER 16
    mov x19, x0
    mov w20, w1
    MOV64 x21, 0xcbf29ce484222325
    MOV64 x22, 0x100000001b3
    eor x21, x21, x20
    mul x21, x21, x22
    mov x9, x19
    mov w10, #IV_N
1:  ldp w11, w12, [x9], #SK_SIZE
    cmp w12, #0
    csel w11, w11, wzr, gt
    eor x21, x21, x11
    mul x21, x21, x22
    subs w10, w10, #1
    b.ne 1b
    mov w28, #0
    LDV x9, tk_seen
    cmp x9, x21
    b.eq 9f
    STV x21, tk_seen
    CSTR x0, "mcasm/recipe_unlocks"
    mov x1, sp
    bl _json_file
    cbz x0, 9f
    mov x23, x0
    ldr x24, [sp]
    mov x9, #12
    udiv x24, x24, x9
    ADR x0, tk_has
    mov w1, #0
    mov x2, #8192
    bl _memset
    ADR x25, tk_has
    mov w26, #0                     ; slots in use
    mov w10, #0
2:  add x9, x19, x10, lsl #5
    ldp w11, w12, [x9]
    cmp w12, #0
    b.le 3f
    cbz w11, 3f
    add w26, w26, #1
    cmp w11, #8192
    b.hs 3f
    mov w12, #1
    strb w12, [x25, w11, uxtw]
3:  add w10, w10, #1
    cmp w10, #IV_N
    b.lo 2b
4:  cbz x24, 9f
    sub x24, x24, #1
    ldp w27, w9, [x23]
    ldr w10, [x23, #8]
    add x23, x23, #12
    ADR x11, _book_known
    cmp w27, #MAX_REC
    b.hs 4b
    ldrb w11, [x11, w27, uxtw]
    tbnz w11, #0, 4b
    cbz w9, 5f
    cmp w9, #2
    b.lo 6f
    b.eq 7f
    cmp w9, #4
    b.lo 8f
    cmp w26, w10
    b.hs 8f
    b 4b
5:  cmp w10, #8192
    b.hs 4b
    ldrb w9, [x25, w10, uxtw]
    cbnz w9, 8f
    b 4b
6:  str w10, [sp, #8]
    mov w22, #0
61: add x9, x19, x22, lsl #5
    ldp w1, w2, [x9]
    cmp w2, #0
    b.le 62f
    cbz w1, 62f
    ldr w0, [sp, #8]
    bl _tag_has
    cbnz w0, 8f
62: add w22, w22, #1
    cmp w22, #IV_N
    b.lo 61b
    b 4b
7:  cbz w20, 4b
8:  mov w0, w27
    bl _book_learn
    add w28, w28, w0
    b 4b
9:  mov w0, w28
    LEAVE

; find(cstr id) -> w0 recipe or -1. The recipes are sorted by path with ".json" after it: the end counts as '.'
find:
    ENTER
    mov x19, x0
    mov w1, #':'
    bl _strchr
    cbz x0, 1f
    sub x2, x0, x19
    cmp x2, #9
    b.ne 8f
    mov x20, x0
    mov x0, x19
    CSTR x1, "minecraft"
    mov x2, #9
    bl _strncmp
    cbnz w0, 8f
    add x19, x20, #1
1:  mov w20, #0
    LDV w21, bk_nrec
2:  cmp w20, w21
    b.hs 8f
    add w22, w20, w21
    lsr w22, w22, #1
    mov w0, w22
    bl rec
    ldr w0, [x0, #RC_NAME]
    bl _pack_str
    add x9, x0, #10                 ; "minecraft:"
    mov x10, x19
    mov w13, #'.'
3:  ldrb w11, [x10], #1
    ldrb w12, [x9], #1
    orr w14, w11, w12
    cbz w14, 7f
    cmp w11, #0
    csel w11, w13, w11, eq
    cmp w12, #0
    csel w12, w13, w12, eq
    cmp w11, w12
    b.eq 3b
    b.lo 4f
    add w20, w22, #1
    b 2b
4:  mov w21, w22
    b 2b
7:  mov w0, w22
    LEAVE
8:  mov w0, #-1
    LEAVE

; _book_nbt_write(NW*): the entry recipeBook of the open player compound. recipe_book.rs Settings::write
FN _book_nbt_write
    ENTER
    mov x19, x0
    CSTR x1, "recipeBook"
    bl _nbtw_begin
    mov w20, #0
1:  ADR x9, _book_open
    ldrb w9, [x9, w20, uxtw]
    cbz w9, 2f
    ADR x9, keys_open
    ldr x1, [x9, w20, uxtw #3]
    mov x0, x19
    mov x2, #1
    bl _nbtw_byte
2:  ADR x9, _book_filter
    ldrb w9, [x9, w20, uxtw]
    cbz w9, 3f
    ADR x9, keys_filter
    ldr x1, [x9, w20, uxtw #3]
    mov x0, x19
    mov x2, #1
    bl _nbtw_byte
3:  add w20, w20, #1
    cmp w20, #4
    b.lo 1b
    CSTR x1, "recipes"
    mov w2, #1
    bl 5f
    CSTR x1, "toBeDisplayed"
    mov w2, #3
    bl 5f
    mov x0, x19
    bl _nbtw_end
    LEAVE
5:  ; the list x1 of recipes that have all bits of w2
    stp x29, x30, [sp, #-16]!
    mov w22, w2
    ADR x23, _book_known
    LDV w24, bk_nrec
    mov w3, #0
    mov w9, #0
6:  cmp w9, w24
    b.hs 7f
    ldrb w10, [x23, w9, uxtw]
    bics wzr, w22, w10
    cinc w3, w3, eq
    add w9, w9, #1
    b 6b
7:  mov x0, x19
    mov w2, #TAG_STRING
    bl _nbtw_list
    mov w21, #0
8:  cmp w21, w24
    b.hs 9f
    ldrb w10, [x23, w21, uxtw]
    mov w25, w21
    add w21, w21, #1
    bics wzr, w22, w10
    b.ne 8b
    mov w0, w25
    bl rec
    ldr w0, [x0, #RC_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x19
    mov x1, #0
    bl _nbtw_string
    b 8b
9:  ldp x29, x30, [sp], #16
    ret

; _book_nbt_read(const NV *player compound): after _book_reset or instead of it. Recipes nobody knows are left
; out; without both lists nothing is read. Settings::read_valid
FN _book_nbt_read
    ENTER 3*NV_SIZE+16
    mov x19, x0
    bl _book_reset
    mov x0, sp
    mov x1, x19
    CSTR x2, "recipeBook"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "recipes"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #2*NV_SIZE
    mov x1, sp
    CSTR x2, "toBeDisplayed"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #NV_SIZE
    mov w1, #1
    bl 5f
    add x0, sp, #2*NV_SIZE
    mov w1, #2
    bl 5f
    mov w20, #0
1:  ADR x9, keys_open
    ldr x2, [x9, w20, uxtw #3]
    bl 3f
    ADR x9, _book_open
    strb w0, [x9, w20, uxtw]
    ADR x9, keys_filter
    ldr x2, [x9, w20, uxtw #3]
    bl 3f
    ADR x9, _book_filter
    strb w0, [x9, w20, uxtw]
    add w20, w20, #1
    cmp w20, #4
    b.lo 1b
9:  LEAVE
3:  str x30, [sp, #3*NV_SIZE]
    add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_get
    cmp w0, #TAG_BYTE
    mov w0, #0
    b.ne 4f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    cmp x0, #0
    cset w0, ne
4:  ldr x30, [sp, #3*NV_SIZE]
    ret
5:  ; every recipe the list x0 names gets the bit w1
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #NI_SIZE+NV_SIZE+256
    mov w21, w1
    mov x1, x0
    mov x0, sp
    bl _nbtr_iter
6:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 7f
    cmp w0, #TAG_STRING
    b.ne 6b
    add x0, sp, #NI_SIZE
    add x1, sp, #NI_SIZE+NV_SIZE
    mov x2, #256
    bl _nbtr_str
    tbnz x0, #63, 6b
    add x0, sp, #NI_SIZE+NV_SIZE
    bl find
    tbnz w0, #31, 6b
    ADR x9, _book_known
    ldrb w10, [x9, w0, uxtw]
    orr w10, w10, w21
    cmp w10, #2                     ; to be shown but not known: never
    csel w10, wzr, w10, eq
    strb w10, [x9, w0, uxtw]
    b 6b
7:  mov sp, x29
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- what is on screen

; book_now() -> w0 book of the open menu 0..3 or -1, w1 side of its grid (furnaces 1), x2 MN*
book_now:
    stp x29, x30, [sp, #-16]!
    bl _ui_top
    UI x2, UI_MENU
    cmp w0, #SC_CONTAINER
    ccmp x2, #0, #4, eq
    b.eq 8f
    ldr w9, [x2, #MN_KIND]
    mov w0, #0
    mov w1, #2
    cbz w9, 9f                      ; MK_INVENTORY
    mov w1, #3
    cmp w9, #MK_CRAFTING
    b.eq 9f
    mov w1, #1
    sub w0, w9, #MK_FURNACE-1
    sub w9, w9, #MK_FURNACE
    cmp w9, #MK_SMOKER-MK_FURNACE
    b.ls 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #16
    ret
; open_now() -> flags ne when the menu's book is open, and book_now's results
open_now:
    stp x29, x30, [sp, #-16]!
    bl book_now
    mov w9, #0
    tbnz w0, #31, 1f
    ADR x9, _book_open
    ldrb w9, [x9, w0, uxtw]
1:  cmp w9, #0
    ldp x29, x30, [sp], #16
    ret
; where() -> w0, w1 the book's corner, w2 1 when it covers the menu. Leaf. RecipeBookComponent.getXOrigin
where:
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    cmp w10, #NARROW
    cset w2, lt
    sub w0, w10, #WIDTH
    asr w0, w0, #1
    mov w9, #86
    csel w9, wzr, w9, lt
    sub w0, w0, w9
    sub w1, w11, #HEIGHT
    asr w1, w1, #1
    ret
; shift(w0 book) -> w0 pixels its menu moves to the right, w1 1 when the book covers it
shift:
    stp x29, x30, [sp, #-16]!
    ADR x9, _book_open
    ldrb w12, [x9, w0, uxtw]
    bl where
    and w1, w2, w12
    cmp w12, #0
    ccmp w2, #0, #0, ne
    mov w0, #77
    csel w0, w0, wzr, eq
    ldp x29, x30, [sp], #16
    ret
; button_at(w0 book, w1 side) -> w0, w1 corner of the green button; w2, w3 the menu's corner
button_at:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    bl shift
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    sub w2, w10, #176
    add w2, w0, w2, asr #1
    sub w3, w11, #166
    asr w3, w3, #1
    asr w11, w11, #1
    ldp w9, w10, [sp, #16]
    add w0, w2, #20
    sub w1, w11, #49
    cbnz w9, 1f
    add w0, w2, #5
    cmp w10, #3
    b.eq 1f
    add w0, w2, #104
    sub w1, w11, #22
1:  ldp x29, x30, [sp], #32
    ret
; slot_button(w0 n) -> w0, w1 corner of the n-th recipe button of the page
slot_button:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    bl where
    ldr w9, [sp, #16]
    mov w10, #5
    udiv w11, w9, w10
    msub w12, w11, w10, w9
    mov w10, #25
    madd w0, w12, w10, w0
    madd w1, w11, w10, w1
    add w0, w0, #11
    add w1, w1, #31
    ldp x29, x30, [sp], #32
    ret
; over_button(w0 n) -> w0, w1 corner of the n-th recipe of the choice. Leaf
over_button:
    LDV w9, ov_n
    mov w10, #4
    cmp w9, #16
    cinc w10, w10, hi
    udiv w11, w0, w10
    msub w12, w11, w10, w0
    mov w10, #25
    LDV w0, ov_x
    LDV w1, ov_y
    madd w0, w12, w10, w0
    madd w1, w11, w10, w1
    add w0, w0, #4
    add w1, w1, #5
    ret
; swap() -> w0 how often the pictures have changed. Leaf
swap:
    LDV s0, bk_time
    fmov s1, #30.0
    fdiv s0, s0, s1
    fcvtzu w0, s0
    ret
; pages() -> w0. Leaf
pages:
    LDV w0, vw_nbt
    add w0, w0, #PAGE-1
    mov w9, #PAGE
    udiv w0, w0, w9
    ret
; bt(w0 button) -> x0 its u16 items, w1 how many. Leaf
bt:
    ADR x9, vw_bt
    add x9, x9, w0, uxtw #2
    ldp w10, w11, [x9]
    ADR x0, vw_items
    add x0, x0, w10, uxtw #1
    sub w1, w11, w10
    ret
; craftable(w0 entry) -> w0 1: fits the grid and vw_sb has what it takes
craftable:
    ENTER
    mov w19, w0
    bl book_now
    mov w0, w19
    bl fits
    cbz w0, 9f
    ENT x9, w19
    ldr w1, [x9, #EB_RECIPE]
    ADR x0, vw_sb
    bl _recipe_can_craft
    cmp w0, #0
    cset w0, ne
9:  LEAVE
; stock(): counts the inventory and the menu's own slots. updateStackedContents
stock:
    ENTER
    ADR x20, vw_sb
    mov x0, x20
    mov w1, #0
    mov x2, #SB_BYTES
    bl _memset
    bl book_now
    tbnz w0, #31, 9f
    mov w21, w0
    mov w22, w1
    mov x19, x2
    UI x1, UI_INV
    cbz x1, 9f
    mov x0, x20
    mov w2, #36
    mov w3, #0
    bl _recipe_stock_add
    cbnz w21, 1f
    mov x0, x20
    add x1, x19, #MN_CRAFT+SK_SIZE
    mul w2, w22, w22
    mov w3, #0
    bl _recipe_stock_add
    b 9f
1:  mov w23, #0
2:  add x9, x19, w23, uxtw #4
    ldr x1, [x9, #MN_SLOTS+MS_STACK]
    add w23, w23, #1
    cbz x1, 3f
    mov x0, x20
    mov w2, #1
    mov w3, #1
    bl _recipe_stock_add
3:  cmp w23, #3
    b.lo 2b
9:  LEAVE

; tab_now() -> w0 category of the selected tab or NOCAT, w1 its place. Leaf
tab_now:
    LDV w10, bk_tab
    subs w10, w10, #1
    mov w9, #NOCAT
    csel w10, w9, w10, lo
    ADR x9, vw_tabs
    LDV w11, vw_ntab
    mov w1, #0
1:  cmp w1, w11
    b.hs 2f
    ldrb w0, [x9, w1, uxtw]
    cmp w0, w10
    b.eq 3f
    add w1, w1, #1
    b 1b
2:  mov w0, #NOCAT
    mov w1, #0
3:  ret

; MIX x: one more word of the key in x22
.macro MIX r
    eor x22, x22, \r
    mul x22, x22, x23
.endm
; view(): tabs and buttons, when anything they depend on has changed. refresh_book_view
view:
    ENTER
    bl book_now
    tbnz w0, #31, 9f
    mov w19, w0
    mov w20, w1
    mov x21, x2
    bl sync
    bl order
    MOV64 x22, 0xcbf29ce484222325
    MOV64 x23, 0x100000001b3
    UI x9, UI_INV
    cbz x9, 9f
    mov w10, #36
1:  ldp x11, x12, [x9], #SK_SIZE
    MIX x11
    MIX x12
    subs w10, w10, #1
    b.ne 1b
    mov w10, #10                    ; the grid's stacks, or a furnace's three
    mov w13, #3
    cmp w19, #0
    csel w10, w10, w13, eq
    add x9, x21, #MN_CRAFT
    add x13, x21, #MN_SLOTS
2:  mov x14, x9
    cbz w19, 21f
    ldr x14, [x13, #MS_STACK]
21: mov x11, #0
    cbz x14, 22f
    ldr x11, [x14]
22: MIX x11
    add x9, x9, #SK_SIZE
    add x13, x13, #MS_SIZE
    subs w10, w10, #1
    b.ne 2b
    add w9, w19, w20, lsl #8
    MIX x9
    LDV w9, kn_ver
    MIX x9
    LDV w9, bk_tab
    MIX x9
    ADR x9, _book_filter
    ldrb w9, [x9, w19, uxtw]
    MIX x9
    ADR x9, bk_text
3:  ldrb w10, [x9], #1
    MIX x10
    cbnz w10, 3b
    LDV x9, vw_key
    cmp x9, x22
    b.eq 9f
    STV x22, vw_key
    mov w0, w19
    mov w1, w20
    bl build
    bl pages
    LDV w9, bk_page
    cmp w0, #1
    csinc w0, w0, wzr, hi
    cmp w9, w0
    csel w9, w9, wzr, lo
    STV w9, bk_page
    mov w0, w19
    mov w1, w20
    bl news
9:  LEAVE

; build(w0 book, w1 side): ClientBook::collections, then build_view
build:
    ENTER 32
    mov w19, w0
    mov w20, w1
    bl stock
    ADR x28, tabs
    add x28, x28, w19, uxtw #3
    mov w26, #0                     ; the book's categories
    mov w9, #0
1:  ldrb w10, [x28, x9]
    cmp w10, #NOCAT
    b.eq 2f
    mov w11, #1
    lsl w11, w11, w10
    orr w26, w26, w11
    add w9, w9, #1
    b 1b
2:  mov w24, #0                     ; the known entries into collections
    mov w23, #0
    LDV w27, or_n
3:  cmp w24, w27
    b.hs 4f
    ADR x9, or_list
    ldrh w21, [x9, w24, uxtw #1]
    add w24, w24, #1
    ENT x25, w21
    ldrb w22, [x25, #EB_CAT]
    cmp w22, #NOCAT
    b.eq 3b
    lsr w9, w26, w22
    tbz w9, #0, 3b
    ADR x9, co_next
    strh wzr, [x9, w21, uxtw #1]
    ldr w10, [x25, #EB_GROUP]
    ADR x11, co_group
    ADR x12, co_cat
    ADR x14, co_tail
    cbz w10, 32f
    mov w13, #0
31: cmp w13, w23
    b.hs 32f
    ldr w15, [x11, w13, uxtw #2]
    ldrb w16, [x12, w13, uxtw]
    cmp w15, w10
    ccmp w16, w22, #0, eq
    b.eq 33f
    add w13, w13, #1
    b 31b
33: ldrh w15, [x14, w13, uxtw #1]
    strh w21, [x14, w13, uxtw #1]
    add w16, w21, #1
    strh w16, [x9, w15, uxtw #1]
    b 3b
32: str w10, [x11, w23, uxtw #2]
    strb w22, [x12, w23, uxtw]
    strh w21, [x14, w23, uxtw #1]
    ADR x14, co_head
    strh w21, [x14, w23, uxtw #1]
    add w23, w23, #1
    b 3b
4:  STV w23, co_n
    ADR x25, vw_tabs                ; the search, and every tab with something for this grid
    mov w9, #NOCAT
    strb w9, [x25]
    mov w24, #1
    mov w21, #0
5:  ldrb w22, [x28, w21, uxtw]
    cmp w22, #NOCAT
    b.eq 6f
    add w21, w21, #1
    mov w23, #0
51: cmp w23, w27
    b.hs 5b
    ADR x9, or_list
    ldrh w0, [x9, w23, uxtw #1]
    add w23, w23, #1
    ENT x9, w0
    ldrb w9, [x9, #EB_CAT]
    cmp w9, w22
    b.ne 51b
    mov w1, w20
    bl fits
    cbz w0, 51b
    strb w22, [x25, w24, uxtw]
    add w24, w24, #1
    b 5b
6:  STV w24, vw_ntab
    bl tab_now
    str w0, [sp]
    ADR x9, _book_filter
    ldrb w9, [x9, w19, uxtw]
    str w9, [sp, #4]
    mov w24, #0                     ; buttons
    mov w25, #0                     ; their recipes
    mov w21, #0
7:  ldrb w22, [x28, w21, uxtw]
    cmp w22, #NOCAT
    b.eq 8f
    add w21, w21, #1
    ldr w9, [sp]
    cmp w9, #NOCAT
    ccmp w9, w22, #4, ne
    b.ne 7b
    mov w23, #0
71: LDV w9, co_n
    cmp w23, w9
    b.hs 7b
    mov w26, w23
    add w23, w23, #1
    ADR x9, co_cat
    ldrb w9, [x9, w26, uxtw]
    cmp w9, w22
    b.ne 71b
    ADR x9, vw_bt
    str w25, [x9, w24, uxtw #2]
    mov w27, w25
    ADR x9, co_head
    ldrh w26, [x9, w26, uxtw #1]
    str w26, [sp, #8]
72: mov w0, w26                     ; those that fit
    mov w1, w20
    bl fits
    cbz w0, 73f
    mov w0, w26
    bl craftable
    ldr w9, [sp, #4]
    tst w9, w9
    ccmp w0, #0, #0, ne             ; only what can be made: leave out the others
    b.ne 721f
    cbnz w9, 73f
721: orr w9, w26, w0, lsl #15
    ADR x10, vw_items
    strh w9, [x10, w27, uxtw #1]
    add w27, w27, #1
73: ADR x9, co_next
    ldrh w26, [x9, w26, uxtw #1]
    subs w26, w26, #1
    b.hs 72b
    cmp w27, w25
    b.eq 71b
    ADR x9, bk_text
    ldrb w9, [x9]
    cbz w9, 74f
    ldr w0, [sp, #8]
    bl matches
    cbz w0, 71b
74: mov w25, w27
    add w24, w24, #1
    b 71b
8:  STV w24, vw_nbt
    ADR x9, vw_bt
    str w25, [x9, w24, uxtw #2]
    LEAVE

; matches(w0 first entry of a collection) -> 1 when the search finds it. Book::collection_matches
matches:
    ENTER 416
    mov w19, w0
    ADR x20, bk_text
    mov x0, x20
    mov w1, #':'
    bl _strchr
    mov x21, x0
    cbnz x0, 3f
1:  ENT x0, w19
    add x0, x0, #EB_RES
    mov x1, x20
    bl _ui_item_has
    cbnz w0, 8f
    bl 6f
    b.hs 1b
9:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE
3:  mov x0, sp                      ; namespace:path
    mov x1, x20
    sub x2, x21, x20
    bl trim
    mov x22, x0
    add x0, sp, #208
    add x1, x21, #1
    mov x2, #207
    bl trim
    mov x23, x0
    mov w24, #0                     ; 1 namespace found, 2 path found
4:  ENT x25, w19
    ldr w0, [x25, #EB_RES+SK_ITEM]
    bl item_id
    mov x26, x0
    mov w1, #':'
    bl _strchr
    cbz x0, 5f
    mov x27, x0
    mov x0, x26                     ; the namespace ends at the colon
    mov x1, x22
    bl _strcasestr
    cbz x0, 41f
    sub x9, x27, x0
    mov x28, x9
    mov x0, x22
    bl _strlen
    cmp x0, x28
    b.gt 41f
    orr w24, w24, #1
41: add x0, x27, #1
    mov x1, x23
    bl _strcasestr
    cbnz x0, 42f
    add x0, x25, #EB_RES
    mov x1, x23
    bl _ui_item_has
    cbz w0, 5f
42: orr w24, w24, #2
5:  bl 6f
    b.hs 4b
    cmp w24, #3
    b.eq 8b
    b 9b
6:  ADR x9, co_next                 ; the next one of the collection; flags lo = none
    ldrh w19, [x9, w19, uxtw #1]
    subs w19, w19, #1
    ret
; trim(out, text, x2 most bytes) -> out without spaces around the text
trim:
    mov x9, x0
1:  cbz x2, 3f
    ldrb w10, [x1]
    cmp w10, #' '
    b.ne 2f
    add x1, x1, #1
    sub x2, x2, #1
    b 1b
2:  cbz x2, 3f
    ldrb w10, [x1], #1
    cbz w10, 3f
    strb w10, [x9], #1
    sub x2, x2, #1
    b 2b
3:  cmp x9, x0
    b.ls 4f
    ldrb w10, [x9, #-1]
    cmp w10, #' '
    b.ne 4f
    sub x9, x9, #1
    b 3b
4:  strb wzr, [x9]
    ret
; item_id(w0 item) -> cstr
item_id:
    ENTER
    mov w19, w0
    mov w0, #SEC_ITEMS
    mov x1, #0
    bl _pack_sec
    mov w9, #IT_SIZE
    umaddl x0, w19, w9, x0
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    LEAVE

; news(w0 book, w1 side): tabs with new recipes squeeze, and so do their buttons on this page, once.
; start_new_recipe_animations
news:
    ENTER
    mov w19, w0
    mov w20, w1
    ADR x28, _book_known
    LDV w10, bk_nrec
    mov w9, #0
1:  cmp w9, w10
    b.hs 9f
    ldrb w11, [x28, w9, uxtw]
    add w9, w9, #1
    tbz w11, #1, 1b
    MOV32 w27, 0x41700000           ; 15.0
    mov w21, #1
2:  LDV w9, vw_ntab
    cmp w21, w9
    b.hs 5f
    ADR x9, vw_tabs
    ldrb w22, [x9, w21, uxtw]
    mov w23, #0
    mov w26, #0
3:  LDV w9, or_n
    cmp w23, w9
    b.hs 4f
    ADR x9, or_list
    ldrh w24, [x9, w23, uxtw #1]
    add w23, w23, #1
    ENT x25, w24
    ldrb w9, [x25, #EB_CAT]
    cmp w9, w22
    b.ne 3b
    ldr w9, [x25, #EB_RECIPE]
    ldrb w9, [x28, w9, uxtw]
    tbz w9, #1, 3b
    mov w0, w24
    mov w1, w20
    bl fits
    cbz w0, 3b
    ADR x9, _book_filter
    ldrb w9, [x9, w19, uxtw]
    cbz w9, 31f
    mov w0, w24
    bl craftable
    cbz w0, 3b
31: mov w26, w27
4:  ADR x9, an_tab
    str w26, [x9, w21, uxtw #2]
    add w21, w21, #1
    b 2b
5:  LDV w22, bk_page
    STV w22, an_page
    mov w9, #PAGE
    mul w22, w22, w9
    mov w21, #0
6:  LDV w9, vw_nbt
    add w0, w22, w21
    mov w26, #0
    cmp w0, w9
    b.hs 8f
    bl bt
7:  cbz w1, 8f
    sub w1, w1, #1
    ldrh w9, [x0], #2
    and w9, w9, #CRAFT-1
    ENT x10, w9
    ldr w9, [x10, #EB_RECIPE]
    ldrb w10, [x28, w9, uxtw]
    tbz w10, #1, 7b
    and w10, w10, #~2
    strb w10, [x28, w9, uxtw]
    mov w26, w27
    b 7b
8:  ADR x9, an_bt
    str w26, [x9, w21, uxtw #2]
    add w21, w21, #1
    cmp w21, #PAGE
    b.lo 6b
9:  LEAVE

; shut(): what a new screen starts with. RecipeUi::reset_screen
shut:
    stp x29, x30, [sp, #-16]!
    STV wzr, bk_tab
    STV wzr, bk_page
    STV wzr, ov_n
    STV wzr, gh_n
    STV wzr, pl_last
    STV wzr, pl_click
    STV xzr, vw_key
    STV wzr, vw_ntab
    STV wzr, vw_nbt
    ADR x9, an_tab
    stp xzr, xzr, [x9]
    str wzr, [x9, #16]
    ADR x0, an_bt
    mov w1, #0
    mov x2, #PAGE*4
    bl _memset
    ADR x0, bk_te
    CSTR x1, ""
    bl _textedit_set
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- what screens.s asks

asked:
    cmp w0, #BO_LAST
    b.hi 1f
    ADR x9, asks
    ldrsw x10, [x9, w0, uxtw #2]
    add x9, x9, x10
    br x9
1:  mov w0, #0
    ret
.p2align 2
asks:
.irp f, shut, a_shift, a_back, a_over, a_tip, a_down, a_area, a_key, a_esc, a_field, a_edited, a_crafted, a_ghost
    .long \f-asks
.endr

a_shift:
    stp x29, x30, [sp, #-16]!
    bl book_now
    mov w1, #0
    tbnz w0, #31, 1f
    bl shift
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret
a_field:
    ENTER
    bl open_now
    b.eq 9f
    ADR x19, bk_te
    CSTR x0, "gui.recipebook.search_hint"
    bl _gui_tr
    mov x2, x0
    ADR x0, bk_hint
    mov x1, #128
    str x2, [sp, #-16]!
    CSTR x2, "\302\2477\302\247o%s"
    bl _snprintf
    add sp, sp, #16
    ADR x9, bk_hint
    str x9, [x19, #TE_HINT]
    bl where
    add w1, w1, #13
    mov w2, w1
    add w1, w0, #25
    mov x0, x19
    LEAVE
9:  mov x0, #0
    LEAVE
VAR bk_hint, 128, 3
a_edited:
    mov w0, #0
    ret
a_crafted:
    mov w0, #0
    LDV w9, kn_remote               ; a server says itself what is learned
    cbnz w9, 1f
    mov w0, w1
    b _book_learn
1:  ret
; a_area() -> 1 when the mouse is on the open book or its selected tab. AbstractRecipeBookScreen
; .hasClickedOutside, RecipeBookComponent.hasClickedOutside
a_area:
    ENTER
    bl open_now
    b.eq 9f
    bl where
    mov w19, w0
    mov w20, w1
    mov w2, #WIDTH
    mov w3, #HEIGHT
    bl _gui_hover
    cbnz w0, 8f
    bl tab_now
    mov w9, #27
    madd w1, w1, w9, w20
    add w1, w1, #3
    sub w0, w19, #30
    mov w2, #35
    mov w3, #27
    bl _gui_hover
8:  LEAVE
9:  mov w0, #0
    LEAVE
; a_key(-, w1 1 the chat key, 2 the repeat key, w2 MOD_*) -> BR_*
a_key:
    ENTER
    mov w19, w1
    mov w20, w2
    bl open_now
    b.eq 9f
    mov w0, #BR_USED|BR_FOCUS
    cmp w19, #1
    b.eq 8f
    UI w9, UI_FLAGS
    tbnz w9, #2, 9f
    LDV w19, pl_click
    cbz w19, 9f
    bl view
    bl clack
    sub w0, w19, #1
    and w1, w20, #MOD_SHIFT
    bl try
8:  LEAVE
9:  mov w0, #0
    LEAVE
; a_esc() -> 1 when Escape closed the choice or a book over the menu
a_esc:
    ENTER
    LDV w9, ov_n
    STV wzr, ov_n
    cbnz w9, 8f
    bl open_now
    b.eq 9f
    bl where
    cbz w2, 9f
    bl close_narrow
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; tell(w0 UA_*, x1, x2, x3) -> x0, 0 without a game
tell:
    UI x9, UI_ACTION
    cbz x9, 1f
    br x9
1:  mov x0, #0
    ret
clack:
    mov w0, #UA_CLICK
    b tell
; told(w0 book): the settings changed
told:
    ADR x9, _book_open
    ldrb w2, [x9, w0, uxtw]
    ADR x9, _book_filter
    ldrb w3, [x9, w0, uxtw]
    mov w1, w0
    mov w0, #UA_BOOK
    b tell
; close_narrow(): after placing, a book over the menu closes
close_narrow:
    ENTER
    bl where
    cbz w2, 9f
    STV wzr, ov_n
    bl book_now
    tbnz w0, #31, 9f
    ADR x9, _book_open
    strb wzr, [x9, w0, uxtw]
    bl told
9:  LEAVE

; a_down(-, w1 button, w2 slot under the mouse or -1, w3 MOD_*) -> BR_*. recipe_book_click
a_down:
    ENTER
    mov w19, w1
    mov w20, w2
    and w21, w3, #MOD_SHIFT
    bl book_now
    tbnz w0, #31, 99f
    mov w22, w0
    mov w23, w1
    cmp w19, #1
    b.hi 99f
    mov w9, #3                      ; a click on the grid ends the faded recipe
    madd w10, w23, w23, wzr
    add w10, w10, #1
    cmp w22, #0
    csel w9, w9, w10, ne
    cmp w20, w9
    b.hs 1f
    STV wzr, pl_last
    STV wzr, gh_n
1:  mov w0, w22
    mov w1, w23
    bl button_at
    mov w2, #20
    mov w3, #18
    bl _gui_hover
    cbz w0, 2f
    ADR x9, _book_open
    ldrb w10, [x9, w22, uxtw]
    eor w10, w10, #1
    strb w10, [x9, w22, uxtw]
    cbnz w10, 11f
    STV wzr, ov_n
11: mov w0, w22
    bl told
    bl clack
    mov w0, #BR_USED
    LEAVE
2:  ADR x9, _book_open
    ldrb w9, [x9, w22, uxtw]
    cbz w9, 99f
    bl where
    mov w24, w0
    mov w25, w1
    mov w26, w2
    UI w9, UI_FLAGS
    tbnz w9, #2, 98f
    bl view
    LDV w27, ov_n                   ; the choice takes every click
    cbz w27, 4f
    mov w28, #0
3:  cbnz w19, 32f
    mov w0, w28
    bl over_button
    mov w2, #24
    mov w3, #24
    bl _gui_hover
    cbnz w0, 31f
    add w28, w28, #1
    cmp w28, w27
    b.lo 3b
32: STV wzr, ov_n
    b 97f
31: STV wzr, ov_n
    ADR x9, ov_list
    ldrh w0, [x9, w28, uxtw #1]
    b 60f
4:  bl pages
    mov w27, w0
    LDV w28, bk_page
    add w9, w28, #1
    cmp w9, w27
    b.hs 41f
    add w0, w24, #93
    bl arrow
    cbz w0, 41f
    add w28, w28, #1
    b 42f
41: cbz w28, 5f
    cmp w27, #1
    b.ls 5f
    add w0, w24, #38
    bl arrow
    cbz w0, 5f
    sub w28, w28, #1
42: STV w28, bk_page
    bl clack
    b 97f
5:  mov w9, #PAGE
    mul w27, w28, w9
    mov w28, #0
51: LDV w9, vw_nbt
    add w10, w27, w28
    cmp w10, w9
    b.hs 7f
    mov w0, w28
    bl slot_button
    mov w2, #25
    mov w3, #25
    bl _gui_hover
    cbnz w0, 6f
    add w28, w28, #1
    cmp w28, #PAGE
    b.lo 51b
    b 7f
6:  add w0, w27, w28
    bl bt
    cbz w19, 61f
    cmp w1, #1                      ; right: all recipes of this button
    b.ls 97f
    add w0, w27, w28
    mov w1, w28
    bl choose
    b 97f
61: mov x20, x0
    mov w23, w1
    bl swap
    udiv w9, w0, w23
    msub w9, w9, w23, w0
    ldrh w0, [x20, w9, uxtw #1]
60: and w20, w0, #CRAFT-1
    mov w0, w20
    mov w1, w21
    bl try
    cbz w0, 99f
    add w9, w20, #1
    STV w9, pl_click
    bl close_narrow
    b 97f
7:  add w0, w24, #8                 ; the magnifier and the field
    add w1, w25, #13
    mov w2, #17
    mov w3, #14
    bl _gui_hover
    cbnz w0, 71f
    add w0, w24, #25
    add w1, w25, #13
    mov w2, #81
    mov w3, #14
    bl _gui_hover
    cbz w0, 72f
    cbnz w19, 71f
    mov w0, #BR_FIELD
    LEAVE
71: mov w0, #BR_USED|BR_FOCUS
    LEAVE
72: add w0, w24, #110
    add w1, w25, #12
    mov w2, #26
    mov w3, #16
    bl _gui_hover
    cbz w0, 8f
    ADR x9, _book_filter
    ldrb w10, [x9, w22, uxtw]
    eor w10, w10, #1
    strb w10, [x9, w22, uxtw]
    mov w0, w22
    bl told
    STV wzr, bk_page
    b 83f
8:  mov w28, #0
81: LDV w9, vw_ntab
    cmp w28, w9
    b.hs 98f
    sub w0, w24, #30
    mov w9, #27
    madd w1, w28, w9, w25
    add w1, w1, #3
    mov w2, #35
    mov w3, #27
    bl _gui_hover
    cbnz w0, 82f
    add w28, w28, #1
    b 81b
82: bl tab_now
    cmp w1, w28
    b.eq 83f
    ADR x9, vw_tabs
    ldrb w9, [x9, w28, uxtw]
    add w9, w9, #1
    cmp w9, #NOCAT
    csel w9, w9, wzr, ls
    STV w9, bk_tab
    STV wzr, bk_page
83: bl clack
    mov w0, #BR_USED|BR_BLUR
    LEAVE
97: mov w0, #BR_USED
    LEAVE
98: orr w0, w26, #BR_BLUR           ; over the menu it takes the rest too
    LEAVE
99: mov w0, #0
    LEAVE
; arrow(w0 x) -> w0 1 when the mouse is on the page arrow there. w25: the book's y
arrow:
    add w1, w25, #137
    mov w2, #12
    mov w3, #17
    b _gui_hover

; choose(w0 button, w1 its place on the page): opens the choice of its recipes, possible ones first.
; recipe_book_screen.rs overlay_origin
choose:
    ENTER
    mov w19, w1
    bl bt
    mov x20, x0
    mov w9, #MAX_OVER
    cmp w1, w9
    csel w21, w1, w9, ls
    ADR x22, ov_list
    mov w23, #1                     ; first the possible ones
    mov w10, #0
1:  mov w9, #0
2:  ldrh w11, [x20, w9, uxtw #1]
    cmp w23, w11, lsr #15
    b.ne 3f
    strh w11, [x22, w10, uxtw #1]
    add w10, w10, #1
3:  add w9, w9, #1
    cmp w9, w21
    b.lo 2b
    subs w23, w23, #1
    b.hs 1b
    STV w21, ov_n
    mov w0, w19
    bl slot_button
    mov w23, w0
    mov w24, w1
    bl where
    mov w9, #4
    cmp w21, #16
    cinc w9, w9, hi
    add w10, w21, w9
    sub w10, w10, #1
    udiv w10, w10, w9               ; rows
    cmp w21, w9
    csel w9, w21, w9, lo
    mov w12, #25
    madd w13, w9, w12, w23          ; too far right
    add w14, w0, #73+50
    subs w13, w13, w14
    b.le 4f
    udiv w13, w13, w12
    msub w23, w13, w12, w23
4:  madd w13, w10, w12, w24         ; too low
    add w14, w1, #13+83+50
    subs w13, w13, w14
    b.le 5f
    add w13, w13, #24
    udiv w13, w13, w12
    msub w24, w13, w12, w24
5:  add w14, w1, #13+83             ; too high
    sub w14, w14, #100
    subs w13, w14, w24
    b.le 6f
    udiv w13, w13, w12
    madd w24, w13, w12, w24
6:  STV w23, ov_x
    STV w24, ov_y
    LEAVE

; try(w0 entry, w1 1 = as many as possible) -> 1, or 0 when it is refused: it cannot be made and is the one
; placed last. try_place
try:
    ENTER
    mov w19, w0
    mov w20, w1
    bl stock
    mov w0, w19
    bl craftable
    add w9, w19, #1
    LDV w10, pl_last
    cbnz w0, 1f
    cmp w9, w10
    b.eq 9f
1:  STV w9, pl_last
    STV wzr, gh_n
    mov w0, w19
    mov w1, w20
    bl place
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; place(w0 entry, w1 max): a server does it, or menu/place.rs here
.set PL_N, 320
.set PL_WAS, 336
place:
    ENTER 368
    mov w19, w0
    mov w20, w1
    ADR x9, kn_id
    ldrh w1, [x9, w19, uxtw #1]
    mov w2, w20
    mov w0, #UA_RECIPE
    bl tell
    cbnz x0, 9f
    bl book_now
    tbnz w0, #31, 9f
    mov w22, w0
    mov w23, w1
    mov x21, x2
    mov x0, sp
    mov w1, #0
    mov x2, #368
    bl _memset
    add x24, x21, #MN_CRAFT+SK_SIZE
    cbz w22, 1f
    ldr x24, [x21, #MN_SLOTS+MS_STACK]
    cbz x24, 9f
1:  add x0, sp, #PL_WAS
    mov x1, x24
    bl _item_copy
    UI x0, UI_INV
    cbz x0, 9f
    UI w9, UI_FLAGS
    and w9, w9, #UF_CREATIVE
    orr w5, w20, w9
    mov x1, x24
    mov w2, w23
    mov w3, w23
    ENT x9, w19
    ldr w4, [x9, #EB_RECIPE]
    mov x6, sp
    add x7, sp, #PL_N
    bl _recipe_place
    mov w25, w0
    mov w26, #0
2:  ldr w9, [sp, #PL_N]             ; what found no room
    cmp w26, w9
    b.hs 3f
    mov x9, sp
    add x27, x9, x26, lsl #5
    add w26, w26, #1
    ldr x9, [x21, #MP_DROPFN]
    cbz x9, 21f
    mov x0, x27
    ldr x1, [x21, #MP_DROPCTX]
    blr x9
21: mov x0, x27
    bl _item_clear
    b 2b
3:  cbz w25, 5f
    cbnz w22, 4f
    mov x0, x21
    bl _menu_changed
4:  mov x1, #0
    cbz w22, 41f
    ldr x1, [x21, #MN_BE]
41: add x2, sp, #PL_WAS
    mov w0, #UA_PLACED
    bl tell
    cmp w25, #2
    b.ne 5f
    mov w0, w19
    bl fade
5:  add x0, sp, #PL_WAS
    bl _item_clear
9:  LEAVE

; _book_ghost(): the server did not have the items for the recipe asked for last (packet place_ghost_recipe)
FN _book_ghost
    LDV w0, pl_last
    subs w0, w0, #1
    b.hs fade
    ret
; fade(w0 entry): its ingredients faded into the slots. recipe_book.rs Book::ghost
fade:
    ENTER 32
    mov w19, w0
    STV wzr, gh_n
    bl book_now
    tbnz w0, #31, 9f
    mov w22, w0
    mov w23, w1
    mov x21, x2
    ENT x24, w19
    ADR x25, gh_list
    mov w9, #2
    cmp w22, #0
    csel w9, w9, wzr, ne
    stp w9, wzr, [x25, #GH_SLOT]
    ldp q0, q1, [x24, #EB_RES]
    stp q0, q1, [x25, #GH_SK]
    ldr w9, [x24, #EB_RES+SK_ITEM]
    cmp w9, #0
    cset w26, ne
    cbnz w22, 5f
    ldrb w9, [x24, #EB_KIND]
    ldrb w2, [x24, #EB_W]
    ldrb w3, [x24, #EB_H]
    cmp w9, #EK_SHAPED
    csel w2, w2, w23, eq
    csel w3, w3, w23, eq
    mov w0, w23
    mov w1, w23
    ldrb w4, [x24, #EB_N]
    mov x5, sp
    bl _recipe_cells
    mov w28, w0
    mov w27, #0
1:  cmp w27, w28
    b.hs 8f
    mov w0, w19
    mov w1, w27
    add x2, sp, #16
    bl ingred
    mov x9, sp
    ldrb w9, [x9, w27, uxtw]
    add w1, w9, #1
    add w27, w27, #1
    ldr w2, [sp, #16]
    bl 7f
    b 1b
5:  mov w0, w19
    mov w1, #0
    add x2, sp, #16
    bl ingred
    mov w1, #0
    ldr w2, [sp, #16]
    bl 7f
    ldr x9, [x21, #MN_SLOTS+MS_SIZE+MS_STACK]
    cbz x9, 8f
    ldp w10, w11, [x9]
    cmp w11, #0
    ccmp w10, #0, #4, gt
    b.ne 8f
    ADR x0, fu_list
    mov w1, #1
    LDV w2, fu_n
    bl 7f
8:  STV w26, gh_n
9:  LEAVE
7:  cbz w2, 71f                     ; slot w1 goes through the w2 items x0
    mov w9, #GH_SIZE
    umaddl x9, w26, w9, x25
    stp w1, w2, [x9]
    str x0, [x9, #GH_IDS]
    add w26, w26, #1
71: ret
; faded(x0 GH*) -> x0 const SK* it shows now
faded:
    ENTER
    mov x19, x0
    ldr w20, [x19, #GH_N]
    add x0, x19, #GH_SK
    cbz w20, 9f
    bl swap
    udiv w9, w0, w20
    msub w9, w9, w20, w0
    ldr x10, [x19, #GH_IDS]
    ldr w0, [x10, w9, uxtw #2]
    bl plain
9:  LEAVE
; plain(w0 item) -> x0 one of it
plain:
    stp x29, x30, [sp, #-16]!
    mov w1, w0
    ADR x0, sk_one
    mov w2, #1
    bl _item_set
    ADR x0, sk_one
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- drawing: recipe_book_screen.rs

; spr(cstr, w1 x, w2 y, w3 w, w4 h)
spr:
    ENTER 16
    stp w1, w2, [sp]
    stp w3, w4, [sp, #8]
    bl _gui_tex
    ldp w1, w2, [sp]
    ldp w3, w4, [sp, #8]
    mov w5, #-1
    bl _gui_sprite
    LEAVE
; on(w0 x, w1 y, w2 w, w3 h) -> 1 under the mouse, 0 while a choice is open
on: LDV w9, ov_n
    cbz w9, 1f
    mov w0, #0
    ret
1:  b _gui_hover
; squeeze(s0 ticks left, s1 cx, s2 cy, w0 1 = also sideways): 1 + 0.1 sin(t / 15 pi) about that point.
; Always pushes
squeeze:
    ENTER
    fmov s8, s1
    fmov s9, s2
    fmov s10, s0
    mov w19, w0
    bl _gui_push
    fcmp s10, #0.0
    b.le 9f
    MOV32 w9, 0x3e567750            ; pi / 15
    fmov s1, w9
    fmul s0, s10, s1
    bl _sinf
    MOV32 w9, 0x3dcccccd
    fmov s1, w9
    fmov s2, #1.0
    fmadd s10, s0, s1, s2
    fmov s0, s8
    fmov s1, s9
    bl _gui_move
    fmov s1, s10
    fmov s0, #1.0
    cmp w19, #0
    fcsel s0, s1, s0, ne
    bl _gui_stretch
    fneg s0, s8
    fneg s1, s9
    bl _gui_move
9:  LEAVE

; a_back(-, w1 MOD_*): the green button, the faded recipe, the open book
a_back:
    ENTER
    mov w28, w1
    bl book_now
    tbnz w0, #31, 9f
    mov w19, w0
    mov w20, w1
    mov x21, x2
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    LDV x10, bk_last
    STV x9, bk_last
    subs x9, x9, x10
    csel x9, x9, xzr, hi
    ucvtf s8, x9
    MOV32 w9, 50000000
    ucvtf s1, w9
    fdiv s8, s8, s1
    fmov s1, #10.0                  ; a new screen does not jump
    fminnm s8, s8, s1
    tbnz w28, #1, 1f                ; Control holds the pictures
    LDV s0, bk_time
    fadd s0, s0, s8
    STV s0, bk_time
1:  mov w0, w19
    mov w1, w20
    bl button_at
    mov w22, w0
    mov w23, w1
    mov w24, w2
    mov w25, w3
    mov w2, #20
    mov w3, #18
    bl _gui_hover
    CSTR x9, "gui/sprites/recipe_book/button"
    CSTR x10, "gui/sprites/recipe_book/button_highlighted"
    cmp w0, #0
    csel x0, x9, x10, eq
    mov w1, w22
    mov w2, w23
    mov w3, #20
    mov w4, #18
    bl spr
    LDV w26, gh_n
    mov w27, #0
2:  cmp w27, w26
    b.hs 4f
    ADR x9, gh_list
    mov w10, #GH_SIZE
    umaddl x0, w27, w10, x9
    ldr w9, [x0, #GH_SLOT]
    add x9, x21, w9, uxtw #4
    ldrsh w22, [x9, #MN_SLOTS+MS_X]
    ldrsh w23, [x9, #MN_SLOTS+MS_Y]
    add w22, w22, w24
    add w23, w23, w25
    bl faded
    mov x28, x0
    mov w0, w22
    mov w1, w23
    mov w2, #16
    mov w3, #16
    cbnz w27, 3f                    ; the first is the result, larger except in the inventory
    cmp w20, #2
    b.eq 3f
    sub w0, w22, #4
    sub w1, w23, #4
    mov w2, #24
    mov w3, #24
3:  MOV32 w4, 0x300000ff           ; red: colors are 0xAABBGGRR
    bl _gui_fill
    mov x0, x28
    mov w1, w22
    mov w2, w23
    bl _gui_item
    mov w0, w22
    mov w1, w23
    mov w2, #16
    mov w3, #16
    MOV32 w4, 0x30ffffff
    bl _gui_fill
    cbnz w27, 31f
    mov x0, x28
    mov w1, w22
    mov w2, w23
    fmov s0, wzr
    mov x3, #0
    bl _gui_item_marks
31: add w27, w27, #1
    b 2b
4:  ADR x9, _book_open
    ldrb w9, [x9, w19, uxtw]
    cbz w9, 9f
    bl view
    mov w0, w19
    bl panel
    ADR x9, an_tab
    mov w10, #NTAB
    bl 5f
    ADR x9, an_bt
    mov w10, #PAGE
    bl 5f
9:  LEAVE
5:  ldr s0, [x9]
    fsub s0, s0, s8
    fmov s1, wzr
    fmaxnm s0, s0, s1
    str s0, [x9], #4
    subs w10, w10, #1
    b.ne 5b
    ret

; panel(w0 book)
panel:
    ENTER 64
    mov w19, w0
    bl where
    mov w24, w0
    mov w25, w1
    CSTR x0, "gui/recipe_book"
    bl _gui_tex
    mov w1, w24
    mov w2, w25
    mov w3, #WIDTH
    mov w4, #HEIGHT
    mov w5, #1
    mov w6, #1
    mov w7, #-1
    bl _gui_blit
    bl tab_now
    mov w26, w1
    mov w20, #0                     ; the tabs
1:  LDV w9, vw_ntab
    cmp w20, w9
    b.hs 3f
    sub w21, w24, #30
    mov w9, #27
    madd w22, w20, w9, w25
    add w22, w22, #3
    ADR x9, an_tab
    ldr s0, [x9, w20, uxtw #2]
    scvtf s1, w21
    scvtf s2, w22
    MOV32 w9, 0x418c0000            ; 17.5
    fmov s3, w9
    fadd s1, s1, s3
    fmov s3, #13.5
    fadd s2, s2, s3
    mov w0, #0
    bl squeeze
    CSTR x0, "gui/sprites/recipe_book/tab"
    CSTR x9, "gui/sprites/recipe_book/tab_selected"
    cmp w20, w26
    csel x0, x9, x0, eq
    sub w9, w21, #2
    csel w21, w9, w21, eq
    mov w1, w21
    mov w2, w22
    mov w3, #35
    mov w4, #27
    bl spr
    ADR x9, vw_tabs
    ldrb w9, [x9, w20, uxtw]
    mov w10, #10                    ; the search's come last
    cmp w9, #NOCAT
    csel w9, w10, w9, eq
    ADR x23, icons
    add x23, x23, w9, uxtw #4
    ldr x9, [x23, #8]
    ldr x0, [x23]
    add w1, w21, #9
    cbz x9, 2f
    add w1, w21, #3
    bl 8f
    ldr x0, [x23, #8]
    add w1, w21, #14
2:  bl 8f
    bl _gui_pop
    add w20, w20, #1
    b 1b
3:  mov w0, w19                     ; the filter
    bl filter_on
    cmp w19, #0
    mov w9, #4
    csel w9, w9, wzr, ne
    orr w9, w9, w0
    ADR x10, _book_filter
    ldrb w10, [x10, w19, uxtw]
    orr w9, w9, w10, lsl #1
    ADR x10, fi_names
    ldr x0, [x10, w9, uxtw #3]
    add w1, w24, #110
    add w2, w25, #12
    mov w3, #26
    mov w4, #16
    bl spr
    bl pages
    mov w26, w0
    LDV w27, bk_page
    cmp w26, #1
    b.ls 4f
    CSTR x2, "%d"                   ; page 1/3
    add w9, w27, #1
    mov x0, sp
    mov x1, #12
    str x9, [sp, #-16]!
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #12
    mov x1, #12
    CSTR x2, "%d"
    str x26, [sp, #-16]!
    bl _snprintf
    add sp, sp, #16
    CSTR x0, "gui.recipebook.page"
    bl _gui_tr
    mov x2, x0
    mov x9, sp
    add x10, sp, #12
    stp x9, x10, [sp, #24]
    ADR x0, bk_line
    mov w1, #128
    add x3, sp, #24
    mov w4, #2
    bl _gui_fmt
    ADR x0, bk_line
    bl _text_width
    sub w1, w24, w0, lsr #1
    add w1, w1, #73
    add w2, w25, #141
    ADR x0, bk_line
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
4:  mov w9, #PAGE                   ; the recipes
    mul w23, w27, w9
    mov w20, #0
5:  LDV w9, vw_nbt
    add w0, w23, w20
    cmp w0, w9
    b.hs 6f
    mov w1, w20
    bl recipe
    add w20, w20, #1
    cmp w20, #PAGE
    b.lo 5b
6:  cmp w26, #1                     ; the arrows
    b.ls 9f
    cbz w27, 7f
    add w20, w24, #38
    mov w0, w20
    bl arrow_on
    CSTR x9, "gui/sprites/recipe_book/page_backward"
    CSTR x10, "gui/sprites/recipe_book/page_backward_highlighted"
    bl 85f
7:  add w9, w27, #1
    cmp w9, w26
    b.hs 9f
    add w20, w24, #93
    mov w0, w20
    bl arrow_on
    CSTR x9, "gui/sprites/recipe_book/page_forward"
    CSTR x10, "gui/sprites/recipe_book/page_forward_highlighted"
    bl 85f
9:  LEAVE
85: cmp w0, #0
    csel x0, x9, x10, eq
    mov w1, w20
    add w2, w25, #137
    mov w3, #12
    mov w4, #17
    b spr
8:  stp x29, x30, [sp, #-32]!      ; the item named x0 at w1, 5 below the tab's top
    mov x29, sp
    str w1, [sp, #16]
    bl _item_find
    tbnz w0, #31, 81f
    bl plain
    ldr w1, [sp, #16]
    add w2, w22, #5
    bl _gui_item
81: ldp x29, x30, [sp], #32
    ret
VAR bk_line, 128, 3
; arrow_on(w0 x) -> 1 under the mouse. w25: the book's y
arrow_on:
    add w1, w25, #137
    mov w2, #12
    mov w3, #17
    b on
; filter_on() -> 1 when the mouse is on the filter
filter_on:
    stp x29, x30, [sp, #-16]!
    bl where
    add w0, w0, #110
    add w1, w1, #12
    mov w2, #26
    mov w3, #16
    bl on
    ldp x29, x30, [sp], #16
    ret

; shown(w0 button) -> x0 const SK* it shows now, w1 1 when it has several recipes, w2 1 when they all make
; the same, w3 1 when one is possible. RecipeButton.getDisplayStack
shown:
    ENTER
    bl bt
    mov x19, x0
    mov w20, w1
    bl swap
    udiv w9, w0, w20
    msub w9, w9, w20, w0
    ldrh w9, [x19, w9, uxtw #1]
    and w9, w9, #CRAFT-1
    ENT x21, w9
    add x21, x21, #EB_RES
    mov w22, #0
    mov w23, #1
    mov w24, #0
1:  ldrh w9, [x19, w22, uxtw #1]
    orr w24, w24, w9, lsr #15
    and w9, w9, #CRAFT-1
    ENT x0, w9
    add x0, x0, #EB_RES
    mov x1, x21
    bl _item_same
    and w23, w23, w0
    add w22, w22, #1
    cmp w22, w20
    b.lo 1b
    mov x0, x21
    cmp w20, #1
    cset w1, hi
    mov w2, w23
    mov w3, w24
    LEAVE

; recipe(w0 button, w1 place on the page)
recipe:
    ENTER
    mov w19, w0
    mov w20, w1
    bl shown
    mov x21, x0
    mov w22, w1
    mov w23, w2
    orr w24, w3, w1, lsl #1
    mov w0, w20
    bl slot_button
    mov w25, w0
    mov w26, w1
    LDV w9, bk_page
    LDV w10, an_page
    ADR x11, an_bt
    ldr s0, [x11, w20, uxtw #2]
    fmov s1, wzr
    cmp w9, w10
    fcsel s0, s0, s1, eq
    add w9, w25, #8
    add w10, w26, #12
    scvtf s1, w9
    scvtf s2, w10
    mov w0, #1
    bl squeeze
    ADR x9, sl_names
    ldr x0, [x9, w24, uxtw #3]
    bl 8f
    mov w0, w25
    mov w1, w26
    mov w2, #25
    mov w3, #25
    bl on
    mov w27, w0
    cbz w27, 1f
    CSTR x0, "gui/sprites/recipe_book/slot_highlight_back"
    bl 8f
1:  mov w28, #4
    tst w22, w23
    b.eq 2f
    mov x0, x21
    add w1, w25, #5
    add w2, w26, #5
    bl _gui_item
    mov w28, #3
2:  mov x0, x21
    add w1, w25, w28
    add w2, w26, w28
    bl _gui_item
    cbz w27, 3f
    CSTR x0, "gui/sprites/recipe_book/slot_highlight_front"
    bl 8f
3:  bl _gui_pop
    LEAVE
8:  mov w1, w25
    mov w2, w26
    mov w3, #25
    mov w4, #25
    b spr

; a_over(): the choice of one button's recipes. OverlayRecipeComponent.extractRenderState
a_over:
    ENTER 32
    bl open_now
    b.eq 9f
    mov w19, w0
    LDV w20, ov_n
    cbz w20, 9f
    mov w9, #4
    cmp w20, #16
    cinc w9, w9, hi
    add w10, w20, w9
    sub w10, w10, #1
    udiv w10, w10, w9
    cmp w20, w9
    csel w9, w20, w9, lo
    mov w11, #25
    mov w12, #8
    madd w3, w9, w11, w12
    madd w4, w10, w11, w12
    LDV w1, ov_x
    LDV w2, ov_y
    CSTR x0, "gui/sprites/recipe_book/overlay_recipe"
    bl spr
    mov w21, #0
1:  mov w0, w21
    bl over_button
    mov w22, w0
    mov w23, w1
    mov w2, #24
    mov w3, #24
    bl _gui_hover
    ADR x9, ov_list
    ldrh w24, [x9, w21, uxtw #1]
    cmp w19, #0
    mov w9, #4
    csel w9, w9, wzr, ne
    orr w9, w9, w0
    eor w10, w24, #CRAFT
    lsr w10, w10, #15
    orr w9, w9, w10, lsl #1
    and w24, w24, #CRAFT-1
    ADR x10, ov_names
    ldr x0, [x10, w9, uxtw #3]
    mov w1, w22
    mov w2, w23
    mov w3, #24
    mov w4, #24
    bl spr
    ENT x25, w24
    mov x9, #0x0100
    movk x9, #0x0302, lsl #16
    movk x9, #0x0504, lsl #32
    movk x9, #0x0706, lsl #48
    mov w10, #8
    str x9, [sp]
    strb w10, [sp, #8]
    ldrb w26, [x25, #EB_N]
    ldrb w9, [x25, #EB_KIND]
    cmp w9, #EK_SHAPELESS
    b.eq 3f
    b.lo 2f
    mov w9, #4                      ; a furnace's in the middle
    strb w9, [sp]
    b 3f
2:  mov w0, #3
    mov w1, #3
    ldrb w2, [x25, #EB_W]
    ldrb w3, [x25, #EB_H]
    mov w4, w26
    mov x5, sp
    bl _recipe_cells
    mov w26, w0
3:  mov w27, #0
4:  cmp w27, w26
    b.hs 5f
    mov w0, w24
    mov w1, w27
    add x2, sp, #16
    bl ingred
    ldr w9, [sp, #16]
    mov x10, sp
    ldrb w28, [x10, w27, uxtw]
    add w27, w27, #1
    cbz w9, 4b
    str x0, [sp, #24]
    bl swap
    ldr w9, [sp, #16]
    ldr x10, [sp, #24]
    udiv w11, w0, w9
    msub w11, w11, w9, w0
    ldr w0, [x10, w11, uxtw #2]
    bl plain
    bl _gui_push
    mov w9, #3
    udiv w10, w28, w9
    msub w11, w10, w9, w28
    mov w9, #7
    madd w11, w11, w9, w22
    madd w10, w10, w9, w23
    add w11, w11, #5
    add w10, w10, #5
    scvtf s0, w11
    scvtf s1, w10
    bl _gui_move
    fmov s0, #0.375
    fmov s1, #0.375
    bl _gui_stretch
    ADR x0, sk_one
    mov w1, #-8
    mov w2, #-8
    bl _gui_item
    bl _gui_pop
    b 4b
5:  add w21, w21, #1
    cmp w21, w20
    b.lo 1b
9:  LEAVE

; a_tip(): the tooltip of the button, filter or arrow under the mouse
a_tip:
    ENTER
    bl open_now
    b.eq 9f
    mov w19, w0
    LDV w9, ov_n
    cbnz w9, 9f
    bl where
    mov w24, w0
    mov w25, w1
    bl filter_on
    cbz w0, 1f
    CSTR x0, "gui.recipebook.toggleRecipes.all"
    ADR x9, _book_filter
    ldrb w9, [x9, w19, uxtw]
    cbz w9, 8f
    ADR x9, toggles
    ldr x0, [x9, w19, uxtw #3]
    b 8f
1:  LDV w20, bk_page
    mov w9, #PAGE
    mul w21, w20, w9
    mov w22, #0
2:  LDV w9, vw_nbt
    add w10, w21, w22
    cmp w10, w9
    b.hs 3f
    mov w0, w22
    bl slot_button
    mov w2, #25
    mov w3, #25
    bl _gui_hover
    cbnz w0, 4f
    add w22, w22, #1
    cmp w22, #PAGE
    b.lo 2b
3:  bl pages
    mov w21, w0
    cmp w21, #1
    b.ls 9f
    cbz w20, 31f
    add w0, w24, #38
    bl arrow_on
    CSTR x9, "gui.recipebook.previous_page"
    cbnz w0, 7f
31: add w9, w20, #1
    cmp w9, w21
    b.hs 9f
    add w0, w24, #93
    bl arrow_on
    CSTR x9, "gui.recipebook.next_page"
    cbz w0, 9f
7:  mov x0, x9
8:  bl _gui_tr
    bl _ui_tip
9:  LEAVE
4:  add w0, w21, w22
    bl shown
    mov x19, x0
    mov x20, #0
    cbz w1, 5f
    CSTR x0, "gui.recipebook.moreRecipes"
    bl _gui_tr
    mov x20, x0
5:  mov x0, x19
    mov x1, x20
    bl _ui_item_tip
    LEAVE
; a_ghost(-, w1 slot under the mouse): the tooltip of its faded item, while the book is open
a_ghost:
    ENTER
    mov w19, w1
    tbnz w19, #31, 9f
    bl open_now
    b.eq 9f
    LDV w20, gh_n
    ADR x21, gh_list
1:  cbz w20, 9f
    sub w20, w20, #1
    ldr w9, [x21, #GH_SLOT]
    cmp w9, w19
    b.eq 2f
    add x21, x21, #GH_SIZE
    b 1b
2:  mov x0, x21
    bl faded
    mov x1, #0
    bl _ui_item_tip
9:  LEAVE

; ---------------------------------------------------------------- for tests and tools

; _book_buttons() -> w0 buttons of the open book now, w1 visible tabs, w2 page, x3 their u8 categories (255
; the search)
FN _book_buttons
    stp x29, x30, [sp, #-16]!
    bl view
    LDV w0, vw_nbt
    LDV w1, vw_ntab
    LDV w2, bk_page
    ADR x3, vw_tabs
    ldp x29, x30, [sp], #16
    ret
; _book_button(w0 button) -> x0 const u16 displays, 0x8000 = can be made; w1 how many
FN _book_button
    b bt
; _book_faded() -> w0 slots of the faded recipe. _book_choice() -> w0 recipes in the open choice, w1 x, w2 y
FN _book_faded
    LDV w0, gh_n
    ret
FN _book_choice
    LDV w0, ov_n
    LDV w1, ov_x
    LDV w2, ov_y
    ret
