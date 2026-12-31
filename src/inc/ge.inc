; Game events (vibrations). GE_ numbers for _ge_post and _bx_ge in sculk.s. A caller needs this file only.
; Names and frequencies: reference/horizon/crates/horizon-client-render/src/sculk.rs EVENTS, RESONANCE,
; ignored_when_sneaking. Frequency 0: no sensor hears it.
.ifndef GE_INC
.set GE_INC, 1
.set BE_VIBFREQ, 76             ; i32 of a sensor's block entity: last_vibration_frequency, what a comparator reads
.set GEF_SNEAK, 1               ; not heard from somebody who sneaks
.macro GE_LIST op
\op resonate_1, 1, 0
\op resonate_2, 2, 0
\op resonate_3, 3, 0
\op resonate_4, 4, 0
\op resonate_5, 5, 0
\op resonate_6, 6, 0
\op resonate_7, 7, 0
\op resonate_8, 8, 0
\op resonate_9, 9, 0
\op resonate_10, 10, 0
\op resonate_11, 11, 0
\op resonate_12, 12, 0
\op resonate_13, 13, 0
\op resonate_14, 14, 0
\op resonate_15, 15, 0
\op step, 1, GEF_SNEAK
\op swim, 1, GEF_SNEAK
\op flap, 1, 0
\op projectile_land, 2, 0
\op hit_ground, 2, GEF_SNEAK
\op splash, 2, 0
\op bounce, 2, 0
\op item_interact_finish, 3, GEF_SNEAK
\op projectile_shoot, 3, GEF_SNEAK
\op instrument_play, 3, 0
\op entity_action, 4, 0
\op elytra_glide, 4, 0
\op unequip, 4, 0
\op entity_dismount, 5, 0
\op equip, 5, 0
\op entity_interact, 6, 0
\op shear, 6, 0
\op entity_mount, 6, 0
\op entity_damage, 7, 0
\op drink, 8, 0
\op eat, 8, 0
\op container_close, 9, 0
\op block_close, 9, 0
\op block_deactivate, 9, 0
\op block_detach, 9, 0
\op container_open, 10, 0
\op block_open, 10, 0
\op block_activate, 10, 0
\op block_attach, 10, 0
\op prime_fuse, 10, 0
\op note_block_play, 10, 0
\op block_change, 11, 0
\op block_destroy, 12, 0
\op fluid_pickup, 12, 0
\op block_place, 13, 0
\op fluid_place, 13, 0
\op entity_place, 14, 0
\op lightning_strike, 14, 0
\op teleport, 14, 0
\op entity_die, 15, 0
\op explode, 15, 0
\op item_interact_start, 0, GEF_SNEAK
\op jukebox_play, 0, 0
\op jukebox_stop_play, 0, 0
\op sculk_sensor_tendrils_clicking, 0, 0
\op shriek, 0, 0
.endm
; GEV xp, event, state: a block handler says what happened in the block at P. Without a state no wool can muffle it. GEV0:
; nobody did it, whoever is acting. As a call: x0-x17 and d0-d7 are gone
.macro GEV xp, ev, ws
    GEVF _bx_ge, \xp, \ev, \ws
.endm
.macro GEV0 xp, ev, ws
    GEVF _bx_ge0, \xp, \ev, \ws
.endm
.macro GEVF f, xp, ev, ws
    mov x0, \xp
.ifb \ws
    mov w2, #-1
.else
    mov w2, \ws
.endif
    mov w1, #GE_\ev
    bl \f
.endm
.set gecnt, 0
.macro GE_NUM name, freq, flags
.set GE_\name, gecnt
.set gecnt, gecnt+1
.endm
GE_LIST GE_NUM
.set NGE, gecnt
.endif
