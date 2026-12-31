; Recipes over the data pack's SEC_RECIPES: crafting grids (shaped, shapeless, transmute and the
; special recipes), what stays in the grid, cooking, stonecutting, smithing, fuel, and the recipe
; book (what an inventory can make, and laying a recipe into a grid).
;
; Ported from reference/horizon/crates/horizon-client/src: crafting.rs, crafting/remainders.rs,
; crafting/repair_item.rs, crafting/dye_mix.rs, stations.rs, menu/place.rs, menu/place/picker.rs and
; recipe_book.rs. Everything is read-only after _recipe_init, so any thread may match recipes.
;
; Item stacks this module writes own a component reference. It overwrites `out` without releasing
; what was there: the caller releases its old result first.
; The order of the ingredient words of each recipe type is described in docs/oracle/recipe.md.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

; nbt.s's private layouts
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_BYTES, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_BYTES, 48
.set NI_BYTES, 32
.set TAG_BYTE, 1
.set TAG_INT, 3
.set TAG_LIST, 9
.set TAG_COMPOUND, 10

.set MAX_BANNER_LAYERS, 6       ; crates/horizon-client/src/banner.rs MAX_LAYERS

; Module data, filled by _recipe_init
.set G_RECS, 0
.set G_RDATA, 8
.set G_TAGS, 16
.set G_TAGIDS, 24
.set G_ITEMS, 32
.set G_NREC, 40
.set G_NITEMS, 44
.set G_NCRAFT, 48
.set G_NSTONE, 52
.set G_NSMITH, 56
.set G_NCURSE, 60
.set G_CRAFT, 64         ; u32 recipe index of every crafting-grid recipe, in pack order
.set G_KIND, 72          ; u8 K_* by recipe index
.set G_COMP, 80          ; CM* by recipe index: components of the result, mostly 0
.set G_STONE, 88         ; u32 stonecutting recipes
.set G_SMITH, 96         ; u32 smithing recipes
.set G_COOK, 104         ; 4 pointers (smelting, blasting, smoking, campfire): u16 recipe + 1 by item
.set G_BRICK, 136
.set G_DYES, 144         ; u32[16] dye items by colour
.set G_BANNERS, 208      ; u32[16] banner items by colour
.set G_CURSES, 272       ; cstr[16], sorted
.set G_BYTES, 400
.zerofill __DATA,__bss,rg,G_BYTES,4

; w0 = _recipe_map_scale_fn(w0 map id) -> 0..4, or -1 if unknown. Set by the map module. While it is
; NULL a map never extends in the crafting grid.
; _recipe_map_made_fn(SK*): a crafted map (minecraft:map_post_processing) becomes the scaled or locked copy under its own
; number. MapItem.onCraftedPostProcess; maps.s sets it.
.globl _recipe_map_made_fn
.zerofill __DATA,__bss,_recipe_map_made_fn,8,3
.globl _recipe_map_scale_fn
.zerofill __DATA,__bss,_recipe_map_scale_fn,8,3

.set K_BANNER, 1
.set K_SHIELD, 2
.set K_DYE, 3
.set K_IMBUE, 4
.set K_BOOK, 5
.set K_ROCKET, 6
.set K_STAR, 7
.set K_FADE, 8
.set K_MAP, 9
.set K_POT, 10
.set K_REPAIR, 11
.set K_TRANSMUTE, 12

; IN: the occupied bounding box of a grid (crafting.rs Input), row-major and without gaps
.set IN_N, 0             ; u32 occupied cells
.set IN_W, 4
.set IN_H, 8
.set IN_X0, 12           ; the box's place in the grid
.set IN_Y0, 16
.set IN_GW, 20
.set IN_CELL, 24         ; SK*[9] by box cell, 0 = empty
.set IN_ST, 96           ; SK*[9] the occupied ones in order
.set IN_ITEMS, 168       ; u32[9] item by box cell, 0 = empty
.set IN_SITEM, 204       ; u32[9] item of the occupied ones
.set IN_BYTES, 240

; SB: counted items for the recipe book (menu/place.rs Stacked), in the order they were first seen
.set SB_N, 0
.set SB_KEYS, 8          ; {u32 item, i32 amount}[64]
.set SB_CAP, 64
.set SB_BYTES, 520

; PL: how a recipe is laid out (crafting.rs Placement)
.set PL_N, 0             ; ingredients
.set PL_W, 4             ; shaped size, 0 = the grid's
.set PL_H, 8
.set PL_NSLOTS, 12
.set PL_WORDS, 16        ; u32[9]
.set PL_SLOTS, 52        ; i32[9] ingredient of each recipe cell, -1 = empty
.set PL_BYTES, 96

; PK: the picker's working state (menu/place/picker.rs Picker)
.set PK_NI, 0
.set PK_NT, 4
.set PK_SAT, 8           ; ingredient bits
.set PK_VI, 12           ; visited ingredients
.set PK_VT, 16           ; u64 visited items
.set PK_PLEN, 24
.set PK_PATH, 32         ; u32[32]: item, ingredient, item, ...
.set PK_ACC, 160         ; u16[64] ingredients an item can be
.set PK_ASG, 288         ; u16[64] ingredients an item is assigned to
.set PK_AMT, 416         ; i32[64]
.set PK_IDX, 672         ; u8[64] SB index
.set PK_BYTES, 736

.section __DATA,__const
.p2align 3
; Special recipe types without "minecraft:", "crafting_" and "special_"; kind; ingredient words needed
kinds:
.macro KIND text, kind, need
    .section __TEXT,__cstring,cstring_literals
9:  .asciz "\text"
    .section __DATA,__const
    .quad 9b
    .long \kind, \need
.endm
    KIND "bannerduplicate", K_BANNER, 1
    KIND "shielddecoration", K_SHIELD, 2
    KIND "dye", K_DYE, 2
    KIND "imbue", K_IMBUE, 2
    KIND "bookcloning", K_BOOK, 2
    KIND "firework_rocket", K_ROCKET, 3
    KIND "firework_star", K_STAR, 8
    KIND "firework_star_fade", K_FADE, 2
    KIND "mapextending", K_MAP, 2
    KIND "decorated_pot", K_POT, 4
    KIND "repairitem", K_REPAIR, 0
    .quad 0
; Dye colours by id: name, DYES (block_entity_render.rs), DYE_FIREWORK_COLORS (horizon-items firework.rs)
.macro COLOUR name, dye, fire
    .section __TEXT,__cstring,cstring_literals
9:  .asciz "\name"
    .section __DATA,__const
    .quad 9b
    .long \dye, \fire
.endm
.globl _recipe_colours, _recipe_add_colour        ; villager.s dyes leather too
_recipe_colours:
colours:
    COLOUR "white", 0xF9FFFE, 0xF0F0F0
    COLOUR "orange", 0xF9801D, 0xEB8844
    COLOUR "magenta", 0xC74EBD, 0xC354CD
    COLOUR "light_blue", 0x3AB3DA, 0x6689D3
    COLOUR "yellow", 0xFED83D, 0xDECF2A
    COLOUR "lime", 0x80C71F, 0x41CD34
    COLOUR "pink", 0xF38BAA, 0xD88198
    COLOUR "gray", 0x474F52, 0x434343
    COLOUR "light_gray", 0x9D9D97, 0xABABAB
    COLOUR "cyan", 0x169C9C, 0x287697
    COLOUR "purple", 0x8932B8, 0x7B2FBE
    COLOUR "blue", 0x3C44AA, 0x253192
    COLOUR "brown", 0x835432, 0x51301A
    COLOUR "green", 0x5E7C16, 0x3B511A
    COLOUR "red", 0xB02E26, 0xB3312C
    COLOUR "black", 0x1D1D21, 0x1E1B1B
; Firework shapes by ingredient word 4..7 of the star recipe
shapes:
    .quad s_burst, s_creeper, s_large, s_star
.section __TEXT,__cstring,cstring_literals
s_burst:   .asciz "burst"
s_creeper: .asciz "creeper"
s_large:   .asciz "large_ball"
s_star:    .asciz "star"
s_small:   .asciz "small_ball"
.text

; ================================================================ init

