; Java Edition NBT: a writer over a growing buffer, a reader that works in place on the bytes, and
; the zlib/gzip wrappers both kinds of save file need. Everything here is reentrant.
;
; Writer. NW is 32 bytes owned by the caller.
;   _nbtw_init(NW*), _nbtw_free(NW*). The bytes are NW_BUF, NW_LEN.
;   _nbtw_byte/_short/_int/_long(NW*, name, x2 value), _nbtw_float(NW*, name, s0), _nbtw_double(NW*, name, d0)
;   _nbtw_string(NW*, name, cstr), _nbtw_begin(NW*, name) ... _nbtw_end(NW*) for a compound
;   _nbtw_list(NW*, name, w2 element type, w3 count), then exactly that many elements
;   _nbtw_bytes/_ints/_longs(NW*, name, ptr, w3 count): arrays of native-endian values
;   _nbtw_raw(NW*, ptr, x2 length): bytes as they are, for example an entry or a payload that was read
;   name is a C string, or NULL inside a list, where elements have no header. A file root is
;   _nbtw_begin(w, "") ... _nbtw_end(w). Floats keep their exact bits.
;
; Reader. NV (48 bytes) is one value, NI (32 bytes) an iterator. Both point into the input.
;   _nbtr_root(NV *out, bytes, len) -> 1, or 0 unless the root is one complete, valid compound
;   _nbtr_get(NV *out, const NV *compound, key) -> its type, or 0 and out untouched. Last duplicate wins.
;   _nbtr_iter(NI*, const NV*), _nbtr_next(NI*, NV *out) -> type or 0 at the end; lists and compounds
;   _nbtr_int(NV*) -> x0 (0 unless an integer tag), _nbtr_num(NV*) -> d0 (any number tag)
;   _nbtr_is(NV*, cstr) -> 1 if that string, _nbtr_str(NV*, buf, cap) -> length or -1
;   Arrays: NV_PTR and NV_COUNT, elements big-endian and unaligned.
.include "macros.inc"

; Tag types
.set TAG_BYTE, 1
.set TAG_SHORT, 2
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_BYTES, 7
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set TAG_LONGS, 12
.set MAX_DEPTH, 512

.set NW_BUF, 0
.set NW_LEN, 8
.set NW_CAP, 16
.set NW_SIZE, 32

.set NV_PTR, 0      ; payload: first element of strings, arrays and lists, first entry of a compound
.set NV_END, 8      ; end of the payload
.set NV_TYPE, 16
.set NV_COUNT, 20   ; bytes of a string, elements of an array or list
.set NV_ELEM, 24    ; element type of a list
.set NV_KEYLEN, 28
.set NV_KEY, 32     ; not NUL-terminated; NULL for list elements
.set NV_SIZE, 48

.set NI_POS, 0
.set NI_END, 8
.set NI_ELEM, 16    ; element type, or -1 while walking a compound
.set NI_LEFT, 20
.set NI_SIZE, 32

; z_stream
.set Z_NEXT_IN, 0
.set Z_AVAIL_IN, 8
.set Z_NEXT_OUT, 24
.set Z_AVAIL_OUT, 32
.set Z_TOTAL_OUT, 40
.set Z_SIZE, 112

; ---------------------------------------------------------------- writer

; _nbtw_init(NW*)
FN _nbtw_init
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    ret

