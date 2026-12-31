; Player physics: exact box collision with step-up, and the 20 Hz movement tick.
; Follows Horizon's movement.rs, living_air.rs, living_motion.rs, living_fluid.rs, edge_backoff.rs
; and motion.rs, climbing.rs, block_collision.rs and powder_snow_collision.rs, pose.rs, sprint.rs, swimming.rs and
; motion/fluids.rs, entity_fluid.rs, movement_support.rs, motion/environment.rs bubble_column_inside. movement_restitution.rs,
; and entities.rs slime_step_on_scale. Not done: the bubbles on top of a column.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

; Private state in the unused high bits of PL_FLAGS
.set PFX_MINOR, 1 << 20             ; the last wall hit was a graze, which keeps a sprint
.set DELAY_BIT, 16                  ; 4 bits: ticks until a held jump may jump again
.set PFX_CLIMB, 1 << 21             ; a climbable block ended the fall before this tick's move. vitals.s reads it
.set STUCK_BIT, 22                  ; 2 bits: what slows the next move: 1 powder snow, 2 cobweb, 3 berry bush
.set SNOW_BIT, 24                   ; touched powder snow in the last tick (Entity.isInPowderSnow)
; For everyone, also as PF_LOW and PF_SWIM in contract.inc
.set LOW_BIT, 25                    ; the box is 0.6 high and the eyes 0.4: swimming, crawling
.set SWIM_BIT, 26                   ; Entity.isSwimming
.set GLIDE_BIT, 27                  ; shared flag 7: gliding with an elytra
.set ENDING_BIT, 28                 ; glide_ending: what ended the glide was seen in the last tick, the next one clears it
.set JUMPED_BIT, 30                 ; the jump key in the last tick (was_jumping)
.set UNDER_BIT, 29                  ; the eyes were in water when this tick began (LocalPlayer.isUnderWater a tick later)
.set SHIFT_BIT, 31                  ; the sneak key in the last tick (isShiftKeyDown)
.set POSE_LOW, 1 << LOW_BIT

; The end of PL, zero after _player_init
.set PL_GLIDEBITS, 141              ; u8 1 flying when the last tick ended, 2 this tick's glide keeps the fall at 1 (vitals.s), and
.set GB_HONEY, 4                    ; it slid down honey
.set GB_SHELF, 8                    ; bounced off a shelf mushroom
.set GB_SOUL, 16                    ; ended over a #soul_speed_blocks (glide.s)
.set GB_LANDED, 32                  ; landed from a fall
.set GB_WEAVE, 64                   ; touched its last cobweb with the effect Weaving
.set PL_GLIDETICKS, 142             ; u16 LivingEntity.fallFlyTicks
.set PL_POSE, 140                   ; u8 Pose.id: 0 standing, 1 gliding, 3 swimming or crawling, 4 spinning, 5 crouching. pose.rs

; What player.s knows about a block state, 16 bits each
.set PC_CLIMB, 1                    ; #minecraft:climbable
.set PC_SCAF, 2                     ; scaffolding
.set PC_SNOW, 4                     ; powder snow
.set PC_WEB, 8                      ; cobweb
.set PC_BERRY, 16                   ; sweet berry bush
.set PC_LADDER, 32                  ; a ladder
.set PC_TRAP, 64                    ; an open trapdoor
.set PC_BOTTOM, 128                 ; scaffolding that hangs over nothing: distance not 0, bottom=true
.set PC_BUBBLE, 1 << 10             ; a bubble column
.set PC_DRAG, 1 << 11               ; one that drags down: drag=true
.set PC_WATER, 1 << 12              ; the block water itself
.set PC_BOUNCY, 1 << 13            ; throws back whoever lands on it, _blk_bounce
.set PC_HONEY, 1 << 14              ; a honey block
.set PC_SOUL, 1 << 15               ; #minecraft:soul_speed_blocks
.set PC_SPECIAL, PC_SNOW | PC_WEB | PC_BERRY | PC_BUBBLE | PC_HONEY    ; what Linside looks for
.set PC_FACE, 8                     ; 2 bits: facing of a ladder or trapdoor: north south west east
.set FEET_SLOT, 36                  ; IV slot of the boots

; Game mode 3, GameType in crates/horizon-core/src/game_mode.rs. contract.inc may not have it yet.
.set MODE_SPECTATOR, 3

; f32 flying speed of a spectator, which the wheel changes (Abilities.flyingSpeed). Everyone else flies at 0.05.
; crates/horizon-client/src/motion/player_init.rs, crates/horizon-client-input/src/mouse.rs
.globl _player_fly_speed
.section __DATA,__data
.p2align 2
_player_fly_speed: .long 0x3d4ccccd     ; 0.05

; The attribute scale by which the last move looked for the block that carries the player: until the next move that block stays
; (ground_support.rs), also when the scale has changed since
.p2align 3
Lscale_was: .double 1.0

; IV* the player wears its boots from, or NULL for none: leather boots walk on powder snow
.globl _player_inv
.p2align 3
_player_inv: .quad 0
; What an item in use does to walking: fn() -> w0 0 none in use, else bit 0, and bit 1 when it rules out starting a
; sprint; s0 the share of the speed it leaves. Bit 2: no sprint is possible at all, too hungry or blind
; (LocalPlayer.isSprintingPossible). NULL: never any. Asked once a tick. survive.s Luse_slow
.globl _player_use_fn
_player_use_fn: .quad 0
.globl _player_spin                     ; i32*, the ticks left of a Riptide spin, or 0. itemuse.s
_player_spin: .quad 0
.globl _player_glide_fn                 ; glide.s _glide_fn, or 0: nobody glides
_player_glide_fn: .quad 0
.globl _player_end_fn                   ; fn(PL*) at the end of _player_tick, PL_PREV still where it began. glide.s _soul_tick
_player_end_fn: .quad 0
; What effects, equipment and commands do to the movement, MV_* below. fn(PL*) fills it once a tick; without one it stays as
; it is here. glide.s _move_fx
.globl _player_fx_fn, _player_fx
_player_fx_fn: .quad 0
_player_fx:
    .double 1.0                         ; MV_SPEED
    .double 0.0                         ; MV_ADD
    .long -1, -1                        ; MV_JUMP, MV_LEVIT
    .long 0                             ; MV_BITS
    .float 0.0                          ; MV_WATER
.set MV_SPEED, 0                        ; f64 what multiplies the attribute movement_speed besides a sprint
.set MV_ADD, 8                          ; f64 what is added to its base of 0.1f before that
.set MV_JUMP, 16                        ; i32 amplifier of Jump Boost, or -1
.set MV_LEVIT, 20                       ; i32 amplifier of Levitation, or -1
.set MV_BITS, 24                        ; u32 MVB_*
.set MV_WATER, 28                       ; f32 the attribute water_movement_efficiency: Depth Strider
.set MVB_SLOWFALL, 1
; The attributes that change how the player moves and how large they are, f64. attrwire.s writes a server's; else they stay
.globl _player_attr
.p2align 3
_player_attr:
    .quad 0x3fe3333340000000                ; 0.6f
    .double 0.08
    .quad 0x3fdae147a0000000                ; 0.42f
    .double 1.0
    .quad 0x3fd3333340000000                ; 0.3f
    .double 1.0, 1.0, 0.0
    .quad 0x7ff8000000000000
    .double 0.0
.set PA_STEP, 0                         ; step_height
.set PA_GRAVITY, 8
.set PA_JUMP, 16                        ; jump_strength
.set PA_SCALE, 24
.set PA_SNEAK, 32                       ; sneaking_speed
.set PA_FRICTION, 40                    ; friction_modifier
.set PA_DRAG, 48                        ; air_drag_modifier
.set PA_SOUL, 56                        ; movement_efficiency: what soul sand and honey no longer take
.set PA_WATER, 64                       ; water_movement_efficiency, NaN: MV_WATER
.set PA_BOUNCE, 72                      ; bounciness
.set MVB_DOLPHIN, 2                     ; Dolphin's Grace
.set MVB_FASTLAVA, 4                    ; lava flows as fast as in the nether
.set MVB_WEAVE, 8                       ; Weaving
; Where a fluid block pushes: fn(w0 x, w1 y, w2 z, x3 double out[3]), a direction of length 1 or zeros. NULL: nothing flows
.globl _player_flow_fn
_player_flow_fn: .quad 0
; The table of PC_* bits by state, made on first use, and the item id of leather boots
Lpc:        .quad 0
Lbounce:    .quad 0                 ; the pack's mcasm/bounce: {u32 block, f32 restitution, f32 share taken off the fall}
Lbounce_n:  .long 0
Lslime:     .long -1                ; block ids
Lshelf:     .long -1
Lpc_boots:  .long -1

.set PLAYER_REACH, 6                ; blocks per axis and tick; vanilla falls at most 3.92
.set MAX_BOXES, 640                 ; cells of the player box swept by PLAYER_REACH: 8 * 10 * 8

; f64 of the f32 literals where Rust writes f64::from(x_f32)
.section __TEXT,__const
.p2align 3
Leps:       .double 1.0e-7
Lstep:      .quad 0x3fe3333340000000    ; 0.6f, the step height
Lbelow:     .quad 0x3ee4f8b580000000    ; 1.0e-5f
Lhalf:      .quad 0x3fd3333340000000    ; 0.3f, half the player's width
Lstand:     .quad 0x3ffcccccc0000000    ; 1.8f
Lgravity:   .double 0.08
Lslowfall:  .double 0.01                ; effective_gravity with Slow Falling
Lwaterflow: .double 0.014               ; motion/fluids.rs flow_scale
Llavaflow:  .quad 0x3f631d5acb6f4651    ; 0.0023333333333333335
Lfastlava:  .double 0.007
Lweak:      .quad 0x3f726e978d4fdf3c    ; 0.0045000000000000005, the least a current pushes one who stands
Lminus003:  .double -0.003
L0003:      .double 0.003
L0005:      .double 0.005
Lsupport_y: .quad 0x3fe0000220000000    ; 0.500001f, MOVEMENT_SUPPORT_OFFSET
Lfar2:      .double 0.9999800001005053  ; 0.9999900000002526 squared, block_contact.rs moved_far
L1p8:       .double 1.8
L07:        .double 0.7
L09d:       .double 0.9
L03d:       .double 0.3
L003:       .double 0.03
Ltiny_xz:   .double 9.0e-6
Ltiny_y:    .double 0.003
Lminus05:   .double -0.5
Lminor_cos: .quad 0x3fefb046a94544c0    ; cos(0.13962634f), 8 degrees
L005:       .double 0.05
L02:        .double 0.2
Lflight_keep: .double 0.6
L04:        .double 0.4
L006:       .double 0.06
L0085:      .double 0.085
L01:        .double 0.1
Lminus02:   .double -0.2
Ldeflate:   .double 0.001
Lfoot:      .double 1.0e-6
Lsafe_fall: .double 2.9999              ; 3 blocks, less the rounding of an f32 fall distance
Lclimb:     .quad 0x3fc3333340000000    ; 0.15f, ClimbMotion::VANILLA
Lsnowtop:   .quad 0x3fecccccc0000000    ; 0.9f
Linset:     .double 1.0e-5              ; checkInsideBlocks shrinks the box by this
; By STUCK_BIT's number, x y z: powder_snow_inside, web_inside, sweet_berry_bush_inside
Lstuck:     .quad 0x3fecccccc0000000, 0x3ff8000000000000, 0x3fecccccc0000000    ; 0.9f, 1.5, 0.9f
            .quad 0x3fd0000000000000, 0x3fa99999a0000000, 0x3fd0000000000000    ; 0.25, 0.05f, 0.25
            .quad 0x3fe99999a0000000, 0x3fe8000000000000, 0x3fe99999a0000000    ; 0.8f, 0.75, 0.8f
            .double 0.5, 0.25, 0.5                                              ; a cobweb with Weaving
L02f:       .quad 0x3fc99999a0000000    ; 0.2f, LEGACY_SUPPORT_OFFSET
L008:       .double 0.08                ; honey_block_inside
Lminus008:  .double -0.08
Lminus013:  .double -0.13
Lminus005:  .double -0.05
Lhoneytop:  .double 0.9375
Lhoneyhalf: .double 0.4375
; Shapes that depend on who asks
Lbox_full:  .double 0, 0, 0, 1, 1, 1
Lbox_snow:  .quad 0, 0, 0, 0x3ff0000000000000, 0x3fecccccc0000000, 0x3ff0000000000000   ; 0.9f high
Lbox_low:   .double 0, 0, 0, 1, 0.125, 1
Lbox_scaf:  .double 0, 0.875, 0, 1, 1, 1            ; the plate and its four legs
            .double 0, 0, 0, 0.125, 1, 0.125
            .double 0.875, 0, 0, 1, 1, 0.125
            .double 0.875, 0, 0.875, 1, 1, 1
            .double 0, 0, 0.875, 0.125, 1, 1
Lpn_scaf:   .asciz "minecraft:scaffolding"
Lpn_snow:   .asciz "minecraft:powder_snow"
Lpn_web:    .asciz "minecraft:cobweb"
Lpn_berry:  .asciz "minecraft:sweet_berry_bush"
Lpn_ladder: .asciz "minecraft:ladder"
Lpn_bubble: .asciz "minecraft:bubble_column"
Lpn_water:  .asciz "minecraft:water"
Lpn_honey:  .asciz "minecraft:honey_block"
.p2align 3
.section __DATA,__const
.p2align 3
Lpc_names:  .quad Lpn_scaf, PC_SCAF, Lpn_snow, PC_SNOW, Lpn_web, PC_WEB, Lpn_berry, PC_BERRY, Lpn_ladder, PC_LADDER, Lpn_bubble, PC_BUBBLE, Lpn_water, PC_WATER, Lpn_honey, PC_HONEY, 0, 0
.comm _wh_in, 4, 2                      ; whcross.s: u32 1 within a wormhole's throat
.text

; d = a double constant above. Clobbers x17.
.macro LITD d, name
    adrp x17, \name@PAGE
    ldr \d, [x17, \name@PAGEOFF]
.endm
; s = a float constant. Clobbers w17.
.macro LITS s, bits
    MOV32 w17, \bits
    fmov \s, w17
.endm
; d = (double)(float constant). Clobbers w17.
.macro LITSD n, bits
    MOV32 w17, \bits
    fmov s\n, w17
    fcvt d\n, s\n
