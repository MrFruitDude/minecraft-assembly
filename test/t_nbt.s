; nbt.s: the writer against bytes assembled by hand, the reader against the same bytes, malformed
; documents, every prefix and random damage placed against an unreadable page, and compression.
;   tools/t.sh nbt
.include "test.inc"
; Layouts from src/nbt.s
.set NW_BUF, 0
.set NW_LEN, 8
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set DATA_BYTES, 65536          ; readable bytes before the guard page

.zerofill __DATA,__bss,guard_end,8,3
.zerofill __DATA,__bss,w,32,3
.zerofill __DATA,__bss,root,48,3
.zerofill __DATA,__bss,v,48,3
.zerofill __DATA,__bss,elem,48,3
.zerofill __DATA,__bss,it,32,3

.const
; One tag of each kind, by hand from the format
doc:
    .byte 10, 0,0
    .byte 1, 0,1, 'b', 0xfb
    .byte 2, 0,1, 's', 0xfb,0x2e
    .byte 3, 0,1, 'i', 0,0,0x10,0xe1
    .byte 4, 0,1, 'l', 0x80,0,0,0,0,0,0,9
    .byte 5, 0,1, 'f', 0x3f,0xc0,0,0
    .byte 6, 0,1, 'd', 0xc0,0x02,0,0,0,0,0,0
    .byte 8, 0,1, 't', 0,5, 's','t','o','n','e'
    .byte 7, 0,1, 'B', 0,0,0,3, 1,2,0xff
    .byte 11, 0,1, 'I', 0,0,0,2, 0,0,0,1, 0xff,0xff,0xff,0xfe
    .byte 12, 0,1, 'L', 0,0,0,1, 0x7f,0xff,0xff,0xff,0xff,0xff,0xff,0xff
    .byte 9, 0,1, 'c', 10, 0,0,0,2
    .byte 1, 0,1, 'Y', 0, 0
    .byte 1, 0,1, 'Y', 1, 0
    .byte 9, 0,1, 'e', 0, 0,0,0,0
    .byte 0
doc_end:

; Documents and whether Horizon's reader takes them: expected, length, bytes
.macro CASE want, bytes:vararg
    .byte \want, 9f-8f
8:  .byte \bytes
9:
.endm
cases:
    CASE 1, 10,0,0, 0                                       ; empty root
    CASE 1, 10,0,2,0xff,0xff, 0                             ; an invalid root name is not read
    CASE 0, 0                                               ; End as root
    CASE 0, 1,0,0, 5                                        ; root is not a compound
    CASE 0, 10,0,9, 0                                       ; root name past the end
    CASE 0, 10,0,0, 13,0,1,'a', 0, 0                        ; unknown type
    CASE 0, 10,0,0, 7,0,1,'a', 0xff,0xff,0xff,0xff, 0       ; negative array length
    CASE 0, 10,0,0, 12,0,1,'a', 0x20,0,0,0, 0               ; length * 8 wraps in 32 bits
    CASE 0, 10,0,0, 11,0,1,'a', 0x7f,0xff,0xff,0xff, 0
    CASE 0, 10,0,0, 9,0,1,'a', 0, 0,0,0,1, 0                ; one element of type End
    CASE 1, 10,0,0, 9,0,1,'a', 99, 0,0,0,0, 0               ; empty list, any element type
    CASE 0, 10,0,0, 9,0,1,'a', 10, 0xff,0xff,0xff,0xff, 0   ; negative list length
    CASE 0, 10,0,0, 9,0,1,'a', 10, 0x7f,0xff,0xff,0xff, 0,0 ; list longer than the input
    CASE 1, 10,0,0, 8,0,1,'a', 0,5, 0xc3,0xa9,0xe2,0x82,0xac, 0 ; two and three byte characters
    CASE 1, 10,0,0, 8,0,1,'a', 0,2, 0xc0,0x80, 0            ; Java's NUL
    CASE 0, 10,0,0, 8,0,1,'a', 0,1, 0x80, 0                 ; lone continuation byte
    CASE 0, 10,0,0, 8,0,1,'a', 0,1, 0xc3, 0                 ; sequence cut by the string's end
    CASE 0, 10,0,0, 8,0,1,'a', 0,2, 0xe2,0x82, 0
    CASE 0, 10,0,0, 8,0,1,'a', 0,4, 0xf0,0x9f,0x98,0x80, 0  ; plain UTF-8 above U+FFFF
    CASE 0, 10,0,0, 1,0,1,0xff, 1, 0                        ; invalid key
    CASE 0, 10,0,0, 1,0,1,'a', 1                            ; no end tag
    .byte 255
