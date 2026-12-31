; Test of the games of the local network in the list of servers (screens.s): the rows, selection by mouse and keys, scrolling, where a join
; goes, looking again, and what is told to lanfind.s. Its three functions are made up here, so nothing touches a network: never add lanfind.
; Two pictures: build/t_gui/854_lan_rows.bmp and 854_lan_none.bmp.
;   TN=lanrows tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx ime ../test/stub_gui
.include "test.inc"
.include "parity.inc"
.set CAP, 60000
.set GU_W, 32
.set GU_H, 36
.set UI_ACTION, 0
.set UI_SERVERS, 48
.set UI_NSERVERS, 60
.set UI_OPT, 8
.set SV_SIZE, 64
.set VK_RETURN, 36
.set VK_UP, 126
.set VK_DOWN, 125
.set SC_SERVERS, 4
.set UA_JOIN, 8
.set UA_CONNECT, 9
.set UA_REFRESH, 14
; lanfind.s, LF
.set LF_JOIN, 8
.set LF_SHOWN, 72
.set LF_MOTD, 592
.set LF_SIZE, 3680
.globl _win_state
.zerofill __DATA,__bss,_win_state,192,4
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,servers,4*SV_SIZE,4
.zerofill __DATA,__bss,found,LF_SIZE*70,4       ; what the network has
.zerofill __DATA,__bss,nfound,4,2
.zerofill __DATA,__bss,starts,4,2
.zerofill __DATA,__bss,stops,4,2
.zerofill __DATA,__bss,lists,4,2
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,did,40*4,4
.zerofill __DATA,__bss,last,8*4,4
.zerofill __DATA,__bss,said,256,4
.zerofill __DATA,__bss,size_w,4,2
.zerofill __DATA,__bss,size_h,4,2
.zerofill __DATA,__bss,size_s,4,2
.zerofill __DATA,__bss,mouse_x,4,2
.zerofill __DATA,__bss,mouse_y,4,2
.zerofill __DATA,__bss,most,4,2
.zerofill __DATA,__bss,with_hud,4,2
.zerofill __DATA,__bss,now,8,3
.macro PUTI w, sym, off=0
    adrp x17, \sym@PAGE+\off
    str \w, [x17, \sym@PAGEOFF+\off]
.endm
.macro GETI w, sym, off=0
    adrp x17, \sym@PAGE+\off
    ldr \w, [x17, \sym@PAGEOFF+\off]
.endm
.macro SHOT name
    CSTR x0, "\name"
    bl shot
.endm
.macro OPEN sc
    mov w0, #\sc
    CKCALL _ui_only
.endm
.macro IS name, want                ; w0
    mov w9, #\want
    cmp w0, w9
    mov w10, w0
    cset x0, eq
    CHECK "\name", x10
.endm
.macro WAS name, sym, want
    GETI w0, \sym
    IS "\name", \want
