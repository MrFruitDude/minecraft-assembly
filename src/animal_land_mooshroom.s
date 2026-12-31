; The mooshroom: a cow with mushrooms: stew from a bowl, a flower's effects in a brown one's stew, a plain cow after
; shears. Ported from reference/horizon crates/horizon-client/src: mobs/farm.rs, game/mobs/creatures/mod.rs
; (interact_mob), game/blocks/dispenser.rs (shear_mooshroom) and mobs/conversion.rs.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"

; EN_DATA0: 0 red, 1 brown (lightning.s changes it too)
.set MS_MAX, 3                  ; effects it can hold; a flower has one, only an edited save has more
.set LX_STEWN, LX_OWN           ; u16 how many, plus one; 0 = it was fed no flower
.set LX_STEWE, LX_OWN+2         ; u16 effect id [MS_MAX]
.set LX_STEWT, LX_OWN+8         ; u32 its ticks [MS_MAX]
.set STEW_TICKS, 160            ; what the saved form leaves out
; nbt.s
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_SIZE, 32
.set NV_SIZE, 48
.set NI_SIZE, 32

    LAND_ROW _land_mooshroom, "mooshroom", "cow_food", "entity.cow.ambient", "entity.cow.hurt", "entity.cow.death", Lai_moo
    LAND_HOOKS new=Lids, click=Lclick, child=Lchild, write=Lwrite, read=Lread, shear=Lshear
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL, 120, 0.4, 0.45, 0.7, 0.69

.section __DATA,__const
.p2align 3
Lai_moo:
    .quad Lg_moo, 0
    .long SPF_ANIMAL, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_MALUS - SP_MP
    .quad Lm_moo, 0, Lwalkval
    .space SP_SIZE - SP_WALKVAL - 8
Lm_moo:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    .long -1, 0
.p2align 3
Lg_moo:
    GOAL 0, _gl_float
    GOAL 1, _gl_panic, Lp_panic
    GOAL 2, _gl_breed, Lp_breed
    GOAL 3, _gl_tempt, Lp_tempt
    GOAL 4, _gl_follow_parent, Lp_follow
    GOAL 5, _gl_stroll, Lp_stroll
    GOAL 6, _gl_look_player, Lp_look
    GOAL 7, _gl_look_around
    GOALS_END
Lp_panic: .double 2.0
    .quad 0
Lp_breed: .double 1.0
    .quad 0, _land_breed
Lp_tempt: .double 1.25
    .quad _land_mooshroom + LS_TEMPT, 0
    .double 0
Lp_follow: .double 1.25
    .quad 0, 0, 0, 0
Lp_stroll: .double 1.0
    .long 0, GSTF_DRY
    .float 0.001
    .long 0
    .quad 0, 0
Lp_look: .float 6.0, 0
    .long 0, 0
    .quad 0
