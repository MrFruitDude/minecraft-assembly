; Test of book.s with screens.s: the recipe book's lists for every grid and tab (written to
; build/t_book/dump.txt for test/book_ref.py), clicks, keys, placing, the faded recipe, saving, and pictures in
; build/t_gui/<w>_book_<name>.bmp.
;   TN=book tools/t.sh book screens gui text assets font json pack item menu recipe options nbt rng model gfx ../test/stub_gui
; needs the player's install, build/pack/26.4.1.pack and an existing build/t_gui.
.include "test.inc"
.include "parity.inc"
.set CAP, 60000
.set GU_W, 32
.set GU_H, 36
; from screens.s
.set UI_ACTION, 0
.set UI_OPT, 8
.set UI_MENU, 16
.set UI_INV, 24
.set UI_VIT, 32
.set UI_WORLDS, 40
.set UI_SERVERS, 48
.set UI_NWORLDS, 56
.set UI_NSERVERS, 60
.set UI_FLAGS, 64
.set UI_TICK, 68
.set UI_MAXHP, 72
.set UI_ARMOR, 76
.set UI_ATTACK, 84
.set UI_ATKDELAY, 88
.set UI_NAME, 104
.set UI_VERSION, 112
.set UI_SPLASH, 120
.set UI_CAUSE, 128
.set UI_NOTE, 152
.set UI_PROGRESS, 148
.set WE_SIZE, 64
.set SV_SIZE, 64
.set VK_RETURN, 36
.set VK_ESC, 53
.set VK_UP, 126
.set VK_DOWN, 125

.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,be,BE_ITEMS+64*SK_SIZE,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,did,40*4,4           ; how often each action was asked for
.zerofill __DATA,__bss,last,8*4,4           ; code, x1, x2, x3 of the last one
.zerofill __DATA,__bss,server,4,2           ; 1 = the game places recipes itself
.zerofill __DATA,__bss,size_w,4,2
.zerofill __DATA,__bss,size_h,4,2
.zerofill __DATA,__bss,size_s,4,2
.zerofill __DATA,__bss,mouse_x,4,2
.zerofill __DATA,__bss,mouse_y,4,2
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,most,4,2           ; quads in the fullest frame
.zerofill __DATA,__bss,with_hud,4,2
.zerofill __DATA,__bss,have_pack,4,2

.macro PSTR text
    .section __TEXT,__cstring,cstring_literals
Lpstr\@: .asciz "\text"
    .section __DATA,__data
    .quad Lpstr\@
.endm
.macro PUTI w, sym, off=0
    adrp x17, \sym@PAGE+\off
    str \w, [x17, \sym@PAGEOFF+\off]
.endm
.macro GETI w, sym, off=0
    adrp x17, \sym@PAGE+\off
    ldr \w, [x17, \sym@PAGEOFF+\off]
