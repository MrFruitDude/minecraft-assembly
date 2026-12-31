; explode.s and projectile.s against Horizon's numbers (docs/oracle/projectile.md, docs/FIXTURES2.md):
;   TN=projectile_oracle tools/t.sh projectile explode pack rng jmath ray player ../test/stub_piston blocks ../test/stub_world
; Files in build/fixtures2: expl_blocks, expl_seen, proj_arrow, proj_math, proj_shoot, proj_thrown (.bin).
; A missing file prints SKIP. Everything is compared bit for bit. A line is printed per scenario, with the first
; difference; nothing here is adjusted to make the two agree.
; Not compared: the asin and cos tables of proj_math (private to the module; only atan2 itself), and fireballs,
; skulls and wind charges once they leave the test level (x or z outside -32..31, "not loaded" there).
.include "test.inc"
.include "parity.inc"
.include "test/stub_proj.s"

.set PJ_FLAGS, EN_EXTRA+0
.set PJ_SHAKE, EN_EXTRA+4
.set XC_EMIT, 8
.set IM_POW, 24
.set IM_AMOUNT, 32
.set IM_EXPOSURE, 36

.zerofill __DATA,__bss,Lst,64,3
.zerofill __DATA,__bss,Lxc,96,3
.zerofill __DATA,__bss,Lph,96,3
.zerofill __DATA,__bss,Lim,48,3
.zerofill __DATA,__bss,Lbox,48,3
.zerofill __DATA,__bss,Lps,64,3
.zerofill __DATA,__bss,Lsk,32,3
.zerofill __DATA,__bss,Lgot,96,3
.zerofill __DATA,__bss,Lemit,32,3       ; next record, end of the cells, u32 wrong, u32 calls
.set S_STONE, 0
.set S_DIRT, 4
.set S_SLAB, 8
.set S_FENCE, 12
.set S_OBS, 16
.set S_WATER, 20
.set S_FIRE, 24

.section __TEXT,__const
.p2align 3
Lpackpath:  .asciz "build/pack/26.4.1.pack"
.p2align 3
Lruns:      ; centre, power, flags
    .double 0.5, 4.0612, 0.5  %% .float 4.0 %% .long 1
    .double 0.5, 5.5, 0.5     %% .float 3.0 %% .long 1
    .double -4.3, 6.1, 0.2    %% .float 6.0 %% .long 1
    .double 18.9, 9.5, 0.5    %% .float 1.0 %% .long 9
    .double -9.5, 4.5, 0.5    %% .float 5.0 %% .long 9
    .double 0.5, 4.5, 0.5     %% .float 7.0 %% .long 1
Lseenc:     .double 0.5, 5.0, 0.5
Larrows:    ; start, velocity
    .double 0.5, 30.0, 0.5,   1.5, 1.0, 0.3
    .double 0.5, 10.0, 0.5,   3.0, 0.1, 0.0
    .double 0.5, 8.0, 0.5,    0.8, 0.2, 0.0
    .double 10.5, 5.2, 0.5,   1.0, 0.0, 0.0
    .double -8.5, 6.0, 0.5,   -0.6, -0.4, 0.0
    .double 0.5, 6.0, 0.5,    -2.0, 0.0, 0.0
    .double 0.5, 10.0, 0.5,   3.0, 0.1, 0.0
    .double 0.5, 30.0, 0.5,   1.5, 1.0, 0.3
Lthrown:    .double 0.5, 30.0, 0.5,   0.7, 0.4, -0.2
Lpool:      .double -8.5, 6.0, 0.5,   -0.6, -0.4, 0.0
Lshooter:   .double 0.1, -0.2, 0.05
.section __TEXT,__cstring,cstring_literals
Ln0: .asciz "minecraft:snowball"
Ln1: .asciz "minecraft:experience_bottle"
Ln2: .asciz "minecraft:splash_potion"
Ln3: .asciz "minecraft:llama_spit"
Ln4: .asciz "minecraft:small_fireball"
Ln5: .asciz "minecraft:fireball"
Ln6: .asciz "minecraft:wither_skull"
Ln8: .asciz "minecraft:wind_charge"
Ln9: .asciz "minecraft:dragon_fireball"
Ln10: .asciz "minecraft:firework_rocket"
.section __DATA,__const
.p2align 3
Lnames: .quad Ln0, Ln1, Ln2, Ln3, Ln4, Ln5, Ln6, Ln6, Ln8, Ln9, Ln10, Ln0
.text

