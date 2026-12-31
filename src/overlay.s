; What lies over the whole screen: the block the eyes are in, water, vignette, pumpkin, powder snow, portal, nausea and
; spyglass. Main thread only. The fire is entmodel.s's (_entm_build_fire).
;
; Rules: crates/horizon-client-render/src/screen_effects.rs (ScreenEffects) and hud_overlays.rs (camera_overlays), what
; they read: crates/horizon-client/src/game/interface/render_tick.rs, all of reference/horizon.
; The warning of a world border comes from border.s (_ov_border). Not there: the view's own wobble in a portal.
.include "macros.inc"
.include "sky.inc"
.set SUN_SIZE, SK_SIZE              ; an item stack has another SK_SIZE
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "needle.inc"

; gui.s
.set SR_X, 0                        ; u16 texels
.set SR_Y, 2
.set SR_W, 4
.set SR_H, 6
.set GU_W, 32
.set GU_H, 36
; The atlas picture again and again, and mixed in other ways: world.metal hud_fs. HL_GUI|HL_SOLID, bits 0-7 x / 8,
; 8-9 how, 10-13 log2 of its side, 14 no smoothing, 21-31 y
.set HL_GUI, 0x40000
.set HL_COVER, HL_GUI|HL_SOLID
.set CO_ALPHA, 0
.set CO_DARKEN, 0x100               ; what is below * (1 - picture * color)
.set CO_ADD, 0x200                  ; what is below + picture * color
.set CO_SHARP, 0x4000
.set ST_XBITS, 46                   ; blk.inc: 8 suffocates
.set PF_EYEWATER, 64
.set EQ_HEAD, 4                     ; item.s _item_eqslot
.set PM_SPAWN, 264                  ; play.s: i32[3]
.set FREEZE_TICKS, 140              ; motion.rs TICKS_REQUIRED_TO_FREEZE
.set TEXCAP, 128

.globl _ov_border
.zerofill __DATA,__common,_ov_border,4,2 ; f32 how near the world's border is, 0 far .. 1
.zerofill __DATA,__bss,ov_pl,8,3    ; PL*, 0 = never ticked
.zerofill __DATA,__bss,ov_last,4,2  ; UI_TICK of the last tick
.zerofill __DATA,__bss,ov_bright,4,2 ; f32 vignetteBrightness
.zerofill __DATA,__bss,ov_portal,8,3 ; f32 a tick ago, now
.zerofill __DATA,__bss,ov_hush,4,2  ; 1: the portal looks like a wormhole (wormhole.s): no swirl, until the last one is over
.zerofill __DATA,__bss,ov_nausea,8,3
.zerofill __DATA,__bss,ov_scope,4,2 ; f32 scopeScale
.zerofill __DATA,__bss,ov_when,8,3  ; f64 ticks: the last frame
.zerofill __DATA,__bss,ov_name,TEXCAP,4 ; of the last camera_overlay component
; found by name at the first tick
.zerofill __DATA,__bss,id_portal,4,2
.zerofill __DATA,__bss,id_swirl,4,2 ; tile of the portal
.zerofill __DATA,__bss,id_snow,4,2
.zerofill __DATA,__bss,id_nausea,4,2
.zerofill __DATA,__bss,id_pumpkin,4,2
.zerofill __DATA,__bss,id_scope,4,2
.zerofill __DATA,__bss,id_sound,4,2
.zerofill __DATA,__bss,id_use,4,2
.zerofill __DATA,__bss,id_stop,4,2
.zerofill __DATA,__bss,ov_using,4,2 ; 1 = a spyglass was in use at the last tick
.zerofill __DATA,__bss,ov_shown,SK_SIZE,3 ; the item that saved the player: item_activation.rs ItemActivation
.zerofill __DATA,__bss,ov_showfor,4,2      ; ticks it is still seen
.zerofill __DATA,__bss,ov_showat,8,3       ; f32[2] where it flies, -1..1
.zerofill __DATA,__bss,ov_sparks,4,2       ; ticks its particles still come
.zerofill __DATA,__bss,ty_totem,4,2        ; particle type
.zerofill __DATA,__bss,id_totem,4,2
.zerofill __DATA,__bss,id_saved,4,2        ; its sound
.set SHOW_TICKS, 40                        ; ANIMATION_LENGTH
.set SPARK_TICKS, 30                       ; totem.rs totem_event
.zerofill __DATA,__bss,op_vignette,4,2
.zerofill __DATA,__bss,op_scale,4,2
.zerofill __DATA,__bss,op_fov,4,2

.macro LDV r, s
    adrp x17, \s@PAGE
    ldr \r, [x17, \s@PAGEOFF]
.endm
.macro STV r, s
    adrp x17, \s@PAGE
    str \r, [x17, \s@PAGEOFF]
.endm
.macro UI r, f
    adrp x17, _ui@PAGE+\f
    ldr \r, [x17, _ui@PAGEOFF+\f]
.endm
.macro FK r, v                      ; a float; clobbers x16
    .section __TEXT,__literal4,4byte_literals
    .p2align 2
Lfk\@: .float \v
    .text
    adrp x16, Lfk\@@PAGE
    ldr \r, [x16, Lfk\@@PAGEOFF]
.endm
.text
.p2align 2

; ---------------------------------------------------------------- every tick