.endm
.macro UISTR off, text
    CSTR x9, "\text"
    adrp x17, _ui@GOTPAGE
    ldr x17, [x17, _ui@GOTPAGEOFF]
    str x9, [x17, #\off]
.endm
.macro UIW r, off
    adrp x17, _ui@GOTPAGE
    ldr x17, [x17, _ui@GOTPAGEOFF]
    str \r, [x17, #\off]
.endm
.macro SHOT name
    CSTR x0, "\name"
    bl shot
.endm
.macro OPEN sc
    mov w0, #\sc
    CKCALL _ui_only
.endm

.text
; begin(): a frame's start with the current size and mouse
begin:
    ENTER
    GETI x7, now
    MOV32 w9, 50000000
    add x7, x7, x9
    PUTI x7, now
    ADR x0, verts
    mov w1, #CAP
    GETI w2, size_w
    GETI w3, size_h
    GETI w4, size_s
    GETI w5, mouse_x
    GETI w6, mouse_y
    CKCALL _gui_begin
    LEAVE
; shot(cstr name): draws and saves the frame
shot:
    ENTER 32
    mov x19, x0
    bl begin
    GETI w9, with_hud
    cbz w9, 1f
    CKCALL _ui_hud
1:  CKCALL _ui_draw
    CKCALL _gui_end
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
    GETI w9, most
    cmp w0, w9
    csel w9, w0, w9, hi
    PUTI w9, most
    cmp w0, #0
    cset x0, ne
    mov x2, x19
    CSTR x1, "something drawn"
    bl _t_check
    CKCALL _gui_upload
    adrp x9, _gui@GOTPAGE
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldr w9, [x9, #24]
    cmp w9, #0
    cset x0, eq
    CHECK "quads lost", x9
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    mov x0, x20
    bl _gfx_frame
    GETI w9, size_w
    str x9, [sp]
    str x19, [sp, #8]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_gui/%d_%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE

; press(w0 x, w1 y in GUI pixels, w2 button, w3 mods) / let go: a whole click
click:
    ENTER
    mov w23, w2
    mov w24, w3
    bl point
    GETI w21, mouse_x
    GETI w22, mouse_y
    mov w0, w23
    mov w1, #1
    mov w2, w24
    mov w3, w21
    mov w4, w22
    CKCALL _ui_mouse
    mov w19, w0
    mov w0, w23
    mov w1, #0
    mov w2, w24
    mov w3, w21
    mov w4, w22
    CKCALL _ui_mouse
    mov w0, w19
    LEAVE
; point(w0 x, w1 y): the mouse to that GUI pixel
point:
    ENTER
    GETI w9, size_s
    mul w19, w0, w9
    mul w20, w1, w9
    PUTI w19, mouse_x
    PUTI w20, mouse_y
    bl begin
    LEAVE
; hold(w0 1 down 0 up, w1 button)
hold:
    ENTER
    mov w9, w0
    mov w0, w1
    mov w1, w9
    mov w2, #0
    GETI w3, mouse_x
    GETI w4, mouse_y
    CKCALL _ui_mouse
    LEAVE
; keys(cstr): typed one by one, each with its key press
keys:
    ENTER
    mov x19, x0
1:  ldrb w20, [x19], #1
    cbz w20, 9f
    mov w0, #0x7f                   ; a key without a meaning of its own
    mov w1, #0
    CKCALL _ui_key
    mov w0, w20
    CKCALL _ui_char
    b 1b
9:  LEAVE
key:
    ENTER
    mov w1, #0
    CKCALL _ui_key
    LEAVE

; stack(SK*, cstr item, w2 count)
stack:
    ENTER
    mov x19, x0
    mov w20, w2
    mov x0, x1
    bl _item_find
    tbnz w0, #31, 9f
    mov w1, w0
    mov w2, w20
    mov x0, x19
    bl _item_set
9:  LEAVE
.macro PUT where, off, item, count
    ADR x0, \where
    add x0, x0, #\off
    CSTR x1, "minecraft:\item"
    mov w2, #\count
    bl stack
.endm

.macro CLICK x, y, b=0, m=0
    mov w0, #\x
    mov w1, #\y
    mov w2, #\b
    mov w3, #\m
    bl click
.endm
; IS name, reg, value
.macro IS name, r, v
    mov w9, #\v
    cmp \r, w9
    cset x0, eq
    CHECK "\name", x\r
.endm
.macro EQ name, r, v
    mov w10, \r
    mov w9, #\v
    cmp w10, w9
    cset x0, eq
    CHECK "\name", x10
.endm
.set BX, 54                         ; the book and the menu beside it at 427x240
.set BY, 37
.set MX, 202
.set DUMP, 0x100000
.zerofill __DATA,__bss,dump,DUMP,4
.zerofill __DATA,__bss,dump_n,8,3
.zerofill __DATA,__bss,dropped,4,2

; the game's answer
game:
    ENTER
    ADR x9, last
    stp x0, x1, [x9]
    stp x2, x3, [x9, #16]
    ADR x10, did
    ldr w11, [x10, w0, uxtw #2]
    add w11, w11, #1
    str w11, [x10, w0, uxtw #2]
    cmp w0, #28
    GETI w0, server
    csel w0, w0, wzr, eq
    LEAVE
drop:
    ldr w9, [x0, #SK_COUNT]
    GETI w10, dropped
    add w10, w10, w9
    PUTI w10, dropped
    ret
; count(w0 action) -> how often since the last time
count:
    ADR x9, did
    add x9, x9, w0, uxtw #2
    ldr w0, [x9]
    str wzr, [x9]
    ret

; menu(w0 MK_*): opens it over our inventory
menu:
    ENTER
    mov w19, w0
    ADR x9, be
    mov w1, #0
    sub w10, w19, #MK_FURNACE
    cmp w10, #2
    mov w1, #3
    csel w1, w1, wzr, ls
    csel x3, x9, xzr, ls
    str w1, [x9, #BE_NITEMS]
    ADR x0, mn
    ADR x2, iv
    mov w1, w19
    mov x4, #0
    bl _menu_open
    cmp w0, #1
    cset x0, eq
    CHECK "menu opens", x19
    ADR x0, mn
    ADR x1, drop
    mov x2, #0
    bl _menu_set_drop
    mov w0, #0
    bl _ui_only
    ADR x0, mn
    CSTR x1, "Menu"
    CKCALL _ui_container
    LEAVE

setup:
    ENTER
    adrp x19, _ui@GOTPAGE
    ldr x19, [x19, _ui@GOTPAGEOFF]
    ADR x9, game
    str x9, [x19, #UI_ACTION]
    ADR x9, iv
    str x9, [x19, #UI_INV]
    mov w9, #1
    str w9, [x19, #UI_FLAGS]
    LEAVE

; say(w0 number, w1 character after it): one more number in the dump
say:
    ENTER 32
    GETI x19, dump_n
    ADR x20, dump
    MOV32 w9, DUMP-64
    cmp x19, x9
    b.hs 9f
    str x0, [sp]
    str x1, [sp, #8]
    add x0, x20, x19
    mov x1, #32
    CSTR x2, "%d%c"
    bl _snprintf
    add x19, x19, w0, uxtw
    PUTI x19, dump_n
9:  LEAVE
; lists(w0 MK_*): every tab of that menu's open book as "kind tab: display display;..." lines
lists:
    ENTER
    mov w19, w0
    bl menu
    CKCALL _book_buttons
    mov w20, w1
    mov w21, #0
1:  mov w0, #BX-20
    mov w9, #27
    mov w10, #BY+10
    madd w1, w21, w9, w10
    mov w2, #0
    mov w3, #0
    bl click
    CKCALL _book_buttons
    mov w22, w0
    ldrb w23, [x3, w21, uxtw]
    mov w0, w19
    mov w1, #' '
    bl say
    mov w0, w23
    mov w1, #':'
    bl say
    mov w24, #0
2:  cmp w24, w22
    b.hs 4f
    mov w0, w24
    CKCALL _book_button
    mov x25, x0
    mov w26, w1
3:  ldrh w0, [x25], #2
    and w0, w0, #0x7fff
    subs w26, w26, #1
    mov w1, #' '
    mov w9, #';'
    csel w1, w9, w1, eq
    bl say
    cbnz w26, 3b
    add w24, w24, #1
    b 2b
4:  mov w0, #-1
    mov w1, #10
    bl say
    add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    LEAVE

learn:                              ; learn(cstr name)
    ENTER
    bl _recipe_find
    mov w19, w0
    mvn w0, w0
    lsr w0, w0, #31
    CHECK "recipe exists", x19
    mov w0, w19
    CKCALL _book_learn
    LEAVE
.macro LEARN n
    CSTR x0, "minecraft:\n"
    bl learn
.endm
; have(SK*) -> prints nothing: w0 item count of a slot
.macro GRID n
    ADR x9, mn
    ldr w9, [x9, #MN_CRAFT+(\n)*SK_SIZE+SK_COUNT]
.endm

FN _main
    ENTER 32
    mov w0, #60
    bl _alarm
    bl _assets_open
    cbnz w0, 1f
    CSTR x0, "build/t_book/test.pack" ; the pack with the unlock table, while the real one lacks it
    bl _pack_open
    cbz w0, 2f
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 2f
1:  CSTR x0, "SKIP: no Minecraft install or no pack"
    bl _rt_log
    b 99f
2:  bl _recipe_init
    bl _model_init
    CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    CKCALL _book_init
    EQ "displays", w0, 1798
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f800000
    str w9, [x19, #FP_DAY]
    MOV64 x9, 100000000000
    PUTI x9, now
    bl setup
    mov w0, #854
    mov w1, #480
    mov w2, #2
    bl size
    bl plain_book
    bl few
    bl all
    bl searching
    bl furnace
    bl narrow
    bl saving
    bl unlocking
    bl remote
    GETI w9, most
    str x9, [sp]
    CSTR x0, "fullest frame: %ld quads\n"
    bl _printf
99: CSTR x0, "book"
    bl _t_done
    LEAVE
size:
    PUTI w0, size_w
    PUTI w1, size_h
    PUTI w2, size_s
    b _gfx_resize

; nothing known: the button, opening, an empty book
plain_book:
    ENTER
    mov w0, #MK_INVENTORY
    bl menu
    mov w0, #20
    mov w1, #20
    bl point
    SHOT book_closed
    mov w0, #29
    bl count
    CLICK 125+104+5, 98+5
    mov w0, #29
    bl count
    EQ "settings told", w0, 1
    adrp x9, _book_open@PAGE
    ldrb w9, [x9, _book_open@PAGEOFF]
    EQ "book open", w9, 1
    CKCALL _book_buttons
    mov w19, w1
    EQ "no buttons", w0, 0
    EQ "only the search tab", w19, 1
    SHOT book_empty
    LEAVE

; a few recipes, items in hand and in the inventory
few:
    ENTER
    LEARN oak_planks
    EQ "new", w0, 1
    LEARN oak_planks
    EQ "not new", w0, 0
    LEARN stick
    LEARN torch
    LEARN wooden_pickaxe
    LEARN crafting_table
    LEARN chest
    LEARN iron_ingot_from_smelting_iron_ore
    PUT iv, 0, oak_planks, 20
    PUT iv, SK_SIZE, stick, 5
    PUT iv, 2*SK_SIZE, coal, 3
    mov w0, #MK_INVENTORY
    bl menu
    CKCALL _book_buttons            ; planks, stick, torch, crafting table fit 2x2
    EQ "four fit the inventory", w0, 4
    mov w0, #2
    mov w1, #2
    bl point
    SHOT book_few                   ; the new ones squeeze
    mov w0, #MK_CRAFTING
    bl menu
    CKCALL _book_buttons
    mov w19, w1
    EQ "six fit the table", w0, 6
    EQ "five tabs but redstone", w19, 4
    SHOT book_table
    CLICK BX+110+5, BY+12+5         ; only what can be made: not the planks
    CKCALL _book_buttons
    EQ "five can be made", w0, 5
    SHOT book_filter
    ; place each: the first button
    mov w0, #0
    CKCALL _book_button
    ldrh w19, [x0]
    and w19, w19, #0x7fff
    mov w0, #30
    bl count
    CLICK BX+11+5, BY+31+5
    mov w0, #30
    bl count
    EQ "placed", w0, 1
    bl grid
    cmp w0, #0
    cset x0, ne
    CHECK "something in the grid", x19
    ADR x9, mn
    ldr w9, [x9, #MN_CRAFT+SK_COUNT]
    cmp w9, #0
    cset x0, gt
    CHECK "a result", x9
    SHOT book_placed
    bl grid
    mov w20, w0
    CLICK BX+11+5, BY+31+5, 0, 1    ; with Shift: more
    bl grid
    cmp w0, w20
    cset x0, hi
    CHECK "Shift places more", x20
    CLICK BX+110+5, BY+12+5
    ; a stack in hand: clicks on the book throw nothing
    ADR x0, mn
    add x0, x0, #MN_CARRIED
    CSTR x1, "minecraft:stone"
    mov w2, #7
    bl stack
    PUTI wzr, dropped
    CLICK BX+3, BY+100
    CLICK BX+11+5, BY+31+5
    CLICK BX-20, BY+10+27
    CLICK BX+60, BY+150
    ADR x9, mn
    ldr w9, [x9, #MN_CARRIED+SK_COUNT]
    EQ "still in hand", w9, 7
    GETI w9, dropped
    EQ "nothing thrown", w9, 0
    CLICK 5, 5
    ADR x9, mn
    ldr w9, [x9, #MN_CARRIED+SK_COUNT]
    EQ "thrown beside it", w9, 0
    ADR x0, mn
    CKCALL _menu_close
    LEAVE
grid:
    ADR x9, mn
    add x9, x9, #MN_CRAFT+SK_SIZE+SK_COUNT
    mov w10, #9
    mov w0, #0
1:  ldr w11, [x9], #SK_SIZE
    add w0, w0, w11
    subs w10, w10, #1
    b.ne 1b
    ret

; every recipe: all lists into the dump, the faded recipe, the choice, pages
all:
    ENTER
    mov w19, #0
1:  mov w0, w19
    CKCALL _book_learn
    add w19, w19, #1
    mov w9, #4096
    cmp w19, w9
    b.lo 1b
    ADR x0, _book_open
    mov w9, #0x01010101
    str w9, [x0]
    bl _rt_time_ns
    mov x20, x0
    mov w0, #MK_CRAFTING
    bl menu
    CKCALL _book_buttons
    bl _rt_time_ns
    sub x0, x0, x20
    mov x9, #1000
    udiv x9, x0, x9
    str x9, [sp, #-16]!
    CSTR x0, "all recipes sorted into the book in %ld us\n"
    bl _printf
    add sp, sp, #16
    PUTI xzr, dump_n
    mov w0, #MK_INVENTORY
    bl lists
    mov w0, #MK_CRAFTING
    bl lists
    mov w0, #MK_FURNACE
    bl lists
    mov w0, #MK_BLAST
    bl lists
    mov w0, #MK_SMOKER
    bl lists
    CKCALL _book_reset              ; a small book, learned one by one in no order: 60 recipes
    ADR x0, _book_open
    mov w9, #0x01010101
    str w9, [x0]
    mov w0, #MK_CRAFTING
    bl menu
    mov w20, #60
    mov w19, #11
2:  mov w9, #397
    add w19, w19, w9
    mov w9, #2107
    cmp w19, w9
    sub w10, w19, w9
    csel w19, w10, w19, hs
    mov w0, w19
    CKCALL _book_learn
    cbz w0, 2b
    mov w0, #'L'
    neg w0, w0
    mov w1, #' '
    bl say
    mov w0, w19
    mov w1, #10
    bl say
    CKCALL _book_buttons            ; it goes into the list now
    subs w20, w20, #1
    b.ne 2b
    mov w0, #MK_CRAFTING
    bl lists
    mov w0, #MK_FURNACE
    bl lists
    mov w19, #0                     ; all again for what follows
3:  mov w0, w19
    CKCALL _book_learn
    add w19, w19, #1
    mov w9, #4096
    cmp w19, w9
    b.lo 3b
    CSTR x0, "build/t_book/dump.txt"
    ADR x1, dump
    GETI x2, dump_n
    bl _rt_write_file
    mov w0, #MK_CRAFTING
    bl menu
    CLICK BX-20, BY+10+27           ; equipment
    mov w0, #BX+97
    mov w1, #BY+140
    bl point
    SHOT book_all
    CLICK BX+97, BY+140
    CKCALL _book_buttons
    EQ "second page", w2, 1
    CLICK BX+42, BY+140
    CKCALL _book_buttons
    EQ "first page", w2, 0
    ; a recipe without the items: faded, and refused the second time
    CLICK BX-20, BY+10
    mov w19, #0                     ; the first button that cannot be made
2:  mov w0, w19
    CKCALL _book_button
    ldrh w9, [x0]
    tbz w9, #15, 3f
    add w19, w19, #1
    cmp w19, #20
    b.lo 2b
3:  mov w9, #5
    udiv w10, w19, w9
    msub w11, w10, w9, w19
    mov w9, #25
    mov w12, #BX+16
    madd w20, w11, w9, w12
    mov w12, #BY+36
    madd w21, w10, w9, w12
    mov w0, w20
    mov w1, w21
    mov w2, #0
    mov w3, #0
    bl click
    CKCALL _book_faded
    cmp w0, #1
    cset x0, hi
    CHECK "faded recipe", x19
    SHOT book_faded
    mov w0, #MX+30+8
    mov w1, #BY+17+8
    bl point
    SHOT book_faded_tip
    CLICK MX+30+8, BY+17+8          ; a click on the grid ends it
    CKCALL _book_faded
    EQ "gone", w0, 0
    ; a button with several recipes
    mov w19, #0
4:  mov w0, w19
    CKCALL _book_button
    cmp w1, #4
    b.hi 5f
    add w19, w19, #1
    cmp w19, #20
    b.lo 4b
5:  mov w22, w1
    mov w9, #5
    udiv w10, w19, w9
    msub w11, w10, w9, w19
    mov w9, #25
    mov w12, #BX+16
    madd w20, w11, w9, w12
    mov w12, #BY+36
    madd w21, w10, w9, w12
    mov w0, w20
    mov w1, w21
    bl point
    SHOT book_tip
    mov w0, w20
    mov w1, w21
    mov w2, #1
    mov w3, #0
    bl click
    CKCALL _book_choice
    cmp w0, w22
    cset x0, eq
    CHECK "choice of all", x22
    CKCALL _book_choice
    mov w20, w1
    mov w21, w2
    add w0, w20, #10
    add w1, w21, #10
    bl point
    SHOT book_choice
    mov w0, #VK_ESC
    bl key
    CKCALL _book_choice
    EQ "Escape closes the choice", w0, 0
    CKCALL _ui_top
    EQ "not the screen", w0, 22
    LEAVE

; the search field and the keys
searching:
    ENTER
    mov w0, #MK_CRAFTING
    bl menu
    CLICK BX+60, BY+20
    CSTR x0, "e1 "
    bl keys
    CKCALL _ui_top
    EQ "e does not close it", w0, 22
    mov w0, #2
    mov w1, #2
    bl point
    CKCALL _book_buttons
    EQ "nothing is called that", w0, 0
    mov w0, #MK_CRAFTING
    bl menu
    CSTR x0, "t"                    ; without the focus nothing is typed
    bl keys
    CKCALL _book_buttons
    cmp w0, #300
    cset x0, hi
    CHECK "all there", x19
    mov w0, #17                     ; T focuses the field, its letter is swallowed
    bl key
    mov w0, #'t'
    CKCALL _ui_char
    CSTR x0, "pickaxe"
    bl keys
    CKCALL _book_buttons
    EQ "pickaxes", w0, 6
    SHOT book_search
    mov w0, #MK_CRAFTING
    bl menu
    CLICK BX+12, BY+20              ; the magnifier
    CSTR x0, "minecraft:_pickaxe"
    bl keys
    CKCALL _book_buttons
    EQ "pickaxes by id", w0, 6
    mov w0, #MK_CRAFTING
    bl menu
    CLICK BX+12, BY+20
    CSTR x0, "mod:pickaxe"
    bl keys
    CKCALL _book_buttons
    EQ "none of a mod", w0, 0
    CLICK BX+3, BY+100              ; elsewhere: the focus goes, E closes
    mov w0, #14
    bl key
    CKCALL _ui_top
    EQ "E closes it", w0, 0
    LEAVE

furnace:
    ENTER
    PUT iv, 0, iron_ore, 9
    PUT iv, SK_SIZE, coal, 5
    mov w0, #MK_FURNACE
    bl menu
    CLICK BX+110+5, BY+12+5
    CKCALL _book_buttons
    mov w19, w0
    cmp w19, #0
    cset x0, ne
    CHECK "ore can be smelted", x19
    mov w0, #30
    bl count
    CLICK BX+16, BY+36, 0, 1
    mov w0, #30
    bl count
    EQ "placed in the furnace", w0, 1
    ADR x9, be
    ldr w9, [x9, #BE_ITEMS+SK_COUNT]
    EQ "all of it", w9, 9
    ADR x9, last
    ldr x9, [x9, #8]
    ADR x10, be
    cmp x9, x10
    cset x0, eq
    CHECK "told which furnace", x9
    SHOT book_furnace
    CLICK BX+110+5, BY+12+5
    CLICK BX+16, BY+36
    CKCALL _book_faded
    SHOT book_furnace_faded
    ADR x0, be
    add x0, x0, #BE_ITEMS
    bl _item_clear
    LEAVE

; a window too narrow for both: the book lies over the menu
narrow:
    ENTER
    mov w0, #640
    mov w1, #480
    mov w2, #2
    bl size
    PUT iv, 0, oak_planks, 20
    mov w0, #MK_CRAFTING
    bl menu
    mov w0, #160
    mov w1, #150
    bl point
    SHOT book_narrow
    ADR x9, mn
    add x9, x9, #MN_CARRIED
    str xzr, [x9]
    CLICK 160, 175                  ; over a slot of the menu below
    ADR x9, mn
    ldr w9, [x9, #MN_CARRIED+SK_COUNT]
    EQ "the menu below gets nothing", w9, 0
    mov w0, #VK_ESC
    bl key
    CKCALL _ui_top
    EQ "Escape closes only the book", w0, 22
    adrp x9, _book_open@PAGE
    ldrb w9, [x9, _book_open@PAGEOFF]
    EQ "book closed", w9, 0
    mov w0, #VK_ESC
    bl key
    CKCALL _ui_top
    EQ "then the screen", w0, 0
    mov w0, #854
    mov w1, #480
    mov w2, #2
    bl size
    LEAVE

; written and read back
saving:
    ENTER 16
    CKCALL _book_reset
    LEARN stick
    LEARN oak_planks
    LEARN waxed_cut_copper_stairs_from_honeycomb
    adrp x9, _book_open@PAGE
    add x9, x9, _book_open@PAGEOFF
    mov w10, #0x0100
    str w10, [x9]
    adrp x9, _book_filter@PAGE
    add x9, x9, _book_filter@PAGEOFF
    MOV32 w10, 0x01000000
    str w10, [x9]
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, nw
    CKCALL _book_nbt_write
    ADR x0, nw
    bl _nbtw_end
    CKCALL _book_reset
    ADR x9, nw
    ldp x1, x2, [x9]
    ADR x0, nv
    bl _nbtr_root
    ADR x0, nv
    CKCALL _book_nbt_read
    adrp x9, _book_open@PAGE
    ldr w9, [x9, _book_open@PAGEOFF]
    EQ "open kept", w9, 0x100
    adrp x9, _book_filter@PAGE
    ldrb w9, [x9, _book_filter@PAGEOFF+3]
    EQ "filter kept", w9, 1
    mov w19, #0
    mov w20, #0
    ADR x10, _book_known
1:  ldrb w9, [x10, w19, uxtw]
    and w9, w9, #1
    add w20, w20, w9
    add w19, w19, #1
    mov w9, #4096
    cmp w19, w9
    b.lo 1b
    EQ "recipes kept", w20, 3
    LEARN stick
    EQ "stick is known", w0, 0
    ADR x0, nw
    bl _nbtw_free
    LEAVE

; what the player has teaches recipes
.macro TICK water, name, v
    ADR x0, iv
    mov w1, #\water
    CKCALL _book_tick
    EQ "\name", w0, \v
.endm
unlocking:
    ENTER
    CSTR x0, "mcasm/recipe_unlocks"
    mov x1, #0
    bl _json_file
    cbnz x0, 1f
    CSTR x0, "SKIP: no unlock table in the pack"
    bl _rt_log
    b 9f
1:  CKCALL _book_reset
    ADR x0, iv
    mov w1, #0
    mov x2, #IV_N*SK_SIZE
    bl _memset
    TICK 0, "the crafting table at once", 1
    TICK 0, "nothing new", 0
    GOT x19, _book_seat             ; another player in the seat, with the same things: serve.s starts one with zeros
11: ldr x0, [x19], #8
    cbz x0, 12f
    ldr x2, [x19], #8
    mov w1, #0
    bl _memset
    b 11b
12: TICK 0, "another player with the same learns it too", 1
    TICK 0, "and then nothing new", 0
    LEARN crafting_table
    EQ "known", w0, 0
    PUT iv, 40*SK_SIZE, oak_log, 1
    TICK 0, "a log in the other hand", 3
    LEARN oak_planks
    EQ "planks known", w0, 0
    LEARN charcoal
    EQ "charcoal known", w0, 0
    TICK 1, "in water", 11
    LEARN oak_boat
    EQ "boat known", w0, 0
    mov w19, #0                     ; ten slots with the same: the chest
2:  ADR x0, iv
    add x0, x0, x19, lsl #5
    CSTR x1, "minecraft:oak_log"
    mov w2, #1
    bl stack
    add w19, w19, #1
    cmp w19, #8
    b.lo 2b
    TICK 1, "nine slots", 0
    PUT iv, 20*SK_SIZE, oak_log, 1
    TICK 1, "ten slots", 1
    LEARN chest
    EQ "chest known", w0, 0
    ADR x9, iv                      ; taking a crafted result teaches it too
    str wzr, [x9, #SK_COUNT]
    CKCALL _book_reset
    PUT iv, 0, oak_planks, 2
    mov w0, #MK_INVENTORY
    bl menu
    PUT mn, MN_CRAFT+SK_SIZE, oak_planks, 1
    PUT mn, MN_CRAFT+3*SK_SIZE, oak_planks, 1
    ADR x0, mn
    bl _menu_changed
    CLICK 125+154+4, 37+28+4
    ADR x9, mn
    ldr w9, [x9, #MN_CARRIED+SK_COUNT]
    EQ "four sticks", w9, 4
    LEARN stick
    EQ "sticks known", w0, 0
    ADR x9, mn
    add x9, x9, #MN_CARRIED
    str xzr, [x9]
    ADR x0, iv
    mov w1, #0
    mov x2, #IV_N*SK_SIZE
    bl _memset
    PUT iv, 0, oak_planks, 20
    mov w0, #0                      ; the rest wants all recipes again
3:  mov w19, w0
    CKCALL _book_learn
    add w0, w19, #1
    mov w9, #4096
    cmp w0, w9
    b.lo 3b
9:  LEAVE

; a server places: the display number goes out, its answer fades the recipe
remote:
    ENTER
    mov w9, #1
    PUTI w9, server
    adrp x9, _book_open@PAGE
    mov w10, #1
    str w10, [x9, _book_open@PAGEOFF]
    mov w0, #MK_CRAFTING
    bl menu
    CLICK BX+115, BY+17             ; one that can be made: the other kind is not asked for twice
    mov w0, #28
    bl count
    mov w0, #0
    CKCALL _book_button
    ldrh w19, [x0]
    CLICK BX+16, BY+36, 0, 1
    mov w0, #28
    bl count
    EQ "asked the server", w0, 1
    bl grid
    EQ "nothing done here", w0, 0
    CKCALL _book_ghost
    CKCALL _book_faded
    cmp w0, #1
    cset x0, hi
    CHECK "its answer fades", x19
    CLICK BX+3, BY+100              ; R repeats the last one
    mov w0, #15
    bl key
    mov w0, #28
    bl count
    EQ "R asks again", w0, 1
    LEAVE