; Lword_ids(w0 ingredient word) -> x0 item ids, w1 count. Clobbers x9-x11.
Lword_ids:
    ADR x9, rg
    mov w1, #0
    cbz w0, 2f
    tbnz w0, #31, 1f
    ldr x10, [x9, #G_RDATA]
    add x0, x10, w0, uxtw #2
    ldr w1, [x0], #4
    ret
1:  and w10, w0, #0x7fffffff
    ldr x11, [x9, #G_TAGS]
    add x11, x11, x10, lsl #4
    ldp w10, w1, [x11, #TG_FIRST]
    ldr x11, [x9, #G_TAGIDS]
    add x0, x11, x10, lsl #2
2:  ret

; _recipe_ing_ids(w0 ingredient word, u32 *n) -> item ids that fit it (for the book and JEI-like views)
FN _recipe_ing_ids
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl Lword_ids
    ldr x9, [sp, #16]
    str w1, [x9]
    ldp x29, x30, [sp], #32
    ret

; strip(x0 cstr, x1 prefix) -> x0 past the prefix if it starts with it
Lstrip:
    mov x9, x0
1:  ldrb w10, [x1], #1
    cbz w10, 2f
    ldrb w11, [x9], #1
    cmp w10, w11
    b.eq 1b
    ret
2:  mov x0, x9
    ret

; _recipe_init(): reads the pack's sections and builds the lookup tables. Call after _pack_open.
FN _recipe_init
    ENTER 96
    ADR x19, rg
    ; section pointers and counts
    mov w0, #SEC_RECIPES
    add x1, sp, #0
    bl _pack_sec
    str x0, [x19, #G_RECS]
    ldr x20, [sp]
    mov w9, #RC_SIZE
    udiv x20, x20, x9
    str w20, [x19, #G_NREC]
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #G_RDATA]
    mov w0, #SEC_TAGS
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #G_TAGS]
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #G_TAGIDS]
    mov w0, #SEC_ITEMS
    add x1, sp, #0
    bl _pack_sec
    str x0, [x19, #G_ITEMS]
    ldr x21, [sp]
    lsr x21, x21, #6                ; IT_SIZE 64
    str w21, [x19, #G_NITEMS]
    stp wzr, wzr, [x19, #G_NCRAFT]
    stp wzr, wzr, [x19, #G_NSMITH]
    ; tables
    lsl w0, w20, #2
    add w0, w0, #4
    bl _rt_alloc
    str x0, [x19, #G_CRAFT]
    add w0, w20, #1
    bl _rt_alloc
    str x0, [x19, #G_KIND]
    lsl w0, w20, #3
    add w0, w0, #8
    bl _rt_alloc
    str x0, [x19, #G_COMP]
    lsl w0, w20, #2
    add w0, w0, #4
    bl _rt_alloc
    str x0, [x19, #G_STONE]
    lsl w0, w20, #2
    add w0, w0, #4
    bl _rt_alloc
    str x0, [x19, #G_SMITH]
    mov w22, #0
1:  lsl w0, w21, #1
    add w0, w0, #2
    bl _rt_alloc
    add x9, x19, #G_COOK
    str x0, [x9, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, #4
    b.lo 1b
    ; items the special recipes know by name
    CSTR x0, "minecraft:brick"
    bl _item_find
    str w0, [x19, #G_BRICK]
    ADR x23, colours
    mov w22, #0
2:  ldr x24, [x23], #16
    str x24, [sp]
    add x0, sp, #16
    mov x1, #64
    CSTR x2, "minecraft:%s_dye"
    bl _snprintf
    add x0, sp, #16
    bl _item_find
    add x9, x19, #G_DYES
    str w0, [x9, w22, uxtw #2]
    str x24, [sp]
    add x0, sp, #16
    mov x1, #64
    CSTR x2, "minecraft:%s_banner"
    bl _snprintf
    add x0, sp, #16
    bl _item_find
    add x9, x19, #G_BANNERS
    str w0, [x9, w22, uxtw #2]
    add w22, w22, #1
    cmp w22, #16
    b.lo 2b
    bl Lcurses

    ; one pass over the recipes: sort them into the tables
    mov w22, #0
3:  cmp w22, w20
    b.hs 9f
    ldr x9, [x19, #G_RECS]
    mov w10, #RC_SIZE
    umaddl x23, w22, w10, x9
    ldrb w24, [x23, #RC_TYPE]
    cmp w24, #RT_SHAPELESS
    b.ls 6f
    cmp w24, #RT_CAMPFIRE
    b.ls 5f
    cmp w24, #RT_STONECUTTING
    b.eq 41f
    cmp w24, #RT_SMITHING_TRIM
    b.ls 42f
    cmp w24, #RT_TRANSMUTE
    b.eq 43f
    cmp w24, #RT_SPECIAL
    b.eq 44f
    b 8f
41: ldr w9, [x19, #G_NSTONE]
    ldr x10, [x19, #G_STONE]
    str w22, [x10, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x19, #G_NSTONE]
    b 8f
42: ldrb w9, [x23, #RC_NING]        ; needs template, base and addition
    cmp w9, #3
    b.lo 8f
    ldr w9, [x19, #G_NSMITH]
    ldr x10, [x19, #G_SMITH]
    str w22, [x10, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x19, #G_NSMITH]
    b 8f
43: ldrb w9, [x23, #RC_NING]
    cmp w9, #2
    b.lo 8f
    mov w10, #K_TRANSMUTE
    b 45f
44: ldr w0, [x23, #RC_SPECIAL]
    ldrb w1, [x23, #RC_NING]
    bl Lkind
    cbz w0, 8f
    mov w10, w0
45: ldr x9, [x19, #G_KIND]
    strb w10, [x9, w22, uxtw]
    b 6f
    ; cooking: the first recipe of each type that takes an item wins
5:  ldr w9, [x23, #RC_ING]
    ldr x10, [x19, #G_RDATA]
    ldr w0, [x10, w9, uxtw #2]
    bl Lword_ids
    sub w9, w24, #RT_SMELTING
    add x10, x19, #G_COOK
    ldr x10, [x10, w9, uxtw #3]
    add w11, w22, #1
51: cbz w1, 8f
    sub w1, w1, #1
    ldr w12, [x0], #4
    cmp w12, w21
    b.hs 51b
    ldrh w13, [x10, w12, uxtw #1]
    cbnz w13, 51b
    strh w11, [x10, w12, uxtw #1]
    b 51b
6:  ldr w9, [x19, #G_NCRAFT]
    ldr x10, [x19, #G_CRAFT]
    str w22, [x10, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x19, #G_NCRAFT]
    bl Lstew
    ldr x9, [x19, #G_COMP]
    str x0, [x9, w22, uxtw #3]
8:  add w22, w22, #1
    b 3b
9:  LEAVE

; Lkind(w0 string offset, w1 ingredient count) -> K_*, or 0 if unknown or short of ingredients
Lkind:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov w20, w1
    bl _pack_str
    CSTR x1, "minecraft:"
    bl Lstrip
    CSTR x1, "crafting_"
    bl Lstrip
    CSTR x1, "special_"
    bl Lstrip
    mov x19, x0
    ADR x21, kinds
1:  ldr x1, [x21], #16
    cbz x1, 7f
    mov x0, x19
    bl _strcmp
    cbnz w0, 1b
    ldp w0, w9, [x21, #-8]
    cmp w20, w9
    csel w0, w0, wzr, hs
    b 8f
7:  mov w0, #0
8:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; Lcurses(): names of the enchantments in #minecraft:curse, sorted by bytes (NBT keys are written in
; that order)
Lcurses:
    ENTER 16
    ADR x19, rg
    mov w0, #6                      ; TG_REG: enchantment
    CSTR x1, "minecraft:curse"
    bl _tag_find
    tbnz w0, #31, 9f
    orr w0, w0, #0x80000000
    bl Lword_ids
    mov x20, x0
    mov w21, w1
    mov w0, #SEC_ENCHANTS
    mov x1, #0
    bl _pack_sec
    mov x22, x0
    cbz x22, 9f
    mov w23, #0
    add x24, x19, #G_CURSES
1:  cbz w21, 8f
    cmp w23, #16
    b.hs 8f
    sub w21, w21, #1
    ldr w9, [x20], #4
    ldr w0, [x22, w9, uxtw #2]
    bl _pack_str
    mov x25, x0
    mov w26, w23                    ; insertion sort
2:  cbz w26, 3f
    sub w9, w26, #1
    ldr x27, [x24, w9, uxtw #3]
    mov x0, x27
    mov x1, x25
    bl _strcmp
    cmp w0, #0
    b.le 3f
    str x27, [x24, w26, uxtw #3]
    sub w26, w26, #1
    b 2b
3:  str x25, [x24, w26, uxtw #3]
    add w23, w23, #1
    b 1b
8:  str w23, [x19, #G_NCURSE]
9:  LEAVE

; Lstew(x23 RC*) -> CM* with the recipe's suspicious_stew_effects, or 0. The word after the ingredients
; is the string offset of the result's components as JSON. Only stews have them among the recipes a
; crafting grid can make, so only {id, duration} pairs are read.
Lstew:
    ENTER 256                       ; NW 0, JV 32, length 56, u64 64, path/id 80..256
    ADR x9, rg
    ldr x9, [x9, #G_RDATA]
    ldr w10, [x23, #RC_ING]
    ldrb w11, [x23, #RC_NING]
    add w10, w10, w11
    ldr w0, [x9, w10, uxtw #2]
    cbz w0, 8f
    bl _pack_str
    mov x19, x0
    bl _strlen
    mov x20, x0
    ; count the effects
    mov w21, #0
1:  str x21, [sp]
    add x0, sp, #80
    mov x1, #160
    CSTR x2, "minecraft:suspicious_stew_effects|%d"
    bl _snprintf
    mov x0, x19
    mov x1, x20
    add x2, sp, #80
    add x3, sp, #32
    bl _json_find
    cmp w0, #1
    b.ne 2f
    add w21, w21, #1
    cmp w21, #16
    b.lo 1b
2:  cbz w21, 8f
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:suspicious_stew_effects"
    mov w2, #TAG_COMPOUND
    mov w3, w21
    bl _nbtw_list
    mov w22, #0
3:  mov x0, sp
    mov x1, #0
    bl _nbtw_begin
    ; duration, 160 when the file leaves it out (vanilla's SuspiciousStewEffects default)
    mov x9, #160
    str x9, [sp, #64]
    sub sp, sp, #16
    str x22, [sp]
    add x0, sp, #96
    mov x1, #160
    CSTR x2, "minecraft:suspicious_stew_effects|%d|duration"
    bl _snprintf
    add sp, sp, #16
    mov x0, x19
    mov x1, x20
    add x2, sp, #80
    add x3, sp, #32
    bl _json_find
    cmp w0, #1
    b.ne 4f
    add x0, sp, #32
    add x1, sp, #64
    bl _json_u64
4:  mov x0, sp
    CSTR x1, "duration"
    ldr x2, [sp, #64]
    bl _nbtw_int
    sub sp, sp, #16
    str x22, [sp]
    add x0, sp, #96
    mov x1, #160
    CSTR x2, "minecraft:suspicious_stew_effects|%d|id"
    bl _snprintf
    add sp, sp, #16
    mov x0, x19
    mov x1, x20
    add x2, sp, #80
    add x3, sp, #32
    bl _json_find
    cmp w0, #1
    b.ne 5f
    add x0, sp, #32
    add x1, sp, #80
    mov x2, #160
    bl _json_str
    tbnz x0, #63, 5f
    mov x0, sp
    CSTR x1, "id"
    add x2, sp, #80
    bl _nbtw_string
5:  mov x0, sp
    bl _nbtw_end
    add w22, w22, #1
    cmp w22, w21
    b.lo 3b
    mov x0, sp
    bl _nbtw_end
    ldp x0, x1, [sp, #NW_BUF]
    bl Lcm_new
    mov x19, x0
    mov x0, sp
    bl _nbtw_free
    mov x0, x19
    b 9f
8:  mov x0, #0
9:  LEAVE

; ================================================================ components

; Lcm_new(x0 bytes, x1 length) -> CM* with one reference holding a copy; 0 for an empty compound
Lcm_new:
    cmp x1, #4
    b.hi 1f
    mov x0, #0
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    add x0, x1, #CM_BYTES
    bl _rt_alloc
    mov x21, x0
    mov w9, #1
    stp w9, w20, [x21, #CM_REFS]
    add x0, x21, #CM_BYTES
    mov x1, x19
    mov x2, x20
    bl _memcpy
    add x0, x21, #CM_BYTES
    mov x1, x20
    bl _rt_hash64
    str x0, [x21, #CM_HASH]
    mov x0, x21
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; Lcomp(NV *out, SK*, x2 key) -> type of that component of the stack, or 0
Lcomp:
    ldr x1, [x1, #SK_COMP]
; Lcm_get(NV *out, CM* or 0, x2 key) -> type or 0
Lcm_get:
    cbz x1, 1f
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    add x0, sp, #32
    ldr w2, [x1, #CM_LEN]
    add x1, x1, #CM_BYTES
    bl _nbtr_root
    cbz w0, 2f
    ldp x0, x2, [sp, #16]
    add x1, sp, #32
    bl _nbtr_get
2:  ldp x29, x30, [sp], #80
    ret
1:  mov w0, #0
    ret

; Lraw(NW*, x1 bytes, x2 count): appends bytes as they are
Lraw:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    add x21, x1, x2
1:  cmp x20, x21
    b.hs 2f
    mov x0, x19
    mov x1, #0
    ldrsb x2, [x20], #1
    bl _nbtw_byte                   ; a nameless byte is one raw byte
    b 1b
2:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; Lentry(NW*, const NV *compound entry): appends the entry with its type and key
Lentry:
    ldr x9, [x1, #NV_KEY]
    sub x9, x9, #3
    ldr x2, [x1, #NV_END]
    sub x2, x2, x9
    mov x1, x9
    b Lraw

; Lbare(x0 key, w1 length) -> the same without a leading '!' (which marks a removed component)
Lbare:
    cbz w1, 1f
    ldrb w9, [x0]
    cmp w9, #'!'
    b.ne 1f
    add x0, x0, #1
    sub w1, w1, #1
1:  ret

; Lkeycmp(x0 a, w1 length, x2 b, w3 length) -> w0 <0, 0, >0 in byte order
Lkeycmp:
1:  cbz w1, 2f
    cbz w3, 3f
    ldrb w9, [x0], #1
    ldrb w10, [x2], #1
    sub w1, w1, #1
    sub w3, w3, #1
    subs w9, w9, w10
    b.eq 1b
    mov w0, w9
    ret
2:  neg w0, w3
    ret
3:  mov w0, #1
    ret

; Lmerge(x0 NV *old or 0, x1 NV *new or 0) -> x0 bytes from _rt_alloc, x1 length. A root compound with
; the entries of both, sorted by key. An entry of `new` replaces the one of `old` with that name, and
; "!name" and "name" count as the same (crafting.rs Template::over).
.set MG_MAX, 160
.set MG_NV, MG_MAX*16
.set MG_NI, MG_NV+NV_BYTES
.set MG_LOCALS, MG_NI+NI_BYTES
Lmerge:
    ENTER MG_LOCALS
    stp x1, x0, [x29, #160]         ; `new` first, then `old`
    mov w19, #0                     ; entries: {key, u32 key length, u32 bytes with header}
    mov w20, #0                     ; pass
    mov x21, #4                     ; bytes of the result
1:  add x9, x29, #160
    ldr x1, [x9, w20, uxtw #3]
    cbz x1, 7f
    add x0, sp, #MG_NI
    bl _nbtr_iter
2:  add x0, sp, #MG_NI
    add x1, sp, #MG_NV
    bl _nbtr_next
    cbz w0, 7f
    cmp w19, #MG_MAX
    b.hs 7f
    add x9, sp, #MG_NV
    ldr x22, [x9, #NV_KEY]
    ldr w23, [x9, #NV_KEYLEN]
    ldr x24, [x9, #NV_END]
    sub x24, x24, x22
    add x24, x24, #3
    ; already there under this name?
    mov x25, sp
    mov w26, w19
3:  cbz w26, 4f
    ldr x0, [x25]
    ldr w1, [x25, #8]
    add x25, x25, #16
    sub w26, w26, #1
    bl Lbare
    mov x2, x0
    mov w3, w1
    mov x0, x22
    mov w1, w23
    bl Lbare
    bl Lkeycmp
    cbnz w0, 3b
    b 2b
    ; insert in order
4:  add x25, sp, w19, uxtw #4
5:  mov x9, sp
    cmp x25, x9
    b.eq 6f
    ldr x0, [x25, #-16]
    ldr w1, [x25, #-8]
    mov x2, x22
    mov w3, w23
    bl Lkeycmp
    cmp w0, #0
    b.lt 6f
    ldp x9, x10, [x25, #-16]
    stp x9, x10, [x25], #-16
    b 5b
6:  str x22, [x25]
    stp w23, w24, [x25, #8]
    add x21, x21, x24
    add w19, w19, #1
    b 2b
7:  add w20, w20, #1
    cmp w20, #2
    b.lo 1b
    mov x0, x21
    bl _rt_alloc
    mov x20, x0
    mov w9, #TAG_COMPOUND
    strb w9, [x20]                  ; nameless root
    add x22, x20, #3
    mov x25, sp
8:  cbz w19, 9f
    ldr x1, [x25]
    sub x1, x1, #3
    ldr w23, [x25, #12]
    mov x0, x22
    mov x2, x23
    bl _memcpy
    add x22, x22, x23
    add x25, x25, #16
    sub w19, w19, #1
    b 8b
9:  mov x0, x20                     ; the end tag is already 0
    mov x1, x21
    LEAVE

; Lnest(NW *w, x1 key, NV *old compound or 0, NW *edits): writes into w a compound named key with old's
; entries changed by the edits (a finished root compound), and frees the edits
Lnest:
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    ldp x1, x2, [x22, #NW_BUF]
    mov x0, sp
    bl _nbtr_root
    mov x0, x21
    mov x1, sp
    bl Lmerge
    mov x23, x0
    mov x24, x1
    mov x0, x19
    mov x1, x20
    bl _nbtw_begin
    mov x0, x19
    add x1, x23, #3
    sub x2, x24, #4
    bl Lraw
    mov x0, x19
    bl _nbtw_end
    mov x0, x23
    bl _rt_free
    mov x0, x22
    bl _nbtw_free
    LEAVE

; Lapply(CM *base or 0, NW *edits) -> CM*: base changed by the edits (a finished root). Frees the edits.
Lapply:
    ENTER 96
    mov x19, x0
    mov x20, x1
    ldp x1, x2, [x20, #NW_BUF]
    mov x0, sp
    bl _nbtr_root
    mov x0, #0
    cbz x19, 1f
    add x0, sp, #48
    ldr w2, [x19, #CM_LEN]
    add x1, x19, #CM_BYTES
    bl _nbtr_root
    add x9, sp, #48
    cmp w0, #0
    csel x0, x9, xzr, ne
1:  mov x1, sp
    bl Lmerge
    mov x21, x0
    bl Lcm_new
    mov x22, x0
    mov x0, x21
    bl _rt_free
    mov x0, x20
    bl _nbtw_free
    mov x0, x22
    LEAVE

; ================================================================ item facts

; Ltest(w0 ingredient word, w1 item) -> 1 if the item fits. Clobbers only x9-x14.
Ltest:
    cbz w0, 9f
    ADR x9, rg
    tbnz w0, #31, 2f
    ldr x10, [x9, #G_RDATA]
    add x10, x10, w0, uxtw #2
    ldr w11, [x10], #4
1:  cbz w11, 8f
    ldr w12, [x10], #4
    sub w11, w11, #1
    cmp w12, w1
    b.ne 1b
    mov w0, #1
    ret
2:  and w10, w0, #0x7fffffff        ; a tag: its ids are sorted
    ldr x11, [x9, #G_TAGS]
    add x10, x11, x10, lsl #4
    ldp w11, w12, [x10, #TG_FIRST]
    ldr x9, [x9, #G_TAGIDS]
    add x9, x9, x11, lsl #2
    mov w10, #0
3:  cmp w10, w12
    b.hs 8f
    add w13, w10, w12
    lsr w13, w13, #1
    ldr w14, [x9, w13, uxtw #2]
    cmp w14, w1
    b.eq 7f
    b.hi 4f
    add w10, w13, #1
    b 3b
4:  mov w12, w13
    b 3b
7:  mov w0, #1
    ret
8:  mov w0, #0
9:  ret

; Ldye(w0 item) / Lbanner(w0 item) -> colour 0..15 or -1. Clobbers x9-x11. A `minecraft:dye`
; component put on another item is not looked at.
Lbanner:
    ADR x9, rg+G_BANNERS
    b 1f
Ldye:
    ADR x9, rg+G_DYES
1:  mov w10, #0
2:  ldr w11, [x9, w10, uxtw #2]
    cmp w11, w0
    b.eq 3f
    add w10, w10, #1
    cmp w10, #16
    b.lo 2b
    mov w10, #-1
3:  mov w0, w10
    ret

; Litem(w0 item) -> IT*. Clobbers x9.
Litem:
    ADR x9, rg
    ldr x9, [x9, #G_ITEMS]
    ubfiz x0, x0, #6, #32           ; IT_SIZE 64
    add x0, x9, x0
    ret

; Lmaxdmg(SK*) -> the stack's durability, its own max_damage component first; 0 = not damageable
Lmaxdmg:
    ldr x9, [x0, #SK_COMP]
    cbnz x9, 1f
    ldr w0, [x0, #SK_ITEM]
    ADR x9, rg
    ldr x9, [x9, #G_ITEMS]
    ubfiz x0, x0, #6, #32
    add x9, x9, x0
    ldr w0, [x9, #IT_MAXDMG]
    ret
1:  stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    add x0, sp, #32
    mov x1, x19
    CSTR x2, "minecraft:max_damage"
    bl Lcomp
    cbz w0, 2f
    add x0, sp, #32
    bl _nbtr_int
    b 9f
2:  add x0, sp, #32
    mov x1, x19
    CSTR x2, "!minecraft:max_damage"
    bl Lcomp
    cbnz w0, 3f
    ldr w0, [x19, #SK_ITEM]
    bl Litem
    ldr w0, [x0, #IT_MAXDMG]
    b 9f
3:  mov w0, #0
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; Llayers(SK*) -> number of banner pattern layers
Llayers:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    mov x1, x0
    add x0, sp, #16
    CSTR x2, "minecraft:banner_patterns"
    bl Lcomp
    ldr w9, [sp, #16+NV_COUNT]
    cmp w0, #TAG_LIST
    csel w0, w9, wzr, eq
    ldp x29, x30, [sp], #64
    ret

; Lgeneration(SK*) -> generation 0..3 of a written book, -1 if it has no written_book_content
Lgeneration:
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    mov x1, x0
    add x0, sp, #16
    CSTR x2, "minecraft:written_book_content"
    bl Lcomp
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    add x0, sp, #64
    add x1, sp, #16
    CSTR x2, "generation"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #64
    bl _nbtr_int
    cmp x0, #0
    csel x0, xzr, x0, lt
    mov w9, #3
    cmp x0, #3
    csel x0, x9, x0, gt
    b 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #112
    ret

; ================================================================ matching

; Linput(IN*, const SK *grid, w2 width, w3 height) -> occupied cells. Grids are at most 3x3.
Linput:
    str wzr, [x0, #IN_N]
    mov w4, #3                      ; x0, x1, y0, y1 of the box
    mov w5, #0
    mov w6, #3
    mov w7, #0
    mov w9, #0
    mov w8, #0
    mov x10, x1
1:  cmp w9, w3                      ; first pass: the box
    b.hs 4f
    mov w11, #0
2:  cmp w11, w2
    b.hs 3f
    ldp w12, w13, [x10], #SK_SIZE
    cmp w12, #0
    ccmp w13, #0, #4, ne
    b.le 21f
    add w8, w8, #1
    cmp w11, w4
    csel w4, w11, w4, lo
    cmp w11, w5
    csel w5, w11, w5, hi
    cmp w9, w6
    csel w6, w9, w6, lo
    cmp w9, w7
    csel w7, w9, w7, hi
21: add w11, w11, #1
    b 2b
3:  add w9, w9, #1
    b 1b
4:  cbz w8, 9f
    sub w5, w5, w4
    add w5, w5, #1
    sub w7, w7, w6
    add w7, w7, #1
    stp w8, w5, [x0, #IN_N]
    stp w7, w4, [x0, #IN_H]
    stp w6, w2, [x0, #IN_Y0]
    mov w9, #0                      ; second pass: its cells
    add x14, x0, #IN_CELL
    add x15, x0, #IN_ST
    add x16, x0, #IN_ITEMS
    add x17, x0, #IN_SITEM
5:  add w10, w6, w9
    madd w10, w10, w2, w4
    add x10, x1, x10, lsl #5        ; SK_SIZE 32
    mov w11, #0
6:  ldp w12, w13, [x10]
    cmp w12, #0
    ccmp w13, #0, #4, ne
    b.le 7f
    str x10, [x14], #8
    str x10, [x15], #8
    str w12, [x16], #4
    str w12, [x17], #4
    b 8f
7:  str xzr, [x14], #8
    str wzr, [x16], #4
8:  add x10, x10, #SK_SIZE
    add w11, w11, #1
    cmp w11, w5
    b.lo 6b
    add w9, w9, #1
    cmp w9, w7
    b.lo 5b
9:  mov w0, w8
    ret

; Lmatch(const IN*, w1 recipe) -> 1 if the recipe makes something of this grid
Lmatch:
    ADR x9, rg
    ldr x10, [x9, #G_RECS]
    mov w11, #RC_SIZE
    umaddl x2, w1, w11, x10
    ldrb w12, [x2, #RC_TYPE]
    cmp w12, #RT_SHAPED
    b.eq Lshaped
    cmp w12, #RT_SHAPELESS
    b.eq Lshapeless
    b Lspecial

; x0 IN*, x2 RC*: the box has the pattern's size, and every cell fits, as drawn or mirrored
Lshaped:
    ldrb w3, [x2, #RC_W]
    ldrb w4, [x2, #RC_H]
    ldp w5, w6, [x0, #IN_W]
    cmp w3, w5
    ccmp w4, w6, #0, eq
    b.ne 9f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w5, [x2, #RC_ING]
    ldr x6, [x9, #G_RDATA]
    add x5, x6, w5, uxtw #2         ; ingredient words
    add x2, x0, #IN_ITEMS
    mov w8, #0                      ; mirrored
1:  mov w6, #0                      ; y
    mov x15, x2
2:  mov w7, #0                      ; x
3:  sub w16, w3, #1
    sub w16, w16, w7
    cmp w8, #0
    csel w16, w16, w7, ne
    madd w16, w6, w3, w16
    ldr w0, [x5, w16, uxtw #2]
    ldr w1, [x15], #4
    cbz w1, 4f                      ; an empty cell needs an empty word
    bl Ltest
    cbz w0, 5f
    b 41f
4:  cbnz w0, 5f
41: add w7, w7, #1
    cmp w7, w3
    b.lo 3b
    add w6, w6, #1
    cmp w6, w4
    b.lo 2b
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
5:  add w8, w8, #1
    cmp w8, #2
    b.lo 1b
    ldp x29, x30, [sp], #16
9:  mov w0, #0
    ret

; x0 IN*, x2 RC*: every stack goes to its own ingredient. Walks all subsets of the stacks: a subset of k
; stacks is reachable if they can fill the first k ingredients.
Lshapeless:
    ldrb w3, [x2, #RC_NING]
    ldr w4, [x0, #IN_N]
    cmp w3, w4
    b.ne 9f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #544                ; 512 reachable flags, then u16 fits[9]
    ldr w5, [x2, #RC_ING]
    ldr x6, [x9, #G_RDATA]
    add x5, x6, w5, uxtw #2
    add x6, x0, #IN_SITEM
    add x2, sp, #512
    mov w7, #0                      ; which stacks fit each ingredient
1:  mov w8, #0
    mov w15, #0
2:  ldr w0, [x5, w7, uxtw #2]
    ldr w1, [x6, w15, uxtw #2]
    bl Ltest
    lsl w0, w0, w15
    orr w8, w8, w0
    add w15, w15, #1
    cmp w15, w3
    b.lo 2b
    cbz w8, 8f
    strh w8, [x2, w7, uxtw #1]
    add w7, w7, #1
    cmp w7, w3
    b.lo 1b
    mov w9, #1
    lsl w9, w9, w3                  ; 2^n subsets
    mov w10, #0
3:  strb wzr, [sp, x10]
    add w10, w10, #1
    cmp w10, w9
    b.lo 3b
    mov w10, #1
    strb w10, [sp]
    sub w9, w9, #1                  ; the full set
    mov w10, #0
4:  cmp w10, w9
    b.hs 7f
    ldrb w11, [sp, x10]
    cbz w11, 6f
    fmov s0, w10
    cnt v0.8b, v0.8b
    addv b0, v0.8b
    fmov w12, s0                    ; k = stacks used = next ingredient
    ldrh w12, [x2, w12, uxtw #1]
    bic w12, w12, w10
5:  cbz w12, 6f
    neg w13, w12
    and w13, w12, w13               ; lowest candidate
    bic w12, w12, w13
    orr w13, w13, w10
    mov w14, #1
    strb w14, [sp, x13]
    b 5b
6:  add w10, w10, #1
    b 4b
7:  ldrb w0, [sp, x9]
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
8:  mov sp, x29
    ldp x29, x30, [sp], #16
9:  mov w0, #0
    ret

; Shared by the special recipes. x19 IN*, x20 RC*, x21 ingredient words, w23 stacks, x24 kind.
.macro SPECIAL_REGS
    mov x19, x0
    ADR x9, rg
    ldr x10, [x9, #G_RECS]
    mov w11, #RC_SIZE
    umaddl x20, w1, w11, x10
    ldr x10, [x9, #G_KIND]
    ldrb w24, [x10, w1, uxtw]
    ldr w10, [x20, #RC_ING]
    ldr x11, [x9, #G_RDATA]
    add x21, x11, w10, uxtw #2
    ldr w23, [x19, #IN_N]
.endm
; w0 = 1 if item w24 fits ingredient word `role`
.macro FITS role
    ldr w0, [x21, #(\role)*4]
    mov w1, w24
    bl Ltest
.endm
; Next stack: x25 = SK*, w24 = item, counting in w22. Jumps to `done` after the last.
.macro NEXT done
    cmp w22, w23
    b.hs \done
    add x9, x19, #IN_ST
    ldr x25, [x9, w22, uxtw #3]
    ldr w24, [x25, #SK_ITEM]
    add w22, w22, #1
.endm
; w0 = colour of item w24, minus = none
.macro DYE_OF
    mov w0, w24
    bl Ldye
.endm

; Lbounds(x20 RC*) -> w0 least, w1 most material stacks of a transmute recipe, w2 = 1 if each adds one to
; the count: the words after its two ingredients and the component word (docs/PARITY-pack.md).
Lbounds:
    ADR x9, rg
    ldr x9, [x9, #G_RDATA]
    ldr w10, [x20, #RC_ING]
    add x9, x9, w10, uxtw #2
    ldp w0, w1, [x9, #12]
    ldr w2, [x9, #20]
    ret

; Lspecial(const IN*, w1 recipe) -> 1 or 0: Special::matches in crafting.rs
Lspecial:
    ENTER 16
    SPECIAL_REGS
    mov w22, #0
    mov w26, #0
    mov w27, #0
    mov w9, w24
    ADR x10, 1f
    ldr w9, [x10, w9, uxtw #2]
    add x10, x10, w9, sxtw
    br x10
.p2align 2
1:  .long Lno-1b, Lm_banner-1b, Lm_shield-1b, Lm_dye-1b, Lm_imbue-1b, Lm_book-1b, Lm_rocket-1b
    .long Lm_star-1b, Lm_fade-1b, Lm_map-1b, Lm_pot-1b, Lm_repair-1b, Lm_transmute-1b

; two banners of the recipe's colour, one with 1..6 layers and one with none
Lm_banner:
    cmp w23, #2
    b.ne Lno
    mov w26, #-1
Lmb_next:
    NEXT Lmb_done
    FITS 0
    cbz w0, Lno
    mov w0, w24
    bl Lbanner
    tbnz w0, #31, Lno
    cmn w26, #1
    ccmp w26, w0, #4, ne
    b.ne Lno
    mov w26, w0
    mov x0, x25
    bl Llayers
    cmp w0, #MAX_BANNER_LAYERS
    b.hi Lno
    cmp w0, #0
    mov w9, #2
    csinc w9, w9, wzr, eq           ; 1 with layers, 2 without
    tst w27, w9
    b.ne Lno
    orr w27, w27, w9
    b Lmb_next
Lmb_done:
    cmp w27, #3
    b.eq Lyes
    b Lno

; a banner and a shield that has no patterns yet
Lm_shield:
    cmp w23, #2
    b.ne Lno
Lms_next:
    NEXT Lms_done
    FITS 0
    cbz w0, 1f
    mov w0, w24
    bl Lbanner
    tbnz w0, #31, 1f
    tbnz w27, #0, Lno
    orr w27, w27, #1
    b Lms_next
1:  FITS 1
    cbz w0, Lno
    tbnz w27, #1, Lno
    mov x0, x25
    bl Llayers
    cbnz w0, Lno
    orr w27, w27, #2
    b Lms_next
Lms_done:
    cmp w27, #3
    b.eq Lyes
    b Lno

; one input and min..max materials. A result of one item must differ from the input.
Lm_transmute:
    bl Lbounds
    stp w0, w1, [sp]
    str w2, [sp, #8]
    cmp w23, w0
    b.ls Lno
    add w1, w1, #1
    cmp w23, w1
    b.hi Lno
Lmt_next:
    NEXT Lmt_done
    FITS 0
    cbz w0, 1f
    cbnz x26, Lno
    mov x26, x25
    b Lmt_next
1:  FITS 1
    cbz w0, Lno
    add w27, w27, #1
    b Lmt_next
Lmt_done:
    cbz x26, Lno
    ldp w9, w10, [sp]
    cmp w27, w9
    b.lo Lno
    cmp w27, w10
    b.hi Lno
    ldr w9, [sp, #8]
    cbnz w9, Lyes                   ; count = 1 + materials, never one
    ldr w9, [x20, #RC_COUNT]
    cmp w9, #1
    b.hi Lyes
    ldr w9, [x20, #RC_RESULT]       ; damage and components carry over, so only the item can differ
    ldr w10, [x26, #SK_ITEM]
    cmp w9, w10
    b.ne Lyes
    b Lno

; one target and at least one dye
Lm_dye:
    cmp w23, #2
    b.lo Lno
Lmd_next:
    NEXT Lmd_done
    FITS 0
    cbz w0, 1f
    tbnz w27, #0, Lno
    orr w27, w27, #1
    b Lmd_next
1:  FITS 1
    cbz w0, Lno
    DYE_OF
    tbnz w0, #31, Lno
    orr w27, w27, #2
    b Lmd_next
Lmd_done:
    cmp w27, #3
    b.eq Lyes
    b Lno

; 3x3: word 0 in the middle, word 1 around it
Lring:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp w9, w10, [x19, #IN_W]
    cmp w9, #3
    ccmp w10, #3, #0, eq
    ccmp w23, #9, #0, eq
    b.ne 8f
    mov w22, #0
1:  add x9, x19, #IN_ITEMS
    ldr w1, [x9, w22, uxtw #2]
    cmp w22, #4
    cset w9, ne
    ldr w0, [x21, w9, uxtw #2]
    bl Ltest
    cbz w0, 9f
    add w22, w22, #1
    cmp w22, #9
    b.lo 1b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #16
    ret

Lm_imbue:
    bl Lring
    b Lret

; a filled map ringed with paper, if its scale is known and below 4
Lm_map:
    bl Lring
    cbz w0, Lno
    ADR x9, _recipe_map_scale_fn
    ldr x27, [x9]
    cbz x27, Lno
    ldr x25, [x19, #IN_CELL+32]
    sub sp, sp, #48
    mov x0, sp
    mov x1, x25
    CSTR x2, "minecraft:map_id"
    bl Lcomp
    cbz w0, Lno
    mov x0, sp
    bl _nbtr_int
    blr x27
    cmp w0, #4
    b.lo Lyes
    b Lno

; one written book of generation 0 or 1 and at least one book and quill
Lm_book:
    cmp w23, #2
    b.lo Lno
Lmk_next:
    NEXT Lmk_done
    FITS 0
    cbz w0, 1f
    mov x0, x25
    bl Lgeneration
    cmp w0, #1                      ; -1 (no content) is above too
    b.hi Lno
    tbnz w27, #0, Lno
    orr w27, w27, #1
    b Lmk_next
1:  FITS 1
    cbz w0, Lno
    orr w27, w27, #2
    b Lmk_next
Lmk_done:
    cmp w27, #3
    b.eq Lyes
    b Lno

; one paper, 1..3 gunpowder, any number of stars
Lm_rocket:
    cmp w23, #2
    b.lo Lno
Lmr_next:
    NEXT Lmr_done
    FITS 0
    cbz w0, 1f
    cbnz w27, Lno
    mov w27, #1
    b Lmr_next
1:  FITS 1
    cbz w0, 2f
    add w26, w26, #1
    cmp w26, #3
    b.hi Lno
    b Lmr_next
2:  FITS 2
    cbz w0, Lno
    b Lmr_next
Lmr_done:
    cbz w27, Lno
    cbz w26, Lno
    b Lyes

; one gunpowder, dyes, and at most one each of glowstone (twinkle), diamond (trail) and a shape
Lm_star:
    cmp w23, #2
    b.lo Lno
Lmst_next:
    NEXT Lmst_done
    mov w26, #1
    FITS 3
    cbnz w0, 5f
    mov w26, #2
    FITS 2
    cbnz w0, 5f
    mov w26, #4
    FITS 0
    cbnz w0, 5f
    FITS 1
    cbz w0, 1f
    DYE_OF
    tbnz w0, #31, 1f
    orr w27, w27, #8
    b Lmst_next
1:  bl Lshape
    tbnz w0, #31, Lno
    mov w26, #16
5:  tst w27, w26
    b.ne Lno
    orr w27, w27, w26
    b Lmst_next
Lmst_done:
    mvn w27, w27
    tst w27, #12                    ; fuel and dye
    b.eq Lyes
    b Lno

; Lshape(w24 item, x21 words) -> index into shapes or -1
Lshape:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w2, #0
1:  add w9, w2, #4
    ldr w0, [x21, w9, uxtw #2]
    mov w1, w24
    bl Ltest
    cbnz w0, 2f
    add w2, w2, #1
    cmp w2, #4
    b.lo 1b
    mov w2, #-1
2:  mov w0, w2
    ldp x29, x30, [sp], #16
    ret

; one star and at least one dye
Lm_fade:
    cmp w23, #2
    b.lo Lno
Lmf_next:
    NEXT Lmf_done
    FITS 1
    cbz w0, 1f
    DYE_OF
    tbnz w0, #31, 1f
    orr w27, w27, #2
    b Lmf_next
1:  FITS 0
    cbz w0, Lno
    tbnz w27, #0, Lno
    orr w27, w27, #1
    b Lmf_next
Lmf_done:
    cmp w27, #3
    b.eq Lyes
    b Lno

; four sherds or bricks in a diamond: back, left, right, front
Lm_pot:
    ldp w9, w10, [x19, #IN_W]
    cmp w9, #3
    ccmp w10, #3, #0, eq
    ccmp w23, #4, #0, eq
    b.ne Lno
.irp role, 0, 1, 2, 3
    ldr w24, [x19, #IN_ITEMS+4+8*\role]     ; cells 1, 3, 5, 7
    cbz w24, Lno
    FITS \role
    cbz w0, Lno
.endr
    b Lyes

; two single damageable items of one kind (crafting/repair_item.rs)
Lm_repair:
    cmp w23, #2
    b.ne Lno
    ldp x25, x26, [x19, #IN_ST]
    ldp w9, w10, [x25]
    ldp w11, w12, [x26]
    cmp w9, w11
    ccmp w10, #1, #0, eq
    ccmp w12, #1, #0, eq
    b.ne Lno
    mov x0, x25
    bl Lmaxdmg
    cmp w0, #0
    b.le Lno
    mov x0, x26
    bl Lmaxdmg
    cmp w0, #0
    b.le Lno
Lyes:
    mov w0, #1
Lret:
    LEAVE
Lno:
    mov w0, #0
    LEAVE

; ================================================================ results

; Lassemble(const IN*, w1 recipe, SK *out) -> 1, or 0 with *out empty. The recipe must match.
; Locals: NW edits 0, NW nested 32, NV 64, NV 112, dye sums 160, colour list 192 (u32[9])
.set AS_W, 0
.set AS_W2, 32
.set AS_V, 64
.set AS_V2, 112
.set AS_SUM, 160
.set AS_COL, 192
.set AS_LOCALS, 240
Lassemble:
    stp xzr, xzr, [x2]
    stp xzr, xzr, [x2, #16]
    ADR x9, rg
    ldr x10, [x9, #G_KIND]
    ldrb w10, [x10, w1, uxtw]
    cbnz w10, 1f
    ; plain recipes: the result as the file names it
    ldr x10, [x9, #G_RECS]
    mov w11, #RC_SIZE
    umaddl x10, w1, w11, x10
    ldp w11, w12, [x10, #RC_RESULT]
    cbz w11, 9f
    stp w11, w12, [x2]
    ldr x10, [x9, #G_COMP]
    ldr x0, [x10, w1, uxtw #3]
    str x0, [x2, #SK_COMP]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _item_comp_retain
    ldp x29, x30, [sp], #16
    mov w0, #1
    ret
9:  mov w0, #0
    ret
1:  ENTER AS_LOCALS
    mov x28, x2
    SPECIAL_REGS
    mov w22, #0                     ; stack counter while looping
    mov x26, #0
    mov x27, #0
    ; default: the template itself with no components
    ldp w9, w10, [x20, #RC_RESULT]
    cmp w10, #1
    csinc w10, w10, wzr, hi
    stp w9, w10, [x28]
    mov w9, w24
    mov x24, #0
    ADR x10, 2f
    ldr w9, [x10, w9, uxtw #2]
    add x10, x10, w9, sxtw
    br x10
.p2align 2
2:  .long Las_none-2b, La_banner-2b, La_shield-2b, La_dye-2b, La_imbue-2b, La_book-2b, La_rocket-2b
    .long La_star-2b, La_fade-2b, La_map-2b, La_pot-2b, La_repair-2b, La_transmute-2b

; Lover(x25 source stack, w0 extra count, x28 out) -> x24 = the source's components: the result keeps
; the source's damage and components (Template::over). A template without an item keeps its item too.
Lover:
    ldp w9, w10, [x28]
    ldr w11, [x25, #SK_ITEM]
    cmp w9, #0
    csel w9, w11, w9, eq
    add w10, w10, w0
    stp w9, w10, [x28]
    ldr w9, [x25, #SK_DAMAGE]
    str w9, [x28, #SK_DAMAGE]
    ldr x24, [x25, #SK_COMP]
    ret
; starts the component edits
.macro EDIT
    add x0, sp, #AS_W
    bl _nbtw_init
    add x0, sp, #AS_W
    CSTR x1, ""
    bl _nbtw_begin
.endm

; the patterned banner's components
La_banner:
    NEXT Las_none
    mov x0, x25
    bl Llayers
    sub w0, w0, #1
    cmp w0, #MAX_BANNER_LAYERS
    b.hs La_banner
    mov w0, #0
    bl Lover
    b Las_keep

; the shield with the banner's layers and colour
La_shield:
    NEXT 2f
    FITS 0
    cbz w0, 1f
    mov w0, w24
    bl Lbanner
    tbnz w0, #31, 1f
    mov x26, x25                    ; banner
    b La_shield
1:  mov x27, x25                    ; shield
    b La_shield
2:  mov x25, x27
    mov w0, #0
    bl Lover
    EDIT
    add x0, sp, #AS_V
    mov x1, x26
    CSTR x2, "minecraft:banner_patterns"
    bl Lcomp
    cbz w0, 3f
    add x0, sp, #AS_W
    add x1, sp, #AS_V
    bl Lentry
3:  ldr w0, [x26, #SK_ITEM]
    bl Lbanner
    ADR x9, colours
    add x9, x9, w0, uxtw #4
    ldr x2, [x9]
    add x0, sp, #AS_W
    CSTR x1, "minecraft:base_color"
    bl _nbtw_string
    b Las_edited

; the input as the result's item, one more per material for map cloning
La_transmute:
    NEXT 2f
    FITS 0
    cbz w0, 1f
    mov x26, x25
    b La_transmute
1:  add w27, w27, #1
    b La_transmute
2:  bl Lbounds
    mul w0, w2, w27
    mov x25, x26
    bl Lover
    b Las_keep

; crafting/dye_mix.rs apply_dyes: the mean colour, brightened to the mean of the brightest channels
La_dye:
    stp xzr, xzr, [sp, #AS_SUM]     ; i32 red, green, blue, brightest
    str wzr, [sp, #AS_SUM+16]       ; colours counted
1:  NEXT 3f
    FITS 0
    cbz w0, 2f
    mov x26, x25
    b 1b
2:  DYE_OF
    ADR x9, colours
    add x9, x9, w0, uxtw #4
    ldr w0, [x9, #8]
    add x1, sp, #AS_SUM
    bl Laddcolour
    b 1b
3:  mov x25, x26
    mov w0, #0
    bl Lover
    add x0, sp, #AS_V
    mov x1, x26
    CSTR x2, "minecraft:dyed_color"
    bl Lcomp
    cbz w0, 4f
    add x0, sp, #AS_V
    bl _nbtr_int
    add x1, sp, #AS_SUM
    bl Laddcolour
4:  ldp w9, w10, [sp, #AS_SUM]
    ldp w11, w12, [sp, #AS_SUM+8]
    ldr w13, [sp, #AS_SUM+16]
    sdiv w9, w9, w13
    sdiv w10, w10, w13
    sdiv w11, w11, w13
    scvtf s0, w12
    scvtf s1, w13
    fdiv s0, s0, s1                 ; average
    cmp w10, w11
    csel w14, w10, w11, gt
    cmp w9, w14
    csel w14, w9, w14, gt
    scvtf s1, w14                   ; result
    mov w2, #0
.irp r, w9, w10, w11
    scvtf s2, \r
    fmul s2, s2, s0
    fdiv s2, s2, s1
    fcvtzs w15, s2
    orr w2, w15, w2, lsl #8
.endr
    str w2, [sp, #AS_SUM]
    EDIT
    add x0, sp, #AS_W
    CSTR x1, "minecraft:dyed_color"
    ldrsw x2, [sp, #AS_SUM]
    bl _nbtw_int
    b Las_edited

; Laddcolour(w0 rgb, i32 sums[5]): red, green, blue, the largest of them, one more colour
_recipe_add_colour:
Laddcolour:
    ubfx w9, w0, #16, #8
    ubfx w10, w0, #8, #8
    and w11, w0, #255
    cmp w10, w11
    csel w12, w10, w11, gt
    cmp w9, w12
    csel w12, w9, w12, gt
    ldp w13, w14, [x1]
    add w13, w13, w9
    add w14, w14, w10
    stp w13, w14, [x1]
    ldp w13, w14, [x1, #8]
    add w13, w13, w11
    add w14, w14, w12
    stp w13, w14, [x1, #8]
    ldr w13, [x1, #16]
    add w13, w13, #1
    str w13, [x1, #16]
    ret

; tipped arrows take the potion's contents and nothing else
La_imbue:
    ldr x25, [x19, #IN_CELL+32]
    add x0, sp, #AS_V
    mov x1, x25
    CSTR x2, "minecraft:potion_contents"
    bl Lcomp
    cbz w0, Las_keep
    EDIT
    add x0, sp, #AS_W
    add x1, sp, #AS_V
    bl Lentry
    b Las_edited

; one copy per book and quill, a generation further from the original
La_book:
    NEXT 2f
    FITS 0
    cbz w0, 1f
    mov x26, x25
    b La_book
1:  add w27, w27, #1
    b La_book
2:  mov x25, x26
    sub w0, w27, #1
    bl Lover
    mov x0, x26
    bl Lgeneration
    add w27, w0, #1
    add x0, sp, #AS_W2
    bl _nbtw_init
    add x0, sp, #AS_W2
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #AS_W2
    CSTR x1, "generation"
    mov w2, w27
    bl _nbtw_int
    add x0, sp, #AS_W2
    bl _nbtw_end
    add x0, sp, #AS_V
    mov x1, x26
    CSTR x2, "minecraft:written_book_content"
    bl Lcomp
    EDIT
    add x0, sp, #AS_W
    CSTR x1, "minecraft:written_book_content"
    add x2, sp, #AS_V
    add x3, sp, #AS_W2
    bl Lnest
    b Las_edited

; flight time from the gunpowder, explosions from the stars. One flight without stars is the default.
La_rocket:
    NEXT 2f
    FITS 1
    add w26, w26, w0                ; gunpowder
    cbnz w0, La_rocket
    FITS 2
    cbz w0, La_rocket
    add x0, sp, #AS_V
    mov x1, x25
    CSTR x2, "minecraft:firework_explosion"
    bl Lcomp
    cmp w0, #TAG_COMPOUND
    cinc w27, w27, eq               ; stars with an explosion
    b La_rocket
2:  mov x24, #0
    cmp w26, #1
    ccmp w27, #0, #0, eq
    b.eq Las_keep
    EDIT
    add x0, sp, #AS_W
    CSTR x1, "minecraft:fireworks"
    bl _nbtw_begin
    cbz w27, 5f
    add x0, sp, #AS_W
    CSTR x1, "explosions"
    mov w2, #TAG_COMPOUND
    mov w3, w27
    bl _nbtw_list
    mov w22, #0
3:  NEXT 5f
    FITS 2
    cbz w0, 3b
    add x0, sp, #AS_V
    mov x1, x25
    CSTR x2, "minecraft:firework_explosion"
    bl Lcomp
    cmp w0, #TAG_COMPOUND
    b.ne 3b
    ldp x1, x2, [sp, #AS_V]
    sub x2, x2, x1
    add x0, sp, #AS_W
    bl Lraw
    b 3b
5:  mov x24, #0
    add x0, sp, #AS_W
    CSTR x1, "flight_duration"
    mov w2, w26
    bl _nbtw_byte
    add x0, sp, #AS_W
    bl _nbtw_end
    b Las_edited

; the star's explosion. Fields that have their default value are left out, as vanilla writes it.
La_star:
    mov w26, #-1                    ; shape
    str wzr, [sp, #AS_SUM]          ; colours
La_star_next:
    NEXT 5f
    bl Lshape                       ; the shapes are looked at first here
    tbnz w0, #31, 1f
    mov w26, w0
    b La_star_next
1:  FITS 3
    cbz w0, 2f
    orr w27, w27, #1                ; twinkle
    b La_star_next
2:  FITS 2
    cbz w0, 3f
    orr w27, w27, #2                ; trail
    b La_star_next
3:  FITS 1
    cbz w0, La_star_next
    DYE_OF
    bl Lfirecolour
    b La_star_next
5:  mov x24, #0
    EDIT
    add x0, sp, #AS_W
    CSTR x1, "minecraft:firework_explosion"
    bl _nbtw_begin
    add x0, sp, #AS_W
    CSTR x1, "colors"
    bl Lcolours
    tbz w27, #1, 6f
    add x0, sp, #AS_W
    CSTR x1, "has_trail"
    mov w2, #1
    bl _nbtw_byte
6:  tbz w27, #0, 7f
    add x0, sp, #AS_W
    CSTR x1, "has_twinkle"
    mov w2, #1
    bl _nbtw_byte
7:  ADR x2, s_small
    tbnz w26, #31, 8f
    ADR x9, shapes
    ldr x2, [x9, w26, uxtw #3]
8:  add x0, sp, #AS_W
    CSTR x1, "shape"
    bl _nbtw_string
    add x0, sp, #AS_W
    bl _nbtw_end
    b Las_edited

; Lfirecolour(w0 dye): adds its firework colour to AS_COL. Called with the caller's sp.
Lfirecolour:
    ADR x9, colours
    add x9, x9, w0, uxtw #4
    ldr w10, [x9, #12]
    ldr w9, [sp, #AS_SUM]
    add x11, sp, #AS_COL
    str w10, [x11, w9, uxtw #2]
    add w9, w9, #1
    str w9, [sp, #AS_SUM]
    ret

; Lcolours(NW*, x1 name): writes AS_COL as a list of ints. Called with the caller's sp.
Lcolours:
    mov x9, sp
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    add x20, x9, #AS_COL
    ldr w21, [x9, #AS_SUM]
    mov w2, #TAG_INT
    mov w3, w21
    bl _nbtw_list
1:  cbz w21, 2f
    mov x0, x19
    mov x1, #0
    ldr w2, [x20], #4
    bl _nbtw_int
    sub w21, w21, #1
    b 1b
2:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; the star with fade colours
La_fade:
    str wzr, [sp, #AS_SUM]
La_fade_next:
    NEXT 2f
    FITS 1
    cbz w0, 1f
    DYE_OF
    tbnz w0, #31, 1f
    bl Lfirecolour
    b La_fade_next
1:  mov x26, x25
    b La_fade_next
2:  mov x25, x26
    mov w0, #0
    bl Lover
    add x0, sp, #AS_V
    mov x1, x26
    CSTR x2, "minecraft:firework_explosion"
    bl Lcomp
    cmp w0, #TAG_COMPOUND
    add x9, sp, #AS_V
    csel x27, x9, xzr, eq
    add x0, sp, #AS_W2
    bl _nbtw_init
    add x0, sp, #AS_W2
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #AS_W2
    CSTR x1, "fade_colors"
    bl Lcolours
    cbnz x27, 3f
    add x0, sp, #AS_W2              ; a star without an explosion becomes a small ball
    CSTR x1, "shape"
    ADR x2, s_small
    bl _nbtw_string
3:  add x0, sp, #AS_W2
    bl _nbtw_end
    EDIT
    add x0, sp, #AS_W
    CSTR x1, "minecraft:firework_explosion"
    mov x2, x27
    add x3, sp, #AS_W2
    bl Lnest
    b Las_edited

; the map, marked to be scaled when it is taken out (MapPostProcessing.SCALE)
La_map:
    ldr x25, [x19, #IN_CELL+32]
    mov w0, #0
    bl Lover
    EDIT
    add x0, sp, #AS_W
    CSTR x1, "minecraft:map_post_processing"
    mov w2, #1
    bl _nbtw_int
    b Las_edited

; the four sides, unless all are plain bricks. Written in key order: back, front, left, right.
La_pot:
    ADR x9, rg
    ldr w27, [x9, #G_BRICK]
    mov w26, #1
    mov w22, #1
1:  add x9, x19, #IN_CELL
    ldr x10, [x9, w22, uxtw #3]
    ldr w11, [x10, #SK_ITEM]
    ldr x12, [x10, #SK_COMP]
    cmp w11, w27
    ccmp x12, #0, #0, eq
    csel w26, w26, wzr, eq
    add w22, w22, #2
    cmp w22, #9
    b.lo 1b
    cbnz w26, Las_keep
    EDIT
    add x0, sp, #AS_W
    CSTR x1, "minecraft:pot_decorations"
    bl _nbtw_begin
    CSTR x1, "back"
    ldr x2, [x19, #IN_CELL+8]
    bl Lside
    CSTR x1, "front"
    ldr x2, [x19, #IN_CELL+56]
    bl Lside
    CSTR x1, "left"
    ldr x2, [x19, #IN_CELL+24]
    bl Lside
    CSTR x1, "right"
    ldr x2, [x19, #IN_CELL+40]
    bl Lside
    add x0, sp, #AS_W
    bl _nbtw_end
    b Las_edited

; Lside(x1 name, SK*): an item template {components, id} into AS_W. Called with the caller's sp.
Lside:
    add x9, sp, #AS_W
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x9
    mov x20, x2
    mov x0, x19
    bl _nbtw_begin
    ldr x9, [x20, #SK_COMP]
    cbz x9, 1f
    mov x0, x19
    CSTR x1, "components"
    bl _nbtw_begin
    ldr x9, [x20, #SK_COMP]
    mov x0, x19
    add x1, x9, #CM_BYTES+3
    ldr w2, [x9, #CM_LEN]
    sub x2, x2, #4
    bl Lraw
    mov x0, x19
    bl _nbtw_end
1:  ldr w0, [x20, #SK_ITEM]
    bl Litem
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; crafting/repair_item.rs: the remaining uses of both and 5 percent, only curses survive
La_repair:
    ldp x25, x26, [x19, #IN_ST]
    ldr w9, [x25, #SK_ITEM]
    mov w10, #1
    stp w9, w10, [x28]
    mov x0, x25
    bl Lmaxdmg
    mov w22, w0
    mov x0, x26
    bl Lmaxdmg
    mov w23, w0
    cmp w22, w23
    csel w27, w22, w23, gt          ; durability of the result
    ; damages count as 0..max
.irp n, 0, 1
.if \n
    ldr w9, [x26, #SK_DAMAGE]
    mov w10, w23
.else
    ldr w9, [x25, #SK_DAMAGE]
    mov w10, w22
.endif
    cmp w9, #0
    csel w9, wzr, w9, lt
    cmp w9, w10
    csel w9, w10, w9, gt
.if \n
    sub w23, w10, w9
.else
    sub w22, w10, w9
.endif
.endr
    add x9, x22, x23
    mov w10, #5
    umull x10, w27, w10
    mov x11, #100
    udiv x10, x10, x11
    add x9, x9, x10                 ; remaining uses
    sub x9, x27, x9
    cmp x9, #0
    csel x9, xzr, x9, lt
    str w9, [x28, #SK_DAMAGE]
    EDIT
    ldr w0, [x25, #SK_ITEM]
    bl Litem
    ldr w9, [x0, #IT_MAXDMG]
    cmp w9, w27
    b.eq 1f
    add x0, sp, #AS_W
    CSTR x1, "minecraft:max_damage"
    mov w2, w27
    bl _nbtw_int
1:  add x0, sp, #AS_V
    mov x1, x25
    CSTR x2, "minecraft:enchantments"
    bl Lcomp
    mov w22, w0
    add x0, sp, #AS_V2
    mov x1, x26
    CSTR x2, "minecraft:enchantments"
    bl Lcomp
    mov w23, w0
    mov w24, #0                     ; curse number
    mov w27, #0                     ; the compound has been started
2:  ADR x9, rg
    ldr w10, [x9, #G_NCURSE]
    cmp w24, w10
    b.hs 5f
    add x9, x9, #G_CURSES
    ldr x26, [x9, w24, uxtw #3]
    add w24, w24, #1
    add x0, sp, #AS_V
    mov w1, w22
    mov x2, x26
    bl Llevel
    mov w20, w0
    add x0, sp, #AS_V2
    mov w1, w23
    mov x2, x26
    bl Llevel
    cmp w0, w20
    csel w20, w0, w20, gt
    cmp w20, #0
    b.le 2b
    cbnz w27, 3f
    mov w27, #1
    add x0, sp, #AS_W
    CSTR x1, "minecraft:enchantments"
    bl _nbtw_begin
3:  add x0, sp, #AS_W
    mov x1, x26
    mov w2, w20
    bl _nbtw_int
    b 2b
5:  mov x24, #0
    cbz w27, Las_edited
    add x0, sp, #AS_W
    bl _nbtw_end
    b Las_edited

; Llevel(NV *enchantments, w1 its type, x2 name) -> level or 0
Llevel:
    cmp w1, #TAG_COMPOUND
    b.ne 1f
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    mov x1, x0
    add x0, sp, #16
    bl _nbtr_get
    cbz w0, 2f
    add x0, sp, #16
    bl _nbtr_int
2:  ldp x29, x30, [sp], #64
    ret
1:  mov w0, #0
    ret

; x24 = components to start from, AS_W = open edits
Las_edited:
    add x0, sp, #AS_W
    bl _nbtw_end
    mov x0, x24
    add x1, sp, #AS_W
    bl Lapply
    str x0, [x28, #SK_COMP]
    b 1f
Las_keep:
    str x24, [x28, #SK_COMP]
    mov x0, x24
    bl _item_comp_retain
    ; ItemStack.validateStrict: a stack over its limit or used up becomes nothing
1:  mov x0, x28
    bl _item_max
    ldr w9, [x28, #SK_COUNT]
    cmp w9, #0
    b.le 8f
    cmp w9, w0
    b.gt 8f
    ldr w9, [x28, #SK_DAMAGE]
    cbz w9, 7f
    mov x0, x28
    bl Lmaxdmg
    cmp w0, #0
    b.le 7f
    ldr w9, [x28, #SK_DAMAGE]
    cmp w9, w0
    b.lt 7f
    add x0, sp, #AS_V
    mov x1, x28
    CSTR x2, "minecraft:unbreakable"
    bl Lcomp
    cbz w0, 8f
7:  mov w0, #1
    LEAVE
8:  ldr x0, [x28, #SK_COMP]
    bl _item_comp_release
Las_none:
    stp xzr, xzr, [x28]
    stp xzr, xzr, [x28, #16]
    mov w0, #0
    LEAVE

; ================================================================ the crafting grid

; _recipe_match(const SK *grid, w1 width, w2 height, SK *result or NULL) -> recipe index or -1
; The first recipe in pack order that matches (RecipeManager.getRecipeFor). -1 with an empty result
; also when that recipe makes nothing, for example an oversized stack.
FN _recipe_match
    mov w4, #-1
; _recipe_match_hint(grid, w1, w2, result, w4 recipe or -1): the same, trying that recipe first
FN _recipe_match_hint
    ENTER IN_BYTES+SK_SIZE
    mov x19, x3
    mov w22, w4
    cbz x19, 1f
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
1:  mov w3, w2
    mov w2, w1
    mov x1, x0
    mov x0, sp
    bl Linput
    cbz w0, 8f
    ADR x23, rg
    ldr w9, [x23, #G_NREC]
    cmp w22, w9
    b.hs 2f
    mov x0, sp
    mov w1, w22
    bl Lcrafts
    cbnz w0, 5f
2:  ldr x20, [x23, #G_CRAFT]
    ldr w21, [x23, #G_NCRAFT]
3:  cbz w21, 8f
    sub w21, w21, #1
    ldr w22, [x20], #4
    mov x0, sp
    mov w1, w22
    bl Lmatch
    cbz w0, 3b
5:  mov x0, sp
    mov w1, w22
    add x2, sp, #IN_BYTES
    cmp x19, #0
    csel x2, x19, x2, ne
    bl Lassemble
    cbz w0, 8f
    cbnz x19, 6f
    ldr x0, [sp, #IN_BYTES+SK_COMP]
    bl _item_comp_release
6:  mov w0, w22
    b 9f
8:  mov w0, #-1
9:  LEAVE

; Lcrafts(IN*, w1 recipe) -> 1 if it is a crafting-grid recipe and matches
Lcrafts:
    ADR x9, rg
    ldr x10, [x9, #G_RECS]
    mov w11, #RC_SIZE
    umaddl x10, w1, w11, x10
    ldrb w11, [x10, #RC_TYPE]
    cmp w11, #RT_SHAPELESS
    b.ls Lmatch
    ldr x10, [x9, #G_KIND]
    ldrb w11, [x10, w1, uxtw]
    cbnz w11, Lmatch
    mov w0, #0
    ret

; _recipe_test(w0 recipe, const SK *grid, w2 width, w3 height) -> 1 if this one recipe matches the grid
FN _recipe_test
    ENTER IN_BYTES
    mov w19, w0
    ADR x9, rg
    ldr w9, [x9, #G_NREC]
    cmp w19, w9
    b.hs 1f
    mov x0, sp
    bl Linput
    cbz w0, 9f
    mov x0, sp
    mov w1, w19
    bl Lcrafts
    b 9f
1:  mov w0, #0
9:  LEAVE

; _recipe_result(w0 recipe, SK *out) -> 1 or 0: the result as the recipe names it, for the book, the
; stonecutter and furnaces. Special recipes show their plain item.
FN _recipe_result
    stp xzr, xzr, [x1]
    stp xzr, xzr, [x1, #16]
    ADR x9, rg
    ldr w10, [x9, #G_NREC]
    cmp w0, w10
    b.hs 1f
    ldr x10, [x9, #G_RECS]
    mov w11, #RC_SIZE
    umaddl x10, w0, w11, x10
    ldp w11, w12, [x10, #RC_RESULT]
    cbz w11, 1f
    cmp w12, #1
    csinc w12, w12, wzr, hi
    stp w11, w12, [x1]
    ldr x10, [x9, #G_COMP]
    ldr x0, [x10, w0, uxtw #3]
    str x0, [x1, #SK_COMP]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _item_comp_retain
    ldp x29, x30, [sp], #16
    mov w0, #1
    ret
1:  mov w0, #0
    ret

; _recipe_remainders(const SK *grid, w1 cells, w2 recipe, SK *out): what each cell holds after one craft
; besides the rest of its stack (crafting/remainders.rs): the item's own remainder, the patterned banner of
; a duplication, the written book of a cloning. All `cells` stacks of out are written.
FN _recipe_remainders
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x3
    ADR x9, rg
    mov w22, #0                     ; special kind
    ldr w10, [x9, #G_NREC]
    cmp w2, w10
    b.hs 1f
    ldr x10, [x9, #G_KIND]
    ldrb w22, [x10, w2, uxtw]
1:  cbz w20, 9f
    sub w20, w20, #1
    stp xzr, xzr, [x21]
    stp xzr, xzr, [x21, #16]
    ldp w0, w9, [x19]
    cbz w0, 8f
    cmp w9, #0
    b.le 8f
    bl Litem
    ldrh w9, [x0, #IT_REMAINDER]
    cbz w9, 2f
    mov w10, #1
    stp w9, w10, [x21]
    b 8f
2:  cmp w22, #K_BANNER
    b.eq 3f
    cmp w22, #K_BOOK
    b.ne 8f
    mov x0, x19
    bl Lgeneration
    tbnz w0, #31, 8f
    mov w22, #0                     ; only the first book stays
    b 4f
3:  mov x0, x19
    bl Llayers
    cbz w0, 8f
4:  ldp x9, x10, [x19]
    ldp x0, x11, [x19, #16]
    mov w12, #1
    bfi x9, x12, #32, #32           ; one of it
    stp x9, x10, [x21]
    stp x0, x11, [x21, #16]
    bl _item_comp_retain
8:  add x19, x19, #SK_SIZE
    add x21, x21, #SK_SIZE
    b 1b
9:  LEAVE

; ================================================================ cooking, stonecutting, smithing

; _recipe_cook(w0 RT_SMELTING..RT_CAMPFIRE, const SK *in) -> recipe or -1. Constant time.
FN _recipe_cook
    sub w0, w0, #RT_SMELTING
    cmp w0, #3
    b.hi 1f
    ldp w10, w11, [x1]
    cmp w11, #0
    b.le 1f
    ADR x9, rg
    ldr w11, [x9, #G_NITEMS]
    cmp w10, w11
    b.hs 1f
    add x9, x9, #G_COOK
    ldr x9, [x9, w0, uxtw #3]
    ldrh w0, [x9, w10, uxtw #1]
    sub w0, w0, #1
    ret
1:  mov w0, #-1
    ret

; _recipe_fuel(w0 item) -> burn ticks in a plain furnace, 0 = not a fuel. A blast furnace and a smoker burn
; it for half as long at twice the speed (data/minecraft/context_*_provider/cooking).
FN _recipe_fuel
    ADR x9, rg
    ldr w10, [x9, #G_NITEMS]
    cmp w0, w10
    b.hs 1f
    ldr x9, [x9, #G_ITEMS]
    ubfiz x0, x0, #6, #32
    add x9, x9, x0
    ldr w0, [x9, #IT_BURN]
    ret
1:  mov w0, #0
    ret

; _recipe_stonecut(const SK *in, u32 *out, w2 cap) -> how many stonecutting recipes take it. Their indices
; go to out in the order the stonecutter shows them; _recipe_result gives each result.
FN _recipe_stonecut
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x4, x1
    mov w5, w2
    ldp w1, w9, [x0]
    mov w8, #0
    cbz w1, 3f
    cmp w9, #0
    b.le 3f
    ADR x9, rg
    ldr x6, [x9, #G_STONE]
    ldr w7, [x9, #G_NSTONE]
    ldr x2, [x9, #G_RECS]
    ldr x3, [x9, #G_RDATA]
1:  cbz w7, 3f
    sub w7, w7, #1
    ldr w15, [x6], #4
    mov w16, #RC_SIZE
    umaddl x16, w15, w16, x2
    ldr w16, [x16, #RC_ING]
    ldr w0, [x3, w16, uxtw #2]
    bl Ltest
    cbz w0, 1b
    cmp w8, w5
    b.hs 2f
    str w15, [x4, w8, uxtw #2]
2:  add w8, w8, #1
    b 1b
3:  mov w0, w8
    ldp x29, x30, [sp], #16
    ret

; _recipe_smith(const SK *template, const SK *base, const SK *addition, SK *out) -> recipe or -1
; (stations.rs smithing_recipe). An upgrade keeps the base's damage and components; a trim adds
; minecraft:trim. A base that already has that trim gives -1.
FN _recipe_smith
    ENTER 192
    mov x19, x3
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    ; items of the three slots, 0 = empty
.macro SLOT src, dst
    ldp w9, w10, [\src]
    cmp w10, #0
    csel \dst, w9, wzr, gt
.endm
    SLOT x0, w20
    SLOT x1, w21
    SLOT x2, w22
    mov x23, x1
    cbz w21, 8f
    ADR x24, rg
    ldr x25, [x24, #G_SMITH]
    ldr w26, [x24, #G_NSMITH]
1:  cbz w26, 8f
    sub w26, w26, #1
    ldr w27, [x25], #4
    ldr x9, [x24, #G_RECS]
    mov w10, #RC_SIZE
    umaddl x28, w27, w10, x9
    ldr w9, [x28, #RC_ING]
    ldr x10, [x24, #G_RDATA]
    add x2, x10, w9, uxtw #2
    ; an absent ingredient needs an empty slot
.irp n, 0, 1, 2
    ldr w0, [x2, #\n*4]
.if \n == 0
    mov w1, w20
.elseif \n == 1
    mov w1, w21
.else
    mov w1, w22
.endif
    orr w9, w0, w1
    cbz w9, 2f
    cbz w1, 1b
    bl Ltest
    cbz w0, 1b
2:
.endr
    ldrb w9, [x28, #RC_TYPE]
    cmp w9, #RT_SMITHING_TRIM
    b.eq 3f
    ; upgrade
    ldp w9, w10, [x28, #RC_RESULT]
    cmp w10, #1
    csinc w10, w10, wzr, hi
    stp w9, w10, [x19]
    ldr w9, [x23, #SK_DAMAGE]
    str w9, [x19, #SK_DAMAGE]
    ldr x0, [x23, #SK_COMP]
    str x0, [x19, #SK_COMP]
    bl _item_comp_retain
    b 7f
    ; trim: the pattern's id is the word after the ingredients and the component word; the material is
    ; the addition's name up to the first '_' (true for all 11 materials of 26.4.1)
3:  ldr w9, [x28, #RC_ING]
    ldr x10, [x24, #G_RDATA]
    add x10, x10, w9, uxtw #2
    ldr w1, [x10, #16]
    CSTR x0, "minecraft:trim_pattern"
    bl _reg_name
    mov x1, x0
    add x0, sp, #96
    mov x2, #48
    bl _strlcpy
    mov w0, w22
    add x1, sp, #32
    CSTR x2, "_"
    bl Lcut
    add x0, sp, #144
    mov x1, x23
    CSTR x2, "minecraft:trim"
    bl Lcomp
    cbz w0, 5f
    ; already trimmed like this?
    sub sp, sp, #48
    mov x0, sp
    add x1, sp, #192
    CSTR x2, "material"
    bl _nbtr_get
    cbz w0, 4f
    mov x0, sp
    add x1, sp, #48+32
    bl _nbtr_is
    cbz w0, 4f
    mov x0, sp
    add x1, sp, #192
    CSTR x2, "pattern"
    bl _nbtr_get
    cbz w0, 4f
    mov x0, sp
    add x1, sp, #48+96
    bl _nbtr_is
    cbz w0, 4f
    add sp, sp, #48
    b 8f
4:  add sp, sp, #48
5:  ldr x9, [x23]
    mov w10, #1
    bfi x9, x10, #32, #32
    str x9, [x19]
    ldr w9, [x23, #SK_DAMAGE]
    str w9, [x19, #SK_DAMAGE]
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:trim"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "material"
    add x2, sp, #32
    bl _nbtw_string
    mov x0, sp
    CSTR x1, "pattern"
    add x2, sp, #96
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    ldr x0, [x23, #SK_COMP]
    mov x1, sp
    bl Lapply
    str x0, [x19, #SK_COMP]
7:  mov w0, w27
    b 9f
8:  mov w0, #-1
9:  LEAVE

; Lcut(w0 item, x1 buffer of 48 bytes, x2 cstr): the item's name up to the first place where the text
; after "minecraft:" is cstr
Lcut:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x1
    mov x20, x2
    bl Litem
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x21, x0
    mov x1, x20
    bl _strstr
    mov x2, #47
    cbz x0, 1f
    sub x2, x0, x21
    cmp x2, #47
    mov x9, #47
    csel x2, x2, x9, lo
1:  strb wzr, [x19, x2]
    mov x0, x19
    mov x1, x21
    bl _strncpy
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _recipe_find(cstr name) -> index of the recipe with that id, or -1. Slow: for init, commands and loading.
FN _recipe_find
    ENTER
    mov x19, x0
    ADR x20, rg
    ldr x21, [x20, #G_RECS]
    ldr w22, [x20, #G_NREC]
    mov w23, #0
1:  cmp w23, w22
    b.hs 2f
    ldr w0, [x21], #RC_SIZE
    bl _pack_str
    mov x1, x19
    bl _strcmp
    cbz w0, 3f
    add w23, w23, #1
    b 1b
2:  mov w23, #-1
3:  mov w0, w23
    LEAVE

; ================================================================ recipe book

; Lusable(SK*) -> 1 if the book may use the stack: not damaged, enchanted or renamed
; (menu/place.rs usable_for_crafting)
Lusable:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x19, #SK_DAMAGE]
    cmp w9, #0
    b.le 1f
    bl Lmaxdmg
    cmp w0, #0
    b.le 1f
    add x0, sp, #32
    mov x1, x19
    CSTR x2, "minecraft:unbreakable"
    bl Lcomp
    cbz w0, 8f
1:  ldr x9, [x19, #SK_COMP]
    cbz x9, 7f
    add x0, sp, #32
    mov x1, x19
    CSTR x2, "minecraft:custom_name"
    bl Lcomp
    cbnz w0, 8f
    add x0, sp, #32
    mov x1, x19
    CSTR x2, "minecraft:enchantments"
    bl Lcomp
    cmp w0, #TAG_COMPOUND
    b.ne 7f
    ldr x9, [sp, #32+NV_PTR]        ; an empty compound starts with its end tag
    ldrb w9, [x9]
    cbnz w9, 8f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; _recipe_stock_add(SB*, const SK *stacks, w2 count, w3 raw): counts stacks for the book. Zero the SB
; first. raw = 1 takes damaged, enchanted and renamed stacks too (a furnace's own slots).
; SB is SB_BYTES = 520 bytes: u32 n, u32 0, then {u32 item, i32 amount}[64].
FN _recipe_stock_add
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
1:  cbz w21, 9f
    sub w21, w21, #1
    ldp w23, w24, [x20]
    cbz w23, 8f
    cmp w24, #0
    b.le 8f
    cbnz w22, 2f
    mov x0, x20
    bl Lusable
    cbz w0, 8f
2:  mov x0, x20                     ; no stack counts for more than its limit
    bl _item_max
    cmp w24, w0
    csel w24, w24, w0, lt
    ldr w9, [x19, #SB_N]
    add x10, x19, #SB_KEYS
    mov w11, #0
3:  cmp w11, w9
    b.hs 4f
    ldp w12, w13, [x10], #8
    add w11, w11, #1
    cmp w12, w23
    b.ne 3b
    add w13, w13, w24
    str w13, [x10, #-4]
    b 8f
4:  cmp w9, #SB_CAP
    b.hs 8f
    stp w23, w24, [x10]
    add w9, w9, #1
    str w9, [x19, #SB_N]
8:  add x20, x20, #SK_SIZE
    b 1b
9:  LEAVE

; Lplan(PL*, w1 recipe) -> 1, or 0 if the book cannot place it (crafting.rs placement)
Lplan:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    ADR x9, rg
    ldr x10, [x9, #G_RECS]
    mov w11, #RC_SIZE
    umaddl x20, w1, w11, x10
    ldr w10, [x20, #RC_ING]
    ldr x11, [x9, #G_RDATA]
    add x11, x11, w10, uxtw #2
    ldr x10, [x9, #G_KIND]
    ldrb w12, [x10, w1, uxtw]
    ldrb w13, [x20, #RC_TYPE]
    stp xzr, xzr, [x0]
    mov w14, #0                     ; ingredients
    add x15, x0, #PL_WORDS
    add x16, x0, #PL_SLOTS
    mov x19, x0
    cbz w13, 1f
    cmp w13, #RT_SHAPELESS
    b.eq 3f
    cmp w13, #RT_CAMPFIRE
    b.ls 4f
    cmp w12, #K_TRANSMUTE
    b.eq 5f
    cmp w12, #K_DYE
    b.eq 6f
    cmp w12, #K_IMBUE
    b.eq 7f
    b 8f
    ; shaped: its cells, empty ones -1
1:  ldrb w9, [x20, #RC_W]
    ldrb w10, [x20, #RC_H]
    stp w9, w10, [x19, #PL_W]
    mul w9, w9, w10
    str w9, [x19, #PL_NSLOTS]
2:  cbz w9, 81f
    sub w9, w9, #1
    ldr w10, [x11], #4
    mov w12, #-1
    cbz w10, 21f
    mov w12, w14
    str w10, [x15], #4
    add w14, w14, #1
21: str w12, [x16], #4
    b 2b
3:  ldrb w9, [x20, #RC_NING]        ; shapeless: all in order
31: cbz w9, 80f
    sub w9, w9, #1
    ldr w10, [x11], #4
    str w10, [x15], #4
    str w14, [x16], #4
    add w14, w14, #1
    b 31b
4:  mov w9, #1
    b 31b
5:  bl Lbounds                      ; the input, then the most materials
    ldr w10, [x11]
    str w10, [x15], #4
    str w14, [x16], #4
    mov w14, #1
51: ldr w10, [x11, #4]
    str w10, [x15], #4
    str w14, [x16], #4
    add w14, w14, #1
    cmp w14, w1
    b.ls 51b
    b 80f
6:  mov w9, #2
    b 31b
7:  cmp w14, #4                     ; imbue: the source in the middle
    cset w9, ne
    ldr w10, [x11, w9, uxtw #2]
    str w10, [x15], #4
    str w14, [x16], #4
    add w14, w14, #1
    cmp w14, #9
    b.lo 7b
80: str w14, [x19, #PL_NSLOTS]
81: str w14, [x19, #PL_N]
    cmp w14, #0
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; Lpick_init(PK*, const SB*, const PL*): which counted items fit which ingredients
Lpick_init:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w3, [x2, #PL_N]
    stp w3, wzr, [x0, #PK_NI]
    stp xzr, xzr, [x0, #PK_SAT]
    mov x4, x0
    ldr w5, [x1, #SB_N]
    add x6, x1, #SB_KEYS
    mov w7, #0                      ; SB index
1:  cmp w7, w5
    b.hs 9f
    ldp w1, w8, [x6], #8
    cmp w8, #0
    b.le 4f
    mov w15, #0                     ; ingredients it fits
    mov w16, #0
2:  add x17, x2, #PL_WORDS
    ldr w0, [x17, w16, uxtw #2]
    bl Ltest
    lsl w0, w0, w16
    orr w15, w15, w0
    add w16, w16, #1
    cmp w16, w3
    b.lo 2b
    cbz w15, 4f
    ldr w16, [x4, #PK_NT]
    add x17, x4, #PK_ACC
    strh w15, [x17, w16, uxtw #1]
    add x17, x4, #PK_ASG
    strh wzr, [x17, w16, uxtw #1]
    add x17, x4, #PK_AMT
    str w8, [x17, w16, uxtw #2]
    add x17, x4, #PK_IDX
    strb w7, [x17, w16, uxtw]
    add w16, w16, #1
    str w16, [x4, #PK_NT]
4:  add w7, w7, #1
    b 1b
9:  ldp x29, x30, [sp], #16
    ret

; Lpath(PK*, w1 start item) -> 1 with an augmenting path in PK_PATH (Picker::find_path). Leaf: x9-x17.
Lpath:
    add x9, x0, #PK_PATH
    str w1, [x9]
    mov w10, #1                     ; path length
    ldr w11, [x0, #PK_VI]
    ldr x12, [x0, #PK_VT]
    mov x13, #1
    lsl x14, x13, x1
    orr x12, x12, x14
1:  cbz w10, 8f
    sub w14, w10, #1
    ldr w15, [x9, w14, uxtw #2]     ; last node
    tbnz w14, #0, 3f
    ; an item: the first unvisited ingredient it fits and is not assigned to
    add x16, x0, #PK_ACC
    ldrh w16, [x16, w15, uxtw #1]
    add x17, x0, #PK_ASG
    ldrh w17, [x17, w15, uxtw #1]
    bic w16, w16, w17
    bics w16, w16, w11
    b.eq 5f
    rbit w16, w16
    clz w16, w16
    lsl w17, w13, w16
    orr w11, w11, w17
    str w16, [x9, w10, uxtw #2]
    add w10, w10, #1
    b 1b
    ; an ingredient: done if it is free, else the item that holds it
3:  ldr w16, [x0, #PK_SAT]
    lsr w16, w16, w15
    tbz w16, #0, 7f
    ldr w16, [x0, #PK_NT]
    mov w17, #0
4:  cmp w17, w16
    b.hs 5f
    lsr x14, x12, x17
    tbnz x14, #0, 41f
    add x14, x0, #PK_ASG
    ldrh w14, [x14, w17, uxtw #1]
    lsr w14, w14, w15
    tbz w14, #0, 41f
    lsl x14, x13, x17
    orr x12, x12, x14
    str w17, [x9, w10, uxtw #2]
    add w10, w10, #1
    b 1b
41: add w17, w17, #1
    b 4b
5:  sub w10, w10, #1                ; dead end
    b 1b
7:  mov w14, #1
    b 9f
8:  mov w14, #0
9:  str w11, [x0, #PK_VI]
    str x12, [x0, #PK_VT]
    str w10, [x0, #PK_PLEN]
    mov w0, w14
    ret

; Lpick(PK*, w1 amount of each, u8 *out or 0) -> 1 if every ingredient gets that many of one item. out
; gets the SB index for each ingredient. The amounts are as before afterwards. (Picker::try_pick)
Lpick:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w0, #1
    cmp w20, #0
    b.le 9f
    mov w22, #0                     ; satisfied ingredients
1:  str wzr, [x19, #PK_VI]          ; try_assigning_new_item
    str xzr, [x19, #PK_VT]
    mov w23, #0
2:  ldr w9, [x19, #PK_NT]
    cmp w23, w9
    b.hs 5f
    add x9, x19, #PK_AMT
    ldr w9, [x9, w23, uxtw #2]
    cmp w9, w20
    b.lt 3f
    mov x0, x19
    mov w1, w23
    bl Lpath
    cbnz w0, 4f
3:  add w23, w23, #1
    b 2b
    ; found: the first item gives its amount, assignments along the path flip
4:  add x9, x19, #PK_AMT
    ldr w10, [x9, w23, uxtw #2]
    sub w10, w10, w20
    str w10, [x9, w23, uxtw #2]
    ldr w10, [x19, #PK_PLEN]
    sub w10, w10, #1                ; index of the last node, an ingredient
    add x11, x19, #PK_PATH
    ldr w12, [x11, w10, uxtw #2]
    mov w13, #1
    lsl w12, w13, w12
    ldr w14, [x19, #PK_SAT]
    orr w14, w14, w12
    str w14, [x19, #PK_SAT]
    add w22, w22, #1
    add x16, x19, #PK_ASG
    mov w12, #0
41: cmp w12, w10
    b.hs 1b
    add x14, x11, w12, uxtw #2
    ldp w14, w15, [x14]             ; item, ingredient (or the other way round)
    tst w12, #1
    csel w17, w14, w15, eq          ; item
    csel w15, w15, w14, eq          ; ingredient
    lsl w15, w13, w15
    ldrh w14, [x16, w17, uxtw #1]
    eor w14, w14, w15
    strh w14, [x16, w17, uxtw #1]
    add w12, w12, #1
    b 41b
    ; no more paths: hand out the result and undo the assignments
5:  ldr w9, [x19, #PK_NI]
    cmp w22, w9
    cset w0, eq
    str wzr, [x19, #PK_SAT]
    ldr w10, [x19, #PK_NT]
    mov w11, #0                     ; ingredient
6:  cmp w11, w9
    b.hs 9f
    mov w12, #0                     ; item
7:  cmp w12, w10
    b.hs 8f
    add x13, x19, #PK_ASG
    ldrh w14, [x13, w12, uxtw #1]
    lsr w15, w14, w11
    tbz w15, #0, 71f
    mov w15, #1
    lsl w15, w15, w11
    bic w14, w14, w15
    strh w14, [x13, w12, uxtw #1]
    add x13, x19, #PK_AMT
    ldr w14, [x13, w12, uxtw #2]
    add w14, w14, w20
    str w14, [x13, w12, uxtw #2]
    cbz w0, 8f
    cbz x21, 8f
    add x13, x19, #PK_IDX
    ldrb w14, [x13, w12, uxtw]
    strb w14, [x21, w11, uxtw]
    b 8f
71: add w12, w12, #1
    b 7b
8:  add w11, w11, #1
    b 6b
9:  LEAVE

; Lpick_all(PK*) -> how often the recipe can be made at once (Picker::try_pick_all without a cap)
Lpick_all:
    ENTER
    mov x19, x0
    ; upper bound: the scarcest ingredient's best item
    ldp w9, w10, [x19, #PK_NI]
    MOV32 w21, 0x7fffffff
    mov w11, #0
1:  cmp w11, w9
    b.hs 4f
    mov w12, #0
    mov w13, #0
2:  cmp w12, w10
    b.hs 3f
    add x14, x19, #PK_ACC
    ldrh w14, [x14, w12, uxtw #1]
    lsr w14, w14, w11
    tbz w14, #0, 21f
    add x14, x19, #PK_AMT
    ldr w14, [x14, w12, uxtw #2]
    cmp w14, w13
    csel w13, w14, w13, gt
21: add w12, w12, #1
    b 2b
3:  cmp w13, w21
    csel w21, w13, w21, lt
    add w11, w11, #1
    b 1b
4:  add w21, w21, #1                ; first amount that is known to fail
    mov w20, #0
5:  add w22, w20, w21
    lsr w22, w22, #1
    mov x0, x19
    mov w1, w22
    mov x2, #0
    bl Lpick
    cbz w0, 6f
    sub w9, w21, w20
    cmp w9, #1
    b.le 7f
    mov w20, w22
    b 5b
6:  mov w21, w22
    b 5b
7:  mov w0, w22
    LEAVE

; Lfits(const PL*, w1 grid width, w2 grid height) -> 1 if the recipe has room there
Lfits:
    ldp w9, w10, [x0]               ; PL_N, PL_W
    mul w11, w1, w2
    cmp w9, w11
    b.hi 1f
    cmp w10, w1
    b.hi 1f
    ldr w10, [x0, #PL_H]
    cmp w10, w2
    b.hi 1f
    mov w0, #1
    ret
1:  mov w0, #0
    ret

; _recipe_can_craft(const SB*, w1 recipe) -> how often the counted items make it, 0 = not craftable or not
; something the book places
FN _recipe_can_craft
    ENTER PK_BYTES+PL_BYTES
    mov x19, x0
    ADR x9, rg
    ldr w9, [x9, #G_NREC]
    cmp w1, w9
    b.hs 1f
    add x0, sp, #PK_BYTES
    bl Lplan
    cbz w0, 9f
    mov x0, sp
    mov x1, x19
    add x2, sp, #PK_BYTES
    bl Lpick_init
    mov x0, sp
    bl Lpick_all
    b 9f
1:  mov w0, #0
9:  LEAVE

; _recipe_book(const SB*, w1 grid width, w2 grid height, u8 *out) -> recipes: one byte per recipe of the
; pack. 0 = no crafting recipe the book shows for this grid, 1 = shown, 2 = shown and craftable now.
; Tabs and groups follow from RC_CATEGORY and RC_GROUP.
FN _recipe_book
    ENTER PK_BYTES+PL_BYTES
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    ADR x23, rg
    mov x0, x3
    mov w1, #0
    ldr w2, [x23, #G_NREC]
    bl _memset
    ldr x24, [x23, #G_CRAFT]
    ldr w25, [x23, #G_NCRAFT]
1:  cbz w25, 9f
    sub w25, w25, #1
    ldr w26, [x24], #4
    add x0, sp, #PK_BYTES
    mov w1, w26
    bl Lplan
    cbz w0, 1b
    add x0, sp, #PK_BYTES
    mov w1, w20
    mov w2, w21
    bl Lfits
    cbz w0, 1b
    mov x0, sp
    mov x1, x19
    add x2, sp, #PK_BYTES
    bl Lpick_init
    mov w27, #1
    ldr w9, [sp, #PK_NT]
    cbz w9, 2f
    mov x0, sp
    mov w1, #1
    mov x2, #0
    bl Lpick
    add w27, w0, #1
2:  strb w27, [x22, w26, uxtw]
    b 1b
9:  ldr w0, [x23, #G_NREC]
    LEAVE

; Lspace(IV*, const SK*) -> slot with room for more of it, or -1 (menu.rs slot_with_space): the selected
; slot, the offhand, then 0..35
Lspace:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #-2
1:  mov w22, w21
    cmn w21, #2
    b.ne 2f
    ldr w22, [x19, #IV_SELECTED]
    b 3f
2:  cmn w21, #1
    mov w9, #40
    csel w22, w9, w21, eq
3:  add x23, x19, x22, lsl #5
    ldp w9, w24, [x23]
    cbz w9, 5f
    cmp w24, #0
    b.le 5f
    mov x0, x23
    mov x1, x20
    bl _item_same
    cbz w0, 5f
    mov x0, x23
    bl _item_max
    cmp w0, #1
    b.le 5f
    cmp w24, w0
    b.ge 5f
    ldr w9, [x23, #SK_DAMAGE]       ; a damaged item never stacks
    cmp w9, #0
    b.le 4f
    mov x0, x23
    bl Lmaxdmg
    cmp w0, #0
    b.gt 5f
4:  mov w0, w22
    b 9f
5:  add w21, w21, #1
    cmp w21, #36
    b.lt 1b
    mov w0, #-1
9:  LEAVE

; Lput_back(IV*, SK *stack, SK *drops, u32 *ndrops): the whole stack goes into the inventory, the rest to
; drops (menu.rs place_back). The stack is empty afterwards.
Lput_back:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
1:  ldp w9, w23, [x20]
    cbz w9, 9f
    cmp w23, #0
    b.le 9f
    mov x0, x19
    mov x1, x20
    bl Lspace
    tbz w0, #31, 3f
    mov w0, #0                      ; a free slot
2:  add x9, x19, x0, lsl #5
    ldp w10, w11, [x9]
    cbz w10, 4f
    cmp w11, #0
    b.le 4f
    add w0, w0, #1
    cmp w0, #36
    b.lo 2b
    ; no room
    ldr w9, [x22]
    add x10, x21, x9, lsl #5
    add w9, w9, #1
    str w9, [x22]
    ldp x11, x12, [x20]
    stp x11, x12, [x10]
    ldp x11, x12, [x20, #16]
    stp x11, x12, [x10, #16]
    b 8f
    ; onto a stack
3:  add x24, x19, x0, lsl #5
    mov x0, x24
    bl _item_max
    ldr w9, [x24, #SK_COUNT]
    sub w10, w0, w9
    cmp w10, w23
    csel w10, w10, w23, lt
    add w9, w9, w10
    str w9, [x24, #SK_COUNT]
    subs w23, w23, w10
    str w23, [x20, #SK_COUNT]
    b.gt 1b
    ldr x0, [x20, #SK_COMP]
    bl _item_comp_release
    b 8f
    ; into an empty slot, up to its limit
4:  mov x24, x9
    mov x0, x20
    bl _item_max
    ldp x9, x10, [x20]
    ldp x11, x12, [x20, #16]
    stp x9, x10, [x24]
    stp x11, x12, [x24, #16]
    cmp w23, w0
    b.le 8f                         ; all of it, with the component reference
    str w0, [x24, #SK_COUNT]
    sub w23, w23, w0
    str w23, [x20, #SK_COUNT]
    mov x0, x11
    bl _item_comp_retain
    b 1b
8:  stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
9:  LEAVE

; Lclear(IV*, SK *grid, w2 cells, SK *drops, u32 *ndrops)
Lclear:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov x23, x4
1:  cbz w21, 2f
    mov x0, x19
    mov x1, x20
    mov x2, x22
    mov x3, x23
    bl Lput_back
    add x20, x20, #SK_SIZE
    sub w21, w21, #1
    b 1b
2:  LEAVE

; Lroom(IV*, const SK *grid, w2 cells) -> 1 if the inventory can take the grid back (test_clear_grid)
Lroom:
    ENTER 80                        ; {item, count} of up to 9 stacks that need a free slot
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, #0                     ; free slots
    mov w9, #0
1:  add x10, x19, x9, lsl #5
    ldp w11, w12, [x10]
    cmp w11, #0
    ccmp w12, #0, #4, ne
    cinc w22, w22, le
    add w9, w9, #1
    cmp w9, #36
    b.lo 1b
    mov w23, #0                     ; of them needed
2:  cbz w21, 7f
    sub w21, w21, #1
    ldp w24, w25, [x20]
    cbz w24, 6f
    cmp w25, #0
    b.le 6f
    mov x0, x19
    mov x1, x20
    bl Lspace
    tbz w0, #31, 6f
    cmp w23, w22
    b.hi 8f
    mov x26, sp                     ; together with one already listed?
    mov w27, #0
3:  cmp w27, w23
    b.hs 5f
    ldp w9, w28, [x26]
    cmp w9, w24
    b.ne 4f
    mov x0, x20
    bl _item_max
    cmp w28, w0
    b.eq 4f
    add w9, w28, w25
    cmp w9, w0
    b.gt 4f
    str w9, [x26, #4]
    b 6f
4:  add x26, x26, #8
    add w27, w27, #1
    b 3b
5:  cmp w23, w22
    b.hs 8f
    stp w24, w25, [x26]
    add w23, w23, #1
6:  add x20, x20, #SK_SIZE
    b 2b
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lmove(IV*, SK *cell, w2 item, w3 count) -> what is still to move, or -1 if the inventory has no more
; (move_item_to_grid)
Lmove:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, #0
1:  add x24, x19, x23, lsl #5
    ldp w9, w25, [x24]
    cmp w9, w21
    b.ne 2f
    cmp w25, #0
    b.le 2f
    mov x0, x24
    bl Lusable
    cbz w0, 2f
    ldr w9, [x20, #SK_COUNT]
    cmp w9, #0
    b.le 3f
    mov x0, x20
    mov x1, x24
    bl _item_same
    cbnz w0, 3f
2:  add w23, w23, #1
    cmp w23, #36
    b.lo 1b
    mov w0, #-1
    b 9f
3:  cmp w22, w25
    csel w26, w22, w25, lt          ; taken
    ldr w27, [x20, #SK_COUNT]
    cmp w27, #0
    b.gt 5f
    ldp x9, x10, [x24]              ; into the empty cell
    ldp x11, x12, [x24, #16]
    stp x9, x10, [x20]
    stp x11, x12, [x20, #16]
    str w26, [x20, #SK_COUNT]
    cmp w26, w25
    b.eq 6f
    mov x0, x11
    bl _item_comp_retain
    b 7f
5:  add w27, w27, w26
    str w27, [x20, #SK_COUNT]
    cmp w26, w25
    b.ne 7f
    ldr x0, [x24, #SK_COMP]
    bl _item_comp_release
6:  stp xzr, xzr, [x24]             ; the slot is used up
    stp xzr, xzr, [x24, #16]
    b 8f
7:  sub w25, w25, w26
    str w25, [x24, #SK_COUNT]
8:  sub w0, w22, w26
9:  LEAVE

; _recipe_cells(w0 grid width, w1 grid height, w2 recipe width, w3 recipe height, w4 cells, u8 *out)
; -> n: the grid index of each recipe cell (recipe_book.rs place_cells). A recipe smaller than half the grid
; is centred. Halves are compared doubled, so no floats are needed.
FN _recipe_cells
    mov w6, #0                      ; cells placed
    mov w7, #0                      ; grid index
    mov w8, #0                      ; y
    subs w9, w1, w3
    csel w9, wzr, w9, lt
    lsr w9, w9, #1                  ; first row when centred
    lsl w10, w3, #1
    cmp w10, w1
    csel w9, w9, wzr, lo
    subs w10, w0, w2
    csel w10, wzr, w10, lt
    lsr w10, w10, #1                ; first column when centred
    lsl w11, w2, #1
    cmp w11, w0
    csel w10, w10, wzr, lo
    add w11, w10, w2                ; end of the recipe's columns
1:  cmp w8, w1
    b.hs 9f
    cmp w9, w8
    b.ls 2f
    add w7, w7, w0                  ; an empty row above
    add w8, w8, #1
2:  mov w12, #0
3:  cmp w12, w0
    b.hs 6f
    cmp w6, w4
    b.hs 9f
    cmp w12, w10
    b.lo 4f
    cmp w12, w11
    b.hs 5f
    strb w7, [x5, w6, uxtw]
    add w6, w6, #1
4:  add w7, w7, #1
    add w12, w12, #1
    b 3b
5:  sub w13, w0, w12                ; the rest of the row stays empty
    add w7, w7, w13
6:  add w8, w8, #1
    b 1b
9:  mov w0, w6
    ret

; _recipe_place(IV*, SK *grid, w2 width, w3 height, w4 recipe, w5 flags, SK *drops, u32 *ndrops)
; -> 0 nothing done, 1 placed, 2 not enough items: grid cleared, show the recipe as a ghost.
; A click on a recipe of the book (menu/place.rs place_recipe). flags 1 = as many as possible (shift),
; 2 = creative (leftovers may drop). drops takes up to 10 stacks that found no room. A furnace is a 1x1
; grid whose stacks are its three slots; call _be_input_changed afterwards.
; Then look the result up with _recipe_match_hint(.., recipe).
.set PP_PK, 0
.set PP_PL, PK_BYTES
.set PP_SB, PP_PL+PL_BYTES
.set PP_USED, PP_SB+SB_BYTES+8      ; u8[16]
.set PP_CELLS, PP_USED+16           ; u8[16]
.set PP_BYTES, PP_CELLS+16
FN _recipe_place
    ENTER PP_BYTES
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    stp x6, x7, [x29, #160]
    str wzr, [x7]
    ADR x9, rg
    ldr w10, [x9, #G_NREC]
    cmp w23, w10
    b.hs 70f
    ldr x10, [x9, #G_RECS]
    mov w11, #RC_SIZE
    umaddl x10, w23, w11, x10
    ldrb w28, [x10, #RC_TYPE]
    sub w9, w28, #RT_SMELTING
    cmp w9, #RT_CAMPFIRE-RT_SMELTING
    cset w28, ls                    ; a furnace
    add x0, sp, #PP_PL
    mov w1, w23
    bl Lplan
    cbz w0, 70f
    add x0, sp, #PP_PL
    mov w1, w21
    mov w2, w22
    bl Lfits
    cbz w0, 70f
    tbnz w24, #1, 1f
    mov x0, x19
    mov x1, x20
    mul w2, w21, w22
    bl Lroom
    cbz w0, 70f
    ; count the inventory, then the grid
1:  add x0, sp, #PP_SB
    mov w1, #0
    mov x2, #SB_BYTES
    bl _memset
    add x0, sp, #PP_SB
    mov x1, x19
    mov w2, #36
    mov w3, #0
    bl _recipe_stock_add
    add x0, sp, #PP_SB
    mov x1, x20
    mul w2, w21, w22
    mov w9, #3
    cmp w28, #0
    csel w2, w9, w2, ne
    mov w3, w28
    bl _recipe_stock_add
    add x0, sp, #PP_PK
    add x1, sp, #PP_SB
    add x2, sp, #PP_PL
    bl Lpick_init
    add x0, sp, #PP_PK
    mov w1, #1
    mov x2, #0
    bl Lpick
    cbnz w0, 2f
    bl Lpp_clear
    mov w0, #2
    b 90f
2:  ; is the recipe in the grid already?
    cbz w28, 3f
    ldp w1, w9, [x20]
    mov w25, #0
    cbz w1, 4f
    cmp w9, #0
    b.le 4f
    ldr w0, [sp, #PP_PL+PL_WORDS]
    bl Ltest
    mov w25, w0
    b 4f
3:  mov w0, w23
    mov x1, x20
    mov w2, w21
    mov w3, w22
    bl _recipe_test
    mov w25, w0
4:  add x0, sp, #PP_PK
    bl Lpick_all
    mov w26, w0                     ; most sets
    MOV32 w27, 0x7fffffff           ; smallest stack in the grid
    cbz w25, 7f
    mov w10, #0
5:  mul w9, w21, w22
    cmp w10, w9
    b.hs 7f
    add x11, x20, x10, lsl #5
    ldp w12, w13, [x11]
    add w10, w10, #1
    cbz w12, 5b
    cmp w13, #0
    b.le 5b
    cmp w13, w27
    csel w27, w13, w27, lt
    str w10, [sp, #PP_USED]
    str w13, [sp, #PP_USED+4]
    mov x0, x11
    bl _item_max
    ldr w10, [sp, #PP_USED]
    ldr w13, [sp, #PP_USED+4]
    cmp w0, w26
    csel w0, w0, w26, lt
    cmp w0, w13                     ; no room for one more anywhere: nothing to do
    b.le 71f
    b 5b
    ; how many sets
7:  mov w1, w26
    tbnz w24, #0, 8f
    mov w1, #1
    cbz w25, 8f
    MOV32 w9, 0x7fffffff
    cmp w27, w9
    csinc w1, w27, w27, eq          ; one more than there is
8:  mov w26, w1
    add x0, sp, #PP_PK
    add x2, sp, #PP_USED
    bl Lpick
    cbz w0, 71f
    ; never more than the stack size of an item used
    mov w25, w26
    mov w27, #0
9:  ldr w9, [sp, #PP_PL+PL_N]
    cmp w27, w9
    b.hs 10f
    mov w0, w27
    bl Lpp_item
    bl Litem
    ldrh w9, [x0, #IT_MAXSTACK]
    cmp w25, w9
    csel w25, w9, w25, gt
    add w27, w27, #1
    b 9b
10: cmp w25, w26
    b.eq 11f
    add x0, sp, #PP_PK
    mov w1, w25
    add x2, sp, #PP_USED
    bl Lpick
    cbz w0, 71f
11: bl Lpp_clear
    ; lay the items out
    ldr w2, [sp, #PP_PL+PL_W]
    ldr w3, [sp, #PP_PL+PL_H]
    cmp w2, #0
    csel w2, w21, w2, eq
    csel w3, w22, w3, eq
    mov w0, w21
    mov w1, w22
    ldr w4, [sp, #PP_PL+PL_NSLOTS]
    add x5, sp, #PP_CELLS
    bl _recipe_cells
    mov w26, w0
    mov w27, #0
12: cmp w27, w26
    b.hs 15f
    add x9, sp, #PP_PL+PL_SLOTS
    ldr w0, [x9, w27, uxtw #2]
    tbnz w0, #31, 14f
    bl Lpp_item
    mov w28, w0
    mov w3, w25
13: cmp w3, #0
    b.le 14f
    add x9, sp, #PP_CELLS
    ldrb w9, [x9, w27, uxtw]
    add x1, x20, x9, lsl #5
    mov x0, x19
    mov w2, w28
    bl Lmove
    mov w3, w0
    b 13b
14: add w27, w27, #1
    b 12b
15: mov w0, #1
90: ldr w9, [x19, #IV_CHANGED]
    add w9, w9, #1
    str w9, [x19, #IV_CHANGED]
    b 99f
71: mov w0, #1                      ; vanilla answers "placed" without a change here
    b 99f
70: mov w0, #0
99: LEAVE

; Both are called with _recipe_place's sp and registers.
; Lpp_item(w0 ingredient) -> the item picked for it
Lpp_item:
    add x9, sp, #PP_USED
    ldrb w9, [x9, w0, uxtw]
    add x10, sp, #PP_SB+SB_KEYS
    add x10, x10, x9, lsl #3
    ldr w0, [x10]
    ret
; Lpp_clear(): the grid goes back to the inventory; of a furnace the input and the result
Lpp_clear:
    stp x29, x30, [sp, #-16]!
    mov x9, x29
    mov x29, sp
    ldp x3, x4, [x9, #160]
    mov x0, x19
    mov x1, x20
    cbnz w28, 1f
    mul w2, w21, w22
    bl Lclear
    b 2f
1:  mov w2, #1
    bl Lclear
    ldr x9, [sp]                    ; _recipe_place's frame
    ldp x3, x4, [x9, #160]
    mov x0, x19
    add x1, x20, #2*SK_SIZE
    mov w2, #1
    bl Lclear
2:  ldp x29, x30, [sp], #16
    ret
