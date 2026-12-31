; The four block modules on the real level.s and world.s, where the other tests use test/stub_blocks.s: that the hooks
; fit, that ticks run when they are due, and one click. Expected: water spreads every 5 ticks and one level lower per
; block (fluids.rs), sand waits 2 ticks (falling.rs), a repeater of delay 1 waits 2 (redstone.rs); pistons after level/tests.rs and
; tests/pistons.rs; the exports the rest of the game calls after the functions named in their headers.
;   TN=blklevel tools/t.sh level world blocks blockplace blocktick fluidtick redstone pack rng jmath
.include "test.inc"
.include "blk.inc"
.zerofill __DATA,__bss,fell,16,3
.zerofill __DATA,__bss,ht,HT_SIZE,3
.zerofill __DATA,__bss,ur,UR_SIZE,3
.text
.macro SET x, y, z, name
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w5, #UPD_ALL
    CKCALL _lvl_set
.endm
.macro IS x, y, z, name, what
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov w27, w0
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl _lvl_get
    mov w26, w0
    cmp w0, w27
    cset x0, eq
    CHECK "\what", x26
.endm
.macro TICKS n
    mov w0, #\n
    bl ticks
.endm
ticks:
    ENTER
    mov w19, w0
1:  ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    CKCALL _lvl_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
.macro PTICKS n                        ; whole ticks: block entities, so moving pistons, come last (ServerLevel.tick)
    mov w0, #\n
    bl pticks
.endm
pticks:
    ENTER
    mov w19, w0
1:  TICKS 1
    ADR x0, _lvl_main
    CKCALL _blk_pistons
    subs w19, w19, #1
    b.ne 1b
    LEAVE
.macro AT f, x, y, z                    ; an export at a place, w4 and w5 set before
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    CKCALL \f
.endm
.macro WANT v, what
    mov w19, w0
    cmp w0, #\v
    cset x0, eq
    CHECK "\what", x19
.endm
.macro STATE wd, name
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov \wd, w0
.endm
.zerofill __DATA,__bss,count,8,3        ; what the hooks below answer
on_count:
    ADR x9, count
    ldr w0, [x9]
    ret
