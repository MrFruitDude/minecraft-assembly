; The frog: croaks, leaps, eats small slimes with its tongue, and lays frogspawn instead of having young. Ported from
; reference/horizon crates/horizon-client/src/mobs: frog.rs, goals.rs (Breed), living.rs (its short steps), finalize.rs,
; entity_nbt.rs, and src/game/mobs/creatures/mod.rs. The arc of its leap is the goat's (animal_land_goat.s), as in Horizon.
; Food, love, clicks and saving go through animal_water.s, which calls the functions here from its row.
.set AWATER_DEFS_ONLY, 1
.include "../animal_water.s"
.include "ge.inc"

; ED_D0 0 temperate, 1 warm, 2 cold. ED_D1 to D4 the ages + 1 at which it began to leap, croak, shoot its tongue, float still
.set FR_VAR, EN_DATA0
.set FR_ANIM, EN_DATA0+4
.set FR_IDLE, EN_DATA0+16
.set FR_JUMP, W_U               ; i32 LONG_JUMP_COOLDOWN_TICKS + 1, 0 = none
.set FR_PREG, W_U+4             ; u32 IS_PREGNANT
.set FR_POSE, W_U+8             ; u32 PO_*
.set FR_LIMB, W_U+12            ; f32 EN_LIMB before the tick
.set FR_GLIDE, W_U+16           ; u32 discardFriction: nothing slows its leap
.set PO_STAND, 0                ; or the index of its word at FR_ANIM + 1
.set PO_JUMP, 1
.set PO_CROAK, 2
.set PO_TONGUE, 3
; what it forgets when it is loaded again, from AI_USER on
.set FU_SCAN, 0                 ; i32 ticks to the next look for food
.set FU_LAY, 4                  ; u32 it walks to a place to lay
.set FU_PHASE, 8                ; u32 PH_*
.set FU_EAT, 12
.set FU_PATH, 16
.set FU_TIME, 20
.set FU_NEAR, 24                ; WH NEAREST_ATTACKABLE
.set FU_TARGET, 40              ; WH ATTACK_TARGET
.set FU_UNREACH, 56             ; {i32 id, i32 ticks left}, the oldest first
.set UNREACH, 5
.set FU_SIZE, FU_UNREACH+8*UNREACH
.set TP_DONE, 0
.set TP_MOVE, 1
.set TP_CATCH, 2
.set TP_EAT, 3

