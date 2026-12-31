; combat.s with the real vitals, item, pack, NBT and JSON modules over the stub level and entities:
;   tools/t.sh combat vitals item pack rng jmath nbt json
; Names ending in (hz) take their numbers from Horizon's own unit tests (attack_strength.rs, mace.rs,
; core_tests.rs); the others are worked out by hand from the rules. Spread and Unbreaking were worked out
; with a separate java.util.Random in Python. Needs build/pack/26.4.1.pack; prints SKIP without it.
.include "test.inc"
.include "test/stub_vitals.s"

.zerofill __DATA,__bss,foe2,EN_SIZE,4
.zerofill __DATA,__bss,dice,64,4
.zerofill __DATA,__bss,launch,48,4
.zerofill __DATA,__bss,picked,8,3

FN _main
    ENTER 0
    ADR x19, vt
    ADR x20, pl
    ADR x21, _stub_level
    ADR x22, iv
    bl _jm_init
    bl Formulas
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
    bl Strength
    bl Hits
    bl Critical
    bl Sweeping
    bl Pushing
    bl Enchanted
    bl Wearing
    bl Blocking
    bl Picking
    bl Launching
    bl RecordedLaunches
9:  CSTR x0, "combat"
    bl _t_done
    LEAVE

; ---------------------------------------------------------------- formulas alone
.macro BOW ticks, want
    mov w0, #\ticks
    CKCALL _combat_bow_power
    NEAR "bow \ticks", \want
.endm
.macro SWEEPB ratio, dmg, str, want
    FK s0, \ratio
    FK s1, \dmg
    FK s2, \str
    CKCALL _combat_sweep_base
    NEAR "sweep base (hz)", \want
.endm
; a ray from (ex, ey, ez) along +z against the box of the constants at Lbox
.macro RAY name, ex, ey, ez, reach, hit
    DK d0, \ex
    DK d1, \ey
    DK d2, \ez
    DK d3, \reach
    bl Ray
    IS0 "\name", \hit
.endm
.section __TEXT,__const
.p2align 3
Lbox:   .double -0.5, 0.0, 2.0, 1.5, 2.0, 3.0
Lahead: .double 0.0, 0.0, 1.0
.text
.p2align 2
; Ray(d0-d2 eye, d3 reach) -> w0 hit, d0 distance
Ray:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    add x0, sp, #16
    ADR x1, Lahead
    ADR x2, Lbox
    fmov d0, d3
    bl _combat_raybox
    ldp x29, x30, [sp], #48
    ret
