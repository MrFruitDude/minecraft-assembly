; What enchantments and items do besides changing a number: Mending, Thorns on the player, Frost Walker, Impaling, the slowness of
; Bane of Arthropods, suspicious stew, goat horns, the sound an
; archer hears. Reference: horizon-client/src/game/items/{enchant_effects,consume,using_item}.rs. Values are the vanilla
; pack's (enchantment/*.json). Main thread only. docs/PARITY-enchfx.md says who calls what.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "blk.inc"
.include "ge.inc"
.include "sound.inc"
.set NV_SIZE, 48                        ; nbt.s
.set NI_SIZE, 32
.set TAG_STRING, 8
.set TAG_COMPOUND, 10

; ids, looked up once
.set XQ_READY, 0
.set XQ_THORNS, 4                       ; damage types
.set XQ_IMAGIC, 8
.set XQ_SKULL, 12
.set XQ_EVOKER, 16                      ; entity types
.set XQ_RAVAGER, 20
.set XQ_PUFFER, 24
.set XQ_SULFUR, 28
.set XQ_DRAGON, 32
.set XQ_TWATER, 36                      ; entity type tags: sensitive_to_impaling, sensitive_to_bane_of_arthropods
.set XQ_TARTHRO, 40
.set XQ_SLOW, 44                        ; effect
.set XQ_WATER, 48                       ; blocks
.set XQ_ICE, 52                         ; frosted ice, age 0: a state
.set XQ_BREAK, 56                       ; sound
.set XQ_TAIR, 60                        ; block tag air
.set XQ_MELEE, 64                       ; 6 damage types of a blow, then 8 of a shot
.set XQ_NMELEE, 6
.set XQ_SHOT, XQ_MELEE+4*XQ_NMELEE
.set XQ_NSHOT, 8
.set XQ_BYTES, XQ_SHOT+4*XQ_NSHOT
.zerofill __DATA,__bss,fx,XQ_BYTES,4

; attributes, on from _vit_attr's and gamecmd.s's own numbers
.set AX_KNOCK, 13
.set AX_BURN, 14
.set AX_OXYGEN, 15
.set AX_BLAST, 16
.set AX_CAMERA, 17

; the player's: where Frost Walker last ran
.set FR_BLOCK, 0                        ; i32[3]
.set FR_KNOWN, 12
.set FR_MODE, 16
.set FR_BOOTS, 32                       ; SK: the boots seen last, a copy with its own reference
.set FR_BYTES, 64
.zerofill __DATA,__bss,frost,FR_BYTES,3
.zerofill __DATA,__bss,hornplay,8,3     ; u32 handle of the horn they blew last: its call goes with them

.section __DATA,__const
.p2align 3
.globl _enchfx_seat                     ; docs/seat.txt
_enchfx_seat:
    .quad frost, FR_BYTES
    .quad hornplay, 8
    .quad 0

.section __TEXT,__const
fx_melee:
    .asciz "minecraft:mob_attack"
    .asciz "minecraft:mob_attack_no_aggro"
    .asciz "minecraft:sting"
    .asciz "minecraft:spear"
    .asciz "minecraft:player_attack"
    .asciz "minecraft:mace_smash"
    .asciz "minecraft:arrow"
    .asciz "minecraft:trident"
    .asciz "minecraft:fireball"
    .asciz "minecraft:unattributed_fireball"
    .asciz "minecraft:spit"
    .asciz "minecraft:mob_projectile"
    .asciz "minecraft:wind_charge"
    .asciz "minecraft:wither_skull"
; EquipmentSlot order: the hand (filled in), offhand, feet, legs, chest, head
fx_slots: .byte 0, 40, 36, 37, 38, 39
.p2align 2

; w\d = id \o
.macro FXID d, o
    adrp x\d, fx@PAGE+\o
    ldr w\d, [x\d, fx@PAGEOFF+\o]
