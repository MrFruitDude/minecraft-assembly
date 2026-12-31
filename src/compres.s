; Text components that a command was given, with what only the running game can say put in: the names a selector finds, scores, and
; data. ComponentArgument.getResolvedComponent
;   _comp_text(x0 cstr SNBT, x1 u64 for whom, or 0) -> x0 the component as in a packet: type byte and payload, x1 its bytes; good
;                   until the command ends. The command fails when it is no component. "*" in a score is for whom, else the source
; x28 = CX, as KC_HOOK got it. Styles, hover_event and click_event stay as they are, also in "extra" and "with"; the text of a hover is
; resolved too. The rules: reference/horizon/crates/horizon-client/src/game/administration/commands/text_commands.rs
; (contents_kind, invalid_selector, resolve_display_json and what it calls), display_names.rs and scoreboard.rs for names.
; The trees are nbtree.s's, in the arena every command empties; lists that grow lie in the command's own memory.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "command.inc"
.include "score.inc"
.include "nbtree.inc"

.set TAG_BYTE, 1
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_BUF, 0                  ; nbt.s
.set NW_SIZE, 32
.set DEPTH, 100                 ; ResolutionContext's limit
.set WHY, 1024                  ; bytes of why a selector is none
; which contents a component has
.set K_OTHER, 0
.set K_SCORE, 1
.set K_SELECTOR, 2
.set K_NBT, 3
.set K_TRANS, 4
; _data_read's kinds of places (datacmd.s)
.set PC_STORAGE, 0
.set PC_BLOCK, 1
.set PC_ENTITY, 2

.zerofill __DATA,__bss,cr_for,8,3       ; handle: whom it is for, 0 the source

.macro F v, name                ; x0 = that entry of \v, or 0
    mov x0, \v
    CSTR x1, "\name"
    bl field
.endm
.macro PUT v, name, val         ; \v[name] = \val
    mov x2, \val
    mov x0, \v
    CSTR x1, "\name"
    bl _nt_put
.endm
.macro STRING text              ; x0 = NT* of it
    CSTR x0, "\text"
    bl str
.endm
.macro DS sym                   ; a cstr in a table
    .section __TEXT,__cstring,cstring_literals
Lds\@: .asciz "\sym"
    .section __DATA,__const
    .quad Lds\@
.endm
.text
; ---------------------------------------------------------------- trees

; field(x0 NT* or 0, x1 cstr) -> x0 NT* of that entry when the first is a compound, or 0
field:
    cbz x0, 1f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 2f
    b _nt_get
2:  mov x0, #0
1:  ret
; str(cstr) -> x0 NT*. The text stays where it is
str:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #16]
    bl _nt_str
    ldp x29, x30, [sp], #32
    ret
