; Entities: the pool, movement and collision, fluids, living travel, damage. NBT is entsave.s's.
; Ported from reference/horizon crates/horizon-client/src/mobs/{living,ai,knockback,climbing}.rs and
; crates/horizon-world/src/{entity_move,ground_support,entity_fluid,fluid_flow,living_air,living_fluid,
; living_motion,living_damage,combat_rules,damage_reduction,fall_damage,block_landing}.rs.
;
; Another file gets only the constants and macros of the first part with
;     .set ENT_DEFS_ONLY, 1
;     .include "../entity.s"
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "advance.inc"
.ifndef ENT_DEFS_ONLY
.ifndef AI_DEFS_ONLY
.set AI_DEFS_ONLY, 1
.endif
.include "../aicore.s"              ; its constants: AI_FLAGS, AI_NAVF
.endif

.ifndef ENT_INC
.set ENT_INC, 1
; ---------------------------------------------------------------- the private tail of an EN record
.set E_LNEXT, 640       ; next and previous in the level's list, in the order they joined
.set E_LPREV, 648
.set E_GNEXT, 656       ; next in the grid bucket, and the address of the pointer that leads here
.set E_GPREV, 664
.set E_HNEXT, 672       ; next in the id hash
.set E_SEQ, 680         ; u64 join number
.set E_CX, 688          ; i32 grid cell it is filed in
.set E_CZ, 692
.set E_PF, 696          ; u32 PF_*
.set E_JDELAY, 700      ; i32 noJumpDelay
.set E_SUP, 704         ; i32[3] supporting block, valid with PF_SUP
.set E_LASTDMG, 716     ; i32 damage type of the last hit that counted, -1 none
.set E_STUCK, 720       ; f64[3] stuck speed multiplier, zero = free
.set E_WATERH, 744      ; f64 fluid heights above the feet
.set E_LAVAH, 752
.set E_STEP, 760        ; f32 max up step
.set E_EYE, 764         ; f32 eye height
.set EF2_ASLEEP, 1<<18  ; EN_FLAGS: it lies in a bed: nobody pushes it (vilbrain.s)
.set E_ARMOR, 768       ; f32 armor from the entity type. Worn armor comes from EN_EQUIP
.set E_TOUGH, 772
.set E_KBRES, 776
.set E_NEFF, 780        ; u32
.set E_GRAV, 784        ; f64
.set E_EFF, 800         ; EI[E_MAXEFF]
.set E_MAXEFF, 8
.set E_FROM, 928        ; f64[3] position before the last move
.set E_MOVED, 952       ; f64[3] what the last move did
.set E_FROZEN, 976         ; i32 ticks in powder snow, 140 = frozen through
.set E_AIRMAX, 980          ; i32 most air, 0 = 300
.set E_TRAVEL, 984          ; fn(EN*) in place of _ent_travel, 0 = none
; 992..1007 belong to vehicle.s (E_RTRAV, E_RREADY)
.set E_PCOOL, 1016          ; i32 Entity.portalCooldown: ticks until a portal takes it again (portalent.s)
.set E_MOUNT, 1008         ; MR* of mount.s: saddle and rider's keys, 0 = none
.set E_STRIDE, 1024
.set PF_FILED, 1
.set PF_SUP, 2
.set PF_NOBLK, 4        ; on the ground with no block under it
.set PF_TICKED, 8       ; its first tick is over
.set PF_EYEW, 16        ; eyes in water
.set PF_EYEL, 32
.set PF_TOUCHW, 64      ; the last move passed through water
.set PF_DEAD, 128       ; the death hook has run
.set PF_JUMP, 256       ; jumping
.set PF_NOPHYS, 512     ; passes through blocks
.set PF_INVULN, 1024    ; Invulnerable:1
.set PF_NOAI, 2048
.set PF_FASTFALL, 4096  ; (free for the owner of the type)
.set PF_CLIMBNOW, 8192  ; a spider that ran into a wall
.set PF_SNOW, 16384     ; touched powder snow in this tick
.set PF_SILENT, 32768   ; Silent:1
.set PF_ONCLIMB, 65536  ; on something climbable when it last pushed: nobody pushes it
.set PF_BOXED, 1 << 17  ; its box is E_BOX, not EN_WIDTH and EN_HEIGHT over its feet (_ent_set_box)
.set E_BOX, EN_EXTRA    ; f64[6]

; _ent_g: what the modules looked up once
.set G_STATES, 0        ; ST*
.set G_SHAPES, 8
.set G_BOXES, 16
.set G_CLASS, 24        ; u32* CB_* per block state
.set G_TYPES, 32        ; ET*
.set G_ITEMS, 40        ; IT*
.set G_BLOCKS, 48       ; BK*
.set G_DMG, 56          ; u32* DB_* per damage type
.set G_TYPEFN, 64       ; {tick, hurt, death}* per entity type
.set G_TSND, 72         ; {i32 hurt, i32 death}* per entity type
.set G_NSTATES, 80
.set G_NTYPES, 84
.set G_NBLOCKS, 88
.set G_NDMG, 92
.set G_NITEMS, 96
.set G_READY, 100
.set G_NEXTID, 104      ; i32 last id given out
.set G_DGENERIC, 112    ; i32 damage type ids
.set G_DINFIRE, 116
.set G_DONFIRE, 120
.set G_DLAVA, 124
.set G_DDROWN, 128
.set G_DINWALL, 132
.set G_DFALL, 136
.set G_DVOID, 140
.set G_DCRAM, 144
.set G_DHOTFLOOR, 148
.set G_DSTALAG, 152
.set G_DFREEZE, 156
.set G_DCACTUS, 160
.set G_XJUMP, 176       ; i32 effect ids
.set G_XLEVIT, 180
.set G_XSLOWFALL, 184
.set G_XRESIST, 188
.set G_XFIRERES, 192
.set G_XWATERBR, 196
.set G_SSPLASH, 208     ; i32 sound ids
.set G_SHSPLASH, 212
.set G_SSMALLFALL, 216
.set G_SBIGFALL, 220
.set G_SHSMALLFALL, 224
.set G_SHBIGFALL, 228
.set G_PLAYER, 240      ; PL*, VT*, IV* of the local player and the LVL* they are in, 0 = nobody
.set G_VIT, 248
.set G_INV, 256
.set G_PLEVEL, 264
.set G_PFLAGS, 272      ; u32 EPF_*
.set G_CRAMMING, 276    ; i32 the maxEntityCramming game rule
.set G_FREEHOOK, 280    ; fn(EN*) before a record is reused
.set G_REMOTEHOOK, 288  ; fn(EN*) moves an EF2_REMOTE entity in its tick
.set G_SEED, 296        ; u64
.set G_SEQ, 304         ; u64
.set G_FREE, 312        ; free records
.set G_LUTRULE, 320     ; u32 1 = no mob or block drops (doEntityDrops off)
.set G_GRIEF, 324       ; u32 the mobGriefing game rule, 1 at first
.set G_TBITS, 328       ; u32* TB_* per entity type
.set G_DEATHHOOK, 336   ; fn(EN*, w1 damage type, x2 attacker) before the type's own death: loot, experience
.set G_XPOISON, 344     ; i32 effect ids, the first two together
.set G_XWITHER, 348
.set G_XREGEN, 352
.set G_DMAGIC, 356      ; i32 damage type ids
.set G_DWITHER, 360
.set G_DCAMPFIRE, 364
.set G_DBERRY, 368
.set G_SHISS, 372       ; i32 sound entity.generic.extinguish_fire
.set G_DIRT, 376        ; i32 block states
.set G_CAULDRON, 380
.set G_XINVIS, 384          ; i32 effect id
.set G_HASH, 512        ; EN*[1024] by id
.set G_SIZE, 8704
.set EPF_SPECTATOR, 1
.set EPF_CLIMBING, 2
.set EPF_CREATIVE, 4        ; what does not fit into the inventory is lost instead of left (itement.s)

; CB: what a block state means to an entity
.set CB_COBWEB, 1 << 0
.set CB_POWDER, 1 << 1
.set CB_SLIME, 1 << 2
.set CB_HONEY, 1 << 3
.set CB_BUBUP, 1 << 4
.set CB_BUBDOWN, 1 << 5
.set CB_CLIMB, 1 << 6
.set CB_FENCE, 1 << 7
.set CB_WALL, 1 << 8
.set CB_GATE, 1 << 9
.set CB_FALLRESET, 1 << 10
.set CB_TRAPOPEN, 1 << 11
.set CB_LADDER, 1 << 12
.set CB_HAY, 1 << 13
.set CB_FIRE, 1 << 14
.set CB_SOULFIRE, 1 << 15
.set CB_ICE, 1 << 16        ; IceBlock and its subclasses
.set CB_FLOWS, 1 << 17      ; tag blocks_fluid_flow
.set CB_NOBOUNCE, 1 << 18
.set CB_FARMLAND, 1 << 19
.set CB_BERRY, 1 << 20
.set CB_BERRYGROWN, 1 << 21
.set CB_CACTUS, 1 << 22
.set CB_MAGMA, 1 << 23
.set CB_STALAG, 1 << 24     ; tip of a stalagmite
.set CB_LAVACAULD, 1 << 25
.set CB_CAULD, 1 << 26      ; water or powder snow cauldron
.set CB_MOVING, 1 << 27
.set CB_CAMPFIRE, 1 << 30   ; lit
.set CB_SOULCAMP, 1 << 31   ; a soul campfire, lit or not
.set CB_BUBBLE, CB_BUBUP | CB_BUBDOWN
.set CB_INSIDE, CB_COBWEB | CB_POWDER | CB_HONEY | CB_BUBBLE | CB_BERRY | CB_CACTUS | CB_LAVACAULD | CB_CAULD
.set CB_FACE, 28            ; 2 bits: facing of a ladder or trapdoor, north south west east

; TB: entity types with rules of their own. The first four are vanilla tags, the rest are the species
; Horizon names in species.rs flags() and in ai.rs
.set TB_FALLIMM, 1          ; tag fall_damage_immune
.set TB_BREATHES, 2         ; tag can_breathe_under_water
.set TB_NOFREEZE, 4         ; tag freeze_immune_entity_types
.set TB_FREEZEX, 8          ; tag freeze_hurts_extra_types
.set TB_CLIMBER, 16         ; climbs walls
.set TB_NOWEB, 32           ; cobwebs do not hold it
.set TB_NOBERRY, 64
.set TB_WATERHURT, 128
.set TB_AQUATIC, 256        ; air runs out on land
.set TB_KEEPAIR, 512
.set TB_FLYING, 1024        ; travels like a ghast
.set TB_NOPUSH, 2048
.set TB_LAVAWALK, 4096
.set TB_NOLAND, 8192        ; checkFallDamage does nothing
.set TB_BAT, 16384          ; pushes nobody: a bat, an armor stand
; default attributes and rules of falling (entity-types.json, living.rs cause_fall_damage_at)
.set TB_FALL6, 32768        ; safe_fall_distance 6, fall_damage_multiplier 0.5
.set TB_FALL5, 65536        ; safe_fall_distance 5
.set TB_FALLM5, 131072      ; five points less
.set TB_FALLM10, 262144     ; ten points less
.set TB_NOFLOW, 524288      ; flowing water does not push it (Entity.isPushedByFluid)
.set TB_WATER98, 1048576    ; getWaterSlowDown: 0.98 for the polar bear, 0.96 for the skeleton horse, else 0.8
.set TB_WATER96, 2097152
.set TB_AIR91, 4194304      ; omnidirectionalAirMover: the air slows it upwards as it does sideways
.set TB_JUMP01, 8388608     ; a bee pushes itself up in water by 0.01 only
.set TB_STOMP, 16777216     ; canSpawnSprintParticle of an iron golem: it moves, and one time in five

; DB: damage type tags
.set DB_FIRE, 1
.set DB_NOARMOR, 2
.set DB_NOCOOL, 4
.set DB_NOINVUL, 8
.set DB_NOEFFECTS, 16
.set DB_NORESIST, 32
.set DB_NOKB, 64
.set DB_HELMET, 128
.set DB_FREEZE, 256

; LE: a level's entity list (LVL_ENTS)
.set LE_HEAD, 0
.set LE_TAIL, 8
.set LE_COUNT, 16           ; u32
.set LE_BUSY, 20            ; u32 loops running over the list: removals wait
.set LE_DEAD, 24            ; u32 removed, still linked
.set LE_MAXHALF, 32         ; f64 largest half width and height so far
.set LE_MAXH, 40
.set LE_GRID, 64            ; EN*[1024] by 8 x 8 block column
.set LE_SIZE, 64 + 8192

; f64 constants that are not an f32 widened
.macro DCONSTS
.section __TEXT,__const
.p2align 3
Leps:       .double 1.0e-7
Lp001:      .double 0.001
Lp003:      .double 0.003
Lp005:      .double 0.005
Lp01:       .double 0.01
Lp02:       .double 0.02
Lp03:       .double 0.03
Lp04:       .double 0.04
Lp05:       .double 0.05
Lp06:       .double 0.06
Lp08:       .double 0.08
Lp13:       .double 0.13
L1em5:      .double 1.0e-5
Lstomp:     .quad 0x3e90c6f7c0000000 ; 2.5000003e-7 as an f32
Lp1:        .double 0.1
Lp2:        .double 0.2
Lp3:        .double 0.3
Lp4:        .double 0.4
Lp6:        .double 0.6
Lp7:        .double 0.7
Lp75:       .double 0.75
Lp9:        .double 0.9
L1p8:       .double 1.8
Lfoot:      .double 1.0e-6
Ltiny2:     .double 9.0e-6
Lminpush:   .double 0.0045000000000000005
Lwaterflow: .double 0.014
Llavaflow:  .double 0.0023333333333333335
Lfastlava:  .double 0.007
Lp0025:     .double 0.0025
.text
.endm
; d = a double constant above. Clobbers x17.
.macro LITD d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm
; s = a float constant from its bits. Clobbers w17.
.macro LITS s, bits
    MOV32 w17, \bits
    fmov \s, w17
.endm
; d\n = (double)(float constant). Clobbers w17.
.macro LITSD n, bits
    MOV32 w17, \bits
    fmov s\n, w17
    fcvt d\n, s\n
.endm
.set F_1EM5,  0x3727c5ac
.set F_0_005, 0x3ba3d70a
.set F_5EM4,  0x3a03126f
.set F_0_02,  0x3ca3d70a
.set F_0_04,  0x3d23d70a
.set F_0_05,  0x3d4ccccd
.set F_0_06,  0x3d75c28f
.set F_0_1,   0x3dcccccd
.set F_0_15,  0x3e19999a
.set F_0_2,   0x3e4ccccd
.set F_0_216, 0x3e5d2f1c            ; 0.21600002
.set F_0_25,  0x3e800000
.set F_0_3,   0x3e99999a
.set F_0_4,   0x3ecccccd
.set F_0_42,  0x3ed70a3d
.set F_0_6,   0x3f19999a
.set F_0_8,   0x3f4ccccd
.set F_8_9,   0x3f638e39
.set F_0_9,   0x3f666666
.set F_0_91,  0x3f68f5c3
.set F_0_95,  0x3f733333
.set F_0_98,  0x3f7ae148
.set F_0_99,  0x3f7d70a4
.set F_0_999999, 0x3f7fffef
.set F_0_500001, 0x3f000011
.set F_RAD,   0x3c8efa35
.set F_TAU,   0x40c90fdb

