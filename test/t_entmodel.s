; entmodel.s against test/entm_ref.py (Horizon's formulas, computed apart from the assembly), plus limits.
;   python3 -I test/entm_ref.py <entity-models.json> build/t_entmodel/ref.bin
;   MCASM_MINECRAFT_DIR=... tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 8192
.set RC_NAME, 0
.set RC_NF, 32
.set RC_NP, 36
.set RC_NQ, 40
.set RC_OVER, 44
.set RC_PART, 48
.set RC_ITEM, 52
.set RC_SIZE, 56
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,copy,EN_SIZE,4
.zerofill __DATA,__bss,mtx,64,4
.zerofill __DATA,__bss,worst,16,4
.zerofill __DATA,__bss,ups,16,4
.section __TEXT,__const
.p2align 2
emc: .float 0, 0, 12, 7
     .long 0
eps: .float 0.0006
chestpos: .long 10, 64, -3
.text
; near(x0 a, x1 b, w2 count) -> w0 1 when all within eps; keeps the worst difference
near:
    ADR x9, eps
    ldr s4, [x9]
    ADR x9, worst
    ldr s5, [x9]
    mov w10, #1
1:  ldr s0, [x0], #4
    ldr s1, [x1], #4
    fabd s0, s0, s1
    fmax s5, s5, s0                 ; a NaN stays
    fcmp s0, s4
    csel w10, w10, wzr, ls
    subs w2, w2, #1
    b.ne 1b
    str s5, [x9]
    mov w0, w10
    ret
; block_light(x19 record) -> w0 what its species is drawn with where the world has 7: mob_light.rs mob_packed_light
block_light:
    ENTER
    mov w20, #7
.irp n, allay, blaze, magma_cube, vex, wither, glow_squid
    add x0, x19, #RC_NAME
    CSTR x1, "minecraft:\n"
    bl _strcmp
    cmp w0, #0
    mov w9, #15
    csel w20, w9, w20, eq
    add x0, x19, #RC_NAME
    CSTR x1, "\n"
    bl _strcmp
    cmp w0, #0
    mov w9, #15
    csel w20, w9, w20, eq
.endr
    mov w0, w20
    LEAVE
; make(x0 cstr type): a plain living entity of that type in ent
make:
    ENTER
    mov x20, x0
    ADR x19, ent
    mov x0, x19
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    mov x0, x20
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    mov w9, #7
    str w9, [x19, #EN_ID]
    fmov s0, #1.0
    str s0, [x19, #EN_HEIGHT]
    str s0, [x19, #EN_HEALTH]
    LEAVE
; build(w0 cap) -> w0 quads
build:
    mov w2, w0
    ADR x0, frame
    ADR x1, verts
    ADR x3, ent
    ADR x4, emc
    fmov s0, #0.5
    adrp x16, _entm_build@PAGE
    add x16, x16, _entm_build@PAGEOFF
    b _ck_call
upload:                             ; w0 page, w1 x, w2 y, w3 w, w4 h, x5 rgba
    ADR x9, ups
    ldp w10, w11, [x9]
    add w10, w10, #1
    add w12, w1, w3
    add w13, w2, w4
    mov w14, #2048
    cmp w12, w14
    ccmp w13, w14, #2, ls
    ccmp x5, #0, #4, ls
    cinc w11, w11, eq
    stp w10, w11, [x9]
    ldr wzr, [x5]
    ret
; every record of the reference
reference:
    ENTER 16
    mov x19, x0
    ADR x20, ent
    mov w28, #0
1:  ldrb w9, [x19]
    cbz w9, 9f
    mov x0, sp
    CSTR x9, "minecraft:"
    ldr x10, [x9]
    ldrh w11, [x9, #8]
    sub sp, sp, #64
    str x10, [sp]
    strh w11, [sp, #8]
    add x0, sp, #10
    mov x1, x19
    bl _strcpy
    mov x0, sp
    bl make
    add sp, sp, #64
    ldr w9, [x19, #RC_NF]
    add x21, x19, #RC_SIZE
2:  ldp w10, w11, [x21], #8
    str w11, [x20, x10]
    subs w9, w9, #1
    b.ne 2b
    ldr w22, [x19, #RC_ITEM]        ; -1 nothing, 0 a stick, 1 a bow
    tbnz w22, #31, 3f
    CSTR x0, "minecraft:stick"
    CSTR x9, "minecraft:bow"
    cmp w22, #0
    csel x0, x0, x9, eq
    bl _item_find
    mov w9, #1
    add x10, x20, #EN_EQUIP
    stp w0, w9, [x10]
3:  ldr w22, [x20, #EN_EXTRA+72]    ; a guardian eases: seen long ago, some ticks ago (swimming then or not), now
    tbz w22, #31, 33f
    ldr w24, [x20, #EN_AGE]
    ldr w25, [x20, #EN_DATA0+8]
    str wzr, [x20, #EN_EXTRA+72]
    ubfiz w9, w22, #8, #23
    and w9, w9, #1<<18              ; HDF_MOVING
    str w9, [x20, #EN_DATA0+8]
    and w9, w22, #0xff
    sub w23, w24, w9
    sub w9, w23, #1000
    str w9, [x20, #EN_AGE]
    MOV32 w0, CAP
    bl build
    str w23, [x20, #EN_AGE]
    MOV32 w0, CAP
    bl build
    str w24, [x20, #EN_AGE]
    str w25, [x20, #EN_DATA0+8]
33: ADR x0, frame
    ADR x1, verts
    MOV32 w2, CAP
    mov x3, x20
    ldr s0, [x19, #RC_PART]
    ADR x4, emc
    CKCALL _entm_build
    ldr w9, [x19, #RC_NQ]
    cmp w0, w9
    cset x0, hs
    CHECK "enough quads", x28
    ldr w23, [x19, #RC_NP]
4:  cbz w23, 56f                    ; none: _entm_part knows the model drawn last, a shell or a collar
    mov x0, x21
    ADR x1, mtx
    CKCALL _entm_part
    CHECK "part is there", x28
    add x0, x21, #32
    ADR x1, mtx
    mov w2, #16
    bl near
    cbnz w0, 5f
    mov x0, x19
    bl _puts
    mov x0, x21
    bl _puts
    mov w0, #0
5:  CHECK "part matrix", x28
55: add x21, x21, #96
    sub w23, w23, #1
    b 4b
56: ldr w23, [x19, #RC_NQ]          ; the body comes first, in part order
    lsl w23, w23, #2
    ADR x24, verts
    mov w25, #1
    ldr w26, [x19, #RC_OVER]
    bl block_light
    orr w27, w0, #0xc0              ; the sky's light is 12
6:  mov x0, x24
    mov x1, x21
    mov w2, #3
    bl near
    and w25, w25, w0
    ldr w9, [x24, #EV_LIGHT]
    cmp w26, w9, lsr #8
    cset w0, eq
    and w25, w25, w0
    and w9, w9, #0xff
    cmp w9, w27
    cset w0, eq
    and w25, w25, w0
    ldp s0, s1, [x24, #12]          ; texture coordinates stay in the page
    fmov s2, #1.0
    fmax s3, s0, s1
    fmin s0, s0, s1
    fcmp s3, s2
    movi d2, #0
    fccmp s0, s2, #0, ls
    cset w0, ge
    and w25, w25, w0
    add x24, x24, #EV_SIZE
    add x21, x21, #12
    subs w23, w23, #1
    b.ne 6b
    mov w0, w25
    CHECK "corners, light, overlay, uv", x28
    mov x19, x21
    add w28, w28, #1
    b 1b
9:  stp x28, xzr, [sp, #-16]!
    CSTR x0, "%d poses\n"
    bl _printf
    add sp, sp, #16
    cmp w28, #1400
    cset x0, hs
    CHECK "all poses", x28
    LEAVE
; the block light of a glow squid with dark ticks, and of a marker: hand arithmetic from aquatic.rs glow_squid_block_light
; (the world has 7 where it is) and entities.rs ArmorStand::light_probe
.section __DATA,__const
.p2align 2
darks:  .long 100, 7,  10, 7,  7, 7,  5, 7,  3, 10,  1, 13,  0, 15,  -4, 15,  0x7fffffff, 7
        .long 0x80000000
.text
; the test's world: 0x21 everywhere, but the cells
FN _world_get_light
    ADR x9, probe_cells
    mov w10, #2
1:  ldp w11, w12, [x9]
    ldp w13, w14, [x9, #8]
    cmp w11, w0
    ccmp w12, w1, #0, eq
    ccmp w13, w2, #0, eq
    b.eq 2f
    add x9, x9, #16
    subs w10, w10, #1
    b.ne 1b
    mov w0, #0x21
    ret
2:  mov w0, w14
    ret
.data
.p2align 2
probe_cells:
    .long 10, 65, -3, 0x59
    .long 9, 66, -4, 0xf0
.text
lights:
    ENTER
    CSTR x0, "minecraft:glow_squid"
    bl make
    ADR x19, darks
    ADR x20, ent
    mov w28, #0
1:  ldp w9, w21, [x19], #8
    MOV32 w10, 0x80000000
    cmp w9, w10
    b.eq 2f
    str w9, [x20, #EN_DATA0+4]
    MOV32 w0, CAP
    bl build
    ADR x9, verts
    ldr w9, [x9, #EV_LIGHT]
    and w9, w9, #0xff
    orr w10, w21, #0xc0
    cmp w9, w10
    cset w0, eq
    CHECK "dark glow squid", x28
    add w28, w28, #1
    b 1b
2:  mov w9, #100                    ; on fire it is bright all the same
    str w9, [x20, #EN_DATA0+4]
    str w9, [x20, #EN_FIRE]
    MOV32 w0, CAP
    bl build
    ADR x9, verts
    ldrb w9, [x9, #EV_LIGHT]
    cmp w9, #0xcf
    cset w0, eq
    CHECK "burning glow squid", #0

    CSTR x0, "minecraft:armor_stand"
    bl make
.macro STANDS text, x, y, z, width, flags, want
    MOV64 x9, \x
    MOV64 x10, \y
    MOV64 x11, \z
    stp x9, x10, [x20, #EN_POS]
    str x11, [x20, #EN_POS+16]
    stp x9, x10, [x20, #EN_PREV]
    str x11, [x20, #EN_PREV+16]
    MOV32 w9, \width
    str w9, [x20, #EN_WIDTH]
    MOV32 w9, \flags
    str w9, [x20, #EN_FLAGS]
    MOV32 w0, CAP
    bl build
    ADR x9, verts
    ldrb w9, [x9, #EV_LIGHT]
    cmp w9, #\want
    cset w0, eq
    CHECK "\text", #0
.endm
    ; 10.5, 64, -2.5: only x 10, z -3, y 64 and 65 (64 + 1.975 = 65.975)
    STANDS "marker, two cells", 0x4025000000000000, 0x4050000000000000, 0xC004000000000000, 0, EF2_ALIVE, 0x59
    ; the small one ends at 64.9875
    STANDS "small marker, its own cell", 0x4025000000000000, 0x4050000000000000, 0xC004000000000000, 0, (EF2_ALIVE|EF2_BABY), 0x21
    ; 10.125, 65, -3.125 reaches x 9 and 10, y 65 and 66, z -4 and -3: the cell with 15 of the sky's light
    STANDS "marker, eight cells", 0x4024400000000000, 0x4050400000000000, 0xC009000000000000, 0, EF2_ALIVE, 0xf0
    ; the small one is 0.125 to each side: x 10 (10.0 to 10.25) and z -4 to -3, y 65
    STANDS "small marker, two cells", 0x4024400000000000, 0x4050400000000000, 0xC009000000000000, 0, (EF2_ALIVE|EF2_BABY), 0x59
    STANDS "no marker: the caller's light", 0x4025000000000000, 0x4050000000000000, 0xC004000000000000, 0x3f000000, EF2_ALIVE, 0xc7
    LEAVE
; every species: some quads, the entity untouched, a short buffer respected
.section __DATA,__const
.p2align 3
.macro N n
    .section __TEXT,__cstring,cstring_literals
Ln\@: .asciz "minecraft:\n"
    .section __DATA,__const
    .quad Ln\@
.endm
names:
.irp n, player, zombie, skeleton, creeper, spider, pig, cow, sheep, chicken, enderman, slime, magma_cube, husk, drowned, stray, bogged, parched, cave_spider, giant, wither_skeleton
    N \n
.endr
.irp n, wolf, cat, ocelot, rabbit, horse, donkey, mule, skeleton_horse, zombie_horse, llama, trader_llama, camel, camel_husk, mooshroom, goat, polar_bear, panda, fox, turtle, armadillo, sniffer
    N \n
.endr
.irp n, axolotl, frog, tadpole, bee, bat, parrot, allay, vex, squid, glow_squid, cod, salmon, pufferfish, tropical_fish, dolphin, nautilus, zombie_nautilus, guardian, elder_guardian
    N \n
.endr
.irp n, villager, wandering_trader, zombie_villager, witch, evoker, illusioner, pillager, vindicator, ravager, piglin, piglin_brute, zombified_piglin, hoglin, zoglin, strider, blaze, ghast, happy_ghast
    N \n
.endr
.irp n, phantom, iron_golem, snow_golem, copper_golem, warden, breeze, creaking, silverfish, endermite, shulker, wither, sulfur_cube, frostbite, mannequin, armor_stand, ender_dragon
    N \n
.endr
.irp n, end_crystal, leash_knot, cushion, shulker_bullet, wind_charge, breeze_wind_charge, llama_spit, dragon_fireball, wither_skull, snowball, egg, ender_pearl, splash_potion, lingering_potion
    N \n
.endr
.irp n, experience_bottle, eye_of_ender, fireball, small_fireball, firework_rocket, minecart, chest_minecart, hopper_minecart, furnace_minecart, tnt_minecart, command_block_minecart, spawner_minecart
    N \n
.endr
.irp n, oak_boat, spruce_chest_boat, birch_boat, jungle_boat, acacia_boat, cherry_boat, dark_oak_boat, pale_oak_boat, mangrove_boat, poplar_boat, bamboo_raft, bamboo_chest_raft
    N \n
.endr
.irp n, arrow, spectral_arrow, trident, experience_orb, tnt
    N \n
.endr
    .quad 0
.text
everything:
    ENTER
    ADR x19, names
    mov w28, #0
1:  ldr x0, [x19], #8
    cbz x0, 9f
    mov x27, x0
    bl make
    ADR x0, copy
    ADR x1, ent
    mov x2, #EN_SIZE
    bl _memcpy
    MOV32 w0, CAP
    bl build
    mov w21, w0
    cbnz w0, 2f
    mov x0, x27
    bl _puts
2:  cmp w21, #0
    cset x0, gt
    CHECK "draws something", x28
    ADR x0, copy
    ADR x1, ent
    mov x2, #EN_SIZE
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "entity unchanged", x28
    ADR x22, verts                  ; one quad less than it wants
    sub w23, w21, #1
    lsl x9, x23, #7
    add x22, x22, x9
    MOV64 x24, 0x5a5a5a5a5a5a5a5a
    str x24, [x22]
    mov w0, w23
    bl build
    cmp w0, w23
    ldr x9, [x22]
    ccmp x9, x24, #0, ls
    cset x0, eq
    CHECK "stays inside the buffer", x28
    mov w0, #0
    bl build
    cmp w0, #0
    cset x0, eq
    CHECK "no room, no quads", x28
    ADR x20, ent                    ; babies, dying, hurt, invisible
    MOV32 w9, (EF2_BABY|EF2_AGGRESSIVE|EF2_SNEAK)
    mov w10, #3
    str w9, [x20, #EN_FLAGS]
    str w10, [x20, #EN_HURTTIME]
    str w10, [x20, #EN_DEATHTIME]
    str w10, [x20, #EN_SWING]
    MOV32 w0, CAP
    bl build
    cmp w0, #0
    cset x0, gt
    CHECK "baby, hurt, dying", x28
    add w28, w28, #1
    b 1b
9:  stp x28, xzr, [sp, #-16]!
    CSTR x0, "%d types\n"
    bl _printf
    add sp, sp, #16
    LEAVE
; col(x0 part name, w1 float index) -> s0 one number of its matrix
part:
    stp x29, x30, [sp, #-32]!
    str x1, [sp, #16]
    ADR x1, mtx
    bl _entm_part
    ldr x1, [sp, #16]
    ADR x9, mtx
    ldr s0, [x9, x1, lsl #2]
    ldp x29, x30, [sp], #32
    ret
; is(s0 value, w1 index of the expected one) -> w0
is:
    ADR x9, eased
    ldr s1, [x9, w1, uxtw #2]
    fabd s0, s0, s1
    mov w9, #0x3a800000             ; 1 / 1024
    fmov s1, w9
    fcmp s0, s1
    cset w0, ls
    ret
; what the client eases by itself, by hand from guardian.rs tail_and_spikes, look_at and mobs.rs SwimAnimation
history:
    ENTER 32
    ADR x19, ent
    CSTR x0, "minecraft:guardian"
    bl make
    ADR x9, frame
    ldp d0, d1, [x9, #FP_CAMX]
    ldr d2, [x9, #FP_CAMZ]
    fmov d3, #5.0                   ; the camera is east of it and higher
    fsub d0, d0, d3
    fsub d1, d1, d3
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    MOV32 w9, (EF2_ALIVE|EF2_INWATER)
    str w9, [x19, #EN_FLAGS]
    mov w9, #100
    str w9, [x19, #EN_AGE]
    MOV32 w0, CAP
    bl build                        ; it waits: spikes out
    MOV32 w9, (1<<18)               ; HDF_MOVING
    str w9, [x19, #EN_DATA0+8]
    mov w9, #103
    str w9, [x19, #EN_AGE]
    MOV32 w0, CAP
    bl build
    MOV32 w0, CAP                   ; twice in one tick counts once
    bl build
    CSTR x0, "spike0"
    mov w1, #0
    bl part
    ADR x9, mtx
    ldp s8, s9, [x9, #48]
    ldr s10, [x9, #56]
    CSTR x0, "spike1"
    mov w1, #0
    bl part
    ADR x9, mtx
    ldp s0, s1, [x9, #48]
    ldr s2, [x9, #56]
    fsub s0, s0, s8
    fsub s1, s1, s9
    fsub s2, s2, s10
    fmul s0, s0, s0
    fmadd s0, s1, s1, s0
    fmadd s0, s2, s2, s0
    fsqrt s0, s0
    mov w1, #0
    bl is
    CHECK "spikes go in while it swims", x0
    CSTR x0, "tail0"                ; not turned but by the wave
    mov w1, #0
    bl part
    fabs s0, s0
    mov w1, #1
    bl is
    CHECK "tail wave", x0
    CSTR x0, "eye"                  ; 2 pixels to its side, not lowered
    mov w1, #12
    bl part
    ADR x9, mtx
    ldr s8, [x9, #48]
    ldr s9, [x9, #52]
    CSTR x0, "head"
    mov w1, #12
    bl part
    ADR x9, mtx
    ldr s0, [x9, #48]
    ldr s1, [x9, #52]
    fsub s0, s8, s0
    fsub s9, s9, s1
    mov w1, #2
    bl is
    CHECK "eye follows the camera", x0
    fmov s0, s9
    mov w1, #3
    bl is
    CHECK "eye looks up", x0
    CSTR x0, "minecraft:drowned"
    bl make
    mov w9, #55
    str w9, [x19, #EN_ID]
    mov w9, #100
    str w9, [x19, #EN_AGE]
    MOV32 w0, CAP
    bl build
    CSTR x0, "root"
    mov w1, #5
    bl part
    fabs s0, s0
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, eq
    CHECK "a drowned stands", x0
    mov w9, #1<<13                  ; HDF_SWIM
    str w9, [x19, #EN_DATA0+8]
    mov w9, #103
    str w9, [x19, #EN_AGE]
    MOV32 w0, CAP
    bl build
    CSTR x0, "root"
    mov w1, #6
    bl part
    fabs s0, s0
    mov w1, #4
    bl is
    CHECK "a drowned leans into swimming", x0
    CSTR x0, "minecraft:ghast"
    bl make
    MOV32 w0, CAP
    bl build
    ADR x9, verts
    ldp s8, s9, [x9, #12]
    mov w9, #1
    str w9, [x19, #EN_DATA0+8]
    MOV32 w0, CAP
    bl build
    ADR x9, verts
    ldp s0, s1, [x9, #12]
    fcmp s0, s8
    fccmp s1, s9, #0, eq
    cset w0, ne
    CHECK "a shooting ghast has another texture", x0
    LEAVE
.section __TEXT,__const
.p2align 2
; spikes 1 -> .75 -> .5625 -> .421875 and half way .4921875, so 1 - .5078125 * .55 + cos(155.25 + i) / 100;
; tail 4, 7.65, 10.985: cos(sin(9.3175) * pi / 20); the eye 2 / 16; swim .18 -> .27: sin(10 * .225 degrees)
eased: .float 0.722814, 0.999859, 0.125, 0, 0.0392598
.text
says_yes:
    mov w0, #1
    ret
edges:
    ENTER
    ADR x19, ent
    CSTR x0, "minecraft:zombie"
    bl make
    MOV32 w9, EF2_INVISIBLE
    str w9, [x19, #EN_FLAGS]
    MOV32 w0, CAP
    bl build
    cmp w0, #0
    cset x0, eq
    CHECK "an invisible zombie", x0
    CSTR x0, "minecraft:iron_helmet"
    bl _item_find
    mov w9, #1
    add x10, x19, #EN_EQUIP+5*SK_SIZE
    stp w0, w9, [x10]
    MOV32 w0, CAP
    bl build
    cmp w0, #0
    cset x0, gt
    CHECK "its helmet is seen", x0
    ; a team mate or a spectator sees the body too: as many quads as a visible one, its body at alpha 38
    MOV32 w0, CAP
    bl build
    mov w21, w0                     ; the helmet alone
    ADR x0, says_yes
    bl _entm_set_sees
    MOV32 w0, CAP
    bl build
    mov w22, w0
    ADR x9, verts
    mov w10, #0                     ; vertices of colour 0x26FFFFFF
    lsl w11, w22, #2
1:  ldr w12, [x9, #EV_COLOR]
    lsr w12, w12, #24
    cmp w12, #0x26
    cinc w10, w10, eq
    add x9, x9, #EV_SIZE
    subs w11, w11, #1
    b.ne 1b
    lsr w23, w10, #2
    str wzr, [x19, #EN_FLAGS]
    MOV32 w0, CAP
    bl build
    mov w24, w0
    cmp w22, w24
    cset x0, eq
    CHECK "a body seen though invisible: all quads", x22
    sub w9, w24, w21
    cmp w23, w9
    cset x0, eq
    CHECK "a body seen though invisible: only the body is faint", x23
    mov x0, #0
    bl _entm_set_sees
    MOV32 w9, EF2_INVISIBLE
    str w9, [x19, #EN_FLAGS]
    MOV32 w9, 0xffffffff            ; types nobody knows
    str w9, [x19, #EN_TYPE]
    MOV32 w0, CAP
    bl build
    cmp w0, #0
    cset x0, eq
    CHECK "type -1", x0
    CSTR x0, "minecraft:marker"
    bl make
    MOV32 w0, CAP
    bl build
    cmp w0, #0
    cset x0, eq
    CHECK "a marker", x0
    CSTR x0, "minecraft:item"       ; a stack by count: 1, 2, 3, 4, 5 copies
    bl make
    CSTR x0, "minecraft:oak_planks"
    bl _item_find
    mov w9, #1
    stp w0, w9, [x19, #EN_STACK]
    MOV32 w0, CAP
    bl build
    mov w20, w0
    ADR x21, counts
    mov w22, #0
1:  ldrb w9, [x21], #2
    str w9, [x19, #EN_STACK+SK_COUNT]
    MOV32 w0, CAP
    bl build
    ldurb w9, [x21, #-1]
    mul w9, w9, w20
    cmp w0, w9
    cset x0, eq
    CHECK "copies of a stack", x22
    add w22, w22, #1
    cmp w22, #7
    b.lo 1b
    CSTR x0, "minecraft:stone"      ; no chest
    bl _st_find
    mov w3, w0
    ADR x0, frame
    ADR x1, verts
    MOV32 w2, CAP
    ADR x4, chestpos
    movi d0, #0
    mov x5, #0
    CKCALL _entm_build_chest
    cmp w0, #0
    cset x0, eq
    CHECK "stone is no chest", x0
    CSTR x0, "minecraft:chest[facing=north]"
    bl _st_find
    mov w3, w0
    ADR x0, frame
    ADR x1, verts
    MOV32 w2, CAP
    ADR x4, chestpos
    fmov s0, #1.0
    mov x5, #0
    CKCALL _entm_build_chest
    cmp w0, #18                     ; three boxes
    cset x0, eq
    CHECK "a chest", x0
    ; The hinge is at (0, 9, 1) / 16 of a model that faces south; north turns it half round the middle, to
    ; (1, 9/16, 15/16) of the block. A lid that is fully open is turned by a quarter: its +z points up.
    CSTR x0, "lid"
    ADR x1, mtx
    CKCALL _entm_part
    ADR x9, mtx
    ldp s0, s1, [x9, #48]
    ldr s2, [x9, #56]
    ADR x10, lidpos
    ldp s3, s4, [x10]
    ldr s5, [x10, #8]
    fabd s0, s0, s3
    fabd s1, s1, s4
    fabd s2, s2, s5
    fmax s0, s0, s1
    fmax s0, s0, s2
    ldr s1, [x10, #12]
    fcmp s0, s1
    cset x0, ls
    CHECK "hinge of the lid", x0
    ADR x9, mtx                     ; the lid's own +z points up
    ldr s0, [x9, #36]
    fmov s1, #1.0
    fabd s0, s0, s1
    ADR x10, lidpos
    ldr s1, [x10, #12]
    fcmp s0, s1
    cset x0, ls
    CHECK "the lid is upright", x0
    LEAVE
.section __TEXT,__const
.p2align 2
counts: .byte 1,1, 2,2, 16,2, 17,3, 32,3, 48,4, 64,5    ; ItemEntityRenderer.getRenderAmount
.p2align 2
lidpos: .float 11, 64.5625, -2.0625, 0.001   ; block (10, 64, -3) + 1, 9/16, 1 - 1/16
.text
FN _main
    ENTER 16
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _assets_open
    cbnz w0, 8f
    bl _model_init
    cbnz w0, 8f
    CKCALL _entm_init
    cmp w0, #0
    cset x0, eq
    CHECK "init", x0
    GOT x0, _model_item
    GOT x1, _model_quads
    GOT x2, _model_tint_rgb
    CKCALL _entm_set_models
    CSTR x0, "build/t_entmodel/ref.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 8f
    bl reference
    bl everything
    bl lights
    bl history
    bl edges
    ADR x0, upload
    CKCALL _entm_uploads
    ADR x9, ups
    ldp w10, w11, [x9]
    cmp w10, #100
    ccmp w11, #0, #0, hs
    cset x0, eq
    CHECK "uploads", x10
    ADR x0, upload
    CKCALL _entm_uploads
    cmp w0, #0
    cset x0, eq
    CHECK "nothing twice", x0
    CKCALL _entm_pages
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    stp x0, xzr, [sp, #-16]!
    str d0, [sp, #8]
    CSTR x0, "%d pages, worst difference %g blocks\n"
    bl _printf
    add sp, sp, #16
    CSTR x0, "entmodel"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP entmodel: needs the game's jar, build/pack/26.4.1.pack and build/t_entmodel/ref.bin (test/entm_ref.py)"
    bl _puts
    mov w0, #0
    LEAVE
