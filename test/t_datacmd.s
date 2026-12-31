; Tests of src/datacmd.s and src/nbtree.s with the real parser and language. The rows are what a server answered to the same lines
; (test/cmd_server.py, then test/data_rows.py); they hold the game's texts, so they lie in build/ only.
;   tools/t.sh datacmd nbtree nbt snbt command options jmath pack
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.include "command.inc"
.include "nbtree.inc"

.set SAIDMAX, 16
.set LINE, 65536
.zerofill __DATA,__bss,said,SAIDMAX*LINE,4
.zerofill __DATA,__bss,saidn,4,2
.zerofill __DATA,__bss,kc,KC_OP+8*K_N,4
.zerofill __DATA,__bss,rules,1024,4
.zerofill __DATA,__bss,src,CS_SIZE,4
.zerofill __DATA,__bss,cx,8,3
.zerofill __DATA,__bss,before,LINE,4
.zerofill __DATA,__bss,world,64,3
.text

; the folder of the world: build/t_datacmd/world
FN _save_path
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    sub sp, sp, #16
    str x3, [sp]
    CSTR x2, "build/t_datacmd/world/%s"
    bl _snprintf
    sxtw x0, w0
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret
hook:
    mov x0, x1
    mov w1, w3
    b _data_run
store:
    mov x1, x2
    adrp x0, cx@PAGE
    ldr x0, [x0, cx@PAGEOFF]
    b _data_store
list:
    cmp w1, #L_STORAGES
    b.eq _dlist
    mov x0, #0
    ret
_dlist: b _data_list
nobody:
    mov x0, #0
    ret
; say(user, reader, x2 KM*, w3 SAY_*): one more text
say:
    ENTER 48
    mov x20, x2
    ADR x9, saidn
    ldr w21, [x9]
    cmp w21, #SAIDMAX
    b.hs 9f
    add w10, w21, #1
    str w10, [x9]
    ADR x19, said
    lsl x9, x21, #16
    add x19, x19, x9
    cmp w3, #SAY_PLACE
    b.eq 1f
    mov x0, x20
    mov x1, x19
    MOV32 w2, LINE
    bl _msg_text
    b 9f
