; Test of gui.s and text.s. The pictures page_2.bmp and page_3.bmp go to build/t_gui.
; Build: tools/t.sh gui text assets font json pack item nbt gfx ../test/stub_gui
; build/t_gui/widths.bin comes from test/t_gui_widths.py, the items from build/pack/26.4.1.pack.
.include "test.inc"
.include "parity.inc"
.set HL_GUI, 0x40000
.set CAP, 40000
.set GU_LOST, 24
.set GU_W, 32
.set GU_H, 36
.set SR_W, 4
.set TE_LEN, 12
.set TE_CUR, 16
.set TE_SEL, 20
.set TL_SIZE, 24
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,te,64,4
.zerofill __DATA,__bss,te2,64,4
.zerofill __DATA,__bss,te_buf,256,4
.zerofill __DATA,__bss,te_buf2,256,4
.zerofill __DATA,__bss,lines,16*TL_SIZE,4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,buf,512,4
.zerofill __DATA,__bss,have_pack,4,2
.zerofill __DATA,__bss,iv,IV_SIZE,4

.section __TEXT,__const
.p2align 2
scale_cases:                        ; w, h, setting, unicode, expected: values of window.rs's tests
    .long 854, 480, 0, 0, 2
    .long 1920, 1080, 0, 0, 4
    .long 1920, 1080, 3, 0, 3
    .long 1920, 1080, 3, 1, 4
    .long 320, 240, 0, 0, 1
    .long 0
.macro NAMES label, list:vararg
.section __DATA,__const
.p2align 3
\label:
.irp n, \list
    .section __TEXT,__cstring,cstring_literals
77: .asciz "minecraft:\n"
    .section __DATA,__const
    .quad 77b
.endr
    .quad 0
.endm
NAMES item_names, diamond_sword, golden_pickaxe, iron_chestplate, stone, oak_log, bread, crafting_table, furnace, coal, golden_apple, dirt, red_wool, torch, chest, ender_pearl, cobblestone, oak_stairs, glass, shield, potion
NAMES big_names, furnace, diamond_sword, enchanted_golden_apple
NAMES armor_names, iron_boots, golden_leggings, leather_chestplate, diamond_helmet
.text
FN _main
    ENTER 32
    ADR x19, scale_cases
    mov x20, #0
