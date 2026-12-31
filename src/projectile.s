; Projectiles: arrows, tridents, everything thrown, fireballs, wither skulls, wind charges, shulker bullets,
; llama spit, firework rockets, and the clouds lingering potions leave.
; Follows Horizon's horizon-client/src/{arrows,projectiles}.rs, horizon-client/src/game/items/{potions,trident}.rs,
; horizon-client/src/game/entities/fireworks.rs, horizon-gameplay/src/{trident,fireworks}.rs and
; horizon-core/src/geometry/trig.rs. The blasts themselves are in explode.s.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "advance.inc"
.include "rules.inc"
.comm _ent_g,272,6                  ; entity.s
.set G_PLEVEL, 264                  ; there: the level the player is in
.comm _sv_dead,4,2                  ; survive.s: 1 from the player's death to the new life
.include "ge.inc"

; ---------------------------------------------------------------- interface
; State of a projectile in EN_EXTRA. EN_OWNER is the shooter, EN_STACK the item it came from, EN_FIRE its fire.
.set PJ_FLAGS, EN_EXTRA+0
.set PJ_SHAKE, EN_EXTRA+4       ; i32
.set PJ_GROUNDT, EN_EXTRA+8     ; i32 ticks in the ground
.set PJ_LIFE, EN_EXTRA+12       ; i32
.set PJ_BASE, EN_EXTRA+16       ; f64 arrow: base damage; large fireball: blast power
.set PJ_ACCEL, EN_EXTRA+24      ; f64 acceleration of fireballs
.set PJ_PIERCE, EN_EXTRA+32     ; i32
.set PJ_PUNCH, EN_EXTRA+36      ; i32 arrow: Punch level; trident: Loyalty level
.set PJ_NHIT, EN_EXTRA+40       ; i32 entities pierced so far
.set PJ_LAST, EN_EXTRA+44       ; u32 state it stuck in
.set PJ_HIT, EN_EXTRA+48        ; i32[6] their ids
.set PJ_DEFL, EN_EXTRA+72       ; i32 id of what deflected it last
.set PJ_WEAPON, EN_EXTRA+76      ; u16 item the player shot it with, 0 = unknown (itemuse.s). Not saved
.set PJ_KILLED, EN_EXTRA+78      ; u16 which of PJ_HIT it killed, a bit each
.set PJF_GROUND, 1
.set PJF_LEFT, 2                ; has left its owner, may hit them now
.set PJF_CRIT, 4
.set PJF_DEALT, 8               ; trident that hit something
.set PJF_TICKED, 16             ; first tick is over
.set PJF_TIPPED, 32             ; EN_STACK's potion works on a hit
.set PJF_SPECTRAL, 64
.set PJF_DANGEROUS, 128         ; blue wither skull
.set PJF_NOPHYS, 256            ; loyal trident on its way back
.set PJF_ANGLED, 512            ; rocket shot from a crossbow
.set PJF_BREATH, 1024           ; cloud of dragon's breath
.set PJF_WEAK, 2048             ; the one a sitting dragon breathes: Instant Damage I
; EN_PICKUP of an arrow or trident
.set PK_NO, 0
.set PK_YES, 1
.set PK_CREATIVE, 2
; EN_DATA0 by kind. Arrow: one EI effect (id + 1, amplifier, ticks, flags).
.set PB_TARGET, EN_DATA0+0      ; shulker bullet: i32 entity id
.set PB_DIR, EN_DATA0+4         ; i32 face or -1
.set PB_STEPS, EN_DATA0+8       ; i32
.set PB_DELTA, EN_DATA0+16      ; f64[3]
.set PR_LIFE, EN_DATA0+0        ; rocket: i32 ticks flown
.set PR_LIFETIME, EN_DATA0+4
.set PR_STARS, EN_DATA0+8       ; i32 number of explosions
.set PR_HOLDER, EN_DATA0+12     ; i32 id of who it is tied to, 0 = flies alone
.set PC_RADIUS, EN_DATA0+0      ; cloud: f32
.set PC_WAIT, EN_DATA0+4        ; i32
.set PC_DURATION, EN_DATA0+8    ; i32
.set PC_PERTICK, EN_DATA0+12    ; f32
.set PC_ONUSE, EN_DATA0+16      ; f32
.set PC_REAPPLY, EN_DATA0+20    ; i32
.set PC_SCALE, EN_DATA0+24      ; f32 of the effects' durations

; PH: what the game does for a projectile. Any function may be 0. A target is an EN*, or 1 for the local player.
.set PH_CTX, 0
.set PH_EFFECTS, 8          ; fn(ctx, const SK*, EI out[16]) -> w0 count or -1 for a water bottle, w1 colour
.set PH_SPARE, 16
.set PH_XP, 24              ; fn(ctx, w1 amount, LVL*, d0 x, d1 y, d2 z): experience orbs
.set PH_TELEPORT, 32        ; fn(ctx, target, EN *pearl, d0 x, d1 y, d2 z)
.set PH_BLOCKHIT, 40        ; fn(ctx, EN*, const RH*): target block, bell, candles, campfires, decorated pots
.set PH_DOUSE, 48           ; fn(ctx, EN*, w2 x, w3 y, w4 z): a water bottle reaches this block
.set PH_HATCH, 56           ; fn(ctx, EN *chick, EN *egg)
.set PH_DEFLECT, 64         ; fn(ctx, target, EN*) -> 1 when the target turns projectiles back (breeze)
.set PH_KBRES, 72           ; fn(ctx, target) -> d0 knockback resistance
.set PH_FX, 80              ; fn(ctx, EN*, w2 FX_ id): particles of a break
.set PH_SIZE, 88
.set FX_BREAK, 0
.set FX_ROCKET, 1

; PS: a shooter. EN shooters fill it from their record with _proj_shooter.
.set PS_EYE, 0              ; f64[3]
.set PS_VEL, 24             ; f64[3]
.set PS_PITCH, 48           ; f32
.set PS_YAW, 52
.set PS_ID, 56              ; i32 network id
.set PS_GROUND, 60          ; u32
.set PS_SIZE, 64

; from explode.s
.set XC_PLAYER, 32
.set XP_POS, 0
.set XP_WIDTH, 24
.set XP_HEIGHT, 28
.set XP_EYE, 32
.set XP_FLAGS, 36
.set XP_VT, 40
.set XP_PUSH, 48
.set XP_YAW, 84
.set XP_PITCH, 88
.set RH_LOC, 0
.set RH_POS, 24
.set RH_FACE, 36
.set RH_STATE, 44
.set XK_WITHER_SKULL, 7
.set XK_WITHER_SKULL_BLUE, 8
.set XK_FIREBALL, 9
.set XK_WIND, 10
.set XK_BREEZE_WIND, 11
.set XR_GRIEF, 1
.set XR_NOMONSTERS, 32
; from hostile.s
.set HA_POS, 0
.set HA_DIR, 24
.set HA_SPEED, 48
.set HA_BASE, 56
.set HA_EFFECT, 72
.set HA_FIRE, 80
.set HA_KIND, 84
.set HA_ITEM, 88

; ---------------------------------------------------------------- kinds
.set K_ARROW, 0
.set K_SPECTRAL, 1
.set K_TRIDENT, 2
.set K_SNOWBALL, 3
.set K_ICEBALL, 4
.set K_EGG, 5
.set K_PEARL, 6
.set K_XPBOTTLE, 7
.set K_SPLASH, 8
.set K_LINGER, 9
.set K_SPIT, 10
.set K_SMALLFB, 11
.set K_LARGEFB, 12
.set K_DRAGONFB, 13
.set K_SKULL, 14
.set K_WIND, 15
.set K_BREEZEWIND, 16
.set K_BULLET, 17
.set K_ROCKET, 18
.set K_CLOUD, 19
.set K_COUNT, 20

.set KT_NAME, 0
.set KT_GRAV, 8             ; f64
.set KT_AIR, 16             ; f32 what is left of the speed each tick
.set KT_WATER, 20
.set KT_TYPE, 24            ; entity type id
.set KT_SIZE, 32
.macro KIND k, name, grav, air, water
    .section __TEXT,__cstring,cstring_literals
Lkn\k: .asciz "minecraft:\name"
    .data
    .quad Lkn\k
    .double \grav
    .float \air, \water
    .long -1, 0
.endm
.data
.p2align 3
Lkt:
    KIND 0,  "arrow",               0.05, 0.99, 0.6     ; arrows.rs
    KIND 1,  "spectral_arrow",      0.05, 0.99, 0.6
    KIND 2,  "trident",             0.05, 0.99, 0.99
    KIND 3,  "snowball",            0.03, 0.99, 0.8     ; projectiles.rs
    KIND 4,  "ice_ball",            0.03, 0.99, 0.8
    KIND 5,  "egg",                 0.03, 0.99, 0.8
    KIND 6,  "ender_pearl",         0.03, 0.99, 0.8
    KIND 7,  "experience_bottle",   0.07, 0.99, 0.8
    KIND 8,  "splash_potion",       0.05, 0.99, 0.8
    KIND 9,  "lingering_potion",    0.05, 0.99, 0.8
    KIND 10, "llama_spit",          0.06, 0.99, 0.99
    KIND 11, "small_fireball",      0.0,  0.95, 0.8
    KIND 12, "fireball",            0.0,  0.95, 0.8
    KIND 13, "dragon_fireball",     0.0,  0.95, 0.8
    KIND 14, "wither_skull",        0.0,  0.95, 0.8
    KIND 15, "wind_charge",         0.0,  1.0,  1.0
    KIND 16, "breeze_wind_charge",  0.0,  1.0,  1.0
    KIND 17, "shulker_bullet",      0.04, 1.0,  1.0
    KIND 18, "firework_rocket",     0.0,  1.0,  1.0
    KIND 19, "area_effect_cloud",   0.0,  1.0,  1.0
.globl _proj_hooks
_proj_hooks: .quad Lno_hooks            ; PH*

.zerofill __DATA,__bss,Lno_hooks,PH_SIZE,3
.zerofill __DATA,__bss,Lready,8,3
.zerofill __DATA,__bss,Lasin_t,257*8,3
.zerofill __DATA,__bss,Lcos_t,257*8,3
.zerofill __DATA,__bss,Lbytype,1024,3       ; entity type -> kind + 1
.zerofill __DATA,__bss,Lpickable,1024,3     ; entity type -> 1: not alive but can be shot
.set VICTIMS, 512
.zerofill __DATA,__bss,Lvictims,VICTIMS*16,3 ; clouds: i32 cloud id, i32 victim id, i32 until (cloud age)
.zerofill __DATA,__bss,Lid,256,3
.set D_ARROW, 0             ; damage types
.set D_TRIDENT, 4
.set D_THROWN, 8
.set D_IMAGIC, 12
.set D_MAGIC, 16
.set D_FIREBALL, 20
.set D_UFIREBALL, 24
.set D_MOBPROJ, 28
.set D_SPIT, 32
.set D_WIND, 36
.set D_SKULL, 40
.set D_FIREWORKS, 44
.set D_PEARL, 48
.set S_ARROWHIT, 52         ; sounds
.set S_TRIDENTHIT, 56
.set S_TRIDENTGROUND, 60
.set S_TRIDENTRETURN, 64
.set S_BULLETHIT, 68
.set S_BULLETHURT, 72
.set S_LAUNCH, 76
.set S_TELEPORT, 80
.set T_ENDERMAN, 84         ; entity types
.set T_BLAZE, 88
.set T_CHICKEN, 92
.set T_ENDERMITE, 96
.set T_CRYSTAL, 100
.set E_HEAL, 104            ; effects
.set E_HARM, 108
.set E_SATURATION, 112
.set E_WITHER, 116
.set E_LEVITATION, 120
.set E_GLOWING, 124
.set B_TNT, 128             ; block
.set I_ARROW, 132           ; item
.set G_UNDEAD, 136          ; entity tags: inverted_healing_and_harm, sensitive to water
.set T_STRIDER, 140
.set T_SNOWGOLEM, 144
.set S_ICEBREAK, 148         ; sound
.set T_ARMORSTAND, 152

.section __TEXT,__const
    .p2align 3
Lspread:    .double 0.0172275
Lnormmin:   .double 9.999999747378752e-6
Lbias:      .quad 4805340802404319232       ; Mth.FRAC_BIAS
Linvsqrt:   .quad 6910469410427058090
Lsixth:     .double 0.16666666666666666
Lpio2:      .double 1.5707963267948966
Lpi:        .double 3.141592653589793
Lintmax:    .double 2147483647.0
Lm7:        .double 1.0e-7
Lm6:        .double 1.0e-6
Lm9:        .double 1.0e-9
Lsix_c:     .double 0.06
Ltenth:     .double 0.1
Lmtenth:    .double -0.1
Lp6d:       .double 0.6
Lm001:      .double -0.01           ; -0.02 * 0.5, both exact halvings
Lp015:      .double 0.015
Lp05:       .double 0.05
Lp95:       .double 0.95
Lp02:       .double 0.2
L1025:      .double 1.025
Lp15:       .double 0.15
L115:       .double 1.15
Lp04:       .double 0.04
Lrocketdev: .double 0.002297
Lmobdev:    .double 0.57425
; fdlibm e_asin.c (trig.rs fdlibm_asin)
Lpio2hi:    .double 1.57079632679489655800e+00
Lpio2lo:    .double 6.12323399573676603587e-17
Lpio4hi:    .double 7.85398163397448278999e-01
Lps:        .double 1.66666666666666657415e-01, -3.25565818622400915405e-01, 2.01212532134862925881e-01
            .double -4.00555345006794114027e-02, 7.91534994289814532176e-04, 3.47933107596021167570e-05
Lqs:        .double -2.40339491173441421878e+00, 2.02094576023350569471e+00, -6.88283971605453293030e-01
            .double 7.70381505559019352791e-02
; Entries of cos(asin(i / 256)) where macOS cos may differ from Horizon's table (build/fixtures2, atan2).
Lcosfix:    .quad 61, 0x3fef140a0a086af0, 70, 0x3feec7cd0f2b5ae0, 125, 0x3febed0bdee7064e, 127, 0x3febc8dbfdbfda89
            .quad 141, 0x3feab5732734fa48, 170, 0x3fe7ecf874b086e0, 175, 0x3fe75b090e40447b, 181, 0x3fe6a13cc8a9b947
            .quad 182, 0x3fe681110a985d4e, 186, 0x3fe5fcb9f031317a, 205, 0x3fe32aa7b2d3fd90
.set NCOSFIX, 11
Lrad2deg:   .long 0x42652ee0                ; f32 180 / PI
Ldeg2rad:   .long 0x3c8efa35
F_p2:       .float 0.2
F_20:       .float 20.0
F_p3:       .float 0.3
F_170:      .float 170.0
F_1p2:      .float 1.2
F_p9:       .float 0.9
F_180:      .float 180.0
F_360:      .float 360.0
F_p99:      .float 0.99
F_p05:      .float 0.05
F_p15:      .float 0.15
F_1p3:      .float 1.3
F_pi:       .float 3.14159274
F_tau:      .float 6.28318548
F_p4:       .float 0.4
F_p8:       .float 0.8
F_p1:       .float 0.1
F_p73:      .float 0.73
F_90:       .float 90.0
F_eighth:   .float 0.125
; the six faces in contract order
Lfaces:     .byte 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0
.text

.macro LD d, label
    adrp x9, \label@PAGE
    ldr \d, [x9, \label@PAGEOFF]
