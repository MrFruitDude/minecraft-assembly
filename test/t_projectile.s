; Tests for src/projectile.s:  tools/t.sh projectile explode pack rng jmath ray player ../test/stub_piston blocks ../test/stub_world
; "horizon": the number stands in a test of horizon-client/src/{projectiles,arrows}.rs.
; "model": from a separate Python model (java.util.Random, IEEE doubles) of the same rule.
; "hand": worked out by hand next to the check.
.include "test.inc"
.include "parity.inc"
.include "test/stub_proj.s"
.include "ge.inc"

.set PJ_FLAGS, EN_EXTRA+0
.set PJ_SHAKE, EN_EXTRA+4
.set PJ_LIFE, EN_EXTRA+12
.set PJ_BASE, EN_EXTRA+16
.set PJ_ACCEL, EN_EXTRA+24
.set PJ_PIERCE, EN_EXTRA+32
.set PJ_PUNCH, EN_EXTRA+36
.set PJ_NHIT, EN_EXTRA+40
.set PB_TARGET, EN_DATA0+0
.set PB_DIR, EN_DATA0+4
.set PB_STEPS, EN_DATA0+8
.set PB_DELTA, EN_DATA0+16
.set PR_LIFETIME, EN_DATA0+4
.set PC_RADIUS, EN_DATA0+0
.set PC_WAIT, EN_DATA0+4
.set XP_SIZE, 96

.zerofill __DATA,__bss,Lxc,96,3
.zerofill __DATA,__bss,Lxp,96,3
.zerofill __DATA,__bss,Lvt,VT_SIZE,3
.zerofill __DATA,__bss,Lph,96,3
.zerofill __DATA,__bss,Lps,64,3
.zerofill __DATA,__bss,Lha,96,3
.zerofill __DATA,__bss,Lsk,32,3
.zerofill __DATA,__bss,Lxpsum,16,3
.zerofill __DATA,__bss,Lrng,64,3
.zerofill __DATA,__bss,Lstone,4,2
.zerofill __DATA,__bss,Lwater,4,2
.zerofill __DATA,__bss,Ldirt,4,2
.zerofill __DATA,__bss,Leff,EI_SIZE,3
.section __TEXT,__const
Lpackpath:  .asciz "build/pack/26.4.1.pack"
.text

; d0-d2 = a point
.macro PT x, y, z
    .section __TEXT,__const
    .p2align 3
Lpt\@: .double \x, \y, \z
    .text
    ADR x9, Lpt\@
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
.endm
; x19 = a new projectile at the point, w\owner its owner
.macro NEW name, x, y, z, owner=wzr
    CSTR x0, "minecraft:\name"
    bl _ent_find
    mov w1, w0
    mov w2, \owner
    PT \x, \y, \z
    mov x0, x20
    bl _proj_new
    mov x19, x0
.endm
; x\r = a new creature
.macro MOB r, name, x, y, z
    CSTR x0, "minecraft:\name"
    bl _ent_find
    mov w1, w0
    PT \x, \y, \z
    mov x0, x20
    bl _ent_spawn
    mov \r, x0
.endm
.macro VEL x, y, z
    PT \x, \y, \z
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
.endm
.macro TICK n=1
    mov w28, #\n
9:  mov x0, x19
    CKCALL _proj_tick
    subs w28, w28, #1
    b.ne 9b
