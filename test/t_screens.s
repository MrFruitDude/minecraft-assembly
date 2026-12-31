; Test of screens.s: every screen drawn at two GUI scales into build/t_gui/<w>_<name>.bmp, and clicks, keys,
; typing, dragging and rebinding checked by what the game is told and what the menus hold.
;   tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx ime ../test/stub_gui
; needs a gfx.s with _gfx_set_gui (build/patches/gui.patch) and an existing build/t_gui.
; Without the pack or the models: ASFLAGS="-Wa,-defsym,BARE=1" before it.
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

; input methods (ime.s): FOCUS 1 = a field would take a composition; CARET where it would be drawn, in GUI pixels.
; Build with ime added to the modules
.globl _win_state
.zerofill __DATA,__bss,_win_state,192,4
.macro FOCUS name, want
    CKCALL _ui_text_focus
    cmp w0, #\want
    cset x0, eq
    CHECK "\name", x0
.endm
.macro CARET name, x, y, h
    adrp x9, _ime_state@GOTPAGE
    ldr x9, [x9, _ime_state@GOTPAGEOFF]
    ldp w10, w11, [x9, #60]
    ldr w12, [x9, #68]
    mov w13, \x
    mov w14, \y
    cmp w10, w13
    ccmp w11, w14, #0, eq
    ccmp w12, #\h, #0, eq
    cset x0, eq
    orr x9, x10, x11, lsl #32
    CHECK "\name", x9
.endm
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,be,BE_ITEMS+64*SK_SIZE,4
.zerofill __DATA,__bss,worlds,5*WE_SIZE,4
.zerofill __DATA,__bss,servers,4*SV_SIZE,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,did,40*4,4           ; how often each action was asked for
.zerofill __DATA,__bss,last,8*4,4           ; code, x1, x2, x3 of the last one
.zerofill __DATA,__bss,said,256,4           ; text of the last UA_CHAT or UA_CONNECT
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
; the game's answer: counts, remembers, lets every slot click through
game:
    ENTER
    ADR x9, last
    stp x0, x1, [x9]
    stp x2, x3, [x9, #16]
    ADR x10, did
    ldr w11, [x10, w0, uxtw #2]
    add w11, w11, #1
    str w11, [x10, w0, uxtw #2]
    cmp w0, #18
    ccmp w0, #9, #4, ne
    b.ne 1f
    ADR x0, said
    mov x2, #256
    bl _strlcpy
1:  ADR x9, last
    ldr w9, [x9]
    cmp w9, #16                     ; UA_LEAVE: to the title from inside the action, as the game does
    b.ne 2f
    mov w0, #1
    bl _ui_only
2:  mov x0, #0
    LEAVE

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

.section __DATA,__data
.p2align 3
gear:
.irp n, diamond_sword, golden_pickaxe, bow, oak_log, stone, torch, bread, water_bucket, shield
    PSTR "minecraft:\n"
.endr
store:
.irp n, cobblestone, iron_ingot, coal, oak_stairs, glass, chest, furnace, crafting_table, golden_apple, potion, enchanted_book, redstone, ender_pearl, diamond, red_wool, apple
    PSTR "minecraft:\n"
.endr
.text

setup:
    ENTER 32
    adrp x19, _ui@GOTPAGE
    ldr x19, [x19, _ui@GOTPAGEOFF]
    ADR x9, game
    str x9, [x19, #UI_ACTION]
    ADR x9, iv
    str x9, [x19, #UI_INV]
    ADR x9, vit
    str x9, [x19, #UI_VIT]
    MOV32 w10, 0x41a00000           ; 20
    str w10, [x19, #UI_MAXHP]
    str w10, [x9, #VT_HEALTH]
    MOV32 w10, 0x40a00000
    str w10, [x9, #VT_SAT]
    mov w10, #20
    str w10, [x9, #VT_FOOD]
    mov w10, #300
    str w10, [x9, #VT_AIR]
    MOV32 w10, 0x3f000000
    str w10, [x9, #VT_XPPROG]
    mov w10, #27
    str w10, [x9, #VT_XPLEVEL]
    mov w10, #1234
    str w10, [x9, #VT_SCORE]
    MOV32 w10, 0x3f800000
    str w10, [x19, #UI_ATTACK]
    UISTR UI_NAME, "Player"
    UISTR UI_VERSION, "Test 26.4.1"
    UISTR UI_SPLASH, "Hand-written!"
    UISTR UI_CAUSE, "Player fell from a high place"
    ADR x20, worlds
    str x20, [x19, #UI_WORLDS]
    mov w9, #5
    str w9, [x19, #UI_NWORLDS]
    CSTR x9, "New World"
    CSTR x10, "New World"
    CSTR x11, "26.4.1"
    MOV64 x12, 1766000000000
    stp x9, x10, [x20]
    str x12, [x20, #16]
    str x11, [x20, #32]
    CSTR x9, "Hardcore attempt"
    stp x9, x10, [x20, #64]
    str x12, [x20, #64+16]
    str x11, [x20, #64+32]
    mov w10, #1
    str w10, [x20, #64+28]
    CSTR x9, "Creative test"
    CSTR x10, "creative_test"
    stp x9, x10, [x20, #128]
    str x12, [x20, #128+16]
    str x11, [x20, #128+32]
    mov w10, #1
    mov w11, #2
    stp w10, w11, [x20, #128+24]
    CSTR x9, "Open elsewhere"
    stp x9, x9, [x20, #192]
    str x12, [x20, #192+16]
    mov w10, #4
    str w10, [x20, #192+28]
    CSTR x9, "Damaged"
    stp x9, x9, [x20, #256]
    str x12, [x20, #256+16]
    mov w10, #8
    str w10, [x20, #256+28]
    ADR x20, servers
    str x20, [x19, #UI_SERVERS]
    mov w9, #4
    str w9, [x19, #UI_NSERVERS]
    CSTR x9, "A Server"
    CSTR x10, "localhost"
    CSTR x11, "\302\247aGreen message\302\247r of the day\nand its second line"
    stp x9, x10, [x20]
    str x11, [x20, #16]
    mov w9, #1
    mov w10, #42
    stp w9, w10, [x20, #32]
    mov w9, #3
    mov w10, #20
    stp w9, w10, [x20, #40]
    CSTR x9, "Down"
    CSTR x10, "localhost:1"
    stp x9, x10, [x20, #64]
    mov w9, #2
    str w9, [x20, #64+32]
    CSTR x9, "Asking"
    stp x9, x10, [x20, #128]
    CSTR x9, "No counts"
    stp x9, x10, [x20, #192]
    mov w9, #1
    mov w10, #700
    stp w9, w10, [x20, #192+32]
    mov x9, #-1
    str x9, [x20, #192+40]
    ; inventory
    ADR x21, gear
    ADR x22, iv
    mov w23, #0
1:  ldr x1, [x21], #8
    mov x0, x22
    mov w2, #1
    cmp w23, #3
    ccmp w23, #6, #2, hs
    mov w9, #64
    csel w2, w9, w2, ls
    cmp w23, #3
    csinc w2, w2, wzr, hs
    bl stack
    add x22, x22, #SK_SIZE
    add w23, w23, #1
    cmp w23, #9
    b.lo 1b
    mov w9, #300
    ADR x10, iv
    str w9, [x10, #SK_DAMAGE]
    PUT iv, 9*32, cobblestone, 64
    PUT iv, 10*32, cobblestone, 12
    PUT iv, 20*32, diamond, 5
    PUT iv, 35*32, ender_pearl, 16
    PUT iv, 36*32, iron_boots, 1
    PUT iv, 37*32, golden_leggings, 1
    PUT iv, 38*32, leather_chestplate, 1
    PUT iv, 39*32, diamond_helmet, 1
    PUT iv, 40*32, shield, 1
    ; the sword: named and enchanted
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, nw
    CSTR x1, "minecraft:enchantments"
    bl _nbtw_begin
    ADR x0, nw
    CSTR x1, "minecraft:sharpness"
    mov x2, #5
    bl _nbtw_int
    ADR x0, nw
    CSTR x1, "minecraft:mending"
    mov x2, #1
    bl _nbtw_int
    ADR x0, nw
    bl _nbtw_end
    ADR x0, nw
    CSTR x1, "minecraft:damage"
    mov x2, #300
    bl _nbtw_int
    ADR x0, nw
    CSTR x1, "minecraft:custom_name"
    CSTR x2, "Old Friend"
    bl _nbtw_string
    ADR x0, nw
    bl _nbtw_end
    ADR x0, nv
    ADR x9, nw
    ldp x1, x2, [x9]
    bl _nbtr_root
    ADR x0, iv
    ADR x1, nv
    GETI w9, have_pack
    cbnz w9, 2f
    bl _item_comp_set
2:  ; a container's contents
    ADR x21, store
    ADR x22, be
    add x22, x22, #BE_ITEMS
    mov w23, #0
3:  ldr x1, [x21], #8
    mov x0, x22
    mov w2, #1
    bl stack
    add x22, x22, #2*SK_SIZE
    add w23, w23, #1
    cmp w23, #16
    b.lo 3b
    LEAVE

; called(cstr want or 0, cstr custom or 0, cstr title or 0, w3 1 = title is {raw: }) -> w0 1 when a written book with these is called
; want; 0 = as one with nothing. Through the pointer that work.s asks
called:
    ENTER 2*SK_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    cbz x20, 1f
    ADR x0, nw
    CSTR x1, "minecraft:custom_name"
    mov x2, x20
    bl _nbtw_string
1:  cbz x21, 3f
    ADR x0, nw
    CSTR x1, "minecraft:written_book_content"
    bl _nbtw_begin
    ADR x0, nw
    CSTR x1, "title"
    mov x2, x21
    cbz w22, 2f
    bl _nbtw_begin
    ADR x0, nw
    CSTR x1, "raw"
    mov x2, x21
    bl _nbtw_string
    ADR x0, nw
    bl _nbtw_end
    b 21f
2:  bl _nbtw_string
21: ADR x0, nw
    CSTR x1, "author"
    CSTR x2, "Somebody"
    bl _nbtw_string
    ADR x0, nw
    bl _nbtw_end
3:  ADR x0, nw
    bl _nbtw_end
    ADR x0, nv
    ADR x9, nw
    ldp x1, x2, [x9]
    bl _nbtr_root
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    mov x0, sp
    CSTR x1, "written_book"
    mov w2, #1
    bl stack
    ldp q0, q1, [sp]
    stp q0, q1, [sp, #SK_SIZE]
    mov x0, sp
    ADR x1, nv
    bl _item_comp_set
    GOT x23, _work_name_fn
    ldr x23, [x23]
    cbnz x19, 4f
    add x0, sp, #SK_SIZE
    blr x23
    mov x19, x0
4:  mov x0, sp
    blr x23
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
.macro ARG r, text
    .ifc "\text","-"
    mov \r, #0
    .else
    CSTR \r, "\text"
    .endif
.endm
.macro CALLED name, want, custom, title, raw=0
    ARG x0, "\want"
    ARG x1, "\custom"
    ARG x2, "\title"
    mov w3, #\raw
    bl called
    CHECK "\name", xzr
.endm
names:
    ENTER
    GETI w9, have_pack
    cbnz w9, 9f
    CALLED "a book has its title", "My Diary", "-", "My Diary"
    CALLED "in both forms", "My Diary", "-", "My Diary", 1
    CALLED "a given name comes first", "Mine", "Mine", "My Diary", 1
    CALLED "a blank title is none", "-", "-", " \342\200\200\343\200\200\302\240\011"
    CALLED "U+200B is not blank", "\342\200\213", "-", "\342\200\213"
9:  LEAVE

; widths(): a line that starts bold because the one before ended so, and stops being it, is as wide as it is drawn
widths:
    ENTER 32
    CSTR x9, "iiii\302\247riiiiiiii"
    str x9, [sp]
    mov w10, #15
    str w10, [sp, #8]               ; TL_LEN
    str wzr, [sp, #12]              ; TL_COLOR
    mov w10, #2                     ; TF_BOLD
    str w10, [sp, #16]              ; TL_FLAGS
    bl begin
    mov x0, sp
    mov w1, #10
    mov w2, #10
    mov w3, #-1
    mov w4, #0
    CKCALL _text_line
    mov w19, w0
    CKCALL _gui_end
    mov x0, sp
    CKCALL _text_line_width
    cmp w0, w19
    ccmp w0, #0, #4, eq
    cset x9, ne
    orr x10, x0, x19, lsl #32
    mov x0, x9
    CHECK "a line that stops being bold is as wide as drawn", x10
    LEAVE

; menu(w0 MK_*, w1 slots of the container): opens it in mn and shows it
menu:
    ENTER
    mov w19, w0
    ADR x9, be
    str w1, [x9, #BE_NITEMS]
    ADR x0, mn
    ADR x2, iv
    mov x3, x9
    cmp w1, #0
    csel x3, x3, xzr, ne
    mov w1, w19
    mov x4, #0
    bl _menu_open
    cmp w0, #1
    cset x0, eq
    CHECK "menu opens", x19
    ADR x0, mn
    mov x1, #0
    cmp w19, #0
    b.eq 1f
    adrp x9, titles@PAGE
    add x9, x9, titles@PAGEOFF
    ldr x0, [x9, w19, uxtw #3]
    bl _gui_tr
    mov x1, x0
    ADR x0, mn
1:  mov w9, #1
    mov w20, #0
    bl 2f
    CKCALL _ui_only_container
    LEAVE
2:  ret
.section __DATA,__data
.p2align 3
titles:
.irp n, inventory, crafting, chest, furnace, blast_furnace, smoker, dispenser, hopper, shulkerBox
    PSTR "container.\n"
.endr
.text
; _ui_only_container(MN*, title): alone on the screen
FN _ui_only_container
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov w0, #0
    bl _ui_only
    ldp x0, x1, [sp, #16]
    bl _ui_container
    ldp x29, x30, [sp], #32
    ret

.zerofill __DATA,__bss,woken,8,3
.comm _bg_sleeping, 4, 2
FN _bg_wake
    ADR x9, _bg_sleeping
    str wzr, [x9]
    ADR x9, woken
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _play_command
    ADR x9, woken
    ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
    ret
FN _main
    ENTER 32
    mov w0, #60                     ; a loop without end ends the test
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _rt_log
    b 99f
1:  mov w0, #-1
.ifndef BARE
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
.endif
    PUTI w0, have_pack
    cbnz w0, 2f
    bl _recipe_init
    bl _model_init
2:  CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f800000
    str w9, [x19, #FP_DAY]
    MOV32 w9, 0x3e99999a
    MOV32 w10, 0x3f19999a
    stp w9, w9, [x19, #FP_FOG]
    str w10, [x19, #FP_FOG+8]
    stp w9, w9, [x19, #FP_SKYTOP]
    str w10, [x19, #FP_SKYTOP+8]
    MOV64 x9, 100000000000
    PUTI x9, now
    bl setup
    mov w0, #854
    mov w1, #480
    mov w2, #2
    bl pictures
    mov w0, #1281
    mov w1, #722
    mov w2, #2
    bl pictures
    bl names
    bl widths
    bl clicks
    CKCALL _gui_pixels              ; the atlas as it is now, to look at
    mov x1, x0
    MOV32 w2, 2048*2048*4
    CSTR x0, "build/t_gui/atlas.rgba"
    bl _rt_write_file
    GETI w9, most
    str x9, [sp]
    CSTR x0, "fullest frame: %ld quads\n"
    bl _printf
99: CSTR x0, "screens"
    bl _t_done
    LEAVE

; pictures(w0 w, w1 h, w2 scale)
pictures:
    ENTER
    PUTI w0, size_w
    PUTI w1, size_h
    PUTI w2, size_s
    bl _gfx_resize
    PUTI wzr, with_hud
    mov w0, #150
    mov w1, #130
    bl point
    UIW wzr, UI_FLAGS
    OPEN 1
    SHOT title
    FOCUS "the title has no field", 0
    OPEN 2
    SHOT worlds
    mov w0, #213                    ; one selected, then its delete button
    adrp x9, _gui@GOTPAGE
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldp w19, w20, [x9, #GU_W]
    lsr w19, w19, #1
    mov w0, w19
    mov w1, #60
    mov w2, #0
    mov w3, #0
    bl click
    SHOT world_picked
    sub w0, w19, #40
    sub w1, w20, #18
    mov w2, #0
    mov w3, #0
    bl click
    SHOT confirm
    OPEN 2
    add w0, w19, #80
    sub w1, w20, #42
    mov w2, #0
    mov w3, #0
    bl click
    SHOT create
    mov w0, w19
    mov w1, #12
    mov w2, #0
    mov w3, #0
    bl click
    SHOT create_world
    add w0, w19, #125
    mov w1, #12
    mov w2, #0
    mov w3, #0
    bl click
    SHOT create_more
    OPEN 4
    add w0, w19, #100
    sub w1, w20, #42
    mov w2, #0
    mov w3, #0
    bl click
    SHOT server_edit
    mov w0, #150
    mov w1, #130
    bl point
    OPEN 4
    SHOT servers
    UISTR UI_NOTE, "Something went wrong with this list."
    SHOT servers_note
    UIW xzr, UI_NOTE
    OPEN 6
    SHOT direct
    OPEN 10
    SHOT options
    OPEN 11
    SHOT video
    OPEN 12
    SHOT sound
    OPEN 13
    SHOT controls
    OPEN 14
    SHOT mouse
    OPEN 15
    SHOT keys
    OPEN 16
    SHOT chatopt
    OPEN 17
    SHOT access
    OPEN 18
    SHOT skin
    CSTR x0, "Hello"
    CKCALL _ui_connecting
    SHOT connect
    mov x0, #0
    CSTR x1, "Connection refused"
    CKCALL _ui_lost
    SHOT lost
    mov x0, #0
    CKCALL _ui_loading
    MOV32 w9, 0x3f19999a
    UIW w9, UI_PROGRESS
    SHOT loading
    mov w9, #1                      ; from here in a world
    UIW w9, UI_FLAGS
    PUTI w9, with_hud
    OPEN 19
    SHOT pause
    OPEN 20
    SHOT death
    OPEN 0
    bl hud_shots
    mov w0, #MK_INVENTORY
    mov w1, #0
    bl menu
    SHOT inventory
    CSTR x0, "advancedItemTooltips"
    bl _opt_find
    mov w1, w0
    adrp x9, _ui@GOTPAGE
    ldr x9, [x9, _ui@GOTPAGEOFF]
    ldr x0, [x9, #UI_OPT]
    mov x2, #1
    bl _opt_set_i
    adrp x9, _gui@GOTPAGE           ; over the sword
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldp w19, w20, [x9, #GU_W]
    sub w19, w19, #176
    lsr w19, w19, #1
    sub w20, w20, #166
    lsr w20, w20, #1
    add w0, w19, #16
    add w1, w20, #150
    bl point
    SHOT tooltip
    add w0, w19, #16                ; 64 cobblestone in hand, dragged over three slots
    add w1, w20, #92
    mov w2, #0
    mov w3, #0
    bl click
    mov w21, #0
1:  mov w9, #18
    mul w0, w21, w9
    add w0, w0, w19
    add w0, w0, #16
    add w1, w20, #128
    bl point
    cbnz w21, 2f
    mov w0, #1
    mov w1, #0
    bl hold
2:  bl begin
    CKCALL _ui_draw
    add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    SHOT drag
    mov w0, #0
    mov w1, #0
    bl hold
    PUT iv, 9*32, cobblestone, 64
    ADR x0, iv
    add x0, x0, #27*32
    bl _item_clear
    ADR x0, iv
    add x0, x0, #28*32
    bl _item_clear
    ADR x0, iv
    add x0, x0, #29*32
    bl _item_clear
    ADR x0, mn
    add x0, x0, #MN_CARRIED
    bl _item_clear
    mov w0, #150
    mov w1, #130
    bl point
    mov w0, #MK_CRAFTING
    mov w1, #0
    bl menu
    SHOT crafting
    mov w0, #MK_CHEST
    mov w1, #27
    bl menu
    SHOT chest
    mov w0, #MK_CHEST
    mov w1, #54
    bl menu
    SHOT large
    mov w19, #MK_FURNACE
1:  mov w0, w19
    mov w1, #3
    bl menu
    ADR x9, mn
    mov w10, #120
    mov w11, #200
    stp w10, w11, [x9, #MN_DATA]
    stp w10, w11, [x9, #MN_DATA+8]
    ADR x9, furnaces
    sub w10, w19, #MK_FURNACE
    ldr x0, [x9, w10, uxtw #3]
    bl shot
    add w19, w19, #1
    cmp w19, #MK_SMOKER
    b.ls 1b
    mov w0, #MK_DISPENSER
    mov w1, #9
    bl menu
    SHOT dispenser
    mov w0, #MK_HOPPER
    mov w1, #5
    bl menu
    SHOT hopper
    mov w0, #MK_SHULKER
    mov w1, #27
    bl menu
    SHOT shulker
    mov w0, #4                      ; effects beside it, then so many that they overlap
    bl effects
    mov w0, #MK_INVENTORY
    mov w1, #0
    bl menu
    SHOT effects
    mov w0, #7
    bl effects
    bl right_of                     ; over the second one
    add w0, w0, #20
    add w1, w1, #26
    bl point
    SHOT effects_many
    mov w0, #4
    bl effects
    mov w9, #3
    UIW w9, UI_FLAGS
    mov w0, #MK_INVENTORY
    mov w1, #0
    bl menu
    SHOT creative
    FOCUS "nor has a page of blocks", 0
    adrp x9, _gui@GOTPAGE
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldp w0, w1, [x9, #GU_W]
    add w0, w0, #195
    lsr w0, w0, #1
    add w0, w0, #12
    sub w1, w1, #136
    lsr w1, w1, #1
    add w1, w1, #40
    bl point
    SHOT creative_effects
    mov w0, #0
    bl effects
    adrp x9, _gui@GOTPAGE           ; the tab at the right of the upper row: search
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldp w19, w20, [x9, #GU_W]
    sub w19, w19, #195
    lsr w19, w19, #1
    sub w20, w20, #136
    lsr w20, w20, #1
    add w0, w19, #182
    sub w1, w20, #12
    mov w2, #0
    mov w3, #0
    bl click
    CSTR x0, "sword"
    bl keys
    add w0, w19, #17
    add w1, w20, #27
    bl point
    SHOT creative_search
    FOCUS "the search takes text", 1
    add w0, w19, #182               ; and below: the inventory
    add w1, w20, #150
    mov w2, #0
    mov w3, #0
    bl click
    SHOT creative_inv
    OPEN 0
    LEAVE
.section __DATA,__data
.p2align 3
furnaces:
.irp n, furnace, blast, smoker
    PSTR "\n"
.endr
.text

; right_of() -> w0, w1 the corner of the first effect beside the survival inventory
right_of:
    adrp x9, _gui@GOTPAGE
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldp w0, w1, [x9, #GU_W]
    sub w0, w0, #176
    lsr w0, w0, #1
    add w0, w0, #178
    sub w1, w1, #166
    lsr w1, w1, #1
    ret
; effects(w0 how many of the table)
effects:
    ENTER
    mov w20, w0
    ADR x19, vit
    str w20, [x19, #VT_NEFF]
    add x19, x19, #VT_EFF
    ADR x21, beside
1:  cbz w20, 9f
    ldr x0, [x21], #8
    bl _eff_find
    ldp w9, w10, [x21], #8
    ldr x11, [x21], #8
    stp w0, w9, [x19], #8
    stp w10, w11, [x19], #8
    sub w20, w20, #1
    b 1b
9:  LEAVE
.section __DATA,__data
.p2align 3
.macro BESIDE id, amp, dur, flags
    PSTR "minecraft:\id"
    .long \amp, \dur
    .quad \flags
.endm
beside:
    BESIDE hero_of_the_village, 0, -1, 6
    BESIDE speed, 1, 450, 6
    BESIDE poison, 0, 150, 0
    BESIDE regeneration, 9, 72000, 7
    BESIDE strength, 10, 500, 6
    BESIDE fire_resistance, 0, 9600, 6
    BESIDE hunger, 2, 300, 6
.text

hud_shots:
    ENTER
    mov w9, #7
    UIW w9, UI_ARMOR
    mov w9, #1000
    UIW w9, UI_TICK
    CKCALL _ui_tick
    CSTR x0, "<Player> hello there"
    mov w1, #0
    CKCALL _ui_chat
    CSTR x0, "\302\247eA very long line that has to be broken because no chat window is as wide as all of this text together, not even here"
    mov w1, #1
    CKCALL _ui_chat
    CSTR x0, "<Player> and a short one"
    mov w1, #0
    CKCALL _ui_chat
    MOV32 w9, 0x3f000000
    UIW w9, UI_ATTACK
    SHOT hud
    CSTR x0, "/"
    CKCALL _ui_chat_open
    CSTR x0, "give me"
    bl keys
    SHOT chat
    FOCUS "the chat takes text", 1
    adrp x9, _gui@GOTPAGE               ; ChatScreen: the field is at 4, height - 12; "/give me" is 42 wide, "_" stands 1 behind it
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldr w15, [x9, #GU_H]
    sub w15, w15, #12
    CARET "and has its caret at the end", #47, w15, 10
    OPEN 0
    ; a bad day: poison, hardcore, little left, under water, effects, bosses and a title
    ADR x19, vit
    MOV32 w9, 0x40600000            ; 3.5
    str w9, [x19, #VT_HEALTH]
    str wzr, [x19, #VT_ABSORB]
    str wzr, [x19, #VT_SAT]
    mov w9, #7
    str w9, [x19, #VT_FOOD]
    mov w9, #150
    str w9, [x19, #VT_AIR]
    mov w20, #0
    ADR x21, ills
1:  ldr x0, [x21], #8
    bl _eff_find
    add x9, x19, x20, lsl #4
    add x9, x9, #VT_EFF
    mov w10, #0
    stp w0, w10, [x9]
    mov w10, #150
    mul w10, w10, w20
    add w10, w10, #150
    mov w11, #4
    cmp w20, #1
    cinc w11, w11, eq
    stp w10, w11, [x9, #8]
    add w20, w20, #1
    cmp w20, #4
    b.lo 1b
    str w20, [x19, #VT_NEFF]
    mov w9, #1+8+32
    UIW w9, UI_FLAGS
    mov x0, #1
    CSTR x1, "Ender Dragon"
    fmov s0, #0.75
    mov w2, #0
    mov w3, #0
    CKCALL _ui_boss
    mov x0, #2
    CSTR x1, "Raid"
    fmov s0, #0.5
    mov w2, #2
    mov w3, #2
    CKCALL _ui_boss
    CSTR x0, "\302\2476Title"
    CSTR x1, "and its subtitle"
    CKCALL _ui_title
    CSTR x0, "The action bar"
    CKCALL _ui_action
    mov w20, #30
2:  CKCALL _ui_tick
    subs w20, w20, #1
    b.ne 2b
    SHOT hud_bad
    str wzr, [x19, #VT_NEFF]
    mov x0, #1
    CKCALL _ui_boss_remove
    CKCALL _ui_boss_clear
    mov w0, #1
    CKCALL _ui_title_clear
    ; many hearts
    MOV32 w9, 0x42180000            ; 38
    str w9, [x19, #VT_HEALTH]
    MOV32 w9, 0x42200000            ; 40
    UIW w9, UI_MAXHP
    MOV32 w9, 0x40a00000            ; 5
    str w9, [x19, #VT_ABSORB]
    str w9, [x19, #VT_SAT]
    mov w9, #300
    str w9, [x19, #VT_AIR]
    mov w9, #20
    str w9, [x19, #VT_FOOD]
    mov w9, #1
    UIW w9, UI_FLAGS
    CKCALL _ui_chat_clear
    SHOT hud_more
    MOV32 w9, 0x41a00000
    UIW w9, UI_MAXHP
    str w9, [x19, #VT_HEALTH]
    str wzr, [x19, #VT_ABSORB]
    MOV32 w9, 0x3f800000
    UIW w9, UI_ATTACK
    LEAVE
.section __DATA,__data
.p2align 3
ills:
.irp n, poison, speed, hunger, regeneration
    PSTR "minecraft:\n"
.endr
.text

.macro DID code, n, name
    ADR x9, did
    ldr w9, [x9, #\code*4]
    cmp w9, #\n
    cset x0, eq
    CHECK "\name", x9
.endm
.macro TOP sc, name
    CKCALL _ui_top
    mov w9, w0
    cmp w0, #\sc
    cset x0, eq
    CHECK "\name", x9
.endm
; WOKEN here, server, name: how often the player got up by _bg_wake and by a word to the server
.macro WOKEN n, m, name
    ADR x9, woken
    ldp w9, w10, [x9]
    cmp w9, #\n
    ccmp w10, #\m, #0, eq
    cset x0, eq
    CHECK "\name", xzr
.endm
.macro CLICK x, y, button=0, mods=0
    mov w0, #\x
    mov w1, #\y
    mov w2, #\button
    mov w3, #\mods
    bl click
.endm
; HAS slot in the inventory, item in w reg or -1, count
.macro HAS slot, count, name
    ADR x9, iv
    ldr w9, [x9, #\slot*SK_SIZE+SK_COUNT]
    cmp w9, #\count
    cset x0, eq
    CHECK "\name", x9
.endm

; jump_is(x1 cstr) -> x0 1 when jump is bound to that key
jump_is:
    ENTER
    mov x19, x1
    CSTR x0, "key_key.jump"
    bl _opt_find
    mov w1, w0
    adrp x9, _ui@GOTPAGE
    ldr x9, [x9, _ui@GOTPAGEOFF]
    ldr x0, [x9, #UI_OPT]
    bl _opt_s
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    LEAVE

; later(): more than a second goes by
later:
    GETI x9, now
    MOV32 w10, 1100000000
    add x9, x9, x10
    PUTI x9, now
    ret

; clicks(): 427x240 GUI pixels. Places are vanilla's: title buttons at y 108 (= 240/4+48), the inventory
; at (125, 37), its slots 18 apart from (8, 84)
clicks:
    ENTER 32
    mov w0, #854
    mov w1, #480
    PUTI w0, size_w
    PUTI w1, size_h
    mov w9, #2
    PUTI w9, size_s
    ADR x0, did
    mov w1, #0
    mov x2, #160
    bl _memset
    UIW wzr, UI_FLAGS
    OPEN 1
    CLICK 213, 112
    TOP 2, "title to worlds"
    DID 1, 1, "button sound"
    DID 24, 1, "worlds asked for"
    CLICK 213, 60                   ; first world, twice
    CLICK 213, 60
    DID 4, 1, "double click plays"
    CLICK 213, 170                  ; open in another game: it can be selected, not played
    CLICK 213, 170
    DID 4, 1, "a locked world does not start"
    mov w0, #VK_RETURN
    bl key
    DID 4, 1, "nor with Return"
    OPEN 1
    CLICK 213, 136
    TOP 4, "title to servers"
    mov w0, #VK_ESC
    bl key
    TOP 1, "escape goes back"
    OPEN 6
    CSTR x0, "example.org"
    bl keys
    mov w0, #VK_RETURN
    bl key
    ADR x0, said
    CSTR x1, "example.org"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "direct connection", xzr
    mov w9, #1
    UIW w9, UI_FLAGS
    ; chat
    OPEN 0
    CSTR x0, ""
    CKCALL _ui_chat_open
    CSTR x0, "  hello   you "
    bl keys
    mov w0, #VK_RETURN
    bl key
    ADR x0, said
    CSTR x1, "hello you"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "chat text", xzr
    TOP 0, "chat closes"
    DID 3, 1, "back to the game"
    CSTR x0, ""
    CKCALL _ui_chat_open
    mov w0, #VK_UP
    bl key
    mov w0, #VK_RETURN
    bl key
    DID 18, 2, "history sends again"
    ; the first character after a key that opened the chat is not text
    CSTR x0, ""
    CKCALL _ui_chat_open
    mov w0, #'t'
    CKCALL _ui_char
    CSTR x0, "x"
    bl keys
    mov w0, #VK_RETURN
    bl key
    ADR x0, said
    CSTR x1, "x"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "opening key is not typed", xzr
    ; asleep: the chat opens by itself, its button, Escape and Enter; awake it goes unless something was typed
    OPEN 0
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    bl _ui_tick
    TOP 21, "asleep: the chat opens"
    CSTR x0, "zzz"
    bl keys
    mov w0, #VK_RETURN
    bl key
    ADR x0, said
    CSTR x1, "zzz"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "asleep: said", xzr
    TOP 21, "asleep: the chat stays"
    CKCALL _ui_chat_field
    ldr x9, [x0]
    ldrb w9, [x9]
    cmp w9, #0
    cset x0, eq
    CHECK "asleep: the box is empty", xzr
    SHOT "bed"
    CLICK 213, 190
    WOKEN 0, 0, "beside the button"
    CLICK 213, 210
    WOKEN 1, 0, "Leave Bed"
    TOP 21, "up, but the chat goes with the tick"
    bl _ui_tick
    TOP 0, "awake: the chat goes"
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    bl _ui_tick
    mov w0, #VK_ESC
    bl key
    WOKEN 2, 0, "Escape gets up"
    TOP 21, "Escape: not yet"
    CSTR x0, "half"
    bl keys
    bl _ui_tick
    bl _ui_tick
    TOP 21, "something typed: a usual chat"
    mov w0, #VK_ESC
    bl key
    TOP 0, "which Escape closes"
    WOKEN 2, 0, "nobody to wake"
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    bl _ui_tick
    mov w9, #16                     ; UF_SERVER
    UIW w9, UI_FLAGS
    mov w0, #VK_ESC
    bl key
    WOKEN 2, 1, "a server is asked"
    bl _ui_tick
    TOP 21, "until it answers"
    ADR x9, _bg_sleeping
    str wzr, [x9]
    bl _ui_tick
    TOP 0, "and it did"
    mov w9, #1
    UIW w9, UI_FLAGS
    ; a key binding: jump, the first one in the list, to J and back
    OPEN 15
    CLICK 290, 70
    mov w0, #38
    bl key
    CSTR x1, "key.keyboard.j"
    bl jump_is
    CHECK "rebound", xzr
    TOP 15, "still on the key page"
    CLICK 360, 70
    CSTR x1, "key.keyboard.space"
    bl jump_is
    CHECK "reset", xzr
    CLICK 290, 70
    mov w0, #1                      ; a mouse button
    mov w1, #2
    bl hold
    CSTR x1, "key.mouse.middle"
    bl jump_is
    CHECK "mouse button", xzr
    CLICK 360, 70
    ; a slider: chat options, text opacity (x 58..208) by a drag from its right end to the middle
    OPEN 16
    mov w0, #204
    mov w1, #98
    bl point
    mov w0, #1
    mov w1, #0
    bl hold
    ADR x9, did
    ldr w19, [x9, #19*4]
    adrp x9, _gui@GOTPAGE
    ldr x9, [x9, _gui@GOTPAGEOFF]
    ldr w9, [x9, #GU_W]
    lsr w9, w9, #1
    sub w0, w9, #80          ; the slider's middle
    mov w1, #98
    bl point
    bl begin
    CKCALL _ui_draw
    mov w0, #0
    mov w1, #0
    bl hold
    CSTR x0, "chatOpacity"
    bl _opt_find
    mov w1, w0
    adrp x9, _ui@GOTPAGE
    ldr x9, [x9, _ui@GOTPAGEOFF]
    ldr x0, [x9, #UI_OPT]
    bl _opt_d
    fmov d1, #0.5
    fabd d0, d0, d1
    MOV64 x9, 0x3f947ae147ae147b    ; 0.02
    fmov d1, x9
    fcmp d0, d1
    cset x0, ls
    CHECK "slider drag", xzr
    ; pause and death. The last answer is counted from here on
    ADR x9, did
    str wzr, [x9, #16*4]
    str wzr, [x9, #17*4]
    OPEN 19
    mov w0, #5                      ; a key without use there still belongs to the screen
    mov w1, #0
    CKCALL _ui_key
    cmp w0, #1
    cset x0, eq
    CHECK "a screen takes every key", xzr
    CLICK 213, 174
    DID 16, 1, "save and quit"
    TOP 1, "and the title is there"
    OPEN 19
    CLICK 213, 78
    TOP 0, "back to the game closes"
    mov w0, #5
    mov w1, #0
    CKCALL _ui_key
    cmp w0, #0
    cset x0, eq
    CHECK "without a screen the game gets it", xzr
    OPEN 20
    CLICK 213, 142
    DID 17, 0, "no respawn in the first second"
    TOP 20, "still dead"
    mov w0, #VK_ESC
    bl key
    TOP 20, "escape does not help"
    bl later
    CLICK 213, 142
    DID 17, 1, "respawn"
    TOP 0, "alive"
    OPEN 20
    bl later
    CLICK 213, 166                  ; title screen, but no: respawn
    TOP 9, "asks first"
    CLICK 290, 140
    DID 17, 2, "the other answer respawns"
    TOP 0, "alive again"
    OPEN 20
    bl later
    CLICK 213, 166
    CLICK 130, 140
    DID 16, 2, "leaves"
    TOP 1, "to the title"
    DID 17, 2, "without a respawn"
    ; containers need items
    GETI w9, have_pack
    cbnz w9, 9f
    mov w0, #MK_INVENTORY
    mov w1, #0
    bl menu
    CLICK 141, 129                  ; slot 9: 64 cobblestone up
    HAS 9, 0, "picked up"
    CLICK 177, 129                  ; into the empty slot 11
    HAS 11, 64, "put down"
    CLICK 159, 129, 1               ; half of the 12
    HAS 10, 6, "half taken"
    ; drag over three empty slots of the last row: 2 each
    mov w0, #141
    mov w1, #165
    bl point
    mov w0, #1
    mov w1, #0
    bl hold
    mov w19, #0
1:  mov w9, #18
    mul w0, w19, w9
    add w0, w0, #141
    mov w1, #165
    bl point
    bl begin
    CKCALL _ui_draw
    add w19, w19, #1
    cmp w19, #3
    b.lo 1b
    mov w0, #0
    mov w1, #0
    bl hold
    HAS 27, 2, "drag 1"
    HAS 28, 2, "drag 2"
    HAS 29, 2, "drag 3"
    CLICK 177, 129, 0, 1            ; Shift: to the hotbar, which is full, so nothing
    HAS 11, 64, "no room to move to"
    CLICK 141, 187, 0, 1            ; Shift on the sword: into the main part
    HAS 0, 0, "quick move"
    mov w0, #177                    ; key 1 over slot 11: swap with the hotbar
    mov w1, #129
    bl point
    mov w0, #18
    bl key
    HAS 0, 64, "hotbar key"
    HAS 11, 0, "hotbar key empties"
    mov w0, #14                     ; the inventory key closes
    bl key
    TOP 0, "inventory key closes"
    DID 23, 1, "closing is reported"
9:  LEAVE
