; src/creaking.s on the real modules of the game: a creaking heart in its trunk and its creaking, from the first to the last tick.
; build/t_creaking/unit.sh builds it with every module but main.s and the files that call creaking.s. The pack is
; build/pack/26.4.1.pack, made from the player's own install.
; Expected values: Horizon's mobs/creaking.rs, mobs/creaking_heart.rs and game/mobs/tests/creaking_heart_events_tests.rs (their tests are
; named where they are used), or the constants named next to the check.
.include "test.inc"
.include "parity.inc"
.set CREAK_DEFS_ONLY, 1
.include "creaking.s"

.set HX, 96                             ; the heart. Its trunk stands on stone at y 63
.set HY, 65
.set HZ, 96
.set MAXSND, 8192
.set OE_VALUE, EN_DATA0                 ; itement.s: an orb, then OE_COUNT
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,heardn,4*MAXSND,3    ; how often each sound was heard
.zerofill __DATA,__bss,nw,64,3
.zerofill __DATA,__bss,root,NV_SIZE,3
.zerofill __DATA,__bss,events,4*128,3       ; and each entity event of a creaking
.text
.p2align 2
.macro CMD text
    CSTR x0, "/\text"
    CKCALL _gc_line
.endm
.macro RUN n
    mov w0, #\n
    bl run
