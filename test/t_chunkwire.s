; chunkwire.s: the byte layouts of Horizon's own tests (crates/horizon-protocol/src/chunk.rs,
; chunk_batch.rs), hand-worked encodings, encode then decode, and 100,000 broken packets that end at an
; unmapped page.
.include "test.inc"
.set NS, 24
.set CWC_SIZE, 96
.zerofill __DATA,__bss,cb,96,3
.zerofill __DATA,__bss,g_states,NS*8192,4
.zerofill __DATA,__bss,g_biomes,NS*8192,4
.zerofill __DATA,__bss,g_sky,26*2048,4
.zerofill __DATA,__bss,g_blk,26*2048,4
.zerofill __DATA,__bss,g_skyhas,32,3     ; 1 per layer that came
.zerofill __DATA,__bss,g_blkhas,32,3
.zerofill __DATA,__bss,g_counts,NS*4,3
.zerofill __DATA,__bss,g_heights,512*8,3
.zerofill __DATA,__bss,g_be,64,3         ; x, y, z, type, len, how many
.zerofill __DATA,__bss,g_end,16,3        ; cx, cz, what, how many
.zerofill __DATA,__bss,g_blocks,64*16,3
.zerofill __DATA,__bss,g_nblocks,8,3
.zerofill __DATA,__bss,g_calls,8,3
.zerofill __DATA,__bss,s_states,NS*8192,4
.zerofill __DATA,__bss,s_biomes,NS*8192,4
.zerofill __DATA,__bss,s_light,26*2048,4
.zerofill __DATA,__bss,s_heights,512,4
.zerofill __DATA,__bss,p_states,NS*8,3
.zerofill __DATA,__bss,p_biomes,NS*8,3
.zerofill __DATA,__bss,p_sky,26*8,3
.zerofill __DATA,__bss,p_blk,26*8,3
.zerofill __DATA,__bss,s_counts,NS*4,3
.zerofill __DATA,__bss,hrec,32,3
.zerofill __DATA,__bss,cwe,96,3
.zerofill __DATA,__bss,batch,40,3
.zerofill __DATA,__bss,out,0x200000,4
.zerofill __DATA,__bss,seed,8,3
.zerofill __DATA,__bss,guard_end,8,3     ; first unmapped byte

.section __TEXT,__const
.p2align 3
; One chunk of two sections at (-3, 5). The first section is a_26_4_section_reads_a_biome_per_block's.
; Light: sky bit 3 = 0xF0 everywhere, block bit 1 empty (light_layers_follow_masks).
V_chunk:
    .byte 0xff,0xff,0xff,0xfd, 0,0,0,5
    .byte 1, 4, 5, 0,0,0,0,0,0,0,1, 0,0,0,0,0,0,0,2, 0,0,0,0,0,0,0,3, 0,0,0,0,0,0,0,4, 0,0,0,0,0,0,0,5
    .byte 0x92, 0x04                      ; 530 bytes: 10 + 512 + 8
    .byte 0,16,0,0, 0,1, 1,2,5,9
    .fill 256,1,0
    .fill 256,1,0xff
    .byte 0,0,0,0, 0,0, 0,3
    .byte 1, 0x3f, 0xff,0xc4, 2, 0        ; chunk_data_round_trips: 0x3f, y -60, type 2, no tag
    .byte 1,8, 0, 0, 1,2                  ; sky mask, block mask, empty sky, empty block
    .byte 1, 0x80,0x10
    .fill 2048,1,0xf0
    .byte 0
V_chunk_end:
.set V_CHUNK_LEN, V_chunk_end - V_chunk
V_sb: ; section (-1, -4, 2): state 9 at x 15 y 3 z 1; state 300 at 0,0,0
    .byte 0xff,0xff,0xfc,0,0,0x2f,0xff,0xfc
    .byte 2
    .byte 0x93,0xbe,0x02                  ; 9 << 12 | 15 << 8 | 1 << 4 | 3 = 0x9f13
    .byte 0x80,0x80,0x4b                  ; 300 << 12 = 0x12c000
V_sb_end:
.set V_sb_size, V_sb_end - V_sb
V_bu: ; BlockPos (1, 2, 3) = 1 << 38 | 3 << 12 | 2 (buf.rs block positions), state 25565
    .byte 0,0,0,0x40,0,0,0x30,2, 0xdd,0xc7,1
V_bu_end:
.set V_bu_size, V_bu_end - V_bu
V_fg: .byte 0,0,0,5, 0xff,0xff,0xff,0xfd  ; ChunkPos (-3, 5): z in the high half
V_nbt: ; {n:7b, l:[[I;1,2],[I;]], s:"hi", e:[], c:{d:1.0d}}
    .byte 10, 1,0,1,'n',7, 9,0,1,'l',11,0,0,0,2,0,0,0,2,0,0,0,1,0,0,0,2,0,0,0,0
    .byte 8,0,1,'s',0,2,'h','i', 9,0,1,'e',0,0,0,0,0, 10,0,1,'c',6,0,1,'d',0x3f,0xf0,0,0,0,0,0,0,0, 0
