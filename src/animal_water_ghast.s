; The happy ghast and its young, the ghastling, as long as nobody rides it. Harness, riding and what the rider's keys do are
; the vehicles' and mount.s's. Ported from reference/horizon crates/horizon-client/src/mobs: happy_ghast.rs, animal_brain.rs
; (its ghastling part), ai.rs (its walk target value), src/game/mobs/ghasts.rs (hatching), and
; horizon-core/src/geometry/sweep.rs (the blocks a moving box crosses).
; The grown one has three goals and controls of its own; the ghastling has none and a brain (animal_water_brain.s).
; Ageing, saving, food and clicks go through animal_water.s, which calls the functions here from its row.
.set AWATER_DEFS_ONLY, 1
.include "../animal_water.s"
.set BRAIN_DEFS_ONLY, 1
.include "../animal_water_brain.s"

.set HG_SETUP, W_U              ; u32 1 set up as a ghastling, 2 as a grown one
.set HG_STILL, W_U+4            ; i32 still_timeout: it stands still as long as this is above 0
.set HG_FLOAT, W_U+8            ; i32 ticks to the next push
.set HG_LEADS, W_DAIR           ; i32 ticks it still counts as the holder of a lead with four ends
.set HG_AIR, W_U+12             ; i32 the air of a ghastling, which breathes under water too
.set PB_FLAGS, 1                ; path.s
.set PBF_AIR, 32
.set BOARD, 10                  ; ticks it stands still after a player stood on it

