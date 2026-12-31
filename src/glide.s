; Gliding with an elytra, for the player's own body: whether one is worn, how a tick of it changes the speed, what it
; costs, and the pull of a rocket; what effects, boots, leggings and the cold do to walking, jumping and swimming (_move_fx);
; and Soul Speed and the slide down honey at the end of a tick (_soul_tick). When a glide starts and ends is in player.s, which
; calls _glide_fn through _player_glide_fn; without that no player glides.
;
; Rules: crates/horizon-client/src/motion.rs (fall_flying_movement, travel_fall_flying), motion/environment.rs
; (fly_into_wall_damage), motion.rs try_add_frost, living_motion.rs, item_sync.rs (can_glide_using), game/items/glide_wear.rs, game/entities/fireworks.rs,
; game/items/enchant_effects.rs tick_soul_speed, soul_speed_modifiers, soul_speed_tick.
; Tests: test/t_player_glide.s, test/t_soul.s. Main thread.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set IV_CHEST, 38                       ; the armour slots are 36 feet to 39 head
.set DEG_TO_RAD_BITS, 0x3c8efa35        ; trig.rs DEG_TO_RAD
.zerofill __DATA,__bss,gl_ids,72,3
.set GL_ELYTRA, 0                       ; item id
.set GL_LEVIT, 4                        ; effect id
.set GL_WALL, 8                         ; damage type id
.set GL_READY, 12
.set GL_JUMP, 16                        ; effect ids
.set GL_SLOWFALL, 20
.set GL_DOLPHIN, 24
.set GL_DEPTH, 28                       ; f32[2] Depth Strider: water_movement_efficiency at level 1 and more per level
.set GL_SOUL, 36                        ; f32[3] Soul Speed: movement_speed at level 1, more per level, movement_efficiency
.set GL_SWIFT, 48                       ; f32[2] Swift Sneak: sneaking_speed at level 1, more per level
.set GL_WEAVE, 56                       ; effect id
.set GL_SLIDE, 60                       ; sound ids
.set GL_ESCAPE, 64
; player.s's _player_attr
.set PA_SNEAK, 32
.set PA_SCALE, 24
.set PA_SOUL, 56
; its PL_GLIDEBITS
.set PL_GLIDEBITS, 141
.set GB_HONEY, 4
.set GB_SOUL, 16
.set GB_LANDED, 32
; player.s's _player_fx
.set MV_SPEED, 0                        ; f64
.set MV_ADD, 8                          ; f64
.set MV_JUMP, 16                        ; i32
.set MV_LEVIT, 20                       ; i32
.set MV_BITS, 24                        ; u32 1 Slow Falling, 2 Dolphin's Grace, 4 fast lava, 8 Weaving
.set MV_WATER, 28                       ; f32
.set FEET_SLOT, 36
.set LEGS_SLOT, 37
.set FROZEN_TICKS, 140                  ; motion.rs TICKS_REQUIRED_TO_FREEZE

.zerofill __DATA,__bss,gl_lvl,16,3         ; LVL*, PL*
.set gl_pl, gl_lvl+8
.zerofill __DATA,__bss,gl_soul,32,3     ; enchant_effects.rs LocationEffects
.set SO_BLOCK, 0                        ; i32[3] the block the player was in
.set SO_KNOWN, 12                       ; there is one
.set SO_BOOTS, 16                       ; level of the boots as last seen
.set SO_ON, 20                          ; the level that is in force, 0 none
.set SO_MODE, 24                        ; PL_MODE as last seen
.set SO_TICK, 28
.macro LITD d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm

.text
; _glide_enter(LVL*, PL*): a world is entered. _sv_enter calls it
FN _glide_enter
    ADR x9, gl_lvl
    stp x0, x1, [x9]
    ADR x9, gl_soul
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ADR x9, _soul_tick
    ADR x10, _player_end_fn
    str x9, [x10]
    ADR x9, _glide_fn
    ADR x10, _player_glide_fn
    str x9, [x10]
    ADR x9, _move_fx
    ADR x10, _player_fx_fn
    str x9, [x10]
    ADR x9, Lflow
    ADR x10, _player_flow_fn
    str x9, [x10]
    ADR x9, _glide_pull
    ADR x10, _proj_pull_fn
    str x9, [x10]
    ret

