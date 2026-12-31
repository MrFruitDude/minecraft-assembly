; passive.s over test/stub_level.s and test/stub_passive.s, with the real data pack:
;   tools/t.sh passive nbt rng jmath json pack ../test/stub_passive
; The main scenarios once more over the real entities, items and collision (the AI stays a stand-in):
;   ASFLAGS="-Wa,-defsym,REAL_ENTITY=1" tools/t.sh passive nbt rng jmath json pack entity ../test/stub_piston itement \
;     item loot player blocks ../test/stub_passive ../test/stub_world
; and with the real goals and paths too:
;   ASFLAGS="-Wa,-defsym,REAL_ENTITY=1 -Wa,-defsym,REAL_AI=1" tools/t.sh passive nbt rng jmath json pack \
;     entity ../test/stub_piston itement item loot player blocks aicore path ray ../test/stub_passive ../test/stub_world
; Expected numbers marked H come from Horizon's tests (farm.rs, ai.rs, breeding_tests.rs, sheep_dye.rs).
; The others were worked out from the source with an independent java.util.Random in Python.
.set PASSIVE_DEFS_ONLY, 1
.include "test.inc"
.include "parity.inc"
.include "../passive.s"
.set LG_NAVSTOP, 0              ; _stub_log, see stub_passive.s
.set LG_MOVETO, 4
.set LG_MOVEWHO, 8
.set LG_LOOK, 12
.set LG_HURT, 16
.set LG_AMOUNT, 20
.set LG_NAVDONE, 24
.set LG_SKY, 28
.set LG_TO, 32
.set LG_WHO, 64
.set LG_WHOSPD, 72
.set LG_AT, 80
.set LG_HURTWHO, 104
.set LG_HURTBY, 112

.macro EQ w, v, name, idx=0         ; w == v
    MOV32 w9, \v
    cmp \w, w9
    cset w0, eq
    CHECK "\name", #\idx
.endm
.macro EQX x, v, name, idx=0
    MOV64 x9, \v
    cmp \x, x9
    cset w0, eq
    CHECK "\name", #\idx
.endm
.macro LSEED seed
    ADR x0, _stub_level
    add x0, x0, #LVL_RNG
    mov x1, #\seed
    bl _lr_seed
.endm
.macro ESEED e, seed
    add x0, \e, #EN_RNG
    MOV32 w1, \seed
    bl _lr_seed
.endm
; x = a fresh animal at 0.5 1 0.5
.macro SPAWN x, name
    CSTR x0, "minecraft:\name"
    bl spawn
    mov \x, x0
.endm
.macro ITEM w, name, n=1            ; the held stack
    CSTR x0, "minecraft:\name"
    mov w1, #\n
    bl hold
.endm
.macro CLICK e, want, name, idx=0
    mov x0, \e
    ADR x1, held
    ADR x2, _stub_level
    CKCALL _passive_interact
    EQ w0, \want, "\name", \idx
.endm
.macro AGE e, v
    mov x0, \e
    MOV32 w1, \v
    bl _passive_set_age
.endm
; the last recorded sound is this one with this volume
.macro SOUND name, vol, what, idx=0
    CSTR x0, "minecraft:\name"
    MOV32 w1, \vol
    bl lastsound
    CHECK "\what", #\idx
.endm
.set F1, 0x3f800000

.zerofill __DATA,__bss,held,SK_SIZE,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,orb,16,4
.zerofill __DATA,__bss,events,16,4
.text

FN _main
    ENTER 64
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP passive: no data pack"
    bl _puts
    b Ldone
1:  bl _stub_clear
.ifdef REAL_ENTITY
    CSTR x0, "PSEED"                ; the entities' randoms: fixed, or the seed in PSEED for a sweep
    bl _getenv
    mov x9, #1
    cbz x0, 2f
    bl _atoi
    sxtw x9, w0
