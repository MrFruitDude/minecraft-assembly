; Chunks of all three dimensions through the generator, the files of save.s and back (worldgen.s _gen_init_dim, _gen_store).
; 25 chunks made in one go are what must come out when 9 are made and saved, the world is closed, and the other 16 are made in a
; second session, where the 9 come from the files and the unfinished ones around them from _gen_store. After each chunk of these
; two sessions everything unfinished is packed in memory (_gen_pack), in the first go never.
;   sh build/t_worldgen/ds.sh SEED CX CZ       DS_DIR, DS_SEED, DS_X, DS_Z. DS_DIR is written to and must be new
.include "test.inc"
.include "parity.inc"
.zerofill __DATA,__bss,want,25*8,3
.zerofill __DATA,__bss,bio,WORLD_H*512,4
.zerofill __DATA,__bss,seed,8,3
.zerofill __DATA,__bss,path,1024,3
.text
Lnum:                                   ; x0 name -> x0
    ENTER
    bl _getenv
    cbz x0, 1f
    mov x1, #0
    mov w2, #10
    bl _strtoll
1:  LEAVE
; start(w0 dim, w1 1: with the file of unfinished chunks), w25, w26 the centre
Lstart:
    ENTER 16
    mov w19, w0
    mov w20, w1
    ADR x0, seed
    ldr x0, [x0]
    mov w1, w19
    CKCALL _gen_init_dim
    CHECK "a generator", x19
    cbz w20, 1f
    CSTR x0, "DS_DIR"
    bl _getenv
    str x0, [sp]
    str x19, [sp, #8]
    ADR x0, path
    mov x1, #1024
    CSTR x2, "%s/unfinished%d.bin"
    bl _snprintf
    ADR x0, path
    CKCALL _gen_store
    cmp w0, #0
    cset w0, eq
    CHECK "its file", x19
1:  mov w0, w25
    mov w1, w26
    mov w2, #3
    bl _gen_center
    LEAVE
; new(w0 0..24) -> x0 chunk
Lnew:
    mov w9, #5
    udiv w10, w0, w9
    msub w11, w10, w9, w0
    add w0, w25, w11
    sub w0, w0, #2
    add w1, w26, w10
    sub w1, w1, #2
    b _chunk_new
; Lpack: packs what the generator holds, as after a while without work (_gen_pack). The next chunk unpacks what it needs.
Lpack:
    ENTER 32
    bl _gen_pack
    mov x0, sp
    bl _gen_stats
    ldr w19, [sp]
    cmp w19, #0
    cset w0, eq
    CHECK "all protos are packed", x19
    LEAVE
; inner(w0 0..24) -> w0 1 for the 9 in the middle. Leaf
Linner:
    mov w9, #5
    udiv w10, w0, w9
    msub w11, w10, w9, w0
    sub w10, w10, #1
    sub w11, w11, #1
    cmp w10, #3
    ccmp w11, #3, #2, lo
    cset w0, lo
    ret
; same(x0 chunk, w1 index) -> x0 blocks that differ
Lsame:
    ADR x9, want
    ldr x9, [x9, w1, uxtw #3]
    add x9, x9, #CH_BLOCKS
    add x10, x0, #CH_BLOCKS
    mov x0, #0
    MOV32 x11, WORLD_H*256
1:  ldrh w12, [x9], #2
    ldrh w13, [x10], #2
    cmp w12, w13
    cinc x0, x0, ne
    subs x11, x11, #1
    b.ne 1b
    ret
FN _main
    ENTER 48
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 9f
    bl _jm_init
    CSTR x0, "DS_DIR"
    bl _getenv
    cbz x0, 9f
    bl _save_init
    cmp w0, #0
    cset x0, eq
    CHECK "the world opens", xzr
    CSTR x0, "DS_SEED"
    bl Lnum
    ADR x9, seed
    str x0, [x9]
    CSTR x0, "DS_X"
    bl Lnum
    mov x25, x0
    CSTR x0, "DS_Z"
    bl Lnum
    mov x26, x0
    mov w27, #0                     ; 0, 1, 2, 0: the second time everything lies in the files
Ldim:
    and w28, w27, #3
    cmp w28, #3
    csel w28, wzr, w28, eq          ; dimension
    mov w0, w28
    bl _save_dim
    ADR x9, _lvl_main               ; its chunks are of that dimension
    str w28, [x9, #LVL_DIM]
    cmp w0, #0
    cset w0, eq
    CHECK "its folder", x28
    ; all at once, nothing saved
    cbz w28, 1f
1:  cmp w27, #3
    b.eq Lsecond
    mov w0, w28
    mov w1, #0
    bl Lstart
    mov w24, #0
2:  mov w0, w24
    bl Lnew
    ADR x9, want
    str x0, [x9, w24, uxtw #3]
    CKCALL _gen_chunk
    CHECK "made", x24
    add w24, w24, #1
    cmp w24, #25
    b.ne 2b
    ; the 9 in the middle, saved
    mov w0, w28
    mov w1, #1
    bl Lstart
    mov w24, #0
    mov x22, #0                     ; blocks that differ
3:  mov w0, w24
    bl Linner
    cbz w0, 4f
    mov w0, w24
    bl Lnew
    mov x19, x0
    CKCALL _gen_chunk
    CHECK "made in the first session", x24
    bl Lpack
    mov x0, x19
    mov w1, w24
    bl Lsame
    add x22, x22, x0
    mov x0, x19
    bl _save_chunk
    cmp w0, #0
    cset w0, eq
    CHECK "saved", x24
    mov x0, x19
    bl _chunk_free
4:  add w24, w24, #1
    cmp w24, #25
    b.ne 3b
    cmp x22, #0
    cset x0, eq
    CHECK "first session as all at once", x22
    bl _gen_free
Lsecond:
    mov w0, w28
    mov w1, #1
    bl Lstart
    mov w24, #0
    mov x22, #0
    mov x23, #0                     ; biomes
    mov x21, #0                     ; blocks not air
5:  mov w0, w24
    bl Lnew
    mov x19, x0
    bl _save_load_chunk
    mov w20, w0
    mov w0, w24
    bl Linner
    cmp w27, #3
    csinc w0, w0, wzr, ne           ; the last time all of them
    cmp w0, w20
    cset w0, eq
    CHECK "saved is what was saved", x24
    cbnz w20, 6f
    mov x0, x19
    CKCALL _gen_chunk
    CHECK "made in the second session", x24
    bl Lpack
    mov x0, x19
    bl _save_chunk
    b 65f
6:  ; biomes of the file against the generator, inside the dimension
    ldp w0, w1, [x19, #CH_X]
    ADR x2, bio
    bl _gen_biomes
    MOV32 w20, 0
    cbz w28, 61f
    mov w20, #64*256                ; nether and end from y 0 to 255
61: mov x0, x19
    and w1, w20, #15
    ubfx w3, w20, #4, #4
    lsr w2, w20, #8
    add w2, w2, #MIN_Y
    bl _save_biome
    ADR x9, bio
    ldrh w9, [x9, w20, uxtw #1]
    cmp w0, w9
    cinc x23, x23, ne
    add w20, w20, #1
    MOV32 w9, WORLD_H*256
    cmp w28, #0
    MOV32 w10, 320*256
    csel w9, w9, w10, eq
    cmp w20, w9
    b.lo 61b
65: mov x0, x19
    cmp w27, #3
    b.eq 66f
    mov w1, w24
    bl Lsame
    add x22, x22, x0
66: add x9, x19, #CH_BLOCKS
    MOV32 x10, WORLD_H*256
67: ldrh w11, [x9], #2
    cmp w11, #0
    cinc x21, x21, ne
    subs x10, x10, #1
    b.ne 67b
    mov x0, x19
    bl _chunk_free
    add w24, w24, #1
    cmp w24, #25
    b.ne 5b
    stp x28, x21, [sp]
    stp x22, x23, [sp, #16]
    CSTR x0, "dimension %d: %ld blocks not air, %ld differ, %ld biomes differ\n"
    bl _printf
    cmp x22, #0
    cset x0, eq
    CHECK "second session as all at once", x22
    cmp x23, #0
    cset x0, eq
    CHECK "biomes of the files", x23
    bl _gen_free
    add w27, w27, #1
    cmp w27, #4
    b.ne Ldim
    bl _save_close
    CSTR x0, "dimsave"
    bl _t_done
    LEAVE
9:  CSTR x0, "SKIP dimsave: no pack or no DS_DIR\n"
    bl _printf
    mov w0, #0
    LEAVE
