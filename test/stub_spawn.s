; Stand-ins for what spawn.s and entsave.s call: the level, the entities, the finalizer and (unless
; REALPACK is defined) the game data. Every table here is invented test data, not the game's.
;
; The level: bedrock at the bottom, stone, a dark cave at y 20..23, grass at y 63, air above. Every chunk
; within _stub_radius of chunk (_stub_cx, _stub_cz) is loaded. _stub_put and _stub_light change single blocks.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set MAXENT, 4096
.set MAXPUT, 256

.data
.p2align 3
.globl _stub_lvl, _stub_radius, _stub_cx, _stub_cz, _stub_onspawn, _stub_nent, _stub_day, _stub_events
.globl _stub_ents, _stub_put_n, _stub_light_n
_stub_lvl:                          ; LVL
    .long -64, 384, 0, 1
    .long 1, 2
    .quad 0, 0
    .long 0, 0
    .quad 1234, 0
    .quad 0x5DEECE66D^42, 0, 0, 0
    .quad 0, 0
    .space LVL_SIZE-112
_stub_radius: .long 1000000
_stub_cx: .long 0
_stub_cz: .long 0
_stub_nent: .long 0                 ; living entities
_stub_day: .long 0                  ; (unused by the stub)
_stub_events: .long 0               ; level events seen
_stub_put_n: .long 0
_stub_light_n: .long 0
.p2align 3
.globl _stub_world
_stub_world: .quad 0                ; another world: {_lvl_get, _lvl_light, _lvl_loaded, _lvl_height}, all four
_stub_onspawn: .quad 0              ; (EN*, LVL*, w2 reason, x3 group), called by the finalizers
.globl _stub_passive, _stub_final
_stub_passive: .long -1, 0
_stub_final: .long 0, 0             ; the last call: 1 hostile, 2 passive; reason; then the group
    .quad 0
Lids: .long 0, 0, 0, 0              ; states of bedrock, stone, grass_block, air
Lhi: .long 0                        ; records ever used
Lnextid: .long 1
.zerofill __DATA,__bss,_stub_ents,MAXENT*EN_SIZE,4
.zerofill __DATA,__bss,Lputs,MAXPUT*16,4
.zerofill __DATA,__bss,Llights,MAXPUT*16,4