.endm
.macro LOOK yaw                             ; the player turns
    mov w9, #\yaw
    scvtf s0, w9
    ADR x9, pl
    str s0, [x9, #PL_YAW]
    str wzr, [x9, #PL_PITCH]
.endm
.macro HEARD name                           ; w0 = how often since the last HUSH
    CSTR x0, "minecraft:\name"
    bl _snd_find
    ADR x9, heardn
    ldr w0, [x9, w0, uxtw #2]
.endm
.macro IS a, b, name, idx=wzr
    cmp \a, \b
    mov w15, \idx
    cset w0, eq
    CHECK "\name", x15
.endm
.macro SEEN name, idx                       ; CHECK with a w register
    mov w15, \idx
    CHECK "\name", x15
.endm
hush:
    ADR x0, heardn
    mov w1, #(4*MAXSND)
    mov x9, x0
1:  str wzr, [x9], #4
    subs w1, w1, #4
    b.ne 1b
    ADR x9, events
    mov w1, #128
2:  str wzr, [x9], #4
    subs w1, w1, #1
    b.ne 2b
    ret
heard:                                      ; (LVL*, w1 sound)
    cmp w1, #MAXSND
    b.hs 1f
    ADR x9, heardn
    ldr w10, [x9, w1, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w1, uxtw #2]
1:  ret
shown:                                      ; _passive_event_fn(EN*, w1 event)
    cmp w1, #128
    b.hs 1f
    ADR x9, events
    ldr w10, [x9, w1, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w1, uxtw #2]
1:  ret
wrong:                                      ; what a command complains about
    MOV32 w9, 0xff5555
    cmp w1, w9
    b.ne 1f
    ENTER 16
    str x0, [sp]
    CSTR x0, "      a command says: %s\n"
    bl _printf
    LEAVE
1:  ret
run:                                        ; (w0 ticks)
    ENTER
    mov w19, w0
1:  ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    CKCALL _lvl_tick
    ADR x0, _lvl_main
    CKCALL _bg_tick
    CKCALL _sv_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
; orbs() -> w0 the experience that lies about
orbs:
    ENTER 16
    str xzr, [sp]
    CSTR x0, "minecraft:experience_orb"
    bl _ent_find
    str w0, [sp, #8]
    ADR x0, _lvl_main
    ADR x1, 1f
    mov x2, sp
    bl _ent_each
    ldr w0, [sp]
    LEAVE
1:  ldr w9, [x0, #EN_TYPE]
    ldp w10, w11, [x1]
    ldr w11, [x1, #8]
    cmp w9, w11
    b.ne 2f
    ldr w9, [x0, #OE_VALUE]
    ldr w12, [x0, #OE_VALUE+4]              ; how many of them it stands for
    madd w10, w9, w12, w10
    str w10, [x1]
2:  ret
; creaks() -> x0 a creaking that is not removed, or 0; w1 how many
creaks:
    ENTER 16
    stp xzr, xzr, [sp]
    ADR x0, _lvl_main
    ADR x1, 1f
    mov x2, sp
    bl _ent_each
    ldp x0, x1, [sp]
    LEAVE
1:  ldr w9, [x0, #EN_TYPE]
    CRI w10, CR_TYPE
    cmp w9, w10
    b.ne 2f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 2f
    ldr x9, [x1, #8]
    add x9, x9, #1
    stp x0, x9, [x1]
2:  ret
; untilone(w0 ticks at most) -> x0 the creaking or 0, w1 how many ticks
untilone:
    ENTER
    mov w20, w0
    mov w19, #0
1:  RUN 1
    add w19, w19, #1
    bl creaks
    cbnz x0, 2f
    cmp w19, w20
    b.lt 1b
2:  mov w1, w19
    LEAVE
; untilnone(w0 ticks at most) -> w0 ticks until there was none, 0 = there still is one
untilnone:
    ENTER
    mov w20, w0
    mov w19, #0
1:  RUN 1
    add w19, w19, #1
    bl creaks
    cbz x0, 2f
    cmp w19, w20
    b.lt 1b
    mov w19, #0
2:  mov w0, w19
    LEAVE
; count(w0 block id) -> w0 how many blocks of it are within 4 of the heart
count:
    ENTER
    ADR x28, _bx
    ADR x9, _lvl_main
    str x9, [x28, #BX_LVL]
    mov w27, w0
    mov w26, #0
    mov w20, #(HX-4)
1:  mov w21, #(HY-4)
2:  mov w22, #(HZ-4)
3:  PK x0, w20, w21, w22
    bl _bx_get
    BLKOF w9, w0
    cmp w9, w27
    cinc w26, w26, eq
    add w22, w22, #1
    cmp w22, #(HZ+4)
    b.le 3b
    add w21, w21, #1
    cmp w21, #(HY+4)
    b.le 2b
    add w20, w20, #1
    cmp w20, #(HX+4)
    b.le 1b
    mov w0, w26
    LEAVE
heartstate:                                 ; -> w0 its creaking_heart_state
    ENTER
    ADR x28, _bx
    ADR x9, _lvl_main
    str x9, [x28, #BX_LVL]
    mov w1, #HX
    mov w2, #HY
    mov w3, #HZ
    PK x0, w1, w2, w3
    bl _bx_get
    mov w20, w0
    GP w20, creaking_heart_state
    LEAVE
theheart:                                   ; -> x0 HR* or 0, x1 its BE*
    ENTER
    ADR x0, _lvl_main
    mov w1, #HX
    mov w2, #HY
    mov w3, #HZ
    bl _lvl_be
    mov x1, x0
    cbz x0, 1f
    ldr x0, [x0, #HR_PTR]
1:  LEAVE
signal:
    ADR x0, _lvl_main
    mov w1, #HX
    mov w2, #HY
    mov w3, #HZ
    b _creak_signal

world:                                      ; chunks 2..9, lit, empty
    ENTER
    mov w19, #2
1:  mov w20, #2
2:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _world_insert
    mov w9, #CS_LIT
    str w9, [x21, #CH_STATE]
    MOV32 x0, CH_LIGHT
    add x0, x0, x21
    mov w1, #0xf0
    MOV32 x2, WORLD_H*256
    bl _memset
    mov x0, x21
    bl _chunk_rescan
    add w20, w20, #1
    cmp w20, #9
    b.le 2b
    add w19, w19, #1
    cmp w19, #9
    b.le 1b
    LEAVE
; hit(x0 EN*, x1 damage type name, s0, x2 attacker) -> w0
hit:
    ENTER
    mov x19, x0
    mov x20, x2
    fmov s8, s0
    CSTR x0, "minecraft:damage_type"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, s8
    mov x2, x20
    CKCALL _ent_hurt
    LEAVE
.macro HIT e, name, who
    mov x2, \who
    fmov s0, #2.0
    CSTR x1, "minecraft:\name"
    mov x0, \e
    bl hit
.endm

FN _main                                    ; [SEED]: another draw of the whole run
    ENTER 32
    mov x9, #1
    str x9, [sp, #16]
    cmp w0, #2
    b.lt 1f
    ldr x0, [x1, #8]
    bl _atoi
    str x0, [sp, #16]
1:
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 99f
    bl _jm_init
    bl _sv_init
    cbnz w0, 99f
    mov x0, #0
    bl _bg_init
    bl _bd_reset
    bl _al_init
    bl _land_init
    ADR x9, _al_spawning
    str wzr, [x9]
    bl _ui_open
    bl _book_init
    bl _sb_init
    bl _sb_reset
    ADR x0, pl
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl _player_init
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x9, _lvl_main
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    bl world
    bl _gc_init
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    ADR x9, _gc_say_fn
    ADR x10, wrong
    str x10, [x9]
    ADR x0, pl
    ADR x1, _lvl_main
    bl _gc_enter
    ADR x0, pl
    bl _gm_enter
    ADR x9, _lvl_hooks
    ADR x10, heard
    str x10, [x9, #56]
    ADR x9, _passive_event_fn
    ADR x10, shown
    str x10, [x9]
    ADR x9, cr
    ldr w0, [x9, #CR_READY]
    CHECK "its init ran with the others", #0
    ADR x0, _lvl_main
    add x0, x0, #LVL_RNG
    ldr x1, [sp, #16]
    bl _lr_seed
    CMD "gamerule random_tick_speed 0"
    CMD "gamerule advance_time false"
    CMD "gamerule spawn_mobs true"
    CMD "difficulty normal"
    CMD "time set 18000"
    CMD "fill 80 63 80 112 63 112 minecraft:stone"
    CMD "tp @s 112.5 64 96.5"               ; at the edge of the floor: nothing can appear where he looks
    CMD "gamemode spectator"
    CMD "setblock 96 64 96 minecraft:pale_oak_log[axis=y]"
    CMD "setblock 96 66 96 minecraft:pale_oak_log[axis=y]"
    CMD "setblock 96 65 96 minecraft:creaking_heart[axis=y,creaking_heart_state=awake,natural=true]"
    LOOK -90
    bl heartstate
    IS w0, #HEART_AWAKE, "the heart is there", w0
    bl theheart
    cmp x1, #0
    cset w0, ne
    CHECK "and has its block entity", #0

    ; ---- a_heart_on_a_server_spawns_its_creaking_for_the_player_it_serves
    mov w0, #60
    bl untilone
    IS x0, #0, "none for a spectator"
    CMD "gamemode survival"
    bl hush
    mov w0, #60
    bl untilone
    mov x19, x0
    str w1, [sp]
    cmp x0, #0
    cset w0, ne
    SEEN "a creaking comes", w1
    cbz x19, 98f
    HEARD "block.creaking_heart.spawn"
    IS w0, #1, "and is heard", w0
    HEARD "entity.creaking.spawn"
    IS w0, #1, "itself, too", w0
    ADR x9, events
    ldr w0, [x9, #4*60]
    IS w0, #1, "in a cloud", w0
    ldr x20, [x19, #EN_AI]
    cmp x20, #0
    cset w0, ne
    CHECK "it has a mind", #0
    cbz x20, 98f
    ldr w0, [x20, #CU_BOUND]
    CHECK "and a home", #0
    ldr w9, [x20, #CU_HOME]
    ldr w10, [x20, #CU_HOME+4]
    ldr w11, [x20, #CU_HOME+8]
    cmp w9, #HX
    ccmp w10, w10, #0, eq
    mov w12, #HY
    ccmp w10, w12, #0, eq
    mov w12, #HZ
    ccmp w11, w12, #0, eq
    cset w0, eq
    CHECK "which is the heart", #0
    bl theheart
    mov x21, x0
    cbz x0, 98f
    ldp x9, x10, [x21, #HR_UUID]
    ldp x11, x12, [x19, #EN_UUID]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    CHECK "the heart knows it", #0
    ldr d0, [x19, #EN_POS+8]
    fcvtzs w9, d0
    IS w9, #64, "it stands on the floor", w9
    RUN 60
    bl creaks
    IS w1, #1, "one is enough", w1
    mov x0, x19
    CKCALL _creak_portal
    IS w0, #1, "no portal takes it (only_a_creaking_bound_to_a_heart_is_refused_the_portal)"

    ; ---- the comparator: 15 - floor(min(distance, 32) / 32 * 15). 20 blocks: 15 - 9
    mov w9, #(HX+20)
    scvtf d0, w9
    fmov d1, #0.5
    fadd d0, d0, d1
    mov w9, #HY
    scvtf d1, w9
    ldp x22, x23, [x19, #EN_POS]
    stp d0, d1, [x19, #EN_POS]
    ldr x24, [x19, #EN_POS+16]
    mov w9, #HZ
    scvtf d0, w9
    fmov d1, #0.5
    fadd d0, d0, d1
    str d0, [x19, #EN_POS+16]
    bl theheart
    mov x0, x1
    CKCALL _creak_be_tick
    stp x22, x23, [x19, #EN_POS]
    str x24, [x19, #EN_POS+16]
    bl signal
    IS w0, #6, "the signal 20 blocks away", w0

    ; ---- its brain: nobody looks, it wanders. A look wakes it: any_player_looking_at_a_creaking_freezes_it
    ldr w0, [x20, #CU_ACTIVE]
    IS w0, #0, "asleep while nobody looks"
    CMD "tp @e[type=creaking] 106.5 64 96.5"
    RUN 25                                  ; its sensor finds him once a second
    CMD "tp @e[type=creaking] 106.5 64 96.5"
    LOOK 90
    bl hush
    RUN 2
    ldr w0, [x20, #CU_ACTIVE]
    CHECK "a look wakes it", #0
    ldr w0, [x20, #CU_FROZEN]
    CHECK "and stops it", #0
    HEARD "entity.creaking.activate"
    IS w0, #1, "heard once", w0
    HEARD "entity.creaking.freeze"
    IS w0, #1, "it freezes", w0
    ldr w9, [x19, #DR_FLAGS]
    ubfx w0, w9, #DRF_ANGRY, #1
    CHECK "its eyes glow", #0
    mov x0, x19
    CKCALL _creak_data
    IS w0, #2, "as a server tells it: not moving, active", w0
    RUN 3                                   ; it has come to rest
    ldr d8, [x19, #EN_POS]
    ldr d9, [x19, #EN_POS+16]
    RUN 40
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    fcmp d0, d8
    fccmp d1, d9, #0, eq
    cset w0, eq
    CHECK "it stands still for two seconds", #0
    LOOK -90
    ; while it stands there it means to stroll to whom it looks at (SetWalkTargetFromLookTarget, speed 0.3), and MoveToTargetSink
    ; keeps that speed until he is more than two blocks from where he was. Its idle time ends with the first of these ticks
    bl hush
    RUN 2
    CMD "tp @s 112.5 64 91.5"
    RUN 28
    HEARD "entity.creaking.unfreeze"
    IS w0, #1, "it goes on when he looks away", w0
    ldr d0, [x19, #EN_POS]
    fmov d1, #1.0
    fadd d8, d8, d1
    fcmp d0, d8
    cset w0, gt
    CHECK "towards him", #0
    ldr w0, [x20, #CU_ACTIVE]
    CHECK "still awake", #0
    RUN 100
    HEARD "entity.creaking.attack"
    cmp w0, #0
    cset w9, gt
    mov w10, w0
    mov w0, w9
    SEEN "and hits him", w10
    ADR x9, events
    ldr w0, [x9, #4*4]
    cmp w0, #1
    cset w0, ge
    CHECK "with its arms", #0
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fmov s1, #20.0
    fcmp s0, s1
    cset w0, mi
    CHECK "it hurts", #0
    CMD "gamemode creative"                 ; canAttack is false now: deactivate
    bl hush
    RUN 3
    ldr w0, [x20, #CU_ACTIVE]
    IS w0, #0, "asleep again, he cannot be hurt"
    HEARD "entity.creaking.deactivate"
    IS w0, #1, "heard", w0
    CMD "gamemode survival"

    ; ---- a_hurt_creaking..., melee_hit_completes_creaking_heart_reaction_before_tick, each_resin_clump_posts_block_place
    bl hush
    ldr s8, [x19, #EN_HEALTH]
    HIT x19, on_fire, #0
    IS w0, #0, "fire is nothing to it"
    ldr w0, [x20, #CU_INV]
    IS w0, #0, "no flash for fire", w0
    HIT x19, player_attack, #1
    IS w0, #0, "nor is a blow"
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, s8
    cset w0, eq
    CHECK "it keeps its health", #0
    ldr w0, [x20, #CU_INV]
    IS w0, #8, "it flashes (INVULNERABILITY_TICKS)", w0
    ADR x9, events
    ldr w0, [x9, #4*66]
    IS w0, #1, "event 66", w0
    HEARD "entity.creaking.sway"
    IS w0, #1, "it sways", w0
    HEARD "block.resin.place"
    sub w9, w0, #2
    mov w10, w0
    cmp w9, #1
    cset w0, ls
    SEEN "two or three times resin", w10
    CRI w9, CR_CLUMP
    ADR x28, _bx
    BLKOF w0, w9
    bl count
    sub w9, w0, #1
    mov w10, w0
    cmp w9, #2
    cset w0, ls
    SEEN "on the trunk", w10
    bl theheart
    ldr w0, [x0, #HR_EMIT]
    IS w0, #100, "trails for five seconds", w0
    HIT x19, player_attack, #1
    ldr w0, [x20, #CU_INV]
    IS w0, #8, "not again while it flashes", w0
    ADR x9, events
    ldr w0, [x9, #4*66]
    IS w0, #1, "event 66 once", w0
    RUN 12
    HEARD "entity.creaking.sway"
    IS w0, #1, "the next ticks do not repeat it", w0
    HIT x19, on_fire, #1
    ldr w0, [x20, #CU_INV]
    IS w0, #0, "fire is nothing to it, whoever lit it", w0
    HIT x19, generic, #0                    ; "the remembered player is still responsible for a hit with no entities of its own"
    ldr w0, [x20, #CU_INV]
    IS w0, #8, "he is remembered", w0
    HEARD "block.creaking_heart.hurt"
    cmp w0, #1
    cset w0, ge
    CHECK "the heart is heard", #0
    RUN 100
    bl theheart
    ldr w0, [x0, #HR_EMIT]
    IS w0, #0, "the trails end", w0
    bl hush
    HIT x19, generic, #0                    ; heart_hurt_requires_a_living_direct_projectile_or_responsible_player
    ldr w0, [x20, #CU_INV]
    IS w0, #0, "nobody did it: nothing", w0
    HIT x19, trident, #0                    ; a_trident_starts_a_heart_bound_creaking_invulnerability_animation
    ldr w0, [x20, #CU_INV]
    IS w0, #8, "a trident does", w0
    HEARD "block.resin.place"
    IS w0, #0, "no resin for it", w0
    bl hush
    fmov s0, #20.0                          ; the creaking of Horizon's tests has 20, one of the game 1
    str s0, [x19, #EN_HEALTH]
    HIT x19, out_of_world, #0               ; a_heart_bound_creaking_sways_when_a_blow_gets_through
    IS w0, #1, "the void hurts it"
    HEARD "entity.creaking.sway"
    IS w0, #1, "it sways then", w0

    ; ---- saved and read again: the heart finds it by its UUID
    bl theheart
    mov x21, x1
    mov x0, x21
    CKCALL _creak_be_save
    ldr x0, [x21, #BE_RAW]
    cmp x0, #0
    cset w0, ne
    CHECK "the heart is saved", #0
    mov x0, x21
    CKCALL _creak_be_free
    ldr x0, [x21, #HR_PTR]
    IS x0, #0, "its record is gone"
    RUN 60
    bl creaks
    mov x22, x0
    IS w1, #1, "read again: the same creaking", w1
    IS x22, x19, "really"
    bl theheart
    ldr w9, [x0, #HR_ID]
    ldr w10, [x19, #EN_ID]
    IS w9, w10, "found by its UUID", w9

    ; ---- its own save: home_pos, and only one with a heart has it
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    ADR x1, nw
    CKCALL _creaking_write
    ADR x0, nw
    bl _nbtw_end
    ADR x9, nw
    ldp x1, x2, [x9]
    ADR x0, root
    bl _nbtr_root
    IS w0, #1, "its save can be read"
    ldr w22, [x20, #CU_HOME+4]
    str wzr, [x20, #CU_BOUND]
    str wzr, [x20, #CU_HOME+4]
    mov x0, x19
    ADR x1, root
    CKCALL _creaking_read
    ldr w0, [x20, #CU_BOUND]
    IS w0, #1, "bound when it is read", w0
    ldr w9, [x20, #CU_HOME]
    ldr w10, [x20, #CU_HOME+4]
    ldr w11, [x20, #CU_HOME+8]
    mov w12, #HX
    cmp w9, w12
    mov w12, #HY
    ccmp w10, w12, #0, eq
    mov w12, #HZ
    ccmp w11, w12, #0, eq
    cset w0, eq
    CHECK "to the same heart", #0

    ; ---- day: it goes, and the heart sleeps
    CMD "tp @s 111.5 64 111.5"
    CMD "time set 1000"
    bl hush
    mov w0, #30
    bl untilnone
    cmp w0, #0
    mov w10, w0
    cset w0, ne
    SEEN "gone by day", w10
    HEARD "entity.creaking.death"
    IS w0, #1, "it falls apart", w0
    bl heartstate
    IS w0, #HEART_DORMANT, "the heart is dormant", w0
    bl signal
    RUN 2
    bl signal
    IS w0, #0, "no signal", w0

    ; ---- night again. The heart is broken by hand: it twitches for 45 ticks
    CMD "time set 18000"
    mov w0, #200
    bl untilone
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "another one the next night", #0
    cbz x19, 98f
    ldr x20, [x19, #EN_AI]
    bl hush
    mov w0, #HX
    mov w1, #HY
    mov w2, #HZ
    mov w3, #0
    CKCALL _bg_break
    ldr w0, [x20, #CU_TEAR]
    CHECK "broken: it dies", #0
    bl orbs                                 ; creaking_heart_broken_by: 20 to 24, one that grew by itself
    sub w9, w0, #20
    mov w10, w0
    cmp w9, #4
    cset w0, ls
    SEEN "experience", w10
    HEARD "entity.creaking.twitch"
    IS w0, #1, "twitching", w0
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    cset w0, eq
    CHECK "with no health", #0
    RUN 44
    bl creaks
    IS w1, #1, "it is there for 45 ticks", w1
    mov w0, #3
    bl untilnone
    IS w0, #2, "TWITCH_DEATH_DURATION: gone in the 46th", w0
    HEARD "entity.creaking.death"
    IS w0, #1, "it falls apart, too", w0

    ; ---- the heart's block is replaced: gone at once
    CMD "setblock 96 65 96 minecraft:creaking_heart[axis=y,creaking_heart_state=awake]"
    mov w0, #200
    bl untilone
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "a third one", #0
    CMD "setblock 96 65 96 minecraft:stone"
    bl creaks
    IS w1, #0, "gone with its heart", w1

    ; ---- a_player_a_server_serves_gets_stuck_in_the_protector
    CMD "setblock 96 65 96 minecraft:creaking_heart[axis=y,creaking_heart_state=awake]"
    CMD "gamemode creative"
    CMD "tp @s 100.5 64 100.5"
    mov w0, #200
    bl untilone
    mov x19, x0
    mov w20, #0                             ; ticks since the first check that found him
    mov w22, #0
1:  bl creaks
    cbz x0, 2f
    CMD "tp @e[type=creaking] 100.5 64 100.5"
    ldr x9, [x19, #EN_AI]
    ldr w9, [x9, #CU_STUCK]
    cmp w9, #0
    cinc w20, w20, ne
    RUN 1
    add w22, w22, #1
    cmp w22, #300
    b.lt 1b
2:  cmp w20, #87                            ; four times 22 to 26 ticks (ticker from 20 + nextInt(5) to -1)
    cset w0, hs
    cmp w20, #105
    csel w0, w0, wzr, ls
    SEEN "a player inside it: gone at the fifth check", w20
    CMD "setblock 96 65 96 minecraft:stone"
    RUN 1

    ; ---- a_creaking_with_no_heart_hurts_like_a_monster
    CMD "gamemode survival"
    CMD "summon minecraft:creaking 100.5 64 96.5"
    bl creaks
    mov x19, x0
    IS w1, #1, "one that was summoned", w1
    cbz x19, 98f
    mov x0, x19
    CKCALL _creak_portal
    IS w0, #0, "a portal takes it"
    bl hush
    fmov s0, #20.0
    str s0, [x19, #EN_HEALTH]
    HIT x19, player_attack, #1
    IS w0, #1, "a blow hurts it"
    HEARD "entity.hostile.hurt"
    IS w0, #1, "like a monster", w0
    HEARD "entity.creaking.sway"
    IS w0, #0, "no sway", w0
    CMD "kill @e[type=creaking]"
    RUN 25                                  ; as every other mob: gone after 20 ticks
    bl creaks
    IS w1, #0, "it dies like one", w1
    ; one that is bound to a place without a heart dies at once (Creaking.tick, isHeartBound's protection)
    CMD "summon minecraft:creaking 100.5 64 96.5 {home_pos:[I;90,65,90]}"
    bl creaks
    mov x19, x0
    IS w1, #1, "summoned with a home", w1
    cbz x19, 98f
    ldr x20, [x19, #EN_AI]
    cbz x20, 97f
    ldr w0, [x20, #CU_BOUND]
    IS w0, #1, "it has one", w0
    RUN 1
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #EF2_ALIVE
    IS w9, #0, "no heart there: it dies", w9
97:
    ; ---- an_allied_player_neither_freezes_nor_activates_a_creaking
    RUN 25
    CMD "setblock 96 65 96 minecraft:creaking_heart[axis=y,creaking_heart_state=awake,natural=true]"
    CMD "tp @s 112.5 64 96.5"
    LOOK -90
    mov w0, #200
    bl untilone
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "a fourth one", #0
    cbz x19, 98f
    ldr x20, [x19, #EN_AI]
    CMD "team add friends"
    CMD "team join friends @s"
    CMD "team join friends @e[type=creaking]"
    CMD "tp @e[type=creaking] 106.5 64 96.5"
    RUN 25                                  ; its sensor finds him once a second
    CMD "tp @e[type=creaking] 106.5 64 96.5"
    LOOK 90
    RUN 3
    ldr w0, [x20, #CU_ACTIVE]
    IS w0, #0, "a friend's look does not wake it", w0
    ldr w0, [x20, #CU_FROZEN]
    IS w0, #0, "nor stop it", w0
    CMD "team leave @s"
    CMD "tp @e[type=creaking] 106.5 64 96.5"
    RUN 3
    ldr w0, [x20, #CU_ACTIVE]
    CHECK "a stranger's does", #0
    LOOK -90

    ; ---- in creative mode: it twitches as well, without experience
    CMD "kill @e[type=experience_orb]"
    RUN 2
    mov w0, #HX
    mov w1, #HY
    mov w2, #HZ
    mov w3, #1
    CKCALL _bg_break
    ldr w0, [x20, #CU_TEAR]
    CHECK "broken in creative mode: it dies", #0
    bl orbs
    IS w0, #0, "no experience for that", w0
    RUN 47

    ; ---- blown up (CreakingHeartBlock.onExplosionHit): by nobody, then by a player
    CMD "setblock 96 65 96 minecraft:creaking_heart[axis=y,creaking_heart_state=awake,natural=true]"
    mov w0, #200
    bl untilone
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "a fifth one", #0
    cbz x19, 98f
    ldr x20, [x19, #EN_AI]
    CMD "tp @s 111.5 64 111.5"
    CMD "tp @e[type=creaking] 84.5 64 84.5"
    CMD "summon minecraft:tnt 97.5 65 96.5 {fuse:1s}"
    RUN 3
    ldr w0, [x20, #CU_TEAR]
    CHECK "blown up: it dies", #0
    HEARD "entity.creaking.twitch"
    cmp w0, #1
    cset w0, ge
    CHECK "twitching, not at once", #0
    bl orbs
    IS w0, #0, "nobody did it: no experience", w0
    RUN 47
    CMD "fill 80 63 80 112 63 112 minecraft:stone"
    CMD "setblock 96 64 96 minecraft:pale_oak_log[axis=y]"
    CMD "setblock 96 66 96 minecraft:pale_oak_log[axis=y]"
    CMD "setblock 96 65 96 minecraft:creaking_heart[axis=y,creaking_heart_state=awake,natural=true]"
    mov w0, #200
    bl untilone
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "a sixth one", #0
    cbz x19, 98f
    ldr x20, [x19, #EN_AI]
    GOT x9, _xpl_blast                      ; as explode.s says it for a blast of the player's
    mov w10, #1
    str w10, [x9]
    GOT x9, _xpl_who
    mov x10, #1
    str x10, [x9]
    CMD "setblock 96 65 96 minecraft:air"
    GOT x9, _xpl_blast
    str wzr, [x9]
    ldr w0, [x20, #CU_TEAR]
    CHECK "a player's blast: it dies", #0
    bl orbs
    sub w9, w0, #20
    mov w10, w0
    cmp w9, #4
    cset w0, ls
    SEEN "and he gets experience", w10
98: CSTR x0, "creaking"
    bl _t_done
    LEAVE
99: CSTR x0, "SKIP  no pack\n"
    bl _printf
    mov w0, #0
    LEAVE
