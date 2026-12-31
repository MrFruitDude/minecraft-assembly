; path.s on test/stub_level.s with the real pack. Run test/path_ref.py first (see run line below).
;   python3 -I test/path_ref.py build/t_path && tools/t.sh path pack rng jmath
; Expected values: build/fixtures2/path_*.bin from Horizon when they exist (docs/oracle/path.md), otherwise the
; files of test/path_ref.py, a second port of the same Rust. Scenes named after tests of
; crates/horizon-client/src/mobs/path/tests.rs use the values those tests assert, moved into the stub's box.
.include "test.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.include "../../test/stub_level.s"
.include "../../test/stub_ai.s"

.zerofill __DATA,__bss,q,PQ_SIZE,3
.zerofill __DATA,__bss,ph,PH_SIZE,3
.zerofill __DATA,__bss,tg,256,3
.zerofill __DATA,__bss,rnd,64,3
.zerofill __DATA,__bss,rnd2,64,3
.zerofill __DATA,__bss,pal,128,3
.zerofill __DATA,__bss,mal,128,3
.zerofill __DATA,__bss,box,48,3
.zerofill __DATA,__bss,kindadd,4,2

.section __TEXT,__const
.p2align 3
; collision_subdivision_preserves_small_vanilla_boxes...: length, size, steps
t_steps:
    .double 1.0, 1e-30, 16384.0
    .double 512.0, 0.015625, 32768.0
    .double 127.9921875, 0.0078125, 16383.0
    .double 127.99609375, 0.0078125, 16384.0
    .double 128.00390625, 0.0078125, 16384.0
    .double 1.0, 0.0, 1.0
    .double 1.0, -1.0, 1.0
    .quad 0x3FF0000000000000, 0x7FF8000000000000, 0x3FF0000000000000    ; NaN
    .quad 0x3FF0000000000000, 0x7FF0000000000000, 0x3FF0000000000000    ; infinite
    .quad 0x4080000000000000, 0x3F8FFFFFFFFFFFFF, 0x40D0000000000000    ; 512, just under 1/64
    .quad 0
t_pal:
    .asciz "minecraft:air"
    .asciz "minecraft:stone"
    .asciz "minecraft:water[level=0]"
    .asciz "minecraft:lava[level=0]"
    .asciz "minecraft:stone_slab[type=bottom]"
    .asciz "minecraft:oak_leaves"
    .asciz "minecraft:cactus"
    .asciz "minecraft:fire"
    .asciz "minecraft:oak_fence"
    .asciz "minecraft:oak_fence_gate[open=false]"
    .asciz "minecraft:oak_door[half=lower,open=false]"
    .asciz "minecraft:oak_door[half=upper,open=false]"
    .asciz "minecraft:iron_door[half=lower,open=false]"
    .asciz "minecraft:iron_door[half=upper,open=false]"
    .asciz "minecraft:magma_block"
    .asciz "minecraft:white_carpet"
    .asciz "minecraft:rail"
    .asciz "minecraft:honey_block"
    .asciz "minecraft:powder_snow"
    .asciz "minecraft:oak_trapdoor[open=false,half=bottom]"
    .asciz "minecraft:cobblestone_wall"
    .asciz "minecraft:campfire[lit=true]"
    .asciz "minecraft:sweet_berry_bush[age=3]"
    .asciz "minecraft:oak_door[half=lower,open=true]"
    .asciz "minecraft:soul_fire"                    ; 24
    .asciz "minecraft:campfire[lit=false]"          ; 25
    .byte 0
.set B_STONE, 1
.set B_WATER, 2
.set B_LAVA, 3
.set B_CACTUS, 6
.set B_FIRE, 7
.set B_FENCE, 8
.set B_DOOR, 10
.set B_MAGMA, 14
.set B_RAIL, 16
.set B_BERRY, 22
.set B_CAMP, 21
.set B_SOUL, 24
.set B_CAMPOFF, 25
.text

