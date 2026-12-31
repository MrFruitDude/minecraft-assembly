; animal_water.s over the real entities, goals, paths, items and data pack:
;   python3 test/animal_water_ref.py
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1" TN=animal_water tools/t.sh animal_water animal_land_ops \
;     animal_water_brain animal_water_axolotl animal_water_dolphin animal_water_frog animal_water_allay animal_water_nautilus animal_land \
;     animal_land_goat passive nbt rng jmath json pack entity ../test/stub_piston itement item loot player blocks aicore path ray ../test/stub_passive
; H: the numbers of Horizon's own tests (pufferfish_sound_tests.rs, pufferfish_sting_tests.rs, countdown_tests.rs,
; school_tests.rs, spawn_group_variant_tests.rs). The packs come from test/animal_water_ref.py.
.set AWATER_DEFS_ONLY, 1
.include "test.inc"
.include "parity.inc"
.include "../animal_water.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.include "../../test/animal_water_help.inc"

.text
FN _main
    ENTER 64
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP animal_water: no data pack"
    bl _puts
    b Ldone
1:  bl setup
    bl packs
    bl puffing
    bl stinging
    bl squid
    bl flopping
    bl idle_order
    bl schools
    bl swimming
    bl buckets
    bl saving
    bl dying
Ldone:
    CSTR x0, "animal_water"
    bl _t_done
    LEAVE

; ---------------------------------------------------------------- spawning
packs:
    ENTER 32
    CSTR x0, "build/t_animal_water/final.bin"
    ADR x1, recn
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP packs: run test/animal_water_ref.py"
    bl _puts
    LEAVE
1:  mov x19, x0
    ADR x9, recn
    ldr x20, [x9]
    mov x9, #48
    udiv x20, x20, x9
    mov w21, #0