; _stub_init(void): the ids of the terrain
FN _stub_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, Lids
    CSTR x0, "minecraft:bedrock"
    bl _stub_state
    str w0, [x19]
    CSTR x0, "minecraft:stone"
    bl _stub_state
    str w0, [x19, #4]
    CSTR x0, "minecraft:grass_block"
    bl _stub_state
    str w0, [x19, #8]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _stub_state(cstr block) -> w0 its default state
FN _stub_state
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _blk_find
    str w0, [sp, #16]
    mov w0, #SEC_BLOCKS
    add x1, sp, #24
    bl _pack_sec
    ldr w9, [sp, #16]
    add x9, x0, x9, lsl #6
    ldr w0, [x9, #BK_DEFAULT]
    ldp x29, x30, [sp], #32
    ret
; _stub_put(w0 x, w1 y, w2 z, w3 state), _stub_light(w0 x, w1 y, w2 z, w3 sky<<4|block)
FN _stub_put
    ADR x9, _stub_put_n
    ADR x10, Lputs
    b 1f
FN _stub_light
    ADR x9, _stub_light_n
    ADR x10, Llights
1:  ldr w11, [x9]
    add w12, w11, #1
    str w12, [x9]
    add x10, x10, x11, lsl #4
    stp w0, w1, [x10]
    stp w2, w3, [x10, #8]
    ret
; _stub_clear(void): the plain level again, without entities
FN _stub_clear
    ADR x9, _stub_put_n
    str wzr, [x9]
    ADR x9, _stub_light_n
    str wzr, [x9]
    ADR x9, _stub_nent
    str wzr, [x9]
    ADR x9, Lhi
    str wzr, [x9]
    ret

; WORLD off: goes to the other world's function when one is set
.macro WORLD off
    ADR x9, _stub_world
    ldr x9, [x9]
    cbz x9, 1902f
    ldr x9, [x9, #\off]
    br x9
1902:
.endm
; find(x9 table, w10 count, w1 x, w2 y, w3 z) -> w11 value, or -1. The last one put wins.
Lfind:
    mov w11, #-1
1:  cbz w10, 2f
    sub w10, w10, #1
    add x12, x9, x10, lsl #4
    ldp w13, w14, [x12]
    cmp w13, w1
    b.ne 1b
    cmp w14, w2
    b.ne 1b
    ldp w13, w14, [x12, #8]
    cmp w13, w3
    b.ne 1b
    mov w11, w14
2:  ret
FN _lvl_get
    WORLD 0
    ADR x10, _stub_put_n
    ldr w10, [x10]
    cbz w10, 1f
    stp x29, x30, [sp, #-16]!
    ADR x9, Lputs
    bl Lfind
    ldp x29, x30, [sp], #16
    tbnz w11, #31, 1f
    mov w0, w11
    ret
1:  ADR x9, Lids
    mov w0, #0                      ; air is state 0
    cmp w2, #64
    b.ge 3f
    cmn w2, #64
    b.lt 3f
    b.eq 2f
    cmp w2, #63
    b.eq 4f
    sub w10, w2, #20
    cmp w10, #4
    b.lo 3f
    ldr w0, [x9, #4]
    ret
2:  ldr w0, [x9]
3:  ret
4:  ldr w0, [x9, #8]
    ret
FN _lvl_light
    WORLD 8
    ADR x10, _stub_light_n
    ldr w10, [x10]
    cbz w10, 1f
    stp x29, x30, [sp, #-16]!
    ADR x9, Llights
    bl Lfind
    ldp x29, x30, [sp], #16
    tbnz w11, #31, 1f
    mov w0, w11
    ret
1:  cmp w2, #64
    mov w9, #0xf0
    csel w0, w9, wzr, ge
    ret
FN _lvl_loaded
    WORLD 16
    asr w1, w1, #4
    asr w2, w2, #4
    ADR x9, _stub_radius
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    sub w1, w1, w11
    sub w2, w2, w12
    cmp w1, #0
    cneg w1, w1, lt
    cmp w2, #0
    cneg w2, w2, lt
    cmp w1, w10
    ccmp w2, w10, #0, le
    cset w0, le
    ret
; _lvl_height(LVL*, x, z): the plain ground, or the highest block put there that is not air
FN _lvl_height
    WORLD 24
    ADR x9, _stub_put_n
    ldr w10, [x9]
    ADR x9, Lputs
    mov w0, #64
1:  cbz w10, 2f
    sub w10, w10, #1
    add x12, x9, x10, lsl #4
    ldp w13, w14, [x12]
    cmp w13, w1
    b.ne 1b
    ldp w13, w15, [x12, #8]
    cmp w13, w2
    b.ne 1b
    cbz w15, 1b
    add w14, w14, #1
    cmp w14, w0
    csel w0, w14, w0, gt
    b 1b
2:  ret
; _stub_surface(LVL*, x, z): the same as a fast _spawn_surface_fn
FN _stub_surface
    b _lvl_height
FN _lvl_event
    ADR x9, _stub_events
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _lvl_chunk                       ; no chunks here: spawn.s then asks _lvl_get block by block
    mov x0, #0
    ret
FN _world_get_chunk                 ; _stub_chunk, 0 by default
    ADR x9, _stub_chunk
    ldr x0, [x9]
    ret
.globl _stub_chunk
.zerofill __DATA,__bss,_stub_chunk,8,3

; ---------------------------------------------------------------- entities
FN _ent_spawn
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp d0, d1, [sp, #32]
    str d2, [sp, #48]
    mov w20, w1
    ADR x19, _stub_ents
    ADR x9, Lhi
    ldr w10, [x9]
    mov w11, #0
    mov w12, #EN_SIZE
1:  cmp w11, w10
    b.hs 2f
    ldr w13, [x19, #EN_FLAGS]
    tst w13, #EF2_REMOVED
    b.ne 3f
    add x19, x19, x12
    add w11, w11, #1
    b 1b
2:  mov w13, #MAXENT
    cmp w11, w13
    b.hs 8f
    add w10, w10, #1
    str w10, [x9]
3:  stp x0, x11, [sp, #-16]!
    mov x0, x19
    mov w1, #0
    mov w2, #EN_SIZE
    bl _memset
    ldp x0, x11, [sp], #16
    str x0, [x19, #EN_LEVEL]
    str w20, [x19, #EN_TYPE]
    ADR x9, Lnextid
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    str w10, [x19, #EN_ID]
    str x10, [x19, #EN_UUID]
    mov x11, #7
    str x11, [x19, #EN_UUID+8]
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    mov w9, #-1
    str w9, [x19, #EN_OWNER]
    ldp d0, d1, [sp, #32]
    ldr d2, [sp, #48]
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    mov w0, #SEC_ENTTYPES
    add x1, sp, #56
    bl _pack_sec
    add x9, x0, x20, lsl #6
    ldp s0, s1, [x9, #ET_WIDTH]
    stp s0, s1, [x19, #EN_WIDTH]
    ldr w1, [x19, #EN_ID]
    add x0, x19, #EN_RNG
    bl _lr_seed
    ADR x9, _stub_nent
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov x0, x19
    b 9f
8:  mov x0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret
FN _ent_remove
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #EF2_REMOVED
    tst w9, w10
    b.ne 1f
    str w10, [x0, #EN_FLAGS]
    ADR x9, _stub_nent
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
1:  ret
FN _ent_each
    ENTER
    mov x21, x1
    mov x22, x2
    ADR x19, _stub_ents
    ADR x9, Lhi
    ldr w20, [x9]
    mov x28, #0                     ; a callee must not count on our caller's registers
    mov x27, #0
1:  cbz w20, 9f
    sub w20, w20, #1
    ldr w9, [x19, #EN_FLAGS]
    mov x0, x19
    add x19, x19, #EN_SIZE
    tst w9, #EF2_REMOVED
    b.ne 1b
    mov x1, x22
    blr x21
    b 1b
9:  LEAVE
FN _ent_by_id
    ADR x9, _stub_ents
    ADR x10, Lhi
    ldr w10, [x10]
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr w11, [x9, #EN_FLAGS]
    tst w11, #EF2_REMOVED
    b.ne 3f
    ldr w11, [x9]
    cmp w11, w0
    b.eq 4f
3:  add x9, x9, #EN_SIZE
    b 1b
2:  mov x9, #0
4:  mov x0, x9
    ret
FN _ent_in_box
    ldp d0, d1, [x1]
    ldp d2, d3, [x1, #16]
    ldp d4, d5, [x1, #32]
    ADR x9, _stub_ents
    ADR x10, Lhi
    ldr w10, [x10]
    mov w0, #0
    fmov s31, #0.5
1:  cbz w10, 9f
    sub w10, w10, #1
    mov x11, x9
    add x9, x9, #EN_SIZE
    ldr w12, [x11, #EN_FLAGS]
    tst w12, #EF2_REMOVED
    b.ne 1b
    ldp s16, s17, [x11, #EN_WIDTH]
    fmul s16, s16, s31
    fcvt d16, s16
    fcvt d17, s17
    ldp d18, d19, [x11, #EN_POS]
    ldr d20, [x11, #EN_POS+16]
    fsub d21, d18, d16
    fcmp d21, d3
    b.ge 1b
    fadd d21, d18, d16
    fcmp d21, d0
    b.ls 1b
    fcmp d19, d4
    b.ge 1b
    fadd d21, d19, d17
    fcmp d21, d1
    b.ls 1b
    fsub d21, d20, d16
    fcmp d21, d5
    b.ge 1b
    fadd d21, d20, d16
    fcmp d21, d2
    b.ls 1b
    cmp w0, w3
    b.hs 9f
    str x11, [x2, w0, uxtw #3]
    add w0, w0, #1
    b 1b
9:  ret
; passive.s owns only the type in _stub_passive (none at first). Both finalizers note who was called.
FN _passive_owns
    ADR x9, _stub_passive
    ldr w9, [x9]
    cmp w0, w9
    cset w0, eq
    ret
FN _passive_finalize_g
    mov w10, #2
    b 1f
FN _hostile_finalize
    mov w10, #1
1:  ADR x9, _stub_final
    stp w10, w2, [x9]
    str x3, [x9, #8]
    ADR x9, _stub_onspawn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret

.ifndef REALPACK
; ---------------------------------------------------------------- the invented game data
.section __DATA,__stubstr
Lstrings: .byte 0
.section __DATA,__stubent
.p2align 3
Lentt:
.section __DATA,__stubtag
.p2align 3
Ltags:
.section __DATA,__stubjson
.p2align 3
Ljsons:
.data
.p2align 4
Lstates: .space 48*32
Lblocks: .space 64*32

.set NBLK, 0
.set A, 0
.set F, SF_COLLIDES|SF_FULLCOLL|SF_OCCLUDES|SF_SOLIDRENDER
; STR text -> offset symbol STROFF
.macro BLOCK name, flags, light, damp, fluid, sturdy, coll, class
    .section __DATA,__stubstr
Lbn\@: .asciz "minecraft:\name"
Lbc\@: .asciz "\class"
    .section __DATA,__stubblk
    .long Lbn\@-Lstrings, Lbc\@-Lstrings, \flags, \coll
    .byte \light, \damp, \fluid, \sturdy
    .set ID_\name, NBLK
    .globl ID_\name
    .set NBLK, NBLK+1
.endm
.section __DATA,__stubblk
.p2align 2
Lblk:
BLOCK air, SF_AIR, 0, 0, 0, 0, 0, AirBlock
BLOCK stone, F, 0, 15, 0, 63, 1, Block
BLOCK bedrock, F, 0, 15, 0, 63, 1, Block
BLOCK grass_block, F, 0, 15, 0, 63, 1, GrassBlock
BLOCK dirt, F, 0, 15, 0, 63, 1, Block
BLOCK sand, F, 0, 15, 0, 63, 1, ColoredFallingBlock
BLOCK water, 0, 0, 1, 1, 0, 0, LiquidBlock
BLOCK lava, 0, 15, 1, 2, 0, 0, LiquidBlock
BLOCK magma_block, F, 3, 15, 0, 63, 1, MagmaBlock
BLOCK oak_leaves, SF_COLLIDES|SF_FULLCOLL, 0, 1, 0, 0, 1, UntintedParticleLeavesBlock
BLOCK ice, SF_COLLIDES|SF_FULLCOLL, 0, 1, 0, 63, 1, IceBlock
BLOCK glass, SF_COLLIDES|SF_FULLCOLL, 0, 0, 0, 63, 1, TransparentBlock
BLOCK oak_fence, SF_COLLIDES, 0, 0, 0, 0, 2, FenceBlock
BLOCK oak_slab, SF_COLLIDES, 0, 0, 0, 1, 3, SlabBlock
BLOCK torch, 0, 14, 0, 0, 0, 0, TorchBlock
BLOCK fire, 0, 15, 0, 0, 0, 0, FireBlock
BLOCK powder_snow, 0, 0, 1, 0, 0, 0, PowderSnowBlock
BLOCK kelp, 0, 0, 1, 1, 0, 0, KelpBlock
BLOCK bubble_column, 0, 0, 1, 1, 0, 0, BubbleColumnBlock
BLOCK nether_wart_block, F, 0, 15, 0, 63, 1, Block
BLOCK nether_bricks, F, 0, 15, 0, 63, 1, Block
BLOCK mycelium, F, 0, 15, 0, 63, 1, MyceliumBlock
BLOCK stone_pressure_plate, 0, 0, 0, 0, 0, 0, PressurePlateBlock
BLOCK glowstone, F, 15, 15, 0, 63, 1, Block
BLOCK rail, 0, 0, 0, 0, 0, 0, RailBlock
.set BLKREC, 20

.data
.p2align 3
Lshapes: .long 0, 0, 0, 1, 1, 1, 2, 1
Lboxes: .double 0, 0, 0, 1, 1, 1
    .double 0.375, 0, 0.375, 0.625, 1.5, 0.625
    .double 0, 0, 0, 1, 0.5, 1

.set NENT, 0
.macro ENTT name, w, h, cat
    .section __DATA,__stubstr
Len\@: .asciz "minecraft:\name"
    .section __DATA,__stubent
    .long Len\@-Lstrings
    .float \w, \h
    .long 0
    .byte \cat, 6
    .space 46
    .set ET_\name, NENT
    .globl ET_\name
    .set NENT, NENT+1
.endm
ENTT item, 0.25, 0.25, 7
ENTT zombie, 0.6, 1.95, 0
ENTT skeleton, 0.6, 1.99, 0
ENTT creeper, 0.6, 1.7, 0
ENTT spider, 1.4, 0.9, 0
ENTT slime, 0.52, 0.52, 0
ENTT drowned, 0.6, 1.95, 0
ENTT guardian, 0.85, 0.85, 0
ENTT ghast, 4.0, 4.0, 0
ENTT stray, 0.6, 1.99, 0
ENTT phantom, 0.9, 0.5, 0
ENTT husk, 0.6, 1.95, 0
ENTT blaze, 0.6, 1.8, 0
ENTT zombified_piglin, 0.6, 1.95, 0
ENTT pillager, 0.6, 1.95, 0
ENTT silverfish, 0.4, 0.3, 0
ENTT cow, 0.9, 1.4, 1
ENTT pig, 0.9, 0.9, 1
ENTT sheep, 0.9, 1.3, 1
ENTT wolf, 0.6, 0.85, 1
ENTT ocelot, 0.6, 0.7, 1
ENTT strider, 0.9, 1.7, 1
ENTT turtle, 1.2, 0.4, 1
ENTT polar_bear, 1.4, 1.4, 1
ENTT bat, 0.5, 0.9, 2
ENTT squid, 0.8, 0.8, 5
ENTT glow_squid, 0.8, 0.8, 4
ENTT cod, 0.5, 0.3, 6
ENTT arrow, 0.5, 0.5, 7
ENTT villager, 0.6, 1.95, 7
ENTT wither, 0.9, 3.5, 0
ENTT ender_dragon, 16.0, 8.0, 0
ENTT player, 0.6, 1.8, 7

; tags: registry, name, members as bits
.macro TAG reg, name, bits
    .section __DATA,__stubstr
Ltg\@: .asciz "minecraft:\name"
    .section __DATA,__stubtag
    .long Ltg\@-Lstrings, \reg
    .quad \bits
.endm
.macro BTAG name, b1=air, b2=air, b3=air, b4=air
    TAG 0, \name, ((1<<ID_\b1)|(1<<ID_\b2)|(1<<ID_\b3)|(1<<ID_\b4))&~1
.endm
.set SOLIDS, (1<<ID_stone)|(1<<ID_bedrock)|(1<<ID_grass_block)|(1<<ID_dirt)|(1<<ID_sand)|(1<<ID_magma_block)|(1<<ID_ice)|(1<<ID_glass)|(1<<ID_oak_fence)|(1<<ID_oak_slab)|(1<<ID_nether_wart_block)|(1<<ID_nether_bricks)|(1<<ID_mycelium)|(1<<ID_glowstone)
TAG 0, blocks_motion_in_heightmap, SOLIDS|(1<<ID_oak_leaves)
TAG 0, blocks_motion_in_heightmap_no_leaves, SOLIDS
BTAG fire, fire
BTAG leaves, oak_leaves
BTAG sand, sand
BTAG prevent_mob_spawning_inside, rail
BTAG animals_spawnable_on, grass_block
BTAG wolves_spawnable_on, grass_block, dirt
BTAG bats_spawnable_on, stone, dirt
BTAG polar_bears_spawnable_on_alternate, ice
BTAG stray_immune_to, powder_snow
.set NTAG0, 11
; biome tags by the stub's biome ids
TAG 4, allows_surface_slime_spawns, 1<<9
TAG 4, more_frequent_drowned_spawns, 1<<0
TAG 4, polar_bears_spawn_on_alternate_blocks, 1<<7
.set NTAG, NTAG0+3

.set NBIO, 0
.macro BIOME name, text:vararg
    .section __DATA,__stubstr
Lbi\@: .asciz "minecraft:\name"
Lbp\@: .asciz "worldgen/biome/\name"
Lbj\@: .asciz \text
    .section __DATA,__stubjson
    .long Lbi\@-Lstrings, Lbp\@-Lstrings, Lbj\@-Lstrings, 0
    .set NBIO, NBIO+1
.endm
BIOME ocean, "{\"attributes\":{\"minecraft:gameplay/natural_mob_spawns\":{\"spawns_by_category\":{\"water_ambient\":[{\"type\":\"minecraft:cod\",\"weight\":10,\"count\":{\"type\":\"minecraft:uniform\",\"min_inclusive\":3,\"max_inclusive\":6}}]}}}}"
BIOME beach, "{}"
BIOME plains, "{\"attributes\":{\"minecraft:gameplay/creature_world_gen_spawn_probability\":0.5,\"minecraft:gameplay/natural_mob_spawns\":{\"modifier\":\"override\",\"argument\":{\"spawns_by_category\":{\"monster\":[{\"type\":\"minecraft:zombie\",\"weight\":95,\"count\":4},{\"type\":\"minecraft:skeleton\",\"weight\":100,\"count\":{\"type\":\"minecraft:uniform\",\"min_inclusive\":2,\"max_inclusive\":4}},{\"type\":\"minecraft:creeper\",\"weight\":60,\"count\":{\"type\":\"minecraft:constant\",\"value\":3}}],\"creature\":[{\"type\":\"minecraft:cow\",\"weight\":8,\"count\":4},{\"type\":\"minecraft:pig\",\"weight\":10,\"count\":{\"type\":\"minecraft:uniform\",\"min_inclusive\":2,\"max_inclusive\":4}}]}}}}}"
BIOME forest, "{}"
BIOME birch_forest, "{}"
BIOME taiga, "{}"
BIOME desert, "{}"
BIOME snowy_plains, "{}"
BIOME windswept_hills, "{}"
BIOME swamp, "{\"attributes\":{\"minecraft:gameplay/natural_mob_spawns\":{\"spawns_by_category\":{\"monster\":[{\"type\":\"minecraft:slime\",\"count\":1}]},\"spawn_costs\":{\"minecraft:slime\":{\"charge\":0.7,\"energy_budget\":0.15}}}}}"
BIOME nether_wastes, "{}"
BIOME the_end, "{}"
.section __DATA,__stubjson
Ljsonend:

.data
.p2align 3
Lready: .long 0
.zerofill __DATA,__bss,Lbiorec,64*32,4
.text
; builds the ST, BK and BI records from the short tables
Lbuild:
    ADR x9, Lready
    ldr w10, [x9]
    cbnz w10, 9f
    mov w10, #1
    str w10, [x9]
    ADR x9, Lblk
    ADR x10, Lstates
    ADR x11, Lblocks
    mov w12, #0
1:  ldp w13, w14, [x9]
    ldp w15, w16, [x9, #8]
    ldrb w17, [x9, #16]
    strh w12, [x10, #ST_BLOCK]
    str w15, [x10, #ST_FLAGS]
    strh w16, [x10, #ST_COLL]
    strb w17, [x10, #ST_LIGHT]
    ldrb w17, [x9, #17]
    strb w17, [x10, #ST_DAMP]
    ldrb w17, [x9, #18]
    strb w17, [x10, #ST_FLUID]
    ldrb w17, [x9, #19]
    strb w17, [x10, #ST_STURDY]
    str w13, [x11, #BK_NAME]
    str w14, [x11, #BK_CLASS]
    str w12, [x11, #BK_FIRST]
    str w12, [x11, #BK_DEFAULT]
    mov w13, #1
    str w13, [x11, #BK_COUNT]
    add x9, x9, #BLKREC
    add x10, x10, #ST_SIZE
    add x11, x11, #BK_SIZE
    add w12, w12, #1
    cmp w12, #NBLK
    b.lo 1b
    ADR x9, Ljsons
    ADR x10, Lbiorec
    mov w12, #0
2:  ldr w13, [x9], #16
    str w13, [x10, #BI_NAME]
    add x10, x10, #BI_SIZE
    add w12, w12, #1
    cmp w12, #NBIO
    b.lo 2b
9:  ret
.macro SEC id, sym, bytes
    cmp w0, #\id
    b.ne 1f
    mov x9, #\bytes
    ADR x0, \sym
    b 9f
1:
.endm
FN _pack_sec
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl Lbuild
    ldp x0, x1, [sp, #16]
    SEC SEC_STATES, Lstates, NBLK*ST_SIZE
    SEC SEC_BLOCKS, Lblocks, NBLK*BK_SIZE
    SEC SEC_SHAPES, Lshapes, 32
    SEC SEC_BOXES, Lboxes, 144
    SEC SEC_ENTTYPES, Lentt, NENT*ET_SIZE
    SEC SEC_BIOMES, Lbiorec, NBIO*BI_SIZE
    mov x0, #0
    mov x9, #0
9:  cbz x1, 2f
    str x9, [x1]
2:  ldp x29, x30, [sp], #32
    ret
FN _pack_str
    ADR x9, Lstrings
    add x0, x9, w0, uxtw
    ret
; find(x0 name, x1 records, w2 stride, w3 count) -> w0 index of the record whose first u32 names it, -1
Lbyname:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, #0
1:  cmp w23, w22
    b.hs 2f
    ldr w0, [x20]
    bl _pack_str
    mov x1, x19
    bl _strcmp
    cbz w0, 3f
    add x20, x20, x21
    add w23, w23, #1
    b 1b
2:  mov w23, #-1
3:  mov w0, w23
    LEAVE
FN _blk_find
    ADR x1, Lblk
    mov w2, #BLKREC
    mov w3, #NBLK
    b Lbyname
FN _ent_find
    ADR x1, Lentt
    mov w2, #ET_SIZE
    mov w3, #NENT
    b Lbyname
FN _biome_find
    ADR x1, Ljsons
    mov w2, #16
    mov w3, #NBIO
    b Lbyname
; the stub's names are unique over the registries
FN _tag_find
    mov x0, x1
    ADR x1, Ltags
    mov w2, #16
    mov w3, #NTAG
    b Lbyname
FN _tag_has
    tbnz w0, #31, 1f
    cmp w1, #63
    b.hi 1f
    ADR x9, Ltags
    add x9, x9, x0, lsl #4
    ldr x9, [x9, #8]
    lsr x9, x9, x1
    and w0, w9, #1
    ret
1:  mov w0, #0
    ret
FN _json_file
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ADR x1, Ljsons+4
    mov w2, #16
    mov w3, #NBIO
    bl Lbyname
    tbnz w0, #31, 1f
    ADR x9, Ljsons
    add x9, x9, x0, lsl #4
    ldr w0, [x9, #8]
    bl _pack_str
    str x0, [sp, #24]
    bl _strlen
    ldr x1, [sp, #16]
    cbz x1, 2f
    str x0, [x1]
2:  ldr x0, [sp, #24]
    b 3f
1:  mov x0, #0
3:  ldp x29, x30, [sp], #32
    ret
.endif