; fill(w0 x0, w1 y0, w2 z0, w3 x1, w4 y1, w5 z1, w6 palette index)
fill:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ADR x9, pal
    ldr w25, [x9, w6, uxtw #2]
    mov w28, w21
1:  mov w27, w20
2:  mov w26, w19
3:  ADR x0, _stub_level
    mov w1, w26
    mov w2, w27
    mov w3, w28
    mov w4, w25
    mov w5, #0
    bl _lvl_set
    add w26, w26, #1
    cmp w26, w22
    b.le 3b
    add w27, w27, #1
    cmp w27, w23
    b.le 2b
    add w28, w28, #1
    cmp w28, w24
    b.le 1b
    LEAVE
.macro FILL x0, y0, z0, x1, y1, z1, b
    mov w0, #\x0
    mov w1, #\y0
    mov w2, #\z0
    mov w3, #\x1
    mov w4, #\y1
    mov w5, #\z1
    mov w6, #\b
    bl fill
.endm
.macro PUT x, y, z, b
    FILL \x, \y, \z, \x, \y, \z, \b
.endm

; ask(): the question of path/tests.rs test_path_mob: 0.6 x 1.8, on the ground, floats, passes doors
ask:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, q
    mov x1, #PQ_SIZE
    bl _bzero
    ADR x0, q
    ADR x1, _stub_level
    str x1, [x0, #PQ_LEVEL]
    ADR x1, _path_malus
    str x1, [x0, #PQ_MALUS]
    ADR x1, tg
    str x1, [x0, #PQ_TARGETS]
    mov w1, #1
    str w1, [x0, #PQ_NTARGETS]
    mov w1, #(PQF_GROUND|PQF_FLOAT|PQF_PASSDOORS)
    str w1, [x0, #PQ_FLAGS]
    MOV32 w1, 0x3F19999A                ; 0.6
    str w1, [x0, #PQ_WIDTH]
    str w1, [x0, #PQ_STEP]
    MOV32 w1, 0x3FE66666                ; 1.8
    str w1, [x0, #PQ_HEIGHT]
    mov w1, #3
    str w1, [x0, #PQ_MAXFALL]
    mov w1, #63
    str w1, [x0, #PQ_SEA]
    mov w1, #512
    str w1, [x0, #PQ_MAXVISIT]
    mov w1, #0x42000000                 ; 32.0
    str w1, [x0, #PQ_MAXLEN]
    ldp x29, x30, [sp], #16
    ret
; position from halves of a block
.macro AT x2, y2, z2
    ADR x9, q
    fmov d3, #0.5
    mov w10, #\x2
    scvtf d0, w10
    fmul d0, d0, d3
    mov w10, #\y2
    scvtf d1, w10
    fmul d1, d1, d3
    mov w10, #\z2
    scvtf d2, w10
    fmul d2, d2, d3
    stp d0, d1, [x9, #PQ_POS]
    str d2, [x9, #PQ_POS+16]
.endm
.macro TO x, y, z, n=0
    ADR x9, tg
    MOV32 w10, (\x)
    str w10, [x9, #(\n*12)]
    MOV32 w10, (\y)
    str w10, [x9, #(\n*12+4)]
    MOV32 w10, (\z)
    str w10, [x9, #(\n*12+8)]
.endm
.macro SETW field, v
    ADR x9, q
    MOV32 w10, \v
    str w10, [x9, #\field]
.endm
.macro GO
    ADR x0, q
    ADR x1, ph
    CKCALL _path_find
.endm
.macro WANT name, field, v
    ADR x9, ph
    ldr w10, [x9, #\field]
    MOV32 w11, (\v)
    cmp w10, w11
    cset x0, eq
    CHECK "\name", x10
.endm
; the last node
.macro ENDAT name, x, y, z
    ADR x9, ph
    ldr w10, [x9, #PH_LEN]
    add x9, x9, #(PH_NODES-16)
    add x9, x9, w10, uxtw #4
    ldp w11, w12, [x9]
    ldr w13, [x9, #8]
    mov w14, #\x
    cmp w11, w14
    mov w14, #\y
    ccmp w12, w14, #0, eq
    mov w14, #\z
    ccmp w13, w14, #0, eq
    cset x0, eq
    CHECK "\name", x11
.endm
.macro TYPEAT name, x, y, z, t
    ADR x0, _stub_level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    CKCALL _path_type
    cmp w0, #\t
    mov w9, w0
    cset x0, eq
    CHECK "\name", x9
.endm

.globl _main
_main:
    ENTER 64
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "path: SKIP, no build/pack/26.4.1.pack\n"
    bl _puts
    mov w0, #0
    LEAVE
1:  CKCALL _path_init
    cmp w0, #0
    cset x0, eq
    CHECK "init", #0
    CKCALL _path_init                   ; again: replaces the table
    cmp w0, #0
    cset x0, eq
    CHECK "init twice", #0
    ADR x19, t_pal
    ADR x20, pal
2:  ldrb w0, [x19]
    cbz w0, 3f
    mov x0, x19
    bl _st_find
    str w0, [x20], #4
    cmp w0, #0
    cset x0, ge
    CHECK "palette", x19
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 2b
3:  bl t_states
    bl t_units
    bl t_scenes
    bl t_corners
    bl t_mazes
    bl t_cases
    bl t_random
    bl t_limits
    CSTR x0, "path"
    bl _t_done
    LEAVE

; ---------------------------------------------------------------- every block state
t_states:
    ENTER 16
    CSTR x0, "path_states.bin"
    mov x1, sp
    bl _ai_load
    cbz x0, 9f
    mov x19, x0
    ldr x20, [sp]
    lsr x20, x20, #3
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    ldr x0, [sp]
    mov x1, #ST_SIZE
    udiv x0, x0, x1
    cmp x0, x20
    cset x0, eq
    CHECK "number of states", x20
    mov w21, #0
1:  mov w0, w21
    bl _path_rec
    ldr x1, [x0]
    ldr x2, [x19], #8
    eor x1, x1, x2
    mov x3, #0x07FF                     ; type, LAND WATER AIR, top
    movk x3, #0xFFFF, lsl #32
    movk x3, #0xFFFF, lsl #48
    tst x1, x3
    cset x0, eq
    CHECK "state", x21
    add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    mov w0, w20                         ; unknown ids are air
    CKCALL _path_state
    cmp w0, #PT_OPEN
    cset x0, eq
    CHECK "unknown state", #0
    mov w0, #1
    CKCALL _path_land
    cmp w0, #0
    cset x0, eq
    CHECK "stone is not land", #0
9:  LEAVE

; ---------------------------------------------------------------- parts
t_units:
    ENTER 16
    ADR x19, t_steps
1:  ldr x0, [x19]
    cbz x0, 2f
    ldp d0, d1, [x19]
    CKCALL _path_steps
    ldr d2, [x19, #16]
    fcvtzs w1, d2
    cmp w0, w1
    cset x0, eq
    CHECK "collision steps", x1
    add x19, x19, #24
    b 1b
2:  ; the smallest silverfish: 95 (values of the test's formula)
    MOV32 w0, 0x3ECCCCCD                ; 0.4f
    MOV32 w1, 0x3E99999A                ; 0.3f
    mov w2, #0x3D800000                 ; 0.0625
    fmov s0, w0
    fmov s1, w1
    fmov s2, w2
    fmul s0, s0, s2
    fmul s1, s1, s2
    fcvt d3, s0                         ; width
    fcvt d4, s1                         ; height
    fmov d5, #0.5
    fmul d6, d3, d5
    MOV64 x0, 0xBFFFD70A3D70A3D7        ; -1.99
    fmov d7, x0
    fadd d7, d7, d6
    fmul d16, d4, d5
    MOV64 x0, 0xBFED7DAC9A7B3B73        ; -0.921591
    fmov d17, x0
    fadd d17, d17, d6
    fmul d0, d7, d7
    fmul d16, d16, d16
    fadd d0, d0, d16
    fmul d17, d17, d17
    fadd d0, d0, d17
    fsqrt d0, d0
    fadd d1, d3, d3
    fadd d1, d1, d4
    fmov d2, #3.0
    fdiv d1, d1, d2
    CKCALL _path_steps
    cmp w0, #95
    mov w1, w0
    cset x0, eq
    CHECK "silverfish steps", x1
    ; types in a mob's box
    CSTR x0, "path_resolve.bin"
    mov x1, sp
    bl _ai_load
    cbz x0, 9f
    mov x19, x0
    ldr x20, [sp]
    add x20, x20, x19
3:  ADR x0, mal
    ADR x1, _path_malus
    mov x2, #(PT_COUNT*4)
    bl _memcpy
    ADR x3, mal
    ldr w4, [x19, #12]
    cmp w4, #1
    b.lo 5f
    b.eq 4f
    mov w5, #0x40000000                 ; 2.0
    str w5, [x3, #(PT_BIGDANGER*4)]
    b 5f
4:  str wzr, [x3, #(PT_WATER*4)]
    MOV32 w5, 0x40C00000
    str w5, [x3, #(PT_WALKABLE*4)]
    MOV32 w5, 0x40800000
    str w5, [x3, #(PT_WATERBORDER*4)]
5:  ldp w0, w1, [x19]
    ldr w2, [x19, #8]
    CKCALL _path_resolve
    ldr w1, [x19, #16]
    cmp w0, w1
    cset x0, eq
    CHECK "types in the box", x19
    add x19, x19, #20
    cmp x19, x20
    b.lo 3b
9:  LEAVE

; ---------------------------------------------------------------- scenes with known answers
t_scenes:
    ENTER
    ; horizontal_step_cost_leaves_a_climbs_height_out_of_the_walked_distance (y - 60)
    bl _stub_reset
    FILL 0, 4, 0, 12, 4, 4, B_STONE
    mov w19, #1
1:  add w0, w19, #2
    mov w1, #5
    mov w2, #2
    mov w3, w0
    add w4, w19, #4
    mov w5, #2
    mov w6, #B_STONE
    bl fill
    add w19, w19, #1
    cmp w19, #8
    b.le 1b
    bl ask
    AT 5, 10, 5
    TO 10, 13, 2
    SETW PQ_MAXLEN, 0x41200000
    GO
    WANT "stairs: partial", PH_HAS, 1
    WANT "stairs: 3D steps do not reach", PH_REACHED, 0
    SETW PQ_FLAGS, (PQF_GROUND|PQF_FLOAT|PQF_PASSDOORS|PQF_HCOST)
    GO
    WANT "stairs: warden reaches", PH_REACHED, 1
    ENDAT "stairs: end", 10, 13, 2

    ; a_heart_bound_path_stays_within_32_blocks_of_the_heart (x - 20, y - 60)
    bl _stub_reset
    FILL -22, 4, -2, 28, 4, 2, B_STONE
    bl ask
    SETW PQ_WIDTH, 0x3F666666
    SETW PQ_HEIGHT, 0x402CCCCD
    SETW PQ_MAXVISIT, 560
    AT 11, 10, 1
    TO 20, 5, 0
    GO
    WANT "heart: free", PH_REACHED, 1
    SETW PQ_FLAGS, (PQF_GROUND|PQF_FLOAT|PQF_PASSDOORS|PQF_HOME)
    ADR x9, q
    mov w10, #-20
    mov w11, #5
    stp w10, w11, [x9, #PQ_HOME]
    str wzr, [x9, #PQ_HOME+8]
    GO
    WANT "heart: bound", PH_REACHED, 0
    ENDAT "heart: end", 11, 5, 0
    AT 33, 10, 1
    TO 0, 5, 0
    GO
    WANT "heart: back", PH_REACHED, 1

    ; a_small_flyer_in_water_starts_from_a_random_block_of_its_grown_box (y - 60)
    bl _stub_reset
    FILL -1, 4, -1, 1, 5, 1, B_WATER
    bl ask
    ADR x0, mal
    ADR x1, _path_malus
    mov x2, #(PT_COUNT*4)
    bl _memcpy
    ADR x0, mal
    fmov s0, #-1.0
    str s0, [x0, #(PT_WATER*4)]
    ADR x9, q
    str x0, [x9, #PQ_MALUS]
    ADR x0, rnd
    str x0, [x9, #PQ_RNG]
    SETW PQ_KIND, NAV_FLY
    SETW PQ_FLAGS, (PQF_GROUND|PQF_PASSDOORS)
    SETW PQ_WIDTH, 0x3F333333
    AT 1, 10, 1
    SETW PQ_HEIGHT, 0x3F19999A
    mov w19, #0
2:  ADR x9, t_seeds
    ldr x20, [x9, w19, uxtw #3]
    ADR x0, rnd
    mov x1, x20
    bl _lr_seed
    ADR x0, rnd2
    mov x1, x20
    bl _lr_seed
    mov w21, #0                         ; expected start
    mov w22, #5
    mov w23, #0
    mov w24, #10
3:  ADR x0, rnd2
    mov w1, #3
    bl _lr_bound
    sub w25, w0, #1
    ADR x0, rnd2
    mov w1, #3
    bl _lr_bound
    add w26, w0, #4
    ADR x0, rnd2
    mov w1, #3
    bl _lr_bound
    sub w27, w0, #1
    cmp w26, #6
    b.eq 4f
    subs w24, w24, #1
    b.ne 3b
    b 5f
4:  mov w21, w25
    mov w22, w26
    mov w23, w27
5:  ADR x0, q
    CKCALL _path_begin
    ldp w1, w2, [x0]
    ldr w3, [x0, #8]
    cmp w1, w21
    ccmp w2, w22, #0, eq
    ccmp w3, w23, #0, eq
    cset x0, eq
    CHECK "bee start", x20
    ADR x0, rnd
    bl _lr_long
    mov x21, x0
    ADR x0, rnd2
    bl _lr_long
    cmp x0, x21
    cset x0, eq
    CHECK "bee random", x20
    add w19, w19, #1
    cmp w19, #3
    b.lo 2b
    SETW PQ_WIDTH, 0x3F800000           ; a big one draws nothing
    SETW PQ_HEIGHT, 0x3F800000
    ADR x0, rnd
    mov x1, #7
    bl _lr_seed
    ADR x9, rnd
    ldr x19, [x9]
    ADR x0, q
    CKCALL _path_begin
    ADR x9, rnd
    ldr x0, [x9]
    cmp x0, x19
    cset x0, eq
    CHECK "big flyer random", #0

    ; a_frog_measures_deep_water_from_the_levels_sea_level (y - 40)
    bl _stub_reset
    FILL 0, 12, 0, 6, 14, 0, B_WATER
    bl ask
    SETW PQ_KIND, NAV_AMPHI
    SETW PQ_FLAGS, (PQF_INWATER|PQF_FLOAT|PQF_PASSDOORS|PQF_SHALLOW)
    SETW PQ_WIDTH, 0x3F000000
    SETW PQ_HEIGHT, 0x3F000000
    SETW PQ_MAXLEN, 0x41800000
    SETW PQ_MAXVISIT, 256
    SETW PQ_STEP, 0x3F800000
    AT 1, 24, 1
    TO 6, 12, 0
    SETW PQ_SEA, -103
    GO
    bl deep
    cmp w0, #7
    mov w1, w0
    cset x0, eq
    CHECK "frog, flat world", x1
    SETW PQ_SEA, 23
    GO
    WANT "frog reaches", PH_REACHED, 1
    bl deep
    cmp w0, #2
    mov w1, w0
    cset x0, eq
    CHECK "frog, sea level 63", x1

    ; a_section_without_hazards_still_sees_a_hazard_in_the_next_section (x, z - 8, y - 60)
    bl _stub_reset
    FILL -8, 4, -8, 7, 4, 7, B_STONE
    FILL -8, 18, -8, 7, 18, 7, B_STONE
    PUT 0, 20, 0, B_WATER
    TYPEAT "section 1", -5, 5, -5, PT_WALKABLE
    TYPEAT "section 2", -1, 19, -1, PT_WATERBORDER
    TYPEAT "section 3", -3, 19, -3, PT_WALKABLE

    ; astar_and_check_neighbours_match_reference_across_hazards_chunks_and_evaluators (y - 60)
    bl _stub_reset
    FILL -4, 4, -4, 20, 4, 20, B_STONE
    FILL 8, 5, -2, 8, 6, 9, B_STONE
    FILL 8, 5, 11, 8, 6, 12, B_STONE
    PUT 3, 4, 3, B_MAGMA
    PUT 5, 5, 2, B_FIRE
    PUT 5, 5, 5, B_SOUL
    PUT 6, 5, 7, B_BERRY
    PUT 2, 5, 9, B_CACTUS
    PUT 12, 4, 4, B_LAVA
    PUT 14, 5, 6, B_CAMP
    PUT 15, 5, 6, B_CAMPOFF
    PUT 16, 5, 2, B_FENCE
    PUT 16, 5, 4, B_DOOR
    FILL 0, 5, 0, 1, 5, 0, B_RAIL
    FILL -3, 3, -3, 2, 4, 2, B_WATER
    FILL -3, 2, -3, 2, 2, 2, B_STONE
    bl ask
    AT 1, 10, 11
    TO 17, 5, 8
    GO
    WANT "hazards: walks around the wall", PH_REACHED, 1
    TO 18, 5, 8, 1
    TO 17, 5, 9, 2
    TO 18, 5, 9, 3
    TO 17, 5, 10, 4
    TO 18, 5, 10, 5
    SETW PQ_NTARGETS, 6
    GO
    WANT "hazards: six targets", PH_REACHED, 1
    bl ask
    SETW PQ_KIND, NAV_FLY
    SETW PQ_HEIGHT, 0x3F19999A
    AT 1, 14, 1
    TO 18, 8, 10
    GO
    WANT "hazards: flies over", PH_REACHED, 1
    LEAVE
; deep() -> w0 water nodes below y 13 in ph
deep:
    ADR x9, ph
    ldr w10, [x9, #PH_LEN]
    add x9, x9, #PH_NODES
    mov w0, #0
1:  cbz w10, 2f
    ldr w11, [x9, #4]
    ldr w12, [x9, #12]
    add x9, x9, #16
    sub w10, w10, #1
    cmp w12, #PT_WATER
    ccmp w11, #13, #0, eq
    cinc w0, w0, lt
    b 1b
2:  ret
.section __TEXT,__const
.p2align 3
t_seeds: .quad 1, 42, 2026
.text

; ---------------------------------------------------------------- rules no recorded search depends on
; path.rs: narrow mobs between two posts, a flyer inside a fence, a strider under lava, touching boxes
.macro FIRSTAT name, x, y, z, kind
    ADR x9, ph
    ldp w11, w12, [x9, #PH_NODES]
    ldp w13, w10, [x9, #(PH_NODES+8)]
    cmp w11, #\x
    ccmp w12, #\y, #0, eq
    ccmp w13, #\z, #0, eq
    ccmp w10, #\kind, #0, eq
    cset x0, eq
    CHECK "\name", x12
.endm
t_corners:
    ENTER 64
    bl _stub_reset
    FILL -3, 0, -3, 4, 3, 4, B_STONE
    FILL 0, 1, 0, 0, 2, 0, 0
    FILL 1, 1, 1, 1, 2, 1, 0
    PUT 1, 1, 0, B_FENCE
    PUT 0, 1, 1, B_FENCE
    bl ask
    AT 1, 2, 1
    TO 1, 1, 1
    GO
    WANT "0.6 wide, not between two posts", PH_REACHED, 0
    SETW PQ_WIDTH, 0x3ECCCCCD           ; 0.4
    GO
    WANT "0.4 wide, between two posts", PH_REACHED, 1
    WANT "0.4 wide, between two posts, nodes", PH_LEN, 2

    bl _stub_reset
    FILL -3, 0, -3, 6, 0, 3, B_STONE
    PUT 0, 1, 0, B_FENCE
    PUT 2, 1, 0, B_FENCE
    bl ask
    SETW PQ_KIND, NAV_FLY
    SETW PQ_HEIGHT, 0x3F19999A
    AT 1, 3, 1
    TO 4, 2, 0
    GO
    WANT "flies out of a fence", PH_REACHED, 1
    FIRSTAT "above its own fence it is open", 0, 2, 0, PT_OPEN

    bl _stub_reset
    FILL -4, 0, -4, 4, 4, 4, B_STONE
    FILL -3, 1, -3, 3, 3, 3, B_LAVA
    FILL -4, 4, -4, 4, 4, 4, 0
    ADR x0, mal
    ADR x1, _path_malus
    mov x2, #(PT_COUNT*4)
    bl _memcpy
    ADR x3, mal
    str wzr, [x3, #(PT_LAVA*4)]
    bl ask
    ADR x9, q
    ADR x1, mal
    str x1, [x9, #PQ_MALUS]
    AT 1, 2, 1
    TO 3, 3, 0
    SETW PQ_FLAGS, (PQF_GROUND|PQF_FLOAT|PQF_PASSDOORS|PQF_LAVAWALK)
    GO
    FIRSTAT "a strider starts at the lava's surface", 0, 3, 0, PT_LAVA

    bl _stub_reset                      ; less than 1e-7 into a slab only touches it (a full cube counts exactly)
    PUT 1, 0, 0, 4
    adrp x9, Ltc@PAGE
    add x9, x9, Ltc@PAGEOFF
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    stp q0, q1, [sp]
    str q2, [sp, #32]
    ADR x0, _stub_level
    mov x1, sp
    CKCALL _path_blocked
    cmp w0, #0
    cset x0, eq
    CHECK "5e-8 into a slab", #0
    adrp x9, Ltc@PAGE
    add x9, x9, Ltc@PAGEOFF
    ldr d0, [x9, #48]
    str d0, [sp, #24]
    ADR x0, _stub_level
    mov x1, sp
    CKCALL _path_blocked
    cmp w0, #1
    cset x0, eq
    CHECK "3e-7 into a slab", #0
    LEAVE
.section __TEXT,__const
.p2align 4
Ltc: .double 0.5, 0.0, 0.25, 1.00000005, 0.5, 0.75, 1.0000003
.text

; ---------------------------------------------------------------- mazes with one way through
; Corridors one block wide along x, joined at alternating ends: k corridors of n cells need exactly
; k*n + (k-1) nodes, and with walls two high there is no other way.
t_mazes:
    ENTER
    mov w19, #1                         ; corridors
1:  bl _stub_reset
    FILL -12, 0, -2, 12, 0, 30, B_STONE
    FILL -12, 1, -2, 12, 3, 30, B_STONE
    mov w20, #0
2:  mov w0, #-8                         ; corridor at z = 2 * w20, x -8..7
    mov w1, #1
    lsl w2, w20, #1
    mov w3, #7
    mov w4, #2
    mov w5, w2
    mov w6, #0
    bl fill
    add w20, w20, #1
    cmp w20, w19
    b.hs 3f
    tst w20, #1                         ; the gap to the next one
    mov w0, #7
    mov w1, #-8
    csel w0, w0, w1, ne
    mov w3, w0
    mov w1, #1
    lsl w2, w20, #1
    sub w2, w2, #1
    mov w4, #2
    mov w5, w2
    mov w6, #0
    bl fill
    b 2b
3:  bl ask
    SETW PQ_MAXLEN, 0x447A0000          ; 1000
    SETW PQ_MAXVISIT, 4000
    AT -15, 2, 1
    ADR x9, tg
    tst w19, #1
    mov w0, #7
    mov w1, #-8
    csel w0, w0, w1, ne
    mov w1, #1
    sub w2, w19, #1
    lsl w2, w2, #1
    stp w0, w1, [x9]
    str w2, [x9, #8]
    GO
    ADR x9, ph
    ldr w0, [x9, #PH_REACHED]
    CHECK "maze solved", x19
    ADR x9, ph
    ldr w1, [x9, #PH_LEN]
    mov w2, #17
    mul w2, w19, w2
    sub w2, w2, #1
    cmp w1, w2
    cset x0, eq
    CHECK "maze length", x1
    add w19, w19, #1
    cmp w19, #7
    b.ls 1b
    ; open ground: a straight line, and a pure diagonal
    bl _stub_reset
    FILL -20, 0, -20, 20, 0, 20, B_STONE
    bl ask
    AT -19, 2, 1
    TO 9, 1, 0
    GO
    WANT "straight", PH_LEN, 20
    TO 0, 1, 10
    GO
    WANT "diagonal", PH_LEN, 11
    ; a wall two high cannot be climbed, one high can, and a fence neither
    FILL 0, 1, -20, 0, 2, 20, B_STONE
    AT -9, 2, 1
    TO 5, 1, 0
    GO
    WANT "two high", PH_REACHED, 0
    FILL 0, 2, -20, 0, 2, 20, 0
    GO
    WANT "one high", PH_REACHED, 1
    FILL 0, 1, -20, 0, 1, 20, B_FENCE
    GO
    WANT "fence", PH_REACHED, 0
    ; a closed door: only for those that open and pass
    FILL 0, 1, -20, 0, 2, 20, B_STONE
    PUT 0, 1, 0, B_DOOR
    PUT 0, 2, 0, 11
    GO
    WANT "closed door", PH_REACHED, 0
    SETW PQ_FLAGS, (PQF_GROUND|PQF_FLOAT|PQF_PASSDOORS|PQF_OPENDOORS)
    GO
    WANT "opens the door", PH_REACHED, 1
    ; falls: 3 blocks down is fine, 4 is not
    bl _stub_reset
    FILL -10, 4, -3, 0, 4, 3, B_STONE
    FILL 1, 1, -3, 10, 1, 3, B_STONE
    bl ask
    AT -9, 10, 1
    TO 5, 2, 0
    GO
    WANT "falls 3", PH_REACHED, 1
    FILL 1, 1, -3, 10, 1, 3, 0
    FILL 1, 0, -3, 10, 0, 3, B_STONE
    TO 5, 1, 0
    GO
    WANT "does not fall 4", PH_REACHED, 0
    SETW PQ_MAXFALL, 4
    GO
    WANT "may fall 4", PH_REACHED, 1
    LEAVE

; ---------------------------------------------------------------- searches somebody else worked out
.set R_SEED, 48
.set R_POS, 56
.set R_HOME, 80
.set R_TARGETS, 92
.set R_FOUND, 120
.set R_LONG, 152
.set R_NODES, 160
.set R_SIZE, 1184
t_cases:
    ENTER 32
    CSTR x0, "path_terrain.bin"
    mov x1, sp
    bl _ai_load
    mov x19, x0
    CSTR x0, "path_cases.bin"
    mov x1, sp
    bl _ai_load
    cbz x0, 99f
    cbz x19, 99f
    mov x20, x0
    ldr x21, [sp]
    add x21, x21, x20
    ldr w0, [x20, #1184 + 4]            ; 1 when the second case is of kind 1
    cmp w0, #1
    cset w0, eq
    ADR x1, kindadd
    str w0, [x1]
    mov w22, #-1                        ; terrain that is built
    mov w23, #0
    str xzr, [sp, #8]                   ; ticks in searches
    str xzr, [sp, #16]                  ; nodes made
1:  cmp x20, x21
    b.hs 90f
    ldr w0, [x20]
    cmp w0, w22
    b.eq 3f
    mov w22, w0
    bl _stub_reset
    add x24, x19, x22, lsl #14
    mov w25, #0
2:  ldrb w0, [x24, w25, uxtw]
    ADR x1, pal
    ldr w4, [x1, w0, uxtw #2]
    ubfx w1, w25, #0, #5
    sub w1, w1, #16
    ubfx w2, w25, #10, #4
    ubfx w3, w25, #5, #5
    sub w3, w3, #16
    ADR x0, _stub_level
    mov w5, #0
    bl _lvl_set
    add w25, w25, #1
    cmp w25, #(1<<14)
    b.lo 2b
3:  bl ask
    ADR x24, q
    ldp w0, w1, [x20, #4]
    ADR x2, kindadd
    ldr w2, [x2]                        ; Horizon's file counts the kinds 0, 1, 2, 3
    cmp w0, #0
    csel w2, w2, wzr, ne
    add w0, w0, w2
    stp w0, w1, [x24, #PQ_KIND]
    ldp w0, w1, [x20, #12]              ; reach, max length
    stp w0, w1, [x24, #PQ_REACH]
    ldp w0, w1, [x20, #20]              ; visits, width
    stp w0, w1, [x24, #PQ_MAXVISIT]
    ldp w0, w1, [x20, #28]              ; height, step
    stp w0, w1, [x24, #PQ_HEIGHT]
    ldp w0, w1, [x20, #36]
    str w0, [x24, #PQ_MAXFALL]
    str w1, [sp, #24]
    ldr w0, [x20, #44]
    str w0, [x24, #PQ_NTARGETS]
    ldp x0, x1, [x20, #R_POS]
    stp x0, x1, [x24, #PQ_POS]
    ldr x0, [x20, #(R_POS+16)]
    str x0, [x24, #PQ_POS+16]
    ldr w0, [x20, #R_HOME]
    ldp w1, w2, [x20, #(R_HOME+4)]
    stp w0, w1, [x24, #PQ_HOME]
    str w2, [x24, #PQ_HOME+8]
    add x0, x20, #R_TARGETS
    str x0, [x24, #PQ_TARGETS]
    ADR x0, mal
    str x0, [x24, #PQ_MALUS]
    ADR x1, _path_malus
    mov x2, #(PT_COUNT*4)
    bl _memcpy
    ldr s0, [sp, #24]
    fcmp s0, s0
    b.vs 4f
    ADR x0, mal
    str s0, [x0, #(PT_WATER*4)]
4:  ADR x0, rnd
    str x0, [x24, #PQ_RNG]
    ldr x1, [x20, #R_SEED]
    bl _lr_seed
    mrs x26, CNTVCT_EL0
    GO
    mrs x1, CNTVCT_EL0
    sub x1, x1, x26
    ldr x2, [sp, #8]
    add x2, x2, x1
    str x2, [sp, #8]
    mov w25, w0
    bl _path_nodes
    ldr x2, [sp, #16]
    add x2, x2, x0
    str x2, [sp, #16]
    ldr w1, [x20, #R_FOUND]
    cmp w25, w1
    cset x0, eq
    CHECK "case: found", x23
    cbz w25, 7f
    ADR x24, ph
    ldp w1, w2, [x20, #(R_FOUND+4)]     ; reached, nodes
    ldr w3, [x24, #PH_REACHED]
    cmp w1, w3
    cset x0, eq
    CHECK "case: reached", x23
    ldr w2, [x20, #(R_FOUND+8)]
    ldr w3, [x24, #PH_LEN]
    cmp w2, w3
    cset x0, eq
    CHECK "case: length", x23
    ldr w1, [x20, #(R_FOUND+12)]
    ldr w3, [x24, #PH_DIST]
    cmp w1, w3
    cset x0, eq
    CHECK "case: distance", x23
    add x0, x20, #(R_FOUND+16)
    add x1, x24, #PH_TARGET
    mov x2, #12
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "case: target", x23
    ldr w2, [x24, #PH_LEN]
    cmp w2, #64
    mov w3, #64
    csel w2, w2, w3, lo
    lsl w2, w2, #4
    add x0, x20, #R_NODES
    add x1, x24, #PH_NODES
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "case: nodes", x23
7:  ADR x0, rnd
    bl _lr_long
    ldr x1, [x20, #R_LONG]
    cmp x0, x1
    cset x0, eq
    CHECK "case: random", x23
    add w23, w23, #1
    mov x0, #R_SIZE
    add x20, x20, x0
    b 1b
90: cmp w23, #100
    cset x0, hs
    CHECK "enough cases", x23
    ldr x0, [sp, #8]
    bl usec
    fmov d1, d0
    ldr x0, [sp, #16]
    ucvtf d2, x0
    ucvtf d3, w23
    fdiv d0, d1, d3
    fdiv d1, d2, d3
    sub sp, sp, #32
    str x23, [sp]
    str d0, [sp, #8]
    str d1, [sp, #16]
    CSTR x0, "  %ld searches: %.1f us and %.0f nodes each\n"
    bl _printf
    add sp, sp, #32
99: LEAVE
; usec(x0 ticks) -> d0
usec:
    mrs x1, CNTFRQ_EL0
    ucvtf d0, x0
    ucvtf d1, x1
    fdiv d0, d0, d1
    MOV64 x1, 0x412E848000000000        ; 1e6
    fmov d1, x1
    fmul d0, d0, d1
    ret

; ---------------------------------------------------------------- 10,000 random terrains
; Any blocks anywhere, any mob, any limits. Every path must be connected, inside the world and short enough,
; and no search may run out of its fixed memory.
t_random:
    ENTER 32
    ADR x0, rnd2
    mov x1, #99
    bl _lr_seed
    str xzr, [sp, #8]
    str xzr, [sp, #16]                  ; slowest
    mov w19, #0
    mov w27, #0                         ; paths found
1:  ; 24 x 12 x 24 cells around the middle, a third of them filled
    mov w20, #0
2:  ADR x0, rnd2
    mov w1, #78
    bl _lr_bound
    cmp w0, #26
    csel w0, wzr, w0, hs
    ADR x1, pal
    ldr w4, [x1, w0, uxtw #2]
    mov w5, #24
    udiv w6, w20, w5
    msub w1, w6, w5, w20
    sub w1, w1, #12
    udiv w2, w6, w5
    msub w3, w2, w5, w6
    sub w3, w3, #12
    sub w2, w2, #64                     ; from the bottom of the world up
    ADR x0, _stub_level
    mov w5, #0
    bl _lvl_set
    ; most terrains change only in part: 10,000 full ones would only measure the generator
    add w20, w20, #1
    cbz w19, 3f
    ADR x0, rnd2
    mov w1, #24
    bl _lr_bound
    add w20, w20, w0
3:  mov w0, #6912
    cmp w20, w0
    b.lo 2b
    bl ask
    ADR x24, q
.macro DRAW n
    ADR x0, rnd2
    mov w1, #\n
    bl _lr_bound
.endm
    DRAW 5
    str w0, [x24, #PQ_KIND]
    DRAW 2048
    str w0, [x24, #PQ_FLAGS]
    DRAW 4
    str w0, [x24, #PQ_REACH]
    DRAW 60
    scvtf s0, w0
    str s0, [x24, #PQ_MAXLEN]
    DRAW 1000
    str w0, [x24, #PQ_MAXVISIT]
    DRAW 30
    add w0, w0, #1
    scvtf s0, w0
    fmov s1, #10.0
    fdiv s0, s0, s1
    str s0, [x24, #PQ_WIDTH]
    DRAW 40
    add w0, w0, #1
    scvtf s0, w0
    fmov s1, #10.0
    fdiv s0, s0, s1
    str s0, [x24, #PQ_HEIGHT]
    DRAW 4
    scvtf s0, w0
    str s0, [x24, #PQ_STEP]
    DRAW 20
    str w0, [x24, #PQ_MAXFALL]
    mov w21, #0
4:  DRAW 1000
    scvtf d0, w0
    mov w1, #40
    scvtf d1, w1
    fdiv d0, d0, d1
    fmov d1, #12.0
    cmp w21, #1
    b.ne 5f
    mov w1, #64
    scvtf d1, w1
5:  fsub d0, d0, d1
    add x9, x24, #PQ_POS
    str d0, [x9, w21, uxtw #3]
    DRAW 24
    sub w0, w0, #12
    cmp w21, #1
    sub w1, w0, #52
    csel w0, w1, w0, eq
    ADR x9, tg
    str w0, [x9, w21, uxtw #2]
    add w21, w21, #1
    cmp w21, #3
    b.lo 4b
    ADR x0, rnd2
    str x0, [x24, #PQ_RNG]
    mrs x26, CNTVCT_EL0
    ADR x0, q
    ADR x1, ph
    bl _path_find
    mrs x1, CNTVCT_EL0
    sub x1, x1, x26
    ldp x2, x3, [sp, #8]
    add x2, x2, x1
    cmp x1, x3
    csel x3, x1, x3, hi
    stp x2, x3, [sp, #8]
    add w27, w27, w0
    mov w25, w0
    bl _path_nodes
    MOV32 w1, 65536
    cmp w0, w1
    cset x0, lo
    CHECK "random: memory", x19
    cbz w25, 9f
    ADR x9, ph
    ldr w10, [x9, #PH_LEN]
    sub w11, w10, #1
    cmp w11, #PH_MAX
    cset x20, lo
    add x9, x9, #PH_NODES
    mov w11, #0
6:  ldp w12, w13, [x9]
    ldp w14, w15, [x9, #8]
    add x9, x9, #16
    cmp w15, #PT_COUNT
    csel x20, x20, xzr, lo
    cbz w11, 7f
    subs w0, w12, w1                    ; one step to the side at most
    cneg w0, w0, mi
    cmp w0, #1
    csel x20, x20, xzr, ls
    subs w0, w14, w3
    cneg w0, w0, mi
    cmp w0, #1
    csel x20, x20, xzr, ls
    subs w0, w13, w2
    cneg w0, w0, mi
    cmp w0, #21                         ; as far as it may fall, or jump
    csel x20, x20, xzr, ls
7:  mov w1, w12
    mov w2, w13
    mov w3, w14
    add w11, w11, #1
    cmp w11, w10
    b.lo 6b
    mov x0, x20
    CHECK "random: connected", x19
9:  add w19, w19, #1
    mov w0, #10000
    cmp w19, w0
    b.lo 1b
    ldr x0, [sp, #8]
    bl usec
    fmov d8, d0
    ldr x0, [sp, #16]
    bl usec
    mov w1, #10000
    scvtf d1, w1
    fdiv d8, d8, d1
    sub sp, sp, #32
    str x27, [sp]
    str d8, [sp, #8]
    str d0, [sp, #16]
    CSTR x0, "  10000 random terrains: %ld paths, %.1f us each, slowest %.0f us\n"
    bl _printf
    add sp, sp, #32
    LEAVE

; ---------------------------------------------------------------- limits
t_limits:
    ENTER
    ; nothing but air, no limit: the search uses up its memory and still ends with a path
    bl _stub_reset
    bl ask
    SETW PQ_KIND, NAV_FLY
    SETW PQ_MAXVISIT, 0x7FFFFFFF
    SETW PQ_MAXLEN, 0x7F7FFFFF
    AT 1, 1, 1
    TO 100000, 0, 100000
    GO
    WANT "out of memory: path", PH_HAS, 1
    WANT "out of memory: not there", PH_REACHED, 0
    WANT "out of memory: cut to its length", PH_LEN, PH_MAX
    ; the next search is not affected
    TO 5, 0, 5
    SETW PQ_MAXVISIT, 500
    GO
    WANT "after it", PH_REACHED, 1
    WANT "after it: length", PH_LEN, 6
    ; no targets, one visit, a place outside every level
    SETW PQ_NTARGETS, 0
    GO
    WANT "no targets", PH_HAS, 0
    SETW PQ_NTARGETS, 1
    SETW PQ_MAXVISIT, 1
    GO
    WANT "one visit", PH_LEN, 1
    SETW PQ_MAXVISIT, 500
    AT 0x10000000, 0x10000000, 0x10000000
    GO
    WANT "far away", PH_HAS, 1
    SETW PQ_KIND, NAV_GROUND
    AT 0x10000000, 1, 0x10000000
    GO
    WANT "far away on foot", PH_HAS, 1
    ; a box against single blocks
    bl _stub_reset
    PUT 0, 0, 0, B_FENCE
    ADR x9, box
    fmov d0, #0.25
    fmov d1, #1.0
    fmov d2, #0.75
    stp d0, d1, [x9]
    stp d0, d2, [x9, #16]
    fmov d1, #2.0
    stp d1, d2, [x9, #32]
    ADR x0, _stub_level
    mov x1, x9
    CKCALL _path_blocked
    CHECK "the top half of a fence", #0
    ADR x9, box
    fmov d1, #1.5
    str d1, [x9, #8]
    ADR x0, _stub_level
    mov x1, x9
    CKCALL _path_blocked
    eor w0, w0, #1
    CHECK "standing on a fence", #0
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #1
    mov w3, #0
    CKCALL _path_floor
    fmov d1, #1.5
    fcmp d0, d1
    cset x0, eq
    CHECK "floor on a fence", #0
    LEAVE
