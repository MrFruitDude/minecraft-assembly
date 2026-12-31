; JSON reader for the sign-in answers. No allocation, no recursion, no globals: any thread may call it.
;
; Strict RFC 8259: no comments, no trailing commas, no raw control characters, valid UTF-8, no lone
; surrogates, at most MAX_DEPTH open containers. When a key appears twice the first one counts.
.include "macros.inc"
.include "contract.inc"

.set MAX_DEPTH, 64                  ; one bit of a register per open container

; Skips white space at p. Goes to `bad` at the end of the text. Leaves the byte in w2.
.macro WS p, end, bad
7:  cmp \p, \end
    b.hs \bad
    ldrb w2, [\p]
    cmp w2, #' '
    b.eq 8f
    cmp w2, #'\n'
    b.eq 8f
    cmp w2, #'\t'
    b.eq 8f
    cmp w2, #'\r'
    b.ne 9f
8:  add \p, \p, #1
    b 7b
9:
.endm

; hex4(x0 p, x1 end) -> w3 value or -1, x0 past the four digits. Clobbers w4, w5.
hex4:
    sub x4, x1, x0
    cmp x4, #4
    b.lo 9f
    mov w3, #0
    mov w5, #4
1:  ldrb w4, [x0], #1
    sub w4, w4, #'0'
    cmp w4, #10
    b.lo 2f
    add w4, w4, #'0'
    orr w4, w4, #0x20
    sub w4, w4, #'a'
    cmp w4, #6
    b.hs 9f
    add w4, w4, #10
2:  orr w3, w4, w3, lsl #4
    subs w5, w5, #1
    b.ne 1b
    ret
9:  mov w3, #-1
    ret

; scan_str(x0 first byte after the quote, x1 end) -> x0 the closing quote, or 0 if the string is
; malformed. Clobbers x2-x10.
scan_str:
    mov x10, x30
1:  cmp x0, x1
    b.hs 9f
    ldrb w2, [x0], #1
    cmp w2, #'"'
    b.eq 8f
    cmp w2, #' '
    b.lo 9f
    cmp w2, #'\\'
    b.eq 5f
    tbz w2, #7, 1b
    ; UTF-8: w5 = bytes to come, w6..w7 = allowed range of the next one
    mov w6, #0x80
    mov w7, #0xbf
    cmp w2, #0xc2
    b.lo 9f
    mov w5, #1
    cmp w2, #0xe0
    b.lo 3f
    mov w5, #2
    mov w8, #0xa0
    csel w6, w8, w6, eq             ; E0: no overlong forms
    cmp w2, #0xed
    mov w8, #0x9f
    csel w7, w8, w7, eq             ; ED: no surrogates
    cmp w2, #0xf0
    b.lo 3f
    mov w5, #3
    mov w8, #0x90
    csel w6, w8, w6, eq             ; F0: no overlong forms
    cmp w2, #0xf4
    b.hi 9f
    mov w8, #0x8f
    csel w7, w8, w7, eq             ; F4: nothing over U+10FFFF
3:  cmp x0, x1
    b.hs 9f
    ldrb w2, [x0], #1
    cmp w2, w6
    b.lo 9f
    cmp w2, w7
    b.hi 9f
    mov w6, #0x80
    mov w7, #0xbf
    subs w5, w5, #1
    b.ne 3b
    b 1b
5:  cmp x0, x1
    b.hs 9f
    ldrb w2, [x0], #1
    cmp w2, #'u'
    b.eq 6f
    adrp x4, Lescapes@PAGE          ; one of the eight short escapes
    add x4, x4, Lescapes@PAGEOFF
4:  ldrb w5, [x4], #2
    cbz w5, 9f
    cmp w5, w2
    b.ne 4b
    b 1b
6:  bl hex4
    tbnz w3, #31, 9f
    lsr w4, w3, #10
    cmp w4, #0x37                   ; a low surrogate first
    b.eq 9f
    cmp w4, #0x36                   ; a high one needs its low half
    b.ne 1b
    sub x4, x1, x0
    cmp x4, #2
    b.lo 9f
    ldrb w4, [x0], #1
    cmp w4, #'\\'
    b.ne 9f
    ldrb w4, [x0], #1
    cmp w4, #'u'
    b.ne 9f
    bl hex4
    tbnz w3, #31, 9f
    lsr w4, w3, #10
    cmp w4, #0x37
    b.eq 1b
