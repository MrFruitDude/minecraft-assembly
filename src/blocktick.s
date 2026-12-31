; Block updates: Level.setBlock with its neighbour updates, updateShape of every class that has one, onPlace and
; affectNeighborsAfterRemoval of the classes without redstone, scheduled ticks and random ticks. Ported from
; reference/horizon crates/horizon-world/src/level/{update,shapes,hooks,tick,falling,growth,portal,creaking}.rs.
; Private functions (_bx_*) need x28 = _bx, see src/inc/blk.inc. What is missing: docs/PARITY-blocks.md.
.include "blk.inc"
.include "ge.inc"
.include "sculkweak.inc"
.text

; water's tick for a waterlogged block; a test that it can stay; a tick for its own block; super for shapes
.macro WLT
    mov x0, x19
    mov w1, w20
    bl _bx_wltick
.endm
.macro CANS lab
    mov x0, x19
    mov w1, w20
    bl _bx_survive
    cbnz w0, \lab
.endm
.macro TSELF n
    mov x0, x19
    mov w1, w20
    mov w2, #\n
    bl _bx_ltick
.endm
.macro SUPR name
    SUP \name
    b Lret
.endm
; the common ending: air when it cannot stay, else super. Label 1 is the way past the test.
.macro SOA name
    CANS 1f
    b LretA
1:  SUPR \name
.endm

; ================================================================ the updater (CollectingNeighborUpdater)
; Records of 48 bytes: u32 kind 0 shape, 1 simple, 2 full, 3 multi; u32 direction | moved | index;
; P; neighbour P; u32 neighbour state | state | skipped direction; u32 flags | block; u32 limit
.set MAXCHAIN, 1000000
.set UK_SHAPE, 0
.set UK_SIMPLE, 1
.set UK_FULL, 2
.set UK_MULTI, 3
.section __TEXT,__const
bt_order:  .byte DW, DE, DD, DU, DN, DS, 0xff, 0        ; NeighborUpdater.UPDATE_ORDER
bt_sorder: .byte DW, DE, DN, DS, DD, DU, 0xff, 0        ; BlockBehaviour.UPDATE_SHAPE_ORDER
.text
; bt_add(w0 kind, w1 second word, x2 P, x3 neighbour P, w4 state word, w5 flags word, w6 limit): addAndRun
bt_add:
    cbz w0, 2f                  ; ClientLevel tells only of shapes
    ADR x9, _bx_client
    ldr w9, [x9]
    cbz w9, 2f
    ret
