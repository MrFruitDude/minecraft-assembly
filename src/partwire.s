; The particles in the running game: what main.s calls once at start, once a tick and once a frame, and what the
; other modules' hooks lead to. src/particle.s makes, moves and draws them and knows nothing of the game.
; Sources: horizon-client/src/game/interface/client_ambient.rs (sprint dust, swirls), interface/render_tick.rs
; (animate context), mobs/living.rs (landing dust), items/consume.rs. Main thread.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set MAXPQ, 32768                   ; as many as can live
.set PQ_SIZE, 64                    ; particle.s
.set PA_BIOME, 8                    ; PA, particle.s
.set PA_DARKEN, 24
.set PA_FLAGS, 28
.set PA_MARKER, 32
.set T_MAX, 129
.set MAXSW, 16
.set EI_VISIBLE, 2

.zerofill __DATA,__bss,pw_quads,8,3         ; PQ[MAXPQ]
.zerofill __DATA,__bss,pw_gonenext,8,3      ; the listener before us
; the player of the last tick
.zerofill __DATA,__bss,pw_pl,8,3
.zerofill __DATA,__bss,pw_flags,4,2         ; the player's PF_* a tick ago
.zerofill __DATA,__bss,pw_fall,4,2          ; f32 how far they had fallen
.zerofill __DATA,__bss,pw_eat,16,3          ; i32 ticks left a tick ago, i32 of how many, u32 item
.zerofill __DATA,__bss,pw_rng,LR_SIZE,3     ; the player's own random
.comm _awater_pt_fn,8,3              ; animal_water.s: its glow squids' sparks and ink
.zerofill __DATA,__bss,pw_ids,80,2          ; crit, enchanted_hit, barrier, light, explosion, explosion_emitter,
                                            ; block entity type campfire
.zerofill __DATA,__bss,pw_sw,MAXSW*8,3
.zerofill __DATA,__bss,pw_plains,16,2       ; grass, foliage, water of the plains
.section __DATA,__data
.p2align 3
pw_pa: .quad pw_rains, pw_biome, 0
    .long 0, 0, 0, 0

.macro FS r, bits
    MOV32 w16, \bits
    fmov \r, w16
.endm
.macro FD r, bits
    MOV64 x16, \bits
    fmov \r, x16
.endm
; blkgame's side calls these when they are set; the first module that names them makes room
.comm _blk_note_fn,8,3              ; fn(w0 x, w1 y, w2 z, w3 note)
.comm _blk_ore_fn,8,3               ; fn(LVL *, w1 x, w2 y, w3 z)
.macro SETFN var, fn
    adrp x9, \var@PAGE
    add x9, x9, \var@PAGEOFF
    adrp x10, \fn@PAGE
    add x10, x10, \fn@PAGEOFF
    str x10, [x9]
.endm
.text
.p2align 2

    .long 0                         ; the linker takes the first label of a section as a strong one, weak or not
