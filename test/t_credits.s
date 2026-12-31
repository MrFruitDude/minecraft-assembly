; Test of credits.s. The texts in it are made up: those of win_screen.rs's own tests ("Studio", "Ada", "Bo", ...), which gives the
; expected lines too. With a player's own install (MCASM_MINECRAFT_DIR) the real files are counted as well, against WT_LINES,
; which test/credits_run.sh works out from the same files; no word of them is printed or kept.
; Build and run: sh test/credits_run.sh
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.set GU_NOW, 48
.set GU_NEXT, 0
.set UI_NAME, 104
.set CAP, 60000
.set WL_SIZE, 24
.set NW_SIZE, 32
.set NV_SIZE, 48
.set S_WIN, SC_WIN
.set S_CREDITS, SC_CREDITS
.zerofill __DATA,__common,_ent_g,1024,3
.globl _ent_g
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,is,512,4
.zerofill __DATA,__bss,pl,64,4
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,want,8,3                 ; the table of the fake files
.zerofill __DATA,__bss,nw,256,4
.zerofill __DATA,__bss,nv,NV_SIZE,4
; what the stand-ins saw
.zerofill __DATA,__bss,s_top,4,2
.zerofill __DATA,__bss,s_home,4,2
.zerofill __DATA,__bss,s_homeret,4,2    ; what the way home answers
.zerofill __DATA,__bss,s_resp,4,2
.zerofill __DATA,__bss,s_cool,4,2
.zerofill __DATA,__bss,s_stop,4,2
.zerofill __DATA,__bss,s_homepl,8,3
.zerofill __DATA,__bss,mm,64,4
.globl _ui, _lvl_main
.zerofill __DATA,__common,_ui,256,4
.zerofill __DATA,__common,_lvl_main,4096,4

.macro ZERO v
    adrp x9, \v@PAGE
    str wzr, [x9, \v@PAGEOFF]
.endm
.macro SET v, n
    MOV32 w10, \n
    adrp x9, \v@PAGE
    str w10, [x9, \v@PAGEOFF]
.endm
.macro EXPECT name, r, v
    mov w10, \r                        ; first: \r may be w9
    MOV32 w9, \v
    cmp w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm
.macro WORD name, var, v
    ADR x9, \var
    ldr w10, [x9]
    MOV32 w9, \v
    cmp w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm
.macro FEXPECT name, s, v
    fmov w10, \s
    ldr w9, 7780f
    b 7781f
    .p2align 2
7780: .float \v
7781:
    cmp w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm

; ---------------------------------------------------------------- stand-ins
FN _ui_top
    ADR x9, s_top
    ldr w0, [x9]
    ret
FN _ui_show
    ADR x9, s_top
    str w0, [x9]
    ret
