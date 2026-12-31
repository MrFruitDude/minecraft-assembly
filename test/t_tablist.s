; Test of tablist.s with the real score.s: order, limits, when it shows, teams, scores, hearts, the sidebar, and pictures
; in build/t_gui/tab_*.bmp. Players are made up. Sizes were worked out by hand from tab_list.rs, sidebar_draws and the
; widths of the font's letters.
;   TN=tablist tools/t.sh tablist screens gui text assets font json pack item menu recipe options nbt rng model gfx score \
;   netbuf ../test/stub_gui
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "test.inc"
.include "ui.inc"
.include "score.inc"
.set CAP, 16384
.set PI_SIZE, 128
.set MANY, 100
.macro EQ r, val, what
    cmp \r, #\val
    cset x0, eq
    CHECK "\what", \r
.endm
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,people,MANY*PI_SIZE,4
.zerofill __DATA,__bss,npeople,4,2
.zerofill __DATA,__bss,size_w,4,2
.zerofill __DATA,__bss,size_h,4,2
.zerofill __DATA,__bss,fields,64*8,3

.section __DATA,__data
.p2align 3
.macro WHO name, mode, latency, listed, order, shown
    .section __TEXT,__cstring,cstring_literals
Lw\@: .asciz "\name"
Ls\@: .asciz "\shown"
    .section __DATA,__data
    .quad Lw\@, Ls\@
    .long \mode, \latency, \listed, \order
.endm
few:
    WHO zed, 0, 20, 1, 0, ""
    WHO Alice, 1, 200, 1, 0, ""
    WHO Dinnerbone, 0, 400, 1, 0, ""
    WHO _x, 0, -1, 1, 0, ""
    WHO Aspec, 3, 800, 1, 0, ""
    WHO Zeta, 0, 1500, 1, 5, "\302\247bZeta \302\2477of the north"
    WHO Hidden, 0, 10, 0, 9, ""
    WHO bob, 0, 149, 1, 0, ""
    WHO Low, 0, 150, 1, -2, ""
.set NFEW, 9
want:
.irp n, Zeta, _x, Alice, bob, Dinnerbone, zed, Aspec, Low
    .section __TEXT,__cstring,cstring_literals
Lo_\n: .asciz "\n"
    .section __DATA,__data
    .quad Lo_\n
.endr
.set NWANT, 8
.text
.p2align 2

; what play.s would do
FN _play_info_each
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x21, people
    ADR x9, npeople
    ldr w22, [x9]
1:  cbz w22, 9f
    mov x0, x20
    mov x1, x21
    blr x19
    add x21, x21, #PI_SIZE
    sub w22, w22, #1
    b 1b
9:  LEAVE

; some(): the table above
some:
    ENTER
    ADR x19, few
    ADR x20, people
    mov w21, #0
