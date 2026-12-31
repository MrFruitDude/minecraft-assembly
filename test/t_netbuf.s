; netbuf.s and netcrypt.s: the vectors of Horizon's tests (crypto.rs, crypto/session.rs, buf.rs, item.rs,
; item/hash.rs, text.rs, horizon-core nbt.rs) and public standards, then random damage placed against an
; unreadable page. Build: tools/t.sh netbuf netcrypt nbt rng
.include "test.inc"
.include "parity.inc"
.set RB_PTR, 0
.set RB_END, 8
.set RB_ERR, 16
.set RB_SIZE, 32
.set WB_BUF, 0
.set WB_LEN, 8
.set NV_PTR, 0
.set NV_SIZE, 48
.set TS_START, 0
.set TS_LEN, 4
.set TS_COLOR, 8
.set TS_FLAGS, 12
.set CF_SIZE, 192
.set NK_SHARED, 0
.set NK_SALT, 32
.set NK_PROTO, 40
.set NK_AUTH, 44
.set NK_ANAME, 48
.set NK_ANLEN, 56
.set NK_AKEY, 64
.set NK_AKLEN, 72
.set NK_BNAME, 80
.set NK_BNLEN, 88
.set NK_BKEY, 96
.set NK_BKLEN, 104
.set NK_A2B, 112
.set NK_B2A, 128
.set NK_DIGEST, 208
.set NK_IVIN, 240
.set NK_IVOUT, 256
.set NK_JOIN, 272
.set DATA_BYTES, 65536              ; readable bytes before the guard page
.set FUZZ, 60000                    ; rounds of each kind

.zerofill __DATA,__bss,guard_end,8,3
.zerofill __DATA,__bss,rb,32,3
.zerofill __DATA,__bss,wb,32,3
.zerofill __DATA,__bss,wb2,32,3
.zerofill __DATA,__bss,big,32,3
.zerofill __DATA,__bss,sk,32,3
.zerofill __DATA,__bss,sk2,32,3
.zerofill __DATA,__bss,nv,48,3
.zerofill __DATA,__bss,cf,192,4
.zerofill __DATA,__bss,nk,320,4
.zerofill __DATA,__bss,tmp,8192,4
.zerofill __DATA,__bss,tmp2,8192,4
.zerofill __DATA,__bss,txt,4096,4
.zerofill __DATA,__bss,spans,1024,4
.zerofill __DATA,__bss,seedbuf,4096,4
.zerofill __DATA,__bss,rs,8,3
.zerofill __DATA,__bss,decoded,8,3

.text
.p2align 2
; unhex(x0 out, x1 hex digits, spaces allowed) -> x0 bytes
unhex:
    mov x9, x0
    mov w12, #0
    mov w13, #0
1:  ldrb w10, [x1], #1
    cbz w10, 9f
    cmp w10, #' '
    b.eq 1b
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 2f
    sub w11, w10, #'a' - 10
2:  orr w12, w11, w12, lsl #4
    eor w13, w13, #1
    cbnz w13, 1b
    strb w12, [x9], #1
    mov w12, #0
    b 1b
9:  sub x0, x9, x0
    ret