.endm
.macro SUB n=0
    stp x29, x30, [sp, #-(16+\n)]!
    mov x29, sp
.endm
.macro RETSUB n=0
    ldp x29, x30, [sp], #(16+\n)
    ret
.endm
; w\r = id kept at \at
.macro ID r, at
    adrp x\r, Lid@PAGE
    add x\r, x\r, Lid@PAGEOFF
    ldr w\r, [x\r, #\at]
.endm
; x9 = hook at \at, x0 = its context; branches to \no without one
.macro HOOK at, no
    ADR x9, _proj_hooks
    ldr x10, [x9]
    ldr x9, [x10, #\at]
    cbz x9, \no
    ldr x0, [x10, #PH_CTX]
.endm
.macro LOADV a, b, c, base, at
    ldp \a, \b, [\base, #\at]
    ldr \c, [\base, #\at+16]
.endm
.macro STOREV a, b, c, base, at
    stp \a, \b, [\base, #\at]
    str \c, [\base, #\at+16]
.endm

; ---------------------------------------------------------------- setup
.macro LOOK fn, name, at
    CSTR x0, "minecraft:\name"
    bl \fn
    str w0, [x19, #\at]
.endm
.macro DMG name, at
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    str w0, [x19, #\at]
.endm

; _proj_init(): ids, tables, and the tick function of every projectile type and of primed TNT with
; _ent_register. Runs once.
FN _proj_init
    ADR x9, Lready
    ldr w10, [x9]
    cbz w10, 1f
    ret
1:  mov w10, #1
    str w10, [x9]
    ENTER
    bl _xpl_init
    ADR x19, Lid
    DMG "arrow", D_ARROW
    DMG "trident", D_TRIDENT
    DMG "thrown", D_THROWN
    DMG "indirect_magic", D_IMAGIC
    DMG "magic", D_MAGIC
    DMG "fireball", D_FIREBALL
    DMG "unattributed_fireball", D_UFIREBALL
    DMG "mob_projectile", D_MOBPROJ
    DMG "spit", D_SPIT
    DMG "wind_charge", D_WIND
    DMG "wither_skull", D_SKULL
    DMG "fireworks", D_FIREWORKS
    DMG "ender_pearl", D_PEARL
    LOOK _snd_find, "entity.arrow.hit", S_ARROWHIT
    LOOK _snd_find, "item.trident.hit", S_TRIDENTHIT
    LOOK _snd_find, "item.trident.hit_ground", S_TRIDENTGROUND
    LOOK _snd_find, "item.trident.return", S_TRIDENTRETURN
    LOOK _snd_find, "entity.shulker_bullet.hit", S_BULLETHIT
    LOOK _snd_find, "entity.shulker_bullet.hurt", S_BULLETHURT
    LOOK _snd_find, "entity.firework_rocket.launch", S_LAUNCH
    LOOK _snd_find, "entity.player.teleport", S_TELEPORT
    LOOK _snd_find, "entity.ice_ball.break", S_ICEBREAK
    LOOK _ent_find, "enderman", T_ENDERMAN
    LOOK _ent_find, "blaze", T_BLAZE
    LOOK _ent_find, "chicken", T_CHICKEN
    LOOK _ent_find, "endermite", T_ENDERMITE
    LOOK _ent_find, "end_crystal", T_CRYSTAL
    LOOK _ent_find, "strider", T_STRIDER
    LOOK _ent_find, "snow_golem", T_SNOWGOLEM
    LOOK _ent_find, "armor_stand", T_ARMORSTAND
    LOOK _eff_find, "instant_health", E_HEAL
    LOOK _eff_find, "instant_damage", E_HARM
    LOOK _eff_find, "saturation", E_SATURATION
    LOOK _eff_find, "wither", E_WITHER
    LOOK _eff_find, "levitation", E_LEVITATION
    LOOK _eff_find, "glowing", E_GLOWING
    LOOK _blk_find, "tnt", B_TNT
    LOOK _item_find, "arrow", I_ARROW
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:entity_effect"
    bl _reg_find
    bl _pt_type
    ADR x9, Lpuff
    str w0, [x9]
    ADR x0, Lpuffrng
    mov x1, #0x5eed
    bl _lr_seed
    mov w0, #2
    CSTR x1, "minecraft:inverted_healing_and_harm"
    bl _tag_find
    str w0, [x19, #G_UNDEAD]
    ; kinds
    ADR x20, Lkt
    ADR x21, Lbytype
    mov w22, #0
2:  ldr x0, [x20, #KT_NAME]
    bl _ent_find
    str w0, [x20, #KT_TYPE]
    cmp w0, #1024
    b.hs 3f
    add w9, w22, #1
    strb w9, [x21, w0, uxtw]
    adr x1, _proj_tick
    ADR x2, _proj_hurt
    mov x3, #0
    bl _ent_register
3:  add x20, x20, #KT_SIZE
    add w22, w22, #1
    cmp w22, #K_COUNT
    b.lo 2b
    CSTR x0, "minecraft:tnt"
    bl _ent_find
    tbnz w0, #31, 4f
    ADR x1, _tnt_tick
    mov x2, #0
    mov x3, #0
    bl _ent_register
    ; things without health that a projectile can hit (Entity.isPickable)
4:  ADR x20, Lpicknames
    ADR x21, Lpickable
5:  ldrb w9, [x20]
    cbz w9, 6f
    mov x0, x20
    bl _ent_find
    cmp w0, #1024
    b.hs 51f
    mov w9, #1
    strb w9, [x21, w0, uxtw]
51: ldrb w9, [x20], #1
    cbnz w9, 51b
    b 5b
6:  mov w22, #0                         ; and every boat
    mov w0, #2
    CSTR x1, "minecraft:boat"
    bl _tag_find
    mov w23, w0
    tbnz w0, #31, 8f
7:  mov w0, w23
    mov w1, w22
    bl _tag_has
    cbz w0, 71f
    mov w9, #1
    strb w9, [x21, w22, uxtw]
71: add w22, w22, #1
    cmp w22, #1024
    b.lo 7b
8:  ; Mth.atan2's tables
    ADR x20, Lasin_t
    ADR x21, Lcos_t
    mov w22, #0
9:  ucvtf d0, w22
    mov w9, #256
    ucvtf d1, w9
    fdiv d0, d0, d1
    bl Lasin
    str d0, [x20, w22, uxtw #3]
    bl _cos
    str d0, [x21, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, #257
    b.lo 9b
    ADR x9, Lcosfix
    mov w10, #NCOSFIX
10: ldp x11, x12, [x9], #16
    str x12, [x21, x11, lsl #3]
    subs w10, w10, #1
    b.ne 10b
    LEAVE
.section __TEXT,__cstring,cstring_literals
.section __TEXT,__const
Lpicknames:
    .asciz "minecraft:end_crystal"
    .asciz "minecraft:minecart"
    .asciz "minecraft:chest_minecart"
    .asciz "minecraft:furnace_minecart"
    .asciz "minecraft:hopper_minecart"
    .asciz "minecraft:tnt_minecart"
    .asciz "minecraft:spawner_minecart"
    .asciz "minecraft:command_block_minecart"
    .asciz "minecraft:fireball"
    .asciz "minecraft:shulker_bullet"
    .asciz "minecraft:item_frame"
    .asciz "minecraft:glow_item_frame"
    .asciz "minecraft:leash_knot"
    .asciz "minecraft:interaction"
    .byte 0
.text

; fdlibm __ieee754_asin for 0 <= d0 <= 1
Lasin:
    ADR x9, Lpio2hi
    ldp d16, d17, [x9]                  ; PIO2_HI, PIO2_LO
    ldr d18, [x9, #16]                  ; PIO4_HI
    fmov d1, #1.0
    fmov d2, #0.5
    fcmp d0, d1
    b.ne 1f
    fmul d3, d0, d16
    fmul d4, d0, d17
    fadd d0, d3, d4
    ret
1:  fcmp d0, d2
    b.pl 3f
    fmov x10, d0
    lsr x10, x10, #32
    MOV32 w11, 0x3e400000               ; below 2^-27: x itself
    cmp w10, w11
    b.lo 2f
    fmul d3, d0, d0
    mov x12, x30
    bl Lasin_pq
    mov x30, x12
    fdiv d6, d4, d5
    fmul d6, d0, d6
    fadd d0, d0, d6
2:  ret
3:  fsub d6, d1, d0                     ; w = 1 - |x|
    fmul d3, d6, d2                     ; t = w / 2
    fmov x13, d0
    mov x12, x30
    bl Lasin_pq
    mov x30, x12
    fsqrt d7, d3                        ; s
    fmov d19, #2.0
    lsr x13, x13, #32
    MOV32 w11, 0x3fef3333
    cmp w13, w11
    b.lo 4f
    fdiv d6, d4, d5
    fmul d6, d7, d6
    fadd d6, d7, d6
    fmul d6, d19, d6
    fsub d6, d6, d17
    fsub d0, d16, d6
    ret
4:  fmov x10, d7
    and x10, x10, #0xffffffff00000000
    fmov d20, x10                       ; w = s without its low word
    fmul d6, d20, d20
    fsub d6, d3, d6
    fadd d21, d7, d20
    fdiv d21, d6, d21                   ; c
    fdiv d22, d4, d5                    ; r = p / q
    fmul d4, d19, d7
    fmul d4, d4, d22
    fmul d5, d19, d21
    fsub d5, d17, d5
    fsub d4, d4, d5                     ; p
    fmul d5, d19, d20
    fsub d5, d18, d5                    ; q
    fsub d4, d4, d5
    fsub d0, d18, d4
    ret
; d3 = t -> d4 p, d5 q. Clobbers x9, d6, d23.
Lasin_pq:
    ADR x9, Lps
    ldr d4, [x9, #40]
.irp o, 32, 24, 16, 8, 0
    ldr d23, [x9, #\o]
    fmul d4, d3, d4
    fadd d4, d23, d4
.endr
    fmul d4, d3, d4
    ADR x9, Lqs
    ldr d5, [x9, #24]
.irp o, 16, 8, 0
    ldr d23, [x9, #\o]
    fmul d5, d3, d5
    fadd d5, d23, d5
.endr
    fmul d5, d3, d5
    fmov d23, #1.0
    fadd d5, d23, d5
    ret

; _proj_atan2(d0 y, d1 x) -> d0 radians: Mth.atan2, the table version. Leaf.
FN _proj_atan2
    fmul d2, d1, d1
    fmul d3, d0, d0
    fadd d2, d2, d3
    fcmp d2, d2
    b.vs 9f
    fcmp d0, #0.0
    cset w12, mi
    fabs d3, d0
    fcsel d0, d3, d0, mi
    fcmp d1, #0.0
    cset w13, mi
    fabs d3, d1
    fcsel d1, d3, d1, mi
    fcmp d0, d1
    cset w14, gt
    fmov d3, d0
    fcsel d0, d1, d0, gt
    fcsel d1, d3, d1, gt
    fmov d4, #0.5
    fmul d3, d4, d2                     ; half
    ADR x9, Lspread
    ldr d5, [x9, #(Lbias-Lspread)]
    ldr x10, [x9, #(Linvsqrt-Lspread)]
    fmov x11, d2
    sub x10, x10, x11, asr #1
    fmov d4, x10                        ; r, then one Newton step
    fmul d6, d3, d4
    fmul d6, d6, d4
    fmov d7, #1.5
    fsub d6, d7, d6
    fmul d4, d4, d6
    fmul d1, d1, d4
    fmul d0, d0, d4
    fadd d6, d5, d0
    fmov w11, s6                        ; low word = table index
    fsub d6, d6, d5                     ; s_phi
    ADR x10, Lcos_t
    ldr d7, [x10, w11, uxtw #3]
    ADR x10, Lasin_t
    ldr d16, [x10, w11, uxtw #3]
    fmul d7, d0, d7
    fmul d6, d1, d6
    fsub d7, d7, d6                     ; sd
    fmul d6, d7, d7
    fmov d17, #6.0
    fadd d6, d17, d6
    fmul d6, d6, d7
    ldr d17, [x9, #(Lsixth-Lspread)]
    fmul d6, d6, d17
    fadd d0, d16, d6
    cbz w14, 1f
    ldr d17, [x9, #(Lpio2-Lspread)]
    fsub d0, d17, d0
1:  cbz w13, 2f
    ldr d17, [x9, #(Lpi-Lspread)]
    fsub d0, d17, d0
2:  cbz w12, 3f
    fneg d0, d0
3:  ret
9:  fmov d0, d2
    ret

; d0 y, d1 x -> s0 degrees (trig.rs atan2_degrees)
Latan2_deg:
    mov x15, x30
    bl _proj_atan2
    LD s1, Lrad2deg
    fcvt d1, s1
    fmul d0, d0, d1
    fcvt s0, d0
    mov x30, x15
    ret

; s0 old, s1 new -> s0 old turned a fifth of the short way (Projectile.lerpRotation). Clobbers s2-s4, x9.
Llerp_rot:
    LD s2, F_180
    LD s3, F_360
    fneg s4, s2
1:  fsub s5, s1, s0
    fcmp s5, s4
    b.pl 2f
    fsub s0, s0, s3
    b 1b
2:  fsub s5, s1, s0
    fcmp s5, s2
    b.lt 3f
    fadd s0, s0, s3
    b 2b
3:  LD s2, F_p2
    fmul s5, s2, s5
    fadd s0, s0, s5
    ret

; ---------------------------------------------------------------- shooting
; x0 LR*, d8 deviation -> d0 = deviation * (nextDouble - nextDouble): RandomSource.triangle around 0
Ltriangle:
    SUB 16
    str x0, [sp, #16]
    bl _lr_double
    str d0, [sp, #24]
    ldr x0, [sp, #16]
    bl _lr_double
    ldr d1, [sp, #24]
    fsub d0, d1, d0
    fmul d0, d8, d0
    RETSUB 16

; Both rotations of x19 from its velocity, no easing
Laim:
    SUB
    LOADV d1, d0, d2, x19, EN_VEL       ; x, y, z
    fmul d3, d1, d1
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d1, d3
    bl Latan2_deg
    str s0, [x19, #EN_PITCH]
    str s0, [x19, #EN_PPITCH]
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    bl Latan2_deg
    str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_PYAW]
    RETSUB

; _proj_shoot(EN*, d0 x, d1 y, d2 z direction, s3 speed, s4 uncertainty): Projectile.shoot.
; Three triangles from the projectile's own random.
FN _proj_shoot
    ENTER
    mov x19, x0
    fcvt d13, s3
    fcvt d8, s4
    LD d3, Lspread
    fmul d8, d3, d8
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    LD d4, Lnormmin
    fcmp d3, d4
    b.mi 1f
    fdiv d9, d0, d3
    fdiv d10, d1, d3
    fdiv d11, d2, d3
    b 2f
1:  movi d9, #0
    movi d10, #0
    movi d11, #0
2:
.irp r, d9, d10, d11
    add x0, x19, #EN_RNG
    bl Ltriangle
    fadd \r, \r, d0
    fmul \r, \r, d13
.endr
    STOREV d9, d10, d11, x19, EN_VEL
    bl Laim
    LEAVE

; _proj_shoot_from(EN*, const PS*, s0 pitch offset, s1 speed, s2 uncertainty): Projectile.shootFromRotation.
; The shooter's own movement is added, the vertical part only when it is off the ground.
FN _proj_shoot_from
    ENTER
    mov x19, x0
    mov x20, x1
    fmov s13, s1
    fmov s14, s2
    ldp s1, s2, [x20, #PS_PITCH]
    fadd s0, s1, s0
    LD s3, Ldeg2rad
    fmul s0, s0, s3
    fcvt d11, s0                        ; pitch + offset
    fmul s1, s1, s3
    fcvt d12, s1                        ; pitch
    fmul s2, s2, s3
    fcvt d10, s2                        ; yaw
    fmov d0, d10
    bl _jm_sin
    fneg s8, s0
    fmov d0, d12
    bl _jm_cos
    fmov s9, s0
    fmul s8, s8, s9                     ; x
    fmov d0, d10
    bl _jm_cos
    fmul s9, s0, s9                     ; z
    fmov d0, d11
    bl _jm_sin
    fneg s1, s0
    fcvt d0, s8
    fcvt d1, s1
    fcvt d2, s9
    fmov s3, s13
    fmov s4, s14
    mov x0, x19
    bl _proj_shoot
    LOADV d0, d1, d2, x19, EN_VEL
    LOADV d3, d4, d5, x20, PS_VEL
    ldr w9, [x20, #PS_GROUND]
    cmp w9, #0
    movi d6, #0
    fcsel d4, d4, d6, eq
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    STOREV d0, d1, d2, x19, EN_VEL
    LEAVE

; _proj_shooter(EN*, PS*): the shooter record of an entity
FN _proj_shooter
    SUB 32
    stp x0, x1, [sp, #16]
    bl _xpl_eye
    ldp x0, x1, [sp, #16]
    fcvt d3, s0
    LOADV d0, d1, d2, x0, EN_POS
    fadd d1, d1, d3
    STOREV d0, d1, d2, x1, PS_EYE
    LOADV d0, d1, d2, x0, EN_VEL
    STOREV d0, d1, d2, x1, PS_VEL
    ldr s0, [x0, #EN_PITCH]
    ldr s1, [x0, #EN_YAW]
    stp s0, s1, [x1, #PS_PITCH]
    ldr w9, [x0, #EN_ID]
    ldr w10, [x0, #EN_FLAGS]
    ubfx w10, w10, #1, #1
    stp w9, w10, [x1, #PS_ID]
    RETSUB 32

; _proj_new(LVL*, w1 entity type, w2 owner id or 0, d0 x, d1 y, d2 z) -> EN* or 0, not moving yet
FN _proj_new
    SUB 32
    stp x19, x20, [sp, #16]
    str w2, [sp, #32]
    stp x0, x1, [sp, #-48]!
    STOREV d0, d1, d2, sp, 16
    bl _proj_init
    LOADV d0, d1, d2, sp, 16
    ldp x0, x1, [sp], #48
    bl _ent_spawn
    cbz x0, 9f
    ldr w9, [sp, #32]
    str w9, [x0, #EN_OWNER]
    movi v0.2d, #0
    stp q0, q0, [x0, #EN_EXTRA]
    stp q0, q0, [x0, #EN_EXTRA+32]
    str q0, [x0, #EN_EXTRA+64]
    add x9, x0, #EN_DATA0
    stp q0, q0, [x9]
    str d0, [x9, #32]
    str wzr, [x0, #EN_PICKUP]
    fmov d0, #2.0                       ; AbstractArrow.baseDamage
    str d0, [x0, #PJ_BASE]
    ADR x9, Lbytype
    ldr w10, [x0, #EN_TYPE]
    ldrb w10, [x9, w10, uxtw]
    sub w10, w10, #1
    cmp w10, #K_BULLET
    b.ne 2f
    mov w9, #-1
    str w9, [x0, #PB_DIR]
2:  sub w11, w10, #K_SMALLFB
    cmp w11, #(K_SKULL-K_SMALLFB)
    b.hi 1f
    LD d0, Ltenth
    str d0, [x0, #PJ_ACCEL]
1:  cmp w10, #K_LARGEFB
    b.ne 3f
    fmov d0, #1.0
    str d0, [x0, #PJ_BASE]
3:  cmp w10, #K_SPECTRAL
    b.ne 9f
    mov w9, #PJF_SPECTRAL
    str w9, [x0, #PJ_FLAGS]
9:  ldp x19, x20, [sp, #16]
    RETSUB 32

; _proj_throw(LVL*, w1 entity type, const PS*, s0 pitch offset, s1 speed, s2 uncertainty) -> EN* or 0
; Bows, crossbows and thrown items: starts 0.1 below the eyes, then shootFromRotation.
FN _proj_throw
    ENTER
    mov x19, x2
    fmov s8, s0
    fmov s9, s1
    fmov s10, s2
    LOADV d0, d1, d2, x19, PS_EYE
    LD s3, F_p1
    fcvt d3, s3
    fsub d1, d1, d3
    ldr w2, [x19, #PS_ID]
    bl _proj_new
    mov x20, x0
    cbz x0, 1f
    mov x1, x19
    fmov s0, s8
    fmov s1, s9
    fmov s2, s10
    bl _proj_shoot_from
1:  mov x0, x20
    LEAVE

; _proj_set_arrow(EN*, w1 Power, w2 Punch, w3 Flame, w4 Piercing, w5 critical, w6 PK_ pickup rule)
; Power adds 1.0 + 0.5 * (level - 1), Flame burns for 100 seconds (gear.rs ArrowBonus).
FN _proj_set_arrow
    cbz w1, 1f
    sub w1, w1, #1
    scvtf d0, w1
    fmov d1, #0.5
    fmul d0, d0, d1
    fmov d1, #1.0
    fadd d0, d1, d0
    ldr d1, [x0, #PJ_BASE]
    fadd d0, d1, d0
    str d0, [x0, #PJ_BASE]
1:  str w2, [x0, #PJ_PUNCH]
    str w4, [x0, #PJ_PIERCE]
    cbz w3, 2f
    mov w9, #2000
    str w9, [x0, #EN_FIRE]
2:  ldr w9, [x0, #PJ_FLAGS]
    cbz w5, 3f
    orr w9, w9, #PJF_CRIT
3:  str w9, [x0, #PJ_FLAGS]
    str w6, [x0, #EN_PICKUP]
    ret

; _proj_set_item(EN*, const SK*, w2 1 = its potion works on a hit): the item it came from, one of it
FN _proj_set_item
    SUB 16
    str x0, [sp, #16]
    ldp q0, q1, [x1]
    stp q0, q1, [x0, #EN_STACK]
    mov w9, #1
    str w9, [x0, #EN_STACK+SK_COUNT]
    cbz w2, 1f
    ldr w9, [x0, #PJ_FLAGS]
    orr w9, w9, #PJF_TIPPED
    str w9, [x0, #PJ_FLAGS]
1:  ldr x0, [x0, #EN_STACK+SK_COMP]
    cbz x0, 2f
    bl _item_comp_retain
2:  RETSUB 16

; _proj_mob_arrow(EN *shooter, const HA*) -> EN* or 0: hostile.s's _hostile_arrow hook. The arrow of a skeleton:
; base damage first, then the spread of the shot, both from the arrow's own random. A drowned's trident has no
; base damage of its own. Nobody can pick either up.
FN _proj_mob_arrow
    ENTER
    mov x19, x0
    mov x20, x1
    bl _proj_init
    ldr x0, [x19, #EN_LEVEL]
    ADR x9, Lkt
    add x10, x9, #(K_TRIDENT*KT_SIZE)
    ldr w11, [x20, #HA_KIND]
    cmp w11, #0
    csel x9, x10, x9, ne
    ldr w1, [x9, #KT_TYPE]
    ldr w2, [x19, #EN_ID]
    LOADV d0, d1, d2, x20, HA_POS
    bl _proj_new
    cbz x0, 9f
    mov x21, x0
    ldr x1, [x20, #HA_ITEM]
    cbz x1, 1f
    mov w2, #0
    bl _proj_set_item
1:  ldr w9, [x20, #HA_KIND]
    cbnz w9, 2f
    LD d8, Lmobdev
    add x0, x21, #EN_RNG
    bl Ltriangle
    ldp d1, d2, [x20, #HA_BASE]
    fadd d0, d2, d0
    fadd d0, d1, d0
    str d0, [x21, #PJ_BASE]
    ldp w9, w10, [x20, #HA_EFFECT]
    str w9, [x21, #EN_DATA0+EI_ID]
    str w10, [x21, #EN_DATA0+EI_DUR]
    str wzr, [x21, #EN_DATA0+EI_AMP]
    mov w9, #6
    str w9, [x21, #EN_DATA0+EI_FLAGS]
2:  ldr w9, [x20, #HA_FIRE]
    str w9, [x21, #EN_FIRE]
    LOADV d0, d1, d2, x20, HA_DIR
    ldp s3, s4, [x20, #HA_SPEED]
    mov x0, x21
    bl _proj_shoot
    mov x0, x21
9:  LEAVE

; _proj_hurl(EN*, d0 x, d1 y, d2 z direction): fireballs and wind charges start at a tenth of a block per tick
; along the direction (AbstractHurtingProjectile.assignDirectionalMovement). Use _proj_shoot for wind charges.
FN _proj_hurl
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    LD d4, Lnormmin
    fcmp d3, d4
    b.mi 1f
    LD d4, Ltenth
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    fmul d0, d0, d4
    fmul d1, d1, d4
    fmul d2, d2, d4
    STOREV d0, d1, d2, x0, EN_VEL
1:  ret

; _proj_rocket(EN*, w1 flight duration, w2 stars, w3 id of the holder it pulls or 0): the start of a rocket.
; Its own random: two triangles for the wobble, then the two lifetime draws.
FN _proj_rocket
    ENTER
    mov x19, x0
    mov w20, w1
    str w2, [x19, #PR_STARS]
    str w3, [x19, #PR_HOLDER]
    str wzr, [x19, #PR_LIFE]
    LD d8, Lrocketdev
    add x0, x19, #EN_RNG
    bl Ltriangle
    fmov d9, d0
    add x0, x19, #EN_RNG
    bl Ltriangle
    LD d1, Lp05
    STOREV d9, d1, d0, x19, EN_VEL
    add x0, x19, #EN_RNG
    mov w1, #6
    bl _lr_bound
    mov w21, w0
    add x0, x19, #EN_RNG
    mov w1, #7
    bl _lr_bound
    add w0, w0, w21
    add w20, w20, #1
    mov w9, #10
    madd w0, w20, w9, w0
    str w0, [x19, #PR_LIFETIME]
    LEAVE

.globl _proj_pull_fn
.zerofill __DATA,__common,_proj_pull_fn,8,3  ; glide.s: a rocket the player holds moves on by a tick
.text
; _proj_boost(double vel[3], const double look[3]): one tick of an elytra rocket (fireworks.rs)
FN _proj_boost
    LD d5, Ltenth
    fmov d6, #1.5
    fmov d7, #0.5
    mov w10, #3
1:  ldr d0, [x0]
    ldr d1, [x1], #8
    fmul d2, d1, d5
    fmul d3, d1, d6
    fsub d3, d3, d0
    fmul d3, d3, d7
    fadd d0, d0, d2
    fadd d0, d0, d3
    str d0, [x0], #8
    subs w10, w10, #1
    b.ne 1b
    ret

; ---------------------------------------------------------------- targets: an EN*, or 1 for the local player
; -> x0 XP* of the local player or 0
Lplayer:
    ADR x9, _xpl_cb
    ldr x0, [x9]
    cbz x0, 1f
    ldr x0, [x0, #XC_PLAYER]
1:  ret

; x0 target -> x0 its feet, f64[3]
Lt_pos:
    cmp x0, #1
    b.ne 1f
    SUB
    bl Lplayer
    RETSUB
1:  add x0, x0, #EN_POS
    ret

; x0 target, x2 out[6]. Clobbers d0-d7, d16-d18, x0, x1, x9.
Lt_box:
    cmp x0, #1
    b.ne 1f
    SUB
    bl Lplayer
    ldp s0, s1, [x0, #XP_WIDTH]
    mov x1, x0
    bl _xpl_box
    RETSUB
1:  mov x1, x2
    b _ent_box

; x0 target -> w0 id
Lt_id:
    cmp x0, #1
    b.eq 1f
    ldr w0, [x0, #EN_ID]
    ret
1:  ADR x9, _xpl_player_id
    ldr w0, [x9]
    ret

; x0 target, w1 damage type, s0 amount, x2 attacker, x19 the projectile -> w0 1 if it was hurt
Lt_hurt:
    cmp x0, #1
    b.eq 2f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, x19
    bl _adv_shot                    ; the entity is told only who shot. Leaves x1, x2 and s0 alone
    ldr x0, [sp, #16]
    bl _ent_hurt
    str w0, [sp, #16]
    mov x0, #0
    bl _adv_shot
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
2:  SUB
    bl Lplayer
    ldr x0, [x0, #XP_VT]
    cbz x0, 1f
    add x3, x19, #EN_POS            ; a shield must face the projectile, not who shot it
    ID 9, D_PEARL                   ; the fall of a pearl's owner comes from nowhere
    cmp w1, w9
    csel x3, xzr, x3, eq
    csel x4, xzr, x19, eq           ; the death message names it when nobody shot it
    bl _vit_hurt_by
1:  RETSUB

; x0 target, d0-d2: added to its velocity
Lt_push:
    cmp x0, #1
    b.eq 1f
    add x0, x0, #EN_VEL
    b 2f
1:  SUB
    bl Lplayer
    add x0, x0, #XP_PUSH
    ldp x29, x30, [sp], #16
2:  LOADV d3, d4, d5, x0, 0
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    STOREV d3, d4, d5, x0, 0
    ret

; x0 target -> x1 address of its fire ticks, or 0 when it cannot burn
Lt_fireptr:
    cmp x0, #1
    b.ne 2f
    SUB
    bl Lplayer
    ldr x1, [x0, #XP_VT]
    cbz x1, 1f
    add x1, x1, #VT_FIRE
1:  RETSUB
2:  SUB 16
    str x0, [sp, #16]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr x10, [sp, #16]
    ldr w9, [x10, #EN_TYPE]
    add x0, x0, x9, lsl #6
    ldrb w9, [x0, #ET_FLAGS]
    add x1, x10, #EN_FIRE
    tst w9, #1
    csel x1, x1, xzr, eq
    RETSUB 16

; x0 target -> w0 1 if it is a living thing
Lt_living:
    cmp x0, #1
    b.eq 1f
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    cset w0, gt
1:  ret

; Owner of projectile x19 -> x0 EN*, 1, or 0
Lowner:
    ldr w0, [x19, #EN_OWNER]
    cbz w0, 1f
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    cmp w0, w9
    b.eq 2f
    b _ent_by_id
2:  mov x0, #1
1:  ret

; What sculk hears of a projectile (sculk.s _ge_post, which returns at once while nothing listens). All take x19, x20 and w22 of the
; tick and may change x0-x17, d0-d7. The projectile is the source of its landing, who shot it the owner
; (projectile_landed_event, g/blocks/sculk.rs).
; Lland_hit(d0-d2 where, x23 target): it met something. An armor stand is not heard, nor what an arrow hits that is not alive
Lland_hit:
    cmp x23, #1
    b.eq Lland
    ldr w9, [x23, #EN_TYPE]
    ID 10, T_ARMORSTAND
    cmp w9, w10
    b.eq 1f
    cmp w22, #K_TRIDENT
    b.hs Lland
    ldr s3, [x23, #EN_MAXHP]
    fcmp s3, #0.0
    b.gt Lland
1:  ret
; Lland_block(x1 RH*): it met a block. Tridents, bottles and potions are heard at the block's middle, the others where they hit
Lland_block:
    mov w4, #-1
    cmp w22, #K_TRIDENT
    b.eq Lland_mid
    sub w9, w22, #K_XPBOTTLE
    cmp w9, #(K_LINGER-K_XPBOTTLE)
    b.ls Lland_mid
    LOADV d0, d1, d2, x1, RH_LOC
    b Lland
Lland_mid:                              ; w4 the block's state or -1
    ldp w9, w10, [x1, #RH_POS]
    ldr w11, [x1, #RH_POS+8]
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    b Lland_as
Lland:                                  ; d0-d2 where
    mov w4, #-1
Lland_as:
    mov w1, #GE_projectile_land
Lown_event:                             ; w1 GE_*, w4, d0-d2: any event of the projectile itself
    SUB 32
    stp w1, w4, [sp, #16]
    STOREV d0, d1, d2, sp, 24
    bl Lowner
    mov x3, x0
    mov x0, x20
    ldp w1, w4, [sp, #16]
    mov x2, x19
    LOADV d0, d1, d2, sp, 24
    bl _ge_post
    RETSUB 32
; Lby_owner(w1 GE_*): an event at x19 whose source is who shot it
Lby_owner:
    SUB 16
    str w1, [sp, #16]
    bl Lowner
    mov x2, x0
    mov x3, #0
    mov x0, x20
    ldr w1, [sp, #16]
    mov w4, #-1
    LOADV d0, d1, d2, x19, EN_POS
    bl _ge_post
    RETSUB 16

; x0 target -> w0 1 if a projectile x19 of kind w22 may hit it at all
Lcan_hit:
    ldr w10, [x19, #PJ_FLAGS]
    ldr w11, [x19, #EN_OWNER]
    cmp x0, #1
    b.ne 2f
    tbnz w10, #1, 1f                    ; PJF_LEFT
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    cmp w9, w11
    b.eq 8f
1:  SUB
    bl Lplayer
    ldr w9, [x0, #XP_FLAGS]
    eor w0, w9, #1
    and w0, w0, #1                      ; spectators are not there
    RETSUB
2:  cmp x0, x19
    b.eq 8f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 8f
    tbnz w10, #1, 3f
    ldr w9, [x0, #EN_ID]
    cmp w9, w11
    b.eq 8f
3:  ldr w12, [x0, #EN_TYPE]
    and w9, w22, #~1                    ; wind charges pass through each other and through crystals
    cmp w9, #K_WIND
    b.ne 4f
    ADR x9, Lbytype
    cmp w12, #1024
    b.hs 4f
    ldrb w9, [x9, w12, uxtw]
    sub w9, w9, #1
    and w9, w9, #~1
    cmp w9, #K_WIND
    b.eq 8f
    ID 9, T_CRYSTAL
    cmp w9, w12
    b.eq 8f
4:  ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 5f
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    cset w0, gt
    ret
5:  cmp w12, #1024
    b.hs 8f
    ADR x9, Lpickable
    ldrb w0, [x9, w12, uxtw]
    ret
8:  mov w0, #0
    ret

; Box of projectile x19 at the feet x1 -> x2. Wind charges hang 0.15 lower (AbstractWindCharge.makeBoundingBox).
Lself_box:
    ldp s0, s1, [x19, #EN_WIDTH]
    and w9, w22, #~1
    cmp w9, #K_WIND
    b.eq 1f
    b _xpl_box
1:  SUB
    bl _xpl_box
    LD s0, F_p15
    fcvt d0, s0
    ldr d1, [x2, #8]
    fsub d1, d1, d0
    str d1, [x2, #8]
    ldr d1, [x2, #32]
    fsub d1, d1, d0
    str d1, [x2, #32]
    RETSUB

; x2 box: stretched along the velocity of x19, then a block bigger on every side
Lsweep_box:
    fmov d6, #1.0
    add x10, x19, #EN_VEL
    mov x11, x2
    mov w12, #3
1:  ldr d0, [x11]
    ldr d1, [x11, #24]
    ldr d2, [x10], #8
    fadd d3, d0, d2
    fadd d4, d1, d2
    fcmp d2, #0.0
    fcsel d0, d3, d0, mi
    fcsel d1, d4, d1, gt
    fsub d0, d0, d6
    fadd d1, d1, d6
    str d1, [x11, #24]
    str d0, [x11], #8
    subs w12, w12, #1
    b.ne 1b
    ret

; x0, x1 boxes -> w0 1 if they overlap (Aabb.intersects). Clobbers d0-d3.
Lboxes_meet:
    ldp d0, d1, [x0]
    ldp d2, d3, [x1, #24]
    fcmp d0, d2
    fccmp d1, d3, #0, mi
    b.pl 1f
    ldr d0, [x0, #16]
    ldr d1, [x1, #40]
    fcmp d0, d1
    b.pl 1f
    ldp d0, d1, [x0, #24]
    ldp d2, d3, [x1]
    fcmp d0, d2
    fccmp d1, d3, #0, gt
    b.le 1f
    ldr d0, [x0, #40]
    ldr d1, [x1, #16]
    fcmp d0, d1
    b.le 1f
    mov w0, #1
    ret
1:  mov w0, #0
    ret

; Projectile.checkLeftOwner with the box at the feet x0
Lleft_owner:
    ldr w9, [x19, #PJ_FLAGS]
    tbz w9, #1, 1f
    ret
1:  SUB 112
    str x0, [sp, #112]
    bl Lowner
    cbz x0, 3f
    add x2, sp, #16
    cmp x0, #1
    b.ne 2f
    bl Lplayer
    cbz x0, 3f
    mov x0, #1
2:  bl Lt_box
    ldr x1, [sp, #112]
    add x2, sp, #64
    bl Lself_box
    bl Lsweep_box
    add x0, sp, #64
    add x1, sp, #16
    bl Lboxes_meet
    cbnz w0, 4f
3:  ldr w9, [x19, #PJ_FLAGS]
    orr w9, w9, #PJF_LEFT
    str w9, [x19, #PJ_FLAGS]
4:  RETSUB 112

; Search along the segment x0 -> x1 for what x19 hits, boxes grown by d0. Hit point to x2.
; w3 0: thrown things, the nearest hit point. w3 1: arrows, the nearest feet; a hit on the grown part only counts
; when no block is between it and the target's middle.
; -> x0 target or 0
.set LS_BOX, 0
.set LS_BIG, 48
.set LS_OUT, 96
.set LS_MID, 120
.set LS_RH, 144
.set LS_AREA, 192
.set LS_LIST, 240
.set LS_CAP, 256
Lsearch:
    ENTER (LS_LIST + LS_CAP*8)
    mov x23, x0
    mov x24, x1
    mov x25, x2
    mov w26, w3
    fmov d8, d0
    mov x27, #0                         ; best
    fmov d9, #0.0
    mov x1, x23
    add x2, sp, #LS_AREA
    bl Lself_box
    bl Lsweep_box
    mov x0, x20
    add x1, sp, #LS_AREA
    add x2, sp, #(LS_LIST+8)
    mov w3, #(LS_CAP-1)
    mov w4, #1                          ; a dragon's parts instead of the dragon
    bl _drg_in_box
    mov w28, w0
    add x21, sp, #(LS_LIST+8)           ; x21 is ours until LEAVE
    bl Lplayer
    cbz x0, 1f
    add x2, sp, #LS_BOX
    mov x0, #1
    bl Lt_box
    add x0, sp, #LS_BOX
    add x1, sp, #LS_AREA
    bl Lboxes_meet
    cbz w0, 1f
    mov x9, #1
    str x9, [x21, #-8]!                 ; the player comes first
    add w28, w28, #1
1:  cbz w28, 9f
    sub w28, w28, #1
    ldr x0, [x21], #8
    str x0, [sp, #LS_RH+40]             ; kept across calls: the slot is free until the ray below
    bl Lcan_hit
    cbz w0, 1b
    ldr x0, [sp, #LS_RH+40]
    cbz w26, 3f
    bl Lt_id                            ; an arrow goes through each entity once
    ldr w9, [x19, #PJ_NHIT]
    add x10, x19, #PJ_HIT
2:  cbz w9, 3f
    ldr w11, [x10], #4
    sub w9, w9, #1
    cmp w11, w0
    b.eq 1b
    b 2b
3:  ldr x0, [sp, #LS_RH+40]
    add x2, sp, #LS_BOX
    bl Lt_box
    ldr x22, [sp, #LS_RH+40]            ; the kind is not needed after Lcan_hit of this round; restored below
    add x9, sp, #LS_BOX
    add x10, sp, #LS_BIG
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    ldp d4, d5, [x9, #32]
    fsub d0, d0, d8
    fsub d1, d1, d8
    fsub d2, d2, d8
    fadd d3, d3, d8
    fadd d4, d4, d8
    fadd d5, d5, d8
    stp d0, d1, [x10]
    stp d2, d3, [x10, #16]
    stp d4, d5, [x10, #32]
    cbnz w26, 5f
    add x0, sp, #LS_BIG
    mov x1, x23
    mov x2, x24
    add x3, sp, #LS_OUT
    bl _aabb_clip
    tbnz w0, #31, 8f
    LOADV d0, d1, d2, sp, LS_OUT
    b 7f
5:  add x0, sp, #LS_BOX
    mov x1, x23
    mov x2, x24
    add x3, sp, #LS_OUT
    bl _aabb_clip
    tbz w0, #31, 6f
    fcmp d8, #0.0
    b.le 8f
    add x0, sp, #LS_BIG
    mov x1, x23
    mov x2, x24
    add x3, sp, #LS_OUT
    bl _aabb_clip
    tbnz w0, #31, 8f
    add x9, sp, #LS_BOX
    fmov d6, #0.5
.irp k, 0, 8, 16
    ldr d0, [x9, #\k]
    ldr d1, [x9, #\k+24]
    fsub d1, d1, d0
    fmul d1, d1, d6
    fadd d0, d0, d1
    str d0, [sp, #LS_MID+\k]
.endr
    mov x0, x20
    add x1, sp, #LS_OUT
    add x2, sp, #LS_MID
    add x3, sp, #LS_RH
    bl _xpl_ray
    add x0, sp, #LS_BOX
    add x1, sp, #LS_OUT
    add x2, sp, #LS_RH                  ; RH_LOC: the block, or the middle
    add x3, sp, #LS_MID
    bl _aabb_clip
    tbnz w0, #31, 8f
6:  ; distance to the feet
    ldr d0, [sp, #LS_BOX]
    ldr d3, [sp, #LS_BOX+24]
    fmov d6, #0.5
    fsub d3, d3, d0
    fmul d3, d3, d6
    fadd d0, d0, d3
    ldr d1, [sp, #LS_BOX+8]
    ldr d2, [sp, #LS_BOX+16]
    ldr d3, [sp, #LS_BOX+40]
    fsub d3, d3, d2
    fmul d3, d3, d6
    fadd d2, d2, d3
7:  LOADV d3, d4, d5, x23, 0
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmul d2, d2, d2
    fadd d0, d0, d2
    cbz x27, 71f
    fcmp d0, d9
    b.pl 8f
71: fmov d9, d0
    mov x27, x22
    LOADV d0, d1, d2, sp, LS_OUT
    STOREV d0, d1, d2, x25, 0
8:  ldr x22, [x29, #40]                 ; the caller's w22, saved by ENTER
    b 1b
9:  mov x0, x27
    LEAVE

; ---------------------------------------------------------------- the tick
.set TK_FROM, 0             ; f64[3]
.set TK_TO, 24
.set TK_RH, 48
.set TK_HIT, 96
.set TK_BOX, 120            ; f64[6]
.set TK_MOVE, 168           ; f64[3]
.set TK_BLOCK, 192          ; u32 1 = a block is in the way
.set TK_EI, 208             ; EI
.set TK_SIZE, 224

; Position of x19 = d0-d2, and the entity grid knows
Lset_pos:
    STOREV d0, d1, d2, x19, EN_POS
    mov x0, x19
    b _ent_moved

; Turn x19 a fifth towards the vector d0-d2 (Projectile.updateRotation)
Lturn:
    SUB 16
    stp d0, d2, [sp, #16]
    fmul d3, d0, d0
    fmul d4, d2, d2
    fadd d3, d3, d4
    fmov d0, d1
    fsqrt d1, d3
    bl Latan2_deg
    fmov s1, s0
    ldr s0, [x19, #EN_PITCH]
    bl Llerp_rot
    str s0, [x19, #EN_PITCH]
    ldp d0, d1, [sp, #16]
    bl Latan2_deg
    fmov s1, s0
    ldr s0, [x19, #EN_YAW]
    bl Llerp_rot
    str s0, [x19, #EN_YAW]
    RETSUB 16

; ProjectileUtil.rotateTowardsMovement of x19 by s0. The previous angles move by whole turns.
Lrotate:
    SUB 32
    str s0, [sp, #16]
    LOADV d1, d2, d3, x19, EN_VEL
    fmul d4, d1, d1
    fmul d5, d2, d2
    fmul d6, d3, d3
    fadd d7, d4, d5
    fadd d7, d7, d6
    fcmp d7, #0.0
    b.eq 9f
    fadd d4, d4, d6
    fsqrt d4, d4
    str d4, [sp, #24]
    fmov d0, d3
    bl Latan2_deg                       ; atan2(z, x) + 90
    LD s1, F_90
    fadd s0, s0, s1
    str s0, [sp, #20]
    ldr d0, [sp, #24]
    ldr d1, [x19, #EN_VEL+8]
    bl Latan2_deg                       ; atan2(horizontal, y) - 90
    LD s1, F_90
    fsub s1, s0, s1
    add x10, x19, #EN_PPITCH
    add x11, x19, #EN_PITCH
    bl 1f
    ldr s1, [sp, #20]
    add x10, x19, #EN_PYAW
    add x11, x19, #EN_YAW
    bl 1f
9:  RETSUB 32
1:  ldr s0, [x10]
    LD s2, F_180
    LD s3, F_360
    fneg s4, s2
2:  fsub s5, s1, s0
    fcmp s5, s4
    b.pl 3f
    fsub s0, s0, s3
    b 2b
3:  fsub s5, s1, s0
    fcmp s5, s2
    b.lt 4f
    fadd s0, s0, s3
    b 3b
4:  str s0, [x10]
    ldr s2, [sp, #16]
    fmul s5, s2, s5
    fadd s0, s0, s5
    str s0, [x11]
    ret

; -> d0 how far boxes grow for x19: clamp((age - 2) / 20, 0, 0.3)
Lmargin:
    ldr w9, [x19, #EN_AGE]
    sub w9, w9, #2
    scvtf s0, w9
    LD s1, F_20
    fdiv s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
    LD s1, F_p3
    fminnm s0, s0, s1
    fcvt d0, s0
    ret

; x0 = scaled by the f32 s0, widened: velocity of x19
Lscale_vel:
    fcvt d3, s0
    LOADV d0, d1, d2, x19, EN_VEL
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    STOREV d0, d1, d2, x19, EN_VEL
    ret

; w1 sound, s4 pitch: at x19, volume 1
Lsound:
    tbnz w1, #31, 1f
    LOADV d0, d1, d2, x19, EN_POS
    fmov s3, #1.0
    mov x0, x20
    b _lvl_sound
1:  ret

; _proj_tick(EN*): one tick of any projectile or cloud. Registered for all of them by _proj_init.
FN _proj_tick
    ENTER TK_SIZE
    mov x19, x0
    ldr x20, [x19, #EN_LEVEL]
    ldr w9, [x19, #EN_TYPE]
    ADR x10, Lbytype
    ldrb w22, [x10, w9, uxtw]
    cbz w22, Lend
    sub w22, w22, #1
    ADR x21, Lkt
    add x21, x21, x22, lsl #5
    LOADV d0, d1, d2, x19, EN_POS
    STOREV d0, d1, d2, x19, EN_PREV
    STOREV d0, d1, d2, sp, TK_FROM
    ldp s0, s1, [x19, #EN_YAW]
    stp s0, s1, [x19, #EN_PYAW]
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    str w9, [x19, #EN_AGE]
    cmp w9, #1                          ; the shot is heard at the start of the first tick (Projectile.tick)
    b.ne 1f
    ldr w10, [x19, #PJ_FLAGS]
    tbnz w10, #4, 1f                    ; PJF_TICKED: loaded from a save
    cmp w22, #K_CLOUD
    b.eq 1f
    cmp w22, #K_TRIDENT                 ; arrows and tridents set it at the tick's end themselves
    b.ls 2f
    orr w10, w10, #PJF_TICKED
    str w10, [x19, #PJ_FLAGS]
2:  mov w1, #GE_projectile_shoot
    bl Lby_owner
1:  cmp w22, #K_TRIDENT
    b.ls Ltick_arrow
    cmp w22, #K_SPIT
    b.ls Ltick_thrown
    cmp w22, #K_BREEZEWIND
    b.ls Ltick_hurled
    cmp w22, #K_BULLET
    b.eq Ltick_bullet
    cmp w22, #K_ROCKET
    b.eq Ltick_rocket
    b Ltick_cloud

Lgone:
    ldr x0, [x19, #EN_STACK+SK_COMP]    ; the record is reused: let go of the item's components
    cbz x0, 1f
    str xzr, [x19, #EN_STACK+SK_COMP]
    bl _item_comp_release
1:  mov x0, x19
    bl _ent_remove
Lend:
    LEAVE

; Lsplash_in(x19 arrow or trident): fluids at the new place. Coming into water splashes, which draws from its
; random, but not on its first tick (entity_fluid_tick.rs). The splash sees the speed before the currents.
; Thrown things and fireballs do not splash in Horizon, a rocket only with a random of its own.
Lsplash_in:
    SUB 48
    ldr w9, [x19, #EN_FLAGS]
    str w9, [sp, #16]
    LOADV d0, d1, d2, x19, EN_VEL
    STOREV d0, d1, d2, sp, 24
    mov x0, x19
    bl _ent_fluids
    ldr w9, [sp, #16]
    tst w9, #EF2_INWATER
    b.ne 9f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 9f
    LOADV d0, d1, d2, x19, EN_VEL
    LOADV d3, d4, d5, sp, 24
    STOREV d0, d1, d2, sp, 24
    STOREV d3, d4, d5, x19, EN_VEL
    ldr w1, [x19, #EN_AGE]
    cmp w1, #1                      ; counted up before the flight
    cset w1, le
    mov x0, x19
    bl _ent_water_entry
    LOADV d0, d1, d2, sp, 24
    STOREV d0, d1, d2, x19, EN_VEL
9:  RETSUB 48

; Common end of a flight without a hit: fluids at the new place, then the bottom of the world
Lflown:
    mov x0, x19
    bl _ent_fluids
Lflown_dry:
    ldr d0, [x19, #EN_POS+8]
    ldr w9, [x20, #LVL_MINY]
    sub w9, w9, #64
    scvtf d1, w9
    fcmp d0, d1
    b.mi Lgone
Lflew:                                  ; an ender pearl keeps its chunk going (portalent.s)
    cmp w22, #K_PEARL
    b.ne Lend
    mov x0, x19
    GOT x16, _pe_flew
    blr x16
    b Lend

; ---------------------------------------------------------------- arrows and tridents (arrows.rs Ticker::tick)
Ltick_arrow:
    ldr w24, [x19, #PJ_FLAGS]
    cmp w22, #K_TRIDENT
    b.ne 2f
    ldr w9, [x19, #PJ_GROUNDT]
    cmp w9, #4
    b.le 1f
    orr w24, w24, #PJF_DEALT
    str w24, [x19, #PJ_FLAGS]
1:  ldr w25, [x19, #PJ_PUNCH]           ; Loyalty
    cbz w25, 2f
    mov w9, #(PJF_DEALT|PJF_NOPHYS)
    tst w24, w9
    b.eq 2f
    bl Lowner
    cbz x0, 2f
    ; back to its owner: through blocks, faster with each level (trident.rs loyalty_pull)
    tbnz w24, #8, 11f
    orr w24, w24, #PJF_NOPHYS
    str w24, [x19, #PJ_FLAGS]
    str x0, [sp, #TK_TO]
    ID 1, S_TRIDENTRETURN
    fmov s4, #1.0
    LOADV d0, d1, d2, x19, EN_POS
    fmov s3, #10.0
    mov x0, x20
    bl _lvl_sound
    ldr x0, [sp, #TK_TO]
11: cmp x0, #1
    b.ne 12f
    bl Lplayer
    cbz x0, 2f
    ldr s0, [x0, #XP_EYE]
    b 13f
12: str x0, [sp, #TK_TO]
    bl _xpl_eye
    ldr x0, [sp, #TK_TO]
    add x0, x0, #EN_POS
13: fcvt d6, s0
    LOADV d0, d1, d2, x0, 0
    fadd d1, d1, d6
    LOADV d3, d4, d5, x19, EN_POS
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    scvtf d6, w25
    LD d7, Lp015
    fmul d7, d1, d7
    fmul d7, d7, d6
    fadd d4, d4, d7
    str d4, [x19, #EN_POS+8]
    str d4, [sp, #TK_FROM+8]
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    LD d4, Lm9
    fmaxnm d3, d3, d4
    LD d4, Lp05
    fmul d6, d4, d6
    LD d7, Lp95
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    fmul d0, d0, d6
    fmul d1, d1, d6
    fmul d2, d2, d6
    LOADV d3, d4, d5, x19, EN_VEL
    fmul d3, d3, d7
    fmul d4, d4, d7
    fmul d5, d5, d7
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    STOREV d0, d1, d2, x19, EN_VEL
2:  LOADV d8, d9, d10, x19, EN_VEL      ; the movement of this tick
    LOADV d0, d1, d2, x19, EN_POS
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    stp w1, w2, [sp, #TK_RH+RH_POS]
    str w3, [sp, #TK_RH+RH_POS+8]
    mov x0, x20
    bl _lvl_get
    mov w23, w0                         ; block it is in
    tbnz w24, #8, 3f                    ; PJF_NOPHYS
    cbz w0, 3f
    bl Linside_block
    cbz w0, 3f
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    ldr w9, [x19, #PJ_SHAKE]
    cmp w9, #0
    b.gt 21f
    tst w24, #PJF_GROUND
    b.ne 21f
    tbz w24, #4, 21f                    ; not on its first tick
    mov w9, #7
    str w9, [x19, #PJ_SHAKE]
21: orr w24, w24, #PJF_GROUND
    str w24, [x19, #PJ_FLAGS]
3:  ldr w9, [x19, #PJ_SHAKE]
    cmp w9, #0
    b.le 31f
    sub w9, w9, #1
    str w9, [x19, #PJ_SHAKE]
31: ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.le 33f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 32f
    mov x0, x19
    bl _ent_in_rain
    cbz w0, 33f
32: str wzr, [x19, #EN_FIRE]
33: tbnz w24, #8, Lar_fly
    tbz w24, #0, Lar_fly
; ---- stuck
    ldr w9, [x19, #PJ_LAST]
    cmp w9, w23
    b.eq 34f
    bl Lnothing_holds
    cbz w0, 34f
    ; its block is gone: it drops with up to a fifth of the speed it has, which is none unless something pushed it
    and w24, w24, #~PJF_GROUND
    str w24, [x19, #PJ_FLAGS]
    LD s8, F_p2
.irp k, 0, 8, 16
    add x0, x19, #EN_RNG
    bl _lr_float
    fmul s0, s0, s8
    fcvt d0, s0
    ldr d1, [x19, #EN_VEL+\k]
    fmul d1, d1, d0
    str d1, [x19, #EN_VEL+\k]
.endr
    str wzr, [x19, #PJ_LIFE]
    b 35f
34: cmp w22, #K_TRIDENT                 ; a loyal trident waits forever
    b.ne 341f
    ldr w9, [x19, #PJ_PUNCH]
    ldr w10, [x19, #EN_PICKUP]
    cmp w9, #0
    ccmp w10, #PK_YES, #0, gt
    b.eq 35f
341: ldr w9, [x19, #PJ_LIFE]
    add w9, w9, #1
    str w9, [x19, #PJ_LIFE]
    cmp w9, #1200
    b.ge Lgone
35: ldr w9, [x19, #PJ_GROUNDT]
    add w9, w9, #1
    str w9, [x19, #PJ_GROUNDT]
    cmp w9, #600
    b.lt Lend
    tbz w24, #5, Lend                   ; PJF_TIPPED: the potion has dried up
    and w24, w24, #~PJF_TIPPED
    str w24, [x19, #PJ_FLAGS]
    ID 9, I_ARROW
    str w9, [x19, #EN_STACK+SK_ITEM]
    ldr x0, [x19, #EN_STACK+SK_COMP]
    cbz x0, Lend
    str xzr, [x19, #EN_STACK+SK_COMP]
    bl _item_comp_release
    b Lend
; ---- in flight
Lar_fly:
    str wzr, [x19, #PJ_GROUNDT]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 1f
    ldr s0, [x21, #KT_WATER]
    bl Lscale_vel
1:  fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    tbz w24, #8, 2f
    fneg d0, d0                         ; a returning trident flies backwards
    fneg d2, d2
2:  bl Lturn
    add x0, sp, #TK_FROM
    bl Lleft_owner
    LOADV d0, d1, d2, sp, TK_FROM
    fadd d0, d0, d8
    fadd d1, d1, d9
    fadd d2, d2, d10
    STOREV d0, d1, d2, sp, TK_TO
    ldr w24, [x19, #PJ_FLAGS]
    tbz w24, #8, 3f
    bl Lset_pos
    b Lar_finish
3:  mov x0, x20
    add x1, sp, #TK_FROM
    add x2, sp, #TK_TO
    add x3, sp, #TK_RH
    bl _xpl_ray
    str w0, [sp, #TK_BLOCK]
    mov x23, #0
    tbnz w24, #3, 4f                    ; a trident that hit someone hits nobody else
    bl Lmargin
    add x0, sp, #TK_FROM
    add x1, sp, #(TK_RH+RH_LOC)
    add x2, sp, #TK_HIT
    mov w3, #1
    bl Lsearch
    mov x23, x0
4:  add x9, sp, #TK_HIT
    add x10, sp, #(TK_RH+RH_LOC)
    cmp x23, #0
    csel x9, x9, x10, ne
    LOADV d0, d1, d2, x9, 0
    bl Lset_pos
    cbz x23, 6f
    ldr w9, [x19, #PJ_PIERCE]
    cmp w9, #0
    b.le 5f
    ldr w10, [x19, #PJ_NHIT]
    cmp w10, w9
    b.gt Lgone
    mov x0, x23
    bl Lt_id
    ldr w10, [x19, #PJ_NHIT]
    cmp w10, #6                         ; Piercing ends at IV, so five are enough
    b.hs 5f
    add x11, x19, #PJ_HIT
    str w0, [x11, w10, uxtw #2]
    add w10, w10, #1
    str w10, [x19, #PJ_NHIT]
5:  bl Larrow_entity                    ; w0 1: it is gone
    cbnz w0, Lgone
    b Lar_finish
6:  ldr w9, [sp, #TK_BLOCK]
    cbz w9, Lar_finish
    bl Larrow_block
Lar_finish:
    ldr w24, [x19, #PJ_FLAGS]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 1f
    ldr s0, [x21, #KT_AIR]
    bl Lscale_vel
1:  mov w9, #(PJF_NOPHYS|PJF_GROUND)
    tst w24, w9
    b.ne 2f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_NOGRAV
    b.ne 2f
    ldr d0, [x19, #EN_VEL+8]
    ldr d1, [x21, #KT_GRAV]
    fsub d0, d0, d1
    str d0, [x19, #EN_VEL+8]
2:  bl Lsplash_in
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.le 3f
    sub w9, w9, #1
    str w9, [x19, #EN_FIRE]
3:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INLAVA                 ; Entity.lavaIgnite: 15 seconds
    b.eq 4f
    mov w9, #300
    str w9, [x19, #EN_FIRE]
4:  ldr w24, [x19, #PJ_FLAGS]
    orr w24, w24, #PJF_TICKED
    str w24, [x19, #PJ_FLAGS]
    b Lflown_dry

; w0 state, position x19, cell TK_RH+RH_POS of the tick's frame -> w0 1 if a collision box holds the position
Linside_block:
    add x13, sp, #(TK_RH+RH_POS)
    SUB 16
    str x13, [sp, #16]
    bl _xpl_boxes
    ldr x13, [sp, #16]
    LOADV d0, d1, d2, x19, EN_POS
    ldp w9, w10, [x13]
    ldr w11, [x13, #8]
    scvtf d3, w9
    scvtf d4, w10
    scvtf d5, w11
1:  cbz w1, 8f
    sub w1, w1, #1
    ldp d16, d17, [x0]
    ldp d18, d19, [x0, #16]
    ldp d20, d21, [x0, #32]
    add x0, x0, #48
    fadd d16, d16, d3
    fadd d17, d17, d4
    fadd d18, d18, d5
    fadd d19, d19, d3
    fadd d20, d20, d4
    fadd d21, d21, d5
    fcmp d0, d16
    fccmp d1, d17, #1, ge
    fccmp d2, d18, #1, ge
    b.lt 1b
    fcmp d0, d19
    b.pl 1b
    fcmp d1, d20
    b.pl 1b
    fcmp d2, d21
    b.pl 1b
    mov w0, #1
    RETSUB 16
8:  mov w0, #0
    RETSUB 16

; -> w0 1 when no collision box comes within 0.06 of x19 (AbstractArrow.shouldFall)
Lnothing_holds:
    ENTER 64
    LOADV d0, d1, d2, x19, EN_POS
    LD d3, Lsix_c
    mov x9, sp
.irp r, d0, d1, d2
    fsub d4, \r, d3
    fadd d5, \r, d3
    str d5, [x9, #24]
    str d4, [x9], #8
.endr
    ldp d0, d1, [sp]
    ldp d2, d3, [sp, #16]
    ldp d4, d5, [sp, #32]
    fcvtms w23, d0
    fcvtms w24, d1
    sub w24, w24, #1                    ; tall shapes reach up from below
    fcvtms w25, d2
    fcvtms w26, d3
    fcvtms w27, d4
    fcvtms w28, d5
    str w23, [sp, #48]
    str w25, [sp, #52]
1:  ldr w25, [sp, #52]
2:  ldr w23, [sp, #48]
3:  mov x0, x20
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _lvl_get
    cbz w0, 6f
    bl _xpl_boxes
    scvtf d3, w23
    scvtf d4, w24
    scvtf d5, w25
4:  cbz w1, 6f
    sub w1, w1, #1
    ldp d16, d17, [x0]
    ldp d18, d19, [x0, #16]
    ldp d20, d21, [x0, #32]
    add x0, x0, #48
    fadd d16, d16, d3
    fadd d17, d17, d4
    fadd d18, d18, d5
    fadd d19, d19, d3
    fadd d20, d20, d4
    fadd d21, d21, d5
    LD d7, Lm7
.macro APART lo, hi, at
    ldr d0, [sp, #\at]
    ldr d1, [sp, #\at+24]
    fmaxnm d0, d0, \lo
    fminnm d1, d1, \hi
    fsub d0, d1, d0
    fcmp d0, d7
    b.le 4b
.endm
    APART d16, d19, 0
    APART d17, d20, 8
    APART d18, d21, 16
    mov w0, #0
    LEAVE
6:  add w23, w23, #1
    cmp w23, w26
    b.le 3b
    add w25, w25, #1
    cmp w25, w28
    b.le 2b
    add w24, w24, #1
    cmp w24, w27
    b.le 1b
    mov w0, #1
    LEAVE

; 1.2 / (nextFloat * 0.2 + 0.9) from the own random -> s4
Lhit_pitch:
    SUB
    add x0, x19, #EN_RNG
    bl _lr_float
    LD s1, F_p2
    fmul s0, s0, s1
    LD s1, F_p9
    fadd s0, s0, s1
    LD s1, F_1p2
    fdiv s4, s1, s0
    RETSUB

; Arrow x19 meets the block in the tick's TK_RH: backs off by 0.05 along each axis it moved on, and sticks
Larrow_block:
    add x23, sp, #TK_RH
    SUB
    ldr w9, [x23, #RH_STATE]
    str w9, [x19, #PJ_LAST]
    ldr w10, [x19, #EN_FIRE]
    cmp w10, #0
    b.le 1f
    mov w0, w9                          ; a burning arrow lights TNT; candles and campfires are the hook's
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ID 10, B_TNT
    cmp w9, w10
    b.ne 1f
    bl Lmay_grief
    cbz w0, 1f
    mov x0, x20
    ldp w1, w2, [x23, #RH_POS]
    ldr w3, [x23, #RH_POS+8]
    ldr w4, [x19, #EN_OWNER]
    bl _tnt_light
1:  HOOK PH_BLOCKHIT, 2f
    mov x1, x19
    mov x2, x23
    blr x9
2:  cmp w22, #K_TRIDENT                 ; Channeling, when it is a lightning rod
    b.ne 3f
    mov x0, x19
    mov x1, x23
    bl _bolt_channel_rod
3:  mov x1, x23
    bl Lland_block
    LD s4, F_p05
    fcvt d4, s4
    movi d7, #0
    fmov d5, #1.0
    fneg d6, d5
.irp k, 0, 8, 16
    ldr d0, [x19, #EN_VEL+\k]
    ldr d1, [x19, #EN_POS+\k]
    fcmp d0, #0.0
    fcsel d2, d5, d7, gt                ; signum
    fcsel d2, d6, d2, mi
    fmul d2, d2, d4
    fsub d1, d1, d2
    str d1, [x19, #EN_POS+\k]
.endr
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    mov x0, x19
    bl _ent_moved
    bl Lhit_pitch
    ID 1, S_ARROWHIT
    ID 9, S_TRIDENTGROUND
    cmp w22, #K_TRIDENT
    csel w1, w9, w1, eq
    bl Lsound
    ldr w9, [x19, #PJ_FLAGS]
    orr w9, w9, #PJF_GROUND
    and w9, w9, #~PJF_CRIT
    str w9, [x19, #PJ_FLAGS]
    mov w9, #7
    str w9, [x19, #PJ_SHAKE]
    str wzr, [x19, #PJ_PIERCE]
    str wzr, [x19, #PJ_NHIT]
    RETSUB

; -> w0 1 if x19 may change blocks: a mob's needs mob griefing (Projectile.mayInteract)
Lmay_grief:
    SUB
    bl Lowner
    cmp x0, #1
    b.ls 1f
    ADR x9, _xpl_rules
    ldr w9, [x9]
    and w0, w9, #XR_GRIEF
    RETSUB
1:  mov w0, #1
    RETSUB

; The player's arrow x19 hurt x23 (x25 attacker, w22 K_*): killed_by_arrow. A piercing one tells of all it killed so far at every hurt,
; any other only of what it kills. Of the weapon only its item is known
.set AK_LIST, SK_SIZE
Lae_adv:
    ENTER SK_SIZE+6*8
    cmp x25, #1
    b.ne 9f
    cmp x23, #1
    b.eq 9f
    cmp w22, #K_TRIDENT
    b.eq 9f
    mov x0, x23
    bl Lt_living
    cbz w0, 9f
    ldr s0, [x23, #EN_HEALTH]
    fcmp s0, #0.0
    cset w24, ls
    mov w20, #0                         ; how many
    add x21, sp, #AK_LIST
    ldr w9, [x19, #PJ_PIERCE]
    cmp w9, #0
    b.gt 1f
    cbz w24, 9f
    str x23, [x21]
    mov w20, #1
    b 4f
1:  ldr w26, [x19, #PJ_NHIT]            ; the last of them is this one
    ldrh w27, [x19, #PJ_KILLED]
    cbz w24, 2f
    sub w9, w26, #1
    mov w10, #1
    lsl w10, w10, w9
    orr w27, w27, w10
    strh w27, [x19, #PJ_KILLED]
2:  add x28, x19, #PJ_HIT
3:  cbz w26, 4f
    sub w26, w26, #1
    ldr w0, [x28], #4
    tst w27, #1
    lsr w27, w27, #1
    b.eq 3b
    bl _ent_by_id                       ; one that died long ago is gone
    cbz x0, 3b
    str x0, [x21, w20, uxtw #3]
    add w20, w20, #1
    b 3b
4:  ldrh w9, [x19, #PJ_WEAPON]
    cmp w9, #0
    cset w10, ne
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp w9, w10, [sp, #SK_ITEM]
    mov x0, x21
    mov w1, w20
    mov x2, sp
    bl _adv_arrow
9:  LEAVE

; Arrow or trident x19 hits target x23 -> w0 1 when it is used up (AbstractArrow.onHitEntity, ThrownTrident)
Larrow_entity:
    ENTER 32
    bl Lowner
    mov x25, x0                         ; attacker
    mov w26, #0                         ; enderman
    mov w27, #0                         ; fire it had, plus 1
    cmp x23, #1
    b.eq 1f
    ldr w9, [x23, #EN_TYPE]
    ID 10, T_ENDERMAN
    cmp w9, w10
    cset w26, eq
1:  HOOK PH_DEFLECT, 2f
    mov x1, x23
    mov x2, x19
    blr x9
    cbz w0, 2f
    mov x0, x23
    bl Lt_id
    bl Lreverse_half
    ldr w9, [x19, #PJ_NHIT]             ; it did not go through
    cbz w9, 11f
    sub w9, w9, #1
    str w9, [x19, #PJ_NHIT]
11: mov w0, #0
    LEAVE
2:  cmp w22, #K_TRIDENT
    b.ne 3f
    fmov s8, #8.0
    cmp x23, #1
    b.ls 21f
    add x0, x19, #EN_STACK              ; Impaling
    ldr w1, [x23, #EN_TYPE]
    bl _ench_impaling
    fadd s8, s8, s0
21: ID 24, D_TRIDENT
    ldr w9, [x19, #PJ_FLAGS]
    orr w9, w9, #PJF_DEALT
    str w9, [x19, #PJ_FLAGS]
    b 5f
3:  ID 24, D_ARROW
    LOADV d0, d1, d2, x19, EN_VEL       ; ceil(speed * base), then up to half again and one for a critical
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmul d2, d2, d2
    fadd d0, d0, d2
    fsqrt d0, d0
    ldr d1, [x19, #PJ_BASE]
    fmul d0, d0, d1
    movi d1, #0
    fmaxnm d0, d0, d1
    LD d1, Lintmax
    fminnm d0, d0, d1
    fcvtps w28, d0
    ldr w9, [x19, #PJ_FLAGS]
    tbz w9, #2, 4f
    add x0, x19, #EN_RNG
    lsr w1, w28, #1
    add w1, w1, #2
    bl _lr_bound
    adds w28, w28, w0
    b.vc 4f
    mov w28, #0x7fffffff
4:  scvtf s8, w28
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.le 5f
    cbnz w26, 5f
    mov x0, x23
    bl Lt_fireptr
    cbz x1, 5f
    mov x28, x1
    ldr w27, [x1]
    mov w9, #100
    cmp w27, w9
    csel w9, w27, w9, gt
    str w9, [x1]
    add w27, w27, #1
5:  LOADV d0, d1, d2, x19, EN_POS
    bl Lland_hit
    mov x0, x23
    mov w1, w24
    fmov s0, s8
    mov x2, x25
    bl Lt_hurt
    cbz w0, Lae_refused
    bl Lae_adv
    mov w0, #0
    cbnz w26, Lae_out                   ; an enderman was hurt: the arrow flies on
    cmp w22, #K_TRIDENT
    b.ne 53f
    mov x0, x19                         ; Channeling
    mov x1, x23
    bl _bolt_channel
    b Lae_trident
53: cmp x23, #1                         ; one that does not pierce stays in the player's body (view.s)
    b.ne 52f
    mov x0, x19
    bl _arrow_told                      ; and its shooter hears it
    ldrsb w9, [x19, #PJ_PIERCE]
    cmp w9, #0
    b.gt 52f
    mov w0, #0
    bl _view_stick
52:
    mov x0, x23
    bl Lt_living
    cbz w0, 7f
    ; Punch
    ldr w9, [x19, #PJ_PUNCH]
    cmp w9, #0
    b.le 6f
    movi d0, #0
    HOOK PH_KBRES, 51f
    mov x1, x23
    blr x9
51: fmov d1, #1.0
    fsub d1, d1, d0
    movi d0, #0
    fmaxnm d1, d1, d0
    ldr w9, [x19, #PJ_PUNCH]
    scvtf d2, w9
    LD d3, Lp6d
    fmul d2, d2, d3
    fmul d2, d2, d1
    ldr d0, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+16]
    fmul d4, d0, d0
    fmul d5, d3, d3
    fadd d4, d4, d5
    fsqrt d4, d4
    LD d5, Lm6
    fcmp d4, d5
    b.le 6f
    fcmp d2, #0.0
    b.le 6f
    fdiv d2, d2, d4
    fmul d0, d0, d2
    fmul d2, d3, d2
    LD d1, Ltenth
    mov x0, x23
    bl Lt_push
6:  bl Larrow_effects
7:  bl Lhit_pitch
    ID 1, S_ARROWHIT
    bl Lsound
    ldr w9, [x19, #PJ_PIERCE]
    cmp w9, #0
    cset w0, le
Lae_out:
    LEAVE
Lae_refused:
    cbz w27, 1f                         ; the fire goes with the refusal
    sub w27, w27, #1
    str w27, [x28]
1:  cmp w22, #K_TRIDENT
    b.eq Lae_trident
    ; ProjectileDeflection.REVERSE at a tenth of the speed; one that has none left drops as an item
    LD d3, Lmtenth
    LOADV d0, d1, d2, x19, EN_VEL
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    STOREV d0, d1, d2, x19, EN_VEL
    bl Lspin
    LOADV d0, d1, d2, x19, EN_VEL
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmul d2, d2, d2
    fadd d0, d0, d2
    LD d1, Lm7
    fcmp d0, d1
    mov w0, #0
    b.pl Lae_out
    ldr w9, [x19, #EN_PICKUP]
    cmp w9, #PK_YES
    b.ne 2f
    ldr w9, [x19, #EN_STACK+SK_ITEM]
    cbz w9, 2f
    LOADV d0, d1, d2, x19, EN_POS
    LD d3, Ltenth
    fadd d1, d1, d3
    mov x0, x20
    add x1, x19, #EN_STACK
    bl _ent_drop
2:  mov w0, #1
    LEAVE
Lae_trident:
    ID 1, S_TRIDENTHIT
    fmov s4, #1.0
    bl Lsound
    bl Lspin
    LD d3, Lm001
    LD d4, Lmtenth
    LOADV d0, d1, d2, x19, EN_VEL
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d3
    STOREV d0, d1, d2, x19, EN_VEL
    mov w0, #0
    LEAVE

; x19 turns by 170 to 190 degrees, one float from its own random
Lspin:
    SUB
    add x0, x19, #EN_RNG
    bl _lr_float
    LD s1, F_20
    fmul s0, s0, s1
    LD s1, F_170
    fadd s0, s1, s0
    ldr s1, [x19, #EN_YAW]
    fadd s0, s1, s0
    str s0, [x19, #EN_YAW]
    RETSUB

; w0 id of what turns x19 back at half speed. Once per deflector (Projectile.deflect).
; -> w0 1 if it turned
Lreverse_half:
    ldr w9, [x19, #PJ_DEFL]
    cmp w9, w0
    b.eq 1f
    SUB
    str w0, [x19, #PJ_DEFL]
    fmov d3, #-0.5
    LOADV d0, d1, d2, x19, EN_VEL
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    STOREV d0, d1, d2, x19, EN_VEL
    bl Lspin
    ldr d0, [x19, #PJ_ACCEL]            ; onDeflection, not by an attack
    fmov d1, #0.5
    fmul d0, d0, d1
    str d0, [x19, #PJ_ACCEL]
    mov w0, #1
    RETSUB
1:  mov w0, #0
    ret

; Potion effects of arrow x19 on target x23
Larrow_effects:
    ENTER (16*EI_SIZE + 16)
    ldr w9, [x19, #PJ_FLAGS]
    tbz w9, #6, 1f                      ; spectral: Glowing for 200 ticks
    ID 9, E_GLOWING
    mov w10, #200
    stp w9, wzr, [sp]
    mov w11, #6
    stp w10, w11, [sp, #8]
    mov x1, sp
    bl Lgive
1:  ldr w9, [x19, #EN_DATA0+EI_ID]
    cbz w9, 2f
    add x9, x19, #EN_DATA0
    ldr q0, [x9]
    ldr w9, [x9, #EI_ID]
    str q0, [sp]
    sub w9, w9, #1
    str w9, [sp]
    mov x1, sp
    bl Lgive
2:  ldr w9, [x19, #PJ_FLAGS]
    tbz w9, #5, 9f                      ; tipped: an eighth of the potion's time
    mov x2, sp
    bl Lstack_effects
    mov w24, w0
    mov x25, sp
    LD s8, F_eighth
3:  cmp w24, #0
    b.le 9f
    mov x1, x25
    fmov s0, s8
    fmov d1, #1.0
    bl Lapply_effect
    add x25, x25, #EI_SIZE
    sub w24, w24, #1
    b 3b
9:  LEAVE

; Effects of the item of x19 into the EI[16] at x2 -> w0 count (-1 water), w1 colour
Lstack_effects:
    SUB
    HOOK PH_EFFECTS, 1f
    add x1, x19, #EN_STACK
    blr x9
    RETSUB
1:  mov w0, #0
    mov w1, #-1
    RETSUB

; target x23 gets the timed effect x1 (EI*)
Lgive:
    SUB
    cmp x23, #1
    b.eq 1f
    mov x9, x1
    mov x0, x23
    ldp w1, w2, [x9]
    ldp w3, w4, [x9, #EI_DUR]
    bl _ent_add_effect
    RETSUB
1:  str x1, [sp, #-16]!
    bl Lplayer
    ldr x1, [sp], #16
    cbz x0, 2f
    ldr x0, [x0, #XP_VT]
    cbz x0, 2f
    bl _vit_effect_add
2:  RETSUB

; One potion effect x1 (EI*) from x19 on target x23. s0 scale of the duration, d1 strength 0..1 of the hit.
; Instant ones: (strength * (base << amplifier) + 0.5), 4 for healing and 6 for harm, swapped for the undead.
; Timed ones last (strength * duration * scale + 0.5) ticks; with a strength below 1, 20 ticks or less are dropped.
Lapply_effect:
    ENTER 16
    mov x24, x1
    fmov s8, s0
    fmov d9, d1
    ldp w9, w10, [x24, #EI_ID]
    ID 11, E_HEAL
    ID 12, E_HARM
    cmp w9, w11
    cset w13, eq                        ; heals
    ccmp w9, w12, #4, ne
    b.ne 5f
    str w10, [sp]
    cmp x23, #1
    b.eq 1f
    mov w25, w13
    ID 0, G_UNDEAD
    ldr w1, [x23, #EN_TYPE]
    bl _tag_has
    eor w13, w25, w0
1:  ldr w10, [sp]
    mov w9, #6
    mov w11, #4
    cmp w13, #0
    csel w9, w11, w9, ne
    lsl w9, w9, w10
    scvtf d0, w9
    fmul d0, d9, d0
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtzs w9, d0
    scvtf s10, w9
    cbz w13, 3f
    ; heal
    cmp x23, #1
    b.ne 2f
    bl Lplayer
    ldr x0, [x0, #XP_VT]
    cbz x0, 9f
    fmov s0, s10
    bl _vit_heal
    b 9f
2:  mov x0, x23
    fmov s0, s10
    bl _ent_heal
    b 9f
3:  bl Lowner
    mov x2, x0
    ID 1, D_IMAGIC
    mov x0, x23
    fmov s0, s10
    bl Lt_hurt
    b 9f
5:  ldr q0, [x24]
    str q0, [sp]
    ldr w9, [x24, #EI_DUR]
    cmn w9, #1
    b.eq 6f                             ; infinite stays
    scvtf d0, w9
    fmul d0, d9, d0
    fcvt d1, s8
    fmul d0, d0, d1
    fmov d2, #1.0
    fcmp d9, d2
    b.eq 51f
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtzs w9, d0
    cmp w9, #20
    b.le 9f
    b 52f
51: fcvtms w9, d0                       ; full strength: MobEffectInstance.withScaledDuration, at least 1
    cmp w9, #1
    csinc w9, w9, wzr, gt
52: str w9, [sp, #EI_DUR]
6:  mov x1, sp
    bl Lgive
9:  LEAVE

; ---------------------------------------------------------------- thrown things (projectiles.rs tick_inner)
Ltick_thrown:
    cmp w22, #K_PEARL
    b.ne 12f
    ADR x9, _sv_dead                    ; ThrownEnderpearl.tick: a dead player's is gone in place of its tick
    ldr w9, [x9]
    cbz w9, 12f
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    ldr w10, [x19, #EN_OWNER]
    cmp w9, w10
    b.ne 12f
    RULE_OFF 9, RB_PEARLS_VANISH, 12f
    b Lgone
12: cmp w22, #K_SPIT
    b.ne 1f
    mov x0, x19                         ; llama spit is gone in water
    bl _ent_fluids
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne Lgone
    b 2f
1:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_NOGRAV
    b.ne 11f
    ldr d0, [x19, #EN_VEL+8]
    ldr d1, [x21, #KT_GRAV]
    fsub d0, d0, d1
    str d0, [x19, #EN_VEL+8]
11: ldp s0, s1, [x21, #KT_AIR]
    tst w9, #EF2_INWATER
    fcsel s0, s1, s0, ne
    bl Lscale_vel
2:  LOADV d0, d1, d2, x19, EN_VEL
    bl Lturn
    cmp w22, #K_SPIT
    b.ne 3f
    add x0, sp, #TK_FROM
    bl Lleft_owner
3:  bl Ltrace
    cmp w22, #K_SPIT
    b.eq 4f
    mov x0, x1
    bl Lleft_owner
4:  cbz x23, 5f
    cmp w22, #K_SPIT
    b.eq 41f
    LOADV d0, d1, d2, sp, TK_HIT
    bl Lset_pos
41: HOOK PH_DEFLECT, 42f
    mov x1, x23
    mov x2, x19
    blr x9
    cbz w0, 42f
    mov x0, x23
    bl Lt_id
    bl Lreverse_half                    ; the same one again: neither turned nor hit
    cmp w22, #K_SPIT
    b.eq 6f
    b Lflew
42: LOADV d0, d1, d2, sp, TK_HIT
    bl Lland_hit
    bl Lthrown_entity
    cmp w22, #K_SPIT
    b.eq 6f
    b Lgone
5:  ldr w9, [sp, #TK_BLOCK]
    cbz w9, 6f
    LOADV d0, d1, d2, sp, (TK_RH+RH_LOC)
    bl Lset_pos
    bl Lthrown_block
    b Lgone
6:  cmp w22, #K_SPIT
    b.ne 7f
    bl Lspit_touches
    cbnz w0, Lgone
7:  LOADV d0, d1, d2, sp, TK_TO
    bl Lset_pos
    cmp w22, #K_SPIT
    b.ne Lflown
    ldr s0, [x21, #KT_AIR]              ; spit slows and falls after it moved
    bl Lscale_vel
    ldr d0, [x19, #EN_VEL+8]
    ldr d1, [x21, #KT_GRAV]
    fsub d0, d0, d1
    str d0, [x19, #EN_VEL+8]
    b Lflown_dry

; The flight of this tick in the tick's frame: TK_TO, the block hit TK_RH and TK_BLOCK, entity x23 at TK_HIT.
; -> x1 where the flight ends
Ltrace:
    add x24, sp, #0
    SUB
    LOADV d0, d1, d2, x24, TK_FROM
    LOADV d3, d4, d5, x19, EN_VEL
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    STOREV d0, d1, d2, x24, TK_TO
    mov x0, x20
    add x1, x24, #TK_FROM
    add x2, x24, #TK_TO
    add x3, x24, #TK_RH
    bl _xpl_ray
    str w0, [x24, #TK_BLOCK]
    bl Lmargin
    add x0, x24, #TK_FROM
    add x1, x24, #(TK_RH+RH_LOC)
    add x2, x24, #TK_HIT
    mov w3, #0
    bl Lsearch
    mov x23, x0
    add x1, x24, #(TK_RH+RH_LOC)
    add x9, x24, #TK_HIT
    cmp x23, #0
    csel x1, x9, x1, ne
    RETSUB

; -> w0 1 if a cell under the corners of the spit's box is not air (its box where the tick began)
Lspit_touches:
    add x24, sp, #TK_FROM
    ENTER 32
    fmov d8, #0.125
    mov w23, #0
1:  LOADV d0, d1, d2, x24, 0
    fneg d3, d8
    tst w23, #1
    fcsel d4, d3, d8, eq
    fadd d0, d0, d4
    tst w23, #2
    fcsel d4, d3, d8, eq
    fadd d1, d1, d4
    fadd d1, d1, d8
    tst w23, #4
    fcsel d4, d3, d8, eq
    fadd d2, d2, d4
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x20
    bl _lvl_get
    cbz w0, 2f
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    mov w0, #1
    tbz w9, #11, 3f
2:  add w23, w23, #1
    cmp w23, #8
    b.lo 1b
    mov w0, #0
3:  LEAVE

; Thrown thing x19 hits target x23
Lthrown_entity:
    SUB
    bl Lowner
    mov x2, x0
    ID 1, D_THROWN
    movi d0, #0
    cmp w22, #K_SPIT
    b.eq 3f
    cmp w22, #K_XPBOTTLE
    b.hs 2f                             ; bottles and potions do not hurt by themselves
    cmp w22, #K_ICEBALL
    b.ne 11f
    LOADV d1, d2, d3, x19, EN_VEL       ; IceBall.getDamage: ceil(speed * 1.3F), at most Integer.MAX_VALUE
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d1, d1, d2
    fmul d3, d3, d3
    fadd d1, d1, d3
    fsqrt d1, d1
    fcvt s0, d1
    LD s1, F_1p3
    fmul s0, s0, s1
    LD d1, Lintmax
    fcvt s1, d1
    fminnm s0, s0, s1
    frintp s0, s0
    b 1f
11: cmp w22, #K_SNOWBALL
    b.ne 1f
    cmp x23, #1
    b.eq 1f
    ldr w9, [x23, #EN_TYPE]
    ID 10, T_BLAZE
    cmp w9, w10
    b.ne 1f
    fmov s0, #3.0
1:  mov x0, x23
    bl Lt_hurt
2:  mov x0, x23
    mov x1, #0
    bl Lthrown_any
    RETSUB
3:  cbz x2, 4f                          ; spit needs a llama behind it
    fmov s0, #1.0
    ID 1, D_SPIT
    mov x0, x23
    bl Lt_hurt
4:  RETSUB
Lthrown_block:
    add x1, sp, #TK_RH
    SUB 16
    str x1, [sp, #16]
    HOOK PH_BLOCKHIT, 1f
    mov x2, x1
    mov x1, x19
    blr x9
1:  ldr x1, [sp, #16]
    bl Lland_block
    ldr x1, [sp, #16]
    cmp w22, #K_SPIT
    b.eq 2f
    mov x0, #0
    bl Lthrown_any
2:  RETSUB 16

; x19 breaks: x0 target or 0, x1 RH* or 0
Lthrown_any:
    ENTER 48
    mov x23, x0
    mov x24, x1
    HOOK PH_FX, 1f
    mov x1, x19
    mov w2, #FX_BREAK
    blr x9
1:  cmp w22, #K_ICEBALL
    b.eq Lbreak_ice
    cmp w22, #K_EGG
    b.eq Lbreak_egg
    cmp w22, #K_PEARL
    b.eq Lbreak_pearl
    cmp w22, #K_XPBOTTLE
    b.eq Lbreak_xp
    b.lo 9f
    mov x0, x23
    mov x1, x24
    bl Lsplash
9:  LEAVE

; ThrowableBallProjectile.onHit: the sound, its pitch from the level's random
Lbreak_ice:
    add x0, x20, #LVL_RNG
    bl _lr_float
    LD s1, F_p4
    LD s2, F_p8
    fmul s0, s0, s1
    fadd s0, s0, s2
    fdiv s4, s1, s0
    fmov s3, #0.5
    LOADV d0, d1, d2, x19, EN_POS
    ID 1, S_ICEBREAK
    mov x0, x20
    bl _lvl_sound
    b 9b

; one egg in eight hatches, one of those in 32 four chicks
Lbreak_egg:
    add x0, x19, #EN_RNG
    mov w1, #8
    bl _lr_bound
    cbnz w0, 9b
    add x0, x19, #EN_RNG
    mov w1, #32
    bl _lr_bound
    cmp w0, #0
    mov w25, #1
    mov w9, #4
    csel w25, w9, w25, eq
2:  LOADV d0, d1, d2, x19, EN_POS
    mov x0, x20
    ID 1, T_CHICKEN
    bl _ent_spawn
    cbz x0, 9b
    mov x26, x0
    ldr w9, [x26, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x26, #EN_FLAGS]
    ldr s0, [x19, #EN_YAW]
    str s0, [x26, #EN_YAW]
    HOOK PH_HATCH, 3f
    mov x1, x26
    mov x2, x19
    blr x9
3:  subs w25, w25, #1
    b.ne 2b
    b 9b

; the thrower goes to where the pearl was a tick ago, for 5 damage
Lbreak_pearl:
    mov w25, #32                        ; the portal particles draw first
2:  add x0, x19, #EN_RNG
    bl _lr_double
    add x0, x19, #EN_RNG
    bl _lr_gauss
    add x0, x19, #EN_RNG
    bl _lr_gauss
    subs w25, w25, #1
    b.ne 2b
    bl Lowner
    cbz x0, 9b
    mov x25, x0
    mov x26, #1
    cmp x0, #1
    b.ne 3f
    mov x0, x19                         ; the player may be in another dimension (portalent.s)
    GOT x16, _pe_pearl
    blr x16
    cbz x0, 9b
    mov x26, x0
3:  mov x0, x25
    bl Lt_living
    cbz w0, 6f
    add x0, x19, #EN_RNG
    bl _lr_float
    LD s1, F_p05
    fcmp s0, s1
    b.pl 5f
    ldr w9, [x20, #LVL_DIFFICULTY]
    cbz w9, 5f
    ADR x9, _xpl_rules
    ldr w9, [x9]
    tst w9, #XR_NOMONSTERS
    b.ne 5f
    mov x0, x26
    cmp x26, #1
    b.hi 4f
    mov x0, x25
    bl Lt_pos
4:  LOADV d0, d1, d2, x0, 0
    mov x0, x20
    ID 1, T_ENDERMITE
    bl _ent_spawn
5:
6:  cmp x26, #1                         ; from another dimension he is on his way, and hurt when he is here
    b.hi 9b
    LOADV d0, d1, d2, x19, EN_PREV
    HOOK PH_TELEPORT, 7f
    mov x1, x25
    mov x2, x19
    blr x9
    b 8f
7:  cmp x25, #1
    b.eq 8f                             ; the player moves only through the hook
    STOREV d0, d1, d2, x25, EN_POS
    str xzr, [x25, #EN_FALL]
    mov x0, x25
    bl _ent_moved
8:  mov x0, x25
    bl Lt_living
    cbz w0, 9b
    mov x0, x25
    ID 1, D_PEARL
    fmov s0, #5.0
    mov x2, #0
    bl Lt_hurt
    LOADV d0, d1, d2, x19, EN_PREV
    ID 1, S_TELEPORT
    fmov s3, #1.0
    fmov s4, #1.0
    mov x0, x20
    bl _lvl_sound
    b 9b

; w1 event, w5 data: at the block x19 is in
Levent:
    LOADV d0, d1, d2, x19, EN_POS
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    mov x0, x20
    b _lvl_event

; 3 + nextInt(5) + nextInt(5) experience from the level's random
Lbreak_xp:
    MOV32 w5, 0xFF385DC6
    mov w1, #2002
    bl Levent
    mov w5, #0
    mov w1, #1053
    bl Levent
    add x0, x20, #LVL_RNG
    mov w1, #5
    bl _lr_bound
    add w25, w0, #3
    add x0, x20, #LVL_RNG
    mov w1, #5
    bl _lr_bound
    add w25, w25, w0
    HOOK PH_XP, 9b
    mov w1, w25
    mov x2, x20
    LOADV d0, d1, d2, x19, EN_POS
    blr x9
    b 9b

; ---------------------------------------------------------------- potions (potions.rs)
; Splash or lingering potion x19 breaks on target x0 or block x1
.set SP_BOX, 0
.set SP_AREA, 48
.set SP_TBOX, 96
.set SP_EFF, 144            ; EI[16]
.set SP_LIST, 400
.set SP_CAP, 256
Lsplash:
    ENTER (SP_LIST + SP_CAP*8)
    mov x23, x0
    mov x24, x1
    add x2, sp, #SP_EFF
    bl Lstack_effects
    mov w25, w0                         ; count
    mov w26, w1                         ; colour
    ; the break: 2007 and 1054 with an instant effect, 2002 and 1053 without
    mov w27, #0
    add x10, sp, #SP_EFF
    ID 11, E_HEAL
    ID 12, E_HARM
    ID 13, E_SATURATION
    mov w9, w25
1:  cmp w9, #0
    b.le 2f
    ldr w14, [x10], #EI_SIZE
    cmp w14, w11
    ccmp w14, w12, #4, ne
    ccmp w14, w13, #4, ne
    csinc w27, w27, wzr, ne
    sub w9, w9, #1
    b 1b
2:  mov w1, #2002
    mov w9, #2007
    cmp w27, #0
    csel w1, w9, w1, ne
    mov w5, w26
    bl Levent
    mov w1, #1053
    cmp w27, #0
    cinc w1, w1, ne
    mov w5, #0
    bl Levent
    ; everyone within 4 blocks sideways and 2 up and down
    add x1, x19, #EN_POS
    add x2, sp, #SP_BOX
    bl Lself_box
    fmov d6, #4.0
    fmov d7, #2.0
    ldp d0, d1, [sp, #SP_BOX]
    ldp d2, d3, [sp, #SP_BOX+16]
    ldp d4, d5, [sp, #SP_BOX+32]
    fsub d0, d0, d6
    fsub d1, d1, d7
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d7
    fadd d5, d5, d6
    stp d0, d1, [sp, #SP_AREA]
    stp d2, d3, [sp, #SP_AREA+16]
    stp d4, d5, [sp, #SP_AREA+32]
    tbnz w25, #31, Lsplash_water
    cbz w25, 9f
    cmp w22, #K_LINGER
    b.eq Lsplash_cloud
    bl Lmargin
    fmov d8, d0
    bl Lsplash_targets
    mov w28, w0
    add x21, sp, #SP_LIST
3:  cbz w28, 9f
    sub w28, w28, #1
    ldr x23, [x21], #8
    ; distance between the potion's box and the target's, grown by the margin
    mov x0, x23
    add x2, sp, #SP_TBOX
    bl Lt_box
    bl Lsplash_dist
    fmov d1, #16.0
    fcmp d0, d1
    b.pl 3b
    fsqrt d0, d0
    fmov d1, #4.0
    fdiv d0, d0, d1
    fmov d1, #1.0
    fsub d9, d1, d0
    mov w26, w25
    add x27, sp, #SP_EFF
4:  mov x1, x27
    fmov s0, #1.0
    fmov d1, d9
    bl Lapply_effect
    add x27, x27, #EI_SIZE
    subs w26, w26, #1
    b.ne 4b
    b 3b
9:  LEAVE
Lsplash_cloud:
    add x9, x19, #EN_POS                ; at the feet of who was hit, else where it broke
    cbz x23, 1f
    mov x0, x23
    bl Lt_pos
    mov x9, x0
1:  LOADV d0, d1, d2, x9, 0
    mov x0, x20
    ldr w1, [x19, #EN_OWNER]
    add x2, x19, #EN_STACK
    bl _cloud_spawn
    b 9b
; A water bottle: hurts what fears water, puts out who burns, and douses blocks
Lsplash_water:
    cbz x24, 3f
    HOOK PH_DOUSE, 3f
    ldp w26, w27, [x24, #RH_POS]
    ldr w28, [x24, #RH_POS+8]
    ldr w9, [x24, #RH_FACE]
    ADR x10, Lfaces
    add x10, x10, w9, uxtw #2
    ldrsb w11, [x10]
    ldrsb w12, [x10, #1]
    ldrsb w13, [x10, #2]
    add w26, w26, w11
    add w27, w27, w12
    add w28, w28, w13
    ; the cell in front, the block itself, then around the cell: north, east, south, west
    eor w9, w9, #1
    str w9, [sp, #SP_EFF]
    ADR x25, Ldouse_order
    mov w24, #0
1:  ldrsb w9, [x25, w24, uxtw]
    cmn w9, #2
    b.ne 2f
    ldr w9, [sp, #SP_EFF]
2:  mov w2, w26
    mov w3, w27
    mov w4, w28
    tbnz w9, #31, 21f
    ADR x10, Lfaces
    add x10, x10, w9, uxtw #2
    ldrsb w11, [x10]
    ldrsb w12, [x10, #1]
    ldrsb w13, [x10, #2]
    add w2, w2, w11
    add w3, w3, w12
    add w4, w4, w13
21: HOOK PH_DOUSE, 3f
    mov x1, x19
    blr x9
    add w24, w24, #1
    cmp w24, #6
    b.lo 1b
3:  bl Lsplash_targets
    mov w28, w0
    add x21, sp, #SP_LIST
4:  cbz w28, 9b
    sub w28, w28, #1
    ldr x23, [x21], #8
    mov x0, x23
    bl Lt_pos
    LOADV d0, d1, d2, x0, 0
    LOADV d3, d4, d5, x19, EN_POS
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmul d2, d2, d2
    fadd d0, d0, d2
    fmov d1, #16.0
    fcmp d0, d1
    b.pl 4b
    cmp x23, #1
    b.eq 5f
    ldr w9, [x23, #EN_TYPE]
    ID 10, T_BLAZE
    ID 11, T_ENDERMAN
    ID 12, T_STRIDER
    ID 13, T_SNOWGOLEM
    cmp w9, w10
    ccmp w9, w11, #4, ne
    ccmp w9, w12, #4, ne
    ccmp w9, w13, #4, ne
    b.ne 5f
    bl Lowner
    mov x2, x0
    mov x0, x23
    ID 1, D_IMAGIC
    fmov s0, #1.0
    bl Lt_hurt
5:  mov x0, x23
    bl Lt_fireptr
    cbz x1, 4b
    ldr w9, [x1]
    cmp w9, #0
    csel w9, wzr, w9, gt
    str w9, [x1]
    b 4b
.section __TEXT,__const
Ldouse_order: .byte -1, -2, 2, 5, 3, 4
.text
; Living things in SP_AREA of the frame above -> list at SP_LIST, w0 count. The player first.
Lsplash_targets:
    mov x15, sp
    SUB 48
    stp x24, x25, [sp, #16]
    stp x26, x27, [sp, #32]
    str x15, [sp, #48]
    mov x24, x15
    mov x0, x20
    add x1, x24, #SP_AREA
    add x2, x24, #(SP_LIST+8)
    mov w3, #(SP_CAP-1)
    bl _ent_in_box
    mov w25, w0
    mov w26, #0
    add x27, x24, #(SP_LIST+8)
    bl Lplayer
    cbz x0, 1f
    ldr w9, [x0, #XP_FLAGS]
    tbnz w9, #0, 1f
    mov x0, #1
    add x2, x24, #SP_TBOX
    bl Lt_box
    add x0, x24, #SP_TBOX
    add x1, x24, #SP_AREA
    bl Lboxes_meet
    cbz w0, 1f
    mov x9, #1
    str x9, [x24, #SP_LIST]
    mov w26, #1
1:  cbz w25, 2f
    sub w25, w25, #1
    ldr x9, [x27], #8
    ldp s0, s1, [x9, #EN_HEALTH]
    fcmp s0, #0.0                       ; alive, and a thing that lives at all
    b.le 1b
    fcmp s1, #0.0
    b.le 1b
    add x10, x24, #SP_LIST
    str x9, [x10, w26, uxtw #3]
    add w26, w26, #1
    b 1b
2:  mov w0, w26
    ldp x24, x25, [sp, #16]
    ldp x26, x27, [sp, #32]
    RETSUB 48
; squared distance between SP_BOX and SP_TBOX grown by d8 (AABB.distanceToSqr) -> d0
Lsplash_dist:
    movi d0, #0
    movi d7, #0
    add x9, sp, #SP_BOX
    add x10, sp, #SP_TBOX
    mov w11, #3
1:  ldr d1, [x9]
    ldr d2, [x9, #24]
    ldr d3, [x10]
    ldr d4, [x10, #24]
    fsub d3, d3, d8
    fadd d4, d4, d8
    fsub d1, d1, d4
    fsub d3, d3, d2
    fmaxnm d1, d1, d3
    fmaxnm d1, d1, d7
    fmul d1, d1, d1
    fadd d0, d0, d1
    add x9, x9, #8
    add x10, x10, #8
    subs w11, w11, #1
    b.ne 1b
    ret

; ---------------------------------------------------------------- area effect clouds
; _cloud_spawn(LVL*, w1 owner id, const SK *potion or 0 for dragon's breath, d0 x, d1 y, d2 z) -> EN* or 0
FN _cloud_spawn
    ENTER
    mov x19, x2
    mov w2, w1
    ADR x9, Lkt+K_CLOUD*KT_SIZE
    ldr w1, [x9, #KT_TYPE]
    bl _proj_new
    cbz x0, 9f
    mov x20, x0
    fmov s0, #3.0
    str s0, [x20, #PC_RADIUS]
    mov w9, #10
    mov w10, #600
    str w9, [x20, #PC_WAIT]
    str w10, [x20, #PC_DURATION]
    fneg s1, s0
    scvtf s2, w10
    fdiv s1, s1, s2                     ; -radius / duration
    fmov s2, #-0.5
    str s1, [x20, #PC_PERTICK]
    str s2, [x20, #PC_ONUSE]
    mov w9, #20
    str w9, [x20, #PC_REAPPLY]
    fmov s0, #0.25
    str s0, [x20, #PC_SCALE]
    cbz x19, 1f
    ldp q0, q1, [x19]
    stp q0, q1, [x20, #EN_STACK]
    ldr x0, [x19, #SK_COMP]
    cbz x0, 2f
    bl _item_comp_retain
    b 2f
1:  fmov s0, #7.0                       ; dragon's breath grows from 3 to 7
    fmov s1, #3.0
    fsub s0, s0, s1
    mov w10, #600
    scvtf s2, w10
    fdiv s0, s0, s2
    str s0, [x20, #PC_PERTICK]
    str wzr, [x20, #PC_ONUSE]
    str wzr, [x20, #PC_WAIT]
    mov w9, #PJF_BREATH
    str w9, [x20, #PJ_FLAGS]
2:  mov x0, x20
    bl Lcloud_size
    mov x0, x20
9:  LEAVE
; x0 cloud: its box follows the radius
Lcloud_size:
    ldr s0, [x0, #PC_RADIUS]
    fadd s0, s0, s0
    fmov s1, #0.5
    stp s0, s1, [x0, #EN_WIDTH]
    b _ent_resized

; frame of Lct_puffs: PO of particle.s, then two colours f32[4], EI[16]
.set PF_COLOR, 112
.set PF_WHITE, 128
.set PF_EFF, 144
.set PF_SIZE, 400
.set CT_BOX, 0
.set CT_EFF, 48
.set CT_LIST, 304
.set CT_CAP, 256
Ltick_cloud:
    bl 1f
    cbnz w0, Lgone
    ldr w9, [x19, #PJ_FLAGS]
    tst w9, #PJF_BREATH
    b.eq Lend
    mov x0, x19
    bl _drg_puffs                       ; dragon.s
    b Lend
1:  ENTER (CT_LIST + CT_CAP*8)
    ldr w24, [x19, #EN_AGE]
    ldr w9, [x19, #PC_WAIT]
    ldr w10, [x19, #PC_DURATION]
    sub w11, w24, w9
    cmp w11, w10
    b.ge Lct_gone
    bl Lct_puffs
    ldr w9, [x19, #PC_WAIT]
    cmp w24, w9
    b.lt Lct_stay
    ldr s8, [x19, #PC_RADIUS]
    ldr s0, [x19, #PC_PERTICK]
    fcmp s0, #0.0
    b.eq 2f
    fadd s8, s8, s0
    bl Lct_radius
    cbnz w0, Lct_gone
2:  mov w9, #5
    udiv w10, w24, w9
    msub w10, w10, w9, w24
    cbnz w10, Lct_stay
    bl Lct_expire
    add x2, sp, #CT_EFF
    ldr w9, [x19, #PJ_FLAGS]
    tst w9, #PJF_BREATH
    b.eq 3f
    tst w9, #PJF_WEAK
    cset w11, eq
    ID 9, E_HARM                        ; breath: Instant Damage II, or I
    mov w10, #1
    stp w9, w11, [x2]
    stp w10, wzr, [x2, #8]
    mov w25, #1
    b 4f
3:  bl Lstack_effects
    mov w25, w0
    cmp w0, #0
    b.le Lct_stay
4:  add x1, x19, #EN_POS
    add x2, sp, #CT_BOX
    ldp s0, s1, [x19, #EN_WIDTH]
    bl _xpl_box
    mov x0, x20
    add x1, sp, #CT_BOX
    add x2, sp, #(CT_LIST+8)
    mov w3, #(CT_CAP-1)
    bl _ent_in_box
    mov w28, w0
    add x21, sp, #(CT_LIST+8)
    bl Lplayer
    cbz x0, 5f
    ldr w9, [x0, #XP_FLAGS]
    tbnz w9, #0, 5f
    ldp s0, s1, [x0, #XP_WIDTH]
    mov x1, x0
    add x2, sp, #CT_EFF+15*EI_SIZE-32   ; scratch: no potion has 13 effects
    bl _xpl_box
    mov x0, x2
    add x1, sp, #CT_BOX
    bl Lboxes_meet
    cbz w0, 5f
    mov x9, #1
    str x9, [x21, #-8]!
    add w28, w28, #1
5:  cbz w28, Lct_stay
    sub w28, w28, #1
    ldr x23, [x21], #8
    mov x0, x23
    bl Lt_living
    cbz w0, 5b
    mov x0, x23
    bl Lt_id
    mov w26, w0
    bl Lct_known
    cbnz w0, 5b
    mov x0, x23
    bl Lt_pos
    ldr d0, [x0]
    ldr d1, [x0, #16]
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmul s2, s8, s8
    fcvt d2, s2
    fcmp d0, d2
    b.gt 5b
    mov w0, w26
    bl Lct_remember
    mov w26, w25
    add x27, sp, #CT_EFF
6:  ldr s0, [x19, #PC_SCALE]
    fmov d1, #1.0
    ldr w9, [x27]                       ; instant effects count half in a cloud
    ID 10, E_HEAL
    ID 11, E_HARM
    cmp w9, w10
    ccmp w9, w11, #4, ne
    fmov d2, #0.5
    fcsel d1, d2, d1, eq
    mov x1, x27
    bl Lapply_effect
    add x27, x27, #EI_SIZE
    subs w26, w26, #1
    b.ne 6b
    ldr s0, [x19, #PC_ONUSE]
    fcmp s0, #0.0
    b.eq 5b
    fadd s8, s8, s0
    bl Lct_radius
    cbz w0, 5b
Lct_gone:
    mov w0, #1
    LEAVE
Lct_stay:
    mov w0, #0
    LEAVE
.data
.p2align 2
Lpuff: .long -1                         ; particle.s's number of entity_effect
.zerofill __DATA,__bss,Lpuffrng,LR_SIZE,4
.text
; Lct_puffs(x19 cloud of a potion, x20 its level, w24 its age): what the player sees of it in this tick, in the potion's colour:
; about one puff per square block of the disc; while it waits two near the middle now and then, some of them white.
; remote_projectiles.rs cloud_client_tick. No random number of the game is drawn. The breath of the dragon is _drg_puffs's
Lct_puffs:
    ENTER (PF_SIZE)
    ldr w9, [x19, #PJ_FLAGS]
    tst w9, #PJF_BREATH
    b.ne 9f
    ADR x9, Lpuff
    ldr w23, [x9]
    tbnz w23, #31, 9f
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLEVEL]
    cmp x9, x20                         ; the player is in another dimension
    b.ne 9f
    ADR x21, Lpuffrng
    ldr w9, [x19, #PC_WAIT]
    cmp w24, w9
    cset w22, lt
    cbz w22, 1f
    mov x0, x21
    mov w1, #2
    bl _lr_bound
    cbnz w0, 9f
    mov w25, #2
    LD s8, F_p2
    b 2f
1:  ldr s8, [x19, #PC_RADIUS]
    LD s0, F_pi
    fmul s0, s0, s8
    fmul s0, s0, s8
    fcvtps w25, s0
    cmp w25, #0
    b.le 9f
2:  add x2, sp, #PF_EFF
    bl Lstack_effects                   ; w1 its colour
    stp xzr, xzr, [sp]                  ; PO, all else 0
.irp i, 16, 32, 48, 64, 80, 96
    stp xzr, xzr, [sp, #\i]
.endr
    mov w9, #255
    scvtf s3, w9
.irp i, 0, 1, 2
    ubfx w9, w1, #(16-8*\i), #8
    scvtf s0, w9
    fdiv s0, s0, s3
    str s0, [sp, #(4*\i)]
.endr
    fmov s0, #1.0
    str s0, [sp, #12]
    ldr q0, [sp]
    str q0, [sp, #PF_COLOR]
    fmov v1.4s, #1.0
    str q1, [sp, #PF_WHITE]
3:  mov x0, x21
    bl _lr_float
    LD s1, F_tau
    fmul s9, s0, s1
    mov x0, x21
    bl _lr_float
    fsqrt s0, s0
    fmul s10, s0, s8
    fmov s0, s9
    bl _cosf
    fmul s0, s0, s10
    fcvt d11, s0
    fmov s0, s9
    bl _sinf
    fmul s0, s0, s10
    fcvt d12, s0
    ldr q0, [sp, #PF_COLOR]
    str q0, [sp]
    cbz w22, 4f
    mov x0, x21
    mov w1, #2
    bl _lr_bound
    cbz w0, 4f
    ldr q0, [sp, #PF_WHITE]
    str q0, [sp]
4:  LOADV d0, d1, d2, x19, EN_POS
    fadd d0, d0, d11
    fadd d2, d2, d12
    movi d3, #0                         ; an effect's puff stays where it is
    movi d4, #0
    movi d5, #0
    mov w0, w23
    mov x1, sp
    mov w2, #2                          ; however far it is
    bl _pt_add_with
    subs w25, w25, #1
    b.ne 3b
9:  LEAVE
; s8 new radius -> w0 1 when it is under 0.5, else stored
Lct_radius:
    fmov s0, #0.5
    fcmp s8, s0
    b.mi 1f
    mov w9, #32
    scvtf s0, w9
    fminnm s8, s8, s0
    str s8, [x19, #PC_RADIUS]
    mov x0, x19
    SUB
    bl Lcloud_size
    mov w0, #0
    RETSUB
1:  mov w0, #1
    ret
; forget victims whose time is up, w24 = the cloud's age, and those of clouds that no longer exist
Lct_expire:
    ldr w10, [x19, #EN_ID]
    ADR x9, Lvictims
    mov w11, #VICTIMS
1:  ldp w12, w13, [x9]
    ldr w14, [x9, #8]
    cmp w12, w10
    b.ne 2f
    cmp w24, w14
    b.lt 2f
    str wzr, [x9]
2:  add x9, x9, #16
    subs w11, w11, #1
    b.ne 1b
    ret
; w0 id -> w0 1 if this cloud touched it lately
Lct_known:
    ldr w10, [x19, #EN_ID]
    ADR x9, Lvictims
    mov w11, #VICTIMS
1:  ldp w12, w13, [x9], #16
    cmp w12, w10
    ccmp w13, w0, #0, eq
    b.eq 2f
    subs w11, w11, #1
    b.ne 1b
    mov w0, #0
    ret
2:  mov w0, #1
    ret
; w0 id: may not be touched again for the reapplication delay. A full table loses its oldest-by-place entry.
Lct_remember:
    ldr w10, [x19, #EN_ID]
    ldr w14, [x19, #PC_REAPPLY]
    add w14, w14, w24
    ADR x9, Lvictims
    mov w11, #(VICTIMS-1)
1:  ldr w12, [x9]
    cbz w12, 2f
    add x9, x9, #16
    subs w11, w11, #1
    b.ne 1b
2:  stp w10, w0, [x9]
    str w14, [x9, #8]
    ret

; ---------------------------------------------------------------- fireballs, skulls, wind charges
Ltick_hurled:
    LOADV d0, d1, d2, x19, EN_POS
    fcvtms w1, d0
    fcvtms w2, d2
    mov x0, x20
    bl _lvl_loaded
    cbz w0, Lgone
    ; speed up along the flight, then the drag (apply_hurting_inertia)
    LOADV d0, d1, d2, x19, EN_VEL
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    LD d4, Lm9
    fmaxnm d3, d3, d4
    ldr d5, [x19, #PJ_ACCEL]
    ldp s6, s7, [x21, #KT_AIR]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    fcsel s6, s7, s6, ne
    ldr w9, [x19, #PJ_FLAGS]
    tbz w9, #7, 1f
    LD s6, F_p73
1:  fcvt d6, s6
.irp r, d0, d1, d2
    fdiv d4, \r, d3
    fmul d4, d4, d5
    fadd \r, \r, d4
    fmul \r, \r, d6
.endr
    STOREV d0, d1, d2, x19, EN_VEL
    bl Ltrace
    mov x0, x1
    bl Lleft_owner
    ldr w9, [sp, #TK_BLOCK]
    cbnz w9, 2f
    cbz x23, 5f
2:  LD s0, F_p2
    bl Lrotate
    cbz x23, 4f
    LOADV d0, d1, d2, sp, TK_HIT
    bl Lset_pos
    cmp w22, #K_DRAGONFB                ; a dragon's fireball does nothing to its dragon
    b.ne 3f
    bl Lowner
    cmp x0, x23
    b.eq Lflown
3:  HOOK PH_DEFLECT, 31f
    mov x1, x23
    mov x2, x19
    blr x9
    cbz w0, 31f
    mov x0, x23
    bl Lt_id
    bl Lreverse_half                    ; the same one again: neither turned nor hit
    b Lend
31: cmp w22, #K_WIND                    ; a wind charge's landing is not heard, only its burst
    b.hs 32f
    LOADV d0, d1, d2, x19, EN_POS
    bl Lland_hit
32: bl Lhurled_entity
    b Lgone
4:  LOADV d0, d1, d2, sp, (TK_RH+RH_LOC)
    bl Lset_pos
    bl Lhurled_block
    b Lgone
5:  LOADV d0, d1, d2, sp, TK_TO
    bl Lset_pos
    LD s0, F_p2
    bl Lrotate
    b Lflown

; Fireball, skull or charge x19 hits target x23
Lhurled_entity:
    ENTER 16
    bl Lowner
    mov x25, x0
    cmp w22, #K_SMALLFB
    b.eq Lhe_small
    cmp w22, #K_LARGEFB
    b.eq Lhe_large
    cmp w22, #K_DRAGONFB
    b.eq 8f
    cmp w22, #K_SKULL
    b.eq Lhe_skull
    fmov s0, #1.0                       ; wind charge
    ID 1, D_WIND
    mov x0, x23
    mov x2, x25
    bl Lt_hurt
8:  LOADV d0, d1, d2, x19, EN_POS
    bl Lburst
9:  LEAVE
Lhe_small:                              ; 5 seconds of fire, taken back if the 5 damage is refused
    mov x0, x23
    bl Lt_fireptr
    mov x26, x1
    cbz x1, 1f
    ldr w27, [x1]
    mov w9, #100
    cmp w27, w9
    csel w9, w27, w9, gt
    str w9, [x1]
1:  bl Lfireball_type
    fmov s0, #5.0
    mov x0, x23
    mov x2, x25
    bl Lt_hurt
    cbnz w0, 9b
    cbz x26, 9b
    str w27, [x26]
    b 9b
Lhe_large:
    bl Lfireball_type
    fmov s0, #6.0
    mov x0, x23
    mov x2, x25
    bl Lt_hurt
    b 8b
Lhe_skull:
    fmov s0, #8.0
    ID 1, D_SKULL
    cbnz x25, 1f
    fmov s0, #5.0
    ID 1, D_MAGIC
1:  mov x0, x23
    mov x2, x25
    bl Lt_hurt
    cbz w0, 8b
    ; a kill heals the wither by 5
    cmp x23, #1
    b.eq 3f
    ldp s0, s1, [x23, #EN_HEALTH]
    fcmp s1, #0.0
    b.le 8b
    fcmp s0, #0.0
    b.gt 3f
    cmp x25, #1
    b.ls 8b
    mov x0, x25
    fmov s0, #5.0
    bl _ent_heal
    b 8b
3:  ldr w9, [x20, #LVL_DIFFICULTY]      ; Wither II for 10 seconds, 40 on hard
    mov w10, #200
    cmp w9, #2
    b.lo 8b
    mov w11, #800
    csel w10, w11, w10, hi
    ID 9, E_WITHER
    mov w11, #1
    stp w9, w11, [sp]
    mov w11, #6
    stp w10, w11, [sp, #8]
    mov x1, sp
    bl Lgive
    b 8b

; x25 owner -> w1 damage type of a fireball
Lfireball_type:
    ID 1, D_FIREBALL
    ID 9, D_UFIREBALL
    cmp x25, #0
    csel w1, w9, w1, eq
    ret

; ... or the block in the tick's TK_RH
Lhurled_block:
    add x24, sp, #TK_RH
    SUB
    HOOK PH_BLOCKHIT, 1f
    mov x1, x19
    mov x2, x24
    blr x9
1:  cmp w22, #K_WIND
    b.hs 11f
    mov x1, x24
    bl Lland_block
11: ldr w9, [x24, #RH_FACE]
    ADR x10, Lfaces
    add x10, x10, w9, uxtw #2
    ldrsb w11, [x10]
    ldrsb w12, [x10, #1]
    ldrsb w13, [x10, #2]
    cmp w22, #K_SMALLFB
    b.ne 2f
    bl Lmay_grief_keep
    cbz w0, 9f
    ldp w1, w2, [x24, #RH_POS]
    ldr w3, [x24, #RH_POS+8]
    add w1, w1, w11
    add w2, w2, w12
    add w3, w3, w13
    mov x0, x20
    bl _xpl_fire
    b 9f
2:  LOADV d0, d1, d2, x24, RH_LOC
    cmp w22, #K_WIND
    b.lo 3f
    fmov d6, #0.25                      ; a wind charge bursts a quarter block off the face
    scvtf d3, w11
    scvtf d4, w12
    scvtf d5, w13
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
3:  bl Lburst
9:  RETSUB
; Lmay_grief that keeps w11-w13
Lmay_grief_keep:
    SUB 16
    stp w11, w12, [sp, #16]
    str w13, [sp, #24]
    bl Lmay_grief
    ldp w11, w12, [sp, #16]
    ldr w13, [sp, #24]
    RETSUB 16

; The end of x19 at d0-d2: blast, or the dragon's breath
Lburst:
    cmp w22, #K_DRAGONFB
    b.eq Lbreath
    SUB
    mov w1, #XK_FIREBALL
    ldr d3, [x19, #PJ_BASE]
    fcvt s3, d3
    cmp w22, #K_LARGEFB
    b.eq 1f
    movi d3, #0                         ; the usual power
    mov w1, #XK_WIND
    cmp w22, #K_WIND
    b.eq 1f
    mov w1, #XK_BREEZE_WIND
    b.hi 1f
    ldr w9, [x19, #PJ_FLAGS]
    mov w1, #XK_WITHER_SKULL
    tst w9, #PJF_DANGEROUS
    cinc w1, w1, ne
1:  mov x0, x20
    mov x2, x19
    mov x3, #0
    bl _explode_as
    RETSUB
; the cloud goes to the first living thing within 4 blocks
Lbreath:
    ENTER (SP_LIST + SP_CAP*8)
    LOADV d0, d1, d2, x19, EN_POS
    fmov d6, #4.5
    fmov d7, #2.0
    fmov d5, #3.0
    fsub d3, d0, d6
    fsub d4, d1, d7
    stp d3, d4, [sp, #SP_AREA]
    fsub d3, d2, d6
    fadd d4, d0, d6
    stp d3, d4, [sp, #SP_AREA+16]
    fadd d3, d1, d5
    fadd d4, d2, d6
    stp d3, d4, [sp, #SP_AREA+32]
    bl Lsplash_targets
    mov w23, w0
    add x24, sp, #SP_LIST
    add x25, x19, #EN_POS
1:  cbz w23, 2f
    sub w23, w23, #1
    ldr x0, [x24], #8
    bl Lt_pos
    LOADV d0, d1, d2, x0, 0
    LOADV d3, d4, d5, x19, EN_POS
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmul d2, d2, d2
    fadd d0, d0, d2
    fmov d1, #16.0
    fcmp d0, d1
    b.pl 1b
    mov x25, x0
2:  LOADV d0, d1, d2, x25, 0
    mov x0, x20
    ldr w1, [x19, #EN_OWNER]
    mov x2, #0
    bl _cloud_spawn
    mov w1, #2006
    mov w5, #1
    bl Levent
    LEAVE

; ---------------------------------------------------------------- shulker bullets (projectiles.rs tick_bullet)
; id of the target -> x0 target or 0 when it is gone
Lbullet_target:
    ldr w0, [x19, #PB_TARGET]
    cbz w0, 2f
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    cmp w0, w9
    b.eq 1f
    b _ent_by_id
1:  SUB
    bl Lplayer
    cmp x0, #0
    cset x0, ne
    RETSUB
2:  mov x0, #0
    ret

; _proj_bullet(EN*, w1 target id, w2 axis 0 x, 1 y, 2 z to leave out first or -1): a bullet's first direction
FN _proj_bullet
    ENTER
    mov x19, x0
    ldr x20, [x19, #EN_LEVEL]
    mov w22, #K_BULLET
    str w1, [x19, #PB_TARGET]
    mov w0, #1                          ; up first
    str w0, [x19, #PB_DIR]
    mov w0, w2
    bl Lselect
    LEAVE

Ltick_bullet:
    bl Lbullet_target
    mov x24, x0
    add x0, sp, #TK_FROM
    bl Lleft_owner
    cbz x24, 2f
    LD d3, L1025
    LD d6, Lp02
    fmov d4, #1.0
    fneg d5, d4
.irp k, 0, 8, 16
    ldr d0, [x19, #PB_DELTA+\k]
    fmul d0, d0, d3
    fmaxnm d0, d0, d5
    fminnm d0, d0, d4
    str d0, [x19, #PB_DELTA+\k]
    ldr d1, [x19, #EN_VEL+\k]
    fsub d0, d0, d1
    fmul d0, d0, d6
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL+\k]
.endr
    b 3f
2:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_NOGRAV
    b.ne 3f
    ldr d0, [x19, #EN_VEL+8]
    ldr d1, [x21, #KT_GRAV]
    fsub d0, d0, d1
    str d0, [x19, #EN_VEL+8]
3:  str x24, [sp, #TK_EI]
    bl Ltrace
    cbz x23, 4f
    LOADV d0, d1, d2, sp, TK_HIT
    bl Lset_pos
    LOADV d0, d1, d2, x19, EN_POS
    bl Lland_hit
    bl Lowner
    mov x2, x0
    mov x0, x23
    fmov s0, #4.0
    ID 1, D_MOBPROJ
    bl Lt_hurt
    cbz w0, Lgone
    mov x0, x23
    bl Lt_living
    cbz w0, Lgone
    ID 9, E_LEVITATION
    mov w10, #200
    mov w11, #6
    stp w9, wzr, [sp, #TK_EI]
    stp w10, w11, [sp, #TK_EI+8]
    add x1, sp, #TK_EI
    bl Lgive
    b Lgone
4:  ldr w9, [sp, #TK_BLOCK]
    cbz w9, 5f
    LOADV d0, d1, d2, sp, (TK_RH+RH_LOC)
    bl Lset_pos
    HOOK PH_BLOCKHIT, 41f
    mov x1, x19
    add x2, sp, #TK_RH
    blr x9
41: add x1, sp, #TK_RH
    bl Lland_block
    ID 1, S_BULLETHIT
    fmov s4, #1.0
    bl Lsound
    b Lgone
5:  LOADV d0, d1, d2, sp, TK_TO
    bl Lset_pos
    fmov s0, #0.5
    bl Lrotate
    ldr x24, [sp, #TK_EI]
    cbz x24, Lflown_dry
    ldr w9, [x19, #PB_STEPS]
    cmp w9, #0
    b.le 6f
    sub w9, w9, #1
    str w9, [x19, #PB_STEPS]
    cbnz w9, 6f
    ldr w0, [x19, #PB_DIR]
    bl Laxis
    bl Lselect
6:  ldr w25, [x19, #PB_DIR]
    tbnz w25, #31, Lflown_dry
    ; choose again in front of a block to stand on, or level with the target on this axis
    LOADV d0, d1, d2, x19, EN_POS
    fcvtms w26, d0
    fcvtms w27, d1
    fcvtms w28, d2
    ADR x10, Lfaces
    add x10, x10, w25, uxtw #2
    ldrsb w1, [x10]
    ldrsb w2, [x10, #1]
    ldrsb w3, [x10, #2]
    add w1, w1, w26
    add w2, w2, w27
    add w3, w3, w28
    mov x0, x20
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_STURDY]
    tbnz w9, #1, 8f                     ; its top is a full face
    mov x0, x24
    add x2, sp, #TK_BOX
    bl Lt_box
    fmov d6, #2.0
    ldr d0, [sp, #TK_BOX]
    ldr d1, [sp, #TK_BOX+24]
    fadd d0, d0, d1
    fdiv d0, d0, d6
    ldr d1, [sp, #TK_BOX+8]
    ldr d2, [sp, #TK_BOX+16]
    ldr d3, [sp, #TK_BOX+40]
    fadd d2, d2, d3
    fdiv d2, d2, d6
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    mov w0, w25
    bl Laxis
    cmp w0, #1
    csel w12, w26, w27, lo
    csel w12, w28, w12, hi
    csel w9, w9, w10, lo
    csel w9, w11, w9, hi
    cmp w12, w9
    b.ne Lflown_dry
8:  mov w0, w25
    bl Laxis
    bl Lselect
    b Lflown_dry

; w0 face or -1 -> w0 axis 0 x, 1 y, 2 z, or -1
Laxis:
    tbnz w0, #31, 1f
    ADR x13, Laxes
    ldrb w0, [x13, w0, uxtw]
1:  ret
.section __TEXT,__const
Laxes: .byte 1, 1, 2, 2, 0, 0
Lpairs: .byte 4, 5, 0, 1, 2, 3
.text

; ShulkerBullet.selectNextMoveDirection for x19, w0 axis to leave out or -1.
; Draws come from the bullet's own random in vanilla's order (Horizon uses a stream of its own here).
.set BS_BOX, 0
.set BS_TARGET, 48          ; i32[3]
.set BS_CUR, 60             ; i32[3]
.set BS_OPT, 72             ; u8[8]
.set BS_GOAL, 80            ; f64[3]
Lselect:
    ENTER 112
    mov w23, w0
    LOADV d8, d9, d10, x19, EN_POS
    fcvtms w9, d8
    fcvtms w10, d9
    fcvtms w11, d10
    stp w9, w10, [sp, #BS_CUR]
    str w11, [sp, #BS_CUR+8]
    fmov d11, #0.5                      ; height above the target cell to aim at
    sub w10, w10, #1
    stp w9, w10, [sp, #BS_TARGET]
    str w11, [sp, #BS_TARGET+8]
    bl Lbullet_target
    cbz x0, 1f
    add x2, sp, #BS_BOX
    bl Lt_box
    ldp d0, d1, [sp, #BS_BOX]
    ldp d2, d3, [sp, #BS_BOX+16]
    ldp d4, d5, [sp, #BS_BOX+32]
    fmov d6, #0.5
    fmov d7, #2.0
    fsub d4, d4, d1
    fmul d11, d4, d6                    ; half its height
    fadd d0, d0, d3
    fdiv d0, d0, d7
    fadd d1, d1, d11
    fadd d2, d2, d5
    fdiv d2, d2, d7
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp, #BS_TARGET]
    str w11, [sp, #BS_TARGET+8]
1:  ldp w9, w10, [sp, #BS_TARGET]
    ldr w11, [sp, #BS_TARGET+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d6, #0.5
    fadd d0, d0, d6
    fadd d3, d1, d11
    fadd d2, d2, d6
    STOREV d0, d3, d2, sp, BS_GOAL
    fadd d1, d1, d6
    fsub d0, d8, d0
    fsub d1, d9, d1
    fsub d2, d10, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmul d2, d2, d2
    fadd d0, d0, d2
    fmov d1, #4.0
    mov w28, #-1                        ; the direction taken
    fcmp d0, d1
    b.mi 6f
    ; free ways towards the target, x then y then z
    mov w24, #0                         ; axis
    mov w25, #0                         ; options
2:  cmp w24, w23
    b.eq 3f
    add x9, sp, #BS_CUR
    ldr w10, [x9, w24, uxtw #2]
    add x9, sp, #BS_TARGET
    ldr w11, [x9, w24, uxtw #2]
    cmp w10, w11
    b.eq 3f
    ADR x9, Lpairs
    add x9, x9, w24, uxtw #1
    cset w12, lt
    ldrb w26, [x9, w12, uxtw]
    mov w0, w26
    bl Lfree_step
    cbz w0, 3f
    add x9, sp, #BS_OPT
    strb w26, [x9, w25, uxtw]
    add w25, w25, #1
3:  add w24, w24, #1
    cmp w24, #3
    b.lo 2b
    add x0, x19, #EN_RNG
    mov w1, #6
    bl _lr_bound
    mov w28, w0
    cbnz w25, 5f
    mov w26, #5                         ; none: up to five more tries at random
4:  mov w0, w28
    bl Lfree_step
    cbnz w0, 51f
    cbz w26, 51f
    add x0, x19, #EN_RNG
    mov w1, #6
    bl _lr_bound
    mov w28, w0
    sub w26, w26, #1
    b 4b
5:  add x0, x19, #EN_RNG
    mov w1, w25
    bl _lr_bound
    add x9, sp, #BS_OPT
    ldrb w28, [x9, w0, uxtw]
51: ADR x9, Lfaces
    add x9, x9, w28, uxtw #2
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    ldrsb w12, [x9, #2]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fadd d0, d8, d0
    fadd d1, d9, d1
    fadd d2, d10, d2
    STOREV d0, d1, d2, sp, BS_GOAL
6:  LOADV d0, d1, d2, sp, BS_GOAL
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    fcmp d3, #0.0
    b.eq 7f
    LD d4, Lp15
.irp r, d0, d1, d2
    fdiv \r, \r, d3
    fmul \r, \r, d4
.endr
    b 8f
7:  movi d0, #0
    movi d1, #0
    movi d2, #0
8:  STOREV d0, d1, d2, x19, PB_DELTA
    str w28, [x19, #PB_DIR]
    add x0, x19, #EN_RNG
    mov w1, #5
    bl _lr_bound
    mov w9, #10
    madd w0, w0, w9, w9
    str w0, [x19, #PB_STEPS]
    LEAVE
; w0 face -> w0 1 if the cell that way from x19 is air
Lfree_step:
    SUB
    ADR x9, Lfaces
    add x9, x9, w0, uxtw #2
    ldrsb w1, [x9]
    ldrsb w2, [x9, #1]
    ldrsb w3, [x9, #2]
    LOADV d0, d1, d2, x19, EN_POS
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
    add w1, w1, w10
    add w2, w2, w11
    add w3, w3, w12
    mov x0, x20
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    ubfx w0, w9, #11, #1
    RETSUB

; ---------------------------------------------------------------- firework rockets (fireworks.rs)
Ltick_rocket:
    ldr w0, [x19, #PR_HOLDER]
    cbz w0, 3f
    ; tied to a glider: stays with it. The push itself is _proj_boost, called by who moves the holder.
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    cmp w0, w9
    b.ne 1f
    ADR x9, _proj_pull_fn
    ldr x9, [x9]
    cbz x9, 11f
    blr x9
11: bl Lplayer
    b 2f
1:  bl _ent_by_id
    cbz x0, 2f
    add x0, x0, #EN_POS
2:  mov x23, #0
    cbz x0, 6f
    LOADV d0, d1, d2, x0, 0
    bl Lset_pos
    b 6f
3:  LOADV d0, d1, d2, x19, EN_VEL
    ldr w9, [x19, #PJ_FLAGS]
    tbnz w9, #9, 4f                     ; PJF_ANGLED: straight on
    ldr w9, [x19, #EN_FLAGS]
    fmov d3, #1.0
    tst w9, #EF2_HCOLLIDE
    LD d4, L115
    fcsel d3, d3, d4, ne
    fmul d0, d0, d3
    fmul d2, d2, d3
    LD d4, Lp04
    fadd d1, d1, d4
4:  STOREV d0, d1, d2, x19, EN_VEL
    ; what is in the way is looked for before it moves
    ldr w9, [x19, #EN_AGE]
    str w9, [sp, #TK_EI]
    ldr w10, [x19, #PR_LIFE]
    add w10, w10, #1                    ; margin (life - 1) / 20
    str w10, [x19, #EN_AGE]
    bl Ltrace
    ldr w9, [sp, #TK_EI]
    str w9, [x19, #EN_AGE]
    add x0, sp, #TK_TO
    bl Lleft_owner
    LOADV d8, d9, d10, x19, EN_VEL
    mov x0, x19
    mov x1, #0
    bl _xpl_move
    STOREV d8, d9, d10, x19, EN_VEL     ; a wall does not slow a rocket
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lturn
    mov x0, x19
    bl _ent_fluids
6:  ldr w9, [x19, #PR_LIFE]
    cbnz w9, 7f
    ID 1, S_LAUNCH
    LOADV d0, d1, d2, x19, EN_POS
    fmov s3, #3.0
    fmov s4, #1.0
    mov x0, x20
    bl _lvl_sound
7:  ldr w9, [x19, #PR_LIFE]
    add w9, w9, #1
    str w9, [x19, #PR_LIFE]
    ldr w10, [x19, #PR_LIFETIME]
    cmp w9, w10
    b.gt 9f
    cbnz x23, 9f
    ldr w10, [x19, #PR_HOLDER]
    cbnz w10, Lend
    ldr w10, [sp, #TK_BLOCK]
    cbz w10, Lflown_dry
    ldr w10, [x19, #PR_STARS]           ; a block sets off only one with stars
    cbnz w10, 9f
    mov x24, sp
    bl Lrocket_land
    b Lflown_dry
9:  bl Lrocket_burst
    mov x24, sp
    bl Lrocket_land
    b Lgone

; Lrocket_land(x24 the tick's frame): it met x23 or a block, which gives its state along (rocket_block_reaction, projectile_landed_on)
Lrocket_land:
    cbz x23, 1f
    LOADV d0, d1, d2, x24, TK_HIT
    b Lland_hit
1:  ldr w9, [x19, #PR_HOLDER]           ; one that is tied to somebody looked for nothing
    cbnz w9, 2f
    ldr w9, [x24, #TK_BLOCK]
    cbz w9, 2f
    SUB
    mov x0, x20                         ; the state that is left there: the hit may have changed it
    ldp w1, w2, [x24, #(TK_RH+RH_POS)]
    ldr w3, [x24, #(TK_RH+RH_POS+8)]
    bl _lvl_get
    mov w4, w0
    add x1, x24, #TK_RH
    bl Lland_mid
    RETSUB
2:  ret

; FireworkRocketEntity.dealExplosionDamage: 5 + 2 per star, less with distance, if it can be seen
Lrocket_burst:
    ENTER (CT_LIST + CT_CAP*8)
    HOOK PH_FX, 1f
    mov x1, x19
    mov w2, #FX_ROCKET
    blr x9
1:  mov w1, #GE_explode                 ; explode_rocket: by who shot it
    bl Lby_owner
    ldr w9, [x19, #PR_STARS]
    cbz w9, 9f
    lsl w9, w9, #1
    add w9, w9, #5
    scvtf s8, w9
    bl Lowner
    mov x25, x0
    add x1, x19, #EN_POS
    mov x2, sp
    ldp s0, s1, [x19, #EN_WIDTH]
    bl _xpl_box
    fmov d6, #5.0
.irp k, 0, 8, 16
    ldr d0, [sp, #\k]
    fsub d0, d0, d6
    str d0, [sp, #\k]
    ldr d0, [sp, #\k+24]
    fadd d0, d0, d6
    str d0, [sp, #\k+24]
.endr
    mov x0, x20
    mov x1, sp
    add x2, sp, #(CT_LIST+8)
    mov w3, #(CT_CAP-1)
    bl _ent_in_box
    mov w28, w0
    add x21, sp, #(CT_LIST+8)
    bl Lplayer
    cbz x0, 2f
    ldr w9, [x0, #XP_FLAGS]
    tbnz w9, #0, 2f
    mov x9, #1
    str x9, [x21, #-8]!
    add w28, w28, #1
2:  cbz w28, 9f
    sub w28, w28, #1
    ldr x23, [x21], #8
    mov x0, x23
    bl Lt_living
    cbz w0, 2b
    mov x0, x23
    bl Lt_id
    ldr w9, [x19, #PR_HOLDER]
    cmp w9, #0
    ccmp w9, w0, #0, ne
    b.ne 3f
    fmov s9, s8                         ; who it is tied to gets it all
    b 7f
3:  mov x0, x23
    bl Lt_pos
    mov x26, x0
    LOADV d0, d1, d2, x26, 0
    LOADV d3, d4, d5, x19, EN_POS
    fsub d0, d3, d0                     ; Entity.distanceTo squares floats
    fsub d1, d4, d1
    fsub d2, d5, d2
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    fmul s0, s0, s0
    fmul s1, s1, s1
    fadd s0, s0, s1
    fmul s2, s2, s2
    fadd s0, s0, s2
    fsqrt s10, s0
    fmov s1, #5.0
    fcmp s10, s1
    b.gt 2b
    ; line of sight to its feet or its middle
    mov x0, x23
    add x2, sp, #48
    bl Lt_box
    ldr d0, [sp, #56]
    ldr d1, [sp, #80]
    fsub d1, d1, d0
    fmov d2, #0.5
    fmul d11, d1, d2
    LOADV d0, d1, d2, x26, 0
    STOREV d0, d1, d2, sp, 96
    mov w27, #2
4:  mov x0, x20
    add x1, x19, #EN_POS
    add x2, sp, #96
    add x3, sp, #120
    bl _xpl_ray
    cbz w0, 5f
    subs w27, w27, #1
    b.eq 2b
    ldr d0, [sp, #104]
    fadd d0, d0, d11
    str d0, [sp, #104]
    b 4b
5:  fcvt d0, s10
    fmov d1, #5.0
    fsub d0, d1, d0
    fdiv d0, d0, d1
    fsqrt d0, d0
    fcvt s0, d0
    fmul s9, s8, s0
7:  mov x0, x23
    ID 1, D_FIREWORKS
    fmov s0, s9
    mov x2, x25
    bl Lt_hurt
    b 2b
9:  LEAVE

; ---------------------------------------------------------------- being hit, being picked up
; _proj_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> 1 if something happened. Registered as the hurt
; function: fireballs and wind charges fly where the attacker looks, bullets are destroyed.
FN _proj_hurt
    ENTER 32
    mov x19, x0
    mov x23, x2
    ldr x20, [x19, #EN_LEVEL]
    ldr w9, [x19, #EN_TYPE]
    ADR x10, Lbytype
    ldrb w22, [x10, w9, uxtw]
    sub w22, w22, #1
    cmp w22, #K_BULLET
    b.ne 1f
    ID 1, S_BULLETHURT
    fmov s4, #1.0
    bl Lsound
    mov w1, #GE_entity_damage           ; ShulkerBullet.destroy
    mov w4, #-1
    LOADV d0, d1, d2, x19, EN_POS
    bl Lown_event
    mov x0, x19
    bl _ent_remove
    mov w0, #1
    LEAVE
1:  cmp w22, #K_LARGEFB
    b.eq 2f
    cmp w22, #K_WIND
    b.eq 2f
    cmp w22, #K_BREEZEWIND
    b.ne 8f
2:  cbz x23, 8f
    cmp w22, #K_WIND                    ; a player's wind charge holds its course for its first 5 ticks, a breeze's does not
    b.ne 3f
    ldr w9, [x19, #EN_AGE]
    cmp w9, #5
    b.lt 8f
3:  cmp x23, #1
    b.ne 4f
    bl Lplayer
    cbz x0, 8f
    ldr s0, [x0, #XP_PITCH]
    ldr s1, [x0, #XP_YAW]
    b 5f
4:  ldr s0, [x23, #EN_PITCH]
    ldr s1, [x23, #EN_YAW]
5:  mov x0, sp
    bl _jm_look
    LOADV d0, d1, d2, sp, 0
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    STOREV d0, d1, d2, x19, EN_VEL
    LD d0, Ltenth                       ; onDeflection by an attack
    str d0, [x19, #PJ_ACCEL]
    mov x0, x23
    bl Lt_id
    str w0, [x19, #EN_OWNER]
    str w0, [x19, #PJ_DEFL]
    ldr w9, [x19, #PJ_FLAGS]
    and w9, w9, #~PJF_LEFT
    str w9, [x19, #PJ_FLAGS]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _proj_touch(EN*, w1 1 = in creative, w2 the player's id) -> 0 leave it, 1 give EN_STACK and remove it if it fits,
; 2 remove it without giving anything (AbstractArrow.playerTouch, ThrownTrident.tryPickup). Leaf.
FN _proj_touch
    ldr w9, [x0, #EN_TYPE]
    ADR x10, Lbytype
    cmp w9, #1024
    b.hs 8f
    ldrb w9, [x10, w9, uxtw]
    sub w9, w9, #1
    cmp w9, #K_TRIDENT
    b.hi 8f
    ldr w10, [x0, #PJ_FLAGS]
    ldr w11, [x0, #PJ_SHAKE]
    cmp w11, #0
    b.gt 8f
    mov w12, #(PJF_GROUND|PJF_NOPHYS)
    tst w10, w12
    b.eq 8f
    ldr w12, [x0, #EN_OWNER]
    cmp w9, #K_TRIDENT
    b.ne 1f
    cbz w12, 1f
    cmp w12, w2                         ; someone else's trident stays
    b.ne 8f
    tst w10, #PJF_NOPHYS
    b.ne 7f
1:  ldr w9, [x0, #EN_PICKUP]
    cmp w9, #PK_YES
    b.eq 7f
    cmp w9, #PK_CREATIVE
    b.ne 8f
    cbz w1, 8f
    mov w0, #2
    ret
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

; until dragon.s is linked
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _drg_in_box
.weak_definition _drg_in_box
_drg_in_box:
    b _ent_in_box
.globl _drg_puffs
.weak_definition _drg_puffs
_drg_puffs:
    ret
.globl _pt_add_with, _pt_type           ; particle.s
.weak_definition _pt_add_with
.weak_definition _pt_type
_pt_add_with:
    ret
_pt_type:
    mov w0, #-1
    ret
.globl _pe_pearl, _pe_flew     ; portalent.s
.weak_definition _pe_pearl
.weak_definition _pe_flew
_pe_pearl:
    mov x0, #1
_pe_flew:
    ret
.globl _view_stick
.weak_definition _view_stick
_view_stick:                    ; view.s
    ret
.irp f, _bolt_channel, _bolt_channel_rod    ; lightning.s
.globl \f
.weak_definition \f
\f: ret
.endr
.text
.include "advweak.inc"
.include "sculkweak.inc"
.include "enchweak.inc"
