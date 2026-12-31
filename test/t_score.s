; score.s. H = the case is from the tests in reference/horizon (scoreboard.rs, fastutil_order.rs, hud_overlays.rs,
; scoreboard/team_tests.rs); the rest was worked out by hand from the Rust source. Orders and the packed board come from
; tools/score_order.py, a second port of the same rules.
;   tools/t.sh score nbt netbuf pack
; Statistics of blocks, items and entities need build/pack/26.4.1.pack, else they are skipped.
.include "test.inc"
.include "parity.inc"
.include "score.inc"
.include "test/score_order.inc"

.zerofill __DATA,__bss,line,65536,3
.zerofill __DATA,__bss,canon,512,3
.zerofill __DATA,__bss,sbl,SBL_SIZE*16,3
.zerofill __DATA,__bss,vt,512,3
.zerofill __DATA,__bss,en,EN_SIZE,3
.zerofill __DATA,__bss,file,8,3                 ; what _save_dat_write got
.zerofill __DATA,__bss,filelen,8,3
.zerofill __DATA,__bss,writes,4,2
.zerofill __DATA,__bss,flds,17*8,3
.zerofill __DATA,__bss,nv,48,3
.text
.p2align 2

; ---- the neighbours
FN _vit_attr                                    ; armor 7.9
    adrp x9, c79@PAGE
    ldr d0, [x9, c79@PAGEOFF]
    ret