; hexis(x0 bytes, x1 len, x2 hex) -> x0 1 when equal
hexis:
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    ADR x0, tmp2
    mov x1, x2
    bl unhex
    ldp x9, x2, [sp, #16]
    cmp x0, x2
    b.ne 8f
    mov x0, x9
    ADR x1, tmp2
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #32
    ret
; place(x0 bytes, x1 len): copies them right before the guard page and opens rb over them
place:
    stp x29, x30, [sp, #-32]!
    ADR x9, guard_end
    ldr x9, [x9]
    sub x9, x9, x1
    stp x9, x1, [sp, #16]
    mov x2, x1
    mov x1, x0
    mov x0, x9
    bl _memcpy
    ADR x0, rb
    ldp x1, x2, [sp, #16]
    CKCALL _nb_init
    ldp x29, x30, [sp], #32
    ret
; rhex(x0 hex): rb over those bytes
rhex:
    stp x29, x30, [sp, #-16]!
    mov x1, x0
    ADR x0, tmp
    bl unhex
    mov x1, x0
    ADR x0, tmp
    bl place
    ldp x29, x30, [sp], #16
    ret
; wbis(x0 hex) -> 1 when wb holds exactly that; empties it
wbis:
    stp x29, x30, [sp, #-16]!
    mov x2, x0
    ADR x9, wb
    ldp x0, x1, [x9]
    bl hexis
    ADR x9, wb
    str xzr, [x9, #WB_LEN]
    ldp x29, x30, [sp], #16
    ret
.macro HEXIS name, idx, sym, off, len, hex
    ADR x0, \sym
    add x0, x0, #\off
    mov x1, #\len
    CSTR x2, "\hex"
    bl hexis
    CHECK "\name", \idx
.endm
.macro STRIS name, idx, sym, off, text
    ADR x0, \sym
    add x0, x0, #\off
    CSTR x1, "\text"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "\name", \idx
.endm
; One read of f from hex: the value must be want (64 bits, or 32 with w) and the packet finished cleanly
.macro RD f, hex, want, w=0
    CSTR x0, "\hex"
    bl rhex
    ADR x0, rb
    CKCALL \f
    MOV64 x9, \want
.if \w
    cmp w0, w9
.else
    cmp x0, x9
.endif
    cset w19, eq
    ADR x0, rb
    CKCALL _nb_done
    cmp w0, #0
    csel w0, w19, wzr, eq
    CHECK "\f \hex", #0
.endm
; The read of f from hex must fail
.macro RDBAD f, hex, a1=0, a2=0, a3=0
    CSTR x0, "\hex"
    bl rhex
    ADR x0, rb
    mov x1, #\a1
    ADR x2, tmp2
    mov x3, #\a3
    CKCALL \f
    ADR x0, rb
    CKCALL _nb_done
    cmn w0, #1
    cset x0, eq
    CHECK "\f must fail: \hex", #0
.endm
.macro WR f, val, hex
    ADR x0, wb
    MOV64 x1, \val
    CKCALL \f
    CSTR x0, "\hex"
    bl wbis
    CHECK "\f \hex", #0
.endm

FN _main
    ENTER
    mov x0, #0
    MOV32 x1, DATA_BYTES + 16384
    mov w2, #3
    mov w3, #0x1002
    mov w4, #-1
    mov x5, #0
    bl _mmap
    mov x19, x0
    MOV32 x9, DATA_BYTES
    add x19, x19, x9
    ADR x9, guard_end
    str x19, [x9]
    mov x0, x19
    mov x1, #16384
    mov w2, #0
    bl _mprotect
    bl crypto
    bl wire
    bl nbttest
    bl items
    bl text
    bl fuzz
    CSTR x0, "netbuf"
    bl _t_done
    LEAVE

; ---------------------------------------------------------------- netcrypt.s
crypto:
    ENTER 64
    ; FIPS-197 appendix C.1
    ADR x0, tmp
    CSTR x1, "000102030405060708090a0b0c0d0e0f 00112233445566778899aabbccddeeff"
    bl unhex
    ADR x0, cf
    ADR x1, tmp
    mov x2, x1
    CKCALL _nc_cfb8_init
    ADR x0, cf
    ADR x1, txt
    ADR x2, tmp
    add x2, x2, #16
    CKCALL _nc_aes_block
    HEXIS "aes", #0, txt, 0, 16, "69c4e0d86a7b0430d8cdb78070b4c55a"
    ; SP 800-38A F.3.7 CFB8, whole and in two parts, both ways
    mov w20, #0
1:  ADR x0, tmp
    CSTR x1, "2b7e151628aed2a6abf7158809cf4f3c 000102030405060708090a0b0c0d0e0f 6bc1bee22e409f96e93d7e117393172aae2d"
    bl unhex
    ADR x0, cf
    ADR x1, tmp
    add x2, x1, #16
    CKCALL _nc_cfb8_init
    ADR x0, cf
    ADR x1, tmp
    add x1, x1, #32
    mov x2, x20
    CKCALL _nc_cfb8_enc
    ADR x0, cf
    ADR x1, tmp
    add x1, x1, #32
    add x1, x1, x20
    mov x2, #18
    sub x2, x2, x20
    CKCALL _nc_cfb8_enc
    HEXIS "cfb8 enc", x20, tmp, 32, 18, "3b79424c9c0dd436bace9e0ed4586a4f32b9"
    ADR x0, cf
    ADR x1, tmp
    add x2, x1, #16
    CKCALL _nc_cfb8_init
    ADR x0, cf
    ADR x1, tmp
    add x1, x1, #32
    mov x2, x20
    CKCALL _nc_cfb8_dec
    ADR x0, cf
    ADR x1, tmp
    add x1, x1, #32
    add x1, x1, x20
    mov x2, #18
    sub x2, x2, x20
    CKCALL _nc_cfb8_dec
    HEXIS "cfb8 dec", x20, tmp, 32, 18, "6bc1bee22e409f96e93d7e117393172aae2d"
    add w20, w20, #1
    cmp w20, #18
    b.ls 1b
    ; a long stream decrypted in pieces of growing length, against the byte-wise encryption
    ADR x0, tmp
    mov x1, #4000
    CKCALL _nc_random
    ADR x0, txt
    ADR x1, tmp
    mov x2, #4000
    bl _memcpy
    ADR x0, cf
    ADR x1, seedbuf
    mov x2, x1
    CKCALL _nc_cfb8_init
    ADR x0, cf
    ADR x1, txt
    mov x2, #4000
    CKCALL _nc_cfb8_enc
    ADR x0, cf
    ADR x1, seedbuf
    mov x2, x1
    CKCALL _nc_cfb8_init
    mov x20, #0
    mov x21, #1
2:  mov x22, #4000
    sub x22, x22, x20
    cmp x22, x21
    csel x22, x22, x21, lo
    ADR x0, cf
    ADR x1, txt
    add x1, x1, x20
    mov x2, x22
    CKCALL _nc_cfb8_dec
    add x20, x20, x22
    add x21, x21, #1
    cmp x20, #4000
    b.lo 2b
    ADR x0, tmp
    ADR x1, txt
    mov x2, #4000
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "cfb8 stream", #0
    ; X25519: RFC 7748 section 6.1 (Bob's keys and Alice's public key) and the 1000 rounds of 5.2
    ADR x0, tmp
    CSTR x1, "5dab087e624a8a4b79e17f8b83800ee6 6f3bb1292618b6fd1c2f8b27ff88e0eb 8520f0098930a754748b7ddcb43ef75a 0dbf3a0d26381af4eba4a98eaa9b4e6a"
    bl unhex
    ADR x0, txt
    ADR x1, tmp
    CKCALL _nc_x25519_base
    HEXIS "x25519 b", #0, txt, 0, 32, "de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f"
    ADR x19, txt
    movi v0.2d, #0
    stp q0, q0, [x19]
    stp q0, q0, [x19, #32]
    mov w9, #9
    strb w9, [x19]                  ; k
    strb w9, [x19, #32]             ; u
    mov w20, #1000
21: add x0, x19, #64
    mov x1, x19
    add x2, x19, #32
    CKCALL _nc_x25519
    ldp q0, q1, [x19]
    ldp q2, q3, [x19, #64]
    stp q0, q1, [x19, #32]
    stp q2, q3, [x19]
    subs w20, w20, #1
    b.ne 21b
    HEXIS "x25519 1000", #0, txt, 0, 32, "684cf59ba83309552800ef566f2f4d3c1c3887c49360e3875f2eb94d99532c51"
    ADR x0, seedbuf
    ADR x1, tmp
    add x2, x1, #32
    CKCALL _nc_x25519
    cmp w0, #0
    cset x0, eq
    CHECK "x25519 status", #0
    HEXIS "x25519 shared", #0, seedbuf, 0, 32, "4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742"
    ADR x0, seedbuf
    ADR x1, tmp
    ADR x2, spans                   ; the zero point gives the zero secret
    CKCALL _nc_x25519
    cmn w0, #1
    cset x0, eq
    CHECK "x25519 zero", #0
    ; X.509 wrapping
    ADR x0, txt
    ADR x1, tmp
    CKCALL _nc_spki
    HEXIS "spki", #0, txt, 0, 16, "302a300506032b656e0321005dab087e"
    ADR x0, txt
    mov x1, #44
    CKCALL _nc_spki_key
    ADR x9, txt
    add x9, x9, #12
    cmp x0, x9
    cset x0, eq
    CHECK "spki key", #0
    ADR x0, txt
    mov x1, #45
    CKCALL _nc_spki_key
    cmp x0, #0
    cset x0, eq
    CHECK "spki key", #1
    ADR x0, txt
    strb wzr, [x0, #8]
    mov x1, #44
    CKCALL _nc_spki_key
    cmp x0, #0
    cset x0, eq
    CHECK "spki key", #2
    ; SHA-1 as a signed number
.macro SHASH text, want
    ADR x0, txt
    CSTR x1, "\text"
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov x5, #0
    CKCALL _nc_server_hash
    STRIS "server hash \text", #0, txt, 0, "\want"
.endm
    SHASH "Notch", "4ed1f46bbe04bc756bcb17c0c7ce3e4632f06a48"
    SHASH "jeb_", "-7c9d5b0044c130109a5d7b5fb5c317c02b4e28c1"
    SHASH "simon", "88e16a1019277b15d58faf0541e11910eb756f6"
.macro JHEX hex, want
    ADR x0, tmp
    CSTR x1, "\hex"
    bl unhex
    mov x2, x0
    ADR x0, txt
    ADR x1, tmp
    CKCALL _nc_java_hex
    STRIS "java hex \hex", #0, txt, 0, "\want"
.endm
    JHEX "00000000", "0"
    JHEX "ffff", "-1"
    JHEX "8000", "-8000"
.macro B32 hex, want
    ADR x0, tmp
    CSTR x1, "\hex"
    bl unhex
    mov x2, x0
    ADR x0, txt
    ADR x1, tmp
    CKCALL _nc_base32hex
    STRIS "base32 \hex", #0, txt, 0, "\want"
.endm
    B32 "00", "00======"
    B32 "ff", "VS======"
    B32 "deadbeef", "RQMRTRO="
    ADR x0, tmp
    CSTR x1, "010203"
    bl unhex
    mov x1, x0
    ADR x0, tmp
    CKCALL _nc_array_hash
    MOV32 w9, 30817
    cmp w0, w9
    cset x0, eq
    CHECK "array hash", #0
    ADR x0, txt
    CSTR x1, "Notch"
    CKCALL _nc_offline_uuid
    HEXIS "offline uuid", #0, txt, 0, 16, "b50ad385829d3141a2167e7d7539ba7f"
    ; the whole key schedule (crypto/session.rs)
    ADR x19, nk
    ADR x20, seedbuf
    mov w9, #0
3:  add w10, w9, #1
    cmp w9, #32
    b.hs 4f
    strb w10, [x19, x9]
4:  add w10, w9, #0x10
    strb w10, [x20, x9]
    add x11, x20, #64
    add w10, w9, #0x40
    strb w10, [x11, x9]
    add w9, w9, #1
    cmp w9, #44
    b.lo 3b
    MOV32 w9, 123456789
    str x9, [x19, #NK_SALT]
    MOV32 w9, 1073742173
    mov w10, #1
    stp w9, w10, [x19, #NK_PROTO]
    CSTR x9, "server"
    mov x10, #6
    stp x9, x10, [x19, #NK_ANAME]
    CSTR x9, "Alex"
    mov x10, #4
    stp x9, x10, [x19, #NK_BNAME]
    mov x10, #44
    stp x20, x10, [x19, #NK_AKEY]
    add x9, x20, #64
    stp x9, x10, [x19, #NK_BKEY]
    mov x0, x19
    CKCALL _nc_session
    cmp w0, #0
    cset x0, eq
    CHECK "session", #0
    HEXIS "session a2b", #0, nk, NK_A2B, 16, "6095599a770125b0815b9b8b799fbcbf"
    HEXIS "session b2a", #0, nk, NK_B2A, 16, "e032dc68584fee7c7b9395930ee3e351"
    HEXIS "session digest", #0, nk, NK_DIGEST, 32, "f0788caa9230631548d67f84a55c5a36eac75d50e6ce7c875321b3c55a8bc51e"
    HEXIS "session iv in", #0, nk, NK_IVIN, 16, "4388173110e3cc8b127be6d42b6b3bed"
    HEXIS "session iv out", #0, nk, NK_IVOUT, 16, "21e2d3f0a0122a94109a59313b3e6308"
    STRIS "session join", #0, nk, NK_JOIN, "AMBULR54170K0MLFK44LAIT6N43SVSVA0T41S5U8"
    LEAVE

; ---------------------------------------------------------------- plain wire types
wire:
    ENTER 64
    ADR x0, wb
    CKCALL _nw_init
    RD _nb_varint, "ddc701", 25565, 1
    RD _nb_varint, "ffff7f", 2097151, 1
    RD _nb_varint, "ffffffff0f", 0xffffffff, 1
    RD _nb_varint, "8080808008", 0x80000000, 1
    RD _nb_varint, "8000", 0, 1
    RD _nb_varlong, "ffffffffffffffffff01", 0xffffffffffffffff
    RD _nb_varlong, "80808080808080808001", 0x8000000000000000
    RD _nb_u8, "ff", 255
    RD _nb_i8, "ff", 0xffffffff
    RD _nb_u16, "8001", 0x8001
    RD _nb_i16, "8001", 0xffff8001
    RD _nb_i32, "80000001", 0x80000001
    RD _nb_i64, "8000000000000001", 0x8000000000000001
    RD _nb_bool, "02", 1
    RDBAD _nb_varint, "ffffffffffff"
    RDBAD _nb_varint, "ffff"
    RDBAD _nb_varlong, "ffffffffffffffffffffff"
    RDBAD _nb_i64, "00000000000000"
    RDBAD _nb_i32, "000000"
    RDBAD _nb_u8, ""
    RDBAD _nb_u8, "0000"
    RDBAD _nb_count, "05", 4
    RDBAD _nb_count, "ffffffff0f", 4
    RDBAD _nb_list, "0500"
    WR _nw_varint, 25565, "ddc701"
    WR _nw_varint, 2097151, "ffff7f"
    WR _nw_varint, 0xffffffff, "ffffffff0f"
    WR _nw_varint, 0x80000000, "8080808008"
    WR _nw_varlong, 0xffffffffffffffff, "ffffffffffffffffff01"
    WR _nw_varlong, 0x8000000000000000, "80808080808080808001"
    WR _nw_u16, 0x1234, "1234"
    WR _nw_i32, 0x12345678, "12345678"
    WR _nw_i64, 0x123456789abcdef0, "123456789abcdef0"
    WR _nw_bool, 1, "01"
    ; angles
.macro ANG deg, hex
    ADR x0, wb
    MOV64 x9, \deg
    ucvtf s0, w9
.ifnb \hex
    CKCALL _nw_angle
    CSTR x0, "\hex"
    bl wbis
    CHECK "angle \deg", #0
.endif
.endm
    ANG 90, "40"
    ANG 180, "80"
    ADR x0, wb
    fmov s0, #-1.0
    mov w9, #90
    ucvtf s1, w9
    fmul s0, s0, s1
    CKCALL _nw_angle
    CSTR x0, "c0"
    bl wbis
    CHECK "angle -90", #0
    CSTR x0, "40"
    bl rhex
    ADR x0, rb
    CKCALL _nb_angle
    mov w9, #90
    ucvtf s1, w9
    fcmp s0, s1
    cset x0, eq
    CHECK "angle read", #0
    ; positions
    ADR x0, wb
    ADR x1, p123
    CKCALL _nw_pos
    CSTR x0, "0000004000003002"
    bl wbis
    CHECK "pos pack", #0
.macro RTRIP n, w, r, table, count, bytes
    mov w20, #0
1:  ADR x21, \table
    mov w9, #\bytes
    umaddl x21, w20, w9, x21
    ADR x0, wb
    mov x1, x21
    CKCALL \w
    ADR x9, wb
    ldp x0, x1, [x9]
    str xzr, [x9, #WB_LEN]
    bl place
    ADR x0, rb
    mov x1, sp
    CKCALL \r
    mov x0, sp
    mov x1, x21
    mov x2, #\bytes
    bl _memcmp
    mov w22, w0
    ADR x0, rb
    CKCALL _nb_done
    orr w0, w0, w22
    cmp w0, #0
    cset x0, eq
    CHECK "\n", x20
    add w20, w20, #1
    cmp w20, #\count
    b.lo 1b
.endm
    RTRIP "pos", _nw_pos, _nb_pos, positions, 4, 12
    RTRIP "sectionpos", _nw_sectionpos, _nb_sectionpos, sections, 2, 12
    RTRIP "chunkpos", _nw_chunkpos, _nb_chunkpos, chunkpos, 1, 8
    RTRIP "uuid", _nw_uuid, _nb_uuid, uuids, 1, 16
    ; bit set: bits 3 and 9
    ADR x0, wb
    ADR x1, bits
    mov x2, #5
    CKCALL _nw_bitset
    CSTR x0, "020802"
    bl wbis
    CHECK "bitset", #0
    ADR x19, bits
.macro BIT i, want
    mov x0, x19
    mov x1, #2
    mov w2, #\i
    CKCALL _nb_bit
    cmp w0, #\want
    cset x0, eq
    CHECK "bit", #\i
.endm
    BIT 3, 1
    BIT 9, 1
    BIT 4, 0
    BIT 100, 0
    ; LpVec3
    mov w20, #0
2:  ADR x21, lpvecs
    mov w9, #32
    umaddl x21, w20, w9, x21        ; x, y, z, scale
    ADR x0, wb
    mov x1, x21
    CKCALL _nw_lpvec3
    ADR x9, wb
    ldp x0, x1, [x9]
    str xzr, [x9, #WB_LEN]
    bl place
    ADR x0, rb
    mov x1, sp
    CKCALL _nb_lpvec3
    ADR x0, rb
    CKCALL _nb_done
    mov w22, w0
    ldr d3, [x21, #24]
    MOV64 x9, 32766
    ucvtf d4, x9
    fdiv d3, d3, d4
    fmov d5, #1.0
    MOV64 x9, 0x3f847ae147ae147b    ; 0.01
    fmov d6, x9
    fadd d5, d5, d6
    fmul d3, d3, d5
    mov w10, #0
3:  ldr d0, [sp, x10, lsl #3]
    ldr d1, [x21, x10, lsl #3]
    fabd d0, d0, d1
    fcmp d0, d3
    csinc w22, w22, wzr, ls
    add w10, w10, #1
    cmp w10, #3
    b.lo 3b
    cmp w22, #0
    cset x0, eq
    CHECK "lpvec3", x20
    add w20, w20, #1
    cmp w20, #5
    b.lo 2b
    ADR x0, wb
    ADR x1, lptiny
    CKCALL _nw_lpvec3
    CSTR x0, "00"
    bl wbis
    CHECK "lpvec3 zero", #0
    ; strings
    ADR x0, wb
    ADR x1, hello
    CKCALL _nw_str
    CSTR x0, "0668c3a96c6c6f"
    bl wbis
    CHECK "str", #0
.macro STRRD hex, max, want
    CSTR x0, "\hex"
    bl rhex
    ADR x0, rb
    mov w1, #\max
    ADR x2, txt
    mov x3, #4096
    CKCALL _nb_str_copy
    mov x2, x0
    ADR x0, txt
    mov x1, x2
    CSTR x2, "\want"
    bl hexis
    mov w19, w0
    ADR x0, rb
    CKCALL _nb_done
    cmp w0, #0
    csel w0, w19, wzr, eq
    CHECK "string \hex", #\max
.endm
    STRRD "0668c3a96c6c6f", 5, "68c3a96c6c6f"
    STRRD "20f09f9880f09f9880f09f9880f09f9880f09f9880f09f9880f09f9880f09f9880", 16, "f09f9880f09f9880f09f9880f09f9880f09f9880f09f9880f09f9880f09f9880"
    STRRD "03eda080", 1, "efbfbd"
    STRRD "01ff", 1, "efbfbd"
    STRRD "02eda0", 1, "efbfbd"
    STRRD "03e08080", 3, "efbfbdefbfbdefbfbd"
    STRRD "03e28241", 2, "efbfbd41"
    STRRD "03f09f98", 1, "efbfbd"
    RDBAD _nb_str, "20f09f9880f09f9880f09f9880f09f9880f09f9880f09f9880f09f9880f09f9880", 15
    RDBAD _nb_str, "02ffff", 1
    RDBAD _nb_str, "0761616161616161", 1
    RDBAD _nb_str, "056161", 16
    ; copies are cut at a character, never inside one
    ADR x0, txt
    mov x1, #5
    ADR x2, hello
    add x2, x2, #0
    mov x3, #6
    CKCALL _nb_utf8
    cmp x0, #4
    cset x0, eq
    CHECK "utf8 cut", #0
    ADR x0, txt
    mov x1, #3
    ADR x2, hello
    mov x3, #6
    CKCALL _nb_utf8
    cmp x0, #1
    cset x0, eq
    CHECK "utf8 cut", #1
    ; identifiers
.macro IDENT hex, want
    CSTR x0, "\hex"
    bl rhex
    ADR x0, rb
    ADR x1, txt
    mov x2, #64
    CKCALL _nb_ident
    STRIS "ident \hex", #0, txt, 0, "\want"
.endm
    IDENT "0573746f6e65", "minecraft:stone"
    IDENT "05613a622f63", "a:b/c"
    IDENT "04 613a2d2e", "a:-."
    IDENT "04 615f3a5f", "a_:_"
    ; horizon-core/src/identifier.rs only_the_namespace_dot_dot_is_refused
    IDENT "032e3a78", ".:x"
    IDENT "052e2e2e3a78", "...:x"
    IDENT "052e2e613a78", "..a:x"
    IDENT "05612e2e3a78", "a..:x"
    IDENT "04613a2e2e", "a:.."
    IDENT "022e2e", "minecraft:.."
    IDENT "033a2e2e", "minecraft:.."
.macro BADID hex
    CSTR x0, "\hex"
    bl rhex
    ADR x0, rb
    ADR x1, txt
    mov x2, #64
    CKCALL _nb_ident
    ADR x0, rb
    CKCALL _nb_done
    cmn w0, #1
    cset x0, eq
    CHECK "bad ident \hex", #0
.endm
    BADID "0141"
    BADID "042e2e3a78"
    BADID "032e2e3a"
    BADID "03612f3a"
    BADID "03613a20"
    BADID "05613a623a63"
    ; optional VarInt
    CSTR x0, "00"
    bl rhex
    ADR x0, rb
    mov x1, sp
    CKCALL _nb_optvarint
    cmp w0, #0
    cset x0, eq
    CHECK "optvarint", #1
    CSTR x0, "06"
    bl rhex
    ADR x0, rb
    mov x1, sp
    CKCALL _nb_optvarint
    ldr w9, [sp]
    cmp w0, #1
    ccmp w9, #5, #0, eq
    cset x0, eq
    CHECK "optvarint", #0
    ADR x0, wb
    mov w1, #5
    mov w2, #1
    CKCALL _nw_optvarint
    ADR x0, wb
    mov w1, #5
    mov w2, #0
    CKCALL _nw_optvarint
    CSTR x0, "0600"
    bl wbis
    CHECK "optvarint write", #0
    LEAVE
.section __TEXT,__const
.p2align 3
p123: .long 1, 2, 3
positions: .long 1, 2, 3, -1, -64, -1, 33554431, 2047, -33554432, 123, -2048, -456
sections: .long -5, -4, 1000, 2097151, -524288, -2097152
.p2align 3
chunkpos: .long -7, 12
uuids: .quad 0xb50ad385829d3141, 0xa2167e7d7539ba7f
lpvecs: .double 0.0, 0.0, 0.0, 1.0
    .double 0.1, -0.2, 0.3, 1.0
    .double 1.5, -3.25, 0.0, 4.0
    .double 12.0, 0.0, -40.5, 41.0
    .double 0.0, -3.92, 0.0, 4.0
lptiny: .double 0.0, 1.0e-9, 0.0
bits: .byte 8, 2, 0, 0, 0
hello: .byte 'h', 0xc3, 0xa9, 'l', 'l', 'o', 0
.text
.p2align 2

; ---------------------------------------------------------------- NBT limits
; nbtcase(x0 the head as hex, x1 zero bytes after it, w2 trusted) -> 0 taken, -1 refused
nbtcase:
    ENTER 16
    mov x20, x1
    mov w21, w2
    ADR x9, big
    str xzr, [x9, #WB_LEN]
    mov x1, x0
    ADR x0, tmp
    bl unhex
    mov x2, x0
    ADR x0, big
    ADR x1, tmp
    bl _nw_bytes
    ADR x0, big
    mov x1, x20
    bl _nw_room
    mov x1, x20
    bl _bzero
    ADR x9, big
    ldp x1, x2, [x9]
    ADR x0, rb
    bl _nb_init
    ADR x0, rb
    ADR x1, nv
    cbnz w21, 1f
    CKCALL _nb_nbt
    b 2f
1:  CKCALL _nb_nbt_trusted
2:  ADR x0, rb
    bl _nb_done
    LEAVE
.macro NBTC hex, zeros, trusted, want
    CSTR x0, "\hex"
    MOV64 x1, \zeros
    mov w2, #\trusted
    bl nbtcase
    cmp w0, #0
    cset w0, eq
    cmp w0, #\want
    cset x0, eq
    CHECK "nbt \hex", #\trusted
.endm
nbttest:
    ENTER
    ADR x0, big
    bl _nw_init
    NBTC "090a00009d89", 40329, 0, 1    ; NbtAccounter charges each empty compound
    NBTC "090a00009d8a", 40330, 0, 0
    NBTC "090a00009d8a", 40330, 1, 1
    NBTC "07001fffe8", 2097128, 0, 1
    NBTC "07001fffe9", 2097129, 0, 0
    NBTC "07001fffe9", 2097129, 1, 1
    NBTC "09007fffffff", 0, 0, 0
    NBTC "09007fffffff", 0, 1, 0
    NBTC "00", 0, 0, 1
    NBTC "0d", 0, 0, 0
    ; 40 strings of 21845 three-byte characters
    ADR x9, big
    str xzr, [x9, #WB_LEN]
    ADR x0, big
    mov w1, #9
    bl _nw_u8
    ADR x0, big
    mov w1, #8
    bl _nw_u8
    ADR x0, big
    mov w1, #40
    bl _nw_i32
    mov w20, #40
1:  ADR x0, big
    mov w1, #65535
    bl _nw_u16
    ADR x0, big
    mov x1, #65535
    bl _nw_room
    mov w21, #21845
    MOV32 w9, 0x00adb8e4
2:  strh w9, [x0], #2
    lsr w10, w9, #16
    strb w10, [x0], #1
    subs w21, w21, #1
    b.ne 2b
    subs w20, w20, #1
    b.ne 1b
    ADR x9, big
    ldp x1, x2, [x9]
    ADR x0, rb
    bl _nb_init
    ADR x0, rb
    ADR x1, nv
    CKCALL _nb_nbt
    ADR x0, rb
    bl _nb_done
    cmp w0, #0
    cset x0, eq
    CHECK "nbt long strings", #0
    ; lists in lists: 500 are fine, 600 are not
    mov w22, #0
3:  ADR x9, big
    str xzr, [x9, #WB_LEN]
    ADR x0, big
    mov w1, #9
    bl _nw_u8
    mov w20, #499
    mov w9, #599
    cmp w22, #0
    csel w20, w20, w9, eq
4:  ADR x0, big
    mov w1, #9
    bl _nw_u8
    ADR x0, big
    mov w1, #1
    bl _nw_i32
    subs w20, w20, #1
    b.ne 4b
    ADR x0, big
    mov w1, #0
    bl _nw_u8
    ADR x0, big
    mov w1, #0
    bl _nw_i32
    ADR x9, big
    ldp x1, x2, [x9]
    ADR x0, rb
    bl _nb_init
    ADR x0, rb
    ADR x1, nv
    CKCALL _nb_nbt
    ADR x0, rb
    bl _nb_done
    cmp w0, w22
    cset x0, eq
    CHECK "nbt depth", x22
    mvn w22, w22
    cmn w22, #1
    b.eq 3b
    LEAVE

; ---------------------------------------------------------------- items
; Reads hex with codec f into sk, checks the packet is finished and the stack's item, count and damage
.macro SLOT f, hex, ret, item, count, damage
    CSTR x0, "\hex"
    bl rhex
    ADR x0, rb
    ADR x1, sk
    CKCALL \f
    mov w19, w0
    ADR x0, rb
    CKCALL _nb_done
    cmp w0, #0
    ccmp w19, #\ret, #0, eq
    ADR x9, sk
    ldp w10, w11, [x9]
    ldr w12, [x9, #SK_DAMAGE]
    mov w13, #\item
    ccmp w10, w13, #0, eq
    ccmp w11, #\count, #0, eq
    ccmp w12, #\damage, #0, eq
    cset x0, eq
    CHECK "\f \hex", #0
.endm
.macro WSLOT f, hex
    ADR x0, wb
    ADR x1, sk
    CKCALL \f
    CSTR x0, "\hex"
    bl wbis
    CHECK "\f \hex", #0
.endm
.macro HASHC name, comp, want, damage=0
    SLOT _nb_slot, "02 01 01 00 \comp", 1, 1, 2, \damage
    ADR x0, wb
    ADR x1, sk
    CKCALL _nw_hashed
    ADR x9, wb
    ldp x0, x1, [x9]
    bl place
    ADR x9, wb
    str xzr, [x9, #WB_LEN]
    ADR x0, rb
    mov x1, #5                      ; flag, item, count, one component, its type
    CKCALL _nb_bytes
    ldrb w19, [x0, #3]
    ADR x0, rb
    CKCALL _nb_i32
    MOV32 w9, \want
    cmp w0, w9
    ccmp w19, #1, #0, eq
    cset x0, eq
    CHECK "hash \name", #0
.endm
items:
    ENTER 32
    SLOT _nb_slot, "00", 0, 0, 0, 0
    WSLOT _nw_slot, "00"
    WSLOT _nw_hashed, "00"
    SLOT _nb_slot, "05 00 00 00", 0, 0, 0, 0
    SLOT _nb_slot, "05 00 01 00 01 10", 0, 0, 0, 0
    SLOT _nb_slot, "05 8a07 00 00", 1, 906, 5, 0
    WSLOT _nw_slot, "05 8a07 00 00"
    SLOT _nb_template, "8a07 05 00 00", 1, 906, 5, 0
    WSLOT _nw_template, "8a07 05 00 00"
    ; damage 5, max stack size 16, removed type 12 and 2; written back sorted by type
    SLOT _nb_slot, "01 07 02 02 03 05 01 10 0c 02", 1, 7, 1, 5
    WSLOT _nw_slot, "01 07 02 02 01 10 03 05 02 0c"
    WSLOT _nw_slot_delim, "01 07 02 02 01 01 10 03 01 05 02 0c"
    ADR x0, sk
    mov w1, #1
    ADR x2, rb
    CKCALL _nb_comp_find
    mov w19, w0
    ADR x0, rb
    CKCALL _nb_varint
    cmp w0, #16
    ccmp w19, #1, #0, eq
    cset x0, eq
    CHECK "comp find", #1
    ADR x0, sk
    mov w1, #12
    ADR x2, rb
    CKCALL _nb_comp_find
    cmn w0, #1
    cset x0, eq
    CHECK "comp find", #12
    ADR x0, sk
    mov w1, #4
    ADR x2, rb
    CKCALL _nb_comp_find
    cmp w0, #0
    cset x0, eq
    CHECK "comp find", #4
    ; the same stack in the creative form gives the same blob
    ADR x9, sk
    ldp q0, q1, [x9]
    ADR x9, sk2
    stp q0, q1, [x9]
    SLOT _nb_slot_delim, "01 07 02 02 01 01 10 03 01 05 02 0c", 1, 7, 1, 5
    ADR x9, sk
    ldr x9, [x9, #SK_COMP]
    ldr x9, [x9, #CM_HASH]
    ADR x10, sk2
    ldr x10, [x10, #SK_COMP]
    ldr x10, [x10, #CM_HASH]
    cmp x9, x10
    cset x0, eq
    CHECK "equal blobs", #0
    ; the blob is an NBT compound for nbt.s and save.s
    ADR x9, sk
    ldr x9, [x9, #SK_COMP]
    ldr w2, [x9, #CM_LEN]
    add x1, x9, #CM_BYTES
    ADR x0, nv
    CKCALL _nbtr_root
    CHECK "blob is NBT", #0
    ; can_break with lone surrogates in its text, as Java writes them
    SLOT _nb_slot, "01 01 01 00 0e 01 00 00 01 0a 08 0003eda080 0003edb080 00 00 00", 1, 1, 1, 0
    WSLOT _nw_slot, "01 01 01 00 0e 01 00 00 01 0a 08 0003eda080 0003edb080 00 00 00"
    SLOT _nb_slot, "01 01 01 00 0e 01 00 00 00 01 18 3fcccccd 01 01 01 01 00 00", 1, 1, 1, 0
    ; a potion with the 26.4.1 id 46 (item.rs)
    SLOT _nb_slot, "01 01 01 00 36 01 2e 00 00 00", 1, 1, 1, 0
    ; hashes (item/hash.rs, vanilla's values)
    HASHC "damage", "03 05", 645064431, 5
    HASHC "max_stack_size", "01 10", 1769065625
    HASHC "repair_cost", "13 03", -499649379
    HASHC "unbreakable", "04", -982207288
    HASHC "glint", "15 01", -1019818302
    HASHC "item_model", "0a 0f 6d696e6563726166743a737469636b", -1153337500
    ; damage hashes, type 42 does not, removed 12 stays
    SLOT _nb_slot, "02 01 02 01 03 05 2a 00 0c", 1, 1, 2, 5
    WSLOT _nw_hashed, "01 01 02 01 03 2672e6ef 01 0c"
.macro BADSLOT f, hex
    CSTR x0, "\hex"
    bl rhex
    ADR x0, rb
    ADR x1, sk
    CKCALL \f
    ADR x0, rb
    CKCALL _nb_done
    cmn w0, #1
    ADR x9, sk
    ldr x10, [x9]
    ldr x11, [x9, #SK_COMP]
    ccmp x10, #0, #0, eq
    ccmp x11, #0, #0, eq
    cset x0, eq
    CHECK "bad slot \hex", #0
.endm
    BADSLOT _nb_slot, "01 40 01 00 ffffff0f"
    BADSLOT _nb_slot, "01 01 01 00 7b 00"
    BADSLOT _nb_slot, "01 01 00 01 7b"
    BADSLOT _nb_slot, "01 01 ffffffff0f 00"
    BADSLOT _nb_slot, "01 01 ffffffff07 00"
    BADSLOT _nb_slot, "01 01 01 00 34 ffffffff07"
    BADSLOT _nb_slot, "01"
    LEAVE

; ---------------------------------------------------------------- text
; The language table of this test
FN _lang_get
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    ADR x20, lang
1:  ldr x1, [x20], #16
    cbz x1, 2f
    mov x0, x19
    bl _strcmp
    cbnz w0, 1b
    ldur x1, [x20, #-8]
2:  mov x0, x1
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.macro S text
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "\text"
    .section __DATA,__const
    .quad Ls\@
.endm
.section __DATA,__const
.p2align 3
lang:
    S "t.chat"
    S "<%s> %s"
    S "t.swap"
    S "%2$s by %1$s"
    S "t.pct"
    S "100%% sure"
    S "t.count"
    S "Replaced %s slot(s) on %s with %s"
    S "t.join"
    S "%s joined"
    S "t.twice"
    S "%1$s and %1$s"
    S "t.rev"
    S "%3$s%2$s%1$s"
    S "t.odd"
    S "%d|%5%|%1$d|%"
    S "t.bomb"
    S "%1$s%1$s%1$s%1$s%1$s%1$s%1$s%1$s"
    S "key.jump"
    S "Jump"
    .quad 0, 0
; JSON source, text, spans as "start+length:color/flags " in text form
texts:
    S "'plain'"
    S "plain"
    S "0+5:-1/0 "
    S "{'translate':'t.chat','with':['Steve','hi']}"
    S "<Steve> hi"
    S "0+10:-1/0 "
    S "{'translate':'t.swap','with':['Steve',{'text':'hi','color':'red','bold':true}]}"
    S "hi by Steve"
    S "0+2:16733525/1 2+9:-1/0 "
    S "{'translate':'t.pct'}"
    S "100% sure"
    S "0+9:-1/0 "
    S "{'translate':'t.count','with':[1,'Alex',{'translate':'none','fallback':'[Emerald]'}]}"
    S "Replaced 1 slot(s) on Alex with [Emerald]"
    S "0+41:-1/0 "
    S "{'translate':'t.join','with':[{'text':'Alex'}],'color':'yellow'}"
    S "Alex joined"
    S "0+11:16777045/0 "
    S "{'text':'a','extra':['b',{'text':'c','italic':true}],'color':'#00ff7F','underlined':1}"
    S "abc"
    S "0+2:65407/4 2+1:65407/6 "
    S "{'translate':'missing.key'}"
    S "missing.key"
    S "0+11:-1/0 "
    S "{'translate':'t.twice','with':['A']}"
    S "A and A"
    S "0+7:-1/0 "
    S "{'translate':'t.rev','with':['a','b','c']}"
    S "cba"
    S "0+3:-1/0 "
    S "{'translate':'t.odd','with':['x']}"
    S "%d|%5%||%"
    S "0+9:-1/0 "
    S "[{'text':'','color':'red'},'tail']"
    S "tail"
    S "0+4:16733525/0 "
    S "[[{'text':'','color':'red'}],'tail']"
    S "tail"
    S "0+4:-1/0 "
    S "{'keybind':'key.jump'}"
    S "Jump"
    S "0+4:-1/0 "
    S "{'keybind':'key.none'}"
    S "key.none"
    S "0+8:-1/0 "
    S "[1.5,-0.1,100000000000,true,'\\u00e9\\ud83d\\ude00\\ud800']"
    S "1.5-0.1100000000000true\303\251\360\237\230\200\357\277\275"
    S "0+32:-1/0 "
    S "{'text':'x','bold':true,'extra':[{'text':'y','bold':false},{'text':'z','color':'nope'}]}"
    S "xyz"
    S "0+1:-1/1 1+1:-1/0 2+1:-1/1 "
    .quad 0
badjson:
    S ""
    S "{"
    S "['a'"
    S "'a"
    S "{'a' 1}"
    S "['a',]"
    S "'\\u12g4'"
    S "1 2"
    S "tru"
    S "-"
    S "1e"
    S "'\\x'"
    .quad 0
.text
.p2align 2
; quoted(x0 text with ' for ") -> x0 tmp, x1 length
quoted:
    ADR x9, tmp
    mov x10, x9
1:  ldrb w11, [x0], #1
    cmp w11, #39
    mov w12, #34
    csel w11, w12, w11, eq
    strb w11, [x10], #1
    cbnz w11, 1b
    sub x1, x10, x9
    sub x1, x1, #1
    mov x0, x9
    ret
; tojson(x0 text): the value as NBT in nv; returns _nb_json_nbt's result
tojson:
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    bl quoted
    mov x2, x1
    mov x1, x0
    ADR x9, wb2
    str xzr, [x9, #WB_LEN]
    mov x0, x9
    CKCALL _nb_json_nbt
    mov w19, w0
    cbnz w0, 1f
    ADR x9, wb2
    ldp x1, x2, [x9]
    ADR x0, rb
    bl _nb_init
    ADR x0, rb
    ADR x1, nv
    CKCALL _nb_nbt_trusted
    ADR x0, rb
    bl _nb_done
    mov w19, w0
1:  mov w0, w19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
text:
    ENTER 48
    ADR x0, wb2
    bl _nw_init
    ADR x19, texts
    mov w20, #0
1:  ldr x0, [x19]
    cbz x0, 5f
    bl tojson
    cmp w0, #0
    cset x0, eq
    CHECK "json", x20
    ADR x0, txt
    mov x1, #256
    ADR x2, nv
    ADR x3, spans
    mov w4, #16
    CKCALL _nb_text
    mov w21, w1
    ADR x0, txt
    ldr x1, [x19, #8]
    bl _strcmp
    cbz w0, 11f
    str x20, [sp]
    ADR x9, txt
    str x9, [sp, #8]
    CSTR x0, "text %ld gave: %s\n"
    bl _printf
    mov w0, #1
11: cmp w0, #0
    cset x0, eq
    CHECK "text", x20
    ; the spans as text
    ADR x22, seedbuf
    strb wzr, [x22]
    mov w23, #0
2:  cmp w23, w21
    b.hs 3f
    ADR x9, spans
    add x9, x9, w23, uxtw #4
    ldp w10, w11, [x9]
    ldpsw x12, x13, [x9, #8]
    stp x10, x11, [sp]
    stp x12, x13, [sp, #16]
    mov x0, x22
    mov x1, #100
    CSTR x2, "%ld+%ld:%ld/%ld "
    bl _snprintf
    add x22, x22, w0, sxtw
    add w23, w23, #1
    b 2b
3:  ADR x0, seedbuf
    ldr x1, [x19, #16]
    bl _strcmp
    cbz w0, 31f
    str x20, [sp]
    ADR x9, seedbuf
    str x9, [sp, #8]
    CSTR x0, "text %ld spans: %s\n"
    bl _printf
    mov w0, #1
31: cmp w0, #0
    cset x0, eq
    CHECK "text spans", x20
    add x19, x19, #24
    add w20, w20, #1
    b 1b
5:  ADR x19, badjson
    mov w20, #0
6:  ldr x0, [x19], #8
    cbz x0, 7f
    bl tojson
    cmn w0, #1
    cset x0, eq
    CHECK "bad json", x20
    add w20, w20, #1
    b 6b
7:  ; a selector shows from NBT, not from JSON
    CSTR x0, "{'selector':'@a','extra':['!']}"
    bl tojson
    ADR x0, txt
    mov x1, #256
    ADR x2, nv
    mov x3, #0
    mov w4, #0
    CKCALL _nb_text
    STRIS "selector", #0, txt, 0, "@a!"
    ADR x0, txt
    mov x1, #256
    ADR x2, nv
    mov x3, #0
    mov w4, #0
    CKCALL _nb_text_json
    STRIS "selector", #1, txt, 0, "!"
    ; cut to fit
    CSTR x0, "'abc\\u00e9def'"
    bl tojson
    ADR x0, txt
    mov x1, #5
    ADR x2, nv
    ADR x3, spans
    mov w4, #1
    CKCALL _nb_text
    STRIS "text cut", #0, txt, 0, "abc"
    ; arguments that double 8 times a level, 20 levels deep: the work limit ends it
    ADR x22, seedbuf
    mov w20, #20
8:  mov x0, x22
    CSTR x1, "{'translate':'t.bomb','with':["
    bl _strcpy
    mov x0, x22
    bl _strlen
    add x22, x22, x0
    subs w20, w20, #1
    b.ne 8b
    mov w9, #'1'
    strb w9, [x22], #1
    mov w20, #20
9:  mov w9, #']'
    strb w9, [x22], #1
    mov w9, #'}'
    strb w9, [x22], #1
    subs w20, w20, #1
    b.ne 9b
    strb wzr, [x22]
    ADR x0, seedbuf
    bl tojson
    cmp w0, #0
    cset x0, eq
    CHECK "bomb", #0
    ADR x0, txt
    mov x1, #4096
    ADR x2, nv
    mov x3, #0
    mov w4, #0
    CKCALL _nb_text
    cmp x0, #4095
    cset x0, eq
    CHECK "bomb", #1
    LEAVE

; ---------------------------------------------------------------- random damage
; rnd -> x0: xorshift of Horizon's packet_robustness.rs. below(x0 n) -> 0..n-1
rnd:
    ADR x9, rs
    ldr x0, [x9]
    eor x0, x0, x0, lsl #13
    eor x0, x0, x0, lsr #7
    eor x0, x0, x0, lsl #17
    str x0, [x9]
    ret
below:
    stp x29, x30, [sp, #-16]!
    mov x10, x0
    bl rnd
    udiv x11, x0, x10
    msub x0, x11, x10, x0
    ldp x29, x30, [sp], #16
    ret
; noise(x0 out, x1 max) -> x0 the end: up to max random bytes; half of them small, so that structure forms
noise:
    ENTER
    mov x19, x0
    add x0, x1, #1
    bl below
    add x20, x19, x0
1:  cmp x19, x20
    b.hs 2f
    bl rnd
    tst x0, #0x100
    and w9, w0, #3
    csel w0, w0, w9, eq
    strb w0, [x19], #1
    b 1b
2:  mov x0, x20
    LEAVE
.macro SEED hex
    .section __TEXT,__cstring,cstring_literals
Lsd\@: .asciz "\hex"
    .section __DATA,__const
    .quad Lsd\@
.endm
.section __DATA,__const
.p2align 3
greedy:
    SEED "ffffffff0f"
    SEED "8080808008"
    SEED "ffffffff07"
    SEED "01ffffff07"
    SEED "00000000"
    SEED "0100"
    SEED "020000"
    SEED "7f00"
    SEED "080000000000000000"
.set NGREEDY, 9
seeds:                              ; well-formed packets to damage
    SEED "01 07 02 02 03 05 01 10 0c 02"
    SEED "01 07 02 02 01 01 10 03 01 05 02 0c"
    SEED "01 01 01 00 0e 01 00 00 01 0a 08 0003eda080 0003edb080 00 00 00"
    SEED "01 01 01 00 0e 01 00 00 00 01 18 3fcccccd 01 01 01 01 00 00"
    SEED "01 01 02 00 36 01 2e 00 00 00 34 02 05 01 00 00 06 01 01 00 03 07"
    SEED "0a 08 0004 74657874 0002 6869 09 0005 6578747261 0a 00000001 08 0000 0001 61 00 00"
    SEED "0a 08 0009 7472616e736c617465 0006 742e63686174 09 0004 77697468 08 00000002 0001 61 0001 62 00"
    SEED "09 0a 00000002 0a 0000 03 0000 00000005 00 00 08 0000 0001 61 00"
    SEED "09 03 00000003 00000001 00000002 00000003"
    SEED "7b2274657874223a2261222c226578747261223a5b312c747275652c6e756c6c2c22785c7530306539225d7d"
.set NSEEDS, 10
.text
.p2align 2

; decode: every decoder over the bytes in tmp, x0 = length, each against the guard page
decode:
    ENTER 80
    mov x20, x0
.macro CASEOF f
    ADR x0, tmp
    mov x1, x20
    bl place
    ADR x0, rb
    \f
.endm
.macro ITEM r, w
    CASEOF "ADR x1, sk"
    bl \r
    ADR x9, sk
    ldr x21, [x9, #SK_COMP]
    cbz w0, 5f
    ADR x9, decoded
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    ; what was read must survive its own body
    ADR x0, wb
    ADR x1, sk
    bl \w
    ADR x9, wb
    ldp x1, x2, [x9]
    str xzr, [x9, #WB_LEN]
    ADR x0, rb
    bl _nb_init
    ADR x0, rb
    ADR x1, sk2
    bl \r
    mov w22, w0
    ADR x0, rb
    bl _nb_done
    ADR x9, sk
    ADR x10, sk2
    ldp x11, x12, [x9]
    ldp x13, x14, [x10]
    cmp w0, #0
    ccmp w22, #1, #0, eq
    ccmp x11, x13, #0, eq
    ccmp x12, x14, #0, eq
    cset w22, eq
    ldr x23, [x10, #SK_COMP]
    cmp x21, #0
    cset w11, eq
    cmp x23, #0
    cset w12, eq
    cmp w11, w12
    csel w22, w22, wzr, eq
    cbz x21, 4f
    cbz x23, 4f
    ldr w11, [x21, #CM_LEN]
    ldr w12, [x23, #CM_LEN]
    ldr x13, [x21, #CM_HASH]
    ldr x14, [x23, #CM_HASH]
    cmp w11, w12
    ccmp x13, x14, #0, eq
    csel w22, w22, wzr, eq
4:  mov w0, w22
    CHECK "\r changed through its own body", #0
    mov x0, x23
    bl _free
    ADR x0, wb
    ADR x1, sk
    bl _nw_hashed
    ADR x9, wb
    str xzr, [x9, #WB_LEN]
5:  mov x0, x21
    bl _free
.endm
    ITEM _nb_slot, _nw_slot
    ITEM _nb_slot_delim, _nw_slot_delim
    ITEM _nb_template, _nw_template
    CASEOF "ADR x1, nv"
    bl _nb_nbt
    cbz w0, 6f
    ADR x9, decoded
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    ADR x0, txt
    mov x1, #64
    ADR x2, nv
    ADR x3, spans
    mov w4, #4
    bl _nb_text
    cmp x0, #64
    cset x0, lo
    CHECK "text length", #0
6:  CASEOF "mov x1, #0"
    bl _nb_nbt_trusted
    CASEOF "mov w1, #20"
    add x2, sp, #0
    bl _nb_str
    CASEOF "ADR x1, txt"
    mov x2, #40
    bl _nb_ident
    CASEOF "mov w1, #20"
    ADR x2, txt
    mov x3, #16
    bl _nb_str_copy
    CASEOF "mov x1, sp"
    bl _nb_lpvec3
    CASEOF "mov x1, sp"
    bl _nb_bitset
    CASEOF "mov x1, sp"
    bl _nb_longs
    CASEOF "mov w1, #100"
    mov x2, sp
    bl _nb_byte_array
    ADR x9, guard_end
    ldr x1, [x9]
    sub x1, x1, x20
    ADR x9, wb2
    str xzr, [x9, #WB_LEN]
    mov x0, x9
    mov x2, x20
    bl _nb_json_nbt
    cbnz w0, 7f
    ADR x9, wb2
    ldp x1, x2, [x9]
    ADR x0, rb
    bl _nb_init
    ADR x0, rb
    ADR x1, nv
    bl _nb_nbt_trusted
    ADR x0, rb
    bl _nb_done
    cmp w0, #0
    cset x0, eq
    CHECK "JSON made bad NBT", #0
    ADR x0, txt
    mov x1, #64
    ADR x2, nv
    ADR x3, spans
    mov w4, #4
    bl _nb_text_json
7:  LEAVE

fuzz:
    ENTER 16
    ADR x9, rs
    MOV64 x10, 0xdeadbeefcafe1234
    str x10, [x9]
    ; every cut of every seed
    mov w19, #0
1:  ADR x9, seeds
    ldr x1, [x9, w19, uxtw #3]
    ADR x0, seedbuf
    bl unhex
    mov x20, x0
2:  ADR x0, tmp
    ADR x1, seedbuf
    mov x2, x20
    bl _memcpy
    mov x0, x20
    bl decode
    subs x20, x20, #1
    b.pl 2b
    add w19, w19, #1
    cmp w19, #NSEEDS
    b.lo 1b
    ; damaged seeds: 1 to 4 bytes changed, removed or added
    MOV32 w19, FUZZ
3:  mov x0, #NSEEDS
    bl below
    ADR x9, seeds
    ldr x1, [x9, x0, lsl #3]
    ADR x0, tmp
    bl unhex
    mov x20, x0
    mov x0, #4
    bl below
    add w21, w0, #1
4:  cbz x20, 6f
    mov x0, x20
    bl below
    mov x22, x0
    bl rnd
    ubfx w10, w0, #8, #3
    cmp w10, #5
    ADR x9, tmp
    b.lo 5f
    b.eq 41f
    ; add a byte
    add x11, x9, x20
    add x12, x9, x22
40: cmp x11, x12
    b.ls 401f
    ldurb w13, [x11, #-1]
    strb w13, [x11]
    sub x11, x11, #1
    b 40b
401: add x20, x20, #1
    b 5f
41: ; remove one
    sub x20, x20, #1
    add x11, x9, x22
    add x12, x9, x20
42: cmp x11, x12
    b.hs 6f
    ldrb w13, [x11, #1]
    strb w13, [x11], #1
    b 42b
5:  strb w0, [x9, x22]
6:  subs w21, w21, #1
    b.ne 4b
    mov x0, x20
    bl decode
    subs w19, w19, #1
    b.ne 3b
    ; random bodies and greedy lengths
    MOV32 w19, FUZZ
7:  ADR x20, tmp
    mov x0, #2
    bl below
    cbz w0, 8f
    mov x0, #NGREEDY
    bl below
    ADR x9, greedy
    ldr x1, [x9, x0, lsl #3]
    mov x0, x20
    bl unhex
    add x20, x20, x0
8:  mov x0, x20
    mov x1, #64
    bl noise
    ADR x9, tmp
    sub x0, x0, x9
    bl decode
    subs w19, w19, #1
    b.ne 7b
    ; every component with random values
    MOV32 w19, FUZZ
9:  ADR x20, tmp
    mov w9, #0x0101
    movk w9, #0x0001, lsl #16
    str w9, [x20], #4
    mov w9, #123
    udiv w10, w19, w9
    msub w10, w10, w9, w19
    strb w10, [x20], #1
    mov x0, x20
    mov x1, #48
    bl noise
    ADR x9, tmp
    sub x0, x0, x9
    bl decode
    subs w19, w19, #1
    b.ne 9b
    ADR x9, decoded
    ldr x9, [x9]
    str x9, [sp]
    MOV32 w10, 3 * FUZZ
    str x10, [sp, #8]
    CSTR x0, "fuzz: %ld packets decoded in %ld rounds\n"
    bl _printf
    LEAVE
