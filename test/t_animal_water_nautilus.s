; animal_water_nautilus.s over the real entities, paths, items and data pack:
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1" TN=animal_water_nautilus tools/t.sh animal_water animal_land_ops \
;     animal_water_brain animal_water_axolotl animal_water_dolphin animal_water_frog animal_water_allay animal_water_nautilus animal_land \
;     animal_land_goat passive nbt rng jmath json pack entity ../test/stub_piston itement item loot player blocks aicore path ray ../test/stub_passive
; What is wanted is arithmetic from Horizon's nautilus.rs, ai.rs (decide_mob_air, burn_undead), finalize.rs, nautili.rs
; (the clicks), creatures/mod.rs (the young), and the cases of its nautili_tests.rs.
.set AWATER_DEFS_ONLY, 1
.include "test.inc"
.include "parity.inc"
.include "../animal_water.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.set OWN_KNOCKBACK, 1
.include "../../test/animal_water_help.inc"

.set VAR, EN_DATA0
.set WAIT, EN_DATA0+12
.set REST, EN_DATA0+16
.set ANGER, EN_DATA0+20
.set TTL, EN_DATA0+24
.set OWNER, W_U
.set AIR, W_U+16
.set D3, 0x4008000000000000
.set D4, 0x4010000000000000
.set D5, 0x4014000000000000
.set DM5, 0xc014000000000000
.set F2, 0x40000000
.zerofill __DATA,__bss,events,16,3
.zerofill __DATA,__bss,gslot,160,3
.zerofill __DATA,__bss,biome,8,3
.zerofill __DATA,__bss,bright,8,3
.zerofill __DATA,__bss,rngc,48,4
.zerofill __DATA,__bss,part,56,3
.zerofill __DATA,__bss,pushed,32,3
.section __DATA,__data
.p2align 3
speed6: .double 0.6
.text
.macro SND n, snd, name
    CSTR x0, "minecraft:entity.\snd"
    bl heard
    EQ w0, \n, "\name"
.endm
.macro HIT type, who, amount=1
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\type"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #\amount
    mov x2, \who
    CKCALL _awater_hurt
.endm
.macro CLICK want, name
    mov x0, x19
    bl click
    EQ w0, \want, "\name"
