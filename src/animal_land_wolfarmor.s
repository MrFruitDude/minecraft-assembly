; Wolf armor: put on, mended with armadillo scutes and taken off by the owner; it takes the hits instead of the wolf, cracks
; and breaks. The wolf itself is passive.s's, which asks _wolf_click; entity.s asks _wolf_plate in every hit. Ported from
; reference/horizon/crates/horizon-client/src/mobs/wolf.rs and game/mobs/creatures/mod.rs (Wolf.mobInteract).
;
; The piece lies in the wolf's chest slot, where entmodel.s looks for it, and is saved as "body" (MK_BODY of mount.s, which
; also lets it fall when the wolf dies).
;
;   _wolf_init()                                             from _land_init: ids, and the wolf's MK_BODY
;   _wolf_click(EN*, SK *held or 0, w2 1 it is their own) -> w0 PR_*, -1 = the click is not about armor
;   _wolf_plate(EN*, w1 damage type, s0 what armor and effects left of the hit, s1 the hit before them, below 0 when its type
;       passes armor) -> w0 1 the piece took all of it, 0 the wolf gets it
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.include "advance.inc"
.include "ge.inc"

.set DURABILITY, 64             ; WOLF_ARMOR_DURABILITY
.set WORN, EN_EQUIP + 4*SK_SIZE
.set MK_BODY, 16                ; mount.s
.set E_EYE, 764                 ; entity.s: f32 eye height
.comm _mount_kind,1024,2

.data
.p2align 2
Lw_wolf: .long -1
Lw_armor: .long -1
Lw_scute: .long -1
Lw_shears: .long -1
Lw_pass: .long -1               ; damage tag bypasses_wolf_armor
Lw_on: .long -1                 ; sounds
Lw_off: .long -1
Lw_mend: .long -1
Lw_hit: .long -1
Lw_crack: .long -1
Lw_break: .long -1
.zerofill __DATA,__bss,wa_rng,LR_SIZE,3     ; the client's, for the break
.text
.p2align 2

