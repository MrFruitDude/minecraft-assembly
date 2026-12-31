; ChaCha20-Poly1305 (RFC 8439) without associated data. Reentrant: all state is on the stack and
; is cleared before returning. Branches and addresses depend only on lengths, never on secrets.
; `out` may equal `in`, but must not overlap it in any other way.
.include "macros.inc"

; One ChaCha20 quarter round on four state words. The rotations are by 16, 12, 8 and 7 to the left.
.macro QR a, b, c, d
    add \a, \a, \b
    eor \d, \d, \a
    ror \d, \d, #16
    add \c, \c, \d
    eor \b, \b, \c
    ror \b, \b, #20
    add \a, \a, \b
    eor \d, \d, \a
    ror \d, \d, #24
    add \c, \c, \d
    eor \b, \b, \c
    ror \b, \b, #25
.endm

; _chacha20_block(u8 out[64], const u8 key[32], w2 counter, const u8 nonce[12]): one keystream block
FN _chacha20_block
    ENTER 64
    mov x19, x0
    MOV64 x4, 0x3320646e61707865        ; "expand 32-byte k"
    MOV64 x5, 0x6b20657479622d32
    stp x4, x5, [sp]
    ldp x4, x5, [x1]
    ldp x6, x7, [x1, #16]
    stp x4, x5, [sp, #16]
    stp x6, x7, [sp, #32]
    ldr w4, [x3]
    ldr x5, [x3, #4]
    stp w2, w4, [sp, #48]
    str x5, [sp, #56]
    ldp w0, w1, [sp]
    ldp w2, w3, [sp, #8]
    ldp w4, w5, [sp, #16]
    ldp w6, w7, [sp, #24]
    ldp w8, w9, [sp, #32]
    ldp w10, w11, [sp, #40]
    ldp w12, w13, [sp, #48]
    ldp w14, w15, [sp, #56]
    mov w20, #10
1:  QR w0, w4, w8,  w12                 ; columns
    QR w1, w5, w9,  w13
    QR w2, w6, w10, w14
    QR w3, w7, w11, w15
    QR w0, w5, w10, w15                 ; diagonals
    QR w1, w6, w11, w12
    QR w2, w7, w8,  w13
    QR w3, w4, w9,  w14
    subs w20, w20, #1
    b.ne 1b
    ; Add the input words, store, and clear the copy of the key
.macro OUT2 a, b, off
    ldp w16, w17, [sp, #\off]
    add \a, \a, w16
    add \b, \b, w17
    stp \a, \b, [x19, #\off]
    str xzr, [sp, #\off]
.endm
    OUT2 w0,  w1,  0
    OUT2 w2,  w3,  8
    OUT2 w4,  w5,  16
    OUT2 w6,  w7,  24
    OUT2 w8,  w9,  32
    OUT2 w10, w11, 40
    OUT2 w12, w13, 48
    OUT2 w14, w15, 56
    LEAVE

; chacha_xor(out, key, nonce, in, len): encrypts or decrypts, block counter from 1
.p2align 2
chacha_xor:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    mov w24, #1
1:  cbz x23, 5f
    mov x0, sp
    mov x1, x20
    mov w2, w24
    mov x3, x21
    bl _chacha20_block
    add w24, w24, #1
    cmp x23, #64
    b.lo 3f
    ldp q0, q1, [x22], #32
    ldp q2, q3, [x22], #32
    ldp q4, q5, [sp]
    ldp q6, q7, [sp, #32]
    eor v0.16b, v0.16b, v4.16b
    eor v1.16b, v1.16b, v5.16b
    eor v2.16b, v2.16b, v6.16b
    eor v3.16b, v3.16b, v7.16b
    stp q0, q1, [x19], #32
    stp q2, q3, [x19], #32
    sub x23, x23, #64
    b 1b
3:  mov x9, #0                          ; the last, partial block
4:  ldrb w10, [x22, x9]
    ldrb w11, [sp, x9]
    eor w10, w10, w11
    strb w10, [x19, x9]
    add x9, x9, #1
    cmp x9, x23
    b.lo 4b
5:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    LEAVE

; Poly1305 with private register use: accumulator x4 (low), x5, x6 (top bits), clamped r in x7, x8,
; and x9 = r1 * 5/4. The low two bits of r1 are zero, so x9 folds products past 2^130 back in.

; poly_init(x1 key): sets x4-x9. Clobbers x10.
.p2align 2
poly_init:
    ldp x7, x8, [x1]
    MOV64 x10, 0x0ffffffc0fffffff
    and x7, x7, x10
    MOV64 x10, 0x0ffffffc0ffffffc
    and x8, x8, x10
    add x9, x8, x8, lsr #2
    mov x4, #0
    mov x5, #0
    mov x6, #0
    ret

; poly_blocks(x1 data, x2 blocks, x3 bit 128 of each block): h = (h + block) * r mod 2^130 - 5,
; partly reduced. Advances x1. Clobbers x2, x10-x15.
.p2align 2
poly_blocks:
    cbz x2, 2f
1:  ldp x10, x11, [x1], #16
    adds x4, x4, x10
    adcs x5, x5, x11
    adc x6, x6, x3
    mul x10, x4, x7                     ; x11:x10 = h0*r0 + h1*s1
    umulh x11, x4, x7
    mul x12, x5, x9
    umulh x13, x5, x9
    adds x10, x10, x12
    adc x11, x11, x13
    mul x12, x4, x8                     ; x13:x12 = h0*r1 + h1*r0 + h2*s1
    umulh x13, x4, x8
    mul x14, x5, x7
    umulh x15, x5, x7
    adds x12, x12, x14
    adc x13, x13, x15
    mul x14, x6, x9
    adds x12, x12, x14
    adc x13, x13, xzr
    mul x14, x6, x7                     ; x14 = h2*r0, which stays below 2^64
    mov x4, x10
    adds x5, x12, x11
    adc x6, x14, x13
    and x10, x6, #0xfffffffffffffffc    ; bits from 2^130 up come back times 5
    add x10, x10, x6, lsr #2
    and x6, x6, #3
    adds x4, x4, x10
    adcs x5, x5, xzr
    adc x6, x6, xzr
    subs x2, x2, #1
    b.ne 1b
2:  ret

; poly_final(x0 tag, x1 key): tag = (h mod 2^130 - 5) + key[16..32] mod 2^128. Clobbers x10-x12.
.p2align 2
poly_final:
    adds x10, x4, #5                    ; h + 5 reaches 2^130 exactly when h >= 2^130 - 5
    adcs x11, x5, xzr
    adc x12, x6, xzr
    tst x12, #4
    csel x4, x10, x4, ne
    csel x5, x11, x5, ne
    ldp x10, x11, [x1, #16]
    adds x4, x4, x10
    adc x5, x5, x11
    stp x4, x5, [x0]
    ret

; poly_pad(x0 buf[16], x1 data, x2 len 1..15): copies the tail and fills with zeros. Clobbers x10, x11.
.p2align 2
poly_pad:
    stp xzr, xzr, [x0]
    mov x10, #0
1:  ldrb w11, [x1, x10]
    strb w11, [x0, x10]
    add x10, x10, #1
    cmp x10, x2
    b.lo 1b
    ret

; _poly1305(u8 tag[16], const u8 key[32], const u8 *msg, len)
FN _poly1305
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    bl poly_init
    mov x1, x21
    lsr x2, x22, #4
    mov x3, #1
    bl poly_blocks
    ands x2, x22, #15
    b.eq 1f
    mov x0, sp                          ; a short last block gets a 1 byte after its data
    bl poly_pad
    mov w10, #1
    strb w10, [x0, x2]
    mov x1, sp
    mov x2, #1
    mov x3, #0
    bl poly_blocks
    stp xzr, xzr, [sp]
1:  mov x0, x19
    mov x1, x20
    bl poly_final
    LEAVE

; aead_tag(u8 tag[16], key, nonce, const u8 *ct, len): Poly1305 over the padded ciphertext and the
; two lengths (associated data: 0), with the one-time key from keystream block 0
.p2align 2
aead_tag:
    ENTER 80
    mov x19, x0
    mov x21, x3
    mov x22, x4
    mov x3, x2
    mov w2, #0
    add x0, sp, #16
    bl _chacha20_block
    add x1, sp, #16
    bl poly_init
    mov x1, x21
    lsr x2, x22, #4
    mov x3, #1
    bl poly_blocks
    ands x2, x22, #15
    b.eq 1f
    mov x0, sp                          ; padding with zeros makes it a full block
    bl poly_pad
    mov x1, sp
    mov x2, #1
    bl poly_blocks
1:  stp xzr, x22, [sp]
    mov x1, sp
    mov x2, #1
    bl poly_blocks
    mov x0, x19
    add x1, sp, #16
    bl poly_final
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    stp xzr, xzr, [sp, #64]
    LEAVE

; _aead_seal(u8 *out, const u8 key[32], const u8 nonce[12], const u8 *in, len): writes len + 16 bytes,
; the ciphertext and then the tag. Never use a nonce twice with the same key.
FN _aead_seal
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x4
    bl chacha_xor
    add x0, x19, x22
    mov x1, x20
    mov x2, x21
    mov x3, x19
    mov x4, x22
    bl aead_tag
    LEAVE

; _aead_open(u8 *out, const u8 key[32], const u8 nonce[12], const u8 *in, len including the tag)
; -> 0 and len - 16 bytes in out, or -1 with out untouched
FN _aead_open
    ENTER 16
    subs x23, x4, #16
    b.lo 8f
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x0, sp
    mov x4, x23
    bl aead_tag
    add x9, x22, x23
    ldp x10, x11, [x9]
    ldp x12, x13, [sp]
    stp xzr, xzr, [sp]
    eor x10, x10, x12                   ; compare all 16 bytes at once
    eor x11, x11, x13
    orr x10, x10, x11
    cbnz x10, 8f
    mov x0, x19
    mov x1, x20
    mov x2, x21
    mov x3, x22
    mov x4, x23
    bl chacha_xor
    mov x0, #0
    b 9f
8:  mov x0, #-1
9:  LEAVE
