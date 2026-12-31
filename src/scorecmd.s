; The commands of the scoreboard: /scoreboard, /team, /trigger, /teammsg, "execute if score", the holders of "execute
; store ... score", the selector options scores= and team=, and what these offer while one types. command.s parses them
; and gives them to KC_HOOK; gamecmd.s passes them on to _sc_run. The board itself is score.s.
;
; Texts, results and the order of the checks follow horizon-client/src/scoreboard_cmd.rs, the holders
; game/interface/scoreboard/mod.rs, /teammsg commands/misc.rs and the conditions commands/execute.rs.
; docs/PARITY-score.md has what is simplified.
;
; x28 is the CX of command.s everywhere below. _cx_failk and _cx_failm do not come back: they leave through every frame
; here, so nothing may be held that has to be freed when one of them is called. Texts made for messages live in the arena
; of the command (_cx_al).
.include "macros.inc"
.include "parity.inc"
.include "command.inc"
.include "score.inc"

.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_COUNT, 20
.set NV_SIZE, 48
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set CRITCAP, 1024           ; longest criterion looked at

.set CX_MSG, 416             ; of command.s: the message being made

; SH: a score holder a command means
.set SH_NAME, 0              ; cstr on the board. &_sb_me itself for the player
.set SH_VAL, 8               ; what it is called, value and type of a message argument
.set SH_TYPE, 16
.set SH_ENT, 24              ; handle, 0 for a name without an entity
.set SH_SIZE, 32
; TK: CommandResponseTracker
.set TK_TOTAL, 0             ; i32
.set TK_N, 4                 ; u32 how many, and how many of them were not 0
.set TK_NZ, 8
.set TK_LAST, 16             ; SH* the last of each: the only one when the number is 1
.set TK_NZLAST, 24
.set TK_ONE, 32              ; SH* or 0 and the number, as the message being made shows it
.set TK_CNT, 40
.set TK_SIZE, 48

.macro M key                 ; a new message
    CSTR x0, "\key"
    bl _cx_msg
.endm
.macro MI r                  ; its next argument: i32, cstr, key
    sxtw x1, \r
    bl _cx_arg_i
.endm
.macro MS r
    mov x1, \r
    bl _cx_arg_s
.endm
.macro MK r
    mov x1, \r
    mov w2, #A_KEY
    bl _cx_arg