; text(x0 NT* or 0) -> x0 cstr of a string, 0 when it is none
text:
    cbz x0, 1f
    ldp w9, w10, [x0, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.ne 2f
    ldr x0, [x0, #NT_V]
    add x1, x0, x10
    b _cx_sub
2:  mov x0, #0
1:  ret
; true(x0 NT* or 0) -> w0 1 when it is the truth value 1. Leaf
true:
    cbz x0, 1f
    ldr w9, [x0, #NT_TYPE]
    ldr x10, [x0, #NT_V]
    cmp w9, #TAG_BYTE
    ccmp x10, #0, #4, eq
    cset w0, ne
1:  ret
compound:
    mov w0, #TAG_COMPOUND
    mov x1, #0
    b _nt_num
list:
    mov w0, #TAG_LIST
    mov x1, #0
    b _nt_num
; push(x0 NT* list, x1 NT*): one more at its end
push:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #NT_N]
    ldr w9, [x19, #NT_CAP]
    cmp w21, w9
    b.lo 1f
    lsl w22, w21, #1
    add w22, w22, #4
    lsl w0, w22, #3
    bl _cx_al
    mov x23, x0
    ldr x1, [x19, #NT_V]
    lsl w2, w21, #3
    cbz w2, 2f
    bl _memcpy
2:  str x23, [x19, #NT_V]
    str w22, [x19, #NT_CAP]
1:  ldr x9, [x19, #NT_V]
    str x20, [x9, w21, uxtw #3]
    add w21, w21, #1
    str w21, [x19, #NT_N]
    LEAVE
; plain(x0 NT* string) -> x0 {text: that}
plain:
    ENTER
    mov x19, x0
    bl compound
    mov x20, x0
    PUT x20, text, x19
    mov x0, x20
    LEAVE
; empty() -> x0 {text: ""}
empty:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    STRING ""
    bl plain
    ldp x29, x30, [sp], #16
    ret
; over(x0 NT* list) -> x0 {text: "", extra: it}
over:
    ENTER
    mov x19, x0
    bl empty
    mov x20, x0
    PUT x20, extra, x19
    mov x0, x20
    LEAVE
; wrap(x0 NT*) -> x0 it as one compound. wrap_component
wrap:
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    cmp w9, #TAG_LIST
    b.eq over
    cmp w9, #TAG_STRING
    b.eq plain
    b empty
1:  ret
; after(x0 NT* compound, x1 NT*): that one is a sibling behind the others it has. append_sibling
after:
    ENTER
    mov x19, x0
    mov x20, x1
    F x19, extra
    cbz x0, 1f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_LIST
    b.eq 2f
1:  bl list
    mov x21, x0
    PUT x19, extra, x21
    mov x0, x21
2:  mov x1, x20
    bl push
    LEAVE
; alone(x0 type byte and payload, x1 bytes) -> x0 NT* of it, on texts of its own
alone:
    ENTER
    mov x19, x0
    mov x20, x1
    add x0, x1, #6                      ; 10, no name; type, no name, payload; 0
    bl _cx_al
    mov x21, x0
    mov w9, #TAG_COMPOUND
    strb w9, [x21]
    ldrb w9, [x19]
    strb w9, [x21, #3]
    add x0, x21, #6
    add x1, x19, #1
    sub x2, x20, #1
    bl _memcpy
    mov x0, x21
    add x1, x20, #6
    bl _nt_parse
    CSTR x1, ""
    bl field
    LEAVE
; packet(x0 NT*) -> x0 its type byte and payload, x1 bytes
packet:
    ENTER
    mov x19, x0
    bl compound
    mov x20, x0
    CSTR x1, ""
    mov x2, x19
    bl _nt_put
    mov x0, x20
    bl _nt_bytes                        ; 10, 0 0; type, 0 0, payload; 0
    ldrb w9, [x0, #3]
    strb w9, [x0, #5]!
    sub x1, x1, #6
    LEAVE
; own(x0 NT*) -> x0 the same, on texts of its own
own:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl packet
    bl alone
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- what kind it is

; kindof(x0 NT* compound) -> w0 K_*. contents_kind
kindof:
    ENTER
    mov x19, x0
    F x19, type
    bl text
    cbz x0, 2f
    mov x20, x0
    mov w21, #K_OTHER
.irp k, score, selector, nbt, translatable
    mov x0, x20
    CSTR x1, "\k"
    bl _strcmp
    .ifc \k, score
    mov w9, #K_SCORE
    .endif
    .ifc \k, selector
    mov w9, #K_SELECTOR
    .endif
    .ifc \k, nbt
    mov w9, #K_NBT
    .endif
    .ifc \k, translatable
    mov w9, #K_TRANS
    .endif
    cmp w0, #0
    csel w21, w9, w21, eq
.endr
    mov w0, w21
    LEAVE
2:
.irp k, text, keybind
    F x19, \k
    bl isstr
    b.eq 8f
.endr
    F x19, translate
    bl isstr
    mov w21, #K_TRANS
    b.eq 7f
    F x19, score
    mov w21, #K_SCORE
    cbnz x0, 7f
    F x19, selector
    mov w21, #K_SELECTOR
    cbnz x0, 7f
    F x19, nbt
    mov w21, #K_NBT
    cbnz x0, 7f
8:  mov w21, #K_OTHER
7:  mov w0, w21
    LEAVE
; isstr(x0 NT* or 0) -> flags eq when it is a string. Leaf
isstr:
    mov w9, #0
    cbz x0, 1f
    ldr w9, [x0, #NT_TYPE]
1:  cmp w9, #TAG_STRING
    ret
; hover(x0 NT* compound) -> x0 its hover_event when it is a compound, or 0; w1 1 show_text, 2 show_entity, 0 another
hover:
    ENTER
    F x0, hover_event
    mov x19, x0
    F x19, action
    bl text
    mov w21, #0
    cbz x0, 9f
    mov x20, x0
    CSTR x1, "show_text"
    bl _strcmp
    mov w21, #1
    cbz w0, 9f
    mov x0, x20
    CSTR x1, "show_entity"
    bl _strcmp
    cmp w0, #0
    mov w9, #2
    csel w21, w9, wzr, eq
9:  mov x0, x19
    mov w1, w21
    LEAVE
; check(x0 NT* or 0, w1 depth): the command fails when a selector in it cannot be read. invalid_selector
check:
    cbnz x0, 1f
    ret
1:  ENTER
    mov x19, x0
    mov w20, w1
    cmp w20, #512
    b.hs 9f
    add w20, w20, #1
    ldp w9, w21, [x19, #NT_TYPE]
    ldr x22, [x19, #NT_V]
    cmp w9, #TAG_COMPOUND
    b.eq 3f
    cmp w9, #TAG_LIST
    b.ne 9f
2:  cbz w21, 9f
    sub w21, w21, #1
    ldr x0, [x22], #8
    mov w1, w20
    bl check
    b 2b
3:  mov x0, x19
    bl kindof
    mov w23, w0
    F x19, selector
    cmp w23, #K_SELECTOR
    b.eq 4f
    F x19, entity
    cmp w23, #K_NBT
    b.ne 5f
4:  bl text
    cbz x0, 5f
    mov x24, x0
    mov x0, #WHY
    bl _cx_al
    mov x25, x0
    mov x0, x24
    mov x1, x25
    mov x2, #WHY
    bl _cx_selector
    ldrb w9, [x25]
    cbz w9, 5f
    CSTR x0, "Invalid selector component: "
    mov x1, x24
    bl _cx_cat
    CSTR x1, ": "
    bl _cx_cat
    mov x1, x25
    bl _cx_cat
    b invalid
5:  F x19, extra
    mov w1, w20
    bl check
    sub w9, w23, #K_SELECTOR
    cmp w9, #K_NBT-K_SELECTOR
    b.hi 6f
    F x19, separator
    mov w1, w20
    bl check
6:  cmp w23, #K_TRANS
    b.ne 7f
    F x19, with
    mov w1, w20
    bl check
7:  mov x0, x19
    bl hover
    cbz w1, 9f
    mov x22, x0
    cmp w1, #1
    b.eq 8f
    F x22, name
    mov w1, w20
    bl check
    b 9f
8:  F x22, value
    cbnz x0, 81f
    F x22, contents
81: mov w1, w20
    bl check
9:  LEAVE
; invalid(x0 cstr why): the command fails
invalid:
    mov x19, x0
    CSTR x0, "argument.component.invalid"
    bl _cx_msg
    mov x1, x19
    bl _cx_arg_s
    bl _cx_failm

; ---------------------------------------------------------------- names

; name(x0 handle) -> x0 the component of what it is called. A player's and a mob's is in the style of its team; a mob's says when the
; mouse is over it which it is, and a click with shift inserts its UUID. target_name, mob_command_name: items, armor stands and the
; rest have the bare name
name:
    ENTER 48
    mov x19, x0
    tbnz x19, #32, 2f
    mov x20, #0
    bl _ent_by_id
    cbz x0, 1f
    mov x20, x0
    bl _name_get                        ; its own name as it was given
    cbz x0, 1f
    ldr w1, [x0, #CT_LEN]
    add x0, x0, #CT_DATA
    bl alone
    bl wrap
    b 3f
1:  mov x0, x19
    bl _cx_name
    cmp w2, #A_KEY
    b.ne 11f
    mov x0, x1
    bl str
    mov x21, x0
    bl compound
    mov x22, x0
    PUT x22, translate, x21
    mov x0, x22
    b 3f
2:  mov x20, #0
    bl _cx_name
11: mov x0, x1
    bl str
    bl plain
3:  mov x21, x0
    cbz x20, 31f
    mov x0, x20
    bl mob
    cbz w0, 9f
    mov x0, x21
    bl own                              ; the hover's own copy
    str x0, [sp]
31: mov x0, x19
    bl holder
    bl _sb_team_of
    cbz x0, 8f
    mov x22, x0
    bl list                             ; PlayerTeam.getFormattedName
    mov x23, x0
    ldr x0, [x22, #TM_PREFIX]
    bl data
    mov x1, x0
    mov x0, x23
    bl push
    mov x0, x23
    mov x1, x21
    bl push
    ldr x0, [x22, #TM_SUFFIX]
    bl data
    mov x1, x0
    mov x0, x23
    bl push
    mov x0, x23
    bl over
    mov x21, x0
    ldr w9, [x22, #TM_COLOR]
    tbnz w9, #31, 8f
    ADR x10, colors
    ldr x0, [x10, w9, uxtw #3]
    bl str
    mov x23, x0
    PUT x21, color, x23
8:  cbz x20, 9f
    mov x0, x20
    bl _sb_who                          ; its UUID as text
    mov x23, x0
    bl _strlen
    add x1, x23, x0
    mov x0, x23
    bl _cx_sub
    mov x23, x0
    bl str
    mov x24, x0
    PUT x21, insertion, x24
    bl compound
    mov x25, x0
    STRING show_entity
    mov x24, x0
    PUT x25, action, x24
    CSTR x0, "minecraft:entity_type"
    ldr w1, [x20, #EN_TYPE]
    bl _reg_name
    cbz x0, 9f
    bl str
    mov x24, x0
    PUT x25, id, x24
    mov x0, x23
    bl str
    mov x24, x0
    PUT x25, uuid, x24
    ldr x24, [sp]
    PUT x25, name, x24
    PUT x21, hover_event, x25
9:  mov x0, x21
    LEAVE
; mob(x0 EN*) -> w0 1 for a mob, the dragon too: it has health and is no armor stand or mannequin
mob:
    ENTER
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 8f
    ldr w1, [x0, #EN_TYPE]
    CSTR x0, "minecraft:entity_type"
    bl _reg_name
    cbz x0, 8f
    mov x19, x0
    CSTR x1, "minecraft:armor_stand"
    bl _strcmp
    cbz w0, 8f
    mov x0, x19
    CSTR x1, "minecraft:mannequin"
    bl _strcmp
    cbz w0, 8f
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; data(x0 CT* or 0) -> x0 NT* of its component
data:
    cbz x0, empty
    ldr w1, [x0, #CT_LEN]
    add x0, x0, #CT_DATA
    cbz w1, empty
    b alone
.section __DATA,__const
.p2align 3
colors:                                 ; in the order of the codes
.irp c, black, dark_blue, dark_green, dark_aqua, dark_red, dark_purple, gold, gray, dark_gray, blue, green, aqua, red, light_purple, yellow, white
    DS "\c"
.endr
.text
; holder(x0 handle) -> x0 cstr: its name on the board. Good until the next one
holder:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    tbnz x0, #32, 1f
    bl _ent_by_id
    cbz x0, 2f
    bl _sb_who
    b 3f
2:  CSTR x0, ""
    b 3f
1:  ADR x0, _sb_me
3:  ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the three that change

; score(x0 NT* component) -> x0 NT*, 0 when its name finds several. ScoreContents.resolve
score:
    ENTER 32
    F x0, score
    mov x19, x0
    F x19, objective
    bl text
    cbz x0, 8f
    bl _sb_objective
    mov x20, x0
    F x19, name
    bl text
    cbz x0, 8f
    mov x21, x0
    mov x1, #0
    mov x2, #0
    bl _cx_selector
    cbz x0, 2f                          ; no selector: just a name
    cbz w1, 2f
    bl _cx_select
    cmp w1, #1
    b.hi 7f
    b.ne 2f
    ldr x0, [x0]
    bl holder
    b 3f
2:  ldrh w9, [x21]                      ; "*"
    cmp w9, #'*'
    mov x0, x21
    b.ne 3f
    adrp x9, cr_for@PAGE
    ldr x9, [x9, cr_for@PAGEOFF]
    cbnz x9, 21f
    bl _cx_from
    ldr x9, [x0, #CS_ENT]
    mov x0, x21
    cbz x9, 3f
21: mov x0, x9
    bl holder
3:  cbz x20, 8f
    mov x1, x20
    bl _sb_score
    cbz x0, 8f
    ldrsw x9, [x0, #SC_VALUE]
    ldr x22, [x0, #SC_FORMAT]
    ldr x10, [x20, #OB_FORMAT]
    cmp x22, #0
    csel x22, x10, x22, eq
    str x9, [sp]
    mov x0, #16
    bl _cx_al
    mov x23, x0
    mov x1, #16
    CSTR x2, "%ld"
    bl _snprintf
    cbz x22, 4f
    ldr w9, [x22, #CT_KIND]
    cbz w9, 8f                          ; blank
    cmp w9, #CTK_FIXED
    b.ne 5f
    mov x0, x22
    bl data
    bl wrap
    LEAVE
4:  mov x0, x23
    bl str
    bl plain
    LEAVE
5:  mov x0, x22                         ; styled: its style is the component's
    bl data
    mov x24, x0
    ldr w9, [x24, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 4b
    mov x0, x23
    bl str
    mov x23, x0
    PUT x24, text, x23
    mov x0, x24
    LEAVE
7:  mov x0, #0
    LEAVE
8:  bl empty
    LEAVE

; joiner(x0 NT* component, w1 depth, w2 1 = gray) -> x0 what stands between: its "separator" resolved, or ", ". 0 an error
joiner:
    ENTER
    mov w20, w1
    mov w21, w2
    F x0, separator
    cbz x0, 1f
    add w1, w20, #1
    bl resolve
    LEAVE
1:  STRING ", "
    bl plain
    mov x19, x0
    cbz w21, 2f
    STRING gray
    mov x20, x0
    PUT x19, color, x20
2:  mov x0, x19
    LEAVE
; selector(x0 NT* component, w1 depth) -> x0 NT* or 0. SelectorContents.resolve
selector:
    ENTER
    mov x19, x0
    mov w20, w1
    F x19, selector
    bl text
    cbz x0, 8f
    mov x1, #0
    mov x2, #0
    bl _cx_selector
    cbz x0, 8f
    bl _cx_select
    mov x21, x0
    mov w22, w1
    mov x0, x19
    mov w1, w20
    mov w2, #1
    bl joiner
    cbz x0, 9f
    mov x24, x0
    cbz w22, 8f
    cmp w22, #1
    b.ne 1f
    ldr x0, [x21]
    bl name
    b 9f
1:  bl list
    mov x23, x0
2:  ldr x0, [x21], #16
    bl name
    mov x1, x0
    mov x0, x23
    bl push
    subs w22, w22, #1
    b.eq 3f
    mov x0, x23
    mov x1, x24
    bl push
    b 2b
3:  mov x0, x23
    bl over
    b 9f
8:  bl empty
9:  LEAVE

; isn(x0 NT*) -> w0 1 when it can be a component: decodes_as_component
isn:
    ENTER
    ldp w9, w20, [x0, #NT_TYPE]
    ldr x19, [x0, #NT_V]
    mov w0, #1
    cmp w9, #TAG_STRING
    ccmp w9, #TAG_COMPOUND, #4, ne
    b.eq 9f
    mov w0, #0
    cmp w9, #TAG_LIST
    b.ne 9f
1:  mov w0, #1
    cbz w20, 9f
    sub w20, w20, #1
    ldr x0, [x19], #8
    bl isn
    cbnz w0, 1b
9:  LEAVE
; spans(x0 cstr with section-sign codes, w1 1 = without the colours) -> x0 {text: "", extra: [its pieces]}
spans:
    ENTER
    mov x19, x0
    mov w20, w1
    bl list
    mov x21, x0
    mov x22, #0                         ; the color's name
1:  mov x23, x19
2:  ldrb w9, [x19]
    cbz w9, 3f
    cmp w9, #0xc2
    b.ne 21f
    ldrb w9, [x19, #1]
    cmp w9, #0xa7
    b.eq 3f
21: add x19, x19, #1
    b 2b
3:  cmp x23, x19
    b.eq 5f
    mov x0, x23
    sub x1, x19, x23
    bl _nt_str
    mov x24, x0
    cbnz w20, 4f
    cbz x22, 4f
    bl plain
    mov x24, x0
    mov x0, x22
    bl str
    mov x25, x0
    PUT x24, color, x25
4:  mov x0, x21
    mov x1, x24
    bl push
5:  ldrb w9, [x19]
    cbz w9, 9f
    ldrb w9, [x19, #2]                  ; the code: 0 to 9, a to f, others end it
    mov x22, #0
    cbz w9, 9f
    add x19, x19, #3
    sub w10, w9, #'0'
    sub w11, w9, #'a'
    add w12, w11, #10
    cmp w10, #10
    csel w10, w10, w12, lo
    cmp w10, #16
    b.hs 1b
    ADR x11, colors
    ldr x22, [x11, w10, uxtw #3]
    b 1b
9:  mov x0, x21
    bl over
    LEAVE
; nbt(x0 NT* component, w1 depth) -> x0 NT* or 0. NbtContents.resolve
.set NB_POS, 0
.set NB_HOW, 16                         ; u32 bit 0 plain, bit 1 interpret
.set NB_N, 20
.set NB_ENTS, 24
nbt:
    ENTER 48
    mov x19, x0
    mov w20, w1
    F x19, plain
    bl true
    mov w21, w0
    F x19, interpret
    bl true
    orr w21, w21, w0, lsl #1
    str w21, [sp, #NB_HOW]
    mov x0, x19
    mov w1, w20
    mov w2, #0
    bl joiner
    cbz x0, 91f
    mov x21, x0
    mov x22, #0                         ; what there is so far
    F x19, nbt
    bl text
    cbz x0, 9f
    bl _nt_path
    cbz x0, 9f
    mov x23, x0
    F x19, entity
    bl text
    cbz x0, 2f
    mov x1, #0
    mov x2, #0
    bl _cx_selector
    cbz x0, 9f
    bl _cx_select
    str w1, [sp, #NB_N]
    mov x24, x0
1:  ldr w9, [sp, #NB_N]
    cbz w9, 9f
    sub w9, w9, #1
    str w9, [sp, #NB_N]
    mov w0, #PC_ENTITY
    ldr x1, [x24], #16
    bl values
    cbnz x0, 1b
    b 91f
2:  F x19, storage
    bl text
    cbz x0, 4f
    mov x24, x0
    mov w1, #':'
    bl _strchr
    mov x1, x24
    cbnz x0, 3f
    CSTR x0, "minecraft:"
    bl _cx_cat
    mov x1, x0
3:  mov w0, #PC_STORAGE
    bl values
    cbz x0, 91f
    b 9f
4:  F x19, block
    bl text
    cbz x0, 9f
    add x1, sp, #NB_POS
    bl _cx_bpos
    cbz w0, 9f
    bl _cx_src_dim
    mov x1, x0
    add x2, sp, #NB_POS
    mov w0, #PC_BLOCK
    bl values
9:  mov x0, x22
    cbnz x0, 91f
    bl empty
91: LEAVE
; values(w0 PC_*, x1 whose, x2 i32[3]; the registers of nbt): what the path finds there goes behind x22 -> x0 1
values:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x24, x25, [sp, #16]
    stp x26, x27, [sp, #32]
    bl _data_read
    cbz x0, 9f
    mov x1, x0
    mov x0, x23
    bl _nt_all
    cbz x0, 9f
    mov x24, x0
    mov w25, w1
1:  cbz w25, 9f
    sub w25, w25, #1
    ldr x26, [x24], #8
    ldr w27, [sp, #64+NB_HOW]
    tbz w27, #1, 3f
    mov x0, x26
    bl isn
    cbz w0, 1b
    mov x0, x26
    bl own                              ; it is changed, and the next place may take the memory of its texts
    add w1, w20, #1
    bl resolve
    cbz x0, 1b                          ; only this one is left out
    bl wrap
    b 4f
3:  mov x0, x26
    mov w1, #NP_PRETTY
    mov x2, #0x100000
    bl _nt_text
    and w1, w27, #1
    bl spans
4:  mov x26, x0
    cbnz x22, 5f
    mov x22, x0
    b 1b
5:  mov x0, x22
    mov x1, x21
    bl after
    mov x0, x22
    mov x1, x26
    bl after
    b 1b
9:  mov x0, #1
    ldp x26, x27, [sp, #32]
    ldp x24, x25, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; ---------------------------------------------------------------- all of it

.section __DATA,__const
.p2align 3
styles:                                 ; Style's own fields: those of the component win over those of what came in
.irp k, color, shadow_color, bold, italic, underlined, strikethrough, obfuscated, click_event, hover_event, insertion, font
    DS "\k"
.endr
    .quad 0
gone:                                   ; what the contents had, by K_*: never a part of the result
    .quad none, goscore, gosel, gonbt
none: .quad 0
goscore:
    DS "score"
    .quad 0
gosel:
    DS "selector"
    DS "separator"
    .quad 0
gonbt:
.irp k, nbt, entity, block, storage, interpret, plain, separator
    DS "\k"
.endr
    .quad 0
.text
; among(x0 cstr, x1 cstr[] up to 0) -> w0 1
among:
    ENTER
    mov x19, x0
    mov x20, x1
1:  ldr x1, [x20], #8
    cbz x1, 2f
    mov x0, x19
    bl _strcmp
    cbnz w0, 1b
    mov w0, #1
    LEAVE
2:  mov w0, #0
    LEAVE
; resolves(x0 NT* or 0, w1 depth) -> w0 1: when it is a list, its elements are resolved in their places. 0 an error
resolves:
    ENTER
    mov w20, w1
    cbz x0, 8f
    ldp w9, w21, [x0, #NT_TYPE]
    ldr x22, [x0, #NT_V]
    cmp w9, #TAG_LIST
    b.ne 8f
1:  cbz w21, 8f
    sub w21, w21, #1
    ldr x0, [x22]
    add w1, w20, #1
    bl resolve
    cbz x0, 9f
    str x0, [x22], #8
    b 1b
8:  mov w0, #1
9:  LEAVE
; resolve(x0 NT*, w1 depth) -> x0 NT*, the same one or another; 0 an error. resolve_display_json
resolve:
    ENTER
    mov x19, x0
    mov w20, w1
    cmp w20, #DEPTH
    b.hi 9f
    ldr w9, [x19, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    mov w1, w20
    bl resolves
    cbz w0, 8f
    b 9f
1:  bl kindof
    mov w21, w0
    mov x22, #0                         ; the contents that came in
    mov x0, x19
    mov w1, w20
    cmp w21, #K_SCORE
    b.eq 2f
    cmp w21, #K_SELECTOR
    b.eq 3f
    cmp w21, #K_NBT
    b.eq 4f
    cmp w21, #K_TRANS
    b.ne 6f
    F x19, with
    mov w1, w20
    bl resolves
    cbz w0, 8f
    b 6f
2:  bl score
    b 5f
3:  bl selector
    b 5f
4:  bl nbt
5:  cbz x0, 8f
    mov x22, x0
6:  F x19, extra
    mov w1, w20
    bl resolves
    cbz w0, 8f
    mov x0, x19
    bl hover
    cmp w1, #1
    b.ne 7f
    mov x23, x0
.irp k, value, contents
    F x23, \k
    cbz x0, 61f
    add w1, w20, #1
    bl resolve
    cbz x0, 8f
    mov x24, x0
    PUT x23, \k, x24
61:
.endr
7:  cbz x22, 9f
    mov x0, x22
    bl wrap
    mov x1, x19
    mov w2, w21
    bl dress
    LEAVE
8:  mov x0, #0
    LEAVE
9:  mov x0, x19
    LEAVE
; dress(x0 NT* what came in, x1 NT* the component it was asked for in, w2 K_*) -> x0 the first, with the style and siblings of it
dress:
    ENTER
    mov x19, x0
    ADR x9, gone
    ldr x20, [x9, w2, uxtw #3]
    ldr w21, [x1, #NT_N]
    ldr x22, [x1, #NT_V]
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x23, [x22], #8
    ldr x0, [x23, #NT_KEY]
    ldr w9, [x23, #NT_KL]
    add x1, x0, x9
    bl _cx_sub
    mov x24, x0
    CSTR x1, "type"
    bl _strcmp
    cbz w0, 1b
    mov x0, x24
    mov x1, x20
    bl among
    cbnz w0, 1b
    mov x0, x24
    ADR x1, styles
    bl among
    cbnz w0, 4f
    mov x0, x19
    mov x1, x24
    bl _nt_get
    cbz x0, 4f
    mov x25, x0
    mov x0, x24                         ; it has that already: only siblings go behind its own
    CSTR x1, "extra"
    bl _strcmp
    cbnz w0, 1b
    ldr w9, [x25, #NT_TYPE]
    ldp w10, w26, [x23, #NT_TYPE]
    ldr x27, [x23, #NT_V]
    cmp w9, #TAG_LIST
    ccmp w10, #TAG_LIST, #0, eq
    b.ne 1b
2:  cbz w26, 1b
    sub w26, w26, #1
    mov x0, x25
    ldr x1, [x27], #8
    bl push
    b 2b
4:  mov x0, x23
    bl _nt_copy                         ; _nt_put writes its key into it
    mov x2, x0
    mov x0, x19
    mov x1, x24
    bl _nt_put
    b 1b
9:  mov x0, x19
    LEAVE

full:
    CSTR x0, "command.failed"
    bl _cx_failk
.section __DATA,__const
.p2align 3
kinds:                                  ; ComponentSerialization: what a component can be made of
.irp k, text, translate, keybind, score, selector, nbt, object, sprite, player
    DS "\k"
.endr
    .quad 0
.text
FN _comp_text
    ENTER
    mov x19, x0
    adrp x9, cr_for@PAGE
    str x1, [x9, cr_for@PAGEOFF]
    ADR x0, full
    bl _nt_begin
    mov x0, x19
    bl _nt_snbt
    cbz x0, 8f
    mov x20, x0
    ldp w9, w10, [x20, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.eq 2f
    cbz w10, 8f                         ; an empty list says nothing
    cmp w9, #TAG_LIST
    b.eq 2f
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    ADR x21, kinds
1:  ldr x1, [x21], #8
    cbz x1, 8f
    mov x0, x20
    bl _nt_get
    cbz x0, 1b
2:  mov x0, x20
    mov w1, #0
    bl check
    mov x0, x20
    mov w1, #0
    bl resolve
    cbz x0, 7f
    bl packet
    LEAVE
7:  CSTR x0, "argument.entity.toomany"
    bl _cx_failk
8:  mov x0, x19
    b invalid