2:
    ldr w9, [x28, #BX_CNT]
    add w10, w9, #1
    str w10, [x28, #BX_CNT]
    MOV32 w10, MAXCHAIN
    cmp w9, w10
    b.hs 1f                     ; too many: skipped
    mov w12, #BX_NSTK
    mov w13, #BX_STK
    cmp w9, #0
    mov w14, #BX_NADD
    mov w15, #BX_ADD
    csel w12, w12, w14, eq
    csel w13, w13, w15, eq
    ldr w10, [x28, x12]
    ldr x11, [x28, x13]
    mov w14, #48
    umaddl x11, w10, w14, x11
    stp w0, w1, [x11]
    stp x2, x3, [x11, #8]
    stp w4, w5, [x11, #24]
    str w6, [x11, #32]
    add w10, w10, #1
    str w10, [x28, x12]
1:  cbz w9, bt_run
    ret
bt_run:
    PRO
1:  ldr w9, [x28, #BX_NSTK]
    ldr w10, [x28, #BX_NADD]
    orr w11, w9, w10
    cbz w11, 9f
    ; what was added goes on the stack in reverse
    ldr x11, [x28, #BX_STK]
    ldr x12, [x28, #BX_ADD]
    mov w13, #48
    umaddl x11, w9, w13, x11
    umaddl x12, w10, w13, x12
    add w9, w9, w10
    str w9, [x28, #BX_NSTK]
2:  cbz w10, 3f
    sub x12, x12, #48
    ldp q0, q1, [x12]
    ldr q2, [x12, #32]
    stp q0, q1, [x11]
    str q2, [x11, #32]
    add x11, x11, #48
    sub w10, w10, #1
    b 2b
3:  str wzr, [x28, #BX_NADD]
    ; the top one step at a time until it is done or something was added
4:  ldr w9, [x28, #BX_NSTK]
    cbz w9, 1b
    sub w9, w9, #1
    ldr x19, [x28, #BX_STK]
    mov w10, #48
    umaddl x19, w9, w10, x19
    ldp w0, w20, [x19]
    ldp x21, x22, [x19, #8]
    ldp w23, w24, [x19, #24]
    cmp w0, #UK_MULTI
    b.eq 7f
    cmp w0, #UK_SHAPE
    b.eq 5f
    cmp w0, #UK_FULL
    b.eq 41f
    GET x21
    mov w23, w0
    mov w20, #0
41: mov x0, x21
    mov w1, w23
    mov w2, w24
    mov w3, w20
    bl _bx_neighbor
    b 6f
5:  GET x21
    mov w25, w0
    tbz w24, #7, 51f            ; UPDATE_SKIP_SHAPE_UPDATE_ON_WIRE
    BEQB w25, redstone_wire, 6f
51: mov x0, x21
    mov w1, w25
    mov w2, w20
    mov x3, x22
    mov w4, w23
    bl _bx_shape
    mov w1, w25
    mov w2, w0
    mov x0, x21
    mov w3, w24
    ldr w4, [x19, #32]
    bl _bx_update_or_destroy
6:  ldr w9, [x28, #BX_NSTK]
    sub w9, w9, #1
    str w9, [x28, #BX_NSTK]
    b 1b
    ; one neighbour of a whole round
7:  ADR x25, bt_order
    ldrb w26, [x25, w20, uxtw]
    add w20, w20, #1
    ldrb w9, [x25, w20, uxtw]
    cmp w9, w23
    b.ne 71f
    cmp w9, #0xff
    cinc w20, w20, ne
71: str w20, [x19, #4]
    NB x22, x21, w26
    GET x22
    mov w1, w0
    mov x0, x22
    mov w2, w24
    mov w3, #0
    bl _bx_neighbor
    cmp w20, #6
    b.hs 6b
    ldr w9, [x28, #BX_NADD]
    cbz w9, 4b
    b 1b
9:  str wzr, [x28, #BX_NSTK]
    str wzr, [x28, #BX_NADD]
    str wzr, [x28, #BX_CNT]
    b Lret
; updateShape by class
FN _bx_shape
    DISP SHAPE

; _bx_upd(x0 P, w1 block): Level.updateNeighborsAt. _bx_updexc(x0 P, w1 block, w2 skipped direction)
FN _bx_upd
    mov w2, #0xfe
FN _bx_updexc
    mov w5, w1
    mov w4, w2
    mov x2, x0
    cmp w4, #DW                 ; first in the order
    cset w1, eq
    mov w0, #UK_MULTI
    b bt_add
; _bx_nchanged(x0 P, w1 block): Level.neighborChanged(pos, block). _bx_nfull(x0 P, w1 block, w2 state, w3 moved)
FN _bx_nchanged
    mov w5, w1
    mov x2, x0
    mov w0, #UK_SIMPLE
    b bt_add
FN _bx_nfull
    mov w5, w1
    mov w4, w2
    mov w1, w3
    mov x2, x0
    mov w0, #UK_FULL
    b bt_add
; _bx_nshapes(x0 P, w1 state, w2 flags, w3 limit): BlockState.updateNeighbourShapes
FN _bx_nshapes
    PRO
    ARGS
    ADR x24, bt_sorder
1:  ldrb w25, [x24], #1
    cmp w25, #0xff
    b.eq Lret
    NB x2, x19, w25
    mov x3, x19
    mov w4, w20
    mov w5, w21
    mov w6, w22
    eor w1, w25, #1
    mov w0, #UK_SHAPE
    bl bt_add
    b 1b
; _bx_nshape1(x0 P that hears, w1 direction from there, x2 P that changed, w3 its state, w4 flags, w5 limit)
FN _bx_nshape1
    mov w6, w5
    mov w5, w4
    mov w4, w3
    mov x3, x2
    mov x2, x0
    mov w0, #UK_SHAPE
    b bt_add
; _bx_fromshapes(x0 P, w1 state) -> w0 Block.updateFromNeighbourShapes
FN _bx_fromshapes
    PRO
    ARGS
    ADR x24, bt_sorder
1:  ldrb w25, [x24], #1
    cmp w25, #0xff
    b.eq LretS
    NB x22, x19, w25
    GET x22
    mov w4, w0
    mov x0, x19
    mov w1, w20
    mov w2, w25
    mov x3, x22
    bl _bx_shape
    mov w20, w0
    b 1b
; _bx_outsig(x0 P, w1 block): Level.updateNeighbourForOutputSignal
FN _bx_outsig
    PRO
    ARGS
    ADR x24, _bx_horiz
1:  ldrb w25, [x24], #1
    cmp w25, #0xff
    b.eq Lret
    NB x22, x19, w25
    mov x0, x22
    bl _bx_loaded
    cbz w0, 1b
    GET x22
    mov w23, w0
    BEQB w23, comparator, 2f
    mov x0, x22
    mov w1, w23
    bl _bx_conductor
    cbz w0, 1b
    NB x22, x22, w25
    GET x22
    mov w23, w0
    BNEB w23, comparator, 1b
2:  mov x0, x22
    mov w1, w20
    mov w2, w23
    mov w3, #0
    bl _bx_nfull
    b 1b

; ================================================================ Level.setBlock
; _bx_set3(x0 P, w1 state): setBlockAndUpdate. _bx_set(x0 P, w1 state, w2 flags). _bx_setl(.., w3 limit) -> w0 1/0
FN _bx_set3
    mov w2, #3
FN _bx_set
    mov w3, #512
FN _bx_setl
    PRO
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _bx_inworld
    cbz w0, Lret0
    mov x0, x19
    bl _bx_loaded
    cbz w0, Lret0
    ; LevelChunk.setBlockState
    GET x19
    mov w23, w0                 ; old
    cmp w23, w20
    b.eq Lret0
    BLKOF w24, w23
    BLKOF w25, w20
    cmp w24, w25
    b.eq 2f
    NBLK w9, comparator
    cmp w24, w9
    b.ne 1f
    mov x0, x19
    bl _bx_cmpdrop
1:  NBLK w9, moving_piston
    cmp w24, w9
    b.eq 2f
    BNSF w23, SF_BLOCKENT, 2f
    mov w0, w23
    mov w1, w20
    bl bt_keepsbe
    cbnz w0, 2f
    ADR x9, _bx_client
    ldr w9, [x9]
    cbnz w9, 2f
    FXP SPILL, 2f
    mov x9, x16
    UNP x19
    mov w4, w23
    ubfx w5, w21, #8, #1        ; UPDATE_SKIP_BLOCK_ENTITY_SIDEEFFECTS
    eor w5, w5, #1
    ldr x0, [x28, #BX_LVL]
    blr x9
    mov w27, w0
    b 3f
2:  mov w27, #0
3:  UNP x19
    mov w4, w20
    mov w5, w21
    ldr x0, [x28, #BX_LVL]
    bl _lvl_raw_set
    TBNZ w0, #31, Lret0
    cmp w24, w25
    b.eq 5f
    NBLK w9, moving_piston
    cmp w24, w9
    b.ne 4f
    mov x0, x19
    bl _bx_piston_gone
4:  cbz w27, 5f                 ; JukeboxBlockEntity.onSongChanged
    mov x0, x19
    mov w1, w24
    bl _bx_upd
    sub w27, w27, #1
    b 4b
5:  ubfx w26, w21, #6, #1       ; moved by a piston
    ADR x9, _bx_client
    ldr w9, [x9]
    cbnz w9, 8f                 ; onPlace and affectNeighborsAfterRemoval are the server's
    cmp w24, w25
    b.ne 6f
    BNISA w20, BaseRail, 7f
6:  tst w21, #1
    ccmp w26, #0, #0, eq
    b.eq 7f
    mov x0, x19
    mov w1, w23
    mov w2, w26
    bl _bx_removed
7:  GET x19
    BLKOF w9, w0
    cmp w9, w25
    b.ne Lret0
    tbnz w21, #9, 8f            ; UPDATE_SKIP_ON_PLACE
    mov x0, x19
    mov w1, w20
    mov w2, w23
    mov w3, w26
    bl _bx_onplace
8:  ; Level.setBlock
    GET x19
    cmp w0, w20
    b.ne Lret1
    tbz w21, #0, 9f
    mov x0, x19
    mov w1, w24
    bl _bx_upd
    STREC x9, w20
    ldrb w9, [x9, #ST_XBITS]
    tbz w9, #2, 9f
    mov x0, x19
    mov w1, w25
    bl _bx_outsig
9:  tbnz w21, #4, 10f           ; UPDATE_KNOWN_SHAPE
    cmp w22, #0
    b.le 10f
    and w21, w21, #~32          ; not the neighbour and drop suppression flags
    and w21, w21, #~1
    sub w22, w22, #1
    mov x0, x19
    mov w1, w23
    mov w2, w21
    mov w3, w22
    bl bt_indirect
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _bx_nshapes
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl bt_indirect
10: ADR x9, _bx_client
    ldr w9, [x9]
    cbnz w9, Lret1
    FXP STATECHANGE, Lret1
    mov x9, x16
    UNP x19
    mov w4, w23
    mov w5, w20
    ldr x0, [x28, #BX_LVL]
    blr x9
    b Lret1
; updateIndirectNeighbourShapes: only redstone wire has any
bt_indirect:
    BNEB w1, redstone_wire, 1f
    b _bx_wire_indirect
1:  ret
; _bx_wallcoverat(x0 P, w1 state) -> bits as _bx_wallcover, with the column's sideways offset of bamboo and the
; speleothems, whose shapes are one box each (level/query.rs shape_info_at, horizon-items blocks.rs column_offset,
; horizon-core random/positional.rs position_seed).
FN _bx_wallcoverat
    mov w9, w1
    FLGS w8, w9
    tst w8, #SF_OFFSET
    b.ne 1f
    mov w0, w9
    b _bx_wallcover
1:  PRO
    mov x19, x0
    mov w20, w9
    mov w21, #0
    BNISA w20, Speleothem, 2f
    mov w21, #1
2:  UNP x19
    mov w9, w20
    MOV32 w10, 3129871          ; the seed of (x, 0, z)
    mul w10, w1, w10
    sxtw x10, w10
    MOV32 w11, 116129781
    sxtw x3, w3
    mul x11, x3, x11
    eor x10, x10, x11
    MOV32 w11, 42317861
    mul x12, x10, x10
    mul x12, x12, x11
    mov w11, #11
    madd x12, x10, x11, x12
    asr x12, x12, #16
    fmov d6, #0.125             ; the most it moves
    fmov d7, #0.25
    cmp w21, #0
    fcsel d6, d6, d7, ne
    fmov s16, #15.0
    fmov d17, #0.5
    fneg d7, d6
    and w10, w12, #15
    scvtf s4, w10
    fdiv s4, s4, s16
    fcvt d4, s4
    fsub d4, d4, d17
    fmul d4, d4, d17
    fmaxnm d4, d4, d7
    fminnm d4, d4, d6           ; along x
    ubfx w10, w12, #8, #4
    scvtf s5, w10
    fdiv s5, s5, s16
    fcvt d5, s5
    fsub d5, d5, d17
    fmul d5, d5, d17
    fmaxnm d5, d5, d7
    fminnm d5, d5, d6           ; along z
    STREC x3, w9
    ldrh w3, [x3, #ST_COLL]
    ldr x4, [x28, #BX_SH]
    add x4, x4, x3, lsl #3
    ldp w5, w6, [x4]
    cbz w6, 9f
    ldr x4, [x28, #BX_BOX]
    mov w6, #48
    umaddl x4, w5, w6, x4
    ADR x5, bt_covertests
    ldr d20, [x5, #160]         ; 1e-7
    ldr d0, [x4, #8]
    fcmp d0, d20
    b.gt 9f                     ; it hangs: nothing touches the wall
    ldr d0, [x4]
    ldr d1, [x4, #16]
    ldr d2, [x4, #24]
    ldr d3, [x4, #40]
    fadd d0, d0, d4
    fadd d2, d2, d4
    fadd d1, d1, d5
    fadd d3, d3, d5
    fsub d0, d0, d20
    fsub d1, d1, d20
    fadd d2, d2, d20
    fadd d3, d3, d20
    mov w0, #0
    mov w1, #0
3:  ldp d16, d17, [x5], #16
    ldp d18, d19, [x5], #16
    fcmp d0, d16
    b.gt 4f
    fcmp d1, d17
    b.gt 4f
    fcmp d2, d18
    b.lt 4f
    fcmp d3, d19
    b.lt 4f
    mov w2, #1
    lsl w2, w2, w1
    orr w0, w0, w2
4:  add w1, w1, #1
    cmp w1, #5
    b.lo 3b
    b Lret
9:  b Lret0
.section __TEXT,__const
.p2align 3
bt_covertests:                  ; x0, z0, x1, z1: post, north, east, south, west (level/data.rs analyse_shape)
    .double 0.4375, 0.4375, 0.5625, 0.5625
    .double 0.4375, 0.0, 0.5625, 0.5625
    .double 0.4375, 0.4375, 1.0, 0.5625
    .double 0.4375, 0.4375, 0.5625, 1.0
    .double 0.0, 0.4375, 0.5625, 0.5625
    .double 1.0e-7
.text
; bt_keepsbe(w0 old, w1 new) -> 1 when the block entity stays (copper chests and golem statues that change)
bt_keepsbe:
    PRO
    mov w20, w0
    mov w21, w1
    BNTAG w20, copper_chests, 1f
    BTAG w21, copper_chests, Lret1
1:  BNTAG w20, copper_golem_statues, Lret0
    BTAG w21, copper_golem_statues, Lret1
    b Lret0

; _bx_remove(x0 P, w1 moved) -> w0: Level.removeBlock, leaving the fluid behind
FN _bx_remove
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _bx_get
    FLU w0, w0
    bl _bx_legacy
    mov w1, w0
    ldp x0, x2, [sp, #16]
    lsl w2, w2, #6
    orr w2, w2, #3
    ldp x29, x30, [sp], #32
    b _bx_set
; _bx_destroy(x0 P, w1 drop) -> w0: Level.destroyBlock. _bx_destroyl(.., w2 limit)
FN _bx_destroy
    mov w2, #512
FN _bx_destroyl
    PRO
    ARGS
    GET x19
    mov w22, w0
    BSF w22, SF_AIR, Lret0
    mov w0, w22
    mov w1, #C_StrawBed
    bl _bx_isa
    mov w1, #2001
    mov w2, #2014
    cmp w0, #0
    csel w1, w2, w1, ne
    mov x0, x19
    mov w2, w22
    bl _bx_levent
    cbz w20, 1f
    mov x0, x19
    mov w1, w22
    bl _bx_drop
1:  GET x19
    FLU w0, w0
    bl _bx_legacy
    mov w1, w0
    mov x0, x19
    mov w2, #3
    mov w3, w21
    bl _bx_setl
    cbz w0, Lret
    GEV0 x19, block_destroy, w22        ; a torch that loses its hold blames nobody
    b Lret1
; _bx_update_or_destroy(x0 P, w1 old, w2 new, w3 flags, w4 limit): Block.updateOrDestroy
FN _bx_update_or_destroy
    cmp w1, w2
    b.ne 1f
    ret
1:  BSF w2, SF_AIR, 2f
    mov w1, w2
    and w2, w3, #~32
    mov w3, w4
    b _bx_setl
2:  tst w3, #32
    cset w1, eq
    mov w2, w4
    b _bx_destroyl

; _blk_set(LVL*, w1 x, w2 y, w3 z, w4 state, w5 flags) -> w0 old state, or -1 when nothing changed: Level.setBlock.
; Slot 0 of _lvl_hooks. On a client's level only the state is stored.
FN _blk_set
    BXENTER
    ldr w7, [x0, #LVL_AUTH]
    cbz w7, 1f
    PK x19, w1, w2, w3
    mov w20, w4
    mov w21, w5
    GET x19
    mov w22, w0
    mov x0, x19
    mov w1, w20
    mov w2, w21
    bl _bx_set
    cmp w0, #0
    csinv w0, w22, wzr, ne
    LEAVE
1:  bl _lvl_raw_set
    LEAVE

; ================================================================ updateShape (level/shapes.rs)
.macro SHAPE name, cls:vararg
    ONF \name, SHAPE, \cls
.endm
SHAPE us_bed, AbstractBed
    GP w20, facing
    mov w24, w0
    GP w20, part
    cmp w0, #PART_HEAD
    cset w9, eq
    eor w24, w24, w9
    cmp w24, w21
    b.ne 1f
    SAMEB w23, w20
    b.ne LretA
    GP w20, part
    mov w24, w0
    GP w23, part
    cmp w0, w24
    b.eq LretA
    GP w23, occupied
    SP w20, occupied, w0
    b LretS
1:  SUPR us_bed
SHAPE us_crystal, AbstractCrystalCluster, AmethystCluster
    WLT
    GP w20, facing
    eor w0, w0, #1
    cmp w0, w21
    b.ne 1f
    SOA us_crystal
SHAPE us_shelfmush, ShelfMushroom
    GP w20, facing
    eor w0, w0, #1
    cmp w0, w21
    b.ne 1f
    SOA us_shelfmush
SHAPE us_attstem, AttachedStem
    BEH x24, w20
    ldrh w25, [x24, #BH_LINK]
    ldrh w26, [x24, #BH_LINK2]
    cbz w25, 1f
    BLKOF w9, w23
    add w9, w9, #1
    cmp w9, w25
    b.eq 2f
1:  GP w20, facing
    cmp w0, w21
    b.ne 2f
    cbz w26, 2f
    sub w26, w26, #1
    DEFB w20, w26
    SP w20, age, #7
    b LretS
2:  SUPR us_attstem
SHAPE us_bambsap, BambooSapling
    CANS 1f
    b LretA
1:  cmp w21, #DU
    b.ne 2f
    BNEB w23, bamboo, 2f
    DEFN w0, bamboo
    b Lret
2:  SUPR us_bambsap
SHAPE us_bamboo, BambooStalk
    CANS 1f
    TSELF 1
1:  cmp w21, #DU
    b.ne 2f
    BNEB w23, bamboo, 2f
    GP w23, age
    mov w24, w0
    GP w20, age
    cmp w24, w0
    b.le 2f
    mov w0, w20
    mov w1, #K_age
    bl _bx_cycle
    b Lret
2:  SUPR us_bamboo
SHAPE us_ondown, Banner, BasePressurePlate, BaseTorch, Cake, CandleCake, FlowerPot, StandingSign
    cmp w21, #DD
    b.ne 1f
    SOA us_ondown
SHAPE us_water, Barrier, BaseRail, Candle, Chain, Conduit, CopperGolemStatue, DecoratedPot, DriedGhast, EnderChest, HeavyCore, Light, LightningRod, MangroveRoots, SculkSensor, SculkShrieker, Shelf, Sign, Slab, SmallDripleaf, TrapDoor, WaterloggedTransparent
    WLT
    SUPR us_water
SHAPE us_coralbase, BaseCoralPlantType
    WLT
    cmp w21, #DD
    b.ne 1f
    SOA us_coralbase
SHAPE us_coralwall, BaseCoralWallFan
    WLT
    GP w20, facing
    eor w0, w0, #1
    cmp w0, w21
    b.ne LretS
    CANS LretS
    b LretA
SHAPE us_bell, Bell
    GP w20, attachment
    mov w24, w0
    mov w0, w20
    bl _bx_belldir
    eor w25, w0, #1             ; towards what it hangs on
    cmp w25, w21
    b.ne 1f
    cmp w24, #BELL_DOUBLE
    b.eq 1f
    CANS 1f
    b LretA
1:  GP w20, facing
    mov w26, w0
    eor w9, w0, w21             ; same axis when only bit 0 differs
    cmp w9, #1
    b.hi 3f
    cmp w24, #BELL_DOUBLE
    b.ne 2f
    ; Horizon asks for the neighbour's face in the direction of the update itself
    BSTUR w23, w21, 3f
    SP w20, attachment, #BELL_SINGLE
    eor w9, w21, #1
    SP w20, facing, w9
    b LretS
2:  cmp w24, #BELL_SINGLE
    b.ne 3f
    eor w9, w25, #1
    cmp w9, w21
    b.ne 3f
    BNSTUR w23, w26, 3f
    SP w20, attachment, #BELL_DOUBLE
    b LretS
3:  SUPR us_bell
SHAPE us_dripleaf, BigDripleaf
    cbnz w21, 1f
    CANS 1f
    b LretA
1:  WLT
    cmp w21, #DU
    b.ne 2f
    SAMEB w23, w20
    b.ne 2f
    NBLK w0, big_dripleaf_stem
    mov w1, w20
    bl _bx_like
    b Lret
2:  SUPR us_dripleaf
SHAPE us_dripstem, BigDripleafStem
    cmp w21, #DU
    b.hi 1f
    CANS 1f
    TSELF 1
1:  WLT
    SUPR us_dripstem
SHAPE us_brush, Brushable
    TSELF 2
    SUPR us_brush
SHAPE us_bubble, BubbleColumn
    mov x0, x19
    bl _bx_wtick
    mov x0, x19
    mov w1, w20
    bl _bx_survive
    cbz w0, 1f
    cbz w21, 1f
    cmp w21, #DU
    b.ne 2f
    SAMEB w23, w20
    b.eq 2f
    mov w0, w23
    bl _bx_canbubble
    cbz w0, 2f
1:  TSELF 5
2:  SUPR us_bubble
; _bx_canbubble(w0 state) -> 1 when a bubble column may take its place
FN _bx_canbubble
    PRO
    mov w20, w0
    BEQB w20, bubble_column, Lret1
    BNFTAG w20, bubble_column_can_occupy, Lret0
    BNISA w20, Liquid, Lret0
    FLU w9, w20
    lsr w9, w9, #8
    cmp w9, #8
    cset w0, eq
    b Lret
SHAPE us_cactus, Cactus, SugarCane
    CANS 1f
    TSELF 1
1:  SUPR us_cactus
SHAPE us_campfire, Campfire
    WLT
    cbnz w21, 1f
    mov w0, w23
    bl _bx_smoke
    SP w20, signal_fire, w0
    b LretS
1:  SUPR us_campfire
SHAPE us_any, Carpet, SnowLayer, Vegetation, Frogspawn
    SOA us_any
SHAPE us_pickle, SeaPickle
    CANS 1f
    b LretA
1:  WLT
    SUPR us_pickle
SHAPE us_onup, CeilingHangingSign, SporeBlossom
    cmp w21, #DU
    b.ne 1f
    SOA us_onup
SHAPE us_chest, Chest
    WLT
    mov w0, w20
    mov w1, w23
    bl _bx_chestcan
    cbz w0, 1f
    cmp w21, #DN
    b.lo 1f
    GP w20, type
    cmp w0, #CHEST_SINGLE
    b.ne 2f
    GP w23, type
    mov w24, w0
    cmp w24, #CHEST_SINGLE
    b.eq 2f
    GP w20, facing
    mov w25, w0
    GP w23, facing
    cmp w0, w25
    b.ne 2f
    mov w0, w23
    bl _bx_chestdir
    eor w0, w0, #1
    cmp w0, w21
    b.ne 2f
    mov w9, #CHEST_LEFT+CHEST_RIGHT
    sub w9, w9, w24
    SP w20, type, w9
    b LretS
1:  mov w0, w20
    bl _bx_chestdir
    cmp w0, w21
    b.ne 2f
    SP w20, type, #CHEST_SINGLE
    b LretS
2:  SUPR us_chest
SHAPE us_copperchest, CopperChest
    SUP us_copperchest
    mov w24, w0
    mov w0, w20
    mov w1, w23
    bl _bx_chestcan
    cbz w0, 1f
    GP w24, type
    cmp w0, #CHEST_SINGLE
    b.eq 1f
    mov w0, w24
    bl _bx_chestdir
    cmp w0, w21
    b.ne 1f
    BLKOF w0, w23
    mov w1, w24
    bl _bx_like
    b Lret
1:  mov w0, w24
    b Lret
; _bx_chestcan(w0 chest, w1 other state) -> ChestBlock.chestCanConnectTo. _bx_chestdir(w0) -> getConnectedDirection
FN _bx_chestcan
    PRO
    mov w20, w0
    mov w21, w1
    BISA w20, CopperChest, 1f
    SAMEB w20, w21
    cset w0, eq
    b Lret
1:  BNTAG w21, copper_chests, Lret0
    GP w21, type
    cmn w0, #1
    cset w0, ne
    b Lret
FN _bx_chestdir
    PRO
    mov w20, w0
    GP w20, facing
    mov w21, w0
    GP w20, type
    CW w9, w21
    CCW w10, w21
    cmp w0, #CHEST_LEFT
    csel w0, w9, w10, eq
    b Lret
SHAPE us_chflower, ChorusFlower
    cmp w21, #DU
    b.eq 1f
    CANS 1f
    TSELF 1
1:  SUPR us_chflower
SHAPE us_chplant, ChorusPlant
    CANS 1f
    TSELF 1
    SUPR us_chplant
1:  mov w2, #1
    SAMEB w23, w20
    b.eq 2f
    BEQB w23, chorus_flower, 2f
    mov w2, #0
    cbnz w21, 2f
    mov w0, w23
    mov w1, #T_supports_chorus_plant
    bl _bx_tag
    mov w2, w0
2:  mov w0, w20
    mov w1, w21
    bl _bx_dirset
    b Lret
SHAPE us_cocoa, Cocoa
    GP w20, facing
    cmp w0, w21
    b.ne 1f
    SOA us_cocoa
SHAPE us_comparator, Comparator
    cbnz w21, 1f
    mov x0, x22
    mov w1, w23
    bl _bx_rigidst
    cbz w0, LretA
1:  SUPR us_comparator
SHAPE us_repeater, Repeater
    cbnz w21, 1f
    mov x0, x22
    mov w1, w23
    bl _bx_rigidst
    cbz w0, LretA
1:  GP w20, facing
    eor w9, w0, w21
    cmp w9, #1
    b.ls 2f
    mov x0, x19
    mov w1, w20
    bl _bx_diode_locked
    SP w20, locked, w0
    b LretS
2:  SUPR us_repeater
SHAPE us_concrete, ConcretePowder
    mov x0, x19
    bl _bx_concwater
    cbz w0, 1f
    BEH x9, w20
    ldrh w9, [x9, #BH_LINK]
    cbz w9, LretS
    sub w9, w9, #1
    DEFB w0, w9
    b Lret
1:  SUPR us_concrete
SHAPE us_coral, Coral
    mov x0, x19
    bl _bx_coralscan
    cbnz w0, 1f
    mov w1, #40
    bl _bx_rand
    add w2, w0, #60
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
1:  SUPR us_coral
SHAPE us_coralfan, CoralFan, CoralPlant
    cbnz w21, 1f
    CANS 1f
    b LretA
1:  mov x0, x19
    mov w1, w20
    bl _bx_coraldie
    WLT
    SUPR us_coralfan
SHAPE us_coralwfan, CoralWallFan
    GP w20, facing
    eor w0, w0, #1
    cmp w0, w21
    b.ne 1f
    CANS 1f
    b LretA
1:  WLT
    mov x0, x19
    mov w1, w20
    bl _bx_coraldie
    SUPR us_coralwfan
; _bx_coraldie(x0 P, w1 state): BaseCoralPlantTypeBlock.tryScheduleDieTick
FN _bx_coraldie
    PRO
    ARGS
    BSF w20, SF_WATERLOGGED, Lret
    bl _bx_coralscan
    cbnz w0, Lret
    mov w1, #40
    bl _bx_rand
    add w2, w0, #60
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    b Lret
; _bx_coralscan(x0 P) -> 1 when any neighbour holds water
FN _bx_coralscan
    PRO
    mov x19, x0
    mov w21, #0
1:  GETN x19, w21
    BFTAG w0, water, Lret1
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    b Lret0
; _bx_concwater(x0 P) -> ConcretePowderBlock.touchesLiquid
FN _bx_concwater
    PRO
    mov x19, x0
    mov x20, x0                 ; the position asked first; it moves on as in vanilla
    mov w21, #0
1:  GET x20
    cbnz w21, 2f
    BNFTAG w0, water, 3f
2:  NB x20, x19, w21
    GET x20
    mov w22, w0
    BNFTAG w22, water, 3f
    eor w9, w21, #1
    BNSTUR w22, w9, Lret1
3:  add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    b Lret0
SHAPE us_heart, CreakingHeart
    TSELF 1
    SUPR us_heart
SHAPE us_door, Door
    GP w20, half
    mov w24, w0
    cmp w0, #HALF_LOWER
    cset w25, eq                ; lower
    cmp w21, #DU
    b.hi 1f
    cmp w25, w21                ; its other half is there: lower and up, or upper and down
    b.eq 3f
1:  cbz w25, 2f
    cbnz w21, 2f
    CANS 2f
    b LretA
2:  SUPR us_door
3:  BNISA w23, Door, LretA
    GP w23, half
    cmp w0, w24
    b.eq LretA
    SP w23, half, w24
    mov w0, w23
    b Lret
SHAPE us_double, DoublePlant
    GP w20, half
    mov w24, w0
    cmp w0, #HALF_LOWER
    cset w25, eq
    cmp w21, #DU
    b.hi 1f
    cmp w25, w21
    b.ne 1f
    SAMEB w23, w20
    b.ne LretA
    GP w23, half
    cmp w0, w24
    b.eq LretA
1:  cbz w25, 2f
    cbnz w21, 2f
    CANS 2f
    b LretA
2:  SUPR us_double
SHAPE us_pitcher, PitcherCrop
    GP w20, age
    cmp w0, #3
    b.lt 1f
    SUPR us_pitcher
1:  CANS LretS
    b LretA
SHAPE us_faceatt, FaceAttachedHorizontalDirectional
    mov w0, w20
    bl _bx_facedir
    eor w0, w0, #1
    cmp w0, w21
    b.ne 1f
    SOA us_faceatt
SHAPE us_lantern, Lantern
    WLT
    GP w20, hanging             ; hanging: looks up, else down
    cmp w0, w21
    b.ne 1f
    SOA us_lantern
SHAPE us_falling, Falling
    mov w0, w20
    mov w1, #C_DragonEgg
    bl _bx_isa
    mov w2, #2
    mov w9, #5
    cmp w0, #0
    csel w2, w9, w2, ne
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    SUPR us_falling
SHAPE us_farm, Farmland, Path
    cmp w21, #DU
    b.ne 1f
    CANS 1f
    TSELF 1
1:  SUPR us_farm
SHAPE us_fence, Fence
    WLT
    cmp w21, #DN
    b.lo 1f
    mov w0, w20
    mov w1, w23
    eor w2, w21, #1
    bl _bx_fenceconn
    mov w2, w0
    mov w0, w20
    mov w1, w21
    bl _bx_dirset
    b Lret
1:  SUPR us_fence
SHAPE us_bars, IronBars
    WLT
    cmp w21, #DN
    b.lo 1f
    mov w0, w23
    eor w1, w21, #1
    bl _bx_barsconn
    mov w2, w0
    mov w0, w20
    mov w1, w21
    bl _bx_dirset
    b Lret
1:  SUPR us_bars
; _bx_fenceconn(w0 fence, w1 neighbour state, w2 dir from it towards the fence) -> FenceBlock.connectsTo
FN _bx_fenceconn
    PRO
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w0, w21
    mov w1, w22
    bl bt_solidconn
    cbnz w0, Lret1
    BNTAG w21, fences, 1f
    mov w0, w21
    mov w1, #T_wooden_fences
    bl _bx_tag
    mov w23, w0
    mov w0, w20
    mov w1, #T_wooden_fences
    bl _bx_tag
    cmp w0, w23
    b.eq Lret1
1:  mov w0, w21
    mov w1, w22
    bl bt_gateconn
    b Lret
; bt_solidconn(w0 state, w1 dir) -> its face is sturdy and it is no exception
bt_solidconn:
    STREC x2, w0
    ldrb w2, [x2, #ST_STURDY]
    lsr w2, w2, w1
    tbz w2, #0, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _bx_exception
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret
; bt_gateconn(w0 state, w1 dir) -> a fence gate that stands across that direction
bt_gateconn:
    PRO
    mov w20, w0
    mov w21, w1
    BNISA w20, FenceGate, Lret0
    GP w20, facing
    CW w9, w21
    eor w0, w0, w9
    cmp w0, #1
    cset w0, ls
    b Lret
; _bx_barsconn(w0 neighbour state, w1 dir towards the bars) -> IronBarsBlock.attachsTo
FN _bx_barsconn
    PRO
    mov w21, w0
    bl bt_solidconn
    cbnz w0, Lret1
    BISA w21, IronBars, Lret1
    mov w0, w21
    mov w1, #T_walls
    bl _bx_tag
    b Lret
; _bx_wallconn(w0 neighbour state, w1 dir towards the wall) -> WallBlock.connectsTo
FN _bx_wallconn
    PRO
    mov w21, w0
    mov w22, w1
    BTAG w21, walls, Lret1
    mov w0, w21
    mov w1, w22
    bl bt_solidconn
    cbnz w0, Lret1
    BISA w21, IronBars, Lret1
    mov w0, w21
    mov w1, w22
    bl bt_gateconn
    b Lret
SHAPE us_gate, FenceGate
    GP w20, facing
    CW w9, w0
    eor w9, w9, w21
    cmp w9, #1
    b.hi 1f
    BTAG w23, walls, 2f
    eor w9, w21, #1
    GETN x19, w9
    mov w1, #T_walls
    bl _bx_tag
    b 3f
2:  mov w0, #1
3:  SP w20, in_wall, w0
    b LretS
1:  SUPR us_gate
SHAPE us_fire, Fire
    CANS 1f
    b LretA
1:  GP w20, age
    mov w24, w0
    mov x0, x19
    mov w1, w24
    bl _bx_fireage
    b Lret
SHAPE us_soulfire, SoulFire
    CANS 1f
    b LretA
1:  BLKOF w1, w20
    DEFB w0, w1
    b Lret
; _bx_fireage(x0 P, w1 age) -> FireBlock.getStateWithAge
FN _bx_fireage
    PRO
    mov w21, w1
    bl _bx_fireat
    mov w20, w0
    BNEB w20, fire, LretS
    SP w20, age, w21
    b LretS
; _bx_fireat(x0 P) -> BaseFireBlock.getState
FN _bx_fireat
    PRO
    mov x19, x0
    GETI x19, DD
    mov w21, w0
    BTAG w21, soul_fire_base_blocks, 3f
    DEFN w20, fire
    mov w0, w21
    bl _bx_odds
    cbnz w0, LretS
    BSTUR w21, #DU, LretS
    mov w22, #DU
1:  GETN x19, w22
    bl _bx_odds
    cmp w0, #0
    cset w2, ne
    mov w0, w20
    mov w1, w22
    bl _bx_dirset
    mov w20, w0
    add w22, w22, #1
    cmp w22, #6
    b.lo 1b
    b LretS
3:  DEFN w0, soul_fire
    b Lret
SHAPE us_plantbody, GrowingPlantBody
    BEH x24, w20
    ldrb w24, [x24, #BH_FLAGS]
    ubfx w25, w24, #BF_GROWDOWN, #1
    eor w25, w25, #1            ; direction it grows
    eor w9, w25, #1
    cmp w21, w9
    b.ne 1f
    CANS 1f
    TSELF 1
1:  cmp w21, w25
    b.ne 3f
    SAMEB w23, w20
    b.eq 3f
    mov w0, w20
    bl _bx_growpair
    mov w26, w0
    BLKOF w9, w23
    cmp w9, w26
    b.eq 3f
    mov w1, #25
    bl _bx_rand
    mov w27, w0
    DEFB w26, w26
    SP w26, age, w27
    BNISA w20, CaveVinesPlant, 2f
    GP w20, berries
    SP w26, berries, w0
2:  mov w0, w26
    b Lret
3:  tbz w24, #BF_FLUIDTICK, 4f
    mov x0, x19
    bl _bx_wtick
4:  SUPR us_plantbody
SHAPE us_planthead, GrowingPlantHead
    BEH x24, w20
    ldrb w24, [x24, #BH_FLAGS]
    ubfx w25, w24, #BF_GROWDOWN, #1
    eor w25, w25, #1
    mov w0, w20
    bl _bx_growpair
    mov w26, w1                 ; body
    eor w9, w25, #1
    cmp w21, w9
    b.ne 2f
    CANS 1f
    TSELF 1
    b 2f
1:  GETN x19, w25
    BLKOF w9, w0
    BLKOF w10, w20
    cmp w9, w10
    b.eq 5f
    cmp w9, w26
    b.eq 5f
2:  cmp w21, w25
    b.ne 3f
    BLKOF w9, w23
    BLKOF w10, w20
    cmp w9, w10
    b.eq 5f
    cmp w9, w26
    b.eq 5f
3:  tbz w24, #BF_FLUIDTICK, 4f
    mov x0, x19
    bl _bx_wtick
4:  SUPR us_planthead
5:  DEFB w26, w26
    BNISA w20, CaveVines, 6f
    GP w20, berries
    SP w26, berries, w0
6:  mov w0, w26
    b Lret
SHAPE us_moss, HangingMoss
    GETI x19, DU
    mov w24, w0
    mov w1, #DU
    bl _bx_attach
    cbnz w0, 1f
    SAMEB w24, w20
    b.eq 1f
    TSELF 1
1:  GETI x19, DD
    mov w24, w0
    SAMEB w24, w20
    cset w9, ne
    SP w20, tip, w9
    b LretS
SHAPE us_roots, HangingRoots
    cmp w21, #DU
    b.ne 1f
    CANS 1f
    b LretA
1:  WLT
    SUPR us_roots
SHAPE us_hugemush, HugeMushroom
    SAMEB w23, w20
    b.ne 1f
    mov w0, w20
    mov w1, w21
    mov w2, #0
    bl _bx_dirset
    b Lret
1:  SUPR us_hugemush
SHAPE us_jukebox, Jukebox
    NBI x24, x19, DU
    GET x24
    mov w25, w0
    mov w26, #0
    BNTAG w25, jukebox_containers, 1f
    BEH x9, w25
    ldrh w9, [x9, #BH_IFACE]
    tbz w9, #BI_CONTAINER, 1f
    mov w26, #1
    BNISA w25, Chest, 1f
    GP w25, type
    cmp w0, #CHEST_SINGLE
    cset w26, eq
1:  SP w20, playlist_mode, w26
    b LretS
SHAPE us_ladder, Ladder
    GP w20, facing
    eor w0, w0, #1
    cmp w0, w21
    b.ne 1f
    CANS 1f
    b LretA
1:  WLT
    SUPR us_ladder
SHAPE us_leaves, Leaves
    WLT
    mov w0, w23
    bl _bx_leafdist
    add w24, w0, #1
    GP w20, distance
    cmp w0, w24
    b.eq LretS
    TSELF 1
    b LretS
; _bx_leafdist(w0 state) -> LeavesBlock.getDistanceAt
FN _bx_leafdist
    PRO
    mov w20, w0
    BTAG w20, prevents_nearby_leaf_decay, Lret0
    GP w20, distance
    cmp w0, #0
    mov w9, #7
    csel w0, w9, w0, lt
    b Lret
SHAPE us_liquid, Liquid
    FLU w24, w20
    lsr w9, w24, #8
    cmp w9, #8
    b.eq 1f
    FLU w9, w23
    lsr w9, w9, #8
    cmp w9, #8
    b.ne 2f
1:  and w0, w24, #0xff
    bl _bx_fluiddelay
    mov w2, w0
    mov x0, x19
    and w1, w24, #0xff
    bl _bx_ftick
2:  cbnz w21, 3f
    BNFTAG w20, bubble_column_can_occupy, 3f
    FLU w9, w20
    lsr w9, w9, #8
    cmp w9, #8
    b.ne 3f
    mov x0, x19
    mov w1, w20
    mov w2, w23
    bl _bx_trybubble
3:  SUPR us_liquid
; _bx_trybubble(x0 P, w1 state, w2 state below): LiquidBlock.tryScheduleBubbleColumn
FN _bx_trybubble
    PRO
    ARGS
    BTAG w21, enables_bubble_column_drag_down, 1f
    BNTAG w21, enables_bubble_column_push_up, Lret
1:  TSELF 20
    b Lret
SHAPE us_propagule, MangrovePropagule
    WLT
    cmp w21, #DU
    b.ne 1f
    SOA us_propagule
SHAPE us_mossy, MossyCarpet
    CANS 1f
    b LretA
1:  mov w0, w20
    mov x1, x19
    mov w2, #0
    bl _bx_mossyupd
    mov w20, w0
    bl _bx_mossyfaces
    cbz w0, LretA
    b LretS
; _bx_mossyupd(w0 state, x1 P, w2 create sides) -> MossyCarpetBlock.getUpdatedState
FN _bx_mossyupd
    PRO
    mov x19, x1
    mov w20, w0
    mov w21, w2
    GP w20, bottom
    mov w22, w0                 ; base
    orr w21, w21, w0
    ADR x23, _bx_horiz
1:  ldrb w24, [x23], #1
    cmp w24, #0xff
    b.eq LretS
    GETN x19, w24
    mov w1, w24
    bl _bx_attach
    mov w25, #WALL_NONE
    cbz w0, 5f
    mov w25, #WALL_LOW
    cbnz w21, 2f
    mov w0, w20
    mov w1, w24
    bl _bx_dirval
    mov w25, w0
2:  cmp w25, #WALL_LOW
    b.ne 5f
    GETI x19, DU
    mov w26, w0
    SAMEB w26, w20
    b.ne 3f
    mov w0, w26
    mov w1, w24
    bl _bx_dirval
    cmp w0, #WALL_NONE
    b.eq 3f
    GP w26, bottom
    cmp w0, #1
    b.eq 3f
    mov w25, #WALL_TALL
3:  cbnz w22, 5f
    GETI x19, DD
    mov w26, w0
    SAMEB w26, w20
    b.ne 5f
    mov w0, w26
    mov w1, w24
    bl _bx_dirval
    cmp w0, #WALL_NONE
    csel w25, w0, w25, eq
5:  mov w0, w20
    mov w1, w24
    mov w2, w25
    bl _bx_dirset
    mov w20, w0
    b 1b
; _bx_mossyfaces(w0 state) -> MossyCarpetBlock.hasFaces
FN _bx_mossyfaces
    PRO
    mov w20, w0
    GP w20, bottom
    cmp w0, #1
    b.eq Lret1
    mov w21, #DN
1:  mov w0, w20
    mov w1, w21
    bl _bx_dirval
    cbnz w0, Lret1
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    b Lret0
SHAPE us_multiface, Multiface
    WLT
    mov w0, w20
    bl _bx_mfaces
    cbz w0, LretA
    mov w0, w20
    mov w1, w21
    bl _bx_dirbool
    cbz w0, LretS
    mov w0, w23
    mov w1, w21
    bl _bx_attach
    cbnz w0, LretS
    mov w0, w20
    mov w1, w21
    mov w2, #0
    bl _bx_dirset
    mov w20, w0
    bl _bx_mfaces
    cbz w0, LretA
    b LretS
; _bx_mfaces(w0 state) -> bits of its attached faces by direction
FN _bx_mfaces
    PRO
    mov w20, w0
    mov w21, #0
    mov w22, #0
1:  mov w0, w20
    mov w1, w21
    bl _bx_dirbool
    lsl w0, w0, w21
    orr w22, w22, w0
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    mov w0, w22
    b Lret
SHAPE us_pistonhead, PistonHead
    GP w20, facing
    eor w0, w0, #1
    cmp w0, w21
    b.ne 1f
    SOA us_pistonhead
SHAPE us_note, Note
    cmp w21, #DU
    b.hi 1f
    mov x0, x19
    mov w1, w20
    bl _bx_instrument
    b Lret
1:  SUPR us_note
; _bx_instrument(x0 P, w1 note block) -> NoteBlock.setInstrument
FN _bx_instrument
    PRO
    ARGS
    GETI x19, DU
    STREC x9, w0
    ldrb w21, [x9, #ST_INSTR]
    cmp w21, #20                ; heads sound from above
    b.hs 1f
    GETI x19, DD
    STREC x9, w0
    ldrb w21, [x9, #ST_INSTR]
    cmp w21, #20
    csel w21, wzr, w21, hs
1:  SP w20, instrument, w21
    b LretS
SHAPE us_observer, Observer
    GP w20, facing
    cmp w0, w21
    b.ne 1f
    GP w20, powered
    cmp w0, #1
    b.eq 1f
    mov x0, x19
    mov w1, w20
    bl _bx_observer_start
1:  SUPR us_observer
SHAPE us_walltorch, RedstoneWallTorch, WallTorch
    GP w20, facing
    eor w0, w0, #1
    cmp w0, w21
    b.ne LretS
    CANS LretS
    b LretA
SHAPE us_onwall, TripWireHook, WallBanner, WallSign
    GP w20, facing
    eor w0, w0, #1
    cmp w0, w21
    b.ne 1f
    SOA us_onwall
SHAPE us_scaffold, Scaffolding
    WLT
    TSELF 1
    b LretS
SHAPE us_seagrass, Seagrass
    SUP us_seagrass
    mov w20, w0
    BSF w20, SF_AIR, LretS
    mov x0, x19
    bl _bx_wtick
    b LretS
SHAPE us_snowy, Snowy
    cmp w21, #DU
    b.ne 1f
    mov w0, w23
    mov w1, #T_snow
    bl _bx_tag
    SP w20, snowy, w0
    b LretS
1:  SUPR us_snowy
SHAPE us_spel, Speleothem
    WLT
    cmp w21, #DU
    b.hi LretS
    GP w20, vertical_direction
    mov w24, w0
    cbnz w24, 1f
    mov x0, x19
    mov w1, w20
    bl _bx_hastick
    cbnz w0, LretS
1:  eor w9, w24, #1
    cmp w21, w9
    b.ne 2f
    CANS 2f
    mov w9, #1
    mov w2, #2
    cmp w24, #DD
    csel w2, w2, w9, eq
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    b LretS
2:  GP w20, thickness
    cmp w0, #THICK_MERGE
    cset w25, eq
    GET x19
    BLKOF w0, w0
    mov x1, x19
    mov w2, w24
    mov w3, w25
    bl _bx_spelthick
    SP w20, thickness, w0
    b LretS
; _bx_hastick(x0 P, w1 state) -> 1 when a tick of its block is queued. _bx_willtick: queued for this very tick
FN _bx_hastick
    ldr x16, [x28, #BX_GEN]
    cbnz x16, 1f
    BLKOF w4, w1
    UNP x0
    ldr x0, [x28, #BX_LVL]
    b _lvl_has_tick
1:  mov w0, #0                      ; not asked in world generation
    ret
FN _bx_willtick
    BLKOF w4, w1
    UNP x0
    ldr x0, [x28, #BX_LVL]
    b _lvl_will_tick
; _bx_spelthick(w0 block at P, x1 P, w2 tip direction, w3 keep merged) -> SpeleothemBlock.calculateThickness
FN _bx_spelthick
    PRO
    mov w20, w0
    mov x19, x1
    mov w21, w2
    mov w22, w3
    GETN x19, w21
    mov w23, w0                 ; in front of the tip
    mov w0, w23
    eor w1, w21, #1
    bl bt_spelwith
    cbz w0, 1f
    BLKOF w9, w23
    cmp w9, w20
    b.ne 1f
    cbnz w22, 4f
    GP w23, thickness
    cmp w0, #THICK_MERGE
    b.eq 4f
    b 5f
1:  mov w0, w23
    mov w1, w21
    bl bt_spelwith
    cbz w0, 5f
    GP w23, thickness
    cmp w0, #THICK_TIP
    b.eq 3f
    cmp w0, #THICK_MERGE
    b.eq 3f
    eor w9, w21, #1
    GETN x19, w9
    mov w1, w21
    bl bt_spelwith
    cmp w0, #0
    mov w0, #THICK_MIDDLE
    mov w9, #THICK_BASE
    csel w0, w0, w9, ne
    b Lret
3:  mov w0, #THICK_FRUSTUM
    b Lret
4:  mov w0, #THICK_MERGE
    b Lret
5:  mov w0, #THICK_TIP
    b Lret
; bt_spelwith(w0 state, w1 direction) -> a speleothem whose tip points there
bt_spelwith:
    PRO
    mov w20, w0
    mov w21, w1
    BNISA w20, Speleothem, Lret0
    BNTAG w20, speleothems, Lret0
    GP w20, vertical_direction
    cmp w0, w21
    cset w0, eq
    b Lret
SHAPE us_stair, Stair
    WLT
    cmp w21, #DN
    b.lo 1f
    mov w0, w20
    mov x1, x19
    bl _bx_stairs
    SP w20, shape, w0
    b LretS
1:  SUPR us_stair
; _bx_stairs(w0 state, x1 P) -> STAIR_ (StairBlock.getStairsShape)
FN _bx_stairs
    PRO
    mov w20, w0
    mov x19, x1
    GP w20, facing
    mov w21, w0
    GP w20, half
    mov w22, w0
    GETN x19, w21               ; behind
    mov w1, w21
    bl 5f
    tbnz w0, #31, 1f
    mov w23, w0
    eor w0, w0, #1
    bl 6f
    cbz w0, 1f
    CCW w9, w21
    cmp w23, w9
    mov w0, #STAIR_OUTER_LEFT
    cinc w0, w0, ne
    b Lret
1:  eor w9, w21, #1
    GETN x19, w9                ; in front
    bl 5f
    tbnz w0, #31, 2f
    mov w23, w0
    bl 6f
    cbz w0, 2f
    CCW w9, w21
    cmp w23, w9
    mov w0, #STAIR_INNER_LEFT
    cinc w0, w0, ne
    b Lret
2:  mov w0, #STAIR_STRAIGHT
    b Lret
    ; w0 state -> its facing when it is a stair of the same half that turns off to a side, else -1
5:  str x30, [sp, #-16]!
    mov w24, w0
    BNISA w24, Stair, 51f
    GP w24, half
    cmp w0, w22
    b.ne 51f
    GP w24, facing
    eor w9, w0, w21
    cmp w9, #1
    b.hi 52f
51: mov w0, #-1
52: ldr x30, [sp], #16
    ret
    ; w0 dir -> 1 unless the stair there runs like this one (canTakeShape)
6:  str x30, [sp, #-16]!
    GETN x19, w0
    mov w24, w0
    BNISA w24, Stair, 61f
    GP w24, facing
    cmp w0, w21
    b.ne 61f
    GP w24, half
    cmp w0, w22
    cset w0, ne
    b 62f
61: mov w0, #1
62: ldr x30, [sp], #16
    ret
SHAPE us_tripwire, TripWire
    cmp w21, #DN
    b.lo 1f
    mov w0, w23
    mov w1, w21
    bl _bx_tripconn
    mov w2, w0
    mov w0, w20
    mov w1, w21
    bl _bx_dirset
    b Lret
1:  SUPR us_tripwire
; _bx_tripconn(w0 neighbour state, w1 dir towards it) -> TripWireBlock.shouldConnectTo
FN _bx_tripconn
    PRO
    mov w20, w0
    mov w21, w1
    BEQB w20, tripwire, Lret1
    BNEB w20, tripwire_hook, Lret0
    GP w20, facing
    eor w0, w0, #1
    cmp w0, w21
    cset w0, eq
    b Lret
SHAPE us_vine, Vine
    cbz w21, 1f
    mov w0, w20
    mov x1, x19
    bl _bx_vineupd
    mov w20, w0
    bl _bx_vinefaces
    cbz w0, LretA
    b LretS
1:  SUPR us_vine
SHAPE us_wall, Wall
    WLT
    cbnz w21, 1f
    SUPR us_wall
1:  mov w0, w20
    bl bt_wallsides
    mov w24, w0
    cmp w21, #DU
    b.eq 3f
    ; the side that changed is asked again
    mov w0, w23
    eor w1, w21, #1
    bl _bx_wallconn
    ADR x9, bt_wallbit
    ldrb w9, [x9, w21, uxtw]
    bic w24, w24, w9
    cmp w0, #0
    csel w9, w9, wzr, ne
    orr w24, w24, w9
    NBI x22, x19, DU
    GET x22
    mov w23, w0
3:  mov w0, w20
    mov x1, x22
    mov w2, w23
    mov w3, w24
    bl _bx_wallshape
    b Lret
.section __TEXT,__const
bt_wallbit: .byte 0, 0, 1, 4, 8, 2, 0, 0        ; by direction: N 1, E 2, S 4, W 8
.text
; bt_wallsides(w0 wall) -> the sides it has
bt_wallsides:
    PRO
    mov w20, w0
    mov w21, #DN
    mov w22, #0
    ADR x23, bt_wallbit
1:  mov w0, w20
    mov w1, w21
    bl _bx_dirval
    ldrb w9, [x23, w21, uxtw]
    cmp w0, #WALL_NONE
    csel w9, w9, wzr, ne
    orr w22, w22, w9
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    mov w0, w22
    b Lret
; _bx_wallshape(w0 state, x1 P above, w2 state above, w3 sides) -> WallBlock.updateShape(level, state, topPos, ..)
FN _bx_wallshape
    PRO
    mov w20, w0
    mov x19, x1
    mov w21, w2
    mov w22, w3
    mov w23, #0x1f
    BTAG w21, wall_side_shape_override, 1f
    mov x0, x19
    mov w1, w21
    bl _bx_wallcoverat
    mov w23, w0                 ; bits post, n, e, s, w
1:  ADR x24, _bx_horiz
    mov w25, #0
    mov w27, #0                 ; two bits per side
2:  ldrb w1, [x24, w25, uxtw]
    lsr w9, w22, w25
    mov w2, #WALL_NONE
    tbz w9, #0, 3f
    lsr w9, w23, w25
    ubfx w9, w9, #1, #1
    mov w2, #WALL_LOW
    add w2, w2, w9
3:  lsl w9, w25, #1
    lsl w9, w2, w9
    orr w27, w27, w9
    mov w0, w20
    bl _bx_dirset
    mov w20, w0
    add w25, w25, #1
    cmp w25, #4
    b.lo 2b
    ; the post (shouldRaisePost)
    BNISA w21, Wall, 4f
    GP w21, up
    cmp w0, #1
    b.eq 8f
4:  ands w9, w22, #15
    b.eq 8f
    ubfx w10, w22, #2, #1       ; s
    and w11, w22, #1
    cmp w10, w11
    b.ne 8f
    ubfx w10, w22, #3, #1       ; w
    ubfx w11, w22, #1, #1
    cmp w10, w11
    b.ne 8f
    and w9, w27, w27, lsr #4    ; n and s, or e and w tall
    tbnz w9, #1, 7f
    tbnz w9, #3, 7f
    BTAG w21, wall_post_override, 8f
    tbnz w23, #0, 8f
7:  mov w9, #0
    b 9f
8:  mov w9, #1
9:  SP w20, up, w9
    b LretS
SHAPE us_wallhang, WallHangingSign
    GP w20, facing
    CW w9, w0
    eor w9, w9, w21
    cmp w9, #1
    b.hi 1f
    SOA us_wallhang
SHAPE us_sulfur, PotentSulfur
    mov w0, w20
    mov x1, x19
    bl _bx_sulfur
    mov w24, w0
    GP w24, potent_sulfur_state
    cmp w0, #SULFUR_DORMANT
    b.ne 1f
    GP w20, potent_sulfur_state
    cmp w0, #SULFUR_DORMANT
    b.eq 1f
    cmp w0, #SULFUR_ERUPTING
    b.eq 1f
    mov x0, x19
    mov w1, w24
    mov w2, #NF_SULFUR_RESET
    bl _bx_notify
1:  mov w0, w24
    b Lret
; _bx_sulfur(w0 state, x1 P) -> the state its surroundings give it
FN _bx_sulfur
    PRO
    mov w20, w0
    mov x19, x1
    mov w22, #SULFUR_DRY
    GETI x19, DU
    FLU w9, w0
    MOV32 w10, 0x0801           ; still water
    cmp w9, w10
    b.ne 4f
    GETI x19, DD
    mov w21, w0
    FLU w23, w21
    cbz w23, 1f
    lsr w9, w23, #8
    cmp w9, #8
    cset w23, ne                ; a flowing fluid: neither tag counts
1:  mov w22, #SULFUR_WET
    cbnz w23, 4f
    mov w22, #SULFUR_CONTINUOUS
    BTAG w21, causes_continuous_geyser_eruptions, 4f
    mov w22, #SULFUR_WET
    BNTAG w21, causes_periodic_geyser_eruptions, 4f
    GP w20, potent_sulfur_state
    cmp w0, #SULFUR_ERUPTING
    b.eq LretS
    mov w22, #SULFUR_DORMANT
4:  SP w20, potent_sulfur_state, w22
    b LretS
SHAPE us_portal, NetherPortal
    GP w20, axis
    mov w24, w0                 ; x 0, z 2
    cmp w21, #DU
    b.ls 1f
    lsr w9, w21, #1             ; 1 z, 2 x
    cmp w9, #1
    mov w9, #2
    csel w9, w9, wzr, eq
    cmp w9, w24
    b.ne 2f                     ; the other horizontal axis does not matter
1:  SAMEB w23, w20
    b.eq 2f
    mov x0, x19
    cmp w24, #0
    cset w1, eq
    bl _bx_portal
    cmp w0, #2
    b.ne LretA
2:  SUPR us_portal

; _bx_smoke(w0 state) -> CampfireBlock.isSmokeSource. _bx_heart(w0 state, x1 P) -> CreakingHeartBlock.updateState
FN _bx_smoke
    BLKOF w0, w0
    NBLK w1, hay_block
    cmp w0, w1
    cset w0, eq
    ret
FN _bx_heart
    PRO
    mov w20, w0
    mov x19, x1
    GP w20, creaking_heart_state
    cmp w0, #HEART_UPROOTED
    b.ne LretS
    mov w0, w20
    mov x1, x19
    bl _bx_heartlogs
    cbz w0, LretS
    bl _bx_creaktime
    add w9, w0, #HEART_DORMANT
    SP w20, creaking_heart_state, w9
    b LretS
; _bx_heartlogs(w0 heart, x1 P) -> 1 when pale oak logs of the same axis are at both ends
FN _bx_heartlogs
    PRO
    mov w20, w0
    mov x19, x1
    GP w20, axis
    mov w21, w0
    ADR x9, bt_axisdir
    ldrb w22, [x9, w21, uxtw]
    mov w23, #2
1:  GETN x19, w22
    mov w24, w0
    BNTAG w24, pale_oak_logs, Lret0
    GP w24, axis
    cmp w0, w21
    b.ne Lret0
    eor w22, w22, #1
    subs w23, w23, #1
    b.ne 1b
    b Lret1
; _bx_creaktime() -> 1 at the overworld's night, 12600 to 23400
FN _bx_creaktime
    ldr x9, [x28, #BX_LVL]
    ldr w10, [x9, #LVL_DIM]
    cbnz w10, 1f
    ldr x10, [x9, #LVL_DAYTIME]
    MOV32 w11, 24000
    sdiv x12, x10, x11
    msub x10, x12, x11, x10
    cmp x10, #0
    add x12, x10, x11
    csel x10, x12, x10, lt
    MOV32 w11, 12600
    sub x10, x10, x11
    MOV32 w11, 10801
    cmp x10, x11
    cset w0, lo
    ret
1:  mov w0, #0
    ret
.section __TEXT,__const
bt_axisdir: .byte DW, DD, DN, 0                 ; first direction of an axis
.text

; ================================================================ nether portals (level/portal.rs)
.set PO_AXIS, 0         ; u32 1 = x
.set PO_RIGHT, 4        ; u32 direction
.set PO_BL, 8           ; P of the bottom left block
.set PO_W, 16           ; i32
.set PO_H, 20           ; i32
.set PO_N, 24           ; i32 portal blocks inside
.globl _bx_po             ; the frame _bx_portal describes, for others to read
.zerofill __DATA,__bss,_bx_po,32,3
; bt_pempty(w0 state) -> air, fire or a portal block. bt_pframe(w0 state) -> obsidian
bt_pempty:
    PRO
    mov w20, w0
    BSF w20, SF_AIR, Lret1
    BTAG w20, fire, Lret1
    BLKOF w0, w20
    NBLK w1, nether_portal
    cmp w0, w1
    cset w0, eq
    b Lret
bt_pframe:
    mov w1, #T_nether_portal_frame
    b _bx_tag
; bt_step(x0 P, w1 dir, w2 n) -> x0 P moved n steps. Leaf, x16
bt_step:
    ldr x16, [x28, w1, uxtw #3]
    sxtw x2, w2
    madd x0, x16, x2, x0
    ret
; bt_pedge(x0 P, w1 dir) -> getDistanceUntilEdgeAboveFrame
bt_pedge:
    PRO
    mov x19, x0
    mov w21, w1
    mov w22, #0
1:  GET x19
    mov w20, w0
    bl bt_pempty
    cbnz w0, 2f
    mov w0, w20
    bl bt_pframe
    cmp w0, #0
    csel w0, w22, wzr, ne
    b Lret
2:  GETI x19, DD
    bl bt_pframe
    cbz w0, Lret0
    NB x19, x19, w21
    add w22, w22, #1
    cmp w22, #21
    b.ls 1b
    b Lret0
; _bx_portal(x0 P, w1 along x) -> w0 0 no portal, 1 valid frame, 2 valid and filled. _bx_po describes it.
; (PortalShape.findAnyShape)
FN _bx_portal
    PRO
    mov x19, x0
    ADR x20, _bx_po
    mov w9, #DS
    mov w10, #DW
    cmp w1, #0
    csel w21, w10, w9, ne       ; right
    stp w1, w21, [x20]
    str x0, [x20, #PO_BL]
    str xzr, [x20, #PO_W]
    str wzr, [x20, #PO_N]
    UNP x19
    ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DMINY]
    sub w23, w2, #21
    cmp w23, w9
    csel w23, w23, w9, gt       ; lowest y
    mov w24, w2
1:  cmp w24, w23
    b.le 2f
    GETI x19, DD
    bl bt_pempty
    cbz w0, 2f
    NBI x19, x19, DD
    sub w24, w24, #1
    b 1b
2:  mov x0, x19
    eor w1, w21, #1
    bl bt_pedge
    subs w2, w0, #1
    b.lt Lret0
    mov x0, x19
    eor w1, w21, #1
    bl bt_step
    mov x19, x0
    str x19, [x20, #PO_BL]
    mov w1, w21
    bl bt_pedge
    mov w22, w0                 ; width
    sub w9, w22, #2
    cmp w9, #19
    b.hi Lret0
    str w22, [x20, #PO_W]
    mov w23, #0                 ; height
    mov x24, x19                ; row
3:  cmp w23, #21
    b.hs 6f
    eor w9, w21, #1
    GETN x24, w9
    bl bt_pframe
    cbz w0, 6f
    mov x0, x24
    mov w1, w21
    mov w2, w22
    bl bt_step
    bl _bx_get
    bl bt_pframe
    cbz w0, 6f
    mov w25, #0
    mov x26, x24
4:  GET x26
    mov w27, w0
    bl bt_pempty
    cbz w0, 6f
    BNEB w27, nether_portal, 5f
    ldr w9, [x20, #PO_N]
    add w9, w9, #1
    str w9, [x20, #PO_N]
5:  NB x26, x26, w21
    add w25, w25, #1
    cmp w25, w22
    b.lo 4b
    NBI x24, x24, DU
    add w23, w23, #1
    b 3b
6:  cmp w23, #3
    b.lo Lret0
    mov w25, #0                 ; the top of the frame
7:  GET x24
    bl bt_pframe
    cbz w0, Lret0
    NB x24, x24, w21
    add w25, w25, #1
    cmp w25, w22
    b.lo 7b
    str w23, [x20, #PO_H]
    mul w9, w22, w23
    ldr w10, [x20, #PO_N]
    cmp w9, w10
    mov w0, #1
    cinc w0, w0, eq
    b Lret
; _bx_portal_empty(x0 P, w1 along x) -> w0 1 when an empty frame is around P on that axis or the other
FN _bx_portal_empty
    PRO
    mov x19, x0
    mov w20, w1
    mov w21, #2
1:  mov x0, x19
    mov w1, w20
    bl _bx_portal
    cbz w0, 2f
    ADR x9, _bx_po
    ldr w9, [x9, #PO_N]
    cbz w9, Lret1
2:  eor w20, w20, #1
    subs w21, w21, #1
    b.ne 1b
    b Lret0
; _bx_portal_fill(): puts portal blocks into the frame _bx_po (PortalShape.createPortalBlocks)
FN _bx_portal_fill
    PRO
    ADR x9, _bx_po
    ldp w22, w21, [x9]
    ldr x19, [x9, #PO_BL]
    ldp w23, w24, [x9, #PO_W]
    DEFN w20, nether_portal
    cmp w22, #0
    mov w9, #2
    csel w9, wzr, w9, ne
    SP w20, axis, w9
1:  mov x25, x19
    mov w26, #0
2:  mov x0, x25
    mov w1, w20
    mov w2, #18
    bl _bx_set
    NB x25, x25, w21
    add w26, w26, #1
    cmp w26, w23
    b.lo 2b
    NBI x19, x19, DU
    subs w24, w24, #1
    b.ne 1b
    b Lret

; ================================================================ helpers of the tick handlers
.macro SET3
    mov x0, x19
    mov w1, w20
    bl _bx_set3
.endm
.macro SETF f
    mov x0, x19
    mov w1, w20
    mov w2, #\f
    bl _bx_set
.endm
.macro RND n
    mov w1, #\n
    bl _bx_rand
.endm
.macro DESTROY drop
    mov x0, x19
    mov w1, #\drop
    bl _bx_destroy
.endm
.macro NOTIFY nf
    mov x0, x19
    mov w1, w20
    mov w2, #NF_\nf
    bl _bx_notify
.endm
; a sound with pitch base + nextFloat * spread
.macro SNDR snd, vol, base, spread
    bl _bx_randf
    LF s1, \spread
    fmul s0, s0, s1
    LF s1, \base
    fadd s1, s0, s1
    LF s0, \vol
    mov x0, x19
    mov w1, #SND_\snd
    bl _bx_sndv
.endm
; branch when the block at \xp is not air
.macro NEMPTY xp, lab
    GET \xp
    BNSF w0, SF_AIR, \lab
.endm
; _bx_wet() -> 1 when it rains in the level (Level.isRaining). _bx_rainat(x0 P) -> 1 when rain falls there
FN _bx_wet
    ldr x9, [x28, #BX_LVL]
    ldr s0, [x9, #LVL_RAIN]
    ldr s1, bt_02
    fcmp s0, s1
    cset w0, gt
    ret
.p2align 2
bt_02: .float 0.2
FN _bx_rainat
    FXP RAINAT, 1f
    mov x7, x16
    UNP x0
    ldr x0, [x28, #BX_LVL]
    br x7
1:  mov w0, #0
    ret
; _bx_dampen(w0 state) -> light dampening. _bx_blight(x0 P) -> block light
FN _bx_dampen
    STREC x9, w0
    ldrb w0, [x9, #ST_DAMP]
    ret
FN _bx_blight
    str x30, [sp, #-16]!
    UNP x0
    ldr x0, [x28, #BX_LVL]
    bl _lvl_light
    and w0, w0, #15
    ldr x30, [sp], #16
    ret
; _bx_evap() -> 1 where water evaporates
FN _bx_evap
    ldr x9, [x28, #BX_LVL]
    ldr w0, [x9, #LVL_FLAGS]
    ubfx w0, w0, #2, #1
    ret
; _bx_offs(x0 P, w1 dx, w2 dy, w3 dz) -> x0 P. Leaf, x16, x17
FN _bx_offs
    add x0, x0, w2, sxtw
    sxtw x16, w3
    add x0, x0, x16, lsl #12
    sxtw x16, w1
    add x0, x0, x16, lsl #38
    ret
; _bx_fall(x0 P, w1 state, s0 damage per block or -1): FallingBlockEntity.fall
FN _bx_fall
    PRO 16
    mov x19, x0
    mov w20, w1
    str s0, [sp]
    FLU w0, w20
    bl _bx_legacy
    mov w1, w0
    mov x0, x19
    bl _bx_set3
    SP w20, waterlogged, #0
    FXP FALL, Lret
    mov x9, x16
    UNP x19
    mov w4, w20
    ldr s0, [sp]
    ldr x0, [x28, #BX_LVL]
    blr x9
    b Lret
; _bx_tnt(x0 P) -> 1: TntBlock.prime
FN _bx_tnt
    PRO
    mov x19, x0
    mov w1, #GR_TNT
    bl _bx_rule
    cbz w0, Lret0
    bl _bx_randd
    ldr d1, bt_tau
    fmul d0, d0, d1
    FXP TNT, 1f
    mov x9, x16
    UNP x19
    ldr x0, [x28, #BX_LVL]
    blr x9
1:  mov x0, x19
    mov w1, #SND_entity_tnt_primed
    bl _bx_snd
    GEV0 x19, prime_fuse
    b Lret1
.p2align 3
bt_tau: .quad 0x401921fb60000000                ; (double)(float)(2 pi)
; _bx_melt(x0 P, w1 state): IceBlock.melt
FN _bx_melt
    PRO
    ARGS
    bl _bx_evap
    cbz w0, 1f
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    b Lret
1:  DEFN w1, water
    mov x0, x19
    bl _bx_set3
    mov x0, x19
    NBLK w1, water
    bl _bx_nchanged
    GEV x19, block_destroy
    b Lret
; _bx_tobase(x0 P, w1 state): farmland and paths become dirt (FarmBlock.turnToDirt)
FN _bx_tobase
    PRO
    ARGS
    NOTIFY PUSH_UP
    BEH x9, w20
    ldrh w9, [x9, #BH_LINK]
    NBLK w10, dirt
    cmp w9, #0
    sub w9, w9, #1
    csel w9, w9, w10, ne
    DEFB w20, w9
    SET3
    GEV x19, block_change
    b Lret

; ================================================================ onPlace (level/hooks.rs)
; w21 = old state, w22 = moved
.macro IFSAME lab
    SAMEB w20, w21
    b.eq \lab
.endm
ONF op_fire, ONPLACE, Fire
    bl bt_fireplaced
    RND 10
    add w2, w0, #30
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    b Lret
ONF op_basefire, ONPLACE, BaseFire
    bl bt_fireplaced
    b Lret
; BaseFireBlock.onPlace: light a portal, or go out. x19, w20, w21 as in the handlers
bt_fireplaced:
    str x30, [sp, #-16]!
    IFSAME 1f
    ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DIM]
    cmp w9, #1
    b.hi 2f
    mov x0, x19
    mov w1, #1
    bl _bx_portal_empty
    cbz w0, 2f
    bl _bx_portal_fill
    b 1f
2:  CANS 1f
    mov x0, x19
    mov w1, #0
    bl _bx_remove
1:  ldr x30, [sp], #16
    ret
ONF op_brush, ONPLACE, Brushable
    TSELF 2
    b Lret
ONF op_composter, ONPLACE, Composter
    GP w20, level
    cmp w0, #7
    b.ne Lret
    TSELF 20
    b Lret
ONF op_coral, ONPLACE, CoralFan, CoralPlant, CoralWallFan
    mov x0, x19
    mov w1, w20
    bl _bx_coraldie
    b Lret
ONF op_falling, ONPLACE, Falling
    mov w0, w20
    mov w1, #C_DragonEgg
    bl _bx_isa
    mov w2, #2
    mov w9, #5
    cmp w0, #0
    csel w2, w9, w2, ne
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    b Lret
ONF op_frogspawn, ONPLACE, Frogspawn
    RND 8400
    mov w9, #3600
    add w2, w0, w9
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    b Lret
ONF op_frosted, ONPLACE, FrostedIce
    RND 61
    add w2, w0, #60
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    b Lret
ONF op_scaffold, ONPLACE, Scaffolding
    TSELF 1
    b Lret
ONF op_liquid, ONPLACE, Liquid
    mov x0, x19
    mov w1, w20
    bl _bx_liquidchanged
    b Lret
ONF op_sulfur, ONPLACE, PotentSulfur
    GP w20, potent_sulfur_state
    mov w23, #SND_block_potent_sulfur_geyser_eruption
    cmp w0, #SULFUR_ERUPTING
    b.eq 1f
    mov w23, #SND_block_potent_sulfur_geyser_continuous_eruption
    cmp w0, #SULFUR_CONTINUOUS
    b.ne Lret
1:  mov x0, x19
    mov w1, w20
    mov w2, #0
    mov w3, #0
    bl _bx_bevent
    mov x0, x19
    mov w1, w23
    bl _bx_snd
    GEV x19, block_activate
    b Lret
; _bx_bevent(x0 P, w1 state, w2 a, w3 b): Level.blockEvent
FN _bx_bevent
    BLKOF w4, w1
    mov w5, w2
    mov w6, w3
    UNP x0
    ldr x0, [x28, #BX_LVL]
    b _lvl_block_event
ONF op_pumpkin, ONPLACE, CarvedPumpkin
    IFSAME Lret
    NOTIFY GOLEM
    b Lret
ONF op_sniffer, ONPLACE, SnifferEgg
    GETI x19, DD
    mov w1, #T_sniffer_egg_hatch_boost
    bl _bx_tag
    mov w23, #8000
    cbz w0, 1f
    mov w23, #4000
    mov x0, x19
    mov w1, #3009
    mov w2, #0
    bl _bx_levent
1:  GEV x19, block_place
    RND 300
    add w2, w0, w23
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    b Lret
; a sensor or target that arrives powered without its tick forgets the power
ONF op_forget, ONPLACE, SculkSensor, Target
    IFSAME Lret
    GP w20, power
    cmp w0, #0
    b.le Lret
    mov x0, x19
    mov w1, w20
    bl _bx_hastick
    cbnz w0, Lret
    SP w20, power, #0
    SETF 18
    b Lret
ONF op_sponge, ONPLACE, Sponge
    IFSAME Lret
    mov x0, x19
    bl bt_absorb
    b Lret
ONF op_wetsponge, ONPLACE, WetSponge
    bl _bx_evap
    cbz w0, Lret
    DEFN w1, sponge
    mov x0, x19
    bl _bx_set3
    mov x0, x19
    mov w1, #2009
    mov w2, #0
    bl _bx_levent
    bl _bx_randf
    LF s1, 0.2
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s1, s1, s0
    LF s0, 0.7
    fmul s1, s1, s0
    fmov s0, #1.0
    mov x0, x19
    mov w1, #SND_block_wet_sponge_dries
    bl _bx_sndv
    b Lret
ONF op_tnt, ONPLACE, Tnt
    IFSAME Lret
    mov x0, x19
    bl _bx_tntcheck
    b Lret
ONF op_turtle, ONPLACE, TurtleEgg
    GETI x19, DD
    BNTAG w0, sand, Lret
    mov x0, x19
    mov w1, #2012
    mov w2, #15
    bl _bx_levent
    b Lret

; SpongeBlock.tryAbsorbWater(x0 P)
.set SPQ, 400                   ; at most 65 accepted blocks add six each
bt_absorb:
    PRO
    sub sp, sp, #3, lsl #12     ; queue {P, depth} then visited P
    mov x19, x0
    mov x20, sp
    add x21, sp, #1, lsl #12
    add x21, x21, #SPQ*16-4096
    stp x19, xzr, [x20]
    mov w22, #0                 ; next
    mov w23, #1                 ; queued
    mov w24, #0                 ; visited
    mov w25, #0                 ; count
1:  cmp w22, w23
    b.hs 9f
    add x9, x20, w22, uxtw #4
    ldp x26, x27, [x9]
    add w22, w22, #1
    mov w10, #0
2:  cmp w10, w24
    b.hs 3f
    ldr x9, [x21, w10, uxtw #3]
    cmp x9, x26
    b.eq 1b
    add w10, w10, #1
    b 2b
3:  str x26, [x21, w24, uxtw #3]
    add w24, w24, #1
    cmp x26, x19
    b.eq 6f
    GET x26
    str x27, [x21, #SPQ*8]
    mov w27, w0
    BNFTAG w27, water, 51f
    mov x0, x26
    mov w1, w27
    mov w2, #0
    bl _bx_pickup
    cbnz w0, 5f
    BISA w27, Liquid, 4f
    BEQB w27, kelp, 31f
    BEQB w27, kelp_plant, 31f
    BEQB w27, seagrass, 31f
    BNEB w27, tall_seagrass, 51f
31: mov x0, x26
    mov w1, w27
    bl _bx_drop
4:  ldr w1, [x28, #BX_AIRST]
    mov x0, x26
    bl _bx_set3
5:  ldr x27, [x21, #SPQ*8]
6:  add w25, w25, #1
    cmp w25, #65
    b.hs 9f
    cmp w27, #6
    b.hs 1b
    mov w10, #0
7:  NB x9, x26, w10
    add x11, x20, w23, uxtw #4
    add w12, w27, #1
    stp x9, x12, [x11]
    add w23, w23, #1
    add w10, w10, #1
    cmp w10, #6
    b.lo 7b
    b 1b
51: b 1b
9:  cmp w25, #1
    b.ls Lret
    DEFN w1, wet_sponge
    mov x0, x19
    mov w2, #2
    bl _bx_set
    mov x0, x19
    mov w1, #SND_block_sponge_absorb
    bl _bx_snd
    b Lret

; ================================================================ affectNeighborsAfterRemoval. w21 = moved
ONF rm_output, REMOVED, AbstractFurnace, Barrel, BrewingStand, Chest, ChiseledBookShelf, Crafter, CreakingHeart, DecoratedPot, Dispenser, Hopper, Jukebox, ShulkerBox, CopperGolemStatue
    BLKOF w1, w20
    mov x0, x19
    bl _bx_outsig
    b Lret
ONF rm_sensor, REMOVED, SculkSensor
    GP w20, sculk_sensor_phase
    cmp w0, #PHASE_ACTIVE
    b.ne Lret
    bl bt_here_below
    b Lret
; x19, w20: neighbours of the block and of the one below hear about it
bt_here_below:
    str x30, [sp, #-16]!
    BLKOF w1, w20
    mov x0, x19
    bl _bx_upd
    BLKOF w1, w20
    NBI x0, x19, DD
    bl _bx_upd
    ldr x30, [sp], #16
    ret

; ================================================================ neighborChanged. w21 = the block that changed
ONF nb_dripleaf, NEIGHBOR, BigDripleaf
    mov x0, x19
    bl _bx_hassig
    cbz w0, Lret
    bl bt_untilt
    b Lret
bt_untilt:                      ; BigDripleafBlock.resetTilt; x19, w20
    str x30, [sp, #-16]!
    mov w0, w20
    mov w1, #K_tilt
    mov w2, #TILT_NONE
    bl _bx_pset
    mov w1, w0
    mov x0, x19
    mov w2, #2
    bl _bx_set
    GP w20, tilt
    cmp w0, #TILT_NONE
    b.eq 1f
    GEV x19, block_change
    SNDR block_big_dripleaf_tilt_up, 1.0, 0.8, 0.4
1:  ldr x30, [sp], #16
    ret
ONF nb_command, NEIGHBOR, Command
    mov x0, x19
    bl _bx_hassig
    mov w22, w0
    FXP CMDPOWER, Lret
    mov x9, x16
    UNP x19
    mov w4, w22
    ldr x0, [x28, #BX_LVL]
    blr x9
    cbnz w0, Lret               ; no entity, powered before or automatic
    cbz w22, Lret
    BEQB w20, chain_command_block, Lret
    TSELF 1
    b Lret
ONF nb_structure, NEIGHBOR, Structure
    NOTIFY STRUCTURE
    b Lret
ONF ev_structure, EVENT, Structure
    NOTIFY STRUCTURE_GO
    b Lret                          ; an event of ours only: Horizon sends its clients none
ONF nb_test, NEIGHBOR, Test
    NOTIFY TEST
    b Lret
ONF nb_frosted, NEIGHBOR, FrostedIce
    DEFB w9, w21
    BNISA w9, FrostedIce, Lret
    mov x0, x19
    mov w1, #2
    mov w2, #0
    bl bt_fewer
    cbz w0, Lret
    mov x0, x19
    mov w1, w20
    bl _bx_melt
    b Lret
; bt_fewer(x0 P, w1 limit) -> 1 when fewer neighbours than that are frosted ice
bt_fewer:
    PRO
    mov x19, x0
    mov w21, w1
    mov w22, #0
1:  GETN x19, w22
    BNISA w0, FrostedIce, 2f
    subs w21, w21, #1
    b.eq Lret0
2:  add w22, w22, #1
    cmp w22, #6
    b.lo 1b
    b Lret1
ONF nb_jukebox, NEIGHBOR, Jukebox
    mov x0, x19
    mov w1, w20
    mov w2, #0
    mov x3, #0
    mov w4, #0
    bl us_jukebox
    cmp w0, w20
    b.eq Lret
    mov w1, w0
    mov x0, x19
    mov w2, #2
    bl _bx_set
    b Lret
ONF nb_liquid, NEIGHBOR, Liquid
    mov x0, x19
    mov w1, w20
    bl _bx_liquidchanged
    b Lret
ONF nb_sponge, NEIGHBOR, Sponge
    mov x0, x19
    bl bt_absorb
    b Lret
ONF nb_tnt, NEIGHBOR, Tnt
    mov x0, x19
    bl _bx_tntcheck
    b Lret
; _bx_tntcheck(x0 P): a powered TNT goes off
FN _bx_tntcheck
    PRO
    mov x19, x0
    bl _bx_hassig
    cbz w0, Lret
    mov x0, x19
    bl _bx_tnt
    cbz w0, Lret
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    b Lret

; ================================================================ scheduled ticks (level/tick.rs tick_block)
.macro TICKS name, cls:vararg
    ONF \name, TICK, \cls
.endm
TICKS tk_support, BambooStalk, BigDripleafStem, Cactus, ChorusFlower, ChorusPlant, GrowingPlant, SugarCane
    CANS Lret
    DESTROY 1
    b Lret
TICKS tk_moss, HangingMoss
    GETI x19, DU
    mov w24, w0
    mov w1, #DU
    bl _bx_attach
    cbnz w0, Lret
    SAMEB w24, w20
    b.eq Lret
    DESTROY 1
    b Lret
TICKS tk_dripleaf, BigDripleaf
    GP w20, tilt
    mov w24, w0
    mov x0, x19
    bl _bx_hassig
    cbnz w0, 1f
    mov w23, #10
    mov w2, #TILT_PARTIAL
    cmp w24, #TILT_UNSTABLE
    b.eq 2f
    mov w23, #100
    mov w2, #TILT_FULL
    cmp w24, #TILT_PARTIAL
    b.eq 2f
    cmp w24, #TILT_FULL
    b.ne Lret
1:  bl bt_untilt
    b Lret
2:  mov w0, w20
    mov w1, #K_tilt
    bl _bx_pset
    mov w1, w0
    mov x0, x19
    mov w2, #2
    bl _bx_set
    GEV x19, block_change
    SNDR block_big_dripleaf_tilt_down, 1.0, 0.8, 0.4
    mov x0, x19
    mov w1, w20
    mov w2, w23
    bl _bx_ltick
    b Lret
TICKS tk_bubble, BubbleColumn
    GETI x19, DD
    mov w2, w0
    mov x0, x19
    mov w1, w20
    bl _bx_bubbles
    b Lret
TICKS tk_liquid, Liquid
    BNFTAG w20, bubble_column_can_occupy, Lret
    FLU w9, w20
    lsr w9, w9, #8
    cmp w9, #8
    b.ne Lret
    GETI x19, DD
    mov w2, w0
    mov x0, x19
    mov w1, w20
    bl _bx_bubbles
    b Lret
; _bx_bubbles(x0 P, w1 state there, w2 state below): BubbleColumnBlock.updateColumn
FN _bx_bubbles
    PRO
    ARGS
    mov w0, w20
    bl _bx_canbubble
    cbz w0, Lret
    BEQB w21, bubble_column, 3f
    mov w22, #0
    BTAG w21, enables_bubble_column_push_up, 1f
    mov w22, #1
    BTAG w21, enables_bubble_column_drag_down, 1f
    mov w21, w20
    BNEB w20, bubble_column, 3f
    DEFN w21, water
    b 3f
1:  DEFN w21, bubble_column
    SP w21, drag, w22
3:  mov x0, x19
    mov w1, w21
    mov w2, #2
    bl _bx_set
4:  NBI x19, x19, DU
    GET x19
    bl _bx_canbubble
    cbz w0, Lret
    mov x0, x19
    mov w1, w21
    mov w2, #2
    bl _bx_set
    cbnz w0, 4b
    b Lret
TICKS tk_composter, Composter
    GP w20, level
    cmp w0, #7
    b.ne Lret
    SP w20, level, #8
    SET3
    mov x0, x19
    mov w1, #SND_block_composter_ready
    bl _bx_snd
    b Lret
TICKS tk_coral, Coral
    mov x0, x19
    bl _bx_coralscan
    cbnz w0, Lret
    BEH x9, w20
    ldrh w9, [x9, #BH_LINK]
    cbz w9, Lret
    sub w9, w9, #1
    DEFB w20, w9
    SETF 2
    b Lret
TICKS tk_coralplant, CoralFan, CoralPlant, CoralWallFan
    BSF w20, SF_WATERLOGGED, Lret
    mov x0, x19
    bl _bx_coralscan
    cbnz w0, Lret
    BEH x9, w20
    ldrh w9, [x9, #BH_LINK]
    cbz w9, Lret
    sub w9, w9, #1
    DEFB w24, w9
    SP w24, waterlogged, #0
    BNISA w20, CoralWallFan, 1f
    GP w20, facing
    SP w24, facing, w0
1:  mov w20, w24
    SETF 2
    b Lret
; w0 = openers before | now << 16, -1 without a container; x19
bt_recheck:
    FXP RECHECK, 1f
    mov x9, x16
    UNP x19
    ldr x0, [x28, #BX_LVL]
    br x9
1:  mov w0, #-1
    ret
TICKS tk_chest, Chest, EnderChest
    bl bt_recheck
    TBNZ w0, #31, Lret
    and w23, w0, #0xffff
    lsr w24, w0, #16
    mov x0, x19
    mov w1, w20
    mov w2, #1
    mov w3, w24
    bl _bx_bevent
    cmp w23, w24
    b.eq 1f
    BNISA w20, TrappedChest, 1f
    bl bt_here_below
1:  cbz w24, Lret
    TSELF 5
    b Lret
TICKS tk_barrel, Barrel
    bl bt_recheck
    TBNZ w0, #31, Lret
    and w23, w0, #0xffff
    lsr w24, w0, #16
    cmp w23, #0
    cset w9, ne
    cmp w24, #0
    cset w25, ne
    cmp w9, w25
    b.eq 1f
    bl _bx_randf
    LF s1, 0.1
    fmul s0, s0, s1
    LF s1, 0.9
    fadd s1, s0, s1
    fmov s0, #0.5
    cmp w25, #0
    mov w1, #SND_block_barrel_open
    mov w9, #SND_block_barrel_close
    csel w1, w1, w9, ne
    mov x0, x19
    bl _bx_sndv
    mov w0, w20
    mov w1, #K_open
    mov w2, w25
    bl _bx_pset
    mov w1, w0
    mov x0, x19
    bl _bx_set3
    mov w1, #GE_container_open
    mov w9, #GE_container_close
    cmp w25, #0
    csel w1, w1, w9, ne
    mov x0, x19
    mov w2, #-1
    bl _bx_ge
1:  cbz w24, Lret
    TSELF 5
    b Lret
TICKS tk_dispense, Dispenser, Crafter
    FXP DISPENSE, Lret
    mov x9, x16
    UNP x19
    mov w4, w20
    ldr x0, [x28, #BX_LVL]
    blr x9
    b Lret
TICKS tk_command, Command
    NOTIFY COMMAND
    b Lret
TICKS tk_test, Test
    NOTIFY TEST_TICK
    b Lret
TICKS tk_falling, Falling
    bl bt_overair
    cbz w0, Lret
    BISA w20, Anvil, 1f
    fmov s0, #-1.0
    b 2f
1:  fmov s0, #2.0
2:  mov x0, x19
    mov w1, w20
    bl _bx_fall
    b Lret
; -> 1 when the block at x19 can fall
bt_overair:
    str x30, [sp, #-16]!
    GETI x19, DD
    bl _bx_free
    cbz w0, 1f
    UNP x19
    ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DMINY]
    cmp w2, w9
    cset w0, ge
1:  ldr x30, [sp], #16
    ret
TICKS tk_brush, Brushable
    NOTIFY BRUSHABLE
    bl bt_overair
    cbz w0, Lret
    fmov s0, #-1.0
    mov x0, x19
    mov w1, w20
    bl _bx_fall
    b Lret
TICKS tk_farmland, Farmland
    CANS Lret
    mov x0, x19
    mov w1, w20
    bl _bx_tobase
    b Lret
TICKS tk_path, Path
    mov x0, x19
    mov w1, w20
    bl _bx_tobase
    b Lret
TICKS tk_frogspawn, Frogspawn
    CANS 1f
    DESTROY 0
    b Lret
1:  NOTIFY HATCH_FROGS
    DESTROY 0
    b Lret
TICKS tk_leaves, Leaves
    mov w21, #7
    mov w22, #0
1:  GETN x19, w22
    bl _bx_leafdist
    add w0, w0, #1
    cmp w0, w21
    csel w21, w0, w21, lt
    add w22, w22, #1
    cmp w22, #6
    b.lo 1b
    SP w20, distance, w21
    SET3
    b Lret
TICKS tk_heart, CreakingHeart
    mov w0, w20
    mov x1, x19
    bl _bx_heart
    cmp w0, w20
    b.eq Lret
    mov w1, w0
    mov x0, x19
    bl _bx_set3
    b Lret
TICKS tk_ghast, DriedGhast
    GP w20, hydration
    mov w24, w0
    BNSF w20, SF_WATERLOGGED, 2f
    cmp w24, #3
    b.ge 1f
    mov x0, x19
    mov w1, #SND_block_dried_ghast_transition
    bl _bx_snd
    add w24, w24, #1
    b 3f
1:  mov x0, x19
    mov w1, #0
    bl _bx_remove
    NOTIFY GHASTLING
    b Lret
2:  cbz w24, Lret
    sub w24, w24, #1
3:  SP w20, hydration, w24
    SETF 2
    GEV x19, block_change
    b Lret
TICKS tk_sniffer, SnifferEgg
    GP w20, hatch
    mov w24, w0
    cmp w24, #2
    b.ge 1f
    SNDR block_sniffer_egg_crack, 0.7, 0.9, 0.2
    add w24, w24, #1
    SP w20, hatch, w24
    SETF 2
    b Lret
1:  SNDR block_sniffer_egg_hatch, 0.7, 0.9, 0.2
    DESTROY 0
    NOTIFY HATCH_SNIFFER
    b Lret
TICKS tk_scaffold, Scaffolding
    mov x0, x19
    bl _bx_scafdist
    mov w21, w0
    GP w20, distance
    mov w22, w0
    mov w23, w20
    SP w23, distance, w21
    mov w24, #0
    cbz w21, 1f
    GETI x19, DD
    mov w9, w0
    BLKOF w9, w9
    NBLK w10, scaffolding
    cmp w9, w10
    cset w24, ne
1:  SP w23, bottom, w24
    cmp w21, #7
    b.ne 3f
    cmp w22, #7
    b.ne 2f
    fmov s0, #-1.0
    mov x0, x19
    mov w1, w23
    bl _bx_fall
    b Lret
2:  DESTROY 1
    b Lret
3:  cmp w23, w20
    b.eq Lret
    mov w20, w23
    SET3
    b Lret
TICKS tk_sensor, SculkSensor
    GP w20, sculk_sensor_phase
    cmp w0, #PHASE_ACTIVE
    b.eq 1f
    cmp w0, #PHASE_COOLDOWN
    b.ne Lret
    mov w0, w20
    mov w1, #K_sculk_sensor_phase
    mov w2, #PHASE_INACTIVE
    bl _bx_pset
    mov w1, w0
    mov x0, x19
    bl _bx_set3
    BSF w20, SF_WATERLOGGED, Lret
    SNDR block_sculk_sensor_clicking_stop, 1.0, 0.8, 0.2
    b Lret
1:  mov w24, w20                ; SculkSensorBlock.deactivate
    SP w24, sculk_sensor_phase, #PHASE_COOLDOWN
    SP w24, power, #0
    mov x0, x19
    mov w1, w24
    bl _bx_set3
    TSELF 10
    bl bt_here_below
    b Lret
TICKS tk_shrieker, SculkShrieker
    GP w20, shrieking
    cmp w0, #1
    b.ne Lret
    SP w20, shrieking, #0
    SET3
    NOTIFY SHRIEK
    b Lret
TICKS tk_catalyst, SculkCatalyst
    GP w20, bloom
    cmp w0, #1
    b.ne Lret
    SP w20, bloom, #0
    SET3
    b Lret
TICKS tk_target, Target
    GP w20, power
    cmp w0, #0
    b.le Lret
    SP w20, power, #0
    SET3
    b Lret
TICKS tk_spel, Speleothem
    GP w20, vertical_direction
    cmp w0, #DU
    b.ne 1f
    CANS 1f
    DESTROY 1
    b Lret
1:  mov x0, x19
    mov w1, w20
    bl _bx_stalactite
    b Lret
; _bx_stalactite(x0 P, w1 state): PointedDripstoneBlock.spawnFallingStalactite
FN _bx_stalactite
    PRO
    ARGS
    UNP x19
    mov w22, w2                 ; y it starts at
1:  mov w0, w20
    mov w1, #DD
    bl bt_spelwith
    cbz w0, Lret
    GP w20, thickness
    cmp w0, #THICK_TIP
    ccmp w0, #THICK_MERGE, #4, ne
    cset w23, eq
    fmov s0, #-1.0
    cbz w23, 2f
    UNP x19
    sub w9, w22, w2
    add w9, w9, #1
    mov w10, #6
    cmp w9, w10
    csel w9, w9, w10, gt
    scvtf s0, w9
2:  mov x0, x19
    mov w1, w20
    bl _bx_fall
    cbnz w23, Lret
    NBI x19, x19, DD
    GET x19
    mov w20, w0
    b 1b
TICKS tk_cauldron, AbstractCauldron
    ; the free tip above, through what drips pass
    mov x21, x19
    mov w22, #10
1:  NBI x21, x21, DU
    GET x21
    mov w23, w0
    mov w0, w23
    bl bt_hangtip
    cbnz w0, 2f
    mov x0, x21
    bl bt_inheight
    cbz w0, Lret
    mov w0, w23
    bl bt_dripthrough
    cbz w0, Lret
    subs w22, w22, #1
    b.ne 1b
    b Lret
2:  mov x0, x21
    mov w1, w23
    bl bt_dripfluid             ; w0 fluid as FLU, only sources count
    lsr w9, w0, #8
    cmp w9, #8
    b.ne Lret
    and w24, w0, #0xff
    mov w0, w20
    mov w1, w24
    bl bt_canfill
    cbz w0, Lret
    BNISA w20, Cauldron, 3f
    cmp w24, #1
    NBLK w9, water_cauldron
    NBLK w10, lava_cauldron
    csel w9, w9, w10, eq
    mov w23, #1047
    mov w10, #1046
    csel w23, w23, w10, eq
    DEFB w20, w9
    b 4f
3:  GP w20, level
    cmp w0, #3
    b.ge Lret
    add w0, w0, #1
    SP w20, level, w0
    mov w23, #1047
4:  SET3
    GEV x19, block_change
    mov x0, x19
    mov w1, w23
    mov w2, #0
    bl _bx_levent
    b Lret
; bt_canfill(w0 state, w1 fluid 1 or 2) -> a cauldron that takes that drip
bt_canfill:
    PRO
    mov w20, w0
    mov w21, w1
    BISA w20, Cauldron, Lret1
    cmp w21, #1
    b.ne Lret0
    BEQB w20, water_cauldron, Lret1
    b Lret0
; bt_hangtip(w0 state) -> isFreeHangingStalactite
bt_hangtip:
    PRO
    mov w20, w0
    mov w1, #DD
    bl bt_spelwith
    cbz w0, Lret0
    BSF w20, SF_WATERLOGGED, Lret0
    GP w20, thickness
    cmp w0, #THICK_TIP
    cset w0, eq
    b Lret
; _bx_inheight(x0 P) -> 1 inside the build height
FN _bx_inheight
bt_inheight:
    UNP x0
    ldr x9, [x28, #BX_LVL]
    ldp w10, w11, [x9]
    sub w2, w2, w10
    cmp w2, w11
    cset w0, lo
    ret
; bt_dripthrough(w0 state) -> canDripThrough: air, or nothing solid in the middle column
bt_dripthrough:
    STREC x9, w0
    ldr w10, [x9, #ST_FLAGS]
    tst w10, #SF_AIR
    b.ne 8f
    tst w10, #SF_SOLIDRENDER
    b.ne 7f
    ldrb w10, [x9, #ST_FLUID]
    cbnz w10, 7f
    ldrh w10, [x9, #ST_COLL]
    ldr x11, [x28, #BX_SH]
    add x11, x11, x10, lsl #3
    ldp w12, w13, [x11]         ; first box, boxes
    ldr x11, [x28, #BX_BOX]
    mov w14, #48
    umaddl x11, w12, w14, x11
    ldr d4, bt_c0
    ldr d5, bt_c1
1:  cbz w13, 8f
    ldp d0, d1, [x11]           ; x0 y0 z0 x1 y1 z1
    ldp d2, d3, [x11, #16]
    ldr d6, [x11, #40]
    fcmp d0, d5
    b.ge 2f
    fcmp d3, d4
    b.le 2f
    fcmp d2, d5
    b.ge 2f
    fcmp d6, d4
    b.gt 7f
2:  add x11, x11, #48
    sub w13, w13, #1
    b 1b
7:  mov w0, #0
    ret
8:  mov w0, #1
    ret
.p2align 3
bt_c0: .double 0.3750001                        ; Shapes joins ignore overlaps below 1e-7
bt_c1: .double 0.6249999
; bt_dripfluid(x0 P, w1 state) -> w0 fluid above the root as FLU (mud counts as water), 0 none; x1 its P, w2 state
bt_dripfluid:
    PRO
    ARGS
    mov w0, w20
    mov w1, #DD
    bl bt_spelwith
    cbz w0, Lret0
    mov w22, #10
1:  NBI x19, x19, DU
    GET x19
    mov w21, w0
    SAMEB w21, w20
    b.ne 2f
    mov x0, x19
    bl bt_inheight
    cbz w0, Lret0
    GP w21, vertical_direction
    cbnz w0, Lret0
    subs w22, w22, #1
    b.ne 1b
    b Lret0
2:  NBI x19, x19, DU            ; above the block it hangs from
    GET x19
    mov w21, w0
    FLU w23, w21
    BNEB w21, mud, 3f
    bl _bx_evap
    cbnz w0, 3f
    mov w23, #0x801
3:  mov w0, w23
    mov x1, x19
    mov w2, w21
    b Lret
TICKS tk_frosted, FrostedIce
    RND 3
    cbz w0, 1f
    mov x0, x19
    mov w1, #4
    bl bt_fewer
    cbz w0, 5f
1:  ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DIM]
    cmp w9, #2
    mov x0, x19
    b.eq 2f
    bl _bx_maxbright
    b 3f
2:  bl _bx_blight
3:  mov w21, w0
    GP w20, age
    mov w9, #11
    sub w22, w9, w0
    mov w0, w20
    bl _bx_dampen
    sub w22, w22, w0
    cmp w21, w22
    b.le 5f
    mov x0, x19
    mov w1, w20
    bl bt_slightmelt
    cbz w0, 5f
    mov w23, #0
4:  NB x24, x19, w23
    GET x24
    mov w25, w0
    SAMEB w25, w20
    b.ne 41f
    mov x0, x24
    mov w1, w25
    bl bt_slightmelt
    cbnz w0, 41f
    RND 21
    add w2, w0, #20
    mov x0, x24
    mov w1, w20
    bl _bx_ltick
41: add w23, w23, #1
    cmp w23, #6
    b.lo 4b
    b Lret
5:  RND 21
    add w2, w0, #20
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    b Lret
; bt_slightmelt(x0 P, w1 state) -> 1 when it melted away (FrostedIceBlock.slightlyMelt)
bt_slightmelt:
    PRO
    ARGS
    GP w20, age
    cmp w0, #3
    b.ge 1f
    add w0, w0, #1
    SP w20, age, w0
    SETF 2
    GEV x19, block_change
    b Lret0
1:  mov x0, x19
    mov w1, w20
    bl _bx_melt
    b Lret1
; _bx_eggless(x0 P, w1 state that is or was there) -> w0 eggs it had: one turtle egg breaks, the rest stay; the last one
; is the caller's to take away (level/hooks.rs turtle_egg_destroyed_by_player)
FN _bx_eggless
    PRO
    ARGS
    SNDR entity_turtle_egg_break, 0.7, 0.9, 0.2
    GP w20, eggs
    mov w21, w0
    cmp w21, #1
    b.le 1f
    mov w22, w20
    sub w9, w21, #1
    SP w20, eggs, w9
    SETF 2
    GEV x19, block_destroy
    mov x0, x19
    mov w1, #2001
    mov w2, w22
    bl _bx_levent
1:  mov w0, w21
    b Lret
; _bx_brittlestep(x0 P): somebody walks on brittle ice (level/tick.rs brittle_ice_step)
FN _bx_brittlestep
    PRO
    mov x19, x0
    GET x19
    mov w20, w0
    BNISA w20, BrittleIce, Lret
    mov x0, x19
    mov w1, w20
    bl _bx_hastick
    cbnz w0, Lret
    mov x0, x19
    mov w1, w20
    bl bt_brittlemelt
    cbz w0, 3f
    mov w23, #0
1:  NB x24, x19, w23
    GET x24
    mov w25, w0
    SAMEB w25, w20
    b.ne 2f
    mov x0, x24
    mov w1, w25
    bl bt_brittlemelt
    cbnz w0, 2f
    mov x0, x24
    mov w1, w20
    mov w2, #24
    bl _bx_ltick
2:  add w23, w23, #1
    cmp w23, #6
    b.lo 1b
3:  TSELF 24
    b Lret
bt_brittlemelt:
    PRO
    ARGS
    GP w20, age
    mov w21, w0
    cmp w21, #3
    b.lt 1f
    DESTROY 0
    b Lret1
1:  add w2, w21, #1
    mov w0, w20
    mov w1, #K_age
    bl _bx_pset
    mov w1, w0
    mov x0, x19
    mov w2, #2
    bl _bx_set
    mov x0, x19
    mov w1, #SND_block_brittle_ice_crack
    bl _bx_snd
    cbnz w21, 2f
    mov x0, x19
    mov w1, #2014
    mov w2, w20
    bl _bx_levent
2:  GEV x19, block_change
    b Lret0

; ---------------------------------------------------------------- fire
TICKS tk_fire, Fire
    RND 10
    add w2, w0, #30
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    mov w1, #GR_FIRETICK
    bl _bx_rule
    cbz w0, Lret
    CANS 1f
    mov x0, x19
    mov w1, #0
    bl _bx_remove
1:  ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DIM]
    cmp w9, #3
    csel w9, wzr, w9, hs
    add w22, w9, #T_infiniburn_overworld
    GETI x19, DD
    mov w1, w22
    bl _bx_tag
    mov w22, w0                 ; burns for ever
    GP w20, age
    mov w21, w0
    cbnz w22, 2f
    bl _bx_wet
    cbz w0, 2f
    mov x0, x19
    bl bt_nearrain
    cbz w0, 2f
    bl _bx_randf
    LF s1, 0.03
    scvtf s2, w21
    fmul s1, s1, s2
    LF s2, 0.2
    fadd s1, s1, s2
    fcmp s0, s1
    b.pl 2f
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    b Lret
2:  RND 3
    add w0, w21, w0, lsr #1
    mov w9, #15
    cmp w0, w9
    csel w23, w0, w9, lt
    cmp w23, w21
    b.eq 3f
    SP w20, age, w23
    SETF 260
3:  cbnz w22, 6f
    mov x0, x19
    bl _bx_firespot
    cbnz w0, 5f
    cmp w21, #3
    b.gt 4f
    NBI x0, x19, DD
    mov w1, #DU
    bl _bx_sturdy
    cbnz w0, Lret
4:  mov x0, x19
    mov w1, #0
    bl _bx_remove
    b Lret
5:  cmp w21, #15
    b.ne 6f
    RND 4
    cbnz w0, 6f
    GETI x19, DD
    bl _bx_odds
    cbz w0, 4b
    ; burn the six neighbours
6:  ADR x24, bt_burn
7:  ldrh w1, [x24], #2
    ldrh w2, [x24], #2
    cbz w2, 8f
    mov x0, x19
    mov w3, w21
    bl bt_burnout
    b 7b
    ; and spread
8:  mov w23, #-1                ; x
9:  mov w24, #-1                ; z
10: mov w25, #-1                ; y
11: orr w9, w23, w24
    orr w9, w9, w25
    cbz w9, 14f
    mov w26, #100
    cmp w25, #1
    b.le 12f
    mul w26, w25, w26           ; 100 + (y - 1) * 100
12: mov x0, x19
    mov w1, w23
    mov w2, w25
    mov w3, w24
    bl _bx_offs
    mov x27, x0
    bl bt_igniteat
    cmp w0, #0
    b.le 14f
    ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    mov w10, #7
    madd w0, w9, w10, w0
    add w0, w0, #40
    add w9, w21, #30
    sdiv w22, w0, w9            ; w22 is free here: it only guarded the parts above
    cmp w22, #0
    b.le 14f
    mov w1, w26
    bl _bx_rand
    cmp w0, w22
    b.gt 14f
    bl _bx_wet
    cbz w0, 13f
    mov x0, x27
    bl bt_nearrain
    cbnz w0, 14f
13: RND 5
    add w0, w21, w0, lsr #2
    mov w9, #15
    cmp w0, w9
    csel w1, w0, w9, lt
    mov x0, x27
    bl _bx_fireage
    mov w1, w0
    mov x0, x27
    bl _bx_set3
14: add w25, w25, #1
    cmp w25, #4
    b.le 11b
    add w24, w24, #1
    cmp w24, #1
    b.le 10b
    add w23, w23, #1
    cmp w23, #1
    b.le 9b
    b Lret
.section __TEXT,__const
bt_burn: .short DE, 300, DW, 300, DD, 250, DU, 250, DN, 300, DS, 300, 0, 0
.text
; bt_nearrain(x0 P) -> FireBlock.isNearRain
bt_nearrain:
    PRO
    mov x19, x0
    bl _bx_rainat
    cbnz w0, Lret1
    mov w20, #DN
1:  NB x0, x19, w20
    bl _bx_rainat
    cbnz w0, Lret1
    add w20, w20, #1
    cmp w20, #6
    b.lo 1b
    b Lret0
; bt_igniteat(x0 P) -> the best ignite odds around an empty block
bt_igniteat:
    PRO
    mov x19, x0
    NEMPTY x19, Lret0
    mov w20, #0
    mov w21, #0
1:  GETN x19, w20
    bl _bx_odds
    cmp w0, w21
    csel w21, w0, w21, gt
    add w20, w20, #1
    cmp w20, #6
    b.lo 1b
    mov w0, w21
    b Lret
; bt_burnout(x0 fire P, w1 dir, w2 chance, w3 age): FireBlock.checkBurnOut
bt_burnout:
    PRO
    NB x19, x0, w1
    mov w21, w2
    mov w22, w3
    GET x19
    mov w20, w0
    bl _bx_odds
    mov w23, w1
    mov w1, w21
    bl _bx_rand
    cmp w0, w23
    b.ge Lret
    add w1, w22, #10
    bl _bx_rand
    cmp w0, #5
    b.ge 1f
    mov x0, x19
    bl _bx_rainat
    cbnz w0, 1f
    RND 5
    add w0, w22, w0, lsr #2
    mov w9, #15
    cmp w0, w9
    csel w1, w0, w9, lt
    mov x0, x19
    bl _bx_fireage
    mov w1, w0
    mov x0, x19
    bl _bx_set3
    b 2f
1:  mov x0, x19
    mov w1, #0
    bl _bx_remove
2:  BNISA w20, Tnt, Lret
    mov x0, x19
    bl _bx_tnt
    b Lret

; ================================================================ random ticks (level/tick.rs random_tick_block)
.macro RNDT name, cls:vararg
    ONF \name, RANDOM, \cls
.endm
; w0 = raw brightness at \xp without the sky darkening
.macro BRIGHT0 xp
    mov x0, \xp
    mov w1, #0
    bl _bx_bright
.endm
; bt_countnear(x0 P, w1 state) -> 1 when 5 of its block are within 4 blocks to the sides and 1 up or down
bt_countnear:
    PRO
    mov x19, x0
    BLKOF w20, w1
    mov w21, #5
    mov w22, #-4
1:  mov w23, #-1
2:  mov w24, #-4
3:  mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _bx_offs
    bl _bx_get
    BLKOF w0, w0
    cmp w0, w20
    b.ne 4f
    subs w21, w21, #1
    b.eq Lret1
4:  add w24, w24, #1
    cmp w24, #4
    b.le 3b
    add w23, w23, #1
    cmp w23, #1
    b.le 2b
    add w22, w22, #1
    cmp w22, #4
    b.le 1b
    b Lret0
; bt_topy() -> w0 the highest block y. Leaf
bt_topy:
    ldr x9, [x28, #BX_LVL]
    ldp w0, w9, [x9]
    add w0, w0, w9
    sub w0, w0, #1
    ret

RNDT rk_bamboosapling, BambooSapling
    RND 3
    cbnz w0, Lret
    NBI x22, x19, DU
    NEMPTY x22, Lret
    BRIGHT0 x22
    cmp w0, #9
    b.lt Lret
    mov x0, x19
    bl _bx_bamboosprout
    b Lret
; _bx_bamboosprout(x0 P): BambooSaplingBlock.growBamboo
FN _bx_bamboosprout
    PRO
    NBI x19, x0, DU
    DEFN w20, bamboo
    SP w20, leaves, #LEAVES_SMALL
    SETF 3
    b Lret
RNDT rk_bamboo, BambooStalk
    GP w20, stage
    cbnz w0, Lret
    RND 3
    mov w21, w0
    NBI x22, x19, DU
    NEMPTY x22, Lret
    BRIGHT0 x22
    cmp w0, #9
    b.lt Lret
    mov x0, x19
    mov w1, #-1
    bl _bx_bambooheight
    add w2, w0, #1
    cmp w2, #16
    b.ge Lret
    cbnz w21, Lret
    mov x0, x19
    mov w1, w20
    bl _bx_bamboogrow
    b Lret
; _bx_bambooheight(x0 P, w1 -1 or 1) -> w0 bamboo in a row below or above, at most 16
FN _bx_bambooheight
    PRO
    mov x19, x0
    sxtw x20, w1
    mov w21, #0
1:  add x19, x19, x20
    GET x19
    BNEB w0, bamboo, 2f
    add w21, w21, #1
    cmp w21, #16
    b.lo 1b
2:  mov w0, w21
    b Lret
; _bx_bamboogrow(x0 P, w1 state, w2 height): BambooStalkBlock.growBamboo
FN _bx_bamboogrow
    PRO
    ARGS
    GETI x19, DD
    mov w22, w0
    sub x23, x19, #2
    GET x23
    mov w24, w0                 ; two below
    mov w25, #LEAVES_NONE
    cmp w21, #1
    b.lt 2f
    mov w25, #LEAVES_SMALL
    BNEB w22, bamboo, 2f
    GP w22, leaves
    cmp w0, #LEAVES_NONE
    b.eq 2f
    mov w25, #LEAVES_LARGE
    BNEB w24, bamboo, 2f
    SP w22, leaves, #LEAVES_SMALL
    NBI x0, x19, DD
    mov w1, w22
    mov w2, #3
    bl _bx_set
    mov w0, w24
    mov w1, #K_leaves
    mov w2, #LEAVES_NONE
    bl _bx_pset
    mov w1, w0
    mov x0, x23
    mov w2, #3
    bl _bx_set
2:  mov w26, #1                 ; age
    GP w20, age
    cmp w0, #1
    b.eq 3f
    BEQB w24, bamboo, 3f
    mov w26, #0
3:  mov w27, #0                 ; stage
    cmp w21, #11
    b.lt 4f
    bl _bx_randf
    fmov s1, #0.25
    fcmp s0, s1
    cset w27, mi
4:  cmp w21, #15
    csinc w27, w27, wzr, ne
    DEFN w20, bamboo
    SP w20, leaves, w25
    SP w20, age, w26
    SP w20, stage, w27
    NBI x19, x19, DU
    SETF 3
    b Lret

; bt_speed(x0 P, w1 state) -> w0 25 / CropBlock.getGrowthSpeed + 1, the bound of the draw
bt_speed:
    PRO
    mov x19, x0
    BLKOF w20, w1
    mov w21, #4                 ; speed in quarters
    mov w22, #-1
1:  mov w23, #-1
2:  mov x0, x19
    mov w1, w22
    mov w2, #-1
    mov w3, w23
    bl _bx_offs
    bl _bx_get
    mov w24, w0
    BNTAG w24, grows_crops, 4f
    GP w24, moisture
    cmp w0, #0
    mov w9, #1
    mov w10, #3
    csel w9, w10, w9, gt
    orr w10, w22, w23
    cbnz w10, 3f
    lsl w9, w9, #2
3:  add w21, w21, w9
4:  add w23, w23, #1
    cmp w23, #1
    b.le 2b
    add w22, w22, #1
    cmp w22, #1
    b.le 1b
    mov w25, #0                 ; same block around: bit 0 e or w, 1 n or s, 2 at a corner
    ADR x22, bt_around
5:  ldrsb w1, [x22], #1
    ldrsb w3, [x22], #1
    ldrb w24, [x22], #1
    cbz w24, 6f
    mov x0, x19
    mov w2, #0
    bl _bx_offs
    bl _bx_get
    BLKOF w0, w0
    cmp w0, w20
    b.ne 5b
    orr w25, w25, w24
    b 5b
6:  scvtf s0, w21
    fmov s1, #0.25
    fmul s0, s0, s1
    tbnz w25, #2, 7f
    cmp w25, #3
    b.ne 8f
7:  fmov s1, #0.5
    fmul s0, s0, s1
8:  fmov s1, #25.0
    fdiv s0, s1, s0
    fcvtzs w0, s0
    add w0, w0, #1
    b Lret
.section __TEXT,__const
bt_around: .byte -1,0,1, 1,0,1, 0,-1,2, 0,1,2, -1,-1,4, 1,-1,4, 1,1,4, -1,1,4, 0,0,0
.text
.p2align 2
; _bx_cropmax(w0 state) -> w0 oldest age. _bx_cropage(w0 state, w1 age) -> w0 state (CropBlock.getStateForAge)
FN _bx_cropmax
    PRO
    mov w20, w0
    mov w21, #2
    BISA w20, TorchflowerCrop, 1f
    BLKOF w3, w20
    mov w4, #NK
    mov w1, #K_age
    madd w4, w3, w4, w1
    ldr x5, [x28, #BX_PTAB]
    add x5, x5, w4, uxtw #2
    ldrb w21, [x5, #2]
    subs w21, w21, #1
    mov w9, #7
    csel w21, w9, w21, mi
1:  mov w0, w21
    b Lret
FN _bx_cropage
    PRO
    mov w20, w0
    mov w21, w1
    BNISA w20, TorchflowerCrop, 1f
    cmp w21, #2
    b.ne 1f
    DEFN w20, torchflower
    b LretS
1:  BLKOF w9, w20
    DEFB w20, w9
    SP w20, age, w21
    b LretS
bt_crop:                        ; CropBlock.randomTick, x19, w20
    PRO
    ARGS
    BRIGHT0 x19
    cmp w0, #9
    b.lt Lret
    GP w20, age
    mov w21, w0
    mov w0, w20
    bl _bx_cropmax
    cmp w21, w0
    b.ge Lret
    mov x0, x19
    mov w1, w20
    bl bt_speed
    mov w1, w0
    bl _bx_rand
    cbnz w0, Lret
    mov w0, w20
    add w1, w21, #1
    bl _bx_cropage
    mov w20, w0
    SETF 2
    b Lret
RNDT rk_beet, Beetroot, TorchflowerCrop
    RND 3
    cbz w0, Lret
    mov x0, x19
    mov w1, w20
    bl bt_crop
    b Lret
RNDT rk_crop, Crop
    mov x0, x19
    mov w1, w20
    bl bt_crop
    b Lret
RNDT rk_stem, Stem
    BRIGHT0 x19
    cmp w0, #9
    b.lt Lret
    mov x0, x19
    mov w1, w20
    bl bt_speed
    mov w1, w0
    bl _bx_rand
    cbnz w0, Lret
    mov x0, x19
    mov w1, w20
    bl _bx_stemgrow
    b Lret
; _bx_stemgrow(x0 P, w1 state): one step older, or a fruit beside a ripe stem
FN _bx_stemgrow
    PRO
    ARGS
    GP w20, age
    cmp w0, #7
    b.ge 1f
    add w0, w0, #1
    SP w20, age, w0
    SETF 2
    b Lret
1:  RND 4
    ADR x9, _bx_horiz
    ldrb w21, [x9, w0, uxtw]
    NB x22, x19, w21
    NBI x0, x22, DD
    bl _bx_get
    mov w23, w0
    GET x22
    BNSF w0, SF_AIR, Lret
    BEH x24, w20
    ldr w1, [x24, #BH_SUP2]
    cbz w1, Lret
    ldr x2, [x28, #BX_BSTR]
    add x1, x2, x1
    mov w0, #0
    bl _tag_find
    BLKOF w1, w23
    bl _tag_has
    cbz w0, Lret
    ldrh w9, [x24, #BH_LINK]
    ldrh w25, [x24, #BH_LINK2]
    cbz w9, Lret
    cbz w25, Lret
    sub w9, w9, #1
    DEFB w1, w9
    mov x0, x22
    bl _bx_set3
    sub w25, w25, #1
    DEFB w20, w25
    SP w20, facing, w21
    SET3
    b Lret
RNDT rk_pitcher, PitcherCrop
    mov x0, x19
    mov w1, w20
    bl bt_speed
    mov w1, w0
    bl _bx_rand
    cbnz w0, Lret
    mov x0, x19
    mov w1, w20
    mov w2, #1
    bl _bx_pitchergrow
    b Lret
; _bx_pitchergrow(x0 P, w1 state, w2 steps): PitcherCropBlock.grow
FN _bx_pitchergrow
    PRO
    ARGS
    GP w20, half
    cmp w0, #HALF_UPPER
    b.ne 1f
    NBI x19, x19, DD
    GET x19
    mov w20, w0
    BNEB w20, pitcher_crop, Lret
    GP w20, half
    cmp w0, #HALF_LOWER
    b.ne Lret
1:  GP w20, age
    cmp w0, #4
    b.ge Lret
    add w22, w0, w21
    BRIGHT0 x19
    cmp w0, #8
    b.lt Lret
    NBI x23, x19, DU
    mov x0, x23
    bl bt_inheight
    cbz w0, Lret
    cmp w22, #3
    b.lt 2f
    GET x23
    mov w24, w0
    BSF w24, SF_AIR, 2f
    BNEB w24, pitcher_crop, Lret
2:  SP w20, age, w22
    SETF 2
    cmp w22, #3
    b.lt Lret
    SP w20, half, #HALF_UPPER
    mov x0, x23
    bl _bx_waterat
    SP w20, waterlogged, w0
    mov x19, x23
    SETF 3
    b Lret
RNDT rk_amethyst, BuddingAmethyst
    RND 5
    cbnz w0, Lret
    RND 6
    mov w21, w0
    NB x22, x19, w21
    GET x22
    mov w23, w0
    BSF w23, SF_AIR, 1f
    BNEB w23, water, 2f
    FLU w9, w23
    ubfx w9, w9, #8, #7
    cmp w9, #8
    b.ne 2f
1:  DEFN w24, small_amethyst_bud
    b 5f
2:  DEFN w24, medium_amethyst_bud
    BEQB w23, small_amethyst_bud, 4f
    DEFN w24, large_amethyst_bud
    BEQB w23, medium_amethyst_bud, 4f
    DEFN w24, amethyst_cluster
    BNEB w23, large_amethyst_bud, Lret
4:  GP w23, facing
    cmp w0, w21
    b.ne Lret
5:  SP w24, facing, w21
    FLU w9, w23
    mov w10, #0x801
    cmp w9, w10
    cset w9, eq
    SP w24, waterlogged, w9
    mov x0, x22
    mov w1, w24
    bl _bx_set3
    b Lret
RNDT rk_cactus, Cactus
    NBI x22, x19, DU
    NEMPTY x22, Lret
    GP w20, age
    mov w21, w0
    mov w23, #1                 ; height
    mov x24, x19
1:  NBI x24, x24, DD
    GET x24
    SAMEB w0, w20
    b.ne 2f
    add w23, w23, #1
    cmp w23, #3
    b.ne 1b
    cmp w21, #15
    b.eq Lret
    b 1b
2:  BLKOF w25, w20
    DEFB w26, w25
    cmp w21, #8
    b.ne 4f
    mov x0, x22
    mov w1, w26
    bl _bx_survive
    cbz w0, 5f
    bl _bx_randd
    ldr d1, bt_d01
    fmov d2, #0.25
    cmp w23, #3
    fcsel d1, d2, d1, ge
    fcmp d0, d1
    b.hi 5f
    DEFN w1, cactus_flower
    mov x0, x22
    bl _bx_set3
    b 5f
4:  cmp w21, #15
    b.ne 5f
    cmp w23, #3
    b.ge 5f
    mov x0, x22
    mov w1, w26
    bl _bx_set3
    SP w20, age, #0
    SETF 260
    mov x0, x22
    mov w1, w25
    mov w2, w20
    mov w3, #0
    bl _bx_nfull
    b Lret
5:  cmp w21, #15
    b.ge Lret
    add w21, w21, #1
    SP w20, age, w21
    SETF 260
    b Lret
.p2align 3
bt_d01: .double 0.1
RNDT rk_cocoa, Cocoa
    RND 5
    mov w21, w0
    GP w20, age
    cmp w0, #2
    b.ge Lret
    cbnz w21, Lret
    add w0, w0, #1
    SP w20, age, w0
    SETF 2
    b Lret
RNDT rk_farmland, Farmland
    GP w20, moisture
    mov w21, w0
    mov w22, #-4
1:  mov w23, #0
2:  mov w24, #-4
3:  mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _bx_offs
    bl _bx_get
    BFTAG w0, water, 6f
    add w24, w24, #1
    cmp w24, #4
    b.le 3b
    add w23, w23, #1
    cmp w23, #1
    b.le 2b
    add w22, w22, #1
    cmp w22, #4
    b.le 1b
    NBI x0, x19, DU
    bl _bx_rainat
    cbnz w0, 6f
    cmp w21, #0
    b.le 4f
    sub w21, w21, #1
    b 7f
4:  GETI x19, DU
    BTAG w0, maintains_farmland, Lret
    mov x0, x19
    mov w1, w20
    bl _bx_tobase
    b Lret
6:  cmp w21, #7
    b.ge Lret
    mov w21, #7
7:  SP w20, moisture, w21
    SETF 2
    b Lret
RNDT rk_portal, NetherPortal
    ldr x9, [x28, #BX_LVL]
    ldr w10, [x9, #LVL_DIM]
    cbnz w10, Lret
    ldr w21, [x9, #LVL_DIFFICULTY]
    cbz w21, Lret
    RND 2000
    cmp w0, w21
    b.ge Lret
    NOTIFY PORTAL_MOB
    b Lret
RNDT rk_growing, GrowingPlantHead
    GP w20, age
    cmp w0, #25
    b.ge Lret
    bl _bx_randd
    BEH x9, w20
    add x10, x9, #BH_GROWP
    ldr d1, [x10]
    fcmp d0, d1
    b.pl Lret
    ldrb w10, [x9, #BH_FLAGS]
    ubfx w10, w10, #BF_GROWDOWN, #1
    eor w10, w10, #1            ; DU is 1
    NB x22, x19, w10
    GET x22
    mov w23, w0
    BISA w20, Kelp, 1f
    BNSF w23, SF_AIR, Lret
    b 2f
1:  BNEB w23, water, Lret
2:  mov w0, w20
    bl _bx_plantolder
    mov w1, w0
    mov x0, x22
    bl _bx_set3
    b Lret
; _bx_plantolder(w0 state) -> w0 the state a growing plant's new tip has (getGrowIntoState)
FN _bx_plantolder
    PRO
    mov w20, w0
    mov w1, #K_age
    bl _bx_cycle
    mov w21, w0
    BNISA w20, CaveVines, 1f
    bl _bx_randf
    LF s1, 0.11
    fcmp s0, s1
    cset w2, mi
    mov w0, w21
    mov w1, #K_berries
    bl _bx_pset
    mov w21, w0
1:  mov w0, w21
    b Lret
RNDT rk_ice, Ice
    mov x0, x19
    bl _bx_blight
    mov w21, w0
    mov w0, w20
    bl _bx_dampen
    mov w9, #11
    sub w9, w9, w0
    cmp w21, w9
    b.le Lret
    mov x0, x19
    mov w1, w20
    bl _bx_melt
    b Lret
RNDT rk_leaves, Leaves
    GP w20, persistent
    cmp w0, #1
    b.eq Lret
    GP w20, distance
    cmp w0, #7
    b.ne Lret
bt_dropgone:
    mov x0, x19
    mov w1, w20
    bl _bx_drop
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    b Lret
RNDT rk_snow, SnowLayer
    mov x0, x19
    bl _bx_blight
    cmp w0, #11
    b.le Lret
    mov x0, x19
    mov w1, w20
    bl _bx_drop
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    GEV x19, block_destroy
    b Lret
RNDT rk_liquid, Liquid
    FLU w9, w20
    and w9, w9, #0xff
    cmp w9, #2
    b.ne Lret
    mov x0, x19
    bl _bx_lavarandom
    b Lret
RNDT rk_propagule, MangrovePropagule
    GP w20, hanging
    cmp w0, #1
    b.eq 1f
    RND 7
    cbnz w0, Lret
    mov x0, x19
    mov w1, w20
    bl _bx_treestep
    b Lret
1:  GP w20, age
    cmp w0, #4
    b.eq Lret
    mov w0, w20
    mov w1, #K_age
    bl _bx_cycle
    mov w20, w0
    SETF 2
    b Lret
RNDT rk_sapling, Sapling
    NBI x0, x19, DU
    bl _bx_maxbright
    cmp w0, #9
    b.lt Lret
    RND 7
    cbnz w0, Lret
    mov x0, x19
    mov w1, w20
    bl _bx_treestep
    b Lret
; _bx_treestep(x0 P, w1 state): SaplingBlock.advanceTree
FN _bx_treestep
    PRO
    ARGS
    GP w20, stage
    cbnz w0, 1f
    mov w0, w20
    mov w1, #K_stage
    bl _bx_cycle
    mov w20, w0
    SETF 260
    b Lret
1:  FXP TREE, Lret
    mov x9, x16
    UNP x19
    mov w4, w20
    ldr x0, [x28, #BX_LVL]
    blr x9
    b Lret
RNDT rk_mushroom, Mushroom
    RND 25
    cbnz w0, Lret
    mov x0, x19
    mov w1, w20
    bl bt_countnear
    cbnz w0, Lret
    mov x0, x19
    bl bt_mushoff
    mov x21, x0
    mov w22, #4
1:  mov x0, x21
    bl bt_mushcan
    cbz w0, 2f
    mov x19, x21
2:  mov x0, x19
    bl bt_mushoff
    mov x21, x0
    subs w22, w22, #1
    b.ne 1b
    mov x0, x21
    bl bt_mushcan
    cbz w0, Lret
    mov x19, x21
    SETF 2
    b Lret
bt_mushoff:                     ; (x0 P) -> x0 a random block near it
    PRO
    mov x19, x0
    RND 3
    sub w20, w0, #1
    RND 2
    mov w21, w0
    RND 2
    sub w21, w21, w0
    RND 3
    sub w3, w0, #1
    mov x0, x19
    mov w1, w20
    mov w2, w21
    bl _bx_offs
    b Lret
bt_mushcan:                     ; (x0 P) -> can a mushroom spread there
    PRO
    mov x19, x0
    NEMPTY x19, Lret0
    GETI x19, DD
    BTAG w0, overrides_mushroom_light_requirement, Lret1
    BRIGHT0 x19
    cmp w0, #13
    b.ge Lret0
    NBI x0, x19, DD
    mov w1, #DU
    bl _bx_center
    b Lret
RNDT rk_wart, NetherWart
    GP w20, age
    mov w21, w0
    cmp w0, #3
    b.ge Lret
    RND 10
    cbnz w0, Lret
    add w21, w21, #1
    SP w20, age, w21
    SETF 2
    b Lret
RNDT rk_nylium, Nylium
    GETI x19, DU
    mov w1, w0
    mov w0, w20
    bl bt_letslight
    cbnz w0, Lret
    DEFN w20, netherrack
    SET3
    b Lret
; bt_letslight(w0 state, w1 state above) -> light gets into the top of the block (LightEngine.getLightBlockInto < 15)
bt_letslight:
    PRO
    mov w20, w0
    mov w21, w1
    FLGS w22, w20
    FLGS w23, w21
    mov w9, #SF_OCCLUDES|SF_SHAPEOCC
    and w22, w22, w9
    and w23, w23, w9
    cmp w22, w9
    cset w22, eq
    cmp w23, w9
    cset w23, eq
    cbz w22, 1f
    mov w0, w20
    mov w1, #DU
    bl _bx_facefull
    cbnz w0, Lret0
1:  cbz w23, 2f
    mov w0, w21
    mov w1, #DD
    bl _bx_facefull
    cbnz w0, Lret0
2:  mov w0, w21
    bl _bx_dampen
    cmp w0, #15
    cset w0, lt
    b Lret
RNDT rk_redore, RedStoneOre
    GP w20, lit
    cmp w0, #1
    b.ne Lret
    SP w20, lit, #0
    SET3
    b Lret
RNDT rk_snowy, SpreadingSnowy
    BEH x9, w20
    ldrh w9, [x9, #BH_LINK]
    NBLK w10, dirt
    cmp w9, #0
    sub w9, w9, #1
    csel w21, w9, w10, ne       ; what it grows on
    mov x0, x19
    mov w1, w20
    bl bt_snowyalive
    cbnz w0, 1f
    DEFB w20, w21
    SET3
    b Lret
1:  NBI x0, x19, DU
    bl _bx_maxbright
    cmp w0, #9
    b.lt Lret
    BLKOF w9, w20
    DEFB w20, w9
    mov w22, #4
2:  RND 3
    sub w23, w0, #1
    RND 5
    sub w24, w0, #3
    RND 3
    sub w3, w0, #1
    mov x0, x19
    mov w1, w23
    mov w2, w24
    bl _bx_offs
    mov x23, x0
    GET x23
    BLKOF w0, w0
    cmp w0, w21
    b.ne 3f
    mov x0, x23
    mov w1, w20
    bl bt_snowyalive
    cbz w0, 3f
    GETI x23, DU
    mov w24, w0
    BFTAG w24, water, 3f
    mov w0, w24
    mov w1, #T_snow
    bl _bx_tag
    mov w2, w0
    mov w0, w20
    mov w1, #K_snowy
    bl _bx_pset
    mov w1, w0
    mov x0, x23
    bl _bx_set3
3:  subs w22, w22, #1
    b.ne 2b
    b Lret
; bt_snowyalive(x0 P, w1 state) -> SpreadingSnowyBlock.canBeGrass
bt_snowyalive:
    PRO
    mov w20, w1
    GETI x0, DU
    mov w21, w0
    BNEB w21, snow, 1f
    GP w21, layers
    cmp w0, #1
    b.eq Lret1
1:  FLU w9, w21
    ubfx w9, w9, #8, #7
    cmp w9, #8
    b.eq Lret0
    mov w0, w20
    mov w1, w21
    bl bt_letslight
    b Lret
RNDT rk_cane, SugarCane
    NBI x22, x19, DU
    NEMPTY x22, Lret
    mov w23, #1
    mov x24, x19
1:  NBI x24, x24, DD
    GET x24
    SAMEB w0, w20
    b.ne 2f
    add w23, w23, #1
    b 1b
2:  cmp w23, #3
    b.ge Lret
    GP w20, age
    mov w21, w0
    cmp w21, #15
    b.ne 3f
    BLKOF w9, w20
    DEFB w1, w9
    mov x0, x22
    bl _bx_set3
    mov w21, #-1
3:  add w21, w21, #1
    SP w20, age, w21
    SETF 260
    b Lret
RNDT rk_berry, SweetBerryBush
    GP w20, age
    mov w21, w0
    cmp w0, #3
    b.ge Lret
    RND 5
    cbnz w0, Lret
    NBI x0, x19, DU
    mov w1, #0
    bl _bx_bright
    cmp w0, #9
    b.lt Lret
    add w21, w21, #1
    SP w20, age, w21
    SETF 2
    GEV x19, block_change
    b Lret

; ---------------------------------------------------------------- vines
RNDT rk_vine, Vine
    mov w1, #GR_VINES
    bl _bx_rule
    cbz w0, Lret
    RND 4
    cbnz w0, Lret
    RND 6
    mov w21, w0
    cmp w21, #DN
    b.lo 5f
    mov w0, w20
    mov w1, w21
    bl _bx_dirbool
    cbnz w0, 5f
    mov x0, x19
    mov w1, w20
    bl bt_countnear
    cbnz w0, Lret
    NB x22, x19, w21            ; where it would go
    GET x22
    mov w9, w0
    BSF w9, SF_AIR, 1f
    mov w1, w21
    bl _bx_attach
    cbz w0, Lret
    mov w0, w20
    mov w1, w21
    mov w2, #1
    bl _bx_dirset
    mov w20, w0
    SETF 2
    b Lret
1:  CW w23, w21
    CCW w24, w21
    NB x25, x22, w23
    NB x26, x22, w24
    mov w0, w20
    mov w1, w23
    bl _bx_dirbool
    mov w27, w0
    mov w0, w20
    mov w1, w24
    bl _bx_dirbool
    orr w27, w27, w0, lsl #1
    ; keep hanging on the same side
    tbz w27, #0, 2f
    GET x25
    mov w1, w23
    bl _bx_attach
    cbz w0, 2f
    mov x0, x22
    mov w1, w23
    bl bt_vineat
    b Lret
2:  tbz w27, #1, 3f
    GET x26
    mov w1, w24
    bl _bx_attach
    cbz w0, 3f
    mov x0, x22
    mov w1, w24
    bl bt_vineat
    b Lret
    ; or around the corner
3:  tbz w27, #0, 31f
    GET x25
    BNSF w0, SF_AIR, 31f
    GETN x19, w23
    eor w1, w21, #1
    bl _bx_attach
    cbz w0, 31f
    mov x0, x25
    eor w1, w21, #1
    bl bt_vineat
    b Lret
31: tbz w27, #1, 32f
    GET x26
    BNSF w0, SF_AIR, 32f
    GETN x19, w24
    eor w1, w21, #1
    bl _bx_attach
    cbz w0, 32f
    mov x0, x26
    eor w1, w21, #1
    bl bt_vineat
    b Lret
32: bl _bx_randf
    LF s1, 0.05
    fcmp s0, s1
    b.pl Lret
    GETI x22, DU
    mov w1, #DU
    bl _bx_attach
    cbz w0, Lret
    mov x0, x22
    mov w1, #DU
    bl bt_vineat
    b Lret
5:  cmp w21, #DU
    b.ne 8f
    bl bt_topy
    mov w9, w0
    UNP x19
    cmp w2, w9
    b.ge 8f
    NBI x22, x19, DU
    GET x22
    mov w23, w0
    mov w1, #DU
    bl _bx_attach
    cbz w0, 6f
    SP w20, up, #1
    SETF 2
    b Lret
6:  BNSF w23, SF_AIR, 8f
    mov x0, x19
    mov w1, w20
    bl bt_countnear
    cbnz w0, Lret
    mov w24, #0
61: ADR x9, _bx_horiz
    ldrb w25, [x9, w24, uxtw]
    bl _bx_randb
    cbnz w0, 62f
    GETN x22, w25
    mov w1, w25
    bl _bx_attach
    cbnz w0, 63f
62: mov w0, w20
    mov w1, w25
    mov w2, #0
    bl _bx_dirset
    mov w20, w0
63: add w24, w24, #1
    cmp w24, #4
    b.lo 61b
    mov w0, w20
    bl bt_vinesides
    cbz w0, Lret
    mov x19, x22
    SETF 2
    b Lret
8:  ldr x9, [x28, #BX_LVL]
    ldr w9, [x9, #LVL_DMINY]
    UNP x19
    cmp w2, w9
    b.le Lret
    NBI x22, x19, DD
    GET x22
    mov w23, w0
    BLKOF w9, w20
    DEFB w24, w9
    BSF w23, SF_AIR, 81f
    SAMEB w23, w20
    b.ne Lret
    mov w24, w23
81: mov w23, w24                ; before; w24 = after
    mov w25, #0
82: ADR x9, _bx_horiz
    ldrb w26, [x9, w25, uxtw]
    bl _bx_randb
    cbz w0, 83f
    mov w0, w20
    mov w1, w26
    bl _bx_dirbool
    cbz w0, 83f
    mov w0, w24
    mov w1, w26
    mov w2, #1
    bl _bx_dirset
    mov w24, w0
83: add w25, w25, #1
    cmp w25, #4
    b.lo 82b
    cmp w23, w24
    b.eq Lret
    mov w0, w24
    bl bt_vinesides
    cbz w0, Lret
    mov x0, x22
    mov w1, w24
    mov w2, #2
    bl _bx_set
    b Lret
bt_vineat:                      ; (x0 P, w1 direction): a vine with only that face; the block is w20's of the caller
    PRO
    mov x19, x0
    BLKOF w9, w20
    DEFB w0, w9
    mov w2, #1
    bl _bx_dirset
    mov w1, w0
    mov x0, x19
    mov w2, #2
    bl _bx_set
    b Lret
bt_vinesides:                   ; (w0 state) -> 1 when it has a side
    PRO
    mov w20, w0
    mov w21, #DN
1:  mov w0, w20
    mov w1, w21
    bl _bx_dirbool
    cbnz w0, Lret1
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    b Lret0

; ---------------------------------------------------------------- chorus
RNDT rk_chorus, ChorusFlower
    NBI x21, x19, DU
    NEMPTY x21, Lret
    bl bt_topy
    mov w9, w0
    UNP x21
    cmp w2, w9
    b.gt Lret
    GP w20, age
    mov w22, w0
    cmp w22, #5
    b.ge Lret
    mov w23, #0                 ; bit 0 grow up, 1 pillar on support
    GETI x19, DD
    mov w24, w0
    BTAG w24, supports_chorus_flower, 4f
    BSF w24, SF_AIR, 4f
    BNEB w24, chorus_plant, 5f
    mov w25, #1                 ; height
1:  NBI x0, x19, DD
    sub x0, x0, w25, uxtw
    bl _bx_get
    mov w24, w0
    BEQB w24, chorus_plant, 2f
    BNTAG w24, supports_chorus_flower, 3f
    mov w23, #2
    b 3f
2:  add w25, w25, #1
    cmp w25, #5
    b.lo 1b
3:  cmp w25, #2
    b.lt 4f
    mov w1, #4
    add w1, w1, w23, lsr #1
    bl _bx_rand
    cmp w25, w0
    b.gt 5f
4:  orr w23, w23, #1
5:  DEFN w24, chorus_plant
    tbz w23, #0, 6f
    mov x0, x21
    mov w1, #-1
    bl bt_sidesempty
    cbz w0, 6f
    NBI x0, x21, DU
    bl _bx_get
    BNSF w0, SF_AIR, 6f
    mov x0, x19
    bl bt_chorusplant
    mov x0, x21
    mov w1, w22
    bl bt_chorusflower
    b Lret
6:  cmp w22, #4
    b.ge 9f
    RND 4
    add w25, w0, w23, lsr #1    ; attempts
    mov w26, #0
7:  cbz w25, 8f
    sub w25, w25, #1
    RND 4
    ADR x9, _bx_horiz
    ldrb w27, [x9, w0, uxtw]
    NB x24, x19, w27
    NEMPTY x24, 7b
    GETI x24, DD
    BNSF w0, SF_AIR, 7b
    mov x0, x24
    eor w1, w27, #1
    bl bt_sidesempty
    cbz w0, 7b
    mov x0, x24
    add w1, w22, #1
    bl bt_chorusflower
    mov w26, #1
    b 7b
8:  cbz w26, 9f
    mov x0, x19
    bl bt_chorusplant
    b Lret
9:  SP w20, age, #5
    SETF 2
    mov x0, x19
    mov w1, #1034
    mov w2, #0
    bl _bx_levent
    b Lret
bt_sidesempty:                  ; (x0 P, w1 direction to leave out) -> 1 when the others are air
    PRO
    mov x19, x0
    mov w20, w1
    mov w21, #DN
1:  cmp w21, w20
    b.eq 2f
    GETN x19, w21
    BNSF w0, SF_AIR, Lret0
2:  add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    b Lret1
bt_chorusflower:                ; (x0 P, w1 age): put a flower there
    PRO
    mov x19, x0
    mov w21, w1
    BLKOF w9, w20
    DEFB w20, w9
    SP w20, age, w21
    SETF 2
    mov x0, x19
    mov w1, #1033
    mov w2, #0
    bl _bx_levent
    b Lret
bt_chorusplant:                 ; (x0 P): the flower becomes a stem connected to what is around
    PRO
    mov x19, x0
    DEFN w20, chorus_plant
    mov w23, #0
1:  GETN x19, w23
    mov w24, w0
    mov w25, #1
    BEQB w24, chorus_plant, 2f
    BEQB w24, chorus_flower, 2f
    mov w25, #0
    cbnz w23, 2f
    mov w0, w24
    mov w1, #T_supports_chorus_plant
    bl _bx_tag
    mov w25, w0
2:  mov w0, w20
    mov w1, w23
    mov w2, w25
    bl _bx_dirset
    mov w20, w0
    add w23, w23, #1
    cmp w23, #6
    b.lo 1b
    SETF 2
    b Lret

; ---------------------------------------------------------------- time of day (level/timeline.rs)
; bt_day() -> w0 time of day, -1 where the dimension has no day
bt_day:
    ldr x9, [x28, #BX_LVL]
    ldr w10, [x9, #LVL_DIM]
    cbnz w10, 1f
    ldr x0, [x9, #LVL_DAYTIME]
    mov x11, #24000
    sdiv x10, x0, x11
    msub x0, x10, x11, x0
    cmp x0, #0
    add x10, x0, x11
    csel x0, x10, x0, lt
    ret
1:  mov w0, #-1
    ret
; bt_bloom() -> 1 eyeblossoms open now, 0 closed, -1 as they are
bt_bloom:
    str x30, [sp, #-16]!
    bl bt_day
    ldr x30, [sp], #16
    tbnz w0, #31, 1f
    mov w9, #12600
    sub w0, w0, w9
    mov w9, #23401-12600
    cmp w0, w9
    cset w0, lo
1:  ret
bt_trail:                       ; the four draws of the trail particle, which itself is not shown
    str x30, [sp, #-16]!
    bl _bx_randd
    bl _bx_randd
    bl _bx_randd
    bl _bx_randd
    ldr x30, [sp], #16
    ret
RNDT rk_eye, Eyeblossom
    mov w2, #1
    b bt_eye
TICKS tk_eye, Eyeblossom
    mov w2, #0
; x19, w20, w2 = long sound: EyeblossomBlock.tryChangingState and its wave over the neighbours
bt_eye:
    mov w21, w2
    bl bt_bloom
    TBNZ w0, #31, Lret
    mov w22, w0
    BLKOF w9, w20
    NBLK w10, open_eyeblossom
    cmp w9, w10
    cset w9, eq
    cmp w9, w22
    b.eq Lret
    DEFN w1, open_eyeblossom
    DEFN w9, closed_eyeblossom
    cmp w22, #0
    csel w1, w1, w9, ne
    mov x0, x19
    bl _bx_set3
    GEV x19, block_change
    bl bt_trail
    ; same flowers near, by chunk column and section, then y, z, x
    mov w23, #0                 ; section of the box: x << 2 | z << 1 | y
1:  mov w24, #-2
2:  mov w25, #-3
3:  mov w26, #-3
4:  UNP x19
    sub w9, w1, #3              ; how far the block's section is from the box's first
    add w10, w1, w26
    asr w9, w9, #4
    asr w10, w10, #4
    sub w9, w10, w9
    ubfx w11, w23, #2, #1
    cmp w9, w11
    b.ne 5f
    sub w9, w3, #3
    add w10, w3, w25
    asr w9, w9, #4
    asr w10, w10, #4
    sub w9, w10, w9
    ubfx w11, w23, #1, #1
    cmp w9, w11
    b.ne 5f
    sub w9, w2, #2
    add w10, w2, w24
    asr w9, w9, #4
    asr w10, w10, #4
    sub w9, w10, w9
    and w11, w23, #1
    cmp w9, w11
    b.ne 5f
    mov x0, x19
    mov w1, w26
    mov w2, w24
    mov w3, w25
    bl _bx_offs
    mov x27, x0
    GET x27
    cmp w0, w20
    b.ne 5f
    mul w9, w26, w26
    madd w9, w25, w25, w9
    madd w9, w24, w24, w9
    scvtf d0, w9
    fsqrt d0, d0
    fmov d1, #5.0
    fmul d1, d0, d1
    fmov d2, #10.0
    fmul d2, d0, d2
    fcvtzs w9, d1
    fcvtzs w1, d2
    str w9, [sp, #-16]!
    sub w1, w1, w9
    add w1, w1, #1
    bl _bx_rand
    ldr w9, [sp], #16
    add w2, w0, w9
    mov x0, x27
    mov w1, w20
    bl _bx_ltick
5:  add w26, w26, #1
    cmp w26, #3
    b.le 4b
    add w25, w25, #1
    cmp w25, #3
    b.le 3b
    add w24, w24, #1
    cmp w24, #2
    b.le 2b
    add w23, w23, #1
    cmp w23, #8
    b.lo 1b
    cmp w22, #0
    mov w1, #SND_block_eyeblossom_open
    mov w9, #SND_block_eyeblossom_close
    csel w1, w1, w9, ne
    mov w10, #SND_block_eyeblossom_open_long
    mov w11, #SND_block_eyeblossom_close_long
    csel w10, w10, w11, ne
    cmp w21, #0
    csel w1, w10, w1, ne
    mov x0, x19
    bl _bx_snd
    b Lret
RNDT rk_pot, FlowerPot
    BEQB w20, potted_open_eyeblossom, 1f
    BNEB w20, potted_closed_eyeblossom, Lret
    mov w21, #0
    b 2f
1:  mov w21, #1
2:  bl bt_bloom
    TBNZ w0, #31, Lret
    cmp w0, w21
    b.eq Lret
    DEFN w1, potted_open_eyeblossom
    DEFN w9, potted_closed_eyeblossom
    cmp w21, #0
    csel w1, w1, w9, eq
    mov x0, x19
    bl _bx_set3
    bl bt_trail
    cmp w21, #0
    mov w1, #SND_block_eyeblossom_open_long
    mov w9, #SND_block_eyeblossom_close_long
    csel w1, w1, w9, eq
    mov x0, x19
    bl _bx_snd
    b Lret
RNDT rk_turtle, TurtleEgg
    bl bt_day
    mov w9, #21062
    sub w0, w0, w9
    cmp w0, #21905-21062
    LF s1, 0.002
    b.hs 1f
    fmov s1, #1.0
1:  str s1, [sp, #-16]!
    bl _bx_randf
    ldr s1, [sp], #16
    fcmp s0, s1
    b.pl Lret
    GETI x19, DD
    BNTAG w0, sand, Lret
    GP w20, hatch
    mov w21, w0
    cmp w21, #2
    b.ge 2f
    SNDR entity_turtle_egg_crack, 0.7, 0.9, 0.2
    add w21, w21, #1
    SP w20, hatch, w21
    SETF 2
    GEV x19, block_change
    b Lret
2:  SNDR entity_turtle_egg_hatch, 0.7, 0.9, 0.2
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    GEV x19, block_destroy
    GP w20, eggs
    mov w21, w0
3:  cmp w21, #0
    b.le 4f
    mov x0, x19
    mov w1, #2001
    mov w2, w20
    bl _bx_levent
    sub w21, w21, #1
    b 3b
4:  NOTIFY HATCH_TURTLES
    b Lret
RNDT rk_ghast, DriedGhast
    BSF w20, SF_WATERLOGGED, 1f
    GP w20, hydration
    cmp w0, #0
    b.le Lret
1:  mov x0, x19
    mov w1, w20
    bl _bx_hastick
    cbnz w0, Lret
    TSELF 5000
    b Lret

; ---------------------------------------------------------------- dripstone, icicles, sulfur spikes (level/speleothem.rs)
; bt_istip(w0 state, w1 merged tips too) -> 1
bt_istip:
    PRO
    mov w20, w0
    mov w21, w1
    BNISA w20, Speleothem, Lret0
    BNTAG w20, speleothems, Lret0
    GP w20, thickness
    cmp w0, #THICK_TIP
    b.eq Lret1
    cmp w0, #THICK_MERGE
    cset w0, eq
    and w0, w0, w21
    b Lret
; bt_findtip(x0 P, w1 state, w2 steps) -> x0 P of the free tip, -1 none
bt_findtip:
    PRO
    ARGS
    mov w0, w20
    mov w1, #0
    bl bt_istip
    cbnz w0, 3f
    GP w20, vertical_direction
    mov w22, w0
1:  subs w21, w21, #1
    b.le LtipN
    NB x19, x19, w22
    GET x19
    mov w23, w0
    mov w1, #0
    bl bt_istip
    cbnz w0, 3f
    mov x0, x19
    bl bt_inheight
    cbz w0, LtipN
    SAMEB w23, w20
    b.ne LtipN
    GP w23, vertical_direction
    cmp w0, w22
    b.eq 1b
LtipN:
    mov x0, #-1
    b Lret
3:  mov x0, x19
    b Lret
bt_iciclemelts:                 ; (x0 P) -> IcicleBlock: would melt there
    PRO
    mov x19, x0
    bl _bx_evap
    cbnz w0, Lret1
    mov x0, x19
    bl _bx_blight
    cmp w0, #4
    b.gt Lret1
    GETI x19, DD
    BTAG w0, melts_icicle_above, Lret1
    sub x0, x19, #2
    bl _bx_get
    BTAG w0, melts_icicle_above, Lret1
    b Lret0
RNDT rk_spel, Speleothem
    GP w20, vertical_direction
    mov w21, w0                 ; 0 hangs, 1 stands
    BNISA w20, Icicle, 3f
    eor w9, w21, #1
    GETN x19, w9
    SAMEB w0, w20
    b.ne 3f                     ; the first one stays
    mov x0, x19
    bl bt_iciclemelts
    cbz w0, 3f
    cbnz w21, 1f
    mov w0, w20
    mov w1, #1
    bl bt_istip
    cbz w0, 2f
    GETI x19, DD
    BSF w0, SF_AIR, 2f
1:  DESTROY 0
    b Lret
2:  mov x0, x19
    mov w1, w20
    bl _bx_stalactite
    b Lret
3:  BNISA w20, PointedDripstone, 4f
    bl _bx_randf
    mov x0, x19
    mov w1, w20
    bl bt_transfer
4:  GETI x19, DU
    SAMEB w0, w20
    cset w22, ne
    bl _bx_randf
    LF s1, 0.011377778
    fcmp s0, s1
    b.pl Lret
    cbnz w21, Lret
    cbz w22, Lret
    mov x0, x19
    mov w1, w20
    bl bt_spelgrow
    b Lret
; bt_transfer(x0 P, w1 state, s0 draw): PointedDripstoneBlock.maybeTransferFluid
bt_transfer:
    PRO 16
    ARGS
    str s0, [sp]
    LF s1, 0.17578125
    fcmp s0, s1
    b.gt Lret
    mov w0, w20
    mov w1, #DD
    bl bt_spelwith
    cbz w0, Lret
    GETI x19, DU
    SAMEB w0, w20
    b.eq Lret
    mov x0, x19
    mov w1, w20
    bl bt_dripfluid
    lsr w9, w0, #8
    cmp w9, #8
    b.ne Lret
    and w21, w0, #0xff
    mov x22, x1
    mov w23, w2
    ldr s0, [sp]
    LF s1, 0.17578125
    LF s2, 0.05859375
    cmp w21, #1
    fcsel s1, s1, s2, eq
    fcmp s0, s1
    b.pl Lret
    mov x0, x19
    mov w1, w20
    mov w2, #11
    bl bt_findtip
    cmn x0, #1
    b.eq Lret
    mov x24, x0                 ; tip
    BNEB w23, mud, 1f
    cmp w21, #1
    b.ne 1f
    mov x0, x22
    mov w1, w23
    mov w2, #NF_PUSH_UP
    bl _bx_notify
    DEFN w1, clay
    mov x0, x22
    bl _bx_set3
    GEV x22, block_change
    mov x0, x24
    mov w1, #1504
    mov w2, #0
    bl _bx_levent
    b Lret
1:  mov x25, x24
    mov w26, #10
2:  NBI x25, x25, DD
    GET x25
    mov w23, w0
    mov w1, w21
    bl bt_canfill
    cbnz w0, 3f
    mov x0, x25
    bl bt_inheight
    cbz w0, Lret
    mov w0, w23
    bl bt_dripthrough
    cbz w0, Lret
    subs w26, w26, #1
    b.ne 2b
    b Lret
3:  mov x0, x24
    mov w1, #1504
    mov w2, #0
    bl _bx_levent
    sub w9, w24, w25            ; the y difference: same column
    add w2, w9, #50
    mov x0, x25
    mov w1, w23
    bl _bx_ltick
    b Lret
; bt_spelgrow(x0 P, w1 state): growStalactiteOrStalagmiteIfPossible
bt_spelgrow:
    PRO
    ARGS
    BEH x9, w20
    ldrh w21, [x9, #BH_LINK]
    cbz w21, Lret
    sub w21, w21, #1
    GETI x19, DU
    BLKOF w0, w0
    cmp w0, w21
    b.ne Lret
    mov w22, #2
    BISA w20, SulfurSpike, 2f
    mov w22, #4
    BISA w20, Icicle, 1f
    mov w22, #7
    BNISA w20, PointedDripstone, 2f
    add x0, x19, #2
    bl _bx_get
    FLU w0, w0
    mov w9, #0x801
    and w0, w0, #~0x8000
    cmp w0, w9
    b.ne Lret
    b 2f
1:  mov x0, x19
    bl bt_iciclemelts
    cbnz w0, Lret
2:  mov x0, x19
    mov w1, w20
    mov w2, w22
    bl bt_findtip
    cmn x0, #1
    b.eq Lret
    mov x19, x0
    GET x19
    mov w23, w0
    bl bt_hangtip
    cbz w0, Lret
    mov x0, x19
    mov w1, w23
    mov w2, w20
    bl bt_tipcan
    cbz w0, Lret
    BNISA w20, Icicle, 3f
    RND 1
    b 4f
3:  bl _bx_randb
    cbz w0, 5f
4:  mov x0, x19
    mov w1, w20
    mov w2, #DD
    bl bt_spelto
    b Lret
5:  mov w22, #10                ; a stalagmite below
6:  NBI x19, x19, DD
    GET x19
    mov w23, w0
    FLU w9, w23
    cbnz w9, Lret
    mov w0, w23
    mov w1, w20
    mov w2, #DU
    bl bt_freetip
    cbz w0, 7f
    mov x0, x19
    mov w1, w23
    mov w2, w20
    bl bt_tipcan
    cbz w0, 7f
    mov x0, x19
    b 8f
7:  BLKOF w1, w20
    mov x0, x19
    mov w2, #DU
    bl _bx_spelvalid
    cbz w0, 9f
    NBI x0, x19, DD
    bl _bx_waterat
    cbnz w0, 9f
    NBI x0, x19, DD
8:  mov w1, w20
    mov w2, #DU
    bl bt_spelto
    b Lret
9:  BNISA w20, PointedDripstone, 91f
    mov w0, w23
    bl bt_dripthrough
    cbz w0, Lret
91: subs w22, w22, #1
    b.ne 6b
    b Lret
bt_freetip:                     ; (w0 state, w1 state of the kind, w2 direction) -> an unmerged tip of that kind and direction
    PRO
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w1, #0
    bl bt_istip
    cbz w0, Lret0
    SAMEB w20, w21
    b.ne Lret0
    GP w20, vertical_direction
    cmp w0, w22
    cset w0, eq
    b Lret
bt_tipcan:                      ; (x0 P, w1 tip state, w2 state of the kind) -> canTipGrow
    PRO
    ARGS
    GP w20, vertical_direction
    mov w22, w0
    GETN x19, w22
    mov w23, w0
    FLU w9, w23
    cbnz w9, Lret0
    BSF w23, SF_AIR, Lret1
    mov w0, w23
    mov w1, w21
    eor w2, w22, #1
    bl bt_freetip
    b Lret
bt_spelto:                      ; (x0 P, w1 state of the kind, w2 direction): grow one block from P
    PRO
    ARGS
    NB x22, x19, w21
    GET x22
    mov w23, w0
    mov w1, w20
    eor w2, w21, #1
    bl bt_freetip
    cbz w0, 1f
    BISA w20, Icicle, 1f
    cmp w21, #DD                ; the hanging one is above the standing one
    add x24, x22, #1
    csel x19, x24, x22, eq
    mov x0, x19
    mov w1, w20
    mov w2, #DD
    mov w3, #THICK_MERGE
    bl bt_spelput
    sub x0, x19, #1
    mov w1, w20
    mov w2, #DU
    mov w3, #THICK_MERGE
    bl bt_spelput
    b Lret
1:  BSF w23, SF_AIR, 2f
    BNEB w23, water, Lret
2:  mov x0, x22
    mov w1, w20
    mov w2, w21
    mov w3, #THICK_TIP
    bl bt_spelput
    b Lret
bt_spelput:                     ; (x0 P, w1 state of the kind, w2 direction, w3 thickness)
    PRO
    ARGS
    BLKOF w9, w20
    DEFB w20, w9
    SP w20, vertical_direction, w21
    SP w20, thickness, w22
    GET x19
    FLU w9, w0
    and w9, w9, #~0x8000
    mov w10, #0x801
    cmp w9, w10
    cset w9, eq
    SP w20, waterlogged, w9
    SET3
    b Lret

; ---------------------------------------------------------------- copper
RNDT rk_copper, WeatheringCopperFull
    mov x0, x19
    mov w1, w20
    bl bt_copper
    b Lret
; every block without a random tick of its own: copper doors, chests, bulbs and the like
RNDT rk_other, Block
    BEH x9, w20
    ldrh w9, [x9, #BH_IFACE]
    TBZ w9, #BI_COPPER, Lret
    BNISA w20, Door, 1f
    GP w20, half
    cmp w0, #HALF_UPPER
    b.eq Lret
    b 2f
1:  BNISA w20, Chest, 2f
    GP w20, type
    cmp w0, #CHEST_RIGHT
    b.eq Lret
    FXP VIEWED, 2f
    mov x9, x16
    UNP x19
    ldr x0, [x28, #BX_LVL]
    blr x9
    cbnz w0, Lret
2:  mov x0, x19
    mov w1, w20
    bl bt_copper
    b Lret
bt_copper:                      ; ChangeOverTimeBlock.changeOverTime
    PRO
    ARGS
    bl _bx_randf
    LF s1, 0.05688889
    fcmp s0, s1
    b.pl Lret
    BEH x9, w20
    ldrb w21, [x9, #BH_WAGE]
    mov w22, #0                 ; same
    mov w23, #0                 ; older
    mov w24, #-4
1:  mov w25, #-4
2:  mov w26, #-4
3:  cmp w24, #0
    cneg w9, w24, lt
    cmp w25, #0
    cneg w10, w25, lt
    cmp w26, #0
    cneg w11, w26, lt
    add w9, w9, w10
    add w9, w9, w11
    cbz w9, 5f
    cmp w9, #4
    b.gt 5f
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _bx_offs
    bl _bx_get
    BEH x9, w0
    ldrh w10, [x9, #BH_IFACE]
    tbz w10, #BI_COPPER, 5f
    ldrb w10, [x9, #BH_WAGE]
    cmp w10, w21
    b.lo Lret
    cinc w23, w23, hi
    cinc w22, w22, eq
5:  add w26, w26, #1
    cmp w26, #4
    b.le 3b
    add w25, w25, #1
    cmp w25, #4
    b.le 2b
    add w24, w24, #1
    cmp w24, #4
    b.le 1b
    add w9, w23, #1
    add w10, w9, w22
    scvtf s0, w9
    scvtf s1, w10
    fdiv s0, s0, s1
    fmul s2, s0, s0
    fmov s0, #0.75
    fmov s1, #1.0
    cmp w21, #0
    fcsel s0, s0, s1, eq
    fmul s2, s2, s0
    str s2, [sp, #-16]!
    bl _bx_randf
    ldr s1, [sp], #16
    fcmp s0, s1
    b.pl Lret
    ADR x9, _bx_copnext
    BLKOF w10, w20
    ldrh w0, [x9, w10, uxtw #1]
    cbz w0, Lret
    sub w0, w0, #1
    mov w1, w20
    bl _bx_like
    mov w1, w0
    mov x0, x19
    bl _bx_set3
    b Lret

; _blk_lightning(LVL*, w1 x, w2 y, w3 z): LightningBolt.clearCopperOnLightningStrike for the block struck
FN _blk_lightning
    BXENTER
    PK x19, w1, w2, w3
    GET x19
    mov w20, w0
    BEH x9, w20
    ldrh w9, [x9, #BH_IFACE]
    ubfx w21, w9, #BI_COPPER, #1
    BLKOF w10, w20
    ADR x9, _bx_unwax
    ldrh w9, [x9, w10, uxtw #1]
    orr w9, w9, w21
    cbz w9, 9f
    cbz w21, 2f
    ADR x9, _bx_copprev         ; back to the first stage
    mov w11, #0
1:  ldrh w10, [x9, w10, uxtw #1]
    cbz w10, 11f
    sub w10, w10, #1
    mov w11, w10
    add w11, w11, #1
    b 1b
11: cbz w11, 2f
    sub w0, w11, #1
    mov w1, w20
    bl _bx_like
    mov w1, w0
    mov x0, x19
    bl _bx_set3
2:  RND 3
    add w21, w0, #3             ; walks
3:  mov x22, x19
    RND 8
    add w23, w0, #1             ; steps
4:  mov w24, #10
5:  RND 3
    sub w25, w0, #1
    RND 3
    sub w26, w0, #1
    RND 3
    sub w3, w0, #1
    mov x0, x22
    mov w1, w25
    mov w2, w26
    bl _bx_offs
    mov x25, x0
    GET x25
    mov w26, w0
    BEH x9, w26
    ldrh w9, [x9, #BH_IFACE]
    tbnz w9, #BI_COPPER, 6f
    subs w24, w24, #1
    b.ne 5b
    b 8f
6:  BLKOF w10, w26
    ADR x9, _bx_copprev
    ldrh w0, [x9, w10, uxtw #1]
    cbz w0, 7f
    sub w0, w0, #1
    mov w1, w26
    bl _bx_like
    mov w1, w0
    mov x0, x25
    bl _bx_set3
7:  mov x0, x25
    mov w1, #3002
    mov w2, #-1
    bl _bx_levent
    mov x22, x25
    subs w23, w23, #1
    b.ne 4b
8:  subs w21, w21, #1
    b.ne 3b
9:  LEAVE

; ---------------------------------------------------------------- rain and snow on the ground (Level.tickPrecipitation)
; bt_rainodds() -> s1 the odds that a cauldron catches something, from w22 of _blk_precip
bt_rainodds:
    LF s1, 0.05
    cmp w22, #1
    b.eq 1f
    LF s1, 0.1
1:  ret
; _blk_precip(LVL*, w1 x, w2 y, w3 z of the first free block of a column, w4 bit 0 the water below freezes, bit 1
; snow lies there, w5 falling there: 0 nothing 1 rain 2 snow)
FN _blk_precip
    BXENTER
    PK x19, w1, w2, w3
    mov w21, w4
    mov w22, w5
    NBI x23, x19, DD
    tbz w21, #0, 1f
    DEFN w1, ice
    mov x0, x23
    bl _bx_set3
1:  bl _bx_wet
    cbz w0, 9f
    mov w1, #GR_SNOWLAYERS
    bl _bx_rule
    mov w24, w0
    cmp w24, #0
    b.le 4f
    tbz w21, #1, 4f
    GET x19
    mov w20, w0
    BNEB w20, snow, 3f
    GP w20, layers
    mov w9, #8
    cmp w24, w9
    csel w24, w24, w9, lt
    cmp w0, w24
    b.ge 4f
    mov w25, w0
    NOTIFY PUSH_UP
    add w25, w25, #1
    SP w20, layers, w25
    SET3
    b 4f
3:  DEFN w20, snow
    SET3
4:  cbz w22, 9f
    GET x23
    mov w20, w0
    BISA w20, Cauldron, 6f
    BISA w20, LayeredCauldron, 7f
    b 9f
6:  bl _bx_randf
    bl bt_rainodds
    fcmp s0, s1
    b.pl 9f
    DEFN w20, water_cauldron
    DEFN w9, powder_snow_cauldron
    cmp w22, #1
    csel w20, w20, w9, eq
    b 8f
7:  bl _bx_randf
    bl bt_rainodds
    fcmp s0, s1
    b.pl 9f
    NBLK w9, water_cauldron
    NBLK w10, powder_snow_cauldron
    cmp w22, #1
    csel w9, w9, w10, eq
    BLKOF w10, w20
    cmp w9, w10
    b.ne 9f
    GP w20, level
    cmp w0, #3
    b.eq 9f
    mov w0, w20
    mov w1, #K_level
    bl _bx_cycle
    mov w20, w0
8:  mov x0, x23
    mov w1, w20
    bl _bx_set3
    GEV x23, block_change
9:  LEAVE

; ================================================================ the exported ticks
; _blk_tick(LVL*, w1 x, w2 y, w3 z, w4 block): a scheduled tick is due. Slot 1 of _lvl_hooks. Nothing happens
; when another block is there by now.
FN _blk_tick
    BXENTER
    PK x19, w1, w2, w3
    mov w20, w4
    GET x19
    BLKOF w9, w0
    cmp w9, w20
    b.ne 1f
    mov w1, w0
    mov x0, x19
    bl _bx_tick
1:  LEAVE
; _blk_random(LVL*, w1 x, w2 y, w3 z, w4 state): a random tick of the block and of the lava in it. Slot 3.
FN _blk_random
    BXENTER
    PK x19, w1, w2, w3
    mov w20, w4
    BNSF w20, SF_RANDTICK, 1f
    mov x0, x19
    mov w1, w20
    bl _bx_random
1:  FLU w9, w20
    and w9, w9, #0xff
    cmp w9, #2
    b.ne 2f
    mov x0, x19
    bl _bx_lavarandom
2:  LEAVE
; _blk_event(LVL*, w1 x, w2 y, w3 z, w4 block, w5 a, w6 b) -> 1 handled: tell the clients. Slot 4.
FN _blk_event
    BXENTER
    PK x19, w1, w2, w3
    mov w20, w4
    mov w21, w5
    mov w22, w6
    GET x19
    BLKOF w9, w0
    cmp w9, w20
    b.ne 1f
    mov w1, w0
    mov x0, x19
    mov w2, w21
    mov w3, w22
    bl _bx_event
    LEAVE
1:  mov w0, #0
    LEAVE
ON ev_pot, EVENT, DecoratedPot       ; DecoratedPotBlockEntity.triggerEvent: 1, a WobbleStyle
    cmp w2, #1
    ccmp w3, #2, #2, eq
    cset w0, lo
    ret
ONF ev_sulfur, EVENT, PotentSulfur
    NOTIFY SULFUR_ERUPT              ; the plume counts from now
    b Lret1

; _blk_break(LVL*, w1 x, w2 y, w3 z, w4 bit 0 creative, bit 1 the right tool) -> w0 the state that was broken, -1
; when nothing was: ServerPlayerGameMode.destroyBlock with playerWillDestroy, without the drops of the block itself
; and what a tool or its wear does (level/hooks.rs player_destroy)
FN _blk_break
    BXENTER
    PK x19, w1, w2, w3
    mov w21, w4
    GET x19
    mov w20, w0
    BNSF w20, SF_AIR, 1f
    b 98f
1:  BNISA w20, CreakingHeart, 11f
    ldr x0, [x28, #BX_LVL]              ; CreakingHeartBlock.playerWillDestroy
    UNP x19
    and w4, w21, #1
    bl _creak_broken
11: BISA w20, DoublePlant, 2f
    BNISA w20, Door, 3f
    cmp w21, #2                 ; creative, or the wrong tool
    b.eq 3f
    b 21f
2:  tbz w21, #0, 3f
21: GP w20, half
    cmp w0, #HALF_UPPER
    b.ne 3f
    NBI x22, x19, DD
    GET x22
    mov w23, w0
    SAMEB w23, w20
    b.ne 3f
    GP w23, half
    cmp w0, #HALF_LOWER
    b.ne 3f
    ldr w24, [x28, #BX_AIRST]
    BNFTAG w23, water, 22f
    DEFN w24, water
22: mov x0, x22
    mov w1, w24
    mov w2, #35
    bl _bx_set
    mov x0, x22
    mov w1, #2001
    mov w2, w23
    bl _bx_levent
3:  tbz w21, #0, 5f
    BNISA w20, AbstractBed, 4f
    GP w20, part
    cmp w0, #PART_FOOT
    b.ne 4f
    GP w20, facing
    NB x22, x19, w0
    GET x22
    mov w23, w0
    SAMEB w23, w20
    b.ne 4f
    GP w23, part
    cmp w0, #PART_HEAD
    b.ne 4f
    ldr w1, [x28, #BX_AIRST]
    mov x0, x22
    mov w2, #35
    bl _bx_set
    mov x0, x22
    mov w1, #2001
    mov w2, w23
    bl _bx_levent
4:  BNISA w20, PistonHead, 6f
    GP w20, facing
    eor w9, w0, #1
    NB x22, x19, w9
    GET x22
    mov w1, w0
    mov w0, w20
    bl _bx_headfits
    cbz w0, 6f
    mov x0, x22
    mov w1, #0
    bl _bx_destroy
    b 6f
5:  BNISA w20, Tnt, 6f
    GP w20, unstable
    cmp w0, #1
    b.ne 6f
    mov x0, x19
    bl _bx_tnt
6:  mov x0, x19
    mov w1, #2001
    mov w2, w20
    bl _bx_levent
    GEV x19, block_destroy, w20
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    cbz w0, 97f                 ; the upper half of a door fell with the lower one: broken all the same
    BNEB w20, moving_piston, 97f
    GP w20, facing
    eor w9, w0, #1
    NB x22, x19, w9
    GET x22
    mov w23, w0
    BNISA w23, PistonBase, 97f
    GP w23, extended
    cmp w0, #1
    b.ne 97f
    mov x0, x22
    mov w1, #0
    bl _bx_remove
97: mov w0, w20
    LEAVE
98: mov w0, #-1
    LEAVE

; _blk_landed(LVL*, w1 x, w2 y, w3 z, w4 state, w5 bit 0 it is stuck in water, bit 1 silent) -> w0 state now there,
; -1 broken: drop it, -2 wait, a piston is moving there (level/falling.rs falling_block_landed)
FN _blk_landed
    BXENTER PC_SIZE+16
    PK x19, w1, w2, w3
    mov w20, w4
    mov w21, w5
    GET x19
    mov w22, w0
    BNEB w22, moving_piston, 1f
    mov w0, #-2
    LEAVE
1:  mov x23, sp                 ; a directional placement context from below
    mov x0, x23
    mov w1, #0
    mov x2, #PC_SIZE
    bl _memset
    str x19, [x23, #PC_POS]
    str x19, [x23, #PC_HITPOS]
    UNP x19
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x23, #PC_HIT]
    str d2, [x23, #PC_HIT+16]
    mov w9, #DU
    str w9, [x23, #PC_FACE]
    mov w9, #(1<<PCF_DIRECT)
    orr w9, w9, #(1<<PCF_REPLACE)
    str w9, [x23, #PC_FLAGS]
    str wzr, [x23, #PC_DIR]
    mov x0, x19
    mov w1, w22
    mov x2, x23
    bl _bx_replace
    cbz w0, 8f
    mov w0, w20
    mov w1, #C_ConcretePowder
    bl _bx_isa
    mov w24, w0
    mov x0, x19
    mov w1, w20
    bl _bx_survive
    cbz w0, 8f
    tst w24, w21                ; powder that got wet stays
    b.ne 2f
    GETI x19, DD
    bl _bx_free
    cbnz w0, 8f
2:  mov w25, w20
    BNFTAG w22, water, 3f
    SP w25, waterlogged, #1
3:  mov x0, x19
    mov w1, w25
    bl _bx_set3
    cbz w0, 8f
    cbz w24, 5f
    BFTAG w22, water, 4f
    mov x0, x19
    bl _bx_concwater
    cbz w0, 6f
4:  BEH x9, w20
    ldrh w9, [x9, #BH_LINK]
    cbz w9, 6f
    sub w9, w9, #1
    DEFB w1, w9
    mov x0, x19
    bl _bx_set3
    b 6f
5:  tbnz w21, #1, 6f
    BNISA w20, Anvil, 6f
    mov x0, x19
    mov w1, #1031
    mov w2, #0
    bl _bx_levent
6:  GET x19
    LEAVE
8:  mov w0, #-1
    LEAVE

; ================================================================ init
; _bx_init_tick(): copper stages and wax by name. Tables of block + 1, 0 none.
FN _bx_init_tick
    PRO
    mov w19, #0
1:  ldr x9, [x28, #BX_BK]
    lsl w10, w19, #6
    add x9, x9, w10, uxtw
    ldr w0, [x9, #BK_NAME]
    bl _pack_str
    mov x20, x0
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 9f
    add x20, x20, #10
    CSTR x1, "waxed_"
    mov x0, x20
    mov x2, #6
    bl _strncmp
    cbnz w0, 2f
    CSTR x0, ""
    add x1, x20, #6
    bl bt_named
    ADR x9, _bx_unwax
    strh w0, [x9, w19, uxtw #1]
    cbz w0, 9f
    sub w0, w0, #1
    ADR x9, _bx_wax
    add w10, w19, #1
    strh w10, [x9, w0, uxtw #1]
    b 9f
2:  ldr x9, [x28, #BX_BEH]
    add w10, w19, w19, lsl #1
    ubfiz x10, x10, #4, #32
    add x9, x9, x10
    ldrh w10, [x9, #BH_IFACE]
    tbz w10, #BI_COPPER, 9f
    mov x0, x20
    CSTR x1, "copper_block"
    bl _strcmp
    cbnz w0, 3f
    CSTR x0, "exposed_copper"
    CSTR x1, ""
    b 6f
3:  mov x0, x20
    CSTR x1, "exposed_"
    mov x2, #8
    bl _strncmp
    cbnz w0, 4f
    CSTR x0, "weathered_"
    add x1, x20, #8
    b 6f
4:  mov x0, x20
    CSTR x1, "weathered_"
    mov x2, #10
    bl _strncmp
    cbnz w0, 5f
    CSTR x0, "oxidized_"
    add x1, x20, #10
    b 6f
5:  mov x0, x20
    CSTR x1, "oxidized_"
    mov x2, #9
    bl _strncmp
    cbz w0, 9f
    CSTR x0, "exposed_"
    mov x1, x20
6:  bl bt_named
    cbz w0, 9f
    ADR x9, _bx_copnext
    strh w0, [x9, w19, uxtw #1]
    sub w0, w0, #1
    ADR x9, _bx_copprev
    add w10, w19, #1
    strh w10, [x9, w0, uxtw #1]
9:  add w19, w19, #1
    ldr w9, [x28, #BX_NB]
    cmp w19, w9
    b.lo 1b
    b Lret
bt_named:                       ; (x0, x1 the two halves of a path) -> w0 block + 1, 0 none
    PRO 16
    stp x0, x1, [sp]
    ADR x0, bt_buf
    mov x1, #128
    CSTR x2, "minecraft:%s%s"
    bl _snprintf
    ADR x0, bt_buf
    bl _blk_find
    add w0, w0, #1
    b Lret
.zerofill __DATA,__bss,bt_buf,128,3
.globl _bx_copnext, _bx_copprev, _bx_wax, _bx_unwax
.zerofill __DATA,__bss,_bx_copnext,MAXB*2,3
.zerofill __DATA,__bss,_bx_copprev,MAXB*2,3
.zerofill __DATA,__bss,_bx_wax,MAXB*2,3
.zerofill __DATA,__bss,_bx_unwax,MAXB*2,3

EXITS

; a program without creaking.s
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _creak_broken
    .globl \f
    .weak_definition \f
    .p2align 2
\f:
    mov w0, #0
    ret
.endr
.text