.endm
.macro GO member, params=speed6
    ADR x9, _gl_naut_charge
    ldr x9, [x9, #\member]
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    ADR x2, gslot
    ADR x3, \params
    blr x9
.endm
.macro CALLS under, name            ; its ambient sound, with its eyes under water or not
    ldr w9, [x19, #E_PF]
    orr w10, w9, #PF_EYEW
    and w9, w9, #~PF_EYEW
    mov w11, #\under
    cmp w11, #0
    csel w9, w10, w9, ne
    str w9, [x19, #E_PF]
    mov x0, x19
    bl _naut_call
    mov w20, w1
    CSTR x0, "minecraft:entity.\name"
    bl _snd_find
    cmp w20, w0
    ccmn w0, #1, #4, eq
    cset w0, ne
    CHECK "\name", #0
.endm
.macro TAME                         ; x19 belongs to somebody
    ldr w9, [x19, #P_BITS]
    mov w10, #(PB_TAME | PB_OWNED)
    orr w9, w9, w10
    str w9, [x19, #P_BITS]
    add x9, x19, #OWNER
    mov x10, #7
    mov x11, #8
    stp x10, x11, [x9]
.endm
.macro BITIS off, bit, want, name
    MOV32 w9, \off
    ldr w0, [x19, x9]
    tst w0, #\bit
    cset w0, ne
    EQ w0, \want, "\name"
.endm
.macro COPYRNG e, from
    add x9, \e, \from
    ldp q0, q1, [x9]
    ADR x9, rngc
    stp q0, q1, [x9]
.endm
.macro SAMERNG e, from, name
    add x9, \e, \from
    ldp x10, x11, [x9]
    ADR x9, rngc
    ldp x12, x13, [x9]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    cset w0, eq
    CHECK "\name", #0
.endm

FN _main
    ENTER
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP animal_water_nautilus: no data pack"
    bl _puts
    b Ldone
1:  bl setup
    ADR x9, _passive_event_fn
    ADR x10, onevent
    str x10, [x9]
    ADR x9, _awater_pt_fn
    ADR x10, onbubble
    str x10, [x9]
    ADR x9, _passive_biome_fn
    ADR x10, onbiome
    str x10, [x9]
    ADR x9, _passive_player_uuid
    mov x10, #95
    mov x11, #99
    stp x10, x11, [x9]
    bl body
    bl voices
    bl air
    bl taming
    bl clicks
    bl feeding
    bl young
    bl spawning
    bl keeping
    bl waiting
    bl prey
    bl anger
    bl charge
    bl limits
    bl bubbles
    bl home
    bl sun
    bl alive
Ldone:
    CSTR x0, "animal_water_nautilus"
    bl _t_done
    LEAVE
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
onbubble:                           ; (w0 kind, d0-d2, d3-d5)
    ADR x9, part
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w0, [x9]
    stp d0, d1, [x9, #8]
    stp d2, d3, [x9, #24]
    stp d4, d5, [x9, #40]
    ret
.globl _hostile_brightness, _vit_knockback
_hostile_brightness:
    ADR x9, bright
    ldr s0, [x9]
    ret
_vit_knockback:
    ADR x9, pushed
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ret
.macro WET e, on                    ; it is in water, whatever is there
    ldr w9, [\e, #EN_FLAGS]
    orr w10, w9, #EF2_INWATER
    and w9, w9, #~EF2_INWATER
    mov w11, #\on
    cmp w11, #0
    csel w9, w10, w9, ne
    str w9, [\e, #EN_FLAGS]
.endm
.macro ROOM name=nautilus, water=1
    mov w0, #\water
    bl tank
    SPAWN x19, \name, DHALF, D3, DHALF
    WET x19, \water                 ; its first tick would find out
    bl quiet
.endm
post:                               ; x19: what follows its living tick, alone
    mov x0, x19
    b _naut_post

body:
    ENTER
    ROOM
    ldr w0, [x19, #EN_TYPE]
    bl _awater_owns
    EQ w0, 1, "the nautilus is ours"
    ldp s8, s9, [x19, #EN_WIDTH]
    ldr s10, [x19, #E_EYE]
    IS x19, EN_WIDTH, 0x3f600000, "0.875 wide"
    IS x19, EN_WIDTH+4, 0x3f733333, "0.95 high"
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
    fmov s11, #0.5
    ldp s0, s1, [x19, #EN_WIDTH]
    ldr s2, [x19, #E_EYE]
    fmul s8, s8, s11
    fmul s9, s9, s11
    fmul s10, s10, s11
    fcmp s0, s8
    fccmp s1, s9, #0, eq
    fccmp s2, s10, #0, eq
    cset w0, eq
    CHECK "a baby is half as large", #0
    mov x0, x19
    bl _awater_xp
    EQ w0, 0, "and gives no experience"
    ROOM zombie_nautilus
    ldr w0, [x19, #EN_TYPE]
    bl _awater_owns
    EQ w0, 1, "the zombie too"
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
    BITIS EN_FLAGS, EF2_BABY, 0, "it is never a baby"
    COPYRNG x19, #EN_RNG
    mov x0, x19
    bl _awater_xp
    mov w20, w0
    ADR x0, rngc
    mov w1, #3
    bl _lr_bound
    sub w0, w20, w0
    EQ w0, 1, "one to three experience"
    LEAVE

voices:                             ; nautilus.rs sounds
    ENTER
    ROOM
    CALLS 1, nautilus.ambient
    CALLS 0, nautilus.ambient_land
    HIT generic, #0
    SND 1, nautilus.hurt_land, "hurt on land"
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_EYEW
    str w9, [x19, #E_PF]
    str wzr, [x19, #EN_HEALTH]
    fmov s0, #1.0
    str s0, [x19, #EN_HEALTH]
    str wzr, [x19, #EN_HURTTIME]
    str wzr, [x19, #EN_INVUL]
    HIT generic, #0, 5
    SND 1, nautilus.death, "death under water"
    ROOM
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
    CALLS 1, baby_nautilus.ambient
    CALLS 0, baby_nautilus.ambient_land
    HIT generic, #0
    SND 1, baby_nautilus.hurt_land, "a baby's"
    ROOM zombie_nautilus
    CALLS 1, zombie_nautilus.ambient
    CALLS 0, zombie_nautilus.ambient_land
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_EYEW
    str w9, [x19, #E_PF]
    HIT generic, #0
    SND 1, zombie_nautilus.hurt, "a zombie's"
    LEAVE

air:                                ; ai.rs decide_mob_air
    ENTER
    ROOM nautilus, 0
    WET x19, 0
    mov w20, #319
1:  mov x0, x19
    bl _naut_tick
    subs w20, w20, #1
    b.ne 1b
    IS x19, EN_AIR, -19, "319 ticks on land"
    ldr w20, [x19, #EN_HEALTH]
    mov x0, x19
    bl _naut_tick
    IS x19, EN_AIR, 0, "then it starts again"
    ldr s0, [x19, #EN_HEALTH]
    fmov s1, w20
    fsub s0, s1, s0
    fmov w0, s0
    EQ w0, F2, "for two hearts' halves"
    IS x19, AIR, 0, "and remembers it"
    WET x19, 1
    mov x0, x19
    bl _naut_tick
    IS x19, EN_AIR, 300, "water fills it at once"
    NOAI x19, 1
    PUT x19, EN_AIR, 10
    mov x0, x19
    bl _naut_tick
    IS x19, EN_AIR, 14, "without AI four a tick"
    PUT x19, EN_AIR, 299
    mov x0, x19
    bl _naut_tick
    IS x19, EN_AIR, 300, "up to 300"
    PUT x19, AIR, 77
    bl post
    IS x19, EN_AIR, 77, "the common rules do not change it"
    ROOM zombie_nautilus, 0
    ldr w20, [x19, #EN_HEALTH]
    ALL 340
    ldr w0, [x19, #EN_HEALTH]
    cmp w0, w20
    cset w0, eq
    CHECK "a zombie does not dry out", #0
    LEAVE

taming:                             ; nautili.rs: one time in three
    ENTER
    HELD pufferfish
    mov w21, #0                     ; how many worked
    mov w22, #12
1:  ROOM
    add x0, x19, #EN_RNG
    mov w1, w22
    bl _t_skip
    COPYRNG x19, #EN_RNG
    ADR x9, events
    str xzr, [x9]
    ADR x0, rngc
    mov w1, #3
    bl _lr_bound
    mov w20, w0
    CLICK PR_CONSUMED, "the fish is gone"
    SAMERNG x19, #EN_RNG, "one draw"
    ldr w9, [x19, #P_BITS]
    ubfx w9, w9, #1, #1
    cmp w20, #0
    cset w10, eq
    add w21, w21, w10
    cmp w9, w10
    cset w0, eq
    CHECK "tame when it is 0", #0
    ADR x9, events
    ldp w0, w1, [x9]
    cmp w20, #0
    mov w10, #6
    cinc w10, w10, eq
    cmp w1, w10
    ccmp w0, #1, #0, eq
    cset w0, eq
    CHECK "smoke or hearts", #0
    SND 1, nautilus.eat, "it eats"
    subs w22, w22, #1
    b.ne 1b
    cmp w21, #0
    ccmp w21, #12, #4, ne
    cset w0, ne
    CHECK "both came up", #0
2:  CLICK PR_CONSUMED, "again until it works"
    ldr w9, [x19, #P_BITS]
    tbz w9, #1, 2b
    add x9, x19, #OWNER
    ldp x10, x11, [x9]
    sub x11, x11, #99
    cmp x10, #95
    ccmp x11, #0, #0, eq
    cset w0, eq
    CHECK "it is the player's", #0
    BITIS P_BITS, PB_OWNED, 1, "and that is saved"
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_FLAGS]
    tst w0, #AIF_TAME
    cset w0, ne
    EQ w0, 1, "foxes leave it alone"
    ROOM
    HELD pufferfish_bucket
    CLICK PR_SWAPPED, "a bucket is given back"
    ISBUCKET water_bucket
    ROOM zombie_nautilus
    HELD pufferfish
    CLICK PR_CONSUMED, "a zombie takes it too"
    SND 1, zombie_nautilus.eat, "with its own sound"
    LEAVE
; skip(LR*, w1 n): n draws
_t_skip:
    ENTER
    mov x19, x0
    mov w20, w1
1:  mov x0, x19
    bl _lr_float
    subs w20, w20, #1
    b.ne 1b
    LEAVE

clicks:                             ; "a click that does nothing still keeps the nautilus"
    ENTER
    ROOM
    BITIS EN_FLAGS, EF2_PERSIST, 0, "it may go"
    HELD stick
    CLICK PR_PASS, "a stick does nothing"
    BITIS EN_FLAGS, EF2_PERSIST, 1, "but it stays from now on"
    NOBITS x19, EF2_PERSIST
    mov x0, x19
    mov x1, #0
    ADR x2, _stub_level
    CKCALL _naut_interact
    EQ w0, PR_PASS, "nor an empty hand"
    BITIS EN_FLAGS, EF2_PERSIST, 1, "that keeps it too"
    HELD cod
    CLICK PR_PASS, "cod does not tame"
    TAME
    HELD saddle
    CLICK PR_PASS, "a saddle is for mount.s"
    HELD cod
    movi d0, #0
    fmov d1, d0
    fmov d2, d0
    mov w0, #TIF_SNEAK
    bl playerat
    CLICK PR_PASS, "sneaking opens its screen"
    IS x19, W_LOVE, 0, "and feeds nothing"
    mov x0, x19
    CSTR x0, "minecraft:cod"
    bl _item_find
    mov w1, w0
    mov x0, x19
    CKCALL _naut_food
    CHECK "cod is food to a tame one", #0
    CSTR x0, "minecraft:saddle"
    bl _item_find
    mov w1, w0
    mov x0, x19
    CKCALL _naut_food
    EQ w0, 0, "a saddle is not"
    LEAVE

feeding:
    ENTER
    ROOM
    TAME
    fmov s0, #5.0
    str s0, [x19, #EN_HEALTH]
    HELD cod                        ; nutrition 2
    CLICK PR_CONSUMED, "it eats when it is hurt"
    IS x19, EN_HEALTH, 0x41100000, "twice the nutrition: 9"
    IS x19, W_LOVE, 0, "and does not fall in love"
    HELD cod_bucket
    CLICK PR_SWAPPED, "out of a bucket"
    IS x19, EN_HEALTH, 0x41500000, "a fish in its bucket has the food value of the fish: 13"
    ldr w9, [x19, #EN_MAXHP]
    str w9, [x19, #EN_HEALTH]
    HELD cod
    ADR x9, events
    str xzr, [x9]
    CLICK PR_CONSUMED, "at full health"
    IS x19, W_LOVE, 600, "it falls in love"
    ADR x9, events
    ldr w0, [x9, #4]
    EQ w0, 18, "hearts"
    BITIS W_BITS, WB_CAUSE, 1, "who fed it is known"
    CLICK PR_PASS, "once"
    PUT x19, W_LOVE, 0
    PUT x19, W_AGE, 100
    CLICK PR_PASS, "not while it rests"
    ROOM zombie_nautilus            ; "a tame zombie nautilus at full health falls in love"
    TAME
    CLICK PR_CONSUMED, "a zombie eats"
    IS x19, W_LOVE, 600, "and falls in love"
    ROOM
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
    HELD pufferfish_bucket
    CLICK PR_SWAPPED, "a baby eats"
    IS x19, W_AGE, -21600, "a tenth older"
    BITIS P_BITS, PB_TAME, 0, "and stays wild"
    SND 1, baby_nautilus.eat, "its own sound"
    ldr w9, [x19, #W_BITS]
    orr w9, w9, #WB_LOCKED
    str w9, [x19, #W_BITS]
    CLICK PR_SWAPPED, "a locked one eats"
    IS x19, W_AGE, -21600, "and grows no older"
    LEAVE

young:                              ; creatures/mod.rs
    ENTER
    ROOM
    TAME
    PUT x19, W_LOVE, 600
    mov x21, x19
    SPAWN x20, nautilus, D3, D3, DHALF
    PUT x20, W_LOVE, 600
    ADR x9, Lnone
    mov x0, x21
    mov x1, x20
    ldr x9, [x21, #EN_AI]
    bl breeds
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "a young one", #0
    cbz x19, 9f
    IS x19, W_AGE, -24000, "is a baby"
    BITIS EN_FLAGS, EF2_BABY, 1, "and looks like one"
    BITIS P_BITS, PB_TAME, 1, "tame as its parent"
    BITIS EN_FLAGS, EF2_PERSIST, 1, "and stays"
    add x9, x19, #OWNER
    ldp x10, x11, [x9]
    cmp x10, #7
    ccmp x11, #8, #0, eq
    cset w0, eq
    CHECK "with the same owner", #0
    IS x21, W_AGE, 6000, "its parents rest"
    IS x20, W_AGE, 6000, "both"
    mov x0, x20                     ; the wild one as the first parent
    mov x1, x21
    bl breeds
    mov x19, x0
    BITIS P_BITS, PB_TAME, 0, "a wild parent's is wild"
9:  LEAVE
Lnone:  .long 0
breeds:                             ; (EN*, EN*) -> the young one, by the goal's own function
    ENTER
    ldr x9, [x0, #EN_AI]
    ldr x10, [x9, #AI_SPEC]
    ldr x10, [x10, #SP_GOALS]
    ADR x11, _gl_breed
1:  ldr x12, [x10, #GE_GOAL]
    cmp x12, x11
    b.eq 2f
    add x10, x10, #GE_SIZE
    b 1b
2:  ldr x10, [x10, #GE_PARAMS]
    ldr x9, [x10, #GBR_BREED]
    blr x9
    LEAVE

spawning:                           ; finalize.rs
    ENTER
    ROOM
    ADR x20, _stub_level
    COPYRNG x20, #LVL_RNG
    ADR x0, rngc
    mov w1, #1201
    bl _lr_bound
    add w21, w0, #2400
    mov x0, x19
    mov x1, x20
    mov w2, #0
    mov x3, #0
    CKCALL _awater_finalize_g
    ldr w0, [x19, #WAIT]
    cmp w0, w21
    cset w0, eq
    CHECK "the first draw: when it hunts", #0
    ldr x0, [x19, #TTL]
    mov x9, #0x7fffffffffffffff
    cmp x0, x9
    cset w0, eq
    CHECK "remembered for good", #0
    mov w22, #0
1:  ROOM zombie_nautilus
    CSTR x0, "minecraft:plains"
    CSTR x1, "minecraft:warm_ocean"
    cmp w22, #0
    csel x0, x1, x0, ne
    bl _biome_id
    ADR x9, biome
    str w0, [x9]
    COPYRNG x20, #LVL_RNG
    ADR x0, rngc
    mov w1, #1
    bl _lr_bound
    ADR x0, rngc
    mov w1, #1201
    bl _lr_bound
    add w21, w0, #2400
    mov x0, x19
    mov x1, x20
    mov w2, #0
    mov x3, #0
    CKCALL _awater_finalize_g
    ldr w0, [x19, #VAR]
    cmp w0, w22
    cset w0, eq
    CHECK "corals in a warm ocean only", #0
    ldr w0, [x19, #WAIT]
    cmp w0, w21
    cset w0, eq
    CHECK "the second draw", #0
    add w22, w22, #1
    cmp w22, #2
    b.lo 1b
    LEAVE
_biome_id:
    mov x1, x0
    CSTR x0, "minecraft:worldgen/biome"
    b _reg_find

keeping:                            ; to_nbt, from_nbt
    ENTER
    ROOM zombie_nautilus
    TAME
    ldr w9, [x19, #P_BITS]
    orr w9, w9, #PB_SIT
    str w9, [x19, #P_BITS]
    PUT x19, VAR, 1
    PUT x19, WAIT, 1234
    mov x9, #55
    str x9, [x19, #TTL]
    mov x0, x19
    bl copy
    mov x19, x0
    BITIS P_BITS, PB_TAME, 1, "tame"
    BITIS P_BITS, PB_SIT, 1, "sitting"
    IS x19, OWNER, 7, "its owner"
    IS x19, OWNER+8, 8, "all of it"
    IS x19, VAR, 1, "its corals"
    IS x19, WAIT, 1234, "when it hunts"
    IS x19, TTL, 55, "for how long that is known"
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_FLAGS]
    tst w0, #AIF_TAME
    cset w0, ne
    EQ w0, 1, "its AI knows that it is tame"
    CSTR x0, "Sitting"
    bl savedint
    EQ w0, 1, "Sitting by its name"
    ADR x0, nv
    CSTR x1, "variant"
    CSTR x2, "minecraft:warm"
    bl nvis
    CHECK "the variant by its name", #0
    ROOM
    mov x0, x19
    bl copy
    mov x19, x0
    BITIS P_BITS, PB_TAME, 0, "a wild one stays wild"
    IS x19, TTL, -1, "without a memory it has none"
    IS x19, WAIT, 0, "and looks at once"
    PUT x19, WAIT, 9
    mov x9, #0x7fffffffffffffff
    str x9, [x19, #TTL]
    mov x0, x19
    bl copy
    mov x19, x0
    ldr x0, [x19, #TTL]
    mov x9, #0x7fffffffffffffff
    cmp x0, x9
    cset w0, eq
    CHECK "for good needs no ttl", #0
    LEAVE
nvis:                               ; (NV*, x1 key, x2 cstr) -> w0
    ENTER 48
    mov x19, x2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cbz w0, 1f
    mov x0, sp
    mov x1, x19
    bl _nbtr_is
1:  LEAVE

waiting:                            ; ai_step's memories
    ENTER
    ROOM
    PUT x19, WAIT, 5
    PUT x19, REST, 3
    PUT x19, ANGER, 2
    mov x9, #9
    str x9, [x19, #TTL]
    bl post
    IS x19, WAIT, 4, "one less"
    IS x19, REST, 2, "one less rest"
    IS x19, ANGER, 1, "one less anger"
    ldr x0, [x19, #TTL]
    mov x9, #0x7fffffffffffffff
    cmp x0, x9
    cset w0, eq
    CHECK "counting makes it last", #0
    str xzr, [x19, #TTL]
    bl post
    IS x19, TTL, -1, "but not when it has run out"
    IS x19, WAIT, 3, "it counts all the same"
    NOAI x19, 1
    bl post
    IS x19, WAIT, 3, "not without AI"
    LEAVE

; hunts(w20 ticks at most) -> x0 the target: looks again and again until the level's coin lets it
hunts:
    ENTER
    mov w21, #40
1:  PUT x19, WAIT, 0
    bl post
    mov x0, x19
    bl _ai_target
    cbnz x0, 9f
    ldr x9, [x19, #EN_AI]           ; the next tick sees anew
    str xzr, [x9, #AI_NSEEN]
    subs w21, w21, #1
    b.ne 1b
9:  LEAVE
.macro HUNTS want, name
    bl hunts
    cmp x0, \want
    cset w0, eq
    CHECK "\name", #0
.endm

prey:
    ENTER
    ROOM
    SPAWN x20, pufferfish, D5, D3, DHALF
    ADR x22, _stub_level
    COPYRNG x22, #LVL_RNG
    ADR x0, rngc
    mov w1, #1201
    bl _lr_bound
    add w23, w0, #2400
    ADR x0, rngc
    bl _lr_float
    fmov s8, s0
    PUT x19, WAIT, 0
    bl post
    ldr w0, [x19, #WAIT]
    cmp w0, w23
    cset w0, eq
    CHECK "the next look in 2400 to 3600 ticks", #0
    SAMERNG x22, #LVL_RNG, "two draws of the level"
    mov x0, x19
    bl _ai_target
    fmov s1, #0.5
    fcmp s8, s1
    csel x9, x20, xzr, pl
    cmp x0, x9
    cset w0, eq
    CHECK "the coin decides", #0
    ROOM
    SPAWN x20, pufferfish, D5, D3, DHALF
    HUNTS x20, "a pufferfish"
    ROOM
    SPAWN x20, pufferfish, D5, D3, DHALF
    SPAWN x21, pufferfish, D3, D3, DHALF
    HUNTS x21, "the nearer of two"
    ROOM
    SPAWN x20, cod, D3, D3, DHALF
    HUNTS xzr, "no other fish"
.macro NOT how, name
    ROOM
    SPAWN x20, pufferfish, D3, D3, DHALF
    \how
    HUNTS xzr, "\name"
.endm
    NOT "PUT x19, W_LOVE, 100", "not in love"
    NOT "WET x19, 0", "not on land"
    NOT "BITS x19, EF2_BABY", "no baby"
    NOT "TAME", "no tame one"
    ROOM nautilus, 0
    WET x19, 1
    SPAWN x20, pufferfish, D3, D3, DHALF
    HUNTS xzr, "no fish on land"
    LEAVE

anger:                              ; setAngerTarget
    ENTER
    ROOM
    PUT x19, WAIT, 1000
    SPAWN x20, axolotl, D4, D3, DHALF
    HIT generic, #0
    IS x19, ANGER, 0, "a hit by nobody"
    str wzr, [x19, #EN_HURTTIME]
    PUT x19, EN_INVUL, 0
    HIT mob_attack, x20
    IS x19, ANGER, 401, "by somebody: 400 ticks and this one"
    bl post
    mov x0, x19
    bl _ai_target
    cmp x0, x20
    cset w0, eq
    CHECK "it goes for them", #0
    ROOM
    PUT x19, WAIT, 1000
    AT D4, D3, DHALF
    mov w0, #TIF_CREATIVE
    bl playerat
    PUT x19, ANGER, 100
    ldr x0, [x19, #EN_AI]
    add x0, x0, #AI_HURTBY
    mov x1, #1
    bl _ai_remember
    bl post
    mov x0, x19
    bl _ai_target
    cmp x0, #0
    cset w0, eq
    CHECK "not for a creative player", #0
    AT D4, D3, DHALF
    mov w0, #0
    bl playerat
    bl post
    mov x0, x19
    bl _ai_target
    cmp x0, #1
    cset w0, eq
    CHECK "but for another", #0
    LEAVE

charge:                             ; ChargeAttack
    ENTER
    ROOM
    SPAWN x20, pufferfish, D5, D3, DHALF
    ADR x0, gslot
    mov w1, #160
    bl _bzero
    GO GL_USE
    EQ w0, 0, "not without a target"
    mov x0, x19
    mov x1, x20
    bl _ai_set_target
    GO GL_USE
    EQ w0, 1, "with one"
    PUT x19, REST, 1
    GO GL_USE
    EQ w0, 0, "not while it rests"
    PUT x19, REST, 0
    GO GL_START
    SND 1, nautilus.dash, "it dashes"
    ADR x9, gslot
    ldp d0, d1, [x9, #24]
    ldr d2, [x9, #40]
    ADR x10, speed6
    ldr d3, [x10]
    fcmp d0, d3
    movi d3, #0
    fccmp d1, d3, #0, eq
    cset w0, eq
    CHECK "0.6 a tick, straight", #0
    GO GL_CONT
    EQ w0, 1, "it goes on"
    GO GL_TICK
    ldr d0, [x19, #EN_VEL]
    ADR x10, speed6
    ldr d3, [x10]
    fcmp d0, d3
    cset w0, eq
    CHECK "that is its velocity", #0
    IS x19, EN_YAW, 0xc2b40000, "it looks east: -90"
    ldr w21, [x20, #EN_HEALTH]
    AT 0x4012000000000000, D3, DHALF ; 4.5: they touch
    mov x0, x19
    bl _ent_set_pos
    ldr x9, [x20, #EN_VEL]
    GO GL_TICK
    ldr s0, [x20, #EN_HEALTH]
    fmov s1, w21
    fcmp s0, s1
    cset w0, mi
    CHECK "the blow", #0
    ldr d0, [x19, #EN_VEL]
    ADR x10, speed6
    ldr d3, [x10]
    fmul d3, d3, d3
    fcmp d0, d3
    cset w0, eq
    CHECK "it slows to 0.6 of that", #0
    ldr d0, [x20, #EN_VEL]
    fcmp d0, #0.0
    cset w0, gt
    CHECK "the fish flies on", #0
    mov x0, x19
    bl _ai_target
    cmp x0, #0
    cset w0, eq
    CHECK "and is forgotten", #0
    GO GL_CONT
    EQ w0, 0, "that ends it"
    GO GL_STOP
    IS x19, REST, 80, "80 ticks of rest"
    ; a player: 2 * clamp(0.6 * its speed, 0.2, 2)
    ROOM
    AT D1, D3, DHALF
    mov w0, #0
    bl playerat
    mov x0, x19
    mov x1, #1
    bl _ai_set_target
    ADR x9, phurt
    str xzr, [x9]
    GO GL_START
    GO GL_TICK
    ADR x9, phurt
    ldr w0, [x9]
    EQ w0, 1, "the player is hit"
    ldr x9, [x19, #EN_AI]
    ldr d0, [x9, #AI_SPEEDATTR]
    fcvt s0, d0
    ADR x10, speed6
    ldr d1, [x10]
    fcvt s1, d1
    fmul s0, s0, s1
    MOV32 w9, 0x3e4ccccd
    fmov s1, w9
    fmaxnm s0, s0, s1
    fadd s0, s0, s0
    fcvt d0, s0
    ADR x9, pushed
    ldr d1, [x9]
    fcmp d0, d1
    cset w0, eq
    CHECK "pushed by its speed", #0
    ldr d1, [x9, #8]
    fmov d2, #-1.0
    fsub d1, d1, d2
    fabs d1, d1
    MOV64 x10, 0x3f1a36e2eb1c432d
    fmov d2, x10
    fcmp d1, d2
    cset w0, mi
    CHECK "from behind it", #0
    LEAVE

limits:                             ; still_ok
    ENTER
.macro FROM px, tx, want, name      ; began at x 0.5, is at px, its target at tx
    mov w0, #0
    bl tank
    SPAWN x19, nautilus, \px, D3, DHALF
    SPAWN x20, pufferfish, \tx, D3, DHALF
    mov x0, x19
    mov x1, x20
    bl _ai_set_target
    AT DHALF, D3, DHALF
    ADR x9, gslot
    stp d0, d1, [x9]
    str d2, [x9, #16]
    GO GL_CONT
    EQ w0, \want, "\name"
.endm
    FROM 0x4018000000000000, 0xc010000000000000, 1, "10 blocks away"
    FROM 0x4018000000000000, 0xc014000000000000, 0, "11 blocks away"
    FROM 0x401f800000000000, 0x4010000000000000, 1, "7 blocks from where it began"
    AT 0xc010000000000000, D3, DHALF ; -4: 11.875
    ADR x9, gslot
    stp d0, d1, [x9]
    GO GL_CONT
    EQ w0, 1, "not yet 12"
    AT 0xc011000000000000, D3, DHALF ; -4.25: 12.125
    ADR x9, gslot
    stp d0, d1, [x9]
    GO GL_CONT
    EQ w0, 0, "beyond 12"
    AT DHALF, D3, DHALF
    ADR x9, gslot
    stp d0, d1, [x9]
    TAME
    GO GL_CONT
    EQ w0, 0, "a tame one stops"
    LEAVE

bubbles:                            ; spawnBubbles
    ENTER
    ROOM
    mov w20, #60
    mov w21, #0                     ; shown
1:  PUT x19, WAIT, 1000
    str xzr, [x19, #EN_VEL]
    MOV64 x9, 0x3fd0000000000000    ; 0.25: one time in two
    str x9, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL+16]
    COPYRNG x19, #EN_RNG
    ADR x9, part
    str wzr, [x9]                   ; the last one shown stays to be looked at
    ADR x0, rngc
    bl _lr_float
    fmov s1, #0.5
    fcmp s0, s1
    cset w22, mi
    cbz w22, 2f
    ADR x0, rngc
    bl _lr_double
    ADR x0, rngc
    bl _lr_float
    ADR x0, rngc
    bl _lr_float
    ADR x0, rngc
    bl _lr_float
2:  bl post
    ADR x9, part
    ldr w0, [x9]
    cmp w0, w22
    cset w0, eq
    CHECK "as often as it is fast", #0
    SAMERNG x19, #EN_RNG, "with its draws"
    add w21, w21, w22
    subs w20, w20, #1
    b.ne 1b
    cmp w21, #15
    cset w0, gt
    CHECK "some were shown", #0
    ADR x9, part
    ldr w0, [x9, #4]
    EQ w0, 7, "bubbles"
    ADR x9, part
    ldp d0, d1, [x9, #8]            ; it looks south: 1.1 behind it
    ldr d2, [x9, #24]
    MOV64 x10, 0xbfe3333333333333   ; 0.5 - 1.1
    fmov d3, x10
    fsub d2, d2, d3
    fabs d2, d2
    MOV64 x10, 0x3f1a36e2eb1c432d
    fmov d3, x10
    fcmp d2, d3
    cset w0, mi
    CHECK "behind it", #0
    ADR x9, part
    ldr d1, [x9, #16]
    MOV64 x10, 0x400a000000000000   ; 3.25
    fmov d3, x10
    fcmp d1, d3
    cset w0, eq
    CHECK "a quarter up", #0
    LEAVE

home:                               ; checkRestriction
    ENTER
    ROOM
    bl post
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_HOMER]
    EQ w0, -1, "a wild one has none"
    TAME
    bl post
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_HOMER]
    EQ w0, 32, "a tame one: 32"
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_HOME+4]
    EQ w0, 3, "where it is"
    ldr x9, [x19, #EN_AI]
    mov w10, #39                    ; not yet 40 away
    str w10, [x9, #AI_HOME]
    bl post
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_HOME]
    EQ w0, 39, "kept"
    ldr x9, [x19, #EN_AI]
    mov w10, #40
    str w10, [x9, #AI_HOME]
    bl post
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_HOME]
    EQ w0, 0, "40 is too far"
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
    bl post
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_HOMER]
    EQ w0, 16, "a baby: 16"
    LEAVE

.macro BURNS may, name              ; 300 ticks of bright sun: fire when the draw says so and it \may
    mov w0, #\may
    bl burning
    CHECK "\name", #0
.endm
burning:                            ; w0 it may -> w0 1: right on every tick, and it did burn if it may
    ENTER
    mov w20, w0
    mov w21, #300
    mov w22, #0
    mov w23, #1
1:  str wzr, [x19, #EN_FIRE]
    COPYRNG x19, #EN_RNG
    ADR x0, rngc
    bl _lr_float
    fmov s1, #30.0
    fmul s0, s0, s1
    MOV32 w9, 0x3f999999            ; (1 - 0.4) * 2
    fmov s1, w9
    fcmp s0, s1
    cset w24, mi
    and w24, w24, w20
    add w22, w22, w24
    bl post
    mov w10, #160
    cmp w24, #0
    csel w10, w10, wzr, ne
    ldr w9, [x19, #EN_FIRE]
    cmp w9, w10
    csel w23, w23, wzr, eq
    subs w21, w21, #1
    b.ne 1b
    cmp w22, #0
    cset w9, ne
    cmp w9, w20
    csel w0, w23, wzr, eq
    LEAVE
sun:                                ; burn_undead
    ENTER
    ROOM zombie_nautilus, 0
    WET x19, 0
    ADR x9, bright
    fmov s0, #1.0
    str s0, [x9]
    ADR x9, _stub_level
    mov x10, #6000
    str x10, [x9, #LVL_DAYTIME]
    str wzr, [x9, #LVL_DIM]
    COPYRNG x19, #EN_RNG
    ADR x0, rngc
    bl _lr_float
    mov w0, #2
    CSTR x1, "minecraft:burn_in_daylight"
    bl _tag_find
    mov w20, w0
    ldr w1, [x19, #EN_TYPE]
    tbnz w0, #31, 1f
    bl _tag_has
    cbz w0, 1f
    bl post
    SAMERNG x19, #EN_RNG, "one draw in bright light"
    ADR x9, _stub_level
    ldr w23, [x9, #LVL_FLAGS]
    orr w10, w23, #1                ; a dimension with a sky
    str w10, [x9, #LVL_FLAGS]
    BURNS 1, "it burns when 30 draws are below 1.2"
    PUT x19, EN_EQUIP+4*32+SK_COUNT, 1
    BURNS 0, "never in armour"
    PUT x19, EN_EQUIP+4*32+SK_COUNT, 0
    WET x19, 1
    BURNS 0, "never in water"
    WET x19, 0
    ADR x9, _stub_light
    ldr w24, [x9]
    mov w10, #0xe0
    str w10, [x9]
    BURNS 0, "nor under a roof"
    ADR x9, _stub_light
    str w24, [x9]
    ADR x9, bright
    fmov s0, #0.5
    str s0, [x9]
    COPYRNG x19, #EN_RNG
    bl post
    SAMERNG x19, #EN_RNG, "no draw at 0.5"
    ADR x9, _stub_level
    str w23, [x9, #LVL_FLAGS]
    ADR x9, _stub_level
    mov x10, #13000
    str x10, [x9, #LVL_DAYTIME]
    bl post
    SAMERNG x19, #EN_RNG, "none at night"
    b 2f
1:  CSTR x0, "note: zombie nautilus is not in burn_in_daylight"
    bl _puts
2:  ADR x9, bright
    str wzr, [x9]
    ADR x9, _stub_level
    str xzr, [x9, #LVL_DAYTIME]
    LEAVE

alive:                              ; the whole of it, for ten seconds
    ENTER
    ROOM
    PUT x19, WAIT, 1000
    ldp d8, d9, [x19, #EN_POS]
    ldr w20, [x19, #EN_HEALTH]
    ALL 200
    IS x19, WAIT, 800, "it counts once a tick"
    ldp d0, d1, [x19, #EN_POS]
    fcmp d0, d8
    cset w0, ne
    CHECK "it swims about", #0
    ldr w0, [x19, #EN_HEALTH]
    cmp w0, w20
    cset w0, eq
    CHECK "and is well", #0
    BITIS EN_FLAGS, EF2_INWATER, 1, "in the water"
    ROOM                            ; the hunt, as it happens
    SPAWN x20, pufferfish, D5, D3, DHALF
    NOAI x20, 1
    ldr w21, [x20, #EN_HEALTH]
    mov x0, x19
    mov x1, x20
    bl _ai_set_target
    PUT x19, WAIT, 1000
    ALL 30
    ldr s0, [x20, #EN_HEALTH]
    fmov s1, w21
    fcmp s0, s1
    cset w0, mi
    CHECK "it has rammed the pufferfish", #0
    ldr w0, [x19, #REST]
    cmp w0, #0
    cset w0, gt
    CHECK "and rests", #0
    ROOM zombie_nautilus
    PUT x19, WAIT, 1000
    ALL 100
    IS x19, WAIT, 900, "the zombie lives too"
    LEAVE
