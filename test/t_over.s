; Test of what lies over the whole screen (overlay.s) and of a mount's hearts and jump bar (screens.s). The level, the
; light and the sound are stubs here. Pictures go to build/t_over/<name>.bmp; test/over_ref.py works them out again.
;   TN=over tools/t.sh overlay screens gui text assets font json pack item menu recipe options nbt rng model gfx jmath ../test/stub_gui
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "needle.inc"
.set SKY_ANGLES, 1648                ; sky.inc: SK_ANGLES, SI_TIME, SI_DIM
.set PM_SPAWN, 264                  ; play.s
.set CAP, 20000
.set W, 1280
.set H, 720
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,quads,4,2
.zerofill __DATA,__bss,where,16,4   ; x y z state of the only block of the level
.zerofill __DATA,__bss,sky,4,2      ; the light everywhere
.zerofill __DATA,__bss,dark,4,2
.zerofill __DATA,__bss,sounds,4,2
.globl _port_cool
.zerofill __DATA,__common,_port_cool,4,2        ; portal.s
.globl _lvl_main, _sv_vit, _veh_ride
.zerofill __DATA,__common,_lvl_main,LVL_SIZE,4
.zerofill __DATA,__common,_sv_vit,VT_SIZE,4
.zerofill __DATA,__common,_veh_ride,64,4
.zerofill __DATA,__bss,rnd,32,4
.globl _save_ws, _play_me
.zerofill __DATA,__common,_save_ws,WS_SIZE,3
.zerofill __DATA,__common,_play_me,320,3
FN _sky_eval                        ; the sun stands at the time, in another dimension 1000 further
    ldr x9, [x0, #48]
    ldr w10, [x0, #64]
    mov w11, #1000
    madd x9, x10, x11, x9
    scvtf s0, x9
    str s0, [x1, #SKY_ANGLES]
    ret
FN _lvl_get
    ADR x9, where
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    mov w0, #0
    cmp w1, w10
    ccmp w2, w11, #0, eq
    ccmp w3, w12, #0, eq
    csel w0, w13, w0, eq
    ret
FN _lvl_light
    ADR x9, sky
    ldr w0, [x9]
    ret
FN _al_darken
    ADR x9, dark
    ldr w0, [x9]
    ret
FN _vit_random
    ADR x0, rnd
    ret
FN _world_get_chunk                 ; around chunk 0, -1: 3 wide lit, 5 away generated, else none
    add w1, w1, #1
    cmp w0, #0
    cneg w0, w0, lt
    cmp w1, #0
    cneg w1, w1, lt
    cmp w0, w1
    csel w2, w0, w1, hi
    ADR x0, a_chunk
    mov w9, #CS_LIT
    cmp w2, #3
    b.ls 1f
    mov w9, #CS_GENERATED
    cmp w2, #5
    b.eq 1f
    mov x0, #0
    ret
1:  str w9, [x0, #CH_STATE]
    ret
.section __DATA,__data
.p2align 3
clock: .quad 12000000000
.text
.zerofill __DATA,__bss,a_chunk,4096,3
FN _se_play
    ADR x9, sounds
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov w0, #1
    ret
.text
; EQ name, idx, a, b
.macro EQ name, idx, a, b
    cmp \a, \b
    cset x0, eq
    CHECK "\name", \idx
.endm
; now(x19 PL*): a tick, x20 = _gui_world
now:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _ov_tick
    ADR x20, _gui_world
    ldp x29, x30, [sp], #16
    ret
; needles(): _gui_world in our own world and in a server's
needles:
    ENTER
    ADR x19, pl
    ADR x21, _lvl_main
    ADR x22, _save_ws
    ADR x23, _play_dims
    ADR x24, _vit_lastdeath
    ldr w25, [x21, #LVL_AUTH]
    ldr w26, [x21, #LVL_DIM]
    mov w9, #1
    str w9, [x21, #LVL_AUTH]
    str wzr, [x21, #LVL_DIM]
    str wzr, [x22, #WS_HASSPAWN]
    str wzr, [x24]
    bl now
    ldr w0, [x20, #NE_SPAWN]
    EQ "no spawn", #0, w0, wzr
    ldr w0, [x20, #NE_DEATH]
    EQ "no death", #0, w0, wzr
    ldr x0, [x20, #NE_PL]
    EQ "whose needles", #0, x0, x19
    mov w9, #1
    str w9, [x22, #WS_HASSPAWN]
    mov w9, #-7
    mov w10, #70
    stp w9, w10, [x22, #WS_SPAWN]
    mov w9, #2                      ; died in the nether
    stp w9, w10, [x24]
    bl now
    ldp w0, w28, [x20, #NE_SPAWN]
    ldr w2, [x20, #NE_CUR]
    EQ "spawn in this dimension", #0, w0, w2
    mov w3, #-7
    EQ "spawn x", #0, w28, w3
    ldp w0, w1, [x20, #NE_DEATH]
    mov w9, #1
    str w9, [x21, #LVL_DIM]
    mov x9, #5
    str x9, [x21, #LVL_DAYTIME]
    mov w27, w0
    bl now
    ldr w0, [x20, #NE_CUR]
    EQ "died in this one", #0, w0, w27
    ldr w0, [x20, #NE_CUR]
    ldr w1, [x20, #NE_SPAWN]
    cmp w0, w1
    cset w0, ne
    CHECK "the spawn is elsewhere", #0
    ldr x9, [x20, #NE_SUN]
    mov x0, x21
    blr x9
    fcvtzs w0, s0
    mov w1, #1005
    EQ "the sun", #0, w0, w1
    str wzr, [x21, #LVL_AUTH]       ; a server's: other sources
    mov w9, #11
    mov w10, #22
    stp w9, w10, [x23]
    mov w9, #33
    mov w10, #44
    stp w9, w10, [x23, #8]
    ADR x9, _play_me+PM_SPAWN
    str w10, [x9, #8]
    bl now
    ldr w0, [x20, #NE_CUR]
    EQ "a server's dimension", #0, w0, #11
    ldr w0, [x20, #NE_SPAWN]
    EQ "its spawn", #0, w0, #22
    ldr w0, [x20, #NE_SPAWN+12]
    EQ "its spawn z", #0, w0, #44
    ldp w0, w28, [x20, #NE_DEATH]
    EQ "its death", #0, w0, #33
    EQ "its death x", #0, w28, #44
    stp xzr, xzr, [x23]
    str w25, [x21, #LVL_AUTH]
    str w26, [x21, #LVL_DIM]
    str xzr, [x21, #LVL_DAYTIME]
    LEAVE
; the totem's picture, particles: what overlay.s asks entmodel.s and particle.s for
.zerofill __DATA,__bss,shown,32,3   ; u32 item, f32 how far, x, y, u32 quads that fit, calls of _pt_tracking, their ticks, entity
FN _entm_build_shown
    ADR x9, shown
    ldr w10, [x3]
    str w10, [x9]
    stp s0, s1, [x9, #4]
    str s2, [x9, #12]
    str w2, [x9, #16]
    mov w0, #6
    ret
FN _pt_type
    mov w0, #7
    ret
FN _pt_tracking
    ADR x9, shown
    ldp w10, w11, [x9, #20]
    add w10, w10, #1
    add w11, w11, w3
    stp w10, w11, [x9, #20]
    str w2, [x9, #28]
    ret
; look(s0 partial): the hands' 10 quads and what comes behind them -> w0 quads
look:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, fpar
    ADR x1, verts
    mov w2, #10
    str w2, [x0, #FP_HANDQUADS]
    mov w2, #1000
    bl _ov_shown
    ADR x0, fpar
    ldr w0, [x0, #FP_HANDQUADS]
    ldp x29, x30, [sp], #16
    ret
; totem(x20 _ui, x23 inventory): 40 ticks on the screen, 30 of particles; the sound only when a server tells of it
totem:
    ENTER 48
    ADR x21, shown
    ADR x22, sounds
    str wzr, [x22]
    stp xzr, xzr, [x21, #16]
    fmov s0, #0.5
    bl look
    EQ "nothing shown", #0, w0, #10
    CSTR x0, "minecraft:totem_of_undying"
    bl _item_find
    mov w24, w0
    mov w1, w0
    mov w2, #1
    mov x0, sp
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    bl _item_set
    mov x0, sp
    bl _ov_totem
    ldr w0, [x22]
    EQ "our own world plays it itself", #0, w0, wzr
    fmov s0, #0.5
    bl look
    EQ "behind the hands", #0, w0, #16
    ldr w0, [x21]
    EQ "the totem", #0, w0, w24
    ldr w0, [x21, #16]
    EQ "room", #0, w0, #990
    ldr s0, [x21, #4]
    fmov s1, #0.5
    mov w9, #40
    scvtf s2, w9
    fdiv s1, s1, s2
    fcmp s0, s1
    cset w0, eq
    CHECK "the first half tick", #0
.irp o, 8, 12
    ldr s0, [x21, #\o]
    fabs s0, s0
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, ls
    CHECK "flies within 1", #\o
.endr
    ldp s0, s1, [x21, #8]
    fcmp s0, s1
    cset w0, ne
    CHECK "two numbers", #0
    mov w0, #39
    bl tick
    movi d0, #0
    bl look
    EQ "39 ticks", #0, w0, #16
    ldr s0, [x21, #4]
    mov w9, #39
    scvtf s1, w9
    mov w9, #40
    scvtf s2, w9
    fdiv s1, s1, s2
    fcmp s0, s1
    cset w0, eq
    CHECK "nearly over", #0
    mov w0, #1
    bl tick
    movi d0, #0
    bl look
    EQ "over after 40", #0, w0, #10
    ldp w0, w28, [x21, #20]
    EQ "particles in 30 ticks", #0, w0, #30
    EQ "one tick each", #0, w28, #30
    ldr w0, [x21, #28]
    cmn w0, #1
    cset w0, eq
    CHECK "around the player itself", #0
    ; a server's word: whatever the hands hold
    ldr w25, [x20, #UI_FLAGS]
    mov x0, #0
    bl _ov_totem
    ldr w0, [x22]
    EQ "heard here", #0, w0, #1
    movi d0, #0
    bl look
    EQ "shown again", #0, w0, #16
    ldr w0, [x21]
    EQ "a new one when it is gone", #0, w0, w24
    orr w9, w25, #UF_NOHUD
    str w9, [x20, #UI_FLAGS]
    movi d0, #0
    bl look
    EQ "not without the HUD", #0, w0, #10
    str w25, [x20, #UI_FLAGS]
    bl again
    movi d0, #0
    bl look
    EQ "not in the next world", #0, w0, #10
    LEAVE
; tick(w0 n)
tick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w19, w0
1:  ADR x9, _ui
    ldr w10, [x9, #UI_TICK]
    add w10, w10, #1
    str w10, [x9, #UI_TICK]
    ADR x0, pl
    bl _ov_tick
    subs w19, w19, #1
    b.gt 1b
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; again(): as in another world
again:
    ADR x9, _ui
    ldr w10, [x9, #UI_TICK]
    add w10, w10, #100
    str w10, [x9, #UI_TICK]
    mov w0, #1
    b tick
; begin(), finish(cstr or 0 for no picture)
begin:
    ADR x0, verts
    mov w1, #CAP
    mov w2, #W
    mov w3, #H
    mov w4, #2
    mov w5, #5
    mov w6, #5
    ADR x7, clock
    ldr x7, [x7]
    b _gui_begin
finish:
    ENTER 16
    mov x19, x0
    bl _gui_end
    ADR x9, quads
    str w0, [x9]
    cbz x19, 9f
    ADR x9, fpar
    str w0, [x9, #FP_HUDQUADS]
    ADR x10, verts
    str x10, [x9, #FP_HUD]
    mov x0, x9
    bl _gfx_frame
    str x19, [sp]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_over/%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    cmp w0, #0
    cset x0, eq
    CHECK "captured", xzr
9:  LEAVE
; over(cstr or 0) -> w0 quads: what overlay.s draws, alone
over:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl begin
    bl _ov_draw
    ldr x0, [sp, #16]
    bl finish
    ADR x9, quads
    ldr w0, [x9]
    ldp x29, x30, [sp], #32
    ret
; loading() -> w0 bits of UI_PROGRESS
loading:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl begin
    ADR x0, a_pl
    bl _ov_loading
    mov x0, #0
    bl finish
    ADR x9, _ui
    ldr w0, [x9, #UI_PROGRESS]
    ldp x29, x30, [sp], #16
    ret
.zerofill __DATA,__bss,a_pl,PL_SIZE,4
; screen(cstr)
screen:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl begin
    bl _ui_draw
    ldr x0, [sp, #16]
    bl finish
    ldp x29, x30, [sp], #32
    ret
; hud(cstr)
hud:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl begin
    bl _ui_hud
    ldr x0, [sp, #16]
    bl finish
    ldp x29, x30, [sp], #32
    ret
; opt(cstr, x1 value): of the options
opt:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _opt_find
    mov w1, w0
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    ldr x2, [sp, #16]
    bl _opt_set_i
    ldp x29, x30, [sp], #32
    ret
; color() -> w0 HV_COLOR of the first quad
color:
    ADR x9, verts
    ldr w0, [x9, #HV_COLOR]
    ret
.macro BLOCK x, y, z, st
    ADR x9, where
    mov w10, #\x
    mov w11, #\y
    stp w10, w11, [x9]
    mov w10, #\z
    stp w10, \st, [x9, #8]
.endm
FN _main
    ENTER 32
    mov w0, #60
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 2f
    CSTR x0, "SKIP: no pack"
    bl _puts
    b 99f
2:  bl _recipe_init
    bl _model_init
    bl _gui_open
    bl _text_open
    bl _ui_open
    mov x0, #0
    mov w1, #W
    mov w2, #H
    bl _gfx_init
    ADR x19, fpar                   ; the world: one color
    MOV32 w9, 0x3f000000
    MOV32 w10, 0x3e800000
    MOV32 w11, 0x3f400000
    stp w9, w10, [x19, #FP_FOG]
    str w11, [x19, #FP_FOG+8]
    ADR x20, _ui
    ADR x9, iv
    str x9, [x20, #UI_INV]
    ADR x21, _sv_vit
    str x21, [x20, #UI_VIT]
    MOV32 w10, 0x41a00000
    str w10, [x21, #VT_HEALTH]
    str w10, [x20, #UI_MAXHP]
    mov w10, #20
    str w10, [x21, #VT_FOOD]
    mov w10, #300
    str w10, [x21, #VT_AIR]
    mov w9, #UF_WORLD
    str w9, [x20, #UI_FLAGS]
    ADR x22, pl
    fmov d0, #0.5
    MOV64 x9, 0x4050000000000000    ; 64
    str d0, [x22, #PL_POS]
    str x9, [x22, #PL_POS+8]
    str d0, [x22, #PL_POS+16]
    MOV32 w9, 0x3fcf5c29            ; 1.62
    str w9, [x22, #PL_EYE]
    ADR x0, rnd
    mov x1, #1
    bl _lr_seed

    mov x0, #0                      ; before the first tick: nothing
    bl over
    EQ "nothing before a world", #0, w0, wzr

    ; vignette: starts at full strength, comes 1/100 nearer to the darkness at the eyes in every tick
    bl again
    CSTR x0, "vignette"
    bl over
    EQ "vignette alone", #0, w0, #1
    bl color
    MOV32 w9, 0xffffffff
    EQ "vignette in the dark", #0, w0, w9
    ADR x9, sky
    mov w10, #0xf0
    str w10, [x9]
    mov w0, #69
    bl tick
    mov x0, #0
    bl over
    bl color
    and w0, w0, #255
    EQ "0.99^69 of it at noon", #0, w0, #127
    mov w0, #1000
    bl tick
    mov x0, #0
    bl over
    EQ "none at last", #0, w0, wzr
    ADR x9, dark                    ; the night: sky 15 - 11 = 4, v = 4/15, v/(4-3v) = 1/12
    mov w10, #11
    str w10, [x9]
    mov w0, #2000
    bl tick
    mov x0, #0
    bl over
    bl color
    and w0, w0, #255
    EQ "at night", #0, w0, #233
    ADR x9, _ov_border
    MOV32 w10, 0x3f000000
    str w10, [x9]
    bl again
    CSTR x0, "border"
    bl over
    bl color
    MOV32 w9, 0xfffefe7f
    EQ "near the border", #0, w0, w9
    ADR x9, _ov_border
    str wzr, [x9]
    CSTR x0, "vignette"
    mov x1, #0
    bl opt
    mov x0, #0
    bl over
    EQ "switched off", #0, w0, wzr

    ; pumpkin
    CSTR x0, "minecraft:carved_pumpkin"
    bl _item_find
    mov w1, w0
    ADR x23, iv
    add x0, x23, #38*SK_SIZE
    mov w2, #1
    mov w24, w1
    bl _item_set
    mov x0, #0
    bl over
    EQ "not on the chest", #0, w0, wzr
    add x0, x23, #38*SK_SIZE
    bl _item_clear
    add x0, x23, #39*SK_SIZE
    mov w1, w24
    mov w2, #1
    bl _item_set
    CSTR x0, "pumpkin"
    bl over
    EQ "on the head", #0, w0, #1
    ldr w9, [x20, #UI_FLAGS]
    orr w10, w9, #UF_THIRD
    str w10, [x20, #UI_FLAGS]
    mov x0, #0
    bl over
    EQ "not from outside", #0, w0, wzr
    mov w10, #(UF_WORLD|UF_NOHUD)
    str w10, [x20, #UI_FLAGS]
    mov x0, #0
    bl over
    EQ "with the HUD hidden too", #1, w0, #1
    mov w10, #UF_WORLD
    str w10, [x20, #UI_FLAGS]

    ; spyglass: takes the pumpkin away
    CSTR x0, "minecraft:spyglass"
    bl _item_find
    mov w1, w0
    mov x0, x23
    mov w2, #1
    bl _item_set
    mov w9, #1000
    str w9, [x21, #VT_USETICKS]
    ADR x9, sounds
    str wzr, [x9]
    mov w0, #1                      ; 0.5 -> 0.8125
    bl tick
    ADR x9, sounds
    ldr w9, [x9]
    EQ "its sound", #0, w9, #1
    CSTR x0, "scope"
    bl over
    EQ "spyglass and four bars", #0, w0, #5
    ldr w9, [x20, #UI_FLAGS]
    orr w9, w9, #UF_NOHUD
    str w9, [x20, #UI_FLAGS]
    mov x0, #0
    bl over
    EQ "its frame goes with the HUD", #0, w0, wzr
    ldr w9, [x20, #UI_FLAGS]
    and w9, w9, #~UF_NOHUD
    str w9, [x20, #UI_FLAGS]
    mov w24, #9
5:  mov w0, #1
    bl tick
    mov x0, #0
    bl over
    subs w24, w24, #1
    b.ne 5b
    mov w0, #1
    bl tick
    CSTR x0, "scoped"
    bl over
    EQ "grown: bars at the sides only", #0, w0, #3
    ADR x9, sounds
    ldr w9, [x9]
    EQ "its sound", #1, w9, #1
    CKCALL _ov_scoped
    EQ "a narrow view", #0, w0, #1
    adrp x9, _view_mode@GOTPAGE
    ldr x9, [x9, _view_mode@GOTPAGEOFF]
    mov w10, #1
    str w10, [x9]
    CKCALL _ov_scoped
    EQ "not from behind", #0, w0, wzr
    CKCALL _ov_scoping
    EQ "but in use", #0, w0, #1
    adrp x9, _view_mode@GOTPAGE
    ldr x9, [x9, _view_mode@GOTPAGEOFF]
    str wzr, [x9]
    str wzr, [x21, #VT_USETICKS]
    mov w0, #2
    bl tick
    ADR x9, sounds
    ldr w9, [x9]
    EQ "its sound", #2, w9, #2      ; put down
    mov w9, #1000
    str w9, [x21, #VT_USETICKS]
    mov w0, #1
    bl tick
    str wzr, [x21, #VT_USETICKS]
    mov x0, x23
    bl _item_clear
    mov w0, #1
    bl tick
    ADR x9, sounds
    ldr w9, [x9]
    EQ "its sound", #3, w9, #3      ; gone from the hand: quiet
    add x0, x23, #39*SK_SIZE
    bl _item_clear

    ; powder snow
    mov w9, #70
    str w9, [x21, #VT_FROZEN]
    CSTR x0, "snow"
    bl over
    bl color
    lsr w0, w0, #24
    EQ "half frozen", #0, w0, #127
    str wzr, [x21, #VT_FROZEN]

    ; the block the eyes are in
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w24, w0
    BLOCK 0, 65, 0, w24
    CSTR x0, "wall"
    bl over
    EQ "inside stone", #0, w0, #1
    mov w9, #(UF_WORLD|UF_NOHUD)
    str w9, [x20, #UI_FLAGS]
    mov x0, #0
    bl over
    EQ "with the HUD hidden too", #0, w0, #1
    mov w9, #UF_WORLD
    str w9, [x20, #UI_FLAGS]
    mov w9, #3
    str w9, [x22, #PL_MODE]
    mov x0, #0
    bl over
    EQ "not a spectator", #0, w0, wzr
    str wzr, [x22, #PL_MODE]
    CSTR x0, "minecraft:glass"
    bl _st_find
    mov w24, w0
    BLOCK 0, 65, 0, w24
    mov x0, #0
    bl over
    EQ "glass", #0, w0, wzr
    CSTR x0, "minecraft:stone_slab"
    bl _st_find
    CSTR x1, "type"
    CSTR x2, "bottom"
    bl _st_with
    mov w24, w0
    BLOCK 0, 65, 0, w24             ; the eyes are at .62, the slab ends at .5
    mov x0, #0
    bl over
    EQ "over a slab", #0, w0, wzr
    mov w0, w24
    CSTR x1, "type"
    CSTR x2, "top"
    bl _st_with
    mov w24, w0
    BLOCK 0, 65, 0, w24
    mov x0, #0
    bl over
    EQ "in a slab", #0, w0, #1
    CSTR x0, "minecraft:snow"
    bl _st_find
    mov w24, w0
    add w25, w24, #6
    BLOCK 0, 65, 0, w25
    mov x0, #0
    bl over
    EQ "seven layers of snow", #0, w0, wzr
    add w25, w24, #7
    BLOCK 0, 65, 0, w25
    mov x0, #0
    bl over
    EQ "eight", #0, w0, #1
    BLOCK 0, 65, 0, wzr

    ; water
    ADR x9, dark
    str wzr, [x9]
    MOV32 w9, 0x41f00000            ; 30
    MOV32 w10, 0x41a00000           ; 20
    stp w9, w10, [x22, #PL_YAW]
    mov w9, #(UF_WORLD|UF_WATER)
    str w9, [x20, #UI_FLAGS]
    CSTR x0, "water"
    bl over
    EQ "under water", #0, w0, #1
    mov w9, #UF_WORLD
    str w9, [x20, #UI_FLAGS]

    ; portal
    CSTR x0, "minecraft:nether_portal"
    bl _st_find
    mov w24, w0
    BLOCK 0, 64, 0, w24
    ADR x9, sounds
    str wzr, [x9]
    mov w0, #40                     ; 0.5: 0.5^4 * 0.8 + 0.2 = 0.25
    bl tick
    MOV32 w9, 0x3f800000
    str w9, [x20, #UI_PART]
    CSTR x0, "portal"
    bl over
    EQ "in a portal", #0, w0, #1
    bl color
    lsr w0, w0, #24
    sub w0, w0, #63
    cmp w0, #1
    cset x0, ls
    CHECK "half way: a quarter", #0
    ADR x9, sounds
    ldr w0, [x9]
    EQ "it sounds once", #0, w0, #1
    BLOCK 0, 64, 1, w24             ; half a block further: 0.2 too far
    mov w0, #11
    bl tick
    mov x0, #0
    bl over
    EQ "it fades in ten ticks", #0, w0, wzr
    BLOCK 0, 64, 0, w24
    ADR x9, _port_cool              ; just come out of it: the portal does not take him yet
    mov w10, #300
    str w10, [x9]
    mov w0, #5
    bl tick
    mov x0, #0
    bl over
    EQ "nothing while the portal waits", #0, w0, wzr
    ADR x9, _port_cool
    str wzr, [x9]
    BLOCK 0, 64, 0, wzr

    ; nausea
    CSTR x0, "minecraft:nausea"
    bl _eff_find
    mov w1, #0
    stp w0, w1, [x21, #VT_EFF]
    mov w9, #1000
    str w9, [x21, #VT_EFF+EI_DUR]
    mov w9, #1
    str w9, [x21, #VT_NEFF]
    mov w0, #75
    bl tick
    mov x0, #0
    bl over
    EQ "nausea turns the view at full scale", #0, w0, wzr
    CSTR x0, "screenEffectScale"
    bl _opt_find
    mov w1, w0
    ldr x0, [x20, #UI_OPT]
    fmov d0, #0.25
    bl _opt_set_d
    CSTR x0, "nausea"
    bl over
    EQ "else it glows", #0, w0, #1
    mov w9, #60                     ; it ends
    str w9, [x21, #VT_EFF+EI_DUR]
    mov w0, #9
    bl tick
    mov x0, #0
    bl over
    EQ "still a little", #0, w0, #1
    mov w0, #3
    bl tick
    mov x0, #0
    bl over
    EQ "and gone", #0, w0, wzr
    str wzr, [x21, #VT_NEFF]

    ; a mount: 26 of 30 hearts' halves, the bar at 0.6
    ADR x23, _veh_ride
    MOV32 w9, 0x41cc0000            ; 25.5
    MOV32 w10, 0x41f00000           ; 30
    stp w9, w10, [x23, #8]
    MOV32 w9, 0x3f19999a
    mov w10, #1
    stp w9, w10, [x23, #16]
    mov w10, #150
    str w10, [x21, #VT_AIR]
    mov w9, #7
    str w9, [x21, #VT_XPLEVEL]
    CSTR x0, "ride"
    bl hud
    mov w9, #20
    str w9, [x23, #24]
    mov w9, #(UF_WORLD|UF_CREATIVE)
    str w9, [x20, #UI_FLAGS]
    CSTR x0, "ride_creative"
    bl hud

    ; the loading screen: the map, a fifth of the way after 50 ms, then the portal's and the end's
    str wzr, [x20, #UI_FLAGS]
    str wzr, [x23, #24]
    mov x0, #0
    bl _ui_loading
    ADR x0, a_pl
    fmov d0, #8.0
    fmov d1, #-8.0
    str d0, [x0, #PL_POS]
    str d1, [x0, #PL_POS+16]
    bl loading
    EQ "the bar starts empty", #0, w0, wzr
    ADR x9, _ui_chunks+4
    ldrb w0, [x9, #8*17+8]
    EQ "map", #0, w0, #10
    ldrb w0, [x9, #3*17+8]
    EQ "map", #1, w0, #6
    ldrb w0, [x9, #8*17+4]
    EQ "map", #2, w0, wzr
    ldrb w0, [x9]
    EQ "map", #3, w0, wzr
    ADR x9, clock
    ldr x10, [x9]
    MOV32 w11, 50000000
    add x10, x10, x11
    str x10, [x9]
    bl loading
    MOV32 w1, 0x3e4ccccd            ; 0.2
    EQ "a fifth of the way", #0, w0, w1
    ADR x9, clock
    ldr x10, [x9]
    MOV32 w11, 100000000
    add x10, x10, x11
    str x10, [x9]
    bl loading
    CSTR x0, "loading"
    bl screen
    mov w0, #1
    bl _ui_travel
    CSTR x0, "loading_nether"
    bl screen
    mov w0, #2
    bl _ui_travel
    CSTR x0, "loading_end"
    bl screen
    bl totem
    bl needles
99: CSTR x0, "over"
    bl _t_done
    LEAVE
