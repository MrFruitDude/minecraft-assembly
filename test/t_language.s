; Test of language.s and of its screen in screens.s. First the list and, for a part of the languages, every text as _lang_get
; gives it, as numbers in build/t_language/{list.txt,hash.bin}; test/language_ref.py works them out again. Then the screen:
; pictures build/t_station/<w>_lang_*.bmp, and clicks, keys and the search checked by the option and the texts. Last, packs:
; _rp_spaces, _rp_layers and _rp_layer are ours here and give the files below.
;   python3 -I test/language_ref.py keys; TN=language tools/t.sh language screens gui text assets font json pack item menu \
;   recipe options nbt rng model gfx ../test/stub_gui
;   python3 -I test/language_ref.py
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.set CAP, 60000
.set GU_W, 32
.set GU_H, 36
.set VK_RETURN, 36
.set VK_ESC, 53
.set VK_DOWN, 125

.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,did,64*4,4
.zerofill __DATA,__bss,args,64*16,4
.zerofill __DATA,__bss,size_w,4,2
.zerofill __DATA,__bss,size_h,4,2
.zerofill __DATA,__bss,mouse_x,4,2
.zerofill __DATA,__bss,mouse_y,4,2
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,most,4,2
.zerofill __DATA,__bss,pan_x,4,2            ; what clicks are counted from: the middle of the window
.zerofill __DATA,__bss,pan_y,4,2

.macro PSTR text
    .section __TEXT,__cstring,cstring_literals
Lpstr\@: .asciz "\text"
    .section __DATA,__data
    .quad Lpstr\@
