; The recipe book on a server: its four packets and our two answers.
; Source: horizon-client/src/game/items/recipe_book.rs (remote_recipe_book_add, _remove, _settings,
; remote_ghost_recipe, change_settings, place), horizon-protocol/src/packets/recipes.rs (SlotDisplay,
; RecipeDisplay, RecipeBookAdd, PlaceRecipe), src/ids.rs.
; The four _bw_on_* are listeners of play.s: fn(ctx, const u64 *fields, w2 packet id), MT.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set RB_SIZE, 32                    ; netbuf.s
.set RB_ERR, 16
.set WB_SIZE, 32
.set UI_MENU, 16                    ; screens.s
.set MAX_DEPTH, 32
.set SB_PLACE_RECIPE, 39            ; ids.rs play::serverbound
.set SB_RECIPE_BOOK_CHANGE_SETTINGS, 47
.set NO_ITEM, -1                    ; a result that is no plain item
; fields of one entry of the add packet, layout elem
.set F_ID, 0
.set F_DISPLAY, 8
.set F_DISPLEN, 16
.set F_CATEGORY, 32
.set F_FLAGS, 72

.zerofill __DATA,__bss,bw_out,WB_SIZE,4
.zerofill __DATA,__bss,bw_sk,SK_SIZE,4
.set MAX_REC, 4096                  ; book.s
.zerofill __DATA,__bss,tell,MAX_REC*4,2     ; recipes for the toast of one packet
.zerofill __DATA,__bss,tell_n,4,2
.zerofill __DATA,__bss,told,MAX_REC,4       ; u8 by recipe: 1 it is in there

; without toast.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the first label of a section is never weak
.globl _toast_recipes
.weak_definition _toast_recipes
_toast_recipes:
    ret

.text
.p2align 2