1:  mov w9, #0x9e37
    mul w9, w9, w21
    add x10, x9, x9, lsl #35
    stp x10, x9, [x20, #8]
    add x0, x20, #24
    ldr x1, [x19]
    mov x2, #56
    bl _strlcpy
    ldr x9, [x19, #8]
    ldrb w10, [x9]
    cmp w10, #0
    csel x9, x9, xzr, ne
    str x9, [x20, #104]
    ldp w9, w10, [x19, #16]
    ldp w11, w12, [x19, #24]
    stp w9, w10, [x20, #80]
    stp w11, w12, [x20, #88]
    mov w9, #1
    str w9, [x20, #96]
    add x19, x19, #32
    add x20, x20, #PI_SIZE
    add w21, w21, #1
    cmp w21, #NFEW
    b.lo 1b
    ADR x9, npeople
    str w21, [x9]
    LEAVE
; crowd(w0 how many)
crowd:
    ENTER 16
    mov w22, w0
    ADR x9, npeople
    str w22, [x9]
    ADR x20, people
    mov w21, #0
1:  cmp w21, w22
    b.hs 9f
    MOV32 w9, 0x9e3779b1
    mul w9, w9, w21
    stp x9, xzr, [x20, #8]
    sub w9, w22, w21                ; the last one comes first
    str x9, [sp]
    add x0, x20, #24
    mov x1, #56
    CSTR x2, "player_%03d"
    bl _snprintf
    str xzr, [x20, #104]
    mov w9, #25
    mul w10, w9, w21
    stp wzr, w10, [x20, #80]
    mov w9, #1
    stp w9, wzr, [x20, #88]
    str w9, [x20, #96]
    add x20, x20, #PI_SIZE
    add w21, w21, #1
    b 1b
9:  LEAVE

; draw(w0 held) -> w0 quads
draw:
    ENTER
    mov w19, w0
    ADR x0, verts
    mov w1, #CAP
    ADR x9, size_w
    ldr w2, [x9]
    ADR x9, size_h
    ldr w3, [x9]
    mov w4, #2
    mov w5, #0
    mov w6, #0
    mov x7, #1000
    bl _gui_begin
    mov w0, w19
    CKCALL _tab_draw
    bl _gui_end
    LEAVE
; shot(cstr name)
shot:
    ENTER 32
    mov x19, x0
    mov w0, #1
    bl draw
    mov w1, w0
    mov x0, x19
    bl save
    LEAVE
; save(cstr name, w1 quads)
save:
    ENTER 32
    mov x19, x0
    mov w0, w1
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
    cmp w0, #0
    cset x0, ne
    CHECK "drawn", x19
    bl _gui_upload
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    mov x0, x20
    bl _gfx_frame
    ADR x9, size_w
    ldr w9, [x9]
    str x9, [sp]
    str x19, [sp, #8]
    ADR x0, fields
    mov x1, #256
    CSTR x2, "build/t_gui/tab_%d_%s.bmp"
    bl _snprintf
    ADR x0, fields
    bl _gfx_capture
    LEAVE
; flags(w0)
flags:
    ADR x9, _ui
    str w0, [x9, #UI_FLAGS]
    ret
.macro NONE what
    bl draw
    mov w10, w0
    EQ x10, 0, "\what"
.endm

pictures:
    ENTER
    ADR x9, size_w
    str w0, [x9]
    ADR x9, size_h
    str w1, [x9]
    mov w2, #2
    bl _gfx_resize
    CKCALL _tab_clear
    bl some
    CSTR x0, "offline"
    bl shot
    ADR x1, fields
    mov w9, #1
    str x9, [x1, #25*8]
    mov x0, #0
    CKCALL _tab_login
    CSTR x0, "\302\2476A Made-up Server\n\302\247rwith a second line"
    mov w1, #3
    CKCALL _tab_text
    CSTR x0, "The footer is one long sentence without any meaning that has to be broken into several lines because no window is wide enough for it, not even one that fills the whole of a very large screen"
    mov w1, #4
    CKCALL _tab_text
    CSTR x0, "online"
    bl shot
    mov w0, #MANY
    bl crowd
    CSTR x0, "crowd"
    bl shot
    LEAVE

; ---- scores and teams
FN _vit_attr                        ; score.s's neighbours: nothing here needs them
    movi d0, #0
    ret
FN _save_dat_write
FN _save_dat_read
    mov x0, #0
    ret
.macro TEAM name, color, pre, who
    CSTR x0, "\name"
    bl _sb_add_team
    mov x20, x0
    mov w9, #\color
    str w9, [x20, #TM_COLOR]
    CSTR x0, "\pre"
    bl _sb_literal
    ldr x9, [x20, #TM_PREFIX]
    str x0, [x20, #TM_PREFIX]
    mov x0, x9
    bl _sb_comp_free
    CSTR x0, "\who"
    mov x1, x20
    bl _sb_join
.endm
.macro SCORE who, v                 ; in x19
    CSTR x0, "\who"
    mov x1, x19
    MOV32 w2, \v
    mov w3, #0
    bl _sb_set
.endm
.macro QUADS n, what                ; more than without hearts (w28)
    mov w0, #1
    bl draw
    sub w10, w0, w28
    EQ x10, \n, "\what"
.endm
.macro TICK n
    ADR x9, _ui
    mov w10, #\n
    str w10, [x9, #UI_TICK]
.endm

; ordered(x0 names[], w1 how many)
ordered:
    ENTER
    mov x20, x0
    mov w22, w1
    ADR x9, _tab_n
    ldr w10, [x9]
    cmp w10, w22
    cset x0, eq
    CHECK "how many", x10
    ADR x19, _tab_list
    mov w21, #0
1:  ldr x0, [x19, w21, uxtw #3]
    add x0, x0, #24
    ldr x1, [x20, w21, uxtw #3]
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "order with teams", x21
    add w21, w21, #1
    cmp w21, w22
    b.lo 1b
    LEAVE

scores:
    ENTER
    ADR x9, size_w
    mov w10, #854
    str w10, [x9]
    ADR x9, size_h
    mov w10, #480
    str w10, [x9]
    mov w0, #854
    mov w1, #480
    mov w2, #2
    bl _gfx_resize
    CKCALL _tab_clear
    ADR x1, fields
    mov w9, #1
    str x9, [x1, #25*8]
    mov x0, #0
    CKCALL _tab_login
    bl some
    ; team names go by UTF-16 units, so capitals first; no team before all
    TEAM b_team, 9, "[B] ", zed
    TEAM A, 12, "", bob
    TEAM b_team, 9, "[B] ", Aspec
    mov w0, #1
    bl draw
    ADR x0, teamed
    mov w1, #NWANT
    bl ordered
    ; numbers
    CSTR x0, "kills"
    CSTR x1, "dummy"
    mov x2, #0
    mov w3, #0
    mov w4, #0
    mov x5, #0
    bl _sb_add_objective
    mov x19, x0
    mov w0, #DS_LIST
    mov x1, x19
    bl _sb_display
    mov w0, #1
    bl draw
    mov w28, w0
    SCORE Alice, 7
    SCORE bob, 1234
    SCORE Aspec, 99999
    SCORE Low, -5
    QUADS 2*(1+4+2), "a glyph and its shadow for each digit, and none for a spectator"
    CSTR x0, "numbers"
    bl shot
    ; hearts
    mov w9, #1
    str w9, [x19, #OB_RENDER]
    bl _sb_touch
    mov w0, #1
    bl crowd                        ; one player, player_001, without a score yet
    mov w0, #DS_LIST
    mov x1, #0
    bl _sb_display
    mov w0, #1
    bl draw
    mov w28, w0
    mov w0, #DS_LIST
    mov x1, x19
    bl _sb_display
    mov w0, #0
    bl draw
    TICK 1000
    SCORE player_001, 20
    QUADS 20, "ten hearts in ten containers"
    SCORE player_001, 14
    QUADS 17, "hurt: not blinking at once, 20 ticks before the end"
    TICK 1003
    QUADS 27, "blinks: what it was is still there"
    CSTR x0, "blink"
    bl shot
    TICK 1006
    QUADS 17, "and not"
    TICK 1020
    QUADS 17, "over"
    TICK 1021
    QUADS 17, "forgotten"
    SCORE player_001, 5
    TICK 1021
    QUADS 13, "two and a half"
    mov w0, #0
    bl draw
    SCORE player_001, 26            ; a new list: nothing blinks
    QUADS 26, "beyond ten"
    CSTR x0, "beyond"
    bl shot
    mov w0, #0
    bl draw
    SCORE player_001, 0
    QUADS 0, "no hearts at all, no containers either"
    mov w0, #0
    bl draw
    SCORE player_001, 60
    CSTR x0, "many"
    bl shot
    ; a world of our own shows it only for the objective
    mov w0, #UF_WORLD
    bl flags
    ADR x0, _sb_me
    ldrb w9, [x0]
    cmp w9, #'P'
    cset x0, eq
    CHECK "our own name", x9
    str wzr, [x19, #OB_RENDER]
    bl _sb_touch
    SCORE Player, 42
    CSTR x0, "own"
    bl shot
    ADR x9, _tab_n
    ldr w10, [x9]
    EQ x10, 1, "alone"
    mov w0, #DS_LIST
    mov x1, #0
    bl _sb_display
    mov w0, #1
    NONE "a world of our own without it"
    LEAVE

; side() -> w0 quads: a frame with nothing but the sidebar
side:
    ENTER
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    mov w5, #0
    mov w6, #0
    mov x7, #1000
    bl _gui_begin
    CKCALL _side_draw
    bl _gui_end
    LEAVE
; box(w0 quad, w1 x0, w2 y0, w3 x1, w4 y1): that quad's corners, GUI pixels
box:
    ENTER
    mov w9, #4*HV_SIZE
    ADR x10, verts
    umaddl x19, w0, w9, x10
    lsl w1, w1, #1                  ; at GUI scale 2
    lsl w2, w2, #1
    lsl w3, w3, #1
    lsl w4, w4, #1
    stp w1, w2, [sp, #-16]!
    stp w3, w4, [sp, #8]
    ldp s16, s17, [x19]             ; least and greatest of the four
    fmov s18, s16
    fmov s19, s17
    mov w9, #4
1:  ldp s0, s1, [x19], #HV_SIZE
    fmin s16, s16, s0
    fmin s17, s17, s1
    fmax s18, s18, s0
    fmax s19, s19, s1
    subs w9, w9, #1
    b.ne 1b
    fcvtzs w21, s16
    fcvtzs w22, s17
    fcvtzs w23, s18
    fcvtzs w24, s19
    ldp w9, w10, [sp]
    ldp w11, w12, [sp, #8]
    cmp w21, w9
    ccmp w22, w10, #0, eq
    cset w13, eq
    cmp w23, w11
    ccmp w24, w12, #0, eq
    csel w13, w13, wzr, eq
    add sp, sp, #16
    mov w0, w13
    mov w25, w13
    CHECK "edges", x21
    cbnz w25, 9f
    sub sp, sp, #32
    stp x21, x22, [sp]
    stp x23, x24, [sp, #16]
    CSTR x0, "%ld %ld .. %ld %ld\n"
    bl _printf
9:  LEAVE

sidebar:
    ENTER
    bl side
    mov w10, w0
    EQ x10, 0, "no sidebar"
    CSTR x0, "Kills"
    CSTR x1, "dummy"
    mov x2, #0
    mov w3, #0
    mov w4, #0
    mov x5, #0
    bl _sb_add_objective
    mov x19, x0
    SCORE Alice, 12
    SCORE Hal, 3
    mov w0, #DS_SIDEBAR
    mov x1, x19
    bl _sb_display
    bl side
    mov w10, w0
    EQ x10, 2+5+5+2+3+1, "two boxes and a glyph for each letter"
    ; "Alice" 6+3+2+6+6 = 23, ": " 2+4, "12" 12: 41. 427 - 41 - 3 = 383. Two lines: 120 + 18/3 = 126, 126 - 18 = 108
    mov w0, #0
    mov w1, #381
    mov w2, #98
    mov w3, #426
    mov w4, #107
    bl box
    mov w0, #1
    mov w1, #381
    mov w2, #107
    mov w3, #426
    mov w4, #126
    bl box
    ; in the HUD, with a colored title, teams and fifteen of twenty lines
    CKCALL _side_init
    CSTR x0, "\302\2476\302\247lA longer title"
    bl _sb_literal
    ldr x9, [x19, #OB_TITLE]
    str x0, [x19, #OB_TITLE]
    mov x0, x9
    bl _sb_comp_free
    mov w21, #0
1:  ADR x0, fields
    mov x1, #64
    CSTR x2, "line_%d"
    sub sp, sp, #16
    str x21, [sp]
    bl _snprintf
    add sp, sp, #16
    ADR x0, fields
    mov x1, x19
    mul w2, w21, w21
    mov w3, #0
    bl _sb_set
    add w21, w21, #1
    cmp w21, #18
    b.lo 1b
    SCORE zed, 200
    SCORE bob, 150
    mov w0, #UF_WORLD|UF_SPECTATOR
    bl flags
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    mov w5, #0
    mov w6, #0
    mov x7, #1000
    bl _gui_begin
    bl _ui_hud
    bl _gui_end
    mov w1, w0
    CSTR x0, "sidebar"
    bl save
    LEAVE

.section __DATA,__const
.p2align 3
teamed:
.irp n, Zeta, _x, Alice, Dinnerbone, bob, zed, Aspec, Low
    .quad Lo_\n
.endr
.text
.p2align 2

FN _main
    ENTER 32
    mov w0, #60
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _rt_log
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _sb_init
    bl _gui_open
    bl _text_open
    bl _ui_open
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f800000
    str w9, [x19, #FP_DAY]
    MOV32 w9, 0x3e99999a
    stp w9, w9, [x19, #FP_FOG]
    str w9, [x19, #FP_FOG+8]
    stp w9, w9, [x19, #FP_SKYTOP]
    str w9, [x19, #FP_SKYTOP+8]
    mov w0, #0
    bl _ui_only
    mov w0, #UF_WORLD|UF_SERVER
    bl flags
    mov w0, #854
    mov w1, #480
    bl pictures
    ; 100 players: the first 80 by name, which are the last ones of the table
    ADR x9, _tab_n
    ldr w10, [x9]
    EQ x10, 80, "no more than 80"
    ADR x19, _tab_list
    ADR x20, people
    mov w21, #0
2:  ldr x9, [x19, w21, uxtw #3]
    mov w10, #MANY-1
    sub w10, w10, w21
    mov w11, #PI_SIZE
    umaddl x10, w10, w11, x20
    cmp x9, x10
    cset x0, eq
    CHECK "the first by name", x21
    add w21, w21, #1
    cmp w21, #80
    b.lo 2b
    mov w0, #1281
    mov w1, #722
    bl pictures
    bl some
    mov w0, #1
    bl draw
    ADR x9, _tab_n
    ldr w10, [x9]
    EQ x10, NWANT, "listed ones"
    ADR x19, _tab_list
    ADR x20, want
    mov w21, #0
3:  ldr x0, [x19, w21, uxtw #3]
    add x0, x0, #24
    ldr x1, [x20, w21, uxtw #3]
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "order", x21
    add w21, w21, #1
    cmp w21, #NWANT
    b.lo 3b
    mov w0, #0
    NONE "key up"
    mov w0, #UF_WORLD
    bl flags
    mov w0, #1
    NONE "a world of our own"
    mov w0, #UF_WORLD|UF_SERVER|UF_NOHUD
    bl flags
    mov w0, #1
    NONE "F1"
    mov w0, #UF_WORLD|UF_SERVER
    bl flags
    mov w0, #19
    bl _ui_only
    mov w0, #1
    NONE "a screen is open"
    mov w0, #0
    bl _ui_only
    ADR x9, npeople                 ; nobody at all
    str wzr, [x9]
    mov w0, #1
    bl draw
    bl scores
    bl sidebar
99: CSTR x0, "tablist"
    bl _t_done
    LEAVE