on_analog:
    ADR x9, count
    ldr w0, [x9, #4]
    ret
.macro COUNT v, analog=0
    ADR x9, count
    mov w10, #\v
    mov w11, #\analog
    stp w10, w11, [x9]
.endm
on_fall:
    ADR x9, fell
    stp w1, w2, [x9]
    stp w3, w4, [x9, #8]
    ret
click:                              ; (w0 x, w1 y, w2 z) -> USE_, with an empty hand on its top
    ENTER
    ADR x9, ht
    stp w0, w1, [x9, #HT_X]
    mov w10, #DU
    stp w2, w10, [x9, #HT_Z]
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [x9, #HT_POINT]
    str d2, [x9, #HT_POINT+16]
    ADR x0, _lvl_main
    mov x1, x9
    mov w2, #0
    mov w3, #1<<UCF_BUILD
    fmov s0, wzr
    ADR x4, ur
    CKCALL _use_block
    LEAVE

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbz w0, 1f
    CSTR x0, "SKIP blklevel: no pack\n"
    bl _printf
    b 9f
1:  bl _jm_init
    bl _blk_init
    mov w19, w0
    cmp w0, #0
    cset x0, eq
    CHECK "block modules start", x19
    mov w19, #-3
2:  mov w20, #-3
3:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov w9, #CS_GENERATED
    str w9, [x0, #CH_STATE]
    bl _world_insert
    add w20, w20, #1
    cmp w20, #3
    b.le 3b
    add w19, w19, #1
    cmp w19, #3
    b.le 2b
    ADR x9, _lvl_hooks
.irp f, _blk_set, _blk_tick, _blk_fluid, _blk_random, _blk_event
    ADR x10, \f
    str x10, [x9], #8
.endr
    ADR x9, _blk_fx
    ADR x10, on_fall
    str x10, [x9, #8*FX_FALL]
    ADR x10, on_count
    str x10, [x9, #8*FX_ENTCOUNT]
    ADR x10, on_analog
    str x10, [x9, #8*FX_ANALOG]
    mov w19, #-12                   ; a floor across a chunk border
4:  mov w20, #-12
5:  CSTR x0, "minecraft:stone"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    mov w1, w19
    mov w2, #63
    mov w3, w20
    mov w5, #2
    bl _lvl_set
    add w20, w20, #1
    cmp w20, #12
    b.le 5b
    add w19, w19, #1
    cmp w19, #12
    b.le 4b

    ; water, across the border between chunks -1 and 0
    SET 0, 64, 0, "water"
    TICKS 4
    IS -1, 64, 0, "air", "water waits"
    TICKS 1
    IS -1, 64, 0, "water[level=1]", "water after 5 ticks"
    IS -2, 64, 0, "air", "one block at a time"
    TICKS 5
    IS -2, 64, 0, "water[level=2]", "water after 10 ticks"
    IS -1, 64, 1, "water[level=2]", "and around the corner"
    SET 0, 64, 0, "air"
    TICKS 80
    IS -1, 64, 0, "air", "it dries up"
    IS -7, 64, 0, "air", "at the edge too"
    ; sand
    SET 5, 70, 5, "sand"
    TICKS 1
    IS 5, 70, 5, "sand", "sand waits"
    TICKS 1
    IS 5, 70, 5, "air", "sand has left"
    ADR x9, fell
    ldr w19, [x9, #4]
    cmp w19, #70
    cset x0, eq
    CHECK "as a falling block", x19
    ; a lever, wire, a repeater and a lamp
    SET 2, 64, 8, "lever[face=floor,facing=north]"
    SET 3, 64, 8, "redstone_wire"
    SET 4, 64, 8, "repeater[facing=west,delay=1]"
    SET 5, 64, 8, "redstone_lamp"
    TICKS 2
    mov w0, #2
    mov w1, #64
    mov w2, #8
    bl click
    mov w19, w0
    cmp w0, #USE_SUCCESS
    cset x0, eq
    CHECK "the lever answers", x19
    IS 2, 64, 8, "lever[face=floor,facing=north,powered=true]", "the lever is on"
    IS 3, 64, 8, "redstone_wire[east=side,west=side,power=15]", "the wire is on"
    IS 5, 64, 8, "redstone_lamp", "the lamp waits for the repeater"
    TICKS 1
    IS 4, 64, 8, "repeater[facing=west,delay=1]", "the repeater waits 2 ticks"
    TICKS 1
    IS 4, 64, 8, "repeater[facing=west,delay=1,powered=true]", "the repeater is on"
    IS 5, 64, 8, "redstone_lamp[lit=true]", "the lamp is on"
    mov w0, #2
    mov w1, #64
    mov w2, #8
    bl click
    TICKS 8
    IS 5, 64, 8, "redstone_lamp", "the lamp is off"
    ; pistons_push_and_sticky_pistons_pull (level/tests.rs), and how far they are in between: half a block a tick, the
    ; block itself the tick after (PistonMovingBlockEntity.tick)
    SET 0, 64, -5, "sticky_piston[facing=east]"
    SET 1, 64, -5, "dirt"
    SET -1, 64, -5, "redstone_block"
    PTICKS 1
    AT _blk_piston, 2, 64, -5
    mov x19, x0
    cbz x19, 90f
    ldr w9, [x19, #32]                  ; MP_PROG
    fmov s0, #0.5
    fmov w10, s0
    cmp w9, w10
    cset x19, eq
90: mov x0, x19
    CHECK "half way after one tick", x19
    PTICKS 1
    AT _blk_piston, 2, 64, -5
    cmp x0, #0
    cset x0, ne
    CHECK "still moving after two", x0
    PTICKS 1
    IS 2, 64, -5, "dirt", "there after three"
    IS 0, 64, -5, "sticky_piston[facing=east,extended=true]", "the piston is out"
    IS 1, 64, -5, "piston_head[facing=east,short=false,type=sticky]", "with its head"
    AT _blk_piston, 2, 64, -5
    cmp x0, #0
    cset x0, eq
    CHECK "nothing moves any more", x0
    SET -1, 64, -5, "air"
    PTICKS 4
    IS 0, 64, -5, "sticky_piston[facing=east]", "the piston is in"
    IS 1, 64, -5, "dirt", "it pulled the block back"
    IS 2, 64, -5, "air", "from there"
    ; a_piston_moves_twelve_blocks_and_refuses_a_thirteenth, across a chunk border
.irp n, 12, 13
    mov w20, #1
91: STATE w4, "dirt"
    ADR x0, _lvl_main
    mov w1, w20
    mov w2, #70 + \n
    mov w3, #0
    mov w5, #UPD_ALL
    bl _lvl_set
    add w20, w20, #1
    cmp w20, #\n
    b.ls 91b
    SET 0, 70 + \n, 0, "piston[facing=east]"
    SET -1, 70 + \n, 0, "redstone_block"
    PTICKS 4
.endr
    IS 0, 82, 0, "piston[facing=east,extended=true]", "twelve blocks move"
    IS 1, 82, 0, "piston_head[facing=east]", "the head follows"
    IS 2, 82, 0, "dirt", "the first of them"
    IS 13, 82, 0, "dirt", "the last of them"
    IS 0, 83, 0, "piston[facing=east]", "thirteen do not"
    IS 14, 83, 0, "air", "nothing moved"
    ; a block event that asks a loaded piston back: _blk_piston_load as from a save
    SET 5, 75, 5, "moving_piston[facing=east]"
    STATE w4, "gold_block"
    mov w5, #DE
    mov w6, #1
    fmov s0, #0.5
    AT _blk_piston_load, 5, 75, 5
    PTICKS 1
    IS 5, 75, 5, "moving_piston[facing=east]", "a loaded piston goes on"
    PTICKS 1
    IS 5, 75, 5, "gold_block", "and ends"
    ; a plate under somebody, and 20 ticks after the last look with nobody there (plates.rs)
    SET 8, 64, -8, "stone_pressure_plate"
    COUNT 1
    AT _blk_inside, 8, 64, -8
    IS 8, 64, -8, "stone_pressure_plate[powered=true]", "the plate is down"
    AT _blk_signal, 9, 64, -8
    WANT 15, "and powers the block beside it"
    COUNT 0
    TICKS 19
    IS 8, 64, -8, "stone_pressure_plate[powered=true]", "it waits 20 ticks"
    TICKS 1
    IS 8, 64, -8, "stone_pressure_plate", "the plate is up"
    ; a daylight detector at noon, a target hit in the middle by an arrow (20 ticks) and at its edge
    SET 9, 64, 3, "daylight_detector"
    mov w4, #15
    AT _blk_daylight, 9, 64, 3
    IS 9, 64, 3, "daylight_detector[power=15]", "daylight"
    mov w4, #0
    AT _blk_daylight, 9, 64, 3
    IS 9, 64, 3, "daylight_detector", "darkness"
    SET -3, 64, 9, "target"
    fmov d0, #-3.0
    LF s1, 64.5
    fcvt d1, s1
    fmov d2, #9.5
    mov w4, #DW
    mov w5, #1
    AT _blk_target, -3, 64, 9
    WANT 15, "a hit in the middle"
    TICKS 19
    IS -3, 64, 9, "target[power=15]", "an arrow holds 20 ticks"
    TICKS 1
    IS -3, 64, 9, "target", "then nothing"
    fmov d0, #-3.0
    LF s1, 64.99
    fcvt d1, s1
    fmov d2, #9.5
    mov w4, #DW
    mov w5, #0
    AT _blk_target, -3, 64, 9
    WANT 1, "a hit at the edge"
    ; a comparator reads a chest again when its contents change
    SET -8, 64, 3, "chest"
    SET -7, 64, 3, "comparator[facing=west]"
    COUNT 0, 7
    AT _blk_contents, -8, 64, 3
    TICKS 2
    mov w4, #-1
    AT _blk_comparator, -7, 64, 3
    WANT 7, "the comparator reads the chest"
    IS -7, 64, 3, "comparator[facing=west,powered=true]", "and is on"
    ; doors broken by hand: both halves go; creative from the top half too
.irp h, 64, 65
    SET -8, 64, -8, "oak_door[half=lower]"
    SET -8, 65, -8, "oak_door[half=upper]"
    mov w4, #(\h & 1) ^ 2 * (1 - (\h & 1))
    AT _blk_break, -8, \h, -8
    IS -8, 64, -8, "air", "the door's lower half is gone"
    IS -8, 65, -8, "air", "and the upper one"
.endr
    AT _blk_break, -8, 64, -8
    WANT -1, "nothing to break"
    ; falling blocks land
    STATE w4, "sand"
    mov w5, #0
    AT _blk_landed, -5, 64, -9
    IS -5, 64, -9, "sand", "sand lands"
    SET 8, 64, 3, "torch"
    STATE w4, "sand"
    mov w5, #0
    AT _blk_landed, 8, 64, 3
    WANT -1, "it breaks on a torch"
    SET -9, 64, 7, "water"
    STATE w4, "white_concrete_powder"
    mov w5, #1
    AT _blk_landed, -9, 64, 7
    IS -9, 64, 7, "white_concrete", "concrete powder in water sets"
    ; frost and snow, only while it rains
    SET 5, 80, -5, "water"
    mov w4, #3
    mov w5, #2
    AT _blk_precip, 5, 81, -5
    IS 5, 80, -5, "ice", "water freezes"
    IS 5, 81, -5, "air", "no snow without rain"
    ADR x9, _lvl_main
    fmov s0, #1.0
    str s0, [x9, #LVL_RAIN]
    mov w4, #2
    mov w5, #2
    AT _blk_precip, -5, 64, -5
    IS -5, 64, -5, "snow[layers=1]", "snow lies"
    ; lightning cleans copper; a stone dispenser places without a player
    SET 3, 90, 3, "oxidized_copper"
    AT _blk_lightning, 3, 90, 3
    IS 3, 90, 3, "copper_block", "lightning cleans copper"
    CSTR x0, "minecraft:stone"
    bl _item_find
    mov w20, w0
    ADR x0, _lvl_main
    mov w1, w20
    mov w2, #3
    mov w3, #95
    mov w4, #3
    mov w5, #DU
    mov w6, #DD
    CKCALL _place_dir
    IS 3, 95, 3, "stone", "placed without a player"
9:  CSTR x0, "blklevel"
    bl _t_done
    LEAVE
