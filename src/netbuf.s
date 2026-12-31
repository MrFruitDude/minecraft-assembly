; Packet reader and writer for every wire type of protocol 779.
; Source: horizon-protocol/src/buf.rs, item.rs, item/skip.rs, text.rs; horizon-core/src/nbt.rs.
;
; Reader. RB (32 bytes) walks one packet body in place. Errors stick: the first bad read sets RB_ERR to
; its text and moves RB_PTR to the end, and every later read returns 0. A caller reads all fields and
; then asks _nb_done once. Loops over a count must stop when RB_ERR is set.
; Writer. WB (32 bytes) is a growing buffer: WB_BUF, WB_LEN. Everything here is MT.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set RB_PTR, 0
.set RB_END, 8
.set RB_ERR, 16                     ; cstr, 0 = no error
.set RB_START, 24
.set RB_SIZE, 32

.set WB_BUF, 0
.set WB_LEN, 8
.set WB_CAP, 16
.set WB_SIZE, 32

; NV as in nbt.s
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32

; TS: a run of text with one style
.set TS_START, 0                    ; u32 byte offset
.set TS_LEN, 4                      ; u32 bytes
.set TS_COLOR, 8                    ; u32 RGB, or -1 when not set
.set TS_FLAGS, 12                   ; u32 1 bold, 2 italic, 4 underlined, 8 strikethrough, 16 obfuscated
.set TS_SIZE, 16

.set NBT_QUOTA, 2097152             ; NbtAccounter.defaultQuota
.set NBT_NODES, NBT_QUOTA / 8
.set NBT_DEPTH, 512
.set ITEM_DEPTH, 64                 ; item.rs MAX_NESTING
.set NCOMP, 123                     ; data component types
.set COMP_DAMAGE, 3                 ; item.rs component::DAMAGE

; ---------------------------------------------------------------- reader

