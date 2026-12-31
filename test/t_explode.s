; Tests for src/explode.s:  tools/t.sh explode pack rng jmath ray player ../test/stub_piston blocks ../test/stub_world
; Numbers named "java" were printed by java.util.HashMap (horizon-core java_hash_map.rs tests). Numbers named
; "model" come from a separate Python model of ServerExplosion (rays, HashSet order, Util.shuffle, exposure).
.include "test.inc"
.include "parity.inc"
.include "test/stub_proj.s"
.include "ge.inc"

.zerofill __DATA,__bss,Lset,32,3
.zerofill __DATA,__bss,Lorder,16*16384,4
.zerofill __DATA,__bss,Lxc,96,3
.zerofill __DATA,__bss,Lxp,96,3
.zerofill __DATA,__bss,Lvt,VT_SIZE,3
.zerofill __DATA,__bss,Lim,48,3
.zerofill __DATA,__bss,Lemits,16,3          ; u64 hash, u32 count, f32 radius
.zerofill __DATA,__bss,Lst,64,3             ; states by the names below
.set S_STONE, 0
.set S_DIRT, 4
.set S_OBS, 8
.set S_BED, 12
.set S_TNT, 16
.set S_FIRE, 20
.set S_WATER, 24
.set S_SOUL, 28
.set S_SFIRE, 32
.set S_RAIL, 36
.set S_PORTAL, 40

.section __TEXT,__const
    .p2align 3
Lhashes:    .long 1,17,33,49,0,16,2,18,34,3,35,4,20
Lputs:      .long 5,1,4,0,7,3,6,2,12,8,10,9,-1
Lwant12:    .long 5,4,1,0,3,2,7,6,8,10,9,12,-1
Lwant13:    .long 4,0,2,6,8,10,9,11,5,1,3,7,12,-1
Lcol10:     .long 3,4,5,6,7,8,9,10,0,2,1,-1
Lcol11:     .long 3,4,5,6,7,8,9,10,11,2,1,0,-1
Lcol12:     .long 3,4,5,6,7,8,9,10,11,12,1,0,2,-1
Lcol13:     .long 6,3,4,5,7,8,9,10,11,12,13,1,0,2,-1
Lcol14:     .long 6,3,4,5,7,8,9,14,10,11,12,13,1,0,2,-1
Lfnv0:      .quad 0xcbf29ce484222325
Lfnv1:      .quad 0x100000001b3
; blasts: centre, power, world (0 air, 1 stone below 10, 2 dirt below 12 with an obsidian wall at x = 3),
; cells, hash of the order, level random afterwards is checked through the shuffle
Lblasts:
    .double 0.5, 10.0, 0.5     %% .float 4.0 %% .long 0, 1134, 0 %% .quad 0x2d85a7b520ee930a, 0, 0
    .double 0.5, 10.0, 0.5     %% .float 4.0 %% .long 1, 575, 5  %% .quad 0xdbad8c8bafd048b7, 0x97cd5ca0dba6e292, 0x2196e5cf92ed
    .double 0.3, 10.2, -0.7    %% .float 6.0 %% .long 2, 649, 309 %% .quad 0x0067bafe94f3ac01, 0x41b98c1dd6b874dc, 0x6bdaa3effe57
    .double -7.25, 20.5, 9.75  %% .float 1.0 %% .long 0, 39, 0   %% .quad 0xce57e18f9e8b783a, 0, 0
    .double -7.25, 20.5, 9.75  %% .float 9.0 %% .long 0, 7806, 0 %% .quad 0x721916ff7e647e95, 0, 0
.set BLAST_SIZE, 64
Lcentre:    .double 0.5, 64.0, 0.5
Lreach:     .double 8.5, 64.0, 0.5   %% .double -3.5, 68.0, 4.5   %% .double 8.6, 64.0, 0.5
Lwallc:     .double 0.5, 61.3, 0.5   %% .double 0.5, 61.6, 0.5   %% .double 0.5, 61.9, 0.5
Lbody:      .double 4.2, 60.0, 0.2, 4.8, 61.8, 0.8
Lpackpath:  .asciz "build/pack/26.4.1.pack"
.text

