; The mace: smash attack, the push around it, Density, Breach, Wind Burst, and the fall that a smash or a wind charge takes back.
; Reference: horizon-client/src/game/items/mace.rs, items/enchant_effects.rs post_attack_bursts, interface/wind.rs, health.rs
; modify_armor_effectiveness, horizon-world/src/living_fall.rs. Values are the vanilla pack's (enchantment/*.json). Main thread only.
; docs/PARITY-enchfx.md says who calls what.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

; as in explode.s
.set XB_TRIGGER, 3
.set XF_WIND, 128
.set XF_BLOCKLIKE, 2048                 ; what counts as a block is pushed too, with mob griefing: items, stands
.set XC_PLAYER, 32
.set XC_KNOCK, 72
.set XC_SPARE, 80
.set XC_SIZE, 96
.set XP_POS, 0
.set XP_PUSH, 48
.set XP_SIZE, 96
; _vit_impulse_at's
.set IP_Y, 0                            ; f64 where the fall counts from
.set IP_ON, 8                           ; u32 IP_Y is set
.set IP_GRACE, 12                       ; i32 ticks before landing forgets it
; the owner of a pet: passive.s, animal_land_parrot.s; animal_water_nautilus.s, animal_water_allay.s
.set P_OWNER, EN_EXTRA
.set P_BITS, EN_DATA0+8
.set PB_TAMED, 2|64                     ; tame, and P_OWNER is known
.set NA_OWNER, EN_EXTRA+40
.set AL_BITS, EN_EXTRA+76               ; bit 0: it likes somebody
.set STAND_BITS, EN_EXTRA+76            ; bit 0: a marker

.set MQ_READY, 0
.set MQ_MACE, 4                         ; item
.set MQ_SMASH, 8                        ; damage type
.set MQ_THORNS, 12
.set MQ_SOUND, 16                       ; u32[3] air, ground, ground after more than 5 blocks
.set MQ_TYPE, 28                        ; entity types: wolf, cat, parrot, nautilus, zombie nautilus, allay, armor stand, dragon
.set MQ_NTYPE, 8
.set MQ_MELEE, MQ_TYPE+4*MQ_NTYPE       ; damage types of a player's blow
.set MQ_NMELEE, 3
.set MQ_BYTES, MQ_MELEE+4*MQ_NMELEE
.zerofill __DATA,__bss,mq,MQ_BYTES,4
.set MAXPUSH, 1024
.zerofill __DATA,__bss,mc_near,MAXPUSH*8,3

.section __TEXT,__const
mc_types:
    .asciz "minecraft:wolf"
    .asciz "minecraft:cat"
    .asciz "minecraft:parrot"
    .asciz "minecraft:nautilus"
    .asciz "minecraft:zombie_nautilus"
    .asciz "minecraft:allay"
    .asciz "minecraft:armor_stand"
    .asciz "minecraft:ender_dragon"
mc_sounds:
    .asciz "minecraft:item.mace.smash_air"
    .asciz "minecraft:item.mace.smash_ground"
    .asciz "minecraft:item.mace.smash_ground_heavy"
mc_melee:
    .asciz "minecraft:player_attack"
    .asciz "minecraft:mace_smash"
    .asciz "minecraft:spear"
.p2align 2
mc_burst: .float 1.2, 1.75, 2.2         ; Wind Burst I to III

.macro FC s, bits
    MOV32 w9, \bits
    fmov \s, w9
.endm
.macro FCD n, bits                      ; an f32 made an f64: d\n
    MOV32 w9, \bits
    fmov s\n, w9
    fcvt d\n, s\n
.endm
.set F07, 0x3f333333                    ; 0.7f
.set F1EM5, 0x3727c5ac                  ; 1.0e-5f

