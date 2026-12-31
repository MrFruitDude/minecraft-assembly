; An armor stand's own tags: Small, ShowArms, NoBasePlate, Invisible, Marker, DisabledSlots and Pose, read when it is
; summoned or loaded and written when its chunk is saved. entsave.s does everything a stand shares with other entities.
; Ported from reference/horizon crates/horizon-client/src/entity_nbt.rs (armor_stand_from_nbt, armor_stand_to_nbt) and
; entities.rs (ArmorStand::POSE_KEYS, DEFAULT_POSE); the sizes are remote.s's rows for armor_stand.
;
; And how it stands and breaks: it never suffocates, burns or drowns like a mob; a first hit makes it wobble, a second one
; within five ticks breaks it (_stand_hurt); a marker or one without gravity is moved by nothing (_stand_tick). A right
; click gives it what the hand holds, or takes what it wears (_stand_use).
; g/entities/armor_stands.rs (command_damage_stand, break_armor_stand_by_hit, break_armor_stand_by_anything).
;
; Where it lives in the EN, as remote.s fills it and entmodel.s draws it:
;   EN_FLAGS       EF2_BABY small, EF2_INVISIBLE
;   EN_DATA0+36    bit 13 shows arms, bit 14 no base plate, bit 15 the pose below counts, else every part is at its default
;   EN_DATA0       u32 ticks since the last hit + 1, 0 = longer than five ago
;   EN_EXTRA       f32[6][3] head, body, left arm, right arm, left leg, right leg, in degrees
;   EN_EXTRA+72    i32 DisabledSlots
;   EN_EXTRA+76    u32 bit 0 a marker
; Another file gets only the constants with  .set STAND_DEFS_ONLY, 1  and  .include "../stand.s"
.set SD_HIT, EN_DATA0
.set SD_BITS, EN_DATA0+36
.set SD_ARMS, 13
.set SD_NOPLATE, 14
.set SD_POSED, 15
.set SD_POSE, EN_EXTRA
.set SD_SLOTS, EN_EXTRA+72
.set SD_MARK, EN_EXTRA+76

.ifndef STAND_DEFS_ONLY
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set NW_BUF, 0
.set NW_SIZE, 32
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set TAG_FLOAT, 5
.set TAG_LIST, 9

.section __TEXT,__const
.p2align 2
Lrest:  .float 0, 0, 0,  0, 0, 0,  -10, 0, -10,  -15, 0, 10,  -1, 0, -1,  1, 0, 1       ; DEFAULT_POSE
Lsizes: .float 0.5, 1.975, 1.7775                           ; width, height, eye height
        .float 0.25, 0.9875, 0.9875                         ; small
        .float 0, 0, 0                                      ; a marker, whatever its size
Lkeys:  .asciz "Head"                                       ; 9 bytes each
        .space 4
        .asciz "Body"
        .space 4
        .asciz "LeftArm"
        .space 1
        .asciz "RightArm"
        .asciz "LeftLeg"
        .space 1
        .asciz "RightLeg"
.text
.p2align 2

.zerofill __DATA,__bss,sd,32,3
.set ID_HIT, 0                      ; sounds
.set ID_BREAK, 4
.set ID_ITEM, 8
.set ID_PLANKS, 12                  ; the state its crumbs are of
.set ID_BLOCKPT, 16                 ; minecraft:block among the particle types
.set ID_TYPE, 20
.set ID_TAG, 24                     ; the item name_tag
.zerofill __DATA,__bss,sd_rng,32,3  ; LR for what only looks
.zerofill __DATA,__bss,sd_tags,256,0 ; SG_* per damage type
.set SG_BLAST, 1
.set SG_LIGHTS, 2
.set SG_BURNS, 4
.set SG_BREAKS, 8
.set SG_KILLS, 16
.section __TEXT,__const
.p2align 3
.macro TAGROW name, bit
    .section __TEXT,__cstring,cstring_literals
Ltn\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Ltn\@, \bit
.endm
.section __DATA,__const
.p2align 3
Ltagrows:
    TAGROW is_explosion, SG_BLAST
    TAGROW ignites_armor_stands, SG_LIGHTS
    TAGROW burns_armor_stands, SG_BURNS
    TAGROW can_break_armor_stand, SG_BREAKS
    TAGROW always_kills_armor_stands, SG_KILLS
    .quad 0
