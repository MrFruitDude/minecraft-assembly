; spawn.s against stub_spawn.s: caps, rule truth tables, difficulty, despawning, a fixed seed's positions
; and chunk order, 200,000 ticks. With REALPACK defined it runs what does not depend on the stub's data
; on the player's own pack instead. With SCAN the module's own surface scan is used and timed.
.include "test.inc"
.include "parity.inc"
.set C_SPAWNABLE, 72
.set C_COUNTS, 96
.set C_PCOUNTS, 128
.set C_NP, 32

.data
.p2align 3
Lone:   .double 8, 64, 8
Lcave:  .double 8, 21, 8
Ltwo:   .double 8, 64, 8, 120, 64, 8
Lfar:   .double 1000, 64, 1000
Lpos:   .double 8.5, 64, 8.5
Lbad_in: .long 0
Lbad_near: .long 0
Lown_surface: .quad 0              ; spawn.s's own surface function
Lbad_ground: .long 0
Lmaxseen: .long 0
Lspawned: .quad 0
Lhash:  .quad 0
Lrest:  .long 10000000
.zerofill __DATA,__bss,Lpl,64,4
.zerofill __DATA,__bss,Lorder,8*2048,4
.zerofill __DATA,__bss,Lbe,512,4

; type(name) -> \r
.macro TYPE r, name
    CSTR x0, "minecraft:\name"
    bl _ent_find
    mov \r, w0
.endm
.macro PUT x, y, z, name
    CSTR x0, "minecraft:\name"
    bl _stub_state
    mov w3, w0
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    bl _stub_put
.endm
.macro LIGHT x, y, z, v
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    mov w3, #\v
    bl _stub_light
.endm
.macro SEEDR s
    ADR x0, _stub_lvl+LVL_RNG
    mov x1, #\s
    bl _lr_seed
.endm
; RULE type, x, y, z, reason, expected, label
.macro RULE name, x, y, z, reason, want, label
    CSTR x0, "minecraft:\name"
    bl _ent_find
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w4, #\reason
    CKCALL _spawn_rules
    cmp w0, #\want
    cset x0, eq
    CHECK "\label", #\reason
.endm
.macro PLACE name, x, y, z, want, label
    CSTR x0, "minecraft:\name"
    bl _ent_find
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    CKCALL _spawn_place_ok
    cmp w0, #\want
    cset x0, eq
    CHECK "\label", #\want
.endm
.macro SETUP pl, n
    ADR x0, _stub_lvl
    ADR x1, \pl
    mov w2, #\n
    CKCALL _spawn_setup
.endm

.text
FN _main
    ENTER 64
.ifdef REALPACK
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f                      ; 0 = opened (pack.s)
    CSTR x0, "SKIP: no build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
1:
.endif
    bl _stub_init
    CKCALL _spawn_init
    ADR x9, _spawn_env
    str wzr, [x9]                   ; day
    ADR x9, _spawn_surface_fn
    ldr x10, [x9]
    ADR x9, Lown_surface
    str x10, [x9]
.ifndef SCAN                        ; SCAN keeps the module's own look down from the top of the level
    ADR x9, _spawn_surface_fn
    ADR x10, _stub_surface
    str x10, [x9]
.endif
    CSTR x0, "SPAWN_DUMP"           ; prints every biome's lists, to compare with the data by hand
    bl _getenv
    cbz x0, 2f
    bl Ldump
2:  bl Lt_caps
    bl Lt_rules
    bl Lt_place
    bl Lt_difficulty
    bl Lt_despawn
    bl Lt_spawner
    bl Lt_phantoms
.ifndef REALPACK
    bl Lt_order
    bl Lt_model
    bl Lt_animals
.endif
.ifndef NOSOAK
    bl Lt_soak
.endif
    bl Lt_shared
    bl Lt_solid
.ifdef REALPACK
    bl Lt_biomes
.endif
    bl Lt_recorded
    CSTR x0, "spawn"
    bl _t_done
    LEAVE

.ifdef REALPACK
; ---------------------------------------------------------------- the biome map of a chunk
; Column i of a chunk has the CH_BIOME value i: 0 to 9 are our old terrain's biomes, from 10 on biome i-10 of the pack.
; The default _spawn_biome_fn has to give each its own id, and that biome's lists go to build/t_spawn/biomes.txt, for
; test/biome_lists.py to compare with the game's data.
.data
.p2align 3
Lbfile: .quad 0
.zerofill __DATA,__bss,Lbchunk,1664,4
.text
; Lbhas(w0 biome, w1 category, x2 cstr type) -> w0 1 when the list has it
Lbhas:
    ENTER
    mov w20, w1
    mov w19, w0
    mov x0, x2
    bl _ent_find
    mov w21, w0
    mov w0, w19
    mov w1, w20
    bl _spawn_biome_list
1:  cbz w1, 2f
    ldr w9, [x0], #20
    sub w1, w1, #1
    cmp w9, w21
    b.ne 1b
    mov w0, #1
    LEAVE
2:  mov w0, #0
    LEAVE
.macro BIOMEHAS biome, cat, type, want
    CSTR x0, "minecraft:\biome"
    bl _biome_find
    add w0, w0, #10                 ; the chunk's value
    bl _spawn_map_biome
    mov w1, #\cat
    CSTR x2, "minecraft:\type"
    bl Lbhas
    cmp w0, #\want
    cset w0, eq
    CHECK "\biome: \type \want", #\cat
.endm
.macro OLD value, biome
    CSTR x0, "minecraft:\biome"
    bl _biome_find
    mov w19, w0
    mov w0, #\value
    CKCALL _spawn_map_biome
    cmp w0, w19
    cset w0, eq
    CHECK "old biome \biome", x19
