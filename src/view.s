; Third person: F5, where the camera stands, and the player's own body.
;
;   _view_mode    u32 0 through the player's eyes, 1 from behind, 2 from the front
;   _view_pl      PL: a copy of the player that looks as the camera does. For what is turned towards the camera
;   _view_init()                                 after the pack is open
;   _view_cycle(), _view_set(w0 mode)            F5; the crosshair and what is worn over the eyes follow (UF_THIRD)
;   _view_camera(FP*, const PL*, s0 partial tick, s1 field of view in radians, s2 width / height)
;       -> s0 the field of view to draw with, w0 PL_FLAGS with the camera's own PF_EYEWATER
;       FP_CAMX..Z hold the player's eyes and get the camera's place
;   _view_tick(const PL*)                        once a tick, after the player and the hands
;   _view_body(s0 partial tick) -> EN* or 0      the player's own body, when the camera sees it
;   _view_stick(w0 0 an arrow, 1 a bee stinger)  one more is stuck in the own body; they fall out by themselves
;   _view_unstick()                              none: a new life, another world
;   _view_stuck, _view_shoulders                 how many of each, on a server what it says; the parrots carried
;
; Ported from reference/horizon: crates/horizon-client-render/src/camera.rs (set_rotation, near_plane, max_zoom,
; align_with_entity_distance), crates/horizon-client/src/game/interface/perspective.rs (camera_view, tick_player_model,
; player_model_shown), crates/horizon-client/src/mobs/world.rs (visual_shape) and riders.rs (solve_body_rot),
; crates/horizon-core/src/geometry/shape.rs (clip_boxes).
; The body is an EN of our own that is in no level: nothing finds it, hits it or saves it. docs/PARITY-view.md
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"

.set PL_POSE, 140               ; u8, player.s: 0 standing, 1 gliding, 3 swimming or crawling, 4 spinning, 5 crouching
.set GLIDE_BIT, 27              ; of PL_FLAGS, player.s
.set FULLFROZEN, 140            ; vitals.s

; HS of _sv_hand, entmodel.s
.set HS_SWHAND, 24
.set HS_SWON, 28
.set HS_SWOLD, 32
.set HS_SWANIM, 36
.set HS_SWKIND, 156
.set HS_USEDUR, 64
.set HS_FLAGS, 72
.set HS_UUID, 160
; what entmodel.s reads of a player
.set ED_LAYERS, EN_DATA0        ; u32 hidden PlayerModelPart bits, what hangs on the body
.set ED_FLAP, EN_DATA0+4        ; f32 degrees
.set ED_SWIM, EN_DATA0+16       ; f32
.set ED_SWOLD, EN_DATA0+24      ; f32[2]
.set ED_USE, EN_DATA0+32        ; i32
.set ED_BITS, EN_DATA0+36
.set DF_RIDING, 0
.set DF_LEFTY, 1
.set DF_USING, 2
.set DF_USEOFF, 3
.set DF_SHAKING, 5
.set DF_SPECTATOR, 6
.set DF_SWIMPOSE, 13
.set DF_GLIDE, 15
.set DF_OWNSWING, 18
.set DF_SWOTHER, 19
.set DF_SLEEP, 20
.set DF_SWINGS, 23
.set DF_STAB, 29
.set DF_SPIN, 28

.set VR_ID, 0                   ; _veh_ride, vehicle.s
.set VC_BOAT, 1
.set PM_ID, 0                   ; _play_me, play.s
.set PM_VEHICLE, 124
.set OFFHAND, 40                ; slots of _sv_inv
.set FEET, 36
.set MAX_BLOCKS, 4096
.set BODY_SIZE, 2048            ; entity.s keeps its own words behind EN_SIZE and may look at them
.set OWN_ID, 0x7FFFFF00         ; no entity gets this far

.globl _view_mode, _view_pl, _view_stuck, _view_shoulders
; what is stuck in the own body: i32 arrows, stingers, the ticks until the next one of each falls out. u32
; _view_shoulders: the parrots on the shoulders, bits 0-2 the left one, 3-5 the right one: 0 none, or its variant and one
.zerofill __DATA,__common,_view_stuck,16,3
.zerofill __DATA,__common,_view_shoulders,4,2
.zerofill __DATA,__common,_view_mode,4,2
.zerofill __DATA,__common,_view_pl,PL_SIZE,4

.zerofill __DATA,__bss,vw_kind,MAX_BLOCKS,4     ; u8 VK_* by block
.set VK_COLL, 0                 ; its collision boxes
.set VK_EMPTY, 1
.set VK_FULL, 2
.set VK_OUTL, 3                 ; its outline
.zerofill __DATA,__bss,vw_boxes,BOX_MAX*48,4
.zerofill __DATA,__bss,vw_body,BODY_SIZE,4
.zerofill __DATA,__bss,vw,64,4
.set VW_YAW, 0                  ; f32[2] yaw and pitch when last awake, the pitch 0 from lying down on
.set VW_WALKO, 8                ; f32[2] walked distance a tick ago and now
.set VW_READY, 16               ; u32
.set VW_EFF, 20                 ; i32[2] invisibility, glowing
.set VW_FAR, 28                 ; i32[4] entity types seen from further away: ghast, happy_ghast (8), ender_dragon, giant (16)
.set VW_PL, 48                  ; PL* of the last tick

.section __TEXT,__const
.p2align 3
Lmilli: .double 0.001
Leps:   .double 1.0e-7
Lmoved: .double 0.0025000002
L180:   .double 180.0
Lnear:  .float 0.05             ; Projection zNear
Lrad:   .float 0.017453292
Ldeg:   .float 57.29578
; whose visual shape is no collision shape: VK_*, class
Lclasses:
.macro VCLASS k, name
    .byte \k
    .asciz "\name"
.endm
    VCLASS VK_EMPTY, "TransparentBlock"
    VCLASS VK_EMPTY, "StainedGlassBlock"
    VCLASS VK_EMPTY, "TintedGlassBlock"
    VCLASS VK_EMPTY, "WaterloggedTransparentBlock"
    VCLASS VK_EMPTY, "WeatheringCopperGrateBlock"
    VCLASS VK_EMPTY, "IronBarsBlock"
    VCLASS VK_EMPTY, "WeatheringCopperBarsBlock"
    VCLASS VK_EMPTY, "StainedGlassPaneBlock"
    VCLASS VK_EMPTY, "PowderSnowBlock"
    VCLASS VK_FULL, "SoulSandBlock"
    VCLASS VK_FULL, "MudBlock"
    VCLASS VK_OUTL, "FenceBlock"
    VCLASS VK_OUTL, "SnowLayerBlock"
    .byte 255
Lparts:                         ; Options.modelPart_* by PlayerModelPart bit
    .asciz "modelPart_cape"
    .asciz "modelPart_jacket"
    .asciz "modelPart_left_sleeve"
    .asciz "modelPart_right_sleeve"
    .asciz "modelPart_left_pants_leg"
    .asciz "modelPart_right_pants_leg"
    .asciz "modelPart_hat"
    .byte 0
.comm _wh_in, 4, 2                      ; whcross.s: u32 1 within a wormhole's throat
.text
.p2align 2

.macro LDS r, label
    adrp x9, \label@PAGE
    ldr \r, [x9, \label@PAGEOFF]
.endm

; r = a f32 constant. Clobbers x17
.macro FK r, v
    .section __TEXT,__literal4,4byte_literals
    .p2align 2
lfk\@: .float \v
    .text
    adrp x17, lfk\@@PAGE
    ldr \r, [x17, lfk\@@PAGEOFF]
.endm

; _view_init()
FN _view_init
    ENTER 16
    ADR x19, vw
    CSTR x0, "minecraft:invisibility"
    bl _eff_find
    str w0, [x19, #VW_EFF]
    CSTR x0, "minecraft:glowing"
    bl _eff_find
    str w0, [x19, #VW_EFF+4]
.macro FARTYPE i, name
    CSTR x0, "\name"
    bl _ent_find
    str w0, [x19, #VW_FAR+4*\i]
.endm
    FARTYPE 0, "minecraft:ghast"
    FARTYPE 1, "minecraft:happy_ghast"
    FARTYPE 2, "minecraft:ender_dragon"
    FARTYPE 3, "minecraft:giant"
    CSTR x0, "minecraft:player"
    bl _ent_find
    ADR x20, vw_body
    str w0, [x20, #EN_TYPE]
    tbnz w0, #31, 9f
    fmov s0, #20.0
    str s0, [x20, #EN_MAXHP]
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    mov x21, x0
    ldr x22, [sp]
    lsr x22, x22, #6                ; BK_SIZE
    mov w9, #MAX_BLOCKS
    cmp w22, w9
    csel w22, w22, w9, lo
    ADR x23, vw_kind
1:  cbz w22, 5f
    ldr w0, [x21, #BK_CLASS]
    bl _pack_str
    mov x24, x0
    ADR x25, Lclasses
2:  ldrb w26, [x25], #1
    cmp w26, #255
    b.eq 4f
    mov x0, x24
    mov x1, x25
    bl _strcmp
    cbz w0, 3f
    mov x0, x25
    bl _strlen
    add x25, x25, x0
    add x25, x25, #1
    b 2b
3:  strb w26, [x23]
4:  add x23, x23, #1
    add x21, x21, #BK_SIZE
    sub w22, w22, #1
    b 1b
5:  mov w9, #1
    str w9, [x19, #VW_READY]
9:  LEAVE

; _view_cycle(): key.togglePerspective. _view_set(w0 mode). Leaves
FN _view_cycle
    ADR x9, _view_mode
    ldr w9, [x9]
    add w0, w9, #1
    cmp w0, #3
    csel w0, w0, wzr, lo
FN _view_set
    ADR x9, _view_mode
    str w0, [x9]
    ADR x9, _ui
    ldr w10, [x9, #UI_FLAGS]
    bic w11, w10, #UF_THIRD
    orr w12, w10, #UF_THIRD
    cmp w0, #0
    csel w10, w11, w12, eq
    str w10, [x9, #UI_FLAGS]
    ret

; ---------------------------------------------------------------- the camera

; Lcell(ctx, w1 x, w2 y, w3 z): _ray_traverse's function. 1 when the block there is in the way; CX_HIT is where
.set CX_FROM, 0                 ; f64[3]
.set CX_TO, 24
.set CX_NUDGED, 48
.set CX_HIT, 72                 ; f64 its distance from CX_FROM, squared
.set CX_LONG, 80                ; f64 length of the ray, squared
.set CX_SIZE, 96
Lcell:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _world_get_block
    cbz w0, 8f
    mov w23, w0
    bl _st_rec
    cbz x0, 8f
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, vw_kind
    mov w11, #VK_COLL
    cmp w9, #MAX_BLOCKS
    b.hs 1f
    ldrb w11, [x10, w9, uxtw]
1:  cmp w11, #VK_EMPTY
    b.eq 8f
    ADR x24, vw_boxes
    cmp w11, #VK_FULL
    b.ne 2f
    scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    fmov d3, #1.0
    fadd d4, d0, d3
    fadd d5, d1, d3
    fadd d6, d2, d3
    stp d0, d1, [x24]
    stp d2, d4, [x24, #16]
    stp d5, d6, [x24, #32]
    mov w0, #1
    b 3f
2:  mov x0, x24
    mov w1, w23
    mov w2, w20
    mov w3, w21
    mov w4, w22
    cmp w11, #VK_OUTL
    b.eq 21f
    bl _block_boxes
    b 3f
21: bl _block_outline
3:  cbz w0, 8f
    mov w25, w0
    LDS d0, Leps
    ldr d1, [x19, #CX_LONG]
    fcmp d1, d0
    b.mi 8f
    ; the ray begins in one of the boxes
    ldp d0, d1, [x19, #CX_NUDGED]
    ldr d2, [x19, #CX_NUDGED+16]
    mov x9, x24
    mov w10, w25
4:  ldp d3, d4, [x9]
    ldp d5, d6, [x9, #16]
    ldp d7, d16, [x9, #32]
    fcmp d0, d3
    b.lt 5f
    fcmp d1, d4
    b.lt 5f
    fcmp d2, d5
    b.lt 5f
    fcmp d0, d6
    b.ge 5f
    fcmp d1, d7
    b.ge 5f
    fcmp d2, d16
    b.ge 5f
    add x0, x19, #CX_NUDGED
    bl Lfar
    str d0, [x19, #CX_HIT]
    b 7f
5:  add x9, x9, #48
    subs w10, w10, #1
    b.ne 4b
    ; or the nearest one it meets
    mov w26, #0
6:  mov x0, x24
    add x1, x19, #CX_FROM
    add x2, x19, #CX_TO
    mov x3, sp
    bl _aabb_clip
    tbnz w0, #31, 62f
    mov x0, sp
    bl Lfar
    cbz w26, 61f
    ldr d1, [x19, #CX_HIT]
    fcmp d0, d1
    b.pl 62f
61: str d0, [x19, #CX_HIT]
    mov w26, #1
62: add x24, x24, #48
    subs w25, w25, #1
    b.ne 6b
    cbz w26, 8f
7:  mov x0, #1
    LEAVE
8:  mov x0, #0
    LEAVE

; Lfar(x0 f64[3]; x19 CX*) -> d0 its distance from CX_FROM, squared. Leaf, clobbers d1-d6
Lfar:
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ldp d3, d4, [x19, #CX_FROM]
    ldr d5, [x19, #CX_FROM+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; Ldistance(x0 EN* or 0) -> s0 its camera_distance attribute, 4 for nobody (core.json attrs). Leaf
Ldistance:
    fmov s0, #4.0
    cbz x0, 9f
    ldr w9, [x0, #EN_TYPE]
    ADR x10, vw
    ldp w11, w12, [x10, #VW_FAR]
    ldp w13, w14, [x10, #VW_FAR+8]
    fmov s1, #8.0
    fmov s2, #16.0
    cmp w9, w11
    ccmp w9, w12, #4, ne
    fcsel s0, s1, s0, eq
    cmp w9, w13
    ccmp w9, w14, #4, ne
    fcsel s0, s2, s0, eq
9:  ret

; Lmount() -> x0 EN* the player sits on, or 0
Lmount:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _rm_active
    ldr w9, [x9]
    cbz w9, 1f
    ADR x9, _play_me
    ldr w0, [x9, #PM_VEHICLE]
    tbnz w0, #31, 8f
    b 2f
1:  ADR x9, _veh_ride
    ldr w0, [x9, #VR_ID]
    cbz w0, 8f
2:  bl _ent_by_id
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #16
    ret

; Lsincos(s0 degrees) -> d0 sine, d1 cosine
Lsincos:
    fcvt d0, s0
    LDS d1, L180
    fdiv d0, d0, d1
    b ___sincospi_stret

.set VC_CTX, 0                  ; locals: CX
.set VC_EYE, CX_SIZE            ; f64[3]
.set VC_FWD, VC_EYE+24          ; f32[3] forwards
.set VC_LOCALS, VC_FWD+24

FN _view_camera
    ENTER VC_LOCALS
    mov x19, x0
    mov x20, x1
    fmov s8, s0
    fmov s9, s1
    fmov s10, s2
    ADR x21, _view_pl
    mov x0, x21
    mov x2, #PL_SIZE
    bl _memcpy
    ldr s0, [x20, #PL_YAW]
    fmov s1, s8
    bl _veh_look                    ; what a boat turns the view by comes bit by bit
    fmov s11, s0
    ldr s12, [x20, #PL_PITCH]
    ldp d0, d1, [x19, #FP_CAMX]
    ldr d2, [x19, #FP_CAMZ]
    ADR x22, vw
    ADR x9, _bg_sleeping
    ldr w23, [x9]
    ADR x9, _view_mode
    ldr w24, [x9]
    ADR x9, _wh_in                  ; in a wormhole's throat there is no place behind him to look from (whcross.s)
    ldr w9, [x9]
    cmp w9, #0
    csel w24, w24, wzr, eq
    cbnz w23, 1f
    stp s11, s12, [x22, #VW_YAW]
    b 2f
1:  str wzr, [x22, #VW_YAW+4]       ; lying down levels the look: game.rs lie_in_bed
    cbnz w24, 11f
    movi d12, #0                    ; in bed the eyes look along it: blkgame.s has turned and lifted them
    b 8f
11: ldp s11, s12, [x22, #VW_YAW]    ; seen from outside the camera stays where it was turned to
    FK s3, 0.15
    fcvt d3, s3
    fsub d1, d1, d3
2:  cbz w24, 8f
    cmp w24, #2
    b.ne 3f
    MOV32 w9, 0x43340000            ; 180
    fmov s3, w9
    fadd s11, s11, s3
    fneg s12, s12
3:  stp d0, d1, [sp, #VC_EYE]
    str d2, [sp, #VC_EYE+16]
    ; how far: the longer of the player's and the mount's distance, or the watched entity's own
    ADR x9, _gm_cam
    ldr w0, [x9]
    cbz w0, 31f
    bl _ent_by_id
    bl Ldistance
    b 32f
31: bl Lmount
    bl Ldistance
    fmov s1, #4.0
    fmaxnm s0, s0, s1
32: fmov s13, s0
    ; set_rotation: forwards
    fmov s0, s12
    bl Lsincos
    fmov d14, d0
    fmov d15, d1
    fmov s0, s11
    bl Lsincos
    fnmul d0, d0, d15
    fneg d2, d14
    fmul d1, d1, d15
    fcvt s0, d0
    fcvt s2, d2
    fcvt s1, d1
    stp s0, s2, [sp, #VC_FWD]
    str s1, [sp, #VC_FWD+8]
    ; half the side of the cube of rays: the corner of the near plane, at the larger of the field of view and its option
    CSTR x0, "fov"
    bl _cl_opt_i
    scvtf s0, w0
    LDS s1, Lrad
    fmul s0, s0, s1
    fmaxnm s0, s0, s9
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    bl _tan
    LDS s1, Lnear
    fcvt d1, s1
    fmul d0, d0, d1                 ; height
    fcvt d2, s10
    fmul d2, d0, d2                 ; width
    fmul d1, d1, d1
    fmadd d1, d0, d0, d1
    fmadd d1, d2, d2, d1
    fsqrt d1, d1
    fcvt s14, d1
    FK s1, 0.1
    fmaxnm s14, s14, s1
    ; max_zoom
    mov w25, #0
4:  ldp d0, d1, [sp, #VC_EYE]
    ldr d2, [sp, #VC_EYE+16]
    fcvt d3, s14
    fneg d4, d3
    tst w25, #1
    fcsel d5, d3, d4, ne
    fadd d0, d0, d5
    tst w25, #2
    fcsel d5, d3, d4, ne
    fadd d1, d1, d5
    tst w25, #4
    fcsel d5, d3, d4, ne
    fadd d2, d2, d5
    stp d0, d1, [sp, #CX_FROM]
    str d2, [sp, #CX_FROM+16]
    fneg s6, s13
    fcvt d6, s6
    ldp s3, s4, [sp, #VC_FWD]
    ldr s5, [sp, #VC_FWD+8]
    fcvt d3, s3
    fcvt d4, s4
    fcvt d5, s5
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fadd d3, d0, d3
    fadd d4, d1, d4
    fadd d5, d2, d5
    stp d3, d4, [sp, #CX_TO]
    str d5, [sp, #CX_TO+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d6, d3, d3
    fmadd d6, d4, d4, d6
    fmadd d6, d5, d5, d6
    str d6, [sp, #CX_LONG]
    LDS d6, Lmilli
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [sp, #CX_NUDGED]
    str d2, [sp, #CX_NUDGED+16]
    add x0, sp, #CX_FROM
    add x1, sp, #CX_TO
    adrp x2, Lcell@PAGE
    add x2, x2, Lcell@PAGEOFF
    mov x3, sp
    bl _ray_traverse
    cbz x0, 5f
    ldr d0, [sp, #CX_HIT]
    fcvt s0, d0
    fmul s1, s13, s13
    fcmp s0, s1
    b.pl 5f
    fcvt d0, s0
    fsqrt d0, d0
    fcvt s13, d0
5:  add w25, w25, #1
    cmp w25, #8
    b.lo 4b
    ; move_by(-distance)
    fneg s6, s13
    ldp s3, s4, [sp, #VC_FWD]
    ldr s5, [sp, #VC_FWD+8]
    fmul s3, s3, s6
    fmul s4, s4, s6
    fmul s5, s5, s6
    fcvt d3, s3
    fcvt d4, s4
    fcvt d5, s5
    ldp d0, d1, [sp, #VC_EYE]
    ldr d2, [sp, #VC_EYE+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    add x9, x19, #FP_CAMX
    stp d0, d1, [x9]
    str d2, [x19, #FP_CAMZ]
    ; the water is what the camera is in, not the player: fog, and the narrower view
    ldr w26, [x20, #PL_FLAGS]
    fmov d14, d1
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov w25, w2
    ADR x0, _lvl_main
    bl _ent_fluid_at
    scvtf d1, w25
    fcvt d0, s0
    fadd d1, d1, d0
    cmp w0, #1
    cset w9, eq
    fcmp d14, d1
    csel w9, w9, wzr, mi
    ubfx w10, w26, #6, #1           ; PF_EYEWATER
    bfi w26, w9, #6, #1
    str w26, [x21, #PL_FLAGS]
    cmp w9, w10
    b.eq 8f
    FK s0, 0.85714287               ; 60 / 70, main.s Lframe
    fmul s1, s9, s0
    fdiv s2, s9, s0
    cmp w9, #0
    fcsel s9, s1, s2, ne
8:  stp s11, s12, [x21, #PL_YAW]
    ldr w0, [x21, #PL_FLAGS]
    fmov s0, s9
    LEAVE

; ---------------------------------------------------------------- the player's own body

; Lwrap(s0 degrees) -> s0 in -180..180: living.rs wrap. Leaf, clobbers s1-s3
Lwrap:
    MOV32 w9, 0x43B40000            ; 360
    fmov s1, w9
    fdiv s2, s0, s1
    frintz s2, s2
    fmsub s0, s2, s1, s0
    MOV32 w9, 0x43340000            ; 180
    fmov s2, w9
    fneg s3, s2
    fcmp s0, s2
    b.lt 1f
    fsub s0, s0, s1
1:  fcmp s0, s3
    b.ge 2f
    fadd s0, s0, s1
2:  ret

FN _view_stick
    ADR x9, _view_stuck
    ldr w10, [x9, w0, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w0, uxtw #2]
    ret
FN _view_unstick
    ADR x9, _view_stuck
    stp xzr, xzr, [x9]
    ret

; _view_turn(s0 degrees): he has been turned with all that is around him (whcross.s). Leaf
FN _view_turn
    ADR x9, vw
    ldr s1, [x9, #VW_YAW]
    fadd s1, s1, s0
    str s1, [x9, #VW_YAW]
    ADR x9, vw_body
.irp o, EN_YAW, EN_HEADYAW, EN_BODYYAW, EN_PYAW, EN_PHEADYAW, EN_PBODYYAW
    ldr s1, [x9, #\o]
    fadd s1, s1, s0
    str s1, [x9, #\o]
.endr
    ret

FN _view_tick
    ENTER
    mov x19, x0
    ; LivingEntity.tick: what is stuck in the body falls out in time (stuck.rs decay). On a server the server counts
    ADR x9, _rm_active
    ldr w9, [x9]
    cbnz w9, 03f
    ADR x9, _view_stuck
    mov w10, #2
01: ldr w11, [x9]
    cmp w11, #0
    b.le 02f
    ldr w12, [x9, #8]
    mov w13, #30
    sub w13, w13, w11
    mov w14, #20
    mul w13, w13, w14
    cmp w12, #0
    csel w12, w12, w13, gt
    sub w12, w12, #1
    str w12, [x9, #8]
    cmp w12, #0
    b.gt 02f
    sub w11, w11, #1
    str w11, [x9]
02: add x9, x9, #4
    subs w10, w10, #1
    b.ne 01b
03:
    ADR x20, vw_body
    ADR x21, vw
    str x19, [x21, #VW_PL]
    ; where it looks
    ldp s8, s9, [x19, #PL_YAW]
    ADR x9, _bg_sleeping
    ldr w9, [x9]
    cbz w9, 1f
    str wzr, [x21, #VW_YAW+4]
    ldp s8, s9, [x21, #VW_YAW]
1:  ldr s0, [x20, #EN_YAW]
    str s0, [x20, #EN_PYAW]
    ldp s0, s1, [x20, #EN_HEADYAW]  ; and the body's
    stp s0, s1, [x20, #EN_PHEADYAW]
    str s8, [x20, #EN_YAW]
    str s8, [x20, #EN_HEADYAW]
    fmov s10, s1                    ; the body
    ; how far it went
    ldr d11, [x19, #PL_POS]
    ldr d12, [x19, #PL_POS+16]
    ldr d0, [x19, #PL_PREV]
    ldr d1, [x19, #PL_PREV+16]
    fsub d11, d11, d0
    fsub d12, d12, d1
    fmul d13, d11, d11
    fmul d0, d12, d12
    fadd d13, d13, d0
    ADR x9, _sv_hand
    ldr w22, [x9, #HS_SWON]
    bl Lmount
    mov x23, x0
    cbz x0, 2f
    ADR x9, _veh_kind               ; u32 by entity type
    ldr w10, [x23, #EN_TYPE]
    ldr w9, [x9, w10, uxtw #2]
    and w9, w9, #255                ; VK_CLASS
    cmp w9, #VC_BOAT
    b.ne 2f
    ldr s10, [x23, #EN_YAW]         ; AbstractBoat.clampRotation
    b 5f
2:  fmov s14, s10                   ; where the body wants to turn
    LDS d0, Lmoved
    fcmp d13, d0
    b.le 3f
    fmov d0, d12
    fmov d1, d11
    bl _atan2
    fcvt s0, d0
    LDS s1, Ldeg
    fmul s0, s0, s1
    MOV32 w9, 0x42B40000            ; 90
    fmov s1, w9
    fsub s14, s0, s1
    fmov s0, s8
    bl Lwrap
    fabd s0, s0, s14
    MOV32 w9, 0x42BE0000            ; 95
    fmov s1, w9
    MOV32 w9, 0x43848000            ; 265
    fmov s2, w9
    fcmp s0, s1
    b.le 3f
    fcmp s0, s2
    b.pl 3f
    MOV32 w9, 0x43340000
    fmov s1, w9
    fsub s14, s14, s1               ; it walks backwards
3:  cmp w22, #0
    fcsel s14, s8, s14, ne
    fsub s0, s14, s10
    bl Lwrap
    FK s1, 0.3
    fmul s0, s0, s1
    fadd s10, s10, s0
    fsub s0, s8, s10
    bl Lwrap
    fabs s1, s0
    MOV32 w9, 0x42480000            ; 50
    fmov s2, w9
    fcmp s1, s2
    b.le 5f
    fneg s3, s2
    fcmp s0, #0.0
    fcsel s2, s3, s2, mi
    fsub s0, s0, s2
    fadd s10, s10, s0
5:  str s10, [x20, #EN_BODYYAW]
    ; the walk
    ldr s0, [x21, #VW_WALKO+4]
    cbz x23, 6f
    str xzr, [x20, #EN_LIMB]
    str wzr, [x20, #EN_LIMBPSPD]
    stp s0, s0, [x21, #VW_WALKO]
    b 7f
6:  fsqrt d1, d13
    fcvt s1, d1
    FK s2, 0.6
    fmul s2, s1, s2
    fadd s2, s0, s2
    stp s0, s2, [x21, #VW_WALKO]
    ldr s2, [x20, #EN_LIMBSPD]
    str s2, [x20, #EN_LIMBPSPD]
    fmov s3, #4.0
    fmul s1, s1, s3
    fmov s3, #1.0
    fminnm s1, s1, s3
    fsub s1, s1, s2
    FK s3, 0.4
    fmul s1, s1, s3
    fadd s2, s2, s1
    ldr s0, [x20, #EN_LIMB]
    fadd s0, s0, s2
    stp s0, s2, [x20, #EN_LIMB]
7:  ; Mob::tick_avatar_pose: how far it lies in the water
    bl Lswimming
    ldr s0, [x20, #ED_SWIM]
    FK s1, 0.09
    fadd s2, s0, s1
    fsub s3, s0, s1
    fmov s4, #1.0
    movi d5, #0
    fminnm s2, s2, s4
    fmaxnm s3, s3, s5
    cmp w0, #0
    fcsel s0, s2, s3, ne
    str s0, [x20, #ED_SWIM]
    ldr w9, [x20, #EN_AGE]
    add w9, w9, #1
    str w9, [x20, #EN_AGE]
    ldp d0, d1, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    stp d0, d1, [x20, #EN_VEL]
    str d2, [x20, #EN_VEL+16]
    LEAVE

; Lswimming(x19 PL*) -> w0 LivingEntity.isVisuallySwimming: also the gliding pose without a glide. Leaf
Lswimming:
    ldrb w9, [x19, #PL_POSE]
    ldr w10, [x19, #PL_FLAGS]
    ubfx w10, w10, #GLIDE_BIT, #1
    cmp w9, #1
    ccmp w10, #0, #0, eq
    ccmp w9, #3, #4, ne
    cset w0, eq
    ret

; _view_body: also asleep it is seen, but not dead, nor while the player watches somebody else
FN _view_body
    ENTER
    fmov s8, s0
    ADR x20, vw_body
    ADR x21, vw
    ldr w9, [x21, #VW_READY]
    cbz w9, 8f
    ADR x9, _view_mode
    ldr w9, [x9]
    ADR x10, _wh_in
    ldr w10, [x10]
    cmp w10, #0
    csel w9, w9, wzr, eq
    ADR x10, _bg_sleeping
    ldr w22, [x10]
    orr w9, w9, w22
    cbz w9, 8f
    ADR x9, _sv_dead
    ldr w9, [x9]
    ADR x10, _gm_cam
    ldr w10, [x10]
    orr w9, w9, w10
    cbnz w9, 8f
    ldr x19, [x21, #VW_PL]
    cbz x19, 8f
    ldp x9, x10, [x19, #PL_POS]
    ldr x11, [x19, #PL_POS+16]
    stp x9, x10, [x20, #EN_POS]
    str x11, [x20, #EN_POS+16]
    ldp x9, x10, [x19, #PL_PREV]
    ldr x11, [x19, #PL_PREV+16]
    add x12, x20, #EN_PREV
    stp x9, x10, [x12]
    str x11, [x12, #16]
    ADR x9, _lvl_main
    str x9, [x20, #EN_LEVEL]
    ADR x23, _sv_hand
    ldp x9, x10, [x23, #HS_UUID]
    stp x9, x10, [x20, #EN_UUID]
    MOV32 w9, OWN_ID
    ADR x10, _rm_active
    ldr w10, [x10]
    cbz w10, 1f
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
1:  str w9, [x20, #EN_ID]
    ; Entity.turn moves the old pitch with the new one: it does not lag behind the mouse
    ldr s0, [x19, #PL_PITCH]
    cbz w22, 2f
    ldr s0, [x21, #VW_YAW+4]
2:  str s0, [x20, #EN_PITCH]
    str s0, [x20, #EN_PPITCH]
    ; what it wears and holds; borrowed for this frame, not counted
    ADR x24, _sv_inv
    ldr w9, [x19, #PL_SLOT]
    cmp w9, #9
    csel w9, w9, wzr, lo
    add x10, x24, x9, lsl #5
    ldp q0, q1, [x10]
    add x11, x20, #EN_EQUIP
    stp q0, q1, [x11]
    add x10, x24, #OFFHAND*SK_SIZE
    ldp q0, q1, [x10]
    stp q0, q1, [x11, #32]
    add x10, x24, #FEET*SK_SIZE
    ldp q0, q1, [x10]
    ldp q2, q3, [x10, #32]
    ldp q4, q5, [x10, #64]
    ldp q6, q7, [x10, #96]
    stp q0, q1, [x11, #64]
    stp q2, q3, [x11, #96]
    stp q4, q5, [x11, #128]
    stp q6, q7, [x11, #160]
    ; its state
    ADR x25, _sv_vit
    ldr w9, [x25, #VT_FIRE]
    str w9, [x20, #EN_FIRE]
    ldr w9, [x25, #VT_HURTTIME]
    str w9, [x20, #EN_HURTTIME]
    ldr w9, [x25, #VT_HEALTH]
    str w9, [x20, #EN_HEALTH]
    ldr w26, [x19, #PL_FLAGS]
    mov w27, #EF2_ALIVE
    ubfx w9, w26, #4, #1            ; PF_INWATER
    bfi w27, w9, #4, #1             ; EF2_INWATER
    ldrb w24, [x19, #PL_POSE]
    cmp w24, #5
    b.ne 3f
    cbnz w22, 3f
    orr w27, w27, #EF2_SNEAK
3:  mov x0, x25
    ldr w1, [x21, #VW_EFF]
    bl _vit_effect
    tbnz w0, #31, 31f
    orr w27, w27, #EF2_INVISIBLE
31: mov x0, x25
    ldr w1, [x21, #VW_EFF+4]
    bl _vit_effect
    tbnz w0, #31, 32f
    orr w27, w27, #EF2_GLOWING
32: str w27, [x20, #EN_FLAGS]
    FK s0, 0.6                      ; pose.rs: the box, for the flames
    FK s1, 1.8
    FK s2, 1.5
    FK s3, 0.2
    cmp w24, #5
    fcsel s1, s2, s1, eq
    cmp w24, #1
    ccmp w24, #3, #4, ne
    ccmp w24, #4, #4, ne
    fcsel s1, s0, s1, eq
    cmp w22, #0
    fcsel s0, s3, s0, ne
    fcsel s1, s3, s1, ne
    stp s0, s1, [x20, #EN_WIDTH]
    ; the model's words
    mov w28, #1<<DF_OWNSWING
    ldr w9, [x23, #HS_FLAGS]
    bfi w28, w9, #DF_LEFTY, #1      ; HF_LEFT
    ldr w9, [x23, #HS_SWON]
    cmp w9, #0
    cset w9, ne
    bfi w28, w9, #DF_SWINGS, #1
    ldr w9, [x23, #HS_SWHAND]
    bfi w28, w9, #DF_SWOTHER, #1
    ldrb w9, [x23, #HS_SWKIND]      ; a jab with a spear
    cmp w9, #2
    cset w9, eq
    bfi w28, w9, #DF_STAB, #1
    ldr x9, [x23, #HS_SWOLD]
    str x9, [x20, #ED_SWOLD]
    str wzr, [x20, #ED_USE]
    ldr w9, [x25, #VT_USETICKS]
    cmp w9, #0
    b.le 4f
    orr w28, w28, #1<<DF_USING
    ldr w10, [x25, #VT_USEHAND]
    cmp w10, #0
    cset w10, ne
    bfi w28, w10, #DF_USEOFF, #1
    ldr w10, [x23, #HS_USEDUR]      ; ticks it is in use, and one
    subs w10, w10, w9
    csel w10, w10, wzr, gt
    add w10, w10, #1
    str w10, [x20, #ED_USE]
4:  ldr w9, [x25, #VT_FROZEN]
    cmp w9, #FULLFROZEN
    cset w9, ge
    bfi w28, w9, #DF_SHAKING, #1
    bl _gm_spectator
    bfi w28, w0, #DF_SPECTATOR, #1
    bl Lswimming
    bfi w28, w0, #DF_SWIMPOSE, #1
    ubfx w9, w26, #GLIDE_BIT, #1
    bfi w28, w9, #DF_GLIDE, #1
    ADR x9, _player_spin            ; the pose is another one when it glides or swims as well
    ldr x9, [x9]
    cbz x9, 41f
    ldr w9, [x9]
    cmp w9, #0
    cset w9, gt
    bfi w28, w9, #DF_SPIN, #1
41:
    cbz w22, 5f
    ; in bed: blkgame.s turned the eyes along it, so their yaw says how it lies
    ldr s0, [x19, #PL_YAW]
    fcvtns w9, s0
    mov w10, #5
    mov w11, #1
    cmp w9, #0                      ; north
    csel w10, w11, w10, eq
    mov w11, #2
    cmp w9, #0
    cneg w12, w9, mi
    cmp w12, #180
    csel w10, w11, w10, eq
    mov w11, #3
    cmn w9, #90
    csel w10, w11, w10, eq
    mov w11, #4
    cmp w9, #90
    csel w10, w11, w10, eq
    bfi w28, w10, #DF_SLEEP, #3
5:  bl Lmount
    cbz x0, 6f
    orr w28, w28, #1<<DF_RIDING
    ldr s0, [x0, #EN_MAXHP]         ; one that lives turns the body of who sits on it
    fcmp s0, #0.0
    b.le 6f
    bl Lsolve
    b 7f
6:  movi d0, #0
7:  str w28, [x20, #ED_BITS]
    ; the options' model parts
    ADR x24, Lparts
    mov w26, #0
    mov w27, #0
71: mov x0, x24
    bl _cl_opt_i
    cmp w0, #0
    cset w9, eq
    lsl w9, w9, w27
    orr w26, w26, w9
    mov x0, x24
    bl _strlen
    add x24, x24, x0
    add x24, x24, #1
    add w27, w27, #1
    cmp w27, #7
    b.lo 71b
    ADR x9, _view_stuck             ; entmodel.s: bits 8-15 arrows, 16-23 stingers, 24-29 parrots
    mov w10, #255
.irp i, 0, 1
    ldr w11, [x9, #4*\i]
    cmp w11, #0
    csel w11, w11, wzr, gt
    cmp w11, w10
    csel w11, w11, w10, lo
    bfi w26, w11, #(8+8*\i), #8
.endr
    ADR x9, _view_shoulders
    ldr w27, [x9]
    ADR x9, _rm_active
    ldr w9, [x9]
    cbnz w9, 73f
    mov w24, #0                     ; in a world of our own animal_land_parrot.s keeps them
72: mov x0, x20
    mov w1, w24
    bl _land_shoulder_en
    cbz x0, 74f
    ldr w9, [x0, #EN_DATA0]         ; the variant
    add w9, w9, #1
    add w10, w24, w24, lsl #1
    lsl w9, w9, w10
    orr w27, w27, w9
74: add w24, w24, #1
    cmp w24, #2
    b.lo 72b
73: bfi w26, w27, #24, #6
    str w26, [x20, #ED_LAYERS]
    ; camera.rs cape: sin(walk * 6) * 32 * bob
    ldp s0, s1, [x21, #VW_WALKO]
    fsub s1, s1, s0
    fmadd s0, s1, s8, s0
    fmov s1, #6.0
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    ldp s2, s3, [x19, #PL_BOB]      ; and PL_BOBPREV
    fsub s2, s2, s3
    fmadd s2, s2, s8, s3
    fmov s1, #16.0
    fadd s1, s1, s1
    fmul s0, s0, s1
    fmul s0, s0, s2
    str s0, [x20, #ED_FLAP]
    mov x0, x20
    LEAVE
8:  mov x0, #0
    LEAVE

; Lsolve(x0 the mount, x20 body, s8 partial): riders.rs solve_body_rot: the body follows the mount's, at most 85 degrees
; off the head. Written to both ticks' yaw, for this frame; the next tick turns it on from there
Lsolve:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr s4, [x20, #EN_PHEADYAW]
    ldr s0, [x20, #EN_HEADYAW]
    fsub s0, s0, s4
    bl Lwrap
    fmadd s4, s0, s8, s4            ; head
    ldr s5, [x19, #EN_PBODYYAW]
    ldr s0, [x19, #EN_BODYYAW]
    fsub s0, s0, s5
    bl Lwrap
    fmadd s5, s0, s8, s5            ; the mount
    fsub s0, s4, s5
    bl Lwrap
    MOV32 w9, 0x42AA0000            ; 85
    fmov s1, w9
    fneg s2, s1
    fminnm s0, s0, s1
    fmaxnm s0, s0, s2
    fsub s5, s4, s0
    fabs s1, s0
    MOV32 w9, 0x42480000            ; 50
    fmov s2, w9
    FK s3, 0.2
    fmadd s6, s0, s3, s5
    fcmp s1, s2
    fcsel s5, s6, s5, gt
    str s5, [x20, #EN_BODYYAW]
    str s5, [x20, #EN_PBODYYAW]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Without the animals nobody sits on a shoulder. Its own section: the linker takes it apart from what is used
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    nop
.globl _land_shoulder_en
.weak_definition _land_shoulder_en
_land_shoulder_en:
    mov x0, #0
    ret