; _bw_on_add: [entries] replace. The recipes whose entries ask for it are told in a toast, each once
FN _bw_on_add
    ENTER
    mov x19, x1
    ADR x9, tell_n
    str wzr, [x9]
    ldr w0, [x19, #24]
    bl _book_srv_begin
    CSTR x0, "v%rov?[#]b"
    ldp x1, x2, [x19, #8]
    ldr w3, [x19]
    ADR x4, entry
    mov x5, #0
    mov x6, #0
    bl _play_each
    ADR x20, tell
    ADR x9, tell_n
    ldr w21, [x9]
    cbz w21, 9f
    ADR x10, told
    mov w11, #0
1:  ldr w9, [x20, w11, uxtw #2]
    strb wzr, [x10, w9, uxtw]
    add w11, w11, #1
    cmp w11, w21
    b.lo 1b
    mov x0, x20
    mov w1, w21
    bl _toast_recipes
9:  LEAVE
entry: ; (ctx, const u64 *fields, w2 index)
    ENTER RB_SIZE
    mov x19, x1
    mov x0, sp
    ldp x1, x2, [x19, #F_DISPLAY]
    bl _nb_init
    mov x0, sp
    bl result
    mov w20, w0
    mov w2, w0
    ldr w0, [x19, #F_ID]
    ldr w1, [x19, #F_CATEGORY]
    ldr w3, [x19, #F_FLAGS]
    bl _book_srv_add
    ldr w9, [x19, #F_FLAGS]         ; RecipeBookAddPacket.Entry: 1 = a notification
    tbz w9, #0, 9f
    mov w2, w0
    ldr w0, [x19, #F_ID]
    mov w1, w20
    bl _book_srv_recipe
    cmp w0, #MAX_REC
    b.hs 9f
    ADR x9, told
    ldrb w10, [x9, w0, uxtw]
    cbnz w10, 9f
    mov w10, #1
    strb w10, [x9, w0, uxtw]
    ADR x9, tell_n
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, tell
    str w0, [x9, w10, uxtw #2]
9:  LEAVE

; _bw_on_remove: [display numbers]
FN _bw_on_remove
    ENTER RB_SIZE
    mov x19, x1
    mov x0, sp
    ldp x1, x2, [x19, #8]
    bl _nb_init
    ldr w20, [x19]
1:  cbz w20, 9f
    sub w20, w20, #1
    mov x0, sp
    bl _nb_varint
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 9f
    bl _book_srv_remove
    b 1b
9:  LEAVE

; _bw_on_settings: open and filter of the four books
FN _bw_on_settings
    ENTER 16
    mov x9, #0
    mov x10, sp
1:  ldr x11, [x1, x9, lsl #3]
    cmp x11, #0
    cset w11, ne
    strb w11, [x10, x9]
    add x9, x9, #1
    cmp x9, #8
    b.lo 1b
    mov x0, sp
    bl _book_srv_settings
    LEAVE

; _bw_on_ghost: container, display. The answer when the server lacks the items for what was asked
FN _bw_on_ghost
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x1]
    bl container
    cmp w0, w9
    b.ne 9f
    bl _book_ghost
9:  ldp x29, x30, [sp], #16
    ret
; container() -> w0: number of the menu on the screen, 0 for the inventory. Clobbers x0, x10 only
container:
    ADR x10, _ui
    ldr x10, [x10, #UI_MENU]
    mov w0, #0
    cbz x10, 1f
    ldr w0, [x10, #MN_KIND]
    cbz w0, 1f                      ; MK_INVENTORY
    ldr w0, [x10, #MN_ID]
1:  ret

; _bw_place(w0 display, w1 1 = as many as possible) -> what _net_send says. For UA_RECIPE
FN _bw_place
    ENTER
    mov w19, w0
    mov w20, w1
    ADR x21, bw_out
    mov x0, x21
    bl _nw_reset
    bl container
    mov w1, w0
    mov x0, x21
    bl _nw_varint
    mov x0, x21
    mov w1, w19
    bl _nw_varint
    mov x0, x21
    mov w1, w20
    bl _nw_bool
    ldp x1, x2, [x21]
    mov w0, #SB_PLACE_RECIPE
    bl _net_send
    LEAVE
; _bw_changed(w0 book 0..3, w1 open, w2 only what can be made) -> what _net_send says. For UA_BOOK
FN _bw_changed
    ENTER
    mov w19, w1
    mov w20, w2
    mov w22, w0
    ADR x21, bw_out
    mov x0, x21
    bl _nw_reset
    mov x0, x21
    mov w1, w22
    bl _nw_varint
    mov x0, x21
    mov w1, w19
    bl _nw_bool
    mov x0, x21
    mov w1, w20
    bl _nw_bool
    ldp x1, x2, [x21]
    mov w0, #SB_RECIPE_BOOK_CHANGE_SETTINGS
    bl _net_send
    LEAVE

; ---------------------------------------------------------------- displays

; result(RB*) -> w0 item a recipe display makes, NO_ITEM when it is not a plain item. Reads up to the result
result:
    ENTER
    mov x19, x0
    bl _nb_varint
    mov w20, #0                     ; slots before the result
    cbz w0, 2f                      ; shapeless
    cmp w0, #1
    b.eq 1f                         ; shaped
    cmp w0, #4
    b.hi 8f
    mov w20, #2                     ; furnace: ingredient, fuel
    b.lo 11f
    mov w20, #3                     ; smithing: template, base, addition
11: cmp w0, #3
    b.ne 3f
    mov w20, #1                     ; stonecutter: input
    b 3f
1:  mov x0, x19
    bl _nb_varint
    mov x0, x19
    bl _nb_varint
2:  mov x0, x19
    bl _nb_list
    mov w20, w0
3:  cbz w20, 4f
    sub w20, w20, #1
    mov x0, x19
    mov w1, #0
    bl slot
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 8f
    b 3b
4:  mov x0, x19
    mov w1, #0
    bl slot
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 8f
    LEAVE
8:  mov w0, #NO_ITEM
    LEAVE

; slot(RB*, w1 depth) -> w0 item or NO_ITEM. A stack counts as its item, a list as its first element
slot:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, #NO_ITEM
    cmp w20, #MAX_DEPTH
    b.hi 7f
    bl _nb_varint
    cmp w0, #10
    b.hi 7f
    ADR x9, slots
    ldrsw x10, [x9, w0, uxtw #2]
    add x9, x9, x10
    br x9
7:  mov x0, x19
    CSTR x1, "slot display"
    bl _nb_fail
8:  mov w0, w21
    LEAVE
.p2align 2
slots:
    .long 8b-slots                  ; empty
    .long 8b-slots                  ; any fuel
    .long s_one-slots               ; with any potion
    .long s_with-slots              ; only with component
    .long s_item-slots
    .long s_stack-slots
    .long s_tag-slots
    .long s_two-slots               ; dyed
    .long s_trim-slots
    .long s_two-slots               ; with remainder
    .long s_list-slots              ; composite
.macro INNER
    mov x0, x19
    add w1, w20, #1
    bl slot
.endm
s_one:
    INNER
    b 8b
s_with:
    INNER
    mov x0, x19
    bl _nb_varint
    b 8b
s_item:
    mov x0, x19
    bl _nb_varint
    mov w21, w0
    b 8b
s_stack:
    ADR x22, bw_sk
    mov x0, x19
    mov x1, x22
    bl _nb_template
    cbz w0, 8b
    ldr w21, [x22, #SK_ITEM]
    mov x0, x22
    bl _item_clear
    b 8b
s_tag:                              ; 0 and a name, or n + 1 and n items
    mov x0, x19
    bl _nb_varint
    cbz w0, 2f
    sub w22, w0, #1
1:  cbz w22, 8b
    sub w22, w22, #1
    mov x0, x19
    bl _nb_varint
    ldr x9, [x19, #RB_ERR]
    cbz x9, 1b
    b 8b
2:  bl name
    b 8b
s_two:
    INNER
    INNER
    b 8b
s_trim:                             ; base, material, pattern: its number + 1, or 0 and the pattern itself
    INNER
    INNER
    mov x0, x19
    bl _nb_varint
    cbnz w0, 8b
    b 7b                            ; written out: nothing after it is needed
s_list:
    mov x0, x19
    bl _nb_list
    mov w22, w0
    mov w23, #0
1:  cmp w23, w22
    b.hs 8b
    INNER
    cmp w23, #0
    csel w21, w0, w21, eq
    add w23, w23, #1
    ldr x9, [x19, #RB_ERR]
    cbz x9, 1b
    b 8b
name:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x0, x19
    mov w1, #32767
    add x2, sp, #16
    bl _nb_str
    ldp x29, x30, [sp], #32
    ret