; Where biomecol.s is not in the build: the colours of the plains
.globl _bc_tint
.weak_definition _bc_tint
_bc_tint:
    sub w9, w3, #1
    cmp w9, #2
    b.hi 1f
    ADR x10, pw_plains
    ldr w0, [x10, w9, uxtw #2]
    ret
1:  mov w0, w3
    b _model_tint_rgb

; Where weather.s is not in the build: no weather to see, and dry
; In a section of their own: in this one the calls below would be bound to them at once, and the real
; ones never reached (as in entity.s)
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _wx_reload, _wx_tick, _wx_quads, _wx_leave, _wx_rain_at
.weak_definition _wx_reload
.weak_definition _wx_tick
.weak_definition _wx_quads
.weak_definition _wx_leave
.weak_definition _wx_rain_at
_wx_reload:
    ret
_wx_tick:
    ret
_wx_quads:
    ret
_wx_leave:
    ret
_wx_rain_at:
    mov w0, #0
    ret
.text
.p2align 2

; name -> its id in minecraft:particle_type as T_*, or -1
pw_type:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    CSTR x0, "minecraft:particle_type"
    bl _reg_find
    bl _pt_type
    ldp x29, x30, [sp], #16
    ret

; pw_water(w0 WPT_*: 0 glow, 1 glow squid's ink, 4 dolphin, d0-d2 position, d3-d5 velocity): in _awater_pt_fn
pw_water:
    ADR x9, pw_ids+40
    cmp w0, #4
    ccmp w0, #1, #0, ne
    b.hi 1f
    ldr w0, [x9, w0, uxtw #2]
    mov x1, #0
    tbnz w0, #31, 1f
    b _pt_add
1:  ret

; _pw_reload(): the pictures and lists again, for another resource pack. Main thread, between two frames, after
; _model_init. What lived is gone.
FN _pw_reload
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _pt_init
    add x0, sp, #16
    add x1, sp, #20
    bl _pt_atlas
    cbz x0, 1f
    ldp w1, w2, [sp, #16]
    bl _gfx_set_parts
1:  bl _wx_reload
    ldp x29, x30, [sp], #32
    ret

; _pw_init(): after _gfx_init, _cl_init, _passive_init and what sets _ent_gone_fn
FN _pw_init
    ENTER
    bl _pw_reload
    MOV32 x0, MAXPQ*PQ_SIZE
    bl _rt_alloc
    ADR x9, pw_quads
    str x0, [x9]
    adrp x0, _se_play@PAGE
    add x0, x0, _se_play@PAGEOFF
    bl _pt_set_sound
    adrp x0, pw_body@PAGE
    add x0, x0, pw_body@PAGEOFF
    bl _pt_set_body
    SETFN _se_particles_fn, _pt_level_event
    SETFN _passive_event_fn, _pw_event
    SETFN _blk_note_fn, _pt_note
    SETFN _blk_ore_fn, pw_ore
    SETFN _awater_pt_fn, pw_water
    ADR x9, _ent_gone_fn
    ldr x10, [x9]
    ADR x11, pw_gonenext
    str x10, [x11]
    SETFN _ent_gone_fn, pw_gone
    ADR x9, _xpl_cb                 ; explosions of this game: alive.s has made the table
    ldr x9, [x9]
    cbz x9, 2f
    adrp x10, pw_boom@PAGE
    add x10, x10, pw_boom@PAGEOFF
    str x10, [x9, #88]              ; XC_FX
2:  ADR x19, pw_ids
    CSTR x0, "minecraft:crit"
    bl pw_type
    str w0, [x19]
    CSTR x0, "minecraft:enchanted_hit"
    bl pw_type
    str w0, [x19, #4]
    CSTR x0, "minecraft:barrier"
    bl _blk_find
    str w0, [x19, #8]
    CSTR x0, "minecraft:light"
    bl _blk_find
    str w0, [x19, #12]
    CSTR x0, "minecraft:explosion"
    bl pw_type
    str w0, [x19, #16]
    CSTR x0, "minecraft:explosion_emitter"
    bl pw_type
    str w0, [x19, #20]
    CSTR x0, "minecraft:gust_emitter_small"
    bl pw_type
    str w0, [x19, #28]
    CSTR x0, "minecraft:gust_emitter_large"
    bl pw_type
    str w0, [x19, #32]
    CSTR x0, "minecraft:glow"
    bl pw_type
    str w0, [x19, #40]
    CSTR x0, "minecraft:glow_squid_ink"
    bl pw_type
    str w0, [x19, #44]
    CSTR x0, "minecraft:dolphin"
    bl pw_type
    str w0, [x19, #56]
.irp n, iron_golem, rabbit
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:\n"
    bl _reg_find
    str w0, [x19, #48]
    add x19, x19, #4
.endr
    ADR x19, pw_ids
.irp n, breeze, eye_of_ender, witch, llama_spit
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:\n"
    bl _reg_find
    str w0, [x19, #60]
    add x19, x19, #4
.endr
    ADR x19, pw_ids
    CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:campfire"
    bl _reg_find
    str w0, [x19, #24]
    CSTR x0, "minecraft:plains"
    bl _biome_find
    tbnz w0, #31, 3f
    mov w20, w0
    mov w0, #SEC_BIOMES
    mov x1, #0
    bl _pack_sec
    cbz x0, 3f
    mov w9, #BI_SIZE
    umaddl x9, w20, w9, x0
    ldp w10, w11, [x9, #BI_GRASS]
    ldr w12, [x9, #BI_WATER]
    ADR x9, pw_plains
    stp w10, w11, [x9]
    str w12, [x9, #8]
3:  ADR x0, pw_rng
    MOV32 x1, 0x706c6179
    bl _lr_seed
    LEAVE

; _pw_leave(): another world, or none
FN _pw_leave
    ADR x9, pw_flags
    str wzr, [x9]
    ADR x9, pw_fall
    str wzr, [x9]
    ADR x9, pw_eat
    str xzr, [x9]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _wx_leave
    ldp x29, x30, [sp], #16
    b _pt_clear

pw_body:                            ; of _pt_set_body
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _ent_by_id
    cbz x0, 1f
    ldr x1, [sp, #16]
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp s3, s4, [x0, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    stp d0, d1, [x1]
    stp d2, d3, [x1, #16]
    str d4, [x1, #32]
    mov w0, #1
1:  ldp x29, x30, [sp], #32
    ret

; _pw_event(EN *, w1 event): an entity event, of this game (_passive_event_fn) or of a server
FN _pw_event
    mov x2, #0                      ; in our own world the engine's, so that the witch's own stays as it was
    cmp w1, #15
    b.eq pw_witch
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp s3, s4, [x0, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    ldr w0, [x0, #EN_TYPE]
    b _pt_entity_event
; _pw_on_event(ctx, const u64 *fields, w2): play.s's packet ENTITY_EVENT
FN _pw_on_event
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x1, #8]
    str w9, [sp, #16]
    ldr w0, [x1]
    bl _play_ent
    cbz x0, 1f
    ldrsb w1, [sp, #16]
    add x2, x0, #EN_RNG             ; a server's witch throws its sparks with its own random
    cmp w1, #15
    b.eq 3f
    bl _pw_event
1:  ldp x29, x30, [sp], #32
    ret
3:  bl pw_witch
    b 1b
; pw_witch(EN *, x2 LR *or NULL): entity event 15
pw_witch:
    ldr w9, [x0, #EN_TYPE]
    ADR x10, pw_ids
    ldr w10, [x10, #68]
    cmp w9, w10
    b.ne 1f
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr s3, [x0, #EN_HEIGHT]
    fcvt d3, s3
    mov x0, x2
    b _pt_witch
1:  ret
; _pw_spawned(EN *): it has just come into the world, with its velocity: a llama's spit
FN _pw_spawned
    ldr w9, [x0, #EN_TYPE]
    ADR x10, pw_ids
    ldr w10, [x10, #72]
    cmp w9, w10
    b.ne 1f
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp d3, d4, [x0, #EN_VEL]
    ldr d5, [x0, #EN_VEL+16]
    b _pt_spit
1:  ret

; pw_gone(EN *): it leaves the world. A dead one in a cloud
pw_gone:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w9, [x0, #EN_DEATHTIME]
    cmp w9, #20
    b.lt 1f
    mov w1, #60
    bl _pw_event
1:  ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ADR x9, pw_gonenext
    ldr x9, [x9]
    cbz x9, 2f
    br x9
2:  ret

; pw_boom(ctx, w1 bits: 1 a small burst, 2 a wind charge's, 4 what follows is given; w2 blocks it took, d0-d2, s3 its
; radius): an explosion of this game
pw_boom:
    ADR x9, pw_ids
    ldp w10, w11, [x9, #16]         ; explosion, explosion_emitter
    ldp w12, w13, [x9, #28]         ; gust_emitter_small, gust_emitter_large
    tst w1, #2
    csel w10, w10, w12, eq
    csel w11, w11, w13, eq
    tst w1, #1
    csel w0, w10, w11, ne
    tbz w1, #2, 1f
    mov x3, #0                      ; vanilla's two kinds of debris, a wind charge has none
    mov w4, #2
    tst w1, #2
    csel x3, x3, x9, eq
    csel w4, w4, wzr, eq
    mov x1, #0
    b _pt_explosion
1:  mov x1, #0
    fmov d3, #1.0
    movi d4, #0
    movi d5, #0
    b _pt_add

; pw_ore(LVL *, w1 x, w2 y, w3 z): the player touches or steps on redstone ore
pw_ore:
    mov x4, #0
    b _pt_ore

; _pw_hit(EN *victim, w1 bits of _combat_last): the player hit it
FN _pw_hit
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x21, pw_ids
    tbz w20, #0, 1f
    ldr w0, [x21]
    bl 5f
1:  tbz w20, #1, 2f
    ldr w0, [x21, #4]
    bl 5f
2:  tbz w20, #2, 9f
    ADR x9, pw_pl
    ldr x9, [x9]
    cbz x9, 9f
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    PLHEIGHT s3, x9
    fcvt d3, s3
    ldr s4, [x9, #PL_YAW]
    bl _pt_sweep
9:  LEAVE
5:  mov x1, #0
    ldr w2, [x19, #EN_ID]
    mov w3, #3
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    b _pt_tracking

; the biome of a block: PA_BIOME(LVL *, x, y, z) -> its id or -1
pw_biome:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    asr w0, w1, #4
    asr w1, w3, #4
    bl _world_get_chunk
    cbz x0, 1f
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    and w1, w1, #15
    and w3, w3, #15
    bl _save_biome
    b 2f
1:  mov w0, #-1
2:  ldp x29, x30, [sp], #32
    ret
; does it rain on a block: PA_RAIN(x, y, z)
pw_rains:
    mov w3, w2
    mov w2, w1
    mov w1, w0
    ADR x0, _lvl_main
    b _wx_rain_at

; _pw_tick(PL *, const HT *of the block being mined or NULL): at the end of a tick in a world
FN _pw_tick
    ENTER 64
    mov x19, x0
    mov x20, x1
    ADR x9, pw_pl
    str x0, [x9]
    ADR x21, _lvl_main
    CSTR x0, "particles"
    bl _cl_opt_i
    bl _pt_level
    ; the eye, and the feet for the clouds
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldr s3, [x19, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    bl _ov_scoped                   ; particle.s near_scope
    cmp w0, #0
    mov x0, sp
    csel x1, x0, xzr, ne
    add x2, x19, #PL_POS
    ldr d0, [x19, #PL_VEL+8]
    bl _pt_view
    ; the crumb of mining
    cbz x20, 1f
    mov x0, x21
    ldp w1, w2, [x20, #HT_X]
    ldr w3, [x20, #HT_Z]
    bl _lvl_get
    ldp w1, w2, [x20, #HT_X]
    ldp w3, w4, [x20, #HT_Z]
    bl _pt_crack
1:  ldr w22, [x19, #PL_FLAGS]
    ADR x9, pw_flags
    ldr w23, [x9]
    str w22, [x9]
    ADR x9, _sv_dead
    ldr w24, [x9]
    mov w20, #3                     ; breezes, then thrown eyes
    bl Lothers
    mov w20, #4
    bl Lothers
    cbnz w24, 4f
    bl Lrun
4:  mov w20, #0                     ; the others that run: iron golems, then the rest
    bl Lothers
    mov w20, #1
    bl Lothers
    cbnz w24, 5f
    bl Lfell
    bl Ldive
    bl Lchew
    bl Lswirl
5:  mov w20, #2                     ; and what swirls about them
    bl Lothers
    ; the blocks around
    ADR x20, pw_pa
    mov x0, x21
    bl _al_darken
    str w0, [x20, #PA_DARKEN]
    mov w9, #0
    ldr w10, [x21, #LVL_DIM]
    cbnz w10, 6f
    ldr s0, [x21, #LVL_THUNDER]
    FS s1, 0x3f666666               ; 0.9
    fcmp s0, s1
    cset w9, gt
    ldr x10, [x21, #LVL_DAYTIME]
    mov x11, #24000
    sdiv x12, x10, x11
    msub x10, x12, x11, x10
    cmp x10, #0
    add x11, x10, x11
    csel x10, x11, x10, lt
    mov w11, #12600                 ; timeline day: fireflies and creakings
    sub x10, x10, x11
    mov w11, #10801
    cmp x10, x11
    mov w10, #12
    csel w10, w10, wzr, lo
    orr w9, w9, w10
6:  str w9, [x20, #PA_FLAGS]
    str wzr, [x20, #PA_MARKER]
    ldr w9, [x19, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.ne 7f
    ldr w9, [x19, #PL_SLOT]
    ADR x10, _sv_inv
    add x10, x10, x9, lsl #5
    ldp w9, w11, [x10]              ; SK_ITEM, SK_COUNT
    cbz w9, 7f
    mov w0, w9
    bl _item_rec
    cbz x0, 7f
    ldrh w9, [x0, #IT_BLOCK]        ; block + 1
    ADR x10, pw_ids
    ldp w11, w12, [x10, #8]
    sub w10, w9, #1
    cmp w10, w11
    ccmp w10, w12, #4, ne
    csel w9, w9, wzr, eq
    str w9, [x20, #PA_MARKER]
7:  ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x21
    mov x4, x20
    bl _pt_animate
    mov x0, x21
    mov x1, sp
    bl _wx_tick
    bl pw_camps
    mov x0, x21
    bl _pt_tick
    LEAVE

; What follows runs in _pw_tick's registers: x19 PL, x21 LVL, w22 flags now, w23 flags a tick ago
Lrun:
    tbz w22, #2, 9f                 ; PF_SPRINT
    mov w9, #PF_FLY | PF_SNEAK | PF_INWATER | PF_INLAVA
    tst w22, w9
    b.ne 9f
    mov x0, x21
    mov x1, #0
    ADR x2, pw_rng
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    FD d3, 0x3fe3333340000000       ; 0.6f
    ldr d4, [x19, #PL_VEL]
    ldr d5, [x19, #PL_VEL+16]
    b _pt_sprint
9:  ret

Lothers:                            ; w20: which of the five
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x21
    adrp x1, pw_other@PAGE
    add x1, x1, pw_other@PAGEOFF
    mov x2, x20
    bl _ent_each
    ldp x29, x30, [sp], #16
    ret

; pw_other(EN*, x1 0 dust behind an iron golem that walks, 1 behind the others that sprint, 2 the swirls of effects,
; 3 the crumbs of breezes, 4 the trails of thrown eyes): client_ambient.rs sprint_dust, effect_swirls and
; end.eye_particles, breezes.rs tick_breeze_effects
.set E_NEFF, 780                    ; as in entity.s: u32, and EI[]
.set E_EFF, 800
.set M_POSE, 280                    ; hostile.s HD_A: 4 = it slides, 3 = a long jump
.set M_JUMPED, 304                  ; hostile.s HD_FUSE: EN_AGE + 1 at the start of that jump, 0 before it is noted
.set M_EYESET, EN_EXTRA + 32        ; itemuse.s EY_SET: thrown, with somewhere to go
pw_other:
    cmp w1, #3
    b.eq Lbreeze
    b.hi Leye
    cmp w1, #1
    b.hi Lotherswirl
    ldr w9, [x0, #EN_TYPE]
    ADR x10, pw_ids
    ldp w11, w12, [x10, #48]
    b.eq 2f
    cmp w9, w11                     ; IronGolem.canSpawnSprintParticle
    b.ne 9f
    ENTER
    mov x19, x0
    ldp d0, d1, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    ldr d2, [x19, #EN_PREV]
    ldr d3, [x19, #EN_PREV+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    FS s1, 0x348637be               ; 2.5000003e-7f
    fcvt d1, s1
    fcmp d0, d1
    b.le 8f
    add x0, x19, #EN_RNG
    mov w1, #5
    bl _lr_bound
    cbnz w0, 8f
    b 4f
2:  cmp w9, w11
    ccmp w9, w12, #4, ne
    b.eq 9f
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #(EF2_SPRINT | EF2_SNEAK | EF2_ALIVE)
    and w9, w9, w10
    mov w10, #(EF2_SPRINT | EF2_ALIVE)
    cmp w9, w10
    b.ne 9f
    ENTER
    mov x19, x0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    STATEREC 9, 0, 10
    ldrb w9, [x9, #ST_FLUID]
    cbnz w9, 8f
4:  ldr x0, [x19, #EN_LEVEL]
    mov x1, #0
    add x2, x19, #EN_RNG
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr d4, [x19, #EN_PREV]
    ldr d5, [x19, #EN_PREV+16]
    fsub d4, d0, d4
    fsub d5, d2, d5
    ldr s3, [x19, #EN_WIDTH]
    fcvt d3, s3
    bl _pt_sprint
8:  LEAVE
9:  ret
Leye:
    ldr w9, [x0, #EN_TYPE]
    ADR x10, pw_ids
    ldr w10, [x10, #64]
    cmp w9, w10
    b.ne 9b
    ldr w9, [x0, #M_EYESET]
    cbz w9, 9b
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp d3, d4, [x0, #EN_PREV]
    ldr d5, [x0, #EN_PREV+16]
    ldr x0, [x0, #EN_LEVEL]
    b _pt_eye
Lbreeze:
    ldr w9, [x0, #EN_TYPE]
    ADR x10, pw_ids
    ldr w10, [x10, #60]
    cmp w9, w10
    b.ne 9b
    ldr w10, [x0, #EN_FLAGS]
    tbz w10, #0, 9b                 ; EF2_ALIVE
    ENTER 16
    mov x19, x0
    ADR x9, pw_pl
    ldr x9, [x9]
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    fsub d0, d8, d0
    fsub d1, d9, d1
    fsub d2, d10, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    FD d1, 0x4090000000000000       ; 32 * 32
    fcmp d0, d1
    b.hi 8f
    ldr w9, [x19, #M_POSE]
    cmp w9, #3
    b.eq 1f
    cmp w9, #4
    cset w20, eq
    ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbnz w0, 8f                     ; not while it rides
    b 2f
1:  mov w20, #2
    ldr w9, [x19, #M_JUMPED]
    cbz w9, 2f
    ldr w10, [x19, #EN_AGE]
    sub w9, w10, w9
    cmp w9, #3
    b.gt 8f                         ; the first five ticks of a jump
2:  mov x0, x19
    FS s0, 0x3727c5ac               ; 1.0e-5f
    mov x1, sp
    bl _ent_on_pos
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    mov w2, w20
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    bl _pt_breeze
8:  LEAVE
Lotherswirl:
    ldr w9, [x0, #E_NEFF]
    cbz w9, 9b
    ldr w10, [x0, #EN_FLAGS]
    tbz w10, #0, 9b                 ; EF2_ALIVE
    ENTER
    mov x19, x0
    mov w21, w9
    add x20, x0, #E_EFF
    ADR x22, pw_sw
    mov w23, #0
1:  ldr w9, [x20, #EI_FLAGS]
    tbz w9, #1, 2f                  ; hidden
    and w2, w9, #1
    add x0, x22, w23, uxtw #3
    ldr w1, [x20, #EI_ID]
    bl _pt_sw_effect
    add w23, w23, #1
2:  add x20, x20, #EI_SIZE
    subs w21, w21, #1
    b.ne 1b
    cbz w23, 9f
    mov x0, x22
    mov w1, w23
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INVISIBLE
    mov w2, #2
    csel w2, w2, wzr, ne            ; never ambient as a whole
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    bl _pt_swirl
9:  LEAVE

Lfell:                              ; LivingEntity.checkFallDamage: dust by the power of the fall
    ADR x9, pw_fall
    ldr s8, [x9]
    ldr s0, [x19, #PL_FALL]
    str s0, [x9]
    tbz w22, #0, 9f                 ; PF_GROUND
    fcmp s0, #0.0
    b.gt 9f
    fcvt d8, s8
    ldr d0, [x19, #PL_PREV+8]       ; and the last step of it
    ldr d1, [x19, #PL_POS+8]
    fsub d0, d0, d1
    movi d1, #0
    fmaxnm d0, d0, d1
    fcmp d8, #0.0
    b.le 9f
    fadd d8, d8, d0
    FD d0, 0x3eb0c6f7a0b5ed8d       ; 1e-6
    fadd d0, d8, d0
    fmov d1, #3.0
    fsub d0, d0, d1
    fcvtms w9, d0
    cmp w9, #0
    b.le 9f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    scvtf d0, w9
    fmov d1, #15.0
    fdiv d0, d0, d1
    FD d1, 0x3fc99999a0000000       ; 0.2f
    fadd d0, d1, d0
    fmov d1, #2.5
    fminnm d0, d0, d1
    mov w9, #150
    scvtf d1, w9
    fmul d0, d1, d0
    fcvtzs w20, d0
    mov x0, x21
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    FD d3, 0x3fc99999a0000000
    fsub d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl _lvl_get
    cbz w0, 8f
    mov w1, w20
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    FD d3, 0x3fc3333340000000       ; 0.15f
    bl _pt_land
8:  ldp x29, x30, [sp], #16
9:  ret

Ldive:                              ; into the water
    bic w9, w22, w23
    tbz w9, #4, 9f                  ; PF_INWATER
    ADR x0, pw_rng
    add x1, x19, #PL_VEL
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    FS s3, 0x3f19999a               ; 0.6
    b _pt_splash
9:  ret

Lchew:                              ; Consumable.emitParticlesAndSounds: 5 crumbs a bite, 16 at the end
    ENTER 48
    ADR x19, _sv_vit
    ADR x20, pw_eat
    ldp w21, w22, [x20]
    ldr w23, [x19, #VT_USETICKS]
    str w23, [x20]
    mov x0, x19
    bl _vit_using
    mov w24, #16
    cmp w0, #1
    b.eq 1f
    cmp w21, #1                     ; the last bite: nothing is in use any more
    b.eq 3f
    b 9f
1:  cbnz w21, 2f
    str w23, [x20, #4]              ; it starts
    ldr w9, [x19, #VT_USEHAND]
    ADR x10, pw_pl
    ldr x10, [x10]
    ldr w10, [x10, #PL_SLOT]
    cmp w9, #0
    mov w11, #40
    csel w10, w11, w10, ne
    ADR x11, _sv_inv
    add x11, x11, x10, lsl #5
    ldr w0, [x11, #SK_ITEM]
    str w0, [x20, #8]
    bl _item_rec
    str wzr, [x20, #12]
    cbz x0, 9f
    ldrh w21, [x0, #IT_FOOD]
    cbz w21, 9f
    mov w0, #SEC_FOODS
    mov x1, #0
    bl _pack_sec
    mov w9, #FD_SIZE
    umaddl x9, w21, w9, x0
    ldrb w9, [x9, #24]              ; the animation, 2 = drink: without crumbs
    cmp w9, #2
    cset w9, ne
    str w9, [x20, #12]
    b 9f
2:  scvtf s0, w22                   ; as the sound: every 4 ticks once 21.875 % are over
    FS s1, 0x3e600000
    fmul s0, s0, s1
    fcvtzs w10, s0
    sub w9, w22, w21
    cmp w9, w10
    b.le 9f
    tst w21, #3
    b.ne 9f
    mov w24, #5
3:  ldr w9, [x20, #12]
    cbz w9, 9f
    ADR x10, pw_pl
    ldr x10, [x10]
    ldr w0, [x20, #8]
    mov x1, #0
    mov w2, w24
    ADR x3, pw_rng
    ldp d0, d1, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    ldr s3, [x10, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    ldp s3, s4, [x10, #PL_YAW]
    bl _pt_eat
9:  LEAVE

Lswirl:                             ; LivingEntity.tickEffects of the player
    ENTER
    ADR x20, _sv_vit
    ldr w21, [x20, #VT_NEFF]
    cbz w21, 9f
    add x20, x20, #VT_EFF
    ADR x22, pw_sw
    mov w23, #0
    mov w24, #1                     ; all of them ambient
1:  ldr w9, [x20, #EI_FLAGS]
    tbz w9, #1, 2f                  ; hidden
    and w2, w9, #1
    and w24, w24, w9
    add x0, x22, w23, uxtw #3
    ldr w1, [x20, #EI_ID]
    bl _pt_sw_effect
    add w23, w23, #1
2:  add x20, x20, #EI_SIZE
    sub w21, w21, #1
    cmp w23, #MAXSW
    ccmp w21, #0, #4, lo
    b.ne 1b
    cbz w23, 9f
    mov x0, x22
    mov w1, w23
    mov w2, w24
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    FD d3, 0x3fe3333340000000       ; 0.6f
    PLHEIGHT s4, x19
    fcvt d4, s4
    bl _pt_swirl
9:  LEAVE

; pw_camps(): the campfires of the chunks around, which smoke by their block entities (CampfireBlockEntity.particleTick)
.set CAMP_R, 10                     ; chunks: their smoke is to be seen from afar
pw_camps:
    ENTER
    ldr d0, [x19, #PL_POS]
    ldr d1, [x19, #PL_POS+16]
    fcvtms w22, d0
    fcvtms w23, d1
    asr w22, w22, #4
    asr w23, w23, #4
    mov w24, #-CAMP_R
1:  mov w25, #-CAMP_R
2:  add w0, w22, w25
    add w1, w23, w24
    bl _world_get_chunk
    cbz x0, 6f
    ldr x20, [x0, #CH_BE]
3:  cbz x20, 6f
    ldr w9, [x20, #BE_TYPE]
    ADR x10, pw_ids
    ldr w10, [x10, #24]
    cmp w9, w10
    b.ne 5f
    mov w4, #0
    ldr w9, [x20, #BE_NITEMS]       ; blockent.s keeps no food in them yet
    cmp w9, #4
    b.ne 4f
    add x10, x20, #BE_ITEMS+SK_COUNT
.irp k, 0, 1, 2, 3
    ldr w9, [x10, #32*\k]
    cmp w9, #0
    cset w9, gt
    orr w4, w4, w9, lsl #\k
.endr
4:  mov x0, x21
    ldp w1, w2, [x20, #BE_POS]
    ldr w3, [x20, #BE_POS+8]
    bl _pt_campfire
5:  ldr x20, [x20, #BE_NEXT]
    b 3b
6:  add w25, w25, #1
    cmp w25, #CAMP_R
    b.le 2b
    add w24, w24, #1
    cmp w24, #CAMP_R
    b.le 1b
    LEAVE

; _pw_quads(FP *, s0 partial tick, PL *in x1): the quads of a frame. After FP_VIEWPROJ and the camera are set.
FN _pw_quads
    ENTER
    mov x19, x0
    mov x20, x1
    fmov s8, s0
    bl _wx_quads
    mov x1, x20
    fmov s2, s8
    ldp s0, s1, [x1, #PL_YAW]
    ADR x0, pw_quads
    ldr x0, [x0]
    cbz x0, 9f
    str x0, [x19, #FP_PARTS]
    mov w1, #MAXPQ
    add x2, x19, #FP_CAMX
    add x3, x19, #FP_VIEWPROJ
    add x4, x19, #FP_PARTQUADS
    bl _pt_quads
9:  LEAVE