9:  mov x0, #0
    ret x10
8:  sub x0, x0, #1
    ret x10

; next_char(x0 p) -> w2 = its UTF-8 bytes, lowest first, w3 = how many, x0 past it. p is inside a
; string that scan_str accepted. A raw byte comes back as it is. Clobbers x4-x9.
next_char:
    mov x9, x30
    ldrb w2, [x0], #1
    mov w3, #1
    cmp w2, #'\\'
    b.eq 1f
    ret
1:  ldrb w2, [x0], #1
    cmp w2, #'u'
    b.eq 3f
    adrp x4, Lescapes@PAGE
    add x4, x4, Lescapes@PAGEOFF
2:  ldrb w5, [x4], #2
    cmp w5, w2
    b.ne 2b
    ldurb w2, [x4, #-1]
    ret
3:  add x1, x0, #10                 ; scan_str checked the digits already
    bl hex4
    mov w6, w3
    lsr w4, w6, #10
    cmp w4, #0x36
    b.ne 4f
    add x0, x0, #2
    add x1, x0, #4
    bl hex4
    and w6, w6, #0x3ff
    and w3, w3, #0x3ff
    orr w6, w3, w6, lsl #10
    add w6, w6, #0x10, lsl #12
4:  mov w3, #1
    mov w2, w6
    cmp w6, #0x80
    b.lo 7f
    and w4, w6, #0x3f               ; last byte
    orr w4, w4, #0x80
    ubfx w5, w6, #6, #6
    cmp w6, #0x800
    b.hs 5f
    orr w2, w5, #0xc0
    orr w2, w2, w4, lsl #8
    mov w3, #2
    b 7f
5:  orr w5, w5, #0x80               ; last but one
    ubfx w7, w6, #12, #6
    lsr w8, w6, #16
    cbnz w8, 6f
    orr w2, w7, #0xe0
    orr w2, w2, w5, lsl #8
    orr w2, w2, w4, lsl #16
    mov w3, #3
    b 7f
6:  orr w7, w7, #0x80
    lsr w2, w6, #18
    orr w2, w2, #0xf0
    orr w2, w2, w7, lsl #8
    orr w2, w2, w5, lsl #16
    orr w2, w2, w4, lsl #24
    mov w3, #4
7:  ret x9

; skip(x0 p, x1 end, w2 open containers around it) -> x0 past the value at p, or 0 if it is
; malformed. The caller checks what follows: a number at the end of a cut-off text looks whole here.
; Clobbers x2-x15.
skip:
    mov x14, x30
    mov w13, w2
    mov w12, w2
    mov x11, #0                     ; bit 0 = innermost container, 1 = object
Lvalue:
    WS x0, x1, Lskipbad
    cmp w2, #'"'
    b.eq Lstring
    cmp w2, #'{'
    b.eq Lobject
    cmp w2, #'['
    b.eq Larray
    cmp w2, #'-'
    b.eq Lnumber
    sub w3, w2, #'0'
    cmp w3, #10
    b.lo Lnumber
    adrp x3, Lwords@PAGE            ; true, false, null: length, then the text
    add x3, x3, Lwords@PAGEOFF
1:  ldrb w4, [x3], #1
    cbz w4, Lskipbad
    ldrb w5, [x3]
    cmp w5, w2
    b.eq 2f
    add x3, x3, x4
    b 1b
2:  sub x5, x1, x0
    cmp x5, x4
    b.lo Lskipbad
3:  ldrb w5, [x3], #1
    ldrb w6, [x0], #1
    cmp w5, w6
    b.ne Lskipbad
    subs x4, x4, #1
    b.ne 3b
    b Lafter
Lstring:
    add x0, x0, #1
    bl scan_str
    cbz x0, Lskipbad
    add x0, x0, #1
    b Lafter
Lobject:
    add w12, w12, #1
    cmp w12, #MAX_DEPTH
    b.hi Lskipbad
    lsl x11, x11, #1
    orr x11, x11, #1
    add x0, x0, #1
    WS x0, x1, Lskipbad
    cmp w2, #'}'
    b.eq Lclose
Lkey:
    WS x0, x1, Lskipbad
    cmp w2, #'"'
    b.ne Lskipbad
    add x0, x0, #1
    bl scan_str
    cbz x0, Lskipbad
    add x0, x0, #1
    WS x0, x1, Lskipbad
    cmp w2, #':'
    b.ne Lskipbad
    add x0, x0, #1
    b Lvalue
Larray:
    add w12, w12, #1
    cmp w12, #MAX_DEPTH
    b.hi Lskipbad
    lsl x11, x11, #1
    add x0, x0, #1
    WS x0, x1, Lskipbad
    cmp w2, #']'
    b.eq Lclose
    b Lvalue
; -? (0 | [1-9][0-9]*) (. [0-9]+)? ([eE] [+-]? [0-9]+)?
Lnumber:
    cmp w2, #'-'
    cinc x0, x0, eq
    cmp x0, x1
    b.hs Lskipbad
    ldrb w2, [x0]
    cmp w2, #'0'
    b.ne 1f
    add x0, x0, #1
    b 2f
1:  bl digits
    cbz w3, Lskipbad
2:  cmp x0, x1
    b.hs 5f
    ldrb w2, [x0]
    cmp w2, #'.'
    b.ne 3f
    add x0, x0, #1
    bl digits
    cbz w3, Lskipbad
    cmp x0, x1
    b.hs 5f
    ldrb w2, [x0]
3:  orr w2, w2, #0x20
    cmp w2, #'e'
    b.ne 5f
    add x0, x0, #1
    cmp x0, x1
    b.hs Lskipbad
    ldrb w2, [x0]
    cmp w2, #'+'
    b.eq 4f
    cmp w2, #'-'
    b.ne 6f
4:  add x0, x0, #1
6:
    bl digits
    cbz w3, Lskipbad
5:
Lafter:
    cmp w12, w13
    b.eq Lskipok
    WS x0, x1, Lskipbad
    cmp w2, #','
    b.eq 2f
    cmp w2, #'}'
    b.eq 1f
    cmp w2, #']'
    b.ne Lskipbad
    tbnz x11, #0, Lskipbad
    b Lclose
1:  tbz x11, #0, Lskipbad
Lclose:
    add x0, x0, #1
    lsr x11, x11, #1
    sub w12, w12, #1
    b Lafter
2:  add x0, x0, #1
    tbnz x11, #0, Lkey
    b Lvalue
Lskipok:
    ret x14
Lskipbad:
    mov x0, #0
    ret x14

; digits(x0 p, x1 end) -> x0 past the digits, w3 how many. Clobbers w4.
digits:
    mov w3, #0
1:  cmp x0, x1
    b.hs 2f
    ldrb w4, [x0]
    sub w4, w4, #'0'
    cmp w4, #10
    b.hs 2f
    add x0, x0, #1
    add w3, w3, #1
    b 1b
2:  ret

; _json_valid(text, len) -> 1 if the whole text is one JSON value
FN _json_valid
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz x0, 5f
    add x1, x0, x1
    mov w2, #0
    bl skip
    cbz x0, 5f
    WS x0, x1, 3f                   ; only white space may follow
5:  mov w0, #0
    b 4f
3:  mov w0, #1
4:  ldp x29, x30, [sp], #16
    ret

; _json_find(text, len, path, JV *out) -> 1 found, 0 absent, -1 malformed before it was found.
; The empty path is the whole text. 0 also says that the whole text is valid JSON.
FN _json_find
    ENTER 0
    mov x19, x0
    add x20, x0, x1                 ; end
    mov x21, x2                     ; what is left of the path
    mov x22, x3
    mov x23, x0                     ; p
    mov w24, #0                     ; open containers
    cbz x0, Lfindbad
    ldrb w9, [x21]
    cbz w9, Ltarget
Lpart:
    WS x23, x20, Lfindbad
    cmp w2, #'{'
    b.eq Linobject
    cmp w2, #'['
    b.eq Linarray
    b Labsent

Linobject:
    add w24, w24, #1
    cmp w24, #MAX_DEPTH
    b.hi Lfindbad
    add x23, x23, #1
    WS x23, x20, Lfindbad
    cmp w2, #'}'
    b.eq Labsent
Lmember:
    WS x23, x20, Lfindbad
    cmp w2, #'"'
    b.ne Lfindbad
    add x25, x23, #1                ; the key
    mov x0, x25
    mov x1, x20
    bl scan_str
    cbz x0, Lfindbad
    mov x26, x0
    add x23, x0, #1
    WS x23, x20, Lfindbad
    cmp w2, #':'
    b.ne Lfindbad
    add x23, x23, #1
    ; compare the unescaped key with this part of the path
    mov x27, x21
1:  cmp x25, x26
    b.hs 3f
    mov x0, x25
    bl next_char
    mov x25, x0
2:  ldrb w9, [x27]
    cbz w9, Lnextmember
    cmp w9, #'|'
    b.eq Lnextmember
    and w10, w2, #0xff
    cmp w9, w10
    b.ne Lnextmember
    add x27, x27, #1
    lsr w2, w2, #8
    subs w3, w3, #1
    b.ne 2b
    b 1b
3:  ldrb w9, [x27]
    cbz w9, Lmatch
    cmp w9, #'|'
    b.eq Lmatch
Lnextmember:
    mov x0, x23
    mov x1, x20
    mov w2, w24
    bl skip
    cbz x0, Lfindbad
    mov x23, x0
    WS x23, x20, Lfindbad
    cmp w2, #'}'
    b.eq Labsent
    cmp w2, #','
    b.ne Lfindbad
    add x23, x23, #1
    b Lmember
; x27 = end of the matched part
Lmatch:
    mov x21, x27
    ldrb w9, [x21]
    cbz w9, Ltarget
    add x21, x21, #1
    b Lpart

Linarray:
    ; the part must be a decimal index
    mov x27, x21
    mov x25, #0
    mov x10, #10
1:  ldrb w9, [x27]
    cbz w9, 2f
    cmp w9, #'|'
    b.eq 2f
    sub w9, w9, #'0'
    cmp w9, #10
    b.hs Labsent
    madd x25, x25, x10, x9
    lsr x11, x25, #40               ; no text has that many elements
    cbnz x11, Labsent
    add x27, x27, #1
    b 1b
2:  cmp x27, x21
    b.eq Labsent
    add w24, w24, #1
    cmp w24, #MAX_DEPTH
    b.hi Lfindbad
    add x23, x23, #1
    WS x23, x20, Lfindbad
    cmp w2, #']'
    b.eq Labsent
3:  cbz x25, Lmatch
    sub x25, x25, #1
    mov x0, x23
    mov x1, x20
    mov w2, w24
    bl skip
    cbz x0, Lfindbad
    mov x23, x0
    WS x23, x20, Lfindbad
    cmp w2, #']'
    b.eq Labsent
    cmp w2, #','
    b.ne Lfindbad
    add x23, x23, #1
    b 3b

Ltarget:
    WS x23, x20, Lfindbad
    mov w25, w2
    mov x0, x23
    mov x1, x20
    mov w2, w24
    bl skip
    cbz x0, Lfindbad
    mov x26, x0
    ; what follows must fit: `12abc` is not a 12
    WS x0, x20, 4f
    cbz w24, Lfindbad
    cmp w2, #','
    b.eq 5f
    cmp w2, #'}'
    b.eq 5f
    cmp w2, #']'
    b.ne Lfindbad
    b 5f
4:  cbnz w24, Lfindbad
5:  sub x9, x26, x23
    mov w10, w25                    ; { [ t f n and digits become the JV_TYPE letter
    cmp w25, #'"'
    b.ne 6f
    add x23, x23, #1
    sub x9, x9, #2
    mov w10, #'s'
    b 7f
6:  mov w11, #'o'
    cmp w25, #'{'
    csel w10, w11, w10, eq
    mov w11, #'a'
    cmp w25, #'['
    csel w10, w11, w10, eq
    mov w11, #'z'
    cmp w25, #'n'
    csel w10, w11, w10, eq
    mov w11, #'n'
    cmp w25, #'9'
    csel w10, w11, w10, ls
7:  stp x23, x9, [x22, #JV_PTR]
    str w10, [x22, #JV_TYPE]
    mov w0, #1
    b Lfinddone
Labsent:
    mov x0, x19
    sub x1, x20, x19
    bl _json_valid
    sub w0, w0, #1
    b Lfinddone
Lfindbad:
    mov w0, #-1
Lfinddone:
    LEAVE

; _json_str(const JV*, out, cap) -> length, or -1 if it is not a string, does not fit or holds a
; NUL character, which would cut the C string short. out is then empty when cap allows it.
FN _json_str
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x12, x1                     ; out
    mov x13, x1
    cbz x2, 9f
    add x14, x1, x2                 ; end of out
    ldr w9, [x0, #JV_TYPE]
    cmp w9, #'s'
    b.ne 8f
    ldp x10, x11, [x0, #JV_PTR]
    add x11, x10, x11
1:  cmp x10, x11
    b.hs 3f
    mov x0, x10
    bl next_char
    mov x10, x0
2:  and w4, w2, #0xff
    cbz w4, 8f
    sub x5, x14, x13                ; room for this byte and the NUL
    cmp x5, #2
    b.lo 8f
    strb w4, [x13], #1
    lsr w2, w2, #8
    subs w3, w3, #1
    b.ne 2b
    b 1b
3:  strb wzr, [x13]
    sub x0, x13, x12
    ldp x29, x30, [sp], #16
    ret
8:  strb wzr, [x12]
9:  mov x0, #-1
    ldp x29, x30, [sp], #16
    ret

; _json_u64(const JV*, u64 *out) -> 1, or 0 if it is not a whole number from 0 to 2^64-1 written
; without sign, fraction or exponent
FN _json_u64
    ldr w9, [x0, #JV_TYPE]
    cmp w9, #'n'
    b.ne 9f
    ldp x10, x11, [x0, #JV_PTR]
    cbz x11, 9f
    mov x12, #0
    mov x13, #10
1:  ldrb w14, [x10], #1
    sub w14, w14, #'0'
    cmp w14, #10
    b.hs 9f
    umulh x15, x12, x13
    cbnz x15, 9f
    mul x12, x12, x13
    adds x12, x12, x14
    b.cs 9f
    subs x11, x11, #1
    b.ne 1b
    str x12, [x1]
    mov w0, #1
    ret
9:  mov w0, #0
    ret

; _json_quote(out, cap, cstr) -> length of the text as a JSON string with quotes, or -1
FN _json_quote
    mov x9, x0
    cbz x1, 9f
    add x10, x0, x1                 ; end of out
    adrp x11, Lhex@PAGE
    add x11, x11, Lhex@PAGEOFF
    sub x12, x10, x9
    cmp x12, #3                     ; two quotes and the NUL
    b.lo 8f
    mov w3, #'"'
    strb w3, [x9], #1
1:  sub x12, x10, x9
    cmp x12, #8                     ; the longest escape, the quote and the NUL
    b.lo 5f
2:  ldrb w3, [x2], #1
    cbz w3, 6f
    cmp w3, #'"'
    b.eq 3f
    cmp w3, #'\\'
    b.eq 3f
    cmp w3, #' '
    b.lo 4f
    strb w3, [x9], #1
    b 1b
3:  mov w4, #'\\'
    strb w4, [x9], #1
    strb w3, [x9], #1
    b 1b
4:  mov w4, #'\\' | 'u' << 8        ; \u00XX
    strh w4, [x9], #2
    mov w4, #'0' | '0' << 8
    strh w4, [x9], #2
    lsr w4, w3, #4
    ldrb w4, [x11, w4, uxtw]
    strb w4, [x9], #1
    and w4, w3, #15
    ldrb w4, [x11, w4, uxtw]
    strb w4, [x9], #1
    b 1b
; near the end: how much this one needs, with the quote and the NUL after it
5:  ldrb w3, [x2]
    cbz w3, 2b
    mov x4, #3
    mov x5, #4
    cmp w3, #'"'
    csel x4, x5, x4, eq
    cmp w3, #'\\'
    csel x4, x5, x4, eq
    mov x5, #8
    cmp w3, #' '
    csel x4, x5, x4, lo
    cmp x12, x4
    b.hs 2b
8:  strb wzr, [x0]
9:  mov x0, #-1
    ret
6:  mov w3, #'"'
    strb w3, [x9], #1
    strb wzr, [x9]
    sub x0, x9, x0
    ret

.section __TEXT,__const
Lescapes:                           ; the letter after the backslash, what it means
    .byte '"', '"', '\\', '\\', '/', '/', 'b', 8, 'f', 12, 'n', 10, 'r', 13, 't', 9, 0, 0
Lwords:
    .byte 4
    .ascii "true"
    .byte 5
    .ascii "false"
    .byte 4
    .ascii "null"
    .byte 0
Lhex:
    .ascii "0123456789abcdef"