; Duplicate key, and a list of mixed types whose elements are wrapped under an empty key
dup:
    .byte 10,0,0, 3,0,1,'a', 0,0,0,1, 3,0,1,'a', 0,0,0,2, 3,0,2,'a','b', 0,0,0,3
    .byte 9,0,1,'m', 10, 0,0,0,3
    .byte 8,0,0, 0,2,'h','i', 0
    .byte 1,0,1,'q', 7, 0
    .byte 3,0,0, 0,0,0,42, 0
    .byte 0
dup_end:
.text

; x0 = 1 if x0 == value
.macro IS value
    mov x9, x0
    MOV64 x10, \value
    cmp x9, x10
    cset x0, eq
.endm
; v = root[key]; x0 = type
.macro GET key
    CSTR x2, "\key"
    ADR x0, v
    ADR x1, root
    CKCALL _nbtr_get
    uxtw x0, w0
.endm

; place(ptr, len) -> a copy that ends exactly at the unreadable page
place:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x9, guard_end
    ldr x9, [x9]
    mov x2, x1
    mov x1, x0
    sub x0, x9, x2
    str x0, [sp, #16]
    bl _memcpy
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; walk(const NV*): visits every value below and reads all of it
walk:
    ENTER 128
    mov x19, x0
    bl _nbtr_int
    mov x0, x19
    bl _nbtr_num
    mov x0, x19
    add x1, sp, #112
    mov x2, #16
    bl _nbtr_str
    mov x0, x19
    CSTR x1, "stone"
    bl _nbtr_is
    ldr w9, [x19, #NV_TYPE]
    ldr w10, [x19, #NV_COUNT]
    ldr x11, [x19, #NV_PTR]
    mov w12, #0                         ; bytes per element of the arrays
    mov w13, #1
    cmp w9, #7
    csel w12, w13, w12, eq
    cmp w9, #8
    csel w12, w13, w12, eq
    mov w13, #4
    cmp w9, #11
    csel w12, w13, w12, eq
    mov w13, #8
    cmp w9, #12
    csel w12, w13, w12, eq
    mul x10, x10, x12
1:  cbz x10, 2f
    ldrb w14, [x11], #1
    sub x10, x10, #1
    b 1b
2:  add x0, sp, #0
    mov x1, x19
    bl _nbtr_iter
3:  add x0, sp, #0
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    ldr x9, [sp, #32+NV_KEY]
    ldr w10, [sp, #32+NV_KEYLEN]
4:  cbz w10, 5f
    ldrb w11, [x9], #1
    sub w10, w10, #1
    b 4b
5:  add x0, sp, #32
    bl walk
    b 3b
9:  LEAVE

; Text outside the BMP, and bytes that are no UTF-8. Expected bytes: CESU-8 of U+1F600 (D83D DE00) and U+10FFFF
; (DBFF DFFF), as Java's DataOutput.writeUTF gives them.
.section __TEXT,__const
u_in:   .asciz "a\303\251\342\202\254\360\237\230\200b\364\217\277\277"
u_out:  .byte 'a', 0xc3, 0xa9, 0xe2, 0x82, 0xac, 0xed, 0xa0, 0xbd, 0xed, 0xb8, 0x80, 'b', 0xed, 0xaf, 0xbf, 0xed, 0xbf, 0xbf
.set U_OUT, 19
u_raw:  .byte 10, 0, 0, 8, 0, 1, 'a', 0, 4, 0xf0, 0x9f, 0x98, 0x80, 0
u_bad:  .asciz "\377x\360\237\230y\200\364\220\200\200\355\240\275z\342\202"
u_badj: .byte '?', 'x', '?', '?', '?', 'y', '?', '?', '?', '?', '?', 0xed, 0xa0, 0xbd, 'z', '?', '?'
.set U_BADJ, 17
.zerofill __DATA,__bss,u_nw,32,4
.zerofill __DATA,__bss,u_nv,48,4
.text
.p2align 2
utf:
    ENTER 80
    mov x0, sp
    ADR x1, u_in
    mov x2, #U_OUT
    CKCALL _nbt_mutf8
    IS U_OUT
    CHECK "four bytes become a pair: length", #0
    mov x0, sp
    ADR x1, u_out
    mov x2, #U_OUT
    bl _memcmp
    IS 0
    CHECK "four bytes become a pair", #0
    mov x0, sp
    ADR x1, u_in
    mov x2, #U_OUT-1
    CKCALL _nbt_mutf8
    IS -1
    CHECK "no room for the pair", #0
    mov x0, sp
    ADR x1, u_bad
    mov x2, #64
    CKCALL _nbt_mutf8
    IS U_BADJ
    CHECK "broken text: length", #0
    mov x0, sp
    ADR x1, u_badj
    mov x2, #U_BADJ
    bl _memcmp
    IS 0
    CHECK "broken text", #0
    ; Through a file: written, accepted and read as it was
    ADR x19, u_nw
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
.irp t, u_in, u_bad
    mov x0, x19
    CSTR x1, "\t"
    ADR x2, \t
    CKCALL _nbtw_string
.endr
    mov x0, x19
    bl _nbtw_end
    ADR x0, u_nv
    ldp x1, x2, [x19]
    CKCALL _nbtr_root
    IS 1
    CHECK "text in a file is accepted", #0
    ADR x0, v
    ADR x1, u_nv
    CSTR x2, "u_in"
    bl _nbtr_get
    ADR x0, v
    mov x1, sp
    mov x2, #64
    CKCALL _nbtr_str
    IS 15
    CHECK "text comes back: length", #0
    mov x0, sp
    ADR x1, u_in
    bl _strcmp
    IS 0
    CHECK "text comes back", #0
    mov x0, x19
    bl _nbtw_free
    ; Four bytes as they are: the whole file is refused, as by Java's readUTF
    ADR x0, u_nv
    ADR x1, u_raw
    mov x2, #14
    CKCALL _nbtr_root
    IS 0
    CHECK "a character of four bytes is refused", #0
    LEAVE

FN _main
    ENTER 64
    ; 64 KiB with an unreadable page behind them
    mov x0, #0
    MOV32 x1, DATA_BYTES+16384
    mov w2, #3
    mov w3, #0x1002
    mov w4, #-1
    mov x5, #0
    bl _mmap
    add x0, x0, #DATA_BYTES>>12, lsl #12
    ADR x9, guard_end
    str x0, [x9]
    mov x1, #16384
    mov w2, #0
    bl _mprotect

    ; Writer: the hand-assembled document
    ADR x19, w
    mov x0, x19
    CKCALL _nbtw_init
.macro PUT fn, key, val
    mov x0, x19
    CSTR x1, "\key"
    MOV64 x2, \val
    CKCALL \fn
.endm
    mov x0, x19
    CSTR x1, ""
    CKCALL _nbtw_begin
    PUT _nbtw_byte, "b", -5
    PUT _nbtw_short, "s", -1234
    PUT _nbtw_int, "i", 4321
    PUT _nbtw_long, "l", 0x8000000000000009
    mov x0, x19
    CSTR x1, "f"
    fmov s0, #1.5
    CKCALL _nbtw_float
    mov x0, x19
    CSTR x1, "d"
    fmov d0, #-2.25
    CKCALL _nbtw_double
    mov x0, x19
    CSTR x1, "t"
    CSTR x2, "stone"
    CKCALL _nbtw_string
    MOV32 w9, 0xff0201
    str w9, [sp]
    mov x0, x19
    CSTR x1, "B"
    mov x2, sp
    mov w3, #3
    CKCALL _nbtw_bytes
    mov w9, #1
    mov w10, #-2
    stp w9, w10, [sp]
    mov x0, x19
    CSTR x1, "I"
    mov x2, sp
    mov w3, #2
    CKCALL _nbtw_ints
    mov x9, #0x7fffffffffffffff
    str x9, [sp]
    mov x0, x19
    CSTR x1, "L"
    mov x2, sp
    mov w3, #1
    CKCALL _nbtw_longs
    mov x0, x19
    CSTR x1, "c"
    mov w2, #10
    mov w3, #2
    CKCALL _nbtw_list
    mov x20, #0
1:  mov x0, x19
    mov x1, #0
    CKCALL _nbtw_begin
    mov x0, x19
    CSTR x1, "Y"
    mov x2, x20
    CKCALL _nbtw_byte
    mov x0, x19
    CKCALL _nbtw_end
    add x20, x20, #1
    cmp x20, #2
    b.lo 1b
    mov x0, x19
    CSTR x1, "e"
    mov w2, #0
    mov w3, #0
    CKCALL _nbtw_list
    mov x0, x19
    CKCALL _nbtw_end
    ADR x21, doc
    ADR x22, doc_end
    sub x22, x22, x21                   ; length of doc
    ldr x0, [x19, #NW_LEN]
    cmp x0, x22
    cset x0, eq
    CHECK "writer length", #0
    ldr x0, [x19, #NW_BUF]
    mov x1, x21
    mov x2, x22
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "writer bytes", #0

    ; Writer growth: 100000 longs, then compare the last one
    mov x20, #0
2:  mov x0, x19
    mov x1, #0
    mov x2, x20
    bl _nbtw_long
    add x20, x20, #1
    MOV32 w9, 100000
    cmp x20, x9
    b.lo 2b
    ldp x9, x10, [x19]
    MOV32 w11, 800000
    add x11, x11, x22
    cmp x10, x11
    cset x0, eq
    add x9, x9, x10
    ldr x9, [x9, #-8]
    rev x9, x9
    MOV32 w11, 99999
    cmp x9, x11
    cset x1, eq
    and x0, x0, x1
    CHECK "writer growth", #0
    mov x0, x19
    CKCALL _nbtw_free

    ; Reader: values of the same document, placed at the guard page
    mov x0, x21
    mov x1, x22
    bl place
    mov x1, x0
    mov x2, x22
    ADR x0, root
    CKCALL _nbtr_root
    cmp w0, #1
    cset x0, eq
    CHECK "root", #0
.macro INT key, type, val
    GET \key
    IS \type
    CHECK "type of \key", #0
    ADR x0, v
    CKCALL _nbtr_int
    IS \val
    CHECK "value of \key", #0
.endm
    INT "b", 1, -5
    INT "s", 2, -1234
    INT "i", 3, 4321
    INT "l", 4, 0x8000000000000009
    GET "f"
    ADR x0, v
    CKCALL _nbtr_num
    fmov x0, d0
    IS 0x3ff8000000000000
    CHECK "float", #0
    GET "d"
    ADR x0, v
    CKCALL _nbtr_num
    fmov x0, d0
    IS 0xc002000000000000
    CHECK "double", #0
    GET "s"
    ADR x0, v
    CKCALL _nbtr_num
    fmov x0, d0
    IS 0xc093480000000000               ; -1234.0
    CHECK "short as number", #0
    GET "t"
    IS 8
    CHECK "string type", #0
    ADR x0, v
    CSTR x1, "stone"
    CKCALL _nbtr_is
    uxtw x0, w0
    CHECK "string equal", #0
    ADR x0, v
    CSTR x1, "ston"
    CKCALL _nbtr_is
    IS 0
    CHECK "string longer", #0
    ADR x0, v
    CSTR x1, "stones"
    CKCALL _nbtr_is
    IS 0
    CHECK "string shorter", #0
    ADR x0, v
    mov x1, sp
    mov x2, #6
    CKCALL _nbtr_str
    IS 5
    CHECK "string copy length", #0
    mov x0, sp
    CSTR x1, "stone"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "string copy", #0
    ADR x0, v
    mov x1, sp
    mov x2, #5
    CKCALL _nbtr_str
    IS -1
    CHECK "string does not fit", #0
    bl utf
    GET "B"
    IS 7
    ADR x9, v
    ldr w10, [x9, #NV_COUNT]
    ldr x11, [x9, #NV_PTR]
    ldrb w12, [x11, #2]
    mov w13, #255
    cmp w10, #3
    ccmp w12, w13, #0, eq
    cset x1, eq
    and x0, x0, x1
    CHECK "bytes", #0
    GET "I"
    IS 11
    ADR x9, v
    ldr w10, [x9, #NV_COUNT]
    ldr x11, [x9, #NV_PTR]
    ldr w12, [x11, #4]
    rev w12, w12
    cmp w10, #2
    ccmn w12, #2, #0, eq
    cset x1, eq
    and x0, x0, x1
    CHECK "ints", #0
    GET "L"
    IS 12
    ADR x9, v
    ldr w10, [x9, #NV_COUNT]
    ldr x11, [x9, #NV_PTR]
    ldr x12, [x11]
    rev x12, x12
    mov x13, #0x7fffffffffffffff
    cmp x12, x13
    ccmp w10, #1, #0, eq
    cset x1, eq
    and x0, x0, x1
    CHECK "longs", #0
    GET "e"
    IS 9
    CHECK "empty list", #0
    ADR x0, it
    ADR x1, v
    CKCALL _nbtr_iter
    ADR x0, it
    ADR x1, elem
    CKCALL _nbtr_next
    IS 0
    CHECK "empty list has no elements", #0
    GET "zz"
    IS 0
    CHECK "absent key", #0
    ; The list of compounds
    GET "c"
    ADR x0, it
    ADR x1, v
    CKCALL _nbtr_iter
    mov x20, #0
3:  ADR x0, it
    ADR x1, elem
    CKCALL _nbtr_next
    cbz w0, 4f
    CSTR x2, "Y"
    ADR x0, v
    ADR x1, elem
    CKCALL _nbtr_get
    ADR x0, v
    CKCALL _nbtr_int
    cmp x0, x20
    cset x0, eq
    CHECK "list element", x20
    add x20, x20, #1
    b 3b
4:  mov x0, x20
    IS 2
    CHECK "list length", #0
    ; Iterating the root meets the 12 keys in order
    ADR x0, it
    ADR x1, root
    CKCALL _nbtr_iter
    mov x20, #0
5:  ADR x0, it
    ADR x1, v
    CKCALL _nbtr_next
    cbz w0, 6f
    ADR x9, v
    ldr x9, [x9, #NV_KEY]
    ldrb w9, [x9]
    CSTR x10, "bsilfdtBILce"
    ldrb w10, [x10, x20]
    cmp w9, w10
    cset x0, eq
    CHECK "key order", x20
    add x20, x20, #1
    b 5b
6:  mov x0, x20
    IS 12
    CHECK "key count", #0

    ; Duplicates: the last wins. Wrapped elements come out unwrapped, others as they are.
    ADR x0, dup
    ADR x1, dup_end
    sub x20, x1, x0
    mov x1, x20
    bl place
    mov x1, x0
    mov x2, x20
    ADR x0, root
    CKCALL _nbtr_root
    INT "a", 3, 2
    GET "m"
    ADR x0, it
    ADR x1, v
    CKCALL _nbtr_iter
    ADR x0, it
    ADR x1, elem
    CKCALL _nbtr_next
    ADR x0, elem
    CSTR x1, "hi"
    CKCALL _nbtr_is
    uxtw x0, w0
    CHECK "wrapped string", #0
    ADR x0, it
    ADR x1, elem
    CKCALL _nbtr_next
    IS 10
    CHECK "plain compound", #0
    ADR x0, it
    ADR x1, elem
    CKCALL _nbtr_next
    ADR x0, elem
    CKCALL _nbtr_int
    IS 42
    CHECK "wrapped int", #0
    ADR x0, it
    ADR x1, elem
    CKCALL _nbtr_next
    IS 0
    CHECK "end of mixed list", #0

    ; Valid and malformed documents
    ADR x23, cases
    mov x24, #0
7:  ldrb w25, [x23], #1
    cmp w25, #255
    b.eq 8f
    ldrb w26, [x23], #1
    mov x0, x23
    mov x1, x26
    bl place
    mov x1, x0
    mov x2, x26
    ADR x0, root
    CKCALL _nbtr_root
    cmp w0, w25
    cset x0, eq
    CHECK "case", x24
    add x23, x23, x26
    add x24, x24, #1
    b 7b
8:
    ; Every prefix is refused and nothing past it is read (that would fault)
    mov x20, #0
9:  mov x0, x21
    mov x1, x20
    bl place
    mov x1, x0
    mov x2, x20
    ADR x0, root
    CKCALL _nbtr_root
    IS 0
    CHECK "prefix", x20
    add x20, x20, #1
    cmp x20, x22
    b.lo 9b

    ; Random damage: 1 to 4 bytes changed, 200000 times. Whatever still opens is walked in full.
    MOV64 x23, 0x9e3779b97f4a7c15
    MOV32 w24, 200000
    mov x26, #0                         ; how many opened
10: mov x0, x21
    mov x1, x22
    bl place
    mov x25, x0
    and x27, x23, #3
11: eor x23, x23, x23, lsl #13
    eor x23, x23, x23, lsr #7
    eor x23, x23, x23, lsl #17
    lsr x9, x23, #32
    udiv x10, x9, x22
    msub x10, x10, x22, x9
    strb w23, [x25, x10]
    subs x27, x27, #1
    b.pl 11b
    ADR x0, root
    mov x1, x25
    mov x2, x22
    bl _nbtr_root
    cbz w0, 12f
    add x26, x26, #1
    ADR x0, root
    bl walk
12: subs w24, w24, #1
    b.ne 10b
    cmp x26, #1000
    cset x0, hi
    CHECK "damaged documents that still open", x26

    ; Nesting: 512 compounds are fine, 513 are not
    mov x20, #512
13: ADR x0, w
    bl _nbtw_init
    mov x23, x20
14: ADR x0, w
    CSTR x1, ""
    bl _nbtw_begin
    subs x23, x23, #1
    b.ne 14b
    mov x23, x20
15: ADR x0, w
    bl _nbtw_end
    subs x23, x23, #1
    b.ne 15b
    ADR x9, w
    ldp x1, x2, [x9]
    ADR x0, root
    CKCALL _nbtr_root
    cmp x20, #512
    cset w9, eq
    cmp w0, w9
    cset x0, eq
    CHECK "nesting", x20
    ADR x0, w
    bl _nbtw_free
    add x20, x20, #1
    cmp x20, #513
    b.ls 13b

    ; Compression: both formats give the bytes back, cut or damaged streams give NULL
    MOV32 w0, 300000
    bl _rt_alloc
    mov x19, x0
    mov x9, #0
    MOV32 w10, 300000
    MOV64 x23, 0x9e3779b97f4a7c15
16: eor x23, x23, x23, lsl #13
    eor x23, x23, x23, lsr #7
    eor x23, x23, x23, lsl #17
    and w11, w23, #31                   ; compressible, but not trivially
    strb w11, [x19, x9]
    add x9, x9, #1
    cmp x9, x10
    b.lo 16b
    mov w20, #0                         ; 0 zlib, 1 gzip
17: mov x0, x19
    MOV32 w1, 300000
    add x2, sp, #32
    mov w3, w20
    mov x4, #5
    CKCALL _nbt_deflate
    mov x24, x0
    ldrb w9, [x24, #5]                  ; first byte of the format: 0x78 or 0x1f
    mov w10, #0x78
    mov w11, #0x1f
    cmp w20, #0
    csel w10, w10, w11, eq
    cmp w9, w10
    ldr w9, [x24]
    ccmp w9, #0, #0, eq
    cset x0, eq
    CHECK "stream header", x20
    ldr x9, [sp, #32]                   ; the damage below must hit the stream
    MOV32 w10, 150000
    cmp x9, x10
    cset x0, hi
    CHECK "stream length", x9
    add x0, x24, #5
    ldr x1, [sp, #32]
    add x2, sp, #40
    MOV32 w3, 0x2000000
    CKCALL _nbt_inflate
    mov x25, x0
    mov x1, x19
    MOV32 w2, 300000
    bl _memcmp
    ldr x9, [sp, #40]
    MOV32 w10, 300000
    cmp x9, x10
    ccmp w0, #0, #0, eq
    cset x0, eq
    CHECK "round trip", x20
    mov x0, x25
    bl _free
    add x0, x24, #5                     ; one byte short
    ldr x1, [sp, #32]
    sub x1, x1, #1
    add x2, sp, #40
    MOV32 w3, 0x2000000
    CKCALL _nbt_inflate
    IS 0
    CHECK "cut stream", x20
    add x0, x24, #5                     ; longer than allowed
    ldr x1, [sp, #32]
    add x2, sp, #40
    MOV32 w3, 299999
    CKCALL _nbt_inflate
    IS 0
    CHECK "over the limit", x20
    MOV32 w9, 100000                    ; one damaged byte fails the checksum at the latest
    ldrb w10, [x24, x9]
    eor w10, w10, #0x3c
    strb w10, [x24, x9]
    add x0, x24, #5
    ldr x1, [sp, #32]
    add x2, sp, #40
    MOV32 w3, 0x2000000
    CKCALL _nbt_inflate
    IS 0
    CHECK "damaged stream", x20
    mov x0, x24
    bl _free
    add w20, w20, #1
    cmp w20, #2
    b.lo 17b
    mov x0, x19                         ; not a stream at all
    mov x1, #1000
    add x2, sp, #40
    MOV32 w3, 0x2000000
    CKCALL _nbt_inflate
    IS 0
    CHECK "garbage stream", #0
    mov x0, x19
    mov x1, #0
    add x2, sp, #40
    MOV32 w3, 0x2000000
    CKCALL _nbt_inflate
    IS 0
    CHECK "empty stream", #0

    ; Horizon's own bytes, when the fixture exists
    CSTR x0, "test/fixtures/sample.nbt"
    mov w1, #0
    bl _access
    cbz w0, 18f
    CSTR x0, "SKIP sample.nbt is missing"
    bl _puts
    b 19f
18: bl sample
19: CSTR x0, "nbt"
    bl _t_done
    LEAVE

; test/fixtures/sample.nbt, values from tools/oracle/src/main.rs
sample:
    ENTER 32
    CSTR x0, "sample.nbt"
    mov x1, sp
    bl _t_fixture
    mov x21, x0
    ldr x22, [sp]
    mov x20, #0
1:  mov x0, x21
    mov x1, x20
    bl place
    mov x1, x0
    mov x2, x20
    ADR x0, root
    CKCALL _nbtr_root
    cmp x20, x22                        ; only the whole file opens
    cset w9, eq
    cmp w0, w9
    cset x0, eq
    CHECK "sample prefix", x20
    add x20, x20, #1
    cmp x20, x22
    b.ls 1b
    INT "DataVersion", 3, 4321
    INT "b", 1, -5
    INT "s", 2, -1234
    INT "l", 4, 0x8000000000000009
    GET "f"
    ADR x0, v
    CKCALL _nbtr_num
    fmov x0, d0
    IS 0x3ff8000000000000
    CHECK "sample float", #0
    GET "d"
    ADR x0, v
    CKCALL _nbtr_num
    fmov x0, d0
    IS 0xc002000000000000
    CHECK "sample double", #0
    GET "name"
    ADR x0, v
    CSTR x1, "minecraft:stone"
    CKCALL _nbtr_is
    uxtw x0, w0
    CHECK "sample string", #0
    GET "bytes"
    ADR x9, v
    ldr w0, [x9, #NV_COUNT]
    IS 256
    CHECK "sample byte count", #0
    ADR x9, v
    ldr x19, [x9, #NV_PTR]
    mov x20, #0
2:  ldrb w9, [x19, x20]
    cmp x9, x20
    cset x0, eq
    CHECK "sample byte", x20
    add x20, x20, #1
    cmp x20, #256
    b.lo 2b
    GET "ints"
    ADR x9, v
    ldr w10, [x9, #NV_COUNT]
    ldr x11, [x9, #NV_PTR]
    ldp w12, w13, [x11]
    ldr w14, [x11, #8]
    rev w12, w12
    rev w13, w13
    rev w14, w14
    cmp w10, #3
    ccmp w12, #1, #0, eq
    ccmn w13, #2, #0, eq
    ccmp w14, #3, #0, eq
    cset x0, eq
    CHECK "sample ints", #0
    GET "longs"
    ADR x9, v
    ldr w10, [x9, #NV_COUNT]
    ldr x11, [x9, #NV_PTR]
    ldp x12, x13, [x11]
    ldr x14, [x11, #16]
    rev x12, x12
    rev x13, x13
    rev x14, x14
    mov x15, #0x7fffffffffffffff
    cmp w10, #3
    ccmp x12, #1, #0, eq
    ccmn x13, #2, #0, eq
    ccmp x14, x15, #0, eq
    cset x0, eq
    CHECK "sample longs", #0
    GET "list"
    ADR x0, it
    ADR x1, v
    CKCALL _nbtr_iter
    mov x20, #0
3:  ADR x0, it
    ADR x1, elem
    CKCALL _nbtr_next
    cbz w0, 4f
    CSTR x2, "Y"
    ADR x0, v
    ADR x1, elem
    CKCALL _nbtr_get
    ADR x0, v
    CKCALL _nbtr_int
    mov x23, x0
    CSTR x2, "n"
    ADR x0, v
    ADR x1, elem
    CKCALL _nbtr_get
    ADR x0, v
    CKCALL _nbtr_int
    mov x9, #1000
    mul x9, x9, x20
    cmp x0, x9
    ccmp x23, x20, #0, eq
    cset x0, eq
    CHECK "sample list", x20
    add x20, x20, #1
    b 3b
4:  mov x0, x20
    IS 4
    CHECK "sample list length", #0
    GET "empty"
    IS 9
    CHECK "sample empty list", #0
    LEAVE
