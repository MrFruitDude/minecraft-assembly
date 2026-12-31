; worldui.s: World Options from the pause menu: game modes, commands, difficulty and its lock, game rules, restrictions,
; and opening the world to the local network. Below it the Restrictions screen and the question before the difficulty is locked.
; Horizon: horizon-client/src/game/network/lan_screen.rs, horizon-client/src/lan/mod.rs (valid_port, port_error, desired_port_value)
; screens.s has the stack and the widgets; its rows for SC_WOPT and SC_RESTR name the functions here. Main thread only.
;   _wui_open()                                 fills it in from the world that runs and shows it. Of somebody else's server
;                                               (UF_SERVER) only the difficulty, its lock and the rules, and those for operators
;   _wui_poll()                                 before each frame: what the server changed. Without operator rights all closes
;   _wui_close()                                the screen goes
;   _wui_build, _wui_over, _wui_act(w0 id), _wui_key(w0 key, w1 mods) -> 1 used
;   _wui_ask(w0 OU_*, w1, w2, s0) -> w0         what else screens.s asks, as _oui_ask of opui.s
;   _wre_build, _wre_act, _wre_key              Restrictions
; What serve.s may define (weak here): _srv_port() -> w0 the open port or 0; _srv_settings(w0 guests may use commands, w1 force the
; world's game mode); _srv_world_changed(w0 the world's game mode): the host changed something guests have to know.
; Not here yet: the narrator's words for the switches.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.ifndef SC_WOPT
.error "ui.inc has no SC_WOPT: its patch is not in"
.endif

.set WK_BUTTON, 1                   ; screens.s
.set WK_CTEXT, 3
.set WK_TEXT, 4
.set WK_FIELD, 5
.set WK_HIT, 12
.set WF_OFF, 1
.set WF_LIST, 2
.set WF_IDLE, 8
.set WG_COLOR, 40
.set WG_TIP, 48
.set MOD_SHIFT, 1
.set PM_FLAGS, 12                   ; play.s
.set PM_DIFF, 228
.set PM_DIFFLOCK, 312
.set PMF_HARDCORE, 1
.set VK_RETURN, 36
.set VK_TAB, 48
.set VK_SPACE, 49
.set VK_ESC, 53
.set VK_ENTER, 76
.set VK_LEFT, 123
.set VK_RIGHT, 124
.set VK_DOWN, 125
.set VK_UP, 126
.set GU_W, 32                       ; gui.s
.set GU_H, 36
.set GU_MX, 40
.set GU_MY, 44
.set TL_PTR, 0                      ; text.s
.set TL_LEN, 8
.set TL_SIZE, 24
.set TF_SHADOW, 1
.set TE_BUF, 0
.set TE_LEN, 12
.set TE_FLAGS, 28
.set TE_H, 44
.set TE_HINT, 56
.set TE_SIZE, 64
.set TEF_BOX, 1
.set TEF_FIXED, 2                   ; not editable
.set TEF_BAD, 32                    ; the red of a port that cannot be
.set PP_N, 0                        ; chatlink.s
.set PP_LIST, 8
.set PE_TAG, 0
.set PE_LEN, 8
.set PE_START, 12
.set PE_END, 16
.set PP_SIZE, 8 + 4*24
.ifndef NW_SIZE
.set NW_SIZE, 32
.endif
.set NW_PTR, 0
.set NW_LEN, 8

; the settings, now and when the screen opened: i32 each
.set W_DEF, 0                       ; the world's game mode
.set W_PER, 4                       ; the player's own
.set W_CHEATS, 8
.set W_DIFF, 12
.set W_LOCK, 16
.set W_LAN, 20
.set W_GUEST, 24                    ; guests may use commands
.set W_FORCE, 28                    ; guests get the world's game mode
.set W_PORT, 32                     ; only in what is compared and applied
.set W_SIZE, 36

.set B_DEF, 10
.set B_PER, 11
.set B_CHEATS, 12
.set B_DIFF, 13
.set B_LOCK, 14
.set B_RULES, 15
.set B_RESTR, 16
.set B_LAN, 17
.set B_PORT, 18
.set B_CMD, 19
.set B_FORCE, 20
.set B_APPLY, 21
.set B_CANCEL, 22
.set B_YES, 30
.set B_NO, 31
.set B_CHAT, 40
.set B_DONE, 41

.set TOP, 33                        ; HeaderAndFooterLayout
.set FOOT, 33
.set CONTENT, 218
.set HALF, 154
.set LCAP, 160                      ; a caption
.set PLINES, 16                     ; lines of the question
.set PW, 214                        ; PopupScreen: content, a button, its border
.set PB, 104
.set PBORDER, 18
.set RW, 250                        ; Restrictions: how wide its texts are

.zerofill __DATA,__common,_wui_now,W_SIZE,3     ; for the tests too
.zerofill __DATA,__common,_wui_was,W_SIZE,3
.globl _wui_now, _wui_was, _wui_hard, _wui_fixed
.zerofill __DATA,__common,_wui_hard,4,2         ; 1 = a hardcore world
.zerofill __DATA,__common,_wui_fixed,4,2        ; 1 = the level's difficulty is locked already
.globl _wui_remote, _wui_master
.zerofill __DATA,__common,_wui_remote,4,2       ; 1 = open, over somebody else's server
.zerofill __DATA,__common,_wui_master,4,2       ; and the player is an operator there
.zerofill __DATA,__bss,wo_sdiff,8,3             ; what the server said last: difficulty, lock
.zerofill __DATA,__bss,wo_view,4,2              ; 1 = the question about the lock is asked
.zerofill __DATA,__bss,wo_te,TE_SIZE,4
.zerofill __DATA,__bss,wo_teb,32,3
.zerofill __DATA,__bss,wo_port,4,2              ; the port the box stands for, 0 = it cannot be
.zerofill __DATA,__bss,wo_bad,4,2               ; 0, 1 no port at all, 2 somebody else has it
.zerofill __DATA,__bss,wo_hint,4,2              ; a free port
.zerofill __DATA,__bss,wo_hints,16,3
.zerofill __DATA,__bss,wo_open,4,2              ; the port this screen opened the world on
.zerofill __DATA,__bss,wo_guest,4,2             ; and with which settings
.zerofill __DATA,__bss,wo_force,4,2
.zerofill __DATA,__bss,wo_lab,16*LCAP,3
.zerofill __DATA,__bss,wo_ptip,512,3
.zerofill __DATA,__bss,wo_title,256,3           ; the question
.zerofill __DATA,__bss,wo_ask,1024,3
.zerofill __DATA,__bss,wo_tl,PLINES*TL_SIZE,3
.zerofill __DATA,__bss,wo_pop,32,3              ; i32 lines of the title, lines in all, x, y, w, h, x and y of Yes
.set P_N1, 0
.set P_N, 4
.set P_X, 8
.set P_Y, 12
.set P_W, 16
.set P_H, 20
.set P_BX, 24
.set P_BY, 28
.zerofill __DATA,__bss,wr_text,1024,3           ; Restrictions
.zerofill __DATA,__bss,wr_line,8*256,3

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro TR r, key
    CSTR x0, "\key"
    bl _gui_tr
    mov \r, x0
.endm
; PTRS name, "a", "b", ...: a table of texts
.macro PTR1 text
    .section __TEXT,__cstring,cstring_literals
Lwp\@: .asciz "\text"
    .section __DATA,__const
    .quad Lwp\@
.endm
.macro PTRS name, a, b, c, d
    .section __DATA,__const
    .p2align 3
\name:
    PTR1 "\a"
    PTR1 "\b"
.ifnb \c
    PTR1 "\c"
    PTR1 "\d"
.endif
    .text
.endm
PTRS wo_modes, "selectWorld.gameMode.survival", "selectWorld.gameMode.creative", "selectWorld.gameMode.adventure", "selectWorld.gameMode.spectator"
PTRS wo_diffs, "options.difficulty.peaceful", "options.difficulty.easy", "options.difficulty.normal", "options.difficulty.hard"
PTRS wo_onoff, "options.off", "options.on"

; id, x from the left edge, y in the list (or from the bottom, when it is not in it), width: in the order Tab goes
.section __TEXT,__const
.p2align 2
wo_rows:
    .short B_DEF, 0, 29, 308
    .short B_PER, 0, 53, 308
    .short B_CHEATS, 0, 77, 150
    .short B_DIFF, 158, 77, 130
    .short B_LOCK, 288, 77, 20
    .short B_RULES, 0, 101, 150
    .short B_RESTR, 158, 101, 150
    .short B_LAN, 0, 166, 150
    .short B_PORT, 158, 166, 150
    .short B_CMD, 0, 190, 150
    .short B_FORCE, 158, 190, 150
    .short B_APPLY, 0, -27, 150
    .short B_CANCEL, 158, -27, 150
