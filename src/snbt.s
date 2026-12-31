; SNBT text to NBT bytes: the data a command carries ({Health:5f}, [damage=3], {"text":"hi"}). command.s has checked the
; text already and reports what is wrong with it; this second pass only writes, and gives 0 for whatever it cannot.
; Grammar and number types: crates/horizon-core/src/nbt_snbt.rs. A list of different types is written as compounds
; {"": value}, as ListTag does. Needs nbt.s. Any thread.
;   _snbt_compound(cstr, NW*) -> w0 1 or 0: the whole text is one compound, written as an unnamed root
;   _snbt_value(cstr, NW*, cstr name) -> w0 its type or 0: any value, as a named tag of the compound that is open
;   _snbt_comps(cstr, NW*) -> w0 1 or 0: "[type=value,!type]" behind an item, as the compound of a component patch:
;       full names, a removed one as an empty compound under "!minecraft:type"
;   _comp_ids(const NV *patch, NW *out) -> w0 1 or 0: that compound once more, the ids inside its values in full as well
;   _comp_full(const NV *patch, NW *out) -> w0 1: the same, 0: nothing in it needs that, out was not touched
; \N{NAME} is not known here and gives 0. So does a number that does not fit its type.
.include "macros.inc"

.set NW_BUF, 0
.set NW_LEN, 8
.set MAXDEPTH, 512
; of nbt.s
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_INT, 3
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
; x19 the text, x20 the NW, w21 depth in every function below that says "state"

.text
FN _snbt_compound
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w21, #0
    mov w9, #10                              ; type, u16 length of the name
    str w9, [sp]
    mov x0, x20
    mov x1, sp
    mov x2, #3
    bl _nbtw_raw
    bl Lpay
    cmp w0, #10
    b.ne 8f
    bl Latend
    LEAVE
8:  mov w0, #0
    LEAVE