.section __TEXT,__const
.p2align 3
c79: .double 7.9
.text
; the file in memory; writing skips what is the same, as save.s does
FN _save_dat_write
    ENTER
    mov x19, x1
    mov x20, x2
    ldp x0, x1, [x19]
    bl _rt_hash64
    ldr x9, [x20]
    cmp x0, x9
    b.eq 1f
    str x0, [x20]
    ADR x9, writes
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ldr x0, [x19, #8]
    bl _rt_alloc
    ADR x9, file
    str x0, [x9]
    ldp x1, x2, [x19]
    ADR x9, filelen
    str x2, [x9]
    bl _memcpy
    CSTR x0, "SCORE_DUMP"           ; to look at it
    bl _getenv
    cbz x0, 1f
    ldp x1, x2, [x19]
    cmp x2, #200                    ; not the emptied one
    b.lo 1f
    bl _rt_write_file
1:  mov w0, #0
    LEAVE
FN _save_dat_read
    ENTER
    mov x19, x0
    ADR x9, file
    ldr x20, [x9]
    cbz x20, 1f
    ADR x9, filelen
    ldr x21, [x9]
    mov x0, x21
    bl _rt_alloc
    mov x22, x0
    mov x1, x20
    mov x2, x21
    bl _memcpy
    mov x0, x19
    mov x1, x22
    mov x2, x21
    bl _nbtr_root
    mov x20, x22
1:  mov x0, x20
    LEAVE

; PUTCT record, field: the text in x0 in place of the field's old one
.macro PUTCT rec, field
    ldr x9, [\rec, #\field]
    str x0, [\rec, #\field]
    mov x0, x9
    CKCALL _sb_comp_free
.endm
; ---- checks
.macro EQ name, v                   ; w0 == v
    MOV32 w9, (\v)
    cmp w0, w9
    cset x0, eq
    CHECK "\name", x0
.endm
.macro IS name, v                   ; cstr x0 == v
    CSTR x1, "\v"
    CSTR x2, "\name"
    bl Lis
.endm
.macro NUL name
    cmp x0, #0
    cset x0, eq
    CHECK "\name", x0
.endm
.macro SOME name
    cmp x0, #0
    cset x0, ne
    CHECK "\name", x0
.endm
Lis:
    ENTER 16
    mov x19, x0
    mov x20, x2
    cbz x0, 1f
    stp x0, x1, [sp]
    bl _strcmp
    cbz w0, 2f
1:  ldp x9, x10, [sp]
    sub sp, sp, #16
    cmp x19, #0
    csel x9, x9, xzr, ne
    stp x9, x10, [sp]
    CSTR x0, "  got '%s' not '%s'\n"
    bl _printf
    mov x0, #0
    mov x1, x20
    mov x2, #0
    bl _t_check
2:  LEAVE
.macro OBJ name, crit, title, hearts=0, auto=0
    CSTR x0, "\title"
    CKCALL _sb_literal
    mov x2, x0
    CSTR x0, "\name"
    CSTR x1, "\crit"
    mov w3, #\hearts
    mov w4, #\auto
    mov x5, #0
    CKCALL _sb_add_objective
.endm
.macro FIND r, name
    CSTR x0, "\name"
    CKCALL _sb_objective
    mov \r, x0
.endm
.macro TEAM r, name
    CSTR x0, "\name"
    CKCALL _sb_team
    mov \r, x0
.endm
.macro VAL who, obj                 ; -> w0 value, or 0x7fffffff without a score
    FIND x1, "\obj"
    CSTR x0, "\who"
    CKCALL _sb_score
    MOV32 w9, 0x7fffffff
    cbz x0, 79f
    ldr w9, [x0, #SC_VALUE]
79: mov w0, w9
.endm
.macro SET who, obj, v
    FIND x1, "\obj"
    CSTR x0, "\who"
    mov w2, #\v
    mov w3, #0
    CKCALL _sb_set
.endm
.macro JOIN who, team
    TEAM x1, "\team"
    CSTR x0, "\who"
    CKCALL _sb_join
.endm
.macro CRIT name, kind, id, text
    CSTR x0, "\name"
    ADR x1, canon
    CKCALL _sb_criterion
    mov w21, w1
    EQ "criterion \name", \kind
.if \id != -9
    mov w0, w21
    EQ "criterion \name counts", \id
    ADR x0, canon
    IS "canonical \name", "\text"
.endif
.endm

; Lorder(w0 SBN_* or 3 = members of x1): the names with commas -> line
Lorder:
    ENTER 16
    mov w19, w0
    mov x20, x1
    ADR x21, line
    mov x22, #0
    str wzr, [sp]
    mov x23, x21
1:  cmp w19, #3
    b.eq 2f
    mov w0, w19
    mov w1, #SBN_LIST
    mov x2, sp
    bl _sb_next
    b 3f
2:  mov x0, x20
    mov x1, x22
    bl _sb_member
    mov x22, x0
3:  cbz x0, 9f
    cmp x21, x23
    b.eq 4f
    mov w9, #','
    strb w9, [x21], #1
4:  ldr x1, [x0, #RN_NAME]
    mov x0, x21
    bl _stpcpy
    mov x21, x0
    b 1b
9:  strb wzr, [x21]
    ADR x0, line
    LEAVE
; Lkn(w0 n) -> "k<n>"
Lkn:
    ENTER 16
    mov w9, w0
    str x9, [sp]
    ADR x0, canon
    mov x1, #32
    CSTR x2, "k%ld"
    bl _snprintf
    ADR x0, canon
    LEAVE

.macro ORDER label, name, which
    mov w0, #\which
    mov x1, x25
    bl Lorder
    ADR x1, \label
    CSTR x2, "\name"
    bl Lis
.endm
; Lorders(w0 SBN_HOLDERS, SBN_TEAMS or 3): the steps of tools/score_order.py
Lorders:
    ENTER
    mov w19, w0
    CSTR x0, "all"
    bl _sb_add_team
    mov x25, x0
    cmp w19, #SBN_TEAMS
    b.ne 1f
    bl _sb_del_team
1:  FIND x24, "o"
.irp n, "été", "😀x", "Steve"
    CSTR x0, "\n"
    bl 7f
.endr
    mov w20, #0
2:  mov w0, w20
    bl Lkn
    bl 7f
    add w20, w20, #1
    cmp w20, #100
    b.lo 2b
    mov w26, #0
    b 5f
; out: every third, then the others from 21
3:  mov w20, #0
31: mov w0, w20
    bl Lkn
    bl 8f
    add w20, w20, #3
    cmp w20, #100
    b.lo 31b
    b 5f
4:  mov w20, #21
41: mov w9, #3
    udiv w10, w20, w9
    msub w10, w10, w9, w20
    cbz w10, 42f
    mov w0, w20
    bl Lkn
    bl 8f
42: add w20, w20, #1
    cmp w20, #100
    b.lo 41b
5:  mov w0, w19
    mov x1, x25
    bl Lorder
    ADR x9, order_tab
    sub w10, w19, #1
    add w10, w10, w10, lsl #1
    add w10, w10, w26
    ldr x1, [x9, w10, uxtw #3]
    CSTR x2, "order of a Java table"
    bl Lis
    add w26, w26, #1
    cmp w26, #1
    b.eq 3b
    cmp w26, #2
    b.eq 4b
    LEAVE
7:  str x30, [sp, #-16]!                        ; x0 in
    cmp w19, #SBN_TEAMS
    b.hi 73f
    b.eq 72f
    mov x1, x24
    CKCALL _sb_score_new
    b 74f
72: CKCALL _sb_add_team
    b 74f
73: mov x1, x25
    CKCALL _sb_join
74: ldr x30, [sp], #16
    ret
8:  str x30, [sp, #-16]!                        ; x0 out
    cmp w19, #SBN_TEAMS
    b.hi 83f
    b.eq 82f
    mov x1, #0
    CKCALL _sb_unscore
    b 74b
82: bl _sb_team
    CKCALL _sb_del_team
    b 74b
83: CKCALL _sb_leave
    b 74b
.section __DATA,__const
.p2align 3
order_tab: .quad order_half0, order_half1, order_half2, order_three0, order_three1, order_three2
    .quad order_set0, order_set1, order_set2
.text
.p2align 2

; fields of a packet: FLD n, value; FSTR n, "text" (a name: bytes and length); FTXT n, "text" (a component)
.macro FCLR
    ADR x0, flds
    mov x1, #17*8
    bl _bzero
.endm
.macro FLD n, v
    ADR x9, flds
    mov w10, #\v
    str x10, [x9, #8*\n]
.endm
.macro FRAW n, label, len
    ADR x9, flds
    ADR x10, \label
    mov x11, #\len
    stp x10, x11, [x9, #8*\n]
.endm
.macro FSTR n, text
    .section __TEXT,__const
77: .ascii "\text"
78:
    .text
    adrp x10, 77b@PAGE
    add x10, x10, 77b@PAGEOFF
    mov x11, #(78b-77b)
    ADR x9, flds
    stp x10, x11, [x9, #8*\n]
.endm
.macro FTXT n, text
    .section __TEXT,__const
77: .byte 8, 0, 76f-75f
75: .ascii "\text"
76:
78:
    .text
    adrp x10, 77b@PAGE
    add x10, x10, 77b@PAGEOFF
    mov x11, #(78b-77b)
    ADR x9, flds
    stp x10, x11, [x9, #8*\n]
.endm
.macro PKT f, want=1
    ADR x0, flds
    CKCALL \f
.if \want >= 0
    EQ "\f", \want
.endif
.endm
.macro LINE n, name, score, v
    ADR x20, sbl+\n*SBL_SIZE
    ldr x0, [x20, #SBL_NAME]
    IS "line \n", "\name"
    ADR x20, sbl+\n*SBL_SIZE
    ldr x0, [x20, #SBL_SCORE]
    IS "score \n", "\score"
    ADR x20, sbl+\n*SBL_SIZE
    ldr w0, [x20, #SBL_VALUE]
    EQ "value \n", \v
.endm
.macro PUSHES a, b, v
    CSTR x0, "\a"
    CSTR x1, "\b"
    CKCALL _sb_may_push
    EQ "\a pushes \b", \v
.endm
.macro COLL team, v
    TEAM x0, "\team"
    mov w9, #\v
    str w9, [x0, #TM_COLL]
.endm
.macro SHOWS a, b, seen, v
    CSTR x0, "\a"
    CSTR x1, "\b"
    mov w2, #\seen
    CKCALL _sb_shows_name
    EQ "\a shows to \b", \v
.endm
.macro HEARS a, b, v
    CSTR x0, "\a"
    CSTR x1, "\b"
    CKCALL _sb_hears_death
    EQ "\b hears of \a", \v
.endm

FN _main
    ENTER 16
    CKCALL _sb_init
    ADR x0, _sb_me
    IS "own name", "Player"

    ; ---- criteria_names H
    CRIT "dummy", CK_DUMMY, 0, "dummy"
    CRIT "level", CK_LEVEL, 0, "level"
    CRIT "teamkill.red", CK_TEAMKILL, 12, "teamkill.red"
    CRIT "killedByTeam.dark_blue", CK_KILLEDBYTEAM, 1, "killedByTeam.dark_blue"
    CRIT "teamkill.pink", CK_NONE, -9
    CRIT "minecraft.custom:minecraft.jump", CK_STAT+SBT_CUSTOM, 23, "minecraft.custom:minecraft.jump"
    CRIT "custom:jump", CK_STAT+SBT_CUSTOM, 23, "minecraft.custom:minecraft.jump"
    CRIT "minecraft.custom:minecraft.nope", CK_NONE, -9
    CRIT "minecraft.flown:minecraft.stone", CK_NONE, -9
    CRIT "nonsense", CK_NONE, -9
    CRIT "Custom:jump", -2, -9
    CRIT "custom:Jump", -2, -9
    CSTR x0, "jump"
    CKCALL _sb_custom
    EQ "custom jump", 23

    ; ---- the order of Java's tables, with names of 1, 2 and 4 bytes a character
    OBJ "o", "dummy", "o"
    mov w0, #SBN_HOLDERS
    bl Lorders
    mov w0, #3
    bl Lorders
    CKCALL _sb_reset
    mov w0, #SBN_TEAMS
    bl Lorders
    CKCALL _sb_reset
    ADR x9, _sb_held
    ldr x0, [x9]
    NUL "nothing stays"
    ; hash_set_order_matches_the_set H: nine in one bucket
    CSTR x0, "t"
    CKCALL _sb_add_team
.irp n, "q", "a", "Q", "A", "1", "!", "AB", "AR", "Ab"
    JOIN "\n", "t"
.endr
    TEAM x25, "t"
    mov w0, #3
    mov x1, x25
    bl Lorder
    IS "a bucket of nine", "a,A,!,AB,Ab,q,Q,1,AR"
    CKCALL _sb_reset

    ; ---- scores_and_criteria_updates H
    CKCALL _sb_open
    EQ "no file", 0
    OBJ "kills", "playerKillCount", "Kills"
    OBJ "hp", "health", "HP", 1, 1
    mov x19, x0
    mov x0, #0
    mov x1, #0
    mov w2, #CTK_BLANK
    CKCALL _sb_comp
    PUTCT x19, OB_FORMAT
    CSTR x0, "kills"
    CSTR x1, "dummy"
    mov x2, #0
    mov w3, #0
    mov w4, #0
    mov x5, #0
    CKCALL _sb_add_objective
    NUL "kills twice"
    FIND x1, "kills"
    CSTR x0, "Player"
    CKCALL _sb_score_new
    ldr w0, [x0, #SC_LOCKED]
    EQ "a new score is locked", 1
    ADR x0, en                                  ; a player with that UUID
    CSTR x1, "x"
    ADR x9, en
    MOV64 x10, 0x0123456789abcdef
    MOV64 x11, 0xfedcba9876543210
    stp x10, x11, [x9, #EN_UUID]
    CKCALL _sb_who
    IS "uuid", "01234567-89ab-cdef-fedc-ba9876543210"
    mov w9, #-1                                 ; without a pack there is no player type: -1 is what _sb_init found
    ADR x10, en
    str w9, [x10, #EN_TYPE]
    ADR x0, en
    CKCALL _sb_killed
    ADR x0, en
    CKCALL _sb_killed
    VAL "Player", "kills"
    EQ "two kills", 2
    SET "Alex", "hp", 20
    mov w0, #SBN_HOLDERS
    bl Lorder
    bl _strlen
    EQ "two holders", 11
    FIND x1, "hp"
    CSTR x0, "Alex"
    CKCALL _sb_unscore
    mov w0, #SBN_HOLDERS
    bl Lorder
    IS "Alex is forgotten", "Player"
    FIND x1, "kills"
    mov w0, #DS_SIDEBAR
    CKCALL _sb_display
    FIND x0, "kills"
    CKCALL _sb_del_objective
    mov w0, #DS_SIDEBAR
    CKCALL _sb_shown
    NUL "its slot is empty"
    mov w0, #SBN_HOLDERS
    bl Lorder
    IS "the holder stays", "Player"
    CSTR x0, "Player"
    CKCALL _sb_holder
    ldr x0, [x0, #HO_SCORES]
    NUL "without scores"

    ; ---- teams_membership H
    CKCALL _sb_reset
    CSTR x0, "red"
    CKCALL _sb_add_team
    CSTR x0, "blue"
    CKCALL _sb_add_team
    JOIN "Steve", "red"
    JOIN "Steve", "red"
    JOIN "Alex", "red"
    CSTR x0, "Steve"
    CKCALL _sb_team_of
    mov x19, x0
    CSTR x0, "Alex"
    CKCALL _sb_team_of
    cmp x0, x19
    cset w0, eq
    EQ "allied", 1
    JOIN "Steve", "blue"
    TEAM x9, "red"
    ldr w0, [x9, #TM_N]
    EQ "one left", 1
    CSTR x0, "Alex"
    CKCALL _sb_leave
    EQ "Alex leaves", 1
    CSTR x0, "Alex"
    CKCALL _sb_leave
    EQ "once", 0
    TEAM x0, "blue"
    CKCALL _sb_del_team
    CSTR x0, "Steve"
    CKCALL _sb_team_of
    NUL "no team, no member"

    ; ---- rules. a1 a2 in a, b1 in b, "n" in none
    CSTR x0, "a"
    CKCALL _sb_add_team
    CSTR x0, "b"
    CKCALL _sb_add_team
    JOIN "a1", "a"
    JOIN "a2", "a"
    JOIN "b1", "b"
    PUSHES "a1", "a2", 1
    PUSHES "n", "a1", 1
    COLL "a", 1
    PUSHES "a1", "n", 0
    PUSHES "n", "a1", 0
    COLL "a", 2                                 ; pushOtherTeams lets only allies through (pushable_by)
    PUSHES "a1", "a2", 1
    PUSHES "a1", "b1", 0
    PUSHES "n", "a1", 0
    COLL "a", 3
    PUSHES "a1", "a2", 0
    PUSHES "a1", "b1", 1
    PUSHES "b1", "a1", 1
.macro HURTS a, b, v
    CSTR x0, "\a"
    CSTR x1, "\b"
    CKCALL _sb_may_hurt
    EQ "\a hurts \b", \v
.endm
    HURTS "a1", "a2", 1
    TEAM x0, "a"
    mov w9, #TMO_SEEINVISIBLE
    str w9, [x0, #TM_OPT]
    HURTS "a1", "a2", 0
    HURTS "a1", "b1", 1
    HURTS "a1", "n", 1
    HURTS "n", "a1", 1
.macro HIDDEN a, b, spec, inv, v
    CSTR x0, "\a"
    CSTR x1, "\b"
    mov w2, #\spec
    mov w3, #\inv
    CKCALL _sb_invisible
    EQ "\a invisible to \b", \v
.endm
    HIDDEN "a1", "a2", 0, 1, 0
    HIDDEN "a1", "b1", 0, 1, 1
    HIDDEN "a1", "b1", 1, 1, 0
    HIDDEN "n", "a1", 0, 1, 1
    HIDDEN "n", "a1", 0, 0, 0
    SHOWS "n", "a1", 1, -1
    SHOWS "a1", "b1", 1, 1
    SHOWS "a1", "b1", 0, 0
    HEARS "a1", "b1", 1
    TEAM x9, "a"
    mov w10, #1
    stp w10, w10, [x9, #TM_VIS]
    SHOWS "a1", "a2", 1, 0
    HEARS "a1", "a2", 0
    TEAM x9, "a"
    mov w10, #2
    stp w10, w10, [x9, #TM_VIS]
    SHOWS "a1", "a2", 0, 1                      ; allies see invisible ones
    SHOWS "a1", "b1", 1, 0
    SHOWS "a1", "n", 1, 1                       ; the viewer has no team
    HEARS "a1", "a2", 1
    HEARS "a1", "a1", 0
    HEARS "a1", "b1", 0
    HEARS "a1", "n", 0
    TEAM x9, "a"
    mov w10, #3
    stp w10, w10, [x9, #TM_VIS]
    SHOWS "a1", "a2", 1, 0
    SHOWS "a1", "b1", 1, 1
    HEARS "a1", "a2", 0
    HEARS "a1", "n", 1

    ; ---- pack_round_trip H
    CKCALL _sb_reset
    CKCALL _sb_open
    OBJ "kills", "playerKillCount", "Kills"
    OBJ "hp", "health", "HP", 1, 1
    mov x19, x0
    ADR x0, gold
    mov x1, #GOLD
    mov w2, #CTK_STYLED
    CKCALL _sb_comp
    PUTCT x19, OB_FORMAT
    ldr x0, [x19, #OB_FORMAT]
    ldr x0, [x0, #CT_TEXT]
    IS "styled", "§6§l\1§r"
    SET "Steve", "kills", 3
    mov x19, x0
    str wzr, [x19, #SC_LOCKED]
    ADR x0, red_s
    mov x1, #RED_S
    mov w2, #CTK_TEXT
    CKCALL _sb_comp
    PUTCT x19, SC_DISPLAY
    ADR x0, many
    mov x1, #MANY
    mov w2, #CTK_FIXED
    CKCALL _sb_comp
    PUTCT x19, SC_FORMAT
    FIND x1, "kills"
    mov w0, #DS_TEAM+12
    CKCALL _sb_display
    CSTR x0, "red"
    CKCALL _sb_add_team
    mov x19, x0
    mov w9, #12
    mov w10, #TMO_SEEINVISIBLE
    mov w11, #2
    stp w9, w10, [x19, #TM_COLOR]
    str w11, [x19, #TM_VIS]
    mov w11, #3
    str w11, [x19, #TM_COLL]
    CSTR x0, "[R] "
    CKCALL _sb_literal
    PUTCT x19, TM_PREFIX
    JOIN "Steve", "red"
    CKCALL _sb_save
    EQ "saved", 0
    ADR x9, filelen
    ldr x0, [x9]
    EQ "packed bytes", PACKED
    mov w26, #2                                 ; as built, and once more after reading it
1:  ADR x9, file
    ldr x0, [x9]
    ADR x1, packed
    mov x2, #PACKED
    bl _memcmp
    EQ "packed board", 0
    CKCALL _sb_save                             ; nothing new
    ADR x9, writes
    ldr w0, [x9]
    EQ "written once", 1
    ADR x9, writes
    str wzr, [x9]
    CKCALL _sb_open
    EQ "a file", 1
    CKCALL _sb_save
    subs w26, w26, #1
    b.ne 1b
    CSTR x0, "Steve"
    mov x1, #0
    CKCALL _sb_name
    IS "a member's name", "§c[R] §cSteve"
    ADR x0, sbl                                 ; Player has no team: that slot is not theirs
    CKCALL _sb_sidebar
    NUL "no sidebar"
    JOIN "Player", "red"
    ADR x0, sbl
    CKCALL _sb_sidebar
    mov w21, w1
    IS "team sidebar", "Kills"
    mov w0, w21
    EQ "one line", 1
    LINE 0, "§c[R] §c§cS§r§c", "many", 3
    ; everything goes, and stays gone after reading: all four parts are written
    CKCALL _sb_open
    FIND x0, "kills"
    CKCALL _sb_del_objective
    FIND x0, "hp"
    CKCALL _sb_del_objective
    TEAM x0, "red"
    CKCALL _sb_del_team
    CKCALL _sb_save
    CKCALL _sb_open
    ADR x9, _sb_held
    ldr x0, [x9]
    NUL "an emptied board"
.irp k, Objectives, PlayerScores, DisplaySlots, Teams
    ADR x0, nv
    ADR x9, file
    ldr x1, [x9]
    ADR x9, filelen
    ldr x2, [x9]
    bl _nbtr_root
    ADR x0, canon
    ADR x1, nv
    CSTR x2, "\k"
    bl _nbtr_get
    SOME "\k is written empty"
.endr

    ; ---- sidebar_keeps_only_the_top_fifteen H
    CKCALL _sb_reset
    OBJ "obj", "dummy", "Title"
    mov x19, x0
    mov w0, #DS_SIDEBAR
    mov x1, x19
    CKCALL _sb_display
    mov w20, #0
2:  mov w9, w20
    str x9, [sp]
    ADR x0, canon
    mov x1, #32
    CSTR x2, "p%02ld"
    bl _snprintf
    ADR x0, canon
    mov x1, x19
    mov w2, w20
    mov w3, #0
    CKCALL _sb_set
    add w20, w20, #1
    cmp w20, #40
    b.lo 2b
    SET "#hidden", "obj", 1000
    SET "B", "obj", 39
    SET "b", "obj", 39
    ADR x0, sbl
    CKCALL _sb_sidebar
    mov w21, w1
    IS "title", "Title"
    mov w0, w21
    EQ "fifteen", 15
    LINE 0, "B", "§c39", 39
    LINE 1, "b", "§c39", 39
    LINE 2, "p39", "§c39", 39
    LINE 3, "p38", "§c38", 38
    LINE 14, "p27", "§c27", 27
.macro CMP f, a, b, v
    CSTR x0, "\a"
    CSTR x1, "\b"
    CKCALL \f
    EQ "\f \a \b", \v
.endm
    CMP _sb_cmp16, "a", "B", 1
    CMP _sb_cmpi, "a", "B", -1
    CMP _sb_cmpi, "É", "é", 0
    CMP _sb_cmpi, "Zz", "zZ", 0
    CMP _sb_cmp16, "ab", "abc", -1
    CMP _sb_cmp16, "", "", 0
    CMP _sb_cmp16, "😀", "～", -1               ; a pair starts with d83d, before ff5e

    ; ---- number_formats H, list and below name
    mov w0, #DS_LIST
    mov x1, x19
    CKCALL _sb_display
    mov w0, #DS_BELOW
    mov x1, x19
    CKCALL _sb_display
    CSTR x0, "p05"
    CKCALL _sb_list
    mov w21, w1
    IS "list", "§e5"
    mov w0, w21
    EQ "list value", 5
    CKCALL _sb_list_kind
    EQ "numbers", 1
    CSTR x0, "nobody"
    CKCALL _sb_list
    NUL "no score"
    CSTR x0, "p05"
    CKCALL _sb_below
    IS "below", "5 Title"
    mov x0, #0
    mov x1, #0
    mov w2, #CTK_BLANK
    CKCALL _sb_comp
    PUTCT x19, OB_FORMAT
    CSTR x0, "p05"
    CKCALL _sb_list
    IS "blank", ""

    ; ---- counting: air_score_follows_the_air_supply H, and what ServerPlayer.doTick sets
    ADR x9, file
    str xzr, [x9]
    CKCALL _sb_open
    ADR x9, vt
    fmov s0, #18.0
    fmov s1, #1.5
    stp s0, s1, [x9, #VT_HEALTH]
    mov w10, #17
    str w10, [x9, #VT_FOOD]
    mov w10, #120
    str w10, [x9, #VT_AIR]
    mov w10, #300
    str w10, [x9, #VT_XPTOTAL]
    mov w10, #4
    str w10, [x9, #VT_XPLEVEL]
.macro TICK
    ADR x0, vt
    CKCALL _sb_tick
.endm
    TICK                                        ; no objective: nothing is noted
    OBJ "air", "air", "air"
    OBJ "hp", "health", "hp", 1, 1
    OBJ "food", "food", "f"
    OBJ "arm", "armor", "f"
    OBJ "xp", "xp", "f"
    OBJ "lvl", "level", "f"
    TICK
    VAL "Player", "air"
    EQ "air", 120
    VAL "Player", "hp"
    EQ "health rounds up", 20
    VAL "Player", "food"
    EQ "food", 17
    VAL "Player", "arm"
    EQ "armor rounds down", 7
    VAL "Player", "xp"
    EQ "xp", 300
    VAL "Player", "lvl"
    EQ "level", 4
    SET "Player", "air", 1
    TICK
    VAL "Player", "air"
    EQ "no change, no score", 1
    ADR x9, vt
    mov w10, #-5
    str w10, [x9, #VT_AIR]
    TICK
    VAL "Player", "air"
    EQ "air below zero", -5
    OBJ "air2", "air", "late"
    TICK
    VAL "Player", "air2"
    EQ "a later objective waits", 0x7fffffff
    ; the display name goes to an objective that updates it
    FIND x1, "hp"
    CSTR x0, "Player"
    CKCALL _sb_score
    ldr x0, [x0, #SC_DISPLAY]
    ldr x0, [x0, #CT_TEXT]
    IS "display", "Player"
    CSTR x0, "gold"
    CKCALL _sb_add_team
    mov x19, x0
    mov w9, #6
    str w9, [x19, #TM_COLOR]
    CSTR x0, "<"
    CKCALL _sb_literal
    PUTCT x19, TM_PREFIX
    ADR x0, red_s
    mov x1, #RED_S
    mov w2, #CTK_TEXT
    CKCALL _sb_comp
    PUTCT x19, TM_SUFFIX
    JOIN "Player", "gold"
    ADR x9, vt
    fmov s0, #3.0
    str s0, [x9, #VT_HEALTH]
    TICK
    FIND x1, "hp"
    CSTR x0, "Player"
    CKCALL _sb_score
    mov x19, x0
    ldr x0, [x0, #SC_DISPLAY]
    ldr x0, [x0, #CT_TEXT]
    IS "team display", "§6<Player§r§cS§r"        ; neighbours in one style share a span
    ldr w0, [x19, #SC_VALUE]
    EQ "health", 5                              ; ceil(3.0 + 1.5 absorption)
    ; deaths, kills by team, statistics
    OBJ "dead", "deathCount", "f"
    OBJ "all", "totalKillCount", "f"
    OBJ "tk", "teamkill.gold", "f"
    OBJ "tk2", "teamkill.red", "f"
    OBJ "kb", "killedByTeam.gold", "f"
    OBJ "jumps", "minecraft.custom:minecraft.jump", "f"
    OBJ "odd", "custom:jump", "f"
    CKCALL _sb_died
    VAL "Player", "dead"
    EQ "deaths", 1
    JOIN "01234567-89ab-cdef-fedc-ba9876543210", "gold"
    ADR x0, en
    CKCALL _sb_killed
    VAL "Player", "all"
    EQ "total kills", 1
    VAL "Player", "tk"
    EQ "teamkill", 1
    VAL "Player", "tk2"
    EQ "no red one", 0x7fffffff
    VAL "01234567-89ab-cdef-fedc-ba9876543210", "kb"
    EQ "killed by team", 1
    mov w0, #SBT_CUSTOM
    mov w1, #23
    mov w2, #2
    CKCALL _sb_stat
    VAL "Player", "jumps"
    EQ "jumps", 2
    VAL "Player", "odd"
    EQ "only the canonical name", 0x7fffffff
    ADR x0, en
    CKCALL _sb_gone
    VAL "01234567-89ab-cdef-fedc-ba9876543210", "kb"
    EQ "gone", 0x7fffffff
    CSTR x0, "01234567-89ab-cdef-fedc-ba9876543210"
    CKCALL _sb_team_of
    NUL "gone from its team"

    ; ---- packets
    CKCALL _sb_reset
    ADR x9, writes
    str wzr, [x9]
    FCLR                                        ; objective: name, method, title, render, format
    FSTR 0, "side"
    FTXT 3, "Side"
    PKT _sb_on_objective
    FTXT 3, "Again"                             ; one that is there stays as it is
    FLD 5, 1
    PKT _sb_on_objective
    FCLR
    FLD 0, 13                                   ; display: slot, name. 13 is sidebar.team.blue... of color 10
    FSTR 1, "side"
    PKT _sb_on_display, -1
    mov w0, #DS_TEAM+10
    CKCALL _sb_shown
    SOME "slot 13"
    FLD 0, 77
    PKT _sb_on_display, -1
    FCLR                                        ; score: who, objective, value, display, format
    FSTR 0, "Bob"
    FSTR 2, "side"
    FLD 4, 7
    PKT _sb_on_score
    FSTR 0, "Ann"
    FLD 4, 9
    FLD 5, 1
    FTXT 6, "Queen"
    FLD 8, 1
    FLD 9, CTK_FIXED
    FRAW 12, many, MANY
    PKT _sb_on_score
    FSTR 2, "none"
    PKT _sb_on_score
    ADR x0, sbl
    CKCALL _sb_sidebar
    mov w21, w1
    IS "side", "Side"
    mov w0, w21
    EQ "two lines", 2
    LINE 0, "Queen", "many", 9
    LINE 1, "Bob", "§c7", 7
    FCLR
    FSTR 0, "side"
    FLD 2, 2
    FTXT 3, "New"
    FLD 5, 1
    FLD 6, 1
    FLD 7, CTK_STYLED
    FRAW 8, gold, GOLD
    PKT _sb_on_objective
    FCLR                                        ; team: name, method, title, prefix, suffix, visible, collision, color, options, names
    FSTR 0, "vip"
    FTXT 3, "Vip"
    FTXT 5, "* "
    FTXT 7, " *"
    FLD 9, 3
    FLD 10, 1
    FLD 11, 1
    FLD 12, 10
    FLD 13, 2
    FLD 14, 2
    FRAW 15, two, TWO
    PKT _sb_on_team
    ADR x0, sbl
    CKCALL _sb_sidebar
    IS "changed title", "New"
    LINE 1, "§a* §aBob§a *", "§6§l7§r", 7
    TEAM x19, "vip"
    ldp w0, w20, [x19, #TM_COLOR]
    EQ "color", 10
    mov w0, w20
    EQ "options", 2
    ldr w0, [x19, #TM_COLL]
    EQ "collision", 1
    ldr w0, [x19, #TM_VIS]
    EQ "visibility", 3
    FLD 2, 4                                    ; leave: only the first of the two
    FLD 14, 1
    PKT _sb_on_team
    ldr w0, [x19, #TM_N]
    EQ "one member", 1
    FLD 2, 3
    FSTR 0, "nope"
    PKT _sb_on_team
    CSTR x0, "Bob"
    CKCALL _sb_team_of
    NUL "no unknown team"
    FCLR
    FSTR 0, "Ann"
    FLD 2, 1
    FSTR 3, "none"
    PKT _sb_on_unscore, -1
    VAL "Ann", "side"
    EQ "stays", 9
    FSTR 3, "side"
    PKT _sb_on_unscore, -1
    VAL "Ann", "side"
    EQ "goes", 0x7fffffff
    CKCALL _sb_save                             ; a server's board is nobody's file
    ADR x9, writes
    ldr w0, [x9]
    EQ "not saved", 0
    CKCALL _sb_died
    FCLR                                        ; objectives_are_capped_by_count H
    FSTR 0, "side"
    FLD 2, 1
    PKT _sb_on_objective
    mov w20, #0
3:  FCLR
    FTXT 3, "x"
    mov w0, w20
    bl Lkn
    bl _strlen
    ADR x9, flds
    ADR x10, canon
    stp x10, x0, [x9]
    ADR x0, flds
    CKCALL _sb_on_objective
    cmp w20, #1024
    cset w9, lo
    cmp w0, w9
    cset w0, eq
    CHECK "1024 objectives", x20
    add w20, w20, #1
    cmp w20, #1025
    b.lo 3b
    CKCALL _sb_reset
    ADR x9, _sb_held
    ldr x0, [x9]
    NUL "nothing is left"

    ; ---- with the pack
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    CSTR x0, "minecraft:stone"
    bl _blk_find
    tbnz w0, #31, 8f
    mov w22, w0
    CSTR x0, "minecraft.mined:minecraft.stone"
    ADR x1, canon
    CKCALL _sb_criterion
    mov w21, w1
    EQ "mined", CK_STAT+SBT_MINED
    cmp w21, w22
    cset x0, eq
    CHECK "mined stone", x0
    CRIT "minecraft.crafted:minecraft.nothing", CK_NONE, -9
    CSTR x0, "killed:zombie"
    ADR x1, canon
    CKCALL _sb_criterion
    EQ "killed", CK_STAT+SBT_KILLED
    ADR x0, canon
    IS "canonical", "minecraft.killed:minecraft.zombie"
    CKCALL _sb_open
    OBJ "stone", "minecraft.mined:minecraft.stone", "f"
    mov w0, #SBT_MINED
    mov w1, w22
    mov w2, #1
    CKCALL _sb_stat
    mov w0, #SBT_CRAFTED
    mov w1, w22
    mov w2, #1
    CKCALL _sb_stat
    VAL "Player", "stone"
    EQ "one stone", 1
    b 9f
8:  CSTR x0, "SKIP: no build/pack/26.4.1.pack\n"
    bl _rt_log
9:  CSTR x0, "score"
    bl _t_done
    LEAVE

.section __TEXT,__const
gold: .byte 10, 1, 0, 4                         ; {bold: 1b, color: "gold"}
    .ascii "bold"
    .byte 1, 8, 0, 5
    .ascii "color"
    .byte 0, 4
    .ascii "gold"
    .byte 0
.set GOLD, 24
red_s: .byte 10, 8, 0, 4                        ; {text: "S", color: "red"}
    .ascii "text"
    .byte 0, 1, 'S', 8, 0, 5
    .ascii "color"
    .byte 0, 3
    .ascii "red"
    .byte 0
.set RED_S, 25
many: .byte 8, 0, 4
    .ascii "many"
.set MANY, 7
two: .byte 3
    .ascii "Bob"
    .byte 3
    .ascii "Ann"
.set TWO, 8
