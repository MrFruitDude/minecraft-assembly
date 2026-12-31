; The biomes that worldgen.s makes, through the files of save.s: a world the game has saved is loaded chunk by chunk, and
; _save_biome must answer for every block what _gen_biomes says. Then each chunk is saved and loaded once more.
;   build/t_worldgen/bs.sh SEED     copies build/t_worldgen/world_e<seed>, a world of the real game, and runs this on it
; BS_WORLD is the folder (it is written to), BS_SEED the seed, BS_X and BS_Z the chunk in the middle.
.include "test.inc"
.include "parity.inc"
.set FAR, 6
.zerofill __DATA,__bss,want,WORLD_H*512,4
.text
Lnum:                                   ; x0 name -> x0
    ENTER
    bl _getenv
    cbz x0, 1f
    mov x1, #0
    mov w2, #10
    bl _strtoll
1:  LEAVE
; compare(x0 chunk) -> x0 blocks that differ
Lcompare:
    ENTER
    mov x19, x0
    ADR x20, want
    mov w21, #0
    mov x22, #0
    MOV32 w23, WORLD_H*256
1:  mov x0, x19
    and w1, w21, #15
    ubfx w3, w21, #4, #4
    lsr w2, w21, #8
    add w2, w2, #MIN_Y
    bl _save_biome
    ldrh w9, [x20, w21, uxtw #1]
    cmp w0, w9
    cinc x22, x22, ne
    add w21, w21, #1
    cmp w21, w23
    b.lo 1b
    mov x0, x22
    LEAVE
FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 9f
    bl _jm_init
    CSTR x0, "BS_WORLD"
    bl _getenv
    cbz x0, 9f
    bl _save_init
    cmp w0, #0
    cset x0, eq
    CHECK "the world opens", xzr
    CSTR x0, "BS_SEED"
    bl Lnum
    bl _gen_init
    CSTR x0, "BS_X"
    bl Lnum
    mov x24, x0
    CSTR x0, "BS_Z"
    bl Lnum
    mov x25, x0
    mov x26, #0                     ; chunks
    mov x27, #0                     ; blocks that differ, first and second time
    mov x28, #0
    mov w20, #-FAR
1:  mov w21, #-FAR
2:  MOV32 x0, CH_SIZE
    mov x1, #1
    bl _calloc
    mov x19, x0
    add w9, w24, w21
    add w10, w25, w20
    stp w9, w10, [x19, #CH_X]
    bl _save_load_chunk
    cmp w0, #1
    b.ne 3f
    ldp w0, w1, [x19, #CH_X]
    ADR x2, want
    bl _gen_biomes
    cbz w0, 8f
    mov x0, x19
    bl Lcompare
    add x27, x27, x0
    mov x0, x19
    bl _save_chunk
    cbnz w0, 8f
    mov x0, x19
    bl _save_load_chunk
    cmp w0, #1
    b.ne 8f
    mov x0, x19
    bl Lcompare
    add x28, x28, x0
    add x26, x26, #1
3:  ldr x0, [x19, #CH_BIOMES]
    bl _free
    mov x0, x19
    bl _free
    add w21, w21, #1
    cmp w21, #FAR
    b.le 2b
    add w20, w20, #1
    cmp w20, #FAR
    b.le 1b
    str x26, [sp]
    CSTR x0, "biosave: %ld chunks\n"
    bl _printf
    cmp x26, #80
    cset x0, hi
    CHECK "enough saved chunks", x26
    cmp x27, #0
    cset x0, eq
    CHECK "every block as the generator says", x27
    cmp x28, #0
    cset x0, eq
    CHECK "and once more after saving again", x28
    bl _save_close
    CSTR x0, "biosave"
    bl _t_done
    LEAVE
8:  mov x0, #0
    CHECK "generated, saved and loaded", x26
    CSTR x0, "biosave"
    bl _t_done
    LEAVE
9:  CSTR x0, "SKIP biosave: no pack or no BS_WORLD\n"
    bl _printf
    mov w0, #0
    LEAVE