1:  ldr w0, [x19]
    cbz w0, 2f
    ldp w0, w1, [x19]
    ldp w2, w3, [x19, #8]
    CKCALL _gui_scale
    ldr w9, [x19, #16]
    cmp w0, w9
    cset x0, eq
    CHECK "gui scale", x20
    add x19, x19, #20
    add x20, x20, #1
    b 1b
2:  bl _assets_open
    cbz w0, 3f
    CSTR x0, "SKIP: no Minecraft install"
    bl _rt_log
    b 99f
3:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    ADR x9, have_pack
    str w0, [x9]                    ; 0 = there
    CKCALL _gui_open
    cmp w0, #0
    cset x0, eq
    CHECK "gui pictures", #0
    CKCALL _text_open
    cmp w0, #1000
    cset x0, hi
    CHECK "glyphs", #0
    bl widths
    bl text_rules
    bl edit_rules
    bl language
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
    mov w0, #854
    mov w1, #480
    mov w2, #2
    CSTR x3, "build/t_gui/page_2.bmp"
    bl page
    mov w0, #1281
    mov w1, #722
    mov w2, #3
    CSTR x3, "build/t_gui/page_3.bmp"
    bl page
    bl large_menu
99: CSTR x0, "gui"
    bl _t_done
    LEAVE

; The installed backgrounds contain 16x16 texels, repeated every 32 GUI pixels.
; Check the atlas address, nearest sampling and the UV span including partial tiles.
.macro CHECK_MENU_TILE name, index, height
    CSTR x0, "gui/\name"
    bl _gui_tex
    ldrh w9, [x0]
    ldrh w10, [x0, #2]
    MOV32 w11, HL_GUI|HL_SOLID|0x5000
    orr w11, w11, w9, lsr #3
    orr w11, w11, w10, lsl #21
    ADR x9, verts
    add x9, x9, #\index*4*HV_SIZE
    ldr w10, [x9, #HV_LAYER]
    ldr x12, [x9, #HV_U]
    ldp s0, s1, [x9, #2*HV_SIZE+HV_U]
    scvtf s2, w20, #1
    scvtf s3, \height, #1
    cmp w10, w11
    ccmp x12, #0, #0, eq
    fccmp s0, s2, #0, eq
    fccmp s1, s3, #0, eq
    cset x0, eq
    CHECK "\name repeated UV and layer", x19
.endm
large_menu:
    ENTER 0
    mov w19, #1
1:  ADR x0, verts
    mov w1, #8192                   ; client.s HUD_QUADS
    mov w2, #6016
    mov w3, #3384
    mov w4, w19
    mov w5, #0
    mov w6, #0
    mov x7, #0
    CKCALL _gui_begin
    ADR x22, _gui
    ldp w20, w21, [x22, #GU_W]
    mov w0, #0
    mov w1, #0
    mov w2, w20
    mov w3, w21
    mov w4, #0
    CKCALL _gui_background
    mov w0, #32
    sub w1, w21, #32
    mov w2, #0
    CKCALL _gui_list
    sub w23, w21, #64
    CHECK_MENU_TILE menu_background, 0, w21
    CHECK_MENU_TILE menu_list_background, 1, w23
    mov w0, #32
    sub w1, w21, #32
    mov w2, #0
    CKCALL _gui_list_edges
    ldr x23, [x22]
    CSTR x0, "Done"
    lsr w1, w20, #1
    sub w1, w1, #100
    sub w2, w21, #26
    mov w3, #200
    mov w4, #20
    mov w5, #1
    CKCALL _gui_button
    CKCALL _gui_end
    ldr x9, [x22]
    ldr w10, [x22, #GU_LOST]
    cmp x9, x23
    ccmp w10, #0, #0, hi
    cset x0, eq
    CHECK "6K menu draws Done without dropping quads", x19
    add w19, w19, #1
    cmp w19, #2
    b.ls 1b
    LEAVE

; every advance against test/t_gui_widths.py
widths:
    ENTER 32
    CSTR x0, "build/t_gui/widths.bin"
    add x1, sp, #0
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP: run test/t_gui_widths.py for the glyph widths"
    bl _rt_log
    LEAVE
1:  mov x19, x0
    ldr x20, [sp]
    add x20, x19, x20
    mov x21, #0
    mov x22, #0
2:  cmp x19, x20
    b.hs 3f
    ldr w0, [x19]
    add x1, sp, #16
    bl put_utf8
    add x0, sp, #16
    CKCALL _text_width
    ldr w9, [x19, #4]
    cmp w0, w9
    b.eq 4f
    ldr w9, [x19]
    cmp w9, #0xa7                   ; starts a formatting code, never drawn
    cinc x21, x21, ne
4:  add x19, x19, #8
    add x22, x22, #1
    b 2b
3:  cmp x21, #0
    cset x0, eq
    CHECK "glyph widths that differ", x21
    cmp x22, #1000
    cset x0, hi
    CHECK "glyph widths compared", x22
    LEAVE
put_utf8:                           ; w0 -> x1
    cmp w0, #0x80
    b.hs 1f
    strb w0, [x1]
    strb wzr, [x1, #1]
    ret
1:  mov w10, #0x80
    cmp w0, #0x800
    b.lo 4f
    lsr w11, w0, #16
    cbz w11, 3f
    lsr w9, w0, #18
    orr w9, w9, #0xf0
    strb w9, [x1], #1
    ubfx w9, w0, #12, #6
    orr w9, w9, w10
    b 2f
3:  lsr w9, w0, #12
    orr w9, w9, #0xe0
2:  strb w9, [x1], #1
    ubfx w9, w0, #6, #6
    orr w9, w9, w10
    b 5f
4:  lsr w9, w0, #6
    orr w9, w9, #0xc0
5:  strb w9, [x1], #1
    and w9, w0, #0x3f
    orr w9, w9, w10
    strb w9, [x1]
    strb wzr, [x1, #1]
    ret

.macro WIDTH text, want, name
    CSTR x0, "\text"
    CKCALL _text_width
    mov x3, x0
    cmp w0, #\want
    cset x0, eq
    CHECK "\name", x3
.endm
text_rules:
    ENTER 0
    WIDTH "iiii", 8, "width of i"
    WIDTH "Hello", 24, "width of a word"       ; H6 e6 l3 l3 o6
    WIDTH "\302\247lHello", 29, "bold is one wider per glyph"
    WIDTH "\302\247lHe\302\247rllo", 26, "reset ends bold"
    WIDTH "\302\247lHe\302\247cllo", 26, "a color ends bold"
    WIDTH "", 0, "empty"
    ; "aaa bbb ccc" at 6+6+6+4 per word: 40 fits "aaa bbb" exactly
    CSTR x0, "aaa bbb ccc"
    mov w1, #40
    mov w2, #16
    ADR x3, lines
    CKCALL _text_wrap
    cmp w0, #2
    cset x0, eq
    CHECK "wrap lines", #0
    ADR x9, lines
    ldr w10, [x9, #8]
    ldr w11, [x9, #TL_SIZE+8]
    cmp w10, #7
    ccmp w11, #3, #0, eq
    cset x0, eq
    CHECK "wrap at the space", #0
    CSTR x0, "aaaaaaaa"
    mov w1, #13
    mov w2, #16
    ADR x3, lines
    CKCALL _text_wrap
    cmp w0, #4
    cset x0, eq
    CHECK "wrap inside a word", #0
    CSTR x0, "a\n\nb"
    mov w1, #100
    mov w2, #16
    ADR x3, lines
    CKCALL _text_wrap
    cmp w0, #3
    cset x0, eq
    CHECK "line feeds", #0
    CSTR x0, "\302\247caaa bbb"
    mov w1, #20
    mov w2, #16
    ADR x3, lines
    CKCALL _text_wrap
    ADR x9, lines
    ldr w10, [x9, #TL_SIZE+12]
    MOV32 w11, 0x015555ff
    cmp w10, w11
    cset x0, eq
    CHECK "color goes on in the next line", #0
    ; format strings
    ADR x19, buf
    CSTR x9, "one"
    CSTR x10, "two"
    stp x9, x10, [x19, #256]
    mov x0, x19
    mov w1, #64
    CSTR x2, "%2$s-%1$s %% %s %d"
    add x3, x19, #256
    mov w4, #2
    CKCALL _gui_fmt
    mov x0, x19
    CSTR x1, "two-one % one two"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "format", #0
    LEAVE

.macro KEY vk, mods
    ADR x0, te
    mov w1, #\vk
    mov w2, #\mods
    CKCALL _textedit_key
.endm
.macro EDITIS text, cur, name
    ADR x0, te_buf
    CSTR x1, "\text"
    bl _strcmp
    ADR x9, te
    ldr w10, [x9, #TE_CUR]
    cmp w0, #0
    ccmp w10, #\cur, #0, eq
    cset x0, eq
    CHECK "\name", x10
.endm
edit_rules:
    ENTER 0
    ADR x0, te
    ADR x1, te_buf
    mov w2, #12
    mov w3, #10
    mov w4, #10
    mov w5, #60
    mov w6, #20
    mov w7, #1
    CKCALL _textedit_init
    ADR x0, te
    CSTR x1, "ab\ncd ef"
    CKCALL _textedit_insert
    EDITIS "abcd ef", 7, "insert drops control characters"
    KEY 123, 0
    KEY 51, 0
    EDITIS "abcd f", 5, "backspace"
    KEY 123, 2
    EDITIS "abcd f", 0, "word left"
    KEY 124, 2
    EDITIS "abcd f", 5, "word right"
    KEY 115, 1
    ADR x0, te
    mov w1, #0xe9
    CKCALL _textedit_char
    EDITIS "\303\251f", 2, "typing replaces the selection"
    KEY 123, 0
    EDITIS "\303\251f", 0, "one step over two bytes"
    KEY 0, 2
    KEY 7, 2
    EDITIS "", 0, "cut"
    KEY 9, 2
    KEY 9, 2
    EDITIS "\303\251f\303\251f", 6, "paste twice"
    ADR x0, te
    CSTR x1, "123456789012345"
    CKCALL _textedit_insert
    EDITIS "\303\251f\303\251f12345678", 14, "length limit"
    ADR x0, te
    mov w1, #11
    mov w2, #0
    CKCALL _textedit_click
    ADR x0, te
    ldr w9, [x0, #TE_CUR]
    ldr w10, [x0, #24]
    cmp w9, w10
    cset x0, eq
    CHECK "click at the left edge", x9
    LEAVE

language:
    ENTER 0
    CSTR x0, "nothing.has.this.key"
    CKCALL _gui_tr
    CSTR x1, "nothing.has.this.key"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "unknown key", #0
    CSTR x0, "gui.cancel"
    CKCALL _gui_tr_or0
    cmp x0, #0
    cset x0, ne
    CHECK "language file", #0
    LEAVE

.macro TEXT s, x, y, color=-1, flags=1
    CSTR x0, "\s"
    mov w1, #\x
    mov w2, #\y
    MOV32 w3, \color
    mov w4, #\flags
    CKCALL _text_draw
.endm
; page(w0 w, w1 h, w2 scale, x3 file)
page:
    ENTER 32
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    bl _gfx_resize
    ADR x0, verts
    mov w1, #CAP
    mov w2, w19
    mov w3, w20
    mov w4, w21
    mov w9, #330
    mul w5, w9, w21
    mov w9, #160
    mul w6, w9, w21
    mov x7, #0
    CKCALL _gui_begin
    mov w0, #0
    mov w1, #0
    ADR x9, _gui
    ldp w2, w3, [x9, #GU_W]
    mov w4, #0
    CKCALL _gui_background
    TEXT "The quick brown fox: plain", 6, 4
    TEXT "\302\247cred \302\247abold? \302\247lgreen bold\302\247r \302\247oitalic\302\247r \302\247nunder\302\247r \302\247mstrike", 6, 16
    TEXT "no shadow \303\251\303\274\303\237 \316\261\316\262\320\226 \342\202\254", 6, 28, 0xffffffff, 0
    TEXT "\344\275\240\345\245\275 \343\201\223\343\202\223\343\201\253\343\201\241\343\201\257 \341\232\240", 6, 40
    CSTR x0, "Highlighted"
    mov w1, #6
    mov w2, #54
    mov w3, #120
    mov w4, #20
    mov w5, #2
    CKCALL _gui_button
    CSTR x0, "Normal"
    mov w1, #130
    mov w2, #54
    mov w3, #98
    mov w4, #20
    mov w5, #1
    CKCALL _gui_button
    CSTR x0, "Disabled"
    mov w1, #232
    mov w2, #54
    mov w3, #60
    mov w4, #20
    mov w5, #0
    CKCALL _gui_button
    CSTR x0, "A very long label that has to slide"
    mov w1, #296
    mov w2, #54
    mov w3, #100
    mov w4, #20
    mov w5, #1
    CKCALL _gui_button
    CSTR x0, "Volume: 30%"
    mov w1, #6
    mov w2, #78
    mov w3, #150
    MOV32 w9, 0x3e99999a
    fmov s0, w9
    mov w5, #1
    CKCALL _gui_slider
    ; text fields: focused at the end, selection inside
    ADR x0, te
    ADR x1, te_buf
    mov w2, #60
    mov w3, #6
    mov w4, #102
    mov w5, #150
    mov w6, #20
    mov w7, #1
    bl _textedit_init
    ADR x0, te
    CSTR x1, "cursor at the end"
    bl _textedit_insert
    ADR x0, te
    mov w1, #1
    CKCALL _textedit_draw
    ADR x0, te2
    ADR x1, te_buf2
    mov w2, #60
    mov w3, #160
    mov w4, #102
    mov w5, #150
    mov w6, #20
    mov w7, #1
    bl _textedit_init
    ADR x0, te2
    CSTR x1, "a part is selected here, which is longer"
    bl _textedit_insert
    ADR x9, te2
    mov w10, #9
    mov w11, #20
    stp w10, w11, [x9, #TE_CUR]
    mov x0, x9
    mov w1, #1
    CKCALL _textedit_draw
    ; items
    ADR x26, item_names
    mov w25, #6
1:  ldr x0, [x26], #8
    cbz x0, 3f
    bl _item_find
    ADR x24, sk
    str w0, [x24, #SK_ITEM]
    mov w9, #64
    str w9, [x24, #SK_COUNT]
    str wzr, [x24, #SK_DAMAGE]
    cmp w25, #6+18*3
    b.hs 4f
    mov w9, #1
    str w9, [x24, #SK_COUNT]
    mov w9, #60
    mul w9, w9, w25
    str w9, [x24, #SK_DAMAGE]
4:  mov x0, x24
    mov w1, w25
    mov w2, #130
    CKCALL _gui_item
    mov x0, x24
    mov w1, w25
    mov w2, #130
    movi d0, #0
    cmp w25, #6+18*4
    b.ne 2f
    fmov s0, #0.5
2:  mov x3, #0
    CKCALL _gui_item_marks
    add w25, w25, #18
    b 1b
3:  ; big ones
    CKCALL _gui_push
    fmov s0, #10.0
    MOV32 w9, 0x43160000            ; 150
    fmov s1, w9
    CKCALL _gui_move
    fmov s0, #4.0
    fmov s1, #4.0
    CKCALL _gui_stretch
    ADR x26, big_names
    mov w25, #0
5:  ldr x0, [x26], #8
    cbz x0, 6f
    bl _item_find
    ADR x24, sk
    str w0, [x24, #SK_ITEM]
    mov x0, x24
    mov w1, w25
    mov w2, #0
    CKCALL _gui_item
    add w25, w25, #17
    b 5b
6:  CKCALL _gui_pop
    ADR x19, iv
    ADR x26, armor_names
    mov w25, #36
7:  ldr x0, [x26], #8
    cbz x0, 8f
    bl _item_find
    add x9, x19, x25, lsl #5
    mov w10, #1
    stp w0, w10, [x9]
    add w25, w25, #1
    b 7b
8:  mov x0, x19
    mov w1, #300
    mov w2, #160
    mov w3, #349
    mov w4, #230
    fmov s0, #30.0
    CKCALL _gui_figure
    ADR x9, have_pack
    ldr w9, [x9]
    cbnz w9, 9f
    cmp w0, #1
    cset x0, eq
    CHECK "player figure", #0
9:
    CKCALL _gui_push
    mov w0, #160
    mov w1, #156
    mov w2, #40
    mov w3, #6
    CKCALL _gui_clip
    TEXT "clipped at both ends", 150, 154
    CKCALL _gui_pop
    CKCALL _gui_push
    MOV32 w9, 0x43520000            ; 210
    fmov s0, w9
    MOV32 w9, 0x43480000            ; 200
    fmov s1, w9
    CKCALL _gui_move
    MOV32 w9, 0xbeb2b8c2            ; -20 degrees
    fmov s0, w9
    CKCALL _gui_turn
    TEXT "turned", 0, 0, 0xff00ffff
    CKCALL _gui_pop
    mov w0, #410
    mov w1, #10
    mov w2, #120
    mov w3, #400
    mov w4, #40
    CKCALL _gui_scrollbar
    CSTR x0, "gui/sprites/hud/crosshair"
    CKCALL _gui_tex
    ldrh w9, [x0, #SR_W]
    cmp w9, #15
    cset x0, eq
    CHECK "crosshair picture", x9
    CSTR x9, "\302\247bDiamond Sword"
    CSTR x10, "\302\2477Sharpness V"
    CSTR x11, "\302\2478minecraft:diamond_sword"
    stp x9, x10, [sp]
    str x11, [sp, #16]
    mov x0, sp
    mov w1, #3
    mov w2, #60
    mov w3, #225
    CKCALL _gui_tooltip
    CKCALL _gui_end
    ADR x19, fpar
    str w0, [x19, #FP_HUDQUADS]
    CKCALL _gui_upload
    ADR x9, _gui
    ldr w9, [x9, #24]
    cmp w9, #0
    cset x0, eq
    CHECK "quads lost", x9
    ADR x9, verts
    str x9, [x19, #FP_HUD]
    mov x0, x19
    bl _gfx_frame
    mov x0, x22
    bl _gfx_capture
    LEAVE