; _nbtw_free(NW*)
FN _nbtw_free
    ldr x9, [x0, #NW_BUF]
    stp xzr, xzr, [x0]
    str xzr, [x0, #NW_CAP]
    mov x0, x9
    b _free

; grow(NW*, n) -> pointer to n new bytes at the end, already counted in NW_LEN
Lgrow:
    ldp x9, x10, [x0, #NW_BUF]
    ldr x11, [x0, #NW_CAP]
    add x12, x10, x1
    cmp x12, x11
    b.hi 1f
    str x12, [x0, #NW_LEN]
    add x0, x9, x10
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov w21, #16384                 ; double until it fits
    cmp x11, x21
    csel x21, x11, x21, hi
2:  lsl x21, x21, #1
    cmp x21, x12
    b.lo 2b
    mov x0, x9
    mov x1, x21
    bl _realloc
    cbz x0, 3f
    str x0, [x19, #NW_BUF]
    str x21, [x19, #NW_CAP]
    mov x0, x19
    mov x1, x20
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    b Lgrow
3:  CSTR x0, "nbt: out of memory"
    b _rt_panic

; str(NW*, cstr): u16 length and the bytes. A string over 65535 bytes is written empty, as
; vanilla's disk writer does.
Lstr:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl _strlen
    mov w9, #65535
    cmp x0, x9
    csel x21, xzr, x0, hi
    ADR x9, Lnothing
    csel x20, x9, x20, hi
    add x21, x21, x21, lsr #1       ; four bytes may become six
    add x21, x21, #2
    mov x0, x19
    mov x1, x21
    bl Lgrow
    mov x9, x0                      ; the length goes here
    add x0, x0, #2
    mov x1, x20
    sub x2, x21, #2
    mov x20, x9
    bl _nbt_mutf8
    mov w9, #65535
    cmp x0, x9
    csel x0, xzr, x0, hi
    rev16 w9, w0
    strh w9, [x20]
    ldr x9, [x19, #NW_LEN]
    sub x9, x9, x21
    add x9, x9, x0
    add x9, x9, #2
    str x9, [x19, #NW_LEN]
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _nbt_mutf8(dst, cstr src, x2 cap) -> bytes written, without an end, or -1 when cap is too small. NBT strings are
; Java's modified UTF-8: a character of four bytes becomes a surrogate pair of three bytes each. Text that is in that
; form already stays. A byte that belongs to no character becomes '?', or the whole file could not be read again.
; Leaf, clobbers x0-x2 and x9-x14.
FN _nbt_mutf8
    mov x14, x0
    add x2, x0, x2
1:  ldrb w9, [x1]
    cbz w9, 8f
    tbz w9, #7, 2f
.macro NEXTB r, n                       ; a byte that continues; the end of the text is none
    ldrb \r, [x1, #\n]
    and w13, \r, #0xc0
    cmp w13, #0x80
    b.ne 6f
.endm
    NEXTB w10, 1
    lsr w13, w9, #5
    cmp w13, #6
    b.eq 3f
    NEXTB w11, 2
    lsr w13, w9, #4
    cmp w13, #14
    b.eq 4f
    NEXTB w12, 3
    lsr w13, w9, #3
    cmp w13, #30
    b.ne 6f
    and w12, w12, #63
    bfi w12, w11, #6, #6
    bfi w12, w10, #12, #6
    bfi w12, w9, #18, #3
    sub w12, w12, #0x10000
    lsr w13, w12, #20               ; below 0x10000 or above 0x10FFFF
    cbnz w13, 6f
    sub x13, x2, x0
    cmp x13, #6
    b.lt 9f
    mov w9, #0xed
    strb w9, [x0], #1
    lsr w10, w12, #16
    add w10, w10, #0xa0
    strb w10, [x0], #1
    ubfx w10, w12, #10, #6
    orr w10, w10, #0x80
    strb w10, [x0], #1
    strb w9, [x0], #1
    ubfx w10, w12, #6, #4
    add w10, w10, #0xb0
    strb w10, [x0], #1
    and w10, w12, #63
    orr w10, w10, #0x80
    strb w10, [x0], #1
    add x1, x1, #4
    b 1b
6:  mov w9, #'?'
2:  cmp x0, x2
    b.hs 9f
    strb w9, [x0], #1
    add x1, x1, #1
    b 1b
3:  sub x13, x2, x0
    cmp x13, #2
    b.lt 9f
    strb w9, [x0], #1
    strb w10, [x0], #1
    add x1, x1, #2
    b 1b
4:  sub x13, x2, x0
    cmp x13, #3
    b.lt 9f
    strb w9, [x0], #1
    strb w10, [x0], #1
    strb w11, [x0], #1
    add x1, x1, #3
    b 1b
8:  sub x0, x0, x14
    ret
9:  mov x0, #-1
    ret
Lnothing: .long 0

; head(NW*, name or NULL, w2 type): type byte and name
Lhead:
    cbz x1, 1f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    mov x1, #1
    bl Lgrow
    ldr x2, [sp, #32]
    strb w2, [x0]
    ldp x0, x1, [sp, #16]
    bl Lstr
    ldp x29, x30, [sp], #48
1:  ret

FN _nbtw_byte
    mov w3, #TAG_BYTE
    b Lscalar
FN _nbtw_short
    mov w3, #TAG_SHORT
    b Lscalar
FN _nbtw_int
    mov w3, #TAG_INT
    b Lscalar
FN _nbtw_float
    fmov w2, s0
    mov w3, #TAG_FLOAT
    b Lscalar
FN _nbtw_double
    fmov x2, d0
    mov w3, #TAG_DOUBLE
    b Lscalar
FN _nbtw_long
    mov w3, #TAG_LONG
; scalar(NW*, name, x2 bits, w3 type): header and big-endian value
Lscalar:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x2
    adr x9, Lsizes
    ldrb w21, [x9, w3, uxtw]
    mov w2, w3
    bl Lhead
    mov x0, x19                     ; store 8 bytes, keep the first `size`
    mov x1, #8
    bl Lgrow
    mov w9, #64
    sub w9, w9, w21, lsl #3
    lsl x10, x20, x9
    rev x10, x10
    str x10, [x0]
    ldr x9, [x19, #NW_LEN]
    sub x9, x9, #8
    add x9, x9, x21
    str x9, [x19, #NW_LEN]
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; Payload size of each fixed-size type, 0 for the others
Lsizes: .byte 0, 1, 2, 4, 8, 4, 8, 0, 0, 0, 0, 0, 0
    .p2align 2

; _nbtw_string(NW*, name, cstr)
FN _nbtw_string
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    mov w2, #TAG_STRING
    bl Lhead
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    b Lstr

; _nbtw_begin(NW*, name)
FN _nbtw_begin
    mov w2, #TAG_COMPOUND
    b Lhead

; _nbtw_end(NW*)
FN _nbtw_end
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, #1
    bl Lgrow
    strb wzr, [x0]
    ldp x29, x30, [sp], #16
    ret

; _nbtw_raw(NW*, ptr, x2 length)
FN _nbtw_raw
    cbz x2, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    mov x1, x2
    bl Lgrow
    ldp x1, x2, [sp, #16]
    bl _memcpy
    ldp x29, x30, [sp], #32
1:  ret

; _nbtw_list(NW*, name, w2 element type, w3 count)
FN _nbtw_list
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x2, x3, [sp, #16]
    str x0, [sp, #32]
    mov w2, #TAG_LIST
    bl Lhead
    ldr x0, [sp, #32]
    mov x1, #5
    bl Lgrow
    ldp x2, x3, [sp, #16]
    strb w2, [x0]
    rev w3, w3
    str w3, [x0, #1]
    ldp x29, x30, [sp], #48
    ret

FN _nbtw_bytes
    mov w4, #TAG_BYTES
    mov w5, #0
    b Larray
FN _nbtw_ints
    mov w4, #TAG_INTS
    mov w5, #2
    b Larray
FN _nbtw_longs
    mov w4, #TAG_LONGS
    mov w5, #3
; array(NW*, name, ptr, w3 count, w4 type, w5 log2 of the element size)
Larray:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x2
    mov w21, w3
    mov w22, w5
    mov w2, w4
    bl Lhead
    mov x0, x19
    lsl x1, x21, x22
    add x1, x1, #4
    bl Lgrow
    rev w9, w21
    str w9, [x0], #4
    cbz w21, 9f
    cmp w22, #2
    b.eq 2f
    b.hi 3f
1:  ldrb w9, [x20], #1
    strb w9, [x0], #1
    subs w21, w21, #1
    b.ne 1b
    b 9f
2:  ldr w9, [x20], #4
    rev w9, w9
    str w9, [x0], #4
    subs w21, w21, #1
    b.ne 2b
    b 9f
3:  ldr x9, [x20], #8
    rev x9, x9
    str x9, [x0], #8
    subs w21, w21, #1
    b.ne 3b
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- reader

; string(x0 p, x1 end) -> x0 past it or 0, x2 its bytes, w3 its length. Checks bounds and that it
; is Java's modified UTF-8 (1 to 3 byte sequences). Leaf, clobbers x9-x11.
Lstring:
    sub x9, x1, x0
    cmp x9, #2
    b.lt 8f
    ldrh w3, [x0], #2
    rev16 w3, w3
    sub x9, x9, #2
    cmp x9, x3
    b.lo 8f
    mov x2, x0
    mov x9, x0
    add x0, x0, x3
1:  cmp x9, x0
    b.hs 9f
    ldrb w10, [x9], #1
    tbz w10, #7, 1b
    and w11, w10, #0xe0             ; 110xxxxx: one more byte
    cmp w11, #0xc0
    b.eq 2f
    and w11, w10, #0xf0             ; 1110xxxx: two more
    cmp w11, #0xe0
    b.ne 8f
    cmp x9, x0
    b.hs 8f
    ldrb w11, [x9], #1
    and w11, w11, #0xc0
    cmp w11, #0x80
    b.ne 8f
2:  cmp x9, x0
    b.hs 8f
    ldrb w11, [x9], #1
    and w11, w11, #0xc0
    cmp w11, #0x80
    b.eq 1b
8:  mov x0, #0
9:  ret

; skip(x0 p, x1 end, w2 type, w3 depth) -> x0 past the payload, or 0 if it is invalid or does not
; end before `end`. Every element takes at least one byte, so the work is bounded by the input.
Lskip:
    cmp w2, #TAG_LONGS
    b.hi Lskip_bad
    cbz w2, Lskip_bad
    cmp w2, #TAG_LIST
    b.eq Lskip_list
    cmp w2, #TAG_COMPOUND
    b.eq Lskip_compound
    cmp w2, #TAG_STRING
    b.eq Lstring
    sub x9, x1, x0                  ; bytes left
    adr x10, Lsizes
    ldrb w10, [x10, w2, uxtw]
    cbz w10, 1f
    cmp x9, x10
    b.lt Lskip_bad
    add x0, x0, x10
    ret
1:  cmp x9, #4                      ; array: count, then count << (0, 2 or 3) bytes
    b.lt Lskip_bad
    ldr w10, [x0], #4
    rev w10, w10
    tbnz w10, #31, Lskip_bad
    sub x9, x9, #4
    mov w11, #0
    cmp w2, #TAG_BYTES
    b.eq 2f
    sub w11, w2, #TAG_INTS-2
2:  lsl x10, x10, x11
    cmp x10, x9
    b.hi Lskip_bad
    add x0, x0, x10
    ret
Lskip_bad:
    mov x0, #0
    ret

Lskip_list:
    cmp w3, #MAX_DEPTH
    b.hs Lskip_bad
    sub x9, x1, x0
    cmp x9, #5
    b.lt Lskip_bad
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x1
    add w20, w3, #1
    ldrb w21, [x0]
    ldr w22, [x0, #1]
    add x0, x0, #5
    rev w22, w22
    tbnz w22, #31, 8f
1:  cbz w22, 9f                     ; an empty list may have any element type
    mov x1, x19
    mov w2, w21
    mov w3, w20
    bl Lskip
    cbz x0, 9f
    sub w22, w22, #1
    b 1b
8:  mov x0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

Lskip_compound:
    cmp w3, #MAX_DEPTH
    b.hs Lskip_bad
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x1
    add w20, w3, #1
1:  cmp x0, x19
    b.hs 8f
    ldrb w21, [x0], #1
    cbz w21, 9f
    mov x1, x19
    bl Lstring
    cbz x0, 9f
    mov x1, x19
    mov w2, w21
    mov w3, w20
    bl Lskip
    cbnz x0, 1b
8:  mov x0, #0
9:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; load(x0 NV*, x1 p, x2 end, w3 type): describes a payload that skip has accepted. Leaves the key.
Lload:
    str w3, [x0, #NV_TYPE]
    stp wzr, wzr, [x0, #NV_COUNT]
    cmp w3, #TAG_BYTES
    b.lo 9f
    cmp w3, #TAG_COMPOUND
    b.eq 9f
    cmp w3, #TAG_STRING
    b.eq 1f
    cmp w3, #TAG_LIST
    b.ne 2f
    ldrb w9, [x1], #1
    str w9, [x0, #NV_ELEM]
2:  ldr w9, [x1], #4
    rev w9, w9
    str w9, [x0, #NV_COUNT]
    b 9f
1:  ldrh w9, [x1], #2
    rev16 w9, w9
    str w9, [x0, #NV_COUNT]
9:  stp x1, x2, [x0, #NV_PTR]
    ret

; _nbtr_root(NV *out, bytes, len) -> 1 or 0
FN _nbtr_root
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    cmp x2, #3
    b.lo 8f
    ldrb w9, [x1]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    ldrh w10, [x1, #1]              ; the root's name is skipped unread, as vanilla does
    rev16 w10, w10
    add x10, x10, #3
    cmp x10, x2
    b.hi 8f
    add x20, x1, x10
    add x1, x1, x2
    mov x0, x20
    mov w2, #TAG_COMPOUND
    mov w3, #0
    bl Lskip
    cbz x0, 8f
    mov x2, x0
    mov x0, x19
    mov x1, x20
    mov w3, #TAG_COMPOUND
    str wzr, [x0, #NV_KEYLEN]
    str xzr, [x0, #NV_KEY]
    bl Lload
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _nbtr_iter(NI*, const NV *list or compound). Any other type gives an empty walk.
FN _nbtr_iter
    ldp x9, x10, [x1, #NV_PTR]
    stp x9, x10, [x0, #NI_POS]
    ldr w11, [x1, #NV_TYPE]
    mov w12, #0
    mov w13, #0
    cmp w11, #TAG_COMPOUND
    b.eq 1f
    cmp w11, #TAG_LIST
    b.ne 2f
    ldr w12, [x1, #NV_ELEM]
    ldr w13, [x1, #NV_COUNT]
    b 2f
1:  mov w12, #-1
2:  stp w12, w13, [x0, #NI_ELEM]
    ret

; _nbtr_next(NI*, NV *out) -> type, or 0 at the end
FN _nbtr_next
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    ldp x0, x1, [x19, #NI_POS]
    ldp w21, w9, [x19, #NI_ELEM]
    tbnz w21, #31, 1f
    cbz w9, 8f                      ; list: elements have a common type and no key
    mov x2, #0
    mov w3, #0
    b 2f
1:  cmp x0, x1                      ; compound: type and key, or the end tag
    b.hs 8f
    ldrb w21, [x0], #1
    cbz w21, 8f
    bl Lstring
    cbz x0, 8f
2:  mov x22, x0
    str w3, [x20, #NV_KEYLEN]
    str x2, [x20, #NV_KEY]
    ldr x1, [x19, #NI_END]
    mov w2, w21
    mov w3, #1
    bl Lskip
    cbz x0, 8f
    str x0, [x19, #NI_POS]
    ldr w9, [x19, #NI_ELEM]
    tbnz w9, #31, 3f
    ldr w10, [x19, #NI_LEFT]
    sub w10, w10, #1
    str w10, [x19, #NI_LEFT]
    cmp w9, #TAG_COMPOUND
    b.ne 3f
    ; A list of mixed types wraps its elements in compounds with one entry whose key is empty
    ldrb w9, [x22]
    cbz w9, 3f
    ldrh w10, [x22, #1]
    cbnz w10, 3f
    ldr x1, [x19, #NI_POS]
    add x0, x22, #3
    mov w2, w9
    mov w3, #1
    bl Lskip
    ldrb w9, [x0]                   ; skip accepted the whole element, so its end tag is there
    cbnz w9, 4f
    ldrb w21, [x22], #3
    mov x2, x0
    b 5f
4:  ldr x0, [x19, #NI_POS]
3:  ldr x2, [x19, #NI_POS]
5:  mov x0, x20
    mov x1, x22
    mov w3, w21
    bl Lload
    mov w0, w21
    b 9f
8:  mov w0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _nbtr_get(NV *out, const NV *compound, key) -> type or 0
FN _nbtr_get
    stp x29, x30, [sp, #-144]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    ; [sp,#48] NI, [sp,#80] NV
    mov x19, x0
    mov x20, x2
    mov w21, #0
    ldr w9, [x1, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #48
    bl _nbtr_iter
    mov x0, x20
    bl _strlen
    mov x22, x0
1:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 9f
    ldr w2, [sp, #80+NV_KEYLEN]
    cmp x2, x22
    b.ne 1b
    ldr x0, [sp, #80+NV_KEY]
    mov x1, x20
    bl _memcmp
    cbnz w0, 1b
    ldr w21, [sp, #80+NV_TYPE]
    ldp q0, q1, [sp, #80]
    ldr q2, [sp, #112]
    stp q0, q1, [x19]
    str q2, [x19, #32]
    b 1b
9:  mov w0, w21
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #144
    ret

; _nbtr_int(const NV*) -> i64
FN _nbtr_int
    ldr w9, [x0, #NV_TYPE]
    ldr x10, [x0, #NV_PTR]
    mov x0, #0
    cmp w9, #TAG_BYTE
    b.eq 1f
    cmp w9, #TAG_SHORT
    b.eq 2f
    cmp w9, #TAG_INT
    b.eq 3f
    cmp w9, #TAG_LONG
    b.ne 9f
    ldr x0, [x10]
    rev x0, x0
    ret
1:  ldrsb x0, [x10]
    ret
2:  ldrh w0, [x10]
    rev16 w0, w0
    sxth x0, w0
    ret
3:  ldr w0, [x10]
    rev w0, w0
    sxtw x0, w0
9:  ret

; _nbtr_num(const NV*) -> double
FN _nbtr_num
    ldr w9, [x0, #NV_TYPE]
    ldr x10, [x0, #NV_PTR]
    cmp w9, #TAG_FLOAT
    b.eq 1f
    cmp w9, #TAG_DOUBLE
    b.eq 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nbtr_int
    scvtf d0, x0
    ldp x29, x30, [sp], #16
    ret
1:  ldr w9, [x10]
    rev w9, w9
    fmov s0, w9
    fcvt d0, s0
    ret
2:  ldr x9, [x10]
    rev x9, x9
    fmov d0, x9
    ret

; _nbtr_is(const NV*, cstr) -> 1 if it is that string
FN _nbtr_is
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.ne 8f
    ldr w10, [x0, #NV_COUNT]
    ldr x11, [x0, #NV_PTR]
1:  ldrb w12, [x1], #1
    cbz w10, 2f
    ldrb w13, [x11], #1
    cbz w12, 8f
    cmp w12, w13
    b.ne 8f
    sub w10, w10, #1
    b 1b
2:  cmp w12, #0
    cset w0, eq
    ret
8:  mov w0, #0
    ret

; _nbtr_str(const NV*, buf, cap) -> length of the NUL-terminated copy, or -1 if it is not a string
; or does not fit. The copy is plain UTF-8: surrogate pairs (see _nbt_mutf8) are joined to four bytes.
FN _nbtr_str
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.ne 8f
    ldr w10, [x0, #NV_COUNT]
    cmp x10, x2
    b.hs 8f
    ldr x11, [x0, #NV_PTR]
    mov x0, x1
1:  cbz x10, 2f
    ldrb w12, [x11], #1
    sub x10, x10, #1
    cmp w12, #0xed
    b.eq 4f
3:  strb w12, [x1], #1
    b 1b
4:  cmp x10, #5
    b.lo 3b
    ldrb w13, [x11]
    ldrb w14, [x11, #2]
    ldrb w15, [x11, #3]
    lsr w9, w13, #4
    cmp w9, #10                     ; ED A. .. ED B. ..
    b.ne 3b
    cmp w14, #0xed
    b.ne 3b
    lsr w9, w15, #4
    cmp w9, #11
    b.ne 3b
    ldrb w14, [x11, #1]
    ldrb w9, [x11, #4]
    and w9, w9, #63
    bfi w9, w15, #6, #4
    bfi w9, w14, #10, #6
    bfi w9, w13, #16, #4
    add w9, w9, #0x10000
    lsr w12, w9, #18
    orr w12, w12, #0xf0
    strb w12, [x1], #1
.irp s, 12, 6, 0
    ubfx w12, w9, #\s, #6
    orr w12, w12, #0x80
    strb w12, [x1], #1
.endr
    add x11, x11, #5
    sub x10, x10, #5
    b 1b
2:  strb wzr, [x1]
    sub x0, x1, x0
    ret
8:  mov x0, #-1
    ret

; ---------------------------------------------------------------- compression

; _nbt_deflate(src, len, u64 *outlen, w3 gzip, x4 head) -> malloc'd buffer or NULL. The stream
; starts `head` bytes in (they are zero) and at least 4096 zero bytes follow it. outlen counts the
; stream alone. zlib format, or gzip when w3 is 1.
FN _nbt_deflate
    ENTER Z_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x4
    stp xzr, xzr, [sp, #64]         ; zalloc, zfree
    str xzr, [sp, #80]              ; opaque
    str x19, [sp, #Z_NEXT_IN]
    str w20, [sp, #Z_AVAIL_IN]
    mov w9, #15                     ; window bits; 16 more selects gzip
    add w3, w9, w3, lsl #4
    mov x0, sp
    mov w1, #5                      ; Horizon's level
    mov w2, #8                      ; Z_DEFLATED
    mov w4, #8
    mov w5, #0
    CSTR x6, "1.2.12"
    mov w7, #Z_SIZE
    bl _deflateInit2_
    cbnz w0, 8f
    mov x0, sp
    mov x1, x20
    bl _deflateBound
    mov x23, x0
    add x0, x0, x22
    add x0, x0, #4096
    bl _rt_alloc
    mov x24, x0
    add x9, x0, x22
    str x9, [sp, #Z_NEXT_OUT]
    str w23, [sp, #Z_AVAIL_OUT]
    mov x0, sp
    mov w1, #4                      ; Z_FINISH
    bl _deflate
    mov w25, w0
    ldr x9, [sp, #Z_TOTAL_OUT]
    str x9, [x21]
    mov x0, sp
    bl _deflateEnd
    mov x0, x24
    cmp w25, #1                     ; Z_STREAM_END
    b.eq 9f
    bl _free
8:  mov x0, #0
9:  LEAVE

; _nbt_inflate(src, len, u64 *outlen, x3 max) -> malloc'd bytes, or NULL if the stream is damaged,
; cut short or longer than max. Takes zlib and gzip.
FN _nbt_inflate
    ENTER Z_SIZE
    mov x19, x2
    mov x20, x3
    mov x21, #0                     ; buffer
    stp xzr, xzr, [sp, #64]
    str xzr, [sp, #80]
    str x0, [sp, #Z_NEXT_IN]
    str w1, [sp, #Z_AVAIL_IN]
    lsl x22, x1, #2                 ; first guess at the size
    mov w9, #65536
    cmp x22, x9
    csel x22, x22, x9, hi
    mov x0, sp
    mov w1, #47                     ; 15 window bits, +32 detects zlib or gzip
    CSTR x2, "1.2.12"
    mov w3, #Z_SIZE
    bl _inflateInit2_
    cbnz w0, 8f
1:  cmp x22, x20
    csel x22, x22, x20, lo
    mov x0, x21
    mov x1, x22
    bl _realloc
    cbz x0, 7f
    mov x21, x0
    ldr x9, [sp, #Z_TOTAL_OUT]
    add x10, x21, x9
    str x10, [sp, #Z_NEXT_OUT]
    sub x10, x22, x9
    str w10, [sp, #Z_AVAIL_OUT]
    mov x0, sp
    mov w1, #0
    bl _inflate
    cmp w0, #1                      ; Z_STREAM_END
    b.eq 6f
    cbnz w0, 7f
    ldr w9, [sp, #Z_AVAIL_OUT]      ; room left but no end: the input stopped early
    cbnz w9, 7f
    cmp x22, x20
    b.hs 7f
    lsl x22, x22, #1
    b 1b
6:  ldr x9, [sp, #Z_TOTAL_OUT]
    str x9, [x19]
    mov x0, sp
    bl _inflateEnd
    mov x0, x21
    b 9f
7:  mov x0, sp
    bl _inflateEnd
8:  mov x0, x21
    bl _free
    mov x0, #0
9:  LEAVE
