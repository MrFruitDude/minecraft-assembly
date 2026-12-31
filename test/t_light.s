; Tests _light_chunk against a slow reference and against values worked out by hand.
; Coordinates: x and z run over -16..31, with 0..15 in the centre chunk, and y is world y.
;   tools/t.sh light world blocks pack
.include "test.inc"
.include "testold.inc"

.set RW, 48                         ; reference window, always the full 48x48x384
.set RLAYER, RW*RW
.set RCELLS, RLAYER*WORLD_H
.set LIGHT_BYTES, CH_SIZE-CH_LIGHT
.set RUNS, 301

.zerofill __DATA,__bss,chunks,72,3
.zerofill __DATA,__bss,ref_op,RCELLS,4
.zerofill __DATA,__bss,ref_sky,RCELLS,4
.zerofill __DATA,__bss,ref_blk,RCELLS,4
.zerofill __DATA,__bss,times,RUNS*8,3
.zerofill __DATA,__bss,worlds,8,3
.data
.p2align 3
seed: .quad 1

; put x, y, z, id with constants
.macro PUT x, y, z, id
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    mov w3, #\id
    bl put
.endm
; Fills a box, corners included
.macro BOX x0, y0, z0, x1, y1, z1, id
    mov w0, #\x0
    mov w1, #\y0
    mov w2, #\z0
    mov w3, #\x1
    mov w4, #\y1
    mov w5, #\z1
    mov w6, #\id
    bl box
.endm
; The light byte at a position of the centre chunk must be sky<<4 | blk
.macro EXPECT name, x, y, z, sky, blk
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    bl light_at
    cmp w0, #(\sky*16 + \blk)
    cset x0, eq
    CHECK "\name", #\y
.endm
.macro RUN name
    CSTR x0, "\name"
    bl run
.endm

.text
; rnd(w0 n) -> w0 in 0..n-1, from a 64-bit LCG
rnd:
    ADR x9, seed
    ldr x10, [x9]
    MOV64 x11, 6364136223846793005
    MOV64 x12, 1442695040888963407
    madd x10, x10, x11, x12
    str x10, [x9]
    lsr x10, x10, #33
    uxtw x0, w0
    udiv x11, x10, x0
    msub x0, x11, x0, x10
    ret