Formulas:
    BEGIN
    DK d0, 1.6
    CKCALL _combat_delay
    NEAR "a sword takes 12.5 ticks (hz)", 12.5
    fmov d0, #4.0
    CKCALL _combat_delay
    NEAR "a fist takes 5", 5.0
    fmov s0, #1.0
    CKCALL _combat_factor
    NEAR "full strength", 1.0
    movi d0, #0
    CKCALL _combat_factor
    NEAR "no strength", 0.2
    SWEEPB 0.0, 8.0, 1.0, 1.0
    SWEEPB 0.75, 8.0, 1.0, 7.0
    SWEEPB 0.5, 8.0, 0.95, 4.688      ; 1 + 4 * (0.2 + 0.9025 * 0.8)
    BOW 0, 0.0
    BOW 2, 0.07
    BOW 3, 0.1075                     ; (0.0225 + 0.3) / 3, the first that shoots
    BOW 10, 0.4166667
    BOW 20, 1.0
    BOW 60, 1.0
    RAY "the near face (hz)", 0.5, 1.5, 1.0, 3.0, 1
    RAY "again", 0.5, 1.5, 1.0, 3.0, 1
    NEARD "one block away (hz)", 1.0
    RAY "from inside", 0.5, 1.5, 2.5, 3.0, 1
    RAY "inside again", 0.5, 1.5, 2.5, 3.0, 1
    NEARD "no way at all", 0.0
    RAY "out of reach", 0.5, 1.5, 1.0, 0.99, 0
    RAY "just in reach", 0.5, 1.5, 1.0, 1.0, 1
    RAY "behind", 0.5, 1.5, 3.5, 3.0, 0
    RAY "over it", 0.5, 2.1, 1.0, 3.0, 0
    RAY "beside it", 1.6, 1.0, 1.0, 3.0, 0
    ADR x0, pl
    str wzr, [x0, #PL_MODE]
    CKCALL _combat_reach
    NEARD "reach", 3.0
    ADR x0, pl
    mov w9, #GM_CREATIVE
    str w9, [x0, #PL_MODE]
    CKCALL _combat_reach
    NEARD "creative reach", 5.0
    END

; ---------------------------------------------------------------- attack strength
.macro SCALE name, ticks, a, want
    SETI VT_ATKSTR, \ticks
    mov x0, x19
    FK s0, \a
    CKCALL _combat_scale
    NEAR "\name", \want
.endm
Strength:
    BEGIN
    bl Fresh
    SCALE "a fist: 2 of 5 ticks", 2, 0.0, 0.4
    ITEM 0, diamond_sword, 1
    SCALE "6 ticks (hz)", 6, 0.25, 0.5
    SCALE "16 ticks (hz)", 16, 0.0, 1.0
    ; the ticker: starts again with another item, not with another count or a worn one (hz)
    mov x0, x19
    mov x1, x22
    CKCALL _combat_tick
    ISI "another item (hz)", VT_ATKSTR, 0
    mov x0, x19
    mov x1, x22
    CKCALL _combat_tick
    mov w9, #7
    str w9, [x22, #SK_DAMAGE]
    mov x0, x19
    mov x1, x22
    CKCALL _combat_tick
    ISI "same item, worn (hz)", VT_ATKSTR, 2
    mov w9, #3
    str w9, [x22, #IV_SELECTED]
    mov x0, x19
    mov x1, x22
    CKCALL _combat_tick
    ISI "an empty slot", VT_ATKSTR, 0
    END

; ---------------------------------------------------------------- the attack
; Ready(): a fresh player on the ground, fully charged, a zombie 2 blocks ahead (+z) in the air, a pig-free world
Ready:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Fresh
    FLAGS PF_GROUND
    SETI VT_ATKSTR, 100
    fmov d0, #0.5
    fmov d1, #2.5
    bl Foe
    ldp x29, x30, [sp], #16
    ret
; Attack() -> w0 landed
Attack:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    mov x1, x20
    mov x2, x22
    mov x3, x21
    ADR x4, foe
    CKCALL _combat_attack
    ldp x29, x30, [sp], #16
    ret
; HIT name, damage of the first blow, bits of _combat_last
.macro HIT name, want, bits
    bl Attack
    IS0 "\name lands", 1
    ADR x9, _sv_hit
    ldr s0, [x9, #12]
    NEAR "\name", \want
    CKCALL _combat_last
    IS0 "\name kind", \bits
.endm
.macro FOEV name, off, want
    ADR x9, foe
    ldr d0, [x9, #EN_VEL+\off]
    NEARD "\name", \want
.endm
Hits:
    BEGIN
    bl Ready
    HIT "a fist", 1.0, 0
    ADR x9, _sv_hits
    ldr w23, [x9]
    IS "one blow", w23, 1
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    ADR x9, _sv_hit
    ldr w10, [x9, #8]
    cmp w0, w10
    cset w0, eq
    CHECK "player_attack", #0
    ISI "the ticker starts again", VT_ATKSTR, 0
    ISF "0.1 exhaustion", VT_EXH, 0.1
    FOEV "no push of its own", 16, 0.0
    ; half charged: 5.5 of 12.5 ticks, 7 * (0.2 + 0.44^2 * 0.8)
    bl Ready
    ITEM 0, diamond_sword, 1
    SETI VT_ATKSTR, 5
    HIT "half charged", 2.48416, 0
    ; Strength I adds 3, Weakness takes 4
    bl Ready
    EFF strength, 0, 100
    HIT "Strength", 4.0, 0
    bl Ready
    EFF weakness, 0, 100
    bl Attack
    IS0 "too weak", 0
    ADR x9, _sv_hits
    ldr w23, [x9]
    IS "no blow", w23, 0
    ; the victim shrugs it off (hz: stops first)
    bl Ready
    ITEM 0, diamond_sword, 1
    FLAGS PF_GROUND|PF_SPRINT
    ADR x9, _sv_refuse
    mov w10, #1
    str w10, [x9]
    bl Attack
    IS0 "no damage", 0
    ISF "costs nothing", VT_EXH, 0.0
    ldr w23, [x22, #SK_DAMAGE]
    IS "no wear", w23, 0
    ldr w23, [x20, #PL_FLAGS]
    IS "sprints on (hz)", w23, PF_GROUND|PF_SPRINT
    FOEV "no push", 16, 0.0
    END

; Falling(): one block down since the last tick, in the air
Falling:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    DK d0, 61.0
    str d0, [x20, #PL_PREV+8]
    FLAGS 0
    TICKS 1
    SETI VT_ATKSTR, 100
    ldp x29, x30, [sp], #16
    ret
Critical:
    BEGIN
    bl Ready
    ITEM 0, diamond_sword, 1
    bl Falling
    HIT "falling", 10.5, 1
    bl Ready
    ITEM 0, diamond_sword, 1
    ENCH 0, sharpness, 5
    bl Falling
    HIT "Sharpness is not multiplied", 13.5, 3
    bl Ready
    ITEM 0, diamond_sword, 1
    bl Falling
    EFF blindness, 0, 100
    HIT "blind", 7.0, 0
    bl Ready
    ITEM 0, diamond_sword, 1
    bl Falling
    FLAGS PF_SPRINT
    HIT "sprinting", 7.0, 8
    bl Ready
    ITEM 0, diamond_sword, 1
    bl Falling
    FLAGS PF_INWATER
    HIT "in water", 7.0, 0
    bl Ready
    ITEM 0, diamond_sword, 1
    TICKS 1
    bl Falling
    SETI VT_ATKSTR, 5
    HIT "not charged", 2.48416, 0
    END

; Neighbour(d0 x, d1 z): a second zombie, and _ent_in_box answers with both
Neighbour:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    ADR x0, foe2
    ADR x1, foe
    mov x2, #EN_SIZE
    bl _memcpy
    ADR x9, foe2
    ldp d0, d1, [sp, #16]
    str d0, [x9, #EN_POS]
    str d1, [x9, #EN_POS+16]
    ADR x10, _sv_ents
    ADR x11, foe
    stp x11, x9, [x10]
    ADR x10, _sv_nents
    mov w11, #2
    str w11, [x10]
    ldp x29, x30, [sp], #32
    ret
.macro BLOWS name, want
    ADR x9, _sv_hits
    ldr w23, [x9]
    IS "\name", w23, \want
.endm
.macro SECOND name, want
    ADR x9, _sv_hit
    ldr s0, [x9, #32+12]
    NEAR "\name", \want
.endm
Sweeping:
    BEGIN
    bl Ready
    ITEM 0, diamond_sword, 1
    fmov d0, #1.5
    fmov d1, #2.5
    bl Neighbour
    HIT "a sweep", 7.0, 4
    BLOWS "both", 2
    SECOND "the neighbour", 1.0
    ADR x9, foe2
    ldr d0, [x9, #EN_VEL+16]
    NEARD "pushed 0.4", 0.4000000059604645
    FOEV "the victim is not", 16, 0.0
    ISF "one exhaustion", VT_EXH, 0.1
    ldr w23, [x22, #SK_DAMAGE]
    IS "one wear", w23, 1
    ; Sweeping Edge III: 3 / 4 of the damage on top
    bl Ready
    ITEM 0, diamond_sword, 1
    ENCH 0, sweeping_edge, 3
    fmov d0, #1.5
    fmov d1, #2.5
    bl Neighbour
    HIT "Sweeping Edge", 7.0, 4
    SECOND "Sweeping Edge III", 6.25
    ; more than 3 blocks from the player
    bl Ready
    ITEM 0, diamond_sword, 1
    fmov d0, #1.5
    fmov d1, #3.5
    bl Neighbour
    HIT "far neighbour", 7.0, 4
    BLOWS "out of the sweep", 1
    ; not with an axe, not at a run
    bl Ready
    ITEM 0, diamond_axe, 1
    fmov d0, #1.5
    fmov d1, #2.5
    bl Neighbour
    HIT "an axe", 9.0, 0
    BLOWS "an axe does not sweep", 1
    bl Ready
    ITEM 0, diamond_sword, 1
    fmov d0, #1.5
    fmov d1, #2.5
    bl Neighbour
    fmov d0, #0.5
    str d0, [x20, #PL_VEL+16]
    HIT "too fast", 7.0, 0
    BLOWS "too fast to sweep", 1
    END

Pushing:
    BEGIN
    ; a charged sprint: half a block, the attacker slows to 0.6 and stops sprinting (hz)
    bl Ready
    FLAGS PF_GROUND|PF_SPRINT
    fmov d0, #0.25
    str d0, [x20, #PL_VEL]
    str d0, [x20, #PL_VEL+16]
    HIT "a sprint", 1.0, 8
    FOEV "half a block (hz)", 16, 0.5
    FOEV "not up in the air", 8, 0.0
    ldr d0, [x20, #PL_VEL]
    NEARD "slower x", 0.15
    ldr d0, [x20, #PL_VEL+16]
    NEARD "slower z", 0.15
    ldr w23, [x20, #PL_FLAGS]
    IS "stops sprinting", w23, PF_GROUND
    ; not charged (hz)
    bl Ready
    FLAGS PF_GROUND|PF_SPRINT
    SETI VT_ATKSTR, 1
    bl Attack
    FOEV "an early sprint does not push (hz)", 16, 0.0
    ldr w23, [x20, #PL_FLAGS]
    IS "and runs on (hz)", w23, PF_GROUND|PF_SPRINT
    ; Knockback II, on the ground: up at most 0.4, half of what it had is kept
    bl Ready
    ITEM 0, stick, 1
    ENCH 0, knockback, 2
    ADR x9, foe
    mov w10, #(EF2_ALIVE|EF2_GROUND)
    str w10, [x9, #EN_FLAGS]
    fmov d0, #0.5
    str d0, [x9, #EN_VEL]
    FK s0, 90.0
    str s0, [x20, #PL_YAW]            ; looks along -x
    HIT "Knockback II", 1.0, 0
    FOEV "away and half its own", 0, -0.75
    FOEV "up", 8, 0.4
    ; an iron golem does not budge
    bl Ready
    FLAGS PF_GROUND|PF_SPRINT
    CSTR x0, "minecraft:iron_golem"
    bl _ent_find
    ADR x9, foe
    str w0, [x9, #EN_TYPE]
    HIT "a golem", 1.0, 8
    FOEV "stands", 16, 0.0
    ; a boat has no health: hit, but not pushed
    bl Ready
    FLAGS PF_GROUND|PF_SPRINT
    ADR x9, foe
    str wzr, [x9, #EN_MAXHP]
    HIT "a boat", 1.0, 8
    FOEV "stays", 16, 0.0
    END

Enchanted:
    BEGIN
    bl Ready
    ITEM 0, diamond_sword, 1
    ENCH 0, sharpness, 5
    HIT "Sharpness V", 10.0, 6
    bl Ready
    ITEM 0, diamond_sword, 1
    ENCH 0, smite, 2
    HIT "Smite II on a zombie", 12.0, 6
    bl Ready
    ITEM 0, diamond_sword, 1
    ENCH 0, smite, 2
    CSTR x0, "minecraft:pig"
    bl _ent_find
    ADR x9, foe
    str w0, [x9, #EN_TYPE]
    HIT "Smite II on a pig", 7.0, 4
    bl Ready
    ITEM 0, diamond_sword, 1
    ENCH 0, bane_of_arthropods, 1
    CSTR x0, "minecraft:spider"
    bl _ent_find
    ADR x9, foe
    str w0, [x9, #EN_TYPE]
    HIT "Bane on a spider", 9.5, 6
    ; half charged: the enchantment counts by the strength itself, 2.48416 + 3 * 0.44
    bl Ready
    ITEM 0, diamond_sword, 1
    ENCH 0, sharpness, 5
    SETI VT_ATKSTR, 5
    HIT "Sharpness half charged", 3.80416, 2
    ; Fire Aspect II: 8 seconds
    bl Ready
    ITEM 0, diamond_sword, 1
    ENCH 0, fire_aspect, 2
    HIT "Fire Aspect", 7.0, 4
    ADR x9, foe
    ldr w23, [x9, #EN_FIRE]
    IS "8 s of fire", w23, 160
    END

; Wear(w0 points, w1 times, w2 seed) of slot 0 -> w0 the stack's damage afterwards
Wear:
    ENTER 0
    mov w23, w0
    mov w24, w1
    ADR x0, dice
    mov w1, w2
    bl _lr_seed
1:  mov x0, x22
    mov w1, w23
    ADR x2, dice
    mov w3, #0
    bl _combat_durability
    subs w24, w24, #1
    b.ne 1b
    ldr w0, [x22, #SK_DAMAGE]
    LEAVE
Wearing:
    BEGIN
    bl Ready
    ITEM 0, diamond_sword, 1
    HIT "a blow", 7.0, 4
    ldr w23, [x22, #SK_DAMAGE]
    IS "wears 1", w23, 1
    ; diamond swords last 1561 blows
    bl Ready
    ITEM 0, diamond_sword, 1
    mov w9, #1560
    str w9, [x22, #SK_DAMAGE]
    HIT "the last blow", 7.0, 20
    ldr w23, [x22, #SK_COUNT]
    IS "gone", w23, 0
    ; creative: nothing wears, nothing tires
    bl Ready
    ITEM 0, diamond_sword, 1
    mov w9, #GM_CREATIVE
    str w9, [x20, #PL_MODE]
    HIT "creative", 7.0, 4
    ldr w23, [x22, #SK_DAMAGE]
    IS "creative wear", w23, 0
    ISF "creative hunger", VT_EXH, 0.0
    ; Unbreaking III over 1000 single points, seed 5: a separate java.util.Random leaves 272
    bl Ready
    ITEM 0, diamond_sword, 1
    ENCH 0, unbreaking, 3
    mov w0, #1
    mov w1, #1000
    mov w2, #5
    bl Wear
    IS0 "Unbreaking III on a sword", 272
    ; armour keeps only 6 of 20: 143 of 200
    bl Ready
    ITEM 0, diamond_chestplate, 1
    ENCH 0, unbreaking, 3
    mov w0, #1
    mov w1, #200
    mov w2, #5
    bl Wear
    IS0 "Unbreaking III on armour", 143
    bl Ready
    ITEM 0, diamond_chestplate, 1
    ENCH 0, unbreaking, 3
    mov w0, #200
    mov w1, #1
    mov w2, #5
    bl Wear
    IS0 "in one go", 143
    END

; BLOCKED type, damage, x, z of the source -> s0 taken, w0 wear
.macro BLOCKED name, type, dmg, x, z, taken, wear
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\type"
    bl _reg_find
    mov w1, w0
    ADR x2, launch
    DK d1, \x
    DK d2, 60.0
    DK d3, \z
    stp d1, d2, [x2]
    str d3, [x2, #16]
    mov x0, x20
    FK s0, \dmg
    CKCALL _combat_block
    mov w23, w0
    NEAR "\name", \taken
    IS "\name wear", w23, \wear
.endm
Blocking:
    BEGIN
    bl Fresh
    BLOCKED "in front", mob_attack, 4.0, 0.5, 3.5, 4.0, 5
    BLOCKED "2.9 does not wear", mob_attack, 2.9, 0.5, 3.5, 2.9, 0
    BLOCKED "3.5 rounds down", mob_attack, 3.5, 0.5, 3.5, 3.5, 4
    BLOCKED "from the side", mob_attack, 4.0, 5.5, 0.5, 4.0, 5
    BLOCKED "a little behind", mob_attack, 4.0, 5.5, 0.4, 0.0, 0
    BLOCKED "behind", mob_attack, 4.0, 0.5, -3.5, 0.0, 0
    BLOCKED "magic", magic, 4.0, 0.5, 3.5, 0.0, 0
    FK s0, -90.0
    str s0, [x20, #PL_YAW]            ; looks along +x
    BLOCKED "turned", mob_attack, 4.0, 5.5, 0.5, 4.0, 5
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    mov w1, w0
    mov x0, x20
    mov x2, #0
    fmov s0, #4.0
    CKCALL _combat_block
    NEAR "from nowhere", 0.0
    END

; Pick(d0 reach) -> w0, d0, picked: from the player's eyes along +z
Pick:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    fmov d1, #0.5
    DK d2, 61.62
    stp d1, d2, [sp, #16]
    str d1, [sp, #32]
    mov x0, x21
    add x1, sp, #16
    ADR x2, Lahead
    ADR x3, picked
    CKCALL _combat_pick
    ldp x29, x30, [sp], #48
    ret
.macro SIZED en, w, h, y
    ADR x9, \en
    FK s0, \w
    FK s1, \h
    ADR x9, \en
    stp s0, s1, [x9, #EN_WIDTH]
    DK d0, \y
    ADR x9, \en
    str d0, [x9, #EN_POS+8]
.endm
.macro PICKED name, en
    ADR x9, picked
    ldr x9, [x9]
    ADR x10, \en
    cmp x9, x10
    cset w0, eq
    CHECK "\name", #0
.endm
Picking:
    BEGIN
    bl Ready
    SIZED foe, 0.6, 1.95, 60.0
    fmov d0, #0.5
    fmov d1, #1.5
    bl Neighbour
    fmov d0, #3.0
    bl Pick
    IS0 "something there", 1
    PICKED "the nearer one", foe2
    fmov d0, #3.0
    bl Pick
    NEARD "its near face", 0.7
    ; the order in the list does not matter
    ADR x9, _sv_ents
    ldp x10, x11, [x9]
    stp x11, x10, [x9]
    fmov d0, #3.0
    bl Pick
    PICKED "the nearer one again", foe2
    ; removed ones are air
    ADR x9, foe2
    mov w10, #EF2_REMOVED
    str w10, [x9, #EN_FLAGS]
    fmov d0, #3.0
    bl Pick
    PICKED "through a removed one", foe
    fmov d0, #1.5
    bl Pick
    IS0 "out of reach", 0
    ADR x9, picked
    ldr x23, [x9]
    IS "and nothing given", w23, 0
    ; an item lying there is not picked, an end crystal is
    ADR x9, foe
    str wzr, [x9, #EN_MAXHP]
    CSTR x0, "minecraft:item"
    bl _ent_find
    ADR x9, foe
    str w0, [x9, #EN_TYPE]
    fmov d0, #3.0
    bl Pick
    IS0 "an item", 0
    CSTR x0, "minecraft:end_crystal"
    bl _ent_find
    ADR x9, foe
    str w0, [x9, #EN_TYPE]
    fmov d0, #3.0
    bl Pick
    IS0 "a crystal", 1
    CSTR x0, "minecraft:oak_boat"
    bl _ent_find
    ADR x9, foe
    str w0, [x9, #EN_TYPE]
    fmov d0, #3.0
    bl Pick
    IS0 "a boat", 1
    ; over a small one's head
    SIZED foe, 0.6, 1.0, 60.0
    fmov d0, #3.0
    bl Pick
    IS0 "over its head", 0
    END

; Launch(w0 kind, s0 power): with seed 7
Launch:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    str s0, [sp, #20]
    ADR x0, dice
    mov x1, #7
    bl _lr_seed
    ADR x0, launch
    mov x1, x20
    ADR x2, dice
    ldr w3, [sp, #16]
    movk x3, #7, lsl #32              ; the upper half of a w argument is anybody's
    ldr s0, [sp, #20]
    CKCALL _combat_launch
    ldp x29, x30, [sp], #32
    ret
.macro OUT name, i, want
    ADR x9, launch
    ldr d0, [x9, #8*\i]
    NEARD "\name", \want
.endm
Launching:
    BEGIN
    bl Fresh
    mov w0, #0
    fmov s0, #1.0
    bl Launch
    OUT "start x", 0, 0.5
    OUT "0.1 below the eyes", 1, 61.52
    OUT "start z", 2, 0.5
    OUT "a full bow x", 3, -0.0009546047726858679
    OUT "a full bow y", 4, -0.028372009702855888
    OUT "a full bow z", 5, 3.0184125304610943
    ; half the power, half the speed; the runner's speed on top, its fall only in the air
    fmov d0, #0.25
    fmov d1, #-0.5
    stp d0, d1, [x20, #PL_VEL]
    str d0, [x20, #PL_VEL+16]
    mov w0, #0
    fmov s0, #0.5
    bl Launch
    OUT "half a bow x", 3, 0.24952269761365707
    OUT "half a bow y", 4, -0.514186004851428
    OUT "half a bow z", 5, 1.7592062652305472
    FLAGS PF_GROUND
    mov w0, #0
    fmov s0, #0.5
    bl Launch
    OUT "from the ground", 4, -0.014186004851427944
    ; a splash potion leaves 20 degrees up
    bl Fresh
    mov w0, #5
    fmov s0, #1.0
    bl Launch
    OUT "splash x", 3, -0.00015910079544764465
    ADR x9, launch
    ldr d0, [x9, #32]
    fcvt s0, d0
    NEAR "splash y", 0.15707912             ; to 1e-5: the game's sine table is coarser than the real sine
    END

; ---------------------------------------------------------------- Horizon's recording, docs/FIXTURES2.md
; vit_launch.bin, 80 bytes: u32 kind, seed; f32 yaw, pitch; u32 on ground, 0; f64 position[3], velocity[3]; u64 random
; state afterwards. Kinds: a bow drawn 3, 10 and 20 ticks, then kinds 1 to 6 of _combat_launch. The shooter stands at
; (0.5, 64, 0.5) and moves by (0.1, -0.2, 0.05).
RecordedLaunches:
    ENTER 0
    CSTR x0, "build/fixtures2/vit_launch.bin"
    mov w1, #80
    mov w2, #3600
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
    bl Fresh
    DK d0, 64.0
    str d0, [x20, #PL_POS+8]
    DK d0, 0.1
    DK d1, -0.2
    stp d0, d1, [x20, #PL_VEL]
    DK d0, 0.05
    str d0, [x20, #PL_VEL+16]
1:  ldp w9, w10, [x23, #8]
    stp w9, w10, [x20, #PL_YAW]
    ldr w9, [x23, #16]
    cmp w9, #0
    mov w10, #PF_GROUND
    csel w10, w10, wzr, ne
    str w10, [x20, #PL_FLAGS]
    ADR x0, dice
    ldr w1, [x23, #4]
    bl _lr_seed
    ldr w26, [x23]
    fmov s0, #1.0
    cmp w26, #3
    b.hs 2f
    mov w0, #3
    mov w9, #10
    mov w10, #20
    cmp w26, #1
    csel w0, w9, w0, eq
    csel w0, w10, w0, hi
    bl _combat_bow_power
2:  subs w3, w26, #2
    csel w3, w3, wzr, gt
    ADR x0, launch
    mov x1, x20
    ADR x2, dice
    CKCALL _combat_launch
    ADR x9, launch
    add x10, x23, #24
    mov w11, #0                     ; how many of the six numbers are exact
    mov w12, #6
3:  ldr x13, [x9], #8
    ldr x14, [x10], #8
    cmp x13, x14
    cinc w11, w11, eq
    cmp w12, #4
    b.ne 4f
    cmp w11, #3
    cset w0, eq
    mov x26, x9
    stp x10, x11, [sp, #-32]!
    str x12, [sp, #16]
    CHECK "vit_launch position", x25
    ldr x12, [sp, #16]
    ldp x10, x11, [sp], #32
    mov x9, x26
    mov w11, #3
4:  subs w12, w12, #1
    b.ne 3b
    cmp w11, #6
    cset w0, eq
    CHECK "vit_launch velocity", x25
    ADR x9, dice
    ldr x9, [x9, #LR_STATE]
    ldr x10, [x23, #72]
    cmp x9, x10
    cset w0, eq
    CHECK "vit_launch random", x25
    add x25, x25, #1
    add x23, x23, #80
    cmp x23, x24
    b.lo 1b
    CSTR x0, "vit_launch.bin: %ld throws compared\n"
    mov x1, x25
    bl Told
9:  LEAVE
