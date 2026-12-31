; json.s: lookups, types, strings, numbers, quoting, and hostile input. Every text is parsed from
; memory that ends right before an unreadable page, so one byte read too far stops the test.
;   tools/t.sh json
.include "test.inc"

.set PAGE, 16384
.set ROOM, 65536                    ; bytes in front of the unreadable page

.zerofill __DATA,__bss,wall,8,3     ; address of the unreadable page
.zerofill __DATA,__bss,jv,32,3
.zerofill __DATA,__bss,big,4096,4

; at_wall(x0 bytes, x1 len) -> x0 a copy that ends at the wall. x1 kept.
at_wall:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    adrp x9, wall@PAGE
    ldr x9, [x9, wall@PAGEOFF]
    mov x2, x1
    mov x1, x0
    sub x0, x9, x2
    stp x0, x2, [sp, #16]
    bl _memcpy
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; find(x0 text cstr, x1 path) -> w0 result, jv filled
find:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    adrp x9, jv@PAGE
    add x9, x9, jv@PAGEOFF
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    bl _strlen
    mov x1, x0
    mov x0, x19
    bl at_wall
    mov x2, x20
    ADR x3, jv
    CKCALL _json_find
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Tables: text, path, expected result, expected type, expected raw bytes (0: not checked)
; the raw bytes are given whenever the type is
.macro FIND text, path, result, type=0, raw
    .section __TEXT,__cstring,cstring_literals
Lft\@: .asciz "\text"
Lfp\@: .asciz "\path"
.if \type
Lfr\@: .asciz "\raw"
.endif
    .section __DATA,__const
    .quad Lft\@, Lfp\@
    .long \result, \type
.if \type
    .quad Lfr\@
.else
    .quad 0
.endif
.endm
.section __DATA,__const
.p2align 3
finds:
    FIND "{\"a\":1}", "a", 1, 'n', "1"
    FIND " \t\r\n{ \"a\" : 1 } \n", "a", 1, 'n', "1"
    FIND "{\"a\":1}", "b", 0
    FIND "{}", "a", 0
    FIND "{ }", "a", 0
    FIND "[]", "0", 0
    FIND "[ ]", "0", 0
    FIND "[10,20,30]", "0", 1, 'n', "10"
    FIND "[10,20,30]", "2", 1, 'n', "30"
    FIND "[10,20,30]", "3", 0
    FIND "[10,20,30]", "-1", 0
    FIND "[10,20,30]", "x", 0
    FIND "[10,20,30]", "", 1, 'a', "[10,20,30]"
    FIND "[10,20,30]", "99999999999999999999999", 0
    FIND "{\"DisplayClaims\":{\"xui\":[{\"uhs\":\"12\"}]}}", "DisplayClaims|xui|0|uhs", 1, 's', "12"
    FIND "{\"DisplayClaims\":{\"xui\":[]}}", "DisplayClaims|xui|0|uhs", 0
    FIND "{\"DisplayClaims\":{\"xui\":{\"0\":{\"uhs\":\"12\"}}}}", "DisplayClaims|xui|0|uhs", 1, 's', "12"
    FIND "{\"a/b.c\":{\"d\":true}}", "a/b.c|d", 1, 't', "true"
    FIND "{\"a\":false,\"b\":null}", "a", 1, 'f', "false"
    FIND "{\"a\":false,\"b\":null}", "b", 1, 'z', "null"
    FIND "{\"a\":{ \"b\" : [1, 2] } }", "a", 1, 'o', "{ \"b\" : [1, 2] }"
    FIND "{\"a\":\"\"}", "a", 1, 's', ""
    FIND "{\"\":5}", "", 1, 'o', "{\"\":5}"
    FIND "{\"a\":{\"\":5}}", "a|", 1, 'n', "5"
    FIND "{\"a\":1}", "a|b", 0
    FIND "\"x\"", "a", 0
    FIND "\"x\"", "", 1, 's', "x"
    FIND "12", "", 1, 'n', "12"
    FIND "-0.5e+10", "", 1, 'n', "-0.5e+10"
    ; keys: whole names only, compared after unescaping
    FIND "{\"ab\":1,\"a\":2}", "a", 1, 'n', "2"
    FIND "{\"a\":1,\"ab\":2}", "ab", 1, 'n', "2"
    FIND "{\"\\u0061\\n\":1}", "a\n", 1, 'n', "1"
    FIND "{\"\\u00e9\":1}", "\303\251", 1, 'n', "1"
    FIND "{\"\303\251\":1}", "\303\251", 1, 'n', "1"
    FIND "{\"\\ud83d\\ude00\":1}", "\360\237\230\200", 1, 'n', "1"
    FIND "{\"a\\u0000b\":1}", "a", 0
    FIND "{\"a\\\"b\":1}", "a\"b", 1, 'n', "1"
    ; a key inside a string or in a nested object is not that key
    FIND "{\"x\":\"\\\"a\\\":1\",\"y\":{\"a\":2}}", "a", 0
    ; twice the same key: the first one counts
    FIND "{\"a\":1,\"a\":2}", "a", 1, 'n', "1"
    FIND "{\"a\":{\"b\":1},\"a\":{\"c\":2}}", "a|c", 0
    ; damage after the value does not matter, damage before it does
    FIND "{\"a\":1,\"b\":!}", "a", 1, 'n', "1"
    FIND "{\"b\":!,\"a\":1}", "a", -1
    FIND "{\"a\":1,\"b\":!}", "c", -1
    FIND "{\"a\":1} x", "c", -1
    FIND "{\"a\":1}}", "c", -1
    FIND "{\"a\":12abc}", "a", -1
    FIND "{\"a\":1 2}", "a", -1
    FIND "", "a", -1
    FIND "", "", -1
    FIND "   ", "", -1
    FIND "1 2", "", -1
findsend:

; Whole texts that are valid JSON, then ones that are not
.macro TEXT text
    .section __TEXT,__cstring,cstring_literals
Ltx\@: .asciz "\text"
    .section __DATA,__const
    .quad Ltx\@
.endm
.section __DATA,__const
goods:
    TEXT "0"
    TEXT "-0"
    TEXT "1.5E-3"
    TEXT "1e999999999999"
    TEXT "123456789012345678901234567890123456789012345678901234567890"
    TEXT "\"\\\"\\\\\\/\\b\\f\\n\\r\\t\\u12aB\""
    TEXT "\"\177\""
    TEXT "\"\302\200\337\277\340\240\200\355\237\277\356\200\200\357\277\277\360\220\200\200\364\217\277\277\""
    TEXT "\"\\ud800\\udc00\\udbff\\udfff\""
    TEXT "[[],{},[{}],\"\",null,true,false]"
    TEXT " [ 1 , 2 ] "
goodsend:
bads:
    TEXT "01"
    TEXT "-"
    TEXT "+1"
    TEXT "1."
    TEXT ".5"
    TEXT "1e"
    TEXT "1e+"
    TEXT "1.e5"
    TEXT "0x10"
    TEXT "NaN"
    TEXT "tru"
    TEXT "trux"
    TEXT "nul"
    TEXT "True"
    TEXT "truefalse"
    TEXT "'a'"
    TEXT "\"a"
    TEXT "\"\\"
    TEXT "\"\\\""
    TEXT "\"\\x41\""
    TEXT "\"\\u12\""
    TEXT "\"\\u12g4\""
    TEXT "\"\\u123"
    TEXT "\"\\U0041\""
    TEXT "\"\\ud800\""
    TEXT "\"\\ud800x\""
    TEXT "\"\\ud800\\n\""
    TEXT "\"\\ud800\\u0041\""
    TEXT "\"\\ud800\\ud800\""
    TEXT "\"\\udc00\""
    TEXT "\"\\udc00\\ud800\""
    TEXT "\"\n\""
    TEXT "\"\001\""
    TEXT "\"\200\""
    TEXT "\"\300\200\""
    TEXT "\"\301\277\""
    TEXT "\"\303\""
    TEXT "\"\303A\""
    TEXT "\"\340\237\277\""
    TEXT "\"\355\240\200\""
    TEXT "\"\360\217\277\277\""
    TEXT "\"\364\220\200\200\""
    TEXT "\"\365\200\200\200\""
    TEXT "\"\377\""
    TEXT "\"\342\202"
    TEXT "["
    TEXT "]"
    TEXT "{"
    TEXT "}"
    TEXT "[1,]"
    TEXT "[,1]"
    TEXT "[1 2]"
    TEXT "[1}"
    TEXT "{\"a\":1]"
    TEXT "{\"a\"}"
    TEXT "{\"a\":}"
    TEXT "{\"a\":1,}"
    TEXT "{a:1}"
    TEXT "{1:1}"
    TEXT "{\"a\" 1}"
    TEXT "{,}"
    TEXT "[1]/**/"
    TEXT "\357\273\2771"
badsend:

; Strings: JSON text, expected characters or 0 for a refusal, length
.macro STR text, want, len
    .section __TEXT,__cstring,cstring_literals
Lst\@: .asciz "\text"
Lsw\@: .asciz "\want"
    .section __DATA,__const
    .quad Lst\@, Lsw\@, \len
.endm
strs:
    STR "\"\"", "", 0
    STR "\"abc\"", "abc", 3
    STR "\"\\\"\\\\\\/\\b\\f\\n\\r\\t\"", "\"\\/\b\f\n\r\t", 8
    STR "\"\\u0041\\u007f\\u0080\\u07ff\\u0800\\uffff\"", "A\177\302\200\337\277\340\240\200\357\277\277", 12
    STR "\"\\ud800\\udc00\\uD83D\\uDE00\\udbff\\udfff\"", "\360\220\200\200\360\237\230\200\364\217\277\277", 12
    STR "\"\303\251\\n\"", "\303\251\n", 3
    STR "\"a\\u0000b\"", "", -1
    STR "12", "", -1
    STR "null", "", -1
    STR "[\"a\"]", "", -1
strsend:

; Numbers: text, accepted, value
.macro NUM text, ok, value=0
    .section __TEXT,__cstring,cstring_literals
Lnt\@: .asciz "\text"
    .section __DATA,__const
    .quad Lnt\@, \ok, \value
.endm
nums:
    NUM "0", 1, 0
    NUM "2148916238", 1, 2148916238
    NUM "18446744073709551615", 1, 0xffffffffffffffff
    NUM "18446744073709551616", 0
    NUM "18446744073709551620", 0
    NUM "99999999999999999999999999999999999999", 0
    NUM "-1", 0
    NUM "-0", 0
    NUM "1.0", 0
    NUM "1e3", 0
    NUM "\"5\"", 0
    NUM "true", 0
numsend:

; Quoting: raw text, JSON text
.macro QUOTE text, want
    .section __TEXT,__cstring,cstring_literals
Lqt\@: .asciz "\text"
Lqw\@: .asciz "\want"
    .section __DATA,__const
    .quad Lqt\@, Lqw\@
.endm
quotes:
    QUOTE "", "\"\""
    QUOTE "abc", "\"abc\""
    QUOTE "a\"b\\c", "\"a\\\"b\\\\c\""
    QUOTE "\001\n\037 \177", "\"\\u0001\\u000a\\u001f \177\""
    QUOTE "\303\251/", "\"\303\251/\""
    QUOTE "\001", "\"\\u0001\""
quotesend:
.section __TEXT,__cstring,cstring_literals
; An answer with every kind of value, for the truncation tests
sample: .asciz "{\"IssueInstant\":\"2026-12-28T00:00:00.0Z\",\"n\":[1,-2.5e3,{\"k\":null}],\"t\":true,\"e\":\"\\u00e9\\ud83d\\ude00\303\251\",\"DisplayClaims\":{\"xui\":[{\"uhs\":\"123\"}]},\"last\":0}"
.text

; valid(x0 cstr) -> w0
valid:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _strlen
    mov x1, x0
    mov x0, x19
    bl at_wall
    CKCALL _json_valid
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; nested(w0 depth, w1 opening character, w2 closing) -> text at the wall in x0, x1 length
nested:
    lsl w3, w0, #1
    adrp x4, wall@PAGE
    ldr x4, [x4, wall@PAGEOFF]
    sub x5, x4, x3
    mov w6, w0
1:  strb w1, [x5], #1
    subs w6, w6, #1
    b.ne 1b
    mov w6, w0
2:  strb w2, [x5], #1
    subs w6, w6, #1
    b.ne 2b
    sub x0, x4, x3
    mov x1, x3
    ret

FN _main
    ENTER 64
    mov x0, #0
    MOV32 x1, ROOM + PAGE
    mov w2, #3                      ; PROT_READ|PROT_WRITE
    mov w3, #0x1002                 ; MAP_ANON|MAP_PRIVATE
    mov w4, #-1
    mov x5, #0
    bl _mmap
    add x19, x0, #ROOM
    adrp x9, wall@PAGE
    str x19, [x9, wall@PAGEOFF]
    mov x0, x19
    mov x1, #PAGE
    mov w2, #0
    bl _mprotect

    ; lookups
    ADR x19, finds
    mov x20, #0
1:  ldp x0, x1, [x19]
    bl find
    ldr w9, [x19, #16]
    cmp w0, w9
    cset x0, eq
    CHECK "find result", x20
    ldr w9, [x19, #20]
    ADR x10, jv
    ldr w10, [x10, #JV_TYPE]
    cmp w9, w10
    cset x0, eq
    CHECK "find type", x20
    ldr x21, [x19, #24]
    cbz x21, 2f
    mov x0, x21
    bl _strlen
    ADR x9, jv
    ldp x1, x2, [x9]
    cmp x0, x2
    cset x0, eq
    CHECK "find length", x20
    ADR x9, jv
    ldp x1, x2, [x9]
    mov x0, x21
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "find bytes", x20
2:  add x20, x20, #1
    add x19, x19, #32
    ADR x9, findsend
    cmp x19, x9
    b.lo 1b

    ; validity
    ADR x19, goods
    mov x20, #0
1:  ldr x0, [x19], #8
    bl valid
    CHECK "valid text", x20
    add x20, x20, #1
    ADR x9, goodsend
    cmp x19, x9
    b.lo 1b
    ADR x19, bads
    mov x20, #0
1:  ldr x0, [x19], #8
    bl valid
    eor w0, w0, #1
    CHECK "malformed text", x20
    add x20, x20, #1
    ADR x9, badsend
    cmp x19, x9
    b.lo 1b
    mov x0, #0
    mov x1, #0
    CKCALL _json_valid
    eor w0, w0, #1
    CHECK "no text", #0

    ; depth: 64 open containers are fine, 65 are not, and thousands do no harm
    mov w0, #64
    mov w1, #'['
    mov w2, #']'
    bl nested
    CKCALL _json_valid
    CHECK "depth 64", #0
    mov w0, #65
    mov w1, #'['
    mov w2, #']'
    bl nested
    CKCALL _json_valid
    eor w0, w0, #1
    CHECK "depth 65", #0
    mov w0, #30000
    mov w1, #'['
    mov w2, #']'
    bl nested
    CKCALL _json_valid
    eor w0, w0, #1
    CHECK "depth 30000", #0
    ; the path does not get around the limit: 0|0|0... into 65 arrays
    ADR x19, big
    mov w9, #64
1:  mov w10, #'0' | '|' << 8
    strh w10, [x19], #2
    subs w9, w9, #1
    b.ne 1b
    mov w10, #'0'
    strh w10, [x19]
    mov w0, #65
    mov w1, #'['
    mov w2, #']'
    bl nested
    ADR x2, big
    ADR x3, jv
    CKCALL _json_find
    cmn w0, #1
    cset x0, eq
    CHECK "deep path", #0

    ; every shorter version of the sample is malformed, for every way to ask
    ADR x0, sample
    bl _strlen
    mov x20, x0
    ADR x0, sample
    bl valid
    CHECK "sample", #0
    mov x21, #0
1:  ADR x0, sample
    mov x1, x21
    bl at_wall
    CKCALL _json_valid
    eor w0, w0, #1
    CHECK "cut sample", x21
    ADR x0, sample
    mov x1, x21
    bl at_wall
    CSTR x2, "nothing"
    ADR x3, jv
    CKCALL _json_find
    cmn w0, #1
    cset x0, eq
    CHECK "cut sample, absent key", x21
    ADR x0, sample
    mov x1, x21
    bl at_wall
    CSTR x2, "last"
    ADR x3, jv
    CKCALL _json_find
    cmn w0, #1
    cset x0, eq
    CHECK "cut sample, last key", x21
    ; the user hash is found only once its closing quote and a following byte are there
    ADR x0, sample
    mov x1, x21
    bl at_wall
    CSTR x2, "DisplayClaims|xui|0|uhs"
    ADR x3, jv
    CKCALL _json_find
    mov w22, w0
    ADR x0, sample
    CSTR x1, "123\""
    bl _strstr
    ADR x9, sample
    sub x9, x0, x9
    add x9, x9, #4                  ; past the quote
    cmp x21, x9
    mov w10, #1
    csinv w9, w10, wzr, hi          ; 1 past it, -1 up to it
    cmp w9, w22
    cset x0, eq
    CHECK "cut sample, user hash", x21
    add x21, x21, #1
    cmp x21, x20
    b.lo 1b
    ; each byte replaced by NUL, 0xff and a quote: no crash, and NUL and 0xff are never valid
    mov x21, #0
2:  ADR x0, sample
    mov x1, x20
    bl at_wall
    mov x23, x0
    strb wzr, [x23, x21]
    CKCALL _json_valid
    eor w0, w0, #1
    CHECK "NUL in the sample", x21
    mov w9, #0xff
    strb w9, [x23, x21]
    mov x0, x23
    mov x1, x20
    CKCALL _json_valid
    eor w0, w0, #1
    CHECK "0xff in the sample", x21
    mov w9, #'"'
    strb w9, [x23, x21]
    mov x0, x23
    mov x1, x20
    CSTR x2, "DisplayClaims|xui|0|uhs"
    ADR x3, jv
    CKCALL _json_find
    add x21, x21, #1
    cmp x21, x20
    b.lo 2b

    ; strings
    ADR x19, strs
    mov x20, #0
1:  ldr x0, [x19]
    CSTR x1, ""
    bl find
    ADR x0, jv
    ADR x1, big
    mov x2, #4096
    CKCALL _json_str
    ldr x9, [x19, #16]
    cmp x0, x9
    cset x0, eq
    CHECK "string length", x20
    ADR x0, big
    ldr x1, [x19, #8]
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "string text", x20
    ; the smallest buffer that fits, and one byte less
    ldr x22, [x19, #16]
    tbnz x22, #63, 2f
    ADR x0, jv
    adrp x9, wall@PAGE
    ldr x9, [x9, wall@PAGEOFF]
    sub x1, x9, #PAGE
    add x2, x22, #1
    CKCALL _json_str
    cmp x0, x22
    cset x0, eq
    CHECK "string, exact room", x20
    ADR x0, jv
    adrp x9, wall@PAGE
    ldr x9, [x9, wall@PAGEOFF]
    sub x1, x9, #PAGE
    mov w10, #0x77
    strb w10, [x1, x22]
    mov x2, x22
    mov x21, x1
    CKCALL _json_str
    cmn x0, #1
    cset x0, eq
    CHECK "string, one byte short", x20
    ldrb w10, [x21, x22]
    cmp w10, #0x77
    cset x0, eq
    CHECK "string stays inside the buffer", x20
2:  add x20, x20, #1
    add x19, x19, #24
    ADR x9, strsend
    cmp x19, x9
    b.lo 1b

    ; numbers
    ADR x19, nums
    mov x20, #0
1:  ldr x0, [x19]
    CSTR x1, ""
    bl find
    str xzr, [sp]
    ADR x0, jv
    mov x1, sp
    CKCALL _json_u64
    ldp x9, x10, [x19, #8]
    ldr x11, [sp]
    cmp x0, x9
    ccmp x11, x10, #0, eq
    cset x0, eq
    CHECK "u64", x20
    add x20, x20, #1
    add x19, x19, #24
    ADR x9, numsend
    cmp x19, x9
    b.lo 1b

    ; quoting, with every buffer size up to the one that fits, right before the wall
    ADR x19, quotes
    mov x20, #0
1:  ldr x0, [x19, #8]
    bl _strlen
    mov x21, x0
    mov x22, #0
2:  adrp x9, wall@PAGE
    ldr x9, [x9, wall@PAGEOFF]
    sub x23, x9, x22
    mov x0, x23
    mov x1, x22
    ldr x2, [x19]
    CKCALL _json_quote
    cmp x22, x21
    csinv x9, x21, xzr, hi
    cmp x0, x9
    cset x0, eq
    CHECK "quote length", x20
    cmp x22, x21
    b.ls 3f
    mov x0, x23
    ldr x1, [x19, #8]
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "quote text", x20
3:  add x22, x22, #1
    add x9, x21, #4
    cmp x22, x9
    b.lo 2b
    add x20, x20, #1
    add x19, x19, #16
    ADR x9, quotesend
    cmp x19, x9
    b.lo 1b

    CSTR x0, "json"
    bl _t_done
    LEAVE
