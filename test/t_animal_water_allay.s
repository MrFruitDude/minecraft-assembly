; animal_water_allay.s over the real entities, paths, items and data pack:
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1" TN=animal_water_allay tools/t.sh animal_water animal_land_ops \
;     animal_water_brain animal_water_axolotl animal_water_dolphin animal_water_frog animal_water_allay animal_water_nautilus animal_land \
;     animal_land_goat passive nbt rng jmath json pack entity ../test/stub_piston itement item loot player blocks aicore path ray ../test/stub_passive
; What is wanted are the values of Horizon's own tests (allay.rs, allay/interaction.rs, allay_liked_player_tests.rs,
; allay_stroll_tests.rs) and arithmetic from horizon-gameplay/src/allays.rs and horizon-client-render/src/sculk.rs.
.set AWATER_DEFS_ONLY, 1
.include "test.inc"
.include "parity.inc"
.include "ge.inc"
.include "../animal_water.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.include "../../test/animal_water_help.inc"

.set TTL, EN_EXTRA+8
.set PICK, W_LOCKT
.set LIKED, W_U
.set DUP, W_U+16
.set NOTE, W_U+20
.set NOTECD, W_U+32
.set BITS_, W_U+36
.set HOLD, EN_DATA0+16
.set SPIN, EN_DATA0+24
.set DANCES, 1<<16
.set SPINS, 1<<17
.set PICKS, 1<<18
.set WANTS, AI_USER+40
.set CURHAS, AI_USER+48+28
.set CANDHAS, AI_USER+80+28
.set TRAVEL, AI_USER+12
.set CXS, 96
.set EVPOS, 0
.set EVEV, 24
.set EVFLAGS, 80
.set THROWER, EN_EXTRA
.set D2, 0x4000000000000000
.set D3, 0x4008000000000000
.set D4, 0x4010000000000000
.set F2, 0x40000000
.set F5, 0x40a00000
.zerofill __DATA,__bss,gslot,160,3
.zerofill __DATA,__bss,events,8,3
.zerofill __DATA,__bss,box6,48,3
.zerofill __DATA,__bss,found,512,3
.zerofill __DATA,__bss,cx,CXS,3
.zerofill __DATA,__bss,inv,IV_SIZE,3
.zerofill __DATA,__bss,chained,8,3
.zerofill __DATA,__bss,spot,24,3
.zerofill __DATA,__bss,root,64,3
.text
.macro GO goal, member, params=0
    ADR x9, \goal
    ldr x9, [x9, #\member]
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    ADR x2, gslot+GS_STATE
    mov x3, #0
    blr x9
.endm
.macro AIS off, want, name          ; a word of x19's AI
    ldr x9, [x19, #EN_AI]
    MOV32 w10, \off
    ldr w0, [x9, x10]
    EQ w0, \want, "\name"
.endm
.macro AIPUT off, v
    ldr x9, [x19, #EN_AI]
    MOV32 w10, \off
    MOV32 w11, \v
    str w11, [x9, x10]
.endm
.macro SOUNDS n, snd, name
    CSTR x0, "minecraft:\snd"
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
.macro GIVE off, name, n=1          ; a stack of x19: EN_EQUIP its hands, EN_STACK its pocket
    CSTR x0, "minecraft:\name"
    bl _item_find
    mov w1, w0
    MOV32 w9, \off
    add x0, x19, x9
    mov w2, #\n
    bl _item_set
.endm
.macro HAS off, name, n, what
    CSTR x0, "minecraft:\name"
    bl _item_find
    MOV32 w9, \off
    add x9, x19, x9
    ldp w10, w11, [x9]
    cmp w10, w0
    ccmp w11, #\n, #0, eq
    cset w0, eq
    CHECK "\what", #\n
.endm
.macro NONE off, what
    MOV32 w9, \off
    add x0, x19, x9
    bl _item_empty
    CHECK "\what", #0
.endm
.macro DF bit, want, what
    ldr w0, [x19, #W_DFLAGS]
    tst w0, #\bit
    cset w0, ne
    EQ w0, \want, "\what"
.endm
.macro BIT bit, want, what
    ldr w0, [x19, #BITS_]
    tst w0, #\bit
    cset w0, ne
    EQ w0, \want, "\what"
.endm
.macro ITEM x, name, n, px, py, pz  ; a loose item, ready to be taken, at rest
    AT \px, \py, \pz
    CSTR x0, "minecraft:\name"
    mov w1, #\n
    bl loose
    mov \x, x0
.endm
.macro EVENT ev, x2, y2, z2         ; in halves of a block
    mov w0, #GE_\ev
    mov w1, #\x2
    mov w2, #\y2
    mov w3, #\z2
    bl event
.endm

FN _main
    ENTER 64
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP animal_water_allay: no data pack"
    bl _puts
    b Ldone
1:  bl setup
    ADR x9, _passive_event_fn
    ADR x10, onevent
    str x10, [x9]
    ADR x9, _ent_g
    ADR x10, inv
    str x10, [x9, #G_INV]
    ADR x9, _passive_player_uuid
    MOV64 x10, 0x0000005f00000000   ; 95, 0, 0, 99
    mov x11, #99
    stp x10, x11, [x9]
    bl body
    bl clicks
    bl two
    bl ears
    bl jukeboxes
    bl dance
    bl notes
    bl memory
    bl pocket
    bl reach
    bl far
    bl deliver
    bl tonote
    bl ways
    bl air
    bl harm
    bl death
    bl keeping
Ldone:
    CSTR x0, "animal_water_allay"
    bl _t_done
    LEAVE
onevent:
    ADR x9, events
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
onchain:
    ADR x9, chained
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
; event(w0 GE_, w1-w3 where in halves of a block), as sculk.s tells of it
event:
    ADR x9, cx
    add w0, w0, #1
    str w0, [x9, #EVEV]
    fmov d3, #0.5
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ADR x0, _stub_level
    mov x1, x9
    ADR x9, _ge_mob_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret
; loose(x0 item name, w1 how many, d0-d2) -> EN*
loose:
    ENTER 64
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov w20, w1
    bl _item_find
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    mov w1, w0
    add x0, sp, #32
    mov w2, w20
    bl _item_set
    ADR x0, _stub_level
    add x1, sp, #32
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl _ent_drop
    stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+16]
    str wzr, [x0, #EN_PICKUP]
    LEAVE
; post(x19): what follows its living tick, alone: nothing moves
post:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _stub_level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    str w9, [x19, #EN_AGE]
    mov x0, x19
    CKCALL _aly_post
    ldp x29, x30, [sp], #16
    ret
.macro POST n                       ; takes w27
    mov w27, #\n
9:  bl post
    subs w27, w27, #1
    b.ne 9b
.endm
emptyclick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    mov x1, #0
    ADR x2, _stub_level
    CKCALL _aly_interact
    ldp x29, x30, [sp], #16
    ret
; potion(x0 SK*, x1 name): potion_contents, as a click in the inventory would leave it
potion:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:potion_contents"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "potion"
    mov x2, x20
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    ldp x1, x2, [sp]
    ADR x0, root
    bl _nbtr_root
    mov x0, x19
    ADR x1, root
    bl _item_comp_set
    mov x0, sp
    bl _nbtw_free
    LEAVE

room:                               ; an empty one, and an allay in its middle: x19
    ENTER
    mov w0, #0
    bl tank
    ADR x0, inv
    mov w1, #IV_SIZE
    bl _bzero
    ADR x0, cx
    mov w1, #CXS
    bl _bzero
    SPAWN x20, allay
    ADR x9, _ge_mob_fn
    str xzr, [x9]
    mov x0, x20
    LEAVE
.macro ROOM
    bl room
    mov x19, x0
.endm

body:
    ENTER
    ROOM
    IS x19, EN_WIDTH, 0x3eb33333, "0.35 wide"
    IS x19, EN_WIDTH+4, 0x3f19999a, "0.6 high"
    IS x19, EN_HEALTH, 0x41a00000, "twenty health"
    mov x0, x19
    bl _awater_xp
    EQ w0, 0, "no experience"
    ldr w0, [x19, #EN_TYPE]
    bl _animal_ops_of
    ldr x9, [x0, #AO_EGGBABY]
    ldr x10, [x0, #AO_BUCKET]
    orr x9, x9, x10
    cmp x9, #0
    cset w0, eq
    CHECK "no young, no bucket", #0
    ldr x9, [x19, #EN_AI]
    ldr w0, [x9, #AI_NGOALS]
    EQ w0, 7, "seven goals"
    PUT x19, EN_HEALTH, 0x41200000
    PUT x19, EN_AGE, 0
    POST 20
    IS x19, EN_HEALTH, 0x41400000, "two in twenty ticks"
    NOAI x19, 1
    POST 10
    IS x19, EN_HEALTH, 0x41500000, "without AI too"
    LEAVE

clicks:                             ; giving_and_taking_update_the_state_used_by_the_next_click
    ENTER
    ROOM
    bl quiet
    HELD stone, 3
    bl click
    EQ w0, 2, "one of them is gone"
    HAS EN_EQUIP, stone, 1, "it holds one"
    BIT 1, 1, "and likes who gave it"
    LDPO x9, x10, x19, LIKED
    ADR x11, _passive_player_uuid
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    CHECK "by its uuid", #0
    SOUNDS 1, entity.allay.item_given, "a sound"
    bl lastpitch
    fmov w0, s1
    EQ w0, F2, "as loud as 2"
    bl click
    EQ w0, 0, "a second stone does nothing"
    GIVE EN_STACK, stone, 5
    PUT x19, EN_SWING, 0
    bl emptyclick
    EQ w0, PR_HANDLED, "an empty hand takes it back"
    NONE EN_EQUIP, "its hands are empty"
    NONE EN_STACK, "its pocket too"
    BIT 1, 0, "it forgets"
    IS x19, EN_SWING, 1, "it swings"
    SOUNDS 1, entity.allay.item_taken, "its sound"
    CSTR x0, "minecraft:stone"
    bl _item_find
    ADR x9, inv
    ldp w10, w11, [x9]
    cmp w10, w0
    ccmp w11, #1, #0, eq
    cset w0, eq
    CHECK "the stone is in the first slot", #0
    bl items
    EQ w0, 1, "what it carried lies there"
    ADR x9, found
    ldr x20, [x9]
    IS x20, EN_STACK+SK_COUNT, 5, "all five"
    IS x20, EN_PICKUP, 10, "to be taken in ten ticks"
    ldr x9, [x20, #EN_VEL]
    ldr x10, [x20, #EN_VEL+8]
    orr x9, x9, x10
    cmp x9, #0
    cset w0, eq
    CHECK "it falls straight down", #0
    bl emptyclick
    EQ w0, 0, "nothing more to take"
    LEAVE
; items() -> w0 how many loose items, their EN* in found
items:
    ENTER 16 + 64*8
    ADR x9, box6
    MOV64 x10, 0xc059000000000000   ; -100
    MOV64 x11, 0x4059000000000000
    stp x10, x10, [x9]
    stp x10, x11, [x9, #16]
    stp x11, x11, [x9, #32]
    ADR x0, _stub_level
    mov x1, x9
    add x2, sp, #16
    mov w3, #64
    bl _ent_in_box
    mov w19, w0
    CSTR x0, "minecraft:item"
    bl _ent_find
    mov w20, w0
    add x21, sp, #16
    ADR x22, found
    mov w23, #0
1:  cbz w19, 2f
    sub w19, w19, #1
    ldr x9, [x21], #8
    ldr w10, [x9, #EN_TYPE]
    cmp w10, w20
    b.ne 1b
    ldr w10, [x9, #EN_FLAGS]
    MOV32 w11, EF2_REMOVED
    tst w10, w11
    b.ne 1b
    str x9, [x22], #8
    add w23, w23, #1
    b 1b
2:  mov w0, w23
    LEAVE

two:                                ; duplication_requires_the_tag_and_ready_flag_and_is_not_repeated
    ENTER
    ROOM
    PUT x19, W_DFLAGS, DANCES
    GIVE EN_EQUIP, stone
    HELD stone, 2
    bl click
    EQ w0, 0, "a stone makes no second"
    bl quiet
    ADR x9, events
    str xzr, [x9]
    HELD amethyst_shard, 2
    bl click
    EQ w0, 2, "a shard does"
    IS x19, DUP, 6000, "not again for 6000 ticks"
    HAS EN_EQUIP, stone, 1, "it keeps what it holds"
    SOUNDS 1, block.amethyst_block.chime, "it chimes"
    ADR x9, events
    ldr w0, [x9, #4]
    EQ w0, 18, "hearts"
    ADR x0, _stub_level
    ADR x9, box6
    MOV64 x10, 0xc024000000000000
    MOV64 x11, 0x4024000000000000
    stp x10, x10, [x9]
    stp x10, x11, [x9, #16]
    stp x11, x11, [x9, #32]
    mov x1, x9
    ADR x2, found
    mov w3, #8
    bl _ent_in_box
    EQ w0, 2, "there are two"
    ADR x9, found
    ldp x20, x21, [x9]
    cmp x20, x19
    csel x20, x21, x20, eq
    IS x20, DUP, 6000, "the young one waits as long"
    ldr w0, [x20, #EN_FLAGS]
    MOV32 w9, EF2_PERSIST
    tst w0, w9
    cset w0, ne
    CHECK "and stays", #0
    bl click
    EQ w0, 0, "not twice"
    NOAI x19, 1
    POST 3
    IS x19, DUP, 5997, "it counts down, without AI too"
    LEAVE

; ears: the_jukebox_listener_hears_ten_blocks_from_the_eye_block. Its feet are at 0.5 1 0.5, its eyes in block 0 1 0
ears:
    ENTER
    ROOM
    bl post
    ADR x9, _ge_mob_fn
    ldr x9, [x9]
    ADR x10, _aly_event
    cmp x9, x10
    cset w0, eq
    CHECK "it is told of events once it ticks", #0
    EVENT jukebox_play, 21, 5, 1
    DF DANCES, 0, "101 is too far"
    EVENT jukebox_play, 21, 3, 1
    DF DANCES, 1, "100 it hears"
    ldr w9, [x19, #W_DFLAGS]
    and w9, w9, #~DANCES
    str w9, [x19, #W_DFLAGS]
    EVENT jukebox_play, 13, 19, 1
    DF DANCES, 1, "six aside and eight up too"
    LEAVE

jukeboxes:                          ; only_the_kept_jukebox_stops_the_dance, a_no_ai_allay_does_not_dance_to_a_playing_jukebox
    ENTER
    ROOM
    bl post
    EVENT jukebox_play, 7, 3, 1
    EVENT jukebox_play, -7, 3, 1
    AIS AI_USER, 3, "the first stays the dance's"
    EVENT jukebox_stop_play, -7, 3, 1
    DF DANCES, 1, "a stop elsewhere does not end it"
    EVENT jukebox_stop_play, 7, 3, 1
    DF DANCES, 0, "its own does"
    BIT 4, 0, "none is kept"
    PUT x19, W_DFLAGS, DANCES
    EVENT jukebox_stop_play, 5, 3, 5
    DF DANCES, 0, "with none kept any stop ends it"
    NOAI x19, 1
    EVENT jukebox_play, 7, 3, 1
    DF DANCES, 0, "without AI it does not dance"
    NOAI x19, 0
    EVENT jukebox_play, 7, 3, 1
    DF DANCES, 1, "with it it does"
    ROOM
    bl post
    PUT x19, EN_FIRE, 20
    EVENT jukebox_play, 7, 3, 1
    DF DANCES, 1, "burning is no panic"
    ROOM
    bl post
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    ldr x9, [x19, #EN_AI]
    ldr w10, [x19, #EN_AGE]
    str w0, [x9, #AI_LASTDMG]
    str w10, [x9, #AI_LASTDMGAGE]
    EVENT jukebox_play, 7, 3, 1
    DF DANCES, 0, "panic is"
    PUT x19, W_DFLAGS, DANCES
    bl post
    DF DANCES, 0, "and ends a dance"
    ldr x9, [x19, #EN_AI]
    ldr w10, [x19, #EN_AGE]
    sub w10, w10, #41
    str w10, [x9, #AI_LASTDMGAGE]
    EVENT jukebox_play, 7, 3, 1
    DF DANCES, 1, "41 ticks later it is over"
    LEAVE

dance:                              ; stop_dancing_away, animate
    ENTER
    ROOM
    PUT x19, EN_AGE, 0
    bl post
    BLOCK jukebox, 3, 1, 0
    EVENT jukebox_play, 7, 3, 1
    POST 14
    DF SPINS, 1, "it turns for 14 ticks"
    IS x19, SPIN, 0x41600000, "one more each"
    IS x19, SPIN+4, 0x41500000, "and what it was"
    POST 1
    DF SPINS, 0, "not in the 15th"
    IS x19, SPIN, 0x41500000, "and back"
    POST 40
    DF SPINS, 1, "from the 55th on again"
    DF DANCES, 1, "the jukebox still stands"
    BLOCK air, 3, 1, 0
    POST 4                          ; age 60
    IS x19, EN_AGE, 60, "sixty ticks"
    DF DANCES, 0, "at a full second it sees that it is gone"
    IS x19, SPIN, 0, "it stands still"
    BLOCK jukebox, 9, 1, 5
    EVENT jukebox_play, 19, 3, 11   ; block 9 1 5: 106 away
    DF DANCES, 0, "too far to begin"
    PUT x19, W_DFLAGS, DANCES
    AIPUT AI_USER, 9
    AIPUT AI_USER+4, 1
    AIPUT AI_USER+8, 5
    PUT x19, BITS_, 4
    POST 20
    DF DANCES, 0, "too far to go on"
    ROOM
    GIVE EN_EQUIP, stone
    POST 3
    IS x19, HOLD, 0x40400000, "its arms rise"
    POST 5
    IS x19, HOLD, F5, "up to five"
    DF PICKS, 1, "it picks up"
    PUT x19, EN_EQUIP+SK_COUNT, 0
    POST 2
    IS x19, HOLD, 0x40400000, "and sink"
    DF PICKS, 0, "with empty hands it does not"
    LEAVE

notes:                              ; sculk.rs Data.tick, allay.rs listen, hear_noteblock
    ENTER
    ROOM
    bl post
    EVENT note_block_play, 11, 3, 1 ; block 5 1 0
    AIS CANDHAS, 1, "it hears the note"
    BIT 2, 0, "but it has not arrived"
    POST 1
    AIS CURHAS, 1, "it is on its way"
    AIS TRAVEL, 4, "five blocks, one of them done"
    EVENT note_block_play, 3, 3, 1
    AIS CANDHAS, 0, "no other meanwhile"
    POST 3
    BIT 2, 0, "not yet"
    POST 1
    BIT 2, 1, "after five ticks it likes that note block"
    IS x19, NOTE, 5, "x"
    IS x19, NOTE+4, 1, "y"
    IS x19, NOTE+8, 0, "z"
    IS x19, NOTECD, 600, "for 600 ticks"
    AIS CURHAS, 0, "all is quiet"
    POST 10
    IS x19, NOTECD, 590, "they count down"
    EVENT note_block_play, 3, 3, 1
    AIS CANDHAS, 0, "another note block means nothing now"
    EVENT note_block_play, 11, 3, 1
    POST 5
    IS x19, NOTECD, 600, "its own starts it anew"
    ROOM
    bl post
    EVENT note_block_play, 33, 5, 1
    AIS CANDHAS, 0, "257 is too far"
    EVENT note_block_play, 33, 3, 1
    AIS CANDHAS, 1, "256 it hears"
    EVENT note_block_play, 9, 3, 1
    EVENT note_block_play, 13, 3, 1
    POST 1
    AIS TRAVEL, 3, "the nearest of a tick"
    ROOM
    bl post
    NOAI x19, 1
    EVENT note_block_play, 11, 3, 1
    AIS CANDHAS, 0, "without AI it hears nothing"
    NOAI x19, 0
    ADR x9, cx
    mov w10, #4
    str w10, [x9, #EVFLAGS]
    EVENT note_block_play, 11, 3, 1
    AIS CANDHAS, 0, "nor what wool dampens"
    ROOM                            ; somebody else who listens, and nobody left
    ADR x9, _ge_mob_fn
    ADR x10, onchain
    str x10, [x9]
    bl post
    ADR x9, chained
    str xzr, [x9]
    EVENT note_block_play, 11, 3, 1
    EVENT block_change, 11, 3, 1
    ADR x9, chained
    ldr w0, [x9]
    EQ w0, 2, "who listened before still hears everything"
    ADR x9, _stub_level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #100
    str x10, [x9, #LVL_TIME]
    EVENT note_block_play, 11, 3, 1
    ADR x9, _ge_mob_fn
    ldr x9, [x9]
    ADR x10, onchain
    cmp x9, x10
    cset w0, eq
    CHECK "without allays nobody asks us any more", #0
    LEAVE

.macro AFTER ttl, ai, n, want
    ROOM
    PUT x19, BITS_, 1
    mov x9, #(\ttl+1)
    str x9, [x19, #TTL]
    NOAI x19, \ai
    POST \n
    BIT 1, \want, "how long it likes: \ttl after \n"
.endm
memory:                             ; a_finite_liked_player_expires_only_under_ai
    ENTER
    AFTER 2, 0, 2, 1
    AFTER 2, 0, 3, 0
    AFTER 0, 0, 1, 0
    AFTER 2, 1, 3, 1
    AFTER -1, 0, 3, 1               ; for ever
    ROOM
    PUT x19, PICK, 3
    POST 2
    IS x19, PICK, 1, "a cooldown of 0 is still one"
    POST 1
    IS x19, PICK, 0, "for a tick"
    LEAVE

pocket:                             ; pocket_merges_and_splits_full_stacks, a_held_potion_matches_only_its_own_contents
    ENTER
    ROOM
    GIVE EN_EQUIP, snowball
    ITEM x20, snowball, 10, DHALF, D1, DHALF
    POST 1
    HAS EN_STACK, snowball, 10, "it picks up ten"
    ldr w0, [x20, #EN_FLAGS]
    MOV32 w9, EF2_REMOVED
    tst w0, w9
    cset w0, ne
    CHECK "all of them", #0
    SOUNDS 1, entity.item.pickup, "with a sound"
    ITEM x20, snowball, 10, DHALF, D1, DHALF
    POST 1
    HAS EN_STACK, snowball, 16, "sixteen is all it can carry"
    IS x20, EN_STACK+SK_COUNT, 4, "four stay"
    POST 3
    IS x20, EN_STACK+SK_COUNT, 4, "and stay"
    ROOM
    GIVE EN_EQUIP, potion
    add x0, x19, #EN_EQUIP
    CSTR x1, "minecraft:swiftness"
    bl potion
    ITEM x20, potion, 1, DHALF, D1, DHALF
    POST 1
    NONE EN_STACK, "a potion without contents is another"
    add x0, x20, #EN_STACK
    CSTR x1, "minecraft:healing"
    bl potion
    POST 1
    NONE EN_STACK, "so is healing"
    add x0, x20, #EN_STACK
    CSTR x1, "minecraft:swiftness"
    bl potion
    POST 1
    HAS EN_STACK, potion, 1, "swiftness is the same"
    LEAVE

.macro REACH y, z, want             ; hundredths
    ROOM
    NOAI x19, 1
    GIVE EN_EQUIP, stone
    mov w0, #\y
    mov w1, #\z
    bl place
    POST 1
    MOV32 w9, EN_STACK
    ldr w9, [x19, #EN_STACK+SK_COUNT]
    cmp w9, #0
    cset w0, gt
    EQ w0, \want, "in reach: \y \z"
.endm
place:                              ; a stone at x 0.5, y and z in hundredths
    ENTER
    scvtf d1, w0
    scvtf d2, w1
    mov w9, #100
    scvtf d3, w9
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    fmov d0, #0.5
    CSTR x0, "minecraft:stone"
    mov w1, #1
    bl loose
    LEAVE
reach:                              ; the box grown by one against the item's own box: 0.25 wide and high, allay 0.35 by 0.6
    ENTER
    REACH 100, 50, 1
    REACH 100, 179, 1               ; 0.5 + 0.175 + 1 + 0.125 = 1.8
    REACH 100, 181, 0
    REACH 259, 50, 1                ; 1 + 0.6 + 1
    REACH 261, 50, 0
    ROOM
    GIVE EN_EQUIP, stone
    PUT x19, PICK, 5
    mov w0, #100
    mov w1, #50
    bl place
    POST 1
    NONE EN_STACK, "not while it waits"
    ROOM
    ADR x9, _ai_world
    ldr w10, [x9, #AW_FLAGS]
    and w11, w10, #~AWF_GRIEF
    str w11, [x9, #AW_FLAGS]
    mov w20, w10
    GIVE EN_EQUIP, stone
    mov w0, #100
    mov w1, #50
    bl place
    POST 1
    NONE EN_STACK, "nor without mob griefing"
    ADR x9, _ai_world
    str w20, [x9, #AW_FLAGS]
    LEAVE

far:                                ; GoToWantedItem
    ENTER
    ROOM
    GIVE EN_EQUIP, stone
    ITEM x20, stone, 1, DHALF, D1, 0x4014000000000000
    ITEM x21, stone, 1, DHALF, D1, 0x4010000000000000
    ITEM x22, dirt, 1, DHALF, D1, D3
    POST 1
    AIS WANTS, 1, "it sees one"
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_USER+32]
    MOV64 x10, 0x4010000000000000
    cmp x9, x10
    cset w0, eq
    CHECK "the nearer of the two, not the dirt", #0
    GO _gl_allay_fetch, GL_USE
    EQ w0, 1, "it goes there"
    GO _gl_allay_give, GL_USE
    EQ w0, 0, "before all else"
    bl wall
    POST 1
    AIS WANTS, 0, "not through a wall"
    ROOM
    GIVE EN_EQUIP, stone
    ITEM x20, stone, 3, DHALF, D1, 0x4014000000000000
    ALL 60
    HAS EN_STACK, stone, 3, "it fetches them"
    LEAVE

wall:                               ; stone across the room at z 2
    ENTER
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w20, w0
    mov w21, #-8
1:  mov w22, #1
2:  ADR x0, _stub_level
    mov w1, w21
    mov w2, w22
    mov w3, #2
    mov w4, w20
    mov w5, #0
    bl _lvl_set
    add w22, w22, #1
    cmp w22, #7
    b.lt 2b
    add w21, w21, #1
    cmp w21, #9
    b.lt 1b
    LEAVE

deliver:                            ; allays.rs deliver
    ENTER
    ROOM
    PUT x19, BITS_, 1
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    STPO x9, x10, x19, LIKED
    GIVE EN_EQUIP, stone
    GIVE EN_STACK, stone, 3
    AT D2, D1, DHALF
    mov w0, #0
    bl playerat
    bl quiet
    ADR x9, _stub_level
    mov x10, #13
    str x10, [x9, #LVL_TIME]
    ADR x0, _stub_level+LVL_RNG
    mov w1, #5
    bl _lr_seed
    ADR x9, _stub_level
    ldp x10, x11, [x9, #LVL_RNG]
    ldr x12, [x9, #LVL_RNG+16]
    ADR x0, lrcopy
    stp x10, x11, [x0]
    str x12, [x0, #16]
    bl _lr_double
    fmov d8, d0
    ADR x0, lrcopy
    mov w1, #16
    bl _lr_bound
    mov w22, w0
    POST 1                          ; at tick 14
    HAS EN_STACK, stone, 2, "one leaves"
    IS x19, PICK, 61, "for sixty ticks it picks up nothing"
    MOV64 x9, 0x3feccccccccccccd
    fmov d1, x9
    fcmp d8, d1
    cset w0, mi
    mov w21, w0
    CSTR x0, "minecraft:entity.allay.item_thrown"
    bl heard
    cmp w0, w21
    cset w0, eq
    CHECK "a sound nine times of ten, every seventh tick", #0
    cbz w21, 1f
    bl lastpitch
    ADR x9, pitches
    ldr s1, [x9, w22, uxtw #2]
    fcmp s0, s1
    cset w0, eq
    CHECK "in one of sixteen pitches", x22
1:  bl items
    EQ w0, 1, "it flies"
    ADR x9, found
    ldr x20, [x9]
    IS x20, EN_STACK+SK_COUNT, 1, "one alone"
    IS x20, EN_PICKUP, 10, "ten ticks"
    ldr q0, [x20, #THROWER]
    ldr q1, [x19, #EN_UUID]
    cmeq v0.2d, v0.2d, v1.2d
    uminv b0, v0.16b
    fmov w0, s0
    tst w0, #0xff
    cset w0, ne
    CHECK "thrown by the allay", #0
    ; from the feet 0.5 1 0.5 to the eyes 2 2.625 0.5 and one more: 1.5 2.625 0, of length 3.0233
    fmov d8, #1.5
    MOV64 x9, 0x4005000000000000
    fmov d9, x9
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    fsqrt d10, d0
    MOV64 x9, 0x3fc999999999999a
    fmov d2, x9
    fdiv d0, d8, d10
    fmul d0, d0, d2
    ldr d1, [x20, #EN_VEL]
    fcmp d0, d1
    cset w0, eq
    CHECK "sideways 0.2", #0
    MOV64 x9, 0x3fd3333333333333
    fmov d2, x9
    fdiv d0, d9, d10
    fmul d0, d0, d2
    ldr d1, [x20, #EN_VEL+8]
    fcmp d0, d1
    cset w0, eq
    CHECK "upwards 0.3", #0
    mov x0, x19
    bl _ent_eye_y
    MOV64 x9, 0x3fc999999999999a
    fmov d2, x9
    fsub d0, d0, d2
    ldr d1, [x20, #EN_POS+8]
    fcmp d0, d1
    cset w0, eq
    CHECK "from 0.2 below its eyes", #0
    POST 2
    NONE EN_STACK, "one each tick"
    GIVE EN_STACK, stone, 3
    AT 0x4010000000000000, D1, DHALF
    mov w0, #0
    bl playerat
    POST 1
    HAS EN_STACK, stone, 3, "not from more than three blocks"
    AT D2, D1, DHALF
    mov w0, #TIF_SPECTATOR
    bl playerat
    POST 1
    HAS EN_STACK, stone, 3, "nor to a spectator"
    AT D2, D1, DHALF
    mov w0, #0
    bl playerat
    PUT x19, LIKED, 7
    POST 1
    HAS EN_STACK, stone, 3, "nor to somebody else"
    STPO xzr, xzr, x19, LIKED
    PUT x19, LIKED+8, 1
    POST 1
    HAS EN_STACK, stone, 2, "one saved before players had names belongs to who plays"
    PUT x19, EN_EQUIP+SK_COUNT, 0
    POST 1
    HAS EN_STACK, stone, 2, "with empty hands it gives nothing"
    LEAVE

tonote:                             ; noteblock_deposit
    ENTER
    ROOM
    BLOCK note_block, 1, 1, 0
    PUT x19, BITS_, 2
    PUT x19, NOTE, 1
    PUT x19, NOTE+4, 1
    PUT x19, NOTE+8, 0
    PUT x19, NOTECD, 5
    GIVE EN_EQUIP, stone
    GIVE EN_STACK, stone, 9
    GO _gl_allay_give, GL_USE
    EQ w0, 1, "it has where to bring it"
    POST 4
    HAS EN_STACK, stone, 5, "onto the note block"
    POST 1
    HAS EN_STACK, stone, 5, "until it was silent too long"
    BIT 2, 0, "then it is forgotten"
    PUT x19, BITS_, 2
    PUT x19, NOTECD, 50
    BLOCK stone, 1, 1, 0
    POST 1
    HAS EN_STACK, stone, 5, "it must still be one"
    BIT 2, 0, "or it is forgotten"
    BLOCK note_block, 1, 1, 0
    PUT x19, BITS_, 0x102
    POST 1
    HAS EN_STACK, stone, 5, "not from another dimension"
    LEAVE

ways:                               ; StayCloseToTarget, 16 and 4
    ENTER
    ROOM
    PUT x19, BITS_, 1
.irp z, 15, 16
    mov w9, #\z
    scvtf d2, w9
    fmov d0, #0.5
    fadd d2, d2, d0
    fmov d1, #1.0
    mov w0, #0
    bl playerat
    GO _gl_allay_stay, GL_USE
    EQ w0, (\z/16), "it follows from sixteen on", \z
.endr
.irp z, 4, 5
    mov w9, #\z
    scvtf d2, w9
    fmov d0, #0.5
    fadd d2, d2, d0
    fmov d1, #1.0
    mov w0, #0
    bl playerat
    GO _gl_allay_stay, GL_CONT
    EQ w0, (\z/5), "until four", \z
.endr
    AT DHALF, D1, 0x4050200000000000 ; 64.5: 64 away
    mov w0, #0
    bl playerat
    GO _gl_allay_stay, GL_USE
    EQ w0, 1, "over 64"
    AT DHALF, D1, 0x4050400000000000
    mov w0, #0
    bl playerat
    GO _gl_allay_stay, GL_USE
    EQ w0, 0, "no more"
    PUT x19, BITS_, 0
    AT DHALF, D1, 0x4040200000000000
    mov w0, #0
    bl playerat
    GO _gl_allay_stay, GL_USE
    EQ w0, 0, "it does not follow whom it does not know"
    LEAVE

air:                                ; an_allay_wanders_up_to_ten_blocks_away
    ENTER 32
    bl _stub_clear                  ; nothing around
    SPAWN x19, allay
    ldr x9, [x19, #EN_AI]
    add x9, x9, #AI_GOALS
    ADR x10, _gl_stroll
1:  ldr x11, [x9]
    cmp x11, x10
    b.eq 2f
    add x9, x9, #GS_SIZE
    b 1b
2:  ldr x9, [x9, #GS_PARAMS]
    ldr x20, [x9, #GST_POSFN]
    movi d8, #0
    mov w21, #300
    mov w22, #0
3:  mov x0, x19
    ADR x1, spot
    blr x20
    cbz w0, 4f
    add w22, w22, #1
    ADR x9, spot
    ldr d0, [x9]
    ldr d1, [x9, #16]
    frintm d0, d0
    frintm d1, d1
    fabs d0, d0
    fabs d1, d1
    fmaxnm d0, d0, d1
    fmaxnm d8, d8, d0
4:  subs w21, w21, #1
    b.ne 3b
    cmp w22, #30
    cset w0, hi
    CHECK "it finds places in the air", x22
    fmov d0, #9.0
    fmov d1, #11.0
    fcmp d8, d0
    cset w0, ge
    fcmp d8, d1
    csel w0, w0, wzr, mi
    fcvtzs x20, d8
    CHECK "up to ten blocks out, not eight", x20
    LEAVE

.macro HIT what, by                 ; w0 = answer
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:\what"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #1.0
    mov x2, \by
    CKCALL _awater_hurt
.endm
harm:                               ; ai.rs: nothing of the player it likes
    ENTER
    ROOM
    PUT x19, BITS_, 1
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    STPO x9, x10, x19, LIKED
    HIT player_attack, #1
    EQ w0, 0, "its player does not hurt it"
    IS x19, EN_HEALTH, 0x41a00000, "it is whole"
    SPAWN x20, arrow
    MOV32 w9, 0x7fffffff
    str w9, [x20, #EN_OWNER]
    HIT arrow, x20
    EQ w0, 0, "nor their arrow"
    HIT fall, #0
    EQ w0, 1, "but others do"
    ROOM
    PUT x19, BITS_, 1
    PUT x19, LIKED+8, 5
    HIT player_attack, #1
    EQ w0, 1, "and a player it does not like"
    LEAVE

death:                              ; Allay.dropEquipment
    ENTER
    ROOM
    GIVE EN_EQUIP, stone
    GIVE EN_STACK, dirt, 7
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:generic"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    mov w9, #100
    scvtf s0, w9
    mov x2, #0
    CKCALL _awater_hurt
    EQ w0, 1, "it dies"
    bl items
    EQ w0, 2, "two things fall"
    ADR x9, found
    ldp x20, x21, [x9]
    IS x20, EN_STACK+SK_COUNT, 7, "first its pocket"
    IS x21, EN_STACK+SK_COUNT, 1, "then what it held"
    NONE EN_EQUIP, "it holds nothing"
    LEAVE

keeping:                            ; entity_nbt.rs
    ENTER
    ROOM
    bl post
    GIVE EN_STACK, snowball, 9
    PUT x19, DUP, 1234
    PUT x19, PICK, 18
    PUT x19, BITS_, 0x103
    PUT x19, NOTE, -5
    PUT x19, NOTE+4, 70
    PUT x19, NOTE+8, 300
    PUT x19, NOTECD, 44
    mov x9, #78
    str x9, [x19, #TTL]
    MOV64 x9, 0x0000005f00000000
    mov x10, #99
    STPO x9, x10, x19, LIKED
    ldr x9, [x19, #EN_AI]
    add x9, x9, #(AI_USER+48)
    fmov d0, #1.5
    fmov d1, #2.5
    stp d0, d1, [x9]
    str d1, [x9, #16]
    fmov s0, #6.5
    str s0, [x9, #24]
    mov w10, #1
    str w10, [x9, #28]
    AIPUT TRAVEL, 4
    mov x0, x19
    bl copy
    mov x19, x0
    HAS EN_STACK, snowball, 9, "its pocket"
    IS x19, DUP, 1234, "duplication"
    IS x19, PICK, 18, "waiting to pick up"
    IS x19, BITS_, 0x103, "whom and what it likes, and where"
    IS x19, NOTE, -5, "note block x"
    IS x19, NOTE+4, 70, "note block y"
    IS x19, NOTE+8, 300, "note block z"
    IS x19, NOTECD, 44, "how long"
    IS x19, TTL, 78, "how long it likes its player"
    IS x19, LIKED+4, 95, "their uuid"
    IS x19, LIKED+8, 99, "their uuid"
    AIS CURHAS, 1, "the note on its way"
    AIS TRAVEL, 4, "how far it has to go"
    AIS AI_USER+48+24, 0x40d00000, "its distance"
    AIS AI_USER+48+4, 0x3ff80000, "from where"
    AIS CANDHAS, 0, "no other"
    CSTR x0, "DuplicationCooldown"
    bl savedint
    EQ w0, 1234, "in vanilla's name"
    ROOM
    PUT x19, BITS_, 1
    PUT x19, LIKED+8, 1
    mov x0, x19
    bl copy
    mov x19, x0
    IS x19, BITS_, 1, "for ever"
    IS x19, TTL, 0, "has no end"
    IS x19, PICK, 0, "nothing to wait for"
    NONE EN_STACK, "nothing carried"
    LEAVE
.section __TEXT,__const
.p2align 2
pitches: .float 0.5625, 0.625, 0.75, 0.9375, 1.0, 1.0, 1.125, 1.25, 1.5, 1.875, 2.0, 2.25, 2.5, 3.0, 3.75, 4.0
