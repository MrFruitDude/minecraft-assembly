; Potent sulfur: the gas over it makes the living sick, and with something hot below it is a geyser that throws up what is in its water.
; Ported from reference/horizon/crates: horizon-client/src/game/blocks/potent_sulfur.rs (G),
; horizon-client-render/src/potent_sulfur.rs (R). Which of its five states the block is in, blocktick.s decides (_bx_sulfur).
;
; Its entity is only saved data (BE_KIND 0). _trial_be_tick passes every tick on that is not its own, the last of the chain:
; _sulfur_be_tick. In a server's world remote.s has _trial_client_tick run what is only seen, and that calls _sulfur_client.
;
; Not here: other players than this game's own are neither sick nor thrown (their games throw them), and the push runs with the
; block entities, not between the moving pistons.
;
; Registers: x19 LVL*, x20 BE*, x23 P of the block, w24 its state's SULFUR_, w25 blocks of water over it, x28 _bx. Main thread.
.include "blk.inc"
.include "ge.inc"
.set TAG_INT, 3                     ; nbt.s
.set NV_SIZE, 48
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

; of the block entity. 96-111 are trial.s's list
.set SU_COUNT, 64                   ; i32 seconds until it changes, -1: to be drawn
.set SU_FLAGS, 68                   ; u32 SUF_
.set SU_ERUPT, 72                   ; i64 game time its plume counts from
.set SUF_READ, 1                    ; SU_COUNT counts, the saved data was read
.set SUF_TIME, 2                    ; SU_ERUPT too

.set WATER_ABOVE, 4                 ; R ALLOWED_WATER_BLOCKS_ABOVE
.set EVERY_GAS, 10                  ; G EFFECT_APPLICATION_FREQUENCY_TICKS
.set SICK_TICKS, 80                 ; G EFFECT_DURATION_IN_TICKS
.set PLAYER_ID, 0x7fffffff          ; the player for vehicle.s
.set NEAR_MAX, 128                  ; entities one geyser looks at
.set PO_FLAGS, 32                   ; particle.s
.set PO_WATER, 92
.set PO_SZ, 112
.set POF_GEYSER, 2
.set RAYHIT, 64                     ; explode.s, room for an RH

.zerofill __DATA,__bss,su_ids,32,3
.set I_TYPE, 0                      ; block entity type
.set I_NAUSEA, 4                    ; effect
.set I_PGAS, 8                      ; particles
.set I_PGEYSER, 12
.set I_SERUPT, 16                   ; sounds
.set I_SCONT, 20
.zerofill __DATA,__bss,su_still,256,3   ; u8 by entity type: 1 no geyser moves it

.section __TEXT,__const
; What Horizon's push leaves out: #not_affected_by_geysers, and what is not one of its lists of mobs, items, primed TNT, projectiles,
; boats and carts (G launch_entity_ticker). A player's own game pushes them
su_names:
.irp n, ender_dragon, player, mannequin, armor_stand, experience_orb, falling_block, end_crystal, item_frame, glow_item_frame, painting, leash_knot, marker, interaction, block_display, item_display, text_display, area_effect_cloud, ominous_item_spawner, lightning_bolt, evoker_fangs
    .asciz "minecraft:\n"
.endr
    .byte 0
su_key: .asciz "countdown"
    .byte 0
.text

; Functions of modules that may be missing: 0. In a section of its own, so a plain bl reaches the real one
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _pt_add, _pt_type, _se_play
    .globl \f
    .weak_definition \f
    .p2align 2
\f:
    mov x0, #0
    ret
.endr
.text
.p2align 2

