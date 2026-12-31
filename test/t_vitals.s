; vitals.s with the real combat, item, pack, NBT and JSON modules over the stub level and entities:
;   tools/t.sh vitals combat item pack rng jmath nbt json
; Names ending in (hz) take their numbers from Horizon's own unit tests (food.rs, damage_reduction.rs,
; effects.rs, fall_damage.rs, health and motion tests); the others are worked out by hand from the rules.
; Needs build/pack/26.4.1.pack for the names and data files; prints SKIP without it.
.include "test.inc"
.include "test/stub_vitals.s"

FN _main
    ENTER 0
    ADR x19, vt
    ADR x20, pl
    ADR x21, _stub_level
    ADR x22, iv
    mov w9, #-64                    ; the overworld's floor: the void is 64 below
    str w9, [x21, #LVL_DMINY]
    bl _jm_init
    bl Pure
    bl RecordedArmor
    bl RecordedFall
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP: no build/pack/26.4.1.pack, only the plain formulas were tested\n"
    bl _printf
    b 9f
1:  mov w0, #42
    bl _vit_seed
    mov x0, x19
    CKCALL _vit_init
    bl Experience
    bl Food
    bl Damage
    bl Death
    bl Shield
    bl Effects
    bl Falling
    bl Surroundings
    bl Using
    bl Saved
    bl RecordedLanding
    bl RecordedFood
    bl RecordedCombos
    bl RecordedMeals
    bl RecordedFights
    bl RecordedEffects
9:  CSTR x0, "vitals"
    bl _t_done
    LEAVE

; ---------------------------------------------------------------- formulas alone
.macro NEED level, want
    mov w0, #\level
    CKCALL _vit_xp_need
    IS0 "xp need", \want
.endm
.macro ARMOR dmg, armor, tough, want
    FK s0, \dmg
    FK s1, \armor
    FK s2, \tough
    CKCALL _vit_armor
    NEAR "armor", \want
.endm
.macro CALC dist, mult, safe, want
    DK d0, \dist
    FK s1, \mult
    DK d2, \safe
    CKCALL _vit_fall_calc
    IS0 "fall damage", \want
.endm
Pure:
    BEGIN
    NEED 0, 7                       ; (hz)
    NEED 14, 35
    NEED 15, 37                     ; (hz)
    NEED 29, 107
    NEED 30, 112                    ; (hz)
    NEED 31, 121
    ARMOR 20.0, 20.0, 8.0, 8.0      ; full diamond: 20 - 20 / 4 = 15 of 25
    ARMOR 10.0, 20.0, 8.0, 3.0
    ARMOR 10.0, 0.0, 0.0, 10.0
    ARMOR 100.0, 20.0, 0.0, 84.0    ; never less than a fifth of the armour
    ARMOR 4.0, 7.9, 0.0, 3.2        ; 7 whole points: 7 - 2 = 5 of 25
    FK s0, 7.5
    FK s1, 12.5
    CKCALL _vit_epf
    NEAR "enchantments (hz)", 3.75
    FK s0, 10.0
    FK s1, 40.0
    CKCALL _vit_epf
    NEAR "enchantments at most 20", 2.0
    CALC 13.0, 1.0, 3.0, 10         ; (hz)
    CALC 6.5, 1.0, 3.0, 3           ; (hz)
    CALC 3.0, 1.0, 3.0, 0
    CALC 4.0, 1.0, 3.0, 1
    CALC 23.0, 1.0, 3.0, 20
    CALC 10.0, 0.2, 3.0, 1
    END

; ---------------------------------------------------------------- experience
.macro XP points
    mov x0, x19
    ldr w1, =\points
    CKCALL _vit_xp_add
.endm
.macro LEVELS n
    mov x0, x19
    mov w1, #\n
    CKCALL _vit_xp_levels
.endm
Experience:
    BEGIN
    bl Fresh
    XP 7
    ISI "7 points: level", VT_XPLEVEL, 1
    ISF "7 points: progress", VT_XPPROG, 0.0
    XP 3
    ISF "3 of 9", VT_XPPROG, 0.3333333
    ISI "total", VT_XPTOTAL, 10
    ISI "score", VT_SCORE, 10
    XP -3
    ISI "back at level 1", VT_XPLEVEL, 1
    XP -4
    ISI "3 of 7 left: level", VT_XPLEVEL, 0
    ISF "3 of 7 left", VT_XPPROG, 0.4285714
    XP -100
    ISI "never below 0", VT_XPTOTAL, 0
    ISI "never below level 0", VT_XPLEVEL, 0
    ISF "nor its progress", VT_XPPROG, 0.0
    bl Fresh
    LEVELS 14
    mov x0, x19
    CKCALL _vit_xp_reward
    IS0 "reward", 98
    LEVELS 1
    mov x0, x19
    CKCALL _vit_xp_reward
    IS0 "reward at most 100", 100
    LEVELS -20
    ISI "levels below 0", VT_XPLEVEL, 0
    ; the level-up sound: only over 100 ticks after the last (hz)
    bl Fresh
    TICKS 100
    ADR x23, _stub_calls
    str wzr, [x23, #4]
    LEVELS 5
    ldr w24, [x23, #4]
    IS "tick 100: silent", w24, 0
    TICKS 1
    str wzr, [x23, #4]
    LEVELS 5
    ldr w24, [x23, #4]
    IS "tick 101: sounds", w24, 1
    LEVELS 5
    ldr w24, [x23, #4]
    IS "not twice", w24, 1
    END

; ---------------------------------------------------------------- hunger
.macro EXHAUST v
    mov x0, x19
    FK s0, \v
    CKCALL _vit_exhaust
.endm
.macro FTICKS n
    mov w23, #\n
33: mov x0, x19
    CKCALL _vit_food_tick
    subs w23, w23, #1
    b.ne 33b
.endm
Food:
    BEGIN
    bl Fresh
    ISI "food at first (hz)", VT_FOOD, 20
    ISF "saturation at first (hz)", VT_SAT, 5.0
    EXHAUST 4.5
    FTICKS 1
    ISF "exhaustion used", VT_EXH, 0.5
    ISF "takes saturation", VT_SAT, 4.0
    SETF VT_SAT, 0.0
    EXHAUST 4.0
    FTICKS 1
    ISI "then food", VT_FOOD, 19
    EXHAUST 100.0
    ISF "at most 40 (hz)", VT_EXH, 40.0
    mov w9, #GM_CREATIVE
    str w9, [x20, #PL_MODE]
    SETF VT_EXH, 0.0
    EXHAUST 1.0
    ISF "creative never tires", VT_EXH, 0.0
    ; healing, fast: every 10 ticks, saturation / 6
    bl Fresh
    SETF VT_HEALTH, 10.0
    FTICKS 9
    ISF "not yet", VT_HEALTH, 10.0
    FTICKS 1
    ISF "fast healing", VT_HEALTH, 10.8333333
    ISF "costs its saturation", VT_EXH, 5.0
    ; slow: every 80 ticks from 18 food
    bl Fresh
    SETF VT_HEALTH, 10.0
    SETF VT_SAT, 0.0
    SETI VT_FOOD, 18
    FTICKS 80
    ISF "slow healing", VT_HEALTH, 11.0
    ISF "costs 6", VT_EXH, 6.0
    SETI VT_FOOD, 17
    SETF VT_EXH, 0.0
    FTICKS 200
    ISF "none at 17", VT_HEALTH, 11.0
    bl Fresh
    SETF VT_HEALTH, 10.0
    mov w0, #2
    bl _vit_rules
    FTICKS 100
    ISF "game rule off", VT_HEALTH, 10.0
    ; starving
.macro STARVE diff, health, want
    bl Fresh
    DIFF \diff
    SETI VT_FOOD, 0
    SETF VT_SAT, 0.0
    SETF VT_HEALTH, \health
    FTICKS 80
    ISF "starving, difficulty \diff", VT_HEALTH, \want
.endm
    STARVE 1, 20.0, 19.0
    STARVE 1, 10.0, 10.0
    STARVE 2, 10.0, 9.0
    STARVE 2, 1.0, 1.0
    STARVE 3, 1.0, 0.0
    ; peaceful: a heart half and saturation every second, food twice
    bl Fresh
    DIFF 0
    SETF VT_HEALTH, 10.0
    SETI VT_FOOD, 10
    SETF VT_SAT, 0.0
    TICKS 20
    ISF "peaceful health", VT_HEALTH, 11.0
    ISI "peaceful food", VT_FOOD, 12
    ISF "peaceful saturation", VT_SAT, 1.0
    ; walking about
    bl Fresh
    FLAGS PF_GROUND|PF_SPRINT
    fmov d0, #1.5
    str d0, [x20, #PL_POS]
    TICKS 1
    ISF "a block of sprinting", VT_EXH, 0.1
    bl Fresh
    FLAGS PF_GROUND
    fmov d0, #1.5
    str d0, [x20, #PL_POS]
    TICKS 1
    ISF "walking is free", VT_EXH, 0.0
    FLAGS PF_INWATER
    fmov d0, #3.5
    str d0, [x20, #PL_POS]
    TICKS 1
    ISF "2 blocks of wading", VT_EXH, 0.02
    bl Fresh
    FLAGS PF_GROUND
    TICKS 1
    FLAGS 0
    mov w9, #IN_JUMP
    str w9, [x20, #PL_INPUT]
    DK d0, 60.42
    str d0, [x20, #PL_POS+8]
    TICKS 1
    ISF "a jump", VT_EXH, 0.05
    TICKS 1
    ISF "only once", VT_EXH, 0.05
    END

; ---------------------------------------------------------------- damage
Damage:
    BEGIN
    bl Fresh
    HURT generic, 5.0
    IS0 "a hit counts", 1
    ISF "5 of 20", VT_HEALTH, 15.0
    ISI "hurt time", VT_HURTTIME, 10
    ISI "protected for 20", VT_INVUL, 20
    HURT generic, 3.0
    IS0 "a weaker one does not", 0
    HURT generic, 7.0
    IS0 "a stronger one does", 1
    ISF "by the difference", VT_HEALTH, 13.0
    SETI VT_INVUL, 10
    HURT generic, 3.0
    ISF "in full after 10 ticks", VT_HEALTH, 10.0
    ldr s0, [x20, #PL_HEALTH]
    NEAR "the HUD's health follows", 10.0
    ; difficulty
.macro SCALED diff, want
    bl Fresh
    DIFF \diff
    fmov d0, #3.5
    fmov d1, #0.5
    bl Foe
    ADR x23, foe
    HURT mob_attack, 4.0, x23
    ISF "a zombie's 4, difficulty \diff", VT_HEALTH, \want
.endm
    SCALED 0, 20.0
    SCALED 1, 17.0
    SCALED 2, 16.0
    SCALED 3, 14.0
    ISF "being hit tires", VT_EXH, 0.1
    ; knockback from 3 blocks along x, on the ground (hz)
    bl Fresh
    FLAGS PF_GROUND
    fmov d0, #3.5
    fmov d1, #0.5
    bl Foe
    ADR x23, foe
    HURT mob_attack, 4.0, x23
    ldr d0, [x20, #PL_VEL]
    NEARD "pushed back", -0.4
    ldr d0, [x20, #PL_VEL+8]
    NEARD "and up", 0.4
    ldr d0, [x20, #PL_VEL+16]
    NEARD "not sideways", 0.0
    ; armour: 10 against full diamond leaves 3, each piece wears 10 / 4
    bl Fresh
    ITEM 36, diamond_boots, 1
    ITEM 37, diamond_leggings, 1
    ITEM 38, diamond_chestplate, 1
    ITEM 39, diamond_helmet, 1
    mov x0, x19
    mov w1, #8
    CKCALL _vit_attr
    NEARD "armour points", 20.0
    mov x0, x19
    mov w1, #9
    CKCALL _vit_attr
    NEARD "toughness", 8.0
    HURT mob_attack, 10.0
    ISF "behind diamond", VT_HEALTH, 17.0
    ldr w24, [x22, #36*SK_SIZE+SK_DAMAGE]
    IS "boots worn", w24, 2
    ldr w24, [x22, #39*SK_SIZE+SK_DAMAGE]
    IS "helmet worn", w24, 2
    SETI VT_INVUL, 0
    HURT drown, 2.0
    ISF "drowning goes past it", VT_HEALTH, 15.0
    ldr w24, [x22, #36*SK_SIZE+SK_DAMAGE]
    IS "without wear", w24, 2
    ; enchantments and resistance (hz)
    bl Fresh
    SETF VT_HEALTH, 10.0
    ITEM 38, iron_chestplate, 1
    ENCH 38, fire_protection, 4
    HURT on_fire, 2.0
    ISF "Fire Protection IV (hz)", VT_HEALTH, 8.64
    SETI VT_INVUL, 0
    SETF VT_HEALTH, 10.0
    HURT magic, 2.0
    ISF "not against magic", VT_HEALTH, 8.0
    bl Fresh
    ITEM 36, iron_boots, 1
    ENCH 36, feather_falling, 4
    HURT fall, 17.0
    ISF "Feather Falling IV", VT_HEALTH, 11.16
    bl Fresh
    EFF resistance, 0, 100
    HURT magic, 2.0
    ISF "Resistance (hz)", VT_HEALTH, 18.4
    bl Fresh
    EFF resistance, 4, 100
    HURT generic, 9.0
    ISF "Resistance V", VT_HEALTH, 20.0
    bl Fresh
    EFF fire_resistance, 0, 100
    HURT lava, 4.0
    IS0 "Fire Resistance", 0
    ; absorption first
    bl Fresh
    EFF absorption, 0, 100
    ISF "a row of yellow hearts", VT_ABSORB, 4.0
    HURT generic, 5.0
    ISF "go first", VT_ABSORB, 0.0
    ISF "then the red", VT_HEALTH, 19.0
    TICKS 1
    AMP absorption
    IS0 "the effect ends with them", -1
    ; creative
    bl Fresh
    mov w9, #GM_CREATIVE
    str w9, [x20, #PL_MODE]
    HURT generic, 5.0
    IS0 "creative", 0
    HURT out_of_world, 5.0
    IS0 "but not from the void", 1
    bl Fresh
    mov w0, #4
    bl _vit_rules
    HURT fall, 5.0
    IS0 "fall damage off", 0
    END

; ---------------------------------------------------------------- dying
Death:
    BEGIN
    bl Fresh
    ITEM 0, stone, 5
    ITEM 9, dirt, 2
    ITEM 36, iron_boots, 1
    ITEM 40, bread, 3
    ITEM 5, diamond_sword, 1
    ENCH 5, vanishing_curse, 1
    LEVELS 3
    EFF speed, 0, 1000
    HURT generic, 100.0
    IS0 "deadly", 1
    ISF "dead", VT_HEALTH, 0.0
    ISI "effects gone", VT_NEFF, 0
    ADR x23, _sv_drops
    ldr w24, [x23]
    IS "stacks dropped", w24, 4
    ADR x23, _sv_drop
    ldr w24, [x23, #4]
    IS "the first is whole", w24, 5
    ldr w24, [x23, #3*8+4]
    IS "the offhand is last", w24, 3
    ADR x23, _sv_dropen
    ldr w24, [x23, #EN_PICKUP]
    IS "2 seconds before pickup", w24, 40
    ldr d0, [x23, #EN_POS+8]
    NEARD "from below the eyes", 61.31999998
    ldr d0, [x23, #EN_VEL+8]
    NEARD "upwards", 0.2
    ldr w24, [x22, #5*SK_SIZE+SK_COUNT]
    IS "the cursed sword vanished", w24, 0
    HURT generic, 5.0
    IS0 "only once", 0
    TICKS 30
    ISI "death time", VT_DEATHTIME, 20
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:generic"
    bl _reg_find
    ldr w9, [x19, #VT_CAUSE]
    cmp w0, w9
    cset w0, eq
    CHECK "cause", x9
    mov w0, w9
    ldr w0, [x19, #VT_CAUSE]
    CKCALL _vit_cause
    CSTR x1, "generic"
    bl _strcmp
    IS0 "its message", 0
    mov x0, x19
    mov x1, x20
    CKCALL _vit_respawn
    IS0 "no spawn of their own", 0
    ISF "alive again", VT_HEALTH, 20.0
    ISI "without levels", VT_XPLEVEL, 0
    ; keep inventory
    bl Fresh
    mov w0, #1
    bl _vit_rules
    ITEM 0, stone, 5
    LEVELS 3
    HURT generic, 100.0
    ADR x23, _sv_drops
    ldr w24, [x23]
    IS "nothing dropped", w24, 0
    mov x0, x19
    mov x1, x20
    CKCALL _vit_respawn
    ISI "levels kept", VT_XPLEVEL, 3
    ; totem
    bl Fresh
    ITEM 40, totem_of_undying, 1
    HURT generic, 100.0
    ISF "saved with half a heart", VT_HEALTH, 1.0
    ldr w24, [x22, #40*SK_SIZE+SK_COUNT]
    IS "the totem is used up", w24, 0
    ISI "three effects", VT_NEFF, 3
    AMP regeneration
    IS0 "Regeneration II", 1
    ISI "for 45 s", VT_EFF+EI_DUR, 900
    ISF "absorption", VT_ABSORB, 8.0
    bl Fresh
    ITEM 40, totem_of_undying, 1
    HURT out_of_world, 100.0
    ISF "not from the void", VT_HEALTH, 0.0
    END

; ---------------------------------------------------------------- shield
Shield:
    BEGIN
    bl Fresh
    DIFF 1
    ITEM 40, shield, 1
    fmov d0, #0.5
    fmov d1, #3.5
    bl Foe                          ; in front: yaw 0 looks along +z
    ADR x23, foe
    mov x0, x19
    mov w1, #1
    CKCALL _vit_use_start
    IS0 "raised", 1
    TICKS 4
    HURT mob_attack, 4.0, x23
    IS0 "not up after 4 ticks", 1
    SETF VT_HEALTH, 20.0
    SETI VT_INVUL, 0
    TICKS 1
    str xzr, [x20, #PL_VEL+16]
    HURT mob_attack, 4.0, x23
    IS0 "blocked after 5 (hz)", 0
    ISF "no harm (hz)", VT_HEALTH, 20.0
    ldr w24, [x22, #40*SK_SIZE+SK_DAMAGE]
    IS "the shield wears 1 + 3 (hz)", w24, 4
    ldr d0, [x20, #PL_VEL+16]
    NEARD "no push (hz)", 0.0
    SETI VT_INVUL, 0
    fmov d0, #0.5
    fmov d1, #-3.5
    bl Foe
    HURT mob_attack, 4.0, x23
    IS0 "from behind (hz)", 1
    ISF "hurts", VT_HEALTH, 17.0
    ldr w24, [x22, #40*SK_SIZE+SK_DAMAGE]
    IS "no wear (hz)", w24, 4
    ; an axe
    SETI VT_INVUL, 0
    fmov d0, #0.5
    fmov d1, #3.5
    bl Foe
    CSTR x0, "minecraft:iron_axe"
    bl _item_find
    mov w9, #1
    str w0, [x23, #EN_EQUIP]
    str w9, [x23, #EN_EQUIP+SK_COUNT]
    HURT mob_attack, 4.0, x23
    IS0 "an axe is blocked too", 0
    bl _vit_using
    IS0 "but it lowers the shield", 0
    TICKS 99
    mov x0, x19
    mov w1, #1
    CKCALL _vit_use_start
    IS0 "for 5 s", 0
    TICKS 1
    mov x0, x19
    mov w1, #1
    CKCALL _vit_use_start
    IS0 "then up again", 1
    TICKS 5
    SETI VT_INVUL, 0
    HURT magic, 4.0
    IS0 "magic has no direction", 1
    END

; ---------------------------------------------------------------- effects
.macro FIRST name, amp, dur
    ISI "\name amplifier", VT_EFF+EI_AMP, \amp
    ISI "\name duration", VT_EFF+EI_DUR, \dur
.endm
.macro ATTR which, name, want
    mov x0, x19
    mov w1, #\which
    CKCALL _vit_attr
    NEARD "\name", \want
.endm
.macro INSTANT name, amp, scale
    CSTR x0, "minecraft:\name"
    bl _eff_find
    mov w1, w0
    mov x0, x19
    mov w2, #\amp
    fmov d0, #\scale
    CKCALL _vit_effect_instant
.endm
Effects:
    BEGIN
    ; the merge rule, tables of effects.rs
    bl Fresh
    SETI VT_FOOD, 17
    EFF poison, 0, 600
    IS0 "new", 1
    EFF poison, 1, 120
    IS0 "stronger", 1
    FIRST "stronger on top (hz)", 1, 120
    TICKS 120
    FIRST "the longer one is back (hz)", 0, 480
    bl Fresh
    EFF speed, 0, 9600
    EFF speed, 1, 1800
    FIRST "Speed II (hz)", 1, 1800
    TICKS 1800
    FIRST "Speed I (hz)", 0, 7800
    EFF speed, 0, 100
    IS0 "shorter changes nothing (hz)", 0
    bl Fresh
    EFF speed, 0, 100
    EFF speed, 0, 200
    IS0 "longer (hz)", 1
    EFF speed, 0, 50
    IS0 "shorter (hz)", 0
    FIRST "kept", 0, 200
    EFF speed, 1, 100
    EFF speed, 0, 300               ; goes behind the stronger one
    IS0 "weaker and longer is hidden", 0
    FIRST "still Speed II", 1, 100
    TICKS 100
    FIRST "then the longest", 0, 200
    ISI "one effect", VT_NEFF, 1
    bl Fresh
    EFF darkness, 0, 600, 0
    EFF darkness, 0, 100, 6
    IS0 "flags alone change it (hz)", 1
    ISI "its flags (hz)", VT_EFF+EI_FLAGS, 6
    bl Fresh
    EFF speed, 0, -1
    EFF speed, 0, 100
    IS0 "nothing outlasts forever", 0
    TICKS 200
    FIRST "forever", 0, -1
    ; two at once, the first ends
    bl Fresh
    EFF speed, 2, 10
    EFF luck, 1, 20
    TICKS 10
    ISI "one left", VT_NEFF, 1
    AMP luck
    IS0 "the other one", 1
    FIRST "in the first place", 1, 10
    ; what they do
    bl Fresh
    SETI VT_FOOD, 17
    SETF VT_HEALTH, 1.0
    EFF regeneration, 0, 900
    TICKS 900
    ISF "18 heals (hz)", VT_HEALTH, 19.0
    bl Fresh
    SETI VT_FOOD, 17
    EFF poison, 1, 216
    TICKS 216
    ISF "poison every 12 ticks (hz)", VT_HEALTH, 2.0
    EFF poison, 1, 216
    TICKS 100
    ISF "never kills", VT_HEALTH, 1.0
    EFF wither, 0, 81
    TICKS 80
    ISF "wither does", VT_HEALTH, 0.0
    bl Fresh
    EFF hunger, 0, 100
    TICKS 100
    ISF "hunger", VT_EXH, 0.5
    bl Fresh
    SETI VT_FOOD, 10
    SETF VT_SAT, 0.0
    EFF saturation, 0, 1
    ISI "not yet: it acts with the other effects", VT_FOOD, 10
    mov x0, x19
    mov x1, x20
    mov x2, x21
    CKCALL _vit_pre
    ISI "saturation feeds 1", VT_FOOD, 11
    ISF "and 2", VT_SAT, 2.0
    bl Fresh
    SETF VT_HEALTH, 5.0
    INSTANT instant_health, 1, 0.5
    ISF "half of Healing II (hz)", VT_HEALTH, 9.0
    INSTANT instant_health, 32, 1.0
    ISF "shift by 32 (hz)", VT_HEALTH, 13.0
    INSTANT instant_health, 29, 1.0
    ISF "shift into the sign (hz)", VT_HEALTH, 13.0
    INSTANT instant_damage, 33, 1.0
    ISF "Harming (hz)", VT_HEALTH, 1.0
    ; attributes
    bl Fresh
    EFF speed, 1, 100
    ATTR 0, "Speed II", 1.4
    EFF slowness, 0, 100
    ATTR 0, "and Slowness", 1.19
    EFF haste, 1, 100
    ATTR 7, "Haste II digs (hz)", 1.4
    ATTR 1, "and swings", 4.8
    EFF mining_fatigue, 0, 100
    ATTR 7, "Fatigue", 0.42
    EFF strength, 1, 100
    ATTR 2, "Strength II", 7.0
    EFF weakness, 1, 100
    ATTR 2, "and Weakness II", 0.0
    EFF jump_boost, 1, 100
    ATTR 5, "Jump Boost II", 5.0
    EFF luck, 1, 100
    EFF unluck, 0, 100
    ATTR 6, "luck", 1.0
    EFF health_boost, 0, 20
    ATTR 3, "health boost", 24.0
    mov x0, x19
    FK s0, 50.0
    CKCALL _vit_heal
    ISF "two more hearts", VT_HEALTH, 24.0
    TICKS 20
    ISF "gone again", VT_HEALTH, 20.0
    END

; ---------------------------------------------------------------- falling
.macro LANDS state, dist, want
    bl Fresh
    LAND "\state", \dist
    ISF "landing on \state", VT_HEALTH, \want
.endm
Falling:
    BEGIN
    LANDS "stone", 10.0, 13.0
    LANDS "hay_block", 10.0, 19.0
    LANDS "honey_block", 13.0, 18.0
    LANDS "slime_block", 50.0, 20.0
    LANDS "powder_snow", 50.0, 20.0
    LANDS "pointed_dripstone[thickness=tip,vertical_direction=up]", 5.0, 11.0
    LANDS "pointed_dripstone[thickness=tip,vertical_direction=down]", 5.0, 18.0
    LANDS "farmland", 10.0, 13.0
    CSTR x0, "minecraft:dirt"
    bl _st_find
    mov w23, w0
    mov x0, x21
    mov w1, #0
    mov w2, #59
    mov w3, #0
    bl _lvl_get
    cmp w0, w23
    cset w0, eq
    CHECK "farmland is trampled", #0
    bl Fresh
    mov w9, #IN_SNEAK
    str w9, [x20, #PL_INPUT]
    LAND "slime_block", 10.0
    ISF "sneaking on slime: no bounce, no damage either", VT_HEALTH, 20.0
    CSTR x0, "mcasm/bounce"
    mov x1, #0
    bl _json_file
    cbz x0, 2f                      ; an older pack
    LANDS "red_bed[facing=north,occupied=false,part=foot]", 10.0, 18.0
    LANDS "shelf_mushroom", 10.0, 18.0
2:
    ; a wind burst from y 64, down to 60 (hz)
    bl Fresh
    POSY 60.0
    DK d0, 64.0
    CKCALL _vit_impulse
    LAND "stone", 10.5
    ISF "only below the burst (hz)", VT_HEALTH, 19.0
    ; a whole fall: 10 ticks of 1 block, then the ground
    bl Fresh
    BLOCK stone, 0, 49, 0
    mov w23, #10
1:  ldr d0, [x20, #PL_POS+8]
    fmov d1, #1.0
    fsub d0, d0, d1
    str d0, [x20, #PL_POS+8]
    cmp w23, #1
    cset w9, eq
    str w9, [x20, #PL_FLAGS]
    ISF "unhurt on the way", VT_HEALTH, 20.0
    TICKS 1
    subs w23, w23, #1
    b.ne 1b
    ISF "10 blocks", VT_HEALTH, 13.0
    CKCALL _vit_fall
    NEARD "forgotten", 0.0
    ; into water, and with Slow Falling
    bl Fresh
    BLOCK stone, 0, 53, 0
    POSY 54.0
    DK d0, 74.0
    str d0, [x20, #PL_PREV+8]
    FLAGS PF_GROUND|PF_INWATER
    TICKS 1
    ISF "into water", VT_HEALTH, 20.0
    bl Fresh
    POSY 54.0
    DK d0, 74.0
    str d0, [x20, #PL_PREV+8]
    TICKS 1
    CKCALL _vit_fall
    NEARD "fell 20", 20.0
    EFF slow_falling, 0, 100
    TICKS 1
    CKCALL _vit_fall
    NEARD "Slow Falling", 0.0
    ; past honey: only player.s knows whether it slid (GB_HONEY, bit 2)
    bl Fresh
    BLOCK honey_block, 1, 54, 0
    DK d0, 0.76
    str d0, [x20, #PL_POS]
    str d0, [x20, #PL_PREV]
    POSY 54.0
    DK d0, 74.0
    str d0, [x20, #PL_PREV+8]
    TICKS 1
    CKCALL _vit_fall
    NEARD "past honey without a slide", 20.0
    mov w9, #4
    strb w9, [x20, #PL_GLIDEBITS]
    DK d0, 55.0
    str d0, [x20, #PL_PREV+8]
    TICKS 1
    CKCALL _vit_fall
    NEARD "slid down honey", 0.0
    strb wzr, [x20, #PL_GLIDEBITS]
    ; onto the edge of a fence: the carrier is a layer down and beside
    bl Fresh
    BLOCK hay_block, 1, 59, 0
    DK d0, 0.9
    str d0, [x20, #PL_POS]
    str d0, [x20, #PL_PREV]
    DK d0, 70.0
    str d0, [x20, #PL_PREV+8]
    FLAGS PF_GROUND
    TICKS 1
    ISF "the edge of a hay bale", VT_HEALTH, 19.0
    END

; ---------------------------------------------------------------- surroundings
.macro TOUCH block, ticks, want
    bl Fresh
    SETI VT_FOOD, 17
    BLOCK "\block", 0, 60, 0
    TICKS \ticks
    ISF "touching \block", VT_HEALTH, \want
.endm
Surroundings:
    BEGIN
    ; breath
    bl Fresh
    SETI VT_FOOD, 17
    FLAGS PF_INWATER|PF_EYEWATER
    TICKS 300
    ISI "out of air", VT_AIR, 0
    TICKS 19
    ISF "not yet drowning", VT_HEALTH, 20.0
    TICKS 1
    ISF "drowning", VT_HEALTH, 18.0
    ISI "in turns of 20", VT_AIR, 0
    TICKS 20
    ISF "again", VT_HEALTH, 16.0
    FLAGS 0
    TICKS 10
    ISI "4 a tick back", VT_AIR, 40
    TICKS 65
    ISI "full", VT_AIR, 300
    FLAGS PF_INWATER|PF_EYEWATER
    EFF water_breathing, 0, 100
    TICKS 50
    ISI "Water Breathing", VT_AIR, 300
    ; lava and fire
    bl Fresh
    SETI VT_FOOD, 17
    FLAGS PF_INLAVA
    TICKS 1
    ISF "lava", VT_HEALTH, 16.0
    ISI "burning", VT_FIRE, 300
    bl Fresh
    SETI VT_FOOD, 17
    SETI VT_FIRE, 100
    TICKS 100
    ISF "5 s of fire", VT_HEALTH, 15.0
    ISI "out", VT_FIRE, -20
    SETI VT_FIRE, 50
    FLAGS PF_INWATER
    TICKS 1
    ISI "water puts it out", VT_FIRE, -20
    bl Fresh
    BLOCK fire, 0, 60, 0
    TICKS 19
    ISI "19 ticks in fire (hz)", VT_FIRE, -1
    TICKS 1
    ISI "the 20th lights (hz)", VT_FIRE, 160
    ; Fire Protection IV shortens it to 0.4 (hz)
    bl Fresh
    ITEM 38, iron_chestplate, 1
    ENCH 38, fire_protection, 4
    BLOCK fire, 0, 60, 0
    TICKS 20
    ISI "Fire Protection IV (hz)", VT_FIRE, 64
    ; frost
    bl Fresh
    SETI VT_FOOD, 17
    BLOCK powder_snow, 0, 60, 0
    TICKS 100
    ISI "freezing", VT_FROZEN, 100
    TICKS 59
    ISI "frozen", VT_FROZEN, 140
    ISF "no harm yet", VT_HEALTH, 20.0
    TICKS 1
    ISF "every 40 ticks", VT_HEALTH, 19.0
    BLOCK air, 0, 60, 0
    TICKS 10
    ISI "thaws twice as fast", VT_FROZEN, 120
    bl Fresh
    ITEM 36, leather_boots, 1
    BLOCK powder_snow, 0, 60, 0
    TICKS 100
    ISI "leather", VT_FROZEN, 0
    ; blocks
    TOUCH "cactus", 1, 19.0
    TOUCH "campfire", 1, 19.0
    TOUCH "soul_campfire", 1, 18.0
    TOUCH "campfire[lit=false]", 1, 20.0
    TOUCH "fire", 1, 19.0
    TOUCH "soul_fire", 1, 18.0
    TOUCH "sweet_berry_bush[age=3]", 5, 20.0
    TOUCH "lava_cauldron", 1, 16.0
    ; the rose puts Wither back to 40 ticks every tick and 40 is a beat (effects act before they count
    ; down, hw/status_effect.rs tick_server), so only the 10 ticks after a hit protect: ticks 2, 12, 22, 32
    TOUCH "wither_rose", 41, 16.0
    bl Fresh
    BLOCK "sweet_berry_bush[age=3]", 0, 60, 0
    DK d0, 0.6
    str d0, [x20, #PL_POS]
    TICKS 1
    ISF "moving through berries", VT_HEALTH, 19.0
    bl Fresh
    BLOCK magma_block, 0, 59, 0
    FLAGS PF_GROUND
    TICKS 1
    ISF "magma", VT_HEALTH, 19.0
    bl Fresh
    BLOCK magma_block, 0, 59, 0
    FLAGS PF_GROUND
    mov w9, #IN_SNEAK
    str w9, [x20, #PL_INPUT]
    TICKS 1
    ISF "sneaking on magma", VT_HEALTH, 20.0
    bl Fresh
    BLOCK stone, 0, 61, 0
    TICKS 1
    ISF "in a wall", VT_HEALTH, 19.0
    bl Fresh
    BLOCK glass, 0, 61, 0
    TICKS 1
    ISF "in glass", VT_HEALTH, 20.0
    bl Fresh
    POSY -128.5
    TICKS 1
    ISF "the void (hz)", VT_HEALTH, 16.0
    bl Fresh
    POSY -64.5
    TICKS 1
    ISF "not yet the void (hz)", VT_HEALTH, 20.0
    ; the turtle shell
    bl Fresh
    ITEM 39, turtle_helmet, 1
    TICKS 1
    AMP water_breathing
    IS0 "turtle shell", 0
    FLAGS PF_INWATER|PF_EYEWATER
    TICKS 199
    AMP water_breathing
    IS0 "10 s under water", 0
    TICKS 1
    AMP water_breathing
    IS0 "then over", -1
    END

; ---------------------------------------------------------------- eating and drinking
.macro START hand
    mov x0, x19
    mov w1, #\hand
    CKCALL _vit_use_start
.endm
Using:
    BEGIN
    bl Fresh
    ITEM 0, bread, 2
    SETI VT_FOOD, 10
    SETF VT_SAT, 0.0
    START 0
    IS0 "bread", 1
    TICKS 31
    ISI "not yet", VT_FOOD, 10
    TICKS 1
    ISI "eaten", VT_FOOD, 15
    ISF "its saturation", VT_SAT, 6.0
    ldr w24, [x22, #SK_COUNT]
    IS "one less", w24, 1
    ADR x23, _stub_calls
    ldr w24, [x23, #4]
    ; bites at 24, 20, 16, 12, 8, 4 left, then the last bite, the swallow and the burp
    IS "sounds", w24, 9
    bl _vit_using
    IS0 "done", 0
    SETI VT_FOOD, 20
    START 0
    IS0 "full up", 0
    ITEM 0, golden_apple, 1
    START 0
    IS0 "golden apples always", 1
    TICKS 32
    AMP regeneration
    IS0 "Regeneration II (hz)", 1
    ISF "absorption", VT_ABSORB, 4.0
    ldr w24, [x22, #SK_COUNT]
    IS "none left", w24, 0
    ; another item in the hand stops it
    bl Fresh
    ITEM 0, golden_apple, 1
    START 0
    TICKS 20
    ITEM 0, stone, 1
    TICKS 1
    bl _vit_using
    IS0 "stopped", 0
    ; soup leaves its bowl, a potion its bottle
    bl Fresh
    SETI VT_FOOD, 10
    ITEM 0, mushroom_stew, 1
    START 0
    TICKS 32
    CSTR x0, "minecraft:bowl"
    bl _item_find
    ldr w9, [x22, #SK_ITEM]
    cmp w0, w9
    cset w0, eq
    CHECK "bowl", x9
    ITEM 40, potion, 1
    add x0, x22, #40*SK_SIZE
    CSTR x1, "minecraft:long_swiftness"
    bl _sv_potion
    START 1
    IS0 "potion", 1
    TICKS 32
    CSTR x0, "minecraft:glass_bottle"
    bl _item_find
    ldr w9, [x22, #40*SK_SIZE+SK_ITEM]
    cmp w0, w9
    cset w0, eq
    CHECK "bottle", x9
    FIRST "Swiftness, long (hz)", 0, 9600
    ; milk, honey, chorus fruit
    EFF poison, 0, 100
    ITEM 1, honey_bottle, 1
    mov w9, #1
    str w9, [x22, #IV_SELECTED]
    START 0
    TICKS 40
    AMP poison
    IS0 "honey cures poison", -1
    AMP speed
    IS0 "only that", 0
    ITEM 1, milk_bucket, 1
    START 0
    TICKS 32
    ISI "milk cures all", VT_NEFF, 0
    ITEM 1, chorus_fruit, 1
    START 0
    TICKS 32
    CKCALL _vit_teleport
    NEAR "chorus fruit", 16.0
    CKCALL _vit_teleport
    NEAR "once", 0.0
    ; a bow is only drawn
    ITEM 1, bow, 1
    START 0
    IS0 "bow", 1
    TICKS 15
    mov x0, x19
    CKCALL _vit_use_stop
    IS0 "ticks drawn", 15
    mov x0, x19
    CKCALL _vit_use_stop
    IS0 "then none", 0
    END

; ---------------------------------------------------------------- the save
.macro KEY name, type, want         ; an integer field of the written compound
    ADR x0, nv2
    ADR x1, nv
    CSTR x2, "\name"
    bl _nbtr_get
    IS0 "\name type", \type
    ADR x0, nv2
    bl _nbtr_int
    IS0 "\name", \want
.endm
Saved:
    BEGIN
    bl Fresh
    SETF VT_HEALTH, 7.5
    SETI VT_FOOD, 13
    SETF VT_SAT, 2.5
    SETF VT_EXH, 1.25
    SETI VT_FOODTIMER, 44
    SETI VT_AIR, 123
    SETI VT_FIRE, 77
    SETI VT_FROZEN, 9
    SETI VT_XPLEVEL, 12
    SETF VT_XPPROG, 0.625
    SETI VT_XPTOTAL, 333
    SETI VT_SCORE, 444
    ldr w9, =-17
    mov w10, #70
    add x11, x19, #VT_SPAWN
    stp w9, w10, [x11]
    mov w9, #5
    mov w10, #1
    stp w9, w10, [x11, #8]
    EFF speed, 0, 9600
    EFF speed, 1, 1800
    EFF absorption, 1, 500, 0
    SETF VT_ABSORB, 3.0
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x9, _vit_lastdeath
    mov w10, #2                     ; in the nether
    mov w11, #-77
    stp w10, w11, [x9]
    mov w10, #31
    mov w11, #1234
    stp w10, w11, [x9, #8]
    ADR x0, nw
    mov x1, x19
    CKCALL _vit_nbt_write
    ADR x0, nw
    bl _nbtw_end
    ADR x9, nw
    ldp x1, x2, [x9]
    ADR x0, nv
    bl _nbtr_root
    IS0 "readable", 1
    ADR x9, _vit_lastdeath
    stp xzr, xzr, [x9]
    KEY "foodLevel", 3, 13
    KEY "foodTickTimer", 3, 44
    KEY "XpLevel", 3, 12
    KEY "XpTotal", 3, 333
    KEY "Score", 3, 444
    KEY "Air", 2, 123
    KEY "Fire", 2, 77
    KEY "HurtTime", 2, 0
    KEY "TicksFrozen", 3, 9
    ADR x0, nv2
    ADR x1, nv
    CSTR x2, "invulnerable_time"
    bl _nbtr_get
    IS0 "left out at 0", 0
    ADR x0, nv2
    ADR x1, nv
    CSTR x2, "Health"
    bl _nbtr_get
    IS0 "Health is a float", 5
    ; into a new player
    bl Fresh
    str wzr, [x19, #VT_SPAWN+12]
    mov x0, x19
    ADR x1, nv
    CKCALL _vit_nbt_read
    ADR x9, _vit_lastdeath
    ldp w24, w25, [x9]
    ldp w26, w27, [x9, #8]
    IS "death dimension", w24, 2
    IS "death x", w25, -77
    IS "death y", w26, 31
    IS "death z", w27, 1234
    ISF "health back", VT_HEALTH, 7.5
    ISF "absorption back", VT_ABSORB, 3.0
    ISI "food back", VT_FOOD, 13
    ISF "saturation back", VT_SAT, 2.5
    ISF "exhaustion back", VT_EXH, 1.25
    ISI "air back", VT_AIR, 123
    ISI "fire back", VT_FIRE, 77
    ISF "progress back", VT_XPPROG, 0.625
    ldr w24, [x19, #VT_SPAWN]
    IS "spawn x", w24, -17
    ldr w24, [x19, #VT_SPAWN+8]
    IS "spawn z", w24, 5
    ldr w24, [x19, #VT_SPAWN+12]
    IS "has a spawn", w24, 1
    ISI "two effects back", VT_NEFF, 2
    FIRST "Speed II back", 1, 1800
    ISI "its flags back", VT_EFF+EI_FLAGS, 6
    ISI "no particles", VT_EFF+EI_SIZE+EI_FLAGS, 0
    SETI VT_FIRE, 0
    TICKS 1800
    FIRST "the hidden one back", 0, 7800
    ; an empty compound is a new player
    ADR x0, nw
    bl _nbtw_free
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, nw
    bl _nbtw_end
    ADR x9, nw
    ldp x1, x2, [x9]
    ADR x0, nv
    bl _nbtr_root
    mov x0, x19
    ADR x1, nv
    CKCALL _vit_nbt_read
    ISF "health 20", VT_HEALTH, 20.0
    ISI "food 20", VT_FOOD, 20
    ISF "saturation 5", VT_SAT, 5.0
    ISI "air 300", VT_AIR, 300
    ISI "fire -20", VT_FIRE, -20
    ISI "no effects", VT_NEFF, 0
    ISI "no spawn", VT_SPAWN+12, 0
    ADR x9, _vit_lastdeath
    ldr w24, [x9]
    IS "no death", w24, 0
    END

; ---------------------------------------------------------------- Horizon's recordings
; The first vit_armor.bin, of the recorder's first version: f32 damage, armor, toughness, protection, after armor, after magic; every record, every bit
RecordedArmor:
    ENTER 0
    CSTR x0, "build/t_vitals/first/vit_armor.bin"
    mov w1, #24
    mov w2, #8000
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
1:  ldp s0, s1, [x23]
    ldr s2, [x23, #8]
    CKCALL _vit_armor
    RECS "vit_armor after armor", 16
    ldr s0, [x23]
    ldr s1, [x23, #12]
    CKCALL _vit_epf
    RECS "vit_armor after magic", 20
    add x25, x25, #1
    add x23, x23, #24
    cmp x23, x24
    b.lo 1b
    CSTR x0, "first vit_armor.bin: %ld records compared\n"
    mov x1, x25
    bl Told
9:  LEAVE

; vit_fall.bin: f64 distance, safe distance, multiplier attribute; f32 block multiplier; u32 immune; i32 damage; u32 hurt.
; The player has no other multiplier attribute than 1, so the recorded one goes into the block's: it is 0, 0.5, 1 or 2
; (tools/oracle2/src/quick/vitals.rs fall), and the product with a power of two is the same in either order.
; Immune is an entity type tag no player has: those records are counted, not compared.
RecordedFall:
    ENTER 0
    CSTR x0, "build/fixtures2/vit_fall.bin"
    mov w1, #40
    bl Record
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
    mov x26, #0
1:  ldr w9, [x23, #28]
    cbnz w9, 2f
    ldr d0, [x23]
    ldr d2, [x23, #8]
    ldr d3, [x23, #16]
    fcvt s3, d3
    ldr s1, [x23, #24]
    fmul s1, s1, s3
    CKCALL _vit_fall_calc
    ldr w9, [x23, #32]
    cmp w0, w9
    cset w0, eq
    CHECK "vit_fall damage", x25
    add x26, x26, #1
2:  add x25, x25, #1
    add x23, x23, #40
    cmp x23, x24
    b.lo 1b
    CSTR x0, "vit_fall.bin: %ld of %ld records compared, the others are of immune entity types\n"
    mov x1, x26
    mov x2, x25
    bl Told
9:  LEAVE

; the same file again through a whole landing on stone, where the record fits a plain player: safe distance 3, factor 1
RecordedLanding:
    ENTER 0
    CSTR x0, "build/fixtures2/vit_fall.bin"
    mov w1, #40
    bl Record
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
    mov x26, #0
    bl Fresh
    mov w0, #1
    bl _vit_rules
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w27, w0
1:  ldr w9, [x23, #28]
    cbnz w9, 2f
    ldr d0, [x23, #8]
    fmov d1, #3.0
    fcmp d0, d1
    b.ne 2f
    ldr d0, [x23, #16]
    ldr s1, [x23, #24]
    fcvt d1, s1
    fmul d0, d0, d1
    fmov d1, #1.0
    fcmp d0, d1
    b.ne 2f
    SETF VT_HEALTH, 20.0
    SETI VT_INVUL, 0
    mov x0, x19
    mov w1, w27
    mov w2, #0
    mov w3, #59
    mov w4, #0
    ldr d0, [x23]
    CKCALL _vit_land
    ldr w9, [x23, #32]
    cmp w9, #0                      ; below 1 there is no hit: living_fall.rs cause_living_fall_damage
    csel w9, w9, wzr, gt
    mov w10, #20
    subs w9, w10, w9
    csel w9, w9, wzr, gt
    scvtf s1, w9
    ldr s0, [x19, #VT_HEALTH]
    fcmp s0, s1
    cset w0, eq
    CHECK "vit_fall landing", x25
    ldr w9, [x23, #36]              ; hurt or not: only a hit starts the half second
    ldr w10, [x19, #VT_INVUL]
    cmp w10, #0
    cset w10, ne
    cmp w9, w10
    cset w0, eq
    CHECK "vit_fall hurt", x25
    add x26, x26, #1
2:  add x25, x25, #1
    add x23, x23, #40
    cmp x23, x24
    b.lo 1b
    CSTR x0, "vit_fall.bin: %ld records also as a landing on stone\n"
    mov x1, x26
    bl Told
9:  LEAVE

; The first vit_food.bin, 72 bytes: 0 op, 4 nutrition, 8 amount, 12 difficulty, 16 regeneration, 20 is hurt, 24 health, 28 food,
; saturation, exhaustion, timer; 44 the same afterwards; 60 healed, 64 starved, 68 flags.
; The recorder's "is hurt" and its health are drawn apart; here one follows from the other. The rules
; that ask for them never meet: healing needs 18 food, starving 0. So a player who can starve gets the recorded health,
; everybody else one that fits "is hurt".
; Eating goes through bread, whose food values the test overwrites in its private copy of the pack.
RecordedFood:
    ENTER 0
    CSTR x0, "build/t_vitals/first/vit_food.bin"
    mov w1, #72
    mov w2, #12000
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
    bl Fresh
    ITEM 0, bread, 1
    ldr w0, [x22, #SK_ITEM]
    bl _item_rec
    ldrh w26, [x0, #IT_FOOD]
    mov w0, #SEC_FOODS
    mov x1, #0
    bl _pack_sec
    add x26, x0, x26, lsl #5        ; bread's FD
    mov x0, x26
    mov x1, #FD_SIZE
    bl Unlock
1:  ldr w9, [x23, #12]
    str w9, [x21, #LVL_DIFFICULTY]
    ldr w9, [x23, #16]
    cmp w9, #0
    mov w0, #1                      ; keepInventory, and 2 without regeneration
    mov w10, #3
    csel w0, w0, w10, ne
    bl _vit_rules
    PUT VT_FOOD, 28
    PUT VT_SAT, 32
    PUT VT_EXH, 36
    PUT VT_FOODTIMER, 40
    SETI VT_INVUL, 0
    ldr s8, [x23, #24]
    ldr w9, [x23, #28]
    cmp w9, #1
    b.le 2f
    ldr w9, [x23, #20]
    fmov s0, #20.0
    fmov s1, #10.0
    fcmp s8, s0
    fcsel s8, s1, s8, pl            ; hurt, but recorded with 20 health
    cmp w9, #0
    fcsel s8, s8, s0, ne
2:  str s8, [x19, #VT_HEALTH]
    ldr w27, [x23]
    cmp w27, #3
    b.eq 5f
    cmp w27, #2
    b.eq 4f
    ldr w9, [x23, #4]
    ldr s0, [x23, #8]
    cbnz w27, 3f                    ; eat(nutrition, modifier): the pack holds nutrition * modifier * 2
    scvtf s1, w9
    fmul s0, s1, s0
    fadd s0, s0, s0
3:  str w9, [x26, #FD_NUTRITION]
    str s0, [x26, #FD_SATURATION]
    mov x0, x19
    mov x1, x22
    CKCALL _vit_eat
    b 6f
4:  mov x0, x19
    ldr s0, [x23, #8]
    CKCALL _vit_exhaust
    b 6f
5:  mov x0, x19
    CKCALL _vit_food_tick
6:  RECV "vit_food food", VT_FOOD, 44
    RECV "vit_food saturation", VT_SAT, 48
    RECV "vit_food exhaustion", VT_EXH, 52
    RECV "vit_food timer", VT_FOODTIMER, 56
    ldr s0, [x23, #60]
    ldr s1, [x23, #64]
    fadd s0, s8, s0
    fmov s2, #20.0
    fminnm s0, s0, s2
    fsub s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
    ldr s1, [x19, #VT_HEALTH]
    fcmp s0, s1
    cset w0, eq
    CHECK "vit_food healed or starved", x25
    ; needs_food: whether bread can be started
    SETF VT_HEALTH, 20.0
    mov x0, x19
    mov w1, #0
    CKCALL _vit_use_start
    ldr w9, [x23, #68]
    ubfx w9, w9, #1, #1
    cmp w0, w9
    cset w0, eq
    CHECK "vit_food needs food", x25
    mov x0, x19
    bl _vit_use_stop
    add x25, x25, #1
    add x23, x23, #72
    cmp x23, x24
    b.lo 1b
    CSTR x0, "first vit_food.bin: %ld records compared\n"
    mov x1, x25
    bl Told
9:  LEAVE

; ---- the recordings of docs/oracle/vitals.md, layouts there and in docs/FIXTURES2.md
; vit_armor.bin, 32 bytes: every combination of damage, armor, toughness, protection points and Resistance
RecordedCombos:
    ENTER 0
    CSTR x0, "build/fixtures2/vit_armor.bin"
    mov w1, #32
    mov w2, #6480
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
1:  ldp s0, s1, [x23]
    ldr s2, [x23, #8]
    CKCALL _vit_armor
    RECS "vit_armor after armor", 20
    ldr s0, [x23, #20]              ; Resistance, damage_reduction.rs: (25 - 5 * (amplifier + 1)) / 25 of it is left. It
    ldr w9, [x23, #16]              ; is part of the hit in vitals.s, so here only its step before the enchantments
    tbnz w9, #31, 2f
    add w9, w9, #1
    mov w10, #5
    mul w9, w9, w10
    mov w10, #25
    sub w9, w10, w9
    scvtf s1, w9
    fmul s0, s0, s1
    fmov s1, #25.0
    fdiv s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
2:  ldr s1, [x23, #12]
    CKCALL _vit_epf
    RECS "vit_armor after magic", 24
    add x25, x25, #1
    add x23, x23, #32
    cmp x23, x24
    b.lo 1b
    CSTR x0, "vit_armor.bin: %ld records compared\n"
    mov x1, x25
    bl Told
9:  LEAVE

; vit_food.bin, 32 bytes: u32 scenario, tick; i32 food; f32 saturation, exhaustion; i32 timer; f32 health; 0.
; 8 players of 2000 ticks: nothing is set again on the way, so an error would grow.
.section __TEXT,__const
.p2align 2
Lmeals: .long 20                    ; food, saturation, health, difficulty, exhaustion per tick
    .float 5.0, 1.0
    .long 2
    .float 0.0
    .long 20
    .float 20.0, 1.0
    .long 2
    .float 0.0
    .long 18
    .float 0.0, 10.0
    .long 2
    .float 0.01
    .long 20
    .float 5.0, 20.0
    .long 2
    .float 0.1
    .long 0
    .float 0.0, 20.0
    .long 1
    .float 0.0
    .long 0
    .float 0.0, 20.0
    .long 2
    .float 0.0
    .long 0
    .float 0.0, 20.0
    .long 3
    .float 0.0
    .long 6
    .float 2.0, 15.0
    .long 0
    .float 0.05
.include "needle.inc"
.text
.p2align 2
RecordedMeals:
    ENTER 0
    CSTR x0, "build/fixtures2/vit_food.bin"
    mov w1, #32
    mov w2, #16000
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
1:  ldp w9, w10, [x23]
    ADR x26, Lmeals
    mov w11, #20
    umaddl x26, w9, w11, x26
    cmp w10, #1
    b.ne 2f
    bl Fresh
    mov w0, #1                      ; whoever starves keeps their things
    bl _vit_rules
    ldp w9, w10, [x26]
    str w9, [x19, #VT_FOOD]
    str w10, [x19, #VT_SAT]
    str wzr, [x19, #VT_EXH]
    str wzr, [x19, #VT_FOODTIMER]
    ldp w9, w10, [x26, #8]
    str w9, [x19, #VT_HEALTH]
    str w10, [x21, #LVL_DIFFICULTY]
2:  SETI VT_INVUL, 0                ; starving is a hit; the recorder's just takes the health
    mov x0, x19
    ldr s0, [x26, #16]
    CKCALL _vit_exhaust
    mov x0, x19
    CKCALL _vit_food_tick
    RECV "vit_food food in the long run", VT_FOOD, 8
    RECV "vit_food saturation in the long run", VT_SAT, 12
    RECV "vit_food exhaustion in the long run", VT_EXH, 16
    RECV "vit_food timer in the long run", VT_FOODTIMER, 20
    RECV "vit_food health in the long run", VT_HEALTH, 24
    add x25, x25, #1
    add x23, x23, #32
    cmp x23, x24
    b.lo 1b
    CSTR x0, "vit_food.bin: %ld ticks compared\n"
    mov x1, x25
    bl Told
9:  LEAVE

; vit_hurt.bin, 48 bytes: u32 scenario, tick, hit (0 none, 1 taken, 2 refused); f32 health, absorption; i32 invulnerable;
; f32 last hurt; i32 hurt time, wear of helmet, chest, legs or shield, boots. 6 fights of 200 ticks with real armor from
; the pack; the recorder writes the points of the sets by hand, so this checks both.
.section __TEXT,__const
.p2align 3
Lfights: ; step, how many sources and amounts, 0; amounts; the sources' names
    .long 1, 1, 5, 0
    .float 1.0, 3.0, 2.0, 5.0, 4.0, 0.0
    .long 3, 1, 3, 0
    .float 3.0, 7.0, 5.0, 0.0, 0.0, 0.0
    .long 4, 3, 3, 0
    .float 1.0, 4.0, 9.0, 0.0, 0.0, 0.0
    .long 4, 3, 3, 0
    .float 12.0, 6.0, 6.0, 0.0, 0.0, 0.0
    .long 5, 4, 4, 0
    .float 2.0, 1.0, 1.0, 4.0, 0.0, 0.0
    .long 7, 1, 4, 0
    .float 2.0, 3.0, 6.0, 9.0, 0.0, 0.0
Lsources: ; 4 names of 24 bytes for each
.macro SRC4 a, b, c, d
    .irp n, \a, \b, \c, \d
90: .asciz "minecraft:\n"
    .space 24 - (. - 90b)
    .endr
.endm
    SRC4 generic, generic, generic, generic
    SRC4 mob_attack, mob_attack, mob_attack, mob_attack
    SRC4 in_fire, lava, fall, fall
    SRC4 explosion, arrow, magic, magic
    SRC4 drown, starve, freeze, out_of_world
    SRC4 mob_attack, mob_attack, mob_attack, mob_attack
.text
.p2align 2
.macro SUIT kind
    ITEM 39, \kind\()_helmet, 1
    ITEM 38, \kind\()_chestplate, 1
    ITEM 37, \kind\()_leggings, 1
    ITEM 36, \kind\()_boots, 1
.endm
.macro WEARS name, slot, rec
    ldr w10, [x22, #\slot*SK_SIZE+SK_DAMAGE]
    ldr w11, [x23, #\rec]
    cmp w10, w11
    cset w0, eq
    CHECK "\name", x25
.endm
; Dress(w0 scenario): the player of that fight
Dress:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x23, [sp, #16]
    mov w23, w0
    bl Fresh
    mov w0, #1
    bl _vit_rules
    SETI VT_FOOD, 17
    fmov d0, #0.5
    fmov d1, #3.5
    bl Foe                          ; in front
    cmp w23, #1
    b.ne 1f
    SUIT iron
1:  cmp w23, #2
    b.ne 2f
    SUIT diamond
    ENCH 39, protection, 4
    ENCH 38, protection, 4
    ENCH 37, protection, 4
    ENCH 36, protection, 4
2:  cmp w23, #3
    b.ne 3f
    SUIT netherite
    ENCH 38, blast_protection, 4
3:  cmp w23, #4
    b.ne 4f
    SUIT leather
    SETF VT_ABSORB, 8.0
4:  cmp w23, #5
    b.ne 5f
    ITEM 40, shield, 1
    mov x0, x19
    mov w1, #1
    CKCALL _vit_use_start
    TICKS 10
5:  ldr x23, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
RecordedFights:
    ENTER 0
    CSTR x0, "build/fixtures2/vit_hurt.bin"
    mov w1, #48
    mov w2, #1200
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
1:  ldp w0, w9, [x23]
    cmp w9, #1
    b.ne 2f
    mov w26, #0                     ; hits so far
    bl Dress
2:  mov x0, x19
    mov x1, x20
    mov x2, x21
    CKCALL _vit_pre                 ; the clocks; the food tick is in _vit_post
    mov w27, #0
    ldp w9, w10, [x23]
    ADR x28, Lfights
    mov w11, #40
    umaddl x28, w9, w11, x28
    ldr w11, [x28]
    udiv w12, w10, w11
    msub w12, w12, w11, w10
    cbnz w12, 4f
    ldp w11, w12, [x28, #4]
    udiv w13, w26, w11
    msub w13, w13, w11, w26         ; source
    udiv w14, w26, w12
    msub w14, w14, w12, w26         ; amount
    add x14, x28, x14, lsl #2
    ldr s8, [x14, #16]
    add w26, w26, #1
    add w13, w13, w9, lsl #2
    mov w14, #24
    ADR x1, Lsources
    umaddl x1, w13, w14, x1
    ldrh w28, [x1, #10]
    mov w9, #('m' | 'o' << 8)       ; mob_attack
    cmp w28, w9
    cset w28, eq
    CSTR x0, "minecraft:damage_type"
    bl _reg_find
    mov w1, w0
    ADR x2, foe
    cmp w28, #0
    csel x2, x2, xzr, ne
    mov x0, x19
    fmov s0, s8
    CKCALL _vit_hurt
    mov w27, #2
    cmp w0, #0
    csinc w27, w27, wzr, eq         ; 1 taken, 2 refused
    ldr s0, [x19, #VT_HEALTH]
    fcmp s0, #0.0
    b.gt 4f
    SETF VT_HEALTH, 20.0
4:  ldr w9, [x23, #8]
    cmp w9, w27
    cset w0, eq
    CHECK "vit_hurt taken or refused", x25
    RECV "vit_hurt health", VT_HEALTH, 12
    RECV "vit_hurt absorption", VT_ABSORB, 16
    RECV "vit_hurt invulnerable", VT_INVUL, 20
    RECV "vit_hurt last hurt", VT_LASTHURT, 24
    RECV "vit_hurt hurt time", VT_HURTTIME, 28
    WEARS "vit_hurt helmet", 39, 32
    WEARS "vit_hurt chestplate", 38, 36
    ldr w9, [x23]
    cmp w9, #5
    b.eq 5f
    WEARS "vit_hurt leggings", 37, 40
    b 6f
5:  WEARS "vit_hurt shield", 40, 40
6:  WEARS "vit_hurt boots", 36, 44
    add x25, x25, #1
    add x23, x23, #48
    cmp x23, x24
    b.lo 1b
    CSTR x0, "vit_hurt.bin: %ld ticks compared\n"
    mov x1, x25
    bl Told
9:  LEAVE

; vit_effects.bin, 48 bytes: u32 scenario, tick; f32 health, absorption, max health; i32 food; f32 saturation, exhaustion;
; i32 amplifier of the scenario's first effect (-1 gone), its duration. 6 players of 700 ticks; the last one touches a
; wither rose all the time.
; The recorder clears the effects of the dead at their next tick, and gives the rose's again before that; vitals.s clears
; them with the death and does not tick the dead. From the death on the effect itself is not compared, only counted.
RecordedEffects:
    ENTER 0
    CSTR x0, "build/fixtures2/vit_effects.bin"
    mov w1, #48
    mov w2, #4200
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
    mov x26, #0
.macro GIVE scenario, tick, name, amp, dur
    ldp w9, w10, [x23]
    cmp w9, #\scenario
    ldr w11, =\tick
    ccmp w10, w11, #0, eq
    b.ne 80f
    EFF \name, \amp, \dur
80:
.endm
1:  ldr w9, [x23, #4]
    cbnz w9, 2f
    bl Fresh
    mov w0, #1
    bl _vit_rules
    SETI VT_FOOD, 17
2:  GIVE 0, 0, regeneration, 0, 600
    GIVE 0, 50, regeneration, 2, 100
    GIVE 0, 80, regeneration, 1, 400
    GIVE 1, 0, poison, 0, 500
    GIVE 1, 100, poison, 1, 60
    GIVE 2, 0, wither, 1, 200
    GIVE 3, 0, hunger, 2, 600
    GIVE 3, 0, saturation, 0, 1
    GIVE 4, 0, absorption, 1, 200
    GIVE 4, 100, absorption, 0, 400
    GIVE 4, 300, health_boost, 1, 100
    ldp w9, w10, [x23]
    cmp w9, #2
    b.ne 3f
    mov w11, #30
    udiv w12, w10, w11
    msub w12, w12, w11, w10
    cbnz w12, 3f
    EFF instant_health, 0, 1
3:  ldr w9, [x23]
    cmp w9, #5
    b.ne 4f
    ldr s0, [x19, #VT_HEALTH]
    fcmp s0, #0.0
    b.ls 4f
    EFF wither, 0, 40
4:  mov x0, x19
    mov x1, x20
    mov x2, x21
    CKCALL _vit_pre
    RECV "vit_effects health", VT_HEALTH, 8
    RECV "vit_effects absorption", VT_ABSORB, 12
    mov x0, x19
    mov w1, #3
    CKCALL _vit_attr
    fcvt s0, d0
    RECS "vit_effects max health", 16
    RECV "vit_effects food", VT_FOOD, 20
    RECV "vit_effects saturation", VT_SAT, 24
    RECV "vit_effects exhaustion", VT_EXH, 28
    ldr s0, [x19, #VT_HEALTH]
    fcmp s0, #0.0
    b.ls 7f
    ; the first effect given
    ldr w9, [x23]
    CSTR x0, "minecraft:regeneration"
    CSTR x1, "minecraft:poison"
    CSTR x2, "minecraft:hunger"
    CSTR x3, "minecraft:absorption"
    CSTR x4, "minecraft:wither"
    cmp w9, #1
    csel x0, x1, x0, eq
    cmp w9, #3
    csel x0, x2, x0, eq
    cmp w9, #4
    csel x0, x3, x0, eq
    cmp w9, #2
    csel x0, x4, x0, eq
    cmp w9, #5
    csel x0, x4, x0, eq
    bl _eff_find
    mov w10, #-1                    ; amplifier, duration
    mov w11, #0
    ldr w12, [x19, #VT_NEFF]
    add x13, x19, #VT_EFF
5:  cbz w12, 6f
    ldr w14, [x13]
    cmp w14, w0
    b.ne 51f
    ldp w10, w11, [x13, #EI_AMP]
51: add x13, x13, #EI_SIZE
    sub w12, w12, #1
    b 5b
6:  ldp w12, w13, [x23, #32]
    cmp w10, w12
    ccmp w11, w13, #0, eq
    cset w0, eq
    CHECK "vit_effects amplifier and duration", x25
    b 8f
7:  add x26, x26, #1
8:  add x25, x25, #1
    add x23, x23, #48
    cmp x23, x24
    b.lo 1b
    CSTR x0, "vit_effects.bin: %ld ticks compared, %ld of them of a dead player, without the effect itself\n"
    mov x1, x25
    mov x2, x26
    bl Told
9:  LEAVE