.macro STATE name, at
    CSTR x0, "\name"
    bl _st_find
    str w0, [x19, #\at]
.endm
; w\r = state kept at \at
.macro GETS r, at
    ADR x\r, Lst
    ldr w\r, [x\r, #\at]
.endm

; FNV-1a over 3 words of each 16-byte record: x0 list, w1 count -> x0
Lfnv:
    ADR x9, Lfnv0
    ldp x10, x11, [x9]
1:  cbz w1, 3f
    mov w12, #3
2:  ldr w13, [x0], #4
    eor x10, x10, x13
    mul x10, x10, x11
    subs w12, w12, #1
    b.ne 2b
    add x0, x0, #4
    sub w1, w1, #1
    b 1b
3:  mov x0, x10
    ret

; Lset's order against the ids at x0 (ends with -1) -> 1 if equal
Lsame_order:
    ENTER
    mov x19, x0
    ADR x0, Lset
    ADR x1, Lorder
    CKCALL _xset_order
    ADR x9, Lorder
1:  ldr w10, [x19], #4
    cbz w0, 2f
    ldr w11, [x9], #16
    sub w0, w0, #1
    cmp w10, w11
    b.eq 1b
    mov x0, #0
    LEAVE
2:  cmn w10, #1
    cset w0, eq
    LEAVE

; put id w0 with hash w1
Lput:
    mov w4, w1
    mov w1, w0
    mov w2, #0
    mov w3, #0
    ADR x0, Lset
    ADR x16, _xset_put_hash
    b _ck_call

.macro SAME want, name
    ADR x0, \want
    bl Lsame_order
    CHECK "\name", xzr
.endm

Ltest_order:
    ENTER
    ADR x0, Lset
    bl _xset_init
    ADR x19, Lputs
1:  ldrsw x0, [x19], #4
    tbnz w0, #31, 2f
    ADR x9, Lhashes
    ldr w1, [x9, x0, lsl #2]
    bl Lput
    b 1b
2:  SAME Lwant12, "java order of 12 keys"
    mov w0, #11
    mov w1, #4
    bl Lput
    SAME Lwant13, "java order after the table doubles"
    mov w0, #11                         ; again: no change
    mov w1, #4
    bl Lput
    cmp w0, #0
    cset w0, eq
    CHECK "a double is refused", xzr
    ADR x0, Lset
    bl _xset_free
    ADR x0, Lset
    bl _xset_init
    mov w0, #0
    mov w1, #17
    bl Lput
    mov w0, #1
    mov w1, #2
    bl Lput
    mov w0, #2
    mov w1, #33
    bl Lput
    mov w19, #3
3:  mov w0, w19
    sub w1, w19, #3
    lsl w1, w1, #6
    bl Lput
    add w19, w19, #1
    cmp w19, #11
    b.lo 3b
    SAME Lcol10, "java crowded bin, 10"
    mov w0, #11
    mov w1, #512
    bl Lput
    SAME Lcol11, "java crowded bin, 11"
    mov w0, #12
    mov w1, #576
    bl Lput
    SAME Lcol12, "java crowded bin, 12"
    mov w0, #13
    mov w1, #640
    bl Lput
    SAME Lcol13, "java crowded bin becomes a tree"
    mov w0, #14
    mov w1, #320
    bl Lput
    SAME Lcol14, "java tree bin takes an equal hash"
    ADR x0, Lset
    bl _xset_free
    ; Vec3i.hashCode of (1, 2, 3) and (-5, 64, -7)
    ADR x0, Lset
    bl _xset_init
    ADR x0, Lset
    mov w1, #1
    mov w2, #2
    mov w3, #3
    CKCALL _xset_put
    ADR x0, Lset
    mov w1, #-5
    mov w2, #64
    mov w3, #-7
    CKCALL _xset_put
    ADR x9, Lset
    ldr x9, [x9]
    ldr w10, [x9, #12]
    mov w11, #((2+93)*31+1)
    cmp w10, w11
    cset w0, eq
    ldr w10, [x9, #(64+12)]
    MOV32 w11, ((64-217)*31-5)
    eor w11, w11, w11, lsr #16
    cmp w10, w11
    cset w1, eq
    and w0, w0, w1
    CHECK "position hash", xzr
    ADR x0, Lset
    bl _xset_free
    LEAVE

; EMIT callback: hash the cells it is told about, and check that the block is still there
Lon_emit:
    ENTER
    mov x19, x0
    mov w20, w4
    str s0, [x19, #12]
    ldr x9, [x19]
    ADR x10, Lfnv1
    ldr x10, [x10]
.irp r, w1, w2, w3
    mov w11, \r
    eor x9, x9, x11
    mul x9, x9, x10
.endr
    str x9, [x19]
    ADR x0, _stub_level
    bl _lvl_get
    cmp w0, w20
    ldr w9, [x19, #8]
    cinc w9, w9, eq
    str w9, [x19, #8]
    LEAVE

Lemit_reset:
    ADR x9, Lfnv0
    ldr x9, [x9]
    ADR x10, Lemits
    stp x9, xzr, [x10]
    ret

; empty level, level random seeded with 42, no entities, callbacks: EMIT only
Lfresh:
    stp x29, x30, [sp, #-16]!
    bl _stub_reset
    bl _stub_ents_reset
    ADR x0, _stub_level+LVL_RNG
    mov x1, #42
    bl _lr_seed
    ADR x0, Lxc
    mov w1, #0
    mov x2, #96
    bl _memset
    ADR x0, Lxc
    ADR x9, Lemits
    adr x10, Lon_emit
    stp x9, x10, [x0]
    bl Lemit_reset
    ldp x29, x30, [sp], #16
    ret

.macro FILL at, x0, y0, z0, x1, y1, z1
    GETS 0, \at
    mov w1, #(\x0)
    mov w2, #(\y0)
    mov w3, #(\z0)
    mov w4, #(\x1)
    mov w5, #(\y1)
    mov w6, #(\z1)
    bl _stub_fill
.endm
.macro BLOCK_AT x, y, z
    ADR x0, _stub_level
    mov w1, #(\x)
    mov w2, #(\y)
    mov w3, #(\z)
    bl _lvl_get
.endm

Ltest_blasts:
    ENTER 32
    ADR x19, Lblasts
    mov w20, #0
1:  bl Lfresh
    ldr w9, [x19, #28]
    cbz w9, 3f
    cmp w9, #2
    b.eq 2f
    FILL S_STONE, -32, -64, -32, 31, 9, 31
    b 3f
2:  FILL S_DIRT, -32, -64, -32, 31, 11, 31
    FILL S_OBS, 3, -64, -32, 3, 11, 31
3:  ADR x0, _stub_level
    mov w1, #1
    mov x2, #0
    mov x3, sp
    mov x4, x19
    ldr s0, [x19, #24]
    CKCALL _xpl_cells
    mov w21, w0
    ldr w9, [x19, #32]
    cmp w0, w9
    cset w0, eq
    CHECK "model: number of cells", x20
    ldr x0, [sp]
    mov w1, w21
    bl Lfnv
    ldr x9, [x19, #40]
    cmp x0, x9
    cset w0, eq
    CHECK "model: cells in HashSet order", x20
    ldr x0, [sp]
    bl _rt_free
    ldr x9, [x19, #56]
    cbz x9, 4f
    ; the whole blast from the same seed
    ADR x0, _stub_level+LVL_RNG
    mov x1, #42
    bl _lr_seed
    ADR x0, _stub_level
    mov w1, #2
    mov x2, #0
    ADR x3, Lxc
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    ldr s3, [x19, #24]
    CKCALL _explode
    ADR x9, Lemits
    ldr x10, [x9]
    ldr w11, [x9, #8]
    ldr s0, [x9, #12]
    ldr s1, [x19, #24]
    ldr w12, [x19, #36]
    cmp w11, w12
    cset w0, eq
    fcmp s0, s1
    cset w12, eq
    and w0, w0, w12
    ldr x12, [x19, #48]
    cmp x10, x12
    cset w12, eq
    and w0, w0, w12
    CHECK "model: drops in shuffled order", x20
    ADR x9, _stub_level+LVL_RNG
    ldr x9, [x9]
    ldr x10, [x19, #56]
    cmp x9, x10
    cset w0, eq
    CHECK "model: level random after the blast", x20
4:  add x19, x19, #BLAST_SIZE
    add w20, w20, #1
    cmp w20, #5
    b.lo 1b
    LEAVE

; count cells of the level whose state is not w0 inside the inclusive box w1..w6 -> w0
Lcount_other:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w6
    mov w28, #0
1:  mov w26, w20
2:  mov w27, w22
3:  ADR x0, _stub_level
    mov w1, w26
    mov w2, w21
    mov w3, w27
    bl _lvl_get
    cmp w0, w19
    cinc w28, w28, ne
    add w27, w27, #1
    cmp w27, w25
    b.le 3b
    add w26, w26, #1
    cmp w26, w23
    b.le 2b
    add w21, w21, #1
    cmp w21, w24
    b.le 1b
    mov w0, w28
    LEAVE

; Blasts of power 6 to 14 inside a hollow shell of obsidian or bedrock: shell and the stone behind it stay.
Ltest_shell:
    ENTER
    mov w19, #0
1:  bl Lfresh
    FILL S_STONE, -20, -20, -20, 20, 20, 20
    ADR x9, Lst
    tst w19, #1
    ldp w0, w10, [x9, #S_OBS]
    csel w0, w0, w10, eq
    mov w20, w0
    mov w1, #-3
    mov w2, #-3
    mov w3, #-3
    mov w4, #3
    mov w5, #3
    mov w6, #3
    bl _stub_fill
    FILL S_DIRT, -2, -2, -2, 2, 2, 2
    ADR x0, _stub_level
    mov w1, #1
    mov x2, #0
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #0.5
    fmov d2, #0.5
    lsl w9, w19, #1
    add w9, w9, #6                      ; weaker rays end before the corners of the dirt
    scvtf s3, w9
    CKCALL _explode
    mov w0, #0
    mov w1, #-2
    mov w2, #-2
    mov w3, #-2
    mov w4, #2
    mov w5, #2
    mov w6, #2
    bl Lcount_other
    cmp w0, #0
    cset w0, eq
    CHECK "the dirt inside is gone", x19
    mov w0, w20
    mov w1, #-3
    mov w2, #-3
    mov w3, #-3
    mov w4, #3
    mov w5, #3
    mov w6, #3
    bl Lcount_other
    cmp w0, #125
    cset w0, eq
    CHECK "obsidian and bedrock hold", x19
    GETS 0, S_STONE
    mov w1, #-20
    mov w2, #-20
    mov w3, #-20
    mov w4, #20
    mov w5, #20
    mov w6, #20
    bl Lcount_other
    cmp w0, #343
    cset w0, eq
    CHECK "nothing behind the shell is touched", x19
    add w19, w19, #1
    cmp w19, #5
    b.lo 1b
    ; water takes a power 4 blast whole
    bl Lfresh
    FILL S_STONE, -8, 0, -8, 8, 8, 8
    FILL S_WATER, -1, 3, -1, 1, 5, 1
    ADR x0, _stub_level
    mov w1, #1
    mov x2, #0
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #4.5
    fmov d2, #0.5
    fmov s3, #4.0
    CKCALL _explode
    cmp w0, #0
    cset w0, eq
    CHECK "a blast under water breaks nothing", xzr
    ; the level's edge: rays stop there
    bl Lfresh
    fmov d0, #0.5
    mov w9, #63
    scvtf d1, w9
    fmov d2, #0.5
    fmov s3, #4.0
    ADR x0, _stub_level
    mov w1, #1
    mov x2, #0
    ADR x3, Lxc
    CKCALL _explode
    cmp w0, #0
    cset w0, gt
    CHECK "a blast at the top of the level", xzr
    LEAVE

.macro NEAR s, bits
    MOV32 w9, \bits
    fmov w10, \s
    cmp w9, w10
    cset w0, eq
.endm

Ltest_entities:
    ENTER 64
    ; explosion.rs blast_reaches: diameter 8 around (0.5, 64, 0.5)
    bl Lfresh
    ADR x19, Lreach
    mov w20, #0
1:  ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    stp d0, d1, [sp]
    str d2, [sp, #16]
    stp d0, d1, [sp, #24]
    str d2, [sp, #40]
    ADR x0, _stub_level
    ADR x1, Lcentre
    mov x2, x19
    mov x3, sp
    ADR x4, Lim
    fmov s0, #4.0
    movi d1, #0
    CKCALL _xpl_impact
    cmp w20, #2
    cset w9, lo
    cmp w0, w9
    cset w0, eq
    CHECK "blast_reaches", x20
    add x19, x19, #24
    add w20, w20, #1
    cmp w20, #3
    b.lo 1b
    ; exposure through a wall one block high, 3 x 5 x 3 rays (model)
    FILL S_STONE, 2, 60, -8, 2, 60, 8
    ADR x19, Lwallc
    mov w20, #0
2:  ADR x0, _stub_level
    mov x1, x19
    ADR x2, Lbody
    CKCALL _xpl_seen
    ADR x9, Lseen_want
    ldr s1, [x9, w20, uxtw #2]
    mov w9, #45
    scvtf s2, w9
    fdiv s1, s1, s2
    fcmp s0, s1
    cset w0, eq
    CHECK "model: exposure over a wall", x20
    add x19, x19, #24
    add w20, w20, #1
    cmp w20, #3
    b.lo 2b

    ; a cow 4 blocks from a power 4 blast in the open: distance 0.5, damage (0.25 + 0.5) / 2 * 7 * 8 + 1 = 22
    bl Lfresh
    CSTR x0, "minecraft:cow"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, #4.5
    fmov d1, #10.0
    fmov d2, #0.5
    bl _ent_spawn
    mov x21, x0
    ADR x0, _stub_level
    mov w1, #0
    mov x2, #0
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #10.0
    fmov d2, #0.5
    fmov s3, #4.0
    CKCALL _explode
    ADR x9, _stub_last
    ldr x10, [x9]
    ldr s0, [x9, #20]
    fmov s1, #22.0
    fcmp s0, s1
    cset w0, eq
    cmp x10, x21
    cset w9, eq
    and w0, w0, w9
    CHECK "damage at half reach", xzr
    ; pushed away from the centre: half of a unit vector, up because eyes are higher than the blast
    ldp d0, d1, [x21, #EN_VEL]
    ldr d2, [x21, #EN_VEL+16]
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fmov d4, #0.25
    fsub d3, d3, d4
    fabs d3, d3
    ADR x9, Ltiny
    ldr d4, [x9]
    fcmp d3, d4
    cset w0, mi
    fcmp d0, #0.0
    cset w9, gt
    and w0, w0, w9
    fcmp d1, #0.0
    cset w9, gt
    and w0, w0, w9
    fcmp d2, #0.0
    cset w9, eq
    and w0, w0, w9
    CHECK "push has length (1 - distance) * exposure", xzr

    ; the source is spared, a wind charge pushes without hurting
    bl Lfresh
    CSTR x0, "minecraft:cow"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, #1.5
    fmov d1, #10.0
    fmov d2, #0.5
    bl _ent_spawn
    mov x21, x0
    ADR x0, _stub_level
    mov w1, #0
    mov x2, x21
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #10.0
    fmov d2, #0.5
    fmov s3, #4.0
    CKCALL _explode
    ADR x9, _stub_hurts
    ldr w9, [x9]
    cmp w9, #0
    cset w0, eq
    CHECK "source is spared", xzr
    ADR x0, _stub_level
    mov w1, #10
    mov x2, #0
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #10.0
    fmov d2, #0.5
    movi d3, #0
    CKCALL _explode_as
    ADR x9, _stub_hurts
    ldr w9, [x9]
    cmp w9, #0
    cset w0, eq
    ldr d0, [x21, #EN_VEL]
    fcmp d0, #0.0
    cset w9, gt
    and w0, w0, w9
    CHECK "wind charge pushes without hurting", xzr

    ; the player at the centre of a TNT blast: 57, then the push; Blast Protection takes its part
    bl Lfresh
    ADR x9, Lxp
    fmov d0, #0.5
    fmov d1, #10.0
    stp d0, d1, [x9]
    str d0, [x9, #16]
    ADR x10, Lbodysize
    ldr q0, [x10]
    str q0, [x9, #24]                   ; width, height, eye, flags 0
    ADR x10, Lvt
    str x10, [x9, #40]
    stp xzr, xzr, [x9, #48]
    str xzr, [x9, #64]
    fmov d0, #0.25
    str d0, [x9, #72]
    ADR x10, Lxc
    str x9, [x10, #32]
    ADR x0, _stub_level
    mov w1, #0
    mov x2, #0
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #10.0
    fmov d2, #0.5
    movi d3, #0
    CKCALL _explode_as
    ADR x9, _stub_vit
    ldr w10, [x9]
    ldr s0, [x9, #8]
    mov w11, #57
    scvtf s1, w11
    fcmp s0, s1
    cset w0, eq
    cmp w10, #1
    cset w10, eq
    and w0, w0, w10
    CHECK "player damage at the centre", xzr
    ADR x9, Lxp
    ldp d0, d1, [x9, #48]
    fmov d2, #0.75
    fcmp d1, d2
    cset w0, eq
    CHECK "player push after resistance", xzr
    LEAVE
.section __TEXT,__const
    .p2align 3
Ltiny:      .double 1.0e-12
Lbodysize:  .float 0.6, 1.8, 1.62, 0.0
Lseen_want: .float 18.0, 27.0, 30.0
.text

; Whose blast it is: _ent_new leaves EN_OWNER at -1, the stub and a save at 0, and both mean nobody. Then a living
; source did it itself (a creeper), anything else nobody (TNT)
.section __TEXT,__const
    .p2align 2
Lnobody:    .long 0, -1
.text
.p2align 2
Ltest_causer:
    ENTER 64
    mov w19, #0                         ; 0, 1: a cow, 2, 3: TNT
1:  bl Lfresh
    ADR x9, Lxp
    fmov d0, #0.5
    fmov d1, #10.0
    stp d0, d1, [x9]
    str d0, [x9, #16]
    ADR x10, Lbodysize
    ldr q0, [x10]
    str q0, [x9, #24]
    ADR x10, Lvt
    str x10, [x9, #40]
    ADR x10, Lxc
    str x9, [x10, #32]
    CSTR x0, "minecraft:cow"
    CSTR x1, "minecraft:tnt"
    cmp w19, #2
    csel x0, x0, x1, lo
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, #0.5
    fmov d1, #10.0
    fmov d2, #0.5
    bl _ent_spawn
    mov x20, x0
    and w9, w19, #1
    ADR x10, Lnobody
    ldr w9, [x10, w9, uxtw #2]
    str w9, [x20, #EN_OWNER]
    fmov s0, #10.0
    cmp w19, #2
    movi d1, #0
    fcsel s0, s0, s1, lo
    str s0, [x20, #EN_MAXHP]
    cmp w19, #2
    csel x21, x20, xzr, lo              ; who did it
    mov x0, x20
    CKCALL _xpl_causer
    cmp x0, x21
    cset w0, eq
    CHECK "causer of a source without an owner", x19
    ADR x0, _stub_level
    mov w1, #0
    mov x2, x20
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #10.0
    fmov d2, #0.5
    movi d3, #0
    CKCALL _explode_as
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_explosion"
    CSTR x2, "minecraft:explosion"
    cmp x21, #0
    csel x1, x1, x2, ne
    bl _reg_find
    ADR x9, _stub_vit
    ldr w10, [x9, #4]
    ldr x11, [x9, #16]
    cmp w0, w10
    ccmp x11, x21, #0, eq
    cset w0, eq
    CHECK "the player's hit names who did it", x19
    add w19, w19, #1
    cmp w19, #4
    b.lo 1b
    LEAVE

Ltest_tnt:
    ENTER
    ; a row of TNT goes off as primed TNT with fuses of 10 to 29 ticks and no drops
    bl Lfresh
    FILL S_TNT, -1, 10, -1, 1, 10, 1
    ADR x0, _stub_level
    mov w1, #2
    mov x2, #0
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #11.5
    fmov d2, #0.5
    fmov s3, #4.0
    CKCALL _explode
    ADR x9, _stub_count
    ldr w9, [x9]
    ADR x10, Lemits
    ldr w10, [x10, #8]
    cmp w9, #9
    ccmp w10, #0, #0, eq
    cset w0, eq
    CHECK "nine primed, none dropped", xzr
    ADR x19, _stub_pool
    mov w20, #0
1:  ldr w9, [x19, #EN_DATA0]
    sub w9, w9, #10
    cmp w9, #20
    cset w0, lo
    ldr d0, [x19, #EN_VEL+8]
    ADR x9, Lpoint2
    ldr s1, [x9]
    fcvt d1, s1
    fcmp d0, d1
    cset w9, eq
    and w0, w0, w9
    CHECK "chain fuse and hop", x20
    add x19, x19, #EN_SIZE
    add w20, w20, #1
    cmp w20, #9
    b.lo 1b
    ; tnt_explodes off: the blocks just go
    bl Lfresh
    FILL S_TNT, -1, 10, -1, 1, 10, 1
    ADR x19, _xpl_rules
    ldr w20, [x19]
    and w9, w20, #15
    str w9, [x19]
    ADR x0, _stub_level
    mov w1, #2
    mov x2, #0
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #11.5
    fmov d2, #0.5
    fmov s3, #4.0
    CKCALL _explode
    str w20, [x19]
    ADR x9, _stub_count
    ldr w19, [x9]
    BLOCK_AT 0, 10, 0
    orr w0, w0, w19
    cmp w0, #0
    cset w0, eq
    CHECK "tnt_explodes off", xzr

    ; lit TNT: lands, blows up on tick 80, digs a hole
    bl Lfresh
    FILL S_DIRT, -10, 0, -10, 10, 9, 10
    FILL S_TNT, 0, 12, 0, 0, 12, 0
    ADR x9, Lxc
    ADR x10, _xpl_cb
    str x9, [x10]
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #12
    mov w3, #0
    mov w4, #0
    CKCALL _tnt_light
    mov x19, x0
    BLOCK_AT 0, 12, 0
    cmp w0, #0
    ccmp x19, #0, #4, eq
    cset w0, ne
    CHECK "lit TNT replaces the block", xzr
    mov w20, #0
2:  ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #15, 3f
    mov x0, x19
    CKCALL _tnt_tick
    add w20, w20, #1
    cmp w20, #200
    b.lo 2b
3:  cmp w20, #80
    cset w0, eq
    CHECK "80 ticks of fuse", x20
    ldr d0, [x19, #EN_POS+8]
    fmov d1, #10.0
    fcmp d0, d1
    cset w0, eq
    CHECK "lies on the ground", xzr
    BLOCK_AT 0, 9, 0
    ADR x9, Lemits
    ldr w9, [x9, #8]
    cmp w0, #0
    ccmp w9, #20, #8, eq
    cset w0, gt
    CHECK "crater", x9
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    cmp w9, #2
    cset w0, eq
    CHECK "hiss and bang", x9
    ADR x10, _xpl_cb
    str xzr, [x10]
    LEAVE
.section __TEXT,__const
    .p2align 2
Lpoint2: .float 0.2
.text

Ltest_fire:
    ENTER
    ; bed: fire only in air above something solid, soul fire on soul sand
    bl Lfresh
    FILL S_OBS, -10, 5, -10, 10, 9, 10
    FILL S_SOUL, -10, 9, -10, -1, 9, 10
    FILL S_OBS, -10, 8, -10, 10, 8, 10
    ADR x0, _stub_level
    mov w1, #3
    mov x2, #0
    ADR x3, Lxc
    fmov d0, #1.5
    fmov d1, #10.5
    fmov d2, #0.5
    movi d3, #0
    CKCALL _explode_as
    mov w19, #0                         ; fires
    mov w20, #0                         ; wrong ones
    mov w21, #-12
1:  mov w22, #-12
2:  mov w23, #8
3:  ADR x0, _stub_level
    mov w1, w21
    mov w2, w23
    mov w3, w22
    bl _lvl_get
    mov w24, w0
    GETS 9, S_FIRE
    GETS 10, S_SFIRE
    cmp w0, w9
    ccmp w0, w10, #4, ne
    b.ne 5f
    add w19, w19, #1
    ADR x0, _stub_level
    mov w1, w21
    sub w2, w23, #1
    mov w3, w22
    bl _lvl_get
    GETS 9, S_SOUL
    GETS 10, S_OBS
    GETS 11, S_FIRE
    cmp w24, w11
    csel w9, w10, w9, eq
    cmp w0, w9
    cinc w20, w20, ne
5:  add w23, w23, #1
    cmp w23, #20
    b.lo 3b
    add w22, w22, #1
    cmp w22, #12
    b.le 2b
    add w21, w21, #1
    cmp w21, #12
    b.le 1b
    cmp w19, #5
    ccmp w20, #0, #0, gt
    cset w0, eq
    CHECK "fire stands on solid blocks only", x19
    ; mob griefing off: a creeper leaves blocks alone, TNT does not
    bl Lfresh
    FILL S_DIRT, -10, 0, -10, 10, 9, 10
    ADR x19, _xpl_rules
    ldr w20, [x19]
    and w9, w20, #~1
    str w9, [x19]
    mov w21, #1
6:  ADR x0, _stub_level
    mov w1, w21
    mov x2, #0
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #10.5
    fmov d2, #0.5
    movi d3, #0
    CKCALL _explode_as
    BLOCK_AT 0, 9, 0
    cmp w0, #0
    cset w0, eq
    cmp w21, #0
    cset w9, eq
    cmp w0, w9
    cset w0, eq
    CHECK "mob griefing off", x21
    subs w21, w21, #1
    b.eq 6b
    str w20, [x19]
    ; rail_proof and portal_proof
    bl Lfresh
    FILL S_STONE, -4, 8, -4, 4, 9, 4
    FILL S_RAIL, 0, 10, 0, 0, 10, 0
    FILL S_PORTAL, 1, 10, 0, 1, 11, 0
    ADR x0, _stub_level
    mov w1, #(1|16|32)
    mov x2, #0
    ADR x3, Lxc
    fmov d0, #0.5
    fmov d1, #10.5
    fmov d2, #0.5
    fmov s3, #4.0
    CKCALL _explode
    BLOCK_AT 0, 10, 0
    mov w19, w0
    BLOCK_AT 0, 9, 0
    mov w20, w0
    BLOCK_AT 1, 10, 0
    mov w21, w0
    BLOCK_AT -1, 9, 0
    GETS 9, S_RAIL
    GETS 10, S_STONE
    GETS 11, S_PORTAL
    cmp w19, w9
    ccmp w20, w10, #0, eq
    ccmp w21, w11, #0, eq
    ccmp w0, #0, #0, eq
    cset w0, eq
    CHECK "rails, their bed and portals stay", xzr
    LEAVE

; ---- what sculk is told (sculk.s has the real _ge_post): once a blast, by the exploding entity; only a projectile names
; its owner. From BlastEventSource, g/blocks/sculk.rs
.zerofill __DATA,__bss,Lheard,48,3       ; how many, w event, x source, x owner, w state, f64 y
FN _ge_post
    ADR x9, Lheard
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    stp x2, x3, [x9, #8]
    str w4, [x9, #24]
    str d1, [x9, #32]
    ret
; one blast of the kind at 0.5, 10.5, 0.5
.macro HEARD name, kind, src, own
    ADR x9, Lheard
    str wzr, [x9]
    ADR x0, _stub_level
    mov w1, #\kind
    mov x2, \src
    mov x3, #0
    fmov d0, #0.5
    fmov d1, #10.5
    fmov d2, #0.5
    movi d3, #0
    CKCALL _explode_as
    ADR x9, Lheard
    ldp w10, w11, [x9]
    ldp x12, x13, [x9, #8]
    ldr w14, [x9, #24]
    ldr d3, [x9, #32]
    fmov d4, #10.5
    mov w15, #GE_explode
    cmp w10, #1
    ccmp w11, w15, #0, eq
    ccmp x12, \src, #0, eq
    ccmp x13, \own, #0, eq
    ccmn w14, #1, #0, eq
    cset w0, eq
    fcmp d3, d4
    cset w9, eq
    and w0, w0, w9
    CHECK "\name", x10
.endm
.macro BODY r, name
    CSTR x0, "minecraft:\name"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, #0.5
    fmov d1, #10.5
    fmov d2, #0.5
    bl _ent_spawn
    mov \r, x0
.endm
Ltest_heard:
    ENTER
    bl Lfresh
    HEARD "a bed's blast is nobody's", 3, xzr, xzr
    BODY x24, ghast
    ldr w23, [x24, #EN_ID]
    BODY x25, creeper
    HEARD "a creeper's is its own", 1, x25, xzr
    BODY x26, tnt
    str w23, [x26, #EN_OWNER]
    HEARD "TNT does not name who lit it", 0, x26, xzr
    BODY x26, fireball
    str w23, [x26, #EN_OWNER]
    HEARD "a fireball names who shot it", 9, x26, x24
    LEAVE

FN _main
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _jm_init
    ADR x0, Lpackpath
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP t_explode: build/pack/26.4.1.pack is missing\n"
    bl _rt_log
    mov w0, #0
    ldp x29, x30, [sp], #16
    ret
1:  ADR x19, Lst
    STATE "minecraft:stone", S_STONE
    STATE "minecraft:dirt", S_DIRT
    STATE "minecraft:obsidian", S_OBS
    STATE "minecraft:bedrock", S_BED
    STATE "minecraft:tnt", S_TNT
    STATE "minecraft:fire", S_FIRE
    STATE "minecraft:water", S_WATER
    STATE "minecraft:soul_sand", S_SOUL
    STATE "minecraft:soul_fire", S_SFIRE
    STATE "minecraft:rail", S_RAIL
    STATE "minecraft:nether_portal[axis=x]", S_PORTAL
    bl _xpl_init
    bl Ltest_order
    bl Ltest_blasts
    bl Ltest_shell
    bl Ltest_entities
    bl Ltest_causer
    bl Ltest_tnt
    bl Ltest_fire
    bl Ltest_heard
    CSTR x0, "explode"
    bl _t_done
    ldp x29, x30, [sp], #16
    ret