; _nb_init(RB*, const u8*, len)
FN _nb_init
    add x2, x1, x2
    stp x1, x2, [x0]
    stp xzr, x1, [x0, #RB_ERR]
    ret

; _nb_fail(RB*, cstr) -> 0: keeps the first error and ends the packet
FN _nb_fail
    ldr x9, [x0, #RB_ERR]
    cbnz x9, 1f
    str x1, [x0, #RB_ERR]
1:  ldr x9, [x0, #RB_END]
    str x9, [x0, #RB_PTR]
    mov x0, #0
    movi d0, #0
    ret

; Shared exits of the leaf readers, x0 = RB
trunc:
    CSTR x1, "the packet ends early"
    b _nb_fail
badcount:
    CSTR x1, "bad length"
    b _nb_fail

; x9 = position, x10 = end; leaves when fewer than n bytes are left
.macro NEED n
    ldp x9, x10, [x0]
    sub x11, x10, x9
    cmp x11, #\n
    b.lo trunc
.endm

; _nb_left(RB*) -> x0 bytes left
FN _nb_left
    ldp x9, x10, [x0]
    sub x0, x10, x9
    ret

; _nb_done(RB*) -> 0 when everything was read without an error, else -1 with RB_ERR set
FN _nb_done
    ldr x9, [x0, #RB_ERR]
    cbnz x9, 1f
    ldp x9, x10, [x0]
    cmp x9, x10
    b.ne 2f
    mov w0, #0
    ret
2:  stp x29, x30, [sp, #-16]!
    CSTR x1, "the packet is larger than expected"
    bl _nb_fail
    ldp x29, x30, [sp], #16
1:  mov w0, #-1
    ret

; Fixed-size reads. Integers and floats are big-endian.
FN _nb_u8
    NEED 1
    ldrb w12, [x9], #1
    str x9, [x0]
    mov w0, w12
    ret
FN _nb_i8
    NEED 1
    ldrsb w12, [x9], #1
    str x9, [x0]
    mov w0, w12
    ret
FN _nb_bool
    NEED 1
    ldrb w12, [x9], #1
    str x9, [x0]
    cmp w12, #0
    cset w0, ne
    ret
FN _nb_u16
    NEED 2
    ldrh w12, [x9], #2
    str x9, [x0]
    rev16 w0, w12
    ret
FN _nb_i16
    NEED 2
    ldrh w12, [x9], #2
    str x9, [x0]
    rev16 w0, w12
    sxth w0, w0
    ret
FN _nb_i32
    NEED 4
    ldr w12, [x9], #4
    str x9, [x0]
    rev w0, w12
    ret
FN _nb_i64
    NEED 8
    ldr x12, [x9], #8
    str x9, [x0]
    rev x0, x12
    ret
FN _nb_f32
    NEED 4
    ldr w12, [x9], #4
    str x9, [x0]
    rev w12, w12
    fmov s0, w12
    ret
FN _nb_f64
    NEED 8
    ldr x12, [x9], #8
    str x9, [x0]
    rev x12, x12
    fmov d0, x12
    ret
; _nb_angle(RB*) -> s0 degrees: byte * 360 / 256
FN _nb_angle
    NEED 1
    ldrsb w12, [x9], #1
    str x9, [x0]
    scvtf s0, w12
    MOV32 w12, 0x43b40000           ; 360
    fmov s1, w12
    fmul s0, s0, s1
    MOV32 w12, 0x43800000           ; 256
    fmov s1, w12
    fdiv s0, s0, s1
    ret
; _nb_uuid(RB*, u64 out[2]): high half first, as numbers
FN _nb_uuid
    NEED 16
    ldp x12, x13, [x9], #16
    str x9, [x0]
    rev x12, x12
    rev x13, x13
    stp x12, x13, [x1]
    ret

; _nb_varint(RB*) -> w0. At most 5 bytes; the fifth byte's high bits are dropped.
FN _nb_varint
    ldp x9, x10, [x0]
    mov w12, #0
    mov w13, #0
1:  cmp x9, x10
    b.hs trunc
    ldrb w11, [x9], #1
    and w14, w11, #0x7f
    lsl w14, w14, w13
    orr w12, w12, w14
    tbz w11, #7, 2f
    add w13, w13, #7
    cmp w13, #35
    b.lo 1b
    CSTR x1, "VarInt too big"
    b _nb_fail
2:  str x9, [x0]
    mov w0, w12
    ret
; _nb_varlong(RB*) -> x0. At most 10 bytes.
FN _nb_varlong
    ldp x9, x10, [x0]
    mov x12, #0
    mov w13, #0
1:  cmp x9, x10
    b.hs trunc
    ldrb w11, [x9], #1
    and x14, x11, #0x7f
    lsl x14, x14, x13
    orr x12, x12, x14
    tbz w11, #7, 2f
    add w13, w13, #7
    cmp w13, #70
    b.lo 1b
    CSTR x1, "VarLong too big"
    b _nb_fail
2:  str x9, [x0]
    mov x0, x12
    ret
; _nb_optvarint(RB*, u32 *value) -> 1 with a value, 0 without (or on an error)
FN _nb_optvarint
    stp x29, x30, [sp, #-32]!
    str x1, [sp, #16]
    bl _nb_varint
    ldr x1, [sp, #16]
    sub w9, w0, #1
    str w9, [x1]
    cmp w0, #0
    cset w0, ne
    ldp x29, x30, [sp], #32
    ret

; _nb_count(RB*, w1 max) -> w0: a VarInt that must be 0..max
FN _nb_count
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    bl _nb_varint
    mov w9, w0
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    cmp w9, w1
    b.hi badcount
    mov w0, w9
    ret
; _nb_list(RB*) -> w0: a count that cannot pass the bytes left (every element takes at least one)
FN _nb_list
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    bl _nb_varint
    mov w9, w0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ldp x10, x11, [x0]
    sub x11, x11, x10
    cmp x9, x11
    b.hi badcount
    mov w0, w9
    ret

; _nb_bytes(RB*, x1 n) -> pointer to the next n bytes, NULL on an error
FN _nb_bytes
    ldp x9, x10, [x0]
    ldr x12, [x0, #RB_ERR]
    cbnz x12, trunc
    sub x11, x10, x9
    cmp x11, x1
    b.lo trunc
    add x10, x9, x1
    str x10, [x0]
    mov x0, x9
    ret
; _nb_rest(RB*, u64 *len) -> pointer to everything left
FN _nb_rest
    ldp x9, x10, [x0]
    sub x11, x10, x9
    str x11, [x1]
    str x10, [x0]
    mov x0, x9
    ret
; _nb_byte_array(RB*, w1 max, u64 *len) -> pointer
FN _nb_byte_array
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x2
    str xzr, [x20]
    bl _nb_count
    mov w1, w0
    str x1, [sp, #32]
    mov x0, x19
    bl _nb_bytes
    ldr x1, [sp, #32]
    cmp x0, #0
    csel x1, x1, xzr, ne
    str x1, [x20]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; _nb_longs(RB*, u64 *count) -> pointer to that many big-endian i64, unaligned
FN _nb_longs
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    str xzr, [x20]
    bl _nb_left
    lsr x1, x0, #3
    mov x0, x19
    bl _nb_count
    mov w9, w0
    str x9, [sp, #32]
    lsl x1, x9, #3
    mov x0, x19
    bl _nb_bytes
    ldr x1, [sp, #32]
    cmp x0, #0
    csel x1, x1, xzr, ne
    str x1, [x20]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; _nb_bitset(RB*, u64 *bytes) -> pointer to the set's bytes; bit i is bit i%8 of byte i/8
FN _nb_bitset
    mov x2, x1
    ldp x9, x10, [x0]
    sub x1, x10, x9
    b _nb_byte_array
; _nb_bit(const u8 *set, x1 bytes, w2 i) -> 0 or 1
FN _nb_bit
    lsr w9, w2, #3
    cmp x9, x1
    b.hs 1f
    ldrb w9, [x0, x9]
    and w2, w2, #7
    lsr w9, w9, w2
    and w0, w9, #1
    ret
1:  mov w0, #0
    ret

; Packed positions, i32 x, y, z each
FN _nb_pos
    NEED 8
    ldr x12, [x9], #8
    str x9, [x0]
; _nb_unpack_pos(any, i32 out[3], x12 packed)
    rev x12, x12
    asr x13, x12, #38
    sbfx x14, x12, #0, #12
    sbfx x15, x12, #12, #26
    stp w13, w14, [x1]
    str w15, [x1, #8]
    ret
; _nb_sectionpos: x 22 bits, z 22, y 20
FN _nb_sectionpos
    NEED 8
    ldr x12, [x9], #8
    str x9, [x0]
    rev x12, x12
    asr x13, x12, #42
    sbfx x14, x12, #0, #20
    sbfx x15, x12, #20, #22
    stp w13, w14, [x1]
    str w15, [x1, #8]
    ret
; _nb_chunkpos(RB*, i32 out[2]): x in the low half
FN _nb_chunkpos
    NEED 8
    ldr x12, [x9], #8
    str x9, [x0]
    rev x12, x12
    str x12, [x1]
    ret

; _nb_lpvec3(RB*, double out[3]): buf.rs LpVec3, the low-precision velocity
FN _nb_lpvec3
    ldp x9, x10, [x0]
    stp xzr, xzr, [x1]
    str xzr, [x1, #16]
    cmp x9, x10
    b.hs trunc
    ldrb w12, [x9]
    cbnz w12, 1f
    add x9, x9, #1
    str x9, [x0]
    ret
1:  sub x11, x10, x9
    cmp x11, #6
    b.lo trunc
    ldrb w13, [x9, #1]
    ldr w14, [x9, #2]
    add x9, x9, #6
    str x9, [x0]
    rev w14, w14
    orr x12, x12, x13, lsl #8
    orr x12, x12, x14, lsl #16
    stp x29, x30, [sp, #-32]!
    stp x12, x1, [sp, #16]
    mov w9, #0
    tbz w12, #2, 2f
    bl _nb_varint
    mov w9, w0
2:  ldp x12, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    and x10, x12, #3
    orr x10, x10, x9, lsl #2
    ucvtf d7, x10
    MOV32 w10, 32766
    ucvtf d6, w10
    fmov d5, #2.0
    fmov d4, #1.0
    lsr x12, x12, #3
    mov w11, #3
3:  and w13, w12, #0x7fff
    cmp w13, w10
    csel w13, w13, w10, lo
    ucvtf d0, w13
    fmul d0, d0, d5
    fdiv d0, d0, d6
    fsub d0, d0, d4
    fmul d0, d0, d7
    str d0, [x1], #8
    lsr x12, x12, #15
    subs w11, w11, #1
    b.ne 3b
    ret

; ---------------------------------------------------------------- text on the wire

; u8step: one character at x9, end x10 -> w11 code point, x9 past it. Malformed input gives U+FFFD and
; consumes what Java's decoder does (buf.rs java_utf8): the longest valid start of a sequence, and an
; encoded surrogate as a whole. x9 < x10. Clobbers x12-x15.
u8step:
    ldrb w11, [x9], #1
    tbnz w11, #7, 1f
    ret
1:  mov w13, #0x80                  ; allowed range of the next byte
    mov w14, #0xbf
    cmp w11, #0xc2
    b.lo 8f
    cmp w11, #0xe0
    b.lo 5f
    cmp w11, #0xf0
    b.lo 3f
    cmp w11, #0xf4
    b.hi 8f
    mov w15, #0x8f
    csel w14, w15, w14, eq
    cmp w11, #0xf0
    mov w15, #0x90
    csel w13, w15, w13, eq
    and w11, w11, #7
    mov w12, #3
    b 6f
3:  cmp w11, #0xed
    b.eq 7f
    cmp w11, #0xe0
    mov w15, #0xa0
    csel w13, w15, w13, eq
    and w11, w11, #15
    mov w12, #2
    b 6f
5:  and w11, w11, #31
    mov w12, #1
6:  cmp x9, x10                     ; w12 bytes to come
    b.hs 8f
    ldrb w15, [x9]
    cmp w15, w13
    ccmp w15, w14, #2, hs           ; below the range: force "higher"
    b.hi 8f
    add x9, x9, #1
    and w15, w15, #0x3f
    orr w11, w15, w11, lsl #6
    mov w13, #0x80
    mov w14, #0xbf
    subs w12, w12, #1
    b.ne 6b
    ret
7:  mov w12, #2                     ; ED: A0..BF would be a surrogate
    mov w14, #0x9f
    cmp x9, x10
    b.hs 8f
    ldrb w15, [x9]
    and w11, w11, #15
    cmp w15, #0xa0
    b.lo 6b
    cmp w15, #0xbf
    b.hi 8f
    add x9, x9, #1
    cmp x9, x10
    b.hs 8f
    ldrb w15, [x9]
    and w15, w15, #0xc0
    cmp w15, #0x80
    cinc x9, x9, eq
8:  mov w11, #0xfffd
    ret

; u8put: writes w11 as UTF-8 at x0 -> x0 past it, needs 4 bytes of room. Clobbers w12.
u8put:
    cmp w11, #0x80
    b.hs 1f
    strb w11, [x0], #1
    ret
1:  cmp w11, #0x800
    b.hs 2f
    lsr w12, w11, #6
    orr w12, w12, #0xc0
    strb w12, [x0], #1
    b 4f
2:  lsr w12, w11, #16
    cbnz w12, 3f
    lsr w12, w11, #12
    orr w12, w12, #0xe0
    strb w12, [x0], #1
    b 5f
3:  lsr w12, w11, #18
    orr w12, w12, #0xf0
    strb w12, [x0], #1
    ubfx w12, w11, #12, #6
    orr w12, w12, #0x80
    strb w12, [x0], #1
5:  ubfx w12, w11, #6, #6
    orr w12, w12, #0x80
    strb w12, [x0], #1
4:  and w12, w11, #0x3f
    orr w12, w12, #0x80
    strb w12, [x0], #1
    ret

; _nb_str(RB*, w1 max, u64 *len) -> pointer to the raw bytes, or NULL on an error. Checks the byte length
; against 3 * max and the length in UTF-16 units against max, as Utf8String.read does. The bytes may
; hold malformed UTF-8: _nb_utf8 or _nb_str_copy replace it.
FN _nb_str
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov w20, w1
    mov x21, x2
    str xzr, [x21]
    bl _nb_varint
    mov w22, w0
    add w9, w20, w20, lsl #1
    cmp w22, w9
    b.hi 8f
    mov x0, x19
    mov w1, w22
    bl _nb_bytes
    cbz x0, 9f
    str x22, [x21]
    cmp w22, w20                    ; there are never more units than bytes
    b.ls 9f
    mov x9, x0
    add x10, x0, x22
    mov w1, #0
1:  cmp x9, x10
    b.hs 2f
    bl u8step
    cmp w11, #0x10000
    cinc w1, w1, hs
    add w1, w1, #1
    b 1b
2:  cmp w1, w20
    b.ls 9f
8:  str xzr, [x21]
    mov x0, x19
    CSTR x1, "string too long"
    bl _nb_fail
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _nb_utf8(char *out, x1 cap, const u8 *in, x3 len) -> length: valid UTF-8, NUL-terminated, cut at a
; character boundary to fit cap (at least 1). NUL characters are left out.
FN _nb_utf8
    stp x29, x30, [sp, #-16]!
    mov x4, x0
    add x5, x0, x1
    sub x5, x5, #1                  ; room for the NUL
    mov x9, x2
    add x10, x2, x3
1:  cmp x9, x10
    b.hs 2f
    bl u8step
    cbz w11, 1b
    mov w13, #1                     ; bytes it takes
    cmp w11, #0x80
    cinc w13, w13, hs
    cmp w11, #0x800
    cinc w13, w13, hs
    cmp w11, #0x10000
    cinc w13, w13, hs
    sub x14, x5, x0
    cmp x14, x13
    b.lo 2f
    bl u8put
    b 1b
2:  strb wzr, [x0]
    sub x0, x0, x4
    ldp x29, x30, [sp], #16
    ret

; _nb_str_copy(RB*, w1 max, char *out, x3 cap) -> length of the copy, 0 and "" on an error
FN _nb_str_copy
    stp x29, x30, [sp, #-48]!
    stp x2, x3, [sp, #16]
    add x2, sp, #32
    bl _nb_str
    mov x9, x0
    ldp x0, x1, [sp, #16]
    mov x2, x9
    ldr x3, [sp, #32]
    bl _nb_utf8
    ldp x29, x30, [sp], #48
    ret

; _nb_ident(RB*, char *out, x2 cap) -> length: a checked resource identifier with its namespace. An
; identifier that does not fit cap is an error.
FN _nb_ident
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    strb wzr, [x1]
    mov w1, #32767
    add x2, sp, #48
    bl _nb_str
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 9f
    ldr x1, [sp, #48]
    ; w3 = index of the first colon, or -1
    mov x3, #0
1:  cmp x3, x1
    b.hs 2f
    ldrb w9, [x0, x3]
    cmp w9, #':'
    b.eq 3f
    add x3, x3, #1
    b 1b
2:  mov x3, #-1
3:  mov x4, #0
4:  cmp x4, x1                      ; every other character: a-z 0-9 _ . - and / in the path
    b.hs 6f
    cmp x4, x3
    b.eq 5f
    ldrb w9, [x0, x4]
    sub w10, w9, #'a'
    cmp w10, #26
    b.lo 5f
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 5f
    cmp w9, #'_'
    b.eq 5f
    sub w10, w9, #'-'               ; '-' and '.' are neighbours
    cmp w10, #1
    b.ls 5f
    cmp w9, #'/'
    b.ne 8f
    cmp x4, x3                      ; a slash belongs after the colon, or anywhere without one
    ccmn x3, #1, #4, lt
    b.ne 8f
5:  add x4, x4, #1
    b 4b
6:  mov x5, x20
    cmp x3, #2                      ; the one name with valid characters that is refused: ".."
    b.ne 61f
    ldrh w9, [x0]
    mov w10, #0x2e2e
    cmp w9, w10
    b.eq 8f
61: cmp x3, #0
    b.gt 7f                         ; it has a namespace: copy as it is
    cset w9, eq                     ; skip a leading colon
    add x0, x0, x9
    sub x1, x1, x9
    CSTR x9, "minecraft:"
    add x10, x1, #10
    cmp x10, x21
    b.hs 8f
    ldr x10, [x9]
    ldrh w11, [x9, #8]
    str x10, [x5], #8
    strh w11, [x5], #2
7:  add x10, x5, x1
    sub x10, x10, x20
    cmp x10, x21
    b.hs 8f
    mov x22, x10
    strb wzr, [x20, x10]
71: cbz x1, 72f
    ldrb w9, [x0], #1
    strb w9, [x5], #1
    sub x1, x1, #1
    b 71b
72: mov x0, x22
    b 10f
8:  mov x0, x19
    CSTR x1, "invalid resource identifier"
    bl _nb_fail
9:  strb wzr, [x20]
    mov x0, #0
10: ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

; ---------------------------------------------------------------- network NBT

.section __TEXT,__const
nbt_charge: .byte 8,9,10,12,16,12,16,24,36,36,48,24,24,0,0,0      ; NbtAccounter, by type
nbt_fixed:  .byte 0,1,2,4,8,4,8,0,0,0,0,0,0,0,0,0                 ; payload bytes of the plain types
nbt_least:  .byte 0,1,2,4,8,4,8,4,2,5,1,4,4,0,0,0                 ; smallest payload of an element
.text
.p2align 2

; nbtpay: checks one payload. w0 type, x9 position, x10 end, x11 quota left, x12 nodes left, w13 depth.
; Returns x9 past it, or 0. Clobbers x0-x8, x14, x15. Recursion is bounded by NBT_DEPTH.
nbtpay:
    cmp w0, #12
    b.hi 99f
    subs x12, x12, #1
    b.lt 99f
    ADR x15, nbt_charge
    ldrb w1, [x15, w0, uxtw]
    subs x11, x11, x1
    b.lt 99f
    cmp w0, #6
    b.hi 1f
    add x15, x15, #16
    ldrb w1, [x15, w0, uxtw]
    sub x2, x10, x9
    cmp x2, x1
    b.lo 99f
    add x9, x9, x1
    ret
1:  cmp w0, #8
    b.eq nbtstr
    cmp w0, #9
    b.eq 20f
    cmp w0, #10
    b.eq 30f
    ; arrays
    sub x2, x10, x9
    cmp x2, #4
    b.lo 99f
    ldr w1, [x9], #4
    rev w1, w1
    tbnz w1, #31, 99f
    cmp w0, #7
    b.eq 2f
    lsl x1, x1, #2
    cmp w0, #12
    b.ne 2f
    lsl x1, x1, #1
2:  subs x11, x11, x1
    b.lt 99f
    sub x2, x10, x9
    cmp x2, x1
    b.lo 99f
    add x9, x9, x1
    ret
20: ; list
    cmp w13, #NBT_DEPTH
    b.hs 99f
    sub x2, x10, x9
    cmp x2, #5
    b.lo 99f
    ldrb w3, [x9], #1
    ldr w1, [x9], #4
    rev w1, w1
    tbnz w1, #31, 99f
    cbz w1, 21f
    sub w4, w3, #1
    cmp w4, #12
    b.hs 99f
21: cmp x1, x12
    b.gt 99f
    cmp w3, #12
    b.hi 22f                        ; an empty list may name any type
    add x15, x15, #32
    ldrb w4, [x15, w3, uxtw]
    mul x4, x4, x1
    sub x2, x10, x9
    cmp x4, x2
    b.hi 99f
22: lsl x4, x1, #2
    subs x11, x11, x4
    b.lt 99f
    cbz w1, 98f
    stp x29, x30, [sp, #-32]!
    stp w1, w3, [sp, #16]
    add w13, w13, #1
23: ldr w0, [sp, #20]
    bl nbtpay
    cbz x9, 24f
    ldr w1, [sp, #16]
    subs w1, w1, #1
    str w1, [sp, #16]
    b.ne 23b
24: sub w13, w13, #1
    ldp x29, x30, [sp], #32
98: ret
30: ; compound
    cmp w13, #NBT_DEPTH
    b.hs 99f
    stp x29, x30, [sp, #-32]!
    add w13, w13, #1
31: cmp x9, x10
    b.hs 38f
    ldrb w0, [x9], #1
    cbz w0, 39f
    str w0, [sp, #16]
    bl nbtstr                       ; charges 2 per character
    cbz x9, 39f
    subs x11, x11, #28 + 36         ; a repeated key is charged as a new one
    b.lt 38f
    ldr w0, [sp, #16]
    bl nbtpay
    cbnz x9, 31b
38: mov x9, #0
39: sub w13, w13, #1
    ldp x29, x30, [sp], #32
    ret
99: mov x9, #0
    ret

; nbtstr: a string payload at x9: bounds, Java's modified UTF-8, 2 charged per UTF-16 unit.
; Clobbers x1-x5.
nbtstr:
    sub x2, x10, x9
    cmp x2, #2
    b.lo 9f
    ldrh w1, [x9], #2
    rev16 w1, w1
    sub x2, x2, #2
    cmp x2, x1
    b.lo 9f
    add x3, x9, x1
    mov x5, #0
1:  cmp x9, x3
    b.hs 3f
    add x5, x5, #2
    ldrb w4, [x9], #1
    tbz w4, #7, 1b
    and w2, w4, #0xe0
    cmp w2, #0xc0
    b.eq 2f
    and w2, w4, #0xf0
    cmp w2, #0xe0
    b.ne 9f
    cmp x9, x3
    b.hs 9f
    ldrb w4, [x9], #1
    and w4, w4, #0xc0
    cmp w4, #0x80
    b.ne 9f
2:  cmp x9, x3
    b.hs 9f
    ldrb w4, [x9], #1
    and w4, w4, #0xc0
    cmp w4, #0x80
    b.eq 1b
9:  mov x9, #0
    ret
3:  subs x11, x11, x5
    b.lt 9b
    ret

; _nb_nbt(RB*, NV *out or NULL) -> the tag's type, 0 for "no tag" and on an error. Limits of
; FriendlyByteBuf.readNbt: 2 MiB accounted, depth 512. The NV works with every _nbtr_* call.
; _nb_nbt_trusted: the same without the size limit, for text the reference reads as trusted.
FN _nb_nbt_trusted
    mov x2, #0x4000000000000000
    mov x3, x2
    b nbtroot
FN _nb_nbt
    mov x2, #NBT_QUOTA
    mov x3, #NBT_NODES
nbtroot:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov w21, #0
    cbz x20, 1f
    stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
    stp xzr, xzr, [x20, #32]
1:  ldp x9, x10, [x19]
    cmp x9, x10
    b.hs 7f
    ldrb w0, [x9], #1
    mov w21, w0
    mov x11, x2
    mov x12, x3
    mov w13, #0
    bl nbtpay
    cbz x9, 8f
    ldr x1, [x19]                   ; the type byte
    str x9, [x19]
    cbz x20, 9f
    add x1, x1, #1
    str w21, [x20, #NV_TYPE]
    cmp w21, #7
    b.lo 5f
    cmp w21, #10
    b.eq 5f
    cmp w21, #8
    b.eq 3f
    cmp w21, #9
    b.ne 2f
    ldrb w2, [x1], #1
    str w2, [x20, #NV_ELEM]
2:  ldr w2, [x1], #4
    rev w2, w2
    b 4f
3:  ldrh w2, [x1], #2
    rev16 w2, w2
4:  str w2, [x20, #NV_COUNT]
5:  stp x1, x9, [x20]
    b 9f
7:  mov x0, x19
    CSTR x1, "the packet ends early"
    bl _nb_fail
    mov w21, #0
    b 9f
8:  mov x0, x19
    CSTR x1, "bad NBT"
    bl _nb_fail
    mov w21, #0
9:  mov w0, w21
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- writer

; _nw_init(WB*), _nw_reset(WB*) keeps the memory, _nw_free(WB*)
FN _nw_init
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    ret
FN _nw_reset
    str xzr, [x0, #WB_LEN]
    ret
FN _nw_free
    stp x29, x30, [sp, #-16]!
    ldr x1, [x0]
    stp xzr, xzr, [x0]
    str xzr, [x0, #WB_CAP]
    mov x0, x1
    bl _free
    ldp x29, x30, [sp], #16
    ret

; _nw_room(WB*, x1 n) -> x0 where the next n bytes go, now counted in WB_LEN
FN _nw_room
    ldp x9, x10, [x0]
    ldr x11, [x0, #WB_CAP]
    add x12, x10, x1
    cmp x12, x11
    b.hi 1f
    str x12, [x0, #WB_LEN]
    add x0, x9, x10
    ret
1:  stp x29, x30, [sp, #-48]!
    stp x0, x1, [sp, #16]
    lsl x11, x11, #1
    cmp x11, x12
    csel x11, x11, x12, hi
    mov x13, #256
    cmp x11, x13
    csel x11, x11, x13, hi
    str x11, [sp, #32]
    mov x0, x9
    mov x1, x11
    bl _realloc
    cbz x0, 2f
    mov x9, x0
    ldp x0, x1, [sp, #16]
    ldr x11, [sp, #32]
    str x9, [x0]
    str x11, [x0, #WB_CAP]
    ldp x29, x30, [sp], #48
    b _nw_room
2:  CSTR x0, "out of memory"
    b _rt_panic

; Writes the value in the given register after making room. The value waits on the stack.
.macro PUTFN name, n, rev, st, v
FN \name
    stp x29, x30, [sp, #-32]!
    str x1, [sp, #16]
    mov x1, #\n
    bl _nw_room
    ldr x1, [sp, #16]
.ifnc \rev, none
    \rev \v, \v
.endif
    \st \v, [x0]
    ldp x29, x30, [sp], #32
    ret
.endm
PUTFN _nw_u8, 1, none, strb, w1
PUTFN _nw_u16, 2, rev16, strh, w1
PUTFN _nw_i32, 4, rev, str, w1
PUTFN _nw_i64, 8, rev, str, x1
FN _nw_bool
    cmp w1, #0
    cset w1, ne
    b _nw_u8
FN _nw_f32
    fmov w1, s0
    b _nw_i32
FN _nw_f64
    fmov x1, d0
    b _nw_i64
; _nw_angle(WB*, s0 degrees): floor(deg * 256 / 360) as a byte
FN _nw_angle
    MOV32 w9, 0x43800000
    fmov s1, w9
    fmul s0, s0, s1
    MOV32 w9, 0x43b40000
    fmov s1, w9
    fdiv s0, s0, s1
    fcvtms w1, s0
    b _nw_u8
; _nw_uuid(WB*, const u64 id[2])
FN _nw_uuid
    stp x29, x30, [sp, #-32]!
    ldp x9, x10, [x1]
    rev x9, x9
    rev x10, x10
    stp x9, x10, [sp, #16]
    mov x1, #16
    bl _nw_room
    ldp x9, x10, [sp, #16]
    stp x9, x10, [x0]
    ldp x29, x30, [sp], #32
    ret
; _nw_varint(WB*, w1), _nw_varlong(WB*, x1)
FN _nw_varint
    mov w1, w1
FN _nw_varlong
    mov w9, #1
    lsr x10, x1, #7
1:  cbz x10, 2f
    add w9, w9, #1
    lsr x10, x10, #7
    b 1b
2:  stp x29, x30, [sp, #-32]!
    str x1, [sp, #16]
    mov x1, x9
    bl _nw_room
    ldr x1, [sp, #16]
3:  and w9, w1, #0x7f
    lsr x1, x1, #7
    cbz x1, 4f
    orr w9, w9, #0x80
    strb w9, [x0], #1
    b 3b
4:  strb w9, [x0]
    ldp x29, x30, [sp], #32
    ret
; _nw_bytes(WB*, const void*, x2 len)
FN _nw_bytes
    stp x29, x30, [sp, #-32]!
    stp x1, x2, [sp, #16]
    mov x1, x2
    bl _nw_room
    ldp x1, x2, [sp, #16]
    bl _memcpy
    ldp x29, x30, [sp], #32
    ret
; _nw_byte_array(WB*, const u8*, x2 len): VarInt length first. Also a string whose length is known.
FN _nw_byte_array
    stp x29, x30, [sp, #-48]!
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    mov w1, w2
    bl _nw_varint
    ldp x0, x1, [sp, #16]
    ldr x2, [sp, #32]
    bl _nw_bytes
    ldp x29, x30, [sp], #48
    ret
; _nw_str(WB*, cstr)
FN _nw_str
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    mov x0, x1
    bl _strlen
    mov x2, x0
    ldp x0, x1, [sp, #16]
    bl _nw_byte_array
    ldp x29, x30, [sp], #32
    ret
; _nw_optvarint(WB*, w1 value, w2 present)
FN _nw_optvarint
    cmp w2, #0
    csinc w1, wzr, w1, eq
    b _nw_varint
; _nw_pos(WB*, const i32 p[3]), _nw_sectionpos, _nw_chunkpos(WB*, const i32 p[2])
FN _nw_pos
    ldp w9, w10, [x1]
    ldr w11, [x1, #8]
    and x1, x10, #0xfff
    bfi x1, x11, #12, #26
    bfi x1, x9, #38, #26
    b _nw_i64
FN _nw_sectionpos
    ldp w9, w10, [x1]
    ldr w11, [x1, #8]
    and x1, x10, #0xfffff
    bfi x1, x11, #20, #22
    bfi x1, x9, #42, #22
    b _nw_i64
FN _nw_chunkpos
    ldr x1, [x1]
    b _nw_i64
; _nw_bitset(WB*, const u8 *set, x2 bytes): without trailing zero bytes
FN _nw_bitset
1:  cbz x2, _nw_byte_array
    add x9, x1, x2
    ldurb w9, [x9, #-1]
    cbnz w9, _nw_byte_array
    sub x2, x2, #1
    b 1b
; _nw_lpvec3(WB*, const double v[3])
FN _nw_lpvec3
    stp x29, x30, [sp, #-48]!
    str x0, [sp, #16]
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    MOV64 x9, 0x420ffffffff80000    ; 1.7179869183e10
    fmov d3, x9
    fneg d4, d3
    .irp r, d0, d1, d2
    fcmp \r, \r
    b.vc 5f
    fmov \r, xzr
5:  fmin \r, \r, d3
    fmax \r, \r, d4
    .endr
    fabs d5, d0
    fabs d6, d1
    fabs d7, d2
    fmax d5, d5, d6
    fmax d5, d5, d7                 ; the longest component
    MOV64 x9, 0x3f00004001000400    ; 3.051944088384301e-5
    fmov d6, x9
    fcmp d5, d6
    b.mi 8f
    frintp d5, d5
    fcvtzu x10, d5                  ; scale
    and x11, x10, #3
    cmp x11, x10
    cset w12, ne                    ; it does not fit two bits
    orr x13, x11, x12, lsl #2
    fmov d6, #0.5
    MOV32 w9, 32766
    ucvtf d7, w9
    mov w14, #3
    .irp r, d0, d1, d2
    fdiv \r, \r, d5
    fmul \r, \r, d6
    fadd \r, \r, d6
    fmul \r, \r, d7
    fcvtau x9, \r
    lsl x9, x9, x14
    orr x13, x13, x9
    add w14, w14, #15
    .endr
    lsr x10, x10, #2
    stp x12, x10, [sp, #24]
    str x13, [sp, #40]
    mov x1, #6
    bl _nw_room
    ldr x13, [sp, #40]
    strh w13, [x0]
    lsr x13, x13, #16
    rev w13, w13
    str w13, [x0, #2]
    ldr x12, [sp, #24]
    cbz x12, 9f
    ldr x0, [sp, #16]
    ldr x1, [sp, #32]
    bl _nw_varint
    b 9f
8:  ldr x0, [sp, #16]
    mov w1, #0
    bl _nw_u8
9:  ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- item stacks

; What each component's value looks like, by data_component_type id (item/skip.rs, item.rs read_value).
;   v VarInt  b byte  f 4 bytes  l 8 bytes  u 16 bytes  n NBT  s string or identifier
;   *X list  L<k>X list of at most 100, 256, 1024 (k = 0, 1, 2)  S<k> string of at most 32, 1024, 64
;   ?X flag then X  @X holder: 0 then X, or an id  !X flag, then X or a string  (..) group
;   & holder set  $ sound  T item template  E mob effect  C consume effect  P block predicate
;   K exact component matcher  M property matcher  F firework explosion  A modifier display  R profile head
.macro CP text
    .section __TEXT,__cstring,cstring_literals
Lcp\@: .asciz "\text"
    .section __DATA,__const
    .quad Lcp\@
.endm
.section __DATA,__const
.p2align 3
comp_prog:
    CP "n"                          ; 0 custom_data
    CP "v"
    CP "v"
    CP "v"                          ; 3 damage
    CP ""
    CP "bbf"
    CP "n"
    CP "f"
    CP "v"
    CP "n"
    CP "s"                          ; 10 item_model
    CP "L1n"
    CP "v"
    CP "*(vv)"
    CP "*P"
    CP "*P"
    CP "*(vslvvA)"
    CP "*f*b*s*f"
    CP "bb*v"
    CP "v"
    CP ""                           ; 20 creative_slot_lock
    CP "b"
    CP "n"
    CP "vfb"
    CP "fv?$b*C"
    CP "T"
    CP "f?s"
    CP "&"
    CP "*(&?f?b)fvb"
    CP "vf"
    CP "ffffff"                     ; 30 attack_range
    CP "v"
    CP "v?$?s?s?&bbbbb?$"
    CP "&"
    CP ""
    CP "s"
    CP "*C"
    CP "ff*(f?&ff)fff?&?$?$"
    CP "bb?$?$"
    CP "vv?(vff)?(vff)?(vff)ff?$?$"
    CP "vv"                         ; 40 attack_animation
    CP "vv"
    CP "v"
    CP "v"
    CP "v"
    CP "n"
    CP "*(vv)"
    CP "v"
    CP "f"
    CP "v"
    CP "n"                          ; 50 map_decorations
    CP "v"
    CP "L2T"
    CP "L2T"
    CP "?v?f*E?s"
    CP "f"
    CP "*(vv)"
    CP "L0(S1?S1)"
    CP "S0?S0sv*(n?n)b"
    CP "@(sn)@(snb)"
    CP "n"                          ; 60 debug_stick_state
    CP "vn"
    CP "n"
    CP "vn"
    CP "@($ffvn)"
    CP "@(sn)"
    CP "v"
    CP "@($nfv)"
    CP "&"
    CP "n"
    CP "?(sl)b"                     ; 70 lodestone_tracker
    CP "F"
    CP "vL1F"
    CP "RL2(ss?s)?s?s?s?b"
    CP "s"
    CP "*(@(ss)v)"
    CP "v"
    CP "?T?T?T?T"
    CP "*?T"
    CP "*(ss)"
    CP "*(vnvv)"                    ; 80 bees
    CP "T"
    CP "n"
    CP "n"
    CP "$"
    CP "!f"
    CP "!f!f"
    CP "!f!f"
    CP "&f"
    .rept 21                        ; 89-109: variants and colours
    CP "v"
    .endr
    CP "@(vvs?n?n)"                 ; 110 painting_variant
    .rept 8                         ; 111-118
    CP "v"
    .endr
    CP "nnnn?(nnnn)vb"
    CP "nnnn?(nnnn)vb"              ; 120 sign_text_back
    CP ""
    CP "v"
.if (. - comp_prog) != NCOMP * 8
    .error "component table has the wrong length"
.endif
.section __TEXT,__const
.p2align 2
list_caps: .long 100, 256, 1024
str_caps:  .long 32, 1024, 64
.text
.p2align 2

; elem: runs one element of a program. x19 RB, x0 program -> x0 past the element. w21 = nesting level.
; Uses the sticky error: on one, loops end at once and the position is the end.
elem:
    stp x29, x30, [sp, #-48]!
    stp x20, x22, [sp, #16]
    mov x20, x0
    ldrb w9, [x20], #1
    cmp w9, #'a'
    b.lo 40f
.macro ON ch, label
    cmp w9, #\ch
    b.eq \label
.endm
    ON 'v', 11f
    ON 's', 12f
    ON 'n', 13f
    mov x1, #1
    ON 'b', 10f
    mov x1, #4
    ON 'f', 10f
    mov x1, #8
    ON 'l', 10f
    mov x1, #16
10: mov x0, x19
    bl _nb_bytes
    b 90f
11: mov x0, x19
    bl _nb_varint
    b 90f
12: mov w1, #32767
120: mov x0, x19
    add x2, sp, #32
    bl _nb_str
    b 90f
13: mov x0, x19
    mov x1, #0
    bl _nb_nbt
    b 90f
40: ON '*', 41f
    ON '?', 43f
    ON '(', 44f
    ON '@', 46f
    ON '$', 47f
    ON '&', 48f
    ON 'L', 50f
    ON 'S', 51f
    ON 'T', 52f
    ON 'E', 53f
    ON 'C', 54f
    ON 'K', 57f
    ON '!', 58f
    ON 'A', 59f
    ON 'P', 60f
    ON 'M', 61f
    ON 'F', 62f
    ON 'R', 63f
    b 90f

41: mov x0, x19                     ; list
    bl _nb_list
42: mov w22, w0
421: cbz w22, 45f
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 45f
    mov x0, x20
    bl elem
    sub w22, w22, #1
    b 421b
43: mov x0, x19                     ; optional
    bl _nb_bool
    cbz w0, 45f
431: mov x0, x20
    bl elem
    mov x20, x0
    b 90f
44: mov x0, x20                     ; group
441: ldrb w9, [x0]
    cmp w9, #')'
    b.eq 442f
    bl elem
    b 441b
442: add x20, x0, #1
    b 90f
45: mov x0, x20                     ; step over an element without running it
    bl elemskip
    mov x20, x0
    b 90f
46: mov x0, x19                     ; holder
    bl _nb_varint
    cbz w0, 431b
    tbz w0, #31, 45b
461: mov x0, x19
    CSTR x1, "negative holder id"
    bl _nb_fail
    b 45b
47: CSTR x0, "@(s?f)"
    bl elem
    b 90f
48: mov x0, x19                     ; holder set: 0 and a tag, or the size plus one and ids
    bl _nb_varint
    cbz w0, 12b
    tbnz w0, #31, 49f
    sub w22, w0, #1
    mov x0, x19
    bl _nb_left
    cmp x22, x0
    b.hi 49f
481: cbz w22, 90f
    mov x0, x19
    bl _nb_varint
    sub w22, w22, #1
    b 481b
49: mov x0, x19
    CSTR x1, "bad holder set"
    bl _nb_fail
    b 90f
50: ldrb w9, [x20], #1              ; bounded list
    sub w9, w9, #'0'
    ADR x10, list_caps
    ldr w1, [x10, w9, uxtw #2]
    mov x0, x19
    bl _nb_count
    b 42b
51: ldrb w9, [x20], #1              ; bounded string
    sub w9, w9, #'0'
    ADR x10, str_caps
    ldr w1, [x10, w9, uxtw #2]
    b 120b
52: mov x0, x19                     ; template: item, count, patch
    bl _nb_varint
    mov x0, x19
    bl _nb_varint
    bl patchskip
    b 90f
53: mov x0, x19                     ; mob effect: id, then details that may hold hidden details
    bl _nb_varint
    mov w22, w21
531: add w21, w21, #1
    cmp w21, #ITEM_DEPTH
    b.hi 532f
    CSTR x0, "(vvbbb)"
    bl elem
    mov x0, x19
    bl _nb_bool
    cbnz w0, 531b
    mov w21, w22
    b 90f
532: mov w21, w22
    bl toodeep
    b 90f
54: mov x0, x19                     ; consume effect, by type
    bl _nb_varint
    cmp w0, #4
    b.hi 56f
    CSTR x9, "(*Ef)"
    cbz w0, 55f
    CSTR x9, "&"
    cmp w0, #2
    b.lo 55f
    b.eq 90f
    CSTR x9, "(fb)"
    cmp w0, #3
    b.eq 55f
    CSTR x9, "$"
55: mov x0, x9
    bl elem
    b 90f
56: mov x0, x19
    CSTR x1, "unknown consume effect type"
    bl _nb_fail
    b 90f
57: mov x0, x19                     ; exact matcher: a component type and its value
    bl _nb_varint
    bl compskip
    b 90f
58: mov x0, x19                     ; resolvable: a constant, or the key of a provider
    bl _nb_bool
    cbnz w0, 431b
    mov x0, x20
    bl elemskip
    mov x20, x0
    b 12b
59: mov x0, x19                     ; attribute modifier display
    bl _nb_varint
    cmp w0, #2
    b.lo 90f
    b.eq 13b
    mov x0, x19
    CSTR x1, "unknown attribute modifier display"
    bl _nb_fail
    b 90f
60: CSTR x0, "(?&?*(sM)?n*K*(bvn))"
    bl elem
    b 90f
61: mov x0, x19                     ; a value, or an optional range
    bl _nb_bool
    cbnz w0, 12b
    CSTR x0, "(?s?s)"
    bl elem
    b 90f
62: CSTR x0, "(vL2fL2fbb)"
    bl elem
    b 90f
63: mov x0, x19                     ; profile: partial or resolved
    bl _nb_u8
    CSTR x9, "(?S2?u)"
    CSTR x10, "(uS2)"
    cmp w0, #0
    csel x0, x9, x10, eq
    bl elem
90: mov x0, x20
    ldp x20, x22, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; elemskip(x0 program) -> x0 past one element
elemskip:
    ldrb w9, [x0], #1
    ON '*', elemskip
    ON '?', elemskip
    ON '@', elemskip
    ON '!', elemskip
    ON 'L', 2f
    ON 'S', 3f
    ON '(', 4f
    ret
2:  add x0, x0, #1
    b elemskip
3:  add x0, x0, #1
    ret
4:  mov w10, #1
5:  ldrb w9, [x0], #1
    cmp w9, #'('
    cinc w10, w10, eq
    cmp w9, #')'
    b.ne 5b
    subs w10, w10, #1
    b.ne 5b
    ret

toodeep:
    mov x0, x19
    CSTR x1, "item data nested too deeply"
    b _nb_fail

; compskip(w0 type): reads past one component value, one nesting level down. x19 RB, w21 level.
compskip:
    cmp w0, #NCOMP
    b.hs 8f
    cmp w21, #ITEM_DEPTH
    b.hs toodeep
    stp x29, x30, [sp, #-16]!
    add w21, w21, #1
    ADR x9, comp_prog
    ldr x0, [x9, w0, uxtw #3]
1:  ldrb w9, [x0]
    cbz w9, 2f
    bl elem
    b 1b
2:  sub w21, w21, #1
    ldp x29, x30, [sp], #16
    ret
8:  mov x0, x19
    CSTR x1, "unsupported item component"
    b _nb_fail

; patchskip: reads past a component patch in the plain form
patchskip:
    stp x29, x30, [sp, #-32]!
    stp x22, x23, [sp, #16]
    mov x0, x19
    mov w1, #65536
    bl _nb_count
    mov w22, w0
    mov x0, x19
    mov w1, #65536
    bl _nb_count
    mov w23, w0
1:  ldr x9, [x19, #RB_ERR]
    cbnz x9, 9f
    cbz w22, 2f
    mov x0, x19
    bl _nb_varint
    bl compskip
    sub w22, w22, #1
    b 1b
2:  cbz w23, 9f
    mov x0, x19
    bl _nb_varint
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 9f
    sub w23, w23, #1
    b 2b
9:  ldp x22, x23, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _nb_slot(RB*, SK *out) -> 1 with a stack, 0 when empty or on an error: ItemStack.OPTIONAL_STREAM_CODEC.
; _nb_slot_delim: the creative form, each value behind its length. _nb_template: ItemStackTemplate.
; out is overwritten without releasing what it held. Damage goes to SK_DAMAGE. Every other component
; keeps its bytes in the CM blob, sorted by type, so equal stacks have equal blobs. Of two components
; with the same type the first counts.
.set SL_TAB, 0                      ; {pointer, length} by type; pointer 0 = absent
.set SL_REM, NCOMP*16               ; removed types, 128 bits
.set SL_WB, SL_REM + 16
.set SL_RB, SL_WB + WB_SIZE         ; reader of one delimited value
.set SL_SIZE, (SL_RB + RB_SIZE + 15) & ~15
FN _nb_template
    mov w2, #2
    b slot
FN _nb_slot_delim
    mov w2, #1
    b slot
FN _nb_slot
    mov w2, #0
slot:
    ENTER SL_SIZE
    mov x19, x0
    mov x20, x1
    mov w28, w2
    mov w21, #0                     ; nesting level for compskip
    stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
    cmp w28, #2
    b.eq 1f
    bl _nb_varint
    cmp w0, #0
    b.le 90f
    mov w23, w0
    mov x0, x19
    bl _nb_varint
    mov w22, w0
    b 2f
1:  bl _nb_varint
    mov w22, w0
    mov x0, x19
    bl _nb_varint
    mov w23, w0
2:  mov x0, x19
    mov w1, #65536
    bl _nb_count
    mov w24, w0
    mov x0, x19
    mov w1, #65536
    bl _nb_count
    mov w25, w0
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 90f
    mov w26, #0                     ; damage
    mov w27, #0                     ; components for the blob
    orr w9, w24, w25
    cbz w9, 6f
    mov x0, sp
    mov x1, #SL_SIZE
    bl _bzero
    ; added components
3:  cbz w24, 5f
    sub w24, w24, #1
    mov x0, x19
    bl _nb_varint
    cmp w0, #NCOMP
    b.hs 70f
    str w0, [x20, #SK_FLAGS]        ; scratch: the type
    cbz w28, 31f
    cmp w28, #1
    b.ne 31f
    ; delimited: the value has its own reader; bytes it leaves are ignored but kept out of the blob
    mov x0, x19
    bl _nb_list
    mov w1, w0
    str w0, [x20, #SK_AUX]
    mov x0, x19
    bl _nb_bytes
    cbz x0, 90f
    mov x1, x0
    ldr w2, [x20, #SK_AUX]
    mov x3, #SL_RB
    add x0, sp, x3
    bl _nb_init
    str x19, [x20, #SK_COMP]        ; scratch: the outer reader
    mov x3, #SL_RB
    add x19, sp, x3
31: ldr x9, [x19]
    str x9, [x20, #SK_AUX]
    ldr w0, [x20, #SK_FLAGS]
    bl compskip
    ldp x10, x11, [x19, #RB_PTR]
    ldr x12, [x19, #RB_ERR]
    cmp w28, #1
    b.ne 32f
    ldr x19, [x20, #SK_COMP]
    str xzr, [x20, #SK_COMP]
    cbz x12, 32f
    mov x0, x19
    mov x1, x12
    bl _nb_fail
    b 90f
32: cbnz x12, 90f
    ldr x9, [x20, #SK_AUX]
    ldr w0, [x20, #SK_FLAGS]
    mov x13, sp
    add x13, x13, w0, uxtw #4
    ldr x14, [x13]
    cbnz x14, 3b
    sub x10, x10, x9
    stp x9, x10, [x13]
    cmp w0, #COMP_DAMAGE
    b.eq 33f
    add w27, w27, #1
    b 3b
33: mov x3, #SL_WB                  ; the damage value, through a reader over its bytes
    add x0, sp, x3
    mov x1, x9
    mov x2, x10
    bl _nb_init
    mov x3, #SL_WB
    add x0, sp, x3
    bl _nb_varint
    mov w26, w0
    b 3b
5:  ; removed types, a set
    mov w24, #0
51: cbz w25, 6f
    sub w25, w25, #1
    mov x0, x19
    bl _nb_varint
    cmp w0, #NCOMP
    b.hs 70f
    ldr x9, [x19, #RB_ERR]
    cbnz x9, 90f
    mov x9, #SL_REM
    add x9, sp, x9
    lsr w10, w0, #6
    ldr x11, [x9, x10, lsl #3]
    mov x12, #1
    lsl x12, x12, x0
    tst x11, x12
    cinc w24, w24, eq
    orr x11, x11, x12
    str x11, [x9, x10, lsl #3]
    b 51b
6:  cbnz w22, 65f                   ; any count of item 0, air, is an empty stack
    cmp w28, #2
    b.ne 90f
65: add w9, w27, w24
    cbz w9, 80f
    ; the blob: a compound with one byte array "net" holding the kept wire patch
    mov x9, #SL_WB
    add x25, sp, x9
    mov x0, x25
    bl _nw_init
    mov x0, x25
    mov x1, #13
    bl _nw_room
    ADR x9, blob_head
    ldr x10, [x9]
    str x10, [x0]
    ldr x10, [x9, #5]
    str x10, [x0, #5]
    mov x0, x25
    mov w1, w27
    bl _nw_varint
    mov x0, x25
    mov w1, w24
    bl _nw_varint
    mov w24, #0
61: cmp w24, #COMP_DAMAGE
    b.eq 62f
    mov x9, sp
    add x9, x9, w24, uxtw #4
    ldr x9, [x9]
    cbz x9, 62f
    mov x0, x25
    mov w1, w24
    bl _nw_varint
    mov x9, sp
    add x9, x9, w24, uxtw #4
    ldp x1, x2, [x9]
    mov x0, x25
    bl _nw_byte_array
62: add w24, w24, #1
    cmp w24, #NCOMP
    b.lo 61b
    mov w24, #0
63: mov x9, #SL_REM
    add x9, sp, x9
    lsr w10, w24, #6
    ldr x11, [x9, x10, lsl #3]
    lsr x11, x11, x24
    tbz x11, #0, 64f
    mov x0, x25
    mov w1, w24
    bl _nw_varint
64: add w24, w24, #1
    cmp w24, #NCOMP
    b.lo 63b
    mov x0, x25
    mov w1, #0                      ; end of the compound
    bl _nw_u8
    ldp x9, x10, [x25]
    sub x11, x10, #14
    rev w11, w11
    str w11, [x9, #9]
    ; CM
    add x0, x10, #CM_BYTES
    bl _rt_alloc
    mov x24, x0
    mov w9, #1
    ldr x10, [x25, #WB_LEN]
    stp w9, w10, [x24]
    add x0, x24, #CM_BYTES
    ldr x1, [x25]
    mov x2, x10
    bl _memcpy
    add x0, x24, #CM_BYTES
    ldr w1, [x24, #CM_LEN]
    bl _rt_hash64
    str x0, [x24, #CM_HASH]
    mov x0, x25
    bl _nw_free
    b 81f
70: mov x0, x19
    CSTR x1, "unsupported item component"
    bl _nb_fail
    b 90f
80: mov x24, #0
81: stp w22, w23, [x20]
    stp w26, wzr, [x20, #SK_DAMAGE]
    stp x24, xzr, [x20, #SK_COMP]
    mov w0, #1
    b 99f
90: stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
    mov w0, #0
99: LEAVE
.section __TEXT,__const
.p2align 3
blob_head: .byte 10, 0, 0, 7, 0, 3
    .ascii "net"
    .long 0
.text
.p2align 2

; blobpatch(x0 SK*) -> x0 kept wire patch, x1 its length; both 0 without one. Clobbers x9-x12.
blobpatch:
    ldr x9, [x0, #SK_COMP]
    mov x0, #0
    mov x1, #0
    cbz x9, 9f
    ldr w10, [x9, #CM_LEN]
    subs w10, w10, #14
    b.lo 9f
    add x9, x9, #CM_BYTES
    ldr x11, [x9]                   ; only a blob made here has this head
    ADR x12, blob_head
    ldr x12, [x12]
    cmp x11, x12
    b.ne 9f
    ldr w11, [x9, #9]
    rev w11, w11
    cmp w11, w10                    ; behind it the saved names itemwire.s adds
    b.hi 9f
    add x0, x9, #13
    mov x1, x11
9:  ret

; _nb_comp_find(const SK*, w1 type, RB *out) -> 1 and a reader over that component's value, -1 when the
; stack removes it, 0 when it says nothing about it. Damage is in SK_DAMAGE, not here.
FN _nb_comp_find
    ENTER RB_SIZE
    mov w20, w1
    mov x21, x2
    bl blobpatch
    cbz x0, 8f
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nb_init
    mov x0, sp
    bl _nb_varint
    mov w22, w0
    mov x0, sp
    bl _nb_varint
    mov w23, w0
1:  cbz w22, 3f
    sub w22, w22, #1
    mov x0, sp
    bl _nb_varint
    mov w24, w0
    mov x0, sp
    bl _nb_list
    mov w25, w0
    mov x0, sp
    mov x1, x25
    bl _nb_bytes
    cbz x0, 8f
    cmp w24, w20
    b.ne 1b
    mov x1, x0
    mov x2, x25
    mov x0, x21
    bl _nb_init
    mov w0, #1
    b 9f
3:  cbz w23, 8f
    sub w23, w23, #1
    mov x0, sp
    bl _nb_varint
    cmp w0, w20
    b.ne 3b
    ldr x9, [sp, #RB_ERR]
    cbnz x9, 8f
    mov w0, #-1
    b 9f
8:  mov w0, #0
9:  LEAVE

; _nw_slot(WB*, const SK*), _nw_slot_delim (creative), _nw_template: the writing side of the three.
; _nw_hashed(WB*, const SK*): HashedStack for container clicks. Components whose hash is not built here
; are left out, as item/hash.rs does with those it cannot hash; the server then sends the slot again.
FN _nw_template
    mov w2, #2
    b wslot
FN _nw_slot_delim
    mov w2, #1
    b wslot
FN _nw_hashed
    mov w2, #3
    b wslot
FN _nw_slot
    mov w2, #0
wslot:
    ENTER RB_SIZE + 16
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldp w22, w23, [x20]
    cmp w21, #2
    b.eq 11f
    cmp w23, #0
    ccmp w22, #0, #4, gt
    b.ne 1f
    mov w1, #0                      ; empty: count 0, or the flag of a hashed stack
    bl _nw_u8
    b 99f
1:  cmp w21, #3
    b.eq 10f
    mov w1, w23
    bl _nw_varint
    mov x0, x19
    mov w1, w22
    bl _nw_varint
    b 2f
10: mov w1, #1
    bl _nw_u8
11: mov x0, x19
    mov w1, w22
    bl _nw_varint
    mov x0, x19
    mov w1, w23
    bl _nw_varint
2:  mov x0, x20
    bl blobpatch
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nb_init
    mov w24, #0                     ; components in the blob
    mov w25, #0                     ; removed ones
    ldp x9, x10, [sp]
    cmp x9, x10
    b.eq 3f
    mov x0, sp
    bl _nb_varint
    mov w24, w0
    mov x0, sp
    bl _nb_varint
    mov w25, w0
3:  ldr w26, [x20, #SK_DAMAGE]
    cmp w21, #3
    b.eq 60f
    cmp w26, #0
    cinc w1, w24, ne
    mov x0, x19
    bl _nw_varint
    mov x0, x19
    mov w1, w25
    bl _nw_varint
4:  cbz w24, 5f
    sub w24, w24, #1
    mov x0, sp
    bl _nb_varint
    mov w27, w0
    cbz w26, 41f
    cmp w27, #COMP_DAMAGE
    b.lo 41f
    bl wdamage
41: mov x0, x19
    mov w1, w27
    bl _nw_varint
    mov x0, sp
    bl _nb_list
    mov w27, w0
    mov x0, sp
    mov x1, x27
    bl _nb_bytes
    mov x1, x0
    mov x2, x27
    mov x0, x19
    cmp w21, #1
    b.eq 42f
    bl _nw_bytes
    b 4b
42: bl _nw_byte_array
    b 4b
5:  cbz w26, 51f
    bl wdamage
51: cbz w25, 99f
    sub w25, w25, #1
    mov x0, sp
    bl _nb_varint
    mov w1, w0
    mov x0, x19
    bl _nw_varint
    b 51b

    ; hashed: count first, so hash twice, once to count
60: ldp x27, x28, [sp]
    mov w22, #0                     ; how many can be hashed
    str w24, [sp, #RB_SIZE]
    cmp w26, #0
    cinc w22, w22, ne
61: cbz w24, 62f
    sub w24, w24, #1
    bl hashnext
    cmp x0, #0
    cinc w22, w22, ge
    b 61b
62: mov x0, x19
    mov w1, w22
    bl _nw_varint
    ldr w24, [sp, #RB_SIZE]
    str x27, [sp]
    cbz w26, 63f
    mov x0, x19
    mov w1, #COMP_DAMAGE
    bl _nw_varint
    mov w0, w26
    bl hashint
    mov w1, w0
    mov x0, x19
    bl _nw_i32
63: cbz w24, 64f
    sub w24, w24, #1
    bl hashnext
    tbnz x0, #63, 63b
    mov w22, w0
    mov x0, x19
    bl _nw_varint                   ; hashnext left the type in w1
    mov x0, x19
    mov w1, w22
    bl _nw_i32
    b 63b
64: mov x0, x19
    mov w1, w25
    bl _nw_varint
    b 51b
99: LEAVE

; wdamage: writes the damage component from w26 to x19, form w21, and clears w26
wdamage:
    stp x29, x30, [sp, #-16]!
    mov x0, x19
    mov w1, #COMP_DAMAGE
    bl _nw_varint
    cmp w21, #1
    b.ne 2f
    mov w1, #1                      ; bytes of the VarInt
    lsr w9, w26, #7
1:  cbz w9, 11f
    add w1, w1, #1
    lsr w9, w9, #7
    b 1b
11: mov x0, x19
    bl _nw_varint
2:  mov x0, x19
    mov w1, w26
    bl _nw_varint
    mov w26, #0
    ldp x29, x30, [sp], #16
    ret

; hashint(w0) -> w0: HashOps.createInt, CRC32C over the byte 8 and the value, little-endian (hash_ops.rs)
hashint:
    mov w9, #-1
    mov w10, #8
    crc32cb w9, w9, w10
    crc32cw w9, w9, w0
    mvn w0, w9
    ret

.section __TEXT,__const
; Components hashed here: 1 = createInt of the VarInt, 2 = empty map, 3 = createBoolean, 4 = createString
; of an identifier, 5 = createInt of the four bytes
hash_kind: .byte 0,1,1,1,2,0,0,0,0,0
    .byte 4,0,0,0,0,0,0,0,0,1       ; item_model, repair_cost
    .byte 0,3                       ; glint
    .zero 12
    .byte 2,4                       ; glider, tooltip_style
    .zero 13
    .byte 1                         ; map_id
    .zero NCOMP - 50
.text
.p2align 2
; hashnext: the next component of the blob reader in the caller's frame -> x0 its hash (zero-extended) or
; -1, w1 its type
hashnext:
    stp x29, x30, [sp, #-32]!
    stp x22, x23, [sp, #16]
    add x22, sp, #32                ; the caller's RB
    mov x0, x22
    bl _nb_varint
    mov w23, w0
    mov x0, x22
    bl _nb_list
    mov w1, w0
    str x1, [sp, #-16]!
    mov x0, x22
    bl _nb_bytes
    ldr x1, [sp], #16
    mov x2, x0
    mov x0, #-1
    cbz x2, 9f
    ADR x9, hash_kind
    cmp w23, #NCOMP
    b.hs 9f
    ldrb w9, [x9, w23, uxtw]
    cbz w9, 9f
    mov w10, #-1                    ; CRC state
    cmp w9, #2
    b.lo 1f
    b.eq 2f
    cmp w9, #4
    b.lo 3f
    ; an identifier: length in UTF-16 units, then the units. ASCII only.
    mov w11, #12
    crc32cb w10, w10, w11
    mov w12, #0                     ; skip the length prefix
40: ldrb w11, [x2], #1
    sub x1, x1, #1
    tbnz w11, #7, 40b
    crc32cw w10, w10, w1
4:  cbz x1, 8f
    ldrb w11, [x2], #1
    tbnz w11, #7, 9f
    crc32ch w10, w10, w11
    sub x1, x1, #1
    b 4b
1:  mov w11, #0                     ; a VarInt that was checked when it was read
    mov w12, #0
11: ldrb w13, [x2], #1
    and w14, w13, #0x7f
    lsl w14, w14, w12
    orr w11, w11, w14
    add w12, w12, #7
    tbnz w13, #7, 11b
    mov w0, w11
    bl hashint
    mov w0, w0
    b 9f
2:  mov w11, #2
    crc32cb w10, w10, w11
    mov w11, #3
    crc32cb w10, w10, w11
    b 8f
3:  mov w11, #13
    crc32cb w10, w10, w11
    ldrb w11, [x2]
    cmp w11, #0
    cset w11, ne
    crc32cb w10, w10, w11
8:  mvn w0, w10
9:  mov w1, w23
    ldp x22, x23, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- text components

; TX: one run of _nb_text
.set TX_OUT, 0
.set TX_CAP, 8                      ; bytes of text that fit, without the NUL
.set TX_LEN, 16
.set TX_SPANS, 24
.set TX_MAX, 32                     ; u32 spans that fit
.set TX_N, 36                       ; u32 spans used
.set TX_WORK, 40                    ; i64 work left: components visited, and their bytes / 64
.set TX_FLAGS, 48                   ; u32 1 = the source is JSON: selector and score show nothing
.set TX_FULL, 52                    ; u32 1 = no more room
.set TX_AT, 56                      ; i64 _nb_text_at: the byte of the text it asks for, else -1
.set TX_EV, 64                      ; NV[3]: hover_event, click_event and insertion of where the walk is, type 0 = none
.set TX_SIZE, 64 + 3*NV_SIZE
.set TX_BUDGET, 1 << 20
.set TX_DEPTH, 32
.set TX_ARGS, 64

; Keys of a component that matter, by index
.set K_TEXT, 0
.set K_VALUE, 1                     ; "": NbtOps' wrapper for a bare value in a mixed list
.set K_TRANSLATE, 2
.set K_WITH, 3
.set K_FALLBACK, 4
.set K_KEYBIND, 5
.set K_SELECTOR, 6
.set K_SCORE, 7
.set K_EXTRA, 8
.set K_COLOR, 9
.set K_BOLD, 10                     ; then the other flags in the order of TS_FLAGS
.set K_N, 15
.macro TKEY text
    .byte Lk1\@ - Lk0\@
Lk0\@: .ascii "\text"
Lk1\@:
.endm
.macro TCOL rgb, text
    .long \rgb
    TKEY "\text"
.endm
.section __TEXT,__const
text_keys:
    TKEY "text"
    TKEY ""
    TKEY "translate"
    TKEY "with"
    TKEY "fallback"
    TKEY "keybind"
    TKEY "selector"
    TKEY "score"
    TKEY "extra"
    TKEY "color"
    TKEY "bold"
    TKEY "italic"
    TKEY "underlined"
    TKEY "strikethrough"
    TKEY "obfuscated"
colors:                             ; ChatFormatting (horizon-client-core/src/text.rs COLORS)
    TCOL 0x000000, "black"
    TCOL 0x0000AA, "dark_blue"
    TCOL 0x00AA00, "dark_green"
    TCOL 0x00AAAA, "dark_aqua"
    TCOL 0xAA0000, "dark_red"
    TCOL 0xAA00AA, "dark_purple"
    TCOL 0xFFAA00, "gold"
    TCOL 0xAAAAAA, "gray"
    TCOL 0x555555, "dark_gray"
    TCOL 0x5555FF, "blue"
    TCOL 0x55FF55, "green"
    TCOL 0x55FFFF, "aqua"
    TCOL 0xFF5555, "red"
    TCOL 0xFF55FF, "light_purple"
    TCOL 0xFFFF55, "yellow"
    TCOL 0xFFFFFF, "white"
.text
.p2align 2

; tablekey(x0 table entry, x1 text, x2 len) -> x0 the next entry, x3 1 when the text is this entry's
tablekey:
    ldrb w4, [x0], #1
    cmp x4, x2
    cset w3, eq
    mov x5, #0
1:  cmp x5, x4
    b.hs 2f
    ldrb w6, [x0, x5]
    cbz w3, 3f
    ldrb w7, [x1, x5]
    cmp w6, w7
    cset w3, eq
3:  add x5, x5, #1
    b 1b
2:  add x0, x0, x4
    ret

; emit(x19 TX, x0 text, x1 len, w23 color, w24 flags): appends text in that style. The text is UTF-8 or
; Java's modified UTF-8, whose surrogate pairs are joined.
emit:
    stp x29, x30, [sp, #-48]!
    stp x25, x26, [sp, #16]
    stp x27, x28, [sp, #32]
    ldr w9, [x19, #TX_FULL]
    cbnz w9, 9f
    mov x9, x0
    add x10, x0, x1
    ldr x25, [x19, #TX_LEN]
    mov x26, x25
    ldr x27, [x19, #TX_OUT]
    ldr x28, [x19, #TX_CAP]
1:  cmp x9, x10
    b.hs 6f
    ; a high surrogate followed by a low one, three bytes each
    ldrb w11, [x9]
    cmp w11, #0xed
    b.ne 3f
    sub x12, x10, x9
    cmp x12, #6
    b.lo 3f
    ldrb w12, [x9, #1]
    ldrb w13, [x9, #2]
    ldrb w14, [x9, #3]
    ldrb w15, [x9, #4]
    ldrb w16, [x9, #5]
    and w17, w12, #0xf0
    cmp w17, #0xa0
    b.ne 3f
    cmp w14, #0xed
    b.ne 3f
    and w17, w15, #0xf0
    cmp w17, #0xb0
    b.ne 3f
    and w12, w12, #15
    and w13, w13, #0x3f
    and w15, w15, #15
    and w16, w16, #0x3f
    orr w12, w13, w12, lsl #6
    orr w15, w16, w15, lsl #6
    add w12, w12, #0x40
    orr w11, w15, w12, lsl #10
    add x9, x9, #6
    b 4f
3:  bl u8step
    cbz w11, 1b
4:  mov w13, #1
    cmp w11, #0x80
    cinc w13, w13, hs
    cmp w11, #0x800
    cinc w13, w13, hs
    cmp w11, #0x10000
    cinc w13, w13, hs
    add x14, x25, x13
    cmp x14, x28
    b.hi 5f
    add x0, x27, x25
    mov x25, x14
    bl u8put
    b 1b
5:  mov w9, #1
    str w9, [x19, #TX_FULL]
6:  str x25, [x19, #TX_LEN]
    ldr x9, [x19, #TX_AT]
    cmp x9, x25
    b.hs 65f                        ; -1 always goes there
    mov w9, #1                      ; found: TX_EV stays as it is
    str w9, [x19, #TX_FULL]
    b 9f
65: subs x10, x25, x26              ; bytes added
    b.eq 9f
    ldr x11, [x19, #TX_SPANS]
    cbz x11, 9f
    ldp w12, w13, [x19, #TX_MAX]
    cbz w12, 9f
    cbz w13, 7f
    sub w14, w13, #1
    add x14, x11, w14, uxtw #4      ; the last span: same style, or the table is full
    ldp w15, w16, [x14, #TS_COLOR]
    cmp w15, w23
    ccmp w16, w24, #0, eq
    b.eq 61f
    cmp w13, w12
    b.lo 7f
61: ldr w15, [x14, #TS_LEN]
    add w15, w15, w10
    str w15, [x14, #TS_LEN]
    b 9f
7:  add x14, x11, w13, uxtw #4
    stp w26, w10, [x14]
    stp w23, w24, [x14, #TS_COLOR]
    add w13, w13, #1
    str w13, [x19, #TX_N]
9:  ldp x25, x26, [sp, #16]
    ldp x27, x28, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; textcolor(x0 text, x1 len) -> w0 RGB or -1: a name, or '#' and hex digits with an optional sign
textcolor:
    stp x29, x30, [sp, #-16]!
    mov x2, x1
    mov x1, x0
    cbz x2, 8f
    ldrb w9, [x1]
    cmp w9, #'#'
    b.eq 2f
    ADR x0, colors
    mov w9, #16
1:  ldr w8, [x0], #4
    bl tablekey
    cbnz w3, 7f
    subs w9, w9, #1
    b.ne 1b
    b 8f
2:  add x1, x1, #1
    sub x2, x2, #1
    cbz x2, 8f
    mov w8, #0
    mov w10, #0                     ; negative
    ldrb w9, [x1]
    cmp w9, #'-'
    cset w10, eq
    cmp w9, #'+'
    ccmp w9, #0, #0, ne
    cmp w9, #'+'
    b.eq 3f
    cbz w10, 4f
3:  add x1, x1, #1
    subs x2, x2, #1
    b.eq 8f
4:  ldrb w9, [x1], #1
    sub w11, w9, #'0'
    cmp w11, #10
    b.lo 5f
    orr w9, w9, #0x20
    sub w11, w9, #'a'
    cmp w11, #6
    b.hs 8f
    add w11, w11, #10
5:  lsr w9, w8, #20                 ; stays above FFFFFF once it got there
    cbnz w9, 8f
    orr w8, w11, w8, lsl #4
    subs x2, x2, #1
    b.ne 4b
    cbz w10, 7f
    cbnz w8, 8f
7:  mov w0, w8
    b 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #16
    ret

; keys(x0 NV compound, x1 NV[K_N]): fills in the entries named in text_keys, NV_TYPE 0 = absent
keys:
    stp x29, x30, [sp, #-128]!
    stp x25, x26, [sp, #16]
    mov x25, x0
    mov x26, x1
    mov x0, x1
    mov x1, #K_N * NV_SIZE
    bl _bzero
    add x0, sp, #32
    mov x1, x25
    bl _nbtr_iter
1:  add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_next
    cbz w0, 9f
    ldr x1, [sp, #64 + NV_KEY]
    ldr w2, [sp, #64 + NV_KEYLEN]
    ADR x0, text_keys
    mov w8, #0
2:  bl tablekey
    cbnz w3, 3f
    add w8, w8, #1
    cmp w8, #K_N
    b.lo 2b
    b 1b
3:  mov w9, #NV_SIZE
    umaddl x9, w8, w9, x26          ; the last of repeated keys wins
    ldp q0, q1, [sp, #64]
    ldr q2, [sp, #96]
    stp q0, q1, [x9]
    str q2, [x9, #32]
    b 1b
9:  ldp x25, x26, [sp, #16]
    ldp x29, x30, [sp], #128
    ret

; restyle(x0 NV[K_N]): applies a component's own color and flags to w23 and w24
restyle:
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    ldr w9, [x0, #K_COLOR*NV_SIZE + NV_TYPE]
    cmp w9, #8
    b.ne 1f
    ldr x1, [x0, #K_COLOR*NV_SIZE + NV_PTR]
    ldr w2, [x0, #K_COLOR*NV_SIZE + NV_COUNT]
    mov x0, x1
    mov x1, x2
    bl textcolor
    cmn w0, #1
    csel w23, w0, w23, ne
1:  mov w10, #0
2:  ldr x0, [sp, #16]
    mov w9, #NV_SIZE
    add w11, w10, #K_BOLD
    umaddl x0, w11, w9, x0
    ldr w9, [x0, #NV_TYPE]
    sub w9, w9, #1
    cmp w9, #3
    b.hi 3f
    str w10, [sp, #24]
    bl _nbtr_int
    ldr w10, [sp, #24]
    mov w9, #1
    lsl w9, w9, w10
    bic w24, w24, w9
    cmp x0, #0
    csel w9, w9, wzr, ne
    orr w24, w24, w9
3:  add w10, w10, #1
    cmp w10, #5
    b.lo 2b
    ldp x29, x30, [sp], #32
    ret

; walk(x19 TX, x0 NV, w1 depth, w23 color, w24 flags): text.rs append, with styles
.set WK_NI, 0
.set WK_NV, 32
.set WK_BUF, 80                     ; numbers and translation keys
.set WK_BUFLEN, 256
.set WK_KEYS, WK_BUF + WK_BUFLEN
.set WK_EV, (WK_KEYS + K_N*NV_SIZE + 15) & ~15
.set WK_SIZE, WK_EV + 3*NV_SIZE
; events(x19 TX, x0 NV): a component's own events take the place of the inherited ones, for _nb_text_at only
events:
    ldr x9, [x19, #TX_AT]
    tbnz x9, #63, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x0
    add x0, x19, #TX_EV
    CSTR x2, "hover_event"
    bl _nbtr_get
    cbnz w0, 2f
    add x0, x19, #TX_EV
    ldr x1, [sp, #16]
    CSTR x2, "hoverEvent"           ; as it was called before 1.21.5
    bl _nbtr_get
2:  add x0, x19, #TX_EV + NV_SIZE
    ldr x1, [sp, #16]
    CSTR x2, "click_event"
    bl _nbtr_get
    cbnz w0, 3f
    add x0, x19, #TX_EV + NV_SIZE
    ldr x1, [sp, #16]
    CSTR x2, "clickEvent"
    bl _nbtr_get
3:  add x0, x19, #TX_EV + 2*NV_SIZE
    ldr x1, [sp, #16]
    CSTR x2, "insertion"
    bl _nbtr_get
    ldp x29, x30, [sp], #32
1:  ret
walk:
    ldr w9, [x19, #TX_FULL]
    cbnz w9, 1f
    cmp w1, #TX_DEPTH
    b.hi 1f
    ldp x9, x10, [x0]
    sub x10, x10, x9
    ldr x11, [x19, #TX_WORK]
    sub x11, x11, x10, lsr #6
    subs x11, x11, #1
    str x11, [x19, #TX_WORK]
    b.gt 2f
1:  ret
2:  stp x29, x30, [sp, #-80]!
    stp x20, x21, [sp, #16]
    stp x22, x23, [sp, #32]
    stp x24, x25, [sp, #48]
    stp x26, x27, [sp, #64]
    sub sp, sp, #WK_SIZE
    ldr x9, [x19, #TX_AT]
    tbnz x9, #63, 21f
    add x9, x19, #TX_EV
    add x10, sp, #WK_EV
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    ldp q4, q5, [x9, #64]
    ldp q6, q7, [x9, #96]
    ldr q16, [x9, #128]
    stp q0, q1, [x10]
    stp q2, q3, [x10, #32]
    stp q4, q5, [x10, #64]
    stp q6, q7, [x10, #96]
    str q16, [x10, #128]
21: mov x20, x0
    add w21, w1, #1                 ; depth of the children
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #8
    b.eq 10f
    cmp w9, #9
    b.eq 20f
    cmp w9, #10
    b.eq 30f
    b.hi 99f
    cmp w9, #7
    b.eq 99f
    cbz w9, 99f
    ; numbers
    cmp w9, #5
    b.hs 3f
    bl _nbtr_int
    mov x1, x0
    add x0, sp, #WK_BUF
    bl _rt_itoa
    b 5f
3:  bl _nbtr_num                    ; the shortest decimal that reads back as the same value
    fmov x25, d0
    mov w26, #1
4:  ldr d0, [x20]                   ; unused, keeps d0 defined
    fmov d0, x25
    sub sp, sp, #16
    str x26, [sp]
    str d0, [sp, #8]
    add x0, sp, #16 + WK_BUF
    mov x1, #WK_BUFLEN
    CSTR x2, "%.*g"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #WK_BUF
    mov x1, #0
    bl _strtod
    fmov d1, x25
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #5
    b.ne 41f
    fcvt s0, d0
    fcvt s1, d1
    fcvt d0, s0
    fcvt d1, s1
41: fcmp d0, d1
    b.eq 5f
    add w26, w26, #1
    cmp w26, #17
    b.ls 4b
5:  add x0, sp, #WK_BUF
    bl _strlen
    mov x1, x0
    add x0, sp, #WK_BUF
    bl emit
    b 99f

10: ldr x0, [x20]
    ldr w1, [x20, #NV_COUNT]
    bl emit
    b 99f

20: ; a list: the rest are siblings of the first element and take its style
    add x0, sp, #WK_NI
    mov x1, x20
    bl _nbtr_iter
    mov w25, #0
21: add x0, sp, #WK_NI
    add x1, sp, #WK_NV
    bl _nbtr_next
    cbz w0, 99f
    add x0, sp, #WK_NV
    mov w1, w21
    bl walk
    cbnz w25, 22f
    mov w25, #1
    ldr w9, [sp, #WK_NV + NV_TYPE]
    cmp w9, #10
    b.ne 22f
    add x0, sp, #WK_NV
    add x1, sp, #WK_KEYS
    bl keys
    add x0, sp, #WK_KEYS
    bl restyle
    add x0, sp, #WK_NV
    bl events
22: ldr w9, [x19, #TX_FULL]
    cbz w9, 21b
    b 99f

30: mov x0, x20
    add x1, sp, #WK_KEYS
    bl keys
    add x0, sp, #WK_KEYS
    bl restyle
    mov x0, x20
    bl events
.macro KTYPE r, k
    ldr \r, [sp, #WK_KEYS + \k*NV_SIZE + NV_TYPE]
.endm
    KTYPE w9, K_TEXT
    cmp w9, #8
    b.ne 31f
    add x0, sp, #WK_KEYS + K_TEXT*NV_SIZE
    mov w1, w21
    bl walk
    b 80f
31: KTYPE w9, K_VALUE
    cbz w9, 32f
    add x0, sp, #WK_KEYS + K_VALUE*NV_SIZE
    mov w1, w21
    bl walk
    b 80f
32: KTYPE w9, K_TRANSLATE
    cmp w9, #8
    b.ne 60f
    ; the pattern: the language table's, else the fallback, else the key
    add x0, sp, #WK_KEYS + K_TRANSLATE*NV_SIZE
    add x1, sp, #WK_BUF
    mov x2, #WK_BUFLEN
    bl _nbtr_str
    tbnz x0, #63, 33f
    add x0, sp, #WK_BUF
    bl _lang_get
    cbz x0, 33f
    mov x25, x0
    bl _strlen
    add x26, x25, x0
    b 35f
33: add x9, sp, #WK_KEYS + K_FALLBACK*NV_SIZE
    KTYPE w10, K_FALLBACK
    cmp w10, #8
    b.eq 34f
    add x9, sp, #WK_KEYS + K_TRANSLATE*NV_SIZE
34: ldr x25, [x9]
    ldr w10, [x9, #NV_COUNT]
    add x26, x25, x10
35: mov w27, #0                     ; next %s argument
    ; TranslatableContents.decomposeTemplate: x25 position, x26 end
40: cmp x25, x26
    b.hs 80f
    ldr w9, [x19, #TX_FULL]
    cbnz w9, 80f
    mov x0, x25
41: ldrb w9, [x25]
    cmp w9, #'%'
    b.eq 42f
    add x25, x25, #1
    cmp x25, x26
    b.lo 41b
42: subs x1, x25, x0
    b.eq 43f
    bl emit
    b 40b
43: mov x22, x25                    ; the '%'
    add x25, x25, #1
    mov x10, #0                     ; digits, as a number that saturates
    mov w11, #0                     ; any digits
44: cmp x25, x26
    b.hs 49f
    ldrb w9, [x25]
    sub w12, w9, #'0'
    cmp w12, #10
    b.hs 45f
    mov w11, #1
    add x10, x10, x10, lsl #2
    add x10, x12, x10, lsl #1
    lsr x13, x10, #32
    cmp x13, #0
    csinv x10, x10, xzr, eq
    ubfx x10, x10, #0, #40
    add x25, x25, #1
    b 44b
45: cbnz w11, 47f
    cmp w9, #'%'
    b.eq 46f
    cmp w9, #'s'
    b.ne 48f
    add x25, x25, #1
    mov w0, w27
    add w27, w27, #1
    b 50f
46: add x25, x25, #1                ; %%
    mov x0, x22
    mov x1, #1
    bl emit
    b 40b
47: cmp w9, #'$'
    b.ne 48f
    add x25, x25, #1                ; %n$s; another letter shows nothing
    cmp x25, x26
    b.hs 80f
    ldrb w9, [x25], #1
    sub x0, x10, #1
    cmp x10, #0
    csel x0, x0, xzr, ne
    cmp w9, #'s'
    b.eq 50f
471: cmp x25, x26                   ; the rest of a character of several bytes
    b.hs 80f
    ldrb w9, [x25]
    and w9, w9, #0xc0
    cmp w9, #0x80
    b.ne 40b
    add x25, x25, #1
    b 471b
48: cmp w9, #'%'                    ; unknown: kept as it is, with the character after it
    cinc x25, x25, eq
49: mov x0, x22
    sub x1, x25, x22
    bl emit
    b 40b
50: ; argument x0
    KTYPE w9, K_WITH
    cmp w9, #9
    b.ne 40b
    cmp x0, #TX_ARGS
    b.hs 40b
    mov w22, w0
    ldr x9, [sp, #WK_KEYS + K_WITH*NV_SIZE + NV_PTR]
    ldr x10, [sp, #WK_KEYS + K_WITH*NV_SIZE + NV_END]
    ldr x11, [x19, #TX_WORK]
    sub x10, x10, x9
    sub x11, x11, x10, lsr #6
    str x11, [x19, #TX_WORK]
    cmp x11, #0
    b.le 80f
    add x0, sp, #WK_NI
    add x1, sp, #WK_KEYS + K_WITH*NV_SIZE
    bl _nbtr_iter
51: add x0, sp, #WK_NI
    add x1, sp, #WK_NV
    bl _nbtr_next
    cbz w0, 40b
    subs w22, w22, #1
    b.pl 51b
    add x0, sp, #WK_NV
    mov w1, w21
    bl walk
    b 40b

60: KTYPE w9, K_KEYBIND
    cmp w9, #8
    b.ne 62f
    add x0, sp, #WK_KEYS + K_KEYBIND*NV_SIZE
    add x1, sp, #WK_BUF
    mov x2, #WK_BUFLEN
    bl _nbtr_str
    tbnz x0, #63, 61f
    add x0, sp, #WK_BUF
    bl _lang_get
    cbz x0, 61f
    mov x25, x0
    bl _strlen
    mov x1, x0
    mov x0, x25
    bl emit
    b 80f
61: add x0, sp, #WK_KEYS + K_KEYBIND*NV_SIZE
    mov w1, w21
    bl walk
    b 80f
62: ldr w9, [x19, #TX_FLAGS]
    tbnz w9, #0, 80f
    add x0, sp, #WK_KEYS + K_SELECTOR*NV_SIZE
    KTYPE w9, K_SELECTOR
    cmp w9, #8
    b.eq 63f
    KTYPE w9, K_SCORE
    cmp w9, #10
    b.ne 80f
    add x0, sp, #WK_NV
    add x1, sp, #WK_KEYS + K_SCORE*NV_SIZE
    CSTR x2, "name"
    bl _nbtr_get
    cmp w0, #8
    b.ne 80f
    add x0, sp, #WK_NV
63: mov w1, w21
    bl walk

80: KTYPE w9, K_EXTRA
    cmp w9, #9
    b.ne 99f
    add x0, sp, #WK_NI
    add x1, sp, #WK_KEYS + K_EXTRA*NV_SIZE
    bl _nbtr_iter
81: add x0, sp, #WK_NI
    add x1, sp, #WK_NV
    bl _nbtr_next
    cbz w0, 99f
    add x0, sp, #WK_NV
    mov w1, w21
    bl walk
    ldr w9, [x19, #TX_FULL]
    cbz w9, 81b
99: ldr x9, [x19, #TX_AT]
    tbnz x9, #63, 98f
    ldr w9, [x19, #TX_FULL]
    cbnz w9, 98f                    ; found
    add x9, x19, #TX_EV
    add x10, sp, #WK_EV
    ldp q0, q1, [x10]
    ldp q2, q3, [x10, #32]
    ldp q4, q5, [x10, #64]
    ldp q6, q7, [x10, #96]
    ldr q16, [x10, #128]
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    stp q4, q5, [x9, #64]
    stp q6, q7, [x9, #96]
    str q16, [x9, #128]
98: add sp, sp, #WK_SIZE
    ldp x20, x21, [sp, #16]
    ldp x22, x23, [sp, #32]
    ldp x24, x25, [sp, #48]
    ldp x26, x27, [sp, #64]
    ldp x29, x30, [sp], #80
    ret

; _nb_text(char *out, x1 cap, const NV *component, TS *spans or NULL, w4 max spans) -> x0 length, w1 spans
; used. Plain UTF-8 with a NUL, cut to fit; styles are inherited as in vanilla. Legacy section-sign codes stay
; in the text. _nb_text_json is the same for a component that came as JSON through _nb_json_nbt.
FN _nb_text_json
    mov w5, #1
    b text
FN _nb_text
    mov w5, #0
text:
    mov x6, #-1
    ENTER TX_SIZE
    mov x19, sp
    sub x1, x1, #1
    stp x0, x1, [x19]
    stp xzr, x3, [x19, #TX_LEN]
    stp w4, wzr, [x19, #TX_MAX]
    mov x9, #TX_BUDGET
    str x9, [x19, #TX_WORK]
    stp w5, wzr, [x19, #TX_FLAGS]
    str x6, [x19, #TX_AT]
    mov w23, #-1
    mov w24, #0
    mov x0, x2
    mov w1, #0
    bl walk
    ldp x9, x10, [x19]
    ldr x0, [x19, #TX_LEN]
    strb wzr, [x9, x0]
    ldr w1, [x19, #TX_N]
    LEAVE

; _nb_text_at(char *buf, x1 cap, const NV *component, x3 at, NV out[3]) -> w0 1 when the text reaches that far: the
; hover_event, the click_event (also hoverEvent and clickEvent) and the insertion of its byte at, own or inherited, type
; 0 = none. buf gets the text as far as it was needed. The three point into the component.
FN _nb_text_at
    ENTER TX_SIZE
    mov x19, sp
    mov x20, x4
    sub x1, x1, #1
    stp x0, x1, [x19]
    stp xzr, xzr, [x19, #TX_LEN]
    stp wzr, wzr, [x19, #TX_MAX]
    mov x9, #TX_BUDGET
    str x9, [x19, #TX_WORK]
    stp wzr, wzr, [x19, #TX_FLAGS]
    bic x3, x3, #(1 << 63)
    str x3, [x19, #TX_AT]
    mov x21, x3
    mov x22, x2
    add x0, x19, #TX_EV
    mov x1, #3*NV_SIZE
    bl _bzero
    mov w23, #-1
    mov w24, #0
    mov x0, x22
    mov w1, #0
    bl walk
    ldp x9, x10, [x19]
    ldr x11, [x19, #TX_LEN]
    strb wzr, [x9, x11]
    cmp x21, x11
    cset w0, lo
    add x9, x19, #TX_EV
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    ldp q4, q5, [x9, #64]
    ldp q6, q7, [x9, #96]
    ldr q16, [x9, #128]
    stp q0, q1, [x20]
    stp q2, q3, [x20, #32]
    stp q4, q5, [x20, #64]
    stp q6, q7, [x20, #96]
    str q16, [x20, #128]
    LEAVE

; ---------------------------------------------------------------- JSON text to NBT

; _nb_json_nbt(WB *out, const char *text, x2 len) -> 0, or -1 when it is not one JSON value. Appends the
; value as nameless network NBT so that _nb_nbt_trusted and _nb_text_json can read it. true and false
; become bytes (texts in a list), whole numbers longs, other numbers doubles, null an empty list. Meant for text only.
.set JS_DEPTH, 64
FN _nb_json_nbt
    ENTER 80                        ; 0: number text
    mov x19, x0
    mov x20, x1
    add x21, x1, x2
    mov w22, #0                     ; depth
    ldr x23, [x19, #WB_LEN]
    mov w1, #0
    bl _nw_u8
    bl jvalue
    tbnz w0, #31, 8f
    ldr x9, [x19]
    strb w0, [x9, x23]
    bl jspace
    cmp x20, x21
    b.ne 8f
    mov w0, #0
    b 9f
8:  str x23, [x19, #WB_LEN]
    mov w0, #-1
9:  LEAVE

.section __TEXT,__const
js_true: .byte 0, 4
    .ascii "true"
js_false: .byte 0, 5
    .ascii "false"
.text
.p2align 2
; jspace: skips white space -> w9 the next byte, 0 at the end. x20 position, x21 end.
jspace:
    mov w9, #0
    cmp x20, x21
    b.hs 2f
    ldrb w9, [x20]
    cmp w9, #' '
    b.eq 1f
    cmp w9, #'\n'
    b.eq 1f
    cmp w9, #'\t'
    b.eq 1f
    cmp w9, #'\r'
    b.ne 2f
1:  add x20, x20, #1
    b jspace
2:  ret

; jvalue: writes one value's payload to x19 -> w0 its tag type, or -1
jvalue:
    stp x29, x30, [sp, #-48]!
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    bl jspace
    cmp w9, #'{'
    b.eq 20f
    cmp w9, #'['
    b.eq 30f
    cmp w9, #'"'
    b.eq 10f
    sub x10, x21, x20
    cmp x10, #4
    b.lo 40f
    ldr w10, [x20]
    MOV32 w11, 0x65757274           ; "true"
    cmp w10, w11
    b.eq 1f
    MOV32 w11, 0x736c6166           ; "fals"
    cmp w10, w11
    b.eq 2f
    MOV32 w11, 0x6c6c756e           ; "null"
    cmp w10, w11
    b.ne 40f
    add x20, x20, #4
    mov x0, x19
    mov w1, #0
    bl _nw_u8
    mov x0, x19
    mov w1, #0
    bl _nw_i32
    mov w0, #9
    b 99f
1:  add x20, x20, #4
    mov w1, #1
    b 3f
2:  sub x10, x21, x20
    cmp x10, #5
    b.lo 98f
    ldrb w10, [x20, #4]
    cmp w10, #'e'
    b.ne 98f
    add x20, x20, #5
    mov w1, #0
3:  mov x0, x19
    bl _nw_u8
    mov w0, #1
    b 99f

10: bl jstring
    cbnz w0, 98f
    mov w0, #8
    b 99f

20: ; object -> compound
    add w22, w22, #1
    cmp w22, #JS_DEPTH
    b.hi 98f
    add x20, x20, #1
    bl jspace
    cmp w9, #'}'
    b.eq 23f
21: bl jspace
    cmp w9, #'"'
    b.ne 98f
    ldr x23, [x19, #WB_LEN]
    mov x0, x19
    mov w1, #0
    bl _nw_u8
    bl jstring
    cbnz w0, 98f
    bl jspace
    cmp w9, #':'
    b.ne 98f
    add x20, x20, #1
    bl jvalue
    tbnz w0, #31, 98f
    ldr x9, [x19]
    strb w0, [x9, x23]
    bl jspace
    add x20, x20, #1
    cmp w9, #','
    b.eq 21b
    cmp w9, #'}'
    b.ne 98f
    b 24f
23: add x20, x20, #1
24: mov x0, x19
    mov w1, #0
    bl _nw_u8
    sub w22, w22, #1
    mov w0, #10
    b 99f

30: ; array -> list of compounds; anything else is wrapped in one with an empty key
    add w22, w22, #1
    cmp w22, #JS_DEPTH
    b.hi 98f
    add x20, x20, #1
    mov x0, x19
    mov w1, #10
    bl _nw_u8
    ldr x24, [x19, #WB_LEN]
    mov x0, x19
    mov w1, #0
    bl _nw_i32
    mov w25, #0
    bl jspace
    cmp w9, #']'
    b.eq 35f
31: bl jspace
    add w25, w25, #1
    cmp w9, #'{'
    b.eq 32f
    ldr x23, [x19, #WB_LEN]
    mov x0, x19
    mov x1, #3
    bl _nw_room
    strh wzr, [x0]
    strb wzr, [x0, #2]
    bl jspace
    cmp w9, #'t'
    b.eq 311f
    cmp w9, #'f'
    b.eq 311f
    bl jvalue
    tbnz w0, #31, 98f
312: ldr x9, [x19]
    strb w0, [x9, x23]
    mov x0, x19
    mov w1, #0
    bl _nw_u8
    b 33f
311: ldr x26, [x19, #WB_LEN]        ; true and false in a list are texts
    bl jvalue
    tbnz w0, #31, 98f
    ldr x9, [x19]
    ldrb w9, [x9, x26]
    str x26, [x19, #WB_LEN]
    ADR x1, js_false
    ADR x10, js_true
    cmp w9, #0
    csel x1, x10, x1, ne
    mov x2, #6
    cinc x2, x2, eq
    mov x0, x19
    bl _nw_bytes
    mov w0, #8
    b 312b
32: bl jvalue
    tbnz w0, #31, 98f
33: bl jspace
    add x20, x20, #1
    cmp w9, #','
    b.eq 31b
    cmp w9, #']'
    b.ne 98f
    b 36f
35: add x20, x20, #1
36: ldr x9, [x19]
    rev w10, w25
    str w10, [x9, x24]
    sub w22, w22, #1
    mov w0, #9
    b 99f

40: ; number: at most 63 characters
    sub sp, sp, #80
    mov x10, #0
    mov w12, #0                     ; has a fraction or exponent
41: add x11, x20, x10
    cmp x11, x21
    b.hs 43f
    ldrb w9, [x11]
    sub w13, w9, #'0'
    cmp w13, #10
    b.lo 42f
    cmp w9, #'-'
    b.eq 42f
    cmp w9, #'+'
    b.eq 411f
    cmp w9, #'.'
    b.eq 411f
    orr w13, w9, #0x20
    cmp w13, #'e'
    b.ne 43f
411: mov w12, #1
42: cmp x10, #63
    b.hs 48f
    strb w9, [sp, x10]
    add x10, x10, #1
    b 41b
43: cbz x10, 48f
    strb wzr, [sp, x10]
    add x25, sp, x10
    add x20, x20, x10
    mov w26, w12
    mov x0, sp
    add x1, sp, #72
    cbnz w26, 44f
    mov w2, #10
    bl _strtoll
    ldr x9, [sp, #72]
    cmp x9, x25
    b.ne 48f
    mov x1, x0
    mov x0, x19
    bl _nw_i64
    mov w0, #4
    b 49f
44: bl _strtod
    ldr x9, [sp, #72]
    cmp x9, x25
    b.ne 48f
    mov x0, x19
    bl _nw_f64
    mov w0, #6
    b 49f
48: mov w0, #-1
49: add sp, sp, #80
    b 99f
98: mov w0, #-1
99: ldp x23, x24, [sp, #16]
    ldp x25, x26, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; jstring: a string at x20 (at its quote) as an NBT string: length and bytes -> w0 0 or -1. Characters
; outside the BMP become surrogate pairs of three bytes each.
jstring:
    stp x29, x30, [sp, #-32]!
    stp x23, x24, [sp, #16]
    add x20, x20, #1
    ldr x23, [x19, #WB_LEN]
    mov x0, x19
    mov w1, #0
    bl _nw_u16
1:  cmp x20, x21
    b.hs 8f
    ldrb w11, [x20]
    cmp w11, #'"'
    b.eq 7f
    cmp w11, #' '
    b.lo 8f
    cmp w11, #'\\'
    b.eq 3f
    mov x9, x20
    mov x10, x21
    bl u8step
    mov x20, x9
    b 5f
3:  add x20, x20, #1
    cmp x20, x21
    b.hs 8f
    ldrb w9, [x20], #1
    mov w11, w9
    cmp w9, #'"'
    b.eq 5f
    cmp w9, #'\\'
    b.eq 5f
    cmp w9, #'/'
    b.eq 5f
    mov w11, #8
    cmp w9, #'b'
    b.eq 5f
    mov w11, #12
    cmp w9, #'f'
    b.eq 5f
    mov w11, #10
    cmp w9, #'n'
    b.eq 5f
    mov w11, #13
    cmp w9, #'r'
    b.eq 5f
    mov w11, #9
    cmp w9, #'t'
    b.eq 5f
    cmp w9, #'u'
    b.ne 8f
    sub x9, x21, x20
    cmp x9, #4
    b.lo 8f
    mov w11, #0
    mov w10, #4
4:  ldrb w9, [x20], #1
    sub w12, w9, #'0'
    cmp w12, #10
    b.lo 41f
    orr w9, w9, #0x20
    sub w12, w9, #'a'
    cmp w12, #6
    b.hs 8f
    add w12, w12, #10
41: orr w11, w12, w11, lsl #4
    subs w10, w10, #1
    b.ne 4b
5:  cbz w11, 1b                     ; NUL never shows
    lsr w9, w11, #16
    cbz w9, 6f
    sub w24, w11, #0x10, lsl #12
    mov x0, x19
    mov x1, #6
    bl _nw_room
    lsr w11, w24, #10
    add w11, w11, #0xd, lsl #12
    add w11, w11, #0x800
    bl u8put
    and w11, w24, #0x3ff
    add w11, w11, #0xd, lsl #12
    add w11, w11, #0xc00
    bl u8put
    b 1b
6:  mov w24, w11
    mov x0, x19
    mov w9, #1
    cmp w11, #0x80
    cinc w9, w9, hs
    cmp w11, #0x800
    cinc w9, w9, hs
    mov x1, x9
    bl _nw_room
    mov w11, w24
    bl u8put
    b 1b
7:  add x20, x20, #1
    ldp x9, x10, [x19]
    sub x10, x10, x23
    sub x10, x10, #2
    lsr x11, x10, #16
    cbnz x11, 8f                    ; an NBT string holds 65535 bytes
    rev16 w10, w10
    strh w10, [x9, x23]
    mov w0, #0
    b 9f
8:  mov w0, #-1
9:  ldp x23, x24, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
