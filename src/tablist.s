; The player list, shown while its key is held: PlayerTabOverlay; and the scoreboard's sidebar. Main thread only.
;
; Rules, layout and colors: crates/horizon-client-render/src/tab_list.rs and hud_overlays.rs (sidebar_draws) of
; reference/horizon; when they show: crates/horizon-client/src/game/interface/scoreboard/mod.rs draw_tab_list,
; draw_scoreboard. A world of our own has only one player and shows the list only for an objective in it. Teams,
; scores and the sidebar's lines come from score.s. Not there: skins of the players' own (everybody has the default
; skin of their uuid).
.include "macros.inc"
.include "contract.inc"
.include "ui.inc"
.include "score.inc"

; play.s
.set PT_HEADER, 3
.set PI_UUID, 8
.set PI_NAME, 24
.set PI_MODE, 80
.set PI_LATENCY, 84
.set PI_LISTED, 88
.set PI_ORDER, 92
.set PI_HAT, 96
.set PI_DISP, 104
.set LOGIN_ONLINE, 25*8             ; play.rs Login online_mode, as "iB[I]vvvBBBvIvoB?(IP)vvBB" lays it out
.set SPECTATOR, 3                   ; tab_list.rs
.set MOST, 80
; text.s, gui.s
.set LINE_SIZE, 24
.set TF_SHADOW, 1
.set TF_ITALIC, 4
.set GU_W, 32
.set LINES, 64
.set TEXTCAP, 8192

.globl _tab_list, _tab_n
.zerofill __DATA,__common,_tab_list,MOST*8,3    ; PI* in the order shown
.zerofill __DATA,__common,_tab_n,4,2
.zerofill __DATA,__bss,tb_team,MOST*8,3         ; their teams' names, "" for none
.zerofill __DATA,__bss,tb_me,128,3              ; PI of the only player of our own world
.zerofill __DATA,__bss,tb_frame,4,2
; HS: hearts of a player (HealthState), kept while the player is shown in every frame
.set HS_UUID, 0
.set HS_LAST, 16
.set HS_SHOWN, 20
.set HS_AT, 24                      ; ticks: when it changed, and until when it blinks
.set HS_BLINK, 28
.set HS_FRAME, 32
.set HS_SIZE, 40
.zerofill __DATA,__bss,tb_hs,2*MOST*HS_SIZE,4
.zerofill __DATA,__bss,tb_online,4,2            ; the server checks accounts: heads are shown
.zerofill __DATA,__bss,tb_texts,2*TEXTCAP,4     ; header, footer; "" for none
.zerofill __DATA,__bss,tb_lines,2*LINES*LINE_SIZE,4

.section __DATA,__const
.p2align 3
skins:                              ; tab_list.rs default_skin
.irp kind, slim, wide
.irp who, alex, ari, efe, kai, makena, noor, steve, sunny, zuri
    .section __TEXT,__cstring,cstring_literals
Lskin_\kind\()_\who: .asciz "entity/player/\kind/\who"
    .section __DATA,__const
    .quad Lskin_\kind\()_\who
.endr
.endr
hearts:                             ; container, full, half; then blinking; then beyond ten
.irp n, container, full, half, container_blinking, full_blinking, half_blinking, absorbing_full_blinking, absorbing_half_blinking
    .section __TEXT,__cstring,cstring_literals
Lheart_\n: .asciz "gui/sprites/hud/heart/\n"
    .section __DATA,__const
    .quad Lheart_\n
.endr
.text
.p2align 2

; _tab_clear(): forgets the header, the footer and the server
FN _tab_clear
    ADR x9, tb_texts
    strb wzr, [x9]
    mov w10, #TEXTCAP
    strb wzr, [x9, x10]
    ADR x9, tb_online
    str wzr, [x9]
    ret

; _tab_text(cstr or 0, w1 PT_HEADER or PT_FOOTER)
FN _tab_text
    mov x9, x0
    ADR x0, tb_texts
    mov x2, #TEXTCAP
    cmp w1, #PT_HEADER
    b.eq 1f
    add x0, x0, x2
1:  mov x1, x9
    cbz x1, 2f
    b _strlcpy