.endm
; Lname_of(w0 section, w1 id) -> cstr, the first field of a 64 byte record
Lname_of:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    mov x1, #0
    bl _pack_sec
    ldr w1, [sp, #16]
    add x0, x0, x1, lsl #6
    ldr w0, [x0]
    ldp x29, x30, [sp], #32
    b _pack_str
.set SW_WEIGHT, 8                   ; spawn.s, SW
.set SW_MAX, 16
.set SW_SIZE, 20
Lt_biomes:
    ENTER 64
    mov w0, #SEC_BIOMES
    mov x1, sp
    bl _pack_sec
    ldr x26, [sp]
    lsr x26, x26, #6                ; biomes
    ADR x9, Lbchunk
    add x9, x9, #CH_BIOME
    mov w10, #0
1:  strb w10, [x9, w10, uxtw]
    add w10, w10, #1
    cmp w10, #256
    b.lo 1b
    ADR x9, _stub_chunk
    ADR x10, Lbchunk
    str x10, [x9]
    mov w20, #0
    mov w21, #0
2:  add w9, w20, #10
    and w1, w9, #15
    lsr w3, w9, #4
    sub w1, w1, #32                 ; a chunk left of 0
    add w3, w3, #48
    ADR x0, _stub_lvl
    mov w2, #70
    ADR x9, _spawn_biome_fn
    ldr x9, [x9]
    blr x9
    cmp w0, w20
    cinc w21, w21, ne
    add w20, w20, #1
    cmp w20, w26
    b.lo 2b
    cmp w21, #0
    cset w0, eq
    CHECK "every biome of the pack has its own id", x21
    ADR x9, _stub_chunk
    str xzr, [x9]
    OLD 0, ocean
    OLD 1, beach
    OLD 2, plains
    OLD 3, forest
    OLD 4, birch_forest
    OLD 5, taiga
    OLD 6, desert
    OLD 7, snowy_plains
    OLD 9, swamp
    BIOMEHAS snowy_plains, 0, stray, 1
    BIOMEHAS snowy_plains, 1, polar_bear, 1
    BIOMEHAS snowy_plains, 1, cow, 0
    BIOMEHAS desert, 0, husk, 1
    BIOMEHAS desert, 1, cow, 0
    BIOMEHAS ocean, 0, drowned, 1
    BIOMEHAS ocean, 1, cow, 0
    BIOMEHAS plains, 0, stray, 0
    BIOMEHAS plains, 1, cow, 1
    BIOMEHAS dripstone_caves, 0, drowned, 1
    BIOMEHAS deep_dark, 0, zombie, 0
    ; all lists
    CSTR x0, "build/t_spawn/biomes.txt"
    CSTR x1, "w"
    bl _fopen
    mov x27, x0
    mov w20, #0
3:  mov w19, #0
4:  add w0, w20, #10
    bl _spawn_map_biome
    mov w1, w19
    bl _spawn_biome_list
    mov x21, x0
    mov w22, w1
5:  cbz w22, 6f
    mov w0, #SEC_BIOMES
    mov w1, w20
    bl Lname_of
    str x0, [sp]
    ldr w1, [x21]
    mov w0, #SEC_ENTTYPES
    bl Lname_of
    str x0, [sp, #16]
    str x19, [sp, #8]
    ldp w9, w10, [x21, #SW_WEIGHT]
    ldr w11, [x21, #SW_MAX]
    stp x9, x10, [sp, #24]
    str x11, [sp, #40]
    mov x0, x27
    CSTR x1, "%s %d %s %d %d %d\n"
    bl _fprintf
    add x21, x21, #SW_SIZE
    sub w22, w22, #1
    b 5b
6:  add w19, w19, #1
    cmp w19, #8
    b.lo 4b
    add w20, w20, #1
    cmp w20, w26
    b.lo 3b
    mov x0, x27
    bl _fclose
    LEAVE
.endif

Ldump:
    ENTER 48
    ; the exporter's own answers, when they lie there (cmp.py makes the .bin): then the rules run on them
    CSTR x0, "build/t_spawn/vstates.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 1f
    ldr x1, [sp]
    lsr x1, x1, #1
    CKCALL _spawn_use_states
    CHECK "every state has exported flags", #0
1:  CSTR x0, "build/t_spawn/placements.json"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 1f
    ldr x1, [sp]
    CKCALL _spawn_use_placements
    mov w19, w0
    cmp w0, #80
    cset x0, hi
    CHECK "the exported placements are read", x19
1:
    bl _spawn_state_table
    lsl x2, x1, #3
    mov x1, x0
    CSTR x0, "build/t_spawn/states.bin"
    bl _rt_write_file
    mov w19, #0
1:  mov w20, #0
2:  mov w0, w19
    mov w1, w20
    bl _spawn_biome_list
    mov x21, x0
    mov w22, w1
    mov x24, x3
3:  cbz w22, 4f
    sub w22, w22, #1
    ldp w9, w10, [x21]
    stp x19, x20, [sp]
    stp x9, x10, [sp, #16]
    ldr w9, [x21, #8]
    str x9, [sp, #32]
    ldr w9, [x21, #12]
    ldr w10, [x21, #16]
    add w9, w9, w10, lsl #8
    str x9, [sp, #40]
    add x21, x21, #20
    CSTR x0, "L %d %d %d %d %d %d\n"
    bl _printf
    b 3b
4:  add w20, w20, #1
    cmp w20, #8
    b.lo 2b
    ldr s0, [x24, #128]
    fcvt d0, s0
    str x19, [sp]
    str d0, [sp, #8]
    ldr w9, [x24, #132]
    ldr w10, [x24, #136]
    stp x9, x10, [sp, #16]
    CSTR x0, "B %d %.6f %d %d\n"
    bl _printf
    ldr w22, [x24, #136]
    ldr x21, [x24, #144]
5:  cbz w22, 6f
    sub w22, w22, #1
    ldr x9, [x21]
    ldp d0, d1, [x21, #8]
    add x21, x21, #24
    stp x19, x9, [sp]
    stp d0, d1, [sp, #16]
    CSTR x0, "C %d %d %.6f %.6f\n"
    bl _printf
    b 5b
6:  add w19, w19, #1
    cmp w19, #68
    b.lo 1b
    LEAVE

; ---------------------------------------------------------------- caps (the cases of spawn_selection.rs)
; pool(w0 n, w1 type, w2 x): n mobs of a type at x, 64, 8
Lpool:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
1:  cbz w19, 2f
    sub w19, w19, #1
    ADR x0, _stub_lvl
    mov w1, w20
    scvtf d0, w21
    mov w9, #64
    scvtf d1, w9
    fmov d2, #8.0
    bl _ent_spawn
    b 1b
2:  LEAVE
; caps(w0 mobs, w1 type, w2 category, w3 chunks): global | local at chunk 0,0 << 1, one player at 8, 64, 8
Lcaps:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _stub_clear
    mov w0, w19
    mov w1, w20
    mov w2, #8
    bl Lpool
    SETUP Lone, 1
    CKCALL _spawn_count
    ADR x9, _spawn_ctx
    str w22, [x9, #C_SPAWNABLE]
    mov w0, w21
    CKCALL _spawn_can_global
    mov w23, w0
    mov w0, #0
    mov w1, #0
    mov w2, w21
    CKCALL _spawn_can_local
    orr w0, w23, w0, lsl #1
    LEAVE
.macro CAPS n, type, cat, chunks, want
    TYPE w1, \type
    mov w0, #\n
    mov w2, #\cat
    mov w3, #\chunks
    bl Lcaps
    cmp w0, #\want
    cset x0, eq
    CHECK "caps: \n \type over \chunks chunks", #\want
.endm
Lt_caps:
    ENTER
    CAPS 69, zombie, 0, 289, 3
    CAPS 70, zombie, 0, 289, 0
    CAPS 33, zombie, 0, 144, 3
    CAPS 34, zombie, 0, 144, 2
    CAPS 9, cow, 1, 289, 3
    CAPS 10, cow, 1, 289, 0
    CAPS 14, bat, 2, 289, 3
    CAPS 15, bat, 2, 289, 0
    CAPS 5, squid, 5, 289, 0
    CAPS 19, cod, 6, 289, 3
    CAPS 20, cod, 6, 289, 0
    CAPS 80, item, 0, 289, 3        ; misc counts nowhere
    ; the caps are settings
    ADR x9, _spawn_limits
    mov w10, #0
    str w10, [x9]
    CAPS 0, zombie, 0, 289, 0
    ADR x9, _spawn_limits
    mov w10, #100
    str w10, [x9]
    CAPS 99, zombie, 0, 289, 3
    CAPS 100, zombie, 0, 289, 0
    ADR x9, _spawn_limits
    mov w10, #70
    str w10, [x9]
    ; a persistent mob does not count
    bl _stub_clear
    TYPE w1, zombie
    mov w0, #70
    mov w2, #8
    bl Lpool
    ADR x9, _stub_ents
    ldr w10, [x9, #EN_FLAGS]
    orr w10, w10, #EF2_PERSIST
    str w10, [x9, #EN_FLAGS]
    SETUP Lone, 1
    bl _spawn_count
    ADR x9, _spawn_ctx
    ldr w10, [x9, #C_COUNTS]
    cmp w10, #69
    cset x0, eq
    CHECK "a persistent zombie is not counted", x10
    ; two players at 8 and 120, limit 3, 578 chunks: three monsters in chunk 3 are near both, three in
    ; chunk -5 near the first only
    ADR x9, _spawn_limits
    mov w10, #3
    str w10, [x9]
    mov w0, #56
    mov w1, #0b000
    bl Ltwoplayers
    mov w0, #-72
    mov w1, #0b110
    bl Ltwoplayers
    ADR x9, _spawn_limits
    mov w10, #70
    str w10, [x9]
    ; the counter of one player: 17 by 17 chunks
    bl _spawn_reset
    SETUP Lone, 1
    CKCALL _spawn_track
    mov w19, w0
    cmp w0, #289
    cset x0, eq
    CHECK "289 chunks around a player", x19
    SETUP Ltwo, 2                   ; 7 chunks east: 7 more columns
    CKCALL _spawn_track
    mov w19, w0
    mov w9, #289+7*17
    cmp w0, w9
    cset x0, eq
    CHECK "two players share chunks", x19
    SETUP Lfar, 1
    CKCALL _spawn_track
    mov w19, w0
    cmp w0, #289
    cset x0, eq
    CHECK "the chunks follow the player", x19
    SETUP Lone, 0
    CKCALL _spawn_track
    cmp w0, #0
    cset x0, eq
    CHECK "no player, no chunks", x0
    LEAVE
; twoplayers(w0 x of three zombies, w1 wanted bits: local at chunk -5, 3, 12; the global cap is open)
Ltwoplayers:
    ENTER
    mov w19, w0
    mov w20, w1
    bl _stub_clear
    TYPE w1, zombie
    mov w0, #3
    mov w2, w19
    bl Lpool
    SETUP Ltwo, 2
    bl _spawn_count
    ADR x9, _spawn_ctx
    mov w10, #578
    str w10, [x9, #C_SPAWNABLE]
    mov w0, #0
    bl _spawn_can_global
    CHECK "two players: 3 of 6", x19
    mov w0, #-5
    mov w1, #0
    mov w2, #0
    bl _spawn_can_local
    mov w21, w0
    mov w0, #3
    mov w1, #0
    mov w2, #0
    bl _spawn_can_local
    orr w21, w21, w0, lsl #1
    mov w0, #12
    mov w1, #0
    mov w2, #0
    bl _spawn_can_local
    orr w21, w21, w0, lsl #2
    cmp w21, w20
    cset x0, eq
    CHECK "two players: local caps", x21
    LEAVE

; ---------------------------------------------------------------- rules
Lt_rules:
    ENTER
    bl _stub_clear
    PUT 0, 64, 1, air
    LIGHT 1, 64, 0, 0x00            ; dark
    LIGHT 2, 64, 0, 0x0f            ; torch light
    LIGHT 3, 64, 0, 0x80            ; sky 8
    LIGHT 4, 64, 0, 0x90            ; sky 9
    LIGHT 5, 64, 0, 0x01            ; any block light at all
    SETUP Lone, 1
    ; seed 7: nextInt(32) misses a full sky (spawn_rules.rs)
    SEEDR 7
    RULE zombie, 0, 64, 0, 0, 0, "zombie by day"
    RULE zombie, 1, 64, 0, 0, 1, "zombie in the dark"
    RULE zombie, 2, 64, 0, 0, 0, "zombie by a torch"
    RULE zombie, 5, 64, 0, 0, 0, "zombie at block light 1"
    RULE zombie, 2, 64, 0, 2, 0, "zombie of a spawner by a torch"
    RULE zombie, 2, 64, 0, 3, 1, "zombie of a trial spawner by a torch"
    RULE cow, 3, 64, 0, 0, 0, "cow at light 8"
    RULE cow, 4, 64, 0, 0, 1, "cow at light 9"
    RULE cow, 2, 64, 0, 0, 1, "cow by a torch"
    RULE cow, 4, 30, 0, 0, 0, "cow on stone"
    RULE cow, 1, 64, 0, 3, 1, "cow of a trial spawner in the dark"
    RULE cow, 1, 64, 0, 2, 0, "cow of a spawner in the dark"
    ; what darkness draws: overworld 32 and 8; the nether and the end only 32
    mov w0, #0
    mov w1, #2
    bl Ldraws
    mov w0, #1
    mov w1, #1
    bl Ldraws
    mov w0, #2
    mov w1, #1
    bl Ldraws
    ADR x9, _stub_lvl
    str wzr, [x9, #LVL_DIM]
    ; peaceful
    str wzr, [x9, #LVL_DIFFICULTY]
    SETUP Lone, 1
    RULE zombie, 1, 64, 0, 0, 0, "no zombie in peaceful"
    RULE slime, 1, 64, 0, 0, 0, "no slime in peaceful"
    RULE cow, 0, 64, 0, 0, 1, "cow in peaceful"
    ADR x9, _stub_lvl
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    ; Guardian.checkGuardianSpawnRules: kelp hides the sky, a bubble column does not. Seed 1 misses 1 in 20.
    PUT 0, 49, 0, water
    PUT 0, 50, 0, water
    PUT 1, 49, 0, water
    PUT 1, 50, 0, water
    PUT 0, 51, 0, water
    PUT 1, 51, 0, water
    PUT 0, 52, 0, kelp
    PUT 1, 52, 0, bubble_column
    mov w19, #53
1:  mov w20, #0
2:  CSTR x0, "minecraft:air"
    bl _stub_state
    mov w3, w0
    mov w0, w20
    mov w1, w19
    mov w2, #0
    bl _stub_put
    add w20, w20, #1
    cmp w20, #2
    b.lo 2b
    add w19, w19, #1
    cmp w19, #63
    b.lo 1b
    LIGHT 0, 63, 0, 0xf0
    LIGHT 1, 63, 0, 0xf0
    SETUP Lone, 1
    SEEDR 1
    RULE guardian, 0, 50, 0, 0, 1, "guardian under kelp"
    SEEDR 1
    RULE guardian, 1, 50, 0, 0, 0, "guardian under a bubble column"
    ; water animals: sea level 63, 13 deep, water below and the water block above
    RULE squid, 0, 50, 0, 0, 1, "squid at the lower edge"
    RULE squid, 0, 51, 0, 0, 0, "squid under kelp"
    PUT 0, 48, 0, water
    RULE squid, 0, 49, 0, 0, 0, "squid too deep"
    ; bats stay under the surface
    RULE bat, 9, 64, 9, 0, 0, "bat on the surface"
    ; polar bears and biome tags are in the model; turtles need sand under sea + 4
    PUT 6, 63, 6, sand
    RULE turtle, 6, 64, 6, 0, 1, "turtle on sand"
    PUT 7, 66, 7, sand
    RULE turtle, 7, 67, 7, 0, 0, "turtle too high"
    PUT 8, 64, 9, lava
    PUT 8, 65, 9, lava
    RULE strider, 8, 64, 9, 0, 1, "strider with air over the lava"
    PUT 8, 66, 9, stone
    RULE strider, 8, 64, 9, 0, 0, "strider under stone"
    PUT 9, 63, 9, nether_wart_block
    RULE zombified_piglin, 9, 64, 9, 0, 0, "zombified piglin on wart"
    RULE zombified_piglin, 0, 64, 0, 0, 1, "zombified piglin elsewhere"
    LIGHT 10, 64, 0, 0x08
    RULE pillager, 10, 64, 0, 0, 1, "pillager at block light 8"
    LIGHT 10, 64, 0, 0x09
    RULE pillager, 10, 64, 0, 0, 0, "pillager at block light 9"
    ; silverfish: no player within 5 blocks of the block's middle
    RULE silverfish, 8, 64, 8, 0, 0, "silverfish next to a player"
    RULE silverfish, 14, 64, 8, 0, 1, "silverfish 6 blocks away"
    RULE silverfish, 8, 64, 8, 2, 1, "silverfish of a spawner next to a player"
    ; surface mobs of the dark need the sky, and look through powder snow for it
    LIGHT 11, 64, 0, 0x00
    SEEDR 3
    RULE husk, 11, 64, 0, 0, 0, "husk without a sky"
    RULE husk, 11, 64, 0, 2, 1, "husk of a spawner without a sky"
    ; slimes: spawner excused, else a slime chunk under 40 one time in ten
    bl Lslimes
    LEAVE

; draws(w0 dimension, w1 wanted): how many ints a dark place takes from the random
Ldraws:
    ENTER 32
    mov w19, w0
    mov w20, w1
    ADR x9, _stub_lvl
    str w19, [x9, #LVL_DIM]
    SETUP Lone, 1
    SEEDR 5
    TYPE w0, zombie
    mov w1, #1
    mov w2, #64
    mov w3, #0
    mov w4, #0
    bl _spawn_rules
    ; the same number of steps of a second random
    mov x0, sp
    mov x1, #5
    bl _lr_seed
1:  cbz w20, 2f
    sub w20, w20, #1
    mov x0, sp
    mov w1, #8
    bl _lr_bound
    b 1b
2:  ldr x9, [sp]
    ADR x10, _stub_lvl+LVL_RNG
    ldr x10, [x10]
    cmp x9, x10
    cset x0, eq
    CHECK "draws of isDarkEnoughToSpawn", x19
    LEAVE

; slimes: over 2000 tries at y 30 a slime chunk says yes about 200 times, another chunk never
Lslimes:
    ENTER
    mov w20, #0                     ; chunks that are slime chunks
    mov w21, #0                     ; wrong ones
    mov w22, #0                     ; yes in slime chunks
    mov x26, #0
    mov w19, #-20                   ; chunk x
1:  mov x0, #1234
    mov w1, w19
    mov w2, #-3
    CKCALL _spawn_slime_chunk
    mov w23, w0
    add w9, w19, #20
    lsl x10, x0, x9
    orr x26, x26, x10
    add w20, w20, w0
    mov w24, #0
    mov w25, #100
2:  TYPE w0, slime
    lsl w1, w19, #4
    mov w2, #20
    mov w3, #-48
    mov w4, #0
    bl _spawn_rules
    add w24, w24, w0
    subs w25, w25, #1
    b.ne 2b
    cbz w23, 3f
    add w22, w22, w24
    mov w24, #0
3:  cmp w24, #0
    cinc w21, w21, ne
    add w19, w19, #1
    cmp w19, #60
    b.lt 1b
    ; chunks -14, -4, 7, 10, 13, 19, 26 of row -3 with seed 1234 (second implementation)
    MOV64 x9, (1<<6)|(1<<16)|(1<<27)|(1<<30)|(1<<33)|(1<<39)|(1<<46)
    mov x10, #0x0fffffffffffffff
    and x10, x26, x10
    cmp x9, x10
    cset x0, eq
    CHECK "slime chunks of seed 1234", x26
    cmp w21, #0
    cset x0, eq
    CHECK "slimes only in slime chunks", x21
    ; one chunk in ten, one try in ten
    cmp w20, #0
    cset x0, ne
    mov w9, #100
    mul w9, w20, w9
    udiv w10, w9, w22
    sub w10, w10, #7
    cmp w10, #7
    cset w11, ls
    and w0, w0, w11
    CHECK "a slime one time in ten", x22
    LEAVE

; ---------------------------------------------------------------- placement
Lt_place:
    ENTER
    bl _stub_clear
    SETUP Lone, 1
    PLACE zombie, 0, 64, 0, 1, "on grass"
    PLACE zombie, 0, 65, 0, 0, "in the air"
    PLACE zombie, 0, 63, 0, 0, "in the ground"
    PUT 1, 65, 0, stone
    PLACE zombie, 1, 64, 0, 0, "no room for the head"
    PUT 2, 63, 0, glass
    PLACE zombie, 2, 64, 0, 0, "on glass"
    PUT 3, 63, 0, glowstone
    PLACE zombie, 3, 64, 0, 0, "on glowstone"
    PUT 4, 63, 0, oak_leaves
    PLACE zombie, 4, 64, 0, 0, "zombie on leaves"
    PLACE ocelot, 4, 64, 0, 1, "ocelot on leaves"
    PUT 5, 63, 0, ice
    PLACE zombie, 5, 64, 0, 0, "zombie on ice"
    PLACE polar_bear, 5, 64, 0, 1, "polar bear on ice"
    PUT 6, 63, 0, magma_block
    PLACE zombie, 6, 64, 0, 0, "zombie on magma"
    PLACE blaze, 6, 64, 0, 1, "blaze on magma"
    PUT 7, 63, 0, oak_slab
    PLACE zombie, 7, 64, 0, 0, "on a lower slab"
    PUT 8, 64, 0, stone_pressure_plate
    PLACE zombie, 8, 64, 0, 0, "on a pressure plate"
    PUT 9, 64, 0, rail
    PLACE zombie, 9, 64, 0, 0, "on a rail"
    PUT 10, 64, 0, torch
    PLACE zombie, 10, 64, 0, 1, "in a torch"
    PUT 11, 64, 0, powder_snow
    PLACE zombie, 11, 64, 0, 0, "zombie in powder snow"
    PLACE stray, 11, 64, 0, 1, "stray in powder snow"
    PUT 12, 64, 0, fire
    PLACE zombie, 12, 64, 0, 0, "zombie in fire"
    PLACE blaze, 12, 64, 0, 1, "blaze in fire"
    PUT 13, 64, 0, water
    PLACE zombie, 13, 64, 0, 0, "zombie in water"
    PLACE cod, 13, 64, 0, 1, "cod in water"
    PUT 13, 65, 0, stone
    PLACE cod, 13, 64, 0, 0, "cod under stone"
    PLACE cod, 0, 64, 0, 0, "cod on land"
    PUT 14, 64, 0, lava
    PLACE strider, 14, 64, 0, 1, "strider in lava"
    PLACE strider, 13, 64, 0, 0, "strider in water"
    LEAVE

; ---------------------------------------------------------------- difficulty
.macro DIFF base, clock, inh, moon, want, special
    mov w0, #\base
    MOV32 w1, \clock
    MOV32 w2, \inh
    MOV32 w9, \moon
    fmov s0, w9
    CKCALL _spawn_difficulty_of
    fmov w19, s0
    CKCALL _spawn_special
    fmov w20, s0
    MOV32 w9, \want
    cmp w19, w9
    MOV32 w9, \special
    ccmp w20, w9, #0, eq
    cset x0, eq
    CHECK "difficulty \base \clock \inh", x19
.endm
.set F0, 0
.set F1, 0x3f800000
Lt_difficulty:
    ENTER
    DIFF 0, 1512000, 3600000, F1, F0, F0
    DIFF 1, 0, 0, F1, 0x3f400000, F0                ; 1 * 0.75
    DIFF 2, 0, 0, F1, 0x3fc00000, F0                ; 2 * 0.75
    DIFF 3, 0, 0, F1, 0x40100000, 0x3e000000        ; 2.25: (2.25 - 2) / 2
    DIFF 3, 1512000, 3600000, F1, 0x40d80000, F1    ; 3 * (0.75 + 0.25 + 1.25) = 6.75
    DIFF 2, 1512000, 3600000, F1, 0x40800000, F1    ; 2 * (0.75 + 0.25 + 1) = 4
    DIFF 1, 1512000, 3600000, F1, 0x3fc00000, F0    ; 1 + (0.75 + 0.25) / 2 = 1.5
    DIFF 2, 792000, 1800000, F0, 0x40200000, 0x3e800000 ; 2 * (0.75 + 0.125 + 0.375) = 2.5
    LEAVE

; ---------------------------------------------------------------- despawning
; gone(w0 type, w1 x, w2 no action time, w3 flags) -> w0 what checkDespawn says, one player at 8, 64, 8
Lgone:
    ENTER
    mov w19, w1
    mov w20, w2
    mov w21, w3
    mov w1, w0
    ADR x0, _stub_lvl
    scvtf d0, w19
    mov w9, #64
    scvtf d1, w9
    fmov d2, #8.0
    bl _ent_spawn
    mov x22, x0
    str w20, [x0, #EN_NOACTION]
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, w21
    str w9, [x0, #EN_FLAGS]
    ADR x1, Lone
    mov w2, #1
    CKCALL _spawn_despawn
    ldr w1, [x22, #EN_NOACTION]
    LEAVE
.macro GONE name, x, noact, flags, want, label
    TYPE w0, \name
    mov w1, #\x
    mov w2, #\noact
    mov w3, #\flags
    bl Lgone
    cmp w0, #\want
    cset x0, eq
    CHECK "\label", #\x
.endm
; what the stand-ins for hostile.s and vehicle.s answer
.zerofill __DATA,__bss,Lkept,8,3
FN _hostile_keeps
    ADR x9, Lkept
    ldr w9, [x9]
    ret
FN _veh_of
    ADR x9, Lkept
    ldr w0, [x9, #4]
    mov x9, #-1                     ; it is free to change these
    mov x10, #-1
    mov x11, #-1
    mov x12, #-1
    ret
.macro KEEPS a, b
    ADR x9, Lkept
    mov w10, #\a
    mov w11, #\b
    stp w10, w11, [x9]
.endm
; Lkept_draw() -> w0 1 when an idle zombie 40 blocks away draws from its random
Lkept_draw:
    ENTER
    TYPE w1, zombie
    ADR x0, _stub_lvl
    mov w9, #48
    scvtf d0, w9
    mov w9, #64
    scvtf d1, w9
    fmov d2, #8.0
    bl _ent_spawn
    mov x19, x0
    mov w9, #601
    str w9, [x0, #EN_NOACTION]
    ldr x20, [x0, #EN_RNG]
    ADR x1, Lone
    mov w2, #1
    bl _spawn_despawn
    ldr x9, [x19, #EN_RNG]
    cmp x9, x20
    cset w0, ne
    LEAVE
Lt_despawn:
    ENTER
    bl _stub_clear
    GONE zombie, 93, 0, 0, 0, "zombie at 85 stays"
    GONE zombie, 136, 0, 0, 0, "zombie at 128 stays"
    GONE zombie, 137, 0, 0, 1, "zombie at 129 goes"
    GONE zombie, -121, 0, 0, 1, "zombie at -129 goes"
    GONE zombie, 137, 0, EF2_PERSIST, 0, "a named zombie stays"
    GONE cod, 78, 0, 0, 1, "cod at 70 goes"
    GONE cod, 72, 0, 0, 0, "cod at 64 stays"
    GONE cod, 78, 0, 65536, 0, "a named cod stays"      ; EF2_NAMED; aquatic.rs named_keeps_it
.ifdef REALPACK                      ; the stub has neither
    GONE axolotl, 300, 5000, 65536, 0, "a named axolotl stays"
    GONE tadpole, 300, 0, 65536, 0, "a named tadpole stays"
    GONE axolotl, 300, 0, 0, 1, "an axolotl without one goes"
.endif
    GONE zombie, 137, 0, 65536, 1, "a name alone does not keep a zombie"
    GONE cow, 300, 5000, 0, 0, "cow stays"
    GONE villager, 300, 5000, 0, 0, "villager stays"
    GONE wither, 300, 5000, 0, 0, "wither stays"
    GONE ender_dragon, 300, 5000, 0, 0, "the ender dragon stays"
    GONE item, 300, 5000, 0, 0, "items are not mobs"
    ; what hostile.s and vehicle.s say about it
    KEEPS 1, 0
    GONE zombie, 137, 0, 0, 0, "one that carries a block stays"
    bl Lkept_draw
    cmp w0, #0
    cset x0, eq
    CHECK "and rolls nothing", #0
    KEEPS 2, 0
    GONE zombie, 137, 0, 0, 0, "one that is being cured stays"
    bl Lkept_draw
    cmp w0, #1
    cset x0, eq
    CHECK "but rolls", #0
    KEEPS 0, 77
    GONE zombie, 137, 0, 0, 0, "one that rides stays"
    KEEPS 0, 0
    GONE zombie, 137, 0, 0, 1, "and goes once it is on foot"
    ; within 32 blocks the idle time starts again
    TYPE w0, zombie
    mov w1, #38
    mov w2, #601
    mov w3, #0
    bl Lgone
    orr w0, w0, w1
    cmp w0, #0
    cset x0, eq
    CHECK "30 blocks away the idle time is 0 again", x1
    TYPE w0, zombie
    mov w1, #48
    mov w2, #601
    mov w3, #0
    bl Lgone
    cmp w1, #601
    cset x0, eq
    CHECK "40 blocks away it is kept", x1
    ; idle for over 600 ticks: one in 800 a tick
    mov w19, #0
    mov w20, #0
1:  bl _stub_clear
    TYPE w0, zombie
    mov w1, #48
    mov w2, #601
    mov w3, #0
    bl Lgone
    add w19, w19, w0
    add w20, w20, #1
    mov w9, #16000
    cmp w20, w9
    b.lo 1b
    sub w9, w19, #8                 ; 20 expected
    cmp w9, #27
    cset x0, ls
    CHECK "an idle zombie goes one time in 800", x19
    mov w19, #0                     ; and not at 600
    mov w20, #0
2:  bl _stub_clear
    TYPE w0, zombie
    mov w1, #48
    mov w2, #600
    mov w3, #0
    bl Lgone
    add w19, w19, w0
    add w20, w20, #1
    cmp w20, #4000
    b.lo 2b
    cmp w19, #0
    cset x0, eq
    CHECK "not before 600 ticks", x19
    bl _stub_clear                  ; peaceful
    ADR x9, _stub_lvl
    str wzr, [x9, #LVL_DIFFICULTY]
    GONE zombie, 8, 0, EF2_PERSIST, 1, "peaceful removes a named zombie too"
    GONE cow, 8, 0, 0, 0, "peaceful keeps a cow"
    ADR x9, _stub_lvl
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    ; all at once
    bl _stub_clear
    TYPE w1, zombie
    mov w0, #5
    mov w2, #400
    bl Lpool
    TYPE w1, zombie
    mov w0, #3
    mov w2, #20
    bl Lpool
    ADR x0, _stub_lvl
    ADR x1, Lone
    mov w2, #1
    CKCALL _spawn_despawn_all
    ADR x9, _stub_nent
    ldr w9, [x9]
    cmp w9, #3
    cset x0, eq
    CHECK "the far ones are removed", x9
    LEAVE

; ---------------------------------------------------------------- monster spawner blocks
; sptick(): one tick of the block in Lbe with the player at Lone
.macro SPTICK pl
    ADR x0, Lbe
    ADR x1, \pl
    mov w2, #1
    CKCALL _spawn_spawner_tick
.endm
Lt_spawner:
    ENTER 32
    bl _stub_clear
    ADR x19, Lbe
    mov w9, #0
    mov w10, #21                    ; in the cave
    stp w9, w10, [x19, #BE_POS]
    str w9, [x19, #BE_POS+8]
    ADR x9, _stub_lvl
    str x9, [x19, #BE_LEVEL]
    TYPE w1, silverfish             ; a spawner's silverfish asks for nothing
    mov w21, w1
    mov x0, x19
    CKCALL _spawn_spawner_init
    SEEDR 11
    SPTICK Lfar
    ldr w9, [x19, #BE_DATA]
    cmp w9, #20
    cset x0, eq
    CHECK "a spawner without a player rests", x9
    mov w20, #0
1:  SPTICK Lcave                     ; 20 ticks of delay
    cbnz w0, 2f
    add w20, w20, #1
    cmp w20, #100
    b.lo 1b
2:  mov w22, w0
    cmp w20, #20
    cset x0, eq
    CHECK "the first pack after 20 ticks", x20
    sub w9, w22, #1
    cmp w9, #3
    cset x0, ls
    CHECK "up to 4 mobs", x22
    ldr w9, [x19, #BE_DATA]
    sub w9, w9, #200
    cmp w9, #600
    cset x0, lo
    CHECK "the next delay is 200 to 799", x9
    ; never more than 6 of a kind around: run on
    mov w20, #20000
    mov w23, #0
3:  SPTICK Lcave
    ADR x9, _stub_nent
    ldr w9, [x9]
    cmp w9, w23
    csel w23, w9, w23, hi
    subs w20, w20, #1
    b.ne 3b
    cmp w23, #6
    cset x0, eq
    CHECK "6 of a kind at most", x23
    ; every one within 4 blocks and one of the three heights
    ADR x20, _stub_ents
    mov w22, #0
    mov w23, #6
4:  ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    fmov d3, #0.5
    fsub d0, d0, d3
    fsub d2, d2, d3
    fabs d0, d0
    fabs d2, d2
    fmov d3, #4.0
    fcmp d0, d3
    cinc w22, w22, pl
    fcmp d2, d3
    cinc w22, w22, pl
    fcvtms w9, d1
    sub w9, w9, #20
    cmp w9, #2
    cinc w22, w22, hi
    add x20, x20, #EN_SIZE
    subs w23, w23, #1
    b.ne 4b
    cmp w22, #0
    cset x0, eq
    CHECK "in the spawner's range", x22
    ; its NBT: saved and loaded again
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov w9, #333
    str w9, [x19, #BE_DATA]
    mov x0, x19
    mov x1, sp
    CKCALL _spawn_spawner_save
    mov x0, sp
    bl _nbtw_end
    ADR x20, Lorder                 ; room for an NV
    mov x0, x20
    ldr x1, [sp]
    ldr w2, [sp, #8]
    bl _nbtr_root
    mov x0, x19
    mov w1, #-1
    bl _spawn_spawner_init
    mov x0, x19
    mov x1, x20
    CKCALL _spawn_spawner_load
    ldr w9, [x19, #BE_DATA]
    ldr w10, [x19, #BE_DATA+28]
    ldr w11, [x19, #BE_DATA+24]
    add w12, w21, #1
    cmp w9, #333
    ccmp w10, w12, #0, eq
    ccmp w11, #4, #0, eq
    cset x0, eq
    CHECK "a spawner's NBT comes back", x9
    LEAVE

; ---------------------------------------------------------------- phantoms
Lt_phantoms:
    ENTER
    bl _stub_clear
    bl _spawn_reset
    ADR x19, _spawn_env
    mov w9, #11
    str w9, [x19]                   ; night
    mov w20, #0
    mov w9, #0
    ADR x10, _spawn_limits
    stp xzr, xzr, [x10]             ; nothing else
    str xzr, [x10, #16]
    str wzr, [x10, #24]
    ADR x9, _stub_lvl
    mov w10, #3
    str w10, [x9, #LVL_DIFFICULTY]
    SEEDR 99
1:  ADR x0, _stub_lvl
    ADR x1, Lone
    mov w2, #1
    CKCALL _spawn_tick
    add w20, w20, #1
    mov w9, #24000
    cmp w20, w9
    b.lo 1b
    ADR x9, _stub_nent
    ldr w9, [x9]
    cmp w9, #0
    cset x0, eq
    CHECK "a rested player draws no phantoms", x9
    ADR x9, Lrest
    str x9, [x19, #40]
    mov w20, #0
2:  ADR x0, _stub_lvl
    ADR x1, Lone
    mov w2, #1
    bl _spawn_tick
    add w20, w20, #1
    mov w9, #24000
    cmp w20, w9
    b.lo 2b
    ADR x9, _stub_nent
    ldr w21, [x9]
    cmp w21, #4
    cset x0, hi
    CHECK "a tired one does", x21
    TYPE w22, phantom
    ADR x23, _stub_ents
    mov w24, #0
3:  ldr w9, [x23, #EN_TYPE]
    cmp w9, w22
    cinc w24, w24, ne
    ldp d0, d1, [x23, #EN_POS]
    fcvtms w9, d1
    sub w9, w9, #84                 ; 20 to 34 above the player
    cmp w9, #14
    cinc w24, w24, hi
    fcvtms w9, d0
    add w9, w9, #2                  ; -10 to 10 around it
    cmp w9, #20
    cinc w24, w24, hi
    add x23, x23, #EN_SIZE
    subs w21, w21, #1
    b.ne 3b
    cmp w24, #0
    cset x0, eq
    CHECK "over the player's head", x24
    str xzr, [x19, #40]
    str wzr, [x19]
    ADR x10, _spawn_limits
    mov w9, #70
    mov w11, #10
    stp w9, w11, [x10]
    mov w9, #15
    mov w11, #5
    stp w9, w11, [x10, #8]
    stp w11, w11, [x10, #16]
    mov w9, #20
    str w9, [x10, #24]
    ADR x9, _stub_lvl
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    LEAVE

.ifndef REALPACK
; The three below compare with a second implementation of the same algorithm, written in Python from the
; Rust source and run on the stub's level. It is not Horizon's output: docs/oracle/spawn.md asks for that.
.macro WANT v, label
    MOV64 x9, \v
    ldr x10, [sp, #0]
    cmp x9, x10
    cset x0, eq
    CHECK "\label", x10
.endm
; hash(x0 state*, x1 word): FNV-1a over words
Lhashw:
    ldr x9, [x0]
    eor x9, x9, x1
    MOV64 x10, 0x100000001b3
    mul x9, x9, x10
    str x9, [x0]
    ret
.macro HASHINIT
    MOV64 x9, 0xcbf29ce484222325
    str x9, [sp]
.endm
.data
.p2align 3
Lo1: .double 8, 64, 8
Lo2: .double 24, 64, 8
Lo3: .double 24, 64, 8, -300.5, 70, 55
Lo4: .double 24, 64, 8, -280.5, 70, 40
Lo5: .double -280.5, 70, 40
Lo6: .double 0, 64, 0
Lo7: .double 0, 30, 0
Los: .quad Lo1, 1, Lo2, 1, Lo3, 2, Lo4, 2, Lo5, 1, Lo6, 1, Lo7, 1, 0
Lm2: .double -40.5, 64, 100.25
Lm3: .double 200, 21, -300, 120.5, 64, -300
Lms: .quad Lo1, 1, Lm2, 1, Lm3, 2
Lhashp: .quad 0
.text
; the counter's chunks after players join, walk and leave
Lt_order:
    ENTER 16
    bl _spawn_reset
    HASHINIT
    ADR x19, Los
1:  ldp x1, x2, [x19], #16
    cbz x1, 3f
    ADR x0, _stub_lvl
    bl _spawn_setup
    bl _spawn_track
    ADR x20, Lorder
    mov x0, x20
    mov w1, #2048
    CKCALL _spawn_chunks
    mov w21, w0
2:  cbz w21, 1b
    sub w21, w21, #1
    ldr x1, [x20], #8
    mov x0, sp
    bl Lhashw
    b 2b
3:  WANT 0x1903fe4bab40e611, "chunk order"
    LEAVE
; hashes every mob made
Lonhash:
    ENTER
    mov x19, x0
    ADR x20, Lhashp
    ldr x20, [x20]
    mov x0, x20
    ldr w1, [x19, #EN_TYPE]
    bl Lhashw
    mov x0, x20
    ldr x1, [x19, #EN_POS]
    bl Lhashw
    mov x0, x20
    ldr x1, [x19, #EN_POS+8]
    bl Lhashw
    mov x0, x20
    ldr x1, [x19, #EN_POS+16]
    bl Lhashw
    mov x0, x20
    ldr w1, [x19, #EN_YAW]
    bl Lhashw
    LEAVE
; 600 ticks at night with seed 777: where every mob appears, in order
Lt_model:
    ENTER 16
    bl _stub_clear
    bl _spawn_reset
    HASHINIT
    ADR x9, Lhashp
    mov x10, sp
    str x10, [x9]
    ADR x9, _stub_onspawn
    ADR x10, Lonhash
    str x10, [x9]
    ADR x9, _spawn_env
    mov w10, #11
    str w10, [x9]
    mov w10, #3                     ; without phantoms
    str w10, [x9, #16]
    ADR x9, _stub_lvl
    str xzr, [x9, #LVL_TIME]
    SEEDR 777
    mov w19, #0
1:  mov w9, #200
    udiv w9, w19, w9
    ADR x10, Lms
    add x10, x10, w9, uxtw #4
    ldp x20, x21, [x10]
    ADR x0, _stub_lvl
    mov x1, x20
    mov w2, w21
    bl _spawn_despawn_all
    ADR x0, _stub_lvl
    add w19, w19, #1
    str x19, [x0, #LVL_TIME]
    mov x1, x20
    mov w2, w21
    bl _spawn_tick
    cmp w19, #600
    b.lo 1b
    WANT 0x9821a9143ca2d189, "600 ticks of seed 777"
    ADR x9, _stub_nent
    ldr w9, [x9]
    cmp w9, #102
    cset x0, eq
    CHECK "as many alive", x9
    ADR x9, _spawn_env
    str wzr, [x9]
    mov w10, #7
    str w10, [x9, #16]
    LEAVE
; the animals of 64 new chunks
Lt_animals:
    ENTER 16
    bl _stub_clear
    HASHINIT
    mov w19, #-4
1:  mov w20, #-4
2:  ADR x0, _stub_lvl
    mov w1, w19
    mov w2, w20
    CKCALL _spawn_chunk_animals
    add w20, w20, #1
    cmp w20, #4
    b.lt 2b
    add w19, w19, #1
    cmp w19, #4
    b.lt 1b
    WANT 0xd79fe1c752c58518, "animals of 64 chunks"
    ADR x9, _stub_nent
    ldr w9, [x9]
    cmp w9, #213
    cset x0, eq
    CHECK "213 animals", x9
    LEAVE
.endif

; ---------------------------------------------------------------- the bytes a pack shares, and who finalizes
.data
.p2align 3
Lg_packs: .long 0                   ; packs seen
Lg_bad: .long 0                     ; a pack that did not start with 32 zero bytes, or changed its type
Lg_most: .long 0                    ; most members
Lg_null: .long 0                    ; calls without a group
.text
; ongroup(EN*, LVL*, w2 reason, x3 group): the first member finds 32 zeroes and leaves its type; the others
; find what the member before left
Longroup:
    ADR x9, Lg_packs
    cbnz x3, 1f
    ldr w10, [x9, #12]
    add w10, w10, #1
    str w10, [x9, #12]
    ret
1:  ldr w11, [x0, #EN_TYPE]
    add w11, w11, #1
    ldp w12, w13, [x3]
    cbnz w12, 2f
    ldp x14, x15, [x3]
    orr x14, x14, x15
    ldp x15, x16, [x3, #16]
    orr x14, x14, x15
    orr x14, x14, x16
    cbnz x14, 3f
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov x14, #-1
    str x14, [x3, #8]
    stp x14, x14, [x3, #16]
    b 4f
2:  cmp w12, w11
    b.ne 3f
    ldr x14, [x3, #24]
    cmn x14, #1
    b.eq 4f
3:  ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
4:  add w13, w13, #1
    stp w11, w13, [x3]
    ldr w10, [x9, #8]
    cmp w13, w10
    csel w10, w13, w10, hi
    str w10, [x9, #8]
    ret
Lt_shared:
    ENTER 16
    ADR x19, Lg_packs
    ADR x20, _stub_onspawn
    ADR x9, Longroup
    str x9, [x20]
    bl _stub_clear
    bl _spawn_reset
    ADR x21, _spawn_env
    mov w9, #11
    str w9, [x21]                   ; night
    SEEDR 77
    mov w22, #4000
1:  ADR x0, _stub_lvl
    ADR x1, Lone
    mov w2, #1
    CKCALL _spawn_tick
    ldr w9, [x19, #8]
    cbz w9, 2f
    bl _stub_clear                  ; room for the next pack
2:  subs w22, w22, #1
    b.ne 1b
    str wzr, [x21]
    ldp w9, w10, [x19]
    cmp w9, #50
    ccmp w10, #0, #0, hi
    cset x0, eq
    CHECK "a pack starts with 32 zero bytes and shares them", x10
    ldp w9, w10, [x19, #8]
    sub w11, w9, #2
.ifdef REALPACK
    cmp w11, #6                     ; the largest maxCount of the plains is 8, the bats' (worldgen/biome/plains)
.else
    cmp w11, #2                     ; that of the stub's biome is 4
.endif
    ccmp w10, #0, #0, ls
    cset x0, eq
    CHECK "over 1 member, never more than the biome says, all with a group", x9
    ; animals of new chunks
    stp xzr, xzr, [x19]
    mov w22, #-6
3:  ADR x0, _stub_lvl
    mov w1, w22
    mov w2, #3
    CKCALL _spawn_chunk_animals
    add w22, w22, #1
    cmp w22, #60
    b.lt 3b
    ldp w9, w10, [x19]
    ldp w11, w12, [x19, #8]
    cmp w9, #3
    ccmp w10, #0, #0, hi
    ccmp w12, #0, #0, eq
    ccmp w11, #1, #4, eq
    cset x0, hi
    CHECK "herds of new chunks share theirs", x9
    ; a spawner block's mobs are on their own
    stp xzr, xzr, [x19]
    bl _stub_clear
    ADR x22, Lbe
    mov w10, #21
    stp wzr, w10, [x22, #BE_POS]
    str wzr, [x22, #BE_POS+8]
    ADR x9, _stub_lvl
    str x9, [x22, #BE_LEVEL]
    TYPE w1, silverfish
    mov x0, x22
    bl _spawn_spawner_init
    mov w23, #100
4:  SPTICK Lcave
    subs w23, w23, #1
    b.ne 4b
    ldr w9, [x19]
    ldr w10, [x19, #12]
    cmp w10, #0
    ccmp w9, #0, #0, ne
    cset x0, eq
    CHECK "a spawner's mobs have no group", x10
    str xzr, [x20]
    ; the dispatcher
    ADR x20, _stub_ents
    ldr w22, [x20, #EN_TYPE]
    ADR x21, _stub_final
    str xzr, [x21]
    mov x0, x20
    ADR x1, _stub_lvl
    mov w2, #3
    mov x3, sp
    CKCALL _spawn_finalize_any
    ldp w9, w10, [x21]
    cmp w9, #1
    ccmp w10, #3, #0, eq
    cset x0, eq
    CHECK "a monster goes to hostile.s", x9
    ADR x9, _stub_passive
    str w22, [x9]
    mov x0, x20
    ADR x1, _stub_lvl
    mov w2, #5
    mov x3, sp
    CKCALL _spawn_finalize_any
    ADR x9, _stub_passive
    mov w10, #-1
    str w10, [x9]
    ldp w9, w10, [x21]
    ldr x11, [x21, #8]
    mov x12, sp
    cmp w9, #2
    ccmp w10, #5, #0, eq
    ccmp x11, x12, #0, eq
    cset x0, eq
    CHECK "an animal goes to passive.s with its group", x9
    LEAVE

; ---------------------------------------------------------------- shulkers and boats are solid
; full(w1 type) -> x0 the random after 400 ticks of a spawner whose range is full of that type, w1 mobs made.
; Any of them keeps a mob away. Solid ones do so in the first check (spawner.rs no_spawner_collision), before
; the draws for the mob, so the random tells which check it was.
Lfull:
    ENTER
    mov w19, w1
    bl _stub_clear
    mov w20, #-5
1:  mov w21, #-5
2:  mov w22, #20
3:  ADR x0, _stub_lvl
    mov w1, w19
    scvtf d0, w20
    fmov d3, #0.5
    fadd d0, d0, d3
    scvtf d1, w22
    scvtf d2, w21
    fadd d2, d2, d3
    bl _ent_spawn
    add w22, w22, #1
    cmp w22, #24
    b.lt 3b
    add w21, w21, #1
    cmp w21, #5
    b.le 2b
    add w20, w20, #1
    cmp w20, #5
    b.le 1b
    ADR x9, _stub_nent
    ldr w23, [x9]
    TYPE w1, silverfish
    ADR x0, Lbe
    bl _spawn_spawner_init
    SEEDR 5
    mov w24, #400
4:  SPTICK Lcave
    subs w24, w24, #1
    b.ne 4b
    ADR x9, _stub_nent
    ldr w1, [x9]
    sub w1, w1, w23
    ADR x9, _stub_lvl+LVL_RNG
    ldr x0, [x9]
    LEAVE
Lt_solid:
    ENTER
    TYPE w19, shulker
    TYPE w20, oak_boat
    TYPE w21, cow
    orr w9, w19, w20
    orr w9, w9, w21
    tbz w9, #31, 1f
    CSTR x0, "SKIP: solid entities need the game's names (REALPACK)"
    bl _puts
    LEAVE
1:  mov w1, w19
    bl Lfull
    mov x22, x0
    mov w25, w1
    mov w1, w20
    bl Lfull
    mov x23, x0
    add w25, w25, w1
    mov w1, w21
    bl Lfull
    mov x24, x0
    add w25, w25, w1
    cmp w25, #0
    cset x0, eq
    CHECK "no mob where something stands", x25
    cmp x22, x23
    cset x0, eq
    CHECK "a boat stops a spawner's mob as a shulker does", #0
    cmp x22, x24
    cset x0, ne
    CHECK "a cow does so only later", #0
    ; natural spawning: a shulker keeps the position from being tested at all, a cow is met after that
    mov w1, w19
    bl Lnatural
    mov w22, w0
    mov w23, w1
    mov w1, w21
    bl Lnatural
    cmp w22, #0
    ccmp w23, #0, #0, eq
    ccmp w1, #0, #0, eq
    ccmp w0, #0, #4, eq
    cset x0, hi
    CHECK "a shulker stops natural spawning before the cow does", x22
    ; animals of a new chunk: a shulker is solid there too, other mobs are not looked at
    ; (spawn_selection.rs spawn_mobs_for_chunk_generation)
    mov w1, w19
    bl Lherds
    cmp w1, #0
    cset x0, eq
    CHECK "a shulker stops the animals of a new chunk", x1
    mov w1, w21
    bl Lherds
    mov x22, x0
    mov w23, w1
    mov w1, #-1
    bl Lherds
    cmp w1, #20
    ccmp w1, w23, #0, hi
    ccmp x0, x22, #0, eq
    cset x0, eq
    CHECK "and a cow does not", x23
    bl _stub_clear
    LEAVE
; carpet(w1 type or -1, w2 y): chunk (0, 0) full of that type, one a block
Lcarpet:
    ENTER
    mov w19, w1
    mov w20, w2
    bl _stub_clear
    tbnz w19, #31, 2f
    mov w21, #0
1:  ADR x0, _stub_lvl
    mov w1, w19
    and w9, w21, #15
    lsr w10, w21, #4
    fmov d3, #0.5
    scvtf d0, w9
    fadd d0, d0, d3
    scvtf d1, w20
    scvtf d2, w10
    fadd d2, d2, d3
    bl _ent_spawn
    add w21, w21, #1
    cmp w21, #256
    b.lo 1b
2:  LEAVE
.data
.p2align 2
Lseen: .long 0, 0                   ; positions tested inside the chunk, mobs made inside it
.text
Lseen_trace:
    ADR x9, Lseen
    cmp w0, #5
    b.eq 1f
    cmp w0, #4
    b.ne 2f
    orr w10, w2, w4
    cmp w10, #15
    b.hi 2f
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
1:  fcvtms w10, d0
    fcvtms w11, d2
    orr w10, w10, w11
    cmp w10, #15
    b.hi 2f
    ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
2:  ret
; natural(w1 type) -> w0 positions tested, w1 mobs made in 300 passes from the middle of the full chunk's cave
Lnatural:
    ENTER
    mov w2, #20
    bl Lcarpet
    ADR x9, _spawn_trace_fn
    ADR x10, Lseen_trace
    str x10, [x9]
    ADR x9, Lseen
    str xzr, [x9]
    SETUP Lone, 1
    mov w19, #300
1:  ADR x0, _stub_lvl+LVL_RNG
    sxtw x1, w19
    bl _lr_seed
    mov w0, #0
    mov w1, #8
    mov w2, #20
    mov w3, #8
    CKCALL _spawn_at
    subs w19, w19, #1
    b.ne 1b
    ADR x9, _spawn_trace_fn
    str xzr, [x9]
    ADR x9, Lseen
    ldp w0, w1, [x9]
    LEAVE
; herds(w1 type or -1) -> x0 the randoms after 100 new chunks (0, 0) full of it, w1 animals made
Lherds:
    ENTER 32
    mov w2, #64
    bl Lcarpet
    ADR x9, _spawn_trace_fn
    ADR x10, Lseen_trace
    str x10, [x9]
    ADR x9, Lseen
    str xzr, [x9]
    SETUP Lone, 1
    mov w9, #1
    str w9, [x0, #20]               ; C_REASON: chunk generation
    stp wzr, wzr, [x0, #36]         ; C_DARKEN, C_THUNDER: day, as _spawn_chunk_animals sets it
    mov x20, #0
    mov w19, #100
1:  mov x0, sp
    MOV64 x9, 0x9e3779b97f4a7c15    ; small seeds all begin with a float near 0.73, above every probability
    mul x1, x19, x9
    bl _lr_seed
    mov w0, #0
    mov w1, #0
    mov x2, sp
    CKCALL _spawn_animals
    ldr x9, [sp]
    eor x20, x9, x20, ror #7
    subs w19, w19, #1
    b.ne 1b
    ADR x9, _spawn_ctx
    str wzr, [x9, #20]
    ADR x9, _spawn_trace_fn
    str xzr, [x9]
    mov x0, x20
    ADR x9, Lseen
    ldr w1, [x9, #4]
    LEAVE

; ---------------------------------------------------------------- 200,000 ticks
; onspawn(EN*, LVL*, w2 reason): checks where a mob appeared
Lonspawn:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ADR x9, Lpl
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmadd d3, d4, d4, d3
    fmadd d3, d5, d5, d3
    mov x10, #0x4082000000000000    ; 576
    fmov d4, x10
    ADR x9, Lbad_near
    fcmp d3, d4
    b.gt 1f
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
1:  ; the feet stand on grass at 64 or on the cave's floor at 20, never in a block
    fcvtms w10, d1
    cmp w10, #64
    ccmp w10, #20, #4, ne
    b.eq 2f
    ADR x9, Lbad_in
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
2:  ret
Lidle:
    ldr w9, [x0, #EN_NOACTION]
    add w9, w9, #1
    str w9, [x0, #EN_NOACTION]
    ret
.ifdef SCAN
.set SOAK, 20000                    ; enough to time the scan; the full count runs without it
.else
.set SOAK, 200000
.endif
Lt_soak:
    ENTER 16
    bl _stub_clear
    bl _spawn_reset
    ADR x9, _stub_onspawn
    ADR x10, Lonspawn
    str x10, [x9]
    ADR x9, _spawn_env
    mov w10, #11
    str w10, [x9]                   ; night
    SEEDR 2026
    ADR x9, _spawn_total
    str xzr, [x9]
    mov w19, #0                     ; tick
    mov w20, #0                     ; most mobs at once
    mov w21, #0                     ; ticks at the cap
    mov x23, #0                     ; ns while at the cap
    mov w24, #0
    mov x25, #0                     ; ns below it
    mov w26, #0
Lsk_tick:
    ; the player stands for 2000 ticks, then goes 37.3 blocks west and south, through 0 and over chunk
    ; borders. The mobs of the last place are dropped, so the bound of the cap is exact.
    mov w9, #2000
    udiv w10, w19, w9
    msub w9, w10, w9, w19
    str w10, [sp]
    cbnz w9, 1f
    bl _stub_clear
1:  ldr w10, [sp]
    ADR x9, Lpl
    scvtf d0, w10
    MOV64 x10, 0x4042a66666666666   ; 37.3
    fmov d1, x10
    fmul d0, d0, d1
    mov w10, #1800
    scvtf d2, w10
    fsub d3, d2, d0
    mov w10, #64
    scvtf d4, w10
    stp d3, d4, [x9]
    fsub d3, d0, d2
    str d3, [x9, #16]
    ; what the mobs' AI does: count idle ticks, so that some leave and others come
    ADR x0, _stub_lvl
    adr x1, Lidle
    bl _ent_each
    ADR x0, _stub_lvl
    ADR x1, Lpl
    mov w2, #1
    bl _spawn_despawn_all
    ADR x9, _stub_lvl
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    ADR x9, _stub_nent
    ldr w22, [x9]
    bl _rt_time_ns
    mov x27, x0
    ADR x0, _stub_lvl
    ADR x1, Lpl
    mov w2, #1
    bl _spawn_tick
    bl _rt_time_ns
    sub x27, x0, x27
    cmp w22, #70
    b.lo 1f
    add x23, x23, x27
    add w24, w24, #1
    b 2f
1:  add x25, x25, x27
    add w26, w26, #1
2:  ; the monsters near the player, as the local cap counts them. The level's own count can be higher:
    ; it is asked once a tick, and includes mobs whose chunk is past the player's 128 blocks.
    ADR x9, _spawn_ctx
    ldr w10, [x9, #C_PCOUNTS]
    cmp w10, w20
    csel w20, w10, w20, hi
    cmp w10, #70
    cinc w21, w21, hs
    add w19, w19, #1
    MOV32 w9, SOAK
    cmp w19, w9
    b.lo Lsk_tick
    ADR x9, Lbad_near
    ldr w9, [x9]
    cmp w9, #0
    cset x0, eq
    CHECK "every tick: none within 24 blocks", x9
    ADR x9, Lbad_in
    ldr w9, [x9]
    cmp w9, #0
    cset x0, eq
    CHECK "every tick: none in a block or in the air", x9
    ; the cap is asked before a pack, so a pack of 4 can pass 69
    cmp w20, #73
    cset x0, ls
    CHECK "never over the cap by more than a pack", x20
    MOV32 w9, SOAK/2
    cmp w21, w9
    cset x0, hi
    CHECK "at the cap most of the time", x21
    ADR x9, _spawn_total
    ldr x28, [x9]
    cmp x28, #1000
    cset x0, hi
    CHECK "the mobs are new ones", x28
    cmp w24, #0
    csinc w24, w24, wzr, ne
    cmp w26, #0
    csinc w26, w26, wzr, ne
    udiv x23, x23, x24
    udiv x25, x25, x26
    sub sp, sp, #48
    stp x28, x20, [sp]
    stp x21, x23, [sp, #16]
    str x25, [sp, #32]
    CSTR x0, "  %llu mobs, %u at most, %u ticks at the cap; %llu ns a tick at the cap, %llu ns below\n"
    bl _printf
    LEAVE

.include "../../test/spawn_rec.inc"