.endm
.macro MH r                  ; an SH
    ldp x1, x2, [\r, #SH_VAL]
    bl _cx_arg
.endm
.macro FAIL key
    CSTR x0, "\key"
    bl _cx_failk
.endm
.macro G name                ; x0 = AV* of an argument, or 0
    CSTR x1, "\name"
    bl _cx_get
.endm
.macro HOLDERS name, wild    ; x0 SH[], w1 how many
    CSTR x0, "\name"
    mov w1, #\wild
    bl Lholders
.endm
.macro OBJ name              ; x0 OB*
    CSTR x0, "\name"
    bl Lobj
.endm
.macro TEAM                  ; x0 TM*
    bl Lteam
.endm
.macro TKNEW                 ; an empty TK at sp
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
.endm
; message \base.single or \base.multiple from the TK at sp. any 1: ones that gave 0 count too
.macro MT base, any
    mov x0, sp
    mov w1, #\any
    CSTR x2, "\base"
    bl Lbegin
.endm
.macro MWHO                  ; the only one of the TK at sp, or how many
    mov x0, sp
    bl Lwho
.endm
.macro OKRET r=wzr           ; say it and end with that result
    mov w19, \r
    bl _cx_ok
    sxtw x0, w19
    LEAVE
.endm

.text
; ---------------------------------------------------------------- texts

; Ldup(cstr) -> cstr of its own in the arena
Ldup:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #16]
    add x1, x0, x1
    ldp x29, x30, [sp], #32
    b _cx_sub

; Ljoin(x0 cstr[], w1 n) -> x0 all of them with a gray comma between: ComponentUtils.formatList
Ljoin:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, #16
    mov w22, #0
1:  cmp w22, w20
    b.hs 2f
    ldr x0, [x19, w22, uxtw #3]
    bl _strlen
    add x21, x21, x0
    add x21, x21, #8
    add w22, w22, #1
    b 1b
2:  mov x0, x21
    bl _cx_al
    mov x23, x0
    mov x24, x0
    mov w22, #0
3:  cmp w22, w20
    b.hs 9f
    cbz w22, 4f
    mov x0, x24
    CSTR x1, "\302\2477, \302\247r"
    bl _stpcpy
    mov x24, x0
4:  mov x0, x24
    ldr x1, [x19, w22, uxtw #3]
    bl _stpcpy
    mov x24, x0
    add w22, w22, #1
    b 3b
9:  mov x0, x23
    LEAVE

; Lshowo(OB*) -> x0 "[title]": Objective.getFormattedDisplayName
Lshowo:
    ldr x9, [x0, #OB_TITLE]
    ldr x0, [x9, #CT_TEXT]
    mov w1, #-1
; Lbracket(x0 cstr, w1 color or -1) -> x0 [it] in that color
Lbracket:
    ENTER
    mov x19, x0
    mov w20, w1
    bl _strlen
    lsl x0, x0, #1
    add x0, x0, #24
    bl _cx_al
    mov x21, x0
    mov x22, x0
    bl 5f
    mov w9, #'['
    strb w9, [x22], #1
1:  ldrb w9, [x19], #1
    cbz w9, 2f
    strb w9, [x22], #1
    cmp w9, #0xc2                   ; where a style of the title ends, the team's color goes on
    b.ne 1b
    ldrb w10, [x19]
    ldrb w11, [x19, #1]
    cmp w10, #0xa7
    b.ne 1b
    cmp w11, #'r'
    b.ne 1b
    strb w10, [x22], #1
    strb w11, [x22], #1
    add x19, x19, #2
    bl 5f
    b 1b
2:  mov w9, #']'
    strb w9, [x22], #1
    tbnz w20, #31, 3f
    mov w9, #0xa7c2
    strh w9, [x22], #2
    mov w9, #'r'
    strb w9, [x22], #1
3:  strb wzr, [x22]
    mov x0, x21
    LEAVE
5:  tbnz w20, #31, 6f               ; the code of the color
    mov w9, #0xa7c2
    strh w9, [x22], #2
    add w9, w20, #'0'
    cmp w20, #10
    add w10, w20, #('a' - 10)
    csel w9, w9, w10, lo
    strb w9, [x22], #1
6:  ret
; Lshowt(TM*) -> x0 the same of a team, in its color
Lshowt:
    ldr w1, [x0, #TM_COLOR]
    ldr x9, [x0, #TM_TITLE]
    ldr x0, [x9, #CT_TEXT]
    b Lbracket

; ---------------------------------------------------------------- arguments

; Lcstr(x0 name of a word argument) -> x0 the word
Lcstr:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    bl _cx_get
    ldr x0, [x0, #AV_I]
    ldp x29, x30, [sp], #16
    ret
; Lint(x0 name) -> w0
.set Lint, Lcstr

; Lobj(x0 name of the argument) -> x0 OB*. Fails when there is none
Lobj:
    ENTER
    bl Lcstr
    mov x19, x0
    bl _sb_objective
    cbz x0, 1f
    LEAVE
1:  M "arguments.objective.notFound"
    MS x19
    bl _cx_failm
; Lobjw(x0 name) -> x0 OB* of one that commands may write: ObjectiveArgument.getWritableObjective
Lobjw:
    ENTER
    bl Lobj
    ldr w9, [x0, #OB_KIND]
    sub w9, w9, #CK_HEALTH
    cmp w9, #(CK_LEVEL - CK_HEALTH)
    b.ls 1f
    LEAVE
1:  ldr x19, [x0, #OB_NAME]
    M "arguments.objective.readonly"
    MS x19
    bl _cx_failm
; Lteam() -> x0 TM* of "team"
Lteam:
    ENTER
    CSTR x0, "team"
    bl Lcstr
    mov x19, x0
    bl _sb_team
    cbz x0, 1f
    LEAVE
1:  M "team.notFound"
    MS x19
    bl _cx_failm

; Lcomp(x0 AV* of SNBT text, w1 CTK_*) -> x0 CT*, the caller's. The packet form is what _snbt_value writes with an empty
; name, but for the two bytes of its length. A text component has to say something
Lcomp:
    ENTER NW_SIZE + NV_SIZE*2
    mov w20, w1
    ldr x19, [x0, #AV_I]
    cmp w20, #CTK_STYLED
    b.eq 1f
    mov x0, x19                         ; selectors, scores and data in it are put in now, for the source
    mov x1, #0
    bl _comp_text
    cbz x0, 1f
    mov w2, w20
    bl _sb_comp
    LEAVE
1:  mov x0, sp
    bl _nbtw_init
    mov x0, x19
    mov x1, sp
    CSTR x2, ""
    bl _snbt_value
    cbz w0, 8f
    ldp x21, x22, [sp, #NW_BUF]
    ldrb w23, [x21]
    cmp w20, #CTK_STYLED
    b.eq 5f
    cmp w23, #TAG_STRING
    b.eq 5f
    cmp w23, #TAG_LIST
    b.eq 3f
    cmp w23, #TAG_COMPOUND
    b.ne 8f
    add x0, sp, #NW_SIZE
    mov x1, x21
    mov x2, x22
    bl _nbtr_root
    cbz w0, 8f
    ADR x24, Lkinds
2:  ldr x2, [x24], #8
    cbz x2, 8f
    add x0, sp, #NW_SIZE + NV_SIZE
    add x1, sp, #NW_SIZE
    bl _nbtr_get
    cbz w0, 2b
    b 5f
3:  ldr w9, [x21, #4]               ; element type, then how many
    cbz w9, 8f
5:  strb w23, [x21, #2]
    add x0, x21, #2
    sub x1, x22, #2
    mov w2, w20
    bl _sb_comp
    mov x19, x0
    mov x0, sp
    bl _nbtw_free
    mov x0, x19
    LEAVE
8:  mov x0, sp
    bl _nbtw_free
    M "argument.component.invalid"
    MS x19
    bl _cx_failm
.section __DATA,__const
.p2align 3
.macro PS text
    .section __TEXT,__cstring,cstring_literals
Lps\@:  .asciz "\text"
    .section __DATA,__const
    .p2align 3
    .quad Lps\@
.endm
Lkinds:                             ; ComponentSerialization: what a component can be made of
.irp k, text, translate, keybind, score, selector, nbt, object, sprite, player
    PS "\k"
.endr
    .quad 0
.text
; Lcompn(x0 name of the argument) -> x0 CT*
Lcompn:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    bl _cx_get
    mov w1, #CTK_TEXT
    ldp x29, x30, [sp], #16
    b Lcomp
; Lformat(w0 depth of the words blank, fixed, styled) -> x0 CT*, 0 to clear it
Lformat:
    ENTER
    bl _cx_wordat
    ldrb w19, [x0]
    cbz w19, 9f
    G "contents"
    mov w1, #CTK_FIXED
    cbnz x0, 1f
    G "style"
    mov w1, #CTK_STYLED
    cbnz x0, 1f
    mov x0, #0
    mov x1, #0
    mov w2, #CTK_BLANK
    bl _sb_comp
    LEAVE
1:  bl Lcomp
    LEAVE
9:  mov x0, #0
    LEAVE

; ---------------------------------------------------------------- holders

; Lholder(x0 handle, x1 SH *out) -> w0 1, or 0 when it is gone. Game::holder_for
Lholder:
    ENTER KE_SIZE + 48
    mov x19, x1
    mov x20, x0
    mov x1, sp
    bl _cx_view
    cbz w0, 9f
    str x20, [x19, #SH_ENT]
    ADR x21, _sb_me
    ldr w9, [sp, #KE_FLAGS]
    tbnz w9, #0, 1f
    ldp x0, x1, [sp, #KE_UHI]
    add x2, sp, #KE_SIZE
    bl _cx_uuid_text
    add x0, sp, #KE_SIZE
    bl Ldup
    mov x21, x0
1:  str x21, [x19, #SH_NAME]
    mov x0, x20
    bl _cx_name
    uxtw x22, w2
    stp x1, x22, [x19, #SH_VAL]
    mov x0, x21                     ; in a team it is shown with the team's style
    bl _sb_team_of
    cbz x0, 8f
    ldr x1, [x19, #SH_VAL]
    cmp w22, #A_STR
    b.eq 2f
    mov x0, x1
    bl _msg_lang
    cbz x0, 8f
    mov x1, x0
2:  mov x0, x21
    bl _sb_name
    CSTR x1, "\302\247r"           ; what follows it in the message has not its color
    bl _cx_cat
    stp x0, xzr, [x19, #SH_VAL]
8:  mov w0, #1
9:  LEAVE

; Lnamed(x0 cstr as typed, x1 SH *out): a player of that name in any case, an entity with that UUID, or only the name
Lnamed:
    ENTER KE_SIZE + 48
    mov x19, x0
    mov x20, x1
    stp x19, x19, [x20, #SH_NAME]
    stp xzr, xzr, [x20, #SH_TYPE]
    bl _strlen
    mov x21, x0
    mov w22, #0
1:  mov w1, w22
    bl _cx_ent_i
    cbz x0, 9f
    mov x23, x0
    mov x1, sp
    bl _cx_view
    add w22, w22, #1
    cbz w0, 1b
    ADR x24, _sb_me
    ldr w9, [sp, #KE_FLAGS]
    tbnz w9, #0, 2f
    cmp x21, #36                    ; the players come first
    b.ne 9f
    ldp x0, x1, [sp, #KE_UHI]
    add x2, sp, #KE_SIZE
    add x24, sp, #KE_SIZE
    bl _cx_uuid_text
2:  mov x0, x24
    mov x1, x19
    bl _strcasecmp
    cbnz w0, 1b
    mov x0, x23
    mov x1, x20
    bl Lholder
9:  LEAVE

; Lholders(x0 name of the argument, w1 1 = "*" is everybody on the board) -> x0 SH[], w1 at least one
; resolve_holders. The names are copies or _sb_me, so the board may change while they are used
Lholders:
    ENTER 16
    mov w20, w1
    mov x1, x0
    bl _cx_get
    mov x19, x0
    ldr x9, [x19, #AV_S]
    ldrb w9, [x9]
    cmp w9, #'@'
    b.eq 4f
    ldr x19, [x19, #AV_P]
    ldrh w9, [x19]
    cmp w9, #'*'                    ; and nothing after it
    b.eq 1f
    mov x0, #SH_SIZE
    bl _cx_al
    mov x21, x0
    mov x1, x0
    mov x0, x19
    bl Lnamed
    mov x0, x21
    mov w1, #1
    LEAVE
1:  cbz w20, 8f
    mov w0, #SBN_HOLDERS
    mov w1, #SBN_STREAM
    bl Lcount
    cbz w0, 8f
    mov w22, w0
    lsl x0, x0, #5
    bl _cx_al
    mov x21, x0
    mov x23, x0
    str wzr, [sp]
2:  mov w0, #SBN_HOLDERS
    mov w1, #SBN_STREAM
    mov x2, sp
    bl _sb_next
    cbz x0, 3f
    ldr x0, [x0, #HO_WHO]
    bl Ldup
    stp x0, x0, [x23, #SH_NAME]
    add x23, x23, #SH_SIZE
    b 2b
3:  mov x0, x21
    mov w1, w22
    LEAVE
4:  mov x0, x19
    mov w1, #0
    bl _cx_ents
    mov x19, x0
    mov w20, w1
    ubfiz x0, x1, #5, #32
    bl _cx_al
    mov x21, x0
    mov w22, #0
5:  cbz w20, 6f
    ldr x0, [x19], #16
    ubfiz x1, x22, #5, #32
    add x1, x21, x1
    bl Lholder
    add w22, w22, w0
    sub w20, w20, #1
    b 5b
6:  cbz w22, 7f
    mov x0, x21
    mov w1, w22
    LEAVE
7:  FAIL "argument.entity.notfound.entity"
8:  FAIL "argument.scoreHolder.empty"

; Lcount(w0 SBN_*, w1 order) -> w0 how many there are
Lcount:
    ENTER 16
    mov w19, w0
    mov w20, w1
    mov w21, #0
    str wzr, [sp]
1:  mov w0, w19
    mov w1, w20
    mov x2, sp
    bl _sb_next
    cbz x0, 2f
    add w21, w21, #1
    b 1b
2:  mov w0, w21
    LEAVE

; Lset(SH*, OB*, w2 value): ScoreAccess.set. With an objective that keeps names up to date the score takes the holder's
; name; score.s does that for the player
Lset:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x0, [x19, #SH_NAME]
    ADR x9, _sb_me
    cmp x0, x9
    cset w21, eq
    mov w3, w21
    bl _sb_set
    ldr x9, [x19, #SH_ENT]
    ldr w10, [x20, #OB_AUTO]
    cbz x9, 9f
    cbz w10, 9f
    cbnz w21, 9f
    mov x22, x0
    ldp x0, x9, [x19, #SH_VAL]
    cmp w9, #A_KEY
    b.ne 1f
    mov x23, x0
    bl _msg_lang
    cmp x0, #0
    csel x0, x0, x23, ne
1:  bl Ldup
    mov x23, x0                     ; without its codes
    mov x9, x0
    mov x10, x0
2:  ldrb w11, [x9], #1
    cbz w11, 4f
    cmp w11, #0xc2
    b.ne 3f
    ldrb w12, [x9]
    cmp w12, #0xa7
    b.ne 3f
    ldrb w12, [x9, #1]
    cbz w12, 3f
    add x9, x9, #2
    b 2b
3:  strb w11, [x10], #1
    b 2b
4:  strb wzr, [x10]
    mov x0, x23
    bl _sb_literal
    ldr x9, [x22, #SC_DISPLAY]
    str x0, [x22, #SC_DISPLAY]
    mov x0, x9
    bl _sb_comp_free
    bl _sb_touch
9:  LEAVE

; ---------------------------------------------------------------- the tracker

; Ltrack(TK*, SH*, w2 value). Leaf
Ltrack:
    ldp w9, w10, [x0, #TK_TOTAL]
    add w9, w9, w2
    add w10, w10, #1
    stp w9, w10, [x0, #TK_TOTAL]
    str x1, [x0, #TK_LAST]
    cbz w2, 1f
    ldr w9, [x0, #TK_NZ]
    add w9, w9, #1
    str w9, [x0, #TK_NZ]
    str x1, [x0, #TK_NZLAST]
1:  ret
; Lbegin(TK*, w1 1 = count all, x2 key): starts the message key.single or key.multiple
Lbegin:
    ENTER
    mov x19, x0
    ldr w9, [x19, #TK_N]
    ldr w10, [x19, #TK_NZ]
    ldp x11, x12, [x19, #TK_LAST]
    cmp w1, #0
    csel w9, w9, w10, ne
    csel x11, x11, x12, ne
    cmp w9, #1
    csel x11, x11, xzr, eq
    str x11, [x19, #TK_ONE]
    str w9, [x19, #TK_CNT]
    mov x0, x2
    CSTR x1, ".single"
    CSTR x2, ".multiple"
    csel x1, x1, x2, eq
    bl _cx_cat
    bl _cx_msg
    LEAVE
; Lwho(TK*): the message's next argument
Lwho:
    mov x9, x0
    ldr x0, [x9, #TK_ONE]
    ldr w1, [x9, #TK_CNT]
    cbz x0, 1f
    ldp x1, x2, [x0, #SH_VAL]
    b _cx_arg
1:  b _cx_arg_i

; ---------------------------------------------------------------- the entry

.section __DATA,__const
.p2align 3
Ltab:                               ; from C_OBJ_LIST on
    .quad Lobj_list, Lobj_add, Lobj_name, Lobj_render, Lobj_auto, Lobj_format, Lobj_remove, Lobj_slot
    .quad Lsc_list, Lsc_change, Lsc_change, Lsc_change, Lsc_get, Lsc_reset, Lsc_enable, Lsc_name, Lsc_format, Lsc_op
    .quad Ltm_list, Ltm_add, Ltm_remove, Ltm_empty, Ltm_join, Ltm_leave, Ltm_name, Ltm_color, Ltm_flag, Ltm_flag
    .quad Ltm_vis, Ltm_vis, Ltm_vis, Ltm_affix, Ltm_affix, Ltrigger
.if (. - Ltab) != 8*(C_TRIGGER - C_OBJ_LIST + 1)
    .error "Ltab"
.endif
.text
; _sc_run(CX*, w1 C_* as KC_HOOK got it) -> x0 the result, or HOOK_NO when it is not one of these. For C_STORE x0 {cstr
; holder, 0}[], w1 how many. A command that fails does not come back
FN _sc_run
    ENTER
    mov x28, x0
    mov w0, w1                      ; the commands get their number
    cmp w1, #C_STORE
    b.eq 1f
    cmp w1, #C_TEAMMSG
    b.eq 2f
    cmp w1, #C_EXECUTE
    b.eq 3f
    sub w9, w1, #C_OBJ_LIST
    cmp w9, #(C_TRIGGER - C_OBJ_LIST)
    b.hi 9f
    ADR x10, Ltab
    ldr x10, [x10, w9, uxtw #3]
    blr x10
    LEAVE
1:  bl Lstore
    LEAVE
2:  bl Lteammsg
    LEAVE
3:  mov w0, #3
    bl _cx_wordat
    CSTR x1, "score"
    bl _strcmp
    cbnz w0, 9f
    bl Lifscore
    LEAVE
9:  MOV64 x0, HOOK_NO
    LEAVE

; ---------------------------------------------------------------- /scoreboard objectives

; Lnames(w0 SBN_*, w1 order, x2 function(record) -> cstr) -> x0 the names in one text, w1 how many
Lnames:
    ENTER 16
    mov w19, w0
    mov w20, w1
    mov x21, x2
    bl Lcount
    mov w22, w0
    cbz w0, 9f
    ubfiz x0, x0, #3, #32
    bl _cx_al
    mov x23, x0
    mov x24, x0
    str wzr, [sp]
1:  mov w0, w19
    mov w1, w20
    mov x2, sp
    bl _sb_next
    cbz x0, 2f
    blr x21
    str x0, [x24], #8
    b 1b
2:  mov x0, x23
    mov w1, w22
    bl Ljoin
9:  mov w1, w22
    LEAVE
Lrname:                             ; the name of any record
    ldr x0, [x0, #RN_NAME]
    ret

Lobj_list:
    ENTER
    mov w0, #SBN_OBJECTIVES
    mov w1, #SBN_LIST
    adr x2, Lshowo
    bl Lnames
    mov x20, x0
    mov w21, w1
    cbnz w1, 1f
    M "commands.scoreboard.objectives.list.empty"
    OKRET w21
1:  M "commands.scoreboard.objectives.list.success"
    MI w21
    MS x20
    OKRET w21

Lobj_add:
    ENTER
    CSTR x0, "objective"
    bl Lcstr
    mov x20, x0
    bl _sb_objective
    cbnz x0, 8f
    CSTR x0, "criteria"
    bl Lcstr
    mov x21, x0
    mov x22, #0
    G "displayName"
    cbz x0, 1f
    mov w1, #CTK_TEXT
    bl Lcomp
    mov x22, x0
1:  mov x0, x21
    CSTR x1, "health"               ; ObjectiveCriteria.getDefaultRenderType
    bl _strcmp
    cmp w0, #0
    cset w3, eq
    mov x0, x20
    mov x1, x21
    mov x2, x22
    mov w4, #0
    mov x5, #0
    bl _sb_add_objective
    bl Lshowo
    mov x20, x0
    M "commands.scoreboard.objectives.add.success"
    MS x20
Lobjn:                              ; the result: how many there are now
    mov w0, #SBN_OBJECTIVES
    mov w1, #SBN_LIST
    bl Lcount
    OKRET w0
8:  FAIL "commands.scoreboard.objectives.add.duplicate"

; Lsame(CT* or 0, CT* or 0) -> w0 1 when both say the same. Leaf but for memcmp
Lsame:
    cmp x0, x1
    b.eq 1f
    cbz x0, 2f
    cbz x1, 2f
    ldp w9, w10, [x0, #CT_LEN]
    ldp w11, w12, [x1, #CT_LEN]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    b.ne 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x0, #CT_DATA
    add x1, x1, #CT_DATA
    uxtw x2, w9
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret
; Lput(CT **field, CT* new): the old one goes
Lput:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x9, [x0]
    str x1, [x0]
    mov x0, x9
    bl _sb_comp_free
    bl _sb_touch
    ldp x29, x30, [sp], #16
    ret

Lobj_name:
    ENTER
    OBJ "objective"
    mov x20, x0
    CSTR x0, "displayName"
    bl Lcompn
    mov x21, x0
    ldr x1, [x20, #OB_TITLE]
    bl Lsame
    cbnz w0, 1f
    add x0, x20, #OB_TITLE
    mov x1, x21
    bl Lput
    mov x0, x20
    bl Lshowo
    mov x21, x0
    ldr x20, [x20, #OB_NAME]
    M "commands.scoreboard.objectives.modify.displayname"
    MS x20
    MS x21
    OKRET
1:  mov x0, x21                     ; nothing is said
    bl _sb_comp_free
    mov x0, #0
    LEAVE

Lobj_render:
    ENTER
    OBJ "objective"
    mov x20, x0
    mov w0, #6
    bl _cx_wordat
    ldrb w9, [x0]
    cmp w9, #'h'
    cset w21, eq
    ldr w9, [x20, #OB_RENDER]
    cmp w9, w21
    b.eq 1f
    str w21, [x20, #OB_RENDER]
    bl _sb_touch
    mov x0, x20
    bl Lshowo
    mov x20, x0
    M "commands.scoreboard.objectives.modify.rendertype"
    MS x20
    OKRET
1:  mov x0, #0
    LEAVE

Lobj_auto:
    ENTER
    OBJ "objective"
    mov x20, x0
    CSTR x0, "value"
    bl Lint
    cmp x0, #0
    cset w21, ne
    ldr w9, [x20, #OB_AUTO]
    cmp w9, w21
    b.eq 1f
    str w21, [x20, #OB_AUTO]
    bl _sb_touch
    mov x0, x20
    bl Lshowo
    mov x22, x0
    CSTR x0, "commands.scoreboard.objectives.modify.displayAutoUpdate.disable"
    CSTR x9, "commands.scoreboard.objectives.modify.displayAutoUpdate.enable"
    cmp w21, #0
    csel x0, x0, x9, eq
    bl _cx_msg
    ldr x20, [x20, #OB_NAME]
    MS x20
    MS x22
    OKRET
1:  mov x0, #0
    LEAVE

Lobj_format:
    ENTER
    OBJ "objective"
    mov x20, x0
    mov w0, #6
    bl Lformat
    mov x21, x0
    mov x1, x0
    add x0, x20, #OB_FORMAT
    bl Lput
    CSTR x0, "commands.scoreboard.objectives.modify.objectiveFormat.clear"
    CSTR x9, "commands.scoreboard.objectives.modify.objectiveFormat.set"
    cmp x21, #0
    csel x0, x0, x9, eq
    bl _cx_msg
    ldr x20, [x20, #OB_NAME]
    MS x20
    OKRET

Lobj_remove:
    ENTER
    OBJ "objective"
    mov x20, x0
    bl Lshowo
    mov x21, x0
    mov x0, x20
    bl _sb_del_objective
    M "commands.scoreboard.objectives.remove.success"
    MS x21
    b Lobjn

Lobj_slot:
    ENTER
    G "slot"
    ldp x20, x21, [x0, #AV_I]       ; DS_*, the word
    mov w0, w20
    bl _sb_shown
    mov x22, x0
    G "objective"
    cbnz x0, 1f
    cbz x22, 8f
    mov w0, w20
    mov x1, #0
    bl _sb_display
    M "commands.scoreboard.objectives.display.cleared"
    MS x21
    OKRET
1:  OBJ "objective"
    mov x23, x0
    cmp x23, x22
    b.eq 7f
    mov x1, x0
    mov w0, w20
    bl _sb_display
    ldr x9, [x23, #OB_TITLE]
    ldr x23, [x9, #CT_TEXT]
    M "commands.scoreboard.objectives.display.set"
    MS x21
    MS x23
    OKRET
7:  FAIL "commands.scoreboard.objectives.display.alreadySet"
8:  FAIL "commands.scoreboard.objectives.display.alreadyEmpty"

; ---------------------------------------------------------------- /scoreboard players

Lsc_list:
    ENTER 16
    G "target"
    cbnz x0, 2f
    mov w0, #SBN_HOLDERS
    mov w1, #SBN_STREAM
    adr x2, Lrname
    bl Lnames
    mov x20, x0
    mov w21, w1
    cbnz w1, 1f
    M "commands.scoreboard.players.list.empty"
    OKRET w21
1:  M "commands.scoreboard.players.list.success"
    MI w21
    MS x20
    OKRET w21
2:  HOLDERS "target", 0
    mov x20, x0
    ldr x0, [x20, #SH_NAME]
    bl _sb_holder
    mov w21, #0
    mov x22, #0
    cbz x0, 4f
    ldr x22, [x0, #HO_SCORES]
    mov x9, x22
3:  cbz x9, 4f
    add w21, w21, #1
    ldr x9, [x9, #SC_NEXT]
    b 3b
4:  cbnz w21, 5f
    M "commands.scoreboard.players.list.entity.empty"
    MH x20
    OKRET w21
5:  M "commands.scoreboard.players.list.entity.success"
    MH x20
    MI w21
    bl _cx_ok
    str wzr, [sp]                   ; the scores in the order of the objectives
6:  mov w0, #SBN_OBJECTIVES
    mov w1, #SBN_LIST
    mov x2, sp
    bl _sb_next
    cbz x0, 9f
    mov x23, x0
    mov x1, x0
    ldr x0, [x20, #SH_NAME]
    bl _sb_score
    cbz x0, 6b
    ldr w24, [x0, #SC_VALUE]
    mov x0, x23
    bl Lshowo
    mov x23, x0
    M "commands.scoreboard.players.list.entity.entry"
    MS x23
    MI w24
    bl _cx_ok
    b 6b
9:  mov w0, w21
    LEAVE

Lsc_get:
    ENTER
    HOLDERS "target", 0
    mov x20, x0
    OBJ "objective"
    mov x21, x0
    mov x1, x0
    ldr x0, [x20, #SH_NAME]
    bl _sb_score
    cbz x0, 1f
    ldr w22, [x0, #SC_VALUE]
    mov x0, x21
    bl Lshowo
    mov x21, x0
    M "commands.scoreboard.players.get.success"
    MH x20
    MI w22
    MS x21
    OKRET w22
1:  ldr x21, [x21, #OB_NAME]
    M "commands.scoreboard.players.get.null"
    MS x21
    MH x20
    bl _cx_failm

; set, add, remove (w0 C_*)
Lsc_change:
    ENTER TK_SIZE
    TKNEW
    mov w19, w0
    HOLDERS "targets", 1
    mov x20, x0
    mov w21, w1
    CSTR x0, "objective"
    bl Lobjw
    mov x22, x0
    CSTR x0, "score"
    bl Lint
    mov w23, w0
1:  mov w24, w23
    cmp w19, #C_SC_SET
    b.eq 2f
    ldr x0, [x20, #SH_NAME]
    mov x1, x22
    bl _sb_score_new
    ldr w9, [x0, #SC_VALUE]
    add w24, w9, w23
    sub w10, w9, w23
    cmp w19, #C_SC_ADD
    csel w24, w24, w10, eq
2:  mov x0, x20
    mov x1, x22
    mov w2, w24
    bl Lset
    mov x0, sp
    mov x1, x20
    mov w2, w24
    bl Ltrack
    add x20, x20, #SH_SIZE
    subs w21, w21, #1
    b.ne 1b
    mov x0, x22
    bl Lshowo
    mov x22, x0
    cmp w19, #C_SC_SET
    b.ne 3f
    MT "commands.scoreboard.players.set.success", 0
    MS x22
    MWHO
    MI w23
    b 5f
3:  cmp w19, #C_SC_ADD
    b.eq 4f
    MT "commands.scoreboard.players.remove.success", 1
    b 41f
4:  MT "commands.scoreboard.players.add.success", 1
41: MI w23
    MS x22
    MWHO
    ldr x9, [sp, #TK_ONE]
    cbz x9, 5f
    ldr w20, [sp, #TK_TOTAL]
    MI w20
5:  ldr w20, [sp, #TK_TOTAL]
    OKRET w20

Lsc_reset:
    ENTER TK_SIZE
    TKNEW
    HOLDERS "targets", 1
    mov x20, x0
    mov w21, w1
    mov x22, #0
    G "objective"
    cbz x0, 1f
    OBJ "objective"
    mov x22, x0
1:  ldr x0, [x20, #SH_NAME]
    mov x1, x22
    bl _sb_unscore
    mov x0, sp
    mov x1, x20
    mov w2, #1
    bl Ltrack
    add x20, x20, #SH_SIZE
    subs w21, w21, #1
    b.ne 1b
    cbz x22, 2f
    mov x0, x22
    bl Lshowo
    mov x22, x0
    MT "commands.scoreboard.players.reset.specific", 0
    MS x22
    b 3f
2:  MT "commands.scoreboard.players.reset.all", 0
3:  MWHO
    ldr w20, [sp, #TK_TOTAL]
    OKRET w20

Lsc_enable:
    ENTER TK_SIZE
    TKNEW
    HOLDERS "targets", 1
    mov x20, x0
    mov w21, w1
    OBJ "objective"
    mov x22, x0
    ldr w9, [x22, #OB_KIND]
    cmp w9, #CK_TRIGGER
    b.ne 8f
1:  ldr x0, [x20, #SH_NAME]
    mov x1, x22
    bl _sb_score_new
    ldr w9, [x0, #SC_LOCKED]
    cbz w9, 2f
    str wzr, [x0, #SC_LOCKED]
    bl _sb_touch
    mov x0, sp
    mov x1, x20
    mov w2, #1
    bl Ltrack
2:  add x20, x20, #SH_SIZE
    subs w21, w21, #1
    b.ne 1b
    ldr w9, [sp, #TK_NZ]
    cbz w9, 9f
    mov x0, x22
    bl Lshowo
    mov x22, x0
    MT "commands.scoreboard.players.enable.success", 0
    MS x22
    MWHO
    ldr w20, [sp, #TK_TOTAL]
    OKRET w20
8:  FAIL "commands.scoreboard.players.enable.invalid"
9:  FAIL "commands.scoreboard.players.enable.failed"

; the name shown for a score, or its number format
Lsc_name:
Lsc_format:
    ENTER TK_SIZE + 16
    TKNEW
    mov w19, w0
    HOLDERS "targets", 1
    mov x20, x0
    mov w21, w1
    OBJ "objective"
    mov x22, x0
    str xzr, [sp, #TK_SIZE]         ; the new name as text, 0 none
1:  mov x23, #0                     ; every score gets its own copy
    cmp w19, #C_SC_FORMAT
    b.eq 2f
    G "name"                        ; without the argument this finds the word "name", which has no value
    ldr x9, [x0, #AV_I]
    cbz x9, 3f
    mov w1, #CTK_TEXT
    bl Lcomp
    mov x23, x0
    ldr x0, [x0, #CT_TEXT]
    bl Ldup
    b 21f
2:  mov w0, #7
    bl Lformat
    mov x23, x0
21: str x0, [sp, #TK_SIZE]
3:  ldr x0, [x20, #SH_NAME]
    mov x1, x22
    bl _sb_score_new
    add x9, x0, #SC_DISPLAY
    add x10, x0, #SC_FORMAT
    cmp w19, #C_SC_FORMAT
    csel x0, x10, x9, eq
    mov x1, x23
    bl Lput
    mov x0, sp
    mov x1, x20
    mov w2, #1
    bl Ltrack
    add x20, x20, #SH_SIZE
    subs w21, w21, #1
    b.ne 1b
    mov x0, x22
    bl Lshowo
    mov x22, x0
    ldr x23, [sp, #TK_SIZE]
    cmp w19, #C_SC_FORMAT
    b.eq 5f
    cbz x23, 4f
    MT "commands.scoreboard.players.display.name.set.success", 0
    MS x23
    b 7f
4:  MT "commands.scoreboard.players.display.name.clear.success", 0
    b 7f
5:  cbz x23, 6f
    MT "commands.scoreboard.players.display.numberFormat.set.success", 0
    b 7f
6:  MT "commands.scoreboard.players.display.numberFormat.clear.success", 0
7:  MWHO
    MS x22
    ldr w20, [sp, #TK_TOTAL]
    OKRET w20

; operation: each target with each source. x19 targets, w20 how many, x21 objective, x22 sources, w23 how many, x24
; their objective, w25 the operation as T_OP counts them, x26, w27 where we are
Lsc_op:
    ENTER TK_SIZE + 16
    TKNEW
    HOLDERS "targets", 1
    mov x19, x0
    mov w20, w1
    CSTR x0, "targetObjective"
    bl Lobjw
    mov x21, x0
    CSTR x0, "operation"
    bl Lint
    mov w25, w0
    HOLDERS "source", 1
    mov x22, x0
    mov w23, w1
    OBJ "sourceObjective"
    mov x24, x0
1:  mov x26, x22
    mov w27, w23
2:  ldr x0, [x26, #SH_NAME]
    mov x1, x24
    bl _sb_score_new
    ldr w9, [x0, #SC_VALUE]
    str w9, [sp, #TK_SIZE]
    ldr x0, [x19, #SH_NAME]
    mov x1, x21
    bl _sb_score_new
    ldr w0, [x0, #SC_VALUE]
    ldr w1, [sp, #TK_SIZE]
    str w0, [sp, #TK_SIZE]          ; what the target had: the source's new value after ><
    mov w2, w25
    bl Lapply
    cbz w1, 8f
    mov w2, w0
    mov x0, x19
    mov x1, x21
    bl Lset
    cmp w25, #8
    b.ne 4f
    ldr w9, [x24, #OB_KIND]         ; the target is written by now; vanilla throws something that is no command error
    sub w9, w9, #CK_HEALTH
    cmp w9, #(CK_LEVEL - CK_HEALTH)
    b.ls 9f
    ldr x0, [x26, #SH_NAME]
    mov x1, x24
    ldr w2, [sp, #TK_SIZE]
    mov w3, #0
    bl _sb_set
4:  add x26, x26, #SH_SIZE
    subs w27, w27, #1
    b.ne 2b
    ldr x0, [x19, #SH_NAME]
    mov x1, x21
    bl _sb_score_new
    ldr w2, [x0, #SC_VALUE]
    mov x0, sp
    mov x1, x19
    bl Ltrack
    add x19, x19, #SH_SIZE
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    bl Lshowo
    mov x21, x0
    MT "commands.scoreboard.players.operation.success", 1
    MS x21
    MWHO
    ldr w20, [sp, #TK_TOTAL]
    ldr x9, [sp, #TK_ONE]
    cbz x9, 5f
    MI w20
5:  OKRET w20
8:  FAIL "arguments.operation.div0"
9:  FAIL "command.failed"

; Lapply(w0 target, w1 source, w2 operation) -> w0 the target's new value, w1 0 for a division by 0. apply_operation:
; / and % round down. Leaf
Lapply:
    mov w9, w1
    mov w1, #1
    cmp w2, #4
    b.eq 4f
    cmp w2, #5
    b.eq 4f
    cbz w2, 7f                      ; =
    cmp w2, #8                      ; ><
    b.eq 7f
    cmp w2, #1
    b.eq 1f
    cmp w2, #2
    b.eq 2f
    cmp w2, #3
    b.eq 3f
    cmp w0, w9                      ; < the smaller, > the bigger
    csel w10, w0, w9, lt
    csel w11, w0, w9, gt
    cmp w2, #6
    csel w0, w10, w11, eq
    ret
1:  add w0, w0, w9
    ret
2:  sub w0, w0, w9
    ret
3:  mul w0, w0, w9
    ret
4:  cbz w9, 8f
    sdiv w10, w0, w9
    msub w11, w10, w9, w0           ; the remainder has the sign of the target
    eor w12, w11, w9
    lsr w12, w12, #31
    cmp w11, #0
    csel w12, w12, wzr, ne          ; 1 = one further down
    cmp w2, #4
    b.ne 5f
    sub w0, w10, w12
    ret
5:  cmp w12, #0
    csel w12, w9, wzr, ne
    add w0, w11, w12
    ret
7:  mov w0, w9
    ret
8:  mov w1, #0
    ret

; ---------------------------------------------------------------- /team

Ltm_list:
    ENTER
    G "team"
    cbnz x0, 2f
    mov w0, #SBN_TEAMS
    mov w1, #SBN_LIST
    adr x2, Lshowt
    bl Lnames
    mov x20, x0
    mov w21, w1
    cbnz w1, 1f
    M "commands.team.list.teams.empty"
    OKRET w21
1:  M "commands.team.list.teams.success"
    MI w21
    MS x20
    OKRET w21
2:  TEAM
    mov x20, x0
    ldr w21, [x20, #TM_N]
    bl Lshowt
    mov x22, x0
    cbnz w21, 3f
    M "commands.team.list.members.empty"
    MS x22
    OKRET w21
3:  mov x0, x20
    bl Lmembers
    mov x23, x0
    mov w1, w21                     ; format_names: sorted, green
    mov x2, #8
    adr x3, Lcmpstr
    bl _qsort
    mov w24, #0
4:  ldr x0, [x23, w24, uxtw #3]
    CSTR x1, "\302\247r"
    bl _cx_cat
    mov x1, x0
    CSTR x0, "\302\247a"
    bl _cx_cat
    str x0, [x23, w24, uxtw #3]
    add w24, w24, #1
    cmp w24, w21
    b.lo 4b
    mov x0, x23
    mov w1, w21
    bl Ljoin
    mov x23, x0
    M "commands.team.list.members.success"
    MS x22
    MI w21
    MS x23
    OKRET w21
Lcmpstr:
    ldr x0, [x0]
    ldr x1, [x1]
    b _strcmp
; Lmembers(TM*) -> x0 cstr[TM_N], copies of the names
Lmembers:
    ENTER
    mov x19, x0
    ldr w0, [x19, #TM_N]
    lsl x0, x0, #3
    bl _cx_al
    mov x20, x0
    mov x21, x0
    mov x22, #0
1:  mov x0, x19
    mov x1, x22
    bl _sb_member
    cbz x0, 2f
    mov x22, x0
    ldr x0, [x0, #MB_WHO]
    bl Ldup
    str x0, [x21], #8
    b 1b
2:  mov x0, x20
    LEAVE

Ltm_add:
    ENTER
    CSTR x0, "team"
    bl Lcstr
    mov x20, x0
    bl _sb_team
    cbnz x0, 8f
    mov x21, #0
    G "displayName"
    cbz x0, 1f
    mov w1, #CTK_TEXT
    bl Lcomp
    mov x21, x0
1:  mov x0, x20
    bl _sb_add_team
    mov x20, x0
    cbz x21, 2f
    add x0, x20, #TM_TITLE
    mov x1, x21
    bl Lput
2:  mov x0, x20
    bl Lshowt
    mov x20, x0
    M "commands.team.add.success"
    MS x20
Lteamn:                             ; the result: how many there are now
    mov w0, #SBN_TEAMS
    mov w1, #SBN_LIST
    bl Lcount
    OKRET w0
8:  FAIL "commands.team.add.duplicate"

Ltm_remove:
    ENTER
    TEAM
    mov x20, x0
    bl Lshowt
    mov x21, x0
    mov x0, x20
    bl _sb_del_team
    M "commands.team.remove.success"
    MS x21
    b Lteamn

Ltm_empty:
    ENTER
    TEAM
    mov x20, x0
    ldr w21, [x20, #TM_N]
    cbz w21, 8f
    bl Lmembers
    mov x22, x0
    mov w23, #0
1:  ldr x0, [x22, w23, uxtw #3]
    bl _sb_leave
    add w23, w23, #1
    cmp w23, w21
    b.lo 1b
    mov x0, x20
    bl Lshowt
    mov x20, x0
    M "commands.team.empty.success"
    MI w21
    MS x20
    OKRET w21
8:  FAIL "commands.team.empty.unchanged"

; Lagain(SH*): what it is called now that its team is another
Lagain:
    mov x1, x0
    ldr x0, [x1, #SH_ENT]
    cbnz x0, Lholder
    ret

Ltm_join:
    ENTER TK_SIZE + SH_SIZE
    TKNEW
    TEAM
    mov x22, x0
    G "members"
    cbz x0, 1f
    HOLDERS "members", 1
    mov x20, x0
    mov w21, w1
    b 2f
1:  mov w0, #0                      ; who runs it
    bl _cx_src
    add x1, sp, #TK_SIZE
    bl Lholder
    add x20, sp, #TK_SIZE
    mov w21, #1
2:  ldr x0, [x20, #SH_NAME]
    mov x1, x22
    bl _sb_join
    mov x0, x20
    bl Lagain
    mov x0, sp
    mov x1, x20
    mov w2, #1
    bl Ltrack
    add x20, x20, #SH_SIZE
    subs w21, w21, #1
    b.ne 2b
    mov x0, x22
    bl Lshowt
    mov x22, x0
    MT "commands.team.join.success", 0
    MWHO
    MS x22
    ldr w20, [sp, #TK_TOTAL]
    OKRET w20

Ltm_leave:
    ENTER TK_SIZE
    TKNEW
    HOLDERS "members", 1
    mov x20, x0
    mov w21, w1
1:  ldr x0, [x20, #SH_NAME]
    bl _sb_leave
    mov w22, w0
    mov x0, x20
    bl Lagain
    mov x0, sp
    mov x1, x20
    mov w2, w22
    bl Ltrack
    add x20, x20, #SH_SIZE
    subs w21, w21, #1
    b.ne 1b
    MT "commands.team.leave.success", 0
    MWHO
    ldr w20, [sp, #TK_TOTAL]
    OKRET w20

Ltm_name:
    ENTER
    TEAM
    mov x20, x0
    CSTR x0, "displayName"
    bl Lcompn
    mov x21, x0
    ldr x1, [x20, #TM_TITLE]
    bl Lsame
    cbnz w0, 8f
    add x0, x20, #TM_TITLE
    mov x1, x21
    bl Lput
    mov x0, x20
    bl Lshowt
    mov x20, x0
    M "commands.team.option.name.success"
    MS x20
    OKRET
8:  mov x0, x21
    bl _sb_comp_free
    FAIL "commands.team.option.name.unchanged"

Ltm_color:
    ENTER
    TEAM
    mov x20, x0
    mov w21, #-1
    mov x22, #0
    G "value"
    cbz x0, 1f
    ldp x21, x22, [x0, #AV_I]
1:  ldr w9, [x20, #TM_COLOR]
    cmp w9, w21
    b.eq 8f
    str w21, [x20, #TM_COLOR]
    bl _sb_touch
    mov x0, x20
    bl Lshowt
    mov x20, x0
    cbz x22, 2f
    M "commands.team.option.color.success"
    MS x20
    MS x22
    OKRET
2:  M "commands.team.option.color.clear.success"
    MS x20
    OKRET
8:  FAIL "commands.team.option.color.unchanged"

; friendlyFire and seeFriendlyInvisibles
Ltm_flag:
    ENTER
    mov w19, w0
    TEAM
    mov x20, x0
    CSTR x0, "allowed"
    bl Lint
    cmp x0, #0
    cset w21, ne
    cmp w19, #C_TM_FIRE
    mov w22, #TMO_FRIENDLYFIRE
    mov w9, #TMO_SEEINVISIBLE
    csel w22, w22, w9, eq
    CSTR x23, "commands.team.option.friendlyfire"
    CSTR x9, "commands.team.option.seeFriendlyInvisibles"
    csel x23, x23, x9, eq
    ldr w9, [x20, #TM_OPT]
    tst w9, w22
    cset w10, ne
    cmp w10, w21
    b.eq 8f
    eor w9, w9, w22
    str w9, [x20, #TM_OPT]
    bl _sb_touch
    CSTR x1, ".disabled"
    CSTR x9, ".enabled"
    cmp w21, #0
    csel x1, x1, x9, eq
    mov x0, x23
    bl _cx_cat
    mov x23, x0
    mov x0, x20
    bl Lshowt
    mov x20, x0
    mov x0, x23
    bl _cx_msg
    MS x20
    OKRET
8:  CSTR x1, ".alreadyDisabled"
    CSTR x9, ".alreadyEnabled"
    cmp w21, #0
    csel x1, x1, x9, eq
    mov x0, x23
    bl _cx_cat
    bl _cx_failk

; nametagVisibility, deathMessageVisibility, collisionRule
.section __DATA,__const
.p2align 3
Lvtab:                              ; names, key of the option, key of the value
    .quad _sb_vis_names
    PS "commands.team.option.nametagVisibility"
    PS "team.visibility."
    .quad TM_VIS
    .quad _sb_vis_names
    PS "commands.team.option.deathMessageVisibility"
    PS "team.visibility."
    .quad TM_DVIS
    .quad _sb_coll_names
    PS "commands.team.option.collisionRule"
    PS "team.collision."
    .quad TM_COLL
.text
Ltm_vis:
    ENTER
    ADR x19, Lvtab
    sub w9, w0, #C_TM_VIS
    ubfiz x9, x9, #5, #32
    add x19, x19, x9
    TEAM
    mov x20, x0
    mov w0, #5
    bl _cx_wordat
    mov x21, x0
    ldr x1, [x19]
    bl _sb_index
    ldr x9, [x19, #24]
    ldr w10, [x20, x9]
    cmp w10, w0
    b.eq 8f
    str w0, [x20, x9]
    bl _sb_touch
    ldr x0, [x19, #16]
    mov x1, x21
    bl _cx_cat
    mov x21, x0
    mov x0, x20
    bl Lshowt
    mov x20, x0
    ldr x0, [x19, #8]
    CSTR x1, ".success"
    bl _cx_cat
    bl _cx_msg
    MS x20
    MK x21
    OKRET
8:  ldr x0, [x19, #8]
    CSTR x1, ".unchanged"
    bl _cx_cat
    bl _cx_failk

; prefix and suffix. The only ones whose result is 1
Ltm_affix:
    ENTER
    mov w19, w0
    TEAM
    mov x20, x0
    CSTR x0, "prefix"
    CSTR x9, "suffix"
    cmp w19, #C_TM_PREFIX
    csel x0, x0, x9, eq
    bl Lcompn
    mov x21, x0
    add x9, x20, #TM_PREFIX
    add x10, x20, #TM_SUFFIX
    cmp w19, #C_TM_PREFIX
    csel x0, x9, x10, eq
    mov x1, x21
    bl Lput
    CSTR x0, "commands.team.option.prefix.success"
    CSTR x9, "commands.team.option.suffix.success"
    cmp w19, #C_TM_PREFIX
    csel x0, x0, x9, eq
    bl _cx_msg
    ldr x21, [x21, #CT_TEXT]
    MS x21
    mov w20, #1
    OKRET w20

; ---------------------------------------------------------------- /trigger

Ltrigger:
    ENTER
    mov w0, #1                      ; players only
    bl _cx_src
    ADR x20, _sb_me
    OBJ "objective"
    mov x21, x0
    ldr w9, [x21, #OB_KIND]
    cmp w9, #CK_TRIGGER
    b.ne 7f
    mov x0, x20
    mov x1, x21
    bl _sb_score
    cbz x0, 8f
    mov x22, x0
    ldr w9, [x22, #SC_LOCKED]
    cbnz w9, 8f
    mov w9, #1
    str w9, [x22, #SC_LOCKED]
    mov w23, #1
    G "value"
    cbz x0, 1f
    ldr w23, [x0, #AV_I]
1:  mov w0, #3
    bl _cx_wordat
    ldrb w24, [x0]                  ; 's' set, 'a' add, 0 one more
    ldr w9, [x22, #SC_VALUE]
    add w25, w9, w23
    cmp w24, #'s'
    csel w25, w23, w25, eq
    mov x0, x20
    mov x1, x21
    mov w2, w25
    mov w3, #1
    bl _sb_set
    mov x0, x21
    bl Lshowo
    mov x21, x0
    cbz w24, 3f
    CSTR x0, "commands.trigger.add.success"
    CSTR x9, "commands.trigger.set.success"
    cmp w24, #'s'
    csel x0, x9, x0, eq
    bl _cx_msg
    MS x21
    MI w23
    OKRET w25
3:  M "commands.trigger.simple.success"
    MS x21
    OKRET w25
7:  FAIL "commands.trigger.failed.invalid"
8:  FAIL "commands.trigger.failed.unprimed"

; ---------------------------------------------------------------- /teammsg

; TeamMsgCommand: the sender, when it is a player, and every player of its team hear it. -> how many
Lteammsg:
    ENTER SH_SIZE + KE_SIZE
    mov w0, #0
    bl _cx_src
    mov x19, x0
    mov x1, sp
    bl Lholder
    ldr x0, [sp, #SH_NAME]
    bl _sb_team_of
    cbz x0, 8f
    mov x20, x0
    bl Lshowt
    mov x21, x0
    CSTR x0, "message"
    bl Lcstr
    bl _cx_message
    mov x22, x0
    mov w23, #0
    mov w24, #0
1:  mov w1, w24
    bl _cx_ent_i
    cbz x0, 9f
    mov x25, x0
    add w24, w24, #1
    add x1, sp, #SH_SIZE
    bl _cx_view
    cbz w0, 1b
    ldr w9, [sp, #SH_SIZE + KE_FLAGS]
    tbz w9, #0, 9f
    CSTR x26, "chat.type.team.sent"
    cmp x25, x19
    b.eq 2f
    CSTR x26, "chat.type.team.text"
    ADR x0, _sb_me
    bl _sb_team_of
    cmp x0, x20
    b.ne 1b
2:  mov x0, x26
    bl _cx_msg
    MS x21
    mov x9, sp
    MH x9
    MS x22
    mov x1, x25
    ldr x2, [x28, #CX_MSG]
    mov w3, #SAY_TO
    bl _cx_say
    add w23, w23, #1
    b 1b
8:  FAIL "commands.teammsg.failed.noteam"
9:  mov w0, w23
    LEAVE

; ---------------------------------------------------------------- execute

; "execute store ... score <targets> <objective>": store_source. The names are taken now
Lstore:
    ENTER
    HOLDERS "targets", 1
    mov x20, x0
    mov w21, w1
    OBJ "objective"
    ubfiz x0, x21, #4, #32
    bl _cx_al
    mov x22, x0
    mov w9, w21
1:  ldr x10, [x20], #SH_SIZE
    stp x10, xzr, [x0], #16
    subs w9, w9, #1
    b.ne 1b
    mov x0, x22
    mov w1, w21
    LEAVE
; _sc_store(const QA*) -> x0 1: K_SCORE. An objective that is gone by now is passed over
FN _sc_store
    ENTER
    mov x19, x0
    ldr x0, [x19, #QA_R]
    bl _sb_objective
    cbz x0, 9f
    mov x1, x0
    ldr x0, [x19, #QA_S]
    ldr w2, [x19, #QA_A]
    mov w3, #0
    bl _sb_set
9:  mov x0, #1
    LEAVE

; "execute if score": condition_score -> x0 1 or 0
Lifscore:
    ENTER
    HOLDERS "target", 0
    mov x20, x0
    OBJ "targetObjective"
    mov x21, x0
    G "range"
    mov x22, x0
    cbnz x0, 1f
    HOLDERS "source", 0
    mov x23, x0
    OBJ "sourceObjective"
    mov x24, x0
1:  ldr x0, [x20, #SH_NAME]
    mov x1, x21
    bl _sb_score
    cbz x0, 9f
    ldr w20, [x0, #SC_VALUE]
    cbz x22, 2f
    sxtw x0, w20
    add x1, x22, #AV_X
    bl Linside
    LEAVE
2:  ldr x0, [x23, #SH_NAME]
    mov x1, x24
    bl _sb_score
    cbz x0, 9f
    ldr w21, [x0, #SC_VALUE]
    mov w0, #6
    bl _cx_wordat
    ldrb w9, [x0]
    ldrb w10, [x0, #1]
    cmp w10, #'='                   ; <= and >=
    cset w11, eq
    cmp w9, #'='
    csinc w11, w11, wzr, ne
    cmp w20, w21
    csel w0, w11, wzr, eq
    b.eq 8f
    cset w10, lt
    cmp w9, #'<'
    csel w0, w10, wzr, eq
    b.eq 8f
    eor w10, w10, #1
    cmp w9, #'>'
    csel w0, w10, wzr, eq
8:  LEAVE
9:  mov x0, #0
    LEAVE
; Linside(x0 value, x1 bounds as Lbounds writes them) -> w0 1. Leaf
Linside:
    ldp x9, x10, [x1]
    ldp w11, w12, [x1, #16]
    cbz w11, 1f
    cmp x0, x9
    b.lt 3f
1:  cbz w12, 2f
    cmp x0, x10
    b.gt 3f
2:  mov w0, #1
    ret
3:  mov w0, #0
    ret

; ---------------------------------------------------------------- selectors

; _sc_test(cstr who, const SF*) -> w0 1: team= ("" = in none) and one entry of scores={}. For KC_TEST
FN _sc_test
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x20, #SF_KIND]
    cmp w9, #O_TEAM
    b.ne 2f
    bl _sb_team_of
    ldr x1, [x20, #SF_STR]
    cbz x0, 1f
    ldr x0, [x0, #TM_NAME]
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
1:  ldrb w9, [x1]
    cmp w9, #0
    cset w0, eq
    LEAVE
2:  ldr x0, [x20, #SF_STR]
    bl _sb_objective
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    bl _sb_score
    cbz x0, 9f
    ldrsw x0, [x0, #SC_VALUE]
    add x1, x20, #32
    bl Linside
    LEAVE
9:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- suggestions

; _sc_list(CX*, w1 L_*, w2 i) -> cstr or 0 past the end: KC_LIST for L_OBJECTIVES, L_TEAMS, L_TRIGGERS, L_ENABLE and
; L_CRITERIA. command.s sorts them
FN _sc_list
    ENTER 16
    mov x28, x0
    mov w19, w1
    mov w20, w2
    cmp w19, #L_CRITERIA
    b.eq Lcriteria
    mov w21, #SBN_OBJECTIVES
    mov w22, #SBN_LIST
    cmp w19, #L_TEAMS
    b.ne 1f
    mov w21, #SBN_TEAMS
    mov w22, #SBN_STREAM
1:  str wzr, [sp]
2:  mov w0, w21
    mov w1, w22
    mov x2, sp
    bl _sb_next
    cbz x0, 9f
    mov x23, x0
    cmp w19, #L_TRIGGERS
    b.lo 4f
    cmp w19, #L_ENABLE
    b.hi 4f
    ldr w9, [x23, #OB_KIND]
    cmp w9, #CK_TRIGGER
    b.ne 2b
    cmp w19, #L_ENABLE
    b.eq 3f
    ADR x0, _sb_me                  ; those the player may trigger
    mov x1, x23
    bl Llocked
    cbnz w0, 2b
    b 4f
3:  mov x0, x23
    bl Lcanenable
    cbz w0, 2b
4:  subs w20, w20, #1
    b.pl 2b
    ldr x0, [x23, #RN_NAME]
9:  LEAVE
; Llocked(cstr who, OB*) -> w0 1 when it has no score there or a locked one
Llocked:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _sb_score
    mov w9, #1
    cbz x0, 1f
    ldr w9, [x0, #SC_LOCKED]
1:  mov w0, w9
    ldp x29, x30, [sp], #16
    ret
; Lcanenable(OB*) -> w0 1 when one of the "targets" of the line could be enabled for it. Suggests::EnableTriggers
Lcanenable:
    ENTER 16
    mov x19, x0
    mov x0, x28
    CSTR x1, "targets"
    bl _cmd_arg
    ADR x20, _sb_me
    cbz x0, 3f
    ldr x9, [x0, #AV_S]
    ldrb w9, [x9]
    cmp w9, #'@'                    ; a selector: the players
    b.eq 3f
    ldr x20, [x0, #AV_P]
    ldrh w9, [x20]
    cmp w9, #'*'
    b.ne 3f
    str wzr, [sp]
1:  mov w0, #SBN_HOLDERS
    mov w1, #SBN_STREAM
    mov x2, sp
    bl _sb_next
    cbz x0, 9f
    ldr x0, [x0, #HO_WHO]
    mov x1, x19
    bl Llocked
    cbz w0, 1b
    LEAVE
3:  mov x0, x20
    mov x1, x19
    bl Llocked
9:  LEAVE

; the i-th criterion (w20): the plain ones, two per color, then the statistics by kind
Lcriteria:
    ADR x21, _sb_crit_names
1:  ldr x0, [x21], #8               ; past the plain ones
    cbz x0, 2f
    subs w20, w20, #1
    b.pl 1b
    LEAVE
2:  cmp w20, #32
    b.hs 3f
    ADR x9, _sb_color_names
    lsr w10, w20, #1
    ldr x1, [x9, w10, uxtw #3]
    CSTR x0, "teamkill."
    CSTR x9, "killedByTeam."
    tst w20, #1
    csel x0, x0, x9, eq
    bl _cx_cat
    LEAVE
3:  sub w20, w20, #32
    mov w21, #0                     ; SBT_*
4:  cmp w21, #SBT_CUSTOM
    b.eq 7f
    mov w0, #SEC_BLOCKS
    cbz w21, 5f
    mov w0, #SEC_ITEMS
    cmp w21, #SBT_KILLED
    b.lo 5f
    mov w0, #SEC_ENTTYPES
5:  mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    lsr x9, x9, #6                  ; all three have records of 64 bytes with the name first
    cmp w20, w9
    b.lo 6f
    sub w20, w20, w9
    add w21, w21, #1
    b 4b
.if BK_SIZE != 64 || IT_SIZE != 64 || ET_SIZE != 64 || BK_NAME || IT_NAME || ET_NAME
    .error "record sizes"
.endif
6:  lsl x9, x20, #6
    ldr w0, [x0, x9]
    bl _pack_str
    bl Ldup
    mov x22, x0
    mov w1, #':'
    bl _strchr
    mov w9, #'.'
    strb w9, [x0]
    b 8f
7:  ADR x9, _sb_custom_names
71: ldr x1, [x9], #8
    cbz x1, 9f
    subs w20, w20, #1
    b.pl 71b
    CSTR x0, "minecraft."
    bl _cx_cat
    mov x22, x0
8:  ADR x9, _sb_stat_names          ; Stat.buildName
    ldr x1, [x9, w21, uxtw #3]
    CSTR x0, "minecraft."
    bl _cx_cat
    CSTR x1, ":"
    bl _cx_cat
    mov x1, x22
    bl _cx_cat
    LEAVE
9:  mov x0, #0
    LEAVE

; _sc_criterion(cstr) -> x0 its canonical name for the moment, or 0: K_CRITERION
FN _sc_criterion
    ENTER
    mov x19, x0
    bl _strlen
    cmp x0, #(CRITCAP - 32)
    b.hs 8f
    mov x0, x19
    ADR x1, sc_crit
    bl _sb_criterion
    tbnz w0, #31, 8f
    ADR x0, sc_crit
    LEAVE
8:  mov x0, #0
    LEAVE
.zerofill __DATA,__bss,sc_crit,CRITCAP,3
