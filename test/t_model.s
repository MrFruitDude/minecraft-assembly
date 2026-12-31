; model.s: see docs/PARITY-model.md "Tests". Expected values come from test/model_ref.py (a second
; implementation, written to build/t_model/ref_*.bin) and, when it is there, from Horizon itself
; (build/fixtures2/mdl_*.bin, docs/oracle/model.md).
.include "test.inc"
.include "parity.inc"

.set R_ROT, 80          ; mdl_quads.bin record
.set R_LOCK, 84
.set R_INDEX, 88
.set R_COUNT, 92
.set R_POS, 96
.set R_CULL, 176
.set R_SPRITE, 184
.set R_SIZE, 192
.set QD_UV, 48          ; docs/PARITY-model.md
.set QD_TILE, 80
.set QD_CULL, 82
.set QD_FACE, 83
.set QD_TINT, 84
.set QD_SHADE, 85
.set QD_FLAGS, 86
.set QD_LAYER, 87
.set QD_EMIT, 88
.set QD_SIZE, 96
.set BQ_SIZE, 48
.set QCAP, 4096

.macro EQ name, idx
    cset x0, eq
    CHECK "\name", \idx
.endm
; print format with up to 4 integer registers
.macro SAY text, a=xzr, b=xzr, c=xzr, d=xzr
    sub sp, sp, #32
    stp \a, \b, [sp]
    stp \c, \d, [sp, #16]
    CSTR x0, "\text"
    bl _printf
    add sp, sp, #32
.endm
.zerofill __DATA,__bss,qbuf,(QCAP * QD_SIZE),4
.zerofill __DATA,__bss,mq,272,4
.zerofill __DATA,__bss,v_len,8,3
.text

; fnv(x0 state, x1 bytes, x2 n) -> x0. Clobbers x3, x4.
fnv:
    MOV64 x3, 0x100000001b3
1:  cbz x2, 2f
    ldrb w4, [x1], #1
    eor x0, x0, x4
    mul x0, x0, x3
    sub x2, x2, #1
    b 1b
2:  ret
.macro FNV0 r
    MOV64 \r, 0xcbf29ce484222325
.endm

; file(x0 path) -> x0 bytes or 0, length in v_len
file:
    ADR x1, v_len
    str xzr, [x1]
    b _rt_read_file

; t_quads(x0 path): every record against _model_bake, floats bit for bit
t_quads:
    ENTER 16
    mov x28, x0
    bl file
    cbz x0, 90f
    mov x19, x0
    ADR x8, v_len
    ldr x8, [x8]
    mov x9, #R_SIZE
    udiv x20, x8, x9
    mov x21, #0                     ; record
    mov x24, #0                     ; quads
    mov x25, #0                     ; bakes
1:  cmp x21, x20
    b.hs 9f
    ldr w8, [x19, #R_INDEX]
    cbnz w8, 2f
    mov x0, x19
    ldr w1, [x19, #R_ROT]
    ldr w2, [x19, #R_LOCK]
    ADR x3, qbuf
    mov w4, #QCAP
    CKCALL _model_bake
    mov w23, w0
    add x25, x25, #1
    ldr w8, [x19, #R_COUNT]
    cmp w0, w8
    EQ "quads of a bake", x21
    ADR x22, qbuf
2:  ldr w8, [x19, #R_COUNT]
    cbz w8, 7f
    ldr w9, [x19, #R_INDEX]
    cmp w9, w23
    b.hs 7f
    add x24, x24, #1
    mov x26, #0
    add x9, x19, #R_POS
    mov w8, #0
3:  ldr w10, [x9, w8, uxtw #2]
    ldr w11, [x22, w8, uxtw #2]
    eor w10, w10, w11
    orr x26, x26, x10
    add w8, w8, #1
    cmp w8, #12
    b.lo 3b
    cmp x26, #0
    EQ "positions", x21
    mov x26, #0
    add x9, x19, #R_POS
    mov w8, #12
4:  ldr w10, [x9, w8, uxtw #2]
    ldr w11, [x22, w8, uxtw #2]
    eor w10, w10, w11
    orr x26, x26, x10
    add w8, w8, #1
    cmp w8, #20
    b.lo 4b
    cmp x26, #0
    EQ "uv", x21
    add x26, x19, #R_CULL
    ldrb w8, [x26]
    ldrb w9, [x22, #QD_CULL]
    cmp w8, w9
    EQ "cull face", x21
    ldrb w8, [x26, #1]
    ldrb w9, [x22, #QD_FACE]
    cmp w8, w9
    EQ "facing", x21
    ldrb w8, [x26, #2]
    ldrb w9, [x22, #QD_TINT]
    cmp w8, w9
    EQ "tint index", x21
    ldrb w8, [x26, #3]
    ldrb w9, [x22, #QD_SHADE]
    cmp w8, w9
    EQ "shade direction", x21
    ldrb w8, [x26, #4]
    ldrb w9, [x22, #QD_EMIT]
    cmp w8, w9
    EQ "light emission", x21
    ldrb w8, [x26, #5]
    ldrb w9, [x22, #QD_LAYER]
    cmp w8, w9
    EQ "layer", x21
    ldrb w8, [x26, #6]              ; partial, cubic(false), cubic(true): flags 8, 4, 16
    ldrb w9, [x26, #7]
    lsl w8, w8, #3
    and w10, w9, #1
    orr w8, w8, w10, lsl #2
    and w10, w9, #2
    orr w8, w8, w10, lsl #3
    ldrb w9, [x22, #QD_FLAGS]
    mov w10, #28
    and w9, w9, w10
    cmp w8, w9
    EQ "shape", x21
    ldr x27, [x19, #R_SPRITE]
    cbz x27, 6f
    ldrh w0, [x22, #QD_TILE]
    CKCALL _model_tile_info
    ldr x26, [x0]
    mov x0, x26
    bl _strlen
    mov x2, x0
    mov x1, x26
    FNV0 x0
    bl fnv
    cmp x0, x27
    EQ "sprite", x21
6:  add x22, x22, #QD_SIZE
7:  add x19, x19, #R_SIZE
    add x21, x21, #1
    b 1b
9:  SAY "%s: %lld bakes, %lld quads\n", x28, x25, x24
    LEAVE
90: SAY "%s: SKIP, not there\n", x28
    LEAVE

.section __TEXT,__const
.p2align 2
t_pos: .long 0,0,0, 1,64,1, -1,-60,5, 123,70,-456, -30000000,319,29999999
.text
; t_select(x0 path of mdl_select, x1 path of the mesh hashes or 0): _model_quads for every state at five
; positions
t_select:
    ENTER 16
    mov x28, x0
    mov x27, x1
    bl file
    cbz x0, 90f
    mov x19, x0
    ADR x8, v_len
    ldr x8, [x8]
    lsr x20, x8, #5
    mov x26, #0
    cbz x27, 1f
    mov x0, x27
    bl file
    mov x26, x0
    cmp x0, #0
    cset x0, ne
    CHECK "mesh hashes", #0
1:  mov x21, #0
    mov x25, #0
2:  cmp x21, x20
    b.hs 9f
    ldp w0, w8, [x19]
    mov w22, w0
    mov w9, #12
    ADR x10, t_pos
    umaddl x10, w8, w9, x10
    ldp w1, w2, [x10]
    ldr w3, [x10, #8]
    ADR x4, mq
    CKCALL _model_quads
    ADR x23, mq
    ldr w8, [x23]
    cmp w0, w8
    EQ "run count", x21
    mov w0, w22
    bl _st_rec
    ldrb w24, [x0, #ST_RENDER]
    ; quads of all runs, and their hash
    ldr w22, [x23]
    add x9, x23, #16
    mov x10, #0
    FNV0 x0
3:  cbz w22, 5f
    ldp x11, x12, [x9], #16
    add x10, x10, x12
4:  cbz x12, 45f
    mov x1, x11                     ; BQ_POS and BQ_UV
    mov x2, #32
    bl fnv
    ldrb w5, [x11, #32]             ; face, cull, layer, tint, emission, shade direction
    ldrb w6, [x11, #33]
    ldrb w7, [x11, #34]
    ldrb w8, [x11, #35]
    ldrb w13, [x11, #39]
    ldrb w14, [x11, #38]
    lsr w14, w14, #5
.irp r, x5, x6, x7, x8, x13, x14
    eor x0, x0, \r
    mul x0, x0, x3
.endr
    add x11, x11, #BQ_SIZE
    sub x12, x12, #1
    b 4b
45: sub w22, w22, #1
    b 3b
5:  add x25, x25, x10
    mov x22, x0
    cbnz w24, 6f
    ldr w8, [x19, #12]
    cmp x10, x8
    EQ "quads of a state", x21
6:  cbz x26, 7f
    ldr x8, [x26, x21, lsl #3]
    cmp x8, x22
    EQ "mesh records", x21
7:  ldr w8, [x19, #24]
    ldrh w9, [x19, #28]
    ldr w10, [x23, #8]
    ldrh w11, [x23, #12]
    cmp w8, w10
    ccmp w9, w11, #0, eq
    EQ "jitter", x21
    add x19, x19, #32
    add x21, x21, #1
    b 2b
9:  SAY "%s: %lld lookups, %lld quads\n", x28, x21, x25
    LEAVE
90: SAY "%s: SKIP, not there\n", x28
    LEAVE

; t_particle(x0 path)
t_particle:
    ENTER
    mov x28, x0
    bl file
    cbz x0, 90f
    mov x19, x0
    ADR x8, v_len
    ldr x8, [x8]
    mov x9, #80
    udiv x20, x8, x9
    mov x23, #0
    mov x21, #0
1:  cmp x21, x20
    b.hs 9f
    mov w0, w21
    CKCALL _model_particle
    CKCALL _model_tile_info
    mov x22, x0                     ; TI
    ldr x0, [x0]
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    mov w0, w21                     ; another name: only for the same picture
    bl _model_particle
    mov x1, x19
    bl same_picture
    cmp w0, #1
    EQ "particle", x21
    add x23, x23, #1
2:  add x19, x19, #80
    add x21, x21, #1
    b 1b
9:  SAY "%s: %lld states, %lld by the other name of the same picture\n", x28, x21, x23
    LEAVE
90: SAY "%s: SKIP, not there\n", x28
    LEAVE

; tile_px(w0 id) -> x0 its first frame in v_arr, x1 bytes
tile_px:
    lsr w8, w0, #14
    and w9, w0, #0x3fff
    mov w1, #1024
    mov w10, #0x4000
    cmp w8, #2
    csel w1, w10, w1, eq
    ADR x10, v_arr
    ldr x10, [x10, w8, uxtw #3]
    umaddl x0, w9, w1, x10
    ret

; same_picture(w0 tile, x1 sprite name) -> w0 1 when Horizon keeps both on one layer (sprites.rs: still
; pictures with equal texels and mipmap settings): neither is animated, same array, flags, mipmap rule,
; cutoff bias, size and texels
same_picture:
    ENTER
    mov w19, w0
    mov x0, x1
    bl _model_tile_find
    tbnz w0, #31, 9f
    mov w20, w0
    eor w8, w19, w20
    lsr w8, w8, #14
    cbnz w8, 9f
    mov w0, w19
    bl _model_tile_info
    ldp x21, x22, [x0, #8]
    mov w0, w20
    bl _model_tile_info
    ldp x8, x9, [x0, #8]
    cmp x21, x8
    ccmp x22, x9, #0, eq
    b.ne 9f
    tbnz w21, #2, 9f                ; animated
    mov w0, w19
    bl tile_px
    mov x21, x0
    mov w0, w20
    bl tile_px
    mov x2, x1
    mov x1, x21
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
9:  mov w0, #0
    LEAVE

; t_same: same_picture must refuse other texels, animated tiles and unknown names
.macro PAIR a, b, want
    CSTR x0, "\a"
    bl _model_tile_find
    CSTR x1, "\b"
    bl same_picture
    cmp w0, #\want
    EQ "same picture", #\want
.endm
t_same:
    ENTER
    PAIR "block/obsidian", "block/enchanting_table_bottom", 1
    PAIR "block/obsidian", "block/stone", 0
    PAIR "block/obsidian", "block/nothing_here", 0
    PAIR "block/water_still", "block/water_still", 0
    PAIR "block/stone", "block/oak_sign", 0
    LEAVE

; ---------------------------------------------------------------- items
.set IQ_SELITEM, 52
.set IQ_SIZE, 96
.set IL_COUNT, 8
.set IL_KIND, 12
.set IL_MAT, 16
.set IL_TINTS, 80
.set IL_LIGHT, 112
.set IL_NFLAT, 113
.set IL_PARTICLE, 114
.set IL_SPECIAL, 128
.set IL_SIZE, 160
.section __DATA,__data
.p2align 3
; the questions of ASK in model_ref.py, as IQ records (docs/PARITY-model.md); the first is a NULL
t_iq:
    .space IQ_SIZE
    .long 1, 0                      ; using_item
    .float 0.6, 18, 7, 0, 0
    .long 0
    .quad 0, 0
    .space 48
    .long 2 + 4 + 8, 1              ; broken, cast, has_component; arrow
    .float 0, 0, 0, 0.3, 0.4
    .long 1
    .quad s_gold, 0
    .long 0x3366cc, 0
    .space 40
    .long 0, 2                      ; rocket
    .float 0, 0, 3, 0.99, 0.99
    .long 2
    .quad s_amethyst, s_three
    .long 0, 0, 1225
    .space 36
.section __TEXT,__cstring,cstring_literals
s_gold: .asciz "minecraft:gold"
s_amethyst: .asciz "amethyst"
s_three: .asciz "3"
.zerofill __DATA,__bss,ils,(16 * IL_SIZE),4
.text
; hash(x0 cstr) -> w0
hash:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _strlen
    mov x2, x0
    mov x1, x19
    FNV0 x0
    bl fnv
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; t_items(x0 path of mdl_item)
t_items:
    ENTER 16
    mov x28, x0
    bl file
    cbz x0, 90f
    mov x19, x0
    ADR x8, v_len
    ldr x8, [x8]
    mov x9, #176
    udiv x20, x8, x9
    CSTR x0, "minecraft:apple"
    bl _item_find
    ADR x8, t_iq
    str w0, [x8, #IQ_SIZE * 3 + IQ_SELITEM]
    mov x21, #0
    mov x27, #0
1:  cmp x21, x20
    b.hs 9f
    ldr w22, [x19, #8]
    cbnz w22, 2f
    ldp w0, w1, [x19]
    ldr w8, [x19, #140]
    mov w9, #IQ_SIZE
    ADR x2, t_iq
    umaddl x2, w8, w9, x2
    cmp w8, #0
    csel x2, xzr, x2, eq
    ADR x3, ils
    mov w4, #16
    CKCALL _model_item
    ldr w8, [x19, #12]
    cmp w0, w8
    EQ "layers of an item", x21
2:  ldr w8, [x19, #12]
    cbz w8, 8f
    add x27, x27, #1
    ADR x23, ils
    mov w9, #IL_SIZE
    umaddl x23, w22, w9, x23
    ldr w8, [x19, #16]
    ldr w9, [x23, #IL_KIND]
    cmp w8, w9
    EQ "layer kind", x21
    ldr w8, [x19, #20]
    ldr w9, [x23, #IL_COUNT]
    cmp w8, w9
    EQ "layer quads", x21
    add x9, x19, #24                ; equal as numbers: -0 is 0
    add x10, x23, #IL_MAT
    movi v3.16b, #255
    mov w11, #4
3:  ldr q0, [x9], #16
    ldr q1, [x10], #16
    fcmeq v0.4s, v0.4s, v1.4s
    and v3.16b, v3.16b, v0.16b
    subs w11, w11, #1
    b.ne 3b
    uminv s3, v3.4s
    fmov w8, s3
    cmn w8, #1
    EQ "layer matrix", x21
    add x9, x19, #88                ; tints
    ldp q0, q1, [x9]
    ldp q2, q3, [x23, #IL_TINTS]
    cmeq v0.4s, v0.4s, v2.4s
    cmeq v1.4s, v1.4s, v3.4s
    and v0.16b, v0.16b, v1.16b
    uminv s0, v0.4s
    fmov w8, s0
    cmn w8, #1
    EQ "layer tints", x21
    ldr w8, [x19, #120]
    ldrb w9, [x23, #IL_LIGHT]
    cmp w8, w9
    EQ "gui light", x21
    ; positions and UVs: of the fronts and backs when every corner lies in the middle sixteenth
    ; (z 7.5/16 to 8.5/16), else of all quads: tools/oracle2 models.rs. The sides of a second sprite
    ; layer stick out by 0.001/16 (item_bake.rs side_faces), so items with two are hashed in full.
    ldr w8, [x23, #IL_KIND]
    cmp w8, #2
    b.eq 5f
    ldr x24, [x23]
    ldr w25, [x23, #IL_COUNT]
    mov w26, #1
    fmov s2, #0.46875
    fmov s3, #0.53125
    mov x9, x24
    mov w10, w25
41: cbz w10, 43f
.irp i, 0, 1, 2, 3
    ldr s0, [x9, #12*\i + 8]
    fcmp s0, s2
    csel w26, wzr, w26, mi
    fcmp s0, s3
    csel w26, wzr, w26, gt
.endr
    add x9, x9, #QD_SIZE
    sub w10, w10, #1
    b 41b
43: FNV0 x0
4:  cbz w25, 45f
    ldrb w8, [x24, #QD_FACE]
    cmp w8, #FACE_NORTH
    ccmp w8, #FACE_SOUTH, #4, ne
    ccmp w26, #0, #4, ne
    b.ne 44f                        ; the thin side of a sprite
    mov x1, x24
    mov x2, #80
    bl fnv
44: add x24, x24, #QD_SIZE
    sub w25, w25, #1
    b 4b
45: ldur x8, [x19, #124]
    cmp x0, x8
    EQ "layer geometry", x21
    ldur x26, [x19, #132]
    cbz x26, 8f                     ; the rest is only in model_ref.py's file
    FNV0 x0
    ldr x24, [x23]
    ldr w25, [x23, #IL_COUNT]
46: cbz w25, 47f
    mov x1, x24
    mov x2, #80
    bl fnv
    add x24, x24, #QD_SIZE
    sub w25, w25, #1
    b 46b
47: str x0, [sp]
    ldr x24, [x23]
    ldr w25, [x23, #IL_COUNT]
48: cbz w25, 49f
    ldr x0, [sp]
    MOV64 x3, 0x100000001b3
.irp o, QD_CULL, QD_FACE, QD_TINT, QD_SHADE, QD_LAYER
    ldrb w8, [x24, #\o]
    eor x0, x0, x8
    mul x0, x0, x3
.endr
    str x0, [sp]
    ldrh w0, [x24, #QD_TILE]
    bl _model_tile_info
    ldr x0, [x0]
    str x0, [sp, #8]
    bl _strlen
    mov x2, x0
    ldp x0, x1, [sp]
    bl fnv
    str x0, [sp]
    add x24, x24, #QD_SIZE
    sub w25, w25, #1
    b 48b
49: ldr x0, [sp]
    cmp x0, x26
    EQ "every quad of a layer", x21
5:  ldr w26, [x19, #144]
    cbz w26, 8f
    ldrh w0, [x23, #IL_PARTICLE]
    CKCALL _model_tile_info
    ldr x0, [x0]
    bl hash
    cmp w0, w26
    EQ "item particle", x21
    ldr x0, [x23, #IL_SPECIAL]
    cbnz x0, 6f
    CSTR x0, ""
6:  bl hash
    ldr w8, [x19, #148]
    cmp w0, w8
    EQ "special type", x21
8:  add x19, x19, #176
    add x21, x21, #1
    b 1b
9:  SAY "%s: %lld layers\n", x28, x27
    LEAVE
90: SAY "%s: SKIP, not there\n", x28
    LEAVE

; ---------------------------------------------------------------- broken and odd input
; Our own files in an archive built in memory. No textures: every tile is the missing one.
.macro ZF path, text
.section __TEXT,__cstring,cstring_literals
Lzp\@: .asciz "\path"
Lzt\@: .asciz "\text"
.section __DATA,__const
    .quad Lzp\@, Lzt\@, 0
.endm
.macro ZB path, bytes:vararg
.section __TEXT,__cstring,cstring_literals
Lzp\@: .asciz "\path"
.section __TEXT,__const
Lzt\@: .byte \bytes
Lze\@:
.section __DATA,__const
    .quad Lzp\@, Lzt\@, Lze\@ - Lzt\@
.endm
.macro WANT state, quads
.section __TEXT,__cstring,cstring_literals
Lws\@: .asciz "minecraft:\state"
.section __DATA,__const
    .quad Lws\@, \quads
.endm
.section __DATA,__const
.p2align 3
t_files:
    ZF "models/m/one.json", "{\"textures\":{\"t\":\"block/none\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,16,16],\"faces\":{\"up\":{\"texture\":\"#t\"}}}]}"
    ZF "models/m/two.json", "{\"textures\":{\"t\":\"block/none\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,16,16],\"faces\":{\"up\":{\"texture\":\"#t\"},\"down\":{\"texture\":\"#t\"}}}]}"
    ZF "models/m/three.json", "{\"textures\":{\"t\":\"block/none\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,16,16],\"faces\":{\"up\":{\"texture\":\"#t\"},\"down\":{\"texture\":\"#t\"},\"north\":{\"texture\":\"#t\"}}}]}"
    ZF "models/m/four.json", "{\"textures\":{\"t\":\"block/none\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,16,16],\"faces\":{\"up\":{\"texture\":\"#t\"},\"down\":{\"texture\":\"#t\"},\"north\":{\"texture\":\"#t\"},\"south\":{\"texture\":\"#t\"}}}]}"
    ZF "models/m/eight.json", "{\"textures\":{\"t\":\"block/none\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,16,16],\"faces\":{\"up\":{\"texture\":\"#t\"},\"down\":{\"texture\":\"#t\"},\"north\":{\"texture\":\"#t\"},\"south\":{\"texture\":\"#t\"},\"west\":{\"texture\":\"#t\"},\"east\":{\"texture\":\"#t\"}}},{\"from\":[4,0,0],\"to\":[16,16,16],\"faces\":{\"up\":{\"texture\":\"#t\"},\"down\":{\"texture\":\"#t\"}}}]}"
    ZF "models/m/cyc1.json", "{\"parent\":\"m/cyc2\"}"
    ZF "models/m/cyc2.json", "{\"parent\":\"m/cyc1\"}"
    ZF "models/m/loop.json", "{\"textures\":{\"t\":\"#b\",\"b\":\"#t\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,16,16],\"faces\":{\"up\":{\"texture\":\"#t\"}}}]}"
    ZF "models/m/bad.json", "{\"textures\":{\"t\":\"block/none\"},\"elements\":[{\"from\":[-17,0,0],\"to\":[16,16,16],\"faces\":{\"up\":{\"texture\":\"#t\"}}}]}"
    ZF "models/m/none.json", "{\"elements\":[]}"
    ZF "models/m/child.json", "{\"parent\":\"m/two\",\"ambientocclusion\":false}"
    ZF "blockstates/stone.json", "{\"variants\":{\"\":{\"model\":\"m/one\"}}}"
    ZF "blockstates/oak_log.json", "{\"variants\":{\"axis=x\":{\"model\":\"m/two\"},\"axis=q\":{\"model\":\"m/three\"},\"colour=red\":{\"model\":\"m/three\"},\"axis=y\":[{\"model\":\"m/four\",\"weight\":2}]}}"
    ZF "blockstates/birch_log.json", "{\"variants\":{\"axis=x\":{\"model\":\"m/one\"},\"\":{\"model\":\"m/two\"}}}"
    ZF "blockstates/cobblestone.json", "{\"variants\":{\"\":{\"model\":\"m/one\"}}"
    ZF "blockstates/glass.json", "{\"variants\":{\"\":{\"model\":\"m/cyc1\"}}}"
    ZF "blockstates/andesite.json", "{\"variants\":{\"\":[{\"model\":\"m/one\",\"weight\":0}]}}"
    ZF "blockstates/granite.json", "{\"variants\":{\"\":{\"model\":\"m/one\",\"x\":45}}}"
    ZF "blockstates/diorite.json", "{\"variants\":{\"\":{\"model\":\"m/loop\",\"y\":-90}}}"
    ZF "blockstates/tuff.json", "{\"variants\":{}}"
    ZF "blockstates/bricks.json", "{}"
    ZF "blockstates/oak_fence.json", "{\"multipart\":[{\"apply\":{\"model\":\"m/one\"}},{\"when\":{\"north\":\"true\"},\"apply\":{\"model\":\"m/two\"}},{\"when\":{\"OR\":[{\"east\":\"true\"},{\"west\":true}]},\"apply\":{\"model\":\"m/four\"}},{\"when\":{\"AND\":[{\"south\":\"!false\"},{\"north\":\"false\"}]},\"apply\":{\"model\":\"m/eight\"}}]}"
    ZF "blockstates/spruce_fence.json", "{\"multipart\":[{\"when\":{\"north\":\"yes\"},\"apply\":{\"model\":\"m/one\"}}]}"
    ZF "blockstates/birch_fence.json", "{\"multipart\":[{\"when\":{\"north\":\"true|\"},\"apply\":{\"model\":\"m/one\"}}]}"
    ZF "blockstates/jungle_fence.json", "{\"multipart\":[{\"when\":{\"north\":\"true\"},\"apply\":{\"model\":\"m/one\"}}]}"
    ZF "blockstates/acacia_fence.json", "{\"multipart\":[{\"when\":{\"north\":\"false|true\"},\"apply\":[{\"model\":\"m/one\"},{\"model\":\"m/one\",\"weight\":5}]}]}"
    ZF "blockstates/polished_andesite.json", "{\"variants\":{\"\":{\"model\":\"m/bad\"}}}"
    ZF "blockstates/polished_granite.json", "{\"variants\":{\"\":{\"model\":\"minecraft:m/one\"}}}"
    ZF "blockstates/polished_diorite.json", "{\"variants\":{\"\":{\"model\":\"m/none\"}}}"
    ZF "blockstates/calcite.json", "{\"variants\":{\"\":{\"model\":\"m/child\"}}}"
    ZF "blockstates/dripstone_block.json", "{\"variants\":{\"\":{\"model\":\"m/nofile\"}}}"
    ZF "blockstates/obsidian.json", "[1,2"
    ZF "blockstates/clay.json", "{\"variants\":{\"\":{\"model\":7}}}"
    ZB "textures/item/stick.png", 137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,2,0,0,0,2,8,6,0,0,0,114,182,13,36,0,0,0,17,73,68,65,84,120,218,99,96,0,130,255,64,0,38,64,0,0,81,192,11,245,243,203,58,51,0,0,0,0,73,69,78,68,174,66,96,130
    ZB "textures/item/one.png", 137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,1,0,0,0,1,8,6,0,0,0,31,21,196,137,0,0,0,11,73,68,65,84,120,218,99,248,15,4,0,9,251,3,253,104,250,28,204,0,0,0,0,73,69,78,68,174,66,96,130
    ZB "textures/item/full.png", 137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,2,0,0,0,2,8,6,0,0,0,114,182,13,36,0,0,0,14,73,68,65,84,120,218,99,248,15,5,12,48,6,0,143,130,15,241,33,205,24,39,0,0,0,0,73,69,78,68,174,66,96,130
    ZB "textures/block/a.png", 137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,16,0,0,0,16,8,6,0,0,0,31,243,255,97,0,0,0,25,73,68,65,84,120,218,99,224,100,96,248,79,9,102,24,53,96,212,128,81,3,134,139,1,0,242,90,8,16,28,20,120,159,0,0,0,0,73,69,78,68,174,66,96,130
    ZB "textures/block/steps.png", 137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,16,0,0,0,48,8,6,0,0,0,24,95,250,87,0,0,0,48,73,68,65,84,120,218,237,204,177,17,0,0,8,194,64,116,255,157,149,29,232,184,20,73,249,146,116,97,0,0,0,37,192,120,73,0,0,0,61,192,122,73,0,0,0,53,192,3,134,180,0,46,48,139,86,195,0,0,0,0,73,69,78,68,174,66,96,130
    ZB "textures/block/blend.png", 137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,16,0,0,0,32,8,6,0,0,0,27,137,248,204,0,0,0,39,73,68,65,84,120,218,99,96,96,96,248,79,33,30,53,96,212,128,81,3,134,137,1,39,128,4,37,120,212,128,81,3,70,13,24,54,6,0,0,232,52,198,31,85,164,136,198,0,0,0,0,73,69,78,68,174,66,96,130
    ZB "textures/block/hold.png", 137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82,0,0,0,16,0,0,0,32,8,6,0,0,0,27,137,248,204,0,0,0,39,73,68,65,84,120,218,99,96,96,96,248,79,33,30,53,96,212,128,81,3,134,137,1,39,128,4,37,120,212,128,81,3,70,13,24,54,6,0,0,232,52,198,31,85,164,136,198,0,0,0,0,73,69,78,68,174,66,96,130
    ZF "textures/block/steps.png.mcmeta", "{\"animation\":{\"frames\":[{\"index\":2,\"time\":8},{\"index\":1,\"time\":3},{\"index\":1,\"time\":2},0]}}"
    ZF "textures/block/blend.png.mcmeta", "{\"animation\":{\"frametime\":4,\"interpolate\":true}}"
    ZF "textures/block/hold.png.mcmeta", "{\"animation\":{\"frametime\":4}}"
    ZF "atlases/blocks.json", "{\"sources\":[{\"type\":\"minecraft:directory\",\"source\":\"block\",\"prefix\":\"block/\"}]}"
    ZF "atlases/items.json", "{\"sources\":[{\"type\":\"minecraft:directory\",\"source\":\"item\",\"prefix\":\"item/\"}]}"
    ZF "models/item/generated.json", "{\"parent\":\"builtin/generated\",\"display\":{\"gui\":{\"scale\":[2,2,2]},\"ground\":{\"translation\":[0,2,0],\"scale\":[0.5,0.5,0.5]}}}"
    ZF "models/item/stick.json", "{\"parent\":\"item/generated\",\"textures\":{\"layer0\":\"item/stick\"}}"
    ZF "models/item/one.json", "{\"parent\":\"item/generated\",\"textures\":{\"layer0\":\"item/one\"}}"
    ZF "models/item/full.json", "{\"parent\":\"item/generated\",\"textures\":{\"layer0\":\"item/full\"}}"
    ZF "models/m/slab.json", "{\"textures\":{\"particle\":\"#side\",\"side\":\"block/absent\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,8,16],\"faces\":{\"up\":{\"texture\":\"#side\"},\"down\":{\"texture\":\"#side\",\"cullface\":\"down\"}}}]}"
    ZF "models/m/plain.json", "{\"textures\":{\"a\":\"block/a\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,16,16],\"light_emission\":6,\"faces\":{\"up\":{\"texture\":\"#a\"}}}]}"
    ZF "models/m/south.json", "{\"textures\":{\"a\":\"block/a\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,16,16],\"light_emission\":4,\"faces\":{\"south\":{\"texture\":\"#a\",\"light_emission\":11}}}]}"
    ZF "models/m/alias.json", "{\"textures\":{\"s0\":\"#s1\",\"s1\":\"#s2\",\"s2\":\"#s3\",\"s3\":\"#s4\",\"s4\":\"#s5\",\"s5\":\"#s6\",\"s6\":\"#s7\",\"s7\":\"#s8\",\"s8\":\"#s9\",\"s9\":\"#s10\",\"s10\":\"#s11\",\"s11\":\"#s12\",\"s12\":\"#s13\",\"s13\":\"#s14\",\"s14\":\"#s15\",\"s15\":\"#s16\",\"s16\":\"#s17\",\"s17\":\"#s18\",\"s18\":\"#s19\",\"s19\":\"block/a\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,16,16],\"faces\":{\"up\":{\"texture\":\"#s0\"}}}]}"
    ZF "models/m/c0.json", "{\"parent\":\"m/c1\"}"
    ZF "models/m/c1.json", "{\"parent\":\"m/c2\"}"
    ZF "models/m/c2.json", "{\"parent\":\"m/c3\"}"
    ZF "models/m/c3.json", "{\"parent\":\"m/c4\"}"
    ZF "models/m/c4.json", "{\"parent\":\"m/c5\"}"
    ZF "models/m/c5.json", "{\"parent\":\"m/c6\"}"
    ZF "models/m/c6.json", "{\"parent\":\"m/c7\"}"
    ZF "models/m/c7.json", "{\"parent\":\"m/c8\"}"
    ZF "models/m/c8.json", "{\"parent\":\"m/c9\"}"
    ZF "models/m/c9.json", "{\"parent\":\"m/c10\"}"
    ZF "models/m/c10.json", "{\"parent\":\"m/c11\"}"
    ZF "models/m/c11.json", "{\"parent\":\"m/c12\"}"
    ZF "models/m/c12.json", "{\"parent\":\"m/c13\"}"
    ZF "models/m/c13.json", "{\"parent\":\"m/c14\"}"
    ZF "models/m/c14.json", "{\"parent\":\"m/c15\"}"
    ZF "models/m/c15.json", "{\"parent\":\"m/c16\"}"
    ZF "models/m/c16.json", "{\"parent\":\"m/c17\"}"
    ZF "models/m/c17.json", "{\"parent\":\"m/c18\"}"
    ZF "models/m/c18.json", "{\"parent\":\"m/c19\"}"
    ZF "models/m/c19.json", "{\"parent\":\"m/one\"}"
    ZF "items/stick.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"item/stick\"}}"
    ZF "items/diamond.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"item/one\"}}"
    ZF "items/emerald.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"item/full\"}}"
    ZF "items/bread.json", "{\"model\":{\"type\":"
    ZF "items/bone.json", "{\"model\":{\"type\":\"minecraft:nonsense\"}}"
    ZF "items/coal.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"m/nofile\"}}"
    ZF "items/book.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"m/cyc1\"}}"
    ZF "items/brick.json", "{\"model\":{\"type\":\"minecraft:composite\",\"models\":[{\"type\":\"minecraft:model\",\"model\":\"m/two\"},{\"type\":\"minecraft:model\",\"model\":\"m/nofile\"}]}}"
    ZF "items/bowl.json", "{\"model\":{\"type\":\"minecraft:composite\",\"models\":[{\"type\":\"minecraft:model\",\"model\":\"m/two\"},{\"type\":\"minecraft:nonsense\"}]}}"
    ZF "items/string.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"m/two\",\"transformation\":{\"translation\":[0,0,0],\"left_rotation\":{\"angle\":1.5707964,\"axis\":[0,0,1]},\"scale\":[1,1,1],\"right_rotation\":[0,0,0,1]}}}"
    ZF "items/sugar.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"m/two\",\"transformation\":{\"translation\":[0,0,0],\"left_rotation\":{\"angle\":-4.712389,\"axis\":[0,0,1]},\"scale\":[1,1,1],\"right_rotation\":[0,0,0,1]}}}"
    ZF "items/feather.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"m/two\"}}"
    ZF "items/flint.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"m/two\",\"transformation\":{\"translation\":[0,0,0],\"left_rotation\":[0,0,1],\"scale\":[1,1,1],\"right_rotation\":[0,0,0,1]}}}"
    ZF "items/clay_ball.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"m/two\",\"transformation\":{\"translation\":[0,0,0],\"left_rotation\":{\"angle\":1},\"scale\":[1,1,1],\"right_rotation\":[0,0,0,1]}}}"
    ZF "items/snowball.json", "{\"model\":{\"type\":\"minecraft:select\",\"property\":\"minecraft:charge_type\",\"cases\":[{\"when\":\"rocket\",\"model\":{\"type\":\"minecraft:model\",\"model\":\"m/two\"}}]}}"
    ZF "items/egg.json", "{\"model\":{\"type\":\"minecraft:range_dispatch\",\"property\":\"minecraft:use_duration\",\"entries\":[{\"threshold\":5,\"model\":{\"type\":\"minecraft:model\",\"model\":\"m/two\"}}]}}"
    ZF "items/paper.json", "{\"model\":{\"type\":\"minecraft:empty\"}}"
    ZF "items/leather.json", "{\"model\":null}"
    ZF "items/wheat.json", "{\"model\":{\"type\":\"minecraft:model\",\"model\":\"m/slab\"}}"
    ZF "blockstates/emerald_block.json", "{\"variants\":{\"\":{\"model\":\"m/plain\"}}}"
    ZF "blockstates/gold_block.json", "{\"variants\":{\"\":{\"model\":\"m/south\"}}}"
    ZF "blockstates/iron_block.json", "{\"variants\":{\"\":{\"model\":\"m/alias\"}}}"
    ZF "blockstates/coal_block.json", "{\"variants\":{\"\":{\"model\":\"m/c0\"}}}"
    .quad 0
t_want:
    WANT "emerald_block", 1
    WANT "gold_block", 1
    WANT "iron_block", 1
    WANT "coal_block", 1
    WANT "stone", 1
    WANT "oak_log[axis=x]", 2
    WANT "oak_log[axis=y]", 4
    WANT "oak_log[axis=z]", 6
    WANT "birch_log[axis=x]", 2
    WANT "birch_log[axis=y]", 6
    WANT "birch_log[axis=z]", 6
    WANT "cobblestone", 6
    WANT "dirt", 6
    WANT "glass", 6
    WANT "andesite", 6
    WANT "granite", 6
    WANT "diorite", 1
    WANT "tuff", 6
    WANT "bricks", 6
    WANT "oak_fence", 1
    WANT "oak_fence[north=true]", 3
    WANT "oak_fence[west=true]", 5
    WANT "oak_fence[east=true,west=true]", 5
    WANT "oak_fence[south=true]", 9
    WANT "oak_fence[south=true,north=true]", 3
    WANT "spruce_fence", 6
    WANT "birch_fence", 6
    WANT "jungle_fence", 0
    WANT "jungle_fence[north=true]", 1
    WANT "acacia_fence", 1
    WANT "polished_andesite", 6
    WANT "polished_granite", 1
    WANT "polished_diorite", 0
    WANT "calcite", 2
    WANT "dripstone_block", 6
    WANT "obsidian", 6
    WANT "clay", 6
    .quad 0
.set ZIPMAX, 0x20000
.zerofill __DATA,__bss,zbuf,ZIPMAX,4
.zerofill __DATA,__bss,zdir,ZIPMAX,4
.text
; put(x0 dst, x1 src, x2 n) -> x0 past it
put:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x8, x0, x2
    str x8, [sp, #16]
    bl _memcpy
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

.macro WANTI item, disp, layers, kind, quads
.section __TEXT,__cstring,cstring_literals
Lwi\@: .asciz "minecraft:\item"
.section __DATA,__const
    .quad Lwi\@
    .long \disp, \layers, \kind, \quads
.endm
.section __DATA,__const
.p2align 3
t_wanti:
    WANTI "stick", 5, 1, 0, 8
    WANTI "diamond", 5, 1, 0, 6
    WANTI "emerald", 5, 1, 0, 6
    WANTI "apple", 5, 1, 1, 6
    WANTI "bread", 5, 1, 1, 6
    WANTI "bone", 5, 1, 1, 6
    WANTI "coal", 5, 1, 0, 6
    WANTI "book", 5, 1, 0, 6
    WANTI "brick", 5, 2, 0, 8
    WANTI "bowl", 5, 1, 1, 6
    WANTI "string", 9, 1, 0, 2
    WANTI "sugar", 9, 1, 0, 2
    WANTI "feather", 5, 1, 0, 2
    WANTI "flint", 5, 1, 1, 6
    WANTI "clay_ball", 5, 1, 1, 6
    WANTI "snowball", 5, 1, 1, 6
    WANTI "egg", 5, 1, 1, 6
    WANTI "paper", 5, 0, 0, 0
    WANTI "leather", 5, 1, 1, 6
    WANTI "wheat", 5, 1, 0, 2
    .quad 0
; Horizon's sprites.rs tests: ticks and frames of `steps`, ticks and mixed red of `blend` (0 to 200) and `hold`
.p2align 2
t_steps: .long 0, 2, 7, 2, 8, 1, 10, 1, 11, 1, 12, 1, 13, 0, 14, 2, 29, 2, -1
t_blend: .long 0, 0, 1, 50, 3, 150, 4, 200, 5, 150, 8, 0, -1
t_hold: .long 1, 0, 5, 200, -1
.zerofill __DATA,__bss,v_now,16,3
.text
; callback: the first texel's red of the watched tile
t_watch:
    ADR x8, v_now
    ldr w9, [x8]
    cmp w9, w1
    b.ne 1f
    ldrb w9, [x2]
    str w9, [x8, #4]
1:  ret
; watch(x0 tile name, x1 table): play ticks one by one and compare at the ticks of the table
watch:
    ENTER
    mov x19, x1
    bl _model_tile_find
    ADR x20, v_now
    str w0, [x20]
    cmp w0, #0
    cset x0, gt
    CHECK "animated test tile", #0
    mov w21, #0
1:  mov w0, w21
    ADR x1, t_watch
    mov x2, #0
    CKCALL _model_animate
    ldr w8, [x19]
    cmp w8, w21
    b.ne 2f
    ldr w9, [x19, #4]
    ldr w10, [x20, #4]
    cmp w9, w10
    EQ "frame at a tick", x21
    add x19, x19, #8
2:  add w21, w21, #1
    ldr w8, [x19]
    tbz w8, #31, 1b
    LEAVE

; one_quad(x0 state name) -> x0 its first BQ
one_quad:
    ENTER
    bl _st_find
    mov w1, #0
    mov w2, #0
    mov w3, #0
    ADR x4, mq
    bl _model_quads
    ADR x0, mq
    ldr x0, [x0, #16]
    LEAVE

.macro NEARV off, bits, what
    ldr s0, [x26, #(IL_MAT + 4*(\off))]
    MOV32 w8, \bits
    fmov s1, w8
    fabd s0, s0, s1
    MOV32 w8, 0x358637bd            ; 1e-6
    fmov s1, w8
    fcmp s0, s1
    cset w0, mi
    uxtw x0, w0
    CHECK "\what", #\off
.endm

; t_oddi: items of the same archive
t_oddi:
    ENTER
    ADR x19, t_wanti
    mov x21, #0
1:  ldr x0, [x19], #8
    cbz x0, 5f
    bl _item_find
    mov w22, w0
    cmp w0, #0
    cset x0, ge
    CHECK "item exists", x21
    mov w0, w22
    ldr w1, [x19]
    mov x2, #0
    ADR x3, v_il
    mov w4, #8
    CKCALL _model_item
    ldp w8, w9, [x19, #4]
    ldr w23, [x19, #12]
    add x19, x19, #16
    mov w25, w9
    mov w27, w0
    cmp w0, w8
    EQ "item layers", x21
    ADR x26, v_il
    mov w24, #0
2:  cbz w27, 3f
    ldp w8, w9, [x26, #IL_COUNT]
    add w24, w24, w8
    add x26, x26, #IL_SIZE
    sub w27, w27, #1
    b 2b
3:  cmp w24, w23
    EQ "item quads", x21
    cbz w24, 4f
    ldr w9, [x26, #IL_KIND - IL_SIZE]
    cmp w9, w25
    EQ "item layer kind", x21
4:  add x21, x21, #1
    b 1b
5:  ADR x26, v_il
.irp n, string, sugar               ; math.rs quarter_turn_about_z_rotates_x_into_y
    CSTR x0, "minecraft:\n"
    bl _item_find
    mov w1, #9
    mov x2, #0
    mov x3, x26
    mov w4, #1
    bl _model_item
    NEARV 0, 0, "quarter turn"
    NEARV 1, 0x3f800000, "quarter turn"
.endr
    CSTR x0, "minecraft:stick"      ; resolve.rs GENERATED: up 2/16, half size, about the centre
    bl _item_find
    mov w1, #6
    mov x2, #0
    mov x3, x26
    mov w4, #1
    bl _model_item
    NEARV 0, 0x3f000000, "ground display"
    NEARV 13, 0xbe000000, "ground display"
    CSTR x0, "minecraft:book"       ; item_bake.rs: a cycle is the missing cube with the missing sprite
    bl _item_find
    mov w1, #5
    mov x2, #0
    mov x3, x26
    mov w4, #1
    bl _model_item
    ldr x20, [x26]
    mov x22, #0
6:  ldrh w8, [x20, #QD_TILE]
    cmp w8, #0
    EQ "missing sprite", x22
    add x20, x20, #QD_SIZE
    add x22, x22, #1
    cmp x22, #6
    b.lo 6b
    CSTR x0, "minecraft:wheat"
    bl _item_find
    mov w1, #5
    mov x2, #0
    mov x3, x26
    mov w4, #1
    bl _model_item
    ldrh w8, [x26, #IL_PARTICLE]
    cmp w8, #0
    EQ "missing particle sprite", #0
    ; resolve.rs: emissions 6 and 11, and twenty aliases
    CSTR x0, "minecraft:emerald_block"
    bl one_quad
    ldrb w8, [x0, #39]
    cmp w8, #6
    EQ "element emission", #0
    CSTR x0, "minecraft:gold_block"
    bl one_quad
    ldrb w8, [x0, #39]
    cmp w8, #11
    EQ "face emission", #0
    CSTR x0, "minecraft:iron_block"
    bl one_quad
    ldrh w20, [x0, #36]
    CSTR x0, "block/a"
    bl _model_tile_find
    cmp w0, w20
    EQ "twenty aliases", #0
    CHECK "alias tile", #0
    CSTR x0, "block/steps"
    ADR x1, t_steps
    bl watch
    CSTR x0, "block/blend"
    ADR x1, t_blend
    bl watch
    CSTR x0, "block/hold"
    ADR x1, t_hold
    bl watch
    SAY "odd items: %lld\n", x21
    LEAVE

; t_odd: a stored archive of t_files, then each state of t_want
t_odd:
    ENTER 512
    ADR x19, t_files
    ADR x20, zbuf
    ADR x21, zdir
    mov w22, #0
1:  ldp x23, x24, [x19], #16
    cbz x23, 2f
    ldr x26, [x19], #8
    str x23, [sp, #-16]!
    add x0, sp, #16
    mov x1, #256
    CSTR x2, "assets/minecraft/%s"
    bl _snprintf
    add sp, sp, #16
    mov w25, w0                     ; name length
    cbnz x26, 11f
    mov x0, x24
    bl _strlen
    mov x26, x0
11: ADR x8, zbuf
    sub w27, w20, w8                ; offset of the local header
    ; local header
    MOV32 w8, 0x04034b50
    str w8, [x20]
    str w26, [x20, #18]
    str w26, [x20, #22]
    strh w25, [x20, #26]
    add x0, x20, #30
    mov x1, sp
    mov x2, x25
    bl put
    mov x1, x24
    mov x2, x26
    bl put
    mov x20, x0
    ; directory entry
    MOV32 w8, 0x02014b50
    str w8, [x21]
    str w26, [x21, #20]
    str w26, [x21, #24]
    strh w25, [x21, #28]
    str w27, [x21, #42]
    add x0, x21, #46
    mov x1, sp
    mov x2, x25
    bl put
    mov x21, x0
    add w22, w22, #1
    b 1b
2:  ADR x1, zdir
    sub x26, x21, x1
    ADR x8, zbuf
    sub w27, w20, w8
    mov x0, x20
    mov x2, x26
    bl put
    MOV32 w8, 0x06054b50
    str w8, [x0]
    strh w22, [x0, #8]
    strh w22, [x0, #10]
    stp w26, w27, [x0, #12]
    add x28, x0, #22
    ADR x0, zbuf
    sub x1, x28, x0
    CKCALL _model_init_zip
    cmp w0, #0
    EQ "init from memory", #0
    ADR x19, t_want
    mov x21, #0
3:  ldp x0, x20, [x19], #16
    cbz x0, 6f
    bl _st_find
    mov w22, w0
    cmp w0, #0
    cset x0, ge
    CHECK "state exists", x21
    mov w0, w22
    mov w1, #3
    mov w2, #4
    mov w3, #5
    ADR x4, mq
    CKCALL _model_quads
    ADR x9, mq
    add x9, x9, #16
    mov x10, #0
4:  cbz w0, 5f
    ldr x11, [x9, #8]
    add x9, x9, #16
    add x10, x10, x11
    sub w0, w0, #1
    b 4b
5:  cmp x10, x20
    EQ "quads from odd input", x21
    mov w0, w22
    CKCALL _model_particle
    cmp w0, #0
    EQ "missing particle", x21
    add x21, x21, #1
    b 3b
6:  bl t_oddi
    ; not an archive at all, and one cut short
    ADR x0, zbuf
    mov x1, #10
    CKCALL _model_init_zip
    cmn w0, #1
    EQ "too short", #0
    ADR x0, zbuf
    sub x1, x28, x0
    sub x1, x1, #30
    CKCALL _model_init_zip
    cmn w0, #1
    EQ "cut archive", #0
    mov w0, #5                      ; a failed init leaves nothing behind to draw
    mov w1, #0
    mov w2, #0
    mov w3, #0
    ADR x4, mq
    CKCALL _model_quads
    cmp w0, #0
    EQ "quads after a failed init", #0
    mov w0, #1
    mov w1, #5
    mov x2, #0
    ADR x3, v_il
    mov w4, #8
    CKCALL _model_item
    cmp w0, #0
    EQ "layers after a failed init", #0
    mov x0, #0
    CKCALL _model_tiles
    cmp w0, #0
    EQ "tiles after a failed init", #0
    mov w0, #0
    ADR x1, t_watch
    mov x2, #0
    CKCALL _model_animate
    cmp w0, #0
    EQ "updates after a failed init", #0
    SAY "odd input: %lld states\n", x21
    LEAVE

; ---------------------------------------------------------------- tiles
.section __TEXT,__const
.p2align 2
t_ticks: .long 0, 1, 2, 3, 5, 7, 40, 41, 100, 333, 1000, 24000
.zerofill __DATA,__bss,v_sum,16,3
.zerofill __DATA,__bss,v_arr,24,3
.text
; _model_animate callback(ctx, w1 id, rgba, w3 side)
t_update:
    ENTER
    mov x19, x0
    mov x20, x2
    mov w21, w3
    mov w0, w1
    bl _model_tile_info
    ldr x22, [x0]
    mov x0, x22
    bl _strlen
    mov x2, x0
    mov x1, x22
    FNV0 x0
    bl fnv
    mov x1, x20
    mul w2, w21, w21
    lsl x2, x2, #2
    bl fnv
    ldr x8, [x19]
    add x8, x8, x0
    str x8, [x19]
    LEAVE

; load_arr: the three tile arrays into v_arr
load_arr:
    ENTER 16
    mov x0, sp
    bl _model_tiles
    mov w21, #0
    mov w8, #1024
1:  mov w9, #0x4000
    cmp w21, #2
    csel w22, w9, w8, eq
    ldr w9, [sp, w21, uxtw #2]
    umull x0, w9, w22
    bl _malloc
    ADR x8, v_arr
    str x0, [x8, w21, uxtw #3]
    mov x1, x0
    mov w0, w21
    CKCALL _model_tile_rgba
    mov w8, #1024
    add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    LEAVE

; t_tiles: every sprite's image and facts, then the animation at some ticks
t_tiles:
    ENTER 16
    CSTR x0, "build/t_model/ref_tile.bin"
    bl file
    cbz x0, 90f
    mov x19, x0
    ADR x8, v_len
    ldr x8, [x8]
    mov x9, #112
    udiv x20, x8, x9
    mov x0, sp
    bl _model_tiles
    add x8, x20, #1                 ; and the missing texture
    cmp x0, x8
    EQ "tile count", #0
    mov x21, #0
2:  cmp x21, x20
    b.hs 5f
    mov x0, x19
    CKCALL _model_tile_find
    mov w22, w0
    cmp w0, #0
    cset x0, gt
    CHECK "tile known", x21
    tbnz w22, #31, 4f
    lsr w8, w22, #14
    and w9, w22, #0x3fff
    mov w2, #1024
    mov w10, #0x4000
    cmp w8, #2
    csel w2, w10, w2, eq
    ADR x10, v_arr
    ldr x1, [x10, w8, uxtw #3]
    umaddl x1, w9, w2, x1
    FNV0 x0
    bl fnv
    ldr x8, [x19, #80]
    cmp x0, x8
    EQ "tile image", x21
    mov w0, w22
    CKCALL _model_tile_info
    ldr x8, [x0, #8]                ; flags, mip
    ldr x9, [x19, #88]
    cmp x8, x9
    EQ "tile flags and mip rule", x21
    mov w0, w22
    bl _model_tile_info
    ldr x8, [x0, #16]               ; bias, w, h
    ldr x9, [x19, #96]
    cmp x8, x9
    EQ "tile bias and size", x21
4:  add x19, x19, #112
    add x21, x21, #1
    b 2b
5:  CSTR x0, "build/t_model/ref_anim.bin"
    bl file
    mov x19, x0
    mov x21, #0
    mov x23, #0
6:  ADR x8, t_ticks
    ldr w0, [x8, x21, lsl #2]
    ADR x1, t_update
    ADR x2, v_sum
    str xzr, [x2]
    CKCALL _model_animate
    add x23, x23, x0
    ldp x8, x9, [x19], #16
    cmp x0, x8
    EQ "animated tiles of a tick", x21
    ADR x2, v_sum
    ldr x2, [x2]
    cmp x2, x9
    EQ "animated images of a tick", x21
    add x21, x21, #1
    cmp x21, #12
    b.lo 6b
    SAY "tiles: %lld sprites, %lld animation updates\n", x20, x23
    LEAVE
90: SAY "tiles: SKIP, no reference\n"
    LEAVE

; ---------------------------------------------------------------- many threads
.set MT_JOBS, 64
.zerofill __DATA,__bss,v_mt,(MT_JOBS * 8),3
; mt_job(ctx, x1 index): the same lookups in every job, hashed
mt_job:
    ENTER 1920
    mov x19, x1
    mov w20, #0
    FNV0 x21
1:  mov w0, w20
    mul w1, w20, w20
    neg w3, w20
    mov w2, #64
    mov x4, sp
    bl _model_quads
    mov w2, #272
    mov x8, sp                      ; only the runs in use are written
    ldr w9, [x8]
    lsl w9, w9, #4
    add w2, w9, #16
    mov x0, x21
    mov x1, sp
    bl fnv
    mov x21, x0
    mov w8, #1600
    udiv w9, w20, w8
    msub w0, w9, w8, w20
    mov w1, #5
    mov x2, #0
    add x3, sp, #288
    mov w4, #4
    bl _model_item
    mov w8, #IL_SIZE
    umull x2, w0, w8
    mov x0, x21
    add x1, sp, #288
    bl fnv
    mov x21, x0
    add w20, w20, #7
    mov w8, #37840
    cmp w20, w8
    b.lo 1b
    ADR x8, v_mt
    str x21, [x8, x19, lsl #3]
    LEAVE
t_threads:
    ENTER
    mov x0, #0
    mov x1, #0
    bl mt_job
    ADR x19, v_mt
    ldr x20, [x19]
    mov x0, #0                      ; QOS default
    mov x1, #0
    bl _dispatch_get_global_queue
    mov x1, x0
    mov x0, #MT_JOBS
    mov x2, #0
    ADR x3, mt_job
    bl _dispatch_apply_f
    mov x21, #0
1:  ldr x8, [x19, x21, lsl #3]
    cmp x8, x20
    EQ "same answers on every thread", x21
    add x21, x21, #1
    cmp x21, #MT_JOBS
    b.lo 1b
    SAY "threads: %lld jobs agree\n", x21
    LEAVE

; ---------------------------------------------------------------- fixed tint colours, by hand from
; mesher.rs: tint value, colour
.section __TEXT,__const
.p2align 2
t_tint: .long 0, 0xffffff, 1, -1, 2, -1, 3, -1, 4, 0x80a755, 5, 0x619961, 6, -1, 7, 0xe0c71c, 8, 0x208030
    .long 16, 0x4c0000, 31, 0xff3200, 23, 0xad0000, 32, 0x00ff00, 35, 0x60e70c, 39, 0xe0c71c, 200, 0xffffff
.text
t_tints:
    ENTER
    ADR x19, t_tint
    mov x20, #0
1:  ldr w0, [x19], #4
    CKCALL _model_tint_rgb
    ldr w8, [x19], #4
    cmp w0, w8
    EQ "tint colour", x20
    add x20, x20, #1
    cmp x20, #16
    b.lo 1b
    LEAVE

; ---------------------------------------------------------------- picture data for test/model_sheet.py
.macro ST name
.section __TEXT,__cstring,cstring_literals
Lst\@: .asciz "minecraft:\name"
.section __DATA,__const
    .quad Lst\@
.endm
.section __DATA,__const
.p2align 3
t_states:
    ST "stone"
    ST "grass_block[snowy=false]"
    ST "grass_block[snowy=true]"
    ST "dirt"
    ST "oak_log[axis=x]"
    ST "oak_log[axis=y]"
    ST "oak_log[axis=z]"
    ST "glass"
    ST "water[level=0]"
    ST "lava[level=0]"
    ST "oak_leaves[distance=7,persistent=false,waterlogged=false]"
    ST "short_grass"
    ST "poppy"
    ST "sugar_cane[age=0]"
    ST "wheat[age=0]"
    ST "wheat[age=7]"
    ST "fern"
    ST "dead_bush"
    ST "lily_pad"
    ST "vine[north=true]"
    ST "oak_stairs[facing=east,half=bottom,shape=straight]"
    ST "oak_stairs[facing=north,half=top,shape=straight]"
    ST "oak_stairs[facing=south,half=bottom,shape=inner_left]"
    ST "oak_stairs[facing=west,half=bottom,shape=outer_right]"
    ST "oak_slab[type=bottom]"
    ST "oak_slab[type=top]"
    ST "oak_slab[type=double]"
    ST "oak_fence"
    ST "oak_fence[north=true,east=true]"
    ST "oak_fence_gate[facing=north,open=false]"
    ST "oak_fence_gate[facing=north,open=true]"
    ST "cobblestone_wall[up=true]"
    ST "cobblestone_wall[up=true,north=low,south=tall]"
    ST "glass_pane[north=true,south=true]"
    ST "iron_bars[east=true,west=true]"
    ST "oak_door[facing=east,half=lower]"
    ST "oak_door[facing=east,half=upper]"
    ST "oak_trapdoor[facing=north,open=true]"
    ST "oak_trapdoor[facing=north,open=false]"
    ST "ladder[facing=south]"
    ST "torch"
    ST "wall_torch[facing=east]"
    ST "redstone_torch[lit=true]"
    ST "lantern[hanging=false]"
    ST "lantern[hanging=true]"
    ST "campfire[lit=true]"
    ST "redstone_wire[power=0]"
    ST "redstone_wire[power=15,north=side,south=side]"
    ST "redstone_wire[power=8,east=up,west=side]"
    ST "repeater[delay=1,facing=north,powered=false]"
    ST "repeater[delay=4,facing=east,powered=true]"
    ST "comparator[facing=north]"
    ST "lever[face=floor,facing=north]"
    ST "stone_button[face=wall,facing=east]"
    ST "rail[shape=north_south]"
    ST "rail[shape=ascending_east]"
    ST "powered_rail[shape=north_south,powered=true]"
    ST "piston[extended=false,facing=up]"
    ST "piston[extended=true,facing=north]"
    ST "sticky_piston[facing=west,extended=false]"
    ST "furnace[facing=north,lit=true]"
    ST "furnace[facing=east,lit=false]"
    ST "crafting_table"
    ST "anvil[facing=north]"
    ST "hopper[facing=down]"
    ST "cauldron"
    ST "brewing_stand"
    ST "enchanting_table"
    ST "cake[bites=3]"
    ST "flower_pot"
    ST "potted_poppy"
    ST "cactus[age=0]"
    ST "melon"
    ST "pumpkin"
    ST "melon_stem[age=7]"
    ST "attached_melon_stem[facing=north]"
    ST "bamboo[age=1,leaves=large]"
    ST "big_dripleaf[facing=north]"
    ST "pointed_dripstone[thickness=tip,vertical_direction=down]"
    ST "amethyst_cluster[facing=up]"
    ST "snow[layers=1]"
    ST "snow[layers=5]"
    ST "farmland[moisture=7]"
    ST "dirt_path"
    ST "honey_block"
    ST "slime_block"
    ST "beacon"
    ST "end_rod[facing=up]"
    ST "end_portal_frame[eye=true,facing=north]"
    ST "dragon_egg"
    ST "scaffolding[bottom=true]"
    ST "lectern[facing=north]"
    ST "grindstone[face=floor,facing=north]"
    ST "stonecutter[facing=north]"
    ST "bell[attachment=floor,facing=north]"
    ST "composter[level=8]"
    ST "chain[axis=y]"
    ST "iron_chain[axis=x]"
    ST "tripwire_hook[facing=north]"
    ST "sea_pickle[pickles=4,waterlogged=true]"
    ST "candle[candles=4,lit=false]"
    ST "turtle_egg[eggs=4]"
    ST "pink_petals[flower_amount=4,facing=north]"
    ST "sunflower[half=upper]"
    ST "tall_grass[half=upper]"
    ST "fire"
    ST "nether_portal[axis=x]"
    ST "magma_block"
    ST "sculk_sensor"
    ST "observer[facing=south]"
    ST "azalea"
    ST "mangrove_roots"
    ST "cocoa[age=2,facing=north]"
    ST "glow_lichen[down=true]"
    ST "chorus_plant[up=true,down=true]"
    ST "chorus_flower[age=0]"
    ST "kelp"
    ST "seagrass"
    ST "brain_coral"
    ST "brain_coral_fan"
    ST "white_carpet"
    ST "white_wool"
    ST "white_stained_glass"
    ST "barrel[facing=up,open=false]"
    ST "bee_nest[facing=north,honey_level=5]"
    ST "cobweb"
    ST "spawner"
    ST "command_block[facing=up]"
    ST "tnt"
    ST "bookshelf"
    .quad 0
.zerofill __DATA,__bss,v_out,8,3
.zerofill __DATA,__bss,v_il,(IL_SIZE * 8),4
.text
; wr(x0 ptr, x1 bytes)
wr: mov x2, #1
    ADR x3, v_out
    ldr x3, [x3]
    b _fwrite

; t_sheet: tile arrays, fixed tints, chosen states and every item as the GUI shows it. build/ only
t_sheet:
    ENTER 128
    ADR x20, v_arr
    ldr x8, [x20]
    cbz x8, 90f
    CSTR x0, "build/t_model/sheet.bin"
    CSTR x1, "wb"
    bl _fopen
    cbz x0, 90f
    ADR x8, v_out
    str x0, [x8]
    mov x0, sp
    bl _model_tiles
    mov x0, sp
    mov x1, #12
    bl wr
    mov x21, #0
1:  ldr w9, [sp, x21, lsl #2]
    mov w8, #1024
    mov w10, #0x4000
    cmp x21, #2
    csel w8, w10, w8, eq
    umull x1, w9, w8
    ldr x0, [x20, x21, lsl #3]
    bl wr
    add x21, x21, #1
    cmp x21, #3
    b.lo 1b
    mov w21, #0
2:  mov w0, w21
    bl _model_tint_rgb
    str w0, [sp, #16]
    add x0, sp, #16
    mov x1, #4
    bl wr
    add w21, w21, #1
    cmp w21, #64
    b.lo 2b
    ; states: u32 0, u32 cell, u32 quads, quads
    ADR x19, t_states
    mov w21, #0
    mov w27, #0                     ; names that no longer exist
3:  ldr x0, [x19], #8
    cbz x0, 6f
    bl _st_find
    tbz w0, #31, 31f
    add w27, w27, #1
    b 5f
31: mov w1, #0
    mov w2, #0
    mov w3, #0
    ADR x4, mq
    bl _model_quads
    mov w22, w0
    ADR x23, mq
    add x23, x23, #16
4:  cbz w22, 5f
    ldp x24, x25, [x23], #16
    stp wzr, w21, [sp, #16]
    str w25, [sp, #24]
    add x0, sp, #16
    mov x1, #12
    bl wr
    mov x0, x24
    mov w8, #48
    umull x1, w25, w8
    bl wr
    sub w22, w22, #1
    b 4b
5:  add w21, w21, #1
    b 3b
6:  ; items: u32 1, u32 item, u32 quads, IL, quads
    mov w26, w21
    mov w21, #0
7:  mov w0, w21
    mov w1, #5
    mov x2, #0
    ADR x3, v_il
    mov w4, #8
    bl _model_item
    mov w22, w0
    ADR x23, v_il
8:  cbz w22, 9f
    ldr w25, [x23, #IL_COUNT]
    mov w8, #1
    stp w8, w21, [sp, #16]
    str w25, [sp, #24]
    add x0, sp, #16
    mov x1, #12
    bl wr
    mov x0, x23
    mov x1, #IL_SIZE
    bl wr
    mov w8, #QD_SIZE
    umull x1, w25, w8
    cbz x1, 81f
    ldr x0, [x23]                 ; IL_QUADS
    bl wr
81: add x23, x23, #IL_SIZE
    sub w22, w22, #1
    b 8b
9:  add w21, w21, #1
    cmp w21, #1686
    b.lo 7b
    ADR x8, v_out
    ldr x0, [x8]
    bl _fclose
    SAY "sheet: %lld states (%lld unknown names), %lld items\n", x26, x27, x21
90: LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    SAY "model: SKIP, no data pack\n"
    mov w0, #0
    LEAVE
1:  bl _assets_open
    cbz w0, 2f
    SAY "model: SKIP, no Minecraft on this Mac\n"
    mov w0, #0
    LEAVE
2:  mov w21, #5                     ; the fastest of five
    mov x22, #-1
3:  bl _rt_time_ns
    mov x19, x0
    CKCALL _model_init
    mov w20, w0
    bl _rt_time_ns
    sub x19, x0, x19
    cmp x19, x22
    csel x22, x19, x22, lo
    cmp w20, #0
    EQ "init", #0
    subs w21, w21, #1
    b.ne 3b
    mov x8, #1000
    udiv x22, x22, x8
    ADR x8, _model_keep
    mov w9, #1
    strb w9, [x8]
    bl _model_init
    mov x0, sp
    CKCALL _model_tiles
    ldp w8, w9, [sp]
    ldr w10, [sp, #8]
    SAY "init %lld us, tiles %lld %lld %lld\n", x22, x8, x9, x10
    bl load_arr
    CSTR x0, "build/t_model/ref_quads.bin"
    bl t_quads
    CSTR x0, "build/fixtures2/mdl_quads.bin"
    bl t_quads
    CSTR x0, "build/t_model/ref_select.bin"
    CSTR x1, "build/t_model/ref_mesh.bin"
    bl t_select
    CSTR x0, "build/fixtures2/mdl_select.bin"
    mov x1, #0
    bl t_select
    CSTR x0, "build/t_model/ref_particle.bin"
    bl t_particle
    CSTR x0, "build/fixtures2/mdl_particle.bin"
    bl t_particle
    CSTR x0, "build/t_model/ref_item.bin"
    bl t_items
    CSTR x0, "build/fixtures2/mdl_item.bin"
    bl t_items
    bl t_same
    bl t_tiles
    bl t_sheet
    bl t_threads
    bl t_tints
    bl t_odd                        ; last: it replaces the tables
    CSTR x0, "model"
    bl _t_done
    LEAVE
