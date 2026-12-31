; Particles: every vanilla type, its emitters and its quads. Ported from Horizon's
; horizon-client-render/src/particles.rs with the same random draws in the same order.
; The interface is in docs/PARITY-particle.md. Main thread only.
;
; Living particles are fixed records of 256 bytes. What moves is a list of their numbers: a tick walks the
; list, new particles wait in a second list and join after the tick, dead ones leave the first with the
; order kept, because the order decides the random draws. No particle, no work.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "sound.inc"

.set MAXLIVE, 16384                 ; ParticleGroup.MAX_PARTICLES
.set NREC, 32768                    ; records: the living and those that wait
.set SPOREMAX, 1000

; ---- one particle ----
.set P_POS, 0                       ; f64[3]
.set P_PREV, 24                     ; f64[3] last tick
.set P_VEL, 48                      ; f64[3]
.set P_BB, 72                       ; f64[6] min, max. The position follows from it, not the other way round
.set P_RNG, 120                     ; u64 its own java.util.Random
.set P_AGE, 128                     ; i32
.set P_LIFE, 132                    ; i32
.set P_GRAV, 136                    ; f32
.set P_FRIC, 140                    ; f32
.set P_SIZE, 144                    ; f32
.set P_RGBA, 148                    ; f32[4]
.set P_ROLL, 164                    ; f32 now and last tick
.set P_OROLL, 168
.set P_BBW, 172                     ; f32
.set P_BBH, 176
.set P_SPR, 180                     ; u32 sprite number, SPR_TILE | tile id, or -1
.set P_UV, 184                      ; f32[4] part of the sprite: u0 v0 u1 v1
.set P_TYPE, 200                    ; u8 T_*
.set P_BEH, 201                     ; u8 B_*
.set P_CURVE, 202                   ; u8 C_*
.set P_LIGHT, 203                   ; u8 L_*
.set P_FLAGS, 204                   ; u16 F_*
.set P_WORLD, 206                   ; u8 the block's light: sky << 4 | block
.set P_X, 208                       ; 48 bytes of the behaviour's own
.set P_SIZEOF, 256
.set P_SHIFT, 8

.set F_PHYS, 1                      ; collides
.set F_FREE, 2                      ; moves without collision
.set F_STOP, 4                      ; stopped by a collision
.set F_DEAD, 8
.set F_GROUND, 16
.set F_SPEEDUP, 32                  ; faster sideways when it cannot rise
.set F_HIDE, 64                     ; draws nothing itself
.set F_PRETICK, 128                 ; its constructor ticks it once
.set F_SET, 256                     ; sprite by age
.set F_X0, 512                      ; the behaviour's own: landed, hit the ground, done
.set F_TRAIL, 1024                  ; sparks
.set F_TWINKLE, 2048
.set F_FADE, 4096
.set F_GLASS, 8192                  ; drawn after water
.set SPR_TILE, 0x20000000

.set L_WORLD, 0
.set L_FULL, 1
.set L_BLOCK15, 2
.set L_AGE, 3
.set L_AGE4, 4
.set L_FIREFLY, 5
.set C_FIXED, 0
.set C_GROW, 1
.set C_FLAME, 2
.set C_LAVA, 3
.set C_PORTAL, 4
.set C_REVERSE, 5
.set C_SHRIEK, 6
.set C_FLASH, 7

; behaviours, in the order of ticks
.set B_BASE, 0
.set B_ANIM, 1
.set B_SNOW, 2
.set B_CRIT, 3
.set B_SPARK, 4
.set B_LAVA, 5
.set B_DRIP, 6
.set B_DROP, 7
.set B_BUBBLE, 8
.set B_SULFUR, 9
.set B_GAS, 10
.set B_CLOUDGAS, 11
.set B_ERUPT, 12
.set B_PLUME, 13
.set B_COLUMN, 14
.set B_POP, 15
.set B_CURRENT, 16
.set B_TOWN, 17
.set B_PORTAL, 18
.set B_REVERSE, 19
.set B_FLY, 20
.set B_SHRIEK, 21
.set B_VIB, 22
.set B_TRAIL, 23
.set B_HUGE, 24
.set B_GUSTSEED, 25
.set B_SEED, 26
.set B_CAMP, 27
.set B_SIMPLE, 28
.set B_SPELL, 29
.set B_CLOUD, 30
.set B_LEAF, 31
.set B_DUSTFALL, 32
.set B_INK, 33
.set B_FIREFLY, 34
.set B_WAKE, 35
.set B_DUSTPLUME, 36
.set B_STRAIGHT, 37
.set B_FREEZE, 38
.set B_BREATH, 39
.set NBEH, 40

; ---- PO: what a particle is made with. All zero is not the default: see _pt_simple ----
.set PO_COLOR, 0                    ; f32[4]
.set PO_SCALE, 16                   ; f32 scale, power, roll, delay, pop chance or radius
.set PO_TO, 20                      ; f32[3] second colour
.set PO_FLAGS, 32                   ; u32 what below is set
.set PO_TILE, 36                    ; u32 tile id of the block's particle texture
.set PO_TINT, 40                    ; u32 0xRRGGBB
.set PO_NLAYER, 44                  ; u32 item: number of tiles
.set PO_LAYER, 48                   ; u16[8]
.set PO_TARGET, 64                  ; f64[3] trail and vibration
.set PO_TICKS, 88                   ; i32
.set PO_WATER, 92                   ; i32 geyser
.set PO_IMPULSE, 96                 ; f32
.set PO_SIZE, 112
.set POF_BLOCK, 1
.set POF_GEYSER, 2
.set POF_TARGET, 4

; ---- module state ----
.set G_RAND, 0                      ; LR: ParticleEngine.random
.set G_LRAND, 32                    ; LR: the client level's
.set G_SRAND, 64                    ; LR: SpellParticle.RANDOM
.set G_SEEDS, 96                    ; LR: gives every particle its own seed
.set G_CAM, 128                     ; f64[3]
.set G_LVL, 152                     ; LVL*
.set G_LEVEL, 160                   ; u32 option: 0 all, 1 decreased, 2 minimal
.set G_NLIVE, 164
.set G_NPEND, 168
.set G_NFREE, 172
.set G_MARK, 176                    ; records never used so far start here
.set G_SCOPE, 180                   ; u32 the player looks through a spyglass in first person
.set G_EYE, 184                     ; f64[3] that player's eye
.set G_FEET, 208                    ; f64[3]
.set G_FEETVY, 232                  ; f64
.set G_HASFEET, 240                 ; u32
.set G_NEMIT, 268                   ; tracking emitters
.set G_NBLAST, 272                  ; explosions of this tick
.set G_NELDER, 244
.set G_SOUND, 256                   ; fn as _se_play
.set G_NSPRITE, 264
.set G_AW, 248                      ; atlas size
.set G_AH, 252
.set G_NSTART, 276                  ; firework starters
.set G_ATLAS, 280
.set G_READY, 288
.set G_LOST, 292                    ; particles dropped because no record was free
.set G_AIR, 296                     ; u32[3]
.set G_ELDER, 312                   ; i32[8]
.set G_BODY, 344                    ; fn(w0 entity id, double out[5]) -> 1: feet, width, height
.set G_TICKS, 352
.set G_SIZEOF, 368
.zerofill __DATA,__bss,pg,G_SIZEOF,4
.zerofill __DATA,__bss,recs,NREC*P_SIZEOF,8
.zerofill __DATA,__bss,live,(MAXLIVE+8)*2,3
.zerofill __DATA,__bss,pend,NREC*2,3
.zerofill __DATA,__bss,freed,NREC*2,3
.set NBOX, 1024
.zerofill __DATA,__bss,boxbuf,NBOX*48,4
.globl _pt_made                     ; u32 per T_*: how many were made so far
.zerofill __DATA,__common,_pt_made,129*4,3

; ---- constants ----
; r (an s register) = a float
.macro KS r, v
    .section __TEXT,__literal4,4byte_literals
    .p2align 2
Lks\@: .single \v
    .text
    adrp x16, Lks\@@PAGE
    ldr \r, [x16, Lks\@@PAGEOFF]
.endm
; r (a d register) = a double
.macro KD r, v
    .section __TEXT,__literal8,8byte_literals
    .p2align 3
Lkd\@: .double \v
    .text
    adrp x16, Lkd\@@PAGE
    ldr \r, [x16, Lkd\@@PAGEOFF]
.endm
; d\n = f64::from(v as f32)
.macro KW n, v
    KS s\n, \v
    fcvt d\n, s\n
.endm

; ---- the types, in the order of Horizon's enum. TF_: 1 whatever the distance, 2 drawn after water ----
.set TF_OVER, 1
.set TF_TRANS, 2
.set TY_NAME, 0
.set TY_CTOR, 8
.set TY_FLAGS, 16
.set TY_SIZE, 24
.set NT, 0
.section __DATA,__const
.p2align 3
types:
.text
.macro TY id, text, ctor, flags=0
    .set T_\id, NT
    .set NT, NT+1
    .section __TEXT,__cstring,cstring_literals
Lty\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lty\@, \ctor, \flags
    .text
.endm
TY BLOCK, block, k_block
TY BLOCK_CRUMBLE, block_crumble, k_block
TY TRAIL, trail, k_trail
TY DUST_PILLAR, dust_pillar, k_block
TY FALLING_DUST, falling_dust, k_falling_dust
TY SMOKE, smoke, k_smoke
TY LARGE_SMOKE, large_smoke, k_smoke
TY WHITE_SMOKE, white_smoke, k_smoke
TY FLAME, flame, k_flame
TY SOUL_FIRE_FLAME, soul_fire_flame, k_flame
TY COPPER_FIRE_FLAME, copper_fire_flame, k_flame
TY SMALL_FLAME, small_flame, k_flame
TY LAVA, lava, k_lava
TY DRIPPING_WATER, dripping_water, k_drip
TY FALLING_WATER, falling_water, k_drip
TY DRIPPING_LAVA, dripping_lava, k_drip
TY FALLING_LAVA, falling_lava, k_drip
TY LANDING_LAVA, landing_lava, k_drip
TY DRIPPING_HONEY, dripping_honey, k_drip
TY FALLING_HONEY, falling_honey, k_drip
TY LANDING_HONEY, landing_honey, k_drip
TY FALLING_NECTAR, falling_nectar, k_drip
TY FALLING_SPORE_BLOSSOM, falling_spore_blossom, k_drip
TY SPORE_BLOSSOM_AIR, spore_blossom_air, k_suspended
TY DRIPPING_OBSIDIAN_TEAR, dripping_obsidian_tear, k_drip
TY FALLING_OBSIDIAN_TEAR, falling_obsidian_tear, k_drip
TY LANDING_OBSIDIAN_TEAR, landing_obsidian_tear, k_drip
TY DRIPPING_DRIPSTONE_WATER, dripping_dripstone_water, k_drip
TY FALLING_DRIPSTONE_WATER, falling_dripstone_water, k_drip
TY DRIPPING_DRIPSTONE_LAVA, dripping_dripstone_lava, k_drip
TY FALLING_DRIPSTONE_LAVA, falling_dripstone_lava, k_drip
TY SPLASH, splash, k_rain
TY RAIN, rain, k_rain
TY BUBBLE, bubble, k_bubble
TY SULFUR_BUBBLES, sulfur_bubbles, k_sulfur
TY NOXIOUS_GAS, noxious_gas, k_smoke, TF_TRANS
TY NOXIOUS_GAS_CLOUD, noxious_gas_cloud, k_gascloud
TY GEYSER, geyser, k_geyser, TF_OVER
TY GEYSER_BASE, geyser_base, k_smoke, TF_OVER
TY GEYSER_POOF, geyser_poof, k_smoke, TF_OVER
TY GEYSER_PLUME, geyser_plume, k_plume, TF_OVER
TY BUBBLE_POP, bubble_pop, k_pop
TY BUBBLE_COLUMN_UP, bubble_column_up, k_bubble
TY CURRENT_DOWN, current_down, k_current
TY UNDERWATER, underwater, k_suspended
TY PORTAL, portal, k_portal
TY REVERSE_PORTAL, reverse_portal, k_portal
TY ENCHANT, enchant, k_enchant
TY NAUTILUS, nautilus, k_enchant
TY VAULT_CONNECTION, vault_connection, k_enchant, TF_OVER|TF_TRANS
TY CRIT, crit, k_crit
TY ENCHANTED_HIT, enchanted_hit, k_crit
TY DAMAGE_INDICATOR, damage_indicator, k_crit, TF_OVER
TY HEART, heart, k_heart
TY ANGRY_VILLAGER, angry_villager, k_heart
TY HAPPY_VILLAGER, happy_villager, k_town
TY COMPOSTER, composter, k_town
TY MYCELIUM, mycelium, k_town
TY DOLPHIN, dolphin, k_town
TY EGG_CRACK, egg_crack, k_town
TY POOF, poof, k_poof, TF_OVER
TY EXPLOSION, explosion, k_huge, TF_OVER
TY EXPLOSION_EMITTER, explosion_emitter, k_seed, TF_OVER
TY CAMPFIRE_COSY_SMOKE, campfire_cosy_smoke, k_campfire, TF_OVER|TF_TRANS
TY CAMPFIRE_SIGNAL_SMOKE, campfire_signal_smoke, k_campfire, TF_OVER|TF_TRANS
TY NOTE, note, k_note
TY DUST, dust, k_dust
TY TOTEM_OF_UNDYING, totem_of_undying, k_totem, TF_TRANS
TY FIREWORK, firework, k_firework, TF_TRANS
TY END_ROD, end_rod, k_totem, TF_TRANS
TY ASH, ash, k_smoke
TY WHITE_ASH, white_ash, k_smoke
TY CRIMSON_SPORE, crimson_spore, k_suspended
TY WARPED_SPORE, warped_spore, k_suspended
TY CHERRY_LEAVES, cherry_leaves, k_leaf
TY PALE_OAK_LEAVES, pale_oak_leaves, k_leaf
TY TINTED_LEAVES, tinted_leaves, k_leaf
TY EFFECT, effect, k_spell, TF_TRANS
TY INSTANT_EFFECT, instant_effect, k_spell, TF_TRANS
TY ENTITY_EFFECT, entity_effect, k_spell, TF_TRANS
TY WITCH, witch, k_spell, TF_TRANS
TY INFESTED, infested, k_spell, TF_TRANS
TY CLOUD, cloud, k_cloud, TF_TRANS
TY SNEEZE, sneeze, k_cloud, TF_TRANS
TY FREEZING, freezing, k_freezing
TY SNOWFLAKE, snowflake, k_poof
TY SOUL, soul, k_flame, TF_TRANS
TY SCULK_SOUL, sculk_soul, k_flame, TF_TRANS
TY DRAGON_BREATH, dragon_breath, k_breath
TY GUST, gust, k_gust, TF_OVER
TY SMALL_GUST, small_gust, k_gust
TY GUST_EMITTER_LARGE, gust_emitter_large, k_gustseed, TF_OVER
TY GUST_EMITTER_SMALL, gust_emitter_small, k_gustseed, TF_OVER
TY DUST_COLOR_TRANSITION, dust_color_transition, k_dust
TY SCULK_CHARGE, sculk_charge, k_charge, TF_OVER|TF_TRANS
TY SCULK_CHARGE_POP, sculk_charge_pop, k_charge, TF_OVER|TF_TRANS
TY SHRIEK, shriek, k_shriek, TF_TRANS
TY SONIC_BOOM, sonic_boom, k_huge, TF_OVER
TY VIBRATION, vibration, k_vibration, TF_OVER|TF_TRANS
TY SWEEP_ATTACK, sweep_attack, k_sweep, TF_OVER
TY GLOW, glow, k_glow, TF_OVER
TY WAX_ON, wax_on, k_glow, TF_OVER
TY WAX_OFF, wax_off, k_glow, TF_OVER
TY ELECTRIC_SPARK, electric_spark, k_glow, TF_OVER
TY SCRAPE, scrape, k_glow, TF_OVER
TY SQUID_INK, squid_ink, k_ink, TF_OVER|TF_TRANS
TY GLOW_SQUID_INK, glow_squid_ink, k_ink, TF_OVER|TF_TRANS
TY ITEM, item, k_item
TY ITEM_SLIME, item_slime, k_item
TY ITEM_SNOWBALL, item_snowball, k_item
TY ITEM_COBWEB, item_cobweb, k_item
TY SULFUR_CUBE_GOO, sulfur_cube_goo, k_item
TY FLASH, flash, k_flash, TF_TRANS
TY FIREFLY, firefly, k_firefly, TF_TRANS
TY TRIAL_SPAWNER_DETECTION, trial_spawner_detection, k_trial, TF_OVER
TY TRIAL_SPAWNER_DETECTION_OMINOUS, trial_spawner_detection_ominous, k_trial, TF_OVER
TY TRIAL_OMEN, trial_omen, k_spell, TF_TRANS
TY RAID_OMEN, raid_omen, k_spell, TF_TRANS
TY OMINOUS_SPAWNING, ominous_spawning, k_ominous, TF_OVER
TY SPIT, spit, k_poof, TF_OVER
TY FISHING, fishing, k_wake
TY DUST_PLUME, dust_plume, k_smoke
TY RED_POPLAR_LEAVES, red_poplar_leaves, k_leaf
TY ORANGE_POPLAR_LEAVES, orange_poplar_leaves, k_leaf
TY YELLOW_POPLAR_LEAVES, yellow_poplar_leaves, k_leaf
TY PAUSE_MOB_GROWTH, pause_mob_growth, k_growth
TY RESET_MOB_GROWTH, reset_mob_growth, k_growth
TY BLOCK_MARKER, block_marker, k_marker, TF_OVER
TY ELDER_GUARDIAN, elder_guardian, k_elder, TF_OVER

; Tables filled by _pt_init
.zerofill __DATA,__bss,sets,NT*4,3          ; per type u16 first, u16 count: its sprites in setspr
.set MAXSET, 4096
.zerofill __DATA,__bss,setspr,MAXSET*2,3    ; u16 sprite numbers
.set MAXSPR, 768
.set SP_X, 0                                ; u16 x, y, w, h in texels of the atlas
.set SP_W, 4
.set SP_FRAMES, 8                           ; u32 frames side by side, one texel apart
.set SP_SIZE, 16
.zerofill __DATA,__bss,sprites,MAXSPR*SP_SIZE,3
.set MAXREG, 512
.zerofill __DATA,__bss,fromreg,MAXREG,3     ; registry id -> T_* + 1, 0 none
.zerofill __DATA,__bss,regready,4,2         ; 1 = that is filled
.zerofill __DATA,__bss,itemtile,NT*2,3      ; u16 tile + 1 of the item types with a fixed item

; ---------------------------------------------------------------- sounds
.set NS, 1
.section __DATA,__const
.p2align 3
sndnames:
.text
.macro SN id, text
    .set S_\id, NS
    .set NS, NS+1
    .section __TEXT,__cstring,cstring_literals
Lsn\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lsn\@
    .text
.endm
SN BEEHIVE_DRIP, block.beehive.drip         ; the first four by number in the ticks
SN DRIP_WATER, block.pointed_dripstone.drip_water
SN DRIP_LAVA, block.pointed_dripstone.drip_lava
SN BUBBLE_POP, block.bubble_column.bubble_pop
SN BLAST, entity.firework_rocket.blast      ; these four and the two after in this order
SN BLAST_FAR, entity.firework_rocket.blast_far
SN LARGE_BLAST, entity.firework_rocket.large_blast
SN LARGE_BLAST_FAR, entity.firework_rocket.large_blast_far
SN TWINKLE, entity.firework_rocket.twinkle
SN TWINKLE_FAR, entity.firework_rocket.twinkle_far
SN WATER_AMB, block.water.ambient           ; what blocks near the player do on their own
SN LAVA_POP, block.lava.pop
SN LAVA_AMB, block.lava.ambient
SN FURNACE, block.furnace.fire_crackle
SN BLASTF, block.blastfurnace.fire_crackle
SN SMOKER, block.smoker.smoke
SN CAMPFIRE, block.campfire.crackle
SN POPLAR, block.poplar_leaves.ambient
SN PORTAL, block.portal.ambient
SN GAS, block.potent_sulfur.noxious_gas
SN CANDLE, block.candle.ambient
SN GHAST_WET, block.dried_ghast.ambient_water
SN GHAST_DRY, block.dried_ghast.ambient
SN FIREFLY, block.firefly_bush.idle
SN EYEB, block.eyeblossom.idle
SN PMOSS, block.pale_hanging_moss.idle
SN CHEART, block.creaking_heart.idle
SN DEADBUSH, block.deadbush.idle
SN DRYGRASS, block.dry_grass.ambient
SN ICE, block.ice.ambient
SN ICECR, block.ice_crystal.ambient
SN SAND, block.sand.idle
SN ANCHOR, block.respawn_anchor.ambient
SN WHIRL, block.bubble_column.whirlpool_ambient
SN UPWARDS, block.bubble_column.upwards_ambient
SN FIRE, block.fire.ambient
.zerofill __DATA,__bss,sounds,NS*2,3        ; u16 event id + 1, 0 unknown

; ---------------------------------------------------------------- random draws
; All leaf, clobber only x9-x12 and the result. x22 = pg, x19 = the particle.
.macro STEP out
    ldr x9, [x12]
    MOV64 x10, 0x5deece66d
    mov x11, #11
    madd x9, x9, x10, x11
    and \out, x9, #0xffffffffffff
    str \out, [x12]
.endm
.macro STEP2 out
    madd x9, x9, x10, x11
    and \out, x9, #0xffffffffffff
    str \out, [x12]
.endm
.p2align 2
rf: add x12, x19, #P_RNG            ; nextFloat of the particle, the engine, the level -> s0
    b gf
ef: add x12, x22, #G_RAND
    b gf
lf: add x12, x22, #G_LRAND
gf: STEP x9
    lsr x9, x9, #24
    ucvtf s0, w9, #24
    ret
rd: add x12, x19, #P_RNG            ; nextDouble -> d0
    b gd
ed: add x12, x22, #G_RAND
    b gd
ld: add x12, x22, #G_LRAND
gd: STEP x9
    lsr x0, x9, #22
    STEP2 x9
    lsr x9, x9, #21
    add x9, x9, x0, lsl #27
    ucvtf d0, x9, #53
    ret
rb: add x12, x19, #P_RNG            ; nextInt(w0) -> w0
    b gb
eb: add x12, x22, #G_RAND
    b gb
lb: add x12, x22, #G_LRAND
gb: cmp w0, #0
    b.le 3f
    mov w1, w0
1:  STEP x9
    lsr x9, x9, #17
    sub w10, w1, #1
    tst w1, w10
    b.eq 2f
    udiv w11, w9, w1
    msub w0, w11, w1, w9
    sub w11, w9, w0
    adds w11, w11, w10
    b.mi 1b
    ret
2:  umull x0, w9, w1
    lsr x0, x0, #31
    ret
3:  mov w0, #0
    ret
rz: add x12, x19, #P_RNG            ; nextBoolean -> w0
    b gz
ez: add x12, x22, #G_RAND
gz: STEP x9
    lsr x0, x9, #47
    ret
; nextGaussian of the engine -> d0. Clobbers what a call clobbers.
eg: add x0, x22, #G_RAND
    b _lr_gauss
lg: add x0, x22, #G_LRAND
    b _lr_gauss

; ---------------------------------------------------------------- constructors' helpers
; In make: x19 = the record, x20 = PO*, w21 = T_*, x22 = pg, d8-d10 = p, d11-d13 = v; d14, d15, w23-w26 free.
; x27 and x28 hold return addresses in here.

; v0.2d box of the position in P_POS with the sizes P_BBW and P_BBH. Clobbers d0-d7
set_bb:
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    ldp s3, s4, [x19, #P_BBW]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    fsub d5, d0, d3
    fadd d6, d0, d3
    stp d5, d1, [x19, #P_BB]
    fsub d5, d2, d3
    stp d5, d6, [x19, #P_BB+16]
    fadd d5, d1, d4
    fadd d6, d2, d3
    stp d5, d6, [x19, #P_BB+32]
    ret

; Particle::blank at d8-d10. Leaves the random alone.
c_blank:
    mov x27, x30
    stp d8, d9, [x19, #P_POS]
    str d10, [x19, #P_POS+16]
    stp d8, d9, [x19, #P_PREV]
    str d10, [x19, #P_PREV+16]
    stp xzr, xzr, [x19, #P_VEL]
    str xzr, [x19, #P_VEL+16]
    str xzr, [x19, #P_AGE]
    str wzr, [x19, #P_GRAV]
    KS s0, 0.98
    str s0, [x19, #P_FRIC]
    str wzr, [x19, #P_SIZE]
    fmov v1.4s, #1.0
    str q1, [x19, #P_RGBA]
    str xzr, [x19, #P_ROLL]
    KS s0, 0.2
    stp s0, s0, [x19, #P_BBW]
    mov w9, #-1
    str w9, [x19, #P_SPR]
    str xzr, [x19, #P_UV]
    fmov v1.2s, #1.0
    str d1, [x19, #P_UV+8]
    str w21, [x19, #P_TYPE]
    mov w9, #F_PHYS
    str w9, [x19, #P_FLAGS]
    stp xzr, xzr, [x19, #P_X]
    stp xzr, xzr, [x19, #P_X+16]
    stp xzr, xzr, [x19, #P_X+32]
    bl set_bb
    ret x27

; lifetime = 4 / (r * 0.9 + 0.1) of a fresh record, for base_at and base_moving
c_life4:
    mov x26, x30
    bl rf
    KS s1, 0.9
    fmul s0, s0, s1
    KS s1, 0.1
    fadd s0, s0, s1
    fmov s1, #4.0
    fdiv s0, s1, s0
    fcvtzs w0, s0
    ret x26
; Particle::base_at: blank and a lifetime
c_base_at:
    mov x28, x30
    bl c_blank
    bl c_life4
    str w0, [x19, #P_LIFE]
    ret x28
; Particle::at: base_at and a size
c_at:
    mov x25, x30
    bl c_base_at
    bl c_size
    ret x25
; size = 0.1 * (r * 0.5 + 0.5) * 2
c_size:
    mov x28, x30
    bl rf
    fmov s1, #0.5
    fmul s0, s0, s1
    fadd s0, s0, s1
    KS s1, 0.1
    fmul s0, s0, s1
    fadd s0, s0, s0
    str s0, [x19, #P_SIZE]
    ret x28
; Particle::moving(d0-d2 = velocity)
c_moving:
    mov x25, x30
    bl c_base_moving
    bl c_size
    ret x25
; Particle::base_moving(d0-d2 = velocity)
c_base_moving:
    mov x28, x30
    fmov d16, d0
    fmov d17, d1
    fmov d18, d2
    bl c_blank
    bl c_life4
    str w0, [x19, #P_LIFE]
.irp n, 16, 17, 18
    bl rf
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    KS s1, 0.4
    fmul s0, s0, s1
    fcvt d0, s0
    fadd d\n, d\n, d0
.endr
    bl rf
    fmov s19, s0
    bl rf
    fadd s0, s19, s0
    fmov s1, #1.0
    fadd s0, s0, s1
    KS s1, 0.15
    fmul s0, s0, s1
    fcvt d0, s0                     ; speed
    fmul d1, d16, d16
    fmul d2, d17, d17
    fadd d1, d1, d2
    fmul d2, d18, d18
    fadd d1, d1, d2
    fsqrt d1, d1
    KW 2, 0.4
    KW 3, 0.1
.irp n, 16, 17, 18
    fdiv d\n, d\n, d1
    fmul d\n, d\n, d0
    fmul d\n, d\n, d2
.endr
    fadd d17, d17, d3
    stp d16, d17, [x19, #P_VEL]
    str d18, [x19, #P_VEL+16]
    ret x28

; With no velocity
c_moving0:
    movi d0, #0
    movi d1, #0
    movi d2, #0
    b c_moving
; With the caller's
c_movingv:
    fmov d0, d11
    fmov d1, d12
    fmov d2, d13
    b c_moving

; Particle::scale(s0)
c_scale:
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    KS s1, 0.2
    fmul s0, s0, s1
    fmov s1, s0
; Particle::set_size(s0 w, s1 h). Clobbers d0-d7
c_set_size:
    ldp s2, s3, [x19, #P_BBW]
    fcmp s0, s2
    b.ne 1f
    fcmp s1, s3
    b.eq 9f
1:  stp s0, s1, [x19, #P_BBW]
    fcvt d0, s0
    fcvt d1, s1
    ldp d2, d3, [x19, #P_BB]        ; min x, min y
    ldp d4, d5, [x19, #P_BB+16]     ; min z, max x
    ldr d6, [x19, #P_BB+40]         ; max z
    fmov d7, #0.5
    fadd d2, d2, d5
    fsub d2, d2, d0
    fmul d2, d2, d7
    fadd d4, d4, d6
    fsub d4, d4, d0
    fmul d4, d4, d7
    stp d2, d3, [x19, #P_BB]
    fadd d5, d2, d0
    stp d4, d5, [x19, #P_BB+16]
    fadd d5, d3, d1
    fadd d6, d4, d0
    stp d5, d6, [x19, #P_BB+32]
9:  ret

; w0 = (d0 / (f64(r) * 0.8 + 0.2)) as i32
c_life:
    mov x28, x30
    fmov d16, d0
    bl rf
c_life_of:                          ; the same with the draw in s0 and d16 above it, link in x28
    fcvt d0, s0
    KD d1, 0.8
    fmul d0, d0, d1
    KD d1, 0.2
    fadd d0, d0, d1
    fdiv d0, d16, d0
    fcvtzs w0, d0
    ret x28
; the same from the engine's random
c_elife:
    mov x28, x30
    fmov d16, d0
    bl ef
    b c_life_of

; velocity *= d0
c_velmul:
    ldp d1, d2, [x19, #P_VEL]
    ldr d3, [x19, #P_VEL+16]
    fmul d1, d1, d0
    fmul d2, d2, d0
    fmul d3, d3, d0
    stp d1, d2, [x19, #P_VEL]
    str d3, [x19, #P_VEL+16]
    ret
; velocity = velocity * d0 + v
c_velmadd:
    ldp d1, d2, [x19, #P_VEL]
    ldr d3, [x19, #P_VEL+16]
    fmul d1, d1, d0
    fmul d2, d2, d0
    fmul d3, d3, d0
    fadd d1, d1, d11
    fadd d2, d2, d12
    fadd d3, d3, d13
    stp d1, d2, [x19, #P_VEL]
    str d3, [x19, #P_VEL+16]
    ret
; velocity = v
c_velv:
    stp d11, d12, [x19, #P_VEL]
    str d13, [x19, #P_VEL+16]
    ret
; velocity x and z *= 0.1f, y *= d0; the first only if v has neither x nor z
c_velspell:
    ldr d1, [x19, #P_VEL+8]
    fmul d1, d1, d0
    str d1, [x19, #P_VEL+8]
    fcmp d11, #0.0
    b.ne 1f
    fcmp d13, #0.0
    b.ne 1f
    KW 0, 0.1
    ldr d1, [x19, #P_VEL]
    ldr d2, [x19, #P_VEL+16]
    fmul d1, d1, d0
    fmul d2, d2, d0
    str d1, [x19, #P_VEL]
    str d2, [x19, #P_VEL+16]
1:  ret
; Particle::set_power(s0)
c_power:
    fcvt d0, s0
    KW 4, 0.1
    ldp d1, d2, [x19, #P_VEL]
    ldr d3, [x19, #P_VEL+16]
    fmul d1, d1, d0
    fsub d2, d2, d4
    fmul d2, d2, d0
    fadd d2, d2, d4
    fmul d3, d3, d0
    stp d1, d2, [x19, #P_VEL]
    str d3, [x19, #P_VEL+16]
    ret

; colour = s0 for all three
c_grey:
    stp s0, s0, [x19, #P_RGBA]
    str s0, [x19, #P_RGBA+8]
    ret
.macro COLOR r, g, b
    KS s0, \r
    KS s1, \g
    KS s2, \b
    stp s0, s1, [x19, #P_RGBA]
    str s2, [x19, #P_RGBA+8]
.endm
; field *= a float
.macro FMULK f, v
    KS s0, \v
    ldr s1, [x19, #\f]
    fmul s1, s1, s0
    str s1, [x19, #\f]
.endm
.macro FSETK f, v
    KS s0, \v
    str s0, [x19, #\f]
.endm
.macro BSET f, v
    mov w9, #\v
    strb w9, [x19, #\f]
.endm
.macro FLAGON v
    ldrh w9, [x19, #P_FLAGS]
    mov w16, #\v
    orr w9, w9, w16
    strh w9, [x19, #P_FLAGS]
.endm
.macro FLAGOFF v
    ldrh w9, [x19, #P_FLAGS]
    mov w16, #\v
    bic w9, w9, w16
    strh w9, [x19, #P_FLAGS]
.endm
.macro IFT id, to
    cmp w21, #T_\id
    b.eq \to
.endm
; s0 = r * a + b
.macro RAB a, b
    bl rf
    KS s1, \a
    fmul s0, s0, s1
    KS s1, \b
    fadd s0, s0, s1
.endm
; size *= r * a + b
.macro SIZERAB a, b
    RAB \a, \b
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
.endm
; d0 = f64((r * 2 - 1) * k)
.macro RSIGN k
    bl rf
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    KS s1, \k
    fmul s0, s0, s1
    fcvt d0, s0
.endm

; SpriteSet.get(random) with the engine's random -> w0 sprite number, -1 without a set
sprite_any:
    ADR x9, sets
    add x9, x9, w21, uxtw #2
    ldrh w1, [x9, #2]
    mov w0, #-1
    cbz w1, 9f
    mov w0, w1
    str x30, [sp, #-16]!
    bl eb
    ldr x30, [sp], #16
    ADR x9, sets
    add x9, x9, w21, uxtw #2
    ldrh w1, [x9]
    add w0, w0, w1
    ADR x9, setspr
    ldrh w0, [x9, w0, uxtw #1]
9:  ret

; setSpriteFromAge of the particle x19. Clobbers x0-x3, x9.
from_age:
    ldrh w9, [x19, #P_FLAGS]
    tbnz w9, #3, 9f                 ; F_DEAD
    tbz w9, #8, 9f                  ; F_SET
    ldrb w9, [x19, #P_TYPE]
    ADR x0, sets
    add x0, x0, x9, lsl #2
    ldrh w1, [x0]
    ldrh w2, [x0, #2]
    cbz w2, 9f
    sub w2, w2, #1
    ldp w3, w9, [x19, #P_AGE]
    cmp w9, #1
    csinc w9, w9, wzr, gt           ; lifetime, at least 1
    bic w3, w3, w3, asr #31
    umull x3, w3, w2
    udiv x3, x3, x9
    cmp x3, x2
    csel x3, x3, x2, lo
    add w1, w1, w3
    ADR x0, setspr
    ldrh w1, [x0, w1, uxtw #1]
    str w1, [x19, #P_SPR]
9:  ret

; the crumb of a block or an item: gravity 1, half the size, a mirrored quarter of the sprite
c_crumb:
    mov x26, x30
    fmov s0, #1.0
    str s0, [x19, #P_GRAV]
    fmov s0, #0.5
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    bl rf
    fmov s1, #3.0
    fmul s4, s0, s1
    bl rf
    fmov s1, #3.0
    fmul s5, s0, s1
    fmov s1, #1.0
    fmov s2, #0.25
    fadd s6, s4, s1
    fadd s7, s5, s1
    fmul s6, s6, s2
    fmul s5, s5, s2
    fmul s4, s4, s2
    fmul s7, s7, s2
    stp s6, s5, [x19, #P_UV]
    stp s4, s7, [x19, #P_UV+8]
    ret x26
; TerrainParticle(d0-d2 velocity, w23 tile, w24 tint)
c_terrain:
    str x30, [sp, #-16]!
    bl c_moving
    mov w9, #SPR_TILE
    orr w9, w9, w23
    str w9, [x19, #P_SPR]
    KS s3, 0.6
    KS s4, 255.0
.macro CH_TINT sh, off
    ubfx w9, w24, #\sh, #8
    ucvtf s0, w9
    fmul s0, s3, s0
    fdiv s0, s0, s4
    str s0, [x19, #P_RGBA+\off]
.endm
    CH_TINT 16, 0
    CH_TINT 8, 4
    CH_TINT 0, 8
    bl c_crumb
    ldr x30, [sp], #16
    ret

; ---------------------------------------------------------------- the records
; -> x0 = a free record or 0
rec_new:
    ADR x9, _pt_off
    ldr w9, [x9]
    mov x0, #0
    cbnz w9, 9f
    ADR x9, pg
    ldr w10, [x9, #G_NFREE]
    cbz w10, 1f
    sub w10, w10, #1
    str w10, [x9, #G_NFREE]
    ADR x11, freed
    ldrh w0, [x11, w10, uxtw #1]
    b 2f
1:  ldr w0, [x9, #G_MARK]
    cmp w0, #NREC
    b.hs 3f
    add w10, w0, #1
    str w10, [x9, #G_MARK]
2:  ADR x9, recs
    add x0, x9, x0, lsl #P_SHIFT
    ret
3:  ldr w10, [x9, #G_LOST]
    add w10, w10, #1
    str w10, [x9, #G_LOST]
    mov x0, #0
9:  ret
; x0 = record: gives it back. Clobbers x9-x11
rec_free:
    ADR x9, recs
    sub x0, x0, x9
    lsr x0, x0, #P_SHIFT
    ADR x9, pg
    ldr w10, [x9, #G_NFREE]
    ADR x11, freed
    strh w0, [x11, w10, uxtw #1]
    add w10, w10, #1
    str w10, [x9, #G_NFREE]
    ret
; x0 = record: it waits to join after the tick. Clobbers x9-x11
rec_push:
    ADR x9, recs
    sub x0, x0, x9
    lsr x0, x0, #P_SHIFT
    ADR x9, pg
    ldr w10, [x9, #G_NPEND]
    ADR x11, pend
    strh w0, [x11, w10, uxtw #1]
    add w10, w10, #1
    str w10, [x9, #G_NPEND]
    ret

; w0 = calculate_particle_level(w0 always_show). x22 = pg
part_level:
    str x30, [sp, #-32]!
    ldr w9, [x22, #G_LEVEL]
    str w9, [sp, #16]
    cbz w9, 9f
    cmp w9, #2
    ccmp w0, #0, #4, eq
    b.eq 1f
    mov w0, #10
    bl lb
    cbnz w0, 1f
    mov w9, #1
    str w9, [sp, #16]
1:  ldr w9, [sp, #16]
    cmp w9, #1
    b.ne 9f
    mov w0, #3
    bl lb
    cbnz w0, 9f
    mov w9, #2
    str w9, [sp, #16]
9:  ldr w0, [sp, #16]
    ldr x30, [sp], #32
    ret

; _pt_add(w0 T_*, const PO *or NULL, d0-d2 position, d3-d5 velocity) -> 1 if it was made
; ClientLevel.addParticle: dropped beyond 32 blocks or by the option, except the types that override it
FN _pt_add
    mov w2, #0
; _pt_add_with(w0 type, PO*, w2 flags: 1 override the limiter, 2 always show, d0-d5)
FN _pt_add_with
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    stp x22, x23, [sp, #16]
    stp x0, x1, [sp, #32]
    stp d0, d1, [sp, #48]
    stp d2, d3, [sp, #64]
    stp d4, d5, [sp, #80]
    str w2, [sp, #96]
    ADR x22, pg
    ubfx w0, w2, #1, #1
    bl part_level
    ldr w2, [sp, #96]
    ldp x9, x1, [sp, #32]
    mov w3, w0
    ldp d0, d1, [sp, #48]
    ldp d2, d3, [sp, #64]
    ldp d4, d5, [sp, #80]
    tbnz w2, #0, 1f
    ADR x10, types
    mov w11, #TY_SIZE
    umaddl x10, w9, w11, x10
    ldr w10, [x10, #TY_FLAGS]
    tbnz w10, #0, 1f
    cmp w3, #2
    b.eq 8f
    ldp d6, d7, [x22, #G_CAM]
    ldr d16, [x22, #G_CAM+16]
    fsub d6, d0, d6
    fsub d7, d1, d7
    fsub d16, d2, d16
    fmul d6, d6, d6
    fmul d7, d7, d7
    fadd d6, d6, d7
    fmul d16, d16, d16
    fadd d6, d6, d16
    mov x10, #1024
    scvtf d7, x10
    fcmp d6, d7
    b.hi 8f                         ; also for NaN
1:  mov w0, w9
    ldp x22, x23, [sp, #16]
    ldp x29, x30, [sp], #112
    b _pt_create
8:  mov w0, #0
    ldp x22, x23, [sp, #16]
    ldp x29, x30, [sp], #112
    ret

; _pt_create(w0 T_*, const PO*, d0-d5) -> 1 if made: ParticleEngine.createParticle, whatever the distance
.set M_DIR, 0                       ; smoke: f64 x, y, z factors
.set M_ML, 24                       ; f64 longest life
.set M_SCALE, 32                    ; f32
.set M_CR, 36                       ; f32 random part of the colour
; _pt_off: 1 while a level ticks that the player is not in (_dim_tick): no particle, and no random number for one
.globl _pt_off
.zerofill __DATA,__common,_pt_off,4,2
FN _pt_create
    ADR x9, _pt_off
    ldr w9, [x9]
    cbz w9, 1f
    mov x0, #0
    ret
1:  ENTER 64
    mov w21, w0
    mov x20, x1
    cbnz x1, 1f
    ADR x20, _pt_simple
1:  ADR x22, pg
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov d11, d3
    fmov d12, d4
    fmov d13, d5
    cmp w21, #NT
    b.hs k_none
    add x0, x22, #G_SEEDS
    bl _lr_long
    mov x23, x0
    bl rec_new
    cbz x0, k_none
    mov x19, x0
    MOV64 x9, 0x5deece66d
    eor x9, x23, x9
    and x9, x9, #0xffffffffffff
    str x9, [x19, #P_RNG]
    ADR x9, types
    mov w10, #TY_SIZE
    umaddl x9, w21, w10, x9
    ldr x9, [x9, #TY_CTOR]
    br x9
; every constructor ends here
made:
    ldrh w9, [x19, #P_FLAGS]
    tbz w9, #8, 1f                  ; F_SET
    ADR x10, sets                   ; a type without sprites has no set
    add x10, x10, w21, uxtw #2
    ldrh w10, [x10, #2]
    cbz w10, 1f
    bl from_age
    b 2f
1:  ldr w9, [x19, #P_SPR]
    cmn w9, #1
    b.ne 2f
    bl sprite_any
    str w0, [x19, #P_SPR]
2:  ADR x9, _pt_made
    ldr w10, [x9, w21, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w21, uxtw #2]
    cmp w21, #T_SPORE_BLOSSOM_AIR
    b.eq 5f
3:  bl glass
    mov x0, x19
    bl rec_push
    mov w0, #1
    LEAVE
5:  ; ParticleLimit.SPORE_BLOSSOM, after the draws
    ldp w1, w2, [x22, #G_NLIVE]
    add w3, w1, w2
    cmp w3, #SPOREMAX
    b.lo 3b
    ADR x5, recs
    ADR x4, live
    mov w6, #0
    bl 6f
    mov w1, w2
    ADR x4, pend
    bl 6f
    cmp w6, #SPOREMAX
    b.lo 3b
    mov x0, x19
    bl rec_free
    mov w0, #0
    LEAVE
6:  cbz w1, 7f                      ; counts them in the list x4 of w1
    ldrh w7, [x4], #2
    add x7, x5, x7, lsl #P_SHIFT
    ldrb w7, [x7, #P_TYPE]
    cmp w7, #T_SPORE_BLOSSOM_AIR
    cinc w6, w6, eq
    sub w1, w1, #1
    b 6b
7:  ret
; F_GLASS of the particle x19: by its type, or by the texels of the block or item it is a piece of
glass:
    ldr w0, [x19, #P_SPR]
    cmn w0, #1
    b.eq 3f
    tbz w0, #29, 1f
    str x30, [sp, #-16]!
    bic w0, w0, #SPR_TILE
    bl _model_tile_info
    ldr x30, [sp], #16
    ldrb w9, [x0, #8]               ; TI_FLAGS: 2 partly transparent
    tbnz w9, #1, 2f
    ret
1:  ldrb w9, [x19, #P_TYPE]
    ADR x10, types
    mov w11, #TY_SIZE
    umaddl x10, w9, w11, x10
    ldr w10, [x10, #TY_FLAGS]
    tbz w10, #1, 3f
2:  FLAGON F_GLASS
3:  ret
; a constructor that makes nothing
k_fail:
    mov x0, x19
    bl rec_free
k_none:
    mov w0, #0
    LEAVE
k_elder:                            ; a model, not a quad: it joins like one, then _pt_elder tells
    ldr w9, [x22, #G_NELDER]
    cmp w9, #8
    b.hs k_fail
    add x10, x22, #G_ELDER
    mov w11, #31                    ; 30 ticks once it has joined, which is after this tick
    str w11, [x10, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x22, #G_NELDER]
    ADR x9, _pt_made
    ldr w10, [x9, w21, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w21, uxtw #2]
    b k_fail

.section __DATA,__const
.p2align 4
.globl _pt_simple                   ; PO of a type without options
_pt_simple:
    .single 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0, 0.0
    .space PO_SIZE - 32
.text
.p2align 2

; ---------------------------------------------------------------- constructors, one per class
k_block:
    ldr w9, [x20, #PO_FLAGS]
    tbz w9, #0, k_fail
    ldp w23, w24, [x20, #PO_TILE]
    fmov d0, d11
    fmov d1, d12
    fmov d2, d13
    bl c_terrain
    IFT BLOCK, made
    IFT DUST_PILLAR, 1f
    stp xzr, xzr, [x19, #P_VEL]
    str xzr, [x19, #P_VEL+16]
    mov w0, #10
    bl eb
    add w0, w0, #1
    str w0, [x19, #P_LIFE]
    b made
1:  bl eg
    fmov d1, #30.0
    fdiv d14, d0, d1
    bl eg
    fmov d1, #0.5
    fmul d0, d0, d1
    fadd d15, d12, d0
    bl eg
    fmov d1, #30.0
    fdiv d0, d0, d1
    stp d14, d15, [x19, #P_VEL]
    str d0, [x19, #P_VEL+16]
    mov w0, #20
    bl eb
    add w0, w0, #20
    str w0, [x19, #P_LIFE]
    b made

k_falling_dust:
    ldr w9, [x20, #PO_FLAGS]
    tbz w9, #0, k_fail
    bl c_at
    ldr w24, [x20, #PO_TINT]
    KS s4, 255.0
.irp i, 0, 1, 2
    ubfx w9, w24, #(16-8*\i), #8
    ucvtf s0, w9
    fdiv s0, s0, s4
    str s0, [x19, #P_RGBA+4*\i]
.endr
    FMULK P_SIZE, 0.67499995
    RAB 0.8, 0.2
    KS s1, 32.0
    fdiv s0, s1, s0
    fcvtzs w0, s0
    KS s1, 0.9
    bl c_lifescale
    bl rf
    fmov s1, #0.5
    fsub s0, s0, s1
    KS s1, 0.1
    fmul s0, s0, s1
    str s0, [x19, #P_X]
    bl rf
    KS s1, 6.2831853071795864769
    fmul s0, s0, s1
    str s0, [x19, #P_ROLL]
    BSET P_CURVE, C_GROW
    BSET P_BEH, B_DUSTFALL
    FLAGON F_SET
    b made
; lifetime = max((w0 as f32 * s1) as i32, 1)
c_lifescale:
    scvtf s0, w0
    fmul s0, s0, s1
    fcvtzs w0, s0
    cmp w0, #1
    csinc w0, w0, wzr, gt
    str w0, [x19, #P_LIFE]
    ret

; BaseAshSmokeParticle and what derives from it
.macro DIRS x, y, z
    KW 0, \x
    KW 1, \y
    KW 2, \z
    stp d0, d1, [sp, #M_DIR]
    str d2, [sp, #M_DIR+16]
.endm
.macro SMK scale, cr, life, grav
    KD d0, \life
    KS s1, \scale
    KS s2, \cr
    str d0, [sp, #M_ML]
    stp s1, s2, [sp, #M_SCALE]
    KS s15, \grav
.endm
k_smoke:
    mov w23, #1                     ; collides
    IFT ASH, 2f
    IFT DUST_PLUME, 3f
    IFT NOXIOUS_GAS, 4f
    IFT GEYSER_BASE, 5f
    IFT GEYSER_POOF, 5f
    IFT WHITE_ASH, 6f
    DIRS 0.1, 0.1, 0.1
    SMK 1.0, 0.3, 8.0, -0.1
    cmp w21, #T_LARGE_SMOKE
    b.ne 7f
    fmov s0, #2.5
    str s0, [sp, #M_SCALE]
    b 7f
2:  mov w23, #0
    DIRS 0.1, -0.1, 0.1
    SMK 1.0, 0.5, 20.0, 0.1
    movi d11, #0
    movi d12, #0
    movi d13, #0
    b 7f
3:  mov w23, #0
    DIRS 0.7, 0.6, 0.7
    SMK 1.0, 0.5, 7.0, 0.5
    KW 0, 0.15
    fadd d12, d12, d0
    b 7f
4:  DIRS 0.1, 0.1, 0.1
    SMK 3.0, 0.3, 5.0, -0.02
    b 7f
5:  ldr w9, [x20, #PO_FLAGS]
    tbz w9, #1, k_fail
    ldr w9, [x20, #PO_WATER]
    scvtf s1, w9
    fmov s2, #0.25
    fmul s2, s2, s1
    ldr s0, [x20, #PO_IMPULSE]
    fadd s0, s0, s2
    fcvt d0, s0
    stp d0, d0, [sp, #M_DIR]
    str d0, [sp, #M_DIR+16]
    fmov s2, #0.125
    fmul s2, s2, s1
    fmov s0, #3.0
    fadd s0, s0, s2
    str s0, [sp, #M_SCALE]
    str wzr, [sp, #M_CR]
    str xzr, [sp, #M_ML]
    movi d15, #0
    ; a random spot around the point
    fmov s4, #0.5
    bl ef
    fsub s0, s0, s4
    fmul s0, s0, s4
    fcvt d0, s0
    fadd d8, d8, d0
    bl ef
    fsub s0, s0, s4
    fmul s0, s0, s4
    fcvt d0, s0
    fadd d9, d9, d0
    KW 0, 0.2
    fadd d9, d9, d0
    bl ef
    fsub s0, s0, s4
    fmul s0, s0, s4
    fcvt d0, s0
    fadd d10, d10, d0
    b 7f
6:  mov w23, #0
    bl 61f
    fmov d11, d14
    bl ef
    fcvt d0, s0
    fmov d1, #-0.5
    fmul d14, d0, d1
    bl ef
    fcvt d0, s0
    fmul d14, d14, d0
    KD d1, 0.1
    fmul d14, d14, d1
    fmov d1, #5.0
    fmul d12, d14, d1
    bl 61f
    fmov d13, d14
    DIRS 0.1, -0.1, 0.1
    SMK 1.0, 0.0, 20.0, 0.0125
    b 7f
61: mov x28, x30                    ; d14 = dir * -1.9 * dir * 0.1
    fmov s4, #1.0
    bl ef
    fadd s0, s0, s0
    fsub s0, s0, s4
    fcvt d0, s0
    KD d1, -1.9
    fmul d14, d0, d1
    bl ef
    fadd s0, s0, s0
    fsub s0, s0, s4
    fcvt d0, s0
    fmul d14, d14, d0
    KD d1, 0.1
    fmul d14, d14, d1
    ret x28

7:  bl c_moving0
    FSETK P_FRIC, 0.96
    str s15, [x19, #P_GRAV]
    ldp d0, d1, [x19, #P_VEL]
    ldr d2, [x19, #P_VEL+16]
    ldp d3, d4, [sp, #M_DIR]
    ldr d5, [sp, #M_DIR+16]
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d5
    fadd d0, d0, d11
    fadd d1, d1, d12
    fadd d2, d2, d13
    stp d0, d1, [x19, #P_VEL]
    str d2, [x19, #P_VEL+16]
    bl rf
    ldp s14, s1, [sp, #M_SCALE]
    fmul s0, s0, s1
    bl c_grey
    fmov s0, #0.75
    fmul s0, s0, s14
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    bl rf
    fcvt d0, s0
    KD d1, 0.8
    fmul d0, d0, d1
    KD d1, 0.2
    fadd d0, d0, d1
    ldr d1, [sp, #M_ML]
    fdiv d0, d1, d0
    fcvt d1, s14
    fmul d0, d0, d1
    fcvtzs w0, d0
    cmp w0, #1
    csinc w0, w0, wzr, gt
    str w0, [x19, #P_LIFE]
    mov w9, #F_SPEEDUP|F_SET
    orr w9, w9, w23                 ; F_PHYS
    strh w9, [x19, #P_FLAGS]
    BSET P_CURVE, C_GROW
    BSET P_BEH, B_ANIM
    IFT WHITE_SMOKE, 1f
    IFT WHITE_ASH, 1f
    IFT DUST_PLUME, 2f
    IFT NOXIOUS_GAS, 3f
    IFT GEYSER_BASE, 4f
    IFT GEYSER_POOF, 4f
    b made
1:  bl smoke_white
    stp s0, s1, [x19, #P_RGBA]
    str s2, [x19, #P_RGBA+8]
    b made
2:  bl rf
    KS s1, 0.2
    fmul s3, s0, s1
    bl smoke_white
    fsub s0, s0, s3
    fsub s1, s1, s3
    fsub s2, s2, s3
    stp s0, s1, [x19, #P_RGBA]
    str s2, [x19, #P_RGBA+8]
    BSET P_BEH, B_DUSTPLUME
    b made
3:  fmov s0, #1.0
    bl c_grey
    bl rf
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    fadd d0, d0, d1
    fmov d1, #6.0
    fdiv d0, d1, d0
    fmov d1, #3.0
    fmul d0, d0, d1
    fcvtzs w0, d0
    str w0, [x19, #P_LIFE]
    scvtf s0, w0
    fmov s1, #0.5
    fmul s0, s0, s1
    str s0, [x19, #P_X]
    BSET P_BEH, B_GAS
    b made
4:  FSETK P_FRIC, 0.725
    fmov s0, #1.0
    bl c_grey
    ldr d0, [x19, #P_VEL+8]
    fabs d0, d0
    str d0, [x19, #P_VEL+8]
    bl lf
    KS s1, 0.2
    fmul s0, s0, s1
    KS s1, 0.8
    fadd s0, s0, s1
    fmov s1, #25.0
    fmul s0, s0, s1
    fcvtzs w0, s0
    str w0, [x19, #P_LIFE]
    b made
smoke_white:                        ; 186, 177, 194 of 255 -> s0-s2
    KS s4, 255.0
    KS s0, 186.0
    KS s1, 177.0
    KS s2, 194.0
    fdiv s0, s0, s4
    fdiv s1, s1, s4
    fdiv s2, s2, s4
    ret

k_gascloud:
    bl c_base_at
    BSET P_BEH, B_CLOUDGAS
    b 1f
k_geyser:
    ldr w9, [x20, #PO_FLAGS]
    tbz w9, #1, k_fail
    bl c_base_at
    BSET P_BEH, B_ERUPT
    stp d11, d12, [x19, #P_X]
    str d13, [x19, #P_X+16]
    ldr w9, [x20, #PO_WATER]
    str w9, [x19, #P_X+24]
1:  mov w9, #20
    str w9, [x19, #P_LIFE]
    FLAGON F_HIDE
    b made

; X: f64 start y, highest y; f32 propulsion, spray x, spray z, smallest, largest size
k_plume:
    ldr w9, [x20, #PO_FLAGS]
    tbz w9, #1, k_fail
    ldr w23, [x20, #PO_WATER]
    fmov s4, #0.5
    KS s5, 0.2
    bl ef
    fsub s0, s0, s4
    fmul s0, s0, s5
    fcvt d0, s0
    fadd d8, d8, d0
    bl ef
    fcvt d0, s0
    fadd d9, d9, d0
    bl ef
    fsub s0, s0, s4
    fmul s0, s0, s5
    fcvt d0, s0
    fadd d10, d10, d0
    cmp w23, #1
    csinc w9, w23, wzr, gt
    add w24, w9, w9, lsl #2         ; plume height
    bl c_movingv
    FLAGON F_SPEEDUP|F_SET
    add w9, w24, w24, lsl #2
    str w9, [x19, #P_LIFE]
    str xzr, [x19, #P_VEL+8]
    fmov s4, #0.5
    KS s5, 0.2
    bl lf
    fsub s0, s0, s4
    fmul s0, s0, s5
    str s0, [x19, #P_X+20]
    bl lf
    fsub s0, s0, s4
    fmul s0, s0, s5
    str s0, [x19, #P_X+24]
    fmov s0, #1.0
    str s0, [x19, #P_FRIC]
    fmov s1, #1.5
    cmp w23, #1
    fcsel s0, s1, s0, eq
    scvtf s6, w24
    fmul s0, s0, s6
    KS s1, 1.45
    fmul s0, s0, s1
    str s0, [x19, #P_X+16]
    fneg s0, s0
    str s0, [x19, #P_GRAV]
    ldr s0, [x19, #P_SIZE]
    fmov s1, #0.75
    fmul s0, s0, s1                 ; initial size
    fmov s1, #0.125
    fmul s6, s6, s1
    fmov s1, #2.0
    fadd s1, s1, s6
    fmul s1, s0, s1
    fmov s2, #3.0
    fadd s2, s2, s6
    fmul s2, s0, s2
    stp s1, s2, [x19, #P_X+28]
    str s1, [x19, #P_SIZE]
    str d9, [x19, #P_X]
    scvtf d0, w24
    fadd d0, d9, d0
    fmov d1, #1.0
    fsub d0, d0, d1
    str d0, [x19, #P_X+8]
    BSET P_BEH, B_PLUME
    b made

; RisingParticle: flames and souls
k_flame:
    bl c_movingv
    FSETK P_FRIC, 0.96
    KW 0, 0.01
    bl c_velmadd
.irp i, 0, 1, 2
    bl rf
    fmov s4, s0
    bl rf
    fsub s0, s4, s0
    KS s1, 0.05
    fmul s0, s0, s1
    fcvt d0, s0
    ldr d1, [x19, #P_POS+8*\i]
    fadd d1, d1, d0
    str d1, [x19, #P_POS+8*\i]
.endr
    fmov d0, #8.0
    bl c_life
    add w0, w0, #4
    str w0, [x19, #P_LIFE]
    IFT SOUL, 1f
    IFT SCULK_SOUL, 1f
    FLAGON F_FREE
    BSET P_CURVE, C_FLAME
    BSET P_LIGHT, L_AGE
    cmp w21, #T_SMALL_FLAME
    b.ne made
    fmov s0, #0.5
    bl c_scale
    b made
1:  fmov s0, #1.5
    bl c_scale
    BSET P_BEH, B_ANIM
    FLAGON F_SET
    cmp w21, #T_SCULK_SOUL
    b.ne made
    BSET P_LIGHT, L_BLOCK15
    b made

k_lava:
    bl c_moving0
    FSETK P_GRAV, 0.75
    FSETK P_FRIC, 0.999
    KW 0, 0.8
    bl c_velmul
    RAB 0.4, 0.05
    fcvt d0, s0
    str d0, [x19, #P_VEL+8]
    SIZERAB 2.0, 0.2
    fmov d0, #16.0
    bl c_life
    str w0, [x19, #P_LIFE]
    BSET P_CURVE, C_LAVA
    BSET P_LIGHT, L_BLOCK15
    BSET P_BEH, B_LAVA
    b made

; DripParticle. A row per type: type, fluid, stage, next type or 255, sound 0..3, colour
.set DS_HANG, 0
.set DS_COOL, 1
.set DS_FALL, 2
.set DS_FALLLAND, 3
.set DS_LAND, 4
.section __TEXT,__const
.p2align 2
drips:
.macro DRIP id, fluid, stage, next, sound, r, g, b
    .byte T_\id, \fluid, \stage, \next, \sound, 0, 0, 0
    .single \r, \g, \b
.endm
    DRIP DRIPPING_WATER, 1, DS_HANG, T_FALLING_WATER, 0, 0.2, 0.3, 1.0
    DRIP FALLING_WATER, 1, DS_FALLLAND, T_SPLASH, 0, 0.2, 0.3, 1.0
    DRIP DRIPPING_LAVA, 2, DS_COOL, T_FALLING_LAVA, 0, 1.0, 1.0, 1.0
    DRIP FALLING_LAVA, 2, DS_FALLLAND, T_LANDING_LAVA, 0, 1.0, 0.2857143, 0.083333336
    DRIP LANDING_LAVA, 2, DS_LAND, 255, 0, 1.0, 0.2857143, 0.083333336
    DRIP DRIPPING_HONEY, 0, DS_HANG, T_FALLING_HONEY, 0, 0.622, 0.508, 0.082
    DRIP FALLING_HONEY, 0, DS_FALLLAND, T_LANDING_HONEY, 1, 0.582, 0.448, 0.082
    DRIP LANDING_HONEY, 0, DS_LAND, 255, 0, 0.522, 0.408, 0.082
    DRIP FALLING_NECTAR, 0, DS_FALL, 255, 0, 0.92, 0.782, 0.72
    DRIP FALLING_SPORE_BLOSSOM, 0, DS_FALL, 255, 0, 0.32, 0.5, 0.22
    DRIP DRIPPING_OBSIDIAN_TEAR, 0, DS_HANG, T_FALLING_OBSIDIAN_TEAR, 0, 0.51171875, 0.03125, 0.890625
    DRIP FALLING_OBSIDIAN_TEAR, 0, DS_FALLLAND, T_LANDING_OBSIDIAN_TEAR, 0, 0.51171875, 0.03125, 0.890625
    DRIP LANDING_OBSIDIAN_TEAR, 0, DS_LAND, 255, 0, 0.51171875, 0.03125, 0.890625
    DRIP DRIPPING_DRIPSTONE_WATER, 1, DS_HANG, T_FALLING_DRIPSTONE_WATER, 0, 0.2, 0.3, 1.0
    DRIP FALLING_DRIPSTONE_WATER, 1, DS_FALLLAND, T_SPLASH, 2, 0.2, 0.3, 1.0
    DRIP DRIPPING_DRIPSTONE_LAVA, 2, DS_COOL, T_FALLING_DRIPSTONE_LAVA, 0, 1.0, 1.0, 1.0
    DRIP FALLING_DRIPSTONE_LAVA, 2, DS_FALLLAND, T_LANDING_LAVA, 3, 1.0, 0.2857143, 0.083333336
.text
k_drip:
    bl sprite_any
    mov w24, w0
    bl c_at
    str w24, [x19, #P_SPR]
    KS s0, 0.01
    fmov s1, s0
    bl c_set_size
    ADR x23, drips
1:  ldrb w9, [x23]
    cmp w9, w21
    b.eq 2f
    add x23, x23, #20
    b 1b
2:  ldr w9, [x23, #1]               ; fluid, stage, next, sound: P_X
    str w9, [x19, #P_X]
    ldr d0, [x23, #8]
    ldr s1, [x23, #16]
    str d0, [x19, #P_RGBA]
    str s1, [x19, #P_RGBA+8]
    BSET P_BEH, B_DRIP
    KS s4, 0.06
    str s4, [x19, #P_GRAV]
    ldrb w24, [x23, #2]
    cmp w24, #DS_COOL
    b.hi 3f
    KS s0, 0.02
    fmul s4, s4, s0
    str s4, [x19, #P_GRAV]
    mov w9, #40
    str w9, [x19, #P_LIFE]
    b 5f
3:  cmp w24, #DS_FALL
    b.eq 5f
    fmov d0, #16.0
    mov x9, #64
    scvtf d1, x9
    cmp w24, #DS_FALLLAND
    fcsel d0, d1, d0, eq
    bl c_life
    str w0, [x19, #P_LIFE]
5:  IFT FALLING_HONEY, 1f
    IFT FALLING_OBSIDIAN_TEAR, 1f
    IFT DRIPPING_HONEY, 2f
    IFT DRIPPING_OBSIDIAN_TEAR, 2f
    IFT LANDING_HONEY, 3f
    IFT LANDING_OBSIDIAN_TEAR, 4f
    IFT FALLING_NECTAR, 6f
    IFT FALLING_SPORE_BLOSSOM, 7f
    b 8f
1:  FSETK P_GRAV, 0.01
    b 8f
2:  FMULK P_GRAV, 0.01
    mov w9, #100
    str w9, [x19, #P_LIFE]
    b 8f
3:  KD d0, 128.0
    b 41f
4:  fmov d0, #28.0
41: bl c_elife
    str w0, [x19, #P_LIFE]
    b 8f
6:  fmov d0, #16.0
    bl c_elife
    str w0, [x19, #P_LIFE]
    FSETK P_GRAV, 0.007
    b 8f
7:  bl rf
    KS s1, 0.9
    KS s2, 0.1
    fsub s1, s1, s2
    fmul s0, s0, s1
    fadd s0, s0, s2
    KS s1, 64.0
    fdiv s0, s1, s0
    fcvtzs w0, s0
    str w0, [x19, #P_LIFE]
    FSETK P_GRAV, 0.005
8:  ldrb w9, [x23, #1]
    cmp w9, #2
    b.eq 1f
    IFT DRIPPING_OBSIDIAN_TEAR, 1f
    IFT FALLING_OBSIDIAN_TEAR, 1f
    IFT LANDING_OBSIDIAN_TEAR, 1f
    b made
1:  BSET P_LIGHT, L_BLOCK15
    b made

; WaterDropParticle and SplashParticle; the first part is WakeParticle's too
c_drop:
    str x30, [sp, #-16]!
    bl c_moving0
    KW 0, 0.3
    bl c_velmul
    RAB 0.2, 0.1
    fcvt d0, s0
    str d0, [x19, #P_VEL+8]
    KS s0, 0.01
    fmov s1, s0
    bl c_set_size
    fmov d0, #8.0
    bl c_life
    str w0, [x19, #P_LIFE]
    ldr x30, [sp], #16
    ret
k_rain:
    bl c_drop
    FSETK P_GRAV, 0.06
    BSET P_BEH, B_DROP
    cmp w21, #T_SPLASH
    b.ne made
    FSETK P_GRAV, 0.04
    fcmp d12, #0.0
    b.ne made
    fcmp d11, #0.0
    b.ne 1f
    fcmp d13, #0.0
    b.eq made
1:  KD d12, 0.1
    bl c_velv
    b made
k_wake:
    bl c_drop
    bl c_velv
    BSET P_BEH, B_WAKE
    FLAGON F_SET
    b made

k_bubble:
    bl c_at
    KS s0, 0.02
    fmov s1, s0
    bl c_set_size
    SIZERAB 0.6, 0.2
    KW 2, 0.2
    fmul d14, d11, d2
    fmul d15, d12, d2
    fmul d4, d13, d2
    RSIGN 0.02
    fadd d14, d14, d0
    RSIGN 0.02
    fadd d15, d15, d0
    RSIGN 0.02
    fadd d4, d4, d0
    stp d14, d15, [x19, #P_VEL]
    str d4, [x19, #P_VEL+16]
    IFT BUBBLE_COLUMN_UP, 1f
    fmov d0, #8.0
    bl c_life
    str w0, [x19, #P_LIFE]
    BSET P_BEH, B_BUBBLE
    b made
1:  fmov s0, #-0.125
    str s0, [x19, #P_GRAV]
    FSETK P_FRIC, 0.85
    KD d0, 40.0
    bl c_life
    str w0, [x19, #P_LIFE]
    ldr s0, [x20, #PO_SCALE]
    str s0, [x19, #P_X]
    BSET P_BEH, B_COLUMN
    b made

; X: f64 lowest, highest, last y; f32 first size
k_sulfur:
    bl c_at
    FSETK P_GRAV, -0.04
    FSETK P_FRIC, 0.85
    KS s0, 0.02
    fmov s1, s0
    bl c_set_size
    KW 2, 0.2
    fmul d14, d11, d2
    fmul d15, d12, d2
    RSIGN 0.02
    fadd d14, d14, d0
    str d14, [x19, #P_VEL]
    RSIGN 0.02
    fadd d15, d15, d0
    str d15, [x19, #P_VEL+16]
    RAB 0.02, 0.02
    str s0, [x19, #P_SIZE]
    str s0, [x19, #P_X+24]
    mov w9, #0x7fffffff
    str w9, [x19, #P_LIFE]
    fmov d0, #4.0
    fadd d0, d9, d0
    fmov d1, #1.0
    fsub d0, d0, d1
    stp d9, d0, [x19, #P_X]
    str d9, [x19, #P_X+16]
    BSET P_BEH, B_SULFUR
    b made

k_pop:
    bl c_at
    mov w9, #4
    str w9, [x19, #P_LIFE]
    FSETK P_GRAV, 0.008
    bl c_velv
    BSET P_BEH, B_POP
    FLAGON F_SET
    b made

; X: f32 angle, radius
k_current:
    bl c_at
    bl rf
    KS s1, 60.0
    fmul s0, s0, s1
    fcvtzs w0, s0
    add w0, w0, #30
    str w0, [x19, #P_LIFE]
    FLAGOFF F_PHYS
    KD d0, -0.05
    str d0, [x19, #P_VEL+8]
    KS s0, 0.02
    fmov s1, s0
    bl c_set_size
    SIZERAB 0.6, 0.2
    FSETK P_GRAV, 0.002
    ldr s0, [x20, #PO_SCALE]
    str s0, [x19, #P_X+4]
    BSET P_BEH, B_CURRENT
    b made

; SuspendedParticle: the provider draws the motion, then the sprite
k_suspended:
    fmov d0, #0.125
    fsub d9, d9, d0
    movi d11, #0
    movi d13, #0
    IFT CRIMSON_SPORE, 1f
    IFT WARPED_SPORE, 2f
    KW 12, -0.8
    b 3f
1:  bl eg
    KW 1, 1.0e-6
    fmul d11, d0, d1
    bl eg
    KW 1, 1.0e-4
    fmul d12, d0, d1
    bl eg
    KW 1, 1.0e-6
    fmul d13, d0, d1
    b 3f
2:  bl ef
    fcvt d0, s0
    KD d1, -1.9
    fmul d12, d0, d1
    bl ef
    fcvt d0, s0
    fmul d12, d12, d0
    KD d1, 0.1
    fmul d12, d12, d1
3:  bl sprite_any
    mov w24, w0
    IFT UNDERWATER, 4f
    bl c_movingv
    b 5f
4:  bl c_at
5:  KS s0, 0.01
    fmov s1, s0
    bl c_set_size
    bl rf
    KS s1, 0.6
    fmul s0, s0, s1
    KS s2, 0.2
    cmp w21, #T_UNDERWATER
    fcsel s1, s2, s1, eq
    fadd s0, s0, s1
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    fmov d0, #16.0
    bl c_life
    str w0, [x19, #P_LIFE]
    FLAGOFF F_PHYS
    fmov s0, #1.0
    str s0, [x19, #P_FRIC]
    str w24, [x19, #P_SPR]
    IFT UNDERWATER, 1f
    IFT CRIMSON_SPORE, 2f
    IFT WARPED_SPORE, 3f
    mov w0, #501
    bl eb
    add w0, w0, #500
    str w0, [x19, #P_LIFE]
    FSETK P_GRAV, 0.01
    COLOR 0.32, 0.5, 0.22
    b made
1:  COLOR 0.4, 0.4, 0.7
    b made
2:  COLOR 0.9, 0.4, 0.5
    b made
3:  COLOR 0.1, 0.1, 0.3
    KS s0, 0.001
    fmov s1, s0
    bl c_set_size
    b made

; X: f64[3] where it was made
k_portal:
    bl c_at
    bl c_velv
    RAB 0.2, 0.5
    KS s1, 0.1
    fmul s0, s1, s0
    str s0, [x19, #P_SIZE]
    RAB 0.6, 0.4
    KS s1, 0.9
    fmul s1, s0, s1
    KS s2, 0.3
    fmul s2, s0, s2
    stp s1, s2, [x19, #P_RGBA]
    str s0, [x19, #P_RGBA+8]
    bl rf
    fmov s1, #10.0
    fmul s0, s0, s1
    fcvtzs w0, s0
    add w0, w0, #40
    str w0, [x19, #P_LIFE]
    FLAGON F_FREE
    BSET P_LIGHT, L_AGE4
    IFT REVERSE_PORTAL, 1f
    BSET P_CURVE, C_PORTAL
    BSET P_BEH, B_PORTAL
    stp d8, d9, [x19, #P_X]
    str d10, [x19, #P_X+16]
    b made
1:  fmov s0, #1.5
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    bl rf
    fadd s0, s0, s0
    fcvtzs w0, s0
    add w0, w0, #60
    str w0, [x19, #P_LIFE]
    BSET P_CURVE, C_REVERSE
    BSET P_BEH, B_REVERSE
    b made

; Puts the particle, its last place too, at p + v; X = p. For what flies back to where it was asked for
c_fromfar:
    mov x28, x30
    stp d8, d9, [x19, #P_X]
    str d10, [x19, #P_X+16]
    fadd d0, d8, d11
    fadd d1, d9, d12
    fadd d2, d10, d13
    stp d0, d1, [x19, #P_POS]
    str d2, [x19, #P_POS+16]
    stp d0, d1, [x19, #P_PREV]
    str d2, [x19, #P_PREV+16]
    ret x28
; FlyTowardsPositionParticle
k_enchant:
    bl c_at
    bl c_velv
    bl c_fromfar
    bl set_bb
    RAB 0.5, 0.2
    KS s1, 0.1
    fmul s0, s1, s0
    str s0, [x19, #P_SIZE]
    RAB 0.6, 0.4
    KS s1, 0.9
    fmul s1, s1, s0
    stp s1, s1, [x19, #P_RGBA]
    str s0, [x19, #P_RGBA+8]
    bl rf
    fmov s1, #10.0
    fmul s0, s0, s1
    fcvtzs w0, s0
    add w0, w0, #30
    str w0, [x19, #P_LIFE]
    FLAGOFF F_PHYS
    FLAGON F_FREE
    BSET P_BEH, B_FLY
    IFT VAULT_CONNECTION, 1f
    BSET P_LIGHT, L_AGE4
    b made
1:  BSET P_LIGHT, L_BLOCK15
    str wzr, [x19, #P_RGBA+12]
    fmov s0, #1.5
    bl c_scale
    b made

k_crit:
    cmp w21, #T_DAMAGE_INDICATOR
    b.ne 1f
    fmov d0, #1.0
    fadd d12, d12, d0
1:  bl c_moving0
    FSETK P_FRIC, 0.7
    fmov s0, #0.5
    str s0, [x19, #P_GRAV]
    KD d0, 0.4
    fmul d11, d11, d0
    fmul d12, d12, d0
    fmul d13, d13, d0
    KW 0, 0.1
    bl c_velmadd
    RAB 0.3, 0.6
    bl c_grey
    fmov s0, #0.75
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    bl rf
    fcvt d0, s0
    KD d1, 0.8
    fmul d0, d0, d1
    KD d1, 0.6
    fadd d0, d0, d1
    fmov d1, #6.0
    fdiv d0, d1, d0
    fcvtzs w0, d0
    cmp w0, #1
    csinc w0, w0, wzr, gt
    str w0, [x19, #P_LIFE]
    FLAGOFF F_PHYS
    FLAGON F_PRETICK
    BSET P_CURVE, C_GROW
    BSET P_BEH, B_CRIT
    b made

k_heart:
    cmp w21, #T_ANGRY_VILLAGER
    b.ne 1f
    fmov d0, #0.5
    fadd d9, d9, d0
1:  bl c_moving0
    FSETK P_FRIC, 0.86
    KW 0, 0.01
    bl c_velmul
    KD d0, 0.1
    mov w24, #16
1:  ldr d1, [x19, #P_VEL+8]         ; shared with notes: they rise by d0 and live w24 ticks
    fadd d1, d1, d0
    str d1, [x19, #P_VEL+8]
    str w24, [x19, #P_LIFE]
    FMULK P_SIZE, 1.5
    BSET P_CURVE, C_GROW
    FLAGON F_SPEEDUP
    IFT NOTE, made
    FLAGOFF F_PHYS
    b made
k_note:
    bl c_moving0
    FSETK P_FRIC, 0.66
    KW 0, 0.01
    bl c_velmul
    fcvt s14, d11
    KS s15, 0.0
    bl 5f
    str s0, [x19, #P_RGBA]
    KS s15, 0.33333334
    bl 5f
    str s0, [x19, #P_RGBA+4]
    KS s15, 0.6666667
    bl 5f
    str s0, [x19, #P_RGBA+8]
    KD d0, 0.2
    mov w24, #6
    b 1b
5:  mov x28, x30                    ; one channel of the note's colour
    fadd s0, s14, s15
    KS s1, 6.2831853071795864769
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    KS s1, 0.65
    fmul s0, s0, s1
    KS s1, 0.35
    fadd s0, s0, s1
    fmov s1, wzr
    fmaxnm s0, s0, s1
    ret x28

; SuspendedTownParticle
k_town:
    bl sprite_any
    mov w24, w0
    bl c_movingv
    str w24, [x19, #P_SPR]
    RAB 0.1, 0.2
    bl c_grey
    KS s0, 0.02
    fmov s1, s0
    bl c_set_size
    SIZERAB 0.6, 0.5
    KW 0, 0.02
    bl c_velmul
    fmov d0, #20.0
    bl c_life
    str w0, [x19, #P_LIFE]
    FLAGON F_FREE
    BSET P_BEH, B_TOWN
    IFT MYCELIUM, made
    IFT DOLPHIN, 1f
    fmov s0, #1.0
    bl c_grey
    cmp w21, #T_COMPOSTER
    b.ne made
    mov w0, #5
    bl lb
    add w0, w0, #3
    str w0, [x19, #P_LIFE]
    b made
1:  COLOR 0.3, 0.5, 1.0
    bl ef
    KS s1, 0.7
    fmul s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0
    str s0, [x19, #P_RGBA+12]
    ldr w9, [x19, #P_LIFE]
    add w9, w9, w9, lsr #31
    asr w9, w9, #1
    str w9, [x19, #P_LIFE]
    b made

; X: f32 turn per tick
k_freezing:
    bl c_movingv
.irp i, 0, 1, 2
    RSIGN 0.01
    .if \i == 1
    fmov d1, #0.25
    fmul d0, d0, d1
    .endif
    str d0, [x19, #P_VEL+8*\i]
.endr
    fmov s0, #0.125
    str s0, [x19, #P_GRAV]
    fmov s0, #1.0
    str s0, [x19, #P_FRIC]
    FMULK P_SIZE, 0.80999994
    KD d0, 32.0
    bl c_life
    KS s1, 0.9
    scvtf s0, w0
    fmul s0, s0, s1
    fcvtzs w0, s0
    mov w9, #10
    cmp w0, w9
    csel w0, w0, w9, gt
    str w0, [x19, #P_LIFE]
    bl rf
    fmov s1, #0.5
    fsub s0, s0, s1
    KS s1, 0.1
    fmul s0, s0, s1
    str s0, [x19, #P_X]
    fmov s1, #5.0
    fmul s0, s0, s1
    str s0, [x19, #P_ROLL]
    BSET P_BEH, B_FREEZE
    b made                          ; which picks one sprite for good

; ExplodeParticle, SpitParticle, SnowflakeParticle
k_poof:
    bl c_at
    KS s0, -0.1
    KS s1, 0.9
    cmp w21, #T_SNOWFLAKE
    b.ne 1f
    KS s0, 0.225
    fmov s1, #1.0
1:  stp s0, s1, [x19, #P_GRAV]
    RSIGN 0.05
    fadd d14, d11, d0
    RSIGN 0.05
    fadd d15, d12, d0
    RSIGN 0.05
    fadd d0, d13, d0
    stp d14, d15, [x19, #P_VEL]
    str d0, [x19, #P_VEL+16]
    fmov s14, #1.0
    IFT SNOWFLAKE, 2f
    RAB 0.3, 0.7
    bl c_grey
    fmov s14, #6.0
2:  bl rf
    fmov s4, s0
    bl rf
    fmul s0, s4, s0
    fmul s0, s0, s14                ; times 6, or 1 for snow
    fmov s1, #1.0
    fadd s0, s0, s1
    KS s1, 0.1
    fmul s0, s1, s0
    str s0, [x19, #P_SIZE]
    fmov d0, #16.0
    bl c_life
    add w0, w0, #2
    str w0, [x19, #P_LIFE]
    BSET P_BEH, B_ANIM
    FLAGON F_SET
    IFT POOF, made
    IFT SPIT, 3f
    BSET P_BEH, B_SNOW
    COLOR 0.923, 0.964, 0.999
    b made
3:  fmov s0, #0.5
    str s0, [x19, #P_GRAV]
    b made

; HugeExplosionParticle, SonicBoomParticle
k_huge:
    bl c_moving0
    mov w0, #4
    bl rb
    add w0, w0, #6
    str w0, [x19, #P_LIFE]
    RAB 0.6, 0.4
    bl c_grey
    bl 5f
    fadd s0, s0, s0
    str s0, [x19, #P_SIZE]
    cmp w21, #T_SONIC_BOOM
    b.ne 6f
    mov w9, #16
    str w9, [x19, #P_LIFE]
    fmov s0, #1.5
    str s0, [x19, #P_SIZE]
6:  BSET P_LIGHT, L_FULL
    BSET P_BEH, B_HUGE
    FLAGON F_SET
    b made
5:  fcvt s0, d11                    ; 1 - v.x * 0.5
    fmov s1, #0.5
    fmul s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0
    ret
k_sweep:
    bl c_moving0
    mov w9, #4
    str w9, [x19, #P_LIFE]
    RAB 0.6, 0.4
    bl c_grey
    bl 5b
    str s0, [x19, #P_SIZE]
    b 6b
k_gust:
    bl c_at
    mov w0, #4
    bl rb
    add w0, w0, #12
    str w0, [x19, #P_LIFE]
    fmov s0, #1.0
    str s0, [x19, #P_SIZE]
    fmov s1, s0
    bl c_set_size
    cmp w21, #T_SMALL_GUST
    b.ne 6b
    KS s0, 0.15
    bl c_scale
    b 6b
k_seed:
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl c_base_moving
    mov w9, #8
    str w9, [x19, #P_LIFE]
    FLAGON F_HIDE
    BSET P_BEH, B_SEED
    b made
; X: f64 reach, i32 delay
k_gustseed:
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl c_base_moving
    fmov d0, #3.0
    fmov d1, #1.0
    mov w9, #7
    mov w10, #3
    cmp w21, #T_GUST_EMITTER_LARGE
    fcsel d0, d0, d1, eq
    csel w9, w9, w10, eq
    mov w10, #2
    csel w10, wzr, w10, eq
    str d0, [x19, #P_X]
    str w10, [x19, #P_X+8]
    str w9, [x19, #P_LIFE]
    FLAGON F_HIDE
    BSET P_BEH, B_GUSTSEED
    b made

k_campfire:
    bl c_at
    fmov s0, #3.0
    bl c_scale
    fmov s0, #0.25
    fmov s1, s0
    bl c_set_size
    mov w0, #50
    bl rb
    mov w9, #280
    mov w10, #80
    cmp w21, #T_CAMPFIRE_SIGNAL_SMOKE
    csel w9, w9, w10, eq
    add w0, w0, w9
    str w0, [x19, #P_LIFE]
    FSETK P_GRAV, 3.0e-6
    bl rf
    KS s1, 500.0
    fdiv s0, s0, s1
    fcvt d0, s0
    fadd d12, d12, d0
    bl c_velv
    KS s0, 0.95
    KS s1, 0.9
    cmp w21, #T_CAMPFIRE_SIGNAL_SMOKE
    fcsel s0, s0, s1, eq
    str s0, [x19, #P_RGBA+12]
    BSET P_BEH, B_CAMP
    b made

; DustParticle and DustColorTransitionParticle. X: f32[3] from, f32[3] to
k_dust:
    bl c_movingv
    FSETK P_FRIC, 0.96
    KW 0, 0.1
    bl c_velmul
    ldr s14, [x20, #PO_SCALE]
    fmov s0, #0.75
    fmul s0, s0, s14
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    bl rd
    KD d1, 0.8
    fmul d0, d0, d1
    KD d1, 0.2
    fadd d0, d0, d1
    fmov d1, #8.0
    fdiv d0, d1, d0
    fcvtzs w0, d0
    scvtf s0, w0
    fmul s0, s0, s14
    fmov s1, #1.0
    fmaxnm s0, s0, s1
    fcvtzs w0, s0
    str w0, [x19, #P_LIFE]
    RAB 0.4, 0.6
    fmov s15, s0
    add x23, x20, #PO_COLOR
    add x24, x19, #P_X
    mov w28, #0
1:  RAB 0.2, 0.8
    ldr s1, [x23, w28, uxtw #2]
    fmul s0, s0, s1
    fmul s0, s0, s15
    str s0, [x24, w28, uxtw #2]
    add w28, w28, #1
    cmp w28, #3
    b.eq 2f
    b.lo 1b
    cmp w28, #6
    b.lo 1b
    b 3f
2:  ldr d0, [x19, #P_X]
    ldr s1, [x19, #P_X+8]
    str d0, [x19, #P_RGBA]
    str s1, [x19, #P_RGBA+8]
    BSET P_BEH, B_ANIM
    cmp w21, #T_DUST
    b.eq 3f
    fmov v0.2s, #1.0                ; a transition is coloured when drawn
    str d0, [x19, #P_RGBA]
    str s0, [x19, #P_RGBA+8]
    add x23, x20, #PO_TO-12
    b 1b
3:  BSET P_CURVE, C_GROW
    FLAGON F_SET|F_SPEEDUP
    b made

k_charge:
    bl c_movingv
    FSETK P_FRIC, 0.96
    fmov s0, #1.5
    fmov s1, #1.0
    cmp w21, #T_SCULK_CHARGE
    fcsel s0, s0, s1, eq
    bl c_scale
    FLAGOFF F_PHYS
    FLAGON F_SET
    bl c_velv
    BSET P_LIGHT, L_BLOCK15
    BSET P_BEH, B_ANIM
    mov w0, #4
    mov w24, #6
    cmp w21, #T_SCULK_CHARGE
    b.ne 1f
    ldr s0, [x20, #PO_SCALE]
    stp s0, s0, [x19, #P_ROLL]
    mov w0, #12
    mov w24, #8
1:  bl eb
    add w0, w0, w24
    str w0, [x19, #P_LIFE]
    b made

; X: f64[3] target, f32 rot, last rot, pitch, last pitch
k_vibration:
    ldr w9, [x20, #PO_FLAGS]
    tbz w9, #2, k_fail
    bl c_blank
    FSETK P_SIZE, 0.3
    ldr w9, [x20, #PO_TICKS]
    str w9, [x19, #P_LIFE]
    FLAGOFF F_PHYS
    FLAGON F_SET
    BSET P_LIGHT, L_BLOCK15
    BSET P_BEH, B_VIB
    ldp d0, d1, [x20, #PO_TARGET]
    ldr d2, [x20, #PO_TARGET+16]
    stp d0, d1, [x19, #P_X]
    str d2, [x19, #P_X+16]
    bl vib_angles
    stp s0, s0, [x19, #P_X+24]
    stp s1, s1, [x19, #P_X+32]
    bl sprite_any                   ; the draw counts, the age then decides
    str w0, [x19, #P_SPR]
    b made
; s0 = rotation, s1 = pitch of the way from the target to the particle
vib_angles:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d14, d15, [sp, #16]
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    ldp d3, d4, [x19, #P_X]
    ldr d5, [x19, #P_X+16]
    fsub d14, d0, d3
    fsub d1, d1, d4
    fsub d15, d2, d5
    fmul d2, d14, d14
    fmul d3, d15, d15
    fadd d2, d2, d3
    fmov d0, d1
    fsqrt d1, d2
    bl _atan2
    str d0, [sp, #32]
    fmov d0, d14
    fmov d1, d15
    bl _atan2
    fcvt s0, d0
    ldr d1, [sp, #32]
    fcvt s1, d1
    ldp d14, d15, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; X: i32 delay
k_shriek:
    bl c_moving0
    FSETK P_SIZE, 0.85
    mov w9, #30
    str w9, [x19, #P_LIFE]
    KD d0, 0.1
    str xzr, [x19, #P_VEL]
    str d0, [x19, #P_VEL+8]
    str xzr, [x19, #P_VEL+16]
    BSET P_LIGHT, L_BLOCK15
    BSET P_CURVE, C_SHRIEK
    BSET P_BEH, B_SHRIEK
    ldr s0, [x20, #PO_SCALE]
    fcvtzs w9, s0
    str w9, [x19, #P_X]
    b made

; SparkParticle of a rocket's trail. X: f32[3] fade
c_spark:
    str x30, [sp, #-16]!
    bl c_at
    bl c_velv
    KS s0, 0.1
    KS s1, 0.91
    stp s0, s1, [x19, #P_GRAV]
    fmov s0, #0.75
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    mov w0, #12
    bl rb
    add w0, w0, #48
    str w0, [x19, #P_LIFE]
    FSETK P_RGBA+12, 0.99
    BSET P_LIGHT, L_FULL
    BSET P_BEH, B_SPARK
    FLAGON F_SET
    ldr x30, [sp], #16
    ret
k_firework:
    bl c_spark
    b made

; TotemParticle, EndRodParticle. X: f32[3] fade
k_totem:
    bl c_at
    bl c_velv
    fmov s0, #0.75
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    mov w0, #12
    bl rb
    add w0, w0, #60
    str w0, [x19, #P_LIFE]
    BSET P_LIGHT, L_FULL
    BSET P_BEH, B_SIMPLE
    FLAGON F_SET
    IFT END_ROD, 3f
    fmov s0, #1.25
    KS s1, 0.6
    stp s0, s1, [x19, #P_GRAV]
    mov w0, #4
    bl rb
    KS s14, 0.6
    fmov s15, s14
    cbz w0, 1f
    KS s14, 0.1
    KS s15, 0.4
1:  bl rf
    KS s1, 0.2
    fmul s0, s0, s1
    fadd s4, s14, s0
    bl rf
    KS s1, 0.3
    fmul s0, s0, s1
    fadd s5, s15, s0
    bl rf
    KS s1, 0.2
    fmul s0, s0, s1
    stp s4, s5, [x19, #P_RGBA]
    str s0, [x19, #P_RGBA+8]
    b made
3:  KS s0, 0.0125
    KS s1, 0.91
    stp s0, s1, [x19, #P_GRAV]
    KS s3, 255.0
    KS s0, 242.0
    KS s1, 222.0
    KS s2, 201.0
    fdiv s0, s0, s3
    fdiv s1, s1, s3
    fdiv s2, s2, s3
    stp s0, s1, [x19, #P_X]
    str s2, [x19, #P_X+8]
    FLAGON F_FREE|F_FADE
    b made

; FallingLeavesParticle. X: f32 turn, spin; f64 flow x, flow z, swirl period
k_leaf:
    bl c_at
    bl rz
    KS s4, 30.0
    bl 5f
    str s4, [x19, #P_X]
    bl rz
    fmov s4, #5.0
    bl 5f
    str s4, [x19, #P_X+4]
    mov w9, #300
    str w9, [x19, #P_LIFE]
    KS s14, 0.07                    ; how fast it falls
    fmov s15, #2.0                  ; size
    KS s5, 0.021                    ; first speed
    fmov d6, #10.0                  ; wind
    cmp w21, #T_CHERRY_LEAVES
    b.ne 1f
    fmov s14, #0.25
    fmov s15, #1.0
    fmov s5, wzr
    fmov d6, #2.0
1:  KS s1, 1.2
    fmul s0, s14, s1
    KS s1, 0.0025
    fmul s0, s0, s1
    fmov s1, #1.0
    stp s0, s1, [x19, #P_GRAV]
    fcvt d0, s5
    fneg d0, d0
    str d0, [x19, #P_VEL+8]
    fmov d14, d6
    bl rz
    KS s0, 0.05
    KS s1, 0.075
    cmp w0, #0
    fcsel s0, s0, s1, ne
    fmul s0, s15, s0
    str s0, [x19, #P_SIZE]
    fmov s1, s0
    bl c_set_size
    bl rf
    KS s1, 60.0
    fmul s1, s0, s1
    KS s2, 3000.0
    fmul s2, s0, s2
    KS s3, 1000.0
    fadd s2, s3, s2
    fcvt d1, s1
    fcvt d2, s2
    KD d3, 0.017453292519943295
    fmul d15, d1, d3
    fmul d2, d2, d3
    str d2, [x19, #P_X+24]
    fmov d0, d15
    bl _cos
    fmul d0, d0, d14
    str d0, [x19, #P_X+8]
    fmov d0, d15
    bl _sin
    fmul d0, d0, d14
    str d0, [x19, #P_X+16]
    BSET P_BEH, B_LEAF
    cmp w21, #T_TINTED_LEAVES
    b.ne made
    ldr d0, [x20, #PO_COLOR]
    ldr s1, [x20, #PO_COLOR+8]
    str d0, [x19, #P_RGBA]
    str s1, [x19, #P_RGBA+8]
    b made
5:  fneg s0, s4                     ; s4 = radians of -s4 if w0, else s4
    cmp w0, #0
    fcsel s4, s0, s4, ne
    MOV32 w9, 0x3c8efa35            ; pi / 180
    fmov s0, w9
    fmul s4, s4, s0
    ret

; -> eq when d0-d2 is within 3 blocks of a player who looks through a spyglass
near_scope:
    ldr w9, [x22, #G_SCOPE]
    cbz w9, 1f
    ldp d3, d4, [x22, #G_EYE]
    ldr d5, [x22, #G_EYE+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    fmov d4, #9.0
    fcmp d3, d4
    b.hi 1f
    cmp xzr, xzr
    ret
1:  mov w9, #1
    cmp w9, #0
    ret

; SpellParticle. X: f32 alpha to come back to
k_spell:
    add x12, x22, #G_SRAND
    bl gd
    fmov d1, #0.5
    fsub d14, d1, d0
    add x12, x22, #G_SRAND
    bl gd
    fmov d1, #0.5
    fsub d2, d1, d0
    fmov d0, d14
    fmov d1, d12
    bl c_moving
    KS s0, -0.1
    KS s1, 0.96
    stp s0, s1, [x19, #P_GRAV]
    KW 0, 0.2
    bl c_velspell
    fmov s0, #0.75
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    fmov d0, #8.0
    bl c_life
    str w0, [x19, #P_LIFE]
    FLAGOFF F_PHYS
    FLAGON F_SPEEDUP|F_SET
    BSET P_BEH, B_SPELL
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl near_scope
    b.ne 1f
    str wzr, [x19, #P_RGBA+12]
1:  IFT WITCH, 2f
    IFT ENTITY_EFFECT, 3f
    IFT EFFECT, 4f
    IFT INSTANT_EFFECT, 4f
    b 5f
2:  bl ef
    fmov s1, #0.5
    fmul s0, s0, s1
    KS s1, 0.35
    fadd s0, s0, s1
    str s0, [x19, #P_RGBA]
    str wzr, [x19, #P_RGBA+4]
    str s0, [x19, #P_RGBA+8]
    b 5f
3:  ldr q0, [x20, #PO_COLOR]
    str q0, [x19, #P_RGBA]
    b 5f
4:  ldr d0, [x20, #PO_COLOR]
    ldr s1, [x20, #PO_COLOR+8]
    str d0, [x19, #P_RGBA]
    str s1, [x19, #P_RGBA+8]
    ldr s0, [x20, #PO_SCALE]
    bl c_power
5:  ldr s0, [x19, #P_RGBA+12]
    str s0, [x19, #P_X]
    b made

k_cloud:
    bl c_moving0
    FSETK P_FRIC, 0.96
    KW 0, 0.1
    bl c_velmadd
    bl rf
    KS s1, 0.3
    fmul s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0
    bl c_grey
    fmov s0, #1.875
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    bl rf
    fcvt d0, s0
    KD d1, 0.8
    fmul d0, d0, d1
    KD d1, 0.3
    fadd d0, d0, d1
    fmov d1, #8.0
    fdiv d0, d1, d0
    fcvtzs w0, d0
    fmov s1, #2.5
    bl c_lifescale
    FLAGOFF F_PHYS
    FLAGON F_SET
    BSET P_CURVE, C_GROW
    BSET P_BEH, B_CLOUD
    cmp w21, #T_SNEEZE
    b.ne made
    COLOR 0.22, 1.0, 0.53
    FSETK P_RGBA+12, 0.4
    b made

k_breath:
    bl c_at
    FSETK P_FRIC, 0.96
    bl c_velv
    bl rf
    KS s1, 0.8745098
    KS s2, 0.7176471
    fsub s1, s1, s2
    fmul s0, s0, s1
    fadd s0, s0, s2
    str s0, [x19, #P_RGBA]
    str wzr, [x19, #P_RGBA+4]
    bl rf
    KS s1, 0.9764706
    KS s2, 0.8235294
    fsub s1, s1, s2
    fmul s0, s0, s1
    fadd s0, s0, s2
    str s0, [x19, #P_RGBA+8]
    fmov s0, #0.75
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    fmov d0, #20.0
    bl c_life
    str w0, [x19, #P_LIFE]
    FLAGOFF F_PHYS
    FLAGON F_SET
    BSET P_CURVE, C_GROW
    BSET P_BEH, B_BREATH
    ldr s0, [x20, #PO_SCALE]
    bl c_power
    b made

; GlowParticle and its providers
k_glow:
    movi d0, #0
    movi d1, #0
    movi d2, #0
    cmp w21, #T_GLOW
    b.ne 1f
    bl ed
    fmov d1, #0.5
    fsub d14, d1, d0
    bl ed
    fmov d1, #0.5
    fsub d2, d1, d0
    fmov d0, d14
    fmov d1, d12
1:  bl c_moving
    FSETK P_FRIC, 0.96
    fmov s0, #0.75
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    FLAGOFF F_PHYS
    FLAGON F_SPEEDUP|F_SET
    BSET P_LIGHT, L_AGE
    BSET P_BEH, B_ANIM
    IFT ELECTRIC_SPARK, 2f
    IFT GLOW, 3f
    IFT SCRAPE, 5f
    COLOR 0.91, 0.55, 0.08
    cmp w21, #T_WAX_ON
    b.eq 11f
    COLOR 1.0, 0.9, 1.0
11: KD d0, 0.01
    fmov d1, #0.5
    fmul d11, d11, d0
    fmul d11, d11, d1
    fmul d12, d12, d0
    fmul d13, d13, d0
    fmul d13, d13, d1
12: bl c_velv
    mov w0, #30
    bl eb
    add w0, w0, #10
    str w0, [x19, #P_LIFE]
    b made
2:  COLOR 1.0, 0.9, 1.0
    fmov d0, #0.25
    fmul d11, d11, d0
    fmul d12, d12, d0
    fmul d13, d13, d0
    bl c_velv
    mov w0, #2
    bl eb
    add w0, w0, #2
    str w0, [x19, #P_LIFE]
    b made
3:  bl ez
    cbz w0, 31f
    COLOR 0.6, 1.0, 0.8
    b 32f
31: COLOR 0.08, 0.4, 0.4
32: KW 0, 0.2
    bl c_velspell
    bl ed
    KD d1, 0.8
    fmul d0, d0, d1
    KD d1, 0.2
    fadd d0, d0, d1
    fmov d1, #8.0
    fdiv d0, d1, d0
    fcvtzs w0, d0
    str w0, [x19, #P_LIFE]
    b made
5:  bl ez
    cbz w0, 51f
    COLOR 0.29, 0.58, 0.51
    b 52f
51: COLOR 0.43, 0.77, 0.62
52: KD d0, 0.01
    fmul d11, d11, d0
    fmul d12, d12, d0
    fmul d13, d13, d0
    b 12b

k_ink:
    bl c_at
    FSETK P_FRIC, 0.92
    fmov s0, #0.5
    str s0, [x19, #P_SIZE]
    stp wzr, wzr, [x19, #P_RGBA]
    str wzr, [x19, #P_RGBA+8]
    cmp w21, #T_GLOW_SQUID_INK
    b.ne 1f
    KS s3, 255.0
    KS s0, 51.0
    KS s1, 204.0
    KS s2, 153.0
    fdiv s0, s0, s3
    fdiv s1, s1, s3
    fdiv s2, s2, s3
    stp s0, s1, [x19, #P_RGBA]
    str s2, [x19, #P_RGBA+8]
1:  RAB 0.8, 0.2
    fmov s1, #6.0
    fdiv s0, s1, s0
    fcvtzs w0, s0
    str w0, [x19, #P_LIFE]
    FLAGOFF F_PHYS
    FLAGON F_SET
    bl c_velv
    BSET P_LIGHT, L_FULL
    BSET P_BEH, B_INK
    b made

; BreakingItemParticle
k_item:
    mov w24, #-1
    IFT ITEM, 1f
    IFT SULFUR_CUBE_GOO, 3f
    ADR x9, itemtile                ; slime ball, snowball, cobweb: one layer, but the draw is made
    ldrh w9, [x9, w21, uxtw #1]
    cbz w9, 4f
    sub w24, w9, #1
    orr w24, w24, #SPR_TILE
    mov w0, #1
    bl eb
    b 4f
1:  ldr w0, [x20, #PO_NLAYER]
    cbz w0, 4f
    bl eb
    add x9, x20, #PO_LAYER
    ldrh w24, [x9, w0, uxtw #1]
    orr w24, w24, #SPR_TILE
    b 4f
3:  ADR x9, sets
    add x9, x9, w21, uxtw #2
    ldrh w10, [x9, #2]
    cbz w10, 4f
    ldrh w10, [x9]
    ADR x9, setspr
    ldrh w24, [x9, w10, uxtw #1]
4:  bl c_moving0
    str w24, [x19, #P_SPR]
    bl c_crumb
    ldp s0, s1, [x20, #PO_COLOR]    ; a tint counts only when all of it is within 0..1
    ldr s2, [x20, #PO_COLOR+8]
    fmov s3, #1.0
.irp r, s0, s1, s2
    fcmp \r, #0.0
    b.lt 5f
    fcmp \r, s3
    b.hi 5f
.endr
    stp s0, s1, [x19, #P_RGBA]
    str s2, [x19, #P_RGBA+8]
5:  cmp w21, #T_ITEM
    b.ne made
    KW 0, 0.1
    bl c_velmadd
    b made

k_flash:
    bl c_at
    mov w9, #4
    str w9, [x19, #P_LIFE]
    ldr q0, [x20, #PO_COLOR]
    str q0, [x19, #P_RGBA]
    BSET P_CURVE, C_FLASH
    b made

k_firefly:
    bl ed
    fmov d1, #0.5
    fsub d14, d1, d0
    bl ez
    fneg d0, d12
    cmp w0, #0
    fcsel d15, d12, d0, ne
    bl ed
    fmov d1, #0.5
    fsub d13, d1, d0
    bl sprite_any
    mov w24, w0
    fmov d0, d14
    fmov d1, d15
    fmov d2, d13
    bl c_moving
    str w24, [x19, #P_SPR]
    FSETK P_FRIC, 0.96
    fmov s0, #0.75
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    KW 0, 0.8
    bl c_velmul
    mov w0, #101
    bl eb
    add w0, w0, #200
    str w0, [x19, #P_LIFE]
    fmov s0, #1.5
    bl c_scale
    str wzr, [x19, #P_RGBA+12]
    FLAGON F_SPEEDUP
    BSET P_LIGHT, L_FIREFLY
    BSET P_BEH, B_FIREFLY
    b made

k_trial:
    bl c_moving0
    KS s0, -0.1
    KS s1, 0.96
    stp s0, s1, [x19, #P_GRAV]
    ldp d0, d1, [x19, #P_VEL]
    ldr d2, [x19, #P_VEL+16]
    movi d3, #0
    KD d4, 0.9
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d3
    fadd d0, d0, d11
    fadd d1, d1, d12
    fadd d2, d2, d13
    stp d0, d1, [x19, #P_VEL]
    str d2, [x19, #P_VEL+16]
    fmov s0, #1.125                 ; 0.75 * 1.5
    ldr s1, [x19, #P_SIZE]
    fmul s1, s1, s0
    str s1, [x19, #P_SIZE]
    RAB 0.5, 0.5
    fmov s1, #8.0
    fdiv s0, s1, s0
    fmov s1, #1.5
    fmul s0, s0, s1
    fcvtzs w0, s0
    cmp w0, #1
    csinc w0, w0, wzr, gt
    str w0, [x19, #P_LIFE]
    BSET P_LIGHT, L_BLOCK15
    BSET P_CURVE, C_GROW
    BSET P_BEH, B_ANIM
    FLAGON F_SPEEDUP|F_SET
    b made

; FlyStraightTowardsParticle. X: f64[3] where it was asked for
k_ominous:
    bl sprite_any
    mov w24, w0
    bl c_at
    str w24, [x19, #P_SPR]
    bl c_velv
    bl c_fromfar
    RAB 0.5, 0.2
    KS s1, 0.1
    fmul s0, s1, s0
    str s0, [x19, #P_SIZE]
    FLAGOFF F_PHYS
    FLAGON F_FREE
    bl rf
    fmov s1, #5.0
    fmul s0, s0, s1
    fcvtzs w0, s0
    add w0, w0, #25
    str w0, [x19, #P_LIFE]
    BSET P_LIGHT, L_BLOCK15
    BSET P_BEH, B_STRAIGHT
    bl lf
    fadd s0, s0, s0
    fmov s1, #3.0
    fadd s0, s0, s1
    bl c_scale
    b made

k_growth:
    bl c_movingv
    bl c_velv
    KD d0, 0.03
    fneg d1, d0
    cmp w21, #T_RESET_MOB_GROWTH
    fcsel d0, d0, d1, eq
    fadd d0, d12, d0
    str d0, [x19, #P_VEL+8]
    SIZERAB 0.6, 0.5
    mov w9, #8
    str w9, [x19, #P_LIFE]
    b made

k_marker:
    ldr w9, [x20, #PO_FLAGS]
    tbz w9, #0, k_fail
    bl c_at
    ldr w9, [x20, #PO_TILE]
    orr w9, w9, #SPR_TILE
    str w9, [x19, #P_SPR]
    mov w9, #80
    str w9, [x19, #P_LIFE]
    FLAGOFF F_PHYS
    fmov s0, #0.5
    str s0, [x19, #P_SIZE]
    b made

; TrailParticle. X: f64[3] target
k_trail:
    ldr w9, [x20, #PO_FLAGS]
    tbz w9, #2, k_fail
    bl c_movingv
    fmov s14, #0.25
    fmov s15, #0.875
    bl rf
    fmul s0, s0, s14
    fadd s4, s15, s0
    bl rf
    fmul s0, s0, s14
    fadd s5, s15, s0
    bl rf
    fmul s0, s0, s14
    fadd s6, s15, s0
    KS s3, 255.0
    mov w10, #255
.macro TRAILC s, off
    ldr s0, [x20, #PO_COLOR+\off]
    fmul s0, s0, s3
    fcvtas w9, s0
    scvtf s0, w9
    fmul s0, s0, \s
    fcvtzs w9, s0
    bic w9, w9, w9, asr #31
    cmp w9, w10
    csel w9, w9, w10, lt
    scvtf s0, w9
    fdiv s0, s0, s3
    str s0, [x19, #P_RGBA+\off]
.endm
    TRAILC s4, 0
    TRAILC s5, 4
    TRAILC s6, 8
    FSETK P_SIZE, 0.26
    ldr w9, [x20, #PO_TICKS]
    str w9, [x19, #P_LIFE]
    ldp d0, d1, [x20, #PO_TARGET]
    ldr d2, [x20, #PO_TARGET+16]
    stp d0, d1, [x19, #P_X]
    str d2, [x19, #P_X+16]
    FLAGOFF F_PHYS
    FLAGON F_FREE
    BSET P_LIGHT, L_FULL
    BSET P_BEH, B_TRAIL
    b made

; ---------------------------------------------------------------- movement
; x19 = the particle, x22 = pg. d8-d15, x20, x21, x23, x24 are free for a behaviour; the loop keeps x25-x28.

; w0 = state of the block the particle is in, w1-w3 = that block. eq when it is air (state 0)
at_block:
    str x30, [sp, #-32]!
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    ldr x0, [x22, #G_LVL]
    bl _lvl_get
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    ldr x30, [sp], #32
    cmp w0, #0
    ret
; the same -> w0 = fluid there: 0, 1 water, 2 lava; w4 = its ST_FLEVEL
at_fluid:
    str x30, [sp, #-16]!
    bl at_block
    mov w4, #0
    b.eq 1f
    STATEREC 9, 0, 10
    ldrb w0, [x9, #ST_FLUID]
    ldrb w4, [x9, #ST_FLEVEL]
1:  ldr x30, [sp], #16
    ret
; w0 state, w1-w3 block -> d0 = FluidState.getHeight, w0 = fluid
fluid_height:
    movi d0, #0
    cbz w0, 9f
    STATEREC 9, 0, 10
    ldrb w0, [x9, #ST_FLUID]
    cbz w0, 9f
    ldrb w10, [x9, #ST_FLEVEL]
    and w10, w10, #127
    stp x30, x0, [sp, #-32]!
    str w10, [sp, #16]
    add w2, w2, #1
    ldr x0, [x22, #G_LVL]
    bl _lvl_get
    mov w1, #0
    cbz w0, 1f
    STATEREC 9, 0, 10
    ldrb w1, [x9, #ST_FLUID]
1:  ldr w10, [sp, #16]
    ldp x30, x0, [sp], #32
    fmov d0, #1.0
    cmp w1, w0
    b.eq 9f
    scvtf d0, w10
    fmov d1, #9.0
    fdiv d0, d0, d1
9:  ret

; the position out of the box
.macro FROMBOX
    ldp d16, d17, [x19, #P_BB]
    ldp d18, d19, [x19, #P_BB+16]
    ldr d20, [x19, #P_BB+40]
    fmov d21, #0.5
    fadd d16, d16, d19
    fmul d16, d16, d21
    fadd d18, d18, d20
    fmul d18, d18, d21
    stp d16, d17, [x19, #P_POS]
    str d18, [x19, #P_POS+16]
.endm
; box += d3, d4, d5
.macro SHIFTBOX
    ldp d16, d17, [x19, #P_BB]
    ldp d18, d19, [x19, #P_BB+16]
    ldp d20, d21, [x19, #P_BB+32]
    fadd d16, d16, d3
    fadd d17, d17, d4
    fadd d18, d18, d5
    fadd d19, d19, d3
    fadd d20, d20, d4
    fadd d21, d21, d5
    stp d16, d17, [x19, #P_BB]
    stp d18, d19, [x19, #P_BB+16]
    stp d20, d21, [x19, #P_BB+32]
.endm

; Particle.move by the velocity
t_movev:
    ldp d0, d1, [x19, #P_VEL]
    ldr d2, [x19, #P_VEL+16]
; Particle.move(d0-d2)
t_move:
    fmov d3, d0
    fmov d4, d1
    fmov d5, d2
    ldrh w9, [x19, #P_FLAGS]
    tbnz w9, #1, 8f                 ; F_FREE
    tbnz w9, #2, 9f                 ; F_STOP
    tbz w9, #0, 2f                  ; F_PHYS
    fmul d6, d0, d0
    fmul d7, d1, d1
    fadd d6, d6, d7
    fmul d7, d2, d2
    fadd d6, d6, d7
    fcmp d6, #0.0
    b.eq 2f
    mov w10, #10000
    scvtf d7, w10
    fcmp d6, d7
    b.pl 2f
    str x30, [sp, #-48]!
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    bl collide
    ldp d0, d1, [sp, #16]
    ldr d2, [sp, #32]
    ldr x30, [sp], #48
2:  fcmp d3, #0.0
    b.ne 3f
    fcmp d4, #0.0
    b.ne 3f
    fcmp d5, #0.0
    b.eq 4f
3:  SHIFTBOX
    FROMBOX
4:  ldrh w9, [x19, #P_FLAGS]
    KW 6, 1.0e-5
    fabs d7, d1
    fcmp d7, d6
    b.lt 5f
    fabs d7, d4
    fcmp d7, d6
    b.pl 5f
    orr w9, w9, #F_STOP
5:  and w9, w9, #~F_GROUND
    fcmp d1, d4
    b.eq 6f
    fcmp d1, #0.0
    b.pl 6f
    orr w9, w9, #F_GROUND
6:  strh w9, [x19, #P_FLAGS]
    fcmp d0, d3
    b.eq 7f
    str xzr, [x19, #P_VEL]
7:  fcmp d2, d5
    b.eq 9f
    str xzr, [x19, #P_VEL+16]
9:  ret
8:  SHIFTBOX
    FROMBOX
    ret

; d0-d2 = a move -> d3-d5 = what the blocks leave of it. No boxes in the way leave it as it is.
; Every shape that overlaps the swept box counts with all of its boxes. Shapes higher than their
; block, fences and walls, are found from the row below.
.set K_MOVE, 0
.set K_OUT, 24
.set K_SWEPT, 48                    ; min xyz, max xyz
.set K_LO, 96                       ; i32 x, y, z, then the last cell
.set K_REGS, 128
.set K_SIZE, 224
collide:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #K_SIZE
    stp x20, x21, [sp, #K_REGS]
    stp x23, x24, [sp, #K_REGS+16]
    stp x25, x26, [sp, #K_REGS+32]
    stp x27, x28, [sp, #K_REGS+48]
    stp d0, d1, [sp, #K_MOVE]
    str d2, [sp, #K_MOVE+16]
    ldp d16, d17, [x19, #P_BB]
    ldp d18, d19, [x19, #P_BB+16]
    ldp d20, d21, [x19, #P_BB+32]
    movi d7, #0
    fminnm d3, d0, d7
    fmaxnm d4, d0, d7
    fadd d16, d16, d3
    fadd d19, d19, d4
    fminnm d3, d1, d7
    fmaxnm d4, d1, d7
    fadd d17, d17, d3
    fadd d20, d20, d4
    fminnm d3, d2, d7
    fmaxnm d4, d2, d7
    fadd d18, d18, d3
    fadd d21, d21, d4
    stp d16, d17, [sp, #K_SWEPT]
    stp d18, d19, [sp, #K_SWEPT+16]
    stp d20, d21, [sp, #K_SWEPT+32]
    KD d7, 1.0e-7
    fsub d16, d16, d7
    fsub d17, d17, d7
    fsub d18, d18, d7
    fadd d19, d19, d7
    fadd d20, d20, d7
    fadd d21, d21, d7
    fcvtms w23, d16
    fcvtms w24, d17
    fcvtms w25, d18
    fcvtms w26, d19
    fcvtms w27, d20
    fcvtms w28, d21
    sub w24, w24, #1
    stp w23, w24, [sp, #K_LO]
    stp w25, w26, [sp, #K_LO+8]
    str w27, [sp, #K_LO+16]
    mov w20, #0                     ; boxes so far; w23 x, w24 y, w25 z, w28 last z
1:  ldr w23, [sp, #K_LO]
2:  ldr w25, [sp, #K_LO+8]
3:  ldr x0, [x22, #G_LVL]
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _lvl_get
    cbz w0, 5f
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    tbz w9, #0, 5f                  ; SF_COLLIDES
    tbz w9, #1, 4f                  ; SF_FULLCOLL
    ldr w10, [sp, #K_LO+4]
    cmp w24, w10
    b.eq 5f                         ; a cube below cannot reach up
4:  cmp w20, #NBOX-32
    b.hi 5f
    mov w1, w0
    ADR x21, boxbuf
    mov w9, #48
    umaddl x21, w20, w9, x21
    mov x0, x21
    mov w2, w23
    mov w3, w24
    mov w4, w25
    bl _block_boxes
    ldp d16, d17, [sp, #K_SWEPT]
    ldp d18, d19, [sp, #K_SWEPT+16]
    ldp d20, d21, [sp, #K_SWEPT+32]
    mov w9, w0
41: cbz w9, 5f
    sub w9, w9, #1
    ldp d24, d25, [x21], #16
    ldp d26, d27, [x21], #16
    ldp d28, d29, [x21], #16
    fcmp d16, d27
    b.pl 41b
    fcmp d19, d24
    b.le 41b
    fcmp d17, d28
    b.pl 41b
    fcmp d20, d25
    b.le 41b
    fcmp d18, d29
    b.pl 41b
    fcmp d21, d26
    b.le 41b
    add w20, w20, w0                ; the whole shape is in the way
5:  add w25, w25, #1
    cmp w25, w28
    b.le 3b
    add w23, w23, #1
    cmp w23, w26
    b.le 2b
    add w24, w24, #1
    cmp w24, w27
    b.le 1b
    ldp d3, d4, [sp, #K_MOVE]
    ldr d5, [sp, #K_MOVE+16]
    cbz w20, 9f
    add x0, sp, #K_OUT
    add x1, x19, #P_BB
    add x2, sp, #K_MOVE
    ADR x3, boxbuf
    mov w4, w20
    bl _phys_collide
    ldp d3, d4, [sp, #K_OUT]
    ldr d5, [sp, #K_OUT+16]
9:  ldp x20, x21, [sp, #K_REGS]
    ldp x23, x24, [sp, #K_REGS+16]
    ldp x25, x26, [sp, #K_REGS+32]
    ldp x27, x28, [sp, #K_REGS+48]
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret

; previous = position
.macro KEEPLAST
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    stp d0, d1, [x19, #P_PREV]
    str d2, [x19, #P_PREV+16]
.endm
; Particle.tick
t_base:
    KEEPLAST
    ldp w9, w10, [x19, #P_AGE]
    add w11, w9, #1
    str w11, [x19, #P_AGE]
    cmp w9, w10
    b.ge 9f
    str x30, [sp, #-16]!
    ldr s0, [x19, #P_GRAV]
    fcvt d0, s0
    KD d1, 0.04
    fmul d0, d1, d0
    ldr d1, [x19, #P_VEL+8]
    fsub d1, d1, d0
    str d1, [x19, #P_VEL+8]
    bl t_movev
    ldp d0, d1, [x19, #P_VEL]
    ldr d2, [x19, #P_VEL+16]
    ldrh w9, [x19, #P_FLAGS]
    tbz w9, #5, 1f                  ; F_SPEEDUP
    ldr d3, [x19, #P_POS+8]
    ldr d4, [x19, #P_PREV+8]
    fcmp d3, d4
    b.ne 1f
    KD d3, 1.1
    fmul d0, d0, d3
    fmul d2, d2, d3
1:  ldr s3, [x19, #P_FRIC]
    fcvt d3, s3
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    tbz w9, #4, 2f                  ; F_GROUND
    KW 3, 0.7
    fmul d0, d0, d3
    fmul d2, d2, d3
2:  stp d0, d1, [x19, #P_VEL]
    str d2, [x19, #P_VEL+16]
    ldr x30, [sp], #16
    ret
9:  FLAGON F_DEAD
    ret
; velocity *= d3
t_velmul3:
    ldp d0, d1, [x19, #P_VEL]
    ldr d2, [x19, #P_VEL+16]
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x19, #P_VEL]
    str d2, [x19, #P_VEL+16]
    ret
; velocity y -= gravity, unscaled
.macro FALL
    ldr s0, [x19, #P_GRAV]
    fcvt d0, s0
    ldr d1, [x19, #P_VEL+8]
    fsub d1, d1, d0
    str d1, [x19, #P_VEL+8]
.endm
; the ticks that count the age up, or the lifetime down, themselves; \dead when it is over
.macro AGEUP dead
    KEEPLAST
    ldp w9, w10, [x19, #P_AGE]
    add w11, w9, #1
    str w11, [x19, #P_AGE]
    cmp w9, w10
    b.ge \dead
.endm
.macro LIFEDOWN dead
    KEEPLAST
    ldr w9, [x19, #P_LIFE]
    sub w10, w9, #1
    str w10, [x19, #P_LIFE]
    cmp w9, #0
    b.le \dead
.endm

; w0 type at the particle with its velocity / at rest / with the velocity d3-d5
t_addv:
    ldp d3, d4, [x19, #P_VEL]
    ldr d5, [x19, #P_VEL+16]
    b t_add
t_add0:
    movi d3, #0
    movi d4, #0
    movi d5, #0
t_add:
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    mov x1, #0
    b _pt_add
; plays sound S_* w0 at the particle with volume s3, pitch 1
t_sound:
    ADR x9, sounds
    ldrh w0, [x9, w0, uxtw #1]
    cbz w0, 1f
    sub w0, w0, #1
    ldr x9, [x22, #G_SOUND]
    cbz x9, 1f
    mov w1, #CAT_BLOCKS
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    fmov s4, #1.0
    br x9
1:  ret

; ---------------------------------------------------------------- one tick of one particle
; x19 = the particle, x22 = pg. Ends at t_end; t_dead removes it.
tick1:
    str x30, [sp, #-32]!
    ldrb w9, [x19, #P_BEH]
    ADR x10, ticks
    ldr x9, [x10, x9, lsl #3]
    br x9
t_dead:
    FLAGON F_DEAD
t_end:
    ldr x30, [sp], #32
    ret
.section __DATA,__const
.p2align 3
ticks:
    .quad y_base, y_anim, y_snow, y_crit, y_spark, y_lava, y_drip, y_drop, y_bubble, y_sulfur
    .quad y_gas, y_cloudgas, y_erupt, y_plume, y_column, y_pop, y_current, y_town, y_portal, y_reverse
    .quad y_fly, y_shriek, y_vib, y_trail, y_huge, y_gustseed, y_seed, y_camp, y_simple, y_spell
    .quad y_cloud, y_leaf, y_dustfall, y_ink, y_firefly, y_wake, y_dustplume, y_straight, y_freeze, y_breath
.text

y_base:
    bl t_base
    b t_end
y_dustplume:
    FMULK P_GRAV, 0.88
    FMULK P_FRIC, 0.92
y_anim:
    bl t_base
    bl from_age
    b t_end
y_snow:
    bl t_base
    bl from_age
    ldp d0, d1, [x19, #P_VEL]
    ldr d2, [x19, #P_VEL+16]
    KW 3, 0.95
    KW 4, 0.9
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d3
    stp d0, d1, [x19, #P_VEL]
    str d2, [x19, #P_VEL+16]
    b t_end
y_crit:
    bl t_base
    FMULK P_RGBA+4, 0.96
    FMULK P_RGBA+8, 0.9
    b t_end

; past half its life: alpha runs down; with F_FADE the colour goes to P_X
half_fade:
    ldp w9, w10, [x19, #P_AGE]
    add w11, w10, w10, lsr #31
    asr w11, w11, #1
    cmp w9, w11
    b.le 1f
    scvtf s0, w9
    scvtf s1, w11
    fsub s0, s0, s1
    scvtf s1, w10
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0
    str s0, [x19, #P_RGBA+12]
    ldrh w9, [x19, #P_FLAGS]
    tbz w9, #12, 1f                 ; F_FADE
    KS s3, 0.2
.irp i, 0, 4, 8
    ldr s0, [x19, #P_RGBA+\i]
    ldr s1, [x19, #P_X+\i]
    fsub s1, s1, s0
    fmul s1, s1, s3
    fadd s0, s0, s1
    str s0, [x19, #P_RGBA+\i]
.endr
1:  ret
y_simple:
    bl t_base
    bl from_age
    bl half_fade
    b t_end
y_spark:
    bl t_base
    bl from_age
    bl half_fade
    ldrh w12, [x19, #P_FLAGS]
    tbz w12, #10, t_end             ; F_TRAIL
    ldp w9, w10, [x19, #P_AGE]
    add w11, w10, w10, lsr #31
    cmp w9, w11, asr #1
    b.ge t_end
    add w9, w9, w10
    tbnz w9, #0, t_end
    ; a still child, half burnt down already
    mov x0, x19
    and w1, w12, #F_TWINKLE|F_FADE
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    movi d3, #0
    movi d4, #0
    movi d5, #0
    add x2, x19, #P_RGBA
    add x3, x19, #P_X
    bl make_spark
    cbz x0, t_end
    ldr w9, [x0, #P_LIFE]
    lsr w9, w9, #1
    str w9, [x0, #P_AGE]
    b t_end

y_lava:
    bl t_base
    ldrh w9, [x19, #P_FLAGS]
    tbnz w9, #3, t_end
    bl rf
    ldp s1, s2, [x19, #P_AGE]
    scvtf s1, s1
    scvtf s2, s2
    fdiv s1, s1, s2
    fcmp s0, s1
    b.le t_end
    mov w0, #T_SMOKE
    bl t_addv
    b t_end

y_drip:
    KEEPLAST
    ldrb w20, [x19, #P_X+1]         ; stage
    ldr w9, [x19, #P_LIFE]
    cmp w20, #DS_COOL
    b.ne 1f
    fmov s0, #1.0
    mov w10, #56
    sub w10, w10, w9
    scvtf s1, w10
    fmov s2, #16.0
    fdiv s1, s2, s1
    mov w10, #48
    sub w10, w10, w9
    scvtf s2, w10
    fmov s3, #4.0
    fdiv s2, s3, s2
    stp s0, s1, [x19, #P_RGBA]
    str s2, [x19, #P_RGBA+8]
1:  sub w10, w9, #1
    str w10, [x19, #P_LIFE]
    cmp w9, #0
    b.gt 2f
    FLAGON F_DEAD
    cmp w20, #DS_COOL
    b.hi t_end
    ldrb w0, [x19, #P_X+2]
    bl t_addv
    b t_end
2:  FALL
    bl t_movev
    ldrh w9, [x19, #P_FLAGS]
    cmp w20, #DS_COOL
    b.hi 3f
    KD d3, 0.02
    bl t_velmul3
    b 5f
3:  tbz w9, #4, 5f                  ; F_GROUND
    cmp w20, #DS_LAND
    b.eq 5f
    FLAGON F_DEAD
    cmp w20, #DS_FALL
    b.eq t_end
    ldrb w0, [x19, #P_X+2]
    bl t_add0
    ldrb w20, [x19, #P_X+3]
    cbz w20, t_end
    RAB 0.7, 0.3
    fmov s3, s0
    mov w0, w20
    bl t_sound
    b t_end
5:  KW 3, 0.98
    bl t_velmul3
    ldrb w20, [x19, #P_X]
    cbz w20, t_end
    bl at_block
    b.eq t_end
    mov w21, w2
    bl fluid_height
    cmp w0, w20
    b.ne t_end
    scvtf d1, w21
    fadd d0, d1, d0
    ldr d1, [x19, #P_POS+8]
    fcmp d1, d0
    b.mi t_dead
    b t_end

y_drop:
    LIFEDOWN t_dead
    FALL
    bl t_movev
    KW 3, 0.98
    bl t_velmul3
    ldrh w9, [x19, #P_FLAGS]
    tbz w9, #4, 1f
    bl rf
    fmov s1, #0.5
    fcmp s0, s1
    b.pl 2f
    FLAGON F_DEAD
2:  KW 0, 0.7
    ldr d1, [x19, #P_VEL]
    ldr d2, [x19, #P_VEL+16]
    fmul d1, d1, d0
    fmul d2, d2, d0
    str d1, [x19, #P_VEL]
    str d2, [x19, #P_VEL+16]
1:  bl at_block
    b.eq t_end
    stp w0, w1, [sp, #8]
    stp w2, w3, [sp, #16]
    mov w20, w2
    scvtf d0, w1
    scvtf d1, w3
    ldr d2, [x19, #P_POS]
    ldr d3, [x19, #P_POS+16]
    fsub d8, d2, d0
    fsub d9, d3, d1
    bl top_of
    fmov d10, d0
    fmov d1, #1.0
    fcmp d0, d1
    b.ge 3f
    ldp w0, w1, [sp, #8]
    ldp w2, w3, [sp, #16]
    bl fluid_height
    fmaxnm d10, d10, d0
3:  fcmp d10, #0.0
    b.le t_end
    scvtf d0, w20
    fadd d0, d0, d10
    ldr d1, [x19, #P_POS+8]
    fcmp d1, d0
    b.mi t_dead
    b t_end
; _pt_top(w0 state, d0 x, d1 z in the block 0..1) -> d0 the height of its collision shape there, 0 for a state without, -inf
; beside its boxes
FN _pt_top
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    fmov d8, d0
    fmov d9, d1
    bl top_of
    ldp d8, d9, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; w0 state, d8, d9 = x and z in the block -> d0 = height of its collision shape there, -inf without
top_of:
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    movi d0, #0
    tbz w9, #0, 9f
    fmov d0, #1.0
    tbnz w9, #1, 9f
    str x30, [sp, #-16]!
    mov w1, w0
    ADR x0, boxbuf
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl _block_boxes
    MOV64 x9, 0xfff0000000000000
    fmov d0, x9
    ADR x9, boxbuf
1:  cbz w0, 8f
    sub w0, w0, #1
    ldp d1, d2, [x9], #16
    ldp d3, d4, [x9], #16
    ldp d5, d6, [x9], #16
    fcmp d8, d1
    b.mi 1b
    fcmp d8, d4
    b.pl 1b
    fcmp d9, d3
    b.mi 1b
    fcmp d9, d6
    b.pl 1b
    fmaxnm d0, d0, d5
    b 1b
8:  ldr x30, [sp], #16
9:  ret

y_bubble:
    LIFEDOWN t_dead
    KD d0, 0.002
    ldr d1, [x19, #P_VEL+8]
    fadd d1, d1, d0
    str d1, [x19, #P_VEL+8]
    bl t_movev
    KW 3, 0.85
    bl t_velmul3
    bl at_fluid
    cmp w0, #1
    b.ne t_dead
    b t_end

y_sulfur:
    bl t_base
    bl at_fluid
    cmp w0, #1
    ccmp w4, #8, #0, eq             ; a water source: amount 8, not falling
    b.ne 1f
    ldr d0, [x19, #P_POS+8]
    ldp d1, d2, [x19, #P_X+8]
    fcmp d0, d1
    b.ge 1f
    fcmp d0, d2
    b.hi 2f
1:  FLAGON F_DEAD
2:  bl 5f
    ldr d1, [x19, #P_VEL]
    fadd d8, d1, d0
    str d8, [x19, #P_VEL]
    bl 5f
    ldr d1, [x19, #P_VEL+16]
    fadd d2, d1, d0
    str d2, [x19, #P_VEL+16]
    fmov d0, d8
    movi d1, #0
    bl t_move
    ldr d0, [x19, #P_POS+8]
    str d0, [x19, #P_X+16]
    ldp d1, d2, [x19, #P_X]
    fsub d0, d0, d1
    fsub d2, d2, d1
    fdiv d0, d0, d2
    fcvt s0, d0
    ldr s1, [x19, #P_X+24]
    KS s2, 0.15
    fsub s2, s2, s1
    fmul s0, s0, s2
    fadd s0, s1, s0
    str s0, [x19, #P_SIZE]
    b t_end
5:  mov x21, x30                    ; randomHorizontalWiggling
    bl rf
    KS s1, 0.003
    fmul s4, s0, s1
    bl rz
    fneg s0, s4
    cmp w0, #0
    fcsel s0, s4, s0, ne
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    ret x21

y_gas:
    bl t_base
    bl from_age
    ldp s0, s1, [x19, #P_AGE]
    scvtf s0, s0
    scvtf s1, s1
    ldr s2, [x19, #P_X]
    fcmp s0, s2
    b.le t_end
    fsub s0, s0, s2
    fsub s0, s1, s0
    fdiv s0, s0, s1
    str s0, [x19, #P_RGBA+12]
    b t_end

; a point near the cloud's block, kept if gas gets there. The clip for something in between is left out.
y_cloudgas:
    bl t_base
    ldr w9, [x19, #P_AGE]
    tbnz w9, #0, t_end
    fmov s4, #0.5
    bl lf
    fsub s0, s0, s4
    fcvt d8, s0
    bl lf
    fsub s0, s0, s4
    fcvt d9, s0
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    fsqrt d0, d0
    KW 1, 1.0e-5
    fcmp d0, d1
    b.mi 1f
    fdiv d8, d8, d0
    fdiv d9, d9, d0
    b 2f
1:  movi d8, #0
    movi d9, #0
2:  bl lf
    fmov s1, #3.0
    fmul s0, s0, s1
    fcvt d0, s0
    fmul d8, d8, d0
    fmul d9, d9, d0
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    fmov d3, #0.5
    fmov d4, #0.25
    fadd d11, d0, d3
    fadd d12, d1, d3
    fadd d13, d2, d3
    fadd d8, d11, d8                ; the point
    fsub d10, d12, d4
    fadd d9, d13, d9
    fcvtms w1, d8
    fcvtms w2, d10
    fcvtms w3, d9
    ldr x0, [x22, #G_LVL]
    bl _lvl_get
    cbz w0, 3f
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    tbnz w9, #0, t_end
3:  fsub d0, d11, d8
    fsub d1, d12, d10
    fsub d2, d13, d9
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #9.0
    fcmp d0, d1
    b.gt t_end
    fmov d0, #1.0
    fsub d0, d10, d0
    fcvtms w1, d8
    fcvtms w2, d0
    fcvtms w3, d9
    ldr x0, [x22, #G_LVL]
    bl _lvl_get
    cbz w0, t_end
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_FLUID]        ; fluid and level
    cmp w9, #0x801
    b.ne t_end
    mov w0, #T_NOXIOUS_GAS
    mov x1, #0
    mov w2, #2
    fmov d0, d8
    fmov d1, d10
    fmov d2, d9
    movi d3, #0
    movi d4, #0
    movi d5, #0
    bl _pt_add_with
    b t_end

y_erupt:
    bl t_base
    sub sp, sp, #PO_SIZE
    ADR x0, _pt_simple
    mov x9, sp
    ldp q0, q1, [x0]
    ldp q2, q3, [x0, #32]
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    ldp q0, q1, [x0, #64]
    stp q0, q1, [x9, #64]
    str q0, [x9, #96]
    mov w10, #POF_GEYSER
    str w10, [x9, #PO_FLAGS]
    ldr w10, [x19, #P_X+24]
    str w10, [x9, #PO_WATER]
    ldr w20, [x19, #P_AGE]
    tbnz w20, #0, 1f
    fmov s0, #1.5
    str s0, [sp, #PO_IMPULSE]
    mov w0, #T_GEYSER_BASE
    mov w21, #2
    bl 5f
1:  mov w0, #T_GEYSER_PLUME
    ldr w21, [x19, #P_X+24]
    add w21, w21, #2
    bl 5f
    mov w9, #10
    udiv w10, w20, w9
    msub w10, w10, w9, w20
    cbnz w10, 2f
    fmov s0, #2.0
    str s0, [sp, #PO_IMPULSE]
    mov w0, #T_GEYSER_POOF
    mov w21, #20
    bl 5f
2:  add sp, sp, #PO_SIZE
    b t_end
5:  cmp w21, #0                     ; w21 times type w0
    b.le 7f
    mov w23, w0
    mov x24, x30
6:  mov w0, w23
    mov x1, sp
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    ldp d3, d4, [x19, #P_X]
    ldr d5, [x19, #P_X+16]
    bl _pt_add
    subs w21, w21, #1
    b.ne 6b
    ret x24
7:  ret

y_plume:
    bl t_base
    ldrh w9, [x19, #P_FLAGS]
    ldp d8, d9, [x19, #P_X]         ; start, highest y
    ldr d10, [x19, #P_POS+8]
    tbnz w9, #9, 2f                 ; F_X0: done
    ldr d0, [x19, #P_VEL+8]
    fcmp d0, #0.0
    b.mi 1f
    fcmp d10, d9
    b.gt 1f
    ldr d0, [x19, #P_PREV+8]
    fcmp d10, d0
    b.ne 2f
1:  FLAGON F_X0
    ldp w9, w10, [x19, #P_AGE]
    add w9, w9, #5
    cmp w10, w9
    csel w10, w10, w9, lt
    str w10, [x19, #P_LIFE]
    str wzr, [x19, #P_FRIC]
2:  fsub d0, d10, d8
    fsub d1, d9, d8
    fdiv d0, d0, d1
    movi d1, #0
    fmov d2, #1.0
    fmaxnm d0, d0, d1
    fminnm d8, d0, d2
    fmov d0, d8
    fmov d1, #3.0
    bl _pow
    fcvt s0, d0
    ldp s1, s2, [x19, #P_X+16]
    fmul s0, s1, s0
    KS s1, 0.12
    fmul s0, s0, s1
    str s0, [x19, #P_GRAV]
    fcvt d2, s2
    fmul d2, d8, d2
    str d2, [x19, #P_VEL]
    ldr s2, [x19, #P_X+24]
    fcvt d2, s2
    fmul d2, d8, d2
    str d2, [x19, #P_VEL+16]
    bl from_age
    ldp s0, s1, [x19, #P_X+28]
    fsub s1, s1, s0
    fcvt d1, s1
    fmul d1, d8, d1
    fcvt s1, d1
    fadd s0, s0, s1
    str s0, [x19, #P_SIZE]
    b t_end

y_column:
    bl t_base
    ldrh w9, [x19, #P_FLAGS]
    tbnz w9, #3, t_end
    bl at_fluid
    cmp w0, #1
    b.eq t_end
    FLAGON F_DEAD
    bl lf
    ldr s1, [x19, #P_X]
    fcmp s0, s1
    b.pl t_end
    mov w0, #T_BUBBLE_POP
    mov x1, #0
    mov w2, #2
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    movi d3, #0
    movi d4, #0
    movi d5, #0
    bl _pt_add_with
    fmov s3, #1.0
    mov w0, #4
    bl t_sound
    b t_end

y_pop:
    AGEUP t_dead
    FALL
    bl t_movev
    bl from_age
    b t_end

y_current:
    AGEUP t_dead
    ldr s0, [x19, #P_X]
    bl _cosf
    ldr s1, [x19, #P_X+4]
    fmul s0, s1, s0
    fcvt d8, s0
    ldr s0, [x19, #P_X]
    bl _sinf
    ldr s1, [x19, #P_X+4]
    fmul s0, s1, s0
    fcvt d0, s0
    KD d3, 0.07
    ldr d1, [x19, #P_VEL]
    fadd d1, d1, d8
    fmul d1, d1, d3
    str d1, [x19, #P_VEL]
    ldr d1, [x19, #P_VEL+16]
    fadd d1, d1, d0
    fmul d1, d1, d3
    str d1, [x19, #P_VEL+16]
    bl t_movev
    KS s0, 0.08
    ldr s1, [x19, #P_X]
    fadd s1, s1, s0
    str s1, [x19, #P_X]
    ldrh w9, [x19, #P_FLAGS]
    tbnz w9, #4, t_dead
    bl at_fluid
    cmp w0, #1
    b.ne t_dead
    b t_end

y_town:
    LIFEDOWN t_dead
    bl t_movev
    KD d3, 0.99
    bl t_velmul3
    b t_end

; s0 = age / lifetime of now
.macro PROGRESS
    ldp s0, s1, [x19, #P_AGE]
    scvtf s0, s0
    scvtf s1, s1
    fdiv s0, s0, s1
.endm
; position = P_X + velocity * d3, y - or + d4 after it
.macro ALONG op
    ldp d0, d1, [x19, #P_X]
    ldr d2, [x19, #P_X+16]
    ldp d5, d6, [x19, #P_VEL]
    ldr d7, [x19, #P_VEL+16]
    fmul d5, d5, d3
    fmul d6, d6, d3
    fmul d7, d7, d3
    fadd d0, d0, d5
    fadd d1, d1, d6
    \op d1, d1, d4
    fadd d2, d2, d7
    stp d0, d1, [x19, #P_POS]
    str d2, [x19, #P_POS+16]
.endm
y_portal:
    AGEUP t_dead
    PROGRESS
    fmul s1, s0, s0
    fadd s1, s1, s1
    fneg s2, s0
    fadd s1, s2, s1
    fmov s2, #1.0
    fsub s1, s2, s1
    fcvt d3, s1
    fsub s0, s2, s0
    fcvt d4, s0
    ALONG fadd
    b t_end
y_reverse:
    AGEUP t_dead
    PROGRESS
    fcvt d3, s0
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    ldp d5, d6, [x19, #P_VEL]
    ldr d7, [x19, #P_VEL+16]
    fmul d5, d5, d3
    fmul d6, d6, d3
    fmul d7, d7, d3
    fadd d0, d0, d5
    fadd d1, d1, d6
    fadd d2, d2, d7
    stp d0, d1, [x19, #P_POS]
    str d2, [x19, #P_POS+16]
    b t_end
y_fly:
    AGEUP t_dead
    PROGRESS
    fmov s2, #1.0
    fsub s0, s2, s0
    fcvt d3, s0
    fsub s0, s2, s0
    fmul s0, s0, s0
    fmul s0, s0, s0
    KS s1, 1.2
    fmul s0, s0, s1
    fcvt d4, s0
    ALONG fsub
    b t_end

y_shriek:
    ldr w9, [x19, #P_X]
    cmp w9, #0
    b.le y_base
    sub w9, w9, #1
    str w9, [x19, #P_X]
    b t_end

; position += (P_X - position) * d3
.macro TOWARDS
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    ldp d5, d6, [x19, #P_X]
    ldr d7, [x19, #P_X+16]
    fsub d5, d5, d0
    fsub d6, d6, d1
    fsub d7, d7, d2
    fmul d5, d5, d3
    fmul d6, d6, d3
    fmul d7, d7, d3
    fadd d0, d0, d5
    fadd d1, d1, d6
    fadd d2, d2, d7
    stp d0, d1, [x19, #P_POS]
    str d2, [x19, #P_POS+16]
.endm
y_vib:
    AGEUP t_dead
    subs w9, w10, w11
    b.le 1f
    scvtf d3, w9
    fmov d0, #1.0
    fdiv d3, d0, d3
    TOWARDS
1:  ldr s0, [x19, #P_X+24]
    ldr s1, [x19, #P_X+32]
    str s0, [x19, #P_X+28]
    str s1, [x19, #P_X+36]
    bl vib_angles
    str s0, [x19, #P_X+24]
    str s1, [x19, #P_X+32]
    bl from_age
    b t_end
y_trail:
    AGEUP t_dead
    sub w9, w10, w11
    scvtf d3, w9
    fmov d0, #1.0
    fdiv d3, d0, d3
    TOWARDS
    b t_end
y_huge:
    AGEUP t_dead
    bl from_age
    b t_end

; d8-d10 = position + (r - r) * d11
.macro SCATTER off, r
    bl rd
    fmov d4, d0
    bl rd
    fsub d0, d4, d0
    fmul d0, d0, d11
    ldr d1, [x19, #P_POS+\off]
    fadd \r, d1, d0
.endm
scatter:
    mov x21, x30
    SCATTER 0, d8
    SCATTER 8, d9
    SCATTER 16, d10
    ret x21
; w20 particles of type w23 around, their x velocity the age over the lifetime
seed_burst:
    mov x24, x30
1:  bl scatter
    PROGRESS
    fcvt d3, s0
    movi d4, #0
    movi d5, #0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w0, w23
    mov x1, #0
    bl _pt_add
    subs w20, w20, #1
    b.ne 1b
    ret x24
y_gustseed:
    ldp w9, w10, [x19, #P_AGE]
    ldr w11, [x19, #P_X+8]
    add w11, w11, #1
    udiv w12, w9, w11
    msub w12, w12, w11, w9
    cbnz w12, 1f
    ldr d11, [x19, #P_X]
    mov w20, #3
    mov w23, #T_GUST
    bl seed_burst
1:  ldp w9, w10, [x19, #P_AGE]
    add w11, w9, #1
    str w11, [x19, #P_AGE]
    cmp w9, w10
    b.eq t_dead
    b t_end
y_seed:
    fmov d11, #4.0
    mov w20, #6
    mov w23, #T_EXPLOSION
    bl seed_burst
    ldp w9, w10, [x19, #P_AGE]
    add w9, w9, #1
    str w9, [x19, #P_AGE]
    cmp w9, w10
    b.eq t_dead
    b t_end

y_camp:
    AGEUP t_dead
    ldr s0, [x19, #P_RGBA+12]
    fcmp s0, #0.0
    b.le t_dead
.macro DRIFT off
    bl rf
    KS s1, 5000.0
    fdiv s4, s0, s1
    bl rz
    fneg s1, s4
    cmp w0, #0
    fcsel s1, s4, s1, ne
    fcvt d1, s1
    ldr d0, [x19, #P_VEL+\off]
    fadd d0, d0, d1
    str d0, [x19, #P_VEL+\off]
.endm
    DRIFT 0
    DRIFT 16
    FALL
    bl t_movev
    ldp w9, w10, [x19, #P_AGE]
    sub w10, w10, #60
    cmp w9, w10
    b.lt t_end
    ldr s0, [x19, #P_RGBA+12]
    KS s1, 0.01
    fcmp s0, s1
    b.le t_end
    KS s1, 0.015
    fsub s0, s0, s1
    str s0, [x19, #P_RGBA+12]
    b t_end

y_spell:
    bl t_base
    bl from_age
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    bl near_scope
    fmov s0, wzr
    b.eq 1f
    ldr s0, [x19, #P_RGBA+12]
    ldr s1, [x19, #P_X]
    fsub s1, s1, s0
    KS s2, 0.05
    fmul s1, s1, s2
    fadd s0, s0, s1
1:  str s0, [x19, #P_RGBA+12]
    b t_end

y_cloud:
    bl t_base
    ldrh w9, [x19, #P_FLAGS]
    tbnz w9, #3, t_end
    bl from_age
    ldr w9, [x22, #G_HASFEET]
    cbz w9, t_end
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    ldp d3, d4, [x22, #G_FEET]
    ldp d5, d6, [x22, #G_FEET+16]   ; z and the upward speed
    fsub d3, d3, d0
    fsub d7, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d16, d7, d7
    fmul d5, d5, d5
    fadd d3, d3, d16
    fadd d3, d3, d5
    fmov d5, #4.0
    fcmp d3, d5
    b.pl t_end
    fcmp d1, d4
    b.le t_end
    KD d5, 0.2
    fmul d7, d7, d5
    fadd d1, d1, d7
    ldr d0, [x19, #P_VEL+8]
    fsub d6, d6, d0
    fmul d6, d6, d5
    fadd d0, d0, d6
    str d0, [x19, #P_VEL+8]
    str d1, [x19, #P_POS+8]
    bl set_bb
    b t_end

y_leaf:
    LIFEDOWN t_dead
    ldrb w20, [x19, #P_TYPE]
    mov w9, #300
    sub w9, w9, w10
    scvtf s0, w9
    KS s1, 300.0
    fdiv s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    fcvt d8, s0
    fmov d0, d8
    cmp w20, #T_CHERRY_LEAVES
    b.ne 1f
    fmov d1, #1.25                  ; the flow of cherry leaves
    bl _pow
    ldp d9, d10, [x19, #P_X+8]
    fmul d9, d9, d0
    fmul d10, d10, d0
    movi d1, #0
    fadd d9, d9, d1
    fadd d10, d10, d1
    b 2f
1:  ldr d1, [x19, #P_X+24]          ; the others swirl
    fmul d11, d8, d1
    fmov d0, d11
    bl _cos
    fmov d1, #10.0
    fmul d0, d8, d0
    fmul d9, d0, d1
    fmov d0, d11
    bl _sin
    fmov d1, #10.0
    fmul d0, d8, d0
    fmul d10, d0, d1
    movi d1, #0
    fadd d9, d9, d1
    fadd d10, d10, d1
2:  KW 3, 0.0025
    fmul d9, d9, d3
    fmul d10, d10, d3
    ldr d0, [x19, #P_VEL]
    ldr d1, [x19, #P_VEL+16]
    fadd d0, d0, d9
    fadd d1, d1, d10
    str d0, [x19, #P_VEL]
    str d1, [x19, #P_VEL+16]
    FALL
    fmov s3, #20.0
    ldp s0, s1, [x19, #P_X]
    fdiv s1, s1, s3
    fadd s0, s0, s1
    str s0, [x19, #P_X]
    ldr s1, [x19, #P_ROLL]
    str s1, [x19, #P_OROLL]
    fdiv s0, s0, s3
    fadd s1, s1, s0
    str s1, [x19, #P_ROLL]
    bl t_movev
    ldrh w9, [x19, #P_FLAGS]
    tbnz w9, #4, t_dead
    ldr w9, [x19, #P_LIFE]
    cmp w9, #299
    b.ge 3f
    ldr d0, [x19, #P_VEL]
    fcmp d0, #0.0
    b.eq t_dead
    ldr d0, [x19, #P_VEL+16]
    fcmp d0, #0.0
    b.eq t_dead
3:  ldr s3, [x19, #P_FRIC]
    fcvt d3, s3
    bl t_velmul3
    ldr w9, [x19, #P_AGE]
    add w9, w9, #1
    str w9, [x19, #P_AGE]
    b t_end

; velocity y -= 0.003f, not below -0.14f
.macro SINK
    KW 0, 0.003
    KW 2, -0.14
    ldr d1, [x19, #P_VEL+8]
    fsub d1, d1, d0
    fmaxnm d1, d1, d2
    str d1, [x19, #P_VEL+8]
.endm
y_dustfall:
    AGEUP t_dead
    bl from_age
    ldr s1, [x19, #P_ROLL]
    str s1, [x19, #P_OROLL]
    KS s0, 3.14159265358979323846
    ldr s2, [x19, #P_X]
    fmul s0, s0, s2
    fadd s0, s0, s0
    fadd s1, s1, s0
    str s1, [x19, #P_ROLL]
    ldrh w9, [x19, #P_FLAGS]
    tbz w9, #4, 1f
    str xzr, [x19, #P_ROLL]
1:  bl t_movev
    SINK
    b t_end

y_freeze:
    AGEUP t_dead
    ldr w9, [x19, #P_AGE]
    scvtf d0, w9
    fmov d1, #-8.0
    fdiv d0, d0, d1
    bl _exp
    fcvt s3, d0
    ldr s1, [x19, #P_ROLL]
    str s1, [x19, #P_OROLL]
    KS s0, 3.14159265358979323846
    ldr s2, [x19, #P_X]
    fmul s0, s0, s2
    fadd s0, s0, s0
    fmul s0, s0, s3
    fadd s1, s1, s0
    str s1, [x19, #P_ROLL]
    ldrh w9, [x19, #P_FLAGS]
    tbz w9, #4, 1f
    tbnz w9, #9, 1f                 ; F_X0: it has landed before
    FLAGON F_X0
    ldr w9, [x19, #P_AGE]
    add w9, w9, #20
    str w9, [x19, #P_LIFE]
1:  bl t_movev
    SINK
    b t_end

y_ink:
    bl t_base
    bl from_age
    bl half_fade
    ldrh w9, [x19, #P_FLAGS]
    tbnz w9, #3, t_end
    bl at_block
    b.eq 1f
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    tbz w9, #11, t_end              ; SF_AIR
1:  KW 0, 0.0074
    ldr d1, [x19, #P_VEL+8]
    fsub d1, d1, d0
    str d1, [x19, #P_VEL+8]
    b t_end

; s0 = progress, s1 = fade in, s2 = fade out -> s0 = FireflyParticle.getFadeAmount. Clobbers s3, s4
fade_amount:
    fmov s3, #1.0
    fsub s4, s3, s1
    fcmp s0, s4
    b.ge 1f
    fcmp s0, s2
    b.ls 2f
    fmov s0, s3
    ret
1:  fsub s0, s3, s0
    fdiv s0, s0, s1
    ret
2:  fdiv s0, s0, s2
    ret
y_firefly:
    bl t_base
    bl at_block
    b.eq 1f
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    tbz w9, #11, t_dead
1:  PROGRESS
    fmov s1, wzr
    fmov s2, #1.0
    fmaxnm s0, s0, s1
    fminnm s0, s0, s2
    KS s1, 0.3
    fmov s2, #0.5
    bl fade_amount
    str s0, [x19, #P_RGBA+12]
    bl rf
    KS s1, 0.95
    fcmp s0, s1
    b.gt 2f
    ldr w9, [x19, #P_AGE]
    cmp w9, #1
    b.ne t_end
2:
.irp o, 0, 8, 16
    bl rf
    KS s1, 0.1
    fmul s0, s1, s0
    KS s1, -0.05
    fadd s0, s1, s0
    fcvt d0, s0
    str d0, [x19, #P_VEL+\o]
.endr
    b t_end

y_wake:
    LIFEDOWN t_dead
    mov w20, #60
    sub w20, w20, w9
    FALL
    bl t_movev
    KW 3, 0.98
    bl t_velmul3
    scvtf s0, w20
    KS s1, 0.001
    fmul s0, s0, s1
    fmov s1, s0
    bl c_set_size
    ldrb w9, [x19, #P_TYPE]
    ADR x0, sets
    add x0, x0, x9, lsl #2
    ldrh w1, [x0]
    ldrh w2, [x0, #2]
    cbz w2, t_end
    and w9, w20, #3
    sub w2, w2, #1
    mul w9, w9, w2
    add w1, w1, w9, lsr #2
    ADR x0, setspr
    ldrh w1, [x0, w1, uxtw #1]
    str w1, [x19, #P_SPR]
    b t_end

y_straight:
    AGEUP t_dead
    PROGRESS
    fmov s6, s0
    fmov s2, #1.0
    fsub s0, s2, s0
    fcvt d3, s0
    movi d4, #0
    ldp d0, d1, [x19, #P_X]
    ldr d2, [x19, #P_X+16]
    ldp d5, d7, [x19, #P_VEL]
    ldr d16, [x19, #P_VEL+16]
    fmul d5, d5, d3
    fmul d7, d7, d3
    fmul d16, d16, d3
    fadd d0, d0, d5
    fadd d1, d1, d7
    fadd d2, d2, d16
    stp d0, d1, [x19, #P_POS]
    str d2, [x19, #P_POS+16]
    KS s3, 255.0
.macro TOWHITE from, off
    mov w9, #255-\from
    scvtf s0, w9
    fmul s0, s6, s0
    fcvtms w9, s0
    add w9, w9, #\from
    scvtf s0, w9
    fdiv s0, s0, s3
    str s0, [x19, #P_RGBA+\off]
.endm
    TOWHITE 0x45, 0
    TOWHITE 0xae, 4
    TOWHITE 0xfe, 8
    TOWHITE 0xff, 12
    b t_end

y_breath:
    AGEUP t_dead
    bl from_age
    ldrh w9, [x19, #P_FLAGS]
    tbz w9, #4, 1f
    str xzr, [x19, #P_VEL+8]
    orr w9, w9, #F_X0               ; it has hit the ground
    strh w9, [x19, #P_FLAGS]
1:  tbz w9, #9, 2f
    KD d0, 0.002
    ldr d1, [x19, #P_VEL+8]
    fadd d1, d1, d0
    str d1, [x19, #P_VEL+8]
2:  bl t_movev
    ldp d0, d1, [x19, #P_VEL]
    ldr d2, [x19, #P_VEL+16]
    ldr d3, [x19, #P_POS+8]
    ldr d4, [x19, #P_PREV+8]
    fcmp d3, d4
    b.ne 3f
    KD d3, 1.1
    fmul d0, d0, d3
    fmul d2, d2, d3
3:  ldr s3, [x19, #P_FRIC]
    fcvt d3, s3
    fmul d0, d0, d3
    fmul d2, d2, d3
    ldrh w9, [x19, #P_FLAGS]
    tbz w9, #9, 4f
    fmul d1, d1, d3
4:  stp d0, d1, [x19, #P_VEL]
    str d2, [x19, #P_VEL+16]
    b t_end

; ---------------------------------------------------------------- the tick
; make_spark(w1 F_TRAIL | F_TWINKLE | F_FADE, d0-d5 place and velocity, x2 f32[3] colour, x3 f32[3] fade)
; -> x0 the record, already waiting, or 0. A firework spark, whatever the distance.
make_spark:
    ENTER
    ADR x22, pg
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov d11, d3
    fmov d12, d4
    fmov d13, d5
    mov w23, w1
    mov x20, x2
    mov x24, x3
    add x0, x22, #G_SEEDS
    bl _lr_long
    mov x21, x0
    bl rec_new
    cbz x0, 9f
    mov x19, x0
    MOV64 x9, 0x5deece66d
    eor x9, x21, x9
    and x9, x9, #0xffffffffffff
    str x9, [x19, #P_RNG]
    mov w21, #T_FIREWORK
    bl c_spark
    ldrh w9, [x19, #P_FLAGS]
    orr w9, w9, w23
    strh w9, [x19, #P_FLAGS]
    ldr d0, [x20]
    ldr s1, [x20, #8]
    str d0, [x19, #P_RGBA]
    str s1, [x19, #P_RGBA+8]
    tbz w23, #12, 1f
    ldr d0, [x24]
    ldr s1, [x24, #8]
    str d0, [x19, #P_X]
    str s1, [x19, #P_X+8]
1:  bl from_age
    bl glass
    mov x0, x19
    bl rec_push
    mov x0, x19
9:  LEAVE

; the light of the block the particle x19 is in
relight:
    str x30, [sp, #-16]!
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x0, [x22, #G_LVL]
    bl _lvl_light
    strb w0, [x19, #P_WORLD]
    ldr x30, [sp], #16
    ret

; _pt_tick(LVL *): one tick, after the player and the entities. Everything alive moves, then what was
; added since the last tick joins. Set the camera, the feet and the scope with _pt_view before.
FN _pt_tick
    ENTER
    ADR x22, pg
    str x0, [x22, #G_LVL]
    ldr w9, [x22, #G_TICKS]
    add w9, w9, #1
    str w9, [x22, #G_TICKS]
    ldr w9, [x22, #G_NELDER]
    cbz w9, 2f
    add x10, x22, #G_ELDER          ; elder guardians: an old one falls out
    mov w11, #0
    mov w12, #0
1:  ldr w13, [x10, w11, uxtw #2]
    add w11, w11, #1
    subs w13, w13, #1
    b.mi 11f
    str w13, [x10, w12, uxtw #2]
    add w12, w12, #1
11: cmp w11, w9
    b.ne 1b
    str w12, [x22, #G_NELDER]
2:  ldr w9, [x22, #G_NSTART]
    cbz w9, 21f
    bl tick_starters
21: ldr w9, [x22, #G_NBLAST]
    cbz w9, 22f
    bl tick_blasts
22: ldr w9, [x22, #G_NEMIT]
    cbz w9, 23f
    bl tick_emitters
23: ldr w25, [x22, #G_NLIVE]
    cbz w25, 5f
    ADR x26, live
    mov w27, #0                     ; read
    mov w28, #0                     ; kept
3:  ldrh w9, [x26, w27, uxtw #1]
    ADR x19, recs
    add x19, x19, x9, lsl #P_SHIFT
    add w9, w27, #4                 ; the records are 256 bytes: fetch one ahead
    ldrh w9, [x26, w9, uxtw #1]
    ADR x10, recs
    add x10, x10, x9, lsl #P_SHIFT
    prfm pldl1keep, [x10]
    prfm pldl1keep, [x10, #128]
    bl tick1
    ldrh w9, [x19, #P_FLAGS]
    tbnz w9, #3, 4f
    bl relight
    ldrh w9, [x26, w27, uxtw #1]
    strh w9, [x26, w28, uxtw #1]
    add w28, w28, #1
    b 41f
4:  mov x0, x19
    bl rec_free
41: add w27, w27, #1
    cmp w27, w25
    b.ne 3b
    str w28, [x22, #G_NLIVE]
5:  ; those that wait. What they add themselves stays for the next tick.
    ldr w25, [x22, #G_NPEND]
    cbz w25, 9f
    ADR x26, pend
    mov w27, #0
6:  ldrh w9, [x26, w27, uxtw #1]
    ADR x19, recs
    add x19, x19, x9, lsl #P_SHIFT
    ldrh w9, [x19, #P_FLAGS]
    tbz w9, #7, 7f                  ; F_PRETICK
    and w9, w9, #~F_PRETICK
    strh w9, [x19, #P_FLAGS]
    bl tick1
    ldrb w9, [x19, #P_TYPE]
    cmp w9, #T_ENCHANTED_HIT
    b.ne 61f
    FMULK P_RGBA, 0.3
    FMULK P_RGBA+4, 0.8
    b 7f
61: cmp w9, #T_DAMAGE_INDICATOR
    b.ne 7f
    mov w9, #20
    str w9, [x19, #P_LIFE]
7:  ldr w28, [x22, #G_NLIVE]
    cmp w28, #MAXLIVE
    b.hs 8f
    cmp w28, #MAXLIVE*3/4
    b.lo 71f
    mov w9, #MAXLIVE
    sub w9, w9, w28
    scvtf s8, w9
    KS s1, 4096.0
    fdiv s8, s8, s1
    bl ef
    fmul s8, s8, s8
    fcmp s0, s8
    b.pl 8f
71: ADR x9, live
    ldrh w10, [x26, w27, uxtw #1]
    strh w10, [x9, w28, uxtw #1]
    add w28, w28, #1
    str w28, [x22, #G_NLIVE]
    bl relight
    b 81f
8:  mov x0, x19
    bl rec_free
81: add w27, w27, #1
    cmp w27, w25
    b.ne 6b
    ldr w9, [x22, #G_NPEND]         ; added meanwhile: to the front
    subs w10, w9, w25
    str w10, [x22, #G_NPEND]
    b.eq 9f
    mov w11, #0
82: add w12, w11, w25
    ldrh w12, [x26, w12, uxtw #1]
    strh w12, [x26, w11, uxtw #1]
    add w11, w11, #1
    cmp w11, w10
    b.ne 82b
9:  LEAVE

; ---------------------------------------------------------------- entities that shed particles for a while
.set EM_TYPE, 0
.set EM_LEFT, 4                     ; ticks
.set EM_ID, 8                       ; i32 entity, -1 stays where it is
.set EM_BODY, 16                    ; f64[5] feet, width, height
.set EM_PO, 64
.set EM_SIZE, EM_PO + PO_SIZE
.set MAXEMIT, 64
.zerofill __DATA,__bss,emits,MAXEMIT*EM_SIZE,4

; _pt_tracking(w0 T_*, const PO *or NULL, w2 entity id or -1, w3 ticks, d0-d2 feet, d3 width, d4 height)
; ClientLevel.createTrackingEmitter: 16 tries now and in each of the ticks after. Hits have 3 ticks, a totem 30.
FN _pt_tracking
    ADR x9, _pt_off                 ; not in a level without the player: it would go on in the next ticks
    ldr w9, [x9]
    cbz w9, 0f
    ret
0:  ENTER EM_SIZE
    ADR x22, pg
    mov w20, w3
    stp w0, w3, [sp, #EM_TYPE]
    str w2, [sp, #EM_ID]
    stp d0, d1, [sp, #EM_BODY]
    stp d2, d3, [sp, #EM_BODY+16]
    str d4, [sp, #EM_BODY+32]
    ADR x9, _pt_simple
    cmp x1, #0
    csel x1, x9, x1, eq
    add x0, sp, #EM_PO
    mov x2, #PO_SIZE
    bl _memcpy
    mov x19, sp
    bl emit16
    subs w20, w20, #1
    b.le 9f
    str w20, [sp, #EM_LEFT]
    ldr w9, [x22, #G_NEMIT]
    cmp w9, #MAXEMIT
    b.hs 9f
    add w10, w9, #1
    str w10, [x22, #G_NEMIT]
    ADR x0, emits
    mov w10, #EM_SIZE
    umaddl x0, w9, w10, x0
    mov x1, sp
    mov x2, #EM_SIZE
    bl _memcpy
9:  LEAVE

; TrackingEmitter.tick of x19. x22 = pg. Uses x23, x24, d8-d15
emit16:
    str x30, [sp, #-16]!
    mov w23, #16
1:
.irp n, 8, 9, 10
    bl ef
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    fcvt d\n, s0
.endr
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    fmul d1, d10, d10
    fadd d0, d0, d1
    fmov d1, #1.0
    fcmp d0, d1
    b.hi 2f
    ldp d3, d4, [x19, #EM_BODY]
    ldp d5, d6, [x19, #EM_BODY+16]
    ldr d7, [x19, #EM_BODY+32]
    fmov d16, #0.25
    fmul d0, d8, d16
    fmul d0, d6, d0
    fadd d0, d3, d0
    fmul d1, d9, d16
    fmov d17, #0.5
    fadd d1, d17, d1
    fmul d1, d7, d1
    fadd d1, d4, d1
    fmul d2, d10, d16
    fmul d2, d6, d2
    fadd d2, d5, d2
    KD d4, 0.2
    fadd d4, d9, d4
    fmov d3, d8
    fmov d5, d10
    ldr w0, [x19, #EM_TYPE]
    add x1, x19, #EM_PO
    bl _pt_add
2:  subs w23, w23, #1
    b.ne 1b
    ldr x30, [sp], #16
    ret

tick_emitters:
    ENTER 48
    ADR x22, pg
    ADR x19, emits
    mov x20, x19                    ; kept
    ldr w21, [x22, #G_NEMIT]
    mov w25, #0
1:  ldr w0, [x19, #EM_ID]
    tbnz w0, #31, 3f
    ldr x9, [x22, #G_BODY]
    cbz x9, 3f
    mov x1, sp
    blr x9
    cbz w0, 2f
    ldp q0, q1, [sp]
    ldr d2, [sp, #32]
    stp q0, q1, [x19, #EM_BODY]
    str d2, [x19, #EM_BODY+32]
    b 3f
2:  mov w9, #-1                     ; it is gone: from where it was last
    str w9, [x19, #EM_ID]
3:  bl emit16
    ldr w9, [x19, #EM_LEFT]
    subs w9, w9, #1
    str w9, [x19, #EM_LEFT]
    b.le 4f
    cmp x19, x20
    b.eq 31f
    mov x0, x20
    mov x1, x19
    mov x2, #EM_SIZE
    bl _memcpy
31: add x20, x20, #EM_SIZE
    add w25, w25, #1
4:  add x19, x19, #EM_SIZE
    subs w21, w21, #1
    b.ne 1b
    str w25, [x22, #G_NEMIT]
    LEAVE

; ---------------------------------------------------------------- explosions
.set BP_TYPE, 0                     ; one of the packet's block particles: u32 T_*, f32 scaling, f32 speed, u32 weight
.set BP_SCALE, 4
.set BP_SPEED, 8
.set BP_WEIGHT, 12
.set BP_SIZE, 16
.set BL_AT, 0                       ; f64[3]
.set BL_RADIUS, 24
.set BL_COUNT, 28                   ; blocks
.set BL_N, 32
.set BL_WEIGHT, 40                  ; u64 all together
.set BL_PARTS, 48
.set MAXPARTS, 16
.set BL_SIZE, BL_PARTS + MAXPARTS*BP_SIZE
.set MAXBLAST, 32
.zerofill __DATA,__bss,blasts,MAXBLAST*BL_SIZE,4
.section __DATA,__const
.p2align 2
bp_default:                         ; Level.DEFAULT_EXPLOSION_BLOCK_PARTICLES
    .long T_POOF
    .single 0.5, 1.0
    .long 1
    .long T_SMOKE
    .single 1.0, 1.0
    .long 1
.text
.p2align 2

; _pt_explosion(w0 T_* or -1, const PO *or NULL, w2 blocks, const BP *or NULL for vanilla's two, w4 how many BP,
;               d0-d2 centre, s3 radius)
; ClientPacketListener.handleExplosion: the particle in the middle now, the debris in the next tick.
FN _pt_explosion
    ADR x9, _pt_off                 ; not in a level without the player: its debris would only be made in the next tick
    ldr w9, [x9]
    cbz w9, 0f
    ret
0:  ENTER
    ADR x22, pg
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov s11, s3
    mov w19, w2
    mov x20, x3
    mov w21, w4
    tbnz w0, #31, 1f
    fmov d3, #1.0
    movi d4, #0
    movi d5, #0
    bl _pt_add
1:  cbnz x20, 2f
    ADR x20, bp_default
    mov w21, #2
2:  cmp w21, #MAXPARTS
    mov w9, #MAXPARTS
    csel w21, w21, w9, lo
    cmp w19, #0
    b.le 9f
    cbz w21, 9f
    ldr w9, [x22, #G_NBLAST]
    cmp w9, #MAXBLAST
    b.hs 9f
    ADR x10, blasts
    mov w11, #BL_SIZE
    umaddl x10, w9, w11, x10
    stp d8, d9, [x10]
    str d10, [x10, #BL_AT+16]
    str s11, [x10, #BL_RADIUS]
    stp w19, w21, [x10, #BL_COUNT]
    mov x12, #0
    add x13, x10, #BL_PARTS
3:  ldr q0, [x20], #BP_SIZE
    str q0, [x13], #BP_SIZE
    mov w14, v0.s[3]
    add x12, x12, x14
    subs w21, w21, #1
    b.ne 3b
    cbz x12, 9f
    str x12, [x10, #BL_WEIGHT]
    add w9, w9, #1
    str w9, [x22, #G_NBLAST]
9:  LEAVE

; ClientExplosionTracker.tick: up to 512 pieces of debris over all explosions of the tick
tick_blasts:
    ENTER
    ADR x22, pg
    ldr w20, [x22, #G_NBLAST]
    str wzr, [x22, #G_NBLAST]
    ldr w9, [x22, #G_LEVEL]
    cbnz w9, 9f
    ADR x9, blasts
    mov w10, w20
    mov w21, #0                     ; all blocks
1:  ldr w11, [x9, #BL_COUNT]
    adds w21, w21, w11              ; no more than an int holds
    b.vc 11f
    mov w21, #0x7fffffff
11: add x9, x9, #BL_SIZE
    subs w10, w10, #1
    b.ne 1b
    mov w9, #512
    cmp w21, w9
    csel w23, w21, w9, lo
2:  mov w0, w21
    bl eb
    ADR x19, blasts
    mov w10, w20
3:  ldr w11, [x19, #BL_COUNT]
    cmp w0, w11
    b.lo 4f
    sub w0, w0, w11
    add x19, x19, #BL_SIZE
    subs w10, w10, #1
    b.ne 3b
    ADR x19, blasts
4:
.irp n, 8, 9, 10
    bl ef
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    fcvt d\n, s0
.endr
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    fmul d1, d10, d10
    fadd d0, d0, d1
    fsqrt d0, d0
    KD d1, 9.999999747378752e-6
    fcmp d0, d1
    b.mi 41f
    fdiv d8, d8, d0
    fdiv d9, d9, d0
    fdiv d10, d10, d0
    b 42f
41: movi d8, #0
    movi d9, #0
    movi d10, #0
42: bl ef
    bl _cbrtf
    ldr s1, [x19, #BL_RADIUS]
    fmul s11, s0, s1                ; distance
    fcvt d0, s11
    fmul d12, d8, d0
    fmul d13, d9, d0
    fmul d14, d10, d0
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    fadd d0, d0, d12
    fadd d1, d1, d13
    fadd d2, d2, d14
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x0, [x22, #G_LVL]
    bl _lvl_get
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    tbz w9, #11, 8f
    ldr s1, [x19, #BL_RADIUS]
    fdiv s0, s11, s1
    KS s1, 0.1
    fadd s0, s0, s1
    fmov s1, #0.5
    fdiv s15, s1, s0
    bl ef
    fmul s15, s15, s0
    bl ef
    fmul s15, s15, s0
    KS s1, 0.3
    fadd s15, s15, s1
    ldr x9, [x19, #BL_WEIGHT]
    lsr x10, x9, #31
    cbnz x10, 8f
    mov w0, w9
    bl eb
    add x24, x19, #BL_PARTS
5:  ldr w9, [x24, #BP_WEIGHT]       ; the draw is below the sum, so one is found
    cmp w0, w9
    b.lo 6f
    sub w0, w0, w9
    add x24, x24, #BP_SIZE
    b 5b
6:  ldp s3, s4, [x24, #BP_SCALE]
    fcvt d3, s3
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    fmul d5, d12, d3
    fadd d0, d0, d5
    fmul d5, d13, d3
    fadd d1, d1, d5
    fmul d5, d14, d3
    fadd d2, d2, d5
    fmul s4, s15, s4
    fcvt d6, s4
    fmul d3, d8, d6
    fmul d4, d9, d6
    fmul d5, d10, d6
    ldr w0, [x24, #BP_TYPE]
    mov x1, #0
    bl _pt_add
8:  subs w23, w23, #1
    b.ne 2b
9:  LEAVE

; ---------------------------------------------------------------- fireworks
.set FX_SHAPE, 0                    ; u8 0 small ball, 1 large ball, 2 star, 3 creeper, 4 burst
.set FX_TRAIL, 1
.set FX_TWINKLE, 2
.set FX_NCOL, 3
.set FX_NFADE, 4
.set FX_COLOR, 8                    ; u32[16] 0xRRGGBB
.set FX_FADE, 72                    ; u32[16]
.set FX_SIZE, 136
.set MAXFX, 8
.set FS_AT, 0                       ; f64[3]
.set FS_V, 24                       ; f64[3]
.set FS_LIFE, 48                    ; i32
.set FS_END, 52
.set FS_N, 56
.set FS_TWINKLE, 60
.set FS_SOUND, 64                   ; 0 silent, 1 near, 2 far
.set FS_FX, 72
.set FS_SIZE, FS_FX + MAXFX*FX_SIZE + 8
.set MAXSTART, 16
.zerofill __DATA,__bss,starts,MAXSTART*FS_SIZE,4

.section __DATA,__const
.p2align 3
star:
    .double 0.0, 1.0, 0.3455, 0.309, 0.9511, 0.309, 0.3795918367346939, -0.12653061224489795
    .double 0.6122448979591837, -0.8040816326530612, 0.0, -0.35918367346938773
creeper:
    .double 0.0, 0.2, 0.2, 0.2, 0.2, 0.6, 0.6, 0.6, 0.6, 0.2, 0.2, 0.2, 0.2, 0.0, 0.4, 0.0
    .double 0.4, -0.6, 0.2, -0.6, 0.2, -0.4, 0.0, -0.4
black:
    .long 0x1E1B1B
.text
.p2align 2

; _pt_firework(const FX*, w1 how many, w2 1 with sound, d0-d2 place, d3-d5 velocity): ClientLevel.createFireworks
FN _pt_firework
    ENTER
    ADR x22, pg
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov d11, d3
    fmov d12, d4
    fmov d13, d5
    mov x19, x0
    mov w20, w1
    mov w21, w2
    cbnz w1, 2f
    mov w0, #3
    bl eb
    add w23, w0, #2
1:  bl eg
    KD d1, 0.05
    fmul d14, d0, d1
    bl eg
    KD d1, 0.05
    fmul d5, d0, d1
    fmov d3, d14
    KD d4, 0.005
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w0, #T_POOF
    mov x1, #0
    bl _pt_add
    subs w23, w23, #1
    b.ne 1b
    b 9f
2:  ldr w9, [x22, #G_NSTART]
    cmp w9, #MAXSTART
    b.hs 9f
    add w10, w9, #1
    str w10, [x22, #G_NSTART]
    ADR x24, starts
    mov w10, #FS_SIZE
    umaddl x24, w9, w10, x24
    mov w9, #MAXFX
    cmp w20, w9
    csel w20, w20, w9, lo
    stp d8, d9, [x24, #FS_AT]
    stp d10, d11, [x24, #FS_AT+16]
    stp d12, d13, [x24, #FS_V+8]
    str w20, [x24, #FS_N]
    mov w9, #0
    mov w10, w20
    mov x11, x19
3:  ldrb w12, [x11, #FX_TWINKLE]
    orr w9, w9, w12
    add x11, x11, #FX_SIZE
    subs w10, w10, #1
    b.ne 3b
    cmp w9, #0
    cset w9, ne
    str w9, [x24, #FS_TWINKLE]
    mov w10, #15
    mul w10, w10, w9
    add w10, w10, w20, lsl #1
    sub w10, w10, #1
    mov w11, #-1                    ; it joins after the next tick
    stp w11, w10, [x24, #FS_LIFE]
    ldp d0, d1, [x22, #G_CAM]
    ldr d2, [x22, #G_CAM+16]
    fsub d0, d8, d0
    fsub d1, d9, d1
    fsub d2, d10, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #256
    scvtf d1, w9
    fcmp d0, d1
    cset w9, ge
    add w9, w9, #1
    cmp w21, #0
    csel w9, wzr, w9, eq
    str w9, [x24, #FS_SOUND]
    add x0, x24, #FS_FX
    mov x1, x19
    mov w9, #FX_SIZE
    umull x2, w20, w9
    bl _memcpy
9:  LEAVE

; s0-s2 = the colour w9 / 255. Clobbers w10, s3
.macro RGBF
    ubfx w10, w9, #16, #8
    ucvtf s0, w10
    ubfx w10, w9, #8, #8
    ucvtf s1, w10
    and w10, w9, #255
    ucvtf s2, w10
    KS s3, 255.0
    fdiv s0, s0, s3
    fdiv s1, s1, s3
    fdiv s2, s2, s3
.endm
; Starter.createParticle(d0-d2 velocity). x20 = FS, x21 = FX, x22 = pg
spark_from:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    ldrb w0, [x21, #FX_NCOL]
    cmp w0, #1
    csinc w0, w0, wzr, hs
    bl eb
    ADR x9, black
    ldrb w10, [x21, #FX_NCOL]
    add x11, x21, #FX_COLOR
    cmp w10, #0
    csel x9, x9, x11, eq
    ldr w9, [x9, w0, uxtw #2]
    RGBF
    stp s0, s1, [sp, #40]
    str s2, [sp, #48]
    mov w1, #0
    ldrb w0, [x21, #FX_NFADE]
    cbz w0, 1f
    bl eb
    add x9, x21, #FX_FADE
    ldr w9, [x9, w0, uxtw #2]
    RGBF
    stp s0, s1, [sp, #52]
    str s2, [sp, #60]
    mov w1, #F_FADE
1:  ldrb w9, [x21, #FX_TRAIL]
    orr w10, w1, #F_TRAIL
    cmp w9, #0
    csel w1, w1, w10, eq
    ldrb w9, [x21, #FX_TWINKLE]
    orr w10, w1, #F_TWINKLE
    cmp w9, #0
    csel w1, w1, w10, eq
    ldp d3, d4, [sp, #16]
    ldr d5, [sp, #32]
    ldp d0, d1, [x20, #FS_AT]
    ldr d2, [x20, #FS_AT+16]
    add x2, sp, #40
    add x3, sp, #52
    bl make_spark
    ldp x29, x30, [sp], #80
    ret

; Starter.createParticleBall(d8 speed, w24 steps)
spark_ball:
    str x30, [sp, #-16]!
    neg w25, w24                    ; y
1:  neg w26, w24                    ; x
2:  neg w27, w24                    ; z
3:
.macro JITTER r, w
    bl ed
    fmov d4, d0
    bl ed
    fsub d0, d4, d0
    fmov d1, #0.5
    fmul d0, d0, d1
    scvtf d1, \w
    fadd \r, d1, d0
.endm
    JITTER d9, w26
    JITTER d10, w25
    JITTER d11, w27
    bl eg
    KD d1, 0.05
    fmul d0, d0, d1
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d1, d1, d2
    fmul d2, d11, d11
    fadd d1, d1, d2
    fsqrt d1, d1
    fdiv d1, d1, d8
    fadd d3, d1, d0
    fdiv d0, d9, d3
    fdiv d1, d10, d3
    fdiv d2, d11, d3
    bl spark_from
    cmp w25, w24
    b.eq 4f
    cmn w25, w24
    b.eq 4f
    cmp w26, w24
    b.eq 4f
    cmn w26, w24
    b.eq 4f
    add w27, w27, w24, lsl #1
    sub w27, w27, #1
4:  add w27, w27, #1
    cmp w27, w24
    b.le 3b
    add w26, w26, #1
    cmp w26, w24
    b.le 2b
    add w25, w25, #1
    cmp w25, w24
    b.le 1b
    ldr x30, [sp], #16
    ret

; Starter.createParticleShape(x23 points, w24 how many, d9 modifier), speed 0.5
spark_shape:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    fmov d8, #0.5
    ldp d0, d1, [x23]
    fmul d0, d0, d8
    fmul d1, d1, d8
    movi d2, #0
    bl spark_from
    bl ef
    KS s1, 3.1415927410125732
    fmul s0, s0, s1
    fcvt d10, s0                    ; base
    mov w25, #0                     ; step
1:  scvtf s0, w25
    KS s1, 3.1415927410125732
    fmul s0, s0, s1
    fcvt d0, s0
    fmul d0, d0, d9
    fadd d0, d10, d0
    str d0, [sp, #16]
    bl _sin
    str d0, [sp, #24]
    ldr d0, [sp, #16]
    bl _cos
    str d0, [sp, #32]
    mov w26, #1                     ; the point
2:  fmov d11, #0.25                 ; sub
3:  add x9, x23, w26, uxtw #4
    ldp d0, d1, [x9, #-16]
    ldp d2, d3, [x9]
    fsub d2, d2, d0
    fmul d2, d2, d11
    fadd d0, d0, d2
    fmul d0, d0, d8
    fsub d3, d3, d1
    fmul d3, d3, d11
    fadd d1, d1, d3
    fmul d13, d1, d8                ; ya
    ldp d3, d4, [sp, #24]
    fmul d14, d0, d3                ; za
    fmul d12, d0, d4                ; xa
    fneg d0, d12
    fmov d1, d13
    fneg d2, d14
    bl spark_from
    fmov d0, d12
    fmov d1, d13
    fmov d2, d14
    bl spark_from
    fmov d0, #0.25
    fadd d11, d11, d0
    fmov d0, #1.0
    fcmp d11, d0
    b.ls 3b
    add w26, w26, #1
    cmp w26, w24
    b.lo 2b
    add w25, w25, #1
    cmp w25, #3
    b.lo 1b
    ldp x29, x30, [sp], #48
    ret

; 70 sparks upwards
spark_burst:
    str x30, [sp, #-16]!
    bl eg
    KD d1, 0.05
    fmul d8, d0, d1
    bl eg
    KD d1, 0.05
    fmul d9, d0, d1
    mov w25, #70
1:
.irp n, 0, 16
    bl eg
    KD d1, 0.15
    fmul d0, d0, d1
    ldr d1, [x20, #FS_V+\n]
    fmov d2, #0.5
    fmul d1, d1, d2
    fadd d0, d1, d0
.if \n == 0
    fadd d10, d0, d8
.else
    fadd d11, d0, d9
.endif
.endr
    bl ed
    fmov d2, #0.5
    fmul d0, d0, d2
    ldr d1, [x20, #FS_V+8]
    fmul d1, d1, d2
    fadd d1, d1, d0
    fmov d0, d10
    fmov d2, d11
    bl spark_from
    subs w25, w25, #1
    b.ne 1b
    ldr x30, [sp], #16
    ret

; the sound w0 S_* at x20's place, loud, pitch s4
start_sound:
    mov w1, #CAT_AMBIENT
    ldp d0, d1, [x20, #FS_AT]
    ldr d2, [x20, #FS_AT+16]
    fmov s3, #20.0
; plays sound w0 S_* in category w1 at d0-d2, volume s3, pitch s4
snd:
    ADR x9, sounds
    ldrh w0, [x9, w0, uxtw #1]
    cbz w0, 1f
    sub w0, w0, #1
    ADR x9, pg
    ldr x9, [x9, #G_SOUND]
    cbz x9, 1f
    br x9
1:  ret

tick_starters:
    ENTER PO_SIZE
    ADR x22, pg
    ADR x20, starts
    mov x19, x20                    ; kept
    ldr w28, [x22, #G_NSTART]
    str wzr, [x22, #G_NSTART]
1:  ldr w9, [x20, #FS_LIFE]
    tbnz w9, #31, 7f
    cbnz w9, 2f
    ldr w9, [x20, #FS_SOUND]
    cbz w9, 2f
    ldr w10, [x20, #FS_N]
    cmp w10, #3
    cset w11, hs
    add x12, x20, #FS_FX
11: ldrb w13, [x12], #FX_SIZE
    cmp w13, #1
    csinc w11, w11, wzr, ne
    subs w10, w10, #1
    b.ne 11b
    lsl w11, w11, #1
    add w11, w11, w9
    add w23, w11, #S_BLAST-1        ; near, far, large near, large far
    bl ef
    KS s1, 0.1
    fmul s0, s0, s1
    KS s1, 0.95
    fadd s4, s1, s0
    mov w0, w23
    bl start_sound
2:  ldr w9, [x20, #FS_LIFE]
    tbnz w9, #0, 7f
    lsr w9, w9, #1
    ldr w10, [x20, #FS_N]
    cmp w9, w10
    b.hs 7f
    add x21, x20, #FS_FX
    mov w10, #FX_SIZE
    umaddl x21, w9, w10, x21
    ldrb w9, [x21, #FX_SHAPE]
    cmp w9, #1
    b.hi 3f
    fmov d8, #0.25
    fmov d0, #0.5
    fcsel d8, d0, d8, eq
    mov w24, #2
    lsl w24, w24, w9
    bl spark_ball
    b 6f
3:  cmp w9, #3
    b.hi 5f
    b.eq 4f
    ADR x23, star
    mov w24, #6
    KD d9, 0.34
    bl spark_shape
    b 6f
4:  ADR x23, creeper
    mov w24, #12
    KD d9, 0.034
    bl spark_shape
    b 6f
5:  bl spark_burst
6:  ADR x1, _pt_simple              ; the flash
    mov x0, sp
    mov x2, #PO_SIZE
    bl _memcpy
    ldr w9, [x21, #FX_COLOR]
    ldrb w10, [x21, #FX_NCOL]
    MOV32 w11, 0x1E1B1B
    cmp w10, #0
    csel w9, w11, w9, eq
    RGBF
    lsr w10, w9, #24
    ucvtf s4, w10
    fdiv s3, s4, s3
    stp s0, s1, [sp, #PO_COLOR]
    stp s2, s3, [sp, #PO_COLOR+8]
    ldp d0, d1, [x20, #FS_AT]
    ldr d2, [x20, #FS_AT+16]
    movi d3, #0
    movi d4, #0
    movi d5, #0
    mov w0, #T_FLASH
    mov x1, sp
    bl _pt_create
7:  ldp w9, w10, [x20, #FS_LIFE]
    add w9, w9, #1
    str w9, [x20, #FS_LIFE]
    cmp w9, w10
    b.le 8f
    ldr w9, [x20, #FS_TWINKLE]
    cbz w9, 81f
    ldr w23, [x20, #FS_SOUND]
    cbz w23, 81f
    bl ef
    KS s1, 0.15
    fmul s0, s0, s1
    KS s1, 0.9
    fadd s4, s1, s0
    add w0, w23, #S_TWINKLE-1
    bl start_sound
    b 81f
8:  cmp x19, x20
    b.eq 82f
    mov x0, x19
    mov x1, x20
    mov x2, #FS_SIZE
    bl _memcpy
82: add x19, x19, #FS_SIZE
    ldr w9, [x22, #G_NSTART]
    add w9, w9, #1
    str w9, [x22, #G_NSTART]
81: add x20, x20, #FS_SIZE
    subs w28, w28, #1
    b.ne 1b
    LEAVE

; ---------------------------------------------------------------- start
.set TM_HASH, 0
.set TM_PIX, 8                      ; malloc'd RGBA8
.set TM_W, 16                       ; u16 w, h as in the file
.set TM_SIZE, 24
.zerofill __DATA,__bss,sprtmp,MAXSPR*TM_SIZE,3
.set ATLASW, 2048
.set MAXAH, 16384                   ; the tallest texture the GPU takes

.set IN_PATH, 0                     ; 256
.set IN_JV, 256
.set IN_NAME, 288                   ; 128
.set IN_LEN, 416
.set IN_TMP, 432
.set IN_SIZE, 448
; regnames(): the registry's numbers. After _pack_open
regnames:
    ENTER
    ADR x0, fromreg
    mov x1, #MAXREG
    bl _bzero
    mov w19, #0
1:  ADR x9, types
    mov w10, #TY_SIZE
    umaddl x9, w19, w10, x9
    ldr x1, [x9]
    CSTR x0, "minecraft:particle_type"
    bl _reg_find
    add w19, w19, #1
    cmp w0, #MAXREG
    b.hs 2f
    ADR x9, fromreg
    strb w19, [x9, w0, uxtw]
2:  cmp w19, #NT
    b.ne 1b
    ADR x9, regready
    mov w10, #1
    str w10, [x9]
    LEAVE
; _pt_init() -> w0 sprites found: 0 without the game's jar, then only pieces of blocks and items are drawn.
; After _blocks_init, _assets_open, _model_init, _bc_init and _jm_init. Once more after the pack changed.
FN _pt_init
    ENTER IN_SIZE
    ADR x22, pg
    ldr x0, [x22, #G_ATLAS]
    bl _free
    ldr x19, [x22, #G_BODY]
    ldr x20, [x22, #G_SOUND]
    ldr w21, [x22, #G_LEVEL]
    mov x0, x22
    mov x1, #G_SIZEOF
    bl _bzero
    str x19, [x22, #G_BODY]
    str x20, [x22, #G_SOUND]
    str w21, [x22, #G_LEVEL]
    MOV32 w0, 0x70617274
    MOV32 w1, 0x6c657665
    MOV32 w2, 0x7370656c
    MOV32 w3, 0x73656564
    bl _pt_seed
    ADR x0, sprites
    mov x1, #MAXSPR*SP_SIZE
    bl _bzero
    bl regnames
    ; the sounds'
    mov w19, #0
3:  ADR x9, sndnames
    ldr x0, [x9, w19, uxtw #3]
    bl _snd_find
    add w19, w19, #1
    add w0, w0, #1
    ADR x9, sounds
    strh w0, [x9, w19, uxtw #1]
    cmp w19, #NS-1
    b.ne 3b
    ; the textures of every type, in the order of its file
    mov w19, #0                     ; type
    mov w20, #0                     ; end of setspr
4:  ADR x9, sets
    add x23, x9, w19, uxtw #2
    strh w20, [x23]
    strh wzr, [x23, #2]
    ADR x9, types
    mov w10, #TY_SIZE
    umaddl x9, w19, w10, x9
    ldr x9, [x9]
    add x9, x9, #10                 ; without "minecraft:"
    str x9, [sp, #-16]!
    add x0, sp, #16+IN_PATH
    mov x1, #256
    CSTR x2, "assets/minecraft/particles/%s.json"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #IN_PATH
    add x1, sp, #IN_LEN
    bl _assets_read
    cbz x0, 8f
    mov x24, x0
    mov w25, #0
5:  str x25, [sp, #-16]!
    add x0, sp, #16+IN_PATH
    mov x1, #256
    CSTR x2, "textures|%d"
    bl _snprintf
    add sp, sp, #16
    mov x0, x24
    ldr x1, [sp, #IN_LEN]
    add x2, sp, #IN_PATH
    add x3, sp, #IN_JV
    bl _json_find
    cmp w0, #1
    b.ne 7f
    add x0, sp, #IN_JV
    add x1, sp, #IN_NAME
    mov x2, #128
    bl _json_str
    cmp w0, #0
    b.le 6f
    cmp w20, #MAXSET
    b.hs 7f
    add x0, sp, #IN_NAME
    bl sprite_in
    tbnz w0, #31, 6f
    ADR x9, setspr
    strh w0, [x9, w20, uxtw #1]
    add w20, w20, #1
    ldrh w9, [x23, #2]
    add w9, w9, #1
    strh w9, [x23, #2]
6:  add w25, w25, #1
    b 5b
7:  mov x0, x24
    bl _free
8:  add w19, w19, #1
    cmp w19, #NT
    b.ne 4b
    bl atlas_pack
    ; the item types with a fixed item
    CSTR x0, "item/slime_ball"
    mov w1, #T_ITEM_SLIME
    bl fixed_item
    CSTR x0, "item/snowball"
    mov w1, #T_ITEM_SNOWBALL
    bl fixed_item
    CSTR x0, "block/cobweb"
    mov w1, #T_ITEM_COBWEB
    bl fixed_item
    bl states_init
    mov w9, #1
    str w9, [x22, #G_READY]
    ldr w0, [x22, #G_NSPRITE]
    LEAVE

fixed_item:
    stp x30, x1, [sp, #-16]!
    bl _model_tile_find
    ldp x30, x1, [sp], #16
    add w0, w0, #1
    ADR x9, itemtile
    strh w0, [x9, w1, uxtw #1]
    ret

; x0 = "minecraft:name" -> w0 its sprite number, read on first sight; -1 when there are too many. x22 = pg
sprite_in:
    ENTER 288
    mov x19, x0
    mov x1, #':'
    bl _strchr
    cmp x0, #0
    csinc x19, x19, x0, eq          ; behind the colon
    MOV64 x20, 0xcbf29ce484222325
    MOV64 x9, 0x100000001b3
    mov x10, x19
1:  ldrb w11, [x10], #1
    cbz w11, 2f
    eor x20, x20, x11
    mul x20, x20, x9
    b 1b
2:  ldr w21, [x22, #G_NSPRITE]
    ADR x23, sprtmp
    mov w0, #0
3:  cmp w0, w21
    b.eq 4f
    ldr x9, [x23], #TM_SIZE
    cmp x9, x20
    b.eq 9f
    add w0, w0, #1
    b 3b
4:  mov w0, #-1
    cmp w21, #MAXSPR
    b.hs 9f
    add w9, w21, #1
    str w9, [x22, #G_NSPRITE]
    str x20, [x23, #TM_HASH]
    stp xzr, xzr, [x23, #TM_PIX]
    str x19, [sp, #-16]!
    add x0, sp, #32
    mov x1, #256
    CSTR x2, "assets/minecraft/textures/particle/%s.png"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #16
    mov x1, sp
    bl _assets_read
    cbz x0, 8f
    mov x24, x0
    ldr x1, [sp]
    add x2, sp, #4
    add x3, sp, #8
    bl _png_decode
    mov x25, x0
    mov x0, x24
    bl _free
    cbz x25, 8f
    ldp w9, w10, [sp, #4]
    cmp w9, #ATLASW
    b.hs 7f
    cmp w10, #4096
    b.hi 7f
    str x25, [x23, #TM_PIX]
    strh w9, [x23, #TM_W]
    strh w10, [x23, #TM_W+2]
    b 8f
7:  mov x0, x25
    bl _free
8:  mov w0, w21
9:  LEAVE

; places the pictures by falling height and copies them
atlas_pack:
    ENTER
    ldr w19, [x22, #G_NSPRITE]
    mov w9, #ATLASW
    str w9, [x22, #G_AW]
    cbz w19, 9f
    mov w20, #512                   ; the height looked for
    mov w21, #0                     ; x
    mov w23, #0                     ; y
    mov w24, #0                     ; height of the shelf
1:  ADR x9, sprtmp
    ADR x10, sprites
    mov w11, w19
2:  ldr x12, [x9, #TM_PIX]
    cbz x12, 5f
    ldrh w12, [x9, #TM_W]
    ldrh w13, [x9, #TM_W+2]
    mov w14, #1                     ; frames: a strip of squares
    udiv w15, w13, w12
    msub w16, w15, w12, w13
    cmp w16, #0
    csel w14, w15, w14, eq
    cmp w14, #0
    csinc w14, w14, wzr, ne
    cmp w14, #1
    csel w13, w13, w12, eq          ; height of one
    cmp w13, w20
    b.ne 5f
    add w15, w12, #1
    mul w15, w15, w14
    cmp w15, #ATLASW
    b.hi 5f
    add w16, w21, w15
    cmp w16, #ATLASW
    b.ls 3f
    add w23, w23, w24
    add w23, w23, #1
    mov w21, #0
    mov w24, #0
3:  add w16, w23, w20               ; a pack's large pictures: what has no room is left out
    mov w17, #MAXAH-16
    cmp w16, w17
    b.hi 5f
    cmp w24, #0
    csel w24, w20, w24, eq
    strh w21, [x10, #SP_X]
    strh w23, [x10, #SP_X+2]
    strh w12, [x10, #SP_W]
    strh w13, [x10, #SP_W+2]
    str w14, [x10, #SP_FRAMES]
    add w21, w21, w15
5:  add x9, x9, #TM_SIZE
    add x10, x10, #SP_SIZE
    subs w11, w11, #1
    b.ne 2b
    subs w20, w20, #1
    b.ne 1b
    add w23, w23, w24
    add w23, w23, #15
    and w23, w23, #~15
    str w23, [x22, #G_AH]
    cbz w23, 9f
    mov w0, w23
    mov x1, #ATLASW*4
    bl _calloc
    str x0, [x22, #G_ATLAS]
    mov x28, x0
    ADR x25, sprtmp
    ADR x26, sprites
6:  ldr x20, [x25, #TM_PIX]
    cbz x20, 8f
    cbz x28, 71f
    ldrh w9, [x26, #SP_X]
    ldrh w10, [x26, #SP_X+2]
    ldrh w11, [x26, #SP_W]
    cbz w11, 71f
    ldr w13, [x26, #SP_FRAMES]
    add x21, x28, x10, lsl #13      ; ATLASW * 4
    add x21, x21, x9, lsl #2
    mov x0, x20
    mov w14, w13
61: ldrh w12, [x26, #SP_W+2]
    mov x15, x21
62: mov w16, w11
    mov x17, x15
63: ldr w9, [x0], #4
    str w9, [x17], #4
    subs w16, w16, #1
    b.ne 63b
    add x15, x15, #ATLASW*4
    subs w12, w12, #1
    b.ne 62b
    add x21, x21, x11, lsl #2       ; the next frame beside it
    add x21, x21, #4
    subs w14, w14, #1
    b.ne 61b
71: mov x0, x20
    bl _free
    str xzr, [x25, #TM_PIX]
8:  add x25, x25, #TM_SIZE
    add x26, x26, #SP_SIZE
    subs w19, w19, #1
    b.ne 6b
9:  LEAVE

; _pt_atlas(u32 *w, u32 *h) -> RGBA8 pixels, not premultiplied, or NULL without a jar. They stay.
FN _pt_atlas
    ADR x9, pg
    ldp w10, w11, [x9, #G_AW]
    str w10, [x0]
    str w11, [x1]
    ldr x0, [x9, #G_ATLAS]
    ret

; _pt_seed(engine, level, spell, seeds): the seeds of the four randoms. _pt_init sets Horizon's.
FN _pt_seed
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    str x3, [sp, #32]
    mov x1, x0
    ADR x0, pg+G_RAND
    bl _lr_seed
    ADR x0, pg+G_LRAND
    ldr x1, [sp, #16]
    bl _lr_seed
    ADR x0, pg+G_SRAND
    ldr x1, [sp, #24]
    bl _lr_seed
    ADR x0, pg+G_SEEDS
    ldr x1, [sp, #32]
    bl _lr_seed
    ldp x29, x30, [sp], #48
    ret

; _pt_clear(): nothing lives any more. For another world.
FN _pt_clear
    ADR x9, pg
    str xzr, [x9, #G_NLIVE]         ; and those that wait
    stp wzr, wzr, [x9, #G_NFREE]
    str wzr, [x9, #G_NEMIT]
    str wzr, [x9, #G_NBLAST]
    str wzr, [x9, #G_NELDER]
    str wzr, [x9, #G_NSTART]
    ret
; _pt_count() -> w0 particles alive
FN _pt_count
    ADR x9, pg
    ldr w0, [x9, #G_NLIVE]
    ret
; _pt_level(w0 option: 0 all, 1 decreased, 2 minimal)
FN _pt_level
    ADR x9, pg
    str w0, [x9, #G_LEVEL]
    ret
; _pt_set_sound(fn with the arguments of _se_play, or NULL)
FN _pt_set_sound
    ADR x9, pg
    str x0, [x9, #G_SOUND]
    ret
; _pt_set_body(fn(w0 entity id, double out[5]) -> 1 and its feet, width and height, or 0 when it is gone)
FN _pt_set_body
    ADR x9, pg
    str x0, [x9, #G_BODY]
    ret
; _pt_view(const double camera[3], const double eye[3] while the player looks through a spyglass else NULL,
;          const double feet[3] or NULL without a player, d0 the player's upward speed)
FN _pt_view
    ADR x9, pg
    ldp d1, d2, [x0]
    ldr d3, [x0, #16]
    stp d1, d2, [x9, #G_CAM]
    str d3, [x9, #G_CAM+16]
    cmp x1, #0
    cset w10, ne
    str w10, [x9, #G_SCOPE]
    cbz x1, 1f
    ldp d1, d2, [x1]
    ldr d3, [x1, #16]
    stp d1, d2, [x9, #G_EYE]
    str d3, [x9, #G_EYE+16]
1:  cmp x2, #0
    cset w10, ne
    str w10, [x9, #G_HASFEET]
    cbz x2, 2f
    ldp d1, d2, [x2]
    ldr d3, [x2, #16]
    stp d1, d2, [x9, #G_FEET]
    str d3, [x9, #G_FEET+16]
    str d0, [x9, #G_FEETVY]
2:  ret
; _pt_elder(const i32 **ticks) -> w0 elder guardians to show, and the ticks each has left
FN _pt_elder
    ADR x9, pg
    add x10, x9, #G_ELDER
    str x10, [x0]
    ldr w0, [x9, #G_NELDER]
    ret

; ---------------------------------------------------------------- one frame
; PQ, one camera-facing quad for the GPU. Corners: centre + d0 (u1 v1), + d1 (u1 v0), - d0 (u0 v0), - d1 (u0 v1)
.set PQ_CENTER, 0                   ; f32[3] from the camera
.set PQ_TEX, 12                     ; u32 tile id, or 0x80000000: the particle atlas; + 0x40000000 after the water
.set PQ_D0, 16                      ; f32[3]
.set PQ_COLOR, 28                   ; u8 r g b a
.set PQ_D1, 32                      ; f32[3]
.set PQ_LIGHT, 44                   ; u8 sky, block: 0..240
.set PQ_UV, 48                      ; f32 u0 v0 u1 v1
.set PQ_SIZE, 64

.set Q_C0, 96                        ; corners of a quad facing the camera, size 1
.set Q_C1, 112
.set Q_R, 128
.set Q_U, 144
.set Q_PL, 240                       ; the view's planes, x y z d with 8 lanes each
.set Q_CEN, 160
.set Q_UV, 176
.set Q_COL, 192                     ; colour, light
.set Q_CNT, 200
.set Q_CULL, 208
.set Q_X, 216
.set Q_TMP, 0                     ; 96
.set Q_SIZE, 368
.zerofill __DATA,__bss,behind,MAXLIVE*2,3

; _pt_quads(PQ *out, w1 room, const double camera[3], const float viewproj[16] of positions from the camera or
;           NULL, u32 count[2], s0 yaw, s1 pitch in degrees, s2 part of the tick) -> w0 quads written
; count: those before the water and, behind them in out, those after it. Nothing is touched but count when
; no particle lives. What does not fit is left out.
FN _pt_quads
    ADR x9, pg
    ldr w10, [x9, #G_NLIVE]
    cbnz w10, 1f
    str xzr, [x4]
    mov w0, #0
    ret
1:  ENTER Q_SIZE
    mov x28, sp
    mov x22, x9
    mov w24, w10
    mov x20, x0
    mov w21, w1
    ldp d8, d9, [x2]
    ldr d10, [x2, #16]
    fmov s11, s2
    fcvt d12, s2
    str x4, [x28, #Q_CNT]
    str x3, [x28, #Q_CULL]
    str x0, [x28, #Q_X]
    fmov s3, s0
    fmov s0, s1
    fmov s1, s3
    add x0, x28, #Q_TMP
    bl _mat_view
    add x9, x28, #Q_TMP
    ld4 {v0.4s-v3.4s}, [x9]         ; right, up, back
    mov v0.s[3], wzr
    fsub v4.4s, v0.4s, v1.4s
    fadd v5.4s, v0.4s, v1.4s
    stp q4, q5, [x28, #Q_C0]
    stp q0, q1, [x28, #Q_R]
    ldr x1, [x28, #Q_CULL]
    cbz x1, 2f
    str q2, [x28, #Q_CEN]
    add x0, x28, #Q_TMP
    bl _frustum_extract
    ldr q2, [x28, #Q_CEN]
    fmov v3.4s, #-3.0
    fmul v2.4s, v2.4s, v3.4s        ; 3 blocks forward
    add x9, x28, #Q_TMP
    ld4 {v16.4s-v19.4s}, [x9], #64
    ld4 {v20.2s-v23.2s}, [x9]
    fmla v19.4s, v16.4s, v2.s[0]    ; seen from 3 blocks further back
    fmla v19.4s, v17.4s, v2.s[1]
    fmla v19.4s, v18.4s, v2.s[2]
    fmla v23.2s, v20.2s, v2.s[0]
    fmla v23.2s, v21.2s, v2.s[1]
    fmla v23.2s, v22.2s, v2.s[2]
    stp q16, q20, [x28, #Q_PL]
    stp q17, q21, [x28, #Q_PL+32]
    stp q18, q22, [x28, #Q_PL+64]
    stp q19, q23, [x28, #Q_PL+96]
2:  ADR x23, live
    ADR x25, recs
    ADR x26, behind
    mov x27, x26
3:  ldrh w9, [x23, #8]
    add x9, x25, x9, lsl #P_SHIFT
    prfm pldl1keep, [x9]
    prfm pldl1keep, [x9, #128]
    ldrh w19, [x23], #2
    add x19, x25, x19, lsl #P_SHIFT
    ldrh w15, [x19, #P_FLAGS]
    tbnz w15, #6, 5f                ; F_HIDE
    ldr w14, [x19, #P_SPR]
    cmn w14, #1
    b.eq 5f
    ldr x9, [x28, #Q_CULL]
    cbz x9, 31f
    ldp d0, d1, [x19, #P_POS]
    ldr d2, [x19, #P_POS+16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    ldp q16, q20, [x28, #Q_PL]
    ldp q17, q21, [x28, #Q_PL+32]
    ldp q18, q22, [x28, #Q_PL+64]
    ldp q19, q23, [x28, #Q_PL+96]
    fmla v19.4s, v16.4s, v0.s[0]
    fmla v23.4s, v20.4s, v0.s[0]
    fmla v19.4s, v17.4s, v1.s[0]
    fmla v23.4s, v21.4s, v1.s[0]
    fmla v19.4s, v18.4s, v2.s[0]
    fmla v23.4s, v22.4s, v2.s[0]
    fcmge v19.4s, v19.4s, #0.0
    fcmge v23.4s, v23.4s, #0.0
    and v19.16b, v19.16b, v23.16b
    uminv s19, v19.4s
    fmov w9, s19
    cbz w9, 5f
31: tbz w15, #11, 32f               ; F_TWINKLE
    ldp w9, w10, [x19, #P_AGE]
    mov w11, #3
    sdiv w12, w10, w11
    cmp w9, w12
    b.lt 32f
    add w9, w9, w10
    sdiv w9, w9, w11
    tbnz w9, #0, 5f
32: ldrb w9, [x19, #P_TYPE]
    cmp w9, #T_SHRIEK
    b.ne 33f
    ldr w9, [x19, #P_X]             ; it waits
    cmp w9, #0
    b.gt 5f
33: tbnz w14, #29, 34f
    ADR x9, sprites
    add x9, x9, w14, uxtw #4
    ldrh w9, [x9, #SP_W]
    cbz w9, 5f                      ; no picture
34: tbnz w15, #13, 4f               ; F_GLASS
    bl quad1
    b 5f
4:  ldrh w9, [x23, #-2]
    strh w9, [x27], #2
5:  subs w24, w24, #1
    b.ne 3b
    ldr x9, [x28, #Q_X]
    sub x9, x20, x9
    lsr x9, x9, #6
    str w9, [x28, #Q_X+8]
    cmp x26, x27
    b.eq 7f
6:  ldrh w19, [x26], #2
    add x19, x25, x19, lsl #P_SHIFT
    bl quad1
    cmp x26, x27
    b.ne 6b
7:  ldr x9, [x28, #Q_X]
    sub x9, x20, x9
    lsr x0, x9, #6
    ldr w9, [x28, #Q_X+8]
    sub w10, w0, w9
    ldr x11, [x28, #Q_CNT]
    stp w9, w10, [x11]
    LEAVE

; writes the quads of x19. x20 = where, w21 = room, x28 = Q, d8-d10 camera, s11 d12 part of the tick
quad1:
    cmp w21, #2
    b.hs 1f
    ret
1:  str x30, [sp, #-16]!
    ldp d0, d1, [x19, #P_PREV]
    ldr d2, [x19, #P_PREV+16]
    ldp d3, d4, [x19, #P_POS]
    ldr d5, [x19, #P_POS+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d12
    fmul d4, d4, d12
    fmul d5, d5, d12
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    stp s0, s1, [x28, #Q_CEN]
    str s2, [x28, #Q_CEN+8]
    ; the size
    ldp w9, w10, [x19, #P_AGE]
    scvtf s4, w9
    scvtf s5, w10
    fadd s6, s4, s11                ; age + part
    fdiv s7, s6, s5                 ; t
    ldr s13, [x19, #P_SIZE]
    fmov s3, #1.0
    movi d2, #0
    ldrb w9, [x19, #P_CURVE]
    cbz w9, 20f
    cmp w9, #C_FLAME
    b.eq 12f
    b.hi 13f
    fmov s0, #31.0                  ; C_GROW
    fadd s0, s0, s3
    fmul s0, s7, s0
11: fmaxnm s0, s0, s2
    fminnm s0, s0, s3
    fmul s13, s13, s0
    b 20f
12: fmul s0, s7, s7
    fmov s1, #0.5
    fmul s0, s0, s1
    fsub s0, s3, s0
    fmul s13, s13, s0
    b 20f
13: cmp w9, #C_PORTAL
    b.hi 14f
    b.eq 17f
131:
    fsub s0, s3, s7
    fcsel s0, s0, s7, eq            ; C_LAVA with t itself
    fmul s0, s0, s0
    fsub s0, s3, s0
    fmul s13, s13, s0
    b 20f
17: ldp d0, d1, [x19, #P_X]         ; those of a portal that looks like a wormhole are there, but not seen
    ldr d2, [x19, #P_X+16]
    stp s6, s7, [x28, #Q_TMP]
    GOT x16, _wh_hides
    blr x16
    ldp s6, s7, [x28, #Q_TMP]
    fmov s3, #1.0
    movi d2, #0
    cbnz w0, 18f
    cmp w0, w0
    b 131b
18: fmov s13, s2
    b 20f
14: cmp w9, #C_SHRIEK
    b.eq 15f
    b.hi 16f
    fmov s0, #1.5                   ; C_REVERSE
    fmul s0, s5, s0
    fdiv s0, s6, s0
    fsub s0, s3, s0
    fmul s13, s13, s0
    b 20f
15: fmov s0, #0.75
    fmul s0, s7, s0
    b 11b
16: stp s6, s7, [x28, #Q_TMP]       ; C_FLASH
    fsub s0, s6, s3
    fmov s1, #0.25
    fmul s0, s0, s1
    KS s1, 3.1415927410125732
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    KS s1, 7.1
    fmul s13, s1, s0
    ldp s6, s7, [x28, #Q_TMP]
    fmov s3, #1.0
    movi d2, #0
20: ; the colour
    ldr q0, [x19, #P_RGBA]
    ldrb w9, [x19, #P_TYPE]
    ldrb w10, [x19, #P_BEH]
    cmp w9, #T_FLASH
    b.ne 21f
    fsub s1, s6, s3
    fmov s4, #0.25
    fmul s1, s1, s4
    fmov s4, #0.5
    fmul s1, s1, s4
    KS s4, 0.6
    fsub s1, s4, s1
    mov v0.s[3], v1.s[0]
21: cmp w10, #B_FLY
    b.ne 23f
    mov v0.s[3], v3.s[0]
    cmp w9, #T_VAULT_CONNECTION
    b.ne 23f
    fmov s1, #0.25
    fsub s4, s7, s1
    fsub s1, s3, s1
    fdiv s4, s4, s1
    fmaxnm s4, s4, s2
    fminnm s4, s4, s3
    KS s1, 0.6
    fmul s1, s1, s4
    mov v0.s[3], v1.s[0]
23: cmp w10, #B_SHRIEK
    b.ne 24f
    fmaxnm s1, s7, s2
    fminnm s1, s1, s3
    fsub s1, s3, s1
    mov v0.s[3], v1.s[0]
24: cmp w9, #T_DUST_COLOR_TRANSITION
    b.ne 25f
    fadd s1, s5, s3
    fdiv s1, s6, s1
    ldr q16, [x19, #P_X]            ; from, and to behind it
    ldur q17, [x19, #P_X+12]
    fsub v17.4s, v17.4s, v16.4s
    fmul v17.4s, v17.4s, v1.s[0]
    fadd v16.4s, v16.4s, v17.4s
    mov v16.s[3], v0.s[3]
    mov v0.16b, v16.16b
25: movi v16.4s, #0
    fmov v17.4s, #1.0
    fmaxnm v0.4s, v0.4s, v16.4s
    fminnm v0.4s, v0.4s, v17.4s
    KS s1, 255.0
    fmul v0.4s, v0.4s, v1.s[0]
    fcvtzu v0.4s, v0.4s
    xtn v0.4h, v0.4s
    xtn v0.8b, v0.8h
    str s0, [x28, #Q_COL]
    ; the light
    ldrb w10, [x19, #P_WORLD]
    and w9, w10, #0xf0
    ubfiz w10, w10, #4, #4
    ldrb w11, [x19, #P_LIGHT]
    cbz w11, 39f
    cmp w11, #L_BLOCK15
    b.eq 32f
    b.hi 33f
    mov w9, #240                    ; L_FULL
32: mov w10, #240
    b 39f
33: cmp w11, #L_AGE4
    b.eq 35f
    b.hi 36f
    fmov s0, s7                     ; L_AGE
34: fmaxnm s0, s0, s2
    fminnm s0, s0, s3
    KS s1, 240.0
    fmul s0, s0, s1
    fcvtzu w11, s0
    add w10, w10, w11
    mov w11, #240
    cmp w10, w11
    csel w10, w10, w11, lo
    b 39f
35: ldr w11, [x19, #P_AGE]
    scvtf s0, w11
    fdiv s0, s0, s5
    fmul s0, s0, s0
    fmul s0, s0, s0
    b 34b
36: fmaxnm s0, s7, s2               ; L_FIREFLY
    fminnm s0, s0, s3
    KS s1, 0.1
    KS s2, 0.3
    bl fade_amount
    KS s1, 255.0
    fmul s0, s1, s0
    fcvtzu w10, s0
    mov w9, #0
39: orr w9, w9, w10, lsl #8
    str w9, [x28, #Q_COL+4]
    ; the picture
    ldr w9, [x19, #P_SPR]
    ldr q0, [x19, #P_UV]
    tbz w9, #29, 41f
    bic w9, w9, #SPR_TILE
    b 42f
41: ADR x10, sprites
    add x10, x10, w9, uxtw #4
    ldrh w11, [x10, #SP_X]
    ldrh w12, [x10, #SP_X+2]
    ldrh w13, [x10, #SP_W]
    ldrh w14, [x10, #SP_W+2]
    ldr w15, [x10, #SP_FRAMES]
    cmp w15, #1
    b.ls 411f
    ldr w16, [x22, #G_TICKS]
    udiv w17, w16, w15
    msub w16, w17, w15, w16
    add w17, w13, #1
    madd w11, w16, w17, w11
411:
    fmov s1, w11
    mov v1.s[1], w12
    mov v1.d[1], v1.d[0]
    fmov s2, w13
    mov v2.s[1], w14
    mov v2.d[1], v2.d[0]
    ucvtf v1.4s, v1.4s
    ucvtf v2.4s, v2.4s
    fmul v0.4s, v0.4s, v2.4s
    fadd v0.4s, v0.4s, v1.4s
    ldr d1, [x22, #G_AW]
    ucvtf v1.2s, v1.2s
    mov v1.d[1], v1.d[0]
    fdiv v0.4s, v0.4s, v1.4s
    mov w9, #0x80000000
42: ldrh w10, [x19, #P_FLAGS]
    ubfx w10, w10, #13, #1          ; F_GLASS
    orr w9, w9, w10, lsl #30
    str q0, [x28, #Q_UV]
    str w9, [x28, #Q_CEN+12]
    ; the corners
    ldrb w9, [x19, #P_BEH]
    cmp w9, #B_SHRIEK
    b.eq 60f
    cmp w9, #B_VIB
    b.eq 70f
    ldp s0, s1, [x19, #P_ROLL]
    fcmp s0, #0.0
    b.ne 50f
    ldp q0, q1, [x28, #Q_C0]
    bl put
    b 90f
50: fsub s0, s0, s1                 ; turned
    fmul s0, s0, s11
    fadd s0, s1, s0
    bl ___sincosf_stret
    fadd s2, s1, s0                 ; cos + sin
    fsub s3, s1, s0
    ldp q4, q5, [x28, #Q_R]
    fmul v0.4s, v4.4s, v2.s[0]
    fmul v1.4s, v5.4s, v3.s[0]
    fsub v0.4s, v0.4s, v1.4s
    fmul v1.4s, v4.4s, v3.s[0]
    fmul v6.4s, v5.4s, v2.s[0]
    fadd v1.4s, v1.4s, v6.4s
    bl put
    b 90f
60: ADR x9, tilted
    ldp q4, q5, [x9]
    bl putxy
    ADR x9, tilted
    ldp q4, q5, [x9, #32]
    bl putxy
    b 90f
70: ; vibration: rotY(rot) rotX(-pitch) rotY(sway) and its back rotY(rot - PI) rotX(pitch) rotY(sway)
    ldr w9, [x19, #P_AGE]
    scvtf s0, w9
    fadd s0, s0, s11
    KS s1, 6.2831854820251465
    fsub s0, s0, s1
    KS s1, 0.05
    fmul s0, s0, s1
    bl _sinf
    fadd s0, s0, s0
    bl ___sincosf_stret
    stp s0, s1, [x28, #Q_TMP]       ; sway
    ldp s0, s1, [x19, #P_X+32]
    fsub s0, s0, s1
    fmul s0, s0, s11
    fadd s0, s1, s0
    KS s1, 1.5707963705062866
    fadd s0, s0, s1
    bl ___sincosf_stret
    stp s0, s1, [x28, #Q_TMP+8]     ; pitch
    ldp s0, s1, [x19, #P_X+24]
    fsub s0, s0, s1
    fmul s0, s0, s11
    fadd s0, s1, s0
    bl ___sincosf_stret
    stp s0, s1, [x28, #Q_TMP+16]    ; rot
    ldr s2, [x28, #Q_TMP+8]
    fneg s2, s2
    bl vibxy
    ldp s0, s1, [x28, #Q_TMP+16]    ; half a turn further
    fneg s0, s0
    fneg s1, s1
    ldr s2, [x28, #Q_TMP+8]
    bl vibxy
90: ldr x30, [sp], #16
    ret

; s0 s1 = sine and cosine about y, s2 sine about x. The axes of the quad, then putxy
vibxy:
    ldp s16, s17, [x28, #Q_TMP]     ; sway: x axis (c, 0, -s), y axis (0, 1, 0)
    ldr s3, [x28, #Q_TMP+12]
    fneg s16, s16
    fnmul s18, s16, s2              ; about x: (x, -z s, z c) and (0, c, s)
    fmul s19, s16, s3
    fmul s20, s17, s1               ; about y: (x c + z s, y, z c - x s)
    fmul s21, s19, s0
    fadd s20, s20, s21
    fmul s21, s19, s1
    fmul s22, s17, s0
    fsub s21, s21, s22
    mov v4.s[0], v20.s[0]
    mov v4.s[1], v18.s[0]
    mov v4.s[2], v21.s[0]
    fmul s20, s2, s0
    fmul s21, s2, s1
    mov v5.s[0], v20.s[0]
    mov v5.s[1], v3.s[0]
    mov v5.s[2], v21.s[0]
; writes the quad with the axes v4 and v5
putxy:
    fsub v0.4s, v4.4s, v5.4s
    fadd v1.4s, v4.4s, v5.4s
; writes the quad with the corners v0 and v1 times the size
put:
    fmul v0.4s, v0.4s, v13.s[0]
    fmul v1.4s, v1.4s, v13.s[0]
    ldr q2, [x28, #Q_CEN]
    ldr q3, [x28, #Q_UV]
    ldp w9, w10, [x28, #Q_COL]
    mov v0.s[3], w9
    mov v1.s[3], w10
    stp q2, q0, [x20]
    stp q1, q3, [x20, #32]
    add x20, x20, #PQ_SIZE
    sub w21, w21, #1
    ret
.section __TEXT,__const
.p2align 4
tilted:                             ; axes of the two quads of a shriek
    .single 1.0, 0.0, 0.0, 0.0,  0.0, 0.5, -0.8660254, 0.0
    .single -1.0, 0.0, 0.0, 0.0, 0.0, 0.5, -0.8660254, 0.0
.text
.p2align 2

; ================================================================ emitters
; What the game calls. The numbers and the order of the random draws are Horizon's (level_particles.rs,
; block_particles.rs, lan_particles.rs, trial_visuals.rs, sculk.rs, animate_tick.rs in horizon-client).
; In an emitter x22 = pg, x23 = its frame, x24 = LVL*, x25 = the generator it draws from.
.set E_AT, 0                        ; f64[3] where the next particle goes
.set E_V, 24                        ; f64[3] its velocity
.set E_C, 48                        ; f64[3] corner of the block, or feet
.set E_I, 72                        ; i32[3] the block
.set E_W, 84                        ; i32[3] scratch
.set E_PL, 96                       ; i32[3] the player's block
.set E_PO, 112
.set E_T, E_PO + PO_SIZE            ; f64[8] scratch
.set E_SIZE, E_T + 64
.set NSTATE, 40960
.zerofill __DATA,__bss,sinfo,NSTATE*4,4     ; per state: SI_* below
.set SI_TINT, 0                     ; 6 bits TINT_* of its crumbs
.set SI_CLASS, 6                    ; 6 bits A_*
.set SI_ARG, 12                     ; 16 bits for the class
.set SI_HANG, 28                    ; a speleothem that points down
.set SI_SPEL, 29                    ; a speleothem
.zerofill __DATA,__bss,btags,1536*4,3       ; u32 per block, a bit each
.set BT_IMPERM, 0
.set BT_GHAST, 1
.set BT_SAND, 2
.set BT_PLOG, 3
.set BT_DRY, 4
.set BT_ICE, 5
.set BT_ICEC, 6
.set BT_TERRA, 7
.set BT_PALOG, 8
.set BT_POWER, 9
.set BT_TRANSMIT, 10
.set BT_NOCRUMB, 11                 ; noTerrainParticles
.set BT_GROW, 12                    ; bone meal: grows itself, or spreads around
.set BT_SPREAD, 13
.set BT_TALL, 14                    ; fences, walls, gates
.set BT_LEAVES, 15
.set BT_MOTION, 16                 ; counts for the height map
.set BT_BURN, 17                   ; catches fire
.zerofill __DATA,__bss,nstates,8,3          ; how many states the pack has
.set NOUT, 64
.zerofill __DATA,__bss,outbuf,NOUT*48,4     ; outline boxes, or places drawn before the first is made
.set IL_BYTES, 160                  ; model.s IL_SIZE
.zerofill __DATA,__bss,ilbuf,8*IL_BYTES,4
.set ILP, 114                       ; model.s IL_PARTICLE

; classes of the blocks that do something in animateTick: Animate of animate_tick.rs
.set A_TORCH, 1
.set A_WTORCH, 2
.set A_RTORCH, 3
.set A_RWTORCH, 4
.set A_FURN, 5
.set A_BLAST, 6
.set A_SMOKER, 7
.set A_CAMP, 8
.set A_LEAVES, 9
.set A_PORTAL, 10
.set A_ETABLE, 11
.set A_ENDROD, 12
.set A_SPORE, 13
.set A_CRYING, 14
.set A_MYC, 15
.set A_CANDLE, 16
.set A_CAKE, 17
.set A_BREW, 18
.set A_ECHEST, 19
.set A_FALL, 20
.set A_HIVE, 21
.set A_RORE, 22
.set A_WIRE, 23
.set A_ANCHOR, 24
.set A_BUBBLE, 25
.set A_FIRE, 26
.set A_SCULK, 27
.set A_POTENT, 28
.set A_GHAST, 29
.set A_ENDPORTAL, 30
.set A_LEVER, 31
.set A_REPEATER, 32
.set A_DRIP, 33
.set A_ICICLE, 34
.set A_ICE, 35
.set A_ICECR, 36
.set A_WROSE, 37
.set A_GATEWAY, 38
.set A_ROD, 39
.set A_SPONGE, 40
.set A_FFLY, 41
.set A_EYEB, 42
.set A_PMOSS, 43
.set A_DBUSH, 44
.set A_DGRASS, 45
.set A_CHEART, 46
.set NCLASS, 47

; blocks and items by name
.set NID, 0
.section __DATA,__const
.p2align 3
idnames:
.text
.macro ID sym, text, fn
    .set I_\sym, NID
    .set NID, NID+1
    .section __TEXT,__cstring,cstring_literals
Lid\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lid\@, \fn
    .text
.endm
ID COMPOSTER, composter, _blk_find
ID WATER, water, _blk_find
ID MUD, mud, _blk_find
ID ROOTED, rooted_dirt, _blk_find
ID MANGROVE, mangrove_leaves, _blk_find
ID PALEMOSS, pale_moss_block, _blk_find
ID PALELEAF, pale_oak_leaves, _blk_find
ID REDSAND, red_sand, _blk_find
ID DRIPSTONE, pointed_dripstone, _blk_find
ID VAULT, vault, _blk_find
ID HONEY, honey_block, _st_find
ID STONE, stone, _st_find
ID SPLASH, splash_potion, _item_find
ID EYE, ender_eye, _item_find
.zerofill __DATA,__bss,ids,NID*4,3
.macro LID w, sym                   ; clobbers x16
    adrp x16, ids@PAGE
    add x16, x16, ids@PAGEOFF
    ldr \w, [x16, #4*I_\sym]
.endm
.section __DATA,__const
.p2align 2
dirs6: .byte 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0
.text
.p2align 2

; ---------------------------------------------------------------- small helpers
xf: mov x12, x25
    b gf
xd: mov x12, x25
    b gd
xi: mov x12, x25
    b gb
xz: mov x12, x25
    b gz
xg: mov x0, x25
    b _lr_gauss
; velocity = three gaussians * d8
xg3:
    str x30, [sp, #-16]!
.irp k, 0, 1, 2
    bl xg
    fmul d0, d0, d8
    str d0, [x23, #E_V+8*\k]
.endr
    ldr x30, [sp], #16
    ret
vz: stp xzr, xzr, [x23, #E_V]
    str xzr, [x23, #E_V+16]
    ret
; adds a particle w0 at E_AT with E_V: em0 without options, em with those at x1, em2 with the flags w2 too
em0:
    mov x1, #0
em: mov w2, #0
em2:
    ldp d0, d1, [x23, #E_AT]
    ldp d2, d3, [x23, #E_AT+16]
    ldp d4, d5, [x23, #E_V+8]
    b _pt_add_with
.macro EM t
    mov w0, #T_\t
    bl em0
.endm
.macro EMO t                        ; with E_PO
    mov w0, #T_\t
    add x1, x23, #E_PO
    bl em
.endm
; E_PO = no options. Clobbers x9, q0, q1
po0:
    add x0, x23, #E_PO
po0x:
    ADR x9, _pt_simple
    ldp q0, q1, [x9]
    stp q0, q1, [x0]
    movi v0.2d, #0
    stp q0, q0, [x0, #32]
    stp q0, q0, [x0, #64]
    str q0, [x0, #96]
    ret
; colour of the PO x0 from w1 = 0xRRGGBB, alpha 1; argb takes the alpha too. Clobbers w9, s0, s1
.macro CHAN sh, off
    ubfx w9, w1, #\sh, #8
    ucvtf s0, w9
    fdiv s0, s0, s1
    str s0, [x0, #\off]
.endm
rgb:
    orr w1, w1, #0xff000000
argb:
    KS s1, 255.0
    CHAN 16, PO_COLOR
    CHAN 8, PO_COLOR+4
    CHAN 0, PO_COLOR+8
    CHAN 24, PO_COLOR+12
    ret
; E_PO = red dust of the scale s0
reddust:
    str x30, [sp, #-16]!
    str s0, [sp, #8]
    bl po0
    stp wzr, wzr, [x23, #E_PO+PO_COLOR+4]
    ldr s0, [sp, #8]
    str s0, [x23, #E_PO+PO_SCALE]
    ldr x30, [sp], #16
    ret
; d11-d13 = the step of direction w0
dv: ADR x9, dirs6
    add x9, x9, w0, uxtw #2
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    ldrsb w12, [x9, #2]
    scvtf d11, w10
    scvtf d12, w11
    scvtf d13, w12
    ret
; E_AT[k] = corner + nextDouble
.macro RD k
    bl xd
    ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
; E_AT[k] = corner + 0.5 + (nextDouble - 0.5) * m
.macro RC k, m
    bl xd
    fmov d2, #0.5
    fsub d0, d0, d2
    KD d1, \m
    fmul d0, d0, d1
    ldr d1, [x23, #E_C+8*\k]
    fadd d1, d1, d2
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
; E_AT[k] = corner + v
.macro AC k, v
    ldr d0, [x23, #E_C+8*\k]
    KD d1, \v
    fadd d0, d0, d1
    str d0, [x23, #E_AT+8*\k]
.endm
; E_AT = the block's middle
.macro ATMID
    ldp d0, d1, [x23, #E_C]
    ldr d2, [x23, #E_C+16]
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
.endm
; E_C from E_I
corner:
    ldp w9, w10, [x23, #E_I]
    ldr w11, [x23, #E_I+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    stp d0, d1, [x23, #E_C]
    str d2, [x23, #E_C+16]
    ret
; w0 = state dx dy dz from E_I
.macro NEAR dx, dy, dz
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    add w1, w1, #\dx
    add w2, w2, #\dy
    add w3, w3, #\dz
    bl st_at
.endm
st_at:
    mov x0, x24
    b _lvl_get
; w0 = state next to E_I in direction w0
st_dir:
    ADR x9, dirs6
    add x9, x9, w0, uxtw #2
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    ldrsb w12, [x9, #2]
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    add w1, w1, w10
    add w2, w2, w11
    add w3, w3, w12
    b st_at
; state w0 -> w0 its flags, x9 its record. Leaf, clobbers x10
fl: STATEREC 9, 0, 10
    ldr w0, [x9, #ST_FLAGS]
    ret
; state w0 -> w0 BT_ bits of its block, x9 its record
bt: STATEREC 9, 0, 10
    ldrh w0, [x9, #ST_BLOCK]
    ADR x10, btags
    ldr w0, [x10, w0, uxtw #2]
    ret
; state w0 -> w0 SI_ word
si: ADR x9, sinfo
    ldr w0, [x9, w0, uxtw #2]
    ret
; w0 state from outside -> itself or air
sane:
    ADR x9, nstates
    ldr w9, [x9]
    cmp w0, w9
    csel w0, w0, wzr, lo
    ret
; BlockState.getOffset of state w0 in the column of E_I -> d0 x, d1 z, 0 without one. Leaf
coloff:
    movi d0, #0
    movi d1, #0
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    mov w10, #SF_OFFSET
    orr w10, w10, #32768
    tst w9, w10
    b.eq 9f
    ADR x9, sinfo
    ldr w9, [x9, w0, uxtw #2]
    fmov d5, #0.25
    fmov d6, #0.125
    tst w9, #(1 << SI_SPEL)
    fcsel d5, d6, d5, ne            ; getMaxHorizontalOffset
    ldr w10, [x23, #E_I]
    ldrsw x11, [x23, #E_I+8]
    MOV32 w12, 3129871
    mul w10, w10, w12
    sxtw x10, w10
    MOV32 w12, 116129781
    mul x11, x11, x12
    eor x10, x10, x11
    MOV32 w12, 42317861
    mul x11, x10, x10
    mul x11, x11, x12
    mov x12, #11
    madd x10, x10, x12, x11
    asr x10, x10, #16
    fmov s3, #15.0
    fmov d4, #0.5
    fneg d7, d5
.irp n, 0, 1
    ubfx x11, x10, #8*\n, #4
    ucvtf s2, w11
    fdiv s2, s2, s3
    fcvt d2, s2
    fsub d2, d2, d4
    fmul d2, d2, d4
    fmax d2, d2, d7
    fmin d\n, d2, d5
.endr
9:  ret

; ---------------------------------------------------------------- crumbs of blocks
; Particle::terrain(ParticleEngine.random) pushed past the limiter: d0-d2 place, d3-d5 velocity, w0 tile, w1 tint,
; w2 1 for the face being mined
terrain1:
    ENTER 64
    ADR x22, pg
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov d11, d3
    fmov d12, d4
    fmov d13, d5
    mov w21, #T_BLOCK
    mov w23, w0
    mov w24, w1
    mov w20, w2
    bl rec_new
    cbz x0, k_none
    mov x19, x0
    ldr x9, [x22, #G_RAND]
    str x9, [x19, #P_RNG]
    fmov d0, d11
    fmov d1, d12
    fmov d2, d13
    bl c_terrain
    cbz w20, 1f
    KS s0, 0.2
    bl c_power
    KS s0, 0.6
    bl c_scale
1:  ldr x9, [x19, #P_RNG]
    str x9, [x22, #G_RAND]
    MOV64 x9, 0x5deece66d
    str x9, [x19, #P_RNG]
    b made

; w19 state at E_I -> w0 tile, w1 tint of its crumbs
crumb_look:
    str x30, [sp, #-16]!
    mov w0, w19
    bl si
    and w3, w0, #63
    mov w1, #0xffffff
    cbz w3, 1f
    ldp w0, w1, [x23, #E_I]
    ldr w2, [x23, #E_I+8]
    bl _bc_tint
    and w1, w0, #0xffffff
1:  str w1, [sp, #8]
    mov w0, w19
    bl _model_particle
    ldr w1, [sp, #8]
    ldr x30, [sp], #16
    ret
; w19 state -> w0 how many outline boxes, in outbuf, moved as its model is in the column of E_I
outline:
    str x30, [sp, #-32]!
    ADR x0, outbuf
    mov w1, w19
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl _block_outline
    str w0, [sp, #16]
    cbz w0, 9f
    mov w0, w19
    bl fl
    tbz w0, #15, 9f
    mov w0, w19
    bl coloff
    ADR x9, outbuf
    ldr w10, [sp, #16]
1:  ldp d2, d3, [x9]
    fadd d2, d2, d0
    stp d2, d3, [x9]
    ldp d2, d3, [x9, #16]
    fadd d2, d2, d1
    fadd d3, d3, d0
    stp d2, d3, [x9, #16]
    ldr d2, [x9, #40]
    fadd d2, d2, d1
    str d2, [x9, #40]
    add x9, x9, #48
    subs w10, w10, #1
    b.ne 1b
9:  ldr w0, [sp, #16]
    ldr x30, [sp], #32
    ret

; box side in d\n: at most 1, and into how many pieces it is cut
.macro BRKN n
    fminnm d\n, d\n, d6
    fdiv d0, d\n, d7
    fcvtps w9, d0
    cmp w9, #2
    mov w10, #2
    csel w9, w9, w10, gt
    str w9, [x23, #E_W+4*(\n-8)]
.endm
; place of the crumb on axis \k, d\n the face's step there, d14 0.2f, d15 0.1f
.macro CRACKAX k, n
    bl xd
    ldr d1, [x23, #E_T+8*\k]
    ldr d2, [x23, #E_T+24+8*\k]
    ldr d3, [x23, #E_C+8*\k]
    fsub d4, d2, d1
    fsub d4, d4, d14
    fmul d0, d0, d4
    fadd d0, d3, d0
    fadd d0, d0, d15
    fadd d0, d0, d1
    fcmp d\n, #0.0
    b.eq 5f
    fadd d4, d3, d2
    fadd d4, d4, d15
    fadd d5, d3, d1
    fsub d5, d5, d15
    fcsel d0, d4, d5, gt
5:  str d0, [x23, #E_AT+8*\k]
.endm

; ClientLevel.addDestroyBlockEffect of state w0 at E_I. Uses all of x19-x21, x26-x28, d8-d15
brk:
    str x30, [sp, #-16]!
    bl sane
    mov w19, w0
    bl bt
    tbnz w0, #BT_NOCRUMB, 9f
    bl outline
    cbz w0, 9f
    mov w26, w0
    bl crumb_look
    stp w0, w1, [x23, #E_PO]        ; no options are needed here
    ADR x27, outbuf
1:  ldp d0, d1, [x27]
    ldp d2, d3, [x27, #16]
    ldp d4, d5, [x27, #32]
    fsub d8, d3, d0
    fsub d9, d4, d1
    fsub d10, d5, d2
    fmov d6, #1.0
    fmov d7, #0.25
    BRKN 8
    BRKN 9
    BRKN 10
    mov w19, #0
2:  mov w28, #0
3:  mov w20, #0
4:  scvtf d0, w19
    scvtf d1, w28
    scvtf d2, w20
    ldp w9, w10, [x23, #E_W]
    ldr w11, [x23, #E_W+8]
    scvtf d3, w9
    scvtf d4, w10
    scvtf d5, w11
    fmov d6, #0.5
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    fdiv d0, d0, d3
    fdiv d1, d1, d4
    fdiv d2, d2, d5
    fsub d3, d0, d6
    fsub d4, d1, d6
    fsub d5, d2, d6
    fmul d0, d0, d8
    fmul d1, d1, d9
    fmul d2, d2, d10
    ldp d16, d17, [x27]
    ldr d18, [x27, #16]
    fadd d0, d0, d16
    fadd d1, d1, d17
    fadd d2, d2, d18
    ldp d16, d17, [x23, #E_C]
    ldr d18, [x23, #E_C+16]
    fadd d0, d16, d0
    fadd d1, d17, d1
    fadd d2, d18, d2
    ldp w0, w1, [x23, #E_PO]
    mov w2, #0
    bl terrain1
    ldp w9, w10, [x23, #E_W]
    ldr w11, [x23, #E_W+8]
    add w20, w20, #1
    cmp w20, w11
    b.lt 4b
    add w28, w28, #1
    cmp w28, w10
    b.lt 3b
    add w19, w19, #1
    cmp w19, w9
    b.lt 2b
    add x27, x27, #48
    subs w26, w26, #1
    b.ne 1b
9:  ldr x30, [sp], #16
    ret

; ClientLevel.addBreakingParticles: one crumb of state w0 at E_I on the face w1
crack:
    str x30, [sp, #-16]!
    mov w28, w1
    bl sane
    mov w19, w0
    bl bt
    tbnz w0, #BT_NOCRUMB, 9f
    ldrb w9, [x9, #ST_RENDER]
    cmp w9, #1
    b.eq 9f
    bl outline
    cbz w0, 9f
    ADR x9, outbuf
    ldp q16, q17, [x9]              ; min x y, min z max x
    ldr q18, [x9, #32]              ; max y z
    ext v19.16b, v17.16b, v18.16b, #8 ; max x y
1:  subs w0, w0, #1
    b.eq 2f
    add x9, x9, #48
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    ext v3.16b, v1.16b, v2.16b, #8
    fmin v16.2d, v16.2d, v0.2d
    fmin d17, d17, d1
    fmax v19.2d, v19.2d, v3.2d
    mov d4, v2.d[1]
    mov d5, v18.d[1]
    fmax d5, d5, d4
    mov v18.d[1], v5.d[0]
    b 1b
2:  mov d5, v18.d[1]
    str q16, [x23, #E_T]
    str d17, [x23, #E_T+16]
    str q19, [x23, #E_T+24]
    str d5, [x23, #E_T+40]
    add x25, x22, #G_RAND
    mov w0, w28
    bl dv
    KW 14, 0.2
    KW 15, 0.1
    CRACKAX 0, 11
    CRACKAX 1, 12
    CRACKAX 2, 13
    bl crumb_look
    ldp d0, d1, [x23, #E_AT]
    ldr d2, [x23, #E_AT+16]
    movi d3, #0
    movi d4, #0
    movi d5, #0
    mov w2, #1
    bl terrain1
9:  ldr x30, [sp], #16
    ret


; the frame of an emitter at the block w1 w2 w3 of the LVL x0
.macro EFRAME
    ENTER E_SIZE
    mov x23, sp
    ADR x22, pg
.endm
.macro EBLOCK a, b, c
    stp \a, \b, [x23, #E_I]
    str \c, [x23, #E_I+8]
    bl corner
    bl vz
.endm

; _pt_break(w0 state, w1 x, w2 y, w3 z): the block breaks into up to 64 crumbs a box of its outline
FN _pt_break
    EFRAME
    mov w20, w0
    EBLOCK w1, w2, w3
    mov w0, w20
    bl brk
    LEAVE
; _pt_crack(w0 state, w1 x, w2 y, w3 z, w4 FACE_*): one crumb while it is being mined, once a tick
FN _pt_crack
    EFRAME
    mov w20, w0
    mov w21, w4
    EBLOCK w1, w2, w3
    mov w0, w20
    mov w1, w21
    bl crack
    LEAVE

; _pt_po_block(PO *out, w1 state, w2 x, w3 y, w4 z): options of the block types for a state as it looks there
FN _pt_po_block
    EFRAME
    mov x20, x0
    mov w19, w1
    stp w2, w3, [x23, #E_I]
    str w4, [x23, #E_I+8]
    bl po0x
    mov w0, w19
    bl sane
    mov w19, w0
    bl crumb_look
    stp w0, w1, [x20, #PO_TILE]
    mov w9, #POF_BLOCK
    str w9, [x20, #PO_FLAGS]
    LEAVE
; _pt_po_item(PO *out, w1 item, const IQ *or NULL) -> layers: options of ITEM: crumbs of an item's textures
FN _pt_po_item
    ENTER
    mov x20, x0
    mov w19, w1
    mov x21, x2
    bl po0x
    mov w0, w19
    mov w1, #6                      ; as it lies on the ground
    mov x2, x21
    ADR x3, ilbuf
    mov w4, #8
    bl _model_item
    cmp w0, #8
    mov w9, #8
    csel w0, w0, w9, lt
    cmp w0, #0
    csel w0, w0, wzr, gt
    str w0, [x20, #PO_NLAYER]
    cbz w0, 9f
    ADR x9, ilbuf
    add x9, x9, #ILP
    add x10, x20, #PO_LAYER
    mov w11, w0
1:  ldrh w12, [x9], #IL_BYTES
    strh w12, [x10], #2
    subs w11, w11, #1
    b.ne 1b
9:  LEAVE

; _pt_type(w0 id in the registry minecraft:particle_type) -> T_* or -1. Works from _pack_open on: mobs ask at their init,
; long before _pt_init. Keeps x1-x7 and d0-d7; only the first call goes through the pack and costs the other scratch registers
FN _pt_type
    ADR x9, regready
    ldr w9, [x9]
    cbnz w9, 2f
    stp x29, x30, [sp, #-144]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    stp x4, x5, [sp, #48]
    stp x6, x7, [sp, #64]
    stp d0, d1, [sp, #80]
    stp d2, d3, [sp, #96]
    stp d4, d5, [sp, #112]
    stp d6, d7, [sp, #128]
    bl regnames
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x4, x5, [sp, #48]
    ldp x6, x7, [sp, #64]
    ldp d0, d1, [sp, #80]
    ldp d2, d3, [sp, #96]
    ldp d4, d5, [sp, #112]
    ldp d6, d7, [sp, #128]
    ldp x29, x30, [sp], #144
2:  mov w9, w0
    mov w0, #-1
    cmp w9, #MAXREG
    b.hs 1f
    ADR x10, fromreg
    ldrb w0, [x10, w9, uxtw]
    sub w0, w0, #1
1:  ret

; ---------------------------------------------------------------- from a server
; Reading at x19 up to x20. Too short: w28 = 1 and zeros.
rvar:                               ; -> w0
    mov w0, #0
    mov w10, #0
1:  cmp x19, x20
    b.hs 8f
    ldrb w9, [x19], #1
    and w11, w9, #127
    lsl w11, w11, w10
    orr w0, w0, w11
    tbz w9, #7, 9f
    add w10, w10, #7
    cmp w10, #35
    b.lo 1b
8:  mov w28, #1
9:  ret
r32:                                ; -> w0, s0
    sub x9, x20, x19
    cmp x9, #4
    b.lt 8f
    ldr w0, [x19], #4
    rev w0, w0
    fmov s0, w0
    ret
8:  mov w28, #1
    mov w0, #0
    movi d0, #0
    ret
r64:                                ; -> x0, d0
    sub x9, x20, x19
    cmp x9, #8
    b.lt 8b
    ldr x0, [x19], #8
    rev x0, x0
    fmov d0, x0
    ret

; how the options of a type are written: 1 state, 2 ARGB, 3 RGB scale, 4 RGB RGB scale, 5 RGB power, 6 float, 7 delay,
; 8 trail, 9 item, 10 vibration, 11 geyser, 12 geyser and impulse
.section __DATA,__const
wires:
.macro WI n, k
    .byte T_\n, \k
.endm
WI BLOCK, 1
WI BLOCK_MARKER, 1
WI FALLING_DUST, 1
WI DUST_PILLAR, 1
WI BLOCK_CRUMBLE, 1
WI ENTITY_EFFECT, 2
WI TINTED_LEAVES, 2
WI FLASH, 2
WI DUST, 3
WI DUST_COLOR_TRANSITION, 4
WI EFFECT, 5
WI INSTANT_EFFECT, 5
WI DRAGON_BREATH, 6
WI SCULK_CHARGE, 6
WI BUBBLE_COLUMN_UP, 6
WI CURRENT_DOWN, 6
WI SHRIEK, 7
WI TRAIL, 8
WI ITEM, 9
WI VIBRATION, 10
WI GEYSER, 11
WI GEYSER_PLUME, 11
WI GEYSER_BASE, 12
WI GEYSER_POOF, 12
    .byte 255
.text
.p2align 2

; w0 = registry id, x19 = its options up to x20 -> w0 T_* or -1, x21 PO filled, x19 behind them.
; E_AT is where it goes. Uses w26-w28
rpart:
    str x30, [sp, #-16]!
    mov w28, #0
    bl _pt_type
    mov w26, w0
    mov x0, x21
    bl po0x
    tbnz w26, #31, 9f
    ADR x9, wires
1:  ldrb w10, [x9], #2
    cmp w10, #255
    b.eq 8f
    cmp w10, w26
    b.ne 1b
    ldurb w27, [x9, #-1]
    cmp w27, #1
    b.ne 2f
    bl rvar                         ; the block's look where the particle comes out
    ldp d0, d1, [x23, #E_AT]
    ldr d2, [x23, #E_AT+16]
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    mov w1, w0
    mov x0, x21
    bl _pt_po_block
    b 8f
2:  cmp w27, #5
    b.hi 4f
    bl r32
    mov w1, w0
    mov x0, x21
    cmp w27, #2
    b.ne 3f
    bl argb
    b 8f
3:  bl rgb
    cmp w27, #4
    b.ne 31f
    bl r32
    mov w1, w0
    add x0, x21, #PO_TO - PO_COLOR
    KS s1, 255.0
    CHAN 16, 0
    CHAN 8, 4
    CHAN 0, 8
31: bl r32
    cmp w27, #5
    b.eq 32f
    KS s1, 0.01
    fcmp s0, s1
    fcsel s0, s1, s0, mi
    fmov s1, #4.0
    fcmp s0, s1
    fcsel s0, s1, s0, gt
32: str s0, [x21, #PO_SCALE]
    b 8f
4:  cmp w27, #6
    b.ne 5f
    bl r32
    b 32b
5:  cmp w27, #7
    b.ne 6f
    bl rvar
    scvtf s0, w0
    b 32b
6:  cmp w27, #8
    b.ne 7f
    bl r64
    str d0, [x21, #PO_TARGET]
    bl r64
    str d0, [x21, #PO_TARGET+8]
    bl r64
    str d0, [x21, #PO_TARGET+16]
    bl r32
    mov w1, w0
    mov x0, x21
    bl rgb
    bl rvar
61: str w0, [x21, #PO_TICKS]
    mov w9, #POF_TARGET
    str w9, [x21, #PO_FLAGS]
    b 8f
7:  cmp w27, #9
    b.ne 71f
    bl rvar                         ; the item's kind; its components do not change the crumbs here
    mov w1, w0
    mov x0, x21
    mov x2, #0
    bl _pt_po_item
    mov x19, x20
    b 8f
71: cmp w27, #10
    b.ne 74f
    bl rvar
    cbnz w0, 72f
    bl r64                          ; a block's middle: x 26 bits, z 26, y 12
    asr x9, x0, #38
    sbfx x10, x0, #0, #12
    sbfx x11, x0, #12, #26
    scvtf d0, x9
    scvtf d1, x10
    scvtf d2, x11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    b 73f
72: bl rvar                         ; an entity: its feet and so much more
    str w0, [x23, #E_W]
    bl r32
    str s0, [x23, #E_W+4]
    ldr x9, [x22, #G_BODY]
    cbz x9, 9f
    ldr w0, [x23, #E_W]
    add x1, x23, #E_T
    blr x9
    cbz w0, 9f
    ldp d0, d1, [x23, #E_T]
    ldr d2, [x23, #E_T+16]
    ldr s3, [x23, #E_W+4]
    fcvt d3, s3
    fadd d1, d1, d3
73: stp d0, d1, [x21, #PO_TARGET]
    str d2, [x21, #PO_TARGET+16]
    bl rvar
    b 61b
74: bl r32
    str w0, [x21, #PO_WATER]
    cmp w27, #12
    b.ne 75f
    bl r32
    str s0, [x21, #PO_IMPULSE]
75: mov w9, #POF_GEYSER
    str w9, [x21, #PO_FLAGS]
8:  cbnz w28, 9f
    mov w0, w26
    ldr x30, [sp], #16
    ret
9:  mov w0, #-1
    ldr x30, [sp], #16
    ret

.macro SPREADR k, n
    fmul d0, d0, d\n
    ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
; _pt_packet(w0 T_*, const PO *or NULL, w2 count, w3 randomization, w4 flags: 1 override the limiter, 2 always show,
;            const float d[6]: spread x y z, speed x y z, d0-d2 position)
; ClientPacketListener.handleParticleEvent. Also for what the own game sends: ServerLevel.sendParticles.
FN _pt_packet
    EFRAME
    add x25, x22, #G_RAND
    mov w26, w0
    mov x20, x1
    mov w19, w2
    mov w21, w3
    mov w27, w4
    stp d0, d1, [x23, #E_C]
    str d2, [x23, #E_C+16]
    ldp s8, s9, [x5]
    ldp s10, s11, [x5, #8]
    ldp s12, s13, [x5, #16]
    fcvt d8, s8
    fcvt d9, s9
    fcvt d10, s10
    fcvt d11, s11
    fcvt d12, s12
    fcvt d13, s13
    cbnz w19, 1f
    stp d0, d1, [x23, #E_AT]        ; no count: one, moving by speed * spread
    str d2, [x23, #E_AT+16]
    fmul d0, d11, d8
    fmul d1, d12, d9
    fmul d2, d13, d10
    stp d0, d1, [x23, #E_V]
    str d2, [x23, #E_V+16]
    bl 7f
    b 9f
1:  cmp w19, #0
    b.lt 9f
    mov w9, #MAXLIVE
    cmp w19, w9
    csel w19, w19, w9, lt
2:  sub w9, w21, #1
    cmp w9, #1
    b.ls 3f
    bl xg
    SPREADR 0, 8
    bl xg
    SPREADR 1, 9
    bl xg
    SPREADR 2, 10
    b 5f
3:
    bl xd
    SPREADR 0, 8
    bl xd
    SPREADR 1, 9
    bl xd
    SPREADR 2, 10
    cmp w21, #2
    b.eq 4f
    stp d11, d12, [x23, #E_V]
    str d13, [x23, #E_V+16]
    b 6f
4:  bl xd
    fmul d0, d11, d0
    str d0, [x23, #E_V]
    bl xd
    fmul d0, d12, d0
    str d0, [x23, #E_V+8]
    bl xd
    fmul d0, d13, d0
    str d0, [x23, #E_V+16]
    b 6f
5:  bl xg
    fmul d0, d0, d11
    str d0, [x23, #E_V]
    bl xg
    fmul d0, d0, d12
    str d0, [x23, #E_V+8]
    bl xg
    fmul d0, d0, d13
    str d0, [x23, #E_V+16]
6:  bl 7f
    subs w19, w19, #1
    b.ne 2b
9:  LEAVE
7:  mov w0, w26
    mov x1, x20
    mov w2, w27
    b em2

; _pt_on_particles(ctx, const u64 *fields, w2): what play.s hands out for the packet LEVEL_PARTICLES (its ON[49])
FN _pt_on_particles
    EFRAME
    mov x24, x1
    ldp x0, x19, [x24]
    ldp x20, x9, [x24, #16]         ; length, override
    ldp x10, x11, [x24, #32]        ; always, x
    orr w9, w9, w10, lsl #1
    str w9, [x23, #E_PL]
    ldp x12, x13, [x24, #48]
    stp x11, x12, [x23, #E_AT]
    str x13, [x23, #E_AT+16]
    add x20, x19, x20
    add x21, x23, #E_PO
    bl rpart
    tbnz w0, #31, 9f
    add x5, x23, #E_T
.irp k, 0, 1, 2, 3, 4, 5
    ldr w9, [x24, #64+8*\k]
    str w9, [x5, #4*\k]
.endr
    ldr w2, [x24, #112]
    ldr w3, [x24, #120]
    ldr w4, [x23, #E_PL]
    mov x1, x21
    ldp d0, d1, [x23, #E_AT]
    ldr d2, [x23, #E_AT+16]
    bl _pt_packet
9:  LEAVE

; _pt_on_explode(ctx, const u64 *fields, w2): the same for the packet EXPLODE (ON[37]). Its sound is the caller's.
.set EX_BP, E_SIZE
FN _pt_on_explode
    ENTER E_SIZE + MAXPARTS*BP_SIZE
    mov x23, sp
    ADR x22, pg
    mov x24, x1
    ldp x9, x10, [x24]
    ldr x11, [x24, #16]
    stp x9, x10, [x23, #E_AT]
    str x11, [x23, #E_AT+16]
    ldr x9, [x24, #72]              ; with a sound: its pitch has two draws
    cbz x9, 1f
    bl ef
    bl ef
1:  ldr x9, [x24, #40]
    cbz x9, 2f
    ldp x0, x19, [x24, #48]
    ldr x20, [x24, #64]
    add x20, x19, x20
    add x21, x23, #E_PO
    bl rpart
    tbnz w0, #31, 2f
    fmov d0, #1.0
    str d0, [x23, #E_V]
    stp xzr, xzr, [x23, #E_V+8]
    mov x1, x21
    bl em
2:  ldr w25, [x24, #120]            ; the kinds of debris
    ldp x19, x20, [x24, #128]
    add x20, x19, x20
    ldr w9, [x24, #32]              ; blocks and radius, before x24 counts
    ldr w10, [x24, #24]
    stp w9, w10, [x23, #E_PL]
    mov w24, #0
3:  cbz w25, 5f
    cmp w24, #MAXPARTS
    b.hs 5f
    mov w28, #0
    bl rvar
    cbnz w28, 5f
    add x21, x23, #E_PO
    bl rpart
    mov w21, w0
    add x9, x23, #EX_BP
    add x26, x9, w24, uxtw #4
    str w0, [x26]
    bl r32
    str s0, [x26, #BP_SCALE]
    bl r32
    str s0, [x26, #BP_SPEED]
    bl rvar
    str w0, [x26, #BP_WEIGHT]
    cbnz w28, 5f
    sub w25, w25, #1
    tbnz w21, #31, 3b               ; one that cannot be drawn is left out
    tbnz w0, #31, 3b
    add w24, w24, #1
    b 3b
5:  cbz w24, 9f
    mov w0, #-1
    mov x1, #0
    ldr w2, [x23, #E_PL]
    add x3, x23, #EX_BP
    mov w4, w24
    ldp d0, d1, [x23, #E_AT]
    ldr d2, [x23, #E_AT+16]
    ldr s3, [x23, #E_PL+4]
    bl _pt_explosion
9:  LEAVE


; ---------------------------------------------------------------- level events
; w0 = outline height of the block w19 at E_I, 1 for air -> d0
shtop:
    str x30, [sp, #-16]!
    mov w0, w19
    bl fl
    fmov d0, #1.0
    tbnz w0, #11, 9f                ; SF_AIR
    ADR x0, outbuf
    mov w1, w19
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl _block_outline
    movi d0, #0
    cbz w0, 9f
    ADR x9, outbuf
1:  ldr d1, [x9, #32]
    fcmp d1, d0
    fcsel d0, d1, d0, gt
    add x9, x9, #48
    subs w0, w0, #1
    b.ne 1b
9:  ldr x30, [sp], #16
    ret

; ParticleUtils.spawnParticles in the block E_I: w26 how many, w21 type, d9 half width, d10 height, w27 1 also in the air
sparts:
    str x30, [sp, #-16]!
    bl corner
    KD d8, 0.02
    cmp w26, #0
    b.le 9f
1:  bl xg3
    fmov d15, #0.5
    fsub d15, d15, d9
    fmov d14, #2.0
    bl xd
    ldr d1, [x23, #E_C]
    fadd d1, d1, d15
    fmul d0, d0, d9
    fmul d0, d0, d14
    fadd d0, d1, d0
    str d0, [x23, #E_AT]
    bl xd
    ldr d1, [x23, #E_C+8]
    fmul d0, d0, d10
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8]
    bl xd
    ldr d1, [x23, #E_C+16]
    fadd d1, d1, d15
    fmul d0, d0, d9
    fmul d0, d0, d14
    fadd d0, d1, d0
    str d0, [x23, #E_AT+16]
    cbnz w27, 2f
    ldp d1, d2, [x23, #E_AT]
    fcvtms w1, d1
    fcvtms w2, d2
    fcvtms w3, d0
    sub w2, w2, #1
    bl st_at
    bl fl
    tbnz w0, #11, 3f
2:  mov w0, w21
    bl em0
3:  subs w26, w26, #1
    b.ne 1b
9:  ldr x30, [sp], #16
    ret

; w26 places with velocities in outbuf: particles of type w21
outadd:
    str x30, [sp, #-16]!
    cbz w26, 9f
    ADR x27, outbuf
1:  ldp d0, d1, [x27]
    ldp d2, d3, [x27, #16]
    ldp d4, d5, [x27, #32]
    mov w0, w21
    mov x1, #0
    mov w2, #0
    bl _pt_add_with
    add x27, x27, #48
    subs w26, w26, #1
    b.ne 1b
9:  ldr x30, [sp], #16
    ret
; ParticleUtils.spawnParticlesAlongAxis: w19 axis, w26 fewest, w27 most, w21 type
alongax:
    str x30, [sp, #-16]!
    sub w0, w27, w26
    add w0, w0, #1
    bl xi
    add w26, w26, w0
    mov w28, w26
    ADR x27, outbuf
    fmov d8, #2.0
    fmov d9, #1.0
    fmov d10, #0.5
    fmov d11, #0.125
1:  cbz w28, 5f
    mov w20, #0
2:  bl xd
    fmul d0, d0, d8
    fsub d0, d0, d9
    cmp w20, w19
    fcsel d1, d10, d11, eq
    fmul d0, d0, d1
    add x9, x23, #E_C
    ldr d1, [x9, w20, uxtw #3]
    fadd d1, d1, d10
    fadd d0, d1, d0
    str d0, [x27, w20, uxtw #3]
    add w20, w20, #1
    cmp w20, #3
    b.ne 2b
    stp xzr, xzr, [x27, #24]
    str xzr, [x27, #40]
    bl xd
    fmul d0, d0, d8
    fsub d0, d0, d9
    add x9, x27, #24
    str d0, [x9, w19, uxtw #3]
    add x27, x27, #48
    sub w28, w28, #1
    b 1b
5:  ldr x30, [sp], #16
    b outadd
; ParticleUtils.spawnParticlesOnBlockFaces: w26 fewest, w27 most a face, w21 type
onfaces:
    str x30, [sp, #-16]!
    sub w20, w27, w26
    add w20, w20, #1
    mov w19, w26
    mov w26, #0
    mov w28, #0
    fmov d10, #0.5
    KD d14, 0.55
1:  mov w0, w28
    bl dv
    stp d11, d12, [x23, #E_T]
    str d13, [x23, #E_T+16]
    mov w0, w20
    bl xi
    add w27, w0, w19
2:  cbz w27, 6f
    bl xd
    fsub d11, d0, d10
    bl xd
    fsub d12, d0, d10
    bl xd
    fsub d13, d0, d10
    ADR x9, outbuf
    mov w10, #48
    umaddl x9, w26, w10, x9
    str x9, [x23, #E_T+24]
.macro FACEAX k, n
    ldr d1, [x23, #E_T+8*\k]
    ldr d2, [x23, #E_C+8*\k]
    fadd d2, d2, d10
    fcmp d1, #0.0
    b.eq 3f
    fmul d1, d1, d14
    fadd d0, d2, d1
    movi d\n, #0
    b 4f
3:  str d2, [x23, #E_T+32]
    bl xd
    fsub d0, d0, d10
    ldr d2, [x23, #E_T+32]
    fadd d0, d2, d0
4:  ldr x9, [x23, #E_T+24]
    str d0, [x9, #8*\k]
    str d\n, [x9, #24+8*\k]
.endm
    FACEAX 0, 11
    FACEAX 1, 12
    FACEAX 2, 13
    add w26, w26, #1
    sub w27, w27, #1
    b 2b
6:  add w28, w28, #1
    cmp w28, #6
    b.ne 1b
    ldr x30, [sp], #16
    b outadd

; w19 = a speleothem's tip at E_I -> w0 the fluid behind its root, w1 1 for a source, w0 = -1 when there is no root
; within 10 blocks, with w28 = 0 also when it lies outside the world
droot:
    str x30, [sp, #-32]!
    mov w0, w19
    bl bt
    ldrh w9, [x9, #ST_BLOCK]
    str w9, [sp, #8]
    str wzr, [sp, #12]
1:  ldr w9, [sp, #12]
    add w9, w9, #1
    str w9, [sp, #12]
    cmp w9, #11
    b.eq 8f
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    add w2, w2, w9
    ldp w10, w11, [x24, #LVL_MINY]
    sub w12, w2, w10
    cmp w12, w11
    ccmp w28, #0, #0, hs
    b.eq 8f
    bl st_at
    STATEREC 9, 0, 10
    ldrh w10, [x9, #ST_BLOCK]
    ldr w11, [sp, #8]
    cmp w10, w11
    b.ne 2f
    bl si
    tbnz w0, #SI_HANG, 1b
8:  mov w0, #-1
    b 9f
2:  ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    ldr w9, [sp, #12]
    add w2, w2, w9
    add w2, w2, #1
    bl st_at
    STATEREC 9, 0, 10
    ldrb w0, [x9, #ST_FLUID]
    ldrb w1, [x9, #ST_FLEVEL]
    cmp w1, #8
    cset w1, eq
    ldrh w9, [x9, #ST_BLOCK]
    LID w10, MUD
    cmp w9, w10
    b.ne 9f
    ldr w9, [x24, #LVL_FLAGS]
    tst w9, #4
    mov w9, #1
    csel w0, w9, w0, eq
    csel w1, w9, w1, eq
9:  ldr x30, [sp], #32
    ret
; w0 = fluid of droot -> the drop it makes: 1 for lava (also from dry stone where water evaporates)
dlava:
    ldr w9, [x24, #LVL_FLAGS]
    ubfx w9, w9, #2, #1
    cmp w0, #0
    csel w9, w9, wzr, eq
    cmp w0, #2
    csinc w0, w9, wzr, ne
    ret
; E_AT = where the tip w19 drips
dplace:
    str x30, [sp, #-16]!
    mov w0, w19
    bl coloff
    ldp d2, d3, [x23, #E_C]
    ldr d4, [x23, #E_C+16]
    fmov d5, #0.5
    fadd d2, d2, d5
    fadd d4, d4, d5
    fadd d2, d2, d0
    fadd d4, d4, d1
    KD d6, 0.3125
    KD d7, 0.0625
    fadd d3, d3, d6
    fsub d3, d3, d7
    stp d2, d3, [x23, #E_AT]
    str d4, [x23, #E_AT+16]
    ldr x30, [sp], #16
    ret

.macro LE id, to
    .long \id, \to - levs
.endm
.section __TEXT,__const
.p2align 2
levs:
    LE 1500, le_compost
    LE 1501, le_lava
    LE 2009, le_cloud
    LE 1502, le_torch
    LE 1503, le_frame
    LE 1504, le_drip
    LE 1505, le_meal
    LE 2000, le_smoke
    LE 2010, le_white
    LE 2001, le_break
    LE 2014, le_break
    LE 3008, le_break
    LE 2019, le_crack
    LE 2020, le_crack
    LE 2002, le_splash
    LE 2007, le_instant
    LE 2003, le_eye
    LE 2004, le_spawner
    LE 2006, le_breath
    LE 2008, le_boom
    LE 2011, le_happy
    LE 2012, le_happy
    LE 2013, le_smash
    LE 2015, le_egg
    LE 2016, le_shulker
    LE 2017, le_chorus
    LE 2018, le_ender
    LE 3000, le_gateway
    LE 1032, le_travel
    LE 3002, le_spark
    LE 3003, le_wax
    LE 3004, le_waxoff
    LE 3005, le_scrape
    LE 3009, le_crackegg
    LE 3006, le_charge
    LE 3007, le_shriek
    LE 3011, le_tspawn
    LE 3012, le_tspawns
    LE 3021, le_tspawns
    LE 3013, le_tdetect
    LE 3019, le_tominous
    LE 3014, le_tejects
    LE 3015, le_vopen
    LE 3016, le_vclose
    LE 3017, le_teject
    LE 3018, le_cobweb
    LE 3020, le_tomen
    LE 1015, le_two
    LE 1016, le_two
    LE 1017, le_two
    LE 1020, le_two
    LE 1022, le_two
    LE 1024, le_two
    LE 1025, le_two
    LE 1026, le_two
    LE 1027, le_two
    LE 1040, le_two
    LE 1041, le_two
    LE 1048, le_two
    LE 1058, le_two
    LE 1039, le_one
    LE 1045, le_one
    LE 1046, le_one
    LE 1047, le_one
    LE 1052, le_one
    LE 1053, le_one
    LE 1054, le_one
    LE 1055, le_one
    LE 1056, le_one
    LE 1057, le_one
    LE 3001, le_one
    .long 0, 0
.text
.p2align 2

; _pt_level_event(LVL *, w1 event, w2 x, w3 y, w4 z, w5 data): the particles of a level event. Fits _se_particles_fn.
FN _pt_level_event
    EFRAME
    mov x24, x0
    mov w19, w5
    add x25, x22, #G_LRAND
    adrp x9, levs@PAGE
    add x9, x9, levs@PAGEOFF
    mov x10, x9
1:  ldp w11, w12, [x9], #8
    cbz w11, le_end
    cmp w11, w1
    b.ne 1b
    add x20, x10, w12, sxtw
    EBLOCK w2, w3, w4
    br x20
le_end:
    LEAVE

le_break:
    mov w0, w19
    bl brk
    b le_end
le_crack:
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    mov w20, w0
    bl fl
    tbnz w0, #11, le_end
    cmp w19, #0
    csel w19, w19, wzr, gt
    cmp w19, #5
    mov w9, #5
    csel w1, w19, w9, lt
    mov w0, w20
    bl crack
    b le_end

le_compost:
    add x25, x22, #G_RAND
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    mov w20, w0
    STATEREC 9, 0, 10
    ldrh w0, [x9, #ST_BLOCK]
    LID w10, COMPOSTER
    mov w19, #0
    cmp w0, w10
    b.ne 1f
    mov w0, w20
    bl si
    ubfx w19, w0, #SI_ARG, #16      ; its level
1:  cmp w19, #7
    mov w9, #7
    csel w19, w19, w9, lt
    lsl w9, w19, #1
    add w9, w9, #1
    cmp w9, #2
    mov w10, #2
    csel w9, w9, w10, gt
    scvtf d9, w9
    fmov d0, #16.0
    fdiv d9, d9, d0
    KD d0, 0.03125
    fadd d9, d9, d0
    KD d8, 0.02
    KD d10, 0.1875
    fmov d11, #0.625
    fmov d12, #1.0
    fsub d12, d12, d9
    mov w26, #10
2:  bl xg3
    bl xf
    fcvt d0, s0
    ldr d1, [x23, #E_C]
    fadd d1, d1, d10
    fmul d0, d0, d11
    fadd d0, d1, d0
    str d0, [x23, #E_AT]
    bl xf
    fcvt d0, s0
    ldr d1, [x23, #E_C+8]
    fadd d1, d1, d9
    fmul d0, d0, d12
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8]
    bl xf
    fcvt d0, s0
    ldr d1, [x23, #E_C+16]
    fadd d1, d1, d10
    fmul d0, d0, d11
    fadd d0, d1, d0
    str d0, [x23, #E_AT+16]
    EM COMPOSTER
    subs w26, w26, #1
    b.ne 2b
    b le_end

; no particles, but the pitch of its sound comes from the level's random
le_two:
    bl xf
le_one:
    bl xf
    b le_end

le_lava:
    bl xf
    bl xf
    mov w21, #T_LARGE_SMOKE
    b 1f
le_cloud:
    mov w21, #T_CLOUD
1:  mov w26, #8
    AC 1, 1.2
2:  RD 0
    RD 2
    mov w0, w21
    bl em0
    subs w26, w26, #1
    b.ne 2b
    b le_end
; E_AT[k] = corner + nextDouble * d9 + d10
.macro RM k
    bl xd
    fmul d0, d0, d9
    ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    fadd d0, d0, d10
    str d0, [x23, #E_AT+8*\k]
.endm
le_torch:
    bl xf
    bl xf
    mov w26, #5
    KD d9, 0.6
    KD d10, 0.2
2:  RM 0
    RM 1
    RM 2
    EM SMOKE
    subs w26, w26, #1
    b.ne 2b
    b le_end
le_frame:
    mov w26, #16
    AC 1, 0.8125
    fmov d9, #5.0
    fmov d10, #6.0
    fmov d11, #16.0
2:
.irp k, 0, 2
    bl xd
    fmul d0, d0, d10
    fadd d0, d9, d0
    fdiv d0, d0, d11
    ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    EM SMOKE
    subs w26, w26, #1
    b.ne 2b
    b le_end

le_drip:
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    mov w19, w0
    bl si
    tbz w0, #SI_HANG, le_end
    mov w28, #0
    bl droot
    tbnz w0, #31, le_end
    bl dlava
    cmp w0, #0
    mov w9, #T_DRIPPING_DRIPSTONE_WATER
    mov w10, #T_DRIPPING_DRIPSTONE_LAVA
    csel w21, w9, w10, eq
    bl dplace
    mov w0, w21
    bl em0
    b le_end

le_meal:
    mov w26, w19
    mov w21, #T_HAPPY_VILLAGER
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    mov w19, w0
    bl bt
    ldrh w10, [x9, #ST_BLOCK]
    ldr w9, [x23, #E_I+4]
    tbnz w0, #BT_SPREAD, 1f
    tbnz w0, #BT_GROW, 3f
    LID w11, WATER
    cmp w10, w11
    b.ne le_end
    b 2f
1:  add w9, w9, #1
    str w9, [x23, #E_I+4]
2:  mov w9, #3
    mul w26, w26, w9
    fmov d9, #3.0
    fmov d10, #1.0
    mov w27, #0
    bl sparts
    b le_end
3:  LID w11, ROOTED
    LID w12, MANGROVE
    cmp w10, w11
    ccmp w10, w12, #4, ne
    b.ne 4f
    sub w9, w9, #1
    str w9, [x23, #E_I+4]
4:  b le_in
le_happy:
    mov w26, w19
    mov w21, #T_HAPPY_VILLAGER
le_in:
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    mov w19, w0
    bl shtop
    fmov d10, d0
    fmov d9, #0.5
    mov w27, #1
    bl sparts
    b le_end

le_smoke:
    mov w21, #T_SMOKE
    b 1f
le_white:
    mov w21, #T_WHITE_SMOKE
1:  mov w9, #6
    sdiv w10, w19, w9
    msub w0, w10, w9, w19
    cmp w0, #0
    cneg w0, w0, mi
    bl dv
    KD d8, 0.01
    fmov d9, #0.5
    KD d10, 0.6
    mov w26, #10
2:  bl xd
    KD d1, 0.2
    fmul d0, d0, d1
    fadd d14, d0, d8
.macro SHOOT k, s, o
    bl xd
    fsub d0, d0, d9
    fmul d0, d0, d\o
    fmul d0, d0, d9
    ldr d1, [x23, #E_C+8*\k]
    fmul d2, d\s, d10
    fadd d1, d1, d2
    fadd d1, d1, d9
    fmul d2, d\s, d8
    fadd d1, d1, d2
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
    SHOOT 0, 11, 13
    SHOOT 1, 12, 12
    SHOOT 2, 13, 11
.irp k, 0, 1, 2
    bl xg
    fmul d0, d0, d8
    .if \k == 0
    fmul d1, d11, d14
    .elseif \k == 1
    fmul d1, d12, d14
    .else
    fmul d1, d13, d14
    .endif
    fadd d0, d1, d0
    str d0, [x23, #E_V+8*\k]
.endr
    mov w0, w21
    bl em0
    subs w26, w26, #1
    b.ne 2b
    b le_end

; velocity of a splashed bottle's or eye's crumb
crumbv:
    str x30, [sp, #-16]!
    KD d9, 0.15
    KD d10, 0.2
    bl xg
    fmul d0, d0, d9
    str d0, [x23, #E_V]
    bl xd
    fmul d0, d0, d10
    str d0, [x23, #E_V+8]
    bl xg
    fmul d0, d0, d9
    str d0, [x23, #E_V+16]
    ldr x30, [sp], #16
    ret
; E_AT = the middle of the block's bottom
bottom:
    ldp d0, d1, [x23, #E_C]
    ldr d2, [x23, #E_C+16]
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
    ret
le_splash:
    mov w21, #T_EFFECT
    b 1f
le_instant:
    mov w21, #T_INSTANT_EFFECT
1:  bl bottom
    ADR x27, outbuf
    mov w26, #8
2:  bl crumbv
    ldp q0, q1, [x23, #E_AT]        ; place and velocity
    ldr q2, [x23, #E_AT+32]
    stp q0, q1, [x27], #32
    str q2, [x27], #16
    subs w26, w26, #1
    b.ne 2b
    add x0, x23, #E_PO
    LID w1, SPLASH
    mov x2, #0
    bl _pt_po_item
    ADR x27, outbuf
    mov w26, #8
3:  ldp q0, q1, [x27], #32
    ldr q2, [x27], #16
    stp q0, q1, [x23, #E_AT]
    str q2, [x23, #E_AT+32]
    EMO ITEM
    subs w26, w26, #1
    b.ne 3b
    bl bottom
    ldp q0, q1, [x23, #E_AT]        ; E_C = that middle from here
    str q0, [x23, #E_C]
    str d1, [x23, #E_C+16]
    bl po0
    add x0, x23, #E_PO
    mov w1, w19
    bl rgb
    ldp s10, s11, [x23, #E_PO+PO_COLOR]
    ldr s12, [x23, #E_PO+PO_COLOR+8]
    mov w26, #100
4:  bl xd
    fmov d1, #4.0
    fmul d8, d0, d1
    bl xd
    KD d1, 3.141592653589793
    fmul d0, d0, d1
    fadd d9, d0, d0
    fmov d0, d9
    bl _cos
    fmul d0, d0, d8
    str d0, [x23, #E_V]
    bl xd
    fmov d1, #0.5
    fmul d0, d0, d1
    KD d1, 0.01
    fadd d0, d1, d0
    str d0, [x23, #E_V+8]
    fmov d0, d9
    bl _sin
    fmul d0, d0, d8
    str d0, [x23, #E_V+16]
    bl xf
    fmov s1, #0.25
    fmul s0, s0, s1
    fmov s1, #0.75
    fadd s0, s1, s0
    fmul s1, s10, s0
    fmul s2, s11, s0
    fmul s3, s12, s0
    stp s1, s2, [x23, #E_PO+PO_COLOR]
    str s3, [x23, #E_PO+PO_COLOR+8]
    fcvt s0, d8
    str s0, [x23, #E_PO+PO_SCALE]
    bl puffat
    mov w0, w21
    add x1, x23, #E_PO
    bl em
    subs w26, w26, #1
    b.ne 4b
    b le_end
; E_AT = E_C + a tenth of the velocity, 0.3 up
puffat:
    KD d3, 0.1
    KD d4, 0.3
    ldr d0, [x23, #E_V]
    ldr d2, [x23, #E_V+16]
    fmul d0, d0, d3
    fmul d2, d2, d3
    ldp d5, d1, [x23, #E_C]
    ldr d6, [x23, #E_C+16]
    fadd d0, d5, d0
    fadd d1, d1, d4
    fadd d2, d6, d2
    stp d0, d1, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
    ret
le_breath:
    bl po0
    fmov s11, #4.0
    mov w26, #200
1:  bl xf
    fmul s8, s0, s11
    bl xf
    KS s1, 6.2831855
    fmul s0, s0, s1
    fcvt d9, s0
    fmov d0, d9
    bl _jm_cos
    fmul s0, s0, s8
    fcvt d0, s0
    str d0, [x23, #E_V]
    bl xd
    fmov d1, #0.5
    fmul d0, d0, d1
    KD d1, 0.01
    fadd d0, d1, d0
    str d0, [x23, #E_V+8]
    fmov d0, d9
    bl _jm_sin
    fmul s0, s0, s8
    fcvt d0, s0
    str d0, [x23, #E_V+16]
    str s8, [x23, #E_PO+PO_SCALE]
    bl puffat
    EMO DRAGON_BREATH
    subs w26, w26, #1
    b.ne 1b
    b le_end

le_eye:
    add x25, x22, #G_RAND
    add x0, x23, #E_PO
    LID w1, EYE
    mov x2, #0
    bl _pt_po_item
    bl bottom
    mov w26, #8
1:  bl crumbv
    EMO ITEM
    subs w26, w26, #1
    b.ne 1b
    str xzr, [x23, #E_V+8]
    ldp d10, d0, [x23, #E_AT]
    ldr d11, [x23, #E_AT+16]
    KD d1, 0.4
    fsub d0, d0, d1
    str d0, [x23, #E_AT+8]
    movi d8, #0
2:  fmov d0, d8
    bl _cos
    fmov d9, d0
    fmov d0, d8
    bl _sin
    fmov d12, d0
    fmov d13, #5.0
    fmul d1, d9, d13
    fadd d1, d10, d1
    str d1, [x23, #E_AT]
    fmul d1, d12, d13
    fadd d1, d11, d1
    str d1, [x23, #E_AT+16]
    fmov d14, #-5.0
3:  fmul d1, d9, d14
    str d1, [x23, #E_V]
    fmul d1, d12, d14
    str d1, [x23, #E_V+16]
    EM PORTAL
    fmov d0, #-5.0
    fcmp d14, d0
    fmov d14, #-7.0
    b.eq 3b
    KD d0, 0.15707963267948966
    fadd d8, d8, d0
    KD d0, 6.283185307179586
    fcmp d8, d0
    b.mi 2b
    b le_end

; E_AT[k] = corner + 0.5 + (nextDouble - 0.5) * 2
wide:
    str x30, [sp, #-16]!
    RC 0, 2.0
    RC 1, 2.0
    RC 2, 2.0
    ldr x30, [sp], #16
    ret
le_spawner:
    mov w26, #20
1:  bl wide
    EM SMOKE
    EM FLAME
    subs w26, w26, #1
    b.ne 1b
    b le_end
le_boom:
    ATMID
    EM EXPLOSION
    b le_end
le_gateway:
    ATMID
    mov w0, #T_EXPLOSION_EMITTER
    mov x1, #0
    mov w2, #3
    bl em2
    bl xf
le_travel:
    bl xf
    b le_end

le_smash:
    add x25, x22, #G_RAND
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    mov w1, w0
    add x0, x23, #E_PO
    ldp w2, w3, [x23, #E_I]
    ldr w4, [x23, #E_I+8]
    bl _pt_po_block
    bl bottom
    ldp d10, d0, [x23, #E_AT]
    ldr d11, [x23, #E_AT+16]
    fmov d1, #1.0
    fadd d0, d0, d1
    str d0, [x23, #E_AT+8]
    fmov d9, #2.0
    scvtf s12, w19
    fmov s0, #3.0
    fdiv s13, s12, s0
    fmov s0, #1.5
    fdiv s12, s12, s0
    KW 8, 0.2
    mov w26, #0
1:  scvtf s0, w26
    fcmp s0, s13
    b.pl 2f
    fmov d14, d10
    fmov d15, d11
    bl 5f
    b 1b
2:  KW 8, 0.05
    mov w26, #0
3:  scvtf s0, w26
    fcmp s0, s12
    b.pl le_end
    scvtf d0, w26
    bl _cos
    fmov d1, #3.5
    fmul d0, d1, d0
    fadd d14, d10, d0
    scvtf d0, w26
    bl _sin
    fmov d1, #3.5
    fmul d0, d1, d0
    fadd d15, d11, d0
    bl 5f
    b 3b
5:  str x30, [sp, #-16]!
    bl xg
    fdiv d0, d0, d9
    fadd d0, d14, d0
    str d0, [x23, #E_AT]
    bl xg
    fdiv d0, d0, d9
    fadd d0, d15, d0
    str d0, [x23, #E_AT+16]
    bl xg3
    EMO DUST_PILLAR
    add w26, w26, #1
    ldr x30, [sp], #16
    ret

le_egg:
    mov w9, #16
    mov w10, #8
    b 1f
le_shulker:
    mov w9, #8
    mov w10, #8
    b 1f
le_chorus:
    mov w9, #127
    mov w10, #127
1:  mov w28, #0
le_tele:
    ubfx w11, w19, #16, #8
    ubfx w12, w19, #8, #8
    and w13, w19, #255
    sub w11, w11, w9
    sub w12, w12, w10
    sub w13, w13, w9
    ldp w14, w15, [x23, #E_I]
    ldr w16, [x23, #E_I+8]
    add w11, w11, w14
    add w12, w12, w15
    add w13, w13, w16
    scvtf d8, w11
    scvtf d9, w12
    scvtf d10, w13
    mov w26, #128
2:  bl xd
    fmov d11, d0
.irp k, 0, 1, 2
    bl xf
    fmov s1, #0.5
    fsub s0, s0, s1
    KS s1, 0.2
    fmul s0, s0, s1
    fcvt d0, s0
    str d0, [x23, #E_V+8*\k]
.endr
    fmov d15, #0.5
    KW 14, 0.6
.macro TELE k, n
    bl xd
    ldr d1, [x23, #E_C+8*\k]
    fsub d1, d1, d\n
    fmul d1, d11, d1
    fadd d1, d\n, d1
.endm
    TELE 0, 8
    bl 6f
    str d0, [x23, #E_AT]
    TELE 1, 9
    cbnz w28, 3f
    fadd d0, d1, d0
    fsub d0, d0, d15
    b 4f
3:  KW 2, 2.9
    fmul d0, d0, d2
    fadd d0, d1, d0
4:  str d0, [x23, #E_AT+8]
    TELE 2, 10
    bl 6f
    str d0, [x23, #E_AT+16]
    cbz w28, 5f
    ldr w9, [x22, #G_LEVEL]
    cbz w9, 5f
    cmp w9, #2
    b.eq 7f
    mov w0, #3
    bl xi
    cbz w0, 7f
5:  EM PORTAL
7:  subs w26, w26, #1
    b.ne 2b
    b le_end
6:  fsub d0, d0, d15
    cbnz w28, 1f
    fadd d0, d1, d0
    fadd d0, d0, d15
    ret
1:  fmul d0, d0, d14
    fadd d0, d0, d0
    fadd d0, d1, d0
    ret
le_ender:
    mov w9, #127
    mov w10, #127
    mov w28, #1
    b le_tele

le_spark:
    mov w21, #T_ELECTRIC_SPARK
    cmp w19, #3
    b.hs le_faces
    mov w26, #10
    mov w27, #19
    bl alongax
    b le_end
le_wax:
    mov w21, #T_WAX_ON
    b le_faces
le_waxoff:
    mov w21, #T_WAX_OFF
    b le_faces
le_scrape:
    mov w21, #T_SCRAPE
le_faces:
    mov w26, #3
    mov w27, #5
    bl onfaces
    b le_end
le_crackegg:
    mov w21, #T_EGG_CRACK
    mov w26, #3
    mov w27, #6
    bl onfaces
    b le_end

; LevelEventHandler 3006: the charge on its way over the faces, or its end
le_charge:
    add x25, x22, #G_RAND
    asr w20, w19, #6
    cmp w20, #0
    b.le 6f
    bl xf
    scvtf s1, w20
    KS s2, 0.1
    fmul s1, s1, s2
    KS s2, 0.3
    fadd s1, s2, s1
    fcmp s0, s1
    b.pl 1f
    bl xf
    bl xf
1:  bl po0
    ands w19, w19, #63
    mov w21, #0
2:  KS s0, 3.1415927
    movi d1, #0
    cbnz w19, 3f
    cmp w21, #0                     ; on all six: turned over below
    fcsel s0, s0, s1, eq
    KD d8, 0.65
    KD d1, 0.57
    cmp w21, #1
    fcsel d8, d8, d1, ls
    b 4f
3:  lsr w9, w19, w21
    tbz w9, #0, 5f
    cmp w21, #1
    fcsel s0, s0, s1, eq
    KD d8, 0.35
4:  str s0, [x23, #E_PO+PO_SCALE]
    mov w0, w21
    bl dv
    add w0, w20, #1
    bl xi
    mov w26, w0
    fmov d9, #0.5
    KW 10, 0.005
41: cbz w26, 5f
.macro ONAX k, n
    fcmp d\n, #0.0
    b.eq 42f
    fmul d0, d\n, d8
    b 43f
42: bl xd
    fsub d0, d0, d9
43: ldr d1, [x23, #E_C+8*\k]
    fadd d1, d1, d9
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
.macro ONV k, n
    bl xd
    fadd d0, d0, d0
    fmov d1, #1.0
    fsub d0, d0, d1
    fmul d0, d0, d10
    movi d1, #0
    fcmp d\n, #0.0
    fcsel d0, d0, d1, eq
    str d0, [x23, #E_V+8*\k]
.endm
    ONAX 0, 11
    ONAX 1, 12
    ONAX 2, 13
    ONV 0, 11
    ONV 1, 12
    ONV 2, 13
    EMO SCULK_CHARGE
    sub w26, w26, #1
    b 41b
5:  add w21, w21, #1
    cmp w21, #6
    b.ne 2b
    b le_end
6:  ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    bl fl
    tst w0, #SF_FULLCOLL
    KS s8, 0.45
    KS s1, 0.25
    fcsel s8, s8, s1, ne
    mov w26, #40
    mov w9, #20
    csel w26, w26, w9, ne
    KS s9, 0.07
7:
.macro POPAX k
    bl xf
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    fmul s1, s0, s8
    fcvt d1, s1
    ldr d2, [x23, #E_C+8*\k]
    fmov d3, #0.5
    fadd d2, d2, d3
    fadd d1, d2, d1
    str d1, [x23, #E_AT+8*\k]
    fmul s0, s0, s9
    fcvt d0, s0
    str d0, [x23, #E_V+8*\k]
.endm
    POPAX 0
    POPAX 1
    POPAX 2
    EM SCULK_CHARGE_POP
    subs w26, w26, #1
    b.ne 7b
    b le_end
le_shriek:
    ATMID
    bl po0
    mov w26, #0
1:  scvtf s0, w26
    str s0, [x23, #E_PO+PO_SCALE]
    EMO SHRIEK
    add w26, w26, #5
    cmp w26, #50
    b.ne 1b
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    bl fl
    tst w0, #SF_WATERLOGGED
    b.ne le_end
    add x25, x22, #G_RAND
    bl xf
    b le_end

; trial spawners and vaults
twof:                               ; the two draws of the pitch of their sounds
    str x30, [sp, #-16]!
    bl xf
    bl xf
    ldr x30, [sp], #16
    ret
le_tspawns:
    bl twof
le_tspawn:
    cmp w19, #1
    mov w9, #T_SOUL_FIRE_FLAME
    mov w10, #T_FLAME
    csel w21, w9, w10, eq
    mov w26, #20
1:  bl wide
    EM SMOKE
    mov w0, w21
    bl em0
    subs w26, w26, #1
    b.ne 1b
    b le_end
le_tdetect:
    mov w21, #T_TRIAL_SPAWNER_DETECTION
    b 1f
le_tominous:
    mov w21, #T_TRIAL_SPAWNER_DETECTION_OMINOUS
1:  bl twof
    bl tdet
    b le_end
tdet:
    str x30, [sp, #-16]!
    cmp w19, #10
    mov w9, #10
    csel w9, w19, w9, lt
    add w9, w9, w9, lsl #2
    adds w26, w9, #30
    b.le 9f
    KD d8, 0.65
    KD d9, 0.1
    KD d10, 0.8
1:
.irp k, 0, 2
    bl xf
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    fcvt d0, s0
    fmul d0, d0, d8
    ldr d1, [x23, #E_C+8*\k]
    fmov d2, #0.5
    fadd d1, d1, d2
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    bl xf
    fcvt d0, s0
    fmul d0, d0, d10
    ldr d1, [x23, #E_C+8]
    fadd d1, d1, d9
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8]
    mov w0, w21
    bl em0
    subs w26, w26, #1
    b.ne 1b
9:  ldr x30, [sp], #16
    ret
le_tejects:
    bl twof
le_teject:
    mov w26, #20
    KD d8, 0.02
    KD d9, 0.4
    KD d10, 0.2
    fmov d11, #0.25
1:
.irp k, 0, 1, 2
    bl xd
    fmul d0, d0, d10
    ldr d1, [x23, #E_C+8*\k]
    fadd d1, d1, d9
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    bl xg3
    ldr d12, [x23, #E_V+16]
    fmul d0, d12, d11
    str d0, [x23, #E_V+16]
    EM SMALL_FLAME
    str d12, [x23, #E_V+16]
    EM SMOKE
    subs w26, w26, #1
    b.ne 1b
    b le_end
; w21 = the flame of a vault or spawner, ominous with w19
vflame:
    cmp w19, #0
    mov w9, #T_SOUL_FIRE_FLAME
    mov w10, #T_SMALL_FLAME
    csel w21, w9, w10, ne
    ret
; E_AT[k] = corner + (nextDouble * (d9 - d10) + d10)
.macro RBET k
    bl xd
    fsub d1, d9, d10
    fmul d0, d0, d1
    fadd d0, d0, d10
    ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
le_vopen:
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    LID w10, VAULT
    cmp w9, w10
    b.ne le_end
    bl vflame
    mov w26, #20
1:  KD d9, 0.9
    KD d10, 0.1
    RBET 0
    fmov d9, #0.75
    fmov d10, #0.25
    RBET 1
    KD d9, 0.9
    KD d10, 0.1
    RBET 2
    EM SMOKE
    mov w0, w21
    bl em0
    subs w26, w26, #1
    b.ne 1b
    bl twof
    b le_end
le_vclose:
    bl vflame
    mov w26, #20
    KD d8, 0.02
    KD d9, 0.6
    KD d10, 0.4
1:  RBET 0
    RBET 1
    RBET 2
    bl xg3
    mov w0, w21
    bl em0
    subs w26, w26, #1
    b.ne 1b
    bl twof
    b le_end
le_cobweb:
    mov w26, #10
    KD d8, 0.02
1:  bl xg3
    RD 0
    RD 1
    RD 2
    EM POOF
    subs w26, w26, #1
    b.ne 1b
    bl twof
    b le_end
le_tomen:
    bl twof
    mov w19, #0
    mov w21, #T_TRIAL_SPAWNER_DETECTION_OMINOUS
    bl tdet
    mov w26, #20
    KD d8, 0.02
1:  bl wide
    bl xg3
    EM TRIAL_OMEN
    EM SOUL_FIRE_FLAME
    subs w26, w26, #1
    b.ne 1b
    b le_end

; ---------------------------------------------------------------- what entities show
.section __DATA,__const
.p2align 3
bspeed: .double 0.02, 0.02, 0.02, 0.01  ; bursts: villager, taming, allay, dolphin
bup: .double 1.0, 0.5, 0.5, 0.2
bcount: .byte 5, 7, 3, 7
; bursts of entity events: entity (0 any, 1 the tame ones), event, type, kind of burst
.macro EV who, ev, t, b
    .byte \who, \ev, T_\t, \b
.endm
.set W_ANY, 0
.set W_TAME, 1
.set W_VILLAGER, 2
.set W_ALLAY, 3
.set W_DOLPHIN, 4
.set W_OCELOT, 5
evs:
EV W_VILLAGER, 12, HEART, 0
EV W_VILLAGER, 13, ANGRY_VILLAGER, 0
EV W_VILLAGER, 14, HAPPY_VILLAGER, 0
EV W_VILLAGER, 42, SPLASH, 0
    .byte W_VILLAGER, 18, 255, 0
EV W_ALLAY, 18, HEART, 2
EV W_DOLPHIN, 38, HAPPY_VILLAGER, 3
EV W_OCELOT, 41, HEART, 1
EV W_OCELOT, 40, SMOKE, 1
EV W_TAME, 7, HEART, 1
EV W_TAME, 6, SMOKE, 1
EV W_ANY, 18, HEART, 1
    .byte 255, 255, 255, 255
.set NWHO, 0
.p2align 3
whos:
.text
.macro WHO text, w
    .set NWHO, NWHO+1
    .section __TEXT,__cstring,cstring_literals
Lwho\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lwho\@, \w
    .text
.endm
WHO villager, W_VILLAGER
WHO allay, W_ALLAY
WHO dolphin, W_DOLPHIN
WHO ocelot, W_OCELOT
.irp n, wolf, cat, parrot, nautilus, zombie_nautilus, horse, donkey, mule, llama, trader_llama, camel, camel_husk, skeleton_horse, zombie_horse
WHO \n, W_TAME
.endr
.zerofill __DATA,__bss,whoids,NWHO*4,2
.p2align 2

; d8-d10 feet, d11 width, d12 height, d14 up: E_AT somewhere in the box: x, y, z of getRandomX(1), Y, Z(1)
inbox:
    str x30, [sp, #-16]!
.macro INBOXH k, n
    bl xd
    fadd d0, d0, d0
    fmov d1, #1.0
    fsub d0, d0, d1
    fmul d0, d11, d0
    fadd d0, d\n, d0
    str d0, [x23, #E_AT+8*\k]
.endm
    INBOXH 0, 8
    bl xd
    fmul d0, d12, d0
    fadd d0, d9, d0
    fadd d0, d0, d14
    str d0, [x23, #E_AT+8]
    INBOXH 2, 10
    ldr x30, [sp], #16
    ret
; feet and size from d0-d4
.macro BODYARGS
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov d11, d3
    fmov d12, d4
.endm

; _pt_pot(w1 x, w2 y, w3 z): something went into the decorated pot there: its dust (decorated_pot.rs, pot_store's caller)
FN _pt_pot
    fmov d3, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    MOV64 x9, 0x3ff3333333333333    ; 1.2
    fmov d4, x9
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d3
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp xzr, xzr, [sp, #16]
    str xzr, [sp, #32]
    mov w0, #T_DUST_PLUME
    mov x1, #0
    mov w2, #7
    mov w3, #0
    mov w4, #0
    add x5, sp, #16
    bl _pt_packet
    ldp x29, x30, [sp], #48
    ret

; _pt_burst(w0 T_*, w1 count, d0-d2 feet, d3 width, d4 height, d5 above, d6 speed, 0 at rest without draws)
; particles about an entity: around_self
FN _pt_burst
    EFRAME
    add x25, x22, #G_RAND
    mov w21, w0
    mov w26, w1
    BODYARGS
    fmov d14, d5
    fmov d15, d6
    bl vz
1:  cmp w26, #0
    b.le 9f
    fcmp d15, #0.0
    b.eq 2f
.irp k, 0, 1, 2
    bl xg
    fmul d0, d0, d15
    str d0, [x23, #E_V+8*\k]
.endr
2:  bl inbox
    mov w0, w21
    bl em0
    sub w26, w26, #1
    b 1b
9:  LEAVE

; _pt_entity_event(w0 entity type id, w1 event, d0-d2 feet, d3 width, d4 height) -> 1 if it shows particles
; Hearts, smoke and so on of villagers and animals, and the poof of a death (60) or a spawner (20).
FN _pt_entity_event
    ENTER
    cmp w1, #60
    ccmp w1, #20, #4, ne
    b.ne 1f
    bl _pt_poof
    mov w0, #1
    b 9f
1:  mov w10, #W_ANY
    adrp x9, whoids@PAGE
    add x9, x9, whoids@PAGEOFF
    mov w11, #0
2:  ldr w12, [x9, w11, uxtw #2]
    cmp w12, w0
    b.eq 3f
    add w11, w11, #1
    cmp w11, #NWHO
    b.ne 2b
    b 4f
3:  adrp x9, whos@PAGE
    add x9, x9, whos@PAGEOFF
    add x9, x9, w11, uxtw #4
    ldr w10, [x9, #8]
4:  ADR x9, evs
5:  ldrb w11, [x9], #4
    cmp w11, #255
    b.eq 8f
    cmp w11, #W_ANY
    ccmp w11, w10, #4, ne
    b.ne 5b
    ldurb w11, [x9, #-3]
    cmp w11, w1
    b.ne 5b
    ldurb w0, [x9, #-2]
    cmp w0, #255
    b.eq 8f
    ldurb w11, [x9, #-1]
    ADR x9, bspeed
    ldr d6, [x9, w11, uxtw #3]
    ADR x9, bup
    ldr d5, [x9, w11, uxtw #3]
    ADR x9, bcount
    ldrb w1, [x9, w11, uxtw]
    bl _pt_burst
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; _pt_poof(d0-d2 feet, d3 width, d4 height): the cloud of a dead or a spawned mob
FN _pt_poof
    EFRAME
    add x25, x22, #G_LRAND
    BODYARGS
    movi d14, #0
    fmov d15, d8
    KD d8, 0.02
    mov w26, #20
1:  bl xg3
    fmov d8, d15
    bl inbox
    KD d8, 0.02
    fmov d3, #10.0
.irp k, 0, 1, 2
    ldr d0, [x23, #E_AT+8*\k]
    ldr d1, [x23, #E_V+8*\k]
    fmul d1, d1, d3
    fsub d0, d0, d1
    str d0, [x23, #E_AT+8*\k]
.endr
    EM POOF
    subs w26, w26, #1
    b.ne 1b
    LEAVE

; _pt_teleport(LR *of the entity, const f64 from[3], const f64 to[3], d0 width, d1 height): entity event 46
FN _pt_teleport
    EFRAME
    mov x25, x0
    mov x19, x1
    mov x20, x2
    fmov d8, d0
    fmov d9, d1
    mov w26, #0
1:  scvtf d10, w26
    MOV32 w9, 127
    scvtf d0, w9
    fdiv d10, d10, d0
.irp k, 0, 1, 2
    bl xf
    fmov s1, #0.5
    fsub s0, s0, s1
    KS s1, 0.2
    fmul s0, s0, s1
    fcvt d0, s0
    str d0, [x23, #E_V+8*\k]
.endr
.irp k, 0, 1, 2
    bl xd
    .if \k == 1
    fmul d0, d0, d9
    .else
    fmov d1, #0.5
    fsub d0, d0, d1
    fmul d0, d0, d8
    fadd d0, d0, d0
    .endif
    ldr d1, [x19, #8*\k]
    ldr d2, [x20, #8*\k]
    fsub d2, d2, d1
    fmul d2, d10, d2
    fadd d1, d1, d2
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    EM PORTAL
    add w26, w26, #1
    cmp w26, #128
    b.ne 1b
    LEAVE

; Vec3.xRot(c d10, s d11) then yRot(c d12, s d13) of d0-d2. Leaf
rots:
    fmul d3, d1, d10
    fmul d4, d2, d11
    fadd d3, d3, d4
    fmul d4, d2, d10
    fmul d5, d1, d11
    fsub d2, d4, d5
    fmov d1, d3
    fmul d3, d0, d12
    fmul d4, d2, d13
    fadd d3, d3, d4
    fmul d4, d2, d12
    fmul d5, d0, d13
    fsub d2, d4, d5
    fmov d0, d3
    ret
; _pt_eat(w0 item, const IQ *or NULL, w2 count, LR *, d0-d2 x, height of the eyes, z, s3 yaw, s4 pitch in degrees):
; crumbs of what is being eaten, in front of the face
FN _pt_eat
    EFRAME
    mov x25, x3
    mov w26, w2
    stp d0, d1, [x23, #E_C]
    str d2, [x23, #E_C+16]
    fmov s8, s3
    fmov s9, s4
    mov x2, x1
    mov w1, w0
    add x0, x23, #E_PO
    bl _pt_po_item
    KS s0, 0.017453292
    fneg s8, s8
    fneg s9, s9
    fmul s8, s8, s0
    fmul s9, s9, s0
    fcvt d0, s9
    bl _jm_cos
    fcvt d10, s0
    fcvt d0, s9
    bl _jm_sin
    fcvt d11, s0
    fcvt d0, s8
    bl _jm_cos
    fcvt d12, s0
    fcvt d0, s8
    bl _jm_sin
    fcvt d13, s0
1:  cmp w26, #0
    b.le 9f
    bl xf
    fcvt d8, s0
    bl xf
    fcvt d1, s0
    fmov d2, #0.5
    fsub d0, d8, d2
    KD d3, 0.1
    fmul d0, d0, d3
    fmul d1, d1, d3
    fadd d1, d1, d3
    movi d2, #0
    bl rots
    KD d3, 0.05
    fadd d1, d1, d3
    stp d0, d1, [x23, #E_V]
    str d2, [x23, #E_V+16]
    bl xf
    fneg s0, s0
    fcvt d8, s0
    bl xf
    fcvt d0, s0
    KD d2, 0.6
    KD d3, 0.3
    fmul d1, d8, d2
    fsub d1, d1, d3
    fmov d4, #0.5
    fsub d0, d0, d4
    fmul d0, d0, d3
    bl rots
    ldp d3, d4, [x23, #E_C]
    ldr d5, [x23, #E_C+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
    EMO ITEM
    sub w26, w26, #1
    b 1b
9:  LEAVE

; _pt_item_burst(w0 item, const IQ *or NULL, w2 1 to scatter as an egg does, d0-d2): a snowball or an egg bursts
FN _pt_item_burst
    EFRAME
    add x25, x22, #G_RAND
    mov w19, w2
    stp d0, d1, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
    mov x2, x1
    mov w1, w0
    add x0, x23, #E_PO
    bl _pt_po_item
    bl vz
    mov w26, #8
1:  cbz w19, 2f
.irp k, 0, 1, 2
    bl xf
    fcvt d0, s0
    fmov d1, #0.5
    fsub d0, d0, d1
    KD d1, 0.08
    fmul d0, d0, d1
    str d0, [x23, #E_V+8*\k]
.endr
2:  EMO ITEM
    subs w26, w26, #1
    b.ne 1b
    LEAVE

; what an effect looks like about its bearer: SW {u32 T_*, u32 ARGB}
.set SW_TYPE, 0
.set SW_COLOR, 4
.section __DATA,__const
.p2align 3
.macro OWN text, t
    .section __TEXT,__cstring,cstring_literals
Lown\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lown\@, T_\t
.endm
owns:
OWN trial_omen, TRIAL_OMEN
OWN raid_omen, RAID_OMEN
OWN wind_charged, SMALL_GUST
OWN weaving, ITEM_COBWEB
OWN oozing, ITEM_SLIME
OWN infested, INFESTED
OWN freezing, FREEZING
.set NOWN, 7
.text
.zerofill __DATA,__bss,ownids,NOWN*4,2
.p2align 2
; _pt_sw_effect(SW *out, w1 effect id, w2 ambient)
FN _pt_sw_effect
    ADR x9, ownids
    mov w10, #0
1:  ldr w11, [x9, w10, uxtw #2]
    cmp w11, w1
    b.eq 2f
    add w10, w10, #1
    cmp w10, #NOWN
    b.ne 1b
    stp x29, x30, [sp, #-32]!
    stp x0, x2, [sp, #16]
    mov w0, #SEC_EFFECTS
    str w1, [sp, #28]
    mov x1, #0
    bl _pack_sec
    ldr w1, [sp, #28]
    add x9, x0, w1, uxtw #4
    ldr w9, [x9, #EF_COLOR]
    ldr x0, [sp, #16]
    ldr w2, [sp, #24]
    ldp x29, x30, [sp], #32
    mov w10, #38
    mov w11, #255
    cmp w2, #0
    csel w10, w10, w11, ne
    bfi w9, w10, #24, #8
    mov w10, #T_ENTITY_EFFECT
    stp w10, w9, [x0]
    ret
2:  ADR x9, owns
    add x9, x9, w10, uxtw #4
    ldr w10, [x9, #8]
    mov w9, #-1                     ; white: slime and cobweb crumbs take it
    stp w10, w9, [x0]
    ret
; _pt_sw_read(SW *out, w1 room, const u8 *list, w3 bytes) -> how many, -1 when it is broken: the entity data
; DATA_EFFECT_PARTICLES as a server sends it
FN _pt_sw_read
    EFRAME
    mov x25, x0
    mov w22, w1
    mov x19, x2
    add x20, x2, w3, uxtw
    stp xzr, xzr, [x23, #E_AT]
    str xzr, [x23, #E_AT+16]
    mov w24, #0
    mov w28, #0
    bl rvar
    mov w9, w0
    str w9, [x23, #E_I]
1:  cbnz w28, 8f
    ldr w9, [x23, #E_I]
    cmp w9, #0
    b.le 7f
    sub w9, w9, #1
    str w9, [x23, #E_I]
    bl rvar
    cbnz w28, 8f
    str x19, [x23, #E_T+40]
    mov w27, #0                     ; how its options are written, when it has some
    add x21, x23, #E_PO
    str x22, [x23, #E_T+48]
    ADR x22, pg
    bl rpart
    ldr x22, [x23, #E_T+48]
    tbnz w0, #31, 8f
    cmp w24, w22
    b.hs 1b
    mov w9, #-1                     ; white, but for the kinds that begin with a colour
    sub w10, w27, #2
    cmp w10, #3
    b.hi 2f
    ldr x9, [x23, #E_T+40]
    ldr w9, [x9]
    rev w9, w9
    orr w10, w9, #0xff000000
    cmp w27, #2                     ; only the first of them has an alpha of its own
    csel w9, w9, w10, eq
2:  add x10, x25, w24, uxtw #3
    stp w0, w9, [x10]
    add w24, w24, #1
    b 1b
7:  mov w0, w24
    b 9f
8:  mov w0, #-1
9:  LEAVE
; _pt_swirl(const SW *, w1 how many, w2 1 all ambient, 2 invisible, d0-d2 feet, d3 width, d4 height): once a tick
FN _pt_swirl
    cbz w1, 9f
    EFRAME
    add x25, x22, #G_RAND
    mov x19, x0
    mov w20, w1
    BODYARGS
    tst w2, #2
    mov w0, #4
    mov w9, #15
    csel w0, w9, w0, ne
    tst w2, #1
    add w9, w0, w0, lsl #2
    csel w0, w9, w0, ne
    bl xi
    cbnz w0, 8f
    mov w0, w20
    bl xi
    add x19, x19, w0, uxtw #3
    fmov d15, #0.5
.macro HALFX k, n
    bl xd
    fadd d0, d0, d0
    fmov d1, #1.0
    fsub d0, d0, d1
    fmul d0, d0, d15
    fmul d0, d11, d0
    fadd d0, d\n, d0
    str d0, [x23, #E_AT+8*\k]
.endm
    HALFX 0, 8
    bl xd
    fmul d0, d12, d0
    fadd d0, d9, d0
    str d0, [x23, #E_AT+8]
    HALFX 2, 10
    fmov d0, #1.0
    stp d0, d0, [x23, #E_V]
    str d0, [x23, #E_V+16]
    bl po0
    add x0, x23, #E_PO
    ldp w21, w1, [x19]
    bl argb
    mov w0, w21
    add x1, x23, #E_PO
    bl em
8:  LEAVE
9:  ret

; _pt_sprint(LVL *, const i32 support[3] or NULL, LR *or NULL for the player, d0-d2 feet, d3 width, d4 mx, d5 mz):
; dust behind a sprinting body, once a tick
FN _pt_sprint
    EFRAME
    mov x24, x0
    mov x19, x1
    add x25, x22, #G_RAND
    cmp x2, #0
    csel x25, x2, x25, ne
    BODYARGS
    fmov d13, d5
    KW 0, 0.2
    fsub d0, d9, d0
    fcvtms w20, d0
    cbz x19, 1f
    ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    stp w1, w2, [x23, #E_I]
    str w3, [x23, #E_I+8]
    bl st_at
    bl bt
    tbnz w0, #BT_TALL, 2f
    b 11f
1:  fcvtms w9, d8
    str w9, [x23, #E_I]
    fcvtms w9, d10
    str w9, [x23, #E_I+8]
11: str w20, [x23, #E_I+4]
2:  ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    mov w20, w0
    STATEREC 9, 0, 10
    ldrb w9, [x9, #ST_RENDER]
    cmp w9, #1
    b.eq 9f
    bl xd
    fmov d14, d0
    bl xd
    fmov d15, d0
    add x0, x23, #E_PO
    mov w1, w20
    ldp w2, w3, [x23, #E_I]
    ldr w4, [x23, #E_I+8]
    bl _pt_po_block
.macro INCOL k, n, r
    fmov d1, #0.5
    fsub d0, d\r, d1
    fmul d0, d0, d11
    fadd d0, d\n, d0
    fcvtms w9, d\n
    ldr w10, [x23, #E_I+4*\k]
    cmp w9, w10
    b.eq 3f
    scvtf d1, w10
    fmov d2, #1.0
    fadd d2, d1, d2
    fmax d0, d0, d1
    fmin d0, d0, d2
3:  str d0, [x23, #E_AT+8*\k]
.endm
    INCOL 0, 8, 14
    INCOL 2, 10, 15
    KD d0, 0.1
    fadd d0, d9, d0
    str d0, [x23, #E_AT+8]
    fmov d1, #-4.0
    fmul d0, d12, d1
    fmul d2, d13, d1
    fmov d1, #1.5
    stp d0, d1, [x23, #E_V]
    str d2, [x23, #E_V+16]
    EMO BLOCK
9:  LEAVE

; _pt_land(w0 state, w1 count, d0-d2 feet, d3 speed): dust of a landing
FN _pt_land
    EFRAME
    add x25, x22, #G_RAND
    mov w19, w1
    stp d0, d1, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
    fmov d8, d3
    KD d3, 0.2
    fsub d1, d1, d3
    mov w1, w0
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    add x0, x23, #E_PO
    bl _pt_po_block
    ldp d9, d10, [x23, #E_AT]
    ldr d11, [x23, #E_AT+16]
    movi d12, #0
    cbnz w19, 1f                    ; 0 is one that lies still, as in the packet
    stp xzr, xzr, [x23, #E_V]
    str xzr, [x23, #E_V+16]
    b 2f
1:  cmp w19, #0
    b.le 9f
.macro LANDAX k, n                  ; the spread is 0, but it is drawn
    bl xg
    fmul d0, d0, d12
    fadd d0, d\n, d0
    str d0, [x23, #E_AT+8*\k]
.endm
    LANDAX 0, 9
    LANDAX 1, 10
    LANDAX 2, 11
    bl xg3
2:  EMO BLOCK
    sub w19, w19, #1
    b 1b
9:  LEAVE

; _pt_sweep(d0-d2 feet, d3 height, s4 yaw in degrees)
FN _pt_sweep
    EFRAME
    BODYARGS
    KS s0, 0.017453292
    fmul s13, s4, s0
    fcvt d13, s13
    fmov d0, d13
    bl _jm_sin
    fcvt d0, s0
    fsub d8, d8, d0
    fmov d0, d13
    bl _jm_cos
    fcvt d0, s0
    fadd d10, d10, d0
    fmov d1, #0.5
    fmul d1, d11, d1
    fadd d9, d9, d1
    stp d8, d9, [x23, #E_AT]
    str d10, [x23, #E_AT+16]
    bl vz
    EM SWEEP_ATTACK
    LEAVE

; _pt_splash(LR *, const f64 motion[3], d0-d2 feet, s3 width): the bubbles and the splash of an entity that enters
; water, after the two draws of its sound
FN _pt_splash
    EFRAME
    mov x25, x0
    mov x19, x1
    fmov d8, d0
    fmov d10, d2
    fcvtms w9, d1
    scvtf s0, w9
    fmov s1, #1.0
    fadd s0, s0, s1
    fcvt d0, s0
    str d0, [x23, #E_AT+8]
    fmov s0, #20.0
    fmul s0, s3, s0
    fadd s9, s1, s0
    fcvt d11, s3
    mov w21, #T_BUBBLE
1:  mov w26, #0
2:  scvtf s0, w26
    fcmp s0, s9
    b.pl 4f
.macro AROUND k, n
    bl xd
    fadd d0, d0, d0
    fmov d1, #1.0
    fsub d0, d0, d1
    fmul d0, d0, d11
    fadd d0, d\n, d0
    str d0, [x23, #E_AT+8*\k]
.endm
    AROUND 0, 8
    AROUND 2, 10
    ldp q0, q1, [x19]
    str q0, [x23, #E_V]
    str d1, [x23, #E_V+16]
    cmp w21, #T_BUBBLE
    b.ne 3f
    bl xd
    KW 1, 0.2
    fmul d0, d0, d1
    ldr d1, [x19, #8]
    fsub d0, d1, d0
    str d0, [x23, #E_V+8]
3:  mov w0, w21
    bl em0
    add w26, w26, #1
    b 2b
4:  cmp w21, #T_SPLASH
    mov w21, #T_SPLASH
    b.ne 1b
    LEAVE

; _pt_drown(w0 count, d0-d2 where, d3-d5 velocity): the bubbles of someone drowning, 8 at a time
FN _pt_drown
    EFRAME
    add x25, x22, #G_RAND
    mov w26, w0
    stp d0, d1, [x23, #E_C]
    str d2, [x23, #E_C+16]
    stp d3, d4, [x23, #E_V]
    str d5, [x23, #E_V+16]
1:  cmp w26, #0
    b.le 9f
.irp k, 0, 1, 2
    bl xd
    fmov d8, d0
    bl xd
    fsub d0, d8, d0
    ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    EM BUBBLE
    sub w26, w26, #1
    b 1b
9:  LEAVE

; _pt_eye(LVL *, d0-d2 where a thrown eye of ender is, d3-d5 where it was a tick ago): EyeOfEnder.tick on a client, a
; quarter of the way back: four bubbles in water, else a portal particle
FN _pt_eye
    EFRAME
    mov x24, x0
    add x25, x22, #G_RAND
    fsub d3, d0, d3
    fsub d4, d1, d4
    fsub d5, d2, d5
    stp d3, d4, [x23, #E_V]
    str d5, [x23, #E_V+16]
    fmov d6, #0.25
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    stp d8, d9, [x23, #E_AT]
    str d10, [x23, #E_AT+16]
    fcvtms w1, d8
    fcvtms w2, d9
    fcvtms w3, d10
    bl st_at
    STATEREC 9, 0, 10
    ldrb w9, [x9, #ST_FLUID]
    cmp w9, #1
    b.ne 2f
    mov w20, #4
1:  EM BUBBLE
    subs w20, w20, #1
    b.ne 1b
    LEAVE
2:
.irp k, 0, 2
    bl xd
    KD d1, 0.6
    fmul d0, d0, d1
    ldr d1, [x23, #E_AT+8*\k]
    fadd d0, d1, d0
    KD d1, 0.3
    fsub d0, d0, d1
    str d0, [x23, #E_AT+8*\k]
.endr
    fmov d0, #0.5
    fsub d0, d9, d0
    str d0, [x23, #E_AT+8]
    EM PORTAL
    LEAVE

; _pt_breeze(LVL *, const i32 on[3] the block it stands on, w2 0 on the ground, 1 sliding, 2 in a long jump,
; d0-d2 feet, d3-d5 velocity): breezes.rs: 1, 20 or 3 crumbs at rest of the block at its feet, or of the one it stands on
FN _pt_breeze
    EFRAME
    mov x24, x0
    mov x19, x1
    mov w21, w2
    stp d0, d1, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    cmp w21, #2
    b.ne 1f
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    KW 3, 0.1
    fadd d1, d1, d3
    stp d0, d1, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
1:  stp w1, w2, [x23, #E_I]
    str w3, [x23, #E_I+8]
    bl st_at
    mov w20, w0
    bl fl
    tbz w0, #11, 2f                 ; SF_AIR
    ldp w1, w2, [x19]
    ldr w3, [x19, #8]
    stp w1, w2, [x23, #E_I]
    str w3, [x23, #E_I+8]
    bl st_at
    mov w20, w0
    bl fl
    tbnz w0, #11, 9f                ; there are no crumbs of air
2:  STATEREC 9, 20, 10
    ldrb w9, [x9, #ST_RENDER]
    cmp w9, #1
    ccmp w21, #2, #4, eq
    b.eq 3f                         ; the trail of a jump does not ask whether the block is seen
    cmp w9, #1
    b.eq 9f
3:  add x0, x23, #E_PO
    mov w1, w20
    ldp w2, w3, [x23, #E_I]
    ldr w4, [x23, #E_I+8]
    bl _pt_po_block
    bl vz
    cmp w21, #1
    mov w20, #1
    mov w9, #20
    csel w20, w9, w20, eq
    mov w9, #3
    csel w20, w9, w20, hi
4:  EMO BLOCK
    subs w20, w20, #1
    b.ne 4b
9:  LEAVE

; _pt_witch(LR *or NULL for the engine's, d0-d2 feet, d3 height): Witch.handleEntityEvent(15), the magic over its hat:
; ten or more puffs, and after each it is drawn again whether that was enough
FN _pt_witch
    EFRAME
    add x9, x22, #G_RAND
    cmp x0, #0
    csel x25, x9, x0, eq
    fadd d9, d1, d3
    fmov d3, #0.5
    fadd d9, d9, d3
    fmov d8, d0
    fmov d10, d2
    KW 11, 0.13
    bl vz
    mov w26, #0
1:  mov w0, #35
    bl xi
    add w0, w0, #10
    cmp w26, w0
    b.ge 9f
.irp k, 0, 1, 2
    bl xg
    fmul d0, d0, d11
    .if \k == 0
    fadd d0, d8, d0
    .elseif \k == 1
    fadd d0, d9, d0
    .else
    fadd d0, d10, d0
    .endif
    str d0, [x23, #E_AT+8*\k]
.endr
    EM WITCH
    add w26, w26, #1
    b 1b
9:  LEAVE

; _pt_spit(d0-d2 where, d3-d5 velocity): a llama spits (LlamaSpit.recreateFromPacket), seven drops, each faster
FN _pt_spit
    EFRAME
    add x25, x22, #G_RAND
    stp d0, d1, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
    str d4, [x23, #E_V+8]
    fmov d8, d3
    fmov d10, d5
    mov w26, #0
1:  scvtf d0, w26
    KD d1, 0.1
    fmul d0, d1, d0
    KD d1, 0.4
    fadd d0, d1, d0
    fmul d1, d8, d0
    str d1, [x23, #E_V]
    fmul d1, d10, d0
    str d1, [x23, #E_V+16]
    EM SPIT
    add w26, w26, #1
    cmp w26, #7
    b.ne 1b
    LEAVE

; _pt_note(w0 x, w1 y, w2 z, w3 note 0 to 24): a note block plays
FN _pt_note
    EFRAME
    mov w19, w3
    EBLOCK w0, w1, w2
    ATMID
    AC 1, 1.2
    scvtf d0, w19
    fmov d1, #24.0
    fdiv d0, d0, d1
    str d0, [x23, #E_V]
    EM NOTE
    LEAVE

; _pt_ore(LVL *, w1 x, w2 y, w3 z, LR *or NULL): redstone ore is touched
FN _pt_ore
    EFRAME
    mov x24, x0
    add x25, x22, #G_LRAND
    cmp x4, #0
    csel x25, x4, x25, ne
    EBLOCK w1, w2, w3
    bl ore
    LEAVE
ore:                                ; dust on the faces that are not covered
    str x30, [sp, #-16]!
    fmov s0, #1.0
    bl reddust
    mov w28, #0
1:  mov w0, w28
    bl st_dir
    bl fl
    tst w0, #SF_SOLIDRENDER
    b.ne 5f
    mov w0, w28
    bl dv
.macro OREAX k, n
    fcmp d\n, #0.0
    b.eq 3f
    fmov d0, #0.5625
    fmul d0, d0, d\n
    fmov d1, #0.5
    fadd d0, d1, d0
    b 4f
3:  bl xf
    fcvt d0, s0
4:  ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
    OREAX 0, 11
    OREAX 1, 12
    OREAX 2, 13
    EMO DUST
5:  add w28, w28, #1
    cmp w28, #6
    b.ne 1b
    ldr x30, [sp], #16
    ret

; ---------------------------------------------------------------- what blocks do on their own
; ClientLevel.animateTick: 667 blocks within 16 and 667 within 32 of the player's, from the engine's generator.
.set PA_RAIN, 0                     ; fn(w0 x, w1 y, w2 z) -> 1 if it rains on that block, or NULL
.set PA_BIOME, 8                    ; fn(LVL *, w1 x, w2 y, w3 z) -> biome registry id, or NULL. Only the nether has particles
.set PA_GATEWAY, 16                 ; fn(w0 x, w1 y, w2 z) -> how many faces of an end gateway are to be seen, or NULL
.set PA_DARKEN, 24                  ; i32 skyDarken 0 to 11
.set PA_FLAGS, 28                   ; u32 1 thunders, 4 fireflies are heard, 8 creakings are active
.set PA_MARKER, 32                  ; u32 block id + 1 of the barrier or light in a creative player's hand, 0 none
.set PA_SIZE, 40
.set AN_PA, E_SIZE
.set AN_N, E_SIZE + 8               ; what is left; odd: the wide round
.set AN_R, E_SIZE + 12
.set AN_FLUID, E_SIZE + 16          ; w fluid, level
.set AN_STATE, E_SIZE + 24
.set AN_SIZE, E_SIZE + 32
.zerofill __DATA,__bss,ambp,4*8,3   ; u32 biome id, f32 chance ... in the order of ambt
.section __DATA,__const
.p2align 3
.macro AMB text, t, p
    .section __TEXT,__cstring,cstring_literals
Lamb\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lamb\@
    .single \p
    .long T_\t
.endm
ambs:
AMB basalt_deltas, WHITE_ASH, 0.118093334
AMB crimson_forest, CRIMSON_SPORE, 0.025
AMB soul_sand_valley, ASH, 0.00625
AMB warped_forest, WARPED_SPORE, 0.01428
.set NAMB, 4
.text
.zerofill __DATA,__bss,ambids,NAMB*4,2
.p2align 2

; sound w0 S_* of volume s3 and pitch s4 at the block's corner, its middle, or E_AT
sndc:
    ldp d0, d1, [x23, #E_C]
    ldr d2, [x23, #E_C+16]
    b sndx
sndm:
    ldp d0, d1, [x23, #E_C]
    ldr d2, [x23, #E_C+16]
    fmov d5, #0.5
    fadd d0, d0, d5
    fadd d1, d1, d5
    fadd d2, d2, d5
    b sndx
snda:
    ldp d0, d1, [x23, #E_AT]
    ldr d2, [x23, #E_AT+16]
sndx:
    mov w1, #-1                     ; the sound's own category
    b snd
.macro ONES
    fmov s3, #1.0
    fmov s4, #1.0
.endm
; volume = a + float * b, pitch = c + float * d
.macro VOLP a, b, c, d
    bl xf
    KS s1, \b
    fmul s0, s0, s1
    KS s1, \a
    fadd s8, s1, s0
    bl xf
    KS s1, \d
    fmul s0, s0, s1
    KS s1, \c
    fadd s4, s1, s0
    fmov s3, s8
.endm
; E_AT[k] = corner + float
.macro RF k
    bl xf
    fcvt d0, s0
    ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
; goes to \no unless nextInt(n) is 0
.macro ONEIN n, no
    mov w0, #\n
    bl xi
    cbnz w0, \no
.endm

; the highest y of the column w1 w2 that is not air, below which -> w0 = that y
surface:
    ENTER
    mov w19, w1
    mov w20, w2
    ldp w9, w10, [x24, #LVL_MINY]
    mov w22, w9
    add w21, w9, w10
1:  sub w21, w21, #1
    cmp w21, w22
    b.lt 2f
    mov x0, x24
    mov w1, w19
    mov w2, w21
    mov w3, w20
    bl _lvl_get
    bl fl
    tbnz w0, #11, 1b
2:  mov w0, w21
    LEAVE

; collision box around all of state w0's -> d0 lowest y, d1 highest, d2-d5 x1 x2 z1 z2; zeros without one
bounds:
    str x30, [sp, #-16]!
    mov w1, w0
    ADR x0, outbuf
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl _block_boxes
    movi d0, #0
    movi d1, #0
    movi d2, #0
    movi d3, #0
    movi d4, #0
    movi d5, #0
    cbz w0, 9f
    ADR x9, outbuf
    ldp d2, d0, [x9]
    ldp d4, d3, [x9, #16]
    ldp d1, d5, [x9, #32]
1:  subs w0, w0, #1
    b.eq 9f
    add x9, x9, #48
    ldp d16, d17, [x9]
    ldp d18, d19, [x9, #16]
    ldp d20, d21, [x9, #32]
    fmin d2, d2, d16
    fmin d0, d0, d17
    fmin d4, d4, d18
    fmax d3, d3, d19
    fmax d1, d1, d20
    fmax d5, d5, d21
    b 1b
9:  ldr x30, [sp], #16
    ret

; _pt_animate(LVL *, w1 x, w2 y, w3 z of the player's block, const PA *): once a tick, before _pt_tick
FN _pt_animate
    ENTER AN_SIZE
    mov x23, sp
    ADR x22, pg
    mov x24, x0
    add x25, x22, #G_RAND
    stp w1, w2, [x23, #E_PL]
    str w3, [x23, #E_PL+8]
    str x4, [x23, #AN_PA]
    mov w9, #1334
    str w9, [x23, #AN_N]
an_loop:
    ldr w9, [x23, #AN_N]
    tst w9, #1
    mov w10, #16
    mov w11, #32
    csel w19, w10, w11, eq
.irp k, 0, 1, 2
    mov w0, w19
    bl xi
    ldr w9, [x23, #E_PL+4*\k]
    add w20, w9, w0
    mov w0, w19
    bl xi
    sub w20, w20, w0
    str w20, [x23, #E_I+4*\k]
.endr
    mov x0, x24
    ldr w1, [x23, #E_I]
    mov w2, w20
    bl _lvl_loaded
    cbz w0, an_next
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl st_at
    mov w19, w0
    str w0, [x23, #AN_STATE]
    STATEREC 9, 0, 10
    ldrh w10, [x9, #ST_FLUID]       ; and the level above it
    ldr w11, [x9, #ST_FLAGS]
    str w10, [x23, #AN_FLUID]
    str w11, [x23, #AN_FLUID+4]
    bl corner
    mov w0, w19
    bl si
    ubfx w20, w0, #SI_ARG, #16
    ubfx w0, w0, #SI_CLASS, #6
    cbz w0, an_fluid
    bl vz
    adrp x9, acts@PAGE
    add x9, x9, acts@PAGEOFF
    ldr w10, [x9, w0, uxtw #2]
    add x9, x9, w10, sxtw
    br x9
an_fluid:
    ldrb w9, [x23, #AN_FLUID]
    cbz w9, an_marker
    bl vz
    bl fluidtick
    ONEIN 10, an_marker
    ldrb w9, [x23, #AN_FLUID]
    mov w21, #T_DRIPPING_WATER
    mov w10, #T_DRIPPING_LAVA
    cmp w9, #1
    csel w21, w21, w10, eq
    ldr w0, [x23, #AN_STATE]
    STATEREC 9, 0, 10
    ldrb w28, [x9, #ST_STURDY]
    bl drip
an_marker:
    ldr x9, [x23, #AN_PA]
    ldr w10, [x9, #PA_MARKER]
    cbz w10, 1f
    ldr w0, [x23, #AN_STATE]
    STATEREC 11, 0, 12
    ldrh w11, [x11, #ST_BLOCK]
    sub w10, w10, #1
    cmp w11, w10
    b.ne 1f
    bl vz
    ATMID
    add x0, x23, #E_PO
    ldr w1, [x23, #AN_STATE]
    ldp w2, w3, [x23, #E_I]
    ldr w4, [x23, #E_I+8]
    bl _pt_po_block
    EMO BLOCK_MARKER
1:  ldr x9, [x23, #AN_PA]
    ldr x9, [x9, #PA_BIOME]
    cbz x9, an_next
    ldr w10, [x23, #AN_FLUID+4]
    tst w10, #SF_FULLCOLL
    b.ne an_next
    mov x0, x24
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    blr x9
    ADR x9, ambids
    mov w10, #0
2:  ldr w11, [x9, w10, uxtw #2]
    cmp w11, w0
    b.eq 3f
    add w10, w10, #1
    cmp w10, #NAMB
    b.ne 2b
    b an_next
3:  ADR x26, ambs
    add x26, x26, w10, uxtw #4
    bl xf
    ldr s1, [x26, #8]
    fcmp s0, s1
    b.gt an_next
    bl vz
    RD 0
    RD 1
    RD 2
    ldr w0, [x26, #12]
    bl em0
an_next:
    ldr w9, [x23, #AN_N]
    subs w9, w9, #1
    str w9, [x23, #AN_N]
    b.ne an_loop
    LEAVE

; fluid_animate_tick
fluidtick:
    str x30, [sp, #-16]!
    ldr w9, [x23, #AN_FLUID]
    lsr w10, w9, #8                 ; amount, 128 falling
    and w9, w9, #255
    cmp w9, #1
    b.ne 3f
    cmp w10, #8
    b.eq 1f
    tbnz w10, #7, 1f
    ONEIN 64, 9f
    VOLP 0.75, 0.25, 0.5, 1.0
    mov w0, #S_WATER_AMB
    bl sndm
    b 9f
1:  ONEIN 10, 9f
    RD 0
    RD 1
    RD 2
    EM UNDERWATER
    b 9f
3:  NEAR 0, 1, 0
    bl fl
    tbz w0, #11, 9f
    ONEIN 100, 4f
    RD 0
    AC 1, 1.0
    RD 2
    EM LAVA
    VOLP 0.2, 0.2, 0.9, 0.15
    mov w0, #S_LAVA_POP
    bl snda
4:  ONEIN 200, 9f
    VOLP 0.2, 0.2, 0.9, 0.15
    mov w0, #S_LAVA_AMB
    bl sndc
9:  ldr x30, [sp], #16
    ret

; try_spawn_drip under the block: w21 type, w28 bit 0 that block's lower face is full
drip:
    str x30, [sp, #-16]!
    NEAR 0, -1, 0
    mov w19, w0
    STATEREC 9, 0, 10
    ldrb w9, [x9, #ST_FLUID]
    cbnz w9, 9f
    bl bounds
    ldr d6, [x23, #E_C+8]
    fmov d7, #1.0
    KD d16, 0.05
    fsub d6, d6, d7                 ; the y of that block
    fcmp d1, d7
    b.pl 1f
    tbz w28, #0, 9f
    movi d2, #0
    movi d4, #0
    fmov d3, #1.0
    fmov d5, #1.0
    fadd d0, d6, d7
    b 3f
1:  stp d2, d3, [x23, #E_T]
    stp d4, d5, [x23, #E_T+16]
    stp d0, d6, [x23, #E_T+32]
    mov w0, w19
    bl bt
    tbnz w0, #BT_IMPERM, 9f
    ldp d0, d6, [x23, #E_T+32]
    fcmp d0, #0.0
    b.gt 2f
    NEAR 0, -2, 0
    STATEREC 9, 0, 10
    ldrb w9, [x9, #ST_FLUID]
    cbnz w9, 9f
    bl bounds
    fmov d7, #1.0
    fcmp d1, d7
    b.pl 9f
    movi d0, #0
    ldr d6, [x23, #E_T+40]
2:  ldp d2, d3, [x23, #E_T]
    ldp d4, d5, [x23, #E_T+16]
    KD d16, 0.05
    fadd d0, d6, d0
3:  fsub d0, d0, d16
    str d0, [x23, #E_AT+8]
    bl dripin
9:  ldr x30, [sp], #16
    ret
; a particle w21 somewhere over the rectangle d2-d5 of the column
dripin:
    str x30, [sp, #-16]!
    ldr d0, [x23, #E_C]
    ldr d1, [x23, #E_C+16]
    fadd d8, d0, d2
    fadd d9, d0, d3
    fadd d10, d1, d4
    fadd d11, d1, d5
    bl xd
    fsub d1, d9, d8
    fmul d0, d1, d0
    fadd d0, d8, d0
    str d0, [x23, #E_AT]
    bl xd
    fsub d1, d11, d10
    fmul d0, d1, d0
    fadd d0, d10, d0
    str d0, [x23, #E_AT+16]
    mov w0, w21
    bl em0
    ldr x30, [sp], #16
    ret

; The blocks. w19 state, w20 argument, E_V 0. Each ends at an_fluid.
.section __DATA,__const
.p2align 2
acts: .long an_fluid - acts
.irp n, TORCH, WTORCH, RTORCH, RWTORCH, FURN, BLAST, SMOKER, CAMP, LEAVES, PORTAL, ETABLE, ENDROD, SPORE, CRYING, MYC, CANDLE, CAKE, BREW, ECHEST, FALL, HIVE, RORE, WIRE, ANCHOR, BUBBLE, FIRE, SCULK, POTENT, GHAST, ENDPORTAL, LEVER, REPEATER, DRIP, ICICLE, ICE, ICECR, WROSE, GATEWAY, ROD, SPONGE, FFLY, EYEB, PMOSS, DBUSH, DGRASS, CHEART
    .long a_\n - acts
.endr
flames: .byte T_FLAME, T_SOUL_FIRE_FLAME, T_COPPER_FIRE_FLAME, 0
.text
.p2align 2
a_TORCH:
    ATMID
    AC 1, 0.7
    mov w0, w20
    b torch
a_WTORCH:
    bl wallat
    KD d0, 0.7
    ldr d1, [x23, #E_C+8]
    fadd d0, d1, d0
    KD d1, 0.22
    fadd d0, d0, d1
    str d0, [x23, #E_AT+8]
    lsr w0, w20, #3
torch:
    ADR x9, flames
    ldrb w21, [x9, w0, uxtw]
    EM SMOKE
    mov w0, w21
    bl em0
    b an_fluid
; E_AT x, z = the middle less 0.27 of the way the block w20 & 7 faces; d11-d13 that way
wallat:
    str x30, [sp, #-16]!
    ATMID
    and w0, w20, #7
    bl dv
    KD d3, 0.27
    ldr d0, [x23, #E_AT]
    ldr d2, [x23, #E_AT+16]
    fmul d4, d3, d11
    fsub d0, d0, d4
    fmul d4, d3, d13
    fsub d2, d2, d4
    str d0, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
    ldr x30, [sp], #16
    ret
; E_AT = corner + (0.5, \y, 0.5) + (nextDouble - 0.5) * 0.2 each
.macro NUDGE y
    KD d10, 0.2
.irp k, 0, 1, 2
    bl xd
    fmov d1, #0.5
    fsub d0, d0, d1
    fmul d0, d0, d10
    .if \k == 1
    KD d1, \y
    .endif
    ldr d2, [x23, #E_C+8*\k]
    fadd d1, d2, d1
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
.endm
reddust1:
    str x30, [sp, #-16]!
    fmov s0, #1.0
    bl reddust
    EMO DUST
    ldr x30, [sp], #16
    ret
a_RTORCH:
    NUDGE 0.7
    bl reddust1
    b an_fluid
a_RWTORCH:
    NUDGE 0.7
    mov w0, w20
    bl dv
    KD d3, 0.27
    ldp d0, d1, [x23, #E_AT]
    ldr d2, [x23, #E_AT+16]
    fmul d4, d3, d11
    fsub d0, d0, d4
    KD d4, 0.22
    fadd d1, d1, d4
    fmul d4, d3, d13
    fsub d2, d2, d4
    stp d0, d1, [x23, #E_AT]
    str d2, [x23, #E_AT+16]
    bl reddust1
    b an_fluid

a_FURN:
    mov w28, #0
    b 1f
a_BLAST:
    mov w28, #1
1:  bl bottom
    bl xd
    KD d1, 0.1
    fcmp d0, d1
    b.pl 2f
    ONES
    add w0, w28, #S_FURNACE
    bl snda
2:  bl xd
    KD d1, 0.6
    fmul d0, d0, d1
    KD d1, 0.3
    fsub d8, d0, d1
    mov w0, w20
    bl dv
    KD d9, 0.52
.macro FRONT k, n
    fmul d0, d\n, d9
    fcmp d\n, #0.0
    fcsel d0, d8, d0, eq
    ldr d1, [x23, #E_AT+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
    FRONT 0, 11
    FRONT 2, 13
    bl xd
    fmov d1, #6.0
    fmov d2, #9.0
    cmp w28, #0
    fcsel d1, d1, d2, eq
    fmul d0, d0, d1
    fmov d1, #16.0
    fdiv d0, d0, d1
    ldr d1, [x23, #E_AT+8]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8]
    EM SMOKE
    cbnz w28, an_fluid
    EM FLAME
    b an_fluid
a_SMOKER:
    bl bottom
    bl xd
    KD d1, 0.1
    fcmp d0, d1
    b.pl 1f
    ONES
    mov w0, #S_SMOKER
    bl snda
1:  AC 1, 1.1
    EM SMOKE
    b an_fluid
a_CAMP:
    ONEIN 10, 1f
    VOLP 0.5, 1.0, 0.6, 0.7
    mov w0, #S_CAMPFIRE
    bl sndm
1:  tbz w20, #0, an_fluid
    ONEIN 5, an_fluid
    ATMID
    mov w26, #0
2:  mov w0, #1
    bl xi
    add w0, w0, #1
    cmp w26, w0
    b.ge an_fluid
    bl xf
    fmov s1, #0.5
    fmul s0, s0, s1
    fcvt d0, s0
    str d0, [x23, #E_V]
    KD d0, 5.0e-5
    str d0, [x23, #E_V+8]
    bl xf
    fmov s1, #0.5
    fmul s0, s0, s1
    fcvt d0, s0
    str d0, [x23, #E_V+16]
    EM LAVA
    add w26, w26, #1
    b 2b

; E_AT = under the block: corner x + nextDouble, y - 0.05, z + nextDouble
under:
    str x30, [sp, #-16]!
    RD 0
    ldr d0, [x23, #E_C+8]
    KD d1, 0.05
    fsub d0, d0, d1
    str d0, [x23, #E_AT+8]
    RD 2
    ldr x30, [sp], #16
    ret
.section __DATA,__const
.p2align 2
lchance: .single 0.0, 0.01, 0.01, 0.1, 0.02, 0.01, 0.01, 0.01
ltype: .byte 0, T_TINTED_LEAVES, T_TINTED_LEAVES, T_CHERRY_LEAVES, T_PALE_OAK_LEAVES, T_RED_POPLAR_LEAVES, T_ORANGE_POPLAR_LEAVES, T_YELLOW_POPLAR_LEAVES
.text
.p2align 2
a_LEAVES:
    NEAR 0, -1, 0
    bl fl
    mov w28, w0                     ; what is below
    ldr x9, [x23, #AN_PA]
    ldr x9, [x9]
    cbz x9, 2f
    ldp w0, w1, [x23, #E_I]
    ldr w2, [x23, #E_I+8]
    add w1, w1, #1
    blr x9
    cbz w0, 2f
    mov w0, #15
    bl xi
    cmp w0, #1
    b.ne 2f
    mov w9, #SF_OCCLUDES + SF_FULLCOLL
    bics wzr, w9, w28
    b.eq 2f
    bl under
    EM DRIPPING_WATER
2:  cmp w20, #5
    b.lo 5f
    ONEIN 300, 5f                   ; poplars rustle
    mov w0, w19
    STATEREC 9, 0, 10
    ldrh w21, [x9, #ST_BLOCK]
    mov w26, #0                     ; logs
    mov w27, #0                     ; leaves
.irp d, 2, 5, 3, 4
    mov w0, #\d
    bl st_dir
    bl bt
    ubfx w10, w0, #BT_PLOG, #1
    add w26, w26, w10
    ldrh w9, [x9, #ST_BLOCK]
    cmp w9, w21
    cinc w27, w27, eq
    cmp w26, #1
    ccmp w27, #3, #0, eq
    b.eq 4f
.endr
    b 5f
4:  ONES
    mov w0, #S_POPLAR
    bl sndc
5:  cbz w20, an_fluid
    bl xf
    ADR x9, lchance
    ldr s1, [x9, w20, uxtw #2]
    fcmp s0, s1
    b.pl an_fluid
    tst w28, #SF_FULLCOLL
    b.ne an_fluid
    bl under
    bl po0
    cmp w20, #2
    b.hi 7f
    MOV32 w1, 0x70922D
    b.eq 6f
    ldp w0, w1, [x23, #E_I]
    ldr w2, [x23, #E_I+8]
    mov w3, #TINT_FOLIAGE
    bl _bc_tint
    mov w1, w0
6:  add x0, x23, #E_PO
    bl rgb
7:  ADR x9, ltype
    ldrb w0, [x9, w20, uxtw]
    add x1, x23, #E_PO
    bl em
    b an_fluid

; E_V[k] = f64(float - 0.5) * 0.5
.macro HV k
    bl xf
    fmov s1, #0.5
    fsub s0, s0, s1
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    str d0, [x23, #E_V+8*\k]
.endm
a_PORTAL:
    ONEIN 100, 1f
    bl xf
    KS s1, 0.4
    fmul s0, s0, s1
    KS s1, 0.8
    fadd s4, s0, s1
    fmov s3, #0.5
    mov w0, #S_PORTAL
    bl sndm
1:  mov w0, w19
    STATEREC 9, 0, 10
    ldrh w21, [x9, #ST_BLOCK]
    mov w27, #0
.irp d, 4, 5
    mov w0, #\d
    bl st_dir
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    cmp w9, w21
    csinc w27, w27, wzr, ne
.endr
    lsl w27, w27, #1                ; the axis it moves along: 0 x, 2 z
    mov w26, #4
2:  RD 0
    RD 1
    RD 2
    HV 0
    HV 1
    HV 2
    bl flip
    bl xf
    fadd s0, s0, s0
    fcvt d0, s0
    fmul d0, d0, d8
    bl aside
    EM PORTAL
    subs w26, w26, #1
    b.ne 2b
    b an_fluid
flip:                               ; d8 = -1 or 1
    str x30, [sp, #-16]!
    mov w0, #2
    bl xi
    lsl w0, w0, #1
    sub w0, w0, #1
    scvtf d8, w0
    ldr x30, [sp], #16
    ret
aside:                              ; on axis w27: velocity d0, a quarter from the middle on side d8
    add x9, x23, #E_V
    str d0, [x9, w27, uxtw #3]
    add x9, x23, #E_C
    ldr d1, [x9, w27, uxtw #3]
    fmov d2, #0.5
    fadd d1, d1, d2
    fmov d2, #0.25
    fmul d2, d2, d8
    fadd d1, d1, d2
    add x9, x23, #E_AT
    str d1, [x9, w27, uxtw #3]
    ret

a_ETABLE:
    ATMID
    AC 1, 2.0
    mov w26, #-2                    ; z
1:  mov w27, #0                     ; y
2:  mov w28, #-2                    ; x
3:  cmp w28, #2
    ccmn w28, #2, #4, ne
    b.eq 4f
    cmp w26, #2
    ccmn w26, #2, #4, ne
    b.ne 6f
4:  ONEIN 16, 6f
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    add w1, w1, w28
    add w2, w2, w27
    add w3, w3, w26
    bl st_at
    bl bt
    tbz w0, #BT_POWER, 6f
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    add w9, w28, w28, lsr #31       ; halves towards 0
    add w1, w1, w9, asr #1
    add w2, w2, w27
    add w9, w26, w26, lsr #31
    add w3, w3, w9, asr #1
    bl st_at
    bl bt
    tbz w0, #BT_TRANSMIT, 6f
    fmov s8, #0.5
    fmov s9, #1.0
    bl xf
    scvtf s1, w28
    fadd s0, s1, s0
    fsub s0, s0, s8
    fcvt d0, s0
    str d0, [x23, #E_V]
    bl xf
    scvtf s1, w27
    fsub s0, s1, s0
    fsub s0, s0, s9
    fcvt d0, s0
    str d0, [x23, #E_V+8]
    bl xf
    scvtf s1, w26
    fadd s0, s1, s0
    fsub s0, s0, s8
    fcvt d0, s0
    str d0, [x23, #E_V+16]
    EM ENCHANT
6:  add w28, w28, #1
    cmp w28, #3
    b.ne 3b
    add w27, w27, #1
    cmp w27, #2
    b.ne 2b
    add w26, w26, #1
    cmp w26, #3
    b.ne 1b
    b an_fluid

a_ENDROD:
    KD d8, 0.55
.irp k, 0, 1, 2
    bl xf
    KS s1, 0.1
    fmul s0, s0, s1
    fcvt d0, s0
    ldr d1, [x23, #E_C+8*\k]
    fadd d1, d1, d8
    fsub d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    bl xf
    fmov s9, s0
    bl xf
    fadd s0, s9, s0
    KS s1, 0.4
    fmul s0, s0, s1
    fsub s0, s1, s0
    fcvt d9, s0
    ONEIN 5, an_fluid
    KD d8, 0.005
    bl xg3
    mov w0, w20
    bl dv
.irp k, 0, 1, 2
    .if \k == 0
    fmul d0, d11, d9
    .elseif \k == 1
    fmul d0, d12, d9
    .else
    fmul d0, d13, d9
    .endif
    ldr d1, [x23, #E_AT+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    EM END_ROD
    b an_fluid

a_SPORE:
    RD 0
    AC 1, 0.7
    RD 2
    EM FALLING_SPORE_BLOSSOM
    mov w26, #14
1:  mov w0, #21
    bl xi
    sub w0, w0, #10
    ldr w9, [x23, #E_I]
    add w21, w9, w0
    mov w0, #10
    bl xi
    ldr w9, [x23, #E_I+4]
    sub w27, w9, w0
    mov w0, #21
    bl xi
    sub w0, w0, #10
    ldr w9, [x23, #E_I+8]
    add w28, w9, w0
    mov w1, w21
    mov w2, w27
    mov w3, w28
    bl st_at
    bl fl
    tst w0, #SF_FULLCOLL
    b.ne 2f
    bl xd
    scvtf d1, w21
    fadd d0, d1, d0
    str d0, [x23, #E_AT]
    bl xd
    scvtf d1, w27
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8]
    bl xd
    scvtf d1, w28
    fadd d0, d1, d0
    str d0, [x23, #E_AT+16]
    EM SPORE_BLOSSOM_AIR
2:  subs w26, w26, #1
    b.ne 1b
    b an_fluid

a_CRYING:
    ONEIN 5, an_fluid
    mov w0, #6
    bl xi
    cmp w0, #1
    b.eq an_fluid
    mov w21, w0
    bl st_dir
    bl fl
    tst w0, #SF_FULLCOLL
    b.ne an_fluid
    mov w0, w21
    bl dv
.macro TEARAX k, n
    KD d0, 0.6
    fmul d0, d\n, d0
    fmov d1, #0.5
    fadd d0, d1, d0
    fcmp d\n, #0.0
    b.ne 3f
    bl xd
3:  ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
    TEARAX 0, 11
    TEARAX 1, 12
    TEARAX 2, 13
    EM DRIPPING_OBSIDIAN_TEAR
    b an_fluid

a_POTENT:
    NEAR 0, 1, 0
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_FLUID]
    MOV32 w10, 0x0801               ; water, a source
    cmp w9, w10
    b.ne an_fluid
    mov w26, #2
1:  RF 0
    bl xf
    fcvt d0, s0
    ldr d1, [x23, #E_C+8]
    fmov d2, #1.0
    fadd d1, d1, d2
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8]
    RF 2
    mov w0, #T_SULFUR_BUBBLES
    mov x1, #0
    mov w2, #2
    bl em2
    subs w26, w26, #1
    b.ne 1b
    ONEIN 10, an_fluid
    ONES
    mov w0, #S_GAS
    bl sndc
    b an_fluid

a_SPONGE:
    mov w0, #6
    bl xi
    cmp w0, #1
    b.eq an_fluid
    mov w21, w0
    bl st_dir
    bl fl
    tst w0, #SF_FULLCOLL
    b.ne an_fluid
    cbnz w21, 1f
    bl under
    b 3f
1:  bl xd
    KD d1, 0.8
    fmul d0, d0, d1
    ldr d1, [x23, #E_C+8]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8]
    KD d8, 0.05
    KD d9, 1.1
    tst w21, #1
    fcsel d8, d8, d9, eq            ; north and west 0.05, south and east 1.1
    cmp w21, #4
    b.hs 2f
    RD 0
    ldr d1, [x23, #E_C+16]
    fadd d0, d1, d8
    str d0, [x23, #E_AT+16]
    b 3f
2:  RD 2
    ldr d1, [x23, #E_C]
    fadd d0, d1, d8
    str d0, [x23, #E_AT]
3:  EM DRIPPING_WATER
    b an_fluid

a_MYC:
    ONEIN 10, an_fluid
    RD 0
    AC 1, 1.1
    RD 2
    EM MYCELIUM
    b an_fluid
a_ENDPORTAL:
    RD 0
    AC 1, 0.8
    RD 2
    EM SMOKE
    b an_fluid
a_BREW:
    KD d8, 0.4
    KD d9, 0.7
    KD d10, 0.2
    KD d11, 0.3
.irp k, 0, 1, 2
    bl xf
    fcvt d0, s0
    ldr d1, [x23, #E_C+8*\k]
    .if \k == 1
    fmul d0, d0, d11
    fadd d1, d1, d9
    .else
    fmul d0, d0, d10
    fadd d1, d1, d8
    .endif
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    EM SMOKE
    b an_fluid

.section __DATA,__const
wicks:                              ; sixteenths, from the row of the number of candles
    .byte 8,8,8, 6,7,8, 10,8,7, 8,5,10, 6,7,8, 9,8,7, 7,5,9, 10,7,9, 6,7,6, 9,8,6
.text
.p2align 2
a_CAKE:
    ATMID
    AC 1, 1.0
    bl candle
    b an_fluid
a_CANDLE:
    cmp w20, #4                     ; rows start at 0, 1, 3, 6
    mov w9, #4
    csel w26, w20, w9, lo
    sub w9, w26, #1
    mul w9, w9, w26
    lsr w9, w9, #1
    add w9, w9, w9, lsl #1
    adrp x28, wicks@PAGE
    add x28, x28, wicks@PAGEOFF
    add x28, x28, w9, uxtw
1:
.irp k, 0, 1, 2
    ldrb w9, [x28], #1
    scvtf d0, w9
    fmov d1, #16.0
    fdiv d0, d0, d1
    ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    bl candle
    subs w26, w26, #1
    b.ne 1b
    b an_fluid
candle:                             ; a flame at E_AT, sometimes smoke and a sound
    str x30, [sp, #-16]!
    bl xf
    fmov s9, s0
    KS s1, 0.3
    fcmp s0, s1
    b.pl 1f
    EM SMOKE
    KS s1, 0.17
    fcmp s9, s1
    b.pl 1f
    VOLP 1.0, 1.0, 0.3, 0.7
    ldp d0, d1, [x23, #E_AT]
    ldr d2, [x23, #E_AT+16]
    fmov d5, #0.5
    fadd d0, d0, d5
    fadd d1, d1, d5
    fadd d2, d2, d5
    mov w0, #S_CANDLE
    bl sndx
1:  EM SMALL_FLAME
    ldr x30, [sp], #16
    ret

a_GHAST:
    ATMID
    cbz w20, 2f
    ONEIN 40, 1f
    ONES
    mov w0, #S_GHAST_WET
    bl snda
1:  ONEIN 6, an_fluid
.irp k, 0, 2
    bl xf
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    fmov s1, #3.0
    fdiv s0, s0, s1
    fcvt d0, s0
    ldr d1, [x23, #E_AT+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    ldr d0, [x23, #E_AT+8]
    KD d1, 0.4
    fadd d0, d0, d1
    str d0, [x23, #E_AT+8]
    bl xf
    fcvt d0, s0
    str d0, [x23, #E_V+8]
    EM HAPPY_VILLAGER
    b an_fluid
2:  ONEIN 40, 3f
    NEAR 0, -1, 0
    bl bt
    tbz w0, #BT_GHAST, 3f
    ONES
    mov w0, #S_GHAST_DRY
    bl snda
3:  ONEIN 6, an_fluid
    KD d0, 0.02
    str d0, [x23, #E_V+8]
    EM WHITE_SMOKE
    b an_fluid

a_FFLY:
    ONEIN 30, 4f
    ldr x9, [x23, #AN_PA]
    ldr w9, [x9, #PA_FLAGS]
    tbz w9, #2, 4f
    mov x0, x24                     ; nothing over it but leaves
    ldr w1, [x23, #E_I]
    ldr w2, [x23, #E_I+8]
    bl _lvl_height
    mov w21, w0
1:  ldr w9, [x23, #E_I+4]
    sub w21, w21, #1
    cmp w21, w9
    b.lt 2f
    ldr w1, [x23, #E_I]
    mov w2, w21
    ldr w3, [x23, #E_I+8]
    bl st_at
    bl bt
    tbnz w0, #BT_LEAVES, 1b
    tbnz w0, #BT_MOTION, 4f
    ldrb w9, [x9, #ST_FLUID]
    cbz w9, 1b
    b 4f
2:  ONES
    mov w0, #S_FIREFLY
    bl sndc
4:  mov x0, x24
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    bl _lvl_light
    ldr x9, [x23, #AN_PA]
    ldr w9, [x9, #PA_DARKEN]
    ubfx w10, w0, #4, #4
    and w11, w0, #15
    sub w10, w10, w9
    cmp w10, w11
    csel w10, w10, w11, gt
    cmp w10, #13
    b.gt an_fluid
    bl xd
    KD d1, 0.7
    fcmp d0, d1
    b.gt an_fluid
    fmov d8, #10.0
    fmov d9, #5.0
.irp k, 0, 1, 2
    bl xd
    ldr d1, [x23, #E_C+8*\k]
    .if \k == 1
    fmul d0, d0, d9
    fadd d0, d1, d0
    .else
    fmul d0, d0, d8
    fadd d0, d1, d0
    fsub d0, d0, d9
    .endif
    str d0, [x23, #E_AT+8*\k]
.endr
    EM FIREFLY
    b an_fluid

; sound w0 at the corner, then on
idle:
    ONES
    bl sndc
    b an_fluid
a_EYEB:
    ONEIN 700, an_fluid
    NEAR 0, -1, 0
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    LID w10, PALEMOSS
    cmp w9, w10
    b.ne an_fluid
    mov w0, #S_EYEB
    b idle
a_PMOSS:
    ONEIN 500, an_fluid
    NEAR 0, 1, 0
    bl bt
    ldrh w9, [x9, #ST_BLOCK]
    LID w10, PALELEAF
    cmp w9, w10
    b.eq 1f
    tbz w0, #BT_PALOG, an_fluid
1:  mov w0, #S_PMOSS
    b idle
a_CHEART:
    ldr x9, [x23, #AN_PA]
    ldr w9, [x9, #PA_FLAGS]
    tbz w9, #3, an_fluid
    ONEIN 16, an_fluid
    mov w21, #0
1:  mov w0, w21
    bl st_dir
    bl bt
    tbz w0, #BT_PALOG, an_fluid
    add w21, w21, #1
    cmp w21, #6
    b.ne 1b
    mov w0, #S_CHEART
    b idle
; two blocks deep of what the desert's plants stand on? w0
dry2:
    str x30, [sp, #-16]!
    NEAR 0, -1, 0
    bl bt
    mov w21, w0
    NEAR 0, -2, 0
    bl bt
    and w0, w0, w21
    ubfx w0, w0, #BT_DRY, #1
    ldr x30, [sp], #16
    ret
a_DBUSH:
    ONEIN 130, an_fluid
    NEAR 0, -1, 0
    bl bt
    ldrh w9, [x9, #ST_BLOCK]
    LID w10, REDSAND
    cmp w9, w10
    b.eq 1f
    tbz w0, #BT_TERRA, 2f
1:  ONEIN 3, an_fluid
2:  bl dry2
    cbz w0, an_fluid
    mov w0, #S_DEADBUSH
    b idle
a_DGRASS:
    ONEIN 200, an_fluid
    bl dry2
    cbz w0, an_fluid
    ldp w9, w10, [x23, #E_PL]
    ldr w11, [x23, #E_PL+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d5, #0.5
    fadd d0, d0, d5
    fadd d2, d2, d5
    ONES
    mov w0, #S_DRYGRASS
    bl sndx
    b an_fluid

a_LEVER:
    bl xf
    fmov s1, #0.25
    fcmp s0, s1
    b.pl an_fluid
    and w0, w20, #7
    bl dv
    fmov d8, d11
    fmov d9, d12
    fmov d10, d13
    lsr w0, w20, #3
    bl dv
    KD d14, 0.1
    KD d15, 0.2
.macro LEVAX k, a, b
    ldr d0, [x23, #E_C+8*\k]
    fmov d1, #0.5
    fadd d0, d0, d1
    fneg d1, d\a
    fmul d1, d14, d1
    fadd d0, d0, d1
    fneg d1, d\b
    fmul d1, d15, d1
    fadd d0, d0, d1
    str d0, [x23, #E_AT+8*\k]
.endm
    LEVAX 0, 8, 11
    LEVAX 1, 9, 12
    LEVAX 2, 10, 13
    fmov s0, #0.5
    bl reddust
    EMO DUST
    b an_fluid
a_REPEATER:
    NUDGE 0.4
    bl xb
    fmov s8, #-5.0
    lsr w9, w20, #3
    lsl w9, w9, #1
    sub w9, w9, #1
    scvtf s1, w9
    cmp w0, #0
    fcsel s8, s1, s8, ne
    fmov s1, #16.0
    fdiv s8, s8, s1
    and w0, w20, #7
    bl dv
    fcvt s0, d11
    fmul s0, s8, s0
    fcvt d0, s0
    ldr d1, [x23, #E_AT]
    fadd d0, d1, d0
    str d0, [x23, #E_AT]
    fcvt s0, d13
    fmul s0, s8, s0
    fcvt d0, s0
    ldr d1, [x23, #E_AT+16]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+16]
    bl reddust1
    b an_fluid
xb: mov x12, x25                    ; nextBoolean
    b gz

a_DRIP:
    bl xf
    fmov s8, s0
    KS s1, 0.12
    fcmp s0, s1
    b.gt an_fluid
    mov w28, #1
    bl droot
    tbnz w0, #31, an_fluid
    KS s1, 0.02
    fcmp s8, s1
    b.mi 1f
    cbz w1, an_fluid
1:  bl dlava
    cmp w0, #0
    mov w9, #T_DRIPPING_DRIPSTONE_WATER
    mov w10, #T_DRIPPING_DRIPSTONE_LAVA
    csel w21, w9, w10, eq
    bl dplace
    mov w0, w21
    bl em0
    b an_fluid
a_ICICLE:
    bl xf
    KS s1, 0.02
    fcmp s0, s1
    b.gt an_fluid
    bl dplace
    MOV32 w0, 0xFFFFFF
    bl dusty
    b an_fluid
dusty:                              ; falling dust of the colour w0
    str x30, [sp, #-16]!
    str w0, [sp, #8]
    bl po0
    ldr w0, [sp, #8]
    mov w9, #POF_BLOCK
    stp w9, wzr, [x23, #E_PO+PO_FLAGS]
    str w0, [x23, #E_PO+PO_TINT]
    EMO FALLING_DUST
    ldr x30, [sp], #16
    ret

a_ICE:
    MOV32 w0, 10000
    bl xi
    cbnz w0, an_fluid
    NEAR 0, -1, 0
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    LID w10, WATER
    cmp w9, w10
    b.ne an_fluid
    NEAR 0, 1, 0
    bl fl
    tbz w0, #11, an_fluid
    mov w21, #2
1:  mov w26, #1
2:  ADR x9, dirs6
    add x9, x9, w21, uxtw #2
    ldrsb w10, [x9]
    ldrsb w11, [x9, #2]
    ldp w1, w2, [x23, #E_I]
    ldr w3, [x23, #E_I+8]
    madd w1, w10, w26, w1
    madd w3, w11, w26, w3
    bl st_at
    bl bt
    tbz w0, #BT_ICE, an_fluid
    add w26, w26, #1
    cmp w26, #9
    b.ne 2b
    add w21, w21, #1
    cmp w21, #6
    b.ne 1b
    mov w0, #S_ICE
    b idle
a_ICECR:
    ONEIN 250, an_fluid
    NEAR 0, -1, 0
    bl bt
    tbz w0, #BT_ICEC, an_fluid
    mov w0, #S_ICECR
    b idle

a_WROSE:
    ADR x0, outbuf
    mov w1, w19
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl _block_outline
    fmov d8, #0.5
    fmov d9, #0.5
    cbz w0, 2f
    ADR x9, outbuf
    ldr d16, [x9]
    ldp d17, d18, [x9, #16]
    ldr d19, [x9, #40]
1:  subs w0, w0, #1
    b.eq 11f
    add x9, x9, #48
    ldr d20, [x9]
    ldp d21, d22, [x9, #16]
    ldr d23, [x9, #40]
    fmin d16, d16, d20
    fmin d17, d17, d21
    fmax d18, d18, d22
    fmax d19, d19, d23
    b 1b
11: fadd d0, d16, d18
    fmul d8, d0, d8
    fadd d0, d17, d19
    fmul d9, d0, d9
2:  mov w0, w19
    bl coloff
    ldr d2, [x23, #E_C]
    fadd d8, d2, d8
    fadd d8, d8, d0
    ldr d2, [x23, #E_C+16]
    fadd d9, d2, d9
    fadd d9, d9, d1
    fmov d10, #5.0
    mov w26, #3
3:  bl xb
    cbz w0, 4f
    bl xd
    fdiv d0, d0, d10
    fadd d0, d8, d0
    str d0, [x23, #E_AT]
    bl xd
    fmov d1, #0.5
    fsub d0, d1, d0
    ldr d1, [x23, #E_C+8]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8]
    bl xd
    fdiv d0, d0, d10
    fadd d0, d9, d0
    str d0, [x23, #E_AT+16]
    EM SMOKE
4:  subs w26, w26, #1
    b.ne 3b
    b an_fluid

a_GATEWAY:
    ldr x9, [x23, #AN_PA]
    ldr x9, [x9, #PA_GATEWAY]
    cbz x9, an_fluid
    ldp w0, w1, [x23, #E_I]
    ldr w2, [x23, #E_I+8]
    blr x9
    mov w26, w0
1:  cbz w26, an_fluid
    RD 0
    RD 1
    RD 2
    fmov d9, #0.5
.irp k, 0, 1, 2
    bl xd
    fsub d0, d0, d9
    fmul d0, d0, d9
    str d0, [x23, #E_V+8*\k]
.endr
    bl flip
    bl xb
    lsl w27, w0, #1
    bl xf
    fadd s0, s0, s0
    fcvt s1, d8
    fmul s0, s0, s1
    fcvt d0, s0
    bl aside
    EM PORTAL
    sub w26, w26, #1
    b 1b

a_ROD:
    ldr x9, [x23, #AN_PA]
    ldr w9, [x9, #PA_FLAGS]
    tbz w9, #0, an_fluid
    add x12, x22, #G_LRAND
    mov w0, #200
    bl gb
    ldr x9, [x24, #LVL_TIME]
    mov x10, #200
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cmp x9, w0, sxtw
    b.lt an_fluid
    ldr w1, [x23, #E_I]
    ldr w2, [x23, #E_I+8]
    bl surface
    ldr w9, [x23, #E_I+4]
    cmp w0, w9
    b.ne an_fluid
    add x25, x22, #G_LRAND
    mov w19, w20
    mov w26, #1
    mov w27, #2
    mov w21, #T_ELECTRIC_SPARK
    bl alongax
    add x25, x22, #G_RAND
    b an_fluid

a_ECHEST:
    mov w26, #3
1:  bl flip
    fmov d9, d8
    bl flip
    fmov d10, d8
    ATMID
    fmov d3, #0.25
    ldr d0, [x23, #E_AT]
    fmul d1, d3, d9
    fadd d0, d0, d1
    str d0, [x23, #E_AT]
    ldr d0, [x23, #E_AT+16]
    fmul d1, d3, d10
    fadd d0, d0, d1
    str d0, [x23, #E_AT+16]
    bl xf
    ldr w9, [x23, #E_I+4]
    scvtf s1, w9
    fadd s0, s1, s0
    fcvt d0, s0
    str d0, [x23, #E_AT+8]
    bl xf
    fcvt d0, s0
    fmul d0, d0, d9
    str d0, [x23, #E_V]
    bl xf
    fmov s1, #0.5
    fsub s0, s0, s1
    fcvt d0, s0
    fmov d1, #0.125
    fmul d0, d0, d1
    str d0, [x23, #E_V+8]
    bl xf
    fcvt d0, s0
    fmul d0, d0, d10
    str d0, [x23, #E_V+16]
    EM PORTAL
    subs w26, w26, #1
    b.ne 1b
    b an_fluid

a_FALL:
    ONEIN 16, 1f
    NEAR 0, -1, 0
    bl fl
    ldrb w10, [x9, #ST_FLUID]
    cbnz w10, 11f
    mov w9, #SF_REPLACEABLE + SF_AIR
    tst w0, w9
    b.eq 1f
11: bl under
    ADR x9, fcol
    ldr w0, [x9, w20, uxtw #2]
    bl dusty
1:  cmp w20, #1                     ; only sand is heard
    b.hi an_fluid
    NEAR 0, 1, 0
    cbnz w0, an_fluid
    ONEIN 2100, an_fluid
    bl sandy
    cbz w0, an_fluid
    mov w0, #S_SAND
    b idle
; sand_sound_nearby -> w0
.macro SANDAT                       ; w0 = 1 for sand of the desert at w26 w28 w27
    mov w1, w26
    mov w2, w28
    mov w3, w27
    bl st_at
    bl bt
    ubfx w0, w0, #BT_SAND, #1
.endm
.macro AIRAT
    mov w1, w26
    mov w2, w28
    mov w3, w27
    bl st_at
    bl fl
    ubfx w0, w0, #11, #1
.endm
sandy:
    str x30, [sp, #-16]!
    mov w20, #0                     ; found
    mov w21, #0                     ; looked at
1:  ADR x9, sands
    add x9, x9, w21, uxtw #1
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    ldr w26, [x23, #E_I]
    ldr w27, [x23, #E_I+8]
    add w26, w26, w10
    add w27, w27, w11
    mov w1, w26
    mov w2, w27
    bl surface
    mov w28, w0
    ldr w9, [x23, #E_I+4]
    subs w10, w28, w9
    cneg w10, w10, mi
    cmp w10, #5
    b.gt 2f
    add w28, w28, #1
    AIRAT
    cbz w0, 5f
    sub w28, w28, #1
    SANDAT
    cbnz w0, 4f
    b 5f
2:  add w28, w9, #6                 ; the surface is elsewhere: ten blocks down from here
    AIRAT
    mov w19, w0
    sub w28, w28, #1
    str wzr, [x23, #E_W]
3:  cbz w19, 31f
    SANDAT
    cbnz w0, 4f
31: AIRAT
    mov w19, w0
    sub w28, w28, #1
    ldr w9, [x23, #E_W]
    add w9, w9, #1
    str w9, [x23, #E_W]
    cmp w9, #10
    b.ne 3b
    b 5f
4:  add w20, w20, #1
    cmp w20, #3
    mov w0, #1
    b.gt 9f
5:  add w21, w21, #1
    mov w9, #4
    sub w9, w9, w21
    add w9, w9, w20
    cmp w9, #3
    mov w0, #0
    b.lt 9f
    cmp w21, #4
    b.ne 1b
9:  ldr x30, [sp], #16
    ret
.section __DATA,__const
sands: .byte 0,-8, 8,0, 0,8, -8,0
.text
.p2align 2

a_HIVE:
    mov w26, #0
1:  mov w0, #1
    bl xi
    cmp w26, w0
    b.gt an_fluid
    add w26, w26, #1
    bl xf
    KS s1, 0.3
    fcmp s0, s1
    b.mi 1b
    mov w0, w19
    bl bounds
    stp d2, d3, [x23, #E_T]
    stp d4, d5, [x23, #E_T+16]
    str d0, [x23, #E_T+32]
    fmov d7, #1.0
    fcmp d1, d7
    b.mi 1b
    mov w0, w19
    bl bt
    tbnz w0, #BT_IMPERM, 1b
    ldr d0, [x23, #E_T+32]
    fcmp d0, #0.0
    b.gt 2f
    NEAR 0, -1, 0
    mov w21, w0
    bl fl
    ldrb w9, [x9, #ST_FLUID]
    cbnz w9, 1b
    tst w0, #SF_FULLCOLL
    b.eq 11f
    mov w0, w21
    bl bounds
    fmov d7, #1.0
    fcmp d1, d7
    b.pl 1b
11: movi d0, #0
2:  ldr d1, [x23, #E_C+8]
    fadd d0, d1, d0
    KD d1, 0.05
    fsub d0, d0, d1
    str d0, [x23, #E_AT+8]
    bl xd
    fmov d8, d0
    bl xd
    ldp d2, d3, [x23, #E_T]         ; summed in another order than under a fluid
    fsub d3, d3, d2
    fmul d3, d3, d8
    ldr d1, [x23, #E_C]
    fadd d1, d1, d2
    fadd d1, d1, d3
    str d1, [x23, #E_AT]
    ldp d2, d3, [x23, #E_T+16]
    fsub d3, d3, d2
    fmul d3, d3, d0
    ldr d1, [x23, #E_C+16]
    fadd d1, d1, d2
    fadd d1, d1, d3
    str d1, [x23, #E_AT+16]
    EM DRIPPING_HONEY
    b 1b

a_RORE:
    bl ore
    b an_fluid

; redstone_wire: w0 the side it hangs on, w1 the way it runs, s0 from, s1 to
wline:
    str x30, [sp, #-16]!
    mov w26, w0
    mov w27, w1
    fmov s14, s0
    fsub s15, s1, s0
    bl xf
    KS s1, 0.2
    fmul s1, s1, s15
    fcmp s0, s1
    b.pl 9f
    bl xf
    fmul s0, s15, s0
    fadd s0, s14, s0
    fcvt d14, s0
    mov w0, w26
    bl dv
    fmov d8, d11
    fmov d9, d12
    fmov d10, d13
    mov w0, w27
    bl dv
.macro WAX k, a, b
    fmov d0, #0.4375
    fmul d0, d0, d\a
    fmov d1, #0.5
    fadd d0, d1, d0
    fmul d1, d14, d\b
    fadd d0, d0, d1
    ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
    WAX 0, 8, 11
    WAX 1, 9, 12
    WAX 2, 10, 13
    EMO DUST
9:  ldr x30, [sp], #16
    ret
a_WIRE:
    bl po0
    ADR x9, rwire
    and w10, w20, #15
    ldr q0, [x9, w10, uxtw #4]
    str q0, [x23, #E_PO+PO_COLOR]
    fmov s0, #1.0
    str s0, [x23, #E_PO+PO_SCALE]
    lsr w20, w20, #4
    mov w21, #0
1:  ADR x9, wdirs
    ldrb w28, [x9, w21, uxtw]
    and w9, w20, #3
    cmp w9, #2
    b.lo 2f
    mov w0, w28
    mov w1, #1
    fmov s0, #-0.5
    fmov s1, #0.5
    bl wline
2:  tst w20, #3
    KS s1, 0.3
    fmov s2, #0.5
    fcsel s1, s1, s2, eq
    movi d0, #0
    mov w0, #0
    mov w1, w28
    bl wline
    lsr w20, w20, #2
    add w21, w21, #1
    cmp w21, #4
    b.ne 1b
    b an_fluid
.section __DATA,__const
wdirs: .byte 2, 5, 3, 4
.text
.p2align 2

a_SCULK:
    mov w0, #6
    bl xi
    cmp w0, #2
    b.lo an_fluid
    bl dv
    KD d14, 0.6
.macro SENSAX k, n
    fmul d0, d\n, d14
    fcmp d\n, #0.0
    b.ne 3f
    bl xd
    fmov d1, #0.5
    fsub d0, d1, d0
3:  ldr d1, [x23, #E_C+8*\k]
    fmov d2, #0.5
    fadd d1, d1, d2
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endm
    SENSAX 0, 11
    SENSAX 2, 13
    AC 1, 0.25
    bl upfloat
    bl po0
    add x0, x23, #E_PO
    MOV32 w1, 3790560
    bl rgb
    add x0, x23, #E_PO+PO_TO
    KS s1, 255.0
    MOV32 w1, 16711680
    CHAN 16, 0
    CHAN 8, 4
    CHAN 0, 8
    EMO DUST_COLOR_TRANSITION
    b an_fluid
upfloat:                            ; upwards by f64(float) * 0.04
    str x30, [sp, #-16]!
    bl xf
    fcvt d0, s0
    KD d1, 0.04
    fmul d0, d0, d1
    str d0, [x23, #E_V+8]
    ldr x30, [sp], #16
    ret
a_ANCHOR:
    ONEIN 100, 1f
    ONES
    mov w0, #S_ANCHOR
    bl sndm
1:
.irp k, 0, 2
    bl xd
    fmov d2, #0.5
    fsub d0, d2, d0
    ldr d1, [x23, #E_C+8*\k]
    fadd d1, d1, d2
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    AC 1, 1.0
    bl upfloat
    EM REVERSE_PORTAL
    b an_fluid

a_BUBBLE:
    bl po0
    fmov s0, #0.5
    str s0, [x23, #E_PO+PO_SCALE]
    ATMID
    cbz w20, 1f
    AC 1, 0.8
    ldr d0, [x23, #E_C+16]
    str d0, [x23, #E_AT+16]
    mov w0, #T_CURRENT_DOWN
    add x1, x23, #E_PO
    mov w2, #2
    bl em2
    mov w21, #S_WHIRL
    b 2f
1:  ldr d0, [x23, #E_C+8]
    str d0, [x23, #E_AT+8]
    KD d0, 0.04
    str d0, [x23, #E_V+8]
    mov w0, #T_BUBBLE_COLUMN_UP
    add x1, x23, #E_PO
    mov w2, #2
    bl em2
    RF 0
    RF 1
    RF 2
    mov w0, #T_BUBBLE_COLUMN_UP
    add x1, x23, #E_PO
    mov w2, #2
    bl em2
    mov w21, #S_UPWARDS
2:  ONEIN 200, an_fluid
    VOLP 0.2, 0.2, 0.9, 0.15
    mov w0, w21
    bl sndc
    b an_fluid

; w0 = 1 if the state w0 burns, for soul fire (w20) always
burns:
    str x30, [sp, #-16]!
    bl bt
    ldr w9, [x9, #ST_FLAGS]
    ubfx w0, w0, #BT_BURN, #1
    tst w9, #SF_WATERLOGGED
    csel w0, w0, wzr, eq
    cmp w20, #0
    csinc w0, w0, wzr, eq
    ldr x30, [sp], #16
    ret
.section __DATA,__const
firedirs: .byte 4,0,0, 5,0,1, 2,2,0, 3,2,1, 1,1,1       ; direction, axis, far side
.text
.p2align 2
a_FIRE:
    ONEIN 24, 1f
    VOLP 1.0, 1.0, 0.3, 0.7
    mov w0, #S_FIRE
    bl sndm
1:  NEAR 0, -1, 0
    mov w21, w0
    bl burns
    cbnz w0, 5f
    mov w0, w21
    STATEREC 9, 0, 10
    ldrb w9, [x9, #ST_STURDY]
    tbnz w9, #1, 5f
    adrp x28, firedirs@PAGE
    add x28, x28, firedirs@PAGEOFF
    mov w26, #5
2:  ldrb w0, [x28]
    bl st_dir
    bl burns
    cbz w0, 4f
    mov w21, #2
3:
.irp k, 0, 1, 2
    bl xd
    str d0, [x23, #E_T+8*\k]
    ldr d1, [x23, #E_C+8*\k]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8*\k]
.endr
    ldrb w27, [x28, #1]
    ldrb w9, [x28, #2]
    add x10, x23, #E_T
    ldr d0, [x10, w27, uxtw #3]
    KW 1, 0.1
    fmul d0, d0, d1
    add x10, x23, #E_C
    ldr d1, [x10, w27, uxtw #3]
    fadd d2, d1, d0
    fmov d3, #1.0
    fadd d1, d1, d3
    fsub d1, d1, d0
    cmp w9, #0
    fcsel d0, d2, d1, eq
    add x10, x23, #E_AT
    str d0, [x10, w27, uxtw #3]
    EM LARGE_SMOKE
    subs w21, w21, #1
    b.ne 3b
4:  add x28, x28, #3
    subs w26, w26, #1
    b.ne 2b
    b an_fluid
5:  mov w26, #3
6:  RD 0
    bl xd
    fmov d2, #0.5
    fmul d0, d0, d2
    ldr d1, [x23, #E_C+8]
    fadd d0, d1, d0
    fadd d0, d0, d2
    str d0, [x23, #E_AT+8]
    RD 2
    EM LARGE_SMOKE
    subs w26, w26, #1
    b.ne 6b
    b an_fluid

; _pt_campfire(LVL *, w1 x, w2 y, w3 z, w4 bits of the places with food): a campfire's smoke, once a tick for each
FN _pt_campfire
    EFRAME
    mov x24, x0
    mov w28, w4
    add x25, x22, #G_RAND
    EBLOCK w1, w2, w3
    NEAR 0, 0, 0
    bl si
    ubfx w9, w0, #SI_CLASS, #6
    cmp w9, #A_CAMP
    b.ne 9f
    ubfx w20, w0, #SI_ARG, #16
    bl xf
    KS s1, 0.11
    fcmp s0, s1
    b.pl 3f
    mov w26, #0
1:  mov w0, #2
    bl xi
    add w0, w0, #2
    cmp w26, w0
    b.ge 3f
    ubfx w0, w20, #1, #1
    mov w1, #0
    bl csmoke
    add w26, w26, #1
    b 1b
3:  bl vz
    KD d0, 5.0e-4
    str d0, [x23, #E_V+8]
    mov w26, #0
4:  lsr w9, w28, w26
    tbz w9, #0, 6f
    bl xf
    KS s1, 0.2
    fcmp s0, s1
    b.pl 6f
    add w9, w26, w20, lsr #2
    and w9, w9, #3
    adrp x10, cslots@PAGE
    add x10, x10, cslots@PAGEOFF
    add x10, x10, w9, uxtw #2
    ATMID
    KD d6, 0.3125
.irp k, 0, 1
    ldrsb w11, [x10, #\k]
    ldrsb w12, [x10, #2+\k]
    scvtf d0, w11
    scvtf d1, w12
    fmul d0, d0, d6
    fmul d1, d1, d6
    ldr d2, [x23, #E_AT+16*\k]
    fsub d2, d2, d0
    fadd d2, d2, d1
    str d2, [x23, #E_AT+16*\k]
.endr
    mov w27, #4
5:  EM SMOKE
    subs w27, w27, #1
    b.ne 5b
6:  add w26, w26, #1
    cmp w26, #4
    b.ne 4b
9:  LEAVE
.section __DATA,__const
cslots: .byte 0,1,-1,0, -1,0,0,-1, 0,-1,1,0, 1,0,0,1
.text
.p2align 2
; _pt_campsmoke(w0 x, w1 y, w2 z, w3 1 it signals, w4 1 with the smoke of being put out)
FN _pt_campsmoke
    EFRAME
    add x25, x22, #G_RAND
    mov w20, w3
    mov w21, w4
    EBLOCK w0, w1, w2
    mov w0, w20
    mov w1, w21
    bl csmoke
    LEAVE
csmoke:                             ; w0 signals, w1 put out. Uses w19, w21, d8
    str x30, [sp, #-16]!
    stp w0, w1, [sp, #8]
.macro SMOKEAX k, div
    bl xd
    fmov d1, #\div
    fdiv d8, d0, d1
    bl xb
    fneg d1, d8
    cmp w0, #0
    fcsel d8, d8, d1, ne
    ldr d1, [x23, #E_C+8*\k]
    fmov d2, #0.5
    fadd d1, d1, d2
    fadd d0, d1, d8
    str d0, [x23, #E_AT+8*\k]
.endm
    SMOKEAX 0, 3.0
    RD 1
    bl xd
    ldr d1, [x23, #E_AT+8]
    fadd d0, d1, d0
    str d0, [x23, #E_AT+8]
    SMOKEAX 2, 3.0
    bl vz
    KD d0, 0.07
    str d0, [x23, #E_V+8]
    ldr w9, [sp, #8]
    cmp w9, #0
    mov w0, #T_CAMPFIRE_SIGNAL_SMOKE
    mov w10, #T_CAMPFIRE_COSY_SMOKE
    csel w0, w0, w10, ne
    mov x1, #0
    mov w2, #3
    bl em2
    ldr w9, [sp, #12]
    cbz w9, 9f
    SMOKEAX 0, 4.0
    AC 1, 0.4
    SMOKEAX 2, 4.0
    KD d0, 0.005
    str d0, [x23, #E_V+8]
    EM SMOKE
9:  ldr x30, [sp], #16
    ret

; ---------------------------------------------------------------- what the blocks do

; a block by name: class, the rule that decides for each of its states and gives the argument, a number for the rule
.macro AN text, cls, rule, extra=0
    .section __TEXT,__cstring,cstring_literals
Lan\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lan\@, rl_\rule
    .long A_\cls, \extra
    .text
.endm
.section __DATA,__const
.p2align 3
anames:
.text
AN torch, TORCH, extra
AN wall_torch, WTORCH, face
AN soul_torch, TORCH, extra, 1
AN soul_wall_torch, WTORCH, face, 1
AN copper_torch, TORCH, extra, 2
AN copper_wall_torch, WTORCH, face, 2
AN redstone_torch, RTORCH, lit
AN redstone_wall_torch, RWTORCH, litface
AN furnace, FURN, litface
AN blast_furnace, BLAST, litface
AN smoker, SMOKER, lit
AN campfire, CAMP, camp, 1
AN soul_campfire, CAMP, camp
AN oak_leaves, LEAVES, extra, 1
AN birch_leaves, LEAVES, extra, 1
AN jungle_leaves, LEAVES, extra, 1
AN acacia_leaves, LEAVES, extra, 1
AN dark_oak_leaves, LEAVES, extra, 1
AN mangrove_leaves, LEAVES, extra, 1
AN azalea_leaves, LEAVES, extra, 2
AN flowering_azalea_leaves, LEAVES, extra, 2
AN cherry_leaves, LEAVES, extra, 3
AN pale_oak_leaves, LEAVES, extra, 4
AN red_poplar_leaves, LEAVES, extra, 5
AN orange_poplar_leaves, LEAVES, extra, 6
AN yellow_poplar_leaves, LEAVES, extra, 7
AN spruce_leaves, LEAVES, extra
AN nether_portal, PORTAL, extra
AN enchanting_table, ETABLE, extra
AN end_rod, ENDROD, face
AN spore_blossom, SPORE, extra
AN crying_obsidian, CRYING, extra
AN mycelium, MYC, extra
AN brewing_stand, BREW, extra
AN ender_chest, ECHEST, extra
AN sand, FALL, extra
AN red_sand, FALL, extra, 1
AN gravel, FALL, extra, 2
AN anvil, FALL, extra, 3
AN chipped_anvil, FALL, extra, 3
AN damaged_anvil, FALL, extra, 3
AN dragon_egg, FALL, extra, 4
AN suspicious_sand, FALL, extra, 5
AN suspicious_gravel, FALL, extra, 6
AN white_concrete_powder, FALL, extra, 7
AN orange_concrete_powder, FALL, extra, 8
AN magenta_concrete_powder, FALL, extra, 9
AN light_blue_concrete_powder, FALL, extra, 10
AN yellow_concrete_powder, FALL, extra, 11
AN lime_concrete_powder, FALL, extra, 12
AN pink_concrete_powder, FALL, extra, 13
AN gray_concrete_powder, FALL, extra, 14
AN light_gray_concrete_powder, FALL, extra, 15
AN cyan_concrete_powder, FALL, extra, 16
AN purple_concrete_powder, FALL, extra, 17
AN blue_concrete_powder, FALL, extra, 18
AN brown_concrete_powder, FALL, extra, 19
AN green_concrete_powder, FALL, extra, 20
AN red_concrete_powder, FALL, extra, 21
AN black_concrete_powder, FALL, extra, 22
AN beehive, HIVE, honey
AN bee_nest, HIVE, honey
AN redstone_ore, RORE, lit
AN deepslate_redstone_ore, RORE, lit
AN redstone_wire, WIRE, wire
AN respawn_anchor, ANCHOR, charges
AN potent_sulfur, POTENT, potent
AN bubble_column, BUBBLE, drag
AN fire, FIRE, extra
AN soul_fire, FIRE, extra, 1
AN dried_ghast, GHAST, wet
AN end_portal, ENDPORTAL, extra
AN lever, LEVER, lever
AN repeater, REPEATER, repeater
AN pointed_dripstone, DRIP, tip
AN icicle, ICICLE, tip
AN ice, ICE, extra
AN frosted_ice, ICE, extra
AN brittle_ice, ICE, extra
AN ice_crystal, ICECR, extra
AN wither_rose, WROSE, extra
AN end_gateway, GATEWAY, extra
AN wet_sponge, SPONGE, extra
AN firefly_bush, FFLY, extra
AN open_eyeblossom, EYEB, extra
AN pale_hanging_moss, PMOSS, extra
AN dead_bush, DBUSH, extra
AN short_dry_grass, DGRASS, extra
AN tall_dry_grass, DGRASS, extra
AN creaking_heart, CHEART, heart
AN sculk_sensor, SCULK, sensor
AN calibrated_sculk_sensor, SCULK, sensor
.section __DATA,__const
    .quad 0
; the same by the end of the name
.macro AS text, cls, rule
    .section __TEXT,__cstring,cstring_literals
Lan\@: .asciz "\text"
    .section __DATA,__const
    .quad Lan\@, rl_\rule
    .long A_\cls, 0
    .text
.endm
asuffix:
.text
AS candle_cake, CAKE, lit
AS candle, CANDLE, candles
AS lightning_rod, ROD, rod
.section __DATA,__const
    .quad 0
.p2align 2
fcol: .long 0xDBD3A0, 0xA95821, 0x807C7B, 0xA7A7A7, 0x000000, 0xF7E9A3, 0x707070, 0xFFFFFF, 0xD87F33, 0xB24CD8, 0x6699D8, 0xE5E533, 0x7FCC19, 0xF27FA5, 0x4C4C4C, 0x999999, 0x4C7F99, 0x7F3FB2, 0x334CB2, 0x664C33, 0x667F33, 0x993333, 0x191919
; crumbs with a colour of the place: TINT_* and the property that is added
.macro CT text, tint, prop
    .section __TEXT,__cstring,cstring_literals
Lan\@: .asciz "minecraft:\text"
.ifnb \prop
Lpr\@: .asciz "\prop"
.endif
    .section __DATA,__const
    .quad Lan\@
.ifnb \prop
    .quad Lpr\@
.else
    .quad 0
.endif
    .quad TINT_\tint
    .text
.endm
.p2align 3
ctints:
.text
CT large_fern, GRASS, 
CT tall_grass, GRASS, 
CT fern, GRASS, 
CT short_grass, GRASS, 
CT potted_fern, GRASS, 
CT bush, GRASS, 
CT sugar_cane, GRASS, 
CT spruce_leaves, SPRUCE, 
CT birch_leaves, BIRCH, 
CT oak_leaves, FOLIAGE, 
CT jungle_leaves, FOLIAGE, 
CT acacia_leaves, FOLIAGE, 
CT dark_oak_leaves, FOLIAGE, 
CT mangrove_leaves, FOLIAGE, 
CT vine, FOLIAGE, 
CT leaf_litter, DRYFOLIAGE, 
CT water_cauldron, WATER, 
CT redstone_wire, REDSTONE, power
CT attached_melon_stem, STEM_ATT, 
CT attached_pumpkin_stem, STEM_ATT, 
CT melon_stem, STEM, age
CT pumpkin_stem, STEM, age
CT lily_pad, LILYPAD, 
.section __DATA,__const
    .quad 0
; tags of blocks and the bit they set
.macro BTG text, bit
    .section __TEXT,__cstring,cstring_literals
Lan\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lan\@, BT_\bit
    .text
.endm
btagn:
.text
BTG impermeable, IMPERM
BTG triggers_ambient_dried_ghast_block_sounds, GHAST
BTG triggers_ambient_desert_sand_block_sounds, SAND
BTG required_for_poplar_leaf_ambience, PLOG
BTG triggers_ambient_desert_dry_vegetation_block_sounds, DRY
BTG triggers_ambient_ice_block_sounds, ICE
BTG triggers_ambient_ice_crystal_sounds, ICEC
BTG terracotta, TERRA
BTG pale_oak_logs, PALOG
BTG enchantment_power_provider, POWER
BTG enchantment_power_transmitter, TRANSMIT
BTG fences, TALL
BTG walls, TALL
BTG fence_gates, TALL
BTG blocks_motion_in_heightmap, MOTION
.section __DATA,__const
    .quad 0
; classes of blocks and the bit they set
.macro BCL text, bit
    .section __TEXT,__cstring,cstring_literals
Lan\@: .asciz "\text"
    .section __DATA,__const
    .quad Lan\@, BT_\bit
    .text
.endm
bclsn:
.text
BCL GrassBlock, SPREAD
BCL NyliumBlock, SPREAD
BCL NetherrackBlock, SPREAD
BCL BonemealableFeaturePlacerBlock, SPREAD
BCL MangrovePropaguleBlock, GROW
BCL SaplingBlock, GROW
BCL MushroomBlock, GROW
BCL NetherFungusBlock, GROW
BCL AzaleaBlock, GROW
BCL RootedDirtBlock, GROW
BCL MangroveLeavesBlock, GROW
BCL CropBlock, GROW
BCL CarrotBlock, GROW
BCL PotatoBlock, GROW
BCL BeetrootBlock, GROW
BCL TorchflowerCropBlock, GROW
BCL StemBlock, GROW
BCL PitcherCropBlock, GROW
BCL BambooSaplingBlock, GROW
BCL BambooStalkBlock, GROW
BCL CocoaBlock, GROW
BCL SweetBerryBushBlock, GROW
BCL TallGrassBlock, GROW
BCL TallFlowerBlock, GROW
BCL BushBlock, GROW
BCL FireflyBushBlock, GROW
BCL FlowerBedBlock, GROW
BCL CaveVinesBlock, GROW
BCL CaveVinesPlantBlock, GROW
BCL KelpBlock, GROW
BCL KelpPlantBlock, GROW
BCL WeepingVinesBlock, GROW
BCL TwistingVinesBlock, GROW
BCL WeepingVinesPlantBlock, GROW
BCL TwistingVinesPlantBlock, GROW
BCL SeagrassBlock, GROW
BCL SeaPickleBlock, GROW
BCL BigDripleafBlock, GROW
BCL BigDripleafStemBlock, GROW
BCL SmallDripleafBlock, GROW
BCL GlowLichenBlock, GROW
BCL HangingMossBlock, GROW
BCL MossyCarpetBlock, GROW
BCL ShortDryGrassBlock, GROW
BCL TallDryGrassBlock, GROW
BCL ShelfMushroomBlock, GROW
BCL LeavesBlock, LEAVES
BCL TintedParticleLeavesBlock, LEAVES
BCL UntintedParticleLeavesBlock, LEAVES
BCL MangroveLeavesBlock, LEAVES
.section __DATA,__const
    .quad 0
.text
.p2align 2

; The rules: w20 state, w21 number of the entry -> w0 argument, or -1 when this state does nothing.
; prop: x0 = text of the property x1 of w20, NULL without it. is: w0 = 1 when that text is x2.
is: stp x30, x2, [sp, #-16]!
    mov w0, w20
    bl _st_get_str
    mov x1, x0
    ldp x30, x2, [sp], #16
    mov w0, #0
    cbz x1, 9f
1:  ldrb w9, [x1], #1
    ldrb w10, [x2], #1
    cmp w9, w10
    b.ne 9f
    cbnz w9, 1b
    mov w0, #1
9:  ret
.macro IS p, v
    CSTR x1, "\p"
    CSTR x2, "\v"
    bl is
.endm
; w0 = the number the property x1 holds, w2 without one
num:
    stp x30, x2, [sp, #-16]!
    mov w0, w20
    bl _st_get_str
    ldp x30, x2, [sp], #16
    mov x1, x0
    mov w0, w2
    cbz x1, 9f
    mov w0, #0
1:  ldrb w9, [x1], #1
    sub w9, w9, #48
    cmp w9, #9
    b.hi 9f
    add w0, w0, w0, lsl #2
    add w0, w9, w0, lsl #1
    b 1b
9:  ret
; w0 = direction 0 to 5 in the property facing
face:
    str x30, [sp, #-16]!
    mov w0, w20
    CSTR x1, "facing"
    bl _st_get_str
    mov x1, x0
    mov w0, #0
    cbz x1, 9f
    ldrb w9, [x1]
    CSTR x1, "dunswe"
1:  ldrb w10, [x1, w0, uxtw]
    cmp w10, w9
    b.eq 9f
    add w0, w0, #1
    cmp w0, #6
    b.ne 1b
    mov w0, #0
9:  ldr x30, [sp], #16
    ret
.macro RULE n
    .p2align 2
rl_\n:
    str x30, [sp, #-16]!
.endm
.macro ENDRULE
    ldr x30, [sp], #16
    ret
.endm
RULE extra
    mov w0, w21
    ENDRULE
RULE lit
    IS lit, true
    cmp w0, #0
    csinv w0, w21, wzr, ne
    ENDRULE
RULE camp                           ; 1 throws sparks, 2 signals, the rest quarter turns from south
    IS lit, true
    cbz w0, rl_no2
    IS signal_fire, true
    orr w21, w21, w0, lsl #1
    bl face
    MOV32 w1, 0x310200              ; a nibble a direction: north 2, south 0, west 1, east 3
    lsl w0, w0, #2
    lsr w0, w1, w0
    and w0, w0, #15
    orr w0, w21, w0, lsl #2
    ENDRULE
rl_no2:
    mov w0, #-1
    ENDRULE
RULE face
    bl face
    orr w0, w0, w21, lsl #3
    ENDRULE
RULE litface
    IS lit, true
    cbz w0, rl_no
    bl face
    ENDRULE
rl_no:
    mov w0, #-1
    ENDRULE
RULE honey
    IS honey_level, 5
    sub w0, w0, #1
    ENDRULE
RULE wire
    CSTR x1, "power"
    mov w2, #0
    bl num
    cbz w0, rl_no
    mov w21, w0
.macro WSIDE p, sh
    IS \p, up
    orr w21, w21, w0, lsl #(\sh+1)
    IS \p, side
    orr w21, w21, w0, lsl #\sh
.endm
    WSIDE north, 4
    WSIDE east, 6
    WSIDE south, 8
    WSIDE west, 10
    mov w0, w21
    ENDRULE
RULE charges
    IS charges, 0
    neg w0, w0
    ENDRULE
RULE potent
    IS potent_sulfur_state, dry
    neg w0, w0
    ENDRULE
RULE drag
    IS drag, true
    ENDRULE
RULE wet
    IS waterlogged, true
    ENDRULE
RULE heart
    IS creaking_heart_state, uprooted
    neg w0, w0
    ENDRULE
RULE sensor
    IS sculk_sensor_phase, active
    sub w0, w0, #1
    ENDRULE
RULE lever
    IS powered, true
    cbz w0, rl_no
    IS face, ceiling
    mov w21, #0
    cbnz w0, 1f
    IS face, floor
    mov w21, #1
    cbnz w0, 1f
    bl face
    mov w21, w0
1:  bl face
    orr w0, w0, w21, lsl #3
    ENDRULE
RULE repeater
    IS powered, true
    cbz w0, rl_no
    CSTR x1, "delay"
    mov w2, #1
    bl num
    mov w21, w0
    bl face
    orr w0, w0, w21, lsl #3
    ENDRULE
RULE tip
    IS vertical_direction, down
    cbz w0, rl_no
    IS thickness, tip
    cbz w0, rl_no
    IS waterlogged, true
    neg w0, w0
    ENDRULE
RULE candles
    IS lit, true
    cbz w0, rl_no
    CSTR x1, "candles"
    mov w2, #1
    bl num
    ENDRULE
RULE rod                            ; the axis it points along
    bl face
    eor w0, w0, #4
    lsr w0, w0, #1                  ; down up 2, north south 3, west east 0
    cmp w0, #0
    b.eq 1f
    sub w0, w0, #1
1:  ENDRULE

; x0 = x1, texts? -> w0 1
streq:
1:  ldrb w9, [x0], #1
    ldrb w10, [x1], #1
    cmp w9, w10
    b.ne 2f
    cbnz w9, 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
strend:                             ; x0 ends with x1 -> w0 1
    mov x11, x0
1:  ldrb w9, [x11], #1
    cbnz w9, 1b
    mov x12, x1
2:  ldrb w9, [x12], #1
    cbnz w9, 2b
    sub x11, x11, x0
    sub x12, x12, x1
    subs x11, x11, x12
    b.lo 3f
    add x0, x0, x11
    b streq
3:  mov w0, #0
    ret

; every state of the block at x26 gets the class w22 where the rule x23 with the number w27 has an argument
byrule:
    str x30, [sp, #-16]!
    ldp w20, w24, [x26, #BK_FIRST]
1:  mov w21, w27
    blr x23
    tbnz w0, #31, 2f
    and w0, w0, #0xffff
    ADR x9, sinfo
    ldr w10, [x9, w20, uxtw #2]
    bfi w10, w22, #SI_CLASS, #6
    bfi w10, w0, #SI_ARG, #16
    str w10, [x9, w20, uxtw #2]
2:  add w20, w20, #1
    subs w24, w24, #1
    b.ne 1b
    ldr x30, [sp], #16
    ret

; fills sinfo, btags and ids from the pack
states_init:
    ENTER 32
    ; names of single blocks and items
    adrp x19, idnames@PAGE
    add x19, x19, idnames@PAGEOFF
    adrp x20, ids@PAGE
    add x20, x20, ids@PAGEOFF
    mov w21, #NID
1:  ldp x0, x9, [x19], #16
    blr x9
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 1b
    adrp x19, whos@PAGE             ; entities and effects with something of their own
    add x19, x19, whos@PAGEOFF
    adrp x20, whoids@PAGE
    add x20, x20, whoids@PAGEOFF
    mov w21, #NWHO
101: ldr x0, [x19], #16
    bl _ent_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 101b
    ADR x19, ambs
    ADR x20, ambids
    mov w21, #NAMB
103: ldr x0, [x19], #16
    bl _biome_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 103b
    ADR x19, owns
    ADR x20, ownids
    mov w21, #NOWN
102: ldr x0, [x19], #16
    bl _eff_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 102b
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    mov x10, #ST_SIZE
    udiv x9, x9, x10
    mov w10, #NSTATE
    cmp x9, x10
    csel w9, w9, w10, lo
    ADR x10, nstates
    str w9, [x10]
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    str x0, [sp, #8]
    ldr x9, [sp]
    lsr w9, w9, #6
    mov w10, #1536
    cmp w9, w10
    csel w9, w9, w10, lo
    str w9, [sp, #16]
    ; tags
    ADR x19, btagn
1:  ldr x1, [x19]
    cbz x1, 3f
    mov w0, #0
    bl _tag_find
    mov w20, w0
    ldr w21, [x19, #8]
    mov w24, #0
2:  mov w0, w20
    mov w1, w24
    bl _tag_has
    lsl w0, w0, w21
    ADR x9, btags
    ldr w10, [x9, w24, uxtw #2]
    orr w10, w10, w0
    str w10, [x9, w24, uxtw #2]
    add w24, w24, #1
    ldr w9, [sp, #16]
    cmp w24, w9
    b.ne 2b
    add x19, x19, #16
    b 1b
    ; block by block: its class, whether it burns, what the end of its name says
3:  ldr x26, [sp, #8]
    mov w28, #0
4:  ldr w0, [x26, #BK_CLASS]
    bl _pack_str
    mov x25, x0
    mov w21, #0
    ldrh w9, [x26, #BK_FIRECATCH]
    cbz w9, 41f
    orr w21, w21, #(1 << BT_BURN)
41: ADR x19, bclsn
5:  ldr x1, [x19]
    cbz x1, 6f
    mov x0, x25
    bl streq
    ldr w9, [x19, #8]
    lsl w0, w0, w9
    orr w21, w21, w0
    add x19, x19, #16
    b 5b
6:  ADR x9, btags
    ldr w10, [x9, w28, uxtw #2]
    orr w10, w10, w21
    str w10, [x9, w28, uxtw #2]
.macro ISCLASS t
    mov x0, x25
    CSTR x1, "\t"
    bl streq
    cbnz w0, 7f
.endm
    ISCLASS PointedDripstoneBlock
    ISCLASS SulfurSpikeBlock
    ISCLASS IcicleBlock
    b 9f
7:  ldp w20, w24, [x26, #BK_FIRST]  ; speleothems
8:  IS vertical_direction, down
    lsl w0, w0, #SI_HANG
    orr w0, w0, #(1 << SI_SPEL)
    ADR x9, sinfo
    str w0, [x9, w20, uxtw #2]
    add w20, w20, #1
    subs w24, w24, #1
    b.ne 8b
9:  ldr w0, [x26, #BK_NAME]
    bl _pack_str
    mov x25, x0
    ADR x19, asuffix
10: ldr x1, [x19]
    cbz x1, 12f
    mov x0, x25
    bl strend
    cbz w0, 11f
    ldr x23, [x19, #8]
    ldp w22, w27, [x19, #16]
    bl byrule
    b 12f
11: add x19, x19, #24
    b 10b
12: add x26, x26, #BK_SIZE
    add w28, w28, #1
    ldr w9, [sp, #16]
    cmp w28, w9
    b.ne 4b
    ; blocks by name
    ADR x19, anames
13: ldr x0, [x19]
    cbz x0, 15f
    bl _blk_find
    tbnz w0, #31, 14f
    ldr x26, [sp, #8]
    ubfiz x9, x0, #6, #32
    add x26, x26, x9
    ldr x23, [x19, #8]
    ldp w22, w27, [x19, #16]
    bl byrule
14: add x19, x19, #24
    b 13b
    ; the colours of crumbs
15: ADR x19, ctints
16: ldr x0, [x19]
    cbz x0, 19f
    bl _blk_find
    tbnz w0, #31, 18f
    ldr x26, [sp, #8]
    ubfiz x9, x0, #6, #32
    add x26, x26, x9
    ldp w20, w24, [x26, #BK_FIRST]
17: mov w0, #0
    ldr x1, [x19, #8]
    cbz x1, 171f
    mov w2, #0
    bl num
171: ldr w9, [x19, #16]
    add w0, w0, w9
    ADR x9, sinfo
    ldr w10, [x9, w20, uxtw #2]
    bfi w10, w0, #SI_TINT, #6
    str w10, [x9, w20, uxtw #2]
    add w20, w20, #1
    subs w24, w24, #1
    b.ne 17b
18: add x19, x19, #24
    b 16b
    ; blocks without crumbs, and how full a composter is
19:
.macro NOCRUMB t
    CSTR x0, "minecraft:\t"
    bl _blk_find
    tbnz w0, #31, 191f
    ADR x9, btags
    ldr w10, [x9, w0, uxtw #2]
    orr w10, w10, #(1 << BT_NOCRUMB)
    str w10, [x9, w0, uxtw #2]
191:
.endm
    NOCRUMB barrier
    NOCRUMB structure_void
    LID w0, COMPOSTER
    tbnz w0, #31, 21f
    ldr x26, [sp, #8]
    ubfiz x9, x0, #6, #32
    add x26, x26, x9
    ldp w20, w24, [x26, #BK_FIRST]
20: CSTR x1, "level"
    mov w2, #0
    bl num
    lsl w0, w0, #SI_ARG
    ADR x9, sinfo
    str w0, [x9, w20, uxtw #2]
    add w20, w20, #1
    subs w24, w24, #1
    b.ne 20b
21: ; redstone's colours: redstone_color of animate_tick.rs
    ADR x19, rwire
    mov w20, #0
22: scvtf s0, w20
    fmov s1, #15.0
    fdiv s0, s0, s1
    fmul s1, s0, s0
    KS s2, 0.6
    fmul s3, s0, s2
    KS s4, 0.4
    KS s5, 0.3
    fcmp s0, #0.0
    fcsel s4, s4, s5, gt
    fadd s3, s3, s4
    KS s4, 0.7
    fmul s5, s1, s4
    fmov s6, #0.5
    fsub s5, s5, s6
    fmul s6, s1, s2
    fsub s6, s6, s4
    KS s7, 255.0
    movi d1, #0
    fmov s2, #1.0
.irp n, 3, 5, 6
    .if \n != 3
    fmax s\n, s\n, s1
    fmin s\n, s\n, s2
    .endif
    fmul s\n, s\n, s7
    fcvtzu w9, s\n
    mov w10, #255
    cmp w9, w10
    csel w9, w9, w10, lo
    ucvtf s\n, w9
    fdiv s\n, s\n, s7
    str s\n, [x19], #4
.endr
    fmov s0, #1.0
    str s0, [x19], #4
    add w20, w20, #1
    cmp w20, #16
    b.ne 22b
    LEAVE
.zerofill __DATA,__bss,rwire,16*16,4        ; f32[4] of each power

; _pt_debug(w0) -> for tests: 0 state, 1 records, 2 u16 numbers of the living, 3 sets, 4 setspr, 5 sprites, 6 types
FN _pt_debug
    ADR x1, dbg
    ldr x0, [x1, w0, uxtw #3]
    ret
.section __DATA,__const
.p2align 3
dbg: .quad pg, recs, live, sets, setspr, sprites, types
.text
.p2align 2

; Without wormhole.s nothing is hidden
.text
.globl _wh_hides
.weak_definition _wh_hides
.p2align 2
_wh_hides:
    mov w0, #0
    ret
