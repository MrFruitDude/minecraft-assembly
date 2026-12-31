; Using items in the air and on mobs: bow, crossbow, trident, everything that is thrown, rockets, spawn eggs,
; bottles and buckets on fluids, item cooldowns, name tag and golden apple on a mob. It also gives projectile.s
; and hostile.s what they ask of the rest of the game (_proj_hooks and the _hostile_* hooks).
; Main thread only, one local player. Eating, drinking and the shield stay in vitals.s, which also counts the
; ticks of a draw (VT_USETICKS); this file says when a draw may start and what happens at its end.
; Ported from reference/horizon; every function names its source file.
;   gi = crates/horizon-client/src/game/items    gm = crates/horizon-client/src/game/mobs/creatures/mod.rs
;   hw = crates/horizon-world/src    hi = crates/horizon-items/src
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "blk.inc"                   ; blocks are changed as blockplace.s does it
.include "ge.inc"
.include "rules.inc"
.include "advance.inc"
.include "sculkweak.inc"
.include "advweak.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set PASSIVE_DEFS_ONLY, 1
.include "../passive.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"

; ---------------------------------------------------------------- layouts of other modules
; nbt.s
.set TAG_BYTE, 1
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
; json.s
.set JV_PTR, 0
.set JV_LEN, 8
.set JV_TYPE, 16
; projectile.s
.set PS_EYE, 0
.set PS_VEL, 24
.set PS_PITCH, 48
.set PS_YAW, 52
.set PS_ID, 56
.set PS_GROUND, 60
.set PS_SIZE, 64
.set PJ_FLAGS, EN_EXTRA+0
.set PJ_PUNCH, EN_EXTRA+36
.set PJ_WEAPON, EN_EXTRA+76
.set PJF_ANGLED, 512
.set PJF_BREATH, 1024
.set PK_YES, 1
.set PK_CREATIVE, 2
.set PH_CTX, 0
.set PH_EFFECTS, 8
.set PH_XP, 24
.set PH_TELEPORT, 32
.set PH_BLOCKHIT, 40
.set PH_DOUSE, 48
.set PH_HATCH, 56
.set PH_KBRES, 72
.set PH_SIZE, 88

.set PLAYER_ID, 0x7fffffff          ; EN_OWNER of the local player, as _xpl_player_id
.set USE_TICKS, 72000               ; how long a draw may last
.set MAXCHARGED, 16                 ; projectiles in a crossbow; Horizon stops at 1024, Multishot gives 3
.set NCD, 32                        ; cooldowns at once
.set KINDS, 4096                    ; item ids

; ---------------------------------------------------------------- state
.set U_PL, 0
.set U_LVL, 8
.set U_VT, 16
.set U_IV, 24
.set U_KIND, 32                     ; u32 UK_* of the draw in progress, 0 none
.set U_HAND, 36                     ; its hand, hotbar slot and item: another one ends it
.set U_SLOT, 40
.set U_ITEM, 44
.set U_CHARGE, 48                   ; i32 ticks a crossbow needs, for _iu_state
.set U_PLAYED, 52                   ; u32 bits: loading sounds already played
.set U_TICK, 56                     ; i32 counter of the cooldowns
.set U_NCD, 60                      ; u32 how many of U_CD are in use
.set U_SPIN, 64                     ; i32 ticks left of a Riptide spin
.set U_EATEN, 72                    ; u64 group and
.set U_EATCD, 68                    ; i32 ticks of the cooldown of what is eaten in this tick
.set U_CD, 80                       ; CD[NCD]: u64 group, i32 start, i32 end
.set U_SPINBOX, U_CD + NCD*16        ; u32 PL_FLAGS at the end of the last tick, for the height of the spin
.set U_SPEAR, U_SPINBOX + 16         ; what the charge with a spear remembers: spear.s SPS
.set SPS_SIZE, 528
.set U_SIZE, U_SPEAR + SPS_SIZE

.set UK_BOW, 1                      ; _iu_state's kinds
.set UK_CROSSBOW, 2
.set UK_TRIDENT, 3
.set UK_SPIN, 4
.set UK_EYE, 5                      ; an ender eye that was thrown: in use until the button is up. Not for _iu_state
.set UK_BUNDLE, 7                   ; empties itself: bundle.s
.set UK_HORN, 8                     ; a goat horn is held up as long as it calls: enchfx.s
.set UK_SPEAR, 6                    ; spear.s stabs every tick. Not for _iu_state either: entmodel.s knows the item

.zerofill __DATA,__bss,Liu,U_SIZE,4
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt). The
; four pointers before U_KIND stay: they lead to variables that change places themselves. 0 is right for a new player
.section __DATA,__const
.p2align 3
.globl _iu_seat
_iu_seat:
    .quad Liu + U_KIND, U_SIZE - U_KIND
    .quad 0
.text
.zerofill __DATA,__bss,Lkind,KINDS,4 ; u8 by item id: throw number + 1, or KD_*
.set KD_BOW, 32
.set KD_CROSSBOW, 33
.set KD_TRIDENT, 34
.set KD_SPAWN, 35
.set KD_ROCKET, 36
.set KD_BOTTLE, 37
.set KD_POTION, 38
.set KD_BUCKET, 39
.set KD_EYE, 40
.set KD_SPEAR, 41
.set KD_BUNDLE, 42
.set KD_HORN, 43
.set KD_ROD, 44
.set KD_LAST, 44

; ---------------------------------------------------------------- ids, looked up once
; IDS starts a list of names, ID_ sym, "name" adds one: \sym is its offset in Lid
.set idn, 0
.macro ID_ sym, name
    .set \sym, idn*4
    .set idn, idn+1
    .section __TEXT,__cstring,cstring_literals
Lidn\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lidn\@
.endm
.section __DATA,__const
.p2align 3
Lid_items:
    ID_ I_BOW, "bow"
    ID_ I_CROSSBOW, "crossbow"
    ID_ I_TRIDENT, "trident"
    ID_ I_SNOWBALL, "snowball"
    ID_ I_EGG, "egg"
    ID_ I_BLUEEGG, "blue_egg"
    ID_ I_BROWNEGG, "brown_egg"
    ID_ I_PEARL, "ender_pearl"
    ID_ I_SPLASH, "splash_potion"
    ID_ I_LINGERING, "lingering_potion"
    ID_ I_XPBOTTLE, "experience_bottle"
    ID_ I_WIND, "wind_charge"
    ID_ I_ROCKET, "firework_rocket"
    ID_ I_ARROW, "arrow"
    ID_ I_SPECTRAL, "spectral_arrow"
    ID_ I_POTION, "potion"
    ID_ I_BOTTLE, "glass_bottle"
    ID_ I_BREATH, "dragon_breath"
    ID_ I_CHORUS, "chorus_fruit"
    ID_ I_GAPPLE, "golden_apple"
    ID_ I_NAMETAG, "name_tag"
    ID_ I_LEAD, "lead"
    ID_ I_BUCKET, "bucket"
    ID_ I_EYE, "ender_eye"
    ID_ I_ICEBALL, "ice_ball"
    ID_ I_HORN, "goat_horn"
    ID_ I_ROD, "fishing_rod"
    .quad 0
Lid_ents:
    ID_ T_SNOWBALL, "snowball"
    ID_ T_EGG, "egg"
    ID_ T_PEARL, "ender_pearl"
    ID_ T_SPLASH, "splash_potion"
    ID_ T_LINGERING, "lingering_potion"
    ID_ T_XPBOTTLE, "experience_bottle"
    ID_ T_WIND, "wind_charge"
    ID_ T_ROCKET, "firework_rocket"
    ID_ T_ARROW, "arrow"
    ID_ T_SPECTRAL, "spectral_arrow"
    ID_ T_TRIDENT, "trident"
    ID_ T_CLOUD, "area_effect_cloud"
    ID_ T_VILLAGER, "villager"
    ID_ T_ZVILLAGER, "zombie_villager"
    ID_ T_HORSE, "horse"
    ID_ T_RABBIT, "rabbit"
    ID_ T_SHEEP, "sheep"
    ID_ T_WOLF, "wolf"
    ID_ T_CAT, "cat"
    ID_ T_PIG, "pig"
    ID_ T_COW, "cow"
    ID_ T_CHICKEN, "chicken"
    ID_ T_COD, "cod"
    ID_ T_SALMON, "salmon"
    ID_ T_BAT, "bat"
    ID_ T_GOLEM, "iron_golem"
    ID_ T_EYE, "eye_of_ender"
    ID_ T_ICEBALL, "ice_ball"
    .quad 0
Lid_snds:
    ID_ S_SNOWBALL, "entity.snowball.throw"
    ID_ S_EGG, "entity.egg.throw"
    ID_ S_PEARL, "entity.ender_pearl.throw"
    ID_ S_SPLASH, "entity.splash_potion.throw"
    ID_ S_LINGERING, "entity.lingering_potion.throw"
    ID_ S_XPBOTTLE, "entity.experience_bottle.throw"
    ID_ S_WIND, "entity.wind_charge.throw"
    ID_ S_ARROW, "entity.arrow.shoot"
    ID_ S_BREAK, "entity.item.break"
    ID_ S_CBSTART, "item.crossbow.loading_start"
    ID_ S_CBMID, "item.crossbow.loading_middle"
    ID_ S_CBEND, "item.crossbow.loading_end"
    ID_ S_CBQUICK, "item.crossbow.quick_charge_1" ; three in a row
    ID_ S_CBQUICK2, "item.crossbow.quick_charge_2"
    ID_ S_CBQUICK3, "item.crossbow.quick_charge_3"
    ID_ S_CBSHOOT, "item.crossbow.shoot"
    ID_ S_TRTHROW, "item.trident.throw"
    ID_ S_RIPTIDE, "item.trident.riptide_1"       ; three in a row
    ID_ S_RIPTIDE2, "item.trident.riptide_2"
    ID_ S_RIPTIDE3, "item.trident.riptide_3"
    ID_ S_FILL, "item.bottle.fill"
    ID_ S_FILLBREATH, "item.bottle.fill_dragonbreath"
    ID_ S_EMPTY, "item.bottle.empty"
    ID_ S_SPLASHING, "entity.generic.splash"
    ID_ S_CHIME, "block.amethyst_block.chime"
    ID_ S_CHORUS, "item.chorus_fruit.teleport"
    ID_ S_EYEFLY, "entity.ender_eye.launch"
    ID_ S_EYEEND, "entity.ender_eye.death"
    ID_ S_ICEBALL, "entity.ice_ball.throw"
    .quad 0
.set NID, idn
.zerofill __DATA,__bss,Lid,NID*4 + 52,4
; the rest behind them, looked up by hand
.set G_ARROWS, NID*4                ; item tag arrows
.set P_WATER, NID*4 + 4             ; potion water
.set D_PLATTACK, NID*4 + 8          ; damage type player_attack
.set G_MUD, NID*4 + 12              ; block tag convertible_to_mud
.set G_GAZE, NID*4 + 16             ; item tag gaze_disguise_equipment
.set G_GOLD, NID*4 + 20             ; item tag piglin_safe_armor
.set G_IMPACT, NID*4 + 24           ; entity type tag impact_projectiles
.set B_AMETHYST, NID*4 + 28         ; block amethyst_block
.set X_WEAKNESS, NID*4 + 32         ; effects
.set X_NAUSEA, NID*4 + 36
.set G_LANDS, NID*4 + 40            ; block tags entities_can_teleport_to, consumable_does_not_teleport_to
.set G_NOLAND, NID*4 + 44
.set B_FRAME, NID*4 + 48            ; block end_portal_frame

; ---------------------------------------------------------------- enchantment values (f32 base, per level above 1)
.set E_COUNT, 0                     ; multishot: more projectiles
.set E_SPREAD, 8                    ; multishot: degrees
.set E_QUICK, 16                    ; quick charge: seconds
.set E_SPIN, 24                     ; riptide: strength of the push
.zerofill __DATA,__bss,Lval,32,3
.macro NAME text
    .section __TEXT,__cstring,cstring_literals
Lnm\@: .asciz "\text"
    .section __DATA,__const
    .quad Lnm\@
.endm
.section __DATA,__const
.p2align 3
Lvalnames:
    NAME "enchantment/multishot"
    NAME "effects|minecraft:projectile_count|0|effect|value|%s"
    NAME "enchantment/multishot"
    NAME "effects|minecraft:projectile_spread|0|effect|value|%s"
    NAME "enchantment/quick_charge"
    NAME "effects|minecraft:crossbow_charge_time|value|%s"
    NAME "enchantment/riptide"
    NAME "effects|minecraft:trident_spin_attack_strength|value|%s"
    .quad 0

; ---------------------------------------------------------------- what is thrown
; item, entity, sound (offsets in Lid), f32 pitch offset, f32 speed, TK_*
.set TK_EYE, 1                      ; the sound comes from the eyes and draws its pitch before the throw
.set TK_WIND, 2                     ; starts at the eyes, not 0.1 below
.set TK_SIZE, 24
.section __TEXT,__const
.p2align 3
Lthrows:                            ; gm throw_item, gi potions.rs, interface/wind.rs
.macro THROW i, t, s, off, speed, bits
    .long \i, \t, \s
    .float \off, \speed
    .long \bits
.endm
    THROW I_SNOWBALL, T_SNOWBALL, S_SNOWBALL, 0.0, 1.5, 0
    THROW I_EGG, T_EGG, S_EGG, 0.0, 1.5, 0
    THROW I_BLUEEGG, T_EGG, S_EGG, 0.0, 1.5, 0
    THROW I_BROWNEGG, T_EGG, S_EGG, 0.0, 1.5, 0
    THROW I_PEARL, T_PEARL, S_PEARL, 0.0, 1.5, 0
    THROW I_SPLASH, T_SPLASH, S_SPLASH, -20.0, 0.5, TK_EYE
    THROW I_LINGERING, T_LINGERING, S_LINGERING, -20.0, 0.5, TK_EYE
    THROW I_XPBOTTLE, T_XPBOTTLE, S_XPBOTTLE, -20.0, 0.7, TK_EYE
    THROW I_WIND, T_WIND, S_WIND, 0.0, 1.5, TK_WIND
    THROW I_ICEBALL, T_ICEBALL, S_ICEBALL, 0.0, 1.5, 0
.set NTHROW, 10
; Cooldowns an item has by itself, ticks. ender_pearl 1.0 s: hi cooldowns.rs tests. Horizon reads the other two
; from vanilla's item list, which is not in the pack: 0.5 s and 1.0 s are vanilla's published values, unproven here.
Lcooldowns:
    .long I_PEARL, 20
    .long I_WIND, 10
    .long I_CHORUS, 20
    .long -1
; item -> KD_*
Lkinds_t:
    .long I_BOW, KD_BOW, I_CROSSBOW, KD_CROSSBOW, I_TRIDENT, KD_TRIDENT, I_ROCKET, KD_ROCKET
    .long I_BOTTLE, KD_BOTTLE, I_POTION, KD_POTION, I_EYE, KD_EYE
    .long I_HORN, KD_HORN
    .long I_ROD, KD_ROD
    .long -1
.p2align 3
Lk01f:    .double 0.10000000149011612   ; f64::from(0.1f32)
Lk015f:   .double 0.15000000596046448   ; f64::from(0.15f32)
Lk12f:    .double 1.1999999284744263    ; f64::from(1.1999999f32)
Lpi2:     .double 1.5707963267948966
Lpi:      .double 3.141592653589793
Ltau:     .double 6.283185307179586

.set F_RAD, 0x3c8efa35              ; 0.017453292f
.set F_0_1, 0x3dcccccd
.set F_0_2, 0x3e4ccccd
.set F_0_33, 0x3ea8f5c3
.set F_0_4, 0x3ecccccd
.set F_0_8, 0x3f4ccccd
.set F_1_2, 0x3f99999a
.set F_1_6, 0x3fcccccd
.set F_1_8, 0x3fe66666
.set F_3_15, 0x4049999a
.set F_0_43, 0x3edc28f6
.set F_0_63, 0x3f2147ae
.set F_90, 0x42b40000

; ---------------------------------------------------------------- macros
.macro FLT s, bits
    MOV32 w17, \bits
    fmov \s, w17
