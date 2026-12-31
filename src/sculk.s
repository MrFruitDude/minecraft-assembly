; Game events and what listens to them: sculk sensors, calibrated sensors, shriekers, catalysts and the sculk they spread.
; Ported from reference/horizon/crates: horizon-client-render/src/sculk.rs (R), horizon-client/src/game/blocks/sculk.rs
; (G), horizon-world/src/level/sculk.rs (W), horizon-core/src/geometry/traversal.rs.
;
; Whoever does something that can be heard calls
;   _ge_post(LVL*, w1 GE_ of ge.inc, x2 source, x3 owner of a projectile, w4 block state it is about or -1, d0-d2 where)
; source and owner: 0 nobody, 1 the local player, else EN*. It returns at once while no listener is loaded, so nobody has
; to ask first. Block handlers (x28 = _bx) call _bx_ge(x0 P, w1 GE_, w2 state or -1) instead: its source is _ge_actor
; (same form), which who lets the player use or break a block sets before and clears after; within neighbour updates and
; in world generation there is none. Main thread.
;
; Listeners are found in the lists of block entities of the nine chunks around: no index that could be out of date.
; What a sensor waits for is a record of its own (SC), there only while it waits, and goes into the saved data (BE_RAW)
; when the chunk is saved. Entities in it are network ids: an EN* may be somebody else by the time it arrives.
.include "blk.inc"
.include "portal.inc"
.include "ge.inc"
.include "advance.inc"
.set TAG_INT, 3                     ; nbt.s
.set TAG_LONG, 4
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_PTR, 0
.set NV_ELEM, 24
.set NV_SIZE, 48
.set NI_SIZE, 32
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

; one of these per event on its way, and the context an event is posted with
.set VI_POS, 0                      ; f64[3]
.set VI_EV, 24                      ; u32 GE_ + 1, 0 none
.set VI_DIST, 28                    ; f32. In a context: i32 affected state or -1
.set CX_STATE, VI_DIST
.set VI_SRC, 32                     ; u32 SRC_, i32 network id
.set VI_OWN, 40                     ; the same for a projectile's owner
.set VI_UUID, 48                    ; u64[2] of the source as EN_UUID, 0 none
.set VI_OUUID, 64                   ; of the owner
.set VI_SIZE, 80
.set CX_FLAGS, 80                   ; u32 CF_
.set CX_BLOCK, 84                   ; i32[3] block of the position
.set CX_SIZE, 96
.set SRC_NONE, 0
.set SRC_PLAYER, 1
.set SRC_ENT, 2
.set CF_SPEC, 1                     ; a spectator
.set CF_CAREFUL, 2                  ; sneaks
.set CF_DAMP, 4                     ; muffles what it does: a warden, a wool item, or a woolly block
.set CF_PLAYER, 8                   ; the player, or steered or shot by them
.set CF_WARDEN, 16
; what a sensor or shrieker waits for
.set SC_CUR, 0                      ; VI on its way
.set SC_SEL, VI_SIZE                ; VI the best of a tick so far
.set SC_TICK, 2*VI_SIZE             ; i64 that tick
.set SC_TRAVEL, SC_TICK+8           ; i32 ticks until it arrives
.set SC_FLAGS, SC_TICK+12           ; u32 1 = just loaded, its particle has to be made again
.set SC_SIZE, SC_TICK+16
; of the block entity. blockent.s keeps 64-111 for the owner of a block that is only saved data
.set BS_PTR, 64                     ; SC*, a catalyst's CL*, or 0
.set BS_FLAGS, 72                   ; u32 1 = BE_RAW was read, what is here counts
.set BS_NUM, BE_VIBFREQ                   ; i32 last_vibration_frequency, a shrieker's warning_level
; kinds, in the order of sk_types
.set SK_SENSOR, 0
.set SK_CALIB, 1
.set SK_SHRIEKER, 2
.set SK_CATALYST, 3
.set PO_SCALE, 16                   ; particle.s
.set PO_FLAGS, 32
.set PO_TARGET, 64
.set PO_TICKS, 88
.set PO_SZ, 112
.set POF_TARGET, 4
.set PLAYER_ID, 0x7fffffff          ; the player for vehicle.s
.set EVERY_WARNING, 12000           ; WardenSpawnTracker.DECREASE_EVERY
.set WARN_COOLDOWN, 200

.globl _ge_on, _ge_actor, _ge_mob_fn, _sculk_warn
.zerofill __DATA,__common,_ge_on,4,2        ; u32 0 = no listening block is loaded
.zerofill __DATA,__common,_ge_actor,8,3     ; who changes blocks now: 0 nobody, 1 the local player, else EN*
.zerofill __DATA,__common,_ge_mob_fn,8,3    ; fn(LVL*, const CX*) for wardens and allays, called for every event, or 0
.zerofill __DATA,__common,_sculk_warn,16,3  ; i32 warning level, ticks since the last warning, cooldown: the player's
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _sculk_seat
_sculk_seat:
    .quad _sculk_warn, 16
    .quad 0
.zerofill __DATA,__bss,sk_types,4*4,3       ; u32 block entity types by SK_
.zerofill __DATA,__bss,sk_seen,4,2          ; u32 1 = one was met in this tick
.zerofill __DATA,__bss,sk_ids,48,3
.zerofill __DATA,__bss,sk_rng,32,3          ; for what is only seen
.set I_READY, 0                     ; u32
.set I_WARDEN, 4                    ; entity types
.set I_CAT, 8
.set I_OCELOT, 12
.set I_ITEM, 16
.set I_WOOL, 20                     ; item tag
.set I_DARK, 24                     ; effect
.set I_RULE, 28                     ; index of spawn_wardens
.set I_PVIB, 32                     ; particle types
.set I_PSOUL, 36
.set I_BEE, 40
.set I_BAT, 44

.section __TEXT,__const
sk_freq:                            ; u8 frequency, u8 GEF_ by GE_
.macro GE_ROW name, freq, flags
    .byte \freq, \flags
.endm
    GE_LIST GE_ROW
sk_names:
.macro GE_NAME name, freq, flags
    .asciz "minecraft:\name"
.endm
    GE_LIST GE_NAME
sk_keys: .asciz "last_vibration_frequency"
    .asciz "warning_level"
    .asciz "listener"
    .asciz "cursors"
    .byte 0
; SculkSensorBlock.RESONANCE_PITCH_BEND: the notes 0 0 2 4 6 7 9 10 12 14 15 18 19 21 22 24
.p2align 2
sk_pitch:                           ; f32 2^((note - 12) / 12) by frequency
    .float 0.5, 0.5, 0.561231017, 0.629960537, 0.707106769, 0.749153554, 0.840896428, 0.890898705
    .float 1, 1.12246203, 1.18920708, 1.41421354, 1.49830711, 1.68179286, 1.78179741, 2
.text

; Functions of modules that may be missing: 0. In a section of its own, so a plain bl reaches the real one
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.macro WEAK0 name
    .globl \name
    .weak_definition \name
    .p2align 2
\name:
    mov x0, #0
    ret
.endm
    WEAK0 _animal_steered           ; (EN*) -> 1 when a player rides and steers it (a saddled horse, a pig with a stick)
    WEAK0 _warden_new               ; (EN* or 0, d0 follow range bonus) -> 1: takes over a warden that a shrieker called (it
                                    ; emerges). With 0 it only says that there are wardens: without, none is called
    WEAK0 _adv_player               ; advance.s
    WEAK0 _pt_add                   ; particle.s
    WEAK0 _pt_type
    WEAK0 _trial_init               ; trial.s: spawners and vaults are only saved data too
    WEAK0 _trial_be_tick
    WEAK0 _trial_be_free
    WEAK0 _trial_be_save
    WEAK0 _trial_ent_init
    WEAK0 _trial_egg
.section __DATA,__fallback
.p2align 3
    .quad 0
.globl _passive_player_uuid             ; passive.s: u64[2], a guest's in their turn
.weak_definition _passive_player_uuid
_passive_player_uuid: .quad 0, 0
.text

; _sculk_init(): looks up names. After _blk_init, _ent_init and the rules. Again is fine
FN _sculk_init
    ENTER
    ADR x19, sk_types
.irp n, sculk_sensor, calibrated_sculk_sensor, sculk_shrieker, sculk_catalyst
    CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:\n"
    bl _reg_find
    str w0, [x19], #4
.endr
    ADR x19, sk_ids
