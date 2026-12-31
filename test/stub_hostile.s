; Stand-ins for the modules hostile.s calls, for t_hostile.s. Each foreign module has its own block:
; assemble with -defsym REAL_ENTITY=1, REAL_PROJ=1, REAL_AI=1, REAL_EXPLODE=1, REAL_VITALS=1, REAL_ITEM=1 to leave a
; block out and link the real file instead. No path finder and no goal engine here: a test calls the
; goal functions itself, from _stub_living.
.set AI_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.data
.p2align 3
.globl _stub_living             ; fn(EN*) run by the living tick, 0 = nothing
_stub_living: .quad 0
.globl _stub_see                ; answer of _ai_sees
_stub_see: .long 1
.globl _stub_sky                ; answer of _ai_sky
_stub_sky: .long 1
.globl _stub_idle               ; answer of _nav_done
_stub_idle: .long 1
.globl _stub_blast              ; last _explode_as: u32 calls, u32 cause, f32 power, pad, f64[3]
_stub_blast: .space 48
.globl _stub_hit                ; last _ent_hurt or _vit_hurt: u32 calls, type, f32 amount, pad, who, attacker
_stub_hit: .space 48
.globl _stub_effect             ; EI of the last _vit_effect_add
_stub_effect: .space 16
.globl _stub_visits             ; the last _nav_visits
_stub_visits: .quad 0, 0
.globl _stub_walk               ; the last _nav_move_who
_stub_walk: .quad 0, 0
.globl _stub_voice
_stub_voice: .quad 0
.globl _stub_owner              ; w2 of the last _proj_new
_stub_owner: .long 0
.globl _stub_inbox              ; 1: _ent_in_box finds the whole pool; 2: whatever is there and meets the box
_stub_inbox: .long 0
.globl _stub_path               ; what _nav_create finds: 0 nothing, 1 a way that arrives, 2 one that does not, 3 such a one
                                ; or, every second time, nothing
_stub_path: .long 1
.p2align 3
.globl _stub_goal               ; the last _nav_create: i32[3], calls; the last _nav_start: f64 speed, u32 calls; u32 _nav_stop calls
_stub_goal: .space 32
.globl _stub_args               ; running hash (FNV over whole words) of what the calls marked ARG were given
_stub_args: .quad 0
.globl _stub_climb, _stub_slip  ; answers of _ent_climbable and _ent_friction
_stub_climb: .long 0
_stub_slip: .float 0.6
.globl _stub_removed            ; u32 _ent_remove calls
_stub_removed: .long 0
.p2align 3
.globl _stub_lastspawn
_stub_lastspawn: .quad 0
.text
; ARG r: one more word for _stub_args. Changes x15-x17 only
.macro ARG r
    ADR x17, _stub_args
    ldr x16, [x17]
    eor x16, x16, \r
    MOV64 x15, 0x100000001b3
    mul x16, x16, x15
    str x16, [x17]