.text
.p2align 2

; _stand_init() -> 0, or -1 when the pack knows no armor stand. After _entsave_init and _snd_init.
FN _stand_init
    ENTER
    CSTR x0, "armor_stand"
    ADR x1, _stand_nbt_read
    ADR x2, _stand_nbt_write
    mov w3, #0
    bl _entsave_register_named
    cbz w0, 8f
    CSTR x0, "minecraft:armor_stand"
    bl _ent_find
    ADR x1, sd
    str w0, [x1, #ID_TYPE]
    ADR x1, _stand_tick
    ADR x2, _stand_hurt
    mov x3, #0
    bl _ent_register
    ADR x19, sd
    CSTR x0, "minecraft:entity.armor_stand.hit"
    bl _snd_find
    str w0, [x19, #ID_HIT]
    CSTR x0, "minecraft:entity.armor_stand.break"
    bl _snd_find
    str w0, [x19, #ID_BREAK]
    CSTR x0, "minecraft:armor_stand"
    bl _item_find
    str w0, [x19, #ID_ITEM]
    CSTR x0, "minecraft:name_tag"
    bl _item_find
    str w0, [x19, #ID_TAG]
    CSTR x0, "minecraft:oak_planks"
    bl _st_find
    str w0, [x19, #ID_PLANKS]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:block"
    bl _reg_find
    str w0, [x19, #ID_BLOCKPT]
    ADR x20, Ltagrows
    ADR x21, sd_tags
1:  ldp x1, x22, [x20], #16
    cbz x1, 9f
    mov w0, #5                      ; the registry of damage types, as in entity.s
    bl _tag_find
    tbnz w0, #31, 1b
    mov w23, w0
    mov w24, #0
2:  mov w0, w23
    mov w1, w24
    bl _tag_has
    cbz w0, 3f
    ldrb w9, [x21, w24, uxtw]
    orr w9, w9, w22
    strb w9, [x21, w24, uxtw]
3:  add w24, w24, #1
    cmp w24, #256
    b.lo 2b
    b 1b
8:  mov w0, #-1
    LEAVE
9:  mov w0, #0
    LEAVE

; Lstill(x19 EN*) -> w0 1: a marker or one without gravity: nothing moves it and blocks do nothing to it
; (ArmorStand.hasPhysics). Leaf
Lstill:
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #6, #1             ; EF2_NOGRAV
    ldr w10, [x19, #SD_MARK]
    and w10, w10, #1
    orr w0, w9, w10
    ret

; _stand_tick(EN*): the living tick, but one without physics stays where it is, and the body looks where the stand does
FN _stand_tick
    ENTER 48
    mov x19, x0
    bl Lstill
    mov w20, w0
    ldr w9, [x19, #E_PF]
    bfi w9, w20, #9, #1             ; PF_NOPHYS
    str w9, [x19, #E_PF]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp]
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x0, x19
    mov x1, #0
    bl _ent_living_tick
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    cbz w20, 1f
    ldp d0, d1, [sp]
    ldp d2, d3, [sp, #16]
    ldp d4, d5, [sp, #32]
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d3, d4, [x19, #EN_VEL]
    str d5, [x19, #EN_VEL+16]
    mov x0, x19
    bl _ent_moved
1:  ldr w9, [x19, #EN_YAW]          ; tickHeadTurn
    str w9, [x19, #EN_BODYYAW]
    ldr w9, [x19, #SD_HIT]
    cbz w9, 9f
    add w9, w9, #1
    cmp w9, #6
    csel w9, w9, wzr, le
    str w9, [x19, #SD_HIT]
9:  LEAVE

; _stand_hurt(EN*, w1 damage type, s0 amount, x2 attacker: EN*, 1 the player, 0) -> w0 1: ArmorStand.hurtServer. How much
; does not matter. Not here: enchantments that make their wearer immune (nothing of vanilla's has one for a stand)
FN _stand_hurt
    ENTER
    mov x19, x0
    mov x20, x2
    mov w21, #0                     ; SG_*
    mov w22, #0                     ; DB_*
    ADR x23, _ent_g
    cmp w1, #256
    b.hs 1f
    ADR x9, sd_tags
    ldrb w21, [x9, w1, uxtw]
    ldr x9, [x23, #G_DMG]
    ldr w22, [x9, w1, uxtw #2]
1:  cmp x20, #1                     ; a mob, while mob_griefing is off
    b.ls 2f
    ldr x9, [x20, #EN_AI]
    cbz x9, 2f
    ldr w9, [x23, #G_GRIEF]
    cbz w9, 90f
2:  tbz w22, #3, 3f                 ; DB_NOINVUL: gone, without a sound
    mov x0, x19
    bl _ent_remove
    b 90f
3:  mov w24, #-1                    ; how the player plays
    cmp x20, #1
    b.ne 4f
    ldr x9, [x23, #G_PLAYER]
    cbz x9, 4f
    ldr w24, [x9, #PL_MODE]
4:  cmp w24, #GM_CREATIVE
    b.eq 5f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_INVULN
    b.ne 90f
5:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INVISIBLE
    b.ne 90f
    ldr w9, [x19, #SD_MARK]
    tbnz w9, #0, 90f
    tst w21, #SG_BLAST
    b.ne 60f
    tst w21, #SG_LIGHTS
    b.eq 7f
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.gt 6f
    mov w9, #100                    ; igniteForSeconds(5)
    str w9, [x19, #EN_FIRE]
    str wzr, [x19, #E_FROZEN]
    b 90f
6:  MOV32 w9, 0x3e19999a            ; 0.15
    b 8f
7:  tst w21, #SG_BURNS
    b.eq 10f
    ldr s0, [x19, #EN_HEALTH]
    fmov s1, #0.5
    fcmp s0, s1
    b.le 10f
    MOV32 w9, 0x40800000            ; 4
8:  fmov s1, w9                     ; causeDamage
    ldr s0, [x19, #EN_HEALTH]
    fsub s0, s0, s1
    fmov s1, #0.5
    fcmp s0, s1
    b.ls 60f
    str s0, [x19, #EN_HEALTH]
    b 90f
60: bl Lbreak
    mov x0, x19
    bl _ent_remove
    b 90f
10: tst w21, #(SG_BREAKS|SG_KILLS)
    b.eq 90f
    cmp w24, #GM_CREATIVE
    b.gt 90f                        ; adventure and spectator may not build
    b.ne 11f
    bl Lbreaksound
    b 13f
11: ldr w9, [x19, #SD_HIT]
    cbnz w9, 12f
    tst w21, #SG_KILLS
    b.ne 12f
    mov w9, #1                      ; the first one: it wobbles (entity event 32)
    str w9, [x19, #SD_HIT]
    ADR x9, sd
    ldr w1, [x9, #ID_HIT]
    MOV32 w9, 0x3e99999a            ; 0.3
    fmov s3, w9
    bl Lsound
    b 14f
12: bl Litself
    bl Lbreak
13: bl Lcrumbs
    mov x0, x19
    bl _ent_remove
14: mov w0, #1
    LEAVE
90: mov w0, #0
    LEAVE

; Lsound(x19 EN*, w1 sound, s3 volume); Lbreaksound(x19 EN*)
Lbreaksound:
    ADR x9, sd
    ldr w1, [x9, #ID_BREAK]
    fmov s3, #1.0
Lsound:
    tbnz w1, #31, 1f
    fmov s4, #1.0
    ldr x0, [x19, #EN_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    b _lvl_sound
1:  ret

; Lbreak(x19 EN*): brokenByAnything: the sound, and what it wears falls out above its block
Lbreak:
    ENTER
    bl Lbreaksound
    add x20, x19, #EN_EQUIP
    mov w21, #6
1:  ldr w9, [x20, #SK_COUNT]
    cmp w9, #0
    b.le 2f
    mov x0, x20
    CSTR x1, "minecraft:vanishing_curse"
    bl _item_ench_level
    cmp w0, #0
    b.gt 2f
    mov x0, x20
    mov w1, #1
    bl Lpop
2:  add x20, x20, #SK_SIZE          ; _ent_remove lets go of its stacks
    subs w21, w21, #1
    b.ne 1b
    LEAVE

; Litself(x19 EN*): the armor stand as an item, with its name
Litself:
    ENTER SK_SIZE+NW_SIZE+NV_SIZE
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ADR x9, sd
    ldr w1, [x9, #ID_ITEM]
    mov x0, sp
    mov w2, #1
    bl _item_set
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_NAMED
    b.eq 1f
    add x20, sp, #SK_SIZE
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "minecraft:custom_name"
    mov x2, x19
    bl _name_put                    ; the whole component, colours and all
    mov x0, x20
    bl _nbtw_end
    ldp x1, x2, [x20, #NW_BUF]
    add x0, sp, #SK_SIZE+NW_SIZE
    bl _nbtr_root
    cbz w0, 2f
    mov x0, sp
    add x1, sp, #SK_SIZE+NW_SIZE
    bl _item_comp_set
2:  mov x0, x20
    bl _nbtw_free
1:  mov x0, sp
    mov w1, #0
    bl Lpop
    mov x0, sp
    bl _item_clear
    LEAVE

; Lpop(x19 EN*, x0 SK*, w1 blocks above its own): Block.popResource (g/blocks/spill.rs pop_position)
Lpop:
    ENTER
    mov x20, x0
    ldr x21, [x19, #EN_LEVEL]
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    frintm d8, d8
    frintm d9, d9
    frintm d10, d10
    scvtf d0, w1
    fadd d9, d9, d0
    fmov d11, #0.5
    fmov d12, #0.25
.irp r, d8, d9, d10
    add x0, x21, #LVL_RNG
    bl _lr_double
    fmul d0, d0, d11
    fsub d0, d0, d12
    fadd \r, \r, d11
    fadd \r, \r, d0
.endr
    fmov d0, #0.125                 ; half an item's height
    fsub d1, d9, d0
    ADR x9, _ent_g
    ldr w9, [x9, #G_LUTRULE]        ; block_drops is off
    cbnz w9, 9f
    fmov d0, d8
    fmov d2, d10
    mov x0, x21
    mov x1, x20
    bl _ent_drop
9:  LEAVE

; Lcrumbs(x19 EN*): showBreakingParticles: ten crumbs of oak planks about two thirds up, spread by a quarter of its box
.set PO_ROOM, 112                   ; PO_SIZE of particle.s
Lcrumbs:
    ENTER PO_ROOM
    ADR x20, sd
    ldr w0, [x20, #ID_BLOCKPT]
    tbnz w0, #31, 9f
    bl _pt_type
    mov w21, w0
    tbnz w0, #31, 9f
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    mov x0, sp
    ldr w1, [x20, #ID_PLANKS]
    tbnz w1, #31, 9f
    fcvtms w2, d8
    fcvtms w3, d9
    fcvtms w4, d10
    bl _pt_po_block
    ldp s0, s1, [x19, #EN_WIDTH]
    fcvt d11, s0
    fcvt d12, s1
    fmov d0, #2.0
    fmov d1, #3.0
    fdiv d0, d0, d1
    fmadd d9, d12, d0, d9
    fmov d0, #0.25
    fmul d11, d11, d0
    fmul d12, d12, d0
    ADR x22, sd_rng
    ldr x9, [x22]
    cbnz x9, 1f
    mov x0, x22
    mov x1, #1
    bl _lr_seed
1:  mov w23, #10
2:  mov x0, x22
    bl _lr_gauss
    fmadd d13, d0, d11, d8
    mov x0, x22
    bl _lr_gauss
    fmadd d14, d0, d12, d9
    mov x0, x22
    bl _lr_gauss
    fmadd d15, d0, d11, d10
    stp xzr, xzr, [sp, #-32]!
.irp o, 0, 8, 16
    mov x0, x22
    bl _lr_gauss
    str d0, [sp, #\o]
.endr
    MOV64 x9, 0x3fa999999999999a    ; 0.05
    fmov d6, x9
    ldp d3, d4, [sp]
    ldr d5, [sp, #16]
    add sp, sp, #32
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fmov d0, d13
    fmov d1, d14
    fmov d2, d15
    mov w0, w21
    mov x1, sp
    bl _pt_add
    subs w23, w23, #1
    b.ne 2b
9:  LEAVE

; Lbyte(x20 compound, x2 key) -> w0 1 or 0: the byte value of any number is not 0 (flag). Lint: w0 the integer, else 0
Lbyte:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lint
    and w9, w0, #0xff
    cmp w1, #TAG_FLOAT              ; a float saturates into a byte: only 0 is 0
    csel w0, w0, w9, hs
    cmp w0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
Lint: ; also w1 = its type
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    add x0, sp, #16
    mov x1, x20
    bl _nbtr_get
    mov w1, w0
    sub w9, w0, #1
    cmp w9, #6
    mov w0, #0
    b.hs 9f
    str w1, [sp, #64]
    add x0, sp, #16
    cmp w1, #TAG_FLOAT
    b.hs 1f
    bl _nbtr_int
    b 2f
1:  bl _nbtr_num
    fcvtms w0, d0
2:  ldr w1, [sp, #64]
9:  ldp x29, x30, [sp], #80
    ret

; _stand_nbt_read(EN*, const NV *compound): what is missing is false, 0 or the default pose
FN _stand_nbt_read
    ENTER 2*NV_SIZE+32
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #EN_FLAGS]
    ldr w22, [x19, #SD_BITS]
    CSTR x2, "Small"
    bl Lbyte
    bfi w21, w0, #7, #1             ; EF2_BABY
    CSTR x2, "Invisible"
    bl Lbyte
    bfi w21, w0, #13, #1            ; EF2_INVISIBLE
    CSTR x2, "ShowArms"
    bl Lbyte
    bfi w22, w0, #SD_ARMS, #1
    CSTR x2, "NoBasePlate"
    bl Lbyte
    bfi w22, w0, #SD_NOPLATE, #1
    CSTR x2, "Marker"
    bl Lbyte
    str w0, [x19, #SD_MARK]
    CSTR x2, "DisabledSlots"
    bl Lint
    str w0, [x19, #SD_SLOTS]
    str w21, [x19, #EN_FLAGS]

    add x0, x19, #SD_POSE
    ADR x1, Lrest
    mov x2, #72
    bl _memcpy
    str wzr, [sp, #NV_TYPE]
    mov x0, sp
    mov x1, x20
    CSTR x2, "Pose"
    bl _nbtr_get
    ADR x23, Lkeys
    add x24, x19, #SD_POSE
    mov w25, #6
1:  add x0, sp, #NV_SIZE            ; a part that is a list of three; what is no number in it is 0
    mov x1, sp
    mov x2, x23
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 4f
    ldr w9, [sp, #NV_SIZE+NV_COUNT]
    cmp w9, #3
    b.ne 4f
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_iter
    mov x26, #0
2:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    sub w9, w0, #1
    movi d0, #0
    cmp w9, #6
    b.hs 3f
    add x0, sp, #NV_SIZE
    bl _nbtr_num
3:  fcvt s0, d0
    str s0, [x24, x26, lsl #2]
    add x26, x26, #1
    cmp x26, #3
    b.lo 2b
4:  add x23, x23, #9
    add x24, x24, #12
    subs w25, w25, #1
    b.ne 1b
    bl Lposed
    bfi w22, w0, #SD_POSED, #1
    str w22, [x19, #SD_BITS]
    mov x0, x19
    bl _stand_resize
    mov w0, #1
    LEAVE

; Lposed(x19 EN*) -> w0 1 when a part is not at its default. Leaf
Lposed:
    ADR x9, Lrest
    add x10, x19, #SD_POSE
    mov w11, #18
1:  ldr s0, [x9], #4
    ldr s1, [x10], #4
    fcmp s0, s1
    b.ne 2f
    subs w11, w11, #1
    b.ne 1b
    mov w0, #0
    ret
2:  mov w0, #1
    ret

; _stand_resize(EN*): its box and eye height after Small or Marker changed
FN _stand_resize
    ldr w9, [x0, #EN_FLAGS]
    ubfx w9, w9, #7, #1             ; EF2_BABY
    ldr w10, [x0, #SD_MARK]
    tst w10, #1
    mov w11, #2
    csel w9, w11, w9, ne
    mov w10, #12
    ADR x11, Lsizes
    umaddl x9, w9, w10, x11
    ldp s0, s1, [x9]
    ldr s2, [x9, #8]
    b _ent_set_size

; _stand_nbt_write(EN*, NW*)
FN _stand_nbt_write
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #EN_FLAGS]
    ldr w22, [x19, #SD_BITS]
    ldrsw x2, [x19, #SD_SLOTS]
    mov x0, x20
    CSTR x1, "DisabledSlots"
    bl _nbtw_int
.macro BYTE key, reg, bit
    ubfx x2, \reg, #\bit, #1
    mov x0, x20
    CSTR x1, "\key"
    bl _nbtw_byte
.endm
    BYTE "Small", x21, 7
    BYTE "ShowArms", x22, SD_ARMS
    BYTE "NoBasePlate", x22, SD_NOPLATE
    BYTE "Invisible", x21, 13
    ldr w9, [x19, #SD_MARK]
    tbnz w9, #0, 1f
    mov x0, x19                     ; written only when set, so an old one must not come back
    CSTR x1, "Marker"
    bl _entsave_untag
    b 2f
1:  BYTE "Marker", x9, 0
2:  mov x0, x20
    CSTR x1, "Pose"
    bl _nbtw_begin
    tbz w22, #SD_POSED, 6f
    ADR x23, Lkeys
    ADR x24, Lrest
    add x25, x19, #SD_POSE
    mov w26, #6
3:  ldp s0, s1, [x24]               ; the parts that are not at their default
    ldr s2, [x24, #8]
    ldp s3, s4, [x25]
    ldr s5, [x25, #8]
    fcmp s0, s3
    b.ne 4f
    fcmp s1, s4
    b.ne 4f
    fcmp s2, s5
    b.eq 5f
4:  mov x0, x20
    mov x1, x23
    mov w2, #TAG_FLOAT
    mov w3, #3
    bl _nbtw_list
.irp o, 0, 4, 8
    mov x0, x20
    mov x1, #0
    ldr s0, [x25, #\o]
    bl _nbtw_float
.endr
5:  add x23, x23, #9
    add x24, x24, #12
    add x25, x25, #12
    subs w26, w26, #1
    b.ne 3b
6:  mov x0, x20
    bl _nbtw_end
    LEAVE

; ================================================================ a click with the right button
; g/entities/armor_stands.rs interact_armor_stand, entities.rs is_disabled and swap_locked
.set OFFHAND, 40                    ; slots of IV
.section __TEXT,__const
Lflag:  .byte 0, 5, 1, 2, 3, 4      ; entities.rs filter_flag, by the slots of EN_EQUIP
Lwhere: .byte 0, 2, 3, 4, 5, 0, 1, 0, 0     ; IT_EQSLOT -> slot of EN_EQUIP (armor_stands.rs stand_slot)
.p2align 3
Lbands: ; slot, then from and to for a tall and for a small one, in the order they are tried (getClickedSlot)
    .quad 2
    .double 0.1, 0.55, 0.1, 0.9
    .quad 4
    .double 0.9, 1.6, 1.2, 1.9
    .quad 3
    .double 0.4, 1.2, 0.4, 1.4
    .quad 5
    .double 1.6, 1e9, 1.6, 1e9
.text
.p2align 2
; Loff(x19 EN*, w0 slot) -> w0 1: the slot is disabled, or a hand without arms. Leaf
Loff:
    ADR x9, Lflag
    ldrb w9, [x9, w0, uxtw]
    ldr w10, [x19, #SD_SLOTS]
    lsr w10, w10, w9
    and w10, w10, #1
    ldr w11, [x19, #SD_BITS]
    ubfx w11, w11, #SD_ARMS, #1
    eor w11, w11, #1
    cmp w0, #2
    csel w11, w11, wzr, lo
    orr w0, w10, w11
    ret

; _stand_use(EN*, IV*, const PL*, d0 how high up in the world the click met it) -> w0 -1 it is no stand; 0 nothing
; happened and the item has its own turn; 1 the click is used up. The arm swings when something changed hands.
; Ask _iu_mob first, for name tags. The off hand gets its turn when the main one is empty
FN _stand_use
    ENTER
    mov x19, x0
    mov x20, x1
    mov x22, x2
    fmov d8, d0
    ADR x9, sd
    ldr w9, [x9, #ID_TYPE]
    ldr w10, [x19, #EN_TYPE]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x20, #IV_SELECTED]
    add x21, x20, x9, lsl #5
    mov w23, #0
    bl Lhanded
    cbnz w0, 1f
    ldr w9, [x21, #SK_COUNT]
    cmp w9, #0
    b.gt 9f
    add x21, x20, #OFFHAND*SK_SIZE
    mov w23, #1
    bl Lhanded
    cbz w0, 9f
1:  cmp w0, #1
    b.ne 2f
    mov w0, w23
    bl _sv_swing
2:  mov w0, #1
    LEAVE
8:  mov w0, #-1
    LEAVE
9:  mov w0, #0
    LEAVE

; Lhanded(x19 EN*, x21 SK* in the hand, x22 PL*, d8 height) -> w0 0 pass, 1 done, 2 refused, but used up
Lhanded:
    ENTER
    mov x0, x21
    bl _item_empty
    mov w24, w0                     ; 1: with an empty hand
    cbnz w24, 2f
    ADR x9, sd
    ldr w9, [x9, #ID_TAG]
    ldr w10, [x21, #SK_ITEM]
    cmp w9, w10
    b.eq 9f                         ; one without a name
    mov x0, x21                     ; item_actions.rs held_on_cooldown
    movi d0, #0
    bl _iu_cooldown
    fcmp s0, #0.0
    b.gt 9f
    mov x0, x21
    bl _item_eqslot
    ADR x9, Lwhere
    ldrb w23, [x9, w0, uxtw]
    cbz w23, 1f
    mov w0, w23                     ; usable_equipment_slot: a disabled one becomes the hand
    bl Loff
    cmp w0, #0
    csel w23, w23, wzr, eq
1:  mov w0, w23
    bl Loff
    cbnz w0, 7f
    b 5f
    ; an empty hand takes what is there where it points
2:  ldr d0, [x19, #EN_POS+8]
    fsub d0, d8, d0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    fadd d1, d0, d0
    fcsel d0, d1, d0, ne
    ADR x10, Lbands
    mov w11, #4
    cset w12, ne
3:  ldr x23, [x10]
    add x13, x10, x12, lsl #4
    ldp d1, d2, [x13, #8]
    add x10, x10, #40
    fcmp d0, d1
    b.lt 31f
    fcmp d0, d2
    b.ge 31f
    bl Lworn
    b.gt 4f
31: subs w11, w11, #1
    b.ne 3b
    mov w23, #0                     ; else a hand, the off hand when only that has something
    bl Lworn
    b.gt 4f
    mov w23, #1
    bl Lworn
    csel w23, w23, wzr, gt
4:  mov w0, w23
    bl Loff
    cmp w0, #0
    csel w23, w23, wzr, eq
    ; ArmorStand.swapItem
5:  bl Lworn
    cset w25, gt                    ; 1: it has something there
    ADR x9, Lflag
    ldrb w9, [x9, w23, uxtw]
    mov w10, #16                    ; putting is locked, or taking
    mov w11, #8
    cmp w25, #0
    csel w10, w11, w10, ne
    add w9, w9, w10
    ldr w10, [x19, #SD_SLOTS]
    lsr w10, w10, w9
    tbnz w10, #0, 9f
    add x26, x19, #EN_EQUIP
    add x26, x26, x23, lsl #5
    cbz w24, 6f
    cbz w25, 9f
    mov x0, x21
    mov x1, x26
    bl _item_swap
    b 8f
6:  cbnz w25, 62f
    ldr w9, [x22, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.ne 61f
    mov x0, x26                     ; a copy of one, and the stack stays
    mov x1, x21
    bl _item_copy
    mov w9, #1
    str w9, [x26, #SK_COUNT]
    b 8f
61: mov x0, x26
    mov x1, x21
    mov w2, #1
    bl _item_split
    b 8f
62: ldr w9, [x21, #SK_COUNT]
    cmp w9, #1
    b.gt 7f                         ; one of many has no place to go
    mov x0, x21
    mov x1, x26
    bl _item_swap
8:  mov w0, #1
    LEAVE
7:  mov w0, #2
    LEAVE
9:  mov w0, #0
    LEAVE
; Lworn(x19 EN*, w23 slot) -> flags: gt when something is there. Leaf, keeps w10-w13, d0
Lworn:
    add x9, x19, x23, lsl #5
    ldr w14, [x9, #EN_EQUIP+SK_ITEM]
    ldr w9, [x9, #EN_EQUIP+SK_COUNT]
    cmp w14, #0
    csel w9, w9, wzr, ne
    cmp w9, #0
    ret
; tests without them: nothing is on cooldown, no arm swings
.section __TEXT,__fallback,regular,pure_instructions
    nop
.globl _iu_cooldown
.weak_definition _iu_cooldown
.p2align 2
_iu_cooldown:
    movi d0, #0
    ret
.globl _sv_swing
.weak_definition _sv_swing
.p2align 2
_sv_swing:
    ret
.text
.endif