.endm
.macro DID name, code, want
    ADR x9, did
    ldr w0, [x9, #4*\code]
    IS "\name", \want
.endm
.macro SAID name, text
    ADR x0, said
    CSTR x1, "\text"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "\name", xzr
.endm
.macro ROW n                        ; a press on row n of the list as it is without scrolling
    mov w0, #\n
    bl row
.endm
.macro BUTTON x, y                  ; from the middle and from the lower edge
    mov w0, #213+\x
    ADR x9, size_h
    ldr w1, [x9]
    lsr w1, w1, #1
    sub w1, w1, #\y
    mov w2, #0
    mov w3, #0
    bl click
.endm
.text
.p2align 2
; the three of lanfind.s
.globl _lanf_start, _lanf_stop, _lanf_list
_lanf_start:
    GETI w9, starts
    add w9, w9, #1
    PUTI w9, starts
    ret
_lanf_stop:
    GETI w9, stops
    add w9, w9, #1
    PUTI w9, stops
    ret
_lanf_list:                         ; (out, cap) -> how many
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    GETI w9, lists
    add w9, w9, #1
    PUTI w9, lists
    GETI w19, nfound
    cmp w19, w1
    csel w19, w19, w1, ls
    mov w9, #LF_SIZE
    mul w2, w19, w9
    ADR x1, found
    bl _memcpy
    mov w0, w19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; game1(w0 which, x1 join, x2 shown, x3 motd)
game1:
    ENTER
    mov x20, x1
    mov x21, x2
    mov x22, x3
    ADR x19, found
    mov w9, #LF_SIZE
    umaddl x19, w0, w9, x19
    add x0, x19, #LF_JOIN
    mov x1, x20
    mov x2, #64
    bl _strlcpy
    add x0, x19, #LF_SHOWN
    mov x1, x21
    mov x2, #520
    bl _strlcpy
    add x0, x19, #LF_MOTD
    mov x1, x22
    mov x2, #LF_SIZE-LF_MOTD
    bl _strlcpy
    LEAVE
.macro GAME n, join, shown, motd
    mov w0, #\n
    CSTR x1, "\join"
    CSTR x2, "\shown"
    CSTR x3, "\motd"
    bl game1
.endm
row:
    ENTER
    mov w9, #36
    mov w10, #33+2+18
    madd w1, w0, w9, w10
    mov w0, #213
    mov w2, #0
    mov w3, #0
    bl click
    bl frame
    LEAVE
; frame(): one more frame, not saved
frame:
    ENTER
    bl begin
    CKCALL _ui_draw
    CKCALL _gui_end
    LEAVE
; the game's answer: counts and remembers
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
point:
    ENTER
    GETI w9, size_s
    mul w19, w0, w9
    mul w20, w1, w9
    PUTI w19, mouse_x
    PUTI w20, mouse_y
    bl begin
    LEAVE
key:
    ENTER
    mov w1, #0
    CKCALL _ui_key
    LEAVE

FN _main
    ENTER
    mov w0, #60                     ; a loop without end ends the test
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _rt_log
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 2f
    bl _recipe_init
    bl _model_init
2:  CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    mov x0, #0
    mov w1, #854
    mov w2, #960
    bl _gfx_init
    MOV64 x9, 100000000000
    PUTI x9, now
    adrp x19, _ui@GOTPAGE
    ldr x19, [x19, _ui@GOTPAGEOFF]
    ADR x9, game
    str x9, [x19, #UI_ACTION]
    ADR x20, servers
    str x20, [x19, #UI_SERVERS]
    CSTR x9, "One"
    CSTR x10, "one.invalid"
    stp x9, x10, [x20]
    CSTR x9, "Two"
    CSTR x10, "two.invalid"
    stp x9, x10, [x20, #SV_SIZE]
    mov w0, #854
    mov w1, #960
    mov w2, #2
    PUTI w0, size_w
    PUTI w1, size_h
    PUTI w2, size_s
    bl _gfx_resize
    mov w0, #5
    mov w1, #5
    bl point

    ; not before the list is shown
    OPEN 1
    bl frame
    WAS "the title looks for nothing", starts, 0
    WAS "and has nothing to end", stops, 0
    WAS "nor asks", lists, 0
    CKCALL _ui_servers
    bl frame
    WAS "the list starts the search", starts, 1
    bl frame
    bl frame
    WAS "once", starts, 1
    WAS "and asks each frame", lists, 3
    SHOT lan_none
    ROW 0
    ROW 0
    DID "the line that says it looks joins nothing", UA_CONNECT, 0
    DID "nor a server", UA_JOIN, 0
    BUTTON -100, 42                 ; Join Server
    DID "nothing is chosen, nothing joined", UA_CONNECT, 0

    ; two servers, then the line, then three games
    mov w9, #2
    str w9, [x19, #UI_NSERVERS]
    GAME 0, "10.0.0.2:25565", "10.0.0.2:25565", "Alex - A \302\247agreen\302\247r world"
    GAME 1, "", "somewhere.invalid", "No port"
    GAME 2, "[fe80::1]:25566", "named.invalid:1", "\377\300 broken \342\202"
    mov w9, #3
    PUTI w9, nfound
    bl frame
    ROW 3
    SHOT lan_rows
    DID "one press chooses a game", UA_CONNECT, 0
    ROW 3
    DID "a second one joins", UA_CONNECT, 1
    SAID "at its address", "10.0.0.2:25565"
    DID "it is no server of the list", UA_JOIN, 0
    ROW 5
    BUTTON -100, 42
    DID "the button joins", UA_CONNECT, 2
    SAID "where it was heard from, not where its text says", "[fe80::1]:25566"
    ROW 4
    BUTTON -100, 42
    DID "without a port", UA_CONNECT, 3
    SAID "there is no address", ""
    ; Edit and Delete are for servers
    BUTTON -120, 18
    CKCALL _ui_top
    IS "a game is not edited", SC_SERVERS
    BUTTON -40, 18
    CKCALL _ui_top
    IS "nor deleted", SC_SERVERS
    ROW 2
    BUTTON -100, 42
    DID "the line between chooses nothing", UA_CONNECT, 3
    ROW 1
    DID "a server is chosen", UA_JOIN, 0
    ROW 1
    DID "and joined", UA_JOIN, 1
    DID "as a server", UA_CONNECT, 3

    ; keys: 2, then the games
    mov w0, #VK_DOWN
    bl key
    bl frame
    mov w0, #VK_RETURN
    bl key
    DID "down goes from the last server to the first game", UA_CONNECT, 4
    SAID "the first", "10.0.0.2:25565"
    mov w0, #VK_DOWN
    bl key
    mov w0, #VK_DOWN
    bl key
    mov w0, #VK_DOWN
    bl key
    bl frame
    mov w0, #VK_RETURN
    bl key
    SAID "it ends at the last", "[fe80::1]:25566"
    mov w0, #VK_UP
    bl key
    mov w0, #VK_UP
    bl key
    mov w0, #VK_UP
    bl key
    bl frame
    mov w0, #VK_RETURN
    bl key
    DID "up goes back to the servers", UA_JOIN, 2

    ; what was chosen goes away
    ROW 5
    mov w9, #1
    PUTI w9, nfound
    bl frame
    BUTTON -100, 42
    DID "a game that is gone is not joined", UA_CONNECT, 5
    ; more than there is room for
    mov w9, #70
    PUTI w9, nfound
    bl frame
    bl frame
    mov w20, #80
3:  mov w0, #VK_DOWN
    bl key
    subs w20, w20, #1
    b.ne 3b
    GAME 63, "10.0.0.9:9", "10.0.0.9:9", "Last"
    bl frame
    mov w0, #VK_RETURN
    bl key
    SAID "64 of them are listed", "10.0.0.9:9"
    ; the last is in sight, so a press on the lowest row joins it
    ADR x9, did
    ldr w21, [x9, #4*UA_CONNECT]
    mov w0, #213
    mov w1, #480-60-18
    mov w2, #0
    mov w3, #0
    bl click
    ADR x9, did
    ldr w0, [x9, #4*UA_CONNECT]
    sub w0, w0, w21
    IS "and the list scrolls as far", 1
    SAID "to it", "10.0.0.9:9"

    ; looking again, and the end
    mov w9, #0
    PUTI w9, nfound
    GETI w21, starts
    GETI w22, stops
    BUTTON 40, 18                   ; Refresh
    DID "refresh asks the servers", UA_REFRESH, 1
    bl frame
    GETI w0, starts
    sub w0, w0, w21
    IS "and looks again", 1
    GETI w0, stops
    sub w0, w0, w22
    IS "after an end", 1
    OPEN 1
    bl frame
    bl frame
    GETI w0, stops
    sub w0, w0, w22
    IS "another screen ends it once", 2
    GETI w21, lists
    bl frame
    GETI w0, lists
    sub w0, w0, w21
    IS "and nothing is asked", 0
99: CSTR x0, "lanrows"
    bl _t_done
    LEAVE