.endm
.macro FXREG o, reg, name
    CSTR x0, "minecraft:\reg"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    str w0, [x19, #\o]
.endm
.macro FXENT o, name
    CSTR x0, "minecraft:\name"
    bl _ent_find
    str w0, [x19, #\o]
.endm
.macro FXTAG o, reg, name
    mov w0, #\reg
    CSTR x1, "minecraft:\name"
    bl _tag_find
    str w0, [x19, #\o]
.endm

.text
.p2align 2
; Lready(): the ids, looked up the first time. Leaves x0-x7 and s0 alone
Lready:
    adrp x9, fx@PAGE+XQ_READY
    ldr w9, [x9, fx@PAGEOFF+XQ_READY]
    cbz w9, 1f
    ret
1:  ENTER 80
    stp x0, x1, [sp]
    stp x2, x3, [sp, #16]
    stp x4, x5, [sp, #32]
    stp x6, x7, [sp, #48]
    str d0, [sp, #64]
    ADR x19, fx
    FXREG XQ_THORNS, damage_type, thorns
    FXREG XQ_IMAGIC, damage_type, indirect_magic
    FXREG XQ_SKULL, damage_type, wither_skull
    FXENT XQ_EVOKER, evoker
    FXENT XQ_RAVAGER, ravager
    FXENT XQ_PUFFER, pufferfish
    FXENT XQ_SULFUR, sulfur_cube
    FXENT XQ_DRAGON, ender_dragon
    FXTAG XQ_TWATER, 2, sensitive_to_impaling
    FXTAG XQ_TARTHRO, 2, sensitive_to_bane_of_arthropods
    CSTR x0, "minecraft:slowness"
    bl _eff_find
    str w0, [x19, #XQ_SLOW]
    CSTR x0, "minecraft:water"
    bl _blk_find
    str w0, [x19, #XQ_WATER]
    CSTR x0, "minecraft:frosted_ice"
    bl _st_find
    str w0, [x19, #XQ_ICE]
    CSTR x0, "minecraft:entity.item.break"
    bl _snd_find
    str w0, [x19, #XQ_BREAK]
    FXTAG XQ_TAIR, 0, air
    ADR x20, fx_melee
    add x21, x19, #XQ_MELEE
    mov w22, #(XQ_NMELEE+XQ_NSHOT)
2:  CSTR x0, "minecraft:damage_type"
    mov x1, x20
    bl _reg_find
    str w0, [x21], #4
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    subs w22, w22, #1
    b.ne 2b
    mov w9, #1
    str w9, [x19, #XQ_READY]
    ldp x0, x1, [sp]
    ldp x2, x3, [sp, #16]
    ldp x4, x5, [sp, #32]
    ldp x6, x7, [sp, #48]
    ldr d0, [sp, #64]
    LEAVE

; Lslot(w0 0..5 in EquipmentSlot order, x1 IV*) -> x0 its SK* or 0 when empty. Leaf, x9, x10
Lslot:
    ldr w9, [x1, #IV_SELECTED]
    cbz w0, 1f
    ADR x9, fx_slots
    ldrb w9, [x9, w0, uxtw]
1:  add x0, x1, x9, lsl #5
    ldp w9, w10, [x0, #SK_ITEM]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    csel x0, x0, xzr, gt
    ret

; Llevel(x0 SK* or 0, x1 enchantment) -> w0 its level, 0 without
Llevel:
    cbz x0, 1f
    ldr x9, [x0, #SK_COMP]
    cbz x9, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _item_ench_level
    bic w0, w0, w0, asr #31
    ldp x29, x30, [sp], #16
1:  ret
2:  mov w0, #0
    ret

; ---------------------------------------------------------------- attributes that only an enchantment or /attribute changes

; _fx_attr(IV* or 0, w1 _vit_attr's number) -> d0: 13 attack knockback, 15 oxygen bonus, 16 explosion knockback resistance, 17 camera
; distance: the base, what the enchantments worn add, and what /attribute did. 0 for another number. 14, the burning time, is in vitals.s
FN _fx_attr
    ENTER
    mov x19, x0
    mov w20, w1
    movi d8, #0
    cmp w1, #AX_CAMERA
    b.ne 1f
    fmov d8, #4.0
    b 5f
1:  cmp w1, #AX_KNOCK
    b.eq 5f
    cmp w1, #AX_OXYGEN
    b.ne 2f
    cbz x19, 5f
    bl Lrespiration
    fmov d8, d0
    b 5f
2:  cmp w1, #AX_BLAST
    b.ne 9f
    cbz x19, 5f
    mov w21, #2                         ; feet, legs, chest, head
3:  mov w0, w21
    mov x1, x19
    bl Lslot
    CSTR x1, "minecraft:blast_protection"
    bl Llevel
    bl Lblast
    fadd d8, d8, d0
    add w21, w21, #1
    cmp w21, #6
    b.lo 3b
5:  mov w0, w20
    fmov d0, d8
    bl _gc_attr
    cmp w20, #AX_BLAST
    b.ne 6f
    bl Lshare
6:  LEAVE
9:  movi d0, #0
    LEAVE

; Lrespiration(x19 IV*) -> d0 what the helmet adds to the oxygen bonus: 1 a level
Lrespiration:
    str x30, [sp, #-16]!
    mov w0, #5
    mov x1, x19
    bl Lslot
    CSTR x1, "minecraft:respiration"
    bl Llevel
    ucvtf d0, w0
    ldr x30, [sp], #16
    ret
; Lblast(w0 level of Blast Protection) -> d0 0.15 and 0.15 a level above the first, added up as f32. Leaf
Lblast:
    movi d0, #0
    cbz w0, 1f
    sub w0, w0, #1
    ucvtf s0, w0
    MOV32 w9, 0x3e19999a                ; 0.15f
    fmov s1, w9
    fmul s0, s1, s0
    fadd s0, s1, s0
    fcvt d0, s0
1:  ret
; Lshare(d0) -> d0 from 0 to 1. Leaf
Lshare:
    movi d1, #0
    fmaxnm d0, d0, d1
    fmov d1, #1.0
    fminnm d0, d0, d1
    ret

; _player_oxygen(IV* or 0) -> d0: environment.rs: the attribute, but at least what the helmet gives
FN _player_oxygen
    ENTER
    mov x19, x0
    mov w1, #AX_OXYGEN
    bl _fx_attr
    fmov d8, d0
    cbz x19, 9f
    bl Lrespiration
    fmaxnm d8, d8, d0
9:  fmov d0, d8
    LEAVE

; _blast_resist() -> d0 the share of a blast's push that the player whose turn it is resists
FN _blast_resist
    ADR x9, _ent_g
    ldr x0, [x9, #G_INV]
    mov w1, #AX_BLAST
    b _fx_attr

; _blast_resist_mob(EN*) -> d0 the same for a mob, with what it wears; 0 for what does not live
FN _blast_resist_mob
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.gt 1f
    movi d0, #0
    ret
1:  ENTER
    mov x19, x0
    movi d8, #0
    bl Lready
    ADR x9, fx
    ldr w9, [x9, #XQ_SULFUR]
    ldr w10, [x19, #EN_TYPE]
    cmp w9, w10
    b.ne 11f
    ldr w9, [x19, #E_PF]
    tbz w9, #18, 11f                    ; PF_ARCH: a sulfur cube with a block in it resists as that block does
    mov x0, x19
    bl _cube_blast
    fmov d8, d0
11: mov w21, #2
2:  mov w0, w21
    bl Lgear
    CSTR x1, "minecraft:blast_protection"
    bl Llevel
    bl Lblast
    fadd d8, d8, d0
    add w21, w21, #1
    cmp w21, #6
    b.lo 2b
    mov x0, x19
    mov w1, #AX_BLAST
    fmov d0, d8
    bl _gc_attr_mob
    bl Lshare
    LEAVE
; Lgear(w0 0..5 in EquipmentSlot order, x19 EN*) -> x0 its SK* or 0 when empty. Leaf
Lgear:
    add x9, x19, #EN_EQUIP
    add x0, x9, x0, lsl #5
    ldp w9, w10, [x0, #SK_ITEM]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    csel x0, x0, xzr, gt
    ret

; _fire_for(x0 who: 1 the player, else EN*, w1 ticks) -> w0 for how long that sets them on fire: igniteForTicks. The burning time is
; 1, or what /attribute made it, less 0.15 for each level of Fire Protection worn. What does not live burns for w1. mobs.rs burning_time
FN _fire_for
    ENTER
    mov x19, x0
    mov w20, w1
    cbz x0, 8f
    cmp x0, #1
    b.eq 3f
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 8f
    mov w1, #AX_BURN
    fmov d0, #1.0
    bl _gc_attr_mob
    fmov d8, d0
    mov w21, #2
    mov w22, #0
1:  mov w0, w21
    bl Lgear
    CSTR x1, "minecraft:fire_protection"
    bl Llevel
    add w22, w22, w0
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    ucvtf d1, w22
    mov x9, #0x3333333333333333         ; 0.15
    movk x9, #0x3fc3, lsl #48
    fmov d2, x9
    fmul d1, d2, d1
    fsub d8, d8, d1
    movi d1, #0
    fmaxnm d8, d8, d1
    b 5f
3:  ADR x9, _ent_g
    ldr x0, [x9, #G_VIT]
    cbz x0, 8f
    mov w1, #AX_BURN
    bl _vit_attr
    fmov d8, d0
5:  scvtf d0, w20
    fmul d0, d0, d8
    fcvtps w0, d0
    LEAVE
8:  mov w0, w20
    LEAVE

; _mob_breath(EN*) -> w0 1: under water it uses no air in this tick. ai.rs decrease_air_supply: nothing is drawn without a bonus
FN _mob_breath
    ENTER
    mov x19, x0
    mov w0, #5
    bl Lgear
    CSTR x1, "minecraft:respiration"
    bl Llevel
    ucvtf d0, w0
    mov x0, x19
    mov w1, #AX_OXYGEN
    bl _gc_attr_mob
    fcmp d0, #0.0
    b.le 8f
    fmov d1, #1.0
    fadd d0, d0, d1
    fdiv d8, d1, d0
    add x0, x19, #EN_RNG
    bl _lr_double
    fcmp d0, d8
    cset w0, ge
    LEAVE
8:  mov w0, #0
    LEAVE

; _fx_camera() -> s0 how far behind the player the camera stands
FN _fx_camera
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, #0
    mov w1, #AX_CAMERA
    bl _fx_attr
    fcvt s0, d0
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- Mending

; _mend_xp(IV*, w1 experience, LR*) -> w0 what is left for the player. ExperienceOrb.repairPlayerItems: a random damaged piece with
; Mending takes it, two points of wear for each, until nothing is left of one or the other. Without a piece nothing is drawn.
FN _mend_xp
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov x21, x2
1:  cmp w20, #0
    b.le 9f
    mov w22, #0                         ; how many could take it
    mov w23, #0
2:  mov w0, w23
    mov x1, x19
    bl Lslot
    cbz x0, 3f
    mov x24, x0
    CSTR x1, "minecraft:mending"
    bl Llevel
    cbz w0, 3f
    mov x0, x24
    bl _item_damaged
    cbz w0, 3f
    strb w23, [sp, w22, uxtw]
    add w22, w22, #1
3:  add w23, w23, #1
    cmp w23, #6
    b.lo 2b
    cbz w22, 9f
    mov x0, x21
    mov w1, w22
    bl _lr_bound
    ldrb w0, [sp, w0, uxtw]
    mov x1, x19
    bl Lslot
    ucvtf s0, w20
    fadd s0, s0, s0
    fcvtzu w9, s0                       ; what it could repair
    ldr w10, [x0, #SK_DAMAGE]
    cmp w9, w10
    csel w11, w9, w10, lo               ; what it does
    umull x12, w11, w20
    udiv x12, x12, x9
    sub w10, w10, w11
    str w10, [x0, #SK_DAMAGE]
    sub w20, w20, w12
    ldr w9, [x19, #IV_CHANGED]
    add w9, w9, #1
    str w9, [x19, #IV_CHANGED]
    b 1b
9:  bic w0, w20, w20, asr #31
    LEAVE

; ---------------------------------------------------------------- Thorns

; Lattack(x2 attacker, w3 damage type, x4 what hit or 0, w5 1 when the player still lives) -> w0 1 when it was an attack: only those
; run post-attack effects (combat.rs post_attack). Not a roar, a pufferfish's or a cube's touch, a snowball, an explosion, /damage.
; Leaves x2-x5 alone
Lattack:
    ldr w9, [x2, #EN_TYPE]
    ADR x10, fx
    cbnz x4, 3f
    ldr w11, [x10, #XQ_IMAGIC]          ; an evoker's fangs, but not a guardian's ray
    cmp w3, w11
    b.ne 1f
    ldr w11, [x10, #XQ_EVOKER]
    cmp w9, w11
    cset w0, eq
    ret
1:  ldp w11, w12, [x10, #XQ_PUFFER]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    b.eq 8f
    ldr w11, [x10, #XQ_RAVAGER]
    cmp w9, w11
    b.ne 2f
    ldr w11, [x2, #EN_DATA0+12]         ; roarTick: it does not bite while it roars
    cmp w11, #0
    b.gt 8f
2:  add x10, x10, #XQ_MELEE
    mov w11, #XQ_NMELEE
    b 5f
3:  ldr w11, [x10, #XQ_SKULL]           ; WitherSkull.onHitEntity: only if the player lives through it
    cmp w3, w11
    b.ne 4f
    cbz w5, 8f
4:  add x10, x10, #XQ_SHOT
    mov w11, #XQ_NSHOT
5:  ldr w12, [x10], #4
    cmp w12, w3
    b.eq 7f
    subs w11, w11, #1
    b.ne 5b
8:  mov w0, #0
    ret
7:  mov w0, #1
    ret

; _thorns_hit(IV*, LVL*, EN *attacker or 0 or 1, w3 damage type, EN *what hit or 0, w5 1 when the player still lives): after a hit on
; the player that landed. The dragon is not answered here but by _thorns_run: refused hits count for it too
FN _thorns_hit
    cmp x2, #1
    b.ls 9f
    cbz x0, 9f
    cbz x1, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl Lready
    FXID 9, XQ_DRAGON
    ldr w10, [x2, #EN_TYPE]
    mov w0, #0
    cmp w9, w10
    b.eq 1f
    bl Lattack
1:  mov w9, w0
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz w9, 9f
    b _thorns_run
9:  ret

; _thorns_run(IV*, LVL*, EN *attacker): enchant_effects.rs thorns. Every piece held or worn with Thorns: 15 % a level (the level's
; random) for 1 to 5 damage (the attacker's own), then the piece wears by 2. A dead attacker stops neither
FN _thorns_run
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl Lready
    mov w22, #0
1:  mov w0, w22
    mov x1, x19
    bl Lslot
    mov x23, x0
    CSTR x1, "minecraft:thorns"
    bl Llevel
    cbz w0, 3f
    sub w9, w0, #1
    scvtf s8, w9
    MOV32 w9, 0x3e19999a                ; 0.15f, linear
    fmov s1, w9
    fmul s8, s1, s8
    fadd s8, s1, s8
    add x0, x20, #LVL_RNG
    bl _lr_float
    fcmp s0, s8
    b.pl 3f
    ldr w9, [x21, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 2f
    add x0, x21, #EN_RNG
    bl _lr_float
    fmov s1, #4.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    mov x0, x21
    FXID 1, XQ_THORNS
    mov x2, #1
    bl _ent_hurt
2:  mov x0, x23
    mov w1, #2
    bl Lwear
3:  add w22, w22, #1
    cmp w22, #6
    b.lo 1b
    LEAVE

; Lwear(x0 SK* of the player's, w1 points, x19 IV*, x20 LVL*): native_living_refs.rs damage_player_equipment, with the noise of
; vitals.s Lbroke. Nothing for a creative player
Lwear:
    ENTER
    mov x21, x0
    mov w22, w1
    ldr w23, [x21, #SK_ITEM]
    ADR x9, _ent_g
    ldr w3, [x9, #G_PFLAGS]
    tst w3, #EPF_CREATIVE
    cset w24, ne
    bl _vit_random
    mov x25, x0
    mov x2, x0
    mov x0, x21
    mov w1, w22
    mov w3, w24
    bl _combat_durability
    mov w22, w0
    ldr w9, [x19, #IV_CHANGED]
    add w9, w9, #1
    str w9, [x19, #IV_CHANGED]
    cbz w22, 9f
    mov w0, w23
    bl _stat_broke
    mov x0, x25
    bl _lr_float
    MOV32 w9, 0x3ecccccd                ; 0.4f
    fmov s1, w9
    fmul s0, s0, s1
    MOV32 w9, 0x3f4ccccd                ; 0.8f
    fmov s3, w9
    fadd s4, s3, s0
    FXID 1, XQ_BREAK
    tbnz w1, #31, 9f
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    cbz x9, 9f
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    mov x0, x20
    bl _lvl_sound
9:  LEAVE

; ---------------------------------------------------------------- Impaling, Bane of Arthropods

; _ench_impaling(const SK* or 0, w1 entity type) -> s0 2.5 a level against what is sensitive to it, else 0
FN _ench_impaling
    ENTER
    mov x19, x0
    mov w20, w1
    movi d8, #0
    CSTR x1, "minecraft:impaling"
    bl Llevel
    cbz w0, 9f
    mov w21, w0
    bl Lready
    FXID 0, XQ_TWATER
    mov w1, w20
    bl _tag_has
    cbz w0, 9f
    sub w9, w21, #1
    scvtf s0, w9
    fmov s1, #2.5
    fmul s0, s1, s0
    fadd s8, s1, s0
9:  fmov s0, s8
    LEAVE

; _bane_slow(EN *victim, const SK *weapon or 0): after a blow that landed. Slowness IV for 1.5 s and up to half a second more a level,
; on arthropods. Three draws of the victim's own random: which effect, how long, how strong (enchant_effects.rs apply_mob_effect)
FN _bane_slow
    ENTER
    mov x19, x0
    mov x0, x1
    CSTR x1, "minecraft:bane_of_arthropods"
    bl Llevel
    cbz w0, 9f
    mov w20, w0
    bl Lready
    ldr s0, [x19, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 9f
    FXID 0, XQ_TARTHRO
    ldr w1, [x19, #EN_TYPE]
    bl _tag_has
    cbz w0, 9f
    add x0, x19, #EN_RNG
    mov w1, #1
    bl _lr_bound
    add x0, x19, #EN_RNG
    bl _lr_float
    sub w9, w20, #1
    scvtf s1, w9
    fmov s2, #0.5
    fmul s1, s2, s1
    fmov s2, #1.5
    fadd s1, s2, s1                     ; the longest
    fsub s1, s1, s2
    fmul s0, s0, s1
    fadd s0, s0, s2
    fmov s1, #20.0
    fmul s0, s0, s1
    fcvtas w21, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    mov x0, x19
    FXID 1, XQ_SLOW
    mov w2, #3
    mov w3, w21
    mov w4, #6
    bl _ent_add_effect
9:  LEAVE

; ---------------------------------------------------------------- suspicious stew

; _stew_eat(VT*, const SK*): consume.rs finish_consuming. Every entry becomes an effect of strength I, in order, 160 ticks by default
FN _stew_eat
    ENTER NV_SIZE*3 + NI_SIZE + 96
.set SE_LIST, 0
.set SE_ONE, NV_SIZE
.set SE_VAL, 2*NV_SIZE
.set SE_NI, 3*NV_SIZE
.set SE_EI, SE_NI+NI_SIZE
.set SE_NAME, SE_EI+16
    mov x19, x0
    mov x0, x1
    CSTR x1, "minecraft:suspicious_stew_effects"
    add x2, sp, #SE_LIST
    bl _item_comp_get
    cbz w0, 9f
    add x0, sp, #SE_NI
    add x1, sp, #SE_LIST
    bl _nbtr_iter
1:  add x0, sp, #SE_NI
    add x1, sp, #SE_ONE
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #SE_VAL
    add x1, sp, #SE_ONE
    CSTR x2, "id"
    bl _nbtr_get
    cbz w0, 1b
    add x0, sp, #SE_VAL
    add x1, sp, #SE_NAME
    mov w2, #80
    bl _nbtr_str
    tbnz w0, #31, 1b
    add x0, sp, #SE_NAME
    bl _eff_find
    tbnz w0, #31, 1b
    mov w20, w0
    mov w21, #160
    add x0, sp, #SE_VAL
    add x1, sp, #SE_ONE
    CSTR x2, "duration"
    bl _nbtr_get
    cbz w0, 2f
    add x0, sp, #SE_VAL
    bl _nbtr_int
    mov w21, w0
2:  stp w20, wzr, [sp, #SE_EI+EI_ID]
    mov w9, #6
    stp w21, w9, [sp, #SE_EI+EI_DUR]
    mov x0, x19
    add x1, sp, #SE_EI
    bl _vit_effect_add
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- Frost Walker

; _frost_enter(): a world is entered
FN _frost_enter
    ADR x0, frost
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    add x0, x0, #FR_BOOTS
    b _item_clear

; _frost_immune(IV*) -> w0 1 when what the player wears spares them the damage types in #burn_from_stepping
FN _frost_immune
    cbz x0, 1f
    add x0, x0, #36*SK_SIZE
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #0
    b.le 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, "minecraft:frost_walker"
    bl Llevel
    cmp w0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret

; _frost_tick(PL*, LVL*, IV*, w3 1 when they landed in this tick, w4 1 when riding): enchant_effects.rs location_changed_effects. In
; another block, on landing, back from spectating, or with other boots that are not broken: the water around turns to ice
FN _frost_tick
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w4
    bl Lready
    ADR x23, frost
    ldp d8, d9, [x19, #PL_POS]
    ldr d10, [x19, #PL_POS+16]
    fcvtms w9, d8
    fcvtms w10, d9
    fcvtms w11, d10
    ldp w12, w13, [x23, #FR_BLOCK]
    ldp w14, w15, [x23, #FR_BLOCK+8]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    ccmp w11, w14, #0, eq
    cset w24, ne
    and w24, w24, w15                   ; nothing to compare with in the first tick
    orr w24, w24, w3
    stp w9, w10, [x23, #FR_BLOCK]
    mov w12, #1
    stp w11, w12, [x23, #FR_BLOCK+8]
    ldr w9, [x19, #PL_MODE]
    ldr w10, [x23, #FR_MODE]
    str w9, [x23, #FR_MODE]
    cmp w10, #GM_SPECTATOR
    ccmp w9, #GM_SPECTATOR, #4, eq
    csinc w24, w24, wzr, eq
    add x25, x21, #36*SK_SIZE           ; the boots
    mov x0, x25
    add x1, x23, #FR_BOOTS
    bl _item_same
    eor w26, w0, #1
    cbz w26, 11f
    add x0, x23, #FR_BOOTS
    mov x1, x25
    bl _item_copy
11: orr w10, w24, w26
    cbz w10, 9f
    ldr w9, [x25, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    mov x0, x25
    CSTR x1, "minecraft:frost_walker"
    bl Llevel
    cbz w0, 9f
    mov w27, w0
    cbnz w22, 9f
    ldr w9, [x19, #PL_FLAGS]
    tbz w9, #0, 9f                      ; PF_GROUND
    cbnz w24, 1f
    mov x0, x25                         ; new boots, but broken ones do nothing
    bl _item_maxdmg
    cbz w0, 1f
    ldr w9, [x25, #SK_DAMAGE]
    cmp w9, w0
    b.ge 9f
1:  fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov x0, x20
    mov w1, w27
    mov x2, #1
    bl _frost_disk
9:  LEAVE

; _frost_disk(LVL*, w1 level, x2 whose: 1 the player or EN*, d0-d2 where they stand) -> w0 blocks frozen. ReplaceDisk: water sources
; under air within 2 + level blocks, where nobody is in the way, z before x
FN _frost_disk
    ENTER 16
    mov x19, x0
    str x2, [sp]
    fmov d8, d0
    fmov d9, d2
    str wzr, [sp, #8]
    add w20, w1, #2
    mov w9, #16
    cmp w20, w9
    csel w20, w20, w9, lt               ; radius
    mul w9, w20, w20
    scvtf d10, w9
    fcvtms w21, d0
    fcvtms w22, d1
    sub w22, w22, #1
    fcvtms w23, d2
    bl Lready
    ldr w28, [x19, #LVL_AUTH]
    cbz w28, 9f                         ; a server freezes by itself
    FXID 28, XQ_ICE
    tbnz w28, #31, 9f
    neg w24, w20
1:  neg w25, w20
2:  add w26, w21, w25
    add w27, w23, w24
    fmov d3, #0.5
    scvtf d0, w26
    fadd d0, d0, d3
    fsub d0, d0, d8
    scvtf d1, w27
    fadd d1, d1, d3
    fsub d1, d1, d9
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fcmp d0, d10
    b.ge 4f
    ; air above
    mov x0, x19
    mov w1, w26
    add w2, w22, #1
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    FXID 0, XQ_TAIR
    bl _tag_has
    cbz w0, 4f
    ; the block water, a source
    mov x0, x19
    mov w1, w26
    mov w2, w22
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    FXID 10, XQ_WATER
    cmp w9, w10
    b.ne 4f
    ldrb w9, [x0, #ST_FLEVEL]
    cmp w9, #8                          ; full and not falling: a source
    b.ne 4f
    ADR x9, _blk_fx
    ldr x9, [x9, #8*FX_UNOBSTRUCTED]
    cbz x9, 3f
    mov x0, x19
    mov w1, w26
    mov w2, w22
    mov w3, w27
    mov w4, w28
    blr x9
    cbz w0, 4f
3:  mov x0, x19
    mov w1, w26
    mov w2, w22
    mov w3, w27
    mov w4, w28
    mov w5, #UPD_ALL
    bl _lvl_set
    tbnz w0, #31, 4f
    ldr w9, [sp, #8]
    add w9, w9, #1
    str w9, [sp, #8]
    mov x0, x19
    mov w1, #GE_block_place
    ldr x2, [sp]
    mov x3, #0
    mov w4, w28
    fmov d3, #0.5
    scvtf d0, w26
    scvtf d1, w22
    scvtf d2, w27
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    bl _ge_post
4:  add w25, w25, #1
    cmp w25, w20
    b.le 2b
    add w24, w24, #1
    cmp w24, w20
    b.le 1b
9:  ldr w0, [sp, #8]
    LEAVE

; ---------------------------------------------------------------- goat horns: using_item.rs use_instrument, items.rs instrument
; What the pack's instrument/*.json hold is not in ours: all eight last 7 seconds and carry 256 blocks, and wear nothing
.set HN_TICKS, 140
.section __TEXT,__const
hn_names:                               ; the numbers of item.goat_horn.sound.*
    .asciz "ponder"
    .asciz "sing"
    .asciz "seek"
    .asciz "feel"
    .asciz "admire"
    .asciz "call"
    .asciz "yearn"
    .asciz "dream"
    .byte 0
.text
.p2align 2
; Lhorn(const SK*) -> w0 its sound event or -1, w1 ticks, s0 volume; w1 0: no horn, or an instrument nobody knows
Lhorn:
    ENTER 2*NV_SIZE+160
    mov x19, x0
    cbz x0, 8f
    ldp w20, w9, [x0, #SK_ITEM]
    cmp w9, #0
    b.le 8f
    CSTR x0, "minecraft:goat_horn"
    bl _item_find
    cmp w0, w20
    b.ne 8f
    ldr x9, [x19, #SK_COMP]
    cbz x9, 2f
    mov x0, x19
    CSTR x1, "!minecraft:instrument"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 8f
    mov x0, x19
    CSTR x1, "minecraft:instrument"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.eq 5f
    cmp w0, #TAG_STRING
    b.ne 2f
    mov x0, sp
    add x1, sp, #2*NV_SIZE
    mov x2, #128
    bl _nbtr_str
    ; <name>_goat_horn, minecraft: or nothing before it
    add x20, sp, #2*NV_SIZE
    mov x0, x20
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    add x9, x20, #10
    cmp w0, #0
    csel x20, x9, x20, eq
    ADR x21, hn_names
    mov w22, #0
1:  mov x0, x21
    bl _strlen
    mov x23, x0
    mov x0, x20
    mov x1, x21
    mov x2, x23
    bl _strncmp
    cbnz w0, 11f
    add x0, x20, x23
    CSTR x1, "_goat_horn"
    bl _strcmp
    cbz w0, 3f
11: add x21, x21, x23
    add x21, x21, #1
    add w22, w22, #1
    ldrb w9, [x21]
    cbnz w9, 1b
    b 8f
2:  mov w22, #0                         ; ponder is what every horn plays without a word
3:  add x0, sp, #2*NV_SIZE
    mov x1, #128
    CSTR x2, "minecraft:item.goat_horn.sound.%d"
    str x22, [sp, #-16]!
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #2*NV_SIZE
    bl _snd_find
    mov w1, #HN_TICKS
    fmov s0, #16.0
    LEAVE
5:  ; the instrument itself: sound_event, use_duration, range
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "use_duration"
    bl _nbtr_get
    movi d8, #0
    cbz w0, 6f
    add x0, sp, #NV_SIZE
    bl _nbtr_num
    fcvt s0, d0
    fmov s1, #20.0
    fmul s8, s0, s1
6:  fcvtms w21, s8                      ; Mth.floor
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "range"
    bl _nbtr_get
    movi d8, #0
    cbz w0, 7f
    add x0, sp, #NV_SIZE
    bl _nbtr_num
    fcvt s0, d0
    fmov s1, #16.0
    fdiv s8, s0, s1
7:  add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "sound_event"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 71f
    ldp q0, q1, [sp, #NV_SIZE]
    ldr q2, [sp, #NV_SIZE+32]
    stp q0, q1, [sp]
    str q2, [sp, #32]
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "sound_id"
    bl _nbtr_get
71: cmp w0, #TAG_STRING
    mov w0, #-1
    b.ne 72f
    add x0, sp, #NV_SIZE
    add x1, sp, #2*NV_SIZE
    mov x2, #128
    bl _nbtr_str
    add x0, sp, #2*NV_SIZE
    bl _snd_find
72: cmp w21, #1
    csinc w1, w21, wzr, ge              ; it is held for a moment at least
    fmov s0, s8
    LEAVE
8:  mov w0, #-1
    mov w1, #0
    movi d0, #0
    LEAVE

; _horn_ticks(const SK*) -> w0 how long this horn is held up, and its cooldown; 0 when it is none that plays
FN _horn_ticks
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lhorn
    mov w0, w1
    ldp x29, x30, [sp], #16
    ret

; _horn_play(const SK*, PL*, LVL*) -> w0 its ticks: it is heard, by the others too, and counts. The caller lets the use and the
; cooldown begin: itemuse.s _iu_horn
FN _horn_play
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl Lhorn
    cbz w1, 9f
    mov w22, w0
    mov w23, w1
    fmov s8, s0
    tbnz w22, #31, 1f
    mov w1, #CAT_RECORDS
    mov w2, #0
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    fmov s3, s8
    fmov s4, #1.0
    bl _se_start
    ADR x9, hornplay
    str w0, [x9]
    mov w0, w22                         ; whoever else is here
    mov x1, x20
    fmov s0, s8
    bl _srv_horn
1:  ldr w9, [x21, #LVL_AUTH]
    cbz w9, 2f
    mov x0, x21
    mov w1, #GE_instrument_play
    mov x2, #1                          ; the player
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    bl _ge_post
    ldr w0, [x19, #SK_ITEM]
    bl _stat_used
2:  mov w0, w23
    LEAVE
9:  mov w0, #0
    LEAVE

; _horn_follow(PL*): every tick: the call goes where its player goes. Leaves nothing alone
FN _horn_follow
    ADR x9, hornplay
    ldr w9, [x9]
    cbnz w9, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x9, [sp, #16]
    mov w0, w9
    bl _se_playing
    cbz w0, 2f
    ldp x9, x0, [sp, #16]
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    bl _se_move
    b 3f
2:  ADR x9, hornplay
    str wzr, [x9]
3:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- an arrow that hurt a player: lan_pvp.rs, apply_packet.rs
.set PF_SILENT, 32768                   ; entity.s, in E_PF
; _arrow_told(const EN *arrow): it hurt the player whose turn it is. Another player who shot it hears so, unless it is silent
FN _arrow_told
    ldr w9, [x0, #E_PF]
    tst w9, #PF_SILENT
    b.ne 1f
    ldr w0, [x0, #EN_OWNER]
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    cmp w0, #0
    ccmp w0, w9, #4, ne
    b.eq 1f
    b _srv_ding
1:  ret

; _server_sound(w0 game event 6 or 9): what a server lets this player alone hear: their arrow hurt a player; a puffer fish stung
FN _server_sound
    ENTER
    mov w19, w0
    bl _iu_who
    cbz x0, 9f
    mov x20, x0
    CSTR x0, "minecraft:entity.arrow.hit_player"
    CSTR x1, "minecraft:entity.puffer_fish.sting"
    cmp w19, #6
    csel x0, x0, x1, eq
    bl _snd_find
    tbnz w0, #31, 9f
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    cmp w19, #6
    b.ne 1f
    ldr s5, [x20, #PL_EYE]
    fcvt d5, s5
    fadd d1, d1, d5
    MOV32 w9, 0x3e3851ec                ; 0.18
    fmov s3, w9
    MOV32 w9, 0x3ee66666                ; 0.45
    fmov s4, w9
1:  mov w1, #CAT_AUTO                   ; players, neutral
    bl _se_play
9:  LEAVE

; what a build without the sounds, the host or the item use does
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; see statweak.inc
.irp f, _se_start, _se_playing, _se_move, _se_play, _srv_horn, _srv_ding, _iu_who
.globl \f
.weak_definition \f
\f: mov x0, #0
    ret
.endr
.globl _cube_blast                     ; animal_land_cube.s
.weak_definition _cube_blast
_cube_blast:
    movi d0, #0
    ret
.include "attrweak.inc"               ; without gamecmd.s: what /attribute did