; cell_ptr(w0 x, w1 y, w2 z) -> x0 = the block's address, or 0 outside the window
cell_ptr:
    add w0, w0, #16
    add w1, w1, #64
    add w2, w2, #16
    cmp w0, #RW
    b.hs 9f
    cmp w2, #RW
    b.hs 9f
    cmp w1, #WORLD_H
    b.hs 9f
    lsr w9, w2, #4
    add w9, w9, w9, lsl #1
    add w9, w9, w0, lsr #4
    ADR x10, chunks
    ldr x10, [x10, w9, uxtw #3]
    and w0, w0, #15
    bfi w0, w2, #4, #4
    bfi w0, w1, #8, #9
    add x0, x10, w0, uxtw #1
    add x0, x0, #CH_BLOCKS
    ret
9:  mov x0, #0
    ret

; put(w0 x, w1 y, w2 z, w3 id): ignored outside the window
put:
    stp x29, x30, [sp, #-16]!
    bl cell_ptr
    cbz x0, 1f
    ADR x9, _old_state
    ldrh w9, [x9, w3, uxtw #1]
    strh w9, [x0]
1:  ldp x29, x30, [sp], #16
    ret

; get(w0 x, w1 y, w2 z) -> id, stone outside the window
get:
    stp x29, x30, [sp, #-16]!
    bl cell_ptr
    mov w9, #B_STONE
    cbz x0, 1f
    ldrh w10, [x0]
    STFAST 9, 10, FS_OLD
1:  mov w0, w9
    ldp x29, x30, [sp], #16
    ret

; put_air(w0 x, w1 y, w2 z, w3 id): only where there is air
put_air:
    stp x29, x30, [sp, #-16]!
    bl cell_ptr
    cbz x0, 1f
    ldrh w9, [x0]
    cbnz w9, 1f
    ADR x9, _old_state
    ldrh w9, [x9, w3, uxtw #1]
    strh w9, [x0]
1:  ldp x29, x30, [sp], #16
    ret

; light_at(w0 x, w1 y, w2 z) -> light byte of the centre chunk
light_at:
    add w1, w1, #64
    bfi w0, w2, #4, #4
    bfi w0, w1, #8, #9
    ADR x9, chunks
    ldr x9, [x9, #32]
    MOV32 x10, CH_LIGHT
    add x9, x9, x10
    ldrb w0, [x9, w0, uxtw]
    ret

; box(w0 x0, w1 y0, w2 z0, w3 x1, w4 y1, w5 z1, w6 id)
box:
    ENTER 0
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w6
1:  mov w26, w21
2:  mov w27, w19
3:  mov w0, w27
    mov w1, w20
    mov w2, w26
    mov w3, w25
    bl put
    add w27, w27, #1
    cmp w27, w22
    b.le 3b
    add w26, w26, #1
    cmp w26, w24
    b.le 2b
    add w20, w20, #1
    cmp w20, w23
    b.le 1b
    LEAVE

; reset(): nine empty chunks
reset:
    ENTER 0
    ADR x19, chunks
    mov w20, #0
1:  ldr x0, [x19, w20, uxtw #3]
    bl _chunk_free
    mov w9, #3
    udiv w1, w20, w9
    msub w0, w1, w9, w20
    bl _chunk_new
    str x0, [x19, w20, uxtw #3]
    add w20, w20, #1
    cmp w20, #9
    b.ne 1b
    LEAVE

; hash_rest() -> hash of everything _light_chunk must leave alone
hash_rest:
    ENTER 0
    ADR x19, chunks
    mov x20, #0
    mov x21, #0
1:  ldr x0, [x19, x20, lsl #3]
    MOV32 x1, CH_SIZE
    MOV32 x9, CH_LIGHT
    cmp x20, #4
    csel x1, x9, x1, eq
    bl _rt_hash64
    ror x21, x21, #7
    eor x21, x21, x0
    add x20, x20, #1
    cmp x20, #9
    b.ne 1b
    mov x0, x21
    LEAVE

; prepare(): heights from the blocks, and garbage in every light byte
prepare:
    ENTER 0
    ADR x19, chunks
    mov x20, #0
1:  ldr x0, [x19, x20, lsl #3]
    bl _chunk_rescan
    ldr x0, [x19, x20, lsl #3]
    MOV32 x9, CH_LIGHT
    add x0, x0, x9
    add w1, w20, #0xa3
    MOV32 x2, LIGHT_BYTES
    bl _memset
    add x20, x20, #1
    cmp x20, #9
    b.ne 1b
    LEAVE

; ---- Reference: every cell of the whole window, over and over, until a round changes nothing ----

; ref_relax(x0 plane, w1 level above the world)
ref_relax:
    ADR x2, ref_op
1:  mov w3, #0                      ; changed
    mov x4, #0                      ; cell
    mov w5, #0                      ; y
2:  mov w6, #0                      ; z
3:  mov w7, #0                      ; x
4:  add x8, x0, x4
    mov w9, #0                      ; brightest neighbour
.macro NEAR off
    ldrb w10, [x8, #\off]
    cmp w10, w9
    csel w9, w10, w9, hi
.endm
    cbz w7, 5f
    NEAR -1
5:  cmp w7, #RW-1
    b.eq 5f
    NEAR 1
5:  cbz w6, 5f
    NEAR -RW
5:  cmp w6, #RW-1
    b.eq 5f
    NEAR RW
5:  cbz w5, 5f
    sub x8, x8, #RLAYER
    NEAR 0
    add x8, x8, #RLAYER
5:  mov w10, w1
    cmp w5, #WORLD_H-1
    b.eq 5f
    ldrb w10, [x8, #RLAYER]
5:  cmp w10, w9
    csel w9, w10, w9, hi
    ldrb w11, [x2, x4]              ; loses max(1, opacity)
    cmp w11, #1
    csinc w11, w11, wzr, hi
    sub w9, w9, w11
    ldrb w12, [x8]
    cmp w9, w12
    b.le 5f
    strb w9, [x8]
    mov w3, #1
5:  add x4, x4, #1
    add w7, w7, #1
    cmp w7, #RW
    b.ne 4b
    add w6, w6, #1
    cmp w6, #RW
    b.ne 3b
    add w5, w5, #1
    cmp w5, #WORLD_H
    b.ne 2b
    cbnz w3, 1b
    ret

; reference(): fills ref_sky and ref_blk from the blocks
reference:
    ENTER 0
    ADR x19, ref_op
    ADR x20, ref_sky
    ADR x21, ref_blk
    ADR x22, _block_props
    mov w23, #MIN_Y
1:  mov w24, #-16
2:  mov w25, #-16
3:  mov w0, w25
    mov w1, w23
    mov w2, w24
    bl get
    uxtw x0, w0
    add x9, x22, x0, lsl #5
    ldrb w10, [x9, #BP_OPACITY]
    strb w10, [x19], #1
    ldrb w10, [x9, #BP_LIGHT]
    strb w10, [x21], #1
    strb wzr, [x20], #1
    add w25, w25, #1
    cmp w25, #32
    b.ne 3b
    add w24, w24, #1
    cmp w24, #32
    b.ne 2b
    add w23, w23, #1
    cmp w23, #MAX_Y
    b.ne 1b
    ; 15 falls from the top of each column to its first block that dims it
    ADR x19, ref_op
    ADR x20, ref_sky
    mov w12, #15
    mov w9, #0
4:  MOV32 x10, RLAYER*(WORLD_H-1)
    add x10, x10, x9
5:  ldrb w11, [x19, x10]
    cbnz w11, 6f
    strb w12, [x20, x10]
    subs x10, x10, #RLAYER
    b.pl 5b
6:  add w9, w9, #1
    cmp w9, #RLAYER
    b.ne 4b
    ADR x0, ref_sky
    mov w1, #15
    bl ref_relax
    ADR x0, ref_blk
    mov w1, #0
    bl ref_relax
    LEAVE

; run(x0 name): lights the centre chunk and compares every byte with the reference
run:
    ENTER 0
    mov x19, x0
    bl prepare
    bl hash_rest
    mov x20, x0
    ADR x0, chunks
    CKCALL _light_chunk
    bl hash_rest
    cmp x0, x20
    cset x0, eq
    CHECK "wrote outside the light of n[4]", #0
    bl reference
    ADR x20, ref_sky
    ADR x21, ref_blk
    mov w9, #(16*RW + 16)
    add x20, x20, x9
    add x21, x21, x9
    ADR x9, chunks
    ldr x22, [x9, #32]
    MOV32 x9, CH_LIGHT
    add x22, x22, x9
    mov w23, #0                     ; index in the chunk
1:  ldrb w9, [x20], #1
    ldrb w10, [x21], #1
    orr w9, w10, w9, lsl #4
    ldrb w10, [x22, x23]
    cmp w9, w10
    cset x0, eq
    mov x1, x19
    mov x2, x23
    bl _t_check
    add w23, w23, #1
    tst w23, #15
    b.ne 1b
    add x20, x20, #RW-16
    add x21, x21, #RW-16
    tst w23, #255
    b.ne 1b
    add x20, x20, #(RLAYER - 16*RW)
    add x21, x21, #(RLAYER - 16*RW)
    MOV32 x9, LIGHT_BYTES
    cmp x23, x9
    b.ne 1b
    ADR x9, worlds
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    LEAVE

; ---- Pseudo-random worlds ----

; terrain(w0 lowest ground, w1 height range, w2 caves, w3 lights): hills, sea, caves with lava,
; trees, glass roofs, torches
terrain:
    ENTER 256
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w28, w3
    bl reset
    mov x22, #0                     ; ground heights on a grid of 7x7, 8 blocks apart
1:  mov w0, w20
    bl rnd
    add w0, w0, w19
    str w0, [sp, x22, lsl #2]
    add x22, x22, #1
    cmp x22, #49
    b.ne 1b
    mov w22, #0                     ; z
2:  mov w23, #0                     ; x
3:  lsr w9, w22, #3                 ; bilinear between four grid points
    mov w10, #7
    mul w9, w9, w10
    add w9, w9, w23, lsr #3
    add x9, sp, w9, uxtw #2
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #28]
    and w14, w23, #7
    and w15, w22, #7
    sub w11, w11, w10
    lsl w10, w10, #3
    madd w10, w11, w14, w10
    sub w13, w13, w12
    lsl w12, w12, #3
    madd w12, w13, w14, w12
    sub w12, w12, w10
    lsl w10, w10, #3
    madd w10, w12, w15, w10
    asr w24, w10, #6                ; ground height
    mov w25, #MIN_Y                 ; y
4:  mov w3, #B_BEDROCK
    cmp w25, #MIN_Y
    b.eq 5f
    mov w3, #B_STONE
    sub w9, w24, #3
    cmp w25, w9
    b.lt 5f
    mov w3, #B_DIRT
    cmp w25, w24
    b.lt 5f
    mov w3, #B_GRASS_BLOCK
    b.eq 5f
    mov w3, #B_WATER
5:  sub w0, w23, #16
    mov w1, w25
    sub w2, w22, #16
    bl put
    add w25, w25, #1
    cmp w25, w24
    b.le 4b
    cmp w25, #SEA_LEVEL
    b.lt 4b
    add w23, w23, #1
    cmp w23, #48
    b.ne 3b
    add w22, w22, #1
    cmp w22, #48
    b.ne 2b

    ; Caves: random walks that hollow out boxes, lava near the bottom
6:  cbz w21, 9f
    sub w21, w21, #1
    mov w0, #48
    bl rnd
    sub w22, w0, #16
    mov w0, #48
    bl rnd
    sub w23, w0, #16
    mov w0, #120
    bl rnd
    sub w24, w0, #60
    mov w25, #50
7:  mov w0, #5
    bl rnd
    add w22, w22, w0
    sub w22, w22, #2
    mov w0, #5
    bl rnd
    add w23, w23, w0
    sub w23, w23, #2
    mov w0, #3
    bl rnd
    add w24, w24, w0
    sub w24, w24, #1
    cmp w24, #-61
    b.lt 8f
    mov w0, w22
    mov w1, w24
    mov w2, w23
    add w3, w22, #2
    add w4, w24, #2
    add w5, w23, #2
    cmp w24, #-54
    mov w6, #B_LAVA
    csel w6, w6, wzr, lt
    bl box
8:  subs w25, w25, #1
    b.ne 7b
    b 6b

    ; Trees
9:  mov w25, #30
1:  mov w0, #48
    bl rnd
    sub w22, w0, #16
    mov w0, #48
    bl rnd
    sub w23, w0, #16
    mov w24, #MAX_Y-1
2:  sub w24, w24, #1
    mov w0, w22
    mov w1, w24
    mov w2, w23
    bl get
    cbz w0, 2b
    cmp w0, #B_GRASS_BLOCK
    b.ne 5f
    sub w0, w22, #2
    add w1, w24, #4
    sub w2, w23, #2
    add w3, w22, #2
    add w4, w24, #5
    add w5, w23, #2
    mov w6, #B_OAK_LEAVES
    bl box
    sub w0, w22, #1
    add w1, w24, #6
    sub w2, w23, #1
    add w3, w22, #1
    add w4, w24, #7
    add w5, w23, #1
    mov w6, #B_BIRCH_LEAVES
    bl box
    mov w0, w22
    add w1, w24, #1
    mov w2, w23
    mov w3, w22
    add w4, w24, #6
    mov w5, w23
    mov w6, #B_OAK_LOG
    bl box
5:  subs w25, w25, #1
    b.ne 1b

    ; Flat glass and stone roofs over the ground
    mov w25, #12
1:  mov w0, #44
    bl rnd
    sub w22, w0, #16
    mov w0, #44
    bl rnd
    sub w23, w0, #16
    mov w0, #20
    bl rnd
    add w1, w0, w19
    add w1, w1, w20
    mov w0, w22
    mov w2, w23
    add w3, w22, #5
    mov w4, w1
    add w5, w23, #4
    tst w25, #1
    mov w6, #B_GLASS
    mov w9, #B_STONE
    csel w6, w6, w9, eq
    bl box
    subs w25, w25, #1
    b.ne 1b

    ; Torches in the air: every second one beside a border or corner of the centre chunk
    cbz w28, 9f
1:  mov w0, #48
    bl rnd
    sub w22, w0, #16
    mov w0, #48
    bl rnd
    sub w23, w0, #16
    tbz w28, #0, 2f
    mov w0, #4
    bl rnd
    sub w22, w0, #2                 ; -2..1
    add w9, w22, #16
    tst w28, #2
    csel w22, w22, w9, eq
    tst w28, #4
    b.eq 2f
    mov w0, #4
    bl rnd
    sub w23, w0, #2
    add w9, w23, #16
    tst w28, #8
    csel w23, w23, w9, eq
2:  add w0, w19, w20
    add w0, w0, #64
    bl rnd
    sub w1, w0, #60
    mov w0, w22
    mov w2, w23
    mov w3, #B_TORCH
    bl put_air
    subs w28, w28, #1
    b.ne 1b
9:  LEAVE

; soup(w0 lowest y, w1 highest y, w2 percent air, w3 ids): any block with an id below w3 anywhere
soup:
    ENTER 0
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w25, w3
    bl reset
1:  mov w22, #-16
2:  mov w23, #-16
3:  mov w0, #100
    bl rnd
    cmp w0, w21
    b.lo 4f
    mov w0, w25
    bl rnd
    mov w3, w0
    mov w0, w23
    mov w1, w19
    mov w2, w22
    bl put
4:  add w23, w23, #1
    cmp w23, #32
    b.ne 3b
    add w22, w22, #1
    cmp w22, #32
    b.ne 2b
    add w19, w19, #1
    cmp w19, w20
    b.le 1b
    LEAVE

; glass_soup(w0 lowest y, w1 highest y): half air, half blocks light passes, and a few lamps
glass_soup:
    ENTER 16
    mov w19, w0
    mov w20, w1
    bl reset
    MOV64 x9, 0x07150b01212d0c07    ; water, glass, snow, glowstone, stone, leaves, ice, water
    str x9, [sp]
1:  mov w22, #-16
2:  mov w23, #-16
3:  mov w0, #500
    bl rnd
    mov w3, #B_TORCH
    cbz w0, 5f
    mov w0, #16
    bl rnd
    cmp w0, #8
    b.hs 4f
    ldrb w3, [sp, w0, uxtw]
    cmp w3, #B_GLOWSTONE            ; most lamps become stone
    b.ne 5f
    mov w0, #40
    bl rnd
    cmp w0, #0
    mov w9, #B_STONE
    mov w3, #B_GLOWSTONE
    csel w3, w3, w9, eq
5:  mov w0, w23
    mov w1, w19
    mov w2, w22
    bl put
4:  add w23, w23, #1
    cmp w23, #32
    b.ne 3b
    add w22, w22, #1
    cmp w22, #32
    b.ne 2b
    add w19, w19, #1
    cmp w19, w20
    b.le 1b
    LEAVE

; bench(x0 name): times the current world
bench:
    ENTER 32
    mov x19, x0
    bl prepare
    ADR x20, times
    mov x21, #0
1:  bl _rt_time_ns
    mov x22, x0
    ADR x0, chunks
    bl _light_chunk
    bl _rt_time_ns
    sub x0, x0, x22
    mov x9, x21                     ; insertion sort
2:  cbz x9, 3f
    sub x10, x9, #1
    ldr x11, [x20, x10, lsl #3]
    cmp x11, x0
    b.ls 3f
    str x11, [x20, x9, lsl #3]
    mov x9, x10
    b 2b
3:  str x0, [x20, x9, lsl #3]
    add x21, x21, #1
    cmp x21, #RUNS
    b.ne 1b
    mov x12, #1000
    ldr x9, [x20, #(RUNS/2*8)]
    ldr x10, [x20]
    ldr x11, [x20, #(RUNS*95/100*8)]
    udiv x9, x9, x12
    udiv x10, x10, x12
    udiv x11, x11, x12
    stp x19, x9, [sp]
    stp x10, x11, [sp, #16]
    CSTR x0, "time %-18s median %ld us, best %ld us, 95%% %ld us\n"
    bl _printf
    LEAVE

FN _main
    ENTER 0
    bl _o_init

    ; Empty and full
    bl reset
    RUN "all air"
    EXPECT "all air", 0, -64, 0, 15, 0
    EXPECT "all air", 15, 319, 15, 15, 0
    BOX -16, -64, -16, 31, 319, 31, B_STONE
    RUN "all stone to the top"
    EXPECT "all stone", 7, 319, 7, 0, 0
    EXPECT "all stone", 0, -64, 0, 0, 0

    ; A torch in a dark tunnel: 14 at the torch, one less per block both ways
    bl reset
    BOX -16, -64, -16, 31, 40, 31, B_STONE
    BOX -16, 0, 8, 31, 0, 8, B_AIR
    PUT 2, 0, 8, B_TORCH
    RUN "tunnel"
    mov w19, #0
1:  mov w0, w19
    mov w1, #0
    mov w2, #8
    bl light_at
    subs w9, w19, #2
    cneg w9, w9, mi
    mov w10, #14
    sub w10, w10, w9
    cmp w0, w10
    cset x0, eq
    CHECK "tunnel falls by one", x19
    add w19, w19, #1
    cmp w19, #16
    b.ne 1b
    EXPECT "tunnel wall", 2, 1, 8, 0, 0
    EXPECT "above the tunnel", 2, 41, 8, 15, 0

    ; The same from each of the four sides, 3 blocks outside: 11 in the first block
    bl reset
    BOX -16, -64, -16, 31, 40, 31, B_STONE
    BOX -16, 0, 8, 31, 0, 8, B_AIR
    PUT -3, 0, 8, B_TORCH
    BOX 4, 5, -16, 4, 5, 31, B_AIR
    PUT 4, 5, -3, B_TORCH
    BOX -16, 10, 8, 31, 10, 8, B_AIR
    PUT 18, 10, 8, B_TORCH
    BOX 4, 15, -16, 4, 15, 31, B_AIR
    PUT 4, 15, 18, B_TORCH
    RUN "tunnels across borders"
    EXPECT "from the west", 0, 0, 8, 0, 11
    EXPECT "from the west", 10, 0, 8, 0, 1
    EXPECT "from the west", 11, 0, 8, 0, 0
    EXPECT "from the north", 4, 5, 0, 0, 11
    EXPECT "from the north", 4, 5, 10, 0, 1
    EXPECT "from the east", 15, 10, 8, 0, 11
    EXPECT "from the east", 5, 10, 8, 0, 1
    EXPECT "from the south", 4, 15, 15, 0, 11
    EXPECT "from the south", 4, 15, 5, 0, 1

    ; A crooked path from the corner chunk: 15 at (-2,-2), four steps to (0,0)
    bl reset
    BOX -16, -64, -16, 31, 40, 31, B_STONE
    PUT -2, 0, -2, B_GLOWSTONE
    PUT -1, 0, -2, B_AIR
    PUT -1, 0, -1, B_AIR
    PUT 0, 0, -1, B_AIR
    PUT 0, 0, 0, B_AIR
    RUN "corner path"
    EXPECT "corner path", 0, 0, 0, 0, 11
    EXPECT "corner path wall", 1, 0, 0, 0, 0

    ; Flat dark rooms. The lamp's light just reaches the chunk's corner, or just does not.
    bl reset
    BOX -16, -64, -16, 31, 40, 31, B_STONE
    BOX -16, 0, -16, 31, 0, 31, B_AIR
    PUT -7, 0, -7, B_GLOWSTONE
    PUT 22, 0, 22, B_GLOWSTONE
    PUT 22, 0, -8, B_GLOWSTONE
    BOX -16, 5, -16, 31, 5, 31, B_AIR
    PUT -14, 5, 3, B_GLOWSTONE
    PUT 3, 5, 30, B_GLOWSTONE
    PUT 7, 5, -14, B_LAVA
    PUT 12, 5, 29, B_GLOWSTONE
    RUN "corner reach"
    EXPECT "14 steps", 0, 0, 0, 0, 1
    EXPECT "15 steps", 1, 0, 0, 0, 0
    EXPECT "14 steps", 15, 0, 15, 0, 1
    EXPECT "15 steps", 15, 0, 0, 0, 0
    EXPECT "14 steps west", 0, 5, 3, 0, 1
    EXPECT "15 steps west", 0, 5, 4, 0, 0
    EXPECT "15 steps south", 3, 5, 15, 0, 0
    EXPECT "14 steps north", 7, 5, 0, 0, 1
    EXPECT "14 steps south", 12, 5, 15, 0, 1

    ; Roofs. Below one block every side is full light, below 3x3 the middle is two steps away.
    bl reset
    BOX -16, -64, -16, 31, -1, 31, B_STONE
    PUT 3, 10, 3, B_STONE
    BOX 9, 10, 9, 11, 10, 11, B_STONE
    PUT 3, 10, 12, B_GLASS
    RUN "roofs"
    EXPECT "on the roof", 3, 11, 3, 15, 0
    EXPECT "in the roof", 3, 10, 3, 0, 0
    EXPECT "under the roof", 3, 9, 3, 14, 0
    EXPECT "under the roof", 3, 0, 3, 14, 0
    EXPECT "beside the roof", 4, 9, 3, 15, 0
    EXPECT "3x3 middle", 10, 9, 10, 13, 0
    EXPECT "3x3 edge", 9, 9, 10, 14, 0
    EXPECT "under glass", 3, 9, 12, 15, 0
    EXPECT "ground", 3, -1, 3, 0, 0

    ; Water loses one level per block of depth
    bl reset
    BOX -16, -64, -16, 31, -21, 31, B_STONE
    BOX -16, -20, -16, 31, -1, 31, B_WATER
    RUN "water"
    mov w19, #1
1:  mov w0, #6
    neg w1, w19
    mov w2, #9
    bl light_at
    mov w9, #15
    subs w9, w9, w19
    csel w9, w9, wzr, pl
    cmp w0, w9, lsl #4
    cset x0, eq
    CHECK "water depth", x19
    add w19, w19, #1
    cmp w19, #21
    b.ne 1b
    ; Leaves everywhere: 14 in them, then air loses one per block, as this is no longer 15
    bl reset
    BOX -16, -64, -16, 31, -1, 31, B_STONE
    BOX -16, 10, -16, 31, 10, 31, B_OAK_LEAVES
    RUN "leaves"
    EXPECT "in leaves", 8, 10, 8, 14, 0
    EXPECT "under leaves", 8, 9, 8, 13, 0
    EXPECT "under leaves", 8, 0, 8, 4, 0

    ; A shaft to the bottom with a side room
    bl reset
    BOX -16, -64, -16, 31, 100, 31, B_STONE
    BOX 0, -63, 15, 0, 100, 15, B_AIR
    BOX 1, -63, 15, 8, -63, 15, B_AIR
    BOX -9, -40, 0, -9, 100, 0, B_AIR
    BOX -9, -40, 0, 8, -40, 0, B_AIR
    RUN "shaft"
    EXPECT "shaft", 0, 100, 15, 15, 0
    EXPECT "shaft", 0, -63, 15, 15, 0
    EXPECT "shaft floor", 0, -64, 15, 0, 0
    EXPECT "side room", 1, -63, 15, 14, 0
    EXPECT "side room", 8, -63, 15, 7, 0
    EXPECT "shaft next door", 0, -40, 0, 6, 0
    EXPECT "shaft next door", 5, -40, 0, 1, 0

    ; World top and bottom
    bl reset
    PUT 3, 319, 3, B_WATER
    PUT 8, 319, 8, B_STONE
    PUT 12, 319, 12, B_GLOWSTONE
    PUT 0, -64, 0, B_GLOWSTONE
    RUN "top and bottom"
    EXPECT "water at the top", 3, 319, 3, 14, 0
    EXPECT "stone at the top", 8, 319, 8, 0, 0
    EXPECT "below stone at the top", 8, 318, 8, 14, 6   ; 9 steps from the lamp
    EXPECT "lamp at the top", 12, 319, 12, 0, 15
    EXPECT "beside the lamp", 11, 319, 12, 15, 14
    EXPECT "below the lamp", 12, 318, 12, 14, 14
    EXPECT "lamp at the bottom", 0, -64, 0, 0, 15
    EXPECT "above the lamp", 0, -63, 0, 15, 14

    ; Block light above the highest block
    bl reset
    BOX -16, -64, -16, 31, -1, 31, B_STONE
    PUT 8, 0, 8, B_GLOWSTONE
    RUN "lamp on top"
    EXPECT "above the highest", 8, 1, 8, 15, 14
    EXPECT "above the highest", 8, 14, 8, 15, 1
    EXPECT "above the highest", 8, 15, 8, 15, 0

    ; Lamps in solid rock, and two lights that overlap
    bl reset
    BOX -16, -64, -16, 31, 20, 31, B_STONE
    PUT 5, 5, 5, B_GLOWSTONE
    BOX 0, -5, 0, 15, -5, 0, B_AIR
    PUT 2, -5, 0, B_TORCH
    PUT 8, -5, 0, B_LAVA
    BOX 12, -20, 12, 12, -10, 12, B_AIR
    PUT 12, -15, 12, B_GLOWSTONE
    RUN "lamps in rock"
    EXPECT "in rock", 5, 5, 5, 0, 15
    EXPECT "beside it", 5, 6, 5, 0, 0
    EXPECT "torch side", 4, -5, 0, 0, 12
    EXPECT "middle", 5, -5, 0, 0, 12
    EXPECT "torch keeps its own", 2, -5, 0, 0, 14
    EXPECT "beside the torch", 1, -5, 0, 0, 13
    EXPECT "lava side", 7, -5, 0, 0, 14
    EXPECT "up a pipe", 12, -14, 12, 0, 14
    EXPECT "up a pipe", 12, -10, 12, 0, 10
    EXPECT "down a pipe", 12, -20, 12, 0, 10

    ; Pseudo-random worlds
.macro TERRAIN name, base, range, caves, lights
    mov w0, #\base
    mov w1, #\range
    mov w2, #\caves
    mov w3, #\lights
    bl terrain
    RUN "\name"
.endm
    TERRAIN "hills 1", 58, 24, 25, 120
    TERRAIN "hills 2", 58, 24, 25, 120
    TERRAIN "coast", 48, 24, 40, 200
    TERRAIN "deep sea", 25, 20, 30, 60
    TERRAIN "mountains", 60, 150, 60, 200
    TERRAIN "caves", 70, 30, 200, 300
    TERRAIN "sky high", 240, 78, 100, 300
.macro SOUP name, lo, hi, air, ids=NUM_BLOCKS
    mov w0, #\lo
    mov w1, #\hi
    mov w2, #\air
    mov w3, #\ids
    bl soup
    RUN "\name"
.endm
    SOUP "soup 1", -64, 60, 55
    SOUP "soup 2", 0, 100, 75
    SOUP "soup 3", 200, 319, 90
    SOUP "rock soup 1", -64, 319, 60, B_WATER+1
    SOUP "rock soup 2", -64, 200, 68, B_WATER+1
    mov w0, #-64
    mov w1, #80
    bl glass_soup
    RUN "glass soup 1"
    mov w0, #180
    mov w1, #319
    bl glass_soup
    RUN "glass soup 2"

    ; Speed, on worlds of the kinds above
    mov w0, #58
    mov w1, #24
    mov w2, #25
    mov w3, #20
    bl terrain
    CSTR x0, "hills"
    bl bench
    mov w0, #25
    mov w1, #20
    mov w2, #25
    mov w3, #0
    bl terrain
    CSTR x0, "deep sea"
    bl bench
    mov w0, #60
    mov w1, #150
    mov w2, #200
    mov w3, #300
    bl terrain
    CSTR x0, "mountains, caves"
    bl bench
    mov w0, #-64
    mov w1, #319
    mov w2, #60
    mov w3, #(B_WATER+1)
    bl soup
    CSTR x0, "rock soup"
    bl bench

    mov w19, #0
1:  ADR x9, chunks
    ldr x0, [x9, w19, uxtw #3]
    bl _chunk_free
    add w19, w19, #1
    cmp w19, #9
    b.ne 1b
    ADR x9, worlds
    ldr x9, [x9]
    str x9, [sp, #-16]!
    CSTR x0, "light: %ld worlds equal the reference unless listed above\n"
    bl _printf
    add sp, sp, #16
    CSTR x0, "light"
    bl _t_done
    LEAVE
