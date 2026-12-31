; A book in the hand: reading a written one, writing in a book and quill, signing it. Part of screens.s, behind the lectern's book.
; horizon-client/src/game/interface/books.rs
.set BK_MAX, 100                    ; MAX_PAGES
.set BK_CHARS, 1024                 ; PAGE_CHARS
.set BK_PAGE, BK_CHARS*4+4
.set BK_ROWS, 14                    ; LINES
.set BK_TITLE, 15
.set BK_WORDS, 8                    ; TE_FLAGS: it has several lines
.set BK_TEBUF, 0                    ; TE_BUF
.set TE_SEL, 20
.set TAG_STRING, 8                  ; contract.inc
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set VK_HOME, 115                   ; text.s
.set VK_END, 119
.zerofill __DATA,__bss,rd_book,SK_SIZE,4    ; the book that is read, the player's own may go meanwhile
.zerofill __DATA,__bss,bk_pages,BK_MAX*BK_PAGE,3
.zerofill __DATA,__bss,bk_ptrs,BK_MAX*8,3
.zerofill __DATA,__bss,bk_count,4,2
.zerofill __DATA,__bss,bk_now,4,2           ; the page that is open, from 0
.zerofill __DATA,__bss,bk_slot,4,2          ; 0..8 or 40
.zerofill __DATA,__bss,bk_sign,4,2          ; 1 = BookSignScreen
.zerofill __DATA,__bss,bk_te,TE_SIZE,3
.zerofill __DATA,__bss,bk_tewas,TE_SIZE,3
.zerofill __DATA,__bss,bk_was,BK_PAGE,3
.zerofill __DATA,__bss,bk_tite,TE_SIZE,3
.zerofill __DATA,__bss,bk_title,BK_TITLE*4+4,3
.zerofill __DATA,__bss,bk_lines,(BK_ROWS+1)*TL_SIZE,3
.zerofill __DATA,__bss,bk_n,4,2
.zerofill __DATA,__bss,bk_clicked,8,3
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
.irp f, _rm_book, _work_edit, _snd_find, _se_play_ui
.globl \f
.weak_definition \f
\f:
.endr
    mov x0, #0
    ret
.text

