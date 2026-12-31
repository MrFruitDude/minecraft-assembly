; Tests of src/view.s: where the camera stands behind and before the player, against walls, glass, fences and more; how the
; player's own body turns and walks; what that body is given to be drawn with.
;   python3 -I test/view_ref.py build/t_view/ref.bin && tools/t.sh view ray blocks pack jmath
; The expected cameras and turns are test/view_ref.py's. The world is a grid of this file, the shapes are the pack's.
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.set VW_DISTANCE, 4
.set EDBITS, EN_DATA0+36

.globl _ui, _bg_sleeping, _gm_cam, _play_me, _rm_active, _sv_dead, _sv_hand, _sv_inv, _sv_vit, _veh_kind, _veh_ride, _lvl_main
.comm _player_spin, 8, 3               ; player.s
.zerofill __DATA,__bss,spinticks,4,2
.zerofill __DATA,__common,_ui,1024,4
.zerofill __DATA,__common,_bg_sleeping,4,2
.zerofill __DATA,__common,_gm_cam,4,2
.zerofill __DATA,__common,_play_me,256,4
.zerofill __DATA,__common,_rm_active,4,2
.zerofill __DATA,__common,_sv_dead,4,2
.zerofill __DATA,__common,_sv_hand,256,4
.zerofill __DATA,__common,_sv_inv,IV_SIZE,4
.zerofill __DATA,__common,_sv_vit,VT_SIZE,4
.zerofill __DATA,__common,_veh_kind,4096,2
.zerofill __DATA,__common,_veh_ride,64,4
.zerofill __DATA,__common,_lvl_main,LVL_SIZE,4
.zerofill __DATA,__bss,states,16*4,2
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,other,EN_SIZE,4          ; what _ent_by_id finds
.zerofill __DATA,__bss,world,8,3
.zerofill __DATA,__bss,size,8,3
.zerofill __DATA,__bss,ref,8,3
.zerofill __DATA,__bss,optfov,4,2
.zerofill __DATA,__bss,ghost,4,2
.zerofill __DATA,__bss,effect,4,2               ; id + 1 of the effect the player has
.zerofill __DATA,__bss,worst,8,3

.section __TEXT,__const
.p2align 3
near:   .double 0.0001
names:  .asciz "minecraft:air"
        .asciz "minecraft:stone"
        .asciz "minecraft:glass"
        .asciz "minecraft:oak_fence"
        .asciz "minecraft:soul_sand"
        .asciz "minecraft:snow"
        .asciz "minecraft:oak_slab"
        .asciz "minecraft:iron_bars"
        .asciz "minecraft:tinted_glass"
        .asciz "minecraft:powder_snow"
        .asciz "minecraft:mud"
        .asciz "minecraft:water"
        .byte 0
.text
.p2align 2

; the grid: w0 kind of a cell
Lcellat:
    mov w9, w0
    mov w0, #0
    cmp w9, #32
    b.hs 1f
    cmp w1, #32
    b.hs 1f
    cmp w2, #32
    b.hs 1f
    add w10, w2, w1, lsl #5
    add w10, w9, w10, lsl #5
    ADR x11, world
    ldr x11, [x11]
    ldrb w0, [x11, w10, uxtw]
