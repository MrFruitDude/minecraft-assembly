; structure.s: _sg_locate against what a real Horizon server answered to /locate, and _sg_inside, _sg_refs, _sg_hold,
; _sg_want on what it finds. Fixtures: build/t_sg/located.bin {i64 seed, i32 dimension, x, z, 0, char name[64]}[],
; written by test/sg_locate.py from the recordings of test/sg_server.py.
.include "test.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "structure.inc"
.set LB, 88
.zerofill __DATA,__bss,buf,LB*256,3
.zerofill __DATA,__bss,want,256,3
.zerofill __DATA,__bss,wg,8,3
.zerofill __DATA,__bss,more,8,3
.zerofill __DATA,__bss,lvl,LVL_DIM+4096,4
.zerofill __DATA,__bss,eyeres,12*400,3
.zerofill __DATA,__bss,refs,12*256,3
.text
; world(x0 seed, w1 dimension) -> x0 WT*
world:
    ENTER
    mov x20, x0
    mov w21, w1
    bl _wa_open
    mov x0, x20
    mov w1, w21
    mov x2, #0
    mov x3, #0
    bl _wg_make
    mov x19, x0
    CKCALL _sg_make
    mov x0, x19
    CKCALL _dc_make
    mov x0, x19
    bl _wt_new
    LEAVE
; stands in for worldgen.s; the worker comes from structure.s's own _gen_lend
FN _gen_world
    ADR x9, wg
    ldr x0, [x9]
    ret

