; scorecmd.s with command.s and score.s: whole command lines, what they say and give. H = the case is from
; reference/horizon horizon-client/src/scoreboard_cmd_tests.rs; the rest was worked out by hand from the Rust source.
; What is expected was written before the code ran.
;   tools/t.sh scorecmd command score options jmath nbt netbuf snbt pack
; Needs build/pack/26.4.1.pack (statistics and the texts of names).
;
; The world: 1 the player "Player", who types; 2 a zombie with UUID 00000000-0000-0002-0000-000000000003. A row is a line
; and what must follow: "ok:key(arguments)" feedback, "err:" errors, "N>" a message for entity N, then "=result" or "!".
; "?" = not looked at. The rows go on from each other's board.
.include "test.inc"
.include "parity.inc"
.include "command.inc"
.include "score.inc"

.zerofill __DATA,__bss,Lkc,KC_OP + 8*K_N,3
.zerofill __DATA,__bss,Lsrc,CS_SIZE,3
.zerofill __DATA,__bss,Lrules,400,3
.zerofill __DATA,__bss,Lkes,KE_SIZE*3,3
.zerofill __DATA,__bss,Llog,65536,3
.zerofill __DATA,__bss,Llogp,8,3
.zerofill __DATA,__bss,Lcx,8,3
.zerofill __DATA,__bss,Lsbl,SBL_SIZE*SBL_MAX,3
.zerofill __DATA,__bss,file,8,3
.zerofill __DATA,__bss,filelen,8,3
.text
.p2align 2
.macro SHOW fmt, a=xzr, b=xzr, c=xzr
    stp \a, \b, [sp, #-32]!
    str \c, [sp, #16]
    CSTR x0, "\fmt"
    bl _printf
    add sp, sp, #32
.endm
; the neighbours of score.s
FN _vit_attr
    fmov d0, #7.5
    ret
FN _save_dat_write                      ; the file in memory
    ENTER
    mov x19, x1
    ldr x0, [x19, #8]
    bl _rt_alloc
    ADR x9, file
    str x0, [x9]
    ldp x1, x2, [x19]
    ADR x9, filelen
    str x2, [x9]
    bl _memcpy
    mov w0, #0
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

; ---- the log
.macro LOG fmt, a=xzr
    str \a, [sp, #-16]!
    CSTR x2, "\fmt"
    bl Llogf
    add sp, sp, #16
.endm
Llogf:
    ldr x10, [sp]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str x10, [sp, #-16]!
    ADR x9, Llogp
    ldr x0, [x9]
    mov x1, #8192
    bl _snprintf
    ADR x9, Llogp
    ldr x10, [x9]
    add x10, x10, w0, sxtw
    str x10, [x9]
    add sp, sp, #16
    ldp x29, x30, [sp], #16
    ret
Lkm:                                    ; KM*: key(argument,argument)
    ENTER
    mov x19, x0
    ldr x20, [x19]
    LOG "%s", x20
    ldr w21, [x19, #KM_N]
    cbz w21, 9f
    LOG "("
    mov w22, #0
1:  add x9, x19, w22, uxtw #4
    ldp x23, x24, [x9, #KM_A]
    cbz w22, 2f
    LOG ","
2:  cmp w23, #A_MSG
    b.eq 3f
    cmp w23, #A_KEY
    b.eq 4f
    cmp w23, #A_INT
    b.eq 5f
    LOG "%s", x24
    b 6f
3:  mov x0, x24
    bl Lkm
    b 6f
4:  LOG "{%s}", x24
    b 6f
5:  LOG "%lld", x24
6:  add w22, w22, #1
    cmp w22, w21
    b.lo 1b
    LOG ")"
9:  LEAVE

; ---- callbacks
Lg_ents:
    cmp w1, #2
    add w9, w1, #1
    csel x0, x9, xzr, lo
    ret
Lke:                                    ; x1 handle -> x9
    ADR x9, Lkes
    mov x10, #KE_SIZE
    madd x9, x1, x10, x9
    ret
Lg_view:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lke
    mov x0, x2
    mov x1, x9
    mov x2, #KE_SIZE
    bl _memcpy
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
Lg_test:                                ; team and scores, as gamecmd.s does it
    ENTER 48
    mov x19, x2
    ADR x0, _sb_me
    cmp x1, #1
    b.eq 1f
    bl Lke
    ldp x0, x1, [x9, #KE_UHI]
    mov x2, sp
    bl _cx_uuid_text
    mov x0, sp
1:  mov x1, x19
    bl _sc_test                     ; no CKCALL in one: it keeps the registers in one place
    LEAVE
Lg_hook:
    mov x0, x1
    mov w1, w3
    b _sc_run
Lg_list:
    ADR x9, Lcx
    ldr x0, [x9]
    b _sc_list
Lg_score:
    mov x0, x2
    b _sc_store
Lg_crit:
    ldr x0, [x2, #QA_S]
    b _sc_criterion
Lg_store:                               ; an entity takes no number
    mov x0, #0
    ret
Lg_say:
    ENTER
    mov x19, x1
    mov x20, x2
    mov w21, w3
    LOG " | "
    cbz w21, 1f
    cmp w21, #SAY_ERR
    b.eq 2f
    LOG "%lld>", x19
    b 3f
1:  LOG "ok:"
    b 3f
2:  LOG "err:"
3:  mov x0, x20
    bl Lkm
    LEAVE

; a crash names the line it happened in, what was said so far, and where
Lcrash:
    mov x19, x0
    ldr x20, [x2, #48]
    ldr x21, [x20, #272]
    ldr x22, [x20, #256]
    ADR x23, _sc_run
    sub x21, x21, x23
    sub x22, x22, x23
    ADR x9, Lline
    ldr x9, [x9]
    SHOW "signal %lld at [%s]\n", x19, x9
    ADR x9, Llog
    SHOW "  _sc_run%+lld, from %+lld, said [%s]\n", x21, x22, x9
    mov x0, #0
    bl _fflush
    mov w0, #1
    b __exit
.zerofill __DATA,__bss,Lline,8,3
.zerofill __DATA,__bss,Laltstack,65536,4
.section __DATA,__const
.p2align 3
Lcrash_act: .quad Lcrash
    .long 0, 0x41                       ; SA_SIGINFO | SA_ONSTACK
.data
.p2align 3
Lalt: .quad Laltstack, 65536, 0
.text
Lcatch:
    ENTER
    ADR x0, Lalt
    mov x1, #0
    bl _sigaltstack
.irp n, 4, 10, 11
    mov w0, #\n
    ADR x1, Lcrash_act
    mov x2, #0
    bl _sigaction
.endr
    LEAVE

; Lrun(x0 line) -> x0 the log
Lrun:
    ENTER
    mov x19, x0
    ADR x9, Lline
    str x0, [x9]
    ADR x9, Llogp
    ADR x10, Llog
    strb wzr, [x10]
    str x10, [x9]
    ADR x20, Lsrc
    mov x0, x20
    mov x1, #CS_SIZE
    bl _bzero
    mov x9, #1
    str x9, [x20, #CS_ENT]
    CSTR x9, "minecraft:overworld"
    ADR x10, _sb_me
    stp x9, x10, [x20, #CS_DIM]
    ADR x9, Lcx
    ldr x0, [x9]
    ADR x1, Lkc
    mov x2, x20
    mov x3, x19
    mov w4, #4
    CKCALL _cmd_run
    mov x21, x0
    cbz w1, 1f
    LOG " =%lld", x21
    b 2f
1:  LOG " !"
2:  ADR x0, Llog
    ldrb w9, [x0, #1]
    add x10, x0, #3
    add x11, x0, #1
    cmp w9, #'|'
    csel x0, x10, x11, eq
    LEAVE
; Lwant(cstr) -> cstr: the row with its #key# replaced
.zerofill __DATA,__bss,Lwbuf,4096,3
Lwant:
    ENTER
    mov x19, x0
    mov w1, #'#'
    bl _strchr
    cbz x0, 9f
    mov x20, x0
    ADR x21, Lwbuf
    sub x2, x0, x19
    add x22, x21, x2
    mov x0, x21
    mov x1, x19
    bl _memcpy
    add x19, x20, #1
    mov x0, x19
    mov w1, #'#'
    bl _strchr
    sub x2, x0, x19
    add x20, x0, #1
    mov x0, x22
    mov x1, x19
    strb wzr, [x22, x2]
    bl _memcpy
    mov x0, x22
    bl _msg_lang
    mov x1, x0
    mov x0, x22
    bl _strcpy
    mov x0, x21
    mov x1, x20
    bl _strcat
    mov x19, x21
9:  mov x0, x19
    LEAVE
; Lrows(x0 table of line, expected)
Lrows:
    ENTER
    mov x19, x0
    mov w20, #0
1:  ldp x21, x22, [x19], #16
    cbz x21, 9f
    mov x0, x21
    bl Lrun
    mov x23, x0
    ldrb w9, [x22]
    cmp w9, #'?'
    b.eq 3f
    mov x0, x22                     ; #key# in the row: the text of that key
    bl Lwant
    mov x1, x0
    mov x0, x23
    bl _strcmp
    mov w24, w0
    cbz w0, 2f
    SHOW "/%s\n  got  %s\n  want %s\n", x21, x23, x22
2:  cmp w24, #0
    cset w0, eq
    CHECK "what a command does", x20
3:  add w20, w20, #1
    b 1b
9:  SHOW "commands run: %lld\n", x20
    LEAVE

; SUGG text, what is offered for it joined with |
.macro SUGG line, want
    CSTR x0, "\line"
    CSTR x1, "\want"
    bl Lsugg
.endm
Lsugg:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x9, Lcx
    ldr x21, [x9]
    mov x0, x21
    mov x1, x19
    mov w2, #4
    ADR x3, Lkc
    CKCALL _cmd_suggest
    mov w22, w0
    mov w23, #0
    ADR x24, Lwbuf
    strb wzr, [x24]
1:  cmp w23, w22
    b.hs 2f
    cmp w23, #40
    b.hs 2f
    CSTR x1, "|"
    mov x0, x24
    cbz w23, 11f
    bl _strcat
11: mov x0, x21
    mov w1, w23
    bl _cmd_sugg
    mov x1, x0
    mov x0, x24
    bl _strcat
    add w23, w23, #1
    b 1b
2:  mov x0, x24
    mov x1, x20
    bl _strcmp
    mov w25, w0
    cbz w0, 3f
    SHOW "suggestions for [%s]\n  got  %s\n  want %s\n", x19, x24, x20
3:  cmp w25, #0
    cset w0, eq
    CHECK "suggestions", x22
    LEAVE

.macro X line, want
    .section __TEXT,__cstring,cstring_literals
77: .asciz "\line"
78: .asciz "\want"
    .section __DATA,__const
    .p2align 3
    .quad 77b, 78b
.endm
.section __DATA,__const
.p2align 3
.include "test/scorecmd_rows.inc"
.text

FN _main
    ENTER 16
    bl Lcatch
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP scorecmd: no data pack\n"
    bl _printf
    b 9f
1:  bl _cmd_init
    bl _cmd_new
    ADR x9, Lcx
    str x0, [x9]
    ADR x0, Lrules
    bl _rules_init
    bl _sb_init
    bl _sb_open
    ADR x19, Lkc
.macro CB off, f
    ADR x9, \f
    str x9, [x19, #\off]
.endm
    CB KC_ENTS, Lg_ents
    CB KC_VIEW, Lg_view
    CB KC_TEST, Lg_test
    CB KC_SAY, Lg_say
    CB KC_LIST, Lg_list
    CB KC_HOOK, Lg_hook
    CB KC_RULES, Lrules
    CB KC_OP + 8*K_SCORE, Lg_score
    CB KC_OP + 8*K_CRITERION, Lg_crit
    CB KC_OP + 8*K_STORE, Lg_store
    ADR x19, Lkes + KE_SIZE
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:player"
    bl _reg_find
    mov w9, #7
    stp w0, w9, [x19, #KE_TYPE]
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:zombie"
    bl _reg_find
    mov w9, #6
    stp w0, w9, [x19, #KE_SIZE + KE_TYPE]
    ADR x9, _sb_me
    CSTR x10, "minecraft:overworld"
    stp x9, x10, [x19, #KE_NAME]
    add x19, x19, #KE_SIZE
    stp xzr, x10, [x19, #KE_NAME]
    mov x9, #2
    mov x10, #3
    stp x9, x10, [x19, #KE_UHI]
    ADR x0, Lt1
    bl Lrows
    ; a board made by commands goes to the file and comes back
    ADR x0, Lt2
    bl Lrows
    bl _sb_save
    cmp w0, #0
    cset w0, eq
    CHECK "save", x0
    bl _sb_reset
    bl _sb_open
    cmp w0, #1
    cset w0, eq
    CHECK "open", x0
    ; what the player reads at the side: the highest first, a name of its own, a blank number
    ADR x0, Lsbl
    CKCALL _sb_sidebar
    mov w19, w1
    CSTR x1, "n"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "sidebar title", x0
    cmp w19, #3
    cset w0, eq
    CHECK "sidebar lines", x19
    ADR x19, Lsbl
    ldr x0, [x19, #SBL_NAME]
    CSTR x1, "\302\2479Z"                 ; in the color of the team
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "sidebar name", x0
    ldr x9, [x19, #SBL_SCORE]
    ldrb w9, [x9]
    cmp w9, #0
    cset w0, eq
    CHECK "sidebar blank", x9
    ldr x0, [x19, #SBL_SIZE + SBL_SCORE]
    CSTR x1, "x"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "sidebar fixed", x0
    SUGG "trigger ", "t"
    SUGG "scoreboard players enable @s ", ""
    SUGG "scoreboard players enable Zoe ", "t"
    SUGG "scoreboard players enable * ", "t"
    ADR x0, Lt3
    bl Lrows
    SUGG "trigger ", ""
    SUGG "scoreboard objectives remove ", "hp|kills|n|t"
    SUGG "scoreboard objectives add x dum", "dummy"
    SUGG "scoreboard objectives add x teamkill.da", "teamkill.dark_aqua|teamkill.dark_blue|teamkill.dark_gray|teamkill.dark_green|teamkill.dark_purple|teamkill.dark_red"
    SUGG "scoreboard objectives add x minecraft.custom:minecraft.jum", "minecraft.custom:minecraft.jump"
    SUGG "scoreboard objectives add x minecraft.killed_by:minecraft.zombie", "minecraft.killed_by:minecraft.zombie_horse|minecraft.killed_by:minecraft.zombie_nautilus|minecraft.killed_by:minecraft.zombie_villager"
    SUGG "team remove ", "blue"
9:  CSTR x0, "scorecmd"
    bl _t_done
    LEAVE