.macro SKENT name, at
    CSTR x0, "minecraft:\name"
    bl _ent_find
    str w0, [x19, #\at]
.endm
    SKENT warden, I_WARDEN
    SKENT cat, I_CAT
    SKENT ocelot, I_OCELOT
    SKENT item, I_ITEM
    SKENT bee, I_BEE
    SKENT bat, I_BAT
    bl sk_kindinit
    mov w0, #1
    CSTR x1, "minecraft:dampens_vibrations"
    bl _tag_find
    str w0, [x19, #I_WOOL]
    CSTR x0, "minecraft:darkness"
    bl _eff_find
    str w0, [x19, #I_DARK]
    CSTR x0, "spawn_wardens"
    bl _rule_find
    str w0, [x19, #I_RULE]
.macro SKPART name, at
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    bl _pt_type
    str w0, [x19, #\at]
.endm
    SKPART vibration, I_PVIB
    SKPART sculk_soul, I_PSOUL
    ADR x0, sk_rng
    mov x1, #0x5c01
    bl _lr_seed
    mov w9, #1
    str w9, [x19, #I_READY]
    bl _trial_init
    LEAVE

; ================================================================ posting

; _ge_act(x0 0, 1 the player, or EN*): who acts from now on, the source of what the block handlers tell (Horizon:
; with_player_actor around break_block_as_player and use_item_as_player)
FN _ge_act
    ADR x9, _ge_actor
    str x0, [x9]
    ret

; _bx_ge(x0 P, w1 GE_, w2 state or -1): from a block handler, x28 = _bx (W Sim::game_event). _bx_ge0: nobody did it
FN _bx_ge0
    mov w3, #0
    b sk_bxge
FN _bx_ge
    mov w3, #1
sk_bxge:
    ADR x16, _ge_on
    ldr w16, [x16]
    ADR x17, _ge_mob_fn
    ldr x17, [x17]
    cbnz x17, 1f
    cbnz w16, 1f
    ret
1:  ldr x16, [x28, #BX_GEN]
    cbnz x16, 3f
    mov w4, w2
    mov w5, w1
    ADR x16, _ge_actor
    ldr x16, [x16]
    ldr w17, [x28, #BX_CNT]
    cmp w17, #0
    ccmp w3, #0, #4, eq
    csel x6, x16, xzr, ne
    UNP x0
    fmov d3, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    ldr x0, [x28, #BX_LVL]
    mov w1, w5
    mov x2, x6
    mov x3, #0
    b _ge_post
3:  ret

; _ge_post(LVL*, w1 GE_, x2 source, x3 owner, w4 state or -1, d0-d2 where): see above (G post_game_event_with)
FN _ge_post
    ADR x9, _ge_on
    ldr w9, [x9]
    ADR x10, _ge_mob_fn
    ldr x10, [x10]
    cbnz x10, 1f
    cbz w9, 9f
    ; without wardens and allays only what sensors and shriekers can hear counts
    cmp w1, #GE_sculk_sensor_tendrils_clicking
    b.eq 1f
    ADR x9, sk_freq
    add x9, x9, w1, uxtw #1
    ldrb w9, [x9]
    cbz w9, 9f
1:  ldr w9, [x0, #LVL_AUTH]         ; a server's world: the server hears
    cbz w9, 9f
    ENTER CX_SIZE
    mov x19, x0
    add w1, w1, #1
    stp d0, d1, [sp, #VI_POS]
    str d2, [sp, #VI_POS+16]
    stp w1, w4, [sp, #VI_EV]
    mov x0, x2
    bl sk_ref
    str x0, [sp, #VI_SRC]
    mov x0, x3
    bl sk_ref
    str x0, [sp, #VI_OWN]
    stp xzr, xzr, [sp, #VI_UUID]
    stp xzr, xzr, [sp, #VI_OUUID]
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    mov x0, sp
    bl sk_fill
    mov x0, sp
    bl sk_send
    LEAVE
9:  ret
; sk_ref(x0 0, 1 or EN*) -> x0 u32 SRC_ | id << 32. Leaf, x9
sk_ref:
    cmp x0, #1
    b.ls 1f
    ldr w9, [x0, #EN_ID]
    mov x0, #SRC_ENT
    bfi x0, x9, #32, #32
1:  ret
; sk_ent(x0 as sk_ref gives it) -> x0 EN* or 0
sk_ent:
    cmp w0, #SRC_ENT
    b.ne 1f
    lsr x0, x0, #32
    b _ent_by_id
1:  mov x0, #0
    ret
; sk_plid(x0 u64[2]): the UUID of the player whose turn it is, unless one is there (vibration_uuid, current_sculk_player_uuid).
; It is only saved. Leaf, x9-x11
sk_plid:
    ldp x9, x10, [x0]
    orr x9, x9, x10
    cbnz x9, 1f
    GOT x11, _passive_player_uuid
    ldp x9, x10, [x11]
    stp x9, x10, [x0]
1:  ret
; sk_steered(x0 as sk_ref gives it) -> w0 1 when it is the player or is steered by them (tryGetPlayer)
sk_steered:
    cmp w0, #SRC_PLAYER
    b.eq 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl sk_ent
    cbz x0, 2f
    bl _animal_steered
2:  ldp x29, x30, [sp], #16
1:  ret

; sk_fill(x0 CX* with position, state, source and owner, UUIDs already known or 0): the rest of it (G player_context,
; context_of_mob, entity_event_context, with_projectile_owner, with_vibration_uuids). x28 = _bx
sk_fill:
    ENTER
    mov x20, x0
    mov w21, #0
    ldp d0, d1, [x20, #VI_POS]
    ldr d2, [x20, #VI_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x20, #CX_BLOCK]
    str w11, [x20, #CX_BLOCK+8]
    ldr w0, [x20, #CX_STATE]
    tbnz w0, #31, 1f
    mov w1, #T_dampens_vibrations
    bl _bx_tag
    cmp w0, #0
    mov w9, #CF_DAMP
    csel w21, w9, wzr, ne
1:  ldr x0, [x20, #VI_SRC]
    cmp w0, #SRC_PLAYER
    b.ne 2f
    orr w21, w21, #CF_PLAYER
    add x0, x20, #VI_UUID
    bl sk_plid
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    cbz x9, 5f
    ldr w10, [x9, #PL_MODE]
    cmp w10, #GM_SPECTATOR
    b.ne 11f
    orr w21, w21, #CF_SPEC
11: ldr w10, [x9, #PL_FLAGS]
    tst w10, #PF_SNEAK
    b.eq 5f
    orr w21, w21, #CF_CAREFUL
    b 5f
2:  bl sk_ent
    cbz x0, 5f
    mov x22, x0
    ldp x9, x10, [x20, #VI_UUID]
    orr x9, x9, x10
    cbnz x9, 21f
    ldp x9, x10, [x22, #EN_UUID]
    stp x9, x10, [x20, #VI_UUID]
21: ldr w9, [x22, #EN_TYPE]
    ADR x10, sk_ids
    ldr w11, [x10, #I_WARDEN]
    cmp w9, w11
    b.ne 22f
    mov w9, #(CF_DAMP|CF_WARDEN)
    orr w21, w21, w9
    b 4f
22: ldr w11, [x10, #I_ITEM]
    cmp w9, w11
    b.ne 23f
    ldr w0, [x10, #I_WOOL]
    ldr w1, [x22, #EN_STACK+SK_ITEM]
    tbnz w0, #31, 4f
    bl _tag_has
    cbz w0, 4f
    orr w21, w21, #CF_DAMP
    b 4f
23: ldp w11, w12, [x10, #I_CAT]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    b.ne 4f
    ldr w9, [x22, #EN_FLAGS]
    tst w9, #EF2_SNEAK
    b.eq 4f
    orr w21, w21, #CF_CAREFUL
4:  mov x0, x22
    bl _animal_steered
    cbz w0, 5f
    orr w21, w21, #CF_PLAYER
5:  ldr x0, [x20, #VI_OWN]
    cbz w0, 9f
    bl sk_steered
    cbz w0, 6f
    orr w21, w21, #CF_PLAYER
6:  ldr x0, [x20, #VI_OWN]
    cmp w0, #SRC_PLAYER
    b.ne 61f
    add x0, x20, #VI_OUUID
    bl sk_plid
    b 9f
61: bl sk_ent
    cbz x0, 9f
    ldp x9, x10, [x20, #VI_OUUID]
    orr x9, x9, x10
    cbnz x9, 9f
    ldp x9, x10, [x0, #EN_UUID]
    stp x9, x10, [x20, #VI_OUUID]
9:  str w21, [x20, #CX_FLAGS]
    LEAVE

; sk_send(x0 const CX*): every listener in reach hears it. x19 LVL*, x28 = _bx. No listener reaches further than 16
; blocks, so the chunks around are enough
sk_send:
    ENTER
    mov x22, x0
    ADR x9, _ge_mob_fn
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x19
    mov x1, x22
    blr x9
1:  ldr w9, [x22, #CX_BLOCK]
    ldr w10, [x22, #CX_BLOCK+8]
    asr w24, w9, #4
    asr w25, w10, #4
    mov w26, #0
2:  mov w9, #3
    udiv w10, w26, w9
    msub w11, w10, w9, w26
    add w1, w24, w11
    sub w1, w1, #1
    add w2, w25, w10
    sub w2, w2, #1
    mov x0, x19
    bl _lvl_chunk
    cbz x0, 5f
    ldr x20, [x0, #CH_BE]
    ADR x21, sk_types
3:  cbz x20, 5f
    mov x0, x20
    ldr x20, [x20, #BE_NEXT]
    ldr w9, [x0, #BE_TYPE]
    ldp w10, w11, [x21]
    ldr w12, [x21, #8]
    mov w2, #SK_SENSOR
    cmp w9, w10
    b.eq 4f
    mov w2, #SK_CALIB
    cmp w9, w11
    b.eq 4f
    mov w2, #SK_SHRIEKER
    cmp w9, w12
    b.ne 3b
4:  mov x1, x22
    bl sk_hear
    b 3b
5:  add w26, w26, #1
    cmp w26, #9
    b.ne 2b
    LEAVE

; sk_hear(x0 BE*, x1 const CX*, w2 SK_): VibrationSystem.Listener.handleGameEvent (G sculk_listen)
sk_hear:
    ; far away: most are
    ldp w3, w4, [x0, #BE_POS]
    ldr w5, [x0, #BE_POS+8]
    ldp w6, w7, [x1, #CX_BLOCK]
    ldr w8, [x1, #CX_BLOCK+8]
    sub w6, w6, w3
    sub w7, w7, w4
    sub w8, w8, w5
    smull x6, w6, w6
    smaddl x6, w7, w7, x6
    smaddl x6, w8, w8, x6
    mov w9, #64
    cmp w2, #SK_CALIB
    b.ne 1f
    mov w9, #256
1:  cmp x6, x9
    b.gt 9f
    ENTER VI_SIZE
    mov x20, x0
    mov x22, x1
    mov w24, w2
    mov x26, x6
    PK x23, w3, w4, w5
    bl sk_open
    ldr x9, [x20, #BS_PTR]
    cbz x9, 2f
    ldr w9, [x9, #SC_CUR+VI_EV]     ; one is on its way
    cbnz w9, 8f
2:  ldr w25, [x22, #VI_EV]
    sub w25, w25, #1
    ADR x9, sk_freq
    add x9, x9, w25, uxtw #1
    ldrb w21, [x9]                  ; frequency
    ldrb w10, [x9, #1]
    ldr w27, [x22, #CX_FLAGS]
    cmp w24, #SK_SHRIEKER
    b.eq 5f
    cbz w21, 8f
    ; a source who is a spectator or sneaks (isValidVibration)
    ldr w9, [x22, #VI_SRC]
    cbz w9, 3f
    tst w10, #GEF_SNEAK
    b.eq 21f
    tst w27, #CF_CAREFUL
    b.eq 21f
    cmp w9, #SRC_PLAYER
    b.ne 8f
    tst w27, #CF_SPEC
    b.ne 8f
    bl sk_avoided
    b 8f
21: tst w27, #CF_SPEC
    b.ne 8f
3:  tst w27, #CF_DAMP
    b.ne 8f
    ; its own place and going
    cbnz x26, 4f
    cmp w25, #GE_block_destroy
    b.eq 8f
    cmp w25, #GE_block_place
    b.eq 8f
4:  GET x23
    mov w26, w0
    GP w26, sculk_sensor_phase
    cmp w0, #PHASE_INACTIVE
    b.ne 8f
    cmp w24, #SK_CALIB
    b.ne 6f
    mov w0, w26
    bl sk_back
    cbz w0, 6f
    cmp w0, w21
    b.ne 8f
    b 6f
5:  cmp w25, #GE_sculk_sensor_tendrils_clicking
    b.ne 8f
    mov w9, #(CF_DAMP|CF_SPEC)      ; a spectator never set a sensor off
    tst w27, w9
    b.ne 8f
    tst w27, #CF_PLAYER
    b.eq 8f
    GET x23
    mov w26, w0
    GP w26, shrieking
    cmp w0, #1
    b.eq 8f
6:  mov x0, x22
    mov x1, x23
    bl sk_occluded
    cbnz w0, 8f
    ; take it down
    ldp q0, q1, [x22]
    stp q0, q1, [sp]
    ldp q0, q1, [x22, #32]
    stp q0, q1, [sp, #32]
    ldr q0, [x22, #64]
    str q0, [sp, #64]
    mov x0, x20
    mov x1, sp
    bl sk_schedule
8:  LEAVE
9:  ret

; sk_avoided(): the player sneaked past a sensor
sk_avoided:
    mov w0, #TR_AVOID_VIBRATION
    b _adv_player

; sk_back(w0 state of a calibrated sensor, x23 P) -> w0 the signal from behind (W calibrated_back_signal)
sk_back:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #K_facing
    bl _bx_pget
    eor w1, w0, #1
    NB x0, x23, w1
    bl _bx_sig
    ldp x29, x30, [sp], #16
    ret

; sk_schedule(x0 BE*, x1 VI* with position and event): its distance, and it is kept when it is the best of this tick (R
; Selector). x19 LVL*
sk_schedule:
    ENTER
    mov x20, x0
    mov x22, x1
    bl sk_sc
    mov x21, x0
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    fmov d6, #0.5
    scvtf d3, w9
    scvtf d4, w10
    scvtf d5, w11
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    ldp d0, d1, [x22, #VI_POS]
    ldr d2, [x22, #VI_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fcvt s0, d0
    str s0, [x22, #VI_DIST]
    ldr x23, [x19, #LVL_TIME]
    ldr w9, [x21, #SC_SEL+VI_EV]
    cbz w9, 1f
    ldr x10, [x21, #SC_TICK]
    cmp x10, x23
    b.ne 9f
    ldr s1, [x21, #SC_SEL+VI_DIST]
    fcmp s0, s1
    b.mi 1f
    b.ne 9f
    ; as far: the higher frequency
    ADR x11, sk_freq
    sub x11, x11, #2
    add x9, x11, w9, uxtw #1
    ldrb w9, [x9]
    ldr w10, [x22, #VI_EV]
    add x10, x11, w10, uxtw #1
    ldrb w10, [x10]
    cmp w10, w9
    b.ls 9f
1:  ldp q0, q1, [x22]
    stp q0, q1, [x21, #SC_SEL]
    ldp q0, q1, [x22, #32]
    stp q0, q1, [x21, #SC_SEL+32]
    ldr q0, [x22, #64]
    str q0, [x21, #SC_SEL+64]
    str x23, [x21, #SC_TICK]
9:  LEAVE

; sk_occluded(x0 const VI*, x1 P of the listener) -> w0 1 when wool is in the way of all six lines (R is_occluded).
; Each goes from the middle of the source's block, moved a hair to one side, to the listener's middle
.globl sk_occluded                      ; warden.s listens too
sk_occluded:
    ENTER 64
    mov x20, x1
    ldp d0, d1, [x0, #VI_POS]
    ldr d2, [x0, #VI_POS+16]
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    fmov d7, #0.5
    fadd d8, d0, d7
    fadd d9, d1, d7
    fadd d10, d2, d7
    UNP x20
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d11, d0, d7
    fadd d12, d1, d7
    fadd d13, d2, d7
    mov w22, #0
1:  stp d8, d9, [sp]
    str d10, [sp, #16]
    ; D U N S W E: axis y, z, x and the sign
    lsr w9, w22, #1
    add w9, w9, #1
    cmp w9, #3
    csel w9, wzr, w9, eq
    LF s0, 1.0e-5
    fcvt d0, s0
    tbnz w22, #0, 2f
    fneg d0, d0
2:  mov x10, sp
    ldr d1, [x10, w9, uxtw #3]
    fadd d1, d1, d0
    str d1, [x10, w9, uxtw #3]
    stp d11, d12, [sp, #32]
    str d13, [sp, #48]
    mov x0, sp
    add x1, sp, #32
    bl sk_ray
    cbz w0, 9f
    add w22, w22, #1
    cmp w22, #6
    b.ne 1b
    mov w0, #1
9:  LEAVE

; For allays (animal_water_allay.s). _ge_occluded(x0 const CX*, w1 x, w2 y, w3 z): as sk_occluded, for a listener in that block
FN _ge_occluded
    ENTER
    ADR x28, _bx
    PK x4, w1, w2, w3
    mov x1, x4
    bl sk_occluded
    LEAVE
; _ge_wave(d0-d2 from, w1 ticks, w2 x, w3 y, w4 z): the particle of a vibration on its way to that block
FN _ge_wave
    ENTER
    PK x23, w2, w3, w4
    bl sk_particle
    LEAVE

; sk_ray(x0 const f64 from[3], x1 const f64 to[3]) -> w0 1 when a block of #occludes_vibration_signals is on the way
; (traversal.rs traverse_blocks). x28 = _bx
sk_ray:
    ENTER 80                        ; per axis: boundary at 0, step at 24, i32 position at 48, sign at 60
    ldr d16, sk_ep
    mov w9, #0
    mov w10, #0                     ; same point: no blocks
1:  ldr d0, [x0, w9, uxtw #3]
    ldr d1, [x1, w9, uxtw #3]
    fcmp d0, d1
    cinc w10, w10, ne
    fsub d2, d0, d1                 ; finish = to + -1e-7 (from - to)
    fmul d2, d2, d16
    fadd d2, d1, d2
    fsub d3, d1, d0                 ; origin = from + -1e-7 (to - from)
    fmul d3, d3, d16
    fadd d3, d0, d3
    fsub d4, d2, d3                 ; delta
    frintm d5, d3
    fcvtms w11, d3
    fsub d5, d3, d5                 ; fraction
    fmov d7, #1.0
    fcmp d4, #0.0
    b.eq 2f
    b.gt 3f
    mov w12, #-1
    fneg d6, d7
    fdiv d6, d6, d4
    b 4f
2:  mov w12, #0
    MOV64 x13, 0x7fefffffffffffff   ; f64::MAX
    fmov d6, x13
    b 4f
3:  mov w12, #1
    fdiv d6, d7, d4
    fsub d5, d7, d5
4:  fmul d5, d6, d5
    mov x14, sp
    add x14, x14, w9, uxtw #3
    str d5, [x14]
    str d6, [x14, #24]
    add x14, sp, w9, uxtw #2
    str w11, [x14, #48]
    str w12, [x14, #60]
    add w9, w9, #1
    cmp w9, #3
    b.ne 1b
    cbz w10, 8f
    ldp d8, d9, [sp]
    ldr d10, [sp, #16]
    ldp d11, d12, [sp, #24]
    ldr d13, [sp, #40]
    ldp w20, w21, [sp, #48]
    ldp w22, w23, [sp, #56]
    ldp w24, w25, [sp, #64]
    mov w26, #512
    fmov d14, #1.0
5:  PK x0, w20, w21, w22
    bl _bx_get
    mov w1, #T_occludes_vibration_signals
    bl _bx_tag
    cbnz w0, 9f
    fcmp d8, d14
    b.ls 6f
    fcmp d9, d14
    b.ls 6f
    fcmp d10, d14
    b.hi 8f
6:  subs w26, w26, #1
    b.eq 8f
    fcmp d8, d9
    b.pl 7f
    fcmp d8, d10
    b.pl 62f
    add w20, w20, w23
    fadd d8, d8, d11
    b 5b
7:  fcmp d9, d10
    b.pl 62f
    add w21, w21, w24
    fadd d9, d9, d12
    b 5b
62: add w22, w22, w25
    fadd d10, d10, d13
    b 5b
8:  mov w0, #0
9:  LEAVE
.p2align 3
sk_ep: .double -1.0e-7

; ================================================================ saved data and what is kept beside it

; sk_sc(x0 BE*) -> x0 its SC*, made when there is none
sk_sc:
    ldr x9, [x0, #BS_PTR]
    cbz x9, 1f
    mov x0, x9
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    mov x0, #SC_SIZE
    bl _rt_alloc
    str x0, [x19, #BS_PTR]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _sculk_be_free(BE*): from _be_reset, for every record that is only saved data: what is kept beside it goes
FN _sculk_be_free
    ldr w9, [x0, #BE_TYPE]
    ADR x10, sk_types
    ldp w11, w12, [x10]
    ldp w13, w14, [x10, #8]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    ccmp w9, w13, #4, ne
    ccmp w9, w14, #4, ne
    b.ne 1f
    ldr x9, [x0, #BS_PTR]
    str xzr, [x0, #BS_PTR]
    str xzr, [x0, #BS_FLAGS]
    cbz x9, 2f
    mov x0, x9
    b _rt_free
1:  b _trial_be_free
2:  ret

; _sculk_note(BE*): from blkgame.s: a block entity that is new or was just loaded. Leaf
FN _sculk_note
    ldr w9, [x0, #BE_TYPE]
    ADR x10, sk_types
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    ccmp w9, w13, #4, ne
    b.ne 1f
    mov w9, #1
    ADR x10, sk_seen
    str w9, [x10]
    ADR x10, _ge_on
    str w9, [x10]
1:  ret

; sk_kind(x0 BE*) -> w0 SK_, 4 for others. Leaf, x9-x12
sk_kind:
    ldr w9, [x0, #BE_TYPE]
    ADR x10, sk_types
    mov w0, #0
1:  ldr w11, [x10, w0, uxtw #2]
    cmp w9, w11
    b.eq 2f
    add w0, w0, #1
    cmp w0, #4
    b.ne 1b
2:  ret

; sk_open(x0 BE*): reads its saved data once (R SculkEntity::load)
sk_open:
    ldr w9, [x0, #BS_FLAGS]
    cbnz w9, 1f
    mov w9, #1
    str w9, [x0, #BS_FLAGS]
    ldr x9, [x0, #BE_RAW]
    cbnz x9, 2f
1:  ret
2:  ENTER 2*NV_SIZE+VI_SIZE         ; a value, one in it, a VI
    mov x19, x0
    bl sk_kind
    mov w20, w0
    cmp w20, #SK_CATALYST
    b.eq 7f
    b.hi 9f
    mov x0, sp
    mov x1, x19
    CSTR x2, "last_vibration_frequency"
    CSTR x9, "warning_level"
    cmp w20, #SK_SHRIEKER
    csel x2, x9, x2, eq
    bl _bg_rawget
    cmp w0, #TAG_INT
    b.ne 3f
    mov x0, sp
    bl _nbtr_int
    str w0, [x19, #BS_NUM]
3:  mov x0, sp
    mov x1, x19
    CSTR x2, "listener"
    bl _bg_rawget
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "event"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 5f
    add x0, sp, #NV_SIZE
    add x1, sp, #2*NV_SIZE
    bl sk_rdinfo
    cbz w0, 5f
    mov x0, x19
    bl sk_sc
    mov x21, x0
    add x1, sp, #2*NV_SIZE
    mov x2, #VI_SIZE
    bl _memcpy
    mov w9, #1                      ; reload_particle
    str w9, [x21, #SC_FLAGS]
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "event_delay"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 5f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    bic w0, w0, w0, asr #31
    str w0, [x21, #SC_TRAVEL]
5:  add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "selector"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    ldp q0, q1, [sp, #NV_SIZE]
    ldr q2, [sp, #NV_SIZE+32]
    stp q0, q1, [sp]
    str q2, [sp, #32]
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "event"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #NV_SIZE
    add x1, sp, #2*NV_SIZE
    bl sk_rdinfo
    cbz w0, 9f
    mov x0, x19
    bl sk_sc
    mov x21, x0
    add x0, x0, #SC_SEL
    add x1, sp, #2*NV_SIZE
    mov x2, #VI_SIZE
    bl _memcpy
    mov x9, #-1
    str x9, [x21, #SC_TICK]
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "tick"
    bl _nbtr_get
    cmp w0, #TAG_LONG
    b.ne 9f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    str x0, [x21, #SC_TICK]
    b 9f
7:  mov x0, x19
    bl sk_rdcursors
9:  LEAVE

; sk_rdinfo(x0 const NV *compound, x1 VI*) -> w0 1, 0 when its event or place cannot be read (R info_from_nbt)
.globl sk_rdinfo
sk_rdinfo:
    ENTER NV_SIZE+64
    mov x19, x0
    mov x20, x1
    mov x0, x20
    mov x1, #VI_SIZE
    bl _bzero
.macro INFO key, type, lab
    mov x0, sp
    mov x1, x19
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #\type
    b.ne \lab
.endm
    INFO game_event, TAG_STRING, 8f
    mov x0, sp
    add x1, sp, #NV_SIZE
    mov x2, #64
    bl _nbtr_str
    tbnz w0, #31, 8f
    mov w22, #0
    ADR x21, sk_names
1:  mov x0, x21
    add x1, sp, #NV_SIZE
    bl _strcmp
    cbz w0, 2f
    mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    add w22, w22, #1
    cmp w22, #NGE
    b.ne 1b
    b 8f
2:  add w22, w22, #1
    str w22, [x20, #VI_EV]
    INFO distance, TAG_FLOAT, 3f
    mov x0, sp
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x20, #VI_DIST]
3:  INFO pos, TAG_LIST, 8f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #3
    b.ne 8f
    ldr w9, [sp, #NV_ELEM]
    cmp w9, #TAG_DOUBLE
    b.ne 4f
    ldr x9, [sp, #NV_PTR]
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    rev x10, x10
    rev x11, x11
    rev x12, x12
    stp x10, x11, [x20, #VI_POS]
    str x12, [x20, #VI_POS+16]
4:
.macro INFOID key, at
    INFO \key, TAG_INTS, 77f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #4
    b.ne 77f
    ldr x9, [sp, #NV_PTR]
    ldp x10, x11, [x9]
    rev x10, x10
    rev x11, x11
    stp x10, x11, [x20, #\at]
77:
.endm
    INFOID source, VI_UUID
    INFOID projectile_owner, VI_OUUID
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; _sculk_be_save(BE*): from _be_write, for every record that is only saved data, before that is copied: brings it up to
; date. What never ticked is saved as it was if it has its keys, else with the defaults for those it lacks: a sensor just
; placed answers to {last_vibration_frequency:0} (R block_entity_nbt.rs, the sculk entries and listener())
FN _sculk_be_save
    ldr w9, [x0, #BE_TYPE]
    ADR x10, sk_types
    ldp w11, w12, [x10]
    ldp w13, w14, [x10, #8]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    ccmp w9, w13, #4, ne
    ccmp w9, w14, #4, ne
    b.ne 1f
    ldr w9, [x0, #BS_FLAGS]
    cbz w9, 2f
3:  mov x3, x0
    ADR x1, sk_keys
    ADR x2, sk_write
    b _bg_rawput
1:  b _trial_be_save
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl sk_haskeys
    mov w9, w0
    ldr x0, [sp, #16]
    cbnz w9, 4f
    bl sk_open                      ; what it does have is kept
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b 3b
4:  ldp x29, x30, [sp], #32
    ret
; sk_haskeys(const BE*) -> w0 1 when its data has every key that sk_write writes
sk_haskeys:
    ENTER NV_SIZE
    mov x19, x0
    bl sk_kind
    CSTR x20, "cursors"
    cmp w0, #SK_CATALYST
    b.eq 1f
    CSTR x2, "last_vibration_frequency"
    CSTR x9, "warning_level"
    cmp w0, #SK_SHRIEKER
    csel x2, x9, x2, eq
    mov x0, sp
    mov x1, x19
    bl _bg_rawget
    cbz w0, 2f
    CSTR x20, "listener"
1:  mov x0, sp
    mov x1, x19
    mov x2, x20
    bl _bg_rawget
    cmp w0, #0
    cset w0, ne
2:  LEAVE
; sk_write(NW*, BE*)
sk_write:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl sk_kind
    cmp w0, #SK_CATALYST
    b.eq 7f
    CSTR x1, "last_vibration_frequency"
    CSTR x9, "warning_level"
    cmp w0, #SK_SHRIEKER
    csel x1, x9, x1, eq
    mov x0, x19
    ldrsw x2, [x20, #BS_NUM]
    bl _nbtw_int
    mov x0, x19
    CSTR x1, "listener"
    bl _nbtw_begin
    ldr x21, [x20, #BS_PTR]
    mov w22, #0
    cbz x21, 1f
    ldr w22, [x21, #SC_TRAVEL]
    mov x0, x19
    mov x1, x21
    bl sk_wrinfo
1:  mov x0, x19
    CSTR x1, "selector"
    bl _nbtw_begin
    mov x23, #-1
    cbz x21, 2f
    add x1, x21, #SC_SEL
    ldr w9, [x1, #VI_EV]
    cbz w9, 2f
    ldr x23, [x21, #SC_TICK]
    mov x0, x19
    bl sk_wrinfo
2:  mov x0, x19
    CSTR x1, "tick"
    mov x2, x23
    bl _nbtw_long
    mov x0, x19
    bl _nbtw_end
    mov x0, x19
    CSTR x1, "event_delay"
    mov x2, x22
    bl _nbtw_int
    mov x0, x19
    bl _nbtw_end
    b 9f
7:  mov x0, x19
    mov x1, x20
    bl sk_wrcursors
9:  LEAVE
; sk_wrinfo(NW*, const VI*): "event", nothing without one
.globl sk_wrinfo
sk_wrinfo:
    ldr w9, [x1, #VI_EV]
    cbnz w9, 1f
    ret
1:  ENTER 16
    mov x19, x0
    mov x20, x1
    sub w21, w9, #1
    CSTR x1, "event"
    bl _nbtw_begin
    ADR x22, sk_names
2:  cbz w21, 3f
    mov x0, x22
    bl _strlen
    add x22, x22, x0
    add x22, x22, #1
    sub w21, w21, #1
    b 2b
3:  mov x0, x19
    CSTR x1, "game_event"
    mov x2, x22
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "distance"
    ldr s0, [x20, #VI_DIST]
    bl _nbtw_float
    mov x0, x19
    CSTR x1, "pos"
    mov w2, #TAG_DOUBLE
    mov w3, #3
    bl _nbtw_list
    mov w21, #0
4:  mov x0, x19
    mov x1, #0
    ldr d0, [x20, w21, uxtw #3]
    bl _nbtw_double
    add w21, w21, #1
    cmp w21, #3
    b.ne 4b
.macro WRID key, at
    ldp x9, x10, [x20, #\at]
    orr x11, x9, x10
    cbz x11, 77f
    ror x9, x9, #32
    ror x10, x10, #32
    stp x9, x10, [sp]
    mov x0, x19
    CSTR x1, "\key"
    mov x2, sp
    mov w3, #4
    bl _nbtw_ints
77:
.endm
    WRID source, VI_UUID
    WRID projectile_owner, VI_OUUID
    mov x0, x19
    bl _nbtw_end
    LEAVE

; ================================================================ the block entities' tick

; _sculk_ticking(w1 chunk x, w2 z, x19 LVL*) -> w0 1 when it is near enough to tick and lit
FN _sculk_ticking
sk_ticking:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl sk_sim
    cbz w0, 2f
    mov x0, x19
    bl _lvl_chunk
    cbz x0, 2f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    cset w0, hs
2:  ldp x29, x30, [sp], #16
    ret
; sk_sim(w1 chunk x, w2 z) -> w0 1 when it is near enough to a player: level.s Lticking's areas, the guests' (_lvl_sim_more)
; as well, or a ticket's (ticket.s). Keeps all but x0, x9-x14
sk_sim:
    ADR x9, _lvl_sim
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    mov w0, #1
    cbz w12, 2f
    ADR x9, _lvl_sim_more
1:  subs w10, w1, w10
    cneg w10, w10, mi
    subs w11, w2, w11
    cneg w11, w11, mi
    cmp w10, w12
    ccmp w11, w12, #0, le
    b.le 2f
    cbz w13, 3f
    sub w13, w13, #1
    ldp w10, w11, [x9], #8
    ldr w12, [x9], #4
    b 1b
3:  ADR x9, _lvl_tkt                        ; or a ticket is
    ldr w9, [x9]
    mov w0, #0
    cbz w9, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _tkt_reach
    cmp w0, #TKL_BLOCK
    cset w0, ls
    ldp x29, x30, [sp], #16
2:  ret

; _sculk_be_tick(BE*): from _bg_be_tick for everything that is only saved data (G tick_sculk_block). Most of the time
; none of them waits for anything
FN _sculk_be_tick
    ldr w9, [x0, #BE_TYPE]
    ADR x10, sk_types
    ldp w11, w12, [x10]
    ldp w13, w14, [x10, #8]
    cmp w9, w14
    b.eq 1f
    cmp w9, w11
    ccmp w9, w12, #4, ne
    ccmp w9, w13, #4, ne
    b.ne 4f
    ADR x10, sk_seen
    mov w11, #1
    str w11, [x10]
1:  ldr w9, [x0, #BS_FLAGS]
    cbz w9, 3f
    ldr x9, [x0, #BS_PTR]
    cbnz x9, sk_tick
2:  ret
4:  b _trial_be_tick
3:  ldr x9, [x0, #BE_RAW]
    cbz x9, 2b
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl sk_open
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ldr x9, [x0, #BS_PTR]
    cbz x9, 2b
sk_tick:
    ENTER VI_SIZE
    mov x20, x0
    mov x21, x9
    ADR x28, _bx
    ldr x19, [x20, #BE_LEVEL]
    cbz x19, 9f
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 9f
    str x19, [x28, #BX_LVL]
    ; beyond the world's border nothing ticks (LevelChunk.isTicking)
    FXP BORDER, 5f
    mov x0, x19
    ldp w1, w2, [x20, #BE_POS]
    ldr w3, [x20, #BE_POS+8]
    blr x16
    cbz w0, 9f
5:  ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    PK x23, w9, w10, w11
    asr w26, w9, #4
    asr w27, w11, #4
    mov w1, w26
    mov w2, w27
    bl sk_ticking
    cbz w0, 9f
    mov x0, x20
    bl sk_kind
    mov w24, w0
    cmp w24, #SK_CATALYST
    b.ne 1f
    mov x0, x20
    bl sk_cursors
    b 9f
1:  mov w25, #0                     ; did anything change
    ldr w9, [x21, #SC_CUR+VI_EV]
    cbnz w9, 2f
    ldr w9, [x21, #SC_SEL+VI_EV]
    cbz w9, 6f
    ldr x10, [x21, #SC_TICK]        ; the best of a tick is known in the next
    ldr x11, [x19, #LVL_TIME]
    cmp x10, x11
    b.ge 9f
    add x0, x21, #SC_CUR
    add x1, x21, #SC_SEL
    mov x2, #VI_SIZE
    bl _memcpy
    str wzr, [x21, #SC_SEL+VI_EV]
    ldr s0, [x21, #SC_CUR+VI_DIST]
    fcvtms w1, s0
    str w1, [x21, #SC_TRAVEL]
    mov w25, #1
    ldp d0, d1, [x21, #SC_CUR+VI_POS]
    ldr d2, [x21, #SC_CUR+VI_POS+16]
    bl sk_particle
2:  ldr w9, [x21, #SC_FLAGS]
    cbz w9, 3f
    str wzr, [x21, #SC_FLAGS]
    ; one that was loaded on its way: its particle goes on where it was (tryReloadVibrationParticle)
    ldr s0, [x21, #SC_CUR+VI_DIST]
    fcvtms w9, s0
    ldr w1, [x21, #SC_TRAVEL]
    movi d3, #0
    cmp w9, #0
    b.le 21f
    scvtf d4, w1
    scvtf d5, w9
    fdiv d4, d4, d5
    fmov d3, #1.0
    fsub d3, d3, d4
21: ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    fmov d7, #0.5
.irp k, 0, 1, 2
    ldr d\k, [x21, #SC_CUR+VI_POS+8*\k]
.endr
.macro WAY d, w
    scvtf d4, \w
    fadd d4, d4, d7
    fsub d4, d4, \d
    fmul d4, d4, d3
    fadd \d, \d, d4
.endm
    WAY d0, w9
    WAY d1, w10
    WAY d2, w11
    bl sk_particle
3:  ldr w9, [x21, #SC_TRAVEL]
    cmp w9, #0
    csinc w25, w25, wzr, le
    subs w9, w9, #1
    csel w9, wzr, w9, mi
    str w9, [x21, #SC_TRAVEL]
    cbnz w9, 8f
    ; it has arrived, but is only heard while the chunks around tick
    mov w22, #0
4:  mov w9, #3
    udiv w10, w22, w9
    msub w11, w10, w9, w22
    add w1, w26, w11
    sub w1, w1, #1
    add w2, w27, w10
    sub w2, w2, #1
    bl sk_ticking
    cbz w0, 8f
    add w22, w22, #1
    cmp w22, #9
    b.ne 4b
    mov x0, sp
    add x1, x21, #SC_CUR
    mov x2, #VI_SIZE
    bl _memcpy
    str wzr, [x21, #SC_CUR+VI_EV]
    ldr w9, [x21, #SC_SEL+VI_EV]
    cbnz w9, 5f
    str xzr, [x20, #BS_PTR]
    mov x0, x21
    bl _rt_free
5:  mov x0, x20
    bl _lvl_be_changed
    mov x0, sp
    bl sk_receive
    b 9f
6:  str xzr, [x20, #BS_PTR]         ; nothing in it
    mov x0, x21
    bl _rt_free
    b 9f
8:  cbz w25, 9f
    mov x0, x20
    bl _lvl_be_changed
9:  LEAVE

; sk_particle(d0-d2 from, w1 ticks): a vibration on its way to the block x23
sk_particle:
    ENTER PO_SZ
    mov w20, w1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov x0, sp
    mov x1, #PO_SZ
    bl _bzero
    UNP x23
    fmov d7, #0.5
    scvtf d3, w1
    scvtf d4, w2
    scvtf d5, w3
    fadd d3, d3, d7
    fadd d4, d4, d7
    fadd d5, d5, d7
    stp d3, d4, [sp, #PO_TARGET]
    str d5, [sp, #PO_TARGET+16]
    str w20, [sp, #PO_TICKS]
    mov w9, #POF_TARGET
    str w9, [sp, #PO_FLAGS]
    fmov s0, #1.0
    str s0, [sp, #PO_SCALE]
    ADR x9, sk_ids
    ldr w0, [x9, #I_PVIB]
    tbnz w0, #31, 1f
    mov x1, sp
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    movi d3, #0
    movi d4, #0
    movi d5, #0
    bl _pt_add
1:  LEAVE

; sk_receive(x0 VI*, not in the record any more): onReceiveVibration (G sculk_receive). x19 LVL*, x20 BE*, x23 P, w24 SK_
sk_receive:
    ENTER
    mov x22, x0
    cmp w24, #SK_SHRIEKER
    b.ne 1f
    ; tryGetPlayer: the owner of a projectile, else the source
    ldr x0, [x22, #VI_OWN]
    cbnz w0, 11f
    ldr x0, [x22, #VI_SRC]
11: bl sk_steered
    cbz w0, 9f
    bl sk_tryshriek
    b 9f
1:  GET x23
    mov w26, w0
    GP w26, sculk_sensor_phase
    cmp w0, #PHASE_INACTIVE
    b.ne 9f
    ldr w9, [x22, #VI_EV]
    ADR x10, sk_freq
    sub x10, x10, #2
    add x10, x10, w9, uxtw #1
    ldrb w26, [x10]
    str w26, [x20, #BS_NUM]
    ; the comparator's and wire's strength: by blocks, not the exact way
    UNP x23
    ldp d0, d1, [x22, #VI_POS]
    ldr d2, [x22, #VI_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    sub w9, w9, w1
    sub w10, w10, w2
    sub w11, w11, w3
    smull x9, w9, w9
    smaddl x9, w10, w10, x9
    smaddl x9, w11, w11, x9
    scvtf d0, x9
    fsqrt d0, d0
    fcvt s0, d0
    fcvt d0, s0
    mov w9, #8
    cmp w24, #SK_CALIB
    cinc w10, wzr, eq
    lsl w9, w9, w10
    fmov d1, #15.0
    scvtf d2, w9
    fdiv d1, d1, d2
    fmul d0, d1, d0
    fcvtms w9, d0
    mov w10, #15
    sub w9, w10, w9
    cmp w9, #1
    csinc w1, w9, wzr, gt
    mov x0, x22
    mov w2, w26
    bl sk_activate
9:  LEAVE

; sk_centre(x0 P) -> d0-d2 its middle. Uses w1-w3, d3
sk_centre:
    UNP x0
    fmov d3, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    ret

; sk_activate(x0 const VI* it heard, w1 power, w2 frequency): SculkSensorBlock.activate. x19 LVL*, x23 P
sk_activate:
    ENTER
    mov x22, x0
    mov w25, w1
    mov w26, w2
    GET x23
    mov w20, w0
    SP w20, sculk_sensor_phase, #PHASE_ACTIVE
    SP w20, power, w25
    mov x0, x23
    mov w1, w20
    bl _bx_set3
    mov w2, #30
    BNEB w20, calibrated_sculk_sensor, 1f
    mov w2, #10
1:  mov x0, x23
    mov w1, w20
    bl _bx_ltick
    BLKOF w1, w20
    mov x0, x23
    bl _bx_upd
    BLKOF w1, w20
    NBI x0, x23, DD
    bl _bx_upd
    ; tryResonateVibration
    cmp w26, #1
    b.lt 5f
    cmp w26, #15
    b.gt 5f
    mov w21, #0
2:  NB x27, x23, w21
    GET x27
    mov w20, w0
    BNTAG w20, vibration_resonators, 3f
    mov x0, x22
    add w1, w26, #GE_resonate_1-1
    mov w2, w20
    mov x3, x27
    bl sk_relay
    ADR x9, sk_pitch
    ldr s1, [x9, w26, uxtw #2]
    fmov s0, #1.0
    mov x0, x27
    mov w1, #SND_block_amethyst_block_resonate
    bl _bx_sndv
3:  add w21, w21, #1
    cmp w21, #6
    b.ne 2b
5:  mov x0, x22
    mov w1, #GE_sculk_sensor_tendrils_clicking
    mov w2, #-1
    mov x3, x23
    bl sk_relay
    GET x23
    BSF w0, SF_WATERLOGGED, 9f
    bl _bx_randf
    LF s1, 0.2
    fmul s0, s0, s1
    LF s1, 0.8
    fadd s1, s0, s1
    fmov s0, #1.0
    mov x0, x23
    mov w1, #SND_block_sculk_sensor_clicking
    bl _bx_sndv
9:  LEAVE

; sk_relay(x0 const VI* heard, w1 GE_, w2 state or -1, x3 P): an event a sensor sends on, from whom it was heard
; (R relayed_context)
sk_relay:
    ENTER CX_SIZE
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov x1, x0
    mov x0, sp
    mov x2, #VI_SIZE
    bl _memcpy
    add w9, w20, #1
    stp w9, w21, [sp, #VI_EV]
    mov x0, x22
    bl sk_centre
    stp d0, d1, [sp, #VI_POS]
    str d2, [sp, #VI_POS+16]
    mov x0, sp
    bl sk_fill
    mov x0, sp
    bl sk_send
    LEAVE

; ================================================================ shriekers

; sk_canrespond(w0 state) -> w0 1 when a warden may answer (canRespond). x19 LVL*
sk_canrespond:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #K_can_summon
    bl _bx_pget
    cmp w0, #1
    mov w0, #0
    b.ne 1f
    ldr w9, [x19, #LVL_DIFFICULTY]
    cbz w9, 1f
    ADR x9, sk_ids
    ldr w9, [x9, #I_RULE]
    mov w0, #1
    tbnz w9, #31, 1f
    ADR x10, _sv_rules
    ldr w9, [x10, w9, uxtw #2]
    cmp w9, #0
    cset w0, ne
1:  ldp x29, x30, [sp], #16
    ret

; sk_tryshriek(): the player set the shrieker x23 off (SculkShriekerBlockEntity.tryShriek). x19 LVL*
sk_tryshriek:
    ENTER
    GET x23
    mov w20, w0
    GP w20, shrieking
    cbnz w0, 9f                     ; also when it is no shrieker any more
    UNP x23
    mov x0, x19
    bl _lvl_be
    mov x21, x0
    cbz x0, 1f
    bl sk_open
    str wzr, [x21, #BS_NUM]
1:  mov w0, w20
    bl sk_canrespond
    cbz w0, 3f
    bl sk_trywarn
    cbz w0, 9f
    cbz x21, 3f
    str w0, [x21, #BS_NUM]
    mov x0, x21
    bl _lvl_be_changed
3:  SP w20, shrieking, #1
    mov x0, x23
    mov w1, w20
    mov w2, #2
    bl _bx_set
    mov x0, x23
    mov w1, w20
    mov w2, #90
    bl _bx_ltick
    mov x0, x23
    mov w1, #3007
    mov w2, #0
    bl _bx_levent
    mov x0, x23
    bl sk_centre
    mov x0, x19
    mov w1, #GE_shriek
    mov x2, #1
    mov x3, #0
    mov w4, #-1
    bl _ge_post
9:  LEAVE

; sk_trywarn() -> w0 the new warning level, 0 when a warden is near or it was only just raised (WardenSpawnTracker.tryWarn
; with one player). x19 LVL*, x23 P
sk_trywarn:
    ENTER 32
    mov x0, x23
    bl sk_centre
    stp d0, d1, [sp]
    str d2, [sp, #16]
    str wzr, [sp, #24]
    mov x0, x19
    ADR x1, sk_nearwarden
    mov x2, sp
    bl _ent_each
    ldr w9, [sp, #24]
    mov w0, #0
    cbnz w9, 9f
    ADR x10, _sculk_warn
    ldr w9, [x10, #8]
    cmp w9, #0
    b.gt 9f
    ldr w0, [x10]
    add w0, w0, #1
    cmp w0, #4
    mov w9, #4
    csel w0, w0, w9, lt
    mov w9, #WARN_COOLDOWN
    stp w0, wzr, [x10]
    str w9, [x10, #8]
9:  LEAVE
; for _ent_each: ctx {f64[3], u32 found}
sk_nearwarden:
    ldr w9, [x0, #EN_TYPE]
    ADR x10, sk_ids
    ldr w10, [x10, #I_WARDEN]
    cmp w9, w10
    b.ne 1f
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 1f
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr s3, [x0, #EN_HEIGHT]
    fcvt d3, s3
    fmov d4, #0.5
    fmadd d1, d3, d4, d1
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    fmov d6, #24.0
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    fcmp d0, d6
    b.pl 1f
    fcmp d1, d6
    b.pl 1f
    fcmp d2, d6
    b.pl 1f
    mov w9, #1
    str w9, [x1, #24]
1:  ret

; _sculk_respond(LVL*, x1 P, w2 state): a shriek ended (NF_SHRIEK; G shrieker_respond)
FN _sculk_respond
    ENTER
    mov x19, x0
    mov x23, x1
    mov w20, w2
    ADR x28, _bx
    UNP x23
    bl _lvl_be
    cbz x0, 9f
    mov x21, x0
    bl sk_open
    ldr w21, [x21, #BS_NUM]
    cmp w21, #0
    b.le 9f
    mov w0, w20
    bl sk_canrespond
    cbz w0, 9f
    cmp w21, #4
    b.lt 1f
    bl sk_summon
    cbnz w0, 4f
1:  cmp w21, #4
    b.gt 4f
    ; how near one is by now, from somewhere around
    UNP x23
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    fmov d11, #10.0
.irp d, d8, d9, d10
    mov w1, #21
    bl _bx_rand
    scvtf d0, w0
    fsub d0, d0, d11
    fadd \d, \d, d0
.endr
    add w1, w21, #SND_entity_warden_nearby_close-1
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl sk_wsound
4:  bl sk_darkness
9:  LEAVE
; sk_wsound(w1 SND_, d0-d2): volume 5
sk_wsound:
    ADR x2, _blk_snd
    ldrh w1, [x2, w1, uxtw #1]
    fmov s3, #5.0
    fmov s4, #1.0
    mov x0, x19
    b _lvl_sound

; sk_summon() -> w0 1 when a warden comes (SpawnUtil.trySpawnMob, 20 tries, ON_TOP_OF_COLLIDER). x19 LVL*, x23 P
.p2align 3
sk_tri: .double 0.11485000000000001
sk_summon:
    ENTER 64                        ; its box, then the size
    mov x0, #0
    bl _warden_new
    cbz w0, 9f
    ADR x9, sk_ids
    ldr w20, [x9, #I_WARDEN]
    tbnz w20, #31, 8f
    ADR x9, _ent_g
    ldr x9, [x9, #G_TYPES]
    ubfiz x10, x20, #6, #32
    add x9, x9, x10
    ldp s0, s1, [x9, #ET_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmov d2, #0.5
    fmul d0, d0, d2
    stp d0, d1, [sp, #48]
    mov w21, #20
1:  mov w1, #11
    bl _bx_rand
    sub w22, w0, #5
    mov w1, #11
    bl _bx_rand
    sub w9, w0, #5
    UNP x23
    add w24, w1, w22
    add w26, w3, w9
    add w25, w2, #6
    FXP BORDER, 2f
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    blr x16
    cbz w0, 7f
2:  ; downwards for ground: nothing to stand in above something with a whole upper face
    PK x22, w24, w25, w26
    GET x22
    mov w27, #13
3:  FLGS w25, w0
    NBI x22, x22, DD
    GET x22
    tst w25, #SF_COLLIDES
    b.ne 4f
    mov w25, w0
    mov x0, x22
    mov w1, #DU
    bl _bx_sturdy
    mov w9, w0
    mov w0, w25
    cbnz w9, 5f
4:  subs w27, w27, #1
    b.ne 3b
    b 7f
5:  UNP x22
    fmov d3, #0.5
    scvtf d8, w1
    scvtf d10, w3
    add w2, w2, #1
    scvtf d9, w2
    fadd d8, d8, d3
    fadd d10, d10, d3
    ; EntityType.create and finalizeSpawn draw and sound for one that then does not fit, too
    bl _bx_randf
    LF s1, 360.0
    fmul s11, s0, s1
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w1, #SND_entity_warden_agitated
    bl sk_wsound
    add x0, x19, #LVL_RNG
    bl _lr_double
    fmov d12, d0
    add x0, x19, #LVL_RNG
    bl _lr_double
    fsub d12, d12, d0
    ldr d0, sk_tri
    fmul d12, d12, d0
    bl _bx_randf
    ldp d0, d1, [sp, #48]
    fsub d2, d8, d0
    fsub d3, d10, d0
    stp d2, d9, [sp]
    str d3, [sp, #16]
    fadd d2, d8, d0
    fadd d4, d9, d1
    fadd d3, d10, d0
    stp d2, d4, [sp, #24]
    str d3, [sp, #40]
    mov x0, sp
    bl sk_living
    cbnz w0, 7f
    mov x0, x19
    mov x1, sp
    bl _ent_free
    cbz w0, 7f
    mov x0, x19
    mov w1, w20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_spawn
    cbz x0, 9f
    LF s1, 180.0
    fcmp s11, s1
    b.lt 6f
    LF s1, 360.0
    fsub s11, s11, s1
6:  str s11, [x0, #EN_YAW]
    stp s11, s11, [x0, #EN_HEADYAW]
    str s11, [x0, #EN_PYAW]
    stp s11, s11, [x0, #EN_PHEADYAW]
    fmov d0, d12
    bl _warden_new
    mov w0, #1
    b 9f
7:  subs w21, w21, #1
    b.ne 1b
8:  mov w0, #0
9:  LEAVE
; sk_living(x0 const f64 box[6]) -> w0 1 when the player or something living is in it (isUnobstructed)
.set LIVMAX, 64
sk_living:
    ENTER LIVMAX*8
    mov x20, x0
    ADR x9, _ent_g
    ldr x10, [x9, #G_PLEVEL]
    cmp x10, x19
    b.ne 1f
    ldr w10, [x9, #G_PFLAGS]
    tst w10, #EPF_SPECTATOR
    b.ne 1f
    ldr x10, [x9, #G_VIT]
    cbz x10, 1f
    ldr s0, [x10, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 1f
    ldr x10, [x9, #G_PLAYER]
    cbz x10, 1f
    mov x0, x10
    bl _player_height
    fcvt d3, s0
    ldp d0, d1, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    fadd d3, d3, d1
    LF s4, 0.3
    fcvt d4, s4
    ldp d16, d17, [x20]
    ldp d18, d19, [x20, #16]
    ldp d20, d21, [x20, #32]
    fsub d5, d0, d4
    fcmp d5, d19
    b.pl 1f
    fadd d5, d0, d4
    fcmp d5, d16
    b.le 1f
    fcmp d1, d20
    b.pl 1f
    fcmp d3, d17
    b.le 1f
    fsub d5, d2, d4
    fcmp d5, d21
    b.pl 1f
    fadd d5, d2, d4
    fcmp d5, d18
    b.gt 4f
1:  mov x0, x19
    mov x1, x20
    mov x2, sp
    mov w3, #LIVMAX
    bl _ent_in_box
    mov x9, sp
2:  cbz w0, 9f
    sub w0, w0, #1
    ldr x10, [x9], #8
    ldr s0, [x10, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 2b
    ldr w11, [x10, #EN_FLAGS]
    tbz w11, #0, 2b
4:  mov w0, #1
9:  LEAVE

; sk_darkness(): Warden.applyDarknessAround within 40 of the shrieker x23 (G darkness_on_player)
sk_darkness:
    ENTER 16
    mov x0, x23
    bl sk_centre
    ADR x20, _ent_g
    ldr x9, [x20, #G_PLEVEL]
    cmp x9, x19
    b.ne 9f
    ldr x9, [x20, #G_PLAYER]
    ldr x21, [x20, #G_VIT]
    cbz x9, 9f
    cbz x21, 9f
    ldr w10, [x9, #PL_MODE]
    cmp w10, #GM_CREATIVE
    b.eq 9f
    cmp w10, #GM_SPECTATOR
    b.eq 9f
    ldp d4, d5, [x9, #PL_POS]
    ldr d6, [x9, #PL_POS+16]
    fsub d0, d4, d0
    fsub d1, d5, d1
    fsub d2, d6, d2
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    mov w9, #1600
    scvtf d1, w9
    fcmp d0, d1
    b.pl 9f
    ADR x9, sk_ids
    ldr w22, [x9, #I_DARK]
    tbnz w22, #31, 9f
    ldr w9, [x21, #VT_NEFF]
    add x10, x21, #VT_EFF
1:  cbz w9, 2f
    ldr w11, [x10, #EI_ID]
    ldr w12, [x10, #EI_DUR]
    add x10, x10, #EI_SIZE
    sub w9, w9, #1
    cmp w11, w22
    b.ne 1b
    cmp w12, #199                   ; shown for long enough
    b.gt 9f
2:  stp w22, wzr, [sp]
    mov w9, #260
    stp w9, wzr, [sp, #8]
    mov x0, x21
    mov x1, sp
    bl _vit_effect_add
9:  LEAVE

; ================================================================ catalysts and what they spread (W SculkSpreader)
.set CU_POS, 0                      ; P
.set CU_CHARGE, 8                   ; i32
.set CU_UPDATE, 12                  ; i32 update_delay
.set CU_DECAY, 16                   ; i32 decay_delay
.set CU_FACES, 20                   ; i32 bits by direction, -1 none yet
.set CU_SIZE, 24
.set CL_N, 0                        ; u32
.set CL_CU, 8                       ; CU[CUMAX]
.set CUMAX, 32
.set CL_SIZE, CL_CU+CUMAX*CU_SIZE
.set MAXCHARGE, 1000
.set BV_DEFAULT, 0                  ; behaviours of a block
.set BV_SCULK, 1
.set BV_VEIN, 2

; sk_addcursor(x0 BE*, x1 P, w2 charge, w3 update, w4 decay, w5 faces): the 33rd and later ones are lost
sk_addcursor:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ldr x0, [x19, #BS_PTR]
    cbnz x0, 1f
    mov x0, #CL_SIZE
    bl _rt_alloc
    str x0, [x19, #BS_PTR]
1:  ldr w9, [x0, #CL_N]
    cmp w9, #CUMAX
    b.hs 9f
    add w10, w9, #1
    str w10, [x0, #CL_N]
    mov w10, #CU_SIZE
    umaddl x9, w9, w10, x0
    add x9, x9, #CL_CU
    str x20, [x9, #CU_POS]
    stp w21, w22, [x9, #CU_CHARGE]
    stp w23, w24, [x9, #CU_DECAY]
9:  LEAVE

.section __TEXT,__const
sk_dirs: .asciz "down"
    .asciz "up"
    .asciz "north"
    .asciz "south"
    .asciz "west"
    .asciz "east"
.text
.p2align 2
; sk_rdcursors(x0 BE*): reads "cursors" (R cursors_from_nbt)
sk_rdcursors:
    ENTER 4*NV_SIZE+2*NI_SIZE       ; list, cursor, value, name; two walks
    mov x19, x0
    mov x0, sp
    mov x1, x19
    CSTR x2, "cursors"
    bl _bg_rawget
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #4*NV_SIZE
    mov x1, sp
    bl _nbtr_iter
    mov w20, #0
1:  cmp w20, #CUMAX
    b.hs 9f
    add w20, w20, #1
    add x0, sp, #4*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
.macro CUR key, type, lab
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #\type
    b.ne \lab
.endm
.macro CURI wd, key, default
    mov \wd, #\default
    CUR \key, TAG_INT, 77f
    add x0, sp, #2*NV_SIZE
    bl _nbtr_int
    mov \wd, w0
77:
.endm
    CUR pos, TAG_INTS, 1b
    ldr w9, [sp, #2*NV_SIZE+NV_COUNT]
    cmp w9, #3
    b.ne 1b
    ldr x9, [sp, #2*NV_SIZE+NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    PK x21, w10, w11, w12
    CURI w22, charge, 0
    CURI w23, update_delay, 0
    CURI w24, decay_delay, 1
    mov w25, #-1
    CUR facings, TAG_LIST, 4f
    mov w25, #0
    add x0, sp, #4*NV_SIZE+NI_SIZE
    add x1, sp, #2*NV_SIZE
    bl _nbtr_iter
2:  add x0, sp, #4*NV_SIZE+NI_SIZE
    add x1, sp, #3*NV_SIZE
    bl _nbtr_next
    cbz w0, 4f
    ADR x26, sk_dirs
    mov w27, #0
3:  add x0, sp, #3*NV_SIZE
    mov x1, x26
    bl _nbtr_is
    mov w9, #1
    lsl w9, w9, w27
    orr w9, w25, w9
    cmp w0, #0
    csel w25, w9, w25, ne
    mov x0, x26
    bl _strlen
    add x26, x26, x0
    add x26, x26, #1
    add w27, w27, #1
    cmp w27, #6
    b.ne 3b
    b 2b
4:  mov w9, #MAXCHARGE
    bic w22, w22, w22, asr #31
    cmp w22, w9
    csel w2, w22, w9, lt
    bic w3, w23, w23, asr #31
    bic w24, w24, w24, asr #31
    cmp w24, #1
    csinc w4, w24, wzr, lt
    mov x0, x19
    mov x1, x21
    mov w5, w25
    bl sk_addcursor
    b 1b
9:  LEAVE
; sk_wrcursors(NW*, BE*) (R cursors_to_nbt)
sk_wrcursors:
    ENTER 16
    mov x19, x0
    ldr x20, [x1, #BS_PTR]
    mov w21, #0
    cbz x20, 1f
    ldr w21, [x20, #CL_N]
    add x20, x20, #CL_CU
1:  mov x0, x19
    CSTR x1, "cursors"
    mov w2, #TAG_COMPOUND
    mov w3, w21
    bl _nbtw_list
2:  cbz w21, 9f
    mov x0, x19
    mov x1, #0
    bl _nbtw_begin
    ldr x9, [x20, #CU_POS]
    UNP x9
    stp w1, w2, [sp]
    str w3, [sp, #8]
    mov x0, x19
    CSTR x1, "pos"
    mov x2, sp
    mov w3, #3
    bl _nbtw_ints
.macro CUW key, at
    mov x0, x19
    CSTR x1, "\key"
    ldrsw x2, [x20, #\at]
    bl _nbtw_int
.endm
    CUW charge, CU_CHARGE
    CUW decay_delay, CU_DECAY
    CUW update_delay, CU_UPDATE
    ldr w22, [x20, #CU_FACES]
    tbnz w22, #31, 5f
    fmov s0, w22
    cnt v0.8b, v0.8b
    addv b0, v0.8b
    fmov w3, s0
    mov x0, x19
    CSTR x1, "facings"
    mov w2, #TAG_STRING
    bl _nbtw_list
    ADR x23, sk_dirs
3:  cbz w22, 5f
    tbz w22, #0, 4f
    mov x0, x19
    mov x1, #0
    mov x2, x23
    bl _nbtw_string
4:  mov x0, x23
    bl _strlen
    add x23, x23, x0
    add x23, x23, #1
    lsr w22, w22, #1
    b 3b
5:  mov x0, x19
    bl _nbtw_end
    add x20, x20, #CU_SIZE
    sub w21, w21, #1
    b 2b
9:  LEAVE

; _sculk_catalyst(LVL*, d0-d2 where a mob died) -> x0 BE* of the catalyst that takes its experience, 0 none in reach
; (G catalyst_takes_experience): the nearest within 8 blocks, at the same distance the one in the chunk further west or
; north. Then no experience drops, and _sculk_charge is called with it
FN _sculk_catalyst
    ENTER
    mov x19, x0
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov x20, #0
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 9f
    fcvtms w21, d8
    fcvtms w22, d9
    fcvtms w23, d10
    asr w24, w21, #4
    asr w25, w23, #4
    MOV64 x9, 0x7ff0000000000000
    fmov d11, x9
    ADR x9, sk_types
    ldr w27, [x9, #4*SK_CATALYST]
    mov w26, #0
1:  mov w9, #3
    udiv w10, w26, w9               ; x first, z within
    msub w11, w10, w9, w26
    add w1, w24, w10
    sub w1, w1, #1
    add w2, w25, w11
    sub w2, w2, #1
    mov x0, x19
    bl _lvl_chunk
    cbz x0, 4f
    ldr x0, [x0, #CH_BE]
2:  cbz x0, 4f
    ldr w9, [x0, #BE_TYPE]
    cmp w9, w27
    b.ne 3f
    ldp w9, w10, [x0, #BE_POS]
    ldr w11, [x0, #BE_POS+8]
    sub w12, w9, w21
    sub w13, w10, w22
    sub w14, w11, w23
    smull x12, w12, w12
    smaddl x12, w13, w13, x12
    smaddl x12, w14, w14, x12
    cmp x12, #64
    b.gt 3f
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fsub d0, d8, d0
    fsub d1, d9, d1
    fsub d2, d10, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcmp d0, d11
    b.pl 3f
    fmov d11, d0
    mov x20, x0
3:  ldr x0, [x0, #BE_NEXT]
    b 2b
4:  add w26, w26, #1
    cmp w26, #9
    b.ne 1b
9:  mov x0, x20
    LEAVE

; _sculk_charge(LVL*, x1 BE* of _sculk_catalyst, w2 experience, d0-d2 the same place): it goes into the ground, and the
; catalyst blooms
FN _sculk_charge
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    fmov d3, #0.5
    fadd d1, d1, d3
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    PK x22, w9, w10, w11
    mov x0, x20
    bl sk_open
1:  cmp w21, #0
    b.le 2f
    ldr x9, [x20, #BS_PTR]
    cbz x9, 11f
    ldr w9, [x9, #CL_N]
    cmp w9, #CUMAX
    b.hs 2f
11: mov w9, #MAXCHARGE
    cmp w21, w9
    csel w2, w21, w9, lt
    sub w21, w21, w2
    mov x0, x20
    mov x1, x22
    mov w3, #0
    mov w4, #1
    mov w5, #-1
    bl sk_addcursor
    b 1b
2:  mov x0, x20
    bl _lvl_be_changed
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    PK x23, w9, w10, w11
    GET x23
    mov w24, w0
    BNEB w24, sculk_catalyst, 9f
    SP w24, bloom, #1
    mov x0, x23
    mov w1, w24
    bl _bx_set3
    mov x0, x23
    mov w1, w24
    mov w2, #8
    bl _bx_ltick
    mov w25, #2
3:  mov x0, x23
    bl sk_centre
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ADR x0, sk_rng
    bl _lr_gauss
    ldr d11, sk_02
    fmadd d8, d0, d11, d8
    ADR x0, sk_rng
    bl _lr_gauss
    fmadd d10, d0, d11, d10
    ldr d0, sk_065
    fadd d9, d9, d0
    ADR x9, sk_ids
    ldr w0, [x9, #I_PSOUL]
    tbnz w0, #31, 4f
    mov x1, #0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    movi d3, #0
    movi d4, #0
    movi d5, #0
    bl _pt_add
4:  subs w25, w25, #1
    b.ne 3b
    bl _bx_randf
    LF s1, 0.4
    fmul s0, s0, s1
    LF s1, 0.6
    fadd s1, s0, s1
    fmov s0, #2.0
    mov x0, x23
    mov w1, #SND_block_sculk_catalyst_bloom
    bl _bx_sndv
9:  LEAVE
.p2align 3
sk_02: .double 0.2
sk_065: .double 0.65

; sk_behav(w0 state) -> w0 BV_. Uses w1, x16, x17
sk_behav:
    BLKOF w1, w0
    NBLK w16, sculk
    cmp w1, w16
    mov w0, #BV_SCULK
    b.eq 1f
    NBLK w16, sculk_vein
    cmp w1, w16
    mov w0, #BV_VEIN
    b.eq 1f
    mov w0, #BV_DEFAULT
1:  ret
; sk_vfaces(w0 state) -> w0 the faces of a sculk vein, 0 for other blocks
sk_vfaces:
    BEQB w0, sculk_vein, 1f
    mov w0, #0
    ret
1:  b _bx_mfaces

; sk_cursors(x0 BE*): SculkSpreader.updateCursors from the catalyst x23. x19 LVL*
; processed cursors at 0, by place at MPS: P, u32 index of the one others join, u32 charge there
.set MPS, CUMAX*CU_SIZE
.set MP_SIZE, 16
sk_cursors:
    ENTER MPS+CUMAX*MP_SIZE+CU_SIZE+8
    mov x20, x0
    ldr x21, [x20, #BS_PTR]
    mov w22, #0                     ; read
    mov w24, #0                     ; processed
    mov w25, #0                     ; places
1:  ldr w9, [x21, #CL_N]
    cmp w22, w9
    b.hs 7f
    mov w10, #CU_SIZE
    umaddl x9, w22, w10, x21
    add w22, w22, #1
    ldp x10, x11, [x9, #CL_CU]
    ldr x12, [x9, #CL_CU+16]
    add x26, sp, #MPS+CUMAX*MP_SIZE
    stp x10, x11, [x26]
    str x12, [x26, #16]
    UNP x10
    mov w4, w1
    mov w5, w2
    mov w6, w3
    UNP x23
.macro FARC a, b                    ; further than 1024 away: gone
    subs \a, \a, \b
    cneg \a, \a, mi
    cmp \a, #1024
    b.gt 1b
.endm
    FARC w4, w1
    FARC w5, w2
    FARC w6, w3
    mov x0, x26
    bl sk_cursor
    ldr w9, [x26, #CU_CHARGE]
    cmp w9, #0
    b.gt 2f
    ldr x0, [x26, #CU_POS]
    mov w1, #3006
    mov w2, #0
    bl _bx_levent
    b 1b
2:  ; joins another one there
    ldr x10, [x26, #CU_POS]
    add x11, sp, #MPS
    mov w12, #0
3:  cmp w12, w25
    b.eq 5f
    ldr x13, [x11]
    cmp x13, x10
    b.eq 4f
    add x11, x11, #MP_SIZE
    add w12, w12, #1
    b 3b
4:  ldr w13, [x11, #12]
    add w13, w13, w9
    str w13, [x11, #12]
    ldr w13, [x11, #8]
    mov w14, #CU_SIZE
    umull x13, w13, w14
    add x14, sp, #0
    add x13, x14, x13
    ldp w14, w15, [x13, #CU_CHARGE]
    add w12, w14, w9
    cmp w12, #MAXCHARGE
    b.gt 41f
    ldr w9, [x26, #CU_UPDATE]
    cmp w9, w15
    csel w15, w9, w15, lt
    stp w12, w15, [x13, #CU_CHARGE]
    b 1b
41: cmp w9, w14
    b.ge 6f
    str w24, [x11, #8]
    b 6f
5:  str x10, [x11]
    stp w24, w9, [x11, #8]
    add w25, w25, #1
6:  mov w14, #CU_SIZE
    umull x13, w24, w14
    add x14, sp, #0
    add x13, x14, x13
    ldp x10, x11, [x26]
    ldr x12, [x26, #16]
    stp x10, x11, [x13]
    str x12, [x13, #16]
    add w24, w24, #1
    b 1b
7:  ; how much is where, for the eye: ln(charge + 1) / 2.3 + 1 particles. In whole numbers that is one more from a charge
    ; of 9, 99, 992 and 9897
    add x26, sp, #MPS
8:  cbz w25, 9f
    sub w25, w25, #1
    ldp w9, w10, [x26, #8]
    mov w14, #CU_SIZE
    umull x13, w9, w14
    add x14, sp, #0
    add x13, x14, x13
    ldr w2, [x13, #CU_FACES]
    tbnz w2, #31, 81f
    mov w11, #1
    cmp w10, #9
    cinc w11, w11, ge
    cmp w10, #99
    cinc w11, w11, ge
    cmp w10, #992
    cinc w11, w11, ge
    mov w12, #9897
    cmp w10, w12
    cinc w11, w11, ge
    add w2, w2, w11, lsl #6
    ldr x0, [x26]
    mov w1, #3006
    bl _bx_levent
81: add x26, x26, #MP_SIZE
    b 8b
9:  ; back into the catalyst, if it is still there
    UNP x23
    mov x0, x19
    bl _lvl_be
    cbz x0, 95f
    mov x20, x0
    bl sk_kind
    cmp w0, #SK_CATALYST
    b.ne 95f
    ldr x21, [x20, #BS_PTR]
    cbz x21, 95f
    cbz w24, 93f
    str w24, [x21, #CL_N]
    add x0, x21, #CL_CU
    mov x1, sp
    mov w2, #CU_SIZE
    umull x2, w24, w2
    bl _memcpy
    b 94f
93: str xzr, [x20, #BS_PTR]
    mov x0, x21
    bl _rt_free
94: mov x0, x20
    bl _lvl_be_changed
95: LEAVE

; sk_cursor(x0 CU*): ChargeCursor.update. x23 P of the catalyst. Whether its chunk ticks was asked before
sk_cursor:
    ENTER
    mov x20, x0
    ldp w9, w10, [x20, #CU_CHARGE]
    cmp w9, #0
    b.le 9f
    cmp w10, #0
    b.le 1f
    sub w10, w10, #1
    str w10, [x20, #CU_UPDATE]
    b 9f
1:  ldr x21, [x20, #CU_POS]
    GET x21
    mov w22, w0
    bl sk_behav
    mov w24, w0
    ; attemptSpreadVein. Without a behaviour of its own (air, stone): veins grow back where the cursor came from
    ldr w25, [x20, #CU_FACES]
    cbnz w24, 3f
    tbnz w25, #31, 2f
    cbz w25, 3f
    BSF w22, SF_AIR, 21f
    FLU w9, w22
    mov w10, #0x0801
    cmp w9, w10
    b.ne 5f
21: mov x0, x21
    mov w1, w22
    mov w2, w25
    bl sk_regrow
    b 4f
2:  mov w2, #1                      ; it has not been anywhere: only within the block
    b 31f
3:  mov w2, #3
31: mov x0, x21
    mov w1, w22
    bl sk_spreadall
4:  cbz w0, 5f
    cmp w24, #BV_SCULK
    b.eq 41f
    GET x21
    mov w22, w0
    bl sk_behav
    mov w24, w0
41: mov x0, x21
    mov w1, #SND_block_sculk_spread
    bl _bx_snd
5:  mov x0, x20
    mov w1, w24
    bl sk_usecharge
    str w0, [x20, #CU_CHARGE]
    cmp w0, #0
    b.gt 6f
    cmp w24, #BV_VEIN
    b.ne 9f
    mov w0, w22
    mov x1, x21
    bl sk_discharge
    b 9f
6:  mov x0, x21
    bl sk_move
    cmp x0, x21
    b.eq 7f
    mov x25, x0
    cmp w24, #BV_VEIN
    b.ne 61f
    mov w0, w22
    mov x1, x21
    bl sk_discharge
61: str x25, [x20, #CU_POS]
    GET x25
    mov w22, w0
7:  mov w0, w22
    bl sk_behav
    cbz w0, 8f
    mov w0, w22
    bl sk_vfaces
    str w0, [x20, #CU_FACES]
8:  mov w10, #1
    ldr w9, [x20, #CU_DECAY]
    subs w9, w9, #1
    csel w9, wzr, w9, mi
    cmp w24, #BV_DEFAULT
    csel w9, w9, w10, eq
    str w9, [x20, #CU_DECAY]
    str w10, [x20, #CU_UPDATE]
9:  LEAVE

; sk_regrow(x0 P, w1 state there, w2 faces) -> w0 1: SculkVeinBlock.regrow
sk_regrow:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    DEFN w22, sculk_vein
    mov w23, #0
    mov w24, #0
1:  lsr w9, w21, w24
    tbz w9, #0, 2f
    GETN x19, w24
    mov w1, w24
    bl _bx_attach
    cbz w0, 2f
    mov w0, w22
    mov w1, w24
    mov w2, #1
    bl _bx_dirset
    mov w22, w0
    mov w23, #1
2:  add w24, w24, #1
    cmp w24, #6
    b.ne 1b
    cbz w23, 9f
    FLU w9, w20
    cbz w9, 3f
    SP w22, waterlogged, #1
3:  mov x0, x19
    mov w1, w22
    bl _bx_set3
9:  mov w0, w23
    LEAVE

; sk_spreadall(x0 P, w1 state, w2 ways: 1 within the block, 3 also beside it and around the corner) -> w0 how many veins:
; MultifaceSpreader.spreadAll as sculk veins do it
sk_spreadall:
    ENTER
    mov x19, x0
    mov w27, w2
    mov w0, w1
    mov w26, w0
    bl sk_behav
    mov w20, #-1                    ; other blocks spread from all faces
    cmp w0, #BV_VEIN
    b.ne 1f
    mov w0, w26
    bl _bx_mfaces
    mov w20, w0
1:  mov w25, #0
    mov w21, #0
2:  lsr w9, w20, w21
    tbz w9, #0, 6f
    mov w22, #0
3:  eor w9, w22, w21
    cmp w9, #1
    b.ls 5f                         ; the same axis
    tbnz w20, #31, 31f
    lsr w9, w20, w22
    tbnz w9, #0, 5f
31: mov x24, x19                    ; SAME_POSITION
    mov x0, x19
    mov x1, x24
    mov w2, w22
    mov w3, #0
    bl sk_canspread
    tbz w0, #31, 4f
    cmp w27, #1
    b.eq 5f
    NB x24, x19, w22                ; SAME_PLANE
    mov x0, x19
    mov x1, x24
    mov w2, w21
    mov w3, #0
    bl sk_canspread
    tbz w0, #31, 4f
    NB x24, x24, w21                ; WRAP_AROUND
    mov x0, x19
    mov x1, x24
    eor w2, w22, #1
    mov w3, #1
    bl sk_canspread
    tbnz w0, #31, 5f
4:  mov w1, w0
    mov x0, x24
    mov w2, #2
    bl _bx_set
    add w25, w25, w0
5:  add w22, w22, #1
    cmp w22, #6
    b.ne 3b
6:  add w21, w21, #1
    cmp w21, #6
    b.ne 2b
    mov w0, w25
    LEAVE

; sk_canspread(x0 P from, x1 P to, w2 face there, w3 1 = around a corner) -> w0 the state with the new vein or -1
; (SculkVeinSpreaderConfig.canSpreadInto, then MultifaceBlock.getStateForPlacement)
sk_canspread:
    ENTER
    mov x19, x0
    mov x21, x1
    mov w22, w2
    mov w25, w3
    GETN x21, w22
    mov w24, w0
    BEQB w24, sculk, 8f
    BEQB w24, sculk_catalyst, 8f
    BEQB w24, moving_piston, 8f
    cbz w25, 1f
    eor w9, w22, #1
    NB x0, x19, w9
    mov w1, w22
    bl _bx_sturdy
    cbnz w0, 8f
1:  GET x21
    mov w23, w0
    FLU w26, w23
    mov w9, #0x0801
    cmp w26, #0
    ccmp w26, w9, #4, ne
    b.ne 8f
    BTAG w23, fire, 8f
    mov w20, #0                     ; faces of a vein that is there
    BEQB w23, sculk_vein, 2f
    BSF w23, SF_REPLACEABLE, 3f
    BSF w23, SF_AIR, 3f
    BNEB w23, water, 8f
    cbz w26, 8f
    b 3f
2:  mov w0, w23
    bl _bx_mfaces
    lsr w9, w0, w22
    tbnz w9, #0, 8f
    mov w20, #1
3:  mov w0, w24
    mov w1, w22
    bl _bx_attach
    cbz w0, 8f
    mov w0, w23
    cbnz w20, 4f
    DEFN w0, sculk_vein
    cbz w26, 4f
    mov w20, w0
    SP w20, waterlogged, #1
4:  mov w1, w22
    mov w2, #1
    bl _bx_dirset
    b 9f
8:  mov w0, #-1
9:  LEAVE

; sk_discharge(w0 state of a vein, x1 P): SculkVeinBlock.onDischarged: faces on sculk go
sk_discharge:
    ENTER
    mov w20, w0
    mov x19, x1
    BNEB w20, sculk_vein, 9f
    bl _bx_mfaces
    mov w21, w0
    mov w22, #0
1:  lsr w9, w21, w22
    tbz w9, #0, 2f
    GETN x19, w22
    BNEB w0, sculk, 2f
    mov w0, w20
    mov w1, w22
    mov w2, #0
    bl _bx_dirset
    mov w20, w0
    mov w9, #1
    lsl w9, w9, w22
    bic w21, w21, w9
2:  add w22, w22, #1
    cmp w22, #6
    b.ne 1b
    cbnz w21, 3f
    GET x19
    FLU w9, w0
    DEFN w20, air
    cbz w9, 3f
    DEFN w20, water
3:  mov x0, x19
    mov w1, w20
    bl _bx_set3
9:  LEAVE

; sk_place(x0 P of a vein) -> w0 1: SculkVeinBlock.attemptPlaceSculk: one of the blocks it lies on turns into sculk
sk_place:
    ENTER 16
    mov x19, x0
    GET x19
    bl _bx_mfaces
    mov w20, w0
    MOV64 x9, 0x0000050403020100
    str x9, [sp]
    mov x0, sp
    mov w1, #6
    bl sk_shuffle
    mov w21, #0
1:  ldrb w22, [sp, w21, uxtw]
    lsr w9, w20, w22
    tbz w9, #0, 2f
    NB x23, x19, w22
    GET x23
    mov w24, w0
    BTAG w24, sculk_replaceable, 3f
2:  add w21, w21, #1
    cmp w21, #6
    b.ne 1b
    mov w0, #0
    b 9f
3:  mov x0, x23
    mov w1, w24
    mov w2, #NF_PUSH_UP
    bl _bx_notify
    DEFN w24, sculk
    mov x0, x23
    mov w1, w24
    bl _bx_set3
    mov x0, x23
    mov w1, #SND_block_sculk_spread
    bl _bx_snd
    mov x0, x23
    mov w1, w24
    mov w2, #3
    bl sk_spreadall
    mov w25, #0
4:  eor w9, w25, #1
    cmp w9, w22
    b.eq 5f
    NB x26, x23, w25
    GET x26
    mov x1, x26
    bl sk_discharge                 ; only veins
5:  add w25, w25, #1
    cmp w25, #6
    b.ne 4b
    mov w0, #1
9:  LEAVE

; sk_shuffle(x0 u8*, w1 n): Util.shuffle with the level's random
sk_shuffle:
    ENTER
    mov x19, x0
    mov w20, w1
1:  mov w1, w20
    bl _bx_rand
    sub w20, w20, #1
    ldrb w9, [x19, w20, uxtw]
    ldrb w10, [x19, w0, uxtw]
    strb w10, [x19, w20, uxtw]
    strb w9, [x19, w0, uxtw]
    cmp w20, #1
    b.ne 1b
    LEAVE

; sk_usecharge(x0 const CU*, w1 BV_) -> w0 the charge that is left (attemptUseCharge). x23 P of the catalyst
sk_usecharge:
    ENTER
    ldr x21, [x0, #CU_POS]
    ldr w20, [x0, #CU_CHARGE]
    cmp w1, #BV_SCULK
    b.eq 3f
    b.hi 1f
    ldr w9, [x0, #CU_DECAY]
    cmp w9, #0
    csel w20, w20, wzr, gt
    b 9f
1:  mov x0, x21
    bl sk_place
    sub w20, w20, w0
    cbnz w0, 9f
    mov w1, #10
    bl _bx_rand
    cbnz w0, 9f
    lsr w20, w20, #1
    b 9f
3:  mov w1, #10
    bl _bx_rand
    cbnz w0, 9f
    UNP x21
    mov w4, w1
    mov w5, w2
    mov w6, w3
    UNP x23
    sub w4, w4, w1
    sub w5, w5, w2
    sub w6, w6, w3
    mul w4, w4, w4
    madd w4, w5, w5, w4
    madd w22, w6, w6, w4            ; distance^2
    cmp w22, #16
    b.lt 5f
    mov x0, x21
    bl sk_cangrow
    cbz w0, 5f
    mov w1, #10
    bl _bx_rand
    cmp w0, w20
    b.ge 4f
    ; getRandomGrowthState
    mov w1, #11
    bl _bx_rand
    DEFN w24, sculk_shrieker
    cbz w0, 31f
    DEFN w24, sculk_sensor
31: GETI x21, DU
    FLU w9, w0
    cbz w9, 32f
    SP w24, waterlogged, #1
32: NBI x0, x21, DU
    mov w1, w24
    bl _bx_set3
    BLKOF w9, w24
    ldr x10, [x28, #BX_BK]
    add x10, x10, x9, lsl #6
    ldrh w1, [x10, #BK_SNDPLACE]
    fmov s0, #1.0
    fmov s1, #1.0
    mov x0, x21
    bl _bx_sound
4:  subs w20, w20, #10
    csel w20, wzr, w20, mi
    b 9f
5:  mov w1, #5
    bl _bx_rand
    cbnz w0, 9f
    mov w9, #1
    cmp w22, #16
    b.lt 6f
    ; getDecayPenalty: the further away, the more is lost
    scvtf d0, w22
    fsqrt d0, d0
    fcvt s0, d0
    fmov s1, #4.0
    fsub s0, s0, s1
    fmul s0, s0, s0
    LF s1, 400.0
    fdiv s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
    scvtf s1, w20
    fmul s0, s1, s0
    fmov s1, #0.5
    fmul s0, s0, s1
    fcvtzs w9, s0
    cmp w9, #1
    csinc w9, w9, wzr, gt
6:  sub w20, w20, w9
9:  mov w0, w20
    LEAVE

; sk_cangrow(x0 P) -> w0 1: SculkBlock.canPlaceGrowth: room above and fewer than three sensors and shriekers around
sk_cangrow:
    ENTER
    mov x19, x0
    GETI x19, DU
    mov w20, w0
    BSF w20, SF_AIR, 1f
    BNEB w20, water, 8f
    FLU w9, w20
    mov w10, #0x0801
    cmp w9, w10
    b.ne 8f
1:  UNP x19
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w27, #3
    mov w23, #-4
2:  mov w24, #0
3:  mov w25, #-4
4:  add w9, w20, w25
    add w10, w21, w24
    add w11, w22, w23
    PK x0, w9, w10, w11
    bl _bx_get
    BNTAG w0, sculk_growth_inhibitors, 5f
    subs w27, w27, #1
    b.eq 8f
5:  add w25, w25, #1
    cmp w25, #4
    b.le 4b
    add w24, w24, #1
    cmp w24, #2
    b.le 3b
    add w23, w23, #1
    cmp w23, #4
    b.le 2b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

.section __TEXT,__const
sk_offs:                            ; x, y, z of the 18 neighbours that share a face or an edge, in vanilla's order
.irp z, -1, 0, 1
.irp y, -1, 0, 1
.irp x, -1, 0, 1
.if ((\x)*(\y)*(\z) == 0) && (((\x)*(\x)+(\y)*(\y)+(\z)*(\z)) != 0)
    .byte \x, \y, \z
.endif
.endr
.endr
.endr
.text
.p2align 2
; sk_move(x0 P) -> x0 where the charge goes, the same place when nowhere: ChargeCursor.getValidMovementPos: a random
; neighbour of sculk or veins, best a vein on something sculk can replace
sk_move:
    ENTER 32
    mov x19, x0
    mov x20, x0                     ; best
    mov w9, #0
1:  strb w9, [sp, w9, uxtw]
    add w9, w9, #1
    cmp w9, #18
    b.ne 1b
    mov x0, sp
    mov w1, #18
    bl sk_shuffle
    mov w21, #0
2:  ldrb w9, [sp, w21, uxtw]
    add w9, w9, w9, lsl #1
    ADR x10, sk_offs
    add x10, x10, w9, uxtw
    ldrsb w22, [x10]
    ldrsb w23, [x10, #1]
    ldrsb w24, [x10, #2]
    UNP x19
    add w1, w1, w22
    add w2, w2, w23
    add w3, w3, w24
    PK x25, w1, w2, w3
    GET x25
    mov w26, w0
    bl sk_behav
    cbz w0, 7f
    mov w27, w0
    ; isMovementUnobstructed: around an edge one of the two ways has to be open
    mov w9, #DN
    cmp w24, #0
    cinc w12, w9, gt                ; z: north, south
    mov w9, #DW
    cmp w22, #0
    cinc w10, w9, gt                ; x: west, east
    cset w11, gt
    cmp w23, #0
    cset w11, gt                    ; y: down, up
    cbz w22, 3f
    cbz w23, 4f
    cbnz w24, 7f
    mov w22, w10                    ; x and y
    mov w23, w11
    b 5f
3:  cbz w23, 6f                     ; one axis: beside it
    cbz w24, 6f
    mov w22, w11                    ; y and z
    mov w23, w12
    b 5f
4:  cbz w24, 6f
    mov w22, w10                    ; x and z
    mov w23, w12
5:  NB x0, x19, w22
    eor w1, w22, #1
    bl _bx_sturdy
    cbz w0, 6f
    NB x0, x19, w23
    eor w1, w23, #1
    bl _bx_sturdy
    cbnz w0, 7f
6:  mov x20, x25
    cmp w27, #BV_VEIN
    b.ne 7f
    mov w0, w26                     ; hasSubstrateAccess
    bl _bx_mfaces
    mov w22, w0
    mov w23, #0
61: lsr w9, w22, w23
    tbz w9, #0, 62f
    GETN x25, w23
    BTAG w0, sculk_replaceable, 9f
62: add w23, w23, #1
    cmp w23, #6
    b.ne 61b
7:  add w21, w21, #1
    cmp w21, #18
    b.ne 2b
9:  mov x0, x20
    LEAVE

; ================================================================ who stands, walks, lands, swims, rides and is hurt
; Horizon works these events out of what changed in a tick (G tick_entity_events), and only while something listens.
; One record per creature, vehicle and lying item, in the order of the level's list
.set ST_ID, 0                       ; i32 network id
.set ST_BITS, 4                     ; u32 SB_
.set ST_DIST, 8                     ; f32 moveDist
.set ST_STEP, 12                    ; f32 nextStep
.set ST_LAST, 16                    ; f64[3]
.set ST_VEH, 40                     ; i32 id of what it rides, 0 nothing
.set ST_HURT, 44                    ; i32 hurt time in the last tick; the player's health as f32
.set ST_VPOS, 48                    ; f64[3] where that is
.set STEPSZ, 80
.set SB_GROUND, 1
.set SB_WATER, 2
.set SB_FALLING, 4                  ; an item
.set SB_NEW, 8
.set SB_QUIET, 16                   ; only for sk_motion: sneaks or flies
.set SB_WARDEN, 32
.set SB_VEHICLE, 64
.zerofill __DATA,__bss,sk_steps,64,3
.set SS_OLD, 0                      ; records of the last tick, their number and room
.set SS_NOLD, 8
.set SS_COLD, 12
.set SS_NEW, 16                     ; of this one
.set SS_NNEW, 24
.set SS_CNEW, 28
.set SS_AT, 32                      ; u32 the next old one
.set SS_PL, 36                      ; u32 1 = sk_plst is known
.zerofill __DATA,__bss,sk_plst,STEPSZ,3
; {address, bytes} of what belongs to the level in place, ended by 0: another loaded level's takes its place while that
; one ticks (dimension.s). Every other variable here is the same for all levels, or lives only within one call
.section __DATA,__const
.p2align 3
.globl _sculk_level
_sculk_level:
    .quad _ge_on, 4
    .quad sk_seen, 4
    .quad sk_steps, 64
    .quad sk_plst, STEPSZ
    .quad 0
.text
.p2align 2
; _sculk_drop(): nothing of the level in place is needed any more
FN _sculk_drop
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _ge_on
    str wzr, [x9]
    ADR x9, sk_seen
    str wzr, [x9]
    ADR x9, sk_steps
    ldr x0, [x9, #SS_OLD]
    ldr x10, [x9, #SS_NEW]
    str x10, [sp, #-16]!
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    str xzr, [x9, #SS_AT]           ; and SS_PL
    bl _rt_free
    ldr x0, [sp], #16
    bl _rt_free
    ldp x29, x30, [sp], #16
    ret
.zerofill __DATA,__bss,sk_kinds,8,3 ; u8* by entity type: EK_
.set EK_MOB, 1
.set EK_VEHICLE, 2
.set EK_ITEM, 4
.set EK_ONPOS, 8                    ; items, orbs, TNT: they stand on what holds them
.set EK_STAND, 16
.set EK_SHULKER, 32                 ; makes no steps
.set EK_CART, 64

; sk_kindinit(): EK_ per entity type
sk_kindinit:
    ENTER
    ADR x20, _ent_g
    ldr w21, [x20, #G_NTYPES]
    mov x0, x21
    bl _rt_alloc
    mov x22, x0
    ADR x9, sk_kinds
    ldr x0, [x9]
    str x22, [x9]
    cbz x0, 1f
    bl _rt_free
1:  mov w19, #0
    ldr x23, [x20, #G_TYPES]
2:  cmp w19, w21
    b.hs 6f
    ldr s0, [x23, #ET_HEALTH]
    fcmp s0, #0.0
    mov w9, #EK_MOB
    csel w24, w9, wzr, gt
    ldr w0, [x23, #ET_NAME]
    bl _pack_str
    mov x25, x0
.macro KINDIF text, kind
    mov x0, x25
    CSTR x1, "\text"
    bl _strstr
    cmp x0, #0
    mov w9, #\kind
    csel w24, w9, w24, ne
.endm
    KINDIF "minecart", EK_VEHICLE|EK_CART
    KINDIF "_boat", EK_VEHICLE
    KINDIF "_raft", EK_VEHICLE
    strb w24, [x22, w19, uxtw]
    add x23, x23, #ET_SIZE
    add w19, w19, #1
    b 2b
6:
.macro KINDOF name, kind
    CSTR x0, "minecraft:\name"
    bl _ent_find
    tbnz w0, #31, 77f
    mov w9, #\kind
    strb w9, [x22, w0, uxtw]
77:
.endm
    KINDOF item, EK_ITEM|EK_ONPOS
    KINDOF experience_orb, EK_ONPOS
    KINDOF tnt, EK_ONPOS
    KINDOF armor_stand, EK_STAND
    KINDOF shulker, EK_MOB|EK_SHULKER
    LEAVE

; _sculk_tick(LVL*): once per tick after everything moved, before the block entities (G tick_sculk_entities)
FN _sculk_tick
    ENTER
    mov x19, x0
    ; WardenSpawnTracker.tick: the player's, whether anything listens or not, and once a tick: not for a level they are not in
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLEVEL]
    cmp x9, x19
    b.ne 2f
    ADR x9, _sculk_warn
    ldp w10, w11, [x9]
    mov w12, #EVERY_WARNING
    add w13, w11, #1
    cmp w11, w12
    csel w11, w13, wzr, lt
    b.lt 1f
    subs w10, w10, #1
    csel w10, wzr, w10, mi
1:  stp w10, w11, [x9]
    ldr w10, [x9, #8]
    cmp w10, #0
    b.le 2f
    sub w10, w10, #1
    str w10, [x9, #8]
2:  ; is there still a sensor or shrieker? The last walk over the block entities saw it
    ADR x9, sk_seen
    ldr w20, [x9]
    str wzr, [x9]
    ADR x9, _ge_on
    str w20, [x9]
    ldr w9, [x19, #LVL_AUTH]
    cmp w9, #0
    csel w20, w20, wzr, ne
    ADR x9, _ge_mob_fn
    ldr x9, [x9]
    ADR x21, sk_steps
    cbnz w20, 3f
    cbnz x9, 3f
    ; nobody listens: what is known is out of date by the time somebody does
    str wzr, [x21, #SS_PL]
    ldr x0, [x21, #SS_OLD]
    cbz x0, 9f
    str xzr, [x21, #SS_OLD]
    str xzr, [x21, #SS_NOLD]
    bl _rt_free
    ldr x0, [x21, #SS_NEW]
    str xzr, [x21, #SS_NEW]
    str xzr, [x21, #SS_NNEW]
    cbz x0, 9f
    bl _rt_free
    b 9f
3:  ADR x28, _bx
    str x19, [x28, #BX_LVL]
    cbz w20, 5f
    ; stepOn: everything that stands on one, every tick
    ADR x22, _ent_g
    ldr x9, [x22, #G_PLEVEL]
    ldr x10, [x22, #G_PLAYER]
    cmp x9, x19
    b.ne 4f
    cbz x10, 4f
    ldr w9, [x10, #PL_FLAGS]
    tbz w9, #0, 4f
    ldp d0, d1, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    mov x0, #1
    bl sk_stand
4:  mov x0, x19
    ADR x1, sk_standent
    mov x2, #0
    bl _ent_each
5:  bl sk_player
    str wzr, [x21, #SS_AT]
    str wzr, [x21, #SS_NNEW]
    mov x0, x19
    ADR x1, sk_entity
    mov x2, #0
    bl _ent_each
    ldp x9, x10, [x21, #SS_OLD]     ; the new records are the next tick's old ones
    ldp x11, x12, [x21, #SS_NEW]
    stp x11, x12, [x21, #SS_OLD]
    stp x9, x10, [x21, #SS_NEW]
9:  LEAVE

; sk_near(d0 x, d2 z) -> w0 1 when entities tick there. Leaf, w1, w2, x9-x13
sk_near:
    fcvtms w1, d0
    asr w1, w1, #4
    fcvtms w2, d2
    asr w2, w2, #4
    b sk_sim

; for _ent_each: stepOn of whatever is on the ground
sk_standent:
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #1, 1f                  ; EF2_GROUND
    tbnz w9, #8, 1f                 ; EF2_REMOTE
    tbnz w9, #15, 1f                ; EF2_REMOVED
    ADR x10, sk_kinds
    ldr x10, [x10]
    ldr w11, [x0, #EN_TYPE]
    ldrb w11, [x10, w11, uxtw]
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    tbnz w11, #0, 2f                ; EK_MOB
    tbnz w11, #3, 3f                ; EK_ONPOS
    tbz w11, #4, 1f                 ; EK_STAND
    tst w9, #EF2_NOGRAV
    b.eq sk_stand
1:  ret
2:  tbz w9, #0, 1b                  ; EF2_ALIVE
    b sk_stand
3:  ENTER 16
    mov x20, x0
    bl sk_near
    cbz w0, 4f
    mov x0, x20
    LF s0, 0.2
    mov x1, sp
    bl _ent_on_pos
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    mov x0, x20
    ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    bl sk_standon
4:  LEAVE
; sk_stand(x0 1 or EN*, d0-d2 its place): on the block 0.2 below it. sk_standon(.., w9-w11 block)
sk_stand:
    ldr d3, sk_02b
    fsub d3, d1, d3
    fcvtms w9, d0
    fcvtms w10, d3
    fcvtms w11, d2
    b sk_standon
.p2align 3
sk_02b: .double 0.2
sk_standon:
    ENTER VI_SIZE
    ldr x19, [x28, #BX_LVL]
    mov x22, x0
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    PK x23, w9, w10, w11
    GET x23
    mov w24, w0
    BNSF w24, SF_BLOCKENT, 9f       ; nearly always
    BEQB w24, sculk_sensor, 1f
    BEQB w24, calibrated_sculk_sensor, 1f
    BNEB w24, sculk_shrieker, 9f
    ; a shrieker only minds the player, what they steer and what they threw
    cmp x22, #1
    b.eq 3f
    ldr w9, [x22, #EN_TYPE]
    ADR x10, sk_ids
    ldr w10, [x10, #I_ITEM]
    cmp w9, w10
    b.eq 2f
    mov x0, x22
    bl _animal_steered
    cbz w0, 9f
    b 3f
2:  ldr w9, [x22, #EN_DATA0+4]      ; IE_BITS and IE_THROWER of itement.s
    tbz w9, #0, 9f
    add x9, x22, #EN_EXTRA
    ldp x9, x10, [x9]
    ADR x11, _passive_player_uuid
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 9f
3:  bl sk_tryshriek
    b 9f
1:  mov w25, w24
    GP w25, sculk_sensor_phase
    cmp w0, #PHASE_INACTIVE
    b.ne 9f
    cmp x22, #1
    b.eq 11f
    ldr w9, [x22, #EN_TYPE]
    ADR x10, sk_ids
    ldr w10, [x10, #I_WARDEN]
    cmp w9, w10
    b.eq 9f
11: BNEB w24, calibrated_sculk_sensor, 12f
    mov w0, w24
    bl sk_back
    cmp w0, #1                      ; 0 or the frequency of a step
    b.hi 9f
12: ; forceScheduleVibration: nothing is asked, wool is heard as well
    UNP x23
    mov x0, x19
    bl _lvl_be
    cbz x0, 9f
    mov x20, x0
    bl sk_open
    mov x0, sp
    mov x1, #VI_SIZE
    bl _bzero
    stp d8, d9, [sp, #VI_POS]
    str d10, [sp, #VI_POS+16]
    mov w9, #GE_step+1
    str w9, [sp, #VI_EV]
    mov x0, x22
    bl sk_ref
    str x0, [sp, #VI_SRC]
    cmp x22, #1
    b.lo 13f
    b.ne 12f
    add x0, sp, #VI_UUID
    bl sk_plid
    b 13f
12:
    ldp x9, x10, [x22, #EN_UUID]
    stp x9, x10, [sp, #VI_UUID]
13: mov x0, x20
    mov x1, sp
    bl sk_schedule
9:  LEAVE

; sk_player(): the events of the player. x19 LVL*
sk_player:
    ENTER 16
    ADR x20, _ent_g
    ldr x9, [x20, #G_PLEVEL]
    cmp x9, x19
    b.ne 9f
    ldr x21, [x20, #G_PLAYER]
    cbz x21, 9f
    ADR x22, sk_plst
    ADR x23, sk_steps
    ldp d8, d9, [x21, #PL_POS]
    ldr d10, [x21, #PL_POS+16]
    fcvtms w9, d8
    fcvtms w10, d9
    fcvtms w11, d10
    PK x0, w9, w10, w11
    bl _bx_get
    FLU w9, w0
    and w9, w9, #0xff
    cmp w9, #1
    mov w9, #SB_WATER
    csel w24, w9, wzr, eq
    ldr w9, [x21, #PL_FLAGS]
    and w10, w9, #PF_GROUND
    orr w24, w24, w10
    tbnz w9, #1, 1f                 ; PF_FLY
    mov w11, #(PF_GROUND|PF_SNEAK)
    and w10, w9, w11
    cmp w10, w11
    b.ne 2f
1:  orr w24, w24, #SB_QUIET
2:  ldr s11, [x21, #PL_HEALTH]
    ldr x9, [x20, #G_VIT]
    cbz x9, 21f
    ldr s11, [x9, #VT_HEALTH]
21: ldr w25, [x23, #SS_PL]
    cbnz w25, 3f
    mov x0, x22
    mov x1, #STEPSZ
    bl _bzero
    mov w9, #1
    str w9, [x23, #SS_PL]
    fmov s0, #1.0
    str s0, [x22, #ST_STEP]
    stp d8, d9, [x22, #ST_LAST]
    str d10, [x22, #ST_LAST+16]
    str s11, [x22, #ST_HURT]
    and w9, w24, #(SB_GROUND|SB_WATER)
    str w9, [x22, #ST_BITS]
3:  MOV32 w0, PLAYER_ID
    mov x1, #1
    mov x2, x22
    mov w3, #1
    bl sk_mount
    mov x0, #1
    mov x1, x22
    mov w2, w24
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl sk_motion
    ldr s0, [x22, #ST_HURT]
    str s11, [x22, #ST_HURT]
    fcmp s11, s0
    b.pl 9f
    mov x0, x19
    mov w1, #GE_entity_damage
    mov x2, #1
    mov x3, #0
    mov w4, #-1
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ge_post
9:  LEAVE

; sk_mount(w0 id of a rider, x1 rider as source, x2 its record, w3 0 = it was seen riding first: no event): getting on
; and off (G mount_events). x19 LVL*
sk_mount:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x4, x1
    mov x5, x2
    mov w6, w3
    bl _veh_of                      ; x9-x12
    ldp x29, x30, [sp], #16
    ldr w9, [x5, #ST_VEH]
    orr w10, w9, w0
    cbnz w10, 1f
    ret
1:  ENTER
    mov w20, w0
    mov w21, w9
    mov x22, x4
    mov x23, x5
    mov w24, w6
    mov x25, #0
    cbz w20, 2f
    bl _ent_by_id
    mov x25, x0
2:  cmp w20, w21
    b.eq 4f
    cbz w21, 3f
    mov x0, x19
    mov w1, #GE_entity_dismount
    mov x2, x22
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x23, #ST_VPOS]
    ldr d2, [x23, #ST_VPOS+16]
    bl _ge_post
3:  cbz x25, 4f
    cbz w24, 4f
    mov x0, x19
    mov w1, #GE_entity_mount
    mov x2, x22
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x25, #EN_POS]
    ldr d2, [x25, #EN_POS+16]
    bl _ge_post
4:  cbz x25, 5f
    ldp d0, d1, [x25, #EN_POS]
    ldr d2, [x25, #EN_POS+16]
    stp d0, d1, [x23, #ST_VPOS]
    str d2, [x23, #ST_VPOS+16]
    str w20, [x23, #ST_VEH]
    b 9f
5:  cmp w20, w21                    ; gone: it stays where it was last seen
    b.eq 9f
    str wzr, [x23, #ST_VEH]
9:  LEAVE

; sk_onstate(x0 1 or EN*, d0-d2 place) -> w0 state of the block that holds it (getOnPos), or 1e-5 below it
sk_onstate:
    cmp x0, #1
    b.eq 1f
    mov x1, #0
    LF s0, 1.0e-5
    b _ent_on_pos
1:  ; the player's supporting block is not kept anywhere: the one under the box that is nearest to the middle
    ENTER
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ldr d3, sk_down
    fsub d3, d9, d3
    fcvtms w21, d3
    ldr d3, sk_half
    fsub d4, d8, d3
    fcvtms w22, d4
    fadd d4, d8, d3
    fcvtms w23, d4
    fsub d4, d10, d3
    fcvtms w24, d4
    fadd d4, d10, d3
    fcvtms w25, d4
    fcvtms w9, d8
    fcvtms w10, d10
    PK x0, w9, w21, w10
    bl _bx_get
    mov w20, w0
    BSF w20, SF_COLLIDES, 8f
    MOV64 x9, 0x7ff0000000000000
    fmov d11, x9
2:  mov w26, w24
3:  PK x0, w22, w21, w26
    bl _bx_get
    BNSF w0, SF_COLLIDES, 4f
    fmov d3, #0.5
    scvtf d0, w22
    scvtf d1, w26
    fadd d0, d0, d3
    fadd d1, d1, d3
    fsub d0, d0, d8
    fsub d1, d1, d10
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fcmp d0, d11
    b.pl 4f
    fmov d11, d0
    mov w20, w0
4:  add w26, w26, #1
    cmp w26, w25
    b.le 3b
    add w22, w22, #1
    cmp w22, w23
    b.le 2b
8:  mov w0, w20
    LEAVE
.p2align 3
sk_down: .double 1.0e-5
sk_half: .double 0.29999999

; sk_motion(x0 1 or EN*, x1 its record, w2 SB_, d0-d2 place): steps, swimming, landing and splashes (G
; entity_motion_events, vehicle_motion_events). x19 LVL*
sk_motion:
    ldp d3, d4, [x1, #ST_LAST]
    ldr d5, [x1, #ST_LAST+16]
    ldr w9, [x1, #ST_BITS]
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    b.ne 1f
    tbnz w2, #6, 9f                 ; a vehicle that stands
    eor w10, w9, w2
    tst w10, #(SB_GROUND|SB_WATER)
    b.ne 1f
    ldp s6, s7, [x1, #ST_DIST]
    fcmp s6, s7
    b.gt 1f
9:  ret
1:  ENTER
    mov x20, x0
    mov x21, x1
    mov w22, w2
    mov w23, w9
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fsub d11, d0, d3                ; how far
    fsub d12, d1, d4
    fsub d13, d2, d5
    stp d0, d1, [x21, #ST_LAST]
    str d2, [x21, #ST_LAST+16]
    and w10, w22, #(SB_GROUND|SB_WATER)
    str w10, [x21, #ST_BITS]
    tbnz w22, #6, 4f
    ; touched down after a fall
    tbz w22, #0, 3f
    tbnz w22, #1, 3f
    fcmp d12, #0.0
    b.pl 3f
    tbz w23, #0, 2f
    ldr d0, sk_1em6
    fcmp d12, d0
    b.pl 3f
2:  mov x0, x20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl sk_onstate
    mov w4, w0
    mov w1, #GE_hit_ground
    bl sk_post
3:  tbz w22, #1, 31f
    tbnz w23, #1, 31f
    mov w1, #GE_splash
    mov w4, #-1
    bl sk_post
31: tbnz w22, #4, 8f                ; Player.getMovementEmission
4:  ldr d0, sk_down
    fsub d0, d9, d0
    fcvtms w9, d8
    fcvtms w10, d0
    fcvtms w11, d10
    PK x24, w9, w10, w11
    GET x24
    mov w24, w0
    mov w1, #T_climbable
    bl _bx_tag
    mov w25, w0
    fmul d0, d11, d11
    cbz w25, 5f
    fmul d1, d12, d12
    fadd d0, d0, d1
5:  fmul d1, d13, d13
    fadd d0, d0, d1
    fsqrt d0, d0
    LF s1, 0.6
    fcvt d1, s1
    fmul d0, d0, d1
    fcvt s0, d0
    ldp s1, s2, [x21, #ST_DIST]
    fadd s14, s1, s0
    str s14, [x21, #ST_DIST]
    fcmp s14, s2
    b.le 8f
    tbz w22, #0, 6f
    mov x0, x20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl sk_onstate
    mov w24, w0
6:  BSF w24, SF_AIR, 8f
    and w9, w22, #SB_GROUND
    orr w9, w9, w25
    mov w1, #GE_step
    mov w4, w24
    cbnz w9, 7f
    tbz w22, #1, 8f
    mov w1, #GE_swim
    mov w4, #-1
7:  fcvtzs w9, s14
    add w9, w9, #1
    scvtf s0, w9
    tbz w22, #5, 71f
    cmp w1, #GE_step
    b.ne 71f
    LF s0, 0.55                     ; Warden.nextStep
    fadd s0, s14, s0
71: str s0, [x21, #ST_STEP]
    bl sk_post
8:  LEAVE
.p2align 3
sk_1em6: .double -1.0e-6
; sk_post(w1 GE_, w4 state or -1): from x20 at d8-d10
sk_post:
    mov x0, x19
    mov x2, x20
    mov x3, #0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    b _ge_post

; for _ent_each: the events of a creature, a vehicle or a lying item
sk_entity:
    ldr w9, [x0, #EN_FLAGS]
    tbnz w9, #8, 1f                 ; EF2_REMOTE
    tbnz w9, #15, 1f                ; EF2_REMOVED
    ADR x10, sk_kinds
    ldr x10, [x10]
    ldr w11, [x0, #EN_TYPE]
    ldrb w11, [x10, w11, uxtw]
    tst w11, #(EK_MOB|EK_VEHICLE|EK_ITEM)
    b.eq 1f
    tbz w11, #0, 2f
    tbnz w9, #0, 2f                 ; the dead are quiet
1:  ret
2:  ENTER STEPSZ
    mov x20, x0
    mov w21, w11
    mov w27, w9
    ldr x19, [x20, #EN_LEVEL]
    ldp d8, d9, [x20, #EN_POS]
    ldr d10, [x20, #EN_POS+16]
    ; its record of the last tick: the next one, or further on after some that are gone
    ADR x22, sk_steps
    ldr w23, [x20, #EN_ID]
    ldr x10, [x22, #SS_OLD]
    ldr w11, [x22, #SS_NOLD]
    ldr w12, [x22, #SS_AT]
    mov w14, #STEPSZ
3:  cmp w12, w11
    b.hs 4f
    umaddl x13, w12, w14, x10
    ldr w15, [x13]
    add w12, w12, #1
    cmp w15, w23
    b.ne 3b
    str w12, [x22, #SS_AT]
    mov x0, sp
    mov x1, x13
    mov x2, #STEPSZ
    bl _memcpy
    b 5f
4:  mov x0, sp
    mov x1, #STEPSZ
    bl _bzero
    str w23, [sp, #ST_ID]
    fmov s0, #1.0
    str s0, [sp, #ST_STEP]
    stp d8, d9, [sp, #ST_LAST]
    str d10, [sp, #ST_LAST+16]
    ldr w9, [x20, #EN_HURTTIME]
    str w9, [sp, #ST_HURT]
    mov w9, #SB_NEW
    str w9, [sp, #ST_BITS]
5:  ; what it is like now
    fmov d0, d8
    fmov d2, d10
    bl sk_near
    mov w26, w0
    ubfx w24, w27, #1, #1           ; SB_GROUND
    tst w27, #EF2_INWATER
    mov w9, #SB_WATER
    csel w9, w9, wzr, ne
    orr w24, w24, w9
    ldr w25, [sp, #ST_BITS]
    tbz w25, #3, 51f
    orr w9, w24, #SB_NEW
    str w9, [sp, #ST_BITS]          ; nothing changed for one that is new
51: tbnz w21, #2, 7f
    tbnz w21, #1, 6f
    ; a creature
    mov w0, w23
    mov x1, x20
    mov x2, sp
    lsr w3, w25, #3
    eor w3, w3, #1
    bl sk_mount
    ldr w9, [x20, #EN_TYPE]
    ADR x10, sk_ids
    ldr w10, [x10, #I_WARDEN]
    mov w11, #SB_WARDEN
    cmp w9, w10
    csel w9, w11, wzr, eq
    orr w2, w24, w9
    tbnz w21, #5, 54f               ; a shulker
    cbz w26, 53f                    ; it does not tick: put elsewhere, it walked nowhere
    mov x0, x20
    mov x1, sp
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl sk_motion
    mov x0, x20
    bl sk_flaps
    b 54f
53: stp d8, d9, [sp, #ST_LAST]
    str d10, [sp, #ST_LAST+16]
    str w24, [sp, #ST_BITS]
54: ; hurt: its hurt time started again
    ldr w9, [x20, #EN_HURTTIME]
    ldr w10, [sp, #ST_HURT]
    str w9, [sp, #ST_HURT]
    cbz w9, 8f
    tbnz w25, #3, 8f
    cmp w9, w10
    b.gt 55f
    b.lt 8f
    cbz w26, 8f                     ; does not run down where nothing ticks
55: mov w1, #GE_entity_damage
    mov w4, #-1
    bl sk_post
    b 8f
6:  ; a vehicle
    cbz w26, 53b
    orr w2, w24, #SB_VEHICLE
    tbz w21, #6, 62f                ; EK_CART
    fcvtms w9, d8                   ; a cart on rails is as good as on the ground
    fcvtms w10, d9
    fcvtms w11, d10
    PK x27, w9, w10, w11
    GET x27
    BISA w0, BaseRail, 61f
    GETI x27, DD
    BNISA w0, BaseRail, 611f
61: mov w9, #SB_GROUND
    orr w24, w24, w9
611: orr w2, w24, #SB_VEHICLE
62: mov x0, x20
    mov x1, sp
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl sk_motion
    b 8f
7:  ; an item: only its landing (G item_landing_event)
    ldr d0, [sp, #ST_LAST+8]
    stp d8, d9, [sp, #ST_LAST]
    str d10, [sp, #ST_LAST+16]
    and w25, w25, #SB_FALLING
    fcmp d9, d0
    b.pl 71f
    mov w25, #SB_FALLING
71: tst w24, #SB_WATER
    csel w25, w25, wzr, eq
    str w25, [sp, #ST_BITS]
    cbz w25, 8f
    tbz w24, #0, 8f
    str wzr, [sp, #ST_BITS]
    mov x0, x20
    bl sk_onstate
    mov w4, w0
    mov w1, #GE_hit_ground
    mov x20, #0
    bl sk_post
8:  ; keep it
    ldr w9, [sp, #ST_BITS]
    bic w9, w9, #SB_NEW
    str w9, [sp, #ST_BITS]
    ldp w9, w10, [x22, #SS_NNEW]
    ldr x0, [x22, #SS_NEW]
    cmp w9, w10
    b.lo 81f
    lsl w10, w10, #1
    mov w11, #64
    cmp w10, w11
    csel w10, w10, w11, hi
    str w10, [x22, #SS_CNEW]
    mov w11, #STEPSZ
    umull x1, w10, w11
    bl _realloc
    cbz x0, 9f
    str x0, [x22, #SS_NEW]
    ldr w9, [x22, #SS_NNEW]
81: add w10, w9, #1
    str w10, [x22, #SS_NNEW]
    mov w11, #STEPSZ
    umaddl x0, w9, w11, x0
    mov x1, sp
    mov x2, #STEPSZ
    bl _memcpy
9:  LEAVE

; sk_flaps(EN*): bees and bats beat the air (G flaps)
sk_flaps:
    ldr w9, [x0, #EN_TYPE]
    ADR x10, sk_ids
    ldp w11, w12, [x10, #I_BEE]
    ldr w13, [x0, #EN_AGE]
    ldr w14, [x0, #EN_FLAGS]
    cmp w9, w11
    b.ne 1f
    tbnz w14, #1, 9f
    tbz w13, #0, 2f
9:  ret
1:  cmp w9, w12
    b.ne 9b
    mov w11, #10
    udiv w12, w13, w11
    msub w12, w12, w11, w13
    cbnz w12, 9b
    ldp d0, d1, [x0, #EN_VEL]       ; hangs: BAT_RESTING is its brain's, and one that hangs does not move
    ldr d2, [x0, #EN_VEL+16]
    fabs d0, d0
    fabs d1, d1
    fabs d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcmp d0, #0.0
    b.eq 9b
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr d1, sk_down
    fsub d1, d9, d1
    fcvtms w9, d8
    fcvtms w10, d1
    fcvtms w11, d10
    PK x0, w9, w10, w11
    bl _bx_get
    BNSF w0, SF_AIR, 3f
    mov w1, #GE_flap
    mov w4, #-1
    bl sk_post
3:  ldp x29, x30, [sp], #32
    ret

; ================================================================ a creature dies
.zerofill __DATA,__bss,sk_dying,16,3       ; EN*, BE* of the catalyst that takes its experience
; _sculk_mob_died(EN*) -> w0 1 when a catalyst takes its experience, whoever killed it: before anything drops. Then
; _sculk_xp has to be called with how much (G sculk_mob_died, catalyst_takes_experience)
FN _sculk_mob_died
    ENTER
    mov x20, x0
    ldr x19, [x20, #EN_LEVEL]
    ADR x21, sk_dying
    stp xzr, xzr, [x21]
    ldp d8, d9, [x20, #EN_POS]
    ldr d10, [x20, #EN_POS+16]
    mov w1, #GE_entity_die
    mov w4, #-1
    bl sk_post
    mov x0, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _sculk_catalyst
    cbz x0, 9f
    stp x20, x0, [x21]
    mov w0, #1
9:  LEAVE
; _sculk_xp(EN*, w1 experience) -> w0 what is left to drop: all of it, or nothing when a catalyst took it
FN _sculk_xp
    ADR x9, sk_dying
    ldp x10, x11, [x9]
    stp xzr, xzr, [x9]
    cmp x10, x0
    ccmp x11, #0, #4, eq
    b.ne 1f
    mov w0, w1
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr x0, [x0, #EN_LEVEL]
    mov w2, w1
    mov x1, x11
    bl _sculk_charge
    mov w0, #0
    ldp x29, x30, [sp], #16
    ret
; _sculk_player_died(LVL*, w1 experience) -> w0 what is left to drop: the same for the local player (lan_actions/
; respawn.rs, a death is heard and a catalyst takes what would fall)
FN _sculk_player_died
    ENTER 32
    mov x19, x0
    mov w20, w1
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    cbz x9, 9f
    ldp d8, d9, [x9, #PL_POS]
    ldr d10, [x9, #PL_POS+16]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w1, #GE_entity_die
    mov x2, #1
    mov x3, #0
    mov w4, #-1
    bl _ge_post
    mov x0, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _sculk_catalyst
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    mov w2, w20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _sculk_charge
    mov w20, #0
9:  mov w0, w20
    LEAVE

; ================================================================ the player's warning level in their file
; _sculk_player_write(NW*), _sculk_player_read(const NV *root): warden_spawn_tracker
FN _sculk_player_write
    ENTER
    mov x19, x0
    ADR x20, _sculk_warn
    CSTR x1, "warden_spawn_tracker"
    bl _nbtw_begin
.macro WARNW key, at
    mov x0, x19
    CSTR x1, "\key"
    ldrsw x2, [x20, #\at]
    bl _nbtw_int
.endm
    WARNW ticks_since_last_warning, 4
    WARNW warning_level, 0
    WARNW cooldown_ticks, 8
    mov x0, x19
    bl _nbtw_end
    LEAVE
FN _sculk_player_read
    ENTER 2*NV_SIZE
    mov x19, x0
    ADR x20, _sculk_warn
    stp xzr, xzr, [x20]
    mov x0, sp
    mov x1, x19
    CSTR x2, "warden_spawn_tracker"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
.macro WARNR key, at, max
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 77f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    bic w0, w0, w0, asr #31
.if \max
    cmp w0, #\max
    mov w9, #\max
    csel w0, w0, w9, lt
.endif
    str w0, [x20, #\at]
77:
.endm
    WARNR ticks_since_last_warning, 4, 0
    WARNR warning_level, 0, 4
    WARNR cooldown_ticks, 8, 0
9:  LEAVE