; _ui_book_use(SK*, w1 slot 0..8 or 40) -> w0 1 when it was a book, which is open now. use_book
FN _ui_book_use
    ENTER
    mov x19, x0
    mov w20, w1
    ldr w21, [x19, #SK_ITEM]
    CSTR x0, "minecraft:writable_book"
    bl _item_find
    cmp w0, w21
    b.ne 1f
    mov x0, x19
    mov w1, w20
    bl _ui_book_edit
    b 2f
1:  CSTR x0, "minecraft:written_book"
    bl _item_find
    cmp w0, w21
    mov w0, #0
    b.ne 9f
    mov x0, x19
    bl _ui_book_read
2:  mov w0, #1
9:  LEAVE

; bk_only(): a book that is open closes first
bk_only:
    BEGIN
1:  bl _ui_top
    cmp w0, #SC_BOOK
    b.eq 2f
    cmp w0, #SC_BOOKEDIT
    b.ne 9f
2:  bl _ui_back
    b 1b
9:  END

; ---- reading

; _ui_book_read(const SK*): opens a written book
FN _ui_book_read
    ENTER
    mov x19, x0
    bl bk_only
    ADR x0, rd_book
    mov x1, x19
    bl _item_copy
    STV wzr, rd_page
    mov w9, #1
    STV w9, rd_hand
    bl read_page
    mov w0, #SC_BOOK
    bl _ui_show
    LEAVE
x_book:
    STV wzr, rd_hand
    ADR x0, rd_book
    b _item_clear
; hand_turn(x1 1 back, 2 forward, 100 + n to that page): the page buttons turn it here. turn_page, book_follow_link
hand_turn:
    ENTER
    LDV w9, rd_page
    subs w10, w1, #100
    b.ge 3f
    cmp w1, #2
    b.eq 1f
    subs w10, w9, #1
    csel w10, w10, wzr, ge
    b 2f
1:  add w10, w9, #1
    LDV w11, rd_count
    cmp w10, w11
    csel w10, w10, w9, lt
2:  STV w10, rd_page
    bl page_sound
    b 4f
3:  STV w10, rd_page
4:  bl read_page
    LEAVE
; page_sound(): PageButton.playDownSound
page_sound:
    BEGIN
    CSTR x0, "minecraft:item.book.page_turn"
    bl _snd_find
    tbnz w0, #31, 9f
    fmov s0, #0.25
    fmov s1, #1.0
    bl _se_play_ui
9:  END

; ---- writing

; bk_text(w0 page) -> x0. Leaf
bk_text:
    ADR x9, bk_pages
    mov w10, #BK_PAGE
    umaddl x0, w0, w10, x9
    ret
; _ui_book_edit(const SK*, w1 slot 0..8 or 40): opens a book and quill
FN _ui_book_edit
    ENTER NI_SIZE+3*NV_SIZE
    mov x19, x0
    STV w1, bk_slot
    bl bk_only
    mov w20, #0
    ADR x9, bk_pages
    strb wzr, [x9]
    mov x0, x19
    CSTR x1, "minecraft:writable_book_content"
    add x2, sp, #NI_SIZE
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 5f
    add x0, sp, #NI_SIZE+NV_SIZE
    add x1, sp, #NI_SIZE
    CSTR x2, "pages"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 5f
    mov x0, sp
    add x1, sp, #NI_SIZE+NV_SIZE
    bl _nbtr_iter
1:  cmp w20, #BK_MAX
    b.hs 5f
    mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 5f
    add x21, sp, #NI_SIZE
    cmp w0, #TAG_COMPOUND           ; a Filterable: its text, or that as `raw`
    b.ne 2f
    str wzr, [sp, #NI_SIZE+2*NV_SIZE+NV_TYPE]
    add x0, sp, #NI_SIZE+2*NV_SIZE
    mov x1, x21
    CSTR x2, "raw"
    bl _nbtr_get
    add x21, sp, #NI_SIZE+2*NV_SIZE
2:  mov w0, w20
    bl bk_text
    mov x22, x0
    strb wzr, [x22]
    ldr w9, [x21, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.ne 3f
    mov x0, x21
    mov x1, x22
    mov x2, #BK_PAGE
    bl _nbtr_str
3:  add w20, w20, #1
    b 1b
5:  cmp w20, #0
    csinc w20, w20, wzr, ne
    STV w20, bk_count
    STV wzr, bk_now
    STV wzr, bk_sign
    STV xzr, bk_clicked
    ADR x9, bk_title
    strb wzr, [x9]
    ADR x0, bk_te
    ADR x1, bk_was
    mov w2, #BK_CHARS
    mov w3, #0
    mov w4, #0
    mov w5, #114
    mov w6, #9
    mov w7, #BK_WORDS
    bl _textedit_init
    ADR x0, bk_tite
    ADR x1, bk_title
    mov w2, #BK_TITLE
    mov w3, #0
    mov w4, #0
    mov w5, #114
    mov w6, #9
    mov w7, #0
    bl _textedit_init
    bl bk_load
    mov w0, #SC_BOOKEDIT
    bl _ui_show
    LEAVE
; _ui_book_page() -> x0 cstr what the open page says, w1 page from 0, w2 pages, w3 the cursor: for tests. Leaf
FN _ui_book_page
    ADR x9, bk_te
    ldr x0, [x9, #BK_TEBUF]
    LDV w1, bk_now
    LDV w2, bk_count
    ldr w3, [x9, #TE_CUR]
    ret
; bk_load(): the field has the open page, the cursor is at its end
bk_load:
    BEGIN
    LDV w0, bk_now
    bl bk_text
    mov x1, x0
    ADR x0, bk_te
    bl _textedit_open
    END
; bk_layout() -> w0 rows of the open page in bk_lines, 15 when they are too many. page_rows
bk_layout:
    BEGIN
    LDV x0, bk_te                   ; TE_BUF
    mov w1, #114
    MOV32 w2, (TW_BOOK|(BK_ROWS+1))
    ADR x3, bk_lines
    bl _text_wrap
    STV w0, bk_n
    END
; bk_row(w0 place in the text) -> x0 TL* of its row, w1 which. After bk_layout. caret_on. Leaf
bk_row:
    LDV w9, bk_n
    ADR x10, bk_lines
    LDV x11, bk_te
    mov w1, #0
1:  ldr x12, [x10, #TL_PTR]
    ldr w13, [x10, #TL_LEN]
    sub x12, x12, x11
    add w12, w12, w13
    cmp w0, w12
    b.ls 2f
    add w14, w1, #1
    cmp w14, w9
    b.hs 2f
    mov w1, w14
    add x10, x10, #TL_SIZE
    b 1b
2:  mov x0, x10
    ret
; bk_width(const TL*, w1 place in the text) -> w0 pixels from the row's start to there
bk_width:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    ldp x9, x10, [x0]
    ldr x11, [x0, #16]
    stp x9, x10, [sp, #16]
    str x11, [sp, #32]
    LDV x12, bk_te
    sub x9, x9, x12                 ; where it starts
    subs w9, w1, w9
    csel w9, w9, wzr, gt
    cmp w9, w10
    csel w9, w9, w10, lo
    str w9, [sp, #16+TL_LEN]
    add x0, sp, #16
    bl _text_line_width
    ldp x29, x30, [sp], #48
    ret
; bk_fit(const TL*, w1 pixels) -> w0 the place in the text there
bk_fit:
    ENTER
    mov x19, x0
    scvtf s0, w1
    ldr x0, [x19, #TL_PTR]
    ldr w1, [x19, #TL_LEN]
    add x1, x0, x1
    bl _text_fit
    ldr x9, [x19, #TL_PTR]
    LDV x10, bk_te
    sub x9, x9, x10
    add w0, w0, w9
    LEAVE
; bk_hold(): the page as it is, for bk_keep
bk_hold:
    BEGIN
    ADR x0, bk_tewas
    ADR x1, bk_te
    mov x2, #TE_SIZE
    bl _memcpy
    ADR x0, bk_was
    LDV x1, bk_te
    mov x2, #BK_PAGE
    bl _memcpy
    END
; bk_keep(): with more rows than a page has, all is as bk_hold had it. page_keep
bk_keep:
    BEGIN
    bl bk_layout
    cmp w0, #BK_ROWS
    b.ls 9f
    ADR x0, bk_te
    ADR x1, bk_tewas
    mov x2, #TE_SIZE
    bl _memcpy
    LDV x0, bk_te
    ADR x1, bk_was
    mov x2, #BK_PAGE
    bl _memcpy
    bl bk_layout
9:  END
; bk_turn(w0 1 forward, 0 back). turn_page: behind the last page comes a new one
bk_turn:
    ENTER
    LDV w19, bk_now
    LDV w20, bk_count
    mov w21, w19
    cbz w0, 2f
    add w21, w19, #1
    cmp w21, w20
    b.lo 3f
    mov w21, w19
    cmp w20, #BK_MAX
    b.hs 3f
    mov w0, w20
    bl bk_text
    strb wzr, [x0]
    add w20, w20, #1
    STV w20, bk_count
    add w21, w19, #1
    b 3f
2:  cbz w19, 3f
    sub w21, w19, #1
3:  cmp w21, w19
    b.eq 4f
    STV w21, bk_now
    bl bk_load
4:  bl page_sound
    LEAVE
; bk_line(w0 rows down, w1 1 with Shift). book_move_line
bk_line:
    ENTER
    mov w19, w0
    mov w20, w1
    bl bk_layout
    ADR x21, bk_te
    ldr w0, [x21, #TE_CUR]
    bl bk_row
    adds w19, w19, w1
    csel w19, w19, wzr, gt
    ldr w1, [x21, #TE_CUR]
    bl bk_width
    add w1, w0, #2                  ; LINE_SEEK_PIXEL_BIAS
    LDV w9, bk_n
    sub w9, w9, #1
    cmp w19, w9
    csel w19, w19, w9, lt
    mov w9, #TL_SIZE
    ADR x0, bk_lines
    umaddl x0, w19, w9, x0
    bl bk_fit
    mov w1, w0
    mov x0, x21
    mov w2, w20
    bl _textedit_seek
    LEAVE
; bk_edge(w0 1 the row's end, 0 its start, w1 1 with Shift). book_line_edge
bk_edge:
    ENTER
    mov w19, w0
    mov w20, w1
    bl bk_layout
    ADR x21, bk_te
    ldr w0, [x21, #TE_CUR]
    bl bk_row
    ldr x9, [x0, #TL_PTR]
    ldr w10, [x0, #TL_LEN]
    ldr x11, [x21, #BK_TEBUF]
    sub x1, x9, x11
    cmp w19, #0
    csel w10, w10, wzr, ne
    add w1, w1, w10
    mov x0, x21
    mov w2, w20
    bl _textedit_seek
    LEAVE
; bk_tab(w0 MOD_*): from the text to the buttons, and behind the last one back to it
bk_tab:
    ENTER
    LDV w19, ui_focus
    and w20, w0, #MOD_SHIFT
    mov w0, w20
    bl next_focus
    cmn w19, #1
    b.eq 9f
    LDV w9, ui_focus
    cmp w9, w19
    cset w10, le
    cset w11, ge
    cmp w20, #0
    csel w10, w11, w10, ne
    cbz w10, 9f
    mov w9, #-1
    STV w9, ui_focus
9:  mov w0, #1
    LEAVE
; bk_char(w0 code point): typed
bk_char:
    ENTER
    mov w19, w0
    LDV w9, ui_focus
    cmn w9, #1
    b.ne 9f
    cmp w19, #' '                   ; the key of a line break has put it in already
    b.lo 9f
    LDV w9, bk_sign
    cbz w9, 1f
    ADR x0, bk_tite
    mov w1, w19
    bl _textedit_char
    b 9f
1:  bl bk_hold
    ADR x0, bk_te
    mov w1, w19
    bl _textedit_char
    bl bk_keep
9:  LEAVE
k_bookedit:                                 ; (w0 key, w1 MOD_*). book_input
    ENTER
    mov w19, w0
    mov w20, w1
    cmp w19, #VK_TAB
    b.ne 1f
    mov w0, w20
    bl bk_tab
    b 98f
1:  LDV w9, ui_focus
    cmn w9, #1
    b.eq 2f
    mov w0, #0                      ; a button has the keys
    b 99f
2:  and w21, w20, #MOD_SHIFT
    LDV w9, bk_sign
    cbz w9, 4f
    cmp w19, #VK_RETURN
    b.eq 3f
    cmp w19, #VK_ENTER
    b.eq 3f
    ADR x0, bk_tite
    mov w1, w19
    mov w2, w20
    bl _textedit_key
    b 98f
3:  ADR x9, bk_tite
    ldr w9, [x9, #TE_LEN]
    cbz w9, 98f
    mov w0, #1
    bl bk_save
    b 98f
4:  mov w0, #0
    cmp w19, #VK_PGUP
    b.eq 5f
    mov w0, #1
    cmp w19, #VK_PGDN
    b.ne 6f
5:  bl bk_turn
    b 98f
6:  mov w1, w21
    mov w0, #-1
    cmp w19, #VK_UP
    b.eq 7f
    mov w0, #1
    cmp w19, #VK_DOWN
    b.ne 8f
7:  bl bk_line
    b 98f
8:  tbnz w20, #1, 12f               ; with Cmd to the page's start and end
    mov w0, #0
    cmp w19, #VK_HOME
    b.eq 11f
    mov w0, #1
    cmp w19, #VK_END
    b.ne 12f
11: bl bk_edge
    b 98f
12: bl bk_hold
    ADR x0, bk_te
    cmp w19, #VK_RETURN
    b.eq 13f
    cmp w19, #VK_ENTER
    b.eq 13f
    mov w1, w19
    mov w2, w20
    bl _textedit_key
    cmp w0, #2
    b.ne 98f
    b 14f
13: CSTR x1, "\n"
    bl _textedit_insert
14: bl bk_keep
98: mov w0, #1
99: LEAVE
; bk_at() -> w0 2 when the mouse is on the button to the next page, 1 on that to the one before, else 0
bk_at:
    LDV w9, bk_now
    cmp w9, #0
    cset w0, ne
    mov w1, #1
    b turn_at
; bk_tx() -> w0 where the title starts: its box is 114 wide and centres it
bk_tx:
    ENTER
    ADR x0, bk_title
    bl _text_width
    mov w9, #114
    sub w19, w9, w0
    bl read_left
    add w0, w0, #36
    add w0, w0, w19, asr #1
    LEAVE
; bk_click(): the left button on no widget. book_click
bk_click:
    ENTER
    LDV x19, bk_clicked             ; MouseHandler: a second click within 250 ms
    ADR x9, _gui
    ldr x10, [x9, #GU_NOW]
    STV x10, bk_clicked
    sub x10, x10, x19
    MOV32 w11, 250000000
    cmp x10, x11
    cset w20, lo
    cmp x19, #0
    csel w20, w20, wzr, ne
    LDV w22, ui_mods
    and w22, w22, #MOD_SHIFT
    LDV w9, bk_sign
    cbnz w9, 5f
    bl bk_at
    cbz w0, 1f
    sub w0, w0, #1
    bl bk_turn
    b 9f
1:  bl read_left
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_MX]
    sub w10, w10, w0
    sub w21, w10, #36
    cmp w21, #114
    b.hs 9f
    subs w23, w11, #32
    b.lt 9f
    cmp w23, #BK_ROWS*9
    b.hs 9f
    cbz w20, 2f
    ADR x0, bk_te
    bl _textedit_word
    b 9f
2:  bl bk_layout
    mov w9, #9
    udiv w9, w23, w9
    sub w10, w0, #1
    cmp w9, w10
    csel w9, w9, w10, lo
    mov w10, #TL_SIZE
    ADR x0, bk_lines
    umaddl x0, w9, w10, x0
    mov w1, w21
    bl bk_fit
    mov w1, w0
    ADR x0, bk_te
    mov w2, w22
    bl _textedit_seek
    b 9f
5:  bl read_left                    ; book_title_click
    ADR x9, _gui
    ldp w21, w11, [x9, #GU_MX]
    sub w10, w21, w0
    sub w10, w10, #36
    cmp w10, #114
    b.hs 9f
    sub w11, w11, #50
    cmp w11, #9
    b.hs 9f
    bl bk_tx
    subs w9, w21, w0
    csel w9, w9, wzr, gt
    scvtf s0, w9
    ADR x9, bk_tite
    ldr w1, [x9, #TE_LEN]
    ADR x0, bk_title
    add x1, x0, x1
    bl _text_fit
    mov w1, w0
    ADR x0, bk_tite
    mov w2, w22
    bl _textedit_seek
9:  LEAVE
; bk_blank() -> w0 1 while the title says nothing. String.isBlank
bk_blank:
    ENTER
    ADR x19, bk_title
1:  mov x0, x19
    bl _text_next
    cbz w1, 2f
    add x19, x19, w1, uxtw
    bl _text_space
    cbnz w0, 1b
    b 3f
2:  mov w0, #1
3:  LEAVE
b_bookedit:
    BEGIN
    LDV w9, bk_sign
    cbnz w9, 1f
    BTN 10, "book.signButton", w26, -100, w24, 196, 98
    BTN 11, "gui.done", w26, 2, w24, 196, 98
    END
1:  BTN 12, "book.finalizeButton", w26, -100, w24, 196, 98
    str x0, [sp, #-16]!
    bl bk_blank
    ldr x9, [sp], #16
    cbz w0, 2f
    mov w10, #WF_OFF
    str w10, [x9, #WG_FLAGS]
2:  BTN 13, "gui.cancel", w26, 2, w24, 196, 98
    END
a_bookedit:                                 ; 10 sign, 11 done; 12 sign and close, 13 back to writing
    cmp w0, #11
    b.lo 1f
    b.eq 3f
    cmp w0, #13
    b.lo 4f
    STV wzr, bk_sign                ; what the title says stays
    b fresh
1:  BEGIN
    mov w9, #1
    STV w9, bk_sign
    ADR x0, bk_tite
    ADR x1, bk_title
    bl _textedit_open
    bl fresh
    END
3:  mov w0, #0
    b bk_save
4:  mov w0, #1
; bk_save(w0 1 = signed): the server hears of it, the book in the inventory changes, the screen closes. save_book
bk_save:
    ENTER
    mov w19, w0
    LDV w20, bk_count
    mov x21, #0
    cbnz w19, 3f
1:  cbz w20, 5f                     ; eraseEmptyTrailingPages
    sub w0, w20, #1
    bl bk_text
    ldrb w9, [x0]
    cbnz w9, 5f
    sub w20, w20, #1
    b 1b
3:  ADR x21, bk_title               ; String.trim
31: ldrb w9, [x21]
    cbz w9, 5f
    cmp w9, #' '
    b.hi 32f
    add x21, x21, #1
    b 31b
32: mov x0, x21
    bl _strlen
33: sub x0, x0, #1                  ; it ends at something that is no space
    ldrb w9, [x21, x0]
    cmp w9, #' '
    b.ls 33b
    add x0, x21, x0
    strb wzr, [x0, #1]
5:  ADR x22, bk_ptrs
    mov w23, #0
6:  cmp w23, w20
    b.hs 7f
    mov w0, w23
    bl bk_text
    str x0, [x22, w23, uxtw #3]
    add w23, w23, #1
    b 6b
7:  LDV w0, bk_slot
    mov x1, x22
    mov w2, w20
    mov x3, x21
    bl _rm_book
    mov w0, w20
    mov x1, x21
    bl bk_write
    bl _ui_back
    LEAVE
; bk_write(w0 pages, all in bk_ptrs, x1 the title or 0): into the slot the book was opened from
bk_write:
    mov w2, w0
    mov x3, x1
    UI x0, UI_INV
    cbz x0, 9f
    LDV w9, bk_slot
    add x0, x0, x9, lsl #5
    ADR x1, bk_ptrs
    UI x4, UI_NAME
    b _ui_book_write
9:  ret
; _ui_book_write(SK*, x1 const char *const pages[], w2 how many, x3 the title or 0, x4 who writes or 0). write_book: whatever was
; written goes into the stack if that is a book and quill. Uses nothing of the screen: serve.s calls it for a guest
FN _ui_book_write
    ENTER 32+3*32                   ; NW, ED[3] of work.s
    mov x19, x0
    mov x26, x1
    mov w20, w2
    mov x21, x3
    mov x27, x4
    CSTR x0, "minecraft:writable_book"
    bl _item_find
    ldr w9, [x19, #SK_ITEM]
    cmp w0, w9
    b.ne 9f
    ldr w9, [x19, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    mov x0, sp
    bl _nbtw_init
    mov w22, #0                     ; the pages say something
    cbz x21, 2f
    mov w22, #1
    mov x0, sp                      ; WrittenBookContent of what the player wrote: the generation is 0, which is left out
    CSTR x1, "title"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "raw"
    mov x2, x21
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    CSTR x1, "author"
    CSTR x2, ""
    cmp x27, #0
    csel x2, x2, x27, eq
    bl _nbtw_string
2:  cbz w20, 4f
    mov x0, sp
    CSTR x1, "pages"
    mov w2, #TAG_COMPOUND
    mov w3, w20
    bl _nbtw_list
    mov w23, #0
3:  ldr x2, [x26, w23, uxtw #3]
    ldrb w9, [x2]
    orr w22, w22, w9
    mov x0, sp
    CSTR x1, "raw"
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    add w23, w23, #1
    cmp w23, w20
    b.lo 3b
4:  cbz x21, 5f
    mov x0, sp
    CSTR x1, "resolved"
    mov x2, #1
    bl _nbtw_byte
5:  mov x0, sp
    bl _nbtw_end
    CSTR x24, "minecraft:writable_book_content"
    CSTR x25, "!minecraft:writable_book_content"
    cbz x21, 6f
    CSTR x0, "minecraft:written_book"
    bl _item_find
    tbnz w0, #31, 8f
    str w0, [x19, #SK_ITEM]         ; signBook transmutes it: name and all else stay
    mov x25, x24
    CSTR x24, "minecraft:written_book_content"
6:  add x9, sp, #32
    ldp x10, x11, [sp]              ; NW_BUF, NW_LEN
    mov w12, #TAG_COMPOUND
    cmp w22, #0
    csel w12, w12, wzr, ne
    stp x24, x10, [x9]              ; ED_KEY, ED_PTR, ED_LEN, ED_TYPE
    stp x11, x12, [x9, #16]
    stp x25, xzr, [x9, #32]
    stp xzr, xzr, [x9, #48]
    mov x0, x19
    mov x1, x9
    mov w2, #2
    bl _work_edit
8:  mov x0, sp
    bl _nbtw_free
9:  LEAVE

; ---- drawing

; bk_invert(w0 left, w1 top, w2 right, w3 bottom): GuiGraphics.textHighlight
bk_invert:
    scvtf s0, w0
    scvtf s1, w1
    scvtf s2, w2
    scvtf s3, w3
    movi d4, #0
    movi d5, #0
    movi d6, #0
    movi d7, #0
    mov w0, #-1
    MOV32 w1, (HL_INVERT|HL_SOLID)
    b _gui_quad
; bk_caret(const TE*, w1 x, w2 y): the cursor, 300 ms there and 300 ms not
bk_caret:
    LDV w9, ui_focus
    cmn w9, #1
    b.ne 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    stp w1, w2, [sp, #24]
    mov w0, w1                      ; an input method composes there
    mov w1, w2
    mov w2, #10
    bl _ime_caret
    ldr x0, [sp, #16]
    ldp w1, w2, [sp, #24]
    ldp x29, x30, [sp], #32
    ADR x9, _gui
    ldr x9, [x9, #GU_NOW]
    ldr x10, [x0, #TE_SINCE]
    subs x9, x9, x10
    csel x9, x9, xzr, hs
    MOV32 w10, 300000000
    udiv x9, x9, x10
    tbnz w9, #0, 9f
    mov w0, w1
    mov w1, w2
    mov w2, #1
    mov w3, #9
    mov w4, #0xff000000
    b _gui_fill
9:  ret
h_bookedit:
    ENTER
    bl book_back
    mov w19, w0
    LDV w9, bk_sign
    cbnz w9, Lbk_sign
    bl bk_at
    mov w1, w0
    LDV w9, bk_now
    cmp w9, #0
    cset w2, ne
    mov w3, #1
    mov w0, w19
    bl book_turns
    mov w0, w19
    LDV w1, bk_now
    LDV w2, bk_count
    bl book_number
    bl bk_layout
    cmp w0, #BK_ROWS
    mov w9, #BK_ROWS
    csel w20, w0, w9, lo
    mov w0, w19
    ADR x1, bk_lines
    mov w2, w20
    bl book_rows
    ADR x21, bk_te
    ldp w9, w10, [x21, #TE_CUR]
    cmp w9, w10
    b.eq 3f
    csel w22, w9, w10, lo
    csel w23, w10, w9, lo
    ADR x24, bk_lines
    mov w25, #31
1:  ldr x9, [x24, #TL_PTR]
    ldr w10, [x24, #TL_LEN]
    ldr x11, [x21, #BK_TEBUF]
    sub x9, x9, x11
    add w10, w9, w10
    cmp w22, w9
    csel w26, w22, w9, hi           ; what of the row is selected
    cmp w23, w10
    csel w27, w23, w10, lo
    cmp w26, w27
    b.hs 2f
    mov x0, x24
    mov w1, w26
    bl bk_width
    mov w26, w0
    mov x0, x24
    mov w1, w27
    bl bk_width
    add w9, w19, #36
    add w2, w9, w0
    add w0, w9, w26
    mov w1, w25
    add w3, w25, #9
    bl bk_invert
2:  add x24, x24, #TL_SIZE
    add w25, w25, #9
    subs w20, w20, #1
    b.ne 1b
3:  ldr w0, [x21, #TE_CUR]
    bl bk_row
    mov w22, w1
    ldr w1, [x21, #TE_CUR]
    bl bk_width
    add w1, w19, #36
    add w1, w1, w0
    add w2, w22, w22, lsl #3
    add w2, w2, #31
    mov x0, x21
    bl bk_caret
    LEAVE
Lbk_sign:
    TR x0, "book.editTitle"
    mov w1, #34
    mov w2, #0xff000000
    bl 7f
    bl bk_tx
    mov w20, w0
    mov w1, w0
    ADR x0, bk_title
    mov w2, #50
    mov w3, #0xff000000
    mov w4, #0
    bl _text_draw
    ADR x21, bk_tite
    ldr w0, [x21, #TE_CUR]
    bl bk_upto
    add w22, w20, w0
    ldr w0, [x21, #TE_SEL]
    bl bk_upto
    add w9, w20, w0
    cmp w9, w22
    b.eq 1f
    csel w0, w9, w22, lt
    csel w2, w22, w9, lt
    mov w1, #49
    mov w3, #60
    bl bk_invert
1:  mov x0, x21
    mov w1, w22
    mov w2, #49
    bl bk_caret
    TR x20, "book.byAuthor"
    CSTR x1, ""
    UI x9, UI_NAME
    cmp x9, #0
    csel x1, x1, x9, eq
    mov x0, x20
    bl fmt1
    mov w1, #60
    MOV32 w2, 0xff404040
    bl 7f
    TR x0, "book.finalizeWarning"
    mov w1, #114
    MOV32 w2, (TW_BOOK|BK_ROWS)
    ADR x3, bk_lines
    bl _text_wrap
    mov w20, w0
    ADR x21, bk_lines
    mov w22, #82
2:  cbz w20, 9f
    mov x0, x21
    add w1, w19, #36
    mov w2, w22
    mov w3, #0xff000000
    mov w4, #0
    bl _text_line
    add x21, x21, #TL_SIZE
    add w22, w22, #9
    sub w20, w20, #1
    b 2b
9:  LEAVE
7:  stp x29, x30, [sp, #-32]!       ; x0 cstr, w1 y, w2 color: in the middle of the page
    stp w1, w2, [sp, #16]
    str x0, [sp, #24]
    bl _text_width
    mov w9, #114
    sub w9, w9, w0
    add w1, w19, #36
    add w1, w1, w9, asr #1
    ldr x0, [sp, #24]
    ldp w2, w3, [sp, #16]
    mov w4, #0
    bl _text_draw
    ldp x29, x30, [sp], #32
    ret
; bk_upto(w0 bytes) -> w0 width of the title up to there
bk_upto:
    ENTER
    ADR x19, bk_title
    add x19, x19, w0, uxtw
    ldrb w20, [x19]
    strb wzr, [x19]
    ADR x0, bk_title
    bl _text_width
    strb w20, [x19]
    LEAVE