.set PB_FLAGS, 1                ; path.s
.set PBF_FWATER, 8
.set PBF_FLAVA, 16
.set PBF_AIR, 32
.set LE_VARIANT, 16             ; loot.s
.set NEARBY, 8                  ; blocks it looks for land
.zerofill __DATA,__bss,Lx,64,3
.set X_PREFER, 0                ; block tags
.set X_SUPPORT, 4
.set X_FOOD, 8                  ; entity tag frog_food
.set X_SLIME, 12                ; entity types
.set X_MAGMA, 16
.set X_COLD, 20                 ; biome tags
.set X_WARM, 24
.set X_HONEY, 28                ; block
.set X_SPAWN, 32                ; state frogspawn
.set X_TONGUE, 36               ; sounds
.set X_EAT, 40
.set X_LEAP, 44
.set X_STEP, 48
.set X_LAY, 52
.set MAXFOOD, 8
.zerofill __DATA,__bss,Lfood,4+4*MAXFOOD,2
.zerofill __DATA,__bss,Lbest,16,3 ; EN*, f64 its squared distance
.macro XID w, off               ; clobbers x16
    adrp x16, Lx@PAGE
    add x16, x16, Lx@PAGEOFF
    ldr \w, [x16, #\off]
.endm
.macro GBEG locals=0            ; a goal's function: x19 EN*, x20 AI*, x21 its state, x22 its parameters
    ENTER \locals
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
.endm
.macro POS3 e                   ; d0-d2 = where it is
    ldp d0, d1, [\e, #EN_POS]
    ldr d2, [\e, #EN_POS+16]
.endm

.section __DATA,__data
.p2align 3
Lp_panic: .double 2.0
    .quad 0                     ; its damage tag + 1
.section __DATA,__const
.p2align 3
.globl _frog_ai
_frog_ai:
    .quad Lg_frog, 0
    .long SPF_ANIMAL | SPF_SWIMGRAV | SPF_SHALLOW, NAV_AMPHI, MV_SWIM, LK_DEFAULT
    .float 85, 10, 0.02, 0.1, 0, 0, 5, 35
    .space SP_MALUS - SP_HEADSPD - 4
    .quad Lm_frog
    .space SP_CUSTOM - SP_MALUS - 8
    .quad Lstep
    .space SP_SIZE - SP_CUSTOM - 8
Lm_frog:
    .long PT_NEARFIRE
    .float 16
    .long PT_FIRE
    .float -1
    .long PT_WATER
    .float 4
    .long PT_TRAPDOOR
    .float -1
    .long -1, 0
.p2align 3
Lg_frog:                        ; the order of registration counts
    GOAL 1, _gl_land_panic, Lp_panic
    GOAL 2, _gl_breed, Lp_breed
    GOAL 3, _gl_frog_tempt, Lp_tempt
    GOAL 2, _gl_frog_tongue
    GOAL 2, _gl_frog_lay
    GOAL 3, _gl_frog_jump
    GOAL 4, _gl_frog_croak
    GOAL 5, _gl_frog_land
    GOAL 6, _gl_frog_stroll, Lp_stroll
    GOAL 7, _gl_look_player, Lp_look
    GOAL 8, _gl_look_around
    GOALS_END
Lp_breed: .double 1.0
    .quad 0, Lbreed
Lp_tempt: .double 1.25
    .quad Lfood, 0
    .double 0
Lp_stroll: .double 1.0
    .long 1, GSTF_DRY
    .float 0.001
    .long 0
    .quad 0, 0
Lp_look: .float 6, 0
    .long 0, 0
    .quad 0
Lsides: .byte 0, -1, 1, 0, 0, 1, -1, 0  ; Direction.Plane.HORIZONTAL: x, z
.globl _frog_ops
.p2align 3
_frog_ops:                      ; AO_*: a spawn egg on it gives no young, and its colour decides which froglight a magma cube leaves
    .quad _awater_new, _awater_finalize_g, _awater_interact, _awater_set_age, _awater_xp, Lloot, 0, _awater_call, 0, 0
.section __TEXT,__const
Lvariants:
    .asciz "temperate"
    .asciz "warm"
    .asciz "cold"
    .byte 0
Lnamed:
    .asciz "minecraft:temperate"
    .asciz "minecraft:warm"
    .asciz "minecraft:cold"
    .byte 0
.text
.p2align 2

; _frog_init(): ids by name, once
FN _frog_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, Lx
.macro FTAG reg, name, off
    mov w0, #\reg
    CSTR x1, "minecraft:\name"
    bl _tag_find
    str w0, [x19, #\off]
.endm
.macro FBY fn, name, off
    CSTR x0, "minecraft:\name"
    bl \fn
    str w0, [x19, #\off]
.endm
    FTAG 0, frog_prefer_jump_to, X_PREFER
    FTAG 0, supports_frogspawn, X_SUPPORT
    FTAG 2, frog_food, X_FOOD
    FTAG 4, spawns_cold_variant_frogs, X_COLD
    FTAG 4, spawns_warm_variant_frogs, X_WARM
    FBY _ent_find, slime, X_SLIME
    FBY _ent_find, magma_cube, X_MAGMA
    FBY _blk_find, honey_block, X_HONEY
    FBY _block_by_name, frogspawn, X_SPAWN
    FBY _snd_find, entity.frog.tongue, X_TONGUE
    FBY _snd_find, entity.frog.eat, X_EAT
    FBY _snd_find, entity.frog.long_jump, X_LEAP
    FBY _snd_find, entity.frog.step, X_STEP
    FBY _snd_find, entity.frog.lay_spawn, X_LAY
    mov w0, #1                      ; its food as the list that the shared goal takes
    CSTR x1, "minecraft:frog_food"
    bl _tag_find
    ADR x1, Lfood
    mov w2, #MAXFOOD
    bl _land_tag_list
    mov w0, #5
    CSTR x1, "minecraft:panic_causes"
    bl _tag_find
    add w0, w0, #1
    ADR x9, Lp_panic
    str w0, [x9, #8]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ small helpers
; feet(x19 EN*) -> w1 x, w2 y, w3 z. Leaf
Lfeet:
    POS3 x19
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ret
; blk(x19 EN*, w1 x, w2 y, w3 z) -> w0 state, w1 block, w2 its SF_*, w3 its PBF_*
Lblk:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    str w0, [sp, #16]
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ldr w10, [x0, #ST_FLAGS]
    stp w9, w10, [sp, #20]
    ldr w0, [sp, #16]
    bl _path_rec
    ldrb w3, [x0, #PB_FLAGS]
    ldp w0, w1, [sp, #16]
    ldr w2, [sp, #24]
    ldp x29, x30, [sp], #32
    ret
; say(x19 EN*, w1 sound, s3 volume): from where it is, silent or not
Lsay:
    tbnz w1, #31, 1f
    POS3 x19
    ldr x0, [x19, #EN_LEVEL]
    fmov s4, #1.0
    b _lvl_sound
1:  ret
; pose(x19 EN*, w1 PO_*): the animation of the new one begins. Leaf
Lpose:
    ldr w9, [x19, #FR_POSE]
    cmp w9, w1
    b.eq 1f
    str w1, [x19, #FR_POSE]
    str wzr, [x19, #FR_ANIM]
    str wzr, [x19, #FR_ANIM+4]
    str wzr, [x19, #FR_ANIM+8]
    cbz w1, 1f
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    add x10, x19, #(FR_ANIM - 4)
    str w9, [x10, w1, uxtw #2]
1:  ret
; alive(x0 EN* or 0) -> w0 1. Leaf
Lalive:
    cbz x0, 1f
    ldr w9, [x0, #EN_FLAGS]
    MOV32 w10, (EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    cset w0, eq
1:  ret
; edible(x0 EN*) -> w0 1: Frog.canEat: its food, and of slimes and magma cubes only the smallest
Ledible:
    ldr w1, [x0, #EN_TYPE]
    XID w9, X_SLIME
    XID w10, X_MAGMA
    cmp w1, w9
    ccmp w1, w10, #4, ne
    b.ne 1f
    ldr w9, [x0, #EN_DATA0]
    cmp w9, #1
    b.ne 2f
1:  XID w0, X_FOOD
    b _tag_has
2:  mov w0, #0
    ret
; dist2(x19 EN*, x0 EN*) -> d0 squared distance. Leaf
Ldist2:
    ldp q0, q1, [x19, #EN_POS]
    ldp q2, q3, [x0, #EN_POS]
    fsub v0.2d, v0.2d, v2.2d
    fsub d1, d1, d3
    fmul v0.2d, v0.2d, v0.2d
    fmul d1, d1, d1
    mov d2, v0.d[1]
    fadd d0, d0, d2
    fadd d0, d0, d1
    ret
; walk(x19 EN*, w1 x, w2 y, w3 z, d0 speed): onto that very block
Lwalk:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d0, [sp, #16]
    mov x0, x19
    mov w4, #0
    bl _nav_create
    mov x1, x0
    mov x0, x19
    ldr d0, [sp, #16]
    bl _nav_start
    ldp x29, x30, [sp], #32
    ret
; box(x19 EN*, w0 x, w1 y, w2 z, x3 fn, x4 anything) -> w0 1 when fn ended it: BlockPos.withinManhattan of 8 blocks: the
; nearest first, then by x, by y, and z ahead before z behind. fn(w1 x, w2 y, w3 z, w4 steps away, x5 x4) -> w0 1 to end
Lbox:
    ENTER 32
    stp w0, w1, [sp]
    str w2, [sp, #8]
    stp x3, x4, [sp, #16]
    mov w20, #0                     ; steps
1:  mov w9, #NEARBY
    cmp w20, w9
    csel w21, w20, w9, lt           ; furthest x
    neg w22, w21                    ; x
2:  cmp w22, #0
    cneg w23, w22, mi
    sub w23, w20, w23               ; left for y and z
    mov w9, #NEARBY
    cmp w23, w9
    csel w24, w23, w9, lt
    neg w25, w24                    ; y
3:  cmp w25, #0
    cneg w26, w25, mi
    sub w26, w23, w26               ; z
    cmp w26, #NEARBY
    b.gt 5f
    mov w27, w26
4:  ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w1, w1, w22
    add w2, w2, w25
    add w3, w3, w27
    mov w4, w20
    ldp x9, x5, [sp, #16]
    blr x9
    cbnz w0, 9f
    cmp w27, #0
    b.le 5f
    neg w27, w26
    b 4b
5:  add w25, w25, #1
    cmp w25, w24
    b.le 3b
    add w22, w22, #1
    cmp w22, w21
    b.le 2b
    add w20, w20, #1
    cmp w20, #(3*NEARBY)
    b.le 1b
    mov w0, #0
9:  LEAVE
; stands(x19 EN*, w1, w2, w3) -> w0 1, w1 the PBF_* there: nothing there to bump into, something below
Lstands:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, wzr, [sp, #24]
    bl Lblk
    tst w2, #SF_COLLIDES
    b.ne 8f
    str w3, [sp, #28]
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    sub w2, w2, #1
    bl Lblk
    and w0, w2, #SF_COLLIDES
    ldr w1, [sp, #28]
    ldp x29, x30, [sp], #48
    ret
8:  mov w0, #0
    ldp x29, x30, [sp], #48
    ret

; ================================================================ goals that wait: Unless
; They are the shared ones, while the frog has no word at \off of \base set
.macro UNLESS sym, real, flags, base, off
GOALDEF \sym, \flags, Lun_use\@, Lun_cont\@, Lun_start\@, Lun_stop\@, Lun_tick\@
Lun_use\@:
    ldr w9, [\base, #\off]
    cbnz w9, Lno
    mov w10, #GL_USE
    b Lreal\@
Lun_cont\@:
    ldr w9, [\base, #\off]
    cbnz w9, Lno
    mov w10, #GL_CONT
    b Lreal\@
Lun_start\@:
    mov w10, #GL_START
    b Lreal\@
Lun_stop\@:
    mov w10, #GL_STOP
    b Lreal\@
Lun_tick\@:
    mov w10, #GL_TICK
Lreal\@:
    ADR x9, \real
    ldr x11, [x9, w10, uxtw]
    cbz x11, 1f
    br x11
1:  cmp w10, #GL_CONT               ; none of its own: it asks as at the start
    b.ne 2f
    ldr x11, [x9, #GL_USE]
    br x11
2:  ret
.endm
    UNLESS _gl_frog_tempt, _gl_tempt, GF_MOVE | GF_LOOK, x0, FR_PREG
    UNLESS _gl_frog_stroll, _gl_stroll, GF_MOVE, x1, AI_USER+FU_LAY
Lno:
    mov w0, #0
    ret

; ================================================================ Croak
; State: i32 for how long
GOALDEF _gl_frog_croak, GF_MOVE | GF_EVERY, Lcr_use, Lcr_cont, Lcr_start, Lcr_stop, Lcr_tick
Lcr_use:
    ldr w9, [x0, #FR_POSE]
    cbnz w9, Lno
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_INWATER | EF2_INLAVA)
    and w9, w9, w10
    cmp w9, #EF2_GROUND
    b.ne Lno
    GBEG
    bl _nav_done
    cbz w0, 1f
    mov w1, #4
    bl _aw_bound
    cmp w0, #0
    cset w0, ne
1:  LEAVE
Lcr_cont:
    ldr w9, [x2]
    cmp w9, #60
    cset w0, lt
    ret
Lcr_start:
    str wzr, [x2]
    mov w1, #PO_CROAK
    b Lsetpose
Lcr_stop:
    mov w1, #PO_STAND
Lsetpose:                           ; (EN*, w1 PO_*)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lpose
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lcr_tick:
    ldr w9, [x2]
    add w9, w9, #1
    str w9, [x2]
    ret

; ================================================================ TryFindLand
; State: i64 when it looked last, i32[3] the place, f64 its squared distance so far
.set LD_LAST, 0
.set LD_AT, 8
.set LD_HAS, 20
.set LD_BEST, 24
GOALDEF _gl_frog_land, GF_MOVE, Lld_use, Lld_cont, Lld_start, Lld_stop, 0
Lld_use:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq Lno
    ldr x9, [x0, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    ldr x10, [x2, #LD_LAST]
    sub x10, x9, x10
    cmp x10, #60
    b.lt Lno
    str x9, [x2, #LD_LAST]
    GBEG
    str wzr, [x21, #LD_HAS]
    mov x9, #0x7ff0000000000000
    str x9, [x21, #LD_BEST]
    bl Lfeet
    mov w0, w1
    mov w1, w2
    mov w2, w3
    ADR x3, Lnearland
    mov x4, x21
    bl Lbox
    ldr w0, [x21, #LD_HAS]
    LEAVE
; nearland(x19 EN*, w1, w2, w3, w4 steps, x5 state): the nearest dry place it can stand on, the first of equal ones
Lnearland:
    ENTER
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov x24, x5
    ldr d8, [x5, #LD_BEST]          ; so many steps away nothing can be nearer than that
    fsqrt d0, d8
    FD d1, 0x3ff399999999999a       ; 1.225: from its feet to where the steps are counted from
    fadd d0, d0, d1
    FD d1, 0x3ffbb67ae8584cab       ; the square root of 3
    fmul d0, d0, d1
    scvtf d1, w4
    fcmp d1, d0
    b.gt 8f
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d9, d0, d2
    fcmp d9, d8
    b.pl 7f
    bl Lstands
    cbz w0, 7f
    tst w1, #PBF_FWATER
    b.ne 7f
    str d9, [x24, #LD_BEST]
    stp w21, w22, [x24, #LD_AT]
    mov w9, #1
    stp w23, w9, [x24, #LD_AT+8]    ; and LD_HAS
7:  mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE
Lld_cont:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nav_done
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
Lld_start:
    GBEG
    ldp w1, w2, [x21, #LD_AT]
    ldr w3, [x21, #LD_AT+8]
    fmov d0, #1.5
    bl Lwalk
    LEAVE
Lld_stop:
    b _nav_stop

; ================================================================ LaySpawn: TryFindLandNearLiquid, TryLaySpawnOnFluidNearLand
; State: i64 when it may look again. It holds nothing, and thinks where the others only ask
GOALDEF _gl_frog_lay, 0, Lly_step, Lly_step, 0, Lly_stop, 0
Lly_stop:
    str wzr, [x1, #AI_USER+FU_LAY]
    ret
Lly_step:
    ldr w9, [x0, #FR_PREG]
    cbz w9, Lno
    GBEG
    add x23, x20, #AI_USER
    bl _nav_done
    cbz w0, 3f
    str wzr, [x23, #FU_LAY]         ; the walk is over
    ; find
    bl Lfeet
    stp w1, w2, [sp, #-16]!
    str w3, [sp, #8]
    bl Lblk
    tst w3, #PBF_FWATER
    b.ne 2f
    ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    ldr x10, [x21]
    add x11, x9, #40
    str x11, [x21]                  ; each try puts the next one off
    cmp x9, x10
    b.lt 2f
    ldp w0, w1, [sp]
    ldr w2, [sp, #8]
    ADR x3, Lshore
    mov x4, x21
    bl Lbox
    cbz w0, 2f
    mov w9, #1
    str w9, [x23, #FU_LAY]
2:  add sp, sp, #16
3:  ldr w9, [x23, #FU_LAY]
    cbz w9, 4f
    bl Llay
4:  ldr w0, [x19, #FR_PREG]
    LEAVE
; shore(x19 EN*, w1, w2, w3) -> w0 1: land beside water that it can stand on: it looks and walks there
Lshore:
    ENTER
    mov w21, w1
    mov w22, w2
    mov w23, w3
    bl Lfeet
    cmp w21, w1
    ccmp w23, w3, #0, eq
    b.eq 8f                         ; not its own column
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl Lstands
    cbz w0, 9f
    ADR x24, Lsides
    mov w25, #4
1:  ldrsb w26, [x24], #1
    ldrsb w27, [x24], #1
    add w26, w26, w21
    add w27, w27, w23
    mov w1, w26
    mov w2, w22
    mov w3, w27
    bl Lblk
    tst w3, #PBF_AIR
    b.eq 2f
    mov w1, w26
    sub w2, w22, #1
    mov w3, w27
    bl Lblk
    tst w3, #PBF_FWATER
    b.ne 3f
2:  subs w25, w25, #1
    b.ne 1b
8:  mov w0, #0
9:  LEAVE
3:  scvtf d0, w21
    scvtf d1, w22
    scvtf d2, w23
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x0, x19
    bl _ai_look_at
    mov w1, w21
    mov w2, w22
    mov w3, w23
    fmov d0, #1.0
    bl Lwalk
    mov w0, #1
    LEAVE
; lay(x19 EN*): on the first of the four waters around the block it stands on
.set LAYBOX, 32*48
Llay:
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_INWATER)
    and w9, w9, w10
    cmp w9, #EF2_GROUND
    b.eq 0f
    ret
0:  ENTER LAYBOX
    ADR x24, Lsides
    mov w25, #4
1:  bl Lfeet
    ldrsb w26, [x24], #1
    ldrsb w27, [x24], #1
    add w26, w26, w1
    add w27, w27, w3
    mov w23, w2                     ; where the spawn goes
    mov w1, w26
    mov w3, w27
    bl Lblk
    tst w3, #PBF_AIR
    b.eq 7f
    mov w1, w26
    sub w2, w23, #1
    mov w3, w27
    bl Lblk
    mov w22, w0
    tst w3, #PBF_FWATER
    b.ne 2f
    XID w0, X_SUPPORT
    bl _tag_has
    cbz w0, 7f
2:  mov x0, sp                      ; nothing of it may reach its top
    mov w1, w22
    mov w2, #0
    mov w3, #0
    mov w4, #0
    bl _block_boxes
    fmov d1, #1.0
    mov x9, sp
3:  cbz w0, 4f
    ldr d0, [x9, #32]
    fcmp d0, d1
    b.ge 7f
    add x9, x9, #48
    sub w0, w0, #1
    b 3b
4:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w26
    mov w2, w23
    mov w3, w27
    XID w4, X_SPAWN
    tbnz w4, #31, 5f
    mov w5, #UPD_ALL
    bl _lvl_set
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #GE_block_place
    mov x2, x19
    mov x3, #0
    XID w4, X_SPAWN
    scvtf d0, w26
    scvtf d1, w23
    scvtf d2, w27
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    bl _ge_post
5:  XID w1, X_LAY
    fmov s3, #1.0
    bl Lsay
    str wzr, [x19, #FR_PREG]
    b 9f
7:  subs w25, w25, #1
    b.ne 1b
9:  LEAVE

; ================================================================ ShootTongue
GOALDEF _gl_frog_tongue, GF_MOVE | GF_LOOK | GF_EVERY, Ltg_use, Ltg_cont, Ltg_start, Ltg_stop, Ltg_tick
Ltg_use:
    GBEG
    add x23, x20, #AI_USER
    ldr x9, [x23, #FU_NEAR]
    cbz x9, 8f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_PANIC
    b.ne 8f
    ldr w9, [x19, #FR_POSE]
    cmp w9, #PO_CROAK
    b.eq 8f
    bl _nav_done
    cbz w0, 8f
    add x0, x23, #FU_NEAR
    bl _ai_who
    mov x24, x0
    bl Lalive
    cbz w0, 7f
    mov x0, x24
    bl Ledible
    cbz w0, 9f
    POS3 x24                        ; canPathfindToTarget
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x19
    mov w4, #0
    bl _nav_create
    cbz x0, 3f
    ldr s0, [x0, #PH_DIST]
    fmov s1, #1.75
    fcmp s0, s1
    b.pl 3f
    add x0, x23, #FU_TARGET
    mov x1, x24
    bl _ai_remember
    mov w0, #1
    b 9f
3:  ldr w1, [x24, #EN_ID]           ; out of reach: it forgets it for 100 ticks
    add x9, x23, #FU_UNREACH
    mov w10, #UNREACH
4:  ldp w11, w12, [x9]
    cbz w12, 6f
    cmp w11, w1
    b.eq 7f
    add x9, x9, #8
    subs w10, w10, #1
    b.ne 4b
    add x9, x23, #FU_UNREACH        ; five already: the oldest goes
    add x10, x9, #8
    ldp q0, q1, [x10]
    stp q0, q1, [x9], #32
6:  mov w10, #100
    stp w1, w10, [x9]
7:  stp xzr, xzr, [x23, #FU_NEAR]
8:  mov w0, #0
9:  LEAVE
Ltg_cont:
    GBEG
    add x23, x20, #AI_USER
    mov w0, #0
    ldr w9, [x23, #FU_PHASE]
    cbz w9, 9f
    ldr w9, [x23, #FU_TIME]
    cmp w9, #100
    b.gt 9f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_PANIC
    b.ne 9f
    add x0, x23, #FU_TARGET
    bl _ai_who
    bl Lalive
9:  LEAVE
; prey(x19 EN*, x23 FU) -> x24 its target or 0; it looks into its eyes
Lprey:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x23, #FU_TARGET
    bl _ai_who
    mov x24, x0
    cbz x0, 1f
    POS3 x24
    ldr s3, [x24, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    mov x0, x19
    bl _ai_look_at
1:  ldp x29, x30, [sp], #16
    ret
; chase(x19 EN*, x24)
Lchase:
    mov x0, x19
    mov x1, x24
    mov w2, #0
    fmov d0, #2.0
    b _nav_move_who
Ltg_start:
    GBEG
    add x23, x20, #AI_USER
    bl Lprey
    cbz x24, 9f
    bl Lchase
    mov w9, #10
    stp w9, wzr, [x23, #FU_PATH]    ; and FU_TIME
    mov w9, #TP_MOVE
    str w9, [x23, #FU_PHASE]
9:  LEAVE
Ltg_stop:
    add x9, x1, #AI_USER
    stp xzr, xzr, [x9, #FU_TARGET]
    str wzr, [x9, #FU_PHASE]
    mov w1, #PO_STAND
    b Lsetpose
Ltg_tick:
    GBEG
    add x23, x20, #AI_USER
    bl Lprey
    cbz x24, 9f
    ldr w9, [x23, #FU_TIME]
    add w9, w9, #1
    str w9, [x23, #FU_TIME]
    ldp w9, w10, [x23, #FU_PHASE]   ; and FU_EAT
    cmp w9, #TP_MOVE
    b.eq 1f
    cmp w9, #TP_CATCH
    b.eq 4f
    cmp w9, #TP_EAT
    b.ne 9f
    cmp w10, #10
    b.ge 6f
    add w10, w10, #1
    str w10, [x23, #FU_EAT]
    b 9f
6:  str wzr, [x23, #FU_PHASE]
    b 9f
1:  mov x0, x24
    bl Ldist2
    FD d1, 0x4008800000000000       ; 1.75 squared
    fcmp d0, d1
    b.mi 2f
    ldr w9, [x23, #FU_PATH]
    subs w9, w9, #1
    str w9, [x23, #FU_PATH]
    b.ge 9f
    bl Lchase
    mov w9, #10
    str w9, [x23, #FU_PATH]
    b 9f
2:  fsqrt d8, d0                    ; the tongue: it is drawn towards the frog, whatever it did
    XID w1, X_TONGUE
    fmov s3, #2.0
    bl Lsay
    mov w1, #PO_TONGUE
    bl Lpose
    ldp q0, q1, [x19, #EN_POS]
    ldp q2, q3, [x24, #EN_POS]
    fsub v0.2d, v0.2d, v2.2d
    fsub d1, d1, d3
    FD d2, 0x3ee4f8b580000000       ; 1.0e-5f: Vec3.normalize
    movi v3.2d, #0
    fcmp d8, d2
    b.mi 3f
    dup v2.2d, v8.d[0]
    fmov v3.2d, #0.75
    fdiv v0.2d, v0.2d, v2.2d
    fdiv d1, d1, d8
3:  fmul v0.2d, v0.2d, v3.2d
    fmul d1, d1, d3
    str q0, [x24, #EN_VEL]
    str d1, [x24, #EN_VEL+16]
    mov w9, #TP_CATCH
    stp w9, wzr, [x23, #FU_PHASE]
    b 9f
4:  add w10, w10, #1
    str w10, [x23, #FU_EAT]
    cmp w10, #6
    b.le 9f
    mov w9, #TP_EAT
    str w9, [x23, #FU_PHASE]
    XID w1, X_EAT
    fmov s3, #2.0
    bl Lsay
    mov x0, x19
    mov x1, x24
    bl _awater_bite
    mov x0, x24
    bl Lalive
    cbnz w0, 9f
    mov x0, x24                     ; swallowed: it does not lie about
    bl _ent_remove
9:  LEAVE

; ================================================================ LongJumpToPreferredBlock, LongJumpMidJump
.set LJ_TRIES, 0
.set LJ_PREP, 4                 ; i32 ticks since the place was chosen
.set LJ_CHOSEN, 8               ; u32
.set LJ_MID, 12                 ; u32 LONG_JUMP_MID_JUMP
.set LJ_AIR, 16                 ; i32 ticks it flies, -1 = it has just leapt
.set LJ_FRESH, 20               ; u32 the places around have not been drawn from yet
.set LJ_POS, 24                 ; f64[3] where it stood when it began
.set LJ_V, 48                   ; f64[3] the leap
.set LJ_LOOK, 72                ; f64[3]
.set LJ_WANT, 96                ; u32 it wants a lily pad or a big dripleaf
.set LJ_SIZE, 104
.set LJ_W, 4                    ; blocks to every side, up and down
.set LJ_H, 2
.set LJ_SX, 2*LJ_W + 1
.set LJ_SY, 2*LJ_H + 1
.set LJ_N, LJ_SX*LJ_SY*LJ_SX
GOALDEF _gl_frog_jump, GF_MOVE | GF_LOOK | GF_EVERY, Ljp_use, Ljp_cont, Ljp_start, Ljp_stop, Ljp_tick
; the same while it flies: then no other goal takes over
GOALDEF _gl_frog_flight, GF_MOVE | GF_LOOK | GF_EVERY | GF_NOINT, Ljp_use, Ljp_cont, Ljp_start, Ljp_stop, Ljp_tick

; sample(x19 EN*, w1 divisor): TIME_BETWEEN_LONG_JUMPS of the level's random
Lsample:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    mov w21, w1
    ldr x20, [x19, #EN_LEVEL]
    mov w1, #41
    bl _aw_lbound
    add w0, w0, #100
    udiv w0, w0, w21
    add w0, w0, #1
    str w0, [x19, #FR_JUMP]
    ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Ljp_use:
    ldr w9, [x0, #FR_JUMP]
    ldr w10, [x0, #FR_PREG]
    orr w9, w9, w10
    cbnz w9, Lno
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne Lno
    GBEG
    mov w10, #(EF2_GROUND | EF2_INLAVA)
    and w9, w9, w10
    cmp w9, #EF2_GROUND
    b.ne 5f
    bl Lfeet
    bl Lblk
    XID w9, X_HONEY
    cmp w1, w9
    mov w0, #1
    b.ne 9f
5:  mov w1, #2
    bl Lsample
    mov w0, #0
9:  LEAVE
Ljp_start:
    GBEG
    stp xzr, xzr, [x21]
    mov w9, #20
    str w9, [x21, #LJ_TRIES]
    mov w9, #1
    stp w9, w9, [x21, #LJ_AIR]      ; and LJ_FRESH
    POS3 x19
    stp d0, d1, [x21, #LJ_POS]
    str d2, [x21, #LJ_POS+16]
    bl _aw_float
    fmov s1, #0.5
    fcmp s0, s1
    cset w9, mi
    str w9, [x21, #LJ_WANT]
    LEAVE
Ljp_cont:
    GBEG
    ldr w9, [x21, #LJ_MID]
    cbz w9, 3f
    ldr w22, [x21, #LJ_AIR]
    add w22, w22, #1
    str w22, [x21, #LJ_AIR]
    cbnz w22, 1f
    mov w9, #1
    str w9, [x19, #FR_GLIDE]
    mov w1, #PO_JUMP
    bl Lpose
1:  ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_INWATER)
    mov w0, #0
    tst w9, w10
    b.ne 9f
    cmp w22, #100
    cset w0, le
    b 9f
3:  ldp d0, d1, [x21, #LJ_POS]
    ldr d2, [x21, #LJ_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    b.ne 5f
    ldr w9, [x21, #LJ_TRIES]
    cmp w9, #0
    b.le 5f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 5f
    ldr w9, [x21, #LJ_CHOSEN]
    ldr w10, [x21, #LJ_FRESH]
    orr w9, w9, w10
    mov w0, #1
    cbnz w9, 9f
5:  mov w1, #2
    bl Lsample
    mov w0, #0
9:  LEAVE
Ljp_stop:
    GBEG
    ldr w9, [x21, #LJ_MID]
    cbz w9, 5f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 2f
    FD d3, 0x3fb99999a0000000       ; 0.1f
    ldr d0, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d0, d3
    fmul d2, d2, d3
    str d0, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    XID w1, X_STEP
    fmov s3, #2.0
    bl Lsay
2:  mov w1, #PO_STAND
    bl Lpose
    mov w1, #1
    bl Lsample
5:  str wzr, [x19, #FR_GLIDE]
    mov x9, x21
    mov w10, #LJ_SIZE
6:  str xzr, [x9], #8
    subs w10, w10, #8
    b.ne 6b
    ADR x9, _gl_frog_jump
    stur x9, [x21, #GS_GOAL - GS_STATE]
    LEAVE
Ljp_tick:
    GBEG
    ldr w9, [x21, #LJ_MID]
    cbnz w9, 9f
    ldr w9, [x21, #LJ_CHOSEN]
    cbnz w9, 1f
    ldr w9, [x21, #LJ_TRIES]
    sub w9, w9, #1
    str w9, [x21, #LJ_TRIES]
    bl Lpick
    b 9f
1:  mov x0, x19
    ldp d0, d1, [x21, #LJ_LOOK]
    ldr d2, [x21, #LJ_LOOK+16]
    bl _ai_look_at
    ldr w9, [x21, #LJ_PREP]
    add w9, w9, #1
    str w9, [x21, #LJ_PREP]
    cmp w9, #40
    b.lt 9f
    ldr s0, [x19, #EN_BODYYAW]      ; the leap: longer with jump boost
    str s0, [x19, #EN_YAW]
    mov w9, #1
    str w9, [x19, #FR_GLIDE]
    ADR x9, _ent_g
    ldr w1, [x9, #G_XJUMP]
    mov x0, x19
    bl _ent_effect
    add w0, w0, #1
    scvtf s3, w0
    FS s4, 0x3dcccccd               ; 0.1f
    fmul s3, s4, s3
    fcvt d3, s3
    ldp d0, d1, [x21, #LJ_V]
    ldr d2, [x21, #LJ_V+16]
    fmul d4, d0, d0
    fmul d5, d1, d1
    fmul d6, d2, d2
    fadd d4, d4, d5
    fadd d4, d4, d6
    fsqrt d4, d4
    fadd d3, d4, d3
    fdiv d3, d3, d4
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    mov w9, #1
    mov w10, #-1
    stp w9, w10, [x21, #LJ_MID]     ; and LJ_AIR
    ADR x9, _gl_frog_flight
    stur x9, [x21, #GS_GOAL - GS_STATE]
    XID w1, X_LEAP
    fmov s3, #1.0
    bl Lsay
9:  LEAVE

; prefers(x19 EN*, w1, w2, w3) -> w0 1: a block it likes to land on
Lprefers:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lblk
    XID w0, X_PREFER
    ldp x29, x30, [sp], #16
    b _tag_has
; lands(x19 EN*, x20 AI*, w26 x, w27 y, w28 z) -> w0 1: FrogAi.isAcceptableLandingSpot
Llands:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x23, [sp, #16]
.macro THERE dy=0
    mov w1, w26
    add w2, w27, #\dy
    mov w3, w28
.endm
    THERE 1
    bl Lblk
    mov w23, w3
    THERE
    bl Lblk
    orr w23, w23, w3
    str w3, [sp, #24]
    mov w1, w26
    sub w2, w27, #1
    mov w3, w28
    bl Lblk
    orr w23, w23, w3
    str w2, [sp, #28]
    tst w23, #(PBF_FWATER | PBF_FLAVA)
    b.ne 8f
    XID w0, X_PREFER
    bl _tag_has
    cbnz w0, 7f
    THERE
    bl Lprefers
    cbnz w0, 7f
    THERE
    ldr x0, [x19, #EN_LEVEL]
    bl _path_type
    cmp w0, #PT_TRAPDOOR
    b.eq 7f
    mov w23, w0
    ldr w9, [sp, #24]
    tst w9, #PBF_AIR
    b.eq 1f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w26
    sub w2, w27, #1
    mov w3, w28
    bl _path_type
    cmp w0, #PT_TRAPDOOR
    b.eq 7f
1:  ldr w9, [sp, #28]
    tst w9, #SF_SOLIDRENDER
    b.eq 8f
    add x9, x20, #AI_MALUS
    ldr s0, [x9, w23, uxtw #2]
    fcmp s0, #0.0
    cset w0, eq
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldr x23, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; pick(x19, x20, x21): LongJumpToRandomPos.pickCandidate: places around it, the far ones more often, until one is good
; to land on, in reach of a leap, and not in reach on foot. While it wants a lily pad it goes on drawing until one lies
; below; without any it takes the first one it passed over, and that is its last
.set PK_W, 0                    ; u8 weights in the order z, y, x: the squared distance, 0 = drawn
.set PK_WLEN, (LJ_N + 15) & ~15
.set PK_T, PK_WLEN              ; i32[3] the place
.set PK_FEET, PK_WLEN+16        ; i32[3]
.set PK_PASSED, PK_WLEN+28      ; i32 the first one passed over, -1 none
.set PK_SIZE, PK_WLEN+32
Lpick:
    ENTER PK_SIZE
    str wzr, [x21, #LJ_FRESH]
    bl Lfeet
    add x9, sp, #PK_FEET
    stp w1, w2, [x9]
    mov w10, #-1
    stp w3, w10, [x9, #8]           ; and PK_PASSED
    mov x9, sp
    mov w22, #0                     ; the weights left
    mov w10, #-LJ_W
1:  mov w11, #-LJ_H
2:  mov w12, #-LJ_W
3:  mul w13, w10, w10
    madd w13, w11, w11, w13
    madd w13, w12, w12, w13
    strb w13, [x9], #1
    add w22, w22, w13
    add w12, w12, #1
    cmp w12, #LJ_W
    b.le 3b
    add w11, w11, #1
    cmp w11, #LJ_H
    b.le 2b
    add w10, w10, #1
    cmp w10, #LJ_W
    b.le 1b
    add x10, sp, #PK_WLEN
4:  cmp x9, x10
    b.hs Lpk_next
    strb wzr, [x9], #1
    b 4b
Lpk_next:
    cbz w22, 99f
5:  ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, w22
    bl _lr_bound
    mov x9, sp                      ; the first where the sum goes past the draw
6:  ldr q0, [x9]
    uaddlv h1, v0.16b
    umov w10, v1.h[0]
    subs w11, w0, w10
    b.mi 7f
    mov w0, w11
    add x9, x9, #16
    b 6b
7:  ldrb w10, [x9], #1
    subs w0, w0, w10
    b.pl 7b
    sub x9, x9, #1
    strb wzr, [x9]
    sub w22, w22, w10
    mov x11, sp
    sub x9, x9, x11
    mov w25, w9
    bl Lpk_place
    ldr w9, [x21, #LJ_WANT]
    cbz w9, 8f
    mov w1, w26
    sub w2, w27, #1
    mov w3, w28
    bl Lprefers
    cbnz w0, 8f
    ldr w9, [sp, #PK_PASSED]
    cmp w9, #0
    csel w9, w25, w9, lt
    str w9, [sp, #PK_PASSED]
    cbnz w22, 5b
    bl Lpk_place                    ; w9: it
8:  add x9, sp, #PK_FEET
    ldr w10, [x9]
    ldr w11, [x9, #8]
    cmp w26, w10
    ccmp w28, w11, #0, eq
    b.eq Lpk_next                   ; its own column
    bl Llands
    cbz w0, Lpk_next
    scvtf d0, w26
    scvtf d1, w27
    scvtf d2, w28
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [x21, #LJ_LOOK]
    str d2, [x21, #LJ_LOOK+16]
    mov x0, x19
    add x1, x21, #LJ_LOOK
    add x2, x21, #LJ_V
    fmov s0, #1.0                   ; it leaps at its full size
    bl _land_jump_arc
    cbz w0, Lpk_next
    add x1, sp, #PK_T               ; a path of at most 8 blocks
    stp w26, w27, [x1]
    str w28, [x1, #8]
    ldr d8, [x20, #AI_FOLLOW]
    ldr s9, [x20, #AI_NPATHLEN]
    fmov d0, #8.0
    fmov s1, #8.0
    str d0, [x20, #AI_FOLLOW]
    str s1, [x20, #AI_NPATHLEN]
    mov x0, x19
    mov w2, #1
    mov w3, #0
    bl _nav_create_any
    str d8, [x20, #AI_FOLLOW]
    str s9, [x20, #AI_NPATHLEN]
    cbz x0, 9f
    ldr w9, [x0, #PH_REACHED]
    cbnz w9, Lpk_next
9:  mov w9, #1
    stp wzr, w9, [x21, #LJ_PREP]    ; and LJ_CHOSEN
99: LEAVE
; place(w9 index, sp of pick) -> w26 x, w27 y, w28 z. Leaf
Lpk_place:
    mov w10, #LJ_SX
    udiv w11, w9, w10
    msub w12, w11, w10, w9          ; x
    mov w10, #LJ_SY
    udiv w13, w11, w10              ; z
    msub w14, w13, w10, w11         ; y
    add x10, sp, #PK_FEET
    ldp w26, w27, [x10]
    ldr w28, [x10, #8]
    sub w12, w12, #LJ_W
    sub w14, w14, #LJ_H
    sub w13, w13, #LJ_W
    add w26, w26, w12
    add w27, w27, w14
    add w28, w28, w13
    ret

; ================================================================ the animal
; step(EN*, AI*): server_ai_step: its cooldown, what it could not reach, and every 20 ticks the nearest food it sees
Lstep:
    ldr w9, [x0, #FR_JUMP]          ; 1 is a cooldown of 0, which goes the tick after
    cmp w9, #0
    cset w10, ne
    sub w9, w9, w10
    str w9, [x0, #FR_JUMP]
    add x2, x1, #AI_USER
    add x9, x2, #FU_UNREACH
    mov x10, x9
    mov w11, #UNREACH
1:  ldp w12, w13, [x9], #8
    subs w13, w13, #1
    b.le 2f
    stp w12, w13, [x10], #8
2:  subs w11, w11, #1
    b.ne 1b
3:  cmp x10, x9
    b.hs 4f
    str xzr, [x10], #8
    b 3b
4:  ldr w9, [x2, #FU_SCAN]
    subs w9, w9, #1
    str w9, [x2, #FU_SCAN]
    b.le 5f
    ret
5:  ENTER
    mov x19, x0
    mov x20, x2
    mov w9, #20
    str w9, [x20, #FU_SCAN]
    stp xzr, xzr, [x20, #FU_NEAR]
    ADR x9, Lbest
    str xzr, [x9]
    FD d0, 0x4059000000000000       ; 100: ten blocks
    str d0, [x9, #8]
    ADR x1, Lnearer
    fmov d0, #10.0
    fmov d1, #10.0
    bl _land_any
    ADR x9, Lbest
    ldr x1, [x9]
    cbz x1, 9f
    add x0, x20, #FU_NEAR
    bl _ai_remember
9:  LEAVE
Lnearer:                            ; (EN*, EN *it) -> 0: on with the next one
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl Ledible
    cbz w0, 9f
    mov x0, x20
    bl Ldist2
    fmov d8, d0
    ADR x21, Lbest
    ldr d1, [x21, #8]
    fcmp d0, d1
    b.pl 8f
    ldr w9, [x20, #EN_ID]
    ldr x10, [x19, #EN_AI]
    add x10, x10, #(AI_USER + FU_UNREACH)
    mov w11, #UNREACH
1:  ldp w12, w13, [x10], #8
    cmp w12, w9
    ccmp w13, #0, #4, eq
    b.ne 8f
    subs w11, w11, #1
    b.ne 1b
    mov x0, x19
    mov x1, x20
    bl _ai_sees
    cbz w0, 9f
    str x20, [x21]
    str d8, [x21, #8]
8:  mov w0, #0
9:  LEAVE

; breed(EN *parent, EN *partner): Frog.spawnChildFromBreeding: no young: the parent will lay
Lbreed:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x23, [x0, #EN_LEVEL]
    bl _aw_rest
    mov w9, #1
    str w9, [x19, #FR_PREG]
    mov x0, x19
    mov w1, #18
    bl _awater_event
    bl _aw_breed_orb
    LEAVE

; loot(EN*, LE*, w2): also of the frog that ate it: which froglight
Lloot:
    ldr w9, [x0, #FR_VAR]
    str w9, [x1, #LE_VARIANT]
    ret

; _frog_new(x19 EN*)
FN _frog_new
    ret
; _frog_eat(EN*): playEatingSound
FN _frog_eat
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    XID w1, X_EAT
    fmov s3, #2.0
    bl Lsay
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _frog_tick(EN*): how far its legs were, for _frog_post
FN _frog_tick
    ldr s0, [x0, #EN_LIMB]
    str s0, [x0, #FR_LIMB]
    ret
; _frog_post(EN*): Frog.updateWalkAnimation: 25 times its way and not 4, none while it leaps; and its idle floating
FN _frog_post
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 2f
    ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_PREV]
    ldr d2, [x0, #EN_POS+16]
    ldr d3, [x0, #EN_PREV+16]
    fsub d0, d0, d1
    fsub d2, d2, d3
    fmul d0, d0, d0
    fmul d2, d2, d2
    fadd d0, d0, d2
    fsqrt d0, d0
    fcvt s0, d0
    fmov s1, #25.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    movi d1, #0
    ldr w10, [x0, #FR_ANIM]
    cmp w10, #0
    fcsel s0, s0, s1, eq
    ldr s2, [x0, #EN_LIMBPSPD]
    fsub s0, s0, s2
    FS s1, 0x3ecccccd               ; 0.4
    fmul s0, s0, s1
    fadd s2, s2, s0
    ldr s1, [x0, #FR_LIMB]
    fadd s1, s1, s2
    stp s1, s2, [x0, #EN_LIMB]
2:  tst w9, #EF2_INWATER
    ldr s0, [x0, #EN_LIMBSPD]
    FS s1, 0x3727c5ac               ; 1e-5
    fccmp s0, s1, #0, ne
    b.hi 3f                         ; it moves
    tst w9, #EF2_INWATER
    b.eq 3f
    ldr w10, [x0, #FR_IDLE]
    cbnz w10, 4f
    ldr w10, [x0, #EN_AGE]
    add w10, w10, #1
    str w10, [x0, #FR_IDLE]
4:  ret
3:  str wzr, [x0, #FR_IDLE]
    ret

; _frog_travel(EN*): Frog.travelInWater, and travelInAir while shouldDiscardFriction holds: its input is nought then,
; it falls, and nothing slows it
FN _frog_travel
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #(EF2_INWATER | EF2_INLAVA)
    tst w9, w10
    b.ne 1f
    ldr w9, [x0, #FR_GLIDE]
    cbnz w9, 2f
1:  b _ax_travel                    ; the axolotl's is the same
2:  ENTER
    mov x19, x0
    bl _ent_move
    ldr d8, [x19, #EN_VEL+8]
    ADR x9, _ent_g
    ldr w1, [x9, #G_XLEVIT]
    mov x0, x19
    bl _ent_effect
    adds w0, w0, #1
    b.le 3f
    scvtf d0, w0
    FD d1, 0x3fa999999999999a       ; 0.05
    fmul d0, d1, d0
    fsub d0, d0, d8
    FD d1, 0x3fc999999999999a       ; 0.2
    fmul d0, d0, d1
    fadd d8, d8, d0
    b 4f
3:  mov x0, x19
    bl _ent_gravity
    fsub d8, d8, d0
4:  str d8, [x19, #EN_VEL+8]
    LEAVE

; _frog_finalize: see _awater_finalize_g: its colour by the biome, though one draw of the level goes with it, and the
; first pause before a leap
FN _frog_finalize
    adrp x9, _passive_biome_fn@PAGE
    ldr x9, [x9, _passive_biome_fn@PAGEOFF]
    mov w24, #0
    cbz x9, 3f
    bl Lfeet
    mov x0, x20
    blr x9
    mov w25, w0
    tbnz w0, #31, 3f
    mov w24, #2
    XID w0, X_COLD
    bl Lintag
    cbnz w0, 3f
    mov w24, #1
    XID w0, X_WARM
    bl Lintag
    cbnz w0, 3f
    mov w24, #0
3:  mov w1, #1
    bl _aw_lbound
    str w24, [x19, #FR_VAR]
    mov w1, #41
    bl _aw_lbound
    add w0, w0, #101
    str w0, [x19, #FR_JUMP]
    b _aw_fin_age
Lintag:                             ; (w0 tag or -1, w25 biome)
    tbnz w0, #31, 1f
    mov w1, w25
    b _tag_has
1:  mov w0, #0
    ret

; _frog_write(x19 EN*, x20 NW*)
FN _frog_write
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w1, [x19, #FR_VAR]
    ADR x0, Lnamed
    bl _aw_nth
    mov x2, x0
    mov x0, x20
    CSTR x1, "variant"
    bl _nbtw_string
.macro OPEN key
    mov x0, x20
    CSTR x1, "\key"
    bl _nbtw_begin
.endm
.macro SHUT n=1
.rept \n
    mov x0, x20
    bl _nbtw_end
.endr
.endm
    OPEN "Brain"
    OPEN "memories"
    ldr w9, [x19, #FR_PREG]
    cbz w9, 1f
    OPEN "minecraft:is_pregnant"
    OPEN "value"
    SHUT 2
1:  ldr w9, [x19, #FR_JUMP]
    cbz w9, 2f
    OPEN "minecraft:long_jump_cooling_down"
    ldr w2, [x19, #FR_JUMP]
    sub w2, w2, #1
    sxtw x2, w2
    mov x0, x20
    CSTR x1, "value"
    bl _nbtw_int
    SHUT
2:  SHUT 2
    ldp x29, x30, [sp], #16
    ret
.set VX, 48                         ; an NV of nbt.s
; _frog_read(x19 EN*, x20 const NV *compound): a colour nobody knows changes nothing
FN _frog_read
    ENTER 4*VX
    str wzr, [x19, #FR_PREG]
    str wzr, [x19, #FR_JUMP]
    mov x0, sp
    mov x1, x20
    CSTR x2, "variant"
    bl _nbtr_get
    cbz w0, 1f
    mov x0, sp
    add x1, sp, #VX
    mov x2, #64
    bl _nbtr_str
    tbnz w0, #31, 1f
    ADR x0, Lvariants
    add x1, sp, #VX
    bl _aw_whichis
    tbnz w0, #31, 1f
    str w0, [x19, #FR_VAR]
1:  mov x0, sp
    mov x1, x20
    CSTR x2, "Brain"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #VX
    mov x1, sp
    CSTR x2, "memories"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #2*VX
    add x1, sp, #VX
    CSTR x2, "minecraft:is_pregnant"
    bl _nbtr_get
    cmp w0, #0
    cset w9, ne
    str w9, [x19, #FR_PREG]
    add x0, sp, #2*VX
    add x1, sp, #VX
    CSTR x2, "minecraft:long_jump_cooling_down"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #3*VX
    add x1, sp, #2*VX
    CSTR x2, "value"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #3*VX
    bl _nbtr_int
    add w0, w0, #1
    str w0, [x19, #FR_JUMP]
9:  LEAVE
