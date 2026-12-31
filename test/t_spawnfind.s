; spawnfind.s: PlayerSpawnFinder over chunks built here. The expected places are Horizon's own tests in
; horizon-client/src/world_spawn.rs (441 columns once each around 100, -40 and then the suggestion; land at 70 gives 71, water
; none) and hand arithmetic from fixup_height.
;   tools/t.sh spawnfind <MODS without main>       SKIP without build/pack
.include "test.inc"
.include "parity.inc"
.set SX, 100
.set SZ, -40
.set R, 10                      ; the rule's default, gamerules.rs
.set CX0, 5                     ; the chunks of x 90..110 and z -50..-30
.set CX1, 6
.set CZ0, -4
.set CZ1, -2
.macro LDW r, s                 ; clobbers x16
    adrp x16, \s@PAGE
    ldr w\r, [x16, \s@PAGEOFF]
.endm
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,sf,64,4
.zerofill __DATA,__bss,stone,4,2
.zerofill __DATA,__bss,water,4,2
.section __DATA,__data
.p2align 3
spawn: .double 100.0, 70.0, -40.0
.text

; state(w0 CS_*): of the six chunks the search may reach; the missing ones are made
state:
    ENTER
    mov w22, w0
    mov w19, #CX0
1:  mov w20, #CZ0
2:  mov w0, w19
    mov w1, w20
    bl _world_get_chunk
    cbnz x0, 3f
    mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    str w22, [x0, #CH_STATE]
    bl _world_insert
    mov x0, x21
3:  str w22, [x0, #CH_STATE]
    add w20, w20, #1
    cmp w20, #CZ1
    b.le 2b
    add w19, w19, #1
    cmp w19, #CX1
    b.le 1b
    LEAVE

; fill(w0 y, w1 state): that layer of every column of the search
fill:
    ENTER
    mov w21, w0
    mov w22, w1
    mov w0, #CS_GENERATED
    bl state
    mov w19, #SX-R
1:  mov w20, #SZ-R
2:  mov w0, w19
    mov w1, w21
    mov w2, w20
    mov w3, w22
    bl _world_set_block
    add w20, w20, #1
    cmp w20, #SZ+R
    b.le 2b
    add w19, w19, #1
    cmp w19, #SX+R
    b.le 1b
    mov w0, #CS_LIT
    bl state
    LEAVE

; find() -> w0 as _spf_step, with the test's own search. The player stands nowhere before
find:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, pl
    fmov d0, #-1.0
    stp d0, d0, [x0, #PL_POS]
    str d0, [x0, #PL_POS+16]
    ADR x1, spawn
    ADR x2, sf
    CKCALL _spf_step
    ldp x29, x30, [sp], #16
    ret

; at(w0 x, w1 y, w2 z) -> w0 1: the player's feet are in the middle of that block's floor, and were a tick ago
at:
    ADR x9, pl
    fmov d3, #0.5
    scvtf d0, w0
    fadd d0, d0, d3
    scvtf d1, w1
    scvtf d2, w2
    fadd d2, d2, d3
    ldp d4, d5, [x9, #PL_POS]
    ldr d6, [x9, #PL_POS+16]
    fcmp d0, d4
    fccmp d1, d5, #0, eq
    fccmp d2, d6, #0, eq
    ldp d4, d5, [x9, #PL_PREV]
    ldr d6, [x9, #PL_PREV+16]
    fccmp d0, d4, #0, eq
    fccmp d1, d5, #0, eq
    fccmp d2, d6, #0, eq
    cset w0, eq
    ret

FN _main
    ENTER 16
    mov w0, #60
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "spawnfind: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    bl _blk_init
    bl _jm_init
    bl _ent_init                            ; the boxes the search asks for
    bl _bd_reset                            ; vanilla's border, far away
    CSTR x0, "minecraft:stone"
    bl _st_find
    ADR x9, stone
    str w0, [x9]
    CSTR x0, "minecraft:water"
    bl _st_find
    ADR x9, water
    str w0, [x9]
    ADR x9, _spf_radius
    ldr w0, [x9]
    cmp w0, #R
    cset w0, eq
    CHECK "the rule's default is 10", xzr

    ; ---- a chunk that is not there: it is asked for, by the place of the player
    bl find
    cmp w0, #0
    cset w0, eq
    CHECK "no chunk, no place yet", xzr
    ADR x9, pl
    ldr d0, [x9, #PL_POS]
    fcvtms w9, d0
    sub w9, w9, #SX-R
    cmp w9, #2*R
    cset w0, ls
    CHECK "the player waits in a column of the search", xzr
    ADR x9, sf
    ldr w19, [x9, #32]                      ; SF_NEXT
    bl find
    ADR x9, sf
    ldr w9, [x9, #32]
    cmp w9, w19
    cset w0, eq
    CHECK "and that column is not passed over", xzr
    ADR x9, sf
    str wzr, [x9]

    ; ---- one block of stone in the air, in each column in turn: only a search that visits all of them finds it each time
    mov w0, #CS_LIT
    bl state
    mov w25, #0                             ; bad ones
    mov w26, #0                             ; the most columns a search took
    mov w19, #SX-R
2:  mov w20, #SZ-R
3:  mov w0, w19
    mov w1, #64
    mov w2, w20
    LDW 3, stone
    bl _world_set_block
    mov w0, #CS_LIT                         ; whatever a changed block did to it
    bl state
    bl find
    mov w21, w0
    mov w0, w19
    mov w1, #65
    mov w2, w20
    bl at
    and w0, w0, w21
    eor w0, w0, #1
    add w25, w25, w0
    ADR x9, sf
    ldr w9, [x9, #32]
    cmp w9, w26
    csel w26, w9, w26, hi
    mov w0, w19
    mov w1, #64
    mov w2, w20
    mov w3, #0
    bl _world_set_block
    add w20, w20, #1
    cmp w20, #SZ+R
    b.le 3b
    add w19, w19, #1
    cmp w19, #SX+R
    b.le 2b
    cmp w25, #0
    cset w0, eq
    CHECK "every one of the 441 columns is looked at", x25
    cmp w26, #441
    cset w0, ls
    CHECK "and none of them twice", x26

    ; ---- water everywhere: no column will do, so the spawn itself: at 61 in the water, up to 63
    mov w0, #59
    LDW 1, stone
    bl fill
    mov w19, #60
4:  mov w0, w19
    LDW 1, water
    bl fill
    add w19, w19, #1
    cmp w19, #63
    b.ne 4b
    ADR x9, spawn
    mov w10, #61
    scvtf d0, w10
    str d0, [x9, #8]
    bl find
    mov w21, w0
    mov w0, #SX
    mov w1, #63
    mov w2, #SZ
    bl at
    and w0, w0, w21
    CHECK "water: the spawn itself, above it", xzr
    ADR x9, sf
    ldr w9, [x9, #32]
    cmp w9, #441
    cset w0, eq
    CHECK "after all 441", x9

    ; ---- land at 70: the first column will do, on 71
    mov w0, #70
    LDW 1, stone
    bl fill
    bl find
    mov w21, w0
    ADR x9, pl
    ldr d0, [x9, #PL_POS+8]
    fcvtzs w9, d0
    cmp w9, #71
    ccmp w21, #1, #0, eq
    cset w0, eq
    CHECK "land at 70 gives 71", x9
    ADR x9, sf
    ldr w9, [x9, #32]
    cmp w9, #1
    cset w0, eq
    CHECK "in the first column", x9

    ; ---- the rule at 0: the spawn's own column. In adventure mode no column at all, but up out of the ground
    ADR x9, _spf_radius
    str wzr, [x9]
    bl find
    mov w21, w0
    mov w0, #SX
    mov w1, #71
    mov w2, #SZ
    bl at
    and w0, w0, w21
    CHECK "radius 0: the spawn's own column", xzr
    ADR x9, _spf_radius
    mov w10, #R
    str w10, [x9]
    ADR x9, pl
    mov w10, #GM_ADVENTURE
    str w10, [x9, #PL_MODE]
    ADR x9, spawn
    mov w10, #70
    scvtf d0, w10
    str d0, [x9, #8]
    bl find
    mov w21, w0
    mov w0, #SX
    mov w1, #71
    mov w2, #SZ
    bl at
    and w0, w0, w21
    CHECK "adventure: the spawn, up out of the stone", xzr
    ADR x9, sf
    ldr w9, [x9, #32]
    cmp w9, #0
    cset w0, eq
    CHECK "without a search", x9
    CSTR x0, "spawnfind"
    bl _t_done
    LEAVE