1:  ret
FN _world_get_block
    mov x12, x30
    bl Lcellat
    ADR x9, states
    ldr w0, [x9, w0, uxtw #2]
    ret x12
FN _ent_fluid_at
    mov x12, x30
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl Lcellat
    cmp w0, #11
    cset w0, eq
    movi d0, #0
    b.ne 1f
    fmov s0, #8.0
    fmov s1, #9.0
    fdiv s0, s0, s1
1:  ret x12
FN _cl_opt_i
    stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    CSTR x1, "fov"
    bl _strcmp
    cbnz w0, 1f
    ADR x9, optfov
    ldr w0, [x9]
    b 9f
1:  ldr x0, [sp, #16]               ; all parts but the hat and the cape
    CSTR x1, "modelPart_hat"
    bl _strcmp
    cbz w0, 9f
    ldr x0, [sp, #16]
    CSTR x1, "modelPart_cape"
    bl _strcmp
    cmp w0, #0
    cset w0, ne
9:  ldp x29, x30, [sp], #32
    ret
FN _ent_by_id
    ADR x0, other
    ret
FN _veh_look
    ret
FN _gm_spectator
    ADR x9, ghost
    ldr w0, [x9]
    ret
FN _vit_effect
    ADR x9, effect
    ldr w9, [x9]
    sub w9, w9, #1
    cmp w9, w1
    csetm w0, ne
    ret
; blocks.s wants these for old worlds only
FN _lvl_set
    ret

; Lclose(d0, d1) -> w0 1 when they are near each other. Keeps the worst
Lclose:
    fabd d0, d0, d1
    ADR x9, worst
    ldr d1, [x9]
    fmaxnm d1, d1, d0
    str d1, [x9]
    ADR x9, near
    ldr d1, [x9]
    fcmp d0, d1
    cset w0, mi
    ret
.macro NEAR what, off
    ldr d1, [x20, #\off]
    bl Lclose
    CHECK "\what", x21
.endm

; the first word of the own body without the hidden parts
.macro WORD what, want
    fmov s0, #1.0
    bl _view_body
    ldr w9, [x0, #EN_DATA0]
    and w9, w9, #~0x7F
    MOV32 w10, \want
    cmp w9, w10
    cset w0, eq
    CHECK "\what", x9
.endm
ticks:
    stp x29, x30, [sp, #-32]!
    str x20, [sp, #16]
    mov w20, w0
1:  ADR x0, pl
    bl _view_tick
    subs w20, w20, #1
    b.ne 1b
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    CKCALL _blocks_init
    cmp w0, #0
    cset w0, eq
    CHECK "the pack opens", xzr
    bl _jm_init
    CKCALL _view_init
    ADR x19, names
    ADR x20, states
1:  ldrb w9, [x19]
    cbz w9, 2f
    mov x0, x19
    bl _block_by_name
    mvn w9, w0
    lsr w9, w9, #31
    str w0, [x20], #4
    mov w0, w9
    CHECK "block", x20
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 1b
2:  ADR x20, states                 ; four layers of snow
    ldr w0, [x20, #5*4]
    CSTR x1, "layers"
    CSTR x2, "4"
    bl _st_with
    str w0, [x20, #5*4]
    CSTR x0, "build/t_view/ref.bin"
    ADR x1, size
    bl _rt_read_file
    cbz x0, 99f
    ADR x9, world
    str x0, [x9]
    add x20, x0, #32768
    ldr x22, [x20], #8

    ; the camera
    mov x21, #0
3:  ADR x19, frame
    ldp d0, d1, [x20]
    ldr d2, [x20, #16]
    add x9, x19, #FP_CAMX
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ADR x23, pl
    ldp d0, d1, [x20, #24]
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [x23, #PL_YAW]
    ldr d0, [x20, #80]              ; eyes in water
    fcvtzs w9, d0
    lsl w9, w9, #6
    orr w9, w9, #PF_GROUND
    str w9, [x23, #PL_FLAGS]
    ldr d0, [x20, #40]
    fcvtzs w0, d0
    CKCALL _view_set
    ADR x9, _ui
    ldr w9, [x9, #UI_FLAGS]
    ldr d0, [x20, #40]
    fcmp d0, #0.0
    cset w10, ne
    ubfx w9, w9, #7, #1
    cmp w9, w10
    cset w0, eq
    CHECK "no crosshair in third person", x21
    ldr d0, [x20, #64]
    fcvtzs w9, d0
    ADR x10, optfov
    str w9, [x10]
    ; from how far away: a ghast that is ridden, a giant that is watched
    ldr d0, [x20, #72]
    fcvtzs w24, d0
    CSTR x0, "minecraft:happy_ghast"
    CSTR x9, "minecraft:giant"
    cmp w24, #16
    csel x0, x9, x0, eq
    bl _ent_find
    ADR x9, other
    str w0, [x9, #EN_TYPE]
    cmp w24, #8
    cset w10, eq
    ADR x9, _veh_ride
    str w10, [x9]
    cmp w24, #16
    cset w10, eq
    ADR x9, _gm_cam
    str w10, [x9]
    mov x0, x19
    mov x1, x23
    fmov s0, #0.5
    ldp d1, d2, [x20, #48]
    fcvt s1, d1
    fcvt s2, d2
    CKCALL _view_camera
    ubfx w24, w0, #6, #1
    fcvt d0, s0
    NEAR "field of view", 128
    scvtf d0, w24
    NEAR "the camera's water", 136
    ldr d0, [x19, #FP_CAMX]
    NEAR "camera x", 88
    ldr d0, [x19, #FP_CAMY]
    NEAR "camera y", 96
    ldr d0, [x19, #FP_CAMZ]
    NEAR "camera z", 104
    ADR x23, _view_pl
    ldr s0, [x23, #PL_YAW]
    fcvt d0, s0
    NEAR "camera yaw", 112
    ldr s0, [x23, #PL_PITCH]
    fcvt d0, s0
    NEAR "camera pitch", 120
    add x20, x20, #18*8
    add x21, x21, #1
    cmp x21, x22
    b.lo 3b
    ADR x9, worst
    ldr d8, [x9]
    str xzr, [x9]
    ADR x9, _gm_cam
    str wzr, [x9]

    ; the body, tick by tick
    CSTR x0, "minecraft:oak_boat"
    bl _ent_find
    mov w25, w0
    ADR x9, _veh_kind
    mov w10, #1
    str w10, [x9, w25, uxtw #2]
    CSTR x0, "minecraft:pig"
    bl _ent_find
    mov w26, w0
    mov w0, #1
    bl _view_set
    ldr x22, [x20], #8
    mov x21, #0
    ADR x19, pl
4:  ldp d0, d1, [x20]
    ldp d2, d3, [x20, #16]
    str d0, [x19, #PL_PREV]
    str d1, [x19, #PL_PREV+16]
    str d2, [x19, #PL_POS]
    str d3, [x19, #PL_POS+16]
    ldp d0, d1, [x20, #32]
    fcvt s0, d0
    str s0, [x19, #PL_YAW]
    fcvtzs w9, d1
    ADR x10, _sv_hand
    str w9, [x10, #28]
    ldp d0, d1, [x20, #48]
    fcvtzs w9, d0
    ADR x10, _veh_ride
    str w9, [x10]
    ADR x10, other
    cmp w9, #1
    csel w11, w25, w26, eq
    str w11, [x10, #EN_TYPE]
    fcvt s1, d1
    str s1, [x10, #EN_YAW]
    ldp d0, d1, [x20, #64]
    fcvtzs w9, d0
    strb w9, [x19, #140]
    fcvtzs w9, d1
    lsl w9, w9, #27
    str w9, [x19, #PL_FLAGS]
    mov x0, x19
    CKCALL _view_tick
    fmov s0, #1.0
    CKCALL _view_body
    mov x23, x0
    cmp x0, #0
    cset w0, ne
    CHECK "a body", x21
    ldr s0, [x23, #EN_BODYYAW]
    fcvt d0, s0
    ldr d1, [x20, #80]
    fsub d0, d0, d1                 ; whole turns do not count
    fmov d2, #1.0
    MOV64 x9, 0x4076800000000000    ; 360
    fmov d2, x9
    fdiv d3, d0, d2
    frintn d3, d3
    fmsub d0, d3, d2, d0
    MOV64 x9, 0x3FA999999999999A    ; a twentieth of it: floats of a few thousand degrees
    fmov d1, x9
    fmul d0, d0, d1
    movi d1, #0
    bl Lclose
    CHECK "the body's turn", x21
    ldr s0, [x23, #EN_LIMB]
    fcvt d0, s0
    ldr d1, [x20, #88]
    fsub d0, d0, d1
    MOV64 x9, 0x3F847AE147AE147B    ; 0.01 of it: a sum of floats
    fmov d1, x9
    fmul d0, d0, d1
    movi d1, #0
    bl Lclose
    CHECK "steps", x21
    ldr s0, [x23, #EN_LIMBSPD]
    fcvt d0, s0
    NEAR "pace", 96
    ldr s0, [x23, #EN_DATA0+16]
    fcvt d0, s0
    NEAR "swims", 104
    add x20, x20, #14*8
    add x21, x21, #1
    cmp x21, x22
    b.lo 4b
    ADR x9, worst
    ldr d9, [x9]

    ; when there is one: from outside or asleep, not dead, not while watching somebody
    bl Lplain
    ; Riptide's spin (perspective.rs: auto_spin_attack_ticks > 0) is DF_SPIN, bit 28
    ADR x9, _player_spin
    ADR x10, spinticks
    str x10, [x9]
.irp t, 7, 0
    ADR x10, spinticks
    mov w9, #\t
    str w9, [x10]
    fmov s0, #1.0
    bl _view_body
    ldr w9, [x0, #EDBITS]
    ubfx w9, w9, #28, #1
    mov w10, #\t
    cmp w10, #0
    cset w10, ne
    cmp w9, w10
    cset w0, eq
    CHECK "spins for as long as there are ticks", xzr
.endr
    ; stuck.rs: arrows_fall_out_after_twenty_ticks_times_the_gap_to_thirty, stingers_have_their_own_timer
    bl _view_unstick
    mov w0, #0
    bl _view_stick
    mov w0, #0
    bl _view_stick
    mov w0, #1
    bl _view_stick
    WORD "two arrows, a stinger", 0x010200
    mov w0, #559
    bl ticks
    WORD "for 559 ticks", 0x010200
    mov w0, #1
    bl ticks
    WORD "one falls out in the 560th", 0x010100
    mov w0, #19                     ; the stinger's 580
    bl ticks
    WORD "the stinger waits still", 0x010100
    mov w0, #1
    bl ticks
    WORD "and falls out", 0x000100
    mov w0, #559                    ; 580 after the first
    bl ticks
    WORD "the last arrow waits", 0x000100
    ADR x9, _rm_active
    mov w10, #1
    str w10, [x9]
    mov w0, #5
    bl ticks
    WORD "a server counts itself", 0x000100
    ADR x9, _view_stuck
    MOV32 w10, 300
    mov w11, #-1
    stp w10, w11, [x9]
    ADR x9, _view_shoulders
    mov w10, #0x29
    str w10, [x9]
    WORD "more than fit, fewer than none, two parrots", 0x2900FF00
    ADR x9, _view_shoulders
    str wzr, [x9]
    ADR x9, _rm_active
    str wzr, [x9]
    bl _view_unstick
    WORD "none", 0
    ADR x9, land                    ; a yellow one on the left, a red one on the right; then the right one alone
    mov w10, #5
    mov w11, #1
    stp w10, w11, [x9]
    WORD "a world of our own has parrots too", (5 | 1<<3)<<24
    ADR x9, land
    str wzr, [x9]
    WORD "the left one flew away", (1<<3)<<24
    ADR x9, _rm_active
    mov w10, #1
    str w10, [x9]
    WORD "on a server they are the server's", 0
    ADR x9, _rm_active
    str wzr, [x9]
    ADR x9, land
    str wzr, [x9, #4]
    ; a jab with a spear (HS_SWKIND 2) is DF_STAB, bit 29
.irp k, 2, 1, 0
    ADR x9, _sv_hand
    mov w10, #\k
    strb w10, [x9, #156]
    fmov s0, #1.0
    bl _view_body
    ldr w9, [x0, #EDBITS]
    ubfx w9, w9, #29, #1
    mov w10, #\k
    cmp w10, #2
    cset w10, eq
    cmp w9, w10
    cset w0, eq
    CHECK "a jab is no whack", xzr
.endr
    ADR x9, _player_spin
    str xzr, [x9]
    fmov s0, #1.0
    bl _view_body
    cmp x0, #0
    cset w0, ne
    CHECK "seen from outside", xzr
    bl _view_cycle
    ADR x9, _view_mode
    ldr w9, [x9]
    cmp w9, #2
    cset w0, eq
    CHECK "F5 goes on to the front", xzr
    bl _view_cycle
    fmov s0, #1.0
    bl _view_body
    cmp x0, #0
    cset w0, eq
    CHECK "not through the own eyes", xzr
.macro BED yaw, code
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    ADR x19, pl
    MOV32 w9, \yaw
    str w9, [x19, #PL_YAW]
    fmov s0, #1.0
    bl _view_body
    cbz x0, 1f
    ldr w9, [x0, #EDBITS]
    ubfx w9, w9, #20, #3
    cmp w9, #\code
    cset w0, eq
1:  CHECK "how it lies in bed", xzr
.endm
    BED 0x00000000, 1               ; north, blkgame.s Lbedyaw
    BED 0xC3340000, 2               ; south
    BED 0xC2B40000, 3               ; west
    BED 0x42B40000, 4               ; east
    ; game.rs lie_in_bed: whoever looked down before lies level, seen by the camera from outside too
    mov w0, #1
    bl _view_set
    ADR x19, pl
    ldr w20, [x19, #PL_PITCH]
    MOV32 w9, 0x42200000            ; 40
    str w9, [x19, #PL_PITCH]
    ADR x9, _bg_sleeping
    str wzr, [x9]
    bl Lcam1
    ADR x9, _view_pl
    ldr w9, [x9, #PL_PITCH]
    MOV32 w10, 0x42200000
    cmp w9, w10
    cset w0, eq
    CHECK "awake the camera looks down", xzr
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    bl Lcam1
    ADR x9, _view_pl
    ldr w9, [x9, #PL_PITCH]
    cmp w9, #0
    cset w0, eq
    CHECK "asleep it is level", xzr
    mov x0, x19
    bl _view_tick
    fmov s0, #1.0
    bl _view_body
    ldr w9, [x0, #EN_PITCH]
    cmp w9, #0
    cset w0, eq
    CHECK "and so is the head", xzr
    str w20, [x19, #PL_PITCH]
    mov w0, #0
    bl _view_set
    ADR x9, _bg_sleeping
    str wzr, [x9]
    mov w0, #1
    bl _view_set
    ADR x19, _sv_dead
    mov w9, #1
    str w9, [x19]
    fmov s0, #1.0
    bl _view_body
    str wzr, [x19]
    cmp x0, #0
    cset w0, eq
    CHECK "the dead are not seen", xzr
    ADR x19, _gm_cam
    mov w9, #7
    str w9, [x19]
    fmov s0, #1.0
    bl _view_body
    str wzr, [x19]
    cmp x0, #0
    cset w0, eq
    CHECK "nor who watches somebody", xzr

    ; what it wears and does
    ADR x19, _sv_inv
    mov w9, #0
5:  add w10, w9, #100               ; item 100 + slot in every slot
    lsl x11, x9, #5
    str w10, [x19, x11]
    add w9, w9, #1
    cmp w9, #41
    b.lo 5b
    ADR x20, pl
    mov w9, #3
    str w9, [x20, #PL_SLOT]
    mov w9, #5
    strb w9, [x20, #140]
    ADR x21, _sv_vit
    mov w9, #12
    str w9, [x21, #VT_USETICKS]
    mov w9, #1
    str w9, [x21, #VT_USEHAND]
    mov w9, #140
    str w9, [x21, #VT_FROZEN]
    mov w9, #33
    str w9, [x21, #VT_FIRE]
    ADR x22, _sv_hand
    mov w9, #32
    str w9, [x22, #64]              ; HS_USEDUR
    mov w9, #1
    str w9, [x22, #72]              ; HF_LEFT
    str w9, [x22, #24]              ; the off hand swings
    str w9, [x22, #28]
    CSTR x0, "minecraft:glowing"
    bl _eff_find
    add w0, w0, #1
    ADR x9, effect
    str w0, [x9]
    fmov s0, #1.0
    CKCALL _view_body
    mov x23, x0
    ADR x24, worn
    mov x25, #0
6:  ldr w9, [x24, x25, lsl #2]
    lsl x10, x25, #5
    add x10, x10, #EN_EQUIP
    ldr w11, [x23, x10]
    cmp w9, w11
    cset w0, eq
    CHECK "worn and held", x25
    add x25, x25, #1
    cmp x25, #6
    b.lo 6b
    ldr w9, [x23, #EDBITS]
    ; left handed 1, uses 2, in the off hand 3, shakes 5, own swing 18, by the other arm 19, it goes on 23
    MOV32 w10, (1<<1 | 1<<2 | 1<<3 | 1<<5 | 1<<18 | 1<<19 | 1<<23)
    cmp w9, w10
    cset w0, eq
    CHECK "its bits", x9
    ldr w9, [x23, #EN_DATA0+32]
    cmp w9, #21
    cset w0, eq
    CHECK "ticks in use", x9
    ldr w9, [x23, #EN_DATA0]
    cmp w9, #0x41
    cset w0, eq
    CHECK "hidden parts", x9
    ldr w9, [x23, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_SNEAK | EF2_GLOWING)
    cmp w9, w10
    cset w0, eq
    CHECK "sneaks and glows", x9
    ldr w9, [x23, #EN_FIRE]
    cmp w9, #33
    cset w0, eq
    CHECK "burns", x9

    ; a pig turns the body of who sits on it: riders.rs solve_body_rot. Head 0, pig 170: 85 from the head, a fifth back
    bl Lplain
    ADR x9, other
    fmov s0, #10.0
    str s0, [x9, #EN_MAXHP]
    MOV32 w10, 0x432A0000           ; 170
    str w10, [x9, #EN_BODYYAW]
    str w10, [x9, #EN_PBODYYAW]
    ADR x9, _veh_ride
    mov w10, #2
    str w10, [x9]
    ADR x20, pl
    str wzr, [x20, #PL_YAW]
    mov x0, x20
    bl _view_tick
    mov x0, x20
    bl _view_tick
    fmov s0, #1.0
    bl _view_body
    ldr s0, [x0, #EN_BODYYAW]
    fcvt d0, s0
    MOV64 x9, 0x4051000000000000    ; 0 - -85 + -85 * 0.2 = 68
    fmov d1, x9
    bl Lclose
    CHECK "turned by the pig", xzr
    CSTR x0, "worst difference: camera %g, body %g\n"
    sub sp, sp, #16
    stp d8, d9, [sp]
    bl _printf
    add sp, sp, #16
    b 98f
99: mov w0, #0
    CHECK "build/t_view/ref.bin is there", xzr
98: CSTR x0, "view"
    bl _t_done
    LEAVE

; Lplain: standing still, on foot, awake
Lplain:
    stp x29, x30, [sp, #-16]!
    ADR x0, _sv_hand
    mov x1, #256
    bl _bzero
    ADR x0, _sv_vit
    mov x1, #VT_SIZE
    bl _bzero
    ADR x0, pl
    mov x1, #PL_SIZE
    bl _bzero
    ADR x9, _veh_ride
    str wzr, [x9]
    ldp x29, x30, [sp], #16
    ret
.section __TEXT,__const
.p2align 2
worn:   .long 103, 140, 136, 137, 138, 139      ; the slot in hand, the off hand, feet to head

; Lcam1: the camera of pl, 70 degrees, 16 : 9
Lcam1:
    ENTER
    ADR x0, bedfp
    ADR x1, pl
    fmov s0, #1.0
    MOV32 w9, 0x3f9c61ab            ; 1.2217305
    fmov s1, w9
    MOV32 w9, 0x3fe38e39
    fmov s2, w9
    bl _view_camera
    LEAVE
.zerofill __DATA,__bss,bedfp,FP_SIZE,4

; animal_land_parrot.s: the parrot on one side, or 0. land: its variant and one
.zerofill __DATA,__bss,land,8,2
.zerofill __DATA,__bss,land_en,1024,4
.globl _land_shoulder_en
.p2align 2
_land_shoulder_en:
    ADR x9, land
    ldr w9, [x9, w1, uxtw #2]
    cbz w9, 1f
    ADR x0, land_en
    sub w9, w9, #1
    str w9, [x0, #EN_DATA0]
    ret
1:  mov x0, #0
    ret
