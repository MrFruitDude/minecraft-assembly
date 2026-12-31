; /advancement grant|revoke <players> only|from|until|through <advancement> [criterion] | everything, what it offers while one
; types, and the selector option advancements=. command.s parses them and gives them to KC_HOOK; gamecmd.s passes them on.
; The advancements themselves are advance.s. x28 is the CX of command.s, as in scorecmd.s: _cx_failk, _cx_failm and _cx_ents
; do not come back.
;   _advc_run(CX*, w1 C_*) -> x0 result, HOOK_NO for another command
;   _advc_list(CX*, w1 L_ADVANCEMENTS or L_ADVCRIT, w2 i) -> cstr or 0 past the end
;   _advc_test(const SF*) -> w0 1 when the player has what one entry of advancements={...} asks for
; Rules, below reference/horizon/crates: horizon-client/src/game/administration/commands/mod.rs, cmd_advancement; the
; selector game/interface/scoreboard/mod.rs, advancements_match; the tree horizon-command/src/vanilla.rs.
; Only one player is ever here, so the messages for many players do not occur.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "command.inc"
.include "advance.inc"

.set TITLE, 256                 ; longest title of an advancement, with its colour
.set DEEP, 64                   ; how deep a tree of them may be looked through

; this file also links without advance.s: then there are no advancements
.macro WEAKFN name
    .globl \name
    .weak_definition \name
\name:
.endm
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                     ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _adv_count, _adv_rec, _adv_done, _adv_has, _adv_grant, _adv_revoke
WEAKFN \f
    mov x0, #0
    ret
.endr
.irp f, _adv_find, _adv_criterion
WEAKFN \f
    mov w0, #-1
    ret
.endr
WEAKFN _adv_kids
    mov w1, #0
    ret
WEAKFN _adv_title
    strb wzr, [x1]
    ret
.section __DATA,__data
.p2align 2
    .long 0                     ; as above
.globl _adv_quiet
.weak_definition _adv_quiet
_adv_quiet: .long 0
.text

.macro G name                   ; x0 = AV* of an argument, or 0
    CSTR x1, "\name"
    bl _cx_get
.endm

