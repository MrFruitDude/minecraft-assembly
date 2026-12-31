; Hostile mobs: species tables, spawn finalisation, special goals and per-tick rules. The manual and
; the byte map of EN_DATA0 and EN_EXTRA are in docs/PARITY-hostile.md.
; Ported from reference/horizon crates/horizon-client/src/mobs: finalize.rs, spawning.rs, hostile.rs,
; undead.rs, combat.rs, drops.rs, species.rs, ai.rs, conversion.rs, and
; game/mobs/zombie_reinforcements.rs. Everything runs on the main thread.
.set AI_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "ge.inc"

; EN_DATA0, public
.set HD_A, 280          ; i32 swell, size, carried state, conversion + 1
.set HD_B, 284          ; i32 previous swell, affliction ticks
.set HD_FLAGS, 288      ; u32 HDF_*
.set HD_C, 292          ; cubes: f32 squish; hoglin: headbutt ticks left; zombie villager: profession + 1
.set HD_D, 296          ; i32 zombies: ticks in powder snow
.set HD_E, 300          ; i32 zombies: that conversion + 1
.set HD_FUSE, 304       ; i32
.set HD_RADIUS, 308     ; i32
.set HDF_CHARGED, 1
.set HDF_IGNITED, 2
.set HDF_LEFT, 4
.set HDF_DOORS, 8
.set HDF_LOOT, 16
.set HDF_ANGRY, 32
.set HDF_LEADER, 64
.set HDF_SHEARED, 128
.set HDF_CLIMB, 256
.set HDF_CHARGING, 512
.set HDF_WASGROUND, 1024
.set HDF_STARED, 2048
.set HDF_LAND, 4096     ; drowned: looks for land
.set HDF_DRINK, 16384    ; witch: drinks a potion
.set HDF_GONE, 65536     ; silverfish: it went into a stone
.set HDF_SWOOP, 131072   ; phantom: dives
.set HDF_MOVING, 262144  ; guardian: swims
.set HDF_REFLECTED, 524288 ; ghast: its own fireball hit it
.set HDF_COVERED, 32768   ; shulker: E_ARMOR holds the armour of a shut shell
.set HDF_SWIM, 8192     ; drowned: swims under water (pose)
.set HDF_IMMUNE, 1048576   ; piglin, hoglin: stays what it is outside the nether
.set HDF_NOHUNT, 2097152   ; piglin: CannotHunt
.set HDF_JOHNNY, 4194304   ; vindicator: attacks everything
.set HDF_FIGHT, 8388608    ; piglin, hoglin: its activity is the fight
; EN_EXTRA, private
.set HX_FOLLOW, 560     ; f64
.set HX_KBRES, 568      ; f64
.set HX_REINF, 576      ; f64
.set HX_ATTACK, 584     ; f32
.set HX_DIR, 588        ; i32 creeper swell direction
.set HX_SHIELD, HX_DIR  ; i32 everybody else: the EN_AGE from which it can be hurt again (invulnerable_time)
.set HX_AMB, 592        ; i32 ambient sound timer
.set HX_SPEC, 596       ; u32 species index + 1
.set HX_FALL, 608       ; f64 fall distance before the living tick
.set HX_TMP, 624        ; f32[2] health and its limit while NBT is read
.set HX_EGG, 616        ; i32 ticks on a turtle egg
.set HX_EFFECT, 600     ; u32 spider: 1 speed, 2 strength, 3 regeneration, 4 invisibility

; AI_USER of endermen and zombified piglins. NA_* is NeutralMob's persistent anger (tame.rs).
.set EM_TRIES, AI_USER + 0      ; i32 random teleports still owed
.set EM_STARE, AI_USER + 4      ; i32 age of the last stare sound + 1
.set EM_SINCE, AI_USER + 8      ; i32 age when it got its target
.set NA_LEFT, AI_USER + 12      ; i32 ticks of anger left
.set NA_AT, AI_USER + 16        ; WH who it is angry at
.set NA_ENDED, AI_USER + 32     ; u32 1 = the anger was stopped: it saves -1
.set PG_ALERT, AI_USER + 36     ; i32 zombified piglin: ticks to the next alert
.set PG_SOUND, AI_USER + 40     ; i32 zombified piglin: ticks to the first angry sound
.set PG_HAD, AI_USER + 44       ; u32 zombified piglin: 1 = it had a target in the last tick

; equipment slots of EN_EQUIP
.set EQ_MAIN, EN_EQUIP
.set EQ_OFF, EN_EQUIP + 32
.set EQ_FEET, EN_EQUIP + 64
.set EQ_LEGS, EN_EQUIP + 96
.set EQ_CHEST, EN_EQUIP + 128
.set EQ_HEAD, EN_EQUIP + 160

; spawn reasons (horizon-mod-vocab/src/world/types.rs SpawnReason) that the code asks for
.set RSN_NATURAL, 0
.set RSN_REINFORCE, 4
.set RSN_PATROL, 5
.set RSN_STRUCTURE, 6
.set RSN_EVENT, 7
.set RSN_CONVERSION, 11
.set RSN_LOAD, 17
.set RSN_TRAVEL, 18

; HS: one species, constant data
.set HS_NAME, 0         ; cstr
.set HS_SPEC, 8         ; const SP*
.set HS_SND, 16         ; cstr ambient, hurt, death (0 = silent)
.set HS_FIN, 40         ; finalisation, in the context of _hostile_finalize
.set HS_PRE, 48         ; fn(EN*) -> w0 1 = it is gone; before the living tick
.set HS_POST, 56        ; fn(EN*); after the living tick
.set HS_HURT, 64        ; fn(EN*, w1 damage type, x2 attacker); after damage
.set HS_FLAGS, 72       ; u32 HSF_*
.set HS_XP, 76          ; i32
.set HS_INTERVAL, 80    ; i32 ambient sound interval
.set HS_BABYW, 84       ; f32 baby width, height, eye
.set HS_BABYH, 88
.set HS_BABYE, 92
.set HS_BABYSPD, 96     ; f32 baby speed bonus
.set HS_STEP, 104       ; fn(EN*); between the ambient sound and the living tick: the species' own aiStep
.set HS_SIZE, 112
.set HSF_ZOMBIE, 1
.set HSF_SKELETON, 2
.set HSF_CUBE, 4

; species indices, the order of Lspecies
.set SI_ZOMBIE, 0
.set SI_SKELETON, 1
.set SI_CREEPER, 2
.set SI_SPIDER, 3
.set SI_HUSK, 4
.set SI_DROWNED, 5
.set SI_STRAY, 6
.set SI_BOGGED, 7
.set SI_PARCHED, 8
.set SI_CAVESPIDER, 9
.set SI_SLIME, 10
.set SI_MAGMACUBE, 11
.set SI_ENDERMAN, 12
.set SI_WITCH, 13
.set SI_SILVERFISH, 14
.set SI_PHANTOM, 15
.set SI_ZOMBIEVILLAGER, 16
.set SI_PILLAGER, 17
.set SI_VINDICATOR, 18
.set SI_ZOMBIFIEDPIGLIN, 19
.set SI_PIGLIN, 20
.set SI_HOGLIN, 21
.set SI_BLAZE, 22
.set SI_GHAST, 23
.set SI_WITHERSKELETON, 24
.set SI_GUARDIAN, 25
.set SI_ZOGLIN, 26
.set SI_BREEZE, 27
.set SI_SHULKER, 28
.set SI_ELDER, 29         ; elder guardian: elder.s has its curse and its home
.set SI_ENDERMITE, 30
.set SI_FROSTBITE, 31
.set SI_COUNT, 32

; RT: what init looked up for a species
.set RT_TYPE, 0         ; i32 entity type id or -1
.set RT_SND, 4          ; i32[3]
.set RT_BURNS, 16       ; u32 in #burn_in_daylight
.set RT_SIZE, 32

; HA: an arrow about to be shot, for _hostile_arrow
.set HA_POS, 0          ; f64[3] start
.set HA_DIR, 24         ; f64[3], not normalised
.set HA_SPEED, 48       ; f32 speed, uncertainty
.set HA_BASE, 56        ; f64[2] base damage = the first + triangle(the second, 0.57425) of the arrow's own random
.set HA_EFFECT, 72      ; u32 effect id + 1 or 0, i32 its ticks
.set HA_FIRE, 80        ; u32 fire ticks of the arrow
.set HA_KIND, 84        ; u32 0 arrow, 1 trident
.set HA_ITEM, 88        ; const SK* the thrown item, 0 = a plain one
.set HA_SIZE, 96
.set XK_CREEPER, 1      ; explode.s
.set XK_CHARGED_CREEPER, 2

; subroutine with its return address saved
.macro SUB
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro RETSUB
    ldp x29, x30, [sp], #16
    ret
.endm
; s0 = float, d0 = double, w0 = nextInt(bound) of the LR in reg
.macro RFLOAT reg
    mov x0, \reg
    bl _lr_float
.endm
.macro RINT_OWN bound
    add x0, x19, #EN_RNG
    mov w1, #\bound
    bl _lr_bound
.endm
.macro RDOUBLE reg
    mov x0, \reg
    bl _lr_double
.endm
.macro RINT reg, bound
    mov x0, \reg
    mov w1, #\bound
    bl _lr_bound
.endm
; \f = the f32 constant \v, through w9
.macro FCONST f, v
    ldr \f, 7770f
    b 7771f
    .p2align 2
7770: .float \v
7771:
.endm
.macro DCONST d, v
    adr x9, 7770f
    ldr \d, [x9]
    b 7771f
7770: .double \v
7771:
.endm

; ================================================================ names looked up at init
.macro NAMELIST label
    .section __DATA,__const
    .p2align 3
\label:
.endm
.macro NM text
    .section __TEXT,__cstring,cstring_literals
Lnm\@: .asciz "\text"
    .section __DATA,__const
    .quad Lnm\@
.endm
; items: Litems[i] is the id of the i-th name
.set IT_LEATHER, 0      ; 6 materials x helmet, chestplate, leggings, boots
.set I_IRONSWORD, 24
.set I_IRONSPEAR, 25
.set I_IRONSHOVEL, 26
.set I_BOW, 27
.set I_PUMPKIN, 28
.set I_LANTERN, 29
.set I_TRIDENT, 30
.set I_ROD, 31
.set I_SHELL, 32
.set I_STONESWORD, 33
.set I_POTION, 34
.set I_SPLASH, 35
.set I_BANNER, 36
.set I_CROSSBOW, 37
.set I_IRONAXE, 38
.set I_GOLDSWORD, 39
.set I_GOLDSPEAR, 40
.set I_ICEBALL, 41
.set I_COUNT, 42
NAMELIST Litemnames
    NM "minecraft:leather_helmet"
    NM "minecraft:leather_chestplate"
    NM "minecraft:leather_leggings"
    NM "minecraft:leather_boots"
    NM "minecraft:copper_helmet"
    NM "minecraft:copper_chestplate"
    NM "minecraft:copper_leggings"
    NM "minecraft:copper_boots"
    NM "minecraft:golden_helmet"
    NM "minecraft:golden_chestplate"
    NM "minecraft:golden_leggings"
    NM "minecraft:golden_boots"
    NM "minecraft:chainmail_helmet"
    NM "minecraft:chainmail_chestplate"
    NM "minecraft:chainmail_leggings"
    NM "minecraft:chainmail_boots"
    NM "minecraft:iron_helmet"
    NM "minecraft:iron_chestplate"
    NM "minecraft:iron_leggings"
    NM "minecraft:iron_boots"
    NM "minecraft:diamond_helmet"
    NM "minecraft:diamond_chestplate"
    NM "minecraft:diamond_leggings"
    NM "minecraft:diamond_boots"
    NM "minecraft:iron_sword"
    NM "minecraft:iron_spear"
    NM "minecraft:iron_shovel"
    NM "minecraft:bow"
    NM "minecraft:carved_pumpkin"
    NM "minecraft:jack_o_lantern"
    NM "minecraft:trident"
    NM "minecraft:fishing_rod"
    NM "minecraft:nautilus_shell"
    NM "minecraft:stone_sword"
    NM "minecraft:potion"
    NM "minecraft:splash_potion"
    NM "minecraft:white_banner"
    NM "minecraft:crossbow"
    NM "minecraft:iron_axe"
    NM "minecraft:golden_sword"
    NM "minecraft:golden_spear"
    NM "minecraft:ice_ball"
; sounds: Lsounds[i]
.set S_PRIMED, 0
.set S_SHOOT, 1
.set S_ZDROWNED, 2
.set S_HZOMBIE, 3
.set S_STRAY, 4
.set S_EGGHIT, 5
.set S_EGGBREAK, 6
.set S_DZOMBIE, 7
.set S_THROW, 8
.set S_DWATER, 9
.set S_CJUMP, 10        ; slime, small slime, magma cube, small magma cube
.set S_CSQUISH, 14
.set S_CATTACK, 18
.set S_CHURT, 20         ; hurt and death of a small slime, then of a small magma cube (even: read as pairs)
.set S_ETELE, 24
.set S_ESTARE, 25
.set S_ESCREAM, 26
.set S_WDRINK, 27
.set S_WTHROW, 28
.set S_PFLAP, 29
.set S_PSWOOP, 30
.set S_HISS, 31
.set S_GUARDLAND, 32     ; ambient, unused, hurt, death of a guardian on land; then hurt, death of a drowned in water
.set S_DRHURT, 36
.set S_XLOADSTART, 38
.set S_XLOADMID, 39
.set S_XLOADEND, 40
.set S_XSHOOT, 41
.set S_ZVCURE, 42
.set S_ZPANGRY, 43
.set S_PGANGRY, 44
.set S_PGRETREAT, 45
.set S_PGCONV, 46
.set S_HGANGRY, 47
.set S_HGRETREAT, 48
.set S_HGATTACK, 49
.set S_ZGANGRY, 50
.set S_ZGATTACK, 51
.set S_HGCONV, 52
.set S_BZGROUND, 53
.set S_BZAIR, 54
.set S_BZINHALE, 55
.set S_BZSHOOT, 56
.set S_BZCHARGE, 57
.set S_BZJUMP, 58
.set S_BZLAND, 59
.set S_BZSLIDE, 60
.set S_BZWHIRL, 61
.set S_BZDEFLECT, 62
.set S_SHOPEN, 63
.set S_SHCLOSE, 64
.set S_SHSHOOT, 65
.set S_SHTELE, 66
.set S_SHSHUT, 67         ; hurt while shut, and the death that goes with it in Lsmall_sounds
.set S_ELDERLAND, 69      ; as S_GUARDLAND, of an elder guardian
.set S_ZFROST, 73         ; a zombie frozen through, a frostbite drowned, its throw
.set S_FZOMBIE, 74
.set S_FTHROW, 75
.set S_COUNT, 76
NAMELIST Lsoundnames
    NM "minecraft:entity.creeper.primed"
    NM "minecraft:entity.skeleton.shoot"
    NM "minecraft:entity.zombie.converted_to_drowned"
    NM "minecraft:entity.husk.converted_to_zombie"
    NM "minecraft:entity.skeleton.converted_to_stray"
    NM "minecraft:entity.zombie.destroy_egg"
    NM "minecraft:entity.turtle.egg_break"
    NM "minecraft:entity.drowned.converted_to_zombie"
    NM "minecraft:entity.drowned.shoot"
    NM "minecraft:entity.drowned.ambient_water"
    NM "minecraft:entity.slime.jump"
    NM "minecraft:entity.slime.jump_small"
    NM "minecraft:entity.magma_cube.jump"
    NM "minecraft:entity.magma_cube.jump"
    NM "minecraft:entity.slime.squish"
    NM "minecraft:entity.slime.squish_small"
    NM "minecraft:entity.magma_cube.squish"
    NM "minecraft:entity.magma_cube.squish_small"
    NM "minecraft:entity.slime.attack"
    NM "minecraft:entity.slime.attack"
    NM "minecraft:entity.slime.hurt_small"
    NM "minecraft:entity.slime.death_small"
    NM "minecraft:entity.magma_cube.hurt_small"
    NM "minecraft:entity.magma_cube.death_small"
    NM "minecraft:entity.enderman.teleport"
    NM "minecraft:entity.enderman.stare"
    NM "minecraft:entity.enderman.scream"
    NM "minecraft:entity.witch.drink"
    NM "minecraft:entity.witch.throw"
    NM "minecraft:entity.phantom.flap"
    NM "minecraft:entity.phantom.swoop"
    NM "minecraft:entity.cat.hiss"
    NM "minecraft:entity.guardian.ambient_land"
    NM "minecraft:entity.guardian.ambient_land"
    NM "minecraft:entity.guardian.hurt_land"
    NM "minecraft:entity.guardian.death_land"
    NM "minecraft:entity.drowned.hurt_water"
    NM "minecraft:entity.drowned.death_water"
    NM "minecraft:item.crossbow.loading_start"
    NM "minecraft:item.crossbow.loading_middle"
    NM "minecraft:item.crossbow.loading_end"
    NM "minecraft:item.crossbow.shoot"
    NM "minecraft:entity.zombie_villager.cure"
    NM "minecraft:entity.zombified_piglin.angry"
    NM "minecraft:entity.piglin.angry"
    NM "minecraft:entity.piglin.retreat"
    NM "minecraft:entity.piglin.converted_to_zombified"
    NM "minecraft:entity.hoglin.angry"
    NM "minecraft:entity.hoglin.retreat"
    NM "minecraft:entity.hoglin.attack"
    NM "minecraft:entity.zoglin.angry"
    NM "minecraft:entity.zoglin.attack"
    NM "minecraft:entity.hoglin.converted_to_zombified"
    NM "minecraft:entity.breeze.idle_ground"
    NM "minecraft:entity.breeze.idle_air"
    NM "minecraft:entity.breeze.inhale"
    NM "minecraft:entity.breeze.shoot"
    NM "minecraft:entity.breeze.charge"
    NM "minecraft:entity.breeze.jump"
    NM "minecraft:entity.breeze.land"
    NM "minecraft:entity.breeze.slide"
    NM "minecraft:entity.breeze.whirl"
    NM "minecraft:entity.breeze.deflect"
    NM "minecraft:entity.shulker.open"
    NM "minecraft:entity.shulker.close"
    NM "minecraft:entity.shulker.shoot"
    NM "minecraft:entity.shulker.teleport"
    NM "minecraft:entity.shulker.hurt_closed"
    NM "minecraft:entity.shulker.death"
    NM "minecraft:entity.elder_guardian.ambient_land"
    NM "minecraft:entity.elder_guardian.ambient_land"
    NM "minecraft:entity.elder_guardian.hurt_land"
    NM "minecraft:entity.elder_guardian.death_land"
    NM "minecraft:entity.zombie.converted_to_frostbite"
    NM "minecraft:entity.frostbite.converted_to_zombie"
    NM "minecraft:entity.frostbite.throw"
; entity types: Lent_ids[i]
.set EI_SMALLFIRE, 0
.set EI_FIREBALL, 1
.set EI_WINDCHARGE, 2
.set EI_BREEZECHARGE, 3
.set EI_BULLET, 4
.set EI_HAPPYGHAST, 5
.set EI_ICEBALL, 6
.set EI_COUNT, 7
NAMELIST Lent_names
    NM "minecraft:small_fireball"
    NM "minecraft:fireball"
    NM "minecraft:wind_charge"
    NM "minecraft:breeze_wind_charge"
    NM "minecraft:shulker_bullet"
    NM "minecraft:happy_ghast"
    NM "minecraft:ice_ball"
; damage types: Ldmg_ids[i]
.set DI_THORNS, 0
.set DI_FIREBALL, 1
.set DI_THROWN, 2
.set DI_HAND, 3           ; the first of the blows a living attacker deals itself
.set DI_HANDS, 7           ; how many they are
.set DI_ARROW, 10
.set DI_TRIDENT, 11
.set DI_BULLET, 12        ; only a shulker's bullet deals it here
.set DI_COUNT, 13
NAMELIST Ldmg_names
    NM "minecraft:thorns"
    NM "minecraft:fireball"
    NM "minecraft:thrown"
    NM "minecraft:player_attack"
    NM "minecraft:mace_smash"
    NM "minecraft:spear"
    NM "minecraft:mob_attack"
    NM "minecraft:mob_attack_no_aggro"
    NM "minecraft:sting"
    NM "minecraft:sonic_boom"
    NM "minecraft:arrow"
    NM "minecraft:trident"
    NM "minecraft:mob_projectile"
; blocks: Lblocks[i], block ids
.set B_POWDER, 0
.set B_EGG, 1
.set B_WATER, 2
.set B_BEDROCK, 3
.set B_HOSTS, 4           ; 7 stones a silverfish can hide in, then the infested ones
.set B_NYLIUM, 18
.set B_HONEY, 19
.set B_DANGER, 20         ; what no breeze lands on, powder snow aside (EntityType.isBlockDangerous)
.set B_DANGERS, 8
.set B_PISTON, 28
.set B_COUNT, 29
NAMELIST Lblocknames
    NM "minecraft:powder_snow"
    NM "minecraft:turtle_egg"
    NM "minecraft:water"
    NM "minecraft:bedrock"
    NM "minecraft:stone"
    NM "minecraft:cobblestone"
    NM "minecraft:stone_bricks"
    NM "minecraft:mossy_stone_bricks"
    NM "minecraft:cracked_stone_bricks"
    NM "minecraft:chiseled_stone_bricks"
    NM "minecraft:deepslate"
    NM "minecraft:infested_stone"
    NM "minecraft:infested_cobblestone"
    NM "minecraft:infested_stone_bricks"
    NM "minecraft:infested_mossy_stone_bricks"
    NM "minecraft:infested_cracked_stone_bricks"
    NM "minecraft:infested_chiseled_stone_bricks"
    NM "minecraft:infested_deepslate"
    NM "minecraft:crimson_nylium"
    NM "minecraft:honey_block"
    NM "minecraft:fire"
    NM "minecraft:soul_fire"
    NM "minecraft:lava"
    NM "minecraft:magma_block"
    NM "minecraft:lava_cauldron"
    NM "minecraft:wither_rose"
    NM "minecraft:sweet_berry_bush"
    NM "minecraft:cactus"
    NM "minecraft:moving_piston"

; mob effects: Leffects[i]
.set X_SLOWNESS, 0
.set X_POISON, 1
.set X_WEAKNESS, 2
.set X_HUNGER, 3
.set X_WITHER, 4
.set X_LEVITATION, 5
.set X_WATERBREATH, 6
.set X_FIRERES, 7
.set X_SPEED, 8
.set X_STRENGTH, 9
.set X_NAUSEA, 10
.set X_JUMPBOOST, 11
.set X_FREEZING, 12
.set X_COUNT, 13
NAMELIST Leffectnames
    NM "minecraft:slowness"
    NM "minecraft:poison"
    NM "minecraft:weakness"
    NM "minecraft:hunger"
    NM "minecraft:wither"
    NM "minecraft:levitation"
    NM "minecraft:water_breathing"
    NM "minecraft:fire_resistance"
    NM "minecraft:speed"
    NM "minecraft:strength"
    NM "minecraft:nausea"
    NM "minecraft:jump_boost"
    NM "minecraft:freezing"

; tags: Ltags[i], a TG index or -1; each name after its registry number (TG_REG)
.set T_LANDS, 0
.set T_NOLAND, 1
.set T_HOLD, 2
.set T_PROJ, 3
.set T_FIRE, 4
.set T_WAKES, 5
.set T_WITCHPROOF, 6
.set T_CURING, 7
.set T_NOSHULKER, 8
.set T_SNOWWALK, 9
.set T_COUNT, 10
NAMELIST Ltagnames
    .quad 0
    NM "minecraft:entities_can_teleport_to"
    .quad 0
    NM "minecraft:enderman_does_not_teleport_to"
    .quad 0
    NM "minecraft:enderman_holdable"
    .quad 5
    NM "minecraft:is_projectile"
    .quad 5
    NM "minecraft:is_fire"
    .quad 5
    NM "minecraft:always_triggers_silverfish"
    .quad 5
    NM "minecraft:witch_resistant_to"
    .quad 0
    NM "minecraft:speeds_up_zombie_villager_curing"
    .quad 0
    NM "minecraft:shulker_does_not_teleport_to"
    .quad 2
    NM "minecraft:powder_snow_walkable_mobs"
; biomes whose villagers are no plains villagers (finalize.rs villager_type_for_biome), and their types
.set BI_COUNT, 29
NAMELIST Lbiomenames
    NM "minecraft:badlands"
    NM "minecraft:desert"
    NM "minecraft:eroded_badlands"
    NM "minecraft:wooded_badlands"
    NM "minecraft:bamboo_jungle"
    NM "minecraft:jungle"
    NM "minecraft:sparse_jungle"
    NM "minecraft:savanna_plateau"
    NM "minecraft:savanna"
    NM "minecraft:windswept_savanna"
    NM "minecraft:deep_frozen_ocean"
    NM "minecraft:frozen_ocean"
    NM "minecraft:frozen_river"
    NM "minecraft:ice_spikes"
    NM "minecraft:snowy_beach"
    NM "minecraft:snowy_taiga"
    NM "minecraft:snowy_plains"
    NM "minecraft:grove"
    NM "minecraft:snowy_slopes"
    NM "minecraft:frozen_peaks"
    NM "minecraft:jagged_peaks"
    NM "minecraft:swamp"
    NM "minecraft:mangrove_swamp"
    NM "minecraft:old_growth_spruce_taiga"
    NM "minecraft:old_growth_pine_taiga"
    NM "minecraft:windswept_gravelly_hills"
    NM "minecraft:windswept_hills"
    NM "minecraft:taiga"
    NM "minecraft:windswept_forest"
Lbiometypes:
    .byte 1, 1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 5, 5, 6, 6, 6, 6, 6, 6
; villager types and professions in registry order (render.rs VILLAGER_TYPES, villager.rs), 0 at the end
NAMELIST Lvtypes
    NM "minecraft:plains"
    NM "minecraft:desert"
    NM "minecraft:jungle"
    NM "minecraft:savanna"
    NM "minecraft:snow"
    NM "minecraft:swamp"
    NM "minecraft:taiga"
    .quad 0
NAMELIST Lvjobs
    NM "minecraft:none"
    NM "minecraft:armorer"
    NM "minecraft:butcher"
    NM "minecraft:cartographer"
    NM "minecraft:cleric"
    NM "minecraft:farmer"
    NM "minecraft:fisherman"
    NM "minecraft:fletcher"
    NM "minecraft:leatherworker"
    NM "minecraft:librarian"
    NM "minecraft:mason"
    NM "minecraft:nitwit"
    NM "minecraft:shepherd"
    NM "minecraft:toolsmith"
    NM "minecraft:weaponsmith"
    .quad 0
.macro TAG w, i
    adrp x9, Ltags@PAGE
    add x9, x9, Ltags@PAGEOFF
    ldr \w, [x9, #(\i) * 4]
.endm

; w = id of item \i, sound \i
.macro ITEMID w, i
    adrp x9, Litems@PAGE
    add x9, x9, Litems@PAGEOFF
    ldr \w, [x9, #(\i) * 4]
.endm
.macro SOUNDID w, i
    adrp x9, Lsounds@PAGE
    add x9, x9, Lsounds@PAGEOFF
    ldr \w, [x9, #(\i) * 4]
.endm

.comm _passive_event_fn,8,3          ; passive.s: fn(EN*, w1 entity event)
.zerofill __DATA,__bss,Litems,I_COUNT*4,3
.zerofill __DATA,__bss,Lsounds,S_COUNT*4,3
.zerofill __DATA,__bss,Lblocks,B_COUNT*4,3
.zerofill __DATA,__bss,Leffects,X_COUNT*4,3
.zerofill __DATA,__bss,Ltags,T_COUNT*4,3
.zerofill __DATA,__bss,Lbiomes,BI_COUNT*4,3
.zerofill __DATA,__bss,Ldmg_mob,4,2
.zerofill __DATA,__bss,Lent_ids,EI_COUNT*4,3
.zerofill __DATA,__bss,Ldmg_ids,DI_COUNT*4,3
.zerofill __DATA,__bss,Ldmg_magic,4,2
.zerofill __DATA,__bss,Lticking,8,3           ; the EN* whose living tick runs
.zerofill __DATA,__bss,Lmoved,24,3            ; f64[3] how far it had moved in the tick before
.zerofill __DATA,__bss,Lcamel,4,2
.zerofill __DATA,__bss,Lent_splash,4,2
.zerofill __DATA,__bss,_gl_guardian_stroll,64,4
.zerofill __DATA,__bss,Lfreezewear,4,2
.zerofill __DATA,__bss,Lrt,SI_COUNT*RT_SIZE,3
.zerofill __DATA,__bss,Lbytype,1024,3          ; species index + 1 by entity type id
.zerofill __DATA,__bss,Lenttypes,8,3           ; ET*
.data
.p2align 3
; fn(SK*, LR* random, s0 special multiplier, w2 provider): enchants a spawned mob's item. Provider 0 is
; mob_spawn_equipment, 1 pillager_spawn_crossbow (mobench.s, ME_*). 0 = the item stays plain.
.globl _hostile_enchant
_hostile_enchant: .quad 0
; fn(LVL*, w1 x, w2 y, w3 z) -> s0: the local difficulty at a block. main.s sets it to _spawn_difficulty once;
; 0 = _hostile_effective with _hostile_inhabited
.globl _hostile_difficulty
_hostile_difficulty: .quad 0
; fn(LVL*, w1 x, w2 y, w3 z) -> w0 biome id or -1, for the type of a zombie villager. 0 = plains, always.
.globl _hostile_biome
_hostile_biome: .quad 0
; fn(EN*) -> w0 1 when it replaced the zombie villager by the villager it was. 0 = the cure never ends.
.globl _hostile_cured
_hostile_cured: .quad 0
; fn(d0, d1, d2): adds to the local player's velocity, when a hoglin throws the player. 0 = it stays put.
.globl _hostile_push
_hostile_push: .quad 0
; ticks players spent in the mob's chunk, for _hostile_effective; whoever knows it writes it
.globl _hostile_inhabited
_hostile_inhabited: .quad 0
; 1 on 31 October (local time), set by _hostile_init
.globl _hostile_halloween
_hostile_halloween: .long 0
.p2align 3
; VT* of the local player, set by main.s; without it nothing can hurt the player
.globl _hostile_vt
_hostile_vt: .quad 0

; fn(EN *shooter, const HA*): spawns the arrow of a bow. 0 = nothing flies.
.globl _hostile_arrow
_hostile_arrow: .quad 0

; fn(LVL*, w1 x, w2 y, w3 z, w4 state) -> w0: the state a block takes from its neighbours there
; (updateFromNeighbourShapes), or -1 when it cannot survive. 0 = the state itself, always.
.globl _hostile_place
_hostile_place: .quad 0
; u32, whoever knows the player's items writes it: 1 = the head item is in #gaze_disguise_equipment
.globl _hostile_gaze
_hostile_gaze: .long 0
; u32, likewise: 1 = the player wears something of #piglin_safe_armor, so piglins leave the player alone
.globl _hostile_gold
_hostile_gold: .long 0
.p2align 3

; ================================================================ init
; _hostile_init(): looks up names and registers every species the pack knows.
FN _hostile_init
    ENTER 64
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ADR x9, Lenttypes
    str x0, [x9]
    ADR x19, Litemnames             ; items
    ADR x20, Litems
    mov w21, #I_COUNT
1:  ldr x0, [x19], #8
    bl _item_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 1b
    ADR x19, Lsoundnames
    ADR x20, Lsounds
    mov w21, #S_COUNT
2:  ldr x0, [x19], #8
    bl _snd_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 2b
    ADR x19, Lblocknames
    ADR x20, Lblocks
    mov w21, #B_COUNT
10: ldr x0, [x19], #8
    bl _blk_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 10b
    ADR x19, Leffectnames
    ADR x20, Leffects
    mov w21, #X_COUNT
12: ldr x0, [x19], #8
    bl _eff_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 12b
    ADR x19, Lbiomenames
    ADR x20, Lbiomes
    mov w21, #BI_COUNT
16: ldr x0, [x19], #8
    bl _biome_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 16b
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    ADR x9, Ldmg_mob
    str w0, [x9]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:indirect_magic"
    bl _reg_find
    ADR x9, Ldmg_magic
    str w0, [x9]
    ADR x19, Lent_names
    ADR x20, Lent_ids
    mov w21, #EI_COUNT
14: ldr x0, [x19], #8
    bl _ent_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 14b
    ADR x19, Ldmg_names
    ADR x20, Ldmg_ids
    mov w21, #DI_COUNT
15: ldr x1, [x19], #8
    CSTR x0, "minecraft:damage_type"
    bl _reg_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 15b
    ADR x19, Ltagnames
    ADR x20, Ltags
    mov w21, #T_COUNT
13: ldp x0, x1, [x19], #16
    bl _tag_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 13b
    ADR x9, _gl_stroll              ; RandomStrollGoal that looks as well: the shared one with LOOK added
    ADR x10, _gl_guardian_stroll
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [x10]
    stp q2, q3, [x10, #32]
    ldr x11, [x10, #GL_FLAGS]
    orr x11, x11, #GF_LOOK
    str x11, [x10, #GL_FLAGS]
    CSTR x0, "minecraft:camel_husk"
    bl _ent_find
    ADR x9, Lcamel
    str w0, [x9]
    CSTR x0, "minecraft:splash_potion"
    bl _ent_find
    ADR x9, Lent_splash
    str w0, [x9]
    mov w0, #1                      ; item tags
    CSTR x1, "minecraft:freeze_immune_wearables"
    bl _tag_find
    ADR x9, Lfreezewear
    str w0, [x9]
    mov w0, #2                      ; entity type tags
    CSTR x1, "minecraft:burn_in_daylight"
    bl _tag_find
    mov w25, w0
    ADR x19, Lspecies
    ADR x20, Lrt
    mov w21, #0
3:  mov w0, #-1
    ldr x9, [x19, #HS_SPEC]         ; not written yet
    cbz x9, 11f
    ldr x0, [x19, #HS_NAME]
    bl _ent_find
11:
    str w0, [x20, #RT_TYPE]
    tbnz w0, #31, 6f                ; not in this version
    mov w22, w0
    ADR x9, Lbytype
    add w10, w21, #1
    strb w10, [x9, w22, uxtw]
    mov w23, #0
4:  add x9, x19, #HS_SND
    ldr x0, [x9, w23, uxtw #3]
    mov w1, #-1
    cbz x0, 5f
    bl _snd_find
    mov w1, w0
5:  add x9, x20, #RT_SND
    str w1, [x9, w23, uxtw #2]
    add w23, w23, #1
    cmp w23, #3
    b.ne 4b
    mov w0, #0
    tbnz w25, #31, 7f
    mov w0, w25
    mov w1, w22
    bl _tag_has
7:  str w0, [x20, #RT_BURNS]
    mov w0, w22
    ADR x1, _hostile_tick
    ADR x2, _hostile_hurt
    ADR x3, _hostile_death
    bl _ent_register
6:  add x19, x19, #HS_SIZE
    add x20, x20, #RT_SIZE
    add w21, w21, #1
    cmp w21, #SI_COUNT
    b.ne 3b
    ADR x19, Ltypelists             ; type lists of the goals
8:  ldp x0, x1, [x19], #16
    cbz x0, 9f
    bl _ai_types
    b 8b
9:  mov x0, #0                      ; SpecialDates.isHalloween
    bl _time
    str x0, [sp]
    mov x0, sp
    bl _localtime
    ldp w9, w10, [x0, #12]          ; tm_mday, tm_mon
    cmp w9, #31
    ccmp w10, #9, #0, eq
    cset w9, eq
    ADR x10, _hostile_halloween
    str w9, [x10]
    LEAVE

; Lspec(EN* x0) -> x9 HS*, x10 RT*; 0 when the type is not ours. Keeps x0-x8.
Lspec:
    ldr w9, [x0, #EN_TYPE]
    ADR x10, Lbytype
    cmp w9, #1024
    b.hs 1f
    ldrb w9, [x10, w9, uxtw]
    cbz w9, 1f
    sub w9, w9, #1
    ADR x10, Lrt
    lsl w11, w9, #5
    add x10, x10, x11
    mov w11, #HS_SIZE
    ADR x12, Lspecies
    umaddl x9, w9, w11, x12
    ret
1:  mov x9, #0
    ret

; Let(EN* x0) -> x9 ET* of its type. Keeps x0-x8.
Let:
    ldr w9, [x0, #EN_TYPE]
    ADR x10, Lenttypes
    ldr x10, [x10]
    lsl w9, w9, #6
    add x9, x10, x9
    ret

; ================================================================ local difficulty
; _hostile_effective(LVL*) -> s0. spawning.rs LocalDifficulty::new, at the level's own clock.
FN _hostile_effective
    ldr w9, [x0, #LVL_DIFFICULTY]
    cbz w9, 5f
    ldr x10, [x0, #LVL_DAYTIME]
    scvtf s0, x10                   ; global = clamp((total - 72000) / 1440000) * 0.25
    FCONST s1, 72000.0
    fsub s0, s0, s1
    FCONST s1, 1440000.0
    fdiv s0, s0, s1
    fmov s2, #1.0
    movi d3, #0
    fmaxnm s0, s0, s3
    fminnm s0, s0, s2
    fmov s4, #0.25
    fmul s0, s0, s4
    ADR x11, _hostile_inhabited     ; local = clamp(inhabited / 3600000) * (hard ? 1 : 0.75)
    ldr x11, [x11]
    scvtf s1, x11
    FCONST s5, 3600000.0
    fdiv s1, s1, s5
    fmaxnm s1, s1, s3
    fminnm s1, s1, s2
    fmov s5, #0.75
    cmp w9, #3
    fcsel s6, s2, s5, eq
    fmul s1, s1, s6
    fmov s6, #1.0                   ; environment attributes: the moon is full where there is none
    ldr w12, [x0, #LVL_DIM]
    cbnz w12, 2f
    mov x12, #24000                 ; moon phase of the day
    sdiv x13, x10, x12
    msub x14, x13, x12, x10
    asr x14, x14, #63
    add x13, x13, x14               ; floor division
    and x13, x13, #7
    adr x12, Lmoon
    ldr s6, [x12, x13, lsl #2]
2:  fmul s6, s6, s4
    fmaxnm s6, s6, s3
    fminnm s6, s6, s0
    fadd s1, s1, s6
    cmp w9, #1
    b.ne 1f
    fmov s6, #0.5
    fmul s1, s1, s6
1:  fadd s0, s5, s0                 ; base * (0.75 + global + local)
    fadd s0, s0, s1
    ucvtf s1, w9
    fmul s0, s1, s0
    ret
5:  movi d0, #0
    ret
.p2align 2
Lmoon: .float 1.0, 0.75, 0.5, 0.25, 0.0, 0.25, 0.5, 0.75

; _hostile_special(LVL*) -> s0. mod-vocab world/types.rs special_multiplier.
FN _hostile_special
    SUB
    bl _hostile_effective
    ldp x29, x30, [sp], #16
; Lspecial(s0 effective) -> s0
Lspecial:
    fmov s1, #2.0
    fmov s2, #4.0
    fcmp s0, s1
    b.mi 1f
    fcmp s0, s2
    b.gt 2f
    fsub s0, s0, s1
    fdiv s0, s0, s1
    ret
1:  movi d0, #0
    ret
2:  fmov s0, #1.0
    ret
; Leffective(EN*) -> s0: the local difficulty at the mob's block
Leffective:
    ADR x9, _hostile_difficulty
    ldr x9, [x9]
    cbnz x9, 1f
    ldr x0, [x0, #EN_LEVEL]
    b _hostile_effective
1:  SUB
    bl Lfeet
    ADR x9, _hostile_difficulty
    ldr x9, [x9]
    blr x9
    RETSUB

; ================================================================ spawn finalisation (finalize.rs)
; _hostile_finalize(EN*, LVL*, w2 reason). A new mob only, not a loaded one.
; Context of every HS_FIN function: x19 EN*, x20 LVL*, x21 level random, w22 reason, x23 HS*,
; x24 the mob's own random, s8 special multiplier, w25 hard. They keep x19-x25 and s8.
FN _hostile_finalize
    ENTER
    mov x19, x0
    mov x20, x1
    mov w22, w2
    add x21, x1, #LVL_RNG
    add x24, x0, #EN_RNG
    bl Lspec
    cbz x9, 9f
    mov x23, x9
    mov x0, x19
    bl Leffective
    bl Lspecial
    fmov s8, s0
    ldr w9, [x20, #LVL_DIFFICULTY]
    cmp w9, #3
    cset w25, eq
    mov x0, x19
    bl Lready
    ldr x9, [x23, #HS_FIN]
    cbz x9, 1f
    blr x9
1:  mov x0, x19
    bl Lapply
9:  LEAVE

; Lready(EN*): first sight of a mob: base attributes, species defaults and its AI. Idempotent.
Lready:
    ldr w9, [x0, #HX_SPEC]
    cbz w9, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Let
    ldp s0, s1, [x9, #ET_ATTACK]    ; attack, follow range
    fcvt d1, s1
    str s0, [x0, #HX_ATTACK]
    str d1, [x0, #HX_FOLLOW]
    ldr s0, [x9, #ET_KBRES]
    fcvt d0, s0
    str d0, [x0, #HX_KBRES]
    str xzr, [x0, #HX_REINF]
    bl Lspec
    cbz x9, 2f
    ADR x11, Lspecies
    sub x11, x9, x11
    mov w12, #HS_SIZE
    udiv w11, w11, w12
    add w12, w11, #1
    str w12, [x0, #HX_SPEC]
    cmp w11, #SI_WITHERSKELETON
    b.ne 5f
    fmov s0, #4.0                   ; its base attack damage, set at every spawn
    str s0, [x0, #HX_ATTACK]
5:  cmp w11, #SI_ZOGLIN
    b.ne 52f
    ldr w12, [x0, #EN_FLAGS]        ; a hoglin's child turned into one
    tbz w12, #7, 52f
    fmov s0, #0.5
    str s0, [x0, #HX_ATTACK]
52: cmp w11, #SI_PIGLIN
    b.ne 51f
    ldr w12, [x0, #HD_FLAGS]        ; its constructor: it picks things up
    orr w12, w12, #HDF_LOOT
    str w12, [x0, #HD_FLAGS]
51: cmp w11, #SI_ELDER              ; its constructor: it never vanishes
    b.ne 54f
    ldr w12, [x0, #EN_FLAGS]
    orr w12, w12, #EF2_PERSIST
    str w12, [x0, #EN_FLAGS]
54: cmp w11, #SI_SHULKER
    b.ne 53f
    mov w12, #16                    ; the plain shell
    str w12, [x0, #HD_A]
53: cmp w11, #SI_ZOMBIEVILLAGER
    b.ne 6f
    ldr w12, [x0, #HD_C]
    cbnz w12, 6f
    str x9, [sp, #24]
    add x0, x19, #EN_RNG            ; the constructor: a random profession, level 1
    mov w1, #15
    bl _lr_bound
    add w0, w0, #1
    mov w12, #1
    str w0, [x19, #HD_C]
    str w12, [x19, #HD_B]
    mov x0, x19
    ldr x9, [sp, #24]
6:  ldr w11, [x0, #HX_SPEC]
    cmp w11, #SI_CREEPER + 1
    b.ne 3f
    mov w12, #-1                    ; DATA_SWELL_DIR starts at -1
    str w12, [x0, #HX_DIR]
    ldr w12, [x0, #HD_FUSE]
    cbnz w12, 3f
    mov w12, #30
    mov w13, #3
    str w12, [x0, #HD_FUSE]
    str w13, [x0, #HD_FUSE + 4]
3:  ldr w12, [x9, #HS_FLAGS]
    tbz w12, #2, 4f
    str x9, [sp, #24]
    mov w1, #1
    bl Lcube_heals
    ldr x9, [sp, #24]
4:  ldr x1, [x9, #HS_SPEC]
    bl _ai_new
    mov x0, x19
    bl Lapply
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lapply(EN*): puts attributes, babyhood and door breaking into the AI state and the box.
Lapply:
    SUB
    bl Lspec
    cbz x9, 9f
    mov x13, x9
    ldr x14, [x0, #EN_AI]
    bl Let
    ldr w15, [x0, #EN_FLAGS]
    ldp s2, s3, [x9, #ET_WIDTH]
    ldr s4, [x9, #ET_EYE]
    ldr s5, [x9, #ET_SPEED]
    fcvt d5, s5
    ldr w10, [x13, #HS_FLAGS]
    tbz w10, #2, 3f
    ldr w10, [x0, #HD_A]            ; a cube: the box times its size, speed 0.2F + 0.1F * size
    scvtf s6, w10
    fmul s2, s2, s6
    fmul s3, s3, s6
    fmul s4, s4, s6
    FCONST s7, 0.1
    fmul s5, s7, s6
    FCONST s7, 0.2
    fadd s5, s7, s5
    fcvt d5, s5
3:  ldr w10, [x0, #HX_SPEC]
    cmp w10, #SI_PHANTOM + 1
    b.ne 31f
    ldr w10, [x0, #HD_A]            ; a phantom: 0.15F more for each size
    scvtf s6, w10
    FCONST s7, 0.15
    fmul s6, s7, s6
    fmov s7, #1.0
    fadd s6, s7, s6
    fmul s2, s2, s6
    fmul s3, s3, s6
    fmul s4, s4, s6
31: tbz w15, #7, 1f                 ; EF2_BABY
    ldp s2, s3, [x13, #HS_BABYW]
    ldr s4, [x13, #HS_BABYE]
    ldr s6, [x13, #HS_BABYSPD]
    fcvt d6, s6
    fmul d6, d5, d6                 ; ADD_MULTIPLIED_BASE
    fadd d5, d5, d6
1:  stp x0, x13, [sp, #-64]!        ; the box, then the attributes
    stp x14, x30, [sp, #16]
    str d5, [sp, #32]
    str s4, [sp, #40]
    ldr d0, [x0, #HX_KBRES]
    fcvt s0, d0
    str s0, [x0, #E_KBRES]
    fmov s0, s2
    fmov s1, s3
    fmov s2, s4
    bl _ent_set_size
    ldp x14, x30, [sp, #16]
    ldr d5, [sp, #32]
    ldr s4, [sp, #40]
    ldp x0, x13, [sp], #64
    ldr w10, [x0, #HX_EFFECT]
    cmp w10, #1
    b.ne 2f
    DCONST d6, 0.20000000298023224  ; speed effect: +0.2F, ADD_MULTIPLIED_TOTAL
    fmov d7, #1.0
    fadd d6, d6, d7
    fmul d5, d5, d6
2:  ldr w10, [x0, #HX_SPEC]
    cmp w10, #SI_ENDERMAN + 1
    b.ne 21f
    ldr w10, [x0, #HD_FLAGS]
    tbz w10, #5, 21f
    DCONST d6, 0.15000000596046448  ; speed_modifier_attacking: +0.15F
    fadd d5, d5, d6
21: ldr w10, [x0, #HX_SPEC]
    cmp w10, #SI_WITCH + 1
    b.ne 22f
    ldr w10, [x0, #HD_FLAGS]
    tbz w10, #14, 22f
    fmov d6, #0.25                  ; drinking: -0.25, and no speed below 0
    fsub d5, d5, d6
    movi d6, #0
    fmaxnm d5, d5, d6
22: ldr w10, [x0, #HX_SPEC]
    cmp w10, #SI_ZOMBIFIEDPIGLIN + 1
    b.ne 23f
    ldr w10, [x0, #HD_FLAGS]
    tbz w10, #5, 23f
    DCONST d6, 0.05                 ; angry: +0.05
    fadd d5, d5, d6
23: cbz x14, 9f
    fmov d0, d5
    mov w1, #0                      ; what /attribute did to the speed
    bl _gc_attr_mob
    fmov d5, d0
    str d5, [x14, #AI_SPEEDATTR]
    str s4, [x14, #AI_EYE]
    ldr d0, [x0, #HX_FOLLOW]
    str d0, [x14, #AI_FOLLOW]
    stp x0, x13, [sp, #-32]!
    str x14, [sp, #16]
    bl _nav_visits                  ; how far a search may go follows from the follow range
    ldr x14, [sp, #16]
    ldp x0, x13, [sp], #32
    ldr w10, [x0, #HD_FLAGS]        ; doors.rs set_can_break_doors: navigation opens doors too
    ldr w11, [x14, #AI_NAVF]
    ldr w12, [x13, #HS_FLAGS]
    tbz w12, #0, 9f
    bic w11, w11, #SPF_OPENDOORS
    tst w10, #HDF_DOORS
    orr w12, w11, #SPF_OPENDOORS
    csel w11, w12, w11, ne
    str w11, [x14, #AI_NAVF]
9:  ldr w10, [x0, #HX_SPEC]
    cmp w10, #SI_SHULKER + 1
    b.ne 91f
    bl Lshu_size                    ; its box and eyes follow the lid
91: RETSUB

; Lgive(w0 item index, x1 offset of the slot in EN): one plain item into x19's slot.
Lgive:
    ADR x9, Litems
    ldr w0, [x9, w0, uxtw #2]
    tbnz w0, #31, 1f
    add x9, x19, x1
    mov w10, #1
    stp w0, w10, [x9, #SK_ITEM]
    stp xzr, xzr, [x9, #SK_DAMAGE]
    str xzr, [x9, #SK_AUX]
1:  ret

; Mob.finalizeSpawn: follow range spawn bonus and left-handedness.
Lfin_mob:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d9, [sp, #16]
    RDOUBLE x21                     ; triangle(0, 0.11485000000000001)
    fmov d9, d0
    RDOUBLE x21
    fsub d0, d9, d0
    DCONST d1, 0.11485000000000001
    fmul d0, d1, d0
    ldr d2, [x19, #HX_FOLLOW]
    fmul d0, d2, d0                 ; ADD_MULTIPLIED_BASE
    fadd d2, d2, d0
    str d2, [x19, #HX_FOLLOW]
    RFLOAT x21
    FCONST s1, 0.05
    fcmp s0, s1
    b.pl 1f
    ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #HDF_LEFT
    str w9, [x19, #HD_FLAGS]
1:  ldr d9, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Mob.populateDefaultEquipmentSlots: sometimes armour of one material, from the head down.
Lfin_armor:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x26, x27, [sp, #16]
    RFLOAT x21
    FCONST s1, 0.15
    fmul s1, s1, s8
    fcmp s0, s1
    b.pl 9f
    RINT x21, 3
    mov w26, w0
    mov w27, #3
1:  RFLOAT x21
    FCONST s1, 0.1087
    fcmp s0, s1
    cinc w26, w26, mi
    subs w27, w27, #1
    b.ne 1b
    mov w27, #0
2:  cbz w27, 3f                     ; each further piece may stop the set
    RFLOAT x21
    FCONST s1, 0.25
    FCONST s2, 0.1
    cmp w25, #0
    fcsel s1, s2, s1, ne
    fcmp s0, s1
    b.mi 9f
3:  mov w1, #EQ_HEAD                ; head, chest, legs, feet
    sub w1, w1, w27, lsl #5
    add x9, x19, x1
    ldr w9, [x9, #SK_COUNT]
    cmp w9, #0
    b.gt 4f
    add w0, w27, w26, lsl #2
    bl Lgive
4:  add w27, w27, #1
    cmp w27, #4
    b.ne 2b
9:  ldp x26, x27, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Mob.populateDefaultEquipmentEnchantments: main hand 0.25, then feet, legs, chest, head 0.5, each
; times the special multiplier. The enchanting itself is _hostile_enchant.
Lfin_enchant:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x26, [sp, #16]
    mov x26, #EQ_MAIN
1:  add x9, x19, x26
    ldr w9, [x9, #SK_COUNT]
    cmp w9, #0
    b.le 2f
    RFLOAT x21
    fmov s1, #0.5
    fmov s2, #0.25
    cmp x26, #EQ_MAIN
    fcsel s1, s2, s1, eq
    fmul s1, s1, s8
    fcmp s0, s1
    b.pl 2f
    ADR x9, _hostile_enchant
    ldr x9, [x9]
    cbz x9, 2f
    add x0, x19, x26
    mov x1, x21
    fmov s0, s8
    mov w2, #0
    blr x9
2:  add x26, x26, #32
    cmp x26, #EQ_OFF
    b.eq 2b                         ; the off hand is never enchanted
    cmp x26, #EQ_HEAD
    b.le 1b
    ldr x26, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; halloween_head: a quarter of the bare-headed undead wear a pumpkin on 31 October.
Lfin_halloween:
    ADR x9, _hostile_halloween
    ldr w9, [x9]
    ldr w10, [x19, #EQ_HEAD + SK_COUNT]
    cbz w9, 1f
    cmp w10, #0
    b.gt 1f
    SUB
    RFLOAT x21
    fmov s1, #0.25
    fcmp s0, s1
    b.pl 2f
    RFLOAT x21
    FCONST s1, 0.1
    fcmp s0, s1
    mov w0, #I_PUMPKIN
    mov w9, #I_LANTERN
    csel w0, w9, w0, mi
    mov x1, #EQ_HEAD
    bl Lgive
    movi d0, #0                     ; and never drops it
    mov w1, #5
    bl Lchance
2:  RETSUB
1:  ret
; Lchance(x19 EN*, w1 slot, s0): Mob.setDropChance (mobgear.s)
Lchance:
    mov x0, x19
    b _gear_set_chance

; w0 = 1 when the next level float is below c * special (special as f32)
.macro ROLLSPECIAL c
    RFLOAT x21
    FCONST s1, \c
    fmul s1, s1, s8
    fcmp s0, s1
    cset w0, mi
.endm
; canPickUpLoot = nextFloat() < 0.55 * special
Lfin_loot:
    SUB
    ROLLSPECIAL 0.55
    ldr w9, [x19, #HD_FLAGS]
    bic w9, w9, #HDF_LOOT
    orr w10, w9, #HDF_LOOT
    cmp w0, #0
    csel w9, w10, w9, ne
    str w9, [x19, #HD_FLAGS]
    RETSUB

; Zombie.finalizeSpawn, without a group: every zombie rolls its own babyhood.
Lfin_zombie:
    SUB
    bl Lfin_mob
    cmp w22, #RSN_CONVERSION
    b.eq 1f
    bl Lfin_loot
1:  RFLOAT x21                      ; ZombieGroupData: baby
    FCONST s1, 0.05
    fcmp s0, s1
    b.pl 2f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    RFLOAT x21                      ; chicken jockey: the draws only, riding is missing
    fcvt d0, s0
    DCONST d1, 0.05
    fcmp d0, d1
    b.mi 2f
    RFLOAT x21
2:  ROLLSPECIAL 0.1                 ; canBreakDoors = nextFloat() < special * 0.1
    ldr w9, [x19, #HD_FLAGS]
    bic w9, w9, #HDF_DOORS
    orr w10, w9, #HDF_DOORS
    cmp w0, #0
    csel w9, w10, w9, ne
    str w9, [x19, #HD_FLAGS]
    cmp w22, #RSN_CONVERSION
    b.eq 4f
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_DROWNED + 1
    b.eq 8f
    cmp w9, #SI_ZOMBIFIEDPIGLIN + 1
    b.eq 82f
    cmp w9, #SI_FROSTBITE + 1
    b.eq 83f
    bl Lfin_armor                   ; Zombie.populateDefaultEquipmentSlots
    RFLOAT x21
    FCONST s1, 0.01
    FCONST s2, 0.05
    cmp w25, #0
    fcsel s1, s2, s1, ne
    fcmp s0, s1
    b.pl 3f
    RINT x21, 6
    mov w9, #I_IRONSHOVEL
    add w0, w0, #I_IRONSWORD
    cmp w0, w9
    csel w0, w0, w9, lo             ; 0 sword, 1 spear, else shovel
    mov x1, #EQ_MAIN
    bl Lgive
3:  bl Lfin_enchant
    b 4f
8:  RFLOAT x21                      ; Drowned.populateDefaultEquipmentSlots
    fcvt d0, s0
    DCONST d1, 0.9
    fcmp d0, d1
    b.le 3b
    RINT x21, 16
    cmp w0, #10
    mov w0, #I_TRIDENT
    mov w9, #I_ROD
    csel w0, w0, w9, lt
    mov x1, #EQ_MAIN
    bl Lgive
    b 3b
82: RINT x21, 20                    ; ZombifiedPiglin.populateDefaultEquipmentSlots
    cmp w0, #0
    mov w0, #I_GOLDSPEAR
    mov w9, #I_GOLDSWORD
    csel w0, w0, w9, eq
    mov x1, #EQ_MAIN
    bl Lgive
    b 3b
83: RFLOAT x21                      ; Frostbite.populateDefaultEquipmentSlots: one in four has the ball it throws
    fmov s1, #0.75
    fcmp s0, s1
    b.le 3b
    mov w0, #I_ICEBALL
    mov x1, #EQ_MAIN
    bl Lgive
    b 3b
4:  bl Lfin_halloween
    ; falls into Zombie.handleAttributes, from the zombie's own random
    stp d9, d10, [sp, #-32]!
    str d11, [sp, #16]
    movi d9, #0                     ; a zombified piglin calls nobody
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_ZOMBIFIEDPIGLIN + 1
    b.eq 41f
    RDOUBLE x24                     ; reinforcements = nextDouble * 0.1F
    FCONST s1, 0.1
    fcvt d1, s1
    fmul d9, d0, d1
41: RDOUBLE x24                     ; knockback resistance + nextDouble * 0.05F
    FCONST s1, 0.05
    fcvt d1, s1
    fmul d0, d0, d1
    ldr d1, [x19, #HX_KBRES]
    fadd d1, d1, d0
    str d1, [x19, #HX_KBRES]
    RDOUBLE x24                     ; follow = nextDouble * 1.5 * special, used above 1
    fmov d1, #1.5
    fmul d0, d0, d1
    fcvt d1, s8
    fmul d10, d0, d1
    fmov d1, #1.0
    fcmp d10, d1
    b.le 5f
    ldr d0, [x19, #HX_FOLLOW]
    fadd d1, d1, d10
    fmul d0, d0, d1
    str d0, [x19, #HX_FOLLOW]
5:  RFLOAT x24                      ; leader zombie: nextFloat < special * 0.05
    FCONST s1, 0.05
    fmul s1, s8, s1
    fcmp s0, s1
    b.pl 6f
    RDOUBLE x24
    fmov d1, #0.25
    fmul d0, d0, d1
    fmov d1, #0.5
    fadd d11, d0, d1
    RDOUBLE x24
    fmov d1, #3.0
    fmul d0, d0, d1
    fmov d1, #1.0
    fadd d0, d0, d1                 ; health bonus 1..4, ADD_MULTIPLIED_TOTAL
    fadd d9, d9, d11
    fadd d0, d0, d1
    ldr s1, [x19, #EN_MAXHP]
    fcvt d1, s1
    fmul d0, d1, d0
    fcvt s0, d0
    str s0, [x19, #EN_MAXHP]
    cmp w22, #RSN_CONVERSION
    b.eq 7f
    str s0, [x19, #EN_HEALTH]
7:  ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #HDF_DOORS
    str w9, [x19, #HD_FLAGS]
6:  str d9, [x19, #HX_REINF]
    ldr d11, [sp, #16]
    ldp d9, d10, [sp], #32
    RETSUB

; AbstractSkeleton.finalizeSpawn: mob, armour and bow, enchantments, loot, pumpkin.
Lfin_skeleton:
    SUB
    bl Lfin_mob
    bl Lfin_armor
    mov w0, #I_BOW
    mov x1, #EQ_MAIN
    bl Lgive
    bl Lfin_enchant
    bl Lfin_loot
    bl Lfin_halloween
    RETSUB

; WitherSkeleton: a stone sword, no armour, never enchanted, attack damage 4
Lfin_wither:
    SUB
    bl Lfin_mob
    mov w0, #I_STONESWORD
    mov x1, #EQ_MAIN
    bl Lgive
    bl Lfin_loot
    bl Lfin_halloween
    fmov s0, #4.0
    str s0, [x19, #HX_ATTACK]
    RETSUB

; Husk.finalizeSpawn: the zombie's, the loot roll again, and where a camel husk would fit, a spear one
; time in ten. The camel husk and its parched rider are missing.
Lfin_husk:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    bl Lfin_zombie
    cmp w22, #RSN_CONVERSION
    b.eq 1f
    bl Lfin_loot
1:  cbnz w22, 9f                    ; natural only
    ADR x9, Lcamel
    ldr w10, [x9]
    tbnz w10, #31, 9f
    ADR x9, Lenttypes
    ldr x9, [x9]
    lsl w10, w10, #6
    add x9, x9, x10
    ldp s0, s1, [x9, #ET_WIDTH]
    fmov s2, #0.5
    fmul s0, s0, s2
    fcvt d0, s0                     ; half width
    fcvt d1, s1
    ldp d2, d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS + 16]
    frintm d2, d2
    frintm d3, d3
    frintm d4, d4
    fmov d5, #0.5
    fadd d2, d2, d5
    fadd d4, d4, d5
    fsub d6, d2, d0
    fsub d7, d4, d0
    stp d6, d3, [sp, #16]
    fadd d6, d2, d0
    stp d7, d6, [sp, #32]
    fadd d6, d3, d1
    fadd d7, d4, d0
    stp d6, d7, [sp, #48]
    mov x0, x20
    add x1, sp, #16
    bl Lbox_free
    cbz w0, 9f
    RFLOAT x21
    FCONST s1, 0.1
    fcmp s0, s1
    b.pl 9f
    mov w0, #I_IRONSPEAR
    mov x1, #EQ_MAIN
    bl Lgive
9:  ldp x29, x30, [sp], #80
    ret

; Drowned.finalizeSpawn: the zombie's, then sometimes a shell. The nautilus of a trident jockey is
; missing; its draw is made.
Lfin_drowned:
    SUB
    bl Lfin_zombie
    ldr w9, [x19, #EQ_OFF + SK_COUNT]
    cmp w9, #0
    b.gt 1f
    RFLOAT x21
    FCONST s1, 0.03
    fcmp s0, s1
    b.pl 1f
    mov w0, #I_SHELL
    mov x1, #EQ_OFF
    bl Lgive
    fmov s0, #2.0                   ; it always drops, whoever killed it
    mov w1, #1
    bl Lchance
1:  cmp w22, #RSN_STRUCTURE
    ccmp w22, #RSN_NATURAL, #4, ne
    b.ne 2f
    bl Ltrident
    cbz w0, 2f
    RFLOAT x21
2:  RETSUB
; Ltrident: w0 = 1 when x19 holds a trident
Ltrident:
    ITEMID w9, I_TRIDENT
    ldr w10, [x19, #EQ_MAIN]
    ldr w11, [x19, #EQ_MAIN + SK_COUNT]
    cmp w11, #0
    ccmp w9, w10, #0, gt
    cset w0, eq
    ret

; Spider.finalizeSpawn: on hard sometimes a permanent effect. The skeleton rider is missing: its
; 1 in 100 draw is made, the rider's own draws are not.
Lfin_spider:
    SUB
    bl Lfin_mob
    RINT x21, 100
    cbz w25, 9f
    ROLLSPECIAL 0.1
    cbz w0, 9f
    RINT x21, 5                     ; spawning.rs spider_random_effect: 0, 1 speed ...
    cmp w0, #1
    csinc w0, w0, wzr, hi           ; 0, 1 -> 1; 2, 3, 4 stay
    str w0, [x19, #HX_EFFECT]
    cmp w0, #2
    b.lo 9f
    b.eq 2f
    cmp w0, #4
    b.ne 9f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_INVISIBLE
    str w9, [x19, #EN_FLAGS]
    b 9f
2:  ldr s0, [x19, #HX_ATTACK]       ; strength: +3
    fmov s1, #3.0
    fadd s0, s0, s1
    str s0, [x19, #HX_ATTACK]
9:  RETSUB

; ================================================================ shared per-tick rules
; Lvoice(EN* x0, w1 sound id or -1): Mob.playSound with getVoicePitch. Two draws of its own random.
Lvoice:
    tbz w1, #31, 1f
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d9, [sp, #32]
    mov x19, x0
    mov w20, w1
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s9, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fsub s0, s9, s0
    FCONST s1, 0.2
    fmul s0, s0, s1
    fmov s1, #1.0
    ldr w9, [x19, #EN_FLAGS]
    fmov s2, #1.5
    fmov s3, #2.0
    ldr w10, [x19, #HX_SPEC]
    cmp w10, #SI_ZOMBIEVILLAGER + 1
    fcsel s2, s3, s2, eq
    tst w9, #EF2_BABY
    fcsel s1, s2, s1, ne
    fadd s4, s0, s1
    fmov s3, #1.0                   ; ai.rs sound_volume
    cmp w10, #SI_GHAST + 1
    fmov s2, #5.0
    fcsel s3, s2, s3, eq
    sub w10, w10, #SI_SLIME + 1
    cmp w10, #1
    b.hi 2f
    ldr w9, [x19, #HD_A]
    cmp w9, #1
    csinc w9, w9, wzr, gt
    scvtf s2, w9
    FCONST s3, 0.4
    fmul s3, s3, s2
2:  mov w1, w20
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
    ldr d9, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lsound(EN* x0, w1 sound index, s3 volume, s4 pitch): Entity.playSound at its feet
Lsound:
    ADR x9, Lsounds
    ldr w1, [x9, w1, uxtw #2]
    tbnz w1, #31, 1f
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    ldr x0, [x0, #EN_LEVEL]
    b _lvl_sound
1:  ret

; Lambient(EN*): Mob.baseTick's ambient sound. One draw per tick.
Lambient:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    add x0, x19, #EN_RNG
    mov w1, #1000
    bl _lr_bound
    ldr w9, [x19, #HX_AMB]
    add w10, w9, #1
    str w10, [x19, #HX_AMB]
    cmp w0, w9
    b.ge 1f
    mov x0, x19
    bl Lspec
    cbz x9, 1f
    ldr w11, [x9, #HS_INTERVAL]
    neg w11, w11
    str w11, [x19, #HX_AMB]
    bl Lambient_play
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _hostile_has_young(w0 entity type) -> w0 1 when the kind can be a baby (species.rs can_be_a_baby)
FN _hostile_has_young
    cmp w0, #1024
    b.hs 1f
    ADR x9, Lbytype
    ldrb w9, [x9, w0, uxtw]
    cbz w9, 1f
    sub w9, w9, #1
    MOV32 w10, (1<<SI_ZOMBIE)|(1<<SI_HUSK)|(1<<SI_DROWNED)|(1<<SI_ZOMBIEVILLAGER)|(1<<SI_ZOMBIFIEDPIGLIN)|(1<<SI_PIGLIN)|(1<<SI_HOGLIN)|(1<<SI_ZOGLIN)|(1<<SI_FROSTBITE)
    lsr x10, x10, x9
    and w0, w10, #1
    ret
1:  mov w0, #0
    ret
; _hostile_egg_baby(EN *child, EN *parent): a new mob of such a kind becomes a baby, without finalizeSpawn. A zombie's
; may pick things up: a draw of the parent's random (finalize.rs spawn_egg_offspring, zombie_egg_pick_up_loot)
FN _hostile_egg_baby
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d8, [sp, #32]
    mov x19, x0
    mov x20, x1
    bl Lready
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_HOGLIN + 1
    b.ne 1f
    ldr x9, [x19, #EN_AI]
    cbz x9, 11f
    mov w10, #-24000
    str w10, [x9, #AI_GROWTH]
11: mov x0, x19
    bl Lhg_attack
    b 2f
1:  cmp w9, #SI_ZOGLIN + 1
    b.eq 11b
    cmp w9, #SI_PIGLIN + 1
    b.eq 2f
    mov x0, x19
    bl Leffective
    bl Lspecial
    fmov s8, s0
    add x0, x20, #EN_RNG
    bl _lr_float
    FCONST s1, 0.55
    fmul s1, s1, s8
    fcmp s0, s1
    b.pl 2f
    ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #HDF_LOOT
    str w9, [x19, #HD_FLAGS]
2:  mov x0, x19
    bl Lapply
    ldr d8, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _hostile_ambient(EN*): Mob.playAmbientSound, for a mob that was just put into the world. Another module's stays silent.
FN _hostile_ambient
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lready
    mov x0, x19
    bl Lspec
    cbz x9, 1f
    bl Lambient_play
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lambient_play(x19 EN*, x10 from Lspec): getAmbientSound of its kind, played
Lambient_play:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w1, [x10, #RT_SND]
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_DROWNED + 1
    b.ne 21f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #4, 2f
    SOUNDID w1, S_DWATER
    b 2f
21: cmp w9, #SI_GUARDIAN + 1
    b.ne 22f
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #4, 2f
    SOUNDID w1, S_GUARDLAND
    b 2f
22: cmp w9, #SI_ELDER + 1
    b.ne 221f
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #4, 2f
    SOUNDID w1, S_ELDERLAND
    b 2f
221: cmp w9, #SI_ENDERMAN + 1
    b.ne 23f
    ldr x9, [x19, #EN_TARGET]
    cbz x9, 2f
    SOUNDID w1, S_ESCREAM
    b 2f
23: cmp w9, #SI_ZOMBIFIEDPIGLIN + 1
    b.ne 24f
    ldr x9, [x19, #EN_TARGET]
    cbz x9, 2f
    SOUNDID w1, S_ZPANGRY
    b 2f
24: cmp w9, #SI_ZOGLIN + 1
    b.ne 25f
    ldr x9, [x19, #EN_TARGET]
    cbz x9, 2f
    SOUNDID w1, S_ZGANGRY
    b 2f
25: cmp w9, #SI_BREEZE + 1
    b.ne 26f
    ldr w9, [x19, #EN_FLAGS]        ; Breeze.playAmbientSound: never while it fights on the ground, no pitch drawn
    mov w1, #S_BZAIR
    tbz w9, #1, 251f                ; EF2_GROUND
    ldr x9, [x19, #EN_TARGET]
    cbnz x9, 252f
    mov w1, #S_BZGROUND
251: mov x0, x19
    fmov s3, #1.0
    fmov s4, #1.0
    bl Lsound
252: ldp x29, x30, [sp], #16
    ret
26: cmp w9, #SI_SHULKER + 1
    b.ne 27f
    ldr w9, [x19, #HD_C]            ; Shulker.playAmbientSound: not while it is shut
    cbz w9, 252b
    b 2f
27: cmp w9, #SI_PIGLIN + 1
    ccmp w9, #SI_HOGLIN + 1, #4, ne
    b.ne 2f
    bl Lpg_sound
2:  mov x0, x19
    bl Lvoice
    ldp x29, x30, [sp], #16
    ret

; Lfeet(EN* x0) -> w1, w2, w3 block of its feet, x0 LVL*. Keeps x19 up.
Lfeet:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x0, [x0, #EN_LEVEL]
    ret
; Leye(EN* x0) -> the same for the block of its eyes, d3 = eye y
Leye:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    ldr x9, [x0, #EN_AI]
    movi d3, #0
    cbz x9, 1f
    ldr s3, [x9, #AI_EYE]
    fcvt d3, s3
1:  fadd d3, d1, d3
    fcvtms w1, d0
    fcvtms w2, d3
    fcvtms w3, d2
    ldr x0, [x0, #EN_LEVEL]
    ret

; _hostile_brightness(EN*) -> s0: getLightLevelDependentMagicValue at the eyes (hostile.rs mob_brightness)
FN _hostile_brightness
    SUB
    bl Leye
    bl _ai_brightness
    RETSUB

; Lin_powder(EN*) -> w0 1 in powder snow: its box touched some in its last move (E_PF bit 14), or its feet are in it
Lin_powder:
    ldr w9, [x0, #E_PF]
    tbz w9, #14, 1f
    mov w0, #1
    ret
1:  SUB
    bl Lfeet
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, Lblocks
    ldr w10, [x10, #B_POWDER*4]
    cmp w9, w10
    cset w0, eq
    RETSUB

; Leye_water(EN*) -> w0 1 when its eyes are under water: isEyeInFluid(WATER)
Leye_water:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    bl Leye
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    scvtf d4, w2
    fsub d3, d3, d4
    fmov x9, d3
    str x9, [sp, #-16]!
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cmp w9, #1
    mov w0, #0
    b.ne 9f
    mov x0, x19                     ; the same fluid above: a full block
    mov w1, w20
    add w2, w21, #1
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cmp w9, #1
    mov w0, #1
    b.eq 9f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLEVEL]       ; amount / 9
    and w9, w9, #15
    scvtf s0, w9
    fmov s1, #9.0
    fdiv s0, s0, s1
    fcvt d0, s0
    ldr d1, [sp]
    fcmp d1, d0
    cset w0, mi
9:  add sp, sp, #16
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lwet(EN*) -> w0 1 in water, rain or powder snow. Rain ignores the biome.
Lwet:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #EN_FLAGS]
    mov w0, #1
    tbnz w9, #4, 9f
    mov x0, x19
    bl Lin_powder
    cbnz w0, 9f
    ldr x9, [x19, #EN_LEVEL]
    ldr s0, [x9, #LVL_RAIN]
    FCONST s1, 0.2
    fcmp s0, s1
    mov w0, #0
    b.le 9f
    mov x0, x19
    bl Leye
    bl _ai_sky
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lburn(EN*): Mob.burnUndead (ai.rs burn_undead, sun_burn_tick). A helmet wears instead.
Lburn:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d9, [sp, #32]
    mov x19, x0
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 9f
    bl Lspec
    cbz x9, 9f
    ldr w9, [x10, #RT_BURNS]
    cbz w9, 9f
    ldr x20, [x19, #EN_LEVEL]
    ldr w9, [x20, #LVL_DIM]
    cbnz w9, 9f
    ldr x9, [x20, #LVL_DAYTIME]     ; monsters_burn: false from 12542 to 23459
    mov x10, #24000
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    add x11, x9, x10
    cmp x9, #0
    csel x9, x11, x9, lt
    mov w10, #12542
    sub x9, x9, x10
    mov w10, #23460 - 12542
    cmp x9, x10
    b.lo 9f
    mov x0, x19
    bl _hostile_brightness
    fmov s9, s0
    fmov s1, #0.5
    fcmp s0, s1
    b.le 9f
    b.vs 9f
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #30.0
    fmul s0, s0, s1
    FCONST s1, 0.4
    fsub s1, s9, s1
    fmov s2, #2.0
    fmul s1, s1, s2
    fcmp s0, s1
    b.ge 9f
    mov x0, x19
    bl Lwet
    cbnz w0, 9f
    mov x0, x19
    bl Leye
    bl _lvl_light
    ldr w9, [x20, #LVL_FLAGS]
    tbz w9, #0, 9f
    lsr w0, w0, #4
    cmp w0, #15
    b.ne 9f
    ldr w0, [x19, #EQ_HEAD]
    ldr w9, [x19, #EQ_HEAD + 4]
    cmp w9, #0
    b.gt 1f
    ldr w9, [x19, #EN_FIRE]         ; igniteForTicks(160)
    mov w10, #160
    cmp w9, w10
    csel w9, w9, w10, gt
    str w9, [x19, #EN_FIRE]
    b 9f
1:  bl _item_rec
    ldr w20, [x0, #IT_MAXDMG]
    cbz w20, 9f                     ; a pumpkin never wears out
    add x0, x19, #EN_RNG
    mov w1, #2
    bl _lr_bound
    ldr w9, [x19, #EQ_HEAD + SK_DAMAGE]
    add w9, w9, w0
    str w9, [x19, #EQ_HEAD + SK_DAMAGE]
    cmp w9, w20
    b.lt 9f
    ldr x0, [x19, #EQ_HEAD + SK_COMP]
    bl _item_comp_release
    stp xzr, xzr, [x19, #EQ_HEAD]
    stp xzr, xzr, [x19, #EQ_HEAD + 16]
9:  ldr d9, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _hostile_keeps(EN*) -> w9: for checkDespawn (spawn.s): 1 an enderman that carries a block (requiresCustomPersistence),
; 2 a zombie villager being cured or with experience (removeWhenFarAway is false), 0 neither. Changes x9 and x10 only
FN _hostile_keeps
    ldr w9, [x0, #EN_TYPE]
    cmp w9, #1024
    b.hs 3f
    ADR x10, Lbytype
    ldrb w10, [x10, x9]
    cmp w10, #SI_ENDERMAN + 1
    ccmp w10, #SI_ZOMBIEVILLAGER + 1, #4, ne
    b.ne 3f
    ldr w9, [x0, #HD_A]             ; the block, the ticks of the cure
    cmp w10, #SI_ENDERMAN + 1
    b.ne 1f
    cmp w9, #0
    cset w9, ne
    ret
1:  cbnz w9, 2f
    stp x29, x30, [sp, #-128]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x11, [sp, #32]
    stp x12, x14, [sp, #48]
    str x15, [sp, #64]
    str d3, [sp, #72]
    CSTR x1, "Xp"
    add x2, sp, #80                 ; NV
    bl _entsave_nbt
    cbz w0, 4f
    add x0, sp, #80
    bl _nbtr_num
    fcmp d0, #0.0
    cset w0, ne
4:  lsl w9, w0, #1
    ldp x0, x1, [sp, #16]
    ldp x2, x11, [sp, #32]
    ldp x12, x14, [sp, #48]
    ldr x15, [sp, #64]
    ldr d3, [sp, #72]
    ldp x29, x30, [sp], #128
    ret
2:  mov w9, #2
    ret
3:  mov w9, #0
    ret

; ================================================================ the tick
; Lidle(EN*): what a living one does between its base tick and the rest: the end of Mob.baseTick, its kind's own aiStep,
; what it charges with, and Monster.updateNoActionTime. entity.s calls it (_ent_ambient_fn)
Lidle:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lambient
    bl Lspec_x19
    cbz x9, 1f
    ldr x9, [x9, #HS_STEP]
    cbz x9, 1f
    mov x0, x19
    blr x9
1:  mov x0, x19                     ; stabs before it moves on
    ADR x1, Lmoved
    bl _spear_mob_tick
    mov x0, x19                     ; + 2 in bright light
    bl _hostile_brightness
    fmov s1, #0.5
    fcmp s0, s1
    b.le 2f
    ldr w9, [x19, #EN_NOACTION]
    add w9, w9, #2
    str w9, [x19, #EN_NOACTION]
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _hostile_tick(EN*): what entity.s calls for every hostile mob it simulates.
FN _hostile_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl Lready
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 5f                  ; dying: only the shared tick
    mov x0, x19
    bl Lspec
    cbz x9, 5f
    mov x20, x9
    ldr x9, [x20, #HS_PRE]
    cbz x9, 2f
    mov x0, x19
    blr x9
    cbnz w0, 9f
2:  ldr d0, [x19, #EN_FALL]
    str d0, [x19, #HX_FALL]
    ldp d0, d1, [x19, #EN_POS]          ; its last move: the shared tick starts a new one
    ldr d2, [x19, #EN_POS + 16]
    ldp d3, d4, [x19, #EN_PREV]
    ldr d5, [x19, #EN_PREV + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    ADR x9, Lmoved
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ADR x9, _ent_ambient_fn
    ADR x10, Lidle
    str x10, [x9]
    ADR x9, Lticking
    str x19, [x9]
    mov x0, x19
    mov w1, #0
    bl _ent_living_tick
    ADR x9, Lticking
    str xzr, [x9]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    tbnz w9, #15, 9f
    mov x0, x19
    bl Lburn
    ldr x9, [x20, #HS_POST]
    cbz x9, 9f
    mov x0, x19
    blr x9
    b 9f
5:  mov x0, x19
    mov w1, #0
    bl _ent_living_tick
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #15, 9f                 ; the dead body is gone: cubes split
    ldr w9, [x19, #EN_DEATHTIME]
    cmp w9, #20
    b.lt 9f
    bl Lspec_x19
    cbz x9, 9f
    ldr w9, [x9, #HS_FLAGS]
    tbz w9, #2, 9f
    mov x0, x19
    bl Lcube_split
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _hostile_shield(EN*, w1 ticks): Entity.setInvulnerableTime: nothing hurts it for so long. Not for creepers. Leaf
FN _hostile_shield
    ldr w9, [x0, #EN_AGE]
    add w9, w9, w1
    str w9, [x0, #HX_SHIELD]
    ret
; _hostile_shielded(EN*) -> w0 1 while that time runs. For any entity. Leaf, x9-x13
FN _hostile_shielded
    mov x13, x30
    bl Lspec
    mov x30, x13
    mov w1, #0
    cbz x9, 1f                      ; not a hostile mob: the field means something else
    ldr w9, [x0, #HX_SPEC]
    cbz w9, 1f
    cmp w9, #SI_CREEPER + 1
    b.eq 1f
    ldr w9, [x0, #HX_SHIELD]
    ldr w10, [x0, #EN_AGE]
    cmp w10, w9
    cset w1, lt
1:  mov w0, w1
    ret
; _hostile_attack(EN*) -> s0 the attack damage of a hostile mob without its weapon. Leaf
FN _hostile_attack
    ldr s0, [x0, #HX_ATTACK]
    ret
; Lshielded(x19 EN*, w20 damage type, x21 attacker) -> w0 1: that time still runs, and this neither bypasses
; invulnerability nor comes from a player in creative mode. Leaf
Lshielded:
    mov w0, #0
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_CREEPER + 1
    b.eq 1f
    ldr w9, [x19, #HX_SHIELD]
    ldr w10, [x19, #EN_AGE]
    cmp w10, w9
    b.ge 1f
    ADR x9, _ent_g
    ldr x9, [x9, #G_DMG]
    ldr w9, [x9, w20, uxtw #2]
    tst w9, #DB_NOINVUL
    b.ne 1f
    mov w0, #1
    cmp x21, #1
    b.ne 1f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tst w9, #TIF_CREATIVE
    cset w0, eq
1:  ret

; _hostile_hurt(EN*, w1 damage type, s0 amount, x2 attacker who) -> w0 1 when it took damage. entity.s
; calls it in place of _ent_living_hurt, which plays the hurt or death sound.
FN _hostile_hurt
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov w20, w1
    mov x21, x2
    str d0, [sp, #-16]!
    bl Lready
    bl Lshielded
    cbz w0, 14f
    add sp, sp, #16
    mov w22, #0
    b 9f
14: ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_BREEZE + 1          ; Breeze.isInvulnerableTo: itself and other breezes
    b.ne 1f
    cmp x21, #1
    b.ls 1f
    ldr w9, [x21, #EN_TYPE]
    ldr w10, [x19, #EN_TYPE]
    cmp w9, w10
    b.ne 1f
    add sp, sp, #16
    mov w22, #0
    b 9f
1:  ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_SHULKER + 1
    b.ne 13f
    ldr w9, [x19, #HD_C]            ; Shulker.hurtServer: arrows and tridents bounce off a shut shell
    cbnz w9, 13f
    ADR x9, Ldmg_ids + DI_ARROW * 4
    ldp w9, w10, [x9]
    cmp w9, w20
    ccmp w10, w20, #4, ne
    b.ne 13f
    add sp, sp, #16
    mov w22, #0
    b 9f
13: ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_ENDERMAN + 1
    b.ne 2f
    TAG w0, T_PROJ                  ; Enderman.hurtServer: it is gone before a projectile hits
    mov w1, w20
    bl _tag_has
    cbz w0, 2f
    add sp, sp, #16
    mov w22, #0
    ldr x9, [x19, #EN_AI]
    cbz x9, 9f
    mov w10, #64
    str w10, [x9, #EM_TRIES]
    b 9f
2:  ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_WITCH + 1
    b.ne 4f
    ldr s0, [sp]                    ; Witch.getDamageAfterMagicAbsorb: nothing from itself, 15% of magic
    movi d1, #0
    cmp x21, x19
    b.eq 41f
    TAG w0, T_WITCHPROOF
    mov w1, w20
    bl _tag_has
    cbz w0, 4f
    ldr s0, [sp]
    FCONST s1, 0.15
41: fmul s0, s0, s1
    str s0, [sp]
4:  ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_GUARDIAN + 1
    ccmp w9, #SI_ELDER + 1, #4, ne
    b.ne 42f
    bl Lgu_spikes
42: ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_GHAST + 1
    b.ne 43f
    ADR x9, Ldmg_ids                ; Ghast.hurtServer: a fireball a player sent back deals 1000. It is no
    ldr w10, [x9, #DI_FIREBALL * 4] ; fire for the immunity test, so it goes on as something thrown.
    cmp w10, w20
    ccmp x21, #1, #0, eq
    b.ne 43f
    ldr w20, [x9, #DI_THROWN * 4]
    mov w10, #1000
    scvtf s0, w10
    str s0, [sp]
    ldr w10, [x19, #HD_FLAGS]
    orr w10, w10, #HDF_REFLECTED
    str w10, [x19, #HD_FLAGS]
43: mov x0, x19
    bl Lsmall_sounds
    ldr d0, [sp], #16
    stp x9, x10, [sp, #-16]!
    mov x0, x19
    mov w1, w20
    mov x2, x21
    ldr w22, [x19, #EN_HURTTIME]    ; a mark: a hit outside the cooldown writes its own time over it
    mov w9, #-1
    str w9, [x19, #EN_HURTTIME]
    bl _ent_living_hurt
    ldp x9, x10, [sp], #16
    cbz x9, 1f
    str x10, [x9]
1:  ldr w9, [x19, #EN_HURTTIME]
    cmn w9, #1
    b.ne 11f
    str w22, [x19, #EN_HURTTIME]
    mov w22, w0
    b 12f
11: mov w22, w0
    ldr s0, [x19, #EN_HEALTH]       ; Mob.playHurtSound: the wait for the ambient sound starts again
    fcmp s0, #0.0
    b.ls 12f
    bl Lspec_x19
    cbz x9, 12f
    ldr w9, [x9, #HS_INTERVAL]
    neg w9, w9
    str w9, [x19, #HX_AMB]
12:
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_ENDERMAN + 1
    b.ne 3f
    mov x0, x19
    mov w1, w20
    mov x2, x21
    bl Lem_hurt
3:  cbz w22, 9f
    str wzr, [x19, #EN_NOACTION]
    bl Lspec_x19
    cbz x9, 9f
    ldr x9, [x9, #HS_HURT]
    cbz x9, 9f
    mov x0, x19
    mov w1, w20
    mov x2, x21
    blr x9
9:  mov w0, w22
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; Lem_hurt(EN*, w1 damage type, x2 attacker): Enderman.hurtServer after the damage, counted or not: without
; an attacker it teleports 9 times in 10; at once when its own tick hurts it, else in its next tick
Lem_hurt:
    cbnz x2, 9f
    ADR x9, Ldmg_magic
    ldr w9, [x9]
    cmp w1, w9
    b.eq 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    RINT_OWN 10
    ldr x9, [x19, #EN_AI]
    cbz w0, 1f
    cbz x9, 1f
    mov w10, #1
    str w10, [x9, #EM_TRIES]
    ADR x9, Lticking
    ldr x9, [x9]
    cmp x9, x19
    b.ne 1f
    mov x0, x19
    bl Lem_pending
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret
; Lsmall_sounds(EN*) -> x9 where its type's hurt and death sounds stand in _ent_g and x10 what stood
; there, now the small ones; x9 0 when it is no cube of size 1 (ai.rs: hurt_small, death_small)
Lsmall_sounds:
    ldr w11, [x0, #HX_SPEC]
    ldr w12, [x0, #HD_A]
    ldr w13, [x0, #EN_FLAGS]
    mov x9, #0
    ADR x14, Lsounds + S_CHURT * 4
    cmp w11, #SI_SLIME + 1
    b.eq 2f
    add x14, x14, #8
    cmp w11, #SI_MAGMACUBE + 1
    b.eq 2f
    ADR x14, Lsounds + (S_GUARDLAND + 2) * 4
    cmp w11, #SI_GUARDIAN + 1
    b.eq 3f
    ADR x14, Lsounds + (S_ELDERLAND + 2) * 4
    cmp w11, #SI_ELDER + 1
    b.eq 3f
    ldr w10, [x0, #HD_C]
    ADR x14, Lsounds + S_SHSHUT * 4
    cmp w11, #SI_SHULKER + 1
    ccmp w10, #0, #0, eq
    b.eq 4f                         ; a shut shell
    ADR x14, Lsounds + S_DRHURT * 4
    cmp w11, #SI_DROWNED + 1
    b.ne 1f
    tbz w13, #4, 1f                 ; EF2_INWATER
    b 4f
2:  cmp w12, #1
    b.gt 1f
    b 4f
3:  tbnz w13, #4, 1f
4:  ADR x9, _ent_g
    ldr x9, [x9, #G_TSND]
    cbz x9, 1f
    ldr w12, [x0, #EN_TYPE]
    add x9, x9, x12, lsl #3
    ldr x10, [x9]
    ldr x12, [x14]
    str x12, [x9]
1:  ret
; Lspec of x19
Lspec_x19:
    mov x0, x19
    b Lspec

; _hostile_death(EN*, w1 damage type, x2 attacker): runs once when health reaches 0
FN _hostile_death
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _ai_free                     ; no goals any more; the falling body stays
    str xzr, [x19, #EN_AI]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _hostile_xp(EN*) -> w0: drops.rs base_experience. Worn items add 1 + nextInt(3) each, from its own
; random, but for those that drop for certain.
FN _hostile_xp
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov w20, #0
    bl Lspec
    cbz x9, 9f
    ldr w20, [x9, #HS_XP]
    ldr w10, [x9, #HS_FLAGS]
    ldr w11, [x19, #EN_FLAGS]
    ldr w12, [x19, #HX_SPEC]
    sub w12, w12, #1
    cmp w12, #SI_SLIME
    ccmp w12, #SI_MAGMACUBE, #4, ne
    b.ne 1f
    ldr w20, [x19, #HD_A]           ; a cube is worth its size
1:  cmp w12, #SI_PIGLIN
    b.eq 9f                         ; no bonus for equipment
    cmp w12, #SI_HOGLIN
    b.ne 2f
    mov w9, #3
    tst w11, #EF2_BABY
    csel w20, w9, w20, ne
    b 9f
2:  tbz w10, #0, 3f                 ; a baby zombie: (int)(5 * 2.5F)
    tbz w11, #7, 3f
    scvtf s0, w20
    fmov s1, #2.5
    fmul s0, s0, s1
    fcvtzs w20, s0
3:  cmp w20, #0
    b.le 9f
    add x21, x19, #EN_EQUIP
    mov w22, #6
4:  ldr w9, [x21, #SK_COUNT]
    cmp w9, #0
    b.le 5f
    mov x0, x19
    mov w9, #6
    sub w1, w9, w22
    bl _gear_chance
    fmov s1, #1.0
    fcmp s0, s1
    b.hi 5f
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    add w20, w20, w0
    add w20, w20, #1
5:  add x21, x21, #SK_SIZE
    subs w22, w22, #1
    b.ne 4b
9:  mov w0, w20
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; ================================================================ hitting (combat.rs do_hurt_target)
; Lhurt_who(x0 who, w1 damage type, s0 amount, x2 attacker EN*) -> w0 1 if it took damage
Lhurt_who:
    cmp x0, #1
    b.ne 1f
    ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 2f
    b _vit_hurt
1:  b _ent_hurt
2:  ret

; Lignite_who(x0 who, w1 ticks): igniteForTicks: never shortens a fire
Lignite_who:
    cmp x0, #1
    b.ne 1f
    ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 2f
    add x0, x0, #VT_FIRE - EN_FIRE
1:  ldr w9, [x0, #EN_FIRE]
    cmp w9, w1
    csel w9, w9, w1, gt
    str w9, [x0, #EN_FIRE]
2:  ret

; Lhit(EN*, who) -> 1: Mob.doHurtTarget with what the attack attribute and the held weapon add.
; SP_HURT of every melee species.
Lhit:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str d9, [sp, #48]
    mov x19, x0
    mov x20, x1
    ldr s9, [x0, #HX_ATTACK]
    ldr w0, [x19, #EQ_MAIN]
    ldr w22, [x19, #EQ_MAIN + 4]
    cmp w22, #0
    b.le 1f
    bl _item_rec
    ldr s0, [x0, #IT_ATKDMG]
    fadd s9, s9, s0
1:  mov x0, x20
    ADR x9, Ldmg_mob
    ldr w1, [x9]
    fmov s0, s9
    mov x2, x19
    bl Lhurt_who
    mov w21, w0
    cbz w0, 2f
    mov x0, x19
    mov x1, x20
    bl Lhit_effect
2:
    mov x0, x19                     ; Zombie.doHurtTarget: a burning zombie's bare hand ignites
    bl Lspec
    cbz x9, 9f
    ldr w10, [x9, #HS_FLAGS]
    tbz w10, #0, 9f
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.le 9f
    cmp w22, #0
    b.gt 9f
    mov x0, x19
    bl Leffective
    fmov s9, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.3
    fmul s1, s9, s1
    fcmp s0, s1
    b.pl 9f
    cbz w21, 9f
    fcvtzs w1, s9                   ; 2 * (int) effective seconds
    mov w9, #40
    mul w1, w1, w9
    mov x0, x20
    bl Lignite_who
9:  mov w0, w21
    ldr d9, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; Lhit_effect(EN*, who, also in x20): what a landed hit of a cave spider, a husk with bare hands, a wither skeleton or a
; frostbite leaves behind
Lhit_effect:
    ldr w9, [x0, #HX_SPEC]
    ldr x10, [x0, #EN_LEVEL]
    ldr w11, [x10, #LVL_DIFFICULTY]
    cmp w9, #SI_CAVESPIDER + 1
    b.ne 1f
    cmp w11, #2
    b.lo 9f
    mov w2, #140                    ; 7 s on normal, 15 s on hard
    mov w9, #300
    csel w2, w2, w9, eq
    mov w1, #X_POISON
    b 3f
1:  cmp w9, #SI_WITHERSKELETON + 1
    mov w2, #200
    mov w1, #X_WITHER
    b.eq 3f
    cmp w9, #SI_FROSTBITE + 1
    mov w2, #60
    mov w1, #X_FREEZING
    b.eq 3f
    cmp w9, #SI_HUSK + 1
    b.ne 9f
    ldr w9, [x0, #EQ_MAIN + SK_COUNT]
    cmp w9, #0
    b.gt 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    bl Leffective                   ; 140 ticks for each whole point
    fcvtzs w2, s0
    mov w9, #140
    mul w2, w2, w9
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    mov w1, #X_HUNGER
    cbz w2, 9f
    mov x0, x20
    b Lafflict
3:  mov x0, x20
    b Lafflict
9:  ret

; Lafflict(x0 who, w1 index into Leffects, w2 ticks): a level 1 effect with particles and icon
Lafflict:
    ADR x9, Leffects
    ldr w1, [x9, w1, uxtw #2]
    tbnz w1, #31, 9f
    cmp x0, #1
    b.ne 1f
    ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, wzr, [sp, #16]
    mov w9, #6
    stp w2, w9, [sp, #24]
    add x1, sp, #16
    bl _vit_effect_add
    ldp x29, x30, [sp], #32
    ret
1:  ldr w9, [x0, #E_NEFF]           ; an entity: extend it, or a new entry
    add x10, x0, #E_EFF
2:  cbz w9, 3f
    ldr w11, [x10], #EI_SIZE
    sub w9, w9, #1
    cmp w11, w1
    b.ne 2b
    ldr w11, [x10, #EI_DUR - EI_SIZE]
    ldr w12, [x10, #EI_AMP - EI_SIZE]
    orr w12, w12, w11, lsr #31      ; endless or stronger: it stays
    cbnz w12, 9f
    cmp w11, w2
    csel w11, w11, w2, gt
    str w11, [x10, #EI_DUR - EI_SIZE]
    ret
3:  ldr w9, [x0, #E_NEFF]
    cmp w9, #E_MAXEFF
    b.hs 9f
    add w11, w9, #1
    str w11, [x0, #E_NEFF]
    stp w1, wzr, [x10, #EI_ID]
    mov w9, #6
    stp w2, w9, [x10, #EI_DUR]
9:  ret

; ================================================================ zombie
; Lbox_free(LVL*, const f64 box[6]) -> w0 1 when no collision box of a block intersects it (noCollision)
Lbox_free:
    ENTER 64
    mov x19, x0
    mov x20, x1
    ldp d8, d9, [x1]
    ldp d10, d11, [x1, #16]
    ldp d12, d13, [x1, #32]
    fcvtms w21, d8                  ; cells; one more below for tall shapes
    fcvtms w22, d9
    sub w22, w22, #1
    fcvtms w23, d10
    fcvtps w24, d11                 ; exclusive ends
    fcvtps w25, d12
    fcvtps w26, d13
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    str x0, [sp]
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    str x0, [sp, #8]
    str w21, [sp, #16]
1:  cmp w22, w25                    ; y
    b.ge 8f
    str w23, [sp, #20]
2:  ldr w27, [sp, #20]              ; z
    cmp w27, w26
    b.ge 7f
    ldr w21, [sp, #16]
3:  cmp w21, w24                    ; x
    b.ge 6f
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_COLL]
    ldr x10, [sp]
    add x10, x10, x9, lsl #3
    ldp w11, w12, [x10]             ; first box, count
    ldr x10, [sp, #8]
    mov w13, #48
    umaddl x10, w11, w13, x10
    scvtf d16, w21
    scvtf d17, w22
    scvtf d18, w27
4:  cbz w12, 5f
    ldp d0, d1, [x10]
    ldp d2, d3, [x10, #16]
    ldp d4, d5, [x10, #32]
    fadd d0, d0, d16
    fadd d1, d1, d17
    fadd d2, d2, d18
    fadd d3, d3, d16
    fadd d4, d4, d17
    fadd d5, d5, d18
    add x10, x10, #48
    sub w12, w12, #1
    fcmp d8, d3                     ; strict overlap on all axes
    b.ge 4b
    fcmp d9, d4
    b.ge 4b
    fcmp d10, d5
    b.ge 4b
    fcmp d11, d0
    b.le 4b
    fcmp d12, d1
    b.le 4b
    fcmp d13, d2
    b.le 4b
    mov w0, #0
    b 9f
5:  add w21, w21, #1
    b 3b
6:  add w27, w27, #1
    str w27, [sp, #20]
    b 2b
7:  add w22, w22, #1
    b 1b
8:  mov w0, #1
9:  LEAVE

; Ldark(LVL*, w1 x, w2 y, w3 z) -> w0 1: Monster.isDarkEnoughToSpawn in the overworld, level random
; (block light limit 0, light level 0..7)
Ldark:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    bl _lvl_light
    lsr w20, w0, #4
    and w21, w0, #15
    add x0, x19, #LVL_RNG
    mov w1, #32
    bl _lr_bound
    cmp w20, w0
    b.gt 8f
    cbnz w21, 8f
    ADR x9, _ai_world
    ldr w10, [x9, #AW_DARKEN]
    ldr s0, [x19, #LVL_THUNDER]
    FCONST s1, 0.9
    fcmp s0, s1
    mov w11, #10
    csel w10, w11, w10, gt
    subs w20, w20, w10
    csel w20, wzr, w20, lt
    add x0, x19, #LVL_RNG
    mov w1, #8
    bl _lr_bound
    cmp w20, w0
    cset w0, le
    b 9f
8:  mov w0, #0
9:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lspot_ok(EN* caller, w1 x, w2 y, w3 z) -> w0 1 when a reinforcement may stand on the block's corner
; (zombie_reinforcements.rs reinforcement_spot). The ground must have a full top and glow below 14.
Lspot_ok:
    ENTER 128
    mov x19, x0
    ldr x20, [x0, #EN_LEVEL]
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov x0, x20
    sub w2, w2, #1
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_STURDY]
    tbz w9, #FACE_UP, 8f
    ldrb w9, [x0, #ST_LIGHT]
    cmp w9, #14
    b.hs 8f
    mov w24, #0
1:  mov x0, x20                     ; two empty blocks
    mov w1, w21
    add w2, w22, w24
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbnz w9, #1, 8f                 ; SF_FULLCOLL
    ldrb w9, [x0, #ST_FLUID]
    cbnz w9, 8f
    add w24, w24, #1
    cmp w24, #2
    b.ne 1b
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl Ldark
    cbz w0, 9f
    scvtf d8, w21                   ; no player within 7
    scvtf d9, w22
    scvtf d10, w23
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    tbz w10, #8, 2f
    tbz w10, #0, 2f
    tbnz w10, #3, 2f
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS + 16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w10, #49
    scvtf d1, w10
    fcmp d0, d1
    b.mi 8f
2:  mov x0, x19
    bl Let
    ldp s0, s1, [x9, #ET_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmov d2, #0.5
    fmul d0, d0, d2
    fsub d3, d8, d0
    fadd d4, d8, d0
    fsub d5, d10, d0
    fadd d6, d10, d0
    fadd d7, d9, d1
    stp d3, d9, [sp]
    stp d5, d4, [sp, #16]
    stp d7, d6, [sp, #32]
    mov x0, x20                     ; nobody in the way
    mov x1, sp
    add x2, sp, #64
    mov w3, #1
    bl _ent_in_box
    cbnz w0, 8f
    mov x0, x20
    mov x1, sp
    bl Lbox_free
    b 9f
8:  mov w0, #0
9:  LEAVE

; Loffset(LR* x0) -> w0: nextInt(7, 40) * nextInt(-1, 1)
Loffset:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w1, #34
    bl _lr_bound
    add w20, w0, #7
    mov x0, x19
    mov w1, #3
    bl _lr_bound
    sub w0, w0, #1
    mul w0, w0, w20
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lz_hurt(EN*, w1 damage type, x2 attacker): Zombie.hurtServer's reinforcements, on hard only
Lz_hurt:
    ENTER
    mov x19, x0
    ldr x20, [x0, #EN_LEVEL]
    ldr x21, [x0, #EN_TARGET]
    cmp x21, #0
    csel x21, x2, x21, eq
    cbz x21, 9f
    ldr w9, [x20, #LVL_DIFFICULTY]
    cmp w9, #3
    b.ne 9f
    add x0, x19, #EN_RNG
    bl _lr_float
    fcvt d0, s0
    ldr d1, [x19, #HX_REINF]
    fcmp d0, d1
    b.ge 9f
    mov x0, x19
    bl Lfeet
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov w25, #50
1:  add x0, x19, #EN_RNG
    bl Loffset
    add w26, w22, w0
    add x0, x19, #EN_RNG
    bl Loffset
    add w27, w23, w0
    add x0, x19, #EN_RNG
    bl Loffset
    add w28, w24, w0
    mov x0, x19
    mov w1, w26
    mov w2, w27
    mov w3, w28
    bl Lspot_ok
    cbnz w0, 2f
    subs w25, w25, #1
    b.ne 1b
    b 9f
2:  mov x0, x20
    ldr w1, [x19, #EN_TYPE]
    scvtf d0, w26
    scvtf d1, w27
    scvtf d2, w28
    bl _ent_spawn
    cbz x0, 9f
    mov x22, x0
    mov x1, x20
    mov w2, #RSN_REINFORCE
    bl _hostile_finalize
    mov x0, x22
    mov x1, x21
    bl _ai_set_target
    FCONST s1, 0.05
    fcvt d1, s1
    ldr d0, [x22, #HX_REINF]        ; callee -0.05F, caller -0.05 each time
    fsub d0, d0, d1
    str d0, [x22, #HX_REINF]
    DCONST d1, 0.05
    ldr d0, [x19, #HX_REINF]
    fsub d0, d0, d1
    str d0, [x19, #HX_REINF]
9:  LEAVE

; Lconvert(EN*, w1 species index, w2 sound index or -1): Mob.convertTo with ConversionParams.single(true,
; true), in place: the record and its network id stay, type, health, attributes and AI are new.
Lconvert:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov w20, w2
    ADR x9, Lrt
    lsl w10, w1, #5
    ldr w21, [x9, w10, uxtw]
    tbnz w21, #31, 9f
    mov x0, x19
    bl _ai_free
    str xzr, [x19, #EN_AI]
    str xzr, [x19, #EN_TARGET]
    str w21, [x19, #EN_TYPE]
    str wzr, [x19, #HD_A]
    str wzr, [x19, #HD_A + 4]
    str wzr, [x19, #HD_C]
    str wzr, [x19, #HD_C + 4]
    str wzr, [x19, #HD_E]
    str wzr, [x19, #HX_SPEC]
    str wzr, [x19, #EN_NOACTION]
    str wzr, [x19, #EN_ABSORB]
    mov x0, x19
    bl Let
    ldr s0, [x9, #ET_HEALTH]
    stp s0, s0, [x19, #EN_HEALTH]
    mov x0, x19
    bl Lready
    tbnz w20, #31, 9f
    mov x0, x19                     ; level event sound: volume 2, from the client's random
    mov w1, w20
    fmov s3, #2.0
    fmov s4, #1.0
    bl Lsound
9:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lz_custom(EN*, AI*): Zombie's water conversion (undead.rs custom_server_ai_step). 600 ticks with the
; eyes under water, then 300 more. HD_B counts, HD_A is the time left + 1. Powder snow is
; Lz_freeze.
Lz_custom:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Leye_water
    ldr w9, [x19, #HD_A]
    ldr w10, [x19, #HD_A + 4]
    cbz w0, 3f
    cbz w9, 2f
    subs w9, w9, #1
    str w9, [x19, #HD_A]
    b.ne 9f
    ldr w10, [x19, #HX_SPEC]
    mov w1, #SI_DROWNED
    mov w2, #S_ZDROWNED
    cmp w10, #SI_HUSK + 1
    b.ne 1f
    mov w1, #SI_ZOMBIE
    mov w2, #S_HZOMBIE
1:  cmp w10, #SI_FROSTBITE + 1
    b.ne 11f
    mov w1, #SI_ZOMBIE
    mov w2, #S_FZOMBIE
11: mov x0, x19
    bl Lconvert
    b 10f
2:  add w10, w10, #1
    str w10, [x19, #HD_B]
    cmp w10, #600
    b.lt 9f
    mov w9, #301
    str w9, [x19, #HD_A]
    b 9f
3:  mov w9, #0
    mov w10, #-1
    str w9, [x19, #HD_A]
    str w10, [x19, #HD_A + 4]
9:  mov x0, x19
    bl Lz_freeze
10: ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lz_freeze(EN*): the other tracker, in powder snow without leather armour: 140 ticks, then 301. HD_D
; counts, HD_E is the time left + 1. Husks and drowned become zombies, the zombie a frostbite.
Lz_freeze:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #HX_SPEC]
    cmp w9, #SI_ZOMBIE + 1
    ccmp w9, #SI_HUSK + 1, #4, ne
    ccmp w9, #SI_DROWNED + 1, #4, ne
    b.ne 9f
    bl Lin_powder
    cbz w0, 3f
    mov x20, #EQ_FEET
1:  add x9, x19, x20
    ldp w1, w10, [x9]
    cmp w10, #0
    b.le 2f
    ADR x9, Lfreezewear
    ldr w0, [x9]
    tbnz w0, #31, 2f
    bl _tag_has
    cbnz w0, 3f
2:  add x20, x20, #32
    cmp x20, #EQ_HEAD
    b.le 1b
    ldr w9, [x19, #HD_E]
    cbz w9, 4f
    subs w9, w9, #1
    str w9, [x19, #HD_E]
    b.ne 9f
    ldr w9, [x19, #HX_SPEC]
    mov w2, #S_HZOMBIE
    mov w10, #S_DZOMBIE
    cmp w9, #SI_HUSK + 1
    csel w2, w2, w10, eq
    mov w1, #SI_ZOMBIE
    cmp w9, #SI_ZOMBIE + 1
    b.ne 5f
    mov w1, #SI_FROSTBITE
    mov w2, #S_ZFROST
5:  mov x0, x19
    bl Lconvert
    b 9f
3:  mov w9, #-1
    str w9, [x19, #HD_D]
    str wzr, [x19, #HD_E]
    b 9f
4:  ldr w9, [x19, #HD_D]
    add w9, w9, #1
    str w9, [x19, #HD_D]
    cmp w9, #140
    b.lt 9f
    mov w9, #301
    str w9, [x19, #HD_E]
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lz_doors(EN*) -> w0: BreakDoorGoal.canUse's own tests: hard, and this zombie breaks doors
Lz_doors:
    ldr x9, [x0, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    ldr w10, [x0, #HD_FLAGS]
    cmp w9, #3
    cset w0, eq
    ubfx w10, w10, #3, #1           ; HDF_DOORS
    and w0, w0, w10
    ret

; Lbaby_turtle(EN* self, who) -> w0: Turtle.BABY_ON_LAND_SELECTOR
Lbaby_turtle:
    mov w0, #0
    cmp x1, #1
    b.ls 1f
    ldr w9, [x1, #EN_FLAGS]
    mov w10, #EF2_BABY | EF2_INWATER
    and w9, w9, w10
    cmp w9, #EF2_BABY
    cset w0, eq
1:  ret

; Legg_valid(EN*, w1 x, w2 y, w3 z) -> w0: a turtle egg under two blocks of air
Legg_valid:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    ldr x19, [x0, #EN_LEVEL]
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov x0, x19
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, Lblocks
    ldr w10, [x10, #B_EGG*4]
    cmp w9, w10
    b.ne 8f
    mov x0, x19
    mov w1, w20
    add w2, w21, #1
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #11, 8f                 ; SF_AIR
    mov x0, x19
    mov w1, w20
    add w2, w21, #2
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    ubfx w0, w9, #11, #1
    b 9f
8:  mov w0, #0
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Legg_there(EN*, w1 x, w2 y, w3 z): RemoveBlockGoal.tick while it stands there: hops for 60 ticks, then
; the egg is gone. Particle draws are made, the particles are not.
Legg_there:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str x23, [sp, #48]
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr w23, [x19, #HX_EGG]
    cmp w23, #0
    b.le 2f
    DCONST d0, 0.3
    str d0, [x19, #EN_VEL + 8]
    add x0, x19, #EN_RNG
    bl _lr_float
    add x0, x19, #EN_RNG
    bl _lr_float
    add x0, x19, #EN_RNG
    bl _lr_float
2:  tbnz w23, #0, 3f
    DCONST d0, -0.3
    str d0, [x19, #EN_VEL + 8]
    mov w9, #6
    udiv w10, w23, w9
    msub w10, w10, w9, w23
    cbnz w10, 3f
    add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.2
    fmul s0, s0, s1
    FCONST s1, 0.9
    fadd s4, s1, s0
    fmov s3, #0.5
    mov x0, x19
    mov w1, #S_EGGHIT
    bl Lsound
3:  cmp w23, #60
    b.le 5f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, #0                      ; state 0 is air
    mov w5, #UPD_ALL
    bl _lvl_set
    mov w20, #60
4:  add x0, x19, #EN_RNG
    bl _lr_gauss
    subs w20, w20, #1
    b.ne 4b
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    FCONST s1, 0.2
    fmul s0, s0, s1
    FCONST s1, 0.9
    fadd s4, s1, s0
    FCONST s3, 0.7
    mov x0, x19
    mov w1, #S_EGGBREAK
    bl Lsound
    mov w23, #-1
5:  add w23, w23, #1
    str w23, [x19, #HX_EGG]
    ldr x23, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; ================================================================ skeleton
; Lsk_custom(EN*, AI*): Skeleton's freezing: 140 ticks in powder snow, then 300 more, into a stray
Lsk_custom:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #HX_SPEC]
    cmp w9, #SI_SKELETON + 1
    b.ne 9f
    bl Lin_powder
    ldr w9, [x19, #HD_A]
    ldr w10, [x19, #HD_A + 4]
    cbz w0, 3f
    cbz w9, 2f
    subs w9, w9, #1
    str w9, [x19, #HD_A]
    b.ne 9f
    mov x0, x19
    mov w1, #SI_STRAY
    mov w2, #S_STRAY
    bl Lconvert
    b 9f
2:  add w10, w10, #1
    str w10, [x19, #HD_B]
    cmp w10, #140
    b.lt 9f
    mov w9, #301
    str w9, [x19, #HD_A]
    b 9f
3:  mov w9, #0
    mov w10, #-1
    str w9, [x19, #HD_A]
    str w10, [x19, #HD_A + 4]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ creeper (hostile.rs)
; Lcr_pre(EN*) -> w0 1 when it blew up: Creeper.tick before super.tick
Lcr_pre:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #HD_A]
    str w9, [x0, #HD_B]
    ldr w10, [x0, #HX_DIR]
    ldr w11, [x0, #HD_FLAGS]
    tbz w11, #1, 1f                 ; ignited
    mov w10, #1
    str w10, [x0, #HX_DIR]
1:  cmp w10, #0
    ccmp w9, #0, #0, gt
    b.ne 2f
    mov w1, #S_PRIMED
    fmov s3, #1.0
    fmov s4, #0.5
    bl Lsound
    mov w1, #GE_prime_fuse
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl Lshu_event
2:  ldr w9, [x19, #HD_A]
    ldr w10, [x19, #HX_DIR]
    adds w9, w9, w10
    csel w9, wzr, w9, mi
    ldr w11, [x19, #HD_FUSE]
    cmp w9, w11
    csel w9, w9, w11, lt
    str w9, [x19, #HD_A]
    mov w0, #0
    b.lt 9f
    ldr w9, [x19, #HD_RADIUS]       ; explosionRadius * (powered ? 2 : 1)
    scvtf s0, w9
    ldr w10, [x19, #HD_FLAGS]
    fadd s1, s0, s0
    tst w10, #HDF_CHARGED
    fcsel s0, s1, s0, ne
    cset w1, ne
    mov x0, x19
    bl Lblast
    mov x0, x19
    bl _ent_remove
    mov w0, #1
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lcr_post(EN*): Creeper.causeFallDamage: a landing adds (int)(distance * 1.5), at most fuse - 5
Lcr_post:
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #1, 1f
    ldr d0, [x0, #HX_FALL]
    ldr d1, [x0, #EN_PREV + 8]
    ldr d2, [x0, #EN_POS + 8]
    fsub d1, d1, d2                 ; fell this tick
    movi d3, #0
    fcmp d0, d3
    b.le 1f
    fadd d0, d0, d1
    fmov d1, #1.5
    fmul d0, d0, d1
    fcvtzs w9, d0
    ldr w10, [x0, #HD_A]
    add w10, w10, w9
    ldr w11, [x0, #HD_FUSE]
    sub w11, w11, #5
    cmp w10, w11
    csel w10, w10, w11, lt
    str w10, [x0, #HD_A]
1:  ret

; Lcr_hit(EN*, who) -> 1: Creeper.doHurtTarget does nothing
Lcr_hit:
    mov w0, #1
    ret

; Lcr_near(EN*, who, d0 limit) -> w0 1 when who is alive, attackable and nearer than sqrt(limit), d0 = its
; squared distance
Lcr_near:
    stp x29, x30, [sp, #-32 - TI_SIZE]!
    mov x29, sp
    str x19, [sp, #16]
    str d9, [sp, #24]
    mov x19, x0
    fmov d9, d0
    cbz x1, 8f
    mov x0, x1
    add x1, sp, #32
    bl _ai_info
    cbz w0, 9f
    ldr w9, [sp, #32 + TI_FLAGS]
    tbz w9, #0, 8f
    tbz w9, #1, 1f
    tbnz w9, #4, 8f                 ; canBeSeenAsEnemy
1:  ldp d1, d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS + 16]
    ldp d4, d5, [sp, #32]
    ldr d6, [sp, #48]
    fsub d1, d1, d4
    fsub d2, d2, d5
    fsub d3, d3, d6
    fmul d1, d1, d1
    fmul d2, d2, d2
    fmul d3, d3, d3
    fadd d0, d1, d2
    fadd d0, d0, d3
    fcmp d0, d9
    cset w0, mi
    b 9f
8:  mov w0, #0
9:  ldr d9, [sp, #24]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32 + TI_SIZE
    ret

; SwellGoal: the fuse burns within 3 blocks, and goes out beyond 7 or out of sight. State: WH target.
GOALDEF _gl_swell, GF_MOVE | GF_EVERY, Lsw_use, 0, Lsw_start, Lsw_stop, Lsw_tick
Lsw_use:
    ldr w9, [x0, #HX_DIR]
    cmp w9, #0
    b.gt 1f
    ldr x1, [x0, #EN_TARGET]
    fmov d0, #9.0
    b Lcr_near
1:  mov w0, #1
    ret
Lsw_start:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x2
    bl _nav_stop
    mov x0, x20
    ldr x1, [x19, #EN_TARGET]
    bl _ai_remember
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lsw_stop:
    stp xzr, xzr, [x2]
    ret
Lsw_tick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x0, x2
    bl _ai_who
    mov x20, x0
    mov x1, x0
    mov x0, x19
    DCONST d0, 49.000000000000007   ; the next double after 49: distance <= 49 passes
    bl Lcr_near
    cbz w0, 1f
    mov x0, x19
    mov x1, x20
    bl _ai_sees
1:  cmp w0, #0
    mov w9, #1
    csneg w9, w9, w9, ne
    str w9, [x19, #HX_DIR]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ spider (hostile.rs)
; Lsp_post(EN*): Spider.tick: climbs while it is pressed against something
Lsp_post:
    ldr w9, [x0, #HD_FLAGS]
    ldr w10, [x0, #HD_FLAGS + 4]
    ldr w10, [x0, #EN_FLAGS]
    ubfx w10, w10, #2, #1           ; EF2_HCOLLIDE
    bfi w9, w10, #8, #1             ; HDF_CLIMB
    str w9, [x0, #HD_FLAGS]
    ldr w9, [x0, #HX_EFFECT]        ; a permanent regeneration effect: 1 health every 50 ticks
    cmp w9, #3
    b.ne 1f
    ldr w9, [x0, #EN_AGE]
    mov w10, #50
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 1f
    ldp s0, s1, [x0, #EN_HEALTH]
    fmov s2, #1.0
    fadd s0, s0, s2
    fminnm s0, s0, s1
    str s0, [x0, #EN_HEALTH]
1:  ret

; Lsp_dark(EN*) -> w0 1 when the light at its eyes is below 0.5
Lsp_dark:
    SUB
    bl _hostile_brightness
    fmov s1, #0.5
    fcmp s0, s1
    cset w0, mi
    RETSUB

; Spider.SpiderAttackGoal: the melee goal, given up in bright light once in 100 checks
.macro WRAP goal, field
    adrp x9, \goal@PAGE
    add x9, x9, \goal@PAGEOFF
    ldr x9, [x9, #\field]
.endm
; Lsp_rolled(EN*, EN* armadillo) -> w0 1: it is one to run from: not while it is rolled up
Lsp_rolled:
    SUB
    mov x0, x1
    bl _armadillo_scared
    eor w0, w0, #1
    RETSUB
GOALDEF _gl_spider_attack, GF_MOVE | GF_LOOK | GF_EVERY, Lsa_use, Lsa_cont, Lsa_start, Lsa_stop, Lsa_tick
Lsa_use:
    WRAP _gl_melee, GL_USE
    br x9
Lsa_cont:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    bl Lsp_dark
    cbnz w0, 1f
    add x0, x19, #EN_RNG
    mov w1, #100
    bl _lr_bound
    cbnz w0, 1f
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    mov w0, #0
    b 2f
1:  mov x0, x19
    mov x1, x20
    mov x2, x21
    mov x3, x22
    WRAP _gl_melee, GL_CONT
    blr x9
2:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
Lsa_start:
    WRAP _gl_melee, GL_START
    br x9
Lsa_stop:
    WRAP _gl_melee, GL_STOP
    br x9
Lsa_tick:
    WRAP _gl_melee, GL_TICK
    br x9

; Lblast(EN* x0, w1 charged, s0 radius): Creeper.explodeCreeper. The creeper itself is spared: it is
; removed right afterwards. The effect cloud of a creeper with effects is missing.
Lblast:
    mov x2, x0
    mov w9, #XK_CREEPER
    mov w10, #XK_CHARGED_CREEPER
    cmp w1, #0
    csel w1, w9, w10, eq
    fmov s3, s0
    ldp d0, d1, [x2, #EN_POS]
    ldr d2, [x2, #EN_POS + 16]
    mov x3, #0
    ldr x0, [x2, #EN_LEVEL]
    b _explode_as

; ================================================================ skeleton: the shot (undead.rs)
; Laim(x19 EN*, x20 TI*, x21 HA*): from the eyes - 0.1F to a third of the target's height, 20% of the
; flat distance higher; speed 1.6, uncertainty 14 - 4 * difficulty. Clears the rest of HA.
Laim:
    stp xzr, xzr, [x21, #HA_BASE]
    stp xzr, xzr, [x21, #HA_EFFECT]
    str xzr, [x21, #HA_ITEM]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldr s3, [x19, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    FCONST s3, 0.1
    fcvt d3, s3
    fsub d1, d1, d3
    stp d0, d1, [x21, #HA_POS]
    str d2, [x21, #HA_POS + 16]
    ldp d3, d4, [x20, #TI_POS]
    ldr d5, [x20, #TI_POS + 16]
    ldr d6, [x20, #TI_BOX + 8]
    ldr d7, [x20, #TI_BOX + 32]
    fsub d6, d7, d6
    fmov d7, #3.0
    fdiv d6, d6, d7
    fadd d4, d4, d6
    fsub d4, d4, d1
    fsub d3, d3, d0
    fsub d5, d5, d2
    fmul d6, d3, d3
    fmul d7, d5, d5
    fadd d6, d6, d7
    fsqrt d6, d6
    FCONST s7, 0.2
    fcvt d7, s7
    fmul d6, d6, d7
    fadd d4, d4, d6
    stp d3, d4, [x21, #HA_DIR]
    str d5, [x21, #HA_DIR + 16]
    ldr x9, [x19, #EN_LEVEL]
    ldr w10, [x9, #LVL_DIFFICULTY]
    mov w11, #14
    sub w11, w11, w10, lsl #2
    scvtf s1, w11
    FCONST s0, 1.6
    stp s0, s1, [x21, #HA_SPEED]
    ret
; Lloose(x19 EN*, x21 HA*, w1 sound index): hands it to _hostile_arrow, then the shot's sound
Lloose:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    ADR x9, _hostile_arrow
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x19
    mov x1, x21
    blr x9
1:  add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.4
    FCONST s2, 0.8
    fmul s0, s0, s1
    fadd s0, s0, s2
    fmov s3, #1.0
    fdiv s4, s3, s0
    mov x0, x19
    ldr w1, [sp, #16]
    bl Lsound
    ldp x29, x30, [sp], #32
    ret

; Lsk_shoot(EN*, who, s0 power): AbstractSkeleton.performRangedAttack. GBO_SHOOT of every bow user.
Lsk_shoot:
    stp x29, x30, [sp, #-64 - TI_SIZE - HA_SIZE]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp d8, d9, [sp, #32]
    str x21, [sp, #48]
    mov x19, x0
    fmov s8, s0
    add x20, sp, #64                ; TI, then HA
    add x21, sp, #64 + TI_SIZE
    mov x0, x1
    mov x1, x20
    bl _ai_info
    cbz w0, 9f
    bl Laim
    ldr x9, [x19, #EN_LEVEL]
    ldr w10, [x9, #LVL_DIFFICULTY]
    fcvt d0, s8                     ; setBaseDamageFromMob
    fadd d0, d0, d0
    scvtf d1, w10
    DCONST d2, 0.11
    fmul d1, d1, d2
    stp d0, d1, [x21, #HA_BASE]
    ldr w10, [x19, #HX_SPEC]
    ADR x11, Ltips
1:  ldp w12, w13, [x11]             ; species + 1, effect name index + 1
    cbz w12, 3f
    cmp w12, w10
    b.eq 2f
    add x11, x11, #16
    b 1b
2:  ldp w14, w15, [x11, #8]         ; duration, fire ticks
    ADR x9, Leffects
    cbz w13, 4f
    sub w13, w13, #1
    ldr w13, [x9, w13, uxtw #2]
    add w13, w13, #1
4:  stp w13, w14, [x21, #HA_EFFECT]
    str w15, [x21, #HA_FIRE]
3:  mov w1, #S_SHOOT
    bl Lloose
9:  ldr x21, [sp, #48]
    ldp d8, d9, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64 + TI_SIZE + HA_SIZE
    ret
.section __TEXT,__const
.p2align 2
Ltips:                              ; species + 1, Leffects index + 1, ticks, fire ticks of the arrow
    .long SI_STRAY + 1, X_SLOWNESS + 1, 600, 0
    .long SI_BOGGED + 1, X_POISON + 1, 100, 0
    .long SI_PARCHED + 1, X_WEAKNESS + 1, 600, 0
    .long SI_WITHERSKELETON + 1, 0, 0, 2000
    .long 0, 0, 0, 0
.text

; ================================================================ drowned (undead.rs)
; Ldr_throw(EN*, who, s0 power): Drowned.performRangedAttack: its own trident, or a plain one
Ldr_throw:
    stp x29, x30, [sp, #-48 - TI_SIZE - HA_SIZE]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    add x20, sp, #48
    add x21, sp, #48 + TI_SIZE
    mov x0, x1
    mov x1, x20
    bl _ai_info
    cbz w0, 9f
    bl Laim
    bl Ltrident
    str w0, [x21, #HA_KIND]
    add x9, x19, #EQ_MAIN
    cmp w0, #0
    csel x9, x9, xzr, ne
    str x9, [x21, #HA_ITEM]
    mov w9, #1
    str w9, [x21, #HA_KIND]
    mov w1, #S_THROW
    bl Lloose
9:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48 + TI_SIZE + HA_SIZE
    ret

; w0 = 1 in daylight
.macro BRIGHT w
    adrp x9, _ai_world@PAGE
    ldr \w, [x9, _ai_world@PAGEOFF]
    and \w, \w, #AWF_BRIGHT
.endm
; Lwho_wet(who) -> w0 1 when it is in water. An entity knows; for the player its box, 0.001 smaller,
; is looked through (target_in_water).
Lwho_wet:
    cbz x0, 1f
    cmp x0, #1
    b.eq 2f
    ldr w0, [x0, #EN_FLAGS]
    ubfx w0, w0, #4, #1
1:  ret
2:  ENTER
    ADR x28, _ai_player
    ldr x19, [x28, #PV_LEVEL]
    DCONST d0, 0.001
    ldp d1, d8, [x28, #PV_BOX]
    ldp d2, d3, [x28, #PV_BOX + 16]
    ldp d4, d5, [x28, #PV_BOX + 32]
    fadd d1, d1, d0
    fadd d8, d8, d0
    fadd d2, d2, d0
    fsub d3, d3, d0
    fsub d4, d4, d0
    fsub d5, d5, d0
    fcvtms w20, d1
    fcvtms w21, d8
    fcvtms w22, d2
    fcvtps w23, d3
    fcvtps w24, d4
    fcvtps w25, d5
3:  cmp w21, w24                    ; y
    b.ge 8f
    mov w26, w22
4:  cmp w26, w25                    ; z
    b.ge 7f
    mov w27, w20
5:  cmp w27, w23                    ; x
    b.ge 6f
    mov x0, x19
    mov w1, w27
    mov w2, w21
    mov w3, w26
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    ldrb w28, [x0, #ST_FLEVEL]
    cmp w9, #1
    b.ne 55f
    mov x0, x19
    mov w1, w27
    add w2, w21, #1
    mov w3, w26
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    fmov s0, #1.0                   ; the same fluid above: a full block, else amount / 9
    cmp w9, #1
    b.eq 51f
    and w28, w28, #15
    scvtf s0, w28
    fmov s1, #9.0
    fdiv s0, s0, s1
51: fcvt d0, s0
    scvtf d1, w21
    fadd d0, d1, d0
    fcmp d0, d8
    b.ge 9f
55: add w27, w27, #1
    b 5b
6:  add w26, w26, #1
    b 4b
7:  add w21, w21, #1
    b 3b
8:  mov w0, #0
    b 10f
9:  mov w0, #1
10: LEAVE

; Ldr_ok(EN*) -> w0: okTarget of the current target: at night, or when it is in water
Ldr_ok:
    ldr x0, [x0, #EN_TARGET]
    cbz x0, 1f
    BRIGHT w9
    cbnz w9, Lwho_wet
    mov w0, #1
1:  ret
; Ldr_player(EN*) -> w0: the same about the player, before it is a target
Ldr_player:
    mov x0, #1
    BRIGHT w9
    cbnz w9, Lwho_wet
    ret
; Ldr_wants(EN*) -> w0: wantsToSwim
Ldr_wants:
    ldr w9, [x0, #HD_FLAGS]
    tbnz w9, #12, 1f
    ldr x0, [x0, #EN_TARGET]
    b Lwho_wet
1:  mov w0, #1
    ret

; DrownedGoToWaterGoal. State: f64[3] wanted
GOALDEF _gl_drowned_water, GF_MOVE, Ldw_use, Ldw_cont, Ldw_start
Ldw_use:
    BRIGHT w9
    ldr w10, [x0, #EN_FLAGS]
    cbz w9, 1f
    tbz w10, #4, 2f
1:  mov w0, #0
    ret
2:  ENTER
    mov x19, x0
    mov x20, x2
    bl Lfeet
    mov x21, x0
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov w25, #10
3:  RINT_OWN 20
    sub w26, w0, #10
    add w26, w26, w22
    RINT_OWN 8
    sub w27, w23, w0
    add w27, w27, #2
    RINT_OWN 20
    sub w28, w0, #10
    add w28, w28, w24
    mov x0, x21
    mov w1, w26
    mov w2, w27
    mov w3, w28
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, Lblocks
    ldr w10, [x10, #B_WATER*4]
    cmp w9, w10
    b.eq 4f
    subs w25, w25, #1
    b.ne 3b
    mov w0, #0
    b 9f
4:  scvtf d0, w26
    scvtf d1, w27
    scvtf d2, w28
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x20]
    str d2, [x20, #16]
    mov w0, #1
9:  LEAVE
Ldw_cont:
    SUB
    bl _nav_done
    eor w0, w0, #1
    RETSUB
Ldw_start:
    ldp d0, d1, [x2]
    ldr d2, [x2, #16]
    fmov d3, #1.0
    b _nav_move_to

; DrownedTridentAttackGoal: the ranged goal with a trident in hand
.macro WRAPGOAL sym, base, flags, use, cont, start, stop
GOALDEF \sym, \flags, \use, \cont, \start, \stop, \sym\()_t
\sym\()_t:
    WRAP \base, GL_TICK
    br x9
.endm
WRAPGOAL _gl_drowned_trident, _gl_ranged, GF_MOVE | GF_LOOK | GF_EVERY, Ldt_use, Ldt_cont, Ldt_start, Ldt_stop
Ldt_use:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    WRAP _gl_ranged, GL_USE
    blr x9
    cbz w0, 1f
    bl Ltrident
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Ldt_cont:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    WRAP _gl_ranged, GL_USE
    blr x9
    cbz w0, 1f
    bl Ltrident
    cbnz w0, 1f
    mov x0, x19
    bl _nav_done
    eor w0, w0, #1
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Ldt_start:
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_AGGRESSIVE
    str w9, [x0, #EN_FLAGS]
    WRAP _gl_ranged, GL_START
    cbz x9, 1f
    br x9
1:  ret
Ldt_stop:
    ldr w9, [x0, #EN_FLAGS]
    bic w9, w9, #EF2_AGGRESSIVE
    str w9, [x0, #EN_FLAGS]
    WRAP _gl_ranged, GL_STOP
    cbz x9, 1f
    br x9
1:  ret

; FrostbiteRangedAttackGoal (RangedZombieRangedAttackGoal): the ranged goal while shouldDoRangedAttack, with intervals by
; difficulty. RZ_ON is isRanged, which only this goal sets.
.set RZ_ON, 8                       ; in the goal's words, after _gl_ranged's two
GOALDEF _gl_frostbite, GF_MOVE | GF_LOOK | GF_EVERY, Lfr_use, Lfr_use, Lfr_start, Lfr_stop, Lfr_tick
Lfr_use:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x2
    WRAP _gl_ranged, GL_USE
    blr x9
    cbz w0, 1f
    mov x0, x19
    ldr w1, [x20, #RZ_ON]
    bl Lfr_should
1:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
Lfr_start:
    mov w9, #1
    str w9, [x2, #RZ_ON]
    b Ldt_start
Lfr_stop:
    str wzr, [x2, #RZ_ON]
    b Ldt_stop
Lfr_tick:
    ldr x9, [x0, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    ADR x3, Lp_frost
    ADR x10, Lp_frosteasy
    cmp w9, #1
    csel x3, x10, x3, eq
    ADR x10, Lp_frosthard
    cmp w9, #3
    csel x3, x10, x3, eq
    WRAP _gl_ranged, GL_TICK
    br x9
; Lfr_should(EN*, w1 isRanged) -> w0: an ice ball in hand, a living target within 16 blocks, and that 5 blocks away (3 once
; it throws), or nearer, out of reach, with a path that ends at the target's block without getting there
Lfr_should:
    stp x29, x30, [sp, #-48 - TI_SIZE]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov w20, w1
    ITEMID w9, I_ICEBALL
    ldr w10, [x19, #EQ_MAIN]
    ldr w11, [x19, #EQ_MAIN + SK_COUNT]
    cmp w11, #0
    ccmp w9, w10, #0, gt
    b.ne 8f
    ldr x0, [x19, #EN_TARGET]
    cbz x0, 8f
    add x1, sp, #48
    bl _ai_info
    cbz w0, 8f
    ldr w9, [sp, #48 + TI_FLAGS]
    tst w9, #TIF_ALIVE
    b.eq 8f
    ldp d0, d1, [sp, #48 + TI_POS]
    ldr d2, [sp, #48 + TI_POS + 16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    mov w9, #256
    scvtf d4, w9
    fcmp d3, d4
    b.gt 8f
    fmov d4, #25.0
    fmov d5, #9.0
    cmp w20, #0
    fcsel d4, d5, d4, ne
    fcmp d3, d4
    b.ge 7f
    mov x0, x19
    ldr x1, [x19, #EN_TARGET]
    bl _ai_in_reach
    cbnz w0, 8f
    ldp d0, d1, [sp, #48 + TI_POS]
    ldr d2, [sp, #48 + TI_POS + 16]
    fcvtms w20, d0
    fcvtms w21, d1
    fcvtms w9, d2
    str w9, [sp, #40]
    ldr x0, [x19, #EN_AI]
    mov w9, #AI_PATH
    add x0, x0, x9
    ldr w9, [x0, #PH_HAS]
    cbnz w9, 1f
    mov x0, x19                     ; it has none: the one it would get now
    mov w1, w20
    mov w2, w21
    ldr w3, [sp, #40]
    mov w4, #0
    bl _nav_create
    cbz x0, 8f
1:  ldp w9, w10, [x0, #PH_TARGET]
    ldr w11, [x0, #PH_TARGET + 8]
    ldr w12, [sp, #40]
    cmp w9, w20
    ccmp w10, w21, #0, eq
    ccmp w11, w12, #0, eq
    b.ne 8f
    ldr w9, [x0, #PH_REACHED]
    cmp w9, #0
    cset w0, eq
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48 + TI_SIZE
    ret
; Lfr_throw(EN*, who, s0 power): Frostbite.performRangedAttack: an ice ball from the eyes at a third of the target's height
Lfr_throw:
    ENTER TI_SIZE + SK_SIZE + 16
    mov x19, x0
    mov x0, x1
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldp d8, d1, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS + 16]
    ldr s3, [x19, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    FCONST s3, 0.1
    fcvt d3, s3
    fsub d9, d1, d3                 ; where the ball starts
    ldp d3, d4, [sp, #TI_POS]
    ldr d5, [sp, #TI_POS + 16]
    fsub d11, d3, d8
    fsub d13, d5, d10
    ldr d6, [sp, #TI_BOX + 8]
    ldr d7, [sp, #TI_BOX + 32]
    fsub d7, d7, d6
    DCONST d6, 0.3333333333333333
    fmul d7, d7, d6
    fadd d4, d4, d7
    fsub d12, d4, d9
    fmul d6, d11, d11
    fmul d7, d13, d13
    fadd d6, d6, d7
    fsqrt d6, d6
    DCONST d7, 0.12                 ; its gravity of 0.03, four times
    fmul d6, d6, d7
    fadd d12, d12, d6
    ADR x9, Lent_ids
    ldr w1, [x9, #EI_ICEBALL * 4]
    tbnz w1, #31, 2f
    ldr x0, [x19, #EN_LEVEL]
    ldr w2, [x19, #EN_ID]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _proj_new
    cbz x0, 2f
    mov x20, x0
    add x1, x19, #EQ_MAIN           ; the ball in its hand, enchantments and all; else a plain one
    ITEMID w9, I_ICEBALL
    ldp w10, w11, [x1]
    cmp w11, #0
    ccmp w9, w10, #0, gt
    b.eq 1f
    add x1, sp, #TI_SIZE
    mov w10, #1
    stp w9, w10, [x1]
    stp xzr, xzr, [x1, #SK_DAMAGE]
    str xzr, [x1, #SK_AUX]
1:  mov w2, #0
    bl _proj_set_item
    ldr x9, [x19, #EN_LEVEL]
    ldr w10, [x9, #LVL_DIFFICULTY]
    mov w11, #14                    ; getRangedAttackUncertainty
    sub w11, w11, w10, lsl #2
    scvtf s4, w11
    FCONST s3, 1.6
    mov x0, x20
    fmov d0, d11
    fmov d1, d12
    fmov d2, d13
    bl _proj_shoot
2:  add x0, x19, #EN_RNG            ; the pitch is drawn for a silent one too
    bl _lr_float
    FCONST s1, 0.4
    FCONST s2, 0.8
    fmul s0, s0, s1
    fadd s0, s0, s2
    fdiv s4, s1, s0
    fmov s3, #1.0
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 3f                ; Silent
    mov x0, x19
    mov w1, #S_FTHROW
    bl Lsound
3:  ldr w9, [x19, #EN_SWING]        ; LivingEntity.swing, as gl_swing in aicore.s: from rest or past the middle
    sub w9, w9, #1
    cmp w9, #3
    b.lo 9f
    mov w9, #1
    str w9, [x19, #EN_SWING]
9:  LEAVE

; ClimbOnTopOfPowderSnowGoal: a walker on powder snow that got into some jumps while more of it or nothing solid is above
GOALDEF _gl_climb_snow, GF_JUMP | GF_EVERY, Lcs_use, 0, 0, 0, Lcs_tick
Lcs_use:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lin_powder
    cbz w0, 9f
    TAG w0, T_SNOWWALK
    ldr w1, [x19, #EN_TYPE]
    bl _tag_has
    cbz w0, 9f
    mov x0, x19
    bl Lfeet
    add w2, w2, #1
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, Lblocks
    ldr w10, [x10, #B_POWDER * 4]
    cmp w9, w10
    ldrh w9, [x0, #ST_COLL]
    mov w0, #1
    b.eq 9f
    str x9, [sp, #24]
    mov w0, #SEC_SHAPES             ; nothing solid: no box in its shape
    mov x1, #0
    bl _pack_sec
    ldr x9, [sp, #24]
    add x0, x0, x9, lsl #3
    ldr w9, [x0, #4]
    cmp w9, #0
    cset w0, eq
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lcs_tick:
    b _ai_jump

; DrownedAttackGoal: the zombie's melee on a target it may attack
WRAPGOAL _gl_drowned_melee, _gl_melee, GF_MOVE | GF_LOOK | GF_EVERY, Ldm_use, Ldm_cont, Lsa_start, Lsa_stop
Ldm_use:
    WRAP _gl_melee, GL_USE
    b 1f
Ldm_cont:
    WRAP _gl_melee, GL_CONT
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    blr x9
    cbz w0, 2f
    ldr x0, [sp, #16]
    bl Ldr_ok
2:  ldp x29, x30, [sp], #32
    ret

; DrownedGoToBeachGoal: the shared walk to a block, at night and near the surface
WRAPGOAL _gl_drowned_beach, _gl_walk_block, GF_MOVE | GF_JUMP | GF_EVERY, Ldb_use, Lbe_cont, Ldb_start, Ldb_stop
Ldb_use:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    WRAP _gl_walk_block, GL_USE
    blr x9
    cbz w0, 9f
    BRIGHT w9
    ldr w10, [x19, #EN_FLAGS]
    cbnz w9, 8f
    tbz w10, #4, 8f
    ADR x9, _ai_world
    ldr w9, [x9, #AW_SEA]
    sub w9, w9, #3
    scvtf d0, w9
    ldr d1, [x19, #EN_POS + 8]
    fcmp d1, d0
    cset w0, ge
    b 9f
8:  mov w0, #0
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Ldb_start:
    ldr w9, [x0, #HD_FLAGS]
    bic w9, w9, #HDF_LAND
    str w9, [x0, #HD_FLAGS]
    WRAP _gl_walk_block, GL_START
    br x9
Ldb_stop:
    WRAP _gl_walk_block, GL_STOP
    cbz x9, 1f
    br x9
1:  ret
; Ldb_valid(EN*, w1 x, w2 y, w3 z) -> w0: a full top face under two blocks of air
Ldb_valid:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    ldr x19, [x0, #EN_LEVEL]
    mov w20, w1
    mov w21, w2
    mov w22, w3
    add w2, w2, #1
    mov x0, x19
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #11, 8f                 ; SF_AIR
    mov x0, x19
    mov w1, w20
    add w2, w21, #2
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #11, 8f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_STURDY]
    ubfx w0, w9, #FACE_UP, #1
    b 9f
8:  mov w0, #0
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; DrownedSwimUpGoal: at night, deep in water, up towards sea level. State: u32 stuck
GOALDEF _gl_drowned_up, 0, Ldu_use, Ldu_cont, Ldu_start, Ldu_stop, Ldu_tick
Ldu_cont:
    ldr w9, [x2]
    cbz w9, Ldu_use
    mov w0, #0
    ret
Ldu_use:
    BRIGHT w10
    ldr w11, [x0, #EN_FLAGS]
    cbnz w10, 1f
    tbz w11, #4, 1f
    ADR x9, _ai_world
    ldr w9, [x9, #AW_SEA]
    sub w9, w9, #2
    scvtf d0, w9
    ldr d1, [x0, #EN_POS + 8]
    fcmp d1, d0
    cset w0, mi
    ret
1:  mov w0, #0
    ret
Ldu_start:
    str wzr, [x2]
    ldr w9, [x0, #HD_FLAGS]
    orr w9, w9, #HDF_LAND
    str w9, [x0, #HD_FLAGS]
    ret
Ldu_stop:
    ldr w9, [x0, #HD_FLAGS]
    bic w9, w9, #HDF_LAND
    str w9, [x0, #HD_FLAGS]
    ret
Ldu_tick:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x2
    ADR x9, _ai_world
    ldr w9, [x9, #AW_SEA]
    sub w9, w9, #1
    scvtf d1, w9
    ldp d0, d3, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    fcmp d3, d1
    b.ge 9f
    stp d0, d1, [sp, #32]
    str d2, [sp, #48]
    bl _nav_done
    cbnz w0, 1f
    ldr x9, [x19, #EN_AI]           ; closeToNextPos: within 2 blocks of the path's target
    mov w10, #AI_PATH
    add x9, x9, x10
    ldr w10, [x9, #PH_HAS]
    cbz w10, 9f
    ldp w10, w11, [x9, #PH_TARGET]
    ldr w12, [x9, #PH_TARGET + 8]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #4.0
    fcmp d0, d1
    b.pl 9f
1:  mov x0, x19
    mov w1, #4
    mov w2, #8
    add x3, sp, #32
    add x4, sp, #56
    DCONST d0, 1.5707963267948966
    bl _ai_rand_towards
    cbz w0, 2f
    ldp d0, d1, [sp, #56]
    ldr d2, [sp, #72]
    fmov d3, #1.0
    mov x0, x19
    bl _nav_move_to
    b 9f
2:  mov w9, #1
    str w9, [x20]
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; Ldr_custom(EN*, AI*): the trackers, updateSwimming, and DrownedMoveControl. While it swims the shared
; move control is off. The slow travel under water (Drowned.travelInWater) is missing: entity.s moves
; it like any swimming zombie.
Ldr_custom:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp d8, d9, [sp, #32]
    mov x19, x0
    bl Lz_freeze
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_DROWNED + 1         ; it may be a zombie by now
    b.ne 9f
    ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    mov x0, x19
    bl Ldr_wants
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #4, #1
    and w0, w0, w9
    str w0, [sp, #64]
    cbz w0, 1f
    mov x0, x19
    bl Leye_water
1:  ldr w9, [x19, #HD_FLAGS]
    bfi w9, w0, #13, #1             ; HDF_SWIM
    str w9, [x19, #HD_FLAGS]
    ldr w0, [sp, #64]
    mov w9, #MV_NONE
    cmp w0, #0
    csel w9, w9, wzr, ne            ; MV_GROUND = 0
    str w9, [x20, #AI_MKIND]
    ldr d1, [x19, #EN_VEL + 8]
    cbz w0, 7f
    ldr w9, [x19, #HD_FLAGS]        ; towards land or a higher target
    tbnz w9, #12, 2f
    ldr x0, [x19, #EN_TARGET]
    cbz x0, 3f
    ldr d2, [x19, #EN_POS + 8]
    ADR x9, _ai_player
    ldr d3, [x9, #PV_POS + 8]
    cmp x0, #1
    b.eq 25f
    ldr d3, [x0, #EN_POS + 8]
25: fcmp d3, d2
    b.le 3f
2:  DCONST d2, 0.002
    fadd d1, d1, d2
    str d1, [x19, #EN_VEL + 8]
3:  ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.ne 4f
    mov x0, x19
    bl _nav_done
    cbz w0, 5f
4:  movi d0, #0
    mov x0, x19
    bl _ai_set_speed
    b 9f
5:  ldp d0, d1, [x20, #AI_MW]
    ldr d2, [x20, #AI_MW + 16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d8, d0, d3                 ; x
    fsub d9, d1, d4                 ; y
    fsub d6, d2, d5                 ; z
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    fmul d1, d6, d6
    fadd d0, d0, d1
    fsqrt d0, d0
    fdiv d9, d9, d0
    str d6, [sp, #56]
    fmov d0, d6
    fmov d1, d8
    bl _atan2                       ; Mth.atan2's table is not used here
    DCONST d1, 57.29577951308232
    fmul d0, d0, d1
    fcvt s0, d0
    FCONST s1, 90.0
    fsub s0, s0, s1
    ldr s2, [x19, #EN_YAW]          ; rotlerp(yaw, wanted, 90)
    fsub s0, s0, s2
    FCONST s3, 360.0
    fmov s5, #0.5
    fdiv s4, s0, s3
    fadd s4, s4, s5
    frintm s4, s4
    fmsub s0, s4, s3, s0            ; wrapped to -180..180
    fneg s4, s1
    fmaxnm s0, s0, s4
    fminnm s0, s0, s1
    fadd s0, s2, s0
    fcmp s0, #0.0
    b.pl 6f
    fadd s0, s0, s3
    b 65f
6:  fcmp s0, s3
    b.le 65f
    fsub s0, s0, s3
65: str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_BODYYAW]
    ldr d0, [x20, #AI_MSPD]
    ldr d1, [x20, #AI_SPEEDATTR]
    fmul d0, d0, d1
    fcvt s0, d0
    ldr s1, [x19, #EN_SPEED]
    fsub s0, s0, s1
    fmov s2, #0.125
    fmul s0, s0, s2
    fadd s0, s1, s0
    mov x0, x19
    str s0, [sp, #68]
    fcvt d4, s0
    ldr d6, [sp, #56]
    DCONST d5, 0.005
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL + 16]
    fmul d3, d4, d8
    fmul d3, d3, d5
    fadd d0, d0, d3
    fmul d3, d4, d9
    DCONST d7, 0.1
    fmul d3, d3, d7
    fadd d1, d1, d3
    fmul d3, d4, d6
    fmul d3, d3, d5
    fadd d2, d2, d3
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL + 16]
    ldr s0, [sp, #68]
    bl _ai_set_speed
    b 9f
7:  ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #1, 9f
    DCONST d2, 0.008
    fsub d1, d1, d2
    str d1, [x19, #EN_VEL + 8]
9:  ldp d8, d9, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; ================================================================ turtle eggs
; Lgrief(EN*) -> w0: the mob griefing rule
Lgrief:
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    ubfx w0, w9, #1, #1
    ret
; ZombieAttackTurtleEggGoal: the shared walk to a block, with a counter that starts at 0
GOALDEF _gl_break_egg, GF_MOVE | GF_JUMP | GF_EVERY, Lbe_use, Lbe_cont, Lbe_start, Lbe_stop, Lbe_tick
Lbe_use:
    WRAP _gl_move_block, GL_USE
    br x9
Lbe_cont:
    WRAP _gl_move_block, GL_CONT
    br x9
Lbe_start:
    str wzr, [x0, #HX_EGG]
    WRAP _gl_move_block, GL_START
    br x9
Lbe_stop:
    fmov d0, #1.0                   ; RemoveBlockGoal.stop
    str d0, [x0, #EN_FALL]
    WRAP _gl_move_block, GL_STOP
    cbz x9, 1f
    br x9
1:  ret
Lbe_tick:
    WRAP _gl_move_block, GL_TICK
    br x9

; ================================================================ NBT (entity_nbt.rs)
; Fields of the species only. What every entity, living being and mob has is entity.s's.
; Lput_int(w2 value, x1 name): one int tag on the writer in x20
.macro PUT kind, name, reg
    CSTR x1, "\name"
    sxtw x2, \reg
    mov x0, x20
    bl _nbtw_\kind
.endm
; w0 = the number at \name of the compound in x20, or \default
.macro TAKE name, default
    CSTR x0, "\name"
    mov w1, #\default
    bl Ltake
.endm
Ltake:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w1, [sp, #16]
    mov x2, x0
    mov x1, x20
    add x0, sp, #32
    bl _nbtr_get
    sub w9, w0, #1                  ; byte, short, int, long, float, double
    cmp w9, #5
    b.hi 1f
    add x0, sp, #32
    bl _nbtr_num
    fcvtzs w0, d0
    b 2f
1:  ldr w0, [sp, #16]
2:  ldp x29, x30, [sp], #80
    ret

; Lctime(w0 stored time + 1) -> w9: the saved conversion time, -1 when it is not converting
.macro CTIME out, off
    ldr \out, [x19, #\off]
    sub \out, \out, #1
.endm

; _hostile_nbt_write(EN*, NW*): the species' own tags into the open compound
FN _hostile_nbt_write
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    bl Lspec
    cbz x9, 9f
    ldr w22, [x9, #HS_FLAGS]
    ADR x10, Lspecies
    sub x9, x9, x10
    mov w10, #HS_SIZE
    udiv w21, w9, w10
    cmp w21, #SI_CREEPER
    b.eq 91f
    ldr w9, [x19, #HX_SHIELD]
    cbz w9, 1f                      ; 0 is written over the one it was loaded with
    ldr w10, [x19, #EN_AGE]
    subs w9, w9, w10
    csel w9, wzr, w9, lt
    PUT int, "invulnerable_time", w9
    b 1f
91: ldrsh w9, [x19, #HD_FUSE]
    PUT short, "Fuse", w9
    ldrsb w9, [x19, #HD_RADIUS]
    PUT byte, "ExplosionRadius", w9
    ldr w9, [x19, #HD_FLAGS]
    and w9, w9, #HDF_CHARGED
    PUT byte, "powered", w9
    ldr w9, [x19, #HD_FLAGS]
    ubfx w9, w9, #1, #1
    PUT byte, "ignited", w9
    b 9f
1:  cmp w21, #SI_SKELETON
    b.ne 2f
    CTIME w9, HD_A
    PUT int, "StrayConversionTime", w9
    mov x0, x19
    bl Lin_powder
    ldr w9, [x19, #HD_B]
    cmp w0, #0
    csinv w9, w9, wzr, ne
    PUT int, "FreezingTime", w9
    b 9f
2:  cmp w21, #SI_BOGGED
    b.ne 3f
    ldr w9, [x19, #HD_FLAGS]
    ubfx w9, w9, #7, #1
    PUT byte, "sheared", w9
    b 9f
3:  cmp w21, #SI_SLIME
    ccmp w21, #SI_MAGMACUBE, #4, ne
    b.ne 4f
    ldr w9, [x19, #HD_A]
    cmp w9, #1
    csinc w9, w9, wzr, gt
    sub w9, w9, #1
    PUT int, "Size", w9
    ldr w9, [x19, #HD_FLAGS]
    ubfx w9, w9, #10, #1
    PUT byte, "wasOnGround", w9
    b 9f
4:  cmp w21, #SI_PHANTOM
    b.ne 42f
    ldr w9, [x19, #HD_A]
    PUT int, "size", w9
    ldr x9, [x19, #EN_AI]
    cbz x9, 9f
    ldr w10, [x9, #AI_USER + 40]    ; PN_LOOSE
    cbnz w10, 9f
    add x2, x9, #AI_USER            ; PN_AT
    CSTR x1, "anchor_pos"
    mov w3, #3
    mov x0, x20
    bl _nbtw_ints
    b 9f
42: cmp w21, #SI_ENDERMITE
    b.ne 421f
    ldr w9, [x19, #HD_A]
    PUT int, "Lifetime", w9
    b 9f
421: cmp w21, #SI_GHAST
    b.ne 43f
    ldrsb w9, [x19, #HD_A]
    PUT byte, "ExplosionPower", w9
    b 9f
43: cmp w21, #SI_ELDER
    b.ne 431f
    mov x0, x19
    mov x1, x20
    bl _elder_write
    b 9f
431: cmp w21, #SI_SHULKER
    b.ne 44f
    ldrsb w9, [x19, #HD_B]
    PUT byte, "AttachFace", w9
    ldrsb w9, [x19, #HD_C]
    PUT byte, "Peek", w9
    ldrsb w9, [x19, #HD_A]
    PUT byte, "Color", w9
    b 9f
44: cmp w21, #SI_ENDERMAN
    b.ne 41f
    bl Lput_anger
    ldr w0, [x19, #HD_A]
    cbz w0, 9f
    bl _st_rec                      ; it holds a default state, which is saved as the bare name
    ldrh w0, [x0, #ST_BLOCK]
    bl Lblk_rec
    ldr w0, [x0, #BK_NAME]
    bl _pack_str
    mov x2, x0
    CSTR x1, "carriedBlockState"
    mov x0, x20
    bl _nbtw_string
    b 9f
41: bl Lput_more
    tbz w22, #0, 8f                 ; the zombies
    cmp w21, #SI_ZOMBIE
    ccmp w21, #SI_HUSK, #4, ne
    ccmp w21, #SI_FROSTBITE, #4, ne
    b.ne 5f
    CTIME w9, HD_A
    PUT int, "DrownedConversionTime", w9
    mov x0, x19
    bl Leye_water
    ldr w9, [x19, #HD_B]
    cmp w0, #0
    csinv w9, w9, wzr, ne
    PUT int, "InWaterTime", w9
    cmp w21, #SI_FROSTBITE          ; it does not freeze
    b.eq 7f
    b 6f
5:  cmp w21, #SI_DROWNED
    b.ne 7f
6:  CTIME w9, HD_E
    PUT int, "FrostbiteConversionTime", w9
    mov x0, x19
    bl Lin_powder
    ldr w9, [x19, #HD_D]
    cmp w0, #0
    csinv w9, w9, wzr, ne
    PUT int, "FreezingTime", w9
7:  ldr w9, [x19, #HD_FLAGS]
    ubfx w9, w9, #3, #1
    PUT byte, "CanBreakDoors", w9
    b 81f
8:  cmp w21, #SI_PIGLIN
    ccmp w21, #SI_ZOGLIN, #4, ne
    b.ne 9f
81: ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #7, #1
    PUT byte, "IsBaby", w9
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lput_anger(x19 EN*, x20 NW*): NeutralMob.addPersistentAngerSaveData without angry_at, a UUID nobody here
; knows: the game time the anger ends, -1 when it was stopped, 0 when there was none
Lput_anger:
    SUB
    ldr x9, [x19, #EN_AI]
    mov x2, #0
    cbz x9, 1f
    ldr w10, [x9, #NA_ENDED]
    neg x2, x10
    ldrsw x10, [x9, #NA_LEFT]
    cmp x10, #0
    b.le 1f
    ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    add x2, x9, x10
1:  CSTR x1, "anger_end_time"
    mov x0, x20
    bl _nbtw_long
    RETSUB
; Ltake_anger(x19 EN*, x20 NV*): readPersistentAngerSaveData: what is left of it
Ltake_anger:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    add x0, sp, #16
    mov x1, x20
    CSTR x2, "anger_end_time"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #16
    bl _nbtr_int
    ldr x9, [x19, #EN_AI]
    cbz x9, 9f
    lsr x10, x0, #63
    str w10, [x9, #NA_ENDED]
    cmp x0, #0
    b.le 9f
    ldr x10, [x19, #EN_LEVEL]
    ldr x10, [x10, #LVL_TIME]
    subs x0, x0, x10
    csel x0, x0, xzr, gt
    mov w10, #0x7fffffff
    cmp x0, x10
    csel x0, x0, x10, lt
    str w0, [x9, #NA_LEFT]
9:  ldp x29, x30, [sp], #80
    ret
; Ltake_carried(x19 EN*, x20 NV*): the carried block: a name, or {id or Name, ...} whose properties are left out
Ltake_carried:
    stp x29, x30, [sp, #-208]!
    mov x29, sp
    str wzr, [x19, #HD_A]
    add x0, sp, #16
    mov x1, x20
    CSTR x2, "carriedBlockState"
    bl _nbtr_get
    cbz w0, 9f
    cmp w0, #10
    b.ne 1f
    ldp q0, q1, [sp, #16]
    ldr q2, [sp, #48]
    stp q0, q1, [sp, #160]
    str q2, [sp, #192]
    add x0, sp, #16
    add x1, sp, #160
    CSTR x2, "id"
    bl _nbtr_get
    cbnz w0, 1f
    add x0, sp, #16
    add x1, sp, #160
    CSTR x2, "Name"
    bl _nbtr_get
    cbz w0, 9f
1:  add x0, sp, #16
    add x1, sp, #64
    mov w2, #96
    bl _nbtr_str
    tbnz x0, #63, 9f
    add x0, sp, #64
    bl _st_find
    tbnz w0, #31, 9f
    str w0, [x19, #HD_A]
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #11, 9f                 ; air is no block at all
    str wzr, [x19, #HD_A]
9:  ldp x29, x30, [sp], #208
    ret

; Lload_time(w0 saved) -> w0: -1 not converting = 0, else max(time, 0) + 1
Lload_time:
    cmn w0, #1
    b.eq 1f
    cmp w0, #0
    csel w0, wzr, w0, lt
    add w0, w0, #1
    ret
1:  mov w0, #0
    ret
; Lload_flag(w0 value, w1 HDF bit): sets or clears the bit of x19
Lload_flag:
    ldr w9, [x19, #HD_FLAGS]
    bic w10, w9, w1
    orr w9, w9, w1
    cmp w0, #0
    csel w9, w9, w10, ne
    str w9, [x19, #HD_FLAGS]
    ret

; _hostile_nbt_read(EN*, const NV *compound): a mob read from disk: its AI, and the species' own tags
FN _hostile_nbt_read
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    ldr d0, [x0, #EN_HEALTH]        ; health and its limit, for cubes
    str d0, [sp, #-16]!
    bl Lready
    ldr x22, [sp], #16
    mov x0, x19
    bl Lspec
    cbz x9, 9f
    ldr w10, [x9, #HS_FLAGS]
    tbz w10, #2, 1f
    str x22, [x19, #HX_TMP]
1:  mov w22, w10
    ldr w21, [x19, #HX_SPEC]
    sub w21, w21, #1
    cmp w21, #SI_CREEPER
    b.eq 91f
    TAKE "invulnerable_time", 0
    cmp w0, #0
    b.le 1f
    mov w1, w0
    mov x0, x19
    bl _hostile_shield
    b 1f
91: TAKE "Fuse", 30
    sxth w0, w0
    str w0, [x19, #HD_FUSE]
    TAKE "ExplosionRadius", 3
    sxtb w0, w0
    str w0, [x19, #HD_RADIUS]
    TAKE "powered", 0
    mov w1, #HDF_CHARGED
    bl Lload_flag
    TAKE "ignited", 0
    mov w1, #HDF_IGNITED
    bl Lload_flag
    b 8f
1:  cmp w21, #SI_SKELETON
    b.ne 2f
    TAKE "FreezingTime", 0
    str w0, [x19, #HD_B]
    TAKE "StrayConversionTime", -1
    bl Lload_time
    str w0, [x19, #HD_A]
    b 8f
2:  cmp w21, #SI_BOGGED
    b.ne 3f
    TAKE "sheared", 0
    mov w1, #HDF_SHEARED
    bl Lload_flag
    b 8f
3:  cmp w21, #SI_SLIME
    ccmp w21, #SI_MAGMACUBE, #4, ne
    b.ne 4f
    TAKE "Size", 0
    add w1, w0, #1                  ; setSize clamps to 1..127
    mov x0, x19
    bl Lcube_size
    ldr s1, [x19, #HX_TMP + 4]
    ldr s0, [x19, #HX_TMP]      ; the health the common tags gave, or the new limit
    ldr s2, [x19, #EN_MAXHP]
    fcmp s0, s1
    fminnm s0, s0, s2
    fcsel s0, s2, s0, eq
    str s0, [x19, #EN_HEALTH]
    str xzr, [x19, #HX_TMP]
    TAKE "wasOnGround", 0
    mov w1, #HDF_WASGROUND
    bl Lload_flag
    b 8f
4:  cmp w21, #SI_PHANTOM
    b.ne 42f
    TAKE "size", 0
    mov w1, w0
    mov x0, x19
    bl Lph_size
    bl Ltake_anchor
    b 8f
42: cmp w21, #SI_ENDERMITE
    b.ne 421f
    TAKE "Lifetime", 0
    str w0, [x19, #HD_A]
    b 8f
421: cmp w21, #SI_GHAST
    b.ne 43f
    TAKE "ExplosionPower", 1
    sxtb w0, w0
    str w0, [x19, #HD_A]
    b 8f
43: cmp w21, #SI_ELDER
    b.ne 431f
    mov x0, x19
    mov x1, x20
    bl _elder_read
    b 8f
431: cmp w21, #SI_SHULKER
    b.ne 44f
    bl Lshu_take
    b 8f
44: cmp w21, #SI_ENDERMAN
    b.ne 41f
    bl Ltake_anger
    bl Ltake_carried
    b 8f
41: bl Ltake_more
    tbz w22, #0, 7f
    cmp w21, #SI_ZOMBIEVILLAGER
    ccmp w21, #SI_ZOMBIFIEDPIGLIN, #4, ne
    b.eq 51f
    cmp w21, #SI_ZOMBIE
    ccmp w21, #SI_HUSK, #4, ne
    ccmp w21, #SI_FROSTBITE, #4, ne
    b.ne 5f
    TAKE "InWaterTime", 0
    str w0, [x19, #HD_B]
    TAKE "DrownedConversionTime", -1
    bl Lload_time
    str w0, [x19, #HD_A]
    cmp w21, #SI_FROSTBITE
    b.eq 51f
5:  TAKE "FreezingTime", 0
    str w0, [x19, #HD_D]
    TAKE "FrostbiteConversionTime", -1
    bl Lload_time
    str w0, [x19, #HD_E]
51: TAKE "CanBreakDoors", 0
    mov w1, #HDF_DOORS
    bl Lload_flag
    b 71f
7:  cmp w21, #SI_PIGLIN
    ccmp w21, #SI_ZOGLIN, #4, ne
    b.ne 8f
71: TAKE "IsBaby", 0
    ldr w9, [x19, #EN_FLAGS]
    bic w9, w9, #EF2_BABY
    orr w10, w9, #EF2_BABY
    cmp w0, #0
    csel w9, w10, w9, ne
    str w9, [x19, #EN_FLAGS]
    cmp w21, #SI_ZOGLIN
    b.ne 8f
    mov x0, x19
    bl Lhg_attack
8:  mov x0, x19
    bl Lapply
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; ================================================================ slime and magma cube (cube.rs)
; In AI_USER: the direction it hops in and the wait until the next hop
.set CU_YAW, AI_USER            ; f32
.set CU_AGGR, AI_USER + 4       ; u32
.set CU_DELAY, AI_USER + 8      ; i32
; EN_DATA0 for the model: HD_A size, HD_C squish, HD_D squish a tick ago, HD_E target squish (f32)

; Lcube_magma(x0 EN*) -> flags eq for a magma cube. Clobbers x9.
Lcube_magma:
    ldr w9, [x0, #HX_SPEC]
    cmp w9, #SI_MAGMACUBE + 1
    ret
; Lcube_size(EN*, w1 size): AbstractCubeMob.setSize without the healing: size, health limit, attack
; and a magma cube's armour. Speed and box follow in Lapply.
Lcube_size:
    SUB
    add w10, w1, w1, lsl #1         ; armour from the size as asked for
    mov w9, #127
    cmp w1, w9
    csel w1, w9, w1, gt
    cmp w1, #1
    csinc w1, w1, wzr, gt
    str w1, [x0, #HD_A]
    mul w9, w1, w1
    scvtf s0, w9
    str s0, [x0, #EN_MAXHP]
    scvtf s0, w1
    str s0, [x0, #HX_ATTACK]
    bl Lcube_magma
    b.ne 1f
    scvtf s0, w10
    str s0, [x0, #E_ARMOR]
1:  RETSUB
; Lcube_heals(EN*, w1 size): setSize(size, true)
Lcube_heals:
    SUB
    bl Lcube_size
    ldr s0, [x0, #EN_MAXHP]
    str s0, [x0, #EN_HEALTH]
    RETSUB
; _cube_sized(EN*, w1 size): setSize for a slime somebody else made: size, health, attack, box and speed. potfx.s
FN _cube_sized
    SUB
    bl Lcube_heals
    bl Lapply
    RETSUB
; Lcube_harms(EN*) -> w0 1: AbstractCubeMob.isDealsDamage: not the smallest slime
Lcube_harms:
    ldr w9, [x0, #HX_SPEC]
    ldr w10, [x0, #HD_A]
    cmp w10, #1
    cset w0, gt
    cmp w9, #SI_MAGMACUBE + 1
    csinc w0, w0, wzr, ne
    ret
; Lcube_init(EN*, AI*), end of _ai_new: it never looks up or down, and starts towards its yaw
Lcube_init:
    str wzr, [x1, #AI_HEADX]
    ldr s0, [x0, #EN_YAW]           ; 180 * yaw / (float) PI, as vanilla has it
    mov w9, #180
    scvtf s1, w9
    fmul s0, s1, s0
    FCONST s1, 3.14159274
    fdiv s0, s0, s1
    str s0, [x1, #CU_YAW]
    ret

; finalizeSpawn and setSpawnSize: 1, 2 or 4
Lfin_cube:
    SUB
    bl Lfin_mob
    RINT x21, 3
    stp x0, xzr, [sp, #-16]!
    cmp w0, #2
    b.ge 1f
    RFLOAT x21
    fmov s1, #0.5
    fmul s1, s1, s8
    fcmp s0, s1
    b.pl 1f
    ldr w9, [sp]
    add w9, w9, #1
    str w9, [sp]
1:  ldp x9, x10, [sp], #16
    mov w1, #1
    lsl w1, w1, w9
    mov x0, x19
    bl Lcube_heals
    RETSUB

; Lrand_tri(x0 LR*) -> s0: (nextFloat - nextFloat) * 0.2 + 1
Lrand_tri:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _lr_float
    str s0, [sp, #24]
    mov x0, x19
    bl _lr_float
    ldr s1, [sp, #24]
    fsub s0, s1, s0
    FCONST s1, 0.2
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lcube_sound(x19 EN*, w1 index of the big slime's sound, s4 pitch): the small slime's, magma cube's
; and small magma cube's sounds follow it
Lcube_sound:
    ldr w9, [x19, #HD_A]
    cmp w9, #1
    cinc w1, w1, le
    csinc w9, w9, wzr, gt
    scvtf s3, w9
    FCONST s0, 0.4
    fmul s3, s0, s3
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_MAGMACUBE + 1
    add w9, w1, #2
    csel w1, w9, w1, eq
    mov x0, x19
    b Lsound

; Lcube_move(EN*, AI*): CubeMobMoveControl.tick
Lcube_move:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d9, [sp, #32]
    mov x19, x0
    mov x20, x1
    ldr s9, [x19, #EN_YAW]          ; rotlerp(yaw, wanted, 90)
    ldr s0, [x20, #CU_YAW]
    fsub s0, s0, s9
    bl Lwrap
    mov w9, #90
    scvtf s1, w9
    fminnm s0, s0, s1
    fneg s1, s1
    fmaxnm s0, s0, s1
    fadd s0, s9, s0
    mov w9, #360
    scvtf s1, w9
    fcmp s0, #0.0
    b.mi 1f
    fcmp s0, s1
    b.le 2f
    fneg s1, s1
1:  fadd s0, s0, s1
2:  str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_HEADYAW]
    str s0, [x19, #EN_BODYYAW]
    ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.eq 3f
    str wzr, [x19, #EN_MOVE + 8]
    b 9f
3:  mov w9, #MOP_WAIT
    str w9, [x20, #AI_MOP]
    ldr d0, [x20, #AI_MSPD]
    ldr d1, [x20, #AI_SPEEDATTR]
    fmul d0, d0, d1
    fcvt s0, d0
    str s0, [x19, #EN_SPEED]
    str s0, [x19, #EN_MOVE + 8]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #1, 9f
    ldr w9, [x20, #CU_DELAY]
    sub w10, w9, #1
    str w10, [x20, #CU_DELAY]
    cmp w9, #0
    b.gt 5f
    RINT_OWN 20
    add w0, w0, #10
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_MAGMACUBE + 1
    lsl w9, w0, #2
    csel w0, w9, w0, eq
    ldr w9, [x20, #CU_AGGR]
    cbz w9, 4f
    mov w9, #3
    sdiv w0, w0, w9
4:  str w0, [x20, #CU_DELAY]
    mov x0, x19
    bl _ai_jump
    mov x0, x19
    bl Lcube_magma
    b.ne 6f
    ldr w9, [x19, #EN_FLAGS]        ; MagmaCube.jumpFromGround: size * 0.1F more. The living tick jumps
    mov w10, #EF2_INWATER | EF2_INLAVA ; right after this and keeps the greater speed.
    tst w9, w10
    b.ne 6f
    mov x0, x19
    bl _ent_jump
    ldr d0, [x19, #EN_VEL + 8]
    fcvt s0, d0
    ldr w9, [x19, #HD_A]
    scvtf s1, w9
    FCONST s2, 0.1
    fmul s1, s1, s2
    fadd s0, s0, s1
    fcvt d0, s0
    str d0, [x19, #EN_VEL + 8]
6:
    add x0, x19, #EN_RNG
    bl Lrand_tri
    FCONST s1, 1.4
    FCONST s2, 0.8
    ldr w9, [x19, #HD_A]
    cmp w9, #1
    fcsel s1, s1, s2, le
    fmul s4, s0, s1
    mov w1, #S_CJUMP
    bl Lcube_sound
    b 9f
5:  str wzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE + 8]
    str wzr, [x19, #EN_SPEED]
9:  ldr d9, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; Lwrap(s0 degrees) -> s0 in -180 up to but not 180 (Mth.wrapDegrees)
Lwrap:
    SUB
    mov w9, #360
    scvtf s1, w9
    bl _fmodf
    mov w9, #360
    scvtf s1, w9
    mov w9, #180
    scvtf s2, w9
    fcmp s0, s2
    fsub s3, s0, s1
    fcsel s0, s3, s0, ge
    fneg s2, s2
    fcmp s0, s2
    fadd s3, s0, s1
    fcsel s0, s3, s0, mi
    RETSUB

; CubeMobFloatGoal
GOALDEF _gl_cube_float, GF_JUMP | GF_MOVE | GF_EVERY, Lcf_use, 0, 0, 0, Lcf_tick
Lcf_use:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER | EF2_INLAVA
    cset w0, ne
    ret
Lcf_tick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    add x0, x0, #EN_RNG
    bl _lr_float
    FCONST s1, 0.8
    fcmp s0, s1
    b.pl 1f
    mov x0, x19
    bl _ai_jump
1:  mov w9, #MOP_MOVE
    str w9, [x20, #AI_MOP]
    DCONST d0, 1.2
    str d0, [x20, #AI_MSPD]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; CubeMobAttackGoal: faces the target and hops at it, for reducedTickDelay(300) ticks. State: i32 left.
GOALDEF _gl_cube_attack, GF_LOOK | GF_EVERY, Lca_use, Lca_cont, Lca_start, 0, Lca_tick
Lca_start:
    mov w9, #150
    str w9, [x2]
    ret
Lca_cont:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    bl Lca_use
    ldr x2, [sp, #16]
    cbz w0, 1f
    ldr w9, [x2]
    sub w9, w9, #1
    str w9, [x2]
    cmp w9, #0
    cset w0, gt
1:  ldp x29, x30, [sp], #32
    ret
; -> w0 1 while the target is alive and no creative or hidden player
Lca_use:
    stp x29, x30, [sp, #-16 - TI_SIZE]!
    mov x29, sp
    ldr x0, [x0, #EN_TARGET]
    add x1, sp, #16
    bl _ai_info
    cbz w0, 1f
    ldr w9, [sp, #16 + TI_FLAGS]
    and w0, w9, #TIF_ALIVE
    tbz w9, #1, 1f
    tst w9, #TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN
    csel w0, w0, wzr, eq
1:  ldp x29, x30, [sp], #16 + TI_SIZE
    ret
Lca_tick:
    stp x29, x30, [sp, #-32 - TI_SIZE]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    ldr x0, [x0, #EN_TARGET]
    add x1, sp, #32
    bl _ai_info
    cbz w0, 1f
    mov x0, x19
    ldr d0, [sp, #32 + TI_POS]
    ldr d1, [sp, #32 + TI_EYEY]
    ldr d2, [sp, #32 + TI_POS + 16]
    fmov s3, #10.0
    fmov s4, #10.0
    bl _ai_turn_to
1:  mov x0, x19
    bl Lcube_harms
    ldr w9, [x19, #EN_YAW]
    str w9, [x20, #CU_YAW]
    str w0, [x20, #CU_AGGR]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32 + TI_SIZE
    ret

; CubeMobRandomDirectionGoal. State: f32 degrees, i32 ticks (every other tick) until the next.
GOALDEF _gl_cube_turn, GF_LOOK, Lcd_use, 0, 0, 0, Lcd_tick
Lcd_use:
    ldr x9, [x0, #EN_TARGET]
    cbnz x9, 1f
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #EF2_GROUND | EF2_INWATER | EF2_INLAVA
    tst w9, w10
    b.eq 2f
    mov w0, #1
    ret
1:  mov w0, #0
    ret
2:  mov w1, #X_LEVITATION
; Lhas_effect(EN*, w1 index into Leffects) -> w0 1
Lhas_effect:
    ADR x9, Leffects
    ldr w1, [x9, w1, uxtw #2]
    ldr w9, [x0, #E_NEFF]
    add x10, x0, #E_EFF
1:  cbz w9, 2f
    ldr w11, [x10], #EI_SIZE
    sub w9, w9, #1
    cmp w11, w1
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
Lcd_tick:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr w9, [x21, #4]
    subs w9, w9, #1
    str w9, [x21, #4]
    b.gt 1f
    RINT_OWN 60
    add w0, w0, #41                 ; reducedTickDelay(40 + n)
    lsr w0, w0, #1
    str w0, [x21, #4]
    RINT_OWN 360
    scvtf s0, w0
    str s0, [x21]
1:  ldr w9, [x21]
    str w9, [x20, #CU_YAW]
    str wzr, [x20, #CU_AGGR]
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; CubeMobKeepOnJumpingGoal. Riding is missing, so it always may.
GOALDEF _gl_cube_hop, GF_JUMP | GF_MOVE, Lch_use, 0, 0, 0, Lch_tick
Lch_use:
    mov w0, #1
    ret
Lch_tick:
    mov w9, #MOP_MOVE
    str w9, [x1, #AI_MOP]
    fmov d0, #1.0
    str d0, [x1, #AI_MSPD]
    ret
; Lcube_level(EN*) -> w0 1 when the player is at most 4 blocks higher or lower
Lcube_level:
    ADR x9, _ai_player
    ldr d0, [x9, #PV_POS + 8]
    ldr d1, [x0, #EN_POS + 8]
    fabd d0, d0, d1
    fmov d1, #4.0
    fcmp d0, d1
    cset w0, ls
    ret

; Lcube_post(EN*): AbstractCubeMob.tick: squish, landing, and what it touches is hurt
Lcube_post:
    stp x29, x30, [sp, #-240]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    ldr s0, [x19, #HD_C]            ; squish += (target - squish) * 0.5
    str s0, [x19, #HD_D]
    ldr s1, [x19, #HD_E]
    fsub s1, s1, s0
    fmov s2, #0.5
    fmul s1, s1, s2
    fadd s0, s0, s1
    str s0, [x19, #HD_C]
    ldr w20, [x19, #EN_FLAGS]
    ldr w21, [x19, #HD_FLAGS]
    ubfx w9, w20, #1, #1            ; on the ground, and a tick ago
    ubfx w10, w21, #10, #1
    bfi w21, w9, #10, #1
    str w21, [x19, #HD_FLAGS]
    cmp w9, w10
    b.eq 5f
    cbz w9, 4f
    ldr s0, [x19, #EN_WIDTH]        ; two draws for each of width * 2 * 16 crumbs, which are not shown
    mov w9, #32
    scvtf s1, w9
    fmul s0, s0, s1
    fcvtps w22, s0
2:  cmp w22, #0
    b.le 3f
    add x0, x19, #EN_RNG
    bl _lr_float
    add x0, x19, #EN_RNG
    bl _lr_float
    sub w22, w22, #1
    b 2b
3:  add x0, x19, #EN_RNG
    bl Lrand_tri
    FCONST s1, 0.8
    fdiv s4, s0, s1
    mov w1, #S_CSQUISH
    bl Lcube_sound
    fmov s0, #-0.5
    str s0, [x19, #HD_E]
    b 5f
4:  fmov s0, #1.0
    str s0, [x19, #HD_E]
5:  FCONST s1, 0.6
    FCONST s2, 0.9
    mov x0, x19
    bl Lcube_magma
    fcsel s1, s2, s1, eq
    ldr s0, [x19, #HD_E]
    fmul s0, s0, s1
    str s0, [x19, #HD_E]
    tbz w20, #0, 9f
    bl Lcube_harms
    cbz w0, 9f
    ldp s6, s7, [x19, #EN_WIDTH]    ; its box
    fmov s0, #0.5
    fmul s6, s6, s0
    fcvt d6, s6
    fcvt d7, s7
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    fsub d3, d0, d6
    fadd d0, d0, d6
    fsub d4, d2, d6
    fadd d2, d2, d6
    fadd d5, d1, d7
    stp d3, d1, [sp, #64]
    stp d4, d0, [sp, #80]
    stp d5, d2, [sp, #96]
    ADR x9, _ai_player              ; Player.touch: its box grown by 1, 0.5, 1
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #TIF_ALIVE | TIF_PRESENT | TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN
    and w10, w10, w11
    mov w11, #TIF_ALIVE | TIF_PRESENT
    cmp w10, w11
    b.ne 7f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, x11
    b.ne 7f
    fmov d6, #1.0
    fmov d7, #0.5
    ldp d16, d17, [x9, #PV_BOX]
    ldp d18, d19, [x9, #PV_BOX + 16]
    ldp d20, d21, [x9, #PV_BOX + 32]
    fsub d16, d16, d6
    fsub d17, d17, d7
    fsub d18, d18, d6
    fadd d19, d19, d6
    fadd d20, d20, d7
    fadd d21, d21, d6
    fcmp d3, d19
    b.pl 7f
    fcmp d0, d16
    b.le 7f
    fcmp d1, d20
    b.pl 7f
    fcmp d5, d17
    b.le 7f
    fcmp d4, d21
    b.pl 7f
    fcmp d2, d18
    b.le 7f
    mov x0, #1
    bl Lcube_deal
7:  ADR x9, Ltl_golem               ; AbstractCubeMob.push: iron golems it touches
    ldp w9, w22, [x9]
    cbz w9, 9f
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #64
    add x2, sp, #112
    mov w3, #16
    bl _ent_in_box
    mov w20, w0
    add x21, sp, #112
8:  cbz w20, 9f
    ldr x0, [x21], #8
    sub w20, w20, #1
    ldr w9, [x0, #EN_TYPE]
    cmp w9, w22
    b.ne 8b
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 8b
    bl Lcube_deal
    b 8b
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #240
    ret
; Lcube_deal(x0 who, x19 EN*): AbstractCubeMob.dealDamage
Lcube_deal:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov x20, x0
    mov x1, x0
    mov x0, x19
    bl _ai_in_reach
    cbz w0, 9f
    mov x0, x19
    mov x1, x20
    bl _ai_sees
    cbz w0, 9f
    ldr s0, [x19, #HX_ATTACK]
    mov x0, x19
    bl Lcube_magma
    fmov s1, #2.0
    fadd s1, s0, s1
    fcsel s0, s1, s0, eq
    ADR x9, Ldmg_mob
    ldr w1, [x9]
    mov x0, x20
    mov x2, x19
    bl Lhurt_who
    cbz w0, 9f
    add x0, x19, #EN_RNG
    bl Lrand_tri
    fmov s4, s0
    fmov s3, #1.0
    mov x0, x19
    mov w1, #S_CATTACK
    bl Lsound
9:  ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lcube_split(EN*): AbstractCubeMob.remove of a dead body: 2 to 4 cubes of half the size, from its own
; random. They take its name and flags (conversion.rs common).
Lcube_split:
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    ldr w22, [x19, #HD_A]
    cmp w22, #1
    b.le 9f
    asr w22, w22, #1
    RINT_OWN 3
    add w20, w0, #2
    mov w21, #0
1:  ldr s0, [x19, #EN_WIDTH]
    fmov s1, #0.5
    fmul s0, s0, s1
    and w9, w21, #1
    lsr w10, w21, #1
    scvtf s2, w9
    scvtf s3, w10
    fsub s2, s2, s1
    fsub s3, s3, s1
    fmul s2, s2, s0
    fmul s3, s3, s0
    fcvt d4, s2
    fcvt d6, s3
    fcvt d5, s1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    fadd d0, d0, d4
    fadd d1, d1, d5
    fadd d2, d2, d6
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x19, #EN_TYPE]
    bl _ent_spawn
    str x0, [sp, #48]
    cbz x0, 2f
    bl Lready
    ldr x0, [sp, #48]
    ldr w9, [x19, #EN_ABSORB]       ; ConversionType.convertCommon
    str w9, [x0, #EN_ABSORB]
    ldr w9, [x19, #EN_INVUL]
    str w9, [x0, #EN_INVUL]
    ldr w9, [x19, #E_NEFF]
    str w9, [x0, #E_NEFF]
    ldp q0, q1, [x19, #E_EFF]
    stp q0, q1, [x0, #E_EFF]
    ldp q0, q1, [x19, #E_EFF + 32]
    stp q0, q1, [x0, #E_EFF + 32]
    ldp q0, q1, [x19, #E_EFF + 64]
    stp q0, q1, [x0, #E_EFF + 64]
    ldp q0, q1, [x19, #E_EFF + 96]
    stp q0, q1, [x0, #E_EFF + 96]
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x0, #EN_FLAGS]
    mov w11, #EF2_PERSIST | EF2_NOGRAV
    and w9, w9, w11
    orr w10, w10, w9
    str w10, [x0, #EN_FLAGS]
    ldr w9, [x19, #E_PF]
    ldr w10, [x0, #E_PF]
    mov w11, #PF_NOAI | PF_INVULN | PF_SILENT
    and w9, w9, w11
    orr w10, w10, w9
    str w10, [x0, #E_PF]
    ldr w9, [x19, #HD_FLAGS]
    and w9, w9, #HDF_LEFT
    str w9, [x0, #HD_FLAGS]
    mov w1, w22
    bl Lcube_heals
    mov x0, x19
    ldr x1, [sp, #48]
    bl _name_copy
    ldr x0, [sp, #48]
    bl Lapply
2:  add x0, x19, #EN_RNG            ; the draw comes even when there was no room
    bl _lr_float
    mov w9, #360
    scvtf s1, w9
    fmul s0, s0, s1
    ldr x0, [sp, #48]
    cbz x0, 3f
    str s0, [x0, #EN_YAW]
    str s0, [x0, #EN_HEADYAW]
    str s0, [x0, #EN_BODYYAW]
    str s0, [x0, #EN_PYAW]
    str s0, [x0, #EN_PHEADYAW]
    str s0, [x0, #EN_PBODYYAW]
3:  add w21, w21, #1
    cmp w21, w20
    b.ne 1b
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #96
    ret

; ================================================================ enderman (enderman.rs)
; Langer_stop(x19 EN*, x20 AI*): stopBeingAngry
Langer_stop:
    SUB
    stp xzr, xzr, [x20, #AI_HURTBY]
    ldr w9, [x19, #EN_AGE]
    str w9, [x20, #AI_HURTBYAGE]
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    str wzr, [x20, #NA_LEFT]
    str xzr, [x20, #NA_AT]
    str xzr, [x20, #NA_AT + 8]
    mov w9, #1
    str w9, [x20, #NA_ENDED]
    RETSUB

; _hostile_forgive(EN*): NeutralMob.playerDied of an enderman or a zombified piglin: neither after the player nor angry at them
; any more (ai.rs forgives_dead_player, forgive_dead_player)
FN _hostile_forgive
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    ldr x9, [x19, #EN_TARGET]
    ldr x10, [x20, #NA_AT]
    cmp x9, #1
    ccmp x10, #1, #4, ne
    b.ne 9f
    bl Langer_stop
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Langer(EN*, AI*): update_persistent_anger: 400 + nextInt(381) ticks from its own random while it has a
; target, counting down after that
Langer:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    add x0, x20, #NA_AT
    bl _ai_who
    mov x21, x0
    ldr x22, [x19, #EN_TARGET]
    cmp x22, #1
    b.ls 1f
    ldr w9, [x22, #EN_FLAGS]        ; a dead mob it was angry at
    tbnz w9, #0, 2f
    cmp x21, x22
    b.eq 8f
    b 2f
1:  b.ne 2f                         ; nobody
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    mov w10, #TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN
    tst w9, w10
    csel x22, x22, xzr, eq
2:  cbz x22, 3f
    add x0, x20, #NA_AT
    mov x1, x22
    bl _ai_remember
    RINT_OWN 381
    add w0, w0, #400
    str w0, [x20, #NA_LEFT]
    str wzr, [x20, #NA_ENDED]
    b 4f
3:  ldr w9, [x20, #NA_LEFT]
    cmp w9, #0
    b.le 31f
    sub w9, w9, #1
    str w9, [x20, #NA_LEFT]
31: cbz x21, 4f
    cbz w9, 8f
4:  cmp x21, #1
    b.ne 9f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tbz w9, #8, 9f                  ; TIF_PRESENT
    mov w10, #TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN
    tst w9, w10
    b.ne 8f
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    cbnz w9, 9f
8:  bl Langer_stop
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Langry(EN*) -> w0 1 when it is angry at the player: neutral_anger.rs angry_at_player
Langry:
    ldr x9, [x0, #EN_AI]
    mov w0, #0
    cbz x9, 9f
    ldr x10, [x9, #NA_AT]
    cmp x10, #1
    b.eq 1f
    cbnz x10, 9f
    ldr w10, [x9, #NA_LEFT]
    cmp w10, #0
    b.le 9f
    ADR x11, _ai_world
    ldr w11, [x11, #AW_FLAGS]
    ubfx w0, w11, #2, #1            ; AWF_UNIANGER
    ret
1:  mov w0, #1
9:  ret

; Lplayer_d2(EN*) -> d0 squared distance to the player's feet, w9 PV_FLAGS. Keeps x0.
Lplayer_d2:
    ADR x9, _ai_player
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    ldp d3, d4, [x9, #PV_POS]
    ldr d5, [x9, #PV_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ldr w9, [x9, #PV_FLAGS]
    ret

; Lstared(EN*) -> w0 1 when the player looks at its eyes: stared_at. _hostile_gaze = the player wears
; something of #gaze_disguise_equipment on the head.
Lstared:
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ADR x20, _ai_player
    ldr w9, [x20, #PV_FLAGS]
    tbz w9, #0, 8f
    tbz w9, #8, 8f
    tbnz w9, #4, 8f
    ADR x9, _hostile_gaze
    ldr w9, [x9]
    cbnz w9, 8f
    add x0, sp, #32
    ldr s0, [x20, #PV_PITCH]
    ldr s1, [x20, #PV_YAW]
    bl _jm_look
    mov x0, x19
    bl Leye                         ; d0 x, d2 z, d3 eye y
    ldp d4, d5, [x20, #PV_POS]
    ldr d6, [x20, #PV_POS + 16]
    ldr d5, [x20, #PV_EYEY]
    stp d4, d5, [sp, #32 + 24]      ; the player's eyes, for the line of sight
    str d6, [sp, #32 + 40]
    ldr x0, [x19, #EN_LEVEL]
    fsub d16, d0, d4
    fsub d17, d3, d5
    fsub d18, d2, d6
    fmul d19, d16, d16
    fmul d20, d17, d17
    fmul d21, d18, d18
    fadd d19, d19, d20
    fadd d19, d19, d21
    fsqrt d19, d19
    DCONST d20, 1.0e-6
    fcmp d19, d20
    b.mi 8f
    ldp d21, d22, [sp, #32]
    ldr d23, [sp, #48]
    fmul d21, d21, d16
    fmul d22, d22, d17
    fmul d23, d23, d18
    fadd d21, d21, d22
    fadd d21, d21, d23
    fdiv d21, d21, d19
    DCONST d20, 0.025
    fdiv d20, d20, d19
    fmov d22, #1.0
    fsub d20, d22, d20
    fcmp d21, d20
    b.le 8f
    sub sp, sp, #32
    stp d0, d3, [sp]
    str d2, [sp, #16]
    add x1, sp, #32 + 32 + 24
    mov x2, sp
    mov w3, #0
    bl _ai_clear
    add sp, sp, #32
    b 9f
8:  mov w0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #96
    ret

; Lteleport(EN*, d0 x, d1 y, d2 z) -> w0 1 when it stands there now: living.rs random_teleport and
; enderman.rs teleport_to. The world border, boats in the way and event 46 (particles) are missing.
Lteleport:
    ENTER 64
    mov x19, x0
    ldr x20, [x0, #EN_LEVEL]
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    mov x0, x20
    mov w1, w21
    mov w2, w23
    bl _lvl_loaded
    cbz w0, 8f
1:  ldr w9, [x20, #LVL_MINY]        ; down to a block it may stand on
    cmp w22, w9
    b.le 8f
    sub w22, w22, #1
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    mov x24, x0
    ldrh w1, [x0, #ST_BLOCK]
    TAG w0, T_LANDS
    bl _tag_has
    cbnz w0, 2f
    fmov d0, #1.0
    fsub d9, d9, d0
    b 1b
2:  ldrh w1, [x24, #ST_BLOCK]
    TAG w0, T_NOLAND
    bl _tag_has
    cbnz w0, 8f
    ldrb w28, [x24, #ST_FLUID]
    ldp s0, s1, [x19, #EN_WIDTH]
    fcvt d0, s0
    fmov d2, #0.5
    fmul d0, d0, d2
    fcvt d1, s1
    fsub d3, d8, d0
    fsub d4, d10, d0
    fadd d5, d8, d0
    fadd d6, d9, d1
    fadd d7, d10, d0
    stp d3, d9, [sp]
    stp d4, d5, [sp, #16]
    stp d6, d7, [sp, #32]
    mov x0, x20
    mov x1, sp
    bl Lbox_free
    cbz w0, 8f
    ldp d3, d4, [sp]                ; no fluid and no refused block in it, ends included
    ldp d5, d6, [sp, #16]
    fcvtms w24, d3
    fcvtms w9, d4
    str w9, [sp, #48]
    fcvtms w9, d5
    str w9, [sp, #52]
3:  ldr w26, [sp, #48]
4:  ldr w27, [sp, #52]
5:  mov x0, x20
    mov w1, w24
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cbnz w9, 8f
    ldrh w1, [x0, #ST_BLOCK]
    TAG w0, T_NOLAND
    bl _tag_has
    cbnz w0, 8f
    ldp d6, d7, [sp, #32]
    ldr d5, [sp, #24]
    fcvtms w9, d7
    add w27, w27, #1
    cmp w27, w9
    b.le 5b
    fcvtms w9, d6
    add w26, w26, #1
    cmp w26, w9
    b.le 4b
    fcvtms w9, d5
    add w24, w24, #1
    cmp w24, w9
    b.le 3b
    cmp w28, #1                     ; ground that holds water
    b.eq 8f
    ldp d0, d1, [x19, #EN_POS]      ; there. The trail runs from the old block to the new one
    ldr d2, [x19, #EN_POS + 16]
    fcvtms w24, d0
    fcvtms w25, d1
    fcvtms w26, d2
    stp d8, d9, [x19, #EN_POS]
    str d10, [x19, #EN_POS + 16]
    stp d8, d9, [x19, #EN_PREV]
    str d10, [x19, #EN_PREV + 16]
    mov x0, x19
    bl _ent_moved
    mov x0, x19
    bl _nav_stop
    fcvtms w22, d9
    mov w5, #0
    .irp r, 21, 22, 23
    .if \r == 21
    sub w9, w21, w24
    .elseif \r == 22
    sub w9, w22, w25
    .else
    sub w9, w23, w26
    .endif
    mov w10, #127
    cmp w9, w10
    csel w9, w9, w10, lt
    cmn w9, #127
    csneg w9, w9, w10, ge
    add w9, w9, #127
    and w9, w9, #255
    orr w5, w9, w5, lsl #8
    .endr
    mov x0, x20
    mov w1, #2018
    mov w2, w24
    mov w3, w25
    mov w4, w26
    bl _lvl_event
    mov w21, #2
6:  mov x0, x19
    mov w1, #S_ETELE
    fmov s3, #1.0
    fmov s4, #1.0
    bl Lsound
    subs w21, w21, #1
    b.ne 6b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lteleport_any(EN*) -> w0: teleport_random: within 32 blocks each way
Lteleport_any:
    ldr w9, [x0, #EN_FLAGS]
    tbnz w9, #0, 1f
    mov w0, #0
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    stp d9, d10, [sp, #32]
    mov x19, x0
    add x0, x19, #EN_RNG
    bl _lr_double
    bl Lspread64
    ldr d1, [x19, #EN_POS]
    fadd d9, d1, d0
    RINT_OWN 64
    sub w0, w0, #32
    scvtf d0, w0
    ldr d1, [x19, #EN_POS + 8]
    fadd d10, d1, d0
    add x0, x19, #EN_RNG
    bl _lr_double
    bl Lspread64
    ldr d1, [x19, #EN_POS + 16]
    fadd d2, d1, d0
    fmov d0, d9
    fmov d1, d10
    mov x0, x19
    bl Lteleport
    ldp d9, d10, [sp, #32]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; d0 = (d0 - 0.5) * 64
Lspread64:
    fmov d1, #0.5
    fsub d0, d0, d1
    mov w9, #64
    scvtf d1, w9
    fmul d0, d0, d1
    ret

; Lteleport_near(EN*) -> w0: teleport_towards the player: 16 blocks closer, 4 or 8 off
Lteleport_near:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str x19, [sp, #16]
    stp d9, d10, [sp, #32]
    stp d11, d12, [sp, #48]
    mov x19, x0
    ADR x9, _ai_player
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    ldr s3, [x0, #EN_HEIGHT]
    fcvt d3, s3
    fmov d4, #0.5
    fmul d3, d3, d4
    ldr d4, [x9, #PV_POS]
    ldr d5, [x9, #PV_EYEY]
    ldr d6, [x9, #PV_POS + 16]
    fsub d9, d0, d4
    fadd d1, d1, d3
    fsub d10, d1, d5
    fsub d11, d2, d6
    fmul d0, d9, d9
    fmul d1, d10, d10
    fmul d2, d11, d11
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    DCONST d1, 1.0e-9
    fmaxnm d0, d0, d1
    fmov d2, #16.0
    fdiv d9, d9, d0
    fdiv d10, d10, d0
    fdiv d11, d11, d0
    fmul d9, d9, d2
    fmul d10, d10, d2
    fmul d11, d11, d2
    add x0, x19, #EN_RNG
    bl _lr_double
    bl Lspread8
    ldr d1, [x19, #EN_POS]
    fadd d0, d1, d0
    fsub d9, d0, d9
    RINT_OWN 16
    sub w0, w0, #8
    scvtf d0, w0
    ldr d1, [x19, #EN_POS + 8]
    fadd d0, d1, d0
    fsub d10, d0, d10
    add x0, x19, #EN_RNG
    bl _lr_double
    bl Lspread8
    ldr d1, [x19, #EN_POS + 16]
    fadd d0, d1, d0
    fsub d2, d0, d11
    fmov d0, d9
    fmov d1, d10
    mov x0, x19
    bl Lteleport
    ldp d11, d12, [sp, #48]
    ldp d9, d10, [sp, #32]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #64
    ret
Lspread8:
    fmov d1, #0.5
    fsub d0, d0, d1
    fmov d1, #8.0
    fmul d0, d0, d1
    ret

; Lem_pending(EN*): run_pending_teleports: tries until one works
Lem_pending:
    ldr x9, [x0, #EN_AI]
    cbz x9, 9f
    ldr w10, [x9, #EM_TRIES]
    cbz w10, 9f
    str wzr, [x9, #EM_TRIES]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, w10
1:  mov x0, x19
    bl Lteleport_any
    cbnz w0, 2f
    subs w20, w20, #1
    b.ne 1b
2:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret

; Lem_step(EN*): Enderman.aiStep, between the ambient sound and the goals
Lem_step:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lem_pending
    mov x0, x19
    ldr x1, [x0, #EN_AI]
    cbz x1, 1f
    bl Langer
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lem_effects(x19 EN*, x20 AI*): what Enderman.setTarget does, once the goals ran: HDF_ANGRY is the open
; mouth, with 0.15F more speed; the stare sound at most every 400 ticks
Lem_effects:
    ldr x9, [x19, #EN_TARGET]
    ldr w10, [x19, #HD_FLAGS]
    cmp x9, #0
    cset w11, ne
    ubfx w12, w10, #5, #1           ; HDF_ANGRY
    cmp w11, w12
    b.ne 1f
    ret
1:  SUB
    bfi w10, w11, #5, #1
    str w10, [x19, #HD_FLAGS]
    str wzr, [x20, #EM_SINCE]
    tbz w10, #11, 2f                ; HDF_STARED
    ldr w12, [x19, #EN_AGE]
    ldr w13, [x20, #EM_STARE]
    cbz w13, 11f
    add w14, w13, #399
    cmp w12, w14
    b.lt 2f
11: add w12, w12, #1
    str w12, [x20, #EM_STARE]
    SOUNDID w1, S_ESTARE
    tbnz w1, #31, 2f
    mov x0, x19
    stp x1, xzr, [sp, #-16]!
    bl Leye
    ldp x1, xzr, [sp], #16
    fmov d1, d3
    fmov s3, #2.5
    fmov s4, #1.0
    bl _lvl_sound
2:  ldr w10, [x19, #HD_FLAGS]
    tbz w10, #5, 3f
    ldr w9, [x19, #EN_AGE]
    str w9, [x20, #EM_SINCE]
    b 4f
3:  and w10, w10, #~HDF_STARED
    str w10, [x19, #HD_FLAGS]
4:  mov x0, x19
    bl Lapply
    RETSUB

; Lem_custom(EN*, AI*): Enderman.customServerAiStep: 600 ticks after it got its target, bright daylight
; may make it forget and teleport
Lem_custom:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d9, [sp, #32]
    mov x19, x0
    mov x20, x1
    bl Lem_effects
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tbz w9, #0, 9f
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIM]          ; the nether and the end have a fixed time
    cbnz w9, 9f
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x20, #EM_SINCE]
    add w10, w10, #600
    cmp w9, w10
    b.lt 9f
    mov x0, x19
    bl _hostile_brightness
    fmov s9, s0
    fmov s1, #0.5
    fcmp s0, s1
    b.le 9f
    mov x0, x19
    bl Lfeet
    bl _ai_sky
    cbz w0, 9f
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #30.0
    fmul s0, s0, s1
    FCONST s1, 0.4
    fsub s1, s9, s1
    fadd s1, s1, s1
    fcmp s0, s1
    b.pl 9f
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    mov x0, x19
    bl Lteleport_any
9:  bl Lem_effects
    ldr d9, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; getWalkTargetValue of endermen and pillagers: every place is as good
Lwalk_any:
    movi d0, #0
    ret

; EndermanFreezeWhenLookedAt
GOALDEF _gl_ender_freeze, GF_JUMP | GF_MOVE, Lef_use, 0, Lef_start, 0, Lef_tick
Lef_use:
    ldr x9, [x0, #EN_TARGET]
    cmp x9, #1
    b.ne 1f
    SUB
    bl Lplayer_d2
    ldp x29, x30, [sp], #16
    mov w10, #256
    scvtf d1, w10
    fcmp d0, d1
    b.gt 1f
    b Lstared
1:  mov w0, #0
    ret
Lef_start:
    b _nav_stop
Lef_tick:
    ADR x9, _ai_player
    ldr d0, [x9, #PV_POS]
    ldr d1, [x9, #PV_EYEY]
    ldr d2, [x9, #PV_POS + 16]
    b _ai_look_at

; EndermanLookForPlayerGoal. State: u32 pending, i32 aggro time, i32 teleport time.
GOALDEF _gl_ender_look, GF_TARGET, Lel_use, Lel_cont, Lel_start, Lel_stop, Lel_tick
; Lel_anger(EN*) -> w0: isAngerInducing: it is stared at, or angry at the player
Lel_anger:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lstared
    cbnz w0, 1f
    mov x0, x19
    bl Langry
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lel_use:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x2
    bl Lplayer_d2
    mov w10, #TIF_ALIVE | TIF_PRESENT | TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN
    and w9, w9, w10
    cmp w9, #TIF_ALIVE | TIF_PRESENT
    b.ne 8f
    ADR x9, _ai_player
    ldr x9, [x9, #PV_LEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cmp x9, x10
    b.ne 8f
    ldr d1, [x19, #HX_FOLLOW]
    fmul d1, d1, d1
    fcmp d0, d1
    b.gt 8f
    mov x0, x19
    bl Lel_anger
    cbz w0, 8f
    mov x0, x19
    mov x1, #1
    bl _ai_sees
    b 9f
8:  mov w0, #0
9:  str w0, [x20]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lel_start:
    mov w9, #3                      ; reducedTickDelay(5)
    stp w9, wzr, [x2, #4]
    ldr w9, [x0, #HD_FLAGS]
    orr w9, w9, #HDF_STARED
    str w9, [x0, #HD_FLAGS]
    ret
Lel_stop:
    str wzr, [x2]
    mov x1, #0
    b _ai_set_target
Lel_cont:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tbz w9, #8, 8f
    tbnz w9, #4, 8f
    ldr w10, [x2]
    cbz w10, 1f
    bl Lel_anger
    cbz w0, 9f
    ADR x9, _ai_player
    mov x0, x19
    ldr d0, [x9, #PV_POS]
    ldr d1, [x9, #PV_EYEY]
    ldr d2, [x9, #PV_POS + 16]
    fmov s3, #10.0
    fmov s4, #10.0
    bl _ai_turn_to
    mov w0, #1
    b 9f
1:  and w9, w9, #TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR | TIF_PLAYER
    and w9, w9, #~TIF_PLAYER
    cmp w9, #TIF_ALIVE
    b.ne 8f
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #1
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lel_tick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x2
    ldr w9, [x2]
    cbz w9, 1f
    ldr w9, [x2, #4]
    subs w9, w9, #1
    str w9, [x2, #4]
    b.gt 9f
    str wzr, [x2]
    mov x1, #1
    bl _ai_set_target
    b 9f
1:  ldr x9, [x0, #EN_TARGET]
    cmp x9, #1
    b.ne 9f
    bl Lstared
    cbz w0, 2f
    mov x0, x19
    bl Lplayer_d2
    fmov d1, #16.0
    fcmp d0, d1
    b.pl 11f
    bl Lteleport_any
11: str wzr, [x20, #8]
    b 9f
2:  mov x0, x19
    bl Lplayer_d2
    mov w9, #256
    scvtf d1, w9
    fcmp d0, d1
    b.le 9f
    ldr w9, [x20, #8]
    add w10, w9, #1
    str w10, [x20, #8]
    cmp w9, #15                     ; reducedTickDelay(30)
    b.lt 9f
    bl Lteleport_near
    cbz w0, 9f
    str wzr, [x20, #8]
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lfrac(x19 EN*, d0 offset below, d1 span, w2 offset of the axis in EN) -> w0 floor(pos - d0 + nextDouble * d1)
Lfrac:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr d2, [x19, w2, uxtw]
    fsub d0, d2, d0
    stp d0, d1, [sp, #16]
    add x0, x19, #EN_RNG
    bl _lr_double
    ldp d2, d1, [sp, #16]
    fmul d0, d0, d1
    fadd d0, d2, d0
    fcvtms w0, d0
    ldp x29, x30, [sp], #32
    ret

; EndermanTakeBlockGoal
GOALDEF _gl_ender_take, 0, Let_use, 0, 0, 0, Let_tick
Let_use:
    ldr w9, [x0, #HD_A]
    mov w10, #10                    ; reducedTickDelay(20)
Lone_in:
    cbnz w9, 8f
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tbz w9, #1, 8f                  ; AWF_GRIEF
    SUB
    add x0, x0, #EN_RNG
    mov w1, w10
    bl _lr_bound
    cmp w0, #0
    cset w0, eq
    RETSUB
8:  mov w0, #0
    ret
Let_tick:
    stp x29, x30, [sp, #-144]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str x23, [sp, #48]
    mov x19, x0
    fmov d0, #2.0
    fmov d1, #4.0
    mov w2, #EN_POS
    bl Lfrac
    mov w20, w0
    movi d0, #0
    fmov d1, #3.0
    mov w2, #EN_POS + 8
    bl Lfrac
    mov w21, w0
    fmov d0, #2.0
    fmov d1, #4.0
    mov w2, #EN_POS + 16
    bl Lfrac
    mov w22, w0
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    bl _st_rec
    ldrh w23, [x0, #ST_BLOCK]
    mov w1, w23
    TAG w0, T_HOLD
    bl _tag_has
    cbz w0, 9f
    ldr d0, [x19, #EN_POS]          ; from its column at the block's height to the block
    ldr d2, [x19, #EN_POS + 16]
    frintm d0, d0
    frintm d2, d2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    scvtf d1, w21
    fadd d1, d1, d3
    scvtf d4, w20
    fadd d4, d4, d3
    scvtf d6, w22
    fadd d6, d6, d3
    ldr x9, [x19, #EN_LEVEL]
    str x9, [sp, #56]
    stp d0, d1, [sp, #64]
    stp d2, d4, [sp, #80]
    stp d1, d6, [sp, #96]
    stp w20, w21, [sp, #112]
    str w22, [sp, #120]
    add x0, sp, #64
    add x1, sp, #88
    ADR x2, Lclip
    add x3, sp, #56
    bl _ray_traverse
    cmp w0, #1
    b.eq 9f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, #0
    mov w5, #UPD_ALL
    bl _lvl_set
    tbnz w0, #31, 9f
    mov w0, w23                     ; it holds the block's default state
    bl Lblk_rec
    ldr w9, [x0, #BK_DEFAULT]
    str w9, [x19, #HD_A]
9:  ldr x23, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #144
    ret
; Lclip(ctx, w1 x, w2 y, w3 z) -> 1 when the outline of the block there is on the way, 2 at the goal's block.
; ctx: 0 LVL*, 8 f64 from[3], 32 f64 to[3], 56 i32 block[3]
Lclip:
    ldp w9, w10, [x0, #56]
    ldr w11, [x0, #64]
    cmp w1, w9
    ccmp w2, w10, #0, eq
    ccmp w3, w11, #0, eq
    b.ne 1f
    mov w0, #2
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr x0, [x0]
    bl _lvl_get
    bl _st_rec
    ldrh w3, [x0, #ST_OUTL]
    str x3, [sp, #-16]!
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    ldr x3, [sp]
    add x9, x0, x3, lsl #3
    ldp w9, w10, [x9]
    stp w9, w10, [sp]
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    ldp w9, w10, [sp], #16
    mov w11, #48
    umaddl x11, w9, w11, x0
    ldp d0, d1, [x19, #8]           ; the way relative to the block, and its direction
    ldp d2, d3, [x19, #24]
    ldp d4, d5, [x19, #40]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    scvtf d16, w20
    scvtf d17, w21
    scvtf d18, w22
    fsub d0, d0, d16
    fsub d1, d1, d17
    fsub d2, d2, d18
2:  cbz w10, 8f
    sub w10, w10, #1
    movi d6, #0                     ; the part of the way inside all three slabs
    fmov d7, #1.0
    .irp a, 0, 1, 2
    ldr d16, [x11, #\a * 8]
    ldr d17, [x11, #\a * 8 + 24]
    .if \a == 0
    fsub d16, d16, d0
    fsub d17, d17, d0
    fmov d18, d3
    .elseif \a == 1
    fsub d16, d16, d1
    fsub d17, d17, d1
    fmov d18, d4
    .else
    fsub d16, d16, d2
    fsub d17, d17, d2
    fmov d18, d5
    .endif
    fcmp d18, #0.0
    b.eq 771f
    fdiv d16, d16, d18
    fdiv d17, d17, d18
    fminnm d19, d16, d17
    fmaxnm d20, d16, d17
    fmaxnm d6, d6, d19
    fminnm d7, d7, d20
    b 772f
771: fcmp d16, #0.0                 ; never leaves this slab, or never enters it
    b.gt 3f
    fcmp d17, #0.0
    b.mi 3f
772:
    .endr
    fcmp d6, d7
    b.gt 3f
    mov w0, #1
    b 9f
3:  add x11, x11, #48
    b 2b
8:  mov w0, #0
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; EndermanLeaveBlockGoal. _hostile_place gives the state the block takes there, or -1 when it cannot stay.
GOALDEF _gl_ender_leave, 0, Lev_use, 0, 0, 0, Lev_tick
Lev_use:
    ldr w9, [x0, #HD_A]
    cmp w9, #0
    cset w9, eq
    mov w10, #1000                  ; reducedTickDelay(2000)
    b Lone_in
Lev_tick:
    ENTER 80
    mov x19, x0
    ldr x20, [x0, #EN_LEVEL]
    ldr w24, [x0, #HD_A]
    cbz w24, 9f
    fmov d0, #1.0
    fmov d1, #2.0
    mov w2, #EN_POS
    bl Lfrac
    mov w21, w0
    movi d0, #0
    fmov d1, #2.0
    mov w2, #EN_POS + 8
    bl Lfrac
    mov w22, w0
    fmov d0, #1.0
    fmov d1, #2.0
    mov w2, #EN_POS + 16
    bl Lfrac
    mov w23, w0
    ADR x9, _hostile_place          ; even when the place turns out to be taken, as in Horizon
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, w24
    blr x9
    tbnz w0, #31, 9f
    mov w24, w0
1:  mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #11, 9f                 ; SF_AIR
    mov x0, x20
    mov w1, w21
    sub w2, w22, #1
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbnz w9, #11, 9f
    tbz w9, #1, 9f                  ; SF_FULLCOLL
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, Lblocks
    ldr w10, [x10, #B_BEDROCK * 4]
    cmp w9, w10
    b.eq 9f
    scvtf d0, w21                   ; nobody else in the way
    scvtf d1, w22
    scvtf d2, w23
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    tbz w10, #8, 2f
    ldp d16, d17, [x9, #PV_BOX]
    ldp d18, d19, [x9, #PV_BOX + 16]
    ldp d20, d21, [x9, #PV_BOX + 32]
    fcmp d16, d3
    fccmp d17, d4, #0, mi
    fccmp d18, d5, #0, mi
    b.pl 2f
    fcmp d19, d0
    b.le 2f
    fcmp d20, d1
    b.le 2f
    fcmp d21, d2
    b.gt 9f
2:  mov x0, x20
    mov x1, sp
    add x2, sp, #48
    mov w3, #2
    bl _ent_in_box
    cbz w0, 3f
    ldr x9, [sp, #48]
    cmp x9, x19
    b.ne 9f
    cmp w0, #1
    b.ne 9f
3:  mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, w24
    mov w5, #UPD_ALL
    bl _lvl_set
    str wzr, [x19, #HD_A]
9:  LEAVE

; Lblk_rec(w0 block id) -> x0 BK*
Lblk_rec:
    SUB
    str x0, [sp, #-16]!
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr x9, [sp], #16
    mov w10, #BK_SIZE
    umaddl x0, w9, w10, x0
    RETSUB

; ================================================================ witch (witch.rs)
; HD_A ticks left of the drink, HD_B which potion (WP_*), HDF_DRINK while it drinks. No raids: it never heals.
.set WP_WATER, 1
.set WP_FIRE, 2
.set WP_HEAL, 3
.set WP_SPEED, 4
.section __DATA,__const
.p2align 3
Lwi_names: .quad Lwi_n1, Lwi_n2, Lwi_n3, Lwi_n4
.section __TEXT,__cstring,cstring_literals
Lwi_n1: .asciz "minecraft:water_breathing"
Lwi_n2: .asciz "minecraft:fire_resistance"
Lwi_n3: .asciz "minecraft:healing"
Lwi_n4: .asciz "minecraft:swiftness"
.text

; Lpotion(SK *out, w1 index into Litems, cstr potion): one of the item with those potion contents
Lpotion:
    ENTER 208
    mov x19, x0
    mov x20, x2
    ADR x9, Litems
    ldr w1, [x9, w1, uxtw #2]
    tbnz w1, #31, 9f
    mov w2, #1
    bl _item_set
    mov x0, sp                      ; {"minecraft:potion_contents": {potion: id}}
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:potion_contents"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "potion"
    mov x2, x20
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    ldp x1, x2, [sp]
    add x0, sp, #144
    bl _nbtr_root
    cbz w0, 1f
    mov x0, x19
    add x1, sp, #144
    bl _item_comp_set
1:  mov x0, sp
    bl _nbtw_free
9:  LEAVE

; Lwi_sound(x19 EN*, w1 sound index): from its middle, pitch 0.8 + nextFloat * 0.4
Lwi_sound:
    SUB
    str x1, [sp, #-16]!
    add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.4
    fmul s0, s0, s1
    FCONST s1, 0.8
    fadd s4, s1, s0
    ldr x1, [sp], #16
    fmov s3, #1.0
    mov x0, x19
    ldp x29, x30, [sp], #16
; Lsound_mid(EN*, w1 sound index, s3 volume, s4 pitch): from the middle of its box
Lsound_mid:
    ADR x9, Lsounds
    ldr w1, [x9, w1, uxtw #2]
    tbnz w1, #31, 1f
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    ldr s5, [x0, #EN_HEIGHT]
    fcvt d5, s5
    fmov d6, #0.5
    fmul d5, d5, d6
    fadd d1, d1, d5
    ldr x0, [x0, #EN_LEVEL]
    b _lvl_sound
1:  ret

; Lwho_effect(who, w1 index into Leffects) -> w0 1 when it has the effect
Lwho_effect:
    cmp x0, #1
    b.ne Lhas_effect
    ADR x9, Leffects
    ldr w1, [x9, w1, uxtw #2]
    ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 1f
    SUB
    bl _vit_effect
    mvn w0, w0
    lsr w0, w0, #31
    RETSUB
1:  mov w0, #0
    ret

; Lwi_step(EN*): Witch.aiStep: it drinks up, or starts to drink what it needs
Lwi_step:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    ldr w9, [x19, #HD_FLAGS]
    tbz w9, #14, 2f                 ; HDF_DRINK
    ldr w9, [x19, #HD_A]
    subs w9, w9, #1
    str w9, [x19, #HD_A]
    b.pl 8f
    str wzr, [x19, #HD_A]
    add x0, x19, #EQ_MAIN
    bl _item_clear
    ldr w20, [x19, #HD_B]
    cmp w20, #WP_HEAL
    b.ne 1f
    fmov s0, #4.0
    mov x0, x19
    bl _ent_heal
    b 11f
1:  mov w9, #X_WATERBREATH
    mov w10, #X_FIRERES
    mov w11, #X_SPEED
    cmp w20, #WP_FIRE
    csel w9, w10, w9, eq
    csel w9, w11, w9, gt
    ADR x10, Leffects
    ldr w1, [x10, w9, uxtw #2]
    mov x0, x19
    mov w2, #0
    mov w3, #3600
    mov w4, #6                      ; particles and icon
    bl _ent_add_effect
11: ldr w9, [x19, #HD_FLAGS]
    and w9, w9, #~HDF_DRINK
    str w9, [x19, #HD_FLAGS]
    mov x0, x19
    bl Lapply
    b 8f
2:  mov w20, #0
    bl Lwi_draw                     ; under water
    FCONST s1, 0.15
    fcmp s0, s1
    b.pl 3f
    mov x0, x19
    bl Leye_water
    cbz w0, 3f
    mov x0, x19
    mov w1, #X_WATERBREATH
    bl Lhas_effect
    mov w20, #WP_WATER
    cbz w0, 7f
3:  bl Lwi_draw                     ; on fire, or burnt within the last 40 ticks
    FCONST s1, 0.15
    fcmp s0, s1
    b.pl 4f
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.gt 31f
    ldr x10, [x19, #EN_AI]
    cbz x10, 4f
    ldp w1, w11, [x10, #AI_LASTDMG]
    ldr w9, [x19, #EN_AGE]
    sub w9, w9, w11
    cmp w9, #40
    b.gt 4f
    tbnz w1, #31, 4f
    TAG w0, T_FIRE
    bl _tag_has
    cbz w0, 4f
31: mov x0, x19
    mov w1, #X_FIRERES
    bl Lhas_effect
    mov w20, #WP_FIRE
    cbz w0, 7f
4:  bl Lwi_draw                     ; hurt
    FCONST s1, 0.05
    fcmp s0, s1
    b.pl 5f
    ldp s0, s1, [x19, #EN_HEALTH]
    fcmp s0, s1
    mov w20, #WP_HEAL
    b.mi 7f
5:  bl Lwi_draw                     ; a target more than 11 blocks away
    fmov s1, #0.5
    fcmp s0, s1
    b.pl 8f
    ldr x0, [x19, #EN_TARGET]
    cbz x0, 8f
    mov x0, x19
    mov w1, #X_SPEED
    bl Lhas_effect
    cbnz w0, 8f
    ldr x0, [x19, #EN_TARGET]
    mov x1, x19
    bl Lwho_d2
    mov w9, #121
    scvtf d1, w9
    fcmp d0, d1
    b.le 8f
    mov w20, #WP_SPEED
7:  add x0, x19, #EQ_MAIN
    mov w1, #I_POTION
    ADR x9, Lwi_names - 8
    ldr x2, [x9, w20, uxtw #3]
    bl Lpotion
    mov w9, #32
    str w9, [x19, #HD_A]
    str w20, [x19, #HD_B]
    ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #HDF_DRINK
    str w9, [x19, #HD_FLAGS]
    mov w1, #S_WDRINK
    bl Lwi_sound
    mov x0, x19
    bl Lapply
8:  bl Lwi_draw                     ; the sparks over its hat: entity event 15
    FCONST s1, 7.5e-4
    fcmp s0, s1
    b.pl 9f
    ADR x9, _passive_event_fn
    ldr x9, [x9]
    cbz x9, 9f
    mov x0, x19
    mov w1, #15
    blr x9
9:
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
Lwi_draw:
    add x0, x19, #EN_RNG
    b _lr_float

; Lwho_d2(who, EN* x1) -> d0 squared distance between their feet
Lwho_d2:
    ADR x9, _ai_player
    add x9, x9, #PV_POS
    add x10, x0, #EN_POS
    cmp x0, #1
    csel x9, x9, x10, eq
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x1, #EN_POS]
    ldr d5, [x1, #EN_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; NearestHealableRaiderTargetGoal without raids: only its coin
GOALDEF _gl_witch_heal, GF_TARGET, Lwh_use
Lwh_use:
    SUB
    add x0, x0, #EN_RNG
    bl _lr_bool
    mov w0, #0
    RETSUB

; Lwi_throw(EN*, who, s0 power): Witch.performRangedAttack
Lwi_throw:
    ENTER 160
    ldr w9, [x0, #HD_FLAGS]
    tbnz w9, #14, 9f                ; it drinks
    mov x19, x0
    mov x20, x1
    mov x0, x1
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldr d3, [sp, #TI_POS]
    ldr d4, [sp, #TI_POS + 16]
    ldr d5, [sp, #TI_VEL]
    ldr d6, [sp, #TI_VEL + 16]
    fadd d3, d3, d5
    fsub d8, d3, d0                 ; x and z with the target's movement
    fadd d4, d4, d6
    fsub d10, d4, d2
    ldr d3, [sp, #TI_EYEY]
    FCONST s4, 1.1
    fcvt d4, s4
    fsub d3, d3, d4
    fsub d9, d3, d1
    fmul d0, d8, d8
    fmul d1, d10, d10
    fadd d0, d0, d1
    fsqrt d11, d0
    ldr s12, [sp, #TI_HEALTH]
    mov x0, x19                     ; a raider is healed (raiders.s), and she turns away from it
    mov x1, x20
    fmov s0, s12
    bl _rdr_heals
    mov x21, x0
    cbnz x0, 4f
    fmov d0, #8.0
    fcmp d11, d0
    b.lt 1f
    mov x0, x20
    mov w1, #X_SLOWNESS
    bl Lwho_effect
    CSTR x21, "minecraft:slowness"
    cbz w0, 4f
1:  fmov s0, #8.0
    fcmp s12, s0
    b.lt 2f
    mov x0, x20
    mov w1, #X_POISON
    bl Lwho_effect
    CSTR x21, "minecraft:poison"
    cbz w0, 4f
2:  fmov d0, #3.0
    fcmp d11, d0
    b.hi 3f
    mov x0, x20
    mov w1, #X_WEAKNESS
    bl Lwho_effect
    cbnz w0, 3f
    bl Lwi_draw
    fmov s1, #0.25
    fcmp s0, s1
    CSTR x21, "minecraft:weakness"
    b.mi 4f
3:  CSTR x21, "minecraft:harming"
4:  add x0, sp, #128
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    mov w1, #I_SPLASH
    mov x2, x21
    bl Lpotion
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldr x9, [x19, #EN_AI]
    ldr s3, [x9, #AI_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    FCONST s3, 0.1
    fcvt d3, s3
    fsub d1, d1, d3
    ldr x0, [x19, #EN_LEVEL]
    ADR x9, Lent_splash
    ldr w1, [x9]
    ldr w2, [x19, #EN_ID]
    bl _proj_new
    mov x22, x0
    cbz x0, 5f
    add x1, sp, #128
    mov w2, #0
    bl _proj_set_item
    DCONST d1, 0.2
    fmul d1, d11, d1
    fadd d1, d9, d1
    fmov d0, d8
    fmov d2, d10
    FCONST s3, 0.45
    fmov s4, #0.75
    fmov d5, #2.0
    fcmp d11, d5
    fcsel s3, s3, s4, ls
    fmov s4, #8.0
    mov x0, x22
    bl _proj_shoot
5:  add x0, sp, #128
    bl _item_clear
    mov w1, #S_WTHROW
    bl Lwi_sound
9:  LEAVE

; ================================================================ raiders (raider.rs, finalize.rs)
; Lfin_raider: PatrollingMonster's and Raider's finalizeSpawn, then Mob's. A leader has HDF_LEADER and a
; plain white banner here; patrols, raids and what else a leader gets are in raiders.s.
Lfin_raider:
    SUB
    cmp w22, #RSN_PATROL
    ccmp w22, #RSN_EVENT, #4, ne
    ccmp w22, #RSN_STRUCTURE, #4, ne
    b.eq 1f
    RFLOAT x21
    FCONST s1, 0.06
    fcmp s0, s1
    b.pl 1f
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_WITCH + 1
    b.eq 1f
    ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #HDF_LEADER
    str w9, [x19, #HD_FLAGS]
    mov w0, #I_BANNER
    mov w1, #EQ_HEAD
    bl Lgive
1:  bl Lfin_mob
    RETSUB

; ================================================================ silverfish (hostile.rs)
; HD_A counts down to the call for its friends.
; Lsi_hurt(EN*, w1 damage type, x2 attacker): friendsGoal.notifyHurt
Lsi_hurt:
    ldr w9, [x0, #HD_A]
    cbnz w9, 9f
    cbnz x2, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    TAG w0, T_WAKES
    bl _tag_has
    mov w9, w0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz w9, 9f
1:  mov w9, #10                     ; reducedTickDelay(20)
    str w9, [x0, #HD_A]
9:  ret

; Lhost(w0 block id, w1 0 = host to infested, 1 = back) -> w0 the other block, or -1
Lhost:
    ADR x9, Lblocks + B_HOSTS * 4
    add x10, x9, #7 * 4
    cmp w1, #0
    csel x11, x9, x10, eq
    csel x12, x10, x9, eq
    mov w13, #0
1:  ldr w14, [x11, w13, uxtw #2]
    cmp w14, w0
    b.eq 2f
    add w13, w13, #1
    cmp w13, #7
    b.ne 1b
    mov w0, #-1
    ret
2:  ldr w0, [x12, w13, uxtw #2]
    ret

; Lother_state(LVL*, w1 x, w2 y, w3 z, w4 as Lhost's w1) -> w0 the state of the other block with the same
; properties, or -1; w1 the state there now
Lother_state:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov w21, w4
    bl _lvl_get
    mov w19, w0
    bl _st_rec
    ldrh w20, [x0, #ST_BLOCK]
    mov w0, w20
    mov w1, w21
    bl Lhost
    tbnz w0, #31, 1f
    bl Lblk_rec
    ldr w22, [x0, #BK_FIRST]
    mov w0, w20
    bl Lblk_rec
    ldr w9, [x0, #BK_FIRST]
    sub w9, w19, w9
    add w0, w22, w9
1:  mov w1, w19
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; SilverfishWakeUpFriendsGoal: infested blocks around it break until a coin says stop. State: none.
GOALDEF _gl_silver_wake, 0, Lsw2_use, 0, 0, 0, Lsw2_tick
Lsw2_use:
    ldr w9, [x0, #HD_A]
    cmp w9, #0
    cset w0, gt
    ret
; 0, 1, -1, 2, -2, ...: the n-th offset from \n into \d
.macro ZIGZAG d, n
    add \d, \n, #1
    lsr \d, \d, #1
    tst \n, #1
    csneg \d, \d, \d, ne
.endm
Lsw2_tick:
    ldr w9, [x0, #HD_A]
    subs w9, w9, #1
    str w9, [x0, #HD_A]
    b.le 1f
    ret
1:  ENTER
    mov x19, x0
    bl Lfeet
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov w24, #0                     ; y, x, z
2:  mov w25, #0
3:  mov w26, #0
4:  ZIGZAG w9, w25
    ZIGZAG w10, w24
    ZIGZAG w11, w26
    add w1, w21, w9
    add w2, w22, w10
    add w3, w23, w11
    mov x0, x20
    mov w4, #1
    bl Lother_state
    tbnz w0, #31, 7f
    mov w27, w0
    mov w28, w1
    ZIGZAG w9, w25
    ZIGZAG w10, w24
    ZIGZAG w11, w26
    add w12, w21, w9
    add w13, w22, w10
    add w14, w23, w11
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tbz w9, #1, 5f                  ; AWF_GRIEF
    mov w27, #0
    stp w12, w13, [sp, #-16]!
    str w14, [sp, #8]
    mov x0, x20
    mov w1, #2001
    mov w2, w12
    mov w3, w13
    mov w4, w14
    mov w5, w28
    bl _lvl_event
    ldp w12, w13, [sp]
    ldr w14, [sp, #8]
    b 6f
5:  stp w12, w13, [sp, #-16]!
    str w14, [sp, #8]
6:  mov x0, x20
    mov w1, w12
    mov w2, w13
    mov w3, w14
    mov w4, w27
    mov w5, #UPD_ALL
    bl _lvl_set
    ldp w12, w13, [sp]
    ldr w14, [sp, #8]
    add sp, sp, #16
    cbnz w27, 61f
    scvtf d0, w12                   ; InfestedBlock.spawnInfestation
    scvtf d1, w13
    scvtf d2, w14
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    mov x0, x20
    ldr w1, [x19, #EN_TYPE]
    bl _ent_spawn
    cbz x0, 61f
    bl Lready
61: add x0, x19, #EN_RNG
    bl _lr_bool
    cbnz w0, 9f
7:  add w26, w26, #1
    cmp w26, #21
    b.ne 4b
    add w25, w25, #1
    cmp w25, #21
    b.ne 3b
    add w24, w24, #1
    cmp w24, #11
    b.ne 2b
9:  LEAVE

; SilverfishMergeWithStoneGoal: a stroll, or it hides in the stone next to it. State: the stroll's, at
; SM_POS i32[3] the block and u32 1 = it goes in there.
.set SM_POS, 88
GOALDEF _gl_silver_merge, GF_MOVE, Lsm_use, Lsm_cont, Lsm_start, Lsm_stop, Lsm_tick
Lsm_use:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    str wzr, [x21, #SM_POS + 12]
    ldr x9, [x19, #EN_TARGET]
    cbnz x9, 8f
    bl _nav_done
    cbz w0, 9f
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tbz w9, #1, 1f
    RINT_OWN 5                      ; reducedTickDelay(10)
    cbnz w0, 1f
    RINT_OWN 6                      ; down, up, north, south, west, east
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    fmov d3, #0.5
    fadd d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    and w9, w0, #1                  ; -1 or 1 on axis y, z, x
    lsl w9, w9, #1
    sub w9, w9, #1
    lsr w10, w0, #1
    cmp w10, #1
    csel w11, w9, wzr, lo
    csel w12, w9, wzr, eq
    csel w13, w9, wzr, hi
    add w2, w2, w11
    add w3, w3, w12
    add w1, w1, w13
    stp w1, w2, [x21, #SM_POS]
    str w3, [x21, #SM_POS + 8]
    ldr x0, [x19, #EN_LEVEL]
    mov w4, #0
    bl Lother_state
    tbnz w0, #31, 1f
    mov w0, #1
    str w0, [x21, #SM_POS + 12]
    b 9f
1:  mov x0, x19
    mov x1, x20
    mov x2, x21
    mov x3, x22
    WRAP _gl_stroll, GL_USE
    blr x9
    b 9f
8:  mov w0, #0
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
Lsm_cont:
    ldr w9, [x2, #SM_POS + 12]
    cbnz w9, 1f
    WRAP _gl_stroll, GL_CONT
    cbnz x9, 2f
    WRAP _gl_stroll, GL_USE
2:  br x9
1:  mov w0, #0
    ret
Lsm_start:
    ldr w9, [x2, #SM_POS + 12]
    cbnz w9, 1f
    WRAP _gl_stroll, GL_START
    cbz x9, 3f
    br x9
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x2
    ldr x0, [x19, #EN_LEVEL]
    ldp w1, w2, [x20, #SM_POS]
    ldr w3, [x20, #SM_POS + 8]
    mov w4, #0
    bl Lother_state
    tbnz w0, #31, 2f
    mov w4, w0
    ldr x0, [x19, #EN_LEVEL]
    ldp w1, w2, [x20, #SM_POS]
    ldr w3, [x20, #SM_POS + 8]
    mov w5, #UPD_ALL
    bl _lvl_set
    ldr w9, [x19, #HD_FLAGS]        ; gone after this tick: the goal engine still holds it
    orr w9, w9, #HDF_GONE
    str w9, [x19, #HD_FLAGS]
2:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
3:  ret
Lsm_stop:
    WRAP _gl_stroll, GL_STOP
    cbz x9, 1f
    br x9
Lsm_tick:
    WRAP _gl_stroll, GL_TICK
    cbz x9, 1f
    br x9
1:  ret

; Lem_life(EN*), HS_POST of the endermite, after Endermite.aiStep, with or without AI: HD_A is its Lifetime, which stands
; still while it is persistent; at 2400 ticks it is gone
Lem_life:
    ldr w10, [x0, #HD_A]
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_PERSIST
    cinc w10, w10, eq
    str w10, [x0, #HD_A]
    mov w9, #2400
    cmp w10, w9
    b.lt 1f
    b _ent_remove
1:  ret
; Lgone(EN*): HS_POST of the silverfish
Lgone:
    ldr w9, [x0, #HD_FLAGS]
    tbz w9, #16, 1f                 ; HDF_GONE
    b _ent_remove
1:  ret

; Lsi_walk(EN*, w1 x, w2 y, w3 z) -> s0: Silverfish.getWalkTargetValue: 10 on a stone it can hide in, else dark
Lsi_walk:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    ldr x0, [x0, #EN_LEVEL]
    str x0, [sp, #-16]!
    sub w2, w2, #1
    mov w4, #0
    bl Lother_state
    ldr x4, [sp], #16
    fmov s0, #10.0
    tbz w0, #31, 1f
    mov x0, x4
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    bl _ai_brightness
    fmov s1, #0.5
    fsub s0, s0, s1
    fneg s0, s0
1:  ldp x29, x30, [sp], #32
    ret

; ================================================================ phantom (phantom.rs)
; HD_A size, HDF_SWOOP while it dives. Behind AI_USER: the anchor it circles, its speed and where it flies.
.set PN_AT, 0               ; i32[3]
.set PN_SPEED, 12           ; f32
.set PN_TO, 16              ; f64[3]
.set PN_LOOSE, 40           ; u32 1 = it has no anchor
; Lph_init(EN*, AI*), end of _ai_new
Lph_init:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    add x9, x1, #AI_USER
    fcvtms w10, d0
    fcvtms w11, d1
    fcvtms w12, d2
    add w11, w11, #5
    stp w10, w11, [x9, #PN_AT]
    str w12, [x9, #PN_AT + 8]
    FCONST s0, 0.1
    str s0, [x9, #PN_SPEED]
    ret
; Lph_size(EN*, w1): setPhantomSize: 0..64; a new size sets the attack to 6 + size
Lph_size:
    cmp w1, #0
    csel w1, w1, wzr, gt
    mov w9, #64
    cmp w1, w9
    csel w1, w1, w9, lt
    ldr w9, [x0, #HD_A]
    cmp w1, w9
    b.eq 1f
    str w1, [x0, #HD_A]
    add w9, w1, #6
    scvtf s0, w9
    str s0, [x0, #HX_ATTACK]
1:  ret
; Lapproach(s0 from, s1 to, s2 step) -> s0
Lapproach:
    fcmp s0, s1
    b.pl 1f
    fadd s0, s0, s2
    fminnm s0, s0, s1
    ret
1:  fsub s0, s0, s2
    fmaxnm s0, s0, s1
    ret
; Lwrap_e(s0) -> s0: phantom.rs wrap: rem_euclid(360), then -180 up to 180
Lwrap_e:
    SUB
    mov w9, #360
    scvtf s1, w9
    bl _fmodf
    mov w9, #360
    scvtf s1, w9
    fcmp s0, #0.0
    b.pl 1f
    fadd s0, s0, s1
1:  mov w9, #180
    scvtf s2, w9
    fcmp s0, s2
    b.lt 2f
    fsub s0, s0, s1
2:  RETSUB
; Lph_move(EN*, AI*): PhantomMoveControl.tick and PhantomBodyRotationControl
Lph_move:
    ENTER
    mov x19, x0
    add x20, x1, #AI_USER
    ldr s8, [x20, #PN_SPEED]
    mov w9, #90
    scvtf s15, w9
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #2, 1f                  ; EF2_HCOLLIDE
    ldr s0, [x19, #EN_YAW]
    mov w9, #180
    scvtf s1, w9
    fadd s0, s0, s1
    str s0, [x19, #EN_YAW]
    FCONST s8, 0.1
1:  ldp d0, d1, [x20, #PN_TO]
    ldr d2, [x20, #PN_TO + 16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d9, d0, d3
    fsub d10, d1, d4
    fsub d11, d2, d5
    fmul d0, d9, d9
    fmul d1, d11, d11
    fadd d0, d0, d1
    fsqrt d12, d0
    DCONST d1, 1.0e-5
    fcmp d12, d1
    b.le 9f
    DCONST d1, 0.7
    fmul d1, d10, d1
    fabs d1, d1
    fdiv d1, d1, d12
    fmov d2, #1.0
    fsub d1, d2, d1
    fmul d9, d9, d1
    fmul d11, d11, d1
    fmul d0, d9, d9
    fmul d1, d11, d11
    fadd d0, d0, d1
    fsqrt d12, d0
    fmul d1, d10, d10
    fadd d0, d0, d1
    fsqrt d13, d0
    ldr s0, [x19, #EN_YAW]
    str s0, [sp, #-32]!             ; the yaw before
    fadd s0, s0, s15
    bl Lwrap_e
    str s0, [sp, #4]                ; a
    fmov d0, d11
    fmov d1, d9
    bl _atan2
    fcvt s0, d0
    FCONST s1, 57.2957795
    fmul s0, s0, s1
    bl Lwrap_e
    ldr s1, [sp, #4]
    fsub s0, s0, s1
    bl Lwrap_e
    fmov s1, #4.0
    fminnm s0, s0, s1
    fneg s1, s1
    fmaxnm s0, s0, s1
    ldr s1, [sp, #4]
    fadd s0, s1, s0
    fsub s14, s0, s15
    str s14, [x19, #EN_YAW]
    str s14, [x19, #EN_BODYYAW]
    ldr s0, [sp]
    fsub s0, s0, s14
    bl Lwrap_e
    fabs s3, s0
    fmov s4, #3.0
    fmov s0, s8
    fcmp s3, s4
    b.pl 2f
    FCONST s1, 1.8
    fdiv s2, s1, s8
    FCONST s3, 0.005
    fmul s2, s3, s2
    b 3f
2:  FCONST s1, 0.2
    FCONST s2, 0.025
3:  bl Lapproach
    fmov s8, s0
    fneg d0, d10
    fmov d1, d12
    bl _atan2
    fcvt s0, d0
    fneg s0, s0
    FCONST s1, 57.2957795
    fmul s0, s0, s1
    str s0, [x19, #EN_PITCH]
    FCONST s1, 0.0174532925
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    fmul s0, s8, s0
    str s0, [sp, #16]               ; up
    fadd s0, s14, s15
    FCONST s1, 0.0174532925
    fmul s14, s0, s1
    fcvt d0, s14
    bl _jm_cos
    fmul s0, s8, s0
    str s0, [sp, #20]               ; x
    fcvt d0, s14
    bl _jm_sin
    fmul s0, s8, s0                 ; z
    ldp s1, s2, [sp, #16]
    add sp, sp, #32
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    fdiv d3, d9, d13
    fdiv d4, d10, d13
    fdiv d5, d11, d13
    fabs d3, d3
    fabs d4, d4
    fabs d5, d5
    fmul d2, d2, d3
    fmul d1, d1, d4
    fmul d0, d0, d5
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL + 16]
    DCONST d6, 0.2
    fsub d2, d2, d3
    fsub d1, d1, d4
    fsub d0, d0, d5
    fmul d2, d2, d6
    fmul d1, d1, d6
    fmul d0, d0, d6
    fadd d3, d3, d2
    fadd d4, d4, d1
    fadd d5, d5, d0
    stp d3, d4, [x19, #EN_VEL]
    str d5, [x19, #EN_VEL + 16]
9:  str s8, [x20, #PN_SPEED]
    ldr s0, [x19, #EN_BODYYAW]
    str s0, [x19, #EN_HEADYAW]
    LEAVE

; Ltake_anchor(x19 EN*, x20 NV*): anchor_pos, else where it stands
Ltake_anchor:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    add x0, sp, #16
    mov x1, x20
    CSTR x2, "anchor_pos"
    bl _nbtr_get
    ldr x9, [x19, #EN_AI]
    cbz x9, 9f
    add x9, x9, #AI_USER
    mov w10, #1
    str w10, [x9, #PN_LOOSE]        ; without one it takes the place where it next needs it
    cmp w0, #11
    b.ne 9f
    ldr w10, [sp, #16 + 20]         ; NV_COUNT
    cmp w10, #3
    b.ne 9f
    ldr x10, [sp, #16]              ; big-endian
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    rev w11, w11
    rev w12, w12
    rev w13, w13
    stp w11, w12, [x9, #PN_AT]
    str w13, [x9, #PN_AT + 8]
    str wzr, [x9, #PN_LOOSE]
9:  ldp x29, x30, [sp], #80
    ret
; Lfin_phantom, in the context of _hostile_finalize: size 0, 5 blocks over its spawn
Lfin_phantom:
    SUB
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    cbz x1, 1f
    bl Lph_init
1:  mov x0, x19
    mov w1, #0
    bl Lph_size
    bl Lfin_mob
    RETSUB
; Lnothing: a look control that does nothing
Lnothing:
    ret

; Lph_flap(EN*), after its tick: the flap when the wings turn: cos over 0 at this age, not at the next
Lph_flap:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x19, #EN_ID]
    scvtf s0, w9
    fmov s1, #3.0
    fmul s0, s0, s1
    ldr w9, [x19, #EN_AGE]
    scvtf s1, w9
    fadd s0, s0, s1
    str s0, [sp, #24]
    bl Lph_wing
    fcmp s0, #0.0
    b.le 9f
    ldr s0, [sp, #24]
    fmov s1, #1.0
    fadd s0, s0, s1
    bl Lph_wing
    fcmp s0, #0.0
    b.gt 9f
    add x0, x19, #EN_RNG            ; 0.95 + nextFloat * 0.05, volume and pitch
    bl _lr_float
    str s0, [sp, #28]
    add x0, x19, #EN_RNG
    bl _lr_float
    ldr s3, [sp, #28]
    FCONST s1, 0.05
    FCONST s2, 0.95
    fmul s3, s3, s1
    fmul s4, s0, s1
    fadd s3, s2, s3
    fadd s4, s2, s4
    mov x0, x19
    mov w1, #S_PFLAP
    bl Lsound_mid
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
Lph_wing:
    FCONST s1, 7.448451
    FCONST s2, 0.0174532925
    fmul s1, s1, s2
    fmul s0, s0, s1
    FCONST s1, 3.14159274
    fadd s0, s0, s1
    fcvt d0, s0
    b _jm_cos

; Lph_can(EN*) -> w0: canAttack with sight: a living player it sees, no spectator, none in peaceful.
; A creative player counts as invulnerable here: PV does not tell the two apart.
Lph_can:
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    mov w10, #TIF_ALIVE | TIF_PRESENT | TIF_SPECTATOR | TIF_HIDDEN | TIF_CREATIVE
    and w9, w9, w10
    mov w10, #TIF_ALIVE | TIF_PRESENT
    cmp w9, w10
    b.ne 1f
    ldr x9, [x0, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    cbz w9, 1f
    mov x1, #1
    b _ai_sees
1:  mov w0, #0
    ret

; PhantomAttackPlayerTargetGoal. State: i32 checks to the next search, u32 1 once it is set
GOALDEF _gl_phantom_target, GF_TARGET, Lpt_use, Lpt_cont
Lpt_use:
    ldp w9, w10, [x2]
    cbnz w10, 1f
    mov w9, #10                     ; reducedTickDelay(20)
    mov w10, #1
1:  cmp w9, #0
    b.le 2f
    sub w9, w9, #1
    stp w9, w10, [x2]
    b 8f
2:  mov w9, #30                     ; reducedTickDelay(60)
    stp w9, w10, [x2]
    ADR x9, _ai_player              ; 16 blocks and its width across, 64 up or down
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS + 16]
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS + 16]
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    ldr s6, [x0, #EN_WIDTH]
    fcvt d6, s6
    fmov d7, #16.0
    fadd d6, d6, d7
    mov w10, #64
    scvtf d7, w10
    fcmp d0, d6
    fccmp d2, d6, #2, ls
    fccmp d1, d7, #2, ls
    b.hi 8f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lph_can
    cbz w0, 3f
    ldr x0, [sp, #16]
    mov x1, #1
    bl _ai_set_target
    mov w0, #1
3:  ldp x29, x30, [sp], #32
    ret
8:  mov w0, #0
    ret
Lpt_cont:
    ldr x9, [x0, #EN_TARGET]
    cbnz x9, Lph_can
    mov w0, #0
    ret

; PhantomAttackStrategyGoal. State: i32 ticks to the next dive
GOALDEF _gl_phantom_strategy, 0, Lpt_cont, 0, Lps_start, Lps_stop, Lps_tick
Lps_start:
    mov w9, #5                      ; reducedTickDelay(10)
    str w9, [x2]
    ldr w9, [x0, #HD_FLAGS]
    and w9, w9, #~HDF_SWOOP
    str w9, [x0, #HD_FLAGS]
; Lph_above(EN*, AI*): the anchor 20 to 39 blocks over the target, above the sea
Lph_above:
    stp x29, x30, [sp, #-32 - TI_SIZE]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    add x20, x1, #AI_USER
    ldr x0, [x19, #EN_TARGET]
    cbz x0, 9f
    add x1, sp, #32
    bl _ai_info
    cbz w0, 9f
    RINT_OWN 20
    ldp d0, d1, [sp, #32 + TI_POS]
    ldr d2, [sp, #32 + TI_POS + 16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    add w10, w10, w0
    add w10, w10, #20
    ADR x12, _ai_world
    ldr w12, [x12, #AW_SEA]
    add w12, w12, #1
    cmp w10, w12
    csel w10, w10, w12, gt
    stp w9, w10, [x20, #PN_AT]
    str w11, [x20, #PN_AT + 8]
    str wzr, [x20, #PN_LOOSE]
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32 + TI_SIZE
    ret
Lps_stop:
    ldr w9, [x1, #AI_USER + PN_LOOSE]
    cbz w9, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    add x20, x1, #AI_USER
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x20, #PN_AT]
    ldr w2, [x20, #PN_AT + 8]
    bl _lvl_height
    add w9, w0, #10
    str w9, [x20, #PN_AT + 4]
    RINT_OWN 20
    ldr w9, [x20, #PN_AT + 4]
    add w9, w9, w0
    str w9, [x20, #PN_AT + 4]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lps_tick:
    ldr w9, [x0, #HD_FLAGS]
    tbnz w9, #17, 1f                ; HDF_SWOOP
    ldr w10, [x2]
    sub w10, w10, #1
    str w10, [x2]
    cmp w10, #0
    b.gt 1f
    orr w9, w9, #HDF_SWOOP
    str w9, [x0, #HD_FLAGS]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x2
    bl Lph_above
    RINT_OWN 4
    add w0, w0, #8
    mov w9, #10                     ; reducedTickDelay(seconds * 20)
    mul w0, w0, w9
    str w0, [x20]
    add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.1
    fmul s0, s0, s1
    FCONST s1, 0.95
    fadd s4, s1, s0
    fmov s3, #10.0
    mov x0, x19
    mov w1, #S_PSWOOP
    bl Lsound_mid
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
1:  ret

; PhantomCircleAroundAnchorGoal. State: f32 angle, distance, height, direction
GOALDEF _gl_phantom_circle, GF_MOVE, Lpc_use, 0, Lpc_start, 0, Lpc_tick
Lpc_use:
    ldr x9, [x0, #EN_TARGET]
    ldr w10, [x0, #HD_FLAGS]
    mov w0, #1
    cbz x9, 1f
    ubfx w10, w10, #17, #1
    eor w0, w10, #1
1:  ret
; Lpc_next(x20 AI_USER, x21 state): selectNext: 15 degrees on
Lpc_next:
    SUB
    ldr w9, [x20, #PN_LOOSE]
    cbz w9, 1f
    mov x0, x19
    bl Lfeet
    stp w1, w2, [x20, #PN_AT]
    str w3, [x20, #PN_AT + 8]
    str wzr, [x20, #PN_LOOSE]
1:
    ldp s0, s1, [x21]
    ldr s2, [x21, #12]
    FCONST s3, 0.0174532925
    fmov s4, #15.0
    fmul s3, s4, s3
    fmul s2, s2, s3
    fadd s0, s0, s2
    str s0, [x21]
    fcvt d0, s0
    bl _jm_cos
    ldr s1, [x21, #4]
    fmul s0, s1, s0
    fcvt d0, s0
    ldr w9, [x20, #PN_AT]
    scvtf d1, w9
    fadd d0, d1, d0
    str d0, [x20, #PN_TO]
    ldr s0, [x21, #8]
    fmov s1, #-4.0
    fadd s0, s1, s0
    fcvt d0, s0
    ldr w9, [x20, #PN_AT + 4]
    scvtf d1, w9
    fadd d0, d1, d0
    str d0, [x20, #PN_TO + 8]
    ldr s0, [x21]
    fcvt d0, s0
    bl _jm_sin
    ldr s1, [x21, #4]
    fmul s0, s1, s0
    fcvt d0, s0
    ldr w9, [x20, #PN_AT + 8]
    scvtf d1, w9
    fadd d0, d1, d0
    str d0, [x20, #PN_TO + 16]
    RETSUB
; Lpc_height: -4 + nextFloat * 9
Lpc_height:
    SUB
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #9.0
    fmul s0, s0, s1
    fmov s1, #-4.0
    fadd s0, s1, s0
    str s0, [x21, #8]
    RETSUB
Lpc_start:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    add x20, x1, #AI_USER
    mov x21, x2
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #10.0
    fmul s0, s0, s1
    fmov s1, #5.0
    fadd s0, s1, s0
    str s0, [x21, #4]
    bl Lpc_height
    RINT_OWN 2
    fmov s0, #1.0
    fmov s1, #-1.0
    cmp w0, #0
    fcsel s0, s0, s1, eq
    str s0, [x21, #12]
    bl Lpc_next
    b Lpc_out
Lpc_tick:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    add x20, x1, #AI_USER
    mov x21, x2
    RINT_OWN 175                    ; reducedTickDelay(350), then of 250 and 450
    cbnz w0, 1f
    bl Lpc_height
1:  RINT_OWN 125
    cbnz w0, 2f
    ldr s0, [x21, #4]
    fmov s1, #1.0
    fadd s0, s0, s1
    fmov s1, #15.0
    fcmp s0, s1
    b.le 11f
    ldr s0, [x21, #12]
    fneg s0, s0
    str s0, [x21, #12]
    fmov s0, #5.0
11: str s0, [x21, #4]
2:  RINT_OWN 225
    cbnz w0, 3f
    add x0, x19, #EN_RNG
    bl _lr_float
    fadd s0, s0, s0
    FCONST s1, 3.14159274
    fmul s0, s0, s1
    str s0, [x21]
    bl Lpc_next
3:  ldp d0, d1, [x20, #PN_TO]
    ldr d2, [x20, #PN_TO + 16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #4.0
    fcmp d0, d1
    b.pl 4f
    bl Lpc_next
4:  ldr d0, [x20, #PN_TO + 8]
    ldr d1, [x19, #EN_POS + 8]
    fcmp d0, d1
    b.pl 5f
    mov w4, #-1
    bl Lpc_open
    cbnz w0, 5f
    ldr s0, [x21, #8]
    fmov s1, #1.0
    fmaxnm s0, s0, s1
    str s0, [x21, #8]
    bl Lpc_next
5:  ldr d0, [x20, #PN_TO + 8]
    ldr d1, [x19, #EN_POS + 8]
    fcmp d0, d1
    b.le Lpc_out
    mov w4, #1
    bl Lpc_open
    cbnz w0, Lpc_out
    ldr s0, [x21, #8]
    fmov s1, #-1.0
    fminnm s0, s0, s1
    str s0, [x21, #8]
    bl Lpc_next
Lpc_out:
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; Lpc_open(w4 blocks up) -> w0 1 when that block over x19's is plain air (state 0)
Lpc_open:
    SUB
    mov x0, x19
    bl Lfeet
    add w2, w2, w4
    bl _lvl_get
    cmp w0, #0
    cset w0, eq
    RETSUB

; PhantomSweepAttackGoal. State: i32 age of the next look for cats, u32 1 = scared
GOALDEF _gl_phantom_sweep, GF_MOVE, Lpw_use, Lpw_cont, 0, Lpw_stop, Lpw_tick
Lpw_use:
    ldr x9, [x0, #EN_TARGET]
    ldr w10, [x0, #HD_FLAGS]
    cmp x9, #0
    ubfx w10, w10, #17, #1
    csel w0, w10, wzr, ne
    ret
Lpw_cont:
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    mov w10, #TIF_ALIVE | TIF_PRESENT | TIF_SPECTATOR | TIF_HIDDEN | TIF_CREATIVE
    and w9, w9, w10
    mov w10, #TIF_ALIVE | TIF_PRESENT
    cmp w9, w10
    b.ne 1f
    ldr x9, [x0, #EN_TARGET]
    cbz x9, 1f
    ldr w9, [x0, #HD_FLAGS]
    tbz w9, #17, 1f
    ldp w9, w11, [x2]
    ldr w10, [x0, #EN_AGE]
    cmp w10, w9
    b.hi 2f
    eor w0, w11, #1
    ret
1:  mov w0, #0
    ret
2:  ENTER 48 + 64 * 8               ; every second: cats within 16 blocks hiss
    mov x19, x0
    mov x20, x2
    add w10, w10, #20
    stp w10, wzr, [x20]
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS + 16]
    fmov d3, #16.0
    fsub d0, d8, d3
    fsub d1, d9, d3
    fsub d2, d10, d3
    stp d0, d1, [sp]
    fadd d0, d8, d3
    stp d2, d0, [sp, #16]
    fadd d1, d9, d3
    fadd d2, d10, d3
    stp d1, d2, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
3:  cbz w21, 5f
    sub w21, w21, #1
    ldr x23, [x22], #8
    ldr w9, [x23, #EN_FLAGS]
    tbz w9, #0, 3b
    ADR x9, Ltl_cat
    ldp w10, w11, [x9]
    cbz w10, 5f
    ldr w9, [x23, #EN_TYPE]
    cmp w9, w11
    b.ne 3b
    mov x0, x23
    mov x1, x19
    bl Lwho_d2
    mov w9, #256
    scvtf d1, w9
    fcmp d0, d1
    b.gt 3b
    mov w9, #1
    str w9, [x20, #4]
    add x0, x23, #EN_RNG
    bl Lrand_tri
    fmov s4, s0
    fmov s3, #1.0
    mov x0, x23
    mov w1, #S_HISS
    bl Lsound
    b 3b
5:  ldr w0, [x20, #4]
    eor w0, w0, #1
    LEAVE
Lpw_stop:
    ldr w9, [x0, #HD_FLAGS]
    and w9, w9, #~HDF_SWOOP
    str w9, [x0, #HD_FLAGS]
    mov x1, #0
    b _ai_set_target
Lpw_tick:
    stp x29, x30, [sp, #-48 - TI_SIZE]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    add x20, x1, #AI_USER
    ldr x0, [x19, #EN_TARGET]
    cbz x0, 9f
    add x1, sp, #48
    bl _ai_info
    cbz w0, 9f
    ldp d0, d1, [sp, #48 + TI_BOX]
    ldp d2, d3, [sp, #48 + TI_BOX + 16]
    ldp d4, d5, [sp, #48 + TI_BOX + 32]
    fadd d6, d1, d4                 ; the middle of its box
    fmov d7, #0.5
    fmul d6, d6, d7
    ldr d16, [sp, #48 + TI_POS]
    ldr d17, [sp, #48 + TI_POS + 16]
    stp d16, d6, [x20, #PN_TO]
    str d17, [x20, #PN_TO + 16]
    ldp d16, d17, [x19, #EN_POS]    ; its own box, 0.2F wider
    ldr d18, [x19, #EN_POS + 16]
    ldp s19, s20, [x19, #EN_WIDTH]
    fcvt d19, s19
    fcvt d20, s20
    fmul d19, d19, d7
    DCONST d21, 0.2
    fadd d19, d19, d21
    fsub d22, d16, d19
    fadd d23, d16, d19
    fsub d24, d17, d21
    fadd d25, d17, d20
    fadd d25, d25, d21
    fsub d26, d18, d19
    fadd d27, d18, d19
    fcmp d22, d3
    fccmp d0, d23, #0, mi
    fccmp d24, d4, #0, mi
    fccmp d1, d25, #0, mi
    fccmp d26, d5, #0, mi
    fccmp d2, d27, #0, mi
    b.pl 2f
    mov x0, x19
    ldr x1, [x19, #EN_TARGET]
    bl Lhit
    mov x0, x19
    bl Lfeet
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, #1039
    mov w5, #0
    bl _lvl_event
    b 3f
2:  ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #2, 3f
    ldr w9, [x19, #EN_HURTTIME]
    cmp w9, #0
    b.le 9f
3:  ldr w9, [x19, #HD_FLAGS]
    and w9, w9, #~HDF_SWOOP
    str w9, [x19, #HD_FLAGS]
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48 + TI_SIZE
    ret

; ================================================================ blaze (nether.rs)
; HDF_CHARGED while it burns, HD_B ticks to the next height. Behind AI_USER: f64 how far above its own
; eyes the target's may be.
.set BL_OVER, 0
; Lbl_step(EN*): Blaze.aiStep: it falls slowly
Lbl_step:
    ldr w9, [x0, #EN_FLAGS]
    tbnz w9, #1, 1f
    ldr d0, [x0, #EN_VEL + 8]
    fcmp d0, #0.0
    b.pl 1f
    DCONST d1, 0.6
    fmul d0, d0, d1
    str d0, [x0, #EN_VEL + 8]
1:  ret
; Ltri_own(x19 EN*, d0 mode, d1 deviation) -> d0: mode + deviation * (nextDouble - nextDouble)
Ltri_own:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    add x0, x19, #EN_RNG
    bl _lr_double
    str d0, [sp, #32]
    add x0, x19, #EN_RNG
    bl _lr_double
    ldr d1, [sp, #32]
    fsub d0, d1, d0
    ldp d1, d2, [sp, #16]
    fmul d0, d2, d0
    fadd d0, d1, d0
    ldp x29, x30, [sp], #48
    ret
; Lfoe(who x0, TI* x1) -> w0 1 for a living target, no player in creative and none that cannot be seen
Lfoe:
    cbz x0, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _ai_info
    ldr x1, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz w0, 9f
    ldr w9, [x1, #TI_FLAGS]
    and w0, w9, #1
    tbz w9, #1, 1f
    mov w10, #TIF_CREATIVE | TIF_HIDDEN | TIF_SPECTATOR
    tst w9, w10
    csel w0, w0, wzr, eq
1:  ret
9:  mov w0, #0
    ret
; Lbl_custom(EN*, AI*): Blaze.customServerAiStep: rises to a target above it
Lbl_custom:
    stp x29, x30, [sp, #-32 - TI_SIZE]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #HD_B]
    subs w9, w9, #1
    str w9, [x19, #HD_B]
    b.gt 1f
    mov w9, #100
    str w9, [x19, #HD_B]
    fmov d0, #0.5
    DCONST d1, 6.891
    bl Ltri_own
    str d0, [x20, #AI_USER + BL_OVER]
1:  ldr x0, [x19, #EN_TARGET]
    add x1, sp, #32
    bl Lfoe
    cbz w0, 9f
    ldr d0, [x19, #EN_POS + 8]
    ldr s1, [x20, #AI_EYE]
    fcvt d1, s1
    fadd d0, d0, d1
    ldr d1, [x20, #AI_USER + BL_OVER]
    fadd d0, d0, d1
    ldr d1, [sp, #32 + TI_EYEY]
    fcmp d1, d0
    b.le 9f
    FCONST s2, 0.3
    fcvt d2, s2
    ldr d0, [x19, #EN_VEL + 8]
    fsub d1, d2, d0
    fmul d1, d1, d2
    fadd d0, d0, d1
    str d0, [x19, #EN_VEL + 8]
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32 + TI_SIZE
    ret

; BlazeAttackGoal. State: i32 step, i32 ticks to the next, i32 ticks since it saw the target
GOALDEF _gl_blaze_attack, GF_MOVE | GF_LOOK | GF_EVERY, Lba_use, 0, Lba_start, Lba_stop, Lba_tick
Lba_use:
    stp x29, x30, [sp, #-16 - TI_SIZE]!
    mov x29, sp
    ldr x0, [x0, #EN_TARGET]
    add x1, sp, #16
    bl Lfoe
    ldp x29, x30, [sp], #16 + TI_SIZE
    ret
Lba_start:
    str wzr, [x2]
    ret
Lba_stop:
    str wzr, [x2, #8]
Luncharge:
    ldr w9, [x0, #HD_FLAGS]
    and w9, w9, #~HDF_CHARGED
    str w9, [x0, #HD_FLAGS]
    ret
Lba_tick:
    ENTER TI_SIZE
    mov x19, x0
    mov x21, x2
    ldr w9, [x21, #4]
    sub w9, w9, #1
    str w9, [x21, #4]
    ldr x20, [x19, #EN_TARGET]
    cbz x20, 9f
    mov x0, x20
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    mov x0, x19
    mov x1, x20
    bl _ai_sees
    mov w22, w0
    ldr w9, [x21, #8]
    add w9, w9, #1
    cmp w22, #0
    csel w9, w9, wzr, eq
    str w9, [x21, #8]
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS + 16]
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS + 16]
    fsub d11, d0, d8                ; x and z distance
    fsub d3, d1, d9
    fsub d12, d2, d10
    fmul d4, d11, d11
    fmul d3, d3, d3
    fmul d5, d12, d12
    fadd d4, d4, d3
    fadd d13, d4, d5
    fmov d3, #4.0
    fcmp d13, d3
    b.pl 2f
    cbz w22, 9f                     ; next to it
    ldr w9, [x21, #4]
    cmp w9, #0
    b.gt 1f
    mov w9, #20
    str w9, [x21, #4]
    mov x0, x19
    mov x1, x20
    bl Lhit
1:  ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS + 16]
    b 7f
2:  ldr x9, [x19, #EN_AI]
    ldr d3, [x9, #AI_FOLLOW]
    fmul d3, d3, d3
    fcmp d13, d3
    b.pl 6f
    cbz w22, 6f
    ldr w9, [x21, #4]
    cmp w9, #0
    b.gt 5f
    ldr w10, [x21]
    add w10, w10, #1
    cmp w10, #1
    b.ne 3f
    mov w9, #60                     ; the first step lights it for 3 seconds
    stp w10, w9, [x21]
    ldr w11, [x19, #HD_FLAGS]
    orr w11, w11, #HDF_CHARGED
    str w11, [x19, #HD_FLAGS]
    b 5f
3:  cmp w10, #4
    b.gt 4f
    mov w9, #6                      ; steps 2 to 4 shoot
    stp w10, w9, [x21]
    bl Lbl_shoot
    b 5f
4:  mov w9, #100                    ; then it rests
    stp wzr, w9, [x21]
    mov x0, x19
    bl Luncharge
5:  ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS + 16]
    fmov s3, #10.0
    fmov s4, #10.0
    mov x0, x19
    bl _ai_look_speed
    b 9f
6:  ldr w9, [x21, #8]
    cmp w9, #5
    b.ge 9f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS + 16]
7:  mov x0, x19
    fmov d3, #1.0
    bl _ai_want
9:  LEAVE
; Lbl_shoot(x19 EN*, d11 and d12 = x and z to the target, d13 distance squared, TI of the target at the
; caller's sp): one small fireball
Lbl_shoot:
    ldp d0, d1, [sp, #TI_BOX]
    ldr d2, [sp, #TI_BOX + 32]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    fadd d1, d1, d2                 ; the middle of the target from the blaze's middle
    fmov d2, #0.5
    fmul d1, d1, d2
    ldr s3, [x19, #EN_HEIGHT]
    fcvt d3, s3
    fmul d3, d3, d2
    ldr d4, [x19, #EN_POS + 8]
    fadd d14, d4, d3                ; its own middle
    fsub d15, d1, d14
    fsqrt d0, d13
    fsqrt d0, d0
    fmul d13, d0, d2
    DCONST d1, 2.297
    fmul d13, d1, d13
    mov x0, x19                     ; the client plays the shot
    bl Lfeet
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, #1018
    mov w5, #0
    bl _lvl_event
    fmov d0, d11
    fmov d1, d13
    bl Ltri_own
    fmov d11, d0
    fmov d0, d12
    fmov d1, d13
    bl Ltri_own
    fmov d12, d0
    ldr x0, [x19, #EN_LEVEL]
    ADR x9, Lent_ids + EI_SMALLFIRE * 4
    ldr w1, [x9]
    ldr w2, [x19, #EN_ID]
    ldr d0, [x19, #EN_POS]
    fmov d1, #0.5
    fadd d1, d14, d1
    ldr d2, [x19, #EN_POS + 16]
    bl _proj_new
    cbz x0, 1f
    fmov d0, d11
    fmov d1, d15
    fmov d2, d12
    bl _proj_hurl
1:  RETSUB

; ================================================================ ghast (nether.rs)
; HD_A the power of its fireballs, HD_B ticks to the next push, HDF_CHARGED while its mouth is open
; Lgh_init(EN*, AI*)
Lgh_init:
    mov w9, #1
    str w9, [x0, #HD_A]
    ret
; Lgh_move(EN*, AI*): GhastMoveControl: a push toward the wanted point every few ticks
Lgh_move:
    ldr w9, [x1, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.ne 1f
    ldr w9, [x0, #HD_B]
    sub w10, w9, #1
    str w10, [x0, #HD_B]
    cmp w9, #0
    b.le 2f
1:  ret
2:  ENTER 48
    mov x19, x0
    mov x20, x1
    RINT_OWN 5
    ldr w9, [x19, #HD_B]
    add w9, w9, w0
    add w9, w9, #2
    str w9, [x19, #HD_B]
    ldp d0, d1, [x20, #AI_MW]
    ldr d2, [x20, #AI_MW + 16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    fmul d0, d8, d8
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d11, d0
    DCONST d1, 1.0e-6
    fcmp d11, d1
    b.mi 9f
    fcvtps w21, d11                 ; canReach: its box is free all along the way
    mov w22, #1
3:  cmp w22, w21
    b.gt 5f
    scvtf d0, w22
    scvtf d1, w21
    fdiv d0, d0, d1
    ldp d1, d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS + 16]
    ldp s4, s5, [x19, #EN_WIDTH]
    fcvt d4, s4
    fcvt d5, s5
    fmov d6, #0.5
    fmul d4, d4, d6
    fmul d6, d8, d0
    fmul d7, d9, d0
    fmul d16, d10, d0
    fsub d17, d1, d4
    fadd d17, d17, d6
    fadd d18, d2, d7
    stp d17, d18, [sp]
    fsub d17, d3, d4
    fadd d17, d17, d16
    fadd d18, d1, d4
    fadd d18, d18, d6
    stp d17, d18, [sp, #16]
    fadd d17, d2, d5
    fadd d17, d17, d7
    fadd d18, d3, d4
    fadd d18, d18, d16
    stp d17, d18, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    bl Lbox_free
    add w22, w22, #1
    cbnz w0, 3b
    mov w9, #MOP_WAIT
    str w9, [x20, #AI_MOP]
    b 9f
5:  DCONST d0, 0.06                 ; FLYING_SPEED * 5 / 3
    fmov d1, #5.0
    fmul d0, d0, d1
    fmov d1, #3.0
    fdiv d0, d0, d1
    fdiv d8, d8, d11
    fdiv d9, d9, d11
    fdiv d10, d10, d11
    ldp d1, d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL + 16]
    fmul d8, d8, d0
    fmul d9, d9, d0
    fmul d10, d10, d0
    fadd d1, d1, d8
    fadd d2, d2, d9
    fadd d3, d3, d10
    stp d1, d2, [x19, #EN_VEL]
    str d3, [x19, #EN_VEL + 16]
9:  LEAVE
; Lgh_level(EN*) -> w0 1 when the player is at most 4 blocks above or below: GNT_WHEN
Lgh_level:
    ADR x9, _ai_player
    ldr d0, [x9, #PV_POS + 8]
    ldr d1, [x0, #EN_POS + 8]
    fabd d0, d0, d1
    fmov d1, #4.0
    fcmp d0, d1
    cset w0, ls
    ret

; RandomFloatAroundGoal
GOALDEF _gl_ghast_float, GF_MOVE, Lgf_use, Lwalk_no, Lgf_start
Lwalk_no:
    mov w0, #0
    ret
Lgf_use:
    ldr w9, [x1, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.ne 1f
    ldp d0, d1, [x1, #AI_MW]
    ldr d2, [x1, #AI_MW + 16]
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #1.0
    fcmp d0, d1
    b.mi 1f
    mov w9, #3600
    scvtf d1, w9
    fcmp d0, d1
    cset w0, gt
    ret
1:  mov w0, #1
    ret
Lgf_start:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, #0
1:  add x0, x19, #EN_RNG
    bl _lr_float
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    fcvt d0, s0
    fmov d1, #16.0
    fmul d0, d0, d1
    add x9, x19, #EN_POS
    ldr d1, [x9, w20, uxtw #3]
    fadd d0, d1, d0
    add x9, sp, #32
    str d0, [x9, w20, uxtw #3]
    add w20, w20, #1
    cmp w20, #3
    b.ne 1b
    ldp d0, d1, [sp, #32]
    ldr d2, [sp, #48]
    fmov d3, #1.0
    mov x0, x19
    bl _ai_want
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; GhastLookGoal: along its flight, or at a target within 64 blocks
GOALDEF _gl_ghast_look, GF_LOOK | GF_EVERY, Lgl_use, 0, 0, 0, Lgl_tick
Lgl_use:
    mov w0, #1
    ret
Lgl_tick:
    stp x29, x30, [sp, #-32 - TI_SIZE]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x0, [x19, #EN_TARGET]
    cbz x0, 1f
    add x1, sp, #32
    bl _ai_info
    cbz w0, 1f
    ldr x0, [x19, #EN_TARGET]
    mov x1, x19
    bl Lwho_d2
    mov w9, #4096
    scvtf d1, w9
    fcmp d0, d1
    b.pl 9f
    ldr d0, [sp, #32 + TI_POS]
    ldr d1, [sp, #32 + TI_POS + 16]
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS + 16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    b 2f
1:  ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL + 16]
2:  bl _proj_atan2
    fcvt s0, d0
    fneg s0, s0
    FCONST s1, 57.2957795
    fmul s0, s0, s1
    str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_BODYYAW]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32 + TI_SIZE
    ret

; GhastShootFireballGoal. State: i32 charge
GOALDEF _gl_ghast_shoot, GF_EVERY, Lgs_use, 0, Lba_start, Luncharge, Lgs_tick
Lgs_use:
    ldr x9, [x0, #EN_TARGET]
    cmp x9, #0
    cset w0, ne
    ret
Lgs_tick:
    ENTER TI_SIZE
    mov x19, x0
    mov x21, x2
    ldr x20, [x19, #EN_TARGET]
    cbz x20, 9f
    mov x0, x20
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    mov x0, x20
    mov x1, x19
    bl Lwho_d2
    mov w9, #4096
    scvtf d1, w9
    fcmp d0, d1
    b.pl 5f
    mov x0, x19
    mov x1, x20
    bl _ai_sees
    cbz w0, 5f
    ldr w22, [x21]
    add w22, w22, #1
    str w22, [x21]
    mov w1, #1015
    cmp w22, #10
    b.eq 3f
    cmp w22, #20
    b.ne 8f
    ldr s0, [x19, #EN_YAW]          ; 4 blocks ahead of its middle
    FCONST s1, 0.0174532925
    fmul s8, s0, s1
    fcvt d0, s8
    bl _jm_sin
    fcvt d0, s0
    fneg d9, d0
    fcvt d0, s8
    bl _jm_cos
    fcvt d10, s0
    fmov d2, #4.0
    fmul d9, d9, d2
    fmul d10, d10, d2
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    fadd d9, d0, d9
    fadd d10, d2, d10
    ldr s3, [x19, #EN_HEIGHT]
    fcvt d3, s3
    fmov d4, #0.5
    fmul d3, d3, d4
    fadd d5, d4, d1
    fadd d12, d5, d3                ; where it aims from
    fadd d11, d1, d3
    fadd d11, d11, d4               ; where it starts
    ldr d5, [sp, #TI_BOX + 8]
    ldr d6, [sp, #TI_BOX + 32]
    fadd d5, d5, d6
    fmul d5, d5, d4
    fsub d12, d5, d12
    ldr d5, [sp, #TI_POS]
    ldr d6, [sp, #TI_POS + 16]
    fsub d13, d5, d9
    fsub d14, d6, d10
    mov w1, #1016
    bl Lgh_event
    ldr x0, [x19, #EN_LEVEL]
    ADR x9, Lent_ids + EI_FIREBALL * 4
    ldr w1, [x9]
    ldr w2, [x19, #EN_ID]
    fmov d0, d9
    fmov d1, d11
    fmov d2, d10
    bl _proj_new
    cbz x0, 2f
    ldr w9, [x19, #HD_A]
    scvtf d0, w9
    str d0, [x0, #EN_EXTRA + 16]    ; PJ_BASE: the power of its blast
    fmov d0, d13
    fmov d1, d12
    fmov d2, d14
    bl _proj_hurl
2:  mov w22, #-40
    str w22, [x21]
    b 8f
3:  bl Lgh_event
    b 8f
5:  ldr w22, [x21]
    cmp w22, #0
    b.le 8f
    sub w22, w22, #1
    str w22, [x21]
8:  ldr w22, [x21]
    ldr w9, [x19, #HD_FLAGS]
    and w10, w9, #~HDF_CHARGED
    orr w9, w9, #HDF_CHARGED
    cmp w22, #10
    csel w9, w9, w10, gt
    str w9, [x19, #HD_FLAGS]
9:  LEAVE
; Lgh_event(x19 EN*, w1 event) at its block
Lgh_event:
    SUB
    str x1, [sp, #-16]!
    mov x0, x19
    bl Lfeet
    mov w4, w3
    mov w3, w2
    mov w2, w1
    ldr x1, [sp], #16
    mov w5, #0
    bl _lvl_event
    RETSUB

; ================================================================ guardian (guardian.rs)
; HDF_CHARGED = the beam is on, HD_B its ticks, HDF_MOVING while it swims. The tail and the spikes are the
; model's; only their draws are made here.
; Lgu_init(EN*, AI*): one draw for the tail; it swims by itself
Lgu_init:
    SUB
    ADR x9, Lgu_travel
    str x9, [x0, #E_TRAVEL]
    add x0, x0, #EN_RNG
    bl _lr_float
    RETSUB
; Lgu_travel(EN*): GuardianTravel in water: MOVE input at 0.1, 10% drag, sinking while it waits
Lgu_travel:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #4, 2f
    FCONST s0, 0.1
    bl _ent_move_relative
    mov x0, x19
    bl _ent_move
    DCONST d3, 0.9
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL + 16]
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    ldr w9, [x19, #HD_FLAGS]
    tbnz w9, #18, 1f                ; HDF_MOVING
    ldr x9, [x19, #EN_TARGET]
    cbnz x9, 1f
    DCONST d3, 0.005
    fsub d1, d1, d3
1:  stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL + 16]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    b _ent_travel_air
; Lgu_walk(EN*, w1-w3) -> s0: getWalkTargetValue: water 10 + brightness - 0.5, else by the light
Lgu_walk:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    ldr x0, [x0, #EN_LEVEL]
    str x0, [sp, #32]
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    str w9, [sp, #40]
    ldr x0, [sp, #32]
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    bl _ai_brightness
    fmov s1, #0.5
    fsub s0, s0, s1
    ldr w9, [sp, #40]
    cmp w9, #1                      ; water
    b.ne 1f
    fmov s1, #10.0
    fadd s0, s1, s0
    b 2f
1:  fneg s0, s0
2:  ldp x29, x30, [sp], #48
    ret
; Lgu_move(EN*, AI*): GuardianMoveControl
Lgu_move:
    ENTER 32
    mov x19, x0
    mov x20, x1
    ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.ne 1f
    bl _nav_done
    cbz w0, 2f
1:  mov x0, x19
    movi d0, #0
    bl _ai_set_speed
    ldr w9, [x19, #HD_FLAGS]
    and w9, w9, #~HDF_MOVING
    str w9, [x19, #HD_FLAGS]
    b 9f
2:  ldp d0, d1, [x20, #AI_MW]
    ldr d2, [x20, #AI_MW + 16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d11, d3                   ; how far
    fdiv d8, d0, d11
    fdiv d9, d1, d11
    fdiv d10, d2, d11
    fmov d1, d0
    fmov d0, d2
    bl _proj_atan2
    FCONST s1, 57.2957795
    fcvt d1, s1
    fmul d0, d0, d1
    fcvt s0, d0
    mov w9, #90
    scvtf s12, w9
    fsub s0, s0, s12
    ldr s13, [x19, #EN_YAW]         ; rotlerp by at most 90 degrees
    fsub s0, s0, s13
    bl Lwrap
    fminnm s0, s0, s12
    fneg s1, s12
    fmaxnm s0, s0, s1
    fadd s0, s13, s0
    mov w9, #360
    scvtf s1, w9
    fcmp s0, #0.0
    b.mi 3f
    fcmp s0, s1
    b.le 4f
    fneg s1, s1
3:  fadd s0, s0, s1
4:  str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_BODYYAW]
    ldr d1, [x20, #AI_MSPD]
    ldr d2, [x20, #AI_SPEEDATTR]
    fmul d1, d1, d2
    fcvt s1, d1
    ldr s2, [x19, #EN_SPEED]
    fsub s1, s1, s2
    fmov s3, #0.125
    fmul s1, s1, s3
    fadd s12, s2, s1                ; the speed closes in on the wanted one
    fmov s0, s12
    mov x0, x19
    bl _ai_set_speed
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x19, #EN_ID]
    add w9, w9, w10
    scvtf d13, w9
    fmov d0, #0.5
    fmul d0, d13, d0
    bl _sin
    DCONST d1, 0.05
    fmul d14, d0, d1                ; to the side it is not facing
    ldr s0, [x19, #EN_YAW]
    FCONST s1, 0.0174532925
    fmul s0, s0, s1
    fcvt d15, s0
    fmov d0, d15
    bl _cos
    str d0, [sp]
    fmov d0, d15
    bl _sin
    str d0, [sp, #8]
    fmov d1, #0.75
    fmul d0, d13, d1
    bl _sin
    DCONST d1, 0.05
    fmul d0, d0, d1
    ldp d2, d3, [sp]                ; cos, sin
    fadd d4, d3, d2
    fmul d0, d0, d4
    fmov d4, #0.25
    fmul d0, d0, d4
    fcvt d4, s12
    fmul d4, d4, d9
    DCONST d5, 0.1
    fmul d4, d4, d5
    fadd d0, d0, d4
    fmul d2, d14, d2
    fmul d3, d14, d3
    ldp d4, d5, [x19, #EN_VEL]
    ldr d6, [x19, #EN_VEL + 16]
    fadd d4, d4, d2
    fadd d5, d5, d0
    fadd d6, d6, d3
    stp d4, d5, [x19, #EN_VEL]
    str d6, [x19, #EN_VEL + 16]
    ldp d0, d1, [x19, #EN_POS]      ; it looks two blocks ahead
    ldr d2, [x19, #EN_POS + 16]
    ldr s3, [x20, #AI_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    fadd d3, d8, d8
    fadd d4, d10, d10
    fadd d0, d0, d3
    fadd d2, d2, d4
    fdiv d3, d9, d11
    fadd d1, d1, d3
    ldr w9, [x20, #AI_LCOOL]
    cmp w9, #0
    b.le 5f
    ldp d3, d4, [x20, #AI_LW]
    ldr d5, [x20, #AI_LW + 16]
    b 6f
5:  fmov d3, d0
    fmov d4, d1
    fmov d5, d2
6:  fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmov d6, #0.125
    fmul d0, d0, d6
    fmul d1, d1, d6
    fmul d2, d2, d6
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    fmov s3, #10.0
    mov w9, #40
    scvtf s4, w9
    mov x0, x19
    bl _ai_look_speed
    ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #HDF_MOVING
    str w9, [x19, #HD_FLAGS]
9:  LEAVE

; Lgu_post(EN*): Guardian.aiStep: it flops about on land; the beam holds its body
Lgu_post:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #4, 1f
    mov w9, #300
    str w9, [x19, #EN_AIR]
    b 3f
1:  bl Lgu_draw                     ; the spikes
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #1, 3f
    bl Lgu_draw
    bl Lgu_side
    ldr d1, [x19, #EN_VEL]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL]
    bl Lgu_draw
    bl Lgu_side
    ldp d1, d2, [x19, #EN_VEL + 8]
    fmov d3, #0.5
    fadd d1, d1, d3
    fadd d2, d2, d0
    stp d1, d2, [x19, #EN_VEL + 8]
    bl Lgu_draw
    mov w9, #360
    scvtf s1, w9
    fmul s0, s0, s1
    str s0, [x19, #EN_YAW]
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_GROUND
    str w9, [x19, #EN_FLAGS]
3:  ldr w9, [x19, #HD_FLAGS]
    tbz w9, #0, 4f
    ldr s0, [x19, #EN_HEADYAW]
    str s0, [x19, #EN_YAW]
    bl Lgu_time
    ldr w9, [x19, #HD_B]
    cmp w9, w10
    cinc w9, w9, lt
    str w9, [x19, #HD_B]
4:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lgu_time(x19 EN*) -> w10 ticks its beam takes. eq = an elder. Clobbers w11
Lgu_time:
    ldr w11, [x19, #HX_SPEC]
    mov w10, #80
    cmp w11, #SI_ELDER + 1
    b.ne 1f
    mov w10, #60
1:  ret
Lgu_draw:
    add x0, x19, #EN_RNG
    b _lr_float
; Lgu_side(s0) -> d0 (s0 * 2 - 1) * 0.4
Lgu_side:
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    fcvt d0, s0
    DCONST d1, 0.4
    fmul d0, d0, d1
    ret

; Lgu_spikes(x19 EN*, w1 damage type, x2 attacker): before the damage: a still guardian stings whoever hits
; it by hand; any blow makes it swim off. The arguments are the caller's x20, x21.
Lgu_spikes:
    SUB
    ldr w9, [x19, #HD_FLAGS]
    tbnz w9, #18, 2f
    cbz x21, 2f
    ADR x9, Ldmg_ids + DI_HAND * 4  ; the blows of a living attacker itself
    mov w10, #DI_HANDS
1:  ldr w11, [x9], #4
    cmp w11, w20
    b.eq 11f
    subs w10, w10, #1
    b.ne 1b
    b 2f
11:
    mov x0, x21
    ADR x9, Ldmg_ids + DI_THORNS * 4
    ldr w1, [x9]
    fmov s0, #2.0
    mov x2, x19
    bl Lhurt_who
2:  mov x0, x19
    bl _ai_stroll_now
    RETSUB

; MoveTowardsRestrictionGoal of an elder guardian (elder.s). State: f64[3]
GOALDEF _gl_elder_home, GF_MOVE | GF_LOOK, _elder_home_use, _elder_home_cont, _elder_home_start
; GuardianAttackGoal. State: i32 time
GOALDEF _gl_guardian_attack, GF_MOVE | GF_LOOK | GF_EVERY, Lga_use, Lga_cont, Lga_start, Lga_stop, Lga_tick
; Lga_info(x0 EN*, x1 TI*) -> w0 1 with its living target's data
Lga_info:
    ldr x0, [x0, #EN_TARGET]
    cbz x0, 1f
    SUB
    str x1, [sp, #-16]!
    bl _ai_info
    ldr x1, [sp], #16
    ldr w9, [x1, #TI_FLAGS]
    and w0, w0, w9
    and w0, w0, #1
    RETSUB
1:  mov w0, #0
    ret
Lga_use:
    stp x29, x30, [sp, #-16 - TI_SIZE]!
    mov x29, sp
    add x1, sp, #16
    bl Lga_info
    ldp x29, x30, [sp], #16 + TI_SIZE
    ret
Lga_cont:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lga_use
    cbz w0, 1f
    ldr x1, [sp, #16]
    ldr w9, [x1, #HX_SPEC]          ; an elder also when they are near
    cmp w9, #SI_ELDER + 1
    b.eq 1f
    ldr x0, [x1, #EN_TARGET]
    bl Lwho_d2
    fmov d1, #9.0
    fcmp d0, d1
    cset w0, gt
1:  ldp x29, x30, [sp], #32
    ret
Lga_start:
    mov w9, #-10
    str w9, [x2]
; Lga_look(EN*) -> w0 1: stops and looks at its target at once
Lga_look:
    stp x29, x30, [sp, #-32 - TI_SIZE]!
    mov x29, sp
    str x0, [sp, #16]
    bl _nav_stop
    ldr x0, [sp, #16]
    add x1, sp, #32
    bl Lga_info
    cbz w0, 1f
    ldr d0, [sp, #32 + TI_POS]
    ldr d1, [sp, #32 + TI_EYEY]
    ldr d2, [sp, #32 + TI_POS + 16]
    mov w9, #90
    scvtf s3, w9
    fmov s4, s3
    ldr x0, [sp, #16]
    bl _ai_look_speed
    mov w0, #1
1:  ldp x29, x30, [sp], #32 + TI_SIZE
    ret
Lga_stop:
    SUB
    str x0, [sp, #-16]!
    bl Luncharge
    ldr x0, [sp], #16
    mov x1, #0
    bl _ai_set_target
    RETSUB
Lga_tick:
    ENTER
    mov x19, x0
    mov x21, x2
    bl Lga_look
    cbz w0, 9f
    ldr x20, [x19, #EN_TARGET]
    mov x0, x19
    mov x1, x20
    bl _ai_sees
    cbz w0, 8f
    ldr w9, [x21]
    add w9, w9, #1
    str w9, [x21]
    cbnz w9, 1f
    ldr w9, [x19, #HD_FLAGS]        ; the beam. Entity event 21, the hum, is the client's
    orr w9, w9, #HDF_CHARGED
    str w9, [x19, #HD_FLAGS]
    str wzr, [x19, #HD_B]
    b 9f
1:  bl Lgu_time
    cmp w9, w10
    b.lt 9f
    fmov s0, #1.0                   ; magic, 2 more on hard, 2 more from an elder, then its own hit
    fmov s1, #3.0
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    cmp w9, #3
    fcsel s0, s1, s0, eq
    cmp w10, #60
    fmov s1, #2.0
    fadd s1, s0, s1
    fcsel s0, s1, s0, eq
    ADR x9, Ldmg_magic
    ldr w1, [x9]
    mov x0, x20
    mov x2, x19
    bl Lhurt_who
    mov x0, x19
    mov x1, x20
    bl Lhit
8:  mov x0, x19
    mov x1, #0
    bl _ai_set_target
9:  LEAVE

; ================================================================ zombie villager (zombie_villager.rs)
; HD_A the cure's time left + 1, HD_B the villager's level, HD_C its profession + 1, HD_D its type.
; Lfin_zvillager: ZombieVillager.finalizeSpawn: its type by the biome, no draw, then the zombie's
Lfin_zvillager:
    SUB
    mov x0, x19
    bl Lfeet
    ADR x9, _hostile_biome
    ldr x9, [x9]
    mov w0, #-1
    cbz x9, 1f
    ldr x0, [x19, #EN_LEVEL]
    blr x9
1:  mov w10, #0
    tbnz w0, #31, 3f
    ADR x11, Lbiomes
    ADR x12, Lbiometypes
    mov w9, #0
2:  ldr w13, [x11, w9, uxtw #2]
    cmp w13, w0
    b.eq 4f
    add w9, w9, #1
    cmp w9, #BI_COUNT
    b.ne 2b
    b 3f
4:  ldrb w10, [x12, w9, uxtw]
3:  str w10, [x19, #HD_D]
    bl Lfin_zombie
    RETSUB
; _hostile_villager_type(w0 biome id or -1) -> w0 the type of villagers there, 0 plains. Leaf.
FN _hostile_villager_type
    ADR x11, Lbiomes
    ADR x12, Lbiometypes
    mov w9, #0
    tbnz w0, #31, 2f
1:  ldr w13, [x11, w9, uxtw #2]
    cmp w13, w0
    b.eq 3f
    add w9, w9, #1
    cmp w9, #BI_COUNT
    b.ne 1b
2:  mov w0, #0
    ret
3:  ldrb w0, [x12, w9, uxtw]
    ret
; Lzv_pre(EN*) -> w0 1 when it became a villager: ZombieVillager.tick: the cure counts down by 1, and on one
; tick in a hundred by up to 14 more for the iron bars and beds around it
Lzv_pre:
    ldr w9, [x0, #HD_A]
    cbnz w9, 1f
    mov w0, #0
    ret
1:  ENTER
    mov x19, x0
    mov w20, #1
    add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.01
    fcmp s0, s1
    b.pl 8f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    fcvtzs w21, d0                  ; (int) x: toward zero
    fcvtzs w22, d1
    fcvtzs w23, d2
    sub w21, w21, #4
    sub w22, w22, #4
    sub w23, w23, #4
    mov w24, #0                     ; special blocks seen
    mov w25, #0
2:  mov w26, #0
3:  mov w27, #0
4:  cmp w24, #14
    b.ge 8f
    ldr x0, [x19, #EN_LEVEL]
    add w1, w21, w25
    add w2, w22, w26
    add w3, w23, w27
    bl _lvl_get
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    TAG w0, T_CURING
    tbnz w0, #31, 5f
    bl _tag_has
    cbz w0, 5f
    add w24, w24, #1
    add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.3
    fcmp s0, s1
    cinc w20, w20, mi
5:  add w27, w27, #1
    cmp w27, #8
    b.ne 4b
    add w26, w26, #1
    cmp w26, #8
    b.ne 3b
    add w25, w25, #1
    cmp w25, #8
    b.ne 2b
8:  ldr w9, [x19, #HD_A]
    sub w9, w9, w20
    cmp w9, #1
    csinc w9, w9, wzr, gt
    str w9, [x19, #HD_A]
    mov w0, #0
    b.gt 9f
    ADR x9, _hostile_cured
    ldr x9, [x9]
    cbz x9, 9f
    mov x0, x19
    blr x9
9:  LEAVE
; _hostile_cure(EN*, w1 ticks) -> w0 1 when it is a zombie villager: startConverting: strength for weakness,
; and the sound. Vanilla waits 3600 + nextInt(2401) of its own random; the caller draws that.
FN _hostile_cure
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d9, [sp, #32]
    mov x19, x0
    mov w20, w1
    bl Lready
    ldr w9, [x19, #HX_SPEC]
    mov w0, #0
    cmp w9, #SI_ZOMBIEVILLAGER + 1
    b.ne 9f
    add w9, w20, #1
    str w9, [x19, #HD_A]
    ADR x9, Leffects
    ldr w1, [x9, #X_WEAKNESS * 4]
    mov x0, x19
    bl _ent_remove_effect
    ADR x9, Leffects
    ldr w1, [x9, #X_STRENGTH * 4]
    mov x0, x19
    mov w2, #0
    mov w3, w20
    mov w4, #6
    bl _ent_add_effect
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #1.0
    fadd s9, s1, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.7
    FCONST s2, 0.3
    fmul s0, s0, s1
    fadd s4, s0, s2
    fmov s3, s9
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldr s5, [x19, #E_EYE]
    fcvt d5, s5
    fadd d1, d1, d5
    SOUNDID w1, S_ZVCURE
    ldr x0, [x19, #EN_LEVEL]
    tbnz w1, #31, 1f
    bl _lvl_sound
1:  mov w0, #1
9:  ldr d9, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; ================================================================ crossbows (illager.rs CrossbowAttack)
; HDF_CHARGED = loaded, HDF_CHARGING = it draws the string, AI_USING its ticks. The arrow in the stack's own
; component is not kept: the flag stands for it.
.set CB_SPEED, 0        ; f64
.set CB_R2, 8           ; f64 radius squared
.set CB_STOP2, 16       ; f64 where a piglin stops, squared; 0 = the goal of a pillager
.set CS_STATE, 0        ; i32 0 not loaded, 1 loading, 2 loaded, 3 ready
.set CS_SEE, 4          ; i32 ticks it has seen the target, below 0 not seen
.set CS_DELAY, 8        ; i32 to the shot
.set CS_PATH, 12        ; i32 to the next path
.set CS_PLAYED, 16      ; u32 1 loading_start, 2 loading_middle
GOALDEF _gl_crossbow, GF_MOVE | GF_LOOK | GF_EVERY, Lcb_use, 0, Lcb_start, Lcb_stop, Lcb_tick
; Lcb_hand(EN*) -> w0 0 crossbow in the main hand, 1 in the off hand, -1 none. Keeps x1 up.
Lcb_hand:
    ITEMID w9, I_CROSSBOW
    add x10, x0, #EQ_MAIN
    mov w0, #0
    ldp w11, w12, [x10]
    cmp w12, #0
    ccmp w11, w9, #0, gt
    b.eq 1f
    mov w0, #1
    ldp w11, w12, [x10, #EQ_OFF - EQ_MAIN]
    cmp w12, #0
    ccmp w11, w9, #0, gt
    b.eq 1f
    mov w0, #-1
1:  ret
Lcb_use:
    stp x29, x30, [sp, #-32 - TI_SIZE]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lcb_hand
    mov w9, w0
    mov w0, #0
    tbnz w9, #31, 1f
    ldr x0, [sp, #16]
    ldr x0, [x0, #EN_TARGET]
    add x1, sp, #32
    bl Lfoe
1:  ldp x29, x30, [sp], #32 + TI_SIZE
    ret
Lcb_start:
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_AGGRESSIVE
    str w9, [x0, #EN_FLAGS]
    ret
Lcb_stop:
    ldr w9, [x0, #EN_FLAGS]
    and w9, w9, #~EF2_AGGRESSIVE
    str w9, [x0, #EN_FLAGS]
    str wzr, [x2, #CS_SEE]
    str wzr, [x2, #CS_STATE]
    str wzr, [x1, #AI_USING]
    ldr w9, [x0, #HD_FLAGS]
    mov w10, #HDF_CHARGED | HDF_CHARGING
    bic w9, w9, w10
    str w9, [x0, #HD_FLAGS]
    mov x1, #0
    b _ai_set_target
Lcb_tick:
    ENTER TI_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    ldr x23, [x19, #EN_TARGET]
    cbz x23, 9f
    mov x0, x23
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    mov x0, x19
    mov x1, x23
    bl _ai_sees
    cmp w0, #0
    cset w24, ne
    ldr w9, [x21, #CS_SEE]
    cmp w9, #0
    cset w10, gt
    cmp w10, w24
    csel w9, w9, wzr, eq
    mov w10, #-1
    cmp w24, #0
    csinc w10, w10, wzr, eq
    add w9, w9, w10
    str w9, [x21, #CS_SEE]
    mov x0, x23
    mov x1, x19
    bl Lwho_d2
    fmov d8, d0
    ldr d1, [x22, #CB_STOP2]
    fcmp d1, #0.0
    b.eq 1f
    fcmp d8, d1                     ; a piglin walks until it sees the target strictly inside
    cset w25, ge
    eor w9, w24, #1
    orr w25, w25, w9
    b 2f
1:  ldr d1, [x22, #CB_R2]           ; a pillager until it has seen it for 5 ticks in its radius
    fcmp d8, d1
    cset w25, gt
    ldr w9, [x21, #CS_SEE]
    cmp w9, #5
    csinc w25, w25, wzr, ge
    ldr w9, [x21, #CS_DELAY]
    cmp w9, #0
    csel w25, w25, wzr, eq
2:  cbz w25, 3f
    ldr w9, [x21, #CS_PATH]
    subs w9, w9, #1
    str w9, [x21, #CS_PATH]
    b.gt 4f
    ldr d0, [x22, #CB_SPEED]
    ldr d1, [x22, #CB_STOP2]
    fcmp d1, #0.0
    b.ne 21f
    ldr w9, [x21, #CS_STATE]
    cbz w9, 21f
    fmov d1, #0.5
    fmul d0, d0, d1
21: mov x0, x19
    mov x1, x23
    mov w2, #1
    bl _nav_move_who
    RINT_OWN 21
    add w0, w0, #20
    str w0, [x21, #CS_PATH]
    b 4f
3:  str wzr, [x21, #CS_PATH]
    mov x0, x19
    bl _nav_stop
4:  ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS + 16]
    fmov s3, #30.0
    fmov s4, #30.0
    mov x0, x19
    bl _ai_look_speed
    ldr w9, [x21, #CS_STATE]
    cmp w9, #1
    b.eq 6f
    b.gt 7f
    eor w10, w25, #1                ; not loaded: it loads where it stands, a piglin anywhere in its radius
    ldr d1, [x22, #CB_STOP2]
    fcmp d1, #0.0
    b.eq 5f
    ldr d1, [x22, #CB_R2]
    fcmp d8, d1
    csel w10, w24, wzr, mi
5:  cbz w10, 9f
    mov w9, #1
    str w9, [x21, #CS_STATE]
    ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #HDF_CHARGING
    str w9, [x19, #HD_FLAGS]
    mov x0, x19
    bl Lcb_hand
    cmp w0, #0
    cset w0, ne
    stp wzr, w0, [x20, #AI_USING]   ; and AI_USEHAND
    b 9f
6:  bl Lcb_sounds
    ldr w9, [x20, #AI_USING]
    add w9, w9, #1
    str w9, [x20, #AI_USING]
    cmp w9, #25                     ; Quick Charge is missing
    b.lt 9f
    bl Lcb_sounds
    str wzr, [x20, #AI_USING]
    mov w9, #2
    str w9, [x21, #CS_STATE]
    ldr w9, [x19, #HD_FLAGS]
    and w9, w9, #~HDF_CHARGING
    orr w9, w9, #HDF_CHARGED
    str w9, [x19, #HD_FLAGS]
    ldr x0, [x19, #EN_LEVEL]        ; the pitch from the level's random
    add x0, x0, #LVL_RNG
    bl _lr_float
    fmov s1, #0.5
    fmul s0, s0, s1
    fmov s3, #1.0
    fadd s0, s0, s3
    fdiv s0, s3, s0
    FCONST s1, 0.2
    fadd s4, s0, s1
    mov x0, x19
    mov w1, #S_XLOADEND
    bl Lsound
    RINT_OWN 20
    add w0, w0, #20
    str w0, [x21, #CS_DELAY]
    b 9f
7:  cmp w9, #3
    b.eq 8f
    ldr w9, [x21, #CS_DELAY]
    subs w9, w9, #1
    str w9, [x21, #CS_DELAY]
    b.ne 9f
    mov w9, #3
    str w9, [x21, #CS_STATE]
    b 9f
8:  cbz w24, 9f
    mov x0, x19
    mov x1, sp
    bl Lcb_shoot
    str wzr, [x21, #CS_STATE]
    mov x0, x19
    bl Luncharge
9:  LEAVE
; Lcb_sounds(x19 EN*, x20 AI*, x21 state): CrossbowItem.onUseTick: at 20% and 50% of 25 ticks, each once
Lcb_sounds:
    ldr w9, [x20, #AI_USING]
    ldr w10, [x21, #CS_PLAYED]
    cmp w9, #5
    b.ge 1f
    str wzr, [x21, #CS_PLAYED]
    ret
1:  SUB
    tbnz w10, #0, 2f
    orr w10, w10, #1
    str w10, [x21, #CS_PLAYED]
    mov w1, #S_XLOADSTART
    bl 5f
2:  ldr w9, [x20, #AI_USING]
    ldr w10, [x21, #CS_PLAYED]
    cmp w9, #13
    b.lt 3f
    tbnz w10, #1, 3f
    orr w10, w10, #2
    str w10, [x21, #CS_PLAYED]
    mov w1, #S_XLOADMID
    bl 5f
3:  RETSUB
5:  mov x0, x19
    fmov s3, #0.5
    fmov s4, #1.0
    b Lsound
; Lcb_shoot(EN*, const TI*): performCrossbowAttack: the skeleton's aim, a third of the height taken as a
; product. The shot's pitch is 1 without a draw.
Lcb_shoot:
    ENTER HA_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, sp
    bl Laim
    fmov d0, #2.0
    str d0, [x21, #HA_BASE]
    ldr d0, [x20, #TI_BOX + 8]
    ldr d1, [x20, #TI_BOX + 32]
    fsub d1, d1, d0
    DCONST d2, 0.3333333333333333
    fmul d1, d1, d2
    fadd d0, d0, d1
    ldr d1, [x21, #HA_POS + 8]
    fsub d0, d0, d1
    ldr d1, [x21, #HA_DIR]
    ldr d2, [x21, #HA_DIR + 16]
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d1, d1, d2
    fsqrt d1, d1
    FCONST s2, 0.2
    fcvt d2, s2
    fmul d1, d1, d2
    fadd d0, d0, d1
    str d0, [x21, #HA_DIR + 8]
    ADR x9, _hostile_arrow
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x19
    mov x1, x21
    blr x9
1:  mov x0, x19
    mov w1, #S_XSHOOT
    fmov s3, #1.0
    fmov s4, #1.0
    bl Lsound
    LEAVE

; ================================================================ pillager and vindicator (illager.rs)
; Outside raids only: their doors, the raid walk, patrols and holding ground are in raiders.s.
; Lfin_pillager: a crossbow, enchantments, one in 300 enchanted again, raider
Lfin_pillager:
    SUB
    mov w0, #I_CROSSBOW
    mov x1, #EQ_MAIN
    bl Lgive
    bl Lfin_enchant
    mov w9, #300
    mov x0, x21
    mov w1, w9
    bl _lr_bound
    cbnz w0, 1f
    ADR x9, _hostile_enchant        ; Pillager.enchantSpawnedWeapon
    ldr x9, [x9]
    cbz x9, 1f
    add x0, x19, #EQ_MAIN
    mov x1, x21
    fmov s0, s8
    mov w2, #1
    blr x9
1:  bl Lfin_raider
    RETSUB
Lfin_vindicator:
    SUB
    bl Lfin_raider
    mov w0, #I_IRONAXE
    mov x1, #EQ_MAIN
    bl Lgive
    bl Lfin_enchant
    RETSUB
; Lvi_custom(EN*, AI*): customServerAiStep: who is named Johnny once stays one, whatever its name becomes
Lvi_custom:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_NAMED
    b.eq 1f
    ldr w9, [x0, #HD_FLAGS]
    tbz w9, #22, 2f                 ; HDF_JOHNNY
1:  ret
2:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    str xzr, [sp, #32]              ; 16 bytes: a longer name must come back longer
    add x1, sp, #32
    mov x2, #16
    bl _name_plain
    ldr x9, [sp, #32]
    MOV64 x10, 0x0000796e6e686f4a   ; "Johnny"
    cmp x9, x10
    ccmp x0, #6, #0, eq
    b.ne 3f
    ldr w9, [x19, #HD_FLAGS]
    orr w9, w9, #HDF_JOHNNY
    str w9, [x19, #HD_FLAGS]
3:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; Lvi_johnny(EN*) -> w0: a vindicator named Johnny attacks everything
Lvi_johnny:
    ldr w9, [x0, #HD_FLAGS]
    ubfx w0, w9, #22, #1            ; HDF_JOHNNY
    ret
Lall:
    mov w0, #1
    ret

; ================================================================ zombified piglin (undead.rs, target.rs)
; Lzp_pre(EN*) -> 0: validate_piglin_anger: a dead or gone target is dropped, spent anger forgotten
Lzp_pre:
    ldr x9, [x0, #EN_AI]
    cbnz x9, 1f
    mov w0, #0
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x9
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #1
    b.ls 2f
    bl _ai_target
    cbz x0, 11f
    ldr w9, [x0, #EN_FLAGS]
    tbnz w9, #0, 2f
11: mov x0, x19
    mov x1, #0
    bl _ai_set_target
2:  ldr x9, [x19, #EN_TARGET]
    ldr w10, [x20, #NA_LEFT]
    ldr x11, [x20, #NA_AT]
    orr x9, x9, x10
    cbnz x9, 9f
    cbz x11, 9f
    bl Langer_stop
9:  mov w0, #0
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lzp_custom(EN*, AI*): customServerAiStep. The delays drawn when it gets a target are drawn here, at the end
; of the goals of the same tick.
Lzp_custom:
    ENTER 48 + 64 * 8
    mov x19, x0
    mov x20, x1
    ldr x21, [x19, #EN_TARGET]
    ldr w9, [x20, #PG_HAD]
    cmp x21, #0
    cset w10, ne
    str w10, [x20, #PG_HAD]
    cbz w10, 1f
    cbnz w9, 1f
    RINT_OWN 21
    str w0, [x20, #PG_SOUND]
    RINT_OWN 41
    add w0, w0, #80
    str w0, [x20, #PG_ALERT]
1:  ldr w22, [x20, #NA_LEFT]
    ldr w23, [x19, #HD_FLAGS]
    cmp w22, #0
    b.le 4f
    sub w22, w22, #1
    str w22, [x20, #NA_LEFT]
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #7, 2f                 ; a baby is no faster
    tbnz w23, #5, 2f
    orr w23, w23, #HDF_ANGRY
    str w23, [x19, #HD_FLAGS]
    mov x0, x19
    bl Lapply
2:  ldr w9, [x20, #PG_SOUND]        ; playFirstAngerSoundIn
    cmp w9, #0
    b.le 3f
    subs w9, w9, #1
    str w9, [x20, #PG_SOUND]
    b.ne 3f
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s8, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fsub s0, s8, s0
    FCONST s1, 0.2
    fmul s0, s0, s1
    fmov s1, #1.0
    fmov s2, #1.5
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    fcsel s1, s2, s1, ne
    fadd s0, s0, s1
    FCONST s1, 1.8
    fmul s4, s0, s1
    fmov s3, #2.0
    mov x0, x19
    mov w1, #S_ZPANGRY
    bl Lsound
3:  cbnz w22, 5f
    cbnz x21, 5f
    bl Langer_stop
    b 5f
4:  tbz w23, #5, 5f
    and w23, w23, #~HDF_ANGRY
    str w23, [x19, #HD_FLAGS]
    mov x0, x19
    bl Lapply
5:  ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_AGGRESSIVE
    cbz x21, 51f
    orr w9, w9, #EF2_AGGRESSIVE
51: str w9, [x19, #EN_FLAGS]
    cbz x21, 9f
    add x0, x20, #NA_AT             ; updatePersistentAnger
    mov x1, x21
    bl _ai_remember
    RINT_OWN 381
    add w0, w0, #400
    str w0, [x20, #NA_LEFT]
    str wzr, [x20, #NA_ENDED]
    ldr w9, [x20, #PG_ALERT]        ; maybeAlertOthers
    cmp w9, #0
    b.le 6f
    sub w9, w9, #1
    str w9, [x20, #PG_ALERT]
    b 9f
6:  mov x0, x19
    mov x1, x21
    bl _ai_sees
    cbz w0, 8f
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS + 16]
    ldr d11, [x20, #AI_FOLLOW]
    fmov d0, #1.0
    fadd d11, d11, d0
    fmov d12, #11.0
    fsub d0, d8, d11
    fsub d1, d9, d12
    fsub d2, d10, d11
    fadd d3, d8, d11
    fadd d4, d9, d12
    fadd d5, d10, d11
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    mov w22, w0
    add x23, sp, #48
7:  cbz w22, 8f
    sub w22, w22, #1
    ldr x24, [x23], #8
    cmp x24, x19
    b.eq 7b
    ldr w9, [x24, #EN_TYPE]
    ldr w10, [x19, #EN_TYPE]
    cmp w9, w10
    b.ne 7b
    ldr w9, [x24, #EN_FLAGS]
    tbz w9, #0, 7b
    ldr x9, [x24, #EN_TARGET]
    cbnz x9, 7b
    ldp d0, d1, [x24, #EN_POS]
    ldr d2, [x24, #EN_POS + 16]
    fabd d0, d0, d8
    fabd d1, d1, d9
    fabd d2, d2, d10
    fcmp d0, d11
    b.gt 7b
    fcmp d1, d12
    b.gt 7b
    fcmp d2, d11
    b.gt 7b
    mov x0, x24
    mov x1, x21
    bl _ai_set_target
    b 7b
8:  RINT_OWN 41
    add w0, w0, #80
    str w0, [x20, #PG_ALERT]
9:  LEAVE

; ================================================================ piglin and hoglin (piglin.rs)
; Fighting, walking and the change outside the nether. HD_A counts the ticks there, HDF_FIGHT = its activity
; is the fight. Missing: gold (bartering, admiring, picking up), retreats, hunting, celebrating, riding,
; repellents, visits, telling others and breeding.
; Lfin_piglin: baby or weapon, the wait before its first hunt (drawn only), golden armour, mob
Lfin_piglin:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x26, [sp, #16]
    cmp w22, #RSN_STRUCTURE
    b.eq 3f
    RFLOAT x21
    FCONST s1, 0.2
    fcmp s0, s1
    b.pl 1f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    b 3f
1:  ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #7, 3f
    RFLOAT x24
    fmov s1, #0.5
    fcmp s0, s1
    mov w0, #I_CROSSBOW
    b.mi 2f
    RINT x24, 10
    cmp w0, #0
    mov w0, #I_GOLDSPEAR
    mov w9, #I_GOLDSWORD
    csel w0, w0, w9, eq
2:  mov x1, #EQ_MAIN
    bl Lgive
3:  mov x0, x21
    mov w1, #1801
    bl _lr_bound
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #7, 6f
    mov w26, #0
4:  RFLOAT x21
    FCONST s1, 0.1
    fcmp s0, s1
    b.pl 5f
    add w0, w26, #8                 ; golden helmet, chestplate, leggings, boots
    mov w1, #EQ_HEAD
    sub w1, w1, w26, lsl #5
    bl Lgive
5:  add w26, w26, #1
    cmp w26, #4
    b.ne 4b
6:  bl Lfin_enchant
    bl Lfin_mob
    ldr x26, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lfin_hoglin: one in five a baby of 24000 ticks
Lfin_hoglin:
    SUB
    RFLOAT x21
    FCONST s1, 0.2
    fcmp s0, s1
    b.pl 1f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    ldr x9, [x19, #EN_AI]
    mov w10, #-24000
    cbz x9, 1f
    str w10, [x9, #AI_GROWTH]
1:  bl Lfin_mob
    mov x0, x19
    bl Lhg_attack
    RETSUB
; Lhg_attack(EN*): its attack damage by age: 0.5 for a baby
Lhg_attack:
    SUB
    bl Let
    ldr s0, [x9, #ET_ATTACK]
    fmov s1, #0.5
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    fcsel s0, s1, s0, ne
    str s0, [x0, #HX_ATTACK]
    RETSUB
; Lhg_step(EN*): Hoglin.aiStep: the headbutt shown (HD_C, ticks left) runs down, and it grows up
Lhg_step:
    ldr w9, [x0, #HD_C]
    cmp w9, #0
    cset w10, gt
    sub w9, w9, w10
    str w9, [x0, #HD_C]
    ldr x9, [x0, #EN_AI]
    cbz x9, 9f
    ldr w10, [x9, #AI_GROWTH]
    cbz w10, 9f
    cmp w10, #0
    mov w11, #1
    cneg w11, w11, gt
    add w10, w10, w11
    str w10, [x9, #AI_GROWTH]
    cbnz w10, 9f
    tbz w11, #31, 1f                ; the pause after breeding is over
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w9, [x0, #EN_FLAGS]
    and w9, w9, #~EF2_BABY
    str w9, [x0, #EN_FLAGS]
    bl Lhg_attack
    ldr x0, [sp, #16]
    bl Lapply
    ldp x29, x30, [sp], #32
9:  ret
; Lhg_walk(EN*, w1-w3) -> s0: 10 on crimson nylium
Lhg_walk:
    SUB
    sub w2, w2, #1
    ldr x0, [x0, #EN_LEVEL]
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, Lblocks
    ldr w10, [x10, #B_NYLIUM * 4]
    movi d0, #0
    fmov s1, #10.0
    cmp w9, w10
    fcsel s0, s1, s0, eq
    RETSUB
; Lpg_zombifies(EN*) -> w0 1: isConverting: outside the nether, not immune
Lpg_zombifies:
    ldr x9, [x0, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIM]
    ldr w10, [x0, #HD_FLAGS]
    cmp w9, #1
    cset w0, ne
    ubfx w10, w10, #20, #1          ; HDF_IMMUNE
    bic w0, w0, w10
    ret
; Lpg_sound(x19 EN*) -> w1 the sound id of what a piglin or hoglin is doing
Lpg_sound:
    SUB
    mov x0, x19
    bl Lpg_zombifies
    ldr w9, [x19, #HX_SPEC]
    ldr w10, [x19, #HD_FLAGS]
    ubfx w10, w10, #23, #1          ; HDF_FIGHT
    cmp w9, #SI_HOGLIN + 1
    b.eq 2f
    mov w1, #S_PGANGRY
    cbnz w10, 4f
    mov w1, #S_PGRETREAT
    cbnz w0, 4f
    b 3f
2:  mov w1, #S_HGRETREAT
    cbnz w0, 4f
    mov w1, #S_HGANGRY
    cbnz w10, 4f
3:  bl Lspec_x19                    ; the plain grunt
    ldr w1, [x10, #RT_SND]
    RETSUB
4:  ADR x9, Lsounds
    ldr w1, [x9, w1, uxtw #2]
    RETSUB
; Lpg_custom(EN*, AI*): updateActivity with its sound, then the conversion
Lpg_custom:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #0
    cset w9, ne
    ldr w10, [x19, #EN_FLAGS]
    and w10, w10, #~EF2_AGGRESSIVE
    orr w11, w10, #EF2_AGGRESSIVE
    csel w10, w11, w10, ne
    str w10, [x19, #EN_FLAGS]
    ldr w10, [x19, #HD_FLAGS]
    ubfx w11, w10, #23, #1
    cmp w11, w9
    b.eq 1f
    bfi w10, w9, #23, #1
    str w10, [x19, #HD_FLAGS]
    bl Lpg_sound
    mov x0, x19
    bl Lvoice
1:  mov x0, x19
    bl Lpg_zombifies
    ldr w9, [x19, #HD_A]
    add w9, w9, #1
    cmp w0, #0
    csel w9, w9, wzr, ne
    str w9, [x19, #HD_A]
    cmp w9, #300
    b.le 9f
    mov w20, #SI_ZOGLIN
    SOUNDID w1, S_HGCONV            ; heard in peaceful too
    ldr w9, [x19, #HX_SPEC]
    cmp w9, #SI_HOGLIN + 1
    b.eq 3f
    mov w20, #SI_ZOMBIFIEDPIGLIN
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    cbz w9, 2f
    SOUNDID w1, S_PGCONV
3:  mov x0, x19
    bl Lvoice
2:  ldr w9, [x19, #HD_FLAGS]
    MOV32 w10, (HDF_FIGHT | HDF_CHARGED | HDF_CHARGING | HDF_NOHUNT)
    bic w9, w9, w10
    str w9, [x19, #HD_FLAGS]
    mov x0, x19
    mov w1, w20
    mov w2, #-1
    bl Lconvert
    ADR x9, Leffects
    ldr w1, [x9, #X_NAUSEA * 4]
    tbnz w1, #31, 9f
    mov x0, x19
    mov w2, #0
    mov w3, #200
    mov w4, #6
    bl _ent_add_effect
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lpg_hurt(EN*, w1 damage type, x2 attacker): a baby never hits back
Lpg_hurt:
    ldr w9, [x0, #EN_FLAGS]
    ldr x10, [x0, #EN_AI]
    tbz w9, #7, 1f
    cbz x10, 1f
    stp xzr, xzr, [x10, #AI_HURTBY]
1:  ret
; Lpg_player(EN*) -> w0: an adult attacks a player without gold
Lpg_player:
    ldr w9, [x0, #EN_FLAGS]
    ADR x10, _hostile_gold
    ldr w10, [x10]
    cmp w10, #0
    cset w0, eq
    ubfx w9, w9, #7, #1
    bic w0, w0, w9
    ret
; Lpg_adult(EN*) -> w0
Lpg_adult:
    ldr w9, [x0, #EN_FLAGS]
    ubfx w9, w9, #7, #1
    eor w0, w9, #1
    ret
; FightMelee: the melee goal while it holds neither a crossbow nor a spear
WRAPGOAL _gl_piglin_melee, _gl_melee, GF_MOVE | GF_LOOK | GF_EVERY, Lpm_use, Lpm_cont, Lsa_start, Lsa_stop
Lpm_use:
    mov w4, #GL_USE
    b 1f
Lpm_cont:
    mov w4, #GL_CONT
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x5, x0
    bl Lcb_hand
    tbz w0, #31, 3f
    add x0, x5, #EN_EQUIP
    bl _spear_of
    cbnz x0, 3f
    mov x0, x5
    ldp x29, x30, [sp], #16
    ADR x9, _gl_melee
    ldr x9, [x9, x4]
    br x9
3:  ldp x29, x30, [sp], #16
    mov w0, #0
    ret
; Lhg_hit(EN*, who) -> w0: HoglinBase.hurtAndThrowTarget: half its damage and a random part of it, then up and
; away. The player is thrown by _hostile_push.
Lhg_hit:
    ENTER TI_SIZE
    mov x19, x0
    mov x20, x1
    mov w9, #10                     ; the headbutt shown, whether it hurts or not
    str w9, [x19, #HD_C]
    ldr w21, [x19, #EN_FLAGS]
    ldr s8, [x19, #HX_ATTACK]
    tbnz w21, #7, 1f
    fcvtzs w1, s8
    cmp w1, #0
    b.le 1f
    add x0, x19, #EN_RNG
    bl _lr_bound
    scvtf s0, w0
    fmov s1, #0.5
    fmul s1, s8, s1
    fadd s8, s1, s0
1:  mov x0, x20
    ADR x9, Ldmg_mob
    ldr w1, [x9]
    fmov s0, s8
    mov x2, x19
    bl Lhurt_who
    mov w22, w0
    tbnz w21, #7, 8f
    mov x0, x20
    mov x1, sp
    bl _ai_info
    cbz w0, 8f
    movi d8, #0                     ; its knockback resistance
    cmp x20, #1
    b.ne 2f
    ADR x9, _hostile_vt
    ldr x0, [x9]
    cbz x0, 3f
    mov w1, #10                     ; AT_KBRES of vitals.s
    bl _vit_attr
    fmov d8, d0
    b 3f
2:  ldr s0, [x20, #E_KBRES]
    fcvt d8, s0
3:  fmov d0, #1.0                   ; the hoglin's attack_knockback (its type attribute; not in the pack)
    fsub d8, d0, d8
    fcmp d8, #0.0
    b.le 8f
    ldr d9, [sp, #TI_POS]
    ldr d10, [sp, #TI_POS + 16]
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS + 16]
    fsub d9, d9, d0
    fsub d10, d10, d1
    RINT_OWN 21
    sub w0, w0, #10                 ; whole degrees taken as radians, as in vanilla
    scvtf s0, w0
    fcvt d11, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #0.5
    fmul s0, s0, s1
    FCONST s1, 0.2
    fadd s0, s0, s1
    fcvt d0, s0
    fmul d12, d8, d0
    fmul d0, d9, d9
    fmul d1, d10, d10
    fadd d0, d0, d1
    fsqrt d0, d0
    DCONST d1, 9.999999747378752e-6
    fdiv d9, d9, d0
    fdiv d10, d10, d0
    movi d2, #0
    fcmp d0, d1
    fcsel d9, d2, d9, mi
    fcsel d10, d2, d10, mi
    fmul d9, d9, d12
    fmul d10, d10, d12
    fmov d0, d11
    bl _jm_cos
    fcvt d13, s0
    fmov d0, d11
    bl _jm_sin
    fcvt d14, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fcvt d1, s0
    fmul d1, d8, d1
    fmov d2, #0.5
    fmul d1, d1, d2                 ; up
    fmul d0, d9, d13
    fmul d2, d10, d14
    fadd d0, d0, d2
    fmul d2, d10, d13
    fmul d3, d9, d14
    fsub d2, d2, d3
    cmp x20, #1
    b.eq 4f
    ldp d3, d4, [x20, #EN_VEL]
    ldr d5, [x20, #EN_VEL + 16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x20, #EN_VEL]
    str d5, [x20, #EN_VEL + 16]
    b 8f
4:  ADR x9, _hostile_push
    ldr x9, [x9]
    cbz x9, 8f
    blr x9
8:  mov x0, x19
    ldr w9, [x19, #HX_SPEC]
    mov w1, #S_HGATTACK
    mov w10, #S_ZGATTACK
    cmp w9, #SI_ZOGLIN + 1
    csel w1, w10, w1, eq
    fmov s3, #1.0
    fmov s4, #1.0
    bl Lsound_mid
    mov w0, w22
    LEAVE

; ================================================================ zoglin (piglin.rs register_zoglin, zoglin_step)
; The hoglin's headbutt, throw and babies that stay small; after everything but creepers and its own kind
; Lfin_zoglin: one in five a baby
Lfin_zoglin:
    SUB
    RFLOAT x21
    FCONST s1, 0.2
    fcmp s0, s1
    b.pl 1f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
1:  bl Lfin_mob
    mov x0, x19
    bl Lhg_attack
    RETSUB
; Lzg_custom(EN*, AI*): Zoglin.updateActivity: the angry grunt when a fight begins
Lzg_custom:
    ldr x9, [x0, #EN_TARGET]
    cmp x9, #0
    cset w9, ne
    ldr w10, [x0, #HD_FLAGS]
    ubfx w11, w10, #23, #1          ; HDF_FIGHT
    bfi w10, w9, #23, #1
    str w10, [x0, #HD_FLAGS]
    cmp w9, w11
    b.ls 9f
    SOUNDID w1, S_ZGANGRY
    b Lvoice
9:  ret
; Lzg_prey(EN* self, EN* who) -> w0: Zoglin.isTargetable
Lzg_prey:
    ldr w9, [x1, #EN_TYPE]
    ADR x10, Lrt
    ldr w11, [x10, #SI_CREEPER * RT_SIZE + RT_TYPE]
    ldr w12, [x10, #SI_ZOGLIN * RT_SIZE + RT_TYPE]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    cset w0, ne
    ret

; ================================================================ breeze (breeze.rs, monster_brain.rs)
; It has no goals but a brain: memories that run out, sensors that look every 20 ticks, and behaviours that
; belong to the core, the idle or the fight activity. Lengths of behaviours are drawn from the level's random,
; the rest from its own, the order of the two idle ones from a random of their own. HD_A = pose, HD_B, HD_C,
; HD_D, HD_E, HD_FUSE, HD_RADIUS = age + 1 at which it began to idle, slide, slide back, inhale, jump, shoot.
; The crumbs and the trail of the jump are particles nobody draws here; only their draw is made.
.set BP_STANDING, 0
.set BP_SHOOTING, 1
.set BP_INHALING, 2
.set BP_JUMPING, 3
.set BP_SLIDING, 4
; its AI_USER, in x21
.set BZ_FLAGS, 0        ; u32, bit numbers BN_*
.set BZ_SHOOT, 4        ; u8 each: ticks a memory still lives + 1, 0 = absent
.set BZ_CHARGE, 5
.set BZ_RECOVER, 6
.set BZ_SHOOTCD, 7
.set BZ_JUMPCD, 8
.set BZ_INHALE, 9
.set BZ_SENS, 12        ; i8[4] ticks to the next look of a sensor
.set BZ_NEAR, 16        ; WH NEAREST_ATTACKABLE
.set BZ_HURTWHO, 32     ; WH who hurt it last
.set BZ_HURTAT, 48      ; i32 HURT_BY: age + 1 of the damage it remembers
.set BZ_POSITIVES, 52   ; i32 ticks its target may still stay out of reach
.set BZ_ENDS, 56        ; i32[5] game time at which these end: swimming, sliding, doing nothing, shooting, jumping
.set BZ_COOL, 76        ; i32 slide: tries to wait after it was stuck
.set BZ_WALK, 80        ; i32[3] walk target, i32 how close is there
.set BZ_CLOSE, 92
.set BZ_JT, 96          ; i32[3] jump target
.set BZ_SINCE, 108      ; i32 game time since it cannot reach its walk target
.set BZ_ORDER, 112      ; u64 LR state of the shuffled list
.set BZ_WHIRL, 120      ; i32 ticks to the whirl sound
.set BZ_LASTHIT, 124    ; i32 age + 1 of the last damage
.set BN_INIT, 0
.set BN_FIGHT, 1        ; the activity is the fight
.set BN_SWIM, 2         ; running behaviours
.set BN_SLIDE, 3
.set BN_NOTHING, 4
.set BN_SHOOT, 5
.set BN_JUMP, 6
.set BN_ORDER, 7        ; the stroll stands before doing nothing in the shuffled list
.set BN_WALK, 8         ; memories without an end
.set BN_JT, 9
.set BN_LEAVING, 10
.set BN_SINCE, 11
.set BN_SEEN, 12        ; three bits: the pose its animations last saw
.zerofill __DATA,__bss,Lbz_q,TI_SIZE,3        ; TI of whoever was asked about last
.zerofill __DATA,__bss,Lbz_b,16,3             ; i32[3] block Lbz_snap found
.zerofill __DATA,__bss,Lbz_v,24,3             ; f64[3] velocity Lbz_leap found

.macro IFSET bit, label
    ldr w9, [x21, #BZ_FLAGS]
    tbnz w9, #\bit, \label
.endm
.macro IFCLR bit, label
    ldr w9, [x21, #BZ_FLAGS]
    tbz w9, #\bit, \label
.endm
.macro SETF bit
    ldr w9, [x21, #BZ_FLAGS]
    orr w9, w9, #(1 << \bit)
    str w9, [x21, #BZ_FLAGS]
.endm
.macro CLRF bit
    ldr w9, [x21, #BZ_FLAGS]
    and w9, w9, #~(1 << \bit)
    str w9, [x21, #BZ_FLAGS]
.endm
; branches while the memory at \at lives, or when it does not
.macro IFMEM at, label
    ldrb w9, [x21, #\at]
    cbnz w9, \label
.endm
.macro NOMEM at, label
    ldrb w9, [x21, #\at]
    cbz w9, \label
.endm
.macro MEM at, ticks
    mov w9, #\ticks + 1
    strb w9, [x21, #\at]
.endm
.macro FORGET at
    strb wzr, [x21, #\at]
.endm
; Behavior.tryStart: behaviour \bit runs for \least + nextInt(\n) ticks of the level's random
.macro BEGIN bit, i, least, n
    RINT x23, \n
    add w0, w0, w22
    add w0, w0, #\least
    str w0, [x21, #BZ_ENDS + 4 * \i]
    SETF \bit
.endm
; branches when the time of behaviour \i is over
.macro LATE i, label
    ldr w9, [x21, #BZ_ENDS + 4 * \i]
    sub w9, w22, w9
    cmp w9, #0
    b.gt \label
.endm
.macro BZSOUND i, volume
    mov x0, x19
    mov w1, #\i
    fmov s3, #\volume
    fmov s4, #1.0
    bl Lsound
.endm

; Lbz_custom(EN*, AI*): Brain.tick, then updateActivity. Its parts share x19 EN*, x20 AI*, x21 its state,
; w22 the low half of the game time, x23 the level's random.
Lbz_custom:
    ENTER 32
    mov x19, x0
    mov x20, x1
    add x21, x20, #AI_USER
    ldr x9, [x19, #EN_LEVEL]
    ldr w22, [x9, #LVL_TIME]
    add x23, x9, #LVL_RNG
    IFSET BN_INIT, 1f
    mov w24, #0                     ; the brain is made: each sensor waits a little before its first look
0:  RINT_OWN 20
    add x9, x21, #BZ_SENS
    strb w0, [x9, w24, uxtw]
    add w24, w24, #1
    cmp w24, #4
    b.ne 0b
    mov x0, sp
    ldrsw x1, [x19, #EN_ID]
    bl _lr_seed
    ldr x9, [sp]
    str x9, [x21, #BZ_ORDER]
    SETF BN_INIT
    SETF BN_FIGHT
1:  add x9, x21, #BZ_SHOOT          ; forgetOutdatedMemories
    mov w10, #6
11: ldrb w11, [x9]
    cmp w11, #0
    cset w12, ne
    sub w11, w11, w12
    strb w11, [x9], #1
    subs w10, w10, #1
    b.ne 11b
    mov w24, #0                     ; the sensors: living things, damage, players, prey; two of them count here
12: add x9, x21, #BZ_SENS
    ldrsb w10, [x9, w24, uxtw]
    sub w10, w10, #1
    mov w11, #20
    cmp w10, #0
    csel w11, w10, w11, gt
    strb w11, [x9, w24, uxtw]
    b.gt 14f
    cmp w24, #1
    b.ne 13f
    ldr w9, [x21, #BZ_LASTHIT]      ; HurtBySensor: the last damage, for 40 ticks
    ldr w10, [x19, #EN_AGE]
    add w10, w10, #1
    sub w10, w10, w9
    cmp w10, #40
    csel w9, wzr, w9, gt
    str w9, [x21, #BZ_HURTAT]
    b 14f
13: cmp w24, #3
    b.ne 14f
    bl Lbz_look
14: add w24, w24, #1
    cmp w24, #4
    b.ne 12b
    ; behaviours start, by priority
    IFSET BN_SWIM, 2f
    bl Lbz_floats
    cbz w0, 2f
    BEGIN BN_SWIM, 0, 60, 1
2:  IFCLR BN_FIGHT, 3f
    bl Lbz_give_up
    bl Lbz_shoot_start
    bl Lbz_jump_start
    bl Lbz_stuck
    bl Lbz_slide
    b 4f
3:  add x0, x21, #BZ_NEAR
    bl _ai_who
    bl Lbz_attack
    mov x0, #0
    ldr w9, [x21, #BZ_HURTAT]
    ldr w10, [x21, #BZ_LASTHIT]
    cbz w9, 31f
    cmp w9, w10
    b.ne 31f
    add x0, x21, #BZ_HURTWHO
    bl _ai_who
31: bl Lbz_attack
    bl Lbz_sink_start
    bl Lbz_idle
4:  ; behaviours that run go on or stop, whatever the activity
    IFCLR BN_SWIM, 5f
    LATE 0, 41f
    bl Lbz_floats
    cbz w0, 41f
    add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.8
    fcmp s0, s1
    b.pl 5f
    mov x0, x19
    bl _ai_jump
    b 5f
41: CLRF BN_SWIM
5:  bl Lbz_shoot_tick
    bl Lbz_sink_tick
    bl Lbz_jump_tick
    IFCLR BN_NOTHING, 6f
    LATE 2, 51f
    b 6f
51: CLRF BN_NOTHING
6:  CLRF BN_FIGHT
    mov x0, x19
    bl _ai_target
    cbz x0, 7f
    IFSET BN_WALK, 7f
    SETF BN_FIGHT
7:  LEAVE

; Lbz_floats() -> w0 1: water above its eyes, or lava
Lbz_floats:
    ldr w9, [x19, #EN_FLAGS]
    ubfx w0, w9, #5, #1             ; EF2_INLAVA
    ldr d0, [x19, #E_WATERH]
    ldr s1, [x20, #AI_EYE]
    fcvt d1, s1
    fcmp d0, d1
    csinc w0, w0, wzr, le
    ret
; Lbz_ask(x0 who) -> w0 1 and Lbz_q
Lbz_ask:
    ADR x1, Lbz_q
    b _ai_info
; Lbz_far() -> d0 the squared distance of Lbz_q's feet, d1-d3 the way there
Lbz_far:
    ADR x9, Lbz_q
    ldp d1, d2, [x9, #TI_POS]
    ldr d3, [x9, #TI_POS + 16]
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS + 16]
    fsub d1, d1, d4
    fsub d2, d2, d5
    fsub d3, d3, d6
    fmul d0, d1, d1
    fmul d4, d2, d2
    fmul d5, d3, d3
    fadd d0, d0, d4
    fadd d0, d0, d5
    ret
; Lbz_can_attack(x0 who) -> w0 1: Breeze.canAttack: a player that can be hurt, or an iron golem
Lbz_can_attack:
    SUB
    cbz x0, 8f
    cmp x0, #1
    b.ne 1f
    bl Lbz_ask
    cbz w0, 8f
    ADR x9, Lbz_q
    ldr w9, [x9, #TI_FLAGS]
    mov w10, #TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    cset w0, eq
    b 9f
1:  ldr w9, [x0, #EN_TYPE]
    ADR x10, Ltl_golem
    ldr w10, [x10, #4]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x0, #EN_FLAGS]
    ldr w10, [x0, #E_PF]
    and w0, w9, #1
    ubfx w9, w9, #15, #1            ; EF2_REMOVED
    bic w0, w0, w9
    ubfx w10, w10, #10, #1          ; PF_INVULN
    bic w0, w0, w10
    b 9f
8:  mov w0, #0
9:  RETSUB
; Lbz_attackable(x0 who) -> w0 1: Sensor.isEntityAttackable. Being hard to see does not save its present target.
Lbz_attackable:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x24, [sp, #16]
    mov x24, x0
    bl Lbz_can_attack
    cbz w0, 9f
    mov x0, x19
    bl _ai_target
    cmp x0, x24
    b.eq 1f
    mov x0, x19
    mov x1, x24
    ldr d0, [x20, #AI_FOLLOW]
    bl _ai_can_target
    b 9f
1:  mov x0, x24
    bl Lbz_ask
    cbz w0, 9f
    bl Lbz_far
    ldr d1, [x20, #AI_FOLLOW]
    fmov d2, #2.0
    fmaxnm d1, d1, d2
    fmul d1, d1, d1
    fcmp d0, d1
    mov w0, #0
    b.hi 9f
    mov x0, x19
    mov x1, x24
    bl _ai_sees
9:  ldr x24, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lbz_look(): BreezeAttackEntitySensor: the nearest thing around that it may attack
.set BZ_AROUND, 256
Lbz_look:
    ENTER 48 + BZ_AROUND * 8
    mov x24, #0                     ; the best so far, and how far
    MOV64 x9, 0x7ff0000000000000
    fmov d8, x9
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    ldr d6, [x20, #AI_FOLLOW]       ; its box, and that far around it
    fsub d16, d0, d3
    fsub d16, d16, d6
    fsub d17, d1, d6
    fsub d18, d2, d3
    fsub d18, d18, d6
    stp d16, d17, [sp]
    str d18, [sp, #16]
    fadd d16, d0, d3
    fadd d16, d16, d6
    fadd d17, d1, d4
    fadd d17, d17, d6
    fadd d18, d2, d3
    fadd d18, d18, d6
    stp d16, d17, [sp, #24]
    str d18, [sp, #40]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #BZ_AROUND
    bl _ent_in_box
    mov w25, w0
    add x26, sp, #48
1:  cbz w25, 2f
    sub w25, w25, #1
    ldr x27, [x26], #8
    ldr w9, [x27, #EN_TYPE]
    ADR x10, Ltl_golem
    ldr w10, [x10, #4]
    cmp w9, w10
    b.ne 1b
    bl 3f
    b 1b
2:  mov x27, #1
    bl 3f
    add x0, x21, #BZ_NEAR
    mov x1, x24
    bl _ai_remember
    LEAVE
3:  SUB                             ; x27 who: is it nearer than the best, and to be attacked?
    mov x0, x27
    bl Lbz_ask
    cbz w0, 4f
    bl Lbz_far
    fcmp d0, d8
    b.pl 4f
    fmov d9, d0
    mov x0, x27
    bl Lbz_attackable
    cbz w0, 4f
    mov x24, x27
    fmov d8, d9
4:  RETSUB
; Lbz_attack(x0 who or 0): StartAttacking, while it has no target
Lbz_attack:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x24, [sp, #16]
    mov x24, x0
    mov x0, x19
    bl _ai_target
    cbnz x0, 9f
    mov x0, x24
    bl Lbz_can_attack
    cbz w0, 9f
    mov x0, x19
    mov x1, x24
    bl _ai_set_target
    CLRF BN_SINCE
9:  ldr x24, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lbz_give_up(): StopAttackingIfTargetInvalid: not attackable for 100 ticks, never at all, or out of reach for 200
Lbz_give_up:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x24, [sp, #16]
    mov x0, x19
    bl _ai_target
    cbz x0, 9f
    mov x24, x0
    bl Lbz_attackable
    cbz w0, 1f
    mov w9, #100
    str w9, [x21, #BZ_POSITIVES]
    b 2f
1:  ldr w9, [x21, #BZ_POSITIVES]
    subs w9, w9, #1
    str w9, [x21, #BZ_POSITIVES]
    b.mi 3f
    mov x0, x24
    bl Lbz_can_attack
    cbz w0, 3f
2:  IFCLR BN_SINCE, 9f
    ldr w9, [x21, #BZ_SINCE]
    sub w9, w22, w9
    cmp w9, #200
    b.le 9f
3:  mov x0, x19
    mov x1, #0
    bl _ai_set_target
9:  ldr x24, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lbz_sees(d0-d2) -> w0 1: BreezeUtil.hasLineOfSight from its feet, at most 50 blocks or its follow range
Lbz_sees:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    MOV64 x9, 0x4049000000000000    ; 50
    fmov d1, x9
    ldr d2, [x20, #AI_FOLLOW]
    fmaxnm d1, d1, d2
    fcmp d0, d1
    mov w0, #0
    b.hi 9f
    ldr x0, [x19, #EN_LEVEL]
    add x1, x19, #EN_POS
    add x2, sp, #16
    mov w3, #0
    bl _ai_clear
9:  ldp x29, x30, [sp], #48
    ret
; Lbz_behind() -> d0-d2: BreezeUtil.randomPointBehindTarget of Lbz_q: 4 to 8 blocks behind its back, give or take
Lbz_behind:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str d8, [sp, #40]
    add x0, x19, #EN_RNG
    bl _lr_gauss
    fcvt s0, d0
    MOV32 w9, 0x42b40000            ; 90
    fmov s1, w9
    fmul s0, s0, s1
    fmov s1, #0.5
    fmul s0, s0, s1
    ADR x9, Lbz_q
    ldr s2, [x9, #TI_YAW]
    MOV32 w9, 0x43340000            ; 180
    fmov s1, w9
    fadd s2, s2, s1
    fadd s8, s2, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #4.0
    fmul s0, s0, s1
    fadd s0, s0, s1
    fmov s1, s8
    fcvt d8, s0
    movi d0, #0
    add x0, sp, #16
    bl _jm_look
    ldp d0, d1, [sp, #16]
    ldr d2, [sp, #32]
    fmul d0, d0, d8
    fmul d1, d1, d8
    fmul d2, d2, d8
    ADR x9, Lbz_q
    ldp d3, d4, [x9, #TI_POS]
    ldr d5, [x9, #TI_POS + 16]
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    ldr d8, [sp, #40]
    ldp x29, x30, [sp], #48
    ret
; Lbz_eyes(d0-d2): Entity.lookAt from the eyes; head and body turn at once
Lbz_eyes:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    str d10, [sp, #32]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    ldr s6, [x20, #AI_EYE]
    fcvt d6, s6
    fadd d4, d4, d6
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    fmul d1, d8, d8
    fmul d2, d10, d10
    fadd d1, d1, d2
    fsqrt d1, d1
    fmov d0, d9
    bl _proj_atan2
    MOV64 x9, 0x404ca5dc00000000    ; RAD_TO_DEG widened
    fmov d9, x9
    fmul d0, d0, d9
    fneg d0, d0
    fcvt s0, d0
    str s0, [x19, #EN_PPITCH]       ; -90 to 90: nothing to wrap
    fmov d0, d10
    fmov d1, d8
    bl _proj_atan2
    fmul d0, d0, d9
    fcvt s0, d0
    MOV32 w9, 0x42b40000            ; 90
    fmov s1, w9
    fsub s0, s0, s1
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    MOV32 w9, 0xc3340000            ; -180
    fmov s2, w9
    fadd s1, s0, s1
    fcmp s0, s2
    fcsel s0, s1, s0, mi
    stp s0, s0, [x19, #EN_YAW]
    ldr s1, [x19, #EN_PPITCH]
    str s1, [x19, #EN_PITCH]
    stp s0, s0, [x19, #EN_HEADYAW]
    str s0, [x19, #EN_PYAW]
    stp s0, s0, [x19, #EN_PHEADYAW]
    ldr d10, [sp, #32]
    ldp d8, d9, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; ---- Shoot
; Lbz_shoot_start(): a target nearer than 16 blocks, and the memory that it may shoot
Lbz_shoot_start:
    SUB
    IFSET BN_SHOOT, 9f
    IFMEM BZ_SHOOTCD, 9f
    IFMEM BZ_CHARGE, 9f
    IFMEM BZ_RECOVER, 9f
    NOMEM BZ_SHOOT, 9f
    IFSET BN_WALK, 9f
    IFSET BN_JT, 9f
    ldr w9, [x19, #HD_A]
    cbnz w9, 9f
    mov x0, x19
    bl _ai_target
    cbz x0, 9f
    bl Lbz_ask
    cbz w0, 1f
    bl Lbz_far
    MOV64 x9, 0x4070000000000000    ; 256
    fmov d1, x9
    fcmp d0, d1
    b.mi 2f
1:  FORGET BZ_SHOOT
    b 9f
2:  BEGIN BN_SHOOT, 3, 20, 1
    mov w9, #BP_SHOOTING
    str w9, [x19, #HD_A]
    MEM BZ_CHARGE, 15
    BZSOUND S_BZINHALE, 1.0
9:  RETSUB
; Lbz_shoot_tick(): Shoot.tick: it looks at its target, and after 15 ticks a wind charge flies
Lbz_shoot_tick:
    ENTER
    IFCLR BN_SHOOT, 9f
    LATE 3, 8f
    NOMEM BZ_SHOOT, 8f
    mov x0, x19
    bl _ai_target
    cbz x0, 8f
    mov x24, x0
    bl Lbz_ask
    cbz w0, 9f
    ADR x25, Lbz_q
    ldp d0, d1, [x25, #TI_POS]
    ldr d2, [x25, #TI_POS + 16]
    bl Lbz_eyes
    IFMEM BZ_CHARGE, 9f
    IFMEM BZ_RECOVER, 9f
    MEM BZ_RECOVER, 4
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS + 16]
    ldr s0, [x19, #EN_HEIGHT]       ; getFiringYPosition
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    fadd d9, d9, d0
    FCONST s0, 0.3
    fcvt d0, s0
    fadd d9, d9, d0
    DCONST d3, 0.8
    DCONST d4, 0.3
    ldr d0, [x25, #TI_BOX + 32]
    ldr d1, [x25, #TI_BOX + 8]
    fsub d0, d0, d1                 ; its height, and does it ride?
    cmp x24, #1
    b.ne 21f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_VEHICLE]
    b 22f
21: mov w9, #0
    ldr x10, [x24, #EN_AI]
    cbz x10, 22f
    ldr w9, [x10, #AI_FLAGS]
    and w9, w9, #AIF_SEATED
22: cmp w9, #0
    fcsel d3, d3, d4, ne
    fmul d0, d0, d3
    ldp d11, d1, [x25, #TI_POS]
    ldr d13, [x25, #TI_POS + 16]
    fadd d12, d1, d0
    fsub d11, d11, d8
    fsub d12, d12, d9
    fsub d13, d13, d10
    ldr x0, [x19, #EN_LEVEL]
    ADR x9, Lent_ids
    ldr w1, [x9, #EI_BREEZECHARGE * 4]
    tbnz w1, #31, 9f
    ldr w2, [x19, #EN_ID]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _proj_new
    cbz x0, 3f
    fmov d0, d11
    fmov d1, d12
    fmov d2, d13
    FCONST s3, 0.7
    ldr x9, [x19, #EN_LEVEL]        ; 5 - 4 * difficulty: below 0 it only mirrors the spread
    ldr w9, [x9, #LVL_DIFFICULTY]
    scvtf s4, w9
    fmov s5, #4.0
    fmul s4, s4, s5
    fmov s5, #5.0
    fsub s4, s5, s4
    bl _proj_shoot
3:  BZSOUND S_BZSHOOT, 1.5
    b 9f
8:  CLRF BN_SHOOT                   ; Shoot.stop
    ldr w9, [x19, #HD_A]
    cmp w9, #BP_SHOOTING
    b.ne 81f
    str wzr, [x19, #HD_A]
81: MEM BZ_SHOOTCD, 10
    FORGET BZ_SHOOT
9:  LEAVE

; ---- LongJump
Lbz_jump_start:
    SUB
    IFSET BN_JUMP, 9f
    IFMEM BZ_JUMPCD, 9f
    IFMEM BZ_SHOOT, 9f
    IFSET BN_WALK, 9f
    mov x0, x19
    bl _ai_target
    cbz x0, 9f
    bl Lbz_can_jump
    cbz w0, 9f
    BEGIN BN_JUMP, 4, 200, 1
    IFMEM BZ_INHALE, 1f
    MEM BZ_INHALE, 10
1:  mov w9, #BP_INHALING
    str w9, [x19, #HD_A]
    BZSOUND S_BZCHARGE, 1.0
    ldp w9, w10, [x21, #BZ_JT]
    ldr w11, [x21, #BZ_JT + 8]
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    bl Lbz_eyes
9:  RETSUB
; Lbz_can_jump() -> w0 1: LongJump.canRun: finds BZ_JT unless it has one
Lbz_can_jump:
    ENTER
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #EF2_GROUND | EF2_INWATER
    tst w9, w10
    b.eq 8f
    bl Lbz_floats
    cbnz w0, 8f
    IFSET BN_JT, 7f
    mov x0, x19
    bl _ai_target
    cbz x0, 8f
    bl Lbz_ask
    cbz w0, 8f
    bl Lbz_far
    ldr d1, [x20, #AI_FOLLOW]
    fmul d1, d1, d1
    fcmp d0, d1
    b.mi 1f
    mov x0, x19                     ; too far away: it forgets its target
    mov x1, #0
    bl _ai_set_target
    b 8f
1:  fsqrt d0, d0
    fcvt s0, d0
    fmov s1, #4.0
    fcmp s0, s1
    b.le 8f
    mov x0, x19                     ; canJumpFromCurrentPosition
    bl Lfeet
    mov x24, x0
    mov w25, w1
    mov w26, w2
    mov w27, w3
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, Lblocks
    ldr w10, [x10, #B_HONEY * 4]
    cmp w9, w10
    b.eq 8f
    mov w28, #1
2:  mov x0, x24
    mov w1, w25
    add w2, w26, w28
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldrb w10, [x0, #ST_FLUID]
    cmp w10, #1
    b.eq 3f
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    b.eq 8f
3:  add w28, w28, #1
    cmp w28, #4
    b.ls 2b
    bl Lbz_behind
    bl Lbz_snap
    cbz w0, 8f
    ADR x28, Lbz_b
    ldp w1, w2, [x28]
    ldr w3, [x28, #8]
    sub w2, w2, #1
    mov x0, x24
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]        ; EntityType.isBlockDangerous
    ADR x10, Lblocks
    ldr w11, [x10, #B_POWDER * 4]
    cmp w9, w11
    b.eq 8f
    add x10, x10, #B_DANGER * 4
    mov w12, #B_DANGERS
4:  ldr w11, [x10], #4
    cmp w9, w11
    b.eq 8f
    subs w12, w12, #1
    b.ne 4b
    ldp w1, w2, [x28]
    ldr w3, [x28, #8]
    fmov d3, #0.5
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    fadd d8, d8, d3
    fadd d9, d9, d3
    fadd d10, d10, d3
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lbz_sees
    cbnz w0, 5f
    fmov d0, d8
    fmov d3, #4.0
    fadd d1, d9, d3
    fmov d2, d10
    bl Lbz_sees
    cbz w0, 8f
5:  ldp w1, w2, [x28]
    ldr w3, [x28, #8]
    stp w1, w2, [x21, #BZ_JT]
    str w3, [x21, #BZ_JT + 8]
    SETF BN_JT
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
; Lbz_snap(d0-d2) -> w0 1 and Lbz_b: LongJump.snapToSurface: above what a ray ten blocks down meets, else ten up
.set SN_LVL, 0
.set SN_FROM, 8         ; f64[3]
.set SN_TO, 32          ; f64[3]
.set SN_NUDGE, 56       ; f64 y a thousandth of the way on: is it in a shape there?
.set SN_Y, 64           ; f64 where it hit
Lbz_snap:
    ENTER 80
    ldr x9, [x19, #EN_LEVEL]
    str x9, [sp, #SN_LVL]
    stp d0, d1, [sp, #SN_FROM]
    str d2, [sp, #SN_FROM + 16]
    str d0, [sp, #SN_TO]
    str d2, [sp, #SN_TO + 16]
    fmov d8, #-10.0
1:  ldr d1, [sp, #SN_FROM + 8]
    fadd d2, d1, d8
    str d2, [sp, #SN_TO + 8]
    fsub d2, d2, d1
    DCONST d3, 0.001
    fmul d2, d2, d3
    fadd d2, d1, d2
    str d2, [sp, #SN_NUDGE]
    add x0, sp, #SN_FROM
    add x1, sp, #SN_TO
    ADR x2, Lbz_meets
    mov x3, sp
    bl _ray_traverse
    cbnz x0, 2f
    fneg d8, d8
    fcmp d8, #0.0
    b.gt 1b
    mov w0, #0
    b 9f
2:  ldr d0, [sp, #SN_FROM]
    ldr d1, [sp, #SN_Y]
    ldr d2, [sp, #SN_FROM + 16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    add w2, w2, #1
    ADR x9, Lbz_b
    stp w1, w2, [x9]
    str w3, [x9, #8]
    mov w0, #1
9:  LEAVE
; Lbz_meets(ctx, w1 x, w2 y, w3 z) -> x0 1 and SN_Y when the collision shape there stops the ray (VoxelShape.clip)
Lbz_meets:
    ENTER 80
    mov x19, x0
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    ldr x0, [x0, #SN_LVL]
    bl _lvl_get
    bl _st_rec
    ldrh w20, [x0, #ST_COLL]
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    add x9, x0, x20, lsl #3
    ldp w21, w22, [x9]
    cbz w22, 8f
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    mov w9, #48
    umaddl x21, w21, w9, x0
    ldr d0, [x19, #SN_FROM]
    ldr d1, [x19, #SN_NUDGE]
    ldr d2, [x19, #SN_FROM + 16]
    str d1, [x19, #SN_Y]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    mov x23, x21
    mov w24, w22
1:  ldp d3, d4, [x23]               ; does it begin inside?
    ldp d5, d6, [x23, #16]
    ldp d7, d16, [x23, #32]
    add x23, x23, #48
    fcmp d0, d3
    fccmp d1, d4, #8, ge
    fccmp d2, d5, #8, ge
    b.lt 2f
    fcmp d0, d6
    b.ge 2f
    fcmp d1, d7
    b.ge 2f
    fcmp d2, d16
    b.ge 2f
    mov x0, #1
    b 9f
2:  subs w24, w24, #1
    b.ne 1b
    MOV64 x9, 0x7ff0000000000000    ; else the nearest box
    fmov d11, x9
3:  ldp d3, d4, [x21]
    ldp d5, d6, [x21, #16]
    ldp d7, d16, [x21, #32]
    add x21, x21, #48
    fadd d3, d3, d8
    fadd d4, d4, d9
    fadd d5, d5, d10
    fadd d6, d6, d8
    fadd d7, d7, d9
    fadd d16, d16, d10
    stp d3, d4, [sp]
    stp d5, d6, [sp, #16]
    stp d7, d16, [sp, #32]
    mov x0, sp
    add x1, x19, #SN_FROM
    add x2, x19, #SN_TO
    add x3, sp, #48
    bl _aabb_clip
    tbnz w0, #31, 4f
    ldr d0, [sp, #56]
    ldr d1, [x19, #SN_FROM + 8]
    fabd d1, d0, d1
    fcmp d1, d11
    b.pl 4f
    fmov d11, d1
    str d0, [x19, #SN_Y]
4:  subs w22, w22, #1
    b.ne 3b
    MOV64 x9, 0x7ff0000000000000
    fmov d0, x9
    fcmp d11, d0
    cset x0, ne
    b 9f
8:  mov x0, #0
9:  LEAVE
; Lbz_jump_tick(): LongJump.tick, or its stop
Lbz_jump_tick:
    SUB
    IFCLR BN_JUMP, 9f
    LATE 4, 8f
    ldr w9, [x19, #HD_A]
    cbz w9, 8f
    IFMEM BZ_JUMPCD, 8f
    ldr w10, [x19, #EN_FLAGS]
    tbnz w10, #4, 1f
    CLRF BN_LEAVING
1:  IFMEM BZ_INHALE, 3f
    ldr w9, [x19, #HD_A]
    cmp w9, #BP_INHALING
    b.ne 3f
    IFCLR BN_JT, 11f                ; the breath is over: off it goes
    ldp w9, w10, [x21, #BZ_JT]
    ldr w11, [x21, #BZ_JT + 8]
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d2, d2, d3
    bl Lbz_leap
    cbnz w0, 2f
11: str wzr, [x19, #HD_A]
    b 9f
2:  ldr w10, [x19, #EN_FLAGS]
    tbz w10, #4, 21f
    SETF BN_LEAVING
21: BZSOUND S_BZJUMP, 1.0
    mov w9, #BP_JUMPING
    str w9, [x19, #HD_A]
    ldr w9, [x19, #EN_BODYYAW]
    str w9, [x19, #EN_YAW]
    ADR x9, Lbz_v
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL + 16]
    b 9f
3:  ldr w9, [x19, #HD_A]
    cmp w9, #BP_JUMPING
    b.ne 9f
    ldr w10, [x19, #EN_FLAGS]
    tbnz w10, #1, 4f                ; EF2_GROUND
    tbz w10, #4, 9f                 ; EF2_INWATER
    IFSET BN_LEAVING, 9f
4:  BZSOUND S_BZLAND, 1.0
    str wzr, [x19, #HD_A]
    ldr w10, [x21, #BZ_HURTAT]
    mov w9, #10 + 1
    mov w11, #2 + 1
    cmp w10, #0
    csel w9, w11, w9, ne
    strb w9, [x21, #BZ_JUMPCD]
    MEM BZ_SHOOT, 100
    b 9f
8:  CLRF BN_JUMP                    ; LongJump.stop
    ldr w9, [x19, #HD_A]
    sub w9, w9, #BP_INHALING
    cmp w9, #BP_JUMPING - BP_INHALING
    b.hi 81f
    str wzr, [x19, #HD_A]
81: CLRF BN_JT
    CLRF BN_LEAVING
    FORGET BZ_INHALE
9:  RETSUB
; Lbz_leap(d0-d2 target) -> w0 1 and Lbz_v: LongJump.calculateOptimalJumpVector: five angles in a random order,
; the first whose arc needs no more than its strength (LongJumpUtil.calculateJumpVectorForAngle, unchecked)
Lbz_leap:
    ENTER 32
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    MOV32 w9, 0x4b3c3728            ; 40, 55, 60, 75
    str w9, [sp]
    mov w9, #80
    strb w9, [sp, #4]
    mov w24, #5
1:  add x0, x19, #EN_RNG
    mov w1, w24
    bl _lr_bound
    mov x9, sp
    sub w10, w24, #1
    ldrb w11, [x9, w10, uxtw]
    ldrb w12, [x9, w0, uxtw]
    strb w12, [x9, w10, uxtw]
    strb w11, [x9, w0, uxtw]
    sub w24, w24, #1
    cmp w24, #2
    b.hs 1b
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    fsub d3, d8, d0                 ; it aims half a block short
    fsub d5, d10, d2
    fmul d6, d3, d3
    fmul d7, d5, d5
    fadd d6, d6, d7
    fsqrt d6, d6
    DCONST d7, 9.999999747378752e-6
    fcmp d6, d7
    fdiv d3, d3, d6
    fdiv d5, d5, d6
    movi d7, #0
    fcsel d3, d7, d3, mi
    fcsel d5, d7, d5, mi
    fmov d7, #0.5
    fmul d3, d3, d7
    fmul d5, d5, d7
    fsub d3, d8, d3
    fsub d5, d10, d5
    fsub d8, d3, d0                 ; the way
    fsub d9, d9, d1
    fsub d10, d5, d2
    fmov d0, d10
    fmov d1, d8
    bl _hostile_atan2
    fmov d11, d0
    bl _fj_cos
    fmov d12, d0
    fmov d0, d11
    bl _fj_sin
    fmov d13, d0
    fmul d0, d8, d8                 ; the way squared times gravity, and its length
    fmul d1, d10, d10
    fadd d0, d0, d1
    fsqrt d8, d0
    ldr d1, [x19, #E_GRAV]
    ldr w9, [x19, #EN_FLAGS]
    movi d2, #0
    tst w9, #EF2_NOGRAV
    fcsel d1, d2, d1, ne
    fmul d10, d0, d1
    ldr d0, [x20, #AI_FOLLOW]
    fcvt s0, d0
    FCONST s1, 0.058333334
    fmul s0, s1, s0
    fcvt d11, s0                    ; its strength
    mov w24, #0
2:  mov x9, sp
    ldrb w9, [x9, w24, uxtw]
    scvtf s0, w9
    MOV32 w9, 0x40490fdb            ; PI
    fmov s1, w9
    fmul s0, s0, s1
    MOV32 w9, 0x43340000            ; 180
    fmov s1, w9
    fdiv s0, s0, s1
    fadd s1, s0, s0
    fcvt d14, s0
    fcvt d0, s1
    bl _fj_sin
    str d0, [sp, #8]
    fmov d0, d14
    bl _fj_cos
    str d0, [sp, #16]
    fmov d0, d14
    bl _fj_sin
    ldp d1, d2, [sp, #8]            ; sin 2a, cos a
    fmul d3, d2, d2
    fmul d1, d8, d1
    fadd d4, d9, d9
    fmul d3, d4, d3
    fsub d1, d1, d3
    fdiv d1, d10, d1
    fcmp d1, #0.0
    b.mi 3f
    fsqrt d1, d1
    fcmp d1, d11
    b.gt 3f
    fmul d2, d1, d2                 ; along the ground, and up
    fmul d1, d1, d0
    fmul d0, d2, d12
    fmul d2, d2, d13
    FCONST s3, 0.95
    fcvt d3, s3
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    ADR x9, Lbz_v
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ADR x9, Leffects
    ldr w1, [x9, #X_JUMPBOOST * 4]
    tbnz w1, #31, 7f
    mov x0, x19
    bl _ent_effect
    tbnz w0, #31, 7f
    add w0, w0, #1
    scvtf s0, w0
    FCONST s1, 0.1
    fmul s0, s1, s0
    fcvt d3, s0
    ADR x9, Lbz_v
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmul d0, d0, d0
    fmul d4, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d4
    fadd d0, d0, d2
    fsqrt d0, d0
    DCONST d2, 9.999999747378752e-6
    fcmp d0, d2
    fdiv d0, d1, d0
    movi d2, #0
    fcsel d0, d2, d0, mi
    fmul d0, d0, d3
    fadd d1, d1, d0
    ADR x9, Lbz_v
    str d1, [x9, #8]
7:  mov w0, #1
    b 9f
3:  add w24, w24, #1
    cmp w24, #5
    b.ne 2b
    mov w0, #0
9:  LEAVE

; ---- ShootWhenStuck and Slide: both begin and end in one tick
; Lbz_stuck(): riding, in water or lifted it may shoot again for 60 ticks
Lbz_stuck:
    SUB
    IFMEM BZ_INHALE, 9f
    IFMEM BZ_SHOOT, 9f
    IFSET BN_JT, 9f
    IFSET BN_WALK, 9f
    mov x0, x19
    bl _ai_target
    cbz x0, 9f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_SEATED
    b.ne 1f
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #4, 1f                 ; EF2_INWATER
    mov x0, x19
    mov w1, #X_LEVITATION
    bl Lhas_effect
    cbz w0, 9f
1:  RINT x23, 1
    MEM BZ_SHOOT, 60
9:  RETSUB
; Lbz_slide(): Slide.start: away from a target closer than four blocks, else behind it or into the middle ring
Lbz_slide:
    ENTER 32
    IFSET BN_WALK, 9f
    IFMEM BZ_JUMPCD, 9f
    IFMEM BZ_SHOOT, 9f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #1, 9f                  ; EF2_GROUND
    tbnz w9, #4, 9f                 ; EF2_INWATER
    ldr w9, [x19, #HD_A]
    cbnz w9, 9f
    mov x0, x19
    bl _ai_target
    cbz x0, 9f
    mov x24, x0
    RINT x23, 1
    mov x0, x24
    bl Lbz_ask
    cbz w0, 9f
    ADR x25, Lbz_q
    ldp d0, d1, [x19, #EN_POS]      ; withinInnerCircleRange, from the middle of its block
    ldr d2, [x19, #EN_POS + 16]
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    ldp d4, d5, [x25, #TI_POS]
    ldr d6, [x25, #TI_POS + 16]
    fsub d0, d4, d0
    fsub d1, d5, d1
    fsub d2, d6, d2
    fmul d0, d0, d0
    fmul d2, d2, d2
    fadd d0, d0, d2
    fmov d3, #16.0
    fcmp d0, d3
    b.pl 2f
    fabs d1, d1
    fmov d3, #10.0
    fcmp d1, d3
    b.pl 2f
    mov x0, x19
    mov w1, #5
    mov w2, #5
    add x3, x25, #TI_POS
    mov x4, sp
    bl _ai_rand_away
    cbz w0, 2f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl Lbz_sees
    cbz w0, 2f
    bl Lbz_far
    ldp d1, d2, [sp]
    ldr d3, [sp, #16]
    ldp d4, d5, [x25, #TI_POS]
    ldr d6, [x25, #TI_POS + 16]
    fsub d4, d4, d1
    fsub d5, d5, d2
    fsub d6, d6, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fmul d6, d6, d6
    fadd d4, d4, d5
    fadd d4, d4, d6
    fcmp d4, d0
    b.le 2f
    fmov d0, d1
    fmov d1, d2
    fmov d2, d3
    b 5f
2:  add x0, x19, #EN_RNG
    bl _lr_bool
    cbz w0, 3f
    bl Lbz_behind
    b 5f
3:  add x0, x19, #EN_RNG            ; randomPointInMiddleCircle: 4 to 8 blocks before the target
    bl _lr_double
    fmov d8, d0
    bl Lbz_far
    fsqrt d0, d0
    fmov d4, #-4.0
    fmul d4, d8, d4
    fmov d5, #8.0
    fadd d4, d5, d4
    fsub d4, d0, d4
    DCONST d5, 9.999999747378752e-6
    fcmp d0, d5
    fdiv d1, d1, d0
    fdiv d2, d2, d0
    fdiv d3, d3, d0
    movi d5, #0
    fcsel d1, d5, d1, mi
    fcsel d2, d5, d2, mi
    fcsel d3, d5, d3, mi
    fmul d1, d1, d4
    fmul d2, d2, d4
    fmul d3, d3, d4
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS + 16]
    fadd d0, d4, d1
    fadd d1, d5, d2
    fadd d2, d6, d3
5:  mov w0, #1
    bl Lbz_walk_to
9:  LEAVE
; Lbz_walk_to(d0-d2, w0 how close is there): the walk target is that block
Lbz_walk_to:
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x21, #BZ_WALK]
    stp w11, w0, [x21, #BZ_WALK + 8]
    SETF BN_WALK
    ret

; ---- SlideToTargetSink
; Lbz_there() -> w0 1: reachedTarget: as few blocks away as the walk target allows, along the axes
Lbz_there:
    SUB
    mov x0, x19
    bl Lfeet
    ldp w9, w10, [x21, #BZ_WALK]
    ldp w11, w12, [x21, #BZ_WALK + 8]
    subs w9, w9, w1
    cneg w9, w9, mi
    subs w10, w10, w2
    cneg w10, w10, mi
    subs w11, w11, w3
    cneg w11, w11, mi
    add w9, w9, w10
    add w9, w9, w11
    cmp w9, w12
    cset w0, le
    RETSUB
Lbz_sink_start:
    ENTER 32
    IFSET BN_SLIDE, 9f
    IFCLR BN_WALK, 9f
    ldr w9, [x21, #BZ_COOL]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x21, #BZ_COOL]
    b 9f
1:  bl Lbz_there
    cbz w0, 2f
    CLRF BN_SINCE
    b 8f
2:  mov x0, x19                     ; tryComputePath
    ldp w1, w2, [x21, #BZ_WALK]
    ldr w3, [x21, #BZ_WALK + 8]
    mov w4, #0
    bl _nav_create
    mov x24, x0
    cbz x24, 3f
    ldr w9, [x24, #PH_REACHED]
    cbz w9, 3f
    CLRF BN_SINCE
    b 4f
3:  IFSET BN_SINCE, 31f
    str w22, [x21, #BZ_SINCE]
    SETF BN_SINCE
31: cbnz x24, 4f
    ldp w1, w2, [x21, #BZ_WALK]     ; no way at all: a step towards it
    ldr w3, [x21, #BZ_WALK + 8]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, sp
    mov x4, sp
    MOV32 w9, 0x3fc90fdb            ; PI / 2
    fmov s0, w9
    fcvt d0, s0
    bl _ai_rand_towards
    cbz w0, 8f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x19
    mov w4, #0
    bl _nav_create
    mov x24, x0
    cbz x24, 8f
4:  BEGIN BN_SLIDE, 1, 20, 21
    mov x0, x19
    mov x1, x24
    FCONST s0, 0.6
    fcvt d0, s0
    bl _nav_start
    mov x0, x19
    mov w1, #S_BZSLIDE
    fmov s3, #1.0
    fmov s4, #1.0
    bl Lsound_mid
    mov w9, #BP_SLIDING
    str w9, [x19, #HD_A]
    b 9f
8:  CLRF BN_WALK
9:  LEAVE
Lbz_sink_tick:
    SUB
    IFCLR BN_SLIDE, 9f
    LATE 1, 1f
    IFCLR BN_WALK, 1f
    mov x0, x19
    bl _nav_done
    cbnz w0, 1f
    bl Lbz_there
    cbz w0, 9f
1:  CLRF BN_SLIDE                   ; stop: stuck on the way, it waits a while
    IFCLR BN_WALK, 2f
    bl Lbz_there
    cbnz w0, 2f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_STUCK
    b.eq 2f
    RINT x23, 40
    str w0, [x21, #BZ_COOL]
2:  mov x0, x19
    bl _nav_stop
    CLRF BN_WALK
    str wzr, [x19, #HD_A]
    mov x0, x19
    bl _ai_target
    cbz x0, 9f
    MEM BZ_SHOOT, 60
9:  RETSUB
; Lbz_idle(): RunOne: does nothing for a while (weight 1) or picks a place to go to (weight 2), whichever the
; shuffled list puts first; the draws are taken in the list's present order
Lbz_idle:
    ENTER 32
    IFSET BN_NOTHING, 9f
    add x0, x21, #BZ_ORDER
    bl _lr_float
    fcvt d8, s0
    add x0, x21, #BZ_ORDER
    bl _lr_float
    fcvt d9, s0
    ldr w24, [x21, #BZ_FLAGS]
    ubfx w24, w24, #BN_ORDER, #1
    cbnz w24, 1f
    fsqrt d9, d9                    ; nothing, stroll: r ^ (1 / weight), the larger first
    fcmp d9, d8
    cset w24, gt
    b 2f
1:  fsqrt d8, d8                    ; stroll, nothing
    fcmp d9, d8
    cset w24, le
2:  ldr w9, [x21, #BZ_FLAGS]
    bfi w9, w24, #BN_ORDER, #1
    str w9, [x21, #BZ_FLAGS]
    cbz w24, 3f
    tbnz w9, #BN_WALK, 3f           ; it has somewhere to go already
    mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, sp
    bl _ai_rand_land
    cbz w0, 9f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    mov w0, #0
    bl Lbz_walk_to
    b 9f
3:  BEGIN BN_NOTHING, 2, 20, 81
9:  LEAVE

; ---- the rest of its tick
; Lbz_init(EN*, AI*)
Lbz_init:
    ADR x9, Lbz_travel
    str x9, [x0, #E_TRAVEL]
    ret
; Lbz_travel(EN*): LivingEntity.travel; the air does not slow a long jump down (shouldDiscardFriction)
Lbz_travel:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER | EF2_INLAVA
    b.eq 0f
    b _ent_travel_fluid
0:  ldr w10, [x0, #HD_A]
    cmp w10, #BP_JUMPING
    b.eq 0f
    b _ent_travel_air
0:  ENTER                           ; from here on as entity.s's _ent_travel_air, but for its end
    mov x19, x0
    FCONST s9, 0.02
    tbz w9, #1, 1f
    MOV32 w9, 0x3f000011            ; 0.500001
    fmov s0, w9
    bl _ent_friction
    fmov s1, #1.0
    fsub s0, s1, s0
    fsub s0, s1, s0
    movi d2, #0
    fmaxnm s0, s0, s2
    fminnm s8, s0, s1
    ldr s9, [x19, #EN_SPEED]
    FCONST s1, 0.6
    fcmp s8, s1
    b.le 1f
    fmul s1, s8, s8
    fmul s1, s1, s8
    MOV32 w9, 0x3e5d2f1c            ; 0.21600002
    fmov s2, w9
    fdiv s1, s2, s1
    fmul s9, s9, s1
1:  mov x0, x19
    fmov s0, s9
    bl _ent_move_relative
    mov x0, x19
    bl _ent_climbable
    cbz w0, 2f
    str xzr, [x19, #EN_FALL]
    FCONST s3, 0.15
    fcvt d3, s3
    fneg d4, d3
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL + 16]
    fmaxnm d0, d0, d4
    fminnm d0, d0, d3
    fmaxnm d1, d1, d4
    fmaxnm d2, d2, d4
    fminnm d2, d2, d3
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL + 16]
2:  mov x0, x19
    bl _ent_move
    ldr d9, [x19, #EN_VEL + 8]
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #E_PF]
    ubfx w9, w9, #2, #1             ; EF2_HCOLLIDE
    ubfx w10, w10, #8, #1           ; PF_JUMP
    orr w9, w9, w10
    cbz w9, 3f
    mov x0, x19
    bl _ent_climbable
    cbz w0, 3f
    DCONST d9, 0.2
3:  ADR x9, Leffects
    ldr w1, [x9, #X_LEVITATION * 4]
    mov x0, x19
    bl _ent_effect
    tbnz w0, #31, 4f
    add w0, w0, #1
    scvtf d0, w0
    DCONST d1, 0.05
    fmul d0, d1, d0
    fsub d0, d0, d9
    DCONST d1, 0.2
    fmul d0, d0, d1
    fadd d9, d9, d0
    b 5f
4:  mov x0, x19
    bl _ent_gravity
    fsub d9, d9, d0
5:  str d9, [x19, #EN_VEL + 8]
    LEAVE
; Lbz_pre(EN*) -> w0 0: Breeze.tick: a draw for its crumbs, and the whirl every 1 to 80 ticks
Lbz_pre:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d8, [sp, #32]
    mov x19, x0
    ldr w9, [x19, #HD_A]
    cmp w9, #BP_JUMPING
    b.hs 1f
    RINT_OWN 1
1:  ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    ldr w9, [x20, #AI_USER + BZ_WHIRL]
    cbnz w9, 2f
    RINT_OWN 80
    add w9, w0, #1
    str w9, [x20, #AI_USER + BZ_WHIRL]
    b 9f
2:  subs w9, w9, #1
    str w9, [x20, #AI_USER + BZ_WHIRL]
    b.ne 9f
    add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.4
    fmul s0, s1, s0
    FCONST s1, 0.7
    fadd s8, s1, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    FCONST s1, 0.2
    fmul s0, s1, s0
    FCONST s1, 0.8
    fadd s3, s1, s0
    fmov s4, s8
    mov x0, x19
    mov w1, #S_BZWHIRL
    bl Lsound
9:  mov w0, #0
    ldr d8, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; Lbz_post(EN*): the thud of a fall from more than three blocks, then when its animations begin and end
Lbz_post:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #1, 1f
    ldr d0, [x19, #HX_FALL]
    ldr d1, [x19, #EN_PREV + 8]
    ldr d2, [x19, #EN_POS + 8]
    fsub d1, d1, d2                 ; fell this tick
    fcmp d0, #0.0
    b.le 1f
    fadd d0, d0, d1
    fmov d1, #3.0
    fcmp d0, d1
    b.le 1f
    BZSOUND S_BZLAND, 1.0
1:  ldr x10, [x19, #EN_AI]
    cbz x10, 9f
    ldr w11, [x19, #EN_AGE]
    add w11, w11, #1
    ldr w12, [x19, #HD_A]
    ldr w9, [x10, #AI_USER + BZ_FLAGS]
    ubfx w13, w9, #BN_SEEN, #3
    cmp w12, w13
    b.eq 2f
    bfi w9, w12, #BN_SEEN, #3
    str w9, [x10, #AI_USER + BZ_FLAGS]
    str wzr, [x19, #HD_B]           ; resetAnimations; the slide ends below
    str wzr, [x19, #HD_E]
    str wzr, [x19, #HD_FUSE]
    str wzr, [x19, #HD_RADIUS]
    cmp w12, #BP_SHOOTING
    b.ne 11f
    str w11, [x19, #HD_RADIUS]
11: cmp w12, #BP_INHALING
    b.ne 12f
    str w11, [x19, #HD_E]
12: cmp w12, #BP_SLIDING
    b.ne 2f
    ldr w9, [x19, #HD_C]
    cmp w9, #0
    csel w9, w11, w9, eq
    str w9, [x19, #HD_C]
2:  cmp w12, #BP_JUMPING
    b.ne 3f
    ldr w9, [x19, #HD_FUSE]
    cmp w9, #0
    csel w9, w11, w9, eq
    str w9, [x19, #HD_FUSE]
3:  ldr w9, [x19, #HD_B]
    cmp w9, #0
    csel w9, w11, w9, eq
    str w9, [x19, #HD_B]
    cmp w12, #BP_SLIDING
    b.eq 9f
    ldr w9, [x19, #HD_C]
    cbz w9, 9f
    str w11, [x19, #HD_D]
    str wzr, [x19, #HD_C]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lbz_hurt(EN*, w1 damage type, x2 attacker): what its HURT_BY sensor finds
Lbz_hurt:
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    ldr w10, [x0, #EN_AGE]
    add w10, w10, #1
    add x0, x9, #AI_USER
    str w10, [x0, #BZ_LASTHIT]
    add x0, x0, #BZ_HURTWHO
    mov x1, x2
    b _ai_remember
1:  ret
; _hostile_deflect(ctx, target who, EN* projectile) -> w0 1 when the target turns it back: a breeze does, all but
; wind charges (Breeze.deflection). projectile.s asks through PH_DEFLECT.
.set PJ_DEFL, EN_EXTRA + 72      ; projectile.s: i32 id of what turned it back last
FN _hostile_deflect
    mov w0, #0
    cmp x1, #1
    b.ls 1f
    ldr w9, [x1, #EN_TYPE]
    ADR x10, Lrt
    ldr w10, [x10, #SI_BREEZE * RT_SIZE + RT_TYPE]
    cmp w9, w10
    b.ne 1f
    ldr w9, [x2, #EN_TYPE]
    ADR x10, Lent_ids
    ldp w10, w11, [x10, #EI_WINDCHARGE * 4]
    cmp w9, w10
    ccmp w9, w11, #4, ne
    cset w0, ne
    b.eq 1f
    ldr w9, [x2, #PJ_DEFL]          ; heard once: the same breeze turns it only once
    ldr w10, [x1, #EN_ID]
    cmp w9, w10
    b.eq 1f
    SUB
    mov x0, x2
    mov w1, #S_BZDEFLECT
    fmov s3, #1.0
    fmov s4, #1.0
    bl Lsound
    mov w0, #1
    RETSUB
1:  ret

; _hostile_atan2(d0 y, d1 x) -> d0: fdlibm's __ieee754_atan2, which Java's Math.atan2 is (trig.rs), for finite
; numbers. Uses x9-x14, d0-d7, d16.
FN _hostile_atan2
    fmov x9, d0
    fmov x10, d1
    fmov d2, #1.0
    fcmp d1, d2
    b.eq Lfd_atan
    ADR x12, Lfd_pi
    ldr d6, [x12]                   ; pi, its half
    ldr d7, [x12, #8]
    fcmp d0, #0.0
    b.ne 1f
    tbz x10, #63, 9f                ; y is 0: y itself, or pi with its sign
    fneg d5, d6
    cmp x9, #0
    fcsel d0, d5, d6, lt
    ret
1:  fcmp d1, #0.0
    b.ne 2f
    fneg d5, d7
    cmp x9, #0
    fcsel d0, d5, d7, lt
    ret
2:  ubfx x13, x9, #32, #31
    ubfx x14, x10, #32, #31
    sub w13, w13, w14
    asr w13, w13, #20
    cmp w13, #60
    b.gt 3f
    cmn w13, #60
    b.ge 4f
    tbz x10, #63, 4f
    movi d0, #0
    b 5f
3:  fmov d0, d7                     ; pi / 2 + half its low part is pi / 2
    b 5f
4:  stp x29, x30, [sp, #-32]!
    stp x9, x10, [sp, #16]
    fdiv d0, d0, d1
    fabs d0, d0
    bl Lfd_atan
    ldp x9, x10, [sp, #16]
    ldp x29, x30, [sp], #32
    ADR x12, Lfd_pi
    ldr d6, [x12]
5:  ldr d5, [x12, #16]              ; pi's low part
    tbnz x10, #63, 6f
    fneg d1, d0
    cmp x9, #0
    fcsel d0, d1, d0, lt
    ret
6:  fsub d0, d0, d5
    fsub d1, d0, d6
    fsub d2, d6, d0
    cmp x9, #0
    fcsel d0, d1, d2, lt
9:  ret
; Lfd_atan(d0) -> d0: fdlibm's atan, without fused steps. Uses x9-x13, d0-d7, d16.
Lfd_atan:
    fmov x9, d0
    ubfx x10, x9, #32, #31
    ADR x12, Lfd_at
    mov w13, #-1
    MOV32 w11, 0x44100000
    cmp w10, w11
    b.lt 1f
    ldr d0, [x12, #88 + 48]         ; 2 ^ 66 and more: pi / 2
    b 8f
1:  MOV32 w11, 0x3fdc0000
    cmp w10, w11
    b.ge 2f
    MOV32 w11, 0x3e200000
    cmp w10, w11
    b.ge 6f
    ret                             ; tiny: itself
2:  fabs d0, d0
    fmov d1, #1.0
    fmov d2, #1.5
    MOV32 w11, 0x3ff30000
    cmp w10, w11
    b.ge 4f
    MOV32 w11, 0x3fe60000
    cmp w10, w11
    b.ge 3f
    mov w13, #0
    fmov d3, #2.0
    fmul d4, d3, d0
    fsub d4, d4, d1
    fadd d5, d3, d0
    fdiv d0, d4, d5
    b 6f
3:  mov w13, #1
    fsub d4, d0, d1
    fadd d5, d0, d1
    fdiv d0, d4, d5
    b 6f
4:  MOV32 w11, 0x40038000
    cmp w10, w11
    b.ge 5f
    mov w13, #2
    fsub d4, d0, d2
    fmul d5, d2, d0
    fadd d5, d1, d5
    fdiv d0, d4, d5
    b 6f
5:  mov w13, #3
    fmov d4, #-1.0
    fdiv d0, d4, d0
6:  fmul d1, d0, d0                 ; z, w
    fmul d2, d1, d1
    ldr d3, [x12, #80]              ; the even coefficients
    .irp i, 8, 6, 4, 2, 0
    ldr d4, [x12, #\i * 8]
    fmul d3, d2, d3
    fadd d3, d4, d3
    .endr
    fmul d3, d1, d3
    ldr d5, [x12, #72]              ; the odd ones
    .irp i, 7, 5, 3, 1
    ldr d4, [x12, #\i * 8]
    fmul d5, d2, d5
    fadd d5, d4, d5
    .endr
    fmul d5, d2, d5
    fadd d3, d3, d5
    fmul d3, d0, d3
    tbz w13, #31, 7f
    fsub d0, d0, d3
    ret
7:  add x12, x12, #88
    add x12, x12, w13, uxtw #4
    ldp d4, d5, [x12]               ; the angle taken off, high and low
    fsub d3, d3, d5
    fsub d3, d3, d0
    fsub d0, d4, d3
8:  fneg d1, d0
    cmp x9, #0
    fcsel d0, d1, d0, lt
    ret
.section __TEXT,__const
.p2align 3
Lfd_at: .double 3.33333333333329318027e-01, -1.99999999998764832476e-01, 1.42857142725034663711e-01
    .double -1.11111104054623557880e-01, 9.09088713343650656196e-02, -7.69187620504482999495e-02
    .double 6.66107313738753120669e-02, -5.83357013379057348645e-02, 4.97687799461593236017e-02
    .double -3.65315727442169155270e-02, 1.62858201153657823623e-02
    .double 4.63647609000806093515e-01, 2.26987774529616870924e-17  ; atan of 0.5, 1, 1.5 and infinity
    .double 7.85398163397448278999e-01, 3.06161699786838301793e-17
    .double 9.82793723247329054077e-01, 1.39033110312309984516e-17
    .double 1.57079632679489655800e+00, 6.12323399573676603587e-17
Lfd_pi: .double 3.14159265358979311598e+00, 1.57079632679489655800e+00, 1.22464679914735320717e-16
.text

; ================================================================ saved tags of the last seven species
; Lput_more(x19 EN*, x20 NW*, w21 species index): zombie villager, zombified piglin, vindicator, piglin, hoglin
Lput_more:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x22, [sp, #16]
    cmp w21, #SI_ZOMBIEVILLAGER
    b.ne 1f
    mov x0, x20
    CSTR x1, "VillagerData"
    bl _nbtw_begin
    ldr w9, [x19, #HD_D]
    ADR x10, Lvtypes
    ldr x2, [x10, w9, uxtw #3]
    CSTR x1, "type"
    mov x0, x20
    bl _nbtw_string
    ldr w9, [x19, #HD_C]
    subs w9, w9, #1
    csel w9, w9, wzr, ge
    ADR x10, Lvjobs
    ldr x2, [x10, w9, uxtw #3]
    CSTR x1, "profession"
    mov x0, x20
    bl _nbtw_string
    ldr w9, [x19, #HD_B]
    PUT int, "level", w9
    mov x0, x20
    bl _nbtw_end
    ; Xp, Offers, Gossips and ConversionPlayer are kept beside it: vilfolk.s
    CTIME w9, HD_A
    PUT int, "ConversionTime", w9
    b 9f
1:  cmp w21, #SI_ZOMBIFIEDPIGLIN
    b.ne 2f
    bl Lput_anger
    b 9f
2:  cmp w21, #SI_VINDICATOR
    b.ne 3f
    ldr w9, [x19, #HD_FLAGS]
    tbz w9, #22, 9f
    mov w9, #1
    PUT byte, "Johnny", w9
    b 9f
3:  cmp w21, #SI_PIGLIN
    b.ne 4f
    ldr w9, [x19, #HD_FLAGS]
    ubfx w9, w9, #21, #1
    PUT byte, "CannotHunt", w9
    b 5f
4:  cmp w21, #SI_HOGLIN
    b.ne 9f
    ldr x9, [x19, #EN_AI]
    mov w22, #0
    cbz x9, 41f
    ldr w22, [x9, #AI_GROWTH]
41: PUT int, "Age", w22
    PUT int, "ForcedAge", wzr
    PUT byte, "AgeLocked", wzr
5:  ldr w9, [x19, #HD_FLAGS]
    ubfx w9, w9, #20, #1
    PUT byte, "IsImmuneToZombification", w9
    ldr w9, [x19, #HD_A]
    PUT int, "TimeInOverworld", w9
9:  ldr x22, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lname_index(x0 key, x1 NV* compound, x2 table of names ending in 0) -> w0 index of the string there, 0 when
; there is none or it is not in the table
Lname_index:
    stp x29, x30, [sp, #-160]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x2
    mov x2, x0
    add x0, sp, #32
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #32
    add x1, sp, #80
    mov w2, #80
    bl _nbtr_str
    tbnz x0, #63, 8f
    mov w20, #0
1:  ldr x1, [x19, w20, uxtw #3]
    cbz x1, 8f
    add x0, sp, #80
    bl _strcmp
    cbz w0, 7f
    add w20, w20, #1
    b 1b
7:  mov w0, w20
    b 9f
8:  mov w0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #160
    ret
; Ltake_more(x19 EN*, x20 NV*, w21 species index): the same tags back
Ltake_more:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    cmp w21, #SI_ZOMBIEVILLAGER
    b.ne 1f
    TAKE "ConversionTime", -1
    bl Lload_time
    str w0, [x19, #HD_A]
    add x0, sp, #16
    mov x1, x20
    CSTR x2, "VillagerData"
    bl _nbtr_get
    cmp w0, #10
    b.ne 9f
    CSTR x0, "type"
    add x1, sp, #16
    ADR x2, Lvtypes
    bl Lname_index
    str w0, [x19, #HD_D]
    CSTR x0, "profession"
    add x1, sp, #16
    ADR x2, Lvjobs
    bl Lname_index
    add w0, w0, #1
    str w0, [x19, #HD_C]
    str x20, [sp, #64]
    add x20, sp, #16
    TAKE "level", 1
    ldr x20, [sp, #64]
    str w0, [x19, #HD_B]
    b 9f
1:  cmp w21, #SI_ZOMBIFIEDPIGLIN
    b.ne 2f
    bl Ltake_anger
    b 9f
2:  cmp w21, #SI_VINDICATOR
    b.ne 3f
    TAKE "Johnny", 0
    mov w1, #HDF_JOHNNY
    bl Lload_flag
    b 9f
3:  cmp w21, #SI_PIGLIN
    b.ne 4f
    TAKE "CannotHunt", 0
    mov w1, #HDF_NOHUNT
    bl Lload_flag
    b 5f
4:  cmp w21, #SI_HOGLIN
    b.ne 9f
    TAKE "Age", 0
    ldr x9, [x19, #EN_AI]
    cbz x9, 41f
    str w0, [x9, #AI_GROWTH]
41: ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_BABY
    orr w10, w9, #EF2_BABY
    cmp w0, #0
    csel w9, w10, w9, lt
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    bl Lhg_attack
5:  TAKE "IsImmuneToZombification", 0
    mov w1, #HDF_IMMUNE
    bl Lload_flag
    TAKE "TimeInOverworld", 0
    str w0, [x19, #HD_A]
9:  ldp x29, x30, [sp], #80
    ret

; ================================================================ shulker (shulker.rs)
; HD_A colour 0-15, 16 none; HD_B the face it clings to, 0 down .. 5 east; HD_C how far it wants to open, in
; percent; HD_D, HD_E f32 how far it is open and was a tick ago; HDF_COVERED: E_ARMOR holds the 20 of a shut shell.
; EN_WIDTH and EN_HEIGHT give the right box for a shut shell and for one on a floor. The others open sideways or
; downwards, which the shared code cannot say yet: Lshu_bounds has the exact box of all six.
.section __TEXT,__const
.p2align 3
Lshu_steps:                             ; the way each face points
    .double 0, -1, 0
    .double 0, 1, 0
    .double 0, 0, -1
    .double 0, 0, 1
    .double -1, 0, 0
    .double 1, 0, 0
; the head's forward and right for each face: glam's f32 rotation of +Z by shulker.rs face_quat, and the open
; side's step x that
Lshu_ways:
    .long 0x00000000, 0x00000000, 0x3f800000, 0x3f800000, 0x00000000, 0x00000000 ; down: 0 0 1, right 1 0 0
    .long 0x00000000, 0x33bbbd2e, 0xbf800000, 0x3f800000, 0x00000000, 0x00000000 ; up: 0 8.74228e-08 -1, right 1 0 0
    .long 0x00000000, 0xbf7fffff, 0x00000000, 0x3f7fffff, 0x00000000, 0x80000000 ; north: 0 -1 0, right 1 0 -0
    .long 0x00000000, 0xbf7fffff, 0x00000000, 0xbf7fffff, 0x80000000, 0x80000000 ; south: 0 -1 0, right -1 -0 -0
    .long 0x00000000, 0xbf7ffffe, 0x33000000, 0x00000000, 0xb3000000, 0xbf7ffffe ; west: 0 -1 2.98023e-08, right 0 -2.98023e-08 -1
    .long 0x00000000, 0xbf7ffffe, 0x33000000, 0x00000000, 0x33000000, 0x3f7ffffe ; east: 0 -1 2.98023e-08, right 0 2.98023e-08 1
Lshu_turn: .byte 0, -1, 0, 0, 1, 0, 0, 0, -1, 0, 0, 1, -1, 0, 0, 1, 0, 0
.p2align 3
.text

; Lshu_progress(w0 side, x1 f64 out[6], d0 from, d1 to, d2-d4 foot): the unit box grown to max(from, to) towards
; the side and cut off at 1 + min(from, to) from the other end (Shulker.getProgressDeltaAabb). Leaf
Lshu_progress:
    fmaxnm d5, d0, d1
    fminnm d6, d0, d1
    fmov d7, #1.0
    fadd d6, d6, d7
    fmov d16, #0.5
    fneg d17, d16
    movi d18, #0
    ADR x9, Lshu_steps
    mov w10, #24
    umaddl x9, w0, w10, x9
    .irp k, 0, 8, 16
    ldr d19, [x9, #\k]
    fmul d20, d19, d5                   ; expandTowards
    fneg d21, d19                       ; contract
    fmul d21, d21, d6
    .if \k == 8
    fmov d22, d18
    fmov d23, d7
    .else
    fmov d22, d17
    fmov d23, d16
    .endif
    fcmp d20, #0.0
    fadd d24, d22, d20
    fcsel d22, d24, d22, mi
    fadd d24, d23, d20
    fcsel d23, d24, d23, gt
    fcmp d21, #0.0
    fsub d24, d22, d21
    fcsel d22, d24, d22, mi
    fsub d24, d23, d21
    fcsel d23, d24, d23, gt
    .if \k == 0
    fadd d22, d22, d2
    fadd d23, d23, d2
    .elseif \k == 8
    fadd d22, d22, d3
    fadd d23, d23, d3
    .else
    fadd d22, d22, d4
    fadd d23, d23, d4
    .endif
    str d22, [x1, #\k]
    str d23, [x1, #\k + 24]
    .endr
    ret
; Lshu_phys(s0 peek) -> s0 how far the lid stands off: 0.5 - sin((0.5 + peek) * PI) * 0.5
Lshu_phys:
    SUB
    fmov s1, #0.5
    fadd s0, s1, s0
    FCONST s1, 3.14159274
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    fmov s1, #0.5
    fmul s0, s0, s1
    fsub s0, s1, s0
    RETSUB
; Lshu_bounds(EN*, x1 f64 out[6]): its box as it stands, lid included (Shulker.makeBoundingBox)
Lshu_bounds:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr s0, [x0, #HD_D]
    bl Lshu_phys
    fcvt d1, s0
    fmov d0, #-1.0
    ldp x9, x1, [sp, #16]
    ldp d2, d3, [x9, #EN_POS]
    ldr d4, [x9, #EN_POS + 16]
    ldr w0, [x9, #HD_B]
    eor w0, w0, #1
    bl Lshu_progress
    ldp x29, x30, [sp], #32
    ret
; Lshu_grow(const f64 in[6], x1 f64 out[6], d0 by): grown on all sides, or shrunk by a negative number. Leaf
Lshu_grow:
    ldp d1, d2, [x0]
    ldp d3, d4, [x0, #16]
    ldp d5, d6, [x0, #32]
    fsub d1, d1, d0
    fsub d2, d2, d0
    fsub d3, d3, d0
    fadd d4, d4, d0
    fadd d5, d5, d0
    fadd d6, d6, d0
    stp d1, d2, [x1]
    stp d3, d4, [x1, #16]
    stp d5, d6, [x1, #32]
    ret
; Lshu_meets(x9 const f64 a[6], x1 const f64 b[6]) -> w0 1 when they overlap by more than nothing. Leaf
Lshu_meets:
    .irp k, 0, 8, 16
    ldr d0, [x9, #\k]
    ldr d1, [x1, #\k + 24]
    fcmp d0, d1
    b.pl 1f
    ldr d0, [x9, #\k + 24]
    ldr d1, [x1, #\k]
    fcmp d0, d1
    b.le 1f
    .endr
    mov w0, #1
    ret
1:  mov w0, #0
    ret
; Lshu_shell(EN*) -> flags eq when it is a shulker. Keeps x0-x8. Leaf
Lshu_shell:
    ldr w9, [x0, #EN_TYPE]
    ADR x10, Lrt
    ldr w10, [x10, #SI_SHULKER * RT_SIZE + RT_TYPE]
    cmp w9, w10
    ret

; Lshu_beside(w1 x, w2 y, w3 z, w4 face): steps to the block on that side. Leaf
Lshu_beside:
    ADR x9, Lshu_turn
    add w10, w4, w4, lsl #1
    add x9, x9, w10, uxtw
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    ldrsb w12, [x9, #2]
    add w1, w1, w10
    add w2, w2, w11
    add w3, w3, w12
    ret

; Lshu_full(w0 state, w1 side) -> w0 1 when the state's collision shape covers that side wholly (Block.isFaceFull of
; the shape's face, not the block's general support). A gap would have its lowest corner at 0 or at the end of a box
; on both of the side's axes, so looking there is enough.
Lshu_full:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl _st_rec
    ldrh w9, [x0, #ST_COLL]
    str w9, [sp, #20]
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #20]
    ldr x9, [x0, x9, lsl #3]
    str x9, [sp, #24]
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    ldp w10, w11, [sp, #24]             ; first box, count
    mov w12, #48
    umaddl x0, w10, w12, x0
    ldr w1, [sp, #16]
    lsr w9, w1, #1                      ; 0 y, 1 z, 2 x
    add w9, w9, #1
    cmp w9, #3
    csel w9, wzr, w9, eq
    lsl w5, w9, #3                      ; the side's axis, then the other two
    mov w6, #8
    cmp w5, #0
    csel w6, w6, wzr, eq
    mov w7, #16
    cmp w5, #16
    mov w9, #8
    csel w7, w9, w7, eq
    DCONST d1, 1.0e-7
    DCONST d0, 0.9999999
    tst w1, #1
    fcsel d0, d1, d0, eq                ; the layer that counts
    fmov d3, #1.0
    mov w3, #-1
1:  movi d2, #0
    tbnz w3, #31, 2f
    umaddl x9, w3, w12, x0
    add x9, x9, x6
    ldr d2, [x9, #24]
2:  fadd d2, d2, d1
    fcmp d2, d3
    b.ge 6f
    mov w4, #-1
3:  movi d4, #0
    tbnz w4, #31, 4f
    umaddl x9, w4, w12, x0
    add x9, x9, x7
    ldr d4, [x9, #24]
4:  fadd d4, d4, d1
    fcmp d4, d3
    b.ge 5f
    mov x9, x0
    mov w10, w11
41: cbz w10, 8f                         ; nothing there
    sub w10, w10, #1
    .irp r, 5, 6, 7
    add x13, x9, x\r
    ldr d5, [x13]
    ldr d6, [x13, #24]
    .if \r == 5
    fmov d7, d0
    .elseif \r == 6
    fmov d7, d2
    .else
    fmov d7, d4
    .endif
    fcmp d5, d7
    b.gt 42f
    fcmp d6, d7
    b.le 42f
    .endr
    b 5f
42: add x9, x9, #48
    b 41b
5:  add w4, w4, #1
    cmp w4, w11
    b.lt 3b
6:  add w3, w3, #1
    cmp w3, w11
    b.lt 1b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; Lshu_clear(EN*, const f64 box[6]) -> w0 1 when no other living shulker and no grown happy ghast stands in the box,
; which counts 1e-7 larger
.set SHU_CAP, 128
Lshu_clear:
    ENTER 144 + 8 * SHU_CAP
    mov x19, x0
    mov x20, x1
    mov x0, x20
    mov x1, sp
    DCONST d0, 1.0e-7
    bl Lshu_grow
    mov x0, sp
    add x1, sp, #48
    fmov d0, #1.0                       ; an open lid reaches one block out of the box the search knows
    bl Lshu_grow
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #48
    add x2, sp, #144
    mov w3, #SHU_CAP
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #144
1:  cbz w21, 8f
    sub w21, w21, #1
    ldr x23, [x22], #8
    cmp x23, x19
    b.eq 1b
    ldr w24, [x23, #EN_FLAGS]
    tbz w24, #0, 1b
    mov x0, x23
    bl Lshu_shell
    b.ne 2f
    add x1, sp, #96
    bl Lshu_bounds
    b 3f
2:  ADR x10, Lent_ids + EI_HAPPYGHAST * 4
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1b
    tbnz w24, #7, 1b
    ldp s0, s1, [x23, #EN_WIDTH]
    fmov s2, #0.5
    fmul s0, s0, s2
    fcvt d0, s0
    fcvt d1, s1
    ldp d2, d3, [x23, #EN_POS]
    ldr d4, [x23, #EN_POS + 16]
    fsub d5, d2, d0
    fsub d6, d4, d0
    fadd d2, d2, d0
    fadd d4, d4, d0
    fadd d1, d3, d1
    stp d5, d3, [sp, #96]
    stp d6, d2, [sp, #112]
    stp d1, d4, [sp, #128]
3:  add x9, sp, #96
    mov x1, sp
    bl Lshu_meets
    cbz w0, 1b
    mov w0, #0
    b 9f
8:  mov w0, #1
9:  LEAVE

; Lshu_stay(EN*, w1 x, w2 y, w3 z, w4 face) -> w0 1 when it can cling to that face of the block there: air (or the
; piston that pushes its own block), a wholly covered side to hold on to, and room for the open lid (canStayAt)
Lshu_stay:
    ENTER 48
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    ldr x24, [x19, #EN_LEVEL]
    mov x0, x24
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbnz w9, #11, 1f                    ; SF_AIR
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, Lblocks + B_PISTON * 4
    ldr w10, [x10]
    cmp w9, w10
    b.ne 8f
    mov x0, x19
    bl Lfeet
    cmp w1, w20
    ccmp w2, w21, #0, eq
    ccmp w3, w22, #0, eq
    b.ne 8f
1:  mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl Lshu_beside
    mov x0, x24
    bl _lvl_get
    eor w1, w23, #1
    bl Lshu_full
    cbz w0, 9f
    eor w0, w23, #1
    mov x1, sp
    fmov d0, #-1.0
    fmov d1, #1.0
    fmov d5, #0.5
    scvtf d2, w20
    scvtf d3, w21
    scvtf d4, w22
    fadd d2, d2, d5
    fadd d4, d4, d5
    bl Lshu_progress
    bl Lshu_room
    b 9f
8:  mov w0, #0
9:  LEAVE
; Lshu_room(x19 EN*, the box at the caller's sp) -> w0 1 when nothing stands in the box, shrunk by 1e-6
Lshu_room:
    SUB
    add x0, sp, #16
    add x1, sp, #16
    DCONST d0, -1.0e-6
    bl Lshu_grow
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #16
    mov x2, #0
    mov w3, #1
    mov x4, #0
    bl _ent_boxes
    mov w9, w0
    mov w0, #0
    cbnz w9, 1f
    mov x0, x19
    add x1, sp, #16
    bl Lshu_clear
1:  RETSUB
; Lshu_find(EN*, w1 x, w2 y, w3 z) -> w0 the first face it can cling to there, -1 none (findAttachableSurface)
Lshu_find:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, #0
1:  mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl Lshu_stay
    cbnz w0, 2f
    add w23, w23, #1
    cmp w23, #6
    b.ne 1b
    mov w23, #-1
2:  mov w0, w23
    LEAVE

; Lshu_size(EN*): box and eyes. On a floor it grows with the lid, its eyes by 1 + peek (getDefaultDimensions)
Lshu_size:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    stp d8, d9, [sp, #32]
    mov x19, x0
    movi d8, #0
    fmov s9, #1.0
    ldr w9, [x19, #HD_B]
    cbnz w9, 1f
    ldr s0, [x19, #HD_D]
    fcmp s0, #0.0
    b.le 1f
    fadd s9, s9, s0
    bl Lshu_phys
    fmov s8, s0
1:  mov x0, x19
    bl Let
    ldp s0, s1, [x9, #ET_WIDTH]
    ldr s2, [x9, #ET_EYE]
    fadd s1, s1, s8
    fmul s2, s2, s9
    ldr x9, [x19, #EN_AI]
    cbz x9, 2f
    str s2, [x9, #AI_EYE]
2:  bl _ent_set_size
    ldp d8, d9, [sp, #32]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; Lshu_snap(EN*): Shulker.setPos: it stands in the middle of a block, whatever it was told
Lshu_snap:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    fmov d3, #0.5
    frintm d0, d0
    fadd d1, d1, d3
    frintm d1, d1
    frintm d2, d2
    fadd d0, d0, d3
    fadd d2, d2, d3
Lshu_put:                               ; (EN*, d0-d2): there, and there a tick ago
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS + 16]
    stp d0, d1, [x0, #EN_PREV]
    str d2, [x0, #EN_PREV + 16]
    b _ent_moved

; finalizeSpawn: yaw 0 for all of it
Lfin_shulker:
    SUB
    bl Lfin_mob
    str wzr, [x19, #EN_YAW]
    str wzr, [x19, #EN_PYAW]
    str wzr, [x19, #EN_HEADYAW]
    str wzr, [x19, #EN_PHEADYAW]
    str wzr, [x19, #EN_BODYYAW]
    str wzr, [x19, #EN_PBODYYAW]
    ldr w9, [x19, #EN_PITCH]
    str w9, [x19, #EN_PPITCH]
    mov x0, x19
    bl Lshu_snap
    RETSUB
; end of _ai_new
Lshu_init:
    ADR x9, Lshu_travel
    str x9, [x0, #E_TRAVEL]
    ret
; its getDeltaMovement is always zero: no fall, no push, no ground, a dying one included
Lshu_travel:
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL + 16]
    ldr w9, [x0, #EN_FLAGS]
    and w9, w9, #~EF2_GROUND
    str w9, [x0, #EN_FLAGS]
    ret

; Lshu_tp(EN*) -> w0 1: teleportSomewhere: five tries within 8 blocks, each with all three draws. Whoever rides it
; stays aboard: nothing here can sit on a shulker but by command
Lshu_tp:
    ENTER 64
    mov x19, x0
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne 8f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 8f
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.ls 8f
    bl Lfeet
    mov x28, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w27, #5
1:  RINT_OWN 17
    sub w0, w0, #8
    add w23, w20, w0
    RINT_OWN 17
    sub w0, w0, #8
    add w24, w21, w0
    RINT_OWN 17
    sub w0, w0, #8
    add w25, w22, w0
    ldr w9, [x28, #LVL_MINY]
    cmp w24, w9
    b.le 7f
    mov x0, x28
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #11, 7f
    scvtf d0, w23
    scvtf d1, w24
    scvtf d2, w25
    ADR x9, _port_border
    ldp d3, d4, [x9]
    ldp d5, d6, [x9, #16]
    fcmp d0, d3
    b.lt 7f
    fcmp d0, d5
    b.ge 7f
    fcmp d2, d4
    b.lt 7f
    fcmp d2, d6
    b.ge 7f
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    bl Lshu_room
    cbz w0, 7f
    mov x0, x19
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl Lshu_find
    tbnz w0, #31, 7f
    mov w26, w0
    mov w1, w23
    mov w2, w24
    mov w3, w25
    mov w4, w26
    bl Lshu_beside
    mov x0, x28
    bl _lvl_get
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    TAG w0, T_NOSHULKER
    bl _tag_has
    cbnz w0, 7f
    ldr w0, [x19, #EN_ID]
    bl _veh_unlink
    str w26, [x19, #HD_B]
    mov x0, x19                         ; heard where it was
    mov w1, #S_SHTELE
    fmov s3, #1.0
    fmov s4, #1.0
    bl Lsound
    fmov d3, #0.5
    scvtf d0, w23
    scvtf d1, w24
    scvtf d2, w25
    fadd d0, d0, d3
    fadd d2, d2, d3
    mov x0, x19
    bl Lshu_put
    fmov d3, #0.5
    scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov w1, #GE_teleport
    bl Lshu_event
    sub w5, w23, w20                    ; BlockUtil.packDifferenceInPosition
    add w5, w5, #8
    and w5, w5, #255
    sub w9, w24, w21
    add w9, w9, #8
    and w9, w9, #255
    orr w5, w9, w5, lsl #8
    sub w9, w25, w22
    add w9, w9, #8
    and w9, w9, #255
    orr w5, w9, w5, lsl #8
    mov x0, x28
    mov w1, #2016
    mov w2, w20
    mov w3, w21
    mov w4, w22
    bl _lvl_event
    str wzr, [x19, #HD_C]               ; the raw peek alone: the armour stays as it is
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    mov x0, x19
    bl Lshu_size
    mov w0, #1
    b 9f
7:  subs w27, w27, #1
    b.ne 1b
8:  mov w0, #0
9:  LEAVE
; Lshu_event(x19 EN*, w1 GE_, d0-d2 where): a game event it causes
Lshu_event:
    ldr x0, [x19, #EN_LEVEL]
    mov x2, x19
    mov x3, #0
    mov w4, #-1
    b _ge_post

; Lshu_peek(EN*, w1 percent): setRawPeekAmount: the armour of a shut shell, the sound, the event
Lshu_peek:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, w1
    ldr w9, [x19, #HD_FLAGS]
    ldr s0, [x19, #E_ARMOR]
    fmov s1, #20.0
    tbz w9, #15, 1f
    fsub s0, s0, s1
    and w9, w9, #~HDF_COVERED
1:  cbnz w20, 2f
    fadd s0, s0, s1
    orr w9, w9, #HDF_COVERED
2:  str w9, [x19, #HD_FLAGS]
    str s0, [x19, #E_ARMOR]
    mov w1, #S_SHOPEN
    cmp w20, #0
    cinc w1, w1, eq                     ; S_SHCLOSE
    fmov s3, #1.0
    fmov s4, #1.0
    bl Lsound
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    mov w1, #GE_container_open
    mov w9, #GE_container_close
    cmp w20, #0
    csel w1, w9, w1, eq
    bl Lshu_event
    str w20, [x19, #HD_C]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lshu_pre(EN*) -> w0 0: startRiding turns it lid up, before it does anything else aboard
Lshu_pre:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x19, #HD_B]
    cbz w9, 1f
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbz w0, 1f
    str wzr, [x19, #HD_B]
    mov x0, x19
    bl Lshu_size
1:  mov w0, #0
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lshu_post(EN*): Shulker.tick: it stays square, keeps hold of a face or teleports, and its lid moves
Lshu_post:
    ENTER
    mov x19, x0
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne 1f
    bl Lshu_travel
    str wzr, [x19, #EN_BODYYAW]
    str wzr, [x19, #EN_PBODYYAW]
1:  ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbnz w0, 4f                         ; it has no face to keep while it rides
    mov x0, x19
    bl Lfeet
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr w4, [x19, #HD_B]
    mov x0, x19
    bl Lshu_stay
    cbnz w0, 4f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl Lshu_find
    tbnz w0, #31, 21f
    str w0, [x19, #HD_B]
    mov x0, x19
    bl Lshu_size
    b 4f
21: mov x0, x19
    bl Lshu_tp
4:  ldr s8, [x19, #HD_D]                ; updatePeekAmount, with Mth.clamp's order of tests
    str s8, [x19, #HD_E]
    ldr w9, [x19, #HD_C]
    scvtf s1, w9
    FCONST s2, 0.01
    fmul s1, s1, s2
    FCONST s2, 0.05
    fcmp s8, s1
    b.le 5f
    fsub s0, s8, s2
    fmov s3, #1.0                       ; between the goal and 1
    b 6f
5:  fadd s0, s8, s2
    fmov s3, s1                         ; between 0 and the goal
    movi d1, #0
6:  fcmp s0, s1
    fminnm s2, s0, s3
    fcsel s9, s1, s2, mi
    fcmp s9, s8
    b.eq 9f
    str s9, [x19, #HD_D]
    mov x0, x19
    bl Lshu_size
    fmov s0, s8
    fmov s1, s9
    mov x0, x19
    bl Lshu_push
9:  LEAVE

; Lshu_root(w0 entity id) -> w0 the id of the lowest vehicle under it, itself when it rides nothing
Lshu_root:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w19, w0
    mov w20, #8
1:  mov w0, w19
    bl _veh_of
    cbz w0, 2f
    mov w19, w0
    subs w20, w20, #1
    b.ne 1b
2:  mov w0, w19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lshu_push(EN*, s0 peek before, s1 now): onPeekAmountChange: a lid that opens moves what stands in the box it swept
; by its step, all but shulkers, what passes through blocks and what sits on the same vehicle
Lshu_push:
    ENTER 48 + 8 * SHU_CAP
    mov x19, x0
    fmov s9, s1
    bl Lshu_phys
    fmov s8, s0
    fmov s0, s9
    bl Lshu_phys
    fmov s9, s0
    fsub s10, s9, s8
    fcmp s10, #0.0
    b.ls 9f
    ldr w20, [x19, #HD_B]
    eor w20, w20, #1
    mov w0, w20
    mov x1, sp
    fcvt d0, s8
    fcvt d1, s9
    ldp d2, d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS + 16]
    bl Lshu_progress
    lsr w9, w20, #1                     ; the axis: 0 x, 1 y, 2 z
    cmp w9, #2
    csinc w21, wzr, w9, eq
    fcvt d10, s10
    tbnz w20, #0, 1f
    fneg d10, d10
1:  ldr w0, [x19, #EN_ID]
    bl Lshu_root
    mov w22, w0
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #SHU_CAP
    bl _ent_in_box
    mov w23, w0
    add x24, sp, #48
2:  cbz w23, 3f
    sub w23, w23, #1
    ldr x25, [x24], #8
    mov x0, x25                         ; it is one itself
    bl Lshu_shell
    b.eq 2b
    ldr w9, [x25, #E_PF]
    tst w9, #PF_NOPHYS
    b.ne 2b
    ldr w0, [x25, #EN_ID]
    bl Lshu_root
    cmp w0, w22
    b.eq 2b
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x25
    mov w2, w21
    fmov d0, d10
    bl _bg_shove
    b 2b
3:  ADR x20, _ai_player
    ldr w9, [x20, #PV_FLAGS]
    tbz w9, #8, 9f                      ; TIF_PRESENT
    tbnz w9, #3, 9f                     ; TIF_SPECTATOR
    ldr x9, [x20, #PV_LEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cmp x9, x10
    b.ne 9f
    add x9, x20, #PV_BOX
    mov x1, sp
    bl Lshu_meets
    cbz w0, 9f
    ldr w0, [x20, #PV_VEHICLE]
    cbz w0, 4f
    bl Lshu_root
    cmp w0, w22
    b.eq 9f
4:  ldr x0, [x19, #EN_LEVEL]
    mov x1, #0
    mov w2, w21
    fmov d0, d10
    bl _bg_shove
9:  LEAVE

; Lshu_look(EN*, AI*): ShulkerLookControl: the head turns in the plane of the face it clings to, not held by the body
Lshu_look:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str d8, [sp, #32]
    mov x19, x0
    mov x20, x1
    str wzr, [x19, #EN_PITCH]
    ldr w9, [x20, #AI_LCOOL]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x20, #AI_LCOOL]
    ldp d0, d1, [x20, #AI_LW]
    ldr d2, [x20, #AI_LW + 16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    ldr s6, [x20, #AI_EYE]
    fcvt d6, s6
    fadd d4, d4, d6
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    ldr w9, [x19, #HD_B]
    ADR x10, Lshu_ways
    mov w11, #24
    umaddl x10, w9, w11, x10
    ldp s3, s4, [x10]
    ldp s5, s16, [x10, #8]
    ldp s17, s18, [x10, #16]
    fmul s3, s3, s0                     ; forward . out
    fmul s4, s4, s1
    fmul s5, s5, s2
    fadd s3, s3, s4
    fadd s3, s3, s5
    fmul s16, s16, s0                   ; right . out
    fmul s17, s17, s1
    fmul s18, s18, s2
    fadd s16, s16, s17
    fadd s16, s16, s18
    FCONST s6, 1.0e-5
    fabs s4, s16
    fabs s5, s3
    fcmp s4, s6
    fccmp s5, s6, #2, ls
    b.ls 9f                             ; on the head's own axis: it stays
    fneg s0, s16
    fcvt d0, s0
    fcvt d1, s3
    bl _proj_atan2
    MOV64 x9, 0x404ca5dc00000000        ; (double) (180f / (float) PI)
    fmov d1, x9
    fmul d0, d0, d1
    fcvt s0, d0
    ldr s8, [x20, #AI_LYSPD]
    b 2f
1:  ldr s0, [x19, #EN_BODYYAW]
    fmov s8, #10.0
2:  ldr s1, [x19, #EN_HEADYAW]
    fsub s0, s0, s1
    bl Lwrap
    fminnm s0, s0, s8
    fneg s1, s8
    fmaxnm s0, s0, s1
    ldr s1, [x19, #EN_HEADYAW]
    fadd s0, s1, s0
    str s0, [x19, #EN_HEADYAW]
9:  ldr d8, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lshu_near(EN*, who) -> w0 1: ShulkerNearestAttackGoal: the player at most 4.5 off along the axis of its face
Lshu_near:
    ADR x9, _ai_player
    ldr w10, [x0, #HD_B]
    lsr w10, w10, #1
    add w10, w10, #1
    cmp w10, #3
    csel w10, wzr, w10, eq
    add x9, x9, #PV_POS
    ldr d0, [x9, x10, lsl #3]
    add x9, x0, #EN_POS
    ldr d1, [x9, x10, lsl #3]
    fsub d0, d0, d1
    fabs d0, d0
    fmov d1, #4.5
    fcmp d0, d1
    cset w0, ls
    ret
; Lshu_war(EN*) -> w0 1 when the difficulty is not peaceful
Lshu_war:
    ldr x9, [x0, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    cmp w9, #0
    cset w0, ne
    ret

; ShulkerAttackGoal. State: i32 ticks to the next bullet
GOALDEF _gl_shulker_attack, GF_MOVE | GF_LOOK | GF_EVERY, Lshu_a_use, 0, Lshu_a_start, Lshu_a_stop, Lshu_a_tick
Lshu_a_use:
    stp x29, x30, [sp, #-32 - TI_SIZE]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x0, [x0, #EN_TARGET]
    add x1, sp, #32
    bl Lfoe
    cbz w0, 1f
    ldr x0, [sp, #16]
    bl Lshu_war
1:  ldp x29, x30, [sp], #32 + TI_SIZE
    ret
Lshu_a_start:
    mov w9, #20
    str w9, [x2]
    mov w1, #100
    b Lshu_peek
Lshu_a_stop:
    mov w1, #0
    b Lshu_peek
Lshu_a_tick:
    ENTER TI_SIZE + 48
    mov x19, x0
    mov x21, x2
    bl Lshu_war
    cbz w0, 9f
    ldr w22, [x21]
    sub w22, w22, #1
    str w22, [x21]
    ldr x20, [x19, #EN_TARGET]
    cbz x20, 9f
    mov x0, x20
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS + 16]
    mov w9, #180
    scvtf s3, w9
    fmov s4, s3
    mov x0, x19
    bl _ai_look_speed
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS + 16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS + 16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #400
    scvtf d1, w9
    fcmp d0, d1
    b.ge 8f
    cmp w22, #0
    b.gt 9f
    RINT_OWN 10
    mov w9, #10                         ; nextInt(10) * 20 / 2
    mul w9, w0, w9
    add w9, w9, #20
    str w9, [x21]
    add x0, x19, #EN_RNG                ; the seed of the bullet's own random, which ours has already
    bl _lr_long
    mov x0, x19
    add x1, sp, #TI_SIZE
    bl Lshu_bounds
    ldp d0, d1, [sp, #TI_SIZE]
    ldp d2, d3, [sp, #TI_SIZE + 16]
    ldp d4, d5, [sp, #TI_SIZE + 32]
    fmov d6, #0.5
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    ldr x0, [x19, #EN_LEVEL]
    ADR x9, Lent_ids + EI_BULLET * 4
    ldr w1, [x9]
    ldr w2, [x19, #EN_ID]
    bl _proj_new
    cbz x0, 2f
    ADR x9, _xpl_player_id
    cmp x20, #1
    b.eq 1f
    add x9, x20, #EN_ID
1:  ldr w1, [x9]
    ldr w9, [x19, #HD_B]                ; not first along the axis of its face
    lsr w9, w9, #1
    cmp w9, #2
    csinc w2, wzr, w9, eq
    bl _proj_bullet
2:  add x0, x19, #EN_RNG
    bl Lrand_tri
    fmov s4, s0
    fmov s3, #2.0
    mov x0, x19
    mov w1, #S_SHSHOOT
    bl Lsound
    b 9f
8:  mov x0, x19
    mov x1, #0
    bl _ai_set_target
9:  LEAVE

; ShulkerPeekGoal. State: i32 calls left. It runs every other tick
GOALDEF _gl_shulker_peek, 0, Lshu_p_use, Lshu_p_cont, Lshu_p_start, Lshu_p_stop, Lshu_p_tick
Lshu_p_use:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x9, [x19, #EN_TARGET]
    cbnz x9, 8f
    RINT_OWN 20
    cbnz w0, 8f
    mov x0, x19
    bl Lfeet
    ldr w4, [x19, #HD_B]
    mov x0, x19
    bl Lshu_stay
    b 9f
8:  mov w0, #0
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lshu_p_cont:
    ldr w9, [x2]
    ldr x10, [x0, #EN_TARGET]
    cmp x10, #0
    ccmp w9, #0, #4, eq
    cset w0, gt
    ret
Lshu_p_start:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x2
    RINT_OWN 3
    add w0, w0, #1                      ; half of 20 for each
    mov w9, #10
    mul w0, w0, w9
    str w0, [x20]
    mov x0, x19
    mov w1, #30
    bl Lshu_peek
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lshu_p_stop:
    ldr x9, [x0, #EN_TARGET]
    mov w1, #0
    cbz x9, Lshu_peek
    ret
Lshu_p_tick:
    ldr w9, [x2]
    sub w9, w9, #1
    str w9, [x2]
    ret

; Lshu_hurt(EN*, w1 damage type, x2 attacker): hurtServer after the damage: below half its health it leaves one time in
; four; else a bullet makes an open one leave, and a new shulker may stay behind, the less likely the more there are
Lshu_hurt:
    ENTER 96 + 8 * SHU_CAP
    mov x19, x0
    mov w20, w1
    ldp s0, s1, [x19, #EN_HEALTH]
    fmov s2, #0.5
    fmul s1, s1, s2
    fcmp s0, s1
    b.pl 1f
    RINT_OWN 4
    cbnz w0, 1f
    mov x0, x19
    bl Lshu_tp
    b 9f
1:  ADR x9, Ldmg_ids + DI_BULLET * 4
    ldr w9, [x9]
    cmp w9, w20
    b.ne 9f
    ldr w9, [x19, #HD_C]
    cbz w9, 9f
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS + 16]
    mov x0, x19
    mov x1, sp
    bl Lshu_bounds
    mov x0, x19
    bl Lshu_tp
    cbz w0, 9f
    mov x0, sp                          ; the others within 8 blocks of where it was
    mov x1, sp
    fmov d0, #8.0
    bl Lshu_grow
    mov x0, sp
    add x1, sp, #48
    fmov d0, #1.0
    bl Lshu_grow
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #48
    add x2, sp, #96
    mov w3, #SHU_CAP
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #96
    mov w23, #0
2:  cbz w21, 3f
    sub w21, w21, #1
    ldr x0, [x22], #8
    cmp x0, x19
    b.eq 2b
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 2b
    bl Lshu_shell
    b.ne 2b
    add x1, sp, #48
    bl Lshu_bounds
    add x9, sp, #48
    mov x1, sp
    bl Lshu_meets
    add w23, w23, w0
    b 2b
3:  ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    scvtf s1, w23
    fmov s2, #5.0
    fdiv s1, s1, s2
    fcmp s0, s1
    b.mi 9f
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x19, #EN_TYPE]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_spawn
    cbz x0, 9f
    mov x20, x0
    bl Lready
    ldr w9, [x19, #HD_A]
    str w9, [x20, #HD_A]
9:  LEAVE
; Lshu_take(x19 EN*, x20 compound): its saved tags. The armour of a shut shell is an attribute's modifier, which is not saved
; here: one that was saved shut counts as covered, one that comes without a Peek does not.
Lshu_take:
    SUB
    TAKE "AttachFace", 0
    sxtb w0, w0
    mov w9, #6
    sdiv w10, w0, w9
    msub w0, w10, w9, w0
    cmp w0, #0
    cneg w0, w0, lt
    str w0, [x19, #HD_B]
    TAKE "Color", 16
    sxtb w0, w0                     ; getColor: below 0 white, above 15 plain
    cmp w0, #0
    csel w0, wzr, w0, lt
    mov w9, #16
    cmp w0, w9
    csel w0, w9, w0, gt
    str w0, [x19, #HD_A]
    TAKE "Peek", 256
    mov w9, w0
    sxtb w0, w0
    str w0, [x19, #HD_C]
    scvtf s0, w0
    FCONST s1, 0.01
    fmul s0, s0, s1
    str s0, [x19, #HD_D]
    str s0, [x19, #HD_E]
    cbnz w9, 1f                     ; open, or never said
    ldr w9, [x19, #HD_FLAGS]
    tbnz w9, #15, 1f
    orr w9, w9, #HDF_COVERED
    str w9, [x19, #HD_FLAGS]
    ldr s0, [x19, #E_ARMOR]
    fmov s1, #20.0
    fadd s0, s0, s1
    str s0, [x19, #E_ARMOR]
1:  mov x0, x19
    bl Lshu_snap
    RETSUB

; ================================================================ the species
; one HS row. Every argument but the name may be left out.
.macro SPECIES name, spec=0, amb, hurt, death, fin=0, pre=0, post=0, hurtfn=0, flags=0, xp=5, interval=80, bw=0, bh=0, be=0, bspd=0, step=0
    NM "minecraft:\name"
    .quad \spec
    OPTSND \amb
    OPTSND \hurt
    OPTSND \death
    .quad \fin, \pre, \post, \hurtfn
    .long \flags, \xp, \interval
    .float \bw, \bh, \be, \bspd
    .long 0
    .quad \step
.endm
.macro OPTSND n
    .ifb \n
    .quad 0
    .else
    NM "minecraft:entity.\n"
    .endif
.endm
NAMELIST Lspecies
    SPECIES "zombie", Lsp_zombie, "zombie.ambient", "zombie.hurt", "zombie.death", Lfin_zombie, 0, 0, Lz_hurt, HSF_ZOMBIE, 5, 80, 0.49, 0.98, 0.775, 0.5
    SPECIES "skeleton", Lsp_skeleton, "skeleton.ambient", "skeleton.hurt", "skeleton.death", Lfin_skeleton, 0, 0, 0, HSF_SKELETON
    SPECIES "creeper", Lsp_creeper, , "creeper.hurt", "creeper.death", Lfin_mob, Lcr_pre, Lcr_post
    SPECIES "spider", Lsp_spider, "spider.ambient", "spider.hurt", "spider.death", Lfin_spider, 0, Lsp_post
    SPECIES "husk", Lsp_zombie, "husk.ambient", "husk.hurt", "husk.death", Lfin_husk, 0, 0, Lz_hurt, HSF_ZOMBIE, 5, 80, 0.49, 0.98, 0.825, 0.5
    SPECIES "drowned", Lsp_drowned, "drowned.ambient", "drowned.hurt", "drowned.death", Lfin_drowned, 0, 0, Lz_hurt, HSF_ZOMBIE, 5, 80, 0.49, 0.98, 0.775, 0.5
    SPECIES "stray", Lsp_skeleton, "stray.ambient", "stray.hurt", "stray.death", Lfin_skeleton, 0, 0, 0, HSF_SKELETON
    SPECIES "bogged", Lsp_bogged, "bogged.ambient", "bogged.hurt", "bogged.death", Lfin_skeleton, 0, 0, 0, HSF_SKELETON
    SPECIES "parched", Lsp_bogged, "parched.ambient", "parched.hurt", "parched.death", Lfin_skeleton, 0, 0, 0, HSF_SKELETON
    SPECIES "cave_spider", Lsp_spider, "spider.ambient", "spider.hurt", "spider.death", 0, 0, Lsp_post
    SPECIES "slime", Lsp_cube, , "slime.hurt", "slime.death", Lfin_cube, 0, Lcube_post, 0, HSF_CUBE
    SPECIES "magma_cube", Lsp_cube, , "magma_cube.hurt", "magma_cube.death", Lfin_cube, 0, Lcube_post, 0, HSF_CUBE
    SPECIES "enderman", Lsp_enderman, "enderman.ambient", "enderman.hurt", "enderman.death", Lfin_mob, step=Lem_step
    SPECIES "witch", Lsp_witch, "witch.ambient", "witch.hurt", "witch.death", Lfin_raider, step=Lwi_step
    SPECIES "silverfish", Lsp_silverfish, "silverfish.ambient", "silverfish.hurt", "silverfish.death", Lfin_mob, 0, Lgone, Lsi_hurt
    SPECIES "phantom", Lsp_phantom, "phantom.ambient", "phantom.hurt", "phantom.death", Lfin_phantom, 0, Lph_flap
    SPECIES "zombie_villager", Lsp_zvillager, "zombie_villager.ambient", "zombie_villager.hurt", "zombie_villager.death", Lfin_zvillager, Lzv_pre, 0, Lz_hurt, HSF_ZOMBIE, 5, 80, 0.49, 0.98, 0.775, 0.5
    SPECIES "pillager", Lsp_pillager, "pillager.ambient", "pillager.hurt", "pillager.death", Lfin_pillager
    SPECIES "vindicator", Lsp_vindicator, "vindicator.ambient", "vindicator.hurt", "vindicator.death", Lfin_vindicator
    SPECIES "zombified_piglin", Lsp_zpiglin, "zombified_piglin.ambient", "zombified_piglin.hurt", "zombified_piglin.death", Lfin_zombie, Lzp_pre, 0, Lz_hurt, HSF_ZOMBIE, 5, 80, 0.49, 0.98, 0.78, 0.5
    SPECIES "piglin", Lsp_piglin, "piglin.ambient", "piglin.hurt", "piglin.death", Lfin_piglin, 0, 0, Lpg_hurt, 0, 5, 80, 0.49, 0.98, 0.78, 0.2
    SPECIES "hoglin", Lsp_hoglin, "hoglin.ambient", "hoglin.hurt", "hoglin.death", Lfin_hoglin, 0, 0, Lpg_hurt, 0, 5, 120, 0.75, 0.85, 0.625, 0, Lhg_step
    SPECIES "blaze", Lsp_blaze, "blaze.ambient", "blaze.hurt", "blaze.death", Lfin_mob, xp=10, step=Lbl_step
    SPECIES "ghast", Lsp_ghast, "ghast.ambient", "ghast.hurt", "ghast.death", Lfin_mob
    SPECIES "wither_skeleton", Lsp_wither, "wither_skeleton.ambient", "wither_skeleton.hurt", "wither_skeleton.death", Lfin_wither, 0, 0, 0, HSF_SKELETON
    SPECIES "guardian", Lsp_guardian, "guardian.ambient", "guardian.hurt", "guardian.death", Lfin_mob, 0, Lgu_post, xp=10, interval=160
    SPECIES "zoglin", Lsp_zoglin, "zoglin.ambient", "zoglin.hurt", "zoglin.death", Lfin_zoglin, 0, 0, 0, 0, 5, 80, 0.75, 0.85, 0.625, 0, Lhg_step
    SPECIES "breeze", Lsp_breeze, "breeze.idle_ground", "breeze.hurt", "breeze.death", Lfin_mob, Lbz_pre, Lbz_post, Lbz_hurt, xp=10
    SPECIES "shulker", Lsp_shulker, "shulker.ambient", "shulker.hurt", "shulker.death", Lfin_shulker, Lshu_pre, Lshu_post, Lshu_hurt, interval=120
    SPECIES "elder_guardian", Lsp_elder, "elder_guardian.ambient", "elder_guardian.hurt", "elder_guardian.death", Lfin_mob, 0, Lgu_post, xp=10, interval=160
    SPECIES "endermite", Lsp_endermite, "endermite.ambient", "endermite.hurt", "endermite.death", Lfin_mob, 0, Lem_life, xp=3
    SPECIES "frostbite", Lsp_frostbite, "frostbite.ambient", "frostbite.hurt", "frostbite.death", Lfin_zombie, 0, 0, Lz_hurt, HSF_ZOMBIE, 5, 80, 0.49, 0.98, 0.775, 0.5
; an SP record: goals, targets, SPF, NAV, MV, LK, malus, hurt, custom, spares
.macro SPREC label, goals, targets, flags, nav=NAV_GROUND, mv=MV_GROUND, lk=LK_DEFAULT, malus=0, hurt=0, custom=0, movefn=0, spares=0, init=0, walk=0, headx=0, lookfn=0, heady=0, headspd=0
\label:
    .quad \goals, \targets
    .long \flags, \nav, \mv, \lk
    .space SP_HEADX - 32
    .float \headx, \heady, \headspd
    .space SP_MALUS - SP_HEADSPD - 4
    .quad \malus, \hurt, \walk, \custom, \movefn, \lookfn, 0, \spares, \init
    .space SP_SIZE - SP_INIT - 8
.endm
    SPREC Lsp_zombie, Lg_zombie, Lt_zombie, SPF_MONSTER, hurt=Lhit, custom=Lz_custom
    SPREC Lsp_skeleton, Lg_skeleton, Lt_skeleton, SPF_MONSTER, hurt=Lhit, custom=Lsk_custom
    SPREC Lsp_creeper, Lg_creeper, Lt_creeper, SPF_MONSTER | SPF_FLOAT, hurt=Lcr_hit
    SPREC Lsp_spider, Lg_spider, Lt_spider, SPF_MONSTER | SPF_FLOAT, NAV_CLIMB, hurt=Lhit
    SPREC Lsp_bogged, Lg_bogged, Lt_skeleton, SPF_MONSTER, hurt=Lhit
    SPREC Lsp_drowned, Lg_drowned, Lt_drowned, SPF_MONSTER, NAV_AMPHI, malus=Lm_drowned, hurt=Lhit, custom=Ldr_custom
    SPREC Lsp_cube, Lg_cube, Lt_cube, SPF_FLOAT, hurt=Lhit, movefn=Lcube_move, init=Lcube_init
    SPREC Lsp_enderman, Lg_enderman, Lt_enderman, SPF_FLOAT, malus=Lm_dry, hurt=Lhit, custom=Lem_custom, walk=Lwalk_any
    SPREC Lsp_witch, Lg_witch, Lt_witch, SPF_MONSTER | SPF_FLOAT, hurt=Lhit
    SPREC Lsp_silverfish, Lg_silverfish, Lt_silverfish, SPF_FLOAT, hurt=Lhit, walk=Lsi_walk
    SPREC Lsp_phantom, Lg_phantom, Lt_phantom, 0, hurt=Lhit, movefn=Lph_move, init=Lph_init, lookfn=Lnothing, walk=Lwalk_any
    SPREC Lsp_blaze, Lg_blaze, Lt_blaze, SPF_MONSTER, malus=Lm_blaze, hurt=Lhit, custom=Lbl_custom
    SPREC Lsp_ghast, Lg_ghast, Lt_ghast, 0, hurt=Lhit, movefn=Lgh_move, init=Lgh_init, walk=Lwalk_any
    SPREC Lsp_guardian, Lg_guardian, Lt_guardian, 0, NAV_WATER, malus=Lm_drowned, hurt=Lhit, movefn=Lgu_move, init=Lgu_init, walk=Lgu_walk, headx=180.0
    SPREC Lsp_elder, Lg_elder, Lt_guardian, 0, NAV_WATER, malus=Lm_drowned, hurt=Lhit, custom=_elder_custom, movefn=Lgu_move, init=Lgu_init, walk=Lgu_walk, headx=180.0
    SPREC Lsp_zvillager, Lg_zombie, Lt_zombie, SPF_MONSTER, hurt=Lhit
    SPREC Lsp_pillager, Lg_pillager, Lt_pillager, SPF_MONSTER, hurt=Lhit, walk=Lwalk_any
    SPREC Lsp_vindicator, Lg_vindicator, Lt_vindicator, SPF_MONSTER, hurt=Lhit, custom=Lvi_custom
    SPREC Lsp_zpiglin, Lg_zpiglin, Lt_zpiglin, SPF_MONSTER, malus=Lm_lava, hurt=Lhit, custom=Lzp_custom
    SPREC Lsp_piglin, Lg_piglin, Lt_piglin, SPF_MONSTER | SPF_OPENDOORS, malus=Lm_nofire, hurt=Lhit, custom=Lpg_custom
    SPREC Lsp_hoglin, Lg_hoglin, Lt_hoglin, 0, malus=Lm_nofire, hurt=Lhg_hit, custom=Lpg_custom, walk=Lhg_walk
    SPREC Lsp_zoglin, Lg_zoglin, Lt_zoglin, SPF_MONSTER, hurt=Lhg_hit, custom=Lzg_custom
    SPREC Lsp_wither, Lg_skeleton, Lt_wither, SPF_MONSTER, malus=Lm_lava, hurt=Lhit
    SPREC Lsp_breeze, Lnogoals, Lnogoals, SPF_MONSTER, malus=Lm_breeze, hurt=Lhit, custom=Lbz_custom, init=Lbz_init, heady=30.0, headspd=25.0
    SPREC Lsp_shulker, Lg_shulker, Lt_shulker, 0, hurt=Lhit, init=Lshu_init, lookfn=Lshu_look, headx=180.0, heady=180.0
    SPREC Lsp_endermite, Lg_endermite, Lt_silverfish, SPF_MONSTER | SPF_FLOAT, hurt=Lhit
    SPREC Lsp_frostbite, Lg_frostbite, Lt_zombie, SPF_MONSTER, malus=Lm_snow, hurt=Lhit, custom=Lz_custom
Lm_snow: .long PT_POWDERSNOW
    .float 0
    .long PT_ONPOWDERSNOW
    .float 0
    .long -1, 0
Lm_lava: .long PT_LAVA
    .float 8.0
    .long -1, 0
Lm_nofire: .long PT_NEARFIRE
    .float 16.0
    .long PT_FIRE
    .float -1.0
    .long -1, 0
Lm_blaze: .long PT_WATER
    .float -1.0
    .long PT_LAVA
    .float 8.0
    .long PT_NEARFIRE
    .float 0
    .long PT_FIRE
    .float 0
    .long -1, 0
Lm_breeze: .long PT_ONTRAPDOOR
    .float -1.0
    .long PT_FIRE
    .float -1.0
    .long -1, 0
Lm_dry: .long PT_WATER
    .float -1.0
    .long -1, 0
Lm_drowned: .long PT_WATER
    .float 0
    .long -1, 0
; goal lists, in the order Horizon registers them. SpearUseGoal and MoveThroughVillageGoal are missing.
Lnogoals:
    GOALS_END
Lg_zombie:
    GOAL 1, _gl_break_door, Lp_door
    GOAL 2, _gl_spear
    GOAL 4, _gl_break_egg, Lp_egg
    GOAL 8, _gl_look_player, Lp_look8
    GOAL 8, _gl_look_around
    GOAL 3, _gl_melee, Lp_zmelee
    GOAL 7, _gl_stroll, Lp_stroll1
    GOALS_END
Lt_zombie:
    GOAL 1, _gl_hurt_by, Lp_zhurt
    GOAL 2, _gl_nearest, Lp_player
    GOAL 3, _gl_nearest, Lp_villager
    GOAL 3, _gl_nearest, Lp_golem
    GOAL 5, _gl_nearest, Lp_turtle
    GOALS_END
Lg_skeleton:
    GOAL 2, _gl_restrict_sun
    GOAL 3, _gl_flee_sun, Lp_flee
    GOAL 3, _gl_avoid, Lp_wolf
    GOAL 5, _gl_stroll, Lp_stroll1
    GOAL 6, _gl_look_player, Lp_look8
    GOAL 6, _gl_look_around
    GOAL 4, _gl_bow_or_melee, Lp_bow
    GOALS_END
Lt_skeleton:
    GOAL 1, _gl_hurt_by, Lp_hurt
    GOAL 2, _gl_nearest, Lp_player
    GOAL 3, _gl_nearest, Lp_golem
    GOAL 3, _gl_nearest, Lp_turtle
    GOALS_END
Lg_bogged:
    GOAL 2, _gl_restrict_sun
    GOAL 3, _gl_flee_sun, Lp_flee
    GOAL 3, _gl_avoid, Lp_wolf
    GOAL 5, _gl_stroll, Lp_stroll1
    GOAL 6, _gl_look_player, Lp_look8
    GOAL 6, _gl_look_around
    GOAL 4, _gl_bow_or_melee, Lp_slowbow
    GOALS_END
Lg_drowned:
    GOAL 1, _gl_break_door, Lp_door
    GOAL 4, _gl_break_egg, Lp_egg
    GOAL 8, _gl_look_player, Lp_look8
    GOAL 8, _gl_look_around
    GOAL 1, _gl_drowned_water
    GOAL 2, _gl_drowned_trident, Lp_trident
    GOAL 2, _gl_drowned_melee, Lp_zmelee
    GOAL 5, _gl_drowned_beach, Lp_beach
    GOAL 6, _gl_drowned_up
    GOAL 7, _gl_stroll, Lp_wetstroll
    GOALS_END
Lt_drowned:
    GOAL 1, _gl_hurt_by, Lp_dhurt
    GOAL 2, _gl_nearest, Lp_dplayer
    GOAL 3, _gl_nearest, Lp_villager
    GOAL 3, _gl_nearest, Lp_golem
    GOAL 3, _gl_nearest, Lp_axolotl
    GOAL 5, _gl_nearest, Lp_turtle
    GOALS_END
Lg_creeper:
    GOAL 1, _gl_float
    GOAL 2, _gl_swell
    GOAL 3, _gl_avoid, Lp_ocelot
    GOAL 3, _gl_avoid, Lp_cat
    GOAL 4, _gl_melee, Lp_melee
    GOAL 5, _gl_stroll, Lp_stroll08
    GOAL 6, _gl_look_player, Lp_look8
    GOAL 6, _gl_look_around
    GOALS_END
Lt_creeper:
    GOAL 1, _gl_nearest, Lp_player
    GOAL 2, _gl_hurt_by, Lp_hurt
    GOALS_END
Lg_spider:
    GOAL 1, _gl_float
    GOAL 2, _gl_avoid, Lp_armadillo
    GOAL 3, _gl_leap, Lp_leap
    GOAL 4, _gl_spider_attack, Lp_fmelee
    GOAL 5, _gl_stroll, Lp_stroll08
    GOAL 6, _gl_look_player, Lp_look8
    GOAL 6, _gl_look_around
    GOALS_END
Lt_spider:
    GOAL 1, _gl_hurt_by, Lp_hurt
    GOAL 2, _gl_nearest, Lp_playerdark
    GOAL 3, _gl_nearest, Lp_golemdark
    GOALS_END
Lg_enderman:
    GOAL 0, _gl_float
    GOAL 1, _gl_ender_freeze
    GOAL 2, _gl_melee, Lp_melee
    GOAL 7, _gl_stroll, Lp_estroll
    GOAL 8, _gl_look_player, Lp_look8
    GOAL 8, _gl_look_around
    GOAL 10, _gl_ender_leave
    GOAL 11, _gl_ender_take
    GOALS_END
Lt_enderman:
    GOAL 1, _gl_ender_look
    GOAL 2, _gl_hurt_by, Lp_hurt
    GOAL 3, _gl_nearest, Lp_endermite
    GOALS_END
Lg_witch:
    GOAL 1, _gl_float
    GOAL 2, _gl_ranged, Lp_witch
    GOAL 2, _gl_stroll, Lp_stroll1
    GOAL 3, _gl_look_player, Lp_look8
    GOAL 3, _gl_look_around
    GOALS_END
Lt_witch:
    GOAL 1, _gl_hurt_by, Lp_raiderhurt
    GOAL 2, _gl_witch_heal
    GOAL 3, _gl_nearest, Lp_player
    GOALS_END
Lg_endermite:
    GOAL 1, _gl_float
    GOAL 1, _gl_climb_snow
    GOAL 2, _gl_melee, Lp_melee
    GOAL 3, _gl_stroll, Lp_stroll1
    GOAL 7, _gl_look_player, Lp_look8
    GOAL 8, _gl_look_around
    GOALS_END
Lg_frostbite:
    GOAL 1, _gl_break_door, Lp_door
    GOAL 4, _gl_break_egg, Lp_egg
    GOAL 8, _gl_look_player, Lp_look8
    GOAL 8, _gl_look_around
    GOAL 1, _gl_frostbite, Lp_frost
    GOAL 2, _gl_melee, Lp_frostmelee
    GOAL 3, _gl_stroll, Lp_wetstroll
    GOALS_END
Lg_silverfish:
    GOAL 1, _gl_float
    GOAL 1, _gl_climb_snow
    GOAL 3, _gl_silver_wake
    GOAL 4, _gl_melee, Lp_melee
    GOAL 5, _gl_silver_merge, Lp_silverstroll
    GOALS_END
Lt_silverfish:
    GOAL 1, _gl_hurt_by, Lp_alert
    GOAL 2, _gl_nearest, Lp_player
    GOALS_END
Lg_phantom:
    GOAL 1, _gl_phantom_strategy
    GOAL 2, _gl_phantom_sweep
    GOAL 3, _gl_phantom_circle
    GOALS_END
Lt_phantom:
    GOAL 1, _gl_phantom_target
    GOALS_END
Lg_blaze:
    GOAL 4, _gl_blaze_attack
    GOAL 7, _gl_stroll, Lp_stroll1
    GOAL 8, _gl_look_player, Lp_look8
    GOAL 8, _gl_look_around
    GOALS_END
Lt_blaze:
    GOAL 1, _gl_hurt_by, Lp_alert
    GOAL 2, _gl_nearest, Lp_player
    GOALS_END
Lg_ghast:
    GOAL 5, _gl_ghast_float
    GOAL 7, _gl_ghast_look
    GOAL 7, _gl_ghast_shoot
    GOALS_END
Lt_ghast:
    GOAL 1, _gl_nearest, Lp_ghastplayer
    GOALS_END
; MoveTowardsRestriction never applies: a guardian has no home
Lg_guardian:
    GOAL 4, _gl_guardian_attack
    GOAL 7, _gl_guardian_stroll, Lp_gustroll
    GOAL 8, _gl_look_player, Lp_look8
    GOAL 8, _gl_look_player, Lp_guardians
    GOAL 9, _gl_look_around
    GOALS_END
Lg_elder:
    GOAL 4, _gl_guardian_attack
    GOAL 5, _gl_elder_home
    GOAL 7, _gl_guardian_stroll, Lp_elstroll
    GOAL 8, _gl_look_player, Lp_look8
    GOAL 8, _gl_look_player, Lp_guardians
    GOAL 9, _gl_look_around
    GOALS_END
Lt_guardian:
    GOAL 1, _gl_nearest, Lp_guprey
    GOALS_END
Lg_cube:
    GOAL 1, _gl_cube_float
    GOAL 2, _gl_cube_attack
    GOAL 4, _gl_cube_turn
    GOAL 5, _gl_cube_hop
    GOALS_END
Lt_cube:
    GOAL 1, _gl_nearest, Lp_cubeplayer
    GOAL 3, _gl_nearest, Lp_golem
    GOALS_END
Lt_wither:
    GOAL 3, _gl_nearest, Lp_piglins
    GOAL 1, _gl_hurt_by, Lp_hurt
    GOAL 2, _gl_nearest, Lp_player
    GOAL 3, _gl_nearest, Lp_golem
    GOAL 3, _gl_nearest, Lp_turtle
    GOALS_END
; HoldGroundAttackGoal, patrols and the raid goals are missing
Lg_pillager:
    GOAL 0, _gl_float
    GOAL 1, _gl_avoid, Lp_creaking
    GOAL 3, _gl_crossbow, Lp_crossbow
    GOAL 8, _gl_stroll, Lp_wetstroll06
    GOAL 9, _gl_look_player, Lp_look15
    GOAL 10, _gl_look_player, Lp_lookmob15
    GOALS_END
Lt_pillager:
    GOAL 1, _gl_hurt_by, Lp_raiderhurt2
    GOAL 2, _gl_nearest, Lp_player
    GOAL 3, _gl_nearest, Lp_villager
    GOAL 3, _gl_nearest, Lp_golem
    GOALS_END
Lg_vindicator:
    GOAL 0, _gl_float
    GOAL 1, _gl_avoid, Lp_creaking
    GOAL 5, _gl_melee, Lp_melee
    GOAL 8, _gl_stroll, Lp_wetstroll06
    GOAL 9, _gl_look_player, Lp_look3
    GOAL 10, _gl_look_player, Lp_lookmob8
    GOALS_END
Lt_vindicator:
    GOAL 1, _gl_hurt_by, Lp_raiderhurt2
    GOAL 2, _gl_nearest, Lp_player
    GOAL 3, _gl_nearest, Lp_seenvillager
    GOAL 3, _gl_nearest, Lp_golem
    GOAL 4, _gl_nearest, Lp_johnny
    GOALS_END
Lg_zpiglin:
    GOAL 1, _gl_spear
    GOAL 1, _gl_break_door, Lp_door
    GOAL 4, _gl_break_egg, Lp_egg
    GOAL 8, _gl_look_player, Lp_look8
    GOAL 8, _gl_look_around
    GOAL 2, _gl_melee, Lp_zmelee
    GOAL 7, _gl_stroll, Lp_stroll1
    GOALS_END
Lt_zpiglin:
    GOAL 1, _gl_hurt_by, Lp_alert
    GOAL 2, _gl_nearest, Lp_angryplayer
    GOALS_END
; InteractWithDoor is stood in for by the door goal that shuts it again
Lg_piglin:
    GOAL 0, _gl_open_door, Lp_opendoor
    GOAL 3, _gl_crossbow, Lp_pgcrossbow
    GOAL 3, _gl_piglin_spear
    GOAL 3, _gl_piglin_melee, Lp_pgmelee
    GOAL 5, _gl_stroll, Lp_stroll06
    GOAL 6, _gl_look_player, Lp_look8
    GOAL 7, _gl_look_around
    GOALS_END
Lt_piglin:
    GOAL 1, _gl_hurt_by, Lp_pghurt
    GOAL 3, _gl_nearest, Lp_nemesis
    GOAL 4, _gl_nearest, Lp_pgplayer
    GOALS_END
Lg_hoglin:
    GOAL 2, _gl_melee, Lp_hgmelee
    GOAL 5, _gl_stroll, Lp_stroll04
    GOAL 6, _gl_look_player, Lp_look8
    GOALS_END
Lt_hoglin:
    GOAL 1, _gl_hurt_by, Lp_hurt
    GOAL 2, _gl_nearest, Lp_hgplayer
    GOALS_END
Lg_zoglin:
    GOAL 2, _gl_melee, Lp_hgmelee
    GOAL 5, _gl_stroll, Lp_stroll04
    GOAL 6, _gl_look_player, Lp_look8
    GOALS_END
Lt_zoglin:
    GOAL 1, _gl_hurt_by, Lp_hurt
    GOAL 2, _gl_nearest, Lp_player
    GOAL 3, _gl_nearest, Lp_zgprey
    GOALS_END
; ShulkerDefenseAttackGoal is missing: it is for a shulker on a team, and there are none
Lg_shulker:
    GOAL 1, _gl_look_player, Lp_look8
    GOAL 4, _gl_shulker_attack
    GOAL 7, _gl_shulker_peek
    GOAL 8, _gl_look_around
    GOALS_END
Lt_shulker:
    GOAL 1, _gl_hurt_by, Lp_shuhurt
    GOAL 2, _gl_nearest, Lp_shuplayer
    GOALS_END
; goal parameters
.macro P_MELEE speed, flags=0, strike=0
    .double \speed
    .long \flags, 0, 0, 0
    .quad \strike
.endm
.macro P_STROLL speed, prob=0.001
    .double \speed
    .long 0, GSTF_DRY
    .float \prob
    .long 0
    .quad 0, 0
.endm
.macro P_AVOID types, dist, walk, sprint, filter=0
    .double \walk, \sprint
    .float \dist
    .long 0
    .quad \types, \filter, 0
.endm
.macro P_NEAREST flags, types=0, interval=0, filter=0, gate=0, when=0, beyond=0
    .long \flags, \interval
    .quad \types, \filter, \gate, \when
    .double \beyond, 0
    .quad 0
.endm
.macro P_BOW easy, hard, melee
    .double 1.0
    .long \easy, \hard
    .float 15.0
    .long 0
    .quad Lsk_shoot, \melee
.endm
Lp_door:    .quad 0, Lz_doors
Lp_egg:     .double 1.0
            .long 24, 3
            .quad Legg_valid, Legg_there
            .double 1.14
            .quad Lgrief
Lp_look8:   .float 8.0, 0
            .quad 0, 0
Lp_zmelee:  P_MELEE 1.0, GMLF_ZOMBIE
Lp_melee:   P_MELEE 1.0
Lp_fmelee:  P_MELEE 1.0, GMLF_FOLLOW
Lp_smelee:  P_MELEE 1.2
Lp_stroll1: P_STROLL 1.0
Lp_stroll08: P_STROLL 0.8
Lp_estroll: P_STROLL 1.0, 0.0
Lp_endermite: P_NEAREST GNTF_SEE | GNTF_MOBS, Ltl_endermite
Lp_flee:    .double 1.0
Lp_leap:    .float 0.4, 0
Lp_hurt:    .quad 0, 0, 0, 0
Lp_alert:   .quad 1, 0, 0, 0
Lp_raiderhurt: .quad 0, Ltl_raiders, 0, 0
Lp_witch:   .double 1.0
            .long 60, 60
            .float 10.0
            .long 0
            .quad Lwi_throw
Lp_silverstroll: .double 1.0
            .long 10, 0
            .quad 0, 0, 0
Lp_zhurt:   .quad 1, 0, Ltl_pigzombie, 0
Lp_player:  P_NEAREST GNTF_SEE | GNTF_PLAYER
Lp_cubeplayer: P_NEAREST GNTF_SEE | GNTF_PLAYER, interval=10, when=Lcube_level
Lp_villager: P_NEAREST GNTF_MOBS, Ltl_villager
Lp_golem:   P_NEAREST GNTF_SEE | GNTF_MOBS, Ltl_golem
Lp_turtle:  P_NEAREST GNTF_SEE | GNTF_MOBS, Ltl_turtle, 10, Lbaby_turtle
Lp_playerdark: P_NEAREST GNTF_SEE | GNTF_PLAYER, gate=Lsp_dark
Lp_golemdark: P_NEAREST GNTF_SEE | GNTF_MOBS, Ltl_golem, gate=Lsp_dark
Lp_wolf:    P_AVOID Ltl_wolf, 6.0, 1.0, 1.2
Lp_ocelot:  P_AVOID Ltl_ocelot, 6.0, 1.0, 1.2
Lp_cat:     P_AVOID Ltl_cat, 6.0, 1.0, 1.2
Lp_armadillo: P_AVOID Ltl_armadillo, 6.0, 1.0, 1.2, Lsp_rolled
Lp_bow:     P_BOW 40, 20, Lp_smelee
Lp_slowbow: P_BOW 70, 50, Lp_smelee
.macro P_FROST label, min, max      ; it keeps walking in while it throws
\label: .double 1.0
    .long \min, \max
    .float 16.0
    .long 1
    .quad Lfr_throw
.endm
    P_FROST Lp_frost, 20, 40
    P_FROST Lp_frosteasy, 60, 60
    P_FROST Lp_frosthard, 15, 30
Lp_frostmelee: .double 1.0
    .long GMLF_ZOMBIE, 30, 0, 0
    .quad 0
Lp_trident: .double 1.0
            .long 40, 40
            .float 10.0
            .long 0
            .quad Ldr_throw
Lp_beach:   .double 1.0
            .long 8, 2
            .quad Ldb_valid, 0
            .double 0
            .quad 0
Lp_wetstroll: .double 1.0
            .quad 0, 0, 0, 0
Lp_dhurt:   .quad 1, Ltl_drowned, Ltl_pigzombie, 0
Lp_dplayer: P_NEAREST GNTF_SEE | GNTF_PLAYER, when=Ldr_player
Lp_axolotl: P_NEAREST GNTF_SEE | GNTF_MOBS, Ltl_axolotl
Lp_ghastplayer: P_NEAREST GNTF_SEE | GNTF_PLAYER, when=Lgh_level
Lp_gustroll: .double 1.0
            .long 80, 0
            .quad 0, 0, 0
Lp_elstroll: .double 1.0
            .long 400, 0
            .quad 0, 0, 0
Lp_piglins: P_NEAREST GNTF_SEE | GNTF_MOBS, Ltl_piglins
Lp_creaking: P_AVOID Ltl_creaking, 8.0, 1.0, 1.2
Lp_crossbow: .double 1.0, 64.0, 0.0
Lp_pgcrossbow: .double 1.0, 64.0, 49.0
Lp_wetstroll06: .double 0.6
            .quad 0, 0, 0, 0
Lp_stroll06: P_STROLL 0.6
Lp_stroll04: P_STROLL 0.4
Lp_look15:  .float 15.0, 1.0
            .quad 0, 0
Lp_look3:   .float 3.0, 1.0
            .quad 0, 0
Lp_lookmob15: .float 15.0, 0
            .long 2, 0
            .quad 0
Lp_lookmob8: .float 8.0, 0
            .long 2, 0
            .quad 0
Lp_raiderhurt2: .quad 1, Ltl_raiders, 0, 0
Lp_seenvillager: P_NEAREST GNTF_SEE | GNTF_MOBS, Ltl_villager
Lp_johnny:  P_NEAREST GNTF_SEE | GNTF_PLAYER | GNTF_MOBS, 0, -1, Lall, Lvi_johnny
Lp_angryplayer: P_NEAREST GNTF_SEE | GNTF_PLAYER, interval=10, when=Langry
Lp_opendoor: .quad 1
Lp_pgmelee: .double 1.0
            .long 0, 21, 21, 0
            .quad 0
Lp_hgmelee: .double 1.0
            .long GMLF_FOLLOW, 41, 16, 0
            .quad 0
Lp_pghurt:  .quad 0, Ltl_piglins, 0, 0
Lp_nemesis: P_NEAREST GNTF_SEE | GNTF_MOBS, Ltl_nemesis, -1
Lp_pgplayer: P_NEAREST GNTF_SEE | GNTF_PLAYER, when=Lpg_player
Lp_hgplayer: P_NEAREST GNTF_SEE | GNTF_PLAYER, when=Lpg_adult
Lp_zgprey:  P_NEAREST GNTF_SEE | GNTF_MOBS, 0, 10, Lzg_prey
Lp_shuhurt: .quad 1, Ltl_shulker, 0, 0
Lp_shuplayer: P_NEAREST GNTF_SEE | GNTF_PLAYER, gate=Lshu_war, when=Lshu_near
Lp_guardians: .float 12.0, 0.01
            .long 2, 0
            .quad Ltl_guardians
Lp_guprey:  P_NEAREST GNTF_SEE | GNTF_PLAYER | GNTF_MOBS, Ltl_guprey, beyond=9.0
; type lists, filled by _ai_types
.macro TYPES label, names:vararg
    .section __DATA,__const
    .p2align 3
Ltn_\label:
    TYPES1 \names
    .quad 0
    .data
    .p2align 2
Ltl_\label: .space 4 + 8 * 4
    .section __DATA,__const
.endm
.macro TYPES1 name, more:vararg
    NM "minecraft:\name"
    .ifnb \more
    TYPES1 \more
    .endif
.endm
    TYPES pigzombie, "zombified_piglin"
    TYPES villager, "villager", "wandering_trader"
    TYPES golem, "iron_golem"
    TYPES turtle, "turtle"
    TYPES wolf, "wolf"
    TYPES ocelot, "ocelot"
    TYPES cat, "cat"
    TYPES armadillo, "armadillo"
    TYPES drowned, "drowned"
    TYPES axolotl, "axolotl"
    TYPES endermite, "endermite"
    TYPES raiders, "pillager", "vindicator", "evoker", "illusioner", "witch", "ravager", "vex"
    TYPES piglins, "piglin", "piglin_brute"
    TYPES nemesis, "wither_skeleton", "wither"
    TYPES creaking, "creaking"
    TYPES shulker, "shulker"
    TYPES guardians, "guardian", "elder_guardian"
    TYPES guprey, "squid", "glow_squid", "axolotl"
Ltypelists:
    .quad Ltl_shulker, Ltn_shulker
    .quad Ltl_piglins, Ltn_piglins, Ltl_nemesis, Ltn_nemesis, Ltl_creaking, Ltn_creaking
    .quad Ltl_guardians, Ltn_guardians, Ltl_guprey, Ltn_guprey
    .quad Ltl_pigzombie, Ltn_pigzombie, Ltl_villager, Ltn_villager, Ltl_golem, Ltn_golem
    .quad Ltl_turtle, Ltn_turtle, Ltl_wolf, Ltn_wolf, Ltl_ocelot, Ltn_ocelot, Ltl_cat, Ltn_cat
    .quad Ltl_armadillo, Ltn_armadillo, Ltl_drowned, Ltn_drowned, Ltl_axolotl, Ltn_axolotl
    .quad Ltl_endermite, Ltn_endermite, Ltl_raiders, Ltn_raiders
    .quad 0, 0
.text
.include "attrweak.inc"
.include "leadweak.inc"
; without feat_misc.s, in this module's own test: the C library's sine, whose last bit may differ
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
.irp f, sin, cos
    .globl _fj_\f
    .weak_definition _fj_\f
_fj_\f:
    b _\f
.endr
; without raiders.s nobody is healed, without vehicle.s nobody rides, without sculk.s nobody hears, without entsave.s nothing was saved, without entname.s nobody has a name, and until blkgame.s has it no lid moves anybody:
; _bg_shove(LVL*, EN* or 0 the player, w2 axis 0 x 1 y 2 z, d0 how far): Entity.move by that, without the pistons' limit
.irp f, _rdr_heals, _veh_of, _veh_unlink, _ge_post, _bg_shove, _entsave_nbt, _name_copy, _name_plain, _elder_custom, _elder_home_use, _elder_home_cont, _elder_home_start, _elder_write, _elder_read, _spear_of, _spear_mob_tick, _armadillo_scared
    .globl \f
    .weak_definition \f
\f:
    mov w0, #0
    ret
.endr
; without mobgear.s every chance is the game's usual 0.085 and none is kept
.globl _gear_chance, _gear_set_chance
.weak_definition _gear_chance
.weak_definition _gear_set_chance
_gear_chance:
    FCONST s0, 0.085
    ret
_gear_set_chance:
    ret
; without spear.s nobody charges with one
hm_nospear:
    mov w0, #0
    ret
.section __DATA,__fallback
.p2align 3
    .quad 0
.irp f, _gl_spear, _gl_piglin_spear
    .globl \f
    .weak_definition \f
\f: .quad hm_nospear, 0, 0, 0, 0, 0, 0, 0
.endr
.globl _ent_ambient_fn              ; entity.s has it
.weak_definition _ent_ambient_fn
.p2align 3
_ent_ambient_fn: .quad 0
.globl _port_border, _xpl_player_id
.weak_definition _port_border
.weak_definition _xpl_player_id
_port_border: .double -29999984.0, -29999984.0, 29999984.0, 29999984.0
_xpl_player_id: .long 0x7fffffff
.text
