; The End poem and the credits: win_screen.rs and game/interface/win.rs of crates/horizon-client, reference/horizon.
; The texts, the logo and the pictures are read from the player's own install when the screen opens (_assets_read, so a
; resource pack can replace them) and are forgotten when it closes. None of them is in our files.
;
;   _win_credits()              once, after _ui_open: from now on _ui_win and _win_exit answer
;   _ui_win                     fn(w0 AQ_*, w1), what screens.s asks. 0 = there are no credits
;                               AQ_BACK draws all of it; AQ_CLOSE, w1 1 = everything closes, else the player closed it;
;                               AQ_OPEN the credits without the poem, from Credits & Attribution
;   _win_exit(PL*) -> w0 1      portal.s asks at the exit of the End: he sees the poem now and goes home after it
;   _win_remote()               a server says that the game is won (game event 4)
;   _win_frame(IS*, PL*)        20 times a second, whatever is open: held keys, the end, and what follows it
;   _win_music() -> w0 1        while the music of the credits plays
;   _win_seen() -> w0 1         whether the player whose turn it is has seen the credits
;   _win_reset()                before a world of our own is entered: a new player has no file to read
;   _win_nbt_write(NW*), _win_nbt_read(const NV*)  seenCredits of the player's file
;   _win_seat                   what of it is each player's own, for serve.s
; Main thread only. Not there: what the narrator would say.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "sound.inc"

.ifndef SC_WIN
.error "ui.inc has no SC_WIN: credits-screens.patch is not in"
.endif
.ifndef SC_CREDITS
.error "ui.inc has no SC_CREDITS: credits-screens.patch is not in"
.endif
.set UI_NAME, 104                       ; screens.s
.set GU_W, 32                           ; gui.s
.set GU_H, 36
.set GU_NOW, 48
.set SR_X, 0
.set SR_Y, 2
.set SR_W, 4
.set SR_H, 6
.set HL_COVER, HL_GUI|HL_SOLID          ; world.metal hud_fs, cover(): bits 0-7 x / 8, 8-9 how, 10-13 log2 of the side, 21-31 y
.set CO_DARKEN, 0x100
.set CO_END, 0x300                      ; the End portal: u the same bits of end_sky without "how", v the time in ticks
.set TF_SHADOW, 1                       ; text.s
.set MM_DELAY, 32                       ; soundev.s
.set MM_EVENT, 40
; WL: one line, a TL of text.s with a word more
.set TL_PTR, 0
.set TL_LEN, 8
.set TL_COLOR, 12
.set TL_FLAGS, 16
.set WL_MID, 20                         ; u32 1 = centred
.set WL_SIZE, 24
.set WHITE, 0x01ffffff                  ; 0xBBGGRR, bit 24 as text.s marks a color
.set YELLOW, 0x0155ffff
.set GRAY, 0x01aaaaaa
.set LINE_H, 12
.set WRAP_W, 256
; WK: a walk over the elements of a JSON array
.set WK_AT, 0
.set WK_END, 8
.set WK_JV, 16
.set WK_SIZE, 48
.set NV_SIZE, 48                        ; nbt.s
.set VK_SPACE, 49
.set VK_LCTRL, 59
.set VK_RCTRL, 62
.set VK_UP, 126
; what follows the end
.set FIN_HOME, 1                        ; out of the End
.set FIN_SERVER, 2                      ; PERFORM_RESPAWN

.comm _ui_win,8,3               ; screens.s has it
.zerofill __DATA,__bss,wn_mode,4,2      ; 0 closed, 1 the poem and the credits, 2 the credits alone
.zerofill __DATA,__bss,wn_fin,4,2       ; FIN_*
.zerofill __DATA,__bss,wn_due,4,2       ; FIN_* once it is over: done by the next _win_frame
.zerofill __DATA,__bss,wn_sent,4,2      ; 1 = _port_home has taken him: wn_due ends with the next _win_frame
.zerofill __DATA,__bss,wn_lines,8,3     ; WL[]
.zerofill __DATA,__bss,wn_n,4,2
.zerofill __DATA,__bss,wn_cap,4,2
.zerofill __DATA,__bss,wn_text,24,3     ; the memory their text is in, one for each file
.zerofill __DATA,__bss,wn_put,8,3       ; where the next text goes, and the end of that memory
.zerofill __DATA,__bss,wn_lim,8,3
.zerofill __DATA,__bss,wn_scroll,4,2    ; f32 GUI pixels
.zerofill __DATA,__bss,wn_when,8,3      ; ns, the last frame; 0 = none yet
.zerofill __DATA,__bss,wn_keys,4,2      ; 1 space, 2 left control, 4 right control, 8 up
.zerofill __DATA,__bss,wn_skip,4,2      ; those of them that were down before it opened
.zerofill __DATA,__bss,wn_song,4,2      ; the event of its music
.zerofill __DATA,__bss,wn_seen,4,2      ; seenCredits
.zerofill __DATA,__bss,wn_own,4,2       ; 1 = this is the player at this computer
.zerofill __DATA,__bss,wn_gone,4,2      ; 1 = this tick passes without him
.zerofill __DATA,__bss,wn_gm,4,2        ; his PL_MODE meanwhile

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm

.section __DATA,__const
.p2align 3
.globl _win_seat
_win_seat:
    .quad wn_seen, 4
    .quad wn_own, 4
    .quad 0

; ---------------------------------------------------------------- opening and closing

FN _win_credits
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #1
    STV w9, wn_own
    CSTR x0, "minecraft:sound_event"
    CSTR x1, "minecraft:music.credits"
    bl _reg_find
    STV w0, wn_song
    ADR x9, hook
    STV x9, _ui_win
    ldp x29, x30, [sp], #16
    ret

.p2align 2
hook:                                   ; (w0 AQ_*, w1)
    cmp w0, #AQ_BACK
    b.eq draw
    cmp w0, #AQ_CLOSE
    b.eq closed
    cmp w0, #AQ_OPEN
    b.eq 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #2
    mov w1, #0
    bl open
    mov w0, #SC_CREDITS
    bl _ui_show
    ldp x29, x30, [sp], #16
    ret

; _win_exit(PL*) -> w0 1: he stays until _port_home. server_travel.rs: seen_credits is set as the poem opens
FN _win_exit
    LDV x9, _ui_win
    LDV w10, wn_own                     ; a guest goes home at once
    cmp x9, #0
    ccmp w10, #0, #4, ne
    b.eq 8f
    LDV w9, wn_mode
    LDV w10, wn_due
    orr w9, w9, w10
    cbnz w9, 7f                         ; it is on, or he is about to go
    LDV w9, wn_seen
    cbnz w9, 8f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #1
    STV w9, wn_seen
    mov w0, #0
    bl _ui_only
    mov w0, #1
    mov w1, #FIN_HOME
    bl open
    mov w0, #SC_WIN
    bl _ui_show
    ldp x29, x30, [sp], #16
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