2:  strb wzr, [x0]
    ret

; _tab_login(ctx, const u64 fields[]): after play.s handled packet 51, PCB_ON[51]
FN _tab_login
    ldr w9, [x1, #LOGIN_ONLINE]
    ADR x10, tb_online
    str w9, [x10]
    ret

; before(PI* a, PI* b, cstr team of a, cstr team of b) -> w0 1 when a is shown before b. PLAYER_COMPARATOR
before:
    ldr w9, [x0, #PI_ORDER]
    ldr w10, [x1, #PI_ORDER]
    neg w9, w9
    neg w10, w10
    cmp w9, w10
    b.ne 8f
    ldr w9, [x0, #PI_MODE]
    ldr w10, [x1, #PI_MODE]
    cmp w9, #SPECTATOR
    cset w9, eq
    cmp w10, #SPECTATOR
    cset w10, eq
    cmp w9, w10
    b.ne 8f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x2
    mov x1, x3
    bl _sb_cmp16
    cbnz w0, 7f
    ldp x0, x1, [sp, #16]
    add x0, x0, #PI_NAME
    add x1, x1, #PI_NAME
    bl _sb_cmpi
7:  cmp w0, #0
    ldp x29, x30, [sp], #32
8:  cset w0, lt
    ret

; collect(ctx, PI*): puts a listed player in its place, if that is among the first 80
collect:
    ldr w9, [x1, #PI_LISTED]
    cbz w9, 9f
    ENTER
    mov x19, x1
    add x0, x1, #PI_NAME
    bl _sb_team_of
    CSTR x26, ""
    cbz x0, 1f
    ldr x26, [x0, #TM_NAME]
1:  ADR x27, tb_team
    ADR x20, _tab_list
    ADR x21, _tab_n
    ldr w22, [x21]
    mov w23, #0
    mov w24, w22
1:  cmp w23, w24
    b.hs 2f
    add w25, w23, w24
    lsr w25, w25, #1
    mov x0, x19
    ldr x1, [x20, w25, uxtw #3]
    mov x2, x26
    ldr x3, [x27, w25, uxtw #3]
    bl before
    cmp w0, #0
    csel w24, w25, w24, ne
    csinc w23, w23, w25, ne
    b 1b
2:  cmp w23, #MOST
    b.hs 8f
    cmp w22, #MOST                  ; full: the last one falls out
    b.hs 3f
    add w9, w22, #1
    str w9, [x21]
    b 4f
3:  mov w22, #MOST-1
4:  cmp w22, w23
    b.ls 5f
    sub w9, w22, #1
    ldr x10, [x20, w9, uxtw #3]
    str x10, [x20, w22, uxtw #3]
    ldr x10, [x27, w9, uxtw #3]
    str x10, [x27, w22, uxtw #3]
    mov w22, w9
    b 4b
5:  str x19, [x20, w23, uxtw #3]
    str x26, [x27, w23, uxtw #3]
8:  LEAVE
9:  ret

; row_text(PI*) -> x0 cstr, w1 text flags, w2 color. getNameForDisplay
row_text:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x0, #PI_MODE]
    str w9, [sp, #16]
    ldr x10, [x0, #PI_DISP]
    cbnz x10, 1f
    add x0, x0, #PI_NAME
    mov x1, #0
    bl _sb_name
    mov x10, x0
1:  mov x0, x10
    ldr w9, [sp, #16]
    mov w1, #TF_SHADOW
    mov w2, #-1
    cmp w9, #SPECTATOR
    b.ne 2f
    bl slanted
    mov w1, #TF_SHADOW|TF_ITALIC
    MOV32 w2, 0x90ffffff
2:  ldp x29, x30, [sp], #32
    ret
; slanted(cstr) -> x0 the same, italic after every color too: a color's code ends the styles, a component's does not. Leaf
slanted:
    ADR x9, tb_slant
    mov x12, #TEXTCAP-8
    add x12, x9, x12
    mov x13, x9
1:  ldrb w10, [x0], #1
    strb w10, [x9], #1
    cbz w10, 9f
    cmp x9, x12
    b.hs 8f
    cmp w10, #0xa7                  ; the section sign is C2 A7
    b.ne 1b
    sub x10, x9, #1                 ; not the first byte
    cmp x10, x13
    b.eq 1b
    ldurb w10, [x9, #-2]
    cmp w10, #0xc2
    b.ne 1b
    ldrb w10, [x0]
    orr w11, w10, #0x20
    cmp w11, #'r'
    b.eq 2f
    sub w14, w10, #'0'
    cmp w14, #10
    b.lo 2f
    sub w14, w11, #'a'
    cmp w14, #6
    b.hs 1b
2:  strb w10, [x9], #1
    add x0, x0, #1
    MOV32 w10, 0x6fa7c2             ; and the code for italic
    strh w10, [x9], #2
    lsr w10, w10, #16
    strb w10, [x9], #1
    b 1b
8:  strb wzr, [x9]
9:  mov x0, x13
    ret
.zerofill __DATA,__bss,tb_slant,TEXTCAP,4

; face(PI*, w1 x, w2 y): PlayerFaceExtractor
face:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    add x0, x19, #PI_NAME
    CSTR x1, "Dinnerbone"
    bl _strcmp
    mov w23, w0
    add x0, x19, #PI_NAME
    CSTR x1, "Grumm"
    bl _strcmp
    cmp w23, #0
    ccmp w0, #0, #4, ne
    cset w23, eq                    ; upside down
    ldr w9, [x19, #PI_HAT]
    cmp w9, #0
    cset w5, ne
    orr w5, w5, w23, lsl #1
    add x0, x19, #PI_UUID
    mov w1, w20
    mov w2, w21
    mov w3, #8
    mov w4, #-1
    bl _tab_face
    LEAVE

; _tab_face(const u64 uuid[2], w1 x, w2 y, w3 size, w4 color, w5 1 with the hat, 2 upside down)
FN _tab_face
    ENTER
    mov w20, w1
    mov w21, w2
    scvtf s8, w3
    mov w25, w4
    mov w26, w5
    ubfx w23, w5, #1, #1
    sub x19, x0, #PI_UUID           ; only its uuid and its place count
    ADR x9, _gui_skinfn             ; skinui.s
    ldr x9, [x9]
    cbz x9, 0f
    ADR x10, tb_me
    cmp x19, x10
    cset w0, eq
    add x1, x19, #PI_UUID
    blr x9
    b 01f
0:  ldp x9, x10, [x19, #PI_UUID]    ; UUID.hashCode, floorMod 18
    eor x9, x9, x10
    lsr x10, x9, #32
    eor w9, w9, w10
    mov w10, #18
    sdiv w11, w9, w10
    msub w9, w11, w10, w9
    add w11, w9, w10
    cmp w9, #0
    csel w9, w11, w9, lt
    mov w10, #15                    ; wide steve: our own player (draw_tab_list)
    ADR x11, tb_me
    cmp x19, x11
    csel w9, w10, w9, eq
    ADR x10, skins
    ldr x0, [x10, w9, uxtw #3]
    bl _gui_tex
01: mov x22, x0
    mov w24, #8
1:  scvtf s0, w20
    scvtf s1, w21
    fmov s2, s8
    fmov s3, s8
    scvtf s4, w24
    fmov s5, #8.0
    fmov s6, #8.0
    fmov s7, #8.0
    cbz w23, 2f
    fmov s5, #16.0
    fmov s7, #-8.0
2:  mov x0, x22
    mov w1, w25
    bl _gui_part
    tbz w26, #0, 9f
    add w24, w24, #32
    cmp w24, #40
    b.eq 1b
9:  LEAVE

; row_color() -> w0 what is behind a name. Options.getBackgroundColor(0x20ffffff)
row_color:
    ENTER
    MOV32 w20, 0x20ffffff
    ADR x9, _ui
    ldr x19, [x9, #UI_OPT]
    cbz x19, 9f
    CSTR x0, "backgroundForChatOnly"
    bl _opt_find
    tbnz w0, #31, 9f
    mov w1, w0
    mov x0, x19
    bl _opt_i
    cbnz x0, 9f
    CSTR x0, "textBackgroundOpacity"
    bl _opt_find
    tbnz w0, #31, 9f
    mov w1, w0
    mov x0, x19
    bl _opt_d
    fcvt s0, d0
    mov w9, #255
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtms w9, s0
    lsl w20, w9, #24
9:  mov w0, w20
    LEAVE

; score(PI*, w1 left, w2 y, w3 room, w4 _sb_list_kind): the player's place in the `list` objective
score:
    cmp w3, #5
    b.le 9f
    ldr w9, [x0, #PI_MODE]
    cmp w9, #SPECTATOR
    b.eq 9f
    ENTER 64
    mov x19, x0
    mov w20, w1
    mov w21, w2
    add w22, w1, w3                 ; right
    mov w23, w4
    add x0, x0, #PI_NAME
    bl _sb_list
    cmp w23, #2
    b.eq 1f
    cbz x0, 8f
    mov x23, x0
    mov w1, #TF_SHADOW
    bl _text_width_f
    fcvtzs w9, s0
    mov x0, x23
    sub w1, w22, w9
    mov w2, w21
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_draw
8:  LEAVE
9:  ret
; hearts: extractTablistHearts
1:  cmp x0, #0
    csel w23, w1, wzr, ne           ; value
    ; HealthState: the player's, or a new one
    ldp x9, x10, [x19, #PI_UUID]
    ADR x11, tb_frame
    ldr w11, [x11]
    ADR x12, tb_hs
    mov w13, #2*MOST
    mov x14, #0                     ; one that nobody uses
2:  ldr w15, [x12, #HS_FRAME]
    sub w15, w11, w15
    cmp w15, #1
    b.hi 3f
    ldp x15, x16, [x12, #HS_UUID]
    cmp x15, x9
    ccmp x16, x10, #0, eq
    b.eq 5f
    b 4f
3:  mov x14, x12
4:  add x12, x12, #HS_SIZE
    subs w13, w13, #1
    b.ne 2b
    cbz x14, 8b                     ; cannot be: at most 80 of this frame and 80 of the last
    mov x12, x14
    stp x9, x10, [x12, #HS_UUID]
    stp w23, w23, [x12, #HS_LAST]
    stp wzr, wzr, [x12, #HS_AT]
5:  str w11, [x12, #HS_FRAME]
    ADR x9, _ui
    ldr w9, [x9, #UI_TICK]
    ldr w10, [x12, #HS_LAST]
    cmp w23, w10
    b.eq 6f
    mov w11, #20
    mov w13, #10
    csel w11, w11, w13, lt
    add w11, w11, w9
    str w23, [x12, #HS_LAST]
    stp w9, w11, [x12, #HS_AT]
6:  ldp w10, w11, [x12, #HS_AT]
    sub w10, w9, w10
    cmp w10, #20
    b.ls 7f
    str w23, [x12, #HS_SHOWN]
7:  ldr w24, [x12, #HS_SHOWN]
    subs w11, w11, w9
    mov w25, #0                     ; blinks
    b.le 71f
    mov w10, #6
    udiv w13, w11, w10
    msub w11, w13, w10, w11
    cmp w11, #3
    cset w25, hs
71: cmp w23, w24
    csel w9, w23, w24, gt
    add w10, w9, #1
    asr w26, w10, #1                ; hearts with something in them
    mov w10, #20
    cmp w9, w10
    csel w9, w9, w10, gt
    lsr w27, w9, #1                 ; all of them
    cmp w26, #0
    b.le 8b
    sub w9, w22, w20
    sub w9, w9, #4
    scvtf s0, w9
    scvtf s1, w27
    fdiv s0, s0, s1
    fmov s1, #9.0
    fminnm s0, s0, s1
    fcvtms w28, s0
    cmp w28, #3
    b.le 20f
    mov w19, w26                    ; the empty ones first
10: cmp w19, w27
    b.ge 11f
    mov w0, #0
    bl 15f
    add w19, w19, #1
    b 10b
11: mov w19, #0
12: cmp w19, w26
    b.ge 8b
    mov w0, #0
    bl 15f
    lsl w9, w19, #1
    add w9, w9, #1
    cbz w25, 13f
    cmp w9, w24
    b.gt 13f
    mov w0, #1
    cinc w0, w0, eq
    bl 15f
13: lsl w9, w19, #1
    add w9, w9, #1
    cmp w9, w23
    b.gt 14f
    mov w0, #1
    cinc w0, w0, eq
    cmp w19, #10
    b.lo 131f
    add w0, w0, #5-3                ; beyond ten: with the blinking offset, 6 and 7
    mov w10, #3
    add w0, w0, w10
    b 132f
131: orr w0, w0, #0x100             ; never the blinking one
132: bl 15f
14: add w19, w19, #1
    b 12b
; sprite w0 of hearts, + 3 while it blinks unless told otherwise, at heart w19
15: str x30, [sp]
    tbnz w0, #8, 16f
    cmp w0, #6
    b.hs 17f
    cbz w25, 17f
    add w0, w0, #3
    b 17f
16: and w0, w0, #0xff
17: ADR x9, hearts
    ldr x0, [x9, w0, uxtw #3]
    bl _gui_tex
    madd w1, w19, w28, w20
    mov w2, w21
    mov w3, #9
    mov w4, #9
    mov w5, #-1
    bl _gui_picture
    ldr x30, [sp]
    ret
20: ; no room for hearts: a number from red to green
    scvtf s0, w23
    fmov s1, #20.0
    fdiv s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    movi d2, #0
    fmaxnm s0, s0, s2
    fsub s1, s1, s0
    mov w9, #255
    scvtf s2, w9
    fmul s1, s1, s2
    fmul s0, s0, s2
    fcvtzs w9, s1
    fcvtzs w10, s0
    orr w9, w9, w10, lsl #8
    orr w24, w9, #0xff000000
    scvtf s0, w23
    fmov s1, #0.5
    fmul s0, s0, s1
    add x0, sp, #8
    bl _num_ftoa
    add x9, sp, #8
    str x9, [sp]
    CSTR x0, "multiplayer.player.list.hp"
    bl _gui_tr
    mov x2, x0
    ADR x0, tb_hp
    mov x1, #256
    mov x3, sp
    mov w4, #1
    bl _gui_fmt
    ADR x25, tb_hp
    mov x0, x25
    bl _text_width
    sub w9, w22, w0
    cmp w9, w20
    b.ge 21f
    add x25, sp, #8
    mov x0, x25
    bl _text_width
21: add w9, w22, w20
    sub w9, w9, w0
    add w9, w9, w9, lsr #31
    asr w1, w9, #1
    mov x0, x25
    mov w2, w21
    mov w3, w24
    mov w4, #TF_SHADOW
    bl _text_draw
    b 8b
.zerofill __DATA,__bss,tb_hp,256,4

; the frame of _tab_draw
.set D_SW, 0
.set D_LINE, 4                      ; widest thing
.set D_NHEAD, 8                     ; lines
.set D_NFOOT, 12
.set D_HEAD, 16                     ; 9 with heads
.set D_COLOR, 20
; 24: block's
.set D_KIND, 32                     ; _sb_list_kind
.set D_NAME, 36                     ; widest name
.set D_SCORE, 40                    ; room for a score

; _tab_draw(w0 1 while the key is held): after _ui_hud, before _ui_draw
FN _tab_draw
    ENTER 48
    ADR x9, tb_frame
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    cbz w0, 8f
    ADR x9, _ui
    ldr w22, [x9, #UI_FLAGS]
    tbz w22, #0, 8f                 ; UF_WORLD
    tbnz w22, #8, 8f                ; UF_NOHUD
    bl _ui_top
    cbnz w0, 8f                     ; only while playing
    ADR x9, _tab_n
    str wzr, [x9]
    bl _sb_list_kind
    str w0, [sp, #D_KIND]
    ADR x9, tb_online
    ldr w9, [x9]
    tbnz w22, #4, 1f                ; UF_SERVER
    cbz w0, 8f
    ubfx w10, w22, #2, #1           ; UF_SPECTATOR
    mov w11, #SPECTATOR
    mul w10, w10, w11
    ADR x19, tb_me
    str w10, [x19, #PI_MODE]
    mov w9, #1
    str w9, [x19, #PI_LISTED]
    str w9, [x19, #PI_HAT]
    add x0, x19, #PI_NAME
    ADR x1, _sb_me
    mov x2, #PI_MODE-PI_NAME
    bl _strlcpy
    mov x0, #0
    mov x1, x19
    bl collect
    mov w9, #1
    b 2f
8:  ADR x9, tb_frame                ; TabList::set_visible: the hearts are forgotten
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    LEAVE
1:  str w9, [sp, #D_HEAD]
    ADR x0, collect
    mov x1, #0
    bl _play_info_each
    ldr w9, [sp, #D_HEAD]
2:  mov w11, #9
    cmp w9, #0
    csel w11, w11, wzr, ne
    str w11, [sp, #D_HEAD]
    bl row_color
    str w0, [sp, #D_COLOR]
    ADR x9, _tab_n
    ldr w20, [x9]
    ADR x19, _tab_list
    mov w25, #0                     ; widest name
    mov w26, #0
    ldr w9, [sp, #D_KIND]
    mov w10, #90
    cmp w9, #2
    csel w27, w10, wzr, eq          ; room for a score
1:  cmp w26, w20
    b.hs 2f
    ldr x0, [x19, w26, uxtw #3]
    bl row_text
    bl _text_width_f
    fcvtzs w9, s0
    cmp w9, w25
    csel w25, w9, w25, gt
    ldr w9, [sp, #D_KIND]
    cmp w9, #1
    b.ne 11f
    ldr x0, [x19, w26, uxtw #3]
    add x0, x0, #PI_NAME
    bl _sb_list
    cbz x0, 11f
    mov w1, #TF_SHADOW
    bl _text_width_f
    fcvtzs w22, s0
    cbz w22, 11f
    CSTR x0, " "
    bl _text_width
    add w22, w22, w0
    cmp w22, w27
    csel w27, w22, w27, gt
11: add w26, w26, #1
    b 1b
2:  mov w21, w20                    ; rows
    mov w22, #1                     ; columns
3:  cmp w21, #20
    b.ls 4f
    add w22, w22, #1
    add w9, w20, w22
    sub w9, w9, #1
    udiv w21, w9, w22
    b 3b
4:  ADR x9, _gui
    ldr w10, [x9, #GU_W]
    str w10, [sp, #D_SW]
    stp w25, w27, [sp, #D_NAME]
    ldr w11, [sp, #D_HEAD]
    sub w9, w10, #50
    sdiv w9, w9, w22
    add w23, w25, w11
    add w23, w23, w27
    add w23, w23, #13               ; the bars
    cmp w23, w9
    csel w23, w9, w23, gt           ; width of a column
    mul w12, w23, w22
    sub w9, w22, #1
    add w9, w9, w9, lsl #2
    add w12, w12, w9
    asr w9, w10, #1
    sub w24, w9, w12, asr #1        ; its left edge
    str w12, [sp, #D_LINE]
    mov w0, #0
    bl split
    str w0, [sp, #D_NHEAD]
    mov w0, #1
    bl split
    str w0, [sp, #D_NFOOT]
    mov w25, #10                    ; y
    ldr w1, [sp, #D_NHEAD]
    cbz w1, 5f
    mov w0, #0
    bl block
    add w25, w25, #1
5:  mov w9, #9
    mul w1, w21, w9
    bl band
    mov w26, #0
6:  cmp w26, w20
    b.hs 7f
    ldr x27, [x19, w26, uxtw #3]
    udiv w9, w26, w21               ; column, row
    msub w10, w9, w21, w26
    add w11, w23, #5
    madd w28, w9, w11, w24
    add w10, w10, w10, lsl #3
    add w22, w25, w10
    mov w0, w28
    mov w1, w22
    mov w2, w23
    mov w3, #8
    ldr w4, [sp, #D_COLOR]
    bl _gui_fill
    ldr w9, [sp, #D_HEAD]
    cbz w9, 61f
    mov x0, x27
    mov w1, w28
    mov w2, w22
    bl face
61: mov x0, x27
    bl row_text
    mov w4, w1
    mov w3, w2
    ldr w9, [sp, #D_HEAD]
    add w1, w28, w9
    mov w2, w22
    bl _text_draw
    mov x0, x27
    ldp w1, w3, [sp, #D_NAME]
    ldr w9, [sp, #D_HEAD]
    add w1, w1, w9
    add w1, w1, w28
    add w1, w1, #1
    mov w2, w22
    ldr w4, [sp, #D_KIND]
    bl score
    ldr w0, [x27, #PI_LATENCY]      ; ping_sprite
    CSTR x9, "gui/sprites/icon/ping_unknown"
    CSTR x10, "gui/sprites/icon/ping_5"
    CSTR x11, "gui/sprites/icon/ping_4"
    CSTR x12, "gui/sprites/icon/ping_3"
    CSTR x13, "gui/sprites/icon/ping_2"
    CSTR x14, "gui/sprites/icon/ping_1"
    cmp w0, #1000
    csel x13, x13, x14, lt
    cmp w0, #600
    csel x12, x12, x13, lt
    cmp w0, #300
    csel x11, x11, x12, lt
    cmp w0, #150
    csel x10, x10, x11, lt
    cmp w0, #0
    csel x0, x9, x10, lt
    bl _gui_tex
    add w1, w28, w23
    sub w1, w1, #11
    mov w2, w22
    mov w3, #10
    mov w4, #8
    mov w5, #-1
    bl _gui_picture
    add w26, w26, #1
    b 6b
7:  ldr w1, [sp, #D_NFOOT]
    cbz w1, 9f
    add w9, w21, w21, lsl #3
    add w25, w25, w9
    add w25, w25, #1
    mov w0, #1
    bl block
9:  LEAVE
; the next three belong to _tab_draw and use its frame and registers: x29 is its own, w25 the y
; split(w0 0 header, 1 footer) -> w0 lines, and the widest line into D_LINE
split:
    stp x29, x30, [sp, #-48]!
    stp x26, x27, [sp, #16]
    str x28, [sp, #32]
    mov w9, #LINES*LINE_SIZE
    ADR x27, tb_lines
    umaddl x27, w0, w9, x27
    mov w9, #TEXTCAP
    ADR x10, tb_texts
    umaddl x0, w0, w9, x10
    mov w28, #0
    ldrb w9, [x0]
    cbz w9, 9f
    ldr w1, [sp, #48+D_SW]
    sub w1, w1, #50
    mov w2, #LINES
    mov x3, x27
    bl _text_wrap
    mov w28, w0
    mov w26, #0
1:  cmp w26, w28
    b.hs 9f
    mov w9, #LINE_SIZE
    umaddl x0, w26, w9, x27
    bl _text_line_width
    ldr w9, [sp, #48+D_LINE]
    cmp w0, w9
    csel w9, w0, w9, gt
    str w9, [sp, #48+D_LINE]
    add w26, w26, #1
    b 1b
9:  mov w0, w28
    ldr x28, [sp, #32]
    ldp x26, x27, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; band(w1 height): the dark strip from one pixel above w25
band:
    ldp w9, w10, [sp, #D_SW]        ; also D_LINE
    asr w9, w9, #1
    asr w10, w10, #1
    sub w0, w9, w10
    sub w0, w0, #1
    add w3, w1, #1
    sub w1, w25, #1
    lsl w2, w10, #1
    add w2, w2, #2
    mov w4, #0x80000000
    b _gui_fill
; block(w0 0 header, 1 footer, w1 lines): moves w25 below it
block:
    str x30, [sp, #24]
    mov w26, w1
    mov w9, #LINES*LINE_SIZE
    ADR x27, tb_lines
    umaddl x27, w0, w9, x27
    add w1, w1, w1, lsl #3
    bl band
1:  mov x0, x27
    bl _text_line_width
    ldr w9, [sp, #D_SW]
    asr w9, w9, #1
    sub w1, w9, w0, asr #1
    mov x0, x27
    mov w2, w25
    mov w3, #-1
    mov w4, #TF_SHADOW
    bl _text_line
    add x27, x27, #LINE_SIZE
    add w25, w25, #9
    subs w26, w26, #1
    b.ne 1b
    ldr x30, [sp, #24]
    ret

; ---------------------------------------------------------------- the sidebar

; _side_init(): once. _ui_hud then draws the sidebar, between the title and the chat
FN _side_init
    ADR x9, _ui_side
    ADR x10, _side_draw
    str x10, [x9]
    ret
; back(s0 default) -> w0 black with that alpha. Options.getBackgroundColor(float)
back:
    ENTER 0
    fmov s8, s0
    ADR x9, _ui
    ldr x19, [x9, #UI_OPT]
    cbz x19, 1f
    CSTR x0, "backgroundForChatOnly"
    bl _opt_find
    tbnz w0, #31, 1f
    mov w1, w0
    mov x0, x19
    bl _opt_i
    cbnz x0, 1f
    CSTR x0, "textBackgroundOpacity"
    bl _opt_find
    tbnz w0, #31, 1f
    mov w1, w0
    mov x0, x19
    bl _opt_d
    fcvt s8, d0
1:  mov w9, #255
    scvtf s1, w9
    fmul s0, s8, s1
    fcvtms w9, s0
    lsl w0, w9, #24
    LEAVE
; _side_draw(): Hud.displayScoreboardSidebar, sidebar_draws
.set SD_LINES, 0
.set SD_WIDTHS, SBL_MAX*SBL_SIZE
FN _side_draw
    ENTER SD_WIDTHS+SBL_MAX*4+12
    mov x0, sp
    bl _sb_sidebar
    cbz x0, 9f
    mov x19, x0                     ; title
    mov w20, w1                     ; lines
    bl _text_width
    mov w21, w0                     ; its width
    mov w22, w0                     ; the widest line
    CSTR x0, ": "
    bl _text_width
    mov w23, w0
    mov w24, #0
1:  cmp w24, w20
    b.hs 2f
    bl line
    ldr x0, [x25, #SBL_SCORE]
    bl _text_width
    add x9, sp, #SD_WIDTHS
    str w0, [x9, w24, uxtw #2]
    cmp w0, #0
    add w9, w0, w23
    csel w26, w9, wzr, gt
    ldr x0, [x25, #SBL_NAME]
    bl _text_width
    add w0, w0, w26
    cmp w0, w22
    csel w22, w0, w22, gt
    add w24, w24, #1
    b 1b
2:  ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]       ; and GU_H
    add w12, w20, w20, lsl #3       ; height of the lines
    mov w13, #3
    udiv w13, w12, w13
    add w23, w13, w11, lsr #1       ; bottom
    sub w26, w10, w22
    sub w26, w26, #3                ; left
    sub w27, w10, #1                ; right
    sub w28, w23, w12               ; first line
    MOV32 w9, 0x3ecccccd            ; 0.4
    fmov s0, w9
    bl back
    mov w4, w0
    sub w0, w26, #2
    sub w1, w28, #10
    sub w2, w27, w0
    mov w3, #9
    bl _gui_fill
    MOV32 w9, 0x3e99999a            ; 0.3
    fmov s0, w9
    bl back
    mov w4, w0
    sub w0, w26, #2
    sub w1, w28, #1
    sub w2, w27, w0
    sub w3, w23, w1
    bl _gui_fill
    mov x0, x19
    add w1, w26, w22, lsr #1
    sub w1, w1, w21, lsr #1
    sub w2, w28, #9
    mov w3, #-1
    mov w4, #0
    bl _text_draw
    mov w24, #0
3:  cmp w24, w20
    b.hs 9f
    bl line
    ldr x0, [x25, #SBL_NAME]
    mov w1, w26
    mov w2, w28
    mov w3, #-1
    mov w4, #0
    bl _text_draw
    ldr x0, [x25, #SBL_SCORE]
    add x9, sp, #SD_WIDTHS
    ldr w9, [x9, w24, uxtw #2]
    sub w1, w27, w9
    mov w2, w28
    mov w3, #-1
    mov w4, #0
    bl _text_draw
    add w28, w28, #9
    add w24, w24, #1
    b 3b
9:  LEAVE
; line() -> x25 SBL* of line w24 of _side_draw. Leaf
line:
    mov w9, #SBL_SIZE
    mov x10, sp
    umaddl x25, w24, w9, x10
    ret