; _sulfur_init(): looks up names. From _sbk_init, after the pack is open. Again is fine
FN _sulfur_init
    ENTER
    ADR x19, su_ids
    CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:potent_sulfur"
    bl _reg_find
    str w0, [x19, #I_TYPE]
    CSTR x0, "minecraft:nausea"
    bl _eff_find
    str w0, [x19, #I_NAUSEA]
.macro SUPART name, at
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    bl _pt_type
    str w0, [x19, #\at]
.endm
    SUPART noxious_gas_cloud, I_PGAS
    SUPART geyser, I_PGEYSER
    CSTR x0, "minecraft:block.potent_sulfur.geyser_eruption_active"
    bl _snd_find
    str w0, [x19, #I_SERUPT]
    CSTR x0, "minecraft:block.potent_sulfur.geyser_continuous_eruption_active"
    bl _snd_find
    str w0, [x19, #I_SCONT]
    ADR x20, su_names
    ADR x21, su_still
1:  ldrb w9, [x20]
    cbz w9, 3f
    mov x0, x20
    bl _ent_find
    cmp w0, #255
    b.hi 2f                         ; also a name nobody knows
    mov w9, #1
    strb w9, [x21, w0, uxtw]
2:  mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    b 1b
3:  LEAVE

; ================================================================ what the block sees

; su_passes(w0 state) -> w0 1 when gas and geyser go through (R is_geyser_passable_block): air, water, what has no collision shape.
; Scaffolding has none for somebody below it. Leaf, x9-x11, x16, x17
su_passes:
    BNSF w0, SF_AIR, 1f
    b 3f
1:  BEQB w0, water, 3f
    BEQB w0, scaffolding, 3f
    STREC x9, w0
    ldrh w9, [x9, #ST_COLL]
    ADR x10, _ent_g
    ldr x10, [x10, #G_SHAPES]
    add x10, x10, x9, lsl #3
    ldr w9, [x10, #4]
    cmp w9, #0
    cset w0, eq
    ret
3:  mov w0, #1
    ret

; su_source(x23) -> w0 1, x2 P of the block over the water and w1 how many blocks of water: where the gas comes out
; (R find_noxious_gas_source_block). 0 when something solid or too much water is over it
su_source:
    ENTER
    mov w21, #0
1:  UNP x23
    add w2, w2, w21
    add w2, w2, #1
    PK x22, w1, w2, w3
    GET x22
    mov w24, w0
    FLU w9, w24
    MOV32 w10, 0x0801               ; a source of water, also in a block
    cmp w9, w10
    b.ne 2f
    BEQB w24, water, 3f
    mov w0, w24
    bl su_passes
    cbnz w0, 3f
    b 8f
2:  mov w0, w24
    bl su_passes
    cbz w0, 8f
    mov w1, w21
    b 9f
3:  add w21, w21, #1
    cmp w21, #WATER_ABOVE
    b.ls 1b
8:  mov w0, #0
9:  mov x2, x22
    LEAVE
.macro SOURCE none                  ; w25 and x27 from it, or on to \none
    bl su_source
    cbz w0, \none
    mov w25, w1
    mov x27, x2
.endm

; su_column(x23, w25) -> d0-d5: the box things are thrown in: the block over the sulfur and as far up as nothing is in the way, at
; most six blocks for each of water (R unobstructed_block_count, G launch_area)
su_column:
    ENTER
    mov w9, #6
    mul w22, w25, w9
    mov w21, #0
1:  cmp w21, w22
    b.ge 2f
    UNP x23
    add w2, w2, w21
    add w2, w2, #1
    PK x24, w1, w2, w3
    GET x24
    bl su_passes
    cbz w0, 2f
    add w21, w21, #1
    b 1b
2:  UNP x23
    add w4, w2, #1                  ; without room it is the block itself and the one below
    add w5, w2, #2
    subs w9, w21, #1
    add w10, w4, w9
    csel w4, w10, w4, mi
    add w10, w5, w9
    csel w5, w10, w5, pl
    scvtf d0, w1
    scvtf d1, w4
    scvtf d2, w3
    scvtf d4, w5
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d5, d2, d6
    LEAVE

; su_reached(d0-d2 a pair of eyes, x27 where the gas comes out) -> w0 1 (R can_be_reached_by_noxious_gas): within three blocks, in a
; block gas goes through, a block above water that the water of the geyser is seen from
.set RE_FROM, 0
.set RE_TO, 24
.set RE_HIT, 48
su_reached:
    ENTER RE_HIT+RAYHIT
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    PK x21, w1, w2, w3
    GET x21
    bl su_passes
    cbz w0, 9f
    UNP x27
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #0.5
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    fsub d3, d0, d8
    fsub d4, d1, d9
    fsub d5, d2, d10
    fmul d3, d3, d3
    fmadd d3, d4, d4, d3
    fmadd d3, d5, d5, d3
    ldr d4, su_nine
    mov w0, #0
    fcmp d3, d4
    b.gt 9f
    fmov d6, #1.0
    fsub d1, d1, d6
    stp d0, d1, [sp, #RE_FROM]
    str d2, [sp, #RE_FROM+16]
    fsub d9, d9, d6
    stp d8, d9, [sp, #RE_TO]
    str d10, [sp, #RE_TO+16]
    fcvtms w1, d8
    fcvtms w2, d9
    fcvtms w3, d10
    PK x21, w1, w2, w3
    GET x21
    FLU w9, w0
    MOV32 w10, 0x0801
    mov w0, #0
    cmp w9, w10
    b.ne 9f
    mov x0, x19
    add x1, sp, #RE_FROM
    add x2, sp, #RE_TO
    add x3, sp, #RE_HIT
    bl _xpl_ray
    eor w0, w0, #1
9:  LEAVE
.p2align 3
su_nine: .double 9.0

; su_player() -> x10 PL* and its box d0-d5, or x10 0: the local player lives in the level x19 and is no spectator. Leaf
su_player:
    ADR x9, _ent_g
    ldp x10, x11, [x9, #G_PLAYER]
    cbz x10, 9f
    ldr x12, [x9, #G_PLEVEL]
    cmp x12, x19
    b.ne 8f
    ldr w12, [x9, #G_PFLAGS]
    tst w12, #EPF_SPECTATOR
    b.ne 8f
    cbz x11, 1f
    ldr s0, [x11, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 8f
1:  ldp d0, d1, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    LF s6, 0.3
    PLHEIGHT s7, x10
    fcvt d6, s6
    fcvt d7, s7
    fadd d3, d0, d6
    fadd d4, d1, d7
    fadd d5, d2, d6
    fsub d0, d0, d6
    fsub d2, d2, d6
    ret
8:  mov x10, #0
9:  ret
; su_meets(x0 f64[6]) -> w0 1 when the box d0-d5 meets the one at x0. Leaf
su_meets:
    ldp d16, d17, [x0]
    ldp d18, d19, [x0, #16]
    ldp d20, d21, [x0, #32]
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    cset w9, mi
    fcmp d16, d3
    fccmp d17, d4, #0, mi
    fccmp d18, d5, #0, mi
    cset w0, mi
    and w0, w0, w9
    ret

; ================================================================ the server's side

; _sulfur_be_tick(BE*): from _trial_be_tick for everything else that is only saved data (G tick_potent_sulfur, then
; client_tick_potent_sulfur: this game is both)
FN _sulfur_be_tick
    ldr w9, [x0, #BE_TYPE]
    ADR x10, su_ids
    ldr w10, [x10, #I_TYPE]
    cmp w9, w10
    b.eq 1f
    b _creak_be_tick
1:  ENTER
    mov x20, x0
    ADR x28, _bx
    ldr x19, [x20, #BE_LEVEL]
    cbz x19, 9f
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 9f
    str x19, [x28, #BX_LVL]
    bl su_state
    cbz w24, 9f                     ; dry, or no such block
    ldr w1, [x20, #BE_POS]
    ldr w2, [x20, #BE_POS+8]
    asr w1, w1, #4
    asr w2, w2, #4
    bl _sculk_ticking
    cbz w0, 9f
    cmp w24, #SULFUR_ERUPTING
    b.hs 2f
    cmp w24, #SULFUR_WET
    b.eq 3f
    bl su_countdown
3:  bl su_gas
    b 8f
2:  bl su_throw
    cmp w24, #SULFUR_CONTINUOUS
    b.eq 8f
    bl su_countdown
8:  mov x0, x20
    bl _sulfur_client
9:  LEAVE

; su_state(x20 BE*) -> x23, w26 the state there, w24 SULFUR_, 0 also for another block
su_state:
    str x30, [sp, #-16]!
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    PK x23, w9, w10, w11
    GET x23
    mov w26, w0
    mov w24, #0
    BNISA w26, PotentSulfur, 1f
    GP w26, potent_sulfur_state
    mov w24, w0
1:  ldr x30, [sp], #16
    ret

; su_open(x20 BE*): SU_COUNT from the saved data, the first time
su_open:
    ldr w9, [x20, #SU_FLAGS]
    tbz w9, #0, 1f
    ret
1:  ENTER NV_SIZE
    orr w9, w9, #SUF_READ
    str w9, [x20, #SU_FLAGS]
    mov w9, #-1
    str w9, [x20, #SU_COUNT]
    mov x0, sp
    mov x1, x20
    ADR x2, su_key
    bl _bg_rawget
    cmp w0, #TAG_INT
    b.ne 2f
    mov x0, sp
    bl _nbtr_int
    str w0, [x20, #SU_COUNT]
2:  LEAVE

; su_countdown(x20, x23, w24, w26): once a second: until a geyser erupts, or has enough (G server_waiting_countdown_ticker). How long it
; takes is always the same for one place and depth
.set GEYSER_SALT, 0xca1de12a           ; -904011478, G
.set CD_XR, 0
.set CD_POS, 32
.set CD_AT, 48
su_countdown:
    ldr x9, [x19, #LVL_TIME]
    mov x10, #20
    sdiv x11, x9, x10
    msub x11, x11, x10, x9
    cbz x11, 1f
    ret
1:  ENTER 96
    SOURCE 9f
    bl su_open
    ldr w21, [x20, #SU_COUNT]
    cmp w21, #0
    b.gt 4f
    ldr x1, [x19, #LVL_SEED]
    MOV32 w9, GEYSER_SALT
    sxtw x9, w9
    eor x1, x1, x9
    add x0, sp, #CD_XR
    bl _xr_seed
    add x0, sp, #CD_XR
    add x1, sp, #CD_POS
    bl _xr_fork_pos
    UNP x23
    mov w4, w3
    mov w3, w2
    mov w2, w1
    add x0, sp, #CD_AT
    add x1, sp, #CD_POS
    bl _xr_at
    sub w22, w25, #1
    cmp w24, #SULFUR_DORMANT
    b.ne 2f
    add x0, sp, #CD_AT
    mov w1, #16
    bl _xr_bound
    mov w9, #10
    madd w21, w22, w9, w0
    add w21, w21, #15
    b 3f
2:  add x0, sp, #CD_AT
    bl _xr_int
    add x0, sp, #CD_AT
    mov w1, #2
    bl _xr_bound
    add w21, w22, w0
    add w21, w21, #1
3:  cmp w21, #0
    b.le 5f
4:  sub w21, w21, #1
5:  str w21, [x20, #SU_COUNT]
    cbnz w21, 9f
    mov w22, #SULFUR_ERUPTING
    cmp w24, #SULFUR_DORMANT
    mov w9, #SULFUR_DORMANT
    csel w22, w22, w9, eq
    mov w21, w26
    SP w21, potent_sulfur_state, w22
    mov x0, x23
    mov w1, w21
    bl _bx_set3
    cmp w22, #SULFUR_DORMANT
    b.ne 9f
    GEV x23, block_deactivate, w26
9:  LEAVE

; su_gas(x20, x23): every ten ticks the living around the gas whose eyes it reaches get sick (G server_nausea_effect_ticker)
.set GA_BOX, 0
.set GA_OUT, 48
su_gas:
    ldr x9, [x19, #LVL_TIME]
    mov x10, #EVERY_GAS
    sdiv x11, x9, x10
    msub x11, x11, x10, x9
    cbz x11, 1f
    ret
1:  ENTER GA_OUT+8*NEAR_MAX
    ADR x22, su_ids
    ldr w9, [x22, #I_NAUSEA]
    tbnz w9, #31, 9f
    SOURCE 9f
    UNP x27                         ; the block the gas comes out of and 2.5 to each side
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #1.0
    fmov d7, #2.5
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    fsub d0, d0, d7
    fsub d2, d2, d7
    fadd d3, d3, d7
    fadd d5, d5, d7
    stp d0, d1, [sp, #GA_BOX]
    stp d2, d3, [sp, #GA_BOX+16]
    stp d4, d5, [sp, #GA_BOX+32]
    bl su_player
    cbz x10, 2f
    mov x21, x10
    add x0, sp, #GA_BOX
    bl su_meets
    cbz w0, 2f
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS+16]
    ldr s3, [x21, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    bl su_reached
    cbz w0, 2f
    ldr w9, [x22, #I_NAUSEA]
    sub sp, sp, #EI_SIZE
    stp w9, wzr, [sp]
    mov w9, #SICK_TICKS
    mov w10, #7                     ; ambient, with particles and an icon
    stp w9, w10, [sp, #EI_DUR]
    ADR x0, _ent_g
    ldr x0, [x0, #G_PLAYER+8]
    mov x1, sp
    cbz x0, 11f
    bl _vit_effect_add
11: add sp, sp, #EI_SIZE
2:  mov x0, x19
    add x1, sp, #GA_BOX
    add x2, sp, #GA_OUT
    mov w3, #NEAR_MAX
    bl _ent_in_box
    mov w21, w0
    add x24, sp, #GA_OUT
3:  cbz w21, 9f
    sub w21, w21, #1
    ldr x26, [x24], #8
    ldr w9, [x26, #EN_FLAGS]
    mov w10, #EF2_REMOVED
    orr w10, w10, #EF2_ALIVE
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 3b
    ldr s0, [x26, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 3b
    ldr w9, [x26, #EN_TYPE]
    ADR x10, su_still
    ldrb w9, [x10, w9, uxtw]        ; other players and stands. The dragon is none of the kinds near water
    cbnz w9, 3b
    mov x0, x26
    bl _ent_eye_y
    fmov d1, d0
    ldr d0, [x26, #EN_POS]
    ldr d2, [x26, #EN_POS+16]
    bl su_reached
    cbz w0, 3b
    mov x0, x26
    ldr w1, [x22, #I_NAUSEA]
    mov w2, #0
    mov w3, #SICK_TICKS
    mov w4, #6
    bl _ent_add_effect
    b 3b
9:  LEAVE

; su_limit(w25) -> d8 the speed up that is enough: 0.3 and a tenth for each block of water; d9 what a tick gives. Leaf
su_limit:
    LF s8, 0.3
    fcvt d8, s8
    ldr d9, su_tenth
    scvtf d10, w25
    fmul d10, d10, d9
    fadd d8, d8, d10
    LF s9, 0.2
    fcvt d9, s9
    ret
.p2align 3
su_tenth: .double 0.1

; su_throw(x20, x23): what is in the column goes up (G launch_entity_ticker). Who rides something is moved by that, but does not fall
; as deep either
su_throw:
    ENTER GA_OUT+8*NEAR_MAX
    SOURCE 9f
    bl su_column
    stp d0, d1, [sp, #GA_BOX]
    stp d2, d3, [sp, #GA_BOX+16]
    stp d4, d5, [sp, #GA_BOX+32]
    bl su_limit
    mov x0, x19
    add x1, sp, #GA_BOX
    add x2, sp, #GA_OUT
    mov w3, #NEAR_MAX
    bl _ent_in_box
    mov w21, w0
    add x24, sp, #GA_OUT
    ADR x22, su_still
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x26, [x24], #8
    ldp w9, w10, [x26, #EN_TYPE]
    tst w10, #EF2_REMOVED
    b.ne 1b
    ldrb w9, [x22, w9, uxtw]
    ldr s0, [x26, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 3f
    tst w10, #EF2_ALIVE
    b.eq 1b
    ldr d1, [x26, #EN_VEL+8]        ; Entity.checkFallDistanceAccumulation
    fmov d2, #-0.5
    fcmp d1, d2
    b.le 2f
    fmov d2, #1.0
    ldr d3, [x26, #EN_FALL]
    fcmp d3, d2
    b.le 2f
    str d2, [x26, #EN_FALL]
2:  cbnz w9, 1b
    ldr w0, [x26, #EN_ID]
    bl _veh_of
    cbnz w0, 1b
    b 4f
3:  cbnz w9, 1b
4:  ldr d1, [x26, #EN_VEL+8]
    fcmp d1, d8
    b.pl 1b
    fadd d1, d1, d9
    str d1, [x26, #EN_VEL+8]
    b 1b
9:  LEAVE

; ================================================================ what this game sees and does to its own player

; _sulfur_client(BE*): one tick of what is only seen, and the push of the local player (G client_tick_potent_sulfur). For _sulfur_be_tick,
; and for _trial_client_tick in a server's world. x19 LVL* and x28 _bx with BX_LVL are set
FN _sulfur_client
    ENTER PO_SZ
    mov x20, x0
    bl su_state
    cbz w24, 9f
    ldr x21, [x19, #LVL_TIME]
    ldr w9, [x20, #SU_FLAGS]
    tbnz w9, #1, 1f                 ; the first tick of one that was loaded
    orr w9, w9, #SUF_TIME
    str w9, [x20, #SU_FLAGS]
    str x21, [x20, #SU_ERUPT]
1:  ADR x22, su_ids
    mov x10, #20
    cmp w24, #SULFUR_ERUPTING
    b.hs 3f
    sdiv x11, x21, x10
    msub x11, x11, x10, x21
    cbnz x11, 9f
    SOURCE 9f
    ldr w0, [x22, #I_PGAS]
    tbnz w0, #31, 9f
    UNP x27
    fmov d6, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    movi d3, #0
    movi d4, #0
    movi d5, #0
    mov x1, #0
    bl _pt_add
    b 9f
3:  SOURCE 9f                       ; and nobody is thrown
    ldr x9, [x20, #SU_ERUPT]
    sub x21, x21, x9
    mov x10, #20
    sdiv x11, x21, x10
    msub x11, x11, x10, x21
    cbnz x11, 5f
    ldr w0, [x22, #I_PGEYSER]
    tbnz w0, #31, 4f
    mov x0, sp
    mov x1, #PO_SZ
    bl _bzero
    fmov v0.4s, #1.0                ; white, scale 1: as _pt_simple of particle.s
    str q0, [sp]
    str d0, [sp, #16]
    mov w9, #POF_GEYSER
    str w9, [sp, #PO_FLAGS]
    str w25, [sp, #PO_WATER]
    UNP x27
    fmov d6, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d6
    fadd d2, d2, d6
    movi d3, #0
    movi d4, #0
    movi d5, #0
    ldr w0, [x22, #I_PGEYSER]
    mov x1, sp
    bl _pt_add
4:  mov x10, #40
    sdiv x11, x21, x10
    msub x11, x11, x10, x21
    cbnz x11, 5f
    ldp w0, w9, [x22, #I_SERUPT]
    cmp w24, #SULFUR_CONTINUOUS
    csel w0, w9, w0, eq
    tbnz w0, #31, 5f
    UNP x27
    fmov d6, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    fmov s3, #1.0
    fmov s4, #1.0
    mov w1, #-1
    bl _se_play
5:  bl su_throwme
9:  LEAVE

; su_throwme(x23, w25): the local player in the column, who does not fly nor ride (G launch_local_player_ticker)
su_throwme:
    ENTER 48
    bl su_player
    cbz x10, 9f
    mov x21, x10
    bl su_column
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    bl su_player
    mov x0, sp
    bl su_meets
    cbz w0, 9f
    bl su_limit
    ldr d1, [x21, #PL_VEL+8]
    fmov d2, #-0.5
    fcmp d1, d2
    b.le 1f
    fmov s2, #1.0
    ldr s3, [x21, #PL_FALL]
    fminnm s3, s3, s2
    str s3, [x21, #PL_FALL]
1:  ldr w9, [x21, #PL_FLAGS]
    tst w9, #PF_FLY
    b.ne 9f
    fcmp d1, d8
    b.pl 9f
    MOV32 w0, PLAYER_ID
    bl _veh_of
    cbnz w0, 9f
    ldr d1, [x21, #PL_VEL+8]
    fadd d1, d1, d9
    str d1, [x21, #PL_VEL+8]
9:  LEAVE

; ================================================================ what others tell it

; _sulfur_erupts(BE*): the block event of an eruption: the plume counts from now (G potent_sulfur_eruption_event). Any type. Leaf
FN _sulfur_erupts
    cbz x0, 1f
    ldr w9, [x0, #BE_TYPE]
    ADR x10, su_ids
    ldr w10, [x10, #I_TYPE]
    cmp w9, w10
    b.ne 1f
    ldr x9, [x0, #BE_LEVEL]
    cbz x9, 1f
    ldr x9, [x9, #LVL_TIME]
    str x9, [x0, #SU_ERUPT]
    ldr w9, [x0, #SU_FLAGS]
    orr w9, w9, #SUF_TIME
    str w9, [x0, #SU_FLAGS]
1:  ret
; _sulfur_reset(BE*): it has become dormant by its surroundings: the wait is drawn anew (resetCountdown). Any type. Leaf
FN _sulfur_reset
    cbz x0, 1f
    ldr w9, [x0, #BE_TYPE]
    ADR x10, su_ids
    ldr w10, [x10, #I_TYPE]
    cmp w9, w10
    b.ne 1f
    mov w9, #-1
    str w9, [x0, #SU_COUNT]
    ldr w9, [x0, #SU_FLAGS]
    orr w9, w9, #SUF_READ
    str w9, [x0, #SU_FLAGS]
1:  ret
; _sulfur_be_save(BE*): brings BE_RAW up to date. From _sbk_be_save. What was never read stays as it was
FN _sulfur_be_save
    ldr w9, [x0, #BE_TYPE]
    ADR x10, su_ids
    ldr w10, [x10, #I_TYPE]
    cmp w9, w10
    b.ne 2f
    ldr w9, [x0, #SU_FLAGS]
    tbz w9, #0, 1f
    ADR x1, su_key
    ADR x2, su_write
    mov x3, x0
    b _bg_rawput
1:  ret
2:  b _creak_be_save
su_write:                           ; (NW*, x1 BE*)
    ldrsw x2, [x1, #SU_COUNT]
    ADR x1, su_key
    b _nbtw_int

; a program without creaking.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _creak_be_tick, _creak_be_save
    .globl \f
    .weak_definition \f
    .p2align 2
\f:
    mov w0, #0
    ret
.endr
.text