; d0-d5 = box of entity \e at (\x, \y, \z): min x y z, max x y z. The outputs come last, so \x, \y
; and \z may be d0-d2. Clobbers d6, d7, d16-d18.
.macro BOXAT e, x, y, z
    ldp s6, s7, [\e, #EN_WIDTH]
    fmov s16, #0.5
    fmul s6, s6, s16
    fcvt d6, s6
    fcvt d7, s7
    fmov d16, \x
    fmov d17, \y
    fmov d18, \z
    fsub d0, d16, d6
    fmov d1, d17
    fsub d2, d18, d6
    fadd d3, d16, d6
    fadd d4, d17, d7
    fadd d5, d18, d6
.endm
.macro BOXOF e
    ldp d0, d1, [\e, #EN_POS]
    ldr d2, [\e, #EN_POS+16]
    BOXAT \e, d0, d1, d2
.endm
; the same, or the box _ent_set_box gave it. Clobbers x9 too
.macro BOXANY e
    ldr w9, [\e, #E_PF]
    tbz w9, #17, 77001f              ; PF_BOXED
    add x9, \e, #E_BOX
    LDBOX x9
    b 77002f
77001: BOXOF \e
77002:
.endm
.macro STBOX base, off=0
    stp d0, d1, [\base, #\off]
    stp d2, d3, [\base, #\off+16]
    stp d4, d5, [\base, #\off+32]
.endm
.macro LDBOX base, off=0
    ldp d0, d1, [\base, #\off]
    ldp d2, d3, [\base, #\off+16]
    ldp d4, d5, [\base, #\off+32]
.endm
; the box in d0-d5 smaller by d6 on every side
.macro DEFLATE
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    fsub d3, d3, d6
    fsub d4, d4, d6
    fsub d5, d5, d6
.endm
; Aabb::expand_towards on one axis. \t is scratch.
.macro EXPAND lo, hi, v, t
    fcmp \v, #0.0
    fadd \t, \lo, \v
    fcsel \lo, \t, \lo, mi
    fadd \t, \hi, \v
    fcsel \hi, \t, \hi, gt
.endm
; Branch to \to unless box [\b] and box [\q] overlap by more than nothing on every axis.
; NaN never overlaps. Leaves box [\b] in d24-d29. Clobbers d16-d21.
.macro MISS b, q, to
    ldp d16, d17, [\q]
    ldp d18, d19, [\q, #16]
    ldp d20, d21, [\q, #32]
    ldp d24, d25, [\b]
    ldp d26, d27, [\b, #16]
    ldp d28, d29, [\b, #32]
    fcmp d16, d27
    b.pl \to
    fcmp d19, d24
    b.le \to
    fcmp d17, d28
    b.pl \to
    fcmp d20, d25
    b.le \to
    fcmp d18, d29
    b.pl \to
    fcmp d21, d26
    b.le \to
.endm
; ldp and stp for the fields past their reach, any register size
.macro LD2 a, b, base, off, size=8
    ldr \a, [\base, #\off]
    ldr \b, [\base, #\off+\size]
.endm
.macro ST2 a, b, base, off, size=8
    str \a, [\base, #\off]
    str \b, [\base, #\off+\size]
.endm
; set or clear flag bits \bits of the u32 at [\e, #\off] when condition \c holds. Clobbers w16, w17.
.macro FLAGIF e, off, bits, c
    cset w17, \c
    ldr w16, [\e, #\off]
    bic w16, w16, #\bits
    cmp w17, #0
    orr w17, w16, #\bits
    csel w16, w17, w16, ne
    str w16, [\e, #\off]
.endm
.endif

.ifndef ENT_DEFS_ONLY
DCONSTS
.set MAX_BOXES, 640                 ; collision boxes one move looks at

.zerofill __DATA,__common,_ent_g,G_SIZE,6
.zerofill __DATA,__bss,Lbounce,16,3     ; the pack's mcasm/bounce and its size in bytes: {u32 block, f32 restitution, f32 fall reduction}
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _ent_seat
_ent_seat:
    .quad _ent_g + G_PFLAGS, 4
    .quad 0
.text
.globl _ent_g

; ---------------------------------------------------------------------------------------------
; Setup: everything looked up by name once
; ---------------------------------------------------------------------------------------------

; tables for _ent_init: name, bits (blocks and tags) or name, offset into _ent_g (ids)
.macro NAMEV text, v
    .section __TEXT,__cstring,cstring_literals
Lnv\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lnv\@, \v
.endm
.section __DATA,__const
.p2align 3
Lblockbits:
    NAMEV cobweb, CB_COBWEB
    NAMEV powder_snow, CB_POWDER
    NAMEV slime_block, CB_SLIME
    NAMEV honey_block, CB_HONEY
    NAMEV bubble_column, CB_BUBUP
    NAMEV ladder, CB_LADDER
    NAMEV hay_block, CB_HAY
    NAMEV fire, CB_FIRE
    NAMEV soul_fire, CB_SOULFIRE
    NAMEV ice, CB_ICE
    NAMEV frosted_ice, CB_ICE
    NAMEV farmland, CB_FARMLAND
    NAMEV sweet_berry_bush, CB_BERRY
    NAMEV cactus, CB_CACTUS
    NAMEV magma_block, CB_MAGMA
    NAMEV lava_cauldron, CB_LAVACAULD
    NAMEV water_cauldron, CB_CAULD
    NAMEV powder_snow_cauldron, CB_CAULD
    NAMEV moving_piston, CB_MOVING
    NAMEV campfire, CB_CAMPFIRE
    NAMEV soul_campfire, CB_CAMPFIRE | CB_SOULCAMP
    .quad 0
Lblocktags:
    NAMEV climbable, CB_CLIMB
    NAMEV fences, CB_FENCE
    NAMEV walls, CB_WALL
    NAMEV fence_gates, CB_GATE
    NAMEV fall_damage_resetting, CB_FALLRESET
    NAMEV blocks_fluid_flow, CB_FLOWS
    NAMEV suppresses_bounce, CB_NOBOUNCE
    .quad 0
Ldamagetags:
    NAMEV is_fire, DB_FIRE
    NAMEV bypasses_armor, DB_NOARMOR
    NAMEV bypasses_cooldown, DB_NOCOOL
    NAMEV bypasses_invulnerability, DB_NOINVUL
    NAMEV bypasses_effects, DB_NOEFFECTS
    NAMEV bypasses_resistance, DB_NORESIST
    NAMEV no_knockback, DB_NOKB
    NAMEV damages_helmet, DB_HELMET
    NAMEV is_freezing, DB_FREEZE
    .quad 0
Ldamageids:
    NAMEV generic, G_DGENERIC
    NAMEV in_fire, G_DINFIRE
    NAMEV on_fire, G_DONFIRE
    NAMEV lava, G_DLAVA
    NAMEV drown, G_DDROWN
    NAMEV in_wall, G_DINWALL
    NAMEV fall, G_DFALL
    NAMEV out_of_world, G_DVOID
    NAMEV cramming, G_DCRAM
    NAMEV hot_floor, G_DHOTFLOOR
    NAMEV stalagmite, G_DSTALAG
    NAMEV freeze, G_DFREEZE
    NAMEV cactus, G_DCACTUS
    NAMEV magic, G_DMAGIC
    NAMEV wither, G_DWITHER
    NAMEV campfire, G_DCAMPFIRE
    NAMEV sweet_berry_bush, G_DBERRY
    .quad 0
Leffectids:
    NAMEV jump_boost, G_XJUMP
    NAMEV levitation, G_XLEVIT
    NAMEV slow_falling, G_XSLOWFALL
    NAMEV resistance, G_XRESIST
    NAMEV fire_resistance, G_XFIRERES
    NAMEV water_breathing, G_XWATERBR
    NAMEV poison, G_XPOISON
    NAMEV wither, G_XWITHER
    NAMEV regeneration, G_XREGEN
    NAMEV invisibility, G_XINVIS
    .quad 0
Lsoundids:
    NAMEV entity.generic.splash, G_SSPLASH
    NAMEV entity.player.splash.high_speed, G_SHSPLASH
    NAMEV entity.generic.small_fall, G_SSMALLFALL
    NAMEV entity.generic.big_fall, G_SBIGFALL
    NAMEV entity.hostile.small_fall, G_SHSMALLFALL
    NAMEV entity.hostile.big_fall, G_SHBIGFALL
    NAMEV entity.generic.extinguish_fire, G_SHISS
    .quad 0
Lstateids:
    NAMEV dirt, G_DIRT
    NAMEV cauldron, G_CAULDRON
    .quad 0
Ltypetags:
    NAMEV fall_damage_immune, TB_FALLIMM
    NAMEV can_breathe_under_water, TB_BREATHES
    NAMEV freeze_immune_entity_types, TB_NOFREEZE
    NAMEV freeze_hurts_extra_types, TB_FREEZEX
    .quad 0
Ltypebits:
    NAMEV spider, TB_CLIMBER | TB_NOWEB
    NAMEV cave_spider, TB_CLIMBER | TB_NOWEB
    NAMEV wither, TB_NOWEB
    NAMEV fox, TB_NOBERRY | TB_FALL5
    NAMEV frog, TB_FALLM5
    NAMEV goat, TB_FALLM10
.irp n, horse, donkey, mule, skeleton_horse, zombie_horse, llama, trader_llama, camel, camel_husk
    NAMEV \n, TB_FALL6
.endr
    NAMEV bee, TB_NOBERRY | TB_NOLAND | TB_AIR91 | TB_JUMP01
    NAMEV parrot, TB_AIR91
    NAMEV bat, TB_NOPUSH | TB_NOLAND | TB_BAT
    NAMEV shulker, TB_NOPUSH
    NAMEV armor_stand, TB_NOPUSH | TB_BAT
    NAMEV enderman, TB_WATERHURT
    NAMEV blaze, TB_WATERHURT
    NAMEV snow_golem, TB_WATERHURT
    NAMEV strider, TB_WATERHURT | TB_LAVAWALK
    NAMEV iron_golem, TB_KEEPAIR | TB_STOMP
    NAMEV ghast, TB_FLYING
    NAMEV happy_ghast, TB_FLYING
    NAMEV phantom, TB_FLYING
    NAMEV squid, TB_AQUATIC
    NAMEV glow_squid, TB_AQUATIC
    NAMEV cod, TB_AQUATIC
    NAMEV salmon, TB_AQUATIC
    NAMEV tropical_fish, TB_AQUATIC
    NAMEV pufferfish, TB_AQUATIC
    NAMEV tadpole, TB_AQUATIC
    NAMEV nautilus, TB_AQUATIC
.irp n, tadpole, cod, salmon, tropical_fish, pufferfish, squid, glow_squid, dolphin, turtle, axolotl, frog, nautilus, zombie_nautilus
    NAMEV \n, TB_NOFLOW
.endr
    NAMEV polar_bear, TB_WATER98
    NAMEV skeleton_horse, TB_WATER96
    .quad 0
.text

; _ent_init() -> 1 when the pack's tables are there. Idempotent; the first spawn calls it too.
; Main thread, after _pack_open and _jm_init.
FN _ent_init
    ENTER 176
    ADR x19, _ent_g
    ldr w0, [x19, #G_READY]
    cbnz w0, 99f
    ; sections and record counts
    mov w0, #0
    bl _st_rec
    str x0, [x19, #G_STATES]
    cbz x0, 98f
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    mov x10, #ST_SIZE
    udiv x9, x9, x10
    str w9, [x19, #G_NSTATES]
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #G_SHAPES]
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #G_BOXES]
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    str x0, [x19, #G_BLOCKS]
    ldr x9, [sp]
    lsr x9, x9, #6
    str w9, [x19, #G_NBLOCKS]
    mov w0, #SEC_ENTTYPES
    mov x1, sp
    bl _pack_sec
    str x0, [x19, #G_TYPES]
    ldr x9, [sp]
    lsr x9, x9, #6
    str w9, [x19, #G_NTYPES]
    mov w0, #SEC_ITEMS
    mov x1, sp
    bl _pack_sec
    str x0, [x19, #G_ITEMS]
    ldr x9, [sp]
    lsr x9, x9, #6
    str w9, [x19, #G_NITEMS]
    cbz x0, 98f
    ldr w0, [x19, #G_NSTATES]
    mov w1, #4
    bl _calloc
    str x0, [x19, #G_CLASS]
    ldr w0, [x19, #G_NBLOCKS]
    mov w1, #4
    bl _calloc
    mov x20, x0                     ; bits per block, until they are spread over its states
    ldr w0, [x19, #G_NTYPES]
    mov w1, #24
    bl _calloc
    str x0, [x19, #G_TYPEFN]
    ldr w0, [x19, #G_NTYPES]
    mov w1, #8
    bl _calloc
    str x0, [x19, #G_TSND]
    mov w0, #256
    mov w1, #4
    bl _calloc
    str x0, [x19, #G_DMG]
    mov w9, #256
    str w9, [x19, #G_NDMG]
    mov w9, #24
    str w9, [x19, #G_CRAMMING]

    CSTR x0, "mcasm/bounce"
    ADR x1, Lbounce+8
    bl _json_file
    ADR x9, Lbounce
    str x0, [x9]

    ; blocks by name, then by tag
    ADR x21, Lblockbits
1:  ldp x0, x22, [x21], #16
    cbz x0, 2f
    bl _blk_find
    tbnz w0, #31, 1b
    ldr w9, [x20, w0, uxtw #2]
    orr w9, w9, w22
    str w9, [x20, w0, uxtw #2]
    b 1b
2:  ADR x21, Lblocktags
3:  ldp x1, x22, [x21], #16
    cbz x1, 6f
    mov w0, #0
    bl _tag_find
    tbnz w0, #31, 3b
    mov w23, w0
    mov w24, #0
4:  ldr w9, [x19, #G_NBLOCKS]
    cmp w24, w9
    b.hs 3b
    mov w0, w23
    mov w1, w24
    bl _tag_has
    cbz w0, 5f
    ldr w9, [x20, w24, uxtw #2]
    orr w9, w9, w22
    str w9, [x20, w24, uxtw #2]
5:  add w24, w24, #1
    b 4b

    ; spread over the states, with the few properties that matter
6:  mov w24, #0
7:  ldr w9, [x19, #G_NSTATES]
    cmp w24, w9
    b.hs 8f
    ldr x9, [x19, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w24, w10, x9
    ldrh w9, [x9, #ST_BLOCK]
    ldr w1, [x20, w9, uxtw #2]
    mov w0, w24
    bl Lstatebits
    ldr x9, [x19, #G_CLASS]
    str w0, [x9, w24, uxtw #2]
    add w24, w24, #1
    b 7b
8:  mov x0, x20
    bl _free

    ; damage types
    ADR x21, Ldamageids
    ADR x23, Lfinddamage
    bl Lids
    ADR x21, Leffectids
    ADR x23, _eff_find
    bl Lids
    ADR x21, Lsoundids
    ADR x23, _snd_find
    bl Lids
    ADR x21, Ldamagetags
1:  ldp x1, x22, [x21], #16
    cbz x1, 4f
    mov w0, #5
    bl _tag_find
    tbnz w0, #31, 1b
    mov w23, w0
    mov w24, #0
2:  mov w0, w23
    mov w1, w24
    bl _tag_has
    cbz w0, 3f
    ldr x9, [x19, #G_DMG]
    ldr w10, [x9, w24, uxtw #2]
    orr w10, w10, w22
    str w10, [x9, w24, uxtw #2]
3:  add w24, w24, #1
    ldr w9, [x19, #G_NDMG]
    cmp w24, w9
    b.lo 2b
    b 1b

    ; hurt and death sounds: minecraft:entity.<type>.hurt
4:  mov w24, #0
5:  ldr w9, [x19, #G_NTYPES]
    cmp w24, w9
    b.hs 7f
    ldr x9, [x19, #G_TYPES]
    ubfiz x10, x24, #6, #32
    ldr w0, [x9, x10]
    bl _pack_str
    add x25, x0, #10                ; past "minecraft:"
    CSTR x0, "minecraft:entity.%s.hurt"
    bl Ltypesound
    ldr x9, [x19, #G_TSND]
    add x9, x9, w24, uxtw #3
    str w0, [x9]
    CSTR x0, "minecraft:entity.%s.death"
    bl Ltypesound
    ldr x9, [x19, #G_TSND]
    add x9, x9, w24, uxtw #3
    str w0, [x9, #4]
    add w24, w24, #1
    b 5b
7:  ADR x21, Lstateids
    ADR x23, _st_find
    bl Lids
    mov w9, #1
    str w9, [x19, #G_GRIEF]
    ; entity types: by name, then by tag
    ldr w0, [x19, #G_NTYPES]
    mov w1, #4
    bl _calloc
    str x0, [x19, #G_TBITS]
    mov x20, x0
    ADR x21, Ltypebits
71: ldp x0, x22, [x21], #16
    cbz x0, 72f
    bl _ent_find
    tbnz w0, #31, 71b
    ldr w9, [x20, w0, uxtw #2]
    orr w9, w9, w22
    str w9, [x20, w0, uxtw #2]
    b 71b
72: ADR x21, Ltypetags
73: ldp x1, x22, [x21], #16
    cbz x1, 76f
    mov w0, #2
    bl _tag_find
    tbnz w0, #31, 73b
    mov w23, w0
    mov w24, #0
74: ldr w9, [x19, #G_NTYPES]
    cmp w24, w9
    b.hs 73b
    mov w0, w23
    mov w1, w24
    bl _tag_has
    cbz w0, 75f
    ldr w9, [x20, w24, uxtw #2]
    orr w9, w9, w22
    str w9, [x20, w24, uxtw #2]
75: add w24, w24, #1
    b 74b
76: ldr x9, [x19, #G_SEED]
    cbnz x9, 8f
    add x0, x19, #G_SEED
    mov x1, #8
    bl _arc4random_buf
8:  mov w0, #1
    str w0, [x19, #G_READY]
99: LEAVE
98: mov w0, #0
    LEAVE

; w0 = _snd_find(sprintf(x0 format, x25 name)). Uses the caller's frame as text buffer.
Ltypesound:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x25, [sp, #-16]!
    mov x2, x0
    add x0, x29, #32
    mov x1, #160
    bl _snprintf
    add sp, sp, #16
    add x0, x29, #32
    bl _snd_find
    ldp x29, x30, [sp], #32
    ret

; x21 list of {name, offset into _ent_g}, x23 fn(cstr) -> id: stores every id. Uses x22.
Lids:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
1:  ldp x0, x22, [x21], #16
    cbz x0, 2f
    blr x23
    str w0, [x19, x22]
    b 1b
2:  ldp x29, x30, [sp], #16
    ret
Lfinddamage:
    mov x1, x0
    CSTR x0, "minecraft:damage_type"
    b _reg_find

; Lstatebits(w0 state, w1 the block's bits) -> w0 the state's bits
Lstatebits:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov w19, w0
    mov w20, w1
    tbz w20, #4, 1f                 ; bubble column: drag=true pulls down
    CSTR x1, "drag"
    bl Lpropletter
    cmp w0, #'t'
    b.ne 1f
    bic w20, w20, #CB_BUBUP
    orr w20, w20, #CB_BUBDOWN
1:  tst w20, #CB_BERRY
    b.eq 2f
    mov w0, w19
    CSTR x1, "age"
    bl Lpropletter
    cmp w0, #'0'
    b.eq 2f
    orr w20, w20, #CB_BERRYGROWN
2:  tst w20, #CB_CAMPFIRE
    b.eq 22f
    mov w0, w19
    CSTR x1, "lit"
    bl Lpropletter
    cmp w0, #'t'
    b.eq 22f
    bic w20, w20, #CB_CAMPFIRE
22: mov w0, w19                     ; open trapdoors
    CSTR x1, "open"
    bl Lpropletter
    cmp w0, #'t'
    b.ne 3f
    mov w0, w19
    CSTR x1, "half"
    bl Lpropletter
    cmp w0, #'t'                    ; top and bottom. A door says upper and lower
    b.eq 21f
    cmp w0, #'b'
    b.ne 3f
21:
    orr w20, w20, #CB_TRAPOPEN
3:  tst w20, #(CB_TRAPOPEN | CB_LADDER)
    b.eq 4f
    mov w0, w19
    CSTR x1, "facing"
    bl Lpropletter
    mov w9, #0
    cmp w0, #'s'
    csinc w9, w9, wzr, ne           ; south 1
    mov w10, #2
    cmp w0, #'w'
    csel w9, w10, w9, eq
    mov w10, #3
    cmp w0, #'e'
    csel w9, w10, w9, eq
    orr w20, w20, w9, lsl #CB_FACE
4:  mov w0, w19
    CSTR x1, "vertical_direction"
    bl Lpropletter
    cmp w0, #'u'
    b.ne 5f
    mov w0, w19
    CSTR x1, "thickness"
    bl _st_get_str
    cbz x0, 5f
    CSTR x1, "tip"
    bl _strcmp
    cbnz w0, 5f
    orr w20, w20, #CB_STALAG
5:  mov w0, w20
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; w0 state, x1 property -> w0 first letter of its value, 0 without the property
Lpropletter:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _st_get_str
    cbz x0, 1f
    ldrb w0, [x0]
1:  ldp x29, x30, [sp], #16
    ret

; _ent_register(w0 type, fn tick(EN*), fn hurt or NULL, fn death or NULL): the type's own behaviour.
; tick replaces _ent_living_tick(e, 0). hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0
; replaces _ent_living_hurt. death(EN*, w1 damage type, x2 attacker) runs once when health reaches 0.
FN _ent_register
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    bl _ent_init
    ldp x9, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ADR x10, _ent_g
    ldr w11, [x10, #G_NTYPES]
    cmp w9, w11
    b.hs 1f
    ldr x10, [x10, #G_TYPEFN]
    mov w11, #24
    umaddl x10, w9, w11, x10
    stp x1, x2, [x10]
    str x3, [x10, #16]
1:  ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------------------------------------
; The pool, the level's list, the id hash and the grid
; ---------------------------------------------------------------------------------------------

; _ent_level(LVL*) -> its entity list, made on first use
FN _ent_level
    ldr x9, [x0, #LVL_ENTS]
    cbz x9, 1f
    mov x0, x9
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    mov w0, #1
    mov w1, #LE_SIZE
    bl _calloc
    str x0, [x19, #LVL_ENTS]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ent_spawn(LVL*, w1 type, d0 x, d1 y, d2 z) -> EN* or NULL (unknown type, no memory). The feet are
; at the position. Size, health and attributes come from the entity type; its random and UUID are new.
FN _ent_spawn
    ENTER
    mov x19, x0
    mov w20, w1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ADR x22, _ent_g
    ldr w9, [x22, #G_READY]
    cbnz w9, 1f
    bl _ent_init
    cbz w0, 9f
1:  ldr w9, [x22, #G_NTYPES]
    cmp w20, w9
    b.hs 9f
    mov x0, x19
    bl _ent_level
    cbz x0, 9f
    mov x23, x0
    ldr x21, [x22, #G_FREE]
    cbnz x21, 3f
    mov w0, #64                     ; another slab. Records never move and slabs are never freed
    mov w1, #E_STRIDE
    bl _calloc
    cbz x0, 9f
    mov x21, x0
    mov w9, #63
2:  add x10, x0, #E_STRIDE
    str x10, [x0, #EN_NEXT]
    mov x0, x10
    subs w9, w9, #1
    b.ne 2b
    str xzr, [x0, #EN_NEXT]
3:  ldr x9, [x21, #EN_NEXT]
    str x9, [x22, #G_FREE]
    mov x0, x21
    mov x1, #E_STRIDE
    bl _bzero

    ldr w9, [x22, #G_NEXTID]
    add w9, w9, #1
    str w9, [x22, #G_NEXTID]
    mov w10, #EF2_ALIVE
    stp w9, w20, [x21, #EN_ID]
    str w10, [x21, #EN_FLAGS]
    str x19, [x21, #EN_LEVEL]
    stp d8, d9, [x21, #EN_POS]
    str d10, [x21, #EN_POS+16]
    stp d8, d9, [x21, #EN_PREV]
    str d10, [x21, #EN_PREV+16]
    add x10, x21, #E_FROM
    stp d8, d9, [x10]
    str d10, [x10, #16]
    ldr x9, [x22, #G_TYPES]
    ubfiz x10, x20, #6, #32
    add x9, x9, x10
    ldp s0, s1, [x9, #ET_WIDTH]
    stp s0, s1, [x21, #EN_WIDTH]
    ldr s0, [x9, #ET_EYE]
    ldr s1, [x9, #ET_STEP]
    str s0, [x21, #E_EYE]
    str s1, [x21, #E_STEP]
    ldp s0, s1, [x9, #ET_HEALTH]
    stp s0, s0, [x21, #EN_HEALTH]
    str s1, [x21, #EN_SPEED]
    ldp s0, s1, [x9, #ET_ARMOR]
    str s0, [x21, #E_ARMOR]
    str s1, [x21, #E_KBRES]
    LITD d0, Lp08
    str d0, [x21, #E_GRAV]
    mov w9, #300
    str w9, [x21, #EN_AIR]
    mov w9, #-1
    str w9, [x21, #E_LASTDMG]
    str w9, [x21, #EN_OWNER]

    ; Entity's constructor: a random of its own, and Mth.createInsecureUUID from it
    ldr x1, [x22, #G_SEED]
    MOV64 x9, 0x9e3779b97f4a7c15
    add x1, x1, x9
    str x1, [x22, #G_SEED]
    MOV64 x9, 0xbf58476d1ce4e5b9
    eor x1, x1, x1, lsr #30
    mul x1, x1, x9
    eor x1, x1, x1, lsr #27
    add x0, x21, #EN_RNG
    bl _lr_seed
    add x0, x21, #EN_RNG
    bl _lr_long
    and x0, x0, #0xffffffffffff0fff
    orr x0, x0, #0x4000
    str x0, [x21, #EN_UUID]
    add x0, x21, #EN_RNG
    bl _lr_long
    and x0, x0, #0x3fffffffffffffff
    orr x0, x0, #0x8000000000000000
    str x0, [x21, #EN_UUID+8]

    ; the end of the level's list, the id hash and the grid
    ldr x9, [x22, #G_SEQ]
    add x9, x9, #1
    str x9, [x22, #G_SEQ]
    str x9, [x21, #E_SEQ]
    ldr x9, [x23, #LE_TAIL]
    str x9, [x21, #E_LPREV]
    add x10, x9, #E_LNEXT
    cmp x9, #0
    csel x10, x10, x23, ne          ; LE_HEAD is the first field
    str x21, [x10]
    str x21, [x23, #LE_TAIL]
    ldr w9, [x23, #LE_COUNT]
    add w9, w9, #1
    str w9, [x23, #LE_COUNT]
    mov x0, x21
    bl Lhashin
    mov x0, x21
    bl _ent_resized
    mov x0, x21
    LEAVE
9:  mov x0, #0
    LEAVE

; Lhashin(EN*), Lhashout(EN*): the id hash. Leaf.
Lhashin:
    ldr w9, [x0, #EN_ID]
    and w9, w9, #1023
    ADR x10, _ent_g + G_HASH
    ldr x11, [x10, w9, uxtw #3]
    str x11, [x0, #E_HNEXT]
    str x0, [x10, w9, uxtw #3]
    ret
Lhashout:
    ldr w9, [x0, #EN_ID]
    and w9, w9, #1023
    ADR x10, _ent_g + G_HASH
    add x10, x10, w9, uxtw #3
1:  ldr x11, [x10]
    cbz x11, 2f
    cmp x11, x0
    add x12, x11, #E_HNEXT
    csel x10, x10, x12, eq
    b.ne 1b
    ldr x11, [x0, #E_HNEXT]
    str x11, [x10]
2:  ret

; _ent_set_id(EN*, w1 id): the id a server gave it
FN _ent_set_id
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl Lhashout
    ldp x0, x1, [sp, #16]
    str w1, [x0, #EN_ID]
    bl Lhashin
    ldp x29, x30, [sp], #32
    ret

; _ent_by_id(w0 id) -> EN* or NULL, in any level. Removed ones are not found.
FN _ent_by_id
    and w9, w0, #1023
    ADR x10, _ent_g + G_HASH
    ldr x10, [x10, w9, uxtw #3]
1:  cbz x10, 2f
    ldr w9, [x10, #EN_ID]
    cmp w9, w0
    b.eq 2f
    ldr x10, [x10, #E_HNEXT]
    b 1b
2:  mov x0, x10
    ret

; _ent_box(const EN*, x1 f64 out[6]): its box, min x y z, max x y z. Leaf, clobbers x9, d0-d7, d16-d18
FN _ent_box
    BOXANY x0
    STBOX x1
    ret

; _ent_set_box(EN*, const f64[6]): from now on this is its box, wherever EN_POS is; nothing but another call moves it. For
; what hangs on a wall. Its type does without the first 48 bytes of EN_EXTRA. Leaf
FN _ent_set_box
    LDBOX x1
    add x9, x0, #E_BOX
    STBOX x9
    ldr w9, [x0, #E_PF]
    orr w9, w9, #PF_BOXED
    str w9, [x0, #E_PF]
    ; box searches look for EN_POS as far away as the widest entity reaches
    ldp d6, d7, [x0, #EN_POS]
    ldr d7, [x0, #EN_POS+16]
    fsub d0, d6, d0
    fsub d3, d3, d6
    fsub d2, d7, d2
    fsub d5, d5, d7
    fmaxnm d0, d0, d3
    fmaxnm d2, d2, d5
    fmaxnm d0, d0, d2
    ldr x9, [x0, #EN_LEVEL]
    ldr x9, [x9, #LVL_ENTS]
    ldr d1, [x9, #LE_MAXHALF]
    fmaxnm d0, d0, d1
    str d0, [x9, #LE_MAXHALF]
    b _ent_moved

; _ent_set_size(EN*, s0 width, s1 height, s2 eye height)
FN _ent_set_size
    stp s0, s1, [x0, #EN_WIDTH]
    str s2, [x0, #E_EYE]
; _ent_resized(EN*): call after writing EN_WIDTH or EN_HEIGHT yourself
FN _ent_resized
    ldr x9, [x0, #EN_LEVEL]
    ldr x9, [x9, #LVL_ENTS]
    ldp s0, s1, [x0, #EN_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmov d2, #0.5
    fmul d0, d0, d2
    ldp d2, d3, [x9, #LE_MAXHALF]
    fmaxnm d0, d0, d2
    fmaxnm d1, d1, d3
    stp d0, d1, [x9, #LE_MAXHALF]
; _ent_moved(EN*): call after writing EN_POS yourself, so that box searches find it. Leaf.
FN _ent_moved
    ldr w12, [x0, #EN_FLAGS]
    tst w12, #EF2_REMOVED
    b.ne 3f
    ldr w12, [x0, #E_PF]
    ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    asr w9, w9, #3
    asr w10, w10, #3
    tbz w12, #0, 1f
    LD2 w13, w14, x0, E_CX, 4
    cmp w13, w9
    ccmp w14, w10, #0, eq
    b.eq 3f
    LD2 x13, x14, x0, E_GNEXT    ; unlink
    str x13, [x14]
    cbz x13, 1f
    str x14, [x13, #E_GPREV]
1:  ST2 w9, w10, x0, E_CX, 4
    tst w12, #PF_FILED
    orr w12, w12, #PF_FILED
    str w12, [x0, #E_PF]
    ldr x11, [x0, #EN_LEVEL]
    ldr x11, [x11, #LVL_ENTS]
    add x11, x11, #LE_GRID
    MOV32 w13, 73856093
    MOV32 w14, 19349663
    mul w9, w9, w13
    mul w10, w10, w14
    eor w9, w9, w10
    eor w9, w9, w9, lsr #13
    and w9, w9, #1023
    add x11, x11, w9, uxtw #3
    ldr x13, [x11]
    ST2 x13, x11, x0, E_GNEXT
    str x0, [x11]
    cbz x13, 3f
    add x14, x0, #E_GNEXT
    str x14, [x13, #E_GPREV]
3:  ret

; _ent_set_pos(EN*, d0 x, d1 y, d2 z): a teleport. The previous position stays.
FN _ent_set_pos
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS+16]
    b _ent_moved

.zerofill __DATA,__common,_ent_hit_fn,8,3      ; fn(EN*, w1 damage type, s0 what comes through, x2 attacker) or 0: _dm_mob_hit
.globl _ent_hit_fn
.comm _ent_struck_fn,8,3                        ; fn(EN*, w1 damage type, x2 attacker) or 0, for one hit: animal_land.s
.globl _ent_ambient_fn
.zerofill __DATA,__common,_ent_ambient_fn,8,3  ; fn(EN*) or 0 for the next _ent_living_tick only: Mob.baseTick's idle sound, whose
                                        ; draw comes after the base tick's own; without it the mob's own code draws first
.zerofill __DATA,__common,_ent_gone_fn,8,3     ; fn(EN*) or 0: _sb_gone
.globl _ent_gone_fn
; _ent_remove(EN*): it does not exist any more, so its scores and its place in a team go too.
; _ent_forget(EN*): it only leaves this level's list: saved with its chunk, a world that is left, a server's entity.
; Both: it is gone for every search at once. The record is reused after the current
; loop over the level's entities, or at once outside of one. Safe to call twice in such a loop.
FN _ent_remove
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x9, _ent_gone_fn
    ldr x9, [x9]
    cbz x9, 2f
    blr x9
2:
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _ent_forget
1:  ret
FN _ent_forget
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    orr w9, w9, #EF2_REMOVED
    str w9, [x19, #EN_FLAGS]
    bl Lhashout
    ldr w9, [x19, #E_PF]
    tbz w9, #0, 1f
    bic w9, w9, #PF_FILED
    str w9, [x19, #E_PF]
    LD2 x13, x14, x19, E_GNEXT
    str x13, [x14]
    cbz x13, 1f
    str x14, [x13, #E_GPREV]
1:  ldr x20, [x19, #EN_LEVEL]
    ldr x20, [x20, #LVL_ENTS]
    ldr w9, [x20, #LE_DEAD]
    add w9, w9, #1
    str w9, [x20, #LE_DEAD]
    ldr w9, [x20, #LE_BUSY]
    cbnz w9, 9f
    mov x0, x20
    bl Lsweep
9:  LEAVE

; Lsweep(LE*): frees the removed ones: first nobody may target them, then their stacks and records go.
Lsweep:
    ENTER
    mov x20, x0
    ldr w9, [x20, #LE_DEAD]
    cbz w9, 9f
    ldr x19, [x20, #LE_HEAD]
1:  cbz x19, 3f
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #1
    b.ls 2f
    ldr w10, [x9, #EN_FLAGS]
    tst w10, #EF2_REMOVED
    b.eq 2f
    str xzr, [x19, #EN_TARGET]
2:  ldr x19, [x19, #E_LNEXT]
    b 1b
3:  ldr x19, [x20, #LE_HEAD]
4:  cbz x19, 8f
    ldr x21, [x19, #E_LNEXT]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.eq 7f
    ADR x22, _ent_g
    ldr x9, [x22, #G_FREEHOOK]
    cbz x9, 5f
    mov x0, x19
    blr x9
5:  ldr x9, [x19, #EN_AI]
    cbz x9, 51f
    mov x0, x19
    bl _ai_free
51: ldr x0, [x19, #EN_STACK+SK_COMP]
    bl _item_comp_release
    mov w23, #0
6:  add x9, x19, #EN_EQUIP
    add x9, x9, w23, uxtw
    ldr x0, [x9, #SK_COMP]
    bl _item_comp_release
    add w23, w23, #SK_SIZE
    cmp w23, #SK_SIZE*6
    b.lo 6b
    ldr x9, [x19, #E_LPREV]
    cmp x9, #0
    add x10, x9, #E_LNEXT
    csel x10, x10, x20, ne
    str x21, [x10]
    add x10, x21, #E_LPREV
    add x11, x20, #LE_TAIL
    cmp x21, #0
    csel x10, x10, x11, ne
    str x9, [x10]
    ldr w9, [x20, #LE_COUNT]
    sub w9, w9, #1
    str w9, [x20, #LE_COUNT]
    mov w9, #EF2_REMOVED            ; stays marked, so that a late _ent_tick or _ent_moved leaves it alone
    str w9, [x19, #EN_FLAGS]
    ldr x9, [x22, #G_FREE]
    str x9, [x19, #EN_NEXT]
    str x19, [x22, #G_FREE]
7:  mov x19, x21
    b 4b
8:  str wzr, [x20, #LE_DEAD]
9:  LEAVE

; _ent_each(LVL*, fn(EN*, ctx), ctx): every entity in the order they joined. fn may spawn (the new
; ones are not visited) and remove.
FN _ent_each
    ENTER
    ldr x20, [x0, #LVL_ENTS]
    cbz x20, 9f
    mov x21, x1
    mov x22, x2
    ADR x9, _ent_g
    ldr x23, [x9, #G_SEQ]
    ldr w9, [x20, #LE_BUSY]
    add w9, w9, #1
    str w9, [x20, #LE_BUSY]
    ldr x19, [x20, #LE_HEAD]
1:  cbz x19, 3f
    ldr x9, [x19, #E_SEQ]
    cmp x9, x23
    b.hi 3f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 2f
    mov x0, x19
    mov x1, x22
    blr x21
2:  ldr x19, [x19, #E_LNEXT]
    b 1b
3:  mov x0, x20
    bl Lunbusy
9:  LEAVE
; Lunbusy(LE*): a loop is over
Lunbusy:
    ldr w9, [x0, #LE_BUSY]
    subs w9, w9, #1
    str w9, [x0, #LE_BUSY]
    b.eq Lsweep
    ret

; _ent_clear(LVL*): removes every entity (a world is left)
FN _ent_clear
    ADR x1, Lremoveone
    b _ent_each
Lremoveone:
    b _ent_forget

; _ent_in_box(LVL*, const double box[6], EN **out, w3 cap) -> w0 count. Entities whose box overlaps
; by more than nothing, in the order they joined; the first cap of them.
.set INBOX_SORT, 48                 ; more hits than this and the list is walked instead of sorted
FN _ent_in_box
    ENTER 48
    ldr x19, [x0, #LVL_ENTS]
    mov x20, x2
    mov w21, w3
    mov w22, #0
    cbz x19, 9f
    cmp w21, #0
    b.le 9f
    LDBOX x1
    STBOX sp
    ; the columns that can hold the feet of an entity that reaches the box
    ldr d6, [x19, #LE_MAXHALF]
    fsub d0, d0, d6
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d5, d5, d6
    fcvtms w23, d0
    fcvtms w24, d2
    fcvtms w25, d3
    fcvtms w26, d5
    asr w23, w23, #3
    asr w24, w24, #3
    asr w25, w25, #3
    asr w26, w26, #3
    sub w9, w25, w23
    sub w10, w26, w24
    cmp w9, #8
    ccmp w10, #8, #2, lo
    b.hs 5f
    mov w27, w24
1:  cmp w27, w26
    b.gt 4f
    MOV32 w13, 73856093
    MOV32 w14, 19349663
    mul w9, w23, w13
    mul w10, w27, w14
    eor w9, w9, w10
    eor w9, w9, w9, lsr #13
    and w9, w9, #1023
    add x10, x19, #LE_GRID
    ldr x28, [x10, w9, uxtw #3]
2:  cbz x28, 3f
    LD2 w9, w10, x28, E_CX, 4       ; buckets are shared by far columns
    cmp w9, w23
    ccmp w10, w27, #0, eq
    b.ne 22f
    BOXANY x28
    ldp d16, d17, [sp]
    ldp d18, d19, [sp, #16]
    ldp d20, d21, [sp, #32]
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 22f
    fcmp d3, d16
    fccmp d4, d17, #4, gt
    fccmp d5, d18, #4, gt
    b.le 22f
    cmp w22, w21
    b.eq 5f                         ; too many: the first ones by order are wanted
    cmp w22, #INBOX_SORT
    b.eq 5f
    ; insert by join number
    mov w9, w22
    ldr x10, [x28, #E_SEQ]
21: cbz w9, 20f
    sub w11, w9, #1
    ldr x12, [x20, w11, uxtw #3]
    ldr x13, [x12, #E_SEQ]
    cmp x13, x10
    b.lo 20f
    str x12, [x20, w9, uxtw #3]
    mov w9, w11
    b 21b
20: str x28, [x20, w9, uxtw #3]
    add w22, w22, #1
22: ldr x28, [x28, #E_GNEXT]
    b 2b
3:  add w23, w23, #1
    cmp w23, w25
    b.le 1b
    sub w23, w25, #0                ; next row: back to the first column
    ldr d0, [sp]
    ldr d6, [x19, #LE_MAXHALF]
    fsub d0, d0, d6
    fcvtms w23, d0
    asr w23, w23, #3
    add w27, w27, #1
    b 1b
4:  b 9f

5:  mov w22, #0                     ; the plain walk
    ldr x28, [x19, #LE_HEAD]
6:  cbz x28, 9f
    ldr w9, [x28, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 7f
    BOXANY x28
    ldp d16, d17, [sp]
    ldp d18, d19, [sp, #16]
    ldp d20, d21, [sp, #32]
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 7f
    fcmp d3, d16
    fccmp d4, d17, #4, gt
    fccmp d5, d18, #4, gt
    b.le 7f
    str x28, [x20, w22, uxtw #3]
    add w22, w22, #1
    cmp w22, w21
    b.eq 9f
7:  ldr x28, [x28, #E_LNEXT]
    b 6b
9:  mov w0, w22
    LEAVE

; ---------------------------------------------------------------------------------------------
; Blocks around a box
; ---------------------------------------------------------------------------------------------

; Lcells(x0 box[6], x1 out i32[6]): the cells a box touches: floor of the low, ceil - 1 of the high
; corner. A box of more than 512 cells along an axis (or NaN) gives an empty range. Leaf.
Lcells:
    ldp d0, d1, [x0]
    ldp d2, d3, [x0, #16]
    ldp d4, d5, [x0, #32]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    fcvtps w12, d3
    fcvtps w13, d4
    fcvtps w14, d5
    sub w12, w12, #1
    sub w13, w13, #1
    sub w14, w14, #1
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    mov w15, #512
    scvtf d0, w15
    fcmp d3, d0
    fccmp d4, d0, #0, mi
    fccmp d5, d0, #0, mi
    b.mi 1f
    mov w12, #0
    mov w9, #1
1:  stp w9, w10, [x1]
    stp w11, w12, [x1, #8]
    stp w13, w14, [x1, #16]
    ret

; _ent_boxes(LVL*, const double bounds[6], double *out or NULL, w3 cap, i32 *cells or NULL) -> w0 n
; The collision boxes of blocks that overlap bounds, in world space, z then y then x order, at most
; cap; with cells the {x, y, z, state} each belongs to. Without out it stops at the first and gives 1.
; block_collision_scan.rs. Shapes that depend on the entity (powder snow, scaffolding) are the pack's.
FN _ent_boxes
    ENTER 96
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov x23, x4
    mov w27, #0
    ADR x28, _ent_g
    mov x0, x20
    add x1, sp, #0
    bl Lcells
    ldr w26, [sp, #8]
1:  ldr w9, [sp, #20]
    cmp w26, w9
    b.gt 81f
    ldr w25, [sp, #4]
    sub w25, w25, #1                ; the row below, for shapes taller than their block
2:  ldr w9, [sp, #16]
    cmp w25, w9
    b.gt 8f
    ldr w24, [sp]
3:  ldr w9, [sp, #12]
    cmp w24, w9
    b.gt 7f
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _lvl_get
    cbz w0, 6f
    str w0, [sp, #24]
    ldr x9, [x28, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldr w10, [x9, #ST_FLAGS]
    tbz w10, #0, 6f                 ; SF_COLLIDES
    ldr x11, [x28, #G_BOXES]
    ldr x12, [x28, #G_SHAPES]
    ldrh w13, [x9, #ST_COLL]
    add x12, x12, w13, uxtw #3
    ldp w13, w14, [x12]
    cbz w14, 6f
    mov w15, #48
    umaddl x11, w13, w15, x11
    scvtf d30, w24
    scvtf d31, w25
    scvtf d7, w26
4:  ldp d0, d1, [x11]
    ldp d2, d3, [x11, #16]
    ldp d4, d5, [x11, #32]
    fadd d0, d0, d30
    fadd d1, d1, d31
    fadd d2, d2, d7
    fadd d3, d3, d30
    fadd d4, d4, d31
    fadd d5, d5, d7
    STBOX sp, 48-16
    add x12, sp, #48-16
    MISS x12, x20, 5f
    add w27, w27, #1
    cbz x21, 9f
    stp d24, d25, [x21], #16
    stp d26, d27, [x21], #16
    stp d28, d29, [x21], #16
    cbz x23, 41f
    ldr w10, [sp, #24]
    stp w24, w25, [x23], #8
    stp w26, w10, [x23], #8
41: cmp w27, w22
    b.hs 9f
5:  add x11, x11, #48
    subs w14, w14, #1
    b.ne 4b
6:  add w24, w24, #1
    b 3b
7:  add w25, w25, #1
    b 2b
8:  add w26, w26, #1
    b 1b
81: ADR x9, _blk_npistons           ; and what a piston moves, which is not in its cell yet
    ldr w9, [x9]
    cbz w9, 9f
    mov x0, x19
    mov x1, x20
    mov x2, x21
    sub w3, w22, w27
    mov x4, x23
    bl _blk_pistonboxes
    add w27, w27, w0
9:  mov w0, w27
    LEAVE

; _ent_block(LVL*, w1 x, w2 y, w3 z) -> w0 state, w1 its CB_* bits
FN _ent_block
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _lvl_get
    ADR x9, _ent_g
    ldr x9, [x9, #G_CLASS]
    ldr w1, [x9, w0, uxtw #2]
    ldp x29, x30, [sp], #16
    ret

; _ent_near(LVL*, const double box[6]) -> w0: the CB_* bits of every cell the box touches, together
FN _ent_near
    ENTER 32
    mov x19, x0
    mov x0, x1
    mov x1, sp
    bl Lcells
    mov w27, #0
    ldr w24, [sp]
1:  ldr w9, [sp, #12]
    cmp w24, w9
    b.gt 9f
    ldr w25, [sp, #4]
2:  ldr w9, [sp, #16]
    cmp w25, w9
    b.gt 4f
    ldr w26, [sp, #8]
3:  ldr w9, [sp, #20]
    cmp w26, w9
    b.gt 5f
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _ent_block
    orr w27, w27, w1
    add w26, w26, #1
    b 3b
5:  add w25, w25, #1
    b 2b
4:  add w24, w24, #1
    b 1b
9:  mov w0, w27
    LEAVE

; ---------------------------------------------------------------------------------------------
; Movement against blocks
; ---------------------------------------------------------------------------------------------

; _ent_collide(EN*, const double wanted[3], double moved[3]): Entity.collide. Resolves the move against
; the blocks, then tries to step up to E_STEP when a wall stopped an entity that stands or lands.
; movement.rs resolve_step_movement; the same code as _phys_step with the entity's own step. Other
; entities (boats, shulkers) and the world border do not stop it.
.set CL_Q, 0
.set CL_BOX, 48
.set CL_BOX2, 96
.set CL_MV, 144
.set CL_CAND, 168
.set CL_LIST, 192
FN _ent_collide
    ENTER (CL_LIST + MAX_BOXES*48)
    mov x19, x0
    mov x21, x1
    mov x20, x2
    ldp d8, d9, [x21]
    ldr d10, [x21, #16]
    fmov d11, d8
    fmov d12, d9
    fmov d13, d10
    fmul d0, d8, d8
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcmp d0, #0.0
    b.eq 9f
    BOXOF x19
    STBOX sp, CL_BOX
    EXPAND d0, d3, d8, d6
    EXPAND d1, d4, d9, d6
    EXPAND d2, d5, d10, d6
    STBOX sp, CL_Q
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #CL_LIST
    mov w3, #MAX_BOXES
    mov x4, #0
    bl _ent_boxes
    mov w4, w0
    mov x0, x20
    add x1, sp, #CL_BOX
    mov x2, x21
    add x3, sp, #CL_LIST
    bl _phys_collide
    ldp d11, d12, [x20]
    ldr d13, [x20, #16]
    ldr s14, [x19, #E_STEP]
    fcmp s14, #0.0
    b.le 9f
    fcmp d9, d12                    ; landed = the fall was cut short
    cset w25, ne
    fcmp d9, #0.0
    cset w9, mi
    and w25, w25, w9
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #1, #1           ; EF2_GROUND
    orr w9, w25, w10
    cbz w9, 9f
    fcmp d8, d11
    b.ne 1f
    fcmp d10, d13
    b.eq 9f

    ; Try again from the height it landed at, over every edge height within reach
1:  LDBOX sp, CL_BOX
    cbz w25, 2f
    movi d6, #0
    fadd d0, d0, d6
    fadd d1, d1, d12
    fadd d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d12
    fadd d5, d5, d6
2:  STBOX sp, CL_BOX2
    fcvt d7, s14
    EXPAND d0, d3, d8, d6
    fadd d4, d4, d7
    EXPAND d2, d5, d10, d6
    cbnz w25, 3f
    LITSD 7, F_1EM5
    fsub d1, d1, d7
3:  STBOX sp, CL_Q
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #CL_LIST
    mov w3, #MAX_BOXES
    mov x4, #0
    bl _ent_boxes
    mov w23, w0
    cbz w23, 9f
    stp d8, d9, [sp, #CL_MV]
    str d10, [sp, #CL_MV+16]
    fmul d0, d11, d11
    fmul d1, d13, d13
    fadd d15, d0, d1                ; distance to beat
    fcvt s9, d12                    ; the height already reached

    ; each round takes the smallest candidate above the last one, by float bits
    mov x26, #-0x100000000
5:  mov x10, #0x100000000
    add x9, sp, #CL_LIST
    mov w11, w23
    ldr d7, [sp, #CL_BOX2+8]        ; feet
6:  ldr d0, [x9, #8]
    ldr d1, [x9, #32]
    mov w13, #2
61: fsub d2, d0, d7
    fcvt s2, d2
    fcmp s2, #0.0
    b.mi 62f
    fcmp s2, s9
    b.eq 62f
    fcmp s2, s14
    b.gt 7f                         ; the box's upper edge is higher still
    fmov w14, s2
    sxtw x14, w14
    cmp x14, x26
    b.le 62f
    cmp x14, x10
    csel x10, x14, x10, lt
62: fmov d0, d1
    subs w13, w13, #1
    b.ne 61b
7:  add x9, x9, #48
    subs w11, w11, #1
    b.ne 6b
    mov x9, #0x100000000
    cmp x10, x9
    b.eq 9f                         ; none left
    mov x26, x10
    fmov s0, w10
    fcvt d0, s0
    str d0, [sp, #CL_MV+8]
    add x0, sp, #CL_CAND
    add x1, sp, #CL_BOX2
    add x2, sp, #CL_MV
    add x3, sp, #CL_LIST
    mov w4, w23
    bl _phys_collide
    ldp d0, d1, [sp, #CL_CAND]
    ldr d2, [sp, #CL_CAND+16]
    fmul d3, d0, d0
    fmul d4, d2, d2
    fadd d3, d3, d4
    fcmp d3, d15
    b.le 5b
    ldr d3, [sp, #CL_BOX+8]
    ldr d7, [sp, #CL_BOX2+8]
    fsub d3, d3, d7
    fsub d12, d1, d3
    fmov d11, d0
    fmov d13, d2
9:  stp d11, d12, [x20]
    str d13, [x20, #16]
    LEAVE

; Lnearest(EN* x0, x1 box[6], x2 out i32[3]) -> w0 1 if found: the block with a collision box in the
; box whose centre is nearest to the entity's position. Ties go to the greater y, then z, then x.
; ground_support.rs find_supporting_block.
Lnearest:
    ENTER (128*64)
    mov x19, x0
    mov x20, x2
    ldr x0, [x19, #EN_LEVEL]
    mov x2, sp
    mov w3, #128
    add x4, sp, #(128*48/4096), lsl #12
    add x4, x4, #(128*48 & 4095)
    mov x21, x4
    bl _ent_boxes
    mov w22, w0
    cbz w22, 9f
    fmov d8, #0.5
    ldp d9, d10, [x19, #EN_POS]
    ldr d11, [x19, #EN_POS+16]
    mov w23, #0
1:  ldp w9, w10, [x21], #8
    ldr w11, [x21], #8
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d8
    fadd d1, d1, d8
    fadd d2, d2, d8
    fsub d0, d0, d9
    fsub d1, d1, d10
    fsub d2, d2, d11
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    cbz w23, 2f
    fcmp d0, d7
    b.mi 2f
    b.ne 3f
    cmp w10, w13
    b.ne 11f
    cmp w11, w14
    b.ne 11f
    cmp w9, w12
11: b.le 3f
2:  fmov d7, d0
    mov w12, w9
    mov w13, w10
    mov w14, w11
    mov w23, #1
3:  subs w22, w22, #1
    b.ne 1b
    stp w12, w13, [x20]
    str w14, [x20, #8]
    mov w22, #1
9:  mov w0, w22
    LEAVE

; _ent_support(EN*, const double moved[3] or NULL): Entity.checkSupportingBlock after EF2_GROUND is
; set. Leaves the block in E_SUP with PF_SUP, or PF_NOBLK. ground_support.rs.
FN _ent_support
    ENTER 64
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #E_PF]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.ne 1f
    bic w21, w21, #(PF_SUP | PF_NOBLK)
    b 9f
1:  BOXOF x19
    fmov d4, d1
    LITD d6, Lfoot
    fsub d1, d1, d6
    STBOX sp
    mov x0, x19
    mov x1, sp
    add x2, sp, #48
    bl Lnearest
    mov w22, w0
    cbnz w22, 2f
    tst w21, #PF_NOBLK
    b.ne 2f
    cbz x20, 2f                     ; it slid off an edge: look where it came from
    LDBOX sp
    ldr d6, [x20]
    ldr d7, [x20, #16]
    fneg d6, d6
    fneg d7, d7
    movi d16, #0
    fadd d0, d0, d6
    fadd d1, d1, d16
    fadd d2, d2, d7
    fadd d3, d3, d6
    fadd d4, d4, d16
    fadd d5, d5, d7
    STBOX sp
    mov x0, x19
    mov x1, sp
    add x2, sp, #48
    bl Lnearest
    bic w21, w21, #(PF_SUP | PF_NOBLK)
    orr w21, w21, #PF_NOBLK         ; the block under it now is still none
    b 3f
2:  bic w21, w21, #(PF_SUP | PF_NOBLK)
    mov w0, w22
    orr w9, w21, #PF_NOBLK
    cmp w22, #0
    csel w21, w21, w9, ne
3:  cbz w0, 9f
    orr w21, w21, #PF_SUP
    ldr x9, [sp, #48]
    str x9, [x19, #E_SUP]
    ldr w9, [sp, #56]
    str w9, [x19, #E_SUP+8]
9:  str w21, [x19, #E_PF]
    LEAVE

; _ent_on_pos(EN*, s0 offset, i32 out[3] or NULL) -> w0 state, w1 CB_* bits: Entity.getOnPos, the
; block that far below the feet, or the supporting block for a fence, a wall or a tiny offset.
FN _ent_on_pos
    ENTER 16
    mov x19, x0
    mov x20, x1
    fmov s8, s0
    ldr d1, [x19, #EN_POS+8]
    fcvt d0, s0
    fsub d1, d1, d0
    fcvtms w22, d1
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SUP
    b.eq 1f
    ldr w21, [x19, #E_SUP]
    ldr w23, [x19, #E_SUP+8]
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w21
    ldr w2, [x19, #E_SUP+4]
    mov w3, w23
    bl _ent_block
    ldr w9, [x19, #E_SUP+4]
    LITS s1, F_1EM5
    fcmp s8, s1
    b.le 3f
    tst w1, #(CB_WALL | CB_GATE)
    b.ne 3f
    tst w1, #CB_FENCE
    b.eq 2f
    fmov s1, #0.5
    fcmp s8, s1
    b.gt 2f
3:  mov w22, w9
    b 8f
1:  ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    fcvtms w21, d0
    fcvtms w23, d1
2:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _ent_block
8:  cbz x20, 9f
    stp w21, w22, [x20]
    str w23, [x20, #8]
9:  LEAVE

; _ent_block_at(EN*) -> w0 state, w1 CB_* bits of the block the feet are in
FN _ent_block_at
    ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_POS+8]
    ldr d2, [x0, #EN_POS+16]
    ldr x0, [x0, #EN_LEVEL]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    b _ent_block

; Lcoef(w0 state) -> s0 friction, s1 speed factor, s2 jump factor. Leaf.
Lcoef:
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldp s0, s1, [x9, #ST_FRICTION]
    ldr s2, [x9, #ST_JUMP]
    ret
; _ent_friction(EN*, s0 offset) -> s0: friction of the block that far below
FN _ent_friction
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, #0
    bl _ent_on_pos
    bl Lcoef
    ldp x29, x30, [sp], #16
    ret
; _ent_speed_factor(EN*) -> s0: Entity.getBlockSpeedFactor. The block at the feet, or below them
; when that one does nothing (and is not water or a bubble column).
FN _ent_speed_factor
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _ent_block_at
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldr s1, [x9, #ST_SPEED]
    ldrb w10, [x9, #ST_FLUID]
    ldr w11, [x9, #ST_FLAGS]
    and w11, w11, #SF_WATERLOGGED
    cmp w10, #1                     ; the water and bubble column blocks, not a waterlogged one
    ccmp w11, #0, #0, eq
    b.eq 1f
    fmov s0, #1.0
    fcmp s1, s0
    b.ne 1f
    mov x0, x19
    LITS s0, F_0_500001
    mov x1, #0
    bl _ent_on_pos
    bl Lcoef
1:  fmov s0, s1
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ent_applies(const double wanted[3], const double moved[3]) -> w0: Entity.move changes the position
; only for a real move or when next to nothing was lost. Leaf.
FN _ent_applies
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    LITD d6, Leps
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsub d0, d0, d3
    fcmp d3, d6
    cset w0, gt
    fcmp d0, d6
    cset w1, mi
    orr w0, w0, w1
    ret

; _ent_break_fall(EN*, const double from[3]): what the move from there to EN_POS passed through ends a
; fall: a block of fall_damage_resetting on the line of the feet clears EN_FALL, water the box swept
; over sets PF_TOUCHW. Simplified from FallBreak::along: one straight sweep, not one per axis.
FN _ent_break_fall
    ENTER 128
    mov x19, x0
    mov x20, x1
    BOXOF x19
    STBOX sp, 48
    ldp d8, d9, [x20]
    ldr d10, [x20, #16]
    BOXAT x19, d8, d9, d10
    ldp d16, d17, [sp, #48]
    ldp d18, d19, [sp, #64]
    ldp d20, d21, [sp, #80]
    fminnm d0, d0, d16
    fminnm d1, d1, d17
    fminnm d2, d2, d18
    fmaxnm d3, d3, d19
    fmaxnm d4, d4, d20
    fmaxnm d5, d5, d21
    STBOX sp, 48
    ldp d11, d12, [x19, #EN_POS]
    ldr d13, [x19, #EN_POS+16]
    fsub d11, d11, d8               ; the move
    fsub d12, d12, d9
    fsub d13, d13, d10
    add x0, sp, #48
    mov x1, sp
    bl Lcells
    ldr w24, [sp]
1:  ldr w9, [sp, #12]
    cmp w24, w9
    b.gt 9f
    ldr w25, [sp, #4]
2:  ldr w9, [sp, #16]
    cmp w25, w9
    b.gt 4f
    ldr w26, [sp, #8]
3:  ldr w9, [sp, #20]
    cmp w26, w9
    b.gt 5f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _ent_block
    cbz w0, 7f
    tst w1, #CB_FALLRESET
    b.eq 6f
    ; the feet's line against the whole block, slab by slab
    movi d0, #0
    fmov d1, #1.0
    scvtf d2, w24
    fmov d3, d8
    fmov d4, d11
    bl Lslab
    scvtf d2, w25
    fmov d3, d9
    fmov d4, d12
    bl Lslab
    scvtf d2, w26
    fmov d3, d10
    fmov d4, d13
    bl Lslab
    fcmp d0, d1
    b.hi 7f
    str xzr, [x19, #EN_FALL]
    b 7f
6:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _ent_fluid_at
    cmp w0, #1
    b.ne 7f
    fcvt d0, s0
    scvtf d1, w25
    fadd d0, d0, d1
    ldr d1, [sp, #56]
    fcmp d1, d0
    b.pl 7f
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_TOUCHW
    str w9, [x19, #E_PF]
7:  add w26, w26, #1
    b 3b
5:  add w25, w25, #1
    b 2b
4:  add w24, w24, #1
    b 1b
9:  LEAVE
; narrows [d0, d1] to where d3 + t*d4 lies in [d2, d2 + 1]. Leaf.
Lslab:
    fmov d5, #1.0
    fadd d5, d2, d5
Lslabrange:                         ; the same for [d2, d5]
    fcmp d4, #0.0
    b.eq 1f
    fsub d6, d2, d3
    fdiv d6, d6, d4
    fsub d7, d5, d3
    fdiv d7, d7, d4
    fminnm d16, d6, d7
    fmaxnm d17, d6, d7
    fmaxnm d0, d0, d16
    fminnm d1, d1, d17
    ret
1:  fcmp d3, d2
    b.mi 2f
    fcmp d3, d5
    b.ls 3f
2:  fmov d0, #2.0
3:  ret

; ---------------------------------------------------------------------------------------------
; Water and lava
; ---------------------------------------------------------------------------------------------

; _ent_fluid_at(LVL*, w1 x, w2 y, w3 z) -> w0 0 none, 1 water, 2 lava; s0 FluidState.getHeight (1 under
; the same fluid), s1 its own height, w1 1 if it is falling
FN _ent_fluid_at
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str x23, [sp, #48]
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _lvl_get
    ADR x23, _ent_g
    ldr x23, [x23, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x23
    ldrb w0, [x9, #ST_FLUID]
    movi d0, #0
    movi d1, #0
    mov w1, #0
    cbz w0, 9f
    ldrb w10, [x9, #ST_FLEVEL]
    stp w0, w10, [sp, #56]
    mov x0, x19
    mov w1, w20
    add w2, w21, #1
    mov w3, w22
    bl _lvl_get
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x23
    ldrb w11, [x9, #ST_FLUID]       ; what is above
    ldp w0, w10, [sp, #56]
    and w9, w10, #15
    ucvtf s1, w9
    fmov s2, #9.0
    fdiv s1, s1, s2
    fmov s0, #1.0
    cmp w11, w0
    fcsel s0, s0, s1, eq
    lsr w1, w10, #7
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldr x23, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; _ent_flow(LVL*, w1 x, w2 y, w3 z, double out[3]): the direction a fluid block flows in, at most of
; length 1. fluid_flow.rs flow_at: the differences are rounded as f32 before they are added.
.section __TEXT,__const
Lsides: .long 0, -1, 2,  1, 0, 5,  0, 1, 3,  -1, 0, 4   ; dx, dz, bit in ST_STURDY: north east south west
.text
FN _ent_flow
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov x23, x4
    bl _ent_fluid_at
    mov w24, w0                     ; kind
    mov w25, w1                     ; falling
    fmov s10, s1                    ; own height
    movi d8, #0
    movi d9, #0
    cbz w24, 8f
    ADR x26, Lsides
    mov w27, #4
1:  ldp w9, w10, [x26], #12
    add w28, w20, w9
    add w9, w22, w10
    str w9, [sp]
    mov x0, x19
    mov w1, w28
    mov w2, w21
    mov w3, w9
    bl _ent_fluid_at
    cbz w0, 11f
    cmp w0, w24
    b.ne 3f
11: fcmp s1, #0.0
    b.eq 2f
    fsub s0, s10, s1
    b 22f
2:  mov x0, x19                     ; an open neighbour: does it run down there?
    mov w1, w28
    mov w2, w21
    ldr w3, [sp]
    bl _ent_block
    tst w1, #CB_FLOWS
    b.ne 3f
    mov x0, x19
    mov w1, w28
    sub w2, w21, #1
    ldr w3, [sp]
    bl _ent_fluid_at
    cmp w0, w24
    b.ne 3f
    fcmp s1, #0.0
    b.le 3f
    LITS s0, F_8_9
    fsub s0, s1, s0
    fsub s0, s10, s0
22: fcmp s0, #0.0
    b.eq 3f
    ldur w9, [x26, #-12]
    scvtf s1, w9
    fmul s1, s1, s0
    fcvt d1, s1
    fadd d8, d8, d1
    ldur w9, [x26, #-8]
    scvtf s1, w9
    fmul s1, s1, s0
    fcvt d1, s1
    fadd d9, d9, d1
3:  subs w27, w27, #1
    b.ne 1b
    movi d0, #0
    cbz w25, 7f
    ; falling next to a wall: mostly down
    ADR x26, Lsides
    mov w27, #0                     ; side * 2 + 1 for the block above the neighbour
4:  lsr w11, w27, #1
    mov w12, #12
    umaddl x11, w11, w12, x26
    ldp w9, w10, [x11]
    ldr w28, [x11, #8]
    add w1, w20, w9
    and w2, w27, #1
    add w2, w2, w21
    add w3, w22, w10
    mov x0, x19
    bl _ent_block
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldrb w10, [x9, #ST_FLUID]
    cmp w10, w24
    b.eq 5f
    tst w1, #CB_ICE
    b.ne 5f
    ldrb w10, [x9, #ST_STURDY]
    lsr w10, w10, w28
    tbz w10, #0, 5f
    fmov d0, d8
    movi d1, #0
    fmov d2, d9
    bl Lnormal
    fmov d8, d0
    fmov d9, d2
    fmov d3, #-6.0
    fadd d0, d1, d3
    b 7f
5:  add w27, w27, #1
    cmp w27, #8
    b.ne 4b
6:  movi d0, #0
7:  fmov d1, d0
    fmov d0, d8
    fmov d2, d9
    bl Lnormal
    stp d0, d1, [x23]
    str d2, [x23, #16]
    LEAVE
8:  stp xzr, xzr, [x23]
    str xzr, [x23, #16]
    LEAVE

; d0-d2 = its unit vector, zero when shorter than 1e-5. Vec3::normalize. Leaf, clobbers d3-d6.
Lnormal:
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    LITSD 4, F_1EM5
    fcmp d3, d4
    b.mi 1f
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    ret
1:  movi d0, #0
    movi d1, #0
    movi d2, #0
    ret

; _ent_fluids(EN*): Entity.updateFluidInteraction. Measures water and lava around the box, sets
; EF2_INWATER, EF2_INLAVA, PF_EYEW, PF_EYEL, E_WATERH and E_LAVAH, and lets currents push the entity.
; entity_fluid.rs update and apply_currents_to, mobs/living.rs fluid_currents.
.set FL_BOX, 0          ; f64[6] deflated box
.set FL_CELLS, 48       ; i32[6]
.set FL_FLOW, 72        ; f64[3]
.set FL_ACC, 96         ; {f64 x, y, z, height} for water, then lava
.set FL_BLOCK, 160      ; i32 block x and z of the feet
FN _ent_fluids
    ENTER 176
    mov x19, x0
    ldr x20, [x19, #EN_LEVEL]
    ldr w21, [x19, #EN_FLAGS]
    ldr w22, [x19, #E_PF]
    bic w21, w21, #(EF2_INWATER | EF2_INLAVA)
    bic w22, w22, #(PF_EYEW | PF_EYEL)
    bic w22, w22, #PF_TOUCHW
    BOXOF x19
    fmov d12, d1                    ; feet
    LITD d6, Lp001
    DEFLATE
    STBOX sp, FL_BOX
    fmov d13, d1
    movi v0.2d, #0
    stp q0, q0, [sp, #FL_ACC]
    stp q0, q0, [sp, #FL_ACC+32]
    ldr s0, [x19, #E_EYE]
    fcvt d0, s0
    fadd d14, d0, d12               ; eye height in the world
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    stp w9, w10, [sp, #FL_BLOCK]
    add x0, sp, #FL_BOX
    add x1, sp, #FL_CELLS
    bl Lcells
    ldr w24, [sp, #FL_CELLS]
1:  ldr w9, [sp, #FL_CELLS+12]
    cmp w24, w9
    b.gt 9f
    ldr w25, [sp, #FL_CELLS+4]
2:  ldr w9, [sp, #FL_CELLS+16]
    cmp w25, w9
    b.gt 8f
    ldr w26, [sp, #FL_CELLS+8]
3:  ldr w9, [sp, #FL_CELLS+20]
    cmp w26, w9
    b.gt 7f
    mov x0, x20
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _ent_fluid_at
    cbz w0, 6f
    scvtf d1, w25
    fcvt d0, s0
    ldr s2, [x19, #EN_MAXHP]        ; a mob's height is level / 9 as f64 (mobs/living/fluid_heights.rs), a
    fcmp s2, #0.0                   ; thing's as f32 (motion/fluids.rs)
    b.le 31f
    fmov d2, #9.0
    fmul d0, d0, d2
    frintn d0, d0
    fdiv d0, d0, d2
31: fadd d8, d1, d0                 ; surface
    fcmp d8, d13
    b.mi 6f
    sub w27, w0, #1                 ; 0 water, 1 lava
    mov w9, #EF2_INWATER
    lsl w9, w9, w27
    orr w21, w21, w9
    ldp w9, w10, [sp, #FL_BLOCK]
    cmp w9, w24
    ccmp w10, w26, #0, eq
    b.ne 4f
    fcmp d14, d1
    b.lt 4f
    fcmp d14, d8
    b.hi 4f
    mov w9, #PF_EYEW
    lsl w9, w9, w27
    orr w22, w22, w9
4:  add x28, sp, #FL_ACC
    ubfiz x9, x27, #5, #32
    add x28, x28, x9
    ldr d9, [x28, #24]
    fsub d8, d8, d12
    fmaxnm d9, d9, d8
    str d9, [x28, #24]
    mov x0, x20
    mov w1, w24
    mov w2, w25
    mov w3, w26
    add x4, sp, #FL_FLOW
    bl _ent_flow
    ldp d0, d1, [sp, #FL_FLOW]
    ldr d2, [sp, #FL_FLOW+16]
    LITD d3, Lp4
    fcmp d9, d3                     ; a thin layer so far: a weak current
    b.pl 5f
    fmul d0, d0, d9
    fmul d1, d1, d9
    fmul d2, d2, d9
5:  ldp d3, d4, [x28]
    ldr d5, [x28, #16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x28]
    str d5, [x28, #16]
6:  add w26, w26, #1
    b 3b
7:  add w25, w25, #1
    b 2b
8:  add w24, w24, #1
    b 1b

9:  str w21, [x19, #EN_FLAGS]
    str w22, [x19, #E_PF]
    ldr d0, [sp, #FL_ACC+24]
    ldr d1, [sp, #FL_ACC+56]
    str d0, [x19, #E_WATERH]
    str d1, [x19, #E_LAVAH]
    tst w21, #(EF2_INWATER | EF2_INLAVA)
    b.eq 99f
    ADR x10, _ent_g
    ldr x10, [x10, #G_TBITS]
    ldr w9, [x19, #EN_TYPE]
    ldr w9, [x10, w9, uxtw #2]
    tst w9, #TB_NOFLOW
    b.ne 99f
    ; the push: each fluid's direction at its own strength, together
    ldp d0, d1, [sp, #FL_ACC]
    ldr d2, [sp, #FL_ACC+16]
    LITD d7, Lwaterflow
    bl Limpulse
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ldp d0, d1, [sp, #FL_ACC+32]
    ldr d2, [sp, #FL_ACC+48]
    LITD d7, Llavaflow
    ldr w9, [x20, #LVL_FLAGS]
    tbz w9, #2, 1f
    LITD d7, Lfastlava
1:  bl Limpulse
    fadd d0, d8, d0
    fadd d1, d9, d1
    fadd d2, d10, d2
    ldr d8, [x19, #EN_VEL]
    ldr d9, [x19, #EN_VEL+8]
    ldr d10, [x19, #EN_VEL+16]
    fadd d3, d8, d0
    fadd d4, d10, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fadd d3, d3, d4
    LITD d4, Ltiny2
    fcmp d3, d4
    b.pl 2f
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    LITSD 4, F_1EM5
    fcmp d3, d4
    b.le 2f
    LITD d11, Lminpush
    fcmp d3, d11
    b.pl 2f
    bl Lnormal
    fmul d0, d0, d11
    fmul d1, d1, d11
    fmul d2, d2, d11
2:  fadd d0, d8, d0
    fadd d1, d9, d1
    fadd d2, d10, d2
    fsub d3, d0, d0                 ; finite?
    fsub d4, d1, d1
    fsub d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fcmp d3, #0.0
    b.ne 99f
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
99: LEAVE
; d0-d2 accumulated flow, d7 strength -> d0-d2 push. CurrentAccumulator::impulse. Clobbers d3-d6.
Limpulse:
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    LITSD 4, F_1EM5
    fcmp d3, d4
    b.pl 1f
    movi d0, #0
    movi d1, #0
    movi d2, #0
    ret
1:  mov x16, x30
    bl Lnormal
    mov x30, x16
    fmul d0, d0, d7
    fmul d1, d1, d7
    fmul d2, d2, d7
    ret

; _ent_water_entry(EN*, w1 quiet): what follows _ent_fluids. Water ends a fall, and coming into it
; splashes unless quiet (its first tick, or it was in water already).
; water_splash.rs: the sound and the exact number of random draws; the particles are not sent.
FN _ent_water_entry
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 9f
    str xzr, [x19, #EN_FALL]
    cbnz w1, 9f
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    LITSD 3, F_0_2
    fmul d0, d0, d0
    fmul d0, d0, d3
    fmul d1, d1, d1
    fmul d2, d2, d2
    fmul d2, d2, d3
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fcvt s0, d0
    LITS s3, F_0_2
    fmul s8, s0, s3
    fmov s1, #1.0
    fminnm s8, s8, s1
    ADR x20, _ent_g
    fmov s1, #0.25
    fcmp s8, s1
    ldp w9, w10, [x20, #G_SSPLASH]
    csel w21, w9, w10, mi
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s9, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fsub s0, s9, s0
    LITS s1, F_0_4
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s4, s1, s0
    fmov s3, s8
    mov w1, w21
    bl Lsoundat
    ; two loops of 1 + width * 20 particles: three doubles a bubble, two a drop
    ldr s0, [x19, #EN_WIDTH]
    fmov s1, #20.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    fcvtps w9, s0
    mov w10, #10
    mul w22, w9, w10
1:  cmp w22, #0
    b.le 9f
    add x0, x19, #EN_RNG
    bl _lr_int
    sub w22, w22, #1
    b 1b
9:  LEAVE

; Lsoundat(x19 EN*, w1 sound id or negative, s3 volume, s4 pitch): plays it at the entity
Lsoundat:
    tbnz w1, #31, 1f
    ldr w0, [x19, #E_PF]
    tbnz w0, #15, 1f                ; PF_SILENT
    ldr x0, [x19, #EN_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    b _lvl_sound
1:  ret

; ---------------------------------------------------------------------------------------------
; Effects and small questions about one entity
; ---------------------------------------------------------------------------------------------

; what aicore.s does for a mob with EN_AI. These empty ones are replaced by its own when it is linked.
; In a section of their own, or the calls here would be bound to them at once (see WEAK in gui.s).
.macro WEAKFN name
    .globl \name
    .weak_definition \name
\name:
.endm
.section __TEXT,__fallback,regular,pure_instructions
ent_weak:
    nop
WEAKFN _mob_step
WEAKFN _ai_begin
WEAKFN _ai_step
WEAKFN _ai_body
WEAKFN _ai_on_hurt
WEAKFN _ai_free
WEAKFN _lead_tick               ; lead.s
    ret
WEAKFN _mount_ridden            ; mount.s: nobody rides
WEAKFN _mount_fall
WEAKFN _mount_fallen
WEAKFN _lvl_rests               ; level.s
WEAKFN _veh_count               ; vehicle.s
    mov w0, #0
    mov w1, #0
    ret
WEAKFN _veh_root
    ldr w0, [x0, #EN_ID]
    ret
WEAKFN _veh_crowd
    mov w0, w3
    ret
WEAKFN _em_swing_ticks          ; entmodel.s: spears take longer
    mov w0, #6
    ret
WEAKFN _se_mob_volume                 ; without soundev.s
    fmov s0, #1.0
    ret
.text

; \w = TB_* of entity \e. Clobbers x16, x17.
.macro TBITS w, e
    ADR x17, _ent_g
    ldr x17, [x17, #G_TBITS]
    ldr w16, [\e, #EN_TYPE]
    ldr \w, [x17, w16, uxtw #2]
.endm

; _ent_effect(EN*, w1 effect id) -> w0 amplifier, or -1 without it. Leaf: x9-x12.
FN _ent_effect
    ldr w9, [x0, #E_NEFF]
    add x10, x0, #E_EFF
1:  cbz w9, 2f
    ldp w11, w12, [x10], #EI_SIZE
    sub w9, w9, #1
    cmp w11, w1
    b.ne 1b
    mov w0, w12
    ret
2:  mov w0, #-1
    ret

; _ent_add_effect(EN*, w1 effect id, w2 amplifier, w3 ticks or -1, w4 EI flags) -> w0 1 if it changed
; something. MobEffectInstance.update without the hidden weaker effect: a stronger one replaces, an
; equal one only lengthens. At most E_MAXEFF at once. Leaf.
FN _ent_add_effect
    tbnz w1, #31, 8f
    ldr w9, [x0, #E_NEFF]
    add x10, x0, #E_EFF
    mov w13, w9
1:  cbz w13, 3f
    ldp w11, w12, [x10]
    cmp w11, w1
    b.eq 2f
    add x10, x10, #EI_SIZE
    sub w13, w13, #1
    b 1b
2:  cmp w2, w12
    b.lt 8f
    b.gt 4f
    ldr w12, [x10, #EI_DUR]
    cmp w3, w12
    b.hi 4f                         ; unsigned: -1 is the longest
    b 8f
3:  cmp w9, #E_MAXEFF
    b.hs 8f
    add w9, w9, #1
    str w9, [x0, #E_NEFF]
4:  stp w1, w2, [x10]
    stp w3, w4, [x10, #EI_DUR]
    mov w0, #1
    ret
8:  mov w0, #0
    ret

; _ent_remove_effect(EN*, w1 effect id) -> w0 1 if it had it. Leaf.
FN _ent_remove_effect
    ldr w9, [x0, #E_NEFF]
    add x10, x0, #E_EFF
    mov w13, w9
1:  cbz w13, 3f
    ldr w11, [x10]
    sub w13, w13, #1
    cmp w11, w1
    b.eq 2f
    add x10, x10, #EI_SIZE
    b 1b
2:  sub w9, w9, #1
    str w9, [x0, #E_NEFF]
    ADR x11, _ent_g                 ; no longer invisible
    ldr w11, [x11, #G_XINVIS]
    cmp w11, w1
    b.ne 4f
    ldr w11, [x0, #EN_FLAGS]
    and w11, w11, #~EF2_INVISIBLE
    str w11, [x0, #EN_FLAGS]
4:  cbz w13, 5f
    ldr q0, [x10, #EI_SIZE]
    str q0, [x10], #EI_SIZE
    sub w13, w13, #1
    b 4b
5:  mov w0, #1
    ret
3:  mov w0, #0
    ret

; _ent_heal(EN*, s0 amount): LivingEntity.heal. Leaf.
FN _ent_heal
    ldp s1, s2, [x0, #EN_HEALTH]
    fcmp s1, #0.0
    b.ls 1f
    fadd s1, s1, s0
    fminnm s1, s1, s2
    str s1, [x0, #EN_HEALTH]
1:  ret

; _ent_set_jumping(EN*, w1 0 or 1): LivingEntity.setJumping for a mob without EN_AI. Leaf.
FN _ent_set_jumping
    ldr w9, [x0, #E_PF]
    bfi w9, w1, #8, #1              ; PF_JUMP
    str w9, [x0, #E_PF]
    ret

; _ent_set_player(PL*, VT*, IV*, LVL*): the local player that is pushed, picks up and draws orbs.
; Zeros: nobody. G_PFLAGS (EPF_*) is written by the caller every tick.
FN _ent_set_player
    ADR x9, _ent_g
    stp x0, x1, [x9, #G_PLAYER]
    stp x2, x3, [x9, #G_INV]
    ret

; _ent_gravity(EN*) -> d0: living.rs effective_gravity
FN _ent_gravity
    ldr w9, [x0, #EN_FLAGS]
    movi d0, #0
    tbnz w9, #6, 1f                 ; EF2_NOGRAV
    ldr d0, [x0, #E_GRAV]
    ldr w9, [x0, #E_NEFF]
    cbz w9, 1f
    ldr d1, [x0, #EN_VEL+8]
    fcmp d1, #0.0
    b.hi 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _ent_g
    ldr w1, [x9, #G_XSLOWFALL]
    bl _ent_effect
    ldp x29, x30, [sp], #16
    tbnz w0, #31, 1f
    LITD d1, Lp01
    fminnm d0, d0, d1
1:  ret

; _ent_climbable(EN*) -> w0 1: LivingEntity.onClimbable: a climbable block at the feet, or an open
; trapdoor that continues the ladder below it. A spider climbs when it pushed against a wall.
FN _ent_climbable
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    TBITS w9, x19
    tst w9, #TB_CLIMBER
    b.eq 1f
    ldr w0, [x19, #E_PF]
    ubfx w0, w0, #13, #1            ; PF_CLIMBNOW
    b 9f
1:  bl _ent_block_at
    ubfx w0, w1, #6, #1             ; CB_CLIMB
    cbnz w0, 9f
    tst w1, #CB_TRAPOPEN
    b.eq 9f
    mov w20, w1
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+8]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    sub w2, w2, #1
    ldr x0, [x19, #EN_LEVEL]
    bl _ent_block
    mov w0, #0
    tst w1, #CB_LADDER
    b.eq 9f
    eor w9, w1, w20
    tst w9, #(3 << CB_FACE)
    cset w0, eq
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ent_eye_y(EN*) -> d0. Leaf.
FN _ent_eye_y
    ldr d0, [x0, #EN_POS+8]
    ldr s1, [x0, #E_EYE]
    fcvt d1, s1
    fadd d0, d0, d1
    ret

; _ent_in_rain(EN*) -> w0 1: rain falls on its feet or the top of its box. The level has no
; per-biome precipitation here: any place under the open sky counts while it rains.
FN _ent_in_rain
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x0, [x19, #EN_LEVEL]
    ldr s0, [x0, #LVL_RAIN]
    LITS s1, F_0_2
    fcmp s0, s1
    mov w9, #0
    b.le 1f
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    bl _lvl_height
    ldr d1, [x19, #EN_POS+8]
    ldr s2, [x19, #EN_HEIGHT]
    fcvt d2, s2
    fadd d1, d1, d2
    fcvtms w9, d1
    cmp w9, w0
    cset w9, ge
1:  mov w0, w9
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------------------------------------
; Falling and landing
; ---------------------------------------------------------------------------------------------

; Lblockfall(x19 EN*): playBlockFallSound: the block 0.2 below, half as loud, three quarters the pitch
Lblockfall:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    LITS s0, F_0_2
    mov x1, #0
    bl _ent_on_pos
    cbz w0, 1f
    ADR x9, _ent_g
    ldp x10, x11, [x9, #G_STATES]
    ldr x11, [x9, #G_BLOCKS]
    mov w12, #ST_SIZE
    umaddl x10, w0, w12, x10
    ldrh w10, [x10, #ST_BLOCK]
    add x10, x11, x10, lsl #6
    ldrh w1, [x10, #BK_SNDFALL]
    cbz w1, 1f
    ldr s3, [x10, #BK_VOLUME]
    ldr s4, [x10, #BK_PITCH]
    fmov s5, #0.5
    fmul s3, s3, s5
    fmov s5, #0.75
    fmul s4, s4, s5
    bl Lsoundat
1:  ldp x29, x30, [sp], #16
    ret

; _ent_fall_damage(EN*, d0 distance, s1 multiplier, w1 damage type) -> w0 1 if it hurt.
; living.rs cause_fall_damage_at: floor((distance + 1e-6 - safe) * multiplier), 3 blocks are safe.
FN _ent_fall_damage
    ENTER
    mov x19, x0
    fmov d8, d0
    fmov s9, s1
    mov w20, w1
    TBITS w9, x19
    tst w9, #TB_FALLIMM
    b.ne 8f
    mov x0, x19                     ; whoever rides it falls too
    bl _mount_fall
    mov w22, w0
    fmov d10, d8
    mov x0, x19
    ADR x21, _ent_g
    ldr w1, [x21, #G_XJUMP]
    bl _ent_effect
    add w9, w0, #1
    scvtf d1, w9
    fmov d2, #3.0
    TBITS w9, x19
    tst w9, #TB_FALL6
    fmov d3, #6.0
    fcsel d2, d3, d2, ne
    tst w9, #TB_FALL5
    fmov d3, #5.0
    fcsel d2, d3, d2, ne
    fadd d1, d2, d1
    LITD d0, Lfoot
    fadd d0, d8, d0
    fsub d0, d0, d1
    fcvt d1, s9
    fmul d0, d0, d1
    fmov d1, #0.5
    fmul d1, d0, d1
    tst w9, #TB_FALL6
    fcsel d0, d1, d0, ne
    frintm d0, d0
    fsub d1, d0, d3
    tst w9, #TB_FALLM5
    fcsel d0, d1, d0, ne
    fmov d1, #10.0
    fsub d1, d0, d1
    tst w9, #TB_FALLM10
    fcsel d0, d1, d0, ne
    fcmp d0, #0.0
    b.le 8f
    fcvt s8, d0
    ; Monster.getFallSounds has its own pair; big from 5 points on
    ldr w9, [x19, #EN_TYPE]
    ldr x10, [x21, #G_TYPES]
    add x10, x10, x9, lsl #6
    ldrb w10, [x10, #ET_CATEGORY]
    ldp w11, w12, [x21, #G_SSMALLFALL]
    ldp w13, w14, [x21, #G_SHSMALLFALL]
    cmp w10, #0
    csel w11, w13, w11, eq
    csel w12, w14, w12, eq
    fmov s1, #4.0
    fcmp s8, s1
    csel w1, w12, w11, gt
    fmov s3, #1.0
    fmov s4, #1.0
    cbnz w22, 1f                    ; a horse has made its own
    bl Lsoundat
1:  bl Lblockfall
    mov x0, x19
    mov w1, w20
    fmov s0, s8
    mov x2, #0
    bl _ent_hurt
    cbz w22, 2f
    mov x0, x19
    fmov d0, d10
    fmov s1, s9
    mov w1, w20
    bl _mount_fallen
2:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _ent_fall_on(EN*): Block.fallOn of the block 0.2 below for the distance in EN_FALL. block_landing.rs.
; Turtle eggs do not break here.
FN _ent_fall_on
    ENTER 16
    mov x19, x0
    LITS s0, F_0_2
    mov x1, sp
    bl _ent_on_pos
    mov w20, w1
    bl _ent_bounce
    fmov s0, #1.0
    fsub s0, s0, s1
    fcvt d0, s0
    ldr d8, [x19, #EN_FALL]
    fmul d8, d8, d0                 ; a bed or a shelf mushroom takes its share
    ADR x21, _ent_g
    ldr w22, [x21, #G_DFALL]
    fmov s9, #1.0
    tst w20, #CB_POWDER             ; only a sound, and that is the particles' owner's
    b.ne 9f
    MOV32 w16, (CB_HAY | CB_HONEY)
    tst w20, w16
    b.eq 1f
    LITS s9, F_0_2
1:  tst w20, #CB_SLIME
    b.eq 2f
    movi d9, #0
2:  tst w20, #CB_STALAG
    b.eq 3f
    fmov d0, #2.5
    fadd d8, d8, d0
    fmov s9, #2.0
    ldr w22, [x21, #G_DSTALAG]
3:  tst w20, #CB_FARMLAND
    b.eq 7f
    ; FarmlandBlock.fallOn: trampled to dirt by anything big enough
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    fcvt d0, s0
    fmov d1, #0.5
    fsub d1, d8, d1
    fcmp d0, d1
    b.pl 7f
    ldr s0, [x19, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 7f
    ldp s0, s1, [x19, #EN_WIDTH]
    fmul s2, s0, s0
    fmul s2, s2, s1
    MOV32 w9, 0x3f03126f            ; 0.512
    fmov s1, w9
    fcmp s2, s1
    b.le 7f
    ldr w9, [x21, #G_GRIEF]
    ldr w4, [x21, #G_DIRT]
    cbz w9, 7f
    tbnz w4, #31, 7f
    ldr x0, [x19, #EN_LEVEL]
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    mov w5, #UPD_ALL
    bl _lvl_set
7:  mov x0, x19
    fmov d0, d8
    fmov s1, s9
    mov w1, w22
    bl _ent_fall_damage
9:  LEAVE

; ---------------------------------------------------------------------------------------------
; Entity.move for the living
; ---------------------------------------------------------------------------------------------

; _ent_move(EN*): moves it by EN_VEL. living.rs do_move: stuck blocks, collision and step, the
; collision flags, the block it stands on, fall distance and landing, bounce, the block's speed factor.
; A wanted move beyond 256 blocks an axis is cut and NaN counts as 0 (vanilla does not need that).
.set MV_WANT, 0
.set MV_MOVED, 24
FN _ent_move
    ENTER 64
    mov x19, x0
    ldp d8, d9, [x19, #EN_VEL]
    ldr d10, [x19, #EN_VEL+16]
    movi d0, #0
    mov w9, #256
    scvtf d1, w9
    fneg d2, d1
.irp r, d8, d9, d10
    fcmp \r, \r
    fcsel \r, \r, d0, vc
    fminnm \r, \r, d1
    fmaxnm \r, \r, d2
.endr
    ldr w20, [x19, #E_PF]
    bic w20, w20, #PF_TOUCHW
    str w20, [x19, #E_PF]
    ldr w21, [x19, #EN_FLAGS]
    tst w20, #PF_NOPHYS
    b.eq 1f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d0, d8
    fadd d1, d1, d9
    fadd d2, d2, d10
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    bic w21, w21, #(EF2_HCOLLIDE | EF2_VCOLLIDE)
    str w21, [x19, #EN_FLAGS]
    mov x0, x19
    bl _ent_moved
    LEAVE

1:  mov x0, x19                     ; stuck in a cobweb and the like: once, and all speed is gone
    bl Lunstick
    stp d8, d9, [sp, #MV_WANT]
    str d10, [sp, #MV_WANT+16]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    add x9, x19, #E_FROM
    stp d0, d1, [x9]
    str d2, [x9, #16]
    mov x0, x19
    add x1, sp, #MV_WANT
    add x2, sp, #MV_MOVED
    bl _ent_collide
    ldp d11, d12, [sp, #MV_MOVED]
    ldr d13, [sp, #MV_MOVED+16]
    add x9, x19, #E_MOVED
    stp d11, d12, [x9]
    str d13, [x9, #16]
    movi d14, #0                    ; how far the feet really came down
    add x0, sp, #MV_WANT
    add x1, sp, #MV_MOVED
    bl _ent_applies
    cbz w0, 2f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d0, d11
    fadd d3, d1, d12
    fadd d2, d2, d13
    fsub d14, d3, d1
    stp d0, d3, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
2:  LITSD 7, F_1EM5
    fsub d0, d11, d8
    fabs d0, d0
    fcmp d0, d7
    cset w22, ge                    ; stopped along x
    fsub d0, d13, d10
    fabs d0, d0
    fcmp d0, d7
    cset w23, ge                    ; along z
    fcmp d9, d12
    cset w24, ne                    ; up or down
    fcmp d9, #0.0
    cset w25, mi
    and w25, w25, w24               ; on something
    ldr w21, [x19, #EN_FLAGS]
    bic w21, w21, #(EF2_HCOLLIDE | EF2_VCOLLIDE | EF2_GROUND)
    orr w9, w22, w23
    orr w21, w21, w9, lsl #2
    orr w21, w21, w24, lsl #3
    orr w21, w21, w25, lsl #1
    str w21, [x19, #EN_FLAGS]
    mov x0, x19
    add x1, sp, #MV_MOVED
    bl _ent_support

    ; the fall
    ldr d0, [x19, #EN_FALL]
    fcmp d0, #0.0
    b.gt 3f
    fcmp d14, #0.0
    b.pl 4f
3:  mov x0, x19
    add x1, x19, #E_FROM
    bl _ent_break_fall
4:  ldr d0, [x19, #EN_FALL]
    fcmp d14, #0.0
    b.pl 5f
    fsub d0, d0, d14
5:  ldr w9, [x19, #E_PF]
    tst w9, #PF_TOUCHW
    b.ne 51f
    tst w21, #EF2_INWATER
    b.eq 52f
51: movi d0, #0
    b 53f
52: tst w21, #EF2_INLAVA
    b.eq 53f
    fmov d1, #0.5
    fmul d0, d0, d1
53: str d0, [x19, #EN_FALL]
    cbz w25, 6f
    TBITS w9, x19
    tst w9, #TB_NOLAND
    b.ne 6f
    fcmp d0, #0.0
    b.le 54f
    mov x0, x19
    bl _ent_fall_on
54: str xzr, [x19, #EN_FALL]

    ; restituteMovementAfterCollisions: a mob stops at what it hits. Slime, beds and shelf mushrooms throw it back
6:  ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    movi d3, #0
    cbz w22, 61f
    fneg d0, d0
    fmul d0, d0, d3
61: cbz w23, 62f
    fneg d2, d2
    fmul d2, d2, d3
62: stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    cbz w24, 7f
    fcmp d9, #0.0
    b.eq 7f
    fmov d9, d1                     ; speed at the impact
    movi d8, #0                     ; the bounce
    cbz w25, 63f
    mov x0, x19
    bl _ent_gravity
    fmov d15, d0
    fneg d1, d9
    fcmp d1, d15
    b.le 63f
    mov x0, x19
    LITS s0, F_0_2
    mov x1, #0
    bl _ent_on_pos
    tst w1, #CB_NOBOUNCE
    b.ne 63f
    bl _ent_bounce
    fcmp s0, #0.0
    b.le 63f
    fcvt d4, s0
    fdiv d0, d12, d9                ; the part of the fall that was free
    LITSD 2, F_0_98
    fmov d3, #1.0
    fsub d2, d2, d3
    fmul d2, d0, d2
    fadd d2, d3, d2
    fmul d0, d0, d15
    fsub d0, d0, d9
    fmul d0, d0, d2
    fmul d0, d0, d4
    str d0, [x19, #EN_VEL+8]
    b 7f
63: fsub d0, d8, d9
    fmul d0, d0, d8
    str d0, [x19, #EN_VEL+8]

7:  mov x0, x19                     ; its footsteps
    adrp x16, _mob_step@GOTPAGE
    ldr x16, [x16, _mob_step@GOTPAGEOFF]
    blr x16
    mov x0, x19                     ; soul sand and honey slow the horizontal speed
    bl _ent_speed_factor
    fcvt d0, s0
    ldr d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d1, d1, d0
    fmul d2, d2, d0
    str d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    mov x0, x19
    bl _ent_moved
    LEAVE

; Lunstick(x0 EN*, d8-d10 wanted move): Entity.move's stuckSpeedMultiplier: scales the move once and
; clears it and the velocity. Leaf: d0-d7, x9.
Lunstick:
    add x9, x0, #E_STUCK
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    LITD d4, Leps
    fcmp d3, d4
    b.le 1f
    fmul d8, d8, d0
    fmul d9, d9, d1
    fmul d10, d10, d2
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+16]
1:  ret

; ---------------------------------------------------------------------------------------------
; Travel: input, ground, air, water, lava, climbing
; ---------------------------------------------------------------------------------------------

; _ent_move_relative(EN*, s0 speed): Entity.moveRelative with EN_MOVE and EN_YAW
FN _ent_move_relative
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldp s1, s2, [x19, #EN_MOVE]
    ldr s3, [x19, #EN_MOVE+8]
    fcvt d1, s1
    fcvt d2, s2
    fcvt d3, s3
    stp d1, d2, [sp, #56]
    str d3, [sp, #72]
    ldr s1, [x19, #EN_YAW]
    add x0, sp, #32
    add x1, sp, #56
    bl _jm_input_vector
    ldp d0, d1, [sp, #32]
    ldr d2, [sp, #48]
    fadd d3, d0, d1
    fadd d3, d3, d2
    fsub d3, d3, d3                 ; 0 for finite numbers, NaN otherwise
    fcmp d3, #0.0
    b.ne 1f
    ldp d4, d5, [x19, #EN_VEL]
    ldr d6, [x19, #EN_VEL+16]
    fadd d4, d4, d0
    fadd d5, d5, d1
    fadd d6, d6, d2
    stp d4, d5, [x19, #EN_VEL]
    str d6, [x19, #EN_VEL+16]
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; _ent_travel(EN*): LivingEntity.travel for one tick, after EN_MOVE and EN_SPEED are set. A type may
; put its own function into E_TRAVEL (fish, bats, bees); it can call the parts below.
FN _ent_travel
    ldr x9, [x0, #E_TRAVEL]
    cbz x9, 1f
    br x9
1:  TBITS w9, x0
    tst w9, #TB_FLYING
    b.eq 2f
    LITS s0, F_0_02
    fmov s1, s0
    b _ent_travel_flying
2:  ldr w10, [x0, #EN_FLAGS]
    tst w10, #(EF2_INWATER | EF2_INLAVA)
    b.eq _ent_travel_air
    tst w9, #TB_LAVAWALK
    b.eq _ent_travel_fluid
    tst w10, #EF2_INLAVA
    b.eq _ent_travel_fluid
; _ent_travel_air(EN*): living.rs travel_in_air
FN _ent_travel_air
    LITS s0, F_0_02
; _ent_travel_air_at(EN*, s0 getFlyingSpeed)
FN _ent_travel_air_at
    ENTER
    mov x19, x0
    fmov s9, s0                     ; speed in the air
    fmov s8, #1.0                   ; friction
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 1f
    LITS s0, F_0_500001
    bl _ent_friction
    fmov s1, #1.0
    fsub s0, s1, s0
    fsub s0, s1, s0
    movi d2, #0
    fmaxnm s0, s0, s2
    fminnm s8, s0, s1
    ldr s9, [x19, #EN_SPEED]
    LITS s1, F_0_6
    fcmp s8, s1
    b.le 1f
    fmul s1, s8, s8
    fmul s1, s1, s8
    LITS s2, F_0_216
    fdiv s1, s2, s1
    fmul s9, s9, s1
1:  mov x0, x19
    fmov s0, s9
    bl _ent_move_relative
    mov x0, x19
    bl _ent_climbable
    cbz w0, 2f
    str xzr, [x19, #EN_FALL]
    LITSD 3, F_0_15
    fneg d4, d3
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmaxnm d0, d0, d4
    fminnm d0, d0, d3
    fmaxnm d1, d1, d4
    fmaxnm d2, d2, d4
    fminnm d2, d2, d3
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
2:  mov x0, x19
    bl _ent_move
    ldr d9, [x19, #EN_VEL+8]
    mov w1, #1
    bl Lclimbup
    ; levitation or gravity
    ADR x9, _ent_g
    ldr w1, [x9, #G_XLEVIT]
    mov x0, x19
    bl _ent_effect
    tbnz w0, #31, 3f
    add w0, w0, #1
    scvtf d0, w0
    LITD d1, Lp05
    fmul d0, d1, d0
    fsub d0, d0, d9
    LITD d1, Lp2
    fmul d0, d0, d1
    fadd d9, d9, d0
    b 4f
3:  mov x0, x19
    bl _ent_gravity
    fsub d9, d9, d0
4:  fmov s1, #1.0                   ; computeModifiedFriction with the default modifier 1
    LITS s2, F_0_91
    fsub s2, s1, s2
    fsub s2, s1, s2
    LITS s3, F_0_98
    fsub s3, s1, s3
    fsub s3, s1, s3
    ADR x9, _ent_g
    ldr x9, [x9, #G_TBITS]
    ldr w10, [x19, #EN_TYPE]
    ldr w10, [x9, w10, uxtw #2]
    tst w10, #TB_AIR91
    fcsel s3, s2, s3, ne
    fmul s2, s8, s2
    fcvt d2, s2
    fcvt d3, s3
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d2
    fmul d9, d9, d3
    fmul d1, d1, d2
    stp d0, d9, [x19, #EN_VEL]
    str d1, [x19, #EN_VEL+16]
    LEAVE

; Lclimbup(x19 EN*, d9 vertical speed, w1 1 when jumping counts too) -> d9 0.2 when it is pushed against
; something climbable
Lclimbup:
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #E_PF]
    ubfx w9, w9, #2, #1             ; EF2_HCOLLIDE
    ubfx w10, w10, #8, #1           ; PF_JUMP
    and w10, w10, w1
    orr w9, w9, w10
    cbz w9, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _ent_climbable
    ldp x29, x30, [sp], #16
    cbz w0, 1f
    LITD d9, Lp2
1:  ret

; _ent_travel_flying(EN*, s0 speed in water and lava, s1 speed in the air): living.rs travel_flying_speeds
FN _ent_travel_flying
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    str d8, [sp, #24]
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    LITSD 8, F_0_8
    tst w9, #EF2_INWATER
    b.ne 1f
    fmov d8, #0.5
    tst w9, #EF2_INLAVA
    b.ne 1f
    LITSD 8, F_0_91
    fmov s0, s1
1:  bl _ent_move_relative
    mov x0, x19
    bl _ent_move
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d0, d8
    fmul d1, d1, d8
    fmul d2, d2, d8
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    ldr d8, [sp, #24]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ent_travel_fluid(EN*): living.rs travel_in_fluid: water, else lava
FN _ent_travel_fluid
    ENTER 48
    mov x19, x0
    ldr d0, [x19, #EN_VEL+8]
    fcmp d0, #0.0
    cset w20, ls                    ; falling
    ldr d10, [x19, #EN_POS+8]       ; old height
    bl _ent_gravity
    fmov d11, d0
    mov x0, x19
    LITS s0, F_0_02
    bl _ent_move_relative
    mov x0, x19
    bl _ent_move
    ldr w21, [x19, #EN_FLAGS]
    ldr d9, [x19, #EN_VEL+8]
    tst w21, #EF2_INWATER
    b.eq 2f
    mov w1, #0
    bl Lclimbup
    ADR x9, _ent_g
    ldr x9, [x9, #G_TBITS]
    ldr w10, [x19, #EN_TYPE]
    ldr w10, [x9, w10, uxtw #2]
    LITS s0, F_0_8
    tst w10, #(TB_WATER98 | TB_WATER96)
    b.eq 1f
    LITS s0, F_0_98
    tst w10, #TB_WATER98
    b.ne 1f
    LITS s0, 0x3f75c28f             ; 0.96f
1:  LITS s1, F_0_9
    tst w21, #EF2_SPRINT
    fcsel s0, s1, s0, ne
    fcvt d0, s0
    LITSD 1, F_0_8
    bl Lscale
    bl Lfluidfall
    b 5f
2:  mov x0, x19
    bl Lswimdepth
    ldr d1, [x19, #E_LAVAH]
    fcmp d1, d0
    b.gt 3f
    fmov d0, #0.5
    LITSD 1, F_0_8
    bl Lscale
    bl Lfluidfall
    b 4f
3:  fmov d0, #0.5
    fmov d1, d0
    bl Lscale
4:  fcmp d11, #0.0
    b.eq 5f
    fmov d0, #0.25
    fmul d0, d11, d0
    ldr d1, [x19, #EN_VEL+8]
    fsub d1, d1, d0
    str d1, [x19, #EN_VEL+8]

    ; jumpOutOfFluid: against a wall with room 0.6 higher
5:  ldr w9, [x19, #E_PF]
    tst w9, #PF_JUMP
    b.eq 9f
    tst w21, #EF2_HCOLLIDE
    b.eq 9f
    BOXOF x19
    ldp d16, d17, [x19, #EN_VEL]
    ldr d18, [x19, #EN_VEL+16]
    LITSD 19, F_0_6
    fadd d17, d17, d19
    ldr d19, [x19, #EN_POS+8]
    fsub d17, d17, d19
    fadd d17, d17, d10
    fadd d0, d0, d16
    fadd d3, d3, d16
    fadd d1, d1, d17
    fadd d4, d4, d17
    fadd d2, d2, d18
    fadd d5, d5, d18
    STBOX sp
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    bl _ent_free
    cbz w0, 9f
    LITSD 0, F_0_3
    str d0, [x19, #EN_VEL+8]
9:  LEAVE

; EN_VEL x and z times d0, y (from d9) times d1. Leaf.
Lscale:
    ldr d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+16]
    fmul d2, d2, d0
    fmul d9, d9, d1
    fmul d3, d3, d0
    stp d2, d9, [x19, #EN_VEL]
    str d3, [x19, #EN_VEL+16]
    ret
; getFluidFallingAdjustedMovement(d11 gravity, w20 falling) on EN_VEL y. living_fluid.rs. Leaf.
Lfluidfall:
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_SPRINT
    b.ne 2f
    fcmp d11, #0.0
    b.eq 2f
    ldr d0, [x19, #EN_VEL+8]
    MOV64 x9, 0x3fb0000000000000    ; 1 / 16
    fmov d1, x9
    fmul d1, d11, d1
    fsub d1, d0, d1                 ; y - gravity / 16
    cbz w20, 1f
    LITD d2, Lp005
    fsub d2, d0, d2
    fabs d2, d2
    LITD d3, Lp003
    fcmp d2, d3
    b.lt 1f
    fabs d2, d1
    fcmp d2, d3
    b.pl 1f
    fneg d1, d3
1:  str d1, [x19, #EN_VEL+8]
2:  ret
; Lswimdepth(x0 EN*) -> d0: getFluidJumpThreshold: 0.4, or 0 for eyes below that. Leaf.
Lswimdepth:
    ldr s1, [x0, #E_EYE]
    fcvt d1, s1
    LITD d0, Lp4
    movi d2, #0
    fcmp d1, d0
    fcsel d0, d2, d0, mi
    ret

; _ent_free(LVL*, const double box[6]) -> w0 1: no collision box and no liquid in it (Entity.isFree)
FN _ent_free
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x2, #0
    mov w3, #1
    mov x4, #0
    bl _ent_boxes
    mov w27, #0
    cbnz w0, 9f
    mov x0, x20
    mov x1, sp
    bl Lcells
    ldr w24, [sp]
1:  ldr w9, [sp, #12]
    cmp w24, w9
    b.gt 8f
    ldr w25, [sp, #4]
2:  ldr w9, [sp, #16]
    cmp w25, w9
    b.gt 5f
    ldr w26, [sp, #8]
3:  ldr w9, [sp, #20]
    cmp w26, w9
    b.gt 4f
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _lvl_get
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldrb w9, [x9, #ST_FLUID]
    cbnz w9, 9f
    add w26, w26, #1
    b 3b
4:  add w25, w25, #1
    b 2b
5:  add w24, w24, #1
    b 1b
8:  mov w27, #1
9:  mov w0, w27
    LEAVE

; _ent_jump_factor(EN*) -> s0: Entity.getBlockJumpFactor
FN _ent_jump_factor
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _ent_block_at
    bl Lcoef
    fmov s1, #1.0
    fcmp s2, s1
    b.ne 1f
    mov x0, x19
    LITS s0, F_0_500001
    mov x1, #0
    bl _ent_on_pos
    bl Lcoef
1:  fmov s0, s2
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ent_jump(EN*): LivingEntity.jumpFromGround: 0.42 times the block's jump factor plus Jump Boost
FN _ent_jump
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    stp d8, d9, [sp, #32]
    mov x19, x0
    bl _ent_jump_factor
    LITS s1, F_0_42
    fmul s8, s1, s0
    ADR x9, _ent_g
    ldr w1, [x9, #G_XJUMP]
    mov x0, x19
    bl _ent_effect
    tbnz w0, #31, 2f
    add w0, w0, #1
    scvtf s0, w0
    LITS s1, F_0_1
    fmul s0, s1, s0
    fadd s8, s8, s0
2:  LITS s1, F_1EM5
    fcmp s8, s1
    b.le 9f
    fcvt d0, s8
    ldr d1, [x19, #EN_VEL+8]
    fmaxnm d0, d0, d1
    str d0, [x19, #EN_VEL+8]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_SPRINT
    b.eq 9f
    ldr s0, [x19, #EN_YAW]
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d9, s0
    fmov d0, d9
    bl _jm_sin
    fneg s0, s0
    fcvt d0, s0
    LITD d1, Lp2
    fmul d0, d0, d1
    ldr d1, [x19, #EN_VEL]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL]
    fmov d0, d9
    bl _jm_cos
    fcvt d0, s0
    LITD d1, Lp2
    fmul d0, d0, d1
    ldr d1, [x19, #EN_VEL+16]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL+16]
9:  ldp d8, d9, [sp, #32]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lhandlejump(x19 EN*): the jump part of LivingEntity.aiStep. living.rs handle_jumping
Lhandlejump:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x19, #E_PF]
    tst w9, #PF_JUMP
    b.ne 1f
    str wzr, [x19, #E_JDELAY]
    b 9f
1:  mov x0, x19
    bl Lswimdepth                   ; d0 threshold
    ldr w10, [x19, #EN_FLAGS]
    ubfx w11, w10, #1, #1           ; on the ground
    LD2 d1, d2, x19, E_WATERH       ; water, lava
    mov w12, #0                     ; in water with a height
    tst w10, #EF2_INLAVA
    b.ne 2f
    tst w10, #EF2_INWATER
    b.eq 2f
    fcmp d1, #0.0
    cset w12, gt
2:  fcmp d1, d0
    cset w13, ls
    fcmp d2, d0
    cset w14, ls
    cbz w12, 3f
    tst w11, w13
    b.eq 7f
3:  tst w10, #EF2_INLAVA
    b.eq 4f
    tst w11, w14
    b.eq 7f
4:  and w12, w12, w13
    orr w12, w12, w11
    cbz w12, 9f
    ldr w9, [x19, #E_JDELAY]
    cbnz w9, 9f
    mov x0, x19
    bl _ent_jump
    mov w9, #10
    str w9, [x19, #E_JDELAY]
    b 9f
7:  LITSD 0, F_0_04                 ; jumpInLiquid. Mobs whose navigation cannot float add 0.3 instead
    ldr x9, [x19, #EN_AI]
    cbz x9, 8f
    ldr w9, [x9, #AI_NAVF]
    tst w9, #SPF_FLOAT
    b.ne 71f
    LITD d0, Lp3
71: ADR x9, _ent_g
    ldr x9, [x9, #G_TBITS]
    ldr w10, [x19, #EN_TYPE]
    ldr w10, [x9, w10, uxtw #2]
    tst w10, #TB_JUMP01
    b.eq 8f
    LITD d0, Lp01
8:  ldr d1, [x19, #EN_VEL+8]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL+8]
9:  ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------------------------------------
; Blocks that act on what is inside them
; ---------------------------------------------------------------------------------------------

; _ent_bubbles(EN*): bubble columns push it, over the boxes at EN_PREV and EN_POS together.
; motion/ bubble_column_push_over. Nothing for one that passes through blocks.
FN _ent_bubbles
    ENTER 80
    mov x19, x0
    BOXOF x19
    STBOX sp
    ldp d0, d1, [x19, #EN_PREV]
    ldr d2, [x19, #EN_PREV+16]
    BOXAT x19, d0, d1, d2
    ldp d16, d17, [sp]
    ldp d18, d19, [sp, #16]
    ldp d20, d21, [sp, #32]
    fminnm d0, d0, d16
    fminnm d1, d1, d17
    fminnm d2, d2, d18
    fmaxnm d3, d3, d19
    fmaxnm d4, d4, d20
    fmaxnm d5, d5, d21
    STBOX sp
    mov x0, sp
    add x1, sp, #48
    bl Lcells
    ldr w24, [sp, #48]
1:  ldr w9, [sp, #60]
    cmp w24, w9
    b.gt 9f
    ldr w25, [sp, #52]
2:  ldr w9, [sp, #64]
    cmp w25, w9
    b.gt 8f
    ldr w26, [sp, #56]
3:  ldr w9, [sp, #68]
    cmp w26, w9
    b.gt 7f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _ent_block
    tst w1, #CB_BUBBLE
    b.eq 6f
    mov w22, w1
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    add w2, w25, #1
    mov w3, w26
    bl _lvl_get
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldrb w10, [x9, #ST_FLUID]
    ldr w9, [x9, #ST_FLAGS]
    and w9, w9, #SF_COLLIDES
    orr w9, w9, w10                 ; 0 = the column ends here
    ldr d0, [x19, #EN_VEL+8]
    tst w22, #CB_BUBDOWN
    b.eq 5f
    LITD d1, Lp03
    fsub d0, d0, d1
    LITD d1, Lp9
    LITD d2, Lp3
    cmp w9, #0
    fcsel d1, d1, d2, eq
    fneg d1, d1
    fmaxnm d0, d1, d0
    b 51f
5:  LITD d1, Lp1
    LITD d2, Lp06
    cmp w9, #0
    fcsel d1, d1, d2, eq
    fadd d0, d0, d1
    LITD d1, L1p8
    LITD d2, Lp7
    fcsel d1, d1, d2, eq
    fminnm d0, d1, d0
51: str d0, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_FALL]
6:  add w26, w26, #1
    b 3b
7:  add w25, w25, #1
    b 2b
8:  add w24, w24, #1
    b 1b
9:  LEAVE

; _ent_honey(EN*, w1 x, w2 y, w3 z): HoneyBlock.entityInside: slides down the side of the block
FN _ent_honey
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.ne 9f
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    scvtf d3, w2
    MOV64 x9, 0x3fee000000000000    ; 0.9375
    fmov d4, x9
    fadd d3, d3, d4
    LITD d5, Leps
    fsub d3, d3, d5
    fcmp d1, d3
    b.gt 9f
    ldr d6, [x0, #EN_VEL+8]
    LITSD 7, F_0_98
    fdiv d6, d6, d7
    LITD d16, Lp08
    fadd d6, d6, d16                ; the speed before drag and gravity
    fneg d17, d16
    fcmp d6, d17
    b.pl 9f
    fmov d18, #0.5
    scvtf d3, w1
    fadd d3, d3, d18
    fsub d3, d3, d0
    fabs d3, d3
    fadd d3, d3, d5
    scvtf d4, w3
    fadd d4, d4, d18
    fsub d4, d4, d2
    fabs d4, d4
    fadd d4, d4, d5
    ldr s0, [x0, #EN_WIDTH]
    fmov s1, #0.5
    fmul s0, s0, s1
    fcvt d0, s0
    MOV64 x9, 0x3fdc000000000000    ; 0.4375
    fmov d1, x9
    fadd d0, d1, d0
    fcmp d3, d0
    b.gt 1f
    fcmp d4, d0
    b.le 9f
1:  LITD d1, Lp05
    fneg d1, d1
    LITD d2, Lp13
    fneg d2, d2
    fcmp d6, d2
    b.pl 2f
    fdiv d2, d1, d6
    ldr d3, [x0, #EN_VEL]
    ldr d4, [x0, #EN_VEL+16]
    fmul d3, d3, d2
    fmul d4, d4, d2
    str d3, [x0, #EN_VEL]
    str d4, [x0, #EN_VEL+16]
2:  fsub d1, d1, d16
    fmul d1, d1, d7
    str d1, [x0, #EN_VEL+8]
    str xzr, [x0, #EN_FALL]
9:  ret

; _ent_stuck(EN*, d0 x, d1 y, d2 z): Entity.makeStuckInBlock. Leaf.
FN _ent_stuck
    str xzr, [x0, #EN_FALL]
    add x9, x0, #E_STUCK
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ret

; Linside(x19 EN*): Entity.applyEffectsFromBlocks for a mob: stepOn of the block below, then every
; block its box met on the way from EN_PREV to EN_POS. ai.rs effects_from_blocks. The way is one
; straight sweep of the box and cells go in x, y, z order; vanilla goes axis by axis.
.set IN_BOX, 0                      ; the box at EN_PREV, a little smaller
.set IN_ALL, 48
.set IN_CELLS, 96
.set CB_TOUCH, CB_COBWEB | CB_POWDER | CB_HONEY | CB_BERRY | CB_CACTUS | CB_LAVACAULD | CB_CAULD | CB_CAMPFIRE
Linside:
    ENTER 128
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOPHYS
    b.ne 99f
    ADR x21, _ent_g
    ldr w9, [x19, #EN_FLAGS]
    and w10, w9, #(EF2_GROUND | EF2_ALIVE)
    cmp w10, #(EF2_GROUND | EF2_ALIVE)
    b.ne 2f
    tst w9, #EF2_SNEAK
    b.ne 2f
    mov x0, x19
    LITS s0, F_0_2
    mov x1, #0
    bl _ent_on_pos
    mov w22, w1
    tst w22, #CB_MAGMA
    b.eq 1f
    ldr w1, [x21, #G_DHOTFLOOR]
    fmov s0, #1.0
    bl Lhurtself
1:  tst w22, #CB_SLIME
    b.eq 2f
    mov x0, x19
    bl _ent_slime_step
2:  ldp d0, d1, [x19, #EN_PREV]
    ldr d2, [x19, #EN_PREV+16]
    BOXAT x19, d0, d1, d2
    LITD d6, L1em5
    DEFLATE
    STBOX sp, IN_BOX
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    ldp d16, d17, [x19, #EN_PREV]
    ldr d18, [x19, #EN_PREV+16]
    fsub d8, d8, d16                ; the way
    fsub d9, d9, d17
    fsub d10, d10, d18
    EXPAND d0, d3, d8, d16
    EXPAND d1, d4, d9, d16
    EXPAND d2, d5, d10, d16
    STBOX sp, IN_ALL
    add x0, sp, #IN_ALL
    add x1, sp, #IN_CELLS
    bl Lcells
    ldr w24, [sp, #IN_CELLS]
3:  ldr w9, [sp, #IN_CELLS+12]
    cmp w24, w9
    b.gt 99f
    ldr w25, [sp, #IN_CELLS+4]
4:  ldr w9, [sp, #IN_CELLS+16]
    cmp w25, w9
    b.gt 7f
    ldr w26, [sp, #IN_CELLS+8]
5:  ldr w9, [sp, #IN_CELLS+20]
    cmp w26, w9
    b.gt 6f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _ent_block
    mov w23, w0
    mov w22, w1
    MOV32 w9, CB_TOUCH
    tst w22, w9
    b.eq 55f
    ; does the moving box meet the cell? Its corner against the cell grown by the box
    movi d0, #0
    fmov d1, #1.0
    ldp d22, d23, [sp, #IN_BOX]
    ldp d24, d25, [sp, #IN_BOX+16]
    ldp d26, d27, [sp, #IN_BOX+32]
    fmov d3, d22
    fmov d4, d8
    scvtf d5, w24
    fsub d2, d25, d3
    fsub d2, d5, d2
    bl Lslabto
    fmov d3, d23
    fmov d4, d9
    scvtf d5, w25
    fsub d2, d26, d3
    fsub d2, d5, d2
    bl Lslabto
    fmov d3, d24
    fmov d4, d10
    scvtf d5, w26
    fsub d2, d27, d3
    fsub d2, d5, d2
    bl Lslabto
    fcmp d0, d1
    b.hi 55f
    bl Lblockin
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 99f                 ; dead: the rest does nothing
55: add w26, w26, #1
    b 5b
6:  add w25, w25, #1
    b 4b
7:  add w24, w24, #1
    b 3b
99: LEAVE

; Lblockin(x19 EN*, x21 _ent_g, w22 CB bits, w23 state, w24-w26 cell): entityInside of one block
Lblockin:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    TBITS w28, x19
    tst w22, #CB_POWDER
    b.eq 2f
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_SNOW
    str w9, [x19, #E_PF]
    ldr w9, [x19, #EN_FIRE]         ; a burning mob melts it
    str wzr, [x19, #EN_FIRE]
    ldr w10, [x21, #G_GRIEF]
    cmp w9, #0
    ccmp w10, #0, #4, gt
    b.eq 1f
    mov w4, #0
    bl Lsetcell
1:  mov x0, x19
    bl _ent_block_at
    tst w1, #CB_POWDER
    b.eq 2f
    mov x0, x19
    LITSD 0, F_0_9
    fmov d1, #1.5
    fmov d2, d0
    bl _ent_stuck
2:  tst w22, #CB_CACTUS
    b.eq 3f
    ldr w1, [x21, #G_DCACTUS]
    fmov s0, #1.0
    bl Lhurtself
3:  tst w22, #CB_CAMPFIRE
    b.eq 4f
    fmov s0, #1.0
    fmov s1, #2.0
    tst w22, #CB_SOULCAMP
    fcsel s0, s1, s0, ne
    ldr w1, [x21, #G_DCAMPFIRE]
    bl Lhurtself
4:  tst w22, #CB_LAVACAULD
    b.eq 5f
    bl Llavaburn
5:  tst w22, #CB_CAULD
    b.eq 6f
    ldr w9, [x19, #EN_FIRE]
    str wzr, [x19, #EN_FIRE]
    cmp w9, #0
    b.le 6f
    bl Llowercauldron
6:  tst w22, #CB_COBWEB
    b.eq 7f
    tst w28, #TB_NOWEB
    b.ne 7f
    mov x0, x19
    fmov d0, #0.25
    LITSD 1, F_0_05
    fmov d2, d0
    bl _ent_stuck
7:  tst w22, #CB_BERRY
    b.eq 8f
    tst w28, #TB_NOBERRY
    b.ne 8f
    mov x0, x19
    LITSD 0, F_0_8
    fmov d1, #0.75
    fmov d2, d0
    bl _ent_stuck
    tst w22, #CB_BERRYGROWN
    b.eq 8f
    LITSD 2, 0x3b449ba6             ; 0.003 as a float
    ldp d0, d3, [x19, #EN_PREV]
    ldr d1, [x19, #EN_PREV+16]
    ldr d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fabs d0, d0
    fabs d1, d1
    fmaxnm d0, d0, d1
    fcmp d0, d2
    b.lt 8f
    ldr w1, [x21, #G_DBERRY]
    fmov s0, #1.0
    bl Lhurtself
8:  tst w22, #CB_HONEY
    b.eq 9f
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _ent_honey
9:  ldp x29, x30, [sp], #16
    ret

; Lsetcell(x19, w24-w26 cell, w4 state)
Lsetcell:
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w5, #UPD_ALL
    b _lvl_set
; Llowercauldron(x19, w23 state, w24-w26 cell): LayeredCauldronBlock.lowerFillLevel
Llowercauldron:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w0, w23
    CSTR x1, "level"
    bl Lpropletter
    ldr w4, [x21, #G_CAULDRON]
    cmp w0, #'2'
    b.lo 1f
    sub w0, w0, #1
    str x0, [sp, #16]               ; one digit and its NUL
    mov w0, w23
    CSTR x1, "level"
    add x2, sp, #16
    bl _st_with
    mov w4, w0
1:  tbnz w4, #31, 2f
    bl Lsetcell
2:  ldp x29, x30, [sp], #32
    ret

; Lhurtself(x19 EN*, w1 damage type, s0 amount): damage without an attacker
Lhurtself:
    mov x0, x19
    mov x2, #0
    b _ent_hurt
; Llavaburn(x19 EN*): Entity.lavaIgnite and lavaHurt
Llavaburn:
    str wzr, [x19, #E_FROZEN]
    ldr w9, [x19, #EN_TYPE]
    ADR x10, _ent_g
    ldr x11, [x10, #G_TYPES]
    add x11, x11, x9, lsl #6
    ldrb w11, [x11, #ET_FLAGS]
    tbnz w11, #0, 1f
    ldr w9, [x19, #EN_FIRE]
    mov w11, #300
    cmp w9, w11
    csel w9, w11, w9, lt
    str w9, [x19, #EN_FIRE]
    ldr w1, [x10, #G_DLAVA]
    fmov s0, #4.0
    b Lhurtself
1:  ret

; Lslabto: Lslab for the range [d2, d5 + 1]
Lslabto:
    fmov d6, #1.0
    fadd d5, d5, d6
    b Lslabrange

; _ent_bounce(w0 state) -> s0 its bounceRestitution, s1 its fallDistanceReduction (movement_properties.rs): slime, beds and shelf
; mushrooms, 0 for all others. With a pack that has no such numbers only slime bounces. Leaf, x9-x13; keeps w0 and w1.
FN _ent_bounce
    movi d0, #0
    movi d1, #0
    ADR x9, _ent_g
    ldr x10, [x9, #G_STATES]
    mov w11, #ST_SIZE
    umaddl x10, w0, w11, x10
    ldrh w10, [x10, #ST_BLOCK]
    ADR x11, Lbounce
    ldp x12, x13, [x11]
    cbz x12, 3f
1:  subs x13, x13, #12
    b.lo 9f
    ldr w11, [x12], #12
    cmp w11, w10
    b.ne 1b
    ldp s0, s1, [x12, #-8]
9:  ret
3:  ldr x9, [x9, #G_CLASS]
    ldr w9, [x9, w0, uxtw #2]
    tst w9, #CB_SLIME
    b.eq 9b
    fmov s0, #1.0
    ret

; _ent_slime_step(EN*): SlimeBlock.stepOn: a slow vertical speed drags the horizontal one. Leaf.
FN _ent_slime_step
    ldr d1, [x0, #EN_VEL+8]
    fabs d1, d1
    LITD d2, Lp1
    fcmp d1, d2
    b.pl 1f
    LITD d2, Lp2
    fmul d1, d1, d2
    LITD d2, Lp4
    fadd d1, d2, d1
    ldr d2, [x0, #EN_VEL]
    ldr d3, [x0, #EN_VEL+16]
    fmul d2, d2, d1
    fmul d3, d3, d1
    str d2, [x0, #EN_VEL]
    str d3, [x0, #EN_VEL+16]
1:  ret

; Lfreeze(x19 EN*): powder snow freezes after 140 ticks. ai.rs freeze_tick. Leather is not looked at.
Lfreeze:
    ldr w9, [x19, #E_PF]
    ldr w10, [x19, #E_FROZEN]
    ubfx w9, w9, #14, #1            ; PF_SNOW
    orr w11, w9, w10
    cbz w11, 3f
    TBITS w12, x19
    tst w12, #TB_NOFREEZE
    cset w12, eq
    tst w9, w12
    b.eq 1f
    add w10, w10, #1
    mov w11, #140
    cmp w10, w11
    csel w10, w11, w10, gt
    b 2f
1:  subs w10, w10, #2
    csel w10, wzr, w10, lt
2:  str w10, [x19, #E_FROZEN]
    cmp w10, #140
    ccmp w12, #0, #4, ge
    b.eq 3f
    ldr w9, [x19, #EN_AGE]
    mov w11, #40
    sdiv w12, w9, w11
    msub w12, w12, w11, w9
    cbnz w12, 3f
    ADR x9, _ent_g
    ldr w1, [x9, #G_DFREEZE]
    fmov s0, #1.0
    b Lhurtself
3:  ret

; ---------------------------------------------------------------------------------------------
; Damage, knockback, death
; ---------------------------------------------------------------------------------------------

; _ent_hurt(EN*, w1 damage type id, s0 amount, x2 attacker: EN*, 1 the player, 0 nobody) -> w0 1 if it
; took damage. The type's own hurt function when it registered one, else the living rules. An entity
; without health and without a hurt function cannot be hurt.
FN _ent_hurt
    ldr w9, [x0, #EN_FLAGS]
    MOV32 w16, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w16     ; a server decides about remote ones
    b.ne 1f
    ADR x9, _ent_g
    ldr x9, [x9, #G_TYPEFN]
    ldr w10, [x0, #EN_TYPE]
    mov w11, #24
    umaddl x9, w10, w11, x9
    ldr x9, [x9, #8]
    cbz x9, _ent_living_hurt
    br x9
1:  mov w0, #0
    ret

; _ent_armor(EN*) -> s0 armor, s1 toughness: the type's own and what it wears
FN _ent_armor
    ADR x9, _ent_g
    ldr x9, [x9, #G_ITEMS]
    LD2 s0, s1, x0, E_ARMOR, 4
    add x10, x0, #EN_EQUIP + 2*SK_SIZE
    mov w11, #4
1:  ldp w12, w13, [x10], #SK_SIZE
    cmp w13, #0
    b.le 2f
    add x12, x9, x12, lsl #6
    ldp s2, s3, [x12, #IT_ARMOR]
    fadd s0, s0, s2
    fadd s1, s1, s3
2:  subs w11, w11, #1
    b.ne 1b
    fmov s2, #30.0                  ; the attributes' limits
    fmov s3, #20.0
    fminnm s0, s0, s2
    fminnm s1, s1, s3
    ret

; _ent_living_hurt(EN*, w1 damage type id, s0 amount, x2 attacker) -> w0: LivingEntity.hurtServer.
; mobs.rs hurt_server, combat_rules.rs. Not here: enchantment protection, blocking, totems, armor wear.
FN _ent_living_hurt
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    fmov s8, s0
    ADR x22, _ent_g
    mov w23, #0
    cmp w20, #256
    b.hs 1f
    ldr x9, [x22, #G_DMG]
    ldr w23, [x9, w20, uxtw #2]     ; DB_*
1:  ldr w24, [x19, #EN_FLAGS]
    MOV32 w16, (EF2_REMOVED | EF2_REMOTE)
    tst w24, w16
    b.ne 90f
    TBITS w25, x19
    ; Entity.isInvulnerableTo
    tst w23, #DB_NOINVUL
    b.ne 2f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_INVULN
    b.ne 90f
2:  ldr w9, [x19, #EN_TYPE]
    ldr x10, [x22, #G_TYPES]
    add x10, x10, x9, lsl #6
    ldrb w10, [x10, #ET_FLAGS]
    and w10, w10, w23               ; both are bit 0: fire immune, fire damage
    tbnz w10, #0, 90f
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.ls 90f
    tst w23, #DB_FIRE
    b.eq 3f
    mov x0, x19
    ldr w1, [x22, #G_XFIRERES]
    bl _ent_effect
    tbz w0, #31, 90f
3:  movi d0, #0
    fmaxnm s8, s8, s0               ; NaN becomes 0
    tst w23, #DB_HELMET
    b.eq 4f
    ldr w9, [x19, #EN_EQUIP + 5*SK_SIZE + SK_COUNT]
    cmp w9, #0
    b.le 4f
    fmov s0, #0.75
    fmul s8, s8, s0
4:  tst w23, #DB_FREEZE
    b.eq 5f
    tst w25, #TB_FREEZEX
    b.eq 5f
    fmov s0, #5.0
    fmul s8, s8, s0
5:  MOV32 w9, 0x7f7fffff            ; f32::MAX
    fmov s0, w9
    fminnm s8, s8, s0

    ; within the hurt cooldown only what a hit adds to the last one counts
    fmov s9, s8                     ; incoming
    fmov s10, s8
    mov w26, #1                     ; fresh
    ldr w9, [x19, #EN_INVUL]
    cmp w9, #10
    b.le 6f
    tst w23, #DB_NOCOOL
    b.ne 6f
    ldr s0, [x19, #EN_LASTHURT]
    fcmp s9, s0
    b.le 90f
    fsub s10, s9, s0
    mov w26, #0

    ; armor
6:  tst w23, #DB_NOARMOR
    b.ne 7f
    mov x0, x19
    bl _ent_armor
    fcmp s0, #0.0
    b.le 7f
    fmov s2, #0.25
    fmul s1, s1, s2
    fmov s2, #2.0
    fadd s1, s2, s1                 ; 2 + toughness / 4
    fdiv s1, s10, s1
    fsub s1, s0, s1
    LITS s2, F_0_2
    fmul s2, s0, s2
    fmaxnm s1, s1, s2
    fmov s2, #20.0
    fminnm s1, s1, s2
    fmov s2, #25.0
    fdiv s1, s1, s2
    fmov s2, #1.0
    fsub s1, s2, s1
    fmul s10, s10, s1
    ; Resistance
7:  tst w23, #(DB_NOEFFECTS | DB_NORESIST)
    b.ne 8f
    mov x0, x19
    ldr w1, [x22, #G_XRESIST]
    bl _ent_effect
    tbnz w0, #31, 8f
    add w0, w0, #1
    mov w9, #5
    mul w0, w0, w9
    mov w9, #25
    sub w0, w9, w0
    scvtf s0, w0
    fmul s0, s10, s0
    fmov s1, #25.0
    fdiv s0, s0, s1
    movi d1, #0
    fmaxnm s10, s0, s1
    ; absorption hearts first
8:  ldr s0, [x19, #EN_ABSORB]
    fsub s1, s10, s0
    movi d2, #0
    fmaxnm s1, s1, s2               ; what reaches the health
    fsub s2, s10, s1
    fsub s0, s0, s2
    str s0, [x19, #EN_ABSORB]
    ldr s0, [x19, #EN_HEALTH]
    fsub s0, s0, s1
    str s0, [x19, #EN_HEALTH]
    str s9, [x19, #EN_LASTHURT]
    str w20, [x19, #E_LASTDMG]
    ADR x9, _ent_hit_fn             ; after the health, before the death
    ldr x9, [x9]
    cbz x9, 81f
    mov x0, x19
    mov w1, w20
    fmov s0, s1
    mov x2, x21
    blr x9
81: cbz w26, 9f
    mov w9, #10
    mov w10, #20
    stp w9, w10, [x19, #EN_HURTTIME]
9:  ldr x9, [x19, #EN_AI]
    cbz x9, 10f
    mov x0, x19
    mov w1, w20
    mov x2, x21
    bl _ai_on_hurt

    ; dealDefaultKnockback, away from the attacker
10: cbz w26, 12f
    tst w23, #DB_NOKB
    b.ne 12f
    movi d1, #0
    movi d2, #0
    cbz x21, 11f
    add x9, x21, #EN_POS
    cmp x21, #1
    b.ne 101f
    ldr x9, [x22, #G_PLAYER]        ; PL_POS is its first field
    cbz x9, 11f
101: ldr d1, [x9]
    ldr d2, [x9, #16]
    ldr d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    fsub d1, d1, d3
    fsub d2, d2, d4
11: LITSD 0, F_0_4
    mov x0, x19
    bl _ent_knockback

12: ADR x9, _ent_struck_fn          ; LivingEntity.actuallyHurt of a species, before the sound
    ldr x9, [x9]
    cbz x9, 121f
    mov x0, x19
    mov w1, w20
    mov x2, x21
    blr x9
121: ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    cset w27, ls                    ; dead
    cbz w27, 13f
    str wzr, [x19, #EN_HEALTH]
    ldr w9, [x19, #EN_FLAGS]
    bic w9, w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
13: cbz w26, 14f
    ldr x9, [x22, #G_TSND]
    ldr w10, [x19, #EN_TYPE]
    add x9, x9, x10, lsl #3
    ldr w1, [x9, w27, uxtw #2]
    tbnz w1, #31, 14f
    mov w28, w1
    mov x0, x19
    bl _ent_voice_pitch
    str s0, [sp, #-16]!
    mov x0, x19
    bl _se_mob_volume               ; soundev.s
    fmov s3, s0
    ldr s4, [sp], #16
    mov w1, w28
    bl Lsoundat
14: cbz w27, 16f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_DEAD
    b.ne 16f
    orr w9, w9, #PF_DEAD
    str w9, [x19, #E_PF]
    ldr x9, [x22, #G_DEATHHOOK]     ; loot and experience first: they ask the AI who hurt it last
    cbz x9, 15f
    mov x0, x19
    mov w1, w20
    mov x2, x21
    blr x9
15: ldr x9, [x22, #G_TYPEFN]
    ldr w10, [x19, #EN_TYPE]
    mov w11, #24
    umaddl x9, w10, w11, x9
    ldr x9, [x9, #16]
    cbz x9, 16f
    mov x0, x19
    mov w1, w20
    mov x2, x21
    blr x9
16: mov x0, x19
    mov w1, w20
    mov x2, x21
    fmov s0, s9
    bl _adv_hurt                    ; counts only what the player or something of theirs did
    mov w0, #1
    LEAVE
90: mov w0, #0
    LEAVE

; _ent_voice_pitch(EN*) -> s0: LivingEntity.getVoicePitch: 1 (1.5 for a baby) and a random part. mobs.rs
FN _ent_voice_pitch
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    str d8, [sp, #24]
    mov x19, x0
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s8, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fsub s0, s8, s0
    LITS s1, F_0_2
    fmul s0, s0, s1
    fmov s1, #1.0
    fmov s2, #1.5
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    fcsel s1, s2, s1, ne
    fadd s0, s0, s1
    ldr d8, [sp, #24]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ent_knockback(EN*, d0 power, d1 x, d2 z): LivingEntity.knockback: (x, z) points to where the push
; comes from. knockback.rs. Resistance is the type's plus what it wears.
FN _ent_knockback
    ENTER
    mov x19, x0
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ldr s0, [x19, #E_KBRES]
    ADR x9, _ent_g
    ldr x9, [x9, #G_ITEMS]
    add x10, x19, #EN_EQUIP + 2*SK_SIZE
    mov w11, #4
1:  ldp w12, w13, [x10], #SK_SIZE
    cmp w13, #0
    b.le 2f
    add x12, x9, x12, lsl #6
    ldr s2, [x12, #IT_KBRES]
    fadd s0, s0, s2
2:  subs w11, w11, #1
    b.ne 1b
    fcvt d0, s0
    fmov d1, #1.0
    fminnm d0, d0, d1
    fsub d0, d1, d0
    fmul d8, d8, d0
    fcmp d8, #0.0
    b.le 9f
3:  fmul d0, d9, d9
    fmul d1, d10, d10
    fadd d0, d0, d1
    LITSD 1, F_1EM5
    fcmp d0, d1
    b.pl 4f
    bl Lrandomdir
    fmov d9, d0
    bl Lrandomdir
    fmov d10, d0
    b 3b
4:  fsqrt d0, d0
    fdiv d9, d9, d0
    fmul d9, d9, d8
    fdiv d10, d10, d0
    fmul d10, d10, d8
    fmov d3, #0.5
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d0, d3
    fsub d0, d0, d9
    fmul d2, d2, d3
    fsub d2, d2, d10
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 5f
    fmul d1, d1, d3
    fadd d1, d1, d8
    LITD d3, Lp4
    fminnm d1, d1, d3
5:  stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
9:  LEAVE
; (nextDouble - nextDouble) * 0.01 of x19's random
Lrandomdir:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d11, [sp, #16]
    add x0, x19, #EN_RNG
    bl _lr_double
    fmov d11, d0
    add x0, x19, #EN_RNG
    bl _lr_double
    fsub d0, d11, d0
    LITD d1, Lp01
    fmul d0, d0, d1
    ldr d11, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ent_push(EN*): LivingEntity.pushEntities: cramming, then it and everything pushable in its box move
; apart. ai.rs push_entities. The player is pushed through PL_VEL.
.set PUSH_MAX, 64
FN _ent_push
    ENTER (48 + PUSH_MAX*8)
    mov x19, x0
    bl _ent_climbable
    ldr w9, [x19, #E_PF]
    bfi w9, w0, #16, #1             ; PF_ONCLIMB
    str w9, [x19, #E_PF]
    mov w28, w0
    TBITS w9, x19
    tst w9, #TB_BAT
    b.ne 99f
    tst w9, #TB_NOPUSH
    csinc w28, w28, wzr, eq         ; it is not moved itself
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    csinc w28, w28, wzr, ne
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    cmp w0, #0
    csinc w28, w28, wzr, eq         ; nobody moves one that carries somebody
    mov w26, w1                     ; the player sits on it
    BOXOF x19
    STBOX sp
    ; everybody it touches
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #PUSH_MAX
    bl _ent_in_box
    add x20, sp, #48
    mov w21, #0                     ; kept
    mov w22, #0
1:  cmp w22, w0
    b.hs 2f
    ldr x9, [x20, w22, uxtw #3]
    add w22, w22, #1
    cmp x9, x19
    b.eq 1b
    ldr w10, [x9, #EN_FLAGS]
    tst w10, #EF2_ALIVE
    b.eq 1b
    ldr s0, [x9, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 1b
    ldr w10, [x9, #E_PF]
    tst w10, #PF_ONCLIMB
    b.ne 1b
    TBITS w10, x9
    tst w10, #TB_NOPUSH
    b.ne 1b
    str x9, [x20, w21, uxtw #3]
    add w21, w21, #1
    b 1b
    ; and the player
2:  ADR x23, _ent_g
    mov x24, #0
    ldp x9, x10, [x23, #G_PLAYER]
    cbz x9, 3f
    cbnz w26, 3f
    ldr x11, [x23, #G_PLEVEL]
    ldr x12, [x19, #EN_LEVEL]
    cmp x11, x12
    b.ne 3f
    ldr w11, [x23, #G_PFLAGS]
    tst w11, #(EPF_SPECTATOR | EPF_CLIMBING)
    b.ne 3f
    cbz x10, 21f
    ldr s0, [x10, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 3f
21: bl Lplayerbox
    ldp d16, d17, [sp]
    ldp d18, d19, [sp, #16]
    ldp d20, d21, [sp, #32]
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 3f
    fcmp d3, d16
    fccmp d4, d17, #4, gt
    fccmp d5, d18, #4, gt
    b.le 3f
    ldr x24, [x23, #G_PLAYER]
3:  cmp x24, #0
    cinc w22, w21, ne               ; the crowd
    ldr w9, [x23, #G_CRAMMING]
    cmp w9, #0
    b.le 4f
    cmp w22, w9
    b.lt 4f
    add x0, x19, #EN_RNG
    mov w1, #4
    bl _lr_bound
    cbnz w0, 4f
    mov x0, x20
    mov w1, w21
    mov x2, x24
    mov w3, w22
    bl _veh_crowd                   ; those that ride something do not count for the blow
    ldr w9, [x23, #G_CRAMMING]
    cmp w0, w9
    b.lt 4f
    ldr w1, [x23, #G_DCRAM]
    fmov s0, #6.0
    bl Lhurtself
4:  cbz x24, 5f                     ; the player first
    ldr d0, [x24, #PL_POS]
    ldr d1, [x24, #PL_POS+16]
    add x25, x24, #PL_VEL
    bl Lapart
5:  mov w22, #0
    cbz w21, 99f
    mov x0, x19
    bl _veh_root
    mov w27, w0
6:  cmp w22, w21
    b.hs 99f
    ldr x24, [x20, w22, uxtw #3]
    add w22, w22, #1
    mov x0, x24
    bl _veh_root
    cmp w0, w27
    b.eq 6b                         ; they ride together, or one the other
    ldr w0, [x24, #EN_FLAGS]
    tst w0, #EF2_ASLEEP             ; a sleeper is not pushed, and does not push back
    b.ne 6b
    ldr w0, [x24, #EN_ID]
    bl _veh_count
    mov x9, x24
    cbz w0, 7f
    ldr d0, [x9, #EN_POS]
    ldr d1, [x9, #EN_POS+16]
    mov x25, sp                     ; it stays where it is
    bl Lapart
    b 6b
7:  ldr d0, [x9, #EN_POS]
    ldr d1, [x9, #EN_POS+16]
    add x25, x9, #EN_VEL
    bl Lapart
    b 6b
99: LEAVE
; Lapart(x19 EN*, d0 x, d1 z of the other, x25 its velocity, w28 1 = x19 is not moved): Entity.push. Leaf.
Lapart:
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d2, d2, d0
    fsub d3, d3, d1
    fabs d0, d2
    fabs d1, d3
    fmaxnm d0, d0, d1
    LITSD 1, 0x3c23d70a             ; 0.01 as a float
    fcmp d0, d1
    b.lt 9f
    fsqrt d0, d0
    fdiv d2, d2, d0
    fdiv d3, d3, d0
    fmov d1, #1.0
    fdiv d4, d1, d0
    fminnm d4, d4, d1
    fmul d2, d2, d4
    fmul d3, d3, d4
    LITSD 4, F_0_05
    fmul d2, d2, d4
    fmul d3, d3, d4
    ldr d0, [x25]
    ldr d1, [x25, #16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    str d0, [x25]
    str d1, [x25, #16]
    cbnz w28, 9f
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fadd d0, d0, d2
    fadd d1, d1, d3
    str d0, [x19, #EN_VEL]
    str d1, [x19, #EN_VEL+16]
9:  ret

; Lplayerbox() -> d0-d5: the local player's box. PL has the eye height, which tells a sneaking one
; (1.5 high) from a standing one (1.8). Leaf. The player must exist.
Lplayerbox:
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldp d16, d17, [x9, #PL_POS]
    ldr d18, [x9, #PL_POS+16]
    LITSD 6, F_0_6
    fmov d7, #0.5
    fmul d6, d6, d7
    MOV32 w17, 0x3fe66666           ; 1.8
    fmov s7, w17
    fmov s5, #1.5
    ldr s4, [x9, #PL_EYE]
    fcmp s4, s5
    fcsel s7, s5, s7, mi
    fcvt d7, s7
    ldr w17, [x9, #PL_FLAGS]
    tst w17, #PF_LOW                ; lying: as high as wide
    fadd d5, d6, d6
    fcsel d7, d5, d7, ne
    fsub d0, d16, d6
    fmov d1, d17
    fsub d2, d18, d6
    fadd d3, d16, d6
    fadd d4, d17, d7
    fadd d5, d18, d6
    ret

; ---------------------------------------------------------------------------------------------
; One tick of a living entity
; ---------------------------------------------------------------------------------------------

; _ent_prev(EN*): position and turn of the last tick, and one more tick of age. A type's own tick
; function that does not call _ent_living_tick calls this first. Leaf.
FN _ent_prev
    ldp x9, x10, [x0, #EN_POS]
    ldr x11, [x0, #EN_POS+16]
    stp x9, x10, [x0, #EN_PREV]
    str x11, [x0, #EN_PREV+16]
    ldp x9, x10, [x0, #EN_YAW]
    stp x9, x10, [x0, #EN_PYAW]
    ldr w9, [x0, #EN_AGE]
    add w9, w9, #1
    str w9, [x0, #EN_AGE]
    ret

; _ent_in_wall(EN*) -> w0 1: Entity.isInWall: a suffocating block at its eyes. suffocation.rs; a full
; cube of a solid material suffocates.
FN _ent_in_wall
    ENTER 80
    mov x19, x0
    ldr w9, [x19, #E_PF]
    mov w27, #0
    tst w9, #PF_NOPHYS
    b.ne 9f
    bl _ent_eye_y
    fmov d1, d0
    ldr s2, [x19, #EN_WIDTH]
    LITS s3, F_0_8
    fmul s2, s2, s3
    fcvt d2, s2
    fmov d3, #0.5
    fmul d6, d2, d3
    LITD d7, Lfoot
    fmul d7, d7, d3
    ldr d16, [x19, #EN_POS]
    ldr d17, [x19, #EN_POS+16]
    fsub d0, d16, d6
    fsub d2, d17, d6
    fadd d3, d16, d6
    fadd d5, d17, d6
    fadd d4, d1, d7
    fsub d1, d1, d7
    STBOX sp
    mov x0, sp
    add x1, sp, #48
    bl Lcells
    ldr w24, [sp, #48]
1:  ldr w9, [sp, #60]
    cmp w24, w9
    b.gt 9f
    ldr w25, [sp, #52]
2:  ldr w9, [sp, #64]
    cmp w25, w9
    b.gt 5f
    ldr w26, [sp, #56]
3:  ldr w9, [sp, #68]
    cmp w26, w9
    b.gt 4f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _lvl_get
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldr w9, [x9, #ST_FLAGS]
    mov w10, #(SF_FULLCOLL | SF_LEGACYSOLID)
    and w9, w9, w10
    cmp w9, w10
    b.eq 8f
    add w26, w26, #1
    b 3b
4:  add w25, w25, #1
    b 2b
5:  add w24, w24, #1
    b 1b
8:  mov w27, #1
9:  mov w0, w27
    LEAVE

; Lair(x19 EN*): the air part of LivingEntity.baseTick. ai.rs decide_mob_air, breathing.rs
Lair:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    ADR x21, _ent_g
    TBITS w20, x19
    ldr w10, [x19, #EN_FLAGS]
    tst w20, #TB_AQUATIC
    b.eq 1f
    mov w9, #300                    ; WaterAnimal.handleAirSupply: full in water, one less outside
    tst w10, #EF2_INWATER
    b.ne 8f
    b 4f
1:  ldr w9, [x19, #E_PF]
    tst w9, #PF_EYEW
    b.eq 6f
    tst w20, #TB_BREATHES
    b.ne 6f
    mov x0, x19
    ldr w1, [x21, #G_XWATERBR]
    bl _ent_effect
    tbz w0, #31, 6f
    mov x0, x19                     ; air in a bubble column
    bl _ent_eye_y
    fmov d1, d0
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x0, [x19, #EN_LEVEL]
    bl _ent_block
    tst w1, #CB_BUBBLE
    b.ne 6f
    tst w20, #TB_KEEPAIR
    b.ne 9f
4:  ldr w9, [x19, #EN_AIR]
    sub w9, w9, #1
    str w9, [x19, #EN_AIR]
    cmn w9, #20
    b.gt 9f
    str wzr, [x19, #EN_AIR]
    ldr w1, [x21, #G_DDROWN]
    fmov s0, #2.0
    bl Lhurtself
    b 9f
6:  ldr w9, [x19, #EN_AIR]          ; four back a tick
    ldr w10, [x19, #E_AIRMAX]
    mov w11, #300
    cmp w10, #0
    csel w10, w11, w10, eq
    cmp w9, w10
    b.ge 9f
    add w9, w9, #4
    cmp w9, w10
    csel w9, w10, w9, gt
8:  str w9, [x19, #EN_AIR]
9:  ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Leffects(x19 EN*): LivingEntity.tickEffects: poison, wither, regeneration, and the time left.
; ai.rs tick_effects_in_world. What other effects do is read where it matters.
Leffects:
    ldr w9, [x19, #E_NEFF]
    cbnz w9, 1f
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    stp x22, x23, [sp, #32]
    ADR x21, _ent_g
    mov w20, #0
2:  ldr w9, [x19, #E_NEFF]
    cmp w20, w9
    b.hs 6f
    add x22, x19, #E_EFF
    add x22, x22, w20, uxtw #4
    ldp w23, w10, [x22]             ; id, amplifier
    ldr w12, [x21, #G_XINVIS]       ; LivingEntity.updateInvisibilityStatus
    cmp w23, w12
    b.ne 21f
    ldr w12, [x19, #EN_FLAGS]
    orr w12, w12, #EF2_INVISIBLE
    str w12, [x19, #EN_FLAGS]
21:
    ldr w11, [x22, #EI_DUR]
    cbz w11, 5f
    ldr w12, [x19, #EN_AGE]
    cmn w11, #1
    csel w11, w12, w11, eq          ; an endless one counts by age
    mov w13, #25
    LD2 w14, w15, x21, G_XPOISON, 4
    cmp w23, w14
    b.eq 3f
    mov w13, #40
    cmp w23, w15
    b.eq 3f
    ldr w14, [x21, #G_XREGEN]
    mov w13, #50
    cmp w23, w14
    b.ne 5f
3:  asr w13, w13, w10
    cmp w13, #1
    csinc w13, w13, wzr, gt
    sdiv w14, w11, w13
    msub w14, w14, w13, w11
    cbnz w14, 5f
    ldr w14, [x21, #G_XPOISON]
    cmp w23, w14
    b.ne 4f
    ldr s0, [x19, #EN_HEALTH]
    fmov s1, #1.0
    fcmp s0, s1
    b.le 5f
    ldr w1, [x21, #G_DMAGIC]
    b 41f
4:  ldr w14, [x21, #G_XREGEN]
    fmov s0, #1.0
    mov x0, x19
    cmp w23, w14
    b.ne 42f
    bl _ent_heal
    b 5f
42: ldr w1, [x21, #G_DWITHER]
41: fmov s0, #1.0
    bl Lhurtself
5:  ldr w11, [x22, #EI_DUR]
    cmp w11, #0
    b.lt 51f
    subs w11, w11, #1
    csel w11, wzr, w11, lt
    str w11, [x22, #EI_DUR]
    cbnz w11, 51f
    ldr w1, [x22]
    mov x0, x19
    bl _ent_remove_effect
    b 2b
51: add w20, w20, #1
    b 2b
6:  ldp x22, x23, [sp, #32]
    ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lbase(x19 EN*, x22 _ent_g) -> w28 1 if it burned: LivingEntity.baseTick. ai.rs base_tick_until_breathing
; and finish_base_tick
Lbase:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    TBITS w9, x19                   ; the sprint particles' two draws
    tst w9, #TB_STOMP
    b.eq 3f
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    LITD d1, Lstomp
    fcmp d0, d1
    b.le 1f
    add x0, x19, #EN_RNG
    mov w1, #5
    bl _lr_bound
    cbnz w0, 1f
    b 4f
3:  ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_SPRINT | EF2_INWATER | EF2_INLAVA | EF2_ALIVE)
    and w9, w9, w10
    mov w10, #(EF2_SPRINT | EF2_ALIVE)
    cmp w9, w10
    b.ne 1f
4:  mov x0, x19
    LITS s0, F_0_2
    mov x1, #0
    bl _ent_on_pos
    cbz w0, 1f
    add x0, x19, #EN_RNG
    bl _lr_double
    add x0, x19, #EN_RNG
    bl _lr_double
1:  ldr w9, [x19, #E_PF]
    bic w9, w9, #PF_SNOW
    str w9, [x19, #E_PF]
    ldr w23, [x19, #EN_FLAGS]       ; before the fluids are read again
    mov x0, x19
    bl _ent_fluids
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 2f
    tst w23, #EF2_INWATER
    b.ne 11f
    ldr w1, [x19, #E_PF]
    ubfx w1, w1, #3, #1             ; PF_TICKED
    eor w1, w1, #1                  ; quiet on the first tick
    mov x0, x19
    bl _ent_water_entry
11: str xzr, [x19, #EN_FALL]
2:  ; fire in its box, for the end of this function
    BOXOF x19
    LITD d6, L1em5
    DEFLATE
    STBOX sp, 16
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #16
    bl _ent_near
    ubfx w24, w0, #14, #1           ; CB_FIRE 1
    tst w0, #CB_SOULFIRE
    mov w9, #2
    csel w24, w9, w24, ne
    ldr w9, [x19, #EN_FLAGS]
    ubfx w25, w9, #5, #1            ; EF2_INLAVA
    cbz w24, 3f
    str wzr, [x19, #E_FROZEN]
3:  ldr w9, [x19, #EN_TYPE]
    ldr x10, [x22, #G_TYPES]
    add x10, x10, x9, lsl #6
    ldrb w26, [x10, #ET_FLAGS]      ; bit 0 fire immune
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.le 5f
    tbz w26, #0, 31f
    str wzr, [x19, #EN_FIRE]
    b 5f
31: mov w10, #20
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 4f
    ldr w10, [x19, #E_PF]
    tst w10, #PF_TICKED
    csel w10, wzr, w25, eq          ; the first tick burns even in lava
    cbnz w10, 4f
    ldr w1, [x22, #G_DONFIRE]
    fmov s0, #1.0
    bl Lhurtself
4:  ldr w9, [x19, #EN_FIRE]
    sub w9, w9, #1
    str w9, [x19, #EN_FIRE]
5:  ldr x9, [x19, #EN_LEVEL]        ; the void
    ldr w9, [x9, #LVL_DMINY]
    sub w9, w9, #64
    scvtf d1, w9
    ldr d0, [x19, #EN_POS+8]
    fcmp d0, d1
    b.pl 6f
    ldr w1, [x22, #G_DVOID]
    fmov s0, #4.0
    bl Lhurtself
6:  ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_TICKED
    str w9, [x19, #E_PF]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 7f
    mov x0, x19
    bl _ent_in_wall
    cbz w0, 61f
    ldr w1, [x22, #G_DINWALL]
    fmov s0, #1.0
    bl Lhurtself
61: bl Lair
7:  ldp w9, w10, [x19, #EN_HURTTIME]
    subs w9, w9, #1
    csel w9, wzr, w9, lt
    subs w10, w10, #1
    csel w10, wzr, w10, lt
    stp w9, w10, [x19, #EN_HURTTIME]
    bl Leffects
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    cset w28, gt
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 8f
    cbz w24, 71f                    ; fire lights it for 160 ticks, one by one from below 0
    tbnz w26, #0, 71f
    ldr w9, [x19, #EN_FIRE]
    tbz w9, #31, 70f
    add w9, w9, #1
    tbnz w9, #31, 701f
70: mov w10, #160
    cmp w9, w10
    csel w9, w10, w9, lt
701: str w9, [x19, #EN_FIRE]
    ldr w1, [x22, #G_DINFIRE]
    scvtf s0, w24
    bl Lhurtself
71: cbz w25, 9f
    bl Llavaburn
    b 9f
8:  ldr w9, [x19, #EN_DEATHTIME]
    add w9, w9, #1
    str w9, [x19, #EN_DEATHTIME]
9:  mov x0, x19
    bl _lead_tick
    ldp x29, x30, [sp], #80
    ret

; _ent_walk_anim(EN*): LivingEntity.updateWalkAnimation. living.rs. Leaf.
FN _ent_walk_anim
    ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_PREV]
    fsub d0, d0, d1
    ldr d2, [x0, #EN_POS+16]
    ldr d1, [x0, #EN_PREV+16]
    fsub d2, d2, d1
    fmul d0, d0, d0
    fmul d2, d2, d2
    fadd d0, d0, d2
    fsqrt d0, d0
    fcvt s0, d0
    ldp s1, s2, [x0, #EN_LIMB]
    str s2, [x0, #EN_LIMBPSPD]
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 1f
    fmov s3, #4.0
    fmul s0, s0, s3
    fmov s3, #1.0
    fminnm s0, s0, s3
    fsub s0, s0, s2
    LITS s3, F_0_4
    fmul s0, s0, s3
    fadd s2, s2, s0
    fadd s1, s1, s2
    stp s1, s2, [x0, #EN_LIMB]
    ret
1:  str wzr, [x0, #EN_LIMBSPD]
    ret

; _ent_living_tick(EN*, fn(EN*) or 0): the whole tick of a mob: base tick, AI, jumping, travel, block
; effects, pushing, animation. ai.rs tick. After 20 dead ticks it removes the entity: check EF2_REMOVED
; when it returns. The function decides about EN_MOVE, EN_SPEED and jumping (_ent_set_jumping) after
; the input has decayed; without one a mob with EN_AI runs _ai_step.
FN _ent_living_tick
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x22, _ent_g
    ADR x9, _ent_ambient_fn
    ldr x21, [x9]
    str xzr, [x9]
    bl _ent_prev
    ldr w9, [x19, #EN_SWING]        ; 1 is written when a swing starts
    cbz w9, 1f
    mov x0, x19
    bl _em_swing_ticks              ; six ticks, with a spear as long as its jab
    ldr w9, [x19, #EN_SWING]
    add w9, w9, #1
    cmp w9, w0
    csel w9, wzr, w9, gt
    str w9, [x19, #EN_SWING]
1:  ldr x9, [x19, #EN_AI]
    cbz x9, 2f
    mov x0, x19
    bl _ai_begin
2:  bl Lbase
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 21f
    cbz x21, 21f
    mov x0, x19
    blr x21
21: ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 99f
    tbnz w9, #0, 3f
    ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #20
    b.lt 3f
    mov x0, x19
    bl _ent_remove
    LEAVE

3:  ldr w23, [x19, #E_PF]
    and w23, w23, #PF_NOAI
    cbnz w23, 31f
    ldr w9, [x19, #E_JDELAY]
    subs w9, w9, #1
    csel w9, wzr, w9, lt
    str w9, [x19, #E_JDELAY]
31: LITD d3, Lp003                  ; hardly any motion is none
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    movi d4, #0
.irp r, d0, d1, d2
    fabs d5, \r
    fcmp d5, d3
    fcsel \r, d4, \r, mi
.endr
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    cbz w23, 32f
    mov x0, x19                     ; without AI only a rider moves it
    bl _mount_ridden
    cbz w0, 7f
    b 6f
32: LITS s2, F_0_98
    ldr s0, [x19, #EN_MOVE]
    ldr s1, [x19, #EN_MOVE+8]
    fmul s0, s0, s2
    fmul s1, s1, s2
    str s0, [x19, #EN_MOVE]
    str s1, [x19, #EN_MOVE+8]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 5f
    mov x0, x19
    cbz x20, 4f
    blr x20
    b 41f
4:  ldr x9, [x19, #EN_AI]
    cbz x9, 6f
    bl _ai_step
41: ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 99f
    ldr x9, [x19, #EN_AI]
    cbz x9, 6f
    ldr w9, [x9, #AI_FLAGS]
    ubfx w1, w9, #1, #1             ; AIF_JUMPING
    mov x0, x19
    bl _ent_set_jumping
    b 6f
5:  mov x0, x19                     ; dead: no input
    mov w1, #0
    bl _ent_set_jumping
    str wzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+8]
6:  bl Lhandlejump
    ldr w9, [x19, #E_NEFF]
    cbz w9, 62f
    mov x0, x19
    ldr w1, [x22, #G_XLEVIT]
    bl _ent_effect
    mov w24, w0
    mov x0, x19
    ldr w1, [x22, #G_XSLOWFALL]
    bl _ent_effect
    and w0, w0, w24
    tbnz w0, #31, 62f
    str xzr, [x19, #EN_FALL]
62: mov x0, x19
    bl _ent_travel
7:  mov x0, x19
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOPHYS
    b.ne 71f
    bl _ent_bubbles
71: bl Linside
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 72f
    bl Lfreeze
72: mov x0, x19
    bl _ent_push
    TBITS w9, x19                   ; endermen, blazes, striders and snow golems hate water
    tst w9, #TB_WATERHURT
    b.eq 74f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 73f
    mov x0, x19
    bl _ent_in_rain
    cbz w0, 74f
73: ldr w1, [x22, #G_DDROWN]
    fmov s0, #1.0
    bl Lhurtself
74: ldr w9, [x19, #EN_FLAGS]        ; Spider.tick
    ldr w10, [x19, #E_PF]
    ubfx w9, w9, #2, #1             ; EF2_HCOLLIDE
    bfi w10, w9, #13, #1            ; PF_CLIMBNOW
    str w10, [x19, #E_PF]

    ldr w9, [x19, #EN_FIRE]         ; water and rain put it out
    cmp w9, #0
    b.le 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 75f
    mov x0, x19
    bl _ent_in_rain
    cbz w0, 8f
75: str wzr, [x19, #EN_FIRE]
    cbz w28, 8f
    bl Lhiss
8:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 99f
    tbz w9, #0, 81f
    ldr x9, [x19, #EN_AI]
    cbz x9, 81f
    mov x0, x19
    bl _ai_body
81: mov x0, x19
    bl _ent_walk_anim
    mov x0, x19
    bl _ent_moved
99: LEAVE

; Lhiss(x19 EN*): playEntityOnFireExtinguishedSound
Lhiss:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d8, [sp, #16]
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s8, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fsub s0, s8, s0
    LITS s1, F_0_4
    fmul s0, s0, s1
    MOV32 w9, 0x3fcccccd            ; 1.6
    fmov s1, w9
    fadd s4, s1, s0
    MOV32 w9, 0x3f333333            ; 0.7
    fmov s3, w9
    ADR x9, _ent_g
    ldr w1, [x9, #G_SHISS]
    bl Lsoundat
    ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------------------------------------
; The level's tick
; ---------------------------------------------------------------------------------------------

; _ent_tick(EN*): one tick of one entity: its type's function, or the living rules, or for a thing
; without either just the bookkeeping. Remote ones only animate: G_REMOTEHOOK moves them.
FN _ent_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    tst w9, #EF2_REMOTE
    b.ne 5f
    ADR x9, _ent_g
    ldr x9, [x9, #G_TYPEFN]
    ldr w10, [x19, #EN_TYPE]
    mov w11, #24
    umaddl x9, w10, w11, x9
    ldr x9, [x9]
    cbz x9, 2f
    blr x9
    b 8f
2:  ldr s0, [x19, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 3f
    mov x1, #0
    bl _ent_living_tick
    b 8f
3:  bl _ent_prev
    b 8f
5:  bl _ent_prev
    ldp w9, w10, [x19, #EN_HURTTIME]
    subs w9, w9, #1
    csel w9, wzr, w9, lt
    str w9, [x19, #EN_HURTTIME]
    ldr s0, [x19, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 6f
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.gt 6f
    ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #20
    cinc w9, w9, lt
    str w9, [x19, #EN_DEATHTIME]
6:  ldr w9, [x19, #EN_SWING]
    cbz w9, 61f
    add w9, w9, #1
    cmp w9, #6
    csel w9, wzr, w9, gt
    str w9, [x19, #EN_SWING]
61: ADR x9, _ent_g
    ldr x9, [x9, #G_REMOTEHOOK]
    cbz x9, 7f
    mov x0, x19
    blr x9
7:  mov x0, x19
    bl _ent_walk_anim
8:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    mov x0, x19
    bl _ent_moved
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _ent_tick_all(LVL*): every entity of the level once, in the order they joined. Those in chunks that
; are not loaded rest, and so do those a ticket only keeps loaded. Entities that appear during the pass start with the next one.
FN _ent_tick_all
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x1, Lrefile                 ; others may have written positions since the last tick
    mov x2, #0
    bl _ent_each
    ldr x0, [sp, #16]
    ADR x1, Ltickone
    mov x2, #0
    bl _ent_each
    ldp x29, x30, [sp], #32
    ret
Lrefile:
    b _ent_moved
Ltickone:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    ldr x0, [x0, #EN_LEVEL]
    stp w1, w2, [sp, #24]
    bl _lvl_loaded
    cbz w0, 1f
    ldp w1, w2, [sp, #24]
    GOT x16, _lvl_rests             ; a chunk at the rim of a ticket's (level.s)
    blr x16
    eor w0, w0, #1
1:  mov w9, w0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    cbnz w9, _ent_tick
    ldp x9, x10, [x0, #EN_POS]      ; no leftover motion between ticks
    ldr x11, [x0, #EN_POS+16]
    stp x9, x10, [x0, #EN_PREV]
    str x11, [x0, #EN_PREV+16]
    ret
.include "advweak.inc"
.endif
