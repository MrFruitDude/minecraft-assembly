; Login cryptography of protocol 779, client side.
; Source: horizon-protocol/src/crypto/session.rs (X25519, HKDF key schedule, digests, IVs),
; crypto.rs (AES/CFB8, offline UUID, signed SHA-1 hex). 26.4 no longer sends a shared secret under RSA:
; both ends make an X25519 key, and each direction gets its own AES-128 key and IV.
; Hashes and HMAC come from CommonCrypto in libSystem. AES uses the ARMv8 instructions. The curve
; arithmetic runs in constant time. MT.
.include "macros.inc"
.include "contract.inc"

.globl _nc_x25519, _nc_x25519_base

; CF: one direction of the stream cipher
.set CF_KEYS, 0                     ; 11 round keys
.set CF_REG, 176                    ; shift register: the last 16 ciphertext bytes
.set CF_SIZE, 192

; NK: input and output of _nc_session
.set NK_SHARED, 0                   ; in: X25519 shared secret
.set NK_SALT, 32                    ; in: i64
.set NK_PROTO, 40                   ; in: i32
.set NK_AUTH, 44                    ; in: u32 0 or 1, should_authenticate
.set NK_ANAME, 48                   ; in: server name, length
.set NK_ANLEN, 56
.set NK_AKEY, 64                    ; in: server key as sent (DER), length
.set NK_AKLEN, 72
.set NK_BNAME, 80                   ; in: player name, length
.set NK_BNLEN, 88
.set NK_BKEY, 96                    ; in: our key (DER), length
.set NK_BKLEN, 104
.set NK_A2B, 112                    ; out: key server -> client
.set NK_B2A, 128                    ; out: key client -> server
.set NK_AUTHKEY, 144
.set NK_INTKEY, 176
.set NK_DIGEST, 208                 ; out: integrity digest, the signature in the key packet
.set NK_IVIN, 240                   ; out: IV server -> client
.set NK_IVOUT, 256                  ; out: IV client -> server
.set NK_JOIN, 272                   ; out: 40 characters and NUL, the session service's serverId
.set NK_SIZE, 320

.set HMAC_SHA256, 2                 ; kCCHmacAlgSHA256

.section __TEXT,__const
.p2align 4
exchange_salt:                      ; SessionKeyExchange.SALT
    .byte 0x2c,0x57,0xd3,0x11,0xd9,0xda,0xf2,0x87,0x73,0x38,0x2f,0x89
    .byte 0x2c,0x0a,0x48,0xfc,0x5e,0x4a,0xc3,0x55,0x53,0x3c,0x9a,0x90
spki_prefix:                        ; X509 SubjectPublicKeyInfo of an X25519 key
    .byte 0x30,0x2a,0x30,0x05,0x06,0x03,0x2b,0x65,0x6e,0x03,0x21,0x00
.p2align 4
base_point: .byte 9
    .zero 31
rcon: .byte 1,2,4,8,0x10,0x20,0x40,0x80,0x1b,0x36
b32:  .ascii "0123456789ABCDEFGHIJKLMNOPQRSTUV"
hexd: .ascii "0123456789abcdef"
.text
.p2align 2

; ---------------------------------------------------------------- field 2^255 - 19
; Four 64-bit limbs, any value below 2^256. 2^256 = 38 (mod p).

; fe_mul(x0 out, x1 a, x2 b), fe_sq(x0 out, x1 a). Clobbers x1-x17.
fe_sq:
    mov x2, x1