FN _ui_only                             ; as screens.s: what is open is told that everything closes
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w1, #1
    bl hook_close
    ldr x0, [sp, #16]
    ADR x9, s_top
    str w0, [x9]
    ldp x29, x30, [sp], #32
    ret
FN _ui_back
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #0
    bl hook_close
    ZERO s_top
    ldp x29, x30, [sp], #16
    ret
hook_close:                             ; (w1)
    ADR x9, s_top
    ldr w9, [x9]
    cmp w9, #S_WIN
    b.lo 1f
    ADR x9, _ui_win
    ldr x9, [x9]
    cbz x9, 1f
    mov w0, #AQ_CLOSE
    br x9
1:  ret
FN _port_home
    ADR x9, s_homepl
    str x0, [x9]
    ADR x9, s_home
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, s_homeret
    ldr w0, [x9]
    ret
FN _gm_pflags                              ; of a spectator only
    cmp w0, #GM_SPECTATOR
    mov w0, #16
    csel w0, w0, wzr, eq
    ret
FN _rm_respawn
    ADR x9, s_resp
    b count
FN _iu_cooldowns_clear
    ADR x9, s_cool
    b count
FN _se_stop_sound
    ADR x9, s_stop
count:
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _se_music
    ADR x0, mm
    ret

; files(cstr entry, u64 *size) -> malloc'd bytes: from the table in `want` {name, text} ended by 0
files:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x9, want
    ldr x21, [x9]
1:  ldr x1, [x21]
    cbz x1, 8f
    mov x0, x19
    bl _strcmp
    cbz w0, 2f
    add x21, x21, #16
    b 1b
2:  ldr x0, [x21, #8]
    bl _strlen
    str x0, [x20]
    ldr x0, [x21, #8]
    bl _strdup
    LEAVE
8:  mov x0, #0
    LEAVE

.section __TEXT,__cstring,cstring_literals
f_end:  .asciz "assets/minecraft/texts/end.txt"
f_cre:  .asciz "assets/minecraft/texts/credits.json"
f_post: .asciz "assets/minecraft/texts/postcredits.txt"
.section __TEXT,__const
t_none: .asciz ""
t_ign:  .asciz "ignored"
t_list: .asciz "[]"
t_stop: .asciz "End."
t_poem: .ascii "\302\2473Hello PLAYERNAME.\r\n\n\302\2472\302\247f\302\247k\302\247a\302\247bkey\n"
        .byte 0
; two in a line, one in the next: their numbers go on. And PLAYERNAM is no name
t_two:  .ascii "\302\247f\302\247k\302\247a\302\247b \302\247f\302\247k\302\247a\302\247b PLAYERNAMooooooooooooooo PLAYERNAMEPLAYERNAME\r\302\247f\302\247k\302\247a\302\247b"
        .byte 0
; ends in the space that a break takes; codes alone are no text
t_edge: .ascii "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \n\302\2473\n"
        .byte 0
t_wrap:
.rept 49
    .ascii "a "
.endr
    .asciz "a"
t_cre:  .ascii "[{\"section\":\"Studio\",\"disciplines\":[\n {\"discipline\":\"\",\"titles\":[{\"title\":\"Head\",\"names\":[\"Ada\",\"Bo\"]}]},\n"
        .asciz " {\"discipline\":\"Art\",\"titles\":[{\"title\":\"Artist\",\"names\":[]}]}]}]"
; keys the other way round, a second section, other types, names with quotes, commas, brackets and beyond ASCII
t_odd:  .ascii "[ {\"disciplines\" : [ {\"titles\" : [ {\"names\" : [ \"A, \\\"B\\\" ]\" , 7 , \"\303\211\\u00e9\" ] , \"title\" : \"T\" } , 5 ] } ] , \"section\" : \"One\" } ,"
        .asciz " { \"section\" : 3 , \"disciplines\" : null } , [] ]"
t_bad:  .asciz "[{\"section\":\"Studio\"},]"
.section __DATA,__const
.p2align 3
w_poem: .quad f_end, t_poem, f_cre, t_list, f_post, t_stop, 0
w_wrap: .quad f_end, t_wrap, f_cre, t_list, f_post, t_none, 0
w_two:  .quad f_end, t_two, f_cre, t_list, f_post, t_none, 0
w_edge: .quad f_end, t_edge, f_cre, t_list, f_post, t_none, 0
w_cre:  .quad f_end, t_ign, f_cre, t_cre, f_post, t_ign, 0
w_odd:  .quad f_cre, t_odd, 0
w_bad:  .quad f_cre, t_bad, 0
w_no:   .quad 0
; expected lines: {text with its codes, 1 = centred, color as text.s keeps it or 0}
.macro L text, mid=0, color=0
    .section __TEXT,__const
7790: .ascii "\text"
    .byte 0
    .section __DATA,__const
    .p2align 3
    .quad 7790b
    .long \mid, \color
.endm
.macro EMPTY n
.rept \n
    L ""
.endr
.endm
.p2align 3
x_poem: L "\302\2473Hello Steve."
    EMPTY 2                             ; behind it, and for the empty line
    L "\302\2472\302\247f\302\247kXXXXXXkey"    ; LegacyRandom(8124371): 6, 6, 5, 3
    EMPTY 9
    L "End."
    EMPTY 9
    .quad 0
x_two: L "\302\247f\302\247kXXXXXX \302\247f\302\247kXXXXXX PLAYERNAMooooooooooooooo"
    L "SteveSteve", 0, 0x01ffffff       ; the break keeps the color
    EMPTY 1
    L "\302\247f\302\247kXXXXX"
    EMPTY 9
    EMPTY 9                             ; postcredits.txt is there and empty: one line, and 8
    .quad 0
x_edge: L "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    EMPTY 2
    EMPTY 8
    EMPTY 9
    .quad 0
x_cre: L "============", 1, 0x01ffffff
    L "Studio", 1, 0x0155ffff
    L "============", 1, 0x01ffffff
    EMPTY 2
    L "Head", 0, 0x01aaaaaa
    L "           Ada", 0, 0x01ffffff
    L "           Bo", 0, 0x01ffffff
    EMPTY 2
    L "Art", 1, 0x0155ffff
    EMPTY 2
    L "Artist", 0, 0x01aaaaaa
    EMPTY 2
    .quad 0
x_odd: L "============", 1, 0x01ffffff
    L "One", 1, 0x0155ffff
    L "============", 1, 0x01ffffff
    EMPTY 2
    L "T", 0, 0x01aaaaaa
    L "           A, \"B\" ]", 0, 0x01ffffff
    L "           ", 0, 0x01ffffff      ; as_str().unwrap_or_default()
    L "           \303\211\303\251", 0, 0x01ffffff
    EMPTY 2
    L "", 0, 0x01aaaaaa                 ; a title that is no object has no name and nobody
    EMPTY 2
    L "============", 1, 0x01ffffff
    L "", 1, 0x0155ffff
    L "============", 1, 0x01ffffff
    EMPTY 2
    L "============", 1, 0x01ffffff
    L "", 1, 0x0155ffff
    L "============", 1, 0x01ffffff
    EMPTY 2
    .quad 0
.text

; lines(x0 table, x1 cstr name): what is open against the table
lines:
    ENTER
    mov x19, x0
    mov x24, x1
    ADR x9, _wt_lines
    ldr x20, [x9]
    ADR x9, _wt_n
    ldr w21, [x9]
    mov w22, #0
1:  ldr x23, [x19]
    cbz x23, 5f
    cmp w22, w21
    b.hs 4f
    mov x0, x23
    bl _strlen
    ldr w9, [x20, #8]
    cmp w0, w9
    b.ne 3f
    mov x2, x0
    ldr x0, [x20]
    mov x1, x23
    bl _memcmp
    cbnz w0, 3f
    ldr w9, [x20, #20]
    ldr w10, [x19, #8]
    cmp w9, w10
    b.ne 3f
    ldr w9, [x20, #12]
    ldr w10, [x19, #12]
    cmp w9, w10
3:  cset w0, eq
    mov x1, x24
    mov x2, x22
    bl _t_check
4:  add x19, x19, #16
    add x20, x20, #WL_SIZE
    add w22, w22, #1
    b 1b
5:  cmp w22, w21
    cset w0, eq
    mov x1, x24
    mov x2, #1000
    add x2, x2, x21
    bl _t_check
    LEAVE

; frame(x0 ns since the last one): one picture of 640 x 480 at scale 1
frame:
    ENTER
    ADR x9, now
    ldr x10, [x9]
    add x7, x10, x0
    str x7, [x9]
    ADR x0, verts
    MOV32 w1, CAP
    mov w2, #640
    mov w3, #480
    mov w4, #1
    mov w5, #0
    mov w6, #0
    bl _gui_begin
    ADR x9, _ui_win
    ldr x16, [x9]
    mov w0, #AQ_BACK
    bl call16
    LEAVE
call16:
    br x16

; held(w0 virtual key, w1 1 down): in the input
held:
    ADR x9, is+IS_KEYS
    lsr w10, w0, #3
    and w11, w0, #7
    mov w12, #1
    lsl w12, w12, w11
    ldrb w13, [x9, w10, uxtw]
    bic w14, w13, w12
    orr w13, w13, w12
    cmp w1, #0
    csel w13, w13, w14, ne
    strb w13, [x9, w10, uxtw]
    ret
.macro KEY k, d
    mov w0, #\k
    mov w1, #\d
    bl held
    ADR x0, is
    ADR x1, pl
    bl _win_frame
.endm
.macro SPEED name, v
    bl _wt_speed
    FEXPECT "\name", s0, \v
.endm
.macro OPEN files, mode
    ADR x9, \files
    ADR x10, want
    str x9, [x10]
    mov w0, #\mode
    mov w1, #0
    CKCALL _wt_open
.endm
.macro LINES name, table
    ADR x0, \table
    CSTR x1, "\name"
    bl lines
.endm

FN _main
    ENTER 64
    ADR x9, files
    ADR x10, _assets_over
    str x9, [x10]
    ADR x9, w_no
    ADR x10, want
    str x9, [x10]
    ADR x9, now
    mov x10, #1000
    str x10, [x9]
    CSTR x9, "Steve"
    ADR x10, _ui
    str x9, [x10, #UI_NAME]
    bl _text_open                       ; no font: every character is a box 6 wide, as in win_screen.rs's tests
    EXPECT "no font", w0, 0
    mov x0, #0
    CKCALL _win_exit
    EXPECT "nothing before _win_credits", w0, 0
    CKCALL _win_credits
    SET _wt_song, 77                    ; there is no pack here

    ; the lines
    OPEN w_poem, 1
    LINES "the poem", x_poem
    ADR x9, _wt_lines                   ; the hidden name is of characters nobody can read
    ldr x9, [x9]
    ldr w10, [x9, #3*WL_SIZE+16]
    EXPECT "the line begins plain", w10, 0xffffffff
    OPEN w_two, 1
    LINES "two hidden names", x_two
    ADR x9, _wt_lines
    ldr x9, [x9]
    ldr w9, [x9, #1*WL_SIZE+16]         ; TF_RANDOM goes on
    ubfx w9, w9, #5, #1
    EXPECT "after a break still hidden", w9, 1
    OPEN w_edge, 1
    LINES "a space at the end", x_edge
    OPEN w_wrap, 1
    ADR x9, _wt_lines
    ldr x19, [x9]
    ldr w9, [x19, #8]                   ; win_screen.rs says 41, 41 and 15 of them
    EXPECT "wrapped 0", w9, 41
    ldr w9, [x19, #WL_SIZE+8]
    EXPECT "wrapped 1", w9, 41
    ldr w9, [x19, #2*WL_SIZE+8]
    EXPECT "wrapped 2", w9, 15
    ldr w9, [x19, #3*WL_SIZE+8]
    EXPECT "wrapped 3", w9, 0
    OPEN w_cre, 2
    LINES "the credits", x_cre
    bl _wt_length                       ; 16 lines of 12, twice the height, 24. The screen is 0 high before a frame
    FEXPECT "how long without a screen", s0, 216.0
    OPEN w_odd, 2
    LINES "odd credits", x_odd
    OPEN w_bad, 2
    WORD "no lines of a broken file", _wt_n, 0
    OPEN w_no, 1
    WORD "no files, no lines", _wt_n, 0

    ; keys_set_the_scroll_speed_and_direction
    OPEN w_cre, 2
    SET s_top, S_CREDITS
    SPEED "credits", 0.75
    KEY 49, 1
    SPEED "space", 3.75
    KEY 59, 0
    KEY 59, 1
    KEY 62, 1
    SPEED "both controls", 26.25
    KEY 126, 1
    SPEED "and up", -26.25
    KEY 49, 0
    SPEED "up", -0.75
    KEY 126, 0
    KEY 59, 0
    KEY 62, 0
    SPEED "let go", 0.75
    KEY 59, 1                           ; control was down when it opened: not before it is pressed again
    OPEN w_cre, 1
    SPEED "the poem", 0.5
    KEY 49, 1
    SPEED "control held from before", 2.5
    KEY 59, 0
    KEY 59, 1
    SPEED "control pressed again", 10.0
    KEY 59, 0
    KEY 49, 0

    ; win_scroll_advances_by_the_clocks_delta_ticks, and the_screen_ends_once_everything_rolled_past
    OPEN w_cre, 1
    SET s_top, S_WIN
    mov x0, #5000
    bl frame
    WORD "the first frame stands", _wt_scroll, 0
    MOV32 w0, 62500000                  ; 1.25 ticks
    bl frame
    ADR x9, _wt_scroll
    ldr s0, [x9]
    FEXPECT "1.25 ticks", s0, 0.625
    KEY 126, 1
    MOV32 w0, 500000000
    bl frame
    WORD "not above the start", _wt_scroll, 0
    KEY 126, 0
    OPEN w_cre, 2
    SET s_top, S_CREDITS
    mov x0, #1
    bl frame
    bl _wt_length
    FEXPECT "how long", s0, 1176.0      ; 16 * 12 + 480 + 480 + 24
    MOV64 x0, 78350000000               ; 1567 ticks of 0.75: 1175.25
    bl frame
    ADR x0, is
    ADR x1, pl
    CKCALL _win_frame
    WORD "not over yet", s_top, S_CREDITS
    MOV32 w0, 50000000                  ; 1176 is not beyond 1176
    bl frame
    ADR x0, is
    ADR x1, pl
    CKCALL _win_frame
    WORD "not at the end itself", s_top, S_CREDITS
    MOV32 w0, 50000000
    bl frame
    ADR x0, is
    ADR x1, pl
    CKCALL _win_frame
    WORD "over", s_top, 0
    WORD "closed", _wt_mode, 0
    WORD "its lines are gone", _wt_n, 0
    ADR x0, is
    ADR x1, pl
    CKCALL _win_frame
    WORD "from the options nobody goes anywhere", s_home, 0

    bl Ldrawn
    bl Lway
    bl Lfile
    bl Lreal
    CSTR x0, "credits"
    bl _t_done
    LEAVE

; where things are drawn: a box of the missing glyph is four fills in the shadow's color and four in its own
Ldrawn:
    ENTER
    OPEN w_cre, 2
    SET s_top, S_CREDITS
    mov x0, #1
    bl frame
    bl quads
    EXPECT "at first the text is below", w0, 0
    ; 1000 / 0.75 ticks: 1000 up. logo_y = 530, the text begins at 630, line i is at -370 + 12 i: nothing but the last line,
    ; which is empty. So go 500 up: line 0 at 130
    OPEN w_cre, 2
    mov x0, #1
    bl frame
    MOV64 x0, 32000000000               ; 640 ticks: 480 up, line 0 at 150
    bl frame
    bl first
    ; "============" is 72 wide: 320 - 36 = 284, its shadow one further
    FEXPECT "the heading's shadow, x", s0, 285.0
    FEXPECT "the heading's shadow, y", s1, 151.0
    bl quads
    ; 12 + 6 + 12 + 4 + (3 + 2) + 3 + 6 characters, spaces are boxes too without a font: 11 before each name
    mov w9, w0
    EXPECT "the boxes", w9, (48+22)*8
    ; half a line is still seen at the upper edge: y + 20 > 0
    OPEN w_cre, 2
    mov x0, #1
    bl frame
    MOV64 x0, 43333333333               ; 866.67 ticks: 650 up, line 0 at -20
    bl frame
    bl quads
    ; "Studio" is at -8: of its 6 characters only the lower side of the shadow is on the screen
    EXPECT "the first line is out", w0, (30+22)*8+6
    mov x0, #0
    bl _ui_only
    LEAVE
; quads() -> w0 how many were drawn
quads:
    ADR x9, _gui
    ldr x9, [x9, #GU_NEXT]
    ADR x10, verts
    sub x9, x9, x10
    mov w10, #4*HV_SIZE
    udiv x0, x9, x10
    ret
first:
    ADR x9, verts
    ldp s0, s1, [x9]
    ret

; out of the End
.macro FRAME
    ADR x0, is
    ADR x1, pl
    CKCALL _win_frame
.endm
Lway:
    ENTER
    ZERO s_stop
    SET s_top, 0
    ADR x9, w_poem
    ADR x10, want
    str x9, [x10]
    ADR x0, pl
    CKCALL _win_exit
    EXPECT "he sees the poem", w0, 1
    WORD "it is open", s_top, S_WIN
    WORD "with the poem", _wt_mode, 1
    CKCALL _win_seen
    EXPECT "seen as it opens", w0, 1
    CKCALL _win_music
    EXPECT "its music", w0, 1
    ADR x0, pl
    CKCALL _win_exit
    EXPECT "and stays", w0, 1
    ; server_travel.rs, won_game: a tick passes without him, and between ticks he is what he was
    ADR x9, pl
    mov w10, #0
    str w10, [x9, #PL_MODE]
    CKCALL _win_away
    EXPECT "between ticks he is there", w0, 0
    ADR x0, pl
    CKCALL _win_out
    EXPECT "the tick is without him", w0, 1
    CKCALL _win_away
    EXPECT "everybody can ask", w0, 1
    WORD "as if he only watched", pl+PL_MODE, GM_SPECTATOR
    WORD "for blasts too", _ent_g+272, 16
    ADR x0, pl
    CKCALL _win_in
    WORD "after it he has his mode", pl+PL_MODE, 0
    CKCALL _win_away
    EXPECT "and is there", w0, 0
    ADR x0, pl
    CKCALL _win_out
    SET pl+PL_MODE, 1
    ADR x0, pl
    CKCALL _win_in
    WORD "a command's mode stays", pl+PL_MODE, 1
    ADR x9, _wt_n
    ldr w19, [x9]
    EXPECT "the same lines", w19, 23
    SET mm+40, 77                       ; what plays: the credits
    CKCALL _ui_back                     ; Escape
    WORD "not from the screen's own closing", s_home, 0
    WORD "its music stops", s_stop, 1
    WORD "nothing plays", mm+40, 0xffffffff
    CKCALL _win_music
    EXPECT "no music", w0, 0
    ADR x0, pl
    CKCALL _win_exit
    EXPECT "until he goes he stays", w0, 1
    ADR x0, pl
    CKCALL _win_out
    EXPECT "and is not there", w0, 1
    ADR x0, pl
    CKCALL _win_in
    WORD "without a second poem", _wt_mode, 0
    SET s_homeret, -1                   ; the way is not free
    FRAME
    WORD "asked", s_home, 1
    WORD "still the old player", s_cool, 0
    ADR x0, pl
    CKCALL _win_out
    EXPECT "refused: he stays away", w0, 1
    ADR x0, pl
    CKCALL _win_in
    SET s_homeret, 0
    SET s_home, 0
    FRAME
    WORD "home", s_home, 1
    ADR x0, pl
    CKCALL _win_out
    EXPECT "away until the switch", w0, 1
    ADR x0, pl
    CKCALL _win_in
    WORD "a new player", s_cool, 1
    ADR x9, s_homepl
    ldr x9, [x9]
    ADR x10, pl
    cmp x9, x10
    cset w0, eq
    CHECK "he himself", #0
    FRAME
    WORD "once", s_home, 1
    ADR x0, pl
    CKCALL _win_out
    EXPECT "at home he is there again", w0, 0
    ADR x0, pl
    CKCALL _win_exit
    EXPECT "the second time at once", w0, 0

    ; everything closes: he quits the world or dies
    mov x0, #0
    bl fresh
    ADR x0, pl
    CKCALL _win_exit
    EXPECT "another world, another poem", w0, 1
    SET mm+40, 12
    mov w0, #0
    CKCALL _ui_only
    FRAME
    WORD "nobody goes home", s_home, 1
    WORD "other music plays on", s_stop, 1
    WORD "closed all the same", _wt_mode, 0
    ADR x0, pl
    CKCALL _win_exit
    EXPECT "and he has seen it", w0, 0

    CKCALL _win_reset
    CKCALL _win_seen
    EXPECT "a new world, without a file", w0, 0
    ; a guest comes in while the player waits to go home: that stays
    SET _wt_due, 1
    SET _wt_own, 0
    CKCALL _win_reset
    WORD "a guest leaves the way home alone", _wt_due, 1
    SET _wt_own, 1
    CKCALL _win_reset
    WORD "another world does not", _wt_due, 0

    ; a guest
    bl fresh
    SET _wt_own, 0
    ADR x0, pl
    CKCALL _win_exit
    EXPECT "a guest goes at once", w0, 0
    WORD "no poem here", s_top, 0
    SET _wt_own, 1

    ; a server
    CKCALL _win_remote
    WORD "a server's poem", s_top, S_WIN
    ADR x9, _wt_scroll
    mov w10, #0x41000000
    str w10, [x9]
    CKCALL _win_remote
    WORD "said twice it goes on", _wt_scroll, 0x41000000
    CKCALL _ui_back
    FRAME
    WORD "PERFORM_RESPAWN", s_resp, 1
    WORD "and not home", s_home, 1

    ; over a server's world the credits from the options may be open
    ADR x9, _ui_win
    ldr x16, [x9]
    mov w0, #AQ_OPEN
    bl call16
    WORD "the credits", s_top, S_CREDITS
    WORD "alone", _wt_mode, 2
    ADR x0, pl
    CKCALL _win_out
    EXPECT "the credits from the menu change nothing", w0, 0
    CKCALL _win_remote
    WORD "give way", s_top, S_WIN
    WORD "to the poem", _wt_mode, 1
    CKCALL _ui_back
    FRAME
    WORD "and respawn", s_resp, 2
    LEAVE

; fresh(): another world, whose file says nothing of credits
fresh:
    ENTER
    ADR x0, nv
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    stp xzr, xzr, [x0, #32]
    bl _win_nbt_read
    LEAVE

; seenCredits in the player's file, there and back
.macro BACK name, v
    SET _wt_seen, \v
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, nw
    CKCALL _win_nbt_write
    ADR x0, nw
    bl _nbtw_end
    SET _wt_seen, 1-\v
    ADR x9, nw
    ldp x1, x2, [x9]
    ADR x0, nv
    bl _nbtr_root
    ADR x0, nv
    CKCALL _win_nbt_read
    CKCALL _win_seen
    EXPECT "\name", w0, \v
.endm
Lfile:
    ENTER
    BACK "seen", 1
    BACK "not seen", 0
    LEAVE

; the player's own files
Lreal:
    ENTER 16
    CSTR x0, "WT_LINES"
    bl _getenv
    cbz x0, 8f
    bl _atoi
    mov w19, w0
    ADR x9, _assets_over
    str xzr, [x9]
    bl _assets_open
    cbnz w0, 8f
    bl _gui_reload
    bl _text_reload
    bl _text_open
    mov w0, #2
    mov w1, #0
    CKCALL _wt_open
    ADR x9, _wt_n
    ldr w9, [x9]
    cmp w9, w19
    cset w0, eq
    CHECK "the lines of the real credits", x9
    mov w0, #1
    mov w1, #0
    CKCALL _wt_open
    ADR x9, _wt_n
    ldr w20, [x9]
    sub w9, w20, w19
    cmp w9, #150
    cset w0, hi
    CHECK "and the poem before and after", x9
    mov x0, #1
    bl frame
    ADR x9, _gui+24
    ldr w9, [x9]
    EXPECT "all quads fit", w9, 0
    ; the first quad is the End's, over the whole screen; the second darkens it
    ADR x9, verts
    ldr w10, [x9, #HV_LAYER]
    and w10, w10, #0x300
    EXPECT "the End behind the poem", w10, 0x300
    ADR x9, verts
    ldr w10, [x9, #4*HV_SIZE+HV_LAYER]
    and w10, w10, #0x300
    EXPECT "the vignette", w10, 0x100
    LEAVE
8:  CSTR x0, "SKIP: the player's own texts are not here\n"
    bl _printf
    LEAVE

