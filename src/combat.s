; The player's side of a fight: attack strength, the melee attack with critical hits, sprint knockback
; and sweeping, picking the entity under the crosshair, what a shield takes, durability with Unbreaking,
; bow power and the start of thrown and shot things. Main thread only, one local player (vitals.s).
; Ported from reference/horizon; every function names its source file.
;   hw = crates/horizon-world/src    hc = crates/horizon-client/src    hi = crates/horizon-items/src
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "score.inc"
.include "stats.inc"

; ---------------------------------------------------------------- looked up once by _combat_init
.set Q_READY, 0
.set Q_ATTACK, 4        ; damage type player_attack
.set Q_SWORDS, 8        ; item tag
.set Q_SMITE, 12        ; entity type tags
.set Q_ARTHRO, 16
.set Q_NOSHIELD, 20     ; damage type tag bypasses_shield
.set Q_ENCHARMOR, 24    ; item tag enchantable/armor
.set Q_BLIND, 28        ; effect
.set Q_SND, 32          ; u32[6]: knockback, sweep, crit, strong, weak, nodamage
.set Q_ENCH, 64         ; f32[2] base, per level above 1: sharpness, smite, bane, knockback, fire aspect
.set Q_UNBREAK, 112     ; f32[8] numerator base, per level, denominator base, per level: armour, then the rest
.set Q_SWEEP, 144       ; f32[4] the same for sweeping edge's ratio
.set Q_LASTITEM, 160    ; u32 item in the main hand last tick
.set Q_SIZE, 176
.set QS_KNOCK, 0
.set QS_SWEEP, 1
.set QS_CRIT, 2
.set QS_STRONG, 3
.set QS_WEAK, 4
.set QS_NODAMAGE, 5
.set QE_SHARP, 0
.set QE_SMITE, 8
.set QE_BANE, 16
.set QE_KNOCK, 24
.set QE_FIRE, 32
.set ITX_WEAPON, 57     ; u8 item_damage_per_attack (tools/pack/build.py)
.set MAXFOUND, 256

.zerofill __DATA,__bss,Lq,Q_SIZE,4
.zerofill __DATA,__common,_combat_skip_fn,8,3    ; (EN*) -> w0 1 when _combat_pick passes it by; 0 = nobody
.globl _combat_skip_fn
.zerofill __DATA,__bss,Lpickable,256,4  ; by entity type
.zerofill __DATA,__bss,Lfound,8*MAXFOUND,4

.macro LITS s, bits
    MOV32 w17, \bits
    fmov \s, w17
.endm
.macro LITD d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm
.macro NAME text
    .section __TEXT,__cstring,cstring_literals
Lnm\@: .asciz "\text"
    .section __DATA,__const
    .quad Lnm\@
.endm
.set F_0_2, 0x3e4ccccd
.set F_0_8, 0x3f4ccccd
.set F_0_9, 0x3f666666
.set F_RAD, 0x3c8efa35          ; 0.017453292f

.section __TEXT,__const
.p2align 3
Lk1em9:   .double 1.0e-9
Lk1em5f:  .double 9.999999747378752e-06 ; 1.0e-5f
Lkpt4f:   .double 0.4000000059604645    ; 0.4f
Lk06:     .double 0.6
Lk01f:    .double 0.10000000149011612   ; 0.1f
Lkspread: .double 0.0172275
Lk90:     .double 1.5707963705062866    ; f64(0.017453292f * 90f)
Lkspeed:  .double 0.10000000149011612   ; movement speed attribute, 0.1f

.section __DATA,__const
.p2align 3
Lsounds:
    NAME "minecraft:entity.player.attack.knockback"
    NAME "minecraft:entity.player.attack.sweep"
    NAME "minecraft:entity.player.attack.crit"
    NAME "minecraft:entity.player.attack.strong"
    NAME "minecraft:entity.player.attack.weak"
    NAME "minecraft:entity.player.attack.nodamage"
    .quad 0
; enchantment, path of its value (base and per_level_above_first follow)
Lench:
    NAME "enchantment/sharpness"
    NAME "effects|minecraft:damage|0|effect|value|%s"
    NAME "enchantment/smite"
    NAME "effects|minecraft:damage|0|effect|value|%s"
    NAME "enchantment/bane_of_arthropods"
    NAME "effects|minecraft:damage|0|effect|value|%s"
    NAME "enchantment/knockback"
    NAME "effects|minecraft:knockback|0|effect|value|%s"
    NAME "enchantment/fire_aspect"
    NAME "effects|minecraft:post_attack|0|effect|duration|%s"
    .quad 0
Lfrac:
    NAME "enchantment/unbreaking"
    NAME "effects|minecraft:item_damage|0|effect|chance|numerator|%s"
    NAME "enchantment/unbreaking"
    NAME "effects|minecraft:item_damage|0|effect|chance|denominator|%s"
    NAME "enchantment/unbreaking"
    NAME "effects|minecraft:item_damage|1|effect|chance|numerator|%s"
    NAME "enchantment/unbreaking"
    NAME "effects|minecraft:item_damage|1|effect|chance|denominator|%s"
    NAME "enchantment/sweeping_edge"
    NAME "effects|minecraft:attributes|0|amount|numerator|%s"
    NAME "enchantment/sweeping_edge"
    NAME "effects|minecraft:attributes|0|amount|denominator|%s"
    .quad 0