look_up:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x0, "minecraft:nether_portal"
    bl _blk_find
    STV w0, id_portal
    mov w9, #-1
    STV w9, id_swirl
    tbnz w0, #31, 1f
    bl block_rec
    ldr w0, [x0, #BK_DEFAULT]
    bl _model_particle
    STV w0, id_swirl
1:  CSTR x0, "minecraft:snow"
    bl _blk_find
    STV w0, id_snow
    CSTR x0, "minecraft:nausea"
    bl _eff_find
    STV w0, id_nausea
    CSTR x0, "minecraft:carved_pumpkin"
    bl _item_find
    STV w0, id_pumpkin
    CSTR x0, "minecraft:spyglass"
    bl _item_find
    STV w0, id_scope
    CSTR x0, "minecraft:block.portal.trigger"
    bl _snd_find
    STV w0, id_sound
    CSTR x0, "minecraft:item.spyglass.use"
    bl _snd_find
    STV w0, id_use
    CSTR x0, "minecraft:item.spyglass.stop_using"
    bl _snd_find
    STV w0, id_stop
    CSTR x0, "minecraft:totem_of_undying"
    bl _item_find
    STV w0, id_totem
    CSTR x0, "minecraft:item.totem.use"
    bl _snd_find
    STV w0, id_saved
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:totem_of_undying"
    bl _reg_find
    bl _pt_type
    STV w0, ty_totem
    CSTR x0, "vignette"
    bl _opt_find
    STV w0, op_vignette
    CSTR x0, "screenEffectScale"
    bl _opt_find
    STV w0, op_scale
    CSTR x0, "fov"
    bl _opt_find
    STV w0, op_fov
    ADR x9, _ui_over
    ADR x10, _ov_draw
    str x10, [x9]
    ADR x9, _ui_ride
    ADR x10, _veh_ride
    str x10, [x9]
    ADR x9, _ui_swirl
    ADR x10, travel
    str x10, [x9]
    ldp x29, x30, [sp], #16
    ret

; block_rec(w0 block) -> BK*
block_rec:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #16]
    add x0, x0, x9, lsl #6
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- what the needles point to
.zerofill __DATA,__bss,sun_si,SI_SIZE,4
.zerofill __DATA,__bss,sun_sk,SUN_SIZE,4
DIMKEY_FN
.section __DATA,__const
.p2align 3
dim_names: .quad 91f, 92f, 93f
.section __TEXT,__cstring,cstring_literals
91: .asciz "minecraft:overworld"
92: .asciz "minecraft:the_nether"
93: .asciz "minecraft:the_end"
.text
.p2align 2
; sun_of(const LVL*) -> s0 degrees of the sun, out of sky.s (dim_environment().sample of item_draw.rs level_state_now)
sun_of:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x9, [x0, #LVL_DAYTIME]
    ldr w10, [x0, #LVL_DIM]
    ADR x0, sun_si
    str x9, [x0, #SI_TIME]
    str w10, [x0, #SI_DIM]
    ADR x1, sun_sk
    bl _sky_eval
    ADR x9, sun_sk
    ldr s0, [x9, #SK_ANGLES]
    ldp x29, x30, [sp], #16
    ret
; name_key(w0 LVL_DIM) -> w0 its dimkey, of any other than the three 0
name_key:
    cmp w0, #3
    b.hs 1f
    ADR x9, dim_names
    ldr x0, [x9, w0, uxtw #3]
    mov x1, #0
2:  ldrb w10, [x0, x1]
    add x1, x1, #1
    cbnz w10, 2b
    sub x1, x1, #1
    b dimkey
1:  mov w0, #0
    ret
; world_of(x19 PL*): _gui_world. Ours: _save_ws and _vit_lastdeath; a server's: what play.s was told
world_of:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x20, _gui_world
    ADR x21, _lvl_main
    ADR x9, sun_of
    stp x19, x21, [x20, #NE_PL]
    str x9, [x20, #NE_SUN]
    ldr w0, [x21, #LVL_DIM]
    bl name_key
    str w0, [x20, #NE_CUR]
    ldr w9, [x21, #LVL_AUTH]
    cbz w9, 3f
    ADR x22, _save_ws
    ldr w9, [x22, #WS_HASSPAWN]
    str wzr, [x20, #NE_SPAWN]
    cbz w9, 1f
    mov w0, #0
    bl name_key
    str w0, [x20, #NE_SPAWN]
    ldp w9, w10, [x22, #WS_SPAWN]
    ldr w11, [x22, #WS_SPAWN+8]
    stp w9, w10, [x20, #NE_SPAWN+4]
    str w11, [x20, #NE_SPAWN+12]
1:  ADR x22, _vit_lastdeath
    ldr w0, [x22]
    sub w0, w0, #1                  ; none: no name either
    bl name_key
    b 4f
3:  ADR x22, _play_dims
    ldr w9, [x22]
    ldr w0, [x22, #4]               ; 0 until the server said where
    cbz w9, 31f
    str w9, [x20, #NE_CUR]
    b 32f
31: mov w0, #0                      ; a play.s that keeps no names
    bl name_key
32: str w0, [x20, #NE_SPAWN]
    ADR x9, _play_me
    add x9, x9, #PM_SPAWN
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    stp w10, w11, [x20, #NE_SPAWN+4]
    str w12, [x20, #NE_SPAWN+12]
    add x22, x22, #8
    ldr w0, [x22]
4:  str w0, [x20, #NE_DEATH]
    ldp w10, w11, [x22, #4]
    ldr w12, [x22, #12]
    stp w10, w11, [x20, #NE_DEATH+4]
    str w12, [x20, #NE_DEATH+12]
    ldp x29, x30, [sp], #16
    ret

; _ov_tick(const PL*): once a tick in a world, after UI_TICK was set
FN _ov_tick
    ENTER
    mov x19, x0
    bl world_of
    LDV x9, ov_pl
    cbnz x9, 1f
    bl look_up
1:  UI w20, UI_TICK
    LDV x9, ov_pl
    STV x19, ov_pl
    LDV w10, ov_last
    STV w20, ov_last
    add w10, w10, #1
    cmp x9, #0
    ccmp w10, w20, #0, ne
    b.eq 2f
    fmov s0, #1.0                   ; another world: ScreenEffects::default
    STV s0, ov_bright
    STV xzr, ov_portal
    STV xzr, ov_nausea
    STV wzr, ov_using
    STV wzr, ov_sparks
    bl show_end
2:  LDV w9, ov_showfor
    cbz w9, 201f
    sub w9, w9, #1
    STV w9, ov_showfor
    cbnz w9, 201f
    bl show_end
201: LDV w9, ov_sparks
    cbz w9, 202f
    sub w9, w9, #1
    STV w9, ov_sparks
    bl sparks
202: bl _ov_scoping                 ; fov.rs use_spyglass, stop_spyglass: at the feet. Quiet when it left the hand
    LDV w9, ov_using
    STV w0, ov_using
    cmp w0, w9
    b.eq 22f
    LDV w20, id_use
    cbnz w0, 21f
    LDV w20, id_stop
    bl holds_scope
    cbz w0, 22f
21: tbnz w20, #31, 22f
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    mov w1, #-1
    mov w0, w20
    bl _se_play
22: bl eye_light                    ; tick_vignette
    fmov s1, #1.0
    fsub s0, s1, s0
    movi d2, #0
    fmaxnm s0, s0, s2
    fminnm s0, s0, s1
    LDV s1, ov_bright
    fsub s0, s0, s1
    FK s2, 0.01
    fmadd s0, s0, s2, s1
    STV s0, ov_bright

    GOT x9, _wh_shown
    blr x9
    cbnz w0, 21f
    ADR x9, ov_portal
    ldp s0, s1, [x9]
    fadd s0, s0, s1
    fcmp s0, #0.0
    b.ne 22f
21: STV w0, ov_hush
22: bl in_portal                    ; tick_portal
    mov w21, w0
    ADR x22, ov_portal
    ldr s8, [x22, #4]
    str s8, [x22]
    FK s0, 0.0125
    cbnz w21, 3f
    FK s0, -0.05
    fcmp s8, #0.0
    b.gt 4f
    movi d0, #0
    b 4f
3:  fcmp s8, #0.0
    b.ne 4f
    bl _vit_random                  ; client_portal_effect
    bl _lr_float
    FK s4, 0.4
    FK s1, 0.8
    fmadd s4, s0, s4, s1
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldr s3, [x19, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    fmov s3, #0.25
    mov w1, #-1
    LDV w0, id_sound
    tbnz w0, #31, 31f
    bl _se_play
31: FK s0, 0.0125
4:  fadd s0, s8, s0
    movi d1, #0
    fmov s2, #1.0
    fmaxnm s0, s0, s1
    fminnm s0, s0, s2
    str s0, [x22, #4]

    ADR x22, ov_nausea              ; tick_spinning
    ldr s8, [x22, #4]
    str s8, [x22]
    LDV w0, id_nausea
    bl effect
    movi d2, #0
    cbz x0, 6f
    ldr w9, [x0, #EI_DUR]
    cmn w9, #1
    b.eq 5f                         ; forever
    cmp w9, #60
    b.le 51f
5:  fmov s0, #1.0                   ; in within 150 ticks
    fsub s1, s0, s8
    FK s2, 150.0
    b 52f
51: fneg s1, s8                     ; out within 20
    fmov s2, #20.0
52: fmov s0, #1.0
    fdiv s2, s0, s2
    fneg s3, s2
    fmaxnm s1, s1, s3
    fminnm s1, s1, s2
    fadd s2, s8, s1
6:  str s2, [x22, #4]
    LEAVE

; effect(w0 id) -> EI* or 0. Leaf
effect:
    ADR x9, _sv_vit
    ldr w10, [x9, #VT_NEFF]
    mov w11, #16
    cmp w10, w11
    csel w10, w11, w10, hi
    add x9, x9, #VT_EFF
1:  cbz w10, 2f
    ldr w11, [x9]
    cmp w11, w0
    b.eq 3f
    add x9, x9, #EI_SIZE
    sub w10, w10, #1
    b 1b
2:  mov x9, #0
3:  mov x0, x9
    ret

; eye_light() -> s0 how bright it is at the eyes. render_tick.rs eye_brightness, Lightmap.getBrightness
eye_light:
    ENTER
    LDV x19, ov_pl
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldr s3, [x19, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ADR x20, _lvl_main
    mov x0, x20
    bl _lvl_light
    mov w21, w0
    mov x0, x20
    bl _al_darken
    ubfx w9, w21, #4, #4
    sub w9, w9, w0
    and w10, w21, #15
    cmp w9, w10
    csel w9, w9, w10, gt
    scvtf s0, w9
    fmov s1, #15.0
    fdiv s0, s0, s1
    fmov s1, #4.0
    fmov s2, #3.0
    fmsub s1, s0, s2, s1
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s1, s1, s0
    ldr s2, [x20, #LVL_AMBIENT]
    fmadd s0, s1, s2, s0
    LEAVE

; in_portal() -> 1 when the player's box touches a block of a nether portal. Entity.checkInsideBlocks
.weak_reference _port_cool
in_portal:
    ENTER 32
    GOT x9, _port_cool              ; portal.s: ticks until a portal takes him again
    cbz x9, 1f
    ldr w9, [x9]
    cmp w9, #0
    b.gt 8f
1:
    LDV x19, ov_pl
    LDV w20, id_portal
    tbnz w20, #31, 8f
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    FK s3, 0.29999                  ; half the width, less 1e-5
    fcvt d3, s3
    fsub d4, d0, d3
    fadd d5, d0, d3
    fsub d6, d2, d3
    fadd d7, d2, d3
    fcvtms w21, d4
    fcvtms w22, d5
    fcvtms w23, d6
    fcvtms w24, d7
    ldr s3, [x19, #PL_EYE]          ; the head ends about 0.18 above the eyes
    FK s4, 0.17999
    fadd s3, s3, s4
    fcvt d3, s3
    fadd d3, d1, d3
    FK s4, 0.00001
    fcvt d4, s4
    fadd d1, d1, d4
    fcvtms w25, d1
    fcvtms w26, d3
1:  mov w27, w23
2:  mov w28, w21
3:  ADR x0, _lvl_main
    mov w1, w28
    mov w2, w25
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    cmp w9, w20
    b.eq 7f
    add w28, w28, #1
    cmp w28, w22
    b.le 3b
    add w27, w27, #1
    cmp w27, w24
    b.le 2b
    add w25, w25, #1
    cmp w25, w26
    b.le 1b
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE

; ---------------------------------------------------------------- the block the eyes are in

; ends(cstr, cstr end) -> 1 or 0
ends:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    subs x9, x21, x0
    b.lo 1f
    add x0, x19, x9
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
1:  mov w0, #0
    LEAVE

; near_plane(x0 f64 out[6]): the box round the near plane, 0.05 before the eyes. camera.rs near_plane_bounds, for the
; field of view of the options: what running and bows change of it is left out
near_plane:
    ENTER 48
    ; [sp] look f64[3]
    mov x20, x0
    LDV x19, ov_pl
    mov x0, sp
    ldr s0, [x19, #PL_PITCH]
    ldr s1, [x19, #PL_YAW]
    bl _jm_look
    LDV w1, op_fov
    mov x0, #70
    tbnz w1, #31, 1f
    UI x0, UI_OPT
    bl _opt_i
1:  scvtf s0, w0
    FK s12, 0.017453292
    fmul s0, s0, s12
    fmov s1, #0.5
    fmul s0, s0, s1
    bl _tanf
    FK s1, 0.05
    fmul s13, s0, s1                ; half its height
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    scvtf s1, w10
    scvtf s2, w11
    fmul s14, s13, s1
    fdiv s14, s14, s2               ; half its width
    ldr s0, [x19, #PL_YAW]
    fmul s0, s0, s12
    fmov s8, s0
    bl _sinf
    fabs s9, s0
    fmov s0, s8
    bl _cosf
    fabs s10, s0
    ldr s0, [x19, #PL_PITCH]
    fmul s0, s0, s12
    fmov s8, s0
    bl _sinf
    fabs s11, s0
    fmov s0, s8
    bl _cosf
    fabs s8, s0
    fmul s3, s11, s13               ; how far it reaches from its middle, x y z
    fmul s0, s10, s14
    fmadd s0, s3, s9, s0
    fmul s1, s8, s13
    fmul s2, s9, s14
    fmadd s2, s3, s10, s2
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    FK s7, 0.05
    fcvt d7, s7
    ldp d3, d4, [sp]
    ldr d5, [sp, #16]
    fmul d3, d3, d7
    fmul d4, d4, d7
    fmul d5, d5, d7
    ldp d16, d17, [x19, #PL_POS]
    ldr d18, [x19, #PL_POS+16]
    ldr s6, [x19, #PL_EYE]
    fcvt d6, s6
    fadd d17, d17, d6
    fadd d3, d3, d16
    fadd d4, d4, d17
    fadd d5, d5, d18
    fsub d16, d3, d0
    fsub d17, d4, d1
    fsub d18, d5, d2
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d16, d17, [x20]
    stp d18, d3, [x20, #16]
    stp d4, d5, [x20, #32]
    LEAVE

; blocks_view(w0 state, w1 x, w2 y, w3 z) -> 1 or 0. cushions.rs state_view_blocking
blocks_view:
    ENTER 48
    mov w19, w0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    bl _st_rec
    mov x20, x0
    ldr w9, [x20, #ST_FLAGS]
    tst w9, #SF_AIR
    b.ne 8f
    ldrb w9, [x20, #ST_RENDER]
    cmp w9, #1                      ; invisible
    b.eq 8f
    ldrh w24, [x20, #ST_BLOCK]
    mov w0, w24
    bl block_rec
    mov x25, x0
    LDV w9, id_snow
    cmp w9, w24
    b.ne 1f
    ldr w9, [x25, #BK_FIRST]
    sub w9, w19, w9
    cmp w9, #7                      ; eight layers
    cset w0, hs
    LEAVE
1:  ldr w0, [x25, #BK_NAME]
    bl _pack_str
    mov x26, x0
    CSTR x1, "_stairs"
    bl ends
    cbnz w0, 2f
    mov x0, x26
    CSTR x1, "_slab"
    bl ends
    cbz w0, 7f
    mov x0, x26
    CSTR x1, "minecraft:petrified_oak_slab"
    bl _strcmp
    cbz w0, 7f
2:  mov x0, sp
    bl near_plane
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    mov x27, x0
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    cbz x0, 8f
    cbz x27, 8f
    ldrh w9, [x20, #ST_OUTL]
    add x9, x27, x9, lsl #3
    ldp w10, w11, [x9]
    mov w12, #48
    umaddl x10, w10, w12, x0
    scvtf d16, w21
    scvtf d17, w22
    scvtf d18, w23
    ldp d20, d21, [sp]
    ldp d22, d23, [sp, #16]
    ldp d24, d25, [sp, #32]
3:  cbz w11, 8f
    sub w11, w11, #1
    ldp d0, d1, [x10]
    ldp d2, d3, [x10, #16]
    ldp d4, d5, [x10, #32]
    add x10, x10, #48
    fadd d0, d0, d16
    fadd d1, d1, d17
    fadd d2, d2, d18
    fadd d3, d3, d16
    fadd d4, d4, d17
    fadd d5, d5, d18
    fcmp d20, d3
    b.pl 3b
    fcmp d0, d23
    b.pl 3b
    fcmp d21, d4
    b.pl 3b
    fcmp d1, d24
    b.pl 3b
    fcmp d22, d5
    b.pl 3b
    fcmp d2, d25
    b.pl 3b
    mov w0, #1
    LEAVE
7:  ldrb w9, [x20, #ST_XBITS]
    ubfx w0, w9, #3, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; eye_block() -> the state that hides the view, or -1. LevelExtractor.getViewBlockingState
eye_block:
    ENTER
    LDV x19, ov_pl
    ldp d8, d9, [x19, #PL_POS]
    ldr d10, [x19, #PL_POS+16]
    ldr s0, [x19, #PL_EYE]
    fcvt d0, s0
    fadd d9, d9, d0
    FK s0, 0.48                     ; 0.6 wide * 0.8
    fcvt d11, s0
    FK s0, 0.1
    fcvt d12, s0
    mov w20, #0
1:  fmov d3, #0.5
    ubfx w9, w20, #0, #1
    ubfx w10, w20, #1, #1
    ubfx w11, w20, #2, #1
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fsub d0, d0, d3
    fsub d1, d1, d3
    fsub d2, d2, d3
    fmadd d0, d0, d11, d8
    fmadd d1, d1, d12, d9
    fmadd d2, d2, d11, d10
    fcvtms w22, d0
    fcvtms w23, d1
    fcvtms w24, d2
    ADR x0, _lvl_main
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _lvl_get
    mov w21, w0
    mov w3, w0
    mov w0, w22
    mov w1, w23
    mov w2, w24
    GOT x9, _wh_unseen
    blr x9
    cbnz w0, 3f
    mov w0, w21
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl blocks_view
    cbnz w0, 2f
3:  add w20, w20, #1
    cmp w20, #8
    b.lo 1b
    mov w21, #-1
2:  mov w0, w21
    LEAVE

; ---------------------------------------------------------------- drawing

; as8(s0) -> w0 0..255. ARGB.as8bitChannel. Leaf
as8:
    movi d1, #0
    fmaxnm s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    MOV32 w9, 0x437f0000            ; 255
    fmov s1, w9
    fmul s0, s0, s1
    fcvtms w0, s0
    ret
; whole() -> s0-s3 the screen. Leaf
whole:
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    movi d0, #0
    movi d1, #0
    scvtf s2, w10
    scvtf s3, w11
    ret
; hand() -> s0-s3 what the hands' projection makes of -1..1, half a block before the eyes. screen_effects.rs hand_scale
hand:
    ADR x9, _gui
    ldp w10, w11, [x9, #GU_W]
    scvtf s2, w10
    scvtf s3, w11
    FK s0, 1.4281480                ; 1 / (2 * 0.5 tan 35 degrees)
    fmul s4, s3, s0
    fmov s1, #0.5
    fmul s2, s2, s1
    fmul s3, s3, s1
    fsub s0, s2, s4
    fsub s1, s3, s4
    fadd s2, s2, s4
    fadd s3, s3, s4
    ret

; cover(SR*, w1 color, w2 CO_*, s0-s3 rectangle, s4-s7 u0 v0 u1 v1 in texels, beyond the picture it goes on)
cover:
    ldrh w9, [x0, #SR_W]
    cbz w9, 9f                      ; no such picture
    ldrh w10, [x0, #SR_H]
    sub w11, w9, #1
    cmp w9, w10
    b.ne 5f                         ; a resource pack's of another shape
    tst w9, w11
    b.ne 5f
    clz w11, w9
    mov w12, #31
    sub w11, w12, w11               ; log2
    ldrh w12, [x0, #SR_X]
    ldrh w13, [x0, #SR_Y]
    MOV32 w14, HL_COVER
    orr w14, w14, w12, lsr #3
    orr w14, w14, w2
    orr w14, w14, w11, lsl #10
    orr w14, w14, w13, lsl #21
    mov w0, w1
    mov w1, w14
    b _gui_quad
5:  cbnz w2, 9f                     ; only as it is
    mov w5, w1
    ADR x9, _gui
    ldp w3, w4, [x9, #GU_W]
    mov w1, #0
    mov w2, #0
    b _gui_picture
9:  ret

; full(SR*, w1 color, w2 CO_*): over the whole screen
full:
    movi d4, #0
    movi d5, #0
    ldrh w9, [x0, #SR_W]
    scvtf s6, w9
    fmov s7, s6
    mov x15, x30
    bl whole
    mov x30, x15
    b cover

; _ov_draw(): before the rest of the HUD, over the world and the hands. _ui_hud calls it, with the HUD hidden too
FN _ov_draw
    ENTER 16
    LDV x19, ov_pl
    cbz x19, 9f
    UI w20, UI_FLAGS
    UI s8, UI_PART
    ldr w21, [x19, #PL_MODE]
    cmp w21, #3                     ; a spectator goes through walls
    b.eq 3f
    bl eye_block
    tbnz w0, #31, 1f
    bl _model_particle
    tbnz w0, #31, 1f
    bl _gui_tile_of
    mov x23, x0
    bl hand
    fsub s2, s2, s0
    fsub s3, s3, s1
    ldrh w9, [x23, #SR_W]
    ldrh w10, [x23, #SR_H]
    scvtf s4, w9                    ; from right to left
    movi d5, #0
    fneg s6, s4
    scvtf s7, w10
    mov x0, x23
    MOV32 w1, 0xff191919
    bl _gui_region
1:  tbz w20, #5, 3f                 ; UF_WATER
    bl eye_light
    bl as8
    mov w9, #0x0101
    movk w9, #0x01, lsl #16
    mul w22, w0, w9
    mov w9, #0x1a000000             ; 0.1
    orr w22, w22, w9
    CSTR x0, "misc/underwater"
    bl _gui_tex
    mov x23, x0
    bl hand
    ldr s4, [x19, #PL_YAW]
    ldr s5, [x19, #PL_PITCH]
    ldrh w9, [x23, #SR_W]
    scvtf s6, w9
    fmov s16, #4.0
    fmul s7, s6, s16                ; four times
    MOV32 w9, 0x3c800000            ; 1/64
    fmov s17, w9
    fmul s6, s6, s17
    fnmul s4, s4, s6
    fmul s5, s5, s6
    fmov s6, s4
    fadd s4, s4, s7
    fadd s7, s5, s7
    mov x0, x23
    mov w1, w22
    mov w2, #CO_SHARP
    bl cover

3:  LDV w1, op_vignette             ; from here on with the HUD hidden too: render_tick.rs asks for these overlays always
    tbnz w1, #31, 4f
    UI x0, UI_OPT
    cbz x0, 4f
    bl _opt_i
    cbz x0, 4f
    LDV s9, ov_bright
    LDV s10, _ov_border
    fcmp s10, #0.0
    fmov s0, s9
    b.le 31f
    fmov s1, #1.0                   ; the border: less red is taken away
    fminnm s10, s10, s1
    fsub s0, s1, s9
    fmadd s0, s0, s10, s9
    fmsub s9, s9, s10, s9
31: bl as8
    mov w22, w0
    fmov s0, s9
    bl as8
    orr w1, w0, w22, lsl #8
    orr w1, w1, w22, lsl #16
    cbz w1, 4f
    orr w1, w1, #0xff000000
    str w1, [sp]
    CSTR x0, "misc/vignette"
    bl _gui_tex
    ldr w1, [sp]
    mov w2, #CO_DARKEN
    bl full

4:  bl _ov_scoping
    mov w24, w0
    tbnz w20, #7, 5f                ; UF_THIRD
    cbnz w24, 5f
    bl worn
5:  ADR x23, _sv_vit
    ldr w9, [x23, #VT_FROZEN]
    cmp w9, #0
    b.le 6f
    scvtf s0, w9
    mov w10, #FREEZE_TICKS
    scvtf s1, w10
    fdiv s0, s0, s1
    bl as8
    lsl w1, w0, #24
    orr w1, w1, #0xffffff
    str w1, [sp]
    CSTR x0, "misc/powder_snow_outline"
    bl _gui_tex
    ldr w1, [sp]
    mov w2, #CO_SHARP
    bl full

6:  ADR x9, ov_portal
    ldp s0, s1, [x9]
    fsub s1, s1, s0
    fmadd s0, s1, s8, s0
    fcmp s0, #0.0
    b.le 7f
    LDV w9, ov_hush
    cbnz w9, 7f
    fmov s1, #1.0
    fcmp s0, s1
    b.ge 61f
    fmul s0, s0, s0
    fmul s0, s0, s0
    FK s1, 0.8
    FK s2, 0.2
    fmadd s0, s0, s1, s2
61: bl as8
    lsl w22, w0, #24
    orr w0, w22, #0xffffff
    bl swirl
    b 8f

7:  ADR x9, ov_nausea               ; only without a portal
    ldp s0, s1, [x9]
    fsub s1, s1, s0
    fmadd s9, s1, s8, s0
    fcmp s9, #0.0
    b.le 8f
    LDV w1, op_scale
    tbnz w1, #31, 8f
    UI x0, UI_OPT
    cbz x0, 8f
    bl _opt_d
    fcvt s0, d0
    fmov s1, #1.0
    fsub s0, s1, s0
    fcmp s0, #0.0
    b.le 8f
    fmul s9, s9, s0                 ; how strong
    FK s0, 0.2
    fmul s0, s0, s9
    bl as8
    mov w22, w0
    FK s0, 0.4
    fmul s0, s0, s9
    bl as8
    orr w22, w22, w22, lsl #16
    orr w22, w22, w0, lsl #8
    orr w22, w22, #0xff000000
    CSTR x0, "misc/nausea"
    bl _gui_tex
    mov x23, x0
    bl whole
    fmov s16, #0.5
    fmov s17, #2.0
    fsub s17, s17, s9               ; from twice the screen down to once
    fmul s2, s2, s16
    fmul s3, s3, s16
    fmsub s0, s2, s17, s2
    fmsub s1, s3, s17, s3
    fmadd s2, s2, s17, s2
    fmadd s3, s3, s17, s3
    movi d4, #0
    movi d5, #0
    ldrh w9, [x23, #SR_W]
    scvtf s6, w9
    fmov s7, s6
    mov x0, x23
    mov w1, w22
    mov w2, #CO_ADD
    bl cover

8:  tbnz w20, #8, 9f                ; hud.rs draw_spyglass: only with the HUD
    mov w0, w24
    ubfx w9, w20, #7, #1
    bic w0, w0, w9
    bl spyglass
9:  LEAVE

; swirl(w0 color): Hud.extractPortalOverlay
swirl:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    LDV w0, id_swirl
    tbnz w0, #31, 9f
    bl _gui_tile_of
    ADR x9, _gui
    ldp w3, w4, [x9, #GU_W]
    mov w1, #0
    mov w2, #0
    ldr w5, [sp, #16]
    bl _gui_picture
9:  ldp x29, x30, [sp], #32
    ret
; travel(): behind the loading screen on the way through a portal: _ui_swirl
travel:
    mov w0, #-1
    b swirl

; _ov_loading(const PL*): once a frame while our own world loads around the player, after _ui_loading: the map and the
; bar of the loading screen. level_loading.rs ServerLoadView, progress, smooth. A chunk that is lit counts as done
.ifndef GU_NOW
.set GU_NOW, 48
.endif
FN _ov_loading
    ENTER
    mov x19, x0
    bl _ui_top
    cmp w0, #SC_LOADING
    b.ne 9f
    ADR x20, _ui_chunks
    ldr w9, [x20]
    ADR x10, _gui
    ldr x21, [x10, #GU_NOW]
    ADR x22, _ui+UI_PROGRESS
    cbnz w9, 1f
    mov w9, #1
    str w9, [x20]
    str wzr, [x22]
    STV x21, ld_when
1:  ldr d0, [x19, #PL_POS]
    ldr d1, [x19, #PL_POS+16]
    fcvtms w23, d0
    fcvtms w24, d1
    asr w23, w23, #4
    asr w24, w24, #4
    add x20, x20, #4
    mov w25, #-8
    mov w27, #0                     ; done of the 49 around the player
2:  mov w26, #-8
3:  add w0, w23, w25
    add w1, w24, w26
    bl _world_get_chunk
    mov w9, #0
    cbz x0, 4f
    ldr w10, [x0, #CH_STATE]
    ADR x9, ld_states
    cmp w10, #CS_LIT
    mov w11, #CS_LIT
    csel w10, w10, w11, ls
    ldrb w9, [x9, w10, uxtw]
    b.lo 4f
    add w10, w25, #3
    add w11, w26, #3
    cmp w10, #6
    ccmp w11, #6, #2, ls
    cinc w27, w27, ls
4:  strb w9, [x20], #1
    add w26, w26, #1
    cmp w26, #8
    b.le 3b
    add w25, w25, #1
    cmp w25, #8
    b.le 2b
    add w27, w27, #10               ; PREPARE_SERVER_WEIGHT
    scvtf s8, w27
    mov w9, #59
    scvtf s0, w9
    fdiv s8, s8, s0
    ; a fifth of the way every 50 ms
    LDV x9, ld_when
    MOV32 w10, 50000000
    mov w11, #40
    FK s2, 0.2
    ldr s0, [x22]
5:  add x12, x9, x10
    cmp x12, x21
    b.hi 6f
    mov x9, x12
    fsub s1, s8, s0
    fmadd s0, s1, s2, s0
    subs w11, w11, #1
    b.ne 5b
    mov x9, x21
6:  str s0, [x22]
    STV x9, ld_when
9:  LEAVE
.zerofill __DATA,__bss,ld_when,8,3
.section __TEXT,__const
ld_states: .byte 1, 5, 6, 7, 10             ; CS_* -> _ui_chunks: empty, terrain, features, initialize light, full
.text
.p2align 2

; ---------------------------------------------------------------- the totem of undying
; items/totem.rs totem_event, item_activation.rs. The picture itself is entmodel.s _entm_build_shown
.section __TEXT,__fallback,regular,pure_instructions
ov_weak:
    nop
.globl _entm_build_shown, _pt_type, _pt_tracking
.weak_definition _entm_build_shown
.weak_definition _pt_type
.weak_definition _pt_tracking
.p2align 2
_entm_build_shown:
    mov w0, #0
    ret
_pt_type:
    mov w0, #-1
    ret
_pt_tracking:
    ret
.text
.p2align 2
show_end:                           ; nothing is shown any more
    STV wzr, ov_showfor
    ADR x0, ov_shown
    b _item_clear
sparks:                             ; one tick of the particles around the player x19
    LDV w0, ty_totem
    tbnz w0, #31, 1f
    mov x1, #0
    mov w2, #-1
    mov w3, #1
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    FK s3, 0.6
    fcvt d3, s3
    ldr s4, [x19, #PL_EYE]
    FK s5, 0.18
    fadd s4, s4, s5
    fcvt d4, s4
    b _pt_tracking
1:  ret

; _ov_totem(const SK *): that stack saved the player: it turns on the screen for two seconds, with particles. NULL: a server
; said so (entity event 35): the hands are looked at for it, and it is heard here
FN _ov_totem
    ENTER
    mov x20, x0
    LDV x19, ov_pl
    cbz x19, 9f
    cbnz x20, 3f
    LDV w0, id_saved
    tbnz w0, #31, 1f
    mov w1, #-1
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    bl _se_play
1:  LDV w21, id_totem
    UI x9, UI_INV
    cbz x9, 2f
    ldr w10, [x9, #IV_SELECTED]
    cmp w10, #9
    b.hs 12f
    add x20, x9, x10, lsl #5
    ldp w11, w12, [x20]
    cmp w12, #0
    ccmp w11, w21, #0, gt
    b.eq 3f
12: add x20, x9, #40*SK_SIZE
    ldp w11, w12, [x20]
    cmp w12, #0
    ccmp w11, w21, #0, gt
    b.eq 3f
2:  bl show_end                     ; gone already: a new one
    ADR x0, ov_shown
    mov w1, w21
    mov w2, #1
    bl _item_set
    b 4f
3:  bl show_end
    ADR x0, ov_shown
    mov x1, x20
    bl _item_copy
4:  mov w9, #SHOW_TICKS
    STV w9, ov_showfor
    mov w9, #SPARK_TICKS-1
    STV w9, ov_sparks
    ADR x21, ov_showat
.irp at, 0, 4
    bl _vit_random
    bl _lr_float
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    str s0, [x21, #\at]
.endr
    bl sparks
9:  LEAVE

; _ov_totem_of(EN *): the same event for somebody else: particles and the sound
FN _ov_totem_of
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x9, x0
    LDV w0, ty_totem
    tbnz w0, #31, 1f
    mov x1, #0
    ldr w2, [x9, #EN_ID]
    mov w3, #SPARK_TICKS
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    ldp s3, s4, [x9, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    bl _pt_tracking
1:  ldr x9, [sp, #16]
    LDV w0, id_saved
    tbnz w0, #31, 2f
    mov w1, #-1
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    bl _se_play
2:  ldp x29, x30, [sp], #32
    ret

; _ov_shown(FP *, x1 EV* the hands' quads, w2 that fit there, s0 partial tick): the item behind those FP_HANDQUADS counts. Not
; with the HUD off; from outside too
FN _ov_shown
    LDV w9, ov_showfor
    cbz w9, 1f
    UI w10, UI_FLAGS
    tst w10, #UF_NOHUD
    b.ne 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str x1, [x0, #FP_HAND]
    ldr w10, [x0, #FP_HANDQUADS]
    add x1, x1, x10, lsl #7         ; 4 * EV_SIZE
    sub w2, w2, w10
    mov w11, #SHOW_TICKS
    sub w9, w11, w9
    scvtf s1, w9
    scvtf s2, w11
    fadd s0, s0, s1
    fdiv s0, s0, s2
    ADR x3, ov_shown
    ADR x9, ov_showat
    ldp s1, s2, [x9]
    bl _entm_build_shown
    ldr x9, [sp, #16]
    ldr w10, [x9, #FP_HANDQUADS]
    add w10, w10, w0
    str w10, [x9, #FP_HANDQUADS]
    ldp x29, x30, [sp], #32
1:  ret

; _ov_scoped() -> 1 while the player's own eyes look through a spyglass: the narrow view, the slow look, the particles.
; Leaf. render_tick.rs, pointer_capture.rs: camera_type.is_first_person() && scoping()
.comm _view_mode, 4, 2              ; view.s
FN _ov_scoped
    adrp x9, _view_mode@GOTPAGE
    ldr x9, [x9, _view_mode@GOTPAGEOFF]
    ldr w9, [x9]
    cbnz w9, 1f
    b _ov_scoping
1:  mov w0, #0
    ret
; _ov_scoping() -> 1 while the player uses a spyglass, however it is seen. LocalPlayer.isScoping. Leaf
FN _ov_scoping
    ADR x9, _sv_vit
    ldr w10, [x9, #VT_USETICKS]
    mov w0, #0
    cbnz w10, 1f
    ret
1:  b holds_scope
; holds_scope() -> 1: the hand of VT_USEHAND holds a spyglass, in use or not. Leaf
holds_scope:
    ADR x9, _sv_vit
    mov w0, #0
    UI x11, UI_INV
    cbz x11, 1f
    ldr w10, [x9, #VT_USEHAND]
    ldr w12, [x11, #IV_SELECTED]
    cmp w12, #9
    b.hs 1f
    cmp w10, #0
    mov w10, #40
    csel w10, w12, w10, eq
    add x11, x11, x10, lsl #5
    ldr w10, [x11, #SK_COUNT]
    cmp w10, #0
    b.le 1f
    ldr w10, [x11, #SK_ITEM]
    LDV w12, id_scope
    cmp w10, w12
    cset w0, eq
1:  ret

; spyglass(w0 1 = in use, seen by the player's own eyes): Hud.extractSpyglassOverlay and update_scope_scale
spyglass:
    ENTER
    UI w9, UI_TICK
    UI s1, UI_PART
    scvtf d0, w9
    fcvt d1, s1
    fadd d0, d0, d1
    LDV d1, ov_when
    STV d0, ov_when
    fsub d0, d0, d1
    movi d1, #0
    fmaxnm d0, d0, d1
    fmov d1, #10.0
    fminnm d0, d0, d1
    fcvt s0, d0                     ; ticks since the last frame
    fmov s8, #0.5
    cbz w0, 8f
    LDV s1, ov_scope
    fmaxnm s1, s1, s8
    fmov s2, #1.125
    fsub s2, s2, s1
    fmul s0, s0, s8
    fmadd s8, s0, s2, s1
    ADR x9, _gui
    ldp w19, w20, [x9, #GU_W]
    cmp w19, w20
    csel w9, w19, w20, lt
    scvtf s0, w9
    fmul s0, s0, s8
    fcvtms w21, s0                  ; its side
    sub w9, w19, w21
    add w9, w9, w9, lsr #31
    asr w22, w9, #1                 ; left
    sub w9, w20, w21
    add w9, w9, w9, lsr #31
    asr w23, w9, #1                 ; top
    CSTR x0, "misc/spyglass_scope"
    bl _gui_tex
    mov w1, w22
    mov w2, w23
    mov w3, w21
    mov w4, w21
    mov w5, #-1
    bl _gui_picture
    add w24, w23, w21               ; bottom
    add w25, w22, w21               ; right
    mov w0, #0
    mov w1, w24
    mov w2, w19
    sub w3, w20, w24
    bl black
    mov w0, #0
    mov w1, #0
    mov w2, w19
    mov w3, w23
    bl black
    mov w0, #0
    mov w1, w23
    mov w2, w22
    mov w3, w21
    bl black
    mov w0, w25
    mov w1, w23
    sub w2, w19, w25
    mov w3, w21
    bl black
8:  STV s8, ov_scope
    LEAVE
black:
    cmp w2, #0
    ccmp w3, #0, #4, gt
    b.le 1f
    mov w4, #0xff000000
    b _gui_fill
1:  ret

; worn(): what is worn and has a picture for the eyes, in EquipmentSlot's order. equipment_overlays
.section __TEXT,__const
wear: .byte 40, 6, 36, 1, 37, 2, 38, 3, 39, 4, 0, 0    ; IV slot, _item_eqslot
.p2align 2
.text
.p2align 2
worn:
    ENTER
    UI x19, UI_INV
    cbz x19, 9f
    ldr w9, [x19, #IV_SELECTED]
    cmp w9, #9
    b.hs 1f
    add x0, x19, x9, lsl #5
    mov w1, #8
    bl worn_one
1:  ADR x20, wear
2:  ldrb w9, [x20], #1
    cbz w9, 9f
    ldrb w1, [x20], #1
    add x0, x19, x9, lsl #5
    bl worn_one
    b 2b
9:  LEAVE

; worn_one(const SK*, w1 the slot it is in)
worn_one:
    ENTER 96
    mov x19, x0
    mov w20, w1
    ldr w9, [x19, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    ldr x9, [x19, #SK_COMP]
    ldr w10, [x19, #SK_ITEM]
    LDV w11, id_pumpkin
    cmp w10, w11
    cset w21, eq
    cbz x9, 5f
    mov x0, x19
    CSTR x1, "minecraft:equippable"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 4f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "camera_overlay"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, x19
    bl _item_eqslot
    cmp w0, w20
    b.ne 9f
    ADR x22, ov_name
    add x0, sp, #48
    mov x1, x22
    mov w2, #TEXCAP
    bl _nbtr_str
    cmp w0, #0
    b.le 9f
    mov x0, x22
    bl plain
    cbz x0, 9f
    mov x22, x0
    CSTR x1, "misc/pumpkinblur"
    bl _strcmp
    cbz w0, 6f
    mov x0, x22
    bl _gui_texd
    mov w2, #CO_SHARP
    b 7f
4:  mov x0, x19                     ; taken off the item?
    CSTR x1, "!minecraft:equippable"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 9f
5:  cbz w21, 9f                     ; items.rs: the pumpkin is the only one that has it from the start
    cmp w20, #EQ_HEAD
    b.ne 9f
6:  CSTR x0, "misc/pumpkinblur"
    bl _gui_tex
    mov w2, #CO_ALPHA
7:  mov w1, #-1
    bl full
9:  LEAVE

; plain(cstr) -> behind "minecraft:", or 0 when it is no plain name of a picture of the game: a server sent it. Leaf
plain:
    CSTR x9, "minecraft:"
    mov x10, x0
1:  ldrb w11, [x9], #1
    cbz w11, 2f
    ldrb w12, [x10], #1
    cmp w11, w12
    b.eq 1b
    mov x10, x0                     ; without a namespace
2:  mov x0, x10
    ldrb w11, [x10]
    cbz w11, 8f
3:  ldrb w11, [x10], #1
    cbz w11, 9f
    sub w12, w11, #'a'
    cmp w12, #26
    b.lo 3b
    sub w12, w11, #'0'
    cmp w12, #10
    b.lo 3b
    cmp w11, #'_'
    b.eq 3b
    cmp w11, #'/'
    b.eq 3b
8:  mov x0, #0
9:  ret
.subsections_via_symbols

; Without wormhole.s nothing is hidden
.text
.globl _wh_unseen, _wh_shown
.weak_definition _wh_unseen
.weak_definition _wh_shown
.p2align 2
_wh_unseen:
_wh_shown:
    mov w0, #0
    ret