.section __TEXT,__const
.p2align 2
; stronghold chunks of seed 1234 as vanilla has them: horizon-world/src/worldgen/generator.rs, stronghold_rings_match_vanilla
known: .long 0, -100, -125,  1, 131, -12,  111, 1190, -560,  113, 1305, -112
.text
; eyes(x0 seed, w1 1 = seed 1234): _sg_nearest_stronghold from many places against a search through all rings
.set NEYES, 400
eyes:
    ENTER 48
    mov w27, w1
    mov w1, #0
    bl world
    ldr x20, [x0, #WT_WG]
    ADR x9, wg
    str x20, [x9]
    ldr x21, [x20, #WG_STRUCT]
    ADR x22, eyeres
    mov w23, #0
    mov x24, #0                     ; time of the longest
    MOV32 w25, 12345
1:  bl place
    bl _clock
    mov x26, x0
    ADR x0, lvl
    ldp w1, w2, [sp]
    mov x3, x22
    CKCALL _sg_nearest_stronghold
    CHECK "a stronghold", x23
    bl _clock
    sub x0, x0, x26
    cmp x0, x24
    csel x24, x0, x24, hi
    ldr w9, [x22, #4]
    cmp w9, #0
    cset w0, eq
    CHECK "height 0", x23
    cbnz w23, 2f
    ; how many the first one searched
    ldr x9, [x21, #SG_RINGS]
    ldr w10, [x21, #SG_NRINGS]
    mov w11, #0
11: ldr w12, [x9, #RN_DONE]
    add w11, w11, w12
    add x9, x9, #RN_BYTES
    subs w10, w10, #1
    b.ne 11b
    str w11, [sp, #40]
    cmp w11, #8
    cset w0, ls
    CHECK "few searches for the first", x11
2:  add x22, x22, #12
    add w23, w23, #1
    cmp w23, #NEYES
    b.ne 1b
    ; all of them: from its own place on the ring each is searched for
    ldr x19, [x21, #SG_RINGS]
    ldr w23, [x21, #SG_NRINGS]
3:  ADR x0, lvl
    ldp w1, w2, [x19, #RN_X]
    lsl w1, w1, #4
    lsl w2, w2, #4
    add w1, w1, #8
    add w2, w2, #8
    add x3, sp, #16
    CKCALL _sg_nearest_stronghold
    ldr w0, [x19, #RN_DONE]
    CHECK "searched", x23
    add x19, x19, #RN_BYTES
    subs w23, w23, #1
    b.ne 3b
    ; and again
    ADR x22, eyeres
    mov w23, #0
    MOV32 w25, 12345
4:  bl place
    ldr x9, [x21, #SG_RINGS]
    ldr w10, [x21, #SG_NRINGS]
    mov x11, #-1
5:  ldp w12, w13, [x9, #RN_FX]
    lsl w12, w12, #4
    lsl w13, w13, #4
    ldp w14, w15, [sp]
    sub w14, w14, w12
    sub w14, w14, #8
    sub w15, w15, w13
    sub w15, w15, #8
    smull x14, w14, w14
    smaddl x14, w15, w15, x14
    cmp x14, x11
    b.hs 6f
    mov x11, x14
    stp w12, w13, [sp, #8]
6:  add x9, x9, #RN_BYTES
    subs w10, w10, #1
    b.ne 5b
    ldp w12, w13, [sp, #8]
    ldr w14, [x22], #8
    ldr w15, [x22], #4
    cmp w12, w14
    ccmp w13, w15, #0, eq
    cset w0, eq
    CHECK "the nearest of all rings", x23
    add w23, w23, #1
    cmp w23, #NEYES
    b.ne 4b
    ; vanilla's
    cbz w27, 8f
    ADR x19, known
    mov w23, #4
7:  ldp w9, w10, [x19], #8
    ldr w11, [x19], #4
    ldr x12, [x21, #SG_RINGS]
    add x12, x12, x9, lsl #5
    ldp w13, w14, [x12, #RN_FX]
    cmp w13, w10
    ccmp w14, w11, #0, eq
    cset w0, eq
    CHECK "where vanilla has it", x23
    subs w23, w23, #1
    b.ne 7b
8:  ; another dimension than the generator's
    ADR x0, lvl
    mov w9, #1
    str w9, [x0, #LVL_DIM]
    mov w1, #0
    mov w2, #0
    add x3, sp, #16
    CKCALL _sg_nearest_stronghold
    eor w0, w0, #1
    CHECK "none in the nether", x23
    ADR x0, lvl
    str wzr, [x0, #LVL_DIM]
    ldr w9, [sp, #40]
    stp x9, x24, [sp, #-16]!
    CSTR x0, "ran  eyes of ender: 400 places, the first searched %ld of 128 rings, longest call %ld us\n"
    bl _printf
    add sp, sp, #16
    bl _wa_close
    LEAVE
; place(w25 random, x29 frame of eyes) -> the next x, z within 24,000 blocks at its [sp]
place:
    mov w10, #2
1:  MOV32 w9, 1103515245
    mul w25, w25, w9
    mov w9, #12345
    add w25, w25, w9
    lsr w11, w25, #8
    mov w9, #48000
    udiv w12, w11, w9
    msub w11, w12, w9, w11
    mov w9, #24000
    sub w11, w11, w9
    mov w12, w13
    mov w13, w11
    subs w10, w10, #1
    b.ne 1b
    stp w12, w13, [sp]
    ret

; passes over the start in one chunk. x0 = i32[2]
once:
    ldp w9, w10, [x0]
    cmp w9, w2
    ccmp w10, w3, #0, eq
    cset w0, eq
    ret

all:
    mov w0, #1
    ret

; nothing(x0 cstr structure, x1 cstr radius): how long a search takes that passes over every start, seed 1234, overworld
nothing:
    ENTER 32
    mov x19, x0
    mov x0, x1
    bl _atoi
    mov w21, w0
    MOV64 x0, 1234
    mov w1, #0
    bl world
    mov x20, x0
    ldr x0, [x20, #WT_WG]
    mov x1, x19
    ADR x2, want
    CKCALL _sg_want
    CHECK "name known", x21
    bl _clock
    mov x22, x0
    mov x0, x20
    ADR x1, want
    mov w2, #0
    mov w3, #0
    mov w4, w21
    ADR x5, all
    mov x7, sp
    CKCALL _sg_locate
    eor w0, w0, #1
    CHECK "nothing found", x21
    bl _clock
    sub x0, x0, x22
    stp x19, x21, [sp, #-32]!
    str x0, [sp, #16]
    CSTR x0, "%s: nothing within %ld, %ld us\n"
    bl _printf
    CSTR x0, "structloc"
    bl _t_done
    LEAVE

FN _main
    ENTER 80
    mov w19, w0
    mov x20, x1
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP all: no data pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cmp w19, #3                     ; t_structloc minecraft:mansion 100
    b.ne 1f
    ldp x0, x1, [x20, #8]
    bl nothing
    LEAVE
1:
    CSTR x0, "build/t_sg/located.bin"
    CSTR x1, "rb"
    bl _fopen
    cbnz x0, 2f
    CSTR x0, "SKIP all: no recorded answers, run test/sg_locate.py\n"
    bl _printf
    mov w0, #0
    LEAVE
2:  str x0, [sp, #56]
    CSTR x0, "SG_MORE"
    bl _getenv
    ADR x9, more
    str x0, [x9]
    ldr x3, [sp, #56]
    ADR x0, buf
    mov x1, #LB
    mov x2, #256
    bl _fread
    mov w28, w0
    ADR x19, buf
    mov x20, #0                     ; WT
    mov w27, #0                     ; starts that were not held when they were found
Lone:
    cbz w28, Ldone
    cbz x20, 1f
    ldr x9, [x20, #WT_WG]
    ldr x10, [x9, #WG_SEED]
    ldr x11, [x19]
    ldr w12, [sp, #64]
    ldr w13, [x19, #8]
    cmp x10, x11
    ccmp w12, w13, #0, eq
    b.eq 2f
    bl _wa_close
1:  ldr x0, [x19]
    ldr w1, [x19, #8]
    str w1, [sp, #64]
    bl world
    mov x20, x0
2:  ldr x21, [x20, #WT_WG]
    ADR x0, want
    mov w1, #0
    mov w2, #256
    bl _memset
    mov x0, x21
    add x1, x19, #24
    ADR x2, want
    CKCALL _sg_want
    cmp w0, #1
    cset w0, eq
    CHECK "name known", x28
    bl _clock
    mov x22, x0
    mov x0, x20
    ADR x1, want
    mov w2, #0
    mov w3, #0
    mov w4, #100
    mov x5, #0
    add x7, sp, #16
    CKCALL _sg_locate
    mov w23, w0
    CHECK "found", x28
    bl _clock
    sub x22, x0, x22
    ldr w9, [sp, #20]
    ldr w10, [sp, #28]
    ldp w11, w12, [x19, #12]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset w0, eq
    CHECK "same place as the server", x28
    ldp w9, w10, [sp, #16]
    ldr w11, [sp, #28]
    ldp w12, w13, [x19, #12]
    add x14, x19, #24
    stp x14, x9, [sp, #-64]!
    stp x10, x11, [sp, #16]
    stp x12, x13, [sp, #32]
    str x22, [sp, #48]
    CSTR x0, "%s: structure %d at %d %d, server %d %d, %ld us\n"
    bl _printf
    add sp, sp, #64
    ; SG_MORE: the same structure from other places too, for comparing two versions of the search
    ADR x9, more
    ldr w9, [x9]
    cbz w9, 5f
    mov w24, #0
4:  mov w25, w24
    MOV32 w9, 70001
    madd w25, w25, w9, w28
    MOV32 w9, 40000
    msub w26, w24, w9, w25
    neg w26, w26
    mov x0, x20
    ADR x1, want
    mov w2, w25
    mov w3, w26
    mov w4, #12
    mov x5, #0
    add x7, sp, #32
    CKCALL _sg_locate
    ldp w9, w10, [sp, #32]
    ldp w11, w12, [sp, #40]
    cbnz w0, 3f
    mov x9, #0
    mov x10, #0
    mov x11, #0
    mov x12, #0
3:  stp x24, x0, [sp, #-48]!
    stp x9, x10, [sp, #16]
    stp x11, x12, [sp, #32]
    CSTR x0, "  from %ld: %ld, %d at %d %d %d\n"
    bl _printf
    add sp, sp, #48
    add w24, w24, #1
    cmp w24, #6
    b.ne 4b
5:
    ; the start is held by nobody yet; then a chunk of it refers to it
    mov x0, x21
    ldr w1, [sp, #16]
    bl _sg_name
    add x1, x19, #24
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "its name", x28
    ldr w24, [sp, #20]
    asr w24, w24, #4
    ldr w25, [sp, #28]
    asr w25, w25, #4
    mov x0, x21
    ldr w1, [sp, #16]
    mov w2, w24
    mov w3, w25
    add x4, sp, #48
    CKCALL _sg_inside
    cmn w0, #1
    cinc w27, w27, eq
    mov x0, x20
    ldr w1, [sp, #16]
    mov w2, w24
    mov w3, w25
    CKCALL _sg_hold
    CHECK "held", x28
    ; a corner of its first piece is inside, one block lower than the lowest corner of its reach is not
    ldr x9, [x20, #WT_STRUCT]
    ldr x9, [x9, #SW_SG]
    ldr x10, [x9, #SG_BUCK]
    mov w11, #4096
3:  ldr x12, [x10], #8
4:  cbz x12, 5f
    ldp w13, w14, [x12, #SR_CX]
    ldr w15, [x12, #SR_SD]
    ldr w16, [sp, #16]
    ldr w17, [x12, #SR_STATE]
    cmp w13, w24
    ccmp w14, w25, #0, eq
    ccmp w15, w16, #0, eq
    ccmp w17, #2, #0, eq
    b.eq 6f
    ldr x12, [x12, #SR_NEXT]
    b 4b
5:  subs w11, w11, #1
    b.ne 3b
    mov w0, #0
    CHECK "in the table", x28
    b Lnext
6:  mov x26, x12
    ldr x9, [x26, #SR_PC]
    ldr d0, [x9, #PI_BOX]
    str d0, [sp, #48]
    ldr w10, [x9, #PI_BOX+8]
    str w10, [sp, #56]
    mov x0, x21
    ldr w1, [sp, #16]
    mov w2, w24
    mov w3, w25
    add x4, sp, #48
    CKCALL _sg_inside
    str w0, [sp, #68]
    and w0, w0, #1
    CHECK "in its box", x28
    ldr x9, [x26, #SR_BOX]
    str x9, [sp, #48]
    ldr w9, [sp, #52]
    sub w9, w9, #1
    str w9, [sp, #52]
    mov x0, x21
    ldr w1, [sp, #16]
    mov w2, w24
    mov w3, w25
    add x4, sp, #48
    CKCALL _sg_inside
    and w0, w0, #1
    eor w0, w0, #1
    CHECK "below its box", x28
    ldr w9, [x26, #SR_PINS]
    cmp w9, #0
    cset w0, eq
    CHECK "no pins left", x28
    mov x0, x20
    ldr w1, [x26, #SR_PBOX]
    asr w1, w1, #4
    ldr w2, [x26, #SR_PBOX+8]
    asr w2, w2, #4
    ldr x9, [x26, #SR_PC]           ; the chunk of its first piece
    ldr w1, [x9, #PI_BOX]
    asr w1, w1, #4
    ldr w2, [x9, #PI_BOX+8]
    asr w2, w2, #4
    ADR x3, refs
    mov w4, #256
    CKCALL _sg_refs
    ADR x9, refs
7:  cbz w0, 8f
    ldp w10, w11, [x9], #8
    ldr w12, [x9], #4
    sub w0, w0, #1
    ldr w13, [sp, #16]
    cmp w10, w13
    ccmp w11, w24, #0, eq
    ccmp w12, w25, #0, eq
    b.ne 7b
    mov w0, #1
8:  CHECK "its chunk refers to it", x28
    ; without the nearest one there is another, not nearer
    ldr x9, [sp, #16]
    str x9, [sp, #32]
    ldr x9, [sp, #24]
    str x9, [sp, #40]
    stp w24, w25, [sp, #48]
    mov x0, x20
    ADR x1, want
    mov w2, #0
    mov w3, #0
    mov w4, #20
    ADR x5, once
    add x6, sp, #48
    add x7, sp, #32
    CKCALL _sg_locate
    cbz w0, Lnext                   ; none within 20 cells
    ldr w9, [sp, #36]
    ldr w10, [sp, #44]
    ldr w11, [sp, #20]
    ldr w12, [sp, #28]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset w0, ne
    CHECK "the skipped one is passed over", x28
Lnext:
    add x19, x19, #LB
    sub w28, w28, #1
    b Lone
Ldone:
    cmp w27, #60                    ; the rest lies near something asked about earlier
    cset w0, hi
    CHECK "a search keeps nothing", x27
    ; tags
    ADR x0, want
    mov w1, #0
    mov w2, #256
    bl _memset
    ldr x0, [x20, #WT_WG]
    CSTR x1, "#minecraft:village"
    ADR x2, want
    CKCALL _sg_want
    cmp w0, #5
    cset w0, eq
    CHECK "five villages", x28
    ldr x0, [x20, #WT_WG]
    CSTR x1, "minecraft:village_taiga"
    CKCALL _sg_find
    ADR x9, want
    ldrb w0, [x9, w0, uxtw]
    CHECK "taiga village in the tag", x28
    ldr x0, [x20, #WT_WG]
    CSTR x1, "minecraft:nothing"
    CKCALL _sg_find
    cmn w0, #1
    cset w0, eq
    CHECK "unknown name", x28
    MOV64 x0, 1234
    mov w1, #1
    bl eyes
    mov x0, #-9077
    mov w1, #0
    bl eyes
    CSTR x0, "structloc"
    bl _t_done
    LEAVE