.endm
; the 64 bits at [reg, #off]
.macro BITS name, reg, off, want
    ldr x9, [\reg, #\off]
    ldr x10, =\want
    cmp x9, x10
    cset x0, eq
    CHECK "\name", x9
.endm
.macro WORD name, reg, off, want
    ldr w9, [\reg, #\off]
    ldr w10, =\want
    cmp w9, w10
    cset x0, eq
    CHECK "\name", x9
.endm
; |f64 - want| <= tol
.macro NEAR name, reg, off, want, tol
    ldr d0, [\reg, #\off]
    PT_ \want, \tol
    fmov x10, d0
    fsub d0, d0, d1
    fabs d0, d0
    fcmp d0, d2
    cset x0, ls
    CHECK "\name", x10
.endm
.macro PT_ a, b
    .section __TEXT,__const
    .p2align 3
Lpu\@: .double \a, \b
    .text
    ADR x9, Lpu\@
    ldp d1, d2, [x9]
.endm
.macro FNEAR name, reg, off, want, tol
    ldr s0, [\reg, #\off]
    fcvt d0, s0
    PT_ \want, \tol
    fmov x10, d0
    fsub d0, d0, d1
    fabs d0, d0
    fcmp d0, d2
    cset x0, ls
    CHECK "\name", x10
.endm
.macro GONE name, reg, want
    ldr w9, [\reg, #EN_FLAGS]
    ubfx w9, w9, #15, #1
    cmp w9, #\want
    cset x0, eq
    CHECK "\name", xzr
.endm
.macro HURTS name, want
    ADR x9, _stub_hurts
    ldr w9, [x9]
    cmp w9, #\want
    cset x0, eq
    CHECK "\name", x9
.endm
; the last hurt call: amount
.macro AMOUNT name, want
    ADR x9, _stub_last
    ldr s0, [x9, #20]
    fmov s1, #\want
    fcmp s0, s1
    cset x0, eq
    fcvtzs x10, s0
    CHECK "\name", x10
.endm
.macro DTYPE name, type
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\type"
    bl _reg_find
    ADR x9, _stub_last
    ldr w9, [x9, #16]
    cmp w9, w0
    cset x0, eq
    CHECK "\name", x9
.endm
.macro FILL at, x0, y0, z0, x1, y1, z1
    ADR x9, \at
    ldr w0, [x9]
    mov w1, #\x0
    mov w2, #\y0
    mov w3, #\z0
    mov w4, #\x1
    mov w5, #\y1
    mov w6, #\z1
    bl _stub_fill
.endm

; empty world, no entities, no player, no hooks
Lclear:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _stub_reset
    bl _stub_ents_reset
    ADR x9, _xpl_cb
    str xzr, [x9]
    ADR x9, _proj_hooks
    ADR x10, Lph
    str x10, [x9]
    movi v0.2d, #0
    stp q0, q0, [x10]
    stp q0, q0, [x10, #32]
    stp q0, q0, [x10, #64]
    ADR x9, _stub_effs
    stp q0, q0, [x9]
    ADR x9, Lxpsum
    str q0, [x9]
    ldp x29, x30, [sp], #16
    ret
; the player at d0-d2: 0.6 x 1.8, eyes at 1.62
Lplayer_at:
    ADR x9, _xpl_cb
    ADR x10, Lxc
    str x10, [x9]
    ADR x11, Lxp
    str x11, [x10, #32]
    stp d0, d1, [x11]
    str d2, [x11, #16]
    MOV32 w9, 0x3f19999a
    MOV32 w10, 0x3fe66666
    stp w9, w10, [x11, #24]
    MOV32 w9, 0x3fcf5c29
    stp w9, wzr, [x11, #32]
    ADR x9, Lvt
    str x9, [x11, #40]
    stp xzr, xzr, [x11, #48]
    str xzr, [x11, #64]
    ret

; hooks
Lh_effects:                             ; one effect, from Leff
    ADR x9, Leff
    ldr q0, [x9]
    str q0, [x2]
    mov w0, #1
    ADR x9, Lcolour
    ldr w1, [x9]
    ret
; the puffs of a cloud. Lpuffs: i32 how many, right ones, white ones; then the most they may be away from Lpuffat, squared
.zerofill __DATA,__bss,Lcolour,4,2
.zerofill __DATA,__bss,Lpuffs,16,3
.zerofill __DATA,__bss,Lpuffat,24,3
FN _pt_type
    mov w0, #77
    ret
FN _pt_add_with
    ADR x9, Lpuffs
    ldp w10, w11, [x9]
    add w10, w10, #1
    str w10, [x9]
    cmp w0, #77
    ccmp w2, #2, #0, eq
    b.ne 9f
    fcmp d3, #0.0
    b.ne 9f
    fcmp d4, #0.0
    b.ne 9f
    fcmp d5, #0.0
    b.ne 9f
    ADR x12, Lpuffat
    ldp d3, d4, [x12]
    ldr d5, [x12, #16]
    fcmp d1, d4
    b.ne 9f
    fsub d0, d0, d3
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d2, d2, d2
    fadd d0, d0, d2
    ldr s6, [x9, #12]
    fcvt d6, s6
    fcmp d0, d6
    b.gt 9f
    mov w13, #0x3f800000
    ldp w14, w15, [x1, #8]
    cmp w15, w13                        ; opaque
    b.ne 9f
    ldp w15, w16, [x1]
    cmp w14, w13
    ccmp w15, w13, #0, eq
    ccmp w16, w13, #0, eq
    b.ne 1f
    ldr w10, [x9, #8]
    add w10, w10, #1
    str w10, [x9, #8]
    ret
1:  ldr w13, =0x3e4ccccd                ; 0x336699: 0.2, 0.4, 0.6
    cmp w15, w13
    ldr w13, =0x3ecccccd
    ccmp w16, w13, #0, eq
    ldr w13, =0x3f19999a
    ccmp w14, w13, #0, eq
    b.ne 9f
    add w11, w11, #1
    str w11, [x9, #4]
9:  ret
Lh_water:
    mov w0, #-1
    mov w1, #0
    ret
Lh_xp:
    ADR x9, Lxpsum
    ldr w10, [x9]
    add w10, w10, w1
    str w10, [x9]
    ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
    ret

.globl _main
.p2align 2
_main:
    ENTER 64
    ADR x0, Lpackpath
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP projectile: no build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
1:  CSTR x0, "minecraft:stone"
    bl _st_find
    ADR x9, Lstone
    str w0, [x9]
    CSTR x0, "minecraft:dirt"
    bl _st_find
    ADR x9, Ldirt
    str w0, [x9]
    CSTR x0, "minecraft:water"
    bl _st_find
    ADR x9, Lwater
    str w0, [x9]
    bl _jm_init
    CKCALL _proj_init
    ADR x20, _stub_level
    bl Lclear
    bl Lt_math
    bl Lt_numbers
    bl Lt_paths
    bl Lt_stick
    bl Lt_hits
    bl Lt_thrown
    bl Lt_fire
    bl Lt_potion
    bl Lt_other
    bl Lt_felt
    CSTR x0, "projectile"
    bl _t_done
    LEAVE

; ---- atan2 against libm, the spread of a shot
Lt_math:
    ENTER 64
    mov w21, #-40
1:  mov w22, #-40
2:  scvtf d8, w21
    scvtf d9, w22
    fmov d0, #0.25
    fmul d8, d8, d0
    fmov d0, d8
    fmov d1, d9
    bl _proj_atan2
    fmov d10, d0
    orr w9, w21, w22
    cbz w9, 3f
    fmov d0, d8
    fmov d1, d9
    bl _atan2
    fsub d0, d0, d10
    fabs d0, d0
    PT_ 0.0, 2e-5
    fcmp d0, d2
    cset x0, ls
    CHECK "atan2", x21
3:  add w22, w22, #1
    cmp w22, #40
    b.le 2b
    add w21, w21, #1
    cmp w21, #40
    b.le 1b
    ; model: the same table rule in Python, every bit
    PT 2.5, 7, 0
    bl _proj_atan2
    fmov x9, d0
    str x9, [sp]
    BITS "atan2(2.5, 7) (model)", sp, 0, 0x3fd5f41a91c73de4
    PT -9.75, -3, 0
    bl _proj_atan2
    str d0, [sp]
    BITS "atan2(-9.75, -3) (model)", sp, 0, 0xbffde8a02e1fdb7c
    ; model: id 1, direction (1,2,2), speed 3, uncertainty 1
    bl Lclear
    NEW arrow, 0.5, 40, 0.5
    PT 1, 2, 2
    fmov s3, #3.0
    fmov s4, #1.0
    mov x0, x19
    CKCALL _proj_shoot
    BITS "shoot x (model)", x19, EN_VEL, 0x3ff043e8fb518e82
    BITS "shoot y (model)", x19, EN_VEL+8, 0x3fffe589c057e946
    BITS "shoot z (model)", x19, EN_VEL+16, 0x400065c90eca23c0
    ; from a rotation: yaw 90 looks at -x; the shooter's fall counts only off the ground
    ADR x21, Lps
    PT 0.25, -0.5, 0.0
    stp d0, d1, [x21, #24]
    str d2, [x21, #40]
    MOV32 w9, 0x42b40000
    stp wzr, w9, [x21, #48]
    str wzr, [x21, #60]
    PT 0.5, 41.62, 0.5
    stp d0, d1, [x21]
    str d2, [x21, #16]
    CSTR x0, "minecraft:snowball"
    bl _ent_find
    mov w1, w0
    mov x0, x20
    mov x2, x21
    movi d0, #0
    fmov s1, #1.5
    movi d2, #0
    CKCALL _proj_throw
    mov x19, x0
    NEAR "throw x: -1.5 + 0.25", x19, EN_VEL, -1.25, 1e-6
    NEAR "throw y: 0 - 0.5", x19, EN_VEL+8, -0.5, 1e-6
    NEAR "throw from 0.1 below the eyes", x19, EN_POS+8, 41.52, 1e-6
    ; a skeleton's arrow
    MOB x22, skeleton, 0.5, 40, 0.5
    ADR x21, Lha
    PT 1, 41, 0.5
    stp d0, d1, [x21]
    str d2, [x21, #16]
    PT 0, 0, 1
    stp d0, d1, [x21, #24]
    str d2, [x21, #40]
    fmov s0, #1.5
    str s0, [x21, #48]
    str wzr, [x21, #52]
    PT 2.0, 0.25, 0
    stp d0, d1, [x21, #56]
    mov w9, #100
    str w9, [x21, #80]
    mov x0, x22
    mov x1, x21
    CKCALL _proj_mob_arrow
    mov x19, x0
    NEAR "mob arrow base 2.25 +- 0.57425", x19, PJ_BASE, 2.25, 0.57425
    NEAR "mob arrow speed", x19, EN_VEL+16, 1.5, 1e-9
    WORD "mob arrow fire", x19, EN_FIRE, 100
    ldr w10, [x22, #EN_ID]
    ldr w9, [x19, #EN_OWNER]
    cmp w9, w10
    cset x0, eq
    CHECK "mob arrow owner", x9
    mov w9, #1
    str w9, [x21, #84]
    mov x0, x22
    mov x1, x21
    CKCALL _proj_mob_arrow
    mov x19, x0
    CSTR x0, "minecraft:trident"
    bl _ent_find
    ldr w9, [x19, #EN_TYPE]
    cmp w9, w0
    cset x0, eq
    CHECK "a drowned's trident", x9
    LEAVE

; ---- numbers of Horizon's tests
Lt_numbers:
    ENTER
    bl Lclear
    NEW snowball, 0, 100, 0
    VEL 1, 0, 0
    TICK
    BITS "snowball vy (horizon)", x19, EN_VEL+8, 0xbf9e69ad47ae147b
    BITS "snowball x (horizon)", x19, EN_POS, 0x3fefae1480000000
    NEW llama_spit, 0, 100, 0
    VEL 1, 0, 0
    TICK
    BITS "spit x (horizon)", x19, EN_POS, 0x3ff0000000000000
    BITS "spit vx (horizon)", x19, EN_VEL, 0x3fefae1480000000
    NEAR "spit vy (horizon)", x19, EN_VEL+8, -0.06, 1e-12
    NEW small_fireball, 0, 30, 0
    VEL 0.1, 0, 0
    TICK
    NEAR "fireball vx (horizon)", x19, EN_VEL, 0.1899999976158142, 1e-15
    NEW small_fireball, 0, 30, 0
    VEL 0.1, 0, 0
    PT 0.2, 0, 0
    str d0, [x19, #PJ_ACCEL]
    TICK
    NEAR "fireball vx at 0.2 (horizon)", x19, EN_VEL, 0.28499999642372137, 1e-15
    NEAR "fireball x at 0.2 (horizon)", x19, EN_POS, 0.28499999642372137, 1e-15
    NEW small_fireball, 0, 30, 0
    VEL 0.1, 0, 0
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_INWATER
    str w9, [x19, #EN_FLAGS]
    TICK
    NEAR "fireball in water (horizon)", x19, EN_VEL, 0.1600000023841858, 1e-15
    NEW wither_skull, 0, 30, 0
    VEL 0.1, 0, 0
    mov w9, #128
    str w9, [x19, #PJ_FLAGS]
    TICK
    NEAR "blue skull (horizon)", x19, EN_VEL, 0.14600000381469727, 1e-15
    NEW wind_charge, 0.5, 30, 0.5
    VEL 0, 1.5, 0
    TICK
    BITS "wind charge keeps its speed (horizon)", x19, EN_VEL+8, 0x3ff8000000000000
    BITS "wind charge y", x19, EN_POS+8, 0x403f800000000000
    NEW dragon_fireball, 8.5, 31, 8.5
    VEL 0.1, 0.25, -0.3
    TICK 3
    FNEAR "dragon fireball yaw (horizon)", x19, EN_YAW, 8.996265, 4e-6
    FNEAR "dragon fireball pitch (horizon)", x19, EN_PITCH, -18.704494, 4e-6
    ; arrow in water
    FILL Lwater, -2, 10, -2, 5, 25, 3
    NEW arrow, 0.5, 18.5, 0.5
    VEL 1, 0.2, 0
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_INWATER
    str w9, [x19, #EN_FLAGS]
    TICK
    NEAR "arrow in water moves first (horizon)", x19, EN_POS, 1.5, 0
    NEAR "arrow in water y (horizon)", x19, EN_POS+8, 18.7, 0
    NEAR "arrow in water slows to 0.6", x19, EN_VEL, 0.6000000238418579, 0
    LEAVE

; ---- 40 ticks of flight, every bit
Lt_paths:
    ENTER
    bl Lclear
    NEW arrow, 0.5, 40, 0.5
    VEL 1.5, 1, 0.3
    TICK 40
    BITS "arrow path x (model)", x19, EN_POS, 0x404913be4c06f6a9
    BITS "arrow path y (model)", x19, EN_POS+8, 0x40434ef81c38c3e5
    BITS "arrow path z (model)", x19, EN_POS+16, 0x4024dc983cd25eec
    BITS "arrow path vx (model)", x19, EN_VEL, 0x3ff00e2a0062db8e
    BITS "arrow path vy (model)", x19, EN_VEL+8, 0xbfef8eb34c57d86d
    NEW snowball, 0.5, 40, 0.5
    VEL 1.5, 1, 0.3
    TICK 40
    BITS "snowball path x (model)", x19, EN_POS, 0x4048d42f9c0a0d86
    BITS "snowball path y (model)", x19, EN_POS+8, 0x4049a6ea8e3a1d7f
    BITS "snowball path vy (model)", x19, EN_VEL+8, 0xbfd41b8eff121d6c
    NEW experience_bottle, 0.5, 40, 0.5
    VEL 1.5, 1, 0.3
    TICK 40
    BITS "bottle path y (model)", x19, EN_POS+8, 0x4036ae2ad7a7ffe2
    BITS "bottle path vy (model)", x19, EN_VEL+8, 0xbffa0038bfcd1b6f
    ; the bottom: minY - 64
    NEW arrow, 0.5, -127.5, 0.5
    VEL 0, -1, 0
    TICK
    GONE "below the world", x19, 1
    LEAVE

; ---- in a wall
Lt_stick:
    ENTER
    bl Lclear
    FILL Lstone, 5, 8, -2, 6, 12, 3
    NEW arrow, 0.5, 10.5, 0.5
    VEL 3, 0, 0
    mov w9, #1
    str w9, [x19, #EN_PICKUP]
    TICK 2
    BITS "sticks 0.05 before the face (hand)", x19, EN_POS, 0x4013ccccccc00000
    BITS "stands still", x19, EN_VEL, 0
    WORD "shake 7", x19, PJ_SHAKE, 7
    mov x0, x19
    mov w1, #0
    mov w2, #1
    CKCALL _proj_touch
    cmp w0, #0
    cset x0, eq
    CHECK "no pickup while it shakes", xzr
    TICK 7
    WORD "shake over", x19, PJ_SHAKE, 0
    mov x0, x19
    mov w1, #0
    mov w2, #1
    bl _proj_touch
    cmp w0, #1
    cset x0, eq
    CHECK "pickup", xzr
    mov w9, #2
    str w9, [x19, #EN_PICKUP]
    mov x0, x19
    mov w1, #0
    mov w2, #1
    bl _proj_touch
    mov w21, w0
    mov x0, x19
    mov w1, #1
    mov w2, #1
    bl _proj_touch
    cmp w0, #2
    ccmp w21, #0, #0, eq
    cset x0, eq
    CHECK "creative only", x21
    str wzr, [x19, #EN_PICKUP]
    mov x0, x19
    mov w1, #1
    mov w2, #1
    bl _proj_touch
    cmp w0, #0
    cset x0, eq
    CHECK "never", xzr
    WORD "life in the ground", x19, PJ_LIFE, 7
    TICK 1192
    GONE "still there at 1199", x19, 0
    TICK
    GONE "gone at 1200", x19, 1
    ; the wall goes away
    NEW arrow, 0.5, 10.5, 0.5
    VEL 3, 0, 0
    TICK 4
    bl _stub_reset
    TICK
    ldr w9, [x19, #PJ_FLAGS]
    eor w0, w9, #1
    and w0, w0, #1
    CHECK "falls without its wall", x9
    TICK 5
    ldr d0, [x19, #EN_POS+8]
    PT_ 10.5, 0
    fcmp d0, d1
    cset x0, mi
    CHECK "and drops", xzr
    LEAVE

; ---- hits by arrows
Lt_hits:
    ENTER
    bl Lclear
    MOB x21, zombie, 0.5, 10, 0.5
    MOB x22, pig, 2.5, 10, 0.5
    ldr w23, [x21, #EN_ID]
    NEW arrow, 0.5, 10.5, 0.5, w23
    VEL 3, 0, 0
    TICK
    HURTS "one hit", 1
    AMOUNT "3 blocks per tick at base 2 are 6 (horizon)", 6.0
    DTYPE "type arrow", arrow
    ADR x9, _stub_last
    ldp x9, x10, [x9]
    cmp x9, x22
    ccmp x10, x21, #0, eq
    cset x0, eq
    CHECK "the pig, by the zombie, not the zombie itself", xzr
    GONE "used up", x19, 1
    ; critical, id 3: 6 + nextInt(5) = 10
    bl Lclear
    MOB x22, pig, 2.5, 10, 0.5
    MOB x21, pig, 20, 10, 0.5
    NEW arrow, 0.5, 10.5, 0.5
    VEL 3, 0, 0
    mov x0, x19
    mov w1, #0
    mov w2, #2
    mov w3, #1
    mov w4, #0
    mov w5, #1
    mov w6, #1
    CKCALL _proj_set_arrow
    TICK
    AMOUNT "critical (model)", 10.0
    NEAR "punch II pushes 1.2", x22, EN_VEL, 1.2, 1e-12
    NEAR "and up", x22, EN_VEL+8, 0.1, 1e-12
    WORD "flame burns 5 seconds", x22, EN_FIRE, 100
    ; power V: base 2 + 3
    bl Lclear
    MOB x22, pig, 2.5, 10, 0.5
    NEW arrow, 0.5, 10.5, 0.5
    VEL 3, 0, 0
    mov x0, x19
    mov w1, #5
    mov w2, #0
    mov w3, #0
    mov w4, #0
    mov w5, #0
    mov w6, #1
    bl _proj_set_arrow
    TICK
    AMOUNT "power V (hand)", 15.0
    ; piercing I goes through two
    bl Lclear
    MOB x22, pig, 2.5, 10, 0.5
    MOB x23, pig, 5.0, 10, 0.5
    MOB x24, pig, 7.5, 10, 0.5
    NEW arrow, 0.5, 10.5, 0.5
    VEL 3, 0, 0
    mov w9, #1
    str w9, [x19, #PJ_PIERCE]
    TICK
    GONE "goes on after the first", x19, 0
    TICK 6
    HURTS "piercing I hits two", 2
    GONE "and ends at the third", x19, 1
    ; refused: back at a tenth of the speed, turned by 170 to 190
    bl Lclear
    ADR x9, _stub_refuse
    mov w10, #1
    str w10, [x9]
    MOB x22, pig, 2.5, 10, 0.5
    NEW arrow, 0.5, 10.5, 0.5
    VEL 3, 0, 0
    mov w9, #2000
    str w9, [x19, #EN_FIRE]
    TICK
    NEAR "bounces off", x19, EN_VEL, -0.2970000028610229, 1e-12
    WORD "refused, so no fire", x22, EN_FIRE, 0
    GONE "still flying", x19, 0
    ; its owner once it has left them
    bl Lclear
    MOB x21, zombie, 0.5, 10, 0.5
    ldr w23, [x21, #EN_ID]
    NEW arrow, 0.5, 11, 0.5, w23
    VEL 0, 1, 0
    TICK 2
    HURTS "not the owner on the way out", 0
    TICK 50
    HURTS "the owner when it comes down", 1
    ; the player as a target
    bl Lclear
    PT 2.5, 10, 0.5
    bl Lplayer_at
    ADR x9, _stub_vit
    str wzr, [x9]
    NEW arrow, 0.5, 10.5, 0.5
    VEL 3, 0, 0
    TICK
    ADR x9, _stub_vit
    ldr w10, [x9]
    ldr s0, [x9, #8]
    fmov s1, #6.0
    fcmp s0, s1
    ccmp w10, #1, #0, eq
    cset x0, eq
    CHECK "hits the player for 6", x10
    ; trident: 8, then it falls back
    bl Lclear
    MOB x22, pig, 2.5, 10, 0.5
    MOB x21, zombie, -4.5, 10, 0.5
    ldr w23, [x21, #EN_ID]
    NEW trident, 0.5, 10.5, 0.5, w23
    VEL 3, 0, 0
    mov w9, #3
    str w9, [x19, #PJ_PUNCH]
    TICK
    AMOUNT "trident 8", 8.0
    DTYPE "type trident", trident
    NEAR "trident keeps a hundredth", x19, EN_VEL, -0.029700000286102296, 1e-12
    TICK 30
    ldr w9, [x19, #PJ_FLAGS]
    ubfx w0, w9, #8, #1
    CHECK "loyalty brings it back", x9
    NEAR "to its owner", x19, EN_POS, -4.5, 2.5
    HURTS "without another hit", 1
    LEAVE

; ---- thrown things
Lt_thrown:
    ENTER
    bl Lclear
    MOB x22, blaze, 2.5, 10, 0.5
    NEW snowball, 0.5, 10.5, 0.5
    VEL 3, 0, 0
    TICK
    AMOUNT "snowball on a blaze", 3.0
    DTYPE "type thrown", thrown
    GONE "breaks", x19, 1
    MOB x23, pig, 2.5, 20, 0.5
    NEW snowball, 0.5, 20.5, 0.5
    VEL 3, 0, 0
    TICK
    HURTS "snowball on a pig still hurts", 2
    ADR x9, _stub_last
    ldr w9, [x9, #20]
    cmp w9, #0
    cset x0, eq
    CHECK "by 0", x9
    ; eggs: 300 seeds against java.util.Random
    mov w24, #0
    mov w25, #0
1:  bl Lclear
    FILL Lstone, -1, 5, -1, 1, 5, 1
    NEW egg, 0.5, 6.5, 0.5
    VEL 0, -2, 0
    MOV64 x1, 7919000033
    mul x1, x1, x24
    add x0, x19, #EN_RNG
    bl _lr_seed
    TICK
    ADR x9, _stub_count
    ldr w9, [x9]
    sub w9, w9, #1
    add w25, w25, w9
    cbz w9, 2f
    ldr w9, [x19, #(EN_SIZE+EN_FLAGS)]
    ubfx w0, w9, #7, #1
    CHECK "chicks are babies", x24
2:  add w24, w24, #1
    cmp w24, #300
    b.lo 1b
    cmp w25, #38
    cset x0, eq
    CHECK "chicks of 300 eggs (model)", x25
    ; pearl
    bl Lclear
    FILL Lstone, 5, 8, -2, 6, 12, 3
    MOB x21, zombie, -4.5, 10, 0.5
    ldr w23, [x21, #EN_ID]
    NEW ender_pearl, 3.5, 10.5, 0.5, w23
    VEL 3, 0, 0
    TICK
    BITS "pearl takes its owner to where it was", x21, EN_POS, 0x400c000000000000
    BITS "at its height", x21, EN_POS+8, 0x4025000000000000
    AMOUNT "for 5", 5.0
    DTYPE "type ender_pearl", ender_pearl
    ; experience: 3 to 11 each
    bl Lclear
    FILL Lstone, -1, 5, -1, 1, 5, 1
    ADR x9, Lph
    adr x10, Lh_xp
    str x10, [x9, #24]
    mov w24, #100
3:  NEW experience_bottle, 0.5, 6.5, 0.5
    VEL 0, -2, 0
    TICK
    subs w24, w24, #1
    b.ne 3b
    ADR x9, Lxpsum
    ldp w9, w10, [x9]
    cmp w10, #100
    mov w11, #600
    ccmp w9, w11, #0, eq
    mov w11, #800
    ccmp w9, w11, #2, hs
    cset x0, ls
    CHECK "100 bottles give about 700", x9
    LEAVE

; ---- fireballs, skulls, charges
Lt_fire:
    ENTER
    bl Lclear
    FILL Lstone, 5, 8, -2, 6, 12, 3
    MOB x21, blaze, -8.5, 10, 0.5
    ldr w23, [x21, #EN_ID]
    MOB x22, pig, 2.5, 10, 0.5
    NEW small_fireball, 0.5, 10.4, 0.5, w23
    VEL 2, 0, 0
    TICK
    AMOUNT "small fireball", 5.0
    DTYPE "type fireball", fireball
    WORD "burns 5 seconds", x22, EN_FIRE, 100
    GONE "small fireball is gone", x19, 1
    str wzr, [x22, #EN_FIRE]
    ADR x9, _stub_refuse
    mov w10, #1
    str w10, [x9]
    NEW small_fireball, 0.5, 10.4, 0.5
    VEL 2, 0, 0
    TICK
    WORD "refused: no fire", x22, EN_FIRE, 0
    DTYPE "without an owner", unattributed_fireball
    ADR x9, _stub_refuse
    str wzr, [x9]
    ; sets the block in front alight
    NEW small_fireball, 4.5, 8.5, 0.5
    VEL 0, 0, 0
    FILL Lstone, 4, 7, 0, 4, 7, 0
    VEL 2, 0, 0
    TICK
    mov x0, x20
    mov w1, #4
    mov w2, #8
    mov w3, #0
    bl _lvl_get
    bl _st_rec
    ldrh w21, [x0, #ST_BLOCK]
    CSTR x0, "minecraft:fire"
    bl _blk_find
    cmp w0, w21
    cset x0, eq
    CHECK "fire before the wall", x21
    ; large fireball: 6, and a hole
    bl Lclear
    FILL Ldirt, 5, 8, -2, 6, 12, 3
    NEW fireball, 3.5, 10.5, 0.5
    VEL 2, 0, 0
    TICK
    mov x0, x20
    mov w1, #5
    mov w2, #10
    mov w3, #0
    bl _lvl_get
    cmp w0, #0
    cset x0, eq
    CHECK "fireball breaks dirt at its face", xzr
    MOB x22, pig, 2.5, 30, 0.5
    NEW fireball, 0.5, 30.5, 0.5
    VEL 2, 0, 0
    ADR x9, _stub_refuse
    mov w10, #1
    str w10, [x9]
    TICK
    GONE "fireball is gone", x19, 1
    ; skull: 5 magic without an owner, wither on normal
    bl Lclear
    mov w9, #2
    str w9, [x20, #LVL_DIFFICULTY]
    MOB x21, wither, -20, 30, 0.5
    ldr w23, [x21, #EN_ID]
    MOB x22, pig, 2.5, 30, 0.5
    MOV32 w9, 0x447a0000
    stp w9, w9, [x22, #EN_HEALTH]
    NEW wither_skull, 0.5, 30.4, 0.5, w23
    VEL 2, 0, 0
    TICK
    ADR x9, _stub_effs
    ldr w10, [x9]
    ldp w11, w12, [x9, #20]
    cmp w10, #1
    ccmp w11, #1, #0, eq
    mov w13, #200
    ccmp w12, w13, #0, eq
    cset x0, eq
    CHECK "wither II for 200", x12
    ; wind charge: 1, no blocks
    bl Lclear
    FILL Lstone, 5, 8, -2, 6, 12, 3
    NEW wind_charge, 3.5, 10.5, 0.5
    VEL 2, 0, 0
    TICK
    GONE "wind charge bursts", x19, 1
    mov x0, x20
    mov w1, #5
    mov w2, #10
    mov w3, #0
    bl _lvl_get
    cmp w0, #0
    cset x0, ne
    CHECK "and leaves stone alone", xzr
    ; sent back by a blow
    bl Lclear
    PT 0.5, 10, 0.5
    bl Lplayer_at
    ADR x9, Lxp
    MOV32 w10, 0x42b40000               ; yaw 90: -x
    str w10, [x9, #84]
    str wzr, [x9, #88]
    NEW fireball, 5.5, 11, 0.5
    VEL -0.5, 0, 0
    mov x0, x19
    mov w1, #0
    fmov s0, #1.0
    mov x2, #1
    CKCALL _proj_hurt
    cmp w0, #1
    cset x0, eq
    CHECK "a fireball can be struck", xzr
    NEAR "and flies where the player looks", x19, EN_VEL, -1.0, 1e-6
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    ldr w10, [x19, #EN_OWNER]
    cmp w9, w10
    cset x0, eq
    CHECK "as theirs", x10
    LEAVE

; ---- potions and clouds
Lt_potion:
    ENTER
    bl Lclear
    FILL Lstone, -8, 9, -8, 8, 9, 8
    ADR x9, Lph
    adr x10, Lh_effects
    str x10, [x9, #8]
    CSTR x0, "minecraft:instant_damage"
    bl _eff_find
    ADR x9, Leff
    stp w0, wzr, [x9]
    mov w10, #1
    stp w10, wzr, [x9, #8]
    ; gap 2.5 - 0.45 - 0.625 = 1.425: strength 0.64375, 6 * 0.64375 + 0.5 = 4.36
    MOB x22, pig, 2.5, 10, 0.5
    MOB x23, zombie, -2.5, 10, 0.5
    MOB x24, pig, 6.5, 10, 0.5
    MOV32 w9, 0x41200000
    MOV32 w10, 0x41a00000
    stp w9, w10, [x23, #EN_HEALTH]
    NEW splash_potion, 0.5, 10.5, 0.5
    VEL 0, -1, 0
    TICK
    GONE "splash breaks", x19, 1
    HURTS "one is harmed, one healed, one too far", 1
    AMOUNT "strength by distance (hand)", 4.0
    DTYPE "type indirect_magic", indirect_magic
    ; the zombie is 0.6 wide: gap 0.375 + 2.2 = 2.575, strength 0.35625; harm heals the undead with the
    ; healing base 4: 1.425 + 0.5 = 1.9 -> 1
    FNEAR "harming heals a zombie by 1 (hand)", x23, EN_HEALTH, 11.0, 0
    ; timed: 3600 * 0.64375 + 0.5 = 2318, a hair less because 0.9 as a float is under 0.9
    ldr w9, [x24, #EN_FLAGS]
    orr w9, w9, #EF2_REMOVED
    str w9, [x24, #EN_FLAGS]
    ldr w9, [x23, #EN_FLAGS]
    orr w9, w9, #EF2_REMOVED
    str w9, [x23, #EN_FLAGS]
    CSTR x0, "minecraft:speed"
    bl _eff_find
    ADR x9, Leff
    stp w0, wzr, [x9]
    mov w10, #3600
    stp w10, wzr, [x9, #8]
    NEW splash_potion, 0.5, 10.5, 0.5
    VEL 0, -1, 0
    TICK
    ADR x9, _stub_effs
    WORD "timed effect (hand)", x9, 24, 2317
    ; lingering: a cloud of radius 3
    ADR x9, _stub_effs
    str wzr, [x9]
    NEW lingering_potion, 0.5, 10.5, 0.5
    VEL 0, -1, 0
    TICK
    add x19, x19, #EN_SIZE              ; the next record
    CSTR x0, "minecraft:area_effect_cloud"
    bl _ent_find
    ldr w9, [x19, #EN_TYPE]
    cmp w0, w9
    cset x0, eq
    CHECK "a cloud", x9
    FNEAR "radius 3", x19, PC_RADIUS, 3.0, 0
    FNEAR "6 wide", x19, EN_WIDTH, 6.0, 0
    TICK 9
    FNEAR "waits", x19, PC_RADIUS, 3.0, 0
    ADR x9, _stub_effs
    WORD "nobody yet", x9, 0, 0
    ; what is seen of it: nothing in another dimension, then the colour of Lh_effects over the disc
    ADR x9, Lpuffs
    WORD "not seen from elsewhere", x9, 0, 0
    ADR x9, Lcolour
    ldr w10, =0xff336699
    str w10, [x9]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ADR x9, Lpuffat
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ADR x9, Lpuffs
    fmov s0, #9.0
    str s0, [x9, #12]
    ADR x9, _ent_g
    str x20, [x9, #264]                 ; G_PLEVEL
    TICK 1
    ADR x9, Lpuffs
    WORD "one puff per square block", x9, 0, 29     ; ceil(pi * 3 * 3)
    ADR x9, Lpuffs
    WORD "all in the potion's colour, still, in the disc", x9, 4, 29
    ADR x9, _ent_g
    str xzr, [x9, #264]
    ADR x9, _stub_effs
    WORD "tick 10 works", x9, 0, 1
    ADR x9, _stub_effs
    WORD "a quarter of the time", x9, 24, 900
    FNEAR "loses half a block", x19, PC_RADIUS, 2.495, 1e-6
    TICK 19
    ADR x9, _stub_effs
    WORD "not again within 20 ticks", x9, 0, 1
    TICK 1
    ADR x9, _stub_effs
    WORD "then again", x9, 0, 2
    ; alone it shrinks away (model: tick 509)
    ldr w9, [x22, #EN_FLAGS]
    orr w9, w9, #EF2_REMOVED
    str w9, [x22, #EN_FLAGS]
    ADR x0, Lsk
    mov x2, x0
    mov w1, #0
    PT 0.5, 30, 0.5
    mov x0, x20
    CKCALL _cloud_spawn
    mov x19, x0
    ; while it waits: two puffs close to the middle in every other tick, half of them white
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ADR x9, Lpuffat
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ADR x9, Lpuffs
    stp xzr, xzr, [x9]
    ldr s0, =0x3d23d70b                 ; 0.2 * 0.2 and a bit
    str s0, [x9, #12]
    ADR x9, _ent_g
    str x20, [x9, #264]
    mov w9, #1000
    str w9, [x19, #PC_WAIT]
    TICK 100
    str wzr, [x19, #EN_AGE]             ; and back to a new one
    mov w9, #10
    str w9, [x19, #PC_WAIT]
    ADR x9, _ent_g
    str xzr, [x9, #264]
    ADR x9, Lcolour
    str wzr, [x9]
    ADR x9, Lpuffs
    ldp w23, w24, [x9]
    ldr w25, [x9, #8]
    sub w9, w23, #60                    ; two in every other tick: about 100
    cmp w9, #80
    cset w0, ls
    tst w23, #1
    csel w0, w0, wzr, eq
    CHECK "a waiting cloud puffs in every other tick", x23
    cmp w24, #20
    ccmp w25, #20, #0, ge
    cset w0, ge
    CHECK "in its colour and in white", x24
    add w9, w24, w25
    cmp w9, w23
    cset w0, eq
    CHECK "all still and close to the middle", x9
    TICK 508
    GONE "cloud at 508 (model)", x19, 0
    TICK
    GONE "cloud at 509 (model)", x19, 1
    ; water
    bl Lclear
    FILL Lstone, -8, 9, -8, 8, 9, 8
    ADR x9, Lph
    adr x10, Lh_water
    str x10, [x9, #8]
    MOB x22, pig, 2.5, 10, 0.5
    MOB x23, enderman, -2.5, 10, 0.5
    mov w9, #80
    str w9, [x22, #EN_FIRE]
    NEW splash_potion, 0.5, 10.5, 0.5
    VEL 0, -1, 0
    TICK
    HURTS "water hurts the enderman only", 1
    AMOUNT "by 1", 1.0
    WORD "and puts out the pig", x22, EN_FIRE, 0
    LEAVE

; ---- bullets, rockets, spit
Lt_other:
    ENTER
    bl Lclear
    ; horizon: east of it a block to stand on, so it turns up
    MOB x22, pig, 20.5, 40, 0.5
    NEW shulker_bullet, 0.5, 30.5, 0.5
    ldr w9, [x22, #EN_ID]
    mov w10, #5
    stp w9, w10, [sp, #-16]!
    str w9, [x19, #PB_TARGET]
    str w10, [x19, #PB_DIR]
    add sp, sp, #16
    mov w9, #30
    str w9, [x19, #PB_STEPS]
    PT 0.15, 0, 0
    str d0, [x19, #PB_DELTA]
    str d1, [x19, #PB_DELTA+8]
    str d2, [x19, #PB_DELTA+16]
    TICK
    WORD "bullet keeps its way in free air (horizon)", x19, PB_DIR, 5
    WORD "steps", x19, PB_STEPS, 29
    NEAR "bullet speeds up: 0.15 * 1.025 * 0.2", x19, EN_VEL, 0.03075, 1e-15
    FILL Lstone, 1, 30, 0, 1, 30, 0
    TICK
    ldr w9, [x19, #PB_DIR]
    cmp w9, #1
    cset x0, eq
    CHECK "bullet turns up before a block (horizon)", x9
    ; it finds its target
    bl Lclear
    MOB x22, pig, 8.5, 36, 4.5
    NEW shulker_bullet, 0.5, 30.5, 0.5
    mov x0, x19
    ldr w1, [x22, #EN_ID]
    mov w2, #-1
    CKCALL _proj_bullet
    mov w24, #600
1:  mov x0, x19
    CKCALL _proj_tick
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 2f
    subs w24, w24, #1
    b.ne 1b
2:  HURTS "bullet arrives", 1
    AMOUNT "for 4", 4.0
    ADR x9, _stub_effs
    WORD "levitation for 10 seconds", x9, 24, 200
    ; rocket
    bl Lclear
    NEW firework_rocket, 0.5, 20, 0.5
    mov x0, x19
    mov w1, #2
    mov w2, #1
    mov w3, #0
    CKCALL _proj_rocket
    WORD "rocket lifetime (model)", x19, PR_LIFETIME, 40
    TICK 10
    BITS "rocket path x (model)", x19, EN_POS, 0x3fe08cf260637148
    BITS "rocket path y (model)", x19, EN_POS+8, 0x4036b33333333333
    BITS "rocket path vy (model)", x19, EN_VEL+8, 0x3fdccccccccccccb
    TICK 30
    GONE "flies its time", x19, 0
    ; a pig 4 blocks away: (5 + 2) * sqrt((5 - 4) / 5) = 3.13
    ldr d1, [x19, #EN_POS+8]
    MOB x22, pig, 0, 0, 0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr d3, [x19, #EN_VEL]
    ldr d4, [x19, #EN_VEL+8]
    ldr d5, [x19, #EN_VEL+16]
    PT_ 1.15, 0.04
    fmul d3, d3, d1
    fmul d5, d5, d1
    fadd d4, d4, d2
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    fmov d6, #4.0
    fadd d0, d0, d6
    stp d0, d1, [x22, #EN_POS]
    str d2, [x22, #EN_POS+16]
    TICK
    GONE "then bursts", x19, 1
    HURTS "rocket hurts", 1
    ADR x9, _stub_last
    FNEAR "less with distance (hand)", x9, 20, 3.1304952, 1e-4
    DTYPE "type fireworks", fireworks
    ; elytra boost (hand): v 0, look (1,0,0): 0.1 + 0.75
    sub sp, sp, #48
    PT 0, 0, 0
    stp d0, d1, [sp]
    str d2, [sp, #16]
    PT 1, 0, 0
    stp d0, d1, [sp, #24]
    str d2, [sp, #40]
    mov x0, sp
    add x1, sp, #24
    CKCALL _proj_boost
    ldr d0, [sp]
    PT_ 0.85, 1e-15
    fsub d0, d0, d1
    fabs d0, d0
    fcmp d0, d2
    cset x0, ls
    add sp, sp, #48
    CHECK "elytra boost (hand)", xzr
    ; spit: only with a llama behind it, not through grass or into water
    bl Lclear
    MOB x21, llama, -8.5, 10, 0.5
    ldr w23, [x21, #EN_ID]
    MOB x22, pig, 2.5, 10, 0.5
    NEW llama_spit, 0.5, 10.5, 0.5, w23
    VEL 2, 0, 0
    TICK
    AMOUNT "spit", 1.0
    DTYPE "type spit", spit
    FILL Lwater, 0, 20, 0, 0, 20, 0
    NEW llama_spit, 0.5, 20.5, 0.5
    VEL 1, 0, 0
    TICK
    GONE "no spit in water", x19, 1
    LEAVE
; ---- what sculk is told (sculk.s has the real _ge_post). Expected: g/mobs/creatures/mod.rs, items/{trident,potions}.rs,
; entities/fireworks.rs, by hand from the numbers next to each
.zerofill __DATA,__bss,Lfeltn,8,3
.zerofill __DATA,__bss,Lfelt,48*16,3     ; w event, w state, x source, x owner, f64[3]
FN _ge_post
    ADR x9, Lfeltn
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    and w10, w10, #15
    ADR x9, Lfelt
    mov w11, #48
    umaddl x9, w10, w11, x9
    stp w1, w4, [x9]
    stp x2, x3, [x9, #8]
    stp d0, d1, [x9, #24]
    str d2, [x9, #40]
    ret
.macro FELTN name, want
    ADR x9, Lfeltn
    ldr w9, [x9]
    cmp w9, #\want
    cset x0, eq
    CHECK "\name", x9
.endm
; the \i-th was \ev by x\src of owner x\own with the state w\st at x, y, z
.macro FELT name, i, ev, src, own, st, x, y, z
    PT \x, \y, \z
    ADR x9, Lfelt+48*\i
    ldp w10, w11, [x9]
    ldp x12, x13, [x9, #8]
    ldp d3, d4, [x9, #24]
    ldr d5, [x9, #40]
    cmp w10, #GE_\ev
    ccmp w11, \st, #0, eq
    ccmp x12, \src, #0, eq
    ccmp x13, \own, #0, eq
    cset w0, eq
    fcmp d0, d3
    cset w12, eq
    and w0, w0, w12
    fcmp d1, d4
    cset w12, eq
    and w0, w0, w12
    fcmp d2, d5
    cset w12, eq
    and w0, w0, w12
    CHECK "\name", x10
.endm
.macro QUIET
    bl Lclear
    ADR x9, Lfeltn
    str wzr, [x9]
.endm
Lt_felt:
    ENTER 32
    mov w25, #-1
    ; an arrow of a creature's, into a wall
    QUIET
    MOB x21, pig, -8.5, 10, 0.5
    ldr w23, [x21, #EN_ID]
    FILL Lstone, 3, 8, -2, 3, 12, 2
    NEW arrow, 0.5, 10.5, 0.5, w23
    VEL 1, 0, 0
    TICK
    FELTN "a shot is heard", 1
    FELT "at the start of its first tick, by who shot it", 0, projectile_shoot, x21, xzr, w25, 0.5, 10.5, 0.5
    TICK 8
    FELTN "once, and its landing", 2
    ldr d3, [x19, #EN_POS+8]
    ADR x9, Lfelt+48
    ldp d0, d1, [x9, #24]
    fmov d2, #3.0
    fcmp d0, d2                         ; the face of the wall, not the arrow, which backs off
    cset w0, eq
    ldp w10, w11, [x9]
    ldp x12, x13, [x9, #8]
    cmp w10, #GE_projectile_land
    ccmp x12, x19, #0, eq
    ccmp x13, x21, #0, eq
    ccmn w11, #1, #0, eq
    cset w1, eq
    and x0, x0, x1
    CHECK "of the arrow itself, where it hit", x10
    ; into a pig, and an armor stand
    QUIET
    MOB x22, pig, 2.5, 10, 0.5
    NEW arrow, 0.5, 10.5, 0.5
    VEL 3, 0, 0
    TICK
    FELTN "an arrow in a pig is heard", 2
    HURTS "and hurts it", 1
    QUIET
    MOB x22, armor_stand, 2.5, 10, 0.5
    NEW arrow, 0.5, 10.5, 0.5
    VEL 3, 0, 0
    TICK
    FELTN "in an armor stand it is not", 1
    ; a bottle: the block's middle
    QUIET
    FILL Lstone, 3, 8, -2, 3, 12, 2
    NEW experience_bottle, 2.5, 10.25, 0.75
    VEL 1, 0, 0
    TICK
    FELTN "a bottle", 2
    FELT "is heard in the middle of the block", 1, projectile_land, x19, xzr, w25, 3.5, 10.5, 0.5
    ; a snowball: where it hits
    QUIET
    FILL Lstone, 3, 8, -2, 3, 12, 2
    NEW snowball, 2.5, 10.25, 0.75
    VEL 1, 0, 0
    TICK
    ADR x9, Lfelt+48                    ; at the wall's face, a little lower than it flew off
    ldp d0, d1, [x9, #24]
    fmov d2, #3.0
    fcmp d0, d2
    cset w0, eq
    PT 10.2, 10.25, 0
    ldr d3, [x9, #8]                    ; (PT leaves x9 at its numbers)
    ADR x9, Lfelt+48
    ldr d4, [x9, #32]
    fcmp d4, d0
    cset w10, gt
    and w0, w0, w10
    fcmp d4, d3
    cset w10, lt
    and w0, w0, w10
    ldr w10, [x9]
    cmp w10, #GE_projectile_land
    cset w9, eq
    and w0, w0, w9
    CHECK "a snowball where it hits", x10
    ; a wind charge
    QUIET
    FILL Lstone, 3, 8, -2, 3, 12, 2
    NEW wind_charge, 2.5, 10.25, 0.75
    VEL 1, 0, 0
    TICK
    GONE "a wind charge bursts", x19, 1
    ADR x9, Lfelt+48
    ldr w9, [x9]
    ADR x10, Lfeltn
    ldr w10, [x10]
    cmp w10, #1
    ccmp w9, #GE_projectile_land, #4, ne
    cset x0, eq
    cmp w10, #1
    csinc x0, x0, xzr, ne
    CHECK "its landing is not heard", x10
    ; a rocket without stars pushes against dirt
    QUIET
    ADR x9, Ldirt
    ldr w26, [x9]
    FILL Ldirt, 0, 12, 0, 0, 12, 0
    NEW firework_rocket, 0.5, 11.5, 0.5
    mov w9, #20
    str w9, [x19, #PR_LIFETIME]
    VEL 0, 0.75, 0
    TICK
    FELTN "a rocket at a block", 2
    FELT "gives the block's state along", 1, projectile_land, x19, xzr, w26, 0.5, 12.5, 0.5
    ; one without a target goes off
    QUIET
    NEW firework_rocket, 0.5, 11.5, 0.5
    str wzr, [x19, #PR_LIFETIME]
    TICK
    FELTN "a rocket goes off", 2
    ADR x9, Lfelt+48
    ldr w9, [x9]
    cmp w9, #GE_explode
    cset x0, eq
    CHECK "which is an explosion", x9
    ; a bullet struck down
    QUIET
    NEW shulker_bullet, 0.5, 11.5, 0.5
    mov x0, x19
    mov w1, #0
    fmov s0, #1.0
    mov x2, #0
    CKCALL _proj_hurt
    FELTN "a bullet struck down", 1
    FELT "was hurt", 0, entity_damage, x19, xzr, w25, 0.5, 11.5, 0.5
    ; a cloud makes no shot
    QUIET
    NEW area_effect_cloud, 0.5, 11.5, 0.5
    TICK 2
    FELTN "a cloud is not shot", 0
    LEAVE
.ltorg