FN _wolf_init
    ENTER 32
    LFIND Lw_wolf, _ent_find, "minecraft:wolf"
    LFIND Lw_armor, _item_find, "minecraft:wolf_armor"
    LFIND Lw_scute, _item_find, "minecraft:armadillo_scute"
    LFIND Lw_shears, _item_find, "minecraft:shears"
    LTAG Lw_pass, 5, "minecraft:bypasses_wolf_armor"
    LFIND Lw_on, _snd_find, "minecraft:item.armor.equip_wolf"
    LFIND Lw_off, _snd_find, "minecraft:item.armor.unequip_wolf"
    LFIND Lw_mend, _snd_find, "minecraft:item.wolf_armor.repair"
    LFIND Lw_hit, _snd_find, "minecraft:item.wolf_armor.damage"
    LFIND Lw_crack, _snd_find, "minecraft:item.wolf_armor.crack"
    LFIND Lw_break, _snd_find, "minecraft:entity.item.break"
    ADR x0, wa_rng
    mov x1, #0x77a
    bl _lr_seed
    LDG w9, Lw_wolf
    tbnz w9, #31, 1f
    ADR x10, _mount_kind
    ldr w11, [x10, w9, uxtw #2]
    orr w11, w11, #MK_BODY
    str w11, [x10, w9, uxtw #2]
1:  LEAVE

; worn(x19 EN*) -> x0 its SK*, flags eq when that is wolf armor
Lworn:
    add x0, x19, #WORN
    ldp w9, w10, [x0]
    LDG w11, Lw_armor
    cmp w10, #0
    ccmp w9, w11, #0, gt
    ret

FN _wolf_click
    ENTER
    mov x19, x0
    mov x20, x1
    cbz w2, 9f
    cbz x1, 9f
    ldr w21, [x1, #SK_ITEM]
    LDG w9, Lw_shears
    cmp w21, w9
    b.eq 1f
    LDG w9, Lw_armor
    cmp w21, w9
    b.eq 3f
    LDG w9, Lw_scute
    cmp w21, w9
    b.eq 5f
9:  mov w0, #-1
    LEAVE
    ; shears, not while sneaking: it falls off where a rider would sit
1:  bl Lworn
    b.ne 9b
    mov x22, x0
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldr w9, [x9, #PL_FLAGS]
    tbnz w9, #3, 9b                     ; PF_SNEAK
    LSAY x19, Lw_off
    mov w0, #TR_PLAYER_SHEARED_EQUIPMENT
    mov x1, x22
    mov x2, x19
    bl _adv_item_entity
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    LFD d3, 0x3fea333333333333          ; 0.81875
    fadd d1, d1, d3
    LFD d3, 0xbfb0000000000000          ; -0.0625
    fadd d2, d2, d3
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x22
    bl _ent_drop
    mov x0, x22
    bl _item_clear
    mov w0, #GE_unequip
    bl Lpost
    mov w0, #PR_TOOL
    LEAVE
    ; armor, on a grown one that has nothing on
3:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 9b
    add x0, x19, #WORN
    bl _item_empty
    cbz w0, 9b
    add x0, x19, #WORN
    mov x1, x20
    bl _item_copy
    mov w9, #1
    str w9, [x19, #(WORN + SK_COUNT)]
    LSAY x19, Lw_on
    mov w0, #GE_equip
    bl Lpost
    mov w0, #PR_CONSUMED
    LEAVE
    ; a scute mends an eighth, while the wolf sits
5:  ldr w9, [x19, #P_BITS]
    tst w9, #PB_SIT
    b.eq 9b
    bl Lworn
    b.ne 9b
    ldr w9, [x0, #SK_DAMAGE]
    cmp w9, #0
    b.le 9b
    subs w9, w9, #(DURABILITY / 8)
    csel w9, wzr, w9, lt
    str w9, [x0, #SK_DAMAGE]
    LSAY x19, Lw_mend
    mov w0, #PR_CONSUMED
    LEAVE
; post(x19 EN*, w0 GE_*): the wolf's own game event
Lpost:
    mov w1, w0
    ldr x0, [x19, #EN_LEVEL]
    mov x2, x19
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    b _ge_post

FN _wolf_plate
    ENTER 48
    mov x19, x0
    mov w20, w1
    fmov s8, s0
    fmov s9, s1
    LDG w9, Lw_wolf
    ldr w10, [x19, #EN_TYPE]
    cmp w9, w10
    b.ne 8f
    bl Lworn
    b.ne 8f
    mov x21, x0
    ADR x9, _ent_g
    ldr x22, [x9, #G_TSND]
    ldr x9, [x9, #G_DMG]
    cmp w20, #256
    b.hs 1f
    ldr w9, [x9, w20, uxtw #2]
    tst w9, #DB_NOINVUL
    b.ne 5f
    LDG w0, Lw_pass
    tbnz w0, #31, 1f
    mov w1, w20
    bl _tag_has
    cbnz w0, 5f
    ; Wolf.actuallyHurt: one point for every point begun. passive.s has lent the type's sounds to this hit
1:  cbz x22, 2f
    LDG w9, Lw_hit
    ldr w10, [x19, #EN_TYPE]
    lsl w10, w10, #3
    str w9, [x22, x10]
2:  fcvtps w0, s8                       ; saturates
    bl Lcracks
    mov w23, w1
    bl Lwear
    bl Lcracks
    cmp w1, w23
    b.eq 3f
    LSAY x19, Lw_crack                  ; and twenty scutes
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #1.0
    fadd d1, d1, d3
    bl Lscutes
3:  mov w0, #1
    LEAVE
    ; Wolf.hurtArmor: a hit that it does not take wears it by a quarter, without a sound
5:  fcmp s9, #0.0
    b.le 8f
    fmov s0, #0.25
    fmul s0, s9, s0
    fmov s1, #1.0
    fmaxnm s0, s0, s1
    fcvtzs w0, s0
    bl Lwear
8:  mov w0, #0
    LEAVE

; cracks(x19 EN*) -> w1 how many of the steps 0.95, 0.69 and 0.32 it is below, 0 without a piece. Keeps w0
Lcracks:
    add x9, x19, #WORN
    ldp w10, w11, [x9]
    LDG w12, Lw_armor
    mov w1, #0
    cmp w11, #0
    ccmp w10, w12, #0, gt
    b.ne 1f
    ldr w10, [x9, #SK_DAMAGE]
    mov w11, #DURABILITY
    sub w10, w11, w10
    scvtf s0, w10
    scvtf s1, w11
    fdiv s0, s0, s1
    LFS s1, 0x3f733333                  ; 0.95f
    fcmp s0, s1
    cinc w1, w1, mi
    LFS s1, 0x3f30a3d7                  ; 0.69f
    fcmp s0, s1
    cinc w1, w1, mi
    LFS s1, 0x3ea3d70a                  ; 0.32f
    fcmp s0, s1
    cinc w1, w1, mi
1:  ret

; wear(x19 EN*, x21 its piece, w0 points): it breaks at its last one: LivingEntity.breakItem
Lwear:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    ldr w9, [x21, #SK_DAMAGE]
    adds w9, w9, w0
    b.vs 1f
    cmp w9, #DURABILITY
    b.ge 1f
    str w9, [x21, #SK_DAMAGE]
    b 2f
1:  mov x0, x21
    bl _item_clear
    ADR x0, wa_rng
    bl _lr_float
    LFS s1, 0x3ecccccd                  ; 0.4f
    fmul s1, s0, s1
    LFS s0, 0x3f4ccccd                  ; 0.8f
    fadd s1, s1, s0
    mov x0, x19
    LDG w1, Lw_break
    bl _land_play
    LDG w0, Lw_armor                    ; five crumbs before its face
    mov x1, #0
    mov w2, #5
    ADR x3, wa_rng
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    ldp s3, s4, [x19, #EN_YAW]
    adrp x16, _pt_eat@GOTPAGE
    ldr x16, [x16, _pt_eat@GOTPAGEOFF]
    blr x16
2:  ldp x29, x30, [sp], #48
    ret

; scutes(d0-d2 where): ServerLevel.sendParticles(item armadillo_scute, 20, 0.2, 0.1, 0.2, 0.1)
Lscutes:
    ENTER 144
    stp d0, d1, [sp, #40]
    str d2, [sp, #56]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:item"
    bl _reg_find
    tbnz w0, #31, 9f
    LDG w9, Lw_scute                    ; the item as a variable number
    tbnz w9, #31, 9f
    add x10, sp, #128
    mov x11, x10
1:  and w12, w9, #127
    lsr w9, w9, #7
    cbz w9, 2f
    orr w12, w12, #128
    strb w12, [x11], #1
    b 1b
2:  mov w13, #1                         ; one of it, no components
    strb w12, [x11], #1
    strb w13, [x11], #1
    strh wzr, [x11], #2
    sub x11, x11, x10
    stp x0, x10, [sp]
    stp x11, xzr, [sp, #16]
    str xzr, [sp, #32]
    LFS s0, 0x3e4ccccd                  ; 0.2f
    LFS s1, 0x3dcccccd                  ; 0.1f
    fmov w9, s0
    fmov w10, s1
    stp x9, x10, [sp, #64]
    stp x9, x10, [sp, #80]
    stp x10, x10, [sp, #96]
    mov w9, #20
    stp x9, xzr, [sp, #112]
    mov x0, #0
    mov x1, sp
    mov w2, #0
    adrp x16, _pt_on_particles@GOTPAGE
    ldr x16, [x16, _pt_on_particles@GOTPAGEOFF]
    blr x16
9:  LEAVE