fe_mul:
    stp x19, x20, [sp, #-32]!
    stp x21, x22, [sp, #16]
    ldp x3, x4, [x1]
    ldp x5, x6, [x1, #16]
    ldp x7, x8, [x2]
    ldp x9, x10, [x2, #16]
    ; row 0
    mul x11, x3, x7
    umulh x12, x3, x7
    mul x17, x4, x7
    umulh x13, x4, x7
    adds x12, x12, x17
    mul x17, x5, x7
    umulh x14, x5, x7
    adcs x13, x13, x17
    mul x17, x6, x7
    umulh x15, x6, x7
    adcs x14, x14, x17
    adc x15, x15, xzr
; add a * bi to r0..r3, carry into the new r4
.macro FROW bi, r0, r1, r2, r3, r4
    mul x17, x3, \bi
    adds \r0, \r0, x17
    mul x17, x4, \bi
    adcs \r1, \r1, x17
    mul x17, x5, \bi
    adcs \r2, \r2, x17
    mul x17, x6, \bi
    adcs \r3, \r3, x17
    adc \r4, xzr, xzr
    umulh x17, x3, \bi
    adds \r1, \r1, x17
    umulh x17, x4, \bi
    adcs \r2, \r2, x17
    umulh x17, x5, \bi
    adcs \r3, \r3, x17
    umulh x17, x6, \bi
    adc \r4, \r4, x17
.endm
    FROW x8, x12, x13, x14, x15, x19
    FROW x9, x13, x14, x15, x19, x20
    FROW x10, x14, x15, x19, x20, x21
    ; x11-x14 low half, x15 x19 x20 x21 high half: low + 38 * high
    mov x16, #38
    mul x17, x15, x16
    adds x11, x11, x17
    mul x17, x19, x16
    adcs x12, x12, x17
    mul x17, x20, x16
    adcs x13, x13, x17
    mul x17, x21, x16
    adcs x14, x14, x17
    adc x22, xzr, xzr
    umulh x17, x15, x16
    adds x12, x12, x17
    umulh x17, x19, x16
    adcs x13, x13, x17
    umulh x17, x20, x16
    adcs x14, x14, x17
    umulh x17, x21, x16
    adc x22, x22, x17
    mul x17, x22, x16
    adds x11, x11, x17
    adcs x12, x12, xzr
    adcs x13, x13, xzr
    adcs x14, x14, xzr
    csel x17, x16, xzr, cs
    add x11, x11, x17               ; after a wrap the low limb is small
    stp x11, x12, [x0]
    stp x13, x14, [x0, #16]
    ldp x21, x22, [sp, #16]
    ldp x19, x20, [sp], #32
    ret

; fe_add(x0 out, x1 a, x2 b), fe_sub likewise. Clobbers x3-x11.
fe_add:
    ldp x3, x4, [x1]
    ldp x5, x6, [x1, #16]
    ldp x7, x8, [x2]
    ldp x9, x10, [x2, #16]
    mov x11, #38
    adds x3, x3, x7
    adcs x4, x4, x8
    adcs x5, x5, x9
    adcs x6, x6, x10
    csel x7, x11, xzr, cs
    adds x3, x3, x7
    adcs x4, x4, xzr
    adcs x5, x5, xzr
    adcs x6, x6, xzr
    csel x7, x11, xzr, cs
    add x3, x3, x7
    stp x3, x4, [x0]
    stp x5, x6, [x0, #16]
    ret
fe_sub:
    ldp x3, x4, [x1]
    ldp x5, x6, [x1, #16]
    ldp x7, x8, [x2]
    ldp x9, x10, [x2, #16]
    mov x11, #38
    subs x3, x3, x7
    sbcs x4, x4, x8
    sbcs x5, x5, x9
    sbcs x6, x6, x10
    csel x7, x11, xzr, cc
    subs x3, x3, x7
    sbcs x4, x4, xzr
    sbcs x5, x5, xzr
    sbcs x6, x6, xzr
    csel x7, x11, xzr, cc
    sub x3, x3, x7
    stp x3, x4, [x0]
    stp x5, x6, [x0, #16]
    ret

; fe_freeze(x0): the one representative below p, in place
fe_freeze:
    ldp x3, x4, [x0]
    ldp x5, x6, [x0, #16]
    mov x8, #19
    lsr x7, x6, #63
    and x6, x6, #0x7fffffffffffffff
    mul x7, x7, x8
    adds x3, x3, x7
    adcs x4, x4, xzr
    adcs x5, x5, xzr
    adc x6, x6, xzr
    adds x9, x3, #19                ; v + 19 reaches 2^255 exactly when v >= p
    adcs x10, x4, xzr
    adcs x11, x5, xzr
    adc x12, x6, xzr
    tst x12, #0x8000000000000000
    and x12, x12, #0x7fffffffffffffff
    csel x3, x9, x3, ne
    csel x4, x10, x4, ne
    csel x5, x11, x5, ne
    csel x6, x12, x6, ne
    stp x3, x4, [x0]
    stp x5, x6, [x0, #16]
    ret

; fe_cswap(x0 a, x1 b, x2 mask of all ones or zero)
fe_cswap:
    dup v2.2d, x2
    ldp q0, q1, [x0]
    ldp q3, q4, [x1]
    eor v5.16b, v0.16b, v3.16b
    eor v6.16b, v1.16b, v4.16b
    and v5.16b, v5.16b, v2.16b
    and v6.16b, v6.16b, v2.16b
    eor v0.16b, v0.16b, v5.16b
    eor v1.16b, v1.16b, v6.16b
    eor v3.16b, v3.16b, v5.16b
    eor v4.16b, v4.16b, v6.16b
    stp q0, q1, [x0]
    stp q3, q4, [x1]
    ret

; _nc_x25519_base(u8 out[32], const u8 scalar[32]): our public key
_nc_x25519_base:
    ADR x2, base_point
; _nc_x25519(u8 out[32], const u8 scalar[32], const u8 point[32]) -> 0, or -1 when the result is all
; zero (a point of small order). The Montgomery ladder of RFC 7748; the scalar is clamped here.
.set FA, 32
.set FB, 64
.set FC, 96
.set FD, 128
.set FE_, 160
.set FX1, 192
.set FX2, 224
.set FZ2, 256
.set FX3, 288
.set FZ3, 320
.set FAA, 352
.set FBB, 384
.set FK, 416
_nc_x25519:
    ENTER 448                       ; 0: scalar
.macro FE op, o, a, b
    add x0, sp, #\o
    add x1, sp, #\a
.ifnb \b
    add x2, sp, #\b
.endif
    bl fe_\op
.endm
    mov x19, x0
    ldp x3, x4, [x1]
    ldp x5, x6, [x1, #16]
    and x3, x3, #0xfffffffffffffff8
    and x6, x6, #0x7fffffffffffffff
    orr x6, x6, #0x4000000000000000
    stp x3, x4, [sp]
    stp x5, x6, [sp, #16]
    ldp x3, x4, [x2]
    ldp x5, x6, [x2, #16]
    and x6, x6, #0x7fffffffffffffff
    stp x3, x4, [sp, #FX1]
    stp x5, x6, [sp, #FX1 + 16]
    stp x3, x4, [sp, #FX3]
    stp x5, x6, [sp, #FX3 + 16]
    mov x9, #1
    stp x9, xzr, [sp, #FX2]
    stp xzr, xzr, [sp, #FX2 + 16]
    stp xzr, xzr, [sp, #FZ2]
    stp xzr, xzr, [sp, #FZ2 + 16]
    stp x9, xzr, [sp, #FZ3]
    stp xzr, xzr, [sp, #FZ3 + 16]
    MOV32 x9, 121665
    stp x9, xzr, [sp, #FK]
    stp xzr, xzr, [sp, #FK + 16]
    mov w20, #254
    mov x21, #0                     ; bit of the previous round
1:  lsr w9, w20, #6
    ldr x9, [sp, x9, lsl #3]
    lsr x9, x9, x20
    and x22, x9, #1
    eor x9, x21, x22
    neg x23, x9
    mov x21, x22
    add x0, sp, #FX2
    add x1, sp, #FX3
    mov x2, x23
    bl fe_cswap
    add x0, sp, #FZ2
    add x1, sp, #FZ3
    mov x2, x23
    bl fe_cswap
    FE add, FA, FX2, FZ2
    FE sub, FB, FX2, FZ2
    FE add, FC, FX3, FZ3
    FE sub, FD, FX3, FZ3
    FE mul, FD, FD, FA              ; DA
    FE mul, FC, FC, FB              ; CB
    FE sq, FAA, FA
    FE sq, FBB, FB
    FE sub, FE_, FAA, FBB
    FE add, FX3, FD, FC
    FE sq, FX3, FX3
    FE sub, FZ3, FD, FC
    FE sq, FZ3, FZ3
    FE mul, FZ3, FZ3, FX1
    FE mul, FX2, FAA, FBB
    FE mul, FZ2, FE_, FK
    FE add, FZ2, FZ2, FAA
    FE mul, FZ2, FZ2, FE_
    subs w20, w20, #1
    b.pl 1b
    neg x23, x21
    add x0, sp, #FX2
    add x1, sp, #FX3
    mov x2, x23
    bl fe_cswap
    add x0, sp, #FZ2
    add x1, sp, #FZ3
    mov x2, x23
    bl fe_cswap
    ; 1/z = z^(p-2). p - 2 has bits 254..0 all set except 4 and 2; the exponent is no secret.
    ldp q0, q1, [sp, #FZ2]
    stp q0, q1, [sp, #FA]
    mov w20, #253
2:  FE sq, FA, FA
    cmp w20, #4
    b.eq 3f
    cmp w20, #2
    b.eq 3f
    FE mul, FA, FA, FZ2
3:  subs w20, w20, #1
    b.pl 2b
    FE mul, FA, FA, FX2
    add x0, sp, #FA
    bl fe_freeze
    ldp x3, x4, [sp, #FA]
    ldp x5, x6, [sp, #FA + 16]
    stp x3, x4, [x19]
    stp x5, x6, [x19, #16]
    orr x3, x3, x4
    orr x5, x5, x6
    orr x20, x3, x5
    mov x0, sp                      ; the scalar and every intermediate value
    mov x1, #448
    mov w2, #0
    mov x3, #448
    bl _memset_s
    cmp x20, #0
    csetm w0, eq
    LEAVE

; ---------------------------------------------------------------- keys on the wire

; _nc_random(void *p, len): bytes from the system's generator
FN _nc_random
    b _arc4random_buf

; _nc_spki(u8 out[44], const u8 key[32]): X.509 form of an X25519 public key
FN _nc_spki
    ADR x2, spki_prefix
    ldr x3, [x2]
    ldr w4, [x2, #8]
    str x3, [x0]
    str w4, [x0, #8]
    ldp q0, q1, [x1]
    stur q0, [x0, #12]
    stur q1, [x0, #28]
    ret

; _nc_spki_key(const u8 *der, len) -> the 32 key bytes inside, or NULL when it is not exactly an X25519 key
FN _nc_spki_key
    cmp x1, #44
    b.ne 1f
    ADR x2, spki_prefix
    ldr x3, [x2]
    ldr w4, [x2, #8]
    ldr x5, [x0]
    ldr w6, [x0, #8]
    cmp x3, x5
    ccmp x4, x6, #0, eq
    b.ne 1f
    add x0, x0, #12
    ret
1:  mov x0, #0
    ret

; ---------------------------------------------------------------- AES-128 CFB8

; _nc_cfb8_init(CF*, const u8 key[16], const u8 iv[16])
FN _nc_cfb8_init
    ldr q0, [x2]
    str q0, [x0, #CF_REG]
    ldp w3, w4, [x1]
    ldp w5, w6, [x1, #8]
    stp w3, w4, [x0]
    stp w5, w6, [x0, #8]
    ADR x7, rcon
    movi v1.16b, #0
    mov w8, #10
1:  dup v0.4s, w6                   ; equal columns: ShiftRows changes nothing, so this is SubWord
    aese v0.16b, v1.16b
    umov w9, v0.s[0]
    ldrb w10, [x7], #1
    eor w3, w3, w10
    eor w3, w3, w9, ror #8
    eor w4, w4, w3
    eor w5, w5, w4
    eor w6, w6, w5
    add x0, x0, #16
    stp w3, w4, [x0]
    stp w5, w6, [x0, #8]
    subs w8, w8, #1
    b.ne 1b
    ret

; Round keys into v16-v26
.macro KEYS cf
    ldp q16, q17, [\cf]
    ldp q18, q19, [\cf, #32]
    ldp q20, q21, [\cf, #64]
    ldp q22, q23, [\cf, #96]
    ldp q24, q25, [\cf, #128]
    ldr q26, [\cf, #160]
.endm
.macro RND r, k
    aese \r\().16b, \k\().16b
    aesmc \r\().16b, \r\().16b
.endm
.macro AES r
    .irp k, v16, v17, v18, v19, v20, v21, v22, v23, v24
    RND \r, \k
    .endr
    aese \r\().16b, v25.16b
    eor \r\().16b, \r\().16b, v26.16b
.endm

; _nc_aes_block(const CF*, u8 out[16], const u8 in[16]): one block, for the FIPS vector
FN _nc_aes_block
    KEYS x0
    ldr q0, [x2]
    AES v0
    str q0, [x1]
    ret

; _nc_cfb8_enc(CF*, u8 *buf, len): in place. Every byte depends on the one before.
FN _nc_cfb8_enc
    cbz x2, 9f
    KEYS x0
    ldr q1, [x0, #CF_REG]
1:  mov v0.16b, v1.16b
    AES v0
    ldr b2, [x1]
    eor v2.8b, v2.8b, v0.8b
    str b2, [x1], #1
    ext v1.16b, v1.16b, v2.16b, #1
    subs x2, x2, #1
    b.ne 1b
    str q1, [x0, #CF_REG]
9:  ret

; _nc_cfb8_dec(CF*, u8 *buf, len): in place. The register is earlier ciphertext, so eight run at once.
FN _nc_cfb8_dec
    cbz x2, 9f
    KEYS x0
    ldr q27, [x0, #CF_REG]
    subs x2, x2, #8
    b.lo 2f
1:  ldr d28, [x1]
    mov v0.16b, v27.16b
    ext v1.16b, v27.16b, v28.16b, #1
    ext v2.16b, v27.16b, v28.16b, #2
    ext v3.16b, v27.16b, v28.16b, #3
    ext v4.16b, v27.16b, v28.16b, #4
    ext v5.16b, v27.16b, v28.16b, #5
    ext v6.16b, v27.16b, v28.16b, #6
    ext v7.16b, v27.16b, v28.16b, #7
    .irp k, v16, v17, v18, v19, v20, v21, v22, v23, v24
    .irp r, v0, v1, v2, v3, v4, v5, v6, v7
    RND \r, \k
    .endr
    .endr
    .irp r, v0, v1, v2, v3, v4, v5, v6, v7
    aese \r\().16b, v25.16b
    .endr
    ; the first byte of each block, in order
    zip1 v0.16b, v0.16b, v1.16b
    zip1 v2.16b, v2.16b, v3.16b
    zip1 v4.16b, v4.16b, v5.16b
    zip1 v6.16b, v6.16b, v7.16b
    zip1 v0.8h, v0.8h, v2.8h
    zip1 v4.8h, v4.8h, v6.8h
    zip1 v0.4s, v0.4s, v4.4s
    dup v1.16b, v26.b[0]
    eor v0.8b, v0.8b, v1.8b
    eor v0.8b, v0.8b, v28.8b
    str d0, [x1], #8
    ext v27.16b, v27.16b, v28.16b, #8
    subs x2, x2, #8
    b.hs 1b
2:  adds x2, x2, #8
    b.eq 8f
3:  ldr b28, [x1]
    mov v0.16b, v27.16b
    AES v0
    eor v0.8b, v0.8b, v28.8b
    str b0, [x1], #1
    ext v27.16b, v27.16b, v28.16b, #1
    subs x2, x2, #1
    b.ne 3b
8:  str q27, [x0, #CF_REG]
9:  ret

; ---------------------------------------------------------------- key schedule

; put(x0 text, x1 len): appends to the buffer at x25, unless it would pass x26. Clobbers x0-x3.
put:
    sub x2, x26, x25
    cmp x1, x2
    b.hi 2f
1:  cbz x1, 3f
    ldrb w3, [x0], #1
    strb w3, [x25], #1
    sub x1, x1, #1
    b 1b
2:  mov w27, #-1
3:  ret
.macro PUTS text
    CSTR x0, "\text"
    mov x1, #(Lpe\@ - Lps\@)
    bl put
    .section __TEXT,__const
Lps\@: .ascii "\text"
Lpe\@:
    .text
.endm

; _nc_session(NK*) -> 0, or -1 when a name or key is too long. SessionKeys::derive, integrity_digest,
; authentication_digest and iv_pair.
FN _nc_session
    ENTER 1200                      ; 0: PRK, 32: HMAC output, 64: LR, 96: number text, 128: message
    mov x19, x0
    mov w27, #0
    add x26, sp, #1200
    ; extract: PRK = HMAC(salt, shared)
    ldr x9, [x19, #NK_SALT]
    rev x9, x9
    str x9, [sp, #128]
    ADR x10, exchange_salt
    ldp x11, x12, [x10]
    ldr x13, [x10, #16]
    stp x11, x12, [sp, #136]
    str x13, [sp, #152]
    mov w0, #HMAC_SHA256
    add x1, sp, #128
    mov x2, #32
    add x3, x19, #NK_SHARED
    mov x4, #32
    mov x5, sp
    bl _CCHmac
    ; expand four times; every output fits one block, so T1 = HMAC(PRK, info | 1)
    mov w28, #0
1:  add x25, sp, #128
    cmp w28, #1
    b.hi 2f
    b.eq 11f
    PUTS "a_to_b;"
    b 3f
11: PUTS "b_to_a;"
    b 3f
2:  cmp w28, #2
    b.ne 21f
    PUTS "authenticate;"
    b 3f
21: PUTS "verify;"
3:  PUTS "a="
    ldp x0, x1, [x19, #NK_ANAME]
    bl put
    PUTS ";b="
    ldp x0, x1, [x19, #NK_BNAME]
    bl put
    cmp w28, #2
    b.hs 4f
    PUTS ";protocol="
    ldrsw x1, [x19, #NK_PROTO]
    add x0, sp, #96
    bl _rt_itoa
    add x0, sp, #96
    bl _strlen
    mov x1, x0
    add x0, sp, #96
    bl put
4:  mov w9, #1
    strb w9, [sp, #96]
    add x0, sp, #96
    mov x1, #1
    bl put
    cbnz w27, 9f
    mov w0, #HMAC_SHA256
    mov x1, sp
    mov x2, #32
    add x3, sp, #128
    sub x4, x25, x3
    add x5, sp, #32
    bl _CCHmac
    ldp q0, q1, [sp, #32]
    cmp w28, #1
    b.hi 5f
    add x9, x19, #NK_A2B
    str q0, [x9, w28, uxtw #4]
    b 6f
5:  add x9, x19, #NK_AUTHKEY
    sub w10, w28, #2
    add x9, x9, x10, lsl #5         ; the write to w10 cleared the upper half
    stp q0, q1, [x9]
6:  add w28, w28, #1
    cmp w28, #4
    b.lo 1b
    ; integrity digest over protocol, salt, flag, names and keys, separated by '+'
    ldr w9, [x19, #NK_PROTO]
    rev w9, w9
    str w9, [sp, #128]
    mov w12, #43
    strb w12, [sp, #132]
    ldr x9, [x19, #NK_SALT]
    rev x9, x9
    add x10, sp, #133
    str x9, [x10]
    strb w12, [sp, #141]
    ldr w9, [x19, #NK_AUTH]
    cmp w9, #0
    mov w9, #2
    csinc w9, w9, wzr, eq           ; 1 when authentication is asked for, else 2
    strb w9, [sp, #142]
    strb w12, [sp, #143]
    add x25, sp, #144
    ldp x0, x1, [x19, #NK_ANAME]
    bl put
    PUTS "+"
    ldp x0, x1, [x19, #NK_AKEY]
    bl put
    PUTS "+"
    ldp x0, x1, [x19, #NK_BNAME]
    bl put
    PUTS "+"
    ldp x0, x1, [x19, #NK_BKEY]
    bl put
    cbnz w27, 9f
    mov w0, #HMAC_SHA256
    add x1, x19, #NK_INTKEY
    mov x2, #32
    add x3, sp, #128
    sub x4, x25, x3
    add x5, x19, #NK_DIGEST
    bl _CCHmac
    ; the join hash: 25 bytes of HMAC(auth key, server key + our key) in Base32's hex alphabet
    add x25, sp, #128
    ldp x0, x1, [x19, #NK_AKEY]
    bl put
    PUTS "+"
    ldp x0, x1, [x19, #NK_BKEY]
    bl put
    cbnz w27, 9f
    mov w0, #HMAC_SHA256
    add x1, x19, #NK_AUTHKEY
    mov x2, #32
    add x3, sp, #128
    sub x4, x25, x3
    add x5, sp, #32
    bl _CCHmac
    add x0, x19, #NK_JOIN
    add x1, sp, #32
    mov x2, #25
    bl _nc_base32hex
    ; IVs: java.util.Random seeded with Arrays.hashCode(digest)
    add x0, x19, #NK_DIGEST
    mov x1, #32
    bl _nc_array_hash
    sxtw x1, w0
    add x0, sp, #64
    bl _lr_seed
    mov x20, #0
7:  add x0, sp, #64
    bl _lr_int
    add x9, x19, #NK_IVIN
    str w0, [x9, x20, lsl #2]
    add x20, x20, #1
    cmp x20, #8
    b.lo 7b
    mov w27, #0
9:  mov x0, sp                      ; PRK and message
    mov x1, #1200
    mov w2, #0
    mov x3, #1200
    bl _memset_s
    mov w0, w27
    LEAVE

; _nc_array_hash(const u8*, len) -> w0: Java's Arrays.hashCode(byte[])
FN _nc_array_hash
    mov w2, #1
    cbz x1, 2f
1:  ldrsb w3, [x0], #1
    lsl w4, w2, #5
    sub w2, w4, w2
    add w2, w2, w3
    subs x1, x1, #1
    b.ne 1b
2:  mov w0, w2
    ret

; _nc_base32hex(char *out, const u8 *in, len): padded with '=' to whole groups of 8, NUL-terminated
FN _nc_base32hex
    ADR x3, b32
    mov x4, #0                      ; bits not written yet
    mov w5, #0                      ; how many
    mov w8, #0                      ; characters written
1:  cbz x2, 3f
    ldrb w6, [x1], #1
    sub x2, x2, #1
    orr x4, x6, x4, lsl #8
    add w5, w5, #8
2:  cmp w5, #5
    b.lo 1b
    sub w5, w5, #5
    lsr x7, x4, x5
    and x7, x7, #31
    ldrb w7, [x3, x7]
    strb w7, [x0], #1
    add w8, w8, #1
    b 2b
3:  cbz w5, 4f
    mov w6, #5
    sub w6, w6, w5
    lsl x7, x4, x6
    and x7, x7, #31
    ldrb w7, [x3, x7]
    strb w7, [x0], #1
    add w8, w8, #1
4:  mov w7, #'='
5:  tst w8, #7
    b.eq 6f
    strb w7, [x0], #1
    add w8, w8, #1
    b 5b
6:  strb wzr, [x0]
    ret

; ---------------------------------------------------------------- the older server hash and the offline id

; _nc_java_hex(char *out, const u8 *digest, len <= 64): BigInteger(digest).toString(16), signed
FN _nc_java_hex
    ENTER 64
    mov x19, x0
    mov x9, #0
1:  cmp x9, x2
    b.hs 2f
    ldrb w10, [x1, x9]
    strb w10, [sp, x9]
    add x9, x9, #1
    b 1b
2:  cbz x2, 4f
    ldrsb w10, [sp]
    tbz w10, #31, 4f
    mov w10, #'-'
    strb w10, [x19], #1
    mov w11, #1                     ; negate: invert and add one from the last byte up
    mov x9, x2
3:  sub x9, x9, #1
    ldrb w10, [sp, x9]
    mvn w10, w10
    and w10, w10, #0xff
    add w10, w10, w11
    lsr w11, w10, #8
    strb w10, [sp, x9]
    cbnz x9, 3b
4:  ADR x12, hexd
    mov x9, #0
    mov w13, #0                     ; set once a digit is written
    lsl x2, x2, #1
5:  cmp x9, x2
    b.hs 7f
    lsr x10, x9, #1
    ldrb w10, [sp, x10]
    tst x9, #1
    lsr w11, w10, #4
    and w10, w10, #15
    csel w10, w11, w10, eq
    add x9, x9, #1
    orr w13, w13, w10
    cbz w13, 5b
    orr w13, w13, #16
    ldrb w10, [x12, x10]
    strb w10, [x19], #1
    b 5b
7:  cbnz w13, 8f
    mov w10, #'0'
    strb w10, [x19], #1
8:  strb wzr, [x19]
    LEAVE

; _nc_server_hash(char out[42], cstr server_id, const u8 *secret, len, const u8 *public_key, len):
; SHA-1 of the three in vanilla's signed hex. Servers before 26.4 use it; protocol 779 does not.
FN _nc_server_hash
    ENTER 144                       ; 0: CC_SHA1_CTX (96), 96: digest
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    mov x24, x5
    mov x0, sp
    bl _CC_SHA1_Init
    mov x0, x20
    bl _strlen
    mov w2, w0
    mov x0, sp
    mov x1, x20
    bl _CC_SHA1_Update
    mov x0, sp
    mov x1, x21
    mov w2, w22
    bl _CC_SHA1_Update
    mov x0, sp
    mov x1, x23
    mov w2, w24
    bl _CC_SHA1_Update
    add x0, sp, #96
    mov x1, sp
    bl _CC_SHA1_Final
    mov x0, x19
    add x1, sp, #96
    mov x2, #20
    bl _nc_java_hex
    LEAVE

; _nc_offline_uuid(u8 out[16], cstr name): UUID.nameUUIDFromBytes("OfflinePlayer:" + name), big-endian
FN _nc_offline_uuid
    ENTER 128                       ; 0: CC_MD5_CTX (92)
    mov x19, x0
    mov x20, x1
    mov x0, sp
    bl _CC_MD5_Init
    mov x0, sp
    CSTR x1, "OfflinePlayer:"
    mov w2, #14
    bl _CC_MD5_Update
    mov x0, x20
    bl _strlen
    mov w2, w0
    mov x0, sp
    mov x1, x20
    bl _CC_MD5_Update
    mov x0, x19
    mov x1, sp
    bl _CC_MD5_Final
    ldrb w9, [x19, #6]
    and w9, w9, #0x0f
    orr w9, w9, #0x30
    strb w9, [x19, #6]
    ldrb w9, [x19, #8]
    and w9, w9, #0x3f
    orr w9, w9, #0x80
    strb w9, [x19, #8]
    LEAVE
