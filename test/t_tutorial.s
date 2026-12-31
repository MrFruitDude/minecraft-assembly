; Test of the tutorial: src/tutorial.s. The steps and times are those of game/interface/tutorial.rs of reference/horizon, its own
; tests among them, and of Slide in toasts.rs; what a bar shows is worked out by hand. The names in the tags come from the pack.
; Build and run: sh test/tutorial_run.sh
.include "tutorial.s"
.include "test.inc"
.set CAP, 20000
.set GU_DEPTH_, 56                  ; gui.s

.globl _ui_lang                     ; screens.s, for language.s
.zerofill __DATA,__common,_ui_lang,8,3
.globl _ui
.zerofill __DATA,__common,_ui,UI_SIZE,4
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,inv,IV_SIZE,4
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,quads,4,2
.zerofill __DATA,__bss,heard,4*8,3
.zerofill __DATA,__bss,heardn,4,2
.zerofill __DATA,__bss,saves,4,2        ; how often options.txt was written
.zerofill __DATA,__bss,taken,4,2        ; slots of toast.s
.zerofill __DATA,__bss,stat,16,2        ; what the player has once done: type, id, how often
.zerofill __DATA,__bss,ids,64,2         ; states: log, leaves, stone; items: log, planks, stick, leaves
.set I_LOG, 0
.set I_LEAVES, 4
.set I_STONE, 8
.set I_LOGI, 12
.set I_PLANKS, 16
.set I_STICK, 20
.set I_LEAVESI, 24
.set I_LOGB, 28                         ; blocks
.set I_STONEB, 32

.macro IS name, a, b
    mov w9, \a
    MOV32 w10, \b
    cmp w9, w10
    cset x0, eq
    CHECK "\name", x9
.endm
.macro FIS name, a, v                   ; bits
    fmov w9, \a
    ldr w10, 7780f
    b 7781f
    .p2align 2
7780: .float \v
7781:
    cmp w9, w10
    cset x0, eq
    CHECK "\name", x9
.endm
.macro VIS name, var, off, v            ; a word in memory
    ADR x9, \var+\off
    ldr w9, [x9]
    IS "\name", w9, \v
.endm
; a new world at a step, with n ticks gone
.macro AT step, n=0
    mov w0, #\step
    mov w1, #\n
    bl at
.endm
.macro TICKS n, input=0, turned=0, server=0
    mov w0, #\n
    mov w1, #\input
    mov w2, #\turned
    mov w3, #\server
    bl ticks
.endm
.macro HINT name, h, bar=0
    CKCALL hint
    fmov s9, s0
    mov w11, w1
    IS "\name", w0, \h
    IS "\name: bar", w11, \bar
.endm
.macro NOHINT name
    CKCALL hint
    IS "\name", w0, -1