; Lids() -> x9 gl_ids, looked up the first time
Lids:
    ADR x9, gl_ids
    ldr w10, [x9, #GL_READY]
    cbz w10, 1f
    ret
1:  ENTER
    ADR x19, gl_ids
    CSTR x0, "minecraft:elytra"
    bl _item_find
    str w0, [x19, #GL_ELYTRA]
    CSTR x0, "minecraft:levitation"
    bl _eff_find
    str w0, [x19, #GL_LEVIT]
    CSTR x0, "minecraft:jump_boost"
    bl _eff_find
    str w0, [x19, #GL_JUMP]
    CSTR x0, "minecraft:slow_falling"
    bl _eff_find
    str w0, [x19, #GL_SLOWFALL]
    CSTR x0, "minecraft:dolphins_grace"
    bl _eff_find
    str w0, [x19, #GL_DOLPHIN]
    CSTR x0, "minecraft:weaving"
    bl _eff_find
    str w0, [x19, #GL_WEAVE]
    CSTR x0, "minecraft:block.honey_block.slide"
    bl _snd_find
    str w0, [x19, #GL_SLIDE]
    CSTR x0, "minecraft:particle.soul_escape"
    bl _snd_find
    str w0, [x19, #GL_ESCAPE]
.macro NUM file, path, to
    CSTR x0, "enchantment/\file"
    CSTR x1, "effects|minecraft:\path"
    bl Lnumber
    str s0, [x19, #\to]
.endm
    NUM depth_strider, "attributes|0|amount|base", GL_DEPTH
    NUM depth_strider, "attributes|0|amount|per_level_above_first", GL_DEPTH+4
    NUM swift_sneak, "attributes|0|amount|base", GL_SWIFT
    NUM swift_sneak, "attributes|0|amount|per_level_above_first", GL_SWIFT+4
    NUM soul_speed, "location_changed|0|effect|effects|0|amount|base", GL_SOUL
    NUM soul_speed, "location_changed|0|effect|effects|0|amount|per_level_above_first", GL_SOUL+4
    NUM soul_speed, "location_changed|0|effect|effects|1|amount", GL_SOUL+8
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:fly_into_wall"
    bl _reg_find
    str w0, [x19, #GL_WALL]
    mov w9, #1
    str w9, [x19, #GL_READY]
    mov x9, x19
    LEAVE

; Lnumber(x0 file, x1 path) -> s0 that number of a file in the pack, 0 when missing
Lnumber:
    ENTER 80
    mov x19, x1
    mov x1, sp
    bl _json_file
    movi d8, #0
    cbz x0, 9f
    ldr x1, [sp]
    mov x2, x19
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ldr w9, [sp, #16+JV_TYPE]
    cmp w9, #'n'
    b.ne 9f
    ldp x1, x2, [sp, #16+JV_PTR]
    cmp x2, #30
    b.hi 9f
    add x0, sp, #48
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #48
    mov x1, #0
    bl _strtod
    fcvt s8, d0
9:  fmov s0, s8
    LEAVE

; _move_fx(PL*): player.s's _player_fx_fn, once a tick: what multiplies and adds to the walking speed, the effects that change a
; jump and a fall, the boots' Depth Strider and Soul Speed, the leggings' Swift Sneak. Attributes in the order of vitals.s
; _vit_attr. On a server the speed and its attributes come with its packets (attrwire.s)
FN _move_fx
    ENTER 16
    mov x20, x0
    bl Lids
    mov x19, x9
    ADR x21, _player_fx
    ADR x22, _sv_vit
    mov x0, x22
    mov w1, #0
    bl _vit_attr
    str d0, [x21, #MV_SPEED]
    ; the cold takes up to half of 0.1, but not from one with nothing but air 0.2 under the feet
    str xzr, [x21, #MV_ADD]
    ldr w23, [x22, #VT_FROZEN]
    cmp w23, #0
    b.le 1f
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    LITD d3, Lk_02
    fsub d1, d1, d3
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl _world_get_block
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    tst w9, #SF_AIR
    b.ne 1f
    mov w9, #FROZEN_TICKS
    cmp w23, w9
    csel w23, w23, w9, lt
    scvtf s0, w23
    scvtf s1, w9
    fdiv s0, s0, s1
    MOV32 w9, 0xbd4ccccd                ; -0.05
    fmov s1, w9
    fmul s0, s1, s0
    fcvt d0, s0
    str d0, [x21, #MV_ADD]
1:  ADR x9, _rm_active
    ldr w9, [x9]
    cbnz w9, 11f
    ; Soul Speed, as _soul_tick left it
    movi d8, #0
    ADR x9, gl_soul
    ldr w0, [x9, #SO_ON]
    cbz w0, 12f
    add x1, x19, #GL_SOUL
    bl Llevel
    ldr d1, [x21, #MV_ADD]
    fcvt d0, s0
    fadd d1, d1, d0
    str d1, [x21, #MV_ADD]
    ldr s0, [x19, #GL_SOUL+8]
    fcvt d8, s0
12: ADR x23, _player_attr
    str d8, [x23, #PA_SOUL]
    ; Swift Sneak on a base of 0.3f; the attribute ends at 1
    mov w0, #LEGS_SLOT
    CSTR x1, "minecraft:swift_sneak"
    bl Lworn
    movi d8, #0
    cbz w0, 13f
    add x1, x19, #GL_SWIFT
    bl Llevel
    fcvt d8, s0
13: LITD d0, Lk_03f
    fadd d0, d0, d8
    fmov d1, #1.0
    fminnm d0, d0, d1
    str d0, [x23, #PA_SNEAK]
11: mov x0, x22
    ldr w1, [x19, #GL_JUMP]
    bl _vit_effect
    str w0, [x21, #MV_JUMP]
    mov x0, x22
    ldr w1, [x19, #GL_LEVIT]
    bl _vit_effect
    str w0, [x21, #MV_LEVIT]
    mov x0, x22
    ldr w1, [x19, #GL_SLOWFALL]
    bl _vit_effect
    mvn w9, w0
    lsr w23, w9, #31
    mov x0, x22
    ldr w1, [x19, #GL_DOLPHIN]
    bl _vit_effect
    mvn w9, w0
    lsr w9, w9, #31
    orr w23, w23, w9, lsl #1
    mov x0, x22
    ldr w1, [x19, #GL_WEAVE]
    bl _vit_effect
    mvn w9, w0
    lsr w9, w9, #31
    orr w23, w23, w9, lsl #3
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_FLAGS]
    and w9, w9, #4                      ; ultrawarm: lava runs fast there
    orr w23, w23, w9
    str w23, [x21, #MV_BITS]
    ; Depth Strider: its attribute goes from 0 to 1
    movi d8, #0
    mov w0, #FEET_SLOT
    CSTR x1, "minecraft:depth_strider"
    bl Lworn
    cbz w0, 2f
    add x1, x19, #GL_DEPTH
    bl Llevel
    fmov s8, s0
    movi d0, #0
    fmaxnm s8, s8, s0
    fmov s0, #1.0
    fminnm s8, s8, s0
2:  str s8, [x21, #MV_WATER]
    LEAVE

; Lworn(w0 slot, x1 enchantment) -> w0 its level on what is worn there, 0 without
Lworn:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _sv_inv
    mov w10, #SK_SIZE
    umaddl x0, w0, w10, x9
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #0
    b.le 1f
    bl _item_ench_level
    bic w0, w0, w0, asr #31
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret

; Llevel(w0 level, x1 f32[2]) -> s0 the first number and the second for each level above 1. enchantments.rs linear. Leaf
Llevel:
    ldp s0, s1, [x1]
    sub w9, w0, #1
    scvtf s2, w9
    fmul s1, s1, s2
    fadd s0, s0, s1
    ret

; _soul_tick(PL*): player.s's _player_end_fn, after the player has moved. The slide down honey is heard and sheds crumbs; Soul Speed
; takes hold, lets go, wears the boots and shows. What it changes counts from the next tick on
.set SOUL_CHANCE, 0x3d23d70a            ; f32 0.04 a block: the boots wear
FN _soul_tick
    ENTER 32
    mov x19, x0
    ldrb w20, [x19, #PL_GLIDEBITS]
    ADR x9, gl_lvl
    ldr x21, [x9]
    cbz x21, 99f
    add x22, x21, #LVL_RNG
    bl Lids
    mov x23, x9
    ADR x24, gl_soul
    ldr w9, [x24, #SO_TICK]
    add w9, w9, #1
    str w9, [x24, #SO_TICK]
    ADR x9, _rm_active
    ldr w25, [x9]

    ; motion.rs honey_block_inside: maybeDoSlideEffects
    tst w20, #GB_HONEY
    b.eq 2f
    mov x0, x22
    mov w1, #5
    bl _lr_bound
    cbnz w0, 1f
    ldr w1, [x23, #GL_SLIDE]
    fmov s3, #1.0
    fmov s4, #1.0
    bl Lsay
1:  cbnz w25, 2f                        ; a server sends entity event 53
    mov x0, x22
    mov w1, #5
    bl _lr_bound
    cbnz w0, 2f
    CSTR x0, "minecraft:honey_block"
    bl _st_find
    tbnz w0, #31, 2f
    mov w26, w0
    mov w27, #5                         ; landing.rs honey_particle_count
11: mov w0, w26
    mov w1, #0                          ; one crumb that lies still
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    movi d3, #0
    bl _pt_land
    subs w27, w27, #1
    b.ne 11b
2:  cbz w25, 3f
    str wzr, [x24, #SO_KNOWN]
    stp wzr, wzr, [x24, #SO_BOOTS]
    b 99f

    ; enchant_effects.rs tick_soul_speed
3:  mov w0, #FEET_SLOT
    CSTR x1, "minecraft:soul_speed"
    bl Lworn
    mov w26, w0                         ; level
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    ldp w12, w13, [x24, #SO_BLOCK]
    ldp w14, w15, [x24, #SO_BLOCK+8]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    ccmp w11, w14, #0, eq
    ccmp w15, #1, #0, eq
    cset w27, ne                        ; the effects run: another block,
    stp w9, w10, [x24, #SO_BLOCK]
    mov w15, #1
    stp w11, w15, [x24, #SO_BLOCK+8]
    tst w20, #GB_LANDED                 ; landed,
    csinc w27, w27, wzr, eq
    ldr w9, [x24, #SO_BOOTS]
    str w26, [x24, #SO_BOOTS]
    cmp w9, w26                         ; other boots,
    cset w10, ne
    orr w27, w27, w10
    ldr w28, [x24, #SO_ON]
    cmp w10, #0
    csel w28, w28, wzr, eq
    ldr w9, [x24, #SO_MODE]
    ldr w10, [x19, #PL_MODE]
    str w10, [x24, #SO_MODE]
    cmp w9, #GM_SPECTATOR               ; or no spectator any more
    ccmp w10, #GM_SPECTATOR, #4, eq
    csinc w27, w27, wzr, eq
    cmp w28, #0
    cset w28, ne                        ; active
    ldr w25, [x19, #PL_FLAGS]
    cbz w26, 5f
    cbz w27, 5f
    ; it takes hold over soul sand and stays in the air, never for one who flies. Riders have no _player_tick
    mvn w9, w25
    and w9, w9, w28                     ; not on the ground, and active
    ubfx w10, w20, #4, #1               ; GB_SOUL
    orr w9, w9, w10
    ubfx w10, w25, #1, #1               ; PF_FLY
    bic w28, w9, w10
    mov x0, x22
    bl _lr_float
    MOV32 w9, SOUL_CHANCE
    fmov s1, w9
    fcmp s0, s1
    b.pl 5f
    tbz w20, #4, 5f
    tbz w25, #0, 5f                     ; PF_GROUND
    ldr w9, [x19, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.eq 5f
    bl Lwear_boots
5:  cmp w28, #0
    csel w9, w26, wzr, ne
    str w9, [x24, #SO_ON]
    cbz w26, 99f

    ; soul_speed_tick: a soul every fifth tick for one who walks there, and sometimes its sound
    ldp d8, d9, [x19, #PL_POS]
    ldr d10, [x19, #PL_POS+16]
    ldr d11, [x19, #PL_PREV]
    ldr d12, [x19, #PL_PREV+16]
    fsub d11, d8, d11
    fsub d12, d10, d12
    fmul d0, d11, d11
    fmul d1, d12, d12
    fadd d0, d0, d1
    LITD d1, Lk_1em10
    fcmp d0, d1
    cset w27, ge
    ubfx w9, w20, #4, #1
    and w27, w27, w9
    and w27, w27, w25                   ; PF_GROUND
    ubfx w9, w25, #1, #1
    bic w27, w27, w9
    ldr w9, [x24, #SO_TICK]
    mov w10, #5
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    cmp w9, #0
    csel w27, w27, wzr, eq
    bl _vit_random
    mov x26, x0                         ; the wearer's
    cbz w27, 6f
    ADR x9, _player_attr
    ldr d0, [x9, #PA_SCALE]
    fcvt s0, d0
    MOV32 w9, 0x3f19999a                ; 0.6f
    fmov s1, w9
    fmul s0, s0, s1
    fcvt d13, s0                        ; width
    fmov d14, #0.5
    bl _lr_double
    fsub d0, d0, d14
    fmul d0, d0, d13
    fadd d0, d8, d0
    str d0, [sp]
    mov x0, x26
    bl _lr_double
    fsub d0, d0, d14
    fmul d0, d0, d13
    fadd d0, d10, d0
    str d0, [sp, #8]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:soul"
    bl _reg_find
    tbnz w0, #31, 6f
    bl _pt_type
    tbnz w0, #31, 6f
    ldp d0, d2, [sp]
    LITD d4, Lk_01
    fadd d1, d9, d4
    LITD d5, Lk_m02
    fmul d3, d11, d5
    fmul d5, d12, d5
    mov x1, #0
    bl _pt_add
6:  mov x0, x22
    bl _lr_float
    MOV32 w9, 0x3eb33333                ; 0.35f
    fmov s1, w9
    fcmp s0, s1
    b.pl 99f
    cbz w27, 99f
    mov x0, x26
    bl _lr_float
    MOV32 w9, 0x3ecccccd                ; 0.4f
    fmov s1, w9
    fmul s0, s0, s1
    MOV32 w9, 0x3f19999a                ; 0.6f
    fmov s3, w9
    fadd s4, s0, s3
    ldr w1, [x23, #GL_ESCAPE]
    bl Lsay
99: LEAVE

; Lsay(w1 sound, s3 volume, s4 pitch, x19 PL*, x21 LVL*): at the player
Lsay:
    tbnz w1, #31, 1f
    mov x0, x21
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    b _lvl_sound
1:  ret

; Lwear_boots(x19 PL*, x21 LVL*): enchant_effects.rs wear_boots(1): Unbreaking may save them, and the last use breaks them
Lwear_boots:
    ENTER
    ADR x20, _sv_inv
    add x23, x20, #FEET_SLOT*SK_SIZE
    ldr w24, [x23, #SK_ITEM]
    bl _vit_random
    mov x22, x0
    mov x2, x0
    mov x0, x23
    mov w1, #1
    mov w3, #0
    bl _combat_durability
    mov w25, w0
    ldr w10, [x20, #IV_CHANGED]
    add w10, w10, #1
    str w10, [x20, #IV_CHANGED]
    cbz w25, 9f
    mov w0, w24
    bl _stat_broke
    CSTR x0, "minecraft:entity.item.break"
    bl _snd_find
    mov w24, w0
    mov x0, x22
    bl _lr_float                        ; vitals.s Lbroke: 0.8, 0.8 to 1.2
    MOV32 w9, 0x3ecccccd
    fmov s1, w9
    fmul s0, s0, s1
    MOV32 w9, 0x3f4ccccd
    fmov s3, w9
    fadd s4, s3, s0
    mov w1, w24
    bl Lsay
9:  LEAVE

; Lflow(w0 x, w1 y, w2 z, x3 double out[3]): player.s's _player_flow_fn
Lflow:
    mov x4, x3
    mov w3, w2
    mov w2, w1
    mov w1, w0
    ADR x0, _lvl_main
    b _ent_flow

; _glide_fn(w0 what, x1 PL*, s0) -> w0. _player_glide_fn of player.s:
;   0  may the player glide: bit 0 an elytra with some use left is on and nothing levitates, bit 1 a server ends the glide
;   1  one tick of gliding changes PL_VEL
;   2  the elytra wears by one
;   3  s0 damage from flying into a wall
FN _glide_fn
    cmp w0, #1
    b.hi 2f
    b.lo 3f
    b _glide_move
3:  b _glide_worn
2:
    ADR x9, _rm_active                  ; a server counts wear and damage itself
    ldr w9, [x9]
    cbnz w9, 1f
    cmp w0, #2
    b.eq Lwear
    b Lwall
1:  ret

; _glide_worn() -> w0 as _glide_fn(0). item_sync.rs can_glide_using: not when one more use would break it.
; An elytra in the chest slot only; an item made a glider by its components does not count.
FN _glide_worn
    ENTER
    bl Lids
    mov x19, x9
    ADR x20, _sv_inv
    add x20, x20, #IV_CHEST*SK_SIZE
    mov w21, #0
    ldr w9, [x20, #SK_COUNT]
    cmp w9, #0
    b.le 1f
    ldr w9, [x20, #SK_ITEM]
    ldr w10, [x19, #GL_ELYTRA]
    cmp w9, w10
    b.ne 1f
    mov x0, x20
    bl _item_maxdmg
    cmp w0, #0
    b.le 2f
    ldr w9, [x20, #SK_DAMAGE]
    add w9, w9, #1
    cmp w9, w0
    b.ge 1f
2:  ADR x0, _sv_vit
    ldr w1, [x19, #GL_LEVIT]
    bl _vit_effect
    lsr w21, w0, #31                    ; -1 without it
1:  ADR x9, _rm_active
    ldr w9, [x9]
    cmp w9, #0
    cset w9, ne
    orr w0, w21, w9, lsl #1
    LEAVE

; _glide_move(x1 PL*): LivingEntity.updateFallFlyingMovement. motion.rs fall_flying_movement, bit for bit
FN _glide_move
    ENTER 32
    mov x19, x1
    ldr s0, [x19, #PL_PITCH]
    MOV32 w9, DEG_TO_RAD_BITS
    fmov s1, w9
    fmul s0, s0, s1
    fcvt d8, s0                         ; lean
    mov x0, sp
    ldr s0, [x19, #PL_PITCH]
    ldr s1, [x19, #PL_YAW]
    bl _jm_look
    fmov d0, d8
    bl _fj_cos                          ; the exact one here, not the table
    fmul d9, d0, d0                     ; lift
    fmov d0, d8
    bl _jm_sin
    fneg s0, s0
    fcvt d7, s0                         ; -sin(lean)
    ldp d10, d11, [sp]                  ; look
    ldr d12, [sp, #16]
    fmul d0, d10, d10
    fmul d1, d12, d12
    fadd d0, d0, d1
    fsqrt d13, d0                       ; look_h
    ldp d2, d3, [x19, #PL_VEL]
    ldr d4, [x19, #PL_VEL+16]
    fmul d0, d2, d2
    fmul d1, d4, d4
    fadd d0, d0, d1
    fsqrt d14, d0                       ; move_h
    fmov d0, #0.75
    fmul d0, d9, d0
    fmov d1, #-1.0
    fadd d0, d1, d0
    LITD d1, Lk_gravity
    LITD d5, Lk_slowfall                ; effective_gravity: Slow Falling, unless it goes up
    ADR x9, _player_fx
    ldr w9, [x9, #MV_BITS]
    and w9, w9, #1
    fcmp d3, #0.0
    csel w9, w9, wzr, ls
    cmp w9, #0
    fcsel d1, d1, d5, eq
    fmul d0, d1, d0
    fadd d3, d3, d0
    fcmp d13, #0.0
    b.le 3f                             ; straight up or down: no way to the side
    fcmp d3, #0.0
    b.pl 1f
    LITD d0, Lk_m01                     ; falling turns into speed
    fmul d0, d3, d0
    fmul d0, d0, d9                     ; convert
    fmul d1, d10, d0
    fdiv d1, d1, d13
    fadd d2, d2, d1
    fadd d3, d3, d0
    fmul d1, d12, d0
    fdiv d1, d1, d13
    fadd d4, d4, d1
1:  fcmp d8, #0.0
    b.pl 2f
    fmul d0, d14, d7                    ; looking up: speed turns into height
    LITD d1, Lk_004
    fmul d0, d0, d1
    fmul d1, d10, d0
    fdiv d1, d1, d13
    fsub d2, d2, d1
    LITD d1, Lk_32
    fmul d1, d0, d1
    fadd d3, d3, d1
    fmul d1, d12, d0
    fdiv d1, d1, d13
    fsub d4, d4, d1
2:  LITD d5, Lk_01                      ; and turns towards the look
    fdiv d0, d10, d13
    fmul d0, d0, d14
    fsub d0, d0, d2
    fmul d0, d0, d5
    fadd d2, d2, d0
    fdiv d0, d12, d13
    fmul d0, d0, d14
    fsub d0, d0, d4
    fmul d0, d0, d5
    fadd d4, d4, d0
3:  LITD d0, Lk_099
    LITD d1, Lk_098
    fmul d2, d2, d0
    fmul d3, d3, d1
    fmul d4, d4, d0
    stp d2, d3, [x19, #PL_VEL]
    str d4, [x19, #PL_VEL+16]
    LEAVE
.section __TEXT,__literal8,8byte_literals
.p2align 3
Lk_gravity: .double 0.08
Lk_slowfall: .double 0.01
Lk_02: .quad 0x3fc99999a0000000         ; 0.2f, movement_support.rs LEGACY_SUPPORT_OFFSET
Lk_m01: .double -0.1
Lk_m02: .double -0.2
Lk_1em10: .double 1e-10
Lk_03f: .quad 0x3fd3333340000000        ; 0.3f
Lk_01: .double 0.1
Lk_004: .double 0.04
Lk_32: .double 3.2
Lk_099: .quad 0x3fefae1480000000        ; 0.99f
Lk_098: .quad 0x3fef5c2900000000        ; 0.98f
.text

; _glide_boost(PL*): one tick of a rocket that pulls this player, who only feels it while gliding.
; fireworks.rs follow_own_player. Called where projectile.s moves a rocket held by the player.
FN _glide_boost
    ldr w9, [x0, #PL_FLAGS]
    tbz w9, #27, 9f                     ; PF_GLIDE
    ENTER 32
    mov x19, x0
    mov x0, sp
    ldr s0, [x19, #PL_PITCH]
    ldr s1, [x19, #PL_YAW]
    bl _jm_look
    add x0, x19, #PL_VEL
    mov x1, sp
    bl _proj_boost
    LEAVE
9:  ret

; _glide_pull(): the same for the player of this world
FN _glide_pull
    ADR x9, gl_pl
    ldr x0, [x9]
    cbz x0, 1f
    b _glide_boost
1:  ret

; Lwear(): LivingEntity.updateFallFlying, every 20 ticks. Unbreaking may save it; a creative player's never wears
Lwear:
    ENTER
    mov x19, x1
    bl _vit_random
    mov x2, x0
    ADR x0, _sv_inv
    add x0, x0, #IV_CHEST*SK_SIZE
    mov w1, #1
    ldr w9, [x19, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w3, eq
    bl _combat_durability
    ADR x9, _sv_inv
    ldr w10, [x9, #IV_CHANGED]
    add w10, w10, #1
    str w10, [x9, #IV_CHANGED]
    LEAVE

; Lwall(x1 PL*, s0 damage): LivingEntity.handleFallFlyingCollisions, with the sound of a fall
Lwall:
    ENTER
    mov x19, x1
    fmov s8, s0
    CSTR x0, "minecraft:entity.player.small_fall"
    CSTR x1, "minecraft:entity.player.big_fall"
    fcvtzs w9, s8
    cmp w9, #4
    csel x0, x0, x1, le
    bl _snd_find
    mov w1, w0
    tbnz w1, #31, 1f
    ADR x9, gl_lvl
    ldr x0, [x9]
    cbz x0, 1f
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
1:  bl Lids
    ldr w1, [x9, #GL_WALL]
    ADR x0, _sv_vit
    fmov s0, s8
    mov x2, #0
    bl _vit_hurt
    LEAVE
.subsections_via_symbols
