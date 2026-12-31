; Prints hashes of generated, lit and meshed chunks for comparing two builds of the game. Not a pass
; or fail test by itself: run it in both trees and compare the outputs.
;   TN=golden tools/t.sh terrain features noise rng light mesher world blocks jobs jmath pack
; (with ASFLAGS and the modules of docs/API.md "blocks.s" in a tree with block states)
; For three seeds and each of the ten biomes it takes the first chunk of a fixed random walk whose
; middle has that biome, makes the 5x5 chunks around it, lights 3x3 and meshes the middle one.
; Blocks are hashed as the 50 ids of the first version, so both trees print the same text.
.include "test.inc"

.zerofill __DATA,__bss,chunks,25*8,4
.zerofill __DATA,__bss,nine,9*8,4
.zerofill __DATA,__bss,old,WORLD_H*256,4
.section __TEXT,__const
.p2align 3
seeds: .quad 42, -98765, 1234567890123
.set NSEEDS, 3
.text

; blocks_hash(chunk) -> x0
blocks_hash:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
.ifdef STATES
    add x0, x0, #CH_BLOCKS
    ADR x1, old
    MOV32 x2, WORLD_H*256
    ADR x3, _st_fast
    ldr x3, [x3]
1:  ldrh w4, [x0], #2
    add x4, x3, x4, lsl #2
    ldrb w4, [x4, #FS_OLD]
    strb w4, [x1], #1
    subs x2, x2, #1
    b.ne 1b
    ADR x0, old
.else
    add x0, x0, #CH_BLOCKS
.endif
    MOV32 x1, WORLD_H*256
    bl _rt_hash64
    ldp x29, x30, [sp], #32
    ret

FN _main
    ENTER 64
    mov w0, #1
    bl _jobs_init
    bl _jm_init
.ifdef STATES
    CSTR x0, "../pack/26.4.1.pack"
    bl _blocks_init
    cbz w0, 1f
    CSTR x0, "no data pack"
    bl _rt_panic
1:
.endif
    mov w19, #0                     ; seed index
Lseed:
    ADR x9, seeds
    ldr x0, [x9, w19, uxtw #3]
    bl _gen_init
    mov w20, #0                     ; biome
Lbiome:
    MOV32 w21, 0x12345
    MOV32 w22, 6000                 ; tries
1:  MOV32 w9, 1103515245
    mul w21, w21, w9
    add w21, w21, #12, lsl #12
    add w21, w21, #57
    sbfx w23, w21, #8, #9           ; -256..255
    sbfx w24, w21, #18, #9
    lsl w0, w23, #4
    add w0, w0, #8
    lsl w1, w24, #4
    add w1, w1, #8
    bl _terrain_surface
    cmp w1, w20
    b.eq 2f
    subs w22, w22, #1
    b.ne 1b
    str x20, [sp]
    CSTR x0, "biome %d not found\n"
    bl _printf
    b Lnext
2:  stp x19, x20, [sp]
    sxtw x9, w23
    sxtw x10, w24
    stp x9, x10, [sp, #16]
    CSTR x0, "seed %d biome %d chunk %d %d\n"
    bl _printf
    ; 5x5 chunks
    mov w25, #0
3:  mov w9, #5
    udiv w10, w25, w9
    msub w11, w10, w9, w25
    add w0, w23, w11
    sub w0, w0, #2
    add w1, w24, w10
    sub w1, w1, #2
    bl _chunk_new
    mov x26, x0
    ADR x9, chunks
    str x0, [x9, w25, uxtw #3]
    bl _gen_chunk
    mov w9, #CS_GENERATED
    str w9, [x26, #CH_STATE]
    mov x0, x26
    bl blocks_hash
    str x0, [sp, #8]
    add x0, x26, #CH_HEIGHT
    mov x1, #512
    bl _rt_hash64
    str x0, [sp, #16]
    add x0, x26, #CH_BIOME
    mov x1, #256
    bl _rt_hash64
    str x0, [sp, #24]
    ldrsw x9, [x26, #CH_MAXY]
    str x9, [sp, #32]
    str x25, [sp]
    CSTR x0, " gen %d blocks %016llx heights %016llx biomes %016llx top %d\n"
    bl _printf
    add w25, w25, #1
    cmp w25, #25
    b.lo 3b
    ; light of the inner 3x3
    mov w25, #0
4:  mov w9, #3
    udiv w10, w25, w9
    msub w11, w10, w9, w25          ; middle at row w10+1, column w11+1
    ADR x12, chunks
    ADR x13, nine
    mov w14, #0
5:  udiv w15, w14, w9
    msub w16, w15, w9, w14
    add w15, w15, w10
    add w16, w16, w11
    mov w17, #5
    madd w15, w15, w17, w16
    ldr x15, [x12, w15, uxtw #3]
    str x15, [x13], #8
    add w14, w14, #1
    cmp w14, #9
    b.lo 5b
    ADR x0, nine
    ldr x26, [x0, #32]
    bl _light_chunk
    MOV32 x9, CH_LIGHT
    add x0, x26, x9
    MOV32 x1, WORLD_H*256
    bl _rt_hash64
    stp x25, x0, [sp]
    CSTR x0, " light %d %016llx\n"
    bl _printf
    add w25, w25, #1
    cmp w25, #9
    b.lo 4b
    ; the middle chunk's mesh
    ADR x12, chunks
    ADR x13, nine
    mov w14, #0
6:  mov w9, #3
    udiv w15, w14, w9
    msub w16, w15, w9, w14
    add w15, w15, #1
    add w16, w16, #1
    mov w17, #5
    madd w15, w15, w17, w16
    ldr x15, [x12, w15, uxtw #3]
    str x15, [x13], #8
    add w14, w14, #1
    cmp w14, #9
    b.lo 6b
    mov w25, #0
7:  ADR x0, nine
    mov w1, w25
    add x2, sp, #32
    bl _mesh_section
    ldp x26, x27, [sp, #32]
    mov x28, #0
    cbz x26, 8f
    mov x0, x26
    lsl x1, x27, #6
    bl _rt_hash64
    mov x28, x0
    mov x0, x26
    bl _free
8:  stp x25, x27, [sp]
    str x28, [sp, #16]
    ldp x26, x27, [sp, #48]
    mov x28, #0
    cbz x26, 9f
    mov x0, x26
    lsl x1, x27, #6
    bl _rt_hash64
    mov x28, x0
    mov x0, x26
    bl _free
9:  stp x27, x28, [sp, #24]
    ldp x9, x10, [sp, #8]
    orr x9, x9, x27
    cbz x9, 10f
    CSTR x0, " mesh %d opaque %d %016llx translucent %d %016llx\n"
    bl _printf
10: add w25, w25, #1
    cmp w25, #NSECT
    b.lo 7b
    ADR x25, chunks
    mov w26, #25
11: ldr x0, [x25], #8
    bl _chunk_free
    subs w26, w26, #1
    b.ne 11b
Lnext:
    add w20, w20, #1
    cmp w20, #10
    b.lo Lbiome
    add w19, w19, #1
    cmp w19, #NSEEDS
    b.lo Lseed
    bl _jobs_shutdown
    mov w0, #0
    LEAVE