.text
.p2align 2
; Lnames(x20 names one after the other, x21 u32 *out, w22 how many, x23 fn(cstr) -> id)
Lnames:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
1:  mov x0, x20
    blr x23
    str w0, [x21], #4
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    subs w22, w22, #1
    b.ne 1b
    ldp x29, x30, [sp], #16
    ret
Ldamage:
    mov x1, x0
    CSTR x0, "minecraft:damage_type"
    b _reg_find

; Lready(): the ids, looked up the first time. Leaves x0-x5 and d0-d2 alone
Lready:
    adrp x9, mq@PAGE+MQ_READY
    ldr w9, [x9, mq@PAGEOFF+MQ_READY]
    cbz w9, 1f
    ret
1:  ENTER 80
    stp x0, x1, [sp]
    stp x2, x3, [sp, #16]
    stp x4, x5, [sp, #32]
    stp d0, d1, [sp, #48]
    str d2, [sp, #64]
    ADR x19, mq
    CSTR x0, "minecraft:mace"
    bl _item_find
    str w0, [x19, #MQ_MACE]
    CSTR x0, "minecraft:mace_smash"
    bl Ldamage
    str w0, [x19, #MQ_SMASH]
    CSTR x0, "minecraft:thorns"
    bl Ldamage
    str w0, [x19, #MQ_THORNS]
    ADR x20, mc_types
    add x21, x19, #MQ_TYPE
    mov w22, #MQ_NTYPE
    ADR x23, _ent_find
    bl Lnames
    ADR x20, mc_sounds
    add x21, x19, #MQ_SOUND
    mov w22, #3
    ADR x23, _snd_find
    bl Lnames
    ADR x20, mc_melee
    add x21, x19, #MQ_MELEE
    mov w22, #MQ_NMELEE
    adr x23, Ldamage
    bl Lnames
    mov w9, #1
    str w9, [x19, #MQ_READY]
    ldp x0, x1, [sp]
    ldp x2, x3, [sp, #16]
    ldp x4, x5, [sp, #32]
    ldp d0, d1, [sp, #48]
    ldr d2, [sp, #64]
    LEAVE

; Lsmashing(x0 const SK* or 0, x1 PL*) -> w0 1 when it is a mace and its owner falls far enough without gliding, d0 how far
Lsmashing:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz x0, 8f
    bl Lready
    ldp w9, w10, [x0, #SK_ITEM]
    cmp w10, #0
    b.le 8f
    ADR x11, mq
    ldr w11, [x11, #MQ_MACE]
    cmp w9, w11
    b.ne 8f
    ldr w9, [x1, #PL_FLAGS]
    tbnz w9, #27, 8f                    ; PF_GLIDE
    bl _vit_fall
    fmov d1, #1.5
    fcmp d0, d1
    cset w0, gt
    ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    movi d0, #0
    ldp x29, x30, [sp], #16
    ret

; _mace_type(const SK* or 0, PL*, w2 the usual damage type) -> w0 damage type of a blow with it
FN _mace_type
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w2, [sp, #16]
    bl Lsmashing
    ldr w9, [sp, #16]
    ADR x10, mq
    ldr w10, [x10, #MQ_SMASH]
    cmp w0, #0
    csel w0, w10, w9, ne
    ldp x29, x30, [sp], #32
    ret

; _mace_bonus(const SK* or 0, PL*) -> s0 what the fall adds: 4 a block for the first three, 2 for the next five, then 1, and
; Density for every block. stack_smash_damage
FN _mace_bonus
    ENTER
    mov x19, x0
    bl Lsmashing
    cbz w0, 9f
    fmov d8, d0
    mov x0, x19
    CSTR x1, "minecraft:density"
    bl _item_ench_level
    movi d9, #0
    cbz w0, 1f
    sub w9, w0, #1                      ; 0.5, and 0.5 a level above the first
    scvtf s0, w9
    fmov s1, #0.5
    fmul s0, s1, s0
    fadd s9, s1, s0
1:  fmov d1, #3.0
    fcmp d8, d1
    b.gt 2f
    fmov d2, #4.0
    fmul d0, d2, d8
    b 4f
2:  fmov d2, #8.0
    fcmp d8, d2
    b.gt 3f
    fsub d0, d8, d1
    fmov d2, #2.0
    fmul d0, d2, d0
    fmov d2, #12.0
    fadd d0, d2, d0
    b 4f
3:  fmov d1, #22.0
    fadd d0, d1, d8
    fsub d0, d0, d2
4:  fcvt d1, s9
    fmul d1, d1, d8
    fadd d0, d0, d1
    fcvt s0, d0
    LEAVE
9:  movi d0, #0
    LEAVE

; _mace_hit(PL*, LVL*, EN *victim, const SK* or 0): a blow landed. After a smash the player hangs in the air, its fall is taken back,
; it is heard, and who is near the victim is thrown. mace_hurt_enemy, mace_smash_self, smash_knockback
FN _mace_hit
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x0, x2
    bl _drg_whole                       ; hurtEnemy takes the dragon, not its part
    mov x21, x0
    mov x0, x3
    mov x1, x19
    bl Lsmashing
    cbz w0, 9f
    fmov d8, d0
    FCD 0, 0x3c23d70a                   ; 0.01f
    str d0, [x19, #PL_VEL+8]
    ldr d9, [x19, #PL_POS+8]
    bl _vit_impulse_at
    cbz x0, 2f
    ldr w9, [x0, #IP_ON]                ; an earlier start below stays: calculateImpactPosition
    cbz w9, 1f
    ldr d1, [x0, #IP_Y]
    fcmp d1, d9
    b.ls 11f
1:  str d9, [x0, #IP_Y]
11: mov w9, #1
    ldr w10, [x0, #IP_GRACE]
    mov w11, #40
    cmp w10, w11
    csel w10, w10, w11, gt
    stp w9, w10, [x0, #IP_ON]
2:  mov w10, #0                         ; the sound
    ldr w9, [x21, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 3f
    ldr w9, [x21, #EN_TYPE]             ; the dragon stands on nothing
    ADR x11, mq
    ldr w12, [x11, #MQ_TYPE+4*7]
    cmp w9, w12
    b.eq 3f
    fmov d1, #5.0
    fcmp d8, d1
    mov w10, #1
    cinc w10, w10, gt
3:  ADR x11, mq
    add x11, x11, #MQ_SOUND
    ldr w1, [x11, w10, uxtw #2]
    tbnz w1, #31, 4f
    mov x0, x20
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
4:  ; the dust under the victim
    ldp d9, d10, [x21, #EN_POS]
    ldr d11, [x21, #EN_POS+16]
    mov x0, x20
    mov w1, #2013
    fcvtms w2, d9
    FCD 0, F1EM5
    fsub d0, d10, d0
    fcvtms w3, d0
    fcvtms w4, d11
    mov w5, #750
    bl _lvl_event
    ; who is near: 3.5 blocks from feet to feet
    fmov d0, #4.0
.irp k, 0, 1, 2
.if \k == 0
    fsub d1, d9, d0
    fadd d2, d9, d0
.elseif \k == 1
    fsub d1, d10, d0
    fadd d2, d10, d0
.else
    fsub d1, d11, d0
    fadd d2, d11, d0
.endif
    str d1, [sp, #8*\k]
    str d2, [sp, #24+8*\k]
.endr
    fmov d1, #5.0
    fcmp d8, d1
    fmov d12, #1.0
    fmov d0, #2.0
    fcsel d12, d0, d12, gt              ; harder after more than 5 blocks
    mov x0, x20
    mov x1, sp
    ADR x2, mc_near
    mov w3, #MAXPUSH
    bl _ent_in_box
    mov w23, w0
    ADR x24, mc_near
5:  cbz w23, 9f
    sub w23, w23, #1
    ldr x22, [x24], #8
    cmp x22, x21
    b.eq 5b
    mov x0, x22
    bl Lpushable
    cbz w0, 5b
    ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS+16]
    fsub d0, d0, d9
    fsub d1, d1, d10
    fsub d2, d2, d11
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fmov d4, #3.5
    fmul d5, d4, d4
    fcmp d3, d5
    b.gt 5b
    fsqrt d13, d3                       ; length
    stp d0, d2, [sp, #48]
    mov x0, x22
    bl Lresist
    fmov d4, #3.5
    fsub d4, d4, d13
    FCD 5, F07
    fmul d4, d4, d5
    fmul d4, d4, d12
    fmov d6, #1.0
    fsub d6, d6, d0
    fmul d4, d4, d6                     ; power
    fcmp d4, #0.0
    b.le 5b
    ldp d0, d2, [sp, #48]
    FCD 6, F1EM5
    fcmp d13, d6
    b.mi 6f
    fdiv d0, d0, d13
    fmul d0, d0, d4
    fdiv d2, d2, d13
    fmul d2, d2, d4
    b 7f
6:  movi d0, #0
    movi d2, #0
7:  ldp d3, d4, [x22, #EN_VEL]
    ldr d6, [x22, #EN_VEL+16]
    fadd d3, d3, d0
    fadd d4, d4, d5
    fadd d6, d6, d2
    stp d3, d4, [x22, #EN_VEL]
    str d6, [x22, #EN_VEL+16]
    b 5b
9:  LEAVE

; Lpushable(EN*) -> w0 1: it lives here, and is neither the dragon, a marker, the player's pet, an allay that likes somebody nor on
; the player's team. knockbackPredicate
Lpushable:
    ENTER
    mov x19, x0
    ldr s0, [x19, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 8f
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_ALIVE | EF2_REMOTE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 8f
    ldr w9, [x19, #EN_TYPE]
    ADR x10, mq+MQ_TYPE
    mov w11, #0
1:  ldr w12, [x10], #4
    cmp w12, w9
    b.eq 2f
    add w11, w11, #1
    cmp w11, #MQ_NTYPE
    b.lo 1b
2:  cmp w11, #7
    b.eq 8f                             ; dragon
    b.hi 6f
    cmp w11, #5
    b.eq 4f
    b.hi 5f
    add x9, x19, #P_OWNER
    add x10, x19, #NA_OWNER
    cmp w11, #3
    csel x9, x9, x10, lo
    ldr w10, [x19, #P_BITS]
    and w10, w10, #2
    cbz w10, 6f
    ldr w10, [x19, #P_BITS]
    tbz w10, #6, 6f
    ldp x10, x11, [x9]
    ADR x9, _passive_player_uuid
    ldp x12, x13, [x9]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    b.eq 8f
    b 6f
4:  ldr w9, [x19, #AL_BITS]
    tbnz w9, #0, 8f
    b 6f
5:  ldr w9, [x19, #STAND_BITS]
    tbnz w9, #0, 8f
6:  ADR x0, _sb_me                      ; Entity.isAlliedTo
    bl _sb_team_of
    cbz x0, 7f
    mov x20, x0
    mov x0, x19
    bl _sb_who
    cbz x0, 7f
    bl _sb_team_of
    cmp x0, x20
    b.eq 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lresist(EN*) -> d0 knockback resistance, 1 at most: the type's own and what it wears, as _ent_knockback has it. Leaf
Lresist:
    ldr s0, [x0, #E_KBRES]
    ADR x9, _ent_g
    ldr x9, [x9, #G_ITEMS]
    add x10, x0, #EN_EQUIP + 2*SK_SIZE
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
    ret

; _mace_after(PL*, LVL*, const SK* or 0): what comes after the effects on the victim: Wind Burst, and a smash ends the fall
FN _mace_after
    ENTER XC_SIZE+XP_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    cbz x21, 9f
    mov x0, x21
    CSTR x1, "minecraft:wind_burst"
    bl _item_ench_level
    cbz w0, 8f
    mov w22, w0
    ldr w9, [x19, #PL_FLAGS]            ; not for one who glides or flies
    tbnz w9, #27, 8f                    ; PF_GLIDE
    tst w9, #PF_FLY
    b.ne 8f
    bl _vit_fall
    fmov d1, #1.5
    fcmp d0, d1
    b.lt 8f
    ; a blast at the player's feet that only pushes
    ADR x9, _xpl_cb
    ldr x9, [x9]
    movi v0.16b, #0
.irp k, 0, 32, 64
    stp q0, q0, [sp, #\k]
.endr
    cbz x9, 2f
.irp k, 0, 32, 64
    ldp q0, q1, [x9, #\k]
    stp q0, q1, [sp, #\k]
.endr
    ldr x9, [sp, #XC_PLAYER]
    cbz x9, 2f
    add x10, sp, #XC_SIZE               ; the player as they are now, without pushes that still wait
.irp k, 0, 32, 64
    ldp q0, q1, [x9, #\k]
    stp q0, q1, [x10, #\k]
.endr
    str x10, [sp, #XC_PLAYER]
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    stp d0, d1, [x10, #XP_POS]
    str d2, [x10, #XP_POS+16]
    stp xzr, xzr, [x10, #XP_PUSH]
    str xzr, [x10, #XP_PUSH+16]
2:  cmp w22, #3
    b.hi 3f
    ADR x9, mc_burst
    sub w10, w22, #1
    ldr s0, [x9, w10, uxtw #2]
    b 4f
3:  sub w9, w22, #1                     ; 1.5, and 0.35 a level above the first
    scvtf s0, w9
    FC s1, 0x3eb33333
    fmul s0, s1, s0
    fmov s1, #1.5
    fadd s0, s1, s0
4:  str s0, [sp, #XC_KNOCK]
    str xzr, [sp, #XC_SPARE]            ; no mob set it off
    mov x0, x20
    mov w1, #(XB_TRIGGER | XF_WIND | XF_BLOCKLIKE)
    mov x2, #0
    mov x3, sp
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fmov s3, #3.5
    bl _explode
    ldr x9, [sp, #XC_PLAYER]
    cbz x9, 8f
    ldp d0, d1, [x9, #XP_PUSH]
    ldr d2, [x9, #XP_PUSH+16]
    ldp d3, d4, [x19, #PL_VEL]
    ldr d5, [x19, #PL_VEL+16]
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    stp d0, d1, [x19, #PL_VEL]
    str d2, [x19, #PL_VEL+16]
8:  mov x0, x21
    mov x1, x19
    bl Lsmashing
    cbz w0, 9f
    bl _vit_fall_reset
9:  LEAVE

; _wind_player(w0 1: a player's own wind charge, d0 their height): a wind burst reached the player. Their own charge takes the fall
; back, any other ends the grace of the one before. set_ignore_fall_damage
FN _wind_player
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    str d0, [sp, #24]
    bl _vit_impulse_at
    cbz x0, 9f
    ldr w9, [sp, #16]
    cbz w9, 1f
    ldr d0, [sp, #24]
    str d0, [x0, #IP_Y]
    mov w9, #1
    ldr w10, [x0, #IP_GRACE]
    mov w11, #40
    cmp w10, w11
    csel w10, w10, w11, gt
    stp w9, w10, [x0, #IP_ON]
    b 9f
1:  str wzr, [x0, #IP_GRACE]
9:  ldp x29, x30, [sp], #32
    ret

; _wind_sort(i32 (*list)[4], w1 n): the blocks of a wind burst in order of x, y, z, as BTreeSet gives them to the shuffle
FN _wind_sort
    mov w1, w1
    mov x2, #16
    adr x3, Lbefore
    b _qsort
Lbefore:
.irp k, 0, 4, 8
    ldr w9, [x0, #\k]
    ldr w10, [x1, #\k]
    cmp w9, w10
    b.ne 1f
.endr
    mov w0, #0
    ret
1:  cset w0, gt
    csinv w0, w0, wzr, ge
    ret

; ---------------------------------------------------------------- Breach

; _breach_cut(s0 share of the damage that armor holds off, w0 damage type, x1 attacker: 1 the player, else EN* or 0) -> s0 what the
; player's weapon leaves of it, for a mob they hit themselves. hurt_by_player: a blow or Thorns
FN _breach_cut
    cmp x1, #1
    b.ne 9f
    ENTER
    fmov s8, s0
    bl Lready
    ADR x9, mq
    ldr w10, [x9, #MQ_THORNS]
    cmp w0, w10
    b.eq 2f
    add x9, x9, #MQ_MELEE
    mov w11, #MQ_NMELEE
1:  ldr w10, [x9], #4
    cmp w0, w10
    b.eq 2f
    subs w11, w11, #1
    b.ne 1b
    b 8f
2:  ADR x9, _ent_g
    ldr x0, [x9, #G_INV]
    cbz x0, 8f
    ldr w9, [x0, #IV_SELECTED]
    add x0, x0, x9, lsl #5
    fmov s0, s8
    bl Lbreach
    LEAVE
8:  fmov s0, s8
    LEAVE
9:  ret

; Lbreach(const SK*, s0 share) -> s0: 0.15 less, and 0.15 a level above the first, from 0 to 1
Lbreach:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    ldr x9, [x0, #SK_COMP]
    cbz x9, 9f
    CSTR x1, "minecraft:breach"
    bl _item_ench_level
    cbz w0, 9f
    sub w9, w0, #1
    scvtf s0, w9
    FC s1, 0xbe19999a                   ; -0.15f
    fmul s0, s1, s0
    fadd s0, s1, s0
    ldr s1, [sp, #16]
    fadd s0, s1, s0
    movi d1, #0
    fmaxnm s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    ldp x29, x30, [sp], #32
    ret
9:  ldr s0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _breach_armor(s0 damage, s1 armor, s2 toughness, x0 attacker: EN*, 1 or 0, x1 what hit: EN* or 0 for the attacker itself) -> s0 what
; the player's armor lets through: _vit_armor, and Breach on what a mob holds. player_armor_weapon: not what it shot
FN _breach_armor
    cmp x0, #1
    b.ls 9f
    cmp x1, #0
    ccmp x1, x0, #4, ne
    b.ne 9f
    ldr w9, [x0, #EN_EQUIP+SK_COUNT]
    cmp w9, #0
    b.le 9f
    ldr x9, [x0, #EN_EQUIP+SK_COMP]
    cbz x9, 9f
    ENTER
    add x19, x0, #EN_EQUIP
    fmov s8, s0
    frintm s1, s1                       ; as _vit_armor
    fmov s3, #0.25                      ; after_armor
    fmul s2, s2, s3
    fmov s3, #2.0
    fadd s2, s3, s2
    fdiv s2, s0, s2
    fsub s2, s1, s2
    FC s3, 0x3e4ccccd                   ; 0.2f
    fmul s3, s1, s3
    fmaxnm s2, s2, s3
    fmov s3, #20.0
    fminnm s2, s2, s3
    fmov s3, #25.0
    fdiv s0, s2, s3
    mov x0, x19
    bl Lbreach
    fmov s1, #1.0
    fsub s0, s1, s0
    fmul s0, s8, s0
    LEAVE
9:  b _vit_armor

; what a build without the board or the dragon does
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; see statweak.inc
.irp f, _sb_team_of, _sb_who, _vit_impulse_at
.globl \f
.weak_definition \f
\f: mov x0, #0
    ret
.endr
.globl _drg_whole
.weak_definition _drg_whole
_drg_whole:
    ret
.comm _sb_me, 128, 3
