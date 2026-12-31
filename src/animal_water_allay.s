; The allay: with an item in its hands it fetches the same item from the ground and brings it to its player, or to the note
; block it heard; it dances to jukeboxes, and a dancing one given an amethyst shard becomes two. Ported from
; reference/horizon crates/horizon-client/src/mobs/allay.rs and allay/interaction.rs, src/game/mobs/allays.rs,
; horizon-gameplay/src/allays.rs, mobs/drops.rs, entity_nbt.rs and horizon-client-render/src/sculk.rs (Data, Selector).
; What it holds is its main hand (EN_EQUIP), what it carries its pocket (EN_STACK, which entity.s frees with it).
.set AWATER_DEFS_ONLY, 1
.include "../animal_water.s"
.include "advance.inc"
.include "ge.inc"

.set AL_TTL, EN_EXTRA+8         ; i64 how long it still knows its player + 1, 0 = for ever
.set AL_DANCE, W_FTIMER         ; u32 ticks it has danced
.set AL_PICK, W_LOCKT           ; i32 ITEM_PICKUP_COOLDOWN_TICKS + 1, 0 = none
.set AL_LIKED, W_U              ; u64[2] uuid of its player, {0, 1} for one nobody noted: the one who plays
.set AL_DUP, W_U+16             ; i32 ticks until it can become two again
.set AL_NOTE, W_U+20            ; i32[3] the note block it likes
.set AL_NOTECD, W_U+32          ; i32
.set AL_BITS, W_U+36            ; u32 AB_*, and in bits 8 to 15 the LVL_DIM of the note block
.set AB_LIKED, 1
.set AB_NOTE, 2
.set AB_JUKE, 4
.set AL_HOLD, EN_DATA0+16       ; f32 0 to 5, and a tick ago
.set AL_SPIN, EN_DATA0+24       ; f32 0 to 15, and a tick ago
.set DF_DANCE, 16               ; bits of W_DFLAGS
.set DF_SPIN, 17
.set DF_PICKUP, 18              ; entsave.s: CanPickUpLoot
; from AI_USER on
.set AU_JUKE, 0                 ; i32[3] the jukebox it dances to
.set AU_TRAVEL, 12              ; i32 ticks until the note arrives
.set AU_WANT, 16                ; f64[3] the item it flies to
.set AU_WANTS, 40               ; u32 there is one
.set AU_RELOAD, 44              ; u32 a note was loaded on its way: its particle is to be made again
.set AU_CUR, 48                 ; f64[3], f32 distance, u32 1 = a note is on its way
.set AU_CAND, 80                ; the same, the best note of a tick so far
.set AU_CTICK, 112              ; i64 that tick
.set AN_DIST, 24
.set AN_HAS, 28

.set IE_THROWER, EN_EXTRA       ; itement.s
.set IE_BITS, EN_DATA0+4
.set VI_POS, 0                  ; sculk.s
.set VI_EV, 24
.set VI_SRC, 32
.set CX_FLAGS, 80
.set CF_SPEC, 1
.set CF_DAMP, 4
.set PLAYER_ID, 0x7fffffff
.set FORGET, 600                ; ticks it likes a note block it no longer hears
.set FARNOTE, 1024
.set AWAKE, 40                  ; ticks without an allay after which nobody tells us of events any more
.set NEARCAP, 256               ; things looked at
.set VX, 48                     ; an NV of nbt.s
.set NV_COUNT, 20
.set TAG_LIST, 9

