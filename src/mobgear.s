; What mobs wear and hold: the chances that it drops, the drops of a death, and taking better things off the ground.
; Main thread only. The manual is docs/PARITY-mobgear.md.
; Ported from reference/horizon/crates: horizon-client/src/mobs/drops.rs (drop_chance, finish_death, slot_chance),
; mobs/finalize.rs (set_drop_chance), mobs/equip.rs, mobs/enderman.rs (carried_block_*), entity_nbt.rs (drop_chances),
; horizon-gameplay/src/mob_looting.rs, horizon-world/src/loot.rs (equipment_drop_chance).
;
;   _gear_init()                                     after _mobench_init and _loot_init. Safe to call again
;   _gear_chance(EN*, w1 slot) -> s0                  the chance a slot drops; above 1 it drops whole, whoever killed it
;   _gear_set_chance(EN*, w1 slot, s0)                stores one, saved as drop_chances
;   _gear_drop(LVL*, EN*, x2 attacker, w3 1 by a player)   a death, between the loot table and the experience
;   _gear_equip(EN*, const SK*) -> w0                 the mob takes it if it is of use: how many of the stack, 0 none
;   _gear_tick(LVL*)                                 once a tick: mobs that pick things up look around them
;
; Slots: 0 main hand, 1 off hand, 2 feet, 3 legs, 4 chest, 5 head (EN_EQUIP), 6 body, 7 saddle (the animals' own).
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "advance.inc"
.include "ge.inc"
.set IE_BITS, EN_DATA0+4        ; itement.s: u32 1 IE_THROWER is set
.set IE_THROWER, EN_EXTRA       ; as EN_UUID
.comm _passive_player_uuid,16,3 ; passive.s
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
; LC of loot.s, as survive.s repeats it: what an enderman carried
.set LC_LEVEL, 0
.set LC_POS, 8
.set LC_STATE, 44
.set LC_TOOL, 48
.set LC_FLAGS, 72
.set LC_THIS, 80
.set LC_SEQS, 144
.set LC_SIZE, 160
.set LCF_POS, 1
.set LT_SIZE, 48                ; LE of loot.s

.set NW_BUF, 0                  ; nbt.s
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_FLOAT, 5
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set PLAYER_ID, 0x7fffffff      ; EN_OWNER of what belongs to the local player
.set HD_FLAGS, EN_DATA0+8       ; hostile.s
.set HDF_LOOT, 16               ; CanPickUpLoot
.set HD_A, EN_DATA0             ; an enderman: the state it carries, 0 none
.set ME_ENDERMAN, 6             ; mobench.s
.set DEFAULT_CHANCE, 0x3dae147b ; 0.085f, drops.rs DEFAULT_DROP_CHANCE
.set NEAR, 64                   ; entities looked at around one mob

; What an entity type is here, by type id
.set K_ZOMBIE, 1                ; zombie, husk, drowned, frostbite, zombie_villager
.set K_SKEL, 2                  ; the skeletons
.set K_ZPIG, 4                  ; zombified_piglin
.set K_BRUTE, 8                 ; piglin_brute
.set K_DROWNED, 16
.set K_WSKEL, 32                ; wither_skeleton
.set K_RAIDER, 64
.set K_VEX, 128
.set K_TAKES, K_ZOMBIE|K_SKEL|K_ZPIG|K_BRUTE    ; whose pick-up ends in the mob wearing it

; mg: what init looked up
.set MG_LOOTING, 0              ; f32[2] base and per level above the first
.set MG_TPREF, 8                ; i32[3] tags of preferred weapons: skeletons, drowned, frostbite
.set MG_TSPEAR, 20
.set MG_TEGG, 24
.set MG_TDISLIKE, 28
.set MG_IBANNER, 32             ; items
.set MG_IINK, 36
.set MG_IGAXE, 40
.set MG_INAUT, 44
.set MG_IAXE, 48
.set MG_ETENDER, 52             ; entity types
.set MG_ETITEM, 56
.set MG_READY, 60
.set MG_SIZE, 64
.zerofill __DATA,__bss,mg,MG_SIZE,3
.zerofill __DATA,__bss,mg_kind,256,3    ; u8 K_* by entity type
.zerofill __DATA,__bss,mg_pref,256,3    ; u8 1 + index into MG_TPREF by entity type, 0 none

.section __TEXT,__const
; EQUIPMENT_SLOTS of loot.rs, 9 bytes each
mg_slots:
    .ascii "mainhand\0", "offhand\0\0", "feet\0\0\0\0\0", "legs\0\0\0\0\0"
    .ascii "chest\0\0\0\0", "head\0\0\0\0\0", "body\0\0\0\0\0", "saddle\0\0\0"
; IT_EQSLOT -> slot, 255 = body and saddle, which nobody here puts on (equip.rs slot_for)
mg_eq:  .byte 0, 2, 3, 4, 5, 255, 1, 255, 0
; name, K_*, 1 + preferred weapons
.macro KIND name, k, pref=0
    .asciz "minecraft:\name"
    .byte \k, \pref
.endm
mg_types:
    KIND zombie, K_ZOMBIE
    KIND husk, K_ZOMBIE
    KIND drowned, K_ZOMBIE|K_DROWNED, 2
    KIND frostbite, K_ZOMBIE, 3
    KIND zombie_villager, K_ZOMBIE
    KIND skeleton, K_SKEL, 1
    KIND stray, K_SKEL, 1
    KIND bogged, K_SKEL, 1
    KIND parched, K_SKEL, 1
    KIND wither_skeleton, K_SKEL|K_WSKEL
    KIND zombified_piglin, K_ZPIG
    KIND piglin_brute, K_BRUTE
    KIND pillager, K_RAIDER
    KIND vindicator, K_RAIDER
    KIND evoker, K_RAIDER
    KIND illusioner, K_RAIDER
    KIND witch, K_RAIDER
    KIND ravager, K_RAIDER
    KIND vex, K_VEX
    .byte 0
.text
.p2align 2

.macro MG w, off                ; one word of mg. Clobbers x16
    ADR x16, mg
    ldr \w, [x16, #\off]
.endm

; _gear_init(): ids, tags, and what Looting adds
FN _gear_init
    ENTER 224
    ADR x28, mg
    .macro LOOKUP fn, off, name
        CSTR x0, "minecraft:\name"
        bl \fn
        str w0, [x28, #\off]
    .endm
    .macro TAGOF off, name
        mov w0, #1
        CSTR x1, "minecraft:\name"
        bl _tag_find
        str w0, [x28, #\off]
    .endm
    LOOKUP _item_find, MG_IBANNER, "white_banner"
    LOOKUP _item_find, MG_IINK, "glow_ink_sac"
    LOOKUP _item_find, MG_IGAXE, "golden_axe"
    LOOKUP _item_find, MG_INAUT, "nautilus_shell"
    LOOKUP _item_find, MG_IAXE, "diamond_axe"
    LOOKUP _ent_find, MG_ETENDER, "enderman"
    LOOKUP _ent_find, MG_ETITEM, "item"
    TAGOF MG_TPREF, "skeleton_preferred_weapons"
    TAGOF MG_TPREF+4, "drowned_preferred_weapons"
    TAGOF MG_TPREF+8, "frostbite_preferred_weapons"
    TAGOF MG_TSPEAR, "spears"
    TAGOF MG_TEGG, "eggs"
    TAGOF MG_TDISLIKE, "wither_skeleton_disliked_weapons"
    ADR x19, mg_types
1:  ldrb w9, [x19]
    cbz w9, 2f
    mov x0, x19
    bl _ent_find
    mov w20, w0
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    ldrb w10, [x19, #1]
    ldrb w11, [x19, #2]
    add x19, x19, #3
    cmp w20, #256                   ; a type this game does not have
    b.hs 1b
    ADR x9, mg_kind
    strb w10, [x9, w20, uxtw]
    ADR x9, mg_pref
    strb w11, [x9, w20, uxtw]
    b 1b
2:  ; enchantment/looting: effects, minecraft:equipment_drops, a linear value added for the attacker's level
    CSTR x0, "enchantment/looting"
    mov x1, sp
    bl _json_file
    mov x21, x0
    CSTR x1, "effects|minecraft:equipment_drops|0|effect|value|base"
    bl mg_number
    str s0, [x28, #MG_LOOTING]
    CSTR x1, "effects|minecraft:equipment_drops|0|effect|value|per_level_above_first"
    bl mg_number
    str s0, [x28, #MG_LOOTING+4]
    mov w9, #1
    str w9, [x28, #MG_READY]
    LEAVE
; mg_number(x21 text or 0, [sp] its length, x1 path) -> s0, 0 when it is not there. Part of _gear_init's frame
mg_number:
    mov x2, x1
    ldr x1, [sp]
    add x3, sp, #32
    stp x29, x30, [sp, #-16]!
    movi d0, #0
    cbz x21, 1f
    mov x0, x21
    bl _json_find
    movi d0, #0
    cmp w0, #1
    b.ne 1f
    ldr w9, [sp, #16+32+JV_TYPE]
    cmp w9, #'n'
    b.ne 1f
    ldp x1, x2, [sp, #16+32+JV_PTR]
    cmp x2, #30
    b.hi 1f
    add x0, sp, #16+128
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #16+128
    mov x1, #0
    bl _strtod
    fcvt s0, d0
1:  ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- chances

; mg_recorded(EN*, w1 slot, x2 NV[2]) -> w0 1 when the mob has chances of its own, s0 the slot's: entity_nbt.rs 2613,
; the default where the compound names no float
mg_recorded:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w19, w1
    mov x20, x2
    CSTR x1, "drop_chances"
    bl _entsave_nbt
    mov w9, w0
    MOV32 w10, DEFAULT_CHANCE
    fmov s0, w10
    mov w0, #0
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    add x0, x20, #NV_SIZE
    mov x1, x20
    ADR x2, mg_slots
    mov w9, #9
    umaddl x2, w19, w9, x2
    bl _nbtr_get
    cmp w0, #TAG_FLOAT
    MOV32 w10, DEFAULT_CHANCE
    fmov s0, w10
    b.ne 1f
    add x0, x20, #NV_SIZE
    bl _nbtr_num
    fcvt s0, d0
1:  mov w0, #1
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _gear_chance(EN*, w1 slot) -> s0: the recorded chance, or what the game's ways of giving things leave: a captain's
; banner, saddles and body armour always drop, a vex never drops its sword. drops.rs drop_chance
FN _gear_chance
    ENTER 2*NV_SIZE
    mov x19, x0
    mov w20, w1
    mov x2, sp
    bl mg_recorded
    cbnz w0, 9f
    cmp w20, #6
    b.hs 7f
    ldr w9, [x19, #EN_TYPE]
    cmp w9, #256
    b.hs 9f
    ADR x10, mg_kind
    ldrb w10, [x10, w9, uxtw]
    cbz w20, 1f
    cmp w20, #5
    b.ne 9f
    tbz w10, #6, 9f                 ; K_RAIDER
    add x9, x19, #EN_EQUIP+5*SK_SIZE
    ldp w9, w10, [x9]
    MG w11, MG_IBANNER
    cmp w9, w11
    ccmp w10, #0, #4, eq
    b.le 9f
7:  fmov s0, #2.0
    b 9f
1:  tbz w10, #7, 9f                 ; K_VEX
    movi d0, #0
9:  LEAVE

; _gear_set_chance(EN*, w1 slot, s0 chance): Mob.setDropChance. The first one a mob stores keeps what the rules above
; answer for the things it already has. Written in slot order without the default ones. finalize.rs set_drop_chance,
; entity_nbt.rs 1919. When every chance is the default again nothing is kept, as after saving and loading
.set GS_NV, NW_SIZE             ; NV[2]
.set GS_C, GS_NV+2*NV_SIZE      ; f32[8]
.set GS_SIZE, GS_C+32
FN _gear_set_chance
    ENTER GS_SIZE
    mov x19, x0
    mov w20, w1
    fmov s8, s0
    mov w21, #0
    add x22, sp, #GS_C
1:  mov x0, x19
    mov w1, w21
    add x2, sp, #GS_NV
    bl mg_recorded
    cbnz w0, 2f
    cmp w21, #6                     ; the animals keep body and saddle elsewhere
    b.hs 2f
    add x9, x19, #EN_EQUIP
    add x9, x9, x21, lsl #5
    ldr w9, [x9, #SK_COUNT]
    cmp w9, #0
    b.le 2f
    mov x0, x19
    mov w1, w21
    bl _gear_chance
2:  cmp w21, w20
    fcsel s0, s8, s0, eq
    str s0, [x22, w21, uxtw #2]
    add w21, w21, #1
    cmp w21, #8
    b.lo 1b
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov w21, #0
    mov w23, #0                     ; how many are written
    ADR x24, mg_slots
3:  ldr s0, [x22, w21, uxtw #2]
    MOV32 w9, DEFAULT_CHANCE
    fmov s1, w9
    fcmp s0, s1
    b.eq 4f
    mov x0, sp
    mov x1, x24
    bl _nbtw_float
    add w23, w23, #1
4:  add x24, x24, #9
    add w21, w21, #1
    cmp w21, #8
    b.lo 3b
    mov x0, sp
    bl _nbtw_end
    mov x25, #0
    cbz w23, 5f
    add x25, sp, #GS_NV
    mov x0, x25
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
5:  mov x0, x19
    CSTR x1, "drop_chances"
    mov x2, x25
    bl _entsave_tag
    mov x0, sp
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- death

; _gear_drop(LVL*, EN*, x2 attacker: EN*, 1 the player, 0 nobody, w3 1 a player killed it): Mob.dropCustomDeathLoot.
; Each slot in order: its chance with Looting, one float of the mob's random, wear for what is not preserved.
; drops.rs finish_death. Only after the loot table was rolled (mob loot on, no baby animal): the caller's gate
FN _gear_drop
    ENTER LC_SIZE+LT_SIZE+SK_SIZE
    mov x19, x1
    mov x20, x0
    mov w21, w3
    ldr x9, [x19, #EN_AI]           ; things that are no mobs (armor stands) have their own ways
    cbz x9, 9f
    MG w9, MG_READY
    cbz w9, 9f
    ; Looting counts for a player only (the effect's requirement), in the main hand, also through an arrow
    movi d9, #0
    cbz x2, 2f
    cmp x2, #1
    b.eq 1f
    ldr w9, [x2, #EN_OWNER]
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    b.ne 2f
1:  ADR x9, _ent_g
    ldr x9, [x9, #G_INV]
    cbz x9, 2f
    ldr w10, [x9, #IV_SELECTED]
    add x0, x9, x10, lsl #5
    ldr w10, [x0, #SK_COUNT]
    cmp w10, #0
    b.le 2f
    CSTR x1, "minecraft:looting"
    bl _item_ench_level
    cmp w0, #0
    b.le 2f
    ADR x9, mg
    ldp s0, s1, [x9, #MG_LOOTING]
    sub w0, w0, #1
    scvtf s2, w0
    fmul s1, s1, s2
    fadd s9, s0, s1
2:  mov w22, #0
    add x23, x19, #EN_EQUIP
3:  mov x0, x19
    mov w1, w22
    bl _gear_chance
    fcmp s0, #0.0
    b.eq 7f                         ; such a slot is not even asked
    fmov s1, #1.0
    fcmp s0, s1
    cset w24, gt                    ; preserved, by the chance before Looting
    fadd s8, s0, s9
    ldr w9, [x23, #SK_COUNT]
    cmp w9, #0
    b.le 7f
    mov x0, x23
    CSTR x1, "minecraft:vanishing_curse"
    bl _item_ench_level
    cmp w0, #0
    b.gt 7f
    orr w9, w21, w24
    cbz w9, 7f
    add x0, x19, #EN_RNG
    bl _lr_float
    fcmp s0, s8
    b.ge 7f
    mov x0, x23
    bl _item_damageable
    cbz w0, 5f
    mov x0, x23
    bl _item_maxdmg
    mov w25, w0
    cbnz w24, 4f
    sub w1, w25, #3
    cmp w1, #1
    csinc w1, w1, wzr, gt
    add x0, x19, #EN_RNG
    bl _lr_bound
    add w1, w0, #1
    add x0, x19, #EN_RNG
    bl _lr_bound
    sub w9, w25, w0
    str w9, [x23, #SK_DAMAGE]
4:  ldr w9, [x23, #SK_DAMAGE]       ; worn through: it is gone
    cmp w25, #0
    ccmp w9, w25, #8, gt
    b.ge 6f
5:  mov x0, x20
    mov x1, x23
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_drop
6:  mov x0, x23
    bl _item_clear
7:  add x23, x23, #SK_SIZE
    add w22, w22, #1
    cmp w22, #6
    b.lo 3b
    ; Enderman.dropCustomDeathLoot: its block, broken with a Silk Touch axe
    ldr w9, [x19, #EN_TYPE]
    MG w10, MG_ETENDER
    cmp w9, w10
    b.ne 9f
    ldr w22, [x19, #HD_A]
    cmp w22, #0
    b.le 9f
    add x23, sp, #LC_SIZE+LT_SIZE
    stp xzr, xzr, [x23]
    stp xzr, xzr, [x23, #16]
    mov x0, x23
    MG w1, MG_IAXE
    mov w2, #1
    bl _item_set
    mov x0, x23
    add x1, x19, #EN_RNG
    movi d0, #0                     ; this provider asks no difficulty
    mov w2, #ME_ENDERMAN
    bl _mobench
    mov x0, sp
    bl _loot_ctx_init
    str x20, [sp, #LC_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    frintm d0, d0                   ; the roll is at the block it died in
    frintm d1, d1
    frintm d2, d2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [sp, #LC_POS]
    str d2, [sp, #LC_POS+16]
    str w22, [sp, #LC_STATE]
    str x23, [sp, #LC_TOOL]
    mov w9, #LCF_POS
    str w9, [sp, #LC_FLAGS]
    add x0, sp, #LC_SIZE
    mov x1, x19
    bl _loot_entity
    add x9, sp, #LC_SIZE
    str x9, [sp, #LC_THIS]
    bl _sv_seqs
    str x0, [sp, #LC_SEQS]
    mov x0, sp
    ADR x1, mg_emit
    mov x2, x19
    bl _loot_block
    mov x0, x23
    bl _item_clear
9:  LEAVE
; mg_emit(EN*, const SK*): falls where it died
mg_emit:
    ldp w9, w10, [x1]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.le 1f
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr x0, [x0, #EN_LEVEL]
    b _ent_drop
1:  ret

; ---------------------------------------------------------------- taking things

; mg_allowed(const SK*, w1 entity type) -> w0 0 when the stack's own minecraft:equippable leaves the type out: one id, a
; #tag, or a list of both. The items' own components name nobody but for body armour and saddles. equip.rs allows
mg_allowed:
    ENTER 2*NV_SIZE+NI_SIZE+128
    mov w20, w1
    CSTR x1, "minecraft:equippable"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 8f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "allowed_entities"
    bl _nbtr_get
    cbz w0, 8f
    cmp w0, #TAG_LIST
    b.eq 1f
    add x0, sp, #NV_SIZE
    bl mg_holds
    b 9f
1:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_iter
2:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #NV_SIZE
    bl mg_holds
    cbz w0, 2b
    b 9f
8:  mov w0, #1
9:  LEAVE
; mg_holds(const NV*, w20 type) -> w0 1: this id or #tag means the type. Uses the 128 bytes of mg_allowed's frame
mg_holds:
    add x1, sp, #2*NV_SIZE+NI_SIZE
    stp x29, x30, [sp, #-32]!
    str x21, [sp, #16]
    mov x21, x1
    add x1, x21, #16                ; room for the namespace
    mov x2, #112
    bl _nbtr_str
    cmp x0, #0
    b.le 7f
    add x0, x21, #16
    ldrb w9, [x0]
    cmp w9, #'#'
    b.ne 1f
    add x0, x0, #1
    bl mg_named
    mov x1, x0
    mov w0, #2                      ; entity types
    bl _tag_find
    mov w1, w20
    bl _tag_has
    b 8f
1:  bl mg_named
    bl _ent_find
    cmp w0, w20
    cset w0, eq
    b 8f
7:  mov w0, #0
8:  ldr x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; mg_named(x0 cstr with ten bytes of room before it) -> x0 with "minecraft:" when it names no namespace
mg_named:
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    mov w1, #':'
    bl _strchr
    mov x9, x0
    ldr x0, [sp, #16]
    cbnz x9, 1f
    sub x0, x0, #10
    MOV64 x9, 0x66617263656e696d    ; "minecraf"
    str x9, [x0]
    mov w9, #0x3a74                 ; "t:"
    strh w9, [x0, #8]
1:  ldp x29, x30, [sp], #32
    ret

; mg_enchants(const SK*) -> w0 how many enchantments it has
mg_enchants:
    ENTER 2*NV_SIZE+NI_SIZE
    mov w19, #0
    CSTR x1, "minecraft:enchantments"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 9f
    add x0, sp, #2*NV_SIZE
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 9f
    add w19, w19, #1
    b 1b
9:  mov w0, w19
    LEAVE

; mg_equal(x0 const SK *new, x1 const SK *current) -> w0: Mob.canReplaceEqualItem: more enchantments, then less damage,
; then a name of its own. equip.rs can_replace_equal_item
mg_equal:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    bl mg_enchants
    mov w21, w0
    mov x0, x20
    bl mg_enchants
    cmp w21, w0
    b.ne 1f
    ldr w9, [x20, #SK_DAMAGE]
    ldr w10, [x19, #SK_DAMAGE]
    cmp w9, w10
    b.ne 1f
    mov x0, x19
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 9f
    mov x0, x20
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #0
    cset w0, eq
    b 9f
1:  cset w0, gt
9:  LEAVE

; mg_worn(x0 const SK*, w1 slot) -> s0 armor, s1 toughness it gives there: 0 in a slot that is not its item's own
mg_worn:
    ldr w9, [x0]
    ADR x10, _ent_g
    ldr x10, [x10, #G_ITEMS]
    add x10, x10, x9, lsl #6
    ldrb w9, [x10, #IT_EQSLOT]
    ADR x11, mg_eq
    ldrb w9, [x11, w9, uxtw]
    movi d0, #0
    movi d1, #0
    cmp w9, w1
    b.ne 1f
    ldp s0, s1, [x10, #IT_ARMOR]
1:  ret

; mg_replace(x0 EN*, x1 const SK *new, w2 slot) -> w0 1: it beats what the mob has there. mob_looting.rs can_replace,
; equip.rs compare_armor and compare_weapons. Both sides start from the mob's own value, which cancels out
mg_replace:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    add x22, x19, #EN_EQUIP
    add x22, x22, x21, lsl #5
    ldr w9, [x22, #SK_COUNT]
    cmp w9, #0
    b.le 8f
    ldr w23, [x19, #EN_TYPE]
    ADR x9, mg_kind
    ldrb w9, [x9, w23, uxtw]
    tbz w9, #4, 1f                  ; a drowned never parts with a nautilus shell
    ldr w9, [x22, #SK_ITEM]
    MG w10, MG_INAUT
    cmp w9, w10
    b.eq 7f
1:  cbz w21, 3f
    cmp w21, #1                     ; the off hand is never replaced
    b.eq 7f
    mov x0, x22
    CSTR x1, "minecraft:binding_curse"
    bl _item_ench_level
    cmp w0, #0
    b.gt 7f
    mov x0, x20
    mov w1, w21
    bl mg_worn
    fmov s2, s0
    fmov s3, s1
    mov x0, x22
    bl mg_worn
    fcmp s2, s0
    b.ne 2f
    fcmp s3, s1
    b.ne 2f
    b 6f
2:  cset w0, gt
    LEAVE
3:  ADR x9, mg_pref
    ldrb w9, [x9, w23, uxtw]
    cbz w9, 5f
    ADR x10, mg+MG_TPREF-4
    ldr w24, [x10, w9, uxtw #2]
    mov w0, w24
    ldr w1, [x20, #SK_ITEM]
    bl _tag_has
    mov w25, w0
    mov w0, w24
    ldr w1, [x22, #SK_ITEM]
    bl _tag_has
    cmp w25, w0                     ; only one of them is what it likes
    b.ne 2b
5:  ADR x10, _ent_g
    ldr x10, [x10, #G_ITEMS]
    ldr w9, [x20, #SK_ITEM]
    add x9, x10, x9, lsl #6
    ldr s0, [x9, #IT_ATKDMG]
    ldr w9, [x22, #SK_ITEM]
    add x9, x10, x9, lsl #6
    ldr s1, [x9, #IT_ATKDMG]
    fcmp s0, s1
    b.ne 2b
6:  mov x0, x20
    mov x1, x22
    bl mg_equal
    LEAVE
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; _gear_equip(EN*, const SK*) -> w0 how many of the stack it took, 0 = no use for it: Mob.equipItemIfPossible.
; What it had there falls by the slot's chance; the new thing always drops when it dies, and it never despawns.
; mob_looting.rs equip_item_if_possible
FN _gear_equip
    ENTER SK_SIZE+2*NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl _item_eqslot
    ADR x9, mg_eq
    ldrb w21, [x9, w0, uxtw]
    cmp w21, #255
    b.eq 8f
    mov x0, x20
    ldr w1, [x19, #EN_TYPE]
    bl mg_allowed
    cbz w0, 8f
    mov x0, x19
    mov x1, x20
    mov w2, w21
    bl mg_replace
    cmp w21, #2
    b.lo 1f
    cbnz w0, 2f
    mov w21, #0                     ; armour that beats nothing goes into an empty hand
    ldr w9, [x19, #EN_EQUIP+SK_COUNT]
    cmp w9, #0
    cset w0, le
1:  cbz w0, 8f
2:  ldr w22, [x20, #SK_COUNT]
    cmp w22, #1
    csinc w22, w22, wzr, gt         ; a hand takes the stack
    cmp w21, #2
    csinc w22, w22, wzr, lo         ; an armour slot one item
    add x23, x19, #EN_EQUIP
    add x23, x23, x21, lsl #5
    mov w24, #0                     ; 1: what was there falls
    ldr w9, [x23, #SK_COUNT]
    cmp w9, #0
    b.le 3f
    mov x0, x19
    mov w1, w21
    add x2, sp, #SK_SIZE
    bl mg_recorded                  ; stored_drop_chance: the plain default without one
    fmov s8, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    MOV32 w9, 0x3dcccccd            ; 0.1
    fmov s1, w9
    fsub s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
    fcmp s0, s8
    cset w24, mi
3:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp                      ; the old one waits here
    mov x1, x23
    bl _item_move
    mov x0, x23
    mov x1, x20
    bl _item_copy
    str w22, [x23, #SK_COUNT]
    mov x0, x19
    mov w1, w21
    fmov s0, #2.0
    bl _gear_set_chance
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    cbz w24, 4f
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_drop
4:  ldr x0, [x19, #EN_LEVEL]        ; LivingEntity.onEquipItem
    mov w1, #GE_equip
    mov x2, x19
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ge_post
    mov x0, sp
    bl _item_clear
    mov w0, w22
    LEAVE
8:  mov w0, #0
    LEAVE

; mg_wants(x19 EN*, w1 item) -> w0 1: Mob.wantsToPickUp and canHoldItem of its species. equip.rs wants_to_pick_up
mg_wants:
    stp x29, x30, [sp, #-32]!
    stp x20, x21, [sp, #16]
    mov w20, w1
    ldr w9, [x19, #EN_TYPE]
    ADR x10, mg_kind
    ldrb w21, [x10, w9, uxtw]
    tbz w21, #3, 1f                 ; a brute: a golden axe
    MG w9, MG_IGAXE
    cmp w20, w9
    b.ne 7f
1:  mov w9, #(K_SKEL|K_DROWNED)
    tst w21, w9
    b.eq 2f
    MG w0, MG_TSPEAR
    mov w1, w20
    bl _tag_has
    cbnz w0, 7f
2:  tbz w21, #0, 3f                 ; a zombie: no glow ink
    MG w9, MG_IINK
    cmp w20, w9
    b.eq 7f
3:  mov w9, #(K_ZOMBIE|K_ZPIG)      ; a baby that rides leaves eggs alone
    tst w21, w9
    b.eq 4f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 4f                  ; EF2_BABY
    MG w0, MG_TEGG
    mov w1, w20
    bl _tag_has
    cbz w0, 4f
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbnz w0, 7f
4:  tbz w21, #5, 5f                 ; a wither skeleton
    MG w0, MG_TDISLIKE
    mov w1, w20
    bl _tag_has
    cbnz w0, 7f
5:  mov w0, #1
    b 8f
7:  mov w0, #0
8:  ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _gear_tick(LVL*): the looting part of Mob.aiStep, once per mob. mob_looting.rs tick_mob_looting
FN _gear_tick
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    MG w10, MG_READY
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.eq 1f
    ADR x1, mg_looter
    mov x2, x0
    b _ent_each
1:  ret
; mg_looter(EN*, LVL*): most entities leave at once
mg_looter:
    ldp w9, w10, [x0, #EN_TYPE]     ; EN_FLAGS
    cmp w9, #256
    b.hs 1f
    ADR x11, mg_kind
    ldrb w11, [x11, w9, uxtw]
    tst w11, #K_TAKES
    b.eq 1f
    ldr w12, [x0, #HD_FLAGS]
    tst w12, #HDF_LOOT
    b.eq 1f
    MOV32 w12, (EF2_ALIVE|EF2_REMOVED|EF2_REMOTE)
    and w10, w10, w12
    cmp w10, #EF2_ALIVE
    b.eq mg_look
1:  ret
mg_look:
    ENTER 48+NEAR*8
    mov x19, x0
    mov x20, x1
    BOXOF x19
    fmov d6, #1.0                   ; Mob.ITEM_PICKUP_REACH: 1, 0, 1
    fsub d0, d0, d6
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d5, d5, d6
    STBOX sp
    mov x0, x20
    mov x1, sp
    add x2, sp, #48
    mov w3, #NEAR
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x23, [x22], #8
    ldp w9, w10, [x23, #EN_TYPE]
    MG w11, MG_ETITEM
    cmp w9, w11
    b.ne 1b
    MOV32 w11, (EF2_REMOVED|EF2_REMOTE)
    tst w10, w11
    b.ne 1b
    ldr w9, [x23, #EN_PICKUP]
    cmp w9, #0
    b.gt 1b
    ldp w1, w10, [x23, #EN_STACK]
    cmp w10, #0
    b.le 1b
    bl mg_wants
    cbz w0, 1b
    mov x0, x19
    add x1, x23, #EN_STACK
    bl _gear_equip
    cbz w0, 1b
    mov w24, w0
    ldr w9, [x23, #IE_BITS]         ; LivingEntity.onItemPickup: the player threw it. The stack is still whole then
    tbz w9, #0, 3f
    ldr x9, [x23, #IE_THROWER]
    ldr x10, [x23, #(IE_THROWER+8)]
    GOT x11, _passive_player_uuid
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 3f
    mov w0, #TR_THROWN_ITEM_PICKED_UP_BY_ENTITY
    add x1, x23, #EN_STACK
    mov x2, x19
    bl _adv_item_entity
3:  ldr w9, [x23, #EN_STACK+SK_COUNT]
    subs w9, w9, w24
    b.le 2f
    str w9, [x23, #EN_STACK+SK_COUNT]
    b 1b
2:  mov x0, x23
    bl _ent_remove
    b 1b
9:  LEAVE
.include "advweak.inc"
.include "sculkweak.inc"