; Things without health the crosshair can still pick: hc/game/mobs/creatures/projectile_targets.rs
; pickable_object_targets and hc/game/entities/{melee,pick_entity}.rs. Besides these: boats, minecarts
; and the tag redirectable_projectile.
Lobjects:
    NAME "minecraft:tnt"
    NAME "minecraft:falling_block"
    NAME "minecraft:item_frame"
    NAME "minecraft:glow_item_frame"
    NAME "minecraft:painting"
    NAME "minecraft:leash_knot"
    NAME "minecraft:end_crystal"
    NAME "minecraft:interaction"
    NAME "minecraft:shulker_bullet"
    .quad 0

; _combat_init(): once after _pack_open; _vit_init calls it
FN _combat_init
    ENTER 32
    ADR x28, Lq
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    str w0, [x28, #Q_ATTACK]
    mov w0, #1
    CSTR x1, "minecraft:swords"
    bl _tag_find
    str w0, [x28, #Q_SWORDS]
    mov w0, #1
    CSTR x1, "minecraft:enchantable/armor"
    bl _tag_find
    str w0, [x28, #Q_ENCHARMOR]
    mov w0, #2
    CSTR x1, "minecraft:sensitive_to_smite"
    bl _tag_find
    str w0, [x28, #Q_SMITE]
    mov w0, #2
    CSTR x1, "minecraft:sensitive_to_bane_of_arthropods"
    bl _tag_find
    str w0, [x28, #Q_ARTHRO]
    mov w0, #5
    CSTR x1, "minecraft:bypasses_shield"
    bl _tag_find
    str w0, [x28, #Q_NOSHIELD]
    CSTR x0, "minecraft:blindness"
    bl _eff_find
    str w0, [x28, #Q_BLIND]
    ADR x19, Lsounds
    add x20, x28, #Q_SND
1:  ldr x0, [x19], #8
    cbz x0, 2f
    bl _snd_find
    str w0, [x20], #4
    b 1b
2:  ADR x0, Lench
    add x1, x28, #Q_ENCH
    bl Lvalues
    ADR x0, Lfrac
    add x1, x28, #Q_UNBREAK
    bl Lvalues
    ; what can be picked besides living things
    ADR x27, Lpickable
    mov x0, x27
    mov w1, #0
    mov x2, #256
    bl _memset
    ADR x19, Lobjects
3:  ldr x0, [x19], #8
    cbz x0, 4f
    bl _ent_find
    cmp w0, #256
    b.hs 3b
    mov w9, #1
    strb w9, [x27, w0, uxtw]
    b 3b
4:  mov w0, #2
    CSTR x1, "minecraft:redirectable_projectile"
    bl _tag_find
    mov w20, w0
    mov w19, #0
5:  mov w0, w20
    mov w1, w19
    bl _tag_has
    cbnz w0, 6f
    CSTR x0, "minecraft:entity_type"
    mov w1, w19
    bl _reg_name
    cbz x0, 7f
    mov x21, x0
    CSTR x1, "_boat"
    bl _strstr
    cbnz x0, 6f
    mov x0, x21
    CSTR x1, "_raft"
    bl _strstr
    cbnz x0, 6f
    mov x0, x21
    CSTR x1, "minecart"
    bl _strstr
    cbz x0, 7f
6:  mov w9, #1
    strb w9, [x27, w19, uxtw]
7:  add w19, w19, #1
    cmp w19, #256
    b.lo 5b
    mov w9, #-1
    str w9, [x28, #Q_LASTITEM]
    mov w9, #1
    str w9, [x28, #Q_READY]
    LEAVE

; Lvalues(x0 table of file, path with %s; x1 f32 *out): base and per_level_above_first of each. 0 when missing.
Lvalues:
    ENTER 224
    mov x19, x0
    mov x20, x1
1:  ldr x21, [x19], #8
    cbz x21, 9f
    ldr x22, [x19], #8
    mov x0, x21
    mov x1, sp
    bl _json_file
    mov x23, x0
    ldr x24, [sp]
    CSTR x25, "base"
    mov w26, #0
2:  movi d8, #0
    cbz x23, 3f
    sub sp, sp, #16
    str x25, [sp]
    add x0, sp, #16+64
    mov x1, #128
    mov x2, x22
    bl _snprintf
    add sp, sp, #16
    mov x0, x23
    mov x1, x24
    add x2, sp, #64
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 3f
    ldr w9, [sp, #16+JV_TYPE]
    cmp w9, #'n'
    b.ne 3f
    ldp x1, x2, [sp, #16+JV_PTR]
    cmp x2, #30
    b.hi 3f
    add x0, sp, #192
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #192
    mov x1, #0
    bl _strtod
    fcvt s8, d0
3:  str s8, [x20], #4
    CSTR x25, "per_level_above_first"
    add w26, w26, #1
    cmp w26, #2
    b.lo 2b
    b 1b
9:  LEAVE

; Llinear(x0 f32[2], w1 level) -> s0 base + per level * (level - 1), 0 for level 0. Leaf.
Llinear:
    movi d0, #0
    cmp w1, #0
    b.le 1f
    ldp s0, s1, [x0]
    sub w1, w1, #1
    scvtf s2, w1
    fmul s1, s1, s2
    fadd s0, s0, s1
1:  ret

; Lheld(IV*) -> SK* in the main hand or NULL. Leaf.
Lheld:
    cbz x0, 1f
    ldr w9, [x0, #IV_SELECTED]
    add x0, x0, x9, lsl #5
    ldp w9, w10, [x0, #SK_ITEM]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    csel x0, x0, xzr, gt
1:  ret

; Lsnd(PL*, LVL*, w2 QS_*): an attack sound at the player, volume 1, pitch 1
Lsnd:
    cbz x1, 1f
    ADR x9, Lq+Q_SND
    ldr w9, [x9, w2, uxtw #2]
    tbnz w9, #31, 1f
    ldp d0, d1, [x0, #PL_POS]
    ldr d2, [x0, #PL_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    mov x0, x1
    mov w1, w9
    b _lvl_sound
1:  ret

; ---------------------------------------------------------------- attack strength: hc/attack_strength.rs

; _combat_tick(VT*, const IV*): the ticker goes up; another item in the main hand starts it again
FN _combat_tick
    ldr w9, [x0, #VT_ATKSTR]
    add w9, w9, #1
    ldr w10, [x1, #IV_SELECTED]
    add x10, x1, x10, lsl #5
    ldp w10, w11, [x10, #SK_ITEM]
    cmp w11, #0
    csel w10, w10, wzr, gt
    ADR x12, Lq
    ldr w11, [x12, #Q_LASTITEM]
    str w10, [x12, #Q_LASTITEM]
    cmp w10, w11
    csel w9, w9, wzr, eq
    str w9, [x0, #VT_ATKSTR]
    ret

; _combat_delay(d0 attack speed) -> s0 ticks to full strength. getCurrentItemAttackStrengthDelay. Leaf.
FN _combat_delay
    fmov d1, #1.0
    fdiv d0, d1, d0
    fmov d1, #20.0
    fmul d0, d0, d1
    fcvt s0, d0
    ret

; _combat_scale(const VT*, s0 a) -> s0 attack strength 0..1; a = 0.5 for an attack, the partial tick for the HUD
FN _combat_scale
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str s0, [sp, #24]
    mov w1, #1                      ; attack speed
    bl _vit_attr
    bl _combat_delay
    ldr x0, [sp, #16]
    ldr s1, [sp, #24]
    ldr w9, [x0, #VT_ATKSTR]
    scvtf s2, w9
    fadd s1, s2, s1
    fdiv s0, s1, s0
    movi d1, #0
    fmaxnm s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    ldp x29, x30, [sp], #32
    ret

; _combat_factor(s0 strength) -> s0 0.2 + strength * strength * 0.8, what is left of the damage. Leaf.
FN _combat_factor
    LITS s1, F_0_8
    fmul s0, s0, s0
    fmul s0, s0, s1
    LITS s1, F_0_2
    fadd s0, s1, s0
    ret

; _combat_sweep_base(s0 ratio, s1 attack damage, s2 strength) -> s0 damage to the neighbours.
; hc/game/items/mace.rs sweep_base_damage. Leaf but for _combat_factor.
FN _combat_sweep_base
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    fmul s3, s0, s1
    fmov s0, s2
    bl _combat_factor
    fmul s0, s3, s0
    fmov s1, #1.0
    fadd s0, s1, s0
    ldp x29, x30, [sp], #16
    ret

; _combat_enchant_bonus(const SK *weapon or NULL, w1 entity type of the victim) -> s0 extra damage of
; Sharpness, Smite and Bane of Arthropods. hi/enchant.rs modify_damage
FN _combat_enchant_bonus
    ENTER 0
    mov x19, x0
    mov w20, w1
    movi d8, #0
    cbz x19, 9f
    ldr x9, [x19, #SK_COMP]
    cbz x9, 9f
    ADR x28, Lq
    CSTR x1, "minecraft:sharpness"
    bl _item_ench_level
    mov w1, w0
    add x0, x28, #Q_ENCH+QE_SHARP
    bl Llinear
    fadd s8, s8, s0
    ldr w0, [x28, #Q_SMITE]
    mov w1, w20
    bl _tag_has
    cbz w0, 1f
    mov x0, x19
    CSTR x1, "minecraft:smite"
    bl _item_ench_level
    mov w1, w0
    add x0, x28, #Q_ENCH+QE_SMITE
    bl Llinear
    fadd s8, s8, s0
1:  ldr w0, [x28, #Q_ARTHRO]
    mov w1, w20
    bl _tag_has
    cbz w0, 9f
    mov x0, x19
    CSTR x1, "minecraft:bane_of_arthropods"
    bl _item_ench_level
    mov w1, w0
    add x0, x28, #Q_ENCH+QE_BANE
    bl Llinear
    fadd s8, s8, s0
9:  fmov s0, s8
    LEAVE

; ---------------------------------------------------------------- the attack: hc/game/entities/melee.rs

; _combat_attack(VT*, PL*, IV*, LVL*, EN *victim) -> 1 if the hit landed. Everything Player.attack does.
; The arm swing and the particles (crit, magic crit, sweep arc) are the caller's; _combat_last tells which.
FN _combat_attack
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    ADR x28, Lq
    ADR x9, Llast
    str wzr, [x9]
    mov x0, x21
    bl Lheld
    mov x24, x0
    ; damage attribute, strength, enchantments
    mov x0, x19
    mov w1, #2
    bl _vit_attr
    fcvt s8, d0                     ; damage
    mov x0, x19
    fmov s0, #0.5
    bl _combat_scale
    fmov s9, s0                     ; strength
    mov x0, x24
    ldr w1, [x23, #EN_TYPE]
    bl _combat_enchant_bonus
    fmul s10, s0, s9                ; what the enchantments add
    fmov s0, s9
    bl _combat_factor
    fmul s11, s8, s0
    str wzr, [x19, #VT_ATKSTR]
    fcmp s11, #0.0
    b.gt 1f
    fcmp s10, #0.0
    b.le 90f
1:  ldr w25, [x20, #PL_FLAGS]
    LITS s0, F_0_9
    fcmp s9, s0
    cset w26, gt                    ; charged
    mov w27, #0                     ; bit 0 crit, bit 1 magic, bit 2 sweep, bit 3 knockback attack
    cbz w26, 3f
    ; critical: falling freely, not sprinting, only against the living
    MOV32 w9, (PF_GROUND | PF_SPRINT | PF_INWATER | PF_FLY | PF_CLIMB)
    tst w25, w9
    b.ne 2f
    ldr s0, [x23, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 2f
    mov x0, x23                     ; a dragon's part is none of the living
    bl _drg_is_part
    cbnz w0, 2f
    bl _vit_fall
    fcmp d0, #0.0
    b.le 2f
    mov x0, x19
    ldr w1, [x28, #Q_BLIND]
    bl _vit_effect
    tbz w0, #31, 2f
    mov w27, #1
    fmov s0, #1.5
    fmul s11, s11, s0
2:  ; sweep: standing or walking on the ground with a sword
    tbnz w27, #0, 3f
    tbnz w25, #2, 3f                ; PF_SPRINT
    tbz w25, #0, 3f                 ; PF_GROUND
    mov x0, x19
    mov w1, #0
    bl _vit_attr
    LITD d1, Lkspeed
    fmul d0, d0, d1
    fmov d1, #2.5
    fmul d0, d0, d1
    fmul d0, d0, d0
    ldr d1, [x20, #PL_VEL]
    ldr d2, [x20, #PL_VEL+16]
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d1, d1, d2
    fcmp d1, d0
    b.pl 3f
    cbz x24, 3f
    ldr w0, [x28, #Q_SWORDS]
    ldr w1, [x24, #SK_ITEM]
    bl _tag_has
    orr w27, w27, w0, lsl #2
3:  fadd s11, s11, s10
    fcmp s10, #0.0
    b.le 31f
    orr w27, w27, #2
31: ; knockback: the enchantment, and half a block more from a charged sprint
    movi d12, #0
    cbz x24, 32f
    mov x0, x24
    CSTR x1, "minecraft:knockback"
    bl _item_ench_level
    mov w1, w0
    add x0, x28, #Q_ENCH+QE_KNOCK
    bl Llinear
    fmov s12, s0
32: fmov s0, #0.5
    fmul s12, s12, s0
    ubfx w9, w25, #2, #1
    and w9, w9, w26
    cbz w9, 33f
    fadd s12, s12, s0
    orr w27, w27, #8
    mov x0, x20
    mov x1, x22
    mov w2, #QS_KNOCK
    bl Lsnd
33: ; the hit
    ldr s15, [x23, #EN_HEALTH]
    mov x0, x23
    ldr w1, [x28, #Q_ATTACK]
    fmov s0, s11
    mov x2, #1
    bl _ent_hurt
    cbnz w0, 4f
    mov x0, x20
    mov x1, x22
    mov w2, #QS_NODAMAGE
    bl Lsnd
    b 90f
4:  ldr s0, [x23, #EN_MAXHP]        ; entities/melee.rs: what the living lost, in tenths, 0 too
    fcmp s0, #0.0
    b.le 41f
    ldr s0, [x23, #EN_HEALTH]
    fsub s0, s15, s0
    fmov s1, #10.0
    fmul s0, s0, s1
    fcvtas w1, s0
    mov w0, #STC_DAMAGE_DEALT
    bl _stat_custom
41: ; facing, for every push
    ldr s0, [x20, #PL_YAW]
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d13, s0
    fmov d0, d13
    bl _jm_sin
    fcvt d14, s0
    fmov d0, d13
    bl _jm_cos
    fcvt d0, s0
    fneg d13, d0
    fcmp s12, #0.0
    b.le 5f
    ldr s0, [x23, #EN_MAXHP]        ; what has no health is not pushed: entities/melee.rs attack_effects
    fcmp s0, #0.0
    b.le 51f
    mov x0, x23
    fcvt d0, s12
    fmov d1, d14
    fmov d2, d13
    bl _ent_knockback
51:
    LITD d1, Lk06
    ldr d0, [x20, #PL_VEL]
    fmul d0, d0, d1
    str d0, [x20, #PL_VEL]
    ldr d0, [x20, #PL_VEL+16]
    fmul d0, d0, d1
    str d0, [x20, #PL_VEL+16]
    bic w25, w25, #PF_SPRINT
    str w25, [x20, #PL_FLAGS]
5:  tbz w27, #2, 6f
    mov x0, x20
    mov x1, x22
    mov w2, #QS_SWEEP
    bl Lsnd
    bl Lsweep
    b 7f
6:  mov w2, #QS_CRIT
    tbnz w27, #0, 61f
    mov w2, #QS_STRONG
    mov w9, #QS_WEAK
    cmp w26, #0
    csel w2, w2, w9, ne
61: mov x0, x20
    mov x1, x22
    bl Lsnd
7:  cbz x24, 8f
    ; Fire Aspect, then the weapon wears
    mov x0, x24
    CSTR x1, "minecraft:fire_aspect"
    bl _item_ench_level
    mov w1, w0
    add x0, x28, #Q_ENCH+QE_FIRE
    bl Llinear
    fmov s1, #20.0
    fmul s0, s0, s1
    fcvtms w9, s0
    ldr w10, [x23, #EN_FIRE]
    cmp w9, w10
    csel w9, w9, w10, gt
    str w9, [x23, #EN_FIRE]
    ldr s0, [x23, #EN_MAXHP]        ; only blows on the living use and wear a weapon
    fcmp s0, #0.0
    b.le 8f
    ldr w26, [x24, #SK_ITEM]
    mov w0, w26
    bl _item_rec
    ldrb w25, [x0, #ITX_WEAPON]
    cbz w25, 8f
    mov w0, w26
    bl _stat_used                   ; in creative too
    ldr w9, [x20, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.eq 8f
    bl _vit_random
    mov x2, x0
    mov x0, x24
    mov w1, w25
    mov w3, #0
    bl _combat_durability
    cbz w0, 71f
    mov w0, w26
    bl _stat_broke
    mov w0, #1
71: lsl w0, w0, #4
    orr w27, w27, w0                ; bit 4: it broke
    ldr w9, [x21, #IV_CHANGED]
    add w9, w9, #1
    str w9, [x21, #IV_CHANGED]
8:  mov x0, x19
    LITS s0, 0x3dcccccd             ; 0.1
    bl _vit_exhaust
    ADR x9, Llast
    str w27, [x9]
    mov w0, #1
    LEAVE
90: mov w0, #0
    LEAVE
.zerofill __DATA,__bss,Llast,4,2
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _combat_seat
_combat_seat:
    .quad Lq + Q_LASTITEM, 4
    .quad Llast, 4
    .quad 0
.text

; _combat_last() -> what the last landed attack was: 1 critical, 2 enchantments added damage, 4 sweep,
; 8 sprint knockback, 16 the weapon broke; for particles and sounds
FN _combat_last
    ADR x9, Llast
    ldr w0, [x9]
    ret

; Lsweep(): the neighbours of the victim, in _combat_attack's registers: x19 VT, x20 PL, x22 LVL, x23 victim,
; x24 weapon, s8 damage, s9 strength, d14 and d13 the way to push. hc/game/items/mace.rs sweep_damage
Lsweep:
    ENTER 64
    ; the ratio of Sweeping Edge
    movi d10, #0
    mov x0, x24
    CSTR x1, "minecraft:sweeping_edge"
    bl _item_ench_level
    cbz w0, 1f
    mov w25, w0
    mov w1, w0
    add x0, x28, #Q_SWEEP
    bl Llinear
    fmov s10, s0
    mov w1, w25
    add x0, x28, #Q_SWEEP+8
    bl Llinear
    fdiv s10, s10, s0
1:  fmov s0, s10
    fmov s1, s8
    fmov s2, s9
    bl _combat_sweep_base
    fmov s10, s0
    ; the victim's box grown by 1, 0.25, 1
    ldp s0, s1, [x23, #EN_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmov d2, #0.5
    fmul d0, d0, d2
    fmov d2, #1.0
    fadd d0, d0, d2
    fmov d2, #0.25
    ldp d3, d4, [x23, #EN_POS]
    ldr d5, [x23, #EN_POS+16]
    fsub d6, d3, d0
    fsub d7, d4, d2
    stp d6, d7, [sp]
    fsub d6, d5, d0
    fadd d7, d3, d0
    stp d6, d7, [sp, #16]
    fadd d6, d4, d1
    fadd d6, d6, d2
    fadd d7, d5, d0
    stp d6, d7, [sp, #32]
    mov x0, x22
    mov x1, sp
    ADR x2, Lfound
    mov w3, #MAXFOUND
    mov w4, #1                      ; no dragon, and none of its parts: items/mace.rs sweep_damage knows only mobs
    bl _drg_in_box
    mov w25, w0
    ADR x26, Lfound
2:  cbz w25, 9f
    sub w25, w25, #1
    ldr x27, [x26], #8
    cmp x27, x23
    b.eq 2b
    mov x0, x27
    bl _drg_is_part
    cbnz w0, 2b
    ldr s0, [x27, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 2b
    ldr w9, [x27, #EN_FLAGS]
    tbz w9, #0, 2b                  ; EF2_ALIVE
    ; within 3 blocks of the player
    ldp d0, d1, [x27, #EN_POS]
    ldr d2, [x27, #EN_POS+16]
    ldp d3, d4, [x20, #PL_POS]
    ldr d5, [x20, #PL_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #9.0
    fcmp d0, d1
    b.pl 2b
    mov x0, x24
    ldr w1, [x27, #EN_TYPE]
    bl _combat_enchant_bonus
    fadd s0, s10, s0
    fmul s0, s0, s9
    mov x0, x27
    ldr w1, [x28, #Q_ATTACK]
    mov x2, #1
    bl _ent_hurt
    cbz w0, 2b
    mov x0, x27
    LITD d0, Lkpt4f
    fmov d1, d14
    fmov d2, d13
    bl _ent_knockback
    b 2b
9:  LEAVE

; _combat_durability(SK*, w1 amount, LR*, w3 flags: 1 creative) -> 1 if it broke. Unbreaking saves each
; point by chance, then the stack takes the rest. hi/enchant.rs remove_binomial, ItemStack.hurtAndBreak
FN _combat_durability
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, w3
    tbnz w22, #0, 9f
    cmp w20, #0
    b.le 9f
    bl _item_damageable
    cbz w0, 9f
    ldr x9, [x19, #SK_COMP]
    cbz x9, 3f
    mov x0, x19
    CSTR x1, "minecraft:unbreaking"
    bl _item_ench_level
    cbz w0, 3f
    mov w23, w0
    ADR x28, Lq
    ldr w0, [x28, #Q_ENCHARMOR]
    ldr w1, [x19, #SK_ITEM]
    bl _tag_has
    eor w0, w0, #1
    add x24, x28, #Q_UNBREAK
    add x24, x24, x0, lsl #4        ; armour first
    mov x0, x24
    mov w1, w23
    bl Llinear
    fmov s8, s0
    add x0, x24, #8
    mov w1, w23
    bl Llinear
    fdiv s8, s8, s0
    mov w25, w20
1:  mov x0, x21
    bl _lr_float
    fcmp s0, s8
    b.pl 2f
    sub w20, w20, #1
2:  subs w25, w25, #1
    b.ne 1b
3:  cmp w20, #0
    b.le 9f
    mov x0, x19
    mov w1, w20
    mov w2, #0
    bl _item_hurt
    cmp w0, #2
    cset w0, eq
    LEAVE
9:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- picking: hc/game.rs ray_box, hc/game/entities/pick_entity.rs

; _combat_raybox(const double eye[3], const double dir[3], d0 reach, const double box[6]) -> w0 1 when
; the ray meets the box, d0 how far away (0 from inside). Leaf.
FN _combat_raybox
    LITD d7, Lk1em9
    fmov d1, d0                     ; t1
    movi d0, #0                     ; t0
    mov w9, #3
1:  ldr d2, [x0], #8
    ldr d3, [x1], #8
    ldr d4, [x2, #24]
    ldr d5, [x2], #8                ; low, d4 high
    fabs d6, d3
    fcmp d6, d7
    b.pl 2f
    fcmp d2, d5
    b.mi 9f
    fcmp d2, d4
    b.gt 9f
    b 3f
2:  fsub d5, d5, d2
    fdiv d5, d5, d3
    fsub d4, d4, d2
    fdiv d4, d4, d3
    fcmp d5, d4
    fcsel d6, d4, d5, gt
    fcsel d4, d5, d4, gt
    fmaxnm d0, d0, d6
    fminnm d1, d1, d4
3:  subs w9, w9, #1
    b.ne 1b
    fcmp d0, d1
    cset w0, ls
    ret
9:  mov w0, #0
    ret

; _combat_pick(LVL*, const double eye[3], const double dir[3], d0 reach, EN **out) -> w0 1 and d0 the
; distance of the nearest entity the ray meets. The caller compares it with the block it looks at.
; Reach: _combat_reach.
FN _combat_pick
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    fmov d8, d0
    str xzr, [x22]
    ; the box around the whole ray
    mov w9, #0
    mov x10, sp
1:  ldr d0, [x20, w9, uxtw #3]
    ldr d1, [x21, w9, uxtw #3]
    fmul d1, d1, d8
    fadd d1, d0, d1
    fminnm d2, d0, d1
    fmaxnm d3, d0, d1
    fmov d4, #1.0
    fsub d2, d2, d4
    fadd d3, d3, d4
    str d2, [x10]
    str d3, [x10, #24]
    add x10, x10, #8
    add w9, w9, #1
    cmp w9, #3
    b.lo 1b
    mov x0, x19
    mov x1, sp
    ADR x2, Lfound
    mov w3, #MAXFOUND
    mov w4, #1                      ; a dragon's parts instead of the dragon
    bl _drg_in_box
    mov w23, w0
    ADR x24, Lfound
    mov w25, #0
    ADR x26, Lpickable
2:  cbz w23, 9f
    sub w23, w23, #1
    ldr x27, [x24], #8
    ldr w9, [x27, #EN_FLAGS]
    tbnz w9, #15, 2b                ; EF2_REMOVED
    ADR x9, _combat_skip_fn         ; what the player rides, and who rides with it
    ldr x9, [x9]
    cbz x9, 21f
    mov x0, x27
    blr x9
    cbnz w0, 2b
21: ldr s0, [x27, #EN_MAXHP]
    fcmp s0, #0.0
    b.gt 3f
    ldr w9, [x27, #EN_TYPE]
    cmp w9, #256
    b.hs 2b
    ldrb w9, [x26, w9, uxtw]
    cbz w9, 2b
3:  mov x0, x27
    mov x1, sp
    bl _ent_box
    mov x0, x20
    mov x1, x21
    mov x2, sp
    fmov d0, d8
    bl _combat_raybox
    cbz w0, 2b
    cbz w25, 4f
    fcmp d0, d9
    b.pl 2b
4:  fmov d9, d0
    mov w25, #1
    str x27, [x22]
    b 2b
9:  mov w0, w25
    fmov d0, d9
    LEAVE

; _combat_reach(const PL*) -> d0 entity interaction range: 3, creative 5. hc/game/entities/pvp.rs. Leaf.
FN _combat_reach
    ldr w9, [x0, #PL_MODE]
    fmov d0, #3.0
    fmov d1, #5.0
    cmp w9, #GM_CREATIVE
    fcsel d0, d1, d0, eq
    ADR x10, _combat_server
    ldr d1, [x10]
    fcmp d1, d1
    fcsel d0, d0, d1, vs
    ret
; _combat_block_reach(const PL*) -> d0 block interaction range: 4.5, creative 5. Leaf.
FN _combat_block_reach
    ldr w9, [x0, #PL_MODE]
    fmov d0, #4.5
    fmov d1, #5.0
    cmp w9, #GM_CREATIVE
    fcsel d0, d1, d0, eq
    ADR x10, _combat_server
    ldr d1, [x10, #8]
    fcmp d1, d1
    fcsel d0, d0, d1, vs
    ret
; f64[2] both ranges as a server says them, entities first, NaN: it has not. attrwire.s
.section __DATA,__data
.p2align 3
.globl _combat_server
_combat_server: .quad 0x7ff8000000000000, 0x7ff8000000000000
.text
.p2align 2

; ---------------------------------------------------------------- shields: hw/blocking_item_damage.rs

; _combat_block(const PL*, w1 damage type, s0 damage, const double pos[3] or NULL) -> s0 damage a raised
; shield takes, w0 what it wears, w1 1 when it was asked at all (not bypassed): then it was used, from behind too
; (health.rs blocking_item_used). It covers 90 degrees to each side of where the player faces; damage
; from nowhere counts as coming from behind.
FN _combat_block
    ENTER 0
    mov x19, x0
    mov w20, w1
    mov x21, x2
    fmov s8, s0
    fcmp s8, #0.0
    b.le 9f
    ADR x28, Lq
    ldr w0, [x28, #Q_NOSHIELD]
    bl _tag_has
    cbnz w0, 9f
    cbz x21, 8f                     ; angle pi, never within 90 degrees
    ; the way the player faces, level
    ldr s0, [x19, #PL_YAW]
    fneg s0, s0
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d10, s0
    fmov d0, d10
    bl _jm_sin
    fcvt d9, s0
    fmov d0, d10
    bl _jm_cos
    fcvt d10, s0
    ; the way to the source, level
    ldr d0, [x21]
    ldr d1, [x19, #PL_POS]
    fsub d0, d0, d1
    ldr d1, [x21, #16]
    ldr d2, [x19, #PL_POS+16]
    fsub d1, d1, d2
    fmul d2, d0, d0
    fmul d3, d1, d1
    fadd d2, d2, d3
    fsqrt d2, d2
    LITD d3, Lk1em5f
    fcmp d2, d3
    b.pl 1f
    movi d0, #0                     ; Vec3.normalize of nearly nothing
    movi d1, #0
    b 2f
1:  fdiv d0, d0, d2
    fdiv d1, d1, d2
2:  fmul d0, d0, d9
    fmul d1, d1, d10
    fadd d0, d0, d1
    bl _acos
    LITD d1, Lk90
    fcmp d0, d1
    b.gt 8f
    ; everything is blocked; from 3 damage up the shield wears 1 + damage
    mov w0, #0
    fmov s0, #3.0
    fcmp s8, s0
    b.lt 3f
    fmov s0, #1.0
    fadd s0, s0, s8
    fcvtms w0, s0
3:  fmov s0, s8
    mov w1, #1
    LEAVE
8:  movi d0, #0
    mov w0, #0
    mov w1, #1
    LEAVE
9:  movi d0, #0
    mov w0, #0
    mov w1, #0
    LEAVE

; ---------------------------------------------------------------- bows and throws: hc/projectiles.rs

; _combat_bow_power(w0 ticks drawn) -> s0 power 0..1. Below 0.1 no arrow flies. BowItem.getPowerForTime. Leaf.
FN _combat_bow_power
    scvtf s0, w0
    fmov s1, #20.0
    fdiv s0, s0, s1
    fmul s1, s0, s0
    fmov s2, #2.0
    fmul s0, s0, s2
    fadd s0, s1, s0
    fmov s1, #3.0
    fdiv s0, s0, s1
    fmov s1, #1.0
    fcmp s0, s1
    fcsel s0, s1, s0, gt
    ret

; Kinds of _combat_launch: pitch offset, speed, inaccuracy (f32), u32 bits. The bow's speed is times its power.
; KB_VIEW: along the view vector (hw/view_direction.rs view_vector), without the shooter's own movement;
; KB_LOW: from 0.15 below the eyes instead of 0.1. Both hc/game/items/crossbow.rs, the shots of a crossbow.
.set KB_VIEW, 1
.set KB_LOW, 2
.section __TEXT,__const
.p2align 3
Lk015f: .double 0.15000000596046448     ; f64::from(0.15f32)
Lkinds:
    .float 0.0, 3.0, 1.0            ; 0 bow
    .long 0
    .float 0.0, 3.15, 1.0           ; 1 crossbow arrow
    .long KB_VIEW
    .float 0.0, 1.6, 1.0            ; 2 crossbow rocket
    .long KB_VIEW | KB_LOW
    .float 0.0, 2.5, 1.0            ; 3 trident
    .long 0
    .float 0.0, 1.5, 1.0            ; 4 snowball, egg, ender pearl, wind charge
    .long 0
    .float -20.0, 0.5, 1.0          ; 5 splash or lingering potion
    .long 0
    .float -20.0, 0.7, 1.0          ; 6 bottle o' enchanting
    .long 0
.set NKINDS, 7

; _combat_launch(double out[6], const PL*, LR *random of the projectile, w3 kind, s0 power) -> 1. Where it
; starts, just below the eyes, and its velocity. Projectile.shootFromRotation, shoot
FN _combat_launch
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    cmp w3, #NKINDS
    b.hs 9f
    ADR x9, Lkinds
    add x22, x9, w3, uxtw #4
    ldr w23, [x22, #12]             ; KB_*
    fmov s15, #1.0
    cmp w3, #0
    fcsel s15, s0, s15, eq
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    LITD d3, Lk01f
    LITD d4, Lk015f
    tst w23, #KB_LOW
    fcsel d3, d4, d3, ne
    fsub d1, d1, d3
    stp d0, d1, [x19]
    str d2, [x19, #16]
    ; the direction, all in float
    LITS s14, F_RAD
    ldp s8, s9, [x20, #PL_YAW]      ; yaw, pitch
    tbz w23, #0, 2f                 ; the view vector takes sine and cosine of -yaw: other table entries
    fneg s8, s8
2:
    ldr s0, [x22]
    fadd s10, s9, s0
    fmul s0, s9, s14
    fcvt d0, s0
    bl _jm_cos
    fmov s11, s0                    ; cos pitch
    fmul s0, s10, s14
    fcvt d0, s0
    bl _jm_sin
    fneg s12, s0
    fmul s8, s8, s14
    fcvt d0, s8
    bl _jm_sin
    tbnz w23, #0, 3f
    fneg s0, s0
3:  fmul s13, s0, s11
    fcvt d0, s8
    bl _jm_cos
    fmul s0, s0, s11
    fcvt d8, s13
    fcvt d9, s12
    fcvt d10, s0
    fmul d0, d8, d8
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    LITD d1, Lk1em5f
    fcmp d0, d1
    b.mi 9f
    fdiv d8, d8, d0
    fdiv d9, d9, d0
    fdiv d10, d10, d0
    ; spread
    ldr s0, [x22, #8]
    fcvt d0, s0
    LITD d11, Lkspread
    fmul d11, d11, d0
    ldr s0, [x22, #4]
    fmul s0, s0, s15
    fcvt d12, s0
    bl 1f
    fadd d0, d8, d0
    fmul d8, d0, d12
    bl 1f
    fadd d0, d9, d0
    fmul d9, d0, d12
    bl 1f
    fadd d0, d10, d0
    fmul d10, d0, d12
    ; the thrower's own movement; upwards only in the air
    tbnz w23, #0, 4f
    ldp d0, d1, [x20, #PL_VEL]
    ldr d2, [x20, #PL_VEL+16]
    ldr w9, [x20, #PL_FLAGS]
    movi d3, #0
    tst w9, #PF_GROUND
    fcsel d1, d3, d1, ne
    fadd d8, d8, d0
    fadd d9, d9, d1
    fadd d10, d10, d2
4:  stp d8, d9, [x19, #24]
    str d10, [x19, #40]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
1:  ; triangle(0, d11)
    str x30, [sp]
    mov x0, x21
    bl _lr_double
    str d0, [sp, #8]
    mov x0, x21
    bl _lr_double
    ldr d1, [sp, #8]
    fsub d0, d1, d0
    fmul d0, d11, d0
    ldr x30, [sp]
    ret

.include "statweak.inc"

; until dragon.s is linked
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _drg_in_box
.weak_definition _drg_in_box
_drg_in_box:
    b _ent_in_box
.globl _drg_is_part
.weak_definition _drg_is_part
_drg_is_part:
    mov w0, #0
    ret
.text
