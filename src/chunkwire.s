; Chunk data on the wire, protocol 779: chunks with light, light updates, biome updates, section and single
; block updates, forget, and the encoder for hosting. Layouts from crates/horizon-protocol/src/chunk.rs,
; chunk_batch.rs, buf.rs and packets/play.rs. The interface is described in docs/PARITY-play.md.
; Every decoder reads the whole packet once without calling anybody, and only a packet that is valid to its
; last byte reaches the callbacks. All functions are reentrant (scratch memory is on the stack).
.include "macros.inc"

; CWC: callbacks. Any of them may be 0.
.set CWC_CTX, 0
.set CWC_BEGIN, 8       ; (ctx, i32 cx, i32 cz, w3 as in END) -> 0 to take what follows, else it is dropped
.set CWC_SECTION, 16    ; (ctx, w1 section index from the bottom, const u16 states[4096], w3 not air, w4 fluids)
.set CWC_BIOME, 24      ; (ctx, w1 section index, const u16 biomes[4096])
.set CWC_LIGHT, 32      ; (ctx, w1 section index -1..n, const u8 *sky or 0, const u8 *block or 0), 0 = unchanged
.set CWC_HEIGHT, 40     ; (ctx, w1 heightmap type, const u16 heights[256]), counted from the world's bottom
.set CWC_BLOCKENT, 48   ; (ctx, w1 x, w2 y, w3 z, w4 type, const u8 *network nbt, x6 bytes), world position
.set CWC_END, 56        ; (ctx, i32 cx, i32 cz, w3 0 whole chunk, 1 light only, 2 biomes only)
.set CWC_BLOCK, 64      ; (ctx, w1 x, w2 y, w3 z, w4 state)
.set CWC_FORGET, 72     ; (ctx, i32 cx, i32 cz)
.set CWC_NSTATES, 80    ; u32 number of block states: gives the direct width; ids beyond it become 0
.set CWC_NBIOMES, 84    ; u32 number of biomes
.set CWC_NSECT, 88      ; u32 sections per chunk
.set CWC_SIZE, 96

; CWE: what _cw_enc_chunk writes
.set CWE_CX, 0          ; i32
.set CWE_CZ, 4
.set CWE_NSECT, 8       ; u32
.set CWE_NSTATES, 12
.set CWE_NBIOMES, 16
.set CWE_NHEIGHT, 20    ; u32 heightmaps
.set CWE_HEIGHTS, 24    ; -> {u64 type, const u16 *heights[256]} each
.set CWE_STATES, 32     ; -> const u16 *[NSECT], 0 = all state 0
.set CWE_BIOMES, 40     ; -> const u16 *[NSECT]
.set CWE_COUNTS, 48     ; -> i16 {not air, fluids}[NSECT]
.set CWE_SKY, 56        ; -> const u8 *[NSECT + 2], 0 = not sent
.set CWE_BLOCK, 64
.set CWE_NBE, 72        ; u32 block entities
.set CWE_BES, 80        ; their bytes, already encoded: u8 x<<4|z, i16 y, VarInt type, nbt
.set CWE_BELEN, 88
.set CWE_SIZE, 96

; CWB: chunk batch timing
.set CWB_AGG, 0         ; f64 nanoseconds per chunk
.set CWB_WEIGHT, 8      ; u32
.set CWB_OPEN, 12       ; u32
.set CWB_START, 16      ; u64 ns
.set CWB_BETWEEN, 24    ; u64 ns spent between polls while a batch was open
.set CWB_LASTEND, 32    ; u64 ns, 0 = no poll ended yet
.set CWB_SIZE, 40

; Stack frame of the decoders and encoders
.set F_DATA, 0
.set F_LEN, 8
.set F_CX, 16
.set F_CZ, 20
.set F_LR, 24           ; return address of the outer internal routine
.set F_LR2, 32
.set F_N, 40
.set F_I, 48
.set F_REND, 56         ; end of the packet while a nested buffer is read
.set F_MASKS, 64        ; {ptr, len} sky, block, empty sky, empty block
.set F_SKYAT, 128       ; cursor and layers left
.set F_SKYN, 136
.set F_BLKAT, 144
.set F_BLKN, 152
.set F_HGT, 160
.set F_PAL, 256         ; u16[256]
.set F_CELLS, 1024      ; u16[4096]; the encoder's palette indices
.set F_SIZE, 9216

.zerofill __DATA,__bss,Lzero_layer,2048,4

; ---------------------------------------------------------------- reading
; Inside a decoder x19 is the cursor, x20 the end, x27 the CWC, x28 the pass (0 checks, 1 calls back).
; Any reader that runs out of bytes jumps to Lfail, which leaves the decoder through its frame pointer.
; The small readers clobber x0-x4 only.
Lfail:
    mov w0, #-1
    LEAVE

; -> w0. At most 5 bytes (buf.rs Reader::varint)
Lvarint:
    mov w0, #0
    mov w1, #0
1:  cmp x19, x20
    b.hs Lfail
    ldrb w2, [x19], #1
    and w3, w2, #0x7f
    lsl w3, w3, w1
    orr w0, w0, w3
    tbz w2, #7, 2f
    add w1, w1, #7
    cmp w1, #35
    b.lo 1b
    b Lfail
2:  ret

; -> x0. At most 10 bytes
Lvarlong:
    mov x0, #0
    mov w1, #0
1:  cmp x19, x20
    b.hs Lfail
    ldrb w2, [x19], #1
    and x3, x2, #0x7f
    lsl x3, x3, x1
    orr x0, x0, x3
    tbz w2, #7, 2f
    add w1, w1, #7
    cmp w1, #70
    b.lo 1b
    b Lfail
