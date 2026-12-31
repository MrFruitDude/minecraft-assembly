; Container menus: slot layouts, every click mode and the crafting result, for the kinds that need
; nothing but slots. Ported from reference/horizon/crates/horizon-client/src/menu.rs and menu/click.rs,
; menu/equip_movement.rs, menu/crafting_take.rs, creative.rs. Main thread. Layouts in parity.inc.
;
; Slots point at the stacks where they live (inventory, block entity, the menu's own grid), so close a
; menu before its block entity goes away. Callers never change a slot's stack behind an open crafting
; grid without calling _menu_changed.
;
; What _menu_click returns: -1 for a slot that does not exist (vanilla throws there), else MF_* bits.
.include "macros.inc"
.include "parity.inc"
.include "advance.inc"
.set MF_CHANGED, 1          ; some slot or the carried stack changed
.set MF_FURNACE, 2          ; the furnace's input is another item now: restart cooking
.set MF_EQUIP, 4            ; the player put on or took off armour or the offhand item: equip sound. Not for
                            ; F over another slot: that sets the offhand silently (menu.rs test
                            ; armour_and_off_hand_slots_report_what_is_equipped)
.set MF_CRAFTED, 8          ; a crafting result was taken

; The menu's private part, in the room parity.inc leaves after MN_SLOTS
.set MP_DROPFN, MN_SLOTS + 90*MS_SIZE   ; fn(const SK*, ctx) or 0
.set MP_DROPCTX, MP_DROPFN + 8
.set MP_BE2, MP_DROPFN + 16             ; second half of a double chest, or 0
.set MP_FLAGS, MP_DROPFN + 24           ; u32 MF_* of the click under way
.set MP_TAKEN, MP_DROPFN + 28           ; u32 items taken from a furnace's output
.set MP_RECIPE, MP_DROPFN + 32          ; i32 recipe of the crafting result, -1 none
.set MP_SEEN, MP_DROPFN + 40            ; u64 what a crafter's grid held when its result was worked out
.if MP_SEEN + 8 > MN_SIZE
.error "menu.s: no room for its private part in MN"
.endif

; Stations: work.s fills this table; without it their kinds do not open. The numbers are in work.s too.
.set SLK_WORK, 7                        ; an input, MS_ARG says what it takes
.set SLK_WORKOUT, 8                     ; a result, MS_ARG = WO_* bits
.set WO_SPLIT, 1                        ; it can be taken in parts
.set WO_NOALL, 2                        ; a double click does not collect from it
.set WO_DROP, 4                         ; what a quick move leaves over falls
.set WM_OPEN, 0                         ; fn(MN*, SK *a or 0, w2 n) -> 1 when the kind's slots are laid out
.set WM_PLACE, 8                        ; fn(MN*, const MS*, const SK*) -> may the input take it
.set WM_PICKUP, 16                      ; fn(MN*, const MS*) -> may the result be taken
.set WM_MAX, 24                         ; fn(MN*, const MS*, const SK*) -> how many of it the input holds
.set WM_CHANGED, 32                     ; fn(MN*, const MS*): a station slot's stack changed
.set WM_TAKE, 40                        ; fn(MN*, const MS*): something was taken from the result
.set WM_QUICK, 48                       ; fn(MN*, w1 slot, SK *moving) -> w0 0 no, 1 move to [w1, w2), w3 backwards; 2 done
.set WM_CLOSE, 56                       ; fn(MN*)
.set WM_SYNC, 64                        ; fn(MN*): every tick
.set WM_BYTES, 72
.globl _menu_work
.zerofill __DATA,__common,_menu_work,WM_BYTES,3
; WORK at: calls the table's entry. Only for slots and kinds that exist when the table is filled.
.macro WORK at
    ADR x16, _menu_work
    ldr x16, [x16, #\at]
    blr x16
.endm

; MN_DRAG: bits 0-1 quickcraftStatus, bits 2-3 quickcraftType. MN_DRAGMASK: the slots dragged over.
; MS_ARG of a SLK_NORMAL slot: 1 = refuses shulker boxes.
.set OUTSIDE, -999
.set DISPLAY, 45                        ; the creative picker's own slots come first
.set MAX_AMOUNT, 0x7fffffff

; The merchant's side of a MK_MERCHANT menu, set by villager.s; layout MM_*
.set MM_CHANGED, 0          ; fn(MN*): a payment slot or the result changed
.set MM_PICKUP, 8           ; fn(MN*) -> 1 if the result may be taken
.set MM_TAKE, 16            ; fn(MN*): the result was taken
.set MM_SOUND, 24           ; fn(MN*): the result was taken with Shift
.set MM_CLOSE, 32           ; fn(MN*): the menu is closed
.set MM_VALID, 40           ; fn(const PL*) -> 1 while the merchant is alive and near
.set MM_SIZE, 48
.globl _menu_merchant
.zerofill __DATA,__common,_menu_merchant,MM_SIZE,3
.zerofill __DATA,__bss,display,DISPLAY*SK_SIZE,4  ; the creative picker's stacks: one picker at a time

; MSLOT d, mn, wi: d = &mn->slots[wi]
.macro MSLOT d, mn, i
    add \d, \mn, \i, uxtw #4
    add \d, \d, #MN_SLOTS
.endm
; SLOTSK d, mn, wi: d = the slot's SK*
.macro SLOTSK d, mn, i
    add \d, \mn, \i, uxtw #4
    ldr \d, [\d, #MN_SLOTS+MS_STACK]
.endm
; ISEMPTY sk: Z set when the stack is empty. Clobbers w9, w10.
.macro ISEMPTY sk
    ldp w9, w10, [\sk, #SK_ITEM]
    cmp w10, #0
    ccmp w9, #0, #4, gt
.endm

; MERCH at: calls that function of the merchant with the arguments as they are; w0 = 0 without one
.macro MERCH at
    adrp x9, _menu_merchant@PAGE
    add x9, x9, _menu_merchant@PAGEOFF
    ldr x9, [x9, #\at]
    adr x10, Lnobody
    cmp x9, #0
    csel x9, x10, x9, eq
    blr x9
.endm
Lnobody:
    mov w0, #0
    ret


; without mountmenu.s, in a module's own test
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _mmenu_lay, _mmenu_place, _mmenu_quick, _mmenu_changed, _bdl_click
    .globl \f
    .weak_definition \f
\f:
    mov w0, #0
    ret
.endr
.text
.p2align 2

; ---------------------------------------------------------------- layouts

; grid(MN*, SK *first, w2 slot kind | arg << 8, w3 columns, w4 rows, w5 x, w6 y): appends slots
Lgrid:
    ldr w7, [x0, #MN_NSLOTS]
    mov w9, #0                      ; row
1:  cmp w9, w4
    b.hs 4f
    mov w10, #0
2:  cmp w10, w3
    b.hs 3f
    MSLOT x11, x0, w7
    str x1, [x11, #MS_STACK]
    strh w2, [x11, #MS_KIND]
    mov w12, #18
    madd w13, w10, w12, w5
    strh w13, [x11, #MS_X]
    madd w13, w9, w12, w6
    strh w13, [x11, #MS_Y]
    add x1, x1, #SK_SIZE
    add w7, w7, #1
    add w10, w10, #1
    b 2b
3:  add w9, w9, #1
    b 1b
4:  str w7, [x0, #MN_NSLOTS]
    ret
.macro GRID mn, first, kind, cols, rows, x, y
    mov x0, \mn
    mov x1, \first
    mov w2, #\kind
    mov w3, \cols
    mov w4, \rows
    mov w5, #\x
    mov w6, \y
    bl Lgrid
.endm

; player(MN*, w1 y of the main rows): inventory slots 9..35, then the hotbar 58 pixels lower
Lplayer:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, w1
    ldr x9, [x19, #MN_INV]
    add x9, x9, #9*SK_SIZE
    GRID x19, x9, SLK_NORMAL, #9, #3, 8, w20
    ldr x9, [x19, #MN_INV]
    add w10, w20, #58
    GRID x19, x9, SLK_NORMAL, #9, #1, 8, w10
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _menu_open(MN*, w1 MK_*, IV*, BE* or NULL, LVL*) -> 1, or 0 when the kind is not one of these or its
; container is missing or has too few slots. MN's old contents are not looked at: close the menu that
; was in it first. Afterwards set MN_FLAGS (1 = creative player), MN_ID and, without a block entity,
; MN_POS, and call _menu_set_drop.
FN _menu_open
    mov x7, x4
    mov x9, x3
    mov x3, #0
    mov w4, #0
    mov x5, #0
    mov w6, #0
    cbz x9, 1f
    add x3, x9, #BE_ITEMS
    ldr w4, [x9, #BE_NITEMS]
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x9, [sp, #16]
    bl _menu_open_items
    ldp x10, x9, [sp, #16]
    cbz w0, 2f
    cbz x9, 2f
    str x9, [x10, #MN_BE]
    ldr x11, [x9, #BE_POS]
    ldr w12, [x9, #BE_POS+8]
    str x11, [x10, #MN_POS]
    str w12, [x10, #MN_POS+8]
2:  ldp x29, x30, [sp], #32
    ret

; _menu_open_pair(MN*, IV*, BE *first, BE *second, LVL*) -> 1 or 0: a double chest, first half on top
FN _menu_open_pair
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    str x3, [sp, #32]
    mov x7, x4
    mov x9, x2
    mov x2, x1
    mov w1, #MK_CHEST
    add x5, x3, #BE_ITEMS
    ldr w6, [x3, #BE_NITEMS]
    add x3, x9, #BE_ITEMS
    ldr w4, [x9, #BE_NITEMS]
    bl _menu_open_items
    ldp x10, x9, [sp, #16]
    ldr x11, [sp, #32]
    cbz w0, 1f
    str x9, [x10, #MN_BE]
    str x11, [x10, #MP_BE2]
    ldr x11, [x9, #BE_POS]
    ldr w12, [x9, #BE_POS+8]
    str x11, [x10, #MN_POS]
    str w12, [x10, #MN_POS+8]
1:  ldp x29, x30, [sp], #48
    ret

; _menu_open_items(MN*, w1 MK_*, IV*, SK *a, w4 na, SK *b, w6 nb, LVL*) -> 1 or 0. The container's slots
; are the na stacks at a, then the nb stacks at b: for ender chests, chest minecarts and containers of
; a server, which have no block entity here.
; Slot order: menu.rs Menu::new. Positions: game/interface/inventory_slots.rs.
FN _menu_open_items
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    mov w23, w4
    mov x24, x5
    mov w25, w6
    mov x26, x7
    mov x1, #MN_SIZE
    bl _bzero
    str w20, [x19, #MN_KIND]
    str x21, [x19, #MN_INV]
    str x26, [x19, #MN_LEVEL]
    mov w9, #-1
    str w9, [x19, #MP_RECIPE]
    add x27, x19, #MN_CRAFT
    cmp w20, #MK_CREATIVE
    b.eq 20f
    cmp w20, #MK_MERCHANT
    b.eq 17f
    cmp w20, #MK_CRAFTER
    b.eq 18f
    cmp w20, #MK_LECTERN
    b.eq 21f
    cmp w20, #MK_SHULKER
    b.hi 30f
    adr x9, 1f
    ldrsw x10, [x9, w20, uxtw #2]
    add x9, x9, x10
    br x9
    .p2align 2
1:  .long 10f-1b, 11f-1b, 12f-1b, 13f-1b, 13f-1b, 13f-1b, 14f-1b, 15f-1b, 16f-1b

10: ; inventory: result, 2x2 grid, head to feet, main, hotbar, offhand
    GRID x19, x27, SLK_RESULT, #1, #1, 154, #28
    add x9, x27, #SK_SIZE
    GRID x19, x9, SLK_NORMAL, #2, #2, 98, #18
    mov w28, #0
2:  mov w9, #39                     ; IV slots 39..36, IT_EQSLOT 4..1
    sub w9, w9, w28
    lsl w9, w9, #5
    add x1, x21, x9
    mov w9, #4
    sub w9, w9, w28
    mov w2, #SLK_ARMOR
    orr w2, w2, w9, lsl #8
    mov x0, x19
    mov w3, #1
    mov w4, #1
    mov w5, #8
    mov w9, #18
    mov w10, #8
    madd w6, w28, w9, w10
    bl Lgrid
    add w28, w28, #1
    cmp w28, #4
    b.lo 2b
    mov x0, x19
    mov w1, #84
    bl Lplayer
    add x9, x21, #40*SK_SIZE
    GRID x19, x9, SLK_OFFHAND, #1, #1, 77, #62
    b 7f

11: ; crafting table: result, 3x3 grid
    GRID x19, x27, SLK_RESULT, #1, #1, 124, #35
    add x9, x27, #SK_SIZE
    GRID x19, x9, SLK_NORMAL, #3, #3, 30, #17
    mov w1, #84
    b 6f

12: ; chest: 1 to 6 rows, taken from both halves together
    mov w9, #9
    udiv w23, w23, w9
    udiv w25, w25, w9
    add w28, w23, w25
    sub w9, w28, #1
    cmp w9, #6
    b.hs 8f
    str w28, [x19, #MN_DATA]
    GRID x19, x22, SLK_NORMAL, #9, w23, 8, #18
    mov w9, #18
    madd w10, w23, w9, w9
    GRID x19, x24, SLK_NORMAL, #9, w25, 8, w10
    mov w9, #18                     ; 84 + 1 + (rows - 3) * 18
    mov w10, #31
    madd w1, w28, w9, w10
    b 6f

13: ; furnaces: input, fuel, output
    cmp w23, #3
    b.lo 8f
    GRID x19, x22, SLK_NORMAL, #1, #1, 56, #17
    add x9, x22, #SK_SIZE
    GRID x19, x9, SLK_FUEL, #1, #1, 56, #53
    add x9, x22, #2*SK_SIZE
    GRID x19, x9, SLK_FURNACE_OUT, #1, #1, 116, #35
    mov w1, #84
    b 6f

14: ; dispenser and dropper
    cmp w23, #9
    b.lo 8f
    GRID x19, x22, SLK_NORMAL, #3, #3, 62, #17
    mov w1, #84
    b 6f

15: ; hopper
    cmp w23, #5
    b.lo 8f
    GRID x19, x22, SLK_NORMAL, #5, #1, 44, #20
    mov w1, #51
    b 6f

16: ; shulker box
    cmp w23, #27
    b.lo 8f
    GRID x19, x22, SLK_NORMAL | 1 << 8, #9, #3, 8, #18
    mov w1, #84
    b 6f

21: ; lectern: the screen shows the book itself
    cbz w23, 8f
    GRID x19, x22, SLK_LOCKED, #1, #1, 0, #0
    b 7f

18: ; crafter: the grid is the block's, the result behind the player's slots only shows what it would make
    cmp w23, #9
    b.lo 8f
    GRID x19, x22, SLK_NORMAL, #3, #3, 26, #17
    mov x0, x19
    mov w1, #84
    bl Lplayer
    GRID x19, x27, SLK_LOCKED, #1, #1, 134, #35
    mov x9, #-1
    str x9, [x19, #MP_SEEN]
    b 7f

17: ; merchant: two payments, the result, the inventory 100 pixels further right than elsewhere
    add x9, x27, #SK_SIZE
    GRID x19, x9, SLK_NORMAL, #1, #1, 136, #37
    add x9, x27, #2*SK_SIZE
    GRID x19, x9, SLK_NORMAL, #1, #1, 162, #37
    GRID x19, x27, SLK_RESULT, #1, #1, 220, #37
    add x9, x21, #9*SK_SIZE
    GRID x19, x9, SLK_NORMAL, #9, #3, 108, #84
    GRID x19, x21, SLK_NORMAL, #9, #1, 108, #142
    b 7f
6:  mov x0, x19
    bl Lplayer
7:  mov x0, x19
    bl _menu_changed
    mov w0, #1
    b 9f

20: ; creative picker: 45 display slots, then the hotbar
    ADR x22, display
    GRID x19, x22, SLK_LOCKED, #9, #5, 9, #18
    GRID x19, x21, SLK_NORMAL, #9, #1, 9, #112
    mov w9, #1
    str w9, [x19, #MN_FLAGS]
    b 7b

30: cmp w20, #MK_MOUNT
    b.ne 31f
    mov x0, x19
    mov x1, x22
    bl _mmenu_lay
    cbnz w0, 7b
    b 8f
31: ; stations
    ADR x9, _menu_work
    ldr x9, [x9, #WM_OPEN]
    cbz x9, 8f
    mov x0, x19
    mov x1, x22
    mov w2, w23
    blr x9
    cbnz w0, 7b
8:  str wzr, [x19, #MN_NSLOTS]
    mov w0, #0
9:  LEAVE

; _menu_creative_layout(MN*): moves an open MK_INVENTORY menu's slots to where the creative screen's
; survival tab shows them. The result and the grid go off screen. game/interface/creative_screen.rs
FN _menu_creative_layout
    mov w9, #0
1:  MSLOT x10, x0, w9
    cmp w9, #5
    b.hs 2f
    mov w11, #-2000
    mov w12, #-2000
    b 5f
2:  cmp w9, #9
    b.hs 3f
    sub w13, w9, #5                 ; armour: 54 + k/2*54, 6 + k%2*27
    lsr w11, w13, #1
    and w12, w13, #1
    mov w14, #54
    madd w11, w11, w14, w14
    mov w14, #27
    mov w15, #6
    madd w12, w12, w14, w15
    b 5f
3:  mov w11, #35
    mov w12, #20
    cmp w9, #45
    b.eq 5f
    sub w13, w9, #9                 ; main at 54, hotbar at 112
    mov w14, #9
    udiv w12, w13, w14
    msub w11, w12, w14, w13
    mov w15, #18
    madd w11, w11, w15, w14
    mov w14, #54
    cmp w12, #3
    madd w12, w12, w15, w14
    mov w14, #112
    csel w12, w14, w12, eq
5:  strh w11, [x10, #MS_X]
    strh w12, [x10, #MS_Y]
    add w9, w9, #1
    cmp w9, #46
    b.lo 1b
    ret

; _menu_creative_fill(MN*, const SK *stacks, w2 n): what the picker's 45 slots show; the rest are empty
FN _menu_creative_fill
    ENTER
    mov x19, x1
    mov w20, w2
    ADR x21, display
    mov w22, #0
1:  mov x0, x21
    cmp w22, w20
    b.hs 2f
    mov x1, x19
    bl _item_copy
    b 3f
2:  bl _item_clear
3:  add x19, x19, #SK_SIZE
    add x21, x21, #SK_SIZE
    add w22, w22, #1
    cmp w22, #DISPLAY
    b.lo 1b
    LEAVE

; _menu_set_drop(MN*, fn, ctx): fn(const SK*, ctx) is called for every stack a click throws into the
; world. It borrows the stack: keep it with _item_copy. Without one, thrown items are gone.
FN _menu_set_drop
    str x1, [x0, #MP_DROPFN]
    str x2, [x0, #MP_DROPCTX]
    ret

; _menu_taken(MN*) -> items taken from the furnace's output since the last call, for its experience
FN _menu_taken
    ldr w9, [x0, #MP_TAKEN]
    str wzr, [x0, #MP_TAKEN]
    mov w0, w9
    ret

; _menu_recipe(MN*) -> index of the recipe behind the crafting result, or -1
FN _menu_recipe
    ldr w0, [x0, #MP_RECIPE]
    ret

; _menu_close(MN*, fn drop, ctx): the carried stack, then the crafting grid's, go back into the
; inventory; drop(const SK*, ctx) gets what does not fit. vanilla AbstractContainerMenu.removed and
; clearContainer: game/network/lan_crafting.rs lan_crafting_removed
FN _menu_close
    ENTER
    mov x19, x0
    bl _menu_set_drop
    str wzr, [x19, #MN_DRAG]
    mov x0, x19
    add x1, x19, #MN_CARRIED
    bl Lgive_back
    mov x0, x19
    bl Lsize
    mul w21, w0, w0
    ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_MERCHANT
    mov w9, #2
    csel w21, w9, w21, eq
    add x20, x19, #MN_CRAFT+SK_SIZE
1:  cbz w21, 2f
    mov x0, x19
    mov x1, x20
    bl Lgive_back
    add x20, x20, #SK_SIZE
    sub w21, w21, #1
    b 1b
2:  ldr w9, [x19, #MN_NSLOTS]
    cbz w9, 4f
    ldrb w9, [x19, #MN_SLOTS+MS_KIND]
    cmp w9, #SLK_WORK
    b.ne 4f
    mov x0, x19
    WORK WM_CLOSE
4:  add x0, x19, #MN_CRAFT
    bl _item_clear
    ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_CREATIVE
    b.ne 3f
    mov x0, x19
    mov x1, #0
    mov w2, #0
    bl _menu_creative_fill
3:  ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_MERCHANT
    b.ne 4f
    mov x0, x19
    MERCH MM_CLOSE
4:  str wzr, [x19, #MN_NSLOTS]
    str xzr, [x19, #MN_BE]
    str xzr, [x19, #MP_BE2]
    LEAVE

; ---------------------------------------------------------------- slots

; For work.s: grid, player, set, move_to, give, give_back and drop, as described there
FN _menu_grid
    b Lgrid
FN _menu_player
    b Lplayer
FN _menu_set
    b Lset
FN _menu_give
    b Lgive
FN _menu_give_back
    b Lgive_back
FN _menu_drop
    b Ldrop

; size(MN*) -> width of its crafting grid, 0 = none. Leaf.
Lsize:
    ldr w9, [x0, #MN_KIND]
    mov w0, #0
    cmp w9, #MK_INVENTORY
    b.ne 1f
    mov w0, #2
1:  cmp w9, #MK_CRAFTING
    b.ne 2f
    mov w0, #3
2:  ret

; mark(MN*, const SK*): notes that a stack changed where it lives. Leaf, clobbers x9-x11.
Lmark:
    ldr w9, [x0, #MP_FLAGS]
    orr w9, w9, #MF_CHANGED
    str w9, [x0, #MP_FLAGS]
    ldr x9, [x0, #MN_INV]
    sub x10, x1, x9
    cmp x10, #IV_N*SK_SIZE
    b.hs 1f
    ldr w10, [x9, #IV_CHANGED]
    add w10, w10, #1
    str w10, [x9, #IV_CHANGED]
    ret
1:  sub x10, x1, x0                 ; the menu's own: carried and grid
    cmp x10, #MN_SIZE
    b.lo 3f
    ldr x9, [x0, #MP_BE2]
    cbz x9, 2f
    ldr w11, [x9, #BE_NITEMS]
    lsl x11, x11, #5
    sub x10, x1, x9
    sub x10, x10, #BE_ITEMS
    cmp x10, x11
    b.lo 4f
2:  ldr x9, [x0, #MN_BE]
    cbz x9, 3f
4:  ldr w10, [x9, #BE_FLAGS]
    orr w10, w10, #1
    str w10, [x9, #BE_FLAGS]
3:  ret

; drop(MN*, SK*): hands the stack to the drop callback and empties it
Ldrop:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ISEMPTY x1
    b.eq 1f
    ldr x9, [x0, #MP_DROPFN]
    ldr x10, [x0, #MP_DROPCTX]
    cbz x9, 1f
    mov x0, x1
    mov x1, x10
    blr x9
1:  ldr x0, [sp, #16]
    bl _item_clear
    ldp x29, x30, [sp], #32
    ret

; give(MN*, SK*): into the player's inventory; the rest is dropped, or gone for a creative player.
; give_back: the same for a closing menu, where creative players drop the rest too
; (game/network/lan_crafting.rs place_back). The stack ends empty.
Lgive_back:
    mov w2, #0
    b 1f
Lgive:
    ldr w2, [x0, #MN_FLAGS]
    and w2, w2, #1
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr x0, [x0, #MN_INV]
    bl _inv_give
    ldp x0, x1, [sp, #16]
    bl Ldrop
    ldp x29, x30, [sp], #32
    ret

; bucket(const SK*) -> 1 for minecraft:bucket
Lbucket:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    CSTR x1, "minecraft:bucket"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret

; shulker(const SK*) -> 1 if it places a shulker box (menu/container_items.rs)
Lshulker:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    ldrh w9, [x0, #IT_BLOCK]
    mov w0, #0
    cbz w9, 1f
    str x9, [sp, #16]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr x9, [sp, #16]
    sub x9, x9, #1
    add x0, x0, x9, lsl #6          ; BK_SIZE
    ldr w0, [x0, #BK_CLASS]
    bl _pack_str
    CSTR x1, "ShulkerBoxBlock"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
1:  ldp x29, x30, [sp], #32
    ret
.if BK_SIZE != 64
.error "menu.s: BK_SIZE changed"
.endif

; may_place(MN*, w1 slot, const SK*) -> 1 or 0: Slot.mayPlace
Lmay_place:
    ENTER
    mov x19, x2
    MSLOT x9, x0, w1
    ldrb w10, [x9, #MS_KIND]
    ldrb w20, [x9, #MS_ARG]
    cmp w10, #SLK_FUEL
    b.eq 3f
    cmp w10, #SLK_ARMOR
    b.eq 2f
    cmp w10, #SLK_NORMAL
    b.eq 1f
    cmp w10, #SLK_OFFHAND
    b.eq 7f
    cmp w10, #SLK_MOUNT
    b.eq 4f
    cmp w10, #SLK_WORK
    b.ne 8f                         ; result, furnace output, locked
    mov x1, x9
    WORK WM_PLACE
    b 9f
1:  ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_CRAFTER
    b.ne 11f
    cmp w1, #9
    b.hs 7f
    add x9, x0, #MN_DATA            ; CrafterSlot.mayPlace: not while it is switched off
    ldr w9, [x9, w1, uxtw #2]
    cmp w9, #1
    cset w0, ne
    b 9f
11: cbz w20, 7f
    mov x0, x19
    bl Lshulker
    eor w0, w0, #1
    b 9f
2:  mov x0, x19
    bl _item_eqslot
    cmp w0, w20
    csel w0, w1, wzr, eq
    b 9f
4:  mov x1, x9
    bl _mmenu_place
    b 9f
3:  mov x0, x19
    bl _item_fuel
    cmp w0, #0
    b.gt 7f
    mov x0, x19
    bl Lbucket
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; may_pickup(MN*, w1 slot) -> 1 or 0: Slot.mayPickup. A cursed armour piece stays on, except for a
; creative player. The curse is known by name: the pack has no enchantment effects.
Lmay_pickup:
    MSLOT x9, x0, w1
    ldrb w10, [x9, #MS_KIND]
    cmp w10, #SLK_WORKOUT
    b.eq 3f
    cmp w10, #SLK_ARMOR
    b.ne 2f
    ldr w10, [x0, #MN_FLAGS]
    tbnz w10, #0, 1f
    ldr x0, [x9, #MS_STACK]
    ldr x9, [x0, #SK_COMP]
    cbz x9, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, "minecraft:binding_curse"
    bl _item_ench_level
    cmp w0, #0
    cset w0, le
    ldp x29, x30, [sp], #16
    ret
2:  ldr w11, [x0, #MN_KIND]
    cmp w10, #SLK_LOCKED            ; NonInteractiveResultSlot, and what this animal does not have
    ccmp w11, #MK_CRAFTER, #0, eq
    b.eq 4f
    cmp w10, #SLK_LOCKED
    ccmp w11, #MK_MOUNT, #0, eq
    b.eq 4f
    cmp w10, #SLK_RESULT
    ccmp w11, #MK_MERCHANT, #0, eq
    b.ne 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    MERCH MM_PICKUP
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #1
    ret
4:  mov w0, #0
    ret
3:  mov x1, x9
    ADR x16, _menu_work
    ldr x16, [x16, #WM_PICKUP]
    br x16

; slot_max(MN*, w1 slot, const SK*) -> how many of the stack's item it holds: Slot.getMaxStackSize
Lslot_max:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    MSLOT x9, x0, w1
    ldrb w10, [x9, #MS_KIND]
    cmp w10, #SLK_ARMOR
    b.eq 1f
    cmp w10, #SLK_MOUNT
    b.eq 1f
    cmp w10, #SLK_WORK
    b.eq 4f
    cmp w10, #SLK_FUEL
    b.ne 2f
    mov x0, x2
    bl Lbucket
    cbz w0, 2f
1:  mov w0, #1
    b 3f
4:  mov x1, x9
    WORK WM_MAX
    b 3f
2:  ldr x0, [sp, #16]
    bl _item_max
3:  ldp x29, x30, [sp], #32
    ret

; replaceable(MN*, w1 slot, const SK*) -> 1 if the slot is empty or holds the same item, not
; overfull: click.rs quick_replace (canItemQuickReplace)
Lreplaceable:
    ENTER
    mov x19, x2
    SLOTSK x20, x0, w1
    ISEMPTY x20
    mov w0, #1
    b.eq 9f
    mov x0, x20
    mov x1, x19
    bl _item_same
    cbz w0, 9f
    mov x0, x19
    bl _item_max
    ldr w9, [x20, #SK_COUNT]
    cmp w9, w0
    cset w0, le
9:  LEAVE

; recompute(MN*): the crafting result for what is in the grid
Lrecompute:
    ENTER
    mov x19, x0
    bl Lsize
    cbz w0, 9f
    mov w20, w0
    add x21, x19, #MN_CRAFT
    mov x0, x21
    bl _item_clear
    add x0, x21, #SK_SIZE
    mov w1, w20
    mov w2, w20
    mov x3, x21
    bl _recipe_match
    str w0, [x19, #MP_RECIPE]
    tbz w0, #31, 9f
    mov x0, x21
    bl _item_clear
9:  LEAVE

; touched(MN*, w1 slot): after a slot's stack changed: mark it, and a grid slot renews the result
Ltouched:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    MSLOT x9, x0, w1
    ldrb w10, [x9, #MS_KIND]
    cmp w10, #SLK_WORK
    b.hs 3f
    SLOTSK x1, x0, w1
    str x1, [sp, #24]
    bl Lmark
    ldp x0, x1, [sp, #16]
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_MERCHANT
    b.eq 2f
    cmp w9, #MK_CRAFTER
    b.eq 4f
    sub x9, x1, x0
    sub x9, x9, #MN_CRAFT+SK_SIZE
    cmp x9, #9*SK_SIZE
    b.hs 1f
    bl Lrecompute
1:  ldp x29, x30, [sp], #32
    ret
2:  sub x9, x1, x0                  ; MerchantContainer.setChanged: its slots, the result too
    sub x9, x9, #MN_CRAFT
    cmp x9, #3*SK_SIZE
    b.hs 1b
    MERCH MM_CHANGED
    b 1b
4:  bl Lcrafter
    b 1b
3:  str x9, [sp, #24]
    ldr x1, [x9, #MS_STACK]
    bl Lmark
    ldp x0, x1, [sp, #16]
    ldrb w9, [x1, #MS_KIND]
    cmp w9, #SLK_MOUNT
    b.ne 5f
    bl _mmenu_changed
    b 1b
5:
    WORK WM_CHANGED
    b 1b

; _menu_touched(MN*, w1 slot): call after changing a slot's stack where it lives, in an open menu
FN _menu_touched
    b Ltouched
; what bundle.s asks a slot, as described at the L names
FN _menu_safe_take
    b Lsafe_take
FN _menu_safe_insert
    b Lsafe_insert
FN _menu_may_pickup
    b Lmay_pickup
FN _menu_may_place
    b Lmay_place
FN _menu_shulker
    b Lshulker
; _menu_move_to(MN*, SK*, w2 first, w3 end, w4 backwards) -> 1 if anything moved into those slots
FN _menu_move_to
    b Lmove_to

; set(MN*, w1 slot, SK*): Slot.setByPlayer. Moves the stack in; the old one is released. A container
; cuts it to the item's stack size, as BaseContainerBlockEntity.setItem does.
Lset:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x0, x21
    bl _item_tidy
    MSLOT x23, x19, w20
    ldr x22, [x23, #MS_STACK]
    ldrb w9, [x23, #MS_KIND]
    cmp w9, #SLK_ARMOR
    b.eq 1f
    cmp w9, #SLK_OFFHAND
    b.ne 2f
1:  mov x0, x22
    mov x1, x21
    bl _item_same
    cbnz w0, 2f
    ldr w9, [x19, #MP_FLAGS]
    orr w9, w9, #MF_EQUIP
    str w9, [x19, #MP_FLAGS]
2:  ldr x9, [x19, #MN_INV]
    sub x9, x22, x9
    cmp x9, #IV_N*SK_SIZE
    b.lo 3f
    ldrb w9, [x23, #MS_KIND]
    cmp w9, #SLK_WORK               ; an input cuts it too, a result does not
    b.eq 4f
    sub x9, x22, x19
    cmp x9, #MN_SIZE
    b.lo 3f
4:  ISEMPTY x21
    b.eq 3f
    mov x0, x21
    bl _item_max
    ldr w9, [x21, #SK_COUNT]
    cmp w9, w0
    csel w9, w9, w0, lt
    str w9, [x21, #SK_COUNT]
3:  mov x0, x22
    mov x1, x21
    bl _item_move
    mov x0, x19
    mov w1, w20
    bl Ltouched
    LEAVE

; set_empty(MN*, w1 slot): Slot.setByPlayer(EMPTY)
Lset_empty:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    add x2, sp, #16
    bl Lset
    ldp x29, x30, [sp], #48
    ret

; try_remove(MN*, w1 slot, w2 amount, w3 most, SK *out) -> 1 if out got something: Slot.tryRemove.
; out must be empty. A slot that would not take its stack back gives all of it or nothing, and a
; crafting result always gives all of it.
Ltry_remove:
    ENTER
    mov x19, x0
    mov w20, w1
    cmp w2, w3
    csel w21, w2, w3, lt
    mov w22, w3
    mov x23, x4
    SLOTSK x24, x19, w20
    ISEMPTY x24
    b.eq 8f
    bl Lmay_pickup
    cbz w0, 9f
    ldr w9, [x24, #SK_COUNT]
    cmp w22, w9
    b.ge 1f
    mov x0, x19
    mov w1, w20
    mov x2, x24
    bl Lmay_place
    cbz w0, 9f
1:  MSLOT x25, x19, w20
    ldrb w10, [x25, #MS_ARG]
    ldrb w25, [x25, #MS_KIND]
    ldr w9, [x24, #SK_COUNT]
    cmp w25, #SLK_WORKOUT
    b.ne 4f
    tst w10, #WO_SPLIT
    csel w2, w9, w21, eq
    b 5f
4:  cmp w25, #SLK_RESULT
    csel w2, w9, w21, eq
5:
    cmp w2, #0
    b.le 8f
    mov x0, x23
    mov x1, x24
    bl _item_split
    ldr w9, [x19, #MN_KIND]
    cmp w25, #SLK_RESULT
    ccmp w9, #MK_MERCHANT, #0, eq
    b.ne 11f
    ldr w0, [x23, #SK_ITEM]         ; MerchantResultSlot.remove counts what was asked for: half of it for a
    ldr w1, [x23, #SK_COUNT]        ; right click, which takes all of it
    cmp w21, w1
    csel w1, w21, w1, lt
    bl _stat_crafted
11: cmp w25, #SLK_WORKOUT
    b.ne 12f
    cmp w9, #MK_STONECUTTER         ; onCraftedBy; the other stations do not count what they make
    ccmp w9, #MK_SMITHING, #4, ne
    b.ne 2f
    ldr w0, [x23, #SK_ITEM]
    ldr w1, [x23, #SK_COUNT]
    bl _stat_crafted
    b 2f
12: cmp w25, #SLK_FURNACE_OUT
    b.ne 2f
    ldr w9, [x19, #MP_TAKEN]
    ldr w10, [x23, #SK_COUNT]
    add w9, w9, w10
    str w9, [x19, #MP_TAKEN]
    ldr w0, [x23, #SK_ITEM]
    mov w1, w10
    bl _stat_crafted                ; FurnaceResultSlot.checkTakeAchievements
2:  mov x0, x19
    mov w1, w20
    mov x2, x23
    bl Ladv_brewed
    ISEMPTY x24
    b.ne 3f
    cmp w25, #SLK_ARMOR
    mov w9, #SLK_OFFHAND
    ccmp w25, w9, #4, ne
    b.ne 3f
    ldr w9, [x19, #MP_FLAGS]
    orr w9, w9, #MF_EQUIP
    str w9, [x19, #MP_FLAGS]
3:  mov x0, x19
    mov w1, w20
    bl Ltouched
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Ladv_station(MN*): what a smithing table or a stonecutter made, with its inputs before one of each goes
Ladv_station:
    ENTER 3*SK_SIZE
    mov x19, x0
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_SMITHING
    mov w1, #1
    mov w10, #3
    csel w1, w10, w1, eq
    mov x11, sp                     ; the bits only: nothing here owns them
    mov w12, w1
1:  ldr x9, [x0, #MN_SLOTS+MS_STACK]
    add x0, x0, #MS_SIZE
    ldp x13, x14, [x9]
    stp x13, x14, [x11], #16
    ldp x13, x14, [x9, #16]
    stp x13, x14, [x11], #16
    subs w12, w12, #1
    b.ne 1b
    mov x0, sp
    ldr w2, [x19, #MN_DATA]
    bl _adv_station
    LEAVE

; Ladv_brewed(MN*, w1 slot, const SK *taken): BrewingStandMenu.PotionSlot.onTake
Ladv_brewed:
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_BREWING
    ccmp w1, #3, #2, eq             ; any other menu: as if beyond the bottles
    b.hs 1f
    ENTER
    mov x19, x2
    ldr w20, [x2, #SK_ITEM]
.irp f, potion, splash_potion, lingering_potion
    CSTR x0, "minecraft:\f"
    bl _item_find
    cmp w0, w20
    b.eq 2f
.endr
    LEAVE
2:  mov w0, #TR_BREWED_POTION
    mov x1, x19
    bl _adv_item
    LEAVE
1:  ret

; on_take(MN*, w1 slot): Slot.onTake after something left the slot. Taking a crafting result uses up
; one item of every grid cell and leaves the remainders. menu/crafting_take.rs
Lon_take:
    MSLOT x1, x0, w1
    ldrb w9, [x1, #MS_KIND]
    cmp w9, #SLK_RESULT
    b.eq 1f
    cmp w9, #SLK_WORKOUT
    b.ne 2f
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_SMITHING
    ccmp w9, #MK_STONECUTTER, #4, ne
    b.ne 90f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl Ladv_station                 ; while the inputs are still there
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
90: ADR x16, _menu_work
    ldr x16, [x16, #WM_TAKE]
    br x16
2:  ret
1:  ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_MERCHANT
    b.ne 1f
    ldr w9, [x0, #MP_FLAGS]
    orr w9, w9, #MF_CHANGED
    str w9, [x0, #MP_FLAGS]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    MERCH MM_TAKE
    ldp x29, x30, [sp], #16
    ret
1:  ENTER 10*SK_SIZE                ; the remainders, and what was crafted
    mov x19, x0
    bl Lsize
    mov w20, w0
    mul w21, w0, w0
    add x22, x19, #MN_CRAFT+SK_SIZE
    mov x0, sp
    mov x1, #10*SK_SIZE
    bl _bzero
    mov x0, x22
    mov w1, w20
    mov w2, w20
    add x3, sp, #9*SK_SIZE
    bl _recipe_match
    mov w23, w0                     ; without a recipe every item leaves its own remainder
    tbnz w0, #31, 11f
    ldr w0, [sp, #9*SK_SIZE+SK_ITEM]
    ldr w1, [sp, #9*SK_SIZE+SK_COUNT]
    bl _stat_crafted                ; ResultSlot.checkTakeAchievements
    mov w0, w23
    mov x1, x22
    mov w2, w21
    bl _adv_made
11: add x0, sp, #9*SK_SIZE
    bl _item_clear
    mov x0, x22
    mov w1, w21
    mov w2, w23
    mov x3, sp
    bl _recipe_remainders
    mov x23, sp
2:  ISEMPTY x22
    b.eq 3f
    mov x0, x22
    mov w1, #1
    mov w2, #0
    bl _item_consume
3:  ISEMPTY x23
    b.eq 6f
    ISEMPTY x22
    b.eq 5f
    mov x0, x22
    mov x1, x23
    bl _item_same
    cbz w0, 4f
    ldr w9, [x22, #SK_COUNT]
    ldr w10, [x23, #SK_COUNT]
    add w9, w9, w10
    str w9, [x22, #SK_COUNT]
    mov x0, x23
    bl _item_clear
    b 6f
4:  mov x0, x19
    mov x1, x23
    bl Lgive
    b 6f
5:  mov x0, x22
    mov x1, x23
    bl _item_move
6:  add x22, x22, #SK_SIZE
    add x23, x23, #SK_SIZE
    subs w21, w21, #1
    b.ne 2b
    ldr w9, [x19, #MP_FLAGS]
    mov w10, #MF_CHANGED | MF_CRAFTED
    orr w9, w9, w10
    str w9, [x19, #MP_FLAGS]
    mov x0, x19
    bl Lrecompute
    LEAVE

; Lmade(MN*, w1 slot, SK*): what came out of that slot, if it can be a map that was scaled or locked. Menu::map_crafted
Lmade:
    MSLOT x9, x0, w1
    ldrb w9, [x9, #MS_KIND]
    ldr w10, [x0, #MN_KIND]
    cmp w9, #SLK_RESULT
    b.eq 71f
    cmp w9, #SLK_WORKOUT
    ccmp w10, #MK_CARTOGRAPHY, #0, eq
    b.ne 70f
    b 72f
71: cmp w10, #MK_MERCHANT
    b.eq 70f
72: ADR x9, _recipe_map_made_fn
    ldr x9, [x9]
    cbz x9, 70f
    mov x0, x2
    br x9
70: ret

; safe_take(MN*, w1 slot, w2 amount, w3 most, SK *out) -> 1 if out got something
Lsafe_take:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x0, [sp, #16]
    str w1, [sp, #24]
    str x4, [sp, #32]
    bl Ltry_remove
    cbz w0, 1f
    ldr x0, [sp, #16]
    ldr w1, [sp, #24]
    bl Lon_take
    ldr x0, [sp, #16]
    ldr w1, [sp, #24]
    ldr x2, [sp, #32]
    bl Lmade
    mov w0, #1
1:  ldp x29, x30, [sp], #48
    ret

; safe_insert(MN*, w1 slot, SK *from, w3 amount): Slot.safeInsert
Lsafe_insert:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, w3
    bl Lmay_place
    cbz w0, 9f
    SLOTSK x23, x19, w20
    mov x0, x19
    mov w1, w20
    mov x2, x21
    bl Lslot_max
    ISEMPTY x23
    csel w9, wzr, w10, eq
    sub w9, w0, w9                  ; room
    ldr w10, [x21, #SK_COUNT]
    cmp w22, w10
    csel w22, w22, w10, lt
    cmp w22, w9
    csel w22, w22, w9, lt
    cmp w22, #0
    b.le 9f
    ISEMPTY x23
    b.eq 1f
    mov x0, x23
    mov x1, x21
    bl _item_same
    cbz w0, 9f
    ldr w9, [x23, #SK_COUNT]
    add w9, w9, w22
    str w9, [x23, #SK_COUNT]
    ldr w9, [x21, #SK_COUNT]
    sub w9, w9, w22
    str w9, [x21, #SK_COUNT]
    mov x0, x21
    bl _item_tidy
    mov x0, x19
    mov w1, w20
    bl Ltouched
    b 9f
1:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    mov x1, x21
    mov w2, w22
    bl _item_split
    mov x0, x19
    mov w1, w20
    mov x2, sp
    bl Lset
9:  LEAVE

; ---------------------------------------------------------------- quick move

; move_to(MN*, SK*, w2 start, w3 end, w4 backwards) -> 1 if anything moved. moveItemStackTo: tops up
; equal stacks in slot order, then puts the rest, up to one slot's worth, into the first empty slot
; that takes it. menu/equip_movement.rs move_from_source
Lmove_to:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w28, #0
    mov x0, x20
    bl _item_stackable
    mov w24, w0                     ; first pass only for what stacks
    cbz w0, 5f
    ; both passes: w25 slots left, w26 this slot
1:  sub w25, w22, w21
    sub w9, w22, #1
    cmp w23, #0
    csel w26, w21, w9, eq
2:  cbz w25, 4f
    ldr w9, [x20, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    SLOTSK x27, x19, w26
    cbz w24, 6f
    ISEMPTY x27
    b.eq 3f
    mov x0, x27
    mov x1, x20
    bl _item_same
    cbz w0, 3f
    mov x0, x19
    mov w1, w26
    mov x2, x27
    bl Lslot_max
    ldr w9, [x27, #SK_COUNT]
    ldr w10, [x20, #SK_COUNT]
    subs w11, w0, w9
    b.le 3f
    cmp w11, w10
    csel w11, w11, w10, lt
    add w9, w9, w11
    sub w10, w10, w11
    str w9, [x27, #SK_COUNT]
    str w10, [x20, #SK_COUNT]
    mov w28, #1
    mov x0, x19
    mov w1, w26
    bl Ltouched                     ; the slot's container hears of a bigger stack too
    b 3f
6:  ISEMPTY x27
    b.ne 3f
    mov x0, x19
    mov w1, w26
    mov x2, x20
    bl Lmay_place
    cbz w0, 3f
    mov x0, x19
    mov w1, w26
    mov x2, x20
    bl Lslot_max
    mov w2, w0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr w9, [x20, #SK_COUNT]        ; keep the item of a stack that moves whole
    cmp w2, w9
    csel w27, w2, w9, lt
    mov x0, sp
    mov x1, x20
    bl _item_copy
    str w27, [sp, #SK_COUNT]
    ldr w9, [x20, #SK_COUNT]
    sub w9, w9, w27
    str w9, [x20, #SK_COUNT]
    mov x0, x19
    mov w1, w26
    mov x2, sp
    bl Lset
    mov w28, #1
    b 9f
3:  sub w25, w25, #1
    cmp w23, #0
    mov w9, #1
    cneg w9, w9, ne
    add w26, w26, w9
    b 2b
4:  cbz w24, 9f
5:  mov w24, #0
    b 1b
9:  mov w0, w28
    LEAVE

; quick_move(MN*, w1 slot, u32 *item) -> 1 and the item that moved, or 0: quickMoveStack of the kind.
; menu.rs quick_move
Lquick_move:
    ENTER 64
    ; [sp] the stack on its way, [sp, #32] a crafting result as it was
    mov x19, x0
    mov w20, w1
    mov x21, x2
    SLOTSK x22, x19, w20
    ISEMPTY x22
    b.eq 8f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_CRAFTING
    ccmp w20, #0, #0, eq
    b.ne 75f
    add x0, sp, #32
    mov x1, x22
    bl _item_copy
    b 76f
75: cmp w9, #MK_CARTOGRAPHY
    ccmp w20, #2, #0, eq
    b.ne 77f
76: mov x0, x19                     ; a map gets its number in the slot, even when nothing fits
    mov w1, w20
    mov x2, x22
    bl Lmade
77: mov x0, sp
    mov x1, x22
    bl _item_copy
    ldr w23, [sp, #SK_COUNT]        ; before
    ldr w9, [sp, #SK_ITEM]
    str w9, [x21]
    mov w24, #1                     ; count check and onTake; not for chest, hopper, shulker box
    ldr w25, [x19, #MN_KIND]
    ldr w26, [x19, #MN_NSLOTS]
    cmp w25, #MK_CREATIVE
    b.eq 30f
    cmp w25, #MK_MERCHANT
    b.eq 35f
    cmp w25, #MK_CRAFTING
    b.eq 20f
    cmp w25, #MK_INVENTORY
    b.eq 10f
    cmp w25, #MK_SMOKER
    b.ls 1f
    cmp w25, #MK_DISPENSER
    b.eq 2f
    cmp w25, #MK_CRAFTER
    b.eq 29f
    cmp w25, #MK_SHULKER
    b.ls 3f
    mov x0, x19                     ; stations
    mov w1, w20
    mov x2, sp
    cmp w25, #MK_MOUNT
    b.ne 31f
    bl _mmenu_quick
    b 32f
31: WORK WM_QUICK
32:
    mov w4, w3
    mov w3, w2
    mov w2, w1
    cbz w0, 7f
    cmp w0, #1
    b.eq 40f
    b 41f
29: mov w2, #9                      ; crafter: grid to the player's from the end, everything else into the grid
    mov w3, #45
    mov w4, #1
    cmp w20, #9
    b.lo 40f
    mov w2, #0
    mov w3, #9
    mov w4, #0
    b 40f
1:  cmp w25, #MK_FURNACE
    b.hs 25f
3:  mov w24, #0
2:  sub w27, w26, #36               ; containers: their slots, or the player's from the end
    cmp w20, w27
    b.hs 4f
    mov w2, w27
    mov w3, w26
    mov w4, #1
    b 40f
4:  mov w2, #0
    mov w3, w27
    mov w4, #0
    b 40f

10: ; inventory
    cbz w20, 11f
    cmp w20, #9
    b.lo 15f
    mov x0, sp
    bl _item_eqslot
    cmp w0, #6
    b.eq 12f
    sub w9, w0, #1
    cmp w9, #4
    b.hs 13f
    mov w27, #9                     ; armour: 9 - IT_EQSLOT
    sub w27, w27, w0
    b 14f
12: mov w27, #45
14: SLOTSK x9, x19, w27
    mov x11, x9
    ISEMPTY x11
    b.ne 13f
    mov w2, w27
    add w3, w27, #1
    mov w4, #0
    b 40f
13: mov w4, #0
    cmp w20, #45
    b.hs 15f
    cmp w20, #36
    b.hs 16f
    mov w2, #36
    mov w3, #45
    b 40f
16: mov w2, #9
    mov w3, #36
    b 40f
15: mov w2, #9
    mov w3, #45
    mov w4, #0
    b 40f
11: mov w2, #9
    mov w3, #45
    mov w4, #1
    b 40f

20: ; crafting table
    mov w2, #10
    mov w3, #46
    mov w4, #1
    cbz w20, 40f
    mov w4, #0
    cmp w20, #10
    b.lo 40f
    mov x0, x19
    mov x1, sp
    mov w2, #1
    mov w3, #10
    bl Lmove_to
    cbnz w0, 41f
    mov w4, #0
    cmp w20, #37
    b.hs 21f
    mov w2, #37
    mov w3, #46
    b 40f
21: mov w2, #10
    mov w3, #37
    b 40f

25: ; furnaces
    mov w2, #3
    mov w3, #39
    mov w4, #1
    cmp w20, #2
    b.eq 40f
    mov w4, #0
    b.lo 40f
    sub w0, w25, #MK_FURNACE
    add w0, w0, #RT_SMELTING        ; furnace, blast furnace, smoker in the same order
    mov x1, sp
    bl _recipe_cook
    tbz w0, #31, 26f
    mov x0, sp
    bl _item_fuel
    cmp w0, #0
    b.gt 27f
    mov w4, #0
    cmp w20, #30
    b.hs 28f
    mov w2, #30
    mov w3, #39
    b 40f
28: mov w2, #3
    mov w3, #30
    b 40f
26: mov w2, #0
    mov w3, #1
    mov w4, #0
    b 40f
27: mov w2, #1
    mov w3, #2
    mov w4, #0
    b 40f

30: ; creative picker: a hotbar stack is deleted, nothing moves
    sub w9, w26, #9
    cmp w20, w9
    b.lo 7f
    mov x0, x19
    mov w1, w20
    bl Lset_empty
    b 7f

35: ; merchant: the result and payments into the inventory, else between its rows and the hotbar
    mov w4, #0
    cmp w20, #2
    b.hi 36f
    cset w4, eq
    mov w2, #3
    mov w3, #39
    b.ne 40f
    mov x0, x19
    mov x1, sp
    bl Lmove_to
    cbz w0, 7f
    ldr w0, [x22, #SK_ITEM]         ; MerchantResultSlot.onQuickCraft: what moved
    ldr w9, [sp, #SK_COUNT]
    sub w1, w23, w9
    bl _stat_crafted
    mov x0, x19
    MERCH MM_SOUND
    b 41f
36: mov w2, #30
    mov w3, #39
    cmp w20, #30
    b.lo 40f
    mov w2, #3
    mov w3, #30

40: mov x0, x19
    mov x1, sp
    bl Lmove_to
    cbz w0, 7f
41: ldr w27, [sp, #SK_COUNT]        ; what is left
    cmp w24, #0
    ccmp w27, w23, #0, ne
    b.eq 7f                         ; nothing moved after all: the slot still has its stack
    mov x0, x19
    mov w1, w20
    mov x2, x22
    bl Ladv_brewed
    MSLOT x9, x19, w20
    ldrb w10, [x9, #MS_ARG]
    ldrb w28, [x9, #MS_KIND]
    cmp w25, #MK_MERCHANT
    b.eq 48f
    cmp w28, #SLK_RESULT
    b.eq 44f
    cmp w28, #SLK_WORKOUT
    b.ne 47f
    tbnz w10, #2, 44f               ; WO_DROP
47:
    cmp w28, #SLK_FURNACE_OUT
    b.ne 42f
    ldr w9, [x19, #MP_TAKEN]
    sub w10, w23, w27
    add w9, w9, w10
    str w9, [x19, #MP_TAKEN]
    SLOTSK x11, x19, w20            ; the slot still has its stack
    ldr w0, [x11, #SK_ITEM]
    mov w1, w10
    bl _stat_crafted
42: cmp w27, #0
    b.gt 43f
    mov x0, x19
    mov w1, w20
    bl Lset_empty
    b 46f
43: str w27, [x22, #SK_COUNT]       ; the grid's result does not depend on counts
    cmp w28, #SLK_WORK
    b.lo 47f
    mov x0, x19                     ; a station's may
    mov w1, w20
    bl Ltouched
46: cmp w28, #SLK_WORKOUT
    b.ne 6f
    mov x0, x19
    mov w1, w20
    bl Lon_take
    b 6f
47: mov x0, x19
    mov x1, x22
    bl Lmark
    b 6f
48: str w27, [x22, #SK_COUNT]       ; merchant: what did not fit stays, and is worked out again
    mov x0, x22
    bl _item_tidy
    mov x0, x19
    mov w1, w20
    bl Ltouched
    mov x0, x19
    mov w1, w20
    bl Lon_take
    b 6f
44: cmp w28, #SLK_WORKOUT           ; a station's is told of what did not fit, and counts only that
    ccmp w27, #0, #4, eq
    b.le 49f
    ldr w0, [sp, #SK_ITEM]
    mov w1, w27
    bl _stat_crafted
49: mov x0, x22                     ; a crafting result: use up the grid, then drop what did not fit
    bl _item_clear
    mov x0, x19
    mov w1, w20
    bl Lon_take
    ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_CRAFTING
    b.ne 78f
    mov x0, x19                     ; ResultSlot.onTake works on the result as it was: one more number is used up
    mov w1, w20
    add x2, sp, #32
    bl Lmade
78: mov x0, x19
    mov x1, sp
    bl Ldrop
6:  mov x0, sp
    bl _item_clear
    add x0, sp, #32
    bl _item_clear
    mov w0, #1
    b 9f
7:  mov x0, sp
    bl _item_clear
    add x0, sp, #32
    bl _item_clear
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- clicks (menu/click.rs)

; pickup(MN*, w1 slot, w2 right button)
Lpickup:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    bl _bdl_click                   ; bundle.s: a bundle in the hand or in the slot
    cbnz w0, 9f
    add x22, x19, #MN_CARRIED
    SLOTSK x23, x19, w20
    ISEMPTY x23
    b.ne 2f
    ISEMPTY x22
    b.eq 9f
1:  mov x0, x19                     ; put down all, or one
    mov w1, w20
    mov x2, x22
    ldr w3, [x22, #SK_COUNT]
    cmp w21, #0
    csinc w3, w3, wzr, eq
    bl Lsafe_insert
    b 9f
2:  mov x0, x19
    mov w1, w20
    bl Lmay_pickup
    cbz w0, 9f
    ISEMPTY x22
    b.ne 3f
    ldr w2, [x23, #SK_COUNT]        ; take all, or the bigger half
    add w9, w2, #1
    lsr w9, w9, #1
    cmp w21, #0
    csel w2, w2, w9, eq
    mov x0, x19
    mov w1, w20
    MOV32 w3, MAX_AMOUNT
    mov x4, x22
    bl Lsafe_take
    b 9f
3:  mov x0, x19
    mov w1, w20
    mov x2, x22
    bl Lmay_place
    mov w24, w0
    mov x0, x23
    mov x1, x22
    bl _item_same
    cbz w24, 5f
    cbnz w0, 1b
    mov x0, x19
    mov w1, w20
    mov x2, x22
    bl Lslot_max
    ldr w9, [x22, #SK_COUNT]
    cmp w9, w0
    b.gt 9f
    mov x0, sp                      ; exchange
    mov x1, x22
    bl _item_move
    mov x0, x22
    mov x1, x23
    bl _item_copy
    mov x0, x19
    mov w1, w20
    mov x2, sp
    bl Lset
    b 9f
5:  cbz w0, 9f                      ; a slot that only gives: take all of it on top, if there is room
    mov x0, x22
    bl _item_max
    ldr w9, [x22, #SK_COUNT]
    subs w3, w0, w9
    csel w3, w3, wzr, gt
    mov x0, x19
    mov w1, w20
    ldr w2, [x23, #SK_COUNT]
    mov x4, sp
    bl Ltry_remove
    cbz w0, 9f
    ldr w9, [x22, #SK_COUNT]
    ldr w10, [sp, #SK_COUNT]
    add w9, w9, w10
    str w9, [x22, #SK_COUNT]
    mov x0, sp
    bl _item_clear
    mov x0, x19
    mov w1, w20
    bl Lon_take
9:  MSLOT x9, x19, w20              ; Slot.setChanged after every click: a station works it out again
    ldrb w9, [x9, #MS_KIND]
    cmp w9, #SLK_WORK
    b.lo 91f
    mov x0, x19
    mov w1, w20
    bl Ltouched
91: LEAVE

; swap(MN*, w1 slot, w2 inventory slot): number keys and F
Lswap:
    ENTER 64
    mov x19, x0
    mov w20, w1
    ldr x21, [x19, #MN_INV]
    lsl w9, w2, #5
    add x21, x21, x9                ; source: the inventory's slot
    SLOTSK x22, x19, w20
    cmp x21, x22
    b.eq 9f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    ISEMPTY x22
    b.eq 1f
    mov x0, x19
    mov w1, w20
    bl Lmay_pickup
    cbz w0, 9f
    ISEMPTY x21
    b.ne 2f
    mov x0, x21                     ; only the slot has something: take it all
    mov x1, x22
    bl _item_copy
    mov x0, x19
    mov w1, w20
    bl Lset_empty
    b 6f
1:  ISEMPTY x21
    b.eq 9f
2:  mov x0, x19
    mov w1, w20
    mov x2, x21
    bl Lmay_place
    cbz w0, 9f
    mov x0, x19
    mov w1, w20
    mov x2, x21
    bl Lslot_max
    mov w23, w0
    add x0, sp, #32                 ; what the slot had
    mov x1, x22
    bl _item_copy
    ldr w9, [x21, #SK_COUNT]
    cmp w9, w23
    cset w24, gt
    mov x0, sp
    mov x1, x21
    mov w2, w23
    bl _item_split
    cbnz w24, 3f
    mov x0, x21
    add x1, sp, #32
    bl _item_copy
3:  mov x0, x19
    mov w1, w20
    mov x2, sp
    bl Lset
    ldr w9, [sp, #32+SK_COUNT]
    cmp w9, #0
    b.le 7f
    mov x0, x19
    mov w1, w20
    add x2, sp, #32
    bl Ladv_brewed
    mov x0, x19
    mov w1, w20
    bl Lon_take
    cbz w24, 7f
    mov x0, x19                     ; the source keeps its rest, so the old stack goes elsewhere
    add x1, sp, #32
    bl Lgive
    b 7f
6:  MSLOT x9, x19, w20
    ldrb w9, [x9, #MS_KIND]
    cmp w9, #SLK_WORKOUT
    b.ne 60f
    ldr w10, [x19, #MN_KIND]
    cmp w10, #MK_STONECUTTER
    ccmp w10, #MK_SMITHING, #4, ne
    b.ne 61f
    ldr w0, [x21, #SK_ITEM]
    ldr w1, [x21, #SK_COUNT]
    bl _stat_crafted
    b 61f
60: cmp w9, #SLK_FURNACE_OUT
    b.ne 61f
    ldr w9, [x19, #MP_TAKEN]
    ldr w10, [x21, #SK_COUNT]
    add w9, w9, w10
    str w9, [x19, #MP_TAKEN]
    ldr w0, [x21, #SK_ITEM]
    mov w1, w10
    bl _stat_crafted
61: mov x0, x19
    mov w1, w20
    mov x2, x21
    bl Ladv_brewed
    mov x0, x19
    mov w1, w20
    bl Lon_take
    mov x0, x19
    mov w1, w20
    mov x2, x21
    bl Lmade
7:  add x0, sp, #32
    bl _item_clear
    mov x0, x19
    mov x1, x21
    bl Lmark
9:  LEAVE

; pickup_all(MN*, w1 slot, w2 button): a double click collects its item from all slots
Lpickup_all:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    add x22, x19, #MN_CARRIED
    ISEMPTY x22
    b.eq 9f
    SLOTSK x23, x19, w20
    ISEMPTY x23
    b.eq 1f
    bl Lmay_pickup
    cbnz w0, 9f
1:  mov x0, x22
    bl _item_max
    mov w24, w0
    mov w25, #0                     ; pass 0 leaves full stacks alone
2:  ldr w27, [x19, #MN_NSLOTS]
    mov w26, #0
3:  cmp w26, w27
    b.hs 6f
    ldr w9, [x22, #SK_COUNT]
    cmp w9, w24
    b.ge 9f
    sub w28, w27, #1
    sub w28, w28, w26
    cmp w21, #0
    csel w28, w26, w28, eq
    add w26, w26, #1
    SLOTSK x23, x19, w28
    ISEMPTY x23
    b.eq 3b
    mov x0, x19
    mov w1, w28
    bl _menu_can_pick_all
    cbz w0, 3b
    mov x0, x19
    mov w1, w28
    mov x2, x22
    bl Lreplaceable
    cbz w0, 3b
    mov x0, x19
    mov w1, w28
    bl Lmay_pickup
    cbz w0, 3b
    cbnz w25, 4f
    mov x0, x23
    bl _item_max
    ldr w9, [x23, #SK_COUNT]
    cmp w9, w0
    b.eq 3b
4:  mov x0, x19
    mov w1, w28
    ldr w2, [x23, #SK_COUNT]
    ldr w9, [x22, #SK_COUNT]
    sub w3, w24, w9
    mov x4, sp
    bl Lsafe_take
    cbz w0, 3b
    ldr w9, [x22, #SK_COUNT]
    ldr w10, [sp, #SK_COUNT]
    add w9, w9, w10
    str w9, [x22, #SK_COUNT]
    mov x0, sp
    bl _item_clear
    b 3b
6:  add w25, w25, #1
    cmp w25, #2
    b.lo 2b
9:  LEAVE

; dragged(MN*) -> how many slots the drag covers. Leaf.
Ldragged:
    ldr q0, [x0, #MN_DRAGMASK]
    cnt v0.16b, v0.16b
    addv b0, v0.16b
    fmov w0, s0
    ret

; quick_craft(MN*, w1 slot, w2 button) -> 0 or -1: a drag is a start, one click per slot and an end
Lquick_craft:
    ENTER 32
    mov x19, x0
    mov w20, w1
    and w21, w2, #3                 ; status
    ubfx w22, w2, #2, #2            ; type
    add x23, x19, #MN_CARRIED
    ldr w9, [x19, #MN_DRAG]
    and w24, w9, #3                 ; expected status
    ubfx w25, w9, #2, #2
    cmp w24, w21
    b.eq 1f
    cmp w24, #1
    b.ne 8f
    cmp w21, #2
    b.ne 8f
1:  ISEMPTY x23
    b.eq 8f
    cmp w21, #1
    b.eq 3f
    b.hi 4f
    cmp w22, #2                     ; start. Type 2 (middle button) is for creative players
    b.lo 2f
    b.hi 8f
    ldr w9, [x19, #MN_FLAGS]
    tbz w9, #0, 8f
2:  mov w9, #1
    orr w9, w9, w22, lsl #2
    str w9, [x19, #MN_DRAG]
    stp xzr, xzr, [x19, #MN_DRAGMASK]
    b 7f

3:  ldr w9, [x19, #MN_NSLOTS]       ; one more slot
    cmp w20, w9
    b.hs 6f
    mov x0, x19
    mov w1, w20
    mov w2, w25
    bl _menu_drag_accepts
    cbz w0, 7f
    add x9, x19, #MN_DRAGMASK
    lsr w10, w20, #6
    mov x11, #1
    lsl x11, x11, x20
    ldr x12, [x9, w10, uxtw #3]
    orr x12, x12, x11
    str x12, [x9, w10, uxtw #3]
    b 7f

4:  cmp w21, #2                     ; the end
    b.ne 8f
    mov x0, x19
    bl Ldragged
    mov w26, w0
    cbz w26, 8f
    cmp w26, #1
    b.ne 5f
    ldp x9, x10, [x19, #MN_DRAGMASK]    ; over one slot it was a plain click
    rbit x9, x9
    clz x9, x9
    rbit x10, x10
    clz x10, x10
    add w10, w10, #64
    cmp w9, #64
    csel w1, w9, w10, ne
    str wzr, [x19, #MN_DRAG]
    cmp w25, #1
    b.hi 7f
    mov x0, x19
    mov w2, w25
    bl Lpickup
    b 7f
5:  mov x0, x23
    bl _item_max
    mov w27, w0
    ldr w24, [x23, #SK_COUNT]       ; how many go into each slot
    udiv w9, w24, w26
    cmp w25, #1
    csinc w9, w9, wzr, ne
    csel w28, w27, w9, hi
    mov w21, w24                    ; left in hand
    mov w20, #0
10: ldr w9, [x19, #MN_NSLOTS]
    cmp w20, w9
    b.hs 12f
    add x9, x19, #MN_DRAGMASK
    lsr w10, w20, #6
    ldr x9, [x9, w10, uxtw #3]
    lsr x9, x9, x20
    tbz x9, #0, 11f
    mov x0, x19
    mov w1, w20
    mov w2, w25
    mov w3, w26
    mov w4, #0
    bl Lacceptable
    cbz w0, 11f
    mov x0, x19
    mov w1, w20
    mov x2, x23
    bl Lslot_max
    SLOTSK x11, x19, w20
    ISEMPTY x11
    csel w9, wzr, w10, eq           ; there already
    add w10, w9, w28
    cmp w10, w0
    csel w10, w10, w0, lt
    sub w12, w10, w9
    sub w21, w21, w12
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w22, w10
    mov x0, sp
    mov x1, x23
    bl _item_copy
    str w22, [sp, #SK_COUNT]
    mov x0, x19
    mov w1, w20
    mov x2, sp
    bl Lset
11: add w20, w20, #1
    b 10b
12: str w21, [x23, #SK_COUNT]
    mov x0, x23
    bl _item_tidy
    b 8f
6:  mov w0, #-1                     ; no such slot: the drag stays as it was
    b 9f
8:  str wzr, [x19, #MN_DRAG]
    stp xzr, xzr, [x19, #MN_DRAGMASK]
7:  mov w0, #0
9:  LEAVE

; acceptable(MN*, w1 slot, w2 type, w3 slots, w4 more) -> 1 if the drag may use the slot: the carried
; stack has at least (more = 0) or more than (more = 1) that many items, or the type is 2
Lacceptable:
    ENTER
    mov x19, x0
    mov w20, w1
    add x21, x19, #MN_CARRIED
    ISEMPTY x21
    b.eq 8f
    cmp w2, #2
    b.eq 1f
    add w3, w3, w4
    cmp w10, w3
    b.lt 8f
1:  MSLOT x9, x19, w20
    ldrb w9, [x9, #MS_KIND]
    cmp w9, #SLK_LOCKED
    b.eq 8f
    mov x2, x21
    bl Lreplaceable
    cbz w0, 9f
    mov x0, x19
    mov w1, w20
    mov x2, x21
    bl Lmay_place
    b 9f
8:  mov w0, #0
9:  LEAVE

; _menu_drag_accepts(MN*, w1 slot, w2 type) -> 1 if the drag under way would take one more slot
FN _menu_drag_accepts
    mov x9, x0
    ldr q0, [x0, #MN_DRAGMASK]
    cnt v0.16b, v0.16b
    addv b0, v0.16b
    fmov w3, s0
    mov w4, #1
    ldr w9, [x9, #MN_NSLOTS]
    cmp w1, w9
    b.lo Lacceptable
    mov w0, #0
    ret

; _menu_drag_preview(MN*, w1 type, const u64 mask[2], i32 *out) -> what stays in hand, or -1 when the
; drag covers fewer than two slots or nothing is carried. out gets one value per slot of the menu: -1 =
; shows no preview, else the count it would have, plus 65536 when the slot is full (a yellow number).
; click.rs quick_craft_preview (updateQuickCrafting)
FN _menu_drag_preview
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    ldr q0, [x2]
    cnt v0.16b, v0.16b
    addv b0, v0.16b
    fmov w23, s0
    add x24, x19, #MN_CARRIED
    ISEMPTY x24
    b.eq 8f
    cmp w23, #2
    b.lo 8f
    mov x0, x24
    bl _item_max
    mov w25, w0
    ldr w9, [x24, #SK_COUNT]
    udiv w10, w9, w23
    cmp w20, #1
    csinc w10, w10, wzr, ne
    csel w26, w25, w10, hi          ; per slot
    csel w27, w25, w9, hi           ; left
    mov w28, #0
1:  ldr w9, [x19, #MN_NSLOTS]
    cmp w28, w9
    b.hs 7f
    mov w9, #-1
    str w9, [x22, w28, uxtw #2]
    lsr w10, w28, #6
    ldr x9, [x21, w10, uxtw #3]
    lsr x9, x9, x28
    tbz x9, #0, 3f
    mov x0, x19
    mov w1, w28
    mov x2, x24
    bl Lslot_max
    SLOTSK x11, x19, w28
    ISEMPTY x11
    csel w9, wzr, w10, eq
    add w10, w9, w26
    cmp w10, w0
    csel w11, w10, w0, le
    cset w12, gt
    orr w12, w11, w12, lsl #16
    str w12, [sp]
    cmp w20, #2
    b.eq 2f
    sub w9, w11, w9
    sub w27, w27, w9
2:  MSLOT x9, x19, w28
    ldrb w9, [x9, #MS_KIND]
    cmp w9, #SLK_LOCKED
    b.eq 3f
    mov x0, x19
    mov w1, w28
    mov x2, x24
    bl Lreplaceable
    cbz w0, 3f
    ldr w12, [sp]
    str w12, [x22, w28, uxtw #2]
3:  add w28, w28, #1
    b 1b
7:  cmp w27, #0
    csel w0, w27, wzr, gt
    b 9f
8:  mov w0, #-1
9:  LEAVE

; _menu_can_pick_all(MN*, w1 slot) -> 0 for crafting results and the creative picker's own slots: a
; double click there stays two clicks. canTakeItemForPickAll. Leaf.
FN _menu_can_pick_all
    MSLOT x9, x0, w1
    ldrb w11, [x9, #MS_ARG]
    ldrb w9, [x9, #MS_KIND]
    ldr w10, [x0, #MN_KIND]
    cmp w9, #SLK_WORKOUT
    b.eq 1f
    cmp w9, #SLK_RESULT
    ccmp w9, #SLK_LOCKED, #4, ne
    ccmp w10, #MK_MERCHANT, #4, ne  ; MerchantMenu: never
    cset w0, ne
    ret
1:  tst w11, #WO_NOALL
    cset w0, eq
    ret

; _menu_takes_one(MN*, w1 slot, const SK*) -> 1 if the slot takes one more of that stack
FN _menu_takes_one
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    bl Lmay_place
    cbz w0, 9f
    SLOTSK x22, x19, w20
    ISEMPTY x22
    b.eq 8f
    mov x0, x22
    mov x1, x21
    bl _item_same
    cbz w0, 9f
    mov x0, x19
    mov w1, w20
    mov x2, x22
    bl Lslot_max
    ldr w9, [x22, #SK_COUNT]
    cmp w9, w0
    cset w0, lt
    b 9f
8:  mov w0, #1
9:  LEAVE

; display_click(MN*, w1 slot, w2 button, w3 mode): a click on one of the creative picker's own stacks,
; which never change. creative.rs click_display
Ldisplay_click:
    ENTER 80
    ; [sp] a stack, [sp,#32] NV
    mov x19, x0
    mov w20, w2
    mov w21, w3
    SLOTSK x22, x0, w1
    add x23, x19, #MN_CARRIED
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, x22
    CSTR x1, "minecraft:creative_slot_lock"
    add x2, sp, #32
    bl _item_comp_get
    cbnz w0, 9f
    mov w24, #0
    mov x0, x22
    bl _item_empty
    cbnz w0, 1f
    mov x0, x22
    bl _item_max
    mov w24, w0                     ; full stack, 0 = nothing shown
1:  cmp w21, #CK_SWAP
    b.eq 10f
    cmp w21, #CK_CLONE
    b.eq 20f
    cmp w21, #CK_THROW
    b.eq 30f
    ISEMPTY x23
    b.eq 4f
    cbz w24, 3f
    mov x0, x22
    mov x1, x23
    bl _item_same
    cbz w0, 3f
    ldr w9, [x23, #SK_COUNT]
    cbnz w20, 2f
    cmp w21, #CK_QUICK_MOVE         ; Shift fills the stack, a plain click adds one if it is not full
    b.eq 21f
    cmp w9, w24
    cinc w9, w9, lt
    str w9, [x23, #SK_COUNT]
    b 8f
21: str w24, [x23, #SK_COUNT]
    b 8f
2:  sub w9, w9, #1
    str w9, [x23, #SK_COUNT]
    b 7f
3:  ldr w9, [x23, #SK_COUNT]        ; another item, or an empty slot: put away all, or one
    sub w9, w9, #1
    cmp w20, #0
    csel w9, wzr, w9, eq
    str w9, [x23, #SK_COUNT]
    b 7f
4:  cbz w24, 9f
    mov x0, x23
    mov x1, x22
    bl _item_copy
    cmp w21, #CK_QUICK_MOVE
    b.ne 8f
    str w24, [x23, #SK_COUNT]
    b 8f
10: cbz w24, 9f                     ; number keys and F: a full stack into the inventory
    cmp w20, #40
    b.eq 11f
    cmp w20, #9
    b.hs 9f
11: ldr x25, [x19, #MN_INV]
    lsl w9, w20, #5
    add x25, x25, x9
    mov x0, x25
    mov x1, x22
    bl _item_copy
    str w24, [x25, #SK_COUNT]
    mov x0, x19
    mov x1, x25
    bl Lmark
    b 9f
20: cbz w24, 9f
    ISEMPTY x23
    b.ne 9f
    mov x0, x23
    mov x1, x22
    bl _item_copy
    str w24, [x23, #SK_COUNT]
    b 8f
30: cbz w24, 9f
    mov x0, sp
    mov x1, x22
    bl _item_copy
    cmp w20, #0
    csinc w9, w24, wzr, ne
    str w9, [sp, #SK_COUNT]
    mov x0, x19
    mov x1, sp
    bl Ldrop
    b 9f
7:  mov x0, x23
    bl _item_tidy
8:  mov x0, x19
    mov x1, x23
    bl Lmark
9:  LEAVE

; _menu_click(MN*, w1 slot or -999 for outside, w2 button, w3 CK_*) -> -1 or MF_* bits.
; AbstractContainerMenu.clicked; the creative picker's own slots follow its screen's rules.
FN _menu_click
    ENTER 80
    ; [sp] the furnace input before, [sp,#32] a stack, [sp,#64] u32 item
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    str wzr, [x19, #MP_FLAGS]
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    add x23, x19, #MN_CARRIED
    ldr w24, [x19, #MN_NSLOTS]
    ldp x27, x28, [x23]             ; to see whether the carried stack changed
    ldr w9, [x19, #MN_KIND]
    sub w9, w9, #MK_FURNACE
    cmp w9, #MK_SMOKER-MK_FURNACE
    b.hi 1f
    cbz w24, 1f
    mov x0, sp
    ldr x1, [x19, #MN_SLOTS+MS_STACK]
    bl _item_copy
1:  mov x0, x19
    mov w1, w20
    mov w2, w21
    cmp w22, #CK_QUICK_CRAFT
    b.ne 2f
    bl Lquick_craft
    tbnz w0, #31, 70f
    b 80f
2:  ldr w9, [x19, #MN_DRAG]
    tst w9, #3
    b.eq 3f
    str wzr, [x19, #MN_DRAG]        ; any other click only ends a drag
    stp xzr, xzr, [x19, #MN_DRAGMASK]
    b 80f
3:  cmp w20, w24
    b.hs 4f
    MSLOT x9, x19, w20
    ldrb w9, [x9, #MS_KIND]
    ldr w10, [x19, #MN_KIND]
    cmp w9, #SLK_LOCKED
    ccmp w10, #MK_CRAFTER, #4, eq
    b.eq 4f                         ; a crafter's result is an ordinary slot that gives and takes nothing
    cmp w9, #SLK_LOCKED
    ccmp w10, #MK_MOUNT, #4, eq
    b.eq 4f                         ; so is the hidden slot of an animal
    cmp w9, #SLK_LOCKED
    b.ne 4f
    mov w3, w22
    bl Ldisplay_click
    b 80f
4:  cmp w22, #CK_QUICK_MOVE
    b.hi 20f
    cmp w21, #1
    b.hi 80f
    cmn w20, #-OUTSIDE
    b.ne 6f
    ISEMPTY x23                     ; outside: throw all of the carried stack, or one
    b.eq 80f
    add x0, sp, #32
    mov x1, x23
    cmp w21, #0
    csinc w2, w10, wzr, eq
    bl _item_split
    mov x0, x19
    add x1, sp, #32
    bl Ldrop
    b 80f
6:  tbnz w20, #31, 80f
    cmp w20, w24
    b.hs 70f
    cmp w22, #CK_PICKUP
    b.ne 7f
    bl Lpickup
    b 80f
7:  bl Lmay_pickup                  ; quick move, again while the slot has more of the same item
    cbz w0, 80f
8:  mov x0, x19
    mov w1, w20
    add x2, sp, #64
    bl Lquick_move
    cbz w0, 80f
    SLOTSK x11, x19, w20
    ISEMPTY x11
    b.eq 80f
    ldr w11, [sp, #64]
    cmp w9, w11
    b.eq 8b
    b 80f

20: cmp w22, #CK_SWAP
    b.ne 30f
    cmp w21, #40
    b.eq 21f
    cmp w21, #9
    b.hs 80f
21: cmp w20, w24
    b.hs 70f
    bl Lswap
    b 80f

30: tbnz w20, #31, 80f              ; the rest need a slot
    cmp w22, #CK_PICKUP_ALL
    b.eq 50f
    ISEMPTY x23                     ; clone and throw need an empty hand
    b.ne 80f
    cmp w22, #CK_CLONE
    b.ne 40f
    ldr w9, [x19, #MN_FLAGS]
    tbz w9, #0, 80f
    cmp w20, w24
    b.hs 70f
    SLOTSK x25, x19, w20
    ISEMPTY x25
    b.eq 80f
    mov x0, x23
    mov x1, x25
    bl _item_copy
    mov x0, x23
    bl _item_max
    str w0, [x23, #SK_COUNT]
    ldr w9, [x19, #MN_KIND]
    cmp w9, #MK_CARTOGRAPHY
    b.ne 80f
    mov x0, x19
    mov w1, w20
    mov x2, x23
    bl Lmade
    b 80f

40: cmp w22, #CK_THROW
    b.ne 80f
    cmp w20, w24
    b.hs 70f
    SLOTSK x25, x19, w20
    ISEMPTY x25
    b.eq 80f
    cmp w21, #0
    csinc w26, w10, wzr, ne         ; one, or as many as it has now
41: mov x0, x19
    mov w1, w20
    mov w2, w26
    MOV32 w3, MAX_AMOUNT
    add x4, sp, #32
    bl Lsafe_take
    cbz w0, 80f
    ldr w9, [sp, #32+SK_ITEM]
    str w9, [sp, #64]
    mov x0, x19
    add x1, sp, #32
    bl Ldrop
    cmp w21, #1
    b.ne 80f
    ISEMPTY x25                     ; a crafting result is there again: throw that too
    b.eq 80f
    ldr w11, [sp, #64]
    cmp w9, w11
    b.eq 41b
    b 80f

50: cmp w20, w24
    b.hs 70f
    bl Lpickup_all
    b 80f

70: mov x0, sp
    bl _item_clear
    mov w0, #-1
    b 99f
80: ldr w20, [x19, #MP_FLAGS]
    ldp x9, x10, [x23]
    cmp x9, x27
    ccmp x10, x28, #0, eq
    cset w9, ne
    orr w20, w20, w9                ; MF_CHANGED
    ldr w9, [x19, #MN_KIND]
    sub w9, w9, #MK_FURNACE
    cmp w9, #MK_SMOKER-MK_FURNACE
    b.hi 81f
    cbz w24, 81f
    mov x0, sp
    ldr x1, [x19, #MN_SLOTS+MS_STACK]
    bl _item_same
    cbnz w0, 81f
    orr w20, w20, #MF_FURNACE
81: mov x0, sp
    bl _item_clear
    str w20, [x19, #MP_FLAGS]
    mov w0, w20
99: LEAVE

; _menu_quick_move_all(MN*, w1 slot, const SK *moved): Shift double click: quick move from every slot in
; the same place (inventory, container or grid) as `slot` that holds `moved`, the stack the first click
; moved. Returns the MF_* bits of all the clicks together. click.rs quick_move_all
FN _menu_quick_move_all
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w25, #0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr w9, [x19, #MN_NSLOTS]
    cmp w20, w9
    b.hs 9f
    mov x21, x2
    bl _menu_can_pick_all
    cbz w0, 9f
    mov x0, sp                      ; `moved` may be a slot of this menu
    mov x1, x21
    bl _item_copy
    mov x0, x19
    mov w1, w20
    bl Lplace
    mov w22, w0
    mov w23, #0
1:  ldr w9, [x19, #MN_NSLOTS]
    cmp w23, w9
    b.hs 8f
    SLOTSK x24, x19, w23
    ISEMPTY x24
    b.eq 2f
    mov x0, x19
    mov w1, w23
    bl Lplace
    cmp w0, w22
    b.ne 2f
    mov x0, x19
    mov w1, w23
    bl Lmay_pickup
    cbz w0, 2f
    mov x0, x19
    mov w1, w23
    mov x2, sp
    bl Lreplaceable
    cbz w0, 2f
    mov x0, x19
    mov w1, w23
    mov w2, #0
    mov w3, #CK_QUICK_MOVE
    bl _menu_click
    orr w25, w25, w0                ; never -1: the slot exists
2:  add w23, w23, #1
    b 1b
8:  mov x0, sp
    bl _item_clear
9:  mov w0, w25
    LEAVE

; place(MN*, w1 slot) -> where its stack lives: 0 the inventory, 1 the grid, 2 the result, 3 elsewhere.
; Leaf.
Lplace:
    SLOTSK x9, x0, w1
    ldr x10, [x0, #MN_INV]
    sub x10, x9, x10
    cmp x10, #IV_N*SK_SIZE
    b.lo 1f
    sub x10, x9, x0
    cmp x10, #MN_CRAFT
    b.eq 2f
    cmp x10, #MN_SIZE
    mov w0, #1
    cinc w0, w0, hs
    cinc w0, w0, hs
    ret
1:  mov w0, #0
    ret
2:  mov w0, #2
    ret

; _menu_changed(MN*): call after changing the grid's stacks from outside (recipe book, a server's slot
; packets) or after a furnace tick: renews the crafting result and MN_DATA[0..3] of furnaces (lit left,
; lit total, cook progress, cook total)
FN _menu_changed
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_CRAFTER
    b.eq Lcrafter
    sub w10, w9, #MK_STONECUTTER
    cmp w10, #MK_BEACON-MK_STONECUTTER
    b.ls 2f
    sub w9, w9, #MK_FURNACE
    cmp w9, #MK_SMOKER-MK_FURNACE
    b.hi Lrecompute
    ldr x9, [x0, #MN_BE]
    cbz x9, 1f
    ldr q0, [x9, #BE_DATA]
    stur q0, [x0, #MN_DATA]
1:  ret
2:  ADR x16, _menu_work
    ldr x16, [x16, #WM_SYNC]
    cbz x16, 1b
    br x16

; crafter(MN*): MN_DATA and the result of a crafter in a world of our own; a server sends both. The recipe is looked
; up only when the grid is another one: hoppers fill it while the menu is open. CrafterMenu.refreshRecipeResult
Lcrafter:
    ldr x9, [x0, #MN_BE]
    cbz x9, 9f
    add x10, x0, #MN_DATA
    ldp w11, w12, [x9, #BEC_OFF]
    mov w13, #9
1:  and w14, w11, #1
    str w14, [x10], #4
    lsr w11, w11, #1
    subs w13, w13, #1
    b.ne 1b
    cmp w12, #1
    cset w12, eq
    str w12, [x10]
    ; one number for all nine stacks
    add x10, x9, #BE_ITEMS
    mov x11, #0
    mov w13, #9*SK_SIZE/8
    MOV64 x14, 0x9e3779b97f4a7c15
2:  ldr x12, [x10], #8
    eor x11, x12, x11, ror #29
    mul x11, x11, x14
    subs w13, w13, #1
    b.ne 2b
    ldr x12, [x0, #MP_SEEN]
    cmp x12, x11
    b.eq 9f
    str x11, [x0, #MP_SEEN]
    ENTER
    mov x19, x0
    add x20, x9, #BE_ITEMS
    add x21, x19, #MN_CRAFT
    mov x0, x21
    bl _item_clear
    mov x0, x20
    mov w1, #3
    mov w2, #3
    mov x3, x21
    bl _recipe_match
    tbz w0, #31, 3f
    mov x0, x21
    bl _item_clear
3:  LEAVE
9:  ret

; _menu_crafter_click(MN*, w1 slot, w2 button, w3 CK_*) -> 0, or 1: the click switched that slot of the grid on, 2: off.
; Before the click itself (CrafterScreen.slotClicked, machines/crafter.rs crafter_slot_clicked)
FN _menu_crafter_click
    ldr w9, [x0, #MN_KIND]
    cmp w9, #MK_CRAFTER
    b.ne 8f
    cmp w1, #9
    b.hs 8f
    SLOTSK x11, x0, w1
    ISEMPTY x11
    b.ne 8f
    add x12, x0, #MN_DATA
    add x12, x12, w1, uxtw #2
    ldr w13, [x12]
    cmp w3, #CK_PICKUP
    b.eq 2f
    cmp w3, #CK_SWAP                ; a number key or F with something to put in switches it on
    b.ne 8f
    cbz w13, 8f
    mov w9, #40                     ; the offhand
    cmp w2, #9
    ccmp w2, w9, #4, hs
    b.ne 8f
    ldr x11, [x0, #MN_INV]
    ubfiz x9, x2, #5, #32
    add x11, x11, x9
    ISEMPTY x11
    b.eq 8f
1:  mov w14, #0
    b 3f
2:  cbnz w13, 1b
    add x11, x0, #MN_CARRIED        ; with an empty hand: off
    ISEMPTY x11
    b.ne 8f
    mov w14, #1
3:  str w14, [x12]
    ldr x9, [x0, #MN_BE]
    cbz x9, 4f
    mov w10, #1
    lsl w10, w10, w1
    ldr w11, [x9, #BEC_OFF]
    bic w11, w11, w10
    cmp w14, #0
    csel w10, w10, wzr, ne
    orr w11, w11, w10
    str w11, [x9, #BEC_OFF]
4:  add w0, w14, #1
    ret
8:  mov w0, #0
    ret

.include "statweak.inc"
.include "advweak.inc"