.macro STATE name, at
    CSTR x0, "\name"
    bl _st_find
    ADR x9, Lst
    str w0, [x9, #\at]
.endm
.macro FILL at, x0, x1, y0, y1, z0, z1
    ADR x9, Lst
    ldr w0, [x9, #\at]
    mov w1, #(\x0)
    mov w2, #(\y0)
    mov w3, #(\z0)
    mov w4, #(\x1)
    mov w5, #(\y1)
    mov w6, #(\z1)
    bl _stub_fill
.endm

; x0 file name, x1 record size -> x0 bytes or 0 after a SKIP line, x1 records
Lload:
    ENTER 544
    mov x19, x0
    mov x21, x1
    str x0, [sp]
    add x0, sp, #32
    mov x1, #512
    CSTR x2, "build/fixtures2/%s"
    bl _snprintf
    str xzr, [sp, #16]
    add x0, sp, #32
    add x1, sp, #16
    bl _rt_read_file
    mov x20, x0
    ldr x9, [sp, #16]
    udiv x22, x9, x21
    cbnz x20, 1f
    str x19, [sp]
    CSTR x0, "SKIP %s: not in build/fixtures2\n"
    bl _printf
1:  mov x0, x20
    mov x1, x22
    LEAVE

; the terrain of the request, no entities, no hooks, level random = seed x0
Lterrain:
    ENTER
    mov x19, x0
    bl _stub_reset
    bl _stub_ents_reset
    FILL S_STONE, -24, 24, 0, 0, -24, 24
    FILL S_DIRT, -24, 24, 1, 3, -24, 24
    FILL S_STONE, 20, 20, 4, 20, -24, 24
    FILL S_SLAB, 8, 9, 4, 4, -24, 24
    FILL S_FENCE, 14, 14, 4, 4, 0, 0
    FILL S_OBS, -6, -6, 4, 8, -3, 3
    FILL S_WATER, -16, -10, 1, 3, -4, 4
    ADR x9, _xpl_cb
    str xzr, [x9]
    ADR x9, _proj_hooks
    ADR x10, Lph
    str x10, [x9]
    ADR x0, _stub_level+LVL_RNG
    mov x1, x19
    bl _lr_seed
    LEAVE

; ---------------------------------------------------------------- explosions
; EMIT: the next cell of the list that is not air must be this one
Lon_emit:
    ENTER 16
    mov x19, x0
    stp w1, w2, [sp]
    str w3, [sp, #8]
    ldr w9, [x19, #20]
    add w9, w9, #1
    str w9, [x19, #20]
1:  ldp x20, x9, [x19]
    cmp x20, x9
    b.hs 2f
    add x9, x20, #24
    str x9, [x19]
    ldp w1, w2, [x20, #8]
    ldr w3, [x20, #16]
    ADR x0, _stub_level
    bl _lvl_get
    cbz w0, 1b
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    ldp w1, w2, [x20, #8]
    ldr w3, [x20, #16]
    cmp w9, w1
    ccmp w10, w2, #0, eq
    ccmp w11, w3, #0, eq
    b.eq 3f
2:  ldr w9, [x19, #16]
    add w9, w9, #1
    str w9, [x19, #16]
3:  LEAVE

; x19 first record of the run, x20 end of file -> x21 end of the cells (kind 0), x22 the kind 2 record
Lspan:
    mov x21, x19
1:  cmp x21, x20
    b.hs 3f
    ldr w9, [x21, #20]
    cbnz w9, 2f
    add x21, x21, #24
    b 1b
2:  mov x22, x21
4:  cmp x22, x20
    b.hs 3f
    ldr w9, [x22, #20]
    cmp w9, #2
    b.eq 5f
    add x22, x22, #24
    b 4b
3:  mov x22, x20
5:  ret

Lt_blasts:
    ENTER 96
.set L_CELLBAD, 48
.set L_ENDBAD, 56
.set L_LIST, 64
    CSTR x0, "expl_blocks.bin"
    mov x1, #24
    bl Lload
    cbz x0, 9f
    mov x19, x0
    mov w9, #24
    umaddl x20, w1, w9, x0
Lrun:
    add x9, x19, #24
    cmp x9, x20
    b.hi 9f
    bl Lspan
    cmp x22, x20
    cset w0, lo
    CHECK "expl_blocks: a run without its last record", x19
    cmp x22, x20
    b.hs 9f
    ldp w23, w24, [x19]                 ; scenario, seed (a run always has cells)
    cmp w23, #6
    b.hs 9f
    ADR x25, Lruns
    add x25, x25, x23, lsl #5
    ; the list of cells, shuffled here with the module's own random
    mov x0, x24
    bl Lterrain
    ADR x0, Lxc
    mov w1, #0
    mov x2, #96
    bl _memset
    ADR x0, _stub_level
    ldr w1, [x25, #28]
    ADR x2, Lxc
    add x3, sp, #L_LIST
    mov x4, x25
    ldr s0, [x25, #24]
    CKCALL _xpl_cells
    mov w26, w0
    ldr w9, [x22, #16]
    str x9, [sp, #L_CELLBAD+32]
    cmp w0, w9
    cset w0, eq
    add w27, w24, w23, lsl #4           ; index of a failure: scenario * 16 + seed
    CHECK "explosion: number of cells", x27
    ldr x28, [sp, #L_LIST]
    mov w8, w26
    str w8, [sp, #L_ENDBAD]
1:  ldr w1, [sp, #L_ENDBAD]
    cmp w1, #2
    b.lt 2f
    ADR x0, _stub_level+LVL_RNG
    bl _lr_bound
    ldr w1, [sp, #L_ENDBAD]
    sub w1, w1, #1
    str w1, [sp, #L_ENDBAD]
    add x9, x28, w1, uxtw #4
    add x10, x28, w0, uxtw #4
    ldr q0, [x9]
    ldr q1, [x10]
    str q1, [x9]
    str q0, [x10]
    b 1b
2:  mov w11, #0                         ; cells at the wrong place in the list
    mov x9, x19
    mov x10, x28
    mov w12, w26
3:  cbz w12, 5f
    cmp x9, x21
    b.hs 5f
    ldp w13, w14, [x9, #8]
    ldr w15, [x9, #16]
    ldp w1, w2, [x10]
    ldr w3, [x10, #8]
    cmp w1, w13
    ccmp w2, w14, #0, eq
    ccmp w3, w15, #0, eq
    cinc w11, w11, ne
    add x9, x9, #24
    add x10, x10, #16
    sub w12, w12, #1
    b 3b
5:  str x11, [sp, #L_CELLBAD]
    mov x0, x28
    bl _rt_free
    ldr x9, [sp, #L_CELLBAD]
    cmp x9, #0
    cset w0, eq
    CHECK "explosion: order of the cells", x27
    ; the whole blast
    mov x0, x24
    bl Lterrain
    ADR x9, Lemit
    stp x19, x21, [x9]
    str xzr, [x9, #16]
    ADR x10, Lxc
    adr x11, Lon_emit
    stp x9, x11, [x10]
    ADR x0, _stub_level
    ldr w1, [x25, #28]
    mov x2, #0
    ADR x3, Lxc
    ldp d0, d1, [x25]
    ldr d2, [x25, #16]
    ldr s3, [x25, #24]
    CKCALL _explode
    ADR x9, Lemit
    ldr w9, [x9, #16]
    cmp w9, #0
    cset w0, eq
    CHECK "explosion: order of the broken blocks", x27
    ; afterwards: fire where Horizon lit it, air in every other cell
    str xzr, [sp, #L_ENDBAD]
    mov x28, x19
6:  cmp x28, x21
    b.hs 7f
    ldp w1, w2, [x28, #8]
    ldr w3, [x28, #16]
    mov w10, #0
    mov x9, x21
61: cmp x9, x22
    b.hs 62f
    ldp w11, w12, [x9, #8]
    ldr w13, [x9, #16]
    add x9, x9, #24
    cmp w11, w1
    ccmp w12, w2, #0, eq
    ccmp w13, w3, #0, eq
    b.ne 61b
    ADR x10, Lst
    ldr w10, [x10, #S_FIRE]
62: str w10, [sp, #L_LIST]
    ADR x0, _stub_level
    bl _lvl_get
    ldr w10, [sp, #L_LIST]
    cmp w0, w10
    ldr x9, [sp, #L_ENDBAD]
    cinc x9, x9, ne
    str x9, [sp, #L_ENDBAD]
    add x28, x28, #24
    b 6b
7:  ldr x9, [sp, #L_ENDBAD]
    cmp x9, #0
    cset w0, eq
    CHECK "explosion: air and fire afterwards", x27
    ADR x9, _stub_level+LVL_RNG
    ldr x9, [x9]
    ldr x10, [x22, #8]
    cmp x9, x10
    cset w28, eq
    mov w0, w28
    CHECK "explosion: level random afterwards", x27
    sub x9, x22, x21
    mov x10, #24
    udiv x9, x9, x10
    ldr x10, [sp, #L_CELLBAD]
    ADR x11, Lemit
    ldp w12, w13, [x11, #16]
    ldr x14, [sp, #L_ENDBAD]
    ldr x15, [sp, #L_CELLBAD+32]
    sub sp, sp, #80
    stp x23, x24, [sp]
    stp x26, x15, [sp, #16]
    stp x10, x13, [sp, #32]
    stp x12, x9, [sp, #48]
    stp x14, x28, [sp, #64]
    CSTR x0, "blast %ld seed %ld: %ld cells (%ld), %ld misplaced; %ld broken, %ld out of order; %ld fires, %ld cells wrong afterwards; random equal: %ld\n"
    bl _printf
    add sp, sp, #80
    add x19, x22, #24
    b Lrun
9:  LEAVE

Lt_seen:
    ENTER 48
    CSTR x0, "expl_seen.bin"
    mov x1, #72
    bl Lload
    cbz x0, 9f
    mov x19, x0
    mov w20, w1
    mov w21, w1
    mov x22, #0                         ; share, damage, push that differ
    mov x23, #0
    mov x24, #0
    mov x25, #0                         ; in reach
    mov x0, #1
    bl Lterrain
1:  cbz w20, 5f
    ldr s0, =0x3f19999a
    ldr s1, =0x3fe66666
    mov x1, x19
    ADR x2, Lbox
    CKCALL _xpl_box
    ADR x0, Lim
    movi v0.2d, #0
    stp q0, q0, [x0]
    str q0, [x0, #32]
    ADR x0, _stub_level
    ADR x1, Lseenc
    mov x2, x19
    ADR x3, Lbox
    ADR x4, Lim
    fmov s0, #4.0
    ldr s1, =0x3fcf5c29
    CKCALL _xpl_impact
    ADR x9, Lim
    add x25, x25, w0, uxtw
    ldr w10, [x9, #IM_EXPOSURE]
    ldr w11, [x9, #IM_AMOUNT]
    ldp w12, w13, [x19, #24]
    cmp w10, w12
    cinc x22, x22, ne
    cmp w11, w13
    cinc x23, x23, ne
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    ldp d4, d5, [x19, #32]
    ldr d6, [x19, #48]
    fcmp d0, d4
    fccmp d1, d5, #0, eq
    fccmp d2, d6, #0, eq
    cinc x24, x24, ne
    add x19, x19, #72
    sub w20, w20, #1
    b 1b
5:  stp x21, x25, [sp]
    stp x22, x23, [sp, #16]
    str x24, [sp, #32]
    CSTR x0, "exposure: %ld boxes, %ld in reach; %ld shares, %ld damages, %ld pushes differ\n"
    bl _printf
    cmp x22, #0
    cset w0, eq
    CHECK "exposure: share", x22
    cmp x23, #0
    cset w0, eq
    CHECK "exposure: damage", x23
    cmp x24, #0
    cset w0, eq
    CHECK "exposure: push", x24
9:  LEAVE

; ---------------------------------------------------------------- flights
; x0 = type name, x1 = {start, velocity} -> x0 = EN* with its own random seeded with 7
Lstart:
    ENTER
    mov x19, x1
    bl _ent_find
    mov w1, w0
    mov w2, #0
    ADR x0, _stub_level
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    CKCALL _proj_new
    mov x20, x0
    ldr q0, [x19, #24]
    str q0, [x20, #EN_VEL]
    ldr d0, [x19, #40]
    str d0, [x20, #EN_VEL+16]
    add x0, x20, #EN_RNG
    mov x1, #7
    bl _lr_seed
    mov x0, x20
    LEAVE

; Lflight(x0 EN*, x1 first want record, w2 ticks, x3 name, w4 1 = only inside the level, w5 tick at which the wall goes)
; ticks and compares; prints one line; -> w0 1 when all equal
Lflight:
    ENTER 96
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov w23, w4
    mov w24, w5
    mov w25, #1                         ; tick
    mov w26, #0                         ; differing records
    mov w27, #0                         ; tick of the first
    mov w28, #-1                        ; its byte offset
    str xzr, [x29, #-24]                ; records that differ before the random state
1:  cmp w25, w21
    b.gt 7f
    cbz w23, 2f
    cmp w25, #1
    b.eq 2f
    ldr d0, [x20, #(8-80)]              ; where Horizon's was before this tick
    ldr d1, [x20, #(24-80)]
    fcvtms w9, d0
    fcvtms w10, d1
    add w9, w9, #32
    add w10, w10, #32
    orr w9, w9, w10
    cmp w9, #64
    b.hs 7f
2:  cmp w25, w24
    b.ne 3f
    mov w0, #0
    mov w1, #20
    mov w2, #4
    mov w3, #-24
    mov w4, #20
    mov w5, #20
    mov w6, #24
    bl _stub_fill
3:  ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #15, 4f
    mov x0, x19
    CKCALL _proj_tick
4:  ADR x10, Lgot
    ldr w9, [x20]
    stp w9, w25, [x10]
    ldp q0, q1, [x19, #EN_POS]
    ldr q0, [x19, #EN_POS]
    str q0, [x10, #8]
    ldr d0, [x19, #EN_POS+16]
    str d0, [x10, #24]
    ldr q0, [x19, #EN_VEL]
    str q0, [x10, #32]
    ldr d0, [x19, #EN_VEL+16]
    str d0, [x10, #48]
    ldr d0, [x19, #EN_YAW]
    str d0, [x10, #56]
    ldr w9, [x19, #PJ_SHAKE]
    ldr w11, [x19, #PJ_FLAGS]
    and w11, w11, #1
    ldr w12, [x19, #EN_FLAGS]
    ubfx w13, w12, #4, #1
    orr w11, w11, w13, lsl #1
    ubfx w13, w12, #15, #1
    orr w11, w11, w13, lsl #2
    stp w9, w11, [x10, #64]
    ldr x9, [x19, #EN_RNG]
    str x9, [x10, #72]
    mov x11, #0
5:  ldr w12, [x10, x11]
    ldr w13, [x20, x11]
    cmp w12, w13
    b.ne 6f
    add x11, x11, #4
    cmp x11, #80
    b.lo 5b
    b 65f
6:  add w26, w26, #1
    cmp x11, #72
    ldr x12, [x29, #-24]
    cinc x12, x12, lo
    str x12, [x29, #-24]
    tbz w28, #31, 65f
    mov w27, w25
    mov w28, w11
    and x12, x11, #~7
    ldr x13, [x10, x12]
    ldr x14, [x20, x12]
    stp x13, x14, [x29, #-16]
65: add w25, w25, #1
    add x20, x20, #80
    b 1b
7:  sub w9, w25, #1
    stp x22, x9, [sp]
    ldr x9, [x29, #-24]
    stp x26, x9, [sp, #16]
    CSTR x0, "%s: %ld ticks compared, %ld differ, %ld of them in more than the random state\n"
    bl _printf
    cbz w26, 8f
    ldp x9, x10, [x29, #-16]
    stp x27, x28, [sp]
    stp x9, x10, [sp, #16]
    stp x9, x10, [sp, #32]
    CSTR x0, "   first at tick %ld, byte %ld of the record: got %.17g, want %.17g (bits %016lx, %016lx)\n"
    bl _printf
8:  cmp w26, #0
    cset w0, eq
    LEAVE

Lt_arrows:
    ENTER 64
    CSTR x0, "proj_arrow.bin"
    mov x1, #80
    bl Lload
    cbz x0, 9f
    mov x19, x0
    mov w9, #100
    udiv w20, w1, w9
    mov w21, #0
1:  cmp w21, w20
    b.hs 9f
    mov x0, #1
    bl Lterrain
    ADR x1, Larrows
    ldr w22, [x19]
    mov w9, #48
    umaddl x1, w22, w9, x1
    CSTR x0, "minecraft:arrow"
    CSTR x9, "minecraft:trident"
    cmp w22, #7
    csel x0, x9, x0, eq
    bl Lstart
    mov x23, x0
    str x22, [sp]
    add x0, sp, #16
    mov x1, #40
    CSTR x2, "arrow %ld"
    bl _snprintf
    mov x0, x23
    mov x1, x19
    mov w2, #100
    add x3, sp, #16
    mov w4, #0
    cmp w22, #6
    mov w5, #20
    csel w5, w5, wzr, eq
    bl Lflight
    CHECK "arrow flight", x22
    mov w9, #(100*80)
    add x19, x19, x9
    add w21, w21, #1
    b 1b
9:  LEAVE

Lt_thrown:
    ENTER 64
    CSTR x0, "proj_thrown.bin"
    mov x1, #80
    bl Lload
    cbz x0, 9f
    mov x19, x0
    mov w9, #100
    udiv w20, w1, w9
    mov w21, #0
1:  cmp w21, w20
    b.hs 9f
    mov x0, #1
    bl Lterrain
    ldr w22, [x19]
    ADR x1, Lthrown
    ADR x9, Lpool
    cmp w22, #11
    csel x1, x9, x1, eq
    ADR x9, Lnames
    ldr x24, [x9, x22, lsl #3]
    mov x0, x24
    bl Lstart
    mov x23, x0
    cmp w22, #7
    b.ne 2f
    mov w9, #128                        ; PJF_DANGEROUS
    str w9, [x23, #PJ_FLAGS]
2:  cmp w22, #2
    b.ne 3f
    CSTR x0, "minecraft:splash_potion"
    bl _item_find
    ADR x1, Lsk
    mov w9, #1
    stp w0, w9, [x1]
    mov x0, x23
    mov w2, #0
    bl _proj_set_item
3:  stp x22, x24, [sp]
    add x0, sp, #16
    mov x1, #48
    CSTR x2, "thrown %ld %s"
    bl _snprintf
    mov x0, x23
    mov x1, x19
    mov w2, #100
    add x3, sp, #16
    sub w9, w22, #4                     ; 4 to 9 are the ones that need a loaded chunk
    cmp w9, #6
    cset w4, lo
    mov w5, #0
    bl Lflight
    CHECK "thrown flight", x22
    mov w9, #(100*80)
    add x19, x19, x9
    add w21, w21, #1
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- numbers
Lt_math:
    ENTER 32
    CSTR x0, "proj_math.bin"
    mov x1, #24
    bl Lload
    cbz x0, 9f
    mov w9, #(257*24)
    add x19, x0, x9
    subs w20, w1, #257
    b.ls 9f
    mov w21, w20
    mov w22, #0
    mov x23, #0                         ; largest difference in units of the last place
    mov w24, #0                         ; differences that survive rounding to f32
1:  ldp d0, d1, [x19]
    CKCALL _proj_atan2
    fmov x9, d0
    ldr x10, [x19, #16]
    cmp x9, x10
    cinc w22, w22, ne
    subs x11, x9, x10
    cneg x11, x11, mi
    cmp x11, x23
    csel x23, x11, x23, hi
    fcvt s0, d0
    ldr d1, [x19, #16]
    fcvt s1, d1
    fcmp s0, s1
    cinc w24, w24, ne
    add x19, x19, #24
    subs w20, w20, #1
    b.ne 1b
    stp x21, x22, [sp]
    stp x23, x24, [sp, #16]
    CSTR x0, "atan2: %ld pairs, %ld differ, by at most %ld units of the last place; %ld still differ as f32\n"
    bl _printf
    cmp w22, #0
    cset w0, eq
    CHECK "atan2", x22
9:  LEAVE

Lt_shoot:
    ENTER 32
    CSTR x0, "proj_shoot.bin"
    mov x1, #48
    bl Lload
    cbz x0, 9f
    mov x19, x0
    mov w20, w1
    mov w21, w1
    mov w22, #0
    mov w23, #-1                        ; first seed that differs
    mov x0, #1
    bl Lterrain
    CSTR x0, "minecraft:arrow"
    ADR x1, Lthrown
    bl Lstart
    mov x24, x0
1:  cbz w20, 5f
    ldr w25, [x19]
    add x0, x24, #EN_RNG
    mov x1, x25
    bl _lr_seed
    ADR x1, Lps
    ADR x9, Lshooter
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    stp d0, d1, [x1, #24]
    str d2, [x1, #40]
    mov w9, #7
    mul w9, w25, w9
    mov w10, #181
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    sub w9, w9, #90
    scvtf s0, w9
    mov w9, #37
    mul w9, w25, w9
    mov w10, #360
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    sub w9, w9, #180
    scvtf s1, w9
    stp s0, s1, [x1, #48]
    tst w25, #3
    cset w9, eq
    stp wzr, w9, [x1, #56]
    movi d0, #0
    fmov s1, #3.0
    fmov s2, #1.5
    tst w25, #1
    fcsel s1, s1, s2, eq
    fmov s2, #1.0
    mov x0, x24
    CKCALL _proj_shoot_from
    ldp x9, x10, [x24, #EN_VEL]
    ldp x11, x12, [x19, #8]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ldr x9, [x24, #EN_VEL+16]
    ldr x10, [x24, #EN_YAW]
    ldp x11, x12, [x19, #24]
    ccmp x9, x11, #0, eq
    ccmp x10, x12, #0, eq
    ldr x9, [x24, #EN_RNG]
    ldr x11, [x19, #40]
    ccmp x9, x11, #0, eq
    b.eq 2f
    add w22, w22, #1
    cmn w23, #1
    csel w23, w25, w23, eq
2:  add x19, x19, #48
    sub w20, w20, #1
    b 1b
5:  sxtw x23, w23
    stp x21, x22, [sp]
    str x23, [sp, #16]
    CSTR x0, "shots: %ld seeds, %ld differ (first: %ld)\n"
    bl _printf
    cmp w22, #0
    cset w0, eq
    CHECK "shot from a rotation", x23
9:  LEAVE

.globl _main
.p2align 2
_main:
    ENTER 16
    ADR x0, Lpackpath
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP projectile_oracle: no build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
1:  STATE "minecraft:stone", S_STONE
    STATE "minecraft:dirt", S_DIRT
    STATE "minecraft:stone_slab[type=bottom,waterlogged=false]", S_SLAB
    STATE "minecraft:oak_fence", S_FENCE
    STATE "minecraft:obsidian", S_OBS
    STATE "minecraft:water", S_WATER
    STATE "minecraft:fire", S_FIRE
    ADR x9, Lst
    mov w10, #7
2:  ldr w11, [x9], #4
    str w11, [sp]
    cmp w11, #0
    cset w0, gt
    CHECK "a terrain state is missing", x10
    subs w10, w10, #1
    b.ne 2b
    bl _jm_init
    CKCALL _proj_init
    bl Lt_blasts
    bl Lt_seen
    bl Lt_arrows
    bl Lt_math
    bl Lt_shoot
    bl Lt_thrown
    CSTR x0, "projectile_oracle"
    bl _t_done
    LEAVE
