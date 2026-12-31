; Test of the books in the hand (src/inc/bookedit.inc in screens.s): writing, line breaks, what does not fit, pages, the clipboard, signing,
; what the stack in the slot and a server get, reading. Pictures build/t_bookedit/<name>.bmp.
;   TN=bookedit tools/t.sh chatlink complink score book screens gui text assets font json pack item menu recipe options nbt rng model gfx play netbuf entity chunkwire jmath entname work ime ../test/stub_piston ../test/stub_gui ../test/stub_level
; needs the player's install and build/pack/26.4.1.pack (SKIP without).
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "../../test/stub_net.s"
.set CAP, 60000
.set MOD_SHIFT, 1
.set MOD_CMD, 2
.set VK_ESC, 53
.set VK_RETURN, 36
.set VK_TAB, 48
.set VK_LEFT, 123
.set VK_RIGHT, 124
.set VK_DOWN, 125
.set VK_UP, 126
.set VK_HOME, 115
.set VK_END, 119
.set VK_PGUP, 116
.set VK_PGDN, 121
.set VK_DELETE, 51
.set VK_A, 0
.set VK_X, 7
.set VK_V, 9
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
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,mouse,8,3
.zerofill __DATA,__bss,sent,65536,3         ; the pages with | between
.zerofill __DATA,__bss,sent_t,256,3
.zerofill __DATA,__bss,sent_n,16,3          ; how often, slot, pages, 1 = signed
.zerofill __DATA,__bss,sounds,4,2
.zerofill __DATA,__bss,got,8192,3
.zerofill __DATA,__bss,other,SK_SIZE,3
.macro GETX r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro PUTX r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro UIW r, off
    adrp x17, _ui@GOTPAGE
    ldr x17, [x17, _ui@GOTPAGEOFF]
    str \r, [x17, #\off]
.endm
.macro IS name, a, b
    mov w9, \a
    cmp w9, \b
    cset x0, eq
    CHECK "\name", x9
.endm
.macro PAGE name, want                     ; what the open page says
    CKCALL _ui_book_page
    CSTR x1, "\want"
    bl _strcmp
    IS "\name", w0, #0
.endm
.macro AT name, page, of
    CKCALL _ui_book_page
    mov w19, w2
    IS "\name", w1, #\page
    IS "\name: pages", w19, #\of
.endm
.macro CUR name, want
    CKCALL _ui_book_page
    mov w19, w3
    IS "\name", w19, #\want
.endm
.macro SENT name, want
    ADR x0, sent
    CSTR x1, "\want"
    bl _strcmp
    IS "\name", w0, #0
.endm
.macro HAS name, key, field, n, want        ; the component of the stack in the first slot; n -1: the field itself
    CSTR x0, "\key"
    CSTR x1, "\field"
    mov w2, #\n
    bl saved
    CSTR x1, "\want"
    bl _strcmp
    IS "\name", w0, #0
.endm
.macro SENTN name, off, want                ; 0 how often, 4 slot, 8 pages, 12 signed
    ADR x9, sent_n
    ldr w10, [x9, #\off]
    IS "\name", w10, #\want
.endm
.macro HEARD name, n
    GETX w10, sounds
    IS "\name", w10, #\n
.endm
.macro TOP name, sc
    CKCALL _ui_top
    IS "\name", w0, #\sc
.endm
.macro KEY k, mods=0
    mov w0, #\k
    mov w1, #\mods
    bl key
.endm
.macro TYPE s
    CSTR x0, "\s"
    bl type
.endm
.macro SHOT name
    CSTR x0, "\name"
    bl shot
.endm
.macro PRESS x, y, mods=0
    mov w0, #\x
    mov w1, #\y
    mov w2, #\mods
    bl press
.endm
.text
.p2align 2
.irp f, _entsave_name_free, _entsave_name_slot, _entsave_nbt, _entsave_tag, _save_ws, _save_dat_read, _save_dat_write, _vit_attr, _phys_collide, _proj_atan2, _iw_item, _iw_net, _be_beacon_fn, _be_brew_accepts_fn, _be_brew_fn, _be_drop, _lvl_be_changed, _lvl_chunk, _vit_effect_add, _vit_random, _vit_xp_levels, _vit_xpseed, _xp_spawn
.globl \f
\f:
.endr
    mov x0, #0
    ret
FN _se_play_ui
    ADR x9, sounds
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _rm_book
    ENTER
    ADR x9, sent_n
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w0, [x9]
    cmp x3, #0
    cset w10, ne
    stp w2, w10, [x9, #8]
    mov x19, x1
    mov w20, w2
    ADR x21, sent
    strb wzr, [x21]
    ADR x0, sent_t
    CSTR x1, ""
    cmp x3, #0
    csel x1, x1, x3, eq
    mov x2, #256
    bl _strlcpy
1:  cbz w20, 9f
    ldr x1, [x19], #8
    mov x0, x21
    mov x2, #65536
    bl _strlcat
    mov x0, x21
    CSTR x1, "|"
    mov x2, #65536
    bl _strlcat
    sub w20, w20, #1
    b 1b
9:  LEAVE
begin:
    ENTER
    GETX x7, now
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    ADR x9, mouse
    ldp w5, w6, [x9]
    CKCALL _gui_begin
    LEAVE
shot:
    ENTER 16
    mov x19, x0
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    CKCALL _gui_upload
    mov x0, x20
    bl _gfx_frame
    str x19, [sp]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_bookedit/%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE
; press(w0 x, w1 y in GUI pixels, w2 MOD_*): the left button
press:
    ENTER
    mov w19, w2
    lsl w0, w0, #1
    lsl w1, w1, #1
    ADR x9, mouse
    stp w0, w1, [x9]
    bl begin
    ADR x9, mouse
    ldp w3, w4, [x9]
    mov w0, #0
    mov w1, #1
    mov w2, w19
    CKCALL _ui_mouse
    ADR x9, mouse
    ldp w3, w4, [x9]
    mov w0, #0
    mov w1, #0
    mov w2, #0
    CKCALL _ui_mouse
    LEAVE
key:
    ENTER
    mov w19, w0
    mov w20, w1
    bl begin
    mov w0, w19
    mov w1, w20
    CKCALL _ui_key
    LEAVE
type:                               ; as the window does it: a key, then its character
    ENTER
    mov x19, x0
    bl begin
1:  ldrb w20, [x19], #1
    cbz w20, 9f
    mov w0, #0x7f
    mov w1, #0
    CKCALL _ui_key
    mov w0, w20
    CKCALL _ui_char
    b 1b
9:  LEAVE
act:
    mov x0, #0
    ret
; saved(x0 component, x1 field, w2 which page or -1) -> x0 cstr, "?" when it is not there
saved:
    ENTER 32+4*48
    mov x20, x1
    mov w21, w2
    ADR x9, got
    mov w10, #'?'
    strh w10, [x9]
    mov x1, x0
    ADR x0, iv
    add x2, sp, #32
    bl _item_comp_get
    cbz w0, 9f
    add x0, sp, #80
    add x1, sp, #32
    mov x2, x20
    bl _nbtr_get
    cbz w0, 9f
    add x22, sp, #80
    tbnz w21, #31, 2f
    mov x0, sp
    add x1, sp, #80
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #128
    bl _nbtr_next
    cbz w0, 9f
    subs w21, w21, #1
    b.ge 1b
    add x22, sp, #128
2:  ldr w9, [x22, #16]              ; NV_TYPE
    cmp w9, #10
    b.ne 3f
    add x0, sp, #176
    mov x1, x22
    CSTR x2, "raw"
    bl _nbtr_get
    add x22, sp, #176
3:  mov x0, x22
    ADR x1, got
    mov x2, #8192
    bl _nbtr_str
9:  ADR x0, got
    LEAVE
; give(cstr item): one of it into the first slot
give:
    ENTER
    bl _item_find
    mov w1, w0
    ADR x0, iv
    mov w2, #1
    bl _item_set
    LEAVE
edit:                               ; (w0 slot): the book in the first one
    ENTER
    mov w1, w0
    ADR x0, iv
    CKCALL _ui_book_use
    IS "a book is used", w0, #1
    TOP "and open", SC_BOOKEDIT
    LEAVE
name_is:                            ; () -> w0 0 when the stack is called Bob
    ENTER 48
    ADR x0, iv
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #8
    b.ne 9f
    mov x0, sp
    ADR x1, got
    mov x2, #64
    bl _nbtr_str
    ADR x0, got
    CSTR x1, "Bob"
    bl _strcmp
    LEAVE
9:  mov w0, #1
    LEAVE
later:                              ; () a second goes by
    GETX x9, now
    MOV64 x10, 1000000000
    add x9, x9, x10
    PUTX x9, now
    ret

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
    CKCALL _chl_init
    CKCALL _ui_open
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
    PUTX x9, now
    ADR x9, iv
    UIW x9, UI_INV
    ADR x9, vit
    UIW x9, UI_VIT
    adr x9, act
    UIW x9, UI_ACTION
    CSTR x9, "Someone"
    UIW x9, UI_NAME

    CSTR x0, "minecraft:stone"
    bl give
    ADR x0, iv
    mov w1, #0
    CKCALL _ui_book_use
    IS "stone is no book", w0, #0
    FOCUS "no book, no text", 0
    TOP "and opens nothing", SC_NONE
    CSTR x0, "minecraft:writable_book"
    bl give
    ADR x0, iv                      ; it has a name
    ADR x1, named
    mov w2, #1
    bl _work_edit
    bl name_is
    IS "it has a name", w0, #0
    ; ---- writing
    mov w0, #0
    bl edit
    CKCALL _ui_paused
    IS "a game of one player stands still", w0, #1
    AT "an empty book has a page", 0, 1
    TYPE "Hello"
    KEY VK_RETURN
    mov w0, #13                     ; the window sends it as a character too
    CKCALL _ui_char
    TYPE "you there"
    PAGE "a line break", "Hello\nyou there"
    SHOT write
    FOCUS "a book takes text", 1
    CARET "behind the second row", #203, #40, 10       ; 117 + 36 + 50; 31 + 9
    KEY VK_UP
    TYPE "!"
    PAGE "up: the column stays, at most the end", "Hello!\nyou there"
    KEY VK_HOME
    TYPE "<"
    KEY VK_DOWN
    KEY VK_END
    TYPE "."
    PAGE "Home and End are of the line", "<Hello!\nyou there."
    KEY VK_HOME, MOD_CMD
    TYPE "1"
    PAGE "with Cmd of the page", "1<Hello!\nyou there."
    KEY VK_END, MOD_CMD
    KEY VK_DELETE, MOD_CMD
    PAGE "a word is deleted", "1<Hello!\nyou "
    KEY VK_LEFT, MOD_CMD
    KEY VK_DELETE, MOD_CMD
    PAGE "a line break is white space between words", "you "
    TYPE "a"
    PAGE "typed at the start", "ayou "
    KEY VK_A, MOD_CMD
    KEY VK_X, MOD_CMD
    PAGE "cut", ""
    TYPE " 12345678901234567890"     ; a blank is 4 wide, a digit 6, a row 114
    KEY VK_HOME, MOD_CMD
    KEY VK_END
    CUR "a blank at the start does not break the row", 19
    KEY VK_DOWN
    CUR "the rest is below", 21
    KEY VK_A, MOD_CMD
    TYPE "1234567890 1234567 abc"
    KEY VK_UP
    CUR "up from the end of abc", 3
    KEY VK_END
    CUR "the blank the row breaks at is no part of it", 18
    KEY VK_A, MOD_CMD
    KEY VK_DELETE
    ; ---- 14 rows
    mov w20, #13
3:  TYPE "x"
    KEY VK_RETURN
    subs w20, w20, #1
    b.ne 3b
    KEY VK_RETURN
    PAGE "no fifteenth row", "x\nx\nx\nx\nx\nx\nx\nx\nx\nx\nx\nx\nx\n"
    TYPE "1234567890123456789"
    TYPE " "
    CUR "a blank behind the last row stays", 46
    TYPE "7"
    CUR "but nothing behind it", 46
    SHOT full
    ADR x0, clip
    CKCALL _clip_set
    KEY VK_V, MOD_CMD
    CUR "a paste that does not fit is refused as a whole", 46
    ; ---- pages
    PUTX wzr, sounds
    KEY VK_PGDN
    AT "a new page", 1, 2
    HEARD "is heard", 1
    KEY VK_V, MOD_CMD
    PAGE "pasted with its line breaks", "one two\nthree\n\nfour"
    PRESS 172, 165                  ; the book starts at 117: back at 160 to 183, forward at 233 to 256, 159 to 172 down
    AT "back", 0, 2
    CUR "the cursor is at its end", 46
    PRESS 244, 165
    AT "forward", 1, 2
    PAGE "it is all there", "one two\nthree\n\nfour"
    PRESS 244, 165
    PRESS 244, 165
    AT "two empty ones", 3, 4
    HEARD "all heard", 5
    KEY VK_PGUP
    KEY VK_PGUP
    ; ---- the mouse: the text starts at 153, 32, a row is 9 high
    bl later
    PRESS 171, 34
    TYPE "_"
    PAGE "a click between letters", "one_ two\nthree\n\nfour"
    KEY VK_DELETE
    bl later
    PRESS 153, 43
    bl later
    PRESS 165, 43, MOD_SHIFT
    SHOT selected
    TYPE "T"
    PAGE "Shift selects up to there", "one two\nTree\n\nfour"
    bl later
    PRESS 240, 90
    TYPE "s"
    PAGE "below and right of all is the end", "one two\nTree\n\nfours"
    bl later
    PRESS 171, 34                   ; behind the first word
    PRESS 171, 34
    TYPE "1"
    PAGE "two quick clicks select the word", "1 two\nTree\n\nfours"
    ; ---- the buttons with the keyboard
    KEY VK_TAB
    TYPE "zzz"
    PAGE "a button has the keys", "1 two\nTree\n\nfours"
    KEY VK_TAB
    KEY VK_TAB
    TYPE "z"
    PAGE "and then the text again", "1z two\nTree\n\nfours"
    KEY VK_DELETE
    ; ---- Escape
    KEY VK_ESC
    TOP "Escape closes", SC_NONE
    SENTN "and sends nothing", 0, 0
    HAS "nor writes", "minecraft:writable_book_content", "pages", 0, "?"
    ; ---- Done
    mov w0, #0
    bl edit
    AT "as it was", 0, 1
    TYPE "first"
    KEY VK_PGDN
    KEY VK_PGDN
    TYPE "third "
    KEY VK_RETURN
    KEY VK_PGDN
    KEY VK_PGDN
    AT "five pages", 4, 5
    PRESS 270, 206
    TOP "Done closes", SC_NONE
    SENTN "sent once", 0, 1
    SENTN "without the empty ones at the end", 8, 3
    SENTN "not signed", 12, 0
    SENT "the pages", "first||third \n|"
    HAS "written into the book", "minecraft:writable_book_content", "pages", 0, "first"
    HAS "the empty one between", "minecraft:writable_book_content", "pages", 1, ""
    HAS "the third", "minecraft:writable_book_content", "pages", 2, "third \n"
    HAS "and no fourth", "minecraft:writable_book_content", "pages", 3, "?"
    bl name_is
    IS "its name stays", w0, #0
    ; ---- another thing is in the slot meanwhile
    mov w0, #0
    bl edit
    AT "three pages", 0, 3
    PAGE "read again", "first"
    TYPE "!"
    ADR x0, other
    ADR x1, iv
    CKCALL _item_move
    CSTR x0, "minecraft:stone"
    bl give
    PRESS 270, 206
    TOP "it closes", SC_NONE
    HAS "nothing is written on a stone", "minecraft:writable_book_content", "pages", 0, "?"
    ADR x0, iv
    ADR x1, other
    CKCALL _item_move
    HAS "nor in the book", "minecraft:writable_book_content", "pages", 0, "first"
    ; ---- signing
    PUTX wzr, sent_n
    mov w0, #40
    bl edit
    KEY VK_PGDN
    KEY VK_PGDN
    KEY VK_PGDN
    TYPE "last"
    KEY VK_PGDN
    PRESS 160, 206
    TOP "the same screen", SC_BOOKEDIT
    SHOT sign_empty
    PRESS 160, 206
    KEY VK_RETURN
    TOP "without a title it cannot be signed", SC_BOOKEDIT
    TYPE " My  book of 20 letters"
    SHOT sign
    PRESS 270, 206                  ; Cancel
    AT "back in the pages", 4, 5
    TYPE "z"
    PAGE "that are written in again", "z"
    KEY VK_DELETE
    PRESS 160, 206
    KEY VK_DELETE
    KEY VK_DELETE
    TYPE " "
    SHOT sign_again
    PRESS 160, 206
    TOP "signed and closed", SC_NONE
    SENTN "sent once more", 0, 1
    SENTN "for the off hand", 4, 40
    SENTN "all pages", 8, 5
    SENTN "signed", 12, 1
    ADR x0, sent_t
    CSTR x1, "My  book of"
    bl _strcmp
    IS "15 letters, two of them taken away, no blank at the ends", w0, #0
    HAS "slot 40 is empty here: nothing happens to the first", "minecraft:writable_book_content", "pages", 0, "first"
    mov w0, #0
    bl edit
    PRESS 160, 206
    TYPE "Mine"
    KEY VK_RETURN
    TOP "Return signs too", SC_NONE
    CSTR x0, "minecraft:written_book"
    bl _item_find
    ADR x9, iv
    ldr w10, [x9, #SK_ITEM]
    mov w11, w0
    IS "a written book", w10, w11
    HAS "its title", "minecraft:written_book_content", "title", -1, "Mine"
    HAS "its author", "minecraft:written_book_content", "author", -1, "Someone"
    HAS "its first page", "minecraft:written_book_content", "pages", 0, "first"
    HAS "its last page", "minecraft:written_book_content", "pages", 2, "third \n"
    HAS "no longer writable", "minecraft:writable_book_content", "pages", 0, "?"
    bl name_is
    IS "its name still stays", w0, #0
    ; ---- reading
    PUTX wzr, sounds
    ADR x0, iv
    mov w1, #0
    CKCALL _ui_book_use
    IS "a written book is used", w0, #1
    TOP "and read", SC_BOOK
    CKCALL _ui_reading
    IS "it is no lectern", w0, #0
    CKCALL _ui_paused
    IS "the game stands still", w0, #1
    SHOT read
    KEY VK_PGDN
    PRESS 244, 165
    SHOT read_last
    HEARD "two turns", 2
    PRESS 244, 165
    HEARD "no button on the last page", 2
    CSTR x0, "minecraft:stone"      ; the player's own may go
    bl give
    KEY VK_PGUP
    KEY VK_PGUP
    SHOT read_first
    PRESS 213, 206
    TOP "Done", SC_NONE
    ; ---- a link to a page
    CSTR x0, "minecraft:written_book"
    bl give
    ADR x0, iv
    ADR x1, linked
    mov w2, #1
    bl _work_edit
    ADR x0, iv
    CKCALL _ui_book_read
    PUTX wzr, sounds
    SHOT link
    PRESS 156, 35
    SHOT linked
    HEARD "a link turns without a sound", 0
    KEY VK_ESC
    TOP "closed", SC_NONE
99: CSTR x0, "bookedit"
    bl _t_done
    LEAVE
.section __DATA,__data
.p2align 3
named:
    .quad n_key, n_val, 5, 8
linked:
    .quad l_key, l_val, l_end-l_val, 10
.macro NT type, name                        ; an entry of a compound
    .byte \type, 0, 9002f-9001f
9001: .ascii "\name"
9002:
.endm
.macro NS name, value
    .byte 8, 0, 9002f-9001f
9001: .ascii "\name"
9002: .byte 0, 9004f-9003f
9003: .ascii "\value"
9004:
.endm
n_key: .asciz "minecraft:custom_name"
n_val: .byte 0, 3
    .ascii "Bob"
l_key: .asciz "minecraft:written_book_content"
l_val:
    NS "author", "x"
    NT 9, "pages"
    .byte 10, 0, 0, 0, 3
    NT 10, "raw"
    NT 10, "click_event"
    NS "action", "change_page"
    NT 3, "page"
    .byte 0, 0, 0, 3, 0
    NS "text", "to the end"
    .byte 0, 0
    NS "raw", "two"
    .byte 0
    NS "raw", "three"
    .byte 0
    NT 10, "title"
    NS "raw", "t"
    .byte 0, 0
l_end:
clip: .asciz "one two\nthree\n\nfour"