.zerofill __DATA,__bss,Lx,64,3
.set X_DUPL, 0                  ; item tag duplicates_allays
.set X_PANIC, 4                 ; damage tag
.set X_ITEM, 8                  ; entity types
.set X_ALLAY, 12
.set X_NOTE, 16                 ; blocks
.set X_JUKE, 20
.set X_GIVEN, 24                ; sounds
.set X_TAKEN, 28
.set X_THROWN, 32
.set X_CHIME, 36
.set X_POP, 40
.set X_WITH, 44
.set X_WITHOUT, 48
.zerofill __DATA,__bss,Lnext,8,3    ; who was told of events before us
.zerofill __DATA,__bss,Lseen,8,3    ; i64 LVL_TIME of an allay's last tick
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
.macro USER x, e                ; x = its AI_USER
    ldr \x, [\e, #EN_AI]
    add \x, \x, #AI_USER
.endm

; without sculk.s and advance.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _ge_occluded, _ge_wave
.weak_definition _ge_occluded
.weak_definition _ge_wave
_ge_occluded:
_ge_wave:
    mov w0, #0
    ret

.section __DATA,__data
.p2align 3
Lp_panic: .double 2.5
    .quad 0                     ; its damage tag + 1
.section __DATA,__const
.p2align 3
.globl _aly_ai
_aly_ai:
    .quad Lg_allay, 0
    .long SPF_ANIMAL | SPF_FLOAT | SPF_HOVERS, NAV_FLY, MV_FLY, LK_DEFAULT
    .float 20.0, 0, 0, 0, 0, 0, 0, 0
    .float 0.1, 48.0            ; SP_FLYSPEED, SP_PATHLEN
    .space SP_SIZE - SP_PATHLEN - 4
.p2align 3
Lg_allay:
    GOAL 0, _gl_land_panic, Lp_panic
    GOAL 1, _gl_allay_fetch
    GOAL 2, _gl_allay_give
    GOAL 3, _gl_allay_stay
    GOAL 4, _gl_stroll, Lp_stroll
    GOAL 5, _gl_look_player, Lp_look
    GOAL 6, _gl_look_around
    GOALS_END
Lp_stroll: .double 1.0
    .long 0, 0
    .float 0
    .long 0
    .quad Lairpos, 0
Lp_look: .float 6, 0
    .long 0, 0
    .quad 0
.globl _aly_ops
_aly_ops:                        ; AO_*: no young, no bucket
    .quad _awater_new, _awater_finalize_g, _aly_interact, _awater_set_age, _awater_xp, 0, 0, _awater_call, 0, 0
Ldims: .asciz "overworld"
    .asciz "the_nether"
    .asciz "the_end"
    .byte 0
Ldimnames: .asciz "minecraft:overworld"
    .asciz "minecraft:the_nether"
    .asciz "minecraft:the_end"
    .byte 0
.p2align 2
Lpitches: .float 0.5625, 0.625, 0.75, 0.9375, 1.0, 1.0, 1.125, 1.25, 1.5, 1.875, 2.0, 2.25, 2.5, 3.0, 3.75, 4.0
.text
.p2align 2

; _aly_init(): ids by name, once
FN _aly_init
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
    FTAG 1, duplicates_allays, X_DUPL
    FTAG 5, panic_causes, X_PANIC
    add w0, w0, #1
    ADR x9, Lp_panic
    str w0, [x9, #8]
    FBY _ent_find, item, X_ITEM
    FBY _ent_find, allay, X_ALLAY
    FBY _blk_find, note_block, X_NOTE
    FBY _blk_find, jukebox, X_JUKE
    FBY _snd_find, entity.allay.item_given, X_GIVEN
    FBY _snd_find, entity.allay.item_taken, X_TAKEN
    FBY _snd_find, entity.allay.item_thrown, X_THROWN
    FBY _snd_find, block.amethyst_block.chime, X_CHIME
    FBY _snd_find, entity.item.pickup, X_POP
    FBY _snd_find, entity.allay.ambient_with_item, X_WITH
    FBY _snd_find, entity.allay.ambient_without_item, X_WITHOUT
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ small helpers
; holds(x19 EN*) -> w0 1: something is in its hands. Leaf
Lholds:
    LDPO w9, w10, x19, EN_EQUIP   ; SK_ITEM, SK_COUNT
    cmp w9, #0
    ccmp w10, #0, #4, ne
    cset w0, gt
    ret
; carries(x19 EN*) -> w0 1: something is in its pocket. Leaf
Lcarries:
    ldp w9, w10, [x19, #EN_STACK]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    cset w0, gt
    ret
; say(x19 EN*, w1 sound, s3 volume, s4 pitch): from where it is, silent or not
Lsay:
    tbnz w1, #31, 1f
    POS3 x19
    ldr x0, [x19, #EN_LEVEL]
    b _lvl_sound
1:  ret
; blk(x19 EN*, w1 x, w2 y, w3 z) -> w0 block
Lblk:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    bl _st_rec
    ldrh w0, [x0, #ST_BLOCK]
    ldp x29, x30, [sp], #16
    ret
; dist2(d0-d2, d3-d5) -> d0. Leaf
Ldist2:
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret
; panics(x19 EN*) -> w0 1: goals.rs should_panic: hurt by something that causes panic, at most 40 ticks ago
Lpanics:
    ldr x9, [x19, #EN_AI]
    ldp w1, w10, [x9, #AI_LASTDMG]  ; and AI_LASTDMGAGE
    tbnz w1, #31, 1f
    ldr w9, [x19, #EN_AGE]
    sub w9, w9, w10
    cmp w9, #40
    b.gt 1f
    XID w0, X_PANIC
    tbnz w0, #31, 1f
    b _tag_has
1:  mov w0, #0
    ret
.if AI_LASTDMGAGE - AI_LASTDMG - 4
.error "AI_LASTDMG and its age are read as a pair"
.endif
; dance(x19 EN*, w1 1 or 0): Allay.setDancing: not without AI, and one in panic does not begin
Ldance:
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne 3f
    cbz w1, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lpanics
    ldp x29, x30, [sp], #16
    cbnz w0, 3f
    ldr w9, [x19, #W_DFLAGS]
    orr w9, w9, #(1<<DF_DANCE)
    str w9, [x19, #W_DFLAGS]
    ret
2:  ldr w9, [x19, #W_DFLAGS]
    and w9, w9, #~(1<<DF_DANCE)
    str w9, [x19, #W_DFLAGS]
3:  ret
; mine(x19 EN*) -> w0 1 when the one who plays is its player, w1 1 when the uuid says so by name. Leaf
Lmine:
    LDPO x9, x10, x19, AL_LIKED
    ADR x11, _passive_player_uuid
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w1, eq
    cmp x9, #0                      ; {0, 1}: saved before the player was kept
    ccmp x10, #1, #0, eq
    csinc w0, w1, wzr, ne
    ret
; forget(x19 EN*): Brain.eraseMemory(LIKED_PLAYER). Leaf
Lforget:
    ldr w9, [x19, #AL_BITS]
    and w9, w9, #~AB_LIKED
    str w9, [x19, #AL_BITS]
    STPO xzr, xzr, x19, AL_LIKED
    str xzr, [x19, #AL_TTL]
    ret

; ================================================================ where it brings things
; note(x19 EN*) -> w0 1 and d0-d2 the middle of the block above the note block it likes, while it is near enough, still a
; note block and was heard lately. Else it forgets it (noteblock_deposit)
Lnote:
    ldr w9, [x19, #AL_BITS]
    tbz w9, #1, 8f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lnear
    cbz w0, 7f
    LDPO w1, w2, x19, AL_NOTE
    ldr w3, [x19, #AL_NOTE+8]
    bl Lblk
    XID w9, X_NOTE
    cmp w0, w9
    b.ne 7f
    ldr w9, [x19, #AL_NOTECD]
    cmp w9, #0
    b.le 7f
    LDPO w1, w2, x19, AL_NOTE
    ldr w3, [x19, #AL_NOTE+8]
    fmov d3, #0.5
    fmov d4, #1.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d3
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
7:  ldr w9, [x19, #AL_BITS]
    and w9, w9, #~AB_NOTE
    str w9, [x19, #AL_BITS]
    ldp x29, x30, [sp], #16
8:  mov w0, #0
    ret
; near(x19 EN*) -> w0 1: GlobalPos.isCloseEnough: the same dimension, at most 1024 blocks on every axis. Leaf
Lnear:
    ldr w9, [x19, #AL_BITS]
    ubfx w9, w9, #8, #8
    ldr x10, [x19, #EN_LEVEL]
    ldr w10, [x10, #LVL_DIM]
    cmp w9, w10
    b.ne 1f
    POS3 x19
    LDPO w9, w10, x19, AL_NOTE
    ldr w11, [x19, #AL_NOTE+8]
    fcvtms w12, d0
    fcvtms w13, d1
    fcvtms w14, d2
    subs w9, w9, w12
    cneg w9, w9, mi
    subs w10, w10, w13
    cneg w10, w10, mi
    subs w11, w11, w14
    cneg w11, w11, mi
    cmp w9, w10
    csel w9, w9, w10, gt
    cmp w9, w11
    csel w9, w9, w11, gt
    cmp w9, #FARNOTE
    cset w0, le
    ret
1:  mov w0, #0
    ret
; who(x19 EN*) -> w0 1: the one who plays is here, alive and no spectator; x9 = PV*. Leaf
Lwho:
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    and w10, w10, w11
    mov w11, #(TIF_PRESENT | TIF_ALIVE)
    ldr x12, [x9, #PV_LEVEL]
    ldr x13, [x19, #EN_LEVEL]
    cmp x12, x13
    ccmp w10, w11, #0, eq
    cset w0, eq
    ret
; goal(x19 EN*) -> w0 1, d0-d2: getItemDepositPosition for the ways: the note block, else the feet of its player within 64
Lgoal:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lnote
    cbnz w0, 9f
    ldr w9, [x19, #AL_BITS]
    tbz w9, #0, 8f
    bl Lwho
    cbz w0, 9f
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    bl Ldist2
    mov w10, #4096
    scvtf d3, w10
    fcmp d0, d3
    cset w0, ls
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #16
    ret

; ================================================================ its goals
; go(x19 EN*, d0-d2 where, d3 speed): every tenth tick, or when it has no path
Lgo:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    stp d2, d3, [sp, #32]
    mov x0, x19
    bl _nav_done
    cbnz w0, 1f
    ldr w9, [x19, #EN_AGE]
    mov w10, #10
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 2f
1:  mov x0, x19
    ldp d0, d1, [sp, #16]
    ldp d2, d3, [sp, #32]
    bl _nav_move_to
2:  ldp x29, x30, [sp], #48
    ret
; GoToWantedItem
GOALDEF _gl_allay_fetch, GF_MOVE, Lfe_use, 0, 0, 0, Lfe_tick
Lfe_use:
    ldr w9, [x1, #AI_USER+AU_WANTS]
    ldr w10, [x0, #AL_PICK]
    cmp w9, #0
    ccmp w10, #0, #0, ne
    cset w0, eq
    ret
Lfe_tick:
    GBEG
    ldr w9, [x20, #AI_USER+AU_WANTS]
    cbz w9, 1f
    add x9, x20, #(AI_USER+AU_WANT)
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmov d3, #1.75
    bl Lgo
1:  LEAVE
; GoAndGiveItemsToTarget
GOALDEF _gl_allay_give, GF_MOVE, Lgi_use, 0, 0, 0, Lgi_tick
Lgi_use:
    GBEG
    bl Lcarries
    cbz w0, 9f
    ldr w9, [x20, #AI_USER+AU_WANTS]
    cbnz w9, 8f
    bl Lgoal
9:  LEAVE
8:  mov w0, #0
    LEAVE
Lgi_tick:
    GBEG
    bl Lgoal
    cbz w0, 1f
    fmov d3, #2.25
    bl Lgo
1:  LEAVE
; StayCloseToTarget: from 16 blocks away on, until it is within 4
GOALDEF _gl_allay_stay, GF_MOVE, Lsc_use, Lsc_cont, 0, 0, Lgi_tick
Lsc_use:
    GBEG
    ldr w9, [x20, #AI_USER+AU_WANTS]
    cbnz w9, 8b
    bl Lgoal
    cbz w0, 9b
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    bl Ldist2
    mov w9, #256
    scvtf d1, w9
    fcmp d0, d1
    cset w0, ge
    LEAVE
Lsc_cont:
    GBEG
    ldr w9, [x20, #AI_USER+AU_WANTS]
    cbnz w9, 8f
    bl Lgoal
    cbz w0, 9f
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    mov w0, #0
.macro MANH a, b                    ; w0 += how many blocks apart
    fcvtms w9, \a
    fcvtms w10, \b
    subs w9, w9, w10
    cneg w9, w9, mi
    add w0, w0, w9
.endm
    MANH d0, d3
    MANH d1, d4
    MANH d2, d5
    cmp w0, #4
    cset w0, gt
9:  LEAVE
8:  mov w0, #0
    LEAVE
; airpos(EN*, f64 out[3]) -> w0 1: RandomStroll.fly: air or water, 10 by 7, ahead of it
Lairpos:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    ldr s0, [x0, #EN_PPITCH]
    ldr s1, [x0, #EN_PHEADYAW]
    add x0, sp, #32
    bl _aw_view
    mov x0, x19
    mov w1, #10
    mov w2, #7
    mov w3, #-2
    mov x4, x20
    ldr d0, [sp, #32]
    ldr d1, [sp, #48]
    bl _ai_rand_air
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; ================================================================ its row
; _aly_new(x19 EN*)
FN _aly_new
    ret
; _aly_travel(EN*): Allay.travel
FN _aly_travel
    FS s0, 0x3ca3d70a               ; 0.02
    ldr s1, [x0, #EN_SPEED]
    b _ent_travel_flying
; _aly_call(EN*) -> w1 its sound
FN _aly_call
    LDPO w9, w10, x0, EN_EQUIP
    cmp w9, #0
    ccmp w10, #0, #4, ne
    XID w1, X_WITH
    XID w9, X_WITHOUT
    csel w1, w1, w9, gt
    ret
; _aly_hurt(EN*, w1 damage type, s0, x2 attacker) -> w0 1: nothing of its player hurts it
FN _aly_hurt
    cbz x2, 1f
    ldr w9, [x0, #AL_BITS]
    tbz w9, #0, 1f
    cmp x2, #1
    b.eq 2f
    ldr x9, [x2, #EN_AI]            ; what they shot or threw, not a wolf of theirs
    cbnz x9, 1f
    ldr w9, [x2, #EN_OWNER]
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    b.ne 1f
2:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lmine
    mov w0, w1
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
1:  mov w0, #0
    ret
; _aly_died(EN*): Allay.dropEquipment: its pocket, then what it holds, if no curse lets that vanish
FN _aly_died
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lcarries
    cbz w0, 1f
    add x1, x19, #EN_STACK
    bl Lspill
1:  bl Lholds
    cbz w0, 2f
    add x0, x19, #EN_EQUIP
    CSTR x1, "minecraft:vanishing_curse"
    bl _item_ench_level
    cmp w0, #0
    b.gt 2f
    add x1, x19, #EN_EQUIP
    bl Lspill
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; spill(x19 EN*, x1 SK*): the stack falls out of it
Lspill:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    POS3 x19
    ldr x0, [x19, #EN_LEVEL]
    bl _ent_drop
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _item_clear

; ================================================================ after its living tick
; _aly_post(EN*): Allay.aiStep and Allay.tick (allay.rs ai_step, tick), then what the game does for it (tick_allays)
FN _aly_post
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 99f
    ldr x20, [x19, #EN_LEVEL]
    ldr x9, [x19, #EN_AI]
    cbz x9, 99f
    add x21, x9, #AI_USER
    bl Llisten
    ldr w22, [x19, #E_PF]
    and w22, w22, #PF_NOAI
    cbnz w22, 1f
    ldr w9, [x19, #AL_BITS]         ; how long it knows its player
    tbz w9, #0, 1f
    ldr x9, [x19, #AL_TTL]
    cbz x9, 1f
    subs x9, x9, #1
    str x9, [x19, #AL_TTL]
    b.ne 1f
    bl Lforget
1:  ldr w9, [x19, #EN_AGE]          ; it heals by itself
    mov w10, #10
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 2f
    mov x0, x19
    fmov s0, #1.0
    bl _ent_heal
2:  cbnz w22, 4f
    bl Lstillon
    ldr w9, [x19, #AL_NOTECD]
    subs w9, w9, #1
    b.mi 3f
    str w9, [x19, #AL_NOTECD]
3:  ldr w9, [x19, #AL_PICK]
    subs w9, w9, #1
    b.mi 4f
    str w9, [x19, #AL_PICK]
4:  ldr w9, [x19, #AL_DUP]
    subs w9, w9, #1
    b.mi 5f
    str w9, [x19, #AL_DUP]
5:  cbnz w22, 6f
    bl Lanimate
6:  bl Lvibrate
    ldr w9, [x19, #W_DFLAGS]
    tbz w9, #DF_DANCE, 7f
    bl Lpanics
    cbz w0, 7f
    mov w1, #0
    bl Ldance
7:  bl Lloot
    bl Lholds                       ; Mob.canPickUpLoot, for the save
    ldr w10, [x19, #AL_PICK]
    cmp w10, #0
    csel w0, w0, wzr, eq
    ldr w9, [x19, #W_DFLAGS]
    bfi w9, w0, #DF_PICKUP, #1
    str w9, [x19, #W_DFLAGS]
99: LEAVE

; stillon(x19, x20 LVL*, x21): every second it looks whether its jukebox is still there, within 10 blocks
Lstillon:
    ldr w9, [x19, #W_DFLAGS]
    tbz w9, #DF_DANCE, 1f
    ldr w9, [x19, #EN_AGE]
    mov w10, #20
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbz w11, 2f
1:  ret
2:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x19, #AL_BITS]
    tbz w9, #2, 3f
    ldp w1, w2, [x21, #AU_JUKE]
    ldr w3, [x21, #AU_JUKE+8]
    fmov d6, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    bl Ldist2
    mov w9, #100
    scvtf d1, w9
    fcmp d0, d1
    b.ge 3f
    bl Lblk
    XID w9, X_JUKE
    cmp w0, w9
    b.eq 4f
3:  mov w1, #0
    bl Ldance
    ldr w9, [x19, #AL_BITS]
    and w9, w9, #~AB_JUKE
    str w9, [x19, #AL_BITS]
4:  ldp x29, x30, [sp], #16
    ret

; animate(x19 EN*): Allay.tick's other half: how far its arms are up, and its turns: 15 of 55 ticks of a dance
Lanimate:
    str x30, [sp, #-16]!
    bl Lholds
    fmov s2, #5.0
    ldr s0, [x19, #AL_HOLD]
    bl Lcount
    STPO s1, s0, x19, AL_HOLD
    ldr w9, [x19, #W_DFLAGS]
    tbz w9, #DF_DANCE, 1f
    ldr w10, [x19, #AL_DANCE]
    add w10, w10, #1
    str w10, [x19, #AL_DANCE]
    mov w11, #55
    udiv w12, w10, w11
    msub w12, w12, w11, w10
    cmp w12, #15
    cset w0, lo
    bfi w9, w0, #DF_SPIN, #1
    str w9, [x19, #W_DFLAGS]
    fmov s2, #15.0
    ldr s0, [x19, #AL_SPIN]
    bl Lcount
    STPO s1, s0, x19, AL_SPIN
    ldr x30, [sp], #16
    ret
1:  and w9, w9, #~(1<<DF_SPIN)
    str w9, [x19, #W_DFLAGS]
    str wzr, [x19, #AL_DANCE]
    STPO wzr, wzr, x19, AL_SPIN
    ldr x30, [sp], #16
    ret
; count(s0, w0 up or down, s2 most) -> s1 one more or less, s0 as it was. Leaf
Lcount:
    fmov s1, #1.0
    fmov s3, #-1.0
    cmp w0, #0
    fcsel s1, s1, s3, ne
    fadd s1, s0, s1
    movi d3, #0
    fmax s1, s1, s3
    fmin s1, s1, s2
    ret

; ================================================================ what it hears
; listen(x19 EN*, x20 LVL*): events come to us as long as an allay ticks. Leaf
Llisten:
    ldr x9, [x20, #LVL_TIME]
    ADR x10, Lseen
    str x9, [x10]
    ADR x10, _ge_mob_fn
    ldr x11, [x10]
    ADR x12, _aly_event
    cmp x11, x12
    b.eq 1f
    ADR x13, Lnext
    str x11, [x13]
    str x12, [x10]
1:  ret
; _aly_event(LVL*, const CX*): sculk.s tells of every event, x28 = _bx. Three of them matter
FN _aly_event
    ldr w9, [x1, #VI_EV]
    sub w9, w9, #1
    cmp w9, #GE_note_block_play
    mov w10, #GE_jukebox_play
    ccmp w9, w10, #4, ne
    mov w10, #GE_jukebox_stop_play
    ccmp w9, w10, #4, ne
    b.eq 1f
    ADR x10, Lnext
    ldr x10, [x10]
    cbz x10, 9f
    br x10
9:  ret
1:  ENTER 48 + NEARCAP*8
    mov x20, x0
    mov x21, x1
    mov w22, w9
    ldr x9, [x20, #LVL_TIME]
    ADR x10, Lseen
    ldr x10, [x10]
    subs x9, x9, x10
    cneg x9, x9, mi
    cmp x9, #AWAKE
    b.le 2f
    ADR x9, Lnext                   ; no allay has ticked for a while
    ldr x9, [x9]
    ADR x10, _ge_mob_fn
    str x9, [x10]
    b 8f
2:  ldp d0, d1, [x21, #VI_POS]
    ldr d2, [x21, #VI_POS+16]
    fmov d3, #17.0
    fsub d4, d0, d3
    fsub d5, d1, d3
    stp d4, d5, [sp]
    fsub d4, d2, d3
    fadd d5, d0, d3
    stp d4, d5, [sp, #16]
    fadd d4, d1, d3
    fadd d5, d2, d3
    stp d4, d5, [sp, #32]
    mov x0, x20
    mov x1, sp
    add x2, sp, #48
    mov w3, #NEARCAP
    bl _ent_in_box
    mov w23, w0
    add x24, sp, #48
3:  cbz w23, 8f
    sub w23, w23, #1
    ldr x19, [x24], #8
    ldr w9, [x19, #EN_TYPE]
    XID w10, X_ALLAY
    cmp w9, w10
    b.ne 3b
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_ALIVE | EF2_REMOVED | EF2_REMOTE)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 3b
    ldr x9, [x19, #EN_AI]
    cbz x9, 3b
    bl Lhears
    b 3b
8:  ADR x9, Lnext
    ldr x9, [x9]
    cbz x9, 9f
    mov x0, x20
    mov x1, x21
    blr x9
9:  LEAVE

; hears(x19 EN*, x20 LVL*, x21 const CX*, w22 GE_*): one allay
Lhears:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x25, x26, [sp, #16]
    stp d8, d9, [sp, #32]
    USER x25, x19
    mov x0, x19
    bl _ent_eye_y
    fmov d8, d0
    ldr d1, [x19, #EN_POS]          ; blocks between it and its eyes
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d1
    fcvtms w2, d0
    fcvtms w3, d2
    ldp d3, d4, [x21, #VI_POS]
    ldr d5, [x21, #VI_POS+16]
    fcvtms w4, d3
    fcvtms w5, d4
    fcvtms w6, d5
    sub w9, w4, w1
    sub w10, w5, w2
    sub w11, w6, w3
    mul w9, w9, w9
    madd w9, w10, w10, w9
    madd w9, w11, w11, w9
    cmp w22, #GE_note_block_play
    b.eq 5f
    ; Allay.JukeboxListener: within 10
    cmp w9, #100
    b.gt 9f
    ldr w26, [x19, #AL_BITS]
    cmp w22, #GE_jukebox_play
    b.ne 2f
    ldr w9, [x19, #W_DFLAGS]
    tbnz w9, #DF_DANCE, 9f
    stp w4, w5, [x25, #AU_JUKE]
    str w6, [x25, #AU_JUKE+8]
    orr w26, w26, #AB_JUKE
    str w26, [x19, #AL_BITS]
    mov w1, #1
    bl Ldance
    b 9f
2:  tbz w26, #2, 3f                 ; it stops with the one it began with
    ldp w9, w10, [x25, #AU_JUKE]
    ldr w11, [x25, #AU_JUKE+8]
    cmp w9, w4
    ccmp w10, w5, #0, eq
    ccmp w11, w6, #0, eq
    b.ne 9f
3:  and w26, w26, #~AB_JUKE
    str w26, [x19, #AL_BITS]
    mov w1, #0
    bl Ldance
    b 9f
    ; allay.rs listen: one note at a time, within 16
5:  cmp w9, #256
    b.gt 9f
    ldr w9, [x25, #AU_CUR+AN_HAS]
    cbnz w9, 9f
    ldr w9, [x21, #CX_FLAGS]
    tbnz w9, #2, 9f                 ; CF_DAMP
    tbz w9, #0, 6f                  ; CF_SPEC
    ldr w9, [x21, #VI_SRC]
    cbnz w9, 9f
6:  ldr w9, [x19, #E_PF]            ; can_receive_vibration
    tst w9, #PF_NOAI
    b.ne 9f
    ldr w9, [x19, #AL_BITS]
    tbz w9, #1, 7f
    LDPO w9, w10, x19, AL_NOTE
    ldr w11, [x19, #AL_NOTE+8]
    cmp w9, w4
    ccmp w10, w5, #0, eq
    ccmp w11, w6, #0, eq
    b.ne 9f
    bl Lnear
    cbz w0, 9f
    ldr d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d1
    fcvtms w2, d8
    fcvtms w3, d2
7:  mov x0, x21
    bl _ge_occluded
    cbnz w0, 9f
    ldp d0, d1, [x21, #VI_POS]
    ldr d2, [x21, #VI_POS+16]
    ldr d3, [x19, #EN_POS]
    fmov d4, d8
    ldr d5, [x19, #EN_POS+16]
    bl Ldist2
    fsqrt d0, d0
    fcvt s0, d0
    ldr x10, [x20, #LVL_TIME]
    ldr w9, [x25, #AU_CAND+AN_HAS]
    cbz w9, 8f
    ldr x9, [x25, #AU_CTICK]
    ldr s1, [x25, #AU_CAND+AN_DIST]
    cmp x9, x10
    b.ne 9f
    fcmp s0, s1
    b.pl 9f
8:  ldp x11, x12, [x21, #VI_POS]
    ldr x13, [x21, #VI_POS+16]
    stp x11, x12, [x25, #AU_CAND]
    str x13, [x25, #AU_CAND+16]
    str s0, [x25, #AU_CAND+AN_DIST]
    mov w9, #1
    str w9, [x25, #AU_CAND+AN_HAS]
    str x10, [x25, #AU_CTICK]
9:  ldp d8, d9, [sp, #32]
    ldp x25, x26, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; vibrate(x19 EN*, x20 LVL*, x21): VibrationSystem.Ticker.tick: a note flies to it, a block a tick
Lvibrate:
    ldr w9, [x21, #AU_CUR+AN_HAS]
    ldr w10, [x21, #AU_CAND+AN_HAS]
    orr w10, w10, w9
    cbnz w10, 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbnz w9, 3f
    ldr x9, [x21, #AU_CTICK]
    ldr x10, [x20, #LVL_TIME]
    cmp x9, x10
    b.ge 9f
    ldp q0, q1, [x21, #AU_CAND]
    stp q0, q1, [x21, #AU_CUR]
    str wzr, [x21, #AU_CAND+AN_HAS]
    ldr s0, [x21, #AU_CUR+AN_DIST]
    fcvtms w9, s0
    str w9, [x21, #AU_TRAVEL]
    b 2f
3:  ldr w9, [x21, #AU_RELOAD]
    cbz w9, 4f
2:  str wzr, [x21, #AU_RELOAD]      ; what is seen of it
    mov x0, x19
    bl _ent_eye_y
    fcvtms w3, d0
    ldr d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w2, d1
    fcvtms w4, d2
    ldp d0, d1, [x21, #AU_CUR]
    ldr d2, [x21, #AU_CUR+16]
    ldr w1, [x21, #AU_TRAVEL]
    bl _ge_wave
4:  ldr w9, [x21, #AU_TRAVEL]
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    str w9, [x21, #AU_TRAVEL]
    cbnz w9, 9f
    str wzr, [x21, #AU_CUR+AN_HAS]
    ldp d0, d1, [x21, #AU_CUR]
    ldr d2, [x21, #AU_CUR+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldp x29, x30, [sp], #16
    ; heard(x19 EN*, x20 LVL*, w1-w3): AllayAi.hearNoteblock
    ldr w4, [x20, #LVL_DIM]
    ldr w9, [x19, #AL_BITS]
    tbz w9, #1, 5f
    LDPO w10, w11, x19, AL_NOTE
    ldr w12, [x19, #AL_NOTE+8]
    ubfx w13, w9, #8, #8
    cmp w10, w1
    ccmp w11, w2, #0, eq
    ccmp w12, w3, #0, eq
    ccmp w13, w4, #0, eq
    b.eq 6f
    ret
5:  STPO w1, w2, x19, AL_NOTE
    str w3, [x19, #AL_NOTE+8]
    orr w9, w9, #AB_NOTE
    bfi w9, w4, #8, #8
    str w9, [x19, #AL_BITS]
6:  mov w9, #FORGET
    str w9, [x19, #AL_NOTECD]
    ret
9:  ldp x29, x30, [sp], #16
    ret

; ================================================================ fetching
.set POTION, 88
; potion(x0 const SK*, x1 buffer of POTION bytes): the potion in it without "minecraft:", or an empty text
Lpotion:
    ENTER 2*VX
    mov x19, x1
    strb wzr, [x19]
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 9f
    mov x0, sp
    mov x1, x19
    mov x2, #POTION
    bl _nbtr_str                    ; the short form
    tbz w0, #31, 1f
    strb wzr, [x19]
    add x0, sp, #VX
    mov x1, sp
    CSTR x2, "potion"
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #VX
    mov x1, x19
    mov x2, #POTION
    bl _nbtr_str
    tbz w0, #31, 1f
    strb wzr, [x19]
    b 9f
1:  CSTR x10, "minecraft:"
    mov w11, #0
2:  ldrb w12, [x10, w11, uxtw]
    cbz w12, 3f
    ldrb w13, [x19, w11, uxtw]
    cmp w12, w13
    b.ne 9f
    add w11, w11, #1
    b 2b
3:  add x10, x19, w11, uxtw
4:  ldrb w12, [x10], #1
    strb w12, [x19], #1
    cbnz w12, 4b
9:  LEAVE
; like(x19 EN*, x1 const SK*) -> w0 1: allayConsidersItemEqual: the same item as it holds, and the same potion
Llike:
    ldr w9, [x19, #EN_EQUIP+SK_ITEM]
    ldr w10, [x1, #SK_ITEM]
    cmp w9, w10
    b.ne 8f
    ldr x9, [x19, #EN_EQUIP+SK_COMP]
    ldr x10, [x1, #SK_COMP]
    cmp x9, x10
    b.eq 7f
    stp x29, x30, [sp, #-208]!
    mov x29, sp
    str x1, [sp, #208-8]
    add x0, x19, #EN_EQUIP
    add x1, sp, #16
    bl Lpotion
    ldr x0, [sp, #208-8]
    add x1, sp, #16+POTION
    bl Lpotion
    add x0, sp, #16
    add x1, sp, #16+POTION
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #208
    ret
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret
; room(x19 EN*, x1 const SK*) -> w0 how many of them still go into its pocket
Lroom:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x20, [sp, #16]
    bl Lcarries
    mov w20, w0
    ldr x0, [sp, #16]
    bl _item_max
    cbz w20, 9f
    mov w20, w0
    add x0, x19, #EN_STACK
    ldr x1, [sp, #16]
    bl _item_same
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    subs w9, w20, w9
    csel w9, w9, wzr, gt
    cmp w0, #0
    csel w0, w9, wzr, ne
9:  ldr x20, [sp, #24]
    ldp x29, x30, [sp], #32
    ret
; add(x19 EN*, x1 const SK*) -> w0 how many of them went into its pocket (State.add)
Ladd:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x20, [sp, #16]
    bl Lroom
    ldr x1, [sp, #16]
    ldr w9, [x1, #SK_COUNT]
    cmp w0, w9
    csel w20, w0, w9, lt
    cmp w20, #0
    b.le 8f
    bl Lcarries
    cbnz w0, 1f
    add x0, x19, #EN_STACK
    ldr x1, [sp, #16]
    bl _item_copy
    str w20, [x19, #EN_STACK+SK_COUNT]
    b 9f
1:  ldr w9, [x19, #EN_STACK+SK_COUNT]
    add w9, w9, w20
    str w9, [x19, #EN_STACK+SK_COUNT]
    b 9f
8:  mov w20, #0
9:  mov w0, w20
    ldr x20, [sp, #24]
    ldp x29, x30, [sp], #32
    ret

; loot(x19 EN*, x20 LVL*, x21, w22 not 0: without AI): horizon-gameplay allays.rs tick_allays for one of them
.set LB_BOX, 0                      ; f64[6]
.set LB_EYE, 48                     ; f64[3] its eyes, then those of an item
.set LB_LIST, 96
Lloot:
    LDPO w9, w10, x19, EN_EQUIP
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.gt 1f
    str wzr, [x21, #AU_WANTS]       ; with empty hands it wants nothing, and gives nothing either
    ret
1:  ENTER LB_LIST + NEARCAP*8
    ldr w9, [x19, #AL_PICK]
    cbnz w9, Lloot_none
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_GRIEF
    b.eq Lloot_none
    fmov d6, #1.0
    fmov d7, #1.0
    bl Lwide
    mov x23, #0                     ; the best so far
    mov w25, w0
    add x26, sp, #LB_LIST
2:  cbz w25, 3f                     ; Mob.aiStep: whatever fits in its box grown by one, seen or not
    sub w25, w25, #1
    ldr x24, [x26], #8
    bl Lfits
    cbz w0, 2b
    bl Lcloser
    b.pl 2b
    fmov d8, d0
    mov x23, x24
    b 2b
3:  cbnz x23, Lloot_take
    cbnz w22, Lloot_none
    ; GoToWantedItem: within 32, 16 up and down, and it sees it
    mov w9, #32
    scvtf d6, w9
    fmov d7, #16.0
    bl Lwide
    mov w25, w0
    add x26, sp, #LB_LIST
    mov x0, x19
    bl _ent_eye_y
    ldr d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d1, d0, [sp, #LB_EYE]
    str d2, [sp, #LB_EYE+16]
4:  cbz w25, 5f
    sub w25, w25, #1
    ldr x24, [x26], #8
    bl Lfits
    cbz w0, 4b
    bl Lcloser
    b.pl 4b
    mov w9, #1024
    scvtf d1, w9
    fcmp d0, d1
    b.pl 4b
    fmov d9, d0
    POS3 x24
    FD d3, 0x3fcb333333333333       ; ItemEntity.EYE_HEIGHT 0.2125
    fadd d1, d1, d3
    stp d0, d1, [sp, #LB_EYE+24]
    str d2, [sp, #LB_EYE+40]
    mov x0, x20
    add x1, sp, #LB_EYE
    add x2, sp, #LB_EYE+24
    mov w3, #0
    bl _ai_clear
    cbz w0, 4b
    fmov d8, d9
    mov x23, x24
    b 4b
5:  cbz x23, Lloot_none
    ldp x9, x10, [x23, #EN_POS]
    ldr x11, [x23, #EN_POS+16]
    stp x9, x10, [x21, #AU_WANT]
    str x11, [x21, #AU_WANT+16]
    mov w9, #1
    str w9, [x21, #AU_WANTS]
    LEAVE
Lloot_take:
    add x1, x23, #EN_STACK
    bl Ladd
    ldr w9, [x23, #EN_STACK+SK_COUNT]
    subs w9, w9, w0
    str w9, [x23, #EN_STACK+SK_COUNT]
    b.gt 6f
    mov x0, x23
    bl _ent_remove
6:  bl _aw_lfloat
    fmov s8, s0
    bl _aw_lfloat
    fsub s0, s8, s0
    FS s1, 0x3fb33333               ; 1.4
    fmul s0, s0, s1
    fmov s1, #2.0
    fadd s4, s0, s1
    FS s3, 0x3e4ccccd               ; 0.2
    XID w1, X_POP
    bl Lsay
    str wzr, [x21, #AU_WANTS]
    LEAVE
Lloot_none:
    str wzr, [x21, #AU_WANTS]
    cbnz w22, 7f
    bl Lgive
7:  LEAVE
; wide(x19, x20, d6 sideways, d7 up and down) -> w0 how many are in the caller's LB_LIST. Uses the caller's frame
Lwide:
    mov x4, sp
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    POS3 x19
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    fadd d3, d3, d6
    fadd d4, d1, d4
    fadd d4, d4, d7
    fsub d1, d1, d7
    fsub d5, d0, d3
    fadd d0, d0, d3
    stp d5, d1, [x4, #LB_BOX]
    fsub d5, d2, d3
    fadd d2, d2, d3
    stp d5, d0, [x4, #LB_BOX+16]
    stp d4, d2, [x4, #LB_BOX+32]
    mov x0, x20
    add x1, x4, #LB_BOX
    add x2, x4, #LB_LIST
    mov w3, #NEARCAP
    bl _ent_in_box
    ldp x29, x30, [sp], #16
    ret
; closer(x19, x23 the best so far or 0, x24 EN*, d8 its distance) -> d0 squared distance, flags mi when x24 is nearer
Lcloser:
    str x30, [sp, #-16]!
    POS3 x24
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    bl Ldist2
    ldr x30, [sp], #16
    cbz x23, 1f
    fcmp d0, d8
    ret
1:  mov w9, #1
    negs w9, w9
    ret
; fits(x19 EN*, x24 EN*) -> w0 1: a loose item like the one it holds, for which there is room
Lfits:
    ldr w9, [x24, #EN_TYPE]
    XID w10, X_ITEM
    ldr w11, [x24, #EN_FLAGS]
    MOV32 w12, (EF2_ALIVE | EF2_REMOVED)
    and w11, w11, w12
    ldr w12, [x24, #EN_PICKUP]
    cmp w9, w10
    ccmp w11, #EF2_ALIVE, #0, eq
    ccmp w12, #0, #0, eq
    b.ne 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x1, x24, #EN_STACK
    bl Llike
    cbz w0, 2f
    add x1, x24, #EN_STACK
    bl Lroom
    cmp w0, #0
    cset w0, gt
2:  ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret

; give(x19 EN*, x20 LVL*): AllayAi.throwItem: one item a tick to what is within 3 blocks of its eyes (allays.rs deliver)
Lgive:
    ldp w9, w10, [x19, #EN_STACK]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.gt 1f
    ret
1:  ENTER SK_SIZE
    bl Lnote
    cbnz w0, 2f
    ldr w9, [x19, #AL_BITS]
    tbz w9, #0, 9f
    bl Lmine
    cbz w0, 9f
    bl Lwho
    cbz w0, 9f
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    bl Ldist2
    mov w10, #4096
    scvtf d3, w10
    fcmp d0, d3
    b.pl 9f
    ldr d0, [x9, #PV_POS]           ; their eyes
    ldr d1, [x9, #PV_EYEY]
    ldr d2, [x9, #PV_POS+16]
2:  fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov x0, x19
    bl _ent_eye_y
    fmov d11, d0
    fmov d4, d0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldr d3, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    bl Ldist2
    fmov d1, #9.0
    fcmp d0, d1
    b.pl 9f
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    add x1, x19, #EN_STACK
    bl _item_copy
    mov w9, #1
    str w9, [sp, #SK_COUNT]
    fmov d12, #1.0
    ldr w9, [x19, #AL_BITS]         ; its player's advancement
    tbz w9, #0, 3f
    bl Lmine
    cbz w0, 4f
3:  mov w0, #TR_ALLAY_DROP_ITEM_ON_BLOCK
    fsub d1, d9, d12
    fcvtms w1, d8
    fcvtms w2, d1
    fcvtms w3, d10
    mov x4, sp
    bl _adv_block
4:  add x0, x19, #EN_STACK
    ldr w9, [x0, #SK_COUNT]
    subs w9, w9, #1
    str w9, [x0, #SK_COUNT]
    b.gt 5f
    bl _item_clear
5:  mov w9, #61
    str w9, [x19, #AL_PICK]
    POS3 x19
    fsub d8, d8, d0
    fadd d9, d9, d12
    fsub d9, d9, d1
    fsub d10, d10, d2
    fmul d3, d8, d8
    fmul d4, d9, d9
    fmul d5, d10, d10
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    FD d4, 0x3eb0c6f7a0b5ed8d       ; 1e-6
    fmax d3, d3, d4
    FD d4, 0x3fc999999999999a       ; 0.2
    FD d5, 0x3fd3333333333333       ; 0.3
    fdiv d8, d8, d3
    fdiv d9, d9, d3
    fdiv d10, d10, d3
    fmul d8, d8, d4
    fmul d9, d9, d5
    fmul d10, d10, d4
    fsub d1, d11, d4
    mov x0, sp
    bl Lthrow
    mov x0, sp
    bl _item_clear
    ldr x9, [x20, #LVL_TIME]
    mov x10, #7
    sdiv x11, x9, x10
    msub x11, x11, x10, x9
    cbnz x11, 9f
    add x0, x20, #LVL_RNG
    bl _lr_double
    FD d1, 0x3feccccccccccccd       ; 0.9
    fcmp d0, d1
    b.pl 9f
    mov w1, #16
    bl _aw_lbound
    ADR x9, Lpitches
    ldr s1, [x9, w0, uxtw #2]
    fmov s0, #1.0
    mov x0, x19
    XID w1, X_THROWN
    bl _aw_play
9:  LEAVE
; throw(x19 EN*, x0 SK*, d1 height, d8-d10 velocity) -> EN* or 0: BehaviorUtils.throwItem
Lthrow:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    bl _ent_drop
    cbz x0, 1f
    stp d8, d9, [x0, #EN_VEL]
    str d10, [x0, #EN_VEL+16]
    ldr q0, [x19, #EN_UUID]
    str q0, [x0, #IE_THROWER]
    ldr w9, [x0, #IE_BITS]
    orr w9, w9, #1
    str w9, [x0, #IE_BITS]
1:  ldp x29, x30, [sp], #16
    ret

; ================================================================ clicks
; _aly_interact(EN*, const SK *held or 0, LVL*) -> w0 PR_*: Allay.mobInteract
FN _aly_interact
    ENTER
    mov x19, x0
    mov x21, x1
    mov x20, x2
    bl _awater_new
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 8f
    cbz x21, 1f
    ldp w22, w10, [x21]
    cmp w10, #0
    csel x21, x21, xzr, gt
    cbz x21, 1f
    cbz w22, 8f
    ldr w9, [x19, #W_DFLAGS]        ; a shard, while it dances: two of them
    tbz w9, #DF_DANCE, 1f
    ldr w9, [x19, #AL_DUP]
    cbnz w9, 1f
    XID w0, X_DUPL
    tbnz w0, #31, 1f
    mov w1, w22
    bl _tag_has
    cbz w0, 1f
    mov w23, #6000
    str w23, [x19, #AL_DUP]
    POS3 x19
    mov x0, x20
    ldr w1, [x19, #EN_TYPE]
    bl _ent_spawn
    cbz x0, 2f
    mov x24, x0
    bl _awater_new
    str w23, [x24, #AL_DUP]
    ldr w9, [x24, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x24, #EN_FLAGS]
2:  mov x0, x19
    mov w1, #18
    bl _awater_event
    XID w1, X_CHIME
    fmov s3, #2.0
    fmov s4, #1.0
    bl Lsay
    mov w0, #2                      ; PR_CONSUMED
    LEAVE
1:  bl Lholds
    cbnz w0, 3f
    cbz x21, 8f
    ; it takes one, and remembers from whom
    add x0, x19, #EN_EQUIP
    mov x1, x21
    bl _item_copy
    mov w9, #1
    str w9, [x19, #EN_EQUIP+SK_COUNT]
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    STPO x9, x10, x19, AL_LIKED
    str xzr, [x19, #AL_TTL]
    ldr w9, [x19, #AL_BITS]
    orr w9, w9, #AB_LIKED
    str w9, [x19, #AL_BITS]
    XID w1, X_GIVEN
    fmov s3, #2.0
    fmov s4, #1.0
    bl Lsay
    mov w0, #2
    LEAVE
3:  cbnz x21, 8f
    ; with an empty hand it is taken back, and what it carried falls down
    bl Lforget
    XID w1, X_TAKEN
    fmov s3, #2.0
    fmov s4, #1.0
    bl Lsay
    mov w9, #1
    str w9, [x19, #EN_SWING]
    bl Lcarries
    cbz w0, 4f
    mov x0, x19
    bl _ent_eye_y
    FS s2, 0x3e99999a               ; 0.3f
    fcvt d2, s2
    fsub d1, d0, d2
    movi d8, #0
    movi d9, #0
    movi d10, #0
    add x0, x19, #EN_STACK
    bl Lthrow
    add x0, x19, #EN_STACK
    bl _item_clear
4:  mov w9, #1
    str w9, [x19, #EN_EQUIP+SK_COUNT]
    ADR x9, _ent_g
    ldr x0, [x9, #G_INV]
    cbz x0, 5f
    ADR x9, _ai_player
    ldr w2, [x9, #PV_FLAGS]
    ubfx w2, w2, #2, #1             ; TIF_CREATIVE
    add x1, x19, #EN_EQUIP
    bl _inv_give
    cbnz w0, 5f
    ADR x9, _ai_player
    ldr d0, [x9, #PV_POS]
    ldr d1, [x9, #PV_EYEY]
    ldr d2, [x9, #PV_POS+16]
    mov x0, x20
    add x1, x19, #EN_EQUIP
    bl _ent_drop
    cbz x0, 5f
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+16]
    str wzr, [x0, #EN_PICKUP]
5:  add x0, x19, #EN_EQUIP
    bl _item_clear
    mov w0, #5                      ; PR_HANDLED
    LEAVE
8:  mov w0, #0
    LEAVE

; ================================================================ saving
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
.macro INTO fn, key                 ; w2, x2 or s0 = value
    mov x0, x20
    CSTR x1, "\key"
    bl \fn
.endm
; wrnote(x20 NW*, x21 f64[3], f32, u32): "event", when there is one (VibrationInfo.CODEC)
Lwrnote:
    ldr w9, [x21, #AN_HAS]
    cbnz w9, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x22, [sp, #16]
    OPEN "event"
    CSTR x2, "minecraft:note_block_play"
    INTO _nbtw_string, "game_event"
    ldr s0, [x21, #AN_DIST]
    INTO _nbtw_float, "distance"
    mov x0, x20
    CSTR x1, "pos"
    mov w2, #6                      ; TAG_DOUBLE
    mov w3, #3
    bl _nbtw_list
    mov x22, #0
2:  ldr d0, [x21, x22, lsl #3]
    mov x0, x20
    mov x1, #0
    bl _nbtw_double
    add x22, x22, #1
    cmp x22, #3
    b.ne 2b
    SHUT
    ldr x22, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _aly_write(x19 EN*, x20 NW*)
FN _aly_write
    ENTER 16
    bl Lcarries
    mov w22, w0
    mov w3, w0
    mov w2, #TAG_COMPOUND
    INTO _nbtw_list, "Inventory"
    cbz w22, 1f
    mov x0, x20
    mov x1, #0
    add x2, x19, #EN_STACK
    bl _item_nbt_write
1:  ldr x9, [x19, #EN_AI]
    cbz x9, 2f
    add x23, x9, #AI_USER
    OPEN "listener"
    add x21, x23, #AU_CUR
    bl Lwrnote
    OPEN "selector"
    add x21, x23, #AU_CAND
    bl Lwrnote
    ldr w9, [x23, #AU_CAND+AN_HAS]
    ldr x2, [x23, #AU_CTICK]
    cmp w9, #0
    csinv x2, x2, xzr, ne
    INTO _nbtw_long, "tick"
    SHUT
    ldr w2, [x23, #AU_TRAVEL]
    INTO _nbtw_int, "event_delay"
    SHUT
2:  ldrsw x2, [x19, #AL_DUP]
    INTO _nbtw_long, "DuplicationCooldown"
    OPEN "Brain"
    OPEN "memories"
    ldr w22, [x19, #AL_BITS]
    tbz w22, #0, 4f
    OPEN "minecraft:liked_player"
    add x2, x19, #AL_LIKED
    INTO _awater_uuid_write, "value"
    ldr x2, [x19, #AL_TTL]
    cbz x2, 3f
    sub x2, x2, #1
    INTO _nbtw_long, "ttl"
3:  SHUT
4:  tbz w22, #1, 5f
    OPEN "minecraft:liked_noteblock"
    OPEN "value"
    ubfx w1, w22, #8, #8
    cmp w1, #3
    csel w1, w1, wzr, lo
    ADR x0, Ldimnames
    bl _aw_nth
    mov x2, x0
    INTO _nbtw_string, "dimension"
    add x2, x19, #AL_NOTE
    mov w3, #3
    INTO _nbtw_ints, "pos"
    SHUT 2
5:  ldr w9, [x19, #AL_NOTECD]
    cmp w9, #0
    b.le 6f
    OPEN "minecraft:liked_noteblock_cooldown_ticks"
    ldrsw x2, [x19, #AL_NOTECD]
    INTO _nbtw_int, "value"
    SHUT
6:  ldr w9, [x19, #AL_PICK]
    cbz w9, 7f
    OPEN "minecraft:item_pickup_cooldown_ticks"
    ldrsw x2, [x19, #AL_PICK]
    sub x2, x2, #1
    INTO _nbtw_int, "value"
    SHUT
7:  SHUT 2
    LEAVE

.macro GETV to, from, key           ; NV number to = the entry of compound number from; w0 its type
    add x0, sp, #\to*VX
.ifc \from,root
    mov x1, x20
.else
    add x1, sp, #\from*VX
.endif
    CSTR x2, "\key"
    bl _nbtr_get
.endm
; rdnote(x1 const NV *compound, x21 f64[3], f32, u32): its "event", when that is a whole one
Lrdnote:
    ENTER 5*VX
    mov x20, x1
    str wzr, [x21, #AN_HAS]
    GETV 0, root, "event"
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    GETV 1, 0, "game_event"
    cbz w0, 9f
    add x0, sp, #VX
    CSTR x1, "minecraft:note_block_play"
    bl _nbtr_is
    cbz w0, 9f
    GETV 1, 0, "distance"
    cbz w0, 9f
    add x0, sp, #VX
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x21, #AN_DIST]
    GETV 1, 0, "pos"
    cmp w0, #TAG_LIST
    b.ne 9f
    ldr w9, [sp, #VX+NV_COUNT]
    cmp w9, #3
    b.ne 9f
    add x0, sp, #3*VX
    add x1, sp, #VX
    bl _nbtr_iter
    mov x22, #0
1:  add x0, sp, #3*VX
    add x1, sp, #2*VX
    bl _nbtr_next
    cbz w0, 2f
    add x0, sp, #2*VX
    bl _nbtr_num
    str d0, [x21, x22, lsl #3]
    add x22, x22, #1
    cmp x22, #3
    b.lo 1b
2:  cmp x22, #3
    b.ne 9f
    mov w9, #1
    str w9, [x21, #AN_HAS]
9:  LEAVE
; _aly_read(x19 EN*, x20 const NV *compound): entity_nbt.rs 2922
FN _aly_read
    ENTER 6*VX
    add x0, x19, #EN_STACK
    bl _item_clear
    ldr w22, [x19, #AL_BITS]        ; /data changes one that dances: it goes on
    and w22, w22, #AB_JUKE
    movi v0.2d, #0
    STPO q0, q0, x19, AL_LIKED
    str wzr, [x19, #AL_NOTECD]
    str w22, [x19, #AL_BITS]
    str wzr, [x19, #AL_PICK]
    str xzr, [x19, #AL_TTL]
    GETV 0, root, "Inventory"
    cmp w0, #TAG_LIST
    b.ne 2f
    add x0, sp, #3*VX
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #3*VX
    add x1, sp, #VX
    bl _nbtr_next
    cbz w0, 2f
    stp xzr, xzr, [sp, #2*VX]
    stp xzr, xzr, [sp, #2*VX+16]
    add x0, sp, #2*VX
    add x1, sp, #VX
    bl _item_nbt_read
    cbz w0, 1b
    add x1, sp, #2*VX
    bl Ladd
    add x0, sp, #2*VX
    bl _item_clear
    b 1b
2:  CSTR x2, "DuplicationCooldown"
    bl _aw_num
    str w0, [x19, #AL_DUP]
    ldr x9, [x19, #EN_AI]
    cbz x9, 4f
    add x23, x9, #AI_USER
    GETV 0, root, "listener"
    cmp w0, #TAG_COMPOUND
    b.ne 4f
    mov x1, sp
    add x21, x23, #AU_CUR
    bl Lrdnote
    ldr w9, [x21, #AN_HAS]
    str w9, [x23, #AU_RELOAD]
    str wzr, [x23, #AU_TRAVEL]
    GETV 1, 0, "event_delay"
    cmp w0, #3                      ; TAG_INT
    b.ne 3f
    add x0, sp, #VX
    bl _nbtr_int
    cmp w0, #0
    csel w0, w0, wzr, gt
    str w0, [x23, #AU_TRAVEL]
3:  GETV 1, 0, "selector"
    cmp w0, #TAG_COMPOUND
    b.ne 4f
    add x1, sp, #VX
    add x21, x23, #AU_CAND
    bl Lrdnote
    mov x9, #-1
    str x9, [x23, #AU_CTICK]
    GETV 2, 1, "tick"
    cmp w0, #4                      ; TAG_LONG
    b.ne 4f
    add x0, sp, #2*VX
    bl _nbtr_int
    str x0, [x23, #AU_CTICK]
4:  GETV 0, root, "Brain"
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    GETV 1, 0, "memories"
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    GETV 2, 1, "minecraft:liked_player"
    cbz w0, 6f
    orr w22, w22, #AB_LIKED
    mov x9, #1
    STPO xzr, x9, x19, AL_LIKED
    cmp w0, #TAG_COMPOUND
    b.ne 6f
    add x0, sp, #2*VX
    CSTR x1, "value"
    add x2, x19, #AL_LIKED
    bl _awater_uuid_read
    GETV 3, 2, "ttl"
    cmp w0, #4                      ; whole numbers only
    b.hi 6f
    cbz w0, 6f
    add x0, sp, #3*VX
    bl _nbtr_int
    MOV64 x9, 0x7fffffffffffffff    ; MemorySlot.NEVER_EXPIRE
    cmp x0, x9
    b.eq 6f
    bic x0, x0, x0, asr #63
    add x0, x0, #1
    str x0, [x19, #AL_TTL]
6:  GETV 2, 1, "minecraft:liked_noteblock_cooldown_ticks"
    cmp w0, #TAG_COMPOUND
    b.ne 7f
    GETV 3, 2, "value"
    cbz w0, 7f
    add x0, sp, #3*VX
    bl _nbtr_int
    str w0, [x19, #AL_NOTECD]
7:  GETV 2, 1, "minecraft:item_pickup_cooldown_ticks"
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    GETV 3, 2, "value"
    cbz w0, 8f
    add x0, sp, #3*VX
    bl _nbtr_int
    bic w0, w0, w0, asr #31
    add w0, w0, #1
    str w0, [x19, #AL_PICK]
8:  GETV 2, 1, "minecraft:liked_noteblock"
    cmp w0, #TAG_COMPOUND
    b.ne 85f
    GETV 3, 2, "value"
    cmp w0, #TAG_COMPOUND
    b.ne 85f
    GETV 4, 3, "pos"
    ldr w9, [sp, #4*VX+NV_COUNT]
    cmp w0, #11                     ; TAG_INT_ARRAY
    ccmp w9, #3, #0, eq
    b.ne 85f
    ldr x9, [sp, #4*VX]
    ldr x10, [x9]
    ldr w11, [x9, #8]
    rev32 x10, x10
    rev w11, w11
    str x10, [sp, #5*VX]
    ldr w10, [sp, #5*VX]
    ldr w12, [sp, #5*VX+4]
    STPO w10, w12, x19, AL_NOTE
    str w11, [x19, #AL_NOTE+8]
    orr w22, w22, #AB_NOTE
    GETV 4, 3, "dimension"
    cbz w0, 85f
    orr w22, w22, #(3<<8)           ; a dimension this game does not have
    add x0, sp, #4*VX
    add x1, sp, #5*VX
    mov x2, #VX
    bl _nbtr_str
    tbnz w0, #31, 85f
    ADR x0, Ldims
    add x1, sp, #5*VX
    bl _aw_whichis
    tbnz w0, #31, 85f
    bfi w22, w0, #8, #8
85: str w22, [x19, #AL_BITS]
9:  LEAVE
