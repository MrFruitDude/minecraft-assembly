.include "macros.inc"
.include "parity.inc"
.include "command.inc"

; ---------------------------------------------------------------- layouts
; CX: one parser with its memory
.set CX_CUR, 0               ; read position, a pointer into the copy of the input
.set CX_STR, 8
.set CX_END, 16
.set CX_AP, 24               ; arena: next free byte, end, start
.set CX_AE, 32
.set CX_BASE, 40
.set CX_ERR, 48              ; the current error, a KM. Its cursor is a pointer in CX_ECUR until reported
.set CX_ECUR, 192            ; 0 for none
.set CX_SF, 200              ; SNBT: where the furthest literal was expected, and which
.set CX_SFX, 208
.set CX_SDEPTH, 216
.set CX_VISITS, 220
.set CX_LEVEL, 224           ; permission level
.set CX_ALLOWSEL, 228        ; selectors allowed
.set CX_JFP, 232             ; frame to leave to when the arena is full
.set CX_SSP, 240             ; SNBT: the last string as written, between its quotes
.set CX_SSL, 248
.set CX_PATH, 256            ; AV* of the last node parsed
.set CX_CMD, 264             ; command id
.set CX_SG, 272              ; what can come next, for suggestions: kind and the position it starts at
.set CX_SGP, 280
.set CX_SGA, 288             ; extra: prefix or block
.set CX_SGB, 296             ; extra: name of the block property
.set CX_SUGV, 304            ; array of SU, MAX_SUGG long
.set CX_SUGS, 312            ; start of the text they replace
.set CX_CB, 320              ; KC* callbacks
.set CX_SRC, 328             ; CS* source of the running command
.set CX_ARGS, 336            ; AV*[] in order
.set CX_NARGS, 344
.set CX_DEPTH, 348
.set CX_SELL, 352            ; SL* of the last selector read
.set CX_FORKED, 360
.set CX_RES, 368             ; result of the last command
.set CX_T0, 376              ; scratch of Sfloat
.set CX_T1, 384
.set CX_SUGN, 392            ; suggestions so far
.set CX_REM, 400             ; the text they are matched with, in lower case
.set CX_NERR, 408            ; errors of the last parse
.set CX_MSG, 416             ; message being made
.set CX_AVC, 424              ; AV* last node of the command that runs
.set CX_LFP, 432              ; frame of the innermost Lpcall
.set CX_NRUN, 440             ; commands run so far
.set CX_RET, 444              ; RET_*: "return" has run in this line, and its value
.set CX_RETV, 448
.set CX_CBK, 452             ; CB_* of the leaf that runs, and its value
.set CX_CBV, 456
.set CX_FNST, 460            ; u32 1 = the sources of "function" have all said that they start
.set CX_OWNED, 464           ; memory of its own that _cmd_child_end gives back
.set CX_NGOOD, 472           ; u32 results of this line that were a success: what a command block counts
; RL: a game rule, as options.s has them
.set RL_NAME, 0
.set RL_TYPE, 16             ; 0 bool, 1 int
.set RL_DEF, 20
.set RL_MIN, 24
.set RL_MAX, 28
.set ARENA_SIZE, 16 << 20
.set CHILD_LEAST, 2 << 20      ; less than this is free: a function gets memory of its own
.set MAX_INPUT, 32767
.set MAX_SUGG, 4096

.macro GC r
    ldr \r, [x28, #CX_CUR]
.endm
.macro SC r
    str \r, [x28, #CX_CUR]
.endm
; small frame: x19-x24
.macro PU n=0
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
.if \n
    sub sp, sp, #\n
.endif
.endm
.macro PO
    mov sp, x29
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp x29, x30, [sp], #64
    ret
.endm
; error \key at the read position, w0 = -1
.macro ERR key
    CSTR x0, "\key"
    bl Lerr
.endm
; the same after putting the position back to \r
.macro ERRB key, r
    SC \r
    CSTR x0, "\key"
    bl Lerr
.endm
; pointer to a string in a data table
.macro PS text
    .section __TEXT,__cstring,cstring_literals
Lps\@:  .asciz "\text"
    .section __DATA,__const
    .p2align 3
    .quad Lps\@
.endm

; ---------------------------------------------------------------- memory
; Lal(x0 size) -> x0 zeroed, 16-aligned. A full arena abandons the whole parse (Lfull). Keeps x1-x8
Lal:
    add x9, x0, #15
    and x9, x9, #~15
    ldr x0, [x28, #CX_AP]
    add x10, x0, x9
    ldr x11, [x28, #CX_AE]
    cmp x10, x11
    b.hi Lfull
    str x10, [x28, #CX_AP]
    mov x11, x0
1:  cbz x9, 2f
    stp xzr, xzr, [x11], #16
    sub x9, x9, #16
    b 1b
2:  ret
; Leaves to the frame of the function that set CX_JFP with "unknown command" at the start. Every
; function between is dropped; ENTER saved all registers of the caller there
Lfull:
    ldr x9, [x28, #CX_JFP]
    ldr x10, [x28, #CX_BASE]
    add x10, x10, #4096                 ; keep a little room for the error itself
    str x10, [x28, #CX_AP]
    mov x29, x9
    sub sp, x29, #512
    ldr x10, [x28, #CX_STR]
    ERRB "command.unknown.command", x10
    str xzr, [x28, #CX_CMD]
    str xzr, [x28, #CX_SUGN]
    mov x0, #0
    mov w1, #0
    LEAVE
; Lsub(x0 from, x1 to) -> x0 the text between as a C string
Lsub:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    sub x0, x1, x0
    add x0, x0, #1
    bl Lal
    ldp x1, x2, [sp, #16]
    sub x2, x2, x1
    ldp x29, x30, [sp], #32
    b _memcpy
; Lcat(x0 cstr, x1 cstr) -> x0 both together
Lcat:
    PU
    mov x19, x0
    mov x20, x1
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    add x22, x0, #1
    add x0, x21, x22
    bl Lal
    mov x23, x0
    mov x1, x19
    mov x2, x21
    bl _memcpy
    add x0, x23, x21
    mov x1, x20
    mov x2, x22
    bl _memcpy
    mov x0, x23
    PO

; ---------------------------------------------------------------- errors
; Lerr(x0 key) -> w0 -1. The current error becomes key at the read position. Keeps x1-x8
Lerr:
    str x0, [x28, #CX_ERR + KM_KEY]
    str wzr, [x28, #CX_ERR + KM_N]
    GC x9
    str x9, [x28, #CX_ECUR]
    mov w0, #-1
    ret
; one more argument of the current error: Larg(x1 value, w2 type), Largs(x1 cstr), Largi(x1 int)
Largi:
    mov w2, #A_INT
    b Larg
Largs:
    mov w2, #A_STR
Larg:
    ldr w9, [x28, #CX_ERR + KM_N]
    add x10, x28, #CX_ERR + KM_A
    add x10, x10, x9, lsl #4
    uxtw x2, w2
    stp x2, x1, [x10]
    add w9, w9, #1
    str w9, [x28, #CX_ERR + KM_N]
    mov w0, #-1
    ret
; Lnocur: the current error has no place in the input. w0 -1
Lnocur:
    str xzr, [x28, #CX_ECUR]
    mov w0, #-1
    ret
; Lunits(x0 from, x1 to) -> w0 UTF-16 units: one per character, two from U+10000 up
Lunits:
    mov w2, #0
1:  cmp x0, x1
    b.hs 2f
    ldrb w3, [x0], #1
    and w4, w3, #0xc0
    cmp w4, #0x80
    cinc w2, w2, ne
    cmp w3, #0xf0
    ccmp x0, x1, #2, hs
    b.hs 1b
    ldrb w4, [x0]                       ; a lead byte alone is only one
    and w4, w4, #0xc0
    cmp w4, #0x80
    cinc w2, w2, eq
    b 1b
2:  mov w0, w2
    ret

; ---------------------------------------------------------------- reader (cursor.rs)
; Lis_ws(x9 position) -> x10 bytes of the Java whitespace character there, 0 when it is none.
; Character.isWhitespace: 09-0d, 1c-20, U+1680, 2000-2006, 2008-200a, 2028, 2029, 205f, 3000. Uses w11, w12
Lis_ws:
    ldrb w11, [x9]
    mov x10, #1
    sub w12, w11, #9
    cmp w12, #4
    b.ls 9f
    sub w12, w11, #0x1c
    cmp w12, #4
    b.ls 9f
    mov x10, #0
    cmp w11, #0xe1
    b.lo 9f
    cmp w11, #0xe3
    b.hi 9f
    ldrb w12, [x9, #1]
    cbz w12, 9f
    ldrb w10, [x9, #2]
    orr w12, w10, w12, lsl #8
    orr w11, w12, w11, lsl #16          ; the three bytes as one number
    mov x10, #3
    MOV32 w12, 0xe19a80                 ; 1680
    cmp w11, w12
    b.eq 9f
    MOV32 w12, 0xe38080                 ; 3000
    cmp w11, w12
    b.eq 9f
    MOV32 w12, 0xe2819f                 ; 205f
    cmp w11, w12
    b.eq 9f
    MOV32 w12, 0xe28080                 ; 2000
    sub w11, w11, w12
    cmp w11, #0x0a
    b.hi 1f
    cmp w11, #7                         ; 2007 is a no-break space
    b.ne 9f
    b 2f
1:  sub w11, w11, #0x28                 ; 2028, 2029
    cmp w11, #1
    b.ls 9f
2:  mov x10, #0
9:  ret
; Lskipws: past whitespace -> w0 the byte there
Lskipws:
    mov x13, x30
    GC x9
1:  bl Lis_ws
    add x9, x9, x10
    cbnz x10, 1b
    SC x9
    ldrb w0, [x9]
    ret x13
; Lpeek -> w0 byte at the read position, 0 at the end
Lpeek:
    GC x9
    ldrb w0, [x9]
    ret
Lbump:
    GC x9
    add x9, x9, #1
    SC x9
    ret
; Lexpect(w0 char) -> w0 0, or -1 parsing.expected
Lexpect:
    GC x9
    ldrb w10, [x9]
    cmp w10, w0
    b.ne Lexpect_no
    add x9, x9, #1
    SC x9
    mov w0, #0
    ret
Lexpect_no:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]                   ; one character and its NUL
    add x0, sp, #16
    add x1, sp, #17
    bl Lsub
    mov x1, x0
    ERR "parsing.expected"
    bl Largs
    ldp x29, x30, [sp], #32
    ret
; Lunq -> x0 start, x1 end of the run of [A-Za-z0-9_.+-], which is read
Lunq:
    GC x0
    mov x1, x0
1:  ldrb w9, [x1]
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 2f
    orr w10, w9, #0x20
    sub w10, w10, #'a'
    cmp w10, #26
    b.lo 2f
    cmp w9, #'_'
    b.eq 2f
    cmp w9, #'-'
    b.eq 2f
    cmp w9, #'.'
    b.eq 2f
    cmp w9, #'+'
    b.ne 3f
2:  add x1, x1, #1
    b 1b
3:  SC x1
    ret
; Lword -> x0 the unquoted word as a C string
Lword:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lunq
    bl Lsub
    ldp x29, x30, [sp], #16
    ret
; Ltoken -> x0 everything up to the next space as a C string
Ltoken:
    GC x0
    mov x1, x0
1:  ldrb w9, [x1]
    cbz w9, 2f
    cmp w9, #' '
    b.eq 2f
    add x1, x1, #1
    b 1b
2:  SC x1
    b Lsub
; Lclen(x9 position) -> x10 bytes of the character there, at least 1 and never past the NUL
Lclen:
    mov x10, #1
1:  ldrb w11, [x9, x10]
    and w11, w11, #0xc0
    cmp w11, #0x80
    b.ne 2f
    add x10, x10, #1
    b 1b
2:  ret

; Lstring -> w0 0 and x1 cstr, or -1. StringReader.readString: quoted or a word
Lstring:
    PU
    bl Lpeek
    cbz w0, 1f
    cmp w0, #'"'
    b.eq 2f
    cmp w0, #'\''
    b.eq 2f
1:  bl Lword
    mov x1, x0
    mov w0, #0
    PO
2:  mov w19, w0
    bl Lbump
    GC x20
    ldr x9, [x28, #CX_END]
    sub x0, x9, x20
    add x0, x0, #1
    bl Lal
    mov x21, x0
    mov x22, x0
3:  ldrb w9, [x20]
    cbz w9, 6f
    add x20, x20, #1
    cmp w9, w19
    b.eq 5f
    cmp w9, #'\\'
    b.ne 4f
    ldrb w9, [x20]
    cbz w9, 6f
    cmp w9, w19
    b.eq 31f
    cmp w9, #'\\'
    b.ne 7f
31: add x20, x20, #1
4:  strb w9, [x22], #1
    b 3b
5:  SC x20
    mov x1, x21
    mov w0, #0
    PO
6:  SC x20
    ERR "parsing.quote.expected.end"
    PO
7:  ; the character after the backslash is neither the quote nor a backslash
    SC x20
    mov x9, x20
    bl Lclen
    mov x0, x20
    add x1, x20, x10
    bl Lsub
    mov x1, x0
    ERR "parsing.quote.escape"
    bl Largs
    PO

; Lbool -> w0 0 and x1 0/1, or -1
Lbool:
    PU
    GC x19
    bl Lstring
    tbnz w0, #31, 9f
    mov x20, x1
    ldrb w9, [x20]
    cbz w9, 7f
    mov x0, x20
    CSTR x1, "true"
    bl _strcmp
    mov w21, #1
    cbz w0, 1f
    mov x0, x20
    CSTR x1, "false"
    bl _strcmp
    mov w21, #0
    cbnz w0, 8f
1:  mov w0, #0
    mov x1, x21
    PO
7:  ERR "parsing.bool.expected"
    PO
8:  ERRB "parsing.bool.invalid", x19
    mov x1, x20
    bl Largs
9:  PO

; Lplain(x0 cstr, w1 point allowed) -> w0 1 when it is -?digits, or with one point and a digit
; somewhere. That is what is left to check in a run of [0-9.-]
Lplain:
    ldrb w9, [x0]
    cmp w9, #'-'
    cinc x0, x0, eq
    mov w2, #0                          ; digits
1:  ldrb w9, [x0], #1
    sub w10, w9, #'0'
    cmp w10, #10
    b.hs 2f
    add w2, w2, #1
    b 1b
2:  cmp w9, #'.'
    b.ne 3f
    cbz w1, 4f
    mov w1, #0
    b 1b
3:  cbnz w9, 4f
    cmp w2, #0
    cset w0, ne
    ret
4:  mov w0, #0
    ret
; Lto_long(x0 cstr that Lplain accepts, w1 0 for int, 1 for long) -> w0 1 and x1, or 0 out of range
Lto_long:
    mov x2, #0
    mov x3, #10
    ldrb w9, [x0]
    cmp w9, #'-'
    cset x4, eq
    add x0, x0, x4
1:  ldrb w9, [x0], #1
    cbz w9, 2f
    sub w9, w9, #'0'
    umulh x10, x2, x3
    mul x2, x2, x3
    adds x2, x2, x9
    cinc x10, x10, cs
    cbz x10, 1b
    b 3f
2:  mov x5, #0x7fffffff
    mov x6, #0x7fffffffffffffff
    cmp w1, #0
    csel x5, x5, x6, eq
    add x5, x5, x4                      ; a minus reaches one further
    cmp x2, x5
    b.hi 3f
    cmp x4, #0
    cneg x1, x2, ne
    mov w0, #1
    ret
3:  mov w0, #0
    ret

; Lnumber(w0 0 int, 1 long, 2 double, 3 float) -> w0 0 and x1 the value (bits), or -1. Reader::number
Lnumber:
    PU
    mov w19, w0
    GC x20
    mov x21, x20
1:  ldrb w9, [x21]
    sub w10, w9, #'-'                   ; - . / 0-9
    cmp w10, #12
    b.hi 2f
    cmp w9, #'/'
    b.eq 2f
    add x21, x21, #1
    b 1b
2:  SC x21
    cmp x21, x20
    b.eq 7f
    mov x0, x20
    mov x1, x21
    bl Lsub
    mov x22, x0
    cmp w19, #2
    cset w1, hs
    bl Lplain
    cbz w0, 8f
    mov x0, x22
    mov x1, #0
    cmp w19, #2
    b.eq 3f
    b.hi 4f
    mov w1, w19
    bl Lto_long
    cbz w0, 8f
    b 5f
3:  bl _strtod
    fmov x1, d0
    b 5f
4:  bl _strtof
    fmov w1, s0
5:  mov w0, #0
    PO
7:  adrp x9, Lnum_expected@PAGE
    add x9, x9, Lnum_expected@PAGEOFF
    ldr x0, [x9, x19, lsl #3]
    bl Lerr
    PO
8:  SC x20
    adrp x9, Lnum_invalid@PAGE
    add x9, x9, Lnum_invalid@PAGEOFF
    ldr x0, [x9, x19, lsl #3]
    bl Lerr
    mov x1, x22
    bl Largs
    PO
.section __DATA,__const
.p2align 3
Lnum_expected:
    PS "parsing.int.expected"
    PS "parsing.long.expected"
    PS "parsing.double.expected"
    PS "parsing.float.expected"
Lnum_invalid:
    PS "parsing.int.invalid"
    PS "parsing.long.invalid"
    PS "parsing.double.invalid"
    PS "parsing.float.invalid"
.text

; Lbounds(w0 0 int, 2 double, 3 float, x1 out: lo, hi, w2 swap check) -> w0 0 and the bounds, or -1.
; out is {bits lo, bits hi, u32 has lo, u32 has hi}. args::read_bounds: a, a.., ..b, a..b
Lbounds:
    PU 16
    mov w19, w0
    mov x20, x1
    mov w21, w2
    GC x22
    stp xzr, xzr, [x20]
    str xzr, [x20, #16]
    ldrb w9, [x22]
    cbz w9, 7f
    mov w23, #0
1:  ; one side: digits, minus, and a point not followed by another
    GC x24
2:  ldrb w9, [x24]
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 3f
    cmp w9, #'-'
    b.eq 3f
    cmp w9, #'.'
    b.ne 4f
    ldrb w9, [x24, #1]
    cmp w9, #'.'
    b.eq 4f
3:  add x24, x24, #1
    b 2b
4:  GC x0
    SC x24
    cmp x0, x24
    b.eq 5f
    mov x1, x24
    bl Lsub
    str x0, [sp]
    cmp w19, #0
    cset w1, ne
    bl Lplain
    cbz w0, 8f
    ldr x0, [sp]
    mov x1, #0
    cbz w19, 41f
    cmp w19, #2
    b.eq 42f
    bl _strtof
    fcvt d0, s0
    b 43f
42: bl _strtod
43: fmov x1, d0
    b 44f
41: bl Lto_long
    cbz w0, 8f
44: str x1, [x20, x23, lsl #3]
    add x9, x20, #16
    mov w10, #1
    str w10, [x9, x23, lsl #2]
5:  cbnz w23, 6f
    ldrb w9, [x24]
    ldrb w10, [x24, #1]
    cmp w9, #'.'
    b.ne 51f
    cmp w10, #'.'
    b.ne 51f
    add x24, x24, #2
    SC x24
    mov w23, #1
    b 1b
51: ldr x9, [x20]                       ; a single number is both ends
    ldr w10, [x20, #16]
    str x9, [x20, #8]
    str w10, [x20, #20]
6:  ldr x9, [x20, #16]
    cbz x9, 7f
    cbz w21, 9f
    cmp x9, #0
    ldp w10, w11, [x20, #16]
    and w10, w10, w11
    cbz w10, 9f
    ldp x10, x11, [x20]
    cbnz w19, 61f
    cmp x10, x11
    b.gt 65f
    b 9f
61: fmov d0, x10
    fmov d1, x11
    fcmp d0, d1
    b.le 9f
65: ERRB "argument.range.swapped", x22
    PO
7:  ERRB "argument.range.empty", x22
    PO
8:  SC x22
    adrp x9, Lnum_invalid@PAGE
    add x9, x9, Lnum_invalid@PAGEOFF
    ldr x0, [x9, x19, lsl #3]
    bl Lerr
    ldr x1, [sp]
    bl Largs
    PO
9:  mov w0, #0
    PO

; Lident -> w0 0 and x1 "namespace:path" as a C string, or -1 argument.id.invalid at the start.
; args::read_identifier: a run of [a-z0-9_.:/-], one colon at most, no slash in the namespace
Lident:
    PU
    GC x19
    mov x20, x19
    mov x21, #0                         ; the colon
    mov w22, #0                         ; bad
1:  ldrb w9, [x20]
    sub w10, w9, #'a'
    cmp w10, #26
    b.lo 4f
    sub w10, w9, #'-'                   ; - . / 0-9 :
    cmp w10, #13
    b.ls 2f
    cmp w9, #'_'
    b.ne 5f
    b 4f
2:  cmp w9, #':'
    b.ne 4f
    cbz x21, 3f
    mov w22, #1
3:  mov x21, x20
4:  add x20, x20, #1
    b 1b
5:  SC x20
    cbnz w22, 8f
    mov x9, x19
    cbz x21, 7f
6:  cmp x9, x21
    b.hs 61f
    ldrb w10, [x9], #1
    cmp w10, #'/'
    b.eq 8f
    b 6b
61: cmp x21, x19
    b.eq 62f
    mov x0, x19
    mov x1, x20
    bl Lsub
    b 9f
62: add x19, x19, #1                    ; ":x" is minecraft:x
7:  mov x0, x19
    mov x1, x20
    bl Lsub
    mov x1, x0
    CSTR x0, "minecraft:"
    bl Lcat
9:  mov x1, x0
    mov w0, #0
    PO
8:  ERRB "argument.id.invalid", x19
    PO

; Luuid(x0 cstr) -> w0 1 when UUID.fromString takes it, x1 and x2 the halves: five hex groups, 36
; characters at most
Luuid:
    ENTER 64
    mov x19, x0
    bl _strlen
    cmp x0, #36
    b.hi 8f
    mov x20, #0
1:  mov x21, #0
    mov w22, #0
2:  ldrb w9, [x19], #1
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 3f
    orr w10, w9, #0x20
    sub w10, w10, #'a'
    cmp w10, #6
    b.hs 4f
    add w10, w10, #10
3:  add x21, x10, x21, lsl #4
    add w22, w22, #1
    b 2b
4:  cbz w22, 8f
    cmp w22, #16
    b.hi 8f
    str x21, [sp, x20, lsl #3]
    add x20, x20, #1
    cmp x20, #5
    b.eq 5f
    cmp w9, #'-'
    b.eq 1b
    b 8f
5:  cbnz w9, 8f
    ldp x9, x10, [sp]
    ldp x11, x12, [sp, #16]
    ldr x13, [sp, #32]
    and x10, x10, #0xffff
    and x11, x11, #0xffff
    orr x1, x11, x10, lsl #16
    orr x1, x1, x9, lsl #32
    and x13, x13, #0xffffffffffff
    orr x2, x13, x12, lsl #48
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- SNBT (horizon-core/src/nbt_snbt.rs)
; Checks a value and reads past it. The text itself is what commands hand on. Types as in the tag ids:
; 1 byte, 2 short, 3 int, 4 long, 5 float, 6 double, 7 bytes, 8 string, 9 list, 10 compound, 11 ints, 12 longs
; Ltag -> w0 type, or -1. parse_tag_argument
Ltag:
    PU
    str xzr, [x28, #CX_SF]
    str wzr, [x28, #CX_SDEPTH]
    bl Sval
    tbz w0, #31, 9f
    ; the furthest place where a literal was missing wins over the error itself
    ldr x9, [x28, #CX_SF]
    cbz x9, 8f
    ldr w10, [x28, #CX_SDEPTH]
    tbnz w10, #31, 8f                   ; nested too deep
    ldr x10, [x28, #CX_ECUR]
    cmp x9, x10
    b.lo 8f
    SC x9
    ERR "argument.literal.incorrect"
    ldr x1, [x28, #CX_SFX]
    bl Largs
8:  ldr x9, [x28, #CX_ECUR]
    SC x9
    mov w0, #-1
9:  PO
; Lcompound -> w0 10 or -1. parse_compound_argument
Lcompound:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Ltag
    tbnz w0, #31, 9f
    cmp w0, #10
    b.eq 9f
    ERR "argument.nbt.expected.compound"
9:  ldp x29, x30, [sp], #16
    ret

; Srec(x0 what): a literal was expected here. The first one at the furthest place stays
Srec:
    GC x9
    ldr x10, [x28, #CX_SF]
    cmp x9, x10
    b.ls 1f
    stp x9, x0, [x28, #CX_SF]
1:  ret
; Seat(w0 char) -> w0 1 when it comes next, after whitespace, and is read. Otherwise nothing moves
Seat:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #24]
    mov w19, w0
    GC x9
    str x9, [sp, #16]
    bl Lskipws
    cmp w0, w19
    b.ne 1f
    bl Lbump
    mov w0, #1
    b 2f
1:  ldr x9, [sp, #16]
    SC x9
    mov w0, #0
2:  ldr x19, [sp, #24]
    ldp x29, x30, [sp], #32
    ret
; Salt(w0 lower-case char, x1 what) -> w0 1 when it (or its capital, for letters) comes next and is
; read, else records what is missing. eat_alternative
Salt:
    PU
    mov w19, w0
    mov x20, x1
    GC x21
    bl Lskipws
    cmp w0, w19
    b.eq 1f
    sub w9, w19, #'a'
    cmp w9, #26
    b.hs 2f
    orr w0, w0, #0x20
    cmp w0, w19
    b.ne 2f
1:  bl Lbump
    mov w0, #1
    PO
2:  mov x0, x20
    bl Srec
    SC x21
    mov w0, #0
    PO
; Sexp(w0 char) -> w0 0, or -1 with argument.literal.incorrect
Sexp:
    PU 16
    mov w19, w0
    bl Seat
    cbnz w0, 1f
    bl Lskipws
    str x19, [sp]
    mov x0, sp
    add x1, sp, #1
    bl Lsub
    mov x1, x0
    ERR "argument.literal.incorrect"
    bl Largs
    PO
1:  mov w0, #0
    PO
; Slow -> w0 the next character after whitespace, in lower case
Slow:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lskipws
    sub w9, w0, #'A'
    cmp w9, #26
    b.hs 1f
    add w0, w0, #32
1:  ldp x29, x30, [sp], #16
    ret
; Senter -> w0 0, or -1 at 512 levels
Senter:
    ldr w9, [x28, #CX_SDEPTH]
    cmp w9, #512
    b.hs 1f
    add w9, w9, #1
    str w9, [x28, #CX_SDEPTH]
    mov w0, #0
    ret
1:  mov w9, #-1
    str w9, [x28, #CX_SDEPTH]
    CSTR x0, "arguments.nbtpath.too_deep"
    b Lerr
Sleave:
    ldr w9, [x28, #CX_SDEPTH]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x28, #CX_SDEPTH]
1:  ret

Sval:
    PU
    bl Lskipws
    cmp w0, #'{'
    b.eq 1f
    cmp w0, #'['
    b.eq 2f
    cmp w0, #'"'
    b.eq 3f
    cmp w0, #'\''
    b.eq 3f
    sub w9, w0, #'0'
    cmp w9, #10
    b.lo 4f
    sub w9, w0, #'+'                    ; + , - .
    cmp w9, #3
    b.hi 5f
    cmp w9, #1
    b.ne 4f
5:  bl Sword
    PO
4:  bl Snum
    PO
3:  bl Sstr
    PO
1:  bl Senter
    tbnz w0, #31, 9f
    bl Scomp
    b 8f
2:  bl Senter
    tbnz w0, #31, 9f
    bl Slist
8:  mov w19, w0
    bl Sleave
    mov w0, w19
9:  PO

; a string or a key. The text between the quotes goes to CX_SSP
Sstr:
    PU
    bl Lskipws
    cmp w0, #'"'
    b.eq 1f
    cmp w0, #'\''
    b.eq 1f
    CSTR x0, "\""
    bl Srec
    bl Sunq
    PO
1:  mov w19, w0
    bl Lbump
    GC x20
2:  GC x9
    ldrb w0, [x9]
    cbz w0, 8f
    add x10, x9, #1
    SC x10
    cmp w0, w19
    b.eq 3f
    cmp w0, #'\\'
    b.ne 2b
    bl Sesc
    tbz w0, #31, 2b
    PO
3:  sub x9, x9, x20
    stp x20, x9, [x28, #CX_SSP]
    mov w0, #8
    PO
8:  ERR "snbt.parser.invalid_string_contents"
    PO
; an unquoted string: at least one character
Sunq:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lskipws
    bl Lunq
    subs x9, x1, x0
    b.eq 1f
    stp x0, x9, [x28, #CX_SSP]
    mov w0, #8
    b 2f
1:  ERR "snbt.parser.expected_unquoted_string"
2:  ldp x29, x30, [sp], #16
    ret
; what follows a backslash
Sesc:
    PU
    bl Lskipws
    GC x19
    cbz w0, 7f
    bl Lbump
    mov w20, #2
    cmp w0, #'x'
    b.eq 2f
    mov w20, #4
    cmp w0, #'u'
    b.eq 2f
    mov w20, #8
    cmp w0, #'U'
    b.eq 2f
    cmp w0, #'N'
    b.eq 5f
    adrp x9, Lesc@PAGE
    add x9, x9, Lesc@PAGEOFF
1:  ldrb w10, [x9], #1
    cbz w10, 7f
    cmp w10, w0
    b.ne 1b
    mov w0, #0
    PO
2:  GC x21
    mov x9, x21
    mov w22, w20
    mov w11, #0
3:  ldrb w10, [x9]
    sub w12, w10, #'0'
    cmp w12, #10
    b.lo 4f
    orr w12, w10, #0x20
    sub w12, w12, #'a'
    cmp w12, #6
    b.hs 6f
    add w12, w12, #10
4:  add w11, w12, w11, lsl #4
    add x9, x9, #1
    subs w22, w22, #1
    b.ne 3b
    SC x9
    mov w0, #0
    MOV32 w12, 0x10ffff
    cmp w11, w12
    b.ls 9f
    ; U+XXXXXXXX
    sub sp, sp, #32
    str x11, [sp]
    add x0, sp, #16
    mov x1, #16
    CSTR x2, "U+%08X"
    bl _snprintf
    add x0, sp, #16
    add x1, sp, #26
    bl Lsub
    mov x1, x0
    ERR "snbt.parser.invalid_codepoint"
    bl Largs
9:  PO
5:  ; \N{NAME}. The table of character names is not here: any name passes
    mov w0, #'{'
    bl Sexp
    tbnz w0, #31, 9b
    GC x9
    mov x10, x9
51: ldrb w11, [x9]
    sub w12, w11, #'0'
    cmp w12, #10
    b.lo 52f
    orr w12, w11, #0x20
    sub w12, w12, #'a'
    cmp w12, #26
    b.lo 52f
    cmp w11, #'-'
    b.eq 52f
    cmp w11, #' '
    b.ne 53f
52: add x9, x9, #1
    b 51b
53: SC x9
    cmp x9, x10
    b.ne 54f
    cmp w11, #'}'
    b.ne 54f
    ERR "snbt.parser.invalid_character_name"
    PO
54: mov w0, #'}'
    bl Sexp
    PO
6:  ERRB "snbt.parser.expected_hex_escape", x21
    mov w1, w20
    bl Largi
    PO
7:  ERRB "argument.literal.incorrect", x19
    CSTR x1, "b"
    bl Largs
    PO
.section __TEXT,__const
Lesc: .asciz "bstnfr\\'\""
.text

Scomp:
    PU
    bl Lbump
    mov w0, #'}'
    bl Seat
    cbnz w0, 8f
1:  bl Sstr
    tbnz w0, #31, 9f
    ldr x19, [x28, #CX_SSL]
    mov w0, #':'
    bl Sexp
    tbnz w0, #31, 9f
    bl Sval
    tbnz w0, #31, 9f
    cbz x19, 7f
    mov w0, #'}'
    bl Seat
    cbnz w0, 8f
    mov w0, #','
    bl Sexp
    tbnz w0, #31, 9f
    mov w0, #'}'
    bl Seat
    cbz w0, 1b
8:  mov w0, #10
9:  PO
7:  ERR "snbt.parser.empty_key"
    PO

Slist:
    PU
    bl Lbump
    GC x19
    bl Lskipws
    mov w20, #0                         ; B, I and L start an array when a ; follows
    cmp w0, #'B'
    b.eq 1f
    mov w20, #2
    cmp w0, #'I'
    b.eq 1f
    mov w20, #3
    cmp w0, #'L'
    b.eq 1f
    CSTR x0, "B"
    bl Srec
    b 2f
1:  bl Lbump
    mov w0, #';'
    CSTR x1, ";"
    bl Salt
    cbnz w0, 3f
2:  SC x19
    mov w0, #']'
    bl Svals
    tbnz w0, #31, 9f
    mov w0, #9
9:  PO
3:  mov w0, #']'
    bl Seat
    cbnz w0, 8f
4:  mov w0, #1
    mov w1, w20
    bl Sint
    tbnz w0, #31, 9b
    mov w0, #']'
    bl Seat
    cbnz w0, 8f
    mov w0, #','
    bl Sexp
    tbnz w0, #31, 9b
    mov w0, #']'
    bl Seat
    cbz w0, 4b
8:  mov w0, #7                          ; 7, 11, 12
    cmp w20, #2
    b.lo 81f
    add w0, w20, #9
81: PO

; Svals(w0 end character) -> w0 count and w1 type of the first, or -1
Svals:
    PU 16
    mov w19, w0
    mov w20, #0
    mov w21, #0
    bl Seat
    cbnz w0, 8f
1:  bl Sval
    tbnz w0, #31, 9f
    cmp w20, #0
    csel w21, w0, w21, eq
    b.ne 2f
    ldp q0, q1, [x28, #CX_SSP]          ; the first string, for uuid()
    str q0, [sp]
2:  add w20, w20, #1
    mov w0, w19
    bl Seat
    cbnz w0, 8f
    mov w0, #','
    bl Sexp
    tbnz w0, #31, 9f
    mov w0, w19
    bl Seat
    cbz w0, 1b
8:  ldr q0, [sp]
    str q0, [x28, #CX_SSP]
    mov w0, w20
    mov w1, w21
9:  PO

Sword:
    PU 16
    bl Sunq
    tbnz w0, #31, 9f
    ldp x19, x20, [x28, #CX_SSP]
    mov w0, #'('
    CSTR x1, "("
    bl Salt
    cbnz w0, 5f
    mov x0, x19
    CSTR x1, "true"
    cmp x20, #4
    b.eq 1f
    CSTR x1, "false"
    cmp x20, #5
    b.ne 2f
1:  mov x2, x20
    bl _strncasecmp
    mov w9, w0
    mov w0, #1
    cbz w9, 9f
2:  ldrb w9, [x19]
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 3f
    sub w10, w9, #'+'
    cmp w10, #3
    b.ls 3f
    stp x19, x20, [x28, #CX_SSP]
    mov w0, #8
9:  PO
3:  ERR "snbt.parser.invalid_unquoted_start"
    PO
5:  ; an operation: bool(x), uuid(s)
    bl Senter
    tbnz w0, #31, 9b
    mov w0, #')'
    bl Svals
    mov w21, w0
    mov w22, w1
    bl Sleave
    mov w0, w21
    tbnz w0, #31, 9b
    cmp w21, #1
    b.ne 7f
    cmp x20, #4
    b.ne 7f
    ldr w9, [x19]
    MOV32 w10, 0x6c6f6f62               ; "bool"
    cmp w9, w10
    b.eq 51f
    MOV32 w10, 0x64697575               ; "uuid"
    cmp w9, w10
    b.ne 7f
    cmp w22, #8
    b.ne 52f
    ldp x0, x1, [x28, #CX_SSP]
    add x1, x0, x1
    bl Lsub
    bl Luuid
    cbz w0, 52f
    mov w0, #11
    PO
51: mov w0, #1
    cmp w22, #6
    b.ls 9b
    ERR "snbt.parser.expected_number_or_boolean"
    PO
52: ERR "snbt.parser.expected_string_uuid"
    PO
7:  ; word/count
    mov x0, x19
    add x1, x19, x20
    bl Lsub
    mov x23, x0
    mov w9, #'/'
    strb w9, [sp]
    add x0, sp, #1
    mov w1, w21
    bl _rt_itoa
    mov x0, x23
    mov x1, sp
    bl Lcat
    mov x1, x0
    ERR "snbt.parser.no_such_operation"
    bl Largs
    PO

; a value that starts like a number: float, integer, or after all a word
Snum:
    PU
    bl Sfloat
    cbnz w0, 9f                         ; a type or an error
    GC x19
    mov w0, #0
    mov w1, #-1
    bl Sint
    cmn w0, #2
    b.eq 8f                             ; read, but out of range: no second try
    tbz w0, #31, 9f
    ; the word it may be. Errors compare by how far they got
    ldp x20, x21, [x28, #CX_SF]
    add x0, x28, #CX_ERR
    bl Lsave_err
    mov x22, x0
    SC x19
    bl Sword
    tbz w0, #31, 9f
    ldr x9, [x22, #KM_SIZE]             ; where the integer failed
    ldr x10, [x28, #CX_SF]
    cbz x10, 1f
    cmp x10, x9
    b.hi 1f
    stp x20, x21, [x28, #CX_SF]
1:  ldr x10, [x28, #CX_ECUR]
    cmp x10, x9
    b.hi 8f
    mov x0, x22
    bl Lload_err
8:  mov w0, #-1
9:  PO
; Lsave_err -> x0 a copy of the current error in the arena. Lload_err(x0 copy) puts it back, w0 -1
Lsave_err:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, #KM_SIZE + 16
    bl Lal
    add x9, x28, #CX_ERR
    mov x10, x0
    mov w11, #KM_SIZE + 16
1:  ldr q0, [x9], #16
    str q0, [x10], #16
    subs w11, w11, #16
    b.ne 1b
    ldp x29, x30, [sp], #16
    ret
Lload_err:
    add x9, x28, #CX_ERR
    ldr x12, [x28, #CX_SF]              ; shares the last 16 bytes with CX_ECUR
    mov w11, #KM_SIZE
1:  ldr q0, [x0], #16
    str q0, [x9], #16
    subs w11, w11, #16
    b.ne 1b
    ldr x10, [x0]
    str x10, [x28, #CX_ECUR]
    mov w0, #-1
    ret

; Sdig(w0 radix) -> w0 0 and x1 start, x2 end (equal when there are none), or -1. Digits and underscores
Sdig:
    PU
    mov w19, w0
    bl Lskipws
    GC x20
    mov x21, x20
1:  ldrb w9, [x21]
    cmp w9, #'_'
    b.eq 3f
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 2f
    orr w10, w9, #0x20
    sub w10, w10, #'a'
    cmp w10, #6
    b.hs 4f
    add w10, w10, #10
2:  cmp w10, w19
    b.hs 4f
3:  add x21, x21, #1
    b 1b
4:  SC x21
    cmp x20, x21
    b.eq 5f
    ldrb w9, [x20]
    cmp w9, #'_'
    b.eq 6f
    ldrb w9, [x21, #-1]
    cmp w9, #'_'
    b.eq 6f
5:  mov w0, #0
    mov x1, x20
    mov x2, x21
    PO
6:  ERR "snbt.parser.underscore_not_allowed"
    PO
; Sreq(w0 radix): the same, but none is an error
Sreq:
    PU
    mov w19, w0
    bl Sdig
    tbnz w0, #31, 9f
    cmp x1, x2
    b.ne 9f
    CSTR x0, "snbt.parser.expected_binary_numeral"
    cmp w19, #2
    b.eq 1f
    CSTR x0, "snbt.parser.expected_hex_numeral"
    cmp w19, #16
    b.eq 1f
    CSTR x0, "snbt.parser.expected_decimal_numeral"
1:  bl Lerr
9:  PO
; Ssign -> w0 1 for a minus. Reads a plus too
Ssign:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #'-'
    bl Seat
    cbnz w0, 1f
    mov w0, #'+'
    bl Seat
    mov w0, #0
1:  ldp x29, x30, [sp], #16
    ret

; Sfloat -> w0 5 or 6, 0 when it is no float (nothing read), or -1
Sfloat:
    ENTER
    GC x19
    bl Ssign
    mov w20, w0
    mov w0, #10
    bl Sdig
    tbnz w0, #31, 9f
    mov x21, x1                         ; whole part
    mov x22, x2
    cmp x1, x2
    b.eq 1f
    mov w0, #'.'
    CSTR x1, "."
    bl Salt
    b 2f
1:  mov w0, #'.'
    bl Seat
    cbz w0, 8f
2:  mov w23, w0                         ; a point
    mov x24, #0
    mov x25, #0
    cbz w23, 3f
    mov w0, #10
    bl Sdig
    tbnz w0, #31, 9f
    mov x24, x1                         ; fraction
    mov x25, x2
    cmp x1, x2
    b.ne 3f
    cmp x21, x22
    b.ne 3f
    ERR "snbt.parser.expected_decimal_numeral"
    LEAVE
3:  mov x26, #0
    mov w0, #'e'
    CSTR x1, "e|E"
    bl Salt
    cbz w0, 4f
    bl Ssign
    str w0, [x28, #CX_T0]        ; minus of the exponent, scratch in CX
    mov w0, #10
    bl Sreq
    tbnz w0, #31, 9f
    mov x26, x1
    mov x27, x2
4:  GC x9
    str x9, [x28, #CX_T1]
    bl Slow
    cmp w0, #'f'
    b.eq 5f
    cmp w0, #'d'
    b.eq 5f
    ldr x9, [x28, #CX_T1]
    SC x9
    mov w0, #0
    cbnz w23, 6f
    cbz x26, 8f
    b 6f
5:  bl Lbump
6:  ; put the pieces together without underscores and see whether it is finite
    mov w20, w0
    GC x9
    sub x0, x9, x19
    add x0, x0, #8
    bl Lal
    mov x10, x0
    mov x1, x21
    mov x2, x22
    bl Scopy
    mov w9, #'.'
    strb w9, [x10], #1
    mov x1, x24
    mov x2, x25
    bl Scopy
    cbz x26, 7f
    mov w9, #'e'
    strb w9, [x10], #1
    ldr w9, [x28, #CX_T0]
    cbz w9, 61f
    mov w9, #'-'
    strb w9, [x10], #1
61: mov x1, x26
    mov x2, x27
    bl Scopy
7:  strb wzr, [x10]
    mov x1, #0
    cmp w20, #'f'
    b.eq 71f
    bl _strtod
    b 72f
71: bl _strtof
    fcvt d0, s0
72: fabs d0, d0
    fmov x9, d0
    mov x10, #0x7ff0000000000000
    mov w0, #5
    cmp w20, #'f'
    cinc w0, w0, ne
    cmp x9, x10
    b.lo 9f
    ERR "snbt.parser.infinity_not_allowed"
    b 9f
8:  SC x19
    mov w0, #0
9:  LEAVE
; digits x1..x2 to x10 without underscores. Uses x9
Scopy:
    cmp x1, x2
    b.hs 1f
    ldrb w9, [x1], #1
    cmp w9, #'_'
    b.eq Scopy
    strb w9, [x10], #1
    b Scopy
1:  ret

; Sint(w0 in a typed array, w1 kind of the array: 0 byte, 2 int, 3 long, or -1) -> w0 type of the
; number, -1 where it is no integer, -2 where it is one that does not fit. integer_literal and create_integer
Sint:
    ENTER 80
    mov w19, w0
    mov w20, w1
    cbz w19, 1f
    bl Lskipws
    cmp w0, #'+'
    b.eq 1f
    cmp w0, #'-'
    b.eq 1f
    CSTR x0, "+"
    bl Srec
1:  bl Ssign
    mov w21, w0                         ; minus
    cbz w19, 2f
    bl Lskipws
    cmp w0, #'0'
    b.eq 2f
    CSTR x0, "0"
    bl Srec
2:  mov w22, #10                        ; radix
    mov w0, #'0'
    bl Seat
    cbz w0, 6f
    mov w0, #'x'
    bl Seat
    cbnz w0, 5f
    mov w0, #'X'
    bl Seat
    cbnz w0, 5f
    GC x25
    mov w0, #'b'
    bl Seat
    cbnz w0, 3f
    mov w0, #'B'
    bl Seat
    cbz w0, 4f
3:  mov w0, #2
    bl Sdig
    tbnz w0, #31, 9f
    cmp x1, x2
    mov w22, #2
    b.ne 7f
4:  SC x25
    mov w22, #10
    mov w0, #10
    bl Sdig
    tbnz w0, #31, 9f
    cmp x1, x2
    b.ne 41f
    SC x25
    sub x1, x25, #1                     ; the 0 itself
    ldrb w9, [x1]
    mov x2, x25
    b 7f
41: ERR "snbt.parser.leading_zero_not_allowed"
    LEAVE
5:  mov w22, #16
6:  mov w0, w22
    bl Sreq
    tbnz w0, #31, 9f
7:  mov x23, x1                         ; the digits
    mov x24, x2
    ; suffix: u or s for the sign, then b s i l for the size
    GC x25
    mov w26, #-1                        ; signed: 0, 1 or not said
    bl Slow
    cmp w0, #'u'
    cset w27, ne
    b.eq 71f
    cmp w0, #'s'
    b.eq 71f
    CSTR x0, "u|U"
    bl Srec
    SC x25
    b 73f
71: bl Lbump
    bl Slow
    bl Ssize
    tbnz w0, #31, 72f
    mov w26, w27
    b 73f
72: CSTR x0, "b|B"
    bl Srec
    SC x25
73: GC x25
    bl Slow
    bl Ssize
    tbnz w0, #31, 74f
    mov w27, w0
    bl Lbump
    b 75f
74: SC x25
    mov w27, #2
    cmp w20, #0
    csel w27, w20, w27, ge
75: ; does it fit
    tbnz w20, #31, 76f
    cmp w27, w20
    b.le 76f
    ERR "snbt.parser.invalid_array_element_type"
    b 98f
76: cmp w22, #10
    cset w9, eq
    tst w26, #0x80000000
    csel w26, w26, w9, eq
    cbz w21, 77f
    cbnz w26, 77f
    ERR "snbt.parser.expected_non_negative_number"
    b 98f
77: ; the magnitude, x25, with x19 = 0 when it is more than 64 bits
    mov x25, #0
    mov x19, #1
    mov x9, x23
    uxtw x22, w22
78: cmp x9, x24
    b.hs 80f
    ldrb w10, [x9], #1
    cmp w10, #'_'
    b.eq 78b
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 79f
    orr w11, w10, #0x20
    sub w11, w11, #'a' - 10
79: umulh x12, x25, x22
    mul x25, x25, x22
    adds x25, x25, x11
    cset x13, cs
    orr x12, x12, x13
    cbz x12, 78b
    mov x19, #0
    b 78b
80: mov w9, #8
    lsl w9, w9, w27                     ; bits
    mov x10, #-1
    mov w11, #64
    sub w11, w11, w9
    lsr x10, x10, x11                   ; unsigned maximum
    cbz w26, 81f
    lsr x10, x10, #1
    add x10, x10, w21, uxtw
81: cbz x19, 82f
    cmp x25, x10
    b.hi 82f
    add w0, w27, #1
    LEAVE
82: ; number_parse_failure(message), integer_error. The digits without underscores first
    sub x0, x24, x23
    add x0, x0, #2
    bl Lal
    mov x10, x0
    cbz w21, 83f
    mov w9, #'-'
    strb w9, [x10], #1
83: mov x1, x23
    mov x2, x24
    mov x23, x0
    bl Scopy
    strb wzr, [x10]
    mov x0, x23
    bl _strlen
    add x24, x0, #64
    mov x0, x24
    bl Lal
    str x23, [sp]
    cbz x19, 86f
    cmp w27, #2
    b.eq 85f
    b.hi 87f
    mov x9, #0x7fffffff
    add x9, x9, w21, uxtw
    cmp x25, x9
    b.hi 87f
    str x22, [sp, #8]
    CSTR x2, "Value out of range. Value:\"%s\" Radix:%d"
    cbnz w26, 88f
    str x25, [sp]
    CSTR x2, "out of range: %llu"
    b 88f
85: cbnz w26, 87f
    tbnz x25, #63, 87f
    CSTR x2, "String value %s exceeds range of unsigned int."
    b 88f
86: cbnz w26, 87f
    cmp w27, #3
    b.ne 87f
    CSTR x2, "String value %s exceeds range of unsigned long."
    b 88f
87: str x22, [sp, #8]
    CSTR x2, "For input string: \"%s\""
    cmp w22, #10
    b.eq 88f
    CSTR x2, "For input string: \"%s\" under radix %d"
88: mov x23, x0
    mov x1, x24
    bl _snprintf
    mov x1, x23
    ERR "snbt.parser.number_parse_failure"
    bl Largs
98: mov w0, #-2
9:  LEAVE
; w0 = the size letter as a kind, or -1
Ssize:
    mov w9, w0
    mov w0, #0
    cmp w9, #'b'
    b.eq 1f
    mov w0, #1
    cmp w9, #'s'
    b.eq 1f
    mov w0, #2
    cmp w9, #'i'
    b.eq 1f
    mov w0, #3
    cmp w9, #'l'
    b.eq 1f
    mov w0, #-1
1:  ret

; ---------------------------------------------------------------- tree and argument records
; argument types
.set T_INT, 1
.set T_FLOAT, 2
.set T_DOUBLE, 3
.set T_BOOL, 4
.set T_WORD, 5
.set T_GREEDY, 6
.set T_ENT, 7
.set T_HOLDER, 8             ; score holder
.set T_BPOS, 9
.set T_VEC3, 10
.set T_VEC2, 11              ; x z
.set T_ROT, 12
.set T_BLOCK, 13
.set T_BPRED, 14
.set T_ITEM, 15
.set T_IPRED, 16
.set T_ID, 17                ; any id, the registry only for suggestions
.set T_RES, 18               ; id that must be in the registry
.set T_REST, 19              ; id or #tag of the registry
.set T_GMODE, 20
.set T_TIME, 21
.set T_MSG, 22
.set T_NBT, 23               ; compound
.set T_TAG, 24               ; any SNBT value, also text components
.set T_ANCHOR, 25
.set T_SWIZZLE, 26
.set T_ENUM, 27
.set T_SLOT, 28
.set T_SLOTS, 29
.set T_PARTICLE, 30
.set T_OP, 31
.set T_IRANGE, 32
.set T_PATH, 33              ; NBT path as text
.set WHY_CAP, 1024           ; bytes of why something typed cannot be
.set T_ROID, 34             ; id in the registry, or an inline value
.set T_SSRC, 35             ; slots by name, or a slot source
.set T_FRANGE, 36
.set T_CRITERION, 37          ; AV_I its canonical name
.set T_STR, 38                  ; a word or text in quotes; suggestions as T_WORD
.set T_N, 39
; flags
.set F_SINGLE, 1             ; one entity
.set F_PLAYERS, 2            ; players only
.set F_CENTER, 4             ; whole numbers mean the block's centre
.set F_WILD, 8               ; T_ID: #tag too; T_RES: only entities that can be summoned are suggested

; what comes next, for suggestions
.set G_NONE, 0
.set G_NAMESEL, 1
.set G_NAME, 2
.set G_SELECTOR, 3
.set G_OPEN, 4
.set G_KEYCLOSE, 5
.set G_KEY, 6
.set G_NEXT, 7
.set G_SORT, 8
.set G_GMODE, 9
.set G_TYPE, 10
.set G_BLOCK, 11
.set G_BLOCKTAG, 12
.set G_TAGONLY, 13
.set G_BOPEN, 14
.set G_BNBT, 15
.set G_BPROPEND, 16
.set G_BPROP, 17
.set G_BEQ, 18
.set G_BVAL, 19
.set G_BNEXT, 20
.set G_ITEM, 21
.set G_IOPEN, 22
.set G_COMP, 23
.set G_IEQ, 24
.set G_INEXT, 25

.macro SGK k
    mov w9, #\k
    GC x10
    stp x9, x10, [x28, #CX_SG]
.endm

; ---------------------------------------------------------------- argument parsers
; Each takes x0 ND*, x1 AV*, reads from the read position and gives w0 0, or -1 with the current error
Lp_int:
    PU
    mov x19, x0
    mov x20, x1
    GC x21
    mov w0, #0
    bl Lnumber
    tbnz w0, #31, 9f
    sxtw x1, w1
    str x1, [x20, #AV_I]
    ldrh w9, [x19, #ND_FLAGS]
    ldp x10, x11, [x19, #ND_LO]
    tbz w9, #4, 1f
    cmp x1, x10
    b.lt 7f
1:  tbz w9, #5, 9f
    cmp x1, x11
    b.le 9f
    ERRB "argument.integer.big", x21
    ldr x22, [x19, #ND_HI]
    b 8f
7:  ERRB "argument.integer.low", x21
    ldr x22, [x19, #ND_LO]
8:  mov x1, x22
    bl Largi
    ldr x1, [x20, #AV_I]
    bl Largi
9:  PO

Lp_float:
    PU
    mov w23, #3
    b 1f
Lp_double:
    PU
    mov w23, #2
1:  mov x19, x0
    mov x20, x1
    GC x21
    mov w0, w23
    bl Lnumber
    tbnz w0, #31, 9f
    fmov d0, x1
    cmp w23, #3
    b.ne 2f
    fmov s0, w1
    fcvt d0, s0
2:  str d0, [x20, #AV_I]
    ldrh w9, [x19, #ND_FLAGS]
    ldp d1, d2, [x19, #ND_LO]
    cmp w23, #3
    b.ne 3f
    fcvt s1, d1                         ; the bounds are floats too
    fcvt d1, s1
    fcvt s2, d2
    fcvt d2, s2
3:  tbz w9, #4, 4f
    fcmp d0, d1
    b.lt 7f
4:  tbz w9, #5, 5f
    fcmp d0, d2
    b.gt 6f
5:  mov w0, #0
9:  PO
6:  fmov d1, d2
    CSTR x0, "argument.double.big"
    CSTR x9, "argument.float.big"
    b 8f
7:  CSTR x0, "argument.double.low"
    CSTR x9, "argument.float.low"
8:  cmp w23, #3
    csel x0, x9, x0, eq
    SC x21
    fmov x22, d1
    fmov x24, d0
    bl Lerr
    mov w2, #A_DBL
    cmp w23, #3
    b.ne 81f
    fcvt s1, d1
    fmov w22, s1
    fcvt s0, d0
    fmov w24, s0
    mov w2, #A_FLT
81: mov x1, x22
    mov w23, w2
    bl Larg
    mov x1, x24
    mov w2, w23
    bl Larg
    PO

Lp_bool:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl Lbool
    ldr x9, [sp, #16]
    str x1, [x9, #AV_I]
    ldp x29, x30, [sp], #32
    ret
Lp_word:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl Lword
    b Lp_str
Lp_string:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl Lstring
    tbnz w0, #31, 1f
    mov x0, x1
    b Lp_str
1:  ldp x29, x30, [sp], #32
    ret
Lp_greedy:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    GC x0
    ldr x1, [x28, #CX_END]
    SC x1
    bl Lsub
Lp_str:
    ldr x9, [sp, #16]
    str x0, [x9, #AV_I]
    mov w0, #0
    ldp x29, x30, [sp], #32
    ret

; an NBT path, kept as text: names, quoted names, [], [n], [{..}] and {..}. args::parse_nbt_path
Lp_path:
    PU
    mov x20, x1
    GC x19
    mov w21, #1                         ; first node
1:  bl Lpeek
    cbz w0, 8f
    cmp w0, #' '
    b.eq 8f
    cmp w0, #'"'
    b.eq 2f
    cmp w0, #'\''
    b.eq 2f
    cmp w0, #'['
    b.eq 4f
    cmp w0, #'{'
    b.eq 3f
    ; a plain name
    GC x9
    mov x10, x9
11: ldrb w11, [x10]
    cbz w11, 12f
    cmp w11, #' '
    b.eq 12f
    cmp w11, #'"'
    b.eq 12f
    cmp w11, #'\''
    b.eq 12f
    cmp w11, #'['
    b.eq 12f
    cmp w11, #']'
    b.eq 12f
    cmp w11, #'.'
    b.eq 12f
    cmp w11, #'{'
    b.eq 12f
    cmp w11, #'}'
    b.eq 12f
    add x10, x10, #1
    b 11b
12: SC x10
    cmp x10, x9
    b.eq 7f
    b 21f
2:  bl Lstring
    tbnz w0, #31, 9f
    ldrb w9, [x1]
    cbz w9, 7f
21: bl Lpeek                            ; name{..}
    cmp w0, #'{'
    b.ne 6f
    bl Lcompound
    tbnz w0, #31, 9f
    b 6f
3:  cbz w21, 7f
    bl Lcompound
    tbnz w0, #31, 9f
    b 6f
4:  bl Lbump
    bl Lpeek
    cbz w0, 45f
    cmp w0, #']'
    b.eq 43f
    cmp w0, #'{'
    b.eq 41f
    mov w0, #0
    bl Lnumber
    b 42f
41: bl Lcompound
42: tbnz w0, #31, 9f
    mov w0, #']'
    bl Lexpect
    tbnz w0, #31, 9f
    b 6f
43: bl Lbump
6:  mov w21, #0
    bl Lpeek
    cbz w0, 8f
    cmp w0, #' '
    b.eq 8f
    cmp w0, #'['
    b.eq 1b
    cmp w0, #'{'
    b.eq 1b
    mov w0, #'.'
    bl Lexpect
    tbz w0, #31, 1b
    b 9f
45: ldr x0, [x28, #CX_STR]              ; vanilla reads past the end here, and says so
    GC x1
    bl Lunits
    uxtw x19, w0
    mov x0, #64
    bl Lal
    mov x20, x0
    sub sp, sp, #16
    stp x19, x19, [sp]
    mov x1, #64
    CSTR x2, "Index %lld out of bounds for length %lld"
    bl _snprintf
    add sp, sp, #16
    ERR "command.exception"
    mov x1, x20
    bl Largs
    b 9f
7:  ERR "arguments.nbtpath.node.invalid"
    b 9f
8:  mov x0, x19
    GC x1
    bl Lsub
    str x0, [x20, #AV_I]
    mov w0, #0
9:  PO

; ---- names out of a list. Lname_of(x0 cstr, x1 table of cstr ending in 0) -> x0 index or -1
Lname_of:
    PU
    mov x19, x0
    mov x20, x1
    mov x21, #0
1:  ldr x1, [x20, x21, lsl #3]
    cbz x1, 2f
    mov x0, x19
    bl _strcmp
    cbz w0, 3f
    add x21, x21, #1
    b 1b
2:  mov x21, #-1
3:  mov x0, x21
    PO
.section __DATA,__const
.p2align 3
Lgm_names:
    PS "survival"
    PS "creative"
    PS "adventure"
    PS "spectator"
    .quad 0
Lgm_keys:
    PS "gameMode.survival"
    PS "gameMode.creative"
    PS "gameMode.adventure"
    PS "gameMode.spectator"
Lanchor_names:
    PS "feet"
    PS "eyes"
    .quad 0
Lsort_names:
    PS "arbitrary"
    PS "nearest"
    PS "furthest"
    PS "random"
    .quad 0
.text
Lp_gmode:
    PU
    mov x20, x1
    bl Lword
    mov x21, x0
    adrp x1, Lgm_names@PAGE
    add x1, x1, Lgm_names@PAGEOFF
    bl Lname_of
    str x0, [x20, #AV_I]
    tbz x0, #63, 1f
    ERR "argument.gamemode.invalid"
    mov x1, x21
    bl Largs
    PO
1:  mov w0, #0
    PO
; one of the names at ND_LO: AV_I its place, AV_P the word. ND_HI: the key of the error when it is not the usual one
Lp_enum:
    PU
    mov x19, x0
    mov x20, x1
    bl Lword
    mov x21, x0
    ldr x1, [x19, #ND_LO]
    bl Lname_of
    stp x0, x21, [x20, #AV_I]
    tbz x0, #63, 1f
    ldr x0, [x19, #ND_HI]
    CSTR x9, "argument.enum.invalid"
    cmp x0, #0
    csel x0, x9, x0, eq
    bl Lerr
    mov x1, x21
    bl Largs
    PO
1:  mov w0, #0
    PO
; ObjectiveCriteriaArgument: the game knows them all (K_CRITERION)
Lp_criterion:
    PU QA_SIZE
    mov x20, x1
    GC x21
    bl Ltoken
    mov x22, x0
    ldr x11, [x28, #CX_CB]
    cbz x11, 1f
    ldr x10, [x11, #KC_OP + 8*K_CRITERION]
    cbz x10, 1f
    str x22, [sp, #QA_S]
    ldr x0, [x11, #KC_USER]
    mov x1, #0
    mov x2, sp
    blr x10
    cbz x0, 1f
    CSTR x1, ""
    bl Lcat                             ; the name is good for this moment only
    str x0, [x20, #AV_I]
    mov w0, #0
    PO
1:  ERRB "argument.criteria.invalid", x21
    mov x1, x22
    bl Largs
    PO
Lp_anchor:
    PU
    mov x20, x1
    GC x19
    bl Lword
    mov x21, x0
    adrp x1, Lanchor_names@PAGE
    add x1, x1, Lanchor_names@PAGEOFF
    bl Lname_of
    str x0, [x20, #AV_I]
    tbz x0, #63, 1f
    ERRB "argument.anchor.invalid", x19
    mov x1, x21
    bl Largs
    PO
1:  mov w0, #0
    PO
; a set of x, y, z: bits 0 to 2
Lp_swizzle:
    PU
    mov x20, x1
    mov w21, #0
1:  bl Lpeek
    cbz w0, 3f
    cmp w0, #' '
    b.eq 3f
    bl Lbump
    sub w0, w0, #'x'
    cmp w0, #2
    b.hi 2f
    mov w9, #1
    lsl w9, w9, w0
    tst w21, w9
    b.ne 2f
    orr w21, w21, w9
    b 1b
2:  ERR "arguments.swizzle.invalid"
    PO
3:  str x21, [x20, #AV_I]
    mov w0, #0
    PO
; + - * / % of a score: = += -= *= /= %= < > ><
.section __DATA,__const
.p2align 3
Lop_names:
    PS "="
    PS "+="
    PS "-="
    PS "*="
    PS "/="
    PS "%="
    PS "<"
    PS ">"
    PS "><"
    .quad 0
.text
Lp_op:
    PU
    mov x20, x1
    GC x21
    bl Ltoken
    adrp x1, Lop_names@PAGE
    add x1, x1, Lop_names@PAGEOFF
    bl Lname_of
    str x0, [x20, #AV_I]
    mov w9, w0
    mov w0, #0
    tbz w9, #31, 1f
    ERR "arguments.operation.invalid"
    GC x9
    cmp x9, x21
    b.eq 1f
    bl Lnocur
1:  PO
Lp_irange:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #0
    add x1, x1, #AV_X
    mov w2, #1
    bl Lbounds
    ldp x29, x30, [sp], #16
    ret

; ---- ids
Lp_id:
    PU
    mov x20, x1
    ldrh w9, [x0, #ND_FLAGS]
    tbz w9, #3, 1f
    bl Lpeek                            ; a function: #tag too, which AV_P then says
    cmp w0, #'#'
    b.ne 1f
    str x0, [x20, #AV_P]
    bl Lbump
1:
    bl Lident
    tbnz w0, #31, 9f
    str x1, [x20, #AV_I]
9:  PO
; Lp_res: AV_I the id's number, AV_P its name
Lp_res:
    PU
    mov x19, x0
    mov x20, x1
    bl Lident
    tbnz w0, #31, 9f
    str x1, [x20, #AV_P]
    ldr x0, [x19, #ND_LO]
    bl _reg_find
    sxtw x0, w0
    str x0, [x20, #AV_I]
    mov w9, w0
    mov w0, #0
    tbz w9, #31, 9f
    ERR "argument.resource.not_found"
    ldr x1, [x20, #AV_P]
    bl Largs
    ldr x1, [x19, #ND_LO]
    bl Largs
9:  PO
; Lp_rest: an id as above, or #tag: AV_I -1 and AV_X the TG index
Lp_rest:
    PU
    mov x19, x0
    mov x20, x1
    bl Lpeek
    cmp w0, #'#'
    b.eq 1f
    mov x0, x19
    mov x1, x20
    bl Lp_res
    PO
1:  GC x21
    bl Lbump
    bl Lident
    tbz w0, #31, 3f
    SC x21                              ; the whole argument is put back, the error keeps its place
    PO
3:  str x1, [x20, #AV_P]
    ldr x0, [x19, #ND_LO]
    bl Ltag_find
    str x0, [x20, #AV_X]
    mov x9, #-1
    str x9, [x20, #AV_I]
    mov w9, w0
    mov w0, #0
    tbz w9, #31, 9f
    ERR "argument.resource_tag.not_found"
    ldr x1, [x20, #AV_P]
    bl Largs
    ldr x1, [x19, #ND_LO]
    bl Largs
9:  PO
; Ltag_find(x0 registry name, x1 tag name) -> x0 TG index or -1. The pack numbers seven registries,
; the others are under 7 as registry#name
Ltag_find:
    PU
    mov x19, x0
    mov x20, x1
    adrp x1, Ltagregs@PAGE
    add x1, x1, Ltagregs@PAGEOFF
    bl Lname_of
    tbz x0, #63, 1f
    mov x0, x19
    CSTR x1, "#"
    bl Lcat
    mov x1, x20
    bl Lcat
    mov x20, x0
    mov w0, #7
1:  mov x1, x20
    bl _tag_find
    sxtw x0, w0
    PO
.section __DATA,__const
.p2align 3
Ltagregs:                    ; TG_REG order of parity.inc
    PS "minecraft:block"
    PS "minecraft:item"
    PS "minecraft:entity_type"
    PS "minecraft:fluid"
    PS "minecraft:worldgen/biome"
    PS "minecraft:damage_type"
    PS "minecraft:enchantment"
    .quad 0
.text

; ---- time: a number and a unit, in ticks
Lp_time:
    PU
    mov x19, x0
    mov x20, x1
    mov w0, #2
    bl Lnumber
    tbnz w0, #31, 9f
    mov x21, x1
    bl Lword
    ldrb w9, [x0]
    mov w10, #1
    cbz w9, 1f
    ldrb w11, [x0, #1]
    cbnz w11, 8f
    cmp w9, #'t'
    b.eq 1f
    mov w10, #20
    cmp w9, #'s'
    b.eq 1f
    mov w10, #24000
    cmp w9, #'d'
    b.ne 8f
1:  ; Math.round: floor(x + 0.5) done exactly
    scvtf d1, w10
    fmov d0, x21
    fmul d0, d0, d1
    fcvtas x1, d0                       ; ties away from zero, so a negative tie is one too low
    frintm d2, d0
    fsub d3, d0, d2
    fmov d4, #0.5
    fcmp d3, d4
    fcvtms x9, d0
    cinc x9, x9, eq
    csel x1, x9, x1, eq
    str x1, [x20, #AV_I]
    ldrh w9, [x19, #ND_FLAGS]
    ldr x10, [x19, #ND_LO]
    tbz w9, #4, 2f
    cmp x1, x10
    b.lt 6f
2:  mov x10, #0x7fffffff
    cmp x1, x10
    b.gt 7f
    mov w0, #0
9:  PO
6:  ERR "argument.time.tick_count_too_low"
    ldr x1, [x19, #ND_LO]
    b 71f
7:  ERR "argument.time.tick_count_too_high"
    mov x1, #0x7fffffff
71: bl Largi
    ldr x1, [x20, #AV_I]
    bl Largi
    PO
8:  ERR "argument.time.invalid_unit"
    PO

; ---- text
; Lp_msg: the rest of the line, 256 UTF-16 units at most. With permission 2 every selector in it must
; be good; "@" followed by something else is text. AV_I the text
Lp_msg:
    PU
    mov x20, x1
    GC x19
    ldr x21, [x28, #CX_END]
    mov x0, x19
    mov x1, x21
    bl Lunits
    cmp w0, #256
    b.hi 8f
    mov x0, x19
    mov x1, x21
    bl Lsub
    str x0, [x20, #AV_I]
    ldr w9, [x28, #CX_LEVEL]
    cmp w9, #2
    b.lo 5f
    mov x22, x19
1:  ldrb w9, [x22]
    cbz w9, 5f
    cmp w9, #'@'
    b.eq 2f
    add x22, x22, #1
    b 1b
2:  SC x22
    bl Lselector
    tbnz w0, #31, 3f
    GC x22
    b 1b
3:  ; missing and unknown selectors are plain text
    ldr x23, [x28, #CX_ERR + KM_KEY]
    mov x0, x23
    CSTR x1, "argument.entity.selector.missing"
    bl _strcmp
    cbz w0, 4f
    mov x0, x23
    CSTR x1, "argument.entity.selector.unknown"
    bl _strcmp
    cbz w0, 4f
    mov w0, #-1
    PO
4:  add x22, x22, #1
    b 1b
5:  SC x21
    mov w0, #0
    PO
8:  mov w22, w0
    ERR "argument.message.too_long"
    mov w1, w22
    bl Largi
    mov w1, #256
    bl Largi
    bl Lnocur
    PO
; Lp_nbt a compound, Lp_tag any value. AV_I its text
Lp_nbt:
    PU
    mov x20, x1
    GC x19
    bl Lcompound
    b 1f
Lp_tag:
    PU
    mov x20, x1
    GC x19
    bl Ltag
1:  tbnz w0, #31, 9f
    mov x0, x19
    GC x1
    bl Lsub
    str x0, [x20, #AV_I]
    mov w0, #0
9:  PO

; ---- coordinates (args.rs, WorldCoordinate and LocalCoordinates)
; Lcoord(w0 1 = whole blocks, w1 centre a whole number) -> w0 0, x1 f64 bits, w2 1 relative; or -1
Lcoord:
    PU
    mov w19, w0
    mov w20, w1
    bl Lpeek
    cmp w0, #'^'
    b.eq 6f
    cbz w0, 7f
    mov w21, #0
    cmp w0, #'~'
    b.ne 1f
    mov w21, #1
    bl Lbump
    bl Lpeek
    mov x1, #0
    cbz w0, 5f
    cmp w0, #' '
    b.eq 5f
1:  GC x22
    mov w0, #2
    cmp w19, #1
    b.ne 2f
    cbnz w21, 2f
    mov w0, #0                          ; an absolute block position is an integer
    bl Lnumber
    tbnz w0, #31, 9f
    scvtf d0, w1
    fmov x1, d0
    b 5f
2:  bl Lnumber
    tbnz w0, #31, 9f
    cbz w20, 5f
    cbnz w21, 5f
    GC x9
3:  cmp x22, x9
    b.hs 4f
    ldrb w10, [x22], #1
    cmp w10, #'.'
    b.eq 5f
    b 3b
4:  fmov d0, x1
    fmov d1, #0.5
    fadd d0, d0, d1
    fmov x1, d0
5:  mov w0, #0
    mov w2, w21
9:  PO
6:  ERR "argument.pos.mixed"
    PO
7:  CSTR x0, "argument.pos.missing.double"
    CSTR x9, "argument.pos.missing.int"
    cmp w19, #0
    csel x0, x0, x9, eq
    bl Lerr
    PO
; Lsep(x19 start, x0 key) -> w0 0 past one space, or -1 with that error at the start
Lsep:
    GC x9
    ldrb w10, [x9]
    cmp w10, #' '
    b.ne 1f
    add x9, x9, #1
    SC x9
    mov w0, #0
    ret
1:  SC x19
    b Lerr

Lp_bpos:
    PU
    mov w23, #1
    mov w22, #0
    b 1f
Lp_vec3:
    PU
    mov w23, #0
    ldrh w22, [x0, #ND_FLAGS]
    ubfx w22, w22, #2, #1
1:  mov x20, x1
    GC x19
    bl Lpeek
    cmp w0, #'^'
    b.eq Lp_local
    mov w21, #0
2:  mov w0, w23
    cmp w21, #1
    csel w1, w22, wzr, ne               ; y is never centred
    bl Lcoord
    tbnz w0, #31, 9f
    add x9, x20, #AV_X
    str x1, [x9, w21, uxtw #3]
    lsl w2, w2, w21
    ldr w9, [x20, #AV_F]
    orr w9, w9, w2
    str w9, [x20, #AV_F]
    add w21, w21, #1
    cmp w21, #3
    b.eq 8f
    CSTR x0, "argument.pos3d.incomplete"
    bl Lsep
    cbz w0, 2b
    PO
8:  mov w0, #0
9:  PO
; ^left ^up ^forwards
Lp_local:
    mov w21, #0
1:  bl Lpeek
    cbz w0, 6f
    cmp w0, #'^'
    b.ne 7f
    bl Lbump
    bl Lpeek
    mov x1, #0
    cbz w0, 2f
    cmp w0, #' '
    b.eq 2f
    mov w0, #2
    bl Lnumber
    tbnz w0, #31, 9f
2:  add x9, x20, #AV_X
    str x1, [x9, w21, uxtw #3]
    add w21, w21, #1
    cmp w21, #3
    b.eq 8f
    CSTR x0, "argument.pos3d.incomplete"
    bl Lsep
    cbz w0, 1b
    PO
6:  ERR "argument.pos.missing.double"
    PO
7:  ERRB "argument.pos.mixed", x19
    PO
8:  mov w9, #8
    str w9, [x20, #AV_F]
    mov w0, #0
9:  PO
; x z, or ^left ^forwards; between them the source's height (Coordinates.parseXZ)
Lp_vec2:
    PU
    ldrh w22, [x0, #ND_FLAGS]
    ubfx w22, w22, #2, #1
    mov x20, x1
    GC x19
    mov w21, #0
    mov w23, #2                         ; the height is relative
    bl Lpeek
    cmp w0, #'^'
    b.ne 1f
    mov w23, #24                        ; local, and turned by the yaw alone
1:  str w23, [x20, #AV_F]
    str xzr, [x20, #AV_Y]
2:  cmp w23, #24
    b.eq 4f
    mov w0, #0
    mov w1, w22
    bl Lcoord
    tbnz w0, #31, 19f
    lsl w2, w2, w21
    ldr w9, [x20, #AV_F]
    orr w9, w9, w2
    str w9, [x20, #AV_F]
3:  add x9, x20, #AV_X
    str x1, [x9, w21, uxtw #3]
    cbnz w21, 18f
    mov w21, #2
    CSTR x0, "argument.pos2d.incomplete"
    bl Lsep
    cbz w0, 2b
    PO
4:  bl Lpeek
    cbz w0, 6f
    cmp w0, #'^'
    b.ne 7f
    bl Lbump
    bl Lpeek
    mov x1, #0
    cbz w0, 3b
    cmp w0, #' '
    b.eq 3b
    mov w0, #2
    bl Lnumber
    tbz w0, #31, 3b
    PO
6:  ERR "argument.pos.missing.double"
    PO
7:  ERRB "argument.pos.mixed", x19
    PO
18: mov w0, wzr
19: PO
; yaw pitch, stored as X and Y
Lp_rot:
    PU
    mov x20, x1
    GC x19
    bl Lpeek
    cbz w0, 7f
    mov w0, #0
    mov w1, #0
    bl Lcoord
    tbnz w0, #31, 9f
    str x1, [x20, #AV_X]
    str w2, [x20, #AV_F]
    CSTR x0, "argument.rotation.incomplete"
    bl Lsep
    tbnz w0, #31, 9f
    mov w0, #0
    mov w1, #0
    bl Lcoord
    tbnz w0, #31, 9f
    str x1, [x20, #AV_Y]
    ldr w9, [x20, #AV_F]
    orr w9, w9, w2, lsl #1
    str w9, [x20, #AV_F]
    mov w0, #0
9:  PO
7:  ERR "argument.rotation.incomplete"
    PO

; ---- block states and predicates (block.rs)
; AV_I state (or -1 for a tag), AV_P block or tag name, AV_X KV* given properties, AV_Y NBT text or NULL,
; AV_Z block id or TG index
Lp_block:
    mov w2, #0
    b Lblock
Lp_bpred:
    mov w2, #1
Lblock:
    PU
    mov x20, x1
    mov w23, w2
    GC x19
    str x20, [x28, #CX_SGA]
    mov x9, #-1
    str x9, [x20, #AV_I]
    mov w9, #G_BLOCK
    add w9, w9, w23                     ; G_BLOCKTAG when tags are allowed
    stp x9, x19, [x28, #CX_SG]
    bl Lpeek
    cmp w0, #'#'
    b.eq 3f
    ; a block
    bl Lident
    tbnz w0, #31, 9f
    str x1, [x20, #AV_P]
    mov x0, x1
    bl _blk_find
    sxtw x0, w0
    str x0, [x20, #AV_Z]
    tbnz w0, #31, 7f
    bl Lblk
    ldr w9, [x0, #BK_DEFAULT]
    str x9, [x20, #AV_I]
    SGK G_BOPEN
    bl Lpeek
    cmp w0, #'['
    b.ne 5f
    mov x0, x20
    mov w1, #0
    bl Lprops
    b 4f
3:  cbz w23, 8f
    mov w9, #G_TAGONLY
    str x9, [x28, #CX_SG]
    bl Lbump
    bl Lident
    tbnz w0, #31, 9f
    str x1, [x20, #AV_P]
    mov w0, #0
    bl _tag_find
    sxtw x0, w0
    str x0, [x20, #AV_Z]
    tbnz w0, #31, 6f
    SGK G_BOPEN
    bl Lpeek
    cmp w0, #'['
    b.ne 5f
    mov x0, x20
    mov w1, #1
    bl Lprops
4:  tbnz w0, #31, 9f
    SGK G_BNBT
5:  bl Lpeek
    cmp w0, #'{'
    b.ne 55f
    str xzr, [x28, #CX_SG]
    GC x21
    bl Lcompound
    tbnz w0, #31, 9f
    mov x0, x21
    GC x1
    bl Lsub
    str x0, [x20, #AV_Y]
55: mov w0, #0
    PO
6:  ERRB "arguments.block.tag.unknown", x19
    b 71f
7:  ERRB "argument.block.id.invalid", x19
71: ldr x1, [x20, #AV_P]
    bl Largs
    PO
8:  ERR "argument.block.tag.disallowed"
9:  SC x19
    PO
; Lblk(w0 block id) -> x0 BK*
Lblk:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #24]
    mov w0, #SEC_BLOCKS
    add x1, sp, #16
    bl _pack_sec
    ldr x9, [sp, #24]
    uxtw x9, w9
    add x0, x0, x9, lsl #6
    ldp x29, x30, [sp], #32
    ret
; Lprop(w0 block id, x1 name) -> x0 PR* or NULL
Lprop:
    PU 16
    mov x19, x1
    bl Lblk
    ldr w20, [x0, #BK_PROP0]
    ldrh w21, [x0, #BK_NPROPS]
    mov w0, #SEC_PROPS
    mov x1, sp
    bl _pack_sec
    add x20, x0, x20, lsl #4
1:  cbz w21, 2f
    ldr w0, [x20, #PR_NAME]
    bl _pack_str
    mov x1, x19
    bl _strcmp
    cbz w0, 3f
    add x20, x20, #PR_SIZE
    sub w21, w21, #1
    b 1b
2:  mov x20, #0
3:  mov x0, x20
    PO
; Lpval(x0 PR*, w1 index) -> x0 cstr
Lpval:
    PU 16
    ldr w19, [x0, #PR_VAL0]
    add w19, w19, w1
    mov w0, #SEC_PVALS
    mov x1, sp
    bl _pack_sec
    ldr w0, [x0, w19, uxtw #2]
    bl _pack_str
    PO
; Lpval_find(x0 PR*, x1 text) -> w0 index or -1. Number properties compare as Java ints, so 07 is 7
Lpval_find:
    PU 16
    mov x19, x0
    mov x20, x1
    ldrh w21, [x19, #PR_NVALS]
    ; a number property when its first value is a number
    mov w1, #0
    bl Lpval
    ldrb w9, [x0]
    sub w9, w9, #'0'
    cmp w9, #10
    b.hs 1f
    ldrb w9, [x20]
    cmp w9, #'+'
    cinc x0, x20, eq
    str x0, [sp]
    mov w1, #0
    bl Lplain
    cbz w0, 8f
    ldr x0, [sp]
    mov w1, #0
    bl Lto_long
    cbz w0, 8f
    mov x0, sp
    bl _rt_itoa
    mov x20, sp
1:  mov w22, #0
2:  cmp w22, w21
    b.hs 8f
    mov x0, x19
    mov w1, w22
    bl Lpval
    mov x1, x20
    bl _strcmp
    cbz w0, 9f
    add w22, w22, #1
    b 2b
8:  mov w22, #-1
9:  mov w0, w22
    PO
; Lprops(x0 AV*, w1 1 for a tag): [name=value,...] into AV_X. For a block AV_I follows. For a tag
; ("vague") nothing is checked
Lprops:
    ENTER 16
    mov x20, x0
    mov w23, w1
    bl Lbump
    SGK G_BPROPEND
    mov x25, #0                         ; where the last value started, vague only
    bl Lskipws
1:  bl Lpeek
    cbz w0, 6f
    cmp w0, #']'
    b.eq 5f
    bl Lskipws
    GC x21
    ; the name being typed starts here
    str x21, [x28, #CX_SGP]
    bl Lstring
    tbnz w0, #31, 9f
    mov x22, x1
    cbnz w23, 2f
    ldr w0, [x20, #AV_Z]
    bl Lprop
    mov x24, x0
    cbz x0, Lpr_unknown
2:  ldr x9, [x20, #AV_X]
21: cbz x9, 22f
    str x9, [sp]
    ldr x0, [x9, #KV_KEY]
    mov x1, x22
    bl _strcmp
    cbz w0, Lpr_dup
    ldr x9, [sp]
    ldr x9, [x9]
    b 21b
22: bl Lskipws
    mov w19, w0
    cbnz w23, 23f
    SGK G_BEQ
23: cmp w19, #'='
    b.ne Lpr_novalue
    bl Lbump
    bl Lskipws
    SGK G_BVAL
    str x22, [x28, #CX_SGA + 8]         ; the name whose values come next
    GC x25
    bl Lstring
    tbnz w0, #31, 9f
    mov x26, x1
    cbnz w23, 3f
    mov x0, x24
    mov x1, x26
    bl Lpval_find
    tbnz w0, #31, Lpr_invalid
    mov w27, w0
    mov x0, x24
    mov w1, w27
    bl Lpval
    mov x26, x0
    ldr w0, [x20, #AV_I]
    mov x1, x22
    mov x2, x26
    bl _st_with
    uxtw x0, w0
    str x0, [x20, #AV_I]
3:  mov x0, #24
    bl Lal
    ldr x9, [x20, #AV_X]
    str x9, [x0]
    stp x22, x26, [x0, #KV_KEY]
    str x0, [x20, #AV_X]
    bl Lskipws
    cbz w0, 31f
    mov x25, #0
    cbnz w23, 32f
31: cbnz w23, 6f
    SGK G_BNEXT
    bl Lpeek
    cbz w0, 6f
32: cmp w0, #','
    b.eq 4f
    cmp w0, #']'
    b.eq 5f
    b 7f
4:  bl Lbump
    SGK G_BPROP
    b 1b
5:  bl Lbump
    mov w0, #0
    LEAVE
6:  cbz w23, 7f
    cbz x25, 7f
    SC x25
7:  ERR "argument.block.property.unclosed"
9:  LEAVE
Lpr_unknown:
    ERRB "argument.block.property.unknown", x21
    ldr x1, [x20, #AV_P]
    bl Largs
    mov x1, x22
    bl Largs
    LEAVE
Lpr_dup:
    ERRB "argument.block.property.duplicate", x21
    b Lpr_two
Lpr_novalue:
    cbz w23, 1f
    SC x21
1:  ERR "argument.block.property.novalue"
Lpr_two:
    mov x1, x22
    bl Largs
    CSTR x1, "minecraft:"
    ldr x9, [x20, #AV_P]
    cmp w23, #0
    csel x1, x9, x1, eq
    bl Largs
    LEAVE
Lpr_invalid:
    ERRB "argument.block.property.invalid", x25
    ldr x1, [x20, #AV_P]
    bl Largs
    mov x1, x26
    bl Largs
    mov x1, x22
    bl Largs
    LEAVE

; ---- items (item.rs)
; AV_I item id, AV_P components as text from the bracket, or NULL, AV_X the item's name
Lp_item:
    ENTER
    mov x20, x1
    GC x19
    SGK G_ITEM
    str xzr, [x28, #CX_SGA]
    bl Lident
    tbnz w0, #31, 8f
    str x1, [x20, #AV_X]
    mov x0, x1
    bl _item_find
    sxtw x0, w0
    str x0, [x20, #AV_I]
    tbz w0, #31, 1f
    ERRB "argument.item.id.invalid", x19
    ldr x1, [x20, #AV_X]
    bl Largs
    LEAVE
1:  SGK G_IOPEN
    bl Lpeek
    cmp w0, #'['
    b.ne 7f
    GC x21
    bl Lbump
    mov x22, #0                         ; KV* names seen
2:  bl Lpeek
    cbz w0, 6f
    cmp w0, #']'
    b.eq 6f
    bl Lskipws
    SGK G_COMP
    mov w23, #0
    cmp w0, #'!'
    b.ne 3f
    mov w23, #1
    bl Lbump
    SGK G_COMP
3:  ; a component type
    GC x24
    bl Lpeek
    cbz w0, Lit_expected
    bl Lident
    tbnz w0, #31, 8f
    mov x25, x1
    CSTR x0, "minecraft:data_component_type"
    bl _reg_find
    tbz w0, #31, 31f
    ERRB "arguments.item.component.unknown", x24
    mov x1, x25
    bl Largs
    b 8f
31: mov x26, x22
32: cbz x26, 33f
    ldr x0, [x26, #KV_KEY]
    mov x1, x25
    bl _strcmp
    cbz w0, Lit_repeated
    ldr x26, [x26]
    b 32b
33: mov x0, #24
    bl Lal
    stp x22, x25, [x0]
    mov x22, x0
    cbnz w23, 4f
    SGK G_IEQ
    bl Lskipws
    mov w0, #'='
    bl Lexpect
    tbnz w0, #31, 8f
    str xzr, [x28, #CX_SG]
    bl Lskipws
    bl Ltag
    tbnz w0, #31, 8f
4:  SGK G_INEXT
    bl Lskipws
    cmp w0, #','
    b.ne 6f
    bl Lbump
    bl Lskipws
    SGK G_COMP
    cbz w0, Lit_expected
    b 2b
6:  mov w0, #']'
    bl Lexpect
    tbnz w0, #31, 8f
    str xzr, [x28, #CX_SG]
    mov x0, x21
    GC x1
    bl Lsub
    str x0, [x20, #AV_P]
7:  mov w0, #0
    LEAVE
Lit_expected:
    ERR "arguments.item.component.expected"
    b 8f
Lit_repeated:
    ERR "arguments.item.component.repeated"
    mov x1, x25
    bl Largs
    bl Lnocur
8:  SC x19
    mov w0, #-1
    LEAVE

; Item predicate: * | item | #tag, then [tests]. AV_I item id or -1, AV_X TG index or -1, AV_P the tests as text.
; Grammar of ItemPredicateArgument: terms joined by , and |, each !? component (=value | ~value)?
Lp_ipred:
    ENTER
    mov x20, x1
    GC x19
    SGK G_ITEM
    mov x9, #1
    str x9, [x28, #CX_SGA]
    mov x9, #-1
    str x9, [x20, #AV_I]
    str x9, [x20, #AV_X]
    bl Lpeek
    cmp w0, #'*'
    b.eq 1f
    cmp w0, #'#'
    b.eq 2f
    bl Lident
    tbnz w0, #31, 8f
    mov x21, x1
    mov x0, x1
    bl _item_find
    sxtw x0, w0
    str x0, [x20, #AV_I]
    tbz w0, #31, 3f
    ERR "argument.item.id.invalid"
    b 71f
1:  bl Lbump
    b 3f
2:  bl Lbump
    bl Lident
    tbnz w0, #31, 8f
    mov x21, x1
    mov w0, #1
    bl _tag_find
    sxtw x0, w0
    str x0, [x20, #AV_X]
    tbz w0, #31, 3f
    ERR "arguments.item.tag.unknown"
71: mov x1, x21
    bl Largs
    b 8f
3:  SGK G_IOPEN
    bl Lpeek
    cmp w0, #'['
    b.ne 7f
    GC x22
    bl Lbump
    bl Lskipws
    cmp w0, #']'
    b.eq 6f
4:  bl Lskipws
    cmp w0, #'!'
    b.ne 41f
    bl Lbump
    bl Lskipws
41: SGK G_COMP
    bl Lident
    tbnz w0, #31, 8f
    mov x21, x1
    bl Lskipws
    mov w23, w0
    mov x0, x21
    CSTR x1, "minecraft:count"          ; counts can be tested in both ways
    bl _strcmp
    cbz w0, 42f
    CSTR x0, "minecraft:data_component_type"
    CSTR x9, "minecraft:data_component_predicate_type"
    cmp w23, #'~'
    csel x0, x9, x0, eq
    mov x1, x21
    bl _reg_find
    tbz w0, #31, 42f
    cmp w23, #'~'
    b.ne 411f
    CSTR x0, "minecraft:data_component_type" ; name~value also asks whether that component is there
    mov x1, x21
    bl _reg_find
    tbz w0, #31, 42f
411: CSTR x0, "arguments.item.component.unknown"
    CSTR x9, "arguments.item.predicate.unknown"
    cmp w23, #'~'
    csel x0, x9, x0, eq
    bl Lerr
    b 71b
42: cmp w23, #'='
    b.eq 43f
    cmp w23, #'~'
    b.ne 5f
43: bl Lbump
    bl Lskipws
    bl Ltag
    tbnz w0, #31, 8f
5:  bl Lskipws
    cmp w0, #','
    b.eq 51f
    cmp w0, #'|'
    b.ne 6f
51: bl Lbump
    b 4b
6:  mov w0, #']'
    bl Sexp
    tbnz w0, #31, 8f
    mov x0, x22
    GC x1
    bl Lsub
    str x0, [x20, #AV_P]
    str xzr, [x28, #CX_SG]
7:  mov w0, #0
    LEAVE
8:  SC x19
    mov w0, #-1
    LEAVE

; ---- slots (args.rs, SlotRanges). AV_I first slot number, AV_P how many, AV_X name
.section __DATA,__const
.p2align 3
.macro SLR name, base, n
    PS "\name"
    .long \base, \n
.endm
; one slot. n > 1: name.0 to name.n-1
Lslot_tab:
    SLR "contents", 0, 0
    SLR "container", 0, 54
    SLR "hotbar", 0, 9
    SLR "inventory", 9, 27
    SLR "enderchest", 200, 27
    SLR "mob.inventory", 300, 8
    SLR "horse", 500, 15
    SLR "weapon", 98, 0
    SLR "weapon.mainhand", 98, 0
    SLR "weapon.offhand", 99, 0
    SLR "armor.head", 103, 0
    SLR "armor.chest", 102, 0
    SLR "armor.legs", 101, 0
    SLR "armor.feet", 100, 0
    SLR "armor.body", 105, 0
    SLR "saddle", 106, 0
    SLR "horse.chest", 499, 0
    SLR "player.cursor", 499, 0
    SLR "player.crafting", 500, 4
    .quad 0
.text
; Lslot_find(x0 word) -> w0 first slot or -1, w1 count. name.* gives them all; armor.* and weapon.* are
; given as armor.* = 100..103 and 105, weapon.* = 98, 99
Lslot_find:
    ENTER
    mov x19, x0
    adrp x20, Lslot_tab@PAGE
    add x20, x20, Lslot_tab@PAGEOFF
1:  ldr x21, [x20]
    cbz x21, 7f
    ldp w22, w23, [x20, #8]
    mov x0, x21
    bl _strlen
    mov x24, x0
    mov x0, x19
    mov x1, x21
    mov x2, x24
    bl _strncmp
    cbnz w0, 6f
    add x9, x19, x24
    ldrb w10, [x9], #1
    cbnz w23, 2f
    cbnz w10, 6f
    mov w1, #1
    b 8f
2:  cmp w10, #'.'
    b.ne 6f
    ldrb w10, [x9]
    cmp w10, #'*'
    b.eq 5f
    ; a number without leading zeros
    mov w11, #0
    mov x12, x9
    mov w14, #10
3:  ldrb w10, [x9], #1
    cbz w10, 4f
    sub w10, w10, #'0'
    cmp w10, #10
    b.hs 6f
    madd w11, w11, w14, w10
    cmp w11, #1000
    b.hi 6f
    b 3b
4:  sub x9, x9, x12
    cmp x9, #1
    b.eq 6f
    ldrb w10, [x12]
    cmp w10, #'0'
    b.ne 41f
    cmp x9, #2
    b.ne 6f
41: cmp w11, w23
    b.hs 6f
    add w22, w22, w11
    mov w1, #1
    b 8f
5:  ldrb w10, [x9, #1]
    cbnz w10, 6f
    mov w1, w23
    b 8f
6:  add x20, x20, #16
    b 1b
7:  mov w22, #98
    mov w1, #2
    mov x0, x19
    CSTR x1, "weapon.*"
    bl _strcmp
    mov w1, #2
    cbz w0, 8f
    mov x0, x19
    CSTR x1, "armor.*"
    bl _strcmp
    mov w22, #100
    mov w1, #5
    cbz w0, 8f
    mov w22, #-1
    mov w1, #0
8:  mov w0, w22
    LEAVE
Lp_slot:
    mov w2, #1
    b 1f
Lp_slots:
    mov w2, #0
1:  PU
    mov x20, x1
    mov w22, w2
    bl Ltoken
    mov x21, x0
    str x0, [x20, #AV_X]
    bl Lslot_find
    tbnz w0, #31, 7f
    stp x0, x1, [x20, #AV_I]
    cbz w22, 6f
    cmp w1, #1
    b.ne 8f
6:  mov w0, #0
    PO
7:  ERR "slot.unknown"
    b 81f
8:  ERR "slot.only_single_allowed"
81: mov x1, x21
    bl Largs
    PO

; ---- an id in the registry, or the thing itself as SNBT (codec.rs, parse_resource_or_id)
; AV_I number or -1, AV_P id or text
Lp_roid:
    PU
    mov x19, x0
    mov x20, x1
    ldr x23, [x19, #ND_LO]
Lroid:
    GC x21
    mov x9, #-1
    str x9, [x20, #AV_I]
    bl Lskipws
    GC x22
    bl Lident_try
    cbz w0, 1f
    str x1, [x20, #AV_P]
    ADR x0, Lr_pred                     ; they are of the packs of the world, not of the game's registries
    cmp x23, x0
    mov x0, x23
    b.ne 2f
    mov x0, x1
    bl _fn_pred
    cmp x0, #0
    csetm w0, eq
    b 3f
2:  bl _reg_find
3:  sxtw x0, w0
    str x0, [x20, #AV_I]
    mov w9, w0
    mov w0, #0
    tbz w9, #31, 9f
    ERR "argument.resource_or_id.no_such_element"
    ldr x1, [x20, #AV_P]
    bl Largs
    mov x1, x23
    bl Largs
    b 9f
1:  SC x21
    bl Ltag
    tbnz w0, #31, 9f
    mov x0, x21
    GC x1
    bl Lsub
    str x0, [x20, #AV_P]
    ADR x9, Lr_pred
    cmp x23, x9
    mov w0, #0
    b.ne 9f
    mov w0, #WHY_CAP                    ; can it be one? (ResourceOrIdArgument, codec.rs)
    bl Lal
    mov x24, x0
    mov x1, x0
    ldr x0, [x20, #AV_P]
    mov w2, #WHY_CAP
    bl _pred_check
    cmp w0, #0
    mov w0, #0
    b.ne 9f
    ERR "argument.resource_or_id.failed_to_parse"
    mov x1, x24
    bl Largs
9:  PO
; Lident_try -> w0 1 and x1 the id when one that is not empty stands here, else 0. read_non_empty
Lident_try:
    PU
    GC x19
    bl Lident
    GC x9
    cmp x9, x19
    b.eq 1f
    tbnz w0, #31, 1f
    mov w0, #1
    PO
1:  SC x19
    mov w0, #0
    PO
; slots by name as Lp_slots, or a slot source. AV_I -1 for a source, then AV_P is its text
Lp_ssrc:
    PU
    mov x20, x1
    GC x21
    bl Ltoken
    str x0, [x20, #AV_X]
    bl Lslot_find
    tbnz w0, #31, 1f
    stp x0, x1, [x20, #AV_I]
    mov w0, #0
    PO
1:  SC x21
    CSTR x23, "minecraft:slot_source"
    b Lroid
Lp_frange:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #2
    add x1, x1, #AV_X
    mov w2, #1
    bl Lbounds
    ldp x29, x30, [sp], #16
    ret

; ---- particle: a registry id and options as SNBT. AV_I id, AV_P name, AV_Y options text or NULL
Lp_particle:
    PU
    mov x20, x1
    bl Lident
    tbnz w0, #31, 9f
    str x1, [x20, #AV_P]
    CSTR x0, "minecraft:particle_type"
    bl _reg_find
    sxtw x0, w0
    str x0, [x20, #AV_I]
    tbz w0, #31, 1f
    ERR "particle.notFound"
    ldr x1, [x20, #AV_P]
    bl Largs
    PO
1:  bl Lpeek
    cmp w0, #'{'
    mov w0, #0
    b.ne 9f
    GC x19
    bl Lcompound
    tbnz w0, #31, 9f
    mov x0, x19
    GC x1
    bl Lsub
    str x0, [x20, #AV_Y]
    mov w0, #0
9:  PO

; ---- selectors (selector.rs). AV_I SL*
Lp_ent:
    PU
    mov x19, x0
    mov x20, x1
    SGK G_NAMESEL
    bl Lpeek
    cmp w0, #'@'
    b.eq 1f
    bl Lname_or_uuid
    b 2f
1:  bl Lselector
2:  tbnz w0, #31, 9f
    ldr x9, [x28, #CX_SELL]
    str x9, [x20, #AV_I]
    ; what the argument allows. These errors point at the start of the line
    ldrh w10, [x19, #ND_FLAGS]
    ldr w11, [x9, #SL_LIMIT]
    tbz w10, #0, 3f
    cmp w11, #1
    b.ls 3f
    tbnz w10, #1, 21f
    CSTR x21, "argument.entity.toomany"
    b 4f
21: CSTR x21, "argument.player.toomany"
    b 4f
3:  mov w0, #0
    tbz w10, #1, 9f
    ldr w11, [x9, #SL_ENTS]
    cbz w11, 9f
    ldr w11, [x9, #SL_KIND]
    cmp w11, #'s'
    b.eq 9f
    CSTR x21, "argument.player.entities"
4:  ldr x9, [x28, #CX_STR]
    SC x9
    mov x0, x21
    bl Lerr
9:  PO
; score holder: *, a selector, or any word. AV_I SL* or 0, AV_P the word
Lp_holder:
    PU
    mov x19, x0
    mov x20, x1
    SGK G_NAMESEL
    bl Lpeek
    cmp w0, #'@'
    b.eq 1f
    bl Ltoken
    str x0, [x20, #AV_P]
    mov w0, #0
    PO
1:  bl Lselector
    tbnz w0, #31, 9f
    ldr x9, [x28, #CX_SELL]
    str x9, [x20, #AV_I]
    ldrh w10, [x19, #ND_FLAGS]
    ldr w11, [x9, #SL_LIMIT]
    tbz w10, #0, 2f
    cmp w11, #1
    b.ls 2f
    ERR "argument.entity.toomany"
    PO
2:  mov w0, #0
9:  PO

Lname_or_uuid:
    PU
    GC x19
    bl Lpeek
    cbz w0, 1f
    SGK G_NAME
1:  bl Lstring
    tbnz w0, #31, 9f
    mov x20, x1
    mov x0, #SL_SIZE
    bl Lal
    mov x21, x0
    str x0, [x28, #CX_SELL]
    mov w9, #1
    str w9, [x21, #SL_LIMIT]
    mov x0, x20
    bl Luuid
    cbz w0, 2f
    mov w9, #1
    str w9, [x21, #SL_UUID]
    str w9, [x21, #SL_ENTS]
    stp x1, x2, [x21, #SL_UHI]
    mov w0, #0
    PO
2:  mov x0, x20
    bl _strlen
    cbz x0, 8f
    add x1, x20, x0
    mov x0, x20
    bl Lunits
    cmp w0, #16
    b.hi 8f
    str x20, [x21, #SL_NAME]
    mov w0, #0
9:  PO
8:  ERRB "argument.entity.invalid", x19
    PO

; Lselector: "@x[...]" at the read position -> w0 0 and CX_SELL, or -1
Lselector:
    PU
    ldr w9, [x28, #CX_LEVEL]
    cmp w9, #2
    b.hs 1f
    ERR "argument.entity.selector.not_allowed"
    PO
1:  bl Lbump
    SGK G_SELECTOR
    mov x0, #SL_SIZE
    bl Lal
    mov x20, x0
    str x0, [x28, #CX_SELL]
    bl Lpeek
    cbz w0, 7f
    mov w10, #-1                        ; limit
    mov w11, #0                         ; other entities
    mov w12, #0                         ; sort
    cmp w0, #'a'
    b.eq 2f
    mov w11, #1
    cmp w0, #'e'
    b.eq 2f
    mov w10, #1
    cmp w0, #'s'
    b.eq 2f
    mov w12, #1
    cmp w0, #'n'
    b.eq 2f
    mov w11, #0
    cmp w0, #'p'
    b.eq 2f
    mov w12, #3
    cmp w0, #'r'
    b.ne 8f
2:  stp w0, w10, [x20, #SL_KIND]
    stp w12, w11, [x20, #SL_SORT]
    bl Lbump
    SGK G_OPEN
    bl Lpeek
    cmp w0, #'['
    mov w0, #0
    b.ne 9f
    bl Lbump
    SGK G_KEY
    bl Lsel_opts
9:  PO
7:  ERR "argument.entity.selector.missing"
    PO
8:  ; "@" and the character, with the position after the @
    GC x19
    mov x9, x19
    bl Lclen
    sub x0, x19, #1
    add x1, x19, x10
    bl Lsub
    mov x21, x0
    ERR "argument.entity.selector.unknown"
    mov x1, x21
    bl Largs
    PO

.section __DATA,__const
.p2align 3
Lopt_names:
    PS "name"
    PS "distance"
    PS "level"
    PS "x"
    PS "y"
    PS "z"
    PS "dx"
    PS "dy"
    PS "dz"
    PS "x_rotation"
    PS "y_rotation"
    PS "limit"
    PS "sort"
    PS "gamemode"
    PS "team"
    PS "type"
    PS "tag"
    PS "nbt"
    PS "scores"
    PS "advancements"
    PS "predicate"
    .quad 0
Lopt_do:
    .quad Lo_name, Lo_dist, Lo_level, Lo_xyz, Lo_xyz, Lo_xyz, Lo_xyz, Lo_xyz, Lo_xyz, Lo_rot, Lo_rot
    .quad Lo_limit, Lo_sort, Lo_gamemode, Lo_team, Lo_type, Lo_tag, Lo_nbt, Lo_scores, Lo_adv, Lo_pred
.text
; Lusable(x0 SL*, w1 option) -> w0 1 when it can (still) be given. option_usable. Uses x9-x11
Lusable:
    ldr w9, [x0, #SL_USED]
    lsr w9, w9, w1
    and w9, w9, #1
    mov w10, #0                         ; index into SL_STATE
    cmp w1, #O_NAME
    b.eq 3f
    mov w10, #1
    cmp w1, #O_GAMEMODE
    b.eq 3f
    mov w10, #2
    cmp w1, #O_TEAM
    b.eq 3f
    mov w10, #3
    cmp w1, #O_TYPE
    b.eq 3f
    cmp w1, #O_LIMIT
    b.eq 2f
    cmp w1, #O_SORT
    b.eq 2f
    cmp w1, #O_TAG
    b.eq 1f
    cmp w1, #O_NBT
    b.eq 1f
    cmp w1, #O_PRED
    b.eq 1f
    eor w0, w9, #1
    ret
1:  mov w0, #1
    ret
2:  ldr w10, [x0, #SL_KIND]
    cmp w10, #'s'
    eor w0, w9, #1
    csel w0, wzr, w0, eq
    ret
3:  add x10, x0, w10, uxtw
    ldrb w10, [x10, #SL_STATE]
    cmp w10, #1
    cset w0, ne
    ret

; the options in brackets, x20 SL*
Lsel_opts:
    PU
    ldr x20, [x28, #CX_SELL]
    bl Lskipws
1:  bl Lpeek
    cbz w0, 7f
    cmp w0, #']'
    b.eq 6f
    bl Lskipws
    GC x19
    str x19, [x28, #CX_SGP]
    bl Lstring
    tbnz w0, #31, 9f
    mov x21, x1
    mov x0, x1
    adrp x1, Lopt_names@PAGE
    add x1, x1, Lopt_names@PAGEOFF
    bl Lname_of
    mov x22, x0
    CSTR x23, "argument.entity.options.unknown"
    tbnz x22, #63, 8f
    mov x0, x20
    mov w1, w22
    bl Lusable
    CSTR x23, "argument.entity.options.inapplicable"
    cbz w0, 8f
    bl Lskipws
    CSTR x23, "argument.entity.options.valueless"
    cmp w0, #'='
    b.ne 8f
    bl Lbump
    bl Lskipws
    str xzr, [x28, #CX_SG]
    adrp x9, Lopt_do@PAGE
    add x9, x9, Lopt_do@PAGEOFF
    ldr x9, [x9, x22, lsl #3]
    mov x0, x20
    mov w1, w22
    mov x2, x21
    blr x9
    tbnz w0, #31, 9f
    ldr w9, [x20, #SL_USED]
    mov w10, #1
    lsl w10, w10, w22
    orr w9, w9, w10
    str w9, [x20, #SL_USED]
    bl Lskipws
    SGK G_NEXT
    cbz w0, 1b
    cmp w0, #','
    b.eq 5f
    cmp w0, #']'
    b.eq 1b
    b 7f
5:  bl Lbump
    SGK G_KEY
    b 1b
6:  bl Lbump
    str xzr, [x28, #CX_SG]
    mov w0, #0
    PO
7:  ERR "argument.entity.options.unterminated"
    PO
8:  SC x19
    mov x0, x23
    bl Lerr
    mov x1, x21
    bl Largs
9:  PO

; Linvert -> w0 1 after "!", spaces around it allowed
Linvert:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lskipws
    cmp w0, #'!'
    mov w0, #0
    b.ne 1f
    bl Lbump
    bl Lskipws
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret
; Lfilter(x0 SL*, w1 option, w2 negative, x3 text, x4 id) -> x0 SF* added in front
Lfilter:
    PU
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov x23, x4
    mov x0, #SF_SIZE
    bl Lal
    ldr x9, [x19, #SL_FILT]
    str x9, [x0]
    str x0, [x19, #SL_FILT]
    stp w20, w21, [x0, #SF_KIND]
    stp x22, x23, [x0, #SF_STR]
    PO
; Lstate(x20 SL*, w0 which, w1 negative) -> w0 1 when one more of that sign fits. can_parse_element
Lstate:
    add x9, x20, w0, uxtw
    ldrb w9, [x9, #SL_STATE]
    cmp w9, #0
    cset w10, eq                        ; positive: only as the first
    cmp w9, #1
    cset w0, ne                         ; negative: unless a positive one is there
    cmp w1, #0
    csel w0, w0, w10, ne
    ret
; Lmark(x20 SL*, w0 which, w1 negative)
Lmark:
    add x9, x20, w0, uxtw
    add w10, w1, #1
    strb w10, [x9, #SL_STATE]
    ret
; error inapplicable for the option named x21, back at x19
Linapp:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ERRB "argument.entity.options.inapplicable", x19
    mov x1, x21
    bl Largs
    ldp x29, x30, [sp], #16
    ret

.macro OPTENTER
    PU
    mov x20, x0
    mov x21, x2
    mov w24, w1
    GC x19
.endm
Lo_name:
    OPTENTER
    bl Linvert
    mov w22, w0
    bl Lstring
    tbnz w0, #31, 9f
    mov x23, x1
    mov w0, #0
    mov w1, w22
    bl Lstate
    cbz w0, 8f
    mov w0, #0
    mov w1, w22
    bl Lmark
    b Lo_add
8:  bl Linapp
9:  PO
; adds the filter w24, negative w22, text x23
Lo_add:
    mov x0, x20
    mov w1, w24
    mov w2, w22
    mov x3, x23
    mov x4, #0
    bl Lfilter
    mov w0, #0
    PO
Lo_dist:
    OPTENTER
    mov w0, #2
    add x1, x20, #SL_DIST
    mov w2, #1
    bl Lbounds
    tbnz w0, #31, 9f
    ldp d0, d1, [x20, #SL_DIST]
    fcmp d0, #0.0
    b.mi 8f
    fcmp d1, #0.0
    b.mi 8f
9:  PO
8:  ERRB "argument.entity.options.distance.negative", x19
    PO
Lo_level:
    OPTENTER
    mov w0, #0
    add x1, x20, #SL_LEVEL
    mov w2, #1
    bl Lbounds
    tbnz w0, #31, 9f
    ldp x9, x10, [x20, #SL_LEVEL]
    orr x9, x9, x10
    tbnz x9, #63, 8f
    str wzr, [x20, #SL_ENTS]
9:  PO
8:  ERRB "argument.entity.options.level.negative", x19
    PO
Lo_xyz:
    OPTENTER
    mov w0, #2
    bl Lnumber
    tbnz w0, #31, 9f
    sub w9, w24, #O_X                   ; SL_DELTA follows SL_POS
    add x10, x20, #SL_POS
    str x1, [x10, w9, uxtw #3]
9:  PO
Lo_rot:
    OPTENTER
    mov w0, #3
    add x1, x20, #SL_XROT
    add x9, x20, #SL_YROT
    cmp w24, #O_YROT
    csel x1, x9, x1, eq
    mov w2, #0
    bl Lbounds
    PO
Lo_limit:
    OPTENTER
    mov w0, #0
    bl Lnumber
    tbnz w0, #31, 9f
    cmp w1, #1
    b.lt 8f
    str w1, [x20, #SL_LIMIT]
9:  PO
8:  ERRB "argument.entity.options.limit.toosmall", x19
    PO
Lo_sort:
    OPTENTER
    SGK G_SORT
    bl Lword
    mov x23, x0
    adrp x1, Lsort_names@PAGE
    add x1, x1, Lsort_names@PAGEOFF
    bl Lname_of
    tbnz x0, #63, 8f
    str w0, [x20, #SL_SORT]
    mov w0, #0
    PO
8:  ERRB "argument.entity.options.sort.irreversible", x19
    mov x1, x23
    bl Largs
    PO
Lo_gamemode:
    OPTENTER
    SGK G_GMODE
    bl Linvert
    mov w22, w0
    mov w1, w0
    mov w0, #1
    bl Lstate
    cbz w0, 7f
    bl Lword
    mov x23, x0
    adrp x1, Lgm_names@PAGE
    add x1, x1, Lgm_names@PAGEOFF
    bl Lname_of
    tbnz x0, #63, 8f
    mov x4, x0
    str wzr, [x20, #SL_ENTS]
    mov x0, x20
    mov w1, w24
    mov w2, w22
    mov x3, x23
    bl Lfilter
    mov w0, #1
    mov w1, w22
    bl Lmark
    mov w0, #0
    PO
7:  bl Linapp
    PO
8:  ERRB "argument.entity.options.mode.invalid", x19
    mov x1, x23
    bl Largs
    PO
Lo_team:
    OPTENTER
    bl Linvert
    mov w22, w0
    bl Lword
    mov x23, x0
    mov w0, #2
    mov w1, w22
    bl Lstate
    cbz w0, 7b
    mov w0, #2
    mov w1, w22
    bl Lmark
    b Lo_add
Lo_tag:
    OPTENTER
    bl Linvert
    mov w22, w0
    bl Lword
    mov x23, x0
    b Lo_add
Lo_nbt:
    OPTENTER
    bl Linvert
    mov w22, w0
    GC x19
    bl Lcompound
    tbnz w0, #31, 9f
    mov x0, x19
    GC x1
    bl Lsub
    mov x23, x0
    b Lo_add
9:  PO
Lo_pred:
    OPTENTER
    bl Linvert
    mov w22, w0
    bl Lident
    tbnz w0, #31, 9b
    mov x23, x1
    b Lo_add
Lo_type:
    OPTENTER
    SGK G_TYPE
    bl Linvert
    mov w22, w0
    bl Lskipws
    cmp w0, #'#'
    b.eq 3f
    mov w0, #3
    mov w1, w22
    bl Lstate
    cbz w0, 7f
    bl Lident
    tbnz w0, #31, 9f
    mov x23, x1
    mov x0, x1
    bl _ent_find
    sxtw x4, w0
    tbnz w0, #31, 8f
    cbnz w22, 1f
    mov x0, x23
    str x4, [x28, #CX_T1]
    CSTR x1, "minecraft:player"
    bl _strcmp
    ldr x4, [x28, #CX_T1]
    cbnz w0, 1f
    str wzr, [x20, #SL_ENTS]
1:  mov x0, x20
    mov w1, w24
    mov w2, w22
    mov x3, x23
    bl Lfilter
    ; a positive type takes the place of "players only": Lsel looks at SL_STATE
    mov w0, #3
    mov w1, w22
    bl Lmark
    mov w0, #0
9:  PO
3:  ; #tag: as a negative one, and each tag once
    bl Lbump
    bl Lskipws
    mov w0, #3
    mov w1, #1
    bl Lstate
    cbz w0, 7f
    bl Lident
    tbnz w0, #31, 9b
    mov x23, x1
    ldr x9, [x20, #SL_FILT]
4:  cbz x9, 5f
    str x9, [x28, #CX_T1]
    ldr w10, [x9, #SF_KIND]
    cmp w10, #O_TYPE | 256
    b.ne 41f
    ldr x0, [x9, #SF_STR]
    mov x1, x23
    bl _strcmp
    cbz w0, 7f
41: ldr x9, [x28, #CX_T1]
    ldr x9, [x9]
    b 4b
5:  mov w0, #2
    mov x1, x23
    bl _tag_find
    sxtw x4, w0
    mov x0, x20
    mov w1, #O_TYPE | 256               ; 256: SF_ID is a tag
    mov w2, w22
    mov x3, x23
    bl Lfilter
    mov w9, #2
    strb w9, [x20, #SL_STATE + 3]
    mov w0, #0
    PO
7:  bl Linapp
    PO
8:  ERRB "argument.entity.options.type.invalid", x19
    mov x1, x23
    bl Largs
    PO
; {objective=range,...}
Lo_scores:
    OPTENTER
    mov w0, #'{'
    bl Lexpect
    tbnz w0, #31, 9f
    bl Lskipws
1:  bl Lpeek
    cbz w0, 5f
    cmp w0, #'}'
    b.eq 5f
    bl Lskipws
    bl Lword
    mov x23, x0
    bl Lskipws
    mov w0, #'='
    bl Lexpect
    tbnz w0, #31, 9f
    bl Lskipws
    mov x0, x20
    mov w1, w24
    mov w2, #0
    mov x3, x23
    mov x4, #0
    bl Lfilter
    add x1, x0, #32
    mov w0, #0
    mov w2, #1
    bl Lbounds
    tbnz w0, #31, 9f
    bl Lcomma
    b 1b
5:  mov w0, #'}'
    bl Lexpect
9:  PO
; spaces and one optional comma
Lcomma:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lskipws
    cmp w0, #','
    b.ne 1f
    bl Lbump
1:  ldp x29, x30, [sp], #16
    ret
; {advancement=true|false|{criterion=true,...},...}. Each is kept as text for the callback: SF_STR its id, SF_ID text
Lo_adv:
    OPTENTER
    mov w22, #0
    mov w0, #'{'
    bl Lexpect
    tbnz w0, #31, 9f
    bl Lskipws
1:  bl Lpeek
    cbz w0, 5f
    cmp w0, #'}'
    b.eq 5f
    bl Lskipws
    bl Lident
    tbnz w0, #31, 9f
    mov x23, x1
    mov w22, #1
    bl Lskipws
    mov w0, #'='
    bl Lexpect
    tbnz w0, #31, 9f
    bl Lskipws
    GC x19
    cmp w0, #'{'
    b.eq 2f
    bl Lbool
    tbnz w0, #31, 9f
    b 4f
2:  bl Lbump
    bl Lskipws
21: bl Lpeek
    cbz w0, 3f
    cmp w0, #'}'
    b.eq 3f
    bl Lskipws
    bl Lunq
    bl Lskipws
    mov w0, #'='
    bl Lexpect
    tbnz w0, #31, 9f
    bl Lskipws
    bl Lbool
    tbnz w0, #31, 9f
    bl Lcomma
    b 21b
3:  mov w0, #'}'
    bl Lexpect
    tbnz w0, #31, 9f
4:  mov x0, x19
    GC x1
    bl Lsub
    mov x4, x0
    mov x0, x20
    mov w1, w24
    mov w2, #0
    mov x3, x23
    bl Lfilter
    bl Lcomma
    b 1b
5:  mov w0, #'}'
    bl Lexpect
    tbnz w0, #31, 9f
    cbz w22, 9f
    str wzr, [x20, #SL_ENTS]
9:  PO

.section __DATA,__const
.p2align 3
Lp_tab:
    .quad 0, Lp_int, Lp_float, Lp_double, Lp_bool, Lp_word, Lp_greedy, Lp_ent, Lp_holder, Lp_bpos
    .quad Lp_vec3, Lp_vec2, Lp_rot, Lp_block, Lp_bpred, Lp_item, Lp_ipred, Lp_id, Lp_res, Lp_rest
    .quad Lp_gmode, Lp_time, Lp_msg, Lp_nbt, Lp_tag, Lp_anchor, Lp_swizzle, Lp_enum, Lp_slot, Lp_slots
    .quad Lp_particle, Lp_op, Lp_irange, Lp_path, Lp_roid, Lp_ssrc, Lp_frange, Lp_criterion, Lp_string
.text

; ---------------------------------------------------------------- the parse (lib.rs, parse_nodes)
; PR: what one branch gave
.set PQ_LAST, 0              ; AV* last node read
.set PQ_CUR, 8               ; read position
.set PQ_ERR, 16              ; the first error, a copy
.set PQ_NERR, 24             ; u32
.set PQ_CMD, 28              ; u32
.set PQ_CROOT, 32            ; u32 node the last context starts from
.set PQ_CSTART, 40           ; and where in the text
.set PQ_SIZE, 48
.set ER_NEXT, KM_SIZE + 8    ; in a saved error: the next one of the same place, for _cmd_look
.set MAX_DEPTH, 128
.set MAX_VISITS, 100000

; Lnd(w0 index) -> x0 ND*
Lnd:
    mov w9, #ND_SIZE
    adrp x10, Lnodes_tab@PAGE
    add x10, x10, Lnodes_tab@PAGEOFF
    umaddl x0, w0, w9, x10
    ret

; Lparse(w0 node, x1 position, x2 AV* so far, w3 context's root, x4 context's start, w5 command so far,
; w6 depth) -> x0 PR*
Lparse:
    ENTER 64
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov x23, x4
    mov w24, w5
    mov w25, w6
    mov x26, #0                         ; best branch
    mov w27, #0                         ; errors
    stp xzr, xzr, [sp]                  ; first error, key of the best branch
    str xzr, [sp, #48]                  ; last error, when all are kept
    cmp w25, #MAX_DEPTH
    b.hs Lpa_none
    ldr w9, [x28, #CX_VISITS]
    MOV32 w10, MAX_VISITS
    cmp w9, w10
    b.hi Lpa_none
    ; the children worth trying: the literal that is the next word, or else the arguments
    mov w0, w19
    bl Lnd
    mov w12, #0
    ldrh w11, [x0, #ND_CHILD]
    str w11, [sp, #16]                  ; child to try
    str wzr, [sp, #20]                  ; 1 = only this one
1:  cbz w11, 3f
    mov w0, w11
    bl Lnd
    add w12, w12, #1
    ldrb w9, [x0, #ND_KIND]
    cmp w9, #1
    b.ne 2f
    ldr w9, [sp, #20]
    cbnz w9, 2f
    ldr x13, [x0]
    mov x14, x20
11: ldrb w9, [x13], #1
    ldrb w10, [x14], #1
    cbz w9, 12f
    cmp w9, w10
    b.eq 11b
    b 2f
12: cbz w10, 13f
    cmp w10, #' '
    b.ne 2f
13: mov w9, #1
    stp w11, w9, [sp, #16]
2:  ldrh w11, [x0, #ND_NEXT]
    b 1b
3:  ldr w9, [x28, #CX_VISITS]
    add w9, w9, w12
    str w9, [x28, #CX_VISITS]
    MOV32 w10, MAX_VISITS
    cmp w9, w10
    b.hi Lpa_none

Lpa_next:
    ldr w0, [sp, #16]
    cbz w0, Lpa_done
    str w0, [sp, #24]
    bl Lnd
    str x0, [sp, #32]                   ; ND*
    ldrh w9, [x0, #ND_NEXT]
    ldr w10, [sp, #20]
    cmp w10, #0
    csel w9, w9, wzr, eq
    str w9, [sp, #16]
    cbnz w10, 1f
    ldrb w9, [x0, #ND_KIND]
    cmp w9, #1
    b.eq Lpa_next
1:  ldrb w9, [x0, #ND_PERM]
    ldr w10, [x28, #CX_LEVEL]
    cmp w9, w10
    b.hi Lpa_next
    ldr w9, [x28, #CX_VISITS]
    add w9, w9, #1
    str w9, [x28, #CX_VISITS]
    MOV32 w10, MAX_VISITS
    cmp w9, w10
    b.hi Lpa_done
    mov x0, #AV_SIZE
    bl Lal
    str x0, [sp, #40]                   ; AV*
    ldr w9, [sp, #24]
    stp w9, w22, [x0, #AV_NODE]
    str x20, [x0, #AV_S]
    str x21, [x0, #AV_PREV]
    cmp x20, x23
    cset w9, eq
    str w9, [x0, #AV_CTX]
    SC x20
    mov x1, x0
    ldr x0, [sp, #32]
    ldrb w9, [x0, #ND_KIND]
    cmp w9, #1
    b.ne 2f
    ldr x0, [x0]                        ; a literal: relevant() already compared it
    bl _strlen
    add x9, x20, x0
    SC x9
    b 3f
2:  ldrb w9, [x0, #ND_ARG]
    adrp x10, Lp_tab@PAGE
    add x10, x10, Lp_tab@PAGEOFF
    ldr x9, [x10, x9, lsl #3]
    blr x9
    tbnz w0, #31, Lpa_err
3:  bl Lpeek
    cbz w0, 4f
    cmp w0, #' '
    b.eq 4f
    ERR "command.expected.separator"
Lpa_err:
    add w27, w27, #1
    cmp w27, #1
    b.ne 31f
    bl Lsave_err
    str x0, [sp]
    b 32f
31: adrp x9, Lall_errs@PAGE             ; only _cmd_look wants the others
    ldr w9, [x9, Lall_errs@PAGEOFF]
    cbz w9, Lpa_next
    bl Lsave_err
    ldr x9, [sp, #48]
    str x0, [x9, #ER_NEXT]
32: str xzr, [x0, #ER_NEXT]
    str x0, [sp, #48]
    b Lpa_next
4:  ldr x11, [sp, #40]
    GC x9
    str x9, [x11, #AV_E]
    ldr x12, [sp, #32]
    ldrh w13, [x12, #ND_REDIR]
    mov w14, #0xffff
    cmp w13, w14
    b.eq 5f
    cbz w0, 6f
    ; on to another part of the tree, in a context of its own
    add x1, x9, #1
    mov w0, w13
    mov x2, x11
    mov w3, w13
    mov x4, x1
    mov w5, #0
    add w6, w25, #1
    bl Lparse
    LEAVE
5:  cbz w0, 6f
    ldrb w10, [x9, #1]
    cbz w10, 6f
    add x1, x9, #1
    ldr w0, [sp, #24]
    mov x2, x11
    mov w3, w22
    mov x4, x23
    ldrh w5, [x12, #ND_CMD]
    add w6, w25, #1
    bl Lparse
    b 7f
6:  mov x0, #PQ_SIZE
    bl Lal
    ldr x11, [sp, #40]
    ldr x12, [sp, #32]
    GC x9
    stp x11, x9, [x0, #PQ_LAST]
    ldrh w10, [x12, #ND_CMD]
    str w10, [x0, #PQ_CMD]
    str w22, [x0, #PQ_CROOT]
    str x23, [x0, #PQ_CSTART]
7:  ; the best branch read everything, then has no errors, then runs something. The first of equals stays
    ldr x9, [x0, #PQ_CUR]
    ldrb w9, [x9]
    cmp w9, #0
    cset w9, ne
    ldp w10, w11, [x0, #PQ_NERR]
    cmp w10, #0
    cset w10, ne
    cmp w11, #0
    cset w11, eq
    orr w12, w9, w10
    orr w11, w11, w12
    orr w10, w10, w9, lsl #1
    orr w10, w11, w10, lsl #1
    ldr w11, [sp, #8]
    cbz x26, 8f
    cmp w10, w11
    b.hs Lpa_next
8:  mov x26, x0
    str w10, [sp, #8]
    b Lpa_next
Lpa_done:
    mov x0, x26
    cbnz x0, 9f
Lpa_none:
    mov x0, #PQ_SIZE
    bl Lal
    stp x21, x20, [x0, #PQ_LAST]
    ldr x9, [sp]
    str x9, [x0, #PQ_ERR]
    stp w27, w24, [x0, #PQ_NERR]
    str w22, [x0, #PQ_CROOT]
    str x23, [x0, #PQ_CSTART]
9:  LEAVE

; Lload(x0 text) -> w0 0 with the text in the arena and the parser at its start, or -1 when it is too long
Lload:
    PU
    mov x19, x0
    ldr x9, [x28, #CX_BASE]
    str x9, [x28, #CX_AP]
    str xzr, [x28, #CX_PATH]
    str xzr, [x28, #CX_CMD]
    str xzr, [x28, #CX_SG]
    str xzr, [x28, #CX_NERR]
    str wzr, [x28, #CX_VISITS]
    str xzr, [x28, #CX_ERR]
    MOV32 w1, MAX_INPUT * 3 + 1
    bl _strnlen
    mov x20, x0
    add x0, x0, #2
    bl Lal
    str x0, [x28, #CX_STR]
    SC x0
    add x9, x0, x20
    str x9, [x28, #CX_END]
    mov x1, x19
    mov x2, x20
    bl _memcpy
    ldp x0, x1, [x28, #CX_STR]
    bl Lunits
    MOV32 w9, MAX_INPUT
    cmp w0, w9
    mov w0, #0
    b.ls 1f
    ldr x9, [x28, #CX_STR]              ; nothing of it is looked at
    strb wzr, [x9]
    str x9, [x28, #CX_END]
    mov w0, #-1
1:  PO
; Lparse_all -> x0 PR* of the text from the read position on
Lparse_all:
    mov w0, #0
    GC x1
    mov x2, #0
    mov w3, #0
    mov x4, x1
    mov w5, #0
    mov w6, #0
    b Lparse

; ---------------------------------------------------------------- the parser as others use it
; _cmd_init(): links the tree and adds the game rules. Once, before anything else here
FN _cmd_init
    ENTER 64
    adrp x9, Lready@PAGE
    ldr w10, [x9, Lready@PAGEOFF]
    cbnz w10, 9f
    mov w10, #1
    str w10, [x9, Lready@PAGEOFF]
    bl Llink
    bl Lrx_init
9:  LEAVE
; _cmd_new() -> CX*, a parser and its 16 MB of memory (untouched until used)
FN _cmd_new
    ENTER
    bl _cmd_init
    mov x0, #CX_SIZE
    bl _rt_alloc
    mov x28, x0
    MOV32 w0, ARENA_SIZE
    bl _malloc
    cbnz x0, 1f
    CSTR x0, "command: out of memory"
    bl _rt_panic
1:  str x0, [x28, #CX_BASE]
    str x0, [x28, #CX_AP]
    MOV32 w9, ARENA_SIZE
    add x9, x0, x9
    str x9, [x28, #CX_AE]
    mov x0, x28
    LEAVE
; _cmd_free(x0 CX*)
FN _cmd_free
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    cbz x0, 1f
    ldr x0, [x0, #CX_BASE]
    bl _free
    ldr x0, [sp, #16]
    bl _rt_free
1:  ldp x29, x30, [sp], #32
    ret

; _cmd_parse(x0 CX*, x1 text without the slash, w2 permission level) -> w0 the command (C_*), or 0 with
; the error in _cmd_error
FN _cmd_parse
    ENTER
    mov x28, x0
    str w2, [x28, #CX_LEVEL]
    str x29, [x28, #CX_JFP]
    mov x0, x1
    bl Lload
    tbnz w0, #31, Lcp_long
    adrp x9, Lall_errs@PAGE
    str wzr, [x9, Lall_errs@PAGEOFF]
    bl Lparse_all
Lcp_have:
    ldr x9, [x0, #PQ_LAST]
    str x9, [x28, #CX_PATH]
    ldr w9, [x0, #PQ_NERR]
    str w9, [x28, #CX_NERR]
    ldr x19, [x0, #PQ_CUR]
    ldr w9, [x28, #CX_VISITS]
    MOV32 w10, MAX_VISITS
    cmp w9, w10
    b.ls 1f
    ldr x19, [x28, #CX_STR]             ; too much work: as if nothing had been found
    mov x9, #0
    str x9, [x28, #CX_PATH]
    ldrb w10, [x19]
    b 4f
1:  ldrb w9, [x19]
    cbz w9, 5f
    ldr w9, [x0, #PQ_NERR]
    cmp w9, #1
    b.ne 2f
    ldr x0, [x0, #PQ_ERR]
    bl Lload_err
    b 9f
2:  ; the text that was read decides which of the two it is
    ldr x10, [x28, #CX_STR]
    ldr x9, [x28, #CX_PATH]
3:  cbz x9, 4f
    ldp x11, x9, [x9, #AV_E]
    cmp x11, x10
    b.ls 3b
    ERRB "command.unknown.argument", x19
    b 9f
4:  ERRB "command.unknown.command", x19
    b 9f
5:  ldr w9, [x0, #PQ_CMD]
    cbz w9, 4b
    str x9, [x28, #CX_CMD]
    mov w0, w9
    LEAVE
Lcp_long:
    ldr x19, [x28, #CX_STR]
    b 4b
9:  mov w0, #0
    LEAVE

; _cmd_look(x0 CX*, x1 text with its slash, w2 permission level, x3 LK* out) -> w0 as _cmd_parse, for colors and
; hints while a line is typed. Places in errors count the slash. LK: 0 the copy of the text the pointers point into
; (NULL: nothing was read), 8 AV* of the last node, 16 where reading stopped, 24 where the last context starts, 32 u32
; its root, 36 u32 errors, 40 the first of them for _cmd_error_at
.zerofill __DATA,__bss,Lall_errs,4,2
FN _cmd_look
    ENTER
    mov x28, x0
    mov x20, x3
    stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
    stp xzr, xzr, [x20, #32]
    str w2, [x28, #CX_LEVEL]
    str x29, [x28, #CX_JFP]
    mov x0, x1
    bl Lload
    tbnz w0, #31, Lcp_long
    GC x9
    ldrb w10, [x9]
    cmp w10, #'/'
    cinc x9, x9, eq
    SC x9
    mov x21, x9
    adrp x9, Lall_errs@PAGE
    mov w10, #1
    str w10, [x9, Lall_errs@PAGEOFF]
    bl Lparse_all
    adrp x9, Lall_errs@PAGE
    str wzr, [x9, Lall_errs@PAGEOFF]
    ldr x9, [x28, #CX_STR]
    str x9, [x20]
    stp x21, x21, [x20, #16]
    ldr w9, [x28, #CX_VISITS]
    MOV32 w10, MAX_VISITS
    cmp w9, w10
    b.hi Lcp_have                       ; too much work: as if nothing had been found
    ldp x10, x11, [x0, #PQ_LAST]
    ldr x12, [x0, #PQ_CSTART]
    stp x10, x11, [x20, #8]
    str x12, [x20, #24]
    ldr w9, [x0, #PQ_CROOT]
    ldr w10, [x0, #PQ_NERR]
    stp w9, w10, [x20, #32]
    ldr x9, [x0, #PQ_ERR]
    str x9, [x20, #40]
    b Lcp_have
; _cmd_error_at(x0 CX*, x1 one of _cmd_look's errors) -> x0 KM* of it, x1 the next one or NULL. From then on it is
; the error of _cmd_error and _cmd_error_text
FN _cmd_error_at
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x28, [sp, #16]
    mov x28, x0
    mov x0, x1
    ldr x1, [x1, #ER_NEXT]
    str x1, [sp, #24]
    bl Lload_err
    mov x0, x28
    bl _cmd_error
    ldr x1, [sp, #24]
    ldr x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _cmd_node(w0 node) -> w0 first child, w1 next sibling (0 none), w2 kind 0 root 1 literal 2 argument, w3 1 = a
; command may end here, w4 level it needs
FN _cmd_node
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lnd
    mov x9, x0
    ldrh w0, [x9, #ND_CHILD]
    ldrh w1, [x9, #ND_NEXT]
    ldrb w2, [x9, #ND_KIND]
    ldrh w3, [x9, #ND_CMD]
    cmp w3, #0
    cset w3, ne
    ldrb w4, [x9, #ND_PERM]
    ldp x29, x30, [sp], #16
    ret

; _cmd_error(x0 CX*) -> x0 KM* of the last error (KM_CUR the UTF-16 position, -1 without one), or NULL
FN _cmd_error
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x28, [sp, #16]
    mov x28, x0
    ldr x9, [x28, #CX_ERR]
    mov x0, #0
    cbz x9, 9f
    mov w0, #-1
    ldr x1, [x28, #CX_ECUR]
    cbz x1, 1f
    ldr x0, [x28, #CX_STR]
    bl Lunits
1:  add x9, x28, #CX_ERR
    str w0, [x9, #KM_CUR]
    mov x0, x9
9:  ldr x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _cmd_error_parts(x0 CX*, x1 cstr out[2]) -> w0 1, out[0] up to ten characters before the error ("..."
; in front when there were more) and out[1] the rest of the line; 0 for an error without a place.
; Chat shows them gray and red, then command.context.here. Valid until the next parse
FN _cmd_error_parts
    ENTER 16
    mov x28, x0
    mov x19, x1
    str x29, [x28, #CX_JFP]
    ldr x20, [x28, #CX_ECUR]
    cbz x20, 9f
    ldr x9, [x28, #CX_ERR]
    cbz x9, 9f
    ldr x21, [x28, #CX_STR]
    mov x0, x21
    mov x1, x20
    bl Lunits
    subs w22, w0, #10
    b.le 2f
    ; ten units back. A pair that would be cut is left out
    mov w9, #0
1:  cmp w9, w22
    b.ge 2f
    ldrb w10, [x21]
    cmp w10, #0xf0
    mov w11, #1
    cinc w11, w11, hs
    add w9, w9, w11
11: ldrb w10, [x21, #1]!
    and w10, w10, #0xc0
    cmp w10, #0x80
    b.eq 11b
    b 1b
2:  mov x0, x21
    mov x1, x20
    bl Lsub
    cmp w22, #0
    b.le 3f
    mov x1, x0
    CSTR x0, "..."
    bl Lcat
3:  str x0, [x19]
    str x20, [x19, #8]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _cmd_error_text(x0 CX*, x1 buf, x2 bytes) -> x0 length: "... at position N: ...<--[HERE]"
FN _cmd_error_text
    ENTER 16
    mov x28, x0
    mov x19, x1
    mov x20, x2
    bl _cmd_error
    mov x21, x0
    cbnz x0, 1f
    cbz x20, 9f
    strb wzr, [x19]
    b 9f
1:  mov x0, x28
    mov x1, sp
    bl _cmd_error_parts
    cbz w0, 2f
    str x29, [x28, #CX_JFP]
    ldr x0, [sp]
    CSTR x1, "<--[HERE]"
    bl Lcat
    mov x22, x0
    CSTR x0, "command.context.parse_error"
    bl Lmsg
    mov x23, x0
    mov x1, x21
    mov w2, #A_MSG
    bl Marg
    ldr w1, [x21, #KM_CUR]
    bl Marg_i
    mov x1, x22
    bl Marg_s
    mov x21, x23
2:  mov x0, x21
    mov x1, x19
    mov x2, x20
    bl _msg_text
    LEAVE
9:  mov x0, #0
    LEAVE

; ---------------------------------------------------------------- messages
; Lmsg(x0 key) -> x0 a new message, the one Marg adds to. Marg(x1 value, w2 type), Marg_s cstr, Marg_i int
Lmsg:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, #KM_SIZE
    bl Lal
    ldr x9, [sp, #16]
    str x9, [x0]
    mov w9, #-1
    str w9, [x0, #KM_CUR]
    str x0, [x28, #CX_MSG]
    ldp x29, x30, [sp], #32
    ret
Marg_i:
    mov w2, #A_INT
    b Marg
Marg_s:
    mov w2, #A_STR
Marg:
    ldr x9, [x28, #CX_MSG]
    ldr w10, [x9, #KM_N]
    add x11, x9, x10, lsl #4
    uxtw x2, w2
    stp x2, x1, [x11, #KM_A]
    add w10, w10, #1
    str w10, [x9, #KM_N]
    ret

; _msg_lang(x0 key) -> x0 the language's text or NULL. The game renames keys of its language file when it
; loads it (lang.rs, apply_deprecated); these are the ones the commands use. The pack has the file as it
; is, so the text is looked for under the old name first
.section __DATA,__const
.p2align 3
Lren:                                   ; name in the code, name in the file
    PS "commands.drop.no_loot_table.entity"
    PS "commands.drop.no_loot_table"
    PS "snbt.parser.underscore_not_allowed"
    PS "snbt.parser.undescore_not_allowed"
    PS "commands.setworldspawn.success"
    PS "commands.setworldspawn.success.new"
    PS "commands.spawnpoint.success.multiple"
    PS "commands.spawnpoint.success.multiple.new"
    PS "commands.spawnpoint.success.single"
    PS "commands.spawnpoint.success.single.new"
    PS "commands.effect.clear.specific.success.multiple"
    PS "commands.effect.clear.specific.success.multiple.new"
    PS "commands.effect.clear.specific.success.single"
    PS "commands.effect.clear.specific.success.single.new"
    PS "commands.effect.give.success.multiple"
    PS "commands.effect.give.success.multiple.new"
    PS "commands.effect.give.success.single"
    PS "commands.effect.give.success.single.new"
    .quad 0
.text
FN _msg_lang
    PU
    mov x19, x0
    ADR x20, Lren
1:  ldr x0, [x20]
    cbz x0, 2f
    mov x1, x19
    bl _strcmp
    add x20, x20, #16
    cbnz w0, 1b
    ldur x0, [x20, #-8]
    bl _lang_get
    cbnz x0, 3f
2:  mov x0, x19
    bl _lang_get
3:  PO
; _msg_text(x0 KM*, x1 buf, x2 bytes) -> x0 length. The language's text with the arguments put in, cut
; to fit. A key without a text stands for itself
FN _msg_text
    ENTER
    mov x19, x1
    cbz x2, 9f
    add x2, x1, x2
    sub x2, x2, #1                      ; room for the NUL
    mov w3, #0
    bl Lfmt
    strb wzr, [x0]
    sub x0, x0, x19
    LEAVE
9:  mov x0, #0
    LEAVE
; Lput(x0 cstr, x1 at, x2 end) -> x0 where the copy ends
Lput:
1:  ldrb w9, [x0], #1
    cbz w9, 2f
    cmp x1, x2
    b.hs 2f
    strb w9, [x1], #1
    b 1b
2:  mov x0, x1
    ret
; Lfmt(x0 KM*, x1 at, x2 end, w3 depth) -> x0 end of the text. TranslatableContents.decomposeTemplate:
; %s, %N$s and %%. Anything else after a % and a missing argument show the text as it is
Lfmt:
    ENTER 400
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov x27, x1
    ldr x0, [x19]
    bl _msg_lang
    cbnz x0, 1f
    ldr x0, [x19]
1:  mov x23, x0
    mov x24, x0
    mov w25, #0                         ; next argument of %s
    cmp w22, #8
    b.hi 8f
2:  ldrb w9, [x23], #1
    cbz w9, 9f
    cmp w9, #'%'
    b.eq 3f
    cmp x20, x21
    b.hs 9f
    strb w9, [x20], #1
    b 2b
3:  ldrb w9, [x23], #1
    cmp w9, #'%'
    b.eq 5f
    mov w26, w25
    cmp w9, #'s'
    b.eq 4f
    ; %N$s
    mov w26, #0
    mov w11, #10
31: sub w10, w9, #'0'
    cmp w10, #10
    b.hs 32f
    madd w26, w26, w11, w10
    cmp w26, #100
    b.hi 8f
    ldrb w9, [x23], #1
    b 31b
32: cmp w9, #'$'
    b.ne 8f
    ldrb w9, [x23], #1
    cmp w9, #'s'
    b.ne 8f
    sub w26, w26, #1
    b 41f
4:  add w25, w25, #1
41: ldr w9, [x19, #KM_N]
    cmp w26, w9
    b.hs 8f
    add x10, x19, #KM_A
    add x10, x10, w26, uxtw #4
    ldp x11, x12, [x10]
    cmp w11, #A_STR
    b.eq 6f
    cmp w11, #A_INT
    b.eq 61f
    cmp w11, #A_DBL
    b.eq 62f
    cmp w11, #A_FLT
    b.eq 63f
    cmp w11, #A_FIX6
    b.eq 64f
    cmp w11, #A_KEY
    b.eq 65f
    mov x0, x12                         ; a message
    b 66f
65: str x12, [sp]                       ; a key: a message without arguments
    str wzr, [sp, #KM_N]
    mov x0, sp
66: mov x1, x20
    mov x2, x21
    add w3, w22, #1
    bl Lfmt
    mov x20, x0
    b 2b
61: mov x0, sp
    mov x1, x12
    bl _rt_itoa
    b 7f
62: mov x0, sp
    fmov d0, x12
    bl _num_dtoa
    b 7f
63: mov x0, sp
    fmov s0, w12
    bl _num_ftoa
    b 7f
64: mov x0, sp
    fmov d0, x12
    mov w1, #6
    bl _num_fixed
7:  strb wzr, [sp, x0]
    mov x12, sp
6:  mov x0, x12
    mov x1, x20
    mov x2, x21
    bl Lput
    mov x20, x0
    b 2b
5:  cmp x20, x21
    b.hs 9f
    strb w9, [x20], #1
    b 2b
8:  mov x0, x24                         ; the bare text
    mov x1, x27
    mov x2, x21
    bl Lput
    LEAVE
9:  mov x0, x20
    LEAVE

; ---------------------------------------------------------------- finding arguments of a parsed command
; _cmd_av(x0 AV*, x1 name) -> x0 the AV of that name in the same context, or NULL
FN _cmd_av
    PU
    mov x19, x0
    mov x20, x1
1:  cbz x19, 9f
    ldr w0, [x19, #AV_NODE]
    bl Lnd
    ldr x0, [x0]
    mov x1, x20
    bl _strcmp
    cbz w0, 9f
    ldr w9, [x19, #AV_CTX]
    cbnz w9, 2f
    ldr x19, [x19, #AV_PREV]
    b 1b
2:  mov x19, #0
9:  mov x0, x19
    PO
; _cmd_arg(x0 CX*, x1 name) -> x0 AV* in the last context of the parsed command, or NULL
FN _cmd_arg
    ldr x0, [x0, #CX_PATH]
    b _cmd_av
; _cmd_avname(x0 AV*) -> x0 name of its node
FN _cmd_avname
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x0, #AV_NODE]
    bl Lnd
    ldr x0, [x0]
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- suggestions
; SU: one suggestion
.set SU_TEXT, 0
.set SU_START, 8             ; where the text it replaces starts
.set SU_INT, 16              ; i64, with the flag after it
.set SU_ISINT, 24
.set SU_SIZE, 32

; Lsg_at(x0 position): what follows is suggested for the text from there on
Lsg_at:
    PU
    ldr x1, [x28, #CX_END]
    cmp x0, x1
    csel x0, x0, x1, lo
    str x0, [x28, #CX_SUGS]
    bl Lsub
    str x0, [x28, #CX_REM]
1:  ldrb w9, [x0]
    cbz w9, 2f
    sub w10, w9, #'A'
    cmp w10, #26
    b.hs 11f
    add w9, w9, #32
    strb w9, [x0]
11: add x0, x0, #1
    b 1b
2:  PO
; Lsuggest(x0 text that stays): adds it unless it is what stands there
Lsuggest:
    PU
    mov x19, x0
    ldr x1, [x28, #CX_SUGS]
    bl _strcmp
    cbz w0, 9f
    mov w20, #0
    mov x21, #0
Lsu_add:
    ldr x9, [x28, #CX_SUGN]
    cmp x9, #MAX_SUGG
    b.hs 9f
    ldr x10, [x28, #CX_SUGV]
    add x10, x10, x9, lsl #5
    add x9, x9, #1
    str x9, [x28, #CX_SUGN]
    ldr x11, [x28, #CX_SUGS]
    stp x19, x11, [x10]
    stp x21, x20, [x10, #SU_INT]
9:  PO
; Lsuggest_int(x0 digits): sorted by value
Lsuggest_int:
    PU
    mov x19, x0
    mov w1, #0
    bl Lto_long
    mov x21, x1
    mov w20, #1
    b Lsu_add
; Lstarts(x0 prefix, x1 text) -> w0 1 when the text starts with it, capitals of the text as small ones
Lstarts:
1:  ldrb w9, [x0], #1
    cbz w9, 2f
    ldrb w10, [x1], #1
    sub w11, w10, #'A'
    cmp w11, #26
    b.hs 11f
    add w10, w10, #32
11: cmp w9, w10
    b.eq 1b
    mov w0, #0
    ret
2:  mov w0, #1
    ret
; Lmatch(x0 typed, x1 text, w2 a character that ends the text besides NUL) -> w0 1 when the typed part
; starts the text or a part of it after . _ or /. matches_sub_str. Uses x9-x13
Lmatch:
    mov x13, x0
    mov x12, x1
1:  mov x0, x13
    mov x1, x12
2:  ldrb w9, [x0], #1
    cbz w9, 8f
    ldrb w10, [x1], #1
    cmp w10, w2
    b.eq 3f
    sub w11, w10, #'A'
    cmp w11, #26
    b.hs 21f
    add w10, w10, #32
21: cmp w9, w10
    b.eq 2b
3:  ldrb w10, [x12], #1
    cbz w10, 7f
    cmp w10, w2
    b.eq 7f
    cmp w10, #'.'
    b.eq 1b
    cmp w10, #'_'
    b.eq 1b
    cmp w10, #'/'
    b.eq 1b
    b 3b
7:  mov w0, #0
    ret
8:  mov w0, #1
    ret
; Lsug_match(x0 text): suggest_matching for one candidate
Lsug_match:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x0
    ldr x0, [x28, #CX_REM]
    mov w2, #0
    bl Lmatch
    cbz w0, 1f
    ldr x0, [sp, #16]
    bl Lsuggest
1:  ldp x29, x30, [sp], #32
    ret
; Lsug_names(x0 table of cstr): each of them
Lsug_names:
    PU
    mov x19, x0
1:  ldr x0, [x19], #8
    cbz x0, 2f
    bl Lsug_match
    b 1b
2:  PO
; Lsug_id(x0 id, x1 prefix "", "#", "!" or "!#", x2 suffix): suggest_resources for one id
Lsug_id:
    PU
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x22, [x28, #CX_REM]
    ldrb w9, [x20]
    cbz w9, 2f
    ldrb w9, [x22]
    cbz w9, 5f                          ; nothing typed: all of them
    mov w10, #0
1:  ldrb w9, [x20, x10]
    cbz w9, 11f
    ldrb w11, [x22, x10]
    cmp w9, w11
    b.ne 11f
    add w10, w10, #1
    b 1b
11: cbz w10, 9f
    add x22, x22, x10
2:  mov x0, x22
    mov w1, #':'
    bl _strchr
    mov x23, x0
    mov x0, x22
    mov x1, x19
    mov w2, #0
    cbnz x23, 3f
    mov w2, #':'                        ; without a colon typed: the namespace or the path
    bl Lmatch
    cbnz w0, 5f
    mov x0, x19
    mov w1, #':'
    bl _strchr
    cbz x0, 9f
    add x1, x0, #1
    mov x0, x22
    mov w2, #0
3:  bl Lmatch
    cbz w0, 9f
5:  mov x0, x19
    ldrb w9, [x20]
    cbz w9, 6f
    mov x0, x20
    mov x1, x19
    bl Lcat
6:  ldrb w9, [x21]
    cbz w9, 7f
    mov x1, x21
    bl Lcat
7:  bl Lsuggest
9:  PO
; Lsug_reg(x0 registry, x1 prefix, x2 suffix): every id in it
Lsug_reg:
    PU
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, #0
1:  mov x0, x19
    mov w1, w22
    bl _reg_name
    cbz x0, 2f
    mov x1, x20
    mov x2, x21
    bl Lsug_id
    add w22, w22, #1
    b 1b
2:  PO
; Lsug_tags(x0 registry, x1 prefix): every tag of it
Lsug_tags:
    ENTER 16
    mov x19, x0
    mov x20, x1
    adrp x1, Ltagregs@PAGE
    add x1, x1, Ltagregs@PAGEOFF
    bl Lname_of
    mov x21, x0
    mov w0, #SEC_TAGS
    mov x1, sp
    bl _pack_sec
    mov x22, x0
    ldr x23, [sp]
    lsr x23, x23, #4
    cmp x22, #0
    csel x23, xzr, x23, eq
    mov x0, x19
    bl _strlen
    mov x24, x0
1:  cbz x23, 9f
    ldp w9, w0, [x22]                   ; TG_REG, TG_NAME
    tbnz x21, #63, 2f
    cmp w9, w21
    b.ne 4f
    bl _pack_str
    b 3f
2:  cmp w9, #7                          ; the others are registry#name
    b.ne 4f
    bl _pack_str
    mov x25, x0
    mov x1, x19
    mov x2, x24
    bl _strncmp
    cbnz w0, 4f
    add x0, x25, x24
    ldrb w9, [x0], #1
    cmp w9, #'#'
    b.ne 4f
3:  mov x1, x20
    CSTR x2, ""
    bl Lsug_id
4:  add x22, x22, #TG_SIZE
    sub x23, x23, #1
    b 1b
9:  LEAVE
; Lsug_list(w0 list L_*, w1 1 = ids): names the game gives, through KC_LIST
Lsug_list:
    PU
    mov w19, w0
    mov w20, w1
    ldr x21, [x28, #CX_CB]
    cbz x21, 9f
    ldr x9, [x21, #KC_LIST]
    cbz x9, 9f
    mov w22, #0
1:  ldr x0, [x21, #KC_USER]
    mov w1, w19
    mov w2, w22
    ldr x9, [x21, #KC_LIST]
    blr x9
    cbz x0, 9f
    cbnz w20, 2f
    bl Lsug_match
    b 3f
2:  CSTR x1, ""
    mov x2, x1
    bl Lsug_id
3:  add w22, w22, #1
    b 1b                                ; Lsuggest keeps MAX_SUGG of them at most
9:  PO

; Lsug_node(x0 ND*, x1 where its text starts): what this child could be
Lsug_node:
    ENTER 240                           ; the places use it all
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl Lsg_at
    ldrb w9, [x19, #ND_KIND]
    cmp w9, #1
    b.ne 1f
    ldr x0, [x28, #CX_REM]
    ldr x1, [x19]
    bl Lstarts
    cbz w0, Lsn_9
    ldr x0, [x19]
    bl Lsuggest
    b Lsn_9
1:  ldrb w9, [x19, #ND_ARG]
    adrp x10, Lsn_tab@PAGE
    add x10, x10, Lsn_tab@PAGEOFF
    ldr x9, [x10, x9, lsl #3]
    br x9
.section __DATA,__const
.p2align 3
Lsn_tab:
    .quad 0, Lsn_9, Lsn_9, Lsn_9, Lsn_bool, Lsn_word, Lsn_word, Lsn_state, Lsn_state, Lsn_pos
    .quad Lsn_pos, Lsn_pos, Lsn_9, Lsn_state, Lsn_state, Lsn_state, Lsn_state, Lsn_id, Lsn_res, Lsn_rest
    .quad Lsn_gmode, Lsn_time, Lsn_9, Lsn_9, Lsn_9, Lsn_anchor, Lsn_9, Lsn_enum, Lsn_slot, Lsn_slots
    .quad Lsn_particle, Lsn_op, Lsn_9, Lsn_9, Lsn_res, Lsn_ssrc, Lsn_9, Lsn_word, Lsn_word
Lbool_names:
    PS "true"
    PS "false"
    .quad 0
.text
Lsn_bool:
    adrp x0, Lbool_names@PAGE
    add x0, x0, Lbool_names@PAGEOFF
    b 1f
Lsn_gmode:
    adrp x0, Lgm_names@PAGE
    add x0, x0, Lgm_names@PAGEOFF
    b 1f
Lsn_anchor:
    adrp x0, Lanchor_names@PAGE
    add x0, x0, Lanchor_names@PAGEOFF
    b 1f
Lsn_op:
    adrp x0, Lop_names@PAGE
    add x0, x0, Lop_names@PAGEOFF
    b 1f
Lsn_enum:
    ldr x0, [x19, #ND_LO]
1:  bl Lsug_names
    b Lsn_9
Lsn_word:                               ; ND_LO: the list its names come from
    ldr w0, [x19, #ND_LO]
    cbz w0, Lsn_9
    mov w1, #0
    bl Lsug_list
    b Lsn_9
Lsn_id:                                 ; ND_LO: a list, or a registry's name
    ldr x0, [x19, #ND_LO]
    cbz x0, Lsn_9
    cmp x0, #L_N
    b.hs Lsn_res
    mov w1, #1
    bl Lsug_list
    b Lsn_9
Lsn_particle:
    CSTR x0, "minecraft:particle_type"
    b Lsn_reg
Lsn_rest:
    ldr x0, [x19, #ND_LO]
    CSTR x1, "#"
    bl Lsug_tags
Lsn_res:
    ldr x0, [x19, #ND_LO]
    ADR x9, Lr_pred
    cmp x0, x9
    b.ne Lsn_reg
    mov w0, #L_PREDICATES
    mov w1, #1
    bl Lsug_list
    b Lsn_9
Lsn_reg:
    ldrh w9, [x19, #ND_FLAGS]
    tbnz w9, #3, Lsn_summon
    CSTR x1, ""
    mov x2, x1
    bl Lsug_reg
    b Lsn_9
Lsn_summon:                             ; entity types that can be summoned
    mov w0, #SEC_ENTTYPES
    mov x1, sp
    bl _pack_sec
    mov x21, x0
    ldr x22, [sp]
    cbz x0, Lsn_9
2:  subs x22, x22, #ET_SIZE
    b.lt Lsn_9
    ldrb w9, [x21, #ET_FLAGS]
    tbz w9, #1, 3f
    ldr w0, [x21, #ET_NAME]
    bl _pack_str
    CSTR x1, ""
    mov x2, x1
    bl Lsug_id
3:  add x21, x21, #ET_SIZE
    b 2b
Lsn_time:
    SC x20
    mov w0, #2
    bl Lnumber
    tbnz w0, #31, Lsn_9
    GC x0
    bl Lsg_at
    CSTR x0, "d"
    bl Lsug_match
    CSTR x0, "s"
    bl Lsug_match
    CSTR x0, "t"
    bl Lsug_match
    b Lsn_9
Lsn_ssrc:
    mov w0, #1
    bl Lsug_slots
    CSTR x0, "minecraft:slot_source"
    b Lsn_reg
Lsn_slots:
    mov w0, #1
    b 1f
Lsn_slot:
    mov w0, #0
1:  bl Lsug_slots
Lsn_9:
    LEAVE

; Lsug_slots(w0 1 = ranges too)
Lsug_slots:
    PU 32
    mov w19, w0
    adrp x20, Lslot_tab@PAGE
    add x20, x20, Lslot_tab@PAGEOFF
1:  ldr x0, [x20]
    cbz x0, 5f
    ldr w21, [x20, #12]
    cbz w21, 4f
    CSTR x1, "."
    bl Lcat
    mov x23, x0
    mov w22, #0
2:  mov x0, sp
    mov w1, w22
    bl _rt_itoa
    strb wzr, [sp, x0]
    mov x0, x23
    mov x1, sp
    bl Lcat
    bl Lsug_match
    add w22, w22, #1
    cmp w22, w21
    b.lo 2b
    cbz w19, 41f
    mov x0, x23
    CSTR x1, "*"
    bl Lcat
4:  bl Lsug_match
41: add x20, x20, #16
    b 1b
5:  cbz w19, 6f
    CSTR x0, "weapon.*"
    bl Lsug_match
    CSTR x0, "armor.*"
    bl Lsug_match
6:  PO

; coordinates: SharedSuggestionProvider.suggestCoordinates. ~ or ^, or the place looked at (KC_LOOK),
; as far as the argument then parses
Lsn_pos:
    ldrb w21, [x19, #ND_ARG]
    ldrb w9, [x20]
    mov w22, #'^'
    cmp w9, #'^'
    b.eq 1f
    mov w22, #'~'
    ldr x10, [x28, #CX_CB]
    cbz x10, 1f
    ldr x11, [x10, #KC_LOOK]
    cbz x11, 1f
    ldr x0, [x10, #KC_USER]
    cmp w21, #T_BPOS
    cset w1, ne                         ; 0 the block, 1 the exact point
    mov x2, sp
    blr x11
    cbz w0, 1f
    mov w23, #0
11: ldr d0, [sp, x23, lsl #3]
    add x0, sp, #32
    add x0, x0, x23, lsl #6
    cmp w21, #T_BPOS
    b.eq 12f
    mov w1, #2
    fabs d1, d0
    MOV64 x9, 0x41c0000000000000        ; past any world: keep the text short
    fmov d2, x9
    fcmp d1, d2
    b.pl 2f
    bl _num_fixed
    b 13f
12: fcvtms x1, d0
    bl _rt_itoa
13: add x9, sp, #32
    add x9, x9, x23, lsl #6
    strb wzr, [x9, x0]
    add w23, w23, #1
    cmp w23, #3
    b.lo 11b
    b 3f
2:  mov w22, #'~'
1:  strh w22, [sp, #32]
    strh w22, [sp, #96]
    strh w22, [sp, #160]
3:  cmp w21, #T_VEC2                    ; two of them: x and z
    b.ne 30f
    ldp q0, q1, [sp, #160]
    ldp q2, q3, [sp, #192]
    stp q0, q1, [sp, #96]
    stp q2, q3, [sp, #128]
30: ; how many numbers stand there already
    mov w24, #0
    mov x25, x20
    ldrb w9, [x20]
    cbz w9, 5f
    ldr x25, [x28, #CX_END]
31: ldrb w9, [x25, #-1]                 ; spaces at the end do not count
    cmp w9, #' '
    b.ne 32f
    sub x25, x25, #1
    cmp x25, x20
    b.hi 31b
    b 9f
32: mov w24, #1
    mov x9, x20
4:  cmp x9, x25
    b.hs 5f
    ldrb w10, [x9], #1
    cmp w10, #' '
    b.ne 4b
    add w24, w24, #1
    b 4b
5:  cmp w21, #T_VEC2
    cset w9, ne
    add w9, w9, #2
    cmp w24, w9
    b.hs 9f
    ; the whole of it must parse
    mov x0, x20
    mov x1, x25
    bl Lsub
    mov x26, x0
    mov x27, #0
    mov w23, w24
    stp xzr, xzr, [sp, #0]
    str xzr, [sp, #16]
6:  mov x0, x26
    cbz w23, 61f
    CSTR x1, " "
    bl Lcat
61: add x1, sp, #32
    add x1, x1, x23, lsl #6
    bl Lcat
    mov x26, x0
    str x0, [sp, w23, uxtw #3]
    add w23, w23, #1
    cmp w21, #T_VEC2
    cset w9, ne
    add w9, w9, #2
    cmp w23, w9
    b.lo 6b
    GC x27
    mov x0, #AV_SIZE
    bl Lal
    mov x1, x0
    SC x26
    mov x0, x19
    adrp x9, Lp_tab@PAGE
    add x9, x9, Lp_tab@PAGEOFF
    ldr x9, [x9, w21, uxtw #3]
    blr x9
    SC x27
    tbnz w0, #31, 9f
    mov w23, w24
7:  ldr x0, [sp, w23, uxtw #3]
    bl Lsug_match
    add w23, w23, #1
    cmp w21, #T_VEC2
    cset w9, ne
    add w9, w9, #2
    cmp w23, w9
    b.lo 7b
9:  b Lsn_9

; selectors, blocks and items: read them again and see where they stop
Lsn_state:
    mov x0, #AV_SIZE
    bl Lal
    mov x21, x0
    str xzr, [x28, #CX_SG]
    str xzr, [x28, #CX_SGA]
    str xzr, [x28, #CX_SELL]
    SC x20
    mov x0, x19
    mov x1, x21
    ldrb w9, [x19, #ND_ARG]
    adrp x10, Lp_tab@PAGE
    add x10, x10, Lp_tab@PAGEOFF
    ldr x9, [x10, x9, lsl #3]
    blr x9
    ldr w22, [x28, #CX_SG]
    cbz w22, Lsn_9b
    ldr x0, [x28, #CX_SGP]
    bl Lsg_at
    ldr x9, [x28, #CX_REM]
    ldrb w23, [x9]                      ; 0 when nothing is typed there yet
    ldr x24, [x28, #CX_SELL]
    adrp x10, Lsg_tab@PAGE
    add x10, x10, Lsg_tab@PAGEOFF
    ldr x9, [x10, w22, uxtw #3]
    br x9
Lsn_9b:
    LEAVE
.section __DATA,__const
.p2align 3
Lsg_tab:
    .quad Lsn_9b, Lsg_namesel, Lsg_name, Lsg_selector, Lsg_open, Lsg_keyclose, Lsg_key, Lsg_next
    .quad Lsg_sort, Lsg_gmode, Lsg_type, Lsg_block, Lsg_blocktag, Lsg_tagonly, Lsg_bopen, Lsg_bnbt
    .quad Lsg_bpropend, Lsg_bprop, Lsg_beq, Lsg_bval, Lsg_bnext, Lsg_item, Lsg_iopen, Lsg_comp
    .quad Lsg_beq, Lsg_inext
Lsel_kinds:
    PS "@p"
    PS "@a"
    PS "@r"
    PS "@s"
    PS "@e"
    PS "@n"
    .quad 0
.text
Lsug_players:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #L_PLAYERS
    mov w1, #0
    bl Lsug_list
    ldrb w9, [x19, #ND_ARG]
    cmp w9, #T_ENT
    b.ne 1f
    ldrh w9, [x19, #ND_FLAGS]
    tbnz w9, #1, 1f
    mov w0, #L_LOOKED
    mov w1, #0
    bl Lsug_list
1:  ldp x29, x30, [sp], #16
    ret
Lsg_namesel:
    bl Lsug_players
    ldr w9, [x28, #CX_LEVEL]
    cmp w9, #2
    b.lo Lsn_9b
Lsg_kinds:
    adrp x25, Lsel_kinds@PAGE
    add x25, x25, Lsel_kinds@PAGEOFF
1:  ldr x0, [x25], #8
    cbz x0, Lsn_9b
    bl Lsuggest
    b 1b
Lsg_name:
    bl Lsug_players
    b Lsn_9b
Lsg_selector:
    ldr x0, [x28, #CX_SGP]
    sub x0, x0, #1
    bl Lsg_at
    b Lsg_kinds
Lsg_open:
    CSTR x0, "["
    b Lsg_one
Lsg_keyclose:
    CSTR x0, "]"
    bl Lsuggest
Lsg_key:
    mov w25, #0
1:  mov x0, x24
    mov w1, w25
    bl Lusable
    cbz w0, 2f
    adrp x9, Lopt_names@PAGE
    add x9, x9, Lopt_names@PAGEOFF
    ldr x26, [x9, w25, uxtw #3]
    ldr x0, [x28, #CX_REM]
    mov x1, x26
    bl Lstarts
    cbz w0, 2f
    mov x0, x26
    CSTR x1, "="
    bl Lcat
    bl Lsuggest
2:  add w25, w25, #1
    cmp w25, #O_N
    b.lo 1b
    b Lsn_9b
Lsg_next:
    CSTR x0, ","
    bl Lsuggest
    CSTR x0, "]"
Lsg_one:
    bl Lsuggest
    b Lsn_9b
Lsg_sort:
    adrp x0, Lsort_names@PAGE
    add x0, x0, Lsort_names@PAGEOFF
    bl Lsug_names
    b Lsn_9b
Lsg_gmode:
    ldrb w25, [x24, #SL_STATE + 1]
    ldr x26, [x28, #CX_REM]
    cmp w25, #0
    cset w22, eq                        ; a positive one fits
    cmp w25, #1
    cset w25, ne                        ; a negative one fits
    cbz w23, 2f
    cmp w23, #'!'
    b.ne 1f
    mov w22, #0
    add x26, x26, #1
    b 2f
1:  mov w25, #0
2:  adrp x27, Lgm_names@PAGE
    add x27, x27, Lgm_names@PAGEOFF
3:  ldr x23, [x27], #8
    cbz x23, Lsn_9b
    mov x0, x26
    mov x1, x23
    bl Lstarts
    cbz w0, 3b
    cbz w25, 4f
    CSTR x0, "!"
    mov x1, x23
    bl Lcat
    bl Lsuggest
4:  cbz w22, 3b
    mov x0, x23
    bl Lsuggest
    b 3b
Lsg_type:
    ldrb w25, [x24, #SL_STATE + 3]
    cmp w25, #1
    b.eq Lsn_9b
    CSTR x26, "minecraft:entity_type"
    CSTR x1, "!"
    CSTR x2, ""
    mov x0, x26
    bl Lsug_reg
    cbnz w25, 1f
    mov x0, x26
    CSTR x1, ""
    mov x2, x1
    bl Lsug_reg
1:  mov x0, x26
    CSTR x1, "#"
    bl Lsug_tags
    mov x0, x26
    CSTR x1, "!#"
    bl Lsug_tags
    b Lsn_9b
Lsg_blocktag:
    CSTR x0, "minecraft:block"
    CSTR x1, "#"
    bl Lsug_tags
Lsg_block:
    CSTR x0, "minecraft:block"
    b 1f
Lsg_tagonly:
    CSTR x0, "minecraft:block"
    CSTR x1, "#"
    bl Lsug_tags
    b Lsn_9b
Lsg_item:
    CSTR x0, "minecraft:item"
    ldr x9, [x28, #CX_SGA]
    cbz x9, 1f
    CSTR x1, "#"
    bl Lsug_tags
    CSTR x0, "*"
    ldrb w9, [x20]
    cbnz w9, 11f
    bl Lsuggest
11: CSTR x0, "minecraft:item"
1:  CSTR x1, ""
    mov x2, x1
    bl Lsug_reg
    b Lsn_9b
Lsg_iopen:
    cbnz w23, Lsn_9b
    CSTR x0, "["
    b Lsg_one
Lsg_inext:
    cbnz w23, Lsn_9b
    b Lsg_next
Lsg_comp:
    CSTR x0, "!"
    bl Lsuggest
    CSTR x0, "minecraft:data_component_type"
    CSTR x1, ""
    CSTR x2, "="
    bl Lsug_reg
    b Lsn_9b
Lsg_beq:
    cbnz w23, Lsn_9b
    CSTR x0, "="
    b Lsg_one

; blocks. x21 AV*: AV_Z the block's number or a tag, AV_I -1 for a tag
Lsg_bopen:
    cbnz w23, Lsn_9b
    mov w0, #0
    bl Lblk_any
    cbz w0, Lsg_bnbt
    CSTR x0, "["
    bl Lsuggest
Lsg_bnbt:
    cbnz w23, Lsn_9b
    mov w0, #1
    bl Lblk_any
    cbz w0, Lsn_9b
    CSTR x0, "{"
    b Lsg_one
; Lblk_any(w0 0 has properties, 1 has a block entity) -> w0 1 when the block, or one of the tag, does
Lblk_any:
    PU 16
    mov w22, w0
    mov w23, #0
1:  mov w0, w23
    bl Lblk_nth
    cbz x0, 9f
    ldrh w9, [x0, #BK_NPROPS]
    ldrh w10, [x0, #BK_BETYPE]
    cmp w22, #0
    csel w9, w9, w10, eq
    add w23, w23, #1
    cbz w9, 1b
    mov w0, #1
9:  PO
; Lblk_nth(w0 i) -> x0 BK* of the i-th block the argument x21 means, NULL past the last
Lblk_nth:
    PU 16
    mov w22, w0
    ldr x9, [x21, #AV_I]
    tbnz x9, #63, 1f
    cbnz w22, 8f
    ldr w0, [x21, #AV_Z]
    b 2f
1:  mov w0, #SEC_TAGS
    mov x1, sp
    bl _pack_sec
    ldr w9, [x21, #AV_Z]
    add x0, x0, w9, uxtw #4
    ldp w23, w9, [x0, #TG_FIRST]
    cmp w22, w9
    b.hs 8f
    add w23, w23, w22
    mov w0, #SEC_TAGIDS
    mov x1, sp
    bl _pack_sec
    ldr w0, [x0, w23, uxtw #2]
2:  bl Lblk
    PO
8:  mov x0, #0
    PO
; Lgiven(x0 name) -> w0 1 when that property was already given
Lgiven:
    PU
    mov x22, x0
    ldr x23, [x21, #AV_X]
1:  cbz x23, 2f
    ldr x0, [x23, #KV_KEY]
    mov x1, x22
    bl _strcmp
    cbz w0, 3f
    ldr x23, [x23]
    b 1b
2:  mov w0, #0
    PO
3:  mov w0, #1
    PO
; the properties of each block: x25 the i-th block, x26 PR*, w27 how many are left
.macro EACHPROP done
    mov w25, #0
1:  mov w0, w25
    bl Lblk_nth
    cbz x0, \done
    add w25, w25, #1
    ldrh w27, [x0, #BK_NPROPS]
    ldr w26, [x0, #BK_PROP0]
    mov w0, #SEC_PROPS
    mov x1, sp
    bl _pack_sec
    add x26, x0, x26, lsl #4
2:  cbz w27, 1b
    sub w27, w27, #1
    ldr w0, [x26, #PR_NAME]
    add x26, x26, #PR_SIZE
    bl _pack_str
    mov x24, x0
.endm
Lsg_bpropend:
    cbnz w23, Lsg_bprop
    CSTR x0, "]"
    bl Lsuggest
Lsg_bprop:
    EACHPROP Lsn_9b
    bl Lgiven
    cbnz w0, 2b
    ldr x0, [x28, #CX_REM]
    mov x1, x24
    bl Lstarts
    cbz w0, 2b
    mov x0, x24
    CSTR x1, "="
    bl Lcat
    bl Lsuggest
    b 2b
Lsg_bval:
    EACHPROP 5f
    ldr x1, [x28, #CX_SGB]
    bl _strcmp
    cbnz w0, 2b
    mov w22, #0
3:  sub x9, x26, #PR_SIZE
    ldrh w10, [x9, #PR_NVALS]
    cmp w22, w10
    b.hs 2b
    mov x0, x9
    mov w1, w22
    add w22, w22, #1
    bl Lpval
    mov x24, x0                         ; all of them, whatever was typed so far (add_values in block.rs)
    ldrb w9, [x24]
    sub w9, w9, #'0'
    cmp w9, #10
    b.lo 4f
    bl Lsuggest
    b 3b
4:  bl Lsuggest_int
    b 3b
5:  ; for a tag the list may go on or end here
    ldr x9, [x21, #AV_I]
    tbz x9, #63, Lsn_9b
    EACHPROP 7f
    ldr x1, [x28, #CX_SGB]
    bl _strcmp
    cbz w0, 2b
    mov x0, x24
    bl Lgiven
    cbnz w0, 2b
    CSTR x0, ","
    bl Lsuggest
7:  CSTR x0, "]"
    b Lsg_one
Lsg_bnext:
    cbnz w23, Lsn_9b
    CSTR x0, "]"
    bl Lsuggest
    EACHPROP Lsn_9b
    bl Lgiven
    cbnz w0, 2b
    CSTR x0, ","
    b Lsg_one

; Lsu_cmp(x0 SU*, x1 SU*) -> w0 order: numbers by value, the rest without regard to capitals
Lsu_cmp:
    ldr w2, [x0, #SU_ISINT]
    ldr w3, [x1, #SU_ISINT]
    ldr x4, [x0]
    ldr x5, [x1]
    cbz w2, 1f
    cbz w3, 3f
    ldr x4, [x0, #SU_INT]
    ldr x5, [x1, #SU_INT]
    cmp x4, x5
    cset w0, gt
    csinv w0, w0, wzr, ge
    ret
1:  ldrb w2, [x4], #1
    ldrb w3, [x5], #1
    sub w6, w2, #'A'
    cmp w6, #26
    b.hs 11f
    add w2, w2, #32
11: sub w6, w3, #'A'
    cmp w6, #26
    b.hs 12f
    add w3, w3, #32
12: subs w0, w2, w3
    b.ne 2f
    cbnz w2, 1b
2:  ret
3:  mov x0, x4
    mov x1, x5
    b _strcmp

; _cmd_suggest(x0 CX*, x1 text up to the caret, w2 permission level, x3 KC* or NULL) -> x0 how many. A
; slash in front is allowed. _cmd_sugg(x0 CX*, w1 i) -> cstr, _cmd_sugg_start(x0 CX*) -> x0 the byte in
; the text from which on it is replaced
FN _cmd_suggest
    ENTER 16
    mov x28, x0
    str w2, [x28, #CX_LEVEL]
    str x3, [x28, #CX_CB]
    str x29, [x28, #CX_JFP]
    str xzr, [x28, #CX_SUGN]
    mov x0, x1
    bl Lload
    ldr x9, [x28, #CX_STR]
    str x9, [x28, #CX_SUGS]
    tbnz w0, #31, Lcs_0
    MOV32 w0, MAX_SUGG * SU_SIZE
    bl Lal
    str x0, [x28, #CX_SUGV]
    GC x9
    ldrb w10, [x9]
    cmp w10, #'/'
    cinc x9, x9, eq
    SC x9
    bl Lparse_all
    ; the node whose children come here, and where their text starts
    ldr x9, [x0, #PQ_LAST]
    ldr w21, [x0, #PQ_CROOT]
    ldr x20, [x0, #PQ_CSTART]
    str x9, [x28, #CX_PATH]             ; a list may ask for the arguments before it (_cmd_arg)
    cbz x9, 2f
    ldr x10, [x28, #CX_END]
    ldr x11, [x9, #AV_E]
    cmp x11, x10
    b.eq 1f
    ; the last node is done. A context without nodes yet starts from its root
    ldr x12, [x9, #AV_S]
    cmp x12, x20
    b.lo 2f
    ldr w21, [x9, #AV_NODE]
    add x20, x11, #1
    b 2f
1:  ldr x20, [x9, #AV_S]                ; still being typed: the children of the one before
    ldr w21, [x9, #AV_ROOT]
    ldr w12, [x9, #AV_CTX]
    cbnz w12, 2f
    ldr x9, [x9, #AV_PREV]
    ldr w21, [x9, #AV_NODE]
2:  ldr x10, [x28, #CX_END]
    cmp x20, x10
    csel x20, x20, x10, lo
    mov w0, w21
    bl Lnd
    ldrh w22, [x0, #ND_CHILD]
3:  cbz w22, 4f
    mov w0, w22
    bl Lnd
    mov x23, x0
    ldrh w22, [x23, #ND_NEXT]
    ldrb w9, [x23, #ND_PERM]
    ldr w10, [x28, #CX_LEVEL]
    cmp w9, w10
    b.hi 3b
    mov x0, x23
    mov x1, x20
    bl Lsug_node
    b 3b
4:  ; bring them to one start, sort them and drop doubles
    ldr x19, [x28, #CX_SUGV]
    ldr x21, [x28, #CX_SUGN]
    ldr x22, [x28, #CX_STR]
    cbz x21, Lcs_none
    ldr x20, [x19, #SU_START]
    mov x9, x21
    mov x10, x19
5:  ldr x11, [x10, #SU_START]
    cmp x11, x20
    csel x20, x11, x20, lo
    add x10, x10, #SU_SIZE
    subs x9, x9, #1
    b.ne 5b
    str x20, [x28, #CX_SUGS]
    mov x23, #0
6:  add x24, x19, x23, lsl #5
    ldr x1, [x24, #SU_START]
    cmp x1, x20
    b.eq 7f
    mov x0, x20
    bl Lsub
    ldr x1, [x24]
    bl Lcat
    str x0, [x24]
    str wzr, [x24, #SU_ISINT]
7:  add x23, x23, #1
    cmp x23, x21
    b.lo 6b
    mov x0, x19
    mov x1, x21
    mov x2, #SU_SIZE
    adrp x3, Lsu_cmp@PAGE
    add x3, x3, Lsu_cmp@PAGEOFF
    bl _mergesort
    mov x23, #1
    mov x24, #1                         ; kept
8:  cmp x23, x21
    b.hs 9f
    add x25, x19, x23, lsl #5
    add x26, x19, x24, lsl #5
    ldr x0, [x25]
    ldr x1, [x26, #-SU_SIZE]
    bl _strcmp
    cbz w0, 81f
    ldp q0, q1, [x25]
    stp q0, q1, [x26]
    add x24, x24, #1
81: add x23, x23, #1
    b 8b
9:  str x24, [x28, #CX_SUGN]
    mov x0, x24
    LEAVE
Lcs_none:
    str x22, [x28, #CX_SUGS]
Lcs_0:
    mov x0, #0
    LEAVE
FN _cmd_sugg
    ldr x9, [x0, #CX_SUGN]
    mov w1, w1
    cmp x1, x9
    b.hs 1f
    ldr x9, [x0, #CX_SUGV]
    lsl x1, x1, #5
    ldr x0, [x9, x1]
    ret
1:  mov x0, #0
    ret
FN _cmd_sugg_start
    ldr x9, [x0, #CX_SUGS]
    ldr x10, [x0, #CX_STR]
    sub x0, x9, x10
    ret

; ---------------------------------------------------------------- usage lines for /help
; _cmd_usage(x0 CX*, w1 node, w2 1 = it may be left out, x3 buf, x4 bytes, w5 level) -> x0 length, 0
; when it needs a higher level. smart_usage_of
FN _cmd_usage
    ENTER 16
    mov w19, w1
    mov w20, w2
    mov x21, x3
    add x22, x3, x4
    sub x22, x22, #1
    mov w23, w5
    mov x24, x3
    mov w25, #0                         ; one more and stop
    mov w0, w1
    bl Lnd
    ldrb w9, [x0, #ND_PERM]
    cmp w9, w23
    b.hi 8f
1:  mov w0, w19
    bl Lnd
    mov x26, x0
    cbz w20, 11f
    mov w9, #'['
    bl Lpc
11: mov x0, x26
    bl Lput_usage
    cbz w20, 12f
    mov w9, #']'
    bl Lpc
12: ldrh w20, [x26, #ND_CMD]            ; what follows may be left out
    cbnz w25, 8f
    ldrh w0, [x26, #ND_REDIR]
    mov w9, #0xffff
    cmp w0, w9
    b.ne 5f
    ; children this level may use
    mov w27, #0
    mov w19, #0
    str wzr, [sp]                       ; 1 = they differ
    ldrh w9, [x26, #ND_CHILD]
2:  cbz w9, 3f
    mov w0, w9
    mov w11, w9
    bl Lnd
    ldrh w9, [x0, #ND_NEXT]
    ldrb w10, [x0, #ND_PERM]
    cmp w10, w23
    b.hi 2b
    add w27, w27, #1
    cbnz w19, 21f
    mov w19, w11
    b 2b
21: mov w10, #1                         ; no two children of one node read the same
    str w10, [sp]
    b 2b
3:  cbz w27, 8f
    mov w9, #' '
    bl Lpc
    cmp w27, #1
    b.ne 4f
    cmp w20, #0
    cset w20, ne
    mov w25, w20
    b 1b
4:  mov w9, #'('
    mov w10, #'['
    cmp w20, #0
    csel w9, w9, w10, eq
    bl Lpc
    mov w27, #0
41: mov w0, w19
    bl Lnd
    ldrh w19, [x0, #ND_NEXT]
    ldrb w10, [x0, #ND_PERM]
    cmp w10, w23
    b.hi 43f
    mov x26, x0
    cbz w27, 42f
    mov w9, #'|'
    bl Lpc
42: mov w27, #1
    mov x0, x26
    bl Lput_usage
43: cbnz w19, 41b
    mov w9, #')'
    mov w10, #']'
    cmp w20, #0
    csel w9, w9, w10, eq
    bl Lpc
    b 8f
5:  CSTR x1, " ..."
    cbz w0, 6f
    bl Lnd
    mov x26, x0
    CSTR x0, " -> "
    mov x1, x24
    mov x2, x22
    bl Lput
    mov x24, x0
    ldr x1, [x26]
6:  mov x0, x1
    mov x1, x24
    mov x2, x22
    bl Lput
    mov x24, x0
8:  strb wzr, [x24]
    sub x0, x24, x21
    LEAVE
; one character w9 of the line at x24
Lpc:
    cmp x24, x22
    b.hs 1f
    strb w9, [x24], #1
1:  ret
; name or <name> of ND* x0
Lput_usage:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldrb w10, [x0, #ND_KIND]
    cmp w10, #2
    b.ne 1f
    mov w9, #'<'
    bl Lpc
1:  ldr x0, [sp, #16]
    ldr x0, [x0]
    mov x1, x24
    mov x2, x22
    bl Lput
    mov x24, x0
    ldr x0, [sp, #16]
    ldrb w10, [x0, #ND_KIND]
    cmp w10, #2
    b.ne 2f
    mov w9, #'>'
    bl Lpc
2:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- the commands (vanilla.rs, tree_*.rs)
.set IMIN, -0x80000000
.set D1, 0x3ff0000000000000
.set D2, 0x4000000000000000
.set D1000, 0x408f400000000000
.set D1EM5, 0x3ee4f8b588e368f1

.section __TEXT,__cstring,cstring_literals
; the names vanilla's report has for block positions that are targetPos and sourcePos in Horizon's tree: ND_LO of a T_BPOS
; (horizon-client/src/lan/command_order.rs)
Lan_target:  .asciz "target"
Lan_source:  .asciz "source"
Lr_effect:   .asciz "minecraft:mob_effect"
Lr_ench:     .asciz "minecraft:enchantment"
Lr_ent:      .asciz "minecraft:entity_type"
Lr_clock:    .asciz "minecraft:world_clock"
Lr_line:     .asciz "minecraft:timeline"
Lr_struct:   .asciz "minecraft:worldgen/structure"
Lr_feature:  .asciz "minecraft:worldgen/feature"
Lr_pool:     .asciz "minecraft:worldgen/template_pool"
Lr_biome:    .asciz "minecraft:worldgen/biome"
Lr_poi:      .asciz "minecraft:point_of_interest_type"
Lr_damage:   .asciz "minecraft:damage_type"
Lr_attr:     .asciz "minecraft:attribute"
Lr_sound:    .asciz "minecraft:sound_event"
Lr_loot:     .asciz "minecraft:loot_table"
Lr_mod:      .asciz "minecraft:item_modifier"
Lr_pred:     .asciz "minecraft:predicate"
Lr_dialog:   .asciz "minecraft:dialog"
Le_slot:     .asciz "argument.scoreboardDisplaySlot.invalid"
Le_color:    .asciz "argument.color.invalid"
.section __DATA,__const
.p2align 3
Lheights:                    ; HeightmapTypeArgument: those kept after generation
    PS "world_surface"
    PS "ocean_floor"
    PS "motion_blocking"
    PS "motion_blocking_no_leaves"
    .quad 0
Lturns:                      ; TemplateRotationArgument and TemplateMirrorArgument, by TS_ROT and TS_MIRROR of strblock.s
    PS "none"
    PS "clockwise_90"
    PS "180"
    PS "counterclockwise_90"
    .quad 0
Lmirrors:
    PS "none"
    PS "left_right"
    PS "front_back"
    .quad 0
Lslots:                      ; ScoreboardSlotArgument, by DS_*
    PS "list"
    PS "sidebar"
    PS "below_name"
.irp c, black, dark_blue, dark_green, dark_aqua, dark_red, dark_purple, gold, gray, dark_gray, blue, green, aqua, red, light_purple, yellow, white
    PS "sidebar.team.\c"
.endr
    .quad 0
Lcolors:                     ; TeamColorArgument, in the order of the codes
.irp c, black, dark_blue, dark_green, dark_aqua, dark_red, dark_purple, gold, gray, dark_gray, blue, green, aqua, red, light_purple, yellow, white
    PS "\c"
.endr
    .quad 0

; One node. The table is in preorder with a depth; Llink makes the links
.macro NODE kind, d, name, arg=0, cmd=0, perm=0, flags=0, lo=0, hi=0, red
    .section __TEXT,__cstring,cstring_literals
Lnn\@:  .asciz "\name"
.ifnb \red
Lnr\@:  .asciz "\red"
.endif
    .section __DATA,__data
    .quad Lnn\@
    .byte \kind, \d, \arg, \perm
    .short \cmd, \flags
    .quad \lo, \hi
    .short 0, 0, 0xffff, 0
.ifnb \red
    .quad Lnr\@
.else
    .quad 0
.endif
.endm
; a command, a word, an argument
.macro R0 name, perm, cmd=0, red
    NODE 1, 1, "\name", 0, \cmd, \perm, 0, 0, 0, "\red"
.endm
.macro L d, name, cmd=0, red
    NODE 1, \d, "\name", 0, \cmd, 0, 0, 0, 0, "\red"
.endm
.macro A d, name, arg, cmd=0, flags=0, lo=0, hi=0, red
    NODE 2, \d, "\name", \arg, \cmd, 0, \flags, \lo, \hi, "\red"
.endm
; the same as conditions of execute: they run as a test and lead back to execute
.macro COND_L d, name
    L \d, "\name", C_EXECUTE, "execute"
.endm
.macro COND_A d, name, arg, flags=0, lo=0
    A \d, "\name", \arg, C_EXECUTE, \flags, \lo, 0, "execute"
.endm

.macro CLOCK_NODES d
    L \d, "set"
    A (\d+1), "time", T_TIME, C_TIME_SET, F_LO, 0
    A (\d+1), "timemarker", T_ID, C_TIME_MARK, 0, L_MARKERS
    L \d, "add"
    A (\d+1), "time", T_TIME, C_TIME_ADD, F_LO, IMIN
    L \d, "pause", C_TIME_PAUSE
    L \d, "resume", C_TIME_RESUME
    L \d, "rate"
    A (\d+1), "rate", T_FLOAT, C_TIME_RATE, F_LO|F_HI, D1EM5, D1000
    L \d, "query"
    L (\d+1), "time", C_TIME_QTIME
    A (\d+1), "timeline", T_RES, C_TIME_QLINE, 0, Lr_line
    L (\d+2), "repetition", C_TIME_QREP
.endm
.macro CLONE_MODES d
    L \d, "force", C_CLONE
    L \d, "move", C_CLONE
    L \d, "normal", C_CLONE
.endm
.macro CLONE_MASK d
    L \d, "replace", C_CLONE
    CLONE_MODES (\d+1)
    L \d, "masked", C_CLONE
    CLONE_MODES (\d+1)
    L \d, "filtered"
    A (\d+1), "filter", T_BPRED, C_CLONE
    CLONE_MODES (\d+2)
.endm
.macro CLONE_DEST d
    A \d, "destination", T_BPOS, C_CLONE
    CLONE_MASK (\d+1)
    L (\d+1), "strict", C_CLONE
    CLONE_MASK (\d+2)
.endm
.macro CLONE_BEGIN d
    A \d, "begin", T_BPOS
    A (\d+1), "end", T_BPOS
    CLONE_DEST (\d+2)
    L (\d+2), "to"
    A (\d+3), "targetDimension", T_ID, 0, 0, L_DIMS
    CLONE_DEST (\d+4)
.endm
.macro FILL_MODES d
    L \d, "outline", C_FILL
    L \d, "hollow", C_FILL
    L \d, "destroy", C_FILL
    L \d, "strict", C_FILL
.endm
.macro TOOLS d, cmd
    A \d, "tool", T_ITEM, \cmd
    L \d, "mainhand", \cmd
    L \d, "offhand", \cmd
.endm
.macro LOOT_SOURCES d
    L \d, "fish"
    A (\d+1), "loot_table", T_ROID, 0, 0, Lr_loot
    A (\d+2), "pos", T_BPOS, C_LOOT_FISH
    TOOLS (\d+3), C_LOOT_FISH
    L \d, "loot"
    A (\d+1), "loot_table", T_ROID, C_LOOT_LOOT, 0, Lr_loot
    L \d, "kill"
    A (\d+1), "target", T_ENT, C_LOOT_KILL, F_SINGLE
    L \d, "mine"
    A (\d+1), "pos", T_BPOS, C_LOOT_MINE
    TOOLS (\d+2), C_LOOT_MINE
.endm
.macro ITEM_FROM d
    L \d, "from"
    L (\d+1), "entity"
    A (\d+2), "source", T_ENT
    A (\d+3), "sourceSlots", T_SSRC, C_ITEM
    A (\d+4), "modifier", T_ROID, C_ITEM, 0, Lr_mod
    L (\d+1), "block"
    A (\d+2), "sourcePos", T_BPOS
    A (\d+3), "sourceSlots", T_SSRC, C_ITEM
    A (\d+4), "modifier", T_ROID, C_ITEM, 0, Lr_mod
    L \d, "with"
    A (\d+1), "item", T_ITEM, C_ITEM
    A (\d+2), "count", T_INT, C_ITEM, F_LO|F_HI, 1, 99
.endm
.macro ITEM_MODE name
    L 2, "\name"
    L 3, "entity"
    A 4, "target", T_ENT
    A 5, "slots", T_SSRC
    ITEM_FROM 6
    L 3, "block"
    A 4, "targetPos", T_BPOS, 0, 0, Lan_target
    A 5, "slots", T_SSRC
    ITEM_FROM 6
.endm
.macro STORE_TYPES d
.irp ty, int, float, short, long, double, byte
    L \d, "\ty"
    A (\d+1), "scale", T_DOUBLE, 0, 0, 0, 0, "execute"
.endr
.endm
; what /data works on, tree_data.rs providers; the nodes behind its argument have depth \d + 2
.macro DATA_AT d, role, cmd=0
    L \d, "storage"
    A (\d+1), "\role", T_ID, \cmd, 0, L_STORAGES
.endm
.macro DATA_ENT d, role, cmd=0
    L \d, "entity"
    A (\d+1), "\role", T_ENT, \cmd, F_SINGLE
.endm
.macro DATA_BLOCK d, role, cmd=0
    L \d, "block"
    A (\d+1), "\role\()Pos", T_BPOS, \cmd, 0, Lan_\role
.endm
.macro DATA_FROM d                      ; where "modify" takes its values from
.irp at, DATA_ENT, DATA_BLOCK, DATA_AT
.ifc \at,DATA_ENT
    L \d, "from"
.endif
    \at (\d+1), source, C_DATA_MODIFY
    A (\d+3), "sourcePath", T_PATH, C_DATA_MODIFY
.endr
.irp at, DATA_ENT, DATA_BLOCK, DATA_AT
.ifc \at,DATA_ENT
    L \d, "string"
.endif
    \at (\d+1), source, C_DATA_MODIFY
    A (\d+3), "sourcePath", T_PATH, C_DATA_MODIFY
    A (\d+4), "start", T_INT, C_DATA_MODIFY
    A (\d+5), "end", T_INT, C_DATA_MODIFY
.endr
    L \d, "value"
    A (\d+1), "value", T_TAG, C_DATA_MODIFY
.endm
.macro STORE name
    L 3, "\name"
    L 4, "score"
    A 5, "targets", T_HOLDER
    A 6, "objective", T_WORD, 0, 0, L_OBJECTIVES, 0, "execute"
    L 4, "bossbar"
    A 5, "id", T_ID, 0, 0, L_BOSSBARS
    L 6, "value", 0, "execute"
    L 6, "max", 0, "execute"
    L 4, "entity"
    A 5, "target", T_ENT, 0, F_SINGLE
    A 6, "path", T_PATH
    STORE_TYPES 7
    L 4, "block"
    A 5, "targetPos", T_BPOS, 0, 0, Lan_target
    A 6, "path", T_PATH
    STORE_TYPES 7
    L 4, "storage"
    A 5, "target", T_ID, 0, 0, L_STORAGES
    A 6, "path", T_PATH
    STORE_TYPES 7
.endm
.macro CONDITIONS name
    L 2, "\name"
    L 3, "block"
    A 4, "pos", T_BPOS
    COND_A 5, "block", T_BPRED
    L 3, "biome"
    A 4, "pos", T_BPOS
    COND_A 5, "biome", T_REST, 0, Lr_biome
    L 3, "loaded"
    COND_A 4, "pos", T_BPOS
    L 3, "dimension"
    COND_A 4, "dimension", T_ID, 0, L_DIMS
    L 3, "score"
    A 4, "target", T_HOLDER, 0, F_SINGLE
    A 5, "targetObjective", T_WORD, 0, 0, L_OBJECTIVES
.irp op, "=", "<", "<=", ">", ">="
    L 6, "\op"
    A 7, "source", T_HOLDER, 0, F_SINGLE
    COND_A 8, "sourceObjective", T_WORD, 0, L_OBJECTIVES
.endr
    L 6, "matches"
    COND_A 7, "range", T_IRANGE
    L 3, "blocks"
    A 4, "start", T_BPOS
    A 5, "end", T_BPOS
    A 6, "destination", T_BPOS
    COND_L 7, "all"
    COND_L 7, "masked"
    L 3, "entity"
    COND_A 4, "entities", T_ENT
    L 3, "predicate"
    COND_A 4, "predicate", T_ROID, 0, Lr_pred
    L 3, "function"
    A 4, "name", T_ID, 0, F_WILD, L_FUNCTIONS, 0, "execute"
    L 3, "stopwatch"
    A 4, "id", T_ID, 0, 0, L_STOPWATCHES
    COND_A 5, "range", T_FRANGE
    L 3, "data"
    L 4, "entity"
    A 5, "source", T_ENT, 0, F_SINGLE
    COND_A 6, "path", T_PATH
    L 4, "block"
    A 5, "sourcePos", T_BPOS
    COND_A 6, "path", T_PATH
    L 4, "storage"
    A 5, "source", T_ID, 0, 0, L_STORAGES
    COND_A 6, "path", T_PATH
    L 3, "items"
    L 4, "entity"
    A 5, "source", T_ENT
    A 6, "slots", T_SSRC
    COND_A 7, "item_predicate", T_IPRED
    L 4, "block"
    A 5, "sourcePos", T_BPOS
    A 6, "slots", T_SSRC
    COND_A 7, "item_predicate", T_IPRED
    L 3, "slots"
    L 4, "entity"
    A 5, "source", T_ENT
    COND_A 6, "slots", T_SSRC
    L 4, "block"
    A 5, "sourcePos", T_BPOS
    COND_A 6, "slots", T_SSRC
.endm
.macro SOUND name
    L 3, "\name", C_PLAYSOUND
    A 4, "targets", T_ENT, C_PLAYSOUND, F_PLAYERS
    A 5, "pos", T_VEC3, C_PLAYSOUND, F_CENTER
    A 6, "volume", T_FLOAT, C_PLAYSOUND, F_LO, 0
    A 7, "pitch", T_FLOAT, C_PLAYSOUND, F_LO|F_HI, 0, D2
    A 8, "minVolume", T_FLOAT, C_PLAYSOUND, F_LO|F_HI, 0, D1
.endm

.section __DATA,__data
.p2align 3
Lnodes_tab:
    NODE 0, 0, ""
R0 "attribute", 2
    A 2, "target", T_ENT, 0, F_SINGLE
    A 3, "attribute", T_RES, 0, 0, Lr_attr
    L 4, "get", C_ATTR_GET
    A 5, "scale", T_DOUBLE, C_ATTR_GET
    L 4, "base"
    L 5, "set"
    A 6, "value", T_DOUBLE, C_ATTR_BSET
    L 5, "get", C_ATTR_BGET
    A 6, "scale", T_DOUBLE, C_ATTR_BGET
    L 5, "reset", C_ATTR_BRESET
    L 4, "modifier"
    L 5, "add"
    A 6, "id", T_ID
    A 7, "value", T_DOUBLE
    L 8, "add_value", C_ATTR_MADD
    L 8, "add_multiplied_base", C_ATTR_MADD
    L 8, "add_multiplied_total", C_ATTR_MADD
    L 5, "remove"
    A 6, "id", T_ID, C_ATTR_MREM
    L 5, "value"
    L 6, "get"
    A 7, "id", T_ID, C_ATTR_MGET
    A 8, "scale", T_DOUBLE, C_ATTR_MGET
R0 "execute", 2
    L 2, "run", 0, "/"
    CONDITIONS "if"
    CONDITIONS "unless"
    L 2, "as"
    A 3, "targets", T_ENT, 0, 0, 0, 0, "execute"
    L 2, "at"
    A 3, "targets", T_ENT, 0, 0, 0, 0, "execute"
    L 2, "store"
    STORE "result"
    STORE "success"
    L 2, "positioned"
    A 3, "pos", T_VEC3, 0, F_CENTER, 0, 0, "execute"
    L 3, "as"
    A 4, "targets", T_ENT, 0, 0, 0, 0, "execute"
    L 3, "over"
    A 4, "heightmap", T_ENUM, 0, 0, Lheights, 0, "execute"
    L 2, "rotated"
    A 3, "rot", T_ROT, 0, 0, 0, 0, "execute"
    L 3, "as"
    A 4, "targets", T_ENT, 0, 0, 0, 0, "execute"
    L 2, "facing"
    L 3, "entity"
    A 4, "targets", T_ENT
    A 5, "anchor", T_ANCHOR, 0, 0, 0, 0, "execute"
    A 3, "pos", T_VEC3, 0, F_CENTER, 0, 0, "execute"
    L 2, "align"
    A 3, "axes", T_SWIZZLE, 0, 0, 0, 0, "execute"
    L 2, "anchored"
    A 3, "anchor", T_ANCHOR, 0, 0, 0, 0, "execute"
    L 2, "in"
    A 3, "dimension", T_ID, 0, 0, L_DIMS, 0, "execute"
    L 2, "summon"
    A 3, "entity", T_RES, 0, F_WILD, Lr_ent, 0, "execute"
    L 2, "on"
.irp rel, owner, leasher, target, attacker, vehicle, controller, origin, passengers
    L 3, "\rel", 0, "execute"
.endr
R0 "clear", 2, C_CLEAR
    A 2, "targets", T_ENT, C_CLEAR, F_PLAYERS
    A 3, "item", T_IPRED, C_CLEAR
    A 4, "maxCount", T_INT, C_CLEAR, F_LO, 0
R0 "clone", 2
    CLONE_BEGIN 2
    L 2, "from"
    A 3, "sourceDimension", T_ID, 0, 0, L_DIMS
    CLONE_BEGIN 4
R0 "damage", 2
    A 2, "target", T_ENT, 0, F_SINGLE
    A 3, "amount", T_FLOAT, C_DAMAGE, F_LO, 0
    A 4, "damageType", T_RES, C_DAMAGE, 0, Lr_damage
    L 5, "at"
    A 6, "location", T_VEC3, C_DAMAGE, F_CENTER
    L 5, "by"
    A 6, "entity", T_ENT, C_DAMAGE, F_SINGLE
    L 7, "from"
    A 8, "cause", T_ENT, C_DAMAGE, F_SINGLE
R0 "data", 2
    L 2, "merge"
.irp at, DATA_ENT, DATA_BLOCK, DATA_AT
    \at 3, target
    A 5, "nbt", T_NBT, C_DATA_MERGE
.endr
    L 2, "get"
.irp at, DATA_ENT, DATA_BLOCK, DATA_AT
    \at 3, target, C_DATA_GET
    A 5, "path", T_PATH, C_DATA_GET
    A 6, "scale", T_DOUBLE, C_DATA_GET
.endr
    L 2, "remove"
.irp at, DATA_ENT, DATA_BLOCK, DATA_AT
    \at 3, target
    A 5, "path", T_PATH, C_DATA_REMOVE
.endr
    L 2, "modify"
.irp at, DATA_ENT, DATA_BLOCK, DATA_AT
    \at 3, target
    A 5, "targetPath", T_PATH
    L 6, "insert"
    A 7, "index", T_INT
    DATA_FROM 8
.irp op, "prepend", "append", "set", "merge"
    L 6, "\op"
    DATA_FROM 7
.endr
.endr
R0 "datapack", 2
    L 2, "enable"
    A 3, "name", T_STR, C_PACK_ON, 0, L_PACKS_OFF
    L 4, "after"
    A 5, "existing", T_STR, C_PACK_ON, 0, L_PACKS_ON
    L 4, "before"
    A 5, "existing", T_STR, C_PACK_ON, 0, L_PACKS_ON
    L 4, "last", C_PACK_ON
    L 4, "first", C_PACK_ON
    L 2, "disable"
    A 3, "name", T_STR, C_PACK_OFF, 0, L_PACKS_ON
    L 2, "list", C_PACKS
    L 3, "available", C_PACKS
    L 3, "enabled", C_PACKS
R0 "defaultgamemode", 2
    A 2, "gamemode", T_GMODE, C_DEFMODE
R0 "dialog", 2
    L 2, "show"
    A 3, "targets", T_ENT, 0, F_PLAYERS
    A 4, "dialog", T_ROID, C_DLG_SHOW, 0, Lr_dialog
    L 2, "clear"
    A 3, "targets", T_ENT, C_DLG_CLEAR, F_PLAYERS
R0 "difficulty", 2, C_DIFFICULTY
    L 2, "peaceful", C_DIFFICULTY
    L 2, "easy", C_DIFFICULTY
    L 2, "normal", C_DIFFICULTY
    L 2, "hard", C_DIFFICULTY
R0 "effect", 2
    L 2, "clear", C_EFF_CLEAR
    A 3, "targets", T_ENT, C_EFF_CLEAR
    A 4, "effect", T_REST, C_EFF_CLEAR, 0, Lr_effect
    L 2, "give"
    A 3, "targets", T_ENT
    A 4, "effect", T_REST, C_EFF_GIVE, 0, Lr_effect
    A 5, "seconds", T_INT, C_EFF_GIVE, F_LO|F_HI, 1, 1000000
    A 6, "amplifier", T_INT, C_EFF_GIVE, F_LO|F_HI, 0, 255
    A 7, "hideParticles", T_BOOL, C_EFF_GIVE
    L 5, "infinite", C_EFF_GIVE
    A 6, "amplifier", T_INT, C_EFF_GIVE, F_LO|F_HI, 0, 255
    A 7, "hideParticles", T_BOOL, C_EFF_GIVE
R0 "me", 0
    A 2, "action", T_MSG, C_ME
R0 "enchant", 2
    A 2, "targets", T_ENT
    A 3, "enchantment", T_RES, C_ENCHANT, 0, Lr_ench
    A 4, "level", T_INT, C_ENCHANT, F_LO, 0
R0 "experience", 2
    L 2, "add"
    A 3, "target", T_ENT, 0, F_PLAYERS
    A 4, "amount", T_INT, C_XP
    L 5, "points", C_XP
    L 5, "levels", C_XP
    L 2, "set"
    A 3, "target", T_ENT, 0, F_PLAYERS
    A 4, "amount", T_INT, C_XP, F_LO, 0
    L 5, "points", C_XP
    L 5, "levels", C_XP
    L 2, "query"
    A 3, "target", T_ENT, 0, F_SINGLE|F_PLAYERS
    L 4, "points", C_XP
    L 4, "levels", C_XP
R0 "xp", 2, 0, "experience"
R0 "fill", 2
    A 2, "from", T_BPOS
    A 3, "to", T_BPOS
    A 4, "block", T_BLOCK, C_FILL
    FILL_MODES 5
    L 5, "replace", C_FILL
    A 6, "filter", T_BPRED, C_FILL
    FILL_MODES 7
    L 5, "keep", C_FILL
R0 "function", 2
    A 2, "name", T_ID, C_FUNCTION, F_WILD, L_FUNCTIONS
    A 3, "arguments", T_NBT, C_FUNCTION
    L 3, "with"
    L 4, "entity"
    A 5, "source", T_ENT, C_FUNCTION, F_SINGLE
    A 6, "path", T_PATH, C_FUNCTION
    L 4, "block"
    A 5, "sourcePos", T_BPOS, C_FUNCTION
    A 6, "path", T_PATH, C_FUNCTION
    L 4, "storage"
    A 5, "source", T_ID, C_FUNCTION, 0, L_STORAGES
    A 6, "path", T_PATH, C_FUNCTION
R0 "gamemode", 2
    A 2, "gamemode", T_GMODE, C_GAMEMODE
    A 3, "target", T_ENT, C_GAMEMODE, F_PLAYERS
R0 "gamerule", 2
R0 "give", 2
    A 2, "targets", T_ENT, 0, F_PLAYERS
    A 3, "item", T_ITEM, C_GIVE
    A 4, "count", T_INT, C_GIVE, F_LO, 1
R0 "help", 0, C_HELP
    A 2, "command", T_GREEDY, C_HELP
R0 "item", 2
    ITEM_MODE "replace"
    ITEM_MODE "fill"
    ITEM_MODE "override"
    L 2, "modify"
    L 3, "entity"
    A 4, "target", T_ENT
    A 5, "slot", T_SSRC
    A 6, "modifier", T_ROID, C_ITEM_MOD, 0, Lr_mod
    L 3, "block"
    A 4, "targetPos", T_BPOS
    A 5, "slot", T_SSRC
    A 6, "modifier", T_ROID, C_ITEM_MOD, 0, Lr_mod
R0 "kill", 2, C_KILL
    A 2, "targets", T_ENT, C_KILL
R0 "list", 0, C_LIST
    L 2, "uuids", C_LIST
R0 "locate", 2
    L 2, "structure"
    A 3, "structure", T_REST, C_LOC_STRUCT, 0, Lr_struct
    L 2, "biome"
    A 3, "biome", T_REST, C_LOC_BIOME, 0, Lr_biome
    L 2, "poi"
    A 3, "poi", T_REST, C_LOC_POI, 0, Lr_poi
R0 "loot", 2
    L 2, "replace"
    L 3, "entity"
    A 4, "entities", T_ENT
    A 5, "slot", T_SLOT
    LOOT_SOURCES 6
    A 6, "count", T_INT, 0, F_LO, 0
    LOOT_SOURCES 7
    L 3, "block"
    A 4, "targetPos", T_BPOS
    A 5, "slot", T_SLOT
    LOOT_SOURCES 6
    A 6, "count", T_INT, 0, F_LO, 0
    LOOT_SOURCES 7
    L 2, "insert"
    A 3, "targetPos", T_BPOS
    LOOT_SOURCES 4
    L 2, "give"
    A 3, "players", T_ENT, 0, F_PLAYERS
    LOOT_SOURCES 4
    L 2, "spawn"
    A 3, "targetPos", T_VEC3, 0, F_CENTER
    LOOT_SOURCES 4
R0 "msg", 0
    A 2, "targets", T_ENT, 0, F_PLAYERS
    A 3, "message", T_MSG, C_MSG
R0 "tell", 0, 0, "msg"
R0 "w", 0, 0, "msg"
R0 "particle", 2
    A 2, "name", T_PARTICLE, C_PARTICLE
    A 3, "pos", T_VEC3, C_PARTICLE, F_CENTER
    A 4, "delta", T_VEC3
    A 5, "speed", T_FLOAT, 0, F_LO, 0
    A 6, "count", T_INT, C_PARTICLE, F_LO, 0
    L 7, "force", C_PARTICLE
    A 8, "viewers", T_ENT, C_PARTICLE, F_PLAYERS
    L 7, "normal", C_PARTICLE
    A 8, "viewers", T_ENT, C_PARTICLE, F_PLAYERS
R0 "place", 2                 ; tree_world.rs
    L 2, "feature"
    A 3, "feature", T_ROID, C_PLACE_FEAT, 0, Lr_feature
    A 4, "pos", T_BPOS, C_PLACE_FEAT
    L 2, "jigsaw"
    A 3, "pool", T_RES, 0, 0, Lr_pool
    A 4, "target", T_ID
    A 5, "max_depth", T_INT, C_PLACE_JIG, F_LO|F_HI, 1, 20
    A 6, "position", T_BPOS, C_PLACE_JIG
    L 2, "structure"
    A 3, "structure", T_RES, C_PLACE_STRUCT, 0, Lr_struct
    A 4, "pos", T_BPOS, C_PLACE_STRUCT
    L 2, "template"
    A 3, "template", T_ID, C_PLACE_TMPL, 0, L_TEMPLATES
    A 4, "pos", T_BPOS, C_PLACE_TMPL
    A 5, "rotation", T_ENUM, C_PLACE_TMPL, 0, Lturns
    A 6, "mirror", T_ENUM, C_PLACE_TMPL, 0, Lmirrors
    A 7, "integrity", T_FLOAT, C_PLACE_TMPL, F_LO|F_HI, 0, D1
    A 8, "seed", T_INT, C_PLACE_TMPL
    L 9, "strict", C_PLACE_STRICT
R0 "playsound", 2
    A 2, "sound", T_ID, C_PLAYSOUND, 0, Lr_sound
.irp src, master, music, record, weather, block, hostile, neutral, player, ambient, voice, ui
    SOUND "\src"
.endr
R0 "advancement", 2
.irp w, grant, revoke
    L 2, "\w"
    A 3, "targets", T_ENT, 0, F_PLAYERS
    L 4, "only"
    A 5, "advancement", T_ID, C_ADVANCE, 0, L_ADVANCEMENTS
    A 6, "criterion", T_GREEDY, C_ADVANCE, 0, L_ADVCRIT
.irp m, from, until, through
    L 4, "\m"
    A 5, "advancement", T_ID, C_ADVANCE, 0, L_ADVANCEMENTS
.endr
    L 4, "everything", C_ADVANCE
.endr
.ifdef HARNESS                          ; Horizon has it in its developer tree alone (vanilla.rs, build_with(true)): here in test builds
R0 "raid", 3
    L 2, "start"
    A 3, "omenlvl", T_INT, C_RAID, F_LO, 0
    L 2, "stop", C_RAID
    L 2, "check", C_RAID
    L 2, "spawnleader", C_RAID
    L 2, "glow", C_RAID
    L 2, "sound"
    A 3, "type", T_GREEDY, C_RAID
    L 2, "setomen"
    A 3, "level", T_INT, C_RAID, F_LO, 0
.endif
R0 "reload", 2, C_RELOAD
R0 "return", 2
    A 2, "value", T_INT, C_RETURN
    L 2, "fail", C_RETFAIL
    L 2, "run", 0, "/"
R0 "schedule", 2
    L 2, "function"
    A 3, "function", T_ID, 0, F_WILD, L_FUNCTIONS
    A 4, "time", T_TIME, C_SCHEDULE, F_LO, 0
    L 5, "append", C_SCHEDULE
    L 5, "replace", C_SCHEDULE
    L 2, "clear"
    A 3, "function", T_ID, C_UNSCHEDULE, F_WILD, L_SCHEDULES
R0 "recipe", 2
.irp w, give, take
    L 2, "\w"
    A 3, "targets", T_ENT, 0, F_PLAYERS
    A 4, "recipe", T_ID, C_RECIPE, 0, L_RECIPES
    L 4, "*", C_RECIPE
.endr
R0 "say", 2
    A 2, "message", T_MSG, C_SAY
; tree_scoreboard.rs
.macro FORMATS d, cmd                   ; what sets a number format; the node before clears it
    L \d, "blank", \cmd
    L \d, "fixed"
    A (\d+1), "contents", T_TAG, \cmd
    L \d, "styled"
    A (\d+1), "style", T_NBT, \cmd
.endm
.macro HOLD d                           ; <targets> <objective>
    A \d, "targets", T_HOLDER
    A (\d+1), "objective", T_WORD, 0, 0, L_OBJECTIVES
.endm
R0 "scoreboard", 2
    L 2, "objectives"
    L 3, "list", C_OBJ_LIST
    L 3, "add"
    A 4, "objective", T_WORD
    A 5, "criteria", T_CRITERION, C_OBJ_ADD, 0, L_CRITERIA
    A 6, "displayName", T_TAG, C_OBJ_ADD
    L 3, "modify"
    A 4, "objective", T_WORD, 0, 0, L_OBJECTIVES
    L 5, "displayname"
    A 6, "displayName", T_TAG, C_OBJ_NAME
    L 5, "rendertype"
    L 6, "integer", C_OBJ_RENDER
    L 6, "hearts", C_OBJ_RENDER
    L 5, "displayautoupdate"
    A 6, "value", T_BOOL, C_OBJ_AUTO
    L 5, "numberformat", C_OBJ_FORMAT
    FORMATS 6, C_OBJ_FORMAT
    L 3, "remove"
    A 4, "objective", T_WORD, C_OBJ_REMOVE, 0, L_OBJECTIVES
    L 3, "setdisplay"
    A 4, "slot", T_ENUM, C_OBJ_SLOT, 0, Lslots, Le_slot
    A 5, "objective", T_WORD, C_OBJ_SLOT, 0, L_OBJECTIVES
    L 2, "players"
    L 3, "list", C_SC_LIST
    A 4, "target", T_HOLDER, C_SC_LIST, F_SINGLE
    L 3, "set"
    HOLD 4
    A 6, "score", T_INT, C_SC_SET
    L 3, "get"
    A 4, "target", T_HOLDER, 0, F_SINGLE
    A 5, "objective", T_WORD, C_SC_GET, 0, L_OBJECTIVES
    L 3, "add"
    HOLD 4
    A 6, "score", T_INT, C_SC_ADD, F_LO, 0
    L 3, "remove"
    HOLD 4
    A 6, "score", T_INT, C_SC_REMOVE, F_LO, 0
    L 3, "reset"
    A 4, "targets", T_HOLDER, C_SC_RESET
    A 5, "objective", T_WORD, C_SC_RESET, 0, L_OBJECTIVES
    L 3, "enable"
    A 4, "targets", T_HOLDER
    A 5, "objective", T_WORD, C_SC_ENABLE, 0, L_ENABLE
    L 3, "display"
    L 4, "name"
    A 5, "targets", T_HOLDER
    A 6, "objective", T_WORD, C_SC_NAME, 0, L_OBJECTIVES
    A 7, "name", T_TAG, C_SC_NAME
    L 4, "numberformat"
    A 5, "targets", T_HOLDER
    A 6, "objective", T_WORD, C_SC_FORMAT, 0, L_OBJECTIVES
    FORMATS 7, C_SC_FORMAT
    L 3, "operation"
    A 4, "targets", T_HOLDER
    A 5, "targetObjective", T_WORD, 0, 0, L_OBJECTIVES
    A 6, "operation", T_OP
    A 7, "source", T_HOLDER
    A 8, "sourceObjective", T_WORD, C_SC_OP, 0, L_OBJECTIVES
R0 "seed", 0, C_SEED
R0 "version", 0, C_VERSION
R0 "setblock", 2
    A 2, "pos", T_BPOS
    A 3, "block", T_BLOCK, C_SETBLOCK
    L 4, "destroy", C_SETBLOCK
    L 4, "keep", C_SETBLOCK
    L 4, "replace", C_SETBLOCK
    L 4, "strict", C_SETBLOCK
R0 "spawnpoint", 2, C_SPAWNPOINT
    A 2, "targets", T_ENT, C_SPAWNPOINT, F_PLAYERS
    A 3, "pos", T_BPOS, C_SPAWNPOINT
    A 4, "rotation", T_ROT, C_SPAWNPOINT
R0 "setworldspawn", 2, C_WORLDSPAWN
    A 2, "pos", T_BPOS, C_WORLDSPAWN
    A 3, "rotation", T_ROT, C_WORLDSPAWN
R0 "stopsound", 2
    A 2, "targets", T_ENT, C_STOPSOUND, F_PLAYERS
    L 3, "*"
    A 4, "sound", T_ID, C_STOPSOUND, 0, Lr_sound
.irp src, master, music, record, weather, block, hostile, neutral, player, ambient, voice, ui
    L 3, "\src", C_STOPSOUND
    A 4, "sound", T_ID, C_STOPSOUND, 0, Lr_sound
.endr
R0 "summon", 2
    A 2, "entity", T_RES, C_SUMMON, F_WILD, Lr_ent
    A 3, "pos", T_VEC3, C_SUMMON, F_CENTER
    A 4, "nbt", T_NBT, C_SUMMON
R0 "tag", 2
    A 2, "targets", T_ENT
    L 3, "add"
    A 4, "name", T_WORD, C_TAG_ADD
    L 3, "remove"
    A 4, "name", T_WORD, C_TAG_REMOVE
    L 3, "list", C_TAG_LIST
R0 "team", 2
    L 2, "list", C_TM_LIST
    A 3, "team", T_WORD, C_TM_LIST, 0, L_TEAMS
    L 2, "add"
    A 3, "team", T_WORD, C_TM_ADD
    A 4, "displayName", T_TAG, C_TM_ADD
    L 2, "remove"
    A 3, "team", T_WORD, C_TM_REMOVE, 0, L_TEAMS
    L 2, "empty"
    A 3, "team", T_WORD, C_TM_EMPTY, 0, L_TEAMS
    L 2, "join"
    A 3, "team", T_WORD, C_TM_JOIN, 0, L_TEAMS
    A 4, "members", T_HOLDER, C_TM_JOIN
    L 2, "leave"
    A 3, "members", T_HOLDER, C_TM_LEAVE
    L 2, "modify"
    A 3, "team", T_WORD, 0, 0, L_TEAMS
    L 4, "displayName"
    A 5, "displayName", T_TAG, C_TM_NAME
    L 4, "color"
    L 5, "reset", C_TM_COLOR
    A 5, "value", T_ENUM, C_TM_COLOR, 0, Lcolors, Le_color
    L 4, "friendlyFire"
    A 5, "allowed", T_BOOL, C_TM_FIRE
    L 4, "seeFriendlyInvisibles"
    A 5, "allowed", T_BOOL, C_TM_SEE
    L 4, "nametagVisibility"
.irp w, never, hideForOtherTeams, hideForOwnTeam, always
    L 5, "\w", C_TM_VIS
.endr
    L 4, "deathMessageVisibility"
.irp w, never, hideForOtherTeams, hideForOwnTeam, always
    L 5, "\w", C_TM_DVIS
.endr
    L 4, "collisionRule"
.irp w, never, pushOwnTeam, pushOtherTeams, always
    L 5, "\w", C_TM_COLL
.endr
    L 4, "prefix"
    A 5, "prefix", T_TAG, C_TM_PREFIX
    L 4, "suffix"
    A 5, "suffix", T_TAG, C_TM_SUFFIX
R0 "teammsg", 0
    A 2, "message", T_MSG, C_TEAMMSG
R0 "tm", 0, 0, "teammsg"
R0 "teleport", 2
    A 2, "location", T_VEC3, C_TP_LOC, F_CENTER
    A 2, "destination", T_ENT, C_TP_DEST, F_SINGLE
    A 2, "targets", T_ENT
    A 3, "location", T_VEC3, C_TPS_LOC, F_CENTER
    A 4, "rotation", T_ROT, C_TPS_LOC
    L 4, "facing"
    L 5, "entity"
    A 6, "facingEntity", T_ENT, C_TPS_LOC, F_SINGLE
    A 7, "facingAnchor", T_ANCHOR, C_TPS_LOC
    A 5, "facingLocation", T_VEC3, C_TPS_LOC, F_CENTER
    A 3, "destination", T_ENT, C_TPS_DEST, F_SINGLE
R0 "tp", 2, 0, "teleport"
R0 "tellraw", 2
    A 2, "targets", T_ENT, 0, F_PLAYERS
    A 3, "message", T_TAG, C_TELLRAW
R0 "time", 2
    CLOCK_NODES 2
    L 3, "gametime", C_TIME_QGAME       ; still under "query"
    L 2, "of"
    A 3, "clock", T_RES, 0, 0, Lr_clock
    CLOCK_NODES 4
R0 "title", 2
    A 2, "targets", T_ENT, 0, F_PLAYERS
    L 3, "clear", C_TITLE
    L 3, "reset", C_TITLE
    L 3, "title"
    A 4, "title", T_TAG, C_TITLE
    L 3, "subtitle"
    A 4, "title", T_TAG, C_TITLE
    L 3, "actionbar"
    A 4, "title", T_TAG, C_TITLE
    L 3, "times"
    A 4, "fadeIn", T_TIME, 0, F_LO, 0
    A 5, "stay", T_TIME, 0, F_LO, 0
    A 6, "fadeOut", T_TIME, C_TITLE, F_LO, 0
R0 "trigger", 0
    A 2, "objective", T_WORD, C_TRIGGER, 0, L_TRIGGERS
    L 3, "add"
    A 4, "value", T_INT, C_TRIGGER
    L 3, "set"
    A 4, "value", T_INT, C_TRIGGER
R0 "weather", 2
.irp kind, clear, rain, thunder
    L 2, "\kind", C_WEATHER
    A 3, "duration", T_TIME, C_WEATHER, F_LO, 1
.endr
R0 "worldborder", 2
.irp word, ADD, SET
.ifc \word, ADD
    L 2, "add"
.else
    L 2, "set"
.endif
    A 3, "distance", T_DOUBLE, C_WB_\word, F_LO|F_HI, 0xc18c9c3700000000, 0x418c9c3700000000
    A 4, "time", T_TIME, C_WB_\word, F_LO, 0
.endr
    L 2, "center"
    A 3, "pos", T_VEC2, C_WB_CENTER, F_CENTER
    L 2, "damage"
    L 3, "amount"
    A 4, "damagePerBlock", T_FLOAT, C_WB_AMOUNT, F_LO, 0
    L 3, "buffer"
    A 4, "distance", T_FLOAT, C_WB_BUFFER, F_LO, 0
    L 2, "get", C_WB_GET
    L 2, "warning"
    L 3, "distance"
    A 4, "distance", T_INT, C_WB_WDIST, F_LO, 0
    L 3, "time"
    A 4, "time", T_TIME, C_WB_WTIME, F_LO, 0
Lnodes_end:
; the game rules come behind: a word and its value, for the short and the full name
.set MAX_RULES, 80
    .space MAX_RULES * 4 * ND_SIZE
.section __TEXT,__cstring,cstring_literals
Lvalue: .asciz "value"
.data
.p2align 2
Lready: .long 0
Lnodes_n: .long 0
.text
; Llink: child, next and redirect of every node from the depths, then the rules under "gamerule"
Llink:
    ENTER 64
    adrp x19, Lnodes_tab@PAGE
    add x19, x19, Lnodes_tab@PAGEOFF
    adrp x20, Lnodes_end@PAGE
    add x20, x20, Lnodes_end@PAGEOFF
    sub x20, x20, x19
    mov x9, #ND_SIZE
    udiv x20, x20, x9                   ; how many
    mov w21, #1
    str wzr, [sp]                       ; u16[]: the last node of each depth
1:  mov w0, w21
    bl Lnd
    ldrb w9, [x0, #ND_DEPTH]
    mov x10, sp
    ldrh w11, [x10, w9, uxtw #1]        ; the one before at this depth, when it has the same parent
    cbz w11, 2f
    mov x12, x0
    mov w0, w11
    mov w13, w9
    bl Lnd
    strh w21, [x0, #ND_NEXT]
    mov x0, x12
    mov w9, w13
    b 3f
2:  sub w11, w9, #1
    mov x10, sp
    ldrh w11, [x10, w11, uxtw #1]
    mov x12, x0
    mov w13, w9
    mov w0, w11
    bl Lnd
    strh w21, [x0, #ND_CHILD]
    mov x0, x12
    mov w9, w13
3:  mov x10, sp
    add x10, x10, w9, uxtw #1
    strh w21, [x10], #2
    strh wzr, [x10]                     ; nothing deeper yet
    ; redirect
    ldr x22, [x0, #ND_RNAME]
    cbz x22, 6f
    mov x23, x0
    mov w24, #0
    ldrb w9, [x22]
    cmp w9, #'/'                        ; the root
    b.eq 5f
    mov w24, #1
4:  mov w0, w24
    bl Lnd
    ldrb w9, [x0, #ND_DEPTH]
    cmp w9, #1
    b.ne 41f
    ldr x0, [x0]
    mov x1, x22
    bl _strcmp
    cbz w0, 5f
41: add w24, w24, #1
    cmp w24, w20
    b.lo 4b
    CSTR x0, "command: unknown redirect"
    bl _rt_panic
5:  strh w24, [x23, #ND_REDIR]
6:  add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    ; the rules
    mov w22, #0
    adrp x9, Lnodes_tab@PAGE
    add x9, x9, Lnodes_tab@PAGEOFF
    mov w23, #1                         ; the node "gamerule"
7:  mov w0, w23
    bl Lnd
    mov x24, x0
    ldrb w9, [x0, #ND_DEPTH]
    cmp w9, #1
    b.ne 71f
    ldr x0, [x0]
    CSTR x1, "gamerule"
    bl _strcmp
    cbz w0, 8f
71: add w23, w23, #1
    b 7b
8:  add x24, x24, #ND_CHILD             ; where the next link goes
    bl _rule_count
    mov w25, w0
    cmp w25, #MAX_RULES
    b.ls 81f
    CSTR x0, "command: too many game rules"
    bl _rt_panic
81: cmp w22, w25, lsl #1
    b.hs 9f
    lsr w0, w22, #1
    bl _rule_info
    mov x26, x0
    ldr x27, [x0]
    tbz w22, #0, 82f
    mov x0, x27                         ; the full name, kept for good
    bl _strlen
    add x0, x0, #11
    bl _rt_alloc
    mov x23, x0
    CSTR x1, "minecraft:"
    bl _strcpy
    add x0, x23, #10
    mov x1, x27
    bl _strcpy
    mov x27, x23
82: mov w0, w21
    bl Lnd
    strh w21, [x24]
    add x24, x0, #ND_NEXT
    str x27, [x0]
    mov w9, #1
    strb w9, [x0, #ND_KIND]
    mov w9, #2
    strb w9, [x0, #ND_DEPTH]
    mov w9, #C_GAMERULE
    strh w9, [x0, #ND_CMD]
    mov w9, #0xffff
    strh w9, [x0, #ND_REDIR]
    add w10, w21, #1
    strh w10, [x0, #ND_CHILD]
    add x0, x0, #ND_SIZE
    strh w9, [x0, #ND_REDIR]
    adrp x9, Lvalue@PAGE
    add x9, x9, Lvalue@PAGEOFF
    str x9, [x0]
    mov w9, #2
    strb w9, [x0, #ND_KIND]
    mov w9, #3
    strb w9, [x0, #ND_DEPTH]
    mov w9, #C_GAMERULE
    strh w9, [x0, #ND_CMD]
    ldr w9, [x26, #RL_TYPE]
    cmp w9, #0
    mov w9, #T_BOOL
    mov w10, #T_INT
    csel w9, w9, w10, eq
    strb w9, [x0, #ND_ARG]
    mov w9, #F_LO | F_HI
    strh w9, [x0, #ND_FLAGS]
    ldpsw x9, x10, [x26, #RL_MIN]
    stp x9, x10, [x0, #ND_LO]
    add w21, w21, #2
    add w22, w22, #1
    b 81b
9:  adrp x9, Lnodes_n@PAGE
    str w21, [x9, Lnodes_n@PAGEOFF]
    LEAVE

; ---------------------------------------------------------------- the tree for others: gamecmd.s, _cmd_packet
; _cmd_node_rec(w0 i) -> x0 ND* or 0 behind the last; 0 is the root
FN _cmd_node_rec
    adrp x9, Lnodes_n@PAGE
    ldr w9, [x9, Lnodes_n@PAGEOFF]
    cmp w0, w9
    b.lo Lnd
    mov x0, #0
    ret
; What an argument is called on the network, without "minecraft:", and what goes with it: NP_*. After the argument types of
; horizon-command/src/network.rs, argument_type, and the trees of vanilla.rs and tree_*.rs there
.macro NT name, kind=0
    .section __TEXT,__cstring,cstring_literals
Lnt\@: .asciz "\name"
    .section __DATA,__const
    .quad Lnt\@, \kind
.endm
.section __DATA,__const
.p2align 3
Lnet_types:                             ; by T_*, from T_INT on
    NT integer, NP_INT
    NT float, NP_FLOAT
    NT double, NP_DOUBLE
    NT bool
    NT word
    NT greedy_string
    NT entity, NP_BYTE
    NT score_holder, NP_BYTE
    NT block_pos
    NT vec3, NP_BYTE
    NT vec2, NP_BYTE
    NT rotation
    NT block_state
    NT block_predicate
    NT item_stack
    NT item_predicate
    NT resource_location
    NT resource, NP_REG
    NT resource_or_tag, NP_REG
    NT gamemode
    NT time, NP_INT
    NT message
    NT nbt_compound_tag
    NT component
    NT entity_anchor
    NT swizzle
    NT word                             ; T_ENUM, by its names below
    NT item_slot
    NT item_slots
    NT particle
    NT operation
    NT int_range
    NT nbt_path
    NT resource_location                ; T_ROID, by its registry below
    NT slot_source, NP_KEYS
    NT float_range
    NT objective_criteria
    NT quoted_string
.set NET_TYPES, (. - Lnet_types) / 16
.if NET_TYPES != T_N - 1
.error "Lnet_types has to have every T_*"
.endif
; the ones that differ by what is in ND_LO: T_*, that, the type or 0, NP_*, its registry or 0, who completes it or 0
; (horizon-client/src/lan/command_suggestions.rs)
.macro NX t, lo, name, kind=0, reg=0, by=0
    .section __TEXT,__cstring,cstring_literals
Lnt\@: .asciz "\name"
    .section __DATA,__const
    .quad \t, \lo
.ifb \name
    .quad 0
.else
    .quad Lnt\@
.endif
    .quad \kind, \reg, \by
.endm
.section __TEXT,__cstring,cstring_literals
Ls_ask:    .asciz "ask_server"
Ls_sounds: .asciz "available_sounds"
Ls_summon: .asciz "summonable_entities"
Lr_adv:    .asciz "minecraft:advancement"
Lr_recipe: .asciz "minecraft:recipe"
.section __DATA,__const
.p2align 3
Lnet_more:
    NX T_ID, L_DIMS, dimension
    NX T_ID, L_FUNCTIONS, function, 0, 0, Ls_ask
    NX T_ID, L_SCHEDULES, , 0, 0, Ls_ask
    NX T_ID, L_STORAGES, , 0, 0, Ls_ask
    NX T_ID, L_BOSSBARS, , 0, 0, Ls_ask
    NX T_ID, L_STOPWATCHES, , 0, 0, Ls_ask
    NX T_ID, L_MARKERS, , 0, 0, Ls_ask
    NX T_ID, L_TEMPLATES, , 0, 0, Ls_ask
    NX T_ID, L_RECIPES, resource, NP_REG, Lr_recipe, Ls_ask
    NX T_ID, L_ADVANCEMENTS, resource, NP_REG, Lr_adv
    NX T_ID, Lr_sound, , 0, 0, Ls_sounds
    NX T_WORD, L_OBJECTIVES, objective
    NX T_WORD, L_ENABLE, objective, 0, 0, Ls_ask
    NX T_WORD, L_TRIGGERS, objective, 0, 0, Ls_ask
    NX T_WORD, L_TEAMS, team
    NX T_GREEDY, L_ADVCRIT, , 0, 0, Ls_ask
    NX T_STR, L_PACKS_ON, , 0, 0, Ls_ask
    NX T_STR, L_PACKS_OFF, , 0, 0, Ls_ask
    NX T_ENUM, Lheights, heightmap
    NX T_ENUM, Lturns, template_rotation
    NX T_ENUM, Lmirrors, template_mirror
    NX T_ENUM, Lslots, scoreboard_slot
    NX T_ENUM, Lcolors, team_color
    NX T_ROID, Lr_dialog, dialog
    NX T_ROID, Lr_feature, feature
    NX T_ROID, Lr_loot, loot_table, NP_KEYS
    NX T_ROID, Lr_mod, loot_modifier, NP_KEYS
    NX T_ROID, Lr_pred, loot_predicate, NP_KEYS
    NX T_RES, Lr_line, , 0, 0, Ls_ask
    NX T_RES, Lr_ent, , 0, 0, Ls_summon
    .quad 0
.text
; _cmd_node_net(ND* of an argument) -> x0 its type, w1 NP_*, x2 the registry of NP_REG or the byte of NP_BYTE, x3 the name of the
; suggestions it asks for or 0, x4 its name
FN _cmd_node_net
    ENTER
    mov x19, x0
    ldrb w20, [x19, #ND_ARG]
    adrp x9, Lnet_types@PAGE
    add x9, x9, Lnet_types@PAGEOFF
    add x9, x9, w20, uxtw #4
    ldp x21, x22, [x9, #-16]
    ldr x23, [x19, #ND_LO]
    mov x24, #0
    ldrh w25, [x19, #ND_FLAGS]
    ldrh w26, [x19, #ND_CMD]
    cmp w22, #NP_BYTE
    b.eq 5f
    adrp x9, Lnet_more@PAGE
    add x9, x9, Lnet_more@PAGEOFF
1:  ldp x10, x11, [x9], #48
    cbz x10, 2f
    cmp x10, x20
    ccmp x11, x23, #0, eq
    b.ne 1b
    ldp x10, x11, [x9, #-32]
    ldp x12, x24, [x9, #-16]
    cbz x10, 9f                         ; only who completes it
    mov x21, x10
    mov x22, x11
    mov x23, x12
    b 9f
; and those that differ by the command or the name
2:  adrp x10, Ls_ask@PAGE
    add x10, x10, Ls_ask@PAGEOFF
    cmp w20, #T_ID                      ; a modifier that is there
    b.ne 3f
    cmp w26, #C_ATTR_MREM
    b.eq 21f
    cmp w26, #C_ATTR_MGET
    b.ne 9f
21: mov x24, x10
    b 9f
3:  cmp w20, #T_WORD                    ; a tag that is there
    b.ne 4f
    cmp w26, #C_TAG_REMOVE
    csel x24, x10, x24, eq
    b 9f
4:  CSTR x10, "nbt_tag"
    cmp w20, #T_TAG
    b.ne 41f
    cmp w26, #C_DATA_MODIFY
    csel x21, x10, x21, eq
    b 9f
41: cmp w20, #T_NBT
    b.ne 9f
    ldr x0, [x19, #ND_NAME]
    CSTR x1, "style"
    bl _strcmp
    CSTR x10, "style"
    cmp w0, #0
    csel x21, x10, x21, eq
    b 9f
5:  and w23, w25, #F_SINGLE             ; one entity 1, players only 2
    ubfx w9, w25, #1, #1
    orr w23, w23, w9, lsl #1
    cmp w20, #T_ENT
    b.eq 9f
    ubfx w23, w25, #2, #1               ; whole numbers mean the centre
    cmp w20, #T_HOLDER
    b.ne 9f
    and w23, w25, #F_SINGLE             ; several
    eor w23, w23, #1
    adrp x24, Ls_ask@PAGE
    add x24, x24, Ls_ask@PAGEOFF
9:  mov x0, x21
    mov w1, w22
    mov x2, x23
    mov x3, x24
    ldr x4, [x19, #ND_NAME]
    cmp w20, #T_BPOS
    b.ne 91f
    ldr x9, [x19, #ND_LO]
    cmp x9, #0
    csel x4, x9, x4, ne
91: LEAVE
; ---------------------------------------------------------------- running commands
; How it works: _cmd_run parses, then Lchain goes through the contexts of the line. "execute" turns one
; source into a list of sources; everything else is a leaf, one function per C_* in Lx_tab. A leaf gets its
; arguments by name from CX_AVC and the source from CX_SRC. It ends with its result in x0, or leaves
; with an error through Lthrow, which goes back to the innermost Lpcall however deep the calls are.
; Texts and order of the checks follow horizon-client/src/game/administration/commands/ and
; horizon-gameplay/src/commands/.
.macro M key                            ; new message
    CSTR x0, "\key"
    bl Lmsg
.endm
.macro M2 n, base                       ; base.single when \n is 1, else base.multiple
    CSTR x1, "\base\().single"
    CSTR x2, "\base\().multiple"
    mov w0, \n
    bl Lmany
.endm
.macro MI r                             ; its next argument: an i32, i64, cstr, key, message, f32, f64
    sxtw x1, \r
    bl Marg_i
.endm
.macro MX r
    mov x1, \r
    bl Marg_i
.endm
.macro MS r
    mov x1, \r
    bl Marg_s
.endm
.macro MK r
    mov x1, \r
    mov w2, #A_KEY
    bl Marg
.endm
.macro MM r
    mov x1, \r
    mov w2, #A_MSG
    bl Marg
.endm
.macro MF r
    fmov w1, \r
    mov w2, #A_FLT
    bl Marg
.endm
.macro MD r
    fmov x1, \r
    mov w2, #A_DBL
    bl Marg
.endm
.macro ME r                             ; the name of an entity
    mov x0, \r
    bl Marg_e
.endm
.macro FAIL key                         ; stop with an error. Does not come back
    CSTR x0, "\key"
    bl Lfailk
.endm
.macro G name                           ; x0 = AV* of an argument or word of this command, or NULL
    CSTR x1, "\name"
    bl Lget
.endm
.macro GI r, name, def                  ; its integer, or \def
    G "\name"
    MOV64 \r, (\def)
    cbz x0, 77f
    ldr \r, [x0, #AV_I]
77:
.endm
.macro ENTS name, players=0             ; x0 {handle, distance}[], w1 how many, at least one
    G "\name"
    mov w1, #\players
    bl Lents
.endm
.macro OP k, h                          ; operation on \h with the QA at sp
    mov w0, #\k
    mov x1, \h
    mov x2, sp
    bl Lop
.endm
.macro QA0                              ; the QA at sp: zero, in the source's dimension
    mov x0, sp
    bl Lqa0
.endm
; rules the commands look at
.set R_BLOCKS, 0
.set R_FORKS, 1
.set R_SEQ, 2
.set R_FEED, 3
.section __DATA,__const
.p2align 3
Lrx_names:
    PS "max_block_modifications"
    PS "max_command_forks"
    PS "max_command_sequence_length"
    PS "send_command_feedback"
.data
.p2align 2
Lrx: .long 0, 0, 0, 0
.text
; Lrx_init(): their indices
Lrx_init:
    PU
    mov w19, #0
1:  ADR x9, Lrx_names
    ldr x0, [x9, w19, uxtw #3]
    bl _rule_find
    tbz w0, #31, 2f
    CSTR x0, "command: unknown game rule"
    bl _rt_panic
2:  ADR x9, Lrx
    str w0, [x9, w19, uxtw #2]
    add w19, w19, #1
    cmp w19, #4
    b.lo 1b
    PO
; Lrule(w0 R_*) -> w0 its value
Lrule:
    ADR x9, Lrx
    ldr w0, [x9, w0, uxtw #2]
    ldr x9, [x28, #CX_CB]
    ldr x9, [x9, #KC_RULES]
    cbz x9, 1f
    ldr w0, [x9, w0, uxtw #2]
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _rule_info
    ldr w0, [x0, #RL_DEF]
    ldp x29, x30, [sp], #16
    ret

; Lpcall(x0 function, x1-x3 its arguments) -> x0 its result and w1 1, or w1 0 when it stopped with the
; error in CX_ERR
Lpcall:
    ENTER 32
    ldr x9, [x28, #CX_LFP]
    str x9, [sp]
    str x29, [x28, #CX_LFP]
    str xzr, [x28, #CX_ERR]
    mov x9, x0
    mov x0, x1
    mov x1, x2
    mov x2, x3
    blr x9
    mov w1, #1
Lpcall_out:
    ldr x9, [sp]
    str x9, [x28, #CX_LFP]
    LEAVE
; For callbacks that must be left the way they came. _cmd_catch(CX*, x1 function, x2-x4 its arguments) -> x0 its result and w1 1, or w1 0
; when it stopped with an error. _cmd_rethrow(CX*): that error goes on from here
FN _cmd_catch
    ENTER
    mov x28, x0
    mov x0, x1
    mov x1, x2
    mov x2, x3
    mov x3, x4
    bl Lpcall
    LEAVE
FN _cmd_rethrow
    mov x28, x0
    b Lthrow
; Lfailk(x0 key), Lfailm() with the message being made, Lthrow() with the error already there
Lfailm:
    ldr x1, [x28, #CX_MSG]
    add x0, x28, #CX_ERR
    mov x2, #KM_SIZE
    bl _memcpy
    str xzr, [x28, #CX_ECUR]
    b Lthrow
Lfailk:
    bl Lerr
    str xzr, [x28, #CX_ECUR]
Lthrow:
    ldr x29, [x28, #CX_LFP]
    sub sp, x29, #32
    mov x0, #0
    mov w1, #0
    b Lpcall_out

; Lsay(x1 reader or 0, x2 KM*, w3 SAY_*)
Lsay:
    ldr x9, [x28, #CX_CB]
    ldr x0, [x9, #KC_USER]
    ldr x9, [x9, #KC_SAY]
    cbz x9, 1f
    br x9
1:  ret
; Lok(): the message being made is the command's feedback. Not when the rule or the source is against it
Lok:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #R_FEED
    bl Lrule
    cbz w0, 1f
    ldr x9, [x28, #CX_SRC]
    ldr w9, [x9, #CS_SILENT]
    cbnz w9, 1f
    mov x1, #0
    ldr x2, [x28, #CX_MSG]
    mov w3, #SAY_OK
    bl Lsay
1:  ldp x29, x30, [sp], #16
    ret
Lmany:
    cmp w0, #1
    csel x0, x1, x2, eq
    b Lmsg
; Lop(w0 K_*, x1 handle, x2 QA*) -> x0
Lop:
    ldr x9, [x28, #CX_CB]
    add x10, x9, #KC_OP
    ldr x10, [x10, w0, uxtw #3]
    cbz x10, Lnofn
    ldr x0, [x9, #KC_USER]
    br x10
Lnofn:                                  ; the game does not offer it
    FAIL "command.failed"
; Lqa0(x0 QA*)
Lqa0:
    mov w9, #QA_SIZE / 16
    mov x10, x0
1:  stp xzr, xzr, [x10], #16
    subs w9, w9, #1
    b.ne 1b
    ldr x9, [x28, #CX_SRC]
    ldr x9, [x9, #CS_DIM]
    str x9, [x0, #QA_D]
    ret
; Lhas(w0 K_*) -> w0 1 when the game offers it
Lhas:
    ldr x9, [x28, #CX_CB]
    add x10, x9, #KC_OP
    ldr x10, [x10, w0, uxtw #3]
    cmp x10, #0
    cset w0, ne
    ret
; Lget(x1 name) -> x0 AV* or NULL. The name of the command itself is no argument ("effect clear" has none)
Lget:
    PU
    ldr x0, [x28, #CX_AVC]
    bl _cmd_av
    mov x19, x0
    cbz x0, 1f
    ldr w0, [x19, #AV_NODE]
    bl Lnd
    ldrb w9, [x0, #ND_DEPTH]
    cmp w9, #1
    csel x19, x19, xzr, ne
1:  mov x0, x19
    PO
; Lword(w0 depth in the tree) -> x0 the name of the node of that depth in this command, or ""
Lwordat:
    PU
    mov w20, w0
    ldr x19, [x28, #CX_AVC]
1:  cbz x19, 3f
    ldr w0, [x19, #AV_NODE]
    bl Lnd
    ldrb w9, [x0, #ND_DEPTH]
    cmp w9, w20
    b.eq 2f
    ldr w9, [x19, #AV_CTX]
    ldr x19, [x19, #AV_PREV]
    cbz w9, 1b
    b 3f
2:  ldr x0, [x0]
    PO
3:  CSTR x0, ""
    PO

; ---- entities
; Lview(x0 handle, x1 KE*) -> w0 1, 0 when it is gone
Lview:
    mov x2, x1
    mov w9, #KE_SIZE / 16
1:  stp xzr, xzr, [x1], #16
    subs w9, w9, #1
    b.ne 1b
    cbz x0, 2f
    mov x1, x0
    ldr x9, [x28, #CX_CB]
    ldr x0, [x9, #KC_USER]
    ldr x9, [x9, #KC_VIEW]
    cbz x9, 2f
    br x9
2:  mov w0, #0
    ret
; Lent_i(w1 i) -> x0 the i-th entity or 0
Lent_i:
    ldr x9, [x28, #CX_CB]
    ldr x0, [x9, #KC_USER]
    ldr x9, [x9, #KC_ENTS]
    cbz x9, 1f
    br x9
1:  mov x0, #0
    ret
; Ldotted(x0 prefix, x1 id) -> x0 prefix + id with '.' for ':' and '/' (Util.makeDescriptionId)
Ldotted:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lcat
    mov x9, x0
1:  ldrb w10, [x9]
    cbz w10, 3f
    cmp w10, #':'
    b.eq 2f
    cmp w10, #'/'
    b.ne 21f
2:  mov w10, #'.'
    strb w10, [x9]
21: add x9, x9, #1
    b 1b
3:  ldp x29, x30, [sp], #16
    ret
; Ltype_key(w0 entity type) -> x0 its translation key
Ltype_key:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, w0
    ADR x0, Lr_ent
    bl _reg_name
    mov x1, x0
    CSTR x0, "entity."
    ldp x29, x30, [sp], #16
    b Ldotted
; Lname(x0 handle) -> x1 value, w2 type of a message argument: what the entity is called. Its own copy,
; so it stays good when the entity goes
Lname:
    PU KE_SIZE
    mov x1, sp
    bl Lview
    ldr x19, [sp, #KE_NAME]
    cbz x19, 1f
    mov x0, x19
    bl _strlen
    add x1, x19, x0
    mov x0, x19
    bl Lsub
    mov x1, x0
    mov w2, #A_STR
    PO
1:  ldr w0, [sp, #KE_TYPE]
    bl Ltype_key
    mov x1, x0
    mov w2, #A_KEY
    PO
Marg_e:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lname
    ldp x29, x30, [sp], #16
    b Marg
; Mwho(x0 {handle, _}[], w1 count): the name of the only one, or how many
Mwho:
    cmp w1, #1
    b.ne 1f
    ldr x0, [x0]
    b Marg_e
1:  sxtw x1, w1
    b Marg_i
; Lsrc(w0 1 a player, 0 any entity) -> x0 the entity that runs the command
Lsrc:
    PU KE_SIZE
    mov w19, w0
    ldr x9, [x28, #CX_SRC]
    ldr x20, [x9, #CS_ENT]
    cbz w19, 1f
    cbz x20, 2f
    mov x0, x20
    mov x1, sp
    bl Lview
    ldr w9, [sp, #KE_FLAGS]
    tbz w9, #0, 2f
1:  cbz x20, 3f
    mov x0, x20
    PO
2:  FAIL "permissions.requires.player"
3:  FAIL "permissions.requires.entity"

; Lwrapf(s0 degrees) -> s0 in [-180, 180) (Mth.wrapDegrees)
Lwrapf:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #360
    scvtf s1, w9
    bl _fmodf
    mov w9, #180
    scvtf s1, w9
    fadd s2, s1, s1
    fcmp s0, s1
    b.lt 1f
    fsub s0, s0, s2
1:  fneg s1, s1
    fcmp s0, s1
    b.pl 2f
    fadd s0, s0, s2
2:  ldp x29, x30, [sp], #16
    ret
; Lrotin(s0 angle, x0 bounds) -> w0 1 when it lies between them, going round (selector.rs, rotation_in)
Lrotin:
    PU 16
    mov x19, x0
    bl Lwrapf
    str s0, [sp]
    movi d0, #0
    ldr w9, [x19, #16]
    cbz w9, 1f
    ldr d0, [x19]
1:  fcvt s0, d0
    bl Lwrapf
    str s0, [sp, #4]
    mov w9, #359
    scvtf d0, w9
    ldr w9, [x19, #20]
    cbz w9, 2f
    ldr d0, [x19, #8]
2:  fcvt s0, d0
    bl Lwrapf
    ldp s1, s2, [sp]                    ; angle, lowest; s0 highest
    fcmp s1, s2
    cset w9, ge
    fcmp s1, s0
    cset w10, ls
    fcmp s2, s0
    and w11, w9, w10
    orr w12, w9, w10
    csel w0, w12, w11, gt
    PO

; Lwanted(x0 SL*, x1 handle, x2 KE*, x3 box lo xyz, hi xyz; d8-d10 the place it looks from)
;   -> w0 1 when the selector wants it, d0 distance squared
Lwanted:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    ldr w23, [x19, #SL_USED]
    ldr w25, [x21, #KE_FLAGS]
    ldr w9, [x19, #SL_KIND]
    cmp w9, #'e'
    b.eq 11f
    cmp w9, #'n'
    b.ne 1f
11: tbz w25, #1, Lma_no                 ; dead
1:  ldr w9, [x19, #SL_ENTS]
    cbnz w9, 2f
    tbz w25, #0, Lma_no
2:  MOV32 w9, (1 << O_DIST) | (7 << O_X) | (7 << O_DX)
    tst w23, w9
    b.eq 3f
    ldr w9, [x19, #SL_KIND]
    cmp w9, #'s'
    b.eq 3f
    ldr x9, [x28, #CX_SRC]
    ldr x0, [x9, #CS_DIM]
    ldr x1, [x21, #KE_DIM]
    cbz x1, Lma_no
    bl _strcmp
    cbnz w0, Lma_no
3:  ldp d0, d1, [x21, #KE_X]
    ldr d2, [x21, #KE_Z]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmul d2, d2, d2
    fadd d11, d0, d2
    tbz w23, #O_DIST, 5f
    ldp d0, d1, [x19, #SL_DIST]
    ldp w9, w10, [x19, #SL_DIST + 16]
    cbz w9, 4f
    fmul d0, d0, d0
    fcmp d11, d0
    b.mi Lma_no
4:  cbz w10, 5f
    fmul d1, d1, d1
    fcmp d11, d1
    b.gt Lma_no
5:  tbz w23, #O_LEVEL, 7f
    tbz w25, #0, Lma_no
    ldrsw x11, [x21, #KE_LEVEL]
    ldp x12, x13, [x19, #SL_LEVEL]
    ldp w9, w10, [x19, #SL_LEVEL + 16]
    cbz w9, 6f
    cmp x11, x12
    b.lt Lma_no
6:  cbz w10, 7f
    cmp x11, x13
    b.gt Lma_no
7:  tbz w23, #O_XROT, 8f
    ldr s0, [x21, #KE_PITCH]
    add x0, x19, #SL_XROT
    bl Lrotin
    cbz w0, Lma_no
8:  tbz w23, #O_YROT, 9f
    ldr s0, [x21, #KE_YAW]
    add x0, x19, #SL_YROT
    bl Lrotin
    cbz w0, Lma_no
9:  tst w23, #(7 << O_DX)
    b.eq 11f
    mov w9, #0
10: add x10, x22, w9, uxtw #3
    ldr d0, [x10]
    ldr d1, [x10, #24]
    add x11, x21, w9, uxtw #3
    ldr d2, [x11, #KE_BOX]
    ldr d3, [x11, #KE_BOX + 24]
    fcmp d2, d1
    b.pl Lma_no
    fcmp d3, d0
    b.le Lma_no
    add w9, w9, #1
    cmp w9, #3
    b.lo 10b
11: ldr x24, [x19, #SL_FILT]
12: cbz x24, Lma_yes
    ldr w9, [x24, #SF_KIND]
    cbz w9, Lma_name
    cmp w9, #O_GAMEMODE
    b.eq Lma_mode
    cmp w9, #O_TYPE
    b.eq Lma_type
    cmp w9, #(O_TYPE | 256)
    b.eq Lma_tag
    ldr x9, [x28, #CX_CB]
    ldr x0, [x9, #KC_USER]
    ldr x9, [x9, #KC_TEST]
    cbz x9, Lma_nofn
    mov x1, x20
    mov x2, x24
    blr x9
    cmp w0, #0
    b 13f
Lma_name:
    ldr x0, [x21, #KE_NAME]
    cbnz x0, 121f
    ldr w0, [x21, #KE_TYPE]             ; the name of its kind in the player's language
    bl Ltype_key_keep
    str x0, [sp]
    bl _lang_get
    cbnz x0, 121f
    ldr x0, [sp]
121:ldr x1, [x24, #SF_STR]
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    b 14f
Lma_mode:
    tbz w25, #0, Lma_no
    ldr w9, [x21, #KE_MODE]
    b 122f
Lma_type:
    ldr w9, [x21, #KE_TYPE]
122:ldr w10, [x24, #SF_ID]
    cmp w9, w10
    cset w0, eq
    b 14f
Lma_tag:
    ldr w0, [x24, #SF_ID]
    ldr w1, [x21, #KE_TYPE]
    bl _tag_has
    cmp w0, #0
13: cset w0, ne
14: ldr w9, [x24, #SF_NEG]
    ldr x24, [x24, #SF_NEXT]
    cmp w9, #0
    cset w9, ne
    cmp w0, w9
    b.ne 12b
Lma_no:
    mov w0, #0
    LEAVE
Lma_yes:
    fmov d0, d11
    mov w0, #1
    LEAVE
Lma_nofn:
    b Lnofn
; Ltype_key into a buffer of its own: the list of a selection must stay in one piece in the arena
.zerofill __DATA,__bss,Ltkbuf,128,3
Ltype_key_keep:
    PU
    mov w1, w0
    ADR x0, Lr_ent
    bl _reg_name
    mov x20, x0
    ADR x19, Ltkbuf
    CSTR x1, "entity."
    mov x0, x19
    mov x2, #128
    bl _strlcpy
    mov x0, x19
    mov x1, x20
    mov x2, #128
    bl _strlcat
    mov x9, x19
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    cmp w10, #':'
    b.ne 1b
    mov w10, #'.'
    sturb w10, [x9, #-1]
    b 1b
2:  mov x0, x19
    PO

; Lselect(x0 SL*) -> x0 {u64 handle, f64 distance squared}[], w1 how many. EntitySelector.findEntities
Lselect:
    ENTER KE_SIZE + 48
    mov x19, x0
    mov x20, #0
    mov w21, #0
    mov w22, #0
    ldr x23, [x28, #CX_SRC]
    ldp d8, d9, [x23, #CS_X]
    ldr d10, [x23, #CS_Z]
    ldr w24, [x19, #SL_USED]
    tbz w24, #O_X, 1f
    ldr d8, [x19, #SL_POS]
1:  tbz w24, #(O_X + 1), 2f
    ldr d9, [x19, #SL_POS + 8]
2:  tbz w24, #(O_X + 2), 3f
    ldr d10, [x19, #SL_POS + 16]
3:  movi d3, #0
    fmov d4, #1.0
    add x9, sp, #KE_SIZE
.irp i, 0, 1, 2
    ldr d0, [x19, #SL_DELTA + \i * 8]
    fminnm d1, d0, d3
    fmaxnm d2, d0, d3
.if \i == 0
    fadd d1, d1, d8
    fadd d2, d2, d8
.elseif \i == 1
    fadd d1, d1, d9
    fadd d2, d2, d9
.else
    fadd d1, d1, d10
    fadd d2, d2, d10
.endif
    fadd d2, d2, d4
    str d1, [x9, #\i * 8]
    str d2, [x9, #24 + \i * 8]
.endr
    ldr w26, [x19, #SL_KIND]
    cmp w26, #'s'
    b.ne 4f
    ldr x25, [x23, #CS_ENT]
    cbz x25, 9f
    b 5f
4:  mov w1, w22
    bl Lent_i
    cbz x0, 9f
    mov x25, x0
    add w22, w22, #1
5:  ldr x24, [x28, #CX_AP]              ; the view and the tests may take arena memory (a custom name)
    mov x0, x25
    mov x1, sp
    bl Lview
    cbz w0, 8f
    cbnz w26, 6f
    ldr w9, [x19, #SL_UUID]
    cbz w9, 51f
    ldp x9, x10, [x19, #SL_UHI]
    ldp x11, x12, [sp, #KE_UHI]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 8f
    b 7f
51: ldr w9, [sp, #KE_FLAGS]
    tbz w9, #0, 9f                      ; players come first
    ldr x0, [sp, #KE_NAME]
    cbz x0, 8f
    ldr x1, [x19, #SL_NAME]
    bl _strcasecmp
    cbnz w0, 8f
    b 7f
6:  ldr w9, [x19, #SL_ENTS]
    ldr w10, [sp, #KE_FLAGS]
    cbnz w9, 61f
    tbz w10, #0, 9f
61: mov x0, x19
    mov x1, x25
    mov x2, sp
    add x3, sp, #KE_SIZE
    bl Lwanted
    cbz w0, 8f
7:  fmov d11, d0
    str x24, [x28, #CX_AP]              ; given back, so that the list stays in one piece
    mov x0, #16
    bl Lal
    str x25, [x0]
    str d11, [x0, #8]
    cmp w21, #0
    csel x20, x0, x20, eq
    add w21, w21, #1
    ldr x24, [x28, #CX_AP]
    cbz w26, 9f
8:  str x24, [x28, #CX_AP]
    cmp w26, #'s'
    b.ne 4b
9:  cmp w21, #2
    b.lo 95f
    ldr w9, [x19, #SL_SORT]
    cbz w9, 95f
    cmp w9, #3
    b.eq 92f
    ADR x3, Lcmp_near
    ADR x10, Lcmp_far
    cmp w9, #1
    csel x3, x3, x10, eq
    mov x0, x20
    mov w1, w21
    mov x2, #16
    bl _mergesort                       ; equals stay in order
    b 95f
92: mov w22, w21                        ; Collections.shuffle
93: mov w0, w22
    bl _arc4random_uniform
    sub w22, w22, #1
    add x9, x20, w0, uxtw #4
    add x10, x20, w22, uxtw #4
    ldp x11, x12, [x9]
    ldp x13, x14, [x10]
    stp x13, x14, [x9]
    stp x11, x12, [x10]
    cmp w22, #1
    b.hi 93b
95: ldr w9, [x19, #SL_LIMIT]
    cbz w26, 96f
    cmp w21, w9
    csel w21, w21, w9, ls
96: mov x0, x20
    mov w1, w21
    LEAVE
Lcmp_near:
    ldr d0, [x0, #8]
    ldr d1, [x1, #8]
    fcmp d0, d1
    cset w0, gt
    csinv w0, w0, wzr, pl
    ret
Lcmp_far:
    ldr d1, [x0, #8]
    ldr d0, [x1, #8]
    fcmp d0, d1
    cset w0, gt
    csinv w0, w0, wzr, pl
    ret
; Lents(x0 AV* of a selector, or NULL for the source, w1 1 = players) -> x0 {handle, _}[], w1 count > 0
Lents:
    PU
    mov w20, w1
    cbz x0, 1f
    ldr x0, [x0, #AV_I]
    bl Lselect
    cbnz w1, 9f
    cbz w20, 2f
    FAIL "argument.entity.notfound.player"
2:  FAIL "argument.entity.notfound.entity"
1:  mov w0, w20
    bl Lsrc
    mov x19, x0
    mov x0, #16
    bl Lal
    str x19, [x0]
    mov w1, #1
9:  PO
; _cmd_ents(x0 CX*, x1 AV* of a selector argument) -> x0 {u64 handle, f64}[], w1 count, may be 0. For
; KC_HOOK; good until the command ends
FN _cmd_ents
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x28, [sp, #16]
    mov x28, x0
    ldr x0, [x1, #AV_I]
    bl Lselect
    ldr x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _cmd_fail(x0 CX*, x1 KM*) -> x0 HOOK_NO: a hook's error. The message is copied, its arguments must stay
FN _cmd_fail
    PU
    add x0, x0, #CX_ERR
    mov x2, #KM_SIZE
    mov x19, x0
    bl _memcpy
    str xzr, [x19, #CX_ECUR - CX_ERR]
    MOV64 x0, HOOK_NO
    PO

; What the commands in scorecmd.s use of this file: the function of that name with L for _cx_. x28 = CX, as KC_HOOK got
; it. _cx_failk, _cx_failm and _cx_ents do not come back after an error: the command ends with it
.irp f, msg, many, ok, get, failk, failm, select, ents, wordat, al, sub, cat, view, src, say, message, ent_i, uuid_text, name, pos
FN _cx_\f
    b L\f
.endr
FN _cx_arg
    b Marg
; _cmd_slots(cstr word) -> w0 the first slot of that range or -1, w1 how many. For predicate.s
FN _cmd_slots
    b Lslot_find
; _cx_selector(x0 cstr, x1 out or 0, x2 its bytes) -> x0 SL* for _cx_select, 0 when it is no selector, name or UUID; w1 1 = it is all of
; the text. out: "", or why it is none (text_commands.rs, compile_selector). The line itself is read on as before
.set XS_AV, 0
.set XS_ND, XS_AV + AV_SIZE
.set XS_IN, XS_ND + ND_SIZE
.set XS_SIZE, XS_IN + 64
FN _cx_selector
    ENTER XS_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, sp
    mov w1, #XS_IN
    bl _bzero
    mov x0, x19
    add x9, sp, #XS_IN
    bl Lover
    add x0, sp, #XS_ND
    mov x1, sp
    bl Lp_ent
    mov x22, #0
    mov w23, #0
    tbnz w0, #31, 1f
    ldr x22, [sp, #AV_I]
    ldr x9, [x28, #CX_CUR]
    ldrb w9, [x9]
    cmp w9, #0
    cset w23, eq
    cbz x20, 9f
    strb wzr, [x20]
    cbnz w23, 9f
    ldr x0, [x28, #CX_STR]                  ; "parsed[left over]"
    ldr x1, [x28, #CX_CUR]
    bl Lsub
    CSTR x1, "["
    bl Lcat
    ldr x1, [x28, #CX_CUR]
    bl Lcat
    CSTR x1, "]"
    bl Lcat
    mov x24, x0
    CSTR x0, "command.trailing_data"
    bl Lmsg
    mov x1, x24
    bl Marg_s
    ldr x0, [x28, #CX_MSG]
    mov x1, x20
    mov x2, x21
    bl _msg_text
    b 9f
1:  cbz x20, 9f
    ldr x25, [x28, #CX_JFP]                 ; _cmd_error_text puts its own frame there
    mov x0, x28
    mov x1, x20
    mov x2, x21
    bl _cmd_error_text
    str x25, [x28, #CX_JFP]
9:  add x9, sp, #XS_IN
    bl Lback
    mov x0, x22
    mov w1, w23
    LEAVE
; Lover(x0 cstr, x9 u64[8]): that text is read from now on, with selectors allowed. Lback(x9): the line again
Lover:
    ldp x10, x11, [x28, #CX_CUR]
    ldr x12, [x28, #CX_END]
    ldr w13, [x28, #CX_ALLOWSEL]
    stp x10, x11, [x9]
    stp x12, x13, [x9, #16]
    ldp x10, x11, [x28, #CX_SG]
    ldp x12, x13, [x28, #CX_SGA]
    stp x10, x11, [x9, #32]
    stp x12, x13, [x9, #48]
    stp x0, x0, [x28, #CX_CUR]
1:  ldrb w10, [x0], #1
    cbnz w10, 1b
    sub x0, x0, #1
    str x0, [x28, #CX_END]
    mov w10, #1
    str w10, [x28, #CX_ALLOWSEL]
    ret
Lback:
    ldp x10, x11, [x9]
    ldp x12, x13, [x9, #16]
    stp x10, x11, [x28, #CX_CUR]
    str x12, [x28, #CX_END]
    str w13, [x28, #CX_ALLOWSEL]
    ldp x10, x11, [x9, #32]
    ldp x12, x13, [x9, #48]
    stp x10, x11, [x28, #CX_SG]
    stp x12, x13, [x28, #CX_SGA]
    str xzr, [x28, #CX_ECUR]
    ret
; _cx_bpos(x0 cstr, x1 i32 out[3]) -> w0 1, or 0 when it is no block position. "~" and "^" count from the source
FN _cx_bpos
    ENTER XS_SIZE
    mov x19, x0
    mov x20, x1
    mov x0, sp
    mov w1, #XS_IN
    bl _bzero
    mov x0, x19
    add x9, sp, #XS_IN
    bl Lover
    add x0, sp, #XS_ND
    mov x1, sp
    bl Lp_bpos
    ldr x9, [x28, #CX_CUR]
    ldrb w9, [x9]
    cmp w9, #0
    csinv w22, w0, wzr, eq                  ; something behind it: none
    add x9, sp, #XS_IN
    bl Lback
    tbnz w22, #31, 8f
    mov x0, sp
    mov x1, x20
    bl Lbpos
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; _cx_bpos_in(x0 AV* of a block position, x1 i32 out[3], x2 dimension or NULL for the source's) -> w0 the block state there. It
; fails when the place is not loaded. _cx_src_dim() -> x0 the source's dimension
FN _cx_bpos_in
    b Lbpos_in
FN _cx_src_dim
    ldr x9, [x28, #CX_SRC]
    ldr x0, [x9, #CS_DIM]
    ret
FN _cx_arg_i
    b Marg_i
FN _cx_arg_s
    b Marg_s

; _cmd_abort(x0 CX*, x1 cstr): for an operation that finds it cannot do what is asked. The command ends as a failed one
; with that text (or translation key) as its error. Does not return to the caller
FN _cmd_abort
    mov x28, x0
    mov x0, x1
    b Lfailk

; ---- places
; Lanchor(): the source's place with its anchor -> d0-d2
Lanchor:
    PU KE_SIZE
    ldr x19, [x28, #CX_SRC]
    movi d3, #0
    str d3, [sp, #KE_EYE]
    ldr w9, [x19, #CS_EYES]
    ldr x0, [x19, #CS_ENT]
    cbz w9, 1f
    cbz x0, 1f
    mov x1, sp
    bl Lview
1:  ldp d0, d1, [x19, #CS_X]
    ldr d2, [x19, #CS_Z]
    ldr s3, [sp, #KE_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    PO
; Lpos(x0 AV*, x1 f64 out[3]): coordinates.rs. Relative ones from the source's place, local ones from its
; anchor along where it looks (sine table in f32 as in LocalCoordinates)
Lpos:
    ENTER 32
    mov x19, x0
    mov x20, x1
    ldr x21, [x28, #CX_SRC]
    ldr w22, [x19, #AV_F]
    tbnz w22, #3, 5f
    ldp d0, d1, [x19, #AV_X]
    ldr d2, [x19, #AV_Z]
    ldp d3, d4, [x21, #CS_X]
    ldr d5, [x21, #CS_Z]
    tbz w22, #0, 1f
    fadd d0, d3, d0
1:  tbz w22, #1, 2f
    fadd d1, d4, d1
2:  tbz w22, #2, 3f
    fadd d2, d5, d2
3:  stp d0, d1, [x20]
    str d2, [x20, #16]
    LEAVE
5:  bl Lanchor
    stp d0, d1, [sp]
    str d2, [sp, #16]
    MOV32 w9, 0x3c8efa35                ; (float)(PI / 180)
    fmov s15, w9
    mov w9, #90
    scvtf s14, w9
    ldp s8, s9, [x21, #CS_YAW]
    fadd s0, s8, s14
    fmul s0, s0, s15
    fcvt d0, s0
    fmov d13, d0
    bl _jm_cos
    fmov s10, s0                        ; cos yaw
    fmov d0, d13
    bl _jm_sin
    fmov s11, s0                        ; sin yaw
    tbnz w22, #4, 60f
    fneg s0, s9
    fmul s0, s0, s15
    fcvt d13, s0
    fmov d0, d13
    bl _jm_cos
    fmov s12, s0                        ; cos pitch
    fmov d0, d13
    bl _jm_sin
    fmov s13, s0                        ; sin pitch
    str s13, [sp, #24]
    fneg s0, s9
    fadd s0, s0, s14
    fmul s0, s0, s15
    fcvt d13, s0
    fmov d0, d13
    bl _jm_cos
    fmov s8, s0                         ; cos of the up vector's pitch
    fmov d0, d13
    bl _jm_sin
    fmov s9, s0
    fmul s0, s10, s12
    fcvt d0, s0                         ; forwards
    ldr s1, [sp, #24]
    fcvt d1, s1
    fmul s2, s11, s12
    fcvt d2, s2
    fmul s3, s10, s8
    fcvt d3, s3                         ; up
    fcvt d4, s9
    fmul s5, s11, s8
    fcvt d5, s5
    ; left = -(forwards x up)
    fmul d6, d1, d5
    fmul d7, d2, d4
    fsub d6, d6, d7
    fneg d16, d6
    fmul d6, d2, d3
    fmul d7, d0, d5
    fsub d6, d6, d7
    fneg d17, d6
    fmul d6, d0, d4
    fmul d7, d1, d3
    fsub d6, d6, d7
    fneg d18, d6
    ldp d19, d20, [x19, #AV_X]          ; left, up
    ldr d21, [x19, #AV_Z]               ; forwards
.irp i, 0, 1, 2
.if \i == 0
    fmul d6, d0, d21
    fmul d7, d3, d20
    fmul d22, d16, d19
.elseif \i == 1
    fmul d6, d1, d21
    fmul d7, d4, d20
    fmul d22, d17, d19
.else
    fmul d6, d2, d21
    fmul d7, d5, d20
    fmul d22, d18, d19
.endif
    fadd d6, d6, d7
    fadd d6, d6, d22
    ldr d7, [sp, #\i * 8]
    fadd d6, d7, d6
    str d6, [x20, #\i * 8]
.endr
    LEAVE
60: fcvt d3, s10                        ; ^left ^forwards: LocalCoordinates.XZ, args.rs LocalXZ. The height stays
    fcvt d4, s11
    ldr d5, [x19, #AV_X]
    ldr d6, [x19, #AV_Z]
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fmul d7, d3, d6
    fmul d16, d4, d5
    fadd d7, d7, d16
    fadd d0, d0, d7
    fmul d7, d4, d6
    fmul d16, d3, d5
    fsub d7, d7, d16
    fadd d2, d2, d7
    b 3b
; Lbpos(x0 AV*, x1 i32 out[3]): the block at it
Lbpos:
    PU 32
    mov x19, x1
    mov x1, sp
    bl Lpos
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x19]
    str w11, [x19, #8]
    PO
; Lgetb(x0 dimension, x1 i32[3]) -> w0 the state there, -1 not loaded, -2 outside the build height
Lgetb:
    mov x9, x1
    mov x1, x0
    ldp w2, w3, [x9]
    ldr w4, [x9, #8]
Lgetxyz:                                ; the same with x1 dimension, w2-w4
    ldr x9, [x28, #CX_CB]
    ldr x0, [x9, #KC_USER]
    ldr x9, [x9, #KC_GET]
    cbz x9, Lnofn
    br x9
; Lbpos_in(x0 AV*, x1 i32 out[3], x2 dimension or NULL for the source's) -> w0 the state: a block that is
; loaded and inside the world (BlockPosArgument.getLoadedBlockPos)
Lbpos_in:
    PU
    mov x19, x1
    mov x20, x2
    bl Lbpos
    cbnz x20, 1f
    ldr x9, [x28, #CX_SRC]
    ldr x20, [x9, #CS_DIM]
1:  mov x0, x20
    mov x1, x19
    bl Lgetb
    cmn w0, #1
    b.eq 2f
    cmn w0, #2
    b.eq 3f
    PO
2:  FAIL "argument.pos.unloaded"
3:  FAIL "argument.pos.outofworld"
; Lstore_p(x0 i32[3], x1 f64 out[3])
Lstore_p:
    ldp w9, w10, [x0]
    ldr w11, [x0, #8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    stp d0, d1, [x1]
    str d2, [x1, #16]
    ret
; Lrot(x0 AV* of a rotation) -> s0 yaw, s1 pitch
Lrot:
    ldr x9, [x28, #CX_SRC]
    ldp s2, s3, [x9, #CS_YAW]
    ldr w10, [x0, #AV_F]
    ldp d0, d1, [x0, #AV_X]
    tbnz w10, #3, 3f
    fcvt d2, s2
    fcvt d3, s3
    tbz w10, #0, 1f
    fadd d0, d2, d0
1:  tbz w10, #1, 2f
    fadd d1, d3, d1
2:  fcvt s0, d0
    fcvt s1, d1
    ret
3:  fmov s0, s2
    fmov s1, s3
    ret
; Ldimarg(x0 AV*) -> x0 the dimension, one that exists
Ldimarg:
    PU
    ldr x19, [x0, #AV_I]
    mov w20, #0
1:  ldr x9, [x28, #CX_CB]
    ldr x0, [x9, #KC_USER]
    ldr x9, [x9, #KC_LIST]
    cbz x9, 2f
    mov w1, #L_DIMS
    mov w2, w20
    blr x9
    cbz x0, 2f
    mov x21, x0
    mov x1, x19
    bl _strcmp
    add w20, w20, #1
    cbnz w0, 1b
    mov x0, x19
    PO
2:  M "argument.dimension.invalid"
    MS x19
    bl Lfailm

; Latan2(d0 y, d1 x) -> d0: Mth.atan2, with its tables of asin(i / 256) and its cosine
.zerofill __DATA,__bss,Latab,257*16,3
.data
.p2align 2
Latok: .long 0
.text
Latan2:
    ENTER 16
    stp d0, d1, [sp]
    ADR x19, Latab
    ADR x9, Latok
    ldr w10, [x9]
    cbnz w10, 2f
    mov w10, #1
    str w10, [x9]
    mov w20, #0
1:  scvtf d0, w20
    mov w9, #256
    scvtf d1, w9
    fdiv d0, d0, d1
    bl _asin
    add x21, x19, w20, uxtw #4
    str d0, [x21]
    bl _cos
    str d0, [x21, #8]
    add w20, w20, #1
    cmp w20, #257
    b.lo 1b
2:  ldp d0, d1, [sp]                    ; y, x
    fmul d2, d1, d1
    fmul d3, d0, d0
    fadd d2, d2, d3
    fcmp d2, d2
    b.vc 3f
    fmov d0, d2
    LEAVE
3:  fcmp d0, #0.0
    cset w9, mi
    fabs d0, d0
    fcmp d1, #0.0
    cset w10, mi
    fabs d1, d1
    fcmp d0, d1
    cset w11, gt
    fcsel d3, d1, d0, gt                ; y
    fcsel d4, d0, d1, gt                ; x
    fmov d5, #0.5
    fmul d5, d5, d2
    fmov x12, d2
    MOV64 x13, 6910469410427058090      ; Mth.fastInvSqrt
    sub x12, x13, x12, asr #1
    fmov d6, x12
    fmov d7, #1.5
    fmul d5, d5, d6
    fmul d5, d5, d6
    fsub d7, d7, d5
    fmul d6, d6, d7
    fmul d4, d4, d6
    fmul d3, d3, d6
    MOV64 x13, 4805340802404319232      ; FRAC_BIAS
    fmov d5, x13
    fadd d6, d5, d3
    fmov x12, d6
    add x12, x19, w12, sxtw #4
    ldp d16, d17, [x12]                 ; asin, cos
    fsub d6, d6, d5
    fmul d3, d3, d17
    fmul d4, d4, d6
    fsub d3, d3, d4
    fmul d4, d3, d3
    fmov d5, #6.0
    fadd d4, d4, d5
    fmul d4, d4, d3
    MOV64 x13, 0x3fc5555555555555
    fmov d5, x13
    fmul d4, d4, d5
    fadd d0, d16, d4
    cbz w11, 4f
    MOV64 x13, 0x3ff921fb54442d18
    fmov d5, x13
    fsub d0, d5, d0
4:  cbz w10, 5f
    MOV64 x13, 0x400921fb54442d18
    fmov d5, x13
    fsub d0, d5, d0
5:  cbz w9, 6f
    fneg d0, d0
6:  LEAVE
; Llook(d0-d2 from, x0 f64 to[3]) -> s0 yaw, s1 pitch (Entity.lookAt)
Llook:
    PU 32
    ldp d3, d4, [x0]
    ldr d5, [x0, #16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    stp d0, d2, [sp]
    fmul d3, d0, d0
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    fmov d0, d1
    fmov d1, d3
    bl Latan2deg
    fneg s0, s0
    bl Lwrapf
    str s0, [sp, #16]
    ldp d1, d0, [sp]
    bl Latan2deg
    mov w9, #90
    scvtf s1, w9
    fsub s0, s0, s1
    bl Lwrapf
    ldr s1, [sp, #16]
    PO
; Latan2deg(d0 y, d1 x) -> s0 degrees
Latan2deg:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Latan2
    MOV32 w9, 0x42652ee0                ; Mth.RAD_TO_DEG as double (geometry/trig.rs)
    fmov s1, w9
    fcvt d1, s1
    fmul d0, d0, d1
    fcvt s0, d0
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- running: the line, its contexts, execute
; _cmd_run(x0 CX*, x1 KC*, x2 CS* source, x3 text with or without its "/", w4 permission level)
;   -> x0 result, w1 1 done or 0 failed. All messages go through KC_SAY. Not to be called from a callback
;   with the same CX
FN _cmd_run
    str wzr, [x0, #CX_NRUN]
    str wzr, [x0, #CX_NGOOD]
Lrun_on:                                ; the same for a line of a function, whose commands go on counting
    ENTER 16
    mov x28, x0
    mov x19, x2
    mov x20, x3
    str x1, [x28, #CX_CB]
    str x2, [x28, #CX_SRC]
    str xzr, [x28, #CX_LFP]
    str wzr, [x28, #CX_RET]
    str wzr, [x28, #CX_FNST]
    ldrb w9, [x20]
    cmp w9, #'/'
    cinc x1, x20, eq
    mov w2, w4
    bl _cmd_parse
    cbz w0, 1f
    mov x0, x19
    bl Lbody
    stp x0, x1, [sp]
    cbnz w1, 2f
    bl Lreport
    b 2f
1:  bl Lreport
    stp xzr, xzr, [sp]
2:  ldp x0, x1, [sp]
    LEAVE

; _cmd_good(CX*) -> w0 how many results of the last line were a success, x1 CS* the source that ran last. Leaf
FN _cmd_good
    ldr x1, [x0, #CX_SRC]
    ldr w0, [x0, #CX_NGOOD]
    ret
; Functions run their lines in a CX of their own, so that the command that called them stays as it is.
; _cmd_root(x0 CX* of _cmd_new, x1 KC*): it can be the parent of functions nobody called by a command, nothing counted yet
FN _cmd_root
    ldr x9, [x0, #CX_BASE]
    str x9, [x0, #CX_AP]
    str x1, [x0, #CX_CB]
    str wzr, [x0, #CX_NRUN]
    str xzr, [x0, #CX_ERR]
    ret
; _cmd_child(x0 room for a CX, x1 its parent): it takes what is free in the parent's memory, so the parent must not run before
; _cmd_child_end
FN _cmd_child
    PU
    mov x19, x0
    mov x20, x1
    mov x9, x0
    mov w10, #CX_SIZE
1:  stp xzr, xzr, [x9], #16
    subs w10, w10, #16
    b.ne 1b
    ldp x21, x22, [x20, #CX_AP]
    sub x9, x22, x21
    MOV32 w10, CHILD_LEAST
    cmp x9, x10
    b.hs 2f
    MOV32 w0, ARENA_SIZE
    bl _malloc
    cbz x0, 2f
    str x0, [x19, #CX_OWNED]
    mov x21, x0
    MOV32 w9, ARENA_SIZE
    add x22, x0, x9
2:  stp x21, x22, [x19, #CX_AP]
    str x21, [x19, #CX_BASE]
    ldr x9, [x20, #CX_CB]
    str x9, [x19, #CX_CB]
    ldr w9, [x20, #CX_NRUN]
    str w9, [x19, #CX_NRUN]
    PO
; _cmd_child_line(x0 child, x1 CS*, x2 text, w3 level) -> w0 1 when the function ends here: it returned, or too many commands
; have run
FN _cmd_child_line
    PU
    mov x19, x0
    mov w4, w3
    mov x3, x2
    mov x2, x1
    ldr x1, [x0, #CX_CB]
    bl Lrun_on
    ldr w9, [x19, #CX_RET]
    cbnz w9, 1f
    str x28, [sp, #-16]!
    mov x28, x19
    mov w0, #R_SEQ
    bl Lrule
    ldr x28, [sp], #16
    cmp w0, #1
    csinc w0, w0, wzr, gt               ; at least 1
    ldr w9, [x19, #CX_NRUN]
    cmp w9, w0
    cset w0, gt
    PO
1:  mov w0, #1
    PO
; _cmd_child_end(x0 child, x1 parent) -> w0 RET_*, w1 the value: the child is gone
FN _cmd_child_end
    PU
    mov x19, x0
    ldr w9, [x19, #CX_NRUN]
    str w9, [x1, #CX_NRUN]
    ldr x0, [x19, #CX_OWNED]
    bl _free
    add x11, x19, #CX_RET
    ldp w0, w1, [x11]
    PO
; Lreport(): shows the current error, and where in the line it is, then forgets it
Lreport:
    ENTER 32
    ldr x9, [x28, #CX_ERR]
    cbz x9, 9f
    ldr x9, [x28, #CX_JFP]
    str x9, [sp, #16]
    ldr x9, [x28, #CX_SRC]
    ldr w9, [x9, #CS_SILENT]
    cbnz w9, 8f
    mov x0, x28
    bl _cmd_error
    mov x1, #0
    mov x2, x0
    mov w3, #SAY_ERR
    bl Lsay
    mov x0, x28
    mov x1, sp
    bl _cmd_error_parts
    cbz w0, 8f
    str x29, [x28, #CX_JFP]
    M "command.context.here"
    ldr x1, [sp]
    bl Marg_s
    ldr x1, [sp, #8]
    bl Marg_s
    CSTR x0, "/"
    ldr x1, [x28, #CX_STR]
    bl Lcat
    MS x0
    mov x1, #0
    ldr x2, [x28, #CX_MSG]
    mov w3, #SAY_PLACE
    bl Lsay
8:  ldr x9, [sp, #16]
    str x9, [x28, #CX_JFP]
    str xzr, [x28, #CX_ERR]
9:  LEAVE
; Lbody(x0 CS*) -> x0 result, w1 1 done
Lbody:
    ENTER
    str x29, [x28, #CX_JFP]             ; a full arena ends the command here
    mov x19, x0
    mov w20, #0
    ldr x9, [x28, #CX_PATH]
1:  cbz x9, 2f
    add w20, w20, #1
    ldr x9, [x9, #AV_PREV]
    b 1b
2:  str w20, [x28, #CX_NARGS]
    lsl x0, x20, #3
    bl Lal
    str x0, [x28, #CX_ARGS]
    ldr x9, [x28, #CX_PATH]
3:  cbz w20, 4f
    sub w20, w20, #1
    str x9, [x0, w20, uxtw #3]
    ldr x9, [x9, #AV_PREV]
    b 3b
4:  str x19, [x28, #CX_SRC]
    bl Ldup
    str xzr, [x0, #CS_STORE]
    mov x2, x0
    mov x1, #0
    ADR x0, Lchain
    bl Lpcall
    LEAVE
; Ldup() -> x0 a copy of the source, a list node: its next one is at CN_NEXT
.set CN_NEXT, CS_SIZE
.set CN_SIZE, CS_SIZE + 16
Ldup:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, #CN_SIZE
    bl Lal
    ldr x9, [x28, #CX_SRC]
.irp i, 0, 16, 32, 48, 64
    ldr q0, [x9, #\i]
    str q0, [x0, #\i]
.endr
    ldp x29, x30, [sp], #16
    ret
; LS: list of sources: u64 first, last, u32 count
.set LS_HEAD, 0
.set LS_TAIL, 8
.set LS_N, 16
; Lls_add(x0 LS*, x1 node)
Lls_add:
    str xzr, [x1, #CN_NEXT]
    ldr x9, [x0, #LS_TAIL]
    cbz x9, 1f
    str x1, [x9, #CN_NEXT]
    b 2f
1:  str x1, [x0, #LS_HEAD]
2:  str x1, [x0, #LS_TAIL]
    ldr w9, [x0, #LS_N]
    add w9, w9, #1
    str w9, [x0, #LS_N]
    ret
; Lwis(x0 name, x1 name) -> w0 1 equal
Lwis:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
.macro IS r, name                       ; w0 = 1 when the cstr in \r is \name
    mov x0, \r
    CSTR x1, "\name"
    bl Lwis
.endm
; Lchain(w0 first argument, x1 CS*) -> x0 result: the command that starts there, for one source
Lchain:
    ENTER
    mov w19, w0
    mov x20, x1
    mov w0, #R_SEQ
    bl Lrule
    ldr w9, [x28, #CX_NRUN]
    cmp w9, w0
    b.lt 2f
    cbz w9, 2f                          ; one may always run
    FAIL "command.failed"               ; the game stops such a chain and only logs it
2:  add w9, w9, #1
    str w9, [x28, #CX_NRUN]
    ldr x9, [x28, #CX_ARGS]
    ldr x0, [x9, w19, uxtw #3]
    bl _cmd_avname
    mov x21, x0
    IS x21, "return"
    cbnz w0, 3f
    IS x21, "execute"
    cbz w0, 1f
    mov w0, w19
    mov x1, x20
    bl Lexecute
    LEAVE
1:  mov x0, x20
    ADR x1, Ldispatch
    bl Lleaf
    LEAVE
3:  ldr x9, [x28, #CX_ARGS]             ; return run <command>: its result, or that it failed, ends the function. What stores
    add x9, x9, w19, uxtw #3            ; wait for is told by that command, "return" says nothing more
    ldr x0, [x9, #8]
    bl _cmd_avname
    IS x0, "run"
    cbz w0, 1b
    ADR x0, Lchain
    add w1, w19, #2
    mov x2, x20
    bl Lpcall
    mov w9, #RET_VALUE
    cbnz w1, 5f
    str x20, [x28, #CX_SRC]
    bl Lreport
    mov w0, #0
    mov w9, #RET_FAIL
5:  add x11, x28, #CX_RET
    stp w9, w0, [x11]
    mov x0, #0
    LEAVE
; Lleaf(x0 CS*, x1 function) -> x0 result: runs it and tells what "store" waits for
Lleaf:
    ENTER
    mov x20, x0
    str x20, [x28, #CX_SRC]
    ldr x9, [x28, #CX_PATH]
    str x9, [x28, #CX_AVC]
    str wzr, [x28, #CX_CBK]
    mov x0, x1
    bl Lpcall
    mov x21, x0
    cbz w1, 2f
    str x20, [x28, #CX_SRC]
    add x11, x28, #CX_CBK
    ldp w9, w10, [x11]
    mov w0, #1
    mov x1, x21
    cbz w9, 1f
    cmp w9, #CB_NONE                    ; the command has said itself what they get
    b.eq 3f
    cmp w9, #CB_GOOD
    cset w0, eq
    csel w1, w10, wzr, eq
1:  bl Lstored
3:  mov x0, x21
    LEAVE
2:  bl Lsave_err
    mov x22, x0
    str x20, [x28, #CX_SRC]
    mov w0, #0
    mov x1, #0
    bl Lstored
    mov x0, x22
    bl Lload_err
    b Lthrow
; Lstored(w0 success, x1 result): every "store" on the way to this source
.set SR_PREV, 0                 ; a store: the one before it, whose results it also gets
.set SR_GOOD, 8                 ; u32 1 = of the success
.set SR_KIND, 12                ; u32 0 block 1 entity 2 storage 3 score 4 bossbar
.set SR_WHO, 16                 ; {handle, _}* of the targets, {name, 0}* for a score, how many (1 empty one when it is no entity)
.set SR_N, 24
.set SR_P, 32                   ; f64[3]
.set SR_S, 56                   ; path
.set SR_T, 64                   ; type word
.set SR_R, 72                   ; storage, objective or bossbar
.set SR_V, 80                   ; scale
.set SR_D, 88                   ; dimension
.set SR_SIZE, 96
Lstored:
    ENTER 160
    mov w19, w0
    ldr w9, [x28, #CX_NGOOD]
    cmp w0, #0
    cinc w9, w9, ne
    str w9, [x28, #CX_NGOOD]
    sxtw x20, w1
    ldr x9, [x28, #CX_SRC]
    ldr x21, [x9, #CS_STORE]
    cbz x21, 9f
1:  mov w22, #0
2:  ldr w9, [x21, #SR_N]
    cmp w22, w9
    b.hs 3f
    QA0
    ldp w9, w10, [x21, #SR_GOOD]
    cmp w9, #0
    csel x11, x19, x20, ne
    stp x11, x9, [sp, #QA_A]
    str x10, [sp, #QA_C]
    ldp x9, x10, [x21, #SR_S]
    stp x9, x10, [sp, #QA_S]
    ldr x9, [x21, #SR_R]
    str x9, [sp, #QA_R]
    ldp x9, x10, [x21, #SR_V]
    str x9, [sp, #QA_V]
    str x10, [sp, #QA_D]
    ldp x9, x10, [x21, #SR_P]
    ldr x11, [x21, #SR_P + 16]
    stp x9, x10, [sp, #QA_P]
    str x11, [sp, #QA_P + 16]
    ldr x9, [x21, #SR_WHO]
    add x9, x9, w22, uxtw #4
    ldr x23, [x9]
    ldr w9, [x21, #SR_KIND]
    cmp w9, #3
    b.eq 21f
    OP K_STORE, x23
    b 22f
21: str x23, [sp, #QA_S]
    OP K_SCORE, #0
22:
    add w22, w22, #1
    b 2b
3:  ldr x21, [x21, #SR_PREV]
    cbnz x21, 1b
9:  LEAVE
; Ldispatch() -> x0: the leaf of the command, or the game's own code for it
Ldispatch:
    PU
    ldr x9, [x28, #CX_AVC]
    ldr w0, [x9, #AV_NODE]
    bl Lnd
    ldrh w3, [x0, #ND_CMD]
    ADR x9, Lx_tab
    ldr x9, [x9, w3, uxtw #3]
    cbz x9, 1f
    blr x9
    PO
1:  bl Lhook
    PO
; Lhook(w3 C_*) -> x0: KC_HOOK does it, or it fails
Lhook:
    PU
    ldr x9, [x28, #CX_CB]
    ldr x0, [x9, #KC_USER]
    ldr x9, [x9, #KC_HOOK]
    cbz x9, Lnofn
    str xzr, [x28, #CX_ERR]
    mov x1, x28
    ldr x2, [x28, #CX_SRC]
    ldr x4, [x28, #CX_AVC]
    blr x9
    MOV64 x9, HOOK_NO
    cmp x0, x9
    b.eq 1f
    PO
1:  ldr x9, [x28, #CX_ERR]
    cbz x9, Lnofn
    b Lthrow

; Lexecute(w0 index of "execute", x1 CS*) -> x0 (execute.rs). The sources go through the subcommands one
; after the other; "run" or a last condition is then done for each
Lexecute:
    ENTER 48
    str x1, [sp, #LS_HEAD]
    str x1, [sp, #LS_TAIL]
    mov w9, #1
    str w9, [sp, #LS_N]
    str xzr, [x1, #CN_NEXT]
    add w19, w0, #1
    mov w22, #0                         ; forked: errors are only counted
Lex_next:
    ldr w23, [x28, #CX_NARGS]
    ldr x24, [x28, #CX_ARGS]
    ldr x0, [x24, w19, uxtw #3]
    bl _cmd_avname
    mov x26, x0                         ; the subcommand
    mov w25, w19                        ; where the next one starts
1:  add w25, w25, #1
    cmp w25, w23
    b.hs 2f
    ldr x9, [x24, w25, uxtw #3]
    ldr w9, [x9, #AV_CTX]
    cbz w9, 1b
2:  add x9, x24, w25, uxtw #3
    ldur x9, [x9, #-8]
    str x9, [x28, #CX_AVC]
    ldr x21, [sp, #LS_HEAD]
    ldr w20, [sp, #LS_N]
    IS x26, "run"
    cbnz w0, Lex_run
    mov w27, #1
    IS x26, "if"
    cbnz w0, Lex_if
    mov w27, #0
    IS x26, "unless"
    cbnz w0, Lex_if
    ; a subcommand that changes the source
    stp xzr, xzr, [sp]
    str wzr, [sp, #LS_N]
3:  cbz x21, 5f
    ldr w20, [sp, #LS_N]
    str x21, [x28, #CX_SRC]
    ldr x21, [x21, #CN_NEXT]
    mov x0, x26
    mov x1, sp
    bl Lmodify
    ldr w9, [sp, #LS_N]
    cmp w9, w20
    b.eq 3b
    bl Lforkmax
    ldr w9, [sp, #LS_N]
    cmp w9, w0
    b.lo 3b
Lex_many:
    cbnz w22, Lex_zero
    mov w19, w0
    M "command.forkLimit"
    MI w19
    bl Lfailm
Lex_zero:
    mov x0, #0
    LEAVE
5:  ldr w9, [sp, #LS_N]
    cbz w9, Lex_zero
    bl Lforks
    orr w22, w22, w0
    mov w19, w25
    b Lex_next
    ; a condition in the middle keeps the sources it holds for
Lex_if:
    cmp w25, w23
    b.hs Lex_last
    mov w22, #1
    stp xzr, xzr, [sp]
    str wzr, [sp, #LS_N]
6:  cbz x21, 7f
    mov x20, x21
    ldr x21, [x21, #CN_NEXT]
    str x20, [x28, #CX_SRC]
    ldr x19, [x28, #CX_AP]
    ADR x0, Lcond
    bl Lpcall
    str x19, [x28, #CX_AP]
    cbz w1, 6b
    cmp x0, #0
    cset w9, ne
    cmp w9, w27
    b.ne 6b
    mov x0, sp
    mov x1, x20
    bl Lls_add
    bl Lforkmax
    ldr w9, [sp, #LS_N]
    cmp w9, w0
    b.hs Lex_many
    b 6b
7:  str xzr, [x28, #CX_ERR]
    ldr w9, [sp, #LS_N]
    cbz w9, Lex_zero
    mov w19, w25
    b Lex_next
Lex_last:
    ADR x27, Lterm
    b 8f
Lex_run:
    ldr w9, [sp, #LS_N]
    cmp w9, #2
    b.lo 7f
    bl Lbatch
7:  ADR x27, Lchain
8:  mov x24, #0                         ; sum
    mov w19, w22
9:  cbz x21, 14f
    mov x23, x21
    ldr x21, [x21, #CN_NEXT]
    str x23, [x28, #CX_SRC]
    ldr x26, [x28, #CX_AP]
    mov x0, x27
    mov w1, w25
    mov x2, x23
    mov w3, w22
    bl Lpcall
    cbz w1, 11f
    add x24, x24, x0
10: str x26, [x28, #CX_AP]
    ldr w9, [x28, #CX_RET]              ; the first that returns ends it for the others too
    cbz w9, 9b
    b 14f
11: cbnz w22, 13f
    cmp w20, #1
    b.eq Lthrow
    str x23, [x28, #CX_SRC]
    bl Lreport
13: str xzr, [x28, #CX_ERR]
    b 10b
14: str wzr, [x28, #CX_FNST]
    sxtw x0, w24
    LEAVE
; Lbatch(x21 first source, w9 how many, w25 where the command starts): FunctionCommand.queueFunctionsNoReturn: when it is a
; plain function, all of them say first that they start it
Lbatch:
    PU
    ldr x10, [x28, #CX_ARGS]
    ldr x10, [x10, w25, uxtw #3]
    mov w19, w9
    mov x20, x21
    mov x0, x10
    bl _cmd_avname
    IS x0, "function"
    cbz w0, 9f
    ldr w9, [x20, #CS_SILENT]
    cbnz w9, 9f
    mov w0, #R_SEQ
    bl Lrule
    ldr w9, [x28, #CX_NRUN]
    sub w0, w0, w9
    cmp w19, w0
    b.gt 9f
    ldr x9, [x28, #CX_PATH]
    str x9, [x28, #CX_AVC]
    str x20, [x28, #CX_SRC]
    ADR x0, Lhook1
    mov w1, #C_FN_BATCH
    bl Lpcall
    cbz w1, 8f
    cbz x0, 9f
1:  str x20, [x28, #CX_SRC]
    ADR x0, Lhook1
    mov w1, #C_FN_START
    bl Lpcall
    ldr x20, [x20, #CN_NEXT]
    cbnz x20, 1b
    mov w9, #1
    str w9, [x28, #CX_FNST]
8:  str xzr, [x28, #CX_ERR]
9:  PO
Lhook1:
    mov w3, w0
    b Lhook
; return <value>, return fail
Lx_return:
    PU
    G "value"
    ldr w0, [x0, #AV_I]
    mov w9, #RET_VALUE
    add x11, x28, #CX_RET
    stp w9, w0, [x11]
    sxtw x0, w0
    PO
Lx_retfail:
    mov w9, #RET_FAIL
    add x11, x28, #CX_RET
    stp w9, wzr, [x11]
    mov w9, #CB_FAIL
    str w9, [x28, #CX_CBK]
    mov x0, #0
    ret
; _cx_callback(w0 CB_*, w1 value). _cx_started() -> w0 1 when the function has already said that it starts
FN _cx_callback
    add x11, x28, #CX_CBK
    stp w0, w1, [x11]
    ret
FN _cx_started
    ldr w0, [x28, #CX_FNST]
    ret
; _cx_from() -> x0 CS* the source the command runs with
FN _cx_from
    ldr x0, [x28, #CX_SRC]
    ret
Lforkmax:
    mov w0, #R_FORKS
    b Lrule
; Lforks() -> w0 1 when this subcommand can give several sources, and so hides errors
Lforks:
    PU
    mov w0, #2
    bl Lwordat
    mov x19, x0
.irp w, as, at, on
    IS x19, "\w"
    cbnz w0, 9f
.endr
    mov w0, #3
    bl Lwordat
    mov x19, x0
    IS x19, "as"
    cbnz w0, 9f
    IS x19, "entity"
9:  PO

; Lmodify(x0 the subcommand, x1 LS*): adds what it makes of the source CX_SRC to the list
.section __DATA,__const
.p2align 3
Lmod_names:
    PS "as"
    PS "at"
    PS "store"
    PS "positioned"
    PS "rotated"
    PS "facing"
    PS "align"
    PS "anchored"
    PS "in"
    PS "summon"
    PS "on"
    .quad 0
Lmod_tab:
    .quad Lmod_as, Lmod_at, Lmod_store, Lmod_pos, Lmod_rot, Lmod_face, Lmod_align, Lmod_anch, Lmod_in
    .quad Lmod_summon, Lmod_on
Lst_names:                              ; where "store" puts it
    PS "block"
    PS "entity"
    PS "storage"
    PS "score"
    PS "bossbar"
    .quad 0
Lrel_names:                             ; in the order of K_RELATION
    PS "owner"
    PS "leasher"
    PS "target"
    PS "attacker"
    PS "vehicle"
    PS "controller"
    PS "origin"
    PS "passengers"
    .quad 0
.text
; all of them share this frame: x19 LS*, x20 CS*, x21 name of the third word; KE at sp, f64[3] behind it
.set MD_P, KE_SIZE
Lmodify:
    ENTER KE_SIZE + 48
    mov x19, x1
    ldr x20, [x28, #CX_SRC]
    ADR x1, Lmod_names
    bl Lname_of
    mov w22, w0
    mov w0, #3
    bl Lwordat
    mov x21, x0
    ADR x9, Lmod_tab
    ldr x9, [x9, w22, uxtw #3]
    br x9
Lmod_targets:                           ; x23 {handle, _}*, w24 how many; none is no error
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    G "targets"
    ldr x0, [x0, #AV_I]
    bl Lselect
    mov x23, x0
    mov w24, w1
    ldp x29, x30, [sp], #16
    ret
Lmod_as:
    bl Lmod_targets
1:  cbz w24, Lmod_done
    bl Ldup
    ldr x9, [x23], #16
    str x9, [x0, #CS_ENT]
    mov x1, x0
    mov x0, x19
    bl Lls_add
    sub w24, w24, #1
    b 1b
Lmod_at:
    bl Lmod_targets
1:  cbz w24, Lmod_done
    ldr x0, [x23], #16
    mov x1, sp
    bl Lview
    bl Ldup
    ldp x9, x10, [sp, #KE_X]            ; place and rotation have the same order in both
    ldp x11, x12, [sp, #KE_Z]
    stp x9, x10, [x0, #CS_X]
    stp x11, x12, [x0, #CS_Z]
    ldr x9, [sp, #KE_DIM]
    str x9, [x0, #CS_DIM]
    mov x1, x0
    mov x0, x19
    bl Lls_add
    sub w24, w24, #1
    b 1b
Lmod_done:
    LEAVE
Lmod_store:
    mov w0, #4
    bl Lwordat
    ADR x1, Lst_names
    bl Lname_of
    mov w24, w0
    cmp w24, #3                         ; before the inner command does anything
    mov w0, #K_STORE
    mov w9, #K_SCORE
    csel w0, w9, w0, eq
    bl Lhas
    cbz w0, Lnofn
    mov x0, #SR_SIZE + 16
    bl Lal
    mov x23, x0
    ldr x9, [x20, #CS_STORE]
    str x9, [x23, #SR_PREV]
    IS x21, "success"
    str w0, [x23, #SR_GOOD]
    str w24, [x23, #SR_KIND]
    add x9, x23, #SR_SIZE               ; the empty target
    str x9, [x23, #SR_WHO]
    mov w9, #1
    str w9, [x23, #SR_N]
    ldr x9, [x20, #CS_DIM]
    str x9, [x23, #SR_D]
    fmov d0, #1.0
    str d0, [x23, #SR_V]
    cbnz w24, 1f                        ; block
    G "targetPos"
    add x1, sp, #MD_P
    mov x2, #0
    bl Lbpos_in
    add x0, sp, #MD_P
    add x1, x23, #SR_P
    bl Lstore_p
    mov w3, #C_DATA_CAN                 ; a block without data ends the command here
    bl Lhook
    b 3f
1:  cmp w24, #2
    b.hi 4f
    b.eq 2f
    ENTS "target", 0
    str x0, [x23, #SR_WHO]
    str w1, [x23, #SR_N]
    b 3f
2:  G "target"
    ldr x9, [x0, #AV_I]
    str x9, [x23, #SR_R]
3:  G "path"
    ldr x9, [x0, #AV_I]
    str x9, [x23, #SR_S]
    mov w0, #7
    bl Lwordat
    str x0, [x23, #SR_T]
    G "scale"
    ldr x9, [x0, #AV_I]
    str x9, [x23, #SR_V]
    b 7f
4:  cmp w24, #3
    b.ne 6f
    G "objective"
    ldr x9, [x0, #AV_I]
    str x9, [x23, #SR_R]
    mov w3, #C_STORE                    ; names, so they are good whatever the inner command does to an entity
    bl Lhook
    str x0, [x23, #SR_WHO]
    str w1, [x23, #SR_N]
    b 7f
6:  G "id"
    ldr x9, [x0, #AV_I]
    str x9, [x23, #SR_R]
    mov w0, #6
    bl Lwordat
    str x0, [x23, #SR_T]
7:
    bl Ldup
    str x23, [x0, #CS_STORE]
    b Lmod_add
Lmod_pos:
    IS x21, "as"
    cbz w0, 2f
    bl Lmod_targets
1:  cbz w24, Lmod_done
    ldr x0, [x23], #16
    mov x1, sp
    bl Lview
    bl Ldup
    ldp x9, x10, [sp, #KE_X]
    ldr x11, [sp, #KE_Z]
    stp x9, x10, [x0, #CS_X]
    str x11, [x0, #CS_Z]
    mov x1, x0
    mov x0, x19
    bl Lls_add
    sub w24, w24, #1
    b 1b
2:  IS x21, "over"
    cbz w0, 3f
    sub sp, sp, #160
    QA0
    ldp d0, d1, [x20, #CS_X]
    ldr d2, [x20, #CS_Z]
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    scvtf d0, w2
    scvtf d1, w3
    scvtf d2, w4
    stp d0, d1, [sp, #QA_P]
    str d2, [sp, #QA_P + 16]
    ldr x1, [x20, #CS_DIM]
    bl Lgetxyz
    cmn w0, #1
    b.ne 21f
    FAIL "argument.pos.unloaded"
21: G "heightmap"
    ldr x9, [x0, #AV_I]
    str x9, [sp, #QA_A]
    OP K_HEIGHT, #0
    ldr d8, [sp, #QA_V]
    bl Ldup
    str d8, [x0, #CS_Y]
    b Lmod_add
3:  G "pos"
    add x1, sp, #MD_P
    bl Lpos
    bl Ldup
    ldp x9, x10, [sp, #MD_P]
    ldr x11, [sp, #MD_P + 16]
    stp x9, x10, [x0, #CS_X]
    str x11, [x0, #CS_Z]
    str wzr, [x0, #CS_EYES]
Lmod_add:                               ; x0 the new source, the only one
    mov x1, x0
    mov x0, x19
    bl Lls_add
    LEAVE
Lmod_rot:
    IS x21, "as"
    cbz w0, 2f
    bl Lmod_targets
1:  cbz w24, Lmod_done
    ldr x0, [x23], #16
    mov x1, sp
    bl Lview
    bl Ldup
    ldr x9, [sp, #KE_YAW]
    str x9, [x0, #CS_YAW]
    mov x1, x0
    mov x0, x19
    bl Lls_add
    sub w24, w24, #1
    b 1b
2:  G "rot"
    bl Lrot
    stp s0, s1, [sp]
    bl Ldup
    ldr x9, [sp]
    str x9, [x0, #CS_YAW]
    b Lmod_add
Lmod_face:
    IS x21, "entity"
    cbz w0, 3f
    bl Lmod_targets
    G "anchor"
    ldr x25, [x0, #AV_I]
1:  cbz w24, Lmod_done
    ldr x0, [x23], #16
    mov x1, sp
    bl Lview
    ldp d0, d1, [sp, #KE_X]
    ldr d2, [sp, #KE_Z]
    cbz w25, 2f
    ldr s3, [sp, #KE_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
2:  stp d0, d1, [sp, #MD_P]
    str d2, [sp, #MD_P + 16]
    bl Lmod_look
    mov x1, x0
    mov x0, x19
    bl Lls_add
    sub w24, w24, #1
    b 1b
3:  G "pos"
    add x1, sp, #MD_P
    bl Lpos
    bl Lmod_look
    b Lmod_add
Lmod_look:                              ; -> x0 the source turned to MD_P
    add x22, sp, #MD_P
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl Lanchor
    mov x0, x22
    bl Llook
    stp s0, s1, [sp, #16]
    bl Ldup
    ldr x9, [sp, #16]
    str x9, [x0, #CS_YAW]
    ldp x29, x30, [sp], #32
    ret
Lmod_align:
    G "axes"
    ldr x23, [x0, #AV_I]
    bl Ldup
    ldp d0, d1, [x0, #CS_X]
    ldr d2, [x0, #CS_Z]
    tbz w23, #0, 1f
    frintm d0, d0
1:  tbz w23, #1, 2f
    frintm d1, d1
2:  tbz w23, #2, 3f
    frintm d2, d2
3:  stp d0, d1, [x0, #CS_X]
    str d2, [x0, #CS_Z]
    b Lmod_add
Lmod_anch:
    G "anchor"
    ldr x23, [x0, #AV_I]
    bl Ldup
    str w23, [x0, #CS_EYES]
    b Lmod_add
Lmod_in:
    G "dimension"
    bl Ldimarg
    mov x23, x0
    ldr x0, [x20, #CS_DIM]
    bl Ldimscale
    fmov d8, d0
    mov x0, x23
    bl Ldimscale
    fdiv d8, d8, d0
    bl Ldup
    str x23, [x0, #CS_DIM]
    ldr d0, [x0, #CS_X]
    ldr d1, [x0, #CS_Z]
    fmul d0, d0, d8
    fmul d1, d1, d8
    str d0, [x0, #CS_X]
    str d1, [x0, #CS_Z]
    b Lmod_add
; Ldimscale(x0 dimension) -> d0 its coordinate scale: 8 in the nether, 1 in the other two (dimension_type.rs)
Ldimscale:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, "minecraft:the_nether"
    bl _strcmp
    fmov d0, #1.0
    fmov d1, #8.0
    cmp w0, #0
    fcsel d0, d1, d0, eq
    ldp x29, x30, [sp], #16
    ret
Lmod_summon:
    G "entity"
    ldr w0, [x0, #AV_I]
    add x1, x20, #CS_X
    mov x2, #0
    mov w3, #1
    bl Lsummon
    mov x23, x0
    bl Ldup
    str x23, [x0, #CS_ENT]
    b Lmod_add
Lmod_on:
    ldr x23, [x20, #CS_ENT]
    cbz x23, Lmod_done
    mov x0, x21
    ADR x1, Lrel_names
    bl Lname_of
    mov w22, w0
    mov x24, #0
    sub sp, sp, #160
1:  QA0
    stp x22, x24, [sp, #QA_A]
    OP K_RELATION, x23
    cbz x0, Lmod_done
    mov x25, x0
    bl Ldup
    str x25, [x0, #CS_ENT]
    mov x1, x0
    mov x0, x19
    bl Lls_add
    add x24, x24, #1
    cmp w22, #7                         ; only passengers can be several
    b.eq 1b
    LEAVE

; Lterm(x1 CS*) -> x0: a condition at the end of the line is a test of its own
Lterm:
    mov x0, x1
    ADR x1, Lterm_q
    b Lleaf
Lterm_q:
    PU
    mov w0, #2
    bl Lwordat
    IS x0, "if"
    mov w19, w0                         ; what it should be
    bl Lcond
    mov w20, w0
    mov w21, w1                         ; it counts
    cmp x0, #0
    cset w9, ne
    cmp w9, w19
    b.ne 2f
    and w22, w19, w21
    cbz w22, 1f
    M "commands.execute.conditional.pass_count"
    MI w20
    bl Lok
    sxtw x0, w20
    PO
1:  M "commands.execute.conditional.pass"
    bl Lok
    mov x0, #1
    PO
2:  cbnz w19, 3f
    cbz w21, 3f
    M "commands.execute.conditional.fail_count"
    MI w20
    bl Lfailm
3:  FAIL "commands.execute.conditional.fail"

; Lcond() -> x0 how often the condition holds or 0/1, w1 1 when it counts
.section __DATA,__const
.p2align 3
Lcond_names:
    PS "block"
    PS "biome"
    PS "loaded"
    PS "dimension"
    PS "blocks"
    PS "entity"
    PS "items"
    PS "slots"
    PS "data"
    .quad 0
Lcond_tab:
    .quad Lco_block, Lco_biome, Lco_loaded, Lco_dim, Lco_blocks, Lco_entity, Lco_items, Lco_slots, Lco_data
.text
Lcond:
    ENTER 192
    ldr x20, [x28, #CX_SRC]
    ldr x21, [x20, #CS_DIM]
    mov w0, #3
    bl Lwordat
    ADR x1, Lcond_names
    bl Lname_of
    tbnz w0, #31, Lco_hook
    ADR x9, Lcond_tab
    ldr x9, [x9, w0, uxtw #3]
    br x9
Lco_hook:                               ; score, predicate, function, stopwatch
    mov w3, #C_EXECUTE
    bl Lhook
    mov w1, #0
    LEAVE
Lco_data:
    mov w3, #C_EXECUTE
    bl Lhook
Lco_count:
    mov w1, #1
    LEAVE
Lco_bool:
    mov w1, #0
    LEAVE
Lco_block:
    G "pos"
    mov x1, sp
    mov x2, #0
    bl Lbpos_in
    mov w22, w0
    G "block"
    mov w1, w22
    mov x2, x21
    mov x3, sp
    bl Lbpred
    b Lco_bool
Lco_biome:
    G "pos"
    add x1, sp, #160
    mov x2, #0
    bl Lbpos_in
    QA0
    add x0, sp, #160
    add x1, sp, #QA_P
    bl Lstore_p
    OP K_BIOME, #0
    mov w22, w0
    G "biome"
    mov w1, w22
    bl Lrest_is
    b Lco_bool
Lco_loaded:
    G "pos"
    mov x1, sp
    bl Lbpos
    mov x0, x21
    mov x1, sp
    bl Lgetb
    cmn w0, #1
    cset w0, ne
    b Lco_bool
Lco_dim:
    G "dimension"
    bl Ldimarg
    mov x1, x21
    bl Lwis
    b Lco_bool
Lco_entity:
    G "entities"
    ldr x0, [x0, #AV_I]
    bl Lselect
    mov w0, w1
    b Lco_count
Lco_items:
    mov w0, #1
    b 1f
Lco_slots:
    mov w0, #0
1:  bl Lcount_slots
    b Lco_count
; the boxes begin..end and the one at destination are the same
Lco_blocks:
    G "start"
    add x1, sp, #160
    mov x2, #0
    bl Lbpos_in
    G "end"
    add x1, sp, #172
    mov x2, #0
    bl Lbpos_in
    add x0, sp, #160
    bl Lorder
    G "destination"
    mov x1, sp
    mov x2, #0
    bl Lbpos_in
    ldp w22, w23, [sp]                  ; from the first block to the other box
    ldr w24, [sp, #8]
    add x0, sp, #160
    bl Lvolume
    mov w9, #32768
    cmp x0, x9
    b.le 2f
    mov x19, x0
    M "commands.execute.blocks.toobig"
    MX #32768
    MX x19
    bl Lfailm
2:  ldp w9, w10, [sp, #160]
    ldr w11, [sp, #168]
    sub w22, w22, w9
    sub w23, w23, w10
    sub w24, w24, w11
    mov w0, #7
    bl Lwordat
    IS x0, "masked"
    mov w19, w0
    mov x27, #0                         ; counted
    ldr w26, [sp, #168]                 ; z
3:  ldr w25, [sp, #164]                 ; y
4:  ldr w9, [sp, #160]                  ; x
    str w9, [sp, #184]
5:  mov x1, x21
    ldr w2, [sp, #184]
    mov w3, w25
    mov w4, w26
    bl Lgetxyz
    str w0, [sp, #188]
    cbz w19, 6f
    cbz w0, 8f                          ; masked: plain air is not looked at. State 0 is minecraft:air
6:  mov x1, x21
    ldr w2, [sp, #184]
    add w2, w2, w22
    add w3, w25, w23
    add w4, w26, w24
    bl Lgetxyz
    ldr w9, [sp, #188]
    cmp w0, w9
    b.ne 9f
    tbnz w0, #31, 7f
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #7, 7f
    mov w0, #K_COPYBE
    bl Lhas
    cbz w0, 7f
    QA0                                 ; block entities must have the same data too
    mov x9, #3
    str x9, [sp, #QA_A]
    ldr w9, [sp, #184]
    scvtf d0, w9
    scvtf d1, w25
    scvtf d2, w26
    stp d0, d1, [sp, #QA_P]
    str d2, [sp, #QA_P + 16]
    add w9, w9, w22
    add w10, w25, w23
    add w11, w26, w24
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    stp d0, d1, [sp, #QA_X]
    str d2, [sp, #QA_X + 16]
    OP K_COPYBE, #0
    cbz x0, 9f
7:  add x27, x27, #1
8:  ldr w9, [sp, #184]
    ldr w10, [sp, #172]
    add w11, w9, #1
    str w11, [sp, #184]
    cmp w9, w10
    b.lt 5b
    ldr w9, [sp, #176]
    cmp w25, w9
    add w25, w25, #1
    b.lt 4b
    ldr w9, [sp, #180]
    cmp w26, w9
    add w26, w26, #1
    b.lt 3b
    mov x0, x27
    b Lco_count
9:  mov x0, #0
    b Lco_count
; Lorder(x0 i32[6]): two corners become lowest and highest
Lorder:
    mov w9, #3
1:  ldr w10, [x0]
    ldr w11, [x0, #12]
    cmp w10, w11
    csel w12, w10, w11, le
    csel w13, w11, w10, le
    str w13, [x0, #12]
    str w12, [x0], #4
    subs w9, w9, #1
    b.ne 1b
    ret
; Lvolume(x0 i32[6] in order) -> x0 blocks in it
Lvolume:
    mov x9, #1
    mov w10, #3
1:  ldrsw x11, [x0]
    ldrsw x12, [x0, #12]
    sub x11, x12, x11
    add x11, x11, #1
    mul x9, x9, x11
    add x0, x0, #4
    subs w10, w10, #1
    b.ne 1b
    mov x0, x9
    ret
; Lrest_is(x0 AV* of an id or #tag, w1 id) -> w0 1
Lrest_is:
    ldr w9, [x0, #AV_I]
    tbnz w9, #31, 1f
    cmp w9, w1
    cset w0, eq
    ret
1:  ldr w0, [x0, #AV_X]
    b _tag_has
; Lbpred(x0 AV* of a block predicate, w1 state, x2 dimension, x3 i32[3]) -> w0 1 when the block fits
Lbpred:
    ENTER 160
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    tbnz w20, #31, 8f
    mov w0, w20
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    ldr w9, [x19, #AV_I]
    ldr w0, [x19, #AV_Z]
    tbnz w9, #31, 1f
    cmp w0, w1
    b.ne 8f
    b 2f
1:  bl _tag_has
    cbz w0, 8f
2:  ldr x23, [x19, #AV_X]
3:  cbz x23, 4f
    mov w0, w20
    ldr x1, [x23, #KV_KEY]
    bl _st_get_str
    cbz x0, 8f
    ldr x1, [x23, #KV_VAL]
    bl _strcmp
    cbnz w0, 8f
    ldr x23, [x23, #KV_NEXT]
    b 3b
4:  ldr x24, [x19, #AV_Y]
    cbz x24, 7f
    QA0
    str x21, [sp, #QA_D]
    str x24, [sp, #QA_S]
    mov x0, x22
    add x1, sp, #QA_P
    bl Lstore_p
    OP K_BLOCKNBT, #0
    cbz x0, 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- the commands themselves. Each: -> x0 result
.section __DATA,__const
.p2align 3
Lx_tab:                                 ; by C_*. 0: KC_HOOK
    .quad 0, Lx_help, Lx_gamemode, Lx_defmode, Lx_give, Lx_tp_loc, Lx_tp_dest, Lx_tps_loc, Lx_tps_dest
    .quad Lx_time, Lx_time, Lx_time, Lx_time, Lx_time, Lx_time, Lx_time, Lx_time, Lx_time, Lx_qgame
    .quad Lx_weather, Lx_kill, Lx_eff_clear, Lx_eff_give, Lx_enchant, Lx_summon, Lx_setblock, Lx_fill
    .quad Lx_clone, Lx_xp, Lx_gamerule, Lx_difficulty, Lx_seed, Lx_version, Lx_spawnpoint, Lx_worldspawn, Lx_clear
    .quad Lx_locate, Lx_locate, Lx_locate, Lx_say, Lx_me, Lx_msg, Lx_list, Lx_tellraw, Lx_title, 0
    .quad Lx_damage, Lx_playsound, Lx_stopsound, Lx_particle, Lx_attr, Lx_attr, Lx_attr, Lx_attr, Lx_attr
    .quad Lx_attr, Lx_attr, Lx_tag_set, Lx_tag_set, Lx_tag_list, Lx_item, Lx_item_mod, Lx_loot, Lx_loot
    .quad Lx_loot, Lx_loot, 0
    .space 8*(C_RETURN - C_EXECUTE - 1)
    .quad Lx_return, Lx_retfail
    .space 8*(C_RAID - C_RETFAIL - 1)
.ifdef HARNESS
    .quad Lx_raid
.else
    .quad 0
.endif
    .space 8*(C_N - C_WB_GET)               ; the world border, dialogs, places
.if (. - Lx_tab) != 8*C_N
    .error "Lx_tab"
.endif
.text
; Lcmdid() -> w0 C_* of the running command
Lcmdid:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x9, [x28, #CX_AVC]
    ldr w0, [x9, #AV_NODE]
    bl Lnd
    ldrh w0, [x0, #ND_CMD]
    ldp x29, x30, [sp], #16
    ret
; Lline(x0 cstr): a line of plain text as feedback
Lline:
    PU
    mov x19, x0
    M "%s"
    MS x19
    bl Lok
    PO

; ---- help (help.rs): usage of every command, or of what comes after a given one
Lx_help:
    ENTER 2048
    mov w19, #0                         ; node
    CSTR x20, ""
    G "command"
    cbz x0, 3f
    ldr x20, [x0, #AV_I]
    ldp x21, x22, [x28, #CX_STR]
    ldr x23, [x28, #CX_CUR]
    str x20, [x28, #CX_STR]
    str x20, [x28, #CX_CUR]
    mov x0, x20
    bl _strlen
    add x9, x20, x0
    str x9, [x28, #CX_END]
    str wzr, [x28, #CX_VISITS]
    bl Lparse_all
    stp x21, x22, [x28, #CX_STR]
    str x23, [x28, #CX_CUR]
    str xzr, [x28, #CX_ERR]
    ldr x9, [x0, #PQ_LAST]
    cbnz x9, 1f
    FAIL "commands.help.failed"
1:  mov x10, x9                         ; the last node of the first context
2:  ldr w11, [x9, #AV_CTX]
    ldr x9, [x9, #AV_PREV]
    cbz x9, 21f
    cmp w11, #0
    csel x10, x9, x10, ne
    b 2b
21: ldr w19, [x10, #AV_NODE]
    CSTR x1, " "
    mov x0, x20
    bl Lcat
    mov x20, x0
3:  CSTR x0, "/"
    mov x1, x20
    bl Lcat
    mov x20, x0                         ; what each line begins with
    mov w0, w19
    bl Lnd
    ldrh w9, [x0, #ND_CMD]
    cmp w9, #0
    cset w21, ne
    ldrh w22, [x0, #ND_CHILD]
    mov w23, #0
4:  cbz w22, 6f
    mov w0, w22
    bl Lnd
    ldrb w9, [x0, #ND_PERM]
    ldrh w24, [x0, #ND_NEXT]
    ldr w5, [x28, #CX_LEVEL]
    cmp w9, w5
    b.hi 5f
    mov x0, x28
    mov w1, w22
    mov w2, w21
    mov x3, sp
    mov x4, #2048
    bl _cmd_usage
    mov x0, x20
    mov x1, sp
    bl Lcat
    bl Lline
    add w23, w23, #1
5:  mov w22, w24
    b 4b
6:  mov w0, w23
    LEAVE

; ---- gamemode
Lx_gamemode:
    ENTER 160
    G "gamemode"
    ldr w19, [x0, #AV_I]
    ADR x9, Lgm_keys
    ldr x20, [x9, w19, uxtw #3]
    ENTS "target", 1
    mov x21, x0
    mov w22, w1
    mov w23, #0
1:  cbz w22, 9f
    sub w22, w22, #1
    ldr x24, [x21], #16
    QA0
    str x19, [sp, #QA_A]
    OP K_MODE, x24
    cbz w0, 1b                          ; was in it already
    add w23, w23, #1
    ldr x9, [x28, #CX_SRC]
    ldr x9, [x9, #CS_ENT]
    cmp x9, x24
    b.ne 2f
    M "commands.gamemode.success.self"
    MK x20
    bl Lok
    b 1b
2:  mov w0, #R_FEED
    bl Lrule
    cbz w0, 3f
    M "gameMode.changed"
    MK x20
    mov x1, x24
    ldr x2, [x28, #CX_MSG]
    mov w3, #SAY_TO
    bl Lsay
3:  M "commands.gamemode.success.other"
    ME x24
    MK x20
    bl Lok
    b 1b
9:  mov w0, w23
    LEAVE
Lx_defmode:
    ENTER 160
    QA0
    G "gamemode"
    ldr w19, [x0, #AV_I]
    str x19, [sp, #QA_A]
    OP K_DEFMODE, #0
    mov x20, x0
    M "commands.defaultgamemode.success"
    ADR x9, Lgm_keys
    ldr x21, [x9, w19, uxtw #3]
    MK x21
    bl Lok
    mov x0, x20
    LEAVE

; ---- difficulty (difficulty.rs)
.section __DATA,__const
.p2align 3
Ldf_names:
    PS "peaceful"
    PS "easy"
    PS "normal"
    PS "hard"
    .quad 0
Ldf_keys:
    PS "options.difficulty.peaceful"
    PS "options.difficulty.easy"
    PS "options.difficulty.normal"
    PS "options.difficulty.hard"
.text
Lx_difficulty:
    ENTER 160
    QA0
    mov w0, #2
    bl Lwordat
    ADR x1, Ldf_names
    bl Lname_of
    sxtw x19, w0
    str x19, [sp, #QA_A]
    OP K_DIFFICULTY, #0
    mov w20, w0
    ADR x21, Ldf_keys
    tbz w19, #31, 1f
    M "commands.difficulty.query"
    ldr x21, [x21, w20, uxtw #3]
    MK x21
    bl Lok
    mov w0, w20
    LEAVE
1:  ldr x21, [x21, x19, lsl #3]
    tbz w20, #31, 2f
    M "commands.difficulty.failure"
    MK x21
    bl Lfailm
2:  M "commands.difficulty.success"
    MK x21
    bl Lok
    mov x0, #0
    LEAVE

; ---- items
; Litem_key(w0 item) -> x0 translation key
Litem_key:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _item_rec
    ldr w0, [x0, #IT_LANGKEY]
    bl _pack_str
    ldp x29, x30, [sp], #16
    ret
; Litem_disp(w0 item) -> x0 KM* "[name]" (ItemStack.getDisplayName, without a name of the stack's own)
Litem_disp:
    PU
    bl Litem_key
    mov x19, x0
    ldr x20, [x28, #CX_MSG]
    M "chat.square_brackets"
    mov x21, x0
    MK x19
    str x20, [x28, #CX_MSG]
    mov x0, x21
    PO
Lx_give:
    ENTER 160
    G "item"
    ldr w19, [x0, #AV_I]
    ldr x20, [x0, #AV_P]
    GI x21, "count", 1
    ENTS "targets", 1
    mov x22, x0
    mov w23, w1
    mov w0, w19
    bl _item_rec
    ldrh w9, [x0, #IT_MAXSTACK]
    mov w10, #100
    mul w24, w9, w10
    mov w0, w19
    bl Litem_disp
    mov x25, x0
    cmp w21, w24
    b.le 1f
    M "commands.give.failed.toomanyitems"
    MI w24
    MM x25
    bl Lfailm
1:  cbz w19, 3f                         ; air: nothing to give, but said all the same
    mov x26, x22
    mov w27, w23
2:  QA0
    sxtw x9, w21
    stp x19, x9, [sp, #QA_A]
    str x20, [sp, #QA_S]
    ldr x24, [x26], #16
    OP K_GIVE, x24
    subs w27, w27, #1
    b.ne 2b
3:  M2 w23, "commands.give.success"
    MI w21
    MM x25
    mov x0, x22
    mov w1, w23
    bl Mwho
    bl Lok
    mov w0, w23
    LEAVE
Lx_clear:
    ENTER 160
    ENTS "targets", 1
    mov x21, x0
    mov w22, w1
    GI x23, "maxCount", -1
    mov x19, #0                         ; how many items
    mov w20, #0                         ; players who had some
    mov x24, x21
    mov w25, w22
1:  QA0
    G "item"
    mov x9, #-1
    mov x10, #-1
    mov x11, #0
    cbz x0, 2f
    ldp x9, x11, [x0, #AV_I]
    ldr x10, [x0, #AV_X]
2:  stp x9, x23, [sp, #QA_A]
    str x10, [sp, #QA_C]
    str x11, [sp, #QA_S]
    ldr x26, [x24], #16
    OP K_CLEAR, x26
    cbz w0, 3f
    add w19, w19, w0
    add w20, w20, #1
    mov x27, x26
3:  subs w25, w25, #1
    b.ne 1b
    cbnz w19, 5f
    cmp w22, #1
    b.ne 4f
    M "clear.failed.single"
    ldr x21, [x21]
    ME x21
    bl Lfailm
4:  M "clear.failed.multiple"
    MI w22
    bl Lfailm
5:  cbnz w23, 6f
    M2 w20, "commands.clear.test"
    b 7f
6:  M2 w20, "commands.clear.success"
7:  MI w19
    cmp w20, #1
    b.ne 8f
    ME x27
    b 9f
8:  MI w20
9:  bl Lok
    mov w0, w19
    LEAVE

; ---- teleport
; Linworld(x0 f64[3]) -> w0 1 when x, z are in +-30,000,000 and y in +-20,000,000, the upper end out
Linworld:
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    MOV32 w9, 30000000
    scvtf d3, w9
    fneg d4, d3
    MOV32 w9, 20000000
    scvtf d5, w9
    fneg d6, d5
    fcmp d0, d4
    fccmp d2, d4, #0, ge
    fccmp d1, d6, #0, ge
    b.lt 1f
    fcmp d0, d3
    b.pl 1f
    fcmp d2, d3
    b.pl 1f
    fcmp d1, d5
    b.pl 1f
    mov w0, #1
    ret
1:  mov w0, #0
    ret
Lx_tp_loc:
Lx_tp_dest:
Lx_tps_loc:
Lx_tps_dest:
    ENTER KE_SIZE + QA_SIZE + 64        ; QA, KE behind it, then f64[3] place, f64[3] looked at
.set TP_KE, QA_SIZE
.set TP_P, QA_SIZE + KE_SIZE
.set TP_L, TP_P + 24
    bl Lcmdid
    mov w27, w0
    cmp w0, #C_TPS_LOC
    b.hs 1f
    mov w0, #0
    bl Lsrc
    mov x19, x0
    mov x0, #16
    bl Lal
    str x19, [x0]
    mov w1, #1
    b 2f
1:  ENTS "targets", 0
2:  mov x19, x0
    mov w20, w1
    cmp w27, #C_TP_DEST
    ccmp w27, #C_TPS_DEST, #4, ne
    b.ne Ltp_place
    ; to an entity: its place, dimension and rotation
    ENTS "destination", 0
    ldr x21, [x0]
    mov x0, x21
    bl Lname
    mov x23, x1                         ; names as they are before anybody moves
    mov w24, w2
    ldr x0, [x19]
    bl Lname
    mov x25, x1
    mov w26, w2
    mov x0, x21
    add x1, sp, #TP_KE
    bl Lview
    ldr s0, [sp, #TP_KE + KE_YAW]
    bl Lwrapf
    str s0, [sp, #TP_KE + KE_YAW]
    ldr s0, [sp, #TP_KE + KE_PITCH]
    bl Lwrapf
    str s0, [sp, #TP_KE + KE_PITCH]
    mov w22, w20
3:  QA0
    mov x9, #1
    str x9, [sp, #QA_A]
    ldp x9, x10, [sp, #TP_KE + KE_X]
    ldr x11, [sp, #TP_KE + KE_Z]
    stp x9, x10, [sp, #QA_P]
    str x11, [sp, #QA_P + 16]
    ldr x9, [sp, #TP_KE + KE_YAW]
    str x9, [sp, #QA_F]
    ldr x9, [sp, #TP_KE + KE_DIM]
    str x9, [sp, #QA_D]
    ldr x21, [x19], #16
    OP K_TP, x21
    subs w22, w22, #1
    b.ne 3b
    M2 w20, "commands.teleport.success.entity"
    cmp w20, #1
    b.ne 4f
    mov x1, x25
    mov w2, w26
    bl Marg
    b 5f
4:  MI w20
5:  mov x1, x23
    mov w2, w24
    bl Marg
    bl Lok
    mov w0, w20
    LEAVE
Ltp_place:
    G "location"
    mov x21, x0
    add x1, sp, #TP_P
    bl Lpos
    add x0, sp, #TP_P
    bl Linworld
    cbnz w0, 1f
    FAIL "commands.teleport.invalidPosition"
1:  ldr w21, [x21, #AV_F]               ; relative axes keep their speed
    tst w21, #8
    mov w9, #7
    csel w21, w9, w21, ne
    G "rotation"
    mov x22, x0
    mov w23, #0                         ; 1 = looks at TP_L
    G "facingLocation"
    cbz x0, 2f
    add x1, sp, #TP_L
    bl Lpos
    mov w23, #1
2:  G "facingEntity"
    cbz x0, 3f
    mov w1, #0
    bl Lents
    ldr x0, [x0]
    add x1, sp, #TP_KE
    bl Lview
    GI x24, "facingAnchor", 0
    ldp d0, d1, [sp, #TP_KE + KE_X]
    ldr d2, [sp, #TP_KE + KE_Z]
    cbz w24, 21f
    ldr s3, [sp, #TP_KE + KE_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
21: stp d0, d1, [sp, #TP_L]
    str d2, [sp, #TP_L + 16]
    mov w23, #1
3:  ldr x0, [x19]
    bl Lname
    mov x25, x1
    mov w26, w2
    mov w24, w20
4:  QA0
    ldr x27, [x19], #16
    mov x0, x27
    add x1, sp, #TP_KE
    bl Lview
    str x21, [sp, #QA_B]
    ldp d0, d1, [sp, #TP_P]
    ldr d2, [sp, #TP_P + 16]
    stp d0, d1, [sp, #QA_P]
    str d2, [sp, #QA_P + 16]
    cbz w23, 6f
    ldr x9, [x28, #CX_SRC]              ; from the feet, or the eyes with "anchored eyes"
    ldr w9, [x9, #CS_EYES]
    cbz w9, 5f
    ldr s3, [sp, #TP_KE + KE_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
5:  add x0, sp, #TP_L
    bl Llook
    b 9f
6:  cbz x22, 10f
    mov x0, x22
    bl Lrot
    stp s0, s1, [sp, #QA_F]
    ldr w9, [x22, #AV_F]
    str w9, [sp, #TP_KE + KE_TYPE]
    tbz w9, #0, 7f
    ldr s1, [sp, #TP_KE + KE_YAW]
    fsub s0, s0, s1
7:  bl Lwrapf
    ldr w9, [sp, #TP_KE + KE_TYPE]
    tbz w9, #0, 71f
    ldr s1, [sp, #TP_KE + KE_YAW]
    fadd s0, s1, s0
71: ldr s2, [sp, #QA_F + 4]
    str s0, [sp, #QA_F]
    fmov s0, s2
    tbz w9, #1, 8f
    ldr s1, [sp, #TP_KE + KE_PITCH]
    fsub s0, s0, s1
8:  bl Lwrapf
    fmov s1, s0
    ldr w9, [sp, #TP_KE + KE_TYPE]
    tbz w9, #1, 81f
    ldr s2, [sp, #TP_KE + KE_PITCH]
    fadd s1, s2, s1
81: ldr s0, [sp, #QA_F]
9:  stp s0, s1, [sp, #QA_F]
    mov x9, #1
    str x9, [sp, #QA_A]
10: OP K_TP, x27
    subs w24, w24, #1
    b.ne 4b
    M2 w20, "commands.teleport.success.location"
    cmp w20, #1
    b.ne 11f
    mov x1, x25
    mov w2, w26
    bl Marg
    b 12f
11: MI w20
12:
.irp i, 0, 8, 16
    ldr x1, [sp, #TP_P + \i]
    mov w2, #A_FIX6
    bl Marg
.endr
    bl Lok
    mov w0, w20
    LEAVE

; ---- kill, summon
Lx_kill:
    ENTER 160
    ENTS "targets", 0
    mov x19, x0
    mov w20, w1
    M2 w20, "commands.kill.success"
    mov x21, x0
    mov x0, x19
    mov w1, w20
    bl Mwho                             ; the name while it lives
    mov w22, w20
1:  QA0
    ldr x23, [x19], #16
    OP K_KILL, x23
    subs w22, w22, #1
    b.ne 1b
    str x21, [x28, #CX_MSG]
    bl Lok
    mov w0, w20
    LEAVE
; Lsummon(w0 type, x1 f64[3], x2 NBT text or NULL, w3 1 = for "execute summon") -> x0 the new entity (summon.rs)
Lsummon:
    ENTER 160
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov w23, w3
    mov w0, #SEC_ENTTYPES
    mov x1, sp
    bl _pack_sec
    mov w9, #ET_SIZE
    umaddl x9, w19, w9, x0
    ldrb w10, [x9, #ET_FLAGS]
    tbnz w10, #1, 1f
    ldr w0, [x9, #ET_NAME]
    bl _pack_str
    mov x22, x0
    M "entity.not_summonable"
    MS x22
    bl Lfailm
1:  mov x0, x20
    bl Linworld
    cbnz w0, 2f
    FAIL "commands.summon.invalidPosition"
2:  QA0
    str x19, [sp, #QA_A]
    str x23, [sp, #QA_B]
    str x21, [sp, #QA_S]
    ldp x9, x10, [x20]
    ldr x11, [x20, #16]
    stp x9, x10, [sp, #QA_P]
    str x11, [sp, #QA_P + 16]
    OP K_SPAWN, #0
    cbz x0, 3f
    cmn x0, #1
    b.eq 4f
    cmn x0, #2
    b.eq 5f
    LEAVE
3:  FAIL "commands.summon.failed"
4:  FAIL "commands.summon.failed.uuid"
5:  FAIL "commands.summon.failed.peaceful"
Lx_summon:
    ENTER 32
    G "pos"
    ldr x9, [x28, #CX_SRC]
    ldp x10, x11, [x9, #CS_X]
    ldr x12, [x9, #CS_Z]
    stp x10, x11, [sp]
    str x12, [sp, #16]
    cbz x0, 1f
    mov x1, sp
    bl Lpos
1:  GI x19, "nbt", 0
    G "entity"
    ldr w0, [x0, #AV_I]
    mov x1, sp
    mov x2, x19
    mov w3, #0
    bl Lsummon
    mov x20, x0
    M "commands.summon.success"
    ME x20
    bl Lok
    mov x0, #1
    LEAVE

; ---- time (time.rs), weather
Lx_time:
    ENTER 160
    bl Lcmdid
    mov w19, w0
    G "clock"
    cbz x0, 1f
    ldr x20, [x0, #AV_P]
    b 2f
1:  QA0
    mov x9, #CLK_DEFAULT
    str x9, [sp, #QA_A]
    OP K_CLOCK, #0
    mov x20, x0
    cbnz x0, 2f
    M "commands.time.no_default_clock"
    ldr x9, [x28, #CX_SRC]
    ldr x21, [x9, #CS_DIM]
    MS x21
    bl Lfailm
2:  mov x22, #0
    mov x23, #0
    movi d8, #0
    mov x0, #CLK_GET
    bl Lclk
    mov x21, x0                         ; the clock's ticks
    sub w9, w19, #C_TIME_SET
    ADR x10, Ltime_tab
    ldr x10, [x10, w9, uxtw #3]
    br x10
.section __DATA,__const
.p2align 3
Ltime_tab:
    .quad Ltm_set, Ltm_mark, Ltm_add, Ltm_pause, Ltm_resume, Ltm_rate, Ltm_query, Ltm_line, Ltm_line
.text
; Lclk(x0 CLK_*, x22 QA_B, x23 QA_T or for CLK_SET QA_C, d8 QA_V; x20 clock) -> x0. The QA is the caller's, at its sp
Lclk:
    mov x3, x0
    mov x24, sp
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x24
    bl Lqa0
    stp x3, x22, [x24, #QA_A]
    str x20, [x24, #QA_S]
    cmp x3, #CLK_SET
    csel x9, x23, xzr, eq
    csel x10, xzr, x23, eq
    str x9, [x24, #QA_C]
    str x10, [x24, #QA_T]
    str d8, [x24, #QA_V]
    mov w0, #K_CLOCK
    mov x1, #0
    mov x2, x24
    bl Lop
    ldp x29, x30, [sp], #16
    ret
; Lmod31(x0) -> x0 as a result: the remainder by 2^31 - 1
Lmod31:
    mov x9, #0x7fffffff
    sdiv x10, x0, x9
    msub x0, x10, x9, x0
    ret
Ltm_set:
    G "time"
    ldrsw x22, [x0, #AV_I]
    cmp x21, x22
    b.ne 1f
    M "commands.time.set.already_at_time"
    MS x20
    MX x22
    bl Lfailm
1:  mov x23, #1                         ; the part of a tick that has gone by goes too
    mov x0, #CLK_SET
    bl Lclk
    M "commands.time.set.absolute"
    MS x20
    MX x22
    bl Lok
    sxtw x0, w22
    LEAVE
Ltm_mark:
    G "timemarker"
    ldr x25, [x0, #AV_I]
    mov x23, x25
    mov x22, x21
    mov x0, #CLK_MARKER
    bl Lclk
    mov x26, x0
    ldr x27, [sp, #QA_C]                ; 1 = it is that time now
    tbz x0, #63, 1f
    M "commands.time.no_time_marker_found"
    MS x25
    MS x20
    bl Lfailm
1:  cbz x27, 2f
    M "commands.time.set.already_at_time_marker"
    MS x20
    MS x25
    bl Lfailm
2:  mov x22, x26
    mov x23, #1
    mov x0, #CLK_SET
    bl Lclk
    M "commands.time.set.time_marker"
    MS x20
    MS x25
    bl Lok
    mov x0, #CLK_GET
    bl Lclk
    bl Lmod31
    LEAVE
Ltm_add:
    G "time"
    ldrsw x9, [x0, #AV_I]
    adds x22, x21, x9
    csel x22, x22, xzr, pl
    mov x23, #0
    mov x0, #CLK_SET
    bl Lclk
    mov x0, #CLK_GET
    bl Lclk
    mov x25, x0
    M "commands.time.set.absolute"
    MS x20
    MX x25
    bl Lok
    mov x0, x25
    bl Lmod31
    LEAVE
Ltm_pause:
    mov x22, #1
    b 1f
Ltm_resume:
    mov x22, #0
1:  mov x0, #CLK_PAUSE
    bl Lclk
    cbnz x0, 3f
    cbz x22, 2f
    M "commands.time.pause.already_paused"
    MS x20
    bl Lfailm
2:  M "commands.time.pause.already_running"
    MS x20
    bl Lfailm
3:  CSTR x0, "commands.time.pause"
    CSTR x1, "commands.time.resume"
    cmp x22, #0
    csel x0, x0, x1, ne
    bl Lmsg
    MS x20
    bl Lok
    mov x0, #1
    LEAVE
Ltm_rate:
    G "rate"
    ldr d8, [x0, #AV_I]
    mov x0, #CLK_RATE
    bl Lclk
    mov x25, x0
    fcvt s8, d8
    cbnz x25, 1f
    M "commands.time.rate.already_same"
    b 2f
1:  M "commands.time.rate"
2:  MS x20
    MF s8
    cbnz x25, 3f
    bl Lfailm
3:  bl Lok
    mov x0, #1
    LEAVE
Ltm_query:
    M "commands.time.query.absolute"
    MS x20
    MX x21
    bl Lok
    mov x0, x21
    bl Lmod31
    LEAVE
Ltm_line:
    G "timeline"
    ldr x23, [x0, #AV_P]
    mov x0, #CLK_PERIOD
    bl Lclk
    mov x25, x0
    tbz x0, #63, 1f
    M "commands.time.wrong_timeline_for_clock"
    MS x23
    MS x20
    bl Lfailm
1:  mov x26, #0                         ; repetitions
    mov x27, x21
    cbz x25, 2f
    sdiv x26, x21, x25
    msub x27, x26, x25, x21
    cmp x27, #0
    add x9, x27, x25
    csel x27, x9, x27, lt
2:  cmp w19, #C_TIME_QREP
    b.eq 3f
    M "commands.time.query.timeline"
    MS x23
    MX x27
    bl Lok
    mov x0, x27
    bl Lmod31
    LEAVE
3:  M "commands.time.query.timeline.repetitions"
    MS x23
    MX x26
    bl Lok
    sxtw x0, w26
    LEAVE
Lx_qgame:
    ENTER 160
    QA0
    OP K_GAMETIME, #0
    mov x19, x0
    M "commands.time.query.gametime"
    MX x19
    bl Lok
    mov x0, x19
    bl Lmod31
    LEAVE
.section __DATA,__const
.p2align 3
Lwx_names:
    PS "clear"
    PS "rain"
    PS "thunder"
    .quad 0
Lwx_ticks:                              ; lowest, highest when no duration is given (weather.rs)
    .long 12000, 180000, 12000, 24000, 3600, 15600
Lwx_keys:
    PS "commands.weather.set.clear"
    PS "commands.weather.set.rain"
    PS "commands.weather.set.thunder"
.text
Lx_weather:
    ENTER 160
    QA0
    mov w0, #2
    bl Lwordat
    ADR x1, Lwx_names
    bl Lname_of
    mov w19, w0
    G "duration"
    mov x20, #-1                        ; result without one
    cbz x0, 1f
    ldrsw x20, [x0, #AV_I]
    mov x21, x20
    b 2f
1:  ADR x9, Lwx_ticks
    add x9, x9, w19, uxtw #3
    ldp w21, w10, [x9]
    sub w0, w10, w21
    add w0, w0, #1
    bl _arc4random_uniform
    add w21, w21, w0
2:  stp x19, x21, [sp, #QA_A]
    OP K_WEATHER, #0
    ADR x9, Lwx_keys
    ldr x0, [x9, w19, uxtw #3]
    bl Lmsg
    bl Lok
    mov x0, x20
    LEAVE

; ---- blocks
; Lsetb(x1 dimension, w2-w4, w5 state, x6 NBT, w7 BM_*) -> w0 1 changed
Lsetb:
    ldr x9, [x28, #CX_CB]
    ldr x0, [x9, #KC_USER]
    ldr x9, [x9, #KC_SET]
    cbz x9, Lnofn
    br x9
Lcanset:
    ldr x9, [x28, #CX_CB]
    ldr x10, [x9, #KC_SET]
    cbz x10, Lnofn
    ldr x10, [x9, #KC_GET]
    cbz x10, Lnofn
    ret
; Lisair(w0 state) -> w0 1
Lisair:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_rec
    ldr w0, [x0, #ST_FLAGS]
    ubfx w0, w0, #11, #1
    ldp x29, x30, [sp], #16
    ret
; Lupdate(x0 dimension, x1 i32 {x, y, z, old state}): its neighbours hear of the new block, if the game cares
Lupdate:
    PU 144
    mov x19, x0
    mov x20, x1
    mov w0, #K_UPDATE
    bl Lhas
    cbz w0, 1f
    QA0
    str x19, [sp, #QA_D]
    ldrsw x9, [x20, #12]
    str x9, [sp, #QA_A]
    mov x0, x20
    add x1, sp, #QA_P
    bl Lstore_p
    OP K_UPDATE, #0
1:  PO
Lx_setblock:
    ENTER 32
    bl Lcanset
    ldr x9, [x28, #CX_SRC]
    ldr x19, [x9, #CS_DIM]
    G "pos"
    mov x1, sp
    mov x2, #0
    bl Lbpos_in
    str w0, [sp, #12]
    G "block"
    ldr w20, [x0, #AV_I]
    ldr x21, [x0, #AV_Y]
    mov w0, #4
    bl Lwordat
    mov x22, x0
    IS x22, "keep"
    cbz w0, 1f
    ldr w0, [sp, #12]
    bl Lisair
    cbz w0, Lsb_no
1:  IS x22, "strict"
    mov w23, w0
    IS x22, "destroy"
    cbz w0, 2f
    ldr w0, [sp, #12]
    bl Lisair
    cbnz w0, 2f
    mov x1, x19                         ; break it first
    ldp w2, w3, [sp]
    ldr w4, [sp, #8]
    mov w5, #0
    mov x6, #0
    mov w7, #BM_DESTROY
    bl Lsetb
    mov w0, w20
    bl Lisair
    cbz w0, 2f
    mov x0, x19
    mov x1, sp
    bl Lgetb
    bl Lisair
    cbnz w0, 4f
2:  mov x1, x19
    ldp w2, w3, [sp]
    ldr w4, [sp, #8]
    mov w5, w20
    mov x6, x21
    cmp w23, #0
    mov w7, #BM_STRICT
    csel w7, w7, wzr, ne
    bl Lsetb
    cbz w0, Lsb_no
    cbnz w23, 4f
    mov x0, x19
    mov x1, sp
    bl Lupdate
4:  M "commands.setblock.success"
    bl Marg_xyz
    bl Lok
    mov x0, #1
    LEAVE
Lsb_no:
    FAIL "commands.setblock.failed"
; the i32[3] at the caller's sp as three arguments
Marg_xyz:
    mov x3, sp
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldrsw x1, [x3]
    bl Marg_i
    ldrsw x1, [x3, #4]
    bl Marg_i
    ldrsw x1, [x3, #8]
    bl Marg_i
    ldp x29, x30, [sp], #16
    ret
; Lmaxblocks(x0 how many blocks, x1 key of the error): refuses more than the rule allows
Lmaxblocks:
    PU
    mov x19, x0
    mov x20, x1
    mov w0, #R_BLOCKS
    bl Lrule
    cmp w0, #1
    csinc w21, w0, wzr, gt
    cmp x19, w21, sxtw
    b.gt 1f
    PO
1:  mov x0, x20
    bl Lmsg
    MI w21
    MX x19
    bl Lfailm
; the blocks that changed, 16 bytes each, are kept outside the arena, which a high limit could fill
Lx_fill:
    ENTER 96
.set FL_BOX, 0                          ; i32 lo xyz, hi xyz
.set FL_AT, 32                          ; i32 x y z, state there before
.set FL_DIM, 48
.set FL_LIST, 56
.set FL_N, 64
.set FL_COUNT, 68
.set FL_FILTER, 72
    bl Lcanset
    ldr x9, [x28, #CX_SRC]
    ldr x9, [x9, #CS_DIM]
    str x9, [sp, #FL_DIM]
    stp xzr, xzr, [sp, #FL_LIST]
    G "from"
    mov x1, sp
    mov x2, #0
    bl Lbpos_in
    G "to"
    add x1, sp, #12
    mov x2, #0
    bl Lbpos_in
    mov x0, sp
    bl Lorder
    mov x0, sp
    bl Lvolume
    mov x19, x0
    CSTR x1, "commands.fill.toobig"
    bl Lmaxblocks
    G "filter"
    str x0, [sp, #FL_FILTER]
    G "block"
    ldr w20, [x0, #AV_I]
    ldr x21, [x0, #AV_Y]
    mov w22, #0                         ; bits: 1 hollow 2 outline 4 destroy 8 strict 16 keep
.irp w, hollow, outline, destroy, strict, keep
    G "\w"
    lsr w22, w22, #1
    cbz x0, 1f
    orr w22, w22, #16
1:
.endr
    tst w22, #8
    b.ne 2f
    mov w0, #K_UPDATE
    bl Lhas
    cbz w0, 2f
    lsl x0, x19, #4
    bl _malloc
    str x0, [sp, #FL_LIST]
2:  ldr w23, [sp, #FL_BOX + 4]          ; y, z, x
3:  ldr w24, [sp, #FL_BOX + 8]
4:  ldr w25, [sp, #FL_BOX]
5:  stp w25, w23, [sp, #FL_AT]
    str w24, [sp, #FL_AT + 8]
    ldr x0, [sp, #FL_DIM]
    add x1, sp, #FL_AT
    bl Lgetb
    tbnz w0, #31, 9f
    str w0, [sp, #FL_AT + 12]
    mov w26, w0
    tbz w22, #4, 6f
    bl Lisair
    cbz w0, 9f
6:  cmp w26, w20                        ; it is that block already
    b.ne 7f
    tst w22, #7
    b.ne 7f
    cbz x21, 9f
7:  ldr x0, [sp, #FL_FILTER]
    cbz x0, 71f
    mov w1, w26
    ldr x2, [sp, #FL_DIM]
    add x3, sp, #FL_AT
    bl Lbpred
    cbz w0, 9f
71: mov w27, #0                         ; something happened here
    tbz w22, #2, 72f
    mov w0, w26
    bl Lisair
    cbnz w0, 72f
    mov w5, #0
    mov x6, #0
    mov w7, #BM_DESTROY
    bl Lfl_set
    mov w27, #1
72: mov w19, w20
    mov x6, x21
    tst w22, #3
    b.eq 74f
    ldp w9, w10, [sp, #FL_BOX]
    ldp w11, w12, [sp, #FL_BOX + 8]
    ldp w13, w14, [sp, #FL_BOX + 16]
    cmp w25, w9
    ccmp w25, w12, #4, ne
    ccmp w23, w10, #4, ne
    ccmp w23, w13, #4, ne
    ccmp w24, w11, #4, ne
    ccmp w24, w14, #4, ne
    b.eq 74f                            ; at the edge
    tbz w22, #1, 73f
    cbz w27, 9f                         ; outline leaves the inside alone
    b 8f
73: mov w19, #0                         ; hollow empties it
    mov x6, #0
74: mov w5, w19
    tst w22, #8
    mov w7, #BM_STRICT
    csel w7, w7, wzr, ne
    bl Lfl_set
    orr w27, w27, w0
    cbz w0, 8f
    ldr x9, [sp, #FL_LIST]
    cbz x9, 8f
    ldr w10, [sp, #FL_N]
    add x9, x9, w10, uxtw #4
    ldr q0, [sp, #FL_AT]
    str q0, [x9]
    add w10, w10, #1
    str w10, [sp, #FL_N]
8:  cbz w27, 9f
    ldr w9, [sp, #FL_COUNT]
    add w9, w9, #1
    str w9, [sp, #FL_COUNT]
9:  ldr w9, [sp, #FL_BOX + 12]
    cmp w25, w9
    add w25, w25, #1
    b.lt 5b
    ldr w9, [sp, #FL_BOX + 20]
    cmp w24, w9
    add w24, w24, #1
    b.lt 4b
    ldr w9, [sp, #FL_BOX + 16]
    cmp w23, w9
    add w23, w23, #1
    b.lt 3b
    ldr x19, [sp, #FL_LIST]
    cbz x19, 11f
    ldr w20, [sp, #FL_N]
    mov x21, x19
10: cbz w20, 101f
    ldr x0, [sp, #FL_DIM]
    mov x1, x21
    bl Lupdate
    add x21, x21, #16
    sub w20, w20, #1
    b 10b
101:mov x0, x19
    bl _free
11: ldr w19, [sp, #FL_COUNT]
    cbnz w19, 12f
    FAIL "commands.fill.failed"
12: M "commands.fill.success"
    MI w19
    bl Lok
    mov w0, w19
    LEAVE
Lfl_set:                                ; w5-w7 at FL_AT of the caller's frame
    ldr x1, [sp, #FL_DIM]
    ldp w2, w3, [sp, #FL_AT]
    ldr w4, [sp, #FL_AT + 8]
    b Lsetb

; clone (clone.rs). CB: one block that is copied
.set CB_FROM, 0                         ; i32 xyz
.set CB_STATE, 12
.set CB_TO, 16                          ; i32 xyz
.set CB_OLD, 28                         ; state that was there
.set CB_KIND, 32                        ; 0 solid, 1 block entity, 2 other
.set CB_SIZE, 36
Lx_clone:
    ENTER 128
.set CL_BOX, 0                          ; i32 lo xyz, hi xyz
.set CL_DEST, 24                        ; i32 lo xyz, hi xyz
.set CL_FD, 48                          ; dimensions
.set CL_TD, 56
.set CL_LIST, 64
.set CL_FILTER, 72
.set CL_AT, 80
    bl Lcanset
    G "sourceDimension"
    bl Lcl_dim
    str x0, [sp, #CL_FD]
    G "targetDimension"
    bl Lcl_dim
    str x0, [sp, #CL_TD]
    G "begin"
    mov x1, sp
    ldr x2, [sp, #CL_FD]
    bl Lbpos_in
    G "end"
    add x1, sp, #12
    ldr x2, [sp, #CL_FD]
    bl Lbpos_in
    G "destination"
    add x1, sp, #CL_DEST
    ldr x2, [sp, #CL_TD]
    bl Lbpos_in
    mov x0, sp
    bl Lorder
    ; the box it goes to; do they overlap?
    mov w9, #0
    mov w10, #1
    mov x11, sp
1:  ldr w12, [x11]
    ldr w13, [x11, #12]
    ldr w14, [x11, #CL_DEST]
    sub w15, w13, w12
    add w15, w14, w15
    str w15, [x11, #CL_DEST + 12]
    cmp w14, w13
    ccmp w15, w12, #8, le
    csel w10, w10, wzr, ge
    add x11, x11, #4
    add w9, w9, #1
    cmp w9, #3
    b.lo 1b
    mov w19, w10
    G "move"
    cmp x0, #0
    cset w20, ne                        ; 1 move, 2 strict, 4 masked
    G "force"
    orr x0, x0, x20
    cbnz x0, 2f
    cbz w19, 2f
    ldp x0, x1, [sp, #CL_FD]
    bl _strcmp
    cbnz w0, 2f
    FAIL "commands.clone.overlap"
2:  G "strict"
    cbz x0, 21f
    orr w20, w20, #2
21: G "masked"
    cbz x0, 22f
    orr w20, w20, #4
22: G "filter"
    str x0, [sp, #CL_FILTER]
    mov x0, sp
    bl Lvolume
    mov x19, x0
    CSTR x1, "commands.clone.toobig"
    bl Lmaxblocks
    ; every column of both boxes has to be loaded
    ldr x0, [sp, #CL_FD]
    mov x1, sp
    bl Lbox_loaded
    ldr x0, [sp, #CL_TD]
    add x1, sp, #CL_DEST
    bl Lbox_loaded
    mov w9, #CB_SIZE
    umull x0, w19, w9
    bl _malloc
    mov x21, x0
    str x0, [sp, #CL_LIST]
    mov w22, #0                         ; how many
    ldr w25, [sp, #CL_BOX + 8]          ; z, y, x
3:  ldr w24, [sp, #CL_BOX + 4]
4:  ldr w23, [sp, #CL_BOX]
5:  stp w23, w24, [sp, #CL_AT]
    str w25, [sp, #CL_AT + 8]
    ldr x0, [sp, #CL_FD]
    add x1, sp, #CL_AT
    bl Lgetb
    tbnz w0, #31, 9f
    mov w26, w0
    tbz w20, #2, 6f
    bl Lisair
    cbnz w0, 9f
6:  ldr x0, [sp, #CL_FILTER]
    cbz x0, 7f
    mov w1, w26
    ldr x2, [sp, #CL_FD]
    add x3, sp, #CL_AT
    bl Lbpred
    cbz w0, 9f
7:  mov w9, #CB_SIZE
    umaddl x27, w22, w9, x21
    add w22, w22, #1
    stp w23, w24, [x27, #CB_FROM]
    stp w25, w26, [x27, #CB_FROM + 8]
    ldp w9, w10, [sp, #CL_BOX]
    ldr w11, [sp, #CL_BOX + 8]
    ldp w12, w13, [sp, #CL_DEST]
    ldr w14, [sp, #CL_DEST + 8]
    sub w9, w23, w9
    add w9, w9, w12
    sub w10, w24, w10
    add w10, w10, w13
    sub w11, w25, w11
    add w11, w11, w14
    stp w9, w10, [x27, #CB_TO]
    str w11, [x27, #CB_TO + 8]
    mov w0, w26
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    mov w10, #1
    tst w9, #SF_BLOCKENT
    b.ne 8f
    mov w10, #0
    mov w11, #(SF_SOLIDRENDER | SF_FULLCOLL)
    tst w9, w11
    b.ne 8f
    mov w10, #2
8:  str w10, [x27, #CB_KIND]
9:  ldr w9, [sp, #CL_BOX + 12]
    cmp w23, w9
    add w23, w23, #1
    b.lt 5b
    ldr w9, [sp, #CL_BOX + 16]
    cmp w24, w9
    add w24, w24, #1
    b.lt 4b
    ldr w9, [sp, #CL_BOX + 20]
    cmp w25, w9
    add w25, w25, #1
    b.lt 3b
    cbz w22, Lcl_none
    ; what stands at the other end, and the data of block entities, before anything changes
    mov w23, #0
10: mov w9, #CB_SIZE
    umaddl x27, w23, w9, x21
    ldr x0, [sp, #CL_TD]
    add x1, x27, #CB_TO
    bl Lgetb
    str w0, [x27, #CB_OLD]
    ldr w9, [x27, #CB_KIND]
    cmp w9, #1
    b.ne 11f
    ldr x0, [sp, #CL_FD]
    mov x1, x27
    mov x2, #0
    mov w3, w23
    bl Lcopybe
11: add w23, w23, #1
    cmp w23, w22
    b.lo 10b
    ; move: the old place empties, the loose blocks first and from the end
    tbz w20, #0, 15f
    mov w23, w22
12: sub w23, w23, #1
    mov w0, #1
    bl Lcl_clear
    cbnz w23, 12b
13: mov w0, #0
    bl Lcl_clear
    add w23, w23, #1
    cmp w23, w22
    b.lo 13b
15: ; solid blocks, block entities, then what hangs on them
    mov w24, #0
    mov w19, #0                         ; how many were placed
16: mov w23, #0
17: mov w9, #CB_SIZE
    umaddl x27, w23, w9, x21
    ldr w9, [x27, #CB_KIND]
    cmp w9, w24
    b.ne 18f
    ldr w5, [x27, #CB_STATE]
    ldr x1, [sp, #CL_TD]
    ldp w2, w3, [x27, #CB_TO]
    ldr w4, [x27, #CB_TO + 8]
    mov x6, #0
    tst w20, #2
    mov w7, #BM_STRICT
    csel w7, w7, wzr, ne
    bl Lsetb
    ldr x0, [sp, #CL_TD]
    add x1, x27, #CB_TO
    bl Lgetb
    cmn w0, #2                          ; outside the world nothing is placed
    cinc w19, w19, ne
18: add w23, w23, #1
    cmp w23, w22
    b.lo 17b
    add w24, w24, #1
    cmp w24, #3
    b.lo 16b
    mov w23, #0
19: mov w9, #CB_SIZE
    umaddl x27, w23, w9, x21
    ldr w9, [x27, #CB_KIND]
    cmp w9, #1
    b.ne 20f
    ldr x0, [sp, #CL_TD]
    add x1, x27, #CB_TO
    mov x2, #1
    mov w3, w23
    bl Lcopybe
20: add w23, w23, #1
    cmp w23, w22
    b.lo 19b
    ldr x0, [sp, #CL_TD]
    mov x1, sp
    mov x2, #2                          ; done with them
    mov w3, #0
    bl Lcopybe
    tbnz w20, #1, 25f
    ; the neighbours, last placed first
    mov w24, #2
22: mov w23, w22
23: sub w23, w23, #1
    mov w9, #CB_SIZE
    umaddl x27, w23, w9, x21
    ldr w9, [x27, #CB_KIND]
    cmp w9, w24
    b.ne 24f
    ldr x0, [sp, #CL_TD]
    add x1, x27, #CB_TO
    bl Lupdate
24: cbnz w23, 23b
    subs w24, w24, #1
    b.pl 22b
25: mov x0, x21
    bl _free
    cbz w19, 26f
    M "commands.clone.success"
    MI w19
    bl Lok
    mov w0, w19
    LEAVE
Lcl_none:
    mov x0, x21
    bl _free
26: FAIL "commands.clone.failed"
; one block of a move, when it is of the group: w0 1 the loose ones, 0 the others. Caller's registers
Lcl_clear:
    mov w9, #CB_SIZE
    umaddl x27, w23, w9, x21
    ldr w9, [x27, #CB_KIND]
    cmp w9, #2
    cset w9, eq
    cmp w9, w0
    b.ne 1f
    ldr x1, [sp, #CL_FD]
    ldp w2, w3, [x27]
    ldr w4, [x27, #8]
    mov w5, #0
    mov x6, #0
    tst w20, #2
    mov w7, #BM_STRICT
    csel w7, w7, wzr, ne
    b Lsetb
1:  ret
Lcl_dim:                                ; x0 AV* or NULL -> x0 dimension
    cbnz x0, Ldimarg
    ldr x9, [x28, #CX_SRC]
    ldr x0, [x9, #CS_DIM]
    ret
; Lcopybe(x0 dimension, x1 i32[3], x2 what: 0 remember 1 put 2 forget all, w3 number)
Lcopybe:
    PU 144
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w0, #K_COPYBE
    bl Lhas
    cbz w0, 1f
    QA0
    str x19, [sp, #QA_D]
    stp x21, x22, [sp, #QA_A]
    mov x0, x20
    add x1, sp, #QA_P
    bl Lstore_p
    OP K_COPYBE, #0
1:  PO
; Lbox_loaded(x0 dimension, x1 i32 lo xyz hi xyz): every chunk under the box is there
Lbox_loaded:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x20]
    asr w21, w21, #4
1:  ldr w22, [x20, #8]
    asr w22, w22, #4
2:  mov x1, x19
    lsl w2, w21, #4
    ldr w3, [x20, #4]
    lsl w4, w22, #4
    bl Lgetxyz
    cmn w0, #1
    b.ne 3f
    FAIL "argument.pos.unloaded"
3:  ldr w9, [x20, #20]
    add w22, w22, #1
    cmp w22, w9, asr #4
    b.le 2b
    ldr w9, [x20, #12]
    add w21, w21, #1
    cmp w21, w9, asr #4
    b.le 1b
    LEAVE

; ---- experience
Lx_xp:
    ENTER 160
    mov w0, #2
    bl Lwordat
    mov x19, x0
    G "levels"
    cmp x0, #0
    cset w20, ne
    ENTS "target", 1
    mov x21, x0
    mov w22, w1
    IS x19, "query"
    cbz w0, 2f
    QA0
    mov x9, #2
    str x9, [sp, #QA_A]
    str x20, [sp, #QA_C]
    ldr x21, [x21]
    OP K_XP, x21
    mov w23, w0
    cbz w20, 1f
    M "commands.experience.query.levels"
    b 11f
1:  M "commands.experience.query.points"
11: ME x21
    MI w23
    bl Lok
    mov w0, w23
    LEAVE
2:  IS x19, "set"
    mov w19, w0
    GI x23, "amount", 0
    mov w24, #0
3:  QA0
    stp x19, x23, [sp, #QA_A]
    str x20, [sp, #QA_C]
    ldr x25, [x21], #16
    OP K_XP, x25
    tbnz w0, #31, 4f
    add w24, w24, #1
    mov x26, x25
4:  subs w22, w22, #1
    b.ne 3b
    cbnz w24, 5f
    FAIL "commands.experience.set.points.invalid"
5:  add w9, w20, w19, lsl #1
    ADR x10, Lxp_keys
    add x10, x10, w9, uxtw #4
    ldp x1, x2, [x10]
    mov w0, w24
    bl Lmany
    MI w23
    cmp w24, #1
    b.ne 6f
    ME x26
    b 7f
6:  MI w24
7:  bl Lok
    mov w0, w24
    LEAVE
.section __DATA,__const
.p2align 3
Lxp_keys:
    PS "commands.experience.add.points.success.single"
    PS "commands.experience.add.points.success.multiple"
    PS "commands.experience.add.levels.success.single"
    PS "commands.experience.add.levels.success.multiple"
    PS "commands.experience.set.points.success.single"
    PS "commands.experience.set.points.success.multiple"
    PS "commands.experience.set.levels.success.single"
    PS "commands.experience.set.levels.success.multiple"
.text

; ---- gamerule (gamerule.rs)
Lx_gamerule:
    ENTER 160
    mov w0, #2
    bl Lwordat
    bl _rule_find
    mov w19, w0
    bl _rule_info
    mov x20, x0
    ldr x21, [x0, #RL_NAME]
    ldr w22, [x0, #RL_TYPE]
    ldr x9, [x28, #CX_CB]
    ldr x23, [x9, #KC_RULES]
    cbz x23, Lnofn
    ldr w24, [x23, w19, uxtw #2]
    G "value"
    cbz x0, 3f
    ldr w25, [x0, #AV_I]
    cmp w25, w24
    b.ne 1f
    M "commands.gamerule.not_set"
    MS x21
    mov w0, w25
    bl Lgr_val
    bl Lfailm
1:  mov x0, x23
    mov w1, w19
    sxtw x2, w25
    bl _rule_set
    mov w0, #K_RULED
    bl Lhas
    cbz w0, 2f
    QA0
    str x19, [sp, #QA_A]
    OP K_RULED, #0
2:  M "commands.gamerule.set"
    mov w24, w25
    b 4f
3:  M "commands.gamerule.query"
4:  MS x21
    mov w0, w24
    bl Lgr_val
    bl Lok
    sxtw x0, w24
    LEAVE
Lgr_val:                                ; w0 value as true, false or a number
    cbnz w22, 1f
    CSTR x1, "true"
    CSTR x9, "false"
    cmp w0, #0
    csel x1, x1, x9, ne
    b Marg_s
1:  sxtw x1, w0
    b Marg_i

; ---- seed, spawn points
Lx_seed:
    ENTER 160
    QA0
    OP K_SEED, #0
    mov x19, x0
    M "chat.square_brackets"
    MX x19
    ldr x20, [x28, #CX_MSG]
    M "commands.seed.success"
    MM x20
    bl Lok
    sxtw x0, w19
    LEAVE
.ifdef HARNESS
; ---- raid (commands/raid.rs): raiders.s does it and says what to answer, "check" in two lines. Its result is the command's
.set RC_CAP, 256
.section __DATA,__const
.p2align 3
Lrc_verbs:                              ; by _raid_command's number
    PS "start"
    PS "stop"
    PS "check"
    PS "spawnleader"
    PS "setomen"
    PS "glow"
    PS "sound"
.text
Lx_raid:
    ENTER RC_CAP
    ADR x20, Lrc_verbs
    mov w19, #-1
1:  add w19, w19, #1
    ldr x1, [x20, w19, uxtw #3]
    bl Lget
    cbz x0, 1b
    mov w21, #-1
    cbz w19, 2f
    cmp w19, #4
    b.eq 3f
    b.lo 5f
    cmp w19, #6
    b.ne 5f
    G "type"                            ; a component: local, "local" and 'local' are the same text
    ldr x22, [x0, #AV_I]
    mov w21, #0
    mov x0, x22
    CSTR x1, "local"
    bl _strcmp
    cbz w0, 4f
    mov x0, x22
    CSTR x1, "\"local\""
    bl _strcmp
    cbz w0, 4f
    mov x0, x22
    CSTR x1, "'local'"
    bl _strcmp
    cbz w0, 4f
    b 5f
4:  mov w21, #1
    b 5f
2:  GI x21, "omenlvl", 0
    b 5f
3:  GI x21, "level", 0
5:  strb wzr, [sp]
    mov w0, w19
    mov w1, w21
    mov x2, sp
    mov w3, #RC_CAP
    GOT x8, _raid_command
    blr x8
    mov w19, w0
    mov w20, w1
    mov x0, sp                          ; the messages keep pointers to it
    bl _strlen
    add x22, x0, #1
    mov x0, x22
    bl Lal
    mov x21, x0
    mov x1, sp
    mov x2, x22
    bl _memcpy
6:  cbz x21, 9f
    ldrb w9, [x21]
    cbz w9, 9f
    mov x0, x21
    mov w1, #10
    bl _strchr
    mov x22, x0
    cbz x0, 7f
    strb wzr, [x22], #1
7:  mov x0, x21
    bl Lmsg
    cbz w20, 8f
    bl Lok
    b 81f
8:  mov x1, #0                          ; red, and the command goes on with its result
    ldr x2, [x28, #CX_MSG]
    mov w3, #SAY_ERR
    bl Lsay
81: mov x21, x22
    b 6b
9:  sxtw x0, w19
    LEAVE
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; as at the end of this file
.globl _raid_command                    ; raiders.s: (w0 verb, w1 number or -1, char *out, w3 cap) -> w0 result, w1 1 = it worked
.weak_definition _raid_command
_raid_command:
    mov w0, #0
    mov w1, #0
    ret
.text
.endif
; ---- version (horizon-gameplay/src/commands/version.rs). What the version says of itself: horizon-core/src/version.rs, there from
; the version.json of the client jar
.set VER_PROTOCOL, 779
.section __DATA,__const
.p2align 3
Lx_vers:                                ; key, argument or NULL. 1: the protocol, which has two
    PS "commands.version.header"
    .quad 0
    PS "commands.version.id"
    PS "26.4.1"
    PS "commands.version.name"
    PS "26.4.1"
    PS "commands.version.data"
    PS "5141"
    PS "commands.version.series"
    PS "main"
    PS "commands.version.protocol"
    .quad 1
    PS "commands.version.build_time"
    PS "Thu Dec 17 14:34:37 UTC 2026"
    PS "commands.version.pack.resource"
    PS "104.0"
    PS "commands.version.pack.data"
    PS "129.0"
    PS "commands.version.stable.yes"
    .quad 0
    .quad 0
.text
; Said to who asked, also when the rule send_command_feedback is off
Lx_version:
    ENTER 16
    ldr x9, [x28, #CX_SRC]
    ldr w9, [x9, #CS_SILENT]
    cbnz w9, 9f
    ADR x19, Lx_vers
1:  ldp x0, x20, [x19], #16
    cbz x0, 9f
    bl Lmsg
    cbz x20, 3f
    cmp x20, #1
    b.ne 2f
    mov w21, #VER_PROTOCOL
    MI w21
    str x21, [sp]
    mov x0, #16
    bl Lal
    mov x20, x0
    mov x1, #16
    CSTR x2, "0x%x"
    bl _snprintf
2:  MS x20
3:  mov x1, #0
    ldr x2, [x28, #CX_MSG]
    mov w3, #SAY_OK
    bl Lsay
    b 1b
9:  mov x0, #1
    LEAVE
; Lspawnarg(): QA at the caller's sp gets the place and rotation -> x21 i32[3] in the arena, s8 yaw, s9 pitch
Lspawnarg:
    PU 32
    mov x0, #16
    bl Lal
    mov x19, x0
    G "pos"
    cbz x0, 1f
    mov x1, x19
    bl Lbpos
    mov x0, x19                         ; BlockPosArgument.getSpawnablePos
    mov x1, sp
    bl Lstore_p
    mov x0, sp
    bl Linworld
    cbnz w0, 2f
    FAIL "argument.pos.outofbounds"
1:  ldr x9, [x28, #CX_SRC]
    ldp d0, d1, [x9, #CS_X]
    ldr d2, [x9, #CS_Z]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x19]
    str w11, [x19, #8]
2:  G "rotation"
    movi d0, #0
    movi d1, #0
    cbz x0, 3f
    bl Lrot
3:  str s1, [sp]
    bl Lwrapf
    fmov s8, s0
    ldr s9, [sp]
    mov w9, #90
    scvtf s1, w9
    fminnm s9, s9, s1
    fneg s1, s1
    fmaxnm s9, s9, s1
    mov x0, x19
    PO
Lspawnmsg:                              ; x21 place, s8, s9: the arguments they have in common
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldrsw x1, [x21]
    bl Marg_i
    ldrsw x1, [x21, #4]
    bl Marg_i
    ldrsw x1, [x21, #8]
    bl Marg_i
    MF s8
    MF s9
    ldr x9, [x28, #CX_SRC]
    ldr x1, [x9, #CS_DIM]
    bl Marg_s
    ldp x29, x30, [sp], #16
    ret
Lx_spawnpoint:
    ENTER 160
    ENTS "targets", 1
    mov x19, x0
    mov w20, w1
    bl Lspawnarg
    mov x21, x0
    mov x22, x19
    mov w23, w20
1:  QA0
    mov x0, x21
    add x1, sp, #QA_P
    bl Lstore_p
    stp s8, s9, [sp, #QA_F]
    ldr x24, [x22], #16
    OP K_SPAWNPOINT, x24
    subs w23, w23, #1
    b.ne 1b
    M2 w20, "commands.spawnpoint.success"
    bl Lspawnmsg
    mov x0, x19
    mov w1, w20
    bl Mwho
    bl Lok
    mov w0, w20
    LEAVE
Lx_worldspawn:
    ENTER 160
    bl Lspawnarg
    mov x21, x0
    QA0
    mov x0, x21
    add x1, sp, #QA_P
    bl Lstore_p
    stp s8, s9, [sp, #QA_F]
    OP K_WORLDSPAWN, #0
    M "commands.setworldspawn.success"
    bl Lspawnmsg
    bl Lok
    mov x0, #1
    LEAVE

; ---- effects (effects.rs)
; Leffects(x0 AV* of an effect or #tag) -> x0 i32[] ids, w1 how many
Leffects:
    ENTER 16
    ldr w19, [x0, #AV_I]
    ldr w20, [x0, #AV_X]
    mov w0, #SEC_EFFECTS
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    lsr x21, x9, #4                     ; EF records are 16 bytes
    lsl x0, x21, #2
    add x0, x0, #16
    bl Lal
    mov x22, x0
    mov w23, #0
    tbnz w19, #31, 1f
    str w19, [x22]
    mov w23, #1
    b 9f
1:  mov w24, #0
2:  cmp w24, w21
    b.hs 9f
    mov w0, w20
    mov w1, w24
    bl _tag_has
    cbz w0, 3f
    str w24, [x22, w23, uxtw #2]
    add w23, w23, #1
3:  add w24, w24, #1
    b 2b
9:  cbnz w23, 10f
    FAIL "commands.effect.no_effects"
10: mov x0, x22
    mov w1, w23
    LEAVE
; Linstant(w0 effect) -> w0 1 when it works at once
Linstant:
    PU 16
    mov w19, w0
    mov w0, #SEC_EFFECTS
    mov x1, sp
    bl _pack_sec
    add x9, x0, w19, uxtw #4
    ldr w20, [x9, #12]
    mov w0, #SEC_RECDATA
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    lsr x9, x9, #2
    cmp x20, x9
    b.hs 1f
    ldr w0, [x0, w20, uxtw #2]
    cmp w0, #0
    cset w0, ne
    PO
1:  mov w0, #0
    PO
Lx_eff_give:
    ENTER 176
.set EG_TOTAL, 160
    G "effect"
    bl Leffects
    mov x19, x0
    mov w20, w1
    GI x21, "seconds", 0                ; 0: not given
    G "infinite"
    cmp x0, #0
    csinv x21, x21, xzr, eq
    GI x22, "amplifier", 0
    ENTS "targets", 0
    mov x23, x0
    mov w24, w1
    stp xzr, xzr, [sp, #EG_TOTAL]       ; how many worked, on how many targets
    mov w27, #0
1:  mov w25, #0
    mov w26, #0                         ; worked on this one
2:  QA0
    ldr w9, [x19, w25, uxtw #2]
    stp x9, xzr, [sp, #QA_A]
    mov w0, w9
    bl Linstant
    cbz w0, 3f
    mov x9, #1
    cmp x21, #0
    csel x9, x9, x21, eq
    b 4f
3:  mov x9, #600
    cbz x21, 4f
    mov x9, #20
    mul x9, x21, x9
    cmn x21, #1
    csel x9, x21, x9, eq
4:  str x9, [sp, #QA_B]
    str x22, [sp, #QA_C]
    GI x9, "hideParticles", 0
    str x9, [sp, #QA_E]
    add x16, x23, w27, uxtw #4
    ldr x10, [x16]
    OP K_EFFECT, x10
    cmp x0, #0
    cinc w26, w26, ne
    add w25, w25, #1
    cmp w25, w20
    b.lo 2b
    cbz w26, 5f
    ldp x9, x10, [sp, #EG_TOTAL]
    add x9, x9, x26
    add x10, x10, #1
    stp x9, x10, [sp, #EG_TOTAL]
    add x16, x23, w27, uxtw #4
    ldr x9, [x16]
    str x9, [x23, #8]                   ; the last one it worked on
5:  add w27, w27, #1
    cmp w27, w24
    b.lo 1b
    ldp x25, x26, [sp, #EG_TOTAL]
    cbnz x25, 6f
    M2 w24, "commands.effect.give.failed"
    MI w20
    mov x0, x23
    mov w1, w24
    bl Mwho
    bl Lfailm
6:  M2 w26, "commands.effect.give.success"
    b Leff_say
Leff_say:                               ; x25 effects, x26 targets, the last of those at [x23, 8]
    MX x25
    cmp w26, #1
    b.ne 1f
    ldr x24, [x23, #8]
    ME x24
    b 2f
1:  MI w26
2:  bl Lok
    mov w0, w25
    LEAVE
Lx_eff_clear:
    ENTER 176
    G "effect"
    mov x19, #0
    mov w20, #1
    cbz x0, 1f
    bl Leffects
    mov x19, x0
    mov w20, w1
1:  ENTS "targets", 0
    mov x23, x0
    mov w24, w1
    mov x25, #0
    mov x26, #0
    mov w27, #0
2:  mov w21, #0
    mov w22, #0
3:  QA0
    mov x9, #-1
    cbz x19, 4f
    ldr w9, [x19, w21, uxtw #2]
4:  str x9, [sp, #QA_A]
    add x16, x23, w27, uxtw #4
    ldr x10, [x16]
    OP K_UNEFFECT, x10
    cmp x0, #0
    cinc w22, w22, ne
    add w21, w21, #1
    cmp w21, w20
    b.lo 3b
    cbz w22, 5f
    add x25, x25, x22
    add x26, x26, #1
    add x16, x23, w27, uxtw #4
    ldr x9, [x16]
    str x9, [x23, #8]
5:  add w27, w27, #1
    cmp w27, w24
    b.lo 2b
    cbz x19, 7f
    cbnz x25, 6f
    M2 w24, "commands.effect.clear.specific.failed"
    mov x0, x23
    mov w1, w24
    bl Mwho
    bl Lfailm
6:  M2 w26, "commands.effect.clear.specific.success"
    b Leff_say
7:  cbnz x25, 8f
    FAIL "commands.effect.clear.everything.failed"
8:  M2 w26, "commands.effect.clear.everything.success"
    cmp w26, #1
    b.ne 9f
    ldr x24, [x23, #8]
    ME x24
    b 10f
9:  MI w26
10: bl Lok
    mov w0, w25
    LEAVE
; Lenchrec(w0 enchantment) -> x0 its 64 bytes in SEC_ENCHANTS
Lenchrec:
    PU 16
    mov w19, w0
    mov w0, #SEC_ENCHANTS
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    mov x10, #68
    udiv x9, x9, x10
    add x0, x0, x9, lsl #2
    ubfiz x10, x19, #6, #32
    add x0, x0, x10
    PO
Lx_enchant:
    ENTER 176
    G "enchantment"
    ldr w19, [x0, #AV_I]
    GI x20, "level", 1
    ENTS "targets", 0
    mov x23, x0
    mov w24, w1
    mov w0, w19
    bl Lenchrec
    ldr w21, [x0, #4]
    ldr w0, [x0, #44]
    bl _pack_str
    mov x22, x0
    cmp w20, w21
    b.ls 1f
    M "commands.enchant.failed.level"
    MI w20
    MI w21
    bl Lfailm
1:  mov w26, #0
    mov w27, #0
2:  QA0
    stp x19, x20, [sp, #QA_A]
    add x16, x23, w27, uxtw #4
    ldr x25, [x16]
    OP K_ENCHANT, x25
    cmp w0, #0
    b.gt 5f
    b.eq 6f
    cmp w24, #1                         ; only a single target tells why not
    b.ne 6f
    cmn w0, #2
    b.lt 4f
    b.gt 3f
    M "commands.enchant.failed.itemless"
    ME x25
    bl Lfailm
3:  M "commands.enchant.failed.entity"
    ME x25
    bl Lfailm
4:  ldr w0, [sp, #QA_C]
    bl Litem_key
    mov x25, x0
    M "commands.enchant.failed.incompatible"
    MK x25
    bl Lfailm
5:  add w26, w26, #1
    str x25, [x23, #8]
6:  add w27, w27, #1
    cmp w27, w24
    b.lo 2b
    cbnz w26, 7f
    FAIL "commands.enchant.failed"
7:  ; its name, with the level unless there is only one
    cmp w20, #1
    ccmp w21, #1, #0, eq
    b.eq 8f
    mov x0, sp
    sxtw x1, w20
    bl _rt_itoa
    strb wzr, [sp, x0]
    CSTR x0, "enchantment.level."
    mov x1, sp
    bl Lcat
    mov x21, x0
    M "%s %s"
    MK x22
    MK x21
    b 9f
8:  mov x0, x22
    bl Lmsg
9:  ldr x22, [x28, #CX_MSG]
    M2 w26, "commands.enchant.success"
    MM x22
    cmp w26, #1
    b.ne 10f
    ldr x24, [x23, #8]
    ME x24
    b 11f
10: MI w26
11: bl Lok
    mov w0, w26
    LEAVE

; ---------------------------------------------------------------- chat
; Lmessage(x0 raw text) -> x0 the text with its selectors replaced by the names of what they find
; (message.rs). Only for sources that may use selectors
.set MSGBUF, 65536
.section __DATA,__const
.p2align 3
Lnd_any: .space ND_SIZE
.text
Lmessage:
    ENTER 32 + 1024
    mov x19, x0
    ldr w9, [x28, #CX_LEVEL]
    cmp w9, #2
    b.lo 1f
    mov w1, #'@'
    bl _strchr
    cbnz x0, 2f
1:  mov x0, x19
    LEAVE
2:  mov x0, #MSGBUF
    bl Lal
    mov x20, x0                         ; result
    mov x21, x0
    mov x9, #MSGBUF - 1
    add x22, x0, x9
    ldp x9, x10, [x28, #CX_STR]
    stp x9, x10, [sp]
    ldr x9, [x28, #CX_CUR]
    str x9, [sp, #16]
    str x19, [x28, #CX_STR]
    mov x0, x19
    bl _strlen
    add x9, x19, x0
    str x9, [x28, #CX_END]
    mov x0, #AV_SIZE
    bl Lal
    mov x23, x0
3:  ldrb w9, [x19]
    cbz w9, 9f
    cmp w9, #'@'
    b.ne 5f
    str x19, [x28, #CX_CUR]
    ADR x0, Lnd_any
    mov x1, x23
    bl Lp_ent
    tbnz w0, #31, 5f
    ldr x19, [x28, #CX_CUR]
    ldr x0, [x23, #AV_I]
    bl Lselect
    mov x24, x0
    mov w25, w1
4:  cbz w25, 3b
    ldr x0, [x24], #16
    bl Lname
    ldr x26, [x28, #CX_MSG]
    mov x27, x1
    str w2, [sp, #24]
    M "%s"
    mov x1, x27
    ldr w2, [sp, #24]
    bl Marg
    ldr x0, [x28, #CX_MSG]
    str x26, [x28, #CX_MSG]
    add x1, sp, #32
    mov x2, #1024
    bl _msg_text
    add x0, sp, #32
    mov x1, x21
    mov x2, x22
    bl Lput
    mov x21, x0
    subs w25, w25, #1
    b.eq 3b
    CSTR x0, ", "
    mov x1, x21
    mov x2, x22
    bl Lput
    mov x21, x0
    b 4b
5:  ldrb w9, [x19], #1
    cmp x21, x22
    b.hs 3b
    strb w9, [x21], #1
    b 3b
9:  strb wzr, [x21]
    ldp x9, x10, [sp]
    stp x9, x10, [x28, #CX_STR]
    ldr x9, [sp, #16]
    str x9, [x28, #CX_CUR]
    str xzr, [x28, #CX_ERR]
    mov x0, x20
    LEAVE
; Lsender() -> x1, w2 the source's name as a message argument
Lsender:
    ldr x9, [x28, #CX_SRC]
    ldr x0, [x9, #CS_ENT]
    cbnz x0, Lname
    ldr x1, [x9, #CS_NAME]
    mov w2, #A_STR
    cbnz x1, 1f
    CSTR x1, ""
1:  ret
Lx_say:
    ENTER
    CSTR x19, "chat.type.announcement"
    CSTR x1, "message"
    b 1f
Lx_me:
    ENTER
    CSTR x19, "chat.type.emote"
    CSTR x1, "action"
1:  bl Lget
    ldr x0, [x0, #AV_I]
    bl Lmessage
    mov x20, x0
    mov x0, x19
    bl Lmsg
    bl Lsender
    bl Marg
    MS x20
    mov x1, #0
    ldr x2, [x28, #CX_MSG]
    mov w3, #SAY_ALL
    bl Lsay
    mov x0, #1
    LEAVE
Lx_msg:
    ENTER
    G "message"
    ldr x0, [x0, #AV_I]
    bl Lmessage
    mov x20, x0
    ENTS "targets", 1
    mov x21, x0
    mov w22, w1
    mov w23, w1
1:  ldr x24, [x21], #16
    M "commands.message.display.outgoing"
    ME x24
    MS x20
    ldr x9, [x28, #CX_SRC]
    ldr x1, [x9, #CS_ENT]
    ldr x2, [x28, #CX_MSG]
    mov w3, #SAY_WHISPER
    bl Lsay
    M "commands.message.display.incoming"
    bl Lsender
    bl Marg
    MS x20
    mov x1, x24
    ldr x2, [x28, #CX_MSG]
    mov w3, #SAY_WHISPER
    bl Lsay
    subs w23, w23, #1
    b.ne 1b
    mov w0, w22
    LEAVE
; Luuid_text(x0 high half, x1 low half, x2 buffer of 37): 8-4-4-4-12 hex digits
Luuid_text:
    mov w9, #0
1:  cmp w9, #8
    ccmp w9, #12, #4, ne
    ccmp w9, #16, #4, ne
    ccmp w9, #20, #4, ne
    b.ne 2f
    mov w10, #'-'
    strb w10, [x2], #1
2:  extr x11, x0, x0, #60               ; the next digit comes round to the bottom
    and w10, w11, #15
    extr x0, x0, x1, #60
    lsl x1, x1, #4
    cmp w10, #10
    add w11, w10, #'0'
    add w10, w10, #('a' - 10)
    csel w10, w11, w10, lo
    strb w10, [x2], #1
    add w9, w9, #1
    cmp w9, #32
    b.lo 1b
    strb wzr, [x2]
    ret
; list: the players and how many can play
Lx_list:
    ENTER KE_SIZE + QA_SIZE + 48
    G "uuids"
    mov x19, x0
    CSTR x20, ""                        ; names so far
    mov w21, #0
1:  mov w1, w21
    bl Lent_i
    cbz x0, 9f
    mov x22, x0
    add x1, sp, #QA_SIZE
    bl Lview
    ldr w9, [sp, #QA_SIZE + KE_FLAGS]
    tbz w9, #0, 9f
    cbz w21, 2f
    mov x0, x20
    CSTR x1, ", "
    bl Lcat
    mov x20, x0
2:  ldr x1, [sp, #QA_SIZE + KE_NAME]
    cbnz x1, 3f
    CSTR x1, ""
3:  cbz x19, 5f
    mov x23, x1
    ldp x0, x1, [sp, #QA_SIZE + KE_UHI]
    add x2, sp, #QA_SIZE + KE_SIZE
    bl Luuid_text
    M "commands.list.nameAndId"
    MS x23
    add x1, sp, #QA_SIZE + KE_SIZE
    bl Marg_s
    mov x0, #512
    bl Lal
    mov x23, x0
    ldr x0, [x28, #CX_MSG]
    mov x1, x23
    mov x2, #512
    bl _msg_text
    mov x1, x23
5:  mov x0, x20
    bl Lcat
    mov x20, x0
    add w21, w21, #1
    b 1b
9:  mov w22, #8                         ; lan::MAX_PLAYERS
    mov w0, #K_MAXPLAYERS
    bl Lhas
    cbz w0, 10f
    QA0
    OP K_MAXPLAYERS, #0
    mov w22, w0
10: M "commands.list.players"
    MI w21
    MI w22
    MS x20
    bl Lok
    mov w0, w21
    LEAVE
Lx_tellraw:
    ENTER 160
    GI x19, "message", 0
    ENTS "targets", 1
    mov x21, x0
    mov w22, w1
    mov w23, w1
1:  ldr x24, [x21], #16
    mov x0, x19                         ; what it says can differ for each of them
    mov x1, x24
    bl _comp_text
    mov x25, x0
    mov x26, x1
    QA0
    str x19, [sp, #QA_S]
    str x25, [sp, #QA_T]
    str x26, [sp, #QA_U]
    OP K_TELLRAW, x24
    subs w23, w23, #1
    b.ne 1b
    mov w0, w22
    LEAVE
.section __DATA,__const
.p2align 3
Lti_names:
    PS "clear"
    PS "reset"
    PS "title"
    PS "subtitle"
    PS "actionbar"
    PS "times"
    .quad 0
Lti_keys:
    PS "commands.title.cleared.single"
    PS "commands.title.cleared.multiple"
    PS "commands.title.reset.single"
    PS "commands.title.reset.multiple"
    PS "commands.title.show.title.single"
    PS "commands.title.show.title.multiple"
    PS "commands.title.show.subtitle.single"
    PS "commands.title.show.subtitle.multiple"
    PS "commands.title.show.actionbar.single"
    PS "commands.title.show.actionbar.multiple"
    PS "commands.title.times.single"
    PS "commands.title.times.multiple"
.text
Lx_title:
    ENTER 176
    mov w0, #3
    bl Lwordat
    ADR x1, Lti_names
    bl Lname_of
    mov w19, w0
    mov x20, #0
    sub w9, w19, #2
    cmp w9, #2
    b.hi 1f
    ldr x9, [x28, #CX_AVC]              ; the text is the last argument
    ldr x20, [x9, #AV_I]
1:  ENTS "targets", 1
    mov x21, x0
    mov w22, w1
    mov w23, w1
    mov x24, x0
    GI x25, "fadeIn", 0
    GI x26, "stay", 0
    GI x27, "fadeOut", 0
2:  stp xzr, xzr, [sp, #160]
    cbz x20, 3f
    mov x0, x20                         ; for each of them
    ldr x1, [x24]
    bl _comp_text
    stp x0, x1, [sp, #160]
3:  QA0
    stp x19, x25, [sp, #QA_A]
    stp x26, x27, [sp, #QA_C]
    ldp x9, x10, [sp, #160]
    stp x20, x9, [sp, #QA_S]
    str x10, [sp, #QA_U]
    ldr x9, [x24], #16
    OP K_TITLE, x9
    subs w23, w23, #1
    b.ne 2b
    ADR x9, Lti_keys
    add x9, x9, w19, uxtw #4
    ldp x1, x2, [x9]
    mov w0, w22
    bl Lmany
    mov x0, x21
    mov w1, w22
    bl Mwho
    bl Lok
    mov w0, w22
    LEAVE

; ---------------------------------------------------------------- damage, sounds, particles
Lx_damage:
    ENTER 176
    ENTS "target", 0
    ldr x19, [x0]
    QA0
    G "amount"
    ldr d8, [x0, #AV_I]
    G "damageType"
    cbz x0, 1f
    ldr w20, [x0, #AV_I]
    b 2f
1:  ADR x0, Lr_damage
    CSTR x1, "minecraft:generic"
    bl _reg_find
    mov w20, w0
2:  mov x21, #0
    mov x22, #0
    G "entity"
    cbz x0, 3f
    mov w1, #0
    bl Lents
    ldr x21, [x0]
    mov x22, x21                        ; who did it: the same unless "from" names another
    sub sp, sp, #KE_SIZE
    mov x0, x21
    mov x1, sp
    bl Lview
    ldp x9, x10, [sp, #KE_X]
    ldr x11, [sp, #KE_Z]
    add sp, sp, #KE_SIZE
    stp x9, x10, [sp, #QA_P]
    str x11, [sp, #QA_P + 16]
    mov x9, #1
    str x9, [sp, #QA_B]
    G "cause"
    cbz x0, 3f
    mov w1, #0
    bl Lents
    ldr x22, [x0]
3:  G "location"
    cbz x0, 4f
    add x1, sp, #QA_P
    bl Lpos
    mov x9, #1
    str x9, [sp, #QA_B]
4:  mov x0, x19
    bl Lname
    mov x23, x1
    mov w24, w2
    str x20, [sp, #QA_A]
    stp x21, x22, [sp, #QA_C]
    str d8, [sp, #QA_V]
    OP K_DAMAGE, x19
    cbnz w0, 5f
    FAIL "commands.damage.invulnerable"
5:  M "commands.damage.success"
    fcvt s8, d8
    MF s8
    mov x1, x23
    mov w2, w24
    bl Marg
    bl Lok
    mov x0, #1
    LEAVE
.section __DATA,__const
.p2align 3
Lsnd_names:
    PS "master"
    PS "music"
    PS "record"
    PS "weather"
    PS "block"
    PS "hostile"
    PS "neutral"
    PS "player"
    PS "ambient"
    PS "voice"
    PS "ui"
    .quad 0
.text
; Lsndsrc() -> x0 number of the sound source named in the line, -1 none
Lsndsrc:
    PU
    mov w0, #3
    bl Lwordat
    ADR x1, Lsnd_names
    bl Lname_of
    sxtw x0, w0
    PO
Lx_playsound:
    ENTER KE_SIZE + QA_SIZE + 32
.set PY_KE, QA_SIZE
.set PY_P, QA_SIZE + KE_SIZE
    GI x19, "sound", 0
    bl Lsndsrc
    cmp x0, #0
    csel x20, x0, xzr, ge
    mov x21, #0
    mov w22, #0
    G "targets"
    cbz x0, 1f
    mov w1, #1
    bl Lents
    b 11f
1:  ldr x9, [x28, #CX_SRC]              ; without targets: the player who runs it, if one does
    ldr x23, [x9, #CS_ENT]
    mov x0, x23
    add x1, sp, #PY_KE
    bl Lview
    ldr w9, [sp, #PY_KE + KE_FLAGS]
    tbz w9, #0, 2f
    mov x0, #16
    bl Lal
    str x23, [x0]
    mov w1, #1
11: mov x21, x0
    mov w22, w1
2:  ldr x9, [x28, #CX_SRC]
    ldp x10, x11, [x9, #CS_X]
    ldr x12, [x9, #CS_Z]
    stp x10, x11, [sp, #PY_P]
    str x12, [sp, #PY_P + 16]
    G "pos"
    cbz x0, 3f
    add x1, sp, #PY_P
    bl Lpos
3:  GI x9, "volume", D1
    fmov d8, x9
    GI x9, "pitch", D1
    fmov d9, x9
    GI x9, "minVolume", 0
    fmov d10, x9
    fcvt s0, d8
    fmov s1, #1.0
    fmaxnm s0, s0, s1
    fmov s1, #16.0
    fmul s0, s0, s1
    fmul s0, s0, s0                     ; the square in f32 like Mth.square
    fcvt d11, s0
    mov w24, #0                         ; how many hear it
    mov w25, #0
4:  cmp w25, w22
    b.hs 8f
    add x16, x21, w25, uxtw #4
    ldr x26, [x16]
    add w25, w25, #1
    mov x0, x26
    add x1, sp, #PY_KE
    bl Lview
    cbz w0, 4b
    ldr x9, [x28, #CX_SRC]
    ldr x0, [x9, #CS_DIM]
    ldr x1, [sp, #PY_KE + KE_DIM]
    bl _strcmp
    cbnz w0, 4b
    QA0
    ldp d0, d1, [sp, #PY_P]
    ldr d2, [sp, #PY_P + 16]
    ldp d3, d4, [sp, #PY_KE + KE_X]
    ldr d5, [sp, #PY_KE + KE_Z]
    fsub d16, d0, d3
    fsub d17, d1, d4
    fsub d18, d2, d5
    fmul d6, d16, d16
    fmul d7, d17, d17
    fadd d6, d6, d7
    fmul d7, d18, d18
    fadd d6, d6, d7
    fmov d12, d8
    fcmp d6, d11
    b.ls 5f
    fcmp d10, #0.0
    b.le 4b
    fsqrt d6, d6                        ; far away: two blocks off towards it
    fmov d7, #2.0
    fdiv d16, d16, d6
    fmul d16, d16, d7
    fadd d0, d3, d16
    fdiv d17, d17, d6
    fmul d17, d17, d7
    fadd d1, d4, d17
    fdiv d18, d18, d6
    fmul d18, d18, d7
    fadd d2, d5, d18
    fmov d12, d10
5:  stp d0, d1, [sp, #QA_P]
    str d2, [sp, #QA_P + 16]
    str x20, [sp, #QA_A]
    str x19, [sp, #QA_S]
    stp d12, d9, [sp, #QA_V]
    OP K_SOUND, x26
    add w24, w24, #1
    mov x27, x26
    b 4b
8:  cbnz w24, 9f
    FAIL "commands.playsound.failed"
9:  M2 w24, "commands.playsound.success"
    MS x19
    cmp w24, #1
    b.ne 10f
    ME x27
    b 12f
10: MI w24
12: bl Lok
    mov w0, w24
    LEAVE
Lx_stopsound:
    ENTER 160
    GI x19, "sound", 0
    bl Lsndsrc
    mov x20, x0
    ENTS "targets", 1
    mov x21, x0
    mov w22, w1
    mov w23, w1
1:  QA0
    str x20, [sp, #QA_A]
    str x19, [sp, #QA_S]
    ldr x24, [x21], #16
    OP K_STOPSOUND, x24
    subs w23, w23, #1
    b.ne 1b
    CSTR x0, "commands.stopsound.success.source.sound"
    CSTR x1, "commands.stopsound.success.source.any"
    CSTR x2, "commands.stopsound.success.sourceless.sound"
    CSTR x3, "commands.stopsound.success.sourceless.any"
    cmp x19, #0
    csel x0, x0, x1, ne
    csel x2, x2, x3, ne
    cmp x20, #0
    csel x0, x0, x2, ge
    bl Lmsg
    cbz x19, 2f
    MS x19
2:  tbnz x20, #63, 3f
    ADR x9, Lsnd_names
    ldr x9, [x9, x20, lsl #3]
    MS x9
3:  bl Lok
    mov w0, w22
    LEAVE
Lx_particle:
    ENTER KE_SIZE + QA_SIZE + 48
.set PT_KE, QA_SIZE
.set PT_P, QA_SIZE + KE_SIZE
.set PT_D, PT_P + 24
    ldr x9, [x28, #CX_SRC]
    ldp x10, x11, [x9, #CS_X]
    ldr x12, [x9, #CS_Z]
    stp x10, x11, [sp, #PT_P]
    str x12, [sp, #PT_P + 16]
    stp xzr, xzr, [sp, #PT_D]
    str xzr, [sp, #PT_D + 16]
    G "pos"
    cbz x0, 1f
    add x1, sp, #PT_P
    bl Lpos
1:  G "delta"
    cbz x0, 2f
    add x1, sp, #PT_D
    bl Lpos
2:  GI x19, "speed", 0
    GI x20, "count", 0
    G "force"
    cmp x0, #0
    cset w21, ne
    mov x22, #0                         ; viewers, or every player
    mov w23, #0
    G "viewers"
    cbz x0, 3f
    mov w1, #1
    bl Lents
    mov x22, x0
    mov w23, w1
3:  mov w24, #0
    mov w25, #0
4:  cbz x22, 5f
    cmp w25, w23
    b.hs 9f
    add x16, x22, w25, uxtw #4
    ldr x26, [x16]
    b 6f
5:  mov w1, w25
    bl Lent_i
    cbz x0, 9f
    mov x26, x0
6:  add w25, w25, #1
    mov x0, x26
    add x1, sp, #PT_KE
    bl Lview
    cbz w0, 4b
    ldr w9, [sp, #PT_KE + KE_FLAGS]
    tbz w9, #0, 9f
    movi d6, #0
    fmov d7, #0.5
.irp i, 0, 8, 16
    ldr d0, [sp, #PT_KE + KE_X + \i]
    ldr d1, [sp, #PT_P + \i]
    frintm d0, d0
    fadd d0, d0, d7
    fsub d0, d0, d1
    fmul d0, d0, d0
    fadd d6, d6, d0
.endr
    mov w9, #1024                       ; 32 blocks, 512 with force
    mov w10, #0x40000
    cmp w21, #0
    csel w9, w9, w10, eq
    scvtf d0, w9
    fcmp d6, d0
    b.pl 4b
    QA0
    G "name"
    ldp x9, x10, [x0, #AV_I]
    ldr x11, [x0, #AV_Y]
    stp x9, x20, [sp, #QA_A]
    str x21, [sp, #QA_C]
    str x11, [sp, #QA_S]
    str x19, [sp, #QA_W]
    ldr q0, [sp, #PT_P]
    str q0, [sp, #QA_P]
    ldr x9, [sp, #PT_P + 16]
    str x9, [sp, #QA_P + 16]
    ldp x9, x10, [sp, #PT_D]
    ldr x11, [sp, #PT_D + 16]
    stp x9, x10, [sp, #QA_X]
    str x11, [sp, #QA_X + 16]
    OP K_PARTICLE, x26
    add w24, w24, #1
    b 4b
9:  cbnz w24, 10f
    FAIL "commands.particle.failed"
10: M "commands.particle.success"
    ldr x20, [x28, #CX_MSG]
    G "name"
    ldr x1, [x0, #AV_P]
    bl Marg_s
    bl Lok
    mov w0, w24
    LEAVE

; ---------------------------------------------------------------- attributes
.section __DATA,__const
.p2align 3
Lam_names:
    PS "add_value"
    PS "add_multiplied_base"
    PS "add_multiplied_total"
    .quad 0
Lat_keys:                               ; by C_ATTR_*
    PS "commands.attribute.value.get.success"
    PS "commands.attribute.base_value.set.success"
    PS "commands.attribute.base_value.get.success"
    PS "commands.attribute.base_value.reset.success"
    PS "commands.attribute.modifier.add.success"
    PS "commands.attribute.modifier.remove.success"
    PS "commands.attribute.modifier.value.get.success"
.text
Lx_attr:
    ENTER 176
    bl Lcmdid
    sub w19, w0, #C_ATTR_GET
    ENTS "target", 0
    ldr x20, [x0]
    G "attribute"
    ldr w21, [x0, #AV_I]
    ldr x22, [x0, #AV_P]
    mov x0, x22
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    add x9, x22, #10
    cmp w0, #0
    csel x1, x9, x22, eq
    CSTR x0, "attribute.name."
    bl Ldotted
    mov x22, x0                         ; its translation key
    GI x23, "id", 0
    QA0
    G "value"
    cbz x0, 1f
    ldr x9, [x0, #AV_I]
    ldr w10, [x0, #AV_NODE]             ; the word "value" of "modifier value get" is no number
    cmp w19, #(C_ATTR_MGET - C_ATTR_GET)
    b.eq 1f
    str x9, [sp, #QA_V]
1:  mov w0, #8
    bl Lwordat
    ADR x1, Lam_names
    bl Lname_of
    sxtw x9, w0
    str x9, [sp, #QA_C]
    stp x21, x19, [sp, #QA_A]
    str x23, [sp, #QA_S]
    OP K_ATTR, x20
    ldr d8, [sp, #QA_V]
    mov w24, w0
    tbnz w0, #31, 5f
    ADR x9, Lat_keys
    ldr x0, [x9, w19, uxtw #3]
    bl Lmsg
    cmp w19, #4                         ; modifiers begin with their id
    b.lo 2f
    MS x23
2:  MK x22
    ME x20
    sub w9, w19, #4
    cmp w9, #1
    b.ls 3f                             ; add and remove show no value
    MD d8
3:  bl Lok
    mov x0, #1
    cbz w19, 4f
    cmp w19, #(C_ATTR_BGET - C_ATTR_GET)
    b.eq 4f
    cmp w19, #(C_ATTR_MGET - C_ATTR_GET)
    b.eq 4f
    LEAVE
4:  GI x9, "scale", D1
    fmov d0, x9
    fmul d0, d8, d0
    fcvtzs w0, d0
    sxtw x0, w0
    LEAVE
5:  cmn w24, #2
    b.gt 6f
    b.lt 7f
    M "commands.attribute.failed.entity"
    ME x20
    bl Lfailm
6:  M "commands.attribute.failed.no_attribute"
    ME x20
    MK x22
    bl Lfailm
7:  cmp w19, #(C_ATTR_MADD - C_ATTR_GET)
    b.eq 8f
    M "commands.attribute.failed.no_modifier"
    MK x22
    ME x20
    MS x23
    bl Lfailm
8:  M "commands.attribute.failed.modifier_already_present"
    MS x23
    MK x22
    ME x20
    bl Lfailm

; ---------------------------------------------------------------- tags (tag.rs)
Lx_tag_set:
    ENTER 160
    bl Lcmdid
    sub w19, w0, #C_TAG_ADD
    GI x20, "name", 0
    ENTS "targets", 0
    mov x21, x0
    mov w22, w1
    mov w23, #0
1:  QA0
    str x19, [sp, #QA_A]
    str x20, [sp, #QA_S]
    ldr x24, [x21], #16
    OP K_TAG, x24
    cbz x0, 2f
    add w23, w23, #1
    mov x25, x24
2:  subs w22, w22, #1
    b.ne 1b
    cbnz w19, 4f
    cbnz w23, 3f
    FAIL "commands.tag.add.failed"
3:  M2 w23, "commands.tag.add.success"
    b 6f
4:  cbnz w23, 5f
    FAIL "commands.tag.remove.failed"
5:  M2 w23, "commands.tag.remove.success"
6:  MS x20
    cmp w23, #1
    b.ne 7f
    ME x25
    b 8f
7:  MI w23
8:  bl Lok
    mov w0, w23
    LEAVE
Lx_tag_list:
    ENTER 160
    ENTS "targets", 0
    mov x21, x0
    mov w22, w1
    mov w23, #0                         ; targets with tags, the last of them
    mov x24, #0
    mov x19, #0                         ; cstr[2]: one after the other in the arena
    mov w20, #0
1:  ldr x25, [x21], #16
    mov x26, #0
2:  QA0
    mov x9, #2
    str x9, [sp, #QA_A]
    str x26, [sp, #QA_C]
    OP K_TAG, x25
    cbz x0, 5f
    mov x27, x0
    cbnz x26, 21f
    add w23, w23, #1
    mov x24, x25
21: add x26, x26, #1
    mov w9, #0
3:  cmp w9, w20                         ; seen before?
    b.hs 4f
    str w9, [sp, #QA_B]
    add x16, x19, w9, uxtw #4
    ldr x0, [x16]
    mov x1, x27
    bl _strcmp
    cbz w0, 2b
    ldr w9, [sp, #QA_B]
    add w9, w9, #1
    b 3b
4:  mov x0, #16
    bl Lal
    str x27, [x0]
    cmp w20, #0
    csel x19, x0, x19, eq
    add w20, w20, #1
    b 2b
5:  subs w22, w22, #1
    b.ne 1b
    cbnz w20, 6f
    M "commands.tag.list.multiple.empty"
    MI w23
    b 9f
6:  mov x0, x19
    mov w1, w20
    mov x2, #16
    ADR x3, Lcmp_str
    bl _qsort
    ldr x25, [x19]
    mov w26, #1
7:  cmp w26, w20
    b.hs 8f
    mov x0, x25
    CSTR x1, ", "
    bl Lcat
    add x16, x19, w26, uxtw #4
    ldr x1, [x16]
    bl Lcat
    mov x25, x0
    add w26, w26, #1
    b 7b
8:  CSTR x1, "commands.tag.list.single.success"
    CSTR x2, "commands.tag.list.multiple.success"
    mov w0, w23
    bl Lmany
    cmp w23, #1
    b.ne 81f
    ME x24
    b 82f
81: MI w23
82: MI w20
    MS x25
9:  bl Lok
    mov w0, w20
    LEAVE
Lcmp_str:
    ldr x0, [x0]
    ldr x1, [x1]
    b _strcmp

; ---------------------------------------------------------------- item (items.rs)
; Slots are numbers as Lp_slots gives them. The owners of slots: entities, or a block at QA_P
; Lslotnum(w0 first, w1 how many, w2 i) -> w0 number. armor.* ends with the body, 105
Lslotnum:
    add w9, w0, w2
    cmp w0, #100
    ccmp w1, #5, #0, eq
    ccmp w2, #4, #0, eq
    mov w0, #105
    csel w0, w0, w9, eq
    ret
; Lowners(x1 name of the selector, x2 name of the block's place, x3 OW*): who has the slots
.set OW_LIST, 0                         ; {handle, _}*, one empty entry for a block
.set OW_N, 8
.set OW_BLOCK, 12                       ; 1 = block at OW_POS
.set OW_POS, 16                         ; i32[3]
.set OW_SIZE, 32
Lowners:
    PU
    mov x19, x3
    mov x20, x2
    str wzr, [x19, #OW_BLOCK]
    bl Lget
    cbz x0, 1f
    mov w1, #0
    bl Lents
    b 2f
1:  mov x1, x20
    bl Lget
    add x1, x19, #OW_POS
    mov x2, #0
    bl Lbpos_in
    mov w9, #1
    str w9, [x19, #OW_BLOCK]
    mov x0, #16
    bl Lal
    mov w1, #1
2:  str x0, [x19, #OW_LIST]
    str w1, [x19, #OW_N]
    PO
; Lslot(x0 OW*, w1 owner's number, w2 slot, w3 operation, x4 QA* with the rest filled in) -> x0
Lslot:
    PU
    mov x19, x4
    mov w20, w3
    uxtw x9, w2
    str x9, [x19, #QA_A]
    ldr x10, [x0, #OW_LIST]
    add x16, x10, w1, uxtw #4
    ldr x21, [x16]
    ldr w9, [x0, #OW_BLOCK]
    str x9, [x19, #QA_B]
    cbz w9, 1f
    add x0, x0, #OW_POS
    add x1, x19, #QA_P
    bl Lstore_p
1:  mov w0, w20
    mov x1, x21
    mov x2, x19
    bl Lop
    PO
; the error for a block without slots: x0 key, x1 OW*
Lnocont:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl Lmsg
    ldr x9, [sp, #16]
    ldrsw x1, [x9, #OW_POS]
    bl Marg_i
    ldr x9, [sp, #16]
    ldrsw x1, [x9, #OW_POS + 4]
    bl Marg_i
    ldr x9, [sp, #16]
    ldrsw x1, [x9, #OW_POS + 8]
    bl Marg_i
    bl Lfailm
; SI: one item to place
.set SI_ITEM, 0                         ; u32
.set SI_COUNT, 4
.set SI_COMP, 8
.set SI_MOD, 16                         ; modifier or NULL
.set SI_SIZE, 32
Lx_item:
    ENTER QA_SIZE + 2 * OW_SIZE + 32
.set IM_TO, QA_SIZE
.set IM_FROM, QA_SIZE + OW_SIZE
.set IM_NZ, QA_SIZE + 2 * OW_SIZE       ; targets that changed, slots that did, the last target
.set IM_TOT, IM_NZ + 4
.set IM_LAST, IM_NZ + 8
.set IM_KNOWN, IM_NZ + 16               ; name of the item given in the line
    G "slots"
    mov x19, x0
    ldr w9, [x19, #AV_I]
    tbnz w9, #31, Lim_hook
    G "sourceSlots"
    mov x20, x0
    cbz x0, 1f
    ldr w9, [x20, #AV_I]
    tbnz w9, #31, Lim_hook
1:  stp xzr, xzr, [sp, #IM_NZ]
    stp xzr, xzr, [sp, #IM_KNOWN]
    CSTR x1, "target"
    CSTR x2, "targetPos"
    add x3, sp, #IM_TO
    bl Lowners
    mov w0, #2
    bl Lwordat
    mov x27, x0                         ; how
    mov x21, #0                         ; items, one after the other in the arena
    mov w22, #0
    cbnz x20, 3f
    ; with <item> [<count>]
    mov x0, #SI_SIZE
    bl Lal
    mov x21, x0
    mov w22, #1
    GI x23, "count", 1
    G "item"
    ldr w24, [x0, #AV_I]
    ldp x25, x26, [x0, #AV_P]           ; components, name
    stp w24, w23, [x21, #SI_ITEM]
    str x25, [x21, #SI_COMP]
    mov w0, w24
    bl _item_rec
    ldrh w9, [x0, #IT_MAXSTACK]
    cmp w23, w9
    b.ls 2f
    mov w19, w9
    M "arguments.item.overstacked"
    MS x26
    MI w19
    bl Lfailm
2:  mov w0, w24
    bl Litem_disp
    str x0, [sp, #IM_KNOWN]
    b 7f
    ; from the slots of something else
3:  CSTR x1, "source"
    CSTR x2, "sourcePos"
    add x3, sp, #IM_FROM
    bl Lowners
    mov x26, #0
    G "modifier"
    cbz x0, 31f
    ldr x26, [x0, #AV_P]
31: mov w23, #0
4:  mov w24, #0
5:  ldr w9, [x20, #AV_P]
    cmp w24, w9
    b.hs 6f
    QA0
    ldr w0, [x20, #AV_I]
    ldr w1, [x20, #AV_P]
    mov w2, w24
    bl Lslotnum
    mov w2, w0
    add x0, sp, #IM_FROM
    mov w1, w23
    mov w3, #K_ITEMGET
    mov x4, sp
    bl Lslot
    add w24, w24, #1
    cmn w0, #2
    b.ne 51f
    CSTR x0, "commands.item.source.not_a_container"
    add x1, sp, #IM_FROM
    bl Lnocont
51: cmp w0, #1
    b.ne 5b
    mov x0, #SI_SIZE
    bl Lal
    cmp w22, #0
    csel x21, x0, x21, eq
    add w22, w22, #1
    ldr w9, [sp, #QA_C]
    ldr w10, [sp, #QA_E]
    stp w9, w10, [x0, #SI_ITEM]
    ldr x9, [sp, #QA_S]
    str x9, [x0, #SI_COMP]
    str x26, [x0, #SI_MOD]
    b 5b
6:  add w23, w23, #1
    ldr w9, [sp, #IM_FROM + OW_N]
    cmp w23, w9
    b.lo 4b
    cbnz w22, 7f
    IS x27, "override"
    cbnz w0, 7f
    M "commands.item.source.no_such_slot"
    ldr x20, [x20, #AV_X]
    MS x20
    bl Lfailm
    ; into the target's
7:  IS x27, "fill"
    mov w20, w0
    IS x27, "override"
    orr w20, w20, w0, lsl #1
    mov w27, #0                         ; slots there are
    mov w23, #0
8:  mov w24, #0                         ; slot
    mov w25, #0                         ; item
    mov w26, #0                         ; changed here
9:  ldr w9, [x19, #AV_P]
    cmp w24, w9
    b.hs 14f
    QA0
    bl Lim_slot
    mov w3, #K_ITEMGET
    bl Lslot
    cmn w0, #2
    b.ne 91f
    CSTR x0, "commands.item.target.not_a_container"
    add x1, sp, #IM_TO
    bl Lnocont
91: cmp w0, #1
    b.ne 13f
    add w27, w27, #1
    mov w9, w25
    tbz w20, #0, 10f
    udiv w10, w25, w22                  ; fill goes round
    msub w9, w10, w22, w25
10: cmp w9, w22
    b.lo 11f
    tbz w20, #1, 14f                    ; replace ends with the items, override empties the rest
    QA0
    b 12f
11: mov x10, #SI_SIZE
    umaddl x26, w9, w10, x21
    QA0
    ldp w9, w10, [x26, #SI_ITEM]
    ldp x11, x12, [x26, #SI_COMP]
    cbz w9, 12f
    cbz w10, 12f
    str x9, [sp, #QA_C]
    str x10, [sp, #QA_E]
    stp x11, x12, [sp, #QA_S]
12: add w25, w25, #1
    bl Lim_slot
    mov w3, #K_ITEMSET
    bl Lslot
    cmp w0, #1
    b.ne 13f
    ldr w9, [sp, #IM_TOT]
    add w9, w9, #1
    str w9, [sp, #IM_TOT]
    ldr x9, [sp, #IM_TO + OW_LIST]
    add x16, x9, w23, uxtw #4
    ldr x9, [x16]
    str x9, [sp, #QA_T]
    ldr w10, [sp, #IM_NZ]
    ldr w11, [sp, #IM_NZ + 24]          ; the owner counted last, plus 1
    add w12, w23, #1
    cmp w11, w12
    b.eq 13f
    str w12, [sp, #IM_NZ + 24]
    add w10, w10, #1
    str w10, [sp, #IM_NZ]
    str x9, [sp, #IM_LAST]
13: add w24, w24, #1
    b 9b
14: add w23, w23, #1
    ldr w9, [sp, #IM_TO + OW_N]
    cmp w23, w9
    b.lo 8b
    b Lim_tell
; the arguments of Lslot for slot w24 of target w23
Lim_slot:
    mov x4, sp
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x19, #AV_I]
    ldr w1, [x19, #AV_P]
    mov w2, w24
    bl Lslotnum
    mov w2, w0
    add x0, x4, #IM_TO
    mov w1, w23
    ldp x29, x30, [sp], #16
    ret
Lim_hook:                               ; a slot source: the game's own code
    bl Lcmdid
    mov w3, w0
    bl Lhook
    LEAVE
; the end of "item replace" and "item modify": w27 slots there were, x19 AV* of the slots
Lim_tell:
    cbnz w27, 1f
    M "commands.item.target.no_such_slot"
    ldr x19, [x19, #AV_X]
    MS x19
    bl Lfailm
1:  ldr x20, [sp, #IM_KNOWN]
    ldp w22, w23, [sp, #IM_NZ]
    bl Lcmdid
    cmp w0, #C_ITEM_MOD
    cset w24, eq
    cbnz w22, 3f
    cbz x20, 2f
    G "item"
    ldr x19, [x0, #AV_X]
    GI x20, "count", 1
    M "%s %s"
    MI w20
    MS x19
    ldr x20, [x28, #CX_MSG]
    M "commands.item.target.failed.known_item"
    MM x20
    bl Lfailm
2:  FAIL "commands.item.target.failed"
3:  ldr w25, [sp, #IM_TO + OW_BLOCK]
    ; keys: block, single, multiple; each plain, with the item, of modify
    mov w9, #0
    cbnz w25, 4f
    cmp w22, #1
    mov w9, #1
    cinc w9, w9, ne
4:  mov w10, #0
    cmp x20, #0
    cset w10, ne
    cmp w24, #0
    mov w11, #2
    csel w10, w10, w11, eq
    mov w11, #3
    madd w9, w9, w11, w10
    ADR x10, Lim_keys
    ldr x0, [x10, w9, uxtw #3]
    bl Lmsg
    cbnz w25, 5f
    cmp w22, #1
    b.ne 6f
    MI w23
    ldr x9, [sp, #IM_LAST]
    ME x9
    b 7f
5:  MI w23
    ldrsw x1, [sp, #IM_TO + OW_POS]
    bl Marg_i
    ldrsw x1, [sp, #IM_TO + OW_POS + 4]
    bl Marg_i
    ldrsw x1, [sp, #IM_TO + OW_POS + 8]
    bl Marg_i
    b 7f
6:  MI w22
7:  cbz x20, 8f
    MM x20
8:  bl Lok
    mov w0, w23
    LEAVE
.section __DATA,__const
.p2align 3
Lim_keys:
    PS "commands.item.block.replace.success"
    PS "commands.item.block.replace.success.known_item"
    PS "commands.item.block.modify.success"
    PS "commands.item.entity.replace.success.single"
    PS "commands.item.entity.replace.success.single.known_item"
    PS "commands.item.entity.modify.success.single"
    PS "commands.item.entity.replace.success.multiple"
    PS "commands.item.entity.replace.success.multiple.known_item"
    PS "commands.item.entity.modify.success.multiple"
.text
Lx_item_mod:
    ENTER QA_SIZE + 2 * OW_SIZE + 32
    G "slot"
    mov x19, x0
    ldr w9, [x19, #AV_I]
    tbnz w9, #31, Lim_hook
    stp xzr, xzr, [sp, #IM_NZ]
    stp xzr, xzr, [sp, #IM_KNOWN]
    CSTR x1, "target"
    CSTR x2, "targetPos"
    add x3, sp, #IM_TO
    bl Lowners
    G "modifier"
    ldr x21, [x0, #AV_P]
    mov w27, #0
    mov w23, #0
1:  mov w24, #0
    mov w26, #0
2:  ldr w9, [x19, #AV_P]
    cmp w24, w9
    b.hs 5f
    QA0
    bl Lim_slot
    mov w3, #K_ITEMGET
    bl Lslot
    cmn w0, #2
    b.ne 3f
    CSTR x0, "commands.item.target.not_a_container"
    add x1, sp, #IM_TO
    bl Lnocont
3:  cmp w0, #1
    b.ne 4f
    add w27, w27, #1
    str x21, [sp, #QA_T]                ; what is in the slot goes back through the modifier
    bl Lim_slot
    mov w3, #K_ITEMSET
    bl Lslot
    cmp w0, #1
    b.ne 4f
    add w26, w26, #1
4:  add w24, w24, #1
    b 2b
5:  cbz w26, 6f
    ldp w9, w10, [sp, #IM_NZ]
    add w9, w9, #1
    add w10, w10, w26
    stp w9, w10, [sp, #IM_NZ]
    ldr x9, [sp, #IM_TO + OW_LIST]
    add x16, x9, w23, uxtw #4
    ldr x9, [x16]
    str x9, [sp, #IM_LAST]
6:  add w23, w23, #1
    ldr w9, [sp, #IM_TO + OW_N]
    cmp w23, w9
    b.lo 1b
    b Lim_tell
; Lcount_slots(w0 1 items, 0 slots) -> x0: "if items" and "if slots"
Lcount_slots:
    ENTER QA_SIZE + OW_SIZE
    mov w19, w0
    G "slots"
    mov x20, x0
    ldr w9, [x20, #AV_I]
    tbz w9, #31, 1f
    mov w3, #C_EXECUTE
    bl Lhook
    LEAVE
1:  CSTR x1, "source"
    CSTR x2, "sourcePos"
    add x3, sp, #QA_SIZE
    bl Lowners
    G "item_predicate"
    mov x21, x0
    mov w22, #0
    mov w23, #0
2:  mov w24, #0
3:  ldr w9, [x20, #AV_P]
    cmp w24, w9
    b.hs 6f
    QA0
    ldr w0, [x20, #AV_I]
    ldr w1, [x20, #AV_P]
    mov w2, w24
    add w24, w24, #1
    bl Lslotnum
    mov w2, w0
    add x0, sp, #QA_SIZE
    mov w1, w23
    mov w3, #K_ITEMGET
    mov x4, sp
    bl Lslot
    cmn w0, #2
    b.ne 4f
    CSTR x0, "commands.item.source.not_a_container"
    add x1, sp, #QA_SIZE
    bl Lnocont
4:  cmp w0, #1
    b.ne 3b
    cbnz w19, 5f
    add w22, w22, #1
    b 3b
5:  ldr w9, [sp, #QA_E]                 ; an empty slot matches nothing
    cbz w9, 3b
    mov x0, x21
    mov x1, sp
    bl Lipred
    cbz w0, 3b
    ldr w9, [sp, #QA_E]
    add w22, w22, w9
    b 3b
6:  add w23, w23, #1
    ldr w9, [sp, #QA_SIZE + OW_N]
    cmp w23, w9
    b.lo 2b
    mov w0, w22
    LEAVE
; Lipred(x0 AV* of an item predicate, x1 QA* with item C, count E, components S) -> w0 1
Lipred:
    ENTER 160
    mov x19, x0
    mov x20, x1
    ldr w1, [x20, #QA_C]
    ldr w9, [x19, #AV_I]
    ldr w0, [x19, #AV_X]
    tbnz w9, #31, 1f
    cmp w9, w1
    b.ne 8f
    b 2f
1:  tbnz w0, #31, 2f                    ; * takes everything
    bl _tag_has
    cbz w0, 8f
2:  ldr x21, [x19, #AV_P]
    cbz x21, 7f
    QA0
    ldr q0, [x20, #QA_C]
    str q0, [sp, #QA_C]
    ldr x9, [x20, #QA_S]
    str x21, [sp, #QA_S]
    str x9, [sp, #QA_T]
    OP K_ITEMTEST, #0
    cbz w0, 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- loot (terrain_cmds.rs). The game rolls the
; table and keeps the stacks (K_LOOT); each is then read or put somewhere by its number (K_LOOTAT)
Lx_loot:
    ENTER QA_SIZE + OW_SIZE + 32
.set LO_OW, QA_SIZE
.set LO_P, QA_SIZE + OW_SIZE
.set LO_TAB, LO_P + 24
    bl Lcmdid
    sub w19, w0, #C_LOOT_FISH
    mov w0, #2
    bl Lwordat
    mov x20, x0                         ; where it goes: give insert replace spawn
    QA0
    mov x9, #-1
    str x9, [sp, #QA_B]
    str x19, [sp, #QA_A]
    ldr x9, [x28, #CX_SRC]
    ldp x10, x11, [x9, #CS_X]
    ldr x12, [x9, #CS_Z]
    stp x10, x11, [sp, #QA_P]
    str x12, [sp, #QA_P + 16]
    G "loot_table"
    cbz x0, 1f
    ldr x9, [x0, #AV_P]
    str x9, [sp, #QA_T]
1:  cmp w19, #(C_LOOT_KILL - C_LOOT_FISH)
    b.ne 2f
    ENTS "target", 0
    ldr x21, [x0]
    str x21, [sp, #QA_C]
2:  G "pos"
    cbz x0, 3f
    add x1, sp, #LO_P
    mov x2, #0
    bl Lbpos_in
    mov w22, w0
    add x0, sp, #LO_P
    add x1, sp, #QA_P
    bl Lstore_p
3:  bl Lloot_tool
    OP K_LOOT, #0
    mov w23, w0                         ; stacks
    ldr x9, [sp, #QA_S]                 ; the table's name
    str x9, [sp, #LO_TAB]
    tbz w0, #31, 5f
    cmp w19, #(C_LOOT_KILL - C_LOOT_FISH)
    b.eq 4f
    cmp w19, #(C_LOOT_MINE - C_LOOT_FISH)
    b.eq 41f
    M "argument.resource_or_id.failed_to_parse"
    ldr x9, [sp, #QA_T]
    MS x9
    bl Lfailm
4:  M "commands.drop.no_loot_table.entity"
    ME x21
    bl Lfailm
41: mov w0, w22
    bl _st_rec
    ldrh w0, [x0, #ST_BLOCK]
    bl Lblk
    ldr w0, [x0, #BK_NAME]
    bl _pack_str
    mov x1, x0
    CSTR x0, "block."
    bl Ldotted
    mov x21, x0
    M "commands.drop.no_loot_table.block"
    MK x21
    bl Lfailm
5:  mov w24, #0                         ; used, and the item and count of the last one
    mov w25, #0
    mov w26, #0
    IS x20, "give"
    cbnz w0, Llo_give
    IS x20, "spawn"
    cbnz w0, Llo_spawn
    IS x20, "insert"
    cbnz w0, Llo_insert
    b Llo_replace
Llo_give:
    ENTS "players", 1
    mov x21, x0
    mov w22, w1
    mov w19, #0
1:  cmp w19, w23
    b.hs Llo_tell
    mov w20, #0
2:  QA0
    str x19, [sp, #QA_B]
    add x16, x21, w20, uxtw #4
    ldr x27, [x16]
    OP K_LOOTAT, x27
    bl Llo_used
    add w20, w20, #1
    cmp w20, w22
    b.lo 2b
    add w19, w19, #1
    b 1b
Llo_spawn:
    G "targetPos"
    add x1, sp, #LO_P
    bl Lpos
    mov w20, #1
    b 1f
Llo_insert:
    G "targetPos"
    add x1, sp, #LO_OW
    mov x2, #0
    bl Lbpos_in
    add x0, sp, #LO_OW
    add x1, sp, #LO_P
    bl Lstore_p
    mov w20, #2
1:  mov w19, #0
2:  cmp w19, w23
    b.lo 21f
    cbnz w23, Llo_tell
    cmp w20, #2                         ; no stacks: still an error when it is no container
    b.ne Llo_tell
21: QA0
    stp x20, x19, [sp, #QA_A]
    ldp x9, x10, [sp, #LO_P]
    ldr x11, [sp, #LO_P + 16]
    stp x9, x10, [sp, #QA_P]
    str x11, [sp, #QA_P + 16]
    OP K_LOOTAT, #0
    cmn w0, #2
    b.ne 3f
    M "commands.item.target.not_a_container"
    ldp w19, w20, [sp, #LO_OW]
    ldr w21, [sp, #LO_OW + 8]
    MI w19
    MI w20
    MI w21
    bl Lfailm
3:  cbz w23, Llo_tell
    bl Llo_used
    add w19, w19, #1
    b 2b
Llo_replace:
    CSTR x1, "entities"
    CSTR x2, "targetPos"
    add x3, sp, #LO_OW
    bl Lowners
    G "slot"
    mov x21, x0
    sxtw x9, w23
    mov w22, w9
    G "count"
    cbz x0, 1f
    ldr w22, [x0, #AV_I]
1:  ldr w9, [x21, #AV_I]                ; slots with a name of their own have no next one
    sub w10, w9, #98
    cmp w10, #8
    b.hi 2f
    cmp w22, #1
    csinc w22, w22, wzr, ls
2:  mov w20, #0
3:  QA0                                 ; is there such a slot at all?
    add x0, sp, #LO_OW
    mov w1, w20
    ldr w2, [x21, #AV_I]
    mov w3, #K_ITEMGET
    mov x4, sp
    bl Lslot
    ldr w9, [sp, #LO_OW + OW_BLOCK]
    cbz w9, 5f
    cmn w0, #2
    b.ne 4f
    CSTR x0, "commands.item.target.not_a_container"
    add x1, sp, #LO_OW
    bl Lnocont
4:  cmp w0, #1
    b.eq 5f
    ldr w19, [x21, #AV_I]
    M "commands.item.target.no_such_slot"
    MI w19
    bl Lfailm
5:  mov w19, #0
6:  cmp w19, w22
    b.hs 7f
    QA0
    str x19, [sp, #QA_E]                ; number of the stack; past the last one the slot is emptied
    ldr w2, [x21, #AV_I]
    add w2, w2, w19
    str x2, [sp, #QA_C]
    ldr x9, [sp, #LO_OW + OW_LIST]
    add x16, x9, w20, uxtw #4
    ldr x27, [x16]
    mov x9, #3
    ldr w10, [sp, #LO_OW + OW_BLOCK]
    add x9, x9, x10                     ; 3 an entity's slot, 4 a block's
    stp x9, x19, [sp, #QA_A]
    add x0, sp, #LO_OW + OW_POS
    add x1, sp, #QA_P
    bl Lstore_p
    OP K_LOOTAT, x27
    bl Llo_used
    add w19, w19, #1
    b 6b
7:  add w20, w20, #1
    ldr w9, [sp, #LO_OW + OW_N]
    cmp w20, w9
    b.lo 3b
Llo_tell:                               ; loot of a kill or a block names its table
    bl Lcmdid
    ldr x20, [sp, #LO_TAB]
    cmp w0, #C_LOOT_KILL
    csel x20, x20, xzr, hs
    cmp w24, #1
    b.ne 3f
    mov w0, w25
    bl Litem_disp
    mov x21, x0
    cbz x20, 1f
    M "commands.drop.success.single_with_table"
    b 2f
1:  M "commands.drop.success.single"
2:  MI w26
    MM x21
    b 5f
3:  cbz x20, 4f
    M "commands.drop.success.multiple_with_table"
    b 41f
4:  M "commands.drop.success.multiple"
41: MI w24
5:  cbz x20, 6f
    MS x20
6:  bl Lok
    mov w0, w24
    LEAVE
Llo_used:                               ; x0 1: counts, and remembers the stack that K_LOOTAT left in C and E
    cmp x0, #0
    b.le 1f
    add w24, w24, #1
    ldr w25, [sp, #QA_C]
    ldr w26, [sp, #QA_E]
1:  ret
; the tool of "mine" and "fish" for K_LOOT: B item or -1, S components. The QA is at the caller's sp
Lloot_tool:
    ENTER 160
    add x19, x29, #176                  ; the caller's QA
    G "tool"
    cbz x0, 1f
    ldp x9, x10, [x0, #AV_I]
    str x9, [x19, #QA_B]
    str x10, [x19, #QA_S]
    LEAVE
1:  mov w20, #98
    G "mainhand"
    cbnz x0, 2f
    mov w20, #99
    G "offhand"
    cbnz x0, 2f
    LEAVE
2:  mov w0, #0
    bl Lsrc
    mov x21, x0
    QA0
    str x20, [sp, #QA_A]
    OP K_ITEMGET, x21
    cmp w0, #1
    b.eq 3f
    M "commands.drop.no_held_items"
    ME x21
    bl Lfailm
3:  ldr w9, [sp, #QA_E]
    cbz w9, 4f
    ldr x9, [sp, #QA_C]
    ldr x10, [sp, #QA_S]
    str x9, [x19, #QA_B]
    str x10, [x19, #QA_S]
4:  LEAVE

; ---------------------------------------------------------------- locate
Lx_locate:
    ENTER 176
    bl Lcmdid
    sub w19, w0, #C_LOC_STRUCT
    ldr x20, [x28, #CX_AVC]             ; the id or tag is the last argument
    QA0
    str x19, [sp, #QA_A]
    ldrsw x9, [x20, #AV_I]
    str x9, [sp, #QA_B]
    mov x10, #-1
    ldrsw x11, [x20, #AV_X]
    cmp x9, #0
    csel x10, x10, x11, ge
    str x10, [sp, #QA_C]
    ldr x9, [x28, #CX_SRC]
    ldp d0, d1, [x9, #CS_X]
    ldr d2, [x9, #CS_Z]
    frintm d8, d0
    frintm d9, d1
    frintm d10, d2
    stp d8, d9, [sp, #QA_P]
    str d10, [sp, #QA_P + 16]
    ldr x21, [x20, #AV_P]
    ldrsw x9, [x20, #AV_I]
    tbz x9, #63, 1f
    ldrb w9, [x21]
    cmp w9, #'#'
    b.eq 1f
    CSTR x0, "#"
    mov x1, x21
    bl Lcat
    mov x21, x0
1:  str x21, [sp, #QA_S]
    OP K_LOCATE, #0
    ADR x9, Llc_keys
    add x22, x9, w19, uxtw #4
    cmp x0, #1
    b.eq 2f
    ldr x0, [x22, #8]
    bl Lmsg
    MS x21
    bl Lfailm
2:  ldr x23, [sp, #QA_S]
    ldrsw x9, [x20, #AV_I]
    tbz x9, #63, 3f                     ; "#tag (what it was)"
    CSTR x1, " ("
    mov x0, x21
    bl Lcat
    mov x1, x23
    bl Lcat
    CSTR x1, ")"
    bl Lcat
    mov x21, x0
3:  M "chat.coordinates"
    ldr d0, [sp, #QA_P]
    fcvtms w24, d0
    MI w24
    cmp w19, #1
    b.ne 4f
    ldr d0, [sp, #QA_P + 8]
    fcvtms w25, d0
    MI w25
    b 5f
4:  CSTR x9, "~"
    MS x9
5:  ldr d0, [sp, #QA_P + 16]
    fcvtms w25, d0
    MI w25
    ldr x24, [x28, #CX_MSG]
    M "chat.square_brackets"
    MM x24
    ldr x24, [x28, #CX_MSG]
    ldp d0, d1, [sp, #QA_P]
    ldr d2, [sp, #QA_P + 16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    cmp w19, #1
    movi d3, #0
    fcsel d1, d1, d3, eq                ; only biomes count the height
    fadd d0, d0, d1
    fadd d0, d0, d2
    cbz w19, 6f
    fcvt s0, d0
    fsqrt s0, s0
    fcvtms w25, s0
    b 7f
6:  fsqrt d0, d0
    fcvtms w25, d0
7:  ldr x0, [x22]
    bl Lmsg
    MS x21
    MM x24
    MI w25
    bl Lok
    sxtw x0, w25
    LEAVE
.section __DATA,__const
.p2align 3
Llc_keys:
    PS "commands.locate.structure.success"
    PS "commands.locate.structure.not_found"
    PS "commands.locate.biome.success"
    PS "commands.locate.biome.not_found"
    PS "commands.locate.poi.success"
    PS "commands.locate.poi.not_found"
.text

; Predicates are kept by func.s and checked by predicate.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
.globl _fn_pred
.weak_definition _fn_pred
_fn_pred:
    mov x0, #0
    ret
.globl _pred_check
.weak_definition _pred_check
_pred_check:
    mov w0, #1
    ret
.globl _comp_text                       ; compres.s: (cstr SNBT, x1 for whom) -> x0 the tag, x1 its bytes; 0 nobody resolves it
.weak_definition _comp_text
_comp_text:
    mov x0, #0
    mov x1, #0
    ret
.text
; without gamecmd.s there is one player: INTURN goes on where it was
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the linker takes the first label of a section as a strong one, weak or not
.globl _gc_turn_call
.weak_definition _gc_turn_call
_gc_turn_call:
    br x12
.text