.endm
.macro ID w, i
    ADR x15, ids
    ldr \w, [x15, #\i]
.endm
.macro DIG i, v
    ID w0, \i
    fmov s0, #\v
    CKCALL _tut_dig
.endm
.macro PASS ms
    MOV32 w0, \ms
    bl frame
.endm

.text
.p2align 2
; ---- what is elsewhere
FN _cl_save_options
    LDV w9, saves
    add w9, w9, #1
    STV w9, saves
    mov w0, #0
    ret
FN _stat_get
    ADR x9, stat
    ldp w10, w11, [x9]
    cmp w10, w0
    ccmp w11, w1, #0, eq
    ldr w0, [x9, #8]
    csel w0, w0, wzr, eq
    cset w1, eq
    ret
FN _se_play_ui
    LDV w10, heardn
    ADR x9, heard
    and w11, w10, #7
    str w0, [x9, w11, uxtw #2]
    add w10, w10, #1
    STV w10, heardn
    ret
FN _toast_slots
    LDV w0, taken
    ret

; at(w0 step, w1 ticks): the option says so and a world is entered; nothing done, had or held
at: ENTER
    mov w19, w0
    mov w20, w1
    ADR x0, inv
    mov x1, #IV_SIZE
    bl _bzero
    ADR x9, stat
    str xzr, [x9]
    str xzr, [x9, #8]
    ADR x9, pl
    mov w10, #GM_SURVIVAL
    str w10, [x9, #PL_MODE]
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    LDV w1, tu_opt
    mov w2, w19
    bl _opt_set_i
    CKCALL _tut_reset
    mov w0, w20
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl ticks
    STV wzr, saves
    LEAVE
; ticks(w0 n, w1 PL_INPUT, w2 1 = the mouse turns, w3 server)
ticks:
    ENTER
    mov w19, w0
    mov w20, w2
    mov w21, w3
    ADR x22, pl
    str w1, [x22, #PL_INPUT]
1:  cbz w19, 2f
    sub w19, w19, #1
    movi d0, #0
    fmov d1, #-1.0
    cbz w20, 11f
    CKCALL _tut_turn
11: mov x0, x22
    mov w1, w21
    CKCALL _tut_tick
    b 1b
2:  LEAVE
; step() -> w0 as kept in the options, when it is also the one that counts; else -1
step:
    ENTER
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    LDV w1, tu_opt
    bl _opt_i
    LDV w9, tu
    cmp w0, w9
    csinv w0, w0, wzr, eq
    LEAVE
.macro STEP name, s, n                  ; and options.txt was written n times since AT
    bl step
    IS "\name", w0, \s
    VIS "\name: written", saves, 0, \n
.endm
; give(w0 slot, w1 number in ids)
give:
    ENTER
    ADR x9, ids
    ldr w1, [x9, w1, uxtw]
    ADR x9, inv
    ubfiz x0, x0, #5, #32
    add x0, x9, x0
    mov w2, #1
    stp w1, w2, [x0]
    LEAVE
; frame(w0 ms since the last)
frame:
    ENTER
    LDV x7, now
    MOV32 w9, 1000000
    umaddl x7, w0, w9, x7
    STV x7, now
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    mov w5, #0
    mov w6, #0
    bl _gui_begin
    CKCALL _tut_draw
    GOT x9, _gui
    ldr w9, [x9, #GU_DEPTH_]
    cmp w9, #0
    cset x0, eq
    CHECK "pushes and pops", x9
    bl _gui_end
    STV w0, quads
    LEAVE
shot:                                   ; x0 path
    ENTER
    mov x19, x0
    mov w0, #0
    bl frame
    ADR x20, fpar
    LDV w9, quads
    str w9, [x20, #FP_HUDQUADS]
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    mov x0, x20
    bl _gfx_frame
    mov x0, x19
    bl _gfx_capture
    LEAVE

steps:
    ENTER
    ; ---- move and look around
    AT TS_MOVE, 99
    NOHINT "nothing for 99 ticks"
    TICKS 1
    HINT "then: move", TH_MOVE, 1
    FIS "not at all so far", s9, 0.0
    TICKS 10, IN_FWD
    HINT "still", TH_MOVE, 1
    FIS "10 of 40", s9, 0.25
    TICKS 30, IN_JUMP
    HINT "40 are not enough", TH_MOVE, 1
    FIS "though the bar is full", s9, 1.0
    TICKS 5, IN_SNEAK
    HINT "sneaking is none", TH_MOVE, 1
    TICKS 1, IN_LEFT
    NOHINT "41 are"
    TICKS 19
    NOHINT "19 ticks of rest"
    TICKS 1
    HINT "then: look", TH_LOOK, 1
    FIS "nowhere yet", s9, 0.0
    TICKS 40, 0, 1
    HINT "look on", TH_LOOK, 1
    FIS "40 of 40", s9, 1.0
    STEP "still the first step", TS_MOVE, 0
    TICKS 1, 0, 1
    STEP "a tree", TS_FIND, 1
    ; early: nothing is shown before 100
    AT TS_MOVE
    TICKS 41, IN_BACK
    TICKS 58
    NOHINT "looking has to wait too"
    TICKS 1
    HINT "till 100", TH_LOOK, 1
    ; looking first
    AT TS_MOVE
    TICKS 41, 0, 1
    STEP "looked around first", TS_MOVE, 0
    TICKS 41, IN_RIGHT
    STEP "and then moved", TS_FIND, 1
    ; the smallest turn: 0.01, which does not count itself
    AT TS_MOVE, 1
    MOV64 x9, 0x3f847ae147ae147b
    fmov d0, x9
    fneg d1, d0
    CKCALL _tut_turn
    VIS "0.01 is no turn", tu, TU_TURNED, 0
    MOV64 x9, 0x3f847ae147ae147c
    fmov d0, x9
    fneg d0, d0
    movi d1, #0
    CKCALL _tut_turn
    VIS "a little more is", tu, TU_TURNED, 1
    ; creative
    AT TS_MOVE
    ADR x9, pl
    mov w10, #GM_CREATIVE
    str w10, [x9, #PL_MODE]
    TICKS 41, IN_FWD, 1
    STEP "in creative that is all", TS_NONE, 1
    NOHINT "over"

    ; ---- find a tree
    AT TS_FIND, 5999
    NOHINT "not for 5999 ticks"
    TICKS 1
    HINT "then: a tree", TH_FIND
    ID w0, I_STONE
    CKCALL _tut_look
    STEP "stone is none", TS_FIND, 0
    ID w0, I_LEAVES
    CKCALL _tut_look
    STEP "leaves are", TS_PUNCH, 1
    NOHINT "from the start"
    AT TS_FIND, 5
    ADR x0, pl
    mov w1, #0
    CKCALL _tut_tick
    IS "asks what is in front", w0, 1
    mov w0, #40                         ; the other hand
    mov w1, #I_LEAVESI
    bl give
    ADR x0, pl
    mov w1, #0
    CKCALL _tut_tick
    IS "no more", w0, 0
    STEP "leaves in the other hand", TS_CRAFT, 1
    AT TS_FIND
    ADR x9, stat
    mov w10, #SBT_MINED
    ID w11, I_LOGB
    stp w10, w11, [x9]
    mov w10, #1
    str w10, [x9, #8]
    TICKS 1
    STEP "a log was mined once", TS_CRAFT, 1
    AT TS_FIND
    ADR x9, stat
    mov w10, #SBT_MINED
    ID w11, I_STONEB
    stp w10, w11, [x9]
    mov w10, #64
    str w10, [x9, #8]
    TICKS 1
    STEP "stone does not count", TS_FIND, 0
    AT TS_FIND, 3
    ADR x9, stat
    mov w10, #SBT_MINED
    ID w11, I_LOGB
    stp w10, w11, [x9]
    mov w10, #1
    str w10, [x9, #8]
    TICKS 1
    STEP "asked at the first tick alone", TS_FIND, 0
    AT TS_FIND, 3
    ADR x9, pl
    mov w10, #GM_ADVENTURE
    str w10, [x9, #PL_MODE]
    TICKS 1
    STEP "not in adventure", TS_NONE, 1

    ; ---- punch it
    AT TS_PUNCH, 599
    NOHINT "not for 599 ticks"
    TICKS 1
    HINT "then: punch", TH_PUNCH, 1
    AT TS_PUNCH, 1
    DIG I_LOG, 0.5
    VIS "half through", tu, TU_BREAK, 0x3f000000
    DIG I_STONE, 0.25
    VIS "stone: no bar", tu, TU_BREAK, 0
    VIS "nor given up", tu, TU_RESETS, 0
.rept 3
    DIG I_LOG, -1.0
.endr
    VIS "three times", tu, TU_RESETS, 3
    NOHINT "are not enough"
    ID w0, I_LOG
    movi d0, #0
    CKCALL _tut_dig
    HINT "the fourth is", TH_PUNCH, 1
    DIG I_LOG, 0.75
    HINT "with a bar", TH_PUNCH, 1
    FIS "of how far it is", s9, 0.75
    STEP "until then", TS_PUNCH, 0
    DIG I_LOG, 1.0
    STEP "broken", TS_OPEN, 1
    ; mining as the world's tick tells it
    AT TS_PUNCH, 1
    CKCALL _tut_stop
    VIS "nobody mined", tu, TU_RESETS, 0
    ID w0, I_LOG
    fmov s0, #0.5
    CKCALL _tut_mining
    CKCALL _tut_stop
    CKCALL _tut_stop
    VIS "a screen ends it once", tu, TU_RESETS, 1
    ID w0, I_LOG
    fmov s0, #0.5
    CKCALL _tut_mining
    ID w0, I_LOG
    movi d0, #0
    CKCALL _tut_mining
    CKCALL _tut_stop
    VIS "letting go does not count", tu, TU_RESETS, 1
    VIS "and leaves the bar", tu, TU_BREAK, 0x3f000000
    AT TS_PUNCH, 1
    mov w0, #0
    mov w1, #I_LEAVESI
    bl give
    TICKS 1
    STEP "leaves are not enough", TS_PUNCH, 0
    mov w0, #8
    mov w1, #I_LOGI
    bl give
    TICKS 1
    STEP "a log is", TS_CRAFT, 1

    ; ---- the inventory
    AT TS_OPEN, 599
    NOHINT "not for 599 ticks"
    mov w0, #8
    mov w1, #I_PLANKS
    bl give
    TICKS 1
    HINT "then: the inventory", TH_OPEN
    CKCALL _tut_inventory
    STEP "it is open", TS_CRAFT, 1
    CKCALL _tut_inventory
    STEP "again", TS_CRAFT, 1

    ; ---- planks
    AT TS_CRAFT, 1199
    NOHINT "not for 1199 ticks"
    TICKS 1
    HINT "then: planks", TH_CRAFT
    mov w0, #0
    mov w1, #I_LOGI
    bl give
    mov w0, #1
    mov w1, #I_STICK
    bl give
    TICKS 1
    HINT "logs and sticks are none", TH_CRAFT
    mov w0, #2
    mov w1, #I_PLANKS
    bl give
    TICKS 1
    STEP "planks", TS_NONE, 1
    NOHINT "over"
    AT TS_CRAFT
    ADR x9, stat
    mov w10, #SBT_CRAFTED
    ID w11, I_PLANKS
    stp w10, w11, [x9]
    mov w10, #4
    str w10, [x9, #8]
    TICKS 1
    STEP "crafted some long ago", TS_NONE, 1
    AT TS_NONE, 10
    STEP "done is done", TS_NONE, 0
    LEAVE

; ---- the toasts
.macro TVIS name, off, v                ; of the first toast
    VIS "\name", tt, \off, \v
.endm
toasts:
    ENTER
    ; a hint comes, waits for a slot, slides in, follows its bar, and goes when it is not wanted
    STV wzr, heardn
    AT TS_PUNCH, 600
    PASS 1
    VIS "one toast", tt_n, 0, 1
    TVIS "in the first slot", TT_SLOT, 0
    ADR x9, tt
    ldr w9, [x9, #TT_HEIGHT]
    sub w9, w9, #10
    mov w10, #11
    udiv w11, w9, w10
    msub w10, w11, w10, w9
    IS "a height of whole lines", w10, 0
    VIS "outside", quads, 0, 0
    VIS "it is heard", heardn, 0, 1
    ADR x9, heard
    ldr w9, [x9]
    LDV w10, tu_snd
    cmp w9, w10
    cset x0, eq
    CHECK "with the sound of coming", x9
    PASS 300
    TVIS "half the time, a quarter of the way", TT_PORTION, 0x3e800000
    ADR x9, verts
    ldr s0, [x9, #HV_X]
    FIS "its left edge", s0, 774.0      ; two pixels each: 854 - 80
    PASS 300
    TVIS "in", TT_PORTION, 0x3f800000
    TVIS "since now", TT_FULLY, 0
    DIG I_LOG, 0.5
    PASS 50
    TVIS "the bar follows: half of it in 50 ms", TT_SMOOTH, 0x3e800000
    PASS 25
    TVIS "a quarter of the rest in 25", TT_SMOOTH, 0x3ea00000
    PASS 100
    TVIS "all in 100", TT_SMOOTH, 0x3f000000
    TICKS 1
    DIG I_LOG, 1.0
    PASS 1
    TVIS "not wanted any more", TT_SHOW, 0
    VIS "heard again", heardn, 0, 2
    ADR x9, heard
    ldr w9, [x9, #4]
    ADR x10, tu_snd
    ldr w10, [x10, #4]
    cmp w9, w10
    cset x0, eq
    CHECK "with the sound of going", x9
    PASS 300
    TVIS "three quarters are left", TT_PORTION, 0x3f400000
    PASS 300
    VIS "outside", tt_n, 0, 1
    PASS 1
    VIS "gone", tt_n, 0, 0

    ; the other toasts have the first two slots, then all but one
    mov w9, #3
    STV w9, taken
    AT TS_OPEN, 600
    PASS 1
    TVIS "below them", TT_SLOT, 2
    CKCALL _tut_slots
    ADR x9, tt
    ldr w10, [x9, #TT_SLOTS]
    mov w11, #1
    lsl w11, w11, w10
    sub w11, w11, #1
    lsl w11, w11, #2
    cmp w0, w11
    cset x0, eq
    CHECK "and they hear of it", x11
    mov w9, #31
    STV w9, taken
    AT TS_OPEN, 600
    PASS 1
    TVIS "no room", TT_SLOT, -1
    PASS 5000
    VIS "it waits", tt_n, 0, 1
    CKCALL _tut_inventory
    PASS 1
    VIS "or is not needed", tt_n, 0, 0
    STV wzr, taken

    ; F1
    AT TS_OPEN, 600
    PASS 1
    PASS 600
    ADR x9, _ui
    mov w10, #UF_WORLD|UF_NOHUD
    str w10, [x9, #UI_FLAGS]
    PASS 1
    VIS "hidden", quads, 0, 0
    mov w10, #UF_WORLD
    ADR x9, _ui
    str w10, [x9, #UI_FLAGS]
    PASS 1
    LDV w9, quads
    cmp w9, #10
    cset x0, hi
    CHECK "there again", x9

    ; the other players: with the times of tutorial.rs's own test
    AT TS_NONE, 1
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    ADR x9, tu_opt
    ldr w1, [x9, #4]
    mov x2, #0
    bl _opt_set_i
    TICKS 1
    VIS "alone", tt_n, 0, 0
    TICKS 1, 0, 0, 1
    TICKS 5, 0, 0, 1
    VIS "once, where others are", tt_n, 0, 1
    VIS "and written", saves, 0, 1
    PASS 1
    PASS 600
    TVIS "in", TT_FULLY, 0
    PASS 4000
    TVIS "half its time", TT_SMOOTH, 0x3f000000
    PASS 4000
    TVIS "all its time", TT_SMOOTH, 0x3f800000
    TVIS "still wanted", TT_SHOW, 1
    PASS 1
    TVIS "no more", TT_SHOW, 0
    PASS 600
    VIS "sliding", tt_n, 0, 1
    PASS 1
    VIS "gone", tt_n, 0, 0
    AT TS_NONE, 1
    TICKS 5, 0, 0, 1
    VIS "never again", tt_n, 0, 0
    ; the screen with them opens early
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    ADR x9, tu_opt
    ldr w1, [x9, #4]
    mov x2, #0
    bl _opt_set_i
    TICKS 1, 0, 0, 1
    PASS 1
    PASS 600
    CKCALL _tut_social
    PASS 1
    TVIS "no need for it", TT_SHOW, 0
    LEAVE

; every hint once, for the eye: SHOTS=folder. They have the game's texts: look and delete
shots:
    ENTER 272
    CSTR x0, "SHOTS"
    bl _getenv
    cbz x0, 9f
    mov x20, x0
    mov w19, #0
1:  mov w0, #TS_NONE
    mov w1, #1
    bl at
    mov w0, w19
    cmp w19, #TH_PUNCH
    cset w1, eq
    fmov s0, #0.5
    bl more
    ADR x9, tt
    str wzr, [x9, #TT_SLOT]
    ldr w10, [x9, #TT_HEIGHT]
    str w10, [sp, #240]
    mov w10, #1
    stp w10, w10, [x9, #TT_BEGUN]
    fmov s0, #1.0
    str s0, [x9, #TT_PORTION]
    fmov s0, #0.5
    stp s0, s0, [x9, #TT_PROG]
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    mov w5, #0
    mov w6, #0
    bl _gui_begin
    ADR x0, tt
    bl draw
    bl _gui_end
    ADR x21, fpar
    str w0, [x21, #FP_HUDQUADS]
    ADR x9, verts
    str x9, [x21, #FP_HUD]
    mov x0, x21
    bl _gfx_frame
    stp x20, x19, [sp]
    add x0, sp, #32
    mov x1, #200
    CSTR x2, "%s/hint%d.bmp"
    bl _snprintf
    add x0, sp, #32
    bl _gfx_capture
    add w19, w19, #1
    cmp w19, #7
    b.lo 1b
9:  LEAVE

FN _main
    ENTER
    mov w0, #60
    bl _alarm
    bl _assets_open
    cbz w0, 1f
2:  CSTR x0, "SKIP: no Minecraft install or no pack"
    bl _puts
    b 99f
1:  CSTR x0, "PACK"
    bl _getenv
    CSTR x9, "build/pack/26.4.1.pack"
    cmp x0, #0
    csel x0, x9, x0, eq
    bl _pack_open
    cbnz w0, 2b
    bl _gui_open
    bl _text_open
    bl _opt_new
    ADR x9, _ui
    str x0, [x9, #UI_OPT]
    ADR x10, inv
    str x10, [x9, #UI_INV]
    mov w10, #UF_WORLD
    str w10, [x9, #UI_FLAGS]
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    MOV64 x9, 100000000000
    STV x9, now
    ADR x19, ids
.macro BLOCK i, name, b
    CSTR x0, "minecraft:\name"
    bl _blk_find
    .if \b >= 0
    str w0, [x19, #\b]
    .endif
    bl default
    str w0, [x19, #\i]
.endm
.macro ITEM i, name
    CSTR x0, "minecraft:\name"
    bl _item_find
    str w0, [x19, #\i]
    cmp w0, #0
    cset x0, gt
    CHECK "\name", #0
.endm
    BLOCK I_LOG, oak_log, I_LOGB
    BLOCK I_LEAVES, oak_leaves, -1
    BLOCK I_STONE, stone, I_STONEB
    ITEM I_LOGI, oak_log
    ITEM I_PLANKS, oak_planks
    ITEM I_STICK, stick
    ITEM I_LEAVESI, oak_leaves
    PASS 1
    VIS "nothing before the first tick", quads, 0, 0
    CKCALL open
.irp o, 0, 4, 8
    ADR x9, tu_itag
    ldr w9, [x9, #\o]
    cmp w9, #0
    cset x0, ge
    CHECK "the pack's item tags", #\o
.endr
    bl steps
    bl toasts
    bl shots
99: CSTR x0, "tutorial"
    bl _t_done
    LEAVE
; default(w0 block) -> w0 its default state
default:
    ENTER
    mov w19, w0
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    mov w9, #BK_SIZE
    umaddl x9, w19, w9, x0
    ldr w0, [x9, #BK_DEFAULT]
    LEAVE