; the flowers and what they put into the stew (the block's suspicious stew effect)
.macro FLOWER item, effect, ticks
    .section __TEXT,__cstring,cstring_literals
Lfn_\item: .asciz "minecraft:\item"
Lfe_\item: .asciz "minecraft:\effect"
    .section __DATA,__const
    .quad Lfn_\item, Lfe_\item, \ticks
.endm
Lflowers:
    FLOWER dandelion, saturation, 7
    FLOWER golden_dandelion, saturation, 7
    FLOWER blue_orchid, saturation, 7
    FLOWER torchflower, night_vision, 100
    FLOWER poppy, night_vision, 100
    FLOWER allium, fire_resistance, 60
    FLOWER azure_bluet, blindness, 220
    FLOWER red_tulip, weakness, 140
    FLOWER orange_tulip, weakness, 140
    FLOWER white_tulip, weakness, 140
    FLOWER pink_tulip, weakness, 140
    FLOWER oxeye_daisy, regeneration, 140
    FLOWER cornflower, jump_boost, 100
    FLOWER wither_rose, wither, 140
    FLOWER lily_of_the_valley, poison, 220
    FLOWER open_eyeblossom, blindness, 220
    FLOWER closed_eyeblossom, nausea, 140
    .quad 0
.set MS_FLOWERS, 17
.zerofill __DATA,__bss,Lflower,MS_FLOWERS*12,2      ; {i32 item, i32 effect, u32 ticks}
.data
.p2align 2
Lready: .long 0
Lbucket: .long -1                       ; items
Lmilk: .long -1
Lbowl: .long -1
Lsoup: .long -1
Lstew: .long -1
Lshears: .long -1
Lmycelium: .long -1                     ; block
Lcow: .long -1                          ; entity type
Ls_milk: .long -1                       ; sounds
Ls_soup: .long -1
Ls_stew: .long -1
Ls_eat: .long -1
Ls_shear: .long -1
.text

; ids, once, with the first mooshroom
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    LFIND Lbucket, _item_find, "minecraft:bucket"
    LFIND Lmilk, _item_find, "minecraft:milk_bucket"
    LFIND Lbowl, _item_find, "minecraft:bowl"
    LFIND Lsoup, _item_find, "minecraft:mushroom_stew"
    LFIND Lstew, _item_find, "minecraft:suspicious_stew"
    LFIND Lshears, _item_find, "minecraft:shears"
    LFIND Lmycelium, _blk_find, "minecraft:mycelium"
    LFIND Lcow, _ent_find, "minecraft:cow"
    LFIND Ls_milk, _snd_find, "minecraft:entity.cow.milk"
    LFIND Ls_soup, _snd_find, "minecraft:entity.mooshroom.milk"
    LFIND Ls_stew, _snd_find, "minecraft:entity.mooshroom.suspicious_milk"
    LFIND Ls_eat, _snd_find, "minecraft:entity.mooshroom.eat"
    LFIND Ls_shear, _snd_find, "minecraft:entity.mooshroom.shear"
    ADR x19, Lflowers
    ADR x20, Lflower
2:  ldr x0, [x19]
    cbz x0, 9f
    bl _item_find
    str w0, [x20]
    ldr x0, [x19, #8]
    bl _eff_find
    ldr w9, [x19, #16]
    stp w0, w9, [x20, #4]
    add x19, x19, #24
    add x20, x20, #12
    b 2b
9:  LEAVE

; walkval(EN*, w1 x, w2 y, w3 z) -> s0: MushroomCow.getWalkTargetValue: mycelium first, else the light
Lwalkval:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x3, [sp, #16]
    stp w1, w2, [sp, #32]
    sub w2, w2, #1
    bl _land_block
    LDG w9, Lmycelium
    fmov s0, #10.0
    cmp w1, w9
    b.eq 9f
    ldp x0, x3, [sp, #16]
    ldr x0, [x0, #EN_LEVEL]
    ldp w1, w2, [sp, #32]
    bl _ai_brightness
    fmov s1, #0.5
    fsub s0, s0, s1
9:  ldp x29, x30, [sp], #48
    ret

; child(EN *child, EN *parent, EN *partner): MushroomCow.getOffspringVariant, from the parent's random: the other colour
; once in 1024 when both have one, else either's
Lchild:
    ENTER
    mov x21, x0
    mov x19, x1
    ldrb w22, [x1, #LD_D0]
    ldrb w23, [x2, #LD_D0]
    cmp w22, w23
    b.ne 1f
    LRND 1024
    cbnz w0, 1f
    eor w22, w22, #1
    b 2f
1:  add x0, x19, #EN_RNG
    bl _lr_bool
    cmp w0, #0
    csel w22, w22, w23, ne
2:  strb w22, [x21, #LD_D0]
    LEAVE

; ---------------------------------------------------------------- the player's click
; click(EN*, w1 item, LVL*, SK*) -> PR_* or -1
Lclick:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne Lnot
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov x21, x3
    LDG w9, Lbucket
    cmp w20, w9
    b.ne 1f
    LDG w22, Lmilk
    LDG w23, Ls_milk
    b 21f
1:  LDG w9, Lbowl
    cmp w20, w9
    b.ne 3f
    LDG w22, Lsoup
    LDG w23, Ls_soup
    add x9, x19, #LX_STEWN
    ldrh w9, [x9]
    cbz w9, 21f
    LDG w22, Lstew
    LDG w23, Ls_stew
21: tbnz w22, #31, 8f
    ADR x24, _passive_give
    stp xzr, xzr, [x24]
    stp xzr, xzr, [x24, #16]
    mov w9, #1
    stp w22, w9, [x24]
    LDG w9, Lstew
    cmp w22, w9
    b.ne 22f
    mov x0, x19
    mov x1, x24
    bl Lseason
22: mov x0, x19
    mov w1, w23
    fmov s0, #1.0
    fmov s1, #1.0
    bl _land_play
    mov w0, #PR_SWAPPED
    LEAVE
3:  LDG w9, Lshears
    cmp w20, w9
    b.ne 4f
    mov x0, x19
    ldr x1, [x19, #EN_LEVEL]
    bl Lshorn
    mov w0, #PR_TOOL
    LEAVE
    ; a brown one eats a flower and keeps its effects for the next bowl
4:  ldrb w9, [x19, #LD_D0]
    cbz w9, 8f
    tbnz w20, #31, 8f
    ADR x9, Lflower
    mov w10, #MS_FLOWERS
5:  ldr w11, [x9]
    cmp w11, w20
    b.eq 6f
    add x9, x9, #12
    subs w10, w10, #1
    b.ne 5b
8:  mov w0, #-1
    LEAVE
6:  ldp d0, d1, [x19, #EN_POS]          ; where the particles rise
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #0.5
    fadd d1, d1, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    add x10, x19, #LX_STEWN
    ldrh w11, [x10]
    cbnz w11, 7f
    ldp w11, w12, [x9, #4]
    mov w13, #2
    strh w13, [x10]
    strh w11, [x10, #LX_STEWE-LX_STEWN]
    str w12, [x10, #LX_STEWT-LX_STEWN]
    mov x0, x19
    LDG w1, Ls_eat
    fmov s0, #2.0
    fmov s1, #1.0
    bl _land_play
    CSTR x0, "minecraft:effect"
    mov w1, #4
    bl Lpuff
    mov w0, #PR_CONSUMED
    LEAVE
7:  CSTR x0, "minecraft:smoke"          ; it has some already
    mov w1, #2
    bl Lpuff
    mov w0, #PR_HANDLED
    LEAVE
Lnot:
    mov w0, #-1
    ret
; puff(x0 type, w1 count, the place on the caller's stack)
Lpuff:
    mov x2, sp
    fmov s0, #0.5
    movi d1, #0
    LFS s2, 0x3e4ccccd                  ; 0.2f
    b _land_particles

; season(EN*, SK*): moves its effects into the stew
Lseason:
    ENTER NW_SIZE + NV_SIZE
    mov x19, x0
    mov x21, x1
    mov x20, sp
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    bl _nbtw_begin
    CSTR x1, "minecraft:suspicious_stew_effects"
    bl Leffects
    mov x0, x20
    bl _nbtw_end
    add x0, sp, #NW_SIZE
    ldp x1, x2, [sp]
    bl _nbtr_root
    cbz w0, 1f
    mov x0, x21
    add x1, sp, #NW_SIZE
    bl _item_comp_set
1:  mov x0, x20
    bl _nbtw_free
    add x9, x19, #LX_STEWN
    strh wzr, [x9]
    LEAVE

; effects(x19 EN*, x20 NW*, x1 name): what it holds as a list
Leffects:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    add x9, x19, #LX_STEWN
    ldrh w22, [x9]
    sub w22, w22, #1
    mov x0, x20
    mov w2, #TAG_COMPOUND
    mov w3, w22
    bl _nbtw_list
    mov w21, #0
1:  cmp w21, w22
    b.hs 9f
    mov x0, x20
    mov x1, #0
    bl _nbtw_begin
    add x9, x19, #LX_STEWE
    ldrh w1, [x9, w21, uxtw #1]
    CSTR x0, "minecraft:mob_effect"
    bl _reg_name
    mov x2, x0
    LNUM _nbtw_string, "id"
    add x9, x19, #LX_STEWT
    ldrsw x2, [x9, w21, uxtw #2]
    cmp w2, #STEW_TICKS
    b.eq 2f
    LNUM _nbtw_int, "duration"
2:  mov x0, x20
    bl _nbtw_end
    add w21, w21, #1
    b 1b
9:  ldp x21, x22, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- shears
; shear(EN*, LVL*) -> 1 when it was shorn, for a dispenser
Lshear:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq Lshorn
    mov w0, #0
    ret
; shorn(EN*, LVL*) -> 1: MushroomCow.shear: a cow stands in its place, five mushrooms fall from its back
Lshorn:
    ENTER SK_SIZE + 32
    mov x19, x0
    mov x20, x1
    LSAY x19, Ls_shear
    LDG w1, Lcow
    tbnz w1, #31, 9f
    mov x0, x20
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_spawn
    cbz x0, 9f
    mov x21, x0
    ldr q0, [x19, #EN_YAW]              ; yaw, pitch, head, body; the last tick's are the same
    str q0, [x21, #EN_YAW]
    str q0, [x21, #EN_PYAW]
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    stp d0, d1, [x21, #EN_VEL]
    str d2, [x21, #EN_VEL+16]
    ldr d0, [x19, #EN_FALL]
    str d0, [x21, #EN_FALL]
    ldr w9, [x19, #EN_HURTTIME]
    str w9, [x21, #EN_HURTTIME]
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_GROUND | EF2_NOGRAV | EF2_PERSIST)
    and w9, w9, w10
    ldr w10, [x21, #EN_FLAGS]
    orr w9, w9, w10
    str w9, [x21, #EN_FLAGS]
    mov x0, x19
    mov x1, x21
    bl _name_copy
    mov x0, x21                         ; ConversionType.convertCommon and the lead
    bl _passive_new
    ldr w9, [x19, #EN_INVUL]
    str w9, [x21, #EN_INVUL]
    LDW w9, x19, E_NEFF
    STW w9, x21, E_NEFF
    add x9, x19, #E_EFF
    add x10, x21, #E_EFF
.irp o, 0, 32, 64, 96
    ldp q0, q1, [x9, #\o]
    stp q0, q1, [x10, #\o]
.endr
    ldr w9, [x19, #E_PF]
    ldr w10, [x21, #E_PF]
    mov w11, #(PF_NOAI | PF_INVULN | PF_SILENT)
    and w9, w9, w11
    orr w10, w10, w9
    str w10, [x21, #E_PF]
    ldr w9, [x19, #LD_FLAGS]
    tst w9, #LDF_LEFT
    ldr w10, [x21, #P_BITS]
    and w11, w10, #~PB_LEFT             ; not what a new cow draws
    orr w10, w10, #PB_LEFT
    csel w10, w10, w11, ne
    str w10, [x21, #P_BITS]
    LDW w9, x19, LX_FORCED
    str w9, [x21, #P_FORCED]
    mov x0, x21                         ; a breeding pause goes on
    LDW w1, x19, LX_AGE
    bl _passive_set_age
    mov x0, x19
    mov x1, x21
    bl _lead_move
    ldp d0, d1, [x19, #EN_POS]          ; ExplosionParticle at half its height
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #EN_HEIGHT]
    fcvt d3, s3
    str d3, [sp, #SK_SIZE + 24]
    fmov d4, #0.5
    fmul d3, d3, d4
    fadd d1, d1, d3
    stp d0, d1, [sp, #SK_SIZE]
    str d2, [sp, #SK_SIZE + 16]
    CSTR x0, "minecraft:explosion"
    mov w1, #1
    add x2, sp, #SK_SIZE
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl _land_particles
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    LDG w1, Lshears
    mov w2, #1
    bl _item_set
    ldrb w9, [x19, #LD_D0]
    CSTR x1, "minecraft:shearing/mooshroom/red"
    CSTR x10, "minecraft:shearing/mooshroom/brown"
    cmp w9, #0
    csel x1, x1, x10, eq
    mov x0, x19
    mov x2, sp
    ldr d0, [sp, #SK_SIZE + 24]
    mov w3, #0
    bl _land_shed
    mov x0, sp
    bl _item_clear
    mov x0, x19
    bl _ent_remove
9:  mov w0, #1
    LEAVE

; ---------------------------------------------------------------- saving
Lwrite:                                 ; (EN*, NW*)
    ENTER
    mov x19, x0
    mov x20, x1
    ldrb w9, [x19, #LD_D0]
    CSTR x2, "red"
    CSTR x10, "brown"
    cmp w9, #0
    csel x2, x2, x10, eq
    LNUM _nbtw_string, "Type"
    add x9, x19, #LX_STEWN
    ldrh w9, [x9]
    cbz w9, 1f
    CSTR x1, "stew_effects"
    bl Leffects
1:  LEAVE

.section __DATA,__const
.p2align 3
Lcolours: .quad Ln_red, Ln_brown, 0
.section __TEXT,__cstring,cstring_literals
Ln_red: .asciz "red"
Ln_brown: .asciz "brown"
.text
.set LR_LIST, 0                 ; NV
.set LR_IT, NV_SIZE             ; NI
.set LR_ONE, LR_IT+NI_SIZE      ; NV
.set LR_VAL, LR_ONE+NV_SIZE     ; NV
.set LR_NAME, LR_VAL+NV_SIZE    ; char[80]
Lread:                                  ; (EN*, const NV*)
    ENTER LR_NAME+80
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "Type"
    ADR x2, Lcolours
    bl _land_nbt_name
    cmp w0, #1
    cset w0, eq
    strb w0, [x19, #LD_D0]
    add x9, x19, #LX_STEWN
    strh wzr, [x9]
    add x0, sp, #LR_LIST
    mov x1, x20
    CSTR x2, "stew_effects"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #LR_IT
    add x1, sp, #LR_LIST
    bl _nbtr_iter
    mov w21, #0
1:  add x0, sp, #LR_IT
    add x1, sp, #LR_ONE
    bl _nbtr_next
    cbz w0, 3f
    cmp w0, #TAG_COMPOUND
    b.ne 9f                             ; one that cannot be read voids the list
    cmp w21, #MS_MAX
    b.hs 1b
    add x0, sp, #LR_VAL
    add x1, sp, #LR_ONE
    CSTR x2, "id"
    bl _nbtr_get
    add x0, sp, #LR_VAL
    add x1, sp, #LR_NAME
    mov x2, #80
    bl _nbtr_str
    tbnz w0, #31, 9f
    add x0, sp, #LR_NAME
    bl _eff_find
    tbnz w0, #31, 9f
    mov w22, w0
    add x0, sp, #LR_ONE
    CSTR x1, "duration"
    mov w2, #STEW_TICKS
    bl _land_nbt_int
    add x9, x19, #LX_STEWE
    strh w22, [x9, w21, uxtw #1]
    add x9, x19, #LX_STEWT
    str w0, [x9, w21, uxtw #2]
    add w21, w21, #1
    b 1b
3:  add w21, w21, #1
    add x9, x19, #LX_STEWN
    strh w21, [x9]
9:  LEAVE