.zerofill __DATA,__bss,Lx,64,3
.set X_AVOIDS, 0                ; block tag happy_ghast_avoids
.set X_HARNESS, 4               ; item tag harnesses
.set X_FRIENDS, 8               ; entity tag followable_friendly_mobs
.set X_TYPE, 12                 ; its entity type
.set X_SPAWN, 16                ; entity.ghastling.spawn
.set X_VOICES, 20               ; i32[2][3] ambient, hurt, death: ghastling, grown
.macro XID w, off               ; clobbers x16
    adrp x16, Lx@PAGE
    add x16, x16, Lx@PAGEOFF
    ldr \w, [x16, #\off]
.endm
.macro GBEG locals=0            ; a goal's function: x19 EN*, x20 AI*, x21 its state
    ENTER \locals
    mov x19, x0
    mov x20, x1
    mov x21, x2
.endm
; where mount.s, vehicle.s, lead.s, weather.s, sky.s are not in the build
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _mount_ridden, _veh_count, _veh_of, _wx_kind, _wx_can, _sky_clouds, _lead_on
.weak_definition _lead_on
.weak_definition _mount_ridden
.weak_definition _veh_count
.weak_definition _veh_of
.weak_definition _wx_kind
.weak_definition _wx_can
.weak_definition _sky_clouds
_lead_on:
_mount_ridden:
_veh_count:
_veh_of:
_wx_kind:
_wx_can:
    mov w0, #0
    ret
_sky_clouds:                    ; the overworld's
    FS s0, 0x4340547b           ; 192.33
    movi d1, #0
    cbnz w0, 1f
    fmov s1, #1.0
1:  ret

.section __DATA,__const
.p2align 3
.globl _hg_ai
_hg_ai:
    .quad Lg_grown, 0
    .long 0, NAV_GROUND, MV_NONE, LK_DEFAULT
    .space SP_FLYSPEED - SP_MP
    .float 0.05, 0, 0
    .space SP_MALUS - SP_VISITMUL - 4
    .quad Lmalus, 0, Lwalkval, 0, Lmove, Llook
    .space SP_SIZE - SP_LOOKFN - 8
Lai_small:
    .quad Lg_none, 0
    .long SPF_FLOAT | SPF_HOVERS, NAV_FLY, MV_FLY, LK_DEFAULT
    .float 180
    .space SP_FLYSPEED - SP_MP - 4
    .float 0.05, 48, 0
    .space SP_MALUS - SP_VISITMUL - 4
    .quad Lmalus, 0, Lwalkval, Lthink
    .space SP_SIZE - SP_CUSTOM - 8
Lmalus:
    .long PT_NEARFIRE
    .float 16
    .long PT_FIRE
    .float -1
    .long -1, 0
.p2align 3
Lg_grown:
    GOAL 3, _gl_hg_float
    GOAL 4, _gl_hg_tempt
    GOAL 5, _gl_hg_around
Lg_none:
    GOALS_END
.globl _hg_ops
_hg_ops:                        ; AO_*
    .quad _awater_new, _awater_finalize_g, _awater_interact, _awater_set_age, _awater_xp, 0, _aw_egg_baby, _awater_call, 0, 0
; HappyGhastAi, by priority; the activities of one priority as their slots come
Lb_list:
    BD _bv_swim, ACT_CORE, 60, 60
    BD _bv_panic, ACT_CORE, 100, 120, 2.0, 1
    BD _bv_tempt, ACT_IDLE, 60, 60, 0, 1
    BD _bv_look, ACT_CORE, 45, 90
    BD _bv_adult, ACT_IDLE, 0, 0, 0, 1
    BD _bv_move, ACT_CORE, 150, 250
    BD _bv_adult, ACT_IDLE
    BD _bv_count, ACT_CORE, 60, 60, 0, M_TEMPTCD, BR_TEMPTCD
    BD _bv_gate, ACT_IDLE, GTF_SHUFFLE, 0, 0, 9, 2
    BD _bv_stroll, ACT_KID, 0, 0, 1.0, 1    ; 9
    BD _bv_walklook, ACT_KID, 0, 0, 1.0, 3
Lb_sensors: .quad _bs_living, _bs_hurt, _bs_tempt, Lbs_friend, _bs_players
.globl _brain_ghastling
_brain_ghastling:
    .quad Lb_list, Lb_sensors, Lb_speed, Lb_activity, 0, _awater_food, 0, 0, 0
    .long 9, 11, 5, BKF_EYES
    .float 3.0, 16.0, 3.0
    .long 2
    .float 1.0
    .long 30, 31, 0
.section __TEXT,__const
Lvoices: .asciz "minecraft:entity.ghastling.ambient"
    .asciz "minecraft:entity.ghastling.hurt"
    .asciz "minecraft:entity.ghastling.death"
    .asciz "minecraft:entity.happy_ghast.ambient"
    .asciz "minecraft:entity.happy_ghast.hurt"
    .asciz "minecraft:entity.happy_ghast.death"
    .byte 0
Lsix: .byte 1,0,0, -1,0,0, 0,1,0, 0,-1,0, 0,0,1, 0,0,-1
.text
.p2align 2

; _hg_init(): ids by name, once
FN _hg_init
    ENTER
    ADR x19, Lx
.macro HTAG reg, name, off
    mov w0, #\reg
    CSTR x1, "minecraft:\name"
    bl _tag_find
    str w0, [x19, #\off]
.endm
    HTAG 0, happy_ghast_avoids, X_AVOIDS
    HTAG 1, harnesses, X_HARNESS
    HTAG 2, followable_friendly_mobs, X_FRIENDS
    CSTR x0, "minecraft:happy_ghast"
    bl _ent_find
    str w0, [x19, #X_TYPE]
    ADR x9, _ent_flat_voice         ; its voice has no random pitch
    str w0, [x9]
    CSTR x0, "minecraft:entity.ghastling.spawn"
    bl _snd_find
    str w0, [x19, #X_SPAWN]
    mov w20, #0
1:  mov w1, w20
    ADR x0, Lvoices
    bl _aw_nth
    bl _snd_find
    add x9, x19, #X_VOICES
    str w0, [x9, w20, uxtw #2]
    add w20, w20, #1
    cmp w20, #6
    b.lo 1b
    LEAVE

; ================================================================ grown or young
; ready(x19 EN*): HappyGhast.ageBoundaryReached: adultGhastSetup or babyGhastSetup, where its age asks for the other one
Lready:
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #HG_SETUP]
    ubfx w9, w9, #7, #1             ; EF2_BABY
    mov w11, #2
    sub w9, w11, w9
    cmp w9, w10
    b.ne 2f
1:  ret
2:  ENTER
    ldr x20, [x19, #EN_AI]
    str w9, [x19, #HG_SETUP]
    mov w21, w9
    mov x0, x19
    bl _ai_goals_clear
    mov x0, x19
    bl _nav_stop
    str wzr, [x20, #AI_MOP]
    stp xzr, xzr, [x20, #AI_MW]
    stp xzr, xzr, [x20, #AI_MW+16]  ; and AI_MSPD
    stp xzr, xzr, [x20, #AI_LW]
    str xzr, [x20, #AI_LW+16]
    str wzr, [x20, #AI_LCOOL]
    str wzr, [x19, #HG_FLOAT]
    ADR x22, _hg_ai
    ADR x9, Lai_small
    cmp w21, #1
    csel x22, x9, x22, eq
    str x22, [x20, #AI_SPEC]
    ldp w9, w10, [x22, #SP_FLAGS]
    stp w9, w10, [x20, #AI_NAVF]
    ldp w9, w10, [x22, #SP_MOVE]
    stp w9, w10, [x20, #AI_MKIND]
    fmov s0, #16.0
    FS s1, 0x42400000               ; 48
    fcsel s0, s1, s0, eq
    str s0, [x20, #AI_NPATHLEN]
    mov x0, x19
    bl _nav_visits
    cmp w21, #1
    b.eq 9f
    ; Brain.stopAll of a ghastling that grew up: nothing is remembered, nothing runs, and it is never made anew
    mov w9, #AI_TARGETS
    add x21, x20, x9
    ldr x25, [x21]
    cbz x25, 5f
    ldr w26, [x25, #BK_NALL]
    add x9, x21, #BR_E
3:  str wzr, [x9], #BE_SIZE
    subs w26, w26, #1
    b.ne 3b
    stp wzr, wzr, [x21, #BR_HAVE]
    str wzr, [x21, #BR_NVIS]
    str wzr, [x21, #BR_SINKPATH]
    ldr w9, [x20, #AI_FLAGS]
    and w9, w9, #~AIF_PANIC
    str w9, [x20, #AI_FLAGS]
5:  ldr x23, [x22]
6:  ldr x3, [x23, #GE_GOAL]
    cbz x3, 9f
    ldr w2, [x23, #GE_PRIO]
    ldr x4, [x23, #GE_PARAMS]
    mov x0, x19
    mov w1, #0
    bl _ai_goal_add
    add x23, x23, #GE_SIZE
    b 6b
9:  LEAVE

; think(EN*, AI*): SP_CUSTOM of the ghastling. Its brain is made when it is first asked, with its draws
Lthink:
    mov w9, #AI_TARGETS
    ldr x9, [x1, x9]
    cbnz x9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ADR x1, _brain_ghastling
    bl _brain_init
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
1:  b _brain_tick

; ghastling: 1.25 to its food, 1.1 after a player or an adult
Lb_speed:
    fmov s0, #1.25
    cbz w0, 1f
    FS s0, 0x3f8ccccd
1:  ret
Lb_activity:
    ldr w9, [x21, #BR_HAVE]
    mov w10, #ACT_PANIC
    tst w9, #(1 << M_PANIC)
    csel w10, w10, wzr, ne          ; ACT_IDLE
    str w10, [x21, #BR_ACT]
    ret
; AdultSensorAnyType: the nearest grown one of any kind that is good to follow
Lbs_friend:
    LACKS M_VIS, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, Lf_friend
    bl _br_closest
    ldp x29, x30, [sp], #16
    cbz x0, 1f
    MSET M_ADULT
    mov x1, x0
    add x0, x21, #BR_ADULT
    b _ai_remember
1:  MCLR M_ADULT
2:  ret
Lf_friend:
    cmp x0, #1
    b.eq 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne 1f
    ldr w1, [x0, #EN_TYPE]
    XID w0, X_FRIENDS
    b _tag_has
1:  mov w0, #0
    ret

; walkval(EN*, w1 x, w2 y, w3 z) -> s0: HappyGhast.getWalkTargetValue: open air, best just above the ground
Lwalkval:
    ENTER
    ldr x19, [x0, #EN_LEVEL]
    mov w20, w1
    mov w21, w2
    mov w22, w3
    movi d8, #0
    bl Lisair
    cbz w0, 9f
    fmov s8, #5.0
    sub w21, w21, #1
    bl Lisair
    cbz w0, 9f
    sub w21, w21, #1
    bl Lisair
    cbnz w0, 9f
    fmov s8, #10.0
9:  fmov s0, s8
    LEAVE
; isair(x19 LVL*, w20 x, w21 y, w22 z) -> w0
Lisair:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    bl _path_rec
    ldrb w0, [x0, #PB_FLAGS]
    ubfx w0, w0, #5, #1             ; PBF_AIR
    ldp x29, x30, [sp], #16
    ret

; ================================================================ how the grown one moves
; What one question for the way needs, x21 while it is asked
.set CR_BOX, 0                  ; f64[6] its box now
.set CR_MOV, 48                 ; f64[3] the way
.set CR_C0, 72                  ; f64[3] the middle of its box now, and there
.set CR_C1, 96
.set CR_AMT, 120                ; f64[3] half its size, less 1e-7
.set CR_DEST, 144               ; f64[6] its box there
.set CR_SHAPES, 192             ; the pack's shapes and boxes
.set CR_BOXES, 200
.set CR_LO, 208                 ; i32[3] each, blocks to visit
.set CR_HI, 220
.set CR_POS, 232                ; i32[3]
.set CR_SIGN, 244               ; i32[3]
.set CR_SIZE3, 256              ; f64[3]
.set CR_CORN, 280               ; f64[3]
.set CR_FIN, 304                ; f64[3] the corner that goes first, there and now
.set CR_ORG, 328
.set CR_INC, 352                ; f64[3]
.set CR_BND, 376                ; f64[3]
.set CR_PT, 400                 ; f64[3]
.set CR_UNIT, 424               ; f64[6]
.set CR_FAT, 472                ; f64[6]
.set CR_BYTES, 528

; hits(x21 CR*, x0 const f64 box[6]) -> w0 1: AABB.collidedAlongVector for one box
Lhits:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp d0, d1, [x0]
    ldp d2, d3, [x0, #16]
    ldp d4, d5, [x0, #32]
    ldp d6, d7, [x21, #CR_AMT]
    ldr d16, [x21, #CR_AMT+16]
    fsub d0, d0, d6
    fsub d1, d1, d7
    fsub d2, d2, d16
    fadd d3, d3, d6
    fadd d4, d4, d7
    fadd d5, d5, d16
    add x0, x21, #CR_FAT
    stp d0, d1, [x0]
    stp d2, d3, [x0, #16]
    stp d4, d5, [x0, #32]
.irp at, CR_C1, CR_C0               ; min <= p < max
    ldp d6, d7, [x21, #\at]
    ldr d16, [x21, #\at+16]
    fcmp d6, d0
    fccmp d7, d1, #8, ge
    fccmp d16, d2, #8, ge
    fccmp d6, d3, #0, ge
    fccmp d7, d4, #0, mi
    fccmp d16, d5, #0, mi
    b.mi 8f
.endr
    add x1, x21, #CR_C0
    add x2, x21, #CR_C1
    add x3, x21, #CR_PT             ; the walk below reads its own point before it visits
    bl _aabb_clip
    tbz w0, #31, 8f
    mov w0, #0
    b 9f
8:  mov w0, #1
9:  ldp x29, x30, [sp], #16
    ret

; cross(x19 EN*, x21 CR*, w22 1 along the way or 0 around its end, w23 x, w24 y, w25 z) -> w0 1:
; GhastMoveControl.blockTraversalPossible. Along the way a block it touches already never stops it
Lcross:
    ENTER 48
    cbz w22, 1f
    ldp d0, d1, [x21, #CR_BOX]
    ldp d2, d3, [x21, #CR_BOX+16]
    ldp d4, d5, [x21, #CR_BOX+32]
    scvtf d16, w23
    scvtf d17, w24
    scvtf d18, w25
    fmov d19, #1.0
    fadd d20, d16, d19
    fadd d21, d17, d19
    fadd d22, d18, d19
    fcmp d0, d20
    fccmp d1, d21, #0, mi
    fccmp d2, d22, #0, mi
    fccmp d16, d3, #0, mi
    fccmp d17, d4, #0, mi
    fccmp d18, d5, #0, mi
    b.mi 8f
1:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _lvl_get
    mov w26, w0
    bl _path_rec
    ldrb w9, [x0, #PB_FLAGS]
    tst w9, #PBF_AIR
    b.ne 8f
    mov w0, w26
    bl _st_rec
    mov x27, x0
    ldrh w1, [x27, #ST_BLOCK]
    XID w0, X_AVOIDS
    bl _tag_has
    cbnz w0, 7f
    ldrb w9, [x27, #ST_FLUID]
    cbz w9, 3f
    cbz w22, 7f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _ent_fluid_at
    cbz w0, 3f
    mov w26, w0
    fmov s1, #9.0                   ; its height in ninths, without the rounding of f32
    fmul s0, s0, s1
    frinta s0, s0
    fcvt d0, s0
    fmov d1, #9.0
    fdiv d0, d0, d1
    scvtf d16, w23
    scvtf d17, w24
    scvtf d18, w25
    fmov d19, #1.0
    fadd d3, d16, d19
    fadd d4, d17, d0
    fadd d5, d18, d19
    mov x0, sp
    stp d16, d17, [x0]
    stp d18, d3, [x0, #16]
    stp d4, d5, [x0, #32]
    bl Lhits
    cbz w0, 3f
    ldr w9, [x19, #EN_FLAGS]        ; only through what it is in
    mov w10, #EF2_INWATER
    mov w11, #EF2_INLAVA
    cmp w26, #1
    csel w10, w10, w11, eq
    tst w9, w10
    cset w0, ne
    b 9f
3:  ldrh w9, [x27, #ST_COLL]
    ldp x10, x11, [x21, #CR_SHAPES]
    add x10, x10, x9, lsl #3
    ldp w12, w28, [x10]             ; first box, count
    cbz w28, 8f
    cbz w22, 7f
    mov w13, #48
    umaddl x26, w12, w13, x11
4:  scvtf d16, w23
    scvtf d17, w24
    scvtf d18, w25
    ldp d0, d1, [x26]
    ldp d2, d3, [x26, #16]
    ldp d4, d5, [x26, #32]
    fadd d0, d0, d16
    fadd d1, d1, d17
    fadd d2, d2, d18
    fadd d3, d3, d16
    fadd d4, d4, d17
    fadd d5, d5, d18
    mov x0, sp
    stp d0, d1, [x0]
    stp d2, d3, [x0, #16]
    stp d4, d5, [x0, #32]
    bl Lhits
    cbnz w0, 7f
    add x26, x26, #48
    subs w28, w28, #1
    b.ne 4b
8:  mov w0, #1
9:  LEAVE
7:  mov w0, #0
    LEAVE

; cells(x19, x21, w22) -> w0 1 when it can cross every block of CR_LO..CR_HI
Lcells:
    ENTER
    ldr w24, [x21, #CR_LO+4]
1:  ldr w9, [x21, #CR_HI+4]
    cmp w24, w9
    b.gt 8f
    ldr w25, [x21, #CR_LO+8]
2:  ldr w9, [x21, #CR_HI+8]
    cmp w25, w9
    b.gt 5f
    ldr w23, [x21, #CR_LO]
3:  ldr w9, [x21, #CR_HI]
    cmp w23, w9
    b.gt 4f
    bl Lcross
    cbz w0, 9f
    add w23, w23, #1
    b 3b
4:  add w25, w25, #1
    b 2b
5:  add w24, w24, #1
    b 1b
8:  mov w0, #1
9:  LEAVE
; blocks(x21 CR*, d0-d5 box): CR_LO and CR_HI = its blocks, the one at its far edge too. Leaf
Lblocks:
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x21, #CR_LO]
    str w11, [x21, #CR_LO+8]
    fcvtms w9, d3
    fcvtms w10, d4
    fcvtms w11, d5
    stp w9, w10, [x21, #CR_HI]
    str w11, [x21, #CR_HI+8]
    ret

; reach(x19 EN*, x21 CR*, d0-d2 where to, seen from its feet) -> w0 1: GhastMoveControl.canReach
FN _hghast_reach
    ENTER
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fadd d6, d3, d0                 ; there, and the way again from that
    fadd d7, d4, d1
    fadd d16, d5, d2
    fsub d6, d6, d3
    fsub d7, d7, d4
    fsub d16, d16, d5
    stp d6, d7, [x21, #CR_MOV]
    str d16, [x21, #CR_MOV+16]
    ldp s17, s18, [x19, #EN_WIDTH]
    fcvt d17, s17
    fcvt d18, s18
    fmov d19, #0.5
    fmul d17, d17, d19
    fsub d20, d3, d17               ; its box
    fsub d21, d5, d17
    fadd d22, d3, d17
    fadd d23, d4, d18
    fadd d24, d5, d17
    stp d20, d4, [x21, #CR_BOX]
    stp d21, d22, [x21, #CR_BOX+16]
    stp d23, d24, [x21, #CR_BOX+32]
    fsub d25, d22, d20              ; its size and middle
    fsub d26, d23, d4
    fsub d27, d24, d21
    fmul d28, d25, d19
    fmul d29, d26, d19
    fmul d30, d27, d19
    fadd d8, d20, d28
    fadd d9, d4, d29
    fadd d10, d21, d30
    stp d8, d9, [x21, #CR_C0]
    str d10, [x21, #CR_C0+16]
    fadd d8, d8, d6
    fadd d9, d9, d7
    fadd d10, d10, d16
    stp d8, d9, [x21, #CR_C1]
    str d10, [x21, #CR_C1+16]
    FD d31, 0x3e7ad7f29abcaf48      ; 1e-7
    fsub d28, d28, d31
    fsub d29, d29, d31
    fsub d30, d30, d31
    stp d28, d29, [x21, #CR_AMT]
    str d30, [x21, #CR_AMT+16]
    fadd d8, d20, d0                ; its box there
    fadd d9, d4, d1
    fadd d10, d21, d2
    fadd d11, d22, d0
    fadd d12, d23, d1
    fadd d13, d24, d2
    stp d8, d9, [x21, #CR_DEST]
    stp d10, d11, [x21, #CR_DEST+16]
    stp d12, d13, [x21, #CR_DEST+32]
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    str x0, [x21, #CR_SHAPES]
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    str x0, [x21, #CR_BOXES]
    ; one block around its end must be free
    fmov d6, #1.0
    fsub d0, d8, d6
    fsub d1, d9, d6
    fsub d2, d10, d6
    fadd d3, d11, d6
    fadd d4, d12, d6
    fadd d5, d13, d6
    bl Lblocks
    mov w22, #0
    bl Lcells
    cbz w0, 99f
    ; and so must be every block on the way
    mov w22, #1
    ldp d0, d1, [x21, #CR_MOV]
    ldr d2, [x21, #CR_MOV+16]
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    FD d4, 0x3ddb7cdfc0000000       ; 1e-5 squared, in f32
    fcmp d3, d4
    b.mi 90f
    fneg d14, d0                    ; where it is now, seen from there
    fneg d15, d1
    fneg d16, d2
    fadd d0, d8, d14
    fadd d3, d11, d14
    fadd d1, d9, d15
    fadd d4, d12, d15
    fadd d2, d10, d16
    fadd d5, d13, d16
    bl Lblocks
    bl Lcells
    cbz w0, 99f
    ; furthest_corner: the corner whose way sweeps over all the others'
    ldp d0, d1, [x21, #CR_MOV]
    ldr d2, [x21, #CR_MOV+16]
    fmov d3, #1.0
    fmov d4, #-1.0
    fcmp d0, #0.0
    fcsel d5, d3, d4, ge            ; x, y, z: 1 or -1
    fcmp d1, #0.0
    fcsel d6, d3, d4, ge
    fcmp d2, #0.0
    fcsel d7, d3, d4, ge
    fabs d16, d0
    fabs d17, d1
    fabs d18, d2
    fcmp d16, d17
    fccmp d16, d18, #2, ls
    b.hi 1f
    fneg d19, d5                    ; -x, -z, y
    fneg d20, d7
    fmov d21, d6
    b 3f
1:  fcmp d17, d18
    b.hi 2f
    fmov d19, d7                    ; z, -y, -x
    fneg d20, d6
    fneg d21, d5
    b 3f
2:  fneg d19, d6                    ; -y, x, -z
    fmov d20, d5
    fneg d21, d7
3:  stp d19, d20, [x21, #CR_CORN]
    str d21, [x21, #CR_CORN+16]
    ; per axis: x28 offset of the f64, w27 of the i32
    mov x28, #0
    mov x27, #0
4:  add x9, x21, x28
    ldr d0, [x9, #CR_DEST]
    ldr d1, [x9, #CR_DEST+24]
    fsub d2, d1, d0                 ; size
    str d2, [x9, #CR_SIZE3]
    fmov d3, #0.5
    fmul d4, d2, d3
    fadd d5, d0, d4                 ; middle
    ldr d6, [x9, #CR_CORN]
    fmul d4, d4, d6
    fadd d5, d5, d4
    str d5, [x9, #CR_FIN]
    ldr d7, [x9, #CR_MOV]
    fsub d5, d5, d7
    str d5, [x9, #CR_ORG]
    add x10, x21, x27
    fcvtms w11, d5
    str w11, [x10, #CR_POS]
    frintm d16, d5
    fsub d16, d5, d16               ; fraction
    mov x11, #0x7fefffffffffffff    ; f64::MAX
    fmov d17, x11
    fcmp d7, #0.0
    cset w11, gt
    csinv w11, w11, wzr, pl         ; 1, 0, -1
    str w11, [x10, #CR_SIGN]
    b.eq 5f
    scvtf d18, w11
    fdiv d17, d18, d7
5:  str d17, [x9, #CR_INC]
    fmov d18, #1.0
    fsub d18, d18, d16
    fcmp d7, #0.0
    fcsel d16, d18, d16, gt
    fmul d17, d17, d16
    str d17, [x9, #CR_BND]
    add x27, x27, #4
    add x28, x28, #8
    cmp x27, #12
    b.lo 4b
6:  ldp d0, d1, [x21, #CR_BND]      ; the next block of that corner's way
    ldr d2, [x21, #CR_BND+16]
    fmov d3, #1.0
    fcmp d0, d3
    b.ls 7f
    fcmp d1, d3
    b.ls 7f
    fcmp d2, d3
    b.hi 90f
7:  fcmp d0, d1                     ; the smaller of the first two, and of ties the later
    fcsel d4, d0, d1, mi
    cset w9, pl
    fcmp d4, d2
    mov w10, #2
    csel w9, w9, w10, mi
    add x10, x21, w9, uxtw #2
    ldr w11, [x10, #CR_POS]
    ldr w12, [x10, #CR_SIGN]
    add w11, w11, w12
    str w11, [x10, #CR_POS]
    add x10, x21, w9, uxtw #3
    ldr d0, [x10, #CR_BND]
    ldr d1, [x10, #CR_INC]
    fadd d0, d0, d1
    str d0, [x10, #CR_BND]
    ldp w23, w24, [x21, #CR_POS]
    ldr w25, [x21, #CR_POS+8]
    scvtf d0, w23
    scvtf d1, w24
    scvtf d2, w25
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    add x0, x21, #CR_UNIT
    stp d0, d1, [x0]
    stp d2, d3, [x0, #16]
    stp d4, d5, [x0, #32]
    add x1, x21, #CR_ORG
    add x2, x21, #CR_FIN
    add x3, x21, #CR_PT
    bl _aabb_clip
    tbnz w0, #31, 6b
    mov x28, #0
    mov x27, #0
8:  add x9, x21, x28
    add x10, x21, x27
    ldr w11, [x10, #CR_POS]
    scvtf d0, w11
    FD d1, 0x3ee4f8b580000000       ; 1e-5 in f32
    fmov d2, #1.0
    fadd d3, d0, d1
    fadd d4, d0, d2
    fsub d4, d4, d1
    ldr d5, [x9, #CR_PT]
    fcmp d5, d3
    fcsel d5, d3, d5, mi
    fcmp d5, d4
    fcsel d5, d4, d5, gt
    ldr d6, [x9, #CR_SIZE3]
    ldr d7, [x9, #CR_CORN]
    fmul d6, d6, d7
    fsub d5, d5, d6
    fcvtms w12, d5                  ; the other side of the box
    cmp w11, w12
    csel w13, w11, w12, lt
    csel w14, w11, w12, gt
    str w13, [x10, #CR_LO]
    str w14, [x10, #CR_HI]
    add x27, x27, #4
    add x28, x28, #8
    cmp x27, #12
    b.lo 8b
    bl Lcells
    cbnz w0, 6b
    b 99f
90: ldp d0, d1, [x21, #CR_DEST]
    ldp d2, d3, [x21, #CR_DEST+16]
    ldp d4, d5, [x21, #CR_DEST+32]
    bl Lblocks
    bl Lcells
99: LEAVE

; move(EN*, AI*): Ghast.GhastMoveControl of a careful ghast: a push every 2 to 6 ticks while the way is free
Lmove:
    ENTER CR_BYTES
    mov x19, x0
    mov x20, x1
    mov x21, sp
    ldr w9, [x19, #HG_STILL]
    cmp w9, #0
    b.le 1f
    str wzr, [x20, #AI_MOP]
    bl _nav_stop                    ; Mob.stopInPlace
    str xzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+8]
    str wzr, [x19, #EN_SPEED]
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
1:  ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.ne 9f
    ldr w9, [x19, #HG_FLOAT]
    sub w10, w9, #1
    str w10, [x19, #HG_FLOAT]
    cmp w9, #0
    b.gt 9f
    mov w1, #5
    bl _aw_bound
    ldr w9, [x19, #HG_FLOAT]
    add w9, w9, w0
    add w9, w9, #2
    str w9, [x19, #HG_FLOAT]
    ldp d0, d1, [x20, #AI_MW]
    ldr d2, [x20, #AI_MW+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _hghast_reach
    cbnz w0, 2f
    str wzr, [x20, #AI_MOP]
    b 9f
2:  fmul d0, d8, d8
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    FD d1, 0x3ee4f8b580000000
    fcmp d0, d1
    b.mi 9f
    ldr d1, [x20, #AI_FLYATTR]
    fmov d2, #5.0
    fmov d3, #3.0
    fmul d1, d1, d2
    fdiv d1, d1, d3
    fdiv d8, d8, d0
    fdiv d9, d9, d0
    fdiv d10, d10, d0
    fmul d8, d8, d1
    fmul d9, d9, d1
    fmul d10, d10, d1
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    fadd d3, d3, d8
    fadd d4, d4, d9
    fadd d5, d5, d10
    stp d3, d4, [x19, #EN_VEL]
    str d5, [x19, #EN_VEL+16]
9:  LEAVE

; look(EN*, AI*): HappyGhastLookControl: square to the world while it stands still, to what it looks at, or where it flies
Llook:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #HG_STILL]
    cmp w9, #0
    b.le 1f
    ldr s0, [x19, #EN_YAW]
    FS s1, 0x42b40000               ; 90
    bl _fmodf
    FS s1, 0x42b40000
    FS s2, 0x42340000               ; 45
    fsub s3, s0, s1
    fcmp s0, s2
    fcsel s0, s3, s0, ge
    fneg s2, s2
    fadd s3, s0, s1
    fcmp s0, s2
    fcsel s0, s3, s0, mi
    ldr s1, [x19, #EN_YAW]
    fsub s1, s1, s0
    str s1, [x19, #EN_YAW]
    str s1, [x19, #EN_HEADYAW]
    b 9f
1:  ldr w9, [x20, #AI_LCOOL]
    cmp w9, #0
    b.le 2f
    sub w9, w9, #1
    str w9, [x20, #AI_LCOOL]
    ldr d0, [x20, #AI_LW]
    ldr d1, [x20, #AI_LW+16]
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    bl Lheading
    str s0, [x19, #EN_HEADYAW]
    b 9f
2:  mov x0, x19
    bl _ai_target
    cbnz x0, 9f
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    bl Lheading
9:  LEAVE
; heading(x19 EN*, d0 x, d1 z) -> s0 the yaw of that way, its own and its body's now
Lheading:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _proj_atan2
    fcvt s0, d0
    fneg s0, s0
    FS s1, 0x42652ee0               ; 180 / pi, in f32
    fmul s0, s0, s1
    str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_BODYYAW]
    ldp x29, x30, [sp], #16
    ret

; ================================================================ goals of the grown one
; HappyGhastFloatGoal: FloatGoal, but not while it stands still
GOALDEF _gl_hg_float, GF_JUMP | GF_EVERY, Lfl_use, Lfl_use, 0, 0, Lfl_tick
Lfl_use:
    ldr w9, [x0, #HG_STILL]
    cmp w9, #0
    b.gt 1f
    ADR x9, _gl_float
    ldr x9, [x9, #GL_USE]
    br x9
1:  mov w0, #0
    ret
Lfl_tick:
    ADR x9, _gl_float
    ldr x9, [x9, #GL_TICK]
    br x9

; TemptGoal.ForNonPathfinders: after a player with snowballs, and a bare one after a harness too. State: i32 calmDown
GOALDEF _gl_hg_tempt, GF_MOVE | GF_LOOK, Lt_use, Lt_use, 0, Lt_stop, Lt_tick
Lt_use:
    ldr w9, [x2]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x2]
    mov w0, #0
    ret
1:  GBEG
    ADR x22, _ai_player
    ldr w9, [x22, #PV_FLAGS]
    mov w10, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    and w9, w9, w10
    cmp w9, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 8f
    ldr x9, [x22, #PV_LEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cbz x9, 2f
    cmp x9, x10
    b.ne 8f
2:  ldr w0, [x22, #PV_MAIN]
    bl Lwants
    cbnz w0, 3f
    ldr w0, [x22, #PV_OFF]
    bl Lwants
    cbz w0, 8f
3:  ldr d0, [x22, #PV_VIS]
    fmov d1, #1.0
    fcmp d0, #0.0
    fcsel d0, d1, d0, eq
    ldr w9, [x22, #PV_HEADTYPE]     ; behind the head of its own kind it is seen half as well
    ldr w10, [x19, #EN_TYPE]
    add w10, w10, #1
    fmov d1, #0.5
    fmul d1, d0, d1
    cmp w9, w10
    fcsel d0, d1, d0, eq
    fmov d1, #16.0
    fmul d0, d0, d1
    fmov d1, #2.0
    fmaxnm d8, d0, d1
    fmul d8, d8, d8
    bl Lfeet2
    fcmp d0, d8
    cset w0, ls
    LEAVE
8:  mov w0, #0
    LEAVE
; feet2(x19 EN*, x22 PV*) -> d0 how far away their feet are, squared. Leaf
Lfeet2:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [x22, #PV_POS]
    ldr d5, [x22, #PV_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret
; wants(x19 EN*, w0 item) -> w0 1
Lwants:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    cbz w0, 9f
    bl _awater_food
    cbnz w0, 9f
    LDPO w9, w10, x19, EN_EQUIP+4*32
    cmp w9, #0
    ccmp w10, #0, #4, ne
    mov w0, #0
    b.gt 9f                         ; it wears one
    ldr w1, [sp, #16]
    XID w0, X_HARNESS
    bl _tag_has
9:  ldp x29, x30, [sp], #32
    ret
Lt_stop:
    str wzr, [x1, #AI_MOP]
    mov w9, #50                     ; reducedTickDelay(100)
    str w9, [x2]
    ret
Lt_tick:
    GBEG
    ADR x22, _ai_player
    mov x0, x19
    ldr d0, [x22, #PV_POS]
    ldr d1, [x22, #PV_EYEY]
    ldr d2, [x22, #PV_POS+16]
    bl _ai_look_at
    bl Lfeet2
    FD d1, 0x4048800000000000       ; 49: nearer than 7 it waits
    fcmp d0, d1
    b.pl 1f
    str wzr, [x20, #AI_MOP]
    b 9f
1:  add x0, x19, #EN_RNG
    bl _lr_double
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    ldr d6, [x22, #PV_POS]
    ldr d7, [x22, #PV_EYEY]
    ldr d16, [x22, #PV_POS+16]
    fsub d6, d6, d3
    fsub d7, d7, d4
    fsub d16, d16, d5
    fmul d6, d6, d0
    fmul d7, d7, d0
    fmul d16, d16, d0
    fadd d0, d6, d3
    fadd d1, d7, d4
    fadd d2, d16, d5
    mov x0, x19
    fmov d3, #1.0
    bl _ai_want
9:  LEAVE

; Ghast.RandomFloatAroundGoal, with a home and a liking for open air beside something solid
GOALDEF _gl_hg_around, GF_MOVE, La_use, La_no, La_start
La_no:
    mov w0, #0
    ret
La_use:
    ldr w9, [x1, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.ne 1f
    ldp d0, d1, [x1, #AI_MW]
    ldr d2, [x1, #AI_MW+16]
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #1.0
    fcmp d0, d1
    b.mi 1f
    FD d1, 0x40ac200000000000       ; 3600
    fcmp d0, d1
    cset w0, hi
    ret
1:  mov w0, #1
    ret
La_start:
    GBEG
    mov w23, #64
    mov w24, #0                     ; the last place was within its home
1:  bl Lchoose
    bl Lhomely
    mov w24, w0
    cbz w0, 2f
    bl Lgood
    cbnz w0, 8f
2:  subs w23, w23, #1
    b.ne 1b
    cbnz w24, 3f
    bl Lchoose
3:  ldr x0, [x19, #EN_LEVEL]        ; not above the surface it could not see
    fcvtms w1, d8
    fcvtms w2, d10
    bl _lvl_height
    fcvtms w9, d9
    cmp w0, w9
    b.ge 8f
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_MINY]
    cmp w0, w9
    b.le 8f
    ldr d0, [x19, #EN_POS+8]
    fsub d1, d0, d9
    fabs d1, d1
    fsub d9, d0, d1
8:  mov x0, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov d3, #1.0
    bl _ai_want
    LEAVE
; choose(x19 EN*) -> d8-d10 a place up to 16 blocks away on every axis
Lchoose:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.irp n, 8, 9, 10
    bl _aw_float
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    fmov s1, #16.0
    fmul s0, s0, s1
    fcvt d0, s0
    ldr d1, [x19, #EN_POS+8*(\n-8)]
    fadd d\n, d1, d0
.endr
    ldp x29, x30, [sp], #16
    ret
; homely(x20 AI*, d8-d10) -> w0 1: Mob.isWithinHome. Leaf
Lhomely:
    ldr w9, [x20, #AI_HOMER]
    mov w0, #1
    tbnz w9, #31, 1f
    ldp w10, w11, [x20, #AI_HOME]
    ldr w12, [x20, #AI_HOME+8]
    fmov d3, #0.5
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    scvtf d1, w9
    fmul d1, d1, d1
    fcmp d0, d1
    cset w0, mi
1:  ret
; good(x19 EN*, d8-d10) -> w0 1: air, and something that is none less than 16 blocks away along an axis
Lgood:
    ENTER
    ldr x19, [x19, #EN_LEVEL]
    fcvtms w23, d8
    fcvtms w24, d9
    fcvtms w25, d10
    mov w20, w23
    mov w21, w24
    mov w22, w25
    bl Lisair
    cbz w0, 9f
    ADR x26, Lsix
    mov w27, #6
1:  mov w20, w23
    mov w21, w24
    mov w22, w25
    mov w28, #15
2:  ldrsb w9, [x26]
    ldrsb w10, [x26, #1]
    ldrsb w11, [x26, #2]
    add w20, w20, w9
    add w21, w21, w10
    add w22, w22, w11
    bl Lisair
    cbz w0, 8f
    subs w28, w28, #1
    b.ne 2b
    add x26, x26, #3
    subs w27, w27, #1
    b.ne 1b
    mov w0, #0
    LEAVE
8:  mov w0, #1
9:  LEAVE

; ================================================================ the row's functions
; _hg_new(x19 EN*): the constructor makes a grown one; its age may change that later
FN _hg_new
    mov w9, #2
    str w9, [x19, #HG_SETUP]
    mov w9, #300
    str w9, [x19, #HG_AIR]
    ldr x10, [x19, #EN_AI]
    cbz x10, 1f
    FD d0, 0x3fa99999a0000000       ; 0.05 of the record, which is f32: the attribute is f64
    FD d1, 0x3fa999999999999a
    ldr d2, [x10, #AI_FLYATTR]
    fcmp d2, d0
    fcsel d2, d1, d2, eq
    str d2, [x10, #AI_FLYATTR]
1:  ret

; _hg_tick(EN*): a ghastling breathes everywhere: the tick may take a bubble, _hg_post gives it back
FN _hg_tick
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 1f
    ldr w9, [x0, #EN_AIR]
    ldr w10, [x0, #E_AIRMAX]
    mov w11, #300
    cmp w10, #0
    csel w10, w11, w10, eq
    add w11, w9, #4
    cmp w11, w10
    csel w11, w11, w10, lt
    cmp w9, w10
    csel w9, w11, w9, lt
    str w9, [x0, #EN_AIR]
    str w9, [x0, #HG_AIR]
1:  ret

; _hg_pre(EN*): the turn of its AI, unless a rider steers it
FN _hg_pre
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lready
    mov x0, x19
    bl _mount_ridden
    cbnz w0, 1f
    mov x0, x19
    bl _ai_step
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _hg_travel(EN*): HappyGhast.travel: five thirds of its flying speed, in water, lava and air
FN _hg_travel
    FD d0, 0x3fa999999999999a
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    ldr d0, [x9, #AI_FLYATTR]
1:  fcvt s0, d0
    fmov s1, #5.0
    fmov s2, #3.0
    fmul s0, s0, s1
    fdiv s0, s0, s2
    fmov s1, s0
    b _ent_travel_flying

; voices(EN*) -> x9 its three sounds. Leaf, keeps x0
Lvoices3:
    ldr w9, [x0, #EN_FLAGS]
    ADR x10, Lx
    add x10, x10, #X_VOICES
    add x11, x10, #12
    tst w9, #EF2_BABY
    csel x9, x10, x11, ne
    ret
; _hg_hurt(EN*, ..): the voice for this hit
FN _hg_hurt
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lvoices3
    ldur x9, [x9, #4]               ; hurt, death
    ADR x10, _ent_g
    ldr x10, [x10, #G_TSND]
    cbz x10, 1f
    ldr w11, [x0, #EN_TYPE]
    str x9, [x10, w11, uxtw #3]
1:  ldp x29, x30, [sp], #16
    ret
; _hg_call(EN*) -> w1 -1: its ambient sound, played here: always the same pitch, a grown one four times as loud. With
; somebody on its back it calls six times less often
FN _hg_call
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w0, [x0, #EN_ID]
    bl _veh_count
    cbz w0, 1f
    ldr x0, [sp, #16]
    mov w9, #-720
    str w9, [x0, #W_AMB]
1:  ldr x0, [sp, #16]
    bl Lvoices3
    ldr w1, [x9]
    ldr w9, [x0, #EN_FLAGS]
    fmov s1, #1.0
    fmov s0, #4.0
    tst w9, #EF2_BABY
    fcsel s0, s1, s0, ne
    bl _aw_play
    mov w1, #-1
    ldp x29, x30, [sp], #32
    ret

; _hg_hit(EN*, x1 attacker): the next call is as far away as after a call
FN _hg_hit
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w0, [x0, #EN_ID]
    bl _veh_count
    cbz w0, 1f
    ldr x0, [sp, #16]
    mov w9, #-720
    str w9, [x0, #W_AMB]
1:  ldp x29, x30, [sp], #32
    ret

; _hg_click(x19 EN*, w22 item) -> w0 PR_* or -1. HappyGhast.canFallInLove: never, so only a ghastling takes food. Harness,
; shears and riding are mount.s's
FN _hg_click
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    mov w0, #PR_PASS
    csinv w0, w0, wzr, eq
    ret

; _hg_post(EN*): HappyGhast.aiStep and tick: its home, healing, and who stands on it
FN _hg_post
    ENTER
    mov x19, x0
    bl Lready
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 1f
    ldr w9, [x19, #HG_AIR]
    str w9, [x19, #EN_AIR]
1:  ldr w9, [x19, #HG_LEADS]
    subs w9, w9, #1
    csel w9, wzr, w9, lt
    str w9, [x19, #HG_LEADS]
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    ldr x20, [x19, #EN_AI]
    cbz x20, 3f
    cbnz w0, 3f
    mov x0, x19
    bl _lead_on
    cbnz w0, 3f                 ; on a lead its home is the holder's, also while it waits for them
    bl Lhome
3:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 5f
    ldp s0, s1, [x19, #EN_HEALTH]
    fcmp s0, s1
    b.pl 5f
    bl Lwet
    mov w9, #20
    mov w10, #600
    cmp w0, #0
    csel w9, w9, w10, ne
    ldr w10, [x19, #EN_AGE]
    udiv w11, w10, w9
    msub w11, w11, w9, w10
    cbnz w11, 5f
    ldp s0, s1, [x19, #EN_HEALTH]
    fmov s2, #1.0
    fadd s0, s0, s2
    fminnm s0, s0, s1
    str s0, [x19, #EN_HEALTH]
5:  ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 6f
    str wzr, [x19, #HG_STILL]
    b 9f
6:  ldr w9, [x19, #HG_STILL]
    ldr w10, [x19, #EN_AGE]
    mov w11, #60
    cmp w9, #0
    ccmp w10, w11, #4, gt
    b.le 7f
    sub w9, w9, #1
    str w9, [x19, #HG_STILL]
7:  bl Labove
    cbz w0, 9f
    mov w9, #BOARD
    str w9, [x19, #HG_STILL]
9:  LEAVE

; home(x19 EN*, x20 AI*): checkRestriction: 64 blocks without a harness, else 32, around where it was when it had to be set
Lhome:
    LDPO w9, w10, x19, EN_EQUIP+4*32
    cmp w9, #0
    ccmp w10, #0, #4, ne
    cset w9, gt                     ; wears one
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #7, #1
    orr w9, w9, w10
    mov w12, #64
    lsr w12, w12, w9
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    ldr w13, [x20, #AI_HOMER]
    cmp w13, w12
    b.ne 2f
    ldp w13, w14, [x20, #AI_HOME]
    ldr w15, [x20, #AI_HOME+8]
    sub w13, w13, w9
    sub w14, w14, w10
    sub w15, w15, w11
    smull x13, w13, w13
    smaddl x13, w14, w14, x13
    smaddl x13, w15, w15, x13
    add w14, w12, #16
    umull x14, w14, w14
    cmp x13, x14
    b.lt 3f
2:  stp w9, w10, [x20, #AI_HOME]
    str w11, [x20, #AI_HOME+8]
    str w12, [x20, #AI_HOMER]
3:  ret

; wet(x19 EN*) -> w0 1: it is in the clouds, or rain or snow falls on it
Lwet:
    ENTER
    ldr x20, [x19, #EN_LEVEL]
    ldr w0, [x20, #LVL_DIM]
    bl _sky_clouds
    fcmp s1, #0.0
    b.eq 1f
    ldr d2, [x19, #EN_POS+8]
    ldr s3, [x19, #EN_HEIGHT]
    fcvt d3, s3
    fadd d3, d2, d3
    fcvt d4, s0
    fcmp d3, d4
    b.mi 1f
    fmov s5, #4.0
    fadd s0, s0, s5
    fcvt d0, s0
    fcmp d2, d0
    b.ls 8f
1:  ldr s0, [x20, #LVL_RAIN]
    FS s1, 0x3e4ccccd               ; 0.2
    fcmp s0, s1
    b.ls 7f
    mov x0, x20
    bl _wx_can
    cbz w0, 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_light
    lsr w0, w0, #4
    cmp w0, #15
    b.ne 7f
    mov x0, x20
    mov w1, w21
    mov w2, w23
    bl _lvl_height
    cmp w0, w22
    b.gt 7f
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _wx_kind
    cmp w0, #0
    cset w0, ne
9:  LEAVE
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; above(x19 EN*) -> w0 1: scanPlayerAboveGhast: the player, or what carries them in the end, stands on it
Labove:
    ENTER
    ADR x20, _ai_player
    ldr w9, [x20, #PV_FLAGS]
    mov w10, #(TIF_PRESENT | TIF_SPECTATOR)
    and w9, w9, w10
    cmp w9, #TIF_PRESENT
    b.ne 8f
    ldr x9, [x20, #PV_LEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cbz x9, 1f
    cmp x9, x10
    b.ne 8f
1:  add x21, x20, #PV_POS
    ldr w22, [x20, #PV_VEHICLE]
    mov w23, #8
2:  cbz w22, 3f
    mov w0, w22
    bl _ent_by_id
    cbz x0, 3f
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x19, #EN_TYPE]
    eor w24, w9, w10                ; 0: a happy ghast
    add x21, x0, #EN_POS
    cmp x0, x19
    b.eq 8f
    mov w0, w22
    bl _veh_of
    mov w22, w0
    cbnz w0, 21f
    cbz w24, 8f
21: subs w23, w23, #1
    b.ne 2b
3:  ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmov d6, #1.0
    fmul d3, d3, d5
    fsub d16, d0, d3                ; x and z: one more on every side
    fadd d17, d0, d3
    fsub d18, d2, d3
    fadd d19, d2, d3
    fsub d16, d16, d6
    fadd d17, d17, d6
    fsub d18, d18, d6
    fadd d19, d19, d6
    fadd d20, d1, d4                ; top
    fsub d21, d20, d1
    fmul d21, d21, d5
    fadd d21, d20, d21
    FD d7, 0x3ee4f8b580000000
    fsub d20, d20, d7
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    fcmp d0, d16
    fccmp d1, d20, #8, ge
    fccmp d2, d18, #8, ge
    fccmp d0, d17, #0, ge
    fccmp d1, d21, #0, mi
    fccmp d2, d19, #0, mi
    cset w0, mi
    LEAVE
8:  mov w0, #0
    LEAVE

; _hg_write(x19 EN*, x20 NW*), _hg_read(x19 EN*, x20 const NV*)
FN _hg_write
    mov x0, x20
    CSTR x1, "still_timeout"
    ldrsw x2, [x19, #HG_STILL]
    b _nbtw_int
FN _hg_read
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x2, "still_timeout"
    bl _aw_num
    str w0, [x19, #HG_STILL]
    ldp x29, x30, [sp], #16
    ret

; ================================================================ what the others ask and tell
; _hghast_still(EN*) -> w0 1: a grown one that stands still: players, mobs and items can stand on it. Leaf
FN _hghast_still
    ldr w9, [x0, #EN_TYPE]
    XID w10, X_TYPE
    ldr w11, [x0, #EN_FLAGS]
    ldr w12, [x0, #HG_STILL]
    mov w13, #(EF2_ALIVE | EF2_BABY)
    and w11, w11, w13
    cmp w9, w10
    ccmp w11, #EF2_ALIVE, #0, eq
    ccmp w12, #0, #4, eq
    cset w0, gt
    ret
; _lead_ghast(EN *holder or 0): HappyGhast.notifyLeashHolder, from lead.s each tick that a mob or boat hangs on it by four ends.
; _hghast_holds(EN*) -> w0 1: so it does, or did up to four ticks ago: RopesLayer over its harness. Both leaf
FN _lead_ghast
    cbz x0, 1f
    ldr w9, [x0, #EN_TYPE]
    XID w10, X_TYPE
    cmp w9, w10
    b.ne 1f
    mov w9, #5
    str w9, [x0, #HG_LEADS]
1:  ret
FN _hghast_holds
    ldr w9, [x0, #EN_TYPE]
    XID w10, X_TYPE
    ldr w11, [x0, #HG_LEADS]
    cmp w9, w10
    ccmp w11, #0, #4, eq
    cset w0, gt
    ret
; _hghast_boarded(EN*): somebody got on: it need not wait any longer. _hghast_left(EN*): somebody got off: it waits, and when
; nobody is left its home is where it is now
FN _hghast_boarded
    str wzr, [x0, #HG_STILL]
    ret
FN _hghast_left
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w9, #BOARD
    str w9, [x0, #HG_STILL]
    ldr w0, [x0, #EN_ID]
    bl _veh_count
    ldr x9, [sp, #16]
    ldr x9, [x9, #EN_AI]
    cbnz w0, 1f
    cbz x9, 1f
    mov w10, #-1
    str w10, [x9, #AI_HOMER]
1:  ldp x29, x30, [sp], #32
    ret

; _hghast_hatch(LVL*, w1 x, w2 y, w3 z, w4 facing 2 north 3 south 4 west 5 east) -> EN* or 0: DriedGhastBlock.spawnGhastling
FN _hghast_hatch
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    str w4, [sp, #24]
    fmov d3, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d3
    fadd d2, d2, d3
    XID w1, X_TYPE
    bl _ent_spawn
    mov x19, x0
    cbz x0, 9f
    mov x1, x0
    bl _aw_egg_baby
    ADR x9, Lyaws
    ldr w10, [sp, #24]
    ldr s0, [x9, w10, uxtw #2]
.irp o, EN_YAW, EN_HEADYAW, EN_BODYYAW, EN_PYAW, EN_PHEADYAW, EN_PBODYYAW
    str s0, [x19, #\o]
.endr
    mov x0, x19
    XID w1, X_SPAWN
    fmov s0, #1.0
    fmov s1, #1.0
    bl _aw_play
    mov x0, x19
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.section __TEXT,__const
.p2align 2
Lyaws: .float 0, 0, 180, 0, 90, 270
.text