2:  ADR x10, _ent_g
    str x9, [x10, #G_SEED]
    CKCALL _ent_init
    CKCALL _itement_init
    CKCALL _loot_init
.endif
.ifdef REAL_AI
    CKCALL _ai_init
.endif
    CKCALL _passive_init
.ifndef REAL_ENTITY
    ADR x9, _stub_registered
    ldr w0, [x9]
    EQ w0, 14, "types registered"
.endif
    ADR x9, _passive_orb_fn
    ADR x10, onorb
    str x10, [x9]
    ADR x9, _passive_event_fn
    ADR x10, onevent
    str x10, [x9]
    ADR x9, _passive_player_uuid
    mov x10, #0x1234
    mov x11, #0x5678
    stp x10, x11, [x9]

.ifdef REAL_ENTITY
    bl hurtwait
.endif
.ifdef REAL_AI
    bl minds
    bl deaths
    b Ldone
.endif
.ifdef REAL_ENTITY
    bl live
    bl deaths
    b Ldone
.endif
    bl chicken
    bl colours
    bl shearing
    bl grazing
    bl clicks
    bl feeding
    bl ageing
    bl breeding
    bl spawning
    bl voices
    bl saving
    bl pets
    bl petgoals
    bl late
Ldone:
    CSTR x0, "passive"
    bl _t_done
    LEAVE

; ---------------------------------------------------------------- helpers
spawn:                              ; x0 type name -> EN*
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, #0.5
    fmov d1, #1.0
    fmov d2, #0.5
    bl _ent_spawn
    bl _passive_new
    ldp x29, x30, [sp], #16
    ret
hold:                               ; x0 item name, w1 count
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl _item_find
    ADR x9, held
    ldr w1, [sp, #16]
    stp w0, w1, [x9]
    ldp x29, x30, [sp], #32
    ret
lastsound:                          ; x0 name, w1 volume bits -> 1 when the last sound is that
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl _snd_find
    ADR x9, _stub_sounds
    ldr w10, [x9]
    sub w10, w10, #1
    and w10, w10, #63
    add x9, x9, w10, uxtw #4
    ldp w11, w12, [x9, #16]
    ldr w1, [sp, #16]
    cmp w0, #0
    ccmp w0, w11, #0, ge
    ccmp w1, w12, #0, eq
    cset w0, eq
    ldp x29, x30, [sp], #32
    ret
onorb:                              ; LVL*, w1 amount: remembers it, and how many entities there were
    ADR x9, orb
    ldr w10, [x9]
    add w10, w10, #1
    ADR x11, _stub_used
    ldr w11, [x11]
    stp w10, w1, [x9]
    str w11, [x9, #8]
    ret
onevent:
    ADR x9, events
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
fbits:                              ; [x0 + w1] == w2
    ldr w9, [x0, w1, uxtw]
    cmp w9, w2
    cset w0, eq
    ret
.macro FBITS e, off, v, name, idx=0
    mov x0, \e
    mov w1, #\off
    MOV32 w2, \v
    bl fbits
    CHECK "\name", #\idx
.endm

; ---------------------------------------------------------------- chicken
chicken:
    ENTER
    bl _stub_clear
    ADR x9, _stub_seed
    mov x10, #7
    str x10, [x9]
    SPAWN x19, chicken
    ldr w0, [x19, #U_EGG]
    EQ w0, 8236, "egg timer from the constructor"
    ; the range over 2000 chickens
    mov w20, #2000
    MOV32 w21, 99999
    mov w22, #0
1:  SPAWN x19, chicken
    ldr w9, [x19, #U_EGG]
    cmp w9, w21
    csel w21, w9, w21, lt
    cmp w9, w22
    csel w22, w9, w22, gt
    subs w20, w20, #1
    b.ne 1b
    MOV32 w9, 6000
    cmp w21, w9
    MOV32 w9, 6020
    ccmp w21, w9, #0, ge
    cset w0, le
    CHECK "egg timer at least 6000", x21
    MOV32 w9, 11999
    cmp w22, w9
    MOV32 w9, 11980
    ccmp w22, w9, #8, le
    cset w0, ge
    CHECK "egg timer at most 11999", x22

    ; wings (H: farm.rs chicken tests)
    SPAWN x19, chicken
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    CKCALL _passive_chicken_step
    FBITS x19, U_SPREAD, 0, "ground: no spread"
    FBITS x19, U_FLAP, 0, "ground: no flap"
    ldr w9, [x19, #EN_FLAGS]
    bic w9, w9, #EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    fmov d0, #-1.0
    str d0, [x19, #EN_VEL+8]
    mov x0, x19
    bl _passive_chicken_step
    FBITS x19, U_SPREAD, F1, "air: full spread"
    FBITS x19, U_FLAPPING, 0x3f666666, "air: flapping 0.9"
    FBITS x19, U_FLAP, 0x3fe66666, "air: flap 1.8"
    ldr x0, [x19, #EN_VEL+8]
    EQX x0, 0xbfe3333333333333, "slow fall: 0.6 of the speed"
    mov x0, x19
    bl _passive_chicken_step
    FBITS x19, U_FLAPO, 0x3fe66666, "second tick: old flap"
    FBITS x19, U_SPREADO, F1, "second tick: old spread"
    FBITS x19, U_FLAP, 0x40666666, "second tick: flap 3.6"
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    bl _passive_chicken_step
    FBITS x19, U_SPREAD, 0x3f333333, "landed: spread 0.7"

    ; the egg: constructor's draw, then two floats of pitch, then the next timer
    bl _stub_clear
    ADR x9, _stub_seed
    mov x10, #11
    str x10, [x9]
    SPAWN x19, chicken
    ldr w0, [x19, #U_EGG]
    EQ w0, 6738, "egg timer, seed 11"
    mov w9, #2
    str w9, [x19, #U_EGG]
    mov x0, x19
    bl _passive_chicken_step
    ADR x9, _stub_drops
    ldr w0, [x9]
    EQ w0, 0, "no egg one tick early"
    mov x0, x19
    bl _passive_chicken_step
    ADR x9, _stub_drops
    ldr w0, [x9]
    EQ w0, 1, "one egg"
    ldr w0, [x19, #U_EGG]
    EQ w0, 7155, "next egg timer"
    SOUND "entity.chicken.egg", F1, "egg sound"
    ADR x9, _stub_sounds
    ldr w0, [x9, #24]
    EQ w0, 0x3f875afa, "egg pitch"
    ; brown and blue eggs by variant, none from a chick
    CSTR x0, "minecraft:blue_egg"
    bl _item_find
    mov w20, w0
    mov w9, #2
    strb w9, [x19, #P_VAR]
    mov w9, #1
    str w9, [x19, #U_EGG]
    mov x0, x19
    bl _passive_chicken_step
    ADR x9, _stub_drops
    ldr x9, [x9, #24]
    ldr w9, [x9, #EN_STACK]
    cmp w9, w20
    cset w0, eq
    CHECK "a cold chicken lays blue", #0
    AGE x19, -24000
    mov w9, #1
    str w9, [x19, #U_EGG]
    mov x0, x19
    bl _passive_chicken_step
    ldr w0, [x19, #U_EGG]
    EQ w0, 1, "a chick's timer waits"
    LEAVE

; ---------------------------------------------------------------- natural wool colours
colours:
    ENTER 32
    mov w19, #0
1:  mov x0, sp
    mov w1, #1234
    add w1, w1, w19
    bl _lr_seed
    mov w20, #20000
    mov w21, #0
2:  mov x0, sp
    mov w1, w19
    CKCALL _passive_sheep_color
    mov w9, #31
    madd w21, w21, w9, w0
    subs w20, w20, #1
    b.ne 2b
    ADR x9, want
    ldr w9, [x9, w19, uxtw #2]
    cmp w9, w21
    cset w0, eq
    CHECK "20000 wool colours by climate", x19
    add w19, w19, #1
    cmp w19, #3
    b.lo 1b
    LEAVE
    .p2align 2
want: .long 0xa816bb3b, 0xe4603d45, 0x184f99b1

; ---------------------------------------------------------------- shearing
shearing:
    ENTER
    bl _stub_clear
    SPAWN x19, sheep
    mov w9, #14
    strb w9, [x19, #P_COLOR]
    ESEED x19, 42
    LSEED 99
    ITEM w0, shears
    CLICK x19, PR_TOOL, "shears wear"
    ldr w0, [x19, #P_BITS]
    and w0, w0, #PB_SHEARED
    EQ w0, PB_SHEARED, "sheared"
    ADR x9, _stub_drops
    ldr w0, [x9]
    EQ w0, 2, "two wool from seed 99"
    CSTR x0, "minecraft:red_wool"
    bl _item_find
    ADR x9, _stub_drops
    ldr x20, [x9, #24]              ; the second
    ldr w10, [x20, #EN_STACK]
    cmp w0, w10
    cset w0, eq
    CHECK "red wool", #0
    ldr x0, [x20, #EN_VEL]
    EQX x0, 0x3f9bfbb733333334, "wool velocity x"
    ldr x0, [x20, #EN_VEL+8]
    EQX x0, 0x3fa3a63eb3333334, "wool velocity y"
    ldr x0, [x20, #EN_VEL+16]
    EQX x0, 0xbf94bede00000000, "wool velocity z"
    ldr w0, [x20, #EN_PICKUP]
    EQ w0, 10, "wool pickup delay"
    ldr d0, [x20, #EN_POS+8]
    fmov d1, #2.0
    fcmp d0, d1
    cset w0, eq
    CHECK "wool starts a block up", #0
    ADR x9, _stub_level
    ldr x0, [x9, #LVL_RNG]
    EQX x0, 72790293709003, "level random after shearing"
    ldr x0, [x19, #EN_RNG]
    EQX x0, 25214903879, "player shears leave sheep random alone"
    SOUND "entity.sheep.shear", F1, "shear sound"
    CLICK x19, PR_HANDLED, "shears on a shorn sheep"
    SPAWN x19, sheep
    AGE x19, -24000
    CLICK x19, PR_HANDLED, "shears on a lamb"
    ldr w0, [x19, #P_BITS]
    EQ w0, 0, "the lamb keeps its wool"

    ; First XR draw of (1, 0x6000) gives three wool. Reject the first spawn.
    ; Java Random(42) supplies five f32 draws per successful push, not per attempt.
    bl _stub_clear
    ADR x0, Lwool_xr
    mov x1, #1
    mov x2, #0x6000
    bl _xr_from_state
    SPAWN x19, sheep
    mov w9, #14
    strb w9, [x19, #P_COLOR]
    ESEED x19, 42
    LSEED 99
    ADR x9, _stub_drops
    mov w10, #1
    str w10, [x9, #4]
    mov x0, x19
    ADR x1, Lwool_sequence
    CKCALL _passive_try_shear
    EQ w0, 1, "dispenser shears a grown sheep"
    mov x0, x19
    ADR x1, Lwool_sequence
    CKCALL _passive_try_shear
    EQ w0, 0, "dispenser skips a shorn sheep"
    ADR x20, Lwool_xr
    ldr x0, [x20, #XR_LO]
    EQX x0, 0x2000c00206001, "one dispenser count draw lo"
    ldr x0, [x20, #XR_HI]
    EQX x0, 0x60010000000, "one dispenser count draw hi"
    ADR x9, _stub_level
    ldr x0, [x9, #LVL_RNG]
    EQX x0, 25214903822, "dispenser leaves level random alone"
    ldr x0, [x19, #EN_RNG]
    EQX x0, 25705590736961, "two pushes from sheep random"
    ADR x20, _stub_drops
    ldr w0, [x20]
    EQ w0, 2, "two wool after one failed drop"
    ldr w9, [x20]
    cmp w9, #2
    b.ne 9f
    ldr x20, [x20, #24]
    CSTR x0, "minecraft:red_wool"
    bl _item_find
    ldr w9, [x20, #EN_STACK]
    cmp w0, w9
    cset w0, eq
    CHECK "dispenser drops the sheep's colour", #0
    ldr x0, [x20, #EN_VEL]
    EQX x0, 0x3fb1061ca0000000, "dispenser wool velocity x"
    ldr x0, [x20, #EN_VEL+8]
    EQX x0, 0x3fa21e0d60000000, "dispenser wool velocity y"
    ldr x0, [x20, #EN_VEL+16]
    EQX x0, 0x3fad667940000000, "dispenser wool velocity z"
9:  LEAVE

.zerofill __DATA,__bss,Lwool_xr,XR_SIZE,3
Lwool_sequence:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, "minecraft:shearing/sheep"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "all colours share the parent sequence", #0
    ADR x0, Lwool_xr
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- grass
grazing:
    ENTER
    bl _stub_clear
    CSTR x0, "minecraft:grass_block"
    bl _st_find
    mov w20, w0
    CSTR x0, "minecraft:dirt"
    bl _st_find
    mov w21, w0
    SPAWN x19, sheep
    ESEED x19, 3
    mov x0, x19
    bl trygraze
    EQ w0, -1, "nothing to eat in the air"
    bl grassbelow
    ESEED x19, 3
    mov x0, x19
    bl trygraze
    EQ w0, 311, "one chance in 500, seed 3"
    AGE x19, -24000
    ESEED x19, 3
    mov x0, x19
    bl trygraze
    EQ w0, 61, "one in 25 for a lamb, seed 3"
    AGE x19, 0
    ldr w9, [x19, #P_BITS]
    orr w9, w9, #PB_SHEARED
    str w9, [x19, #P_BITS]
    mov x0, x19
    CKCALL _passive_graze_start
    ADR x9, events
    ldr w0, [x9, #4]
    EQ w0, 10, "entity event 10"
    mov w22, #0
1:  add w22, w22, #1
    mov x0, x19
    CKCALL _passive_graze_tick
    ldr w9, [x19, #P_BITS]
    tbnz w9, #0, 1b
    EQ w22, 18, "wool grows back on goal tick 18"
    bl below
    cmp w0, w21
    cset w0, eq
    CHECK "grass turned to dirt", #0
2:  mov x0, x19
    bl _passive_graze_tick
    add w22, w22, #1
    cbnz w0, 2b
    EQ w22, 20, "20 goal ticks in all"
    ; a lamb grows a minute, not forced
    AGE x19, -24000
    mov x0, x19
    CKCALL _passive_ate
    ldr w0, [x19, #P_AGE]
    EQ w0, -22800, "a lamb grows by 1200"
    ldr w0, [x19, #P_FORCED]
    EQ w0, 0, "eating is not a forced age"
    ; mob griefing off: the wool, not the grass
    bl grassbelow
    AGE x19, 0
    mov w9, #PB_SHEARED
    str w9, [x19, #P_BITS]
    ADR x9, _passive_mob_griefing
    str wzr, [x9]
    mov w9, #3
    str w9, [x19, #U_EAT]
    mov x0, x19
    bl _passive_graze_tick
    ADR x9, _passive_mob_griefing
    mov w10, #1
    str w10, [x9]
    ldr w0, [x19, #P_BITS]
    EQ w0, 0, "griefing off: wool grows"
    bl below
    cmp w0, w20
    cset w0, eq
    CHECK "griefing off: grass stays", #0
    ; a plant at its feet goes first
    CSTR x0, "minecraft:short_grass"
    bl _st_find
    mov w4, w0
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #1
    mov w3, #0
    mov w5, #0
    bl _lvl_set
    mov w9, #3
    str w9, [x19, #U_EAT]
    mov x0, x19
    bl _passive_graze_tick
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #1
    mov w3, #0
    bl _lvl_get
    EQ w0, 0, "short grass eaten"
    bl below
    cmp w0, w20
    cset w0, eq
    CHECK "the block below stays", #0
    LEAVE
trygraze:                           ; x0 -> how many tries failed before the first success, -1 after 2000
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x22, x23, [sp, #16]
    mov x22, x0
    mov w23, #0
1:  mov x0, x22
    CKCALL _passive_graze_try
    cbnz w0, 2f
    add w23, w23, #1
    cmp w23, #2000
    b.lo 1b
    mov w23, #-1
2:  mov w0, w23
    ldp x22, x23, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
grassbelow:                         ; w20 at 0 0 0
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, w20
    mov w5, #0
    b _lvl_set
below:
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #0
    mov w3, #0
    b _lvl_get

; ---------------------------------------------------------------- dye, milk, golden dandelion
clicks:
    ENTER
    bl _stub_clear
    SPAWN x19, sheep                ; H: sheep_dye.rs, a sheep of colour 14
    mov w9, #14
    strb w9, [x19, #P_COLOR]
    ITEM w0, red_dye
    CLICK x19, PR_HANDLED, "the same dye"
    ITEM w0, blue_dye
    CLICK x19, PR_CONSUMED, "another dye"
    ldrb w0, [x19, #P_COLOR]
    EQ w0, 11, "blue now"
    SOUND "item.dye.use", F1, "dye sound"
    AGE x19, -24000
    ITEM w0, lime_dye
    CLICK x19, PR_CONSUMED, "a lamb takes dye"
    AGE x19, 0
    mov w9, #PB_SHEARED
    str w9, [x19, #P_BITS]
    ITEM w0, red_dye
    CLICK x19, PR_PASS, "dye on a shorn sheep"
    ITEM w0, stick
    CLICK x19, PR_PASS, "a stick"
    mov x0, x19
    mov x1, #0
    ADR x2, _stub_level
    bl _passive_interact
    EQ w0, PR_PASS, "an empty hand"

    SPAWN x19, cow
    ITEM w0, bucket
    CLICK x19, PR_SWAPPED, "milking"
    CSTR x0, "minecraft:milk_bucket"
    bl _item_find
    ADR x9, _passive_give
    ldp w10, w11, [x9]
    cmp w0, w10
    ccmp w11, #1, #0, eq
    cset w0, eq
    CHECK "a milk bucket", #0
    SOUND "entity.cow.milk", F1, "milk sound"
    AGE x19, -24000
    CLICK x19, PR_PASS, "no milk from a calf"

    ITEM w0, golden_dandelion       ; the calf stops growing
    AGE x19, -100
    CLICK x19, PR_CONSUMED, "golden dandelion"
    ldr w0, [x19, #P_AGE]
    EQ w0, -24000, "its age starts over"
    ldr w0, [x19, #P_BITS]
    EQ w0, PB_LOCKED, "locked"
    CLICK x19, PR_PASS, "not while the particles run"
    mov w20, #40
1:  mov x0, x19
    bl _passive_age_step
    subs w20, w20, #1
    b.ne 1b
    ldr w0, [x19, #P_AGE]
    EQ w0, -24000, "a locked calf does not grow"
    ITEM w0, wheat
    CLICK x19, PR_HANDLED, "a locked calf takes no food"
    ITEM w0, golden_dandelion
    CLICK x19, PR_CONSUMED, "unlocking"
    ldr w0, [x19, #P_BITS]
    EQ w0, 0, "unlocked"
    LEAVE

; ---------------------------------------------------------------- feeding (H: ai.rs)
.macro FOOD animal, right, wrong
    SPAWN x19, \animal
    ITEM w0, \wrong
    CLICK x19, PR_PASS, "\animal leaves \wrong"
    ITEM w0, \right
    CLICK x19, PR_CONSUMED, "\animal eats \right"
    ldr w0, [x19, #P_LOVE]
    EQ w0, 600, "\animal in love for 600"
    CLICK x19, PR_HANDLED, "\animal is fed already"
    AGE x19, -24000
    str wzr, [x19, #P_LOVE]
    CLICK x19, PR_CONSUMED, "baby \animal eats"
    ldr w0, [x19, #P_AGE]
    EQ w0, -21600, "baby \animal: a tenth faster"
    ldr w0, [x19, #P_FORCED]
    EQ w0, 2400, "baby \animal: forced age"
    AGE x19, 6000
    CLICK x19, PR_HANDLED, "resting \animal takes nothing"
    ldr w0, [x19, #P_AGE]
    EQ w0, 6000, "resting \animal"
.endm
feeding:
    ENTER
    bl _stub_clear
    FOOD pig, carrot, wheat
    FOOD cow, wheat, carrot
    FOOD sheep, wheat, wheat_seeds
    FOOD chicken, wheat_seeds, wheat
    LEAVE

; ---------------------------------------------------------------- growing, resting, love
.macro STEPS e, n
    MOV32 w28, \n
91: mov x0, \e
    bl _passive_age_step
    subs w28, w28, #1
    b.ne 91b
.endm
ageing:
    ENTER
    bl _stub_clear
    SPAWN x19, cow
    ldr w20, [x19, #EN_WIDTH]
    AGE x19, -24000
    FBITS x19, EN_WIDTH, 0x3ee66666, "calf width 0.45"
    FBITS x19, EN_HEIGHT, 0x3f333333, "calf height 0.7"
    STEPS x19, 23999
    ldr w0, [x19, #P_AGE]
    EQ w0, -1, "one tick from grown"
    ldr w0, [x19, #EN_FLAGS]
    EQ w0, EF2_ALIVE | EF2_BABY, "still a calf"
    STEPS x19, 1
    ldr w0, [x19, #EN_FLAGS]
    EQ w0, EF2_ALIVE, "grown after 24000 ticks"
    ldr w9, [x19, #EN_WIDTH]
    cmp w9, w20
    cset w0, eq
    CHECK "grown width", #0
    AGE x19, 6000
    STEPS x19, 5999
    ldr w0, [x19, #P_AGE]
    EQ w0, 1, "breeding pause at 5999"
    STEPS x19, 1
    ldr w0, [x19, #P_AGE]
    EQ w0, 0, "breeding pause is 6000"
    mov w9, #600
    str w9, [x19, #P_LOVE]
    STEPS x19, 599
    ldr w0, [x19, #P_LOVE]
    EQ w0, 1, "love at 599"
    STEPS x19, 1
    ldr w0, [x19, #P_LOVE]
    EQ w0, 0, "love lasts 600"
    ; the last food adds more than the baby had left: what is over becomes a pause
    AGE x19, -100
    str wzr, [x19, #P_FORCED]
    mov x0, x19
    mov w1, #10
    mov w2, #1
    CKCALL _passive_age_up
    ldr w0, [x19, #P_AGE]
    EQ w0, 100, "forced age becomes a pause"
    LEAVE

; ---------------------------------------------------------------- breeding
; w0 colour a, w1 colour b: a lamb of the two -> w0 its colour
lamb:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp w0, w1, [sp, #32]
    SPAWN x19, sheep
    SPAWN x20, sheep
    ldp w0, w1, [sp, #32]
    strb w0, [x19, #P_COLOR]
    strb w1, [x20, #P_COLOR]
    mov x0, x19
    mov x1, x20
    CKCALL _passive_breed
    ldrb w0, [x0, #P_COLOR]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
.macro LAMB a, b, c
    mov w0, #\a
    mov w1, #\b
    bl lamb
    EQ w0, \c, "lamb colour", \a*100+\b
    mov w0, #\b
    mov w1, #\a
    bl lamb
    EQ w0, \c, "lamb colour", \b*100+\a
.endm
breeding:
    ENTER
    bl _stub_clear
    SPAWN x19, cow                  ; H: parent seed 0 with its own variant 1
    SPAWN x20, cow
    mov w9, #1
    strb w9, [x19, #P_VAR]
    mov w9, #600
    str w9, [x19, #P_LOVE]
    str w9, [x20, #P_LOVE]
    ESEED x19, 0
    ADR x9, orb
    str wzr, [x9]
    ADR x9, _stub_used
    ldr w22, [x9]
    mov x0, x19
    mov x1, x20
    CKCALL _passive_breed
    mov x21, x0
    ldrb w0, [x21, #P_VAR]
    EQ w0, 1, "calf variant (H)"
    ldr w0, [x21, #P_AGE]
    EQ w0, -24000, "calf age"
    ldr w0, [x19, #P_AGE]
    EQ w0, 6000, "parent rests 6000 (H)"
    ldr w0, [x20, #P_AGE]
    EQ w0, 6000, "partner rests 6000 (H)"
    ldr w0, [x19, #P_LOVE]
    EQ w0, 0, "parent's love is over"
    ldr w0, [x20, #P_LOVE]
    EQ w0, 0, "partner's love is over"
    ldr x0, [x19, #EN_RNG]
    EQX x0, 234029835660143, "parent random (H)"
    ADR x9, orb
    ldr w0, [x9]
    EQ w0, 1, "one orb"
    ADR x9, orb
    ldr w9, [x9, #8]
    cmp w9, w22
    cset w0, eq
    CHECK "the orb comes before the calf", #0

    .irp k, 0, 1                    ; H: wolves, seeds 42 and 4096
    SPAWN x19, wolf
    SPAWN x20, wolf
    mov w9, #1
    strb w9, [x19, #P_VAR]
    mov w9, #2
    strb w9, [x20, #P_VAR]
    .if \k
    ESEED x19, 4096
    .else
    ESEED x19, 42
    .endif
    mov x0, x19
    mov x1, x20
    bl _passive_breed
    ldrb w0, [x0, #P_VAR]
    EQ w0, 1+\k, "pup coat (H)", \k
    ADR x9, orb
    ldr w0, [x9, #4]
    EQ w0, 7-4*\k, "pup experience (H)", \k
    add x0, x19, #EN_RNG
    bl _lr_int
    .if \k
    EQ w0, 1387017903, "wolf random after (H)", \k
    .else
    EQ w0, 205897768, "wolf random after (H)", \k
    .endif
    .endr

    ; H: two horses, seed 42
    SPAWN x19, horse
    SPAWN x20, horse
    mov w9, #1
    strb w9, [x19, #P_VAR]
    strb w9, [x19, #P_VAR2]
    mov w9, #2
    strb w9, [x20, #P_VAR]
    strb w9, [x20, #P_VAR2]
    fmov s0, #20.0
    str s0, [x19, #EN_MAXHP]
    fmov s0, #28.0
    str s0, [x20, #EN_MAXHP]
    MOV64 x9, 0x3fc999999999999a    ; 0.2 and 0.3
    str x9, [x19, #U_SPEED]
    MOV64 x9, 0x3fd3333333333333
    str x9, [x20, #U_SPEED]
    fmov d0, #0.5
    str d0, [x19, #U_JUMP]
    MOV64 x9, 0x3feccccccccccccd    ; 0.9
    str x9, [x20, #U_JUMP]
    ESEED x19, 42
    mov x0, x19
    mov x1, x20
    bl _passive_breed
    mov x21, x0
    ldrb w0, [x21, #P_VAR]
    EQ w0, 5, "foal coat (H)"
    ldrb w0, [x21, #P_VAR2]
    EQ w0, 2, "foal markings (H)"
    ldr d0, [x21, #U_JUMP]
    ADR x9, foal
    ldp d1, d2, [x9]
    fcmp d0, d1
    cset w0, eq
    CHECK "foal jump (H)", #0
    ldr d0, [x21, #U_SPEED]
    ADR x9, foal
    ldr d2, [x9, #8]
    fcmp d0, d2
    cset w0, eq
    CHECK "foal speed (H)", #0
    ldr s0, [x21, #EN_MAXHP]
    ADR x9, foal
    ldr d1, [x9, #16]
    fcvt s1, d1
    fcmp s0, s1
    cset w0, eq
    CHECK "foal health (H)", #0
    ADR x9, orb
    ldr w0, [x9, #4]
    EQ w0, 2, "foal experience (H)"
    .rept 3                         ; Horizon reads it after that tick's healing and grazing draws
    add x0, x19, #EN_RNG
    bl _lr_int
    .endr
    EQ w0, -1074144810, "horse random after (H)"

    ; lambs: the nine two-dye recipes, either way round, and the level's coin for the rest
    LAMB 14, 4, 1                   ; red yellow orange
    LAMB 11, 0, 3                   ; blue white light blue
    LAMB 13, 0, 5                   ; green white lime
    LAMB 14, 0, 6                   ; red white pink
    LAMB 15, 0, 7                   ; black white gray
    LAMB 7, 0, 8                    ; gray white light gray
    LAMB 11, 13, 9                  ; blue green cyan
    LAMB 11, 14, 10                 ; blue red purple
    LAMB 10, 6, 2                   ; purple pink magenta
    LSEED 42                        ; nextBoolean: true, then false (java.util.Random 42)
    mov w0, #12
    mov w1, #15
    bl lamb
    EQ w0, 12, "coin: the parent's"
    mov w0, #12
    mov w1, #15
    bl lamb
    EQ w0, 15, "coin: the partner's"

    ; no experience and no draw with mob drops off
    SPAWN x19, sheep
    SPAWN x20, sheep
    ldr x22, [x19, #EN_RNG]
    ADR x9, _passive_mob_drops
    str wzr, [x9]
    ADR x9, orb
    str wzr, [x9]
    mov x0, x19
    mov x1, x20
    bl _passive_breed
    ADR x9, _passive_mob_drops
    mov w10, #1
    str w10, [x9]
    ADR x9, orb
    ldr w9, [x9]
    ldr x10, [x19, #EN_RNG]
    cmp x10, x22
    ccmp w9, #0, #0, eq
    cset w0, eq
    CHECK "mob drops off: no orb, no draw", #0
    LEAVE
    .p2align 3
foal: .double 0.5886834847817017, 0.3030804447968077, 24.8238468170166

; ---------------------------------------------------------------- natural spawning
spawning:
    ENTER 32
    bl _stub_clear
    SPAWN x19, cow
    LSEED 5
    mov x0, x19
    ADR x1, _stub_level
    mov w2, #0
    CKCALL _passive_finalize
    ldrb w0, [x19, #P_SND]
    EQ w0, 0, "cow voice, level seed 5"
    ldr x0, [x19, #P_FOLLOW]
    EQX x0, 0xbfa78f2ca752c1a7, "follow range bonus"
    ADR x9, _stub_level
    ldr x0, [x9, #LVL_RNG]
    EQX x0, 129995617654041, "cow: level random after"
    SPAWN x19, sheep
    LSEED 5
    mov x0, x19
    ADR x1, _stub_level
    mov w2, #0
    bl _passive_finalize
    ldrb w0, [x19, #P_COLOR]
    EQ w0, 0, "sheep colour, level seed 5"
    ADR x9, _stub_level
    ldr x0, [x9, #LVL_RNG]
    EQX x0, 129995617654041, "sheep: level random after"
    ; one herd of 400 pigs: 5 in 100 are babies, never the first
    LSEED 77
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w20, #0
    mov w21, #0
1:  SPAWN x19, pig
    mov x0, x19
    ADR x1, _stub_level
    mov w2, #0
    mov x3, sp
    CKCALL _passive_finalize_g
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #7, #1
    add w21, w21, w9
    add w20, w20, #1
    cmp w20, #400
    b.lo 1b
    EQ w21, 21, "babies in a herd of 400"
    ADR x9, _stub_level
    ldr x0, [x9, #LVL_RNG]
    EQX x0, 1184868528073, "herd: level random after"
    ; biomes decide the coat
    ADR x9, _passive_biome_fn
    ADR x10, biome
    str x10, [x9]
    .irp k, 0, 1, 2
    CSTR x0, "minecraft:plains"
    .if \k == 1
    CSTR x0, "minecraft:savanna"
    .endif
    .if \k == 2
    CSTR x0, "minecraft:snowy_plains"
    .endif
    bl _biome_find
    ADR x9, where
    str w0, [x9]
    SPAWN x19, pig
    mov x0, x19
    ADR x1, _stub_level
    mov w2, #0
    bl _passive_finalize
    ldrb w0, [x19, #P_VAR]
    EQ w0, \k, "pig by biome", \k
    .endr
    ADR x9, _passive_biome_fn
    str xzr, [x9]
    LEAVE
.zerofill __DATA,__bss,where,8,3
.text
biome:
    ADR x9, where
    ldr w0, [x9]
    ret

; ---------------------------------------------------------------- voices
voices:
    ENTER
    bl _stub_clear
    ADR x9, _stub_seed
    mov x10, #21
    str x10, [x9]
    SPAWN x19, pig
    mov w20, #0
1:  add w20, w20, #1
    mov x0, x19
    CKCALL _passive_ambient
    ADR x9, _stub_sounds
    ldr w9, [x9]
    cbz w9, 1b
    EQ w20, 43, "first oink, seed 21"
    SOUND "entity.pig.ambient", F1, "classic pig"
2:  add w20, w20, #1
    mov x0, x19
    bl _passive_ambient
    ADR x9, _stub_sounds
    ldr w9, [x9]
    cmp w9, #2
    b.lo 2b
    EQ w20, 199, "second oink"
    strb wzr, [x19, #P_SND]
    mov x0, x19
    mov w1, #K_HURT
    CKCALL _passive_voice
    SOUND "entity.pig_big.hurt", F1, "big pig"
    AGE x19, -24000
    mov x0, x19
    mov w1, #K_HURT
    bl _passive_voice
    SOUND "entity.baby_pig.hurt", F1, "piglet"
    SPAWN x19, cow
    mov w9, #1
    strb w9, [x19, #P_SND]
    mov x0, x19
    mov w1, #K_AMBIENT
    bl _passive_voice
    SOUND "entity.cow_moody.ambient", 0x3ecccccd, "moody cow at 0.4"
    LEAVE

; ---------------------------------------------------------------- NBT
; x0 EN* -> written and read into a fresh animal of the type, x0
.zerofill __DATA,__bss,before,8,3 ; fn that writes tags in front of the module's own
.text
healthfirst:                        ; the short list entsave.s writes for a horse
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, nw
    CSTR x1, "attributes"
    mov w2, #10
    mov w3, #1
    bl _nbtw_list
    ADR x0, nw
    CSTR x1, "id"
    CSTR x2, "minecraft:max_health"
    bl _nbtw_string
    ADR x0, nw
    CSTR x1, "base"
    fmov d0, #25.0
    bl _nbtw_double
    ADR x0, nw
    bl _nbtw_end
    ldp x29, x30, [sp], #16
    ret
copy:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x9, before
    ldr x9, [x9]
    cbz x9, 1f
    blr x9
1:  mov x0, x19
    ADR x1, nw
    CKCALL _passive_nbt_write
    ADR x0, nw
    bl _nbtw_end
    ADR x9, nw
    ldp x1, x2, [x9]
    ADR x0, nv
    bl _nbtr_root
    ADR x0, _stub_level
    ldr w1, [x19, #EN_TYPE]
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl _ent_spawn
    mov x20, x0
    ADR x1, nv
    CKCALL _passive_nbt_read
    mov x0, x20
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
saving:
    ENTER
    bl _stub_clear
    SPAWN x19, chicken
    AGE x19, -1234
    mov w9, #77
    str w9, [x19, #P_FORCED]
    mov w9, #321
    str w9, [x19, #U_EGG]
    mov w9, #5
    str w9, [x19, #P_LOVE]
    mov w9, #PB_LOCKED | PB_CAUSE
    str w9, [x19, #P_BITS]
    MOV64 x9, 0x0123456789abcdef
    MOV64 x10, 0x8877665544332211
    str x9, [x19, #P_CAUSE]
    str x10, [x19, #P_CAUSE+8]
    mov w9, #2
    strb w9, [x19, #P_VAR]
    mov w9, #1
    strb w9, [x19, #P_SND]
    mov x0, x19
    bl copy
    mov x20, x0
    .irp off, P_SPEC, P_BITS, P_AGE, P_LOVE, P_FORCED, P_CAUSE, P_CAUSE+4, P_CAUSE+8, P_CAUSE+12, U_EGG
    ldr w9, [x19, #\off]
    ldr w10, [x20, #\off]
    cmp w9, w10
    cset w0, eq
    CHECK "chicken saved", #\off
    .endr
    ldr w9, [x20, #EN_FLAGS]
    ubfx w0, w9, #7, #1
    EQ w0, 1, "loaded as a baby"
    SPAWN x19, sheep
    mov w9, #12
    strb w9, [x19, #P_COLOR]
    mov w9, #PB_SHEARED
    str w9, [x19, #P_BITS]
    mov x0, x19
    bl copy
    ldrb w9, [x0, #P_COLOR]
    ldr w10, [x0, #P_BITS]
    cmp w9, #12
    ccmp w10, #PB_SHEARED, #0, eq
    cset w0, eq
    CHECK "sheep saved", #0
    ; H: farm.rs saved_color: 99 is white, the int 259 is 3, -1 is white
    .irp c, 99, 259, 65535
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, nw
    CSTR x1, "Color"
    mov w2, #\c
    bl _nbtw_int
    ADR x0, nw
    bl _nbtw_end
    ADR x9, nw
    ldp x1, x2, [x9]
    ADR x0, nv
    bl _nbtr_root
    SPAWN x19, sheep
    ADR x1, nv
    bl _passive_nbt_read
    ldrb w0, [x19, #P_COLOR]
    .if \c == 259
    EQ w0, 3, "saved colour (H)", \c
    .else
    EQ w0, 0, "saved colour (H)", \c
    .endif
    .endr
    LEAVE

; ---------------------------------------------------------------- wolf and cat
; the local player: flags, position, eyes 1.62 above, hands
.macro PLAYER flags, x, y, z, hand=0
    ADR x9, _ai_player
    mov w10, #TIF_PRESENT | \flags
    str w10, [x9]
    ADR x10, _stub_level
    str x10, [x9, #PV_LEVEL]
    MOV64 x10, \x
    MOV64 x11, \y
    MOV64 x12, \z
    stp x10, x11, [x9, #PV_POS]
    str x12, [x9, #PV_POS+16]
    fmov d0, x11
    fmov d1, #1.5
    fadd d0, d0, d1
    str d0, [x9, #PV_EYEY]
    str wzr, [x9, #PV_MAIN]
    str wzr, [x9, #PV_OFF]
.endm
; w0 = what a goal function answers. x19 the mob, x28 a 128-byte state
.macro ASK goal, slot, params=0
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    mov x2, x28
    mov x3, #0
    .ifnc \params,0
    ADR x3, \params
    .endif
    ADR x9, \goal
    ldr x9, [x9, #\slot]
    CKCALL_REG x9
.endm
.macro CKCALL_REG r
    blr \r
.endm
.macro FEQ off, v, name, idx=0
    FBITS x19, \off, \v, "\name", \idx
.endm
.macro MINE e                       ; tame, owned by the local player
    ldr w9, [\e, #P_BITS]
    orr w9, w9, #PB_OWNED
    str w9, [\e, #P_BITS]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    add x9, \e, #P_OWNER
    stp x10, x11, [x9]
    mov x0, \e
    mov w1, #1
    bl _passive_set_tame
.endm
.set F8, 0x41000000
.set F40, 0x42200000
.zerofill __DATA,__bss,gst,256,4
.text
hasevent:                           ; w1 -> 1 when it was the last event
    ADR x9, events
    ldr w0, [x9, #4]
    cmp w0, w1
    cset w0, eq
    ret
.macro EVENT n, name, idx=0
    mov w1, #\n
    bl hasevent
    CHECK "\name", #\idx
.endm

pets:
    ENTER 32
    bl _stub_clear
    PLAYER TIF_ALIVE, 0, 0, 0
    ; a bone: seed 2 draws 1 of 3 and fails, seed 1 draws 0 and tames
    SPAWN x19, wolf
    FEQ EN_MAXHP, F8, "a wild wolf has 8"
    ITEM w0, bone
    ESEED x19, 2
    CLICK x19, PR_CONSUMED, "bone refused"
    ldr w0, [x19, #P_BITS]
    EQ w0, 0, "still wild"
    EVENT 6, "smoke"
    ESEED x19, 1
    CLICK x19, PR_CONSUMED, "bone taken"
    EVENT 7, "hearts"
    ldr w0, [x19, #P_BITS]
    EQ w0, PB_TAME|PB_OWNED|PB_SIT, "tame, owned, told to sit"
    ldr x0, [x19, #EN_RNG]
    EQX x0, 205723924636679, "taming draws once"
    FEQ EN_HEALTH, F40, "tame wolf's health (H)"
    FEQ EN_MAXHP, F40, "tame wolf's full health (H)"
    ldr x0, [x19, #P_OWNER]
    EQ w0, 0x1234, "owner"
    ; an empty hand tells it to stand, then to sit
    ITEM w0, bone, 0
    CLICK x19, PR_USED, "stand up"
    ldr w0, [x19, #P_BITS]
    EQ w0, PB_TAME|PB_OWNED, "standing"
    CLICK x19, PR_USED, "sit down"
    ldr w0, [x19, #P_BITS]
    EQ w0, PB_TAME|PB_OWNED|PB_SIT, "sitting"
    ; H: any hit makes a wolf stand up
    mov x0, x19
    mov w1, #0
    fmov s0, wzr
    mov x2, #0
    CKCALL _passive_hurt
    ldr w0, [x19, #P_BITS]
    EQ w0, PB_TAME|PB_OWNED, "a hit ends sitting (H)"
    ; meat heals twice its nutrition: beef 3 -> 6
    mov w9, #0x41200000
    str w9, [x19, #EN_HEALTH]
    ITEM w0, beef
    CLICK x19, PR_CONSUMED, "heals"
    FEQ EN_HEALTH, 0x41800000, "10 + 2 x 3"
    mov w9, #0x421c0000
    str w9, [x19, #EN_HEALTH]
    CLICK x19, PR_CONSUMED, "heals to the top"
    FEQ EN_HEALTH, F40, "never above full"
    CLICK x19, PR_CONSUMED, "full: falls in love"
    ldr w0, [x19, #P_LOVE]
    EQ w0, 600, "wolf in love"
    CLICK x19, PR_USED, "in love: food only toggles sitting"
    ; collar
    ldrb w0, [x19, #P_COLOR]
    EQ w0, 14, "red collar"
    ITEM w0, blue_dye
    CLICK x19, PR_CONSUMED, "dyes the collar"
    ldrb w0, [x19, #P_COLOR]
    EQ w0, 11, "blue collar"
    CLICK x19, PR_PASS, "the same blue does nothing"
    ; somebody else's wolf ignores the click
    str xzr, [x19, #P_OWNER]
    ITEM w0, red_dye
    CLICK x19, PR_PASS, "another's wolf"
    ldrb w0, [x19, #P_COLOR]
    EQ w0, 11, "another's collar"

    ; cat
    SPAWN x19, cat
    ldrb w0, [x19, #P_VAR]
    EQ w0, 1, "a new cat is black (H)"
    ITEM w0, cod
    ESEED x19, 2
    CLICK x19, PR_CONSUMED, "cod refused"
    ldr w0, [x19, #P_BITS]
    EQ w0, 0, "still a stray"
    SOUND "entity.cat.eat", F1, "it eats anyway"
    ESEED x19, 1
    CLICK x19, PR_CONSUMED, "cod taken"
    ldr w0, [x19, #P_BITS]
    EQ w0, PB_TAME|PB_OWNED|PB_SIT, "tame cat sits"
    mov x0, x19
    mov w1, #0
    fmov s0, #1.0
    mov x2, #0
    bl _passive_hurt
    ldr w0, [x19, #P_BITS]
    EQ w0, PB_TAME|PB_OWNED|PB_SIT, "a hurt cat stays sitting (H)"
    mov w9, #0x40a00000
    str w9, [x19, #EN_HEALTH]
    CLICK x19, PR_CONSUMED, "cat heals"
    FEQ EN_HEALTH, 0x40e00000, "5 + 2 of cod"
    ITEM w0, white_dye
    CLICK x19, PR_CONSUMED, "cat collar"
    ldrb w0, [x19, #P_COLOR]
    EQ w0, 0, "white collar"
    CLICK x19, PR_USED, "the same white: stands up"
    ldr w0, [x19, #P_BITS]
    EQ w0, PB_TAME|PB_OWNED, "cat stands"

    ; H: which voice a tame wolf has, 60 ambient sounds each
    .irp k, 0, 1
    SPAWN x19, wolf
    MINE x19
    .if \k
    MOV32 w9, 0x41980000            ; 19
    str w9, [x19, #EN_HEALTH]
    .endif
    mov w20, #60
    mov w21, #0                     ; bit per kind heard
1:  mov w9, #100
    str w9, [x19, #P_AMB]
    ADR x9, _stub_sounds
    ldr w22, [x9]
    mov x0, x19
    CKCALL _passive_ambient
    ADR x9, _stub_sounds
    ldr w9, [x9]
    cmp w9, w22
    b.eq 1b
    ADR x9, _stub_sounds
    ldr w10, [x9]
    sub w10, w10, #1
    and w10, w10, #63
    add x9, x9, w10, uxtw #4
    ldr w23, [x9, #16]
    CSTR x0, "minecraft:entity.wolf.pant"
    bl _snd_find
    cmp w0, w23
    orr w9, w21, #1
    csel w21, w9, w21, eq
    CSTR x0, "minecraft:entity.wolf.whine"
    bl _snd_find
    cmp w0, w23
    orr w9, w21, #2
    csel w21, w9, w21, eq
    subs w20, w20, #1
    b.ne 1b
    EQ w21, 1+\k, "pants when well, whines when hurt (H)", \k
    .endr

    ; saved and loaded
    mov w9, #9
    strb w9, [x19, #P_COLOR]
    ldr w9, [x19, #P_BITS]
    orr w9, w9, #PB_SIT
    str w9, [x19, #P_BITS]
    mov x0, x19
    bl copy
    mov x20, x0
    .irp off, P_SPEC, P_OWNER, P_OWNER+4, P_OWNER+8, P_OWNER+12, EN_MAXHP
    ldr w9, [x19, #\off]
    ldr w10, [x20, #\off]
    cmp w9, w10
    cset w0, eq
    CHECK "wolf saved", #\off
    .endr
    ldrb w0, [x20, #P_COLOR]
    EQ w0, 9, "collar saved"
    ldr w0, [x20, #P_BITS]
    mov w9, #(PB_TAME|PB_OWNED|PB_SIT)
    and w0, w0, w9
    EQ w0, PB_TAME|PB_OWNED|PB_SIT, "tame and sitting saved"
    LEAVE

petgoals:
    ENTER 32
    bl _stub_clear
    ADR x28, gst
    stp xzr, xzr, [x28]
    ; a stone floor under y 1
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w22, w0
    mov w20, #-20
1:  mov w21, #-20
2:  ADR x0, _stub_level
    mov w1, w20
    mov w2, #0
    mov w3, w21
    mov w4, w22
    mov w5, #0
    bl _lvl_set
    add w21, w21, #1
    cmp w21, #20
    b.le 2b
    add w20, w20, #1
    cmp w20, #20
    b.le 1b
    ; teleporting beside an owner at 8.5 1 0.5: the third try, all draws counted
    PLAYER TIF_ALIVE, 0x4021000000000000, 0x3ff0000000000000, 0x3fe0000000000000
    SPAWN x19, wolf
    MINE x19
    ESEED x19, 2
    mov x0, x19
    ADR x1, _ai_player+PV_POS
    CKCALL _passive_teleport
    EQ w0, 1, "teleports"
    ldp x0, x20, [x19, #EN_POS]
    EQX x0, 0x4016000000000000, "to x 5.5"
    EQX x20, 0x3ff0000000000000, "to y 1"
    ldr x0, [x19, #EN_RNG]
    EQX x0, 241258967538006, "teleport draws"

    ; following: from 10 blocks on, until within 2; from 12 on it teleports
    ADR x9, _stub_log
    str wzr, [x9, #LG_NAVDONE]
    fmov d0, #0.5
    str d0, [x19, #EN_POS]
    ASK _gl_follow_owner, GL_USE, pf
    EQ w0, 0, "8 blocks away: stays"
    PLAYER TIF_ALIVE, 0x4025000000000000, 0x3ff0000000000000, 0x3fe0000000000000 ; 10.5
    ASK _gl_follow_owner, GL_USE, pf
    EQ w0, 1, "10 blocks away: follows"
    ASK _gl_follow_owner, GL_START, pf
    ASK _gl_follow_owner, GL_TICK, pf
    ADR x9, _stub_log
    ldr w0, [x9, #LG_MOVEWHO]
    EQ w0, 1, "walks to the owner"
    mov w20, #4
3:  ASK _gl_follow_owner, GL_TICK, pf
    subs w20, w20, #1
    b.ne 3b
    ADR x9, _stub_log
    ldr w0, [x9, #LG_MOVEWHO]
    EQ w0, 1, "no new path for 4 goal ticks"
    ASK _gl_follow_owner, GL_TICK, pf
    ADR x9, _stub_log
    ldr w0, [x9, #LG_MOVEWHO]
    EQ w0, 2, "a new path every 5th"
    ldr w9, [x19, #P_BITS]
    orr w9, w9, #PB_SIT
    str w9, [x19, #P_BITS]
    ASK _gl_follow_owner, GL_USE, pf
    EQ w0, 0, "told to sit: does not follow"

    ; sitting
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    ASK _gl_sit, GL_USE
    EQ w0, 1, "sits on order"
    ASK _gl_sit, GL_START
    ldr w0, [x19, #P_BITS]
    ubfx w0, w0, #3, #1
    EQ w0, 1, "sitting pose"
    ; its owner was hurt within 12 blocks: it gets up. SPAWN only knows animals, so a cow did it
    SPAWN x20, cow
    ADR x0, _passive_owner
    mov x1, x20
    bl _ai_remember
    mov x9, #5
    ADR x10, _passive_owner
    str x9, [x10, #OW_BYT]
    ASK _gl_sit, GL_USE
    EQ w0, 0, "gets up for its hurt owner"
    stp xzr, xzr, [x28]
    stp xzr, xzr, [x28, #16]
    ASK _gl_owner_hurt_by, GL_USE
    EQ w0, 0, "but not while told to sit"
    ldr w9, [x19, #P_BITS]
    bic w9, w9, #(PB_SIT | PB_SITPOSE)
    str w9, [x19, #P_BITS]
    ASK _gl_owner_hurt_by, GL_USE
    EQ w0, 1, "defends its owner"
    ASK _gl_owner_hurt_by, GL_START
    ldr x9, [x19, #EN_TARGET]
    cmp x9, x20
    cset w0, eq
    CHECK "targets the attacker", #0
    ASK _gl_owner_hurt_by, GL_CONT
    EQ w0, 1, "goes on while it lives"
    ASK _gl_owner_hurt_by, GL_USE
    EQ w0, 0, "one fight per hit (H)"
    ldr w9, [x20, #EN_FLAGS]
    bic w9, w9, #EF2_ALIVE
    str w9, [x20, #EN_FLAGS]
    ASK _gl_owner_hurt_by, GL_CONT
    EQ w0, 0, "stops when it is dead"
    ; whom a pet leaves alone
    SPAWN x20, horse
    mov x0, x19
    mov x1, x20
    CKCALL _passive_wants
    EQ w0, 1, "a wild horse"
    mov w9, #PB_TAME
    str w9, [x20, #P_BITS]
    mov x0, x19
    mov x1, x20
    bl _passive_wants
    EQ w0, 0, "a tame horse (H)"
    SPAWN x20, wolf
    MINE x20
    mov x0, x19
    mov x1, x20
    bl _passive_wants
    EQ w0, 0, "its owner's other wolf"
    str xzr, [x20, #P_OWNER]
    mov x0, x19
    mov x1, x20
    bl _passive_wants
    EQ w0, 1, "another owner's wolf"
    mov x0, x19
    mov x1, #1
    bl _passive_wants
    EQ w0, 0, "never a player here"

    ; begging: a bone within 8 blocks
    PLAYER TIF_ALIVE, 0x4020000000000000, 0x3ff0000000000000, 0x3fe0000000000000 ; 8.0
    ASK _gl_beg, GL_USE
    EQ w0, 0, "empty hands"
    CSTR x0, "minecraft:bone"
    bl _item_find
    ADR x9, _ai_player
    str w0, [x9, #PV_MAIN]
    ASK _gl_beg, GL_USE
    EQ w0, 1, "begs for a bone"
    ADR x9, _ai_player
    mov w10, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    str w10, [x9]
    ASK _gl_beg, GL_USE
    EQ w0, 0, "not from a spectator (H)"
    ESEED x19, 9
    ASK _gl_beg, GL_START
    ldr w0, [x28]
    EQ w0, 35, "begging time, seed 9"
    ldr w0, [x19, #U_BEG]
    EQ w0, 1, "tilts its head"
    mov x0, x19
    CKCALL _passive_wolf_step
    FEQ U_INTER, 0x3ecccccd, "head tilt after a tick"
    ASK _gl_beg, GL_STOP

    ; shaking off water: wet, then standing on land
    SPAWN x19, wolf
    ESEED x19, 4
    mov w9, #(EF2_ALIVE | EF2_INWATER)
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    bl _passive_wolf_step
    ldr w0, [x19, #U_WET]
    EQ w0, 1, "wet"
    mov w9, #(EF2_ALIVE | EF2_GROUND)
    str w9, [x19, #EN_FLAGS]
    ADR x9, _stub_log
    mov w10, #1
    str w10, [x9, #LG_NAVDONE]
    mov w20, #0
4:  mov x0, x19
    bl _passive_wolf_step
    add w20, w20, #1
    cmp w20, #1
    b.ne 5f
    EVENT 8, "starts to shake"
    SOUND "entity.wolf.shake", 0x3ecccccd, "shaking sound"
5:  ldr w9, [x19, #U_WET]
    cbz w9, 6f
    cmp w20, #100
    b.lo 4b
6:  EQ w20, 42, "ticks until dry"
    ldr x0, [x19, #EN_RNG]
    EQX x0, 87709706754333, "spray draws"

    ; anger: 400..780 ticks from the target, then it cools down and forgets
    SPAWN x19, wolf
    SPAWN x20, cow
    mov x0, x19
    mov x1, x20
    bl _ai_set_target
    mov x0, x19
    CKCALL _passive_anger_step
    ldr w9, [x19, #P_ANGER]
    sub w9, w9, #400
    cmp w9, #380
    cset w0, ls
    CHECK "anger time", #0
    mov w9, #2
    str w9, [x19, #P_ANGER]
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    mov x0, x19
    bl _passive_anger_step
    ldr w0, [x19, #P_ANGER]
    EQ w0, 1, "cools down"
    mov x0, x19
    bl _passive_anger_step
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_USER]
    cmp x9, #0
    cset w0, eq
    CHECK "and forgets", #0
    ; bites with its attack damage
    mov x0, x19
    mov x1, x20
    CKCALL _passive_bite
    ADR x9, _stub_log
    ldr w0, [x9, #LG_AMOUNT]
    EQ w0, 0x40800000, "a wolf bites for 4"

    ; cat: the seat goal looks for a chest, the bed goal waits 40 (H)
    SPAWN x19, cat
    MINE x19
    stp xzr, xzr, [x28]
    ASK _gl_cat_lie, GL_USE, pl
    EQ w0, 0, "no bed"
    ldr w0, [x28]
    EQ w0, 40, "looks again in 40 (H)"
    CSTR x0, "minecraft:chest"
    bl _st_find
    mov w4, w0
    ADR x0, _stub_level
    mov w1, #3
    mov w2, #1
    mov w3, #-2
    mov w5, #0
    bl _lvl_set
    stp xzr, xzr, [x28]
    ASK _gl_cat_seat, GL_USE, ps
    EQ w0, 1, "finds the chest"
    ldp w0, w20, [x28, #16]
    EQ w0, 3, "chest x"
    EQ w20, 1, "chest y"
    ldr w0, [x28, #24]
    EQ w0, -2, "chest z"
    ; A continuation rechecks this block. Its z must not replace the parameters pointer.
    ASK _gl_cat_seat, GL_CONT, ps
    EQ w0, 1, "keeps the chest as a seat"
    ASK _gl_cat_lie, GL_CONT, pl
    EQ w0, 0, "the same chest is not a bed"
    ldr w9, [x28]
    sub w9, w9, #100
    cmp w9, #99
    cset w0, ls
    CHECK "next look in 100..199 goal ticks", #0
    ; H: the cat's lying down, 0.15 a tick
    mov w9, #1
    str w9, [x19, #U_LYING]
    mov x0, x19
    CKCALL _passive_cat_step
    FEQ U_LIE, 0x3e19999a, "lies down slowly"
    LEAVE
    .data
    .p2align 3
pl: .double 1.1
    .long 8, 6, -2, 0
    .quad bedok
ps: .double 0.8
    .long 8, 1, 0, 0
    .quad chestok
    .text
bedok:
    mov w0, #0
    ret
chestok:                            ; stands in for the module's private test
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x0, #EN_LEVEL]
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    str w9, [sp, #-16]!
    CSTR x0, "minecraft:chest"
    bl _blk_find
    ldr w9, [sp], #16
    cmp w0, w9
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
    .p2align 3
pf: .double 1.0, 100.0, 4.0

; ---------------------------------------------------------------- rabbit, fish, squid, bat, horse, golem
.set LG_VOICE, 128              ; _stub_log, see stub_passive.s
.set LG_DAMAGES, 132
.set LG_ADDED, 136
.set LG_SPEED, 140
.set LG_NAVSTART, 148
.macro SPAWNO x, name               ; one of another module's
    CSTR x0, "minecraft:\name"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, #0.5
    fmov d1, #1.0
    fmov d2, #0.5
    bl _ent_spawn
    mov \x, x0
.endm
.macro BITS e, set                  ; EN_FLAGS |= set
    ldr w9, [\e, #EN_FLAGS]
    MOV32 w10, \set
    orr w9, w9, w10
    str w9, [\e, #EN_FLAGS]
.endm
.macro NOBITS e, clr
    ldr w9, [\e, #EN_FLAGS]
    MOV32 w10, \clr
    bic w9, w9, w10
    str w9, [\e, #EN_FLAGS]
.endm
.macro IS e, off, v, name, idx=0    ; the i32 at off
    MOV32 w9, \off
    ldr w0, [\e, x9]
    EQ w0, \v, "\name", \idx
.endm
.macro PUT e, off, v
    MOV32 w9, \off
    MOV32 w10, \v
    str w10, [\e, x9]
.endm
.macro NEAR e, off, bits, name, idx=0 ; the f64 at off within a millionth
    MOV32 w9, \off
    ldr d0, [\e, x9]
    MOV64 x9, \bits
    fmov d1, x9
    fsub d0, d0, d1
    fabs d0, d0
    MOV64 x9, 0x3eb0c6f7a0b5ed8d
    fmov d1, x9
    fcmp d0, d1
    cset w0, mi
    CHECK "\name", #\idx
.endm
.macro SAME e, off, bits, name, idx=0 ; the f64 at off, every bit
    MOV32 w9, \off
    ldr x0, [\e, x9]
    EQX x0, \bits, "\name", \idx
.endm
.macro TICKS e, n
    mov x0, \e
    mov w1, #\n
    bl ticks
.endm
.macro WANT e, x, y, z, speed
    mov x0, \e
    MOV64 x9, \x
    fmov d0, x9
    MOV64 x9, \y
    fmov d1, x9
    MOV64 x9, \z
    fmov d2, x9
    MOV64 x9, \speed
    fmov d3, x9
    bl _ai_want
.endm
.macro BLOCK x, y, z, name          ; sets the block's first state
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
.macro PLACE e, x, y, z
    MOV64 x9, \x
    MOV64 x10, \y
    MOV64 x11, \z
    stp x9, x10, [\e, #EN_POS]
    str x11, [\e, #EN_POS+16]
.endm
.macro HIT e, amount, by            ; amount as f32 bits
    mov x0, \e
    mov w1, #0
    MOV32 w9, \amount
    fmov s0, w9
    mov x2, \by
    CKCALL _passive_hurt
.endm
.macro DROPN name, n, idx=0
    ADR x9, _stub_drops
    ldr w0, [x9]
    EQ w0, \n, "\name", \idx
.endm
.set SQX, 0x3fb6c87460000000
.set SQY, 0xbfb514c7a0000000
.set SQZ, 0x3fc6ed02e0000000
.set D05, 0x3fe0000000000000
.set D1, 0x3ff0000000000000
.set D5, 0x4014000000000000
.text
ticks:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, w1
1:  mov x0, x19
    bl _passive_tick
    subs w20, w20, #1
    b.ne 1b
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

late:
    ENTER 32
    CSTR x0, "minecraft:villager"
    bl _ent_find
    CKCALL _passive_owns
    EQ w0, 1, "a villager is ours"
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    CKCALL _passive_owns
    EQ w0, 0, "a zombie is not"
    ADR x28, gst
    bl rabbits
    bl fish
    bl squids
    bl bats
    bl horses
    bl golems
    bl latesaves
    LEAVE

; H: rabbit.rs landing_waits..., panic_and_explicit..., jump_impulse...
rabbits:
    ENTER 32
    bl _stub_clear
    SPAWN x19, rabbit
    ldr w9, [x19, #U_IDLE]
    sub w9, w9, #180
    cmp w9, #40
    cset w0, lo
    CHECK "idles 180..219 ticks", #0
    BITS x19, EF2_GROUND
    WANT x19, D05, 0, D5, 0x3fe3333333333333
    TICKS x19, 1
    IS x19, U_HOPWAIT, 10, "a landed rabbit waits 10 ticks (H)"
    TICKS x19, 9
    IS x19, U_HOPPING, 0, "not yet hopping (H)"
    TICKS x19, 1
    IS x19, U_HOPPING, 1, "hops in the 11th step (H)"
    IS x19, U_HOPLEN, 15, "a hop lasts 15 (H)"
    NEAR x19, EN_VEL+8, 0x3fd220080011f8fa, "walking hop, 0.2 and the kick (H)"
    NEAR x19, EN_VEL+16, 0x3fac6691005fda8a, "kicks forward (H)"
    NOBITS x19, EF2_GROUND
    TICKS x19, 14
    IS x19, U_HOP, 15, "the jump clock (H)"
    IS x19, U_HOPPING, 1, "still in its hop (H)"
    TICKS x19, 1
    IS x19, U_HOPPING, 0, "the hop is over (H)"
    ; running: 3 ticks, and 0.3 high; against a wall 0.5; a baby kicks less
    mov w20, #0
1:  SPAWN x19, rabbit
    BITS x19, EF2_GROUND
    WANT x19, D05, 0, D5, 0x400199999999999a
    TICKS x19, 1
    IS x19, U_HOPWAIT, 3, "a fleeing rabbit waits 3 (H)"
    cmp w20, #1
    b.ne 2f
    BITS x19, EF2_HCOLLIDE
2:  TICKS x19, 2
    IS x19, U_HOPPING, 0, "still waits"
    TICKS x19, 1
    ldr d0, [x19, #EN_VEL+8]        ; without the kick's 0.15 / sqrt(3.25)
    MOV64 x9, 0x3fb54cecc047e3e9
    fmov d1, x9
    fsub d0, d0, d1
    str d0, [x19, #EN_VEL+8]
    cmp w20, #1
    b.eq 3f
    NEAR x19, EN_VEL+8, 0x3fd3333333333333, "running hop 0.3 (H)"
    add w20, w20, #1
    b 1b
3:  NEAR x19, EN_VEL+8, 0x3fe0000000000000, "hop up a wall 0.5 (H)"
    ; the killer
    SPAWN x19, rabbit
    mov x0, x19
    mov w1, #99
    CKCALL _passive_rabbit_kind
    IS x19, E_ARMOR, F8, "the killer has armor 8 (H)"
    ADR x20, _stub_log
    IS x20, LG_ADDED, 4, "and four goals more"
    mov x0, x19
    mov w1, #99
    bl _passive_rabbit_kind
    IS x20, LG_ADDED, 4, "only once (H)"
    LEAVE

; H: aquatic/school_tests.rs
fish:
    ENTER 32
    bl _stub_clear
    SPAWN x19, cod
    ldr w9, [x19, #U_FLOCKT]
    sub w9, w9, #100
    cmp w9, #10
    cset w0, ls
    CHECK "first look for a school after 100..110 (H)", #0
    SPAWN x20, cod
    ; the first that leads and has room is followed
    PUT x19, U_FLOCKT, 0
    PUT x20, U_FLOCK, 6
    stp xzr, xzr, [x28]
    ASK _gl_school, GL_USE
    EQ w0, 1, "joins a school of 7 (H)"
    IS x20, U_FLOCK, 7, "which is 8 now"
    ldr x0, [x19, #U_LEADER]
    cmp x0, x20
    cset w0, eq
    CHECK "follows that one", #0
    ; full: a third cod does not get in and leads the free ones itself
    SPAWN x21, cod
    mov x22, x19
    mov x19, x21
    PUT x19, U_FLOCKT, 0
    ASK _gl_school, GL_USE
    IS x20, U_FLOCK, 7, "a full school takes no more (H)"
    ldr x0, [x22, #U_LEADER]
    cmp x0, x20
    cset w0, eq
    CHECK "a follower stays with its leader (H)", #0
    ; stop lets go
    mov x19, x22
    ASK _gl_school, GL_STOP
    IS x20, U_FLOCK, 6, "leaving makes room"
    ; H: the leader dead, its follower is free
    ldr x9, [x19, #U_LEADER]
    cmp x9, #0
    cset w0, eq
    CHECK "free again", #0
    ; salmon: at most 5, three sizes
    bl _stub_clear
    SPAWN x19, salmon
    SPAWN x20, salmon
    ldrb w0, [x19, #P_VAR]
    EQ w0, 1, "medium unless told otherwise (H)"
    FEQ EN_WIDTH, 0x3f333333, "salmon 0.7 wide"
    PUT x19, U_FLOCKT, 0
    PUT x20, U_FLOCK, 4
    ASK _gl_school, GL_USE
    IS x20, U_FLOCK, 4, "five salmon are a full school (H)"
    strb wzr, [x19, #P_VAR]
    mov x0, x19
    CKCALL _passive_salmon_size
    FEQ EN_WIDTH, 0x3eb33333, "small is half (H)"
    mov w9, #2
    strb w9, [x19, #P_VAR]
    mov x0, x19
    CKCALL _passive_salmon_size
    FEQ EN_WIDTH, 0x3f866666, "large is half again (H)"
    ; flopping on land: seed 5
    bl _stub_clear
    SPAWN x19, cod
    ESEED x19, 5
    BITS x19, EF2_GROUND | EF2_VCOLLIDE
    TICKS x19, 1
    SAME x19, EN_VEL, 0xbfa08ed760000000, "flops along x"
    SAME x19, EN_VEL+8, 0x3fd99999a0000000, "0.4 up"
    SAME x19, EN_VEL+16, 0xbfa514c7a0000000, "and z"
    SOUND entity.cod.flop, F1, "flop"
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    cset w0, eq
    CHECK "it left the ground", #0
    ; swimming: straight up, then towards -z where it turns a quarter at most
    SPAWN x19, cod
    BITS x19, EF2_INWATER
    ldr x9, [x19, #EN_AI]
    MOV64 x10, 0x3fe999999999999a   ; 0.8
    str x10, [x9, #AI_SPEEDATTR]
    ADR x20, _stub_log
    PUT x20, LG_NAVDONE, 0
    WANT x19, D05, 0x4008000000000000, D05, D1
    mov x0, x19
    CKCALL _ai_step
    ADR x20, _stub_log
    IS x20, LG_SPEED, 0x3dcccccd, "an eighth of 0.8"
    NEAR x19, EN_VEL+8, 0x3f847ae147ae147b, "rises by 0.1 * speed"
    FEQ EN_YAW, 0, "straight up keeps its heading"
    WANT x19, D05, D1, 0xc008000000000000, D1
    mov x0, x19
    CKCALL _ai_step
    FEQ EN_YAW, 0x43870000, "turns to 270"
    ; in the water: * 0.9, then 0.005 down
    MOV64 x9, 0x3fb999999999999a
    stp xzr, x9, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    mov x0, x19
    ldr x9, [x19, #E_TRAVEL]
    CKCALL_REG x9
    NEAR x19, EN_VEL+8, 0x3fb5c28f5c28f5c3, "slows and sinks"
    ; the bucket
    ITEM w0, water_bucket
    CLICK x19, PR_SWAPPED, "a bucket takes the cod"
    CSTR x0, "minecraft:cod_bucket"
    bl _item_find
    ADR x9, _passive_give
    ldr w9, [x9]
    cmp w0, w9
    cset w0, eq
    CHECK "gives a bucket of cod", #0
    SOUND item.bucket.fill_fish, F1, "bucket"
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, ne
    CHECK "the cod is gone", #0
    LEAVE

squids:
    ENTER 32
    bl _stub_clear
    SPAWN x19, squid
    TICKS x19, 1
    ldr x0, [x19, #EN_VEL]
    EQX x0, 0, "a squid on land"
    SAME x19, EN_VEL+8, 0xbfb41205c28f5c29, "sinks by 0.0784000015258789 (H)"
    ; in the water: an empty direction draws one, seed 5
    SPAWN x19, squid
    BITS x19, EF2_INWATER
    ESEED x19, 5
    ASK _gl_squid_move, GL_TICK
    ldr x20, [x19, #EN_AI]
    SAME x20, AI_USER, SQX, "squid heads x"
    SAME x20, AI_USER+8, SQY, "squid heads y"
    SAME x20, AI_USER+16, SQZ, "squid heads z"
    ; the end of a stroke pushes it that way
    PUT x19, U_TENT, 0x40200000     ; 2.5
    PUT x19, U_TSPD, 0x3dcccccd
    PUT x19, U_RSPD, 0
    stp xzr, xzr, [x19, #EN_VEL]
    mov x0, x19
    CKCALL _passive_squid_step
    ldr x9, [x20, #AI_USER]
    ldr x10, [x19, #EN_VEL]
    cmp x9, x10
    cset w0, eq
    CHECK "the stroke pushes", #0
    FEQ U_RSPD, F1, "and it spins at full speed"
    ; flees from someone 3 away: 3 * 3 / 20
    PLAYER TIF_ALIVE, D05, D1, 0xc004000000000000
    mov x9, #1
    str x9, [x20, #AI_HURTBY]
    ASK _gl_squid_flee, GL_USE
    EQ w0, 1, "flees within 10 blocks"
    ASK _gl_squid_flee, GL_TICK
    NEAR x20, AI_USER+16, 0x3fdccccccccccccd, "away at 0.45"
    ; hit by somebody: ink, 2 + 90 draws
    ESEED x19, 5
    HIT x19, F1, #1
    SOUND entity.squid.squirt, 0x3ecccccd, "squirts"
    ldr x0, [x19, #EN_RNG]
    EQX x0, 228801001733764, "30 clouds of ink (H)"
    ; hit by nobody: none
    str xzr, [x20, #AI_HURTBY]
    ADR x9, _stub_sounds
    str wzr, [x9]
    HIT x19, F1, xzr
    ADR x9, _stub_sounds
    ldr w0, [x9]
    EQ w0, 0, "no ink without an attacker"
    LEAVE

bats:
    ENTER 32
    bl _stub_clear
    ADR x9, _ai_player
    str xzr, [x9, #PV_LEVEL]
    BLOCK 0, 2, 0, stone
    SPAWN x19, bat
    IS x19, U_HANGS, 1, "a new bat hangs"
    ESEED x19, 1
    TICKS x19, 1
    IS x19, U_HANGS, 1, "stays under stone"
    NEAR x19, EN_POS+8, 0x3ff1999999999999, "against the ceiling"
    BLOCK 0, 2, 0, air
    TICKS x19, 1
    IS x19, U_HANGS, 0, "flies off without it"
    ; a goal, seed 5
    PLACE x19, D05, D1, D05
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    PUT x19, U_HASGOAL, 0
    ESEED x19, 5
    ldr x1, [x19, #EN_AI]
    mov x0, x19
    CKCALL _ai_step
    IS x19, U_GOAL, -2, "bat goal x"
    IS x19, U_GOAL+4, 1, "bat goal y"
    IS x19, U_GOAL+8, -4, "bat goal z"
    NEAR x19, EN_VEL, 0xbfa999999999999a, "steers -0.05 along x"
    NEAR x19, EN_VEL+8, 0x3fb1eb851eb851ec, "0.07 up"
    ; damage wakes it
    PUT x19, U_HANGS, 1
    HIT x19, F1, xzr
    IS x19, U_HANGS, 0, "a hit wakes it"
    LEAVE

horses:
    ENTER 32
    bl _stub_clear
    PLAYER TIF_ALIVE, D05, D1, D05
    SPAWN x19, horse
    ; H: the rear lasts 20 ticks; wild ones get angry at what they do not eat
    ITEM w0, stick
    CLICK x19, PR_USED, "a stick makes it mad"
    IS x19, U_STAND, 20, "rears 20 ticks (H)"
    SOUND entity.horse.angry, 0x3f4ccccd, "angry"
    ESEED x19, 1
    TICKS x19, 19
    IS x19, U_STAND, 1, "nearly down"
    TICKS x19, 1
    IS x19, U_STAND, 0, "down again (H)"
    ; food: sugar 1 health, 3 temper
    ITEM w0, sugar
    CLICK x19, PR_CONSUMED, "sugar"
    IS x19, U_TEMPER, 3, "temper 3"
    SOUND entity.horse.eat, F1, "munches"
    ITEM w0, golden_carrot
    CLICK x19, PR_CONSUMED, "golden carrot for a wild one"
    IS x19, U_TEMPER, 8, "temper 5 more"
    IS x19, P_LOVE, 0, "no love before it is tame"
    PUT x19, U_TEMPER, 98
    ITEM w0, golden_apple
    CLICK x19, PR_CONSUMED, "golden apple"
    IS x19, U_TEMPER, 100, "temper stops at 100"
    ldr w9, [x19, #P_BITS]
    orr w9, w9, #PB_TAME
    str w9, [x19, #P_BITS]
    CLICK x19, PR_CONSUMED, "golden apple for a tame one"
    IS x19, P_LOVE, 600, "love"
    ldr s0, [x19, #EN_MAXHP]
    fmov s1, #4.0
    fsub s0, s0, s1
    str s0, [x19, #EN_HEALTH]
    ITEM w0, apple
    CLICK x19, PR_CONSUMED, "an apple heals"
    ldp s0, s1, [x19, #EN_HEALTH]
    fsub s0, s1, s0
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, eq
    CHECK "by 3", #0
    ; a foal grows by a minute
    SPAWN x20, horse
    AGE x20, -24000
    ITEM w0, apple
    CLICK x20, PR_CONSUMED, "a foal eats"
    IS x20, P_AGE, -22800, "60 seconds older"
    ; grazing: seed 1272 starts it on grass, it ends after 50
    BLOCK 0, 0, 0, grass_block
    SPAWN x19, horse
    ESEED x19, 1272
    mov x0, x19
    CKCALL _passive_horse_step
    IS x19, U_GRAZING, 1, "grazes"
    IS x19, U_GRAZE, 1, "first tick"
    PUT x19, U_GRAZE, 50
    mov x0, x19
    CKCALL _passive_horse_step
    IS x19, U_GRAZING, 0, "done after 50"
    ; heals one time in 900: seed 180
    ESEED x19, 180
    PUT x19, EN_HEALTH, F8
    mov x0, x19
    CKCALL _passive_horse_step
    FEQ EN_HEALTH, 0x41100000, "heals 1"
    ; H: hurt it rears one time in three
    ESEED x19, 2
    HIT x19, F1, xzr
    IS x19, U_STAND, 0, "draw 1: no"
    ESEED x19, 1
    HIT x19, F1, xzr
    IS x19, U_STAND, 20, "draw 0: rears (H)"
    ; the random rear: nothing for 400 ticks
    PUT x19, U_STAND, 0
    stp xzr, xzr, [x28]
    ESEED x19, 3
    ldr x22, [x19, #EN_RNG]
    mov w21, #400
1:  ASK _gl_horse_stand, GL_USE
    subs w21, w21, #1
    b.ne 1b
    ldr x0, [x19, #EN_RNG]
    cmp x0, x22
    cset w0, eq
    CHECK "no draw in the first 400", #0
    mov w9, #1500
    str w9, [x28]
    ASK _gl_horse_stand, GL_USE
    EQ w0, 1, "then it may rear"
    ; H: follow_mommy_tests.rs
    bl _stub_clear
    SPAWN x19, horse
    SPAWN x20, horse
    PLACE x20, 0x401a000000000000, D1, D05
    ADR x21, _stub_log
    mov x0, x19
    bl bredfoal
    mov x0, x20
    bl bred
    PUT x21, LG_NAVSTART, 0
    mov x0, x19
    CKCALL _passive_horse_step
    IS x21, LG_NAVSTART, 1, "a bred foal walks to the bred horse (H)"
    PLACE x20, 0x4034800000000000, D1, D05
    mov x0, x19
    CKCALL _passive_horse_step
    IS x21, LG_NAVSTART, 1, "not from 20 blocks (H)"
    PLACE x20, 0x3ff8000000000000, D1, D05
    mov x0, x19
    CKCALL _passive_horse_step
    IS x21, LG_NAVSTART, 1, "nor at its side (H)"
    PLACE x20, 0x401a000000000000, D1, D05
    ldr w9, [x20, #P_BITS]
    bic w9, w9, #PB_BRED
    str w9, [x20, #P_BITS]
    mov x0, x19
    CKCALL _passive_horse_step
    IS x21, LG_NAVSTART, 1, "nor to one that was not bred (H)"
    LEAVE
bredfoal:
    MOV32 w9, -24000
    str w9, [x0, #P_AGE]
bred:
    ldr w9, [x0, #P_BITS]
    orr w9, w9, #PB_BRED
    str w9, [x0, #P_BITS]
    ret

golems:
    ENTER 32
    bl _stub_clear
    SPAWN x19, iron_golem
    ITEM w0, iron_ingot
    CLICK x19, PR_PASS, "a whole golem needs no iron"
    PUT x19, EN_HEALTH, 0x42480000  ; 50 of 100
    CLICK x19, PR_CONSUMED, "iron"
    FEQ EN_HEALTH, 0x42960000, "mends 25"
    SOUND entity.iron_golem.repair, F1, "repair"
    ; its blow: 7.5 + rand(15), and the victim flies 0.4 up
    SPAWNO x20, zombie
    ADR x21, _stub_log
    mov w22, #0
    ESEED x19, 2
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr x9, [x9, #SP_HURT]
    mov x0, x19
    mov x1, x20
    CKCALL_REG x9
    IS x21, LG_AMOUNT, 0x41a40000, "seed 2 hits for 20.5"
    NEAR x20, EN_VEL+8, 0x3fd99999a0000000, "throws it up"
    IS x19, U_ARMS, 10, "swings its arms"
    SOUND entity.iron_golem.attack, F1, "attack"
    EVENT 4, "swing event"
    ; what it leaves alone
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr x22, [x9, #SP_SPARES]
    SPAWNO x20, creeper
    mov x0, x19
    mov x1, x20
    CKCALL_REG x22
    EQ w0, 1, "never a creeper"
    mov x0, x19
    mov x1, #1
    CKCALL_REG x22
    EQ w0, 0, "a village's golem hits players"
    ldr w9, [x19, #P_BITS]
    orr w9, w9, #PB_BUILT
    str w9, [x19, #P_BITS]
    mov x0, x19
    mov x1, #1
    CKCALL_REG x22
    EQ w0, 1, "a built one does not"
    ; cracks at three quarters
    PUT x21, LG_DAMAGES, 1
    PUT x19, EN_HEALTH, 0x42980000  ; 76
    HIT x19, 0x40000000, xzr
    SOUND entity.iron_golem.damage, F1, "cracks"
    PUT x21, LG_DAMAGES, 0
    ; H: the poppy
    mov w23, #0
1:  bl _stub_clear
    SPAWN x19, iron_golem
    SPAWN x20, villager
    PLACE x19, D05, 0x4050000000000000, D05
    ADR x9, spots
    mov w10, #24
    umaddl x9, w23, w10, x9
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    stp x10, x11, [x20, #EN_POS]
    str x12, [x20, #EN_POS+16]
    ADR x9, _ai_world
    mov w10, #AWF_BRIGHT
    str w10, [x9, #AW_FLAGS]
    ESEED x19, 5781
    ASK _gl_poppy, GL_USE
    cmp w23, #0
    cset w9, eq
    cmp w0, w9
    cset w0, eq
    CHECK "poppy to a villager within six blocks (H)", x23
    add w23, w23, #1
    cmp w23, #4
    b.lo 1b
    ADR x9, _ai_world
    str wzr, [x9, #AW_FLAGS]
    ; experience: 1..3 for a grown animal, none for a baby or a golem
    mov x0, x19
    CKCALL _passive_xp
    EQ w0, 0, "a golem gives no experience"
    SPAWN x20, cow
    ESEED x20, 3
    mov x0, x20
    CKCALL _passive_xp
    EQ w0, 3, "a cow, seed 3"
    AGE x20, -100
    mov x0, x20
    CKCALL _passive_xp
    EQ w0, 0, "a calf gives none"
    ; the hurt sound is the animal's own: a baby's
    CSTR x0, "minecraft:entity.baby_wolf.hurt"
    bl _snd_find
    mov w24, w0
    SPAWN x20, wolf
    AGE x20, -100
    HIT x20, F1, xzr
    ldr w0, [x21, #LG_VOICE]
    cmp w0, w24
    cset w0, eq
    CHECK "a pup's hurt sound", #0
    LEAVE
.section __DATA,__const
.p2align 3
spots: .double 4.5, 64, 0.5,  7, 64, 0.5,  6, 64, 6,  0.5, 69, 0.5
.text

.macro BACK e                       ; x20 = a copy of e through its NBT
    mov x0, \e
    bl copy
    mov x20, x0
.endm
latesaves:
    ENTER 32
    bl _stub_clear
    SPAWN x19, rabbit
    mov w9, #99
    strb w9, [x19, #P_VAR]
    PUT x19, U_CARROT, 40
    BACK x19
    ldrb w0, [x20, #P_VAR]
    EQ w0, 99, "RabbitType"
    IS x20, U_CARROT, 40, "MoreCarrotTicks"
    mov w9, #7                      ; H: an unknown type is brown
    strb w9, [x19, #P_VAR]
    BACK x19
    ldrb w0, [x20, #P_VAR]
    EQ w0, 0, "unknown RabbitType"
    SPAWN x19, bat
    BACK x19
    IS x20, U_HANGS, 1, "BatFlags"
    PUT x19, U_HANGS, 0
    BACK x19
    IS x20, U_HANGS, 0, "BatFlags of a flying one"
    SPAWN x19, salmon
    mov w9, #2
    strb w9, [x19, #P_VAR]
    mov w9, #PB_BUCKET
    str w9, [x19, #P_BITS]
    BACK x19
    ldrb w0, [x20, #P_VAR]
    EQ w0, 2, "salmon type"
    IS x20, EN_WIDTH, 0x3f866666, "a large one's box"
    ldr w9, [x20, #P_BITS]
    tst w9, #PB_BUCKET
    cset w0, ne
    CHECK "FromBucket", #0
    SPAWN x19, iron_golem
    mov w9, #PB_BUILT
    str w9, [x19, #P_BITS]
    BACK x19
    ldr w9, [x20, #P_BITS]
    tst w9, #PB_BUILT
    cset w0, ne
    CHECK "PlayerCreated", #0
    SPAWN x19, horse
    MOV32 w9, PB_BRED | PB_TAME | PB_OWNED
    str w9, [x19, #P_BITS]
    MOV64 x9, 0x0123456789abcdef
    MOV64 x10, 0x8877665544332211
    str x9, [x19, #P_OWNER]
    str x10, [x19, #P_OWNER+8]
    PUT x19, U_TEMPER, 61
    PUT x19, U_GRAZING, 1
    mov w9, #6
    strb w9, [x19, #P_VAR]
    mov w9, #4
    strb w9, [x19, #P_VAR2]
    MOV64 x9, 0x3fd0a3d70a3d70a4
    str x9, [x19, #U_SPEED]
    MOV64 x9, 0x3fe6666666666666
    str x9, [x19, #U_JUMP]
    PUT x19, EN_MAXHP, 0x41c80000   ; 25
    ADR x9, before
    ADR x10, healthfirst
    str x10, [x9]
    BACK x19
    IS x20, U_TEMPER, 61, "Temper"
    IS x20, U_GRAZING, 1, "EatingHaystack"
    ldrb w0, [x20, #P_VAR]
    EQ w0, 6, "horse coat"
    ldrb w0, [x20, #P_VAR2]
    EQ w0, 4, "horse markings"
    SAME x20, U_SPEED, 0x3fd0a3d70a3d70a4, "its speed"
    SAME x20, U_JUMP, 0x3fe6666666666666, "its jump"
    IS x20, EN_MAXHP, 0x41c80000, "its health"
    SAME x20, P_OWNER, 0x0123456789abcdef, "its owner"
    ldr w9, [x20, #P_BITS]
    MOV32 w10, PB_BRED | PB_TAME | PB_OWNED
    and w9, w9, w10
    cmp w9, w10
    cset w0, eq
    CHECK "Tame and Bred", #0
    ldr x9, [x20, #EN_AI]
    ldr x0, [x9, #AI_SPEEDATTR]
    EQX x0, 0x3fd0a3d70a3d70a4, "it runs at that speed"
    LEAVE

; ---------------------------------------------------------------- over the real entity.s and itement.s
.ifdef REAL_ENTITY
.macro ALL n                        ; n ticks of the whole level
    mov w20, #\n
9:  bl tickall
    subs w20, w20, #1
    b.ne 9b
.endm
.macro FLAG e, bit, want, name
    ldr w9, [\e, #EN_FLAGS]
    ubfx w0, w9, #\bit, #1
    EQ w0, \want, "\name"
.endm
tickall:                            ; one tick of the level, and of its clock
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _stub_level
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    CKCALL _ent_tick_all
    ldp x29, x30, [sp], #16
    ret
floor:                              ; an empty level with stone at y 0
    ENTER
    ADR x0, _stub_level
    bl _ent_clear
    bl _stub_clear
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w19, w0
    mov w20, #-12
1:  mov w21, #-12
2:  ADR x0, _stub_level
    mov w1, w20
    mov w2, #0
    mov w3, w21
    mov w4, w19
    mov w5, #0
    bl _lvl_set
    add w21, w21, #1
    cmp w21, #13
    b.lt 2b
    add w20, w20, #1
    cmp w20, #13
    b.lt 1b
    LEAVE
; items(x0 item name) -> w0 how many of it lie about
items:
    ENTER 48+64*8
    bl _item_find
    mov w19, w0
    mov w9, #-30
    scvtf d0, w9
    stp d0, d0, [sp]
    str d0, [sp, #16]
    fneg d0, d0
    stp d0, d0, [sp, #24]
    str d0, [sp, #40]
    ADR x0, _stub_level
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    mov w20, w0
    mov w21, #0
    add x22, sp, #48
1:  cbz w20, 2f
    ldr x9, [x22], #8
    sub w20, w20, #1
    ldr w10, [x9, #EN_STACK+SK_ITEM]
    ldr w11, [x9, #EN_STACK+SK_COUNT]
    cmp w10, w19
    csel w11, w11, wzr, eq
    add w21, w21, w11
    b 1b
2:  mov w0, w21
    LEAVE

; H: mobs.rs damage, playHurtSound: a fresh hit makes the animal wait its whole interval again before it calls. A hit
; inside the cooldown and a killing one do not.
.macro WAITS want, name
    ldrsw x10, [x19, #P_AMB]
    MOV32 w9, \want
    cmp w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm
hurtwait:
    ENTER
    bl floor
    .irp k, 0, 1
    .if \k
    SPAWN x19, horse
    .else
    SPAWN x19, cow
    .endif
    PLACE x19, D05, D1, D05
    mov w9, #0x41a00000             ; 20
    str w9, [x19, #EN_HEALTH]
    mov w9, #77
    str w9, [x19, #P_AMB]
    HIT x19, 0x3f800000, #0
    .if \k
    WAITS -400, "a hit horse waits"
    .else
    WAITS -120, "a hit cow waits"
    .endif
    ldr w0, [x19, #EN_HURTTIME]
    EQ w0, 10, "hurt time", \k
    mov w9, #77
    str w9, [x19, #P_AMB]
    HIT x19, 0x3f800000, #0         ; no more than the last one: nothing
    WAITS 77, "a hit in the cooldown does not count"
    ldr w0, [x19, #EN_HURTTIME]
    EQ w0, 10, "hurt time stays", \k
    HIT x19, 0x40400000, #0         ; stronger: it hurts, but without a sound
    WAITS 77, "a stronger one neither"
    ldr w0, [x19, #EN_HURTTIME]
    EQ w0, 10, "hurt time stays again", \k
    str wzr, [x19, #EN_INVUL]
    HIT x19, 0x42c80000, #0
    WAITS 77, "a killed one keeps its timer"
    .endr
    LEAVE

; Deaths with the real tables. A small hook for tests: no attacker, no player, no random sequences, so the
; rolls use the level's random. What main.s needs besides is in docs/PARITY-passive.md
.set LC_LEVEL, 0
.set LC_POS, 8
.set LC_DAMAGE, 68
.set LC_FLAGS, 72
.set LC_THIS, 80
.set LC_SIZE, 160
.set LE_COLOR, 12
.set LE_FLAGS, 4
.set LE_VARIANT, 16
.set LE_SIZE, 48
ondeath:                            ; the death hook: EN*, w1 damage type, x2 attacker
    ENTER LC_SIZE+LE_SIZE
    mov x19, x0
    mov w21, w1
    ldr w9, [x19, #P_AGE]           ; a baby has no table (drops.rs)
    tbnz w9, #31, 9f
    add x0, sp, #LC_SIZE
    mov x1, x19
    bl _loot_entity
    ldrb w9, [x19, #P_COLOR]
    str w9, [sp, #LC_SIZE+LE_COLOR]
    ldrb w9, [x19, #P_VAR]
    str w9, [sp, #LC_SIZE+LE_VARIANT]
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_SHEARED
    ldr w10, [sp, #LC_SIZE+LE_FLAGS]
    orr w11, w10, #16               ; LEF_SHEARED
    csel w10, w11, w10, ne
    str w10, [sp, #LC_SIZE+LE_FLAGS]
    mov x0, sp
    bl _loot_ctx_init
    ADR x9, _stub_level
    str x9, [sp, #LC_LEVEL]
    ldp x9, x10, [x19, #EN_POS]
    stp x9, x10, [sp, #LC_POS]
    ldr x9, [x19, #EN_POS+16]
    str x9, [sp, #LC_POS+16]
    str w21, [sp, #LC_DAMAGE]
    mov w9, #1                      ; LCF_POS
    str w9, [sp, #LC_FLAGS]
    add x9, sp, #LC_SIZE
    str x9, [sp, #LC_THIS]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [x19, #EN_TYPE]
    add x0, x0, x9, lsl #6          ; ET_SIZE
    ldrh w1, [x0, #ET_LOOT]
    sub w1, w1, #1
    mov x0, sp
    ADR x2, ondrop
    mov x3, #0
    bl _loot_run
    EQ w0, 0, "the table rolls"
9:  LEAVE
ondrop:                             ; ctx, const SK*
    ADR x9, dropped
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    add x9, x9, w10, uxtw #3
    ldp w11, w12, [x1]
    stp w11, w12, [x9, #8]
    ret
; dropcount(x0 item name) -> w0 how many dropped since the last reset
dropcount:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _item_find
    ADR x9, dropped
    ldr w10, [x9]
    add x9, x9, #8
    mov w11, #0
1:  cbz w10, 2f
    ldp w12, w13, [x9], #8
    cmp w12, w0
    csel w13, w13, wzr, eq
    add w11, w11, w13
    sub w10, w10, #1
    b 1b
2:  mov w0, w11
    ldp x29, x30, [sp], #16
    ret
.macro FELL item, lo, hi, name
    CSTR x0, "minecraft:\item"
    bl dropcount
    mov w22, w0
    sub w9, w0, #\lo
    cmp w9, #(\hi - \lo)
    cset w0, ls
    CHECK "\name", x22
.endm
.macro FATAL e
    ADR x9, dropped
    str wzr, [x9]
    HIT \e, 0x447a0000, xzr
.endm
deaths:
    ENTER
    bl floor
    ADR x9, _ent_g
    ADR x10, ondeath
    str x10, [x9, #G_DEATHHOOK]
    mov w20, #40                    ; forty of each: every roll lies in the table's range
1:  SPAWN x19, sheep
    mov w9, #14
    strb w9, [x19, #P_COLOR]
    FATAL x19
    FELL red_wool, 1, 1, "a red sheep drops one red wool"
    FELL mutton, 1, 2, "and one or two mutton"
    SPAWN x19, sheep
    ldr w9, [x19, #P_BITS]
    orr w9, w9, #PB_SHEARED
    str w9, [x19, #P_BITS]
    FATAL x19
    FELL white_wool, 0, 0, "a shorn sheep has no wool"
    FELL mutton, 1, 2, "but mutton"
    SPAWN x19, cow
    FATAL x19
    FELL beef, 1, 3, "one to three beef"
    FELL leather, 0, 2, "up to two leather"
    SPAWN x19, cow
    AGE x19, -100
    FATAL x19
    ADR x9, dropped
    ldr w0, [x9]
    EQ w0, 0, "a calf drops nothing"
    SPAWN x19, pig
    mov w9, #100
    str w9, [x19, #EN_FIRE]
    FATAL x19
    FELL cooked_porkchop, 1, 3, "a burning pig is cooked"
    FELL porkchop, 0, 0, "and not raw"
    SPAWN x19, chicken
    FATAL x19
    FELL chicken, 1, 1, "one chicken"
    FELL feather, 0, 2, "up to two feathers"
    ADR x0, _stub_level
    bl _ent_clear
    subs w20, w20, #1
    b.ne 1b
    ADR x9, _ent_g
    str xzr, [x9, #G_DEATHHOOK]
    LEAVE
.zerofill __DATA,__bss,dropped,512,3

live:
    ENTER 32
    ADR x28, gst
    ; a cow falls on the floor, is hurt and dies
    bl floor
    SPAWN x19, cow
    PLACE x19, D05, 0x4008000000000000, D05
    ALL 30
    SAME x19, EN_POS+8, D1, "a cow lands on the floor"
    FLAG x19, 1, 1, "and stands"
    HIT x19, 0x40400000, xzr
    EQ w0, 1, "three damage"
    FEQ EN_HEALTH, 0x40e00000, "ten less three"
    CSTR x0, "minecraft:entity.cow.hurt"
    bl heard
    CHECK "its hurt sound", #0
    ALL 21
    HIT x19, 0x41200000, xzr
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    cset w0, ls
    CHECK "ten more kill it", #0
    CSTR x0, "minecraft:entity.cow.death"
    bl heard
    CHECK "its death sound", #0
    ALL 21
    ADR x0, _stub_level
    bl count
    EQ w0, 0, "gone after its death"
    ; a pup's hurt sound comes through the shared rules, a grown wolf's again after it
    bl floor
    SPAWN x19, wolf
    AGE x19, -100
    HIT x19, F1, xzr
    CSTR x0, "minecraft:entity.baby_wolf.hurt"
    bl heard
    CHECK "a pup's own voice", #0
    ; growing: one tick from grown
    AGE x19, -1
    FLAG x19, 7, 1, "a baby"
    ldr w21, [x19, #EN_HEIGHT]
    ALL 1
    IS x19, P_AGE, 0, "grown up"
    FLAG x19, 7, 0, "no baby any more"
    ldr w9, [x19, #EN_HEIGHT]
    cmp w9, w21
    cset w0, hi
    CHECK "and taller", #0
    ; a chicken floats down unhurt and lays its egg
    bl floor
    SPAWN x19, chicken
    PLACE x19, D05, 0x402c000000000000, D05
    PUT x19, U_EGG, 1000
    ALL 20
    ldr d0, [x19, #EN_VEL+8]
    fmov d1, #-0.125
    fcmp d0, d1
    cset w0, gt
    CHECK "a falling chicken never gets fast", #0
    ALL 200
    SAME x19, EN_POS+8, D1, "it landed"
    ldp s0, s1, [x19, #EN_HEALTH]
    fcmp s0, s1
    cset w0, eq
    CHECK "unhurt", #0
    PUT x19, U_EGG, 1
    ldrb w9, [x19, #P_VAR]
    strb wzr, [x19, #P_VAR]
    ALL 1
    CSTR x0, "minecraft:egg"
    bl items
    EQ w0, 1, "one egg on the floor"
    ldr w9, [x19, #U_EGG]
    sub w9, w9, #1000
    sub w9, w9, #1000
    sub w9, w9, #1000
    sub w9, w9, #1000
    sub w9, w9, #1000
    sub w9, w9, #1000
    mov w10, #6000
    cmp w9, w10
    cset w0, lo
    CHECK "the next in 6000..11999", #0
    ; shearing: one to three wool of its colour, then grass brings it back
    bl floor
    SPAWN x19, sheep
    mov w9, #14
    strb w9, [x19, #P_COLOR]
    ITEM w0, shears
    CLICK x19, PR_TOOL, "shears"
    CSTR x0, "minecraft:red_wool"
    bl items
    sub w9, w0, #1
    cmp w9, #3
    cset w0, lo
    CHECK "one to three red wool", #0
    mov x0, x19
    CKCALL _passive_ate
    ldr w9, [x19, #P_BITS]
    and w0, w9, #PB_SHEARED
    EQ w0, 0, "grass grows the wool back"
    ; breeding in the real pool
    bl floor
    SPAWN x19, cow
    SPAWN x21, cow
    mov x0, x19
    mov x1, x21
    CKCALL _passive_breed
    IS x19, P_AGE, 6000, "a pause of 6000 (H)"
    IS x21, P_AGE, 6000, "for both (H)"
    ADR x0, _stub_level
    bl count
    cmp w0, #3
    cset w0, hs
    CHECK "a calf", #0
    bl newest
    mov x22, x0
    IS x22, P_AGE, -24000, "that grows for 24000 (H)"
    FLAG x22, 7, 1, "a baby cow"
    ; a rabbit's hop: up by 0.2 and the kick in the first tick
    bl floor
    SPAWN x19, rabbit
    ALL 2
    str wzr, [x19, #U_WASGND]
    WANT x19, D05, 0, D5, 0x3fe3333333333333
    ALL 10
    SAME x19, EN_POS+8, D1, "waits on the floor"
    ALL 1
    NEAR x19, EN_POS+8, 0x3ff488020047e3ff, "is 0.2832 up"
    ALL 30
    IS x19, EN_HEALTH, 0x40400000, "a hop does not hurt"
    ; a cod out of the water jumps about, a squid just falls
    bl floor
    SPAWN x19, cod
    SPAWN x21, squid
    PLACE x21, 0x400c000000000000, 0x4008000000000000, D05
    ALL 3
    ldr d0, [x19, #EN_POS+8]
    fmov d1, #1.0
    fcmp d0, d1
    cset w0, gt
    CHECK "the cod flops", #0
    ALL 60
    SAME x21, EN_POS+8, D1, "the squid lies on the floor"
    ; in water the cod neither sinks nor drowns
    BLOCK 0, 1, 0, water
    BLOCK 0, 2, 0, water
    ; a bat hangs from the ceiling, and flies when that is gone
    bl floor
    BLOCK 0, 5, 0, stone
    SPAWN x19, bat
    PLACE x19, D05, 0x4010000000000000, D05
    ALL 40
    IS x19, U_HANGS, 1, "the bat hangs"
    NEAR x19, EN_POS+8, 0x4010666666666666, "from the stone"
    BLOCK 0, 5, 0, air
    mov w20, #60
    mov w21, #1
6:  bl tickall
    ldp d0, d1, [x19, #EN_POS]      ; past the edge there is no floor to stay above
    ldr d2, [x19, #EN_POS+16]
    fabs d0, d0
    fabs d2, d2
    fmaxnm d0, d0, d2
    fmov d2, #12.0
    fcmp d0, d2
    b.gt 7f
    fmov d2, #1.0
    fcmp d1, d2
    csel w21, w21, wzr, ge
    subs w20, w20, #1
    b.ne 6b
7:  mov w0, w21
    CHECK "it flies above the floor", #0
    ; the golem's blow
    bl floor
    SPAWN x19, iron_golem
    SPAWNO x21, zombie
    ALL 2
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr x9, [x9, #SP_HURT]
    mov x0, x19
    mov x1, x21
    CKCALL_REG x9
    EQ w0, 1, "the golem hits"
    ldr s0, [x21, #EN_HEALTH]
    fmov s1, #13.0
    fcmp s0, s1
    cset w0, ls
    CHECK "for seven or more", #0
    ldr d0, [x21, #EN_VEL+8]
    MOV64 x9, 0x3fd3333333333333
    fmov d1, x9
    fcmp d0, d1
    cset w0, gt
    CHECK "and up it goes", #0
    LEAVE

heard:                              ; x0 sound name -> 1 when it is among the sounds so far
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _snd_find
    ADR x9, _stub_sounds
    ldr w10, [x9]
    add x9, x9, #16
    mov w11, w0
    mov w0, #0
1:  cbz w10, 2f
    ldr w12, [x9], #16
    sub w10, w10, #1
    cmp w12, w11
    b.ne 1b
    mov w0, #1
2:  ldp x29, x30, [sp], #16
    ret
.zerofill __DATA,__bss,tally,16,3   ; count, last
.text
tallyone:
    ADR x9, tally
    ldr x10, [x9]
    add x10, x10, #1
    stp x10, x0, [x9]
    ret
count:                              ; x0 LVL* -> w0 entities
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, tally
    stp xzr, xzr, [x9]
    ADR x1, tallyone
    bl _ent_each
    ADR x9, tally
    ldr w0, [x9]
    ldp x29, x30, [sp], #16
    ret
newest:                             ; -> x0 the cow that joined last
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, tally
    stp xzr, xzr, [x9]
    ADR x0, _stub_level
    ADR x1, tallycow
    bl _ent_each
    ADR x9, tally
    ldr x0, [x9, #8]
    ldp x29, x30, [sp], #16
    ret
tallycow:
    ldrb w9, [x0, #P_SPEC]
    cmp w9, #SP_COW+1
    b.eq tallyone
    ret
.endif

; ---------------------------------------------------------------- with the real aicore.s and path.s
.ifdef REAL_AI
.macro PLAYERAT x, y, z, item       ; the local player, 1.8 high, with that in the main hand
    CSTR x0, "minecraft:\item"
    bl _item_find
    mov w1, w0
    MOV64 x9, \x
    fmov d0, x9
    MOV64 x9, \y
    fmov d1, x9
    MOV64 x9, \z
    fmov d2, x9
    bl playerat
.endm
.macro CLOSER e, x, z, dist, name   ; within dist (whole blocks) of that spot, seen from above
    mov x0, \e
    MOV64 x9, \x
    fmov d1, x9
    MOV64 x9, \z
    fmov d2, x9
    bl flatdist
    mov w9, #\dist
    scvtf d1, w9
    fcmp d0, d1
    cset w0, ls
    CHECK "\name", #0
.endm
.macro FARTHER e, x, z, dist, name
    mov x0, \e
    MOV64 x9, \x
    fmov d1, x9
    MOV64 x9, \z
    fmov d2, x9
    bl flatdist
    mov w9, #\dist
    scvtf d1, w9
    fcmp d0, d1
    cset w0, gt
    CHECK "\name", #0
.endm
playerat:
    ADR x9, _ai_player
    ADR x10, _stub_level
    str x10, [x9, #PV_LEVEL]
    mov w10, #(TIF_ALIVE | TIF_PRESENT)
    str w10, [x9, #PV_FLAGS]
    fmov s3, #20.0
    str s3, [x9, #PV_HEALTH]
    stp d0, d1, [x9, #PV_POS]
    str d2, [x9, #PV_POS+16]
    fmov d3, #1.625
    fadd d3, d1, d3
    str d3, [x9, #PV_EYEY]
    MOV64 x10, 0x3fd3333333333333   ; half of 0.6
    fmov d3, x10
    fsub d4, d0, d3
    stp d4, d1, [x9, #PV_BOX]
    fsub d4, d2, d3
    str d4, [x9, #PV_BOX+16]
    fadd d4, d0, d3
    str d4, [x9, #PV_BOX+24]
    MOV64 x10, 0x3ffccccccccccccd   ; 1.8
    fmov d5, x10
    fadd d5, d1, d5
    str d5, [x9, #PV_BOX+32]
    fadd d4, d2, d3
    str d4, [x9, #PV_BOX+40]
    str w1, [x9, #PV_MAIN]
    str wzr, [x9, #PV_OFF]
    ret
flatdist:                           ; x0 EN*, d1 x, d2 z -> d0
    ldr d3, [x0, #EN_POS]
    ldr d4, [x0, #EN_POS+16]
    fsub d3, d3, d1
    fsub d4, d4, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fadd d3, d3, d4
    fsqrt d0, d3
    ret
noplayer:
    ADR x9, _ai_player
    str wzr, [x9, #PV_FLAGS]
    str xzr, [x9, #PV_LEVEL]
    ret
; paint(x0 state name): the floor made of that
paint:
    ENTER
    bl _st_find
    mov w19, w0
    mov w20, #-12
1:  mov w21, #-12
2:  ADR x0, _stub_level
    mov w1, w20
    mov w2, #0
    mov w3, w21
    mov w4, w19
    mov w5, #0
    bl _lvl_set
    add w21, w21, #1
    cmp w21, #13
    b.lt 2b
    add w20, w20, #1
    cmp w20, #13
    b.lt 1b
    LEAVE

.set D65, 0x401a000000000000        ; 6.5
.set DN55, 0xc016000000000000       ; -5.5
minds:
    ENTER 32
    ; hurt, a cow runs (Horizon's panic: speed 2, five blocks around)
    bl floor
    bl noplayer
    SPAWN x19, cow
    ALL 3
    SPAWNO x21, zombie
    mov w9, #EF2_ALIVE
    str w9, [x21, #EN_FLAGS]
    HIT x19, F1, x21
    mov w22, #0                     ; the farthest it gets in 100 ticks
    mov w23, #0
1:  bl tickall
    mov x0, x19
    GOT x1, _gl_panic
    bl _ai_goal_running
    orr w23, w23, w0
    mov x0, x19
    fmov d1, #0.5
    fmov d2, #0.5
    bl flatdist
    fmov d1, #2.0
    fcmp d0, d1
    cset w9, gt
    orr w22, w22, w9
    add w24, w24, #1
    subs w20, w20, #1
    cmn w20, #100
    b.gt 1b
    EQ w23, 1, "a hurt cow panics"
    EQ w22, 1, "and runs away"
    ; it comes for wheat and for nothing else
    bl floor
    SPAWN x19, cow
    PLACE x19, DN55, D1, D05
    PLAYERAT D05, D1, D05, carrot
    mov x0, x19
    GOT x1, _gl_tempt
    bl _ai_goal_running
    mov w23, w0
    mov w22, #100
1:  bl tickall
    mov x0, x19
    GOT x1, _gl_tempt
    bl _ai_goal_running
    orr w23, w23, w0
    subs w22, w22, #1
    b.ne 1b
    EQ w23, 0, "a carrot does not tempt a cow"
    PLACE x19, DN55, D1, D05
    PLAYERAT D05, D1, D05, wheat
    ALL 120
    CLOSER x19, D05, D05, 3, "wheat does"
    ; the others with theirs
    .irp what, pig, sheep, chicken, rabbit
    bl floor
    SPAWN x19, \what
    PLACE x19, DN55, D1, D05
    .ifc \what,pig
    PLAYERAT D05, D1, D05, carrot
    .endif
    .ifc \what,sheep
    PLAYERAT D05, D1, D05, wheat
    .endif
    .ifc \what,chicken
    PLAYERAT D05, D1, D05, wheat_seeds
    .endif
    .ifc \what,rabbit
    PLAYERAT D05, D1, D05, dandelion
    .endif
    ALL 160
    CLOSER x19, D05, D05, 3, "\what comes for its food"
    .endr
    ; two fed cows find each other: a calf, a pause, and the calf stays near
    bl floor
    SPAWN x19, cow
    SPAWN x21, cow
    PLACE x21, 0x4012000000000000, D1, D05
    PLAYERAT 0x4004000000000000, D1, 0x4014000000000000, stick
    ITEM w0, wheat, 2
    CLICK x19, PR_CONSUMED, "fed"
    CLICK x21, PR_CONSUMED, "both"
    ALL 200
    bl noplayer
    ADR x0, _stub_level
    bl newest
    mov x22, x0
    ldr w9, [x22, #P_AGE]
    add w9, w9, #1, lsl #12
    cmp w9, #0
    cset w0, lt
    CHECK "a calf is born", #0
    ldr w9, [x19, #P_AGE]
    sub w9, w9, #1, lsl #12
    mov w10, #1904                  ; 4097..6000
    sub w9, w9, #1
    cmp w9, w10
    cset w0, lo
    CHECK "the parents rest", #0
    IS x19, P_LOVE, 0, "no more love"
    PLACE x19, D05, D1, D05
    PLACE x21, 0x4004000000000000, D1, D05
    PLACE x22, DN55, D1, D05
    ALL 100
    ldr d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    mov x0, x22
    bl flatdist
    fmov d8, d0
    ldr d1, [x21, #EN_POS]
    ldr d2, [x21, #EN_POS+16]
    mov x0, x22
    bl flatdist
    fminnm d0, d0, d8
    fmov d1, #5.0
    fcmp d0, d1
    cset w0, ls
    CHECK "the calf follows a parent", #0
    ; a shorn sheep on grass has its wool back some day, and the grass is dirt there
    bl floor
    CSTR x0, "minecraft:grass_block[snowy=false]"
    bl paint
    SPAWN x19, sheep
    mov w9, #PB_SHEARED
    str w9, [x19, #P_BITS]
    mov w22, #20000
1:  bl tickall
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_SHEARED
    b.eq 2f
    subs w22, w22, #1
    b.ne 1b
2:  ldr w9, [x19, #P_BITS]
    and w0, w9, #PB_SHEARED
    EQ w0, 0, "the wool grew back"
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    mov w2, #0
    fcvtms w3, d2
    ADR x0, _stub_level
    bl _lvl_get
    mov w23, w0
    CSTR x0, "minecraft:dirt"
    bl _st_find
    cmp w0, w23
    cset w0, eq
    CHECK "it stands on bare dirt", #0
    ; a tame wolf follows, and sits when told
    bl floor
    SPAWN x19, wolf
    MINE x19
    PLACE x19, DN55, D1, D05
    PLAYERAT 0x4016000000000000, D1, D05, stick
    mov w20, #120                   ; once there it may stroll off again, so the nearest it came counts
    fmov d8, #31.0
6:  bl tickall
    mov x0, x19
    MOV64 x9, 0x4016000000000000
    fmov d1, x9
    fmov d2, #0.5
    bl flatdist
    fminnm d8, d8, d0
    subs w20, w20, #1
    b.ne 6b
    fmov d0, #2.0                   ; Lp_wolfowner stops at 2 blocks
    fcmp d8, d0
    cset w0, ls
    CHECK "a tame wolf comes along", #0
    CLICK x19, PR_USED, "sit"
    ALL 20                          ; it slides on for some ticks
    ldr x22, [x19, #EN_POS]
    PLAYERAT 0xc018000000000000, D1, D05, stick
    ALL 100
    ldr x9, [x19, #EN_POS]
    cmp x9, x22
    cset w0, eq
    CHECK "a sitting one stays", #0
    ; the golem goes for a zombie and kills it, a creeper it leaves alone
    bl floor
    bl noplayer
    SPAWN x19, iron_golem
    SPAWNO x21, zombie
    PLACE x21, D65, D1, D05
    SPAWNO x22, creeper
    PLACE x22, DN55, D1, D05
    mov w23, #400
1:  bl tickall
    ldr s0, [x21, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 2f
    subs w23, w23, #1
    b.ne 1b
2:  cmp w23, #0
    cset w0, gt
    CHECK "the golem kills the zombie", #0
    ldp s0, s1, [x22, #EN_HEALTH]
    fcmp s0, s1
    cset w0, eq
    CHECK "but not the creeper", #0
    ; the rest just lives for a minute without leaving the floor's height
    bl floor
    .irp what, rabbit, horse, villager, bat, squid, cod
    SPAWN x19, \what
    .endr
    ALL 1200
    ADR x0, _stub_level
    bl count
    EQ w0, 4, "a minute later only squid and cod are dead"
    LEAVE
.endif