.endm
; ARGV x: three doubles at x. Changes x13-x17
.macro ARGV x
    ldp x13, x14, [\x]
    ARG x13
    ARG x14
    ldr x13, [\x, #16]
    ARG x13
.endm

; what the real modules need from still others: nothing drops, and the old world is empty
.macro NOTHING names:vararg
    .irp n, \names
    .globl _\n
    .weak_definition _\n
_\n:
    .endr
    mov x0, #0
    ret
.endm
; ray.s names world.s's level; nothing here casts rays through it
.data
.p2align 3
.globl _lvl_main
.weak_definition _lvl_main
_lvl_main: .space 256
.text
    NOTHING ent_drop, world_get_block, world_set_block, world_get_chunk

; with the real entity.s: an empty level
.ifdef REAL_ENTITY
FN _stub_ents_reset
    ADR x0, _stub_level
    b _ent_clear
.endif
.ifndef REAL_ENTITY
.set POOL, 64
.zerofill __DATA,__bss,Lpool,POOL*E_STRIDE,4
.zerofill __DATA,__bss,Lused,8,3
.zerofill __DATA,__bss,Lents_of,LE_SIZE,3
; _ent_spawn(LVL*, w1 type, d0, d1, d2) -> EN*: id = its number, own random = Java seed of the id
FN _ent_spawn
    ENTER
    mov x19, x0
    mov w20, w1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ADR x9, Lused
    ldr w21, [x9]
    cmp w21, #POOL
    b.hs 8f
    add w10, w21, #1
    str w10, [x9]
    ADR x22, Lpool
    lsl x9, x21, #10
    add x22, x22, x9
    mov x0, x22
    mov w1, #0
    mov w2, #E_STRIDE
    bl _memset
    add w9, w21, #1
    stp w9, w20, [x22, #EN_ID]
    mov w9, #EF2_ALIVE
    str w9, [x22, #EN_FLAGS]
    stp d8, d9, [x22, #EN_POS]
    str d10, [x22, #EN_POS + 16]
    stp d8, d9, [x22, #EN_PREV]
    str d10, [x22, #EN_PREV + 16]
    str x19, [x22, #EN_LEVEL]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    lsl w10, w20, #6
    add x9, x0, x10
    ldp s0, s1, [x9, #ET_WIDTH]
    stp s0, s1, [x22, #EN_WIDTH]
    ldr s0, [x9, #ET_EYE]
    str s0, [x22, #E_EYE]
    ldr s0, [x9, #ET_HEALTH]
    stp s0, s0, [x22, #EN_HEALTH]
    add x0, x22, #EN_RNG
    add w1, w21, #1
    bl _lr_seed
    ADR x9, _stub_lastspawn
    str x22, [x9]
    mov x0, x22
    b 9f
8:  mov x0, #0
9:  LEAVE
; _stub_ents_reset(): an empty pool
.globl _stub_ents_reset
_stub_ents_reset:
    ADR x9, Lused
    str xzr, [x9]
    ret
FN _ent_remove
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #EF2_REMOVED
    orr w9, w9, w10
    and w9, w9, #~EF2_ALIVE
    str w9, [x0, #EN_FLAGS]
    ADR x9, _stub_removed
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _ent_in_box
    ARGV x1
    add x12, x1, #24
    ARGV x12
    ADR x9, _stub_inbox
    ldr w9, [x9]
    mov w0, #0
    cbz w9, 2f
    cmp w9, #2
    ADR x9, Lused
    ldr w9, [x9]
    ADR x10, Lpool
    b.eq 3f
1:  cmp w0, w9
    b.hs 2f
    str x10, [x2, w0, uxtw #3]
    add x10, x10, #E_STRIDE
    add w0, w0, #1
    b 1b
2:  ret
3:  cbz w9, 2b
    sub w9, w9, #1
    ldr w11, [x10, #EN_FLAGS]
    tbnz w11, #15, 4f               ; EF2_REMOVED
    ldp s0, s1, [x10, #EN_WIDTH]
    fmov s2, #0.5
    fmul s0, s0, s2
    fcvt d0, s0
    fcvt d1, s1
    ldp d2, d3, [x10, #EN_POS]
    ldr d4, [x10, #EN_POS + 16]
    fsub d5, d2, d0
    ldr d6, [x1, #24]
    fcmp d5, d6
    b.pl 4f
    fadd d5, d2, d0
    ldr d6, [x1]
    fcmp d5, d6
    b.ls 4f
    ldr d6, [x1, #32]
    fcmp d3, d6
    b.pl 4f
    fadd d5, d3, d1
    ldr d6, [x1, #8]
    fcmp d5, d6
    b.ls 4f
    fsub d5, d4, d0
    ldr d6, [x1, #40]
    fcmp d5, d6
    b.pl 4f
    fadd d5, d4, d0
    ldr d6, [x1, #16]
    fcmp d5, d6
    b.ls 4f
    cmp w0, w3
    b.hs 2b
    str x10, [x2, w0, uxtw #3]
    add w0, w0, #1
4:  add x10, x10, #E_STRIDE
    b 3b
; ground as grippy as most and no ladders, unless told otherwise; the effects its list has; gravity as given
FN _ent_friction
    fmov w9, s0
    ARG x9
    ADR x9, _stub_slip
    ldr s0, [x9]
    ret
FN _ent_climbable
    ADR x9, _stub_climb
    ldr w0, [x9]
    ret
FN _ent_effect
    ldr w9, [x0, #E_NEFF]
    add x10, x0, #E_EFF
    mov w0, #-1
1:  cbz w9, 2f
    ldp w11, w12, [x10], #EI_SIZE
    sub w9, w9, #1
    cmp w11, w1
    b.ne 1b
    mov w0, w12
2:  ret
FN _ent_gravity
    ldr d0, [x0, #E_GRAV]
    ret
FN _ent_travel_fluid
    ret
FN _ent_register
    ret
FN _ent_moved
    ret
.globl _ent_g
.zerofill __DATA,__bss,_ent_g,G_SIZE,4
FN _ent_jump
    ret
FN _ent_set_size
    stp s0, s1, [x0, #EN_WIDTH]
    str s2, [x0, #E_EYE]
    ret
; the living tick: age, _stub_base for the base tick, what the module put into _ent_ambient_fn, then the test's own part
.globl _ent_ambient_fn, _stub_base
.zerofill __DATA,__common,_ent_ambient_fn,8,3
.zerofill __DATA,__common,_stub_base,8,3
FN _ent_living_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w9, [x0, #EN_AGE]
    add w9, w9, #1
    str w9, [x0, #EN_AGE]
    ADR x9, _stub_base
    ldr x9, [x9]
    cbz x9, 2f
    blr x9
    ldr x0, [sp, #16]
2:  ADR x10, _ent_ambient_fn
    ldr x9, [x10]
    str xzr, [x10]
    cbz x9, 3f
    ldr w10, [x0, #EN_FLAGS]
    tbz w10, #0, 3f
    blr x9
    ldr x0, [sp, #16]
3:  ldp x29, x30, [sp], #32
    ADR x9, _stub_living
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret
; health goes down by the amount, nothing else. _stub_voice: the hurt and death sounds its type has just then
FN _ent_living_hurt
    ADR x9, _ent_g
    ldr x9, [x9, #G_TSND]
    cbz x9, 1f
    ldr w10, [x0, #EN_TYPE]
    ldr x9, [x9, x10, lsl #3]
    ADR x10, _stub_voice
    str x9, [x10]
1:
    ldr s1, [x0, #EN_HEALTH]
    fsub s1, s1, s0
    str s1, [x0, #EN_HEALTH]
    mov w0, #1
    ret
FN _ent_hurt
    b Lrecord
.endif

.ifndef REAL_VITALS
FN _vit_hurt
    b Lrecord
; keeps the effect in _stub_effect
FN _vit_effect_add
    ldp x9, x10, [x1]
    ADR x11, _stub_effect
    stp x9, x10, [x11]
    mov w0, #1
    ret
.endif
; who x0, w1 type, s0 amount, x2 attacker
Lrecord:
    ADR x9, _stub_hit
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    str s0, [x9, #8]
    stp x0, x2, [x9, #16]
    mov w0, #1
    ret

; potions and thrown things: only what a test looks at
.ifndef REAL_ENTITY
; _ent_add_effect(EN*, w1 id, w2 amp, w3 ticks, w4 flags): kept in _stub_effect as an EI
FN _ent_add_effect
    ADR x9, _stub_effect
    stp w1, w2, [x9]
    stp w3, w4, [x9, #8]
    mov w0, #1
    ret
; no world to move in: the velocity is the move
FN _ent_move
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    ldp d3, d4, [x0, #EN_VEL]
    ldr d5, [x0, #EN_VEL + 16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS + 16]
    ret
FN _ent_move_relative
    fmov w9, s0
    ARG x9
    ret
FN _ent_remove_effect
    mov w0, #0
    ret
FN _ent_travel_air
    ret
FN _ent_heal
    ldp s1, s2, [x0, #EN_HEALTH]
    fadd s1, s1, s0
    fminnm s1, s1, s2
    str s1, [x0, #EN_HEALTH]
    ret
.endif
.ifndef REAL_VITALS
FN _vit_effect
    mov w0, #-1
    ret
FN _vit_attr
    movi d0, #0
    ret
.endif
.data
.globl _stub_shot               ; last _proj_shoot or _proj_hurl: u32 calls, u32 type, f32 speed, f32 spread, f64[3] way, EN*
.p2align 3
_stub_shot: .space 48
.text
.ifndef REAL_PROJ
; _proj_new(LVL*, w1 type, w2 owner, d0-d2) -> EN*
FN _proj_new
    ADR x9, _stub_owner
    str w2, [x9]
    b _ent_spawn
FN _proj_set_item
    ret
FN _proj_atan2
    b _atan2
FN _proj_hurl
    movi d3, #0
    movi d4, #0
FN _proj_shoot
    ADR x9, _stub_shot
    ldr w10, [x9]
    add w10, w10, #1
    ldr w11, [x0, #EN_TYPE]
    stp w10, w11, [x9]
    stp s3, s4, [x9, #8]
    stp d0, d1, [x9, #16]
    str d2, [x9, #32]
    str x0, [x9, #40]
    ret
.endif

.ifndef REAL_EXPLODE
FN _explode_as
    ADR x9, _stub_blast
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    str s3, [x9, #8]
    stp d0, d1, [x9, #16]
    str d2, [x9, #32]
    mov w0, #0
    ret
.endif

.ifndef REAL_ITEM
FN _item_comp_release
    ret
; _item_set(SK*, w1 id, w2 count)
FN _item_set
    stp xzr, xzr, [x0]
    stp w1, w2, [x0]
    ret
FN _item_clear
    stp xzr, xzr, [x0]
    ret
FN _item_comp_set
    ret
.endif

.ifndef REAL_AI
.zerofill __DATA,__bss,_ai_player,PV_SIZE,4
.globl _ai_player
.data
.p2align 3
.globl _ai_world
_ai_world: .long AWF_BRIGHT | AWF_GRIEF, 63, 0, 0
    .space AW_SIZE - 16
.text
; _ai_new(EN*, SP*) -> AI*: attributes from the entity type
FN _ai_new
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    mov w0, #1
    mov w1, #AI_SIZE
    bl _calloc
    str x0, [x19, #EN_AI]
    str x19, [x0, #AI_EN]
    str x20, [x0, #AI_SPEC]
    ldr w9, [x20, #SP_FLAGS]
    str w9, [x0, #AI_NAVF]
    mov x20, x0
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [x19, #EN_TYPE]
    lsl w9, w9, #6
    add x9, x0, x9
    ldr s0, [x9, #ET_SPEED]
    fcvt d0, s0
    str d0, [x20, #AI_SPEEDATTR]
    ldr s0, [x9, #ET_FOLLOW]
    fcvt d0, s0
    str d0, [x20, #AI_FOLLOW]
    ldr s0, [x9, #ET_EYE]
    str s0, [x20, #AI_EYE]
    ldr x9, [x20, #AI_SPEC]
    ldr x9, [x9, #SP_INIT]
    cbz x9, 1f
    mov x0, x19
    mov x1, x20
    blr x9
1:  mov x0, x20
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
FN _ai_init
    mov w0, #0
    ret
FN _ai_free
    ldr x9, [x0, #EN_AI]
    str xzr, [x0, #EN_AI]
    mov x0, x9
    b _free
; _ai_types(TL*, names)
FN _ai_types
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov w21, #0
1:  ldr x0, [x20], #8
    cbz x0, 2f
    bl _ent_find
    tbnz w0, #31, 1b
    add w21, w21, #1
    str w0, [x19, w21, uxtw #2]
    b 1b
2:  str w21, [x19]
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
FN _ai_who
    ldr x0, [x0]
    ret
FN _ai_remember
    str x1, [x0]
    ret
FN _ai_set_target
    str x1, [x0, #EN_TARGET]
    ret
; _ai_info(who, TI*): the player from _ai_player, an entity from its record
FN _ai_info
    cbz x0, 9f
    cmp x0, #1
    b.ne 1f
    ADR x9, _ai_player
    ldr w10, [x9]
    str w10, [x1, #TI_FLAGS]
    ldr w10, [x9, #PV_YAW]
    str w10, [x1, #TI_YAW]
    add x9, x9, #PV_POS
    mov w10, #10                    ; position, box, eye height
2:  ldr x11, [x9], #8
    str x11, [x1], #8
    subs w10, w10, #1
    b.ne 2b
    mov w0, #1
    ret
1:  ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS + 16]
    stp d0, d1, [x1]
    str d2, [x1, #16]
    ldp s3, s4, [x0, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    fsub d5, d0, d3
    fsub d6, d2, d3
    stp d5, d1, [x1, #TI_BOX]
    fadd d0, d0, d3
    stp d6, d0, [x1, #TI_BOX + 16]
    fadd d1, d1, d4
    fadd d2, d2, d3
    stp d1, d2, [x1, #TI_BOX + 32]
    ldr w9, [x0, #EN_HEADYAW]
    str w9, [x1, #TI_YAW]
    ldr w9, [x0, #EN_FLAGS]
    and w9, w9, #1
    str w9, [x1, #TI_FLAGS]
    mov w0, #1
    ret
9:  mov w0, #0
    ret
FN _ai_sees
    ADR x9, _stub_see
    ldr w0, [x9]
    ret
FN _ai_sky
    ADR x9, _stub_sky
    ldr w0, [x9]
    ret
; lightmap brightness of the brighter of both lights (screen_effects.rs lightmap_brightness, ambient 0)
FN _ai_brightness
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _lvl_light
    lsr w9, w0, #4
    and w0, w0, #15
    cmp w0, w9
    csel w0, w0, w9, gt
    scvtf s0, w0
    fmov s1, #15.0
    fdiv s0, s0, s1
    fmov s1, #3.0
    fmul s1, s1, s0
    fmov s2, #4.0
    fsub s1, s2, s1
    fdiv s0, s0, s1
    ldp x29, x30, [sp], #16
    ret
FN _ai_in_reach
    mov w0, #1
    ret
; nothing between two points, or whatever _stub_see says
FN _ai_clear
    ARGV x1
    ARGV x2
    mov w9, w3
    ARG x9
    ADR x9, _stub_see
    ldr w0, [x9]
    ret
FN _ai_look_at
    ret
FN _ai_look_speed
    ldr x9, [x0, #EN_AI]
    stp d0, d1, [x9, #AI_LW]
    str d2, [x9, #AI_LW + 16]
    str s3, [x9, #AI_LYSPD]
    str s4, [x9, #AI_LXMAX]
    mov w10, #2
    str w10, [x9, #AI_LCOOL]
    ret
FN _ai_stroll_now
    ret
FN _ai_want
    ldr x9, [x0, #EN_AI]
    stp d0, d1, [x9, #AI_MW]
    str d2, [x9, #AI_MW + 16]
    str d3, [x9, #AI_MSPD]
    mov w10, #MOP_MOVE
    str w10, [x9, #AI_MOP]
    ret
FN _ai_jump
    ldr x9, [x0, #EN_AI]
    ldr w10, [x9, #AI_FLAGS]
    orr w10, w10, #AIF_JUMP
    str w10, [x9, #AI_FLAGS]
    ret
; turns the body at once, whatever the limits
FN _ai_turn_to
    ret
FN _nav_stop
    ADR x9, _stub_goal
    ldr w10, [x9, #28]
    add w10, w10, #1
    str w10, [x9, #28]
    ret
; keeps the goal; a path that is only there or not
FN _nav_create
    mov w9, w4
    ARG x9
    ADR x9, _stub_goal
    stp w1, w2, [x9]
    ldr w10, [x9, #12]
    add w10, w10, #1
    stp w3, w10, [x9, #8]
    ADR x9, _stub_path
    ldr w10, [x9]
    mov x0, #0
    cbz w10, 1f
    cmp w10, #3
    b.ne 2f
    ADR x9, _stub_goal
    ldr w9, [x9, #12]
    tbz w9, #0, 1f
2:  ADR x0, Lpath
    mov w9, #1
    str w9, [x0, #PH_HAS]
    cmp w10, #1
    cset w9, eq
    str w9, [x0, #PH_REACHED]
1:  ret
.zerofill __DATA,__bss,Lpath,64,3
FN _nav_start                      ; under way until a test says otherwise
    fmov x9, d0
    ARG x9
    ADR x9, _stub_idle
    str wzr, [x9]
    ADR x9, _stub_goal
    str d0, [x9, #16]
    ldr w10, [x9, #24]
    add w10, w10, #1
    str w10, [x9, #24]
    mov w0, #1
    ret
FN _ai_can_target
    ADR x9, _stub_see
    ldr w0, [x9]
    ret
; a place next to the mob: nextInt(2 w1 + 1) - w1 on x, then on z, of its own random. Nowhere when both are 0.
FN _ai_rand_away
    ARGV x3
    mov x3, x4
FN _ai_rand_land
    mov w9, w2
    ARG x9
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov w20, w1
    mov x21, x3
    add x0, x19, #EN_RNG
    lsl w1, w20, #1
    add w1, w1, #1
    bl _lr_bound
    sub w22, w0, w20
    add x0, x19, #EN_RNG
    lsl w1, w20, #1
    add w1, w1, #1
    bl _lr_bound
    sub w9, w0, w20
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    scvtf d3, w22
    scvtf d4, w9
    fadd d0, d0, d3
    fadd d2, d2, d4
    stp d0, d1, [x21]
    str d2, [x21, #16]
    orr w9, w9, w22
    cmp w9, #0
    cset w0, ne
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; keeps the last mob and the calls: u32 calls, pad, EN*
FN _nav_visits
    ADR x9, _stub_visits
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    str x0, [x9, #8]
    ret
; keeps its last speed in _stub_walk: f64 speed, u32 calls
FN _nav_move_who
    ADR x9, _stub_walk
    str d0, [x9]
    ldr w10, [x9, #8]
    add w10, w10, #1
    str w10, [x9, #8]
    mov w0, #1
    ret
FN _ai_target
    ldr x0, [x0, #EN_TARGET]
    ret
FN _nav_done
    ADR x9, _stub_idle
    ldr w0, [x9]
    ret
FN _nav_move_to
    mov w0, #1
    ret
; nowhere, or with _stub_path 3 a block past the target on x and z
FN _ai_rand_towards
    mov w9, w1
    ARG x9
    mov w9, w2
    ARG x9
    ARGV x3
    fmov x9, d0
    ARG x9
    ADR x9, _stub_path
    ldr w9, [x9]
    mov w0, #0
    cmp w9, #3
    b.ne 1f
    ldp d0, d1, [x3]
    ldr d2, [x3, #16]
    fmov d3, #1.0
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x4]
    str d2, [x4, #16]
    mov w0, #1
1:  ret
FN _ai_set_speed
    str s0, [x0, #EN_SPEED]
    ret
.macro NOGOAL names:vararg
    .irp n, \names
    .globl _gl_\n
_gl_\n: .quad Lyes, Lyes, Lyes, Lyes, Lyes, 0, 0, 0
    .endr
.endm
Lyes:
    mov w0, #1
    ret
; a level without blocks in the way, and bullets that go nowhere: test/t_shulker.s has better ones
.weak_definition _ent_boxes
.weak_definition _proj_bullet
.globl _ent_boxes, _proj_bullet
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    nop
_ent_boxes:
    mov w0, #0
_proj_bullet:
    ret
.section __DATA,__const
.p2align 3
    NOGOAL avoid, bow_or_melee, break_door, flee_sun, float, hurt_by, leap, look_around, look_player
    NOGOAL melee, move_block, nearest, open_door, ranged, restrict_sun, stroll, walk_block
.text
.endif

; _stub_near(EN*): what spawn.s's checkDespawn does for one within 32 blocks of the player, before the tick: not idle.
; Keeps every register but x9, x10 and d4 to d7
FN _stub_near
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    tbz w10, #8, 1f                 ; TIF_PRESENT
    ldp d4, d5, [x9, #PV_POS]
    ldr d6, [x9, #PV_POS + 16]
    ldr d7, [x0, #EN_POS]
    fsub d4, d4, d7
    ldr d7, [x0, #EN_POS + 8]
    fsub d5, d5, d7
    ldr d7, [x0, #EN_POS + 16]
    fsub d6, d6, d7
    fmul d4, d4, d4
    fmadd d4, d5, d5, d4
    fmadd d4, d6, d6, d4
    mov w9, #1024
    scvtf d5, w9
    fcmp d4, d5
    b.pl 1f
    str wzr, [x0, #EN_NOACTION]
1:  ret