FN _snbt_value
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
    mov x22, x2
    mov x0, x2
    bl _strlen
    mov x1, x0
    mov x0, x22
    bl Lhead
    mov x22, x0
    bl Lpay
    cbz w0, 9f
    mov w23, w0
    ldr x9, [x20, #NW_BUF]
    strb w0, [x9, x22]
    bl Latend
    cmp w0, #0
    csel w0, w23, wzr, ne
9:  LEAVE

FN _snbt_comps
    ENTER 272
    mov x19, x0
    mov x20, x1
    mov w21, #0
    mov w9, #10
    str w9, [sp]
    mov x0, x20
    mov x1, sp
    mov x2, #3
    bl _nbtw_raw
    bl Lws
    cmp w0, #'['
    b.ne 8f
    add x19, x19, #1
1:  bl Lws
    cmp w0, #']'
    b.eq 7f
    mov x24, sp                              ; the name: "!", "minecraft:" when there is no namespace, the rest
    mov w25, #0
    cmp w0, #'!'
    b.ne 2f
    mov w25, #1
    strb w0, [x24], #1
    add x19, x19, #1
    bl Lws
2:  mov x26, x19
    mov w10, #0
3:  ldrb w9, [x19]
    cmp w9, #':'
    cinc w10, w10, eq
    b.eq 4f
    cmp w9, #'/'
    b.eq 4f
    bl Lplainchar
    b.ne 5f
4:  add x19, x19, #1
    b 3b
5:  sub x27, x19, x26
    sub x9, x27, #1                          ; 1..200 characters
    cmp x9, #200
    b.hs 8f
    cbnz w10, 6f
    CSTR x1, "minecraft:"
    ldr x9, [x1]
    ldrh w10, [x1, #8]
    str x9, [x24], #8
    strh w10, [x24], #2
6:  mov x0, x24
    mov x1, x26
    mov x2, x27
    bl _memcpy
    add x24, x24, x27
    mov x0, sp
    sub x1, x24, x0
    bl Lhead
    mov x22, x0
    mov w0, #10
    cbz w25, 61f
    ldr x9, [x20, #NW_BUF]
    strb w0, [x9, x22]
    bl Lzero
    b 62f
61: bl Lws
    cmp w0, #'='
    b.ne 8f
    add x19, x19, #1
    bl Lpay
    cbz w0, 9f
    ldr x9, [x20, #NW_BUF]
    strb w0, [x9, x22]
62: bl Lws
    cmp w0, #','
    b.ne 63f
    add x19, x19, #1
    b 1b
63: cmp w0, #']'
    b.ne 8f
7:  add x19, x19, #1
    bl Lzero
    bl Latend
    LEAVE
8:  mov w0, #0
9:  LEAVE

; ---- small parts, state
Lws:                                         ; -> w0 the next character that is no white space
    ldrb w0, [x19]
    cmp w0, #' '
    b.eq 1f
    sub w9, w0, #9
    cmp w9, #4
    b.hi 2f
1:  add x19, x19, #1
    b Lws
2:  ret
Latend:                                      ; -> w0 1 when nothing follows
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lws
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
Lplainchar:                                  ; w9 a character -> eq when it may stand in an unquoted string. Clobbers w11, w12
    orr w11, w9, #0x20
    sub w11, w11, #'a'
    cmp w11, #26
    b.lo 1f
    sub w11, w9, #'0'
    cmp w11, #10
    b.lo 1f
    cmp w9, #'_'
    mov w12, #'-'
    ccmp w9, w12, #4, ne
    mov w12, #'.'
    ccmp w9, w12, #4, ne
    mov w12, #'+'
    ccmp w9, w12, #4, ne
    ret
1:  cmp w9, w9
    ret
Lzero:                                       ; a 0 byte: TAG_End
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str xzr, [sp, #16]
    mov x0, x20
    add x1, sp, #16
    mov x2, #1
    bl _nbtw_raw
    ldp x29, x30, [sp], #32
    ret
; Lnum(x0 value, w1 bytes): big-endian
Lnum:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    rev x0, x0
    str x0, [sp, #16]
    mov w2, w1
    add x1, sp, #24
    sub x1, x1, x2
    mov x0, x20
    bl _nbtw_raw
    ldp x29, x30, [sp], #32
    ret
; Lhead(x0 name, x1 length) -> x0 where its type byte is, still 0
Lhead:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr x9, [x20, #NW_LEN]
    str x9, [sp, #32]
    bl Lzero
    ldp x0, x1, [sp, #16]
    bl Lstr
    ldr x0, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; Lstr(x0 UTF-8, x1 length): the payload of a string, in Java's modified UTF-8: characters above U+FFFF are two
; surrogates of three bytes each
Lstr:
    ENTER 16
    mov x22, x0
    add x23, x0, x1
    ldr x24, [x20, #NW_LEN]
    mov x0, #0
    mov w1, #2
    bl Lnum
1:  mov x25, x22                             ; a run without such characters
2:  cmp x25, x23
    b.hs 3f
    ldrb w9, [x25]
    cmp w9, #0xf0
    b.hs 3f
    add x25, x25, #1
    b 2b
3:  subs x2, x25, x22
    b.eq 4f
    mov x0, x20
    mov x1, x22
    bl _nbtw_raw
4:  mov x22, x25
    cmp x22, x23
    b.hs 6f
    ldr w9, [x22], #4                        ; 11110aaa 10bbbbbb 10cccccc 10dddddd
    and w10, w9, #7
    ubfx w11, w9, #8, #6
    ubfx w12, w9, #16, #6
    ubfx w13, w9, #24, #6
    orr w10, w11, w10, lsl #6
    orr w10, w12, w10, lsl #6
    orr w10, w13, w10, lsl #6
    sub w10, w10, #0x10, lsl #12
    lsr w11, w10, #10
    mov w12, #0xd800
    orr w0, w11, w12
    and w11, w10, #0x3ff
    mov w12, #0xdc00
    orr w26, w11, w12
    mov x1, sp
    bl Lthree
    mov w0, w26
    bl Lthree
    mov x0, x20
    mov x1, sp
    mov x2, #6
    bl _nbtw_raw
    b 1b
6:  ldr x9, [x20, #NW_LEN]
    sub x9, x9, x24
    sub x9, x9, #2
    ldr x10, [x20, #NW_BUF]
    add x10, x10, x24
    rev16 w9, w9
    strh w9, [x10]
    LEAVE
Lthree:                                      ; (w0 code unit, x1 to) three bytes, x1 behind them. Leaf
    lsr w9, w0, #12
    orr w9, w9, #0xe0
    strb w9, [x1], #1
    ubfx w9, w0, #6, #6
    orr w9, w9, #0x80
    strb w9, [x1], #1
    and w9, w0, #0x3f
    orr w9, w9, #0x80
    strb w9, [x1], #1
    ret

; Lpay, state: reads one value and writes its payload -> w0 its type, 0 when it could not
Lpay:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x22, x23, [sp, #16]
    stp x24, x25, [sp, #32]
    stp x26, x27, [sp, #48]
    cmp w21, #MAXDEPTH
    b.hi 80f
    add w21, w21, #1
    bl Lws
    cmp w0, #'{'
    b.eq 10f
    cmp w0, #'['
    b.eq 20f
    cmp w0, #'"'
    b.eq 1f
    cmp w0, #'\''
    b.eq 1f
    sub w9, w0, #'0'
    cmp w9, #10
    b.lo 2f
    sub w9, w0, #'+'
    cmp w9, #3
    b.hi 3f
    cmp w9, #1
    b.ne 2f
3:  bl Lword
    b 90f
1:  bl Lquoted                               ; x0 text, x1 length; x0 is ours to free
    cbz x0, 80f
    mov x22, x0
    bl Lstr
    mov x0, x22
    bl _free
    mov w0, #8
    b 90f
2:  mov w0, #0
    bl Lnumber                               ; w0 type, x1 bits
    cbz w0, 80f
    mov w22, w0
    mov x0, x1
    ADR x9, Lsizes
    ldrb w1, [x9, w22, uxtw]
    bl Lnum
    mov w0, w22
    b 90f

    ; a compound
10: add x19, x19, #1
11: bl Lws
    cmp w0, #'}'
    b.eq 17f
    mov x26, #0
    cmp w0, #'"'
    b.eq 12f
    cmp w0, #'\''
    b.eq 12f
    mov x22, x19                             ; a plain key
13: ldrb w9, [x19]
    bl Lplainchar
    b.ne 14f
    add x19, x19, #1
    b 13b
14: mov x0, x22
    sub x1, x19, x22
    b 15f
12: bl Lquoted
    cbz x0, 80f
    mov x26, x0
15: cbz x1, 80f
    bl Lhead
    mov x23, x0
    mov x0, x26
    bl _free
    bl Lws
    cmp w0, #':'
    b.ne 80f
    add x19, x19, #1
    bl Lpay
    cbz w0, 80f
    ldr x9, [x20, #NW_BUF]
    strb w0, [x9, x23]
    bl Lws
    cmp w0, #','
    b.ne 16f
    add x19, x19, #1
    b 11b
16: cmp w0, #'}'
    b.ne 80f
17: add x19, x19, #1
    bl Lzero
    mov w0, #10
    b 90f

    ; an array: a letter and a ; behind the bracket
20: add x19, x19, #1
    bl Lws
    mov w22, #1                              ; bytes of an element, the array's type
    mov w23, #7
    cmp w0, #'B'
    b.eq 21f
    mov w22, #4
    mov w23, #11
    cmp w0, #'I'
    b.eq 21f
    mov w22, #8
    mov w23, #12
    cmp w0, #'L'
    b.ne 30f
21: mov x24, x19
    add x19, x19, #1
    bl Lws
    cmp w0, #';'
    b.eq 22f
    mov x19, x24
    b 30f
22: add x19, x19, #1
    ldr x24, [x20, #NW_LEN]
    mov w25, #0
    mov x0, #0
    mov w1, #4
    bl Lnum
23: bl Lws
    cmp w0, #']'
    b.eq 25f
    cmp w23, #11                             ; 7 bytes, 11 ints, 12 longs: elements of type 1, 3, 4
    sub w9, w23, #8
    mov w0, #1
    csel w0, w0, w9, lo
    bl Lnumber
    cbz w0, 80f
    mov x0, x1
    mov w1, w22
    bl Lnum
    add w25, w25, #1
    bl Lws
    cmp w0, #','
    b.ne 24f
    add x19, x19, #1
    b 23b
24: cmp w0, #']'
    b.ne 80f
25: add x19, x19, #1
    ldr x9, [x20, #NW_BUF]
    add x9, x9, x24
    rev w10, w25
    str w10, [x9]
    mov w0, w23
    b 90f

    ; a list: tried as one of a single type first, then once more with every other value wrapped
30: mov x24, x19
    ldr x25, [x20, #NW_LEN]
    mov w23, #0                              ; 1 = wrapped
31: mov x19, x24
    str x25, [x20, #NW_LEN]
    mov w22, #0                              ; type of the elements
    mov w26, #0
    mov x0, #0                               ; type and count come later
    mov w1, #5
    bl Lnum
32: bl Lws
    cmp w0, #']'
    b.eq 39f
    cbz w23, 35f
    ; {"": value}, unless it is a compound
    cmp w0, #'{'
    b.eq 35f
    ldr x27, [x20, #NW_LEN]
    mov x0, #0
    mov w1, #3
    bl Lnum
    bl Lpay
    cbz w0, 80f
    ldr x9, [x20, #NW_BUF]
    strb w0, [x9, x27]
    bl Lzero
    mov w0, #10
    b 36f
35: ldr x27, [x20, #NW_LEN]
    bl Lpay
    cbz w0, 80f
36: cmp w22, #0
    csel w22, w0, w22, eq
    cmp w0, w22
    b.eq 37f
    mov w23, #1                              ; another type
    b 31b
37: add w26, w26, #1
    bl Lws
    cmp w0, #','
    b.ne 38f
    add x19, x19, #1
    b 32b
38: cmp w0, #']'
    b.ne 80f
39: add x19, x19, #1
    ldr x9, [x20, #NW_BUF]
    add x9, x9, x25
    strb w22, [x9]
    rev w10, w26
    str w10, [x9, #1]
    mov w0, #9
    b 90f
80: mov w0, #0
90: sub w21, w21, #1
    ldp x22, x23, [sp, #16]
    ldp x24, x25, [sp, #32]
    ldp x26, x27, [sp, #48]
    ldp x29, x30, [sp], #64
    ret
.section __TEXT,__const
Lsizes: .byte 0, 1, 2, 4, 8, 4, 8
Lescs:  .byte 'b', 8, 's', ' ', 't', 9, 'n', 10, 'f', 12, 'r', 13, '\\', '\\', '\'', '\'', '"', '"', 0, 0
.text

; Lquoted, state: the string at its quote -> x0 malloc'd UTF-8 text, x1 its length; x0 0 when it could not
Lquoted:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x22, x23, [sp, #16]
    stp x24, x25, [sp, #32]
    stp x26, x27, [sp, #48]
    mov x0, x19
    bl _strlen
    add x0, x0, #8                           ; escapes only get shorter
    bl _malloc
    mov x22, x0
    mov x23, x0
    ldrb w24, [x19], #1
1:  ldrb w9, [x19], #1
    cbz w9, 8f
    cmp w9, w24
    b.eq 7f
    cmp w9, #'\\'
    b.eq 2f
    strb w9, [x23], #1
    b 1b
2:  bl Lws
    add x19, x19, #1
    mov w25, #2
    cmp w0, #'x'
    b.eq 4f
    mov w25, #4
    cmp w0, #'u'
    b.eq 4f
    mov w25, #8
    cmp w0, #'U'
    b.eq 4f
    ADR x9, Lescs
3:  ldrb w10, [x9], #2
    cbz w10, 8f
    cmp w10, w0
    b.ne 3b
    ldurb w10, [x9, #-1]
    strb w10, [x23], #1
    b 1b
4:  mov w26, #0
5:  ldrb w9, [x19], #1
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 51f
    orr w10, w9, #0x20
    sub w10, w10, #'a'
    cmp w10, #6
    b.hs 8f
    add w10, w10, #10
51: orr w26, w10, w26, lsl #4
    subs w25, w25, #1
    b.ne 5b
    lsr w9, w26, #16
    cmp w9, #0x11
    b.hs 8f
    cbz w26, 54f                             ; Java writes a 0 as two bytes
    ; half a surrogate pair stands as three bytes of its own, and two of them are what Java writes for a pair
    ; w26 as UTF-8
    cmp w26, #0x80
    b.hs 54f
    strb w26, [x23], #1
    b 1b
54: cmp w26, #0x800
    b.hs 55f
    lsr w9, w26, #6
    orr w9, w9, #0xc0
    b 57f
55: cmp w26, #0x10, lsl #12
    b.hs 56f
    lsr w9, w26, #12
    orr w9, w9, #0xe0
    b 58f
56: lsr w9, w26, #18
    orr w9, w9, #0xf0
    strb w9, [x23], #1
    ubfx w9, w26, #12, #6
    orr w9, w9, #0x80
58: strb w9, [x23], #1
    ubfx w9, w26, #6, #6
    orr w9, w9, #0x80
57: strb w9, [x23], #1
    and w9, w26, #0x3f
    orr w9, w9, #0x80
    strb w9, [x23], #1
    b 1b
7:  mov x0, x22
    sub x1, x23, x22
    MOV32 w9, 65535
    cmp x1, x9
    b.ls 9f
8:  mov x0, x22
    bl _free
    mov x0, #0
9:  ldp x22, x23, [sp, #16]
    ldp x24, x25, [sp, #32]
    ldp x26, x27, [sp, #48]
    ldp x29, x30, [sp], #80
    ret

; Lnumber(w0 0, or in an array the type of its elements), state: a number -> w0 type 1-6, x1 its bits; w0 0 when it is
; none or does not fit. White space may stand between all of its parts. nbt_snbt.rs float, integer_literal and
; create_integer
.set NB_ROOM, 256                            ; digits of one number
Lnumber:
    ENTER NB_ROOM+16
    mov w26, w0
    mov x22, x19
    cbnz w26, 10f
    ; a float: digits, a point, an exponent, f or d; at least one of the last three
    mov x24, sp
    bl Lsign
    mov w23, w0
    mov w0, #10
    bl Ldigits
    tbnz w0, #31, 80f
    mov w25, w0                              ; bit 0 digits in front, bit 1 it is a float
    bl Lws
    cmp w0, #'.'
    b.ne 2f
    add x19, x19, #1
    strb w0, [x24], #1
    mov w0, #10
    bl Ldigits
    tbnz w0, #31, 80f
    orr w0, w0, w25
    cbz w0, 80f
    mov w25, #3
2:  cbz w25, 10f
    bl Lws
    orr w9, w0, #0x20
    cmp w9, #'e'
    b.ne 3f
    add x19, x19, #1
    strb w9, [x24], #1
    bl Lsign
    mov w9, #'-'
    strb w9, [x24]
    add x24, x24, w0, uxtw
    mov w0, #10
    bl Ldigits
    cmp w0, #1
    b.ne 80f
    mov w25, #3
    bl Lws
    orr w9, w0, #0x20
3:  strb wzr, [x24]
    cmp w9, #'f'
    b.eq 5f
    cmp w9, #'d'
    b.eq 4f
    tbz w25, #1, 10f
    b 41f
4:  add x19, x19, #1
41: mov x0, sp
    mov x1, #0
    bl _strtod
    fneg d1, d0
    cmp w23, #0
    fcsel d0, d1, d0, ne
    fmov x1, d0
    fcmp d0, #0.0                            ; -0.0 is 0.0
    csel x1, xzr, x1, eq
    ubfx x9, x1, #52, #11
    cmp x9, #0x7ff
    b.eq 80f
    mov w0, #6
    b 90f
5:  add x19, x19, #1
    mov x0, sp
    mov x1, #0
    bl _strtof
    fneg s1, s0
    cmp w23, #0
    fcsel s0, s1, s0, ne
    fmov w1, s0
    fcmp s0, #0.0
    csel w1, wzr, w1, eq
    ubfx w9, w1, #23, #8
    cmp w9, #0xff
    b.eq 80f
    mov w0, #5
    b 90f

    ; an integer, from the start once more
10: mov x19, x22
    mov x24, sp
    bl Lsign
    mov w23, w0
    mov w25, #10                             ; radix
    bl Lws
    cmp w0, #'0'
    b.ne 14f
    add x19, x19, #1
    mov x27, x19
    bl Lws
    orr w9, w0, #0x20
    cmp w9, #'x'
    b.eq 13f
    cmp w9, #'b'
    b.ne 11f
    add x19, x19, #1                         ; 0b1 is binary, 0b a byte
    mov w0, #2
    bl Ldigits
    tbnz w0, #31, 80f
    mov w25, #2
    cbnz w0, 15f
    mov w25, #10
    mov x19, x27
11: mov w0, #10                              ; no other digit behind a 0
    bl Ldigits
    cbnz w0, 80f
    mov x19, x27
    b 15f                                    ; no digits: 0
13: add x19, x19, #1
    mov w25, #16
14: mov w0, w25
    bl Ldigits
    cmp w0, #1
    b.ne 80f
15: strb wzr, [x24]
    mov x9, sp
    mov x28, #0
    mov w12, w25
16: ldrb w10, [x9], #1
    cbz w10, 18f
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 17f
    orr w10, w10, #0x20
    sub w11, w10, #'a'-10
17: umulh x13, x28, x12
    cbnz x13, 80f
    mul x28, x28, x12
    adds x28, x28, x11
    b.hs 80f
    b 16b
18: ; the suffix: u or s, then b s i l
    cmp w25, #10
    cset w27, eq                             ; signed
    bl Lws
    mov x24, x19
    orr w9, w0, #0x20
    cmp w9, #'u'
    mov w10, #'s'
    ccmp w9, w10, #4, ne
    b.ne 20f
    cmp w9, #'s'
    cset w22, eq
    add x19, x19, #1
    bl Lws
    orr w0, w0, #0x20
    bl Lkind
    cbz w0, 19f
    mov w27, w22
    b 20f
19: mov x19, x24                             ; "s" alone is a short
20: bl Lws
    orr w0, w0, #0x20
    bl Lkind
    cbz w0, 21f
    add x19, x19, #1
    b 22f
21: mov w0, #3
    cmp w26, #0
    csel w0, w26, w0, ne
22: cbz w26, 23f
    cmp w0, w26                              ; not wider than the array's own
    b.hi 80f
23: bic w9, w23, w27                         ; a minus needs a signed one
    cbnz w9, 80f
    mov w9, #8
    sub w10, w0, #1
    lsl w9, w9, w10                          ; bits
    mov x10, #-1
    neg w11, w9
    lsr x10, x10, x11                        ; the largest without a sign
    cbz w27, 24f
    lsr x10, x10, #1
    add x10, x10, w23, uxtw
24: cmp x28, x10
    b.hi 80f
    neg x9, x28
    cmp w23, #0
    csel x1, x9, x28, ne
    b 90f
80: mov w0, #0
90: ; ENTER keeps x19-x21 for the caller, so the cursor goes back by hand
    str x19, [x29, #16]
    LEAVE
Lsign:                                       ; state: + or - or none -> w0 1 for a minus
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lws
    cmp w0, #'-'
    mov w9, #'+'
    ccmp w0, w9, #4, ne
    cinc x19, x19, eq
    cmp w0, #'-'
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
Lkind:                                       ; w0 a small letter -> w0 type 1-4 of b s i l, or 0. Leaf
    mov w9, w0
    mov w0, #1
    cmp w9, #'b'
    b.eq 1f
    mov w0, #2
    cmp w9, #'s'
    b.eq 1f
    mov w0, #3
    cmp w9, #'i'
    b.eq 1f
    mov w0, #4
    cmp w9, #'l'
    csel w0, w0, wzr, eq
1:  ret
; Ldigits(w0 radix), state and x24 where they go: digits without their _ -> w0 1, 0 for none, -1 for a _ at an end or
; too many. The caller's buffer starts at its sp
Ldigits:
    mov x15, sp
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w14, w0
    bl Lws
    add x15, x15, #NB_ROOM-8
    mov x13, x19
1:  ldrb w9, [x19]
    cmp w9, #'_'
    b.eq 3f
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 2f
    orr w10, w9, #0x20
    sub w10, w10, #'a'
    cmp w10, #26
    b.hs 4f
    add w10, w10, #10
2:  cmp w10, w14
    b.hs 4f
    cmp x24, x15
    b.hs 8f
    strb w9, [x24], #1
3:  add x19, x19, #1
    b 1b
4:  mov w0, #0
    cmp x13, x19
    b.eq 9f
    ldrb w9, [x13]
    ldurb w10, [x19, #-1]
    cmp w9, #'_'
    mov w11, #'_'
    ccmp w10, w11, #4, ne
    mov w0, #1
    b.ne 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #16
    ret

; Lword, state: an unquoted string, true, false, bool(x) or uuid("..."), with its payload -> w0 type or 0
Lword:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x22, x23, [sp, #16]
    stp x24, x25, [sp, #32]
    mov x22, x19
1:  ldrb w9, [x19]
    bl Lplainchar
    b.ne 2f
    add x19, x19, #1
    b 1b
2:  subs x23, x19, x22
    b.eq 8f
    bl Lws
    cmp w0, #'('
    b.eq 5f
    mov w24, #1
    CSTR x1, "true"
    cmp x23, #4
    b.eq 3f
    mov w24, #0
    CSTR x1, "false"
    cmp x23, #5
    b.ne 4f
3:  mov x0, x22
    mov x2, x23
    bl _strncasecmp
    cbnz w0, 4f
31: mov w0, w24
    mov w1, #1
    bl Lnum
    mov w0, #1
    b 9f
4:  mov x0, x22
    mov x1, x23
    bl Lstr
    mov w0, #8
    b 9f
5:  add x19, x19, #1
    cmp x23, #4
    b.ne 8f
    ldr w9, [x22]
    MOV32 w10, 0x6c6f6f62                    ; "bool"
    cmp w9, w10
    b.eq 6f
    MOV32 w10, 0x64697575                    ; "uuid"
    cmp w9, w10
    b.ne 8f
    bl Lws
    cmp w0, #'"'
    b.eq 51f
    cmp w0, #'\''
    b.ne 52f
51: bl Lquoted
    cbz x0, 8f
    mov x24, x0
    mov x25, x0
    b 53f
52: mov x24, #0
    mov x25, x19
53: ; hexadecimal digits in 5 groups 8-4-4-4-12, each may have fewer
    mov x0, #4
    mov w1, #4
    bl Lnum
    mov x12, x25
    ADR x13, Lgroups
    mov x10, #0                              ; high half
    mov x11, #0
54: ldrb w14, [x13], #1
    cbz w14, 58f
    mov x15, #0
    mov w16, #0
55: ldrb w9, [x12]
    sub w17, w9, #'0'
    cmp w17, #10
    b.lo 56f
    orr w17, w9, #0x20
    sub w17, w17, #'a'
    cmp w17, #6
    b.hs 57f
    add w17, w17, #10
56: orr x15, x17, x15, lsl #4
    add x12, x12, #1
    add w16, w16, #1
    b 55b
57: cbz w16, 8f
    sub w9, w14, #4                          ; the group's bits go under what is there
    lsl w9, w14, #2
    extr x17, x10, x11, #0
    ; x10:x11 << bits | x15
    neg w17, w9
    lsl x10, x10, x9
    lsr x17, x11, x17
    orr x10, x10, x17
    lsl x11, x11, x9
    orr x11, x11, x15
    ldrb w9, [x12]
    cmp w9, #'-'
    cinc x12, x12, eq
    b 54b
58: mov x25, x11
    cbnz x24, 59f
    mov x19, x12
59: mov x0, x10
    mov w1, #8
    bl Lnum
    mov x0, x25
    mov w1, #8
    bl Lnum
    mov x0, x24
    bl _free
    bl Lws
    cmp w0, #')'
    b.ne 8f
    add x19, x19, #1
    mov w0, #11
    b 9f
6:  bl Lws                                   ; bool: 0 is false, any other number true
    sub w9, w0, #'t'
    cbz w9, 61f
    cmp w0, #'f'
    b.eq 62f
    mov w0, #0
    bl Lnumber
    cbz w0, 8f
    fmov d0, x1
    fcmp d0, #0.0
    cset w9, ne
    fmov s0, w1
    fcmp s0, #0.0
    cset w10, ne
    cmp x1, #0
    cset w24, ne
    cmp w0, #6
    csel w24, w9, w24, eq
    cmp w0, #5
    csel w24, w10, w24, eq
    b 63f
61: mov w24, #1
    add x19, x19, #4
    b 63f
62: mov w24, #0
    add x19, x19, #5
63: bl Lws
    cmp w0, #')'
    b.ne 8f
    add x19, x19, #1
    b 31b
8:  mov w0, #0
9:  ldp x22, x23, [sp, #16]
    ldp x24, x25, [sp, #32]
    ldp x29, x30, [sp], #80
    ret
.section __TEXT,__const
Lgroups: .byte 8, 4, 4, 4, 12, 0
.text

; ---------------------------------------------------------------- ids without minecraft:
; Every id inside an item's components may stand without its namespace: {sharpness:5} is {"minecraft:sharpness":5}. Rules:
; crates/horizon-world/src/datafix/dynamic.rs namespaced, crates/horizon-items/src/item_data.rs (read_levels,
; canonical_component_value, decode_component_patch). Which fields are ids: those Minecraft's own format has as ids, the
; letters a, r, h, H and y of the table in itemwire.s. Values and defaults stay as they were written.
;
; A shape says where the ids of a value are:
;   a a text that is an id, also behind #    k a compound with ids as keys    c the components of an item
;   e enchantments: ids as keys, levels 1 to 255, others are left out; also as {levels:{...}}
;   {name:X name:X} those fields of a compound    *X every field    @x a shape of Lshapes
;   a may stand in front of one for a compound: a{id:a} is either. A list has the shape of its elements
.macro CI name, shape
    .section __TEXT,__cstring,cstring_literals
Lcin\@: .asciz "\name"
Lcis\@: .asciz "\shape"
    .section __DATA,__const
    .quad Lcin\@, Lcis\@
.endm
.section __DATA,__const
.p2align 3
Lcomps:
    CI "enchantments", "e"
    CI "stored_enchantments", "e"
    CI "attribute_modifiers", "{type:a id:a}"
    CI "potion_contents", "a{potion:a custom_effects:@e}"
    CI "suspicious_stew_effects", "{id:a}"
    CI "container", "{item:@t}"
    CI "bundle_contents", "@t"
    CI "charged_projectiles", "@t"
    CI "use_remainder", "@t"
    CI "sulfur_cube_content", "@t"
    CI "pot_decorations", "*@t"
    CI "can_place_on", "@p"
    CI "can_break", "@p"
    CI "lock", "{items:a components:c predicates:k}"
    CI "tooltip_display", "{hidden_components:a}"
    CI "consumable", "{sound:@s on_consume_effects:@c}"
    CI "death_protection", "{death_effects:@c}"
    CI "use_cooldown", "{cooldown_group:a}"
    CI "damage_resistant", "{types:a}"
    CI "tool", "{rules:{blocks:a}}"
    CI "equippable", "{equip_sound:@s shearing_sound:@s asset_id:a camera_overlay:a allowed_entities:a}"
    CI "repairable", "{items:a}"
    CI "blocks_attacks", "{damage_reductions:{type:a} bypassed_by:a block_sound:@s disabled_sound:@s}"
    CI "piercing_weapon", "{sound:@s hit_sound:@s}"
    CI "kinetic_weapon", "{sound:@s hit_sound:@s}"
    CI "mob_visibility", "{targeting_entity_types:a}"
    CI "trim", "{material:@m pattern:a{asset_id:a}}"
    CI "provides_trim_material", "@m"
    CI "banner_patterns", "{pattern:a{asset_id:a}}"
    CI "provides_banner_patterns", "a"
    CI "provides_pottery_pattern", "a"
    CI "jukebox_playable", "a{sound_event:@s}"
    CI "instrument", "a{sound_event:@s}"
    CI "break_sound", "@s"
    CI "note_block_sound", "a"
    CI "item_model", "a"
    CI "tooltip_style", "a"
    CI "damage_type", "a"
    CI "block_transformer", "a"
    CI "recipes", "a"
    CI "container_loot", "{loot_table:a}"
    CI "map_decorations", "*{type:a}"
    CI "lodestone_tracker", "{target:{dimension:a}}"
    CI "debug_stick_state", "k"
    CI "entity_data", "{id:a}"
    CI "block_entity_data", "{id:a}"
    CI "bees", "{entity_data:{id:a}}"
    CI "profile", "{texture:a cape:a elytra:a}"
    CI "compostable", "{layers:a}"
    CI "cooking_fuel", "{burn_time:a speed_multiplier:a}"
    CI "brewing_fuel", "{uses:a speed_multiplier:a}"
    CI "painting/variant", "a{asset_id:a}"
.irp v, villager/variant, wolf/variant, wolf/sound_variant, pig/variant, pig/sound_variant, cow/variant, cow/sound_variant
    CI "\v", "a"
.endr
.irp v, chicken/variant, chicken/sound_variant, zombie_nautilus/variant, frog/variant, cat/variant, cat/sound_variant
    CI "\v", "a"
.endr
    .quad 0
.macro CS ch, shape
    .section __TEXT,__cstring,cstring_literals
Lcss\@: .asciz "\shape"
    .section __DATA,__const
    .quad \ch, Lcss\@
.endm
Lshapes:
    CS 't', "a{id:a components:c}"           ; an item
    CS 'e', "a{id:a hidden_effect:@e}"       ; an effect
    CS 's', "a{sound_id:a}"
    CS 'c', "{type:a effects:@e sound:@s}"   ; what eating does
    CS 'm', "a{palette_id:a}"
    CS 'p', "{blocks:a components:c predicates:k}"
    .quad 0
.section __TEXT,__const
Lhdr:   .byte 0, 0, 0, 0, 0, 0, 0, 4, 2, 5, 0, 4, 4 ; bytes a payload has in front of NV_PTR, by type
.text

; _comp_ids(const NV *patch, NW *out) -> w0 1, 0 when patch is no compound: an item's components once more, as an unnamed root in
; which every id has its namespace. out must be empty and is the caller's to free. Any thread
FN _comp_ids
    ENTER 16
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    str w9, [sp]                             ; type, u16 length of the name
    mov x0, x20
    mov x1, sp
    mov x2, #3
    bl _nbtw_raw
    mov x0, x19
    CSTR x1, "c"
    bl Lfull
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _comp_full(const NV *patch, NW *out) -> w0 1 as _comp_ids, 0 when every id in it is in full already: out is made here and the
; caller's to free only after a 1. For items out of files, nearly all of which are 0. Any thread
FN _comp_full
    ENTER 16
    mov x19, x0
    mov x22, x1
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    str wzr, [sp]
    mov x20, #0                              ; look only
    mov x21, sp
    CSTR x1, "c"
    bl Lfull
    ldr w0, [sp]
    cbz w0, 9f
    mov x0, x22
    bl _nbtw_init
    mov x0, x19
    mov x1, x22
    bl _comp_ids
    LEAVE
9:  mov w0, #0
    LEAVE

; Lfull(x0 const NV *value, x1 its shape or 0), x20 the NW: writes the payload with its ids in full.
; x20 0: writes nothing, and u32 [x21] becomes 1 when the result would not be the same
.macro CHANGED
    cbnz x20, 7741f
    mov w9, #1
    str w9, [x21]
7741:
.endm
Lfull:
    ENTER NV_SIZE+NI_SIZE
.set FU_I, NV_SIZE
    mov x19, x0
    mov x22, x1
    ldr w23, [x19, #NV_TYPE]
1:  cbz x22, 8f
    ldrb w24, [x22]
    cmp w24, #'@'
    b.ne 3f
    ldrb w9, [x22, #1]
    ADR x10, Lshapes
2:  ldp x11, x22, [x10], #16
    cbz x11, 8f
    cmp x11, x9
    b.ne 2b
    b 1b
3:  cmp w23, #TAG_STRING
    b.eq 30f
    cmp w23, #TAG_LIST
    b.eq 40f
    cmp w23, #TAG_COMPOUND
    b.ne 8f
    cmp w24, #'a'
    b.ne 4f
    ldrb w24, [x22, #1]!
4:  cmp w24, #'e'
    b.eq 50f
    cmp w24, #'{'
    mov w9, #'*'
    ccmp w24, w9, #4, ne
    mov w9, #'k'
    ccmp w24, w9, #4, ne
    mov w9, #'c'
    ccmp w24, w9, #4, ne
    b.ne 8f
    ; a compound
    add x22, x22, #1
    add x0, sp, #FU_I
    mov x1, x19
    bl _nbtr_iter
5:  add x0, sp, #FU_I
    mov x1, sp
    bl _nbtr_next
    cbz w0, 7f
    ldr x0, [sp, #NV_KEY]
    ldr w1, [sp, #NV_KEYLEN]
    mov x25, #0                              ; the shape of this entry
    cmp w24, #'*'
    csel x25, x22, x25, eq
    b.eq 6f
    cmp w24, #'k'
    b.eq 6f
    cmp w24, #'c'
    b.eq 51f
    mov x2, x22
    bl Lfield
    mov x25, x0
    b 6f
51: bl Lshape
    mov x25, x0
6:  cmp w24, #'c'
    mov w9, #'k'
    ccmp w24, w9, #4, ne
    cset w3, eq
    ldr x0, [sp, #NV_KEY]
    ldr w1, [sp, #NV_KEYLEN]
    ldr w2, [sp, #NV_TYPE]
    bl Lkey
    mov x0, sp
    mov x1, x25
    bl Lfull
    b 5b
7:  bl Lend
    LEAVE
8:  cbz x20, 9f
    ldp x1, x2, [x19, #NV_PTR]               ; as it is
    ADR x9, Lhdr
    ldrb w9, [x9, w23, uxtw]
    sub x1, x1, x9
    sub x2, x2, x1
    mov x0, x20
    bl _nbtw_raw
    LEAVE
30: cmp w24, #'a'
    b.ne 8b
    ldr x0, [x19, #NV_PTR]
    ldr w1, [x19, #NV_COUNT]
    bl Lidstr
    LEAVE
    ; a list: its head, then each element. One of another type than the list's is in a compound {"": value}
40: cbz x20, 43f
    ldr x1, [x19, #NV_PTR]
    sub x1, x1, #5
    mov x0, x20
    mov x2, #5
    bl _nbtw_raw
43: ldr w26, [x19, #NV_ELEM]
    add x0, sp, #FU_I
    mov x1, x19
    bl _nbtr_iter
41: add x0, sp, #FU_I
    mov x1, sp
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, w26
    cset w25, ne
    b.eq 42f
    mov w2, w0
    mov x0, sp
    mov w1, #0
    mov w3, #0
    bl Lkey
42: mov x0, sp
    mov x1, x22
    bl Lfull
    cbz w25, 41b
    bl Lend
    b 41b
9:  LEAVE
    ; enchantments. read_levels: a level that is no number or not within 1 to 255 leaves its entry out
50: mov x0, sp
    mov x1, x19
    CSTR x2, "levels"
    bl _nbtr_get
    mov x1, x19
    cmp w0, #TAG_COMPOUND
    b.ne 55f
    CHANGED
    mov x1, sp
55:
    add x0, sp, #FU_I
    bl _nbtr_iter
52: add x0, sp, #FU_I
    mov x1, sp
    bl _nbtr_next
    cbz w0, 7b
    cmp w0, #TAG_INT
    b.eq 56f
    mov w25, w0                              ; levels become ints, and what is no number goes
    CHANGED
    mov w0, w25
    cmp w0, #TAG_DOUBLE
    b.hi 52b
56: mov w25, w0
    mov x0, sp
    cmp w25, #TAG_FLOAT
    b.hs 53f
    bl _nbtr_int
    b 54f
53: bl _nbtr_num
    fcvtms w0, d0                            ; Mth.floor
54: mov w25, w0
    sub w9, w0, #1
    cmp w9, #255
    b.lo 57f
    CHANGED
    b 52b
57:
    ldr x0, [sp, #NV_KEY]
    ldr w1, [sp, #NV_KEYLEN]
    mov w2, #TAG_INT
    mov w3, #1
    bl Lkey
    cbz x20, 52b
    mov w0, w25
    bl Lnum32
    b 52b

; Lkey(x0 key, w1 its length, w2 type of the value, w3 1 = the key is an id): the start of a named tag
Lkey:
    cbnz x20, 3f
    cbz w3, 4f
    cbnz w1, Lidlook
4:  ret
3:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp w2, w3, [sp, #32]
    mov x0, x20
    add x1, sp, #32
    mov x2, #1
    bl _nbtw_raw
    ldr x0, [sp, #16]
    ldr w1, [sp, #24]
    ldr w9, [sp, #36]
    cmp w1, #0
    ccmp w9, #0, #4, ne
    b.ne 1f                                  ; no key at all stays that
    bl Lstr
    b 2f
1:  bl Lidstr
2:  ldp x29, x30, [sp], #48
    ret
; Lidlook: Lidstr when nothing is written
Lidlook:
    add x10, x0, w1, uxtw
    cmp x0, x10
    b.hs 3f
    ldrb w9, [x0]
    cmp w9, #'#'
    mov w11, #'!'
    ccmp w9, w11, #4, ne
    cinc x0, x0, eq
    cmp x0, x10
    b.hs 3f
    ldrb w9, [x0]
    cmp w9, #':'
    cinc x0, x0, eq
2:  cmp x0, x10
    b.hs 3f
    ldrb w9, [x0], #1
    sub w11, w9, #'a'
    cmp w11, #26
    b.lo 2b
    sub w11, w9, #'-'
    cmp w11, #13
    b.lo 2b
    cmp w9, #'_'
    b.eq 2b
    ret
3:  mov w9, #1
    str w9, [x21]
    ret
; Lend: Lzero, but for a look
Lend:
    cbnz x20, Lzero
    ret
; Lnum32(w0 value): 4 bytes, big-endian
Lnum32:
    lsl x0, x0, #32
    mov w1, #4
    lsr x0, x0, #32
    b Lnum

; Lidstr(x0 text, w1 length), x20 the NW: the payload of a string that is an id, "minecraft:" in front when it has no namespace or an
; empty one. What cannot be an id stays as it is. A # or ! in front is not part of the id
Lidstr:
    cbz x20, Lidlook
    ENTER
    mov x22, x0
    add x23, x0, w1, uxtw
    ldr x24, [x20, #NW_LEN]
    mov x0, #0
    mov w1, #2
    bl Lnum
    mov x25, x23
    cmp x22, x23
    b.hs 3f
    ldrb w9, [x22]
    cmp w9, #'#'
    mov w10, #'!'
    ccmp w9, w10, #4, ne
    b.ne 1f
    mov x0, x20
    mov x1, x22
    mov x2, #1
    bl _nbtw_raw
    add x22, x22, #1
1:  mov x25, x23
    cmp x22, x23
    b.hs 3f                                  ; no text at all is minecraft: too
    ldrb w9, [x22]
    cmp w9, #':'
    cinc x25, x22, eq                        ; behind an empty namespace
    mov x26, x25
2:  cmp x26, x23
    b.hs 3f
    ldrb w9, [x26], #1
    sub w10, w9, #'a'
    cmp w10, #26
    b.lo 2b
    sub w10, w9, #'-'                        ; - . / and the digits
    cmp w10, #13
    b.lo 2b
    cmp w9, #'_'
    b.eq 2b
    b 6f
3:  mov x0, x20
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _nbtw_raw
    mov x22, x25
6:  mov x0, x20
    mov x1, x22
    sub x2, x23, x22
    bl _nbtw_raw
    ldp x10, x9, [x20, #NW_BUF]
    sub x9, x9, x24
    sub x9, x9, #2
    rev16 w9, w9
    strh w9, [x10, x24]
    LEAVE

; Lfield(x0 key, w1 its length, x2 shape behind its brace) -> x0 the shape of that field or 0
Lfield:
    ENTER
    mov x19, x0
    mov w22, w1
    mov x23, x2
    cbz w22, 8f
1:  mov x0, x23
    mov x1, x19
    mov x2, x22
    bl _strncmp
    cbnz w0, 2f
    ldrb w9, [x23, x22]                      ; as many characters are there, they were equal
    cmp w9, #':'
    b.eq 7f
2:  mov w10, #0                              ; on to the next field
3:  ldrb w9, [x23], #1
    cbz w9, 8f
    cmp w9, #'{'
    cinc w10, w10, eq
    cmp w9, #'}'
    b.ne 4f
    cbz w10, 8f
    sub w10, w10, #1
4:  cmp w9, #' '
    ccmp w10, #0, #0, eq
    b.ne 3b
    b 1b
7:  add x0, x23, x22
    add x0, x0, #1
    LEAVE
8:  mov x0, #0
    LEAVE

; Lshape(x0 key, w1 its length) -> x0 the shape of the component with that name, with or without its namespace, or 0
Lshape:
    ENTER
    mov x19, x0
    mov w22, w1
    cbz w22, 8f
    ldrb w9, [x19]
    cmp w9, #':'
    b.ne 1f
    add x19, x19, #1
    sub w22, w22, #1
    b 2f
1:  cmp w22, #10
    b.lo 2f
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _memcmp
    cbnz w0, 2f
    add x19, x19, #10
    sub w22, w22, #10
2:  ADR x23, Lcomps
3:  ldp x24, x25, [x23], #16
    cbz x24, 8f
    ldrb w9, [x24]                           ; most differ here
    ldrb w10, [x19]
    cmp w9, w10
    b.ne 3b
    mov x0, x24
    mov x1, x19
    mov x2, x22
    bl _strncmp
    cbnz w0, 3b
    ldrb w9, [x24, x22]
    cbnz w9, 3b
    mov x0, x25
    LEAVE
8:  mov x0, #0
    LEAVE