; id(w0 advancement) -> x0 its name
id:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _adv_rec
    ldr w0, [x0, #AD_NAME]
    ldp x29, x30, [sp], #16
    b _pack_str

; title(w0 advancement) -> x0 what messages call it, in the arena
title:
    ENTER
    mov w19, w0
    mov x0, #TITLE
    bl _cx_al
    mov x20, x0
    mov w0, w19
    mov x1, x20
    mov x2, #TITLE
    bl _adv_title
    mov x0, x20
    LEAVE

; change(w0 advancement; w20 1 = grant): all of it; w21 counts those where something changed
change:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #-1
    cbz w20, 1f
    bl _adv_grant
    b 2f
1:  bl _adv_revoke
2:  cmp w0, #0
    cinc w21, w21, ne
    add w22, w22, #1
    ldp x29, x30, [sp], #16
    ret

; kids(w0 advancement, w1 depth; w20 as in change): change for all below it, depth first
kids:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    mov w25, w1
    mov w24, #0
    cmp w1, #DEEP
    b.hs 9f
    bl _adv_kids
    mov x26, x0
    mov w24, w1
1:  cbz w24, 9f
    sub w24, w24, #1
    ldr w23, [x26], #4
    mov w0, w23
    bl change                           ; counts in w21 and w22, which are not put back here
    mov w0, w23
    add w1, w25, #1
    bl kids
    b 1b
9:  ldp x23, x24, [sp, #16]
    ldp x25, x26, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; key(x0 cstr with up to four %s, x1..x4) -> x0 in the arena
key:
    ENTER 32
    mov x19, x0
    stp x1, x2, [sp]
    stp x3, x4, [sp, #16]
    mov x0, #128
    bl _cx_al
    mov x20, x0
    mov x1, #128
    mov x2, x19
    bl _snprintf
    mov x0, x20
    LEAVE

FN _advc_run
    cmp w1, #C_ADVANCE
    b.eq 1f
    MOV64 x0, HOOK_NO
    ret
1:  ENTER
    mov x28, x0
    G "targets"
    mov w1, #1
    bl _cx_ents
    ldr x27, [x0]                       ; the player
    mov w0, #2                          ; words count from 1
    bl _cx_wordat
    CSTR x1, "grant"
    bl _strcmp
    cmp w0, #0
    cset w20, eq
    mov w21, #0                         ; advancements that changed, and all that were looked at
    mov w22, #0
    mov w0, #4
    bl _cx_wordat
    mov x24, x0                         ; "only", "from" ...
    ldrb w9, [x24]
    cmp w9, #'e'
    b.eq Lall
    G "advancement"
    ldr x25, [x0, #AV_I]
    mov x0, x25
    bl _adv_find
    mov w23, w0
    tbz w0, #31, 2f
    CSTR x0, "advancement.advancementNotFound"
    bl _cx_msg
    mov x1, x25
    bl _cx_arg_s
    bl _cx_failm
2:  ldrb w9, [x24]
    cmp w9, #'o'
    b.ne 3f
    G "criterion"
    cbz x0, 5f
    ldr x26, [x0, #AV_I]
    cbz x26, 5f
    b Lone
3:  cmp w9, #'f'
    b.eq 5f
    mov w25, w23                        ; those above it, the nearest first
4:  mov w0, w25
    bl _adv_rec
    ldr w25, [x0, #AD_PARENT]
    cbz w25, 5f
    sub w25, w25, #1
    mov w0, w25
    bl change
    b 4b
5:  mov w0, w23
    bl change
    ldrb w9, [x24]
    cmp w9, #'o'
    b.eq Lsay
    cmp w9, #'u'
    b.eq Lsay
    mov w0, w23
    mov w1, #0
    bl kids
    b Lsay
Lall:
    adrp x9, _adv_quiet@GOTPAGE
    ldr x9, [x9, _adv_quiet@GOTPAGEOFF]
    mov w10, #1
    str w10, [x9]
    mov w23, #0
1:  bl _adv_count
    cmp w23, w0
    b.hs 2f
    mov w0, w23
    bl change
    add w23, w23, #1
    b 1b
2:  adrp x9, _adv_quiet@GOTPAGE
    ldr x9, [x9, _adv_quiet@GOTPAGEOFF]
    str wzr, [x9]
    mov w23, #0
; what was done: commands.advancement.grant|revoke.one|many.to.one.success|failure
Lsay:
    CSTR x1, "grant"
    CSTR x9, "revoke"
    cmp w20, #0
    csel x1, x9, x1, eq
    CSTR x2, "one"
    CSTR x9, "many"
    cmp w22, #1
    csel x2, x9, x2, ne
    CSTR x3, "success"
    CSTR x9, "failure"
    cmp w21, #0
    csel x3, x9, x3, eq
    CSTR x0, "commands.advancement.%s.%s.to.one.%s"
    bl key
    mov x25, x0
    cmp w22, #1
    b.ne 1f
    mov w0, w23
    bl title
    mov x26, x0
1:  mov x0, x25
    bl _cx_msg
    cmp w22, #1
    b.ne 2f
    mov x1, x26
    bl _cx_arg_s
    b 3f
2:  mov x0, #16                         ; Text.literal of the number
    bl _cx_al
    mov x26, x0
    str x22, [sp, #-16]!
    mov x1, #16
    CSTR x2, "%d"
    bl _snprintf
    add sp, sp, #16
    mov x1, x26
    bl _cx_arg_s
3:  mov x0, x27
    bl _cx_name
    bl _cx_arg
    cbnz w21, 4f
    bl _cx_failm
4:  bl _cx_ok
    sxtw x0, w21
    LEAVE

; one criterion x26 of the advancement w23
Lone:
    mov w0, w23
    bl title
    mov x24, x0
    mov w0, w23
    mov x1, x26
    bl _adv_criterion
    mov w22, w0
    tbz w0, #31, 1f
    CSTR x0, "commands.advancement.criterionNotFound"
    bl _cx_msg
    mov x1, x24
    bl _cx_arg_s
    mov x1, x26
    bl _cx_arg_s
    bl _cx_failm
1:  mov w0, w23
    mov w1, w22
    cbz w20, 2f
    bl _adv_grant
    b 3f
2:  bl _adv_revoke
3:  cmp w0, #0
    cset w21, ne
    CSTR x1, "grant"
    CSTR x9, "revoke"
    cmp w20, #0
    csel x1, x9, x1, eq
    CSTR x2, "success"
    CSTR x9, "failure"
    cmp w21, #0
    csel x2, x9, x2, eq
    CSTR x0, "commands.advancement.%s.criterion.to.one.%s"
    bl key
    bl _cx_msg
    mov x1, x26
    bl _cx_arg_s
    mov x1, x24
    bl _cx_arg_s
    mov x0, x27
    bl _cx_name
    bl _cx_arg
    cbnz w21, 4f
    bl _cx_failm
4:  bl _cx_ok
    sxtw x0, w21
    LEAVE

; crit(w0 advancement, w1 i) -> x0 the name of its i-th criterion or 0
crit:
    ENTER
    mov w19, w1
    bl _adv_rec
    ldp w20, w21, [x0, #AD_CRIT]
    cmp w19, w21
    b.hs 9f
    CSTR x0, "mcasm/advancements"
    mov x1, #0
    bl _json_file
    cbz x0, 8f
    ldr w9, [x0, #AH_CRIT]
    add x0, x0, x9, lsl #2
    add w20, w20, w19
    add x0, x0, x20, lsl #4             ; CR_SIZE
    ldr w0, [x0, #CR_NAME]
    bl _pack_str
8:  LEAVE
9:  mov x0, #0
    LEAVE

FN _advc_list
    ENTER
    mov x28, x0
    mov w19, w2
    cmp w1, #L_ADVCRIT
    b.eq 1f
    bl _adv_count
    cmp w19, w0
    b.hs 9f
    mov w0, w19
    bl id
    LEAVE
1:  mov x0, x28
    CSTR x1, "advancement"
    bl _cmd_arg                         ; _cx_get is only for a command that runs
    cbz x0, 9f
    ldr x0, [x0, #AV_I]
    cbz x0, 9f
    bl _adv_find
    tbnz w0, #31, 9f
    mov w1, w19
    bl crit
    LEAVE
9:  mov x0, #0
    LEAVE

; the entry's SF_STR is the advancement, SF_ID the text of true, false or {criterion=true,...}
FN _advc_test
    ENTER 256
    ldr x20, [x0, #SF_ID]
    ldr x0, [x0, #SF_STR]
    bl _adv_find
    tbnz w0, #31, 9f
    mov w19, w0
    ldrb w9, [x20]
    cmp w9, #'{'
    b.eq 1f
    bl _adv_done
    ldrb w9, [x20]
    cmp w9, #'t'
    cset w9, eq
    cmp w0, w9
    cset w0, eq
    LEAVE
1:  add x20, x20, #1
2:  ldrb w9, [x20]                      ; a name
    cbz w9, 8f
    cmp w9, #'}'
    b.eq 8f
    cmp w9, #' '
    b.eq 1b
    cmp w9, #','
    b.eq 1b
    mov w21, #0
3:  ldrb w9, [x20]
    cbz w9, 9f
    cmp w9, #' '
    b.eq 4f
    cmp w9, #'='
    b.eq 5f
    cmp w21, #255
    b.hs 9f
    strb w9, [sp, w21, uxtw]
    add w21, w21, #1
4:  add x20, x20, #1
    b 3b
5:  strb wzr, [sp, w21, uxtw]
6:  ldrb w9, [x20, #1]!
    cmp w9, #' '
    b.eq 6b
    cmp w9, #'t'
    cset w22, eq
    mov w10, #4                         ; past true or false
    cinc x10, x10, ne
    add x20, x20, x10
    mov w0, w19
    mov x1, sp
    bl _adv_criterion
    tbnz w0, #31, 9f
    bl _adv_has
    cmp x0, #0
    cset w0, ne
    cmp w0, w22
    b.eq 2b
9:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE
