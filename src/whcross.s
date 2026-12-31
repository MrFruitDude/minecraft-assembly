; Through the wormhole: docs/WORMHOLES.md. Whoever flies or walks into the ball is IN the throat from the moment his eyes meet it, from whichever side:
; his place is l and n there (whway.s), no longer a place among blocks, and every step moves him on by the exact geodesic. In its middle, l = 0,
; the other level becomes his between two frames, without a loading screen, a stop or a turn he could see: it is there with its meshes already
; (_dim_look), _dim_swap makes it his, _wh_exchange turns the pair of mouths round and _whw_swap calls the same place by its other name. At either
; end he comes out at centre + rho n of that side, his speed and his view turned as they are.
; His speed, yaw and pitch stay in the axes he came in with: within they are read through WS_F, and carried over to the world when he leaves. The
; player's tick runs as ever, but in the empty air far above, so there is nothing to run into, no ground, no water: what it moves him by is a step
; in the throat. For everybody else he stands at centre + rho n of his side.
; Nothing here does anything unless the mod is on and a mouth is shown.
;   _whx_begin(PL*) -> w0 1: he is in the other level now. Before a tick: the rest of the last one's way
;   _whx_lift(PL*)       just before _player_tick
;   _whx_tick(PL*)       after it: the way of this tick
;   _whx_frame(PL*, s0 partial tick) -> w0 bit 0: he is in the other level now, in this frame. Bit 1: save him, the levels are saved. Once a
;                        frame, before _stream_update
;   _whx_eye(PL*, x1 f64 eye[3], s0 partial tick)       the eyes of this frame, and _wh_at for the shader
;   _whx_look(x0 f32 {yaw, pitch}, s0 partial tick)     what the camera's are in the world, and the roll for _whx_roll
;   _whx_roll(x0 f32 view[16])                          turned by it
;   _whx_saved(x0 a copy of PL)                         as he is saved: outside, where there is room
;   _whx_view: i32, 0, or as many chunks as he sees until those further away have their meshes too: the distance grows to his own (main.s)
;   _whx_light(f32 *block and sky light of his hands): from what it was there to what it is here within some ticks
;   _whx_command(cstr line) -> w0 1: it was /wormhole ... (main.s)
;   _wh_holds(PL*) -> w0 1: he stands in a portal whose mouth he can go through, so it does not take him itself (portal.s)
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "portal.inc"
.include "wormhole.inc"
.include "ui.inc"
.include "whcross.inc"
.include "whway.inc"

.set COOL, 10                           ; ticks before an ordinary portal takes him, as after a trip
.set SETTLE, 40                         ; ticks from there until it is saved
.set EASE, 12                           ; ticks in which the light on his hands changes
.set RARELY, 600                        ; ticks between two such saves
.set GROW, 6                            ; frames for one more chunk of sight
.set GIVEUP, 900                        ; frames after which it grows without waiting for meshes
.set LIFT, 1000                         ; so high there is nothing
.set LEVEL, 10                          ; ticks in which he comes upright after leaving
; what this tick's way is
.set PH_NONE, 0
.set PH_COMES, 1                        ; outside, and at C_SE of the tick his eyes meet the ball
.set PH_IN, 2                           ; within: C_ST at C_S0 of the tick, C_Q the way of a whole one
.set C_PH, 0                            ; u32
.set C_FREE, 4                          ; u32 he fell or glided in: he goes on with the speed he has
.set C_LIFTED, 8                        ; u32
.set C_SAVE, 12                         ; u32 1: to be done, 2: the levels are being written
.set C_WAIT, 16                         ; u32 ticks until then
.set C_LAST, 20                         ; u32 ticks since the last one, up to RARELY
.set C_FRAME, 24                        ; u32 since he came through
.set C_DIM, 28
.set C_LEFT, 32                         ; f64[3] where he left the other one, for _adv_dimension
.set C_S0, 56                           ; f64
.set C_SE, 64                           ; f64
.set C_EPS, 72                          ; f64 how high n is at this end when he stands on the floor there, radians
.set C_LIGHT, 80                        ; f32 the brighter of the hands' two lights in the last frame
.set C_FROM, 84                         ; f32 and when he passed the middle
.set C_EASE, 88                         ; u32 ticks until it is all of here
.set C_ROLLS, 92                        ; f32 the roll he left with, degrees
.set C_P0, 96                           ; f64[3] PH_COMES: his eyes at the tick's beginning, from the centre
.set C_V, 120                           ; f64[3] and their way in it
.set C_VEL, 144                         ; f64[3] C_FREE: his speed
.set C_SET, 168                         ; f64[3] where he was put for the others: elsewhere now, and somebody has taken him away
.set C_ROLLT, 192                       ; f32 ticks since he left, to the beginning of this one
.set C_ROLLN, 196                       ; f32 ticks it takes, 0: he is upright
.set C_LAMP, 200                        ; f32[2] the hands' two lights in the last frame
.set C_ST, 208                          ; WS
.set C_TMP, 320                         ; WS
.set C_Q, 432                           ; WQ
.set C_WP, 512                          ; WP the pair as he saw it last
.set C_SIZE, 512+WP_SIZE
.zerofill __DATA,__bss,hc,C_SIZE,4
.ifdef HARNESS
.globl _whx_part                        ; f32 the part of this tick after which he comes in, passes the middle or goes out, 0: none of that
.zerofill __DATA,__common,_whx_part,4,2
.endif
.globl _whx_view
.zerofill __DATA,__common,_whx_view,4,2
.comm _wh_in, 4, 2                      ; u32 1: he is within (wormhole.s, main.s, view.s)
.comm _wh_at, 16, 4                     ; f32[4] his n and l in radii in this frame (wormhole.s)
.comm _whx_rolled, 4, 2                 ; f32 the roll of this frame, degrees
.comm _whx_hand, 8, 2                   ; f32 pitch and yaw of the camera less his own, for the hands' lag (entmodel.s)

.section __TEXT,__literal8,8byte_literals
.p2align 3
Lhalf:  .double 0.29999                 ; of his width, less a hair: what he only touches is not in his way
Lhair:  .double 1.0e-5
Lstep:  .double 0.6                     ; no higher than a step
Lhigh:  .double 2.6                     ; how far a floor may be from the portal's own
Lunder: .double 1.3                     ; and how much of that below it
Lsteep: .double 0.75                    ; n.y: from here on he falls in, he does not walk
Leasy:  .double 0.7                     ; radians a radius of way
Lpush:  .double 0.35                    ; the most he is led aside in a tick, radians
Lthrust: .double 0.02                   ; what the keys add to a speed that nothing slows
.text

.macro LD d, name
    adrp x16, \name@PAGE
    ldr \d, [x16, \name@PAGEOFF]
.endm
.macro FS s, bits                       ; f32 constant, clobbers w16
    movz w16, #((\bits) & 0xffff)
    movk w16, #(((\bits) >> 16) & 0xffff), lsl #16
    fmov \s, w16
.endm


; Lmay() -> w0 1: he goes on his own feet or wings, in a world of his own. Leaf
Lmay:
    mov w0, #0
.irp v, _veh_ride, _bg_sleeping, _sv_dead, _rm_active, _srv_active, _gm_cam
    ADR x9, \v
    ldr w9, [x9]
    orr w0, w0, w9
.endr
    cmp w0, #0
    cset w0, eq
    ret

; Lfits(PL*, w1 dimension, x2 f64 feet[3] in it, x3 VE* of the portal there, d0 how much higher at most) -> w0 1: his body has room there, or above
; it, which is in x2 then. What is hidden around the portal lets him through
.set FT_BOX, 0                          ; f64[6]
.set FT_MOST, 48
.set FT_SIZE, 64
Lfits:
    ENTER FT_SIZE
    mov w25, w1
    mov x20, x2
    mov x19, x3
    ldr w9, [x0, #PL_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 8f
    str d0, [sp, #FT_MOST]
    bl _player_height
    fcvt d15, s0
    ldr d14, [x20, #8]                  ; where the feet would be
    mov w0, w25
    bl _dim_enter
    mov w21, w0
    tbnz w0, #31, 7f
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    mov x22, x0
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    mov x23, x0
    mov w24, #8                         ; steps on steps
1:  ldp d0, d1, [x20]
    ldr d2, [x20, #16]
    LD d3, Lhalf
    LD d4, Lhair
    fsub d8, d0, d3
    fadd d9, d1, d4
    fsub d10, d2, d3
    fadd d11, d0, d3
    fadd d12, d1, d15
    fsub d12, d12, d4
    fadd d13, d2, d3
    stp d8, d9, [sp]
    stp d10, d11, [sp, #16]
    stp d12, d13, [sp, #32]
    fmov d8, d9                         ; the highest edge in his way
    mov w0, #0
    fcvtms w26, d9
    sub w26, w26, #1                    ; one more below for tall shapes
2:  ldr d0, [sp, #16]
    fcvtms w27, d0
3:  ldr d0, [sp]
    fcvtms w28, d0
4:  ADR x0, _lvl_main
    mov w1, w28
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    cbz w0, 6f
    mov x9, x19                         ; one that is not drawn is not there
    cbz x9, 42f
    ldr w10, [x9, #VE_N]
    add x9, x9, #VE_CELLS
41: cbz w10, 42f
    sub w10, w10, #1
    ldp w11, w12, [x9]
    ldr w13, [x9, #8]
    ldrh w14, [x9, #12]
    ldrh w15, [x9, #14]
    add x9, x9, #VE_CELL
    cmp w11, w28
    ccmp w12, w26, #0, eq
    ccmp w13, w27, #0, eq
    ccmp w14, w0, #0, eq
    ccmp w15, #0, #0, eq
    b.eq 6f
    b 41b
42: bl _st_rec
    ldrh w9, [x0, #ST_COLL]
    add x10, x22, x9, lsl #3
    ldp w11, w12, [x10]                 ; first box, how many
    mov w13, #48
    umaddl x10, w11, w13, x23
    scvtf d16, w28
    scvtf d17, w26
    scvtf d18, w27
5:  cbz w12, 6f
    sub w12, w12, #1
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
    ldp d19, d20, [sp]
    ldp d21, d22, [sp, #16]
    ldp d23, d24, [sp, #32]
    fcmp d19, d3
    b.ge 5b
    fcmp d20, d4
    b.ge 5b
    fcmp d21, d5
    b.ge 5b
    fcmp d22, d0
    b.le 5b
    fcmp d23, d1
    b.le 5b
    fcmp d24, d2
    b.le 5b
    fmax d8, d8, d4
    b 5b
6:  add w28, w28, #1
    scvtf d0, w28
    ldr d1, [sp, #24]
    fcmp d0, d1
    b.lt 4b
    add w27, w27, #1
    scvtf d0, w27
    ldr d1, [sp, #40]
    fcmp d0, d1
    b.lt 3b
    add w26, w26, #1
    scvtf d0, w26
    ldr d1, [sp, #32]
    fcmp d0, d1
    b.lt 2b
    ldr d0, [sp, #8]
    fcmp d8, d0
    b.eq 61f                            ; nothing
    str d8, [x20, #8]                   ; upon it, then
    fsub d0, d8, d14
    ldr d1, [sp, #FT_MOST]
    fcmp d0, d1
    b.gt 62f
    subs w24, w24, #1
    b.ne 1b
62: mov w0, w21
    bl _dim_enter
    str d14, [x20, #8]
7:  mov w0, #0
    LEAVE
61: mov w0, w21
    bl _dim_enter
8:  mov w0, #1
    LEAVE

; Lplace(x0 out f64[3], x1 const WS*): where his eyes are for the world he is in: on the ball, at n. Leaf, keeps x0, x1
Lplace:
    ADR x9, hc+C_WP
    ldr s7, [x9, #WP_RHO]
    fcvt d7, s7
    add x9, x9, #WP_CENTRE
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x1, #WS_N]
    ldr d5, [x1, #WS_N+16]
    fmadd d0, d3, d7, d0
    fmadd d1, d4, d7, d1
    fmadd d2, d5, d7, d2
    stp d0, d1, [x0]
    str d2, [x0, #16]
    ret

; Lat(x0 out f64[3], x1 const f64 n[3]): his feet when his eyes are there. x19 PL*. Leaf
Lat:
    sub x1, x1, #WS_N
    mov x10, x30
    bl Lplace
    ldr s0, [x19, #PL_EYE]
    fcvt d0, s0
    ldr d1, [x0, #8]
    fsub d1, d1, d0
    str d1, [x0, #8]
    ret x10

; Lwhole(x0 WS* out, d0 until when): C_ST moved on to that part of the tick. x20 hc
Lwhole:
    ENTER
    mov x21, x0
    ldr d1, [x20, #C_S0]
    fsub d8, d0, d1
    add x1, x20, #C_ST
    mov x2, #WS_SIZE
    bl _memcpy
    movi d0, #0
    fmaxnm d0, d8, d0
    mov x0, x21
    add x1, x20, #C_Q
    bl _whw_move
    LEAVE

; Lothers(): x19 PL*, x20 hc. For everybody else he stands on the ball: PL_PREV where this tick finds him, PL_POS where it leaves him
Lothers:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    add x0, x19, #PL_PREV
    add x1, x20, #C_ST+WS_N
    bl Lat
    add x0, x20, #C_TMP
    fmov d0, #1.0
    bl Lwhole
    add x0, x19, #PL_POS
    add x1, x20, #C_TMP+WS_N
    bl Lat
    ldp x9, x10, [x19, #PL_POS]
    ldr x11, [x19, #PL_POS+16]
    add x12, x20, #C_SET
    stp x9, x10, [x12]
    str x11, [x12, #16]
    ldp x29, x30, [sp], #48
    ret

; Lwalks() -> w0 1: he goes on his feet. x19 PL*, x20 hc. Leaf
Lwalks:
    ldr w9, [x19, #PL_FLAGS]
    MOV32 w10, (PF_FLY | PF_GLIDE)
    tst w9, w10
    ldr w9, [x19, #PL_MODE]
    ccmp w9, #GM_SPECTATOR, #4, eq
    ldr w9, [x20, #C_FREE]
    ccmp w9, #0, #0, ne
    cset w0, eq
    ret

; Lroom(x0 f64 n[3], w1 on his feet) -> w0 1: there is room for him at that end of n, on the side he is on. On his feet n goes up or down to the floor
; there. x19 PL*, x20 hc
Lroom:
    ENTER 32
    mov x21, x0
    mov w22, w1
    ADR x23, hc+C_WP
    mov x0, sp
    mov x1, x21
    bl Lat
    movi d0, #0
    cbz w22, 1f
    ldr w9, [x23, #WP_FLOOR]
    scvtf d0, w9
    LD d1, Lunder
    fsub d0, d0, d1
    str d0, [sp, #8]
    LD d0, Lhigh
1:  fmov d8, d0
    mov x0, x19
    ldr w1, [x23, #WP_HOME]
    mov x2, sp
    ldr x3, [x23, #WP_OWN]
    bl Lfits
    cbz w0, 9f
    cbz w22, 9f
    ; his eyes above that floor
    ldr d0, [sp, #8]
    ldr w9, [x23, #WP_FLOOR]            ; none at all so far down: as high as the portal's
    scvtf d1, w9
    LD d2, Lunder
    fsub d2, d1, d2
    fcmp d0, d2
    fcsel d0, d1, d0, eq
    ldr s1, [x19, #PL_EYE]
    fcvt d1, s1
    fadd d0, d0, d1
    ldr d1, [x23, #WP_CENTRE+8]
    fsub d0, d0, d1
    ldr s1, [x23, #WP_RHO]
    fcvt d1, s1
    fdiv d0, d0, d1
    LD d1, Lsteep
    fminnm d0, d0, d1
    fneg d1, d1
    fmaxnm d0, d0, d1
    ldr d1, [x21]
    ldr d2, [x21, #16]
    fmul d3, d1, d1
    fmadd d3, d2, d2, d3
    fmov d4, #1.0
    fmsub d4, d0, d0, d4
    fdiv d4, d4, d3
    fsqrt d4, d4
    fmul d1, d1, d4
    fmul d2, d2, d4
    stp d1, d0, [x21]
    str d2, [x21, #16]
    mov w0, #1
9:  LEAVE

; Lnearest(x0 f64 n[3], w1 on his feet) -> w0 1: n is the nearest place to it with room, d0 how far that is, radians. x19 PL*, x20 hc
.set LN_N, 0
.set LN_1, 24
.set LN_2, 48
.set LN_TRY, 72
.set LN_SIZE, 96
Lnearest:
    ENTER LN_SIZE
    mov x21, x0
    mov w22, w1
    ldp d8, d9, [x21]
    ldr d10, [x21, #16]
    stp d8, d9, [sp, #LN_N]
    str d10, [sp, #LN_N+16]
    bl Lroom
    movi d0, #0
    cbnz w0, 9f
    ; two directions across: upwards first, then level
    fmul d0, d8, d8
    fmadd d0, d10, d10, d0
    fsqrt d11, d0
    MOV64 x9, 0x3eb0c6f7a0b5ed8d        ; 1e-6
    fmov d1, x9
    fcmp d11, d1
    b.hi 1f
    fmov d8, d1
    fmov d11, d1
1:  fdiv d1, d10, d11
    fdiv d2, d8, d11
    fneg d3, d2
    movi d4, #0
    stp d1, d4, [sp, #LN_2]             ; level
    str d3, [sp, #LN_2+16]
    fmul d5, d9, d2                     ; upwards
    fmul d6, d9, d1
    fneg d5, d5
    fneg d6, d6
    stp d5, d11, [sp, #LN_1]
    str d6, [sp, #LN_1+16]
    mov w23, #1                         ; rings, 7.5 degrees apart
2:  mov w24, #0                         ; and 12 places in each. On his feet the two level ones, 2.5 degrees apart
3:  scvtf d0, w23
    MOV64 x9, 0x3fc0c152382d7366        ; pi / 24
    fmov d1, x9
    fmul d12, d0, d1
    cbz w22, 6f
    fmov d1, #3.0
    fdiv d12, d12, d1
6:
    fmov d0, d12
    bl ___sincos_stret
    fmov d8, d0
    fmov d9, d1
    scvtf d0, w24
    MOV64 x9, 0x3fe0c152382d7366        ; pi / 6
    fmov d1, x9
    fmul d0, d0, d1
    bl ___sincos_stret
    fmul d2, d1, d8                     ; upwards
    fmul d3, d0, d8
    ldp d4, d5, [sp, #LN_N]
    ldr d6, [sp, #LN_N+16]
    ldp d16, d17, [sp, #LN_1]
    ldr d18, [sp, #LN_1+16]
    ldp d19, d20, [sp, #LN_2]
    ldr d21, [sp, #LN_2+16]
    fmul d4, d4, d9
    fmadd d4, d16, d2, d4
    fmadd d4, d19, d3, d4
    fmul d5, d5, d9
    fmadd d5, d17, d2, d5
    fmul d6, d6, d9
    fmadd d6, d18, d2, d6
    fmadd d6, d21, d3, d6
    stp d4, d5, [sp, #LN_TRY]
    str d6, [sp, #LN_TRY+16]
    cbz w22, 4f
    cmp w24, #3
    ccmp w24, #9, #4, ne
    b.ne 5f
4:  add x0, sp, #LN_TRY
    mov w1, w22
    bl Lroom
    cbz w0, 5f
    add x9, sp, #LN_TRY
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    stp x10, x11, [x21]
    str x12, [x21, #16]
    fmov d0, d12
    mov w0, #1
    LEAVE
5:  add w24, w24, #1
    cmp w24, #12
    b.lo 3b
    add w23, w23, #1
    mov w9, #72
    mov w10, #24
    cmp w22, #0
    csel w9, w9, w10, ne
    cmp w23, w9
    b.ls 2b
    mov w0, #0
9:  LEAVE

; Llead() -> w0 1: on his feet, and C_EPS is how high n will be there. x19 PL*, x20 hc. On the way out: where his way ends there may be no room for him, there is ground or somebody has built. Then he is led aside a
; little with every step, so much that at the end he is where there is. That adds to his way across, so all of it stays one way
.set LL_N, 0
.set LL_WAS, 24
.set LL_SIZE, 64
Llead:
    ENTER LL_SIZE
    mov w22, #0
    add x0, x20, #C_ST
    add x1, x20, #C_Q
    bl _whw_rate
    fmov d8, d0
    ldr d9, [x20, #C_ST+WS_L]
    fcmp d8, #0.0
    b.le 9f
    fcmp d9, #0.0
    b.lt 9f
    bl _wh_length
    ldr s1, [x20, #C_WP+WP_RHO]
    fmul s0, s0, s1
    fcvt d0, s0
    fsub d10, d0, d9
    movi d1, #0
    fmaxnm d10, d10, d1                 ; what is left
    fdiv d11, d10, d8                   ; ticks
    mov w9, #60
    scvtf d0, w9
    fcmp d11, d0                        ; so far ahead nobody knows
    b.gt 9f
    add x0, x20, #C_TMP
    add x1, x20, #C_ST
    mov x2, #WS_SIZE
    bl _memcpy
    add x0, x20, #C_TMP
    add x1, x20, #C_Q
    fmov d0, d11
    bl _whw_move
    ldp d0, d1, [x20, #C_TMP+WS_N]
    ldr d2, [x20, #C_TMP+WS_N+16]
    stp d0, d1, [sp, #LL_N]
    str d2, [sp, #LL_N+16]
    stp d0, d1, [sp, #LL_WAS]
    str d2, [sp, #LL_WAS+16]
    mov x0, sp
    ldr w1, [x20, #C_Q+WQ_WALK]
    bl Lnearest
    cbz w0, 9f
    fmov d12, d0
    ldr w9, [x20, #C_Q+WQ_WALK]
    cbz w9, 2f
    ldr d0, [sp, #LL_N+8]
    bl _asin
    str d0, [x20, #C_EPS]
    mov w22, #1
2:  fmov d0, d12
    fcmp d0, #0.0
    b.eq 9f
    fmov d1, #1.0
    fmaxnm d1, d11, d1
    fdiv d0, d0, d1
    LD d1, Lpush
    fminnm d12, d0, d1
    ; the turn from there to here, on the world's axes
    ldp d0, d1, [sp, #LL_WAS]
    ldr d2, [sp, #LL_WAS+16]
    ldp d3, d4, [sp, #LL_N]
    ldr d5, [sp, #LL_N+16]
    fmul d16, d1, d5
    fmsub d16, d2, d4, d16
    fmul d17, d2, d3
    fmsub d17, d0, d5, d17
    fmul d18, d0, d4
    fmsub d18, d1, d3, d18
    ldr w9, [x20, #C_Q+WQ_WALK]
    cbz w9, 1f
    movi d16, #0
    movi d18, #0
1:  fmul d6, d16, d16
    fmadd d6, d17, d17, d6
    fmadd d6, d18, d18, d6
    fsqrt d6, d6
    fcmp d6, #0.0
    b.eq 9f
    ldr d7, [x20, #C_Q+WQ_RHO]
    fmul d7, d7, d12
    fdiv d7, d7, d6
    fmul d16, d16, d7
    fmul d17, d17, d7
    fmul d18, d18, d7
    ldp d3, d4, [x20, #C_ST+WS_N]
    ldr d5, [x20, #C_ST+WS_N+16]
    fmul d0, d17, d5                    ; turn x n: across
    fmsub d0, d18, d4, d0
    fmul d1, d18, d3
    fmsub d1, d16, d5, d1
    fmul d2, d16, d4
    fmsub d2, d17, d3, d2
    add x9, x20, #C_ST+WS_F
    add x10, x20, #C_Q+WQ_V
.irp c, 0, 1, 2                         ; in his own axes
    ldr d3, [x9, #8*\c]
    ldr d4, [x9, #24+8*\c]
    ldr d5, [x9, #48+8*\c]
    ldr d6, [x10, #8*\c]
    fmadd d6, d3, d0, d6
    fmadd d6, d4, d1, d6
    fmadd d6, d5, d2, d6
    str d6, [x10, #8*\c]
.endr
9:  mov w0, w22
    LEAVE

; Lstand(w0 1: C_EPS is known): x19 PL*, x20 hc. How he rises or sinks on his feet in this tick: in the middle n is level, so that he is upright on both sides of it, at each
; end as high as his eyes are above the floor there. And if anything has tilted him he comes upright
Lstand:
    ENTER 48
    cbnz w0, 1f
    ldp x9, x10, [x20, #C_ST+WS_N]
    ldr x11, [x20, #C_ST+WS_N+16]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    mov x0, sp
    mov w1, #1
    bl Lroom
    cbz w0, 1f
    ldr d0, [sp, #8]
    bl _asin
    str d0, [x20, #C_EPS]
1:  add x0, x20, #C_ST
    add x1, x20, #C_Q
    bl _whw_rate
    ldr d1, [x20, #C_ST+WS_L]
    fadd d8, d0, d1                     ; where the tick ends
    bl _wh_length
    ldr s1, [x20, #C_WP+WP_RHO]
    fmul s0, s0, s1
    fcvt d0, s0
    fdiv d0, d8, d0
    movi d1, #0
    fmaxnm d0, d0, d1
    fmov d1, #1.0
    fminnm d0, d0, d1
    fmov d2, #3.0
    fsub d2, d2, d0
    fsub d2, d2, d0
    fmul d0, d0, d0
    fmul d0, d0, d2
    ldr d1, [x20, #C_EPS]
    fmul d9, d0, d1
    ldr d0, [x20, #C_ST+WS_N+8]
    bl _asin
    fsub d9, d9, d0
    ldp d0, d1, [x20, #C_Q+WQ_V]
    ldr d2, [x20, #C_Q+WQ_V+16]
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    fsqrt d0, d0
    LD d1, Leasy
    fmul d0, d0, d1
    ldr d1, [x20, #C_Q+WQ_RHO]
    fdiv d0, d0, d1
    fminnm d9, d9, d0
    fneg d0, d0
    fmaxnm d9, d9, d0
    str d9, [x20, #C_Q+WQ_DE]
    add x0, x20, #C_ST+WS_F
    add x1, x20, #C_Q+WQ_UP
    bl _whw_upright
    add x9, x20, #C_Q+WQ_UP
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmov d3, #0.25
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x9]
    str d2, [x9, #16]
    LEAVE

; Lown(x0 WS*): his own axes are the world's. Leaf
Lown:
    fmov d0, #1.0
    movi v1.2d, #0
    stp q1, q1, [x0, #WS_F]
    stp q1, q1, [x0, #WS_F+32]
    str d1, [x0, #WS_F+64]
    str d0, [x0, #WS_F]
    str d0, [x0, #WS_F+32]
    str d0, [x0, #WS_F+64]
    ret

; Lquest(x0 const f64[3] what he moves by in this tick, in his own axes): the whole way of this tick, from C_ST at C_S0. x19 PL*, x20 hc
Lquest:
    ENTER
    mov x21, x0
    add x0, x20, #C_Q
    mov x1, #WQ_SIZE
    bl _bzero
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    ldr s3, [x20, #C_WP+WP_RHO]
    fcvt d3, s3
    stp d0, d1, [x20, #C_Q+WQ_V]
    stp d2, d3, [x20, #C_Q+WQ_V+16]     ; and WQ_RHO
    bl Lwalks
    cbz w0, 1f
    mov w9, #1
    str w9, [x20, #C_Q+WQ_WALK]
    str xzr, [x20, #C_Q+WQ_V+8]
1:  bl Llead                            ; w0 is for Lstand
    ldr w9, [x20, #C_Q+WQ_WALK]
    cbz w9, 2f
    bl Lstand
2:  LEAVE

; Lfree(): flying is his own doing. Who glides goes on as he came, and so does who is so far above or below that he cannot walk. x19 PL*, x20 hc. Leaf
Lfree:
    ldr w9, [x19, #PL_FLAGS]
    ldr w10, [x19, #PL_MODE]
    ldr w11, [x20, #C_FREE]
    ldr d0, [x20, #C_ST+WS_N+8]
    fabs d0, d0
    LD d1, Lsteep
    fcmp d0, d1
    cset w12, ge
    tst w9, #PF_GLIDE
    csinc w12, w12, wzr, eq
    tst w9, #PF_FLY
    ccmp w10, #GM_SPECTATOR, #4, eq
    csel w12, w12, wzr, ne
    csel w11, w11, wzr, ne
    orr w12, w12, w11                   ; and goes on doing so until he is out
    cmp w12, #0
    ccmp w11, #0, #0, ne
    str w12, [x20, #C_FREE]
    b.ne 1f                             ; since now: with the speed he has
    add x9, x19, #PL_VEL
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    add x9, x20, #C_VEL
    stp x10, x11, [x9]
    str x12, [x9, #16]
1:  ret

; Lenter(x0 f64[3] his eyes from the centre): he is within, at this end. x19 PL*, x20 hc
Lenter:
    ENTER
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    fmul d3, d0, d0
    fmadd d3, d1, d1, d3
    fmadd d3, d2, d2, d3
    fsqrt d3, d3
    fcmp d3, #0.0
    b.ne 1f
    fmov d0, #1.0                       ; the very centre
    fmov d3, #1.0
1:  fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    stp d0, d1, [x20, #C_ST+WS_N]
    str d2, [x20, #C_ST+WS_N+16]
    bl Lend
    str d0, [x20, #C_ST+WS_L]
    add x0, x20, #C_ST
    bl Lown
    mov w9, #PH_IN
    str w9, [x20, #C_PH]
    str wzr, [x20, #C_ROLLN]
    str wzr, [x20, #C_FREE]
    str xzr, [x20, #C_EPS]
    ADR x9, _wh_in
    mov w10, #1
    str w10, [x9]
    bl Lfree
    str wzr, [x19, #PL_FALL]
    bl _vit_fall_reset
    LEAVE

; Lend() -> d0 blocks from the middle to either end. x20 hc
Lend:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _wh_length
    ldr s1, [x20, #C_WP+WP_RHO]
    fcvt d0, s0
    fcvt d1, s1
    fmul d0, d0, d1
    ldp x29, x30, [sp], #16
    ret

; Lout(d0 at which part of the tick): he is outside again, where C_ST says, with the rest of this tick's way before him. x19 PL*, x20 hc
.set LO_E, 0                            ; f64[3] his feet there
.set LO_W, 24                           ; f64[3] his way in a whole tick, in the world's axes
.set LO_P, 48
.set LO_LOOK, 80                        ; f32[3]
.set LO_SIZE, 96
Lout:
    ENTER LO_SIZE
    fmov d8, d0
    mov x0, sp
    add x1, x20, #C_ST+WS_N
    bl Lat
    add x0, sp, #LO_W
    add x1, x20, #C_ST+WS_F
    add x2, x20, #C_Q+WQ_V
    bl Lby
    ; the rest of it, if nothing is in the way there
    fmov d9, #1.0
    fsub d9, d9, d8
    ldp d0, d1, [sp, #LO_E]
    ldr d2, [sp, #LO_E+16]
    ldp d3, d4, [sp, #LO_W]
    ldr d5, [sp, #LO_W+16]
    fmadd d3, d3, d9, d0
    fmadd d4, d4, d9, d1
    fmadd d5, d5, d9, d2
    stp d3, d4, [sp, #LO_P]
    str d5, [sp, #LO_P+16]
    mov x0, x19
    ldr w1, [x20, #C_WP+WP_HOME]
    add x2, sp, #LO_P
    ldr x3, [x20, #C_WP+WP_OWN]
    movi d0, #0
    bl Lfits
    ldp d0, d1, [sp, #LO_E]
    ldr d2, [sp, #LO_E+16]
    cbz w0, 1f
    ldp d3, d4, [sp, #LO_W]
    ldr d5, [sp, #LO_W+16]
    fmsub d6, d3, d8, d0                ; so that the frames in between see him on his way
    fmsub d7, d4, d8, d1
    fmsub d16, d5, d8, d2
    ldp d0, d1, [sp, #LO_P]
    ldr d2, [sp, #LO_P+16]
    b 2f
1:  fmov d6, d0
    fmov d7, d1
    fmov d16, d2
2:  stp d0, d1, [x19, #PL_POS]
    str d2, [x19, #PL_POS+16]
    add x9, x19, #PL_PREV
    stp d6, d7, [x9]
    str d16, [x9, #16]
    ldr w9, [x19, #PL_EYE]
    str w9, [x19, #PL_EYEPREV]
    ; his speed and his view in the world's axes
    ldr w9, [x20, #C_FREE]
    cbz w9, 3f
    add x9, x20, #C_VEL
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    add x9, x19, #PL_VEL
    stp x10, x11, [x9]
    str x12, [x9, #16]
3:  add x0, x19, #PL_VEL
    add x1, x20, #C_ST+WS_F
    mov x2, x0
    bl Lby
    add x0, x20, #C_ST+WS_F
    add x1, x19, #PL_YAW
    add x2, sp, #LO_LOOK
    bl _whw_look
    ldp s8, s9, [x19, #PL_YAW]
    ldp s0, s1, [sp, #LO_LOOK]
    fsub s8, s0, s8                     ; the shorter way round
    FS s2, 0x43b40000                   ; 360
    fdiv s3, s8, s2
    frintn s3, s3
    fmsub s8, s3, s2, s8
    fsub s9, s1, s9
    ldr s0, [x19, #PL_YAW]
    fadd s0, s0, s8
    stp s0, s1, [x19, #PL_YAW]
    ldr s0, [sp, #LO_LOOK+8]
    str s0, [x20, #C_ROLLS]
    fcvt s1, d8
    fneg s1, s1
    mov w9, #LEVEL
    scvtf s2, w9
    str s1, [x20, #C_ROLLT]
    str s2, [x20, #C_ROLLN]
    ADR x9, _sv_hand                    ; the hands follow the view a little late: from the same angles
    add x9, x9, #40                     ; HS_XBOB, HS_YBOB, HS_XBOBO, HS_YBOBO, HS_YROT
.irp o, 0, 8
    ldp s0, s1, [x9, #\o]
    fadd s0, s0, s9
    fadd s1, s1, s8
    stp s0, s1, [x9, #\o]
.endr
    ldr s0, [x9, #16]
    fadd s0, s0, s8
    str s0, [x9, #16]
    fmov s0, s8
    bl _view_turn
    bl Lwalks                           ; on his feet all the way
    ldr w9, [x19, #PL_FLAGS]
    orr w9, w9, w0                      ; PF_GROUND
    str w9, [x19, #PL_FLAGS]
    str wzr, [x19, #PL_FALL]
    bl _vit_fall_reset
    str wzr, [x20, #C_PH]
    str wzr, [x20, #C_FREE]
    mov w9, #SETTLE
    str w9, [x20, #C_WAIT]
    ADR x9, _wh_in
    str wzr, [x9]
    LEAVE

; Lby(x0 f64 out[3], x1 const F[9], x2 const v[3]): out = F v, x0 may be x2. Leaf
Lby:
    ldp d0, d1, [x2]
    ldr d2, [x2, #16]
.irp r, 0, 1, 2
    ldr d3, [x1, #24*\r]
    ldr d4, [x1, #24*\r+8]
    ldr d5, [x1, #24*\r+16]
    fmul d3, d3, d0
    fmadd d3, d4, d1, d3
    fmadd d3, d5, d2, d3
    str d3, [x0, #8*\r]
.endr
    ret

; Lleave(d0 at which part of the tick) -> w0 1: he is out. 0: there is no room for him, that end is a wall for now. x19 PL*, x20 hc
Lleave:
    ENTER 32
    fmov d8, d0
    add x9, x20, #C_ST+WS_N
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    stp x10, x11, [sp]
    str x12, [sp, #16]
    mov x0, sp
    bl Lwalks
    mov w1, w0
    mov w21, w0
    mov x0, sp
    bl Lroom
    cbz w0, 8f
    cbz w21, 1f                         ; he is where he is, unless the floor is higher
    ldr d0, [sp, #8]
    ldr d1, [x20, #C_ST+WS_N+8]
    fcmp d0, d1
    b.le 1f
    ldp x10, x11, [sp]
    ldr x12, [sp, #16]
    add x9, x20, #C_ST+WS_N
    stp x10, x11, [x9]
    str x12, [x9, #16]
1:  fmov d0, d8
    bl Lout
    mov w0, #1
    LEAVE
8:  ; what is left of the way outwards is not
    ldp d0, d1, [x20, #C_ST+WS_N]
    ldr d2, [x20, #C_ST+WS_N+16]
    add x9, x20, #C_ST+WS_F
    add x10, x20, #C_Q+WQ_V
    movi d16, #0
.irp c, 0, 1, 2                         ; n in his own axes, and how much of his way is along it
    ldr d3, [x9, #8*\c]
    ldr d4, [x9, #24+8*\c]
    ldr d5, [x9, #48+8*\c]
    fmul d6, d3, d0
    fmadd d6, d4, d1, d6
    fmadd d6, d5, d2, d6
    str d6, [sp, #8*\c]
    ldr d7, [x10, #8*\c]
    fmadd d16, d6, d7, d16
.endr
.irp c, 0, 1, 2
    ldr d6, [sp, #8*\c]
    ldr d7, [x10, #8*\c]
    fmsub d7, d6, d16, d7
    str d7, [x10, #8*\c]
.endr
    mov w0, #0
    LEAVE

; Lchange() -> w0 1: he is in the other level, in the same place of the same way. x19 PL*, x20 hc
.set GO_M, WP_SIZE
.set GO_RC, WP_SIZE+48
Lchange:
    ENTER WP_SIZE+48+32
    mov x0, sp
    bl _wh_pair
    cbz w0, 8f
    bl Lmay
    cbz w0, 8f
    ; A chest, a sign or a lectern that is open is of this level, and what he holds there on the cursor may fall to the ground: while it is in place
    bl _ui_top
    cmp w0, #SC_CONTAINER
    ccmp w0, #SC_READ, #4, ne
    b.eq 10f
    cmp w0, #SC_SIGN
    b.ne 1f
10: bl _ui_back
1:  bl _stream_reach                    ; w1 the distance he has set
    ldr w0, [sp, #WP_DEST]
    bl _dim_swap
    cbnz w0, 8f
    ; from here on _lvl_main and the tables are the other level's
    bl _wh_exchange
    bl _lod_through
    ldp w0, w1, [sp, #WP_AXIS]
    add x2, sp, #GO_M
    bl _whg_matrix
    add x0, x20, #C_ST
    add x1, sp, #GO_M
    bl _whw_swap
    ldp x9, x10, [x19, #PL_POS]
    ldr x11, [x19, #PL_POS+16]
    stp x9, x10, [x20, #C_LEFT]
    str x11, [x20, #C_LEFT+16]
    add x0, x20, #C_WP
    bl _wh_pair
    str xzr, [x20, #C_EPS]
    ADR x0, _lvl_main                   ; he comes out of a portal: its surroundings go on for 300 ticks, also when he leaves again
    add x1, sp, #WP_EXIT
    add x2, sp, #GO_RC
    bl _port_rect
    cbz w0, 11f
    add x0, sp, #GO_RC
    GOT x16, _tkt_rect
    blr x16
11: bl _pw_leave                        ; particles, rain, lids: they were of the other level
    bl _entm_be_clear
    ADR x9, _port_cool
    mov w10, #COOL
    str w10, [x9]
    bl _stream_reach
    cmp w0, w1
    csel w0, w0, wzr, lo
    cmp w0, #0
    ccmp w0, #2, #2, ne
    mov w9, #2
    csel w0, w9, w0, lo
    ADR x9, _whx_view
    str w0, [x9]
    str wzr, [x20, #C_FRAME]
    ldr w9, [x20, #C_LIGHT]
    mov w10, #EASE
    stp w9, w10, [x20, #C_FROM]
    str wzr, [x20, #C_LAMP]             ; the light of that sky is none here
    str w9, [x20, #C_LAMP+4]
    ldr w9, [sp, #WP_DEST]
    str w9, [x20, #C_DIM]
    mov w9, #1
    str w9, [x20, #C_SAVE]
    mov w9, #SETTLE
    str w9, [x20, #C_WAIT]
    ldp w0, w1, [sp, #WP_HOME]
    add x2, x20, #C_LEFT
    bl _adv_dimension
    bl Lothers
.ifdef HARNESS
    ldr w9, [sp, #WP_DEST]
    ADR x10, _whx_view
    ldr w10, [x10]
    ldp d0, d1, [x19, #PL_PREV]
    ldr d2, [x19, #PL_PREV+16]
    sub sp, sp, #48
    stp x9, x10, [sp]
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    CSTR x0, "wormhole: in dimension %d, sight %d, at %.3f %.3f %.3f\n"
    bl _printf
    add sp, sp, #48
.endif
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lgo(d0 up to which part of the tick, w0 1: he may change the level) -> w0 1: he has. What happens on his way until then. x19 PL*, x20 hc
Lgo:
    ENTER 32
    fmov d8, d0
    mov w21, w0
    mov w22, #0
    mov w23, #8                         ; no more than that in a tick
1:  subs w23, w23, #1
    b.mi 9f
    ldr w9, [x20, #C_PH]
    cmp w9, #PH_COMES
    b.lo 9f
    b.hi 2f
    ldr d0, [x20, #C_SE]
    fcmp d0, d8
    b.gt 9f
    str d0, [x20, #C_S0]
    str wzr, [x20, #C_PH]
    mov x0, sp                          ; is it there still?
    bl Lpair
    cbz w0, 9f
    ldr d0, [x20, #C_SE]
    add x9, x20, #C_P0
    add x10, x20, #C_V
    ldp d1, d2, [x9]
    ldr d3, [x9, #16]
    ldp d4, d5, [x10]
    ldr d6, [x10, #16]
    fmadd d1, d4, d0, d1
    fmadd d2, d5, d0, d2
    fmadd d3, d6, d0, d3
    stp d1, d2, [sp]
    str d3, [sp, #16]
    mov x0, sp
    bl Lenter
    add x0, x20, #C_V
    bl Lquest
    bl Lothers
    b 1b
2:  add x0, x20, #C_ST
    add x1, x20, #C_Q
    bl _whw_rate
    fmov d9, d0
    ldr d10, [x20, #C_ST+WS_L]
    fcmp d9, #0.0
    b.eq 9f
    b.gt 4f
    ; inwards: the middle
    movi d1, #0
    fmaxnm d0, d10, d1
    fneg d1, d9
    fdiv d11, d0, d1
    ldr d1, [x20, #C_S0]
    fadd d12, d1, d11
    fcmp d12, d8
    b.gt 9f
    cbz w21, 9f
    mov w24, #0
    movi d10, #0
    b 5f
4:  bl Lend
    fmov d13, d0
    fsub d0, d0, d10
    movi d1, #0
    fmaxnm d0, d0, d1
    fdiv d11, d0, d9
    ldr d1, [x20, #C_S0]
    fadd d12, d1, d11
    fcmp d12, d8
    b.gt 9f
    mov w24, #1
    fmov d10, d13
5:  add x0, x20, #C_ST
    add x1, x20, #C_Q
    fmov d0, d11
    bl _whw_move
    str d10, [x20, #C_ST+WS_L]          ; without rounding
    str d12, [x20, #C_S0]
    cbnz w24, 6f
    bl Lchange
    cbz w0, 7f
    mov w22, #1
    b 1b
6:  fmov d0, d12
    bl Lleave
    cbnz w0, 9f
    bl Lothers
    b 1b
7:  ; not now: he stands in the middle, and tries again in the next tick
    add x9, x20, #C_Q+WQ_V
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    bl Lothers
9:  mov w0, w22
    LEAVE

; Lpair() -> w0 1: both sides are there, and he may go. Then C_WP is as they are. x20 hc
Lpair:
    ENTER WP_SIZE
    mov x0, sp
    bl _wh_pair
    cbz w0, 9f
    add x0, x20, #C_WP
    mov x1, sp
    mov x2, #WP_SIZE
    bl _memcpy
    bl Lmay
9:  LEAVE

; Lrelease(): there is no throat any more, or he does not go by himself: out on the side he is on, at the nearest place. x19 PL*, x20 hc
Lrelease:
    ENTER
    add x0, x20, #C_ST+WS_N
    mov w1, #0
    bl Lnearest
    mov w21, w0
    add x0, x20, #C_Q
    mov x1, #WQ_SIZE
    bl _bzero
    fmov d0, #1.0
    bl Lout
    cbnz w21, 9f
    ldr w9, [x20, #C_WP+WP_AT]     ; the portal itself, at the last
    ldr w10, [x20, #C_WP+WP_AT+4]
    ldr w11, [x20, #C_WP+WP_AT+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x19, #PL_POS]
    str d2, [x19, #PL_POS+16]
    stp d0, d1, [x19, #PL_PREV]
    str d2, [x19, #PL_PREV+16]
9:  LEAVE

; Lmoved() -> w0 1: somebody else has put him elsewhere: a command, a death. Then he is there. x19 PL*, x20 hc. Leaf
Lmoved:
    add x9, x20, #C_SET
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x19, #PL_POS]
    ldr d5, [x19, #PL_POS+16]
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    b.ne 1f
    ldr w9, [x20, #C_WP+WP_HOME]
    ADR x10, _dim_player
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1f
    mov w0, #0
    ret
1:  str wzr, [x20, #C_PH]
    str wzr, [x20, #C_FREE]
    str wzr, [x20, #C_LIFTED]
    ADR x9, _wh_in
    str wzr, [x9]
    mov w0, #1
    ret

FN _whx_begin
    ADR x9, hc
    ldr w9, [x9, #C_PH]
    cbnz w9, 1f
    mov w0, #0
    ret
1:  ENTER
    mov x19, x0
    ADR x20, hc
    ldr w9, [x20, #C_PH]
    cmp w9, #PH_IN
    b.ne 2f
    bl Lmoved
    cbz w0, 2f
    mov w0, #0
    LEAVE
2:  fmov d0, #1.0
    mov w0, #1
    bl Lgo
    mov w21, w0
    ldr w9, [x20, #C_PH]
    cmp w9, #PH_IN
    b.ne 3f
    add x0, x20, #C_TMP                 ; all of it is behind him
    fmov d0, #1.0
    bl Lwhole
    add x0, x20, #C_ST
    add x1, x20, #C_TMP
    mov x2, #WS_SIZE
    bl _memcpy
    add x0, x20, #C_Q
    mov x1, #WQ_SIZE
    bl _bzero
    ldr s0, [x20, #C_WP+WP_RHO]
    fcvt d0, s0
    str d0, [x20, #C_Q+WQ_RHO]
    str xzr, [x20, #C_S0]
    bl Lothers
3:  mov w0, w21
    LEAVE

FN _whx_lift
    ADR x9, hc
    ldr w10, [x9, #C_PH]
    cmp w10, #PH_IN
    b.eq 1f
    ret
1:  ENTER
    mov x19, x0
    mov x20, x9
    bl Lmay
    cbz w0, 9f
    bl Lfree
    mov w9, #1
    str w9, [x20, #C_LIFTED]
    mov w9, #LIFT
    scvtf d0, w9
    str d0, [x19, #PL_POS+8]
    bl Lwalks
    cbz w0, 9f
    ldr w9, [x19, #PL_FLAGS]
    orr w9, w9, #PF_GROUND
    str w9, [x19, #PL_FLAGS]
    ldr w9, [x19, #PL_INPUT]
    bic w9, w9, #IN_JUMP
    str w9, [x19, #PL_INPUT]
    str xzr, [x19, #PL_VEL+8]
9:  LEAVE

.set TK_P, 0
.set TK_V, 32
.set TK_SIZE, 64
FN _whx_tick
    ENTER TK_SIZE
    mov x19, x0
    ADR x20, hc
    ldr w9, [x20, #C_EASE]
    cmp w9, #0
    cset w10, ne
    sub w9, w9, w10
    str w9, [x20, #C_EASE]
    ldp w9, w10, [x20, #C_WAIT]         ; C_LAST
    cmp w9, #0
    cset w11, ne
    sub w9, w9, w11
    cmp w10, #RARELY
    cinc w10, w10, lo
    stp w9, w10, [x20, #C_WAIT]
    ldp s0, s1, [x20, #C_ROLLT]         ; C_ROLLN
    fmov s2, #1.0
    fadd s0, s0, s2
    fcmp s0, s1
    b.lt 1f
    movi d1, #0
1:  stp s0, s1, [x20, #C_ROLLT]
.ifdef HARNESS
    ADR x9, _whx_part
    str wzr, [x9]
.endif
    ldr w9, [x20, #C_PH]
    cmp w9, #PH_IN
    b.eq 5f
    str wzr, [x20, #C_PH]
    bl Lpair
    cbz w0, 9f
    ; his eyes from the centre, and their way
    add x9, x20, #C_WP+WP_CENTRE
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp s3, s4, [x19, #PL_EYE]          ; and PL_EYEPREV
    fcvt d3, s3
    fcvt d4, s4
    add x9, x19, #PL_PREV
    ldp d5, d6, [x9]
    ldr d7, [x9, #16]
    fadd d6, d6, d4
    ldp d16, d17, [x19, #PL_POS]
    ldr d18, [x19, #PL_POS+16]
    fadd d17, d17, d3
    fsub d16, d16, d5
    fsub d17, d17, d6
    fsub d18, d18, d7
    fsub d5, d5, d0
    fsub d6, d6, d1
    fsub d7, d7, d2
    add x9, x20, #C_P0
    stp d5, d6, [x9]
    str d7, [x9, #16]
    add x10, x20, #C_V
    stp d16, d17, [x10]
    str d18, [x10, #16]
    fmul d0, d16, d16
    fmadd d0, d17, d17, d0
    fmadd d0, d18, d18, d0
    mov w9, #256
    scvtf d1, w9
    fcmp d0, d1                         ; a throw across the world is no way through it
    b.gt 2f
    add x0, x20, #C_P0
    add x1, x20, #C_V
    ldr s0, [x20, #C_WP+WP_RHO]
    fcvt d0, s0
    bl _whw_enter
    str d0, [x20, #C_SE]
    fmov d1, #1.0
    fcmp d0, d1
    b.gt 2f
    mov w9, #PH_COMES
    str w9, [x20, #C_PH]
.ifdef HARNESS
    b 10f
.endif
    b 9f
2:  ; has a command put him into it?
    add x9, x20, #C_P0
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x9, #C_V-C_P0]
    ldr d5, [x9, #C_V-C_P0+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [sp, #TK_P]
    str d2, [sp, #TK_P+16]
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    fsqrt d0, d0
    ldr s1, [x20, #C_WP+WP_RHO]
    fcvt d1, s1
    LD d2, Lhair
    fsub d1, d1, d2
    fcmp d0, d1
    b.ge 9f
    stp xzr, xzr, [x19, #PL_VEL]        ; he stands there, and does not fall
    str xzr, [x19, #PL_VEL+16]
    bl Lwalks
    cbz w0, 4f
    ldr d0, [sp, #TK_P]                 ; on his feet he comes in level. At the centre: as if from behind him
    ldr d2, [sp, #TK_P+16]
    fmul d1, d0, d0
    fmadd d1, d2, d2, d1
    ldr s3, [x20, #C_WP+WP_RHO]
    fcvt d3, s3
    fmul d3, d3, d3
    fmov d4, #0.125
    fmul d3, d3, d4
    str xzr, [sp, #TK_P+8]
    fcmp d1, d3
    b.gt 4f
    mov x0, sp
    movi d0, #0
    ldr s1, [x19, #PL_YAW]
    bl _jm_look
    ldr d0, [sp, #TK_P]
    ldr d2, [sp, #TK_P+16]
    fneg d0, d0
    fneg d2, d2
    str d0, [sp, #TK_P]
    str xzr, [sp, #TK_P+8]
    str d2, [sp, #TK_P+16]
4:  mov x0, sp
    bl Lenter
    str xzr, [x20, #C_S0]
    stp xzr, xzr, [sp, #TK_V]
    str xzr, [sp, #TK_V+16]
    b 7f
5:  ; within
    ldr w9, [x20, #C_LIFTED]
    cbz w9, 6f
    bl Lpair
    cbz w0, 8f
    str wzr, [x20, #C_LIFTED]
    bl Lfree
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    add x9, x19, #PL_PREV
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    stp d0, d1, [sp, #TK_V]
    str d2, [sp, #TK_V+16]
    ldr w9, [x20, #C_FREE]
    cbz w9, 7f
    ; nothing slows him, and he can push himself on or back a little
    mov x0, sp                          ; TK_P
    ldp s1, s0, [x19, #PL_YAW]
    bl _jm_look
    ldr w9, [x19, #PL_INPUT]
    ubfx w10, w9, #0, #1                ; IN_FWD
    ubfx w11, w9, #1, #1                ; IN_BACK
    sub w10, w10, w11
    scvtf d3, w10
    LD d4, Lthrust
    fmul d3, d3, d4
    add x9, x20, #C_VEL
    ldp d4, d5, [x9]
    ldr d6, [x9, #16]
    ldp d0, d1, [sp, #TK_P]
    ldr d2, [sp, #TK_P+16]
    fmadd d0, d0, d3, d4
    fmadd d1, d1, d3, d5
    fmadd d2, d2, d3, d6
    stp d0, d1, [x9]
    str d2, [x9, #16]
    stp d0, d1, [sp, #TK_V]
    str d2, [sp, #TK_V+16]
    b 7f
6:  bl Lmay
    cbz w0, 8f
    stp xzr, xzr, [sp, #TK_V]
    str xzr, [sp, #TK_V+16]
7:  add x0, sp, #TK_V
    bl Lquest
    bl Lothers
    str wzr, [x19, #PL_FALL]
    bl _vit_fall_reset
.ifdef HARNESS
    add x0, x20, #C_ST
    add x1, x20, #C_Q
    bl _whw_rate
    fmov d8, d0
    bl Lend
    ldr d1, [x20, #C_ST+WS_L]
    fsub d0, d0, d1
    fneg d1, d1
    fcmp d8, #0.0
    b.eq 9f
    fcsel d0, d0, d1, gt
    fdiv d0, d0, d8
    b 10f
.endif
    b 9f
8:  str wzr, [x20, #C_LIFTED]
    bl Lrelease
9:  LEAVE
.ifdef HARNESS
10: fmov d1, #1.0
    fcmp d0, d1
    b.gt 9b
    fcvt s0, d0
    ADR x9, _whx_part
    str s0, [x9]
    b 9b
.endif

FN _whx_frame
    ADR x9, hc
    ldr w10, [x9, #C_PH]
    ldr w11, [x9, #C_SAVE]
    ADR x12, _whx_view
    ldr w12, [x12]
    orr w10, w10, w11
    orr w10, w10, w12
    cbnz w10, 1f
    mov w0, #0
    ret
1:  ENTER
    mov x19, x0
    ADR x20, hc
    fmov s8, s0
    mov w21, #0
    ldr w9, [x20, #C_PH]
    cbz w9, 2f
    cmp w9, #PH_IN
    b.ne 11f
    bl Lmoved
    cbnz w0, 2f
11: mov w0, #1
    fcvt d0, s8
    bl Lgo
    mov w21, w0
    cbnz w0, 9f
2:  ; so far he sees
    ADR x22, _whx_view
    ldr w23, [x22]
    cbz w23, 4f
    ldr w9, [x20, #C_FRAME]
    add w9, w9, #1
    str w9, [x20, #C_FRAME]
    mov w10, #GROW
    udiv w11, w9, w10
    msub w10, w11, w10, w9
    cbnz w10, 4f
    bl _stream_reach
    ldr w9, [x20, #C_FRAME]
    cmp w0, w23                         ; the next ring is there, or he has waited long enough
    mov w10, #GIVEUP
    ccmp w9, w10, #2, ls
    cinc w23, w23, hs
    sub w10, w1, #1
    cmp w23, w10
    csel w23, w23, wzr, lt
    ADR x9, _dim_player                 ; gone by another way
    ldr w9, [x9]
    ldr w10, [x20, #C_DIM]
    cmp w9, w10
    csel w23, w23, wzr, eq
    str w23, [x22]
4:  ; What both levels hold is written first, then the player: where he is and what he carries are never ahead of what he took it from
    ldr w9, [x20, #C_SAVE]
    cbz w9, 9f
    cmp w9, #2                          ; once begun it is brought to its end, wherever he is
    b.eq 5f
    ldr w10, [x20, #C_PH]               ; it does not begin on his way
    cbnz w10, 9f
    ldp w9, w10, [x20, #C_WAIT]
    cbnz w9, 9f
    cmp w10, #RARELY
    b.lo 9f
    ADR x9, _set_on                     ; all of it at once, of one moment (saveset.s)
    ldr w9, [x9]
    cbnz w9, 6f
    bl _stream_save_async
    ADR x0, _lvl_main
    mov w1, #0
    bl _ew_save
    mov w9, #2
    str w9, [x20, #C_SAVE]
    b 9f
5:  bl _stream_save_status
    mov w22, w0
    bl _ew_status
    cmp w0, #1
    ccmp w22, #1, #4, ne
    b.eq 9f
6:  str wzr, [x20, #C_SAVE]
    str wzr, [x20, #C_LAST]
    mov w21, #2
9:  mov w0, w21
    LEAVE

FN _whx_eye
    ADR x9, hc
    ldr w10, [x9, #C_PH]
    cmp w10, #PH_IN
    b.eq 1f
    ret
1:  ENTER
    mov x19, x0
    mov x20, x9
    mov x21, x1
    fcvt d0, s0
    add x0, x20, #C_TMP
    bl Lwhole
    mov x0, x21
    add x1, x20, #C_TMP
    bl Lplace
    ldp d0, d1, [x20, #C_TMP+WS_N]
    ldr d2, [x20, #C_TMP+WS_N+16]
    ldr d3, [x20, #C_TMP+WS_L]
    ldr s4, [x20, #C_WP+WP_RHO]
    fcvt d4, s4
    fdiv d3, d3, d4
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    fcvt s3, d3
    ADR x9, _wh_at
    stp s0, s1, [x9]
    stp s2, s3, [x9, #8]
    LEAVE

FN _whx_look
    ADR x9, hc
    ADR x10, _whx_hand
    str xzr, [x10]
    ldr w10, [x9, #C_PH]
    cmp w10, #PH_IN
    b.eq 2f
    movi d2, #0
    ldp s3, s4, [x9, #C_ROLLT]
    fcmp s4, #0.0
    b.eq 1f
    fadd s3, s3, s0
    fdiv s3, s3, s4
    fmov s4, #1.0
    fminnm s3, s3, s4
    movi d5, #0
    fmaxnm s3, s3, s5
    fmov s5, #3.0                       ; gently at both ends
    fsub s5, s5, s3
    fsub s5, s5, s3
    fmul s5, s5, s3
    fmsub s5, s5, s3, s4
    ldr s2, [x9, #C_ROLLS]
    fmul s2, s2, s5
1:  ADR x9, _whx_rolled
    str s2, [x9]
    ret
2:  ENTER 32
    mov x19, x0
    mov x20, x9
    fcvt d0, s0
    add x0, x20, #C_TMP
    bl Lwhole
    add x0, x20, #C_TMP+WS_F
    mov x1, x19
    mov x2, sp
    bl _whw_look
    ldp s0, s1, [sp]
    ldr s2, [sp, #8]
    ldp s3, s4, [x19]
    fsub s3, s0, s3
    fsub s4, s1, s4
    ADR x9, _whx_hand
    stp s4, s3, [x9]
    stp s0, s1, [x19]
    ADR x9, _whx_rolled
    str s2, [x9]
    LEAVE

FN _whx_roll
    ADR x9, _whx_rolled
    ldr s0, [x9]
    fcmp s0, #0.0
    b.ne 1f
    ret
1:  ENTER
    mov x19, x0
    fcvt d0, s0
    MOV64 x9, 0x3f91df46a2529d39        ; pi / 180
    fmov d1, x9
    fmul d0, d0, d1
    bl ___sincos_stret
    fcvt s0, d0
    fcvt s1, d1
.irp c, 0, 16, 32, 48
    ldp s2, s3, [x19, #\c]              ; its right and its up
    fmul s4, s2, s1
    fmadd s4, s3, s0, s4
    fmul s5, s3, s1
    fmsub s5, s2, s0, s5
    stp s4, s5, [x19, #\c]
.endr
    LEAVE

; As he is saved he stands beside the ball, clear of the portal's own blocks, which are there again when the world is opened
.set SV_N, 0
.set SV_LOOK, 32
FN _whx_saved
    ADR x9, hc
    ldr w10, [x9, #C_PH]
    cmp w10, #PH_IN
    b.eq 1f
    ret
1:  ENTER 48
    mov x19, x0
    mov x20, x9
    ldr w9, [x20, #C_WP+WP_AXIS]
    cmp w9, #0
    mov w10, #16
    csel w21, w10, wzr, ne              ; across the portal
    add x9, x20, #C_ST+WS_N
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    stp x10, x11, [sp]
    str x12, [sp, #16]
    mov x9, sp
    ldr d0, [x9, x21]
    MOV64 x10, 0x3fe3333333333333       ; 0.6
    fmov d1, x10
    fabs d2, d0
    fcmp d2, d1
    b.ge 2f
    fmov d3, #1.0
    fmsub d4, d1, d1, d3
    fmsub d3, d0, d0, d3
    fdiv d4, d4, d3
    fsqrt d4, d4
    ldp d5, d6, [x9]
    ldr d7, [x9, #16]
    fmul d5, d5, d4
    fmul d6, d6, d4
    fmul d7, d7, d4
    stp d5, d6, [x9]
    str d7, [x9, #16]
    fneg d2, d1
    fcmp d0, #0.0
    fcsel d1, d2, d1, mi
    str d1, [x9, x21]
2:  ldr x22, [x20, #C_WP+WP_OWN]
    str xzr, [x20, #C_WP+WP_OWN]
    bl Lwalks
    mov w1, w0
    mov x0, sp
    bl Lnearest
    str x22, [x20, #C_WP+WP_OWN]
    cbz w0, 3f
    mov x9, sp
    MOV64 x10, 0x3ff0083126e978d5       ; 1.002
    fmov d3, x10
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x9]
    str d2, [x9, #16]
    add x0, x19, #PL_POS
    mov x1, sp
    bl Lat
    b 4f
3:  ldr w9, [x20, #C_WP+WP_AT]
    ldr w10, [x20, #C_WP+WP_AT+4]
    ldr w11, [x20, #C_WP+WP_AT+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x19, #PL_POS]
    str d2, [x19, #PL_POS+16]
4:  ldp x9, x10, [x19, #PL_POS]
    ldr x11, [x19, #PL_POS+16]
    add x12, x19, #PL_PREV
    stp x9, x10, [x12]
    str x11, [x12, #16]
    add x0, x20, #C_ST+WS_F
    add x1, x19, #PL_YAW
    add x2, sp, #SV_LOOK
    bl _whw_look
    ldr x9, [sp, #SV_LOOK]
    str x9, [x19, #PL_YAW]
    add x9, x19, #PL_VEL
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    str wzr, [x19, #PL_FALL]
    LEAVE

FN _whx_light
    ADR x9, hc
    ldp s0, s1, [x0]
    fmaxnm s2, s0, s1                   ; here
    fcmp s2, #0.0
    b.ne 4f
    ldr x10, [x9, #C_LAMP]              ; his eyes are where a hidden block is, or were just now: as it was
    ldr w11, [x9, #C_PH]
    ldr w12, [x9, #C_ROLLN]
    orr w11, w11, w12
    cmp w11, #0
    csel x10, x10, xzr, ne
    str x10, [x0]
    ldp s0, s1, [x0]
    fmaxnm s2, s0, s1
4:  ldr x10, [x0]
    str x10, [x9, #C_LAMP]
    ldr w10, [x9, #C_EASE]
    cbz w10, 3f
    ldr s3, [x9, #C_FROM]
    ucvtf s4, w10
    mov w10, #EASE
    ucvtf s5, w10
    fdiv s4, s4, s5
    fsub s3, s3, s2
    fmadd s3, s3, s4, s2                ; now
    fcmp s3, s2
    b.gt 1f
    fminnm s0, s0, s3
    fminnm s1, s1, s3
    b 2f
1:  fcmp s0, s1                         ; the brighter one more so
    fcsel s4, s3, s0, ge
    fcsel s1, s1, s3, ge
    fmov s0, s4
2:  stp s0, s1, [x0]
    ret
3:  str s2, [x9, #C_LIGHT]
    ret

FN _wh_holds
    ADR x9, hc
    ldr w9, [x9, #C_PH]
    cbz w9, 1f
    mov w0, #1
    ret
1:  ENTER WP_SIZE
    mov x19, x0
    mov x0, sp
    bl _wh_pair
    cbz w0, 8f
    bl Lmay
    cbz w0, 8f
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    bl _wh_hides                        ; in this portal and not in another one
    LEAVE
8:  mov w0, #0
    LEAVE

; _whx_command(cstr line) -> w0 1: it was /wormhole. "/wormhole throat N" makes the throat N radii long from now on, also in the next game (the
; option horizonWormholeThroat, hundredths). Who is within stays at the same part of the way
.set CM_TEXT, 32
.set CM_SIZE, 32+128
FN _whx_command
    ENTER CM_SIZE
    mov x19, x0
    bl _wh_on
    cbz w0, 8f
    mov x0, x19
    CSTR x1, "/wormhole"
    mov x2, #9
    bl _strncmp
    cbnz w0, 8f
    ldrb w9, [x19, #9]
    cbz w9, 3f
    cmp w9, #' '
    b.ne 8f
    add x19, x19, #10
    mov x0, x19
    CSTR x1, "throat"
    mov x2, #6
    bl _strncmp
    cbnz w0, 3f
    ldrb w9, [x19, #6]!
    cbz w9, 5f                          ; how long is it?
    cmp w9, #' '
    b.ne 3f
    mov x0, x19
    add x1, sp, #16
    bl _strtod
    ldr x9, [sp, #16]
    cmp x9, x19
    b.eq 3f
    ldrb w9, [x9]
    cbnz w9, 3f
    movi d1, #0
    fcmp d0, d1
    b.lt 3f
    mov w9, #32
    scvtf d1, w9
    fcmp d0, d1
    b.gt 3f                             ; or no number
    b.vs 3f
    mov w9, #100
    scvtf d1, w9
    fmul d0, d0, d1
    fcvtas w21, d0
    cmp w21, #1
    csinc w21, w21, wzr, hi
    scvtf d0, w21
    fdiv d0, d0, d1
    fmov d1, #0.5
    fmul d0, d0, d1
    fcvt s8, d0
    bl _wh_length
    fcvt d9, s0
    fcvt d10, s8
    fmov s0, s8
    bl _wh_set_length
    ADR x20, hc
    ldr w9, [x20, #C_PH]
    cmp w9, #PH_IN
    b.ne 4f
    ldr d0, [x20, #C_ST+WS_L]
    fdiv d0, d0, d9
    fmul d0, d0, d10
    str d0, [x20, #C_ST+WS_L]
4:  GOT x9, _ui
    ldr x22, [x9, #UI_OPT]
    cbz x22, 5f
    CSTR x0, "horizonWormholeThroat"
    bl _opt_find
    tbnz w0, #31, 5f
    mov w1, w0
    mov x0, x22
    mov x2, x21
    bl _opt_set_i
    bl _cl_save_options
5:  bl _wh_length
    fcvt d0, s0
    fadd d0, d0, d0
    str d0, [sp]
    add x0, sp, #CM_TEXT
    mov x1, #128
    CSTR x2, "The wormhole's throat is %.4g radii long"
    bl _snprintf
    b 7f
3:  add x0, sp, #CM_TEXT
    mov x1, #128
    CSTR x2, "/wormhole throat <length in radii, 0 to 32>"
    bl _snprintf
7:  add x0, sp, #CM_TEXT
    MOV32 w1, 0xffffff
    bl _gc_chat
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