1:  sub sp, sp, #32                     ; the text before it and the rest of the line
    ldr x9, [x20, #KM_A+8]
    ldr x10, [x20, #KM_A+24]
    stp x9, x10, [sp]
    mov x0, x19
    MOV32 w1, LINE
    CSTR x2, "%s%s<--[HERE]"
    bl _snprintf
9:  LEAVE

; run(x0 cstr)
run:
    ENTER
    mov x3, x0
    ADR x9, saidn
    str wzr, [x9]
    adrp x0, cx@PAGE
    ldr x0, [x0, cx@PAGEOFF]
    ADR x1, kc
    ADR x2, src
    mov w4, #4
    CKCALL _cmd_run
    LEAVE
; bare(x0 cstr): takes the codes of colours out of it
bare:
    mov x1, x0
1:  ldrb w9, [x0], #1
    cmp w9, #0xc2
    b.ne 2f
    ldrb w10, [x0]
    cmp w10, #0xa7
    b.ne 2f
    ldrb w10, [x0, #1]
    cbz w10, 2f
    add x0, x0, #2
    b 1b
2:  strb w9, [x1], #1
    cbnz w9, 1b
    ret

; rows(x0 path): every line, and all it says
rows:
    ENTER 16
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP datacmd: no recorded answers\n"
    bl _printf
    LEAVE
1:  mov x19, x0
    ldr x9, [sp]
    add x20, x19, x9                    ; the end; the file ends with a line feed
    mov w21, #0                         ; rows
    mov w22, #0                         ; which answer
    mov w28, #0                         ; of a row that is wrong: said already
    mov x23, #0
2:  cmp x19, x20
    b.hs 8f
    mov x24, x19
    mov x0, x19
    mov w1, #10
    bl _strchr
    strb wzr, [x0]
    add x19, x0, #1
    ldrb w9, [x24], #2
    cmp w9, #'C'
    b.ne 3f
    bl all
    mov x23, x24
    add w21, w21, #1
    mov w22, #0
    mov x0, x23
    bl run
    b 2b
3:  ADR x25, saidn
    ldr w25, [x25]
    ADR x26, said
    lsl x9, x22, #16
    add x26, x26, x9
    cmp w22, w25
    add w22, w22, #1
    b.lo 4f
    CSTR x26, "(nothing)"
    b 5f
4:  mov x0, x26
    bl bare
    mov x0, x26
    mov x1, x24
    bl _strcmp
    cmp w0, #0
    b.eq 6f
5:  sub sp, sp, #32
    stp x23, x24, [sp]
    str x26, [sp, #16]
    CSTR x0, "%s\n  wants %.600s\n  gives %.600s\n"
    bl _printf
    add sp, sp, #32
    mov x0, #0
    b 7f
6:  mov x0, #1
7:  CHECK "an answer as recorded", x0
    b 2b
8:  bl all
    sub sp, sp, #16
    str x21, [sp]
    CSTR x0, "rows: %lld\n"
    bl _printf
    add sp, sp, #16
    cmp w21, #200
    cset x0, hs
    CHECK "enough rows", x0
    LEAVE
; all(x23 line or 0, w22 answers compared): nothing more was said
all:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz x23, 1f
    ADR x9, saidn
    ldr w9, [x9]
    cmp w9, w22
    cset x0, eq
    b.eq 2f
    sub sp, sp, #16
    str x23, [sp]
    CSTR x0, "%s\n  says more than recorded\n"
    bl _printf
    add sp, sp, #16
    mov x0, #0
2:  CHECK "nothing more is said", x0
1:  ldp x29, x30, [sp], #16
    ret

.macro RUN text
    CSTR x0, "\text"
    bl run
.endm
; gamecmd.s has these; here nothing is a block or an entity
.globl _gc_be_put, _gc_be_get, _gc_ent_put, _gc_ent_get
.p2align 2
_gc_be_put:
_gc_be_get:
_gc_ent_put:
_gc_ent_get:
    mov w0, #0
    ret
.section __TEXT,__const
wrapped: .byte 10,0,0, 9,0,1,'w',10,0,0,0,2, 10,0,0,3,0,0,0,0,0,5,0,0, 3,0,0,0,0,0,6,1,0,1,'b',7,0, 0
wrapped_end:
.p2align 2
wrapped_n: .long wrapped_end - wrapped
.text
.macro SAYS text, name                  ; the first thing it said ends with that, colours and all. The words before are the game's
    ADR x0, said
    CSTR x1, "\text"
    bl ends
    CHECK "\name", x0
.endm
; ends(x0 text, x1 its end) -> x0 1 or 0
ends:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    mov x9, x0
    mov x0, #0
    subs x9, x21, x9
    b.lo 9f
    add x0, x19, x9
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    cbnz x0, 8f
9:  sub sp, sp, #16                     ; on a failure: what it said instead
    str x19, [sp]
    CSTR x0, "  said: %s\n"
    bl _printf
    add sp, sp, #16
    mov x0, #0
8:  LEAVE
; dump(x0 buf): all storages with their names
dump:
    ENTER
    mov x19, x0
    strb wzr, [x19]
    mov w20, #0
1:  mov w2, w20
    bl _data_list
    cbz x0, 9f
    mov x21, x0
    ADR x0, nobody
    bl _nt_begin
    mov x0, x21
    bl _data_get
    mov w1, #NP_PRETTY
    mov x2, #0
    bl _nt_text
    sub sp, sp, #16
    mov x22, x0
    stp x21, x22, [sp]
    mov x0, x19
    bl _strlen
    add x0, x19, x0
    MOV32 w1, 16384
    CSTR x2, "%s=%s\n"
    bl _snprintf
    add sp, sp, #16
    add w20, w20, #1
    cmp w20, #3                         ; three of them fill the buffer
    b.lo 1b
9:  mov w0, w20
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP datacmd: no data pack\n"
    bl _printf
    b 9f
1:  bl _cmd_new
    adrp x9, cx@PAGE
    str x0, [x9, cx@PAGEOFF]
    ADR x0, rules
    bl _rules_init
    ADR x19, kc
    ADR x9, list
    str x9, [x19, #KC_LIST]
    ADR x9, hook
    str x9, [x19, #KC_HOOK]
    ADR x9, store
    str x9, [x19, #KC_OP+8*K_STORE]
    ADR x9, say
    str x9, [x19, #KC_SAY]
    ADR x9, nobody
    str x9, [x19, #KC_ENTS]
    ADR x9, nobody
    str x9, [x19, #KC_VIEW]
    ADR x9, nobody
    str x9, [x19, #KC_TEST]
    ADR x9, nobody
    str x9, [x19, #KC_LOOK]
    ADR x9, rules
    str x9, [x19, #KC_RULES]
    ADR x9, src
    CSTR x10, "minecraft:overworld"
    CSTR x11, "Server"
    stp x10, x11, [x9, #CS_DIM]
    CSTR x0, "build/t_gamecmd/answers/data.rows"
    bl rows

    ; colours, by TextComponentTagVisitor: names aqua, texts green, numbers gold, their letters red
    RUN "data merge storage c:c {a:1b,b:\"x\",c:[I;5],d:[2L,3s]}"
    RUN "data get storage c:c a"
    SAYS "\302\24761\302\247cb\302\247r", "colours of a number"
    RUN "data get storage c:c"
    SAYS "{\302\247ba\302\247r: \302\24761\302\247cb\302\247r, \302\247bb\302\247r: \"\302\247ax\302\247r\", \302\247bc\302\247r: [\302\247cI\302\247r; \302\24765\302\247r], \302\247bd\302\247r: [\302\24762\302\247cL\302\247r, \302\24763\302\247cs\302\247r]}", "colours of a compound"
    ; far down only dots are printed
    RUN "data modify storage c:deep a set value [[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[[1]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]]"
    RUN "data get storage c:deep a"
    ADR x0, said
    bl bare
    ADR x0, said
    CSTR x1, "[<...>]]"
    bl _strstr
    CHECK "dots 64 lists down", x0
    RUN "data merge storage c:c {pair:\"a\360\237\230\200\"}"     ; half of a pair is no text: from_utf16_lossy
    RUN "data modify storage c:c half set string storage c:c pair 1 2"
    RUN "data get storage c:c half"
    SAYS "\"\302\247a\357\277\275\302\247r\"", "half a pair"
    RUN "data modify storage c:new a[0].x set value 1"              ; NbtPath.descend: no element to go on from
    SAYS " a[0]", "nothing on the way"
    RUN "data modify storage c:c wrap set value {\"\":5}"         ; typed names are never empty (nbt_snbt.rs, compound)
    RUN "data get storage c:c wrap"
    SAYS " wrap", "an empty name cannot be typed"
    ; but a file may have one: [{"":5},{"":6,b:7b}] is written as [{"":{"":5}},{"":6,b:7b}], and read as what it was
    mov x0, #0
    bl _nt_begin
    ADR x0, wrapped
    ADR x9, wrapped_n
    ldr w1, [x9]
    bl _nt_parse
    mov x20, x0
    CSTR x1, "w"
    bl _nt_get
    ldr x9, [x0, #NT_V]
    ldr x9, [x9]
    ldp w10, w11, [x9, #NT_TYPE]
    cmp w10, #10
    ccmp w11, #1, #0, eq
    cset x0, eq
    CHECK "a compound with an empty name is read", x0
    mov x0, x20
    bl _nt_bytes
    ADR x9, wrapped_n
    ldr w2, [x9]
    cmp x1, x2
    cset x21, eq
    ADR x1, wrapped
    bl _memcmp
    cmp w0, #0
    csel x0, x21, xzr, eq
    CHECK "a compound with an empty name is written", x0
    ; an empty storage is none, and a name is suggested once
    RUN "data remove storage c:deep a"
    mov w20, #0
2:  mov w2, w20
    bl _data_list
    cbz x0, 3f
    add w20, w20, #1
    CSTR x1, "c:deep"
    bl _strcmp
    cmp w0, #0
    cset x0, ne
    CHECK "an emptied storage is not offered", x0
    b 2b
3:  cmp w20, #8
    cset x0, hs
    CHECK "storages are offered", x0

    ; to files and back, two namespaces and lists of mixed types
    ADR x0, before
    bl dump
    CHECK "storages to save", x0
    CKCALL _data_save
    cmp w0, #0
    cset x0, eq
    CHECK "saved", x0
    bl _data_clear
    mov w2, #0
    bl _data_list
    cmp x0, #0
    cset x0, eq
    CHECK "a world that is left leaves nothing", x0
    CKCALL _data_load
    RUN "data get storage u:m l[2]"
    SAYS "[\302\24769\302\247r]", "a mixed list was read"
    RUN "data get storage c:c b"
    SAYS "\"\302\247ax\302\247r\"", "another namespace was read"
    mov w20, #0
    ADR x19, said
    mov w21, #0
4:  mov w2, w21                         ; and all of those that were written down before
    bl _data_list
    cbz x0, 5f
    add w21, w21, #1
    mov x22, x0
    ADR x0, before
    mov x1, x22
    bl _strstr
    cbz x0, 4b
    mov x23, x0
    ADR x0, nobody
    bl _nt_begin
    mov x0, x22
    bl _data_get
    mov w1, #NP_PRETTY
    mov x2, #0
    bl _nt_text
    mov x24, x1
    mov x25, x0
    mov x0, x22
    bl _strlen
    add x23, x23, x0
    add x0, x23, #1
    mov x1, x25
    mov x2, x24
    bl _strncmp
    cmp w0, #0
    cset x0, eq
    CHECK "a storage as it was saved", x0
    add w20, w20, #1
    b 4b
5:  cmp w20, #3
    cset x0, hs
    CHECK "three compared", x0
    bl _data_clear
9:  CSTR x0, "datacmd"
    bl _t_done
    LEAVE