V_nbt_end:
.set V_nbt_size, V_nbt_end - V_nbt
.text

; ---------------------------------------------------------------- callbacks that record
c_begin:
    mov w0, #0
    ret
c_drop:
    mov w0, #1
    ret
.macro COUNTED
    ADR x9, g_calls
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
.endm
; w1 index, x2 -> 8192 bytes into \to
.macro KEEP to
    ADR x9, \to
    ubfiz x16, x1, #13, #32
    add x9, x9, x16
    mov x10, #0
88: ldp q0, q1, [x2], #32
    stp q0, q1, [x9], #32
    add x10, x10, #32
    cmp x10, #8192
    b.lo 88b
.endm
c_section:
    COUNTED
    ADR x9, g_counts
    add x9, x9, w1, uxtw #2
    strh w3, [x9]
    strh w4, [x9, #2]
    KEEP g_states
    ret
c_biome:
    COUNTED
    KEEP g_biomes
    ret
c_light:
    COUNTED
    add w1, w1, #1
    mov w11, #1
    cbz x2, 2f
    ADR x9, g_skyhas
    strb w11, [x9, w1, uxtw]
    ADR x9, g_sky
    ubfiz x16, x1, #11, #32
    add x9, x9, x16
    mov w10, #64
1:  ldp q0, q1, [x2], #32
    stp q0, q1, [x9], #32
    subs w10, w10, #1
    b.ne 1b
2:  cbz x3, 4f
    ADR x9, g_blkhas
    strb w11, [x9, w1, uxtw]
    ADR x9, g_blk
    ubfiz x16, x1, #11, #32
    add x9, x9, x16
    mov w10, #64
3:  ldp q0, q1, [x3], #32
    stp q0, q1, [x9], #32
    subs w10, w10, #1
    b.ne 3b
4:  ret
c_height:
    COUNTED
    and w1, w1, #7
    ADR x9, g_heights
    ubfiz x16, x1, #9, #32
    add x9, x9, x16
    mov w10, #16
1:  ldp q0, q1, [x2], #32
    stp q0, q1, [x9], #32
    subs w10, w10, #1
    b.ne 1b
    ret
c_be:
    COUNTED
    ADR x9, g_be
    stp w1, w2, [x9]
    stp w3, w4, [x9, #8]
    str x6, [x9, #16]
    ldr x10, [x9, #24]
    add x10, x10, #1
    str x10, [x9, #24]
    ldrb w10, [x5]                  ; must be readable
    ret
c_end:
    COUNTED
    ADR x9, g_end
    stp w1, w2, [x9]
    ldr w10, [x9, #12]
    add w10, w10, #1
    stp w3, w10, [x9, #8]
    ret
c_block:
    COUNTED
    ADR x9, g_nblocks
    ldr x10, [x9]
    add x11, x10, #1
    str x11, [x9]
    and x10, x10, #63
    ADR x9, g_blocks
    add x9, x9, x10, lsl #4
    stp w1, w2, [x9]
    stp w3, w4, [x9, #8]
    ret
c_forget:
    COUNTED
    ADR x9, g_end
    stp w1, w2, [x9]
    ret

; w0 = 1 when s0's bits are w1
.macro EQ32 r, v
    MOV32 w9, \v
    cmp \r, w9
    cset w0, eq
.endm
rnd: ; -> x0, a 64-bit LCG with the high half folded in. Clobbers x9, x10
    ADR x9, seed
    ldr x0, [x9]
    MOV64 x10, 6364136223846793005
    mul x0, x0, x10
    MOV64 x10, 1442695040888963407
    add x0, x0, x10
    str x0, [x9]
    eor x0, x0, x0, lsr #32
    ret
; w0 number of sections
set_cb:
    ADR x9, cb
    ADR x10, c_begin
    str x10, [x9, #8]
    ADR x10, c_section
    str x10, [x9, #16]
    ADR x10, c_biome
    str x10, [x9, #24]
    ADR x10, c_light
    str x10, [x9, #32]
    ADR x10, c_height
    str x10, [x9, #40]
    ADR x10, c_be
    str x10, [x9, #48]
    ADR x10, c_end
    str x10, [x9, #56]
    ADR x10, c_block
    str x10, [x9, #64]
    ADR x10, c_forget
    str x10, [x9, #72]
    mov w10, #0x10000               ; 16 bits, as in Horizon's tests
    mov w11, #65                    ; 7 bits
    stp w10, w11, [x9, #80]
    str w0, [x9, #88]
    ret

FN _main
    ENTER 64
    bl t_vectors
    bl t_encoder
    bl t_roundtrip
    bl t_small
    bl t_batch
    bl t_fuzz
    CSTR x0, "chunkwire"
    bl _t_done
    LEAVE

t_vectors:
    ENTER 16
    mov w0, #2
    bl set_cb
    ADR x0, cb
    ADR x1, V_chunk
    mov x2, #V_CHUNK_LEN
    CKCALL _cw_chunk
    cmp w0, #0
    cset w0, eq
    CHECK "hand-built chunk accepted", #0
    ADR x9, g_end
    ldp w1, w2, [x9]
    cmn w1, #3
    ccmp w2, #5, #0, eq
    cset w0, eq
    CHECK "chunk position", #0
    ADR x9, g_counts
    ldr w1, [x9]
    cmp w1, #16
    cset w0, eq
    CHECK "not-air count 16, fluids 0", #0
    ADR x9, g_states
    ldrh w1, [x9]
    ldrh w2, [x9, #8190]
    cmp w1, #1
    ccmp w2, #1, #0, eq
    cset w0, eq
    CHECK "one state everywhere", #0
    ADR x9, g_biomes
    mov w10, #(7<<8|15)*2
    ldrh w1, [x9]
    ldrh w2, [x9, x10]
    cmp w1, #5
    ccmp w2, #5, #0, eq
    cset w0, eq
    CHECK "biome 5 below y 8", #0
    ADR x9, g_biomes
    mov w10, #(8<<8)*2
    ldrh w1, [x9, x10]
    ldrh w2, [x9, #8190]
    cmp w1, #9
    ccmp w2, #9, #0, eq
    cset w0, eq
    CHECK "biome 9 from y 8", #0
    ADR x9, g_biomes+8192
    ldrh w1, [x9, #8190]
    cmp w1, #3
    cset w0, eq
    CHECK "second section starts where the first ends", #0
    ADR x9, g_be
    ldp w1, w2, [x9]
    ldp w3, w4, [x9, #8]
    ldp x5, x6, [x9, #16]
    cmn w1, #45                     ; -3 * 16 + 3
    mov w9, #-60
    ccmp w2, w9, #0, eq
    mov w9, #95                     ; 5 * 16 + 15
    ccmp w3, w9, #0, eq
    ccmp w4, #2, #0, eq
    ccmp x5, #1, #0, eq
    ccmp x6, #1, #0, eq
    cset w0, eq
    CHECK "block entity place, type, bytes", #0
    ADR x9, g_skyhas
    ldr w1, [x9]
    ADR x9, g_blkhas
    ldr w2, [x9]
    mov w3, #0x01000000
    cmp w1, w3
    mov w3, #0x100
    ccmp w2, w3, #0, eq
    cset w0, eq
    CHECK "light layers follow the masks", #0
    ADR x9, g_sky+3*2048
    ldrb w1, [x9]
    ldrb w2, [x9, #2047]
    cmp w1, #0xf0
    mov w3, #0xf0
    ccmp w2, w3, #0, eq
    cset w0, eq
    CHECK "sky layer bytes", #0
    ; two sections are 33 heights: 6 bits, 10 per long, 26 longs. Five longs are not a heightmap
    ADR x9, g_heights
    ldr x1, [x9]
    cmp x1, #0
    cset w0, eq
    CHECK "heightmap of the wrong size left out", #0
    ; every shorter packet and one with a byte too many is refused without a single call
    ADR x9, g_calls
    ldr x20, [x9]
    ADR x21, out
    mov x0, x21
    ADR x1, V_chunk
    mov x2, #V_CHUNK_LEN
    bl _memcpy
    mov x19, #0
1:  ADR x0, cb
    mov x1, x21
    mov x2, x19
    bl _cw_chunk
    cmn w0, #1
    cset w0, eq
    CHECK "shortened chunk refused", x19
    add x19, x19, #1
    mov x9, #V_CHUNK_LEN
    cmp x19, x9
    b.lo 1b
    ADR x0, cb
    mov x1, x21
    mov x2, #V_CHUNK_LEN+1
    bl _cw_chunk
    cmn w0, #1
    cset w0, eq
    CHECK "extra byte refused", #0
    ; wire_bits_wider_than_storage_are_rejected; the bits of the first container are byte 54 + 4
    mov w22, #33
2:  strb w22, [x21, #8+43+2+4]
    ADR x0, cb
    mov x1, x21
    mov x2, #V_CHUNK_LEN
    bl _cw_chunk
    cmn w0, #1
    cset w0, eq
    CHECK "33 and 200 bits refused", x22
    cmp w22, #200
    mov w22, #200
    b.ne 2b
    ADR x9, g_calls
    ldr x0, [x9]
    cmp x0, x20
    cset w0, eq
    CHECK "bad packets call nobody", #0
    LEAVE

; Encodings worked out by hand from chunk.rs's tests
t_encoder:
    ENTER 16
    ADR x19, s_states
    ADR x20, out
    ; one value
    mov w0, #7
    dup v0.8h, w0
    mov x1, #0
1:  str q0, [x19, x1]
    add x1, x1, #16
    cmp x1, #8192
    b.lo 1b
    mov w3, #0
    bl enc
    cmp x0, #2
    ldrh w1, [x20]
    mov w2, #0x0700
    ccmp w1, w2, #0, eq
    cset w0, eq
    CHECK "one value: bits 0, value", #0
    ; two values: 4 bits, 256 longs, entry 100 is long 6, bits 16..19
    mov w0, #0
    bl fill_const
    mov w1, #9
    strh w1, [x19, #200]
    mov w3, #0
    bl enc
    mov x1, #4+2048
    cmp x0, x1
    ldr w1, [x20]
    MOV32 w2, 0x09000204
    ccmp w1, w2, #0, eq
    ldr x1, [x20, #4+48]
    rev x1, x1
    mov x2, #0x10000
    ccmp x1, x2, #0, eq
    cset w0, eq
    CHECK "two values: 4 bits, 256 longs", #0
    mov w3, #1                      ; the same as biomes: 1 bit, 64 longs
    bl enc
    mov x1, #4+512
    cmp x0, x1
    ldrb w1, [x20]
    ccmp w1, #1, #0, eq
    cset w0, eq
    CHECK "two biomes: 1 bit", #0
    ; i % 20: 5 bits, 12 per long, 342 longs
    mov w1, #0
2:  mov w2, #20
    udiv w3, w1, w2
    msub w3, w3, w2, w1
    strh w3, [x19, w1, uxtw #1]
    add w1, w1, #1
    cmp w1, #4096
    b.lo 2b
    mov w3, #0
    bl enc
    mov x1, #22+342*8
    cmp x0, x1
    ldrh w1, [x20]
    mov w2, #0x1405
    ccmp w1, w2, #0, eq
    cset w0, eq
    CHECK "20 values: 5 bits, palette of 20, 342 longs", #0
    ldur x1, [x20, #22]
    rev x1, x1
    mov x2, #0                      ; sum of i << 5i for i < 12
    mov x3, #0
3:  add x4, x3, x3, lsl #2
    lsl x4, x3, x4
    orr x2, x2, x4
    add x3, x3, #1
    cmp x3, #12
    b.lo 3b
    cmp x1, x2
    cset w0, eq
    CHECK "first long of 5-bit entries", #0
    mov w3, #1
    bl enc
    mov x1, #22+342*8
    cmp x0, x1
    cset w0, eq
    CHECK "20 biomes keep a palette", #0
    ; i * 7: 4096 values, 16 bits, no palette
    mov w1, #0
4:  mov w2, #7
    mul w3, w1, w2
    strh w3, [x19, w1, uxtw #1]
    add w1, w1, #1
    cmp w1, #4096
    b.lo 4b
    mov w3, #0
    bl enc
    mov x1, #1+8192
    cmp x0, x1
    ldrb w1, [x20]
    ccmp w1, #16, #0, eq
    mov x2, #8193-8
    ldrh w1, [x20, x2]              ; last entry is the top of the last big-endian long
    rev16 w1, w1
    mov w2, #4095*7
    ccmp w1, w2, #0, eq
    cset w0, eq
    CHECK "4096 values: 16 bits without a palette", #0
    ; a buffer one byte too small
    mov x0, x19
    mov x1, x20
    mov x2, #8192
    mov w3, #0
    mov w4, #0x10000
    CKCALL _cw_enc_paletted
    cmn x0, #1
    cset w9, eq
    cmn w0, #1
    cset w0, eq
    CHECK "full buffer refused", #0
    LEAVE
enc: ; w3 kind: encodes s_states into out
    stp x29, x30, [sp, #-16]!
    ADR x0, s_states
    ADR x1, out
    mov x2, #0x10000
    mov w4, #65
    mov w5, #0x10000
    cmp w3, #0
    csel w4, w5, w4, eq
    CKCALL _cw_enc_paletted
    ldp x29, x30, [sp], #16
    ret
fill_const: ; w0 into s_states
    dup v0.8h, w0
    ADR x9, s_states
    mov x1, #0
1:  str q0, [x9, x1]
    add x1, x1, #16
    cmp x1, #8192
    b.lo 1b
    ret

; Fills the source arrays with w0 sections whose palettes have different sizes, and encodes them into
; out -> x0 bytes. Every third light layer is missing, every fifth is all zero.
build_chunk:
    ENTER 16
    mov w27, w0
    ADR x26, cwe
    mov w1, #-7
    mov w2, #1234
    stp w1, w2, [x26]
    str w27, [x26, #8]
    mov w1, #0x10000
    mov w2, #65
    stp w1, w2, [x26, #12]
    mov w1, #1
    str w1, [x26, #20]
    ADR x1, hrec
    str x1, [x26, #24]
    mov x2, #4
    ADR x3, s_heights
    stp x2, x3, [x1]
    ADR x1, p_states
    ADR x2, p_biomes
    stp x1, x2, [x26, #32]
    ADR x1, s_counts
    ADR x2, p_sky
    stp x1, x2, [x26, #48]
    ADR x1, p_blk
    str x1, [x26, #64]
    mov w1, #1
    str w1, [x26, #72]
    ADR x1, V_be
    mov x2, #6+V_nbt_len
    stp x1, x2, [x26, #80]
    ; heights 0..height
    mov w19, #0
1:  bl rnd
    lsl w1, w27, #4
    add w1, w1, #1
    ubfx x0, x0, #8, #20
    udiv w2, w0, w1
    msub w0, w2, w1, w0
    ADR x1, s_heights
    strh w0, [x1, w19, uxtw #1]
    add w19, w19, #1
    cmp w19, #256
    b.lo 1b
    ; sections: 1, 2, 9, 40, 200, 300 states; 1, 3, 30, 65 biomes
    mov w20, #0
2:  ADR x21, s_states
    ubfiz x16, x20, #13, #32
    add x21, x21, x16
    ADR x9, p_states
    str x21, [x9, w20, uxtw #3]
    mov w9, #6
    udiv w10, w20, w9
    msub w10, w10, w9, w20
    ADR x11, V_distinct
    ldrh w22, [x11, w10, uxtw #1]
    ADR x23, s_biomes
    ubfiz x16, x20, #13, #32
    add x23, x23, x16
    ADR x9, p_biomes
    str x23, [x9, w20, uxtw #3]
    and w10, w20, #3
    ADR x11, V_bdistinct
    ldrh w24, [x11, w10, uxtw #1]
    mov w19, #0
3:  bl rnd
    ubfx x1, x0, #4, #20
    udiv w2, w1, w22
    msub w1, w2, w22, w1
    mov w2, #211
    mul w1, w1, w2
    strh w1, [x21, w19, uxtw #1]
    ubfx x1, x0, #26, #20
    udiv w2, w1, w24
    msub w1, w2, w24, w1
    strh w1, [x23, w19, uxtw #1]
    add w19, w19, #1
    cmp w19, #4096
    b.lo 3b
    ADR x9, s_counts
    add x9, x9, w20, uxtw #2
    bl rnd
    ADR x9, s_counts
    str w0, [x9, w20, uxtw #2]
    add w20, w20, #1
    cmp w20, w27
    b.lo 2b
    ; light
    ADR x9, s_light
    mov x1, #0
4:  str xzr, [x9, x1]
    add x1, x1, #8
    cmp x1, #2048
    b.lo 4b
    mov x19, #2048
5:  bl rnd
    ADR x9, s_light
    str x0, [x9, x19]
    add x19, x19, #8
    mov x1, #26*2048
    cmp x19, x1
    b.lo 5b
    mov w20, #0
6:  ADR x9, s_light
    ubfiz x16, x20, #11, #32
    add x2, x9, x16
    mov w3, #3
    udiv w4, w20, w3
    msub w4, w4, w3, w20
    cmp w4, #1
    csel x1, xzr, x2, eq
    mov w3, #5
    udiv w4, w20, w3
    msub w4, w4, w3, w20
    cmp w4, #2
    csel x1, x9, x1, eq             ; layer 0 is all zero
    ADR x5, p_sky
    str x1, [x5, w20, uxtw #3]
    cmp w4, #4
    csel x1, xzr, x2, eq
    ADR x5, p_blk
    str x1, [x5, w20, uxtw #3]
    add w20, w20, #1
    cmp w20, #26
    b.lo 6b
    mov x0, x26
    ADR x1, out
    mov x2, #0x200000
    CKCALL _cw_enc_chunk
    LEAVE
.section __TEXT,__const
.p2align 1
V_distinct: .short 1, 2, 9, 40, 200, 300
V_bdistinct: .short 1, 3, 30, 65
V_be: .byte 0x9a, 0xff, 0xc0, 0x85, 0x01  ; x 9, z 10, y -64, type 133, then V_nbt again
    .byte 10, 1,0,1,'n',7, 9,0,1,'l',11,0,0,0,2,0,0,0,2,0,0,0,1,0,0,0,2,0,0,0,0
    .byte 8,0,1,'s',0,2,'h','i', 9,0,1,'e',0,0,0,0,0, 10,0,1,'c',6,0,1,'d',0x3f,0xf0,0,0,0,0,0,0,0, 0
V_be_end:
.set V_nbt_len, V_be_end - V_be - 6
.text

t_roundtrip:
    ENTER 32
    mov w0, #NS
    bl set_cb
    mov w0, #NS
    bl build_chunk
    mov x21, x0
    cmp x0, #0
    cset w0, gt
    CHECK "24 sections encoded", #0
    ADR x0, g_skyhas
    mov x1, #32
    bl _bzero
    ADR x0, g_blkhas
    mov x1, #32
    bl _bzero
    ADR x0, cb
    ADR x1, out
    mov x2, x21
    CKCALL _cw_chunk
    cmp w0, #0
    cset w0, eq
    CHECK "encoded chunk accepted", #0
    ADR x0, g_states
    ADR x1, s_states
    mov x2, #NS*8192
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "all states back", #0
    ADR x0, g_biomes
    ADR x1, s_biomes
    mov x2, #NS*8192
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "all biomes back", #0
    ADR x0, g_counts
    ADR x1, s_counts
    mov x2, #NS*4
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "counts back", #0
    ADR x0, g_heights+4*512
    ADR x1, s_heights
    mov x2, #512
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "heightmap back", #0
    ADR x9, g_be
    ldp w1, w2, [x9]
    ldp w3, w4, [x9, #8]
    ldr x5, [x9, #16]
    cmn w1, #103                    ; -7 * 16 + 9
    mov w9, #-64
    ccmp w2, w9, #0, eq
    mov w9, #1234*16+10
    ccmp w3, w9, #0, eq
    mov w9, #133
    ccmp w4, w9, #0, eq
    mov x9, #V_nbt_len+1
    ccmp x5, x9, #0, eq
    cset w0, eq
    CHECK "block entity back", #0
    mov w20, #0
1:  ADR x9, p_sky
    ldr x22, [x9, w20, uxtw #3]
    ADR x9, g_skyhas
    ldrb w23, [x9, w20, uxtw]
    ADR x24, g_sky
    bl cmp_layer
    CHECK "sky layer back", x20
    ADR x9, p_blk
    ldr x22, [x9, w20, uxtw #3]
    ADR x9, g_blkhas
    ldrb w23, [x9, w20, uxtw]
    ADR x24, g_blk
    bl cmp_layer
    CHECK "block layer back", x20
    add w20, w20, #1
    cmp w20, #26
    b.lo 1b
    ; light alone
    ADR x0, g_skyhas
    mov x1, #32
    bl _bzero
    mov w0, #-9
    mov w1, #11
    ADR x2, p_sky
    ADR x3, p_blk
    mov w4, #26
    ADR x5, out
    mov x6, #0x200000
    CKCALL _cw_enc_light
    mov x2, x0
    ADR x0, cb
    ADR x1, out
    CKCALL _cw_light
    mov w19, w0
    ADR x9, g_end
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    cmp w19, #0
    ccmn w1, #9, #0, eq
    ccmp w2, #11, #0, eq
    ccmp w3, #1, #0, eq
    cset w0, eq
    CHECK "light update back", #0
    ; two chunks of biomes: each a ChunkPos and a buffer of containers
    ADR x19, out
    mov w0, #2
    strb w0, [x19]
    add x21, x19, #1
    mov w22, #2
2:  MOV64 x0, 0xfffffffe00000009    ; x 9 low, z -2 high, big-endian
    rev x0, x0
    str x0, [x21], #8
    ADR x23, out+0x100000
    mov w24, #0
3:  ADR x0, s_biomes
    ubfiz x16, x24, #13, #32
    add x0, x0, x16
    mov x1, x23
    mov x2, #0x10000
    mov w3, #1
    mov w4, #65
    bl _cw_enc_paletted
    add x23, x23, x0
    add w24, w24, #1
    cmp w24, #NS
    b.lo 3b
    ADR x1, out+0x100000
    sub x2, x23, x1
    and w9, w2, #0x7f               ; three-byte VarInt
    orr w9, w9, #0x80
    strb w9, [x21], #1
    ubfx w9, w2, #7, #7
    orr w9, w9, #0x80
    strb w9, [x21], #1
    lsr w9, w2, #14
    strb w9, [x21], #1
    mov x0, x21
    add x21, x21, x2
    bl _memcpy
    subs w22, w22, #1
    b.ne 2b
    ADR x0, g_biomes
    mov x1, #NS*8192
    bl _bzero
    ADR x9, g_end
    str wzr, [x9, #12]
    ADR x0, cb
    mov x1, x19
    sub x2, x21, x19
    CKCALL _cw_biomes
    mov w20, w0
    ADR x0, g_biomes
    ADR x1, s_biomes
    mov x2, #NS*8192
    bl _memcmp
    ADR x9, g_end
    ldp w1, w2, [x9]
    ldp w3, w4, [x9, #8]
    orr w0, w0, w20
    cmp w0, #0
    ccmp w1, #9, #0, eq
    ccmn w2, #2, #0, eq
    ccmp w3, #2, #0, eq
    ccmp w4, #2, #0, eq
    cset w0, eq
    CHECK "biome update", #0
    LEAVE
; x22 = sent layer or 0, w23 = came, x24 = received layers, w20 = index -> w0
cmp_layer:
    stp x29, x30, [sp, #-16]!
    cbz x22, 1f
    cbz w23, 2f
    ubfiz x16, x20, #11, #32
    add x0, x24, x16
    mov x1, x22
    mov x2, #2048
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    b 3f
1:  eor w0, w23, #1
    b 3f
2:  mov w0, #0
3:  ldp x29, x30, [sp], #16
    ret

t_small:
    ENTER 16
    ADR x9, g_nblocks
    str xzr, [x9]
    ADR x0, cb
    ADR x1, V_sb
    mov x2, #V_sb_size
    CKCALL _cw_section_blocks
    mov w19, w0
    ADR x9, g_blocks
    ldp w1, w2, [x9]
    ldp w3, w4, [x9, #8]
    cmp w19, #0
    ccmn w1, #1, #0, eq             ; -16 + 15
    mov w10, #-61                   ; -64 + 3
    ccmp w2, w10, #0, eq
    mov w10, #33
    ccmp w3, w10, #0, eq
    ccmp w4, #9, #0, eq
    cset w0, eq
    CHECK "section update 1", #0
    ADR x9, g_blocks
    ldp w1, w2, [x9, #16]
    ldp w3, w4, [x9, #24]
    cmn w1, #16
    mov w10, #-64
    ccmp w2, w10, #0, eq
    mov w10, #32
    ccmp w3, w10, #0, eq
    mov w10, #300
    ccmp w4, w10, #0, eq
    ADR x9, g_nblocks
    ldr x9, [x9]
    ccmp x9, #2, #0, eq
    cset w0, eq
    CHECK "section update 2", #0
    ADR x3, out
    MOV32 w0, 0x9f13
    MOV32 w1, 0x12c000
    stp w0, w1, [x3]
    mov w0, #-1
    mov w1, #-4
    mov w2, #2
    mov w4, #2
    ADR x5, out+64
    mov x6, #100
    CKCALL _cw_enc_section_blocks
    mov x19, x0
    ADR x0, out+64
    ADR x1, V_sb
    mov x2, #V_sb_size
    cmp x19, x2
    cset w20, eq
    bl _memcmp
    cmp w0, #0
    csel w0, w20, wzr, eq
    CHECK "section update encoded", #0
    ADR x0, cb
    ADR x1, V_bu
    mov x2, #V_bu_size
    CKCALL _cw_block
    ADR x9, g_blocks+32
    ldp w1, w2, [x9]
    ldp w3, w4, [x9, #8]
    cmp w1, #1
    ccmp w2, #2, #0, eq
    ccmp w3, #3, #0, eq
    mov w10, #25565
    ccmp w4, w10, #0, eq
    cset w0, eq
    CHECK "block update", #0
    ADR x0, cb
    ADR x1, V_fg
    mov x2, #8
    CKCALL _cw_forget
    ADR x9, g_end
    ldp w1, w2, [x9]
    cmn w1, #3
    ccmp w2, #5, #0, eq
    cset w0, eq
    CHECK "forget", #0
    ; NBT
    ADR x19, V_nbt
    mov x20, #0
1:  mov x0, x19                     ; every shorter one is broken
    add x1, x19, x20
    CKCALL _cw_nbt_skip
    mov x9, #V_nbt_size
    add x10, x19, x9
    cmp x20, x9
    csel x10, x10, xzr, eq
    cmp x0, x10
    cset w0, eq
    CHECK "nbt end", x20
    add x20, x20, #1
    mov x9, #V_nbt_size
    cmp x20, x9
    b.ls 1b
    ; lists in lists: 512 open is the limit
    mov w21, #512
2:  ADR x9, out
    mov w10, #9
    strb w10, [x9], #1
    mov w11, #1
3:  cmp w11, w21                    ; each list holds one list, the last one is empty
    b.hs 4f
    strb w10, [x9], #1
    str wzr, [x9]
    mov w12, #1
    strb w12, [x9, #3]
    add x9, x9, #4
    add w11, w11, #1
    b 3b
4:  strb wzr, [x9], #1
    str wzr, [x9], #4
    mov x22, x9
    ADR x0, out
    mov x1, x9
    CKCALL _cw_nbt_skip
    cmp x0, x22
    cset w0, eq
    CHECK "deep lists", x21
    cmp w21, #512
    mov w21, #513
    b.eq 2b
    mov w21, #514
    ADR x9, out
    mov w10, #9
    strb w10, [x9], #1
    mov w11, #1
5:  strb w10, [x9], #1
    str wzr, [x9]
    mov w12, #1
    strb w12, [x9, #3]
    add x9, x9, #4
    add w11, w11, #1
    cmp w11, #600
    b.lo 5b
    strb wzr, [x9], #1
    str wzr, [x9], #4
    ADR x0, out
    mov x1, x9
    CKCALL _cw_nbt_skip
    cmp x0, #0
    cset w0, eq
    CHECK "too deep", #0
    LEAVE

; chunk_batch.rs's tests: a fresh calculator asks for 3.5; 10 chunks in 10 ms -> 7e6 / 1.5e6; one chunk in
; 100 ms is clamped to 6 ms: from a fresh one (2 + 6) / 2 = 4 ms -> 1.75
t_batch:
    ENTER 16
    ADR x19, batch
    mov x0, x19
    CKCALL _cw_batch_init
    mov x0, x19
    mov x1, #1000
    CKCALL _cw_batch_start
    mov x0, x19
    mov w1, #0
    mov x2, #5000
    CKCALL _cw_batch_finish
    fmov s1, #3.5
    fcmp s0, s1
    cset w0, eq
    CHECK "empty batch 3.5", #0
    mov x0, x19
    mov x1, #1000
    bl _cw_batch_start
    ; 4 ms pass between two polls of the open batch: not counted
    mov x0, x19
    mov x1, #2000
    CKCALL _cw_batch_poll_end
    mov x0, x19
    MOV32 w1, 4002000
    CKCALL _cw_batch_poll_start
    mov x0, x19
    mov w1, #10
    MOV32 w2, 14001000
    CKCALL _cw_batch_finish
    MOV64 x9, 0x415ab3f000000000    ; 7e6
    fmov d1, x9
    MOV64 x9, 0x4136e36000000000    ; 1.5e6
    fmov d2, x9
    fdiv d1, d1, d2
    fcvt s1, d1
    fcmp s0, s1
    cset w0, eq
    CHECK "10 chunks in 10 ms", #0
    mov x0, x19
    bl _cw_batch_init
    mov x0, x19
    mov x1, #0
    bl _cw_batch_start
    mov x0, x19
    mov w1, #1
    MOV32 w2, 100000000
    bl _cw_batch_finish
    fmov s1, #1.75
    fcmp s0, s1
    cset w0, eq
    CHECK "slow batch clamped", #0
    LEAVE

; ---------------------------------------------------------------- broken packets
; mmap 1 MB and make the page after it unreadable. A packet always ends right before it.
.globl _t_guard
_t_guard:
    ENTER 16
    mov x0, #0
    MOV32 w1, 0x104000
    mov w2, #3                      ; read, write
    mov w3, #0x1002                 ; MAP_ANON | MAP_PRIVATE
    mov w4, #-1
    mov x5, #0
    bl _mmap
    mov x19, x0
    add x0, x0, #0x100000
    mov x1, #0x4000
    mov w2, #0
    bl _mprotect
    add x0, x19, #0x100000
    ADR x9, guard_end
    str x0, [x9]
    LEAVE

; x0 bytes, x1 length -> x0 a mutated copy that ends at the guard page, x1 its length
mutate:
    ENTER 0
    mov x19, x0
    mov x20, x1
    bl rnd
    tst x0, #0x30                   ; one in four is cut short
    b.ne 1f
    lsr x0, x0, #8
    and x0, x0, #0xffffffff
    udiv x1, x0, x20
    msub x20, x1, x20, x0
1:  ADR x9, guard_end
    ldr x21, [x9]
    sub x21, x21, x20
    mov x0, x21
    mov x1, x19
    mov x2, x20
    bl _memcpy
    cbz x20, 3f
    bl rnd
    ubfx x22, x0, #3, #3            ; 1..8 changed bytes
    add x22, x22, #1
2:  bl rnd
    and x1, x0, #0xffffffff
    lsr x2, x0, #40
    tst x0, #0x700000000
    mov x4, #64                     ; most of them near the start, where the counts are
    cmp x20, x4
    csel x4, x20, x4, lo
    csel x4, x20, x4, eq
    udiv x3, x1, x4
    msub x1, x3, x4, x1
    ldrb w3, [x21, x1]
    tbz x0, #39, 21f
    and w5, w2, #7                  ; one bit
    mov w6, #1
    lsl w6, w6, w5
    eor w2, w3, w6
21: strb w2, [x21, x1]
    subs x22, x22, #1
    b.ne 2b
3:  mov x0, x21
    mov x1, x20
    LEAVE

; Runs w0 mutations of x1 (x2 bytes) through x3 -> x0 accepted
fuzz_one:
    ENTER 0
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, #0
1:  mov x0, x20
    mov x1, x21
    bl mutate
    mov x2, x1
    mov x1, x0
    ADR x0, cb
    blr x22
    cmp w0, #0
    cinc x23, x23, eq
    cmn w0, #1
    ccmp w0, #0, #4, ne
    cset w0, eq
    CHECK "result is 0 or -1", x19
    subs w19, w19, #1
    b.ne 1b
    mov x0, x23
    LEAVE

t_fuzz:
    ENTER 48
    bl _t_guard
    MOV64 x0, 0x1234567890abcdef
    ADR x9, seed
    str x0, [x9]
    mov w0, #4
    bl set_cb
    mov w0, #4
    bl build_chunk
    mov x21, x0
    MOV32 w0, 60000
    ADR x1, out
    mov x2, x21
    ADR x3, _cw_chunk
    bl fuzz_one
    mov x22, x0
    mov w0, #2
    bl set_cb
    MOV32 w0, 20000                 ; the small one: its counts are hit more often
    ADR x1, V_chunk
    mov x2, #V_CHUNK_LEN
    ADR x3, _cw_chunk
    bl fuzz_one
    add x22, x22, x0
    MOV32 w0, 10000
    ADR x1, V_sb
    mov x2, #V_sb_size
    ADR x3, _cw_section_blocks
    bl fuzz_one
    add x22, x22, x0
    mov w0, #-9
    mov w1, #11
    ADR x2, p_sky
    ADR x3, p_blk
    mov w4, #6
    ADR x5, out
    mov x6, #0x100000
    bl _cw_enc_light
    mov x2, x0
    MOV32 w0, 20000
    ADR x1, out
    ADR x3, _cw_light
    bl fuzz_one
    add x22, x22, x0
    MOV32 w0, 5000
    ADR x1, V_bu
    mov x2, #V_bu_size
    ADR x3, _cw_block
    bl fuzz_one
    add x22, x22, x0
    ; NBT by itself
    MOV32 w19, 20000
1:  ADR x0, V_nbt
    mov x1, #V_nbt_size
    bl mutate
    mov x20, x0
    add x1, x0, x1
    mov x23, x1
    bl _cw_nbt_skip
    cmp x0, #0
    ccmp x0, x20, #0, ne            ; 0, or after the start and not after the end
    ccmp x0, x23, #0, hs
    cset w0, ls
    CHECK "nbt skip stays inside", x19
    subs w19, w19, #1
    b.ne 1b
    str x22, [sp]
    CSTR x0, "chunkwire: 135000 broken packets, %ld of them still valid\n"
    bl _printf
    LEAVE