; server_travel.rs, Guest::won_game: while he reads he is in no level: he does not move, starve, burn or drown, nothing hits him and
; nobody sees him, and the world goes on. Here he is a spectator while a tick runs. Between ticks his own mode is there, for the save
; _win_out(PL*) -> w0 1: a tick begins, without him. _win_in(PL*): it is over. _win_away() -> w0 1 between the two
.set EPF_GONE, 272                      ; G_PFLAGS of _ent_g, entity.s
FN _win_out
    LDV w9, wn_mode
    LDV w10, wn_fin
    cmp w9, #1
    ccmp w10, #FIN_HOME, #0, eq
    LDV w9, wn_due
    ccmp w9, #FIN_HOME, #4, ne
    b.ne 1f
    ldr w9, [x0, #PL_MODE]
    STV w9, wn_gm
    mov w9, #GM_SPECTATOR
    str w9, [x0, #PL_MODE]
    mov w9, #1
    STV w9, wn_gone
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #GM_SPECTATOR
    bl _gm_pflags
    ADR x9, _ent_g
    str w0, [x9, #EPF_GONE]
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret
FN _win_in
    LDV w9, wn_gone
    cbz w9, 1f
    STV wzr, wn_gone
    ldr w9, [x0, #PL_MODE]              ; a command may have given him another one
    cmp w9, #GM_SPECTATOR
    b.ne 1f
    LDV w9, wn_gm
    str w9, [x0, #PL_MODE]
1:  ret
FN _win_away
    LDV w0, wn_gone
    ret

; _win_remote(): apply_packet.rs, WIN_GAME while the screen is not there
FN _win_remote
    LDV x9, _ui_win
    LDV w10, wn_mode
    cmp w10, #1
    ccmp x9, #0, #4, ne
    b.ne 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #0                          ; the credits over a server's world give way
    bl _ui_only
    mov w0, #1
    mov w1, #FIN_SERVER
    bl open
    mov w0, #SC_WIN
    bl _ui_show
    ldp x29, x30, [sp], #16
    ret

; open(w0 1 with the poem, 2 without; w1 FIN_*): WinScreen::new
open:
    ENTER
    mov w19, w0
    mov w20, w1
    bl forget
    STV w19, wn_mode
    STV w20, wn_fin
    STV wzr, wn_due
    STV wzr, wn_scroll
    STV xzr, wn_when
    STV wzr, wn_keys
    mov w9, #6                          ; the control keys count from when they are pressed again. The others repeat
    STV w9, wn_skip
    ADR x21, wn_text
    cmp w19, #1
    b.ne 1f
    CSTR x0, "assets/minecraft/texts/end.txt"
    mov x1, x21
    bl poem
1:  CSTR x0, "assets/minecraft/texts/credits.json"
    add x1, x21, #8
    bl credits
    cmp w19, #1
    b.ne 9f
    CSTR x0, "assets/minecraft/texts/postcredits.txt"
    add x1, x21, #16
    bl poem
9:  LEAVE

; forget(): the lines and their text
forget:
    ENTER
    ADR x19, wn_text
    mov w20, #3
1:  ldr x0, [x19]
    str xzr, [x19], #8
    bl _free
    subs w20, w20, #1
    b.ne 1b
    LDV x0, wn_lines
    STV xzr, wn_lines
    STV wzr, wn_n
    STV wzr, wn_cap
    bl _free
    LEAVE

; closed(w1 1 = everything closes): WinScreen.removed, and respawn when it was the player or the end of the text. What
; follows is left to _win_frame: here the screen is still one of the open ones
closed:
    ENTER
    mov w19, w1
    LDV w9, wn_mode
    cbz w9, 9f
    LDV w20, wn_fin
    STV wzr, wn_fin
    STV wzr, wn_mode
    cbnz w19, 1f
    STV wzr, wn_sent
    STV w20, wn_due
1:  bl forget
    bl _se_music                        ; stop_playing_music: only if it is this one
    ldr w9, [x0, #MM_EVENT]
    LDV w10, wn_song
    tbnz w10, #31, 9f
    cmp w9, w10
    b.ne 9f
    mov w9, #-1
    str w9, [x0, #MM_EVENT]
    mov w9, #24100                      ; the longest pause, and each music shortens it to its own longest
    str w9, [x0, #MM_DELAY]
    mov w0, w10
    mov w1, #CAT_MUSIC
    bl _se_stop_sound
9:  LEAVE

; _win_frame(IS*, PL*)
FN _win_frame
    ENTER
    mov x19, x0
    mov x20, x1
    LDV w9, wn_due
    cbz w9, 2f
    cmp w9, #FIN_HOME
    b.ne 1f
    LDV w10, wn_sent
    cbnz w10, 11f
    mov x0, x20
    bl _port_home
    tbnz w0, #31, 12f                   ; not now: asked again the next time, and he stays away until then
    mov w9, #1                          ; the switch comes after this frame's ticks. They pass without him too
    STV w9, wn_sent
    bl _iu_cooldowns_clear              ; he is a new player there: server_travel.rs forget_item_cooldowns
12: LEAVE
11: STV wzr, wn_due
    b 2f
1:  STV wzr, wn_due
    bl _rm_respawn
    LEAVE
2:  LDV w9, wn_mode
    cbz w9, 9f
    ; keyPressed and keyReleased
    mov w21, #0
.macro HELD k, bit
    ldrb w9, [x19, #IS_KEYS + (\k >> 3)]
    ubfx w9, w9, #(\k & 7), #1
    bfi w21, w9, #\bit, #1
.endm
    HELD VK_SPACE, 0
    HELD VK_LCTRL, 1
    HELD VK_RCTRL, 2
    HELD VK_UP, 3
    LDV w9, wn_skip
    and w9, w9, w21                     ; let go of once, it counts
    STV w9, wn_skip
    bic w21, w21, w9
    STV w21, wn_keys
    ; finished(): the last line has rolled past the top
    bl length
    LDV s1, wn_scroll
    fcmp s1, s0
    b.le 9f
    bl _ui_top
    cmp w0, #SC_WIN
    b.eq 3f
    cmp w0, #SC_CREDITS
    b.ne 9f
3:  bl _ui_back
9:  LEAVE

; length() -> s0: the scroll at which it is over. Leaf
length:
    LDV w9, wn_n
    mov w10, #LINE_H
    mul w9, w9, w10
    ADR x10, _gui
    ldr w10, [x10, #GU_H]
    add w9, w9, w10, lsl #1
    add w9, w9, #24
    scvtf s0, w9
    ret

; speed() -> s0 GUI pixels a tick: calculate_scroll_speed. Leaf
speed:
    LDV w9, wn_mode
    LDV w10, wn_keys
    fmov s0, #0.5
    fmov s1, #0.75
    cmp w9, #1
    fcsel s0, s0, s1, eq
    tbz w10, #0, 1f
    ubfx w11, w10, #1, #1
    ubfx w12, w10, #2, #1
    add w11, w11, w12
    ucvtf s1, w11
    fmov s2, #15.0
    fmul s1, s1, s2
    fmov s2, #5.0
    fadd s1, s2, s1
    fmul s0, s0, s1
1:  tbz w10, #3, 2f
    fneg s0, s0
2:  ret

FN _win_music
    LDV w0, wn_mode
    cmp w0, #0
    cset w0, ne
    ret
FN _win_seen
    LDV w0, wn_seen
    ret
; _win_nbt_write(NW*): save.rs player tag. Always there
FN _win_nbt_write
    CSTR x1, "seenCredits"
    LDV w2, wn_seen
    b _nbtw_byte
; _win_reset(): a player nothing is known of. Nothing of another world's poem is left. Leaf
FN _win_reset
    STV wzr, wn_seen
    LDV w9, wn_own                      ; a guest comes in: what the player here waits for is left alone
    cbz w9, 1f
    STV wzr, wn_due
1:  ret
; _win_nbt_read(const NV *player compound): after _win_reset or instead of it
FN _win_nbt_read
    ENTER NV_SIZE
    mov x19, x0
    bl _win_reset
    mov x1, x19
    mov x0, sp
    CSTR x2, "seenCredits"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    bl _nbtr_int                        ; 0 for what is no number
    cmp x0, #0
    cset w0, ne
    STV w0, wn_seen
9:  LEAVE

; ---------------------------------------------------------------- the lines

; room(w0 how many more) -> x0 the next WL, or 0: no memory
room:
    ENTER
    LDV w19, wn_n
    LDV w20, wn_cap
    add w21, w19, w0
    LDV x0, wn_lines
    cmp w21, w20
    b.ls 1f
    add w21, w21, w21, lsr #1           ; half as many again
    add w21, w21, #64
    mov w9, #WL_SIZE
    umull x1, w21, w9
    bl _realloc
    cbz x0, 9f
    STV x0, wn_lines
    STV w21, wn_cap
1:  mov w9, #WL_SIZE
    umaddl x0, w19, w9, x0
9:  LEAVE

; line(x0 text, w1 bytes, w2 color, w3 1 = centred)
line:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w0, #1
    bl room
    cbz x0, 9f
    str x19, [x0, #TL_PTR]
    stp w20, w21, [x0, #TL_LEN]
    mov w9, #-1                         ; the caller's flags
    stp w9, w22, [x0, #TL_FLAGS]
    LDV w9, wn_n
    add w9, w9, #1
    STV w9, wn_n
9:  LEAVE

; empty(w0 how many)
empty:
    ENTER
    mov w19, w0
1:  CSTR x0, ""
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl line
    subs w19, w19, #1
    b.ne 1b
    LEAVE

; load(x0 name, x1 void **where its lines' text goes, w2 how many times the file that needs) -> x0 the file, x1 bytes, or 0
load:
    ENTER 16
    mov x19, x1
    mov w20, w2
    mov x1, sp
    bl _assets_read
    mov x21, x0
    cbz x0, 9f
    ldr x9, [sp]
    mov w10, #256
    umaddl x22, w9, w20, x10
    mov x0, x22
    bl _malloc
    str x0, [x19]
    cbz x0, 8f
    STV x0, wn_put
    add x9, x0, x22
    STV x9, wn_lim
    mov x0, x21
    ldr x1, [sp]
    LEAVE
8:  mov x0, x21
    bl _free
    mov x0, #0
9:  LEAVE

; shown(x0 text, x1 its end) -> w0 1 when there is a character besides section-sign codes. Leaf
shown:
1:  cmp x0, x1
    b.hs 8f
    ldrb w9, [x0]
    cmp w9, #0xc2
    b.ne 7f
    sub x10, x1, x0
    cmp x10, #3
    b.lo 7f
    ldrb w9, [x0, #1]
    cmp w9, #0xa7
    b.ne 7f
    add x0, x0, #3
    b 1b
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

.section __TEXT,__const
hidden: .byte 0xc2, 0xa7, 'f', 0xc2, 0xa7, 'k', 0xc2, 0xa7, 'a', 0xc2, 0xa7, 'b' ; OBFUSCATE_TOKEN
.text
; poem(x0 name of the file, x1 void **memory): add_poem_file
poem:
    ENTER 16
.set P_FILE, 0
    mov w2, #8                          ; a name in place of PLAYERNAME is at most 64 bytes
    bl load
    str x0, [sp, #P_FILE]
    cbz x0, 9f
    mov x19, x0
    add x20, x0, x1                     ; its end
    MOV64 x21, (8124371 ^ 0x5deece66d)  ; LegacyRandom
    ADR x9, _ui
    ldr x22, [x9, #UI_NAME]
    cbnz x22, 1f
    CSTR x22, "Player"
1:  mov x0, x22
    bl _strlen
    mov w9, #64
    cmp x0, x9
    csel x23, x0, x9, lo
    ; a line: up to \n, \r or both
10: LDV x24, wn_put                     ; it begins here
    mov x25, x24
11: cmp x19, x20
    b.hs 3f
    ldrb w9, [x19]
    cmp w9, #'\n'
    b.eq 3f
    cmp w9, #'\r'
    b.eq 3f
    sub x10, x20, x19
    cmp w9, #'P'
    b.ne 12f
    cmp x10, #10
    b.lo 13f
    mov x0, x19
    CSTR x1, "PLAYERNAME"
    mov x2, #10
    bl _memcmp
    cbnz w0, 13f
    add x19, x19, #10
    mov x0, x25
    mov x1, x22
    mov x2, x23
    add x25, x25, x23
    bl _memcpy
    b 11b
12: cmp w9, #0xc2
    b.ne 13f
    cmp x10, #12
    b.lo 13f
    mov x0, x19
    ADR x1, hidden
    mov x2, #12
    bl _memcmp
    cbnz w0, 13f
    ldr w9, [x19]                       ; its first two codes stay, then 3 to 6 characters nobody can read
    ldrh w10, [x19, #4]
    str w9, [x25]
    strh w10, [x25, #4]
    add x25, x25, #6
    add x19, x19, #12
    MOV64 x9, 0x5deece66d
    mul x21, x21, x9
    add x21, x21, #11
    and x21, x21, #0xffffffffffff
    lsr x9, x21, #46                    ; nextInt(4): the upper two of its 31 bits
    add w9, w9, #3
    mov w10, #'X'
2:  strb w10, [x25], #1
    subs w9, w9, #1
    b.ne 2b
    b 11b
13: ldrb w9, [x19], #1
    strb w9, [x25], #1
    b 11b
3:  strb wzr, [x25]
    add x9, x25, #1
    STV x9, wn_put
    mov x0, x24
    mov x1, x25
    bl shown
    cbz w0, 4f                          ; an empty one has no line of text
    sub x26, x25, x24
    add w0, w26, #1
    bl room
    cbz x0, 4f
    mov x27, x0
    mov x3, x0
    mov x0, x24
    mov w1, #WRAP_W
    mov w9, #0xffff
    add w2, w26, #1
    cmp w2, w9
    csel w2, w2, w9, lo
    bl _text_wrap
    mov w28, w0
    cbz w0, 4f
    sub w9, w28, #1                     ; split_lines gives no last line without a character, a space may leave one
    mov w10, #WL_SIZE
    umaddl x9, w9, w10, x27
    ldr x0, [x9, #TL_PTR]
    ldr w1, [x9, #TL_LEN]
    add x1, x0, w1, uxtw
    bl shown
    cmp w0, #0
    csetm w9, eq
    add w28, w28, w9
    LDV w9, wn_n
    add w9, w9, w28
    STV w9, wn_n
    mov w10, w28
31: cbz w10, 4f
    str wzr, [x27, #WL_MID]
    add x27, x27, #WL_SIZE
    sub w10, w10, #1
    b 31b
4:  mov w0, #1
    bl empty
    cmp x19, x20                        ; past what ended it. The end of the file after that is no line
    b.hs 6f
    ldrb w9, [x19], #1
    cmp x19, x20
    b.hs 6f
    cmp w9, #'\r'
    b.ne 10b
    ldrb w9, [x19]
    cmp w9, #'\n'
    b.ne 10b
    add x19, x19, #1
    cmp x19, x20
    b.lo 10b
6:  mov w0, #8
    bl empty
    ldr x0, [sp, #P_FILE]
    bl _free
9:  LEAVE

; walk(WK*, const JV*): over an array; anything else has no elements. Leaf
walk:
    stp xzr, xzr, [x0]
    ldr w9, [x1, #JV_TYPE]
    cmp w9, #'a'
    b.ne 1f
    ldp x9, x10, [x1]
    add x10, x9, x10
    stp x9, x10, [x0]
1:  ret
; next(WK*) -> w0 1 and the next one in WK_JV. The comma behind it becomes the bracket that begins the rest, so that no
; element is read twice for those after it. The text is our own copy
next:
    ENTER
    mov x19, x0
    ldp x0, x1, [x19]
    cbz x0, 8f
    sub x1, x1, x0
    CSTR x2, "0"
    add x3, x19, #WK_JV
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldp x9, x10, [x19, #WK_JV]
    ldr w11, [x19, #WK_JV+JV_TYPE]
    add x9, x9, x10
    cmp w11, #'s'                       ; behind its quote
    cinc x9, x9, eq
    ldr x10, [x19, #WK_END]
1:  cmp x9, x10
    b.hs 2f
    ldrb w11, [x9]
    cmp w11, #','
    b.eq 3f
    cmp w11, #']'
    b.eq 2f
    add x9, x9, #1
    b 1b
3:  mov w11, #'['
    strb w11, [x9]
    str x9, [x19]
    mov w0, #1
    LEAVE
2:  str xzr, [x19]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; said(x0 const JV* or 0, x1 what comes before it, w2 color, w3 1 = centred): add_credits_line. What is no string is empty
said:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    LDV x23, wn_put
    LDV x24, wn_lim
    mov x25, x23
1:  ldrb w9, [x20], #1
    cbz w9, 2f
    strb w9, [x25], #1
    b 1b
2:  strb wzr, [x25]
    cbz x19, 3f
    mov x0, x19
    mov x1, x25
    sub x2, x24, x25
    bl _json_str
    tbnz x0, #63, 3f
    add x25, x25, x0
3:  add x9, x25, #1
    STV x9, wn_put
    mov x0, x23
    sub w1, w25, w23
    mov w2, w21
    mov w3, w22
    bl line
    LEAVE

; member(x0 const JV *object, x1 key, x2 JV *out) -> x0 out; its type is 0 when it is not there
member:
    ENTER
    mov x19, x2
    mov x3, x2
    mov x2, x1
    ldr w9, [x0, #JV_TYPE]
    str wzr, [x19, #JV_TYPE]
    cmp w9, #'o'
    b.ne 9f
    ldp x0, x1, [x0]
    bl _json_find
    cmp w0, #1
    b.eq 9f
    str wzr, [x19, #JV_TYPE]
9:  mov x0, x19
    LEAVE

; credits(x0 name of the file, x1 void **memory): add_credits_file
.set C_FILE, 0
.set C_NAME, 16
.set C_LIST, C_NAME+32
.set C_SECT, C_LIST+32
.set C_DISC, C_SECT+WK_SIZE
.set C_TITLE, C_DISC+WK_SIZE
.set C_PERSON, C_TITLE+WK_SIZE
credits:
    ENTER C_PERSON+WK_SIZE
    mov w2, #5                          ; the shortest name, 3 bytes with its quotes and comma, becomes 12
    bl load
    str x0, [sp, #C_FILE]
    cbz x0, 9f
    mov x19, x0
    mov x20, x1
    bl _json_valid
    cbz w0, 8f
    mov x0, x19
    mov x1, x20
    CSTR x2, ""
    add x3, sp, #C_NAME
    bl _json_find
    cmp w0, #1
    b.ne 8f
    add x0, sp, #C_SECT
    add x1, sp, #C_NAME
    bl walk
1:  add x0, sp, #C_SECT                 ; a section
    bl next
    cbz w0, 8f
    bl rule
    add x0, sp, #C_SECT+WK_JV
    CSTR x1, "section"
    add x2, sp, #C_NAME
    bl member
    CSTR x1, ""
    MOV32 w2, YELLOW
    mov w3, #1
    bl said
    bl rule
    mov w0, #2
    bl empty
    add x0, sp, #C_SECT+WK_JV
    CSTR x1, "disciplines"
    add x2, sp, #C_LIST
    bl member
    mov x1, x0
    add x0, sp, #C_DISC
    bl walk
2:  add x0, sp, #C_DISC                 ; a discipline, which may have no name
    bl next
    cbz w0, 1b
    add x0, sp, #C_DISC+WK_JV
    CSTR x1, "discipline"
    add x2, sp, #C_NAME
    bl member
    ldr w9, [x0, #JV_TYPE]
    cmp w9, #'s'
    b.ne 3f
    ldr x9, [x0, #JV_LEN]
    cbz x9, 3f
    CSTR x1, ""
    MOV32 w2, YELLOW
    mov w3, #1
    bl said
    mov w0, #2
    bl empty
3:  add x0, sp, #C_DISC+WK_JV
    CSTR x1, "titles"
    add x2, sp, #C_LIST
    bl member
    mov x1, x0
    add x0, sp, #C_TITLE
    bl walk
4:  add x0, sp, #C_TITLE                ; a title and who has it
    bl next
    cbz w0, 2b
    add x0, sp, #C_TITLE+WK_JV
    CSTR x1, "title"
    add x2, sp, #C_NAME
    bl member
    CSTR x1, ""
    MOV32 w2, GRAY
    mov w3, #0
    bl said
    add x0, sp, #C_TITLE+WK_JV
    CSTR x1, "names"
    add x2, sp, #C_LIST
    bl member
    mov x1, x0
    add x0, sp, #C_PERSON
    bl walk
5:  add x0, sp, #C_PERSON
    bl next
    cbz w0, 6f
    add x0, sp, #C_PERSON+WK_JV
    CSTR x1, "           "              ; NAME_PREFIX
    MOV32 w2, WHITE
    mov w3, #0
    bl said
    b 5b
6:  mov w0, #2
    bl empty
    b 4b
8:  ldr x0, [sp, #C_FILE]
    bl _free
9:  LEAVE
rule:                                   ; SECTION_HEADING
    CSTR x0, "============"
    mov w1, #12
    MOV32 w2, WHITE
    mov w3, #1
    b line

; ---------------------------------------------------------------- the picture

; square(SR*) -> w0 where a picture is, as cover() of world.metal wants it, or 0: it is not there, or its sides are not
; the same power of two. Leaf, keeps x0's picture in x1
square:
    mov x1, x0
    mov w0, #0
    ldrh w9, [x1, #SR_W]
    ldrh w10, [x1, #SR_H]
    cbz w9, 9f
    sub w11, w9, #1
    cmp w9, w10
    b.ne 9f
    tst w9, w11
    b.ne 9f
    clz w11, w9
    mov w12, #31
    sub w11, w12, w11
    ldrh w12, [x1, #SR_X]
    ldrh w13, [x1, #SR_Y]
    lsr w0, w12, #3
    orr w0, w0, w11, lsl #10
    orr w0, w0, w13, lsl #21
9:  ret

; whole() -> s0-s3 the screen. Leaf
whole:
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    movi d0, #0
    movi d1, #0
    scvtf s2, w10
    scvtf s3, w11
    ret

; draw(): draw_background and draw_contents
draw:
    ENTER 16
    ADR x19, _gui
    ldp w20, w21, [x19, #GU_W]
    LDV w9, wn_mode
    cbz w9, 99f
    cmp w9, #1
    b.ne 2f
    CSTR x0, "environment/end_sky"
    bl _gui_tex
    bl square
    mov w22, w0
    ldrh w23, [x1, #SR_W]
    CSTR x0, "entity/end_portal/end_portal"
    bl _gui_tex
    bl square
    ldrh w9, [x1, #SR_W]
    cbz w23, 1f
    cbz w9, 1f
    ; end_sky: x / 8, log2 << 8, y << 12. 23 bits, which a float holds
    and w9, w22, #0xff
    ubfx w10, w22, #10, #4
    orr w9, w9, w10, lsl #8
    lsr w10, w22, #21
    orr w9, w9, w10, lsl #12
    ucvtf s4, w9
    fmov s6, s4
    ADR x9, _lvl_main
    ldr x9, [x9, #LVL_TIME]
    mov x10, #24000
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    scvtf s5, x9
    fmov s7, s5
    MOV32 w1, HL_COVER|CO_END
    orr w1, w1, w0
    bl whole
    mov w0, #-1
    bl _gui_quad
    b 3f
1:  mov w0, #0                          ; without the pictures
    mov w1, #0
    mov w2, w20
    mov w3, w21
    mov w4, #0xff000000
    bl _gui_fill
    b 3f
2:  bl _gui_push                        ; menu_background: goes up at half the speed of the text
    mov w0, #0
    mov w1, #0
    mov w2, w20
    mov w3, w21
    bl _gui_clip
    LDV s0, wn_scroll
    fmov s1, #0.5
    fmul s0, s0, s1
    mov w9, #32                         ; rem_euclid: both exact, 32 is a power of two and it is never negative
    scvtf s2, w9
    fdiv s1, s0, s2
    frintm s1, s1
    fmul s1, s1, s2
    fsub s1, s1, s0
    movi d0, #0
    bl _gui_move
    CSTR x0, "gui/menu_background"
    bl _gui_tex
    mov w1, #0
    mov w2, #0
    mov w3, w20
    add w4, w21, #32
    mov w5, #32
    mov w6, #32
    mov w7, #-1
    bl _gui_tile
    bl _gui_pop
3:  CSTR x0, "misc/credits_vignette"
    bl _gui_tex
    bl square
    ldrh w9, [x1, #SR_W]
    cbz w9, 4f
    MOV32 w1, HL_COVER|CO_DARKEN
    orr w1, w1, w0
    movi d4, #0
    movi d5, #0
    scvtf s6, w9
    fmov s7, s6
    bl whole
    mov w0, #-1
    bl _gui_quad

4:  ; draw_contents: first how far it has gone since the last frame, in ticks
    ldr x9, [x19, #GU_NOW]
    LDV x10, wn_when
    STV x9, wn_when
    subs x9, x9, x10
    csel x9, x9, xzr, hs
    cmp x10, #0
    csel x9, x9, xzr, ne
    ucvtf d0, x9
    MOV32 w9, 50000000
    ucvtf d1, w9
    fdiv d0, d0, d1
    fcvt s8, d0
    bl speed
    fmul s0, s8, s0
    LDV s8, wn_scroll
    fadd s8, s8, s0
    movi d0, #0
    fmaxnm s8, s8, s0
    STV s8, wn_scroll

    lsr w22, w20, #1
    sub w22, w22, #128                  ; logo_x
    add w23, w21, #50                   ; logo_y
    bl _gui_push
    movi d0, #0
    fneg s1, s8
    bl _gui_move
    CSTR x0, "gui/title/minecraft"      ; the upper 44 of 64 rows
    bl _gui_tex
    ldrh w9, [x0, #SR_W]
    mov w10, #44
    mul w10, w9, w10
    lsr w10, w10, #8
    scvtf s6, w9
    scvtf s7, w10
    scvtf s0, w22
    scvtf s1, w23
    mov w9, #256
    scvtf s2, w9
    mov w9, #44
    scvtf s3, w9
    movi d4, #0
    movi d5, #0
    mov w1, #-1
    bl _gui_region
    CSTR x0, "gui/title/edition"        ; the upper 14 of 16
    bl _gui_tex
    ldrh w9, [x0, #SR_W]
    mov w10, #14
    mul w10, w9, w10
    lsr w10, w10, #7
    scvtf s6, w9
    scvtf s7, w10
    add w9, w22, #64
    scvtf s0, w9
    add w9, w23, #37
    scvtf s1, w9
    mov w9, #128
    scvtf s2, w9
    fmov s3, #14.0
    movi d4, #0
    movi d5, #0
    mov w1, #-1
    bl _gui_region

    LDV w24, wn_n
    LDV x25, wn_lines
    add w26, w23, #100                  ; y before the scroll
    scvtf s9, w21
    cbz w24, 9f
5:  scvtf s0, w26
    fsub s10, s0, s8                    ; y on the screen
    fmov s1, #20.0
    fadd s1, s10, s1
    fcmp s1, #0.0
    b.le 8f
    fcmp s10, s9
    b.pl 9f                             ; and all below it
    mov w27, #0
    cmp w24, #1                         ; the last line stays in the middle
    b.ne 6f
    lsr w9, w21, #1
    sub w9, w9, #6
    scvtf s1, w9
    fsub s11, s10, s1
    fcmp s11, #0.0
    b.pl 6f
    mov w27, #1
    bl _gui_push
    movi d0, #0
    fneg s1, s11
    bl _gui_move
6:  mov w28, w22
    ldr w9, [x25, #WL_MID]
    cbz w9, 7f
    mov x0, x25
    bl _text_line_width                 ; s0: before it is rounded up
    fcvtzs w9, s0
    add w28, w22, #128
    sub w28, w28, w9, lsr #1
7:  ldr w9, [x25, #TL_LEN]
    cbz w9, 71f
    mov x0, x25
    mov w1, w28
    mov w2, w26
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_line
71: cbz w27, 8f
    bl _gui_pop
8:  add x25, x25, #WL_SIZE
    add w26, w26, #LINE_H
    subs w24, w24, #1
    b.ne 5b
9:  bl _gui_pop
99: LEAVE

.ifdef WIN_TEST
; for test/t_credits.s: what is otherwise nobody's business
.globl _wt_fin, _wt_seen, _wt_mode, _wt_due, _wt_lines, _wt_n, _wt_scroll, _wt_speed, _wt_open, _wt_own, _wt_length, _wt_song
.set _wt_fin, wn_fin
.set _wt_seen, wn_seen
.set _wt_mode, wn_mode
.set _wt_due, wn_due
.set _wt_lines, wn_lines
.set _wt_n, wn_n
.set _wt_scroll, wn_scroll
.set _wt_own, wn_own
.set _wt_song, wn_song
.set _wt_speed, speed
.set _wt_open, open
.set _wt_length, length
.endif
