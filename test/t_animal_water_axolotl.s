; animal_water_axolotl.s and animal_water_brain.s over the real entities, paths, items and data pack:
;   python3 test/animal_water_ref.py
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1" TN=animal_water_axolotl tools/t.sh animal_water animal_land_ops \
;     animal_water_brain animal_water_axolotl animal_water_dolphin animal_water_frog animal_water_allay animal_water_nautilus animal_land \
;     animal_land_goat passive nbt rng jmath json pack entity ../test/stub_piston itement item loot player blocks aicore path ray ../test/stub_passive
; axo.bin: packs, hits and births worked out by test/animal_water_ref.py from the Rust source alone. The other numbers are
; arithmetic from axolotl.rs, animal_brain.rs, aquatic.rs and ai.rs.
.set AWATER_DEFS_ONLY, 1
.include "test.inc"
.include "parity.inc"
.include "../animal_water.s"
.set BRAIN_DEFS_ONLY, 1
.include "../animal_water_brain.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.include "../../test/animal_water_help.inc"

.set VAR, EN_DATA0
.set EASE, EN_DATA0+4
.set BABYANIM, EN_DATA0+20
.set FM24000, -24000
.zerofill __DATA,__bss,orbs,16,3        ; how many, the last amount
.text

FN _main
    ENTER 64
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP animal_water_axolotl: no data pack"
    bl _puts
    b Ldone