.endm
.macro DBL d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm
; w\r = the id at offset \at
.macro ID r, at
    ADR x\r, Lid
    ldr w\r, [x\r, #\at]
.endm
; x\r = one of the pointers in Liu
.macro LDU r, at
    ADR x\r, Liu
    ldr x\r, [x\r, #\at]
.endm

.text
.p2align 2
; ================================================================ setup

; _iu_init(): ids, enchantment values, hooks. Once, after _pack_open, _proj_init, _hostile_init and _vit_init.
FN _iu_init
    ENTER
    ADR x19, Lid
    ADR x20, Lid_items
1:  ldr x0, [x20], #8
    cbz x0, 2f
    bl _item_find
    str w0, [x19], #4
    b 1b
2:  ADR x20, Lid_ents
3:  ldr x0, [x20], #8
    cbz x0, 4f
    bl _ent_find
    str w0, [x19], #4
    b 3b
4:  ADR x20, Lid_snds
5:  ldr x0, [x20], #8
    cbz x0, 6f
    bl _snd_find
    str w0, [x19], #4
    b 5b
6:  ADR x19, Lid
    mov w0, #1
    CSTR x1, "minecraft:arrows"
    bl _tag_find
    str w0, [x19, #G_ARROWS]
    mov w0, #1
    CSTR x1, "minecraft:gaze_disguise_equipment"
    bl _tag_find
    str w0, [x19, #G_GAZE]
    mov w0, #1
    CSTR x1, "minecraft:piglin_safe_armor"
    bl _tag_find
    str w0, [x19, #G_GOLD]
    mov w0, #0
    CSTR x1, "minecraft:convertible_to_mud"
    bl _tag_find
    str w0, [x19, #G_MUD]
    mov w0, #0
    CSTR x1, "minecraft:entities_can_teleport_to"
    bl _tag_find
    str w0, [x19, #G_LANDS]
    mov w0, #0
    CSTR x1, "minecraft:consumable_does_not_teleport_to"
    bl _tag_find
    str w0, [x19, #G_NOLAND]
    mov w0, #2
    CSTR x1, "minecraft:impact_projectiles"
    bl _tag_find
    str w0, [x19, #G_IMPACT]
    CSTR x0, "minecraft:amethyst_block"
    bl _blk_find
    str w0, [x19, #B_AMETHYST]
    CSTR x0, "minecraft:end_portal_frame"
    bl _blk_find
    str w0, [x19, #B_FRAME]
    ldr w0, [x19, #T_EYE]
    tbnz w0, #31, 61f
    ADR x1, Leye_tick
    ADR x2, Leye_hurt
    mov x3, #0
    bl _ent_register
61:
    CSTR x0, "minecraft:potion"
    CSTR x1, "minecraft:water"
    bl _reg_find
    str w0, [x19, #P_WATER]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    str w0, [x19, #D_PLATTACK]
    CSTR x0, "minecraft:weakness"
    bl _eff_find
    str w0, [x19, #X_WEAKNESS]
    CSTR x0, "minecraft:nausea"
    bl _eff_find
    str w0, [x19, #X_NAUSEA]
    ADR x9, _hostile_place
    ADR x10, Lplaced
    str x10, [x9]
    ADR x9, _hostile_cured
    ADR x10, Lcured
    str x10, [x9]
    ADR x0, Lvalnames
    ADR x1, Lval
    bl Lvalues
    ; what each item does
    ADR x21, Lkind
    ADR x20, Lthrows
    mov w22, #1
7:  ldr w9, [x20], #TK_SIZE
    ldr w9, [x19, x9]
    cmp w9, #KINDS
    b.hs 8f
    strb w22, [x21, x9]
8:  add w22, w22, #1
    cmp w22, #NTHROW
    b.ls 7b
    ADR x20, Lkinds_t
9:  ldr w9, [x20], #4
    tbnz w9, #31, 11f
    ldr w10, [x20], #4
    ldr w9, [x19, x9]
    cmp w9, #KINDS
    b.hs 9b
    strb w10, [x21, x9]
    b 9b
11: bl _spear_init
    bl _fish_init
    ; every spawn egg, bucket, spear and bundle by its name
    mov w22, #1
12: CSTR x0, "minecraft:item"
    mov w1, w22
    bl _reg_name
    cbnz x0, 13f
    mov w0, w22                     ; the item registry is a table of its own
    bl Litem_name
    cbz x0, 15f
13: mov x23, x0
    CSTR x1, "_spawn_egg"
    bl Lends
    mov w9, #KD_SPAWN
    cbnz w0, 14f
    mov x0, x23
    CSTR x1, "bucket"
    bl Lends
    mov w9, #KD_BUCKET
    cbnz w0, 14f
    mov x0, x23
    CSTR x1, "_spear"
    bl Lends
    mov w9, #KD_SPEAR
    cbnz w0, 14f
    mov w0, w22
    bl _bdl_is
    mov w9, #KD_BUNDLE
    cbz w0, 16f
14: strb w9, [x21, w22, uxtw]
16: add w22, w22, #1
    cmp w22, #KINDS
    b.lo 12b
15: bl Lset_hooks
    LEAVE

; Litem_name(w0 item) -> cstr or NULL past the last item
Litem_name:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #SEC_ITEMS
    add x1, sp, #24
    bl _pack_sec
    ldr w9, [sp, #16]
    ldr x10, [sp, #24]
    cmp x9, x10, lsr #6             ; IT_SIZE 64
    mov x11, x0
    mov x0, #0
    b.hs 1f
    add x9, x11, x9, lsl #6
    ldr w9, [x9, #IT_NAME]
    str w9, [sp, #16]
    mov w0, #SEC_STRINGS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #16]
    add x0, x0, x9
1:  ldp x29, x30, [sp], #32
    ret

; Lends(cstr, cstr end) -> w0 1 when the text ends with it
Lends:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _strlen
    str x0, [sp, #32]
    ldr x0, [sp, #24]
    bl _strlen
    ldr x9, [sp, #32]
    subs x9, x9, x0
    mov w0, #0
    b.lo 1f
    ldp x0, x1, [sp, #16]
    add x0, x0, x9
    bl _strcmp
    cmp w0, #0
    cset w0, eq
1:  ldp x29, x30, [sp], #48
    ret

; Lvalues(x0 table of file, path with %s; x1 f32 *out): base and per_level_above_first of each, 0 when missing.
; The same as combat.s's.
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

; Llinear(w0 E_* offset, w1 level) -> s0 base + per level * (level - 1), 0 for level 0. Leaf.
Llinear:
    movi d0, #0
    cmp w1, #0
    b.le 1f
    ADR x9, Lval
    add x9, x9, w0, uxtw
    ldp s0, s1, [x9]
    sub w1, w1, #1
    scvtf s2, w1
    fmul s1, s1, s2
    fadd s0, s0, s1
1:  ret

; _iu_enter(PL*, LVL*, VT*, IV*): a world is entered. Nothing is drawn, no cooldown runs.
FN _iu_enter
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    ADR x0, Liu
    mov x1, #U_SIZE
    bl _bzero
    ADR x9, Liu
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    stp x0, x1, [x9, #U_PL]
    stp x2, x3, [x9, #U_VT]
    add x10, x9, #U_SPIN            ; for the pose
    ADR x9, _player_spin
    str x10, [x9]
    ldp x29, x30, [sp], #48
    ret

; ================================================================ small helpers

; Lhand(w0 hand) -> SK*. Leaf, x9-x11.
Lhand:
    LDU 9, U_IV
    add x10, x9, #40*SK_SIZE
    ldr w11, [x9, #IV_SELECTED]
    add x11, x9, x11, lsl #5
    cmp w0, #0
    csel x0, x11, x10, eq
    ret

; Lcreative() -> w0 1 for a creative player. Leaf, x9.
Lcreative:
    LDU 9, U_PL
    ldr w0, [x9, #PL_MODE]
    cmp w0, #GM_CREATIVE
    cset w0, eq
    ret

; Lps(PS* x0): the player as a shooter. The movement is what it moved in the last tick (spear.rs
; known_player_movement), not its velocity. Leaf.
Lps:
    LDU 9, U_PL
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    ldp d3, d4, [x9, #PL_PREV]
    ldr d5, [x9, #PL_PREV+16]
    fsub d3, d0, d3
    fsub d4, d1, d4
    fsub d5, d2, d5
    stp d3, d4, [x0, #PS_VEL]
    str d5, [x0, #PS_VEL+16]
    ldr s3, [x9, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [x0, #PS_EYE]
    str d2, [x0, #PS_EYE+16]
    ldp w10, w11, [x9, #PL_YAW]
    stp w11, w10, [x0, #PS_PITCH]
    MOV32 w10, PLAYER_ID
    ldr w11, [x9, #PL_FLAGS]
    and w11, w11, #PF_GROUND
    stp w10, w11, [x0, #PS_ID]
    ret

; Lfeet(w0 sound, s0 volume, s1 pitch): a sound where the player stands. Leye: at its eyes.
Lfeet:
    movi d4, #0
    b 1f
Leye:
    LDU 9, U_PL
    ldr s4, [x9, #PL_EYE]
    fcvt d4, s4
1:  mov w1, w0
    fmov s3, s0
    LDU 9, U_PL
    ldp d0, d5, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    fadd d5, d5, d4
    fmov s4, s1
    fmov d1, d5
    LDU 0, U_LVL
    tbnz w1, #31, 2f
    b _lvl_sound
2:  ret

; Llevel_float() -> s0 from the level's random
Llevel_float:
    LDU 0, U_LVL
    add x0, x0, #LVL_RNG
    b _lr_float

; Luse_up(x0 SK*, w1 n): n less, unless creative
Luse_up:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl Lcreative
    mov w2, w0
    ldp x0, x1, [sp, #16]
    bl _item_consume
    ldp x29, x30, [sp], #32
    ret

; Lwear(x0 SK*, w1 amount) -> w0 1 when it broke, with the sound of it. ItemStack.hurtAndBreak
Lwear:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _vit_random
    mov x2, x0
    bl Lcreative
    mov w3, w0
    ldp x0, x1, [sp, #16]
    bl _combat_durability
    cbz w0, 1f
    bl Llevel_float
    FLT s1, F_0_4
    fmul s0, s0, s1
    FLT s1, F_0_8
    fadd s1, s0, s1
    fmov s0, s1
    fmov s1, s0
    FLT s0, F_0_8
    ID 0, S_BREAK
    bl Lfeet
    mov w0, #1
1:  ldp x29, x30, [sp], #32
    ret

; ================================================================ components

; Lcomp_edit(SK*, cstr key, fn(NW*, ctx) or 0, ctx): the stack's components without key, then what fn writes.
; Damage and everything else stay. The pieces of the old components go over byte for byte.
Lcomp_edit:
    ENTER 176
    ; [sp] NW, [sp,#32] NI, [sp,#64] NV of the root, [sp,#112] NV
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x0, x1
    bl _strlen
    mov x23, x0
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    ldr w2, [x19, #SK_DAMAGE]
    cbz w2, 1f
    mov x0, sp
    CSTR x1, "minecraft:damage"
    bl _nbtw_int
1:  ldr x9, [x19, #SK_COMP]
    cbz x9, 4f
    add x0, sp, #64
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, 4f
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_iter
2:  add x0, sp, #32
    add x1, sp, #112
    bl _nbtr_next
    cbz w0, 4f
    ldr w9, [sp, #112+NV_KEYLEN]
    cmp w9, w23
    b.ne 3f
    ldr x0, [sp, #112+NV_KEY]
    mov x1, x20
    mov x2, x23
    bl _memcmp
    cbz w0, 2b
3:  ldr x1, [sp, #112+NV_KEY]       ; type byte and key length stand before the key
    sub x1, x1, #3
    ldr x2, [sp, #112+NV_END]
    sub x2, x2, x1
    mov x0, sp
    bl _nbtw_raw
    b 2b
4:  cbz x21, 5f
    mov x0, sp
    mov x1, x22
    blr x21
5:  mov x0, sp
    bl _nbtw_end
    add x0, sp, #64
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    cbz w0, 6f
    mov x0, x19
    add x1, sp, #64
    bl _item_comp_set
6:  mov x0, sp
    bl _nbtw_free
    LEAVE

; Lw_unit(NW*, cstr key): writer for Lcomp_edit: an empty compound of that name
Lw_unit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _nbtw_begin
    ldr x0, [sp, #16]
    bl _nbtw_end
    ldp x29, x30, [sp], #32
    ret

; Lcharged_get(const SK *crossbow, SK out[MAXCHARGED] or 0) -> w0 how many projectiles it holds
Lcharged_get:
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov w21, #0
    ldr x9, [x0, #SK_COMP]
    cbz x9, 9f
    CSTR x1, "minecraft:charged_projectiles"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 9f
    cbz x20, 2f
    add x0, x20, x21, lsl #5
    add x1, sp, #80
    bl _item_nbt_read
    cbz w0, 1b
2:  add w21, w21, #1
    cmp w21, #MAXCHARGED
    b.lo 1b
9:  mov w0, w21
    LEAVE

; ================================================================ cooldowns: hi cooldowns.rs

; Lcd_group(const SK*) -> x0 the group, w1 its ticks: the component minecraft:use_cooldown, else the item's own
Lcd_group:
    ENTER 224
    mov x19, x0
    ldr w20, [x0, #SK_ITEM]         ; without a group the item is one
    mov w21, #0
    ADR x9, Lcooldowns
    ADR x10, Lid
1:  ldr w11, [x9], #8
    tbnz w11, #31, 2f
    ldr w12, [x10, x11]
    cmp w12, w20
    b.ne 1b
    ldr w21, [x9, #-4]
2:  ldr x9, [x19, #SK_COMP]
    cbz x9, 9f
    mov x0, x19
    CSTR x1, "!minecraft:use_cooldown"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 3f
    mov w21, #0
    b 9f
3:  mov x0, x19
    CSTR x1, "minecraft:use_cooldown"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "seconds"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #48
    bl _nbtr_num
    fcvt s0, d0
    fmov s1, #20.0
    fmul s0, s0, s1
    fcvtzs w21, s0
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "cooldown_group"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 9f
    add x0, sp, #48
    add x1, sp, #96
    mov x2, #120
    bl _nbtr_str
    cmp w0, #0
    b.le 9f
    mov w22, w0
    add x0, sp, #96                 ; a group may carry an item's name
    bl _item_find
    cmp w0, #0
    csel w20, w0, w20, gt
    b.gt 9f
    add x0, sp, #96
    mov w1, w22
    bl _rt_hash64
    orr x20, x0, #0x8000000000000000
9:  mov x0, x20
    mov w1, w21
    LEAVE

; _iu_cooldown(const SK*, s0 partial tick) -> s0 what is left of its cooldown, 1 to 0: the HUD's white cover
FN _iu_cooldown
    ADR x9, Liu
    ldr w10, [x9, #U_NCD]
    cbz w10, 1f
    ldr w10, [x0, #SK_COUNT]
    cmp w10, #0
    b.gt 2f
1:  movi d0, #0
    ret
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    bl Lcd_group
    ldr s1, [sp, #16]
    ADR x9, Liu
    ldr w10, [x9, #U_NCD]
    ldr w13, [x9, #U_TICK]
    add x9, x9, #U_CD
    movi d0, #0
3:  cbz w10, 5f
    ldr x11, [x9], #16
    sub w10, w10, #1
    cmp x11, x0
    b.ne 3b
    ldp w11, w12, [x9, #-8]
    sub w11, w12, w11
    scvtf s2, w11                   ; duration
    scvtf s3, w12
    scvtf s4, w13
    fadd s4, s4, s1
    fsub s3, s3, s4
    fdiv s3, s3, s2
    fcmp s3, #0.0
    b.le 5f
    fmov s2, #1.0
    fmin s0, s3, s2
5:  ldp x29, x30, [sp], #32
    ret

; _iu_cooldown_start(const SK*): the item was used: its cooldown begins, if it has one. For chorus fruit the
; _iu_ate starts it.
FN _iu_cooldown_start
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lcd_group
    b 0f
; Lcd_put(x0 group, w1 ticks): what Lcd_group gave begins now
Lcd_put:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
0:  cmp w1, #0
    b.le 9f
    ADR x9, Liu
    ldr w10, [x9, #U_NCD]
    add x11, x9, #U_CD
    mov w12, #0
1:  cmp w12, w10
    b.hs 2f
    ldr x13, [x11]
    cmp x13, x0
    b.eq 3f
    add x11, x11, #16
    add w12, w12, #1
    b 1b
2:  cmp w10, #NCD
    b.hs 9f                         ; 32 at once: vanilla has four items with one
    add w10, w10, #1
    str w10, [x9, #U_NCD]
3:  str x0, [x11]
    ldr w10, [x9, #U_TICK]
    add w12, w10, w1
    stp w10, w12, [x11, #8]
9:  ldp x29, x30, [sp], #16
    ret

; _iu_cooldown_set(const char *group, i32 ticks): what a server says about a group, 0 ends it. An item's name is that
; item, as in Lcd_group.
FN _iu_cooldown_set
    ENTER
    mov x19, x0
    mov w9, #0x3fffffff
    cmp w1, w9
    csel w20, w1, w9, lt
    bl _item_find
    mov w1, w20
    tbz w0, #31, 1f
    mov x0, x19
    bl _strlen
    mov x1, x0
    mov x0, x19
    bl _rt_hash64
    orr x0, x0, #0x8000000000000000
    mov w1, w20
1:  cmp w1, #0
    b.le 2f
    bl Lcd_put
    b 9f
2:  ADR x9, Liu
    ldr w10, [x9, #U_NCD]
    add x11, x9, #U_CD
3:  cbz w10, 9f
    sub w10, w10, #1
    ldr x12, [x11], #16
    cmp x12, x0
    b.ne 3b
    ldr w10, [x9, #U_NCD]           ; the last one takes its place
    sub w10, w10, #1
    str w10, [x9, #U_NCD]
    add x9, x9, #U_CD
    ldr q0, [x9, w10, uxtw #4]
    stur q0, [x11, #-16]
9:  LEAVE
; _iu_cooldowns_clear(): none runs any more: another life, another server
FN _iu_cooldowns_clear
    ADR x9, Liu
    str wzr, [x9, #U_NCD]
    ret

; _iu_cooldown_tick(): the counter goes up, what has run out goes. Leaf. _iu_tick has it in it; on a server
; remote.s calls it.
FN _iu_cooldown_tick
Lcd_tick:
    ADR x9, Liu
    ldr w10, [x9, #U_TICK]
    add w10, w10, #1
    str w10, [x9, #U_TICK]
    ldr w11, [x9, #U_NCD]
    cbz w11, 9f
    add x12, x9, #U_CD
    add x13, x12, w11, uxtw #4      ; end
1:  cmp x12, x13
    b.hs 8f
    ldr w14, [x12, #12]
    cmp w14, w10
    b.gt 2f
    sub x13, x13, #16               ; the last one takes its place
    ldr q0, [x13]
    str q0, [x12]
    sub w11, w11, #1
    b 1b
2:  add x12, x12, #16
    b 1b
8:  str w11, [x9, #U_NCD]
9:  ret

; ================================================================ using

; _iu_start(w0 hand, const HT* or NULL) -> 0 not mine, 1 used: swing, 2 drawing, 3 refused: neither this item's
; other uses nor eating, but the other hand may act. gi use_hand.rs
; w0 bit 1: a guest's packet for the block alone (Item.useOn): spawn eggs, rockets, water bottles and end crystals
FN _iu_start
    ENTER
    lsr w24, w0, #1
    and w20, w0, #1
    mov x21, x1
    ADR x28, Liu
    ldr x0, [x28, #U_VT]
    cbz x0, 8f
    ldr s0, [x0, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    bl _vit_using                   ; the button is still down: nothing starts anew
    mov w9, w0
    mov w0, #2
    cbnz w9, 9f
    ldr w9, [x28, #U_KIND]
    cmp w9, #UK_EYE
    b.eq 9f
    mov w0, w20
    bl Lhand
    mov x19, x0
    ldp w22, w9, [x0]
    cmp w9, #0
    b.le 8f
    movi d0, #0
    bl _iu_cooldown
    fcmp s0, #0.0
    mov w0, #3
    b.gt 9f
    cmp w22, #KINDS
    b.hs 8f
    ADR x9, Lkind
    ldrb w23, [x9, w22, uxtw]
    cbz w23, 7f
    cbz w24, 10f
    cmp w23, #KD_SPAWN
    b.eq 1f
    cmp w23, #KD_ROCKET
    b.eq 1f
    cmp w23, #KD_POTION
    b.ne 8f
10: cmp w23, #NTHROW
    b.hi 1f
    bl Lthrow
    b 9f
1:  sub w10, w23, #KD_BOW
    ADR x9, Luses
    ldr w11, [x9, w10, uxtw #2]
    add x9, x9, w11, sxtw
    blr x9
    b 9f
7:  ldr x0, [x28, #U_LVL]
    mov x1, x19
    mov x2, x21
    bl _ef_use                      ; endfight.s: an end crystal on obsidian or bedrock
    cmp w0, #1
    b.ne 9f
    mov x0, x19
    mov w1, #1
    bl Luse_up
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
    .p2align 2
Luses:
    .long Lu_bow-Luses, Lu_crossbow-Luses, Lu_trident-Luses, Lu_spawnegg-Luses
    .long Lu_rocket-Luses, Lu_bottle-Luses, Lu_potion-Luses, Lu_bucket-Luses
    .long Lu_eye-Luses, Lu_spear-Luses, Lu_bundle-Luses, Lu_horn-Luses
    .long Lu_rod-Luses

; The handlers below: x19 SK* in the hand, w20 hand, x21 HT* or 0, w22 item, w23 its kind, x28 Liu -> w0 as _iu_start

; Lbegin(w1 UK_*) -> w0 2: vitals.s counts the ticks from now on
Lbegin:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    ldr x0, [x28, #U_VT]
    mov w1, w20
    bl _vit_use_start
    cmp w0, #1
    mov w0, #0
    b.ne 1f
    ldr w9, [sp, #16]
    stp w9, w20, [x28, #U_KIND]
    ldr x10, [x28, #U_IV]
    ldr w10, [x10, #IV_SELECTED]
    stp w10, w22, [x28, #U_SLOT]
    str wzr, [x28, #U_PLAYED]
    mov w0, #2
1:  ldp x29, x30, [sp], #32
    ret

; Lu_bundle: 200 ticks, one stack after the other; an empty one too. BundleItem.use: the arm swings
Lu_bundle:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #UK_BUNDLE
    bl Lbegin
    cmp w0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret

; Lu_horn: using_item.rs use_instrument. One that nobody knows ends the click all the same; the arm does not swing
Lu_horn:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _horn_ticks
    cbz w0, 1f
    mov w1, #UK_HORN
    bl Lbegin
    cbz w0, 2f
    mov x0, x19
    ldr x1, [x28, #U_PL]
    ldr x2, [x28, #U_LVL]
    bl _iu_horn
1:  mov w0, #2
2:  ldp x29, x30, [sp], #16
    ret

; _iu_horn(const SK*, PL*, LVL*): if it is a goat horn it calls, and its cooldown begins. Also remote.s
FN _iu_horn
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _horn_play
    cbz w0, 1f
    str w0, [sp, #24]
    ldr x0, [sp, #16]
    bl Lcd_group
    ldr w1, [sp, #24]
    bl Lcd_put
1:  ldp x29, x30, [sp], #32
    ret

; _iu_aims(const SK*) -> w0 0 when it is a bucket or a bottle that finds nothing to use, so that using it does nothing here
; and the other hand has its turn; 1 for every other stack. Only asked, nothing changes. For remote.s.
; use_prediction.rs use_finds_no_target; a boat is asked in vehicle.s, _veh_aims
FN _iu_aims
    ENTER HT_SIZE + 8
    ldr w20, [x0, #SK_ITEM]
    ID 9, I_BOTTLE
    cmp w20, w9
    b.eq 2f
    CSTR x0, "minecraft:item"
    mov w1, w20
    bl _reg_name
    cbz x0, 7f
    mov x22, x0
    CSTR x1, "bucket"
    bl Lends
    cbz w0, 7f
    LDU 9, U_PL                     ; Abilities.mayBuild
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_ADVENTURE
    b.hs 8f
    mov x0, x22
    CSTR x1, "powder_snow_bucket"   ; it only has a use on a block
    bl Lends
    cbnz w0, 8f
    ID 9, I_BUCKET
    cmp w20, w9
    b.eq 2f
    bl Lblock_ahead
    cbnz x0, 7f
    b 8f
2:  mov x0, #0
    mov x1, sp
    bl Lbucket_ray
    cbz x0, 8f
    LDU 9, U_LVL
    ldp w1, w2, [x0, #HT_X]
    ldr w3, [x0, #HT_Z]
    mov x0, x9
    bl _lvl_get
    mov w21, w0
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]        ; the ray meets sources only
    ID 10, I_BOTTLE
    cmp w20, w10
    b.eq 3f
    cbnz w9, 7f
    ldrh w19, [x0, #ST_BLOCK]
    CSTR x0, "minecraft:powder_snow"
    bl _blk_find
    cmp w0, w19
    b.eq 7f
    b 8f
3:  cmp w9, #1
    b.ne 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lu_rod: casts, or reels in (fishing.s). Without fishing.s nothing happens
Lu_rod:
    ldr x0, [x28, #U_PL]
    ldr x1, [x28, #U_LVL]
    mov x2, x19
    mov w3, w20
    ldr x4, [x28, #U_VT]
    b _fish_use

; Lu_spear: the spear comes down for as long as the button is
Lu_spear:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #UK_SPEAR
    bl Lbegin
    cbz w0, 1f
    add x0, x28, #U_SPEAR
    mov x1, x28
    mov w2, w20
    bl _spear_use
    mov w0, #2
1:  ldp x29, x30, [sp], #16
    ret

; _iu_jab() -> w0 0 the main hand holds no spear, 1 it jabbed: swing, 2 nothing at all happens: the attack has not
; gathered its strength, or the hands are busy. The left button went down, before anything else is asked. Minecraft.startAttack
FN _iu_jab
    ADR x0, Liu
    ldr x9, [x0, #U_PL]
    cbz x9, 8f
    ldr x9, [x0, #U_VT]
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    ldr w10, [x9, #VT_USETICKS]
    cbz w10, _iu_jab_now
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _iu_spear
    lsl w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
_iu_jab_now:
    b _spear_jab
8:  mov w0, #0
    ret

; _iu_spear() -> w0 1 while the main hand holds a spear: the left button breaks nothing then. Minecraft.continueAttack
FN _iu_spear
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Liu
    ldr x0, [x9, #U_IV]
    cbz x0, 1f
    ldr w10, [x0, #IV_SELECTED]
    add x0, x0, w10, uxtw #4        ; 32 bytes each
    add x0, x0, w10, uxtw #4
    bl _spear_of
    cmp x0, #0
    cset w0, ne
1:  ldp x29, x30, [sp], #16
    ret

; Lthrow_sound(x24 throw): volume 0.5, pitch 0.4 / (random * 0.4 + 0.8)
Lthrow_sound:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Llevel_float
    FLT s2, F_0_4
    fmul s0, s0, s2
    FLT s1, F_0_8
    fadd s0, s0, s1
    fdiv s1, s2, s0
    fmov s0, #0.5
    ADR x9, Lid
    ldp w10, w11, [x24, #8]
    ldr w0, [x9, x10]
    ldr w11, [x24, #20]
    tbz w11, #0, 1f
    bl Leye
    b 2f
1:  bl Lfeet
2:  ldp x29, x30, [sp], #16
    ret

; One of Lthrows flies
Lthrow:
    ENTER PS_SIZE
    sub w9, w23, #1
    mov w10, #TK_SIZE
    ADR x24, Lthrows
    umaddl x24, w9, w10, x24
    ldr w25, [x24, #20]
    mov x0, sp
    bl Lps
    tbz w25, #0, 1f
    bl Lthrow_sound
1:  ADR x9, Lid
    ldr w10, [x24, #4]
    ldr w1, [x9, x10]
    ldr x0, [x28, #U_LVL]
    tbnz w25, #1, 2f
    mov x2, sp
    ldp s0, s1, [x24, #12]
    fmov s2, #1.0
    bl _proj_throw
    mov x26, x0
    b 3f
2:  ldr w2, [sp, #PS_ID]
    ldp d0, d1, [sp, #PS_EYE]
    ldr d2, [sp, #PS_EYE+16]
    bl _proj_new
    mov x26, x0
    cbz x0, 3f
    mov x1, sp
    ldp s0, s1, [x24, #12]
    fmov s2, #1.0
    bl _proj_shoot_from
3:  cbz x26, 4f
    mov x0, x26
    mov x1, x19
    mov w2, #0
    bl _proj_set_item
4:  tbnz w25, #0, 5f
    bl Lthrow_sound
5:  mov x0, x19
    bl _iu_cooldown_start
    mov x0, x19
    mov w1, #1
    bl Luse_up
    mov w0, #1
    LEAVE

; ---------------------------------------------------------------- ammunition: gi crossbow.rs projectile_slot

; Lis_arrow(x0 SK*) -> w0 1 for one of #arrows that is there
Lis_arrow:
    ldp w1, w9, [x0]
    cmp w9, #0
    b.gt 1f
    mov w0, #0
    ret
1:  ID 0, G_ARROWS
    b _tag_has

; Lammo(w0 1 crossbow: rockets in a hand too, SK *spare) -> x0 the stack to shoot from, or 0. The off hand, the main
; hand, then the first arrows in the inventory. A creative player without any gets a plain arrow, in spare.
Lammo:
    ENTER
    mov w19, w0
    mov x20, x1
    mov w21, #1
1:  mov w0, w21
    bl Lhand
    mov x22, x0
    bl Lis_arrow
    cbnz w0, 8f
    cbz w19, 2f
    ldp w9, w10, [x22]
    ID 11, I_ROCKET
    cmp w9, w11
    ccmp w10, #0, #4, eq
    b.gt 8f
2:  subs w21, w21, #1
    b.eq 1b
    LDU 22, U_IV
    mov w21, #IV_N
3:  mov x0, x22
    bl Lis_arrow
    cbnz w0, 8f
    add x22, x22, #SK_SIZE
    subs w21, w21, #1
    b.ne 3b
    mov x22, #0
    bl Lcreative
    cbz w0, 8f
    mov x22, x20
    ID 1, I_ARROW
    mov w9, #1
    stp w1, w9, [x20]
    stp xzr, xzr, [x20, #8]
    str xzr, [x20, #24]
8:  mov x0, x22
    LEAVE

; What the weapon's enchantments do to its shots
.set EL_POWER, 0
.set EL_PUNCH, 4
.set EL_FLAME, 8
.set EL_PIERCE, 12
.set EL_COUNT, 16                   ; i32 projectiles
.set EL_SPREAD, 20                  ; f32 degrees
.set EL_INFINITY, 24
.set EL_SIZE, 32

; Lenchants(const SK *weapon, EL*)
Lenchants:
    ENTER
    mov x19, x0
    mov x20, x1
    stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
    mov w9, #1
    str w9, [x20, #EL_COUNT]
    ldr x9, [x19, #SK_COMP]
    cbz x9, 9f
.macro LEVEL name, at
    mov x0, x19
    CSTR x1, "minecraft:\name"
    bl _item_ench_level
    str w0, [x20, #\at]
.endm
    LEVEL power, EL_POWER
    LEVEL punch, EL_PUNCH
    LEVEL flame, EL_FLAME
    LEVEL piercing, EL_PIERCE
    LEVEL infinity, EL_INFINITY
    mov x0, x19
    CSTR x1, "minecraft:multishot"
    bl _item_ench_level
    mov w21, w0
    mov w1, w0
    mov w0, #E_COUNT
    bl Llinear
    fmov s1, #1.0
    fadd s0, s1, s0
    fcvtzs w9, s0
    str w9, [x20, #EL_COUNT]
    mov w0, #E_SPREAD
    mov w1, w21
    bl Llinear
    movi d1, #0
    fmaxnm s0, s0, s1
    str s0, [x20, #EL_SPREAD]
9:  LEAVE

; Lammo_use(const EL*, const SK *ammo) -> w0 how many the first projectile takes: 1, or 0 for a creative player and
; for plain arrows with Infinity. enchantment/infinity.json
Lammo_use:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl Lcreative
    mov w9, w0
    mov w0, #0
    cbnz w9, 1f
    ldp x10, x11, [sp, #16]
    mov w0, #1
    ldr w10, [x10, #EL_INFINITY]
    cbz w10, 1f
    ldr w11, [x11, #SK_ITEM]
    ID 12, I_ARROW
    cmp w11, w12
    cset w0, ne
1:  ldp x29, x30, [sp], #32
    ret

; Lfan(w0 count, s0 spread) -> s0 step, s1 offset of the first. ProjectileWeaponItem.shoot. Leaf.
Lfan:
    movi d2, #0
    sub w9, w0, #1
    cmp w9, #0
    b.le 1f
    fadd s2, s0, s0                 ; 2 * spread / (count - 1)
    scvtf s3, w9
    fdiv s2, s2, s3
1:  and w9, w9, #1
    cmp w0, #0
    csel w9, w9, wzr, gt
    scvtf s1, w9
    fmul s1, s1, s2
    fmov s3, #2.0
    fdiv s1, s1, s3
    fmov s0, s2
    ret

; Langle(w0 index, s0 step, s1 offset, s2 direction 1 or -1) -> s0. Leaf.
Langle:
    add w9, w0, #1
    lsr w9, w9, #1
    scvtf s3, w9
    fmul s3, s2, s3
    fmul s3, s3, s0
    fadd s0, s1, s3
    ret

; Larrow_from(EN *arrow, const SK *ammo, const EL*, w3 critical, w4 PK_*): what the arrow does when it hits
Larrow_from:
    ENTER
    cbz x0, 9f
    ldr w9, [x19, #SK_ITEM]         ; the weapon of whoever calls: killed_by_arrow asks for it
    strh w9, [x0, #PJ_WEAPON]
    mov x19, x0
    mov x20, x1
    mov w5, w3
    mov w6, w4
    ldp w1, w3, [x2, #EL_POWER]
    ldp w9, w4, [x2, #EL_FLAME]
    mov w2, w3
    mov w3, w9
    bl _proj_set_arrow
    ldr x9, [x20, #SK_COMP]         ; a potion on it
    cmp x9, #0
    cset w2, ne
    ldr w9, [x20, #SK_ITEM]
    ID 10, I_SPECTRAL
    cmp w9, w10
    csel w2, wzr, w2, eq
    mov x0, x19
    mov x1, x20
    bl _proj_set_item
9:  LEAVE

; Larrow_type(x0 const SK *ammo) -> w1 entity type. Leaf.
Larrow_type:
    ldr w9, [x0, #SK_ITEM]
    ID 10, I_SPECTRAL
    ID 1, T_ARROW
    ID 11, T_SPECTRAL
    cmp w9, w10
    csel w1, w11, w1, eq
    ret

; ---------------------------------------------------------------- bow: gi use_hand.rs release_bow
Lu_bow:
    ENTER SK_SIZE
    mov w0, #0
    mov x1, sp
    bl Lammo
    mov w9, #3
    cbz x0, 9f                      ; FAIL: the other hand may act
    mov w1, #UK_BOW
    bl Lbegin
    mov w9, w0
9:  mov w0, w9
    LEAVE

; Lrelease_bow(x19 SK *bow, w0 ticks)
Lrelease_bow:
    ENTER PS_SIZE + SK_SIZE + EL_SIZE
.set RB_SPARE, PS_SIZE
.set RB_EL, PS_SIZE + SK_SIZE
    bl _combat_bow_power
    FLT s1, F_0_1
    fcmp s0, s1
    b.mi 9f
    fmov s8, s0
    mov w0, #0
    add x1, sp, #RB_SPARE
    bl Lammo
    cbz x0, 9f
    mov x20, x0
    mov x0, x19                     ; all of it now: the bow may break on the way
    add x1, sp, #RB_EL
    bl Lenchants
    add x0, sp, #RB_EL
    mov x1, x20
    bl Lammo_use
    mov w21, w0
    mov x0, sp
    bl Lps
    ldr s15, [sp, #PS_YAW]
    ldr w22, [sp, #RB_EL+EL_COUNT]
    mov w0, w22
    ldr s0, [sp, #RB_EL+EL_SPREAD]
    bl Lfan
    fmov s9, s0
    fmov s10, s1
    fmov s11, #1.0
    fmov s0, #3.0
    fmul s12, s8, s0                ; speed
    mov w23, #0
1:  cmp w23, w22
    b.ge 3f
    mov w0, w23
    fmov s0, s9
    fmov s1, s10
    fmov s2, s11
    bl Langle
    fneg s11, s11
    fadd s0, s15, s0
    str s0, [sp, #PS_YAW]
    mov x0, x20
    bl Larrow_type
    LDU 0, U_LVL
    mov x2, sp
    movi d0, #0
    fmov s1, s12
    fmov s2, #1.0
    bl _proj_throw
    mov x1, x20
    add x2, sp, #RB_EL
    fmov s0, #1.0
    fcmp s8, s0
    cset w3, ge
    mov w4, #PK_CREATIVE            ; only the first one that took an arrow can be picked up
    mov w9, #PK_YES
    cmp w21, #0
    csel w4, w9, w4, gt
    mov w9, #PK_CREATIVE
    cmp w23, #0
    csel w4, w4, w9, eq
    bl Larrow_from
    mov x0, x19
    mov w1, #1
    bl Lwear
    cbnz w0, 3f                     ; a broken bow shoots no more
    add w23, w23, #1
    b 1b
3:  bl Llevel_float                 ; 1 / (random * 0.4 + 1.2) + power * 0.5
    FLT s1, F_0_4
    fmul s0, s0, s1
    FLT s1, F_1_2
    fadd s0, s0, s1
    fmov s1, #1.0
    fdiv s1, s1, s0
    fmov s0, #0.5
    fmul s0, s8, s0
    fadd s1, s1, s0
    fmov s0, #1.0
    ID 0, S_ARROW
    bl Lfeet
    cbz w21, 9f
    mov x0, x20
    mov w1, w21
    mov w2, #0
    bl _item_consume
9:  LEAVE

; ---------------------------------------------------------------- crossbow: gi crossbow.rs
Lu_crossbow:
    ENTER SK_SIZE
    mov x0, x19
    mov x1, #0
    bl Lcharged_get
    cbz w0, 1f
    bl Lshoot_crossbow
    mov w0, #1
    LEAVE
1:  mov w0, #1
    mov x1, sp
    bl Lammo
    mov w9, #3                      ; nothing to load: Horizon returns "handled", vanilla FAIL
    cbz x0, 9f
    mov x0, x19
    bl Lcharge_ticks
    str w0, [x28, #U_CHARGE]
    mov w1, #UK_CROSSBOW
    bl Lbegin
    mov w9, w0
9:  mov w0, w9
    LEAVE

; Lcharge_ticks(const SK*) -> w0 ticks to load it: floor(max(0, 1.25 + Quick Charge) * 20), w1 the level
Lcharge_ticks:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w9, #0
    ldr x10, [x0, #SK_COMP]
    cbz x10, 1f
    CSTR x1, "minecraft:quick_charge"
    bl _item_ench_level
    mov w9, w0
1:  str w9, [sp, #16]
    mov w0, #E_QUICK
    mov w1, w9
    bl Llinear
    fmov s1, #1.25
    fadd s0, s1, s0
    movi d1, #0
    fmaxnm s0, s0, s1
    fmov s1, #20.0
    fmul s0, s0, s1
    fcvtms w0, s0
    ldr w1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lw_charged(NW*, ctx {SK *first, SK *others, u64 how many}): the list of what the crossbow holds
Lw_charged:
    ENTER
    mov x19, x0
    ldp x20, x21, [x1]
    ldr x22, [x1, #16]
    CSTR x1, "minecraft:charged_projectiles"
    mov w2, #TAG_COMPOUND
    mov w3, w22
    bl _nbtw_list
1:  mov x0, x19
    mov x1, #0
    mov x2, x20
    bl _item_nbt_write
    mov x20, x21
    subs w22, w22, #1
    b.ne 1b
    LEAVE

; Lcross_tick(x19 SK *crossbow, w0 ticks it was held before this one): its sounds, and it loads when it is full
Lcross_tick:
    ENTER 144
    ; [sp] SK the first, [sp,#32] SK the others, [sp,#64] SK spare, [sp,#96] EL... reused for the writer's ctx
    ADR x28, Liu
    mov w20, w0
    mov x0, x19
    bl Lcharge_ticks
    str w0, [x28, #U_CHARGE]
    mov w21, w1                     ; Quick Charge
    scvtf s8, w20
    scvtf s0, w0
    fdiv s8, s8, s0                 ; how far
    ldr w22, [x28, #U_PLAYED]
    FLT s0, F_0_2
    fcmp s8, s0
    csel w22, wzr, w22, mi
    b.lt 1f                         ; and for no number at all
    tbnz w22, #0, 1f
    orr w22, w22, #1
    ADR x9, Lid
    ldr w0, [x9, #S_CBSTART]
    cbz w21, 11f
    mov w10, #3
    cmp w21, w10
    csel w10, w21, w10, lo
    sub w10, w10, #1
    add x9, x9, #S_CBQUICK
    ldr w0, [x9, w10, uxtw #2]
11: fmov s0, #0.5
    fmov s1, #1.0
    bl Lfeet
1:  fmov s0, #0.5
    fcmp s8, s0
    b.lt 2f
    tbnz w22, #1, 2f
    orr w22, w22, #2
    cbnz w21, 2f                    ; Quick Charge has no middle sound
    ID 0, S_CBMID
    fmov s1, #1.0
    bl Lfeet
2:  str w22, [x28, #U_PLAYED]
    fmov s0, #1.0
    fcmp s8, s0
    b.lt 9f
    mov x0, x19
    mov x1, #0
    bl Lcharged_get
    cbnz w0, 9f
    ; load: one from the ammunition, Multishot copies the rest
    mov w0, #1
    add x1, sp, #64
    bl Lammo
    cbz x0, 9f
    mov x23, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    mov x0, x19
    add x1, sp, #96
    bl Lenchants
    ldr w24, [sp, #96+EL_COUNT]
    cmp w24, #MAXCHARGED
    mov w9, #MAXCHARGED
    csel w24, w24, w9, lt
    cmp w24, #0
    b.le 9f
    add x0, sp, #96
    mov x1, x23
    bl Lammo_use
    mov w25, w0
    mov x0, sp
    mov x1, x23
    bl _item_copy
    add x0, sp, #32
    mov x1, x23
    bl _item_copy
    mov w9, #1
    str w9, [sp, #SK_COUNT]
    str w9, [sp, #32+SK_COUNT]
    add x0, sp, #32                 ; copies that were never used up: nobody else may take them
    CSTR x1, "minecraft:intangible_projectile"
    ADR x2, Lw_unit
    mov x3, x1
    bl Lcomp_edit
    cbz w25, 3f
    mov x0, x23
    mov w1, w25
    mov w2, #0
    bl _item_consume
3:  mov x9, sp
    add x10, sp, #32
    cmp w25, #0
    csel x9, x9, x10, gt
    stp x9, x10, [sp, #96]
    str x24, [sp, #112]
    mov x0, x19
    CSTR x1, "minecraft:charged_projectiles"
    ADR x2, Lw_charged
    add x3, sp, #96
    bl Lcomp_edit
    mov x0, sp
    bl _item_clear
    add x0, sp, #32
    bl _item_clear
    bl Llevel_float                 ; 1 / (random * 0.5 + 1) + 0.2
    fmov s1, #0.5
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    fdiv s1, s1, s0
    FLT s0, F_0_2
    fadd s1, s1, s0
    fmov s0, #1.0
    ID 0, S_CBEND
    bl Lfeet
9:  LEAVE

; Lview(double out[3], s0 pitch, s1 yaw): hw view_direction.rs view_vector
Lview:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    stp d10, d11, [sp, #32]
    str x0, [sp, #48]
    FLT s2, F_RAD
    fmul s8, s0, s2
    fneg s1, s1
    fmul s9, s1, s2
    fcvt d8, s8
    fcvt d9, s9
    fmov d0, d9
    bl _jm_cos
    fmov s10, s0
    fmov d0, d9
    bl _jm_sin
    fmov s11, s0
    fmov d0, d8
    bl _jm_cos
    fmul s11, s11, s0
    fmul s10, s10, s0
    fmov d0, d8
    bl _jm_sin
    fneg s0, s0
    fcvt d1, s11
    fcvt d0, s0
    fcvt d2, s10
    ldr x0, [sp, #48]
    stp d1, d0, [x0]
    str d2, [x0, #16]
    ldp d8, d9, [sp, #16]
    ldp d10, d11, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

; _iu_shot_dir(double out[3], s0 yaw, s1 pitch, s2 angle): the view turned around the view's own up vector:
; crossbow.rs shot_direction with JOML's float quaternion. The sine is the C library's double.
FN _iu_shot_dir
    ENTER 64
    mov x19, x0
    fmov s8, s0
    fmov s9, s1
    fmov s10, s2
    mov x0, sp
    fmov s0, s9
    fmov s1, s8
    bl Lview
    FLT s0, F_90
    fsub s0, s9, s0
    fmov s1, s8
    add x0, sp, #32
    bl Lview
    FLT s0, F_RAD
    fmul s0, s10, s0
    fcvt d0, s0
    fmov d1, #0.5
    fmul d11, d0, d1                ; half the angle
    fmov d0, d11
    bl _sin
    fmov d12, d0
    fmul d1, d0, d0
    fmov d2, #1.0
    fsub d1, d2, d1
    fsqrt d13, d1
    DBL d0, Lpi2
    fadd d0, d11, d0
    DBL d1, Ltau
    bl _fmod
    fcmp d0, #0.0
    b.pl 1f
    DBL d1, Ltau
    fadd d0, d0, d1
1:  DBL d1, Lpi
    fcmp d0, d1
    fneg d2, d13
    fcsel d13, d2, d13, ge
    ldp d0, d1, [sp, #32]
    ldr d2, [sp, #48]
    fmul d0, d0, d12
    fmul d1, d1, d12
    fmul d2, d2, d12
    fcvt s0, d0                     ; the quaternion
    fcvt s1, d1
    fcvt s2, d2
    fcvt s3, d13
    fmul s16, s0, s0                ; xx yy zz ww
    fmul s17, s1, s1
    fmul s18, s2, s2
    fmul s19, s3, s3
    fmul s20, s0, s1                ; xy xz yz
    fmul s21, s0, s2
    fmul s22, s1, s2
    fmul s23, s0, s3                ; xw zw yw
    fmul s24, s2, s3
    fmul s25, s1, s3
    fadd s4, s16, s17
    fadd s4, s4, s18
    fadd s4, s4, s19
    fmov s5, #1.0
    fdiv s4, s5, s4                 ; k
    ldp d5, d6, [sp]
    ldr d7, [sp, #16]
    fcvt s5, d5
    fcvt s6, d6
    fcvt s7, d7
    fmov s31, #2.0
    ; x: (xx - yy - zz + ww) k x + (2 (xy - zw) k y + 2 (xz + yw) k z)
    fsub s26, s16, s17
    fsub s26, s26, s18
    fadd s26, s26, s19
    fmul s26, s26, s4
    fmul s26, s26, s5
    fsub s27, s20, s24
    fmul s27, s31, s27
    fmul s27, s27, s4
    fmul s27, s27, s6
    fadd s28, s21, s25
    fmul s28, s31, s28
    fmul s28, s28, s4
    fmul s28, s28, s7
    fadd s27, s27, s28
    fadd s29, s26, s27
    fcvt d29, s29
    str d29, [x19]
    ; y: 2 (xy + zw) k x + ((yy - xx - zz + ww) k y + 2 (yz - xw) k z)
    fadd s26, s20, s24
    fmul s26, s31, s26
    fmul s26, s26, s4
    fmul s26, s26, s5
    fsub s27, s17, s16
    fsub s27, s27, s18
    fadd s27, s27, s19
    fmul s27, s27, s4
    fmul s27, s27, s6
    fsub s28, s22, s23
    fmul s28, s31, s28
    fmul s28, s28, s4
    fmul s28, s28, s7
    fadd s27, s27, s28
    fadd s29, s26, s27
    fcvt d29, s29
    str d29, [x19, #8]
    ; z: 2 (xz - yw) k x + (2 (yz + xw) k y + (zz - xx - yy + ww) k z)
    fsub s26, s21, s25
    fmul s26, s31, s26
    fmul s26, s26, s4
    fmul s26, s26, s5
    fadd s27, s22, s23
    fmul s27, s31, s27
    fmul s27, s27, s4
    fmul s27, s27, s6
    fsub s28, s18, s16
    fsub s28, s28, s17
    fadd s28, s28, s19
    fmul s28, s28, s4
    fmul s28, s28, s7
    fadd s27, s27, s28
    fadd s29, s26, s27
    fcvt d29, s29
    str d29, [x19, #16]
    LEAVE

; Lfireworks(const SK*) -> w0 flight duration, w1 stars: minecraft:fireworks. A plain rocket has 1 and none.
Lfireworks:
    ENTER 96
    mov w19, #1
    mov w20, #0
    ldr x9, [x0, #SK_COMP]
    cbz x9, 9f
    CSTR x1, "minecraft:fireworks"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    mov w19, #0
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "flight_duration"
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #48
    bl _nbtr_int
    and w19, w0, #255
1:  add x0, sp, #48
    mov x1, sp
    CSTR x2, "explosions"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    ldr w20, [sp, #48+NV_COUNT]
9:  mov w0, w19
    mov w1, w20
    LEAVE

; Lshoot_crossbow(x19 SK*): performShooting: every charged projectile leaves, fanned around the view
.set SC_PS, 0
.set SC_EL, SC_PS + PS_SIZE
.set SC_DIR, SC_EL + EL_SIZE
.set SC_CH, SC_DIR + 32
.set SC_SIZE, SC_CH + MAXCHARGED*SK_SIZE
Lshoot_crossbow:
    ENTER SC_SIZE
    add x0, sp, #SC_CH
    mov x1, #MAXCHARGED*SK_SIZE
    bl _bzero
    mov x0, x19
    add x1, sp, #SC_CH
    bl Lcharged_get
    mov w22, w0
    mov x0, x19
    CSTR x1, "minecraft:charged_projectiles"
    mov x2, #0
    mov x3, #0
    bl Lcomp_edit
    mov x0, x19
    add x1, sp, #SC_EL
    bl Lenchants
    mov x0, sp
    bl Lps
    ; one rocket among them slows them all
    FLT s8, F_3_15
    FLT s1, F_1_6
    ID 10, I_ROCKET
    add x11, sp, #SC_CH
    mov w12, w22
1:  cbz w12, 2f
    ldr w9, [x11], #SK_SIZE
    sub w12, w12, #1
    cmp w9, w10
    fcsel s8, s1, s8, eq
    b 1b
2:  mov w0, w22
    ldr s0, [sp, #SC_EL+EL_SPREAD]
    bl Lfan
    fmov s9, s0
    fmov s10, s1
    fmov s11, #1.0
    mov w23, #0
    add x24, sp, #SC_CH
3:  cmp w23, w22
    b.ge 8f
    mov w0, w23
    fmov s0, s9
    fmov s1, s10
    fmov s2, s11
    bl Langle
    fneg s11, s11
    fmov s2, s0
    ldp s1, s0, [sp, #PS_PITCH]
    add x0, sp, #SC_DIR
    bl _iu_shot_dir
    ldr w9, [x24, #SK_ITEM]
    ID 10, I_ROCKET
    cmp w9, w10
    cset w25, eq
    ; it starts just below the eyes
    ldp d0, d1, [sp, #PS_EYE]
    ldr d2, [sp, #PS_EYE+16]
    DBL d3, Lk01f
    DBL d4, Lk015f
    cmp w25, #0
    fcsel d3, d4, d3, ne
    fsub d1, d1, d3
    mov x0, x24
    bl Larrow_type
    ID 9, T_ROCKET
    cmp w25, #0
    csel w1, w9, w1, ne
    MOV32 w2, PLAYER_ID
    LDU 0, U_LVL
    bl _proj_new
    mov x26, x0
    cbz x0, 5f
    cbz w25, 4f
    mov x0, x24
    bl Lfireworks
    mov w2, w1
    mov w1, w0
    mov w3, #0
    mov x0, x26
    bl _proj_rocket
    ldr w9, [x26, #PJ_FLAGS]
    orr w9, w9, #PJF_ANGLED
    str w9, [x26, #PJ_FLAGS]
    mov x0, x26
    mov x1, x24
    mov w2, #0
    bl _proj_set_item
4:  mov x0, x26
    ldp d0, d1, [sp, #SC_DIR]
    ldr d2, [sp, #SC_DIR+16]
    fmov s3, s8
    fmov s4, #1.0
    bl _proj_shoot
    cbnz w25, 5f
    mov w4, #PK_YES
    ldr x9, [x24, #SK_COMP]
    cbz x9, 41f
    mov x0, x24
    CSTR x1, "minecraft:intangible_projectile"
    sub sp, sp, #NV_SIZE
    mov x2, sp
    bl _item_comp_get
    add sp, sp, #NV_SIZE
    cmp w0, #0
    mov w9, #PK_CREATIVE
    mov w4, #PK_YES
    csel w4, w9, w4, ne
41: str w4, [sp, #SC_DIR]
    ; the marker has done its work: the arrow's own stack is without it
    cmp w4, #PK_CREATIVE
    b.ne 42f
    mov x0, x24
    CSTR x1, "minecraft:intangible_projectile"
    mov x2, #0
    mov x3, #0
    bl Lcomp_edit
42: ldr w4, [sp, #SC_DIR]
    mov x0, x26
    mov x1, x24
    add x2, sp, #SC_EL
    mov w3, #1
    bl Larrow_from
5:  ; the first at pitch 1, the others higher and lower by turns
    fmov s1, #1.0
    cbz w23, 6f
    bl _vit_random
    bl _lr_float
    fmov s1, #0.5
    fmul s0, s0, s1
    FLT s1, F_1_8
    fadd s0, s0, s1
    fmov s1, #1.0
    fdiv s1, s1, s0
    FLT s2, F_0_63
    FLT s3, F_0_43
    tst w23, #1
    fcsel s2, s2, s3, ne
    fadd s1, s1, s2
6:  fmov s0, #1.0
    ID 0, S_CBSHOOT
    bl Lfeet
    mov w9, #3
    mov w1, #1
    cmp w25, #0
    csel w1, w9, w1, ne
    mov x0, x19
    bl Lwear
    cbnz w0, 8f
    add w23, w23, #1
    add x24, x24, #SK_SIZE
    b 3b
8:  mov x0, x19                     ; unless the volley broke it
    bl _item_empty
    cbnz w0, 81f
    mov w0, #TR_SHOT_CROSSBOW
    mov x1, x19
    bl _adv_item
81: add x24, sp, #SC_CH
9:  cbz w22, 10f
    mov x0, x24
    bl _item_clear
    add x24, x24, #SK_SIZE
    sub w22, w22, #1
    b 9b
10: LEAVE

; ---------------------------------------------------------------- trident: gi trident.rs

; Lspin_strength(const SK*) -> s0 Riptide's push, w0 its level
Lspin_strength:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w9, #0
    ldr x10, [x0, #SK_COMP]
    cbz x10, 1f
    CSTR x1, "minecraft:riptide"
    bl _item_ench_level
    mov w9, w0
1:  str w9, [sp, #16]
    mov w0, #E_SPIN
    mov w1, w9
    bl Llinear
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lnearly_broken(const SK*) -> w0 1: one more use would break it. trident_next_damage_will_break
Lnearly_broken:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _item_damageable
    cbz w0, 1f
    ldr x0, [sp, #16]
    bl _item_maxdmg
    ldr x9, [sp, #16]
    ldr w9, [x9, #SK_DAMAGE]
    sub w0, w0, #1
    cmp w9, w0
    cset w0, ge
1:  ldp x29, x30, [sp], #32
    ret

; Lwet() -> w0 1: the player touches water or stands in the rain. As _ent_in_rain: no biomes.
Lwet:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDU 9, U_PL
    ldr w10, [x9, #PL_FLAGS]
    mov w0, #1
    tst w10, #PF_INWATER
    b.ne 1f
    mov w0, #0
    LDU 11, U_LVL
    ldr s0, [x11, #LVL_RAIN]
    FLT s1, F_0_2
    fcmp s0, s1
    b.le 1f
    ldr d0, [x9, #PL_POS]
    ldr d1, [x9, #PL_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    mov x0, x11
    bl _lvl_height
    LDU 9, U_PL
    ldr d0, [x9, #PL_POS+8]
    PLHEIGHT s1, x9
    fcvt d1, s1
    fadd d0, d0, d1
    fcvtms w9, d0
    cmp w9, w0
    cset w0, ge
1:  ldp x29, x30, [sp], #16
    ret

; Ltrident_may(x19 SK*) -> w0 1: it is whole enough, and wet enough for Riptide
Ltrident_may:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl Lnearly_broken
    eor w0, w0, #1
    cbz w0, 1f
    mov x0, x19
    bl Lspin_strength
    fcmp s0, #0.0
    mov w0, #1
    b.le 1f
    bl Lwet
1:  ldp x29, x30, [sp], #16
    ret

Lu_trident:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Ltrident_may
    mov w9, w0
    mov w0, #3
    cbz w9, 1f
    mov w1, #UK_TRIDENT
    bl Lbegin
1:  ldp x29, x30, [sp], #16
    ret

; _iu_riptide_push(double out[3], s0 pitch, s1 yaw, s2 strength): hw view_direction.rs riptide_push
FN _iu_riptide_push
    ENTER
    mov x19, x0
    fmov s8, s2
    FLT s2, F_RAD
    fmul s0, s0, s2
    fmul s1, s1, s2
    fcvt d9, s0                     ; pitch
    fcvt d10, s1                    ; yaw
    fmov d0, d9
    bl _jm_cos
    fmov s11, s0
    fmov d0, d10
    bl _jm_sin
    fneg s0, s0
    fmul s12, s0, s11               ; x
    fmov d0, d9
    bl _jm_sin
    fneg s13, s0                    ; y
    fmov d0, d10
    bl _jm_cos
    fmul s14, s0, s11               ; z
    fmul s0, s12, s12
    fmul s1, s13, s13
    fadd s0, s0, s1
    fmul s1, s14, s14
    fadd s0, s0, s1
    fsqrt s0, s0
    fdiv s0, s8, s0
    fmul s1, s12, s0
    fmul s2, s13, s0
    fmul s3, s14, s0
    fcvt d1, s1
    fcvt d2, s2
    fcvt d3, s3
    stp d1, d2, [x19]
    str d3, [x19, #16]
    LEAVE

; Lrelease_trident(x19 SK*, w0 ticks): it flies, or takes the player along
Lrelease_trident:
    ENTER PS_SIZE + SK_SIZE
    cmp w0, #10
    b.lt 9f
    ADR x28, Liu
    bl Ltrident_may
    cbz w0, 9f
    mov x0, x19
    bl Lspin_strength
    fmov s8, s0
    mov w20, w0
    ID 21, S_TRTHROW
    cbz w20, 1f                     ; Riptide's own sounds, the third for every level above
    mov w9, #3
    cmp w20, w9
    csel w9, w20, w9, lo
    sub w9, w9, #1
    ADR x10, Lid
    add x10, x10, #S_RIPTIDE
    ldr w21, [x10, w9, uxtw #2]
1:  mov x0, x19                     ; Ltrident_may: this cannot break it
    mov w1, #1
    bl Lwear
    fcmp s8, #0.0
    b.le 5f
    ; Riptide
    mov x0, sp
    LDU 23, U_PL
    ldp s1, s0, [x23, #PL_YAW]
    fmov s2, s8
    bl _iu_riptide_push
    ldp d0, d1, [x23, #PL_VEL]
    ldr d2, [x23, #PL_VEL+16]
    ldp d3, d4, [sp]
    ldr d5, [sp, #16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x23, #PL_VEL]
    str d2, [x23, #PL_VEL+16]
    mov w9, #20
    str w9, [x28, #U_SPIN]
    ldr w9, [x23, #PL_FLAGS]
    str w9, [x28, #U_SPINBOX]
    tst w9, #PF_GROUND
    b.eq 4f
    bl Llift
4:  mov w0, w21
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lfeet
    b 9f
5:  ; the throw
    mov x0, sp
    bl Lps
    LDU 0, U_LVL
    ID 1, T_TRIDENT
    mov x2, sp
    movi d0, #0
    fmov s1, #2.5
    fmov s2, #1.0
    bl _proj_throw
    cbz x0, 9f
    mov x22, x0
    mov x1, x19
    mov w2, #0
    bl _proj_set_item
    mov w9, #0
    ldr x10, [x19, #SK_COMP]
    cbz x10, 6f
    mov x0, x19
    CSTR x1, "minecraft:loyalty"
    bl _item_ench_level
    mov w9, w0
6:  str w9, [x22, #PJ_PUNCH]
    bl Lcreative
    cmp w0, #0
    mov w9, #PK_YES
    mov w10, #PK_CREATIVE
    csel w9, w10, w9, ne
    str w9, [x22, #EN_PICKUP]
    mov x0, x19
    mov w1, #1
    bl Luse_up
    ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    LDU 0, U_LVL
    mov w1, w21
    tbnz w1, #31, 9f
    bl _lvl_sound
9:  LEAVE

; Llift: from the ground Riptide lifts the player 1.2 blocks at once, as far as there is room. Blocks only: the
; boats and shulkers Horizon looks at too do not stop it here.
.set LF_BOXES, 32
Llift:
    ENTER 80 + LF_BOXES*48
    LDU 19, U_PL
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    MOV32 w9, 0x3e99999a            ; half of 0.6
    fmov s3, w9
    fcvt d3, s3
    PLHEIGHT s4, x19
    fcvt d4, s4
    fsub d5, d0, d3
    fadd d6, d0, d3
    fsub d7, d2, d3
    fadd d16, d2, d3
    fadd d4, d1, d4
    stp d5, d1, [sp]
    stp d7, d6, [sp, #16]
    stp d4, d16, [sp, #32]
    DBL d8, Lk12f
    ; every box up to where the head would be
    add x1, sp, #80
    fadd d17, d4, d8
    stp d5, d1, [x1]
    stp d7, d6, [x1, #16]
    stp d17, d16, [x1, #32]
    LDU 0, U_LVL
    add x2, sp, #80
    mov w3, #LF_BOXES
    mov x4, #0
    sub sp, sp, #48                 ; the search box gets a place of its own
    ldp q0, q1, [x1]
    ldr q2, [x1, #32]
    stp q0, q1, [sp]
    str q2, [sp, #32]
    mov x1, sp
    bl _ent_boxes
    add sp, sp, #48
    mov w4, w0
    add x0, sp, #48
    mov x1, sp
    sub sp, sp, #32
    str xzr, [sp]
    str d8, [sp, #8]
    str xzr, [sp, #16]
    mov x2, sp
    add x3, sp, #32+80
    bl _phys_collide
    add sp, sp, #32
    ldr d0, [sp, #56]
    ldr d1, [x19, #PL_POS+8]
    fadd d1, d1, d0
    str d1, [x19, #PL_POS+8]
    ldr w9, [x19, #PL_FLAGS]
    and w9, w9, #~PF_GROUND
    str w9, [x19, #PL_FLAGS]
    LEAVE

; ================================================================ the draw goes on, and ends

; Lheld_same() -> x19 SK* of the draw, w0 1 while the same item is in the same hand and slot. gi using_item.rs
Lheld_same:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x28, Liu
    ldr w0, [x28, #U_HAND]
    bl Lhand
    mov x19, x0
    ldp w9, w10, [x0]
    ldp w11, w12, [x28, #U_SLOT]
    mov w0, #0
    cmp w10, #0
    b.le 1f
    cmp w9, w12
    b.ne 1f
    mov w0, #1
    ldr w9, [x28, #U_HAND]
    cbnz w9, 1f
    ldr x9, [x28, #U_IV]
    ldr w9, [x9, #IV_SELECTED]
    cmp w9, w11
    cset w0, eq
1:  ldp x29, x30, [sp], #16
    ret

; _iu_tick(): every tick before _vit_tick, whether something is held or not: cooldowns, the crossbow's loading,
; the Riptide spin, and what mobs see on the player
FN _iu_tick
    ENTER
    ADR x28, Liu
    ldr x9, [x28, #U_PL]
    cbz x9, 9f
    bl Lcd_tick
    bl Lworn
    ldr w9, [x28, #U_SPIN]
    cmp w9, #0
    b.le 1f
    bl Lspin
1:  bl Leating
    ldr w20, [x28, #U_KIND]
    cbz w20, 9f
    cmp w20, #UK_EYE
    b.ne 2f
    ldr x9, [x28, #U_VT]
    ldr w9, [x9, #VT_USETICKS]
    cbz w9, 8f
    bl Lheld_same
    cbz w0, 7f
    b 9f
2:  bl _vit_using
    cmp w0, #3
    b.ne 8f
    bl Lheld_same
    cbz w0, 7f
    cmp w20, #UK_SPEAR
    b.eq 3f
    cmp w20, #UK_BUNDLE
    b.eq 4f
    cmp w20, #UK_CROSSBOW
    b.ne 9f
    bl Lheld_for
    bl Lcross_tick
    b 9f
3:  bl Lheld_for
    mov w2, w0
    add x0, x28, #U_SPEAR
    mov x1, x28
    ldr w3, [x28, #U_HAND]
    bl _spear_charge
    b 9f
4:  ldr w0, [x28, #U_HAND]          ; the first tick has all 200 left
    bl Lhand
    ldr x9, [x28, #U_VT]
    ldr w1, [x9, #VT_USETICKS]
    bl _bdl_tick
    b 9f
7:  bl _iu_cancel
8:  str wzr, [x28, #U_KIND]
9:  LEAVE

; Leating(x28 Liu): what vitals.s finishes in this tick may be gone afterwards: its cooldown is looked up before
Leating:
    str wzr, [x28, #U_EATCD]
    ldr x9, [x28, #U_VT]
    ldr w10, [x9, #VT_USETICKS]
    cmp w10, #1
    b.ne 9f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x9, #VT_USEHAND]
    bl Lhand
    bl Lcd_group
    str x0, [x28, #U_EATEN]
    str w1, [x28, #U_EATCD]
    ldp x29, x30, [sp], #16
9:  ret

; _iu_ate() -> w0 1 when the player was moved. Right after _vit_tick: chorus fruit, if that was eaten in it, takes the
; player to a random place, and then its cooldown begins, also without a place. Consumable.onConsume and
; hw/teleport_consume.rs apply; gi consume.rs random_teleport, check_position_and_teleport.
; Not here: the world border, the 128 portal particles (event 46), the end of a wind charge's fall protection.
FN _iu_ate
    ENTER 64
    mov w27, #0
    ADR x28, Liu
    bl _vit_teleport
    fcmp s0, #0.0
    b.le 9f
    ldr x19, [x28, #U_PL]
    ldr x20, [x28, #U_LVL]
    cbz x19, 9f
    cbz x20, 9f
    fcvt d11, s0
    mov w0, #0
    bl _veh_leave
    mov w26, #16
1:  bl Lchorus_draw
    fmov d8, d0
    bl Lchorus_draw
    fmov d9, d0
    bl Lchorus_draw
    fmov d10, d0
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fadd d8, d0, d8
    fadd d9, d1, d9
    fadd d10, d2, d10
    ldr w9, [x20, #LVL_DMINY]       ; into the dimension's own height, the nether's roof is its end
    ldr w10, [x20, #LVL_LOGICAL]
    add w10, w9, w10
    sub w10, w10, #1
    scvtf d0, w9
    scvtf d1, w10
    fmax d9, d9, d0
    fmin d9, d9, d1
    bl Lchorus_land
    cbnz w0, 2f
    subs w26, w26, #1
    b.ne 1b
    b 8f
2:  mov w27, #1
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    stp d8, d9, [x19, #PL_POS]
    str d10, [x19, #PL_POS+16]
    stp d8, d9, [x19, #PL_PREV]
    str d10, [x19, #PL_PREV+16]
    str wzr, [x19, #PL_FALL]
    bl _vit_fall_reset
    mov x0, x20
    ID 1, S_CHORUS
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
    fcvtms w9, d8                   ; the trail: where to, seen from the old block, 127 is 0
    fcvtms w10, d9
    fcvtms w11, d10
    sub w9, w9, w21
    sub w10, w10, w22
    sub w11, w11, w23
    mov w5, #0
    mov w12, #127
.irp r, 9, 10, 11
    cmp w\r, w12
    csel w\r, w\r, w12, lt
    cmn w\r, #127
    csneg w\r, w\r, w12, ge
    add w\r, w\r, #127
    orr w5, w\r, w5, lsl #8
.endr
    mov x0, x20
    mov w1, #2017
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _lvl_event
8:  ldr x0, [x28, #U_EATEN]
    ldr w1, [x28, #U_EATCD]
    bl Lcd_put
9:  mov w0, w27
    LEAVE
; Lchorus_draw(x20 LVL*, d11 diameter) -> d0 (nextDouble - 0.5) * diameter, from the level's random
Lchorus_draw:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x20, #LVL_RNG
    bl _lr_double
    fmov d1, #0.5
    fsub d0, d0, d1
    fmul d0, d0, d11
    ldp x29, x30, [sp], #16
    ret
; Lchorus_land(x20 LVL*, d8 x, d9 y, d10 z) -> w0 1 when the player fits on the first ground below; d9 is then its top
Lchorus_land:
    ENTER 64
    fcvtms w21, d8
    fcvtms w22, d9
    fcvtms w23, d10
    mov x0, x20
    mov w1, w21
    mov w2, w23
    bl _lvl_loaded
    cbz w0, 8f
1:  ldr w9, [x20, #LVL_DMINY]
    cmp w22, w9
    b.le 8f
    sub w22, w22, #1
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    ldrh w24, [x0, #ST_BLOCK]
    mov w1, w24
    ID 0, G_LANDS
    bl _tag_has
    cbnz w0, 2f
    fmov d0, #1.0
    fsub d9, d9, d0
    b 1b
2:  mov w1, w24
    ID 0, G_NOLAND
    bl _tag_has
    cbnz w0, 8f
    FLT s0, 0x3f19999a              ; 0.6 wide, as high as his pose: consume.rs check_position_and_teleport
    LDU 9, U_PL
    PLHEIGHT s1, x9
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
    fcvtms w24, d3
    fcvtms w25, d9
    fcvtms w26, d4
    fcvtms w9, d5
    fcvtms w10, d6
    fcvtms w11, d7
    stp w9, w10, [sp, #48]
    str w11, [sp, #56]
    mov x0, x20
    mov x1, sp
    mov x2, #0
    mov w3, #0
    mov x4, #0
    bl _ent_boxes
    cbnz w0, 8f
    ; no fluid and no refused block in it, the ends included
3:  mov w22, w25
4:  mov w23, w26
5:  mov x0, x20
    mov w1, w24
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cbnz w9, 8f
    ldrh w1, [x0, #ST_BLOCK]
    ID 0, G_NOLAND
    bl _tag_has
    cbnz w0, 8f
    ldp w9, w10, [sp, #48]
    ldr w11, [sp, #56]
    add w23, w23, #1
    cmp w23, w11
    b.le 5b
    add w22, w22, #1
    cmp w22, w10
    b.le 4b
    add w24, w24, #1
    cmp w24, w9
    b.le 3b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  str d9, [x29, #104]             ; d9 of the caller
    LEAVE
; without vehicle.s nobody rides. In a section of its own, or the call above is bound to this one: see WEAK in gui.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    nop
.globl _veh_leave
.weak_definition _veh_leave
_veh_leave:
    mov w0, #0
    ret
.globl _ef_use
.weak_definition _ef_use
_ef_use:
    mov w0, #0
    ret
; without spear.s nobody charges or jabs
.irp f, _fish_init, _fish_use, _spear_init, _spear_of, _spear_use, _spear_charge, _spear_jab, _bdl_is, _bdl_tick
    .globl \f
    .weak_definition \f
\f:
    mov x0, #0
    ret
.endr
; without hostile.s nothing turns a projectile back
.globl _hostile_deflect
.weak_definition _hostile_deflect
_hostile_deflect:
    mov w0, #0
    ret
.text

; Lheld_for() -> w0 ticks of the draw so far. Leaf.
Lheld_for:
    LDU 9, U_VT
    ldr w9, [x9, #VT_USETICKS]
    MOV32 w0, USE_TICKS
    sub w0, w0, w9
    ret

; _iu_who() -> x0 PL*, x1 LVL*: whose turn it is
FN _iu_who
    ADR x9, Liu
    ldr x0, [x9, #U_PL]
    ldr x1, [x9, #U_LVL]
    ret

; _iu_cancel(): the draw ends without a shot: the hands were swapped, another slot was chosen
FN _iu_cancel
    ADR x9, Liu
    ldr w10, [x9, #U_KIND]
    str wzr, [x9, #U_KIND]
    cbz w10, 1f
    ldr x0, [x9, #U_VT]
    b _vit_use_stop
1:  ret

; _iu_stop() -> 1 when a draw ended: the button is up. Safe to call every tick. releaseUsingItem
FN _iu_stop
    ENTER
    ADR x28, Liu
    mov w0, #0
    ldr w20, [x28, #U_KIND]
    cbz w20, 9f
    str wzr, [x28, #U_KIND]
    cmp w20, #UK_EYE
    b.ne 3f
    ldr x0, [x28, #U_VT]
    bl _vit_use_stop
    b 8f
3:  bl _vit_using
    cmp w0, #3
    mov w0, #0
    b.ne 9f
    bl Lheld_same
    mov w21, w0
    bl Lheld_for
    mov w22, w0
    ldr x0, [x28, #U_VT]
    bl _vit_use_stop
    mov w0, #1
    cbz w21, 9f
    cmp w20, #UK_BOW
    b.eq 1f
    cmp w20, #UK_CROSSBOW
    b.eq 2f
    cmp w20, #UK_SPEAR
    b.eq 8f                         ; it just goes up again
    cmp w20, #UK_BUNDLE
    b.eq 8f
    cmp w20, #UK_HORN
    b.eq 8f
    mov w0, w22
    bl Lrelease_trident
    b 8f
1:  mov w0, w22
    bl Lrelease_bow
    b 8f
2:  mov w0, w22                     ; useOnRelease: one more look at the clock
    bl Lcross_tick
8:  mov w0, #1
9:  LEAVE

; _iu_state(IUS *out): for the hand and the HUD: i32 kind (0 none, 1 bow, 2 crossbow, 3 trident, 4 Riptide spin),
; i32 hand, i32 ticks, f32 pull 0..1: the bow's power, how far a crossbow is loaded, a trident ready to throw
FN _iu_state
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    stp xzr, xzr, [x19]
    ADR x9, Liu
    ldp w10, w11, [x9, #U_KIND]
    ldr w12, [x9, #U_SPIN]
    cmp w12, #0
    b.le 1f
    mov w10, #UK_SPIN
    mov w13, #20
    sub w12, w13, w12
    stp w10, wzr, [x19]
    str w12, [x19, #8]
    b 9f
1:  cbz w10, 9f
    cmp w10, #UK_EYE
    b.hs 9f
    stp w10, w11, [x19]
    ldr w13, [x9, #U_CHARGE]
    bl Lheld_for
    str w0, [x19, #8]
    ldr w10, [x19]
    cmp w10, #UK_BOW
    b.ne 2f
    bl _combat_bow_power
    b 4f
2:  mov w11, #10
    cmp w10, #UK_CROSSBOW
    csel w11, w13, w11, eq
    scvtf s0, w0
    scvtf s1, w11
    fdiv s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
4:  str s0, [x19, #12]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lspin: one tick of the spin. The first living thing it touches is hit for 8 and ends it, and so does a wall.
; motion.rs check_auto_spin_attack: the box is the last pose's, the new one comes after it: player.s has chosen
; it already, so a hit asks it again. Not here: the enchantments and the sweep of a real attack.
Lspin:
    ENTER 112
    ADR x28, Liu
    ldr w9, [x28, #U_SPIN]
    sub w9, w9, #1
    str w9, [x28, #U_SPIN]
    LDU 19, U_PL
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldp d3, d4, [x19, #PL_PREV]
    ldr d5, [x19, #PL_PREV+16]
    MOV32 w9, 0x3e99999a
    fmov s6, w9
    fcvt d6, s6
    ldr w9, [x28, #U_SPINBOX]
    ldr w10, [x19, #PL_FLAGS]
    str w10, [x28, #U_SPINBOX]
    FLT s7, F_1_8
    fmov s16, #1.5
    tst w9, #PF_SNEAK
    fcsel s7, s16, s7, ne
    fcvt d7, s7
    fadd d16, d6, d6
    tst w9, #PF_LOW                 ; lying: as high as wide
    fcsel d7, d16, d7, ne
    fmin d16, d0, d3
    fmax d17, d0, d3
    fmin d18, d1, d4
    fmax d19, d1, d4
    fmin d20, d2, d5
    fmax d21, d2, d5
    fsub d16, d16, d6
    fadd d17, d17, d6
    fadd d19, d19, d7
    fsub d20, d20, d6
    fadd d21, d21, d6
    stp d16, d18, [sp]
    stp d20, d17, [sp, #16]
    stp d19, d21, [sp, #32]
    LDU 0, U_LVL
    mov x1, sp
    add x2, sp, #48
    mov w3, #8
    bl _ent_in_box
    mov w22, w0
    add x21, sp, #48
1:  cbz w22, 8f
    sub w22, w22, #1
    ldr x20, [x21], #8
    ldr s0, [x20, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 1b
    mov x0, x20
    ID 1, D_PLATTACK
    fmov s0, #8.0
    mov x2, #1
    bl _ent_hurt
    str wzr, [x28, #U_SPIN]
    ldp d0, d1, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    ADR x9, Lm02
    ldr d3, [x9]
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x19, #PL_VEL]
    str d2, [x19, #PL_VEL+16]
    mov x0, x19
    bl _player_repose
    b 9f
8:  ldr w9, [x19, #PL_FLAGS]
    tst w9, #PF_HCOLLIDE
    b.eq 9f
    str wzr, [x28, #U_SPIN]
9:  LEAVE
.section __TEXT,__const
.p2align 3
Lm02: .double -0.2
.text

; Lworn: hostile.s asks whether the player hides its gaze and wears gold
Lworn:
    ENTER
    LDU 19, U_IV
    add x20, x19, #39*SK_SIZE       ; the head
    ldp w1, w9, [x20]
    mov w0, #0
    cmp w9, #0
    b.le 1f
    ID 0, G_GAZE
    bl _tag_has
1:  ADR x9, _hostile_gaze
    str w0, [x9]
    mov w21, #0
    mov w22, #4
    add x20, x19, #36*SK_SIZE
2:  ldp w1, w9, [x20], #SK_SIZE
    cmp w9, #0
    b.le 3f
    ID 0, G_GOLD
    bl _tag_has
    orr w21, w21, w0
3:  subs w22, w22, #1
    b.ne 2b
    ADR x9, _hostile_gold
    str w21, [x9]
    LEAVE

; ================================================================ what projectile.s asks for: _proj_hooks

; explode.s's _xpl_rules
.set XR_GRIEF, 1
; projectile.s's RH: where a projectile hit a block
.set RH_LOC, 0
.set RH_POS, 24
.set RH_FACE, 36
; passive.s
.set P_VAR, EN_DATA0+1

.section __DATA,__const
.p2align 3
; PH_FX (particles) has nobody behind it yet
Lhooks: .quad 0, _iu_potion, 0, Lh_xp, Lh_teleport, Lh_blockhit, Lh_douse, Lh_hatch, _hostile_deflect, Lh_kbres, 0
.text
Lset_hooks:
    ADR x9, _proj_hooks
    ADR x10, Lhooks
    str x10, [x9]
    ret

; Lh_xp(ctx, w1 amount, LVL* x2, d0-d2)
Lh_xp:
    mov x0, x2
    b _xp_spawn

; Lnum(w3 what a missing key gives; x0 NV *compound, x1 key) -> w0 the number under a key
Lnum:
    ENTER 48
    mov w19, w3
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
    mov w19, w0
1:  mov w0, w19
    LEAVE

; _iu_potion(x0 unused, const SK*, EI out[16]) -> w0 how many effects the stack's potion has, or -1 for plain water;
; w1 its colour. Same as PH_EFFECTS. brewing.rs contents_color, potions.rs effects_color, item potion contents
FN _iu_potion
    ENTER 304
    ; [sp] NV contents, [sp,#48] NV, [sp,#96] NI, [sp,#144] text
    mov x20, x2
    mov w21, #0                     ; effects
    mov w22, #0                     ; w22 plain water
    mov x0, x1
    ldr x9, [x1, #SK_COMP]
    str wzr, [sp, #NV_TYPE]
    cbz x9, 6f
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    mov w23, w0
    cbz w0, 6f
    add x0, sp, #48
    mov x1, sp
    cmp w23, #TAG_STRING            ; the short form is only the name
    b.eq 1f
    CSTR x2, "potion"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 3f
    b 2f
1:  ldp q0, q1, [sp]
    ldr q2, [sp, #32]
    stp q0, q1, [sp, #48]
    str q2, [sp, #80]
2:  add x0, sp, #48
    add x1, sp, #144
    mov x2, #150
    bl _nbtr_str
    tbnz w0, #31, 3f
    CSTR x0, "minecraft:potion"
    add x1, sp, #144
    bl _reg_find
    tbnz w0, #31, 3f
    mov w24, w0
    ID 9, P_WATER
    cmp w0, w9
    cset w22, eq
    ; the pack's table: word 1 of SEC_RECDATA -> {n, n * index of {count, count * {effect, ticks, amplifier, flags}}}
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    cbz x0, 3f
    ldr w9, [x0, #4]
    add x9, x0, w9, uxtw #2
    ldr w10, [x9], #4
    cmp w24, w10
    b.hs 3f
    ldr w9, [x9, w24, uxtw #2]
    add x9, x0, w9, uxtw #2
    ldr w10, [x9], #4
21: cbz w10, 3f
    cmp w21, #16
    b.hs 3f
    ldp w11, w12, [x9], #8
    ldp w13, w14, [x9], #8
    add x15, x20, x21, lsl #4
    stp w11, w13, [x15]
    stp w12, w14, [x15, #EI_DUR]
    add w21, w21, #1
    sub w10, w10, #1
    b 21b
3:  cmp w23, #TAG_COMPOUND
    b.ne 6f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "custom_effects"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 6f
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
4:  cmp w21, #16
    b.hs 6f
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cmp w0, #TAG_COMPOUND
    b.ne 6f
    add x0, sp, #240
    add x1, sp, #48
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 4b
    add x0, sp, #240
    add x1, sp, #144
    mov x2, #90
    bl _nbtr_str
    tbnz w0, #31, 4b
    add x0, sp, #144
    bl _eff_find
    tbnz w0, #31, 4b
    add x24, x20, x21, lsl #4
    str w0, [x24, #EI_ID]
.macro FIELD key, default
    add x0, sp, #48
    CSTR x1, "\key"
    mov w3, \default
    bl Lnum
.endm
    FIELD amplifier, #0
    and w0, w0, #255
    str w0, [x24, #EI_AMP]
    FIELD duration, #0
    str w0, [x24, #EI_DUR]
    FIELD ambient, #0
    cmp w0, #0
    cset w25, ne
    FIELD show_particles, #1
    cmp w0, #0
    cset w26, ne
    orr w25, w25, w26, lsl #1
    FIELD show_icon, w26
    cmp w0, #0
    cset w9, ne
    orr w25, w25, w9, lsl #2
    str w25, [x24, #EI_FLAGS]
    add w21, w21, #1
    b 4b
6:  ; the colour: its own, or the visible effects mixed by level, or water's
    ldr w9, [sp, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 7f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "custom_color"
    bl _nbtr_get
    cbz w0, 7f
    add x0, sp, #48
    bl _nbtr_int
    mov w1, w0
    b 9f
7:  mov w0, #SEC_EFFECTS
    mov x1, #0
    bl _pack_sec
    mov w10, #0                     ; r, g, b, weight
    mov w11, #0
    mov w12, #0
    mov w13, #0
    mov w14, w21
    mov x15, x20
8:  cbz w14, 81f
    sub w14, w14, #1
    ldp w16, w17, [x15]             ; id, amplifier
    ldr w9, [x15, #EI_FLAGS]
    add x15, x15, #EI_SIZE
    tbz w9, #1, 8b
    add x16, x0, w16, uxtw #4
    ldr w16, [x16, #EF_COLOR]
    add w17, w17, #1
    ubfx w9, w16, #16, #8
    madd w10, w9, w17, w10
    ubfx w9, w16, #8, #8
    madd w11, w9, w17, w11
    and w9, w16, #255
    madd w12, w9, w17, w12
    add w13, w13, w17
    b 8b
81: MOV32 w1, 0xff385dc6
    cbz w13, 9f
    udiv w10, w10, w13
    udiv w11, w11, w13
    udiv w12, w12, w13
    mov w1, #0xff000000
    orr w1, w1, w10, lsl #16
    orr w1, w1, w11, lsl #8
    orr w1, w1, w12
9:  cmp w21, #0
    ccmp w22, #0, #4, eq
    csinv w0, w21, wzr, eq
    LEAVE

; Lh_teleport(ctx, target x1, EN *pearl, d0-d2): who threw the pearl goes there. Speed and view stay.
; ThrownEnderpearl.onHit
Lh_teleport:
    cmp x1, #1
    b.eq 1f
    mov x0, x1
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS+16]
    str xzr, [x0, #EN_FALL]
    b _ent_moved
1:  LDU 9, U_VT
    cbz x9, 2f
    ldr s3, [x9, #VT_HEALTH]
    fcmp s3, #0.0
    b.le 2f
    LDU 9, U_PL
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    stp d0, d1, [x9, #PL_PREV]
    str d2, [x9, #PL_PREV+16]
    str wzr, [x9, #PL_FALL]
    ldr w10, [x9, #PL_FLAGS]
    and w10, w10, #~PF_GROUND
    str w10, [x9, #PL_FLAGS]
    b _vit_fall_reset
2:  ret

; Lh_hatch(ctx, EN *chick, EN *egg): a baby of the egg's kind
Lh_hatch:
    ENTER
    mov x19, x1
    mov x20, x2
    mov x0, x1
    bl _passive_new
    mov x0, x19
    MOV32 w1, -24000
    bl _passive_set_age
    ldr w9, [x20, #EN_STACK]
    ID 10, I_BLUEEGG
    ID 11, I_BROWNEGG
    mov w12, #0                     ; temperate, warm, cold
    cmp w9, w11
    csinc w12, w12, wzr, ne
    mov w13, #2
    cmp w9, w10
    csel w12, w13, w12, eq
    strb w12, [x19, #P_VAR]
    LEAVE

; Lh_kbres(ctx, target) -> d0 knockback resistance: a mob's own and its armour's, as _ent_knockback counts it
Lh_kbres:
    cmp x1, #1
    b.ne 1f
    LDU 0, U_VT
    mov w1, #10
    b _vit_attr
1:  ENTER
    mov x19, x1
    ldr d8, [x1, #E_KBRES]
    add x20, x19, #EN_EQUIP + 2*SK_SIZE
    mov w21, #4
2:  ldp w0, w9, [x20], #SK_SIZE
    cmp w9, #0
    b.le 3f
    bl _item_rec
    cbz x0, 3f
    ldr s0, [x0, #IT_KBRES]
    fcvt d0, s0
    fadd d8, d8, d0
3:  subs w21, w21, #1
    b.ne 2b
    fmov d0, #1.0
    fminnm d0, d8, d0
    LEAVE

; Lmay_grief(EN*) -> w0 1: its owner may change blocks: a player, nobody, or a mob while mob_griefing is on. Leaf.
Lmay_grief:
    ldr w9, [x0, #EN_OWNER]
    mov w0, #1
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    ccmp w9, #0, #4, ne
    b.eq 1f
    ADR x9, _xpl_rules
    ldr w9, [x9]
    and w0, w9, #XR_GRIEF
1:  ret

; Lh_blockhit(ctx, EN*, const RH*): BlockState.onProjectileHit: target, bell, amethyst, big dripleaf, what a burning one
; lights, what it breaks. gm projectile_block_impact, projectile_block_impacts.rs, impact_breaks_block
Lh_blockhit:
    ldr x0, [x1, #EN_LEVEL]
    BXENTER
    mov x21, x1
    mov x22, x2
    ldp w1, w2, [x22, #RH_POS]
    ldr w3, [x22, #RH_POS+8]
    PK x19, w1, w2, w3
    GET x19
    mov w20, w0
    ldr w9, [x21, #EN_TYPE]
    ID 10, T_ARROW
    ID 11, T_SPECTRAL
    ID 12, T_TRIDENT
    cmp w9, w12
    cset w25, eq                    ; a trident
    ccmp w9, w10, #4, ne
    ccmp w9, w11, #4, ne
    cset w24, eq                    ; arrow or trident
    BEQB w20, target, Lbh_target
    BISA w20, Bell, Lbh_bell
    BISA w20, BigDripleaf, Lbh_dripleaf
    BISA w20, AmethystCluster, Lbh_chime
    BLKOF w9, w20
    ID 10, B_AMETHYST
    cmp w9, w10
    b.eq Lbh_chime
    BEQB w20, budding_amethyst, Lbh_chime
    ; fire
    ldr w9, [x21, #EN_FIRE]
    cmp w9, #0
    b.le Lbh_break
    BEQB w20, tnt, Lbh_tnt
    BTAG w20, candles, Lbh_light    ; candles ask nobody
    BTAG w20, candle_cakes, Lbh_light
    BNTAG w20, campfires, Lbh_break
    mov x0, x21
    bl Lmay_grief
    cbnz w0, Lbh_light
    LEAVE
Lbh_target:
    UNP x19
    ldr x0, [x28, #BX_LVL]
    ldp d0, d1, [x22, #RH_LOC]
    ldr d2, [x22, #RH_LOC+16]
    ldr w4, [x22, #RH_FACE]
    mov w5, w24
    bl _blk_target
    mov w1, w0
    tbnz w0, #31, 1f
    ldr w9, [x21, #EN_OWNER]
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    b.ne 1f
    mov x0, x21
    bl _adv_target
1:  LEAVE
Lbh_bell:
    UNP x19
    scvtf d1, w2
    ldr d0, [x22, #RH_LOC+8]
    fsub d0, d0, d1
    mov x0, x19
    mov w1, w20
    ldr w2, [x22, #RH_FACE]
    bl _bx_bellhit
    LEAVE
Lbh_chime:                          ; 0.5 + random * 1.2
    ldr x0, [x28, #BX_LVL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    FLT s1, F_1_2
    fmul s0, s0, s1
    fmov s1, #0.5
    fadd s1, s1, s0
    fmov s0, #1.0
    mov x0, x19
    ID 1, S_CHIME
    bl _bx_sound
    LEAVE
Lbh_dripleaf:                       ; hw level/hooks.rs big_dripleaf_projectile_hit
    mov w23, w20
    SP w20, tilt, #TILT_FULL
    mov x0, x19
    mov w1, w20
    mov w2, #2
    bl _bx_set
    cmp w20, w23
    b.eq 1f
    GEV x19, block_change
1:
    ldr x0, [x28, #BX_LVL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    FLT s1, F_0_4
    fmul s0, s0, s1
    FLT s1, F_0_8
    fadd s1, s0, s1
    fmov s0, #1.0
    mov x0, x19
    mov w1, #SND_block_big_dripleaf_tilt_down
    bl _bx_sndv
    mov x0, x19
    mov w1, w23
    mov w2, #100
    bl _bx_ltick
    LEAVE
Lbh_tnt:
    mov x0, x21
    bl Lmay_grief
    cbz w0, 9f
    UNP x19
    ldr x0, [x28, #BX_LVL]
    ldr w4, [x21, #EN_OWNER]
    bl _tnt_light
9:  LEAVE
Lbh_light:
    UNP x19
    ldr x0, [x28, #BX_LVL]
    mov w4, #2
    bl _blk_ignite
    LEAVE
Lbh_break:                          ; #impact_projectiles break chorus flowers, pots and, a fast trident, dripstone
    BEQB w20, chorus_flower, 1f
    BISA w20, DecoratedPot, 1f
    cbz w25, 9f
    BNISA w20, Speleothem, 9f
    ldp d0, d1, [x21, #EN_VEL]
    ldr d2, [x21, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmul d2, d2, d2
    fadd d0, d0, d2
    fsqrt d0, d0
    DBL d1, Lk06
    fcmp d0, d1
    b.le 9f
1:  RULE_OFF 9, RB_SHOTS_BREAK, 9f
    ID 0, G_IMPACT
    ldr w1, [x21, #EN_TYPE]
    bl _tag_has
    cbz w0, 9f
    mov x0, x21
    bl Lmay_grief
    cbz w0, 9f
    BNISA w20, DecoratedPot, 2f    ; a pot is cracked first, so it falls apart into its sherds
    SP w20, cracked, #1
    mov x0, x19
    mov w1, w20
    mov w2, #260
    bl _bx_set
2:  mov x0, x19
    mov w1, #1
    bl _bx_destroy
9:  LEAVE
.section __TEXT,__const
.p2align 3
Lk06: .double 0.6
.text

; Lh_douse(ctx, EN*, w2 x, w3 y, w4 z): water splashes there: fire, a candle or a campfire goes out. splash_water.rs
; douse_fire
Lh_douse:
    ldr x0, [x1, #EN_LEVEL]
    BXENTER
    PK x19, w2, w3, w4
    GET x19
    mov w20, w0
    BNTAG w20, fire, 1f
    mov x0, x19
    mov w1, #0
    bl _bx_destroy
    LEAVE
1:  UNP x19
    ldr x0, [x28, #BX_LVL]
    bl _blk_candle_out
    cbnz w0, 9f
    BNTAG w20, campfires, 9f
    GP w20, lit
    cmp w0, #1
    b.ne 9f
    mov x0, x19
    mov w1, #1009
    mov w2, #0
    bl _bx_levent
    SP w20, lit, #0
    mov x0, x19
    mov w1, w20
    mov w2, #3
    bl _bx_set
9:  LEAVE

; ================================================================ a ray that stops at water and lava
; Item.getPlayerPOVHitResult with SOURCE_ONLY: Horizon game.rs pick_fluid, items/buckets.rs bucket_hit

.set FR_EYE, 0                      ; f64[3] from, to, direction
.set FR_END, 24
.set FR_DIR, 48
.set FR_OUT, 72                     ; HT*
.set FR_LATER, 80                   ; u32 the block of the eyes is behind it
.set FR_SIZE, 96

; Lreach() -> d0 how far the player reaches blocks: 4.5, 5 in creative. Leaf, x9.
Lreach:
    LDU 9, U_PL
    ldr w9, [x9, #PL_MODE]
    fmov d0, #4.5
    fmov d1, #5.0
    cmp w9, #GM_CREATIVE
    fcsel d0, d1, d0, eq
    ret

; Lfluid_ray(HT *out) -> w0 1 when it meets a source, looking through every block: a block in front of it
; is nearer, and Lbucket_ray compares
Lfluid_ray:
    ENTER FR_SIZE
    mov x19, x0
    LDU 20, U_PL
    add x0, sp, #FR_DIR
    ldp s1, s0, [x20, #PL_YAW]
    bl Lview
    bl Lreach
    ldp d1, d2, [x20, #PL_POS]
    ldr d3, [x20, #PL_POS+16]
    ldr s4, [x20, #PL_EYE]
    fcvt d4, s4
    fadd d2, d2, d4
    stp d1, d2, [sp, #FR_EYE]
    str d3, [sp, #FR_EYE+16]
    ldp d4, d5, [sp, #FR_DIR]
    ldr d6, [sp, #FR_DIR+16]
    fmul d4, d4, d0
    fmul d5, d5, d0
    fmul d6, d6, d0
    fadd d1, d1, d4
    fadd d2, d2, d5
    fadd d3, d3, d6
    stp d1, d2, [sp, #FR_END]
    str d3, [sp, #FR_END+16]
    str x19, [sp, #FR_OUT]
    str wzr, [sp, #FR_LATER]
    mov x0, sp
    add x1, sp, #FR_END
    ADR x2, Lfluid_cell
    mov x3, sp
    bl _ray_traverse
    cmp x0, #0
    cset w0, ne
    LEAVE

; Lfluid_cell(FR*, x, y, z) -> 1 when the ray meets the source in this block
Lfluid_cell:
    ENTER 48
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr w23, [x19, #FR_LATER]
    mov w9, #1
    str w9, [x19, #FR_LATER]
    LDU 0, U_LVL
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cbz w9, 8f
    ldrb w9, [x0, #ST_FLEVEL]
    cmp w9, #8                      ; a source; falling has bit 7
    b.ne 8f
    LDU 0, U_LVL
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _ent_fluid_at
    fcvt d3, s0
    scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    fmov d7, #1.0
    fadd d4, d0, d7
    fadd d5, d1, d3
    fadd d6, d2, d7
    stp d0, d1, [sp]
    stp d2, d4, [sp, #16]
    stp d5, d6, [sp, #32]
    cbnz w23, 3f
    ; the eyes' own block: a point 0.001 of the way along that is in the fluid is the hit. VoxelShape::clip,
    ; horizon-core geometry/shape.rs. (clip_start_source in the client's game.rs says 1e-7 and the eyes; the shared
    ; clip and the block pick in clip_ray.rs agree on 0.001)
    ldp d16, d17, [x19, #FR_EYE]
    ldr d18, [x19, #FR_EYE+16]
    ldp d20, d21, [x19, #FR_END]
    ldr d22, [x19, #FR_END+16]
    fsub d20, d20, d16
    fsub d21, d21, d17
    fsub d22, d22, d18
    MOV64 x9, 0x3f50624dd2f1a9fc    ; 0.001
    fmov d7, x9
    fmul d3, d20, d7
    fmul d23, d21, d7
    fmul d24, d22, d7
    fadd d16, d16, d3
    fadd d17, d17, d23
    fadd d18, d18, d24
.macro WITHIN p, lo, hi
    fcmp \p, \lo
    b.lt 3f
    fcmp \p, \hi
    b.pl 3f
.endm
    WITHIN d16, d0, d4
    WITHIN d17, d1, d5
    WITHIN d18, d2, d6
    ; on the face against the view: Direction::approximate_nearest, in floats. down, up, north, south, west, east
    fcvt s0, d20
    fcvt s1, d21
    fcvt s2, d22
    fneg s3, s1
    mov w0, #0
.macro FACING d, face
    fcmp \d, s3
    fcsel s3, \d, s3, gt
    mov w9, #\face
    csel w0, w9, w0, gt
.endm
    FACING s1, 1
    fneg s4, s2
    FACING s4, 2
    FACING s2, 3
    fneg s4, s0
    FACING s4, 4
    FACING s0, 5
    eor w0, w0, #1
    ldr x9, [x19, #FR_OUT]
    stp d16, d17, [x9, #HT_POINT]
    str d18, [x9, #HT_POINT+16]
    b 4f
3:  mov x0, sp
    add x1, x19, #FR_EYE
    add x2, x19, #FR_END
    ldr x3, [x19, #FR_OUT]
    add x3, x3, #HT_POINT
    bl _aabb_clip
    tbnz w0, #31, 8f
4:  ldr x9, [x19, #FR_OUT]
    stp w20, w21, [x9, #HT_X]
    stp w22, w0, [x9, #HT_Z]
    mov x0, #1
    LEAVE
8:  mov x0, #0
    LEAVE

; Lblock_ahead() -> x0 HT* of the block in the view, or 0. Buckets, bottles and eggs cast their own ray, which goes
; through mobs (Item.getPlayerPOVHitResult); _iu_start gets no block when a mob is in front of it
.zerofill __DATA,__bss,Lahead,HT_SIZE,3
Lblock_ahead:
    ENTER 64
    LDU 20, U_PL
    add x0, sp, #32
    ldp s1, s0, [x20, #PL_YAW]
    bl Lview
    ldp d1, d2, [x20, #PL_POS]
    ldr d3, [x20, #PL_POS+16]
    ldr s4, [x20, #PL_EYE]
    fcvt d4, s4
    fadd d2, d2, d4
    stp d1, d2, [sp]
    str d3, [sp, #16]
    bl Lreach
    mov x0, sp
    add x1, sp, #32
    ADR x2, Lahead
    bl _ray_pick
    ADR x9, Lahead
    cmp w0, #0
    csel x0, x9, xzr, ne
    LEAVE

; Lbucket_ray(x0 HT *block or 0, x1 HT *room) -> x0 the nearer of the block and a source, the block when equal, or 0
Lbucket_ray:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    cbnz x0, 1f
    bl Lblock_ahead
    str x0, [sp, #16]
1:  ldr x1, [sp, #24]
    mov x0, x1
    bl Lfluid_ray
    ldp x1, x2, [sp, #16]
    cbz w0, 8f
    mov x0, x2
    cbz x1, 9f
    LDU 9, U_PL
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    ldr s3, [x9, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
.macro FARNESS out, ht
    ldp d3, d4, [\ht, #HT_POINT]
    ldr d5, [\ht, #HT_POINT+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd \out, d3, d5
.endm
    FARNESS d6, x1
    FARNESS d7, x2
    fcmp d6, d7
    b.gt 9f
8:  mov x0, x1
9:  ldp x29, x30, [sp], #32
    ret

; Lfill_held(x19 SK *held, x0 SK *filled): one of the held stack becomes the other, which is empty afterwards.
; A creative player keeps the stack and gets the other once. ItemUtils.createFilledResult
Lfill_held:
    ENTER
    mov x20, x0
    bl Lcreative
    mov w21, w0
    cbz w0, 3f
    LDU 22, U_IV
    mov w23, #IV_N
1:  mov x0, x22
    mov x1, x20
    bl _item_same
    cbnz w0, 8f
    add x22, x22, #SK_SIZE
    subs w23, w23, #1
    b.ne 1b
    b 5f
3:  mov x0, x19
    mov w1, #1
    mov w2, #0
    bl _item_consume
    mov x0, x19
    bl _item_empty
    cbz w0, 5f
    mov x0, x19
    mov x1, x20
    bl _item_copy
    b 8f
5:  LDU 0, U_IV
    mov x1, x20
    bl _inv_add
    ldr w9, [x20, #SK_COUNT]
    cmp w9, #0
    b.le 8f
    cbnz w21, 8f                    ; what a creative player cannot hold is gone
    LDU 0, U_LVL
    mov x1, x20
    LDU 2, U_PL
    mov w3, #0
    bl _item_throw
8:  mov x0, x20
    bl _item_clear
    LDU 9, U_IV
    ldr w10, [x9, #IV_CHANGED]
    add w10, w10, #1
    str w10, [x9, #IV_CHANGED]
    LEAVE

; ================================================================ mobs out of items

; spawn.s SP
.set SP_FLAGS, 8
.set SPF_HOSTILE, 1                 ; not allowed in peaceful
; spawn.s SM, a spawner's state
.set SM_TYPE, BE_DATA+28            ; u32 entity type + 1
.set GM_ADVENTURE, 2
; horizon-mod-vocab world/types.rs SpawnReason
.set RSN_SPAWNITEM, 9
.set RSN_CONVERSION, 11
.set RSN_BUCKET, 16
; passive.s
.set P_AMB, EN_DATA0+32             ; i32 ambient sound timer
.set P_BITS, EN_DATA0+8
.set PB_BUCKET, 2048
; projectile.s
.set PC_RADIUS, EN_DATA0+0          ; a cloud's radius, f32

; What sculk hears of a use (sculk.s _ge_post): Lge_block(w1 GE_*, w2 x, w3 y, w4 z, x5 1 the player or 0 nobody) in the
; middle of that block, Lge_player(w1 GE_*) by the player at its feet. Both change x0-x17, d0-d7
Lge_block:
    fmov d3, #0.5
    scvtf d0, w2
    scvtf d1, w3
    scvtf d2, w4
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x2, x5
    b 1f
Lge_player:
    LDU 9, U_PL
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    mov x2, #1
1:  LDU 0, U_LVL
    mov x3, #0
    mov w4, #-1
    b _ge_post

; Lspawn_mob(w0 type, w1 RSN_*, d0-d2 feet) -> EN* or 0: created, turned at random, finalized, and it calls out.
; EntityType.spawn; the voice of an animal comes with its next tick
Lspawn_mob:
    ENTER
    mov w19, w0
    mov w20, w1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    bl Llevel_float
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    fmul s11, s0, s1
    cmp w20, #RSN_SPAWNITEM
    b.ne 1f
    MOV32 w9, 0x43340000            ; wrapDegrees: 180 and more is negative
    fmov s2, w9
    fsub s3, s11, s1
    fcmp s11, s2
    fcsel s11, s3, s11, ge
1:  LDU 0, U_LVL
    mov w1, w19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_spawn
    mov x21, x0
    cbz x0, 9f
    str s11, [x21, #EN_YAW]
    str s11, [x21, #EN_HEADYAW]
    str s11, [x21, #EN_BODYYAW]
    str s11, [x21, #EN_PYAW]
    str s11, [x21, #EN_PHEADYAW]
    str s11, [x21, #EN_PBODYYAW]
    LDU 1, U_LVL
    mov w2, w20
    mov x3, #0
    bl _spawn_finalize_any
    mov w0, w19
    bl _animal_ops_of
    cbz x0, 1f
    ldr x9, [x0, #AO_AMBIENT]
    cbz x9, 1f
    mov x0, x21
    blr x9
    b 9f
1:  mov w0, w19
    bl _passive_owns
    cbz w0, 2f
    mov w9, #1000                   ; the timer that no draw can miss
    str w9, [x21, #P_AMB]
    b 9f
2:  mov x0, x21
    bl _hostile_ambient
9:  mov x0, x21
    LEAVE

; Ldrop_offset(w0 type, w1-w3 block, w4 1 = the mob stands on a clicked block) -> d0 how far above the block's bottom
; its feet go: the box falls from the top of the block. blocks/dispenser.rs drop_offset_from
.set DO_BOX, 0
.set DO_CELL, 48
.set DO_MOVE, 96
.set DO_OUT, 120
.set DO_BOXES, 144
Ldrop_offset:
    ENTER DO_BOXES + 64*48
    mov w23, w4
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    mov w9, #ET_SIZE
    umaddl x9, w19, w9, x0
    ldp s0, s1, [x9, #ET_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmov d2, #0.5
    fmul d0, d0, d2
    fmov d7, #1.0
    scvtf d3, w20                   ; the block
    scvtf d4, w21
    scvtf d5, w22
    fadd d16, d3, d7
    fadd d17, d4, d7
    fadd d18, d5, d7
    fadd d19, d3, d2                ; the box
    fadd d20, d5, d2
    fsub d21, d19, d0
    fsub d22, d20, d0
    fadd d19, d19, d0
    fadd d20, d20, d0
    fadd d23, d17, d1
    stp d21, d17, [sp, #DO_BOX]
    stp d22, d19, [sp, #DO_BOX+16]
    stp d23, d20, [sp, #DO_BOX+32]
    fneg d6, d7
    cbz w23, 1f
    fsub d4, d4, d7                 ; two blocks deep
    fmov d6, #-2.0
1:  stp d3, d4, [sp, #DO_CELL]
    stp d5, d16, [sp, #DO_CELL+16]
    stp d17, d18, [sp, #DO_CELL+32]
    stp xzr, xzr, [sp, #DO_MOVE]
    str d6, [sp, #DO_MOVE+8]
    str xzr, [sp, #DO_MOVE+16]
    LDU 0, U_LVL
    add x1, sp, #DO_CELL
    add x2, sp, #DO_BOXES
    mov w3, #64
    mov x4, #0
    bl _ent_boxes
    mov w4, w0
    add x0, sp, #DO_OUT
    add x1, sp, #DO_BOX
    add x2, sp, #DO_MOVE
    add x3, sp, #DO_BOXES
    bl _phys_collide
    ldr d0, [sp, #DO_OUT+8]
    fmov d1, #1.0
    fadd d0, d1, d0
    LEAVE

; ---------------------------------------------------------------- names
; They live in entname.s, with the mob. These two are for the modules that knew them here.
.set NAMECAP, 256
.zerofill __DATA,__bss,iu_name,NAMECAP,3

; _iu_name(const EN*) -> cstr or 0: its own name as plain text, valid until the next call
FN _iu_name
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x1, iu_name
    mov x2, #NAMECAP
    bl _name_plain
    ADR x9, iu_name
    cmp x0, #0
    csel x0, x9, xzr, ne
    ldp x29, x30, [sp], #16
    ret

; _iu_set_name(EN*, const SK*) -> w0 1 when the stack has a custom name: the mob has it now
FN _iu_set_name
    b _name_from_item

; Lnamed_type(w0 item, x1 cstr ending) -> w0 the entity type an item is named after, -1 none: pig_spawn_egg, cod_bucket
Lnamed_type:
    ENTER 128
    mov x20, x1
    bl Litem_name
    mov x19, x0
    cbz x0, 8f
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    subs x21, x21, x0
    b.ls 8f
    cmp x21, #120
    b.hi 8f
    mov x0, sp
    mov x1, x19
    mov x2, x21
    bl _memcpy
    mov x9, sp
    strb wzr, [x9, x21]
    mov x0, sp
    bl _ent_find
    LEAVE
8:  mov w0, #-1
    LEAVE

; _iu_egg_type(x0 SK*) -> w0 entity type of a spawn egg, -1 none. The component's id, else the item's name.
; block_entity_item.rs spawn_egg_type
FN _iu_egg_type
Legg_type:
    ENTER 256
    mov x19, x0
    ldr x9, [x0, #SK_COMP]
    cbz x9, 5f
    CSTR x1, "!minecraft:entity_data"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 8f
    mov x0, x19
    CSTR x1, "minecraft:entity_data"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 5f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 5f
    add x0, sp, #48
    add x1, sp, #112                ; room for a namespace in front
    mov x2, #130
    bl _nbtr_str
    tbnz w0, #31, 8f
    add x20, sp, #112
    mov x0, x20
    mov w1, #':'
    bl _strchr
    cbnz x0, 4f
    sub x20, x20, #10
    CSTR x1, "minecraft:"
    ldr x9, [x1]
    ldrh w10, [x1, #8]
    str x9, [x20]
    strh w10, [x20, #8]
4:  mov x0, x20
    bl _ent_find
    LEAVE
5:  ldr w0, [x19, #SK_ITEM]
    CSTR x1, "_spawn_egg"
    bl Lnamed_type
    LEAVE
8:  mov w0, #-1
    LEAVE

; Lpeaceful_ok(w0 type) -> w0 1 when the world's difficulty lets it live
Lpeaceful_ok:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDU 9, U_LVL
    ldr w9, [x9, #LVL_DIFFICULTY]
    mov w10, w0
    mov w0, #1
    cbnz w9, 1f
    mov w0, w10
    bl _spawn_species
    ldr w0, [x0, #SP_FLAGS]
    tst w0, #SPF_HOSTILE
    cset w0, eq
1:  ldp x29, x30, [sp], #16
    ret

; A spawn egg on a block, or on a source of water or lava. gm use_spawn_egg
Lu_spawnegg:
    ENTER HT_SIZE + 8
    mov w24, #0                     ; on a fluid
    cbnz x21, 1f
    mov x0, #0
    mov x1, sp
    bl Lbucket_ray
    cbz x0, 9f
    mov x21, x0
    mov w24, #1
    ldp w1, w2, [x21, #HT_X]
    ldr w3, [x21, #HT_Z]
    ldr x0, [x28, #U_LVL]
    bl Lis_liquid
    cbz w0, 9f                      ; a waterlogged block is none
1:  mov x0, x19
    bl Legg_type
    mov w23, w0
    mov w0, #3
    tbnz w23, #31, 9f
    mov w0, w23
    bl Lpeaceful_ok
    cmp w0, #0
    mov w0, #3
    b.eq 9f
    ; a spawner takes the kind
    ldr x0, [x28, #U_LVL]
    ldp w1, w2, [x21, #HT_X]
    ldr w3, [x21, #HT_Z]
    mov w4, w23
    mov x5, x19                     ; its entity data too, for an operator
    bl _trial_egg_item
    cbz w0, 81f
    cmp w0, #1
    b.eq 7f
    mov w0, #3                      ; spawner blocks are switched off: the player was told
    b 9f
81:
    ; the clicked block when nothing in it is solid, else the one beside it
    ldp w25, w26, [x21, #HT_X]
    ldr w27, [x21, #HT_Z]
    mov w4, #0
    movi d0, #0
    cbnz w24, 5f
    ldr x0, [x28, #U_LVL]
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    mov w1, w0
    sub sp, sp, #48*32
    mov x0, sp
    mov w2, w25
    mov w3, w26
    mov w4, w27
    bl _block_boxes
    add sp, sp, #48*32
    mov w4, #0
    cbz w0, 4f
    ldr w9, [x21, #HT_FACE]
    ADR x10, Lfaces
    add x10, x10, w9, uxtw #2
    ldrsb w11, [x10]
    ldrsb w12, [x10, #1]
    ldrsb w13, [x10, #2]
    add w25, w25, w11
    add w26, w26, w12
    add w27, w27, w13
    cmp w9, #FACE_UP
    cset w4, eq
4:  mov w0, w23
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl Ldrop_offset
5:  fmov d4, #0.5
    scvtf d1, w26
    fadd d1, d1, d0
    scvtf d0, w25
    fadd d0, d0, d4
    scvtf d2, w27
    fadd d2, d2, d4
    mov w0, w23
    mov w1, #RSN_SPAWNITEM
    bl Lspawn_mob
    cbz x0, 9f
    mov x1, x19
    bl _bg_eggdata                  ; blkgame.s: its name, custom data and entity data
    mov x0, x19
    mov w1, #1
    bl Luse_up
    mov w1, #GE_entity_place
    mov w2, w25
    mov w3, w26
    mov w4, w27
    mov x5, #1
    bl Lge_block
    b 71f
7:  mov x0, x19
    mov w1, #1
    bl Luse_up
71: mov w0, #1
9:  LEAVE
.section __TEXT,__const
.p2align 2
Lfaces: .byte 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0
.text

; ---------------------------------------------------------------- the eye of ender: horizon-client/src/game/world/end.rs
; its state, behind the shared part of the record. Without a target (summoned, or loaded: none of this is saved) it
; keeps its motion and never survives
.set EY_TARGET, EN_EXTRA             ; f64[3]
.set EY_LIFE, EN_EXTRA + 24          ; i32 ticks so far; it ends in the 81st
.set EY_SURVIVE, EN_EXTRA + 28       ; u32 1 = it drops as an item, 0 = it shatters
.set EY_SET, EN_EXTRA + 32           ; u32 1 = it has a target
; use_ender_eye and throw_ender_eye. Not on a portal frame: that is blkgame.s's, or nobody's when the frame is full
Lu_eye:
    ENTER 32
    cbz x21, 1f
    LDU 0, U_LVL
    ldp w1, w2, [x21, #HT_X]
    ldr w3, [x21, #HT_Z]
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ID 10, B_FRAME
    mov w0, #0
    cmp w9, w10
    b.eq 9f
1:  ldr x9, [x28, #U_VT]            ; startUsingItem without an end: a held button throws one
    MOV32 w10, USE_TICKS
    str w10, [x9, #VT_USETICKS]
    str w20, [x9, #VT_USEHAND]
    mov w9, #UK_EYE
    stp w9, w20, [x28, #U_KIND]
    ldr x10, [x28, #U_IV]
    ldr w10, [x10, #IV_SELECTED]
    stp w10, w22, [x28, #U_SLOT]
    ldr x24, [x28, #U_PL]
    ldp d8, d9, [x24, #PL_POS]
    ldr d10, [x24, #PL_POS + 16]
    fcvtms w1, d8
    fcvtms w2, d10
    LDU 0, U_LVL
    mov x3, sp
    bl _sg_nearest_stronghold
    cmp w0, #0
    mov w0, #2                      ; nothing to fly to: the arm rests and the eye stays
    b.eq 9f
    mov x0, x24
    bl _player_height
    fmov s1, #0.5
    fcvt d0, s0
    fcvt d1, s1
    fmul d0, d0, d1
    fadd d9, d9, d0                 ; from the middle of the body
    ldr w9, [sp]
    scvtf d11, w9
    movi d12, #0
    ldr w9, [sp, #8]
    scvtf d13, w9
    fsub d0, d11, d8                ; EyeOfEnder.signalTo: at most 12 blocks on, and 8 up
    fsub d1, d13, d10
    fmul d2, d0, d0
    fmul d3, d1, d1
    fadd d2, d2, d3
    fsqrt d2, d2
    fmov d3, #12.0
    fcmp d2, d3
    b.le 2f
    fdiv d0, d0, d2
    fmul d0, d0, d3
    fadd d11, d8, d0
    fdiv d1, d1, d2
    fmul d1, d1, d3
    fadd d13, d10, d1
    fmov d0, #8.0
    fadd d12, d9, d0
2:  LDU 0, U_LVL
    add x0, x0, #LVL_RNG
    mov w1, #5
    bl _lr_bound
    cmp w0, #0
    cset w25, gt
    LDU 0, U_LVL
    mov w1, #GE_projectile_shoot
    mov x2, #1
    mov x3, #0
    mov w4, #-1
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ge_post
    LDU 0, U_LVL
    ID 1, T_EYE
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_spawn
    cbz x0, 3f
    mov x26, x0
    str d11, [x26, #EY_TARGET]
    str d12, [x26, #EY_TARGET + 8]
    str d13, [x26, #EY_TARGET + 16]
    str wzr, [x26, #EY_LIFE]
    str w25, [x26, #EY_SURVIVE]
    mov w9, #1
    str w9, [x26, #EY_SET]
    stp xzr, xzr, [x26, #EN_VEL]
    str xzr, [x26, #EN_VEL + 16]
    mov x0, x26
    mov x1, x19
    mov w2, #0
    bl _proj_set_item
3:  bl Llevel_float
    FLT s1, F_0_33
    fmov s2, #0.5
    fsub s2, s2, s1
    fmul s0, s0, s2
    fadd s1, s1, s0
    fmov s0, #1.0
    ID 0, S_EYEFLY
    bl Lfeet
    mov x0, x19
    mov w1, #1
    bl Luse_up
    mov w0, #1
9:  LEAVE
; Leye_hurt(EN*, w1 type, s0 amount, x2 who) -> w0 0: nothing hurts it
Leye_hurt:
    mov w0, #0
    ret
; Leye_tick(EN*): EyeOfEnder.tick, updateDeltaMovement; tick_eyes, tick_summoned_eyes. Its trail and crumbs are particles.
Leye_tick:
    ENTER
    mov x19, x0
    ldr x20, [x19, #EN_LEVEL]
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    str w9, [x19, #EN_AGE]
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS + 16]
    stp d8, d9, [x19, #EN_PREV]
    str d10, [x19, #EN_PREV + 16]
    ldp d11, d12, [x19, #EN_VEL]
    ldr d13, [x19, #EN_VEL + 16]
    fadd d8, d8, d11
    fadd d9, d9, d12
    fadd d10, d10, d13
    stp d8, d9, [x19, #EN_POS]
    str d10, [x19, #EN_POS + 16]
    ldr w9, [x19, #EY_SET]
    cbz w9, 2f
    ldr d0, [x19, #EY_TARGET]
    ldr d1, [x19, #EY_TARGET + 8]
    ldr d2, [x19, #EY_TARGET + 16]
    fsub d0, d0, d8                 ; the way left, level
    fsub d2, d2, d10
    fmul d3, d0, d0
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    fmul d4, d11, d11               ; its speed, a little more of that way
    fmul d5, d13, d13
    fadd d4, d4, d5
    fsqrt d4, d4
    fsub d5, d3, d4
    DBL d6, Leye_k
    fmul d5, d5, d6
    fadd d4, d4, d5
    fmov d5, d12
    fmov d6, #1.0
    fcmp d3, d6
    b.pl 1f
    DBL d7, Leye_k + 8
    fmul d4, d4, d7
    fmul d5, d5, d7
1:  fsub d7, d9, d12                ; up to its height, or down
    fcmp d7, d1
    fneg d7, d6
    fcsel d7, d6, d7, mi
    fsub d7, d7, d5
    DBL d16, Leye_k + 16
    fmul d7, d7, d16
    fadd d5, d5, d7
    fdiv d4, d4, d3
    fmul d0, d0, d4
    fmul d2, d2, d4
    stp d0, d5, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL + 16]
2:  mov x0, x19
    bl _ent_moved
    ldr w9, [x19, #EY_LIFE]
    add w9, w9, #1
    str w9, [x19, #EY_LIFE]
    cmp w9, #80
    b.le 9f
    mov x0, x20
    ID 1, S_EYEEND
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
    ldr w9, [x19, #EY_SURVIVE]
    cbz w9, 4f
    add x0, x20, #LVL_RNG
    bl Leye_side
    fmov d11, d0
    add x0, x20, #LVL_RNG
    bl Leye_side
    fmov d13, d0
    mov x0, x20
    add x1, x19, #EN_STACK
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_drop
    cbz x0, 5f
    DBL d12, Leye_k + 24
    stp d11, d12, [x0, #EN_VEL]
    str d13, [x0, #EN_VEL + 16]
    str wzr, [x0, #EN_PICKUP]       ; it can be picked up at once
    b 5f
4:  mov x0, x20
    mov w1, #2003
    fcvtms w2, d8
    fcvtms w3, d9
    fcvtms w4, d10
    mov w5, #0
    bl _lvl_event
5:  ldr x0, [x19, #EN_STACK + SK_COMP]
    cbz x0, 6f
    str xzr, [x19, #EN_STACK + SK_COMP]
    bl _item_comp_release
6:  mov x0, x19
    bl _ent_remove
9:  LEAVE
; Leye_side(LR*) -> d0 nextDouble() * 0.2 - 0.1
Leye_side:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _lr_double
    DBL d1, Leye_k + 24
    fmul d0, d0, d1
    DBL d1, Leye_k + 32
    fsub d0, d0, d1
    ldp x29, x30, [sp], #16
    ret
.section __TEXT,__const
.p2align 3
Leye_k: .double 0.0025, 0.8, 0.015, 0.2, 0.1
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    nop
.globl _sg_nearest_stronghold       ; without structure.s there is none
.weak_definition _sg_nearest_stronghold
_sg_nearest_stronghold:
    mov w0, #0
    ret
.text
.p2align 2

; Lis_liquid(LVL*, w1-w3) -> w0 1 when the block is water or lava itself
Lis_liquid:
    BXENTER
    PK x19, w1, w2, w3
    GET x19
    mov w20, w0
    BEQB w20, water, 1f
    BEQB w20, lava, 1f
    mov w0, #0
    LEAVE
1:  mov w0, #1
    LEAVE

; an egg on a spawner: _trial_egg (trial.s)

; ================================================================ rockets, bottles, buckets

; A rocket set off on a block. In the air it only pulls a player who glides.
; entities/fireworks.rs launch_firework, boost_firework
Lu_rocket:
    ENTER
    mov w23, #0
    cbnz x21, 1f
    ldr x9, [x28, #U_PL]
    ldr w10, [x9, #PL_FLAGS]
    tst w10, #PF_GLIDE
    b.eq 9f
    bl _lead_let_go
    ldr x9, [x28, #U_PL]
    MOV32 w23, PLAYER_ID
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    b 2f
1:
    ldr w9, [x21, #HT_FACE]
    ADR x10, Lfaces
    add x10, x10, w9, uxtw #2
    ldrsb w11, [x10]
    ldrsb w12, [x10, #1]
    ldrsb w13, [x10, #2]
    MOV64 x9, 0x3fc3333333333333    ; 0.15
    fmov d6, x9
    ldp d0, d1, [x21, #HT_POINT]
    ldr d2, [x21, #HT_POINT+16]
    scvtf d3, w11
    fmul d3, d3, d6
    fadd d0, d0, d3
    scvtf d3, w12
    fmul d3, d3, d6
    fadd d1, d1, d3
    scvtf d3, w13
    fmul d3, d3, d6
    fadd d2, d2, d3
2:  ldr x0, [x28, #U_LVL]
    ID 1, T_ROCKET
    MOV32 w2, PLAYER_ID
    bl _proj_new
    mov x24, x0
    cbz x0, 9f
    mov x0, x19
    bl Lfireworks
    mov w2, w1
    mov w1, w0
    mov x0, x24
    mov w3, w23
    bl _proj_rocket
    mov x0, x24
    mov x1, x19
    mov w2, #0
    bl _proj_set_item
    mov x0, x19
    mov w1, #1
    bl Luse_up
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; A glass bottle: dragon's breath nearby first, then water. potions.rs use_potion_item
Lu_bottle:
    ENTER 96 + 8*32
    ; [sp] HT or box, [sp,#48] SK, [sp,#96] EN*[32]
    stp xzr, xzr, [sp, #48]         ; no stack yet
    stp xzr, xzr, [sp, #64]
    ldr x9, [x28, #U_PL]
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    MOV64 x10, 0x4002666668000000   ; half of 0.6F and 2
    fmov d3, x10
    fmov d4, #2.0
    fsub d5, d0, d3
    fsub d6, d1, d4
    fsub d7, d2, d3
    stp d5, d6, [sp]
    PLHEIGHT s6, x9
    fcvt d6, s6
    fadd d6, d1, d6
    fadd d6, d6, d4
    fadd d5, d0, d3
    stp d7, d5, [sp, #16]
    fadd d5, d2, d3
    stp d6, d5, [sp, #32]
    ldr x0, [x28, #U_LVL]
    mov x1, sp
    add x2, sp, #96
    mov w3, #32
    bl _ent_in_box
    add x24, sp, #96
    mov w25, w0
1:  cbz w25, 3f
    sub w25, w25, #1
    ldr x26, [x24], #8
    ldr w9, [x26, #EN_TYPE]
    ID 10, T_CLOUD
    cmp w9, w10
    b.ne 1b
    ldr w9, [x26, #PJ_FLAGS]
    tst w9, #PJF_BREATH
    b.eq 1b
    ldr s0, [x26, #PC_RADIUS]
    fmov s1, #0.5
    fsub s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
    str s0, [x26, #PC_RADIUS]
    ID 0, S_FILLBREATH
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lfeet
    mov w1, #GE_fluid_pickup
    bl Lge_player
    add x0, sp, #48
    ID 1, I_BREATH
    mov w2, #1
    bl _item_set
    b 5f
3:  mov x0, x21
    mov x1, sp
    bl Lbucket_ray
    cbz x0, 8f
    ldp w1, w2, [x0, #HT_X]
    ldr w3, [x0, #HT_Z]
    mov w24, w1
    mov w25, w2
    mov w26, w3
    ldr x0, [x28, #U_LVL]
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cmp w9, #1
    b.ne 8f
    ID 0, S_FILL
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lfeet
    mov w1, #GE_fluid_pickup
    mov w2, w24
    mov w3, w25
    mov w4, w26
    mov x5, #1
    bl Lge_block
    add x0, sp, #48
    ID 1, I_POTION
    mov w2, #1
    bl _item_set
    add x0, sp, #48
    CSTR x1, "minecraft:potion_contents"
    ADR x2, Lw_water
    mov x3, #0
    bl Lcomp_edit
5:  add x0, sp, #48
    bl Lfill_held
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lw_water(NW*): writer for Lcomp_edit: the contents of a water bottle
Lw_water:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    CSTR x1, "minecraft:potion_contents"
    bl _nbtw_begin
    ldr x0, [sp, #16]
    CSTR x1, "potion"
    CSTR x2, "minecraft:water"
    bl _nbtw_string
    ldr x0, [sp, #16]
    bl _nbtw_end
    ldp x29, x30, [sp], #32
    ret

; A water bottle poured on dirt makes mud. Every other potion is drunk, vitals.s. potions.rs use_water_bottle_on_block
Lu_potion:
    ENTER 16*EI_SIZE
    cbz x21, 9f
    ldr w9, [x21, #HT_FACE]
    cbz w9, 9f                      ; from below
    mov x0, #0
    mov x1, x19
    mov x2, sp
    bl _iu_potion
    cmn w0, #1
    b.ne 9f
    mov x0, x21
    bl Lmud
    cbz w0, 9f
    LEAVE
9:  mov w0, #0
    LEAVE
; Lmud(HT*, x19 SK*) -> w0 1 when it was a block that turns to mud
Lmud:
    mov x10, x0
    LDU 0, U_LVL
    BXENTER SK_SIZE
    mov x23, x19                    ; the held stack
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldp w1, w2, [x10, #HT_X]
    ldr w3, [x10, #HT_Z]
    PK x21, w1, w2, w3
    GET x21
    BLKOF w1, w0
    ID 0, G_MUD
    bl _tag_has
    cbz w0, 9f
    mov x0, x21
    ID 1, S_SPLASHING
    fmov s0, #1.0
    fmov s1, #1.0
    bl _bx_sound
    mov x0, sp
    ID 1, I_BOTTLE
    mov w2, #1
    bl _item_set
    mov x19, x23
    mov x0, sp
    bl Lfill_held
    mov w22, #10                    ; the places of five splashes, not drawn
1:  ldr x0, [x28, #BX_LVL]
    add x0, x0, #LVL_RNG
    bl _lr_double
    subs w22, w22, #1
    b.ne 1b
    mov x0, x21
    ID 1, S_EMPTY
    fmov s0, #1.0
    fmov s1, #1.0
    bl _bx_sound
    GEV0 x21, fluid_place
    DEFN w1, mud
    mov x0, x21
    mov w2, #(UPD_NEIGHBORS|UPD_CLIENTS)
    bl _bx_set
    mov w0, #1
9:  LEAVE

; A bucket. blockplace.s knows what it takes up and where it empties; this gives it the bucket's own ray, swaps
; the stack and lets the mob out. A milk bucket is drunk and powder snow placed like a block: 0.
; items/buckets.rs, blocks/dispenser.rs spawn_bucket_mob
Lu_bucket:
    ENTER 160
    ; [sp] UR, [sp,#48] HT, [sp,#96] SK, [sp,#128] SK the full bucket while its mob is let out
    stp xzr, xzr, [sp, #96]
    stp xzr, xzr, [sp, #112]
    mov x24, x21
    ID 9, I_BUCKET
    cmp w22, w9
    cset w25, eq                    ; an empty one also sees fluids
    b.ne 11f
    mov x0, x21
    add x1, sp, #48
    bl Lbucket_ray
    mov x24, x0
    b 1f
11: cbnz x24, 1f
    bl Lblock_ahead
    mov x24, x0
1:  cbz x24, 9f
    ldr x9, [x28, #U_PL]
    ldr w10, [x9, #PL_MODE]
    ldr w11, [x9, #PL_FLAGS]
    cmp w10, #GM_CREATIVE
    cset w12, eq
    cmp w10, #GM_ADVENTURE
    cset w3, lo                     ; UCF_BUILD
    ubfx w11, w11, #3, #1           ; PF_SNEAK
    orr w3, w3, w11, lsl #UCF_SNEAK
    orr w3, w3, w12, lsl #UCF_CREATIVE
    cmp w20, #0
    cset w13, ne
    orr w3, w3, w13, lsl #UCF_OFFHAND
    ldr x0, [x28, #U_LVL]
    mov x1, x24
    mov w2, w22
    ldr s0, [x9, #PL_YAW]
    mov x4, sp
    bl _use_bucket
    cmp w0, #USE_PASS
    b.eq 9f
    cmp w0, #USE_FAIL
    mov w0, #3
    b.eq 10f
    add x0, sp, #96
    ldr w1, [sp, #UR_ITEM]
    mov w2, #1
    bl _item_set
    cbz w25, 3f
    mov w1, #GE_fluid_pickup
    ldp w2, w3, [x24, #HT_X]
    ldr w4, [x24, #HT_Z]
    mov x5, #1
    bl Lge_block
    add x0, sp, #96
    bl Lfill_held
    b 8f
3:  ldp w1, w2, [sp, #UR_X]
    ldr w3, [sp, #UR_Z]
    ldr x0, [x28, #U_LVL]
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cbz w9, 31f                     ; it evaporated: nothing was placed
    mov w1, #GE_fluid_place
    ldp w2, w3, [sp, #UR_X]
    ldr w4, [sp, #UR_Z]
    mov x5, #1
    bl Lge_block
31: stp xzr, xzr, [sp, #128]
    stp xzr, xzr, [sp, #144]
    add x0, sp, #128
    mov x1, x19
    bl _item_copy
    bl Lcreative                    ; emptied: a creative player keeps it full
    cbnz w0, 4f
    mov x0, x19
    add x1, sp, #96
    bl _item_copy
4:  add x0, sp, #96
    bl _item_clear
    mov w0, w22
    CSTR x1, "_bucket"
    bl Lnamed_type                  ; water and lava name no entity
    mov w23, w0
    tbnz w0, #31, 7f
    ldp w1, w2, [sp, #UR_X]
    ldr w3, [sp, #UR_Z]
    mov w4, #0
    bl Ldrop_offset
    ldp w9, w10, [sp, #UR_X]
    ldr w11, [sp, #UR_Z]
    fmov d4, #0.5
    scvtf d1, w10
    fadd d1, d1, d0
    scvtf d0, w9
    fadd d0, d0, d4
    scvtf d2, w11
    fadd d2, d2, d4
    mov w0, w23
    mov w1, #RSN_BUCKET
    bl Lspawn_mob
    cbz x0, 7f
    mov x24, x0
    mov w0, w23
    bl _animal_ops_of
    cbz x0, 5f
    ldr x9, [x0, #AO_BUCKET]
    cbz x9, 5f
    mov x0, x24
    add x1, sp, #128
    blr x9
    b 7f
5:  mov w0, w23
    bl _passive_owns
    cbz w0, 7f
    ldr w9, [x24, #P_BITS]
    orr w9, w9, #PB_BUCKET          ; it stays
    str w9, [x24, #P_BITS]
7:  tbnz w23, #31, 71f
    mov w1, #GE_entity_place        ; also when none came out
    ldp w2, w3, [sp, #UR_X]
    ldr w4, [sp, #UR_Z]
    mov x5, #1
    bl Lge_block
71: add x0, sp, #128
    bl _item_clear
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
10: LEAVE

; ================================================================ the right click on a mob

; passive.s
.set P_VAR2, EN_DATA0+2
.set P_SND, EN_DATA0+3
.set P_COLOR, EN_DATA0+4
.set P_OWNER, EN_EXTRA
.set P_JUMPSPEED, EN_EXTRA+56       ; U_SPEED, U_JUMP of a horse
.set PB_TAME, 2
.set PB_OWNED, 64
.set BABY_AGE, -24000

; _iu_mob(EN*, w1 hand) -> w0 1 when what the player holds took the click: name tag, spawn egg of its own kind,
; golden apple on a zombie villager. Ask it before _passive_interact. Order of gm interact_mob
FN _iu_mob
    ENTER
    mov x21, x0
    mov w20, w1
    ADR x28, Liu
    ldr x9, [x28, #U_VT]
    cbz x9, 8f
    mov w0, w1
    bl Lhand
    mov x19, x0
    ldp w22, w9, [x0]
    cmp w9, #0
    b.le 8f
    ldr s0, [x21, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    ID 9, I_NAMETAG
    cmp w22, w9
    b.ne 1f
    mov x0, x21
    mov x1, x19
    bl _iu_set_name
    cbz w0, 8f                      ; a tag without a name
    ldr w9, [x21, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x21, #EN_FLAGS]
    b 7f
1:  cmp w22, #KINDS
    b.hs 8f
    ADR x9, Lkind
    ldrb w9, [x9, w22, uxtw]
    cmp w9, #KD_SPAWN
    b.ne 2f
    mov x0, x19
    bl Legg_type
    ldr w9, [x21, #EN_TYPE]
    cmp w0, w9
    b.ne 8f
    bl Lpeaceful_ok
    cbz w0, 8f
    mov x0, x21
    mov x1, x19
    bl Lbaby_of
    cbz x0, 8f
    b 7f
2:  ID 9, I_GAPPLE
    ldr w10, [x21, #EN_TYPE]
    ID 11, T_ZVILLAGER
    cmp w22, w9
    ccmp w10, w11, #0, eq
    b.ne 8f
    mov x0, x21
    ID 1, X_WEAKNESS
    bl _ent_effect
    tbnz w0, #31, 9f                ; without weakness the click is taken and nothing happens
    add x0, x21, #EN_RNG
    mov w1, #2401
    bl _lr_bound
    mov w9, #3600
    add w22, w0, w9
    ADR x9, _iu_cure_fn             ; who cures it
    ldr x9, [x9]
    cbz x9, 21f
    mov x0, x21
    blr x9
21: mov x0, x21
    mov w1, w22
    bl _hostile_cure
7:  mov x0, x19
    mov w1, #1
    bl Luse_up
9:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lbaby_of(EN *parent, const SK *egg) -> EN* or 0: a baby of a mob's own kind stands where it does and looks south.
; gm spawn_egg_offspring: no finalizeSpawn; it takes coat, wool and collar of its only parent
Lbaby_of:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w22, [x19, #EN_TYPE]
    mov w0, w22
    bl _passive_owns
    mov w23, w0
    mov w0, w22
    bl _animal_ops_of
    mov x24, #0
    cbz x0, 11f
    ldr x24, [x0, #AO_EGGBABY]
    cbnz x24, 2f
    cbz w23, 9f                     ; a kind without young
11: cbz w23, 1f
    ; squid, cod, salmon, bat and golem: only the squid of them has young
    mov w0, w22
    bl Lhas_young
    cbz w0, 9f
    b 2f
1:  mov w0, w22
    bl _hostile_has_young
    cbz w0, 9f
2:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w22
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_spawn
    mov x21, x0
    cbz x0, 9f
    stp xzr, xzr, [x21, #EN_YAW]    ; all eight angles
    stp xzr, xzr, [x21, #EN_PYAW]
    cbz x24, 21f
    mov x0, x21
    mov x1, x19
    blr x24
    b 8f
21: cbnz w23, 3f
    mov x0, x21
    mov x1, x19
    bl _hostile_egg_baby
    b 8f
3:  mov x0, x21
    bl _passive_new
    ldrb w9, [x19, #P_VAR]
    ID 10, T_RABBIT
    cmp w22, w10
    b.ne 31f
    mov x0, x21
    mov w1, w9
    bl _passive_rabbit_kind
    b 4f
31: strb w9, [x21, #P_VAR]
    ID 10, T_HORSE
    cmp w22, w10
    b.ne 4f
    ldrb w9, [x19, #P_VAR2]
    strb w9, [x21, #P_VAR2]
    add x9, x19, #P_JUMPSPEED       ; the module keeps no defaults for these two
    ldp x10, x11, [x9]
    add x9, x21, #P_JUMPSPEED
    stp x10, x11, [x9]
4:  ; the coin for the coat, though both sides show the same
    ADR x9, Lid
.irp t, T_PIG, T_COW, T_CHICKEN, T_CAT, T_WOLF
    ldr w10, [x9, #\t]
    cmp w22, w10
    b.eq 5f
.endr
    b 6f
5:  add x0, x19, #EN_RNG
    bl _lr_bool
6:  ID 9, T_SHEEP
    cmp w22, w9
    b.eq 61f
    ID 9, T_WOLF
    ID 10, T_CAT
    cmp w22, w9
    ccmp w22, w10, #4, ne
    b.ne 7f
    ldr w24, [x19, #P_BITS]
    tst w24, #PB_TAME
    b.eq 7f
    mov x0, x21
    mov w1, #1
    bl _passive_set_tame
    add x9, x19, #P_OWNER
    ldp x10, x11, [x9]
    add x9, x21, #P_OWNER
    stp x10, x11, [x9]
    ldr w9, [x21, #P_BITS]
    and w10, w24, #PB_OWNED
    orr w9, w9, w10
    str w9, [x21, #P_BITS]
61: ldr x0, [x19, #EN_LEVEL]        ; no recipe mixes a colour with itself, so the level tosses for it
    add x0, x0, #LVL_RNG
    bl _lr_bool
    ldrb w9, [x19, #P_COLOR]
    strb w9, [x21, #P_COLOR]
7:  ID 9, T_WOLF
    cmp w22, w9
    b.ne 71f
    add x0, x19, #EN_RNG            ; the pup's voice
    mov w1, #7
    bl _lr_bound
    strb w0, [x21, #P_SND]
71: mov x0, x21
    MOV32 w1, BABY_AGE
    bl _passive_set_age
8:  mov x0, x21
    mov x1, x20
    bl _iu_set_name
    mov x0, x21
    LEAVE
9:  mov x0, #0
    LEAVE

; Lhas_young(w0 type of passive.s) -> w0 1: species.rs can_be_a_baby. Leaf.
Lhas_young:
    ADR x9, Lid
    mov w10, w0
    mov w0, #0
.irp t, T_COD, T_SALMON, T_BAT, T_GOLEM
    ldr w11, [x9, #\t]
    cmp w10, w11
    b.eq 1f
.endr
    mov w0, #1
1:  ret

; ================================================================ what hostile.s asks for

; Lplaced: _hostile_place: the state a block takes from its neighbours, -1 when it cannot stay there
Lplaced:
    BXENTER
    PK x19, w1, w2, w3
    mov w1, w4
    mov x0, x19
    bl _bx_fromshapes
    mov w20, w0
    BSF w20, SF_AIR, 1f
    mov x0, x19                     ; a cactus only breaks on its next tick: ask canSurvive as well
    mov w1, w20
    bl _bx_survive
    cbz w0, 1f
    mov w0, w20
    LEAVE
1:  mov w0, #-1
    LEAVE

; vilfolk.s: {fn(EN *zombie villager) a player begins its cure, fn(EN *zombie villager, EN *the new villager)}, 0 = nothing
.globl _iu_cure_fn
.zerofill __DATA,__common,_iu_cure_fn,16,3
; Lcured(EN *zombie villager) -> w0 1: _hostile_cured: a villager stands in its place. ZombieVillager.finishConversion;
; zombie_villagers.rs cure_zombie_villager. Job, level, trades, gossip and what it wears: _iu_cure_fn.
Lcured:
    ENTER
    mov x19, x0
    ldr x20, [x0, #EN_LEVEL]
    add x0, x20, #LVL_RNG           ; its own angle, drawn and then replaced
    bl _lr_float
    mov x0, x20
    ID 1, T_VILLAGER
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_spawn
    mov x21, x0
    cbz x0, 9f
    mov x1, x20
    mov w2, #RSN_CONVERSION
    mov x3, #0
    bl _spawn_finalize_any
    ADR x9, _iu_cure_fn
    ldr x9, [x9, #8]
    cbz x9, 1f
    mov x0, x19
    mov x1, x21
    blr x9
1:  ldp x9, x10, [x19, #EN_YAW]
    stp x9, x10, [x21, #EN_YAW]
    ldp x9, x10, [x19, #EN_PYAW]
    stp x9, x10, [x21, #EN_PYAW]
    ldp x9, x10, [x19, #EN_VEL]
    ldr x11, [x19, #EN_VEL+16]
    stp x9, x10, [x21, #EN_VEL]
    str x11, [x21, #EN_VEL+16]
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x21, #EN_FLAGS]
    and w11, w9, #EF2_PERSIST
    orr w10, w10, w11
    str w10, [x21, #EN_FLAGS]
    tst w9, #EF2_BABY
    MOV32 w1, BABY_AGE
    csel w1, w1, wzr, ne
    mov x0, x21
    bl _passive_set_age
    mov x0, x19                     ; a named one keeps its name
    mov x1, x21
    bl _name_copy
    mov x0, x21
    ID 1, X_NAUSEA
    mov w2, #0
    mov w3, #200
    mov w4, #6
    bl _ent_add_effect
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    mov x0, x20
    mov w1, #1027
    mov w5, #0
    bl _lvl_event
    mov x0, x19
    bl _ent_remove
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

.include "leadweak.inc"

.set IU_HORN, 1
.include "enchweak.inc"
