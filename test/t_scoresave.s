; score.s with the real save.s: data/minecraft/scoreboard.dat in a world folder, and what the player removed stays gone.
;   rm -rf build/t_score/world; TN=scoresave tools/t.sh score save world blocks nbt netbuf pack
; The world folder build/t_score/world must be gone before a run.
.include "test.inc"
.include "parity.inc"
.include "score.inc"
.zerofill __DATA,__bss,nv,48,3
.text
.p2align 2

FN _vit_attr                                    ; not asked: nothing ticks here
    movi d0, #0
    ret
.macro EQ name, v                               ; w0 == v
    MOV32 w9, (\v)
    cmp w0, w9
    cset x0, eq
    CHECK "\name", x0
.endm
; WORLD: the folder is opened as at the start of the program, and the board is read
.macro WORLD
    CSTR x0, "build/t_score/world"
    CKCALL _save_init
    EQ "the world opens", 0
    CKCALL _sb_open
.endm
.macro TEXT name, want
    CSTR x1, "\want"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "\name", x0
.endm

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "score with save: SKIP, no pack"
    bl _puts
    mov w0, #0
    LEAVE
1:  CKCALL _sb_init
    WORLD
    EQ "no file yet", 0
    CKCALL _sb_save
    EQ "an empty board", 0
    ADR x0, nv
    CSTR x1, "scoreboard"
    bl _save_dat_read
    cmp x0, #0
    cset x0, eq
    CHECK "makes no file", x0

    CSTR x0, "kills"
    CSTR x1, "playerKillCount"
    mov x2, #0
    mov w3, #0
    mov w4, #0
    mov x5, #0
    CKCALL _sb_add_objective
    mov x19, x0
    mov w0, #DS_SIDEBAR
    mov x1, x19
    CKCALL _sb_display
    CSTR x0, "Steve"
    mov x1, x19
    mov w2, #-7
    mov w3, #0
    CKCALL _sb_set
    CSTR x0, "red"
    CKCALL _sb_add_team
    mov x20, x0
    mov w9, #12
    str w9, [x20, #TM_COLOR]
    CSTR x0, "Steve"
    mov x1, x20
    CKCALL _sb_join
    CKCALL _sb_save
    EQ "saved", 0

    CKCALL _save_close
    CKCALL _sb_reset
    WORLD
    EQ "loaded", 1
    CSTR x0, "kills"
    CKCALL _sb_objective
    mov x19, x0
    cmp x0, #0
    cset x0, ne
    CHECK "the objective", x0
    cbz x19, 9f
    mov w0, #DS_SIDEBAR
    CKCALL _sb_shown
    cmp x0, x19
    cset x0, eq
    CHECK "in the sidebar", x0
    CSTR x0, "Steve"
    mov x1, x19
    CKCALL _sb_score
    mov x21, x0
    cmp x0, #0
    cset x0, ne
    CHECK "a score", x0
    cbz x21, 9f
    ldr w0, [x21, #SC_VALUE]
    EQ "its value", -7
    CSTR x0, "Steve"
    CKCALL _sb_team_of
    mov x20, x0
    cmp x0, #0
    cset x0, ne
    CHECK "a team", x0
    cbz x20, 9f
    ldr w0, [x20, #TM_COLOR]
    EQ "its color", 12
    CSTR x0, "Steve"
    mov x1, #0
    CKCALL _sb_name
    TEXT "the name", "§cSteve"

    ; the last objective and the last team go: save.s keeps entries that are left out, so they must be written empty
    mov x0, x19
    CKCALL _sb_del_objective
    mov x0, x20
    CKCALL _sb_del_team
    CKCALL _sb_save
    EQ "saved again", 0
    CKCALL _save_close
    CKCALL _sb_reset
    WORLD
    EQ "loaded again", 1
    CSTR x0, "kills"
    CKCALL _sb_objective
    cmp x0, #0
    cset x0, eq
    CHECK "the objective stays gone", x0
    CSTR x0, "red"
    CKCALL _sb_team
    cmp x0, #0
    cset x0, eq
    CHECK "the team stays gone", x0
    mov w0, #DS_SIDEBAR
    CKCALL _sb_shown
    cmp x0, #0
    cset x0, eq
    CHECK "the sidebar stays empty", x0
    CSTR x0, "Steve"
    CKCALL _sb_holder
    cmp x0, #0
    cset x0, eq
    CHECK "the score stays gone", x0
9:  CKCALL _save_close
    CSTR x0, "score with save"
    bl _t_done
    LEAVE