2:  add w9, w21, w21, lsl #1
    add x22, x19, w9, uxtw #4       ; the record
    ldr w23, [x22, #8]
    cbnz w23, 3f                    ; the first of a pack
    ADR x9, pack4
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ADR x0, _stub_level
    bl _ent_clear
    ADR x0, _stub_level
    add x0, x0, #LVL_RNG
    ldr w1, [x22, #4]
    bl _lr_seed
3:  AT DHALF, D1, DHALF
    ldr w9, [x22]
    CSTR x0, "minecraft:tropical_fish"
    CSTR x10, "minecraft:pufferfish"
    cmp w9, #1
    csel x0, x10, x0, eq
    CSTR x10, "minecraft:glow_squid"
    csel x0, x10, x0, hi
    bl spawn
    mov x24, x0
    ldr x9, [x24, #EN_AI]
    ldr d8, [x9, #AI_FOLLOW]
    ADR x1, _stub_level
    mov w2, #0
    ADR x3, pack4
    CKCALL _awater_finalize_g
    ldr x0, [x24, #W_FOLLOW]
    ldr x9, [x22, #32]
    cmp x0, x9
    cset w0, eq
    CHECK "follow range bonus", x21
    ldr w0, [x24, #W_DFLAGS]
    ubfx w0, w0, #1, #1
    ldr w9, [x22, #12]
    and w9, w9, #1
    cmp w0, w9
    cset w0, eq
    CHECK "left hand", x21
    ldr w0, [x24, #W_AGE]
    ldr w9, [x22, #20]
    cmp w0, w9
    cset w0, eq
    CHECK "age", x21
    ADR x9, _stub_level
    ldr x0, [x9, #LVL_RNG]
    ldr x9, [x22, #40]
    cmp x0, x9
    cset w0, eq
    CHECK "level random after it", x21
    ldr w9, [x22]
    cbnz w9, 5f
    add x9, x24, #TF_SHAPE
    ldp w0, w1, [x9]
    ldp w2, w3, [x9, #TF_DYE-TF_SHAPE]
    orr w0, w0, w3, lsl #8
    orr w0, w0, w1, lsl #16
    orr w0, w0, w2, lsl #24
    ldr w9, [x22, #16]
    cmp w0, w9
    cset w0, eq
    CHECK "looks", x21
    mov x0, x24
    CKCALL _awater_alone
    ldr w9, [x22, #12]
    ubfx w9, w9, #1, #1
    cmp w0, w9
    cset w0, eq
    CHECK "alone", x21
    ldr x0, [x24, #EN_AI]
    add x0, x0, #UA_LEADER
    bl _ai_who
    cmp x0, #0
    cset w0, ne
    ldr w9, [x22, #12]
    ubfx w9, w9, #2, #1
    cmp w0, w9
    cset w0, eq
    CHECK "leader", x21
5:  add w21, w21, #1
    cmp w21, w20
    b.lo 2b
    EQ w21, 768, "all of them"
    mov x0, x19
    bl _rt_free
    LEAVE

; ---------------------------------------------------------------- pufferfish
puffing:
    ENTER 32
    ; H: one tick at the thresholds: counter, counter2, state -> state, with the voice's pitch, silent or not
    mov w0, #0
    bl tank
    ADR x25, Lpuffs
1:  ldr w9, [x25]
    tbnz w9, #31, 2f
    mov w26, #0
3:  bl quiet
    SPAWN x19, pufferfish, DHALF, 0x4034000000000000, DHALF
    ldp w9, w10, [x25]
    ldr w11, [x25, #8]
    str w9, [x19, #PU_INFLATE]
    str w10, [x19, #PU_DEFLATE]
    str w11, [x19, #PU_STATE]
    cbz w26, 4f
    ldr w9, [x19, #E_PF]
    mov w10, #PF_SILENT
    orr w9, w9, w10
    str w9, [x19, #E_PF]
4:  add x0, x19, #EN_RNG
    bl pitch
    fmov s8, s0
    ldr x9, [x0]
    str x9, [sp]
    mov x0, x19
    ldr w9, [x19, #EN_TYPE]
    ADR x10, _ent_g
    bl puffonly
    ldr w0, [x19, #PU_STATE]
    ldr w9, [x25, #12]
    cmp w0, w9
    cset w0, eq
    CHECK "the state moves (H)", x26
    ADR x9, _stub_sounds
    ldr w0, [x9]
    eor w0, w0, w26
    EQ w0, 1, "one sound, or none (H)"
    cbnz w26, 5f
    bl lastpitch
    fcmp s0, s8
    cset w0, eq
    CHECK "at the voice's pitch (H)", #0
5:  ldr x0, [x19, #EN_RNG]
    ldr x9, [sp]
    cmp x0, x9
    cset w0, eq
    CHECK "two draws either way (H)", x26
    add w26, w26, #1
    cmp w26, #2
    b.lo 3b
    add x25, x25, #16
    b 1b
2:  ; a player beside it: small, then half after a tick, whole after 40 more; its box grows with it
    mov w0, #1
    bl tank
    SPAWN x19, pufferfish, DHALF, 0x4008000000000000, DHALF
    NOAI x19, 1
    ldr s8, [x19, #EN_WIDTH]
    NOAI x19, 0
    AT 0x3ff8000000000000, 0x4008000000000000, DHALF
    mov w0, #0
    bl playerat
    ALL 3
    IS x19, PU_STATE, 1, "it puffs up at a player"
    ldr x9, [x19, #EN_AI]
    mov x0, x19
    GOT x1, _gl_puff
    bl _ai_goal_running
    EQ w0, 1, "its goal runs"
    SPAWN x21, pufferfish, 0xc014000000000000, 0x4008000000000000, 0xc014000000000000
    ALL 5
    IS x21, PU_STATE, 0, "one farther away does not"
    ; a spectator and a creative player leave it calm (H), its tank mates too, a zombie does not
    .irp who, 1, 2, 3, 4
    mov w0, #1
    bl tank
    SPAWN x19, pufferfish, DHALF, 0x4008000000000000, DHALF
    .if \who < 3
    AT DHALF, 0x4008000000000000, DHALF
    .if \who == 1
    mov w0, #TIF_SPECTATOR
    .else
    mov w0, #TIF_CREATIVE
    .endif
    bl playerat
    .endif
    .if \who == 3
    SPAWN x21, cod, 0x3ff8000000000000, 0x4008000000000000, DHALF
    .endif
    .if \who == 4
    SPAWN x21, zombie, 0x3ff8000000000000, 0x4000000000000000, DHALF
    .endif
    ALL 4
    ldr w0, [x19, #PU_STATE]
    .if \who == 4
    EQ w0, 1, "a zombie puffs it up", \who
    .else
    EQ w0, 0, "stays small", \who
    .endif
    .endr
    LEAVE
puffonly:                           ; x0: Pufferfish.tick alone
    stp x29, x30, [sp, #-16]!
    mov x29, sp
ADR x9, _awater_puff_tick
    blr x9
    ldp x29, x30, [sp], #16
    ret
.section __DATA,__const
.p2align 2
Lpuffs: .long 1, 0, 0, 1
    .long 41, 0, 1, 2
    .long 0, 61, 2, 1
    .long 0, 101, 1, 0
    .long -1
.text
.p2align 2

; H: state 1 stings a zombie for 2, state 2 for 3, with poison of 60 ticks a state; small ones and tank mates nothing
stinging:
    ENTER
    mov w21, #0
1:  mov w0, #0
    bl tank
    SPAWN x19, pufferfish
    str w21, [x19, #PU_STATE]
    SPAWN x22, zombie, D1, D1, DHALF
    SPAWN x23, cod, D1, D1, D1
    ldr s8, [x23, #EN_HEALTH]
    mov x0, x19
    CKCALL _awater_sting
    ldr s0, [x22, #EN_MAXHP]
    ldr s1, [x22, #EN_HEALTH]
    fsub s0, s0, s1
    fcvtps w0, s0                   ; the zombie's own armour of 2 takes 4 and 2 percent off
    add w9, w21, #1
    cmp w21, #0
    csel w9, w9, wzr, ne
    cmp w0, w9
    cset w0, eq
    CHECK "the sting's damage (H)", x21
    ldr s1, [x23, #EN_HEALTH]
    fcmp s1, s8
    cset w0, eq
    CHECK "none for a cod (H)", x21
    CSTR x0, "minecraft:entity.puffer_fish.sting"
    bl heard
    cmp w21, #0
    cset w9, ne
    cmp w0, w9
    cset w0, eq
    CHECK "the sting's sound", x21
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:poison"
    bl _reg_find
    mov w1, w0
    mov x0, x22
    bl _ent_effect
    cmp w21, #0
    csinv w9, wzr, wzr, ne
    cmp w0, w9
    cset w0, eq
    CHECK "and poison", x21
    add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    ; the player: damage 1 + state, poison 60 a state; not as a spectator, not two blocks away
    mov w0, #0
    bl tank
    ADR x9, phurt
    stp xzr, xzr, [x9]
    SPAWN x19, pufferfish
    PUT x19, PU_STATE, 2
    AT DHALF, D1, DHALF
    mov w0, #TIF_SPECTATOR
    bl playerat
    CKCALL _awater_player
    ADR x9, phurt
    ldr w0, [x9]
    EQ w0, 0, "a spectator is not stung"
    AT 0x400c000000000000, D1, DHALF
    mov w0, #0
    bl playerat
    CKCALL _awater_player
    ADR x9, phurt
    ldr w0, [x9]
    EQ w0, 0, "nor one three blocks away"
    AT 0x3ff8000000000000, D1, DHALF
    mov w0, #0
    bl playerat
    CKCALL _awater_player
    ADR x19, phurt
    ldr w0, [x19]
    EQ w0, 1, "but one beside it"
    ldr w0, [x19, #4]
    EQ w0, 0x40400000, "for three"
    ldr w0, [x19, #8]
    EQ w0, 120, "and 120 ticks of poison"
    LEAVE

; ---------------------------------------------------------------- glow squid
squid:
    ENTER 32
    ; H: the dark timer runs with and without AI and never below; one glowing spark a tick, none without AI
    mov w22, #0
1:  mov w0, #1
    bl tank
    ADR x9, glows
    str xzr, [x9]
    SPAWN x19, glow_squid, DHALF, 0x4008000000000000, DHALF
    SPAWN x21, glow_squid, 0x4010000000000000, 0x4008000000000000, DHALF
    PUT x19, GS_DARK, 40
    PUT x21, GS_DARK, -2
    cbz w22, 2f
    NOAI x19, 1
    NOAI x21, 1
2:  ALL 10
    IS x19, GS_DARK, 30, "the dark timer (H)"
    IS x21, GS_DARK, -2, "one that does not run (H)"
    ADR x9, glows
    ldr w0, [x9]
    cmp w22, #0
    mov w10, #20
    csel w10, w10, wzr, eq
    cmp w0, w10
    cset w0, eq
    CHECK "sparks (H)", x22
    add w22, w22, #1
    cmp w22, #2
    b.lo 1b
    ; hit by somebody: 30 drops of ink, dark for 100 ticks; by nobody: hurtServer answers no
    bl quiet
    SPAWN x23, zombie, 0x4014000000000000, D1, DHALF
    mov x0, x19
    mov w1, #0
    fmov s0, #1.0
    mov x2, #0
    CKCALL _awater_hurt
    EQ w0, 0, "a hit by nobody"
    ADR x9, glows
    ldr w0, [x9, #4]
    EQ w0, 0, "leaves no ink"
    SPAWN x19, glow_squid, DHALF, 0x4008000000000000, DHALF
    mov x0, x19
    mov w1, #0
    fmov s0, #1.0
    mov x2, x23
    CKCALL _awater_hurt
    EQ w0, 1, "a hit by a zombie"
    IS x19, GS_DARK, 100, "puts out its light"
    ADR x9, glows
    ldr w0, [x9, #4]
    EQ w0, 30, "with thirty drops of ink"
    CSTR x0, "minecraft:entity.glow_squid.squirt"
    bl heard
    EQ w0, 1, "and a squirt"
    ; it swims: a minute later it is somewhere else and still in the water
    ALL 600
    ldp d0, d1, [x19, #EN_POS]
    fmov d2, #0.5
    fsub d0, d0, d2
    fmul d0, d0, d0
    ldr d3, [x19, #EN_POS+16]
    fsub d3, d3, d2
    fmul d3, d3, d3
    fadd d0, d0, d3
    fmov d2, #0.25
    fcmp d0, d2
    cset w0, gt
    CHECK "it swims about", #0
    ldr w0, [x19, #EN_FLAGS]
    mov w9, #(EF2_ALIVE | EF2_INWATER)
    and w0, w0, w9
    EQ w0, EF2_ALIVE | EF2_INWATER, "alive, in the water"
    ; young ones: half the size, and they grow up
    mov x0, x19
    mov w1, #-3
    CKCALL _awater_set_age
    IS x19, EN_WIDTH, 0x3f000000, "a young one is half a block wide"
    ALL 4
    IS x19, EN_WIDTH, 0x3f4ccccd, "and grows up"
    IS x19, W_AGE, 0, "at the age of 0"
    LEAVE

; Horizon's ai.rs finish_base_tick: the draw of 1000 for the idle call comes after the damage of the base tick, and only while alive.
; A burning fish without AI: two floats for the pitch of its cry and its clock starts again at -120, then the draw, which the clock
; counts: -119. One that the fire kills cries, draws no more and its clock stands still
idle_order:
    ENTER 32
    mov w22, #0
1:  mov w0, #0
    bl tank
    SPAWN x19, tropical_fish
    NOAI x19, 1
    mov w9, #20
    str w9, [x19, #EN_FIRE]
    add x0, x19, #EN_RNG
    ldp x9, x10, [x0]
    ldp x11, x12, [x0, #16]
    ADR x0, lrcopy
    stp x9, x10, [x0]
    stp x11, x12, [x0, #16]
    bl _lr_float
    ADR x0, lrcopy
    bl _lr_float
    cbnz w22, 2f
    ADR x0, lrcopy
    mov w1, #1000
    bl _lr_bound
    b 3f
2:  fmov s0, #1.0
    str s0, [x19, #EN_HEALTH]
3:  mov w9, #2000                   ; before the damage it would call for certain
    str w9, [x19, #W_AMB]
    mov x0, x19
    CKCALL _awater_tick
    ldr w0, [x19, #W_AMB]
    mov w9, #-119
    mov w10, #2000
    cmp w22, #0
    csel w9, w9, w10, eq
    cmp w0, w9
    cset w0, eq
    CHECK "its clock after a burn", x22
    ldr x0, [x19, #EN_RNG]
    ADR x9, lrcopy
    ldr x9, [x9]
    cmp x0, x9
    cset w0, eq
    CHECK "the idle draw comes after the burn, and not from the dead", x22
    add w22, w22, #1
    cmp w22, #2
    b.lo 1b
    LEAVE

; H: the hop of a fish on land: x and z from two floats (none below 0.003), up by (double)0.4f, its sound at volume 1
flopping:
    ENTER 32
    .irp who, tropical_fish, pufferfish
    mov w0, #0
    bl tank
    SPAWN x19, \who
    NOAI x19, 1
    BITS x19, EF2_GROUND | EF2_VCOLLIDE
    NOBITS x19, EF2_INWATER
    add x0, x19, #EN_RNG
    ldp x9, x10, [x0]
    ldp x11, x12, [x0, #16]
    ADR x0, lrcopy
    stp x9, x10, [x0]
    stp x11, x12, [x0, #16]
    bl _lr_float
    bl hop
    fmov d8, d0
    ADR x0, lrcopy
    bl _lr_float
    bl hop
    fmov d9, d0
    mov x0, x19
    CKCALL _awater_flop
    ldr d0, [x19, #EN_VEL]
    fcmp d0, d8
    cset w0, eq
    CHECK "\who: x (H)", #0
    ldr d0, [x19, #EN_VEL+16]
    fcmp d0, d9
    cset w0, eq
    CHECK "\who: z (H)", #0
    ldr x0, [x19, #EN_VEL+8]
    MOV64 x9, 0x3fd99999a0000000
    cmp x0, x9
    cset w0, eq
    CHECK "\who: up (H)", #0
    ldr w0, [x19, #EN_FLAGS]
    and w0, w0, #EF2_GROUND
    EQ w0, 0, "\who: off the ground (H)"
    ADR x9, _stub_sounds
    ldr w0, [x9]
    EQ w0, 1, "\who: one sound (H)"
    .endr
    ; and in the game: it jumps about, runs out of air and dies
    SPAWN x19, tropical_fish
    CSTR x0, "minecraft:entity.tropical_fish.flop"
    ALL 100
    CSTR x0, "minecraft:entity.tropical_fish.flop"
    bl heard
    cmp w0, #1
    cset w0, gt
    CHECK "it goes on jumping", #0
    LEAVE
hop:                                ; s0 -> d0
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    MOV32 w9, 0x3d4ccccd
    fmov s1, w9
    fmul s0, s0, s1
    fcvt d0, s0
    fabs d1, d0                         ; aiStep comes after it: what is below 0.003 is none
    FD d2, 0x3f689374bc6a7efa
    fcmp d1, d2
    movi d1, #0
    fcsel d0, d1, d0, mi
    ret

; ---------------------------------------------------------------- schools
schools:
    ENTER 64
    mov w0, #1
    bl tank
    ; ten tropical fish close together: a school of eight, with its leader, and two that have to start another. Where they swim
    ; meanwhile is chance (24 schools had 6 to 9 followers, 7.3 on average), so four schools are counted together
    mov w22, #4
    mov w23, #0
4:  mov w0, #1
    bl tank
    mov w21, #10
1:  scvtf d0, w21
    fmov d1, #0.25
    fmul d0, d0, d1
    fmov d1, #3.0
    fmov d2, #0.5
    CSTR x0, "minecraft:tropical_fish"
    bl spawn
    subs w21, w21, #1
    b.ne 1b
    ALL 260
    bl census
    ; w0 followers in all, w1 the largest count, w2 how many follow a living leader
    cmp w1, #7
    cset w9, ls
    cmp w0, w2
    cset w10, eq
    add w23, w23, w2
    and w0, w9, w10
    CHECK "at most seven to one leader, and it lives", x22
    subs w22, w22, #1
    b.ne 4b
    cmp w23, #22
    cset w0, hs
    CHECK "they find a leader", x23
    ; the leader goes: soon they have another
    ALL 1
    bl census
    mov x0, x3
    bl _ent_remove
    ALL 500
    bl census
    cmp w2, #4
    cset w0, hs
    CHECK "and another one when it is gone", #0
    LEAVE
; census() -> w0 sum of counts, w1 the largest, w2 fish that follow a living one, x3 the one with the most
census:
    ENTER 48+64*8
    mov w9, #-20
    scvtf d0, w9
    fneg d1, d0
    stp d0, d0, [sp]
    stp d0, d1, [sp, #16]
    stp d1, d1, [sp, #32]
    ADR x0, _stub_level
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    mov w19, w0
    add x20, sp, #48
    mov w21, #0
    mov w22, #0
    mov w23, #0
    mov x24, #0
1:  cbz w19, 2f
    ldr x25, [x20], #8
    sub w19, w19, #1
    ldr x26, [x25, #EN_AI]
    cbz x26, 1b
    ldr w9, [x26, #UA_FLOCK]
    add w21, w21, w9
    cmp w9, w22
    csel x24, x25, x24, gt
    csel w22, w9, w22, gt
    add x0, x26, #UA_LEADER
    bl _ai_who
    cmp x0, #0
    cinc w23, w23, ne
    b 1b
2:  mov w0, w21
    mov w1, w22
    mov w2, w23
    mov x3, x24
    LEAVE

; a fish swims: it leaves its place, stays in the water and alive
swimming:
    ENTER
    .irp who, tropical_fish, pufferfish
    mov w0, #1
    bl tank
    SPAWN x19, \who, DHALF, 0x4008000000000000, DHALF
    mov w21, #0
    mov w22, #2000
1:  str wzr, [x19, #EN_NOACTION]    ; as spawn.s does while a player is near: else it rests for good after 100 ticks
    bl tickall
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    fmov d2, #0.5
    fsub d0, d0, d2
    fsub d1, d1, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmov d2, #4.0
    fcmp d0, d2
    cset w9, gt
    orr w21, w21, w9
    subs w22, w22, #1
    b.ne 1b
    EQ w21, 1, "\who swims more than two blocks"
    ldr w0, [x19, #EN_FLAGS]
    mov w9, #(EF2_ALIVE | EF2_INWATER)
    and w0, w0, w9
    EQ w0, EF2_ALIVE | EF2_INWATER, "\who lives in the water"
    .endr
    LEAVE

; ---------------------------------------------------------------- buckets
buckets:
    ENTER 64
    mov w0, #1
    bl tank
    HELD bucket
    SPAWN x19, tropical_fish, DHALF, 0x4008000000000000, DHALF
    bl click
    EQ w0, PR_PASS, "an empty bucket takes no fish"
    HELD water_bucket
    PUT x19, TF_SHAPE, 1            ; a glitter, silver: large, pattern 2, light grey and lime
    PUT x19, TF_PATTERN, 2
    PUT x19, TF_BASE, 8
    PUT x19, TF_DYE, 5
    PUT x19, EN_HEALTH, 0x40000000
    BITS x19, EF2_GLOWING
    bl quiet
    bl click
    EQ w0, PR_SWAPPED, "one with water does"
    CSTR x0, "minecraft:item.bucket.fill_fish"
    bl heard
    EQ w0, 1, "with its sound"
    ldr w0, [x19, #EN_FLAGS]
    ubfx w0, w0, #15, #1
    EQ w0, 1, "the fish is gone"
    ISBUCKET tropical_fish_bucket
    TEXTIS "minecraft:tropical_fish/pattern", "glitter", "its pattern"
    TEXTIS "minecraft:tropical_fish/base_color", "light_gray", "its colour"
    TEXTIS "minecraft:tropical_fish/pattern_color", "lime", "the pattern's colour"
    CSTR x0, "minecraft:tropical_fish"
    bl pour
    mov x21, x0
    IS x21, TF_SHAPE, 1, "poured out: shape"
    IS x21, TF_PATTERN, 2, "pattern"
    IS x21, TF_BASE, 8, "colour"
    IS x21, TF_DYE, 5, "pattern colour"
    IS x21, EN_HEALTH, 0x40000000, "health"
    ldr w0, [x21, #W_BITS]
    and w0, w0, #WB_BUCKET
    EQ w0, WB_BUCKET, "from a bucket"
    ldr w0, [x21, #EN_FLAGS]
    MOV32 w9, (EF2_PERSIST | EF2_GLOWING)
    and w0, w0, w9
    cmp w0, w9
    cset w0, eq
    CHECK "it stays, and glows", #0
    ; the others
    SPAWN x19, pufferfish, DHALF, 0x4008000000000000, DHALF
    PUT x19, PU_STATE, 2
    bl click
    EQ w0, PR_SWAPPED, "a pufferfish"
    ISBUCKET pufferfish_bucket
    CSTR x0, "minecraft:pufferfish"
    bl pour
    ldr w0, [x0, #PU_STATE]
    EQ w0, 0, "comes out small"
    SPAWN x19, cod, DHALF, 0x4008000000000000, DHALF
    PUT x19, EN_HEALTH, 0x3f800000
    bl click
    EQ w0, PR_SWAPPED, "a cod"
    ISBUCKET cod_bucket
    CSTR x0, "minecraft:cod"
    bl pour
    mov x21, x0
    IS x21, EN_HEALTH, F1, "keeps its health"
    ldr w0, [x21, #P_BITS]
    and w0, w0, #PB_BUCKET
    EQ w0, PB_BUCKET, "and is from a bucket"
    .irp size, 0, 1, 2
    SPAWN x19, salmon, DHALF, 0x4008000000000000, DHALF
    mov w9, #\size
    strb w9, [x19, #P_VAR]
    bl click
    ISBUCKET salmon_bucket
    CSTR x0, "minecraft:salmon"
    bl pour
    ldrb w0, [x0, #P_VAR]
    EQ w0, \size, "a salmon keeps its size", \size
    .endr
    SPAWN x19, glow_squid
    ldr w0, [x19, #EN_TYPE]
    bl _animal_ops_of
    ldr x9, [x0, #AO_INTERACT]
    mov w0, #PR_PASS
    cbz x9, 1f
    HELD water_bucket
    bl click
1:  EQ w0, PR_PASS, "no bucket for a glow squid"
    LEAVE

; ---------------------------------------------------------------- saving
saving:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, tropical_fish
    PUT x19, TF_SHAPE, 1
    PUT x19, TF_PATTERN, 5
    PUT x19, TF_BASE, 14
    PUT x19, TF_DYE, 15
    PUT x19, W_BITS, WB_BUCKET
    mov x0, x19
    bl copy
    mov x21, x0
    CSTR x0, "Variant"
    bl savedint
    EQ w0, 0x0f0e0501, "the variant in vanilla's packing"
    .irp off, TF_SHAPE, TF_PATTERN, TF_BASE, TF_DYE, W_BITS
    ldr w9, [x19, #\off]
    ldr w10, [x21, #\off]
    cmp w9, w10
    cset w0, eq
    CHECK "tropical fish saved", #\off
    .endr
    SPAWN x19, pufferfish
    PUT x19, PU_STATE, 1
    mov x0, x19
    bl copy
    mov x21, x0
    IS x21, PU_STATE, 1, "pufferfish saved"
    SPAWN x19, glow_squid
    PUT x19, GS_DARK, 77
    PUT x19, W_FORCED, 5
    mov x0, x19
    mov w1, #-900
    bl _awater_set_age
    mov x0, x19
    bl copy
    mov x21, x0
    IS x21, GS_DARK, 77, "glow squid saved"
    IS x21, W_AGE, -900, "its age"
    IS x21, W_FORCED, 5, "and forced age"
    ldr w0, [x21, #EN_FLAGS]
    ubfx w0, w0, #7, #1
    EQ w0, 1, "a young one"
    LEAVE

; ---------------------------------------------------------------- death
ondeath:                            ; the loot of alive.s, without its context
    ret
dying:
    ENTER
    ; experience: 1 to 3, a young one none
    mov w0, #0
    bl tank
    SPAWN x19, glow_squid
    mov w21, #200
    mov w22, #0
1:  mov x0, x19
    CKCALL _awater_xp
    mov w9, #1
    lsl w9, w9, w0
    orr w22, w22, w9
    subs w21, w21, #1
    b.ne 1b
    EQ w22, 0xe, "one, two or three"
    PUT x19, W_AGE, -5
    mov x0, x19
    CKCALL _awater_xp
    EQ w0, 0, "none for a young one"
    ; a fish out of the water dies within a minute
    SPAWN x19, tropical_fish
    ALL 1200
    ldr s0, [x19, #EN_HEALTH]
    ldr w9, [x19, #EN_FLAGS]
    fcmp s0, #0.0
    cset w0, ls
    ubfx w9, w9, #15, #1
    orr w0, w0, w9
    CHECK "a fish on land dies", #0
    LEAVE