1:  bl setup
    ADR x9, _passive_orb_fn
    ADR x10, onorb
    str x10, [x9]
    ADR x9, _passive_mob_drops
    mov w10, #1
    str w10, [x9]
    bl records
    ADR x9, _ent_g                  ; the same start for the rest, with and without the records
    mov x10, #1
    str x10, [x9, #G_SEED]
    str wzr, [x9, #G_NEXTID]
    bl body
    bl air
    bl dead
    bl feeding
    bl growing
    bl loving
    bl hunting
    bl thanks
    bl alone
    bl looks
    bl keeping
    bl tadpole
Ldone:
    CSTR x0, "animal_water_axolotl"
    bl _t_done
    LEAVE

onorb:                              ; (LVL*, w1 amount, d0-d2)
    ADR x9, orbs
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
.macro SAME w, off, name            ; w against the record's word
    ldr w9, [x22, #\off]
    cmp \w, w9
    cset w0, eq
    CHECK "\name", x21
.endm
.macro SAMEX x, off, name
    ldr x9, [x22, #\off]
    cmp \x, x9
    cset w0, eq
    CHECK "\name", x21
.endm
.macro SEED at, off                 ; the random at \at from the record
    add x0, \at, #\off
    ldr w1, [x22]
    bl _lr_seed
.endm

; ---------------------------------------------------------------- packs, hits, births
records:
    ENTER
    mov w0, #1
    bl tank
    CSTR x0, "build/t_animal_water/axo.bin"
    ADR x1, recn
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP records: run test/animal_water_ref.py"
    bl _puts
    LEAVE
1:  mov x20, x0
    mov w21, #0
2:  mov w9, #48
    umaddl x22, w21, w9, x20
    cmp w21, #256
    b.hs 5f
    ldr w9, [x22, #4]
    cbnz w9, 3f
    ADR x9, pack4
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ADR x0, _stub_level
    bl _ent_clear
    ADR x9, _stub_level
    SEED x9, LVL_RNG
3:  SPAWN x24, axolotl
    ADR x1, _stub_level
    mov w2, #0
    ADR x3, pack4
    CKCALL _awater_finalize_g
    ldr w0, [x24, #VAR]
    SAME w0, 8, "pack: colour"
    ldr w0, [x24, #W_DFLAGS]
    ubfx w0, w0, #1, #1
    SAME w0, 12, "pack: left hand"
    ldr w0, [x24, #W_AGE]
    SAME w0, 16, "pack: age"
    ldr x0, [x24, #W_FOLLOW]
    SAMEX x0, 24, "pack: follow range"
    ADR x9, _stub_level
    ldr x0, [x9, #LVL_RNG]
    SAMEX x0, 32, "pack: random after"
    b 9f
5:  cmp w21, #512
    b.hs 7f
    ADR x0, _stub_level             ; a hit
    bl _ent_clear
    SPAWN x24, axolotl, DHALF, 0x4008000000000000, DHALF
    ldr w9, [x22, #20]
    cbz w9, 51f
    NOAI x24, 1
51: NOBITS x24, EF2_INWATER
    ldr w9, [x22, #12]
    cbz w9, 52f
    BITS x24, EF2_INWATER
52: ldr w9, [x22, #4]
    str w9, [x24, #EN_HEALTH]
    SEED x24, EN_RNG
    mov x0, x24
    mov w1, #0
    ldr s0, [x22, #8]
    ldr w2, [x22, #16]
    CKCALL _ax_hurt
    mov x0, x24
    CKCALL _brain_dead
    SAME w0, 24, "hit: plays dead"
    ldr x0, [x24, #EN_RNG]
    SAMEX x0, 32, "hit: random after"
    b 9f
7:  ADR x0, _stub_level             ; a birth
    bl _ent_clear
    SPAWN x24, axolotl, DHALF, 0x4008000000000000, DHALF
    SPAWN x25, axolotl, DHALF, 0x4008000000000000, DHALF
    ldp w9, w10, [x22, #4]
    str w9, [x24, #VAR]
    str w10, [x25, #VAR]
    SEED x24, EN_RNG
    mov x0, x24
    mov x1, x25
    CKCALL _awater_breed
    mov x26, x0
    ldr w0, [x26, #VAR]
    SAME w0, 12, "birth: colour"
    ADR x9, orbs
    ldr w0, [x9, #4]
    SAME w0, 16, "birth: experience"
    ldr x0, [x24, #EN_RNG]
    SAMEX x0, 32, "birth: random after"
9:  add w21, w21, #1
    cmp w21, #768
    b.lo 2b
    IS x26, W_AGE, FM24000, "a child is young"
    IS x24, W_AGE, 6000, "its parents rest"
    IS x25, W_AGE, 6000, "both"
    ldr w0, [x26, #EN_FLAGS]
    mov w9, #(EF2_BABY | EF2_PERSIST)
    and w0, w0, w9
    EQ w0, EF2_BABY | EF2_PERSIST, "it is small and stays"
    mov x0, x20
    bl _rt_free
    LEAVE

; ---------------------------------------------------------------- what it is
body:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, axolotl
    IS x19, EN_MAXHP, 0x41600000, "14 health"
    IS x19, EN_AIR, 6000, "air for five minutes"
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_MALUS+4*PT_NEARFIRE]
    EQ w0, 0x41800000, "16 beside a fire"
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_MALUS+4*PT_FIRE]
    EQ w0, 0xbf800000, "never through one"
    IS x19, EN_WIDTH, 0x3f400000, "0.75 wide"
    IS x19, EN_HEIGHT, 0x3ed70a3d, "0.42 high"
    mov x0, x19
    mov w1, #-24000
    CKCALL _awater_set_age
    IS x19, EN_WIDTH, 0x3ec00000, "young: 0.375"
    IS x19, EN_HEIGHT, 0x3e570a3d, "0.21"
    IS x19, E_EYE, 0x3dc00000, "eyes at 0.09375"
    ; the ambient sound: in water, on land, playing dead
    mov x0, x19
    CKCALL _ax_call
    mov w20, w1
    CSTR x0, "minecraft:entity.axolotl.idle_air"
    bl _snd_find
    cmp w20, w0
    cset w0, eq
    CHECK "on land idle_air", #0
    BITS x19, EF2_INWATER
    mov x0, x19
    CKCALL _ax_call
    mov w20, w1
    CSTR x0, "minecraft:entity.axolotl.idle_water"
    bl _snd_find
    cmp w20, w0
    cset w0, eq
    CHECK "in water idle_water", #0
    mov x0, x19
    mov w1, #200
    mov x2, #-1
    CKCALL _brain_play_dead
    mov x0, x19
    CKCALL _ax_call
    EQ w1, -1, "silent while it plays dead"
    LEAVE

; one less a tick on land, 2 damage at -20, all of it again in water
air:
    ENTER
    mov w0, #0
    bl tank
    SPAWN x19, axolotl
    ALL 100
    IS x19, EN_AIR, 5900, "100 ticks on land"
    MOV32 w9, 0x41600000
    str w9, [x19, #EN_HEALTH]
    PUT x19, EN_AIR, -18
    ALL 1
    IS x19, EN_AIR, -19, "nearly dry"
    IS x19, EN_HEALTH, 0x41600000, "unhurt"
    ALL 1
    IS x19, EN_AIR, 0, "it starts again at 0"
    IS x19, EN_HEALTH, 0x41400000, "2 damage"
    NOAI x19, 1
    PUT x19, EN_AIR, 5990
    ALL 2
    IS x19, EN_AIR, 5998, "without AI four back a tick"
    ALL 1
    IS x19, EN_AIR, 6000, "up to all of it"
    mov w0, #1
    bl tank
    SPAWN x19, axolotl, DHALF, 0x4008000000000000, DHALF
    ALL 2
    PUT x19, EN_AIR, 17
    ALL 1
    IS x19, EN_AIR, 6000, "in water at once"
    LEAVE

; 200 ticks: it does not move of its own, then it is itself again
dead:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, axolotl, DHALF, 0x4008000000000000, DHALF
    SPAWN x23, glow_squid, 0x4018000000000000, 0x4008000000000000, 0x4018000000000000
    NOAI x23, 1
    ALL 40
    CSTR x0, "minecraft:damage_type" ; without somebody who hurt it, PlayDead does not start
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #0.5
    mov x2, x23
    bl _ent_hurt
    mov x0, x19
    mov w1, #200
    mov x2, #-1
    CKCALL _brain_play_dead
    ALL 70                          ; the knock wears off
    ldr w0, [x19, #EASE]
    EQ w0, F1, "the pose is reached"
    mov w22, #110                   ; its move control rests (ai.rs): one that swam glides on, and the drive only fades, by 0.98f a tick
    mov w24, #0
1:  ldr s8, [x19, #EN_MOVE+8]
    MOV32 w9, 0x3f7ae148
    fmov s0, w9
    fmul s8, s8, s0
    bl tickall
    ldr s0, [x19, #EN_MOVE+8]
    fcmp s0, s8
    cinc w24, w24, ne
    subs w22, w22, #1
    b.ne 1b
    EQ w24, 0, "it drives itself no longer"
    mov x0, x19
    CKCALL _brain_dead
    EQ w0, 1, "after 180 ticks still"
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:regeneration"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    bl _ent_effect
    EQ w0, 0, "and it heals"
    ALL 23
    mov x0, x19
    CKCALL _brain_dead
    EQ w0, 0, "after 203 no more"
    LEAVE

; ---------------------------------------------------------------- clicks
feeding:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, axolotl, DHALF, 0x4008000000000000, DHALF
    HELD tropical_fish_bucket
    bl click
    EQ w0, PR_SWAPPED, "a bucket of tropical fish"
    ISBUCKET water_bucket
    IS x19, W_LOVE, 600, "in love"
    bl click
    EQ w0, PR_HANDLED, "it wants no second one"
    HELD tropical_fish
    bl click
    EQ w0, PR_PASS, "a dead fish is no food"
    PUT x19, W_LOVE, 0
    PUT x19, W_AGE, 100
    HELD tropical_fish_bucket
    bl click
    EQ w0, PR_HANDLED, "nor while it rests"
    ; a young one grows by a tenth of what is left
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
    bl click
    EQ w0, PR_SWAPPED, "a young one eats"
    IS x19, W_AGE, -21600, "and is 2400 ticks older"
    IS x19, W_FORCED, 2400, "forced"
    IS x19, W_FTIMER, 40, "with particles"
    IS x19, W_LOVE, 0, "without love"
    ; golden dandelion
    HELD golden_dandelion
    bl quiet
    bl click
    EQ w0, PR_CONSUMED, "a golden dandelion"
    CSTR x0, "minecraft:item.golden_dandelion.use"
    bl heard
    EQ w0, 1, "its sound"
    IS x19, W_AGE, FM24000, "from the beginning"
    ldr w0, [x19, #W_BITS]
    and w0, w0, #WB_LOCKED
    EQ w0, WB_LOCKED, "locked"
    bl click
    EQ w0, PR_PASS, "not again within two seconds"
    ALL 50
    IS x19, W_AGE, FM24000, "it does not grow"
    HELD tropical_fish_bucket
    bl click
    EQ w0, PR_HANDLED, "nor by food"
    HELD golden_dandelion
    bl click
    EQ w0, PR_CONSUMED, "another one"
    ALL 50
    IS x19, W_AGE, -23950, "and it grows again"
    LEAVE

; growing up: what was forced becomes a pause
growing:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, axolotl, DHALF, 0x4008000000000000, DHALF
    mov x0, x19
    mov w1, #-3
    bl _awater_set_age
    ALL 2
    IS x19, W_AGE, -1, "still young"
    ALL 1
    IS x19, W_AGE, 0, "grown up"
    IS x19, EN_WIDTH, 0x3f400000, "and large"
    PUT x19, W_AGE, 3
    ALL 2
    IS x19, W_AGE, 1, "a pause runs out"
    mov x0, x19
    mov w1, #-30
    bl _awater_set_age
    PUT x19, W_FORCED, 500
    mov x0, x19
    mov w1, #2
    CKCALL _awater_age_up
    IS x19, W_AGE, 530, "forced share as a pause"
    LEAVE

; two in love find each other, and there is a third
loving:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, axolotl, DHALF, 0x4008000000000000, DHALF
    SPAWN x20, axolotl, 0x4010000000000000, 0x4008000000000000, 0x4010000000000000
    ADR x9, orbs
    str xzr, [x9]
    HELD tropical_fish_bucket
    bl click
    mov x21, x19
    mov x19, x20
    bl click
    mov x19, x21
    mov w22, #600
1:  bl tickall
    ldr w9, [x19, #W_AGE]
    cbnz w9, 2f
    subs w22, w22, #1
    b.ne 1b
2:  ldr w0, [x19, #W_AGE]           ; its own brain had the child: it counted once since. The partner's did: not yet
    mov w9, #5999
    sub w0, w0, w9
    cmp w0, #1
    cset w0, ls
    CHECK "they had a child", #0
    ldr w0, [x20, #W_AGE]           ; the partner may have counted once in this tick
    mov w9, #5999
    sub w0, w0, w9
    cmp w0, #1
    cset w0, ls
    CHECK "and both rest", #0
    ADR x9, orbs
    ldr w0, [x9]
    EQ w0, 1, "one orb"
    ; at least the 60 ticks of AnimalMakeLove, in love no longer
    mov w9, #600
    sub w9, w9, w22
    cmp w9, #60
    cset w0, hs
    CHECK "not at once", #0
    IS x19, W_LOVE, 0, "and love is over"
    LEAVE

; ---------------------------------------------------------------- hunting
; it finds a tropical fish, bites it to death, and then has enough for 2400 ticks
hunting:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, axolotl, DHALF, 0x4008000000000000, DHALF
    SPAWN x20, tropical_fish, 0x4010000000000000, 0x4008000000000000, DHALF
    bl quiet
    mov w22, #6000
1:  str wzr, [x19, #EN_NOACTION]    ; as spawn.s does while a player is near: else the fish rests for good after 100 ticks. One on
    str wzr, [x20, #EN_NOACTION]    ; the bottom cannot be reached: above a floor is WATER_BORDER, no path leads down into it (path.rs)
    bl tickall
    ldr s0, [x20, #EN_HEALTH]
    fcmp s0, #0.0
    b.ls 2f
    subs w22, w22, #1
    b.ne 1b
2:  cmp w22, #0
    cset w0, ne
    CHECK "it catches the fish", #0
    CSTR x0, "minecraft:entity.axolotl.attack"
    bl heard
    cmp w0, #0
    cset w0, ne
    CHECK "with its sound", #0
    ALL 5
    mov x0, x19
    CKCALL _brain_of
    mov x21, x0
    ldr w0, [x21, #BR_HAVE]
    ubfx w0, w0, #M_HUNTCD, #1
    EQ w0, 1, "then it has enough"
    ldr x0, [x21, #BR_TTLS+8*M_HUNTCD]
    mov x9, #2390
    cmp x0, x9
    cset w10, hs
    mov x9, #2400
    cmp x0, x9
    cset w0, ls
    and w0, w0, w10
    CHECK "for 2400 ticks", #0
    SPAWN x20, tropical_fish, 0x4000000000000000, 0x4008000000000000, DHALF
    ALL 400
    IS x20, EN_HEALTH, 0x40400000, "the next one lives"
    LEAVE

; the player kills what it is after: thanks, when they are within 20 blocks of it; not for its own kill
onthanks:
    ADR x9, orbs
    ldr w10, [x9, #8]
    add w10, w10, #1
    str w10, [x9, #8]
    ret
ondeath:                            ; as alive.s: (EN*, type, attacker)
    mov x1, x2
    b _brain_killed
thanks:
    ENTER
    ADR x9, _ent_g
    ADR x10, ondeath
    str x10, [x9, #G_DEATHHOOK]
    ADR x9, _brain_support_fn
    ADR x10, onthanks
    str x10, [x9]
    ADR x9, orbs
    str wzr, [x9, #8]
    mov w25, #0                     ; 0 near, 1 too far, 2 its own kill
1:  mov w0, #1
    bl tank
    AT DHALF, 0x4020000000000000, DHALF ; (0.5, 8, 0.5)
    cmp w25, #1
    b.ne 2f
    MOV64 x9, 0x4042000000000000    ; 36
    fmov d2, x9
2:  mov w0, #0
    bl playerat
    SPAWN x19, axolotl, DHALF, 0x4008000000000000, DHALF
    SPAWN x20, tropical_fish, 0x4004000000000000, 0x4008000000000000, DHALF
    mov x0, x19
    bl _brain_of
    mov x21, x0
    mov w22, #200
3:  bl tickall
    ldr w9, [x21, #BR_HAVE]
    tbnz w9, #M_ATTACK, 4f
    subs w22, w22, #1
    b.ne 3b
4:  cmp w22, #0
    cset w0, ne
    CHECK "it goes for the fish", x25
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    mov w1, w0
    mov x0, x20
    fmov s0, #20.0
    mov x2, #1
    cmp w25, #2
    csel x2, x19, x2, eq
    bl _ent_hurt
    ALL 3
    ldr w0, [x21, #BR_HAVE]
    ubfx w0, w0, #M_ATTACK, #1
    EQ w0, 0, "it lets go"
    ADR x9, orbs
    ldr w0, [x9, #8]
    cmp w0, #1
    cset w0, eq
    CHECK "thanks once, for the near one", x25
    add w25, w25, #1
    cmp w25, #3
    b.lo 1b
    LEAVE

; alone: it swims about, stays wet and well; on land it goes back to the water
alone:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, axolotl, DHALF, 0x4008000000000000, DHALF
    mov w21, #0
    mov w22, #800
1:  bl tickall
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
    EQ w21, 1, "it swims more than two blocks"
    ldr w0, [x19, #EN_FLAGS]
    mov w9, #(EF2_ALIVE | EF2_INWATER)
    and w0, w0, w9
    EQ w0, EF2_ALIVE | EF2_INWATER, "alive and wet"
    IS x19, EN_HEALTH, 0x41600000, "and well"
    LEAVE

; ---------------------------------------------------------------- how it looks
looks:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, axolotl, DHALF, 0x4008000000000000, DHALF
    ALL 12
    IS x19, EASE+4, F1, "in water after ten ticks"
    IS x19, EASE, 0, "not dead"
    mov w0, #0
    bl tank
    SPAWN x19, axolotl
    NOAI x19, 1
    BITS x19, EF2_GROUND
    ALL 5
    ldr s0, [x19, #EASE+8]
    fcmp s0, #0.0
    cset w0, gt
    CHECK "it stands", #0
    ALL 12
    IS x19, EASE+8, F1, "on the ground"
    IS x19, EASE+4, 0, "dry"
    IS x19, EASE+12, 0, "still"
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
    ALL 1
    IS x19, BABYANIM, 3, "a young one on land"
    ldr w20, [x19, #BABYANIM+4]
    ALL 5
    ldr w0, [x19, #BABYANIM+4]
    cmp w0, w20
    cset w0, eq
    CHECK "since then", #0
    BITS x19, EF2_BABY
    mov x0, x19
    mov w1, #200
    mov x2, #-1
    bl _brain_play_dead
    ALL 1
    IS x19, BABYANIM, 6, "playing dead"
    LEAVE

; ---------------------------------------------------------------- buckets and saves
.macro TTLIS br, m, v, name
    ldr x0, [\br, #BR_TTLS+8*\m]
    MOV64 x9, \v
    cmp x0, x9
    cset w0, eq
    CHECK "\name", #0
.endm
keeping:
    ENTER 64
    mov w0, #1
    bl tank
    SPAWN x19, axolotl, DHALF, 0x4008000000000000, DHALF
    PUT x19, VAR, 3
    PUT x19, EN_HEALTH, 0x40a00000
    mov x0, x19
    mov w1, #-1234
    bl _awater_set_age
    ldr w9, [x19, #W_BITS]
    orr w9, w9, #WB_LOCKED
    str w9, [x19, #W_BITS]
    mov x0, x19
    mov x1, #777
    CKCALL _brain_hunting
    HELD water_bucket
    bl quiet
    bl click
    EQ w0, PR_SWAPPED, "an axolotl in a bucket"
    ISBUCKET axolotl_bucket
    CSTR x0, "minecraft:item.bucket.fill_axolotl"
    bl heard
    EQ w0, 1, "with its sound"
    TEXTIS "minecraft:axolotl/variant", "cyan", "its colour"
    CSTR x0, "minecraft:axolotl"
    bl pour
    mov x21, x0
    IS x21, VAR, 3, "out again: colour"
    IS x21, EN_HEALTH, 0x40a00000, "health"
    IS x21, W_AGE, -1234, "age"
    ldr w0, [x21, #W_BITS]
    and w0, w0, #(WB_LOCKED | WB_BUCKET)
    EQ w0, WB_LOCKED | WB_BUCKET, "locked, from a bucket"
    ldr w0, [x21, #EN_FLAGS]
    mov w9, #(EF2_BABY | EF2_PERSIST)
    and w0, w0, w9
    EQ w0, EF2_BABY | EF2_PERSIST, "small, and it stays"
    mov x0, x21
    bl _brain_of
    mov x22, x0
    TTLIS x22, M_HUNTCD, 777, "its hunger"
    ; a save
    mov x0, x21
    mov w1, #55
    mov x2, #-1
    bl _brain_play_dead
    mov x0, x21
    mov w1, #44
    mov x2, #99
    CKCALL _brain_tempt_cooldown
    PUT x21, W_LOVE, 12
    PUT x21, W_FORCED, 8
    mov x0, x21
    bl copy
    mov x23, x0
    CSTR x0, "Variant"
    bl savedint
    EQ w0, 3, "Variant"
    CSTR x0, "InLove"
    bl savedint
    EQ w0, 12, "InLove"
    CSTR x0, "FromBucket"
    bl savedint
    EQ w0, 1, "FromBucket"
    .irp off, VAR, W_AGE, W_BITS, W_LOVE, W_FORCED
    ldr w9, [x21, #\off]
    ldr w10, [x23, #\off]
    cmp w9, w10
    cset w0, eq
    CHECK "axolotl saved", #\off
    .endr
    IS x23, EN_AIR, 6000, "a save without Air has all of it"
    mov x0, x23
    bl _brain_of
    mov x24, x0
    TTLIS x24, M_HUNTCD, 777, "saved hunger"
    TTLIS x24, M_TEMPTCD, 99, "saved cooldown"
    IS x24, BR_DEADT, 55, "saved playing dead"
    IS x24, BR_TEMPTCD, 44, "and its ticks"
    ldp w0, w1, [x24, #BR_HAVE]
    ubfx w0, w0, #M_DEAD, #1
    ubfx w1, w1, #M_DEAD, #1
    orr w0, w0, w1, lsl #1
    EQ w0, 1, "for good"
    LEAVE

; ---------------------------------------------------------------- tadpole
tadpole:
    ENTER
    mov w0, #1
    bl tank
    SPAWN x19, tadpole, DHALF, 0x4008000000000000, DHALF
    ldr w0, [x19, #EN_FLAGS]
    tst w0, #EF2_PERSIST
    cset w0, ne
    CHECK "a tadpole never despawns", #0
    ALL 10
    IS x19, W_AGE, 10, "it grows"
    PUT x19, W_AGE, 0
    HELD slime_ball
    bl click
    EQ w0, PR_CONSUMED, "a slime ball"
    IS x19, W_AGE, 2400, "a tenth of its way"
    HELD golden_dandelion
    bl click
    EQ w0, PR_CONSUMED, "a golden dandelion"
    IS x19, W_AGE, 0, "from the beginning"
    ALL 41
    IS x19, W_AGE, 0, "and no further"
    HELD slime_ball
    bl click
    EQ w0, PR_PASS, "nor by food"
    HELD water_bucket
    bl click
    ISBUCKET tadpole_bucket
    CSTR x0, "minecraft:tadpole"
    bl pour
    mov x19, x0
    ldr w0, [x19, #W_BITS]
    and w0, w0, #(WB_LOCKED | WB_BUCKET)
    EQ w0, WB_LOCKED | WB_BUCKET, "locked out of its bucket"
    HELD golden_dandelion
    bl click
    PUT x19, W_AGE, 23990
    mov x0, x19
    bl copy
    mov x21, x0
    IS x21, W_AGE, 23990, "its age is saved"
    mov x0, x21
    bl _ent_remove
    mov x0, x19
    CKCALL _awater_xp
    EQ w0, 0, "no experience"
    ; a frog
    bl quiet
    ALL 9
    ldr w0, [x19, #EN_FLAGS]
    ubfx w0, w0, #15, #1
    EQ w0, 0, "one tick before"
    ldp d8, d9, [x19, #EN_POS]
    ALL 1
    CSTR x0, "minecraft:entity.tadpole.grow_up"
    bl heard
    EQ w0, 1, "it grew up"
    bl frogs
    mov x21, x1
    EQ w0, 1, "one frog"
    ldr w0, [x21, #EN_FLAGS]
    tst w0, #EF2_PERSIST
    cset w0, ne
    CHECK "that stays", #0
    ; it swims, and keeps wet
    SPAWN x19, tadpole, DHALF, 0x4008000000000000, DHALF
    ldr d8, [x19, #EN_POS]
    ALL 600
    ldr w0, [x19, #EN_FLAGS]
    mov w9, #(EF2_ALIVE | EF2_INWATER)
    and w0, w0, w9
    EQ w0, EF2_ALIVE | EF2_INWATER, "alive and wet"
    ldr d0, [x19, #EN_POS]
    fcmp d0, d8
    cset w0, ne
    CHECK "it swims", #0
    LEAVE
; frogs() -> w0 how many, x1 the last; tadpoles do not count
frogs:
    ENTER 48+64*8
    mov w9, #-20
    scvtf d0, w9
    fneg d1, d0
    stp d0, d0, [sp]
    stp d0, d1, [sp, #16]
    stp d1, d1, [sp, #32]
    CSTR x0, "minecraft:frog"
    bl _ent_find
    mov w23, w0
    ADR x0, _stub_level
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    mov w19, w0
    add x20, sp, #48
    mov w21, #0
    mov x22, #0
1:  cbz w19, 2f
    ldr x25, [x20], #8
    sub w19, w19, #1
    ldr w9, [x25, #EN_TYPE]
    cmp w9, w23
    cinc w21, w21, eq
    csel x22, x25, x22, eq
    b 1b
2:  mov w0, w21
    mov x1, x22
    LEAVE
