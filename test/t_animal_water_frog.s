; animal_water_frog.s over the real entities, paths, items and data pack, with the goat's leap (animal_land_goat.s):
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1" TN=animal_water_frog tools/t.sh animal_water animal_land_ops \
;     animal_water_brain animal_water_axolotl animal_water_dolphin animal_water_frog animal_water_allay animal_water_nautilus animal_land \
;     animal_land_goat passive nbt rng jmath json pack entity ../test/stub_piston itement item loot player blocks aicore path ray ../test/stub_passive
; What is wanted is arithmetic from frog.rs, goals.rs and living.rs; which biome gives which colour is the game's own table.
.set AWATER_DEFS_ONLY, 1
.include "test.inc"
.include "parity.inc"
.include "../animal_water.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.include "../../test/animal_water_help.inc"

.set VAR, EN_DATA0
.set LEAPS, EN_DATA0+4
.set CROAKS, EN_DATA0+8
.set TONGUE, EN_DATA0+12
.set FLOATS, EN_DATA0+16
.set COOL, W_U
.set PREG, W_U+4
.set GLIDE, W_U+16
.set NEAR, AI_USER+24
.set UNR, AI_USER+56
.set LAYS, AI_USER+4
.set D2, 0x4000000000000000
.set D3, 0x4008000000000000
.set F10, 0x41200000
.zerofill __DATA,__bss,gslot,160,3
.zerofill __DATA,__bss,biome,8,3
.zerofill __DATA,__bss,orbs,16,3
.zerofill __DATA,__bss,events,8,3
.zerofill __DATA,__bss,box6,48,3
.zerofill __DATA,__bss,found,64,3
.text
.macro GO goal, member, params=0
    ADR x9, \goal
    ldr x9, [x9, #\member]
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    ADR x2, gslot+GS_STATE
.ifc \params,0
    mov x3, #0
.else
    ADR x3, \params
.endif
    blr x9
.endm
.macro FRESH
    ADR x9, gslot
    mov w10, #20
8:  str xzr, [x9], #8
    subs w10, w10, #1
    b.ne 8b
.endm
.macro COUNT sym, v, name
    ADR x9, \sym
    ldr w0, [x9]
    EQ w0, \v, "\name"
.endm
.macro AIS off, want, name          ; a word of x19's AI
    ldr x9, [x19, #EN_AI]
    MOV32 w10, \off
    ldr w0, [x9, x10]
    EQ w0, \want, "\name"
.endm
.macro SOUNDS n, snd, name
    CSTR x0, "minecraft:entity.frog.\snd"
    bl heard
    EQ w0, \n, "\name"
.endm
.macro BLOCK name, x, y, z
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov w4, w0
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w5, #0
    bl _lvl_set
.endm
.macro ISBLOCK name, x, y, z, what
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl _lvl_get
    mov w20, w0
    CSTR x0, "minecraft:\name"
    bl _st_find
    cmp w0, w20
    cset w0, eq
    CHECK "\what", #0
.endm

FN _main
    ENTER 64
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP animal_water_frog: no data pack"
    bl _puts
    b Ldone
1:  bl setup
    ADR x9, _passive_orb_fn
    ADR x10, onorb
    str x10, [x9]
    ADR x9, _passive_event_fn
    ADR x10, onevent
    str x10, [x9]
    ADR x9, _passive_biome_fn
    ADR x10, onbiome
    str x10, [x9]
    ADR x9, _passive_mob_drops
    mov w10, #1
    str w10, [x9]
    bl body
    bl colours
    bl cooling
    bl croaks
    bl steps
    bl water
    bl food
    bl tongues
    bl far
    bl shore
    bl lays
    bl leaps
    bl loves
    bl keeping
Ldone:
    CSTR x0, "animal_water_frog"
    bl _t_done
    LEAVE
onorb:
    ADR x9, orbs
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
onevent:
    ADR x9, events
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
onbiome:
    ADR x9, biome
    ldr w0, [x9]
    ret

body:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, frog
    IS x19, EN_WIDTH, 0x3f000000, "half a block wide"
    IS x19, EN_WIDTH+4, 0x3f000000, "and high"
    IS x19, EN_HEALTH, F10, "ten health"
    AIS AI_MALUS+4*PT_FIRE, 0xbf800000, "it does not walk into fire"
    AIS AI_MALUS+4*PT_NEARFIRE, 0x41800000, "nor near it"
    AIS AI_MALUS+4*PT_WATER, 0x40800000, "land rather than water"
    AIS AI_MALUS+4*PT_TRAPDOOR, 0xbf800000, "no trapdoors"
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
    ldr w0, [x19, #EN_FLAGS]
    ands w0, w0, #EF2_BABY
    cset w0, eq
    CHECK "never a baby", #0
    IS x19, EN_WIDTH, 0x3f000000, "nor small"
    AIS AI_GROWTH, 0, "it may breed"
    mov x0, x19
    bl _awater_xp
    cmp w0, #0
    cset w0, ne
    CHECK "and gives experience", #0
    HELD slime_ball
    bl click
    EQ w0, PR_HANDLED, "that click ends here"
    IS x19, W_AGE, -24000, "it does not grow"
    IS x19, W_LOVE, 0, "nor love"
    ldr w0, [x19, #EN_TYPE]
    bl _animal_ops_of
    ldr x9, [x0, #AO_EGGBABY]
    cmp x9, #0
    cset w0, eq
    CHECK "no young from an egg", #0
    LEAVE

.macro COLOUR where, want
    CSTR x0, "minecraft:worldgen/biome"
    CSTR x1, "minecraft:\where"
    bl _reg_find
    ADR x9, biome
    str w0, [x9]
    mov w20, #\want
    bl colour
.endm
colours:
    ENTER
    COLOUR swamp, 0
    COLOUR mangrove_swamp, 1
    COLOUR jungle, 1
    COLOUR desert, 1
    COLOUR snowy_plains, 2
    COLOUR frozen_river, 2
    COLOUR the_end, 2
    COLOUR lush_caves, 0
    LEAVE
; colour(w20 want): the colour, and what the level draws: one of 1, then 0..40 for the first leap
colour:
    ENTER
    SPAWN x19, frog
    ADR x0, _stub_level+LVL_RNG
    mov w1, #77
    bl _lr_seed
    ADR x9, _stub_level
    ldp x10, x11, [x9, #LVL_RNG]
    ldr x12, [x9, #LVL_RNG+16]
    ADR x0, lrcopy
    stp x10, x11, [x0]
    str x12, [x0, #16]
    bl _lr_double                   ; Mob.finalizeSpawn: two and the hand
    ADR x0, lrcopy
    bl _lr_double
    ADR x0, lrcopy
    bl _lr_float
    ADR x0, lrcopy
    mov w1, #1
    bl _lr_bound
    ADR x0, lrcopy
    mov w1, #41
    bl _lr_bound
    mov w22, w0
    ADR x9, pack4
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    mov x0, x19
    ADR x1, _stub_level
    mov w2, #0
    ADR x3, pack4
    bl _awater_finalize_g
    ldr w0, [x19, #VAR]
    cmp w0, w20
    cset w0, eq
    CHECK "its colour", x20
    ldr w0, [x19, #COOL]
    sub w0, w0, #101                ; one more than the ticks left
    cmp w0, w22
    cset w0, eq
    CHECK "100 to 140 ticks to its first leap, as the level drew", x20
    LEAVE

cooling:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, frog
    PUT x19, COOL, 3
    ADR x9, _frog_ai
    ldr x20, [x9, #SP_CUSTOM]
.irp n, 2, 1, 0, 0                  ; 1 is a cooldown of 0: it still counts for this one tick
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    blr x20
    IS x19, COOL, \n, "cooldown", \n
.endr
    LEAVE

croaks:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, frog
    BITS x19, EF2_GROUND
    mov w21, #0
    mov w22, #64
1:  FRESH                           ; three of four, by its own random
    add x11, x19, #EN_RNG
    ldp x9, x10, [x11]
    ldr x11, [x11, #16]
    ADR x0, lrcopy
    stp x9, x10, [x0]
    str x11, [x0, #16]
    mov w1, #4
    bl _lr_bound
    cmp w0, #0
    cset w23, ne
    GO _gl_frog_croak, GL_USE
    cmp w0, w23
    cinc w21, w21, eq
    subs w22, w22, #1
    b.ne 1b
    EQ w21, 64, "three croaks of four"
    PUT x19, EN_AGE, 40
    GO _gl_frog_croak, GL_START
    IS x19, CROAKS, 41, "it swells"
    GO _gl_frog_croak, GL_USE
    EQ w0, 0, "one at a time"
    mov w22, #0
2:  GO _gl_frog_croak, GL_CONT
    cbz w0, 3f
    GO _gl_frog_croak, GL_TICK
    add w22, w22, #1
    cmp w22, #100
    b.lo 2b
3:  EQ w22, 60, "for 60 ticks"
    GO _gl_frog_croak, GL_STOP
    IS x19, CROAKS, 0, "and stops"
    BITS x19, EF2_INWATER
    mov w22, #20
4:  GO _gl_frog_croak, GL_USE
    cbnz w0, 5f
    subs w22, w22, #1
    b.ne 4b
5:  EQ w22, 0, "never in water"
    LEAVE

steps:                              ; living.rs: 25 times the way, 0.4 of what is missing
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, frog
    NOAI x19, 1
    bl tickall
    MOV64 x9, 0x3f947ae147ae147b    ; 0.02 a tick: half speed
    ldr d0, [x19, #EN_POS]
    fmov d1, x9
    fsub d0, d0, d1
    str d0, [x19, #EN_PREV]
    ldp x9, x10, [x19, #EN_POS+8]
    stp x9, x10, [x19, #EN_PREV+8]
    PUT x19, EN_LIMB, F1
    mov x0, x19
    bl _frog_tick
    PUT x19, EN_LIMB, F10           ; the common rule went first
    str wzr, [x19, #EN_LIMBPSPD]
    mov x0, x19
    bl _frog_post
    ldr s0, [x19, #EN_LIMBSPD]
    MOV32 w9, 0x3e4ccccd            ; 0.2
    fmov s1, w9
    fabd s0, s0, s1
    MOV32 w9, 0x358637bd            ; 1e-6
    fmov s1, w9
    fcmp s0, s1
    cset w0, mi
    CHECK "short steps", #0
    ldr s0, [x19, #EN_LIMB]
    MOV32 w9, 0x3f99999a            ; 1.2
    fmov s1, w9
    fabd s0, s0, s1
    MOV32 w9, 0x358637bd
    fmov s1, w9
    fcmp s0, s1
    cset w0, mi
    CHECK "from where the legs were", #0
    PUT x19, LEAPS, 5
    str wzr, [x19, #EN_LIMBPSPD]
    mov x0, x19
    bl _frog_post
    IS x19, EN_LIMBSPD, 0, "still while it leaps"
    LEAVE

water:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, frog, DHALF, D3, DHALF
    NOAI x19, 1
    bl tickall
    ldr w0, [x19, #FLOATS]
    cmp w0, #0
    cset w0, ne
    CHECK "it floats still", #0
    ldr w20, [x19, #FLOATS]
    bl tickall
    ldr w0, [x19, #FLOATS]
    cmp w0, w20
    cset w0, eq
    CHECK "and goes on", #0
    ; its own drag, no weight
    MOV64 x9, D1
    str x9, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL+16]
    str xzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+8]
    mov x0, x19
    bl _frog_travel
    ldr d0, [x19, #EN_VEL]
    MOV64 x9, 0x3feccccccccccccd    ; 0.9
    fmov x0, d0
    cmp x0, x9
    cset w0, eq
    CHECK "nine tenths of its speed", #0
    ldr x0, [x19, #EN_VEL+8]
    cmp x0, #0
    cset w0, eq
    CHECK "no weight in water", #0
    LEAVE

; look: its sensor, now
look:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x1, [x19, #EN_AI]
    mov w9, #1
    str w9, [x1, #AI_USER]
    str wzr, [x1, #AI_NSEEN]        ; what it saw this tick
    ADR x9, _frog_ai
    ldr x9, [x9, #SP_CUSTOM]
    mov x0, x19
    blr x9
    ldr x0, [x19, #EN_AI]
    add x0, x0, #NEAR
    bl _ai_who
    ldp x29, x30, [sp], #16
    ret
.macro SEES x, name
    bl look
    cmp x0, \x
    cset w0, eq
    CHECK "\name", #0
.endm
food:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, frog
    SEES xzr, "nothing to eat"
    SPAWN x20, slime, 0x4014000000000000
    NOAI x20, 1
    PUT x20, EN_DATA0, 2
    SEES xzr, "too big"
    PUT x20, EN_DATA0, 1
    SEES x20, "a small slime"
    SPAWN x21, magma_cube, D3
    NOAI x21, 1
    PUT x21, EN_DATA0, 1
    SEES x21, "a nearer magma cube"
    BLOCK stone, 2, 1, 0
    BLOCK stone, 2, 2, 0
    BLOCK stone, 2, 1, 1
    BLOCK stone, 2, 2, 1
    BLOCK stone, 2, 1, -1
    BLOCK stone, 2, 2, -1
    SEES xzr, "not through a wall"
    ; ten blocks at most, and not what it could not reach
    mov w0, #0
    bl tank
    SPAWN x19, frog, 0xc01e000000000000
    SPAWN x20, slime, 0x4004000000000000
    NOAI x20, 1
    PUT x20, EN_DATA0, 1
    SEES xzr, "ten blocks are too far"
    MOV64 x9, 0x4003333333333333    ; 9.9
    str x9, [x20, #EN_POS]
    mov x0, x20
    bl _ent_moved
    SEES x20, "less are not"
    ldr x9, [x19, #EN_AI]
    ldr w10, [x20, #EN_ID]
    mov w11, #3
    add x9, x9, #UNR
    stp w10, w11, [x9]
    SEES xzr, "it has given that one up"
    AIS UNR+4, 2, "for a while"
    SEES xzr, "still"
    SEES x20, "and tries again"
    AIS UNR, 0, "that is forgotten"
    LEAVE

tongues:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, frog
    PUT x19, COOL, 100000
    SPAWN x20, slime, 0x4010000000000000
    NOAI x20, 1
    PUT x20, EN_DATA0, 1
    PUT x20, EN_HEALTH, F1
    bl quiet
    mov w21, #0                     ; ticks
    mov w22, #0                     ; when the tongue came out
1:  str wzr, [x19, #EN_NOACTION]    ; as spawn.s does while a player is near
    bl tickall                      ; a stroll begun before it saw the slime comes first (frog.rs: nav.is_done)
    add w21, w21, #1
    cbnz w22, 2f
    ldr w9, [x19, #TONGUE]
    cbz w9, 3f
    mov w22, w21
    ; drawn in: three quarters of a block a tick towards it
    ldr d0, [x20, #EN_VEL]
    ldr d1, [x20, #EN_VEL+16]
    ldr d2, [x19, #EN_POS]
    ldr d3, [x20, #EN_POS]
    fsub d2, d2, d3
    ldr d3, [x19, #EN_POS+16]
    ldr d4, [x20, #EN_POS+16]
    fsub d3, d3, d4
    fmul d0, d0, d2
    fmul d1, d1, d3
    fadd d0, d0, d1
    fcmp d0, #0.0
    cset w0, gt
    CHECK "towards the frog", #0
2:  ldr w9, [x20, #EN_FLAGS]
    MOV32 w10, EF2_REMOVED
    tst w9, w10
    b.ne 4f
3:  cmp w21, #4000
    b.lo 1b
4:  cmp w21, #4000
    cset w0, lo
    CHECK "swallowed", #0
    sub w0, w21, w22
    EQ w0, 7, "seven ticks after the tongue"
    SOUNDS 1, tongue, "tongue"
    SOUNDS 1, eat, "gulp"
    ALL 4
    IS x19, TONGUE, 0, "and done"
    LEAVE

far:                                ; up on a pillar: no path ends near enough
    ENTER
    mov w0, #0
    bl tank
    BLOCK stone, 4, 1, 0
    BLOCK stone, 4, 2, 0
    BLOCK stone, 4, 3, 0
    BLOCK stone, 4, 4, 0
    SPAWN x19, frog
    BITS x19, EF2_GROUND
    SPAWN x20, slime, 0x4012000000000000, 0x4014000000000000
    NOAI x20, 1
    PUT x20, EN_DATA0, 1
    ldr x9, [x19, #EN_AI]
    add x0, x9, #NEAR
    mov x1, x20
    bl _ai_remember
    FRESH
    GO _gl_frog_tongue, GL_USE
    EQ w0, 0, "out of reach"
    ldr w20, [x20, #EN_ID]
    ldr x9, [x19, #EN_AI]
    add x9, x9, #UNR
    ldp w0, w1, [x9]
    cmp w0, w20
    b.eq 1f
    mov w1, #0
1:  EQ w1, 100, "given up for 100 ticks"
    ldr x9, [x19, #EN_AI]
    ldr x0, [x9, #NEAR]
    cmp x0, #0
    cset w0, eq
    CHECK "and forgotten", #0
    ; the sixth pushes the oldest out
    ldr x9, [x19, #EN_AI]
    add x9, x9, #UNR
    mov w10, #901
    mov w11, #50
2:  stp w10, w11, [x9], #8
    add w10, w10, #1
    cmp w10, #906
    b.lo 2b
    SPAWN x20, slime, 0x4012000000000000, 0x4014000000000000
    NOAI x20, 1
    PUT x20, EN_DATA0, 1
    ldr x9, [x19, #EN_AI]
    add x0, x9, #NEAR
    mov x1, x20
    bl _ai_remember
    GO _gl_frog_tongue, GL_USE
    AIS UNR, 902, "the oldest goes"
    AIS UNR+24, 905, "the others stay"
    ldr w20, [x20, #EN_ID]
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #UNR+32]
    cmp w0, w20
    cset w0, eq
    CHECK "the new one last", #0
    LEAVE

shore:                              ; in the middle of the tank, two stones reach out of the water
    ENTER
    mov w0, #1
    bl tank
    BLOCK stone, 3, 6, 0
    BLOCK stone, 0, 6, -2
    SPAWN x19, frog, DHALF, 0x4018000000000000, DHALF
    BITS x19, EF2_INWATER
    ADR x9, _stub_level
    mov w10, #59
    str x10, [x9, #LVL_TIME]
    FRESH
    GO _gl_frog_land, GL_USE
    EQ w0, 0, "every 60 ticks"
    ADR x9, _stub_level
    mov w10, #60
    str x10, [x9, #LVL_TIME]
    GO _gl_frog_land, GL_USE
    EQ w0, 1, "it looks for land"
    ADR x9, gslot+GS_STATE
    ldp w0, w1, [x9, #8]
    ldr w2, [x9, #16]
    add w2, w2, #2
    orr w0, w0, w2
    EQ w0, 0, "the nearer stone"
    ADR x9, gslot+GS_STATE
    ldr w0, [x9, #12]
    EQ w0, 7, "on top of it"
    NOBITS x19, EF2_INWATER
    ADR x9, _stub_level
    mov w10, #600
    str x10, [x9, #LVL_TIME]
    GO _gl_frog_land, GL_USE
    EQ w0, 0, "not on land"
    ; and it gets there by itself
    PUT x19, COOL, 100000
    mov w20, #400
1:  bl tickall
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_INWATER)
    and w9, w9, w10
    cmp w9, #EF2_GROUND
    b.eq 2f
    subs w20, w20, #1
    b.ne 1b
2:  cmp w20, #0
    cset w0, ne
    CHECK "out of the water", #0
    LEAVE

lays:                               ; a floor of stone at y 0 with one water in it, two blocks to the east
    ENTER
    mov w0, #0
    bl tank
    BLOCK water, 3, 0, 0
    BLOCK stone, 3, -1, 0
    SPAWN x19, frog
    PUT x19, COOL, 100000
    PUT x19, PREG, 1
    bl quiet
    ADR x9, _stub_level
    mov w10, #1000
    str x10, [x9, #LVL_TIME]
    mov w20, #0
1:  bl tickall
    add w20, w20, #1
    ldr w9, [x19, #PREG]
    cbz w9, 2f
    cmp w20, #200
    b.lo 1b
2:  IS x19, PREG, 0, "it has laid"
    ISBLOCK frogspawn, 3, 1, 0, "on the water"
    SOUNDS 1, lay_spawn, "a plop"
    AIS LAYS, 0, "that walk is over"
    ; nothing to lay on: it stays as it is
    mov w0, #0
    bl tank
    SPAWN x19, frog
    PUT x19, COOL, 100000
    PUT x19, PREG, 1
    ALL 60
    IS x19, PREG, 1, "no water, no spawn"
    LEAVE

leaps:                              ; stones over a deep pit
    ENTER
    mov w0, #0
    bl tank
    mov w21, #-8
1:  mov w22, #-8
2:  add w9, w21, w22                ; every fourth column, three high
    tst w21, #3
    b.ne 3f
    tst w22, #3
    b.ne 3f
    mov w23, #1
4:  CSTR x0, "minecraft:stone"
    bl _st_find
    mov w4, w0
    ADR x0, _stub_level
    mov w1, w21
    mov w2, w23
    mov w3, w22
    mov w5, #0
    bl _lvl_set
    add w23, w23, #1
    cmp w23, #4
    b.lo 4b
3:  add w22, w22, #1
    cmp w22, #8
    b.le 2b
    add w21, w21, #1
    cmp w21, #8
    b.le 1b
    mov w24, #0                     ; how many leapt
    mov w25, #0                     ; how many landed on another column at the same height
    mov w26, #0                     ; anything wrong in the air
    mov w27, #12
5:  SPAWN x19, frog, DHALF, 0x4010000000000000, DHALF
    PUT x19, COOL, 0
    BITS x19, EF2_GROUND
    bl quiet
    mov w20, #0
6:  bl tickall
    add w20, w20, #1
    ldr w9, [x19, #LEAPS]
    cbnz w9, 7f
    cmp w20, #150
    b.lo 6b
    b 9f
7:  add w24, w24, #1
    ldr w9, [x19, #GLIDE]
    cmp w9, #1
    cinc w26, w26, ne
    ldp d8, d9, [x19, #EN_VEL]
    ldr d10, [x19, #EN_VEL+16]
    mov w20, #0
8:  bl tickall
    add w20, w20, #1
    ldr w9, [x19, #LEAPS]
    cbz w9, 81f
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_HCOLLIDE)
    tst w9, w10
    b.ne 82f
    fcmp d0, d8                     ; nothing slows it, and it falls by 0.08 a tick
    cinc w26, w26, ne
    fcmp d2, d10
    cinc w26, w26, ne
    fsub d3, d9, d1
    MOV64 x9, 0x3fb47ae147ae147b
    fmov d4, x9
    fabd d3, d3, d4
    MOV64 x9, 0x3e112e0be826d695    ; 1e-9
    fmov d4, x9
    fcmp d3, d4
    cinc w26, w26, pl
82: fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    cmp w20, #100
    b.lo 8b
81: ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+8]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d2
    orr w9, w9, w10
    fmov d3, #4.0
    fcmp d1, d3
    ccmp w9, #0, #4, eq
    cinc w25, w25, ne
    ldr w9, [x19, #COOL]            ; 100 to 140 ticks, less this one's count
    sub w9, w9, #100
    cmp w9, #41
    cinc w26, w26, hi
    ldr w9, [x19, #GLIDE]
    cmp w9, #0
    cinc w26, w26, ne
9:  mov x0, x19
    bl _ent_remove
    bl tickall
    subs w27, w27, #1
    b.ne 5b
    cmp w24, #2                     ; half of them want a lily pad, and then a single stone is left to try
    cset w0, ge
    CHECK "it leaps", x24
    cmp w25, w24
    cset w0, eq
    CHECK "onto another stone", x25
    EQ w26, 0, "without drag, then it rests"
    SPAWN x19, frog, DHALF, 0x4010000000000000, DHALF
    BITS x19, EF2_GROUND
    mov w20, #0
    mov w21, #0
10: add w20, w20, #1                ; without a lily pad: it draws all there is, once
    bl search
    ldr w9, [x23, #GS_STATE+8]      ; LJ_CHOSEN
    cmp w9, #0
    cinc w21, w21, ne
    cmp w20, #16
    b.lo 10b
    cmp w21, #4                     ; 8 of 404 places are stones to leap to
    cset w0, lo
    CHECK "hardly ever a stone when it wants a lily pad", x21
    mov w20, #100                   ; what it settles for is the first it drew: a frog without a wish takes that one
    mov w21, #0
    mov w22, #0
13: add w20, w20, #1
    bl search
    ldr w9, [x23, #GS_STATE+8]
    cbz w9, 14f
    add w21, w21, #1
    add x9, x23, #GS_STATE+72
    ldp d8, d9, [x9]
    ldr d10, [x9, #16]
    mov w9, #0
    bl searchw
    add x9, x23, #GS_STATE+72
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fcmp d0, d8
    fccmp d1, d9, #0, eq
    fccmp d2, d10, #0, eq
    cinc w22, w22, eq
14: cmp w20, #700
    b.lo 13b
    cmp w21, #2
    cset w0, hi
    CHECK "enough of them to tell", x21
    cmp w22, w21
    cset w0, eq
    CHECK "the first one passed over", x22
    BLOCK lily_pad, 3, 4, 1
    mov w20, #0
    mov w21, #0
11: add w20, w20, #1
    bl search
    ldr w9, [x23, #GS_STATE+8]
    cbz w9, 12f
    add x9, x23, #GS_STATE+72       ; LJ_LOOK
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmov d3, #3.5
    fmov d4, #5.5
    fmov d5, #1.5
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    cinc w21, w21, eq
12: cmp w20, #16
    b.lo 11b
    EQ w21, 16, "but always the lily pad"
    LEAVE
; search(x19, w20 seed) -> x23 gslot: one look for a place by a frog that wants a lily pad
search:
    mov w9, #1
searchw:                            ; the same, w9 1 when it wants one
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w9, [sp, #16]
    FRESH
    ADR x0, _stub_level+LVL_RNG
    mov w1, w20
    bl _lr_seed
    GO _gl_frog_jump, GL_START
    ADR x23, gslot
    ldr w9, [sp, #16]
    str w9, [x23, #GS_STATE+96]     ; LJ_WANT
    GO _gl_frog_jump, GL_TICK
    ADR x23, gslot
    ldp x29, x30, [sp], #32
    ret

loves:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, frog
    SPAWN x20, frog, D2
    PUT x19, COOL, 100000
    PUT x20, COOL, 100000
    bl quiet
    HELD slime_ball
    bl click
    EQ w0, PR_CONSUMED, "it takes a slime ball"
    SOUNDS 1, eat, "and gulps"
    mov x21, x19
    mov x19, x20
    bl click
    mov x19, x21
    IS x19, W_LOVE, 600, "in love"
    ADR x9, orbs
    str xzr, [x9]
    mov w22, #0
1:  bl tickall
    ldr w9, [x19, #PREG]
    ldr w10, [x20, #PREG]
    adds w23, w9, w10
    b.ne 2f
    add w22, w22, #1
    cmp w22, #300
    b.lo 1b
2:  EQ w23, 1, "one of them will lay"
    COUNT orbs, 1, "experience"
    ADR x9, orbs
    ldr w0, [x9, #4]
    sub w0, w0, #1
    cmp w0, #7
    cset w0, lo
    CHECK "one to seven", #0
    ldr w0, [x19, #W_AGE]
    mov w9, #5990
    sub w0, w0, w9
    cmp w0, #11
    cset w0, lo
    CHECK "they rest", #0
    IS x20, W_LOVE, 0, "love is over"
    ; no third one
    MOV64 x9, 0xc034000000000000
    fmov d0, x9
    fneg d1, d0
    ADR x9, box6
    stp d0, d0, [x9]
    stp d0, d1, [x9, #16]
    stp d1, d1, [x9, #32]
    ADR x0, _stub_level
    ADR x1, box6
    ADR x2, found
    mov w3, #8
    bl _ent_in_box
    EQ w0, 2, "no young"
    LEAVE

keeping:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, frog
    PUT x19, VAR, 2
    PUT x19, PREG, 1
    PUT x19, COOL, 88
    PUT x19, W_AGE, 321
    mov x0, x19
    bl copy
    mov x23, x0
    IS x23, VAR, 2, "saved colour"
    IS x23, PREG, 1, "saved spawn"
    IS x23, COOL, 88, "saved cooldown"
    IS x23, W_AGE, 0, "Horizon leaves its age out"
    ADR x0, found
    ADR x1, nv
    CSTR x2, "variant"
    bl _nbtr_get
    ADR x0, found
    CSTR x1, "minecraft:cold"
    bl _nbtr_is
    CHECK "variant", #0
.irp key, "Age", "AgeLocked", "ForcedAge", "FromBucket"
    ADR x0, found
    ADR x1, nv
    CSTR x2, \key
    bl _nbtr_get
    EQ w0, 0, "a frog saves no such thing"
.endr
    PUT x19, PREG, 0
    PUT x19, COOL, 0
    PUT x19, VAR, 1
    mov x0, x19
    bl copy
    IS x0, PREG, 0, "no spawn"
    mov x0, x19
    bl copy
    IS x0, COOL, 0, "no cooldown"
    LEAVE