.endm
; s = a float in memory. Clobbers x17.
; d = one of _player_attr. Clobbers x17
.macro ATTR d, off
    adrp x17, _player_attr@PAGE
    add x17, x17, _player_attr@PAGEOFF
    ldr \d, [x17, #\off]
.endm
; d = d times the attribute scale, in f32 as Pose::dimensions. Clobbers d_t and x17
.macro SCALED d, t
    ATTR d\t, PA_SCALE
    fcvt s\t, d\t
    fcvt s\d, d\d
    fmul s\d, s\d, s\t
    fcvt d\d, s\d
.endm
; d = the attribute step_height, an f32
.macro STEPHEIGHT d
    ATTR d\d, PA_STEP
    fcvt s\d, d\d
    fcvt d\d, s\d
.endm
.macro LITS_AT s, name
    adrp x17, \name@PAGE
    ldr \s, [x17, \name@PAGEOFF]
.endm
.set F_0_02,  0x3ca3d70a
.set F_0_026, 0x3cd4fdf3            ; 0.025999999
.set F_0_04,  0x3d23d70a
.set F_0_05,  0x3d4ccccd
.set F_0_1,   0x3dcccccd
.set F_0_13,  0x3e051eb9            ; 0.1f * 1.3, walking speed while sprinting
.set F_0_216, 0x3e5d2f1c            ; 0.21600002
.set F_0_3,   0x3e99999a
.set F_0_42,  0x3ed70a3d
.set F_0_546, 0x3f0bc6a9            ; 0.54600006
.set F_0_6,   0x3f19999a
.set F_0_8,   0x3f4ccccd
.set F_0_9,   0x3f666666
.set F_0_91,  0x3f68f5c3
.set F_0_96,  0x3f75c28f
.set F_0_98,  0x3f7ae148
.set F_LOWEYE, 0x3ecccccd           ; 0.4
.set F_1_27,  0x3fa28f5c
.set F_1_62,  0x3fcf5c29
.set F_1EM5,  0x3727c5ac
.set F_SUPPORT, 0x3f000011          ; 0.500001
.set F_RAD,   0x3c8efa35            ; degrees to radians

; Branch to \to unless box [\b] and box [\q] overlap by more than nothing on every axis.
; NaN never overlaps. Clobbers d16-d21, d24-d29.
.macro MISS b, q, to
    ldp d16, d17, [\q]
    ldp d18, d19, [\q, #16]
    ldp d20, d21, [\q, #32]
    ldp d24, d25, [\b]
    ldp d26, d27, [\b, #16]
    ldp d28, d29, [\b, #32]
    fcmp d16, d27
    b.pl \to
    fcmp d19, d24
    b.le \to
    fcmp d17, d28
    b.pl \to
    fcmp d20, d25
    b.le \to
    fcmp d18, d29
    b.pl \to
    fcmp d21, d26
    b.le \to
.endm
; Aabb::expand_towards on one axis. \t is scratch.
.macro EXPAND lo, hi, v, t
    fcmp \v, #0.0
    fadd \t, \lo, \v
    fcsel \lo, \t, \lo, mi
    fadd \t, \hi, \v
    fcsel \hi, \t, \hi, gt
.endm

; ---------------------------------------------------------------------------------------------
; Exact collision
; ---------------------------------------------------------------------------------------------

; Lresolve(double out[3], box[6], move[3], boxes, w4 n, x5 query box or 0)
; resolve_shape_movement over the boxes that overlap the query (all of them without one): Y first,
; then the larger horizontal axis. No boxes leave the move as it is, signed zeros included.
; Leaf. out may alias move.
Lresolve:
    sub sp, sp, #48
    ldp d2, d3, [x2]                ; [sp] result, [sp, #24] move
    ldr d4, [x2, #16]
    stp xzr, xzr, [sp]
    str xzr, [sp, #16]
    stp d2, d3, [sp, #24]
    str d4, [sp, #40]
    mov w11, w4
    mov x9, x3
    cbz w11, 8f
    cbz x5, 2f
1:  MISS x9, x5, 9f                 ; is there any box at all?
    b 2f
9:  add x9, x9, #48
    subs w11, w11, #1
    b.ne 1b
8:  stp d2, d3, [x0]
    str d4, [x0, #16]
    add sp, sp, #48
    ret

2:  LITD d0, Leps
    fneg d1, d0
    fabs d2, d2
    fabs d4, d4
    fcmp d2, d4
    MOV32 w6, 0x020001              ; axis order from the low byte: Y, X, Z
    mov w7, #0x000201               ; or Y, Z, X
    csel w15, w7, w6, mi
    mov w8, #3

3:  and x10, x15, #0xff             ; axis i, then p and q, the two others
    lsr w15, w15, #8
    add x7, sp, #24
    ldr d3, [x7, x10, lsl #3]
    fcmp d3, #0.0
    b.eq 7f
    add x12, x10, #1
    cmp x12, #3
    csel x12, xzr, x12, eq
    add x13, x12, #1
    cmp x13, #3
    csel x13, xzr, x13, eq
    add x14, x1, #24                ; the moved box, grown inwards by epsilon where compared
    mov x7, sp
    ldr d2, [x7, x12, lsl #3]
    ldr d4, [x1, x12, lsl #3]
    ldr d5, [x14, x12, lsl #3]
    fadd d4, d4, d2
    fadd d5, d5, d2
    fadd d4, d4, d0
    fsub d5, d5, d0
    ldr d2, [x7, x13, lsl #3]
    ldr d6, [x1, x13, lsl #3]
    ldr d7, [x14, x13, lsl #3]
    fadd d6, d6, d2
    fadd d7, d7, d2
    fadd d6, d6, d0
    fsub d7, d7, d0
    ldr d2, [x7, x10, lsl #3]
    ldr d22, [x1, x10, lsl #3]
    ldr d23, [x14, x10, lsl #3]
    fadd d22, d22, d2
    fadd d23, d23, d2
    fadd d30, d22, d0
    fsub d31, d23, d0

    mov x9, x3
    mov w11, w4
    ; collide_single_box for each box in turn
4:  cbz x5, 5f
    MISS x9, x5, 6f
5:  fabs d2, d3
    fcmp d2, d0
    b.pl 1f
    movi d3, #0                     ; less than epsilon left and another box to pass
    b 2f
1:  add x14, x9, #24
    ldr d16, [x9, x12, lsl #3]
    ldr d17, [x14, x12, lsl #3]
    fcmp d4, d17
    b.pl 6f
    fcmp d5, d16
    b.mi 6f
    ldr d16, [x9, x13, lsl #3]
    ldr d17, [x14, x13, lsl #3]
    fcmp d6, d17
    b.pl 6f
    fcmp d7, d16
    b.mi 6f
    ldr d16, [x9, x10, lsl #3]
    ldr d17, [x14, x10, lsl #3]
    fcmp d3, #0.0
    b.gt 1f
    b.pl 6f
    fcmp d30, d17                   ; moving down the axis: the box's upper face stops us
    b.mi 6f
    fsub d18, d17, d22
    fcmp d18, d0
    b.hi 6f
    fmax d3, d3, d18
    b 6f
1:  fcmp d31, d16                   ; moving up the axis: its lower face
    b.pl 6f
    fcmp d31, d17
    b.pl 6f
    fsub d18, d16, d23
    fcmp d18, d1
    b.lt 6f
    fmin d3, d3, d18
6:  add x9, x9, #48
    subs w11, w11, #1
    b.ne 4b
2:  mov x7, sp
    str d3, [x7, x10, lsl #3]
7:  subs w8, w8, #1
    b.ne 3b
    ldp d2, d3, [sp]
    ldr d4, [sp, #16]
    b 8b

; _phys_collide(double out[3], const double box[6], const double move[3], const double *boxes, w4 n)
FN _phys_collide
    mov x5, #0
    b Lresolve

; _phys_step(double out[3], const double box[6], const double move[3], const double *boxes, w4 n,
; w5 on_ground): the same with a step of up to 0.6f when a wall stopped a grounded or landing box.
.set ST_QUERY, 0
.set ST_RES, 48
.set ST_CAND, 72
.set ST_MOVE, 96
.set ST_BOX, 120
.set ST_STEP, 176
FN _phys_step
    LITD d0, Lstep
; Lstep_by(as _phys_step, d0 the step height)
Lstep_by:
    ENTER 192
    str d0, [sp, #ST_STEP]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov w23, w4
    mov w24, w5
    ldp d8, d9, [x21]
    ldr d10, [x21, #16]
    stp d8, d9, [sp, #ST_RES]
    str d10, [sp, #ST_RES+16]
    fmul d0, d8, d8
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcmp d0, #0.0
    b.eq 1f                         ; also when the squares underflow
    ldp d0, d1, [x20]
    ldp d2, d3, [x20, #16]
    ldp d4, d5, [x20, #32]
    EXPAND d0, d3, d8, d6
    EXPAND d1, d4, d9, d6
    EXPAND d2, d5, d10, d6
    stp d0, d1, [sp, #ST_QUERY]
    stp d2, d3, [sp, #ST_QUERY+16]
    stp d4, d5, [sp, #ST_QUERY+32]
    add x0, sp, #ST_RES
    mov x1, x20
    mov x2, x21
    mov x3, x22
    mov w4, w23
    add x5, sp, #ST_QUERY
    bl Lresolve
1:  ldp d11, d12, [sp, #ST_RES]
    ldr d13, [sp, #ST_RES+16]
    fcmp d9, d12                    ; landed = the fall was cut short
    cset w25, ne
    fcmp d9, #0.0
    cset w9, mi
    and w25, w25, w9
    orr w9, w25, w24
    cbz w9, 9f
    fcmp d8, d11
    b.ne 2f
    fcmp d10, d13
    b.eq 9f

    ; Try again from the height we landed at, over every edge height within reach
2:  ldp d0, d1, [x20]
    ldp d2, d3, [x20, #16]
    ldp d4, d5, [x20, #32]
    cbz w25, 3f
    movi d6, #0
    fadd d0, d0, d6
    fadd d1, d1, d12
    fadd d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d12
    fadd d5, d5, d6
3:  stp d0, d1, [sp, #ST_BOX]
    stp d2, d3, [sp, #ST_BOX+16]
    stp d4, d5, [sp, #ST_BOX+32]
    fmov d14, d1                    ; feet
    ldr d7, [sp, #ST_STEP]
    EXPAND d0, d3, d8, d6
    fadd d4, d4, d7
    EXPAND d2, d5, d10, d6
    cbnz w25, 4f
    LITD d7, Lbelow
    fsub d1, d1, d7
4:  stp d0, d1, [sp, #ST_QUERY]
    stp d2, d3, [sp, #ST_QUERY+16]
    stp d4, d5, [sp, #ST_QUERY+32]
    stp d8, d9, [sp, #ST_MOVE]
    str d10, [sp, #ST_MOVE+16]
    fmul d0, d11, d11
    fmul d1, d13, d13
    fadd d15, d0, d1                ; distance to beat
    fcvt s9, d12                    ; the height already reached

    ; Sorted, distinct candidates without a list: each round finds the smallest one above the last.
    ; The order is that of the float bits as signed integers (nothing below -0.0 gets this far).
    mov x26, #-0x100000000
5:  mov x10, #0x100000000
    mov x9, x22
    mov w11, w23
    ldr d7, [sp, #ST_STEP]
    fcvt s7, d7
    add x12, sp, #ST_QUERY
    cbz w11, 9f
6:  MISS x9, x12, 7f
    ldr d0, [x9, #8]
    ldr d1, [x9, #32]
    mov w13, #2
1:  fsub d2, d0, d14
    fcvt s2, d2
    fcmp s2, #0.0
    b.mi 2f
    fcmp s2, s9
    b.eq 2f
    fcmp s2, s7
    b.gt 7f                         ; the box's upper edge is higher still
    fmov w14, s2
    fcmp s2, s2
    b.vc 3f
    MOV32 w14, 0x7fc00000
3:  sxtw x14, w14
    cmp x14, x26
    ccmp x14, x10, #0, gt
    csel x10, x14, x10, lt
    ; ccmp's #0 leaves N == V, so 'lt' is false when the first test failed
2:  fmov d0, d1
    subs w13, w13, #1
    b.ne 1b
7:  add x9, x9, #48
    subs w11, w11, #1
    b.ne 6b
    mov x9, #0x100000000
    cmp x10, x9
    b.eq 9f                         ; none left
    mov x26, x10
    fmov s0, w10
    fcvt d0, s0
    str d0, [sp, #ST_MOVE+8]
    add x0, sp, #ST_CAND
    add x1, sp, #ST_BOX
    add x2, sp, #ST_MOVE
    mov x3, x22
    mov w4, w23
    add x5, sp, #ST_QUERY
    bl Lresolve
    ldp d0, d1, [sp, #ST_CAND]
    ldr d2, [sp, #ST_CAND+16]
    fmul d3, d0, d0
    fmul d4, d2, d2
    fadd d3, d3, d4
    fcmp d3, d15
    b.le 5b
    ldr d3, [x20, #8]
    fsub d3, d3, d14
    fsub d12, d1, d3
    fmov d11, d0                    ; subtracting 0.0 changes nothing, not even -0.0
    fmov d13, d2
9:  stp d11, d12, [x19]
    str d13, [x19, #16]
    LEAVE

; ---------------------------------------------------------------------------------------------
; World queries. All take their boxes by pointer and follow the C convention.
; ---------------------------------------------------------------------------------------------

; Lpc_init(): the table of PC_* bits by state and the boots' item id, by name from the open pack.
; crates/horizon-world/src/climbing.rs ClimbingRegistry::new; trapdoors by their class as motion.rs
; trapdoor_blocks does. Without a pack nothing is made and every block is an ordinary one.
Lpc_init:
    ENTER 32
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    cbz x0, 99f
    mov x20, x0                     ; ST records
    ldr x9, [sp]
    mov x10, #ST_SIZE
    udiv x21, x9, x10               ; how many
    mov x0, x21
    mov w1, #2
    bl _calloc
    cbz x0, 99f
    mov x19, x0
    mov w0, #SEC_BLOCKS
    add x1, sp, #8
    bl _pack_sec
    mov x22, x0                     ; BK records
    ldr x9, [sp, #8]
    lsr x23, x9, #6
    ADR x24, Lpc_names
1:  ldp x0, x25, [x24], #16
    cbz x0, 2f
    bl _blk_find
    tbnz w0, #31, 1b
    bl Lpc_or
    b 1b
2:  CSTR x0, "mcasm/bounce"
    add x1, sp, #16
    bl _json_file
    cbz x0, 21f                     ; an older pack: nothing bounces
    mov x24, x0
    ldr x9, [sp, #16]
    mov x10, #12
    udiv x26, x9, x10
    ADR x9, Lbounce
    str x24, [x9]
    str w26, [x9, #8]
    mov w25, #PC_BOUNCY
20: cbz w26, 21f
    ldr w0, [x24], #12
    bl Lpc_or
    sub w26, w26, #1
    b 20b
21: CSTR x0, "minecraft:slime_block"
    bl _blk_find
    ADR x9, Lslime
    str w0, [x9]
    CSTR x0, "minecraft:shelf_mushroom"
    bl _blk_find
    ADR x9, Lshelf
    str w0, [x9]
    CSTR x1, "minecraft:soul_speed_blocks"
    mov w0, #0                      ; tags of blocks
    bl _tag_find
    mov w26, w0
    mov w24, #0
22: cmp w24, w23
    b.hs 23f
    mov w0, w26
    mov w1, w24
    bl _tag_has
    mov w25, #PC_SOUL
    cbz w0, 24f
    mov w0, w24
    bl Lpc_or
24: add w24, w24, #1
    b 22b
23: mov w0, #0
    CSTR x1, "minecraft:climbable"
    bl _tag_find
    mov w26, w0
    mov w24, #0
3:  cmp w24, w23
    b.hs 5f
    mov w0, w26
    mov w1, w24
    bl _tag_has
    mov w25, #PC_CLIMB
    cbz w0, 4f
    mov w0, w24
    bl Lpc_or
4:  add x9, x22, x24, lsl #6        ; TrapDoorBlock and WeatheringCopperTrapDoorBlock
    ldr w0, [x9, #BK_CLASS]
    bl _pack_str
    CSTR x1, "TrapDoorBlock"
    bl _strstr
    mov w25, #PC_TRAP
    cbz x0, 41f
    mov w0, w24
    bl Lpc_or
41: add w24, w24, #1
    b 3b
    ; what the properties decide
5:  mov w24, #0
6:  cmp w24, w21
    b.hs 9f
    ldrh w25, [x19, w24, uxtw #1]
    mov w9, #(PC_TRAP | PC_LADDER | PC_SCAF | PC_BUBBLE)
    tst w25, w9
    b.eq 8f
    tbz w25, #10, 60f               ; PC_BUBBLE
    CSTR x1, "drag"
    bl Lpc_prop
    cmp w0, #'t'
    b.ne 8f
    orr w25, w25, #PC_DRAG
    b 7f
60:
    tst w25, #PC_SCAF
    b.eq 61f
    CSTR x1, "distance"
    bl Lpc_prop
    cmp w0, #'0'
    b.eq 8f
    CSTR x1, "bottom"
    bl Lpc_prop
    cmp w0, #'t'
    b.ne 8f
    orr w25, w25, #PC_BOTTOM
    b 7f
61: tst w25, #PC_TRAP
    b.eq 62f
    CSTR x1, "open"
    bl Lpc_prop
    cmp w0, #'t'
    b.eq 62f
    bic w25, w25, #PC_TRAP
    b 7f
62: CSTR x1, "facing"
    bl Lpc_prop
    mov w9, #0
    cmp w0, #'s'
    csinc w9, w9, wzr, ne           ; south 1
    mov w10, #2
    cmp w0, #'w'
    csel w9, w10, w9, eq
    mov w10, #3
    cmp w0, #'e'
    csel w9, w10, w9, eq
    orr w25, w25, w9, lsl #PC_FACE
7:  strh w25, [x19, w24, uxtw #1]
8:  add w24, w24, #1
    b 6b
9:  CSTR x0, "minecraft:leather_boots"
    bl _item_find
    ADR x9, Lpc_boots
    str w0, [x9]
    ADR x9, Lpc
    stlr x19, [x9]
99: LEAVE
; block w0's states |= w25. Uses x19 table, x21 states, x22 BK records
Lpc_or:
    add x9, x22, x0, lsl #6
    ldp w10, w11, [x9, #BK_FIRST]
1:  cbz w11, 2f
    cmp w10, w21
    b.hs 2f
    ldrh w12, [x19, w10, uxtw #1]
    orr w12, w12, w25
    strh w12, [x19, w10, uxtw #1]
    add w10, w10, #1
    sub w11, w11, #1
    b 1b
2:  ret
; first letter of property x1 of state w24, 0 without it
Lpc_prop:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, w24
    bl _st_get_str
    cbz x0, 1f
    ldrb w0, [x0]
1:  ldp x29, x30, [sp], #16
    ret

; _blk_bounce(w0 state) -> s0 how much of its speed whoever lands on it gets back (Block.getBounceRestitution), s1 the share it takes
; off a fall (getFallDistanceReduction): slime, beds and shelf mushrooms, 0 and 0 for the rest
FN _blk_bounce
    ADR x9, Lpc
    ldr x9, [x9]
    cbnz x9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    bl Lpc_init
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    ADR x9, Lpc
    ldr x9, [x9]
1:  movi d0, #0
    movi d1, #0
    cbz x9, 9f
    ldrh w9, [x9, w0, uxtw #1]
    tbz w9, #13, 9f                 ; PC_BOUNCY
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    ADR x10, Lbounce
    ldr w11, [x10, #8]
    ldr x10, [x10]
2:  cbz w11, 9f
    ldr w12, [x10], #12
    sub w11, w11, #1
    cmp w12, w9
    b.ne 2b
    ldp s0, s1, [x10, #-8]
9:  ret

; Lcell(w0 x, w1 y, w2 z) -> w0 PC_* bits of the block there
Lcell:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _world_get_block
    ADR x9, Lpc
    ldr x9, [x9]
    cbz x9, 1f
    ldrh w0, [x9, w0, uxtw #1]
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret

; Lfeet(x19 PL) -> w0 PC_* bits of the block the feet are in (Entity.getInBlockState)
Lfeet:
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    b Lcell

; Lclimbable(x19 PL) -> w0 1 on a ladder, vine, scaffolding ..., or in an open trapdoor over a ladder that
; faces the same way; never while flying. climbing.rs on_climbable, motion.rs climbable
Lclimbable:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w0, #0
    ldr w9, [x19, #PL_FLAGS]
    tbnz w9, #1, 9f                 ; PF_FLY
    ldr w9, [x19, #PL_MODE]
    cmp w9, #MODE_SPECTATOR
    b.eq 9f
    bl Lfeet
    str w0, [sp, #16]
    tst w0, #PC_TRAP
    and w0, w0, #PC_CLIMB
    b.eq 9f
    cbnz w0, 9f
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    sub w1, w1, #1
    bl Lcell
    ldr w9, [sp, #16]
    eor w9, w9, w0
    ubfx w9, w9, #PC_FACE, #2
    tst w0, #PC_LADDER
    ccmp w9, #0, #0, ne
    cset w0, eq
9:  ldp x29, x30, [sp], #32
    ret

; _player_on_climbable(PL*) -> w0 1 if the player stands in something it can climb (LivingEntity.onClimbable)
FN _player_on_climbable
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ADR x9, Lpc
    ldr x9, [x9]
    cbnz x9, 1f
    bl Lpc_init
1:  bl Lclimbable
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lboots() -> w0 1 with leather boots on. Leaf, clobbers x9, w10. game/items/worn_boots.rs
Lboots:
    mov w0, #0
    ADR x9, _player_inv
    ldr x9, [x9]
    cbz x9, 1f
    add x9, x9, #IV_SLOTS+FEET_SLOT*32
    ldr w10, [x9, #SK_COUNT]
    cmp w10, #0
    b.le 1f
    ldr w10, [x9, #SK_ITEM]
    ADR x9, Lpc_boots
    ldr w9, [x9]
    cmp w10, w9
    cset w0, eq
1:  ret

Lboxes_pass:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    blr x9
    ldp x29, x30, [sp], #16
    cbz w9, Lboxes_all
    mov w0, #0
    ret
; Lboxes(x0 double *out, w1 state, w2 x, w3 y, w4 z, x5 PL) -> w0 number of boxes: _block_boxes for this
; player. block_collision.rs ScaffoldingCollision::shape: scaffolding carries who is above it and does not
; sneak; a hanging piece has a floor for who is above that. powder_snow_collision.rs: powder snow catches a
; fall of more than 2.5 blocks at 0.9 and carries leather boots.
Lboxes:
    adrp x9, _player_pass_fn@PAGE
    ldr x9, [x9, _player_pass_fn@PAGEOFF]
    cbnz x9, Lboxes_pass
Lboxes_all:
    ADR x9, Lpc
    ldr x9, [x9]
    cbz x9, 1f
    ldrh w9, [x9, w1, uxtw #1]
    tst w9, #(PC_SCAF | PC_SNOW)
    b.ne 3f
1:  b _block_boxes
3:  ldr d0, [x5, #PL_POS+8]
    scvtf d1, w3
    LITD d2, Lbelow
    fsub d4, d1, d2                 ; above the block's lower face
    fmov d3, #1.0
    fadd d3, d1, d3
    fsub d3, d3, d2                 ; above its upper face
    ldr w10, [x5, #PL_INPUT]
    ubfx w10, w10, #5, #1           ; IN_SNEAK: isDescending
    fcmp d0, d3
    csinc w10, w10, wzr, gt         ; 0 when above and not sneaking
    tst w9, #PC_SNOW
    b.ne 2f
    ADR x6, Lbox_scaf
    mov w7, #5
    cbz w10, 5f
    tst w9, #PC_BOTTOM
    b.eq 9f
    fcmp d0, d4
    b.le 9f
    ADR x6, Lbox_low
    b 4f
2:  ldr s5, [x5, #PL_FALL]
    fmov s6, #2.5
    ADR x6, Lbox_snow
    fcmp s5, s6
    b.gt 4f
    cbnz w10, 9f
    mov x11, x0
    mov x12, x30
    bl Lboots
    mov x30, x12
    mov w10, w0
    mov x0, x11
    cbz w10, 9f
    ADR x6, Lbox_full
4:  mov w7, #1
5:  mov w9, w7
    scvtf d0, w2
    scvtf d2, w4
6:  ldp d3, d4, [x6]
    ldp d5, d6, [x6, #16]
    ldp d7, d16, [x6, #32]
    add x6, x6, #48
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    fadd d6, d6, d0
    fadd d7, d7, d1
    fadd d16, d16, d2
    stp d3, d4, [x0]
    stp d5, d6, [x0, #16]
    stp d7, d16, [x0, #32]
    add x0, x0, #48
    subs w9, w9, #1
    b.ne 6b
    mov w0, w7
    ret
9:  mov w0, #0
    ret

; (const double bounds[6], double *out or NULL, w2 cap) -> w0 how many boxes of entities the player bumps into; 0 = none
.zerofill __DATA,__common,_player_boxes_fn,8,3
.globl _player_boxes_fn
; 0, or leaf(w1 state, w2 x, w3 y, w4 z, x5 PL) -> w9 1: that block does not stop this player now. Keeps x0-x5 (wormhole.s)
.zerofill __DATA,__common,_player_pass_fn,8,3
.globl _player_pass_fn
; Lscan(x0 bounds[6], x1 out or NULL) -> w0: number of collision boxes overlapping bounds, appended
; to out (at most MAX_BOXES). Without out it stops at the first and returns 1. x19 = the PL that moves.
Lscan:
    ENTER 48*BOX_MAX+16
    str x19, [sp, #48*BOX_MAX]
    mov x19, x0
    mov x20, x1
    ldp d0, d1, [x19]
    ldp d2, d3, [x19, #16]
    ldp d4, d5, [x19, #32]
    fcvtms w21, d0                  ; w21-w23 first cell, w24-w26 last
    fcvtms w22, d1
    fcvtms w23, d2
    fcvtps w24, d3
    fcvtps w25, d4
    fcvtps w26, d5
    sub w24, w24, #1
    sub w25, w25, #1
    sub w26, w26, #1
    sub w22, w22, #1                ; a fence reaches half a block above its cell
    mov w28, #0
    str w21, [x29, #160]            ; ENTER leaves this slot free
1:  cmp w22, w25
    b.gt 8f
    str w23, [x29, #164]
2:  ldr w27, [x29, #164]
    cmp w27, w26
    b.gt 7f
    ldr w21, [x29, #160]
3:  cmp w21, w24
    b.gt 6f
    mov w0, w21
    mov w1, w22
    mov w2, w27
    bl _world_get_block
    cbz w0, 5f
    mov w1, w0
    mov x0, sp
    mov w2, w21
    mov w3, w22
    mov w4, w27
    ldr x5, [sp, #48*BOX_MAX]
    bl Lboxes
    mov x9, sp
4:  cbz w0, 5f
    sub w0, w0, #1
    mov x10, x9
    add x9, x9, #48
    MISS x10, x19, 4b
    add w28, w28, #1
    cbz x20, 9f
    stp d24, d25, [x20], #16
    stp d26, d27, [x20], #16
    stp d28, d29, [x20], #16
    cmp w28, #MAX_BOXES
    b.ne 4b
    b 9f
5:  add w21, w21, #1
    b 3b
6:  add w27, w27, #1
    str w27, [x29, #164]
    b 2b
7:  add w22, w22, #1
    b 1b
8:  ADR x9, _blk_npistons           ; and what a piston moves, which is not in its cell yet
    ldr w9, [x9]
    cbz w9, 9f
    ADR x0, _lvl_main
    mov x1, x19
    mov x2, x20
    mov w3, #MAX_BOXES
    sub w3, w3, w28
    mov x4, #0
    bl _blk_pistonboxes
    add w28, w28, w0
    cbz x20, 9f
    mov w9, #48
    umaddl x20, w0, w9, x20
9:  ADR x9, _player_boxes_fn        ; and the boats in the way
    ldr x9, [x9]
    cbz x9, 91f
    mov w2, #MAX_BOXES
    subs w2, w2, w28
    b.ls 91f
    cbnz x20, 90f
    cbnz w28, 91f                   ; only asked whether there is any
90: mov x0, x19
    mov x1, x20
    blr x9
    add w28, w28, w0
91: mov w0, w28
    LEAVE

; Lliquid(x0 bounds[6], w1 fluid: 1 water, 2 lava, 0 both) -> w0 1 if a cell of bounds holds it
Lliquid:
    ENTER
    mov w28, w1
    ldp d0, d1, [x0]
    ldp d2, d3, [x0, #16]
    ldp d4, d5, [x0, #32]
    fcvtms w19, d0
    fcvtms w20, d1
    fcvtms w21, d2
    fcvtms w22, d3
    fcvtms w23, d4
    fcvtms w24, d5
1:  cmp w20, w23
    b.gt 8f
    mov w26, w21
2:  cmp w26, w24
    b.gt 5f
    mov w25, w19
3:  cmp w25, w22
    b.gt 4f
    mov w0, w25
    mov w1, w20
    mov w2, w26
    bl _world_get_block
    add w25, w25, #1
    FLUIDOF 0, 0, 9
    cbz w0, 3b
    cbz w28, 7f
    cmp w0, w28
    b.ne 3b
7:  mov w0, #1
    b 9f
4:  add w26, w26, #1
    b 2b
5:  add w20, w20, #1
    b 1b
8:  mov w0, #0
9:  LEAVE

; _player_height(PL*) -> s0 the height of the body now, s1 of its eyes when it has come to rest (Pose::dimensions).
; Leaf. Clobbers x16, x17, d31.
FN _player_height
    ldr w16, [x0, #PL_FLAGS]
    LITS s0, 0x3fe66666             ; 1.8
    LITS s1, F_1_62
    tbz w16, #3, 1f                 ; PF_SNEAK
    fmov s0, #1.5
    LITS s1, F_1_27
1:  tbz w16, #LOW_BIT, 2f
    LITS s0, F_0_6
    LITS s1, F_LOWEYE
2:  ATTR d31, PA_SCALE
    fcvt s31, d31
    fmul s0, s0, s31
    fmul s1, s1, s31
    ret

; Lbody(x0 out[6], x1 PL, w2 flags): the player's box, 1.8 high, with PF_SNEAK 1.5, with POSE_LOW 0.6. Leaf. Keeps x0-x2.
Lbody:
    ldp d0, d1, [x1, #PL_POS]
    ldr d2, [x1, #PL_POS+16]
    LITD d3, Lhalf
    LITD d4, Lstand
    fmov d5, #1.5
    tst w2, #PF_SNEAK
    fcsel d4, d4, d5, eq
    LITD d5, Lstep                  ; 0.6f
    tst w2, #POSE_LOW
    fcsel d4, d4, d5, eq
    SCALED 3, 5
    SCALED 4, 5
    fsub d5, d0, d3
    stp d5, d1, [x0]
    fsub d5, d2, d3
    fadd d6, d0, d3
    stp d5, d6, [x0, #16]
    fadd d5, d1, d4
    fadd d6, d2, d3
    stp d5, d6, [x0, #32]
    ret

; Lshrink(x0 box[6], d0 by): moves every face inwards. Leaf.
Lshrink:
    dup v0.2d, v0.d[0]
    ldp q1, q2, [x0]
    ldr q3, [x0, #32]
    fadd v1.2d, v1.2d, v0.2d
    fsub v3.2d, v3.2d, v0.2d
    fadd d4, d2, d0
    mov d5, v2.d[1]
    fsub d5, d5, d0
    str q1, [x0]
    stp d4, d5, [x0, #16]
    str q3, [x0, #32]
    ret

; Lfits(x0 PL, also in x19, w1 flags as for Lbody) -> w0 1 if the player has room for that pose here
Lfits:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    mov w2, w1
    mov x1, x0
    add x0, sp, #16
    bl Lbody
    LITD d0, Leps
    bl Lshrink
    mov x1, #0
    bl Lscan
    eor w0, w0, #1
    ldp x29, x30, [sp], #64
    ret

; _player_near_ground(PL*) -> w0 1 if nothing collides with the body and a collider starts less than a block
; under the feet: a flying player whose mode changes here lands. Any thread that may read the world.
; in_range_of_ground in crates/horizon-world/src/world_movement.rs
FN _player_near_ground
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x19, [sp, #64]
    mov x19, x0
    ADR x9, Lpc
    ldr x9, [x9]
    cbnz x9, 2f
    bl Lpc_init
    mov x0, x19
2:  ldr w1, [x19, #PL_FLAGS]
    bl Lfits
    cbz w0, 1f
    ldr w2, [x19, #PL_FLAGS]
    mov x1, x19
    add x0, sp, #16
    bl Lbody
    ldr d0, [sp, #24]
    fmov d1, #1.0
    fsub d0, d0, d1
    str d0, [sp, #24]
    add x0, sp, #16
    mov x1, #0
    bl Lscan
1:  ldr x19, [sp, #64]
    ldp x29, x30, [sp], #80
    ret

; Lfluids(x0 PL, w1 1: the currents push too) -> w0 PF_INWATER, PF_INLAVA and PF_EYEWATER bits, d0 water height, d1 lava
; height above the feet. entity_fluid.rs EntityFluidInteraction::update and apply_currents_to: the cells in x, y, z order, each
; fluid's directions averaged and times its strength. A current adds to PL_VEL.
.set FL_ACC, 48                         ; for water, then lava: f64 x, y, z the directions together, u32 how many
.set FL_OUT, 112
Lfluids:
    ENTER 144
    mov x19, x0
    ADR x9, _player_flow_fn
    ldr x9, [x9]
    cmp x9, #0
    csel w1, w1, wzr, ne
    str w1, [x29, #164]
    add x9, sp, #FL_ACC
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    stp xzr, xzr, [x9, #32]
    stp xzr, xzr, [x9, #48]
    ldr w2, [x19, #PL_FLAGS]
    LITSD 12, F_1_62
    LITSD 1, F_1_27
    tst w2, #PF_SNEAK
    fcsel d12, d12, d1, eq
    LITSD 1, F_LOWEYE
    tst w2, #POSE_LOW
    fcsel d12, d12, d1, eq
    ldr d0, [x19, #PL_POS+8]
    SCALED 12, 1
    fadd d12, d0, d12               ; eye height in the world
    mov x1, x19
    mov x0, sp
    bl Lbody
    LITD d0, Ldeflate
    bl Lshrink
    ldp d0, d8, [sp]
    ldp d2, d3, [sp, #16]
    ldp d4, d5, [sp, #32]
    fcvtms w21, d0
    fcvtms w22, d8
    fcvtms w23, d2
    fcvtps w24, d3
    fcvtps w25, d4
    fcvtps w26, d5
    movi d9, #0                     ; water height
    movi d10, #0                    ; lava height
    mov w28, #0
1:  cmp w21, w24
    b.ge 8f
    mov w20, w22
2:  cmp w20, w25
    b.ge 7f
    mov w27, w23
3:  cmp w27, w26
    b.ge 6f
    mov w0, w21
    mov w1, w20
    mov w2, w27
    bl _world_get_block
    STATEREC 9, 0, 10
    ldrh w0, [x9, #ST_FLUID]        ; and ST_FLEVEL
    tst w0, #0xff
    b.eq 5f
    str w0, [x29, #160]
    mov w0, w21
    add w1, w20, #1
    mov w2, w27
    bl _world_get_block
    ldr w9, [x29, #160]
    ; FluidState.getHeight: amount / 9, or 1 under the same fluid
    ubfx w10, w9, #8, #4
    and w9, w9, #0xff
    scvtf s0, w10
    fmov s1, #9.0
    fdiv s0, s0, s1
    fcvt d0, s0
    fmov d1, #1.0
    FLUIDOF 10, 0, 11
    cmp w10, w9
    fcsel d0, d1, d0, eq
    scvtf d1, w20
    fadd d0, d1, d0                 ; surface
    fcmp d0, d8
    b.mi 5f
    ldr d2, [x19, #PL_POS+8]
    fsub d2, d0, d2
    cmp w9, #1
    b.ne 4f
    fmax d9, d2, d9
    STATEREC 10, 0, 11                 ; a full block on top hides the gap under a source's surface
    ldr w10, [x10, #ST_FLAGS]
    and w10, w10, #SF_FULLCOLL
    ldrb w11, [x29, #161]           ; ST_FLEVEL: 8 and not falling
    cmp w11, #8
    csel w10, w10, wzr, eq
    cmp w10, #0
    fmov d2, #1.0
    fadd d2, d1, d2
    fcsel d0, d2, d0, ne
    ldr d2, [x19, #PL_POS]          ; the eyes' own column
    ldr d3, [x19, #PL_POS+16]
    fcvtms w9, d2
    fcvtms w10, d3
    cmp w9, w21
    ccmp w10, w27, #0, eq
    b.ne 41f
    fcmp d12, d1
    b.lt 41f
    fcmp d12, d0
    b.hi 41f
    orr w28, w28, #PF_EYEWATER
    b 41f
4:  fmax d10, d2, d10
41: ldr w9, [x29, #164]
    cbz w9, 5f
    mov w0, w21
    mov w1, w20
    mov w2, w27
    add x3, sp, #FL_OUT
    ADR x9, _player_flow_fn
    ldr x9, [x9]
    blr x9
    ldrb w9, [x29, #160]
    ldp d0, d1, [sp, #FL_OUT]
    ldr d2, [sp, #FL_OUT+16]
    add x10, sp, #FL_ACC
    add x11, x10, #32
    cmp w9, #1
    csel x10, x10, x11, eq
    fcsel d3, d9, d10, eq           ; how deep so far
    LITD d4, L04
    fcmp d3, d4
    b.pl 42f
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
42: ldp d3, d4, [x10]
    ldr d5, [x10, #16]
    ldr w9, [x10, #24]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    add w9, w9, #1
    stp d3, d4, [x10]
    str d5, [x10, #16]
    str w9, [x10, #24]
5:  add w27, w27, #1
    b 3b
6:  add w20, w20, #1
    b 2b
7:  add w21, w21, #1
    b 1b
8:  ldr w9, [sp, #FL_ACC+24]
    ldr w10, [sp, #FL_ACC+56]
    orr w9, w9, w10
    cbz w9, 84f
    add x0, sp, #FL_ACC
    LITD d7, Lwaterflow
    bl Limpulse
    fmov d11, d0
    fmov d13, d1
    fmov d14, d2
    add x0, sp, #FL_ACC+32
    LITD d7, Llavaflow
    LITD d3, Lfastlava
    ADR x9, _player_fx
    ldr w9, [x9, #MV_BITS]
    tst w9, #MVB_FASTLAVA
    fcsel d7, d7, d3, eq
    bl Limpulse
    fadd d0, d11, d0
    fadd d1, d13, d1
    fadd d2, d14, d2
    ldp d3, d4, [x19, #PL_VEL]
    ldr d5, [x19, #PL_VEL+16]
    fadd d6, d3, d0
    fadd d7, d5, d2
    fmul d6, d6, d6
    fmul d7, d7, d7
    fadd d6, d6, d7
    LITD d7, Ltiny_xz
    fcmp d6, d7
    b.pl 82f
    fmul d6, d0, d0                 ; next to no way at all: a weak current still gets one going
    fmul d7, d1, d1
    fadd d6, d6, d7
    fmul d7, d2, d2
    fadd d6, d6, d7
    fsqrt d6, d6
    LITD d7, Lbelow
    fcmp d6, d7
    b.le 82f
    LITD d7, Lweak
    fcmp d6, d7
    b.pl 82f
    fdiv d0, d0, d6
    fdiv d1, d1, d6
    fdiv d2, d2, d6
    fmul d0, d0, d7
    fmul d1, d1, d7
    fmul d2, d2, d7
82: fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    fsub d0, d3, d3                 ; only what is finite
    fsub d1, d4, d4
    fsub d2, d5, d5
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcmp d0, d0
    b.vs 84f
    stp d3, d4, [x19, #PL_VEL]
    str d5, [x19, #PL_VEL+16]
84: mov w0, w28
    fcmp d9, #0.0
    orr w9, w0, #PF_INWATER
    csel w0, w9, w0, gt
    fcmp d10, #0.0
    orr w9, w0, #PF_INLAVA
    csel w0, w9, w0, gt
    fmov d0, d9
    fmov d1, d10
    LEAVE

; Limpulse(x0 one of FL_ACC, d7 strength) -> d0-d2: CurrentAccumulator::impulse of a player, the average. Leaf, d3-d5
Limpulse:
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ldr w9, [x0, #24]
    cbz w9, 1f
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    LITD d4, Lbelow
    fcmp d3, d4
    b.mi 1f
    scvtf d3, w9
    fmov d4, #1.0
    fdiv d3, d4, d3
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    fmul d0, d0, d7
    fmul d1, d1, d7
    fmul d2, d2, d7
    ret
1:  movi d0, #0
    movi d1, #0
    movi d2, #0
    ret

; Lnearest(x0 foot[6], x1 PL, x2 i32 out[2]) -> w0 1 and x, z of the collision block in foot closest
; to the player's position. On a tie the greater (y, z, x) wins, as in Vec3i.compareTo.
Lnearest:
    ENTER 48*BOX_MAX
    mov x19, x0
    mov x20, x1
    mov x28, x2
    ldp d0, d1, [x19]
    ldp d2, d3, [x19, #16]
    ldp d4, d5, [x19, #32]
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    fcvtps w24, d3
    fcvtps w25, d4
    fcvtps w26, d5
    MOV64 x9, 0x7fefffffffffffff
    fmov d8, x9
    str wzr, [x29, #160]
1:  cmp w22, w25
    b.ge 9f
    mov w27, w23
2:  cmp w27, w26
    b.ge 8f
    ldr d0, [x19]
    fcvtms w21, d0
3:  cmp w21, w24
    b.ge 7f
    mov w0, w21
    mov w1, w22
    mov w2, w27
    bl _world_get_block
    cbz w0, 6f
    mov w1, w0
    mov x0, sp
    mov w2, w21
    mov w3, w22
    mov w4, w27
    mov x5, x20
    bl Lboxes
    mov x9, sp
4:  cbz w0, 6f
    sub w0, w0, #1
    mov x10, x9
    add x9, x9, #48
    MISS x10, x19, 4b
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    fmov d6, #0.5
    scvtf d3, w21
    scvtf d4, w22
    scvtf d5, w27
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    fcmp d3, d8
    b.hi 6f
    fmov d8, d3
    stp w21, w27, [x28]
    mov w9, #1
    str w9, [x29, #160]
6:  add w21, w21, #1
    b 3b
7:  add w27, w27, #1
    b 2b
8:  add w22, w22, #1
    b 1b
9:  ldr w0, [x29, #160]
    LEAVE

; ---------------------------------------------------------------------------------------------
; The tick. Its helpers share x19 = PL and x20 = the frame below, and keep x19-x28 and d8-d15.
; ---------------------------------------------------------------------------------------------
.set FR_BOX, 0                      ; player box
.set FR_MOVE, 48                    ; requested move, after edge back-off
.set FR_RES, 72                     ; what collision left of it
.set FR_Q, 96                       ; scratch bounds
.set FR_IN, 144                     ; movement input: left, 0, forward
.set FR_ACC, 168                    ; its acceleration in world axes
.set FR_WATER, 192                  ; fluid heights at the start of the tick
.set FR_LAVA, 200
.set FR_DX, 208                     ; the last tick's horizontal move
.set FR_DZ, 216
.set FR_JUMP, 224                   ; u32: jump is held, and means jumping
.set FR_SUP, 232                    ; i32 x, z of the supporting block
.set FR_SNOW, 240                   ; u32: touched powder snow in the last tick
.set FR_SEG, 248                    ; Linside: the box swept along one axis
.set FR_UNDER, 272                  ; u32: LocalPlayer.isUnderWater, from the eyes at the start of the last tick
.set FR_FALLING, 276                ; u32: Ltravel_fluid, it went down or not at all before the move
.set FR_GRAV, 280                   ; f64: effective_gravity
.set FR_SLOW, 288                   ; f32: what water leaves of the speed to the side
.set FR_USE, 296                    ; u32, f32: what _player_use_fn said
.set FR_SM, 304                     ; f64 x, z: Lsupport, the way of the last move
.set FR_HIT, 320                    ; u32: Lmove, what stopped it
.set FR_BOXES, 336
.set FR_SIZE, FR_BOXES + MAX_BOXES*48

.macro SAVELR
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro RETLR
    ldp x29, x30, [sp], #16
    ret
.endm

; Lcan_fall(d0 dx, d1 dz, d2 depth) -> w0 1 if nothing is under the player's box moved by (dx, dz)
; within depth. Uses FR_BOX.
Lcan_fall:
    SAVELR
    LITD d7, Leps
    ldp d3, d4, [x20, #FR_BOX]
    ldp d5, d6, [x20, #FR_BOX+16]
    ldr d16, [x20, #FR_BOX+40]
    fadd d3, d3, d7
    fadd d3, d3, d0
    fsub d17, d4, d2
    fsub d17, d17, d7
    fadd d5, d5, d7
    fadd d5, d5, d1
    fsub d6, d6, d7
    fadd d6, d6, d0
    fsub d16, d16, d7
    fadd d16, d16, d1
    stp d3, d17, [x20, #FR_Q]
    stp d5, d6, [x20, #FR_Q+16]
    stp d4, d16, [x20, #FR_Q+32]
    add x0, x20, #FR_Q
    mov x1, #0
    bl Lscan
    eor w0, w0, #1
    RETLR

; Lback_off(): back_off_from_edge on FR_MOVE. A sneaking player on the ground shortens the move in
; steps of 0.05 until there is something within step height below it.
Lback_off:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    stp d10, d11, [sp, #32]
    stp d12, d13, [sp, #48]
    ldr w9, [x19, #PL_INPUT]
    tbz w9, #5, 9f                  ; IN_SNEAK
    ADR x10, _wh_in                 ; in a wormhole's throat there is no edge (whcross.s)
    ldr w10, [x10]
    cbnz w10, 9f
    ldr w10, [x19, #PL_FLAGS]
    tbnz w10, #1, 9f                ; PF_FLY
    ldp d8, d0, [x20, #FR_MOVE]
    ldr d9, [x20, #FR_MOVE+16]
    fcmp d0, #0.0
    b.gt 9f
    STEPHEIGHT 12
    LITD d13, L005
    tbnz w10, #0, 1f                ; PF_GROUND
    ldr s0, [x19, #PL_FALL]
    fcvt d0, s0
    fcmp d0, d12
    b.pl 9f
    fsub d2, d12, d0
    movi d0, #0
    movi d1, #0
    bl Lcan_fall
    cbnz w0, 9f
1:  fneg d0, d13
    fcmp d8, #0.0
    fcsel d10, d0, d13, mi
    fcmp d9, #0.0
    fcsel d11, d0, d13, mi
    ; x alone, z alone, then both
2:  fcmp d8, #0.0
    b.eq 3f
    fmov d0, d8
    movi d1, #0
    fmov d2, d12
    bl Lcan_fall
    cbz w0, 3f
    fabs d0, d8
    fcmp d0, d13
    fsub d8, d8, d10
    b.hi 2b
    movi d8, #0
3:  fcmp d9, #0.0
    b.eq 4f
    movi d0, #0
    fmov d1, d9
    fmov d2, d12
    bl Lcan_fall
    cbz w0, 4f
    fabs d0, d9
    fcmp d0, d13
    fsub d9, d9, d11
    b.hi 3b
    movi d9, #0
4:  fcmp d8, #0.0
    b.eq 5f
    fcmp d9, #0.0
    b.eq 5f
    fmov d0, d8
    fmov d1, d9
    fmov d2, d12
    bl Lcan_fall
    cbz w0, 5f
    movi d2, #0
    fabs d0, d8
    fsub d8, d8, d10
    fcmp d0, d13
    fcsel d8, d2, d8, ls
    fabs d0, d9
    fsub d9, d9, d11
    fcmp d0, d13
    fcsel d9, d2, d9, ls
    b 4b
5:  str d8, [x20, #FR_MOVE]
    str d9, [x20, #FR_MOVE+16]
9:  ldp d8, d9, [sp, #16]
    ldp d10, d11, [sp, #32]
    ldp d12, d13, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; Lgraze() -> w0 1 if the resolved move is within 8 degrees of where the input points
; (LocalPlayer.isHorizontalCollisionMinor). acos(x) < a is x > cos(a).
Lgraze:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    ldr s0, [x19, #PL_YAW]
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d8, s0
    fmov d0, d8
    bl _jm_sin
    fcvt d9, s0
    fmov d0, d8
    bl _jm_cos
    fcvt d0, s0
    ldr d1, [x20, #FR_IN]
    ldr d2, [x20, #FR_IN+16]
    fmul d3, d1, d0
    fmul d4, d2, d9
    fsub d3, d3, d4                 ; input in world axes
    fmul d4, d2, d0
    fmul d5, d1, d9
    fadd d4, d4, d5
    ldr d1, [x20, #FR_RES]
    ldr d2, [x20, #FR_RES+16]
    fmul d5, d3, d3
    fmul d6, d4, d4
    fadd d5, d5, d6
    fmul d6, d1, d1
    fmul d7, d2, d2
    fadd d6, d6, d7
    LITD d7, Lbelow
    mov w0, #0
    fcmp d5, d7
    b.mi 1f
    fcmp d6, d7
    b.mi 1f
    fmul d3, d3, d1
    fmul d4, d4, d2
    fadd d3, d3, d4
    fmul d5, d5, d6
    fsqrt d5, d5
    fdiv d3, d3, d5
    fmov d4, #1.0                   ; rounded past 1 the angle is no number, and no graze
    fcmp d3, d4
    b.gt 1f
    LITD d4, Lminor_cos
    fcmp d3, d4
    cset w0, gt
1:  ldp d8, d9, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lfly_speed() -> s0 flying speed. Clobbers w10, w11, x17
Lfly_speed:
    LITS s0, F_0_05
    ldr w10, [x19, #PL_MODE]
    cmp w10, #MODE_SPECTATOR
    b.ne 1f
    LITS_AT s0, _player_fly_speed
1:  ret

; Lmove(): Entity.move by the velocity. Updates the position, PF_GROUND, PF_HCOLLIDE and PFX_MINOR,
; and stops the velocity on the axes that hit something.
Lmove:
    SAVELR
    ATTR d0, PA_SCALE
    ADR x9, Lscale_was
    str d0, [x9]
    ldr w9, [x19, #PL_MODE]
    cmp w9, #MODE_SPECTATOR
    b.ne 1f
    ; noPhysics: all of the velocity, through everything, and nothing is touched
    ldp d0, d1, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    ldp d3, d4, [x19, #PL_POS]
    ldr d5, [x19, #PL_POS+16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x19, #PL_POS]
    str d5, [x19, #PL_POS+16]
    ldr w9, [x19, #PL_FLAGS]
    MOV32 w10, (PF_GROUND | PF_HCOLLIDE | PFX_MINOR)
    bic w9, w9, w10
    str w9, [x19, #PL_FLAGS]
    b 6f
1:
    ldp d0, d1, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    ldr w9, [x19, #PL_FLAGS]        ; what the last tick got stuck in slows this move and eats the speed
    ubfx w10, w9, #STUCK_BIT, #2
    cbz w10, 2f
    and w9, w9, #~(3 << STUCK_BIT)
    str w9, [x19, #PL_FLAGS]
    ldrb w11, [x19, #PL_GLIDEBITS]
    tst w11, #GB_WEAVE              ; web_inside
    ccmp w10, #2, #0, ne
    cinc w10, w10, eq
    cinc w10, w10, eq               ; the fourth row
    ADR x11, Lstuck-24
    mov w12, #24
    umaddl x11, w10, w12, x11
    ldp d3, d4, [x11]
    ldr d5, [x11, #16]
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d5
    stp xzr, xzr, [x19, #PL_VEL]
    str xzr, [x19, #PL_VEL+16]
2:  fmov d3, #6.0                   ; PLAYER_REACH: keeps the swept box within FR_BOXES
    fneg d4, d3
    fmin d0, d0, d3                ; keeps NaN, which then moves nothing
    fmax d0, d0, d4
    fmin d1, d1, d3
    fmax d1, d1, d4
    fmin d2, d2, d3
    fmax d2, d2, d4
    stp d0, d1, [x20, #FR_MOVE]
    str d2, [x20, #FR_MOVE+16]
    add x0, x20, #FR_BOX
    mov x1, x19
    ldr w2, [x19, #PL_FLAGS]
    bl Lbody
    bl Lback_off

    ; One gathering covers both queries of the step resolution
    ldp d16, d17, [x20, #FR_MOVE]
    ldr d18, [x20, #FR_MOVE+16]
    ldp d0, d1, [x20, #FR_BOX]
    ldp d2, d3, [x20, #FR_BOX+16]
    ldp d4, d5, [x20, #FR_BOX+32]
    EXPAND d0, d3, d16, d6
    EXPAND d1, d4, d17, d6
    EXPAND d2, d5, d18, d6
    STEPHEIGHT 6
    fadd d4, d4, d6
    LITD d6, Lbelow
    fsub d1, d1, d6
    stp d0, d1, [x20, #FR_Q]
    stp d2, d3, [x20, #FR_Q+16]
    stp d4, d5, [x20, #FR_Q+32]
    add x0, x20, #FR_Q
    add x1, x20, #FR_BOXES
    bl Lscan
    mov w4, w0
    add x0, x20, #FR_RES
    add x1, x20, #FR_BOX
    add x2, x20, #FR_MOVE
    add x3, x20, #FR_BOXES
    ldr w5, [x19, #PL_FLAGS]
    and w5, w5, #PF_GROUND
    STEPHEIGHT 0
    bl Lstep_by

    ldp d0, d1, [x20, #FR_MOVE]
    ldr d2, [x20, #FR_MOVE+16]
    ldp d3, d4, [x20, #FR_RES]
    ldr d5, [x20, #FR_RES+16]
    fmul d6, d3, d3                 ; a tiny leftover of a larger move does not count
    fmul d7, d4, d4
    fadd d6, d6, d7
    fmul d7, d5, d5
    fadd d6, d6, d7
    fmul d7, d0, d0
    fmul d16, d1, d1
    fadd d7, d7, d16
    fmul d16, d2, d2
    fadd d7, d7, d16
    fsub d7, d7, d6
    LITD d16, Leps
    fcmp d6, d16
    b.gt 1f
    fcmp d7, d16
    b.pl 2f
1:  ldp d16, d17, [x19, #PL_POS]
    ldr d18, [x19, #PL_POS+16]
    fadd d16, d16, d3
    fadd d17, d17, d4
    fadd d18, d18, d5
    stp d16, d17, [x19, #PL_POS]
    str d18, [x19, #PL_POS+16]
2:  ldr w9, [x19, #PL_FLAGS]
    MOV32 w10, (PF_GROUND | PF_HCOLLIDE | PFX_MINOR)
    bic w9, w9, w10
    mov w10, #0                     ; what stopped it: 1 x, 2 z, 4 up or down, 8 the ground
    LITD d16, Lbelow
    fabd d6, d3, d0
    fcmp d6, d16
    b.mi 3f
    orr w9, w9, #PF_HCOLLIDE
    orr w10, w10, #1
3:  fabd d6, d5, d2
    fcmp d6, d16
    b.mi 4f
    orr w9, w9, #PF_HCOLLIDE
    orr w10, w10, #2
4:  fcmp d1, d4
    b.eq 5f
    fcmp d1, #0.0
    b.eq 41f                        ; a step up without a way down counts only along with a wall
    orr w10, w10, #4
    b.pl 5f
    orr w10, w10, #8
    orr w9, w9, #PF_GROUND
    b 5f
41: cbz w10, 5f
    orr w10, w10, #4
5:  str w9, [x19, #PL_FLAGS]
    str w10, [x20, #FR_HIT]
    tbz w9, #5, 51f
    bl Lgraze
    cbz w0, 51f
    ldr w9, [x19, #PL_FLAGS]
    orr w9, w9, #PFX_MINOR
    str w9, [x19, #PL_FLAGS]
51: ldr w10, [x20, #FR_HIT]
    cbz w10, 6f
    bl Lrestitute
    ; scale_by_block_speed: soul sand and honey slow whoever neither flies nor glides
6:  ldr w9, [x19, #PL_FLAGS]
    MOV32 w10, (PF_FLY | 1 << GLIDE_BIT)
    tst w9, w10
    b.ne 7f
    ldr d6, [x20, #FR_RES]
    ldr d7, [x20, #FR_RES+16]
    mov w0, #ST_SPEED
    bl Lfactor
    ATTR d1, PA_SOUL
    fcvt s1, d1
    fmov s2, #1.0
    fsub s2, s2, s0
    fmul s1, s1, s2                 ; rounded twice, as player_block_speed_factor does
    fadd s0, s0, s1
    fcvt d3, s0
    ldr d0, [x19, #PL_VEL]
    ldr d1, [x19, #PL_VEL+16]
    fmul d0, d0, d3
    fmul d1, d1, d3
    str d0, [x19, #PL_VEL]
    str d1, [x19, #PL_VEL+16]
7:  RETLR

; Lrestitute(FR_HIT): what hitting something leaves of the speed, movement_restitution.rs restitute_movement: nothing, but for slime, beds
; and shelf mushrooms, which give back a share of a fall that is faster than a tick of gravity, unless the player sneaks. What a fall
; would have lost to gravity and air on the rest of its way counts by the part of the way it took. The signs of the zeros are Horizon's.
Lrestitute:
    SAVELR
    stp d8, d9, [sp, #-16]!
    movi d8, #0
    ldr w9, [x19, #PL_FLAGS]
    tbnz w9, #SHIFT_BIT, 1f
    ATTR d8, PA_BOUNCE
1:  ldr d0, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    fneg d0, d0
    fneg d2, d2
    fmul d0, d0, d8
    fmul d2, d2, d8
    tbz w10, #0, 2f
    str d0, [x19, #PL_VEL]
2:  tbz w10, #1, 3f
    str d2, [x19, #PL_VEL+16]
3:  tbz w10, #2, 9f
    tbz w10, #3, 5f
    bl Lgrav
    ldr d1, [x19, #PL_VEL+8]
    fneg d1, d1
    fcmp d1, d0
    b.ls 4f
    ldr w9, [x19, #PL_FLAGS]
    tbnz w9, #SHIFT_BIT, 4f
    ldr d0, [x20, #FR_RES]
    ldr d1, [x20, #FR_RES+16]
    stp d0, d1, [x20, #FR_SM]
    mov w0, #(PC_BOUNCY | PC_HONEY)
    LITD d0, L02f
    bl Lunder
    tbnz w1, #14, 4f                ; #suppresses_bounce
    tbz w1, #13, 5f
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    ADR x10, Lshelf
    ldr w10, [x10]
    cmp w9, w10
    b.ne 31f
    ldrb w9, [x19, #PL_GLIDEBITS]
    orr w9, w9, #GB_SHELF
    strb w9, [x19, #PL_GLIDEBITS]
31: bl _blk_bounce
    fcvt d0, s0
    fmaxnm d8, d8, d0
    b 5f
4:  movi d8, #0
5:  movi d5, #0
    fmov d4, #1.0
    fcmp d8, #0.0
    b.le 6f
    ldr d9, [x20, #FR_RES+8]
    ldr d1, [x19, #PL_VEL+8]
    fdiv d9, d9, d1
    bl Lgrav
    fmul d7, d9, d0
    bl Ldrag
    fmov d5, d7
    fcvt d4, s4
    fmov d3, #1.0
    fsub d4, d4, d3
    fmul d4, d9, d4
    fadd d4, d3, d4
6:  ldr d1, [x19, #PL_VEL+8]
    fsub d5, d5, d1
    fmul d5, d5, d4
    fmul d5, d5, d8
    str d5, [x19, #PL_VEL+8]
9:  ldp d8, d9, [sp], #16
    RETLR

; Ldrag() -> s4 living_motion.rs air_drag; Ldrag_of(s4 what the air leaves of a speed) -> s4 the same for the way to the side,
; living_air.rs modified_friction. Leaf, s5 d6 x17
Ldrag:
    LITS s4, F_0_98
Ldrag_of:
    fmov s5, #1.0
    fsub s4, s5, s4
    ATTR d6, PA_DRAG
    fcvt s6, d6
    fmul s4, s4, s6
    fsub s4, s5, s4
    movi d6, #0
    fmaxnm s4, s4, s6
    fminnm s4, s4, s5
    ret

; Lcorners(d0 offset, FR_SM the last move) -> w24, w9 x from and to, w25 y, w26, w10 z from and to: the cells `offset` below the feet
; that can carry the player, from where it is or was before that move. Leaf, d1-d7 d16 x17
Lcorners:
    LITD d3, Lhalf
    SCALED 3, 4
    movi d5, #0
    ldp d6, d7, [x20, #FR_SM]
    ldr d1, [x19, #PL_POS+8]
    fsub d1, d1, d0
    fcvtms w25, d1
    ldr d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fmaxnm d4, d6, d5
    fsub d4, d1, d4
    fsub d4, d4, d3
    fcvtms w24, d4
    fminnm d4, d6, d5
    fsub d4, d1, d4
    fadd d4, d4, d3
    fcvtms w9, d4
    fmaxnm d4, d7, d5
    fsub d4, d2, d4
    fsub d4, d4, d3
    fcvtms w26, d4
    fminnm d4, d7, d5
    fsub d4, d2, d4
    fadd d4, d4, d3
    fcvtms w10, d4
    ret

; Lunder(w0 PC_ bits, d0 offset, FR_SM the last move) -> w0 state, w1 its PC_ bits: movement_support.rs support_position, `offset` below the
; feet at the block that carries the player, or in its own column when it is in the air. w1 is 0 when none of the bits w0 is near.
Lunder:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    mov w23, w0
    bl Lcorners
    stp w24, w9, [sp, #48]
    str w10, [sp, #56]
    ldr w9, [x19, #PL_FLAGS]
    tbz w9, #0, 3f                  ; PF_GROUND
1:  mov w0, w24
    mov w1, w25
    mov w2, w26
    bl Lcell
    tst w0, w23
    b.ne 2f
    ldr w9, [sp, #52]
    add w24, w24, #1
    cmp w24, w9
    b.le 1b
    ldr w24, [sp, #48]
    ldr w9, [sp, #56]
    add w26, w26, #1
    cmp w26, w9
    b.le 1b
    mov w1, #0
    b 9f
2:  bl Lsupport
    ldp w0, w2, [x20, #FR_SUP]
    b 4f
3:  ldr d0, [x19, #PL_POS]
    ldr d1, [x19, #PL_POS+16]
    fcvtms w0, d0
    fcvtms w2, d1
4:  mov w1, w25
    bl _world_get_block
    ADR x9, Lpc
    ldr x9, [x9]
    mov w1, #0
    cbz x9, 9f
    ldrh w1, [x9, w0, uxtw #1]
    and w1, w1, w23
9:  ldp x23, x24, [sp, #16]
    ldp x25, x26, [sp, #32]
    ldp x29, x30, [sp], #80
    ret

; Lfactor(w0 ST_SPEED or ST_JUMP, d6 d7 the last move's x and z) -> s0: movement_support.rs block_speed_factor and
; block_jump_factor: the block the feet are in, or the one that carries them when that one does nothing
Lfactor:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    mov w23, w0
    stp d6, d7, [x20, #FR_SM]
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl _world_get_block
    mov w24, w0
    bl 8f
    b.ne 9f
    cmp w23, #ST_SPEED
    b.ne 1f
    ADR x9, Lpc                     ; water and bubble columns do not ask below them
    ldr x9, [x9]
    cbz x9, 1f
    ldrh w9, [x9, w24, uxtw #1]
    mov w10, #(PC_WATER | PC_BUBBLE)
    tst w9, w10
    b.ne 9f
    ; nothing special under any corner, now or before the move: no need to know which block carries
1:  LITD d0, Lsupport_y
    bl Lcorners
    stp w24, w9, [sp, #48]
    str w10, [sp, #56]
2:  mov w0, w24
    mov w1, w25
    mov w2, w26
    bl _world_get_block
    bl 8f
    b.ne 4f
    ldr w9, [sp, #52]
    add w24, w24, #1
    cmp w24, w9
    b.le 2b
    ldr w24, [sp, #48]
    ldr w9, [sp, #56]
    add w26, w26, #1
    cmp w26, w9
    b.le 2b
    fmov s0, #1.0
    b 9f
4:  ldr w9, [x19, #PL_FLAGS]
    tbnz w9, #0, 5f                 ; PF_GROUND
    ldr d0, [x19, #PL_POS]
    ldr d1, [x19, #PL_POS+16]
    fcvtms w0, d0
    fcvtms w2, d1
    b 6f
5:  bl Lsupport
    ldp w0, w2, [x20, #FR_SUP]
6:  mov w1, w25
    bl _world_get_block
    bl 8f
9:  ldp x23, x24, [sp, #16]
    ldp x25, x26, [sp, #32]
    ldp x29, x30, [sp], #64
    ret
8:  STATEREC 9, 0, 10               ; s0 = the factor w23 of state w0, compared with 1
    ldr s0, [x9, w23, uxtw]
    fmov s1, #1.0
    fcmp s0, #0.0
    fcsel s0, s0, s1, gt
    fcmp s0, s1
    ret

; Lclimb_limit(): handle_on_climbable: a climber falls and drifts at most 0.15 a tick, has not fallen at all,
; and hangs still while sneaking, but not in scaffolding
Lclimb_limit:
    SAVELR
    bl Lclimbable
    cbz w0, 9f
    str wzr, [x19, #PL_FALL]
    ldr w9, [x19, #PL_FLAGS]
    orr w9, w9, #PFX_CLIMB
    str w9, [x19, #PL_FLAGS]
    ldp d0, d1, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    LITD d3, Lclimb
    fneg d4, d3
    fmax d0, d0, d4                 ; a NaN stays one
    fmin d0, d0, d3
    fmax d2, d2, d4
    fmin d2, d2, d3
    fmax d1, d1, d4
    stp d0, d1, [x19, #PL_VEL]
    str d2, [x19, #PL_VEL+16]
    fcmp d1, #0.0
    b.pl 9f
    ldr w9, [x19, #PL_INPUT]
    tbz w9, #5, 9f                  ; IN_SNEAK
    bl Lfeet
    tst w0, #PC_SCAF
    b.ne 9f
    str xzr, [x19, #PL_VEL+8]
9:  RETLR

; Lclimb_up(): relative_friction_movement's end: against a wall or with jump held a climber goes up by 0.2,
; and so do leather boots in powder snow
Lclimb_up:
    SAVELR
    ldr w9, [x19, #PL_FLAGS]
    ubfx w9, w9, #5, #1             ; PF_HCOLLIDE
    ldr w10, [x20, #FR_JUMP]
    orr w9, w9, w10
    cbz w9, 9f
    bl Lclimbable
    cbnz w0, 1f
    ldr w9, [x20, #FR_SNOW]
    cbz w9, 9f
    bl Lboots
    cbz w0, 9f
1:  LITD d0, L02
    str d0, [x19, #PL_VEL+8]
9:  RETLR

; w\a = the lower, the higher of w\a and w\b
.macro LOWER a, b
    cmp w\a, w\b
    csel w\a, w\a, w\b, lt
.endm
.macro UPPER a, b
    cmp w\a, w\b
    csel w\a, w\a, w\b, gt
.endm
; Linside(): the part of Entity.checkInsideBlocks that moves the player. The blocks its box touched on the way, axis by axis in the
; move's order (block_contact.rs sweep_movement_segments, geometry/sweep.rs), each once: powder snow, cobwebs and berry bushes end
; the fall and slow the next move, bubble columns push. motion.rs powder_snow_inside, web_inside, sweet_berry_bush_inside,
; motion/environment.rs bubble_column_inside.
.set IN_F, 0                            ; f64[6] the box at the end of a segment
.set IN_A, 48                           ; i32[6] cells of the box at its start: from, to
.set IN_U, 72                           ; i32[6] cells of its whole way
.set IN_C, 96                           ; i32[3] the cell
.set IN_I, 108                          ; i32[3] counters: outer, middle, inner
.set IN_N, 120                          ; u32 cells in IN_LIST
.set IN_FAR, 124                        ; u32 a segment longer than a block
.set IN_BITS, 128                        ; u32 the PC_ bits of a bubble column
.set IN_LIST, 144                       ; {i32 x, y, z, 0}, the cells that did something
.set IN_MAX, 64
Linside:
    ENTER IN_LIST + 16*IN_MAX
    mov x24, sp
    str wzr, [x24, #IN_N]
    ldr w9, [x19, #PL_MODE]
    cmp w9, #MODE_SPECTATOR
    b.eq 99f
    ldr s0, [x19, #PL_HEALTH]
    fcmp s0, #0.0
    b.le 99f
    ldr w9, [x19, #PL_FLAGS]        ; SlimeBlock.stepOn, before the blocks it is in: a slow walk drags. entities.rs slime_step_on_scale
    tbz w9, #0, 11f                 ; PF_GROUND
    tbnz w9, #SHIFT_BIT, 11f
    ldr d8, [x19, #PL_VEL+8]
    fabs d8, d8
    LITD d0, L01
    fcmp d8, d0
    b.pl 11f
    ldr d0, [x20, #FR_RES]
    ldr d1, [x20, #FR_RES+16]
    stp d0, d1, [x20, #FR_SM]
    mov w0, #PC_BOUNCY
    LITD d0, L02f
    bl Lunder
    cbz w1, 11f
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    ADR x10, Lslime
    ldr w10, [x10]
    cmp w9, w10
    b.ne 11f
    LITD d0, L02
    fmul d8, d8, d0
    LITD d0, L04
    fadd d8, d0, d8
    ldr d0, [x19, #PL_VEL]
    ldr d1, [x19, #PL_VEL+16]
    fmul d0, d0, d8
    fmul d1, d1, d8
    str d0, [x19, #PL_VEL]
    str d1, [x19, #PL_VEL+16]
11: ldp d8, d9, [x19, #PL_PREV]     ; where the box is
    ldr d10, [x19, #PL_PREV+16]
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fsub d11, d0, d8                ; and the way left
    fsub d12, d1, d9
    fsub d13, d2, d10
    ldr d0, [x20, #FR_MOVE]
    ldr d1, [x20, #FR_MOVE+16]
    fabs d0, d0
    fabs d1, d1
    fcmp d0, d1
    MOV32 w28, 0x020001             ; Y, X, Z
    mov w9, #0x000201               ; Y, Z, X
    csel w28, w9, w28, mi
    mov w27, #3                     ; axes left
    mov w26, #0                     ; whether one had a way
1:  cbnz w27, 2f
    cbnz w26, 99f
    movi d0, #0                     ; stood still: the box where it is
    movi d1, #0
    movi d2, #0
    mov w25, #3
    mov w27, #1
    mov w26, #1
    b 3f
2:  and w25, w28, #0xff             ; the axis
    lsr w28, w28, #8
    movi d3, #0
    cmp w25, #0
    fcsel d0, d11, d3, eq
    cmp w25, #1
    fcsel d1, d12, d3, eq
    cmp w25, #2
    fcsel d2, d13, d3, eq
    fadd d4, d0, d1
    fadd d4, d4, d2
    fcmp d4, #0.0
    b.eq 8f
    mov w26, #1
3:  LITD d16, Lhalf
    LITD d17, Linset
    LITD d18, Lstand
    fmov d19, #1.5
    ldr w9, [x19, #PL_FLAGS]
    tst w9, #PF_SNEAK
    fcsel d18, d19, d18, ne
    LITD d19, Lstep
    tst w9, #POSE_LOW
    fcsel d18, d19, d18, ne
    SCALED 16, 19
    SCALED 18, 19
    fadd d8, d8, d0
    fadd d9, d9, d1
    fadd d10, d10, d2
    fsub d3, d8, d16                ; the box at the end, a little smaller
    fadd d3, d3, d17
    fadd d6, d8, d16
    fsub d6, d6, d17
    fadd d4, d9, d17
    fadd d7, d9, d18
    fsub d7, d7, d17
    fsub d5, d10, d16
    fadd d5, d5, d17
    fadd d19, d10, d16
    fsub d19, d19, d17
    stp d3, d4, [x24, #IN_F]
    stp d5, d6, [x24, #IN_F+16]
    stp d7, d19, [x24, #IN_F+32]
    fmov d14, d4                    ; the lowest the feet got
    fsub d20, d4, d1
    fminnm d14, d14, d20
    fcvtms w0, d3                   ; its cells
    fcvtms w1, d4
    fcvtms w2, d5
    fcvtms w3, d6
    fcvtms w4, d7
    fcvtms w5, d19
    fsub d3, d3, d0                 ; and those at the start
    fsub d4, d4, d1
    fsub d5, d5, d2
    fsub d6, d6, d0
    fsub d7, d7, d1
    fsub d19, d19, d2
    fcvtms w6, d3
    fcvtms w7, d4
    fcvtms w8, d5
    fcvtms w9, d6
    fcvtms w10, d7
    fcvtms w11, d19
    stp w6, w7, [x24, #IN_A]
    stp w8, w9, [x24, #IN_A+8]
    stp w10, w11, [x24, #IN_A+16]
    LOWER 0, 6
    LOWER 1, 7
    LOWER 2, 8
    UPPER 3, 9
    UPPER 4, 10
    UPPER 5, 11
    stp w0, w1, [x24, #IN_U]
    stp w2, w3, [x24, #IN_U+8]
    stp w4, w5, [x24, #IN_U+16]
    fadd d3, d0, d1                 ; one of them has a way
    fadd d3, d3, d2
    fmul d4, d3, d3
    LITD d5, Lfar2
    fcmp d4, d5
    cset w9, gt
    str w9, [x24, #IN_FAR]
    ; most ways touch nothing of all this
    add x21, x24, #IN_U
    mov w22, #0x0201                ; x, y, z: any order
    lsl w22, w22, #8
    mov w23, #3
    mov w15, #0
    bl Lwalk
    cbz w15, 8f
    fabs d4, d3
    LITD d5, Lbelow
    fcmp d4, d5
    b.pl 4f
    MOV32 w22, 0x000102             ; next to no way: z outside, then y, x, upwards
    b 6f
4:  fcmp d3, #0.0                   ; backwards on this axis or on none
    mov w9, #3
    csel w23, w25, w9, mi
    ; the box at the start: y, then the axis of the way, then the other; for y itself x and z
    MOV32 w22, 0x020001
    mov w9, #0x000201
    cmp w25, #2
    csel w22, w9, w22, eq
    add x21, x24, #IN_A
    mov w15, #1
    bl Lwalk
    ; and what it met after that, layer by layer
    add x21, x24, #IN_U
    MOV32 w22, 0x020100             ; x: x y z
    cmp w25, #0
    b.eq 6f
    MOV32 w22, 0x020001             ; y: y x z
    MOV32 w9, 0x000102              ; z: z y x
    cmp w25, #2
    csel w22, w9, w22, eq
6:  mov w15, #1
    bl Lwalk
8:  sub w27, w27, #1
    b 1b
99: LEAVE

; Lwalk(x21 i32[6] cells, w22 axes: outer, middle << 8, inner << 16, w23 the axis to go down on, w15): with w15 0 only looks:
; w15 = 1 as soon as there is one of PC_SPECIAL. Else Ltouch for each. Keeps d3.
Lwalk:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str w15, [sp, #16]
    str d3, [sp, #24]
    str wzr, [x24, #IN_I]
1:  and w9, w22, #0xff
    ldr w10, [x24, #IN_I]
    bl 90f
    b.gt 9f
    str wzr, [x24, #IN_I+4]
2:  ubfx w9, w22, #8, #8
    ldr w10, [x24, #IN_I+4]
    bl 90f
    b.gt 8f
    str wzr, [x24, #IN_I+8]
3:  ubfx w9, w22, #16, #8
    ldr w10, [x24, #IN_I+8]
    bl 90f
    b.gt 7f
    ldp w0, w1, [x24, #IN_C]
    ldr w2, [x24, #IN_C+8]
    bl Lcell
    mov w9, #PC_SPECIAL
    tst w0, w9
    b.eq 6f
    ldr w15, [sp, #16]
    cbz w15, 5f
    bl Ltouch
6:  ldr w9, [x24, #IN_I+8]
    add w9, w9, #1
    str w9, [x24, #IN_I+8]
    b 3b
7:  ldr w9, [x24, #IN_I+4]
    add w9, w9, #1
    str w9, [x24, #IN_I+4]
    b 2b
8:  ldr w9, [x24, #IN_I]
    add w9, w9, #1
    str w9, [x24, #IN_I]
    b 1b
5:  mov w15, #1
    b 91f
9:  ldr w15, [sp, #16]
91: ldr d3, [sp, #24]
    ldp x29, x30, [sp], #48
    ret
90: ldr w11, [x21, w9, uxtw #2]     ; the cell's place on axis w9, the w10th; gt: past the end
    add x12, x21, #12
    ldr w12, [x12, w9, uxtw #2]
    sub w13, w12, w11
    add w11, w11, w10
    sub w12, w12, w10
    cmp w9, w23
    csel w11, w12, w11, eq
    add x12, x24, #IN_C
    str w11, [x12, w9, uxtw #2]
    cmp w10, w13
    ret

; one touched cell: w0 its bits, IN_C, d14 the lowest height of the box. Clobbers w0-w17
Ltouch:
    SAVELR
    ldp w1, w2, [x24, #IN_C]
    ldr w3, [x24, #IN_C+8]
    add x9, x24, #IN_LIST
    ldr w10, [x24, #IN_N]
1:  cbz w10, 2f
    ldp w11, w12, [x9]
    ldr w13, [x9, #8]
    add x9, x9, #16
    sub w10, w10, #1
    cmp w11, w1
    ccmp w12, w2, #0, eq
    ccmp w13, w3, #0, eq
    b.ne 1b
    b 9f                            ; had its turn
2:  tbz w0, #2, 3f                  ; PC_SNOW
    ldr s0, [x19, #PL_FALL]         ; the snow that caught a fall is only 0.9 high
    fmov s1, #2.5
    fcmp s0, s1
    b.le 3f
    scvtf d0, w2
    LITD d1, Lsnowtop
    fadd d0, d0, d1
    fcmp d14, d0
    b.pl 9f
3:  ldr w10, [x24, #IN_N]
    cmp w10, #IN_MAX
    b.hs 4f
    stp w1, w2, [x9]
    str w3, [x9, #8]
    add w10, w10, #1
    str w10, [x24, #IN_N]
4:  tbnz w0, #10, 6f                ; PC_BUBBLE
    tbnz w0, #14, 8f                ; PC_HONEY
    mov w10, #2
    tst w0, #PC_WEB
    b.ne 5f
    mov w10, #3
    tst w0, #PC_BERRY
    b.ne 5f
    ldr w9, [x19, #PL_FLAGS]
    orr w9, w9, #(1 << SNOW_BIT)
    str w9, [x19, #PL_FLAGS]
    bl Lfeet
    tst w0, #PC_SNOW
    b.eq 9f
    mov w10, #1
5:  ldr w9, [x19, #PL_FLAGS]        ; makeStuckInBlock
    tbnz w9, #1, 9f                 ; PF_FLY
    bfi w9, w10, #STUCK_BIT, #2
    str w9, [x19, #PL_FLAGS]
    str wzr, [x19, #PL_FALL]
    cmp w10, #2
    b.ne 9f
    ADR x9, _player_fx
    ldr w9, [x9, #MV_BITS]
    ubfx w9, w9, #3, #1             ; MVB_WEAVE
    ldrb w10, [x19, #PL_GLIDEBITS]
    bfi w10, w9, #6, #1             ; GB_WEAVE
    strb w10, [x19, #PL_GLIDEBITS]
    b 9f
    ; a bubble column the box is still in at the end of the segment, or any after a long one (is_precise)
6:  ldr w9, [x19, #PL_FLAGS]
    tbnz w9, #1, 9f                 ; PF_FLY
    ldr w9, [x24, #IN_FAR]
    cbnz w9, 7f
    ldp d0, d1, [x24, #IN_F]
    ldp d2, d3, [x24, #IN_F+16]
    ldp d4, d5, [x24, #IN_F+32]
    scvtf d6, w1
    scvtf d7, w2
    scvtf d16, w3
    fmov d17, #1.0
    fcmp d3, d6
    b.le 9f
    fcmp d4, d7
    b.le 9f
    fcmp d5, d16
    b.le 9f
    fadd d6, d6, d17
    fadd d7, d7, d17
    fadd d16, d16, d17
    fcmp d0, d6
    b.pl 9f
    fcmp d1, d7
    b.pl 9f
    fcmp d2, d16
    b.pl 9f
7:  str w0, [x24, #IN_BITS]
    mov w0, w1
    add w1, w2, #1
    mov w2, w3
    bl _world_get_block
    STATEREC 9, 0, 10
    ldrb w10, [x9, #ST_FLUID]
    ldr w9, [x9, #ST_FLAGS]
    and w9, w9, #SF_COLLIDES
    orr w9, w9, w10                 ; 0: the column ends here
    ldr w0, [x24, #IN_BITS]
    ldr d0, [x19, #PL_VEL+8]
    tbz w0, #11, 71f                ; PC_DRAG
    LITD d1, L003
    fsub d0, d0, d1
    LITD d1, L09d
    LITD d2, L03d
    cmp w9, #0
    fcsel d1, d1, d2, eq
    fneg d1, d1
    fmaxnm d0, d1, d0
    b 72f
71: LITD d1, L01
    LITD d2, L006
    cmp w9, #0
    fcsel d1, d1, d2, eq
    fadd d0, d0, d1
    LITD d1, L1p8
    LITD d2, L07
    fcsel d1, d1, d2, eq
    fminnm d0, d1, d0
72: str d0, [x19, #PL_VEL+8]
    cbz w9, 9f
    str wzr, [x19, #PL_FALL]
    b 9f
    ; honey_block_inside: who falls along its side, not on top of it, slides at a steady 0.05
8:  ldr w9, [x19, #PL_FLAGS]
    tbnz w9, #0, 9f                 ; PF_GROUND
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    scvtf d3, w2
    LITD d4, Lhoneytop
    fadd d3, d3, d4
    LITD d16, Leps
    fsub d3, d3, d16
    fcmp d1, d3
    b.gt 9f
    ldr d3, [x19, #PL_VEL+8]
    LITSD 4, F_0_98
    LITD d5, L008
    fdiv d3, d3, d4
    fadd d3, d3, d5                 ; the speed before gravity and air
    LITD d6, Lminus008
    fcmp d3, d6
    b.ge 9f
    fmov d7, #0.5
    scvtf d1, w1
    fadd d1, d1, d7
    fabd d0, d1, d0
    scvtf d1, w3
    fadd d1, d1, d7
    fabd d2, d1, d2
    LITD d1, Lhalf
    SCALED 1, 7
    LITD d7, Lhoneyhalf
    fadd d1, d7, d1
    fadd d0, d0, d16
    fadd d2, d2, d16
    fcmp d0, d1
    b.gt 81f
    fcmp d2, d1
    b.le 9f
81: LITD d6, Lminus005
    LITD d7, Lminus013
    fcmp d3, d7
    b.pl 82f
    fdiv d3, d6, d3
    ldr d0, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    fmul d0, d0, d3
    fmul d2, d2, d3
    str d0, [x19, #PL_VEL]
    str d2, [x19, #PL_VEL+16]
82: fsub d6, d6, d5
    fmul d6, d6, d4
    str d6, [x19, #PL_VEL+8]
    str wzr, [x19, #PL_FALL]
    ldrb w9, [x19, #PL_GLIDEBITS]
    orr w9, w9, #GB_HONEY
    strb w9, [x19, #PL_GLIDEBITS]
9:  RETLR

; Laccelerate(s0 speed): move_relative, adds the turned input to the velocity
Laccelerate:
    SAVELR
    ldr s1, [x19, #PL_YAW]
    add x0, x20, #FR_ACC
    add x1, x20, #FR_IN
    bl _jm_input_vector
    ldp d0, d1, [x20, #FR_ACC]
    ldr d2, [x20, #FR_ACC+16]
    fsub d3, d0, d0                 ; NaN if any part is not finite
    fsub d4, d1, d1
    fsub d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fcmp d3, d3
    b.vs 1f
    ldp d3, d4, [x19, #PL_VEL]
    ldr d5, [x19, #PL_VEL+16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x19, #PL_VEL]
    str d5, [x19, #PL_VEL+16]
1:  RETLR

; Lsupport(FR_SM): FR_SUP = x and z of the block that carries the player: the closest one under the feet, or under where they
; were before the last move, FR_SM, when that ended past an edge.
Lsupport:
    SAVELR
    add x0, x20, #FR_BOX
    mov x1, x19
    ldr w2, [x19, #PL_FLAGS]
    bl Lbody
    ldp d0, d1, [x0]
    ldp d2, d3, [x0, #16]
    ldr d5, [x0, #40]
    LITD d6, Lfoot
    fsub d6, d1, d6
    stp d0, d6, [x20, #FR_Q]
    stp d2, d3, [x20, #FR_Q+16]
    stp d1, d5, [x20, #FR_Q+32]
    add x0, x20, #FR_Q
    mov x1, x19
    add x2, x20, #FR_SUP
    bl Lnearest
    cbnz w0, 1f
    ldp d6, d7, [x20, #FR_SM]
    ldp d0, d1, [x20, #FR_Q]
    ldp d2, d3, [x20, #FR_Q+16]
    ldr d5, [x20, #FR_Q+40]
    fsub d0, d0, d6
    fsub d3, d3, d6
    fsub d2, d2, d7
    fsub d5, d5, d7
    str d0, [x20, #FR_Q]
    stp d2, d3, [x20, #FR_Q+16]
    str d5, [x20, #FR_Q+40]
    add x0, x20, #FR_Q
    mov x1, x19
    add x2, x20, #FR_SUP
    bl Lnearest
    cbnz w0, 1f
    ldr d0, [x19, #PL_POS]
    ldr d1, [x19, #PL_POS+16]
    fcvtms w0, d0
    fcvtms w2, d1
    stp w0, w2, [x20, #FR_SUP]
1:  RETLR

; Lspeed() -> s0 the attribute movement_speed (motion.rs speed, set_sprint_modifier). Leaf, d1 d2 w9 x10.
Lspeed:
    ADR x10, _player_fx
    ldp d1, d2, [x10]               ; MV_SPEED, MV_ADD
    LITSD 0, F_0_1
    fadd d0, d0, d2
    fmul d0, d0, d1
    ldr w9, [x19, #PL_FLAGS]
    tbz w9, #2, 1f                  ; PF_SPRINT
    LITSD 1, F_0_3
    fmov d2, #1.0
    fadd d1, d1, d2
    fmul d0, d0, d1
1:  fcvt s0, d0
    ret

; Lthreshold() -> d3 swimming.rs fluid_jump_threshold: how deep a fluid is before whoever stands in it swims up instead of jumping, 0.4, or 0
; with eyes lower than that. Leaf, d0 w9 x17
Lthreshold:
    ldr w9, [x19, #PL_FLAGS]
    LITSD 0, F_1_62
    LITSD 3, F_1_27
    tst w9, #PF_SNEAK
    fcsel d0, d0, d3, eq
    LITSD 3, F_LOWEYE
    tst w9, #POSE_LOW
    fcsel d0, d0, d3, eq
    SCALED 0, 3
    LITD d3, L04
    fcmp d0, d3
    movi d0, #0
    fcsel d3, d0, d3, mi
    ret

; Lgrav() -> d0 living_motion.rs effective_gravity at the speed the player has. Leaf, d1 x9.
Lgrav:
    ATTR d0, PA_GRAVITY
    ldr d1, [x19, #PL_VEL+8]
    fcmp d1, #0.0
    b.hi 1f
    ADR x9, _player_fx
    ldr w9, [x9, #MV_BITS]
    tbz w9, #0, 1f                  ; MVB_SLOWFALL
    LITD d16, Lslowfall
    fminnm d0, d0, d16
1:  ret

; Lswap_scale(): the scale of now and that of the last move change places. Leaf, d1 d2 x9 x10
Lswap_scale:
    ADR x9, _player_attr
    ADR x10, Lscale_was
    ldr d1, [x9, #PA_SCALE]
    ldr d2, [x10]
    str d2, [x9, #PA_SCALE]
    str d1, [x10]
    ret

; Lfriction() -> s0 friction of the block that carries the player
Lfriction:
    SAVELR
    ldp d0, d1, [x20, #FR_DX]
    stp d0, d1, [x20, #FR_SM]
    bl Lswap_scale
    bl Lsupport
    bl Lswap_scale
    ldp w0, w2, [x20, #FR_SUP]
    ldr d0, [x19, #PL_POS+8]
    LITSD 1, F_SUPPORT
    fsub d0, d0, d1
    fcvtms w1, d0
    bl _world_get_block
    STATEREC 9, 0, 10
    ldr s0, [x9, #ST_FRICTION]
    fcmp s0, #0.0
    b.gt 2f
    LITS s0, F_0_6
2:  RETLR

; Ltravel_air(): walking, falling and flying
Ltravel_air:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d8, [sp, #16]
    ldr w9, [x19, #PL_FLAGS]
    fmov s8, #1.0
    tbz w9, #0, 2f
    bl Lfriction
    fmov s1, #1.0                   ; modified_friction
    fsub s0, s1, s0
    ATTR d2, PA_FRICTION
    fcvt s2, d2
    fmul s0, s0, s2
    fsub s0, s1, s0
    movi d2, #0
    fmaxnm s0, s0, s2
    fminnm s8, s0, s1
    ; On the ground: full walking speed, less on slippery blocks
    bl Lspeed
    fmul s1, s8, s8
    fmul s1, s1, s8
    LITS s2, F_0_216
    fdiv s1, s2, s1
    fmul s1, s0, s1
    LITS s2, F_0_6                  ; f64(friction) > 0.6 is friction >= 0.6f
    fcmp s8, s2
    fcsel s0, s1, s0, ge
    b 3f
2:  LITS s0, F_0_02
    LITS s1, F_0_026
    tst w9, #PF_FLY
    b.eq 1f
    bl Lfly_speed
    fadd s1, s0, s0
1:  tst w9, #PF_SPRINT
    fcsel s0, s0, s1, eq
3:  bl Laccelerate
    bl Lclimb_limit
    bl Lmove
    bl Lgrav                        ; by the speed before a climb changes it
    str d0, [x20, #FR_GRAV]
    bl Lclimb_up
    ldp d0, d1, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    ADR x9, _player_fx
    ldr w9, [x9, #MV_LEVIT]
    tbnz w9, #31, 4f
    add w9, w9, #1                  ; Levitation
    scvtf d3, w9
    LITD d4, L005
    fmul d3, d4, d3
    fsub d3, d3, d1
    LITD d4, L02
    fmul d3, d3, d4
    fadd d1, d1, d3
    b 5f
4:  ldr d3, [x20, #FR_GRAV]
    fsub d1, d1, d3
5:
    LITS s4, F_0_91
    bl Ldrag_of
    fmul s3, s8, s4
    fcvt d3, s3
    bl Ldrag
    fcvt d4, s4
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d3
    stp d0, d1, [x19, #PL_VEL]
    str d2, [x19, #PL_VEL+16]
    ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lsink(d1 vertical speed, w9 PL_FLAGS) -> d1: fluid_falling_adjusted_movement. A sixteenth of the gravity, or a steady 0.003 down
; when that is next to nothing; none for a sprinter. Leaf, d5-d7 d16 w10
Lsink:
    tbnz w9, #2, 9f                 ; PF_SPRINT
    ldr d5, [x20, #FR_GRAV]
    fcmp d5, #0.0
    b.eq 9f
    fmov d6, #16.0
    fdiv d5, d5, d6
    fsub d5, d1, d5
    ldr w10, [x20, #FR_FALLING]
    cbz w10, 1f
    LITD d6, L0005
    fabd d6, d1, d6
    LITD d7, L0003
    fcmp d6, d7
    b.mi 1f
    fabs d6, d5
    fcmp d6, d7
    b.pl 1f
    LITD d5, Lminus003
1:  fmov d1, d5
9:  ret

; Ltravel_fluid(): water wins over lava. Ends with the hop out onto a bank.
Ltravel_fluid:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d8, [sp, #16]
    ldr d8, [x19, #PL_POS+8]
    bl Lgrav
    str d0, [x20, #FR_GRAV]
    fcmp d1, #0.0
    cset w9, ls
    str w9, [x20, #FR_FALLING]
    LITS s0, F_0_02
    ldr w9, [x19, #PL_FLAGS]
    tbz w9, #4, 5f                  ; PF_INWATER
    LITS s4, F_0_9                  ; a sprinter keeps more of the way to the side
    LITS s3, F_0_8
    tst w9, #PF_SPRINT
    fcsel s4, s4, s3, ne
    ADR x10, _player_fx
    ldr s5, [x10, #MV_WATER]        ; Depth Strider, half of it without ground
    ATTR d6, PA_WATER
    fcvt s7, d6
    fcmp d6, d6
    fcsel s5, s5, s7, vs
    fmov s6, #0.5
    fmul s6, s5, s6
    tst w9, #PF_GROUND
    fcsel s5, s5, s6, ne
    fcmp s5, #0.0
    b.le 3f
    LITS s6, F_0_546
    fsub s6, s6, s4
    fmul s6, s6, s5
    fadd s4, s4, s6
    bl Lspeed
    LITS s6, F_0_02
    fsub s0, s0, s6
    fmul s0, s0, s5
    fadd s0, s6, s0
3:  ADR x10, _player_fx
    ldr w9, [x10, #MV_BITS]
    LITS s3, F_0_96
    tst w9, #MVB_DOLPHIN
    fcsel s4, s4, s3, eq
    str s4, [x20, #FR_SLOW]
5:  bl Laccelerate
    bl Lmove
    ldr w9, [x19, #PL_FLAGS]        ; dragged_velocity: up a ladder in water, not in lava
    mov w10, #(PF_INWATER | PF_HCOLLIDE)
    bics wzr, w10, w9
    b.ne 1f
    bl Lclimbable
    cbz w0, 1f
    LITD d0, L02
    str d0, [x19, #PL_VEL+8]
1:  ldp d0, d1, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    LITSD 3, F_0_8
    ldr w9, [x19, #PL_FLAGS]
    tbz w9, #4, 1f                  ; PF_INWATER
    ldr s4, [x20, #FR_SLOW]
    fcvt d4, s4
    fmul d0, d0, d4
    fmul d1, d1, d3
    fmul d2, d2, d4
    bl Lsink
    b 3f
1:  fmov d4, #0.5
    fmul d0, d0, d4
    fmul d2, d2, d4
    fmov d17, d0
    fmov d18, d3
    bl Lthreshold
    fmov d16, d3
    fmov d0, d17
    fmov d3, d18
    ldr d7, [x20, #FR_LAVA]
    fcmp d7, d16
    b.gt 2f
    fmul d1, d1, d3
    bl Lsink
    b 4f
2:  fmul d1, d1, d4
4:  ldr d5, [x20, #FR_GRAV]
    fmov d4, #0.25
    fcmp d5, #0.0
    b.eq 3f
    fmul d4, d5, d4
    fsub d1, d1, d4
    movi d4, #0                     ; add_extra_gravity adds 0 to the sides: no -0
    fadd d0, d0, d4
    fadd d2, d2, d4
3:  stp d0, d1, [x19, #PL_VEL]
    str d2, [x19, #PL_VEL+16]

    ; jump_out_of_fluid: pushing against a bank with free space 0.6 up, jumping or swimming
    ldr w10, [x20, #FR_JUMP]
    ubfx w11, w9, #SWIM_BIT, #1
    orr w10, w10, w11
    cbz w10, 9f
    tbz w9, #5, 9f                  ; PF_HCOLLIDE
    add x0, x20, #FR_Q
    mov x1, x19
    mov w2, w9
    bl Lbody
    ldp d0, d1, [x19, #PL_VEL]
    ldr d2, [x19, #PL_VEL+16]
    LITD d3, Lstep
    fadd d1, d1, d3
    ldr d3, [x19, #PL_POS+8]
    fsub d1, d1, d3
    fadd d1, d1, d8
    ldp d3, d4, [x0]
    ldp d5, d6, [x0, #16]
    ldp d7, d16, [x0, #32]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    fadd d6, d6, d0
    fadd d7, d7, d1
    fadd d16, d16, d2
    stp d3, d4, [x0]
    stp d5, d6, [x0, #16]
    stp d7, d16, [x0, #32]
    mov x1, #0
    bl Lscan
    cbnz w0, 9f
    add x0, x20, #FR_Q
    mov w1, #0
    bl Lliquid
    cbnz w0, 9f
    LITSD 0, F_0_3
    str d0, [x19, #PL_VEL+8]
9:  ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Ljump(): jump_from_ground, with the sprint's push forward
Ljump:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d8, [sp, #16]
    ldp d6, d7, [x20, #FR_DX]
    mov w0, #ST_JUMP
    bl Lswap_scale
    bl Lfactor
    bl Lswap_scale
    ATTR d1, PA_JUMP
    fcvt s1, d1
    fmul s0, s1, s0
    movi d1, #0
    ADR x9, _player_fx
    ldr w9, [x9, #MV_JUMP]
    tbnz w9, #31, 2f
    scvtf s1, w9                    ; Jump Boost
    fmov s2, #1.0
    fadd s1, s1, s2
    LITS s2, F_0_1
    fmul s1, s2, s1
2:  fadd s0, s0, s1
    LITS s1, F_1EM5
    fcmp s0, s1
    b.ls 1f
    fcvt d0, s0
    ldr d1, [x19, #PL_VEL+8]
    fmax d0, d0, d1
    str d0, [x19, #PL_VEL+8]
    ldr w9, [x19, #PL_FLAGS]
    tbz w9, #2, 1f                  ; PF_SPRINT
    ldr s0, [x19, #PL_YAW]
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d8, s0
    fmov d0, d8
    bl _jm_sin
    fneg s0, s0
    fcvt d0, s0
    LITD d1, L02
    fmul d0, d0, d1
    ldr d1, [x19, #PL_VEL]
    fadd d0, d1, d0
    str d0, [x19, #PL_VEL]
    fmov d0, d8
    bl _jm_cos
    fcvt d0, s0
    LITD d1, L02
    fmul d0, d0, d1
    ldr d1, [x19, #PL_VEL+16]
    fadd d0, d1, d0
    str d0, [x19, #PL_VEL+16]
1:  ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lglide(x19 PL, w21 flags, also in PL_FLAGS, w22 input) -> w21: a glide starts with a fresh press of the jump key in the
; air, and ends a tick after the ground, a flight or a lost elytra. motion.rs player_movement_tick_with_fluids
Lglide:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x23, x24, [sp, #16]
    ubfx w24, w22, #4, #1           ; IN_JUMP
    ubfx w9, w21, #JUMPED_BIT, #1
    bfi w21, w24, #JUMPED_BIT, #1
    bic w24, w24, w9                ; fresh
    tbz w21, #ENDING_BIT, 1f
    and w21, w21, #~(1 << ENDING_BIT)
    and w21, w21, #~(1 << GLIDE_BIT)
1:  ldrb w9, [x19, #PL_GLIDEBITS]
    and w10, w9, #~2
    strb w10, [x19, #PL_GLIDEBITS]
    ubfx w10, w21, #1, #1
    eor w9, w9, w10
    bic w24, w24, w9                ; not the press that began or ended a flight
    ubfx w9, w21, #GLIDE_BIT, #1
    orr w9, w9, w24
    cbz w9, 9f
    mov w23, #0
    ADR x9, _player_glide_fn
    ldr x9, [x9]
    cbz x9, 2f
    mov w0, #0
    mov x1, x19
    blr x9
    mov w23, w0
2:  tst w21, #(PF_GROUND | PF_FLY)
    cset w9, eq
    and w9, w9, w23                 ; can glide on
    tbnz w21, #GLIDE_BIT, 3f
    cbz w9, 9f
    mov w10, #(PF_INWATER | PF_INLAVA)
    tst w21, w10
    b.ne 9f
    str w9, [x29, #32]
    bl Lclimbable
    ldr w9, [x29, #32]
    cbnz w0, 9f
    orr w21, w21, #(1 << GLIDE_BIT)
3:  LITD d0, Lminus05
    ldr d1, [x19, #PL_VEL+8]
    fcmp d1, d0
    b.le 4f
    ldrb w10, [x19, #PL_GLIDEBITS]
    orr w10, w10, #2
    strb w10, [x19, #PL_GLIDEBITS]
    ldr s0, [x19, #PL_FALL]
    fmov s1, #1.0
    fminnm s0, s0, s1
    str s0, [x19, #PL_FALL]
4:  cbnz w9, 5f
    tbnz w23, #1, 9f                ; a server says when it ends
    orr w21, w21, #(1 << ENDING_BIT)
    b 9f
5:  ldrh w9, [x19, #PL_GLIDETICKS]
    add w9, w9, #1
    mov w10, #20
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    cbnz w9, 9f
    mov w0, #2
    mov x1, x19
    ADR x9, _player_glide_fn
    ldr x9, [x9]
    blr x9
9:  str w21, [x19, #PL_FLAGS]
    ldp x23, x24, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Ltravel_glide(): travelFallFlying. A wall that takes more than 0.3 of the speed hurts
Ltravel_glide:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d8, [sp, #16]
    ldr d0, [x19, #PL_VEL]
    ldr d1, [x19, #PL_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d8, d0
    mov w0, #1
    mov x1, x19
    ADR x9, _player_glide_fn
    ldr x9, [x9]
    cbz x9, 9f
    blr x9
    bl Lmove
    ldr w9, [x19, #PL_FLAGS]
    tbz w9, #5, 9f                  ; PF_HCOLLIDE
    ldr d0, [x19, #PL_VEL]
    ldr d1, [x19, #PL_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    fsub d0, d8, d0
    fmov d1, #10.0
    fmul d0, d0, d1
    fmov d1, #3.0
    fsub d0, d0, d1
    fcvt s0, d0
    fcmp s0, #0.0
    b.le 9f
    mov w0, #3
    mov x1, x19
    ADR x9, _player_glide_fn
    ldr x9, [x9]
    blr x9
9:  ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lfloats() -> w0 not 0 with Slow Falling or Levitation. Leaf, x9 w10.
Lfloats:
    ADR x9, _player_fx
    ldp w10, w0, [x9, #MV_LEVIT]    ; MV_BITS
    and w0, w0, #MVB_SLOWFALL
    mvn w10, w10
    orr w0, w0, w10, lsr #31
    ret

; Lbase(x19 PL, x20 frame, w21 flags, w1 1: currents push) -> w21, FR_WATER, FR_UNDER: the effects, the fluids the player is in, and
; whether it swims. Entity.baseTick. Clobbers w23-w25
Lbase:
    SAVELR
    mov w25, w1
    ADR x9, _player_fx_fn
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x19
    blr x9
1:  mov x0, x19
    mov w1, w25
    bl Lfluids
    stp d0, d1, [x20, #FR_WATER]
    mov w9, #(PF_INWATER | PF_INLAVA | PF_EYEWATER)
    bic w21, w21, w9
    orr w21, w21, w0

    ; Player.updateSwimming (fluid_base_tick): a sprinter whose eyes were under water begins to swim, and goes on as long
    ; as it touches water
    ubfx w23, w21, #UNDER_BIT, #1
    str w23, [x20, #FR_UNDER]
    ubfx w9, w21, #6, #1            ; PF_EYEWATER, for the next tick
    bfi w21, w9, #UNDER_BIT, #1
    ubfx w24, w21, #SWIM_BIT, #1
    bfi w21, wzr, #SWIM_BIT, #1
    and w9, w21, #(PF_FLY | PF_SPRINT)
    cmp w9, #PF_SPRINT
    b.ne 6f
    ubfx w9, w21, #4, #1            ; PF_INWATER
    cbnz w24, 5f
    cbz w23, 6f
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl _world_get_block
    FLUIDOF 9, 0, 10
    cmp w9, #1                      ; water at the feet
    cset w9, eq
5:  bfi w21, w9, #SWIM_BIT, #1
6:  RETLR

; Lafter(x19 PL, x20 frame, w22 input, s15 health) -> w21 flags: what the way from PL_PREV to PL_POS did: blocks it went through, the
; fall and where it ended. PF_GROUND says whether it stands now. Clobbers d9
Lafter:
    SAVELR
    ; Fall distance. Water anywhere along the way ends the fall, lava halves it each tick.
    bl Linside
    ldr w21, [x19, #PL_FLAGS]
    ldrh w9, [x19, #PL_GLIDETICKS]
    add w9, w9, #1
    mov w10, #40000                 ; keeps the count of 20s when it has to start over
    cmp w9, w10
    csel w9, w9, wzr, lo
    tst w21, #(1 << GLIDE_BIT)
    csel w9, w9, wzr, ne
    strh w9, [x19, #PL_GLIDETICKS]
    ldr s0, [x19, #PL_FALL]
    fcvt d9, s0
    bl Lfloats
    cbz w0, 31f
    movi d9, #0
31: ldr d0, [x19, #PL_POS+8]
    ldr d1, [x19, #PL_PREV+8]
    fsub d0, d0, d1
    fcmp d0, #0.0
    fsub d1, d9, d0
    fcsel d9, d1, d9, mi
    tbnz w21, #1, 1f
    fcmp d9, #0.0
    b.eq 2f
    add x0, x20, #FR_Q
    mov x1, x19
    mov w2, w21
    bl Lbody
    LITD d0, Ldeflate
    bl Lshrink
    ldp d0, d1, [x19, #PL_PREV]
    ldp d2, d3, [x19, #PL_POS]
    fsub d0, d0, d2
    fsub d1, d1, d3
    ldr d2, [x19, #PL_PREV+16]
    ldr d3, [x19, #PL_POS+16]
    fsub d2, d2, d3
    ldp d3, d4, [x0]
    ldp d5, d6, [x0, #16]
    ldp d7, d16, [x0, #32]
    EXPAND d3, d6, d0, d17
    EXPAND d4, d7, d1, d17
    EXPAND d5, d16, d2, d17
    stp d3, d4, [x0]
    stp d5, d6, [x0, #16]
    stp d7, d16, [x0, #32]
    mov w1, #1                      ; water
    bl Lliquid
    cbnz w0, 1f
    tbz w21, #7, 2f
    fmov d0, #0.5
    fmul d9, d9, d0
    b 2f
1:  movi d9, #0
2:  tbz w21, #0, 5f
    fcmp d9, #0.0
    b.le 3f
    ldrb w9, [x19, #PL_GLIDEBITS]
    orr w9, w9, #GB_LANDED
    strb w9, [x19, #PL_GLIDEBITS]
3:
    ; Landed: 1 damage per block past 3, and flight ends
    ldr w9, [x19, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.eq 4f
    LITD d0, Lsafe_fall
    fsub d0, d9, d0
    frintm d0, d0
    fcmp d0, #0.0
    b.le 4f
    fcvt s0, d0
    movi d1, #0
    fsub s0, s15, s0
    fmaxnm s0, s0, s1
    str s0, [x19, #PL_HEALTH]
4:  movi d9, #0
    bic w21, w21, #PF_FLY
5:  fcvt s0, d9
    str s0, [x19, #PL_FALL]
    ldr d0, [x20, #FR_RES]          ; update_soul_speed_block, on the ground as the move found it
    ldr d1, [x20, #FR_RES+16]
    stp d0, d1, [x20, #FR_SM]
    mov w0, #PC_SOUL
    LITD d0, Lsupport_y
    bl Lunder
    cbz w1, 6f
    ldrb w9, [x19, #PL_GLIDEBITS]
    orr w9, w9, #GB_SOUL
    strb w9, [x19, #PL_GLIDEBITS]
6:  str w21, [x19, #PL_FLAGS]
    RETLR

; _player_sense(PL*, const f64 from[3]): what a tick finds out about a player somebody else moves, a guest of an opened world: from the
; place `from` to the one in PL_POS. As _player_tick, from the same code: water, lava and eyes under water, swimming, fall distance and
; the damage of a landing (off PL_HEALTH), blocks that end a fall, powder snow, climbing (PF_CLIMB), the pose and the eyes' height.
; Neither place nor speed changes, and no current pushes.
; Before it the caller sets what the client says: PL_POS, PF_GROUND, PF_SPRINT, PF_GLIDE and PF_FLY in PL_FLAGS, IN_SNEAK in PL_INPUT.
; Once a tick, also for one that stands still. Horizon: game/network/lan_actions/guest_body.rs.
FN _player_sense
    ENTER FR_SIZE
    mov x19, x0
    mov x20, sp
    ldp d8, d9, [x1]
    ldr d10, [x1, #16]
    ADR x9, Lpc
    ldr x9, [x9]
    cbnz x9, 1f
    bl Lpc_init
1:  ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    stp d8, d9, [x19, #PL_PREV]
    str d10, [x19, #PL_PREV+16]
    fsub d3, d0, d8                 ; Linside goes along the longer way first
    fsub d4, d1, d9
    fsub d5, d2, d10
    stp d3, d4, [x20, #FR_MOVE]
    str d5, [x20, #FR_MOVE+16]
    stp d3, d4, [x20, #FR_RES]
    str d5, [x20, #FR_RES+16]
    ldr s3, [x19, #PL_EYE]
    str s3, [x19, #PL_EYEPREV]
    fcvtms w0, d0
    fcvtms w1, d2
    asr w0, w0, #4
    asr w1, w1, #4
    bl _world_get_chunk             ; touchingUnloadedChunk: nothing is known there
    cbz x0, 9f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lt 9f
    ldp x27, x28, [x19, #PL_VEL]    ; the client's own
    ldr x26, [x19, #PL_VEL+16]
    ldr w21, [x19, #PL_FLAGS]
    MOV32 w9, (PFX_CLIMB | 1 << SNOW_BIT)
    bic w21, w21, w9
    ldr w9, [x19, #PL_MODE]
    cmp w9, #MODE_SPECTATOR
    b.ne 2f
    and w21, w21, #~PF_GROUND
    orr w21, w21, #PF_FLY
2:  ldrb w9, [x19, #PL_GLIDEBITS]   ; guest_glide_tick: a glide that is no dive keeps the fall at 1. The way stands in for the speed
    and w9, w9, #1
    tbz w21, #GLIDE_BIT, 21f
    LITD d0, Lminus05
    ldr d1, [x20, #FR_MOVE+8]
    fcmp d1, d0
    b.le 21f
    orr w9, w9, #2
    ldr s0, [x19, #PL_FALL]
    fmov s1, #1.0
    fminnm s0, s0, s1
    str s0, [x19, #PL_FALL]
21: strb w9, [x19, #PL_GLIDEBITS]
    ldr w22, [x19, #PL_INPUT]
    ldr s15, [x19, #PL_HEALTH]
    mov w1, #0
    bl Lbase
    str w21, [x19, #PL_FLAGS]
    and w24, w21, #PF_FLY           ; a landing does not end its flight: its client says so
    bl Lafter
    orr w21, w21, w24
    bfi w21, wzr, #STUCK_BIT, #2    ; the client slows itself
    ldr d0, [x19, #PL_POS+8]        ; handlePlayerPositionChange: a way up ends the fall
    ldr d1, [x19, #PL_PREV+8]
    fcmp d0, d1
    b.le 3f
    str wzr, [x19, #PL_FALL]
3:  ldrb w9, [x19, #PL_GLIDEBITS]   ; server_block_damage slides after the fall is counted
    tbz w9, #2, 31f
    str wzr, [x19, #PL_FALL]
31: tbnz w21, #1, 4f                ; LivingEntity.handleOnClimbable
    bl Lclimbable
    cbz w0, 4f
    str wzr, [x19, #PL_FALL]
    orr w21, w21, #PFX_CLIMB
4:  str w21, [x19, #PL_FLAGS]
    stp x27, x28, [x19, #PL_VEL]
    str x26, [x19, #PL_VEL+16]
    bl Lsettle
9:  LEAVE

; _player_tick(PL*): one 20 Hz tick. Main thread.
FN _player_tick
    ENTER FR_SIZE
    mov x19, x0
    mov x20, sp
    ADR x9, Lpc
    ldr x9, [x9]
    cbnz x9, 1f
    bl Lpc_init
1:

    ; What the renderer interpolates from, before anything changes
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldr d3, [x19, #PL_PREV]
    ldr d4, [x19, #PL_PREV+16]
    fsub d3, d0, d3
    fsub d4, d2, d4
    stp d3, d4, [x20, #FR_DX]
    stp d0, d1, [x19, #PL_PREV]
    str d2, [x19, #PL_PREV+16]
    ldr s3, [x19, #PL_EYE]
    str s3, [x19, #PL_EYEPREV]
    ldr s3, [x19, #PL_BOB]
    str s3, [x19, #PL_BOBPREV]

    ; Nothing moves until there are blocks below
    fcvtms w0, d0
    fcvtms w1, d2
    asr w0, w0, #4
    asr w1, w1, #4
    bl _world_get_chunk
    cbz x0, 1f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.ge 2f
1:  stp xzr, xzr, [x19, #PL_VEL]
    str xzr, [x19, #PL_VEL+16]
    b Ltick_end

    ; Bob strength: up to 0.1 by the speed on the ground, from the state before the move
2:  ldrb w9, [x19, #PL_GLIDEBITS]
    and w9, w9, #~(GB_HONEY | GB_SHELF | GB_SOUL | GB_LANDED)
    strb w9, [x19, #PL_GLIDEBITS]
    ldr w21, [x19, #PL_FLAGS]
    ubfx w9, w21, #SNOW_BIT, #1
    str w9, [x20, #FR_SNOW]
    MOV32 w9, (PFX_CLIMB | 1 << SNOW_BIT)
    bic w21, w21, w9
    ldr w9, [x19, #PL_MODE]         ; a spectator always flies and never stands (creative_flight_toggle)
    cmp w9, #MODE_SPECTATOR
    b.ne 1f
    MOV32 w9, (PF_GROUND | PF_HCOLLIDE | PFX_MINOR)
    bic w21, w21, w9
    orr w21, w21, #PF_FLY
1:  ldr w22, [x19, #PL_INPUT]
    ldr s15, [x19, #PL_HEALTH]
    ldr d0, [x19, #PL_VEL]
    ldr d1, [x19, #PL_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    fcvt s0, d0
    LITS s1, F_0_1
    fmin s0, s1, s0
    movi d2, #0
    fcmp s15, #0.0
    fcsel s0, s0, s2, gt
    tst w21, #PF_GROUND
    fcsel s0, s0, s2, ne
    ldr s1, [x19, #PL_BOB]
    fsub s0, s0, s1
    LITS s2, 0x3ecccccd             ; 0.4
    fmul s0, s0, s2
    fadd s1, s1, s0
    str s1, [x19, #PL_BOB]

    ubfx w1, w21, #1, #1            ; PF_FLY: no current moves a flying player
    eor w1, w1, #1
    bl Lbase

    ; w26: isMovingSlowly, which slows walking and rules out starting a sprint. LocalPlayer.crouching first, by the last
    ; tick's sneak key (update_local_crouching), then the low pose out of water (moving_slowly_in)
    mov w26, #0
    tbnz w21, #1, 64f               ; PF_FLY
    tbnz w21, #SWIM_BIT, 64f
    tbnz w21, #SHIFT_BIT, 63f
    mov x0, x19
    mov w1, #0
    bl Lfits
    cbnz w0, 64f
63: mov x0, x19
    mov w1, #PF_SNEAK
    bl Lfits
    mov w26, w0
64: tbnz w21, #4, 65f               ; PF_INWATER
    ldrb w9, [x19, #PL_POSE]
    cmp w9, #3
    csinc w26, w26, wzr, ne
    tbnz w21, #GLIDE_BIT, 65f
    cmp w9, #1                      ; the pose of a glide that has just ended
    csinc w26, w26, wzr, ne
65:
    ; Keys to a direction: w24 left, w25 forward, each -1, 0 or 1
    ubfx w24, w22, #2, #1
    ubfx w9, w22, #3, #1
    sub w24, w24, w9
    and w25, w22, #1
    ubfx w9, w22, #1, #1
    sub w25, w25, w9

    mov w0, #0                      ; an item in use. Horizon's game.rs sync_player_body
    ADR x9, _player_use_fn
    ldr x9, [x9]
    cbz x9, 1f
    blr x9
1:  str w0, [x20, #FR_USE]
    str s0, [x20, #FR_USE+4]

    ; Sprint, sprint.rs Conditions: starts with the key, then lasts until forward ends, a wall stops it, or shallow water.
    ; A swimmer stops when it neither pushes forward nor sneaks nor stands, or leaves the water.
    cmp w25, #0
    cset w10, gt                    ; forward
    ldr w11, [x20, #FR_USE]
    ldr w12, [x20, #FR_UNDER]
    ubfx w13, w21, #4, #1           ; in water, not under it, not flying: too shallow
    bic w13, w13, w12
    ubfx w9, w21, #1, #1
    bic w13, w13, w9
    tbnz w21, #2, 72f
    cbz w10, 74f                    ; can_start
    tbz w22, #6, 74f                ; IN_SPRINT
    cbnz w13, 74f
    tst w11, #6                     ; not possible, or an item in use forbids it: one that runs goes on
    b.ne 74f
    cbnz w12, 71f
    cbnz w26, 74f
    tbnz w21, #GLIDE_BIT, 74f
71: orr w21, w21, #PF_SPRINT
72: tbnz w11, #2, 73f               ; should_stop
    tbz w21, #SWIM_BIT, 721f
    tbz w21, #4, 73f
    cbnz w10, 74f
    tbnz w21, #0, 74f
    tbnz w22, #5, 74f
    b 73f
721: cbnz w13, 73f
    cbz w10, 73f
    tbz w21, #5, 74f                ; PF_HCOLLIDE
    tbnz w21, #20, 74f              ; PFX_MINOR
73: bic w21, w21, #PF_SPRINT
74: ubfx w9, w22, #5, #1            ; IN_SNEAK
    bfi w21, w9, #SHIFT_BIT, #1
    str w21, [x19, #PL_FLAGS]

    ; modify_input: unit direction * 0.98 (* the item's share) (* 0.3 crouched), then stretched so that diagonal keys
    ; reach length 1 (InputQuirks' square movement)
    movi d0, #0
    movi d1, #0
    fcmp s15, #0.0
    b.le 5f                         ; the dead do not walk
    orr w9, w24, w25
    cbz w9, 5f
    scvtf s0, w24
    scvtf s1, w25
    fmul s2, s0, s0
    fmul s3, s1, s1
    fadd s2, s2, s3
    fcvt d2, s2
    fsqrt d2, d2
    fcvt s2, d2
    fdiv s0, s0, s2
    fdiv s1, s1, s2
    LITS s2, F_0_98
    fmul s0, s0, s2
    fmul s1, s1, s2
    ldr w9, [x20, #FR_USE]
    tbz w9, #0, 1f
    ldr s2, [x20, #FR_USE+4]
    fmul s0, s0, s2
    fmul s1, s1, s2
1:  cbz w26, 1f
    ATTR d2, PA_SNEAK
    fcvt s2, d2
    fmul s0, s0, s2
    fmul s1, s1, s2
1:  fmul s2, s0, s0
    fmul s3, s1, s1
    fadd s2, s2, s3
    fcvt d2, s2
    fsqrt d2, d2
    fcvt s2, d2                     ; length
    fcmp s2, #0.0
    b.ls 5f                         ; an item that leaves none
    fmov s7, #1.0
    fdiv s3, s7, s2
    fmul s0, s0, s3
    fmul s1, s1, s3
    fabs s4, s0
    fabs s5, s1
    fdiv s6, s4, s5
    fdiv s16, s5, s4
    fcmp s5, s4
    fcsel s6, s6, s16, gt
    fmul s6, s6, s6
    fadd s6, s7, s6
    fcvt d6, s6
    fsqrt d6, d6
    fcvt s6, d6
    fmul s2, s2, s6
    fcmp s2, s7
    fcsel s2, s2, s7, mi
    fmul s0, s0, s2
    fmul s1, s1, s2
5:  fcvt d0, s0
    fcvt d1, s1
    str d0, [x20, #FR_IN]
    str xzr, [x20, #FR_IN+8]
    str d1, [x20, #FR_IN+16]

    ; Flight that the jump key has just begun on the ground jumps off it, or the ground would end it at once. player_init.rs
    ; creative_flight_toggle; the key itself is main.s's
    mov w9, #(PF_FLY | PF_GROUND)
    bics wzr, w9, w21
    b.ne 1f
    tbz w22, #4, 1f                 ; IN_JUMP
    bl Ljump                        ; once: a flight on the ground ends with its tick
1:  bl Lglide

    ; Vertical keys: sneak sinks in water; jump and sneak steer flight
    ldr d2, [x19, #PL_VEL+8]
    ubfx w9, w22, #5, #1
    ubfx w10, w22, #4, #1
    tbnz w21, #1, 1f
    tbz w21, #4, 2f
    cbz w9, 2f
    LITSD 3, F_0_04
    fsub d2, d2, d3
    b 2f
1:  sub w9, w10, w9
    bl Lfly_speed
    scvtf s3, w9
    fmul s3, s3, s0
    fmov s4, #3.0
    fmul s3, s3, s4
    fcvt d3, s3
    fadd d2, d2, d3

    ; LivingEntity.aiStep: Slow Falling and Levitation end the fall, and speeds too small to matter stop
2:  bl Lfloats
    cbz w0, 21f
    str wzr, [x19, #PL_FALL]
21: LITD d3, Ltiny_y
    movi d6, #0
    fabs d4, d2
    fcmp d4, d3
    fcsel d2, d6, d2, mi
    str d2, [x19, #PL_VEL+8]
    ldr d0, [x19, #PL_VEL]
    ldr d1, [x19, #PL_VEL+16]
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    LITD d4, Ltiny_xz
    fcmp d3, d4
    b.pl 1f
    str xzr, [x19, #PL_VEL]
    str xzr, [x19, #PL_VEL+16]

    ; Jump phase: rise in deep fluid, else jump from the ground, every 10 ticks while held
1:  ubfx w23, w21, #DELAY_BIT, #4
    cmp w23, #0
    cset w9, ne
    sub w23, w23, w9
    ubfx w9, w22, #4, #1
    tst w21, #PF_FLY
    csel w9, w9, wzr, eq
    fcmp s15, #0.0
    csel w9, w9, wzr, gt
    str w9, [x20, #FR_JUMP]
    cbnz w9, 2f
    mov w23, #0
    b 6f
2:  bl Lthreshold
    ldp d0, d1, [x20, #FR_WATER]
    and w10, w21, #PF_GROUND
    tbz w21, #4, 3f
    cbz w10, 4f
    fcmp d0, d3
    b.gt 4f
3:  tbz w21, #7, 5f
    cbz w10, 4f
    fcmp d1, d3
    b.le 5f
4:  LITSD 0, F_0_04
    ldr d1, [x19, #PL_VEL+8]
    fadd d1, d1, d0
    str d1, [x19, #PL_VEL+8]
    b 6f
5:  cbz w10, 6f
    cbnz w23, 6f
    bl Ljump
    mov w23, #10
6:  ldr w9, [x19, #PL_FLAGS]
    bfi w9, w23, #DELAY_BIT, #4
    str w9, [x19, #PL_FLAGS]

    ; Player.travel: a swimmer follows its look, but not up out of the water unless it jumps
    tbz w21, #SWIM_BIT, 83f
    ldr s0, [x19, #PL_PITCH]
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    fneg s0, s0
    fcvt d8, s0                     ; view_vector's y
    fcmp d8, #0.0
    b.ls 82f
    ldr w9, [x20, #FR_JUMP]
    cbnz w9, 82f
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fmov d3, #1.0
    fadd d1, d1, d3
    LITD d3, L01
    fsub d1, d1, d3
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl _world_get_block
    FLUIDOF 9, 0, 10
    cbz w9, 83f
82: LITD d0, L006
    LITD d1, L0085
    LITD d2, Lminus02
    fcmp d8, d2
    fcsel d0, d1, d0, mi
    ldr d1, [x19, #PL_VEL+8]
    fsub d2, d8, d1
    fmul d2, d2, d0
    fadd d1, d1, d2
    fsub d2, d1, d1                 ; only what is finite
    fcmp d2, d2
    b.vs 83f
    str d1, [x19, #PL_VEL+8]
83:
    ; Travel. Flight keeps 0.6 of its own vertical speed instead of gravity.
    tbnz w21, #1, 2f
    mov w9, #(PF_INWATER | PF_INLAVA)
    tst w21, w9
    b.eq 1f
    bl Ltravel_fluid
    b 3f
1:  tbz w21, #GLIDE_BIT, 11f
    bl Lclimbable                   ; living_travel: a ladder ends the glide
    cbnz w0, 12f
    bl Ltravel_glide
    b 3f
12: bl Ltravel_air
    ldr w9, [x19, #PL_FLAGS]
    and w9, w9, #~(1 << GLIDE_BIT)
    str w9, [x19, #PL_FLAGS]
    b 3f
11: bl Ltravel_air
    b 3f
2:  ldr d8, [x19, #PL_VEL+8]
    bl Ltravel_air
    LITD d0, Lflight_keep
    fmul d0, d8, d0
    str d0, [x19, #PL_VEL+8]

3:  bl Lafter
    bl Lsettle
    ADR x9, _player_end_fn
    ldr x9, [x9]
    cbz x9, Ltick_end
    mov x0, x19
    blr x9
Ltick_end:
    LEAVE

; _player_repose(PL*): the pose again, after something later in the same tick changed what it depends on: whoever hits something
; with Riptide stands up at once. itemuse.s
FN _player_repose
    ENTER
    mov x19, x0
    ldr w21, [x19, #PL_FLAGS]
    ldr w22, [x19, #PL_INPUT]
    bl Lsettle
    LEAVE

; Lsettle(x19 PL, w21 flags, w22 input): what follows from where the tick ended: the pose, the fluids and the eyes. Clobbers w21-w24
Lsettle:
    SAVELR
    ; Player.updatePlayerPose: the wanted pose if there is room, else crouching, else crawling. Where not even that fits
    ; the pose stays. PF_SNEAK means crouching, the 1.5 high box, POSE_LOW the 0.6 high one.
    mov w23, #3
    tbnz w21, #SWIM_BIT, 91f
    mov w23, #1
    tbnz w21, #GLIDE_BIT, 91f
    ADR x9, _player_spin            ; Riptide, which counts down after this tick (LivingEntity.aiStep: before the pose)
    ldr x9, [x9]
    cbz x9, 90f
    ldr w9, [x9]
    mov w23, #4
    cmp w9, #1
    b.le 90f
    tbz w21, #5, 91f                ; PF_HCOLLIDE: a wall ends it
90: mov w23, #0
    tbz w22, #5, 91f                ; IN_SNEAK
    tbnz w21, #1, 91f               ; PF_FLY
    mov w23, #5
91: ldr w24, [x19, #PL_MODE]
    cmp w24, #MODE_SPECTATOR        ; stands wherever it is
    b.eq 92f
    mov w1, #0
    cbz w23, 911f
    mov w1, #PF_SNEAK
    cmp w23, #5
    b.eq 911f
    mov w1, #POSE_LOW
911: mov x0, x19
    bl Lfits
    cbnz w0, 93f
92: mov x0, x19
    mov w1, #POSE_LOW
    bl Lfits
    cbz w0, 3f
    cmp w24, #MODE_SPECTATOR
    b.eq 93f
    mov x0, x19
    mov w1, #PF_SNEAK
    bl Lfits
    cmp w0, #0
    mov w9, #5
    mov w23, #3
    csel w23, w9, w23, ne
93: strb w23, [x19, #PL_POSE]
    cmp w23, #5
    cset w9, eq
    bfi w21, w9, #3, #1             ; PF_SNEAK
    cmp w23, #0
    ccmp w23, #5, #4, ne
    cset w9, ne
    bfi w21, w9, #LOW_BIT, #1
3:  str w21, [x19, #PL_FLAGS]
    ldrb w9, [x19, #PL_GLIDEBITS]
    ubfx w10, w21, #1, #1           ; PF_FLY
    bfi w9, w10, #0, #1
    strb w9, [x19, #PL_GLIDEBITS]
    mov x0, x19
    mov w1, #0
    bl Lfluids
    mov w9, #(PF_INWATER | PF_INLAVA | PF_EYEWATER)
    bic w21, w21, w9
    orr w21, w21, w0
    str w21, [x19, #PL_FLAGS]

    ; The camera goes half the way to the pose's eye height each tick
    LITS s0, F_1_62
    LITS s1, F_1_27
    tst w21, #PF_SNEAK
    fcsel s0, s0, s1, eq
    LITS s1, F_LOWEYE
    tst w21, #POSE_LOW
    fcsel s0, s0, s1, eq
    ATTR d1, PA_SCALE
    fcvt s1, d1
    fmul s0, s0, s1
    ldr s1, [x19, #PL_EYEPREV]
    fsub s0, s0, s1
    fmov s2, #0.5
    fmul s0, s0, s2
    fadd s1, s1, s0
    str s1, [x19, #PL_EYE]
    RETLR

; _player_init(PL*, d0 x, d1 y, d2 z): everything zero (survival, slot 0, empty hotbar, looking
; south), standing at x, y, z with 20 health
FN _player_init
    mov x9, x0
    mov w10, #PL_SIZE/8
1:  str xzr, [x9], #8
    subs w10, w10, #1
    b.ne 1b
    stp d0, d1, [x0, #PL_POS]
    str d2, [x0, #PL_POS+16]
    stp d0, d1, [x0, #PL_PREV]
    str d2, [x0, #PL_PREV+16]
    LITS s3, F_1_62
    stp s3, s3, [x0, #PL_EYE]
    fmov s3, #20.0
    str s3, [x0, #PL_HEALTH]
    ret