2:  ret

; -> x0, a count that is not negative and not above the bytes left
Lcount:
    mov x4, x30
    bl Lvarint
    mov x30, x4
    tbnz w0, #31, Lfail
    sub x1, x20, x19
    cmp x0, x1
    b.hi Lfail
    ret

; x0 bytes -> x0 their address
Ltake:
    sub x1, x20, x19
    cmp x0, x1
    b.hi Lfail
    mov x1, x19
    add x19, x19, x0
    mov x0, x1
    ret

Li64:
    sub x1, x20, x19
    cmp x1, #8
    b.lo Lfail
    ldr x0, [x19], #8
    rev x0, x0
    ret

; The packet must end here, or it is refused (packets/mod.rs decode)
.macro ATEND
    cmp x19, x20
    b.ne Lfail
.endm

; w0 n -> w0 bits needed for n different values (0 for n <= 1)
Lceil_log2:
    subs w0, w0, #1
    b.ls 1f
    clz w0, w0
    mov w1, #32
    sub w0, w1, w0
    ret
1:  mov w0, #0
    ret

; One PalettedContainer of 4096 entries. x21 = output or 0, w22 = 0 block states or 1 biomes,
; w23 = registry size. (chunk.rs Paletted::read, Strategy::configuration)
Lpaletted:
    str x30, [sp, #F_LR2]
    cmp x19, x20
    b.hs Lfail
    ldrb w25, [x19], #1             ; bits on the wire
    mov w26, #8
    mov w24, #1                     ; has a palette
    cbz w25, 1f                     ; one value
    cmp w25, w26
    b.hi 2f
    cbnz w22, 1f                    ; biomes: 1..8 bits as sent
    cmp w25, #4                     ; states: at least 4 bits
    mov w9, #4
    csel w25, w9, w25, lo
    b 1f
2:  mov w24, #0                     ; ids directly, at the registry's width or wider
    mov w0, w23
    bl Lceil_log2
    cmp w0, w25
    csel w25, w0, w25, hi
    cmp w25, #32
    b.hi Lfail
1:  cbz w24, 5f
    ; palette: entries that are not sent read as 0
    add x9, sp, #F_PAL
    mov w10, #32
3:  stp xzr, xzr, [x9], #16
    subs w10, w10, #1
    b.ne 3b
    mov w26, #1
    cbz w25, 4f
    bl Lvarint
    tbnz w0, #31, Lfail
    mov w9, #1
    lsl w9, w9, w25
    cmp w0, w9
    b.hi Lfail
    mov w26, w0
    cbz w26, 5f
4:  add x24, sp, #F_PAL
    add x26, x24, w26, uxtw #1
41: bl Lvarint
    cmp w0, w23
    csel w0, wzr, w0, hs
    strh w0, [x24], #2
    cmp x24, x26
    b.lo 41b
    mov w24, #1
    cbz w25, 9f
5:  ; the storage: 64 / bits entries per long, lowest bits first, none across two longs
    mov w9, #64
    udiv w9, w9, w25                ; entries per long
    add w10, w9, #4095
    udiv w10, w10, w9               ; longs
    lsl x0, x10, #3
    bl Ltake
    cbz x21, 8f
    mov x1, #1
    lsl x1, x1, x25
    sub x1, x1, #1                  ; mask
    mov x2, x21
    mov w3, #4096
    add x4, sp, #F_PAL
6:  ldr x5, [x0], #8
    rev x5, x5
    cmp w9, w3
    csel w6, w9, w3, lo
    sub w3, w3, w6
    cbz w24, 7f
61: and x7, x5, x1
    ldrh w7, [x4, x7, lsl #1]
    strh w7, [x2], #2
    lsr x5, x5, x25
    subs w6, w6, #1
    b.ne 61b
    cbnz w3, 6b
    b 8f
7:  and x7, x5, x1
    cmp w7, w23
    csel w7, wzr, w7, hs
    strh w7, [x2], #2
    lsr x5, x5, x25
    subs w6, w6, #1
    b.ne 7b
    cbnz w3, 6b
8:  ldr x30, [sp, #F_LR2]
    ret
9:  ; one value everywhere
    cbz x21, 8b
    ldrh w0, [sp, #F_PAL]
    dup v0.8h, w0
    mov x2, x21
    mov w3, #256                    ; 16 entries at a time
91: stp q0, q0, [x2], #32
    subs w3, w3, #1
    b.ne 91b
    b 8b

; Light: four masks, then the sky and the block layers (chunk.rs LightData). Pass 1 calls CWC_LIGHT.
Llight:
    str x30, [sp, #F_LR]
    add x21, sp, #F_MASKS
    mov w22, #4
1:  bl Lcount                       ; BitSet: a byte array, bit i in byte i / 8
    str x0, [x21, #8]
    bl Ltake
    str x0, [x21], #16
    subs w22, w22, #1
    b.ne 1b
    add x21, sp, #F_SKYAT
    mov w22, #2
2:  bl Lcount
    mov x23, x0
    stp x19, x0, [x21], #16
    cbz x23, 4f
3:  bl Lvarint
    cmp w0, #2048                   ; a DataLayer of any other size is refused
    b.ne Lfail
    mov w0, w0
    bl Ltake
    subs x23, x23, #1
    b.ne 3b
4:  subs w22, w22, #1
    b.ne 2b
    ldr x21, [x27, #CWC_LIGHT]
    cbz w28, 9f
    cbz x21, 9f
    stp x19, x20, [sp, #F_HGT]
    ldr w23, [x27, #CWC_NSECT]
    add w23, w23, #2
    mov w22, #0                     ; bit i = section i - 1
5:  add x0, sp, #F_MASKS
    add x1, sp, #F_SKYAT
    bl Llayer
    mov x24, x0
    add x0, sp, #F_MASKS+16
    add x1, sp, #F_BLKAT
    bl Llayer
    orr x9, x0, x24
    cbz x9, 6f
    mov x3, x0
    mov x2, x24
    sub w1, w22, #1
    ldr x0, [x27, #CWC_CTX]
    blr x21
6:  add w22, w22, #1
    cmp w22, w23
    b.lo 5b
    ldp x19, x20, [sp, #F_HGT]
9:  ldr x30, [sp, #F_LR]
    ret
; x0 = {mask}, with the empty mask 32 bytes later, x1 = {cursor, left}, w22 = bit -> x0 layer or 0.
; A mask bit without a layer left is "not sent" (chunk.rs LightData::layers).
Llayer:
    lsr w9, w22, #3
    and w10, w22, #7
    ldp x11, x12, [x0]
    cmp x9, x12
    b.hs 1f
    ldrb w11, [x11, x9]
    lsr w11, w11, w10
    tbz w11, #0, 1f
    ldp x19, x12, [x1]
    cbz x12, 2f
    sub x12, x12, #1
    mov x13, x30
    mov x14, x1
    bl Lvarint                      ; its length, checked before
    mov x0, x19
    add x19, x19, #2048
    stp x19, x12, [x14]
    ret x13
1:  ldp x11, x12, [x0, #32]
    cmp x9, x12
    b.hs 2f
    ldrb w11, [x11, x9]
    lsr w11, w11, w10
    tbz w11, #0, 2f
    ADR x0, Lzero_layer
    ret
2:  mov x0, #0
    ret

; Calls CWC_END(w3 = what) in pass 1
.macro CALL_END what
    ldr x9, [x27, #CWC_END]
    cbz x9, 77f
    ldr x0, [x27, #CWC_CTX]
    ldp w1, w2, [sp, #F_CX]
    mov w3, #\what
    blr x9
77:
.endm
; Runs the decoder's body twice, from the start of the packet: Lagain is its first line
.macro PROLOGUE
    ENTER F_SIZE
    mov x27, x0
    mov w28, #0
    stp x1, x2, [sp, #F_DATA]
.endm
.macro REWIND
    ldp x19, x20, [sp, #F_DATA]
    add x20, x19, x20
.endm

; _cw_chunk(const CWC*, const u8 *packet, x2 bytes) -> 0, or -1 for a bad packet (nothing was called).
; ClientboundLevelChunkWithLight after its id (packets/play.rs LevelChunkWithLight, chunk.rs ChunkData)
FN _cw_chunk
    PROLOGUE
Lchunk_pass:
    REWIND
    bl Li64
    ror x0, x0, #32                 ; two i32: x first
    str x0, [sp, #F_CX]
    cbz w28, 1f
    ldr x9, [x27, #CWC_BEGIN]
    cbz x9, 1f
    ldp w1, w2, [sp, #F_CX]
    ldr x0, [x27, #CWC_CTX]
    mov w3, #0
    blr x9
    cbnz w0, Lchunk_ok
1:  ; heightmaps, at most 16
    bl Lcount
    cmp w0, #16
    b.hi Lfail
    mov w21, w0
    cbz w21, 3f
2:  bl Lvarint
    mov w22, w0
    bl Lcount
    mov x23, x0
    lsl x0, x0, #3
    bl Ltake
    cbz w28, 21f
    mov x1, x0
    mov w0, w22
    mov x2, x23
    bl Lheights
21: subs w21, w21, #1
    b.ne 2b
3:  ; the sections' buffer; bytes after the last section are ignored, as in ChunkData::sections
    bl Lcount
    add x9, x19, x0
    str x9, [sp, #F_REND]
    str x20, [sp, #F_HGT]
    mov x20, x9
    str wzr, [sp, #F_I]
4:  ldr w9, [sp, #F_I]
    ldr w10, [x27, #CWC_NSECT]
    cmp w9, w10
    b.hs 6f
    mov x0, #4
    bl Ltake
    ldr w9, [x0]
    rev16 w9, w9
    str w9, [sp, #F_N]
    mov w22, #0
    ldr w23, [x27, #CWC_NSTATES]
    ldr x9, [x27, #CWC_SECTION]
    bl Lsection_part
    cbz x21, 5f
    ldr x9, [x27, #CWC_SECTION]
    ldr x0, [x27, #CWC_CTX]
    ldr w1, [sp, #F_I]
    mov x2, x21
    ldrsh w3, [sp, #F_N]
    ldrsh w4, [sp, #F_N+2]
    blr x9
5:  mov w22, #1
    ldr w23, [x27, #CWC_NBIOMES]
    ldr x9, [x27, #CWC_BIOME]
    bl Lsection_part
    cbz x21, 51f
    ldr x9, [x27, #CWC_BIOME]
    ldr x0, [x27, #CWC_CTX]
    ldr w1, [sp, #F_I]
    mov x2, x21
    blr x9
51: ldr w9, [sp, #F_I]
    add w9, w9, #1
    str w9, [sp, #F_I]
    b 4b
6:  ldr x19, [sp, #F_REND]
    ldr x20, [sp, #F_HGT]
    ; block entities
    bl Lcount
    mov x21, x0
    cbz x21, 8f
7:  mov x0, #3
    bl Ltake
    ldrb w22, [x0]                  ; x << 4 | z
    ldrb w23, [x0, #1]
    ldrb w9, [x0, #2]
    orr w23, w9, w23, lsl #8
    sxth w23, w23
    bl Lvarint
    mov w24, w0
    mov x25, x19
    mov x0, x19
    mov x1, x20
    bl _cw_nbt_skip
    cbz x0, Lfail
    mov x19, x0
    cbz w28, 71f
    ldr x9, [x27, #CWC_BLOCKENT]
    cbz x9, 71f
    ldp w1, w3, [sp, #F_CX]
    ubfx w10, w22, #4, #4
    and w11, w22, #15
    add w1, w10, w1, lsl #4
    mov w2, w23
    add w3, w11, w3, lsl #4
    mov w4, w24
    mov x5, x25
    sub x6, x19, x25
    ldr x0, [x27, #CWC_CTX]
    blr x9
71: subs x21, x21, #1
    b.ne 7b
8:  bl Llight
    ATEND
    cbnz w28, 9f
    mov w28, #1
    b Lchunk_pass
9:  CALL_END 0
Lchunk_ok:
    mov w0, #0
    LEAVE

; Reads one container into F_CELLS when this is pass 1 and x9 (the callback) is set. x21 = cells or 0
Lsection_part:
    str x30, [sp, #F_LR]
    add x21, sp, #F_CELLS
    cmp w28, #0
    ccmp x9, #0, #4, ne
    csel x21, xzr, x21, eq
    bl Lpaletted
    ldr x30, [sp, #F_LR]
    ret

; w0 type, x1 big-endian longs, x2 their number: unpacks 256 heights and calls CWC_HEIGHT. A map with
; the wrong number of longs is left out.
Lheights:
    str x30, [sp, #F_LR]
    ldr x24, [x27, #CWC_HEIGHT]
    cbz x24, 9f
    mov w25, w0
    mov x26, x2
    mov x23, x1
    ldr w0, [x27, #CWC_NSECT]
    lsl w0, w0, #4
    add w0, w0, #1                  ; 0..height, so height + 1 values
    bl Lceil_log2
    mov w9, #64
    udiv w9, w9, w0
    add w10, w9, #255
    udiv w10, w10, w9
    cmp x26, x10
    b.ne 9f
    mov x11, #1
    lsl x11, x11, x0
    sub x11, x11, #1
    add x2, sp, #F_CELLS
    mov w3, #256
1:  ldr x5, [x23], #8
    rev x5, x5
    cmp w9, w3
    csel w6, w9, w3, lo
    sub w3, w3, w6
2:  and x7, x5, x11
    strh w7, [x2], #2
    lsr x5, x5, x0
    subs w6, w6, #1
    b.ne 2b
    cbnz w3, 1b
    ldr x0, [x27, #CWC_CTX]
    mov w1, w25
    add x2, sp, #F_CELLS
    blr x24
9:  ldr x30, [sp, #F_LR]
    ret

; _cw_light(const CWC*, const u8 *packet, x2 bytes) -> 0 or -1. ClientboundLightUpdate: calls CWC_BEGIN,
; CWC_LIGHT per changed section, then CWC_END with 1
FN _cw_light
    PROLOGUE
Llight_pass:
    REWIND
    bl Lvarint
    str w0, [sp, #F_CX]
    bl Lvarint
    str w0, [sp, #F_CZ]
    cbz w28, 2f
    ldr x9, [x27, #CWC_BEGIN]
    cbz x9, 2f
    ldp w1, w2, [sp, #F_CX]
    ldr x0, [x27, #CWC_CTX]
    mov w3, #1
    blr x9
    cbnz w0, Lchunk_ok
2:  bl Llight
    ATEND
    cbnz w28, 1f
    mov w28, #1
    b Llight_pass
1:  CALL_END 1
    mov w0, #0
    LEAVE

; _cw_biomes(const CWC*, const u8 *packet, x2 bytes) -> 0 or -1. ClientboundChunksBiomes: per chunk a
; ChunkPos and a buffer of one biome container per section. Calls CWC_BIOME, then CWC_END with 2, per
; chunk. CWC_BEGIN is asked first.
FN _cw_biomes
    PROLOGUE
Lbiome_pass:
    REWIND
    bl Lcount
    str x0, [sp, #F_N]
1:  ldr x9, [sp, #F_N]
    cbz x9, 8f
    sub x9, x9, #1
    str x9, [sp, #F_N]
    bl Li64                         ; ChunkPos: x in the low half
    str x0, [sp, #F_CX]
    bl Lcount
    mov w9, #0x200000               ; at most 2 MiB each
    cmp x0, x9
    b.hi Lfail
    add x9, x19, x0
    stp x9, x20, [sp, #F_HGT]
    mov x20, x9
    cbz w28, 2f
    ldr x9, [x27, #CWC_BEGIN]
    cbz x9, 2f
    ldp w1, w2, [sp, #F_CX]
    ldr x0, [x27, #CWC_CTX]
    mov w3, #2
    blr x9
    cbnz w0, 5f
2:  str wzr, [sp, #F_I]
3:  mov w22, #1
    ldr w23, [x27, #CWC_NBIOMES]
    ldr x9, [x27, #CWC_BIOME]
    bl Lsection_part
    cbz x21, 4f
    ldr x9, [x27, #CWC_BIOME]
    ldr x0, [x27, #CWC_CTX]
    ldr w1, [sp, #F_I]
    mov x2, x21
    blr x9
4:  ldr w9, [sp, #F_I]
    add w9, w9, #1
    str w9, [sp, #F_I]
    ldr w10, [x27, #CWC_NSECT]
    cmp w9, w10
    b.lo 3b
    cbz w28, 5f
    CALL_END 2
5:  ldp x19, x20, [sp, #F_HGT]
    b 1b
8:  ATEND
    cbnz w28, 9f
    mov w28, #1
    b Lbiome_pass
9:  mov w0, #0
    LEAVE

; _cw_section_blocks(const CWC*, const u8 *packet, x2 bytes) -> 0 or -1. ClientboundSectionBlocksUpdate:
; SectionPos, then VarLongs state << 12 | x << 8 | z << 4 | y. Calls CWC_BLOCK for each, in order
FN _cw_section_blocks
    PROLOGUE
Lsb_pass:
    REWIND
    bl Li64
    asr x21, x0, #42                ; x 22 bits, z 22 bits, y 20 bits
    sbfx x22, x0, #0, #20
    sbfx x23, x0, #20, #22
    bl Lcount
    mov x24, x0
    cbz x24, 3f
1:  bl Lvarlong
    cbz w28, 2f
    ldr x9, [x27, #CWC_BLOCK]
    cbz x9, 2f
    lsr x4, x0, #12
    ldr w10, [x27, #CWC_NSTATES]
    cmp x4, x10
    csel x4, xzr, x4, hs
    ubfx w1, w0, #8, #4
    ubfx w3, w0, #4, #4
    and w2, w0, #15
    add w1, w1, w21, lsl #4
    add w2, w2, w22, lsl #4
    add w3, w3, w23, lsl #4
    ldr x0, [x27, #CWC_CTX]
    blr x9
2:  subs x24, x24, #1
    b.ne 1b
3:  ATEND
    cbnz w28, 4f
    mov w28, #1
    b Lsb_pass
4:  mov w0, #0
    LEAVE

; _cw_block(const CWC*, const u8 *packet, x2 bytes) -> 0 or -1. ClientboundBlockUpdate: BlockPos, VarInt state
FN _cw_block
    PROLOGUE
    REWIND
    bl Li64
    asr x21, x0, #38                ; x 26 bits, z 26 bits, y 12 bits
    sbfx x22, x0, #0, #12
    sbfx x23, x0, #12, #26
    bl Lvarint
    ATEND
    ldr x9, [x27, #CWC_BLOCK]
    cbz x9, 1f
    ldr w10, [x27, #CWC_NSTATES]
    cmp w0, w10
    csel w4, wzr, w0, hs
    mov w1, w21
    mov w2, w22
    mov w3, w23
    ldr x0, [x27, #CWC_CTX]
    blr x9
1:  mov w0, #0
    LEAVE

; _cw_forget(const CWC*, const u8 *packet, x2 bytes) -> 0 or -1. ClientboundForgetLevelChunk: ChunkPos
FN _cw_forget
    PROLOGUE
    REWIND
    bl Li64
    mov x21, x0
    ATEND
    ldr x9, [x27, #CWC_FORGET]
    cbz x9, 1f
    mov w1, w21
    lsr x2, x21, #32
    ldr x0, [x27, #CWC_CTX]
    blr x9
1:  mov w0, #0
    LEAVE

; _cw_nbt_skip(const u8 *p, const u8 *end) -> the byte after one network NBT value, or 0 if it is broken.
; Network form (buf.rs Reader::nbt): a type byte, then the payload without a name; type 0 is no tag.
; At most 512 levels deep. Without recursion: each open list or compound is one u64 on the stack.
FN _cw_nbt_skip
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #4096
    mov x5, sp                      ; open containers grow up from here
    mov x6, x5
    cmp x0, x1
    b.hs 90f
    ldrb w2, [x0], #1
    cbz w2, 99f
    ; a value of type w2 at x0
1:  sub x7, x1, x0                  ; bytes left
    cmp w2, #12
    b.hi 90f
    ADR x9, Lnbt_kind
    ldrb w3, [x9, x2]               ; fixed size, or 0x80 | how to read it
    tbnz w3, #7, 3f
    cmp x7, x3
    b.lo 90f
    add x0, x0, x3
2:  ; a value ended: what is around it?
    cmp x6, x5
    b.eq 99f
    ldr x4, [x6, #-8]
    cbz x4, 21f
    ; in a list: x4 = left << 8 | type, never 0 because the type is not 0
    subs x4, x4, #0x100
    b.lo 22f
    str x4, [x6, #-8]
    and w2, w4, #0xff
    b 1b
22: sub x6, x6, #8
    b 2b
21: ; in a compound: the next entry
    cmp x0, x1
    b.hs 90f
    ldrb w2, [x0], #1
    cbz w2, 22b
    sub x7, x1, x0
    cmp x7, #2
    b.lo 90f
    ldrh w3, [x0], #2
    rev16 w3, w3
    sub x7, x7, #2
    cmp x7, x3
    b.lo 90f
    add x0, x0, x3
    b 1b
3:  cmp w3, #0x82
    b.eq 5f                         ; compound
    b.hi 4f
    ; string: u16 length
    cmp x7, #2
    b.lo 90f
    ldrh w3, [x0], #2
    rev16 w3, w3
    sub x7, x7, #2
    cmp x7, x3
    b.lo 90f
    add x0, x0, x3
    b 2b
4:  cmp w3, #0x83
    b.eq 6f                         ; list
    ; array of 1 << (w3 - 0x84) bytes
    sub w3, w3, #0x84
    cmp x7, #4
    b.lo 90f
    ldr w4, [x0], #4
    rev w4, w4
    tbnz w4, #31, 90f
    lsl x4, x4, x3
    sub x7, x7, #4
    cmp x7, x4
    b.lo 90f
    add x0, x0, x4
    b 2b
5:  mov x4, #0
    b 7f
6:  cmp x7, #5
    b.lo 90f
    ldrb w2, [x0], #1
    ldr w4, [x0], #4
    rev w4, w4
    cmp w4, #0
    b.le 2b                         ; an empty list, whatever its type says
    cbz w2, 90f
    cmp w2, #12
    b.hi 90f
    ADR x9, Lnbt_kind
    ldrb w3, [x9, x2]
    tbnz w3, #7, 61f
    mul x4, x4, x3                  ; numbers: all at once
    sub x7, x1, x0
    cmp x7, x4
    b.lo 90f
    add x0, x0, x4
    b 2b
61: lsl x4, x4, #8
    orr x4, x4, x2
7:  sub x9, x6, x5
    cmp x9, #4096
    b.hs 90f
    str x4, [x6], #8
    b 2b
90: mov x0, #0
99: mov sp, x29
    ldp x29, x30, [sp], #16
    ret
.section __TEXT,__const
Lnbt_kind: ; by tag id: end, byte, short, int, long, float, double, byte[], string, list, compound, int[], long[]
    .byte 0, 1, 2, 4, 8, 4, 8, 0x84, 0x81, 0x83, 0x82, 0x86, 0x87
.text

; ---------------------------------------------------------------- writing
; x19 = cursor, x20 = end of the buffer. A full buffer leaves through Lfail.
Lput_varint: ; w0. Clobbers x0-x2
1:  cmp x19, x20
    b.hs Lfail
    and w1, w0, #0x7f
    lsr w0, w0, #7
    cbz w0, 2f
    orr w1, w1, #0x80
    strb w1, [x19], #1
    b 1b
2:  strb w1, [x19], #1
    ret
Lput64: ; x0. Clobbers x0, x1
    sub x1, x20, x19
    cmp x1, #8
    b.lo Lfail
    rev x0, x0
    str x0, [x19], #8
    ret
; x0 bytes at x1
Lput_bytes:
    sub x2, x20, x19
    cmp x2, x0
    b.lo Lfail
    mov x3, x30
    mov x2, x0
    mov x0, x19
    add x19, x19, x2
    str x3, [sp, #F_LR2]
    bl _memcpy
    ldr x30, [sp, #F_LR2]
    ret

; x21 = u16[4096] or 0 for all zero, w22 = 0 states or 1 biomes, w23 = registry size.
; The palette is in first-seen order and the smallest configuration is used (chunk.rs from_values).
Lput_paletted:
    str x30, [sp, #F_LR]
    add x9, sp, #F_PAL
    add x10, sp, #F_CELLS           ; u8 index per entry
    mov w11, #0                     ; palette length
    mov w12, #-1                    ; the value before, and its index
    mov w13, #0
    mov x14, #0
    cbnz x21, 1f
    strh wzr, [x9]
    mov w11, #1
    b 5f
1:  ldrh w15, [x21, x14, lsl #1]
    cmp w15, w12
    b.eq 4f
    mov w12, w15
    mov w13, #0
2:  cmp w13, w11
    b.hs 3f
    ldrh w16, [x9, w13, uxtw #1]
    cmp w16, w15
    b.eq 4f
    add w13, w13, #1
    b 2b
3:  cmp w11, #256
    b.eq 8f                         ; too many for a palette
    strh w15, [x9, w11, uxtw #1]
    add w11, w11, #1
4:  strb w13, [x10, x14]
    add x14, x14, #1
    cmp x14, #4096
    b.lo 1b
5:  mov w24, w11
    mov w0, w11
    bl Lceil_log2
    mov w25, w0
    cbz w25, 6f
    cbnz w22, 6f
    cmp w25, #4
    mov w9, #4
    csel w25, w9, w25, lo
6:  cmp x19, x20
    b.hs Lfail
    strb w25, [x19], #1
    cbz w25, 61f
    mov w0, w24
    bl Lput_varint
61: add x26, sp, #F_PAL
62: ldrh w0, [x26], #2
    bl Lput_varint
    subs w24, w24, #1
    b.ne 62b
    cbz w25, 9f
    ; pack the indices
    add x26, sp, #F_CELLS
    mov w24, #0                     ; 0: u8 indices, 1: u16 ids
    b 7f
8:  mov w0, w23
    bl Lceil_log2
    mov w9, #9                      ; more than 256 values need 9 bits whatever the registry says
    cmp w0, w9
    csel w25, w0, w9, hi
    cmp x19, x20
    b.hs Lfail
    strb w25, [x19], #1
    mov x26, x21
    mov w24, #1
7:  mov w9, #64
    udiv w9, w9, w25                ; per long
    mov w10, #4096
71: mov x0, #0
    mov w11, #0                     ; shift
    cmp w9, w10
    csel w12, w9, w10, lo
    sub w10, w10, w12
72: cbnz w24, 73f
    ldrb w13, [x26], #1
    b 74f
73: ldrh w13, [x26], #2
74: lsl x13, x13, x11
    orr x0, x0, x13
    add w11, w11, w25
    subs w12, w12, #1
    b.ne 72b
    bl Lput64
    cbnz w10, 71b
9:  ldr x30, [sp, #F_LR]
    ret

; x23 = const u8 *[], w24 = how many: writes nothing, returns x0 = bits with data, x1 = bits all zero
Llayer_masks:
    mov x0, #0
    mov x1, #0
    mov x2, #1
    cbz x23, 4f
    mov w3, #0
1:  ldr x4, [x23, w3, uxtw #3]
    cbz x4, 3f
    mov w5, #128
2:  ldp x6, x7, [x4], #16
    orr x6, x6, x7
    cbnz x6, 21f
    subs w5, w5, #1
    b.ne 2b
    orr x1, x1, x2
    b 3f
21: orr x0, x0, x2
3:  lsl x2, x2, #1
    add w3, w3, #1
    cmp w3, w24
    b.lo 1b
4:  ret

; x0 = up to 64 bits as a BitSet, without trailing zero bytes (buf.rs BitSet)
Lput_mask:
    str x30, [sp, #F_LR2]
    mov x3, x0
    clz x0, x0
    mov w1, #64
    sub w0, w1, w0
    add w0, w0, #7
    lsr w0, w0, #3
    mov w4, w0
    bl Lput_varint
1:  cbz w4, 2f
    cmp x19, x20
    b.hs Lfail
    strb w3, [x19], #1
    lsr x3, x3, #8
    sub w4, w4, #1
    b 1b
2:  ldr x30, [sp, #F_LR2]
    ret

; x21 = sky layers, x22 = block layers, w24 = how many: a whole LightData. An all-zero layer goes into
; the empty mask, a missing one into neither.
Lput_light:
    str x30, [sp, #F_LR]
    mov x23, x21
    bl Llayer_masks
    stp x0, x1, [sp, #F_MASKS]
    mov x23, x22
    bl Llayer_masks
    stp x0, x1, [sp, #F_MASKS+16]
    ldr x0, [sp, #F_MASKS]
    bl Lput_mask
    ldr x0, [sp, #F_MASKS+16]
    bl Lput_mask
    ldr x0, [sp, #F_MASKS+8]
    bl Lput_mask
    ldr x0, [sp, #F_MASKS+24]
    bl Lput_mask
    mov x23, x21
    ldr x25, [sp, #F_MASKS]
    bl Lput_layers
    mov x23, x22
    ldr x25, [sp, #F_MASKS+16]
    bl Lput_layers
    ldr x30, [sp, #F_LR]
    ret
Lput_layers: ; x23 = layers, x25 = which
    str x30, [sp, #F_I]
    fmov d0, x25
    cnt v0.8b, v0.8b
    addv b0, v0.8b
    fmov w0, s0
    bl Lput_varint
1:  cbz x25, 2f
    rbit x9, x25
    clz x9, x9
    ldr x26, [x23, x9, lsl #3]
    sub x10, x25, #1
    and x25, x25, x10
    mov w0, #2048
    bl Lput_varint
    mov x0, #2048
    mov x1, x26
    bl Lput_bytes
    b 1b
2:  ldr x30, [sp, #F_I]
    ret

; Puts the cursor and the end of a buffer into x19, x20 and keeps the start
.macro ENC_PROLOGUE buf, cap
    ENTER F_SIZE
    mov x27, x0
    mov x19, \buf
    add x20, x19, \cap
    str x19, [sp, #F_DATA]
.endm
.macro ENC_DONE
    ldr x0, [sp, #F_DATA]
    sub x0, x19, x0
    LEAVE
.endm

; _cw_enc_paletted(const u16 cells[4096] or 0, u8 *out, x2 capacity, w3 0 states or 1 biomes,
; w4 registry size) -> bytes written or -1
FN _cw_enc_paletted
    ENC_PROLOGUE x1, x2
    mov x21, x0
    mov w22, w3
    mov w23, w4
    bl Lput_paletted
    ENC_DONE

; _cw_enc_chunk(const CWE*, u8 *out, x2 capacity) -> bytes of a LevelChunkWithLight packet after its id, or -1
FN _cw_enc_chunk
    ENC_PROLOGUE x1, x2
    ldr x0, [x27, #CWE_CX]
    ror x0, x0, #32
    bl Lput64
    ; heightmaps
    ldr w0, [x27, #CWE_NHEIGHT]
    mov w21, w0
    ldr x22, [x27, #CWE_HEIGHTS]
    bl Lput_varint
    ldr w0, [x27, #CWE_NSECT]
    lsl w0, w0, #4
    add w0, w0, #1
    bl Lceil_log2
    mov w23, w0                     ; bits per height
1:  cbz w21, 3f
    ldp x0, x24, [x22], #16
    bl Lput_varint
    mov w9, #64
    udiv w25, w9, w23
    add w9, w25, #255
    udiv w0, w9, w25
    bl Lput_varint
    mov w26, #256
2:  mov x0, #0
    mov w9, #0
    cmp w25, w26
    csel w10, w25, w26, lo
    sub w26, w26, w10
21: ldrh w11, [x24], #2
    lsl x11, x11, x9
    orr x0, x0, x11
    add w9, w9, w23
    subs w10, w10, #1
    b.ne 21b
    bl Lput64
    cbnz w26, 2b
    sub w21, w21, #1
    b 1b
3:  ; the sections, five bytes further on, then moved back behind their length
    sub x9, x20, x19
    cmp x9, #5
    b.lo Lfail
    str x19, [sp, #F_HGT]
    add x19, x19, #5
    str wzr, [sp, #F_N]
4:  ldr w9, [sp, #F_N]
    ldr w10, [x27, #CWE_NSECT]
    cmp w9, w10
    b.hs 5f
    ldr x11, [x27, #CWE_COUNTS]
    ldr w11, [x11, w9, uxtw #2]
    rev16 w11, w11
    sub x12, x20, x19
    cmp x12, #4
    b.lo Lfail
    str w11, [x19], #4
    ldr x21, [x27, #CWE_STATES]
    ldr x21, [x21, w9, uxtw #3]
    mov w22, #0
    ldr w23, [x27, #CWE_NSTATES]
    bl Lput_paletted
    ldr w9, [sp, #F_N]
    ldr x21, [x27, #CWE_BIOMES]
    ldr x21, [x21, w9, uxtw #3]
    mov w22, #1
    ldr w23, [x27, #CWE_NBIOMES]
    bl Lput_paletted
    ldr w9, [sp, #F_N]
    add w9, w9, #1
    str w9, [sp, #F_N]
    b 4b
5:  ldr x21, [sp, #F_HGT]
    sub x22, x19, x21
    sub x22, x22, #5
    mov x19, x21
    mov w0, w22
    bl Lput_varint
    mov x0, x19
    add x1, x21, #5
    mov x2, x22
    add x19, x19, x22
    bl _memmove
    ; block entities
    ldr w0, [x27, #CWE_NBE]
    bl Lput_varint
    ldp x1, x0, [x27, #CWE_BES]
    cbz x0, 6f
    bl Lput_bytes
6:  ldp x21, x22, [x27, #CWE_SKY]
    ldr w24, [x27, #CWE_NSECT]
    add w24, w24, #2
    bl Lput_light
    ENC_DONE

; _cw_enc_light(i32 cx, i32 cz, const u8 *const *sky, const u8 *const *block, w4 layers (at most 64),
; u8 *out, x6 capacity) -> bytes of a LightUpdate packet after its id, or -1
FN _cw_enc_light
    ENC_PROLOGUE x5, x6
    mov w23, w1
    mov x21, x2
    mov x22, x3
    mov w24, w4
    bl Lput_varint
    mov w0, w23
    bl Lput_varint
    bl Lput_light
    ENC_DONE

; _cw_enc_section_blocks(i32 sx, i32 sy, i32 sz, const u32 *changes, w4 n, u8 *out, x6 capacity) -> bytes
; of a SectionBlocksUpdate packet or -1. A change is state << 12 | x << 8 | z << 4 | y
FN _cw_enc_section_blocks
    ENC_PROLOGUE x5, x6
    mov x21, x3
    mov w22, w4
    and x0, x0, #0x3fffff
    and x2, x2, #0x3fffff
    and x1, x1, #0xfffff
    orr x1, x1, x2, lsl #20
    orr x0, x1, x0, lsl #42
    bl Lput64
    mov w0, w22
    bl Lput_varint
1:  cbz w22, 2f
    ldr w0, [x21], #4
    bl Lput_varint
    sub w22, w22, #1
    b 1b
2:  ENC_DONE

; ---------------------------------------------------------------- chunk batches (chunk_batch.rs)
; _cw_batch_init(CWB*): 2 ms per chunk, weight 1
FN _cw_batch_init
    MOV64 x9, 0x413e848000000000    ; 2000000.0
    str x9, [x0, #CWB_AGG]
    mov w9, #1
    str x9, [x0, #CWB_WEIGHT]
    stp xzr, xzr, [x0, #CWB_START]
    str xzr, [x0, #CWB_LASTEND]
    ret

; _cw_batch_start(CWB*, u64 now): ChunkBatchStart
FN _cw_batch_start
    str x1, [x0, #CWB_START]
    str xzr, [x0, #CWB_BETWEEN]
    mov w9, #1
    str w9, [x0, #CWB_OPEN]
    ret

; _cw_batch_poll_start(CWB*, u64 now), _cw_batch_poll_end(CWB*, u64 now): around each round of packets, so
; the time the game spent on something else is not counted as time on the wire
FN _cw_batch_poll_start
    ldr w9, [x0, #CWB_OPEN]
    ldr x10, [x0, #CWB_LASTEND]
    cbz w9, 1f
    cbz x10, 1f
    subs x10, x1, x10
    b.lo 1f
    ldr x9, [x0, #CWB_BETWEEN]
    add x9, x9, x10
    str x9, [x0, #CWB_BETWEEN]
1:  ret
FN _cw_batch_poll_end
    str x1, [x0, #CWB_LASTEND]
    ret

; _cw_batch_finish(CWB*, w1 chunks, u64 now) -> s0 chunks per tick to ask for: ChunkBatchFinished
FN _cw_batch_finish
    ldr d1, [x0, #CWB_AGG]
    cmp w1, #0
    b.le 1f
    ldp x9, x10, [x0, #CWB_START]
    subs x9, x2, x9
    csel x9, xzr, x9, lo
    subs x9, x9, x10
    csel x9, xzr, x9, lo
    ucvtf d0, x9
    scvtf d2, w1
    fdiv d0, d0, d2                 ; this batch, per chunk
    fmov d3, #3.0
    fdiv d4, d1, d3
    fmul d5, d1, d3
    fcmp d0, d4                     ; clamped to a third and three times the average
    fcsel d0, d4, d0, mi
    fcmp d0, d5
    fcsel d0, d5, d0, gt
    ldr w9, [x0, #CWB_WEIGHT]
    ucvtf d2, w9
    fmul d1, d1, d2
    fadd d1, d1, d0
    fmov d3, #1.0
    fadd d2, d2, d3
    fdiv d1, d1, d2
    str d1, [x0, #CWB_AGG]
    add w9, w9, #1
    mov w10, #49
    cmp w9, w10
    csel w9, w9, w10, lo
    str w9, [x0, #CWB_WEIGHT]
1:  str wzr, [x0, #CWB_OPEN]
    str xzr, [x0, #CWB_BETWEEN]
    MOV64 x9, 0x415ab3f000000000    ; 7000000.0
    fmov d0, x9
    fdiv d0, d0, d1
    fcvt s0, d0
    ret