.set ROWS, 13
wo_far:                             ; over somebody else's server
    .short B_DIFF, 0, 29, 130
    .short B_LOCK, 130, 29, 20
    .short B_RULES, 158, 29, 150
    .short B_RESTR, 0, 53, 150
    .short B_APPLY, 0, -27, 150
    .short B_CANCEL, 158, -27, 150
.set FARROWS, 6
.set FARCONTENT, 81

.text
.p2align 2
; ---------------------------------------------------------------- opening
; rows() -> x0 the rows, w1 how many. Leaf: only x9, x17 besides
rows:
    LDV w9, _wui_remote
    ADR x0, wo_rows
    mov w1, #ROWS
    cbz w9, 1f
    ADR x0, wo_far
    mov w1, #FARROWS
1:  ret

FN _wui_close
    STV wzr, _wui_remote
    ret

; far_told(): server_difficulty: what the server says is where the screen begins, and no change of the player's. Leaf
far_told:
    ADR x9, _play_me
    ldr w10, [x9, #PM_DIFF]
    ldr w11, [x9, #PM_DIFFLOCK]
    ADR x9, wo_sdiff
    stp w10, w11, [x9]
    cmp w10, #0
    csel w10, w10, wzr, gt
    cmp w10, #3
    mov w12, #3
    csel w10, w10, w12, lo
    cmp w11, #0
    cset w11, ne
    STV w11, _wui_fixed
    LDV w12, _wui_hard
    orr w11, w11, w12
    ADR x9, _wui_now
    stp w10, w11, [x9, #W_DIFF]
    ADR x9, _wui_was
    stp w10, w11, [x9, #W_DIFF]
    ret

FN _wui_poll
    LDV w9, _wui_remote
    cbz w9, 1f
    stp x29, x30, [sp, #-16]!
    bl _gm_allowed
    LDV w9, _wui_master
    STV w0, _wui_master
    bic w9, w9, w0
    cbnz w9, 2f
    ADR x9, _play_me
    ldr w10, [x9, #PM_DIFF]
    ldr w11, [x9, #PM_DIFFLOCK]
    ADR x9, wo_sdiff
    ldp w12, w13, [x9]
    cmp w10, w12
    ccmp w11, w13, #0, eq
    b.eq 3f
    bl far_told
    b 3f
2:  mov w0, #SC_PAUSE               ; close_world_options: whatever is open over it goes too
    bl _ui_only
3:  ldp x29, x30, [sp], #16
1:  ret

; far_open(): the options of somebody else's server
far_open:
    ENTER
    ADR x0, _wui_now
    mov x1, #W_SIZE
    bl _bzero
    ADR x0, _wui_was
    mov x1, #W_SIZE
    bl _bzero
    STV wzr, wo_port
    STV wzr, wo_view
    mov w9, #1
    STV w9, _wui_remote
    bl _gm_allowed
    STV w0, _wui_master
    ADR x9, _play_me
    ldr w9, [x9, #PM_FLAGS]
    and w9, w9, #PMF_HARDCORE
    STV w9, _wui_hard
    bl far_told
    mov w0, #SC_WOPT
    bl _ui_show
    LEAVE

FN _wui_open
    ADR x9, _ui
    ldr w9, [x9, #UI_FLAGS]
    tst w9, #UF_SERVER
    b.ne far_open
    ENTER
    STV wzr, _wui_remote
    ADR x19, _wui_now
    ADR x20, _save_ws
    bl _gm_mode
    LDV w9, _gc_defmode
    stp w9, w0, [x19, #W_DEF]
    ldr w9, [x20, #WS_COMMANDS]
    cmp w9, #0
    cset w9, ne
    ADR x10, _lvl_main
    ldr w10, [x10, #LVL_DIFFICULTY]
    and w10, w10, #3
    stp w9, w10, [x19, #W_CHEATS]
    ldr w11, [x20, #WS_HARDCORE]
    cmp w11, #0
    cset w11, ne
    STV w11, _wui_hard
    ldr w9, [x20, #WS_LOCKED]
    cmp w9, #0
    cset w9, ne
    STV w9, _wui_fixed
    orr w9, w9, w11
    str w9, [x19, #W_LOCK]
    LDV w9, _srv_active
    cmp w9, #0
    cset w21, ne
    str w21, [x19, #W_LAN]
    mov w22, #0                     ; the port it is open on
    mov w10, #0
    mov w11, #1
    cbz w21, 2f
    GOT x16, _srv_port
    blr x16
    LDV w9, wo_open
    cmp w0, #0
    csel w22, w9, w0, eq
    LDV w10, wo_guest
    LDV w11, wo_force
2:  stp w10, w11, [x19, #W_GUEST]
    STV wzr, wo_view
    ; the port box: takes 5 digits, and only while the world is to be open
    ADR x0, wo_te
    ADR x1, wo_teb
    mov w2, #5
    mov w3, #0
    mov w4, #0
    mov w5, #150
    mov w6, #20
    mov w7, #TEF_BOX
    bl _textedit_init
    bl free_port
    STV w0, wo_hint
    ADR x9, _wui_was
    str w22, [x9, #W_PORT]
    bl port_reset
    ADR x0, wo_hints
    LDV w1, wo_hint
    bl _rt_itoa
    ADR x0, _wui_was
    bl snapshot
    mov w0, #SC_WOPT
    bl _ui_show
    LEAVE

; port_reset(): updatePortControlsState after the switch: the port the screen opened with when it was open then and is to be now,
; else nothing
port_reset:
    ENTER 16
    strb wzr, [sp]
    ADR x9, _wui_now
    ldr w10, [x9, #W_LAN]
    ADR x11, _wui_was
    ldr w1, [x11, #W_PORT]
    cbz w10, 1f
    cbz w1, 1f
    mov x0, sp
    bl _rt_itoa
1:  ADR x0, wo_te
    mov x1, sp
    bl _textedit_set
    bl port_check
    LEAVE

; port_check(): wo_port and wo_bad of what is in the box. valid_port, port_error
port_check:
    ENTER
    ADR x9, wo_teb
    mov w19, #0
    mov w20, #1
    ldrb w10, [x9]
    cbnz w10, 1f
    LDV w19, wo_hint                ; empty: a free one, that of the hint while it is free
    mov w0, w19
    bl port_free
    cbnz w0, 7f
    bl free_port
    mov w19, w0
    b 7f
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    sub w10, w10, #'0'
    cmp w10, #9
    b.hi 8f
    mov w11, #10
    madd w19, w19, w11, w10
    MOV32 w11, 65535
    cmp w19, w11
    b.hi 8f
    b 1b
2:  cmp w19, #1024
    b.lo 8f
    ADR x9, _wui_was
    ldr w9, [x9, #W_PORT]
    cmp w19, w9                     ; ours already
    b.eq 7f
    mov w0, w19
    mov w20, #2
    bl port_free
    cbz w0, 8f
7:  mov w20, #0
    b 9f
8:  mov w19, #0
9:  STV w19, wo_port
    STV w20, wo_bad
    ADR x9, wo_te
    ldr w10, [x9, #TE_FLAGS]
    and w10, w10, #~TEF_FIXED
    and w10, w10, #~TEF_BAD
    orr w11, w10, #TEF_BAD
    cmp w20, #0
    csel w11, w11, w10, ne
    orr w10, w10, #TEF_FIXED
    ADR x12, _wui_now
    ldr w12, [x12, #W_LAN]
    cmp w12, #0
    csel w10, w11, w10, ne
    str w10, [x9, #TE_FLAGS]
    LEAVE

; free_port() -> w0 HttpUtil.getAvailablePort. port_free(w0 port) -> w0 1 when it can be listened on
free_port:
    stp x29, x30, [sp, #-16]!
    mov w0, #0
    bl port_try
    MOV32 w9, 25564
    cmp w0, #0
    csel w0, w0, w9, gt
    ldp x29, x30, [sp], #16
    ret
port_free:
    stp x29, x30, [sp, #-16]!
    bl port_try
    cmp w0, #0
    cset w0, gt
    ldp x29, x30, [sp], #16
    ret
; port_try(w0 port or 0 for any) -> w0 it, 0 when it cannot be had. The test build asks on 127.0.0.1 only, as it listens
port_try:
    mov w1, w0
.ifdef HARNESS
    mov w0, #2
    b port_bind
.else
    stp x29, x30, [sp, #-32]!
    str w1, [sp, #16]
    mov w0, #30                     ; IPv6 and IPv4 on one socket
    bl port_bind
    cbnz w1, 1f                     ; taken, or it is there
    ldr w1, [sp, #16]
    mov w0, #2
    bl port_bind
1:  ldp x29, x30, [sp], #32
    ret
.endif
; port_bind(w0 family 2 or 30, w1 port) -> w0 the port or 0; w1 0 = this family does not work here
.set PA_ONE, 32
.set PA_LEN, 36
port_bind:
    ENTER 48
    mov w21, w0
    mov w22, w1
    mov w23, #0
    mov w24, #0
    mov w1, #1
    mov w2, #0
    bl _socket
    mov w20, w0
    tbnz w0, #31, 9f
    mov w9, #1
    str w9, [sp, #PA_ONE]
    mov w1, #0xffff
    mov w2, #4                      ; SO_REUSEADDR
    add x3, sp, #PA_ONE
    mov w4, #4
    bl _setsockopt
    cmp w21, #30
    b.ne 1f
    str wzr, [sp, #PA_ONE]
    mov w0, w20
    mov w1, #41                     ; IPV6_V6ONLY
    mov w2, #27
    add x3, sp, #PA_ONE
    mov w4, #4
    bl _setsockopt
    cbnz w0, 8f
1:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    cmp w21, #30
    mov w19, #28
    mov w9, #16
    csel w19, w19, w9, eq
    strb w19, [sp]
    strb w21, [sp, #1]
    rev16 w9, w22
    strh w9, [sp, #2]
.ifdef HARNESS
    MOV32 w9, 0x0100007f
    str w9, [sp, #4]
.endif
    mov w0, w20
    mov x1, sp
    mov w2, w19
    bl _bind
    cbz w0, 3f
    bl ___error
    ldr w9, [x0]
    cmp w9, #48                     ; EADDRINUSE
    ccmp w9, #13, #4, ne            ; EACCES
    cset w24, eq
    b 8f
3:  mov w24, #1
    str w19, [sp, #PA_LEN]
    mov w0, w20
    mov x1, sp
    add x2, sp, #PA_LEN
    bl _getsockname
    cbnz w0, 8f
    ldrh w9, [sp, #2]
    rev16 w23, w9
8:  mov w0, w20
    bl _close
9:  mov w0, w23
    mov w1, w24
    LEAVE

; ---------------------------------------------------------------- what is on, what a button says
; access() -> w0 shown_access: guests have commands. force() -> w0 shown_force. Leaves, they keep x0's neighbours but w9-w11
access:
    ADR x9, _wui_now
    ldr w0, [x9, #W_GUEST]
    ldr w10, [x9, #W_LAN]
    ldr w11, [x9, #W_CHEATS]
    and w0, w0, w10
    and w0, w0, w11
    ret
force:
    mov x12, x30
    bl access
    mov x30, x12
    LDV w10, _wui_hard
    ldr w11, [x9, #W_LAN]
    eor w11, w11, #1
    orr w10, w10, w11               ; hardcore or closed: on
    ldr w11, [x9, #W_FORCE]
    cmp w0, #0                      ; off while they have commands
    csel w11, wzr, w11, ne
    cmp w10, #0
    csinc w0, w11, wzr, eq
    ret
; snapshot(i32 out[9]): the settings as they would be applied. Leaf
snapshot:
    ADR x9, _wui_now
    ldp x10, x11, [x9]
    stp x10, x11, [x0]
    ldr x10, [x9, #16]
    str x10, [x0, #16]
    ldr w12, [x9, #W_LAN]
    ldp w10, w11, [x9, #W_GUEST]
    and w10, w10, w12
    ldr w13, [x9, #W_CHEATS]
    and w10, w10, w13
    stp w10, w11, [x0, #W_GUEST]
    LDV w10, wo_port
    cmp w12, #0
    csel w10, w10, wzr, ne
    str w10, [x0, #W_PORT]
    ret
; changed() -> w0 1 when there is something to apply
changed:
    ENTER 48
    mov x0, sp
    bl snapshot
    ldr w9, [sp, #W_LAN]
    ldr w10, [sp, #W_PORT]
    cbz w9, 1f
    cbz w10, 8f                     ; not with that port
1:  mov x0, sp
    ADR x1, _wui_was
    mov x2, #W_SIZE
    bl _memcmp
    cmp w0, #0
    cset w0, ne
    LEAVE
8:  mov w0, #0
    LEAVE

; _wui_active(w0 id) -> w0 1 when it does something
FN _wui_active
    ADR x9, _wui_now
    ADR x10, _wui_was
    LDV w11, _wui_hard
    eor w11, w11, #1                ; not hardcore
    ldr w12, [x9, #W_CHEATS]
    ldr w13, [x9, #W_LAN]
    cmp w0, #B_APPLY
    b.eq 7f
    LDV w14, _wui_remote
    cbnz w14, 8f
    cmp w0, #B_PER
    b.hi 1f
    and w0, w12, w11
    ret
1:  ldr w14, [x10, #W_CHEATS]
    cmp w0, #B_CHEATS
    b.ne 2f
    orr w0, w11, w14
    ret
2:  cmp w0, #B_LOCK
    b.hi 3f
    LDV w9, _wui_fixed
    bic w0, w11, w9
    ret
3:  cmp w0, #B_RULES
    b.ne 4f
    and w0, w11, w14
    ret
4:  cmp w0, #B_CMD
    b.ne 5f
    and w0, w13, w12
    ret
5:  cmp w0, #B_FORCE
    mov w0, #1
    b.ne 6f
    ldr w9, [x9, #W_GUEST]
    and w9, w9, w12
    bic w0, w13, w9
    and w0, w0, w11
6:  ret
7:  LDV w9, _wui_remote             ; Apply
    cbz w9, changed
    LDV w9, _wui_master
    cbnz w9, changed
    mov w0, #0
    ret
8:  LDV w14, _wui_master            ; of a server
    cmp w0, #B_RULES
    b.eq 81f
    cmp w0, #B_DIFF
    ccmp w0, #B_LOCK, #4, ne
    b.ne 82f
    LDV w9, _wui_fixed
    bic w0, w11, w9
    and w0, w0, w14
    ret
81: mov w0, w14
    ret
82: cmp w0, #B_RESTR
    ccmp w0, #B_CANCEL, #4, ne
    cset w0, eq
    ret

; _wui_tip(w0 id) -> x0 the key of its tooltip, or 0: also why it is grey
.macro TIP key
    CSTR x0, "\key"
    ret
.endm
FN _wui_tip
    LDV w9, _wui_remote
    cbz w9, 1f
    LDV w9, _wui_master
    cmp w0, #B_DIFF
    b.ne 11f
    cbnz w9, 1f                     ; an operator sees the level's reasons
    TIP "options.worldOptions.difficulty.disabled.operator.tooltip"
11: cmp w0, #B_RULES
    b.ne 12f
    cbnz w9, 12f
    TIP "editGamerule.inGame.disabled.tooltip"
12: mov x0, #0
    ret
1:  ADR x9, _wui_now
    LDV w11, _wui_hard
    ldr w12, [x9, #W_CHEATS]
    ldr w13, [x9, #W_LAN]
    cmp w0, #B_PER
    b.hi 3f
    cbz w11, 1f
    TIP "options.worldOptions.game_mode.disabled.tooltip"
1:  cbnz w12, 2f
    TIP "options.worldOptions.game_mode.disabled.operator.tooltip"
2:  cmp w0, #B_DEF
    b.ne 21f
    TIP "options.worldOptions.game_mode.tooltip"
21: TIP "options.worldOptions.personal_game_mode.tooltip"
3:  ADR x10, _wui_was
    ldr w14, [x10, #W_CHEATS]
    cmp w0, #B_CHEATS
    b.ne 4f
    cbz w11, 31f
    cbnz w14, 31f
    TIP "options.worldOptions.allow_commands.disabled.tooltip"
31: TIP "options.worldOptions.allow_commands.tooltip"
4:  cmp w0, #B_DIFF
    b.ne 5f
    LDV w9, _wui_fixed
    cbz w9, 41f
    TIP "options.worldOptions.difficulty.disabled.locked.tooltip"
41: cbz w11, 8f
    TIP "options.worldOptions.difficulty.disabled.hardcore.tooltip"
5:  cmp w0, #B_RULES
    b.ne 6f
    cbz w11, 51f
    TIP "editGamerule.inGame.disabled.hardcore.tooltip"
51: cbnz w14, 8f
    TIP "editGamerule.inGame.disabled.tooltip"
6:  cmp w0, #B_LAN
    b.ne 7f
    cbz w13, 61f
    TIP "menu.multiplayerOptions.network.lan.tooltip"
61: TIP "menu.multiplayerOptions.network.off.tooltip"
7:  cmp w0, #B_CMD
    b.ne 72f
    cbnz w13, 71f
    TIP "options.worldOptions.guest.command_access.disabled.scope.tooltip"
71: cbnz w12, 711f
    TIP "options.worldOptions.guest.command_access.disabled.commands.tooltip"
711:
    TIP "options.worldOptions.guest.command_access.tooltip"
72: cmp w0, #B_FORCE
    b.ne 8f
    cbz w11, 73f
    TIP "options.worldOptions.guest.force_game_mode.off.hardcore.tooltip"
73: cbnz w13, 74f
    TIP "options.worldOptions.guest.force_game_mode.off.scope.tooltip"
74: ldp w10, w11, [x9, #W_GUEST]
    tst w10, w12
    b.eq 75f
    TIP "options.worldOptions.guest.force_game_mode.off.commands.tooltip"
75: cbz w11, 76f
    TIP "options.worldOptions.guest.force_game_mode.on.tooltip"
76: TIP "options.worldOptions.guest.force_game_mode.off.tooltip"
8:  mov x0, #0
    ret

; port_tip() -> cstr of the port box: what it is, or what is wrong with it
port_tip:
    ENTER 16
    LDV w9, wo_bad
    cbnz w9, 1f
    TR x0, "lanServer.port"
    LEAVE
1:  CSTR x0, "lanServer.port.invalid"
    CSTR x1, "lanServer.port.unavailable"
    cmp w9, #1
    csel x0, x0, x1, eq
    bl _gui_tr
    mov x2, x0
    CSTR x9, "1024"
    CSTR x10, "65535"
    stp x9, x10, [sp]
    ADR x0, wo_ptip
    mov x1, #512
    mov x3, sp
    mov w4, #2
    bl _gui_fmt
    ADR x0, wo_ptip
    LEAVE

; caption(w0 id) -> cstr
.macro NAMED id, key
    cmp w19, #\id
    b.ne 1f
    TR x0, "\key"
    LEAVE
1:
.endm
.macro VALUED id, key, table, value
    cmp w19, #\id
    b.ne 1f
    CSTR x20, "\key"
    ADR x21, \table
    ldr w22, [x23, #\value]
    b 8f
1:
.endm
caption:
    ENTER 16
    mov w19, w0
    ADR x23, _wui_now
    NAMED B_LOCK, "narrator.button.difficulty_lock"
    NAMED B_RULES, "editGamerule.inGame.button"
    NAMED B_RESTR, "restrictions_screen.button"
    NAMED B_APPLY, "menu.multiplayerOptions.applyChanges"
    NAMED B_CANCEL, "gui.cancel"
    VALUED B_DEF, "options.worldOptions.game_mode", wo_modes, W_DEF
    VALUED B_PER, "options.worldOptions.personal_game_mode", wo_modes, W_PER
    VALUED B_CHEATS, "selectWorld.allowCommands", wo_onoff, W_CHEATS
    VALUED B_DIFF, "options.difficulty", wo_diffs, W_DIFF
    VALUED B_LAN, "menu.multiplayerOptions.lan", wo_onoff, W_LAN
    ADR x21, wo_onoff
    cmp w19, #B_CMD
    b.ne 2f
    CSTR x20, "options.worldOptions.guest.command_access"
    bl access
    b 3f
2:  CSTR x20, "options.worldOptions.guest.force_game_mode"
    bl force
3:  mov w22, w0
8:  and w22, w22, #3
    ldr x0, [x21, x22, lsl #3]
    bl _gui_tr
    mov x21, x0
    mov x0, x20
    bl _gui_tr
    stp x0, x21, [sp]
    TR x2, "options.generic_value"
    ADR x0, wo_lab
    sub w9, w19, #B_DEF
    mov w10, #LCAP
    umaddl x19, w9, w10, x0
    mov x0, x19
    mov x1, #LCAP
    mov x3, sp
    mov w4, #2
    bl _gui_fmt
    mov x0, x19
    LEAVE

; ---------------------------------------------------------------- the widgets
; heading(x0 cstr with its codes, w1 y in the list): FocusableTextWidget, padded by 4, over both columns
heading:
    ENTER
    mov x19, x0
    mov w20, w1
    bl _text_width
    mov w9, #300
    sub w9, w9, w0
    mov w10, #2
    sdiv w9, w9, w10
    add w3, w9, w26
    sub w3, w3, #HALF-4
    add w4, w20, #4
    mov x2, x19
    mov w0, #WK_TEXT
    mov w1, #-1
    mov w5, #0
    mov w6, #9
    mov w7, #WF_LIST
    bl _ui_wg
    LEAVE
; coded(x0 out, x1 cap, x2 codes, x3 key): codes and the text
coded:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x3
    mov x1, x2
    mov x2, x20
    bl _strlcpy
    mov x0, x21
    bl _gui_tr
    mov x1, x0
    mov x0, x19
    mov x2, x20
    bl _strlcat
    LEAVE
; title(x0 key): centred in the header
title:
    ENTER
    bl _gui_tr
    mov x19, x0
    bl _text_width
    sub w3, w27, w0
    asr w3, w3, #1
    mov x2, x19
    mov w0, #WK_TEXT
    mov w1, #-1
    mov w4, #12
    mov w5, #0
    mov w6, #9
    mov w7, #0
    bl _ui_wg
    LEAVE

.set HEADS, 256                     ; bytes of the two headings
.zerofill __DATA,__bss,wo_heads,2*HEADS,3
FN _wui_build
    ENTER
    ADR x9, _gui
    ldp w27, w28, [x9, #GU_W]
    lsr w26, w27, #1
    mov w0, #TOP
    sub w1, w28, #FOOT
    LDV w9, _wui_remote
    mov w2, #CONTENT
    mov w10, #FARCONTENT
    cmp w9, #0
    csel w2, w2, w10, eq
    add w3, w26, #166
    bl _ui_list
    LDV w25, wo_view
    CSTR x0, "options.worldOptions.title"
    bl title
    ADR x0, wo_heads
    mov x1, #HEADS
    CSTR x2, "\302\247l\302\247n"
    CSTR x3, "options.worldOptions.general.title"
    bl coded
    ADR x0, wo_heads
    mov w1, #8
    bl heading
    LDV w9, _wui_remote
    cbnz w9, 11f
    ADR x0, wo_heads + HEADS
    mov x1, #HEADS
    CSTR x2, "\302\247l\302\247n"
    CSTR x3, "options.worldOptions.multiplayer.title"
    bl coded
    ADR x0, wo_heads + HEADS
    mov w1, #145
    bl heading
    ; the hint: a free port, or what the box is
    TR x0, "lanServer.port"
    ADR x9, _wui_now
    ldr w9, [x9, #W_LAN]
    ADR x10, wo_hints
    cmp w9, #0
    csel x0, x10, x0, ne
    ADR x9, wo_te
    str x0, [x9, #TE_HINT]
    mov w9, #20
    ADR x10, wo_te
    str w9, [x10, #TE_H]
11: bl rows
    mov x19, x0
    mov w20, w1
1:  ldrsh w21, [x19]                ; id
    ldrsh w22, [x19, #4]            ; y
    mov w23, #WF_LIST
    tbz w22, #31, 2f
    add w22, w22, w28
    mov w23, #0
2:  mov w0, w21
    bl _wui_active
    cmp w0, #0
    orr w9, w23, #WF_OFF
    csel w23, w9, w23, eq
    cmp w21, #B_PORT
    b.eq 3f
    mov w0, w21
    bl caption
    mov x2, x0
    cmp w21, #B_LOCK                ; a picture, drawn by _wui_over
    mov w0, #WK_BUTTON
    mov w9, #WK_HIT
    csel w0, w9, w0, eq
    cmp w25, #0                     ; behind the question nothing can be pointed at
    csinv w1, w21, wzr, eq
    b 4f
3:  ADR x2, wo_te
    mov w0, #WK_FIELD
    mov w1, w21
    orr w23, w23, #WF_IDLE
    orr w9, w23, #WF_OFF
    cmp w25, #0
    csel w23, w23, w9, eq
4:  ldrsh w3, [x19, #2]
    add w3, w3, w26
    sub w3, w3, #HALF
    mov w4, w22
    ldrsh w5, [x19, #6]
    mov w6, #20
    mov w7, w23
    bl _ui_wg
    cbnz w25, 6f
    mov x24, x0
    cmp w21, #B_PORT
    b.ne 5f
    bl port_tip
    b 51f
5:  mov w0, w21
    bl _wui_tip
    cbz x0, 6f
    bl _gui_tr
51: str x0, [x24, #WG_TIP]
6:  add x19, x19, #8
    subs w20, w20, #1
    b.ne 1b
    cbz w25, 9f
    ; the question: a sheet over everything, and its two buttons
    bl question
    mov w0, #WK_HIT
    mov w1, #-1
    mov x2, #0
    mov w3, #0
    mov w4, #0
    mov w5, w27
    mov w6, w28
    mov w7, #WF_OFF
    bl _ui_wg
    TR x2, "gui.yes"
    ADR x19, wo_pop
    mov w0, #WK_HIT
    mov w1, #B_YES
    ldp w3, w4, [x19, #P_BX]
    mov w5, #PB
    mov w6, #20
    mov w7, #0
    bl _ui_wg
    TR x2, "gui.no"
    mov w0, #WK_HIT
    mov w1, #B_NO
    ldp w3, w4, [x19, #P_BX]
    add w3, w3, #PB+6
    mov w5, #PB
    mov w6, #20
    mov w7, #0
    bl _ui_wg
9:  LEAVE

; question(): Popup.new for the lock: w27, w28 the screen's size; wo_tl and wo_pop
question:
    ENTER 16
    ADR x0, wo_title
    mov x1, #256
    CSTR x2, "\302\247l"
    CSTR x3, "difficulty.lock.title"
    bl coded
    ADR x9, _wui_now
    ldr w9, [x9, #W_DIFF]
    ADR x10, wo_diffs
    ldr x0, [x10, w9, uxtw #3]
    bl _gui_tr
    str x0, [sp]
    TR x2, "difficulty.lock.question"
    ADR x0, wo_ask
    mov x1, #1024
    mov x3, sp
    mov w4, #1
    bl _gui_fmt
    ADR x19, wo_tl
    ADR x20, wo_pop
    ADR x0, wo_title
    mov w1, #PW
    mov w2, #4
    mov x3, x19
    bl _text_wrap
    mov w21, w0
    str w0, [x20, #P_N1]
    ADR x0, wo_ask
    mov w1, #PW
    mov w2, #PLINES-4
    mov w9, #TL_SIZE
    umaddl x3, w21, w9, x19
    bl _text_wrap
    add w21, w21, w0
    str w21, [x20, #P_N]
    mov w22, #PW                    ; the widest line, or the buttons
    mov w23, #0
1:  cmp w23, w21
    b.hs 2f
    mov w9, #TL_SIZE
    umaddl x0, w23, w9, x19
    bl _text_line_width
    cmp w0, w22
    csel w22, w0, w22, gt
    add w23, w23, #1
    b 1b
2:  add w23, w21, w21, lsl #3
    add w23, w23, #2*12+20
    mov w10, #2
    sub w9, w27, w22
    sdiv w9, w9, w10
    sub w11, w28, w23
    sdiv w11, w11, w10
    stp w9, w11, [x20, #P_X]
    stp w22, w23, [x20, #P_W]
    sub w12, w22, #PW
    add w9, w9, w12, asr #1
    add w11, w11, w23
    sub w11, w11, #20
    stp w9, w11, [x20, #P_BX]
    LEAVE

; ---------------------------------------------------------------- what the widgets do not draw
FN _wui_over
    ENTER
    ADR x9, _gui
    ldp w27, w28, [x9, #GU_W]
    lsr w26, w27, #1
    LDV w25, wo_view
    bl _ui_scrolled
    ; the lock
    LDV w9, _wui_remote
    mov w10, #TOP+77
    mov w11, #TOP+29
    mov w12, #288-HALF
    mov w13, #130-HALF
    cmp w9, #0
    csel w10, w10, w11, eq
    csel w12, w12, w13, eq
    sub w20, w10, w0
    add w19, w26, w12
    bl _gui_push
    mov w0, #0
    mov w1, #TOP
    mov w2, w27
    sub w3, w28, #TOP+FOOT
    bl _gui_clip
    mov w0, #B_LOCK
    bl _wui_active
    mov w21, w0                     ; 0 grey, 1, 2 under the mouse or with the keyboard on it
    cbz w0, 1f
    cbnz w25, 1f
    bl _ui_focused
    cmp w0, #B_LOCK
    b.eq 11f
    ADR x9, _gui
    ldr w9, [x9, #GU_MY]
    sub w9, w9, #TOP
    sub w10, w28, #TOP+FOOT
    cmp w9, w10
    b.hs 1f
    mov w0, w19
    mov w1, w20
    mov w2, #20
    mov w3, #20
    bl _gui_hover
    cbz w0, 1f
11: mov w21, #2
1:  ADR x9, _wui_now
    ldr w9, [x9, #W_LOCK]
    cbz w9, 2f
    CSTR x0, "gui/sprites/widget/locked_button_disabled"
    cbz w21, 3f
    CSTR x0, "gui/sprites/widget/locked_button"
    cmp w21, #1
    b.eq 3f
    CSTR x0, "gui/sprites/widget/locked_button_highlighted"
    b 3f
2:  CSTR x0, "gui/sprites/widget/unlocked_button_disabled"
    cbz w21, 3f
    CSTR x0, "gui/sprites/widget/unlocked_button"
    cmp w21, #1
    b.eq 3f
    CSTR x0, "gui/sprites/widget/unlocked_button_highlighted"
3:  bl _gui_tex
    mov w1, w19
    mov w2, w20
    mov w3, #20
    mov w4, #20
    mov w5, #-1
    bl _gui_sprite
    bl _gui_pop
    cbz w25, 9f
    ; the question
    bl _ui_shade
    ADR x19, wo_pop
    CSTR x0, "gui/sprites/popup/background"
    bl _gui_tex
    ldp w1, w2, [x19, #P_X]
    ldp w3, w4, [x19, #P_W]
    sub w1, w1, #PBORDER
    sub w2, w2, #PBORDER
    add w3, w3, #2*PBORDER
    add w4, w4, #2*PBORDER
    mov w5, #-1
    bl _gui_sprite
    ldp w20, w21, [x19, #P_N1]
    ldr w22, [x19, #P_Y]
    ADR x23, wo_tl
    mov w24, #0                     ; the first line of the paragraph
4:  bl paragraph
    add w22, w0, #12
    mov w24, w20
    cmp w20, w21
    mov w20, w21
    b.ne 4b
    TR x0, "gui.yes"
    mov w1, #B_YES
    ldp w2, w3, [x19, #P_BX]
    bl answer
    TR x0, "gui.no"
    mov w1, #B_NO
    ldp w2, w3, [x19, #P_BX]
    add w2, w2, #PB+6
    bl answer
9:  LEAVE
; paragraph: lines w24 up to w20 of x23 from y w22 on, centred as MultiLineTextWidget does it -> w0 below them
paragraph:
    ENTER 16
    mov w25, #0                     ; its widest
    mov w26, w24
1:  cmp w26, w20
    b.hs 2f
    mov w9, #TL_SIZE
    umaddl x0, w26, w9, x23
    bl _text_line_width
    cmp w0, w25
    csel w25, w0, w25, gt
    add w26, w26, #1
    b 1b
2:  ldr w9, [x19, #P_X]
    ldr w10, [x19, #P_W]
    sub w10, w10, w25
    add w27, w9, w10, asr #1
    add w27, w27, w25, lsr #1       ; its middle
    mov w26, w24
3:  cmp w26, w20
    b.hs 4f
    mov w9, #TL_SIZE
    umaddl x28, w26, w9, x23
    mov x0, x28
    bl _text_line_width
    sub w1, w27, w0, lsr #1
    mov x0, x28
    mov w2, w22
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_line
    add w22, w22, #9
    add w26, w26, #1
    b 3b
4:  mov w0, w22
    LEAVE
; answer(cstr, w1 id, w2 x, w3 y): one of its buttons
answer:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _ui_focused
    cmp w0, w20
    b.eq 1f
    mov w0, w21
    mov w1, w22
    mov w2, #PB
    mov w3, #20
    bl _gui_hover
    cbnz w0, 1f
    mov w5, #1
    b 2f
1:  mov w5, #2
2:  mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, #PB
    mov w4, #20
    bl _gui_button
    LEAVE

; ---------------------------------------------------------------- clicks and keys
; cycle(w0 id, w1 1 or -1) -> w0 1 when that is a switch: the next value
cycle:
    ADR x9, _wui_now
    mov w10, #W_DEF
    cmp w0, #B_DEF
    b.eq 4f
    mov w10, #W_PER
    cmp w0, #B_PER
    b.eq 4f
    mov w10, #W_DIFF
    cmp w0, #B_DIFF
    b.eq 4f
    mov w10, #W_GUEST
    cmp w0, #B_CMD
    b.eq 2f
    mov w10, #W_FORCE
    cmp w0, #B_FORCE
    b.eq 2f
    mov w10, #W_LAN
    cmp w0, #B_LAN
    b.eq 3f
    cmp w0, #B_CHEATS
    b.ne 8f
    ldr w10, [x9, #W_CHEATS]
    eor w10, w10, #1
    str w10, [x9, #W_CHEATS]
    cbnz w10, 7f                    ; without commands both modes are the world's again
    ADR x10, _wui_was
    ldr w10, [x10, #W_DEF]
    stp w10, w10, [x9, #W_DEF]
    b 7f
2:  ldr w11, [x9, x10]
    eor w11, w11, #1
    str w11, [x9, x10]
    b 7f
3:  stp x29, x30, [sp, #-16]!
    ldr w11, [x9, x10]
    eor w11, w11, #1
    str w11, [x9, x10]
    bl port_reset
    ldp x29, x30, [sp], #16
    b 7f
4:  ldr w11, [x9, x10]
    add w11, w11, w1
    and w11, w11, #3
    str w11, [x9, x10]
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

FN _wui_act
    ENTER
    mov w19, w0
    cmp w0, #B_NO
    b.eq 1f
    cmp w0, #B_YES
    b.eq 8f
    LDV w9, wo_view
    cbnz w9, 9f
    mov w1, #1
    bl cycle
    cbnz w0, 9f
    cmp w19, #B_LOCK
    b.ne 2f
    ADR x9, _wui_now
    ldr w10, [x9, #W_LOCK]
    eor w10, w10, #1
    str w10, [x9, #W_LOCK]
    b 9f
1:  STV wzr, wo_view
    mov w0, #-1
    bl _ui_focus
    b 9f
2:  cmp w19, #B_RULES
    b.ne 3f
    LDV w0, _wui_remote
    add w0, w0, #1
    bl _rui_open
    b 9f
3:  cmp w19, #B_RESTR
    b.ne 4f
    mov w0, #SC_RESTR
    bl _ui_show
    b 9f
4:  cmp w19, #B_CANCEL
    b.ne 5f
    bl _ui_back
    b 9f
5:  cmp w19, #B_APPLY
    b.ne 9f
    ADR x9, _wui_now
    ldr w9, [x9, #W_LOCK]
    ADR x10, _wui_was
    ldr w10, [x10, #W_LOCK]
    cmp w9, w10
    b.eq 8f
    mov w9, #1
    STV w9, wo_view
    mov w0, #-1
    bl _ui_focus
    b 9f
8:  STV wzr, wo_view
    bl apply
    bl _ui_back
9:  LEAVE

; click(): the sound of a button
click:
    ADR x9, _ui
    ldr x9, [x9, #UI_ACTION]
    mov w0, #UA_CLICK
    cbz x9, 1f
    br x9
1:  ret

FN _wui_key
    ENTER
    mov w19, w0
    LDV w25, wo_view
    cbnz w25, 5f
    cmp w0, #VK_ESC
    b.ne 1f
    bl _ui_back
    b 8f
1:  bl _ui_focused                  ; rows out of sight can have the keyboard too, and screens.s has no widgets for those
    cmp w19, #VK_TAB
    b.ne 11f
    bl tab
    b 8f
11: cmp w0, #B_PORT
    b.eq 7f                         ; the box has its own use for the others
    mov w20, w0
    bl enters
    cbz w0, 12f
    tbnz w20, #31, 7f
    mov w0, w20
    bl _wui_active
    cbz w0, 8f
    bl click
    mov w0, w20
    bl _wui_act
    b 8f
12: mov w1, w20
    sub w9, w19, #VK_LEFT
    cmp w9, #3
    b.hi 7f
    mov w0, w19
    bl beside
    b 8f
5:  cmp w0, #VK_ESC
    b.ne 51f
    mov w0, #B_NO
    bl _wui_act
    b 8f
51: mov w20, #B_YES
    cmp w0, #VK_LEFT
    b.eq 6f
    cmp w0, #VK_UP
    b.eq 6f
    mov w20, #B_NO
    cmp w0, #VK_RIGHT
    b.eq 6f
    cmp w0, #VK_DOWN
    b.eq 6f
    bl enters
    cbz w0, 7f
    bl _ui_focused                  ; with the keyboard nowhere it is a no
    cmp w0, #B_YES
    mov w9, #B_NO
    csel w20, w0, w9, eq
    bl click
    mov w0, w20
    bl _wui_act
    b 8f
6:  mov w0, w20
    bl _ui_focus
    b 8f
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE
; enters: w0 1 when key w19 presses a button. Leaf
enters:
    cmp w19, #VK_RETURN
    mov w9, #VK_ENTER
    ccmp w19, w9, #4, ne
    mov w9, #VK_SPACE
    ccmp w19, w9, #4, ne
    cset w0, eq
    ret

; tab(w0 the widget with the keyboard or -1): the next that does something, or the port, gets it; with Shift the one before
tab:
    ENTER
    mov w20, w0
    bl _ui_mods
    tst w0, #MOD_SHIFT
    mov w21, #1
    csinv w21, w21, wzr, eq         ; 1, or -1
    bl rows
    mov x19, x0
    mov w24, w1
    mov w22, #-1                    ; the row it is at
    mov w9, #0
1:  add x10, x19, w9, uxtw #3
    ldrsh w10, [x10]
    cmp w10, w20
    csel w22, w9, w22, eq
    add w9, w9, #1
    cmp w9, w24
    b.ne 1b
    tbz w22, #31, 2f
    cmp w21, #0                     ; nowhere: the first, or the last
    csel w22, w22, wzr, gt
2:  mov w23, w24
3:  add w22, w22, w21
    cmp w22, w24
    csel w22, w22, wzr, ne
    sub w9, w24, #1
    tst w22, #0x80000000
    csel w22, w22, w9, eq
    add x9, x19, w22, uxtw #3
    ldrsh w20, [x9]
    cmp w20, #B_PORT
    b.eq 4f
    mov w0, w20
    bl _wui_active
    cbnz w0, 4f
    subs w23, w23, #1
    b.ne 3b
    LEAVE
4:  mov w0, w20
    bl _ui_focus
    LEAVE

; beside(w0 arrow key, w1 the widget with the keyboard or -1): the nearest that does something in that direction gets it.
; Along the arrow a pixel counts once, across it twice
beside:
    ENTER 16
    mov w19, w0
    mov w20, w1
    bl rows
    add x9, x0, w1, uxtw #3
    stp x0, x9, [sp]                ; the rows, their end
    ADR x9, _gui
    ldr w28, [x9, #GU_H]
    bl _ui_scrolled
    mov w27, w0
    ldr x21, [sp]
1:  ldrsh w0, [x21]                 ; where it is, or the first that does something
    tbnz w20, #31, 2f
    cmp w0, w20
    b.eq 3f
    b 21f
2:  bl act_not_port
    cbnz w0, 3f
21: add x21, x21, #8
    ldr x9, [sp, #8]
    cmp x21, x9
    b.lo 1b
    tbnz w20, #31, 9f
    mov w20, #-1                    ; not one of ours
    ldr x21, [sp]
    b 1b
3:  mov x0, x21
    bl middle
    mov w22, w0
    mov w23, w1
    mov w24, #-1                    ; the best
    MOV32 w25, 0x7fffffff
    ldr x26, [sp]
4:  cmp x26, x21
    b.eq 7f
    ldrsh w0, [x26]
    bl act_not_port
    cbz w0, 7f
    mov x0, x26
    bl middle
    sub w9, w0, w22                 ; twice the way across, twice the way down
    sub w10, w1, w23
    cmp w9, #0
    cneg w11, w9, lt
    cmp w10, #0
    cneg w12, w10, lt
    cmp w19, #VK_UP
    csneg w10, w10, w10, ne
    cmp w19, #VK_LEFT
    csneg w9, w9, w9, ne
    cmp w19, #VK_RIGHT
    b.ls 5f
    mov w9, w10                     ; up and down
    mov w13, w11
    mov w11, w12
    mov w12, w13
5:  cmp w9, #8                      ; more than 4 pixels that way
    b.le 7f
    add w11, w11, w12, lsl #1
    cmp w11, w25
    b.hs 7f
    mov w25, w11
    ldrsh w24, [x26]
7:  add x26, x26, #8
    ldr x9, [sp, #8]
    cmp x26, x9
    b.lo 4b
    tbnz w24, #31, 9f
    mov w0, w24
    bl _ui_focus
9:  LEAVE
act_not_port:
    cmp w0, #B_PORT
    b.ne _wui_active_
    mov w0, #0
    ret
_wui_active_:
    b _wui_active
; middle(x0 row): w0, w1 twice the place of its middle on the screen, w27 scrolled, w28 the screen's height. Leaf
middle:
    ldrsh w9, [x0, #2]
    ldrsh w10, [x0, #6]
    ldrsh w1, [x0, #4]
    add w0, w10, w9, lsl #1
    add w9, w1, w28
    sub w11, w27, #TOP
    sub w10, w1, w11
    cmp w1, #0
    csel w1, w9, w10, lt
    lsl w1, w1, #1
    add w1, w1, #20
    ret

; what else is asked
FN _wui_ask
    cmp w0, #OU_CHAR
    b.eq 2f
    cmp w0, #OU_EDITED
    b.ne 1f
    stp x29, x30, [sp, #-16]!
    bl port_check
    ldp x29, x30, [sp], #16
    mov w0, #1
    ret
1:  cmp w0, #OU_WHEEL
    b.eq wheel
    mov w0, #0
    ret
2:  sub w9, w2, #'0'                ; digits only
    cmp w9, #9
    cset w0, hi
    ret
; the wheel turns the switch under the mouse, or the one with the keyboard. s0 lines, up positive -> w0 1 used
wheel:
    ENTER
    fmov s8, s0
    LDV w9, wo_view
    cbnz w9, 8f
    ADR x9, _gui
    ldp w27, w28, [x9, #GU_W]
    lsr w26, w27, #1
    bl _ui_scrolled
    mov w25, w0
    bl rows
    mov x19, x0
    mov w20, w1
1:  ldrsh w0, [x19]
    bl act_not_port
    cbz w0, 3f
    ldrsh w0, [x19, #2]
    add w0, w0, w26
    sub w0, w0, #HALF
    ldrsh w1, [x19, #4]
    ldrsh w2, [x19, #6]
    mov w3, #20
    ADR x9, _gui
    ldr w9, [x9, #GU_MY]
    sub w9, w9, #TOP
    sub w10, w28, #TOP+FOOT
    cmp w9, w10                     ; is the mouse in the list
    cset w10, lo
    add w11, w1, w28
    tbnz w1, #31, 2f
    cbz w10, 3f
    sub w11, w1, w25
    add w11, w11, #TOP
2:  mov w1, w11
    bl _gui_hover
    cbnz w0, 4f
3:  add x19, x19, #8
    subs w20, w20, #1
    b.ne 1b
    bl _ui_focused
    b 5f
4:  ldrsh w0, [x19]
5:  fcmp s8, #0.0
    mov w9, #1
    csinv w1, w9, wzr, le           ; up is back
    bl cycle
    cbz w0, 9f
    bl click
8:  mov w0, #1
9:  LEAVE

; ---------------------------------------------------------------- applying
; optional(name): calls it, whether serve.s has it or not
.macro OPTIONAL name
    GOT x16, \name
    blr x16
.endm
; apply(): Game::apply_world_options, in its order
apply:
    ENTER W_SIZE+12
    mov x19, sp
    mov x0, x19
    bl snapshot
    ADR x20, _wui_was
    ADR x21, _save_ws
    LDV w9, _wui_remote
    cbnz w9, 10f
    ldr w9, [x19, #W_DIFF]
    ldr w10, [x20, #W_DIFF]
    cmp w9, w10
    b.eq 1f
    str w9, [x21, #WS_DIFFICULTY]
    ADR x10, _lvl_main
    str w9, [x10, #LVL_DIFFICULTY]
1:  ldr w9, [x19, #W_LOCK]
    ldr w10, [x20, #W_LOCK]
    bics wzr, w9, w10               ; a lock is never opened again
    b.eq 2f
    mov w9, #1
    str w9, [x21, #WS_LOCKED]
2:  ldr w9, [x19, #W_DEF]
    ldr w10, [x20, #W_DEF]
    cmp w9, w10
    b.eq 3f
    STV w9, _gc_defmode
3:  ldr w0, [x19, #W_PER]
    ldr w10, [x20, #W_PER]
    cmp w0, w10
    b.eq 4f
    bl _sv_set_mode
4:  ldr w9, [x19, #W_CHEATS]
    str w9, [x21, #WS_COMMANDS]
    ; open, close, or on another port
    ldp w22, w23, [x19, #W_LAN]     ; W_LAN, W_GUEST
    ldr w24, [x19, #W_FORCE]
    ldr w25, [x19, #W_PORT]
    ldr w9, [x20, #W_LAN]
    ldr w10, [x20, #W_PORT]
    cmp w22, w9
    ccmp w25, w10, #0, eq           ; closed ones have port 0
    b.eq 7f
    cbz w9, 5f
    bl _srv_close
    STV wzr, wo_open
    cbnz w22, 5f
    CSTR x0, "menu.multiplayerOptions.publish.stopped"
    bl say_key
    b 8f
5:  cbz w22, 8f
    mov w0, w25
    ldr w1, [x19, #W_DEF]
    GOT x16, _world_share
    blr x16
    cmp w0, #0
    b.le 6f
    STV w0, wo_open
    bl say_started
    b 7f
6:  CSTR x0, "commands.publish.failed"
    bl say_key
    LDV x0, _srv_error              ; why, which the game does not say
    cbz x0, 8f
    mov w1, #1
    bl _ui_chat
    b 8f
7:  cbz w22, 8f
    STV w23, wo_guest
    STV w24, wo_force
    mov w0, w23
    mov w1, w24
    OPTIONAL _srv_settings
8:  LDV w9, _srv_active
    cbz w9, 9f
    ldr w0, [x19, #W_DEF]
    OPTIONAL _srv_world_changed
9:  LEAVE
10: bl _gm_allowed                  ; somebody else's server is asked
    cbz w0, 9b
    ldr w0, [x19, #W_DIFF]
    ldr w10, [x20, #W_DIFF]
    cmp w0, w10
    b.eq 11f
    bl _play_difficulty
11: ldr w9, [x19, #W_LOCK]
    ldr w10, [x20, #W_LOCK]
    bics wzr, w9, w10
    b.eq 9b
    bl _play_difficulty_lock
    b 9b

; say_key(x0 key): a line of the game in the chat
say_key:
    stp x29, x30, [sp, #-16]!
    bl _gui_tr
    mov w1, #1
    ldp x29, x30, [sp], #16
    b _ui_chat

; say_started(w0 port): publish_message.rs lan_started: the port in brackets, green, and a click copies it
.set ST_NUM, NW_SIZE+PP_SIZE        ; the port
.set ST_BOX, ST_NUM+16              ; [port]
.set ST_ARG, ST_BOX+64
.set ST_LINE, ST_ARG+16
.set ST_SIZE, (ST_LINE + 512 + 15) & ~15
.macro NWS name, value              ; a text into x19
    CSTR x1, "\name"
.ifnb \value
    CSTR x2, "\value"
.endif
    mov x0, x19
    bl _nbtw_string
.endm
.macro NWB name
    mov x0, x19
    CSTR x1, "\name"
    bl _nbtw_begin
.endm
.macro NWE
    mov x0, x19
    bl _nbtw_end
.endm
.macro NWL name                     ; a list of one compound
    mov x0, x19
    CSTR x1, "\name"
    mov w2, #10
    mov w3, #1
    bl _nbtw_list
.endm
say_started:
    ENTER ST_SIZE
    mov x19, sp
    add x20, sp, #ST_NUM
    mov w1, w0
    mov x0, x20
    bl _rt_itoa
    str x20, [sp, #ST_ARG]
    TR x2, "chat.square_brackets"
    add x0, sp, #ST_BOX
    mov x1, #64
    add x3, sp, #ST_ARG
    mov w4, #1
    bl _gui_fmt
    add x9, sp, #ST_BOX
    str x9, [sp, #ST_ARG]
    TR x2, "menu.multiplayerOptions.publish.started.lan"
    add x0, sp, #ST_LINE
    mov x1, #512
    add x3, sp, #ST_ARG
    mov w4, #1
    bl _gui_fmt
    mov w22, w0
    LDV x21, _ui_link
    cbnz x21, 1f
    add x0, sp, #ST_LINE
    mov w1, #1
    bl _ui_chat
    LEAVE
1:  mov x0, x19
    bl _nbtw_init
    mov w9, #10                     ; as in a packet: no name
    strb w9, [sp, #ST_ARG]
    mov x0, x19
    add x1, sp, #ST_ARG
    mov x2, #1
    bl _nbtw_raw
    NWS "translate", "menu.multiplayerOptions.publish.started.lan"
    NWL "with"
    NWS "translate", "chat.square_brackets"
    NWL "with"
    mov x2, x20
    NWS "text"
    NWE
    NWS "color", "green"
    mov x2, x20
    NWS "insertion"
    NWB "click_event"
    NWS "action", "copy_to_clipboard"
    mov x2, x20
    NWS "value"
    NWE
    NWB "hover_event"
    NWS "action", "show_text"
    NWB "value"
    NWS "translate", "chat.copy.click"
    NWE
    NWE
    NWE
    NWE
    add x3, sp, #NW_SIZE
    ldr x9, [x19, #NW_PTR]
    ldr x10, [x19, #NW_LEN]
    mov w11, #1
    str w11, [x3, #PP_N]
    str x9, [x3, #PP_LIST + PE_TAG]
    stp w10, wzr, [x3, #PP_LIST + PE_LEN]
    str w22, [x3, #PP_LIST + PE_END]
    mov w0, #2                      ; LQ_SAY
    add x1, sp, #ST_LINE
    mov w2, #1
    blr x21
    mov x0, x19
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- Restrictions: what the Chat option leaves the player
FN _wre_build
    ENTER 8*TL_SIZE
    ADR x9, _gui
    ldp w27, w28, [x9, #GU_W]
    lsr w26, w27, #1
    CSTR x0, "restrictions_screen.title"
    bl title
    CSTR x0, "chatVisibility"
    bl _cl_opt_i
    mov w25, w0                     ; 0 shown, 1 commands only, 2 hidden
    mov w24, #0                     ; lines that are there
    mov w23, #0                     ; where the next block begins
    sub w9, w27, #RW+20
    mov w10, #2
    sdiv w9, w9, w10
    add w22, w9, #10                ; the texts' left edge
    cbz w25, 2f
    CSTR x0, "chat_restriction.chat_and_commands_disabled_by_options"
    CSTR x1, "chat_restriction.chat_disabled_by_options"
    cmp w25, #2
    csel x0, x0, x1, eq
    CSTR x1, "\302\247c\302\247l"
    bl lines
    add w23, w23, #8
    mov w19, w23                    ; the button of that
    add w23, w23, #20+10
2:  .irp what, send_messages, send_commands, receive_system_messages, receive_player_messages
    CSTR x0, "restrictions_screen.permission.\what\().allowed"
    CSTR x1, "restrictions_screen.permission.\what\().denied"
.ifc \what, send_messages
    mov w2, #1
.endif
.ifc \what, receive_player_messages
    mov w2, #1
.endif
.ifc \what, send_commands
    mov w2, #2
.endif
.ifc \what, receive_system_messages
    mov w2, #2
.endif
    cmp w25, w2                     ; from which value of the option on it is taken away
    csel x0, x0, x1, lo
    CSTR x1, "\302\247a"
    CSTR x2, "\302\247c"
    csel x1, x1, x2, lo
    bl lines
    .endr
    add w23, w23, #8
    ; 30 under the header when it fits
    sub w9, w28, #TOP+FOOT
    cmp w23, w9
    csel w23, w23, w9, lt
    sub w9, w28, #FOOT
    sub w9, w9, w23
    mov w10, #TOP+30
    cmp w9, w10
    csel w21, w9, w10, lt           ; its top
    ADR x20, wr_line
    mov w9, #0
1:  cmp w9, w24
    b.hs 3f
    str w9, [sp]
    ldr w4, [x20], #8
    add w4, w4, w21
    add w4, w4, #4
    mov x2, x20
    add x20, x20, #248
    add w3, w22, #RW/2
    mov w0, #WK_CTEXT
    mov w1, #-1
    mov w5, #0
    mov w6, #9
    mov w7, #0
    bl _ui_wg
    ldr w9, [sp]
    add w9, w9, #1
    b 1b
3:  cbz w25, 4f
    TR x2, "chat_restriction.chat_disabled_by_options.action"
    mov w0, #WK_BUTTON
    mov w1, #B_CHAT
    add w3, w22, #25
    add w4, w19, w21
    mov w5, #200
    mov w6, #20
    mov w7, #0
    bl _ui_wg
4:  TR x2, "gui.done"
    mov w0, #WK_BUTTON
    mov w1, #B_DONE
    sub w3, w27, #200
    asr w3, w3, #1
    sub w4, w28, #FOOT-6
    mov w5, #200
    mov w6, #20
    mov w7, #0
    bl _ui_wg
    LEAVE
; lines(x0 key, x1 codes): the text wrapped to 242, from w23 on, w24 lines so far, into wr_line {i32 y, pad, text}; in _wre_build's frame
lines:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    mov x3, x0
    mov x2, x1
    ADR x0, wr_text
    mov x1, #1024
    bl coded
    ADR x0, wr_text
    mov w1, #RW-8
    mov w2, #8
    ADR x3, wr_tl
    bl _text_wrap
    mov w20, w0
    ADR x21, wr_tl
1:  cbz w20, 9f
    cmp w24, #8
    b.hs 9f
    ADR x0, wr_line
    ubfiz x9, x24, #8, #8
    add x0, x0, x9
    str w23, [x0], #8
    str x0, [sp, #-16]!
    mov x0, x21
    ldr x1, [sp]
    bl _text_codes                  ; the colour goes on in the next line
    ldr x1, [x21, #TL_PTR]
    ldr w2, [x21, #TL_LEN]
    mov w9, #200
    cmp w2, w9
    csel w2, w2, w9, lo
    strb wzr, [x0, x2]
    bl _memcpy
    add sp, sp, #16
    add x21, x21, #TL_SIZE
    add w23, w23, #9
    add w24, w24, #1
    sub w20, w20, #1
    b 1b
9:  ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.zerofill __DATA,__bss,wr_tl,8*TL_SIZE,3

FN _wre_act
    stp x29, x30, [sp, #-32]!
    str w0, [sp, #16]
    bl _ui_back
    ldr w9, [sp, #16]
    ldp x29, x30, [sp], #32
    cmp w9, #B_CHAT                 ; Chat Settings, which return to World Options
    b.ne 1f
    mov w0, #SC_CHATOPT
    b _ui_show
1:  ret
FN _wre_key
    ENTER
    mov w19, w0
    CSTR x0, "chatVisibility"
    bl _cl_opt_i
    cmp w0, #0
    mov w20, #B_CHAT
    mov w9, #B_DONE
    csel w20, w20, w9, ne           ; the first button
    cmp w19, #VK_UP
    b.eq 1f
    mov w20, #B_DONE
    cmp w19, #VK_DOWN
    b.eq 1f
    bl enters
    cbz w0, 9f
    bl _ui_focused
    tbz w0, #31, 7f
    bl click                        ; with the keyboard nowhere it is Done
    bl _ui_back
    b 8f
1:  mov w0, w20
    bl _ui_focus
8:  mov w0, #1
    LEAVE
7:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- until serve.s has them
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; (the linker takes the first label of a block for a strong one)
.globl _world_share
.weak_definition _world_share
_world_share:                       ; a test without main.s: it does not open
    mov w0, #-1
    ret
.irp f, _srv_port, _srv_settings, _srv_world_changed
.globl \f
.weak_definition \f
\f:
    mov w0, #0
    ret
.endr