.endm
.macro PUTI w, sym, off=0
    ADR x17, \sym
    str \w, [x17, #(\off)]
.endm
.macro GETI w, sym, off=0
    ADR x17, \sym
    ldr \w, [x17, #(\off)]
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
.macro AT x, y
    mov w0, #\x
    mov w1, #\y
    bl at
.endm
.macro CLICK x, y, button=0
    mov w0, #\x
    mov w1, #\y
    mov w2, #\button
    bl press
.endm
; DID code, times, x1: the action was asked for so often since the last WIPE, last with x1
.macro DID name, code, times, x1=-1
    ADR x9, did
    ldr w9, [x9, #4*\code]
    ADR x10, args
    ldr x10, [x10, #16*\code]
    cmp w9, #\times
    .if \x1 >= 0
    ccmp x10, #\x1, #0, eq
    .endif
    cset x0, eq
    mov x2, x9
    CSTR x1, "\name"
    bl _t_check
.endm
.macro WIPE
    ADR x0, did
    mov w1, #64*4
    bl _bzero
.endm
.macro WHEEL v
    fmov s0, #\v
    CKCALL _ui_scroll
.endm
.macro KEY k
    mov w0, #\k
    mov w1, #0
    CKCALL _ui_key
.endm

.text
begin:
    ENTER
    GETI x7, now
    MOV32 w9, 300000000             ; no two clicks are a double click
    add x7, x7, x9
    PUTI x7, now
    ADR x0, verts
    mov w1, #CAP
    GETI w2, size_w
    GETI w3, size_h
    mov w4, #2
    GETI w5, mouse_x
    GETI w6, mouse_y
    CKCALL _gui_begin
    LEAVE
; frame() -> w0 quads: draws without a picture
frame:
    ENTER
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    LEAVE
shot:
    ENTER 32
    mov x19, x0
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
    GETI w9, most
    cmp w0, w9
    csel w9, w0, w9, hi
    PUTI w9, most
    cmp w0, #0
    cset x0, ne
    CHECK "something drawn", xzr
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
    CSTR x2, "build/t_station/%d_lang_%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
; at(w0 x, w1 y): the mouse to that place on the panel
at:
    ENTER
    GETI w9, pan_x
    GETI w10, pan_y
    add w0, w0, w9
    add w1, w1, w10
    lsl w0, w0, #1
    lsl w1, w1, #1
    PUTI w0, mouse_x
    PUTI w1, mouse_y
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
press:
    ENTER
    mov w19, w2
    bl at
    mov w0, #1
    mov w1, w19
    bl hold
    mov w0, #0
    mov w1, w19
    bl hold
    LEAVE

; game(w0 UA_*, x1, x2)
game:
    ADR x9, did
    ldr w10, [x9, w0, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w0, uxtw #2]
    ADR x9, args
    add x9, x9, x0, lsl #4
    stp x1, x2, [x9]
    mov x0, #0
    ret

; keys(cstr): typed into the field with the focus
keys:
    ENTER
    mov x19, x0
1:  ldrb w20, [x19], #1
    cbz w20, 9f
    mov w0, #0x7f
    mov w1, #0
    CKCALL _ui_key
    mov w0, w20
    CKCALL _ui_char
    b 1b
9:  LEAVE
; chosen() -> x0 cstr: the option
chosen:
    ENTER
    CSTR x0, "lang"
    bl _opt_find
    mov w1, w0
    adrp x9, _ui@GOTPAGE
    ldr x9, [x9, _ui@GOTPAGEOFF]
    ldr x0, [x9, #UI_OPT]
    bl _opt_s
    LEAVE
.macro LANG name, code
    bl chosen
    CSTR x1, "\code"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "\name", x0
.endm
.macro TOP name, sc
    bl _ui_top
    cmp w0, #\sc
    cset x0, eq
    CHECK "\name", x0
.endm
.macro TEXT name, key, want, eq=eq
    CSTR x0, "\key"
    bl _gui_tr
    CSTR x1, "\want"
    bl _strcmp
    cmp w0, #0
    cset x0, \eq
    CHECK "\name", x0
.endm

; every text of every fourth language and of those written from right to left
dump:
    ENTER 32
    CSTR x0, "build/t_language/list.txt"
    CSTR x1, "w"
    bl _fopen
    mov x19, x0
    CKCALL _lng_list
    mov x20, x0
    mov w21, w1
    mov x22, #0
1:  cmp w22, w21
    b.hs 2f
    mov w9, #LN_SIZE
    umaddl x23, w22, w9, x20
    ldp x9, x10, [x23]
    ldr w11, [x23, #LN_RTL]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    mov x0, x19
    CSTR x1, "%s\t%s\t%d\n"
    bl _fprintf
    add w22, w22, #1
    b 1b
2:  mov x0, x19
    bl _fclose
    CSTR x0, "build/t_language/keys.txt"
    add x1, sp, #24
    bl _rt_read_file
    cmp x0, #0
    cset x0, ne
    CHECK "keys.txt: language_ref.py keys comes first", x0
    CSTR x0, "build/t_language/keys.txt"
    add x1, sp, #24
    bl _rt_read_file
    cbz x0, 9f
    mov x24, x0
    mov x9, x0                      ; lines become strings
3:  ldrb w10, [x9], #1
    cbz w10, 4f
    cmp w10, #10
    b.ne 3b
    sturb wzr, [x9, #-1]
    b 3b
4:  CSTR x0, "build/t_language/hash.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x19, x0
    mov w22, #0
5:  cmp w22, w21
    b.hs 8f
    mov w9, #LN_SIZE
    umaddl x23, w22, w9, x20
    ldr w9, [x23, #LN_RTL]
    tst w22, #3
    ccmp w9, #0, #0, ne
    b.eq 7f
    ldr x0, [x23]
    CKCALL _lng_set
    CHECK "read", x22
    mov x25, x24
    ldr x26, [sp, #24]
    add x26, x24, x26
6:  cmp x25, x26
    b.hs 7f
    mov x0, x25
    bl _lang_get
    str xzr, [sp]
    cbz x0, 61f
    mov x27, x0
    bl _strlen
    mov x1, x0
    mov x0, x27
    bl _rt_hash64
    str x0, [sp]
61: mov x0, sp
    mov x1, #8
    mov x2, #1
    mov x3, x19
    bl _fwrite
    mov x0, x25
    bl _strlen
    add x25, x25, x0
    add x25, x25, #1
    b 6b
7:  add w22, w22, #1
    b 5b
8:  mov x0, x19
    bl _fclose
    CSTR x0, "en_us"
    CKCALL _lng_set
9:  LEAVE

screen:
    ENTER
    PUTI w0, size_w
    PUTI w1, size_h
    lsr w9, w0, #2
    PUTI w9, pan_x
    bl _gfx_resize
    mov w0, #SC_OPTIONS
    bl _ui_only
    WIPE
    bl begin
    bl _ui_language
    TOP "the list", SC_LANG
    AT 0, 130
    SHOT "list"                     ; the chosen one is in the middle
    WHEEL 31.0
    WHEEL 31.0
    WHEEL 31.0
    WHEEL 31.0
    WHEEL 31.0
    AT 0, 140
    SHOT "top"
    CLICK 0, 25
    CSTR x0, "deutsch"
    bl keys
    SHOT "search"
    CLICK 0, 47
    LANG "not in force yet", en_us
    SHOT "lit"
    mov w0, #VK_ESC
    mov w1, #0
    CKCALL _ui_key
    TOP "Escape", SC_OPTIONS
    LANG "Escape takes nothing", en_us
    DID "and saves nothing", UA_SAVE, 0
    bl _ui_language
    CLICK 0, 25
    CSTR x0, "de_de"
    bl keys
    CLICK 0, 47
    GETI w1, size_h
    lsr w1, w1, #1
    sub w1, w1, #18
    mov w0, #80
    mov w2, #0
    bl press
    TOP "Done", SC_OPTIONS
    LANG "Done takes it", de_de
    DID "and saves", UA_SAVE, 1
    TEXT "the texts are others", "gui.done", "Done", ne
    AT 0, 200
    SHOT "options"
    mov w0, #SC_TITLE
    bl _ui_show
    SHOT "title"
    bl _ui_back
    bl _ui_language                 ; the keys: from the field down to the first row
    CSTR x0, "ja_jp"
    CLICK 0, 25
    CSTR x0, "ja_jp"
    bl keys
    mov w0, #VK_DOWN
    mov w1, #0
    CKCALL _ui_key
    mov w0, #VK_RETURN
    mov w1, #0
    CKCALL _ui_key
    LANG "Return on a row", ja_jp
    TOP "and back", SC_OPTIONS
    SHOT "japanese"
    bl _ui_language
    SHOT "list_jp"
    CLICK 0, 25
    CSTR x0, "en_us"
    bl keys
    CLICK 0, 47
    CLICK 0, 47
    LANG "a second click", en_us
    TEXT "English again", "gui.done", "Done"
    CSTR x0, "../../x"
    CKCALL _lng_set
    cmp w0, #0
    cset x0, eq
    CHECK "no path", x0
    CSTR x0, "xx_xx"
    CKCALL _lng_set
    cmp w0, #0
    cset x0, eq
    CHECK "no such language", x0
    TEXT "still English", "gui.done", "Done"
    LEAVE
; the files of the packs: path, 1 = always there, then the layers above the game's own
.section __DATA,__data
.p2align 3
.macro PFILE path, always, a, b, c
    PSTR "\path"
    .quad \always
    PSTR "\a"
    PSTR "\b"
    PSTR "\c"
.endm
pfiles:
    PFILE "assets/minecraft/lang/de_de.json", 0, "{\"gui.done\":\"tief\",\"t.low\":\"nur %2$d\",\"t.ns\":\"m\",\"t.zz\":\"m\"}", "{\"gui.done\":\"kaputt\"", "{\"gui.done\":\"hoch\"}"
    PFILE "assets/aaa/lang/de_de.json", 0, "{\"t.ns\":\"a\",\"t.a\":\"a\",\"gui.cancel\":\"a\"}", "{}", "{}"
    PFILE "assets/zzz/lang/de_de.json", 0, "{\"t.zz\":\"z\"}", "{}", "{}"
    PFILE "assets/minecraft/font/default.json", 1, "{\"providers\":[{\"type\":\"space\",\"advances\":{\"\\uE000\":11,\"\\uE001\":13}}]}", "{\"providers\":[{\"type\":\"space\",\"advances\":{\"\\uE001\":29}}]", "{\"providers\":[{\"type\":\"space\",\"advances\":{\"\\uE000\":20}},{\"type\":\"reference\",\"id\":\"default\"}]}"
    .quad 0
.zerofill __DATA,__bss,packs,4,2
.zerofill __DATA,__bss,was,4*8,3
.text
; pfile(cstr path) -> x0 its row or 0
pfile:
    ENTER
    mov x19, x0
    ADR x20, pfiles
1:  ldr x0, [x20]
    cbz x0, 9f
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add x20, x20, #40
    b 1b
2:  GETI w9, packs
    ldr x10, [x20, #8]
    orr x9, x9, x10
    cmp x9, #0
    csel x0, x20, xzr, ne
9:  LEAVE
FN _rp_layers
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl pfile
    cmp x0, #0
    mov w9, #4
    csinc w0, w9, wzr, ne
    ldp x29, x30, [sp], #16
    ret
FN _rp_layer
    ENTER
    mov x19, x2
    mov w20, w1
    cbnz w1, 1f
    mov x1, x2
    bl _assets_read_jar
    LEAVE
1:  bl pfile
    cbz x0, 9f
    add x9, x0, #8
    ldr x0, [x9, w20, uxtw #3]
    bl _strdup
    mov x20, x0
    bl _strlen
    str x0, [x19]
    mov x0, x20
9:  LEAVE
FN _rp_spaces
    ENTER
    mov x19, x1
    GETI w9, packs
    mov w20, #0
    cbz w9, 9f
    CSTR x1, "lang/de_de.json"
    bl _strcmp
    cbnz w0, 9f
    CSTR x0, "assets/aaa/lang/de_de.json"
    bl _strdup
    str x0, [x19]
    CSTR x0, "assets/minecraft/lang/de_de.json"
    bl _strdup
    str x0, [x19, #8]
    CSTR x0, "assets/zzz/lang/de_de.json"
    bl _strdup
    str x0, [x19, #16]
    mov w20, #3
9:  mov w0, w20
    LEAVE
; instead of rplang.s: every English text is "pack"
over:
    CSTR x0, "pack"
    ret
.macro ASK key, n                   ; x0 what _lang_get gives, kept as number n
    CSTR x0, "\key"
    bl _lang_get
    ADR x9, was
    str x0, [x9, #8*\n]
.endm
.macro WIDE name, text, want
    CSTR x0, "\text"
    bl _text_width
    mov w2, w0
    cmp w0, #\want
    cset x0, eq
    CSTR x1, "\name"
    bl _t_check
.endm
reloads:
    ENTER
    WIDE "a font of the highest pack first", "\356\200\200", 20
    WIDE "and of the one below, not of the broken one", "\356\200\201", 13
    WIDE "the game's own behind them", "A", 6
    CSTR x0, "de_de"
    CKCALL _lng_set
    CHECK "German", x0
    ASK "gui.done", 0
    ASK "gui.cancel", 1
    ADR x19, key
    mov x0, x19
    bl _gui_tr
    mov x20, x0
    ADR x9, was
    ldr x9, [x9]
    cmp x20, x9
    cset x0, eq
    CHECK "the same text for a label", x0
    mov w9, #1
    PUTI w9, packs
    CKCALL _lng_reload
    TEXT "the highest pack's", "gui.done", "hoch"
    mov x0, x19
    bl _gui_tr
    CSTR x1, "hoch"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "also where it was remembered", x0
    TEXT "one of a pack below", "t.low", "nur %2$s"
    TEXT "a name space before the game's", "t.a", "a"
    TEXT "the game's name space over it", "t.ns", "m"
    TEXT "one behind it over that", "t.zz", "z"
    ADR x9, was
    ldr x21, [x9, #8]
    CSTR x0, "gui.cancel"
    bl _lang_get
    mov x1, x21
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "the game's own over a name space before it", x0
    ASK "gui.done", 2
    CKCALL _lng_reload
    ASK "gui.done", 3
    ADR x9, was
    ldp x10, x11, [x9, #16]
    cmp x10, x11
    cset x0, eq
    CHECK "the same packs again: nothing new is kept", x0
    PUTI wzr, packs
    CKCALL _lng_reload
    ASK "gui.done", 3
    ADR x9, was
    ldr x10, [x9]
    ldr x11, [x9, #24]
    cmp x10, x11
    cset x0, eq
    CHECK "without packs as before", x0
    CSTR x0, "en_us"
    CKCALL _lng_set
    mov x0, x19
    bl _gui_tr
    adrp x9, _lang_over@GOTPAGE
    ldr x22, [x9, _lang_over@GOTPAGEOFF]
    ADR x10, over
    str x10, [x22]
    CKCALL _lng_reload
    mov x0, x19
    bl _gui_tr
    CSTR x1, "pack"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "a pack's English where it was remembered", x0
    str xzr, [x22]
    CKCALL _lng_reload
    LEAVE
.section __TEXT,__cstring,cstring_literals
key: .asciz "gui.done"
.text
.p2align 2

FN _main
    ENTER 32
    mov w0, #60
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 2f
    CSTR x0, "SKIP: no pack"
    bl _puts
    b 99f
2:  bl _recipe_init
    bl _model_init
    CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    CKCALL _lng_open
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f800000
    str w9, [x19, #FP_DAY]
    MOV32 w9, 0x3e99999a
    stp w9, w9, [x19, #FP_FOG]
    stp w9, w9, [x19, #FP_SKYTOP]
    MOV64 x9, 100000000000
    PUTI x9, now
    ADR x9, game
    UIW x9, UI_ACTION
    ADR x9, iv
    UIW x9, UI_INV
    ADR x9, vit
    UIW x9, UI_VIT
    bl dump
    mov w0, #1281
    mov w1, #722
    bl screen
    mov w0, #854
    mov w1, #480
    bl screen
    bl reloads
99: CSTR x0, "language"
    bl _t_done
    LEAVE
