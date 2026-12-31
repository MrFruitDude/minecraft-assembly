; Redstone: signals, wire, torches, repeaters, comparators, observers, plates, buttons, doors, lamps, rails,
; tripwire, shelves and pistons. After reference/horizon crates/horizon-world/src/level/{redstone,pistons,rails,
; shelf,signals,hooks,tick}.rs. Handlers and macros: blk.inc. Orientations matter only with the redstone
; experiments, which are not ported, so every update here is the plain one.
.include "blk.inc"
.include "sculkweak.inc"
.include "ge.inc"
EXITS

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
.macro DROPIT
    mov x0, x19
    mov w1, w20
    bl _bx_drop
.endm
.macro IFSAME lab
    SAMEB w20, w21
    b.eq \lab
.endm
.macro HASTICK lab              ; branch when a tick of the block is queued
    mov x0, x19
    mov w1, w20
    bl _bx_hastick
    cbnz w0, \lab
.endm
.macro WILLTICK lab
    mov x0, x19
    mov w1, w20
    bl _bx_willtick
    cbnz w0, \lab
.endm
; every neighbour of \xp hears of block \wb
.macro UPD xp, wb
    mov x0, \xp
    mov w1, \wb
    bl _bx_upd
.endm
.macro HASSIG xp
    mov x0, \xp
    bl _bx_hassig
.endm

; ---------------------------------------------------------------- records that outlive a call
; what each comparator gives off (ComparatorBlockEntity.output): open addressing, {LVL*, P, u32 output}
.set CO_LVL, 0
.set CO_P, 8
.set CO_OUT, 16
.set CO_SIZE, 24
.zerofill __DATA,__bss,rs_ctab,8,3
.zerofill __DATA,__bss,rs_ccap,4,2          ; slots, a power of two
.zerofill __DATA,__bss,rs_cnum,4,2
; when torches went out (RedstoneTorchBlock.RECENT_TOGGLES), oldest first: {LVL*, P, i64 time}
.set TGMAX, 4096
.zerofill __DATA,__bss,rs_tog,8,3            ; the list, made with the first one
.zerofill __DATA,__bss,rs_ntog,4,2
; moving piston block entities in the order they tick
.set MP_LVL, 0
.set MP_P, 8
.set MP_MOVED, 16       ; u32 state
.set MP_DIR, 20         ; u32
.set MP_EXT, 24         ; u32 extending
.set MP_SRC, 28         ; u32 the piston's own base or head
.set MP_PROG, 32        ; f32 progress
.set MP_PROGO, 36       ; f32 before the last tick
.set MP_LAST, 40        ; i64 game time of the last tick
.set MP_ID, 48          ; u64
.set MP_DEATH, 56        ; u32 ticks a client has waited for the server's block
.set MP_SIZE, 64
.zerofill __DATA,__bss,rs_mp,8,3
.globl _blk_npistons, _blk_pushdir
.zerofill __DATA,__bss,_blk_npistons,4,2 ; how many move, in all levels
.zerofill __DATA,__bss,_blk_pushdir,4,2  ; 1 + the way a piston pushes an entity right now, 0 none
.zerofill __DATA,__bss,rs_mpcap,4,2
.zerofill __DATA,__bss,rs_mpid,8,3
; {address, bytes} of what belongs to the level in place, ended by 0: another loaded level's takes its place while that
; one ticks (dimension.s). Every other variable here is the same for all levels, or lives only within one call
.section __DATA,__const
.p2align 3
.globl _blk_level
_blk_level:
    .quad rs_ctab, 8
    .quad rs_ccap, 4
    .quad rs_cnum, 4
    .quad rs_tog, 8
    .quad rs_ntog, 4
    .quad rs_mp, 8
    .quad _blk_npistons, 4
    .quad rs_mpcap, 4
    .quad 0
.text
.p2align 2

FN _bx_init_redstone
    mov w9, #1
    str w9, [x28, #BX_WIRESIG]
    ret

; rs_chash(x0 P) -> x9 slot, x10 table, w11 mask. Slot: the entry of P in this level or the free one where it goes;
; x12 = its level (0 free). Leaf, x9-x15.
rs_chash:
    ADR x10, rs_ctab
    ldr x10, [x10]
    ADR x11, rs_ccap
    ldr w11, [x11]
    sub w11, w11, #1
    ldr x13, [x28, #BX_LVL]
    MOV64 x14, 0x9E3779B97F4A7C15
    eor x9, x0, x13, lsl #3
    mul x9, x9, x14
    lsr x9, x9, #32
    mov w15, #CO_SIZE
1:  and w9, w9, w11
    umaddl x14, w9, w15, x10
    ldp x12, x15, [x14]
    cbz x12, 2f
    cmp x12, x13
    ccmp x15, x0, #0, eq
    b.eq 2f
    add w9, w9, #1
    mov w15, #CO_SIZE
    b 1b
2:  mov x9, x14
    ret
; _bx_cmpget(x0 P) -> w0 the stored output of the comparator there
FN _bx_cmpget
    ADR x9, rs_ctab
    ldr x9, [x9]
    cbz x9, 1f
    str x30, [sp, #-16]!
    bl rs_chash
    ldr x30, [sp], #16
    cbz x12, 1f
    ldr w0, [x9, #CO_OUT]
    ret
1:  mov w0, #0
    ret
; _bx_cmpset(x0 P, w1 output) -> w0 the one before
FN _bx_cmpset
    PRO
    ARGS
    ADR x22, rs_ccap
    ldr w23, [x22]
    ADR x9, rs_cnum
    ldr w9, [x9]
    cmp w23, w9, lsl #1
    b.hi 3f
    ; twice as many slots, 1024 at first
    ADR x24, rs_ctab
    ldr x25, [x24]
    mov w9, #512
    cmp w23, #0
    csel w9, w23, w9, ne
    lsl w9, w9, #1
    str w9, [x22]
    mov w0, w9
    mov w1, #CO_SIZE
    bl _calloc
    str x0, [x24]
    mov x26, x25
    ldr x27, [x28, #BX_LVL]
1:  cbz w23, 2f
    ldp x9, x0, [x26]
    cbz x9, 11f
    str x9, [x28, #BX_LVL]
    bl rs_chash
    ldp q0, q1, [x26]           ; the second half's tail belongs to the next one: write 24 bytes
    str q0, [x9]
    ldr x10, [x26, #CO_OUT]
    str x10, [x9, #CO_OUT]
11: add x26, x26, #CO_SIZE
    sub w23, w23, #1
    b 1b
2:  str x27, [x28, #BX_LVL]
    mov x0, x25
    bl _free
3:  mov x0, x19
    bl rs_chash
    cbz x12, 4f
    ldr w0, [x9, #CO_OUT]
    str w20, [x9, #CO_OUT]
    b Lret
4:  ldr x10, [x28, #BX_LVL]
    stp x10, x19, [x9]
    str x20, [x9, #CO_OUT]
    ADR x9, rs_cnum
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    b Lret0
; _bx_cmpdrop(x0 P): forgets it. The entries behind it move up so searches still find them.
FN _bx_cmpdrop
    ADR x9, rs_ctab
    ldr x9, [x9]
    cbz x9, 9f
    PRO
    bl rs_chash
    cbz x12, Lret
    mov x19, x9                 ; the hole
    ADR x9, rs_cnum
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
    ldr x20, [x28, #BX_LVL]
    ADR x21, rs_ctab
    ldr x21, [x21]
    ADR x22, rs_ccap
    ldr w22, [x22]
    mov w9, #CO_SIZE
    umaddl x22, w22, w9, x21
    mov x23, x19
    str xzr, [x19]
1:  add x23, x23, #CO_SIZE
    cmp x23, x22
    csel x23, x23, x21, lo
    ldr x24, [x23]
    cbz x24, 2f
    ldr x0, [x23, #CO_P]
    ldr w25, [x23, #CO_OUT]
    str xzr, [x23]              ; take it out and put it back in
    str x24, [x28, #BX_LVL]
    mov x26, x0
    bl rs_chash
    stp x24, x26, [x9]
    str x25, [x9, #CO_OUT]
    b 1b
2:  str x20, [x28, #BX_LVL]
    b Lret
9:  ret

; _blk_forget(LVL*): a level is gone: its comparator outputs, torch times and moving pistons go too
FN _blk_forget
    BXENTER
    mov x19, x0
    ADR x20, rs_ctab
    ldr x20, [x20]
    cbz x20, 3f
1:  ADR x9, rs_ccap             ; one at a time: removing moves others about
    ldr w21, [x9]
    mov x22, x20
2:  cbz w21, 3f
    ldp x9, x0, [x22]
    cmp x9, x19
    b.ne 21f
    bl _bx_cmpdrop
    b 2b
21: add x22, x22, #CO_SIZE
    sub w21, w21, #1
    b 2b
3:  ADR x9, rs_tog
    ldr x9, [x9]
    ADR x10, rs_ntog
    ldr w11, [x10]
    mov w12, #0
    mov x13, x9
4:  cbz w11, 6f
    ldp x14, x15, [x9]
    ldr x16, [x9, #16]
    cmp x14, x19
    b.eq 5f
    stp x14, x15, [x13]
    str x16, [x13, #16]
    add x13, x13, #24
    add w12, w12, #1
5:  add x9, x9, #24
    sub w11, w11, #1
    b 4b
6:  str w12, [x10]
    ADR x9, rs_mp
    ldr x9, [x9]
    ADR x10, _blk_npistons
    ldr w11, [x10]
    mov w12, #0
    mov x13, x9
7:  cbz w11, 9f
    ldr x14, [x9]
    cmp x14, x19
    b.eq 8f
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [x13]
    stp q2, q3, [x13, #32]
    add x13, x13, #MP_SIZE
    add w12, w12, #1
8:  add x9, x9, #MP_SIZE
    sub w11, w11, #1
    b 7b
9:  str w12, [x10]
    LEAVE

; _blk_drop(): nothing of the level in place is needed any more: the memory of _blk_level goes, for all LVL*
FN _blk_drop
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.macro DROP ptr, counts:vararg
    ADR x9, \ptr
    ldr x0, [x9]
    str xzr, [x9]
.irp c, \counts
    ADR x9, \c
    str wzr, [x9]
.endr
    bl _free
.endm
    DROP rs_ctab, rs_ccap, rs_cnum
    DROP rs_tog, rs_ntog
    DROP rs_mp, rs_mpcap, _blk_npistons
    ldp x29, x30, [sp], #16
    ret

; _blk_comparator(LVL*, w1 x, w2 y, w3 z, w4 output or -1 to read) -> w0 the stored output, for loading and saving
FN _blk_comparator
    BXENTER
    PK x0, w1, w2, w3
    tbnz w4, #31, 1f
    mov w1, w4
    bl _bx_cmpset
    LEAVE
1:  bl _bx_cmpget
    LEAVE

; ================================================================ signals (Signals in redstone.rs)
; _bx_conductor(x0 P, w1 state) -> BlockState.isRedstoneConductor: an open shulker box is none
FN _bx_conductor
    STREC x9, w1
    ldrb w9, [x9, #ST_XBITS]
    tbz w9, #0, 1f
    str x30, [sp, #-16]!
    bl _bx_shulker
    ldr x30, [sp], #16
    eor w0, w0, #1
    ret
1:  mov w0, #0
    ret
; _blk_conductor(LVL*, w1 x, w2 y, w3 z) -> 1 if the block there is a redstone conductor: for minecarts
FN _blk_conductor
    BXENTER
    PK x19, w1, w2, w3
    GET x19
    mov w1, w0
    mov x0, x19
    bl _bx_conductor
    LEAVE
; branch when \ws at \xp is / is not a conductor
.macro BCOND xp, ws, lab
    mov x0, \xp
    mov w1, \ws
    bl _bx_conductor
    cbnz w0, \lab
.endm
.macro BNCOND xp, ws, lab
    mov x0, \xp
    mov w1, \ws
    bl _bx_conductor
    cbz w0, \lab
.endm
; rs_source(w0 state) -> 1 isSignalSource now. Leaf, w1, x16, x17
rs_source:
    BEQB w0, redstone_wire, 1f
    STREC x1, w0
    ldrb w0, [x1, #ST_XBITS]
    ubfx w0, w0, #1, #1
    ret
1:  ldr w0, [x28, #BX_WIRESIG]
    ret

; getSignal and getDirectSignal of most blocks: tables made with an empty level around, 4 bits per direction
ON sg_block, SIGNAL, Block
    mov w10, #0
1:  STREC x9, w1
    ldrb w9, [x9, #ST_XBITS]
    tbz w9, #1, 2f
    ldr x9, [x28, #BX_SIG]
    add x9, x9, x10
    add x9, x9, w1, uxtw #3
    ldr w0, [x9]
    lsl w2, w2, #2
    lsr w0, w0, w2
    and w0, w0, #15
    ret
2:  mov w0, #0
    ret
ON dr_block, DIRECT, Block
    mov w10, #4
    b 1b
ON sg_cmp, SIGNAL, Comparator
1:  PRO
    ARGS
    GP w20, facing
    cmp w0, w21
    b.ne Lret0
    GP w20, powered
    cmp w0, #1
    b.ne Lret0
    mov x0, x19
    bl _bx_cmpget
    b Lret
ON dr_cmp, DIRECT, Comparator
    b 1b
ON dr_trapped, DIRECT, TrappedChest
    cmp w2, #DU
    b.eq rs_besignal
    mov w0, #0
    ret
ON sg_be, SIGNAL, TrappedChest, Jukebox, Test
rs_besignal:
    mov w4, w1
    mov w5, w2
    FXP BESIGNAL, 1f
    mov x9, x16
    UNP x0
    ldr x0, [x28, #BX_LVL]
    br x9
1:  mov w0, #0
    ret
; RedStoneWireBlock.getSignal: nothing downwards, and to the sides only where the wire leads
ON sg_wire, SIGNAL, RedstoneWire
1:  ldr w9, [x28, #BX_WIRESIG]
    cbz w9, 2f
    cbz w2, 2f
    PRO
    ARGS
    GP w20, power
    cbz w0, Lret0
    mov w22, w0
    cmp w21, #DU
    b.eq 3f
    mov x0, x19
    mov w1, w20
    eor w2, w21, #1
    bl rs_reaches
    cbz w0, Lret0
3:  mov w0, w22
    b Lret
2:  mov w0, #0
    ret
ON dr_wire, DIRECT, RedstoneWire
    b 1b

; rs_direct(x0 P, w1 dir) -> direct signal of the block there. rs_directto(x0 P) -> strongest one into P
rs_direct:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _bx_get
    STREC x9, w0
    ldrb w9, [x9, #ST_XBITS]
    tbz w9, #1, 1f
    mov w1, w0
    ldp x0, x2, [sp, #16]
    ldp x29, x30, [sp], #32
    b _bx_direct
1:  mov w0, #0
    ldp x29, x30, [sp], #32
    ret
rs_directto:
    PRO
    mov x19, x0
    mov w20, #0                 ; best
    mov w21, #0                 ; dir
1:  NB x0, x19, w21
    mov w1, w21
    bl rs_direct
    cmp w0, w20
    csel w20, w0, w20, gt
    cmp w20, #15
    b.ge LretS
    add w21, w21, #1
    cmp w21, #6
    b.ne 1b
    b LretS
; _bx_sig(x0 P, w1 dir) -> Level.getSignal: of the block, or through it when it conducts
FN _bx_sig
    PRO
    ARGS
    GET x19
    mov w21, w0
    STREC x9, w21
    ldrb w9, [x9, #ST_XBITS]
    and w22, w9, #3
    cbnz w22, 1f
    BNISA w21, Test, Lret0
1:  mov x0, x19
    mov w1, w21
    mov w2, w20
    bl _bx_signal
    mov w23, w0
    tbz w22, #0, 2f
    BNCOND x19, w21, 2f
    mov x0, x19
    bl rs_directto
    cmp w0, w23
    csel w23, w0, w23, gt
2:  mov w0, w23
    b Lret
; _bx_hassig(x0 P) -> Level.hasNeighborSignal. _bx_bestsig(x0 P) -> getBestNeighborSignal
FN _bx_hassig
    PRO
    mov x19, x0
    mov w20, #0
1:  NB x0, x19, w20
    mov w1, w20
    bl _bx_sig
    cbnz w0, Lret1
    add w20, w20, #1
    cmp w20, #6
    b.ne 1b
    b Lret0
FN _bx_bestsig
    PRO
    mov x19, x0
    mov w20, #0
    mov w21, #0
1:  NB x0, x19, w21
    mov w1, w21
    bl _bx_sig
    cmp w0, w20
    csel w20, w0, w20, gt
    cmp w20, #15
    b.ge LretS
    add w21, w21, #1
    cmp w21, #6
    b.ne 1b
    b LretS
; _blk_signal(LVL*, w1 x, w2 y, w3 z) -> w0 the strongest signal into the block, for the rest of the game
FN _blk_signal
    BXENTER
    PK x0, w1, w2, w3
    bl _bx_bestsig
    LEAVE

; getAnalogOutputSignal (vanilla_analog_output)
.macro ANAL name, k, cls:vararg
ON \name, ANALOG, \cls
    mov w0, w1
    mov w1, #K_\k
    b _bx_pget
.endm
ANAL an_honey, honey_level, Beehive
ANAL an_level, level, Composter, LayeredCauldron
ON an_cake, ANALOG, Cake
    str x30, [sp, #-16]!
    GP w1, bites
    mov w1, #7
    sub w0, w1, w0
    lsl w0, w0, #1
    ldr x30, [sp], #16
    ret
ON an_candle, ANALOG, CandleCake
    mov w0, #14
    ret
ON an_lava, ANALOG, LavaCauldron
    mov w0, #3
    ret
ON an_bulb, ANALOG, CopperBulb
    str x30, [sp, #-16]!
    bl _bx_get
    GP w0, lit
1:  cmp w0, #1
    mov w9, #15
    csel w0, w9, wzr, eq
    ldr x30, [sp], #16
    ret
ON an_eye, ANALOG, EndPortalFrame
    str x30, [sp, #-16]!
    GP w1, eye
    b 1b
ON an_anchor, ANALOG, RespawnAnchor     ; floor(charges / 4 * 15)
    str x30, [sp, #-16]!
    GP w1, charges
    mov w1, #15
    mul w0, w0, w1
    lsr w0, w0, #2
    ldr x30, [sp], #16
    ret
ON an_golem, ANALOG, CopperGolemStatue
    str x30, [sp, #-16]!
    GP w1, copper_golem_pose
    add w0, w0, #1
    ldr x30, [sp], #16
    ret
ON an_sensor, ANALOG, SculkSensor, CalibratedSculkSensor   ; the frequency it heard, while it is active
    stp x30, x0, [sp, #-16]!
    GP w1, sculk_sensor_phase
    cmp w0, #PHASE_ACTIVE
    ldp x30, x0, [sp], #16
    b.ne 2f
    str x30, [sp, #-16]!
    UNP x0
    ldr x0, [x28, #BX_LVL]
    bl _lvl_be
    ldr x30, [sp], #16
    cbz x0, 1f
    ldr w0, [x0, #BE_VIBFREQ]
1:  ret
2:  mov w0, #0
    ret
ON an_shelf, ANALOG, Shelf              ; read only from behind: a bit for each of its three places in use
    stp x30, x2, [sp, #-32]!
    str x0, [sp, #16]
    GP w1, facing
    ldp x30, x2, [sp]
    ldr x9, [sp, #16]
    eor w0, w0, #1
    cmp w0, w2
    mov w0, #0
    b.ne 1f
    UNP x9
    ldr x0, [x28, #BX_LVL]
    bl _lvl_be
    mov x9, x0
    mov w0, #0
    cbz x9, 1f
    ldr w10, [x9, #BE_NITEMS]
    cmp w10, #3
    b.ne 1f
    .irp i, 2, 1, 0
    ldr w10, [x9, #BE_ITEMS+\i*SK_SIZE+SK_COUNT]
    cmp w10, #0
    cset w10, gt
    orr w0, w10, w0, lsl #1
    .endr
1:  ldr x30, [sp], #32
    ret
ON an_block, ANALOG, Block              ; what a container holds
    mov w4, w1
    FXP ANALOG, 1f
    mov x9, x16
    UNP x0
    ldr x0, [x28, #BX_LVL]
    br x9
1:  mov w0, #0
    ret
; rs_analog(x0 P, w1 state, w2 dir) -> 0..15
rs_analog:
    str x30, [sp, #-16]!
    bl _bx_analog
    cmp w0, #0
    csel w0, w0, wzr, gt
    mov w1, #15
    cmp w0, #15
    csel w0, w0, w1, lt
    ldr x30, [sp], #16
    ret

; ================================================================ redstone wire
; rs_wdir(w0 wire, w1 dir) -> 1 when it leads that way
rs_wdir:
    str x30, [sp, #-16]!
    bl _bx_dirval
    cmp w0, #WIRE_NONE
    cset w0, ne
    ldr x30, [sp], #16
    ret
; rs_wsides(w0 wire) -> bits by direction where it leads (4 north, 8 south, 16 west, 32 east)
rs_wsides:
    PRO
    mov w20, w0
    mov w21, #0
    mov w22, #DN
1:  mov w0, w20
    mov w1, w22
    bl rs_wdir
    lsl w0, w0, w22
    orr w21, w21, w0
    add w22, w22, #1
    cmp w22, #6
    b.ne 1b
    mov w0, w21
    b Lret
; rs_canup(x0 P) -> 1 when the wire at P may climb: no conductor above
rs_canup:
    str x30, [sp, #-16]!
    NBI x0, x0, DU
    bl _bx_get
    STREC x9, w0
    ldrb w9, [x9, #ST_XBITS]
    and w0, w9, #1
    eor w0, w0, #1
    ldr x30, [sp], #16
    ret
; rs_should(w0 state, w1 dir or -1) -> RedStoneWireBlock.shouldConnectTo
rs_should:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    BEQB w0, redstone_wire, 8f
    STREC x9, w0
    ldrb w9, [x9, #ST_XBITS]
    tbz w9, #1, 9f              ; observers and repeaters are sources too
    tbnz w1, #31, 9f
    BEQB w0, observer, 1f
    BEQB w0, repeater, 2f
    b 8f
1:  GP w0, facing
    ldr w1, [sp, #20]
    cmp w0, w1
    cset w0, eq
    b 7f
2:  GP w0, facing
    ldr w1, [sp, #20]
    eor w0, w0, w1
    cmp w0, #1
    cset w0, ls
    b 7f
8:  mov w0, #1
    b 7f
9:  mov w0, #0
7:  ldp x29, x30, [sp], #32
    ret
; rs_wireon(x0 P, w1 state there) -> 1 when wire can lie on it (canSurviveOn)
rs_wireon:
    BEQB w1, hopper, 1f
    mov w2, #DU
    b _bx_sturdyst
1:  mov w0, #1
    ret
; rs_climbs(x0 P beside the wire, w1 state there) -> 1 when wire above it joins: it may lie there and does
rs_climbs:
    PRO
    ARGS
    BISA w20, TrapDoor, 1f
    mov x0, x19
    mov w1, w20
    bl rs_wireon
    cbz w0, Lret0
1:  GETI x19, DU
    mov w1, #-1
    bl rs_should
    b Lret
; rs_side(x0 P, w1 dir, w2 can climb) -> WIRE_ (getConnectingSide)
rs_side:
    PRO
    ARGS
    NB x22, x19, w20
    GET x22
    mov w23, w0
    cbz w21, 1f
    mov x0, x22
    mov w1, w23
    bl rs_climbs
    cbz w0, 1f
    mov x0, x22
    eor w1, w20, #1
    bl _bx_sturdy
    mov w9, #WIRE_SIDE
    cmp w0, #0
    csel w0, w9, wzr, eq        ; WIRE_UP = 0
    b Lret
1:  mov w0, w23
    mov w1, w20
    bl rs_should
    cbnz w0, Lret1
    BCOND x22, w23, 2f
    GETI x22, DD
    mov w1, #-1
    bl rs_should
    cbnz w0, Lret1              ; WIRE_SIDE = 1
2:  mov w0, #WIRE_NONE
    b Lret
; rs_joins(x0 P, w1 dir, w2 can climb) -> 1: the same as rs_side != none
rs_joins:
    PRO
    ARGS
    NB x22, x19, w20
    GET x22
    mov w23, w0
    mov w1, w20
    bl rs_should
    cbnz w0, Lret1
    BCOND x22, w23, 1f
    GETI x22, DD
    mov w1, #-1
    bl rs_should
    cbnz w0, Lret1
1:  cbz w21, Lret0
    mov x0, x22
    mov w1, w23
    bl rs_climbs
    b Lret
; rs_reaches(x0 P, w1 wire, w2 dir) -> 1 when its present connections lead that way: a straight line also leads
; out of the end where nothing joins
rs_reaches:
    PRO
    ARGS
    mov x0, x19
    bl rs_canup
    mov w22, w0
.macro JOINS wdir
    mov x0, x19
    mov w1, \wdir
    mov w2, w22
    bl rs_joins
.endm
    JOINS w21
    cbnz w0, Lret1
    CW w23, w21
    JOINS w23
    cbnz w0, Lret0
    eor w23, w23, #1
    JOINS w23
    cbnz w0, Lret0
    mov w0, w20
    bl rs_wsides
    cbnz w0, Lret1
    eor w23, w21, #1
    JOINS w23
    b Lret
; _bx_wireconn(w0 wire, x1 P) -> w0 getConnectionState
FN _bx_wireconn
    PRO
    mov w20, w0
    mov x19, x1
    bl rs_wsides
    mov w21, w0
    GP w20, power
    mov w22, w0
    DEFN w20, redstone_wire
    SP w20, power, w22
    mov x0, x19
    bl rs_canup
    mov w22, w0
    ADR x24, _bx_horiz
1:  ldrb w23, [x24], #1
    cmp w23, #0xff
    b.eq 2f
    mov x0, x19
    mov w1, w23
    mov w2, w22
    bl rs_side
    mov w2, w0
    mov w0, w20
    mov w1, w23
    bl _bx_dirset
    mov w20, w0
    b 1b
2:  mov w0, w20
    bl rs_wsides
    orr w9, w0, w21
    cbz w9, LretS               ; it was a dot and stays one
    mov w21, w0
    mov w22, #DN                ; the missing sides of an axis nothing crosses
3:  lsr w9, w21, w22
    tbnz w9, #0, 4f
    mov w9, #0x30               ; west and east
    mov w10, #0x0c
    cmp w22, #DW
    csel w9, w9, w10, lo
    tst w21, w9
    b.ne 4f
    mov w0, w20
    mov w1, w22
    mov w2, #WIRE_SIDE
    bl _bx_dirset
    mov w20, w0
4:  add w22, w22, #1
    cmp w22, #6
    b.ne 3b
    b LretS
; _bx_wirecross(w0 power) -> w0 a wire that leads all four ways
FN _bx_wirecross
    PRO
    mov w21, w0
    DEFN w20, redstone_wire
    SP w20, north, #WIRE_SIDE
    SP w20, south, #WIRE_SIDE
    SP w20, west, #WIRE_SIDE
    SP w20, east, #WIRE_SIDE
    SP w20, power, w21
    b LretS
; updateShape
ONF us_wire, SHAPE, RedstoneWire
    cmp w21, #DU
    b.eq 1f
    b.hi 2f
    mov x0, x22
    mov w1, w23
    bl rs_wireon
    cbz w0, LretA
    b LretS
1:  mov w0, w20
    mov x1, x19
    bl _bx_wireconn
    b Lret
2:  mov x0, x19
    bl rs_canup
    mov w2, w0
    mov x0, x19
    mov w1, w21
    bl rs_side
    mov w24, w0
    mov w0, w20
    bl rs_wsides
    cmp w0, #0x3c
    b.eq 3f
    lsr w9, w0, w21
    and w9, w9, #1
    cmp w24, #WIRE_NONE
    cset w10, ne
    cmp w9, w10
    b.ne 3f
    mov w0, w20
    mov w1, w21
    mov w2, w24
    bl _bx_dirset
    b Lret
3:  GP w20, power
    bl _bx_wirecross
    mov w1, w21
    mov w2, w24
    bl _bx_dirset
    mov x1, x19
    bl _bx_wireconn
    b Lret
; _bx_wire_indirect(x0 P, w1 wire, w2 flags, w3 limit): wires a step up or down beside it look again
FN _bx_wire_indirect
    PRO
    ARGS
    ADR x24, _bx_horiz
1:  ldrb w23, [x24], #1
    cmp w23, #0xff
    b.eq Lret
    mov w0, w20
    mov w1, w23
    bl rs_wdir
    cbz w0, 1b
    NB x25, x19, w23
    GET x25
    BEQB w0, redstone_wire, 1b
    NBI x26, x25, DD
    mov w27, #0
2:  GET x26
    BNEB w0, redstone_wire, 3f
    eor w9, w23, #1
    NB x2, x26, w9
    str x2, [sp, #-16]!
    GET x2
    mov w3, w0
    ldr x2, [sp], #16
    mov x0, x26
    eor w1, w23, #1
    mov w4, w21
    mov w5, w22
    bl _bx_nshape1
3:  cbnz w27, 1b
    mov w27, #1
    NBI x26, x25, DU
    b 2b

; rs_order(x0 P[n], w1 n, x2 out P[n], x3 out u8 index[n]): the order Java's HashMap and HashSet with 16 buckets
; give up to 12 positions: by bucket of BlockPos.hashCode, within one by age. Leaf.
rs_order:
    sub sp, sp, #32
    mov w4, #0
1:  ldr x5, [x0, w4, uxtw #3]
    asr x6, x5, #38             ; x
    and w7, w5, #0xfff
    sub w7, w7, #2048           ; y
    ubfx x8, x5, #12, #26
    mov w9, #0x2000000
    sub w8, w8, w9              ; z
    lsl w9, w8, #5
    sub w9, w9, w8
    add w9, w9, w7
    lsl w10, w9, #5
    sub w10, w10, w9
    add w10, w10, w6
    eor w10, w10, w10, lsr #16
    and w10, w10, #15
    strb w10, [sp, w4, uxtw]
    add w4, w4, #1
    cmp w4, w1
    b.lo 1b
    mov w5, #0                  ; bucket
2:  mov w4, #0
3:  ldrb w6, [sp, w4, uxtw]
    cmp w6, w5
    b.ne 4f
    ldr x7, [x0, w4, uxtw #3]
    str x7, [x2], #8
    strb w4, [x3], #1
4:  add w4, w4, #1
    cmp w4, w1
    b.lo 3b
    add w5, w5, #1
    cmp w5, #16
    b.lo 2b
    add sp, sp, #32
    ret

; rs_wpower(w0 state) -> its power when it is wire, else 0
rs_wpower:
    BNEB w0, redstone_wire, 1f
    mov w1, #K_power
    b _bx_pget
1:  mov w0, #0
    ret
; rs_incoming(x0 P) -> what wires around bring: the strongest one less 1 (getIncomingWireSignal)
rs_incoming:
    PRO
    mov x19, x0
    mov w20, #0
    NBI x21, x19, DU
    GET x21
    mov w1, w0
    mov x0, x21
    bl _bx_conductor
    mov w22, w0                 ; covered
    ADR x24, _bx_horiz
1:  ldrb w23, [x24], #1
    cmp w23, #0xff
    b.eq 5f
    NB x25, x19, w23
    GET x25
    mov w26, w0
    bl rs_wpower
    cmp w0, w20
    csel w20, w0, w20, gt
    BCOND x25, w26, 2f
    GETI x25, DD
    b 3f
2:  cbnz w22, 1b
    GETI x25, DU
3:  bl rs_wpower
    cmp w0, w20
    csel w20, w0, w20, gt
    b 1b
5:  subs w0, w20, #1
    csel w0, w0, wzr, gt
    b Lret
; rs_wupd(x0 P, w1 wire): RedStoneWireBlock.updatePowerStrength
rs_wupd:
    PRO 144
    ARGS
    str wzr, [x28, #BX_WIRESIG]
    bl _bx_bestsig
    mov w9, #1
    str w9, [x28, #BX_WIRESIG]
    mov w21, w0
    cmp w0, #15
    b.eq 1f
    mov x0, x19
    bl rs_incoming
    cmp w0, w21
    csel w21, w0, w21, gt
1:  GP w20, power
    cmp w0, w21
    b.eq Lret
    GET x19
    cmp w0, w20
    b.ne 2f
    SP w20, power, w21
    SETF 2
2:  str x19, [sp]               ; the wire and its six neighbours, in the order of a HashSet
    add x9, sp, #8
    mov w10, #0
3:  NB x11, x19, w10
    str x11, [x9], #8
    add w10, w10, #1
    cmp w10, #6
    b.ne 3b
    mov x0, sp
    mov w1, #7
    add x2, sp, #64
    add x3, sp, #128
    bl rs_order
    NBLK w22, redstone_wire
    add x23, sp, #64
    mov w24, #7
4:  ldr x0, [x23], #8
    mov w1, w22
    bl _bx_upd
    sub w24, w24, #1
    cbnz w24, 4b
    b Lret
; rs_corner(x0 P): a wire there makes everything within reach look (checkCornerChangeAt)
rs_corner:
    PRO
    mov x19, x0
    bl _bx_get
    BNEB w0, redstone_wire, Lret
    NBLK w20, redstone_wire
    UPD x19, w20
rs_upd6:                            ; the neighbours of the six blocks around x19 hear of block w20
    mov w21, #0
1:  NB x0, x19, w21
    mov w1, w20
    bl _bx_upd
    add w21, w21, #1
    cmp w21, #6
    b.ne 1b
    b Lret
; rs_corners(x0 P): updateNeighborsOfNeighboringWires
rs_corners:
    PRO
    mov x19, x0
    ADR x24, _bx_horiz
1:  ldrb w23, [x24], #1
    cmp w23, #0xff
    b.eq 2f
    NB x0, x19, w23
    bl rs_corner
    b 1b
2:  ADR x24, _bx_horiz
3:  ldrb w23, [x24], #1
    cmp w23, #0xff
    b.eq Lret
    NB x25, x19, w23
    GET x25
    mov w1, w0
    mov x0, x25
    bl _bx_conductor
    cbnz w0, 4f
    NBI x0, x25, DD
    bl rs_corner
    b 3b
4:  NBI x0, x25, DU
    bl rs_corner
    b 3b
ONF nb_wire, NEIGHBOR, RedstoneWire
    CANS 1f
    DROPIT
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    b Lret
1:  mov x0, x19
    mov w1, w20
    bl rs_wupd
    b Lret
ONF op_wire, ONPLACE, RedstoneWire
    IFSAME Lret
    mov x0, x19
    mov w1, w20
    bl rs_wupd
    BLKOF w20, w20
    NBI x0, x19, DU
    mov w1, w20
    bl _bx_upd
    NBI x0, x19, DD
    mov w1, w20
    bl _bx_upd
    mov x0, x19
    bl rs_corners
    b Lret
ONF rm_wire, REMOVED, RedstoneWire
    cbnz w21, Lret
    NBLK w22, redstone_wire
    mov w23, #0
1:  NB x0, x19, w23
    mov w1, w22
    bl _bx_upd
    add w23, w23, #1
    cmp w23, #6
    b.ne 1b
    mov x0, x19
    mov w1, w20
    bl rs_wupd
    mov x0, x19
    bl rs_corners
    b Lret

; ================================================================ repeaters and comparators
; _bx_diode_locked(x0 P, w1 state): a repeater another one points into from the side
FN _bx_diode_locked
    BNEB w1, repeater, 1f
    str x30, [sp, #-16]!
    bl rs_altsig
    ldr x30, [sp], #16
    cmp w0, #0
    cset w0, gt
    ret
1:  mov w0, #0
    ret
; rs_altsig(x0 P, w1 diode) -> the stronger input from its sides; a repeater hears only diodes
rs_altsig:
    PRO
    ARGS
    GP w20, facing
    mov w21, w0
    BLKOF w23, w20
    NBLK w9, repeater
    cmp w23, w9
    cset w23, eq                ; only diodes
    CW w22, w21
    NB x0, x19, w22
    mov w1, w22
    mov w2, w23
    bl rs_ctlsig
    mov w24, w0
    CCW w22, w21
    NB x0, x19, w22
    mov w1, w22
    mov w2, w23
    bl rs_ctlsig
    cmp w0, w24
    csel w0, w0, w24, gt
    b Lret
; rs_ctlsig(x0 P, w1 dir, w2 only diodes) -> SignalGetter.getControlInputSignal
rs_ctlsig:
    PRO
    ARGS
    GET x19
    mov w22, w0
    cbz w21, 1f
    BNISA w22, Diode, Lret0
    b 2f
1:  BEQB w22, redstone_block, 3f
    BEQB w22, redstone_wire, 4f
    bl rs_source
    cbz w0, Lret0
2:  mov x0, x19
    mov w1, w20
    bl rs_direct
    b Lret
3:  mov w0, #15
    b Lret
4:  GP w22, power
    b Lret
; rs_input(x0 P, w1 diode) -> its input signal; a comparator also reads containers, through one block too
rs_input:
    PRO
    ARGS
    GP w20, facing
    mov w21, w0
    NB x22, x19, w21
    mov x0, x22
    mov w1, w21
    bl _bx_sig
    mov w23, w0
    GET x22
    mov w24, w0
    cmp w23, #15
    b.ge 1f
    bl rs_wpower
    cmp w0, w23
    csel w23, w0, w23, gt
1:  BNEB w20, comparator, 9f
    STREC x9, w24
    ldrb w9, [x9, #ST_XBITS]
    tbz w9, #2, 2f
    mov x0, x22
    mov w1, w24
    eor w2, w21, #1
    bl rs_analog
    b Lret
2:  cmp w23, #15
    b.ge 9f
    BNCOND x22, w24, 9f
    NB x22, x22, w21
    mov w25, #-1                ; best of an item frame and the block
    FXP FRAME, 3f
    mov x9, x16
    UNP x22
    mov w4, w21
    ldr x0, [x28, #BX_LVL]
    blr x9
    mov w25, w0
3:  GET x22
    mov w1, w0
    STREC x9, w1
    ldrb w9, [x9, #ST_XBITS]
    tbz w9, #2, 4f
    mov x0, x22
    eor w2, w21, #1
    bl rs_analog
    cmp w0, w25
    csel w25, w0, w25, gt
4:  cmp w25, #0
    csel w23, w25, w23, ge
9:  mov w0, w23
    b Lret
; _bx_diode_on(x0 P, w1 state) -> shouldTurnOn
FN _bx_diode_on
    PRO
    ARGS
    bl rs_input
    cmp w0, #0
    b.le Lret0
    mov w21, w0
    BNEB w20, comparator, Lret1
    mov x0, x19
    mov w1, w20
    bl rs_altsig
    cmp w21, w0
    b.gt Lret1
    b.lt Lret0
    GP w20, mode
    cmp w0, #MODE_COMPARE
    cset w0, eq
    b Lret
; rs_prior(x0 P, w1 diode) -> shouldPrioritize: what it feeds is a diode not facing back at it
rs_prior:
    PRO
    ARGS
    GP w20, facing
    eor w21, w0, #1
    GETN x19, w21
    mov w22, w0
    BNISA w22, Diode, Lret0
    GP w22, facing
    cmp w0, w21
    cset w0, ne
    b Lret
; rs_front(x0 P, w1 state): the block a diode or observer feeds and what is around that hear of it
rs_front:
    PRO
    ARGS
    GP w20, facing
    mov w21, w0
    eor w9, w21, #1
    NB x22, x19, w9
    BLKOF w23, w20
    mov x0, x22
    mov w1, w23
    bl _bx_nchanged
    mov x0, x22
    mov w1, w23
    mov w2, w21
    bl _bx_updexc
    b Lret
; rs_cmpout(x0 P, w1 comparator) -> calculateOutputSignal
rs_cmpout:
    PRO
    ARGS
    bl rs_input
    cbz w0, Lret0
    mov w21, w0
    mov x0, x19
    mov w1, w20
    bl rs_altsig
    cmp w0, w21
    b.gt Lret0
    mov w22, w0
    GP w20, mode
    cmp w0, #MODE_SUBTRACT
    csel w22, w22, wzr, eq
    sub w0, w21, w22
    b Lret
; rs_diodecheck(x0 P, w1 state): checkTickOnNeighbor
rs_diodecheck:
    PRO
    ARGS
    BEQB w20, comparator, 5f
    bl _bx_diode_locked
    cbnz w0, Lret
    GP w20, powered
    mov w21, w0
    mov x0, x19
    mov w1, w20
    bl _bx_diode_on
    cmp w0, w21
    b.eq Lret
    WILLTICK Lret
    mov x0, x19
    mov w1, w20
    bl rs_prior
    mov w22, #-3                ; EXTREMELY_HIGH
    cbnz w0, 1f
    mvn w22, w21                ; on: VERY_HIGH -2, off: HIGH -1
1:  mov w0, w20
    bl rs_delay
    mov w2, w0
    mov x0, x19
    mov w1, w20
    mov w3, w22
    bl _bx_ltickp
    b Lret
5:  WILLTICK Lret
    mov x0, x19
    mov w1, w20
    bl rs_cmpout
    mov w21, w0
    mov x0, x19
    bl _bx_cmpget
    cmp w0, w21
    b.ne 6f
    mov x0, x19
    mov w1, w20
    bl _bx_diode_on
    mov w21, w0
    GP w20, powered
    cmp w0, w21
    b.eq Lret
6:  mov x0, x19
    mov w1, w20
    bl rs_prior
    neg w3, w0                  ; HIGH -1 or NORMAL 0
    mov x0, x19
    mov w1, w20
    mov w2, #2
    bl _bx_ltickp
    b Lret
; rs_delay(w0 state) -> ticks it takes
rs_delay:
    BNEB w0, repeater, 1f
    str x30, [sp, #-16]!
    mov w1, #K_delay
    bl _bx_pget
    lsl w0, w0, #1
    ldr x30, [sp], #16
    ret
1:  mov w0, #2
    ret
; _bx_cmprefresh(x0 P, w1 comparator): refreshOutputState, also after its mode was changed by hand
FN _bx_cmprefresh
    PRO
    ARGS
    bl rs_cmpout
    mov w21, w0
    mov x0, x19
    mov w1, w21
    bl _bx_cmpset
    cmp w0, w21
    b.ne 1f
    GP w20, mode
    cmp w0, #MODE_COMPARE
    b.ne Lret
1:  mov x0, x19
    mov w1, w20
    bl _bx_diode_on
    mov w22, w0
    GP w20, powered
    cmp w0, w22
    b.eq 2f
    mov w23, w20
    SP w23, powered, w22
    mov x0, x19
    mov w1, w23
    mov w2, #2
    bl _bx_set
2:  mov x0, x19
    mov w1, w20
    bl rs_front
    b Lret
ONF tk_diode, TICK, Diode
    BNEB w20, comparator, 1f
    bl _bx_cmprefresh
    b Lret
1:  mov x0, x19
    mov w1, w20
    bl _bx_diode_locked
    cbnz w0, Lret
    mov x0, x19
    mov w1, w20
    bl _bx_diode_on
    mov w21, w0
    GP w20, powered
    cbz w0, 2f
    cbnz w21, Lret
    SP w20, powered, #0
    SETF 2
    b Lret
2:  mov w22, w20
    SP w20, powered, #1
    SETF 2
    cbnz w21, Lret
    mov w0, w22
    bl rs_delay
    mov w2, w0
    mov x0, x19
    mov w1, w22
    mov w3, #-2
    bl _bx_ltickp
    b Lret
ONF nb_diode, NEIGHBOR, Diode
    GET x19
    SAMEB w0, w20
    b.ne Lret
    CANS 1f
    DROPIT
    mov x0, x19
    mov w1, #0
    bl _bx_remove
    BLKOF w20, w20
    b rs_upd6
1:  mov x0, x19
    mov w1, w20
    bl rs_diodecheck
    b Lret
ONF op_diode, ONPLACE, Diode
1:  mov x0, x19
    mov w1, w20
    bl rs_front
    b Lret
ONF rm_diode, REMOVED, Diode
    cbz w21, 1b
    b Lret

; ================================================================ torches
; rs_torchsig(x0 P, w1 torch) -> 1 when what it hangs on has a signal
rs_torchsig:
    PRO
    ARGS
    mov w21, #DD
    BNISA w20, RedstoneWallTorch, 1f
    GP w20, facing
    eor w21, w0, #1
1:  NB x0, x19, w21
    mov w1, w21
    bl _bx_sig
    cmp w0, #0
    cset w0, gt
    b Lret
ONF op_torch, ONPLACE, RedstoneTorch
1:  BLKOF w20, w20
    b rs_upd6
ONF rm_torch, REMOVED, RedstoneTorch
    cbz w21, 1b
    b Lret
ONF nb_torch, NEIGHBOR, RedstoneTorch
    mov x0, x19
    mov w1, w20
    bl rs_torchsig
    mov w21, w0
    GP w20, lit
    cmp w0, w21
    b.ne Lret
    WILLTICK Lret
    TSELF 2
    b Lret
; rs_toggles(x0 P) -> 1 when a torch there went out 8 times within the last 60 ticks
rs_toggles:
    ADR x9, rs_tog
    ldr x9, [x9]
    ADR x10, rs_ntog
    ldr w10, [x10]
    ldr x11, [x28, #BX_LVL]
    mov w12, #0
1:  cbz w10, 2f
    ldp x13, x14, [x9], #24
    cmp x13, x11
    ccmp x14, x0, #0, eq
    cinc w12, w12, eq
    sub w10, w10, #1
    b 1b
2:  cmp w12, #8
    cset w0, hs
    ret
ONF tk_torch, TICK, RedstoneTorch
    mov x0, x19
    mov w1, w20
    bl rs_torchsig
    mov w21, w0
    ; forget what is older than 60 ticks
    ldr x22, [x28, #BX_LVL]
    ldr x22, [x22, #LVL_TIME]
    ADR x23, rs_tog
    ldr x23, [x23]
    ADR x24, rs_ntog
    ldr w9, [x24]
    mov w10, #0
    mov x11, x23
1:  cmp w10, w9
    b.hs 2f
    ldr x12, [x11, #16]
    sub x12, x22, x12
    cmp x12, #60
    b.le 2f
    add x11, x11, #24
    add w10, w10, #1
    b 1b
2:  cbz w10, 3f
    sub w9, w9, w10
    str w9, [x24]
    mov x0, x23
    mov x1, x11
    mov w10, #24
    umull x2, w9, w10
    bl _memmove
3:  GP w20, lit
    cmp w0, #1
    b.ne 5f
    cbz w21, Lret
    SP w20, lit, #0
    SET3
    cbnz x23, 31f
    MOV32 w0, TGMAX*24
    bl _malloc
    cbz x0, Lret
    mov x23, x0
    ADR x9, rs_tog
    str x0, [x9]
31: ldr w9, [x24]               ; and note this one
    MOV32 w10, TGMAX
    cmp w9, w10
    b.lo 4f
    mov x0, x23
    add x1, x23, #24
    MOV32 w2, (TGMAX-1)*24
    bl _memmove
    MOV32 w9, TGMAX-1
4:  mov w10, #24
    umaddl x10, w9, w10, x23
    ldr x11, [x28, #BX_LVL]
    stp x11, x19, [x10]
    str x22, [x10, #16]
    add w9, w9, #1
    str w9, [x24]
    mov x0, x19
    bl rs_toggles
    cbz w0, Lret
    mov x0, x19                 ; burnt out
    mov w1, #1502
    mov w2, #0
    bl _bx_levent
    GET x19
    mov w20, w0
    TSELF 160
    b Lret
5:  cbnz w21, Lret
    mov x0, x19
    bl rs_toggles
    cbnz w0, Lret
    SP w20, lit, #1
    SET3
    b Lret

; ================================================================ observers, lecterns, lightning rods, chests
; _bx_observer_start(x0 P, w1 observer): startSignal
FN _bx_observer_start
    PRO
    ARGS
    HASTICK Lret
    TSELF 2
    b Lret
ONF tk_observer, TICK, Observer
    mov w21, w20
    GP w20, powered
    mov w22, w0
    eor w9, w0, #1
    SP w20, powered, w9
    SETF 2
    cbnz w22, 1f
    mov x0, x19
    mov w1, w21
    mov w2, #2
    bl _bx_ltick
1:  mov x0, x19
    mov w1, w21
    bl rs_front
    b Lret
ONF op_observer, ONPLACE, Observer
    IFSAME Lret
    GP w20, powered
    cmp w0, #1
    b.ne Lret
    HASTICK Lret
    SP w20, powered, #0
    SETF 18
1:  mov x0, x19
    mov w1, w20
    bl rs_front
    b Lret
ONF rm_observer, REMOVED, Observer
    GP w20, powered
    cmp w0, #1
    b.ne Lret
    HASTICK 1b
    b Lret
; _bx_lecternupd(x0 P, w1 lectern): the block under it hears
FN _bx_lecternupd
    NBI x0, x0, DD
    BLKOF w1, w1
    b _bx_upd
; _bx_rodupd(x0 P, w1 lightning rod): what it stands on hears
FN _bx_rodupd
    PRO
    ARGS
    GP w20, facing
    eor w0, w0, #1
    NB x0, x19, w0
    BLKOF w1, w20
    bl _bx_upd
    b Lret
ONF tk_lectern, TICK, Lectern
    mov w21, w20
    SP w20, powered, #0
    SET3
    mov w20, w21
1:  mov x0, x19
    mov w1, w20
    bl _bx_lecternupd
    b Lret
ONF rm_lectern, REMOVED, Lectern
    GP w20, powered
    cmp w0, #1
    b.eq 1b
    b Lret
ONF tk_rod, TICK, LightningRod
    mov w21, w20
    SP w20, powered, #0
    SET3
    mov w20, w21
1:  mov x0, x19
    mov w1, w20
    bl _bx_rodupd
    b Lret
ONF rm_rod, REMOVED, LightningRod
    GP w20, powered
    cmp w0, #1
    b.eq 1b
    b Lret
ONF op_rod, ONPLACE, LightningRod
    IFSAME Lret
    GP w20, powered
    cmp w0, #1
    b.ne Lret
    HASTICK Lret
    TSELF 8
    b Lret
; _blk_book(LVL*, w1 x, w2 y, w3 z, w4 has a book now): a book was put on a lectern or taken off (LecternBlock.
; resetBookState, horizon-client game/interface/books.rs reset_lectern_book_state)
FN _blk_book
    BXENTER
    PK x19, w1, w2, w3
    mov w21, w4
    GET x19
    mov w20, w0
    BNEB w20, lectern, 9f
    mov w22, w20
    SP w20, powered, #0
    SP w20, has_book, w21
    SET3
    GEV x19, block_change, w20
    mov x0, x19
    mov w1, w22
    bl _bx_lecternupd
9:  LEAVE
; _blk_page(LVL*, w1 x, w2 y, w3 z): a page was turned in a lectern: a pulse of 2 ticks and event 1043 (LecternBlock.
; signalPageChange, books.rs lectern_menu_done). Then the comparators: _blk_contents
FN _blk_page
    BXENTER
    PK x19, w1, w2, w3
    GET x19
    mov w20, w0
    BNEB w20, lectern, 9f
    mov w21, w20
    SP w20, powered, #1
    SET3
    mov x0, x19
    mov w1, w21
    bl _bx_lecternupd
    mov x0, x19
    mov w1, w21
    mov w2, #2
    bl _bx_ltick
    mov x0, x19
    mov w1, #1043
    mov w2, #0
    bl _bx_levent
9:  LEAVE
; _blk_openers(LVL*, w1 x, w2 y, w3 z): the number of players looking into a trapped chest changed
FN _blk_openers
    BXENTER
    PK x19, w1, w2, w3
    GET x19
    mov w20, w0
    BNISA w20, TrappedChest, 9f
    BLKOF w20, w20
    UPD x19, w20
    NBI x0, x19, DD
    mov w1, w20
    bl _bx_upd
9:  LEAVE
; _blk_contents(LVL*, w1 x, w2 y, w3 z): what a block holds changed: comparators read it again
; (BlockEntity.setChanged)
FN _blk_contents
    BXENTER
    PK x19, w1, w2, w3
    GET x19
    BLKOF w1, w0
    mov x0, x19
    bl _bx_outsig
    LEAVE

; ================================================================ plates and buttons
; rs_count(x0 P, x1 f64[6] box in the block, w2 what) -> w0 entities in it
rs_count:
    mov w9, w2
    mov x10, x1
    UNP x0
    scvtf d16, w1
    scvtf d17, w2
    scvtf d18, w3
    ldp d0, d1, [x10]
    ldp d2, d3, [x10, #16]
    ldp d4, d5, [x10, #32]
    fadd d0, d0, d16
    fadd d1, d1, d17
    fadd d2, d2, d18
    fadd d3, d3, d16
    fadd d4, d4, d17
    fadd d5, d5, d18
    mov w1, w9
    FXP ENTCOUNT, 1f
    ldr x0, [x28, #BX_LVL]
    br x16
1:  mov w0, #0
    ret
; rs_bsnd(x0 P, w1 state, w2 1 on 0 off, s1 pitch): the sound its wood or metal makes
rs_bsnd:
    BEH x9, w1
    add x10, x9, #BH_SNDON
    add x11, x9, #BH_SNDOFF
    cmp w2, #0
    csel x10, x10, x11, ne
    ldrh w1, [x10]
    cbz w1, 1f
    sub w1, w1, #1
    fmov s0, #1.0
    b _bx_sound
1:  ret
; _bx_opensnd(x0 P, w1 state, w2 open): the same with the pitch doors have
FN _bx_opensnd
rs_opensnd:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    stp w1, w2, [sp, #24]
    bl _bx_randf
    LF s1, 0.1
    fmul s0, s0, s1
    LF s1, 0.9
    fadd s1, s0, s1
    ldr x0, [sp, #16]
    ldp w1, w2, [sp, #24]
    bl rs_bsnd
    ldr x0, [sp, #16]                   ; every one of its callers tells of it after the sound
    ldr w2, [sp, #28]
    mov w1, #GE_block_open
    mov w9, #GE_block_close
    cmp w2, #0
    csel w1, w1, w9, ne
    mov w2, #-1
    ldp x29, x30, [sp], #32
    b _bx_ge
; rs_active(x0 P, w1 on): block_activate or block_deactivate
rs_active:
    cmp w1, #0
    mov w1, #GE_block_activate
    mov w9, #GE_block_deactivate
    csel w1, w1, w9, ne
    mov w2, #-1
    b _bx_ge
.section __TEXT,__const
.p2align 3
rs_platebox: .double 0.0625, 0.0, 0.0625, 0.9375, 0.25, 0.9375
rs_railbox: .double 0.2, 0.0, 0.2, 0.8, 0.8, 0.8
rs_wirebox: .double 0.0, 0.0, 0.0, 1.0, 0.5, 1.0
rs_wirebox2: .double 0.0, 0.0625, 0.0, 1.0, 0.15625, 1.0
.text
; rs_platesig(w0 state) -> the signal it gives now
rs_platesig:
    PRO
    mov w20, w0
    BISA w20, WeightedPressurePlate, 1f
    GP w20, powered
    cmp w0, #1
    mov w9, #15
    csel w0, w9, wzr, eq
    b Lret
1:  GP w20, power
    b Lret
; rs_plate(x0 P, w1 state, w2 signal so far): BasePressurePlateBlock.checkPressed
rs_plate:
    PRO
    ARGS
    BEH x24, w20
    mov w0, w20
    mov w1, #C_WeightedPressurePlate
    bl _bx_isa
    mov w25, w0
    ldrb w9, [x24, #BH_FLAGS]
    ubfx w2, w9, #BF_MOBS, #1
    cmp w25, #0
    csel w2, wzr, w2, ne
    mov x0, x19
    ADR x1, rs_platebox
    bl rs_count
    mov w22, w0
    cbz w22, 2f
    mov w22, #15
    cbz w25, 2f
    ldr w9, [x24, #BH_MAXW]     ; ceil(count / max * 15)
    cmp w9, #1
    csinc w9, w9, wzr, gt
    cmp w0, w9
    csel w0, w0, w9, lt
    scvtf s0, w0
    scvtf s1, w9
    fdiv s0, s0, s1
    fmov s1, #15.0
    fmul s0, s0, s1
    fcvtps w22, s0
2:  mov w24, w20
    BLKOF w23, w20
    cmp w22, w21
    b.eq 4f
    cbz w25, 3f
    SP w20, power, w22
    b 31f
3:  cmp w22, #0
    cset w9, gt
    SP w20, powered, w9
31: SETF 2
    mov x0, x19
    mov w1, w23
    bl rs_belowtoo
    mov w20, w24
4:  cmp w22, #0
    cset w9, gt
    cmp w21, #0
    cset w10, gt
    cmp w9, w10
    b.eq 5f
    mov x0, x19
    mov w1, w20
    mov w2, w9
    fmov s1, #1.0
    bl rs_bsnd
    mov x0, x19
    cmp w22, #0
    cset w1, gt
    bl rs_active
5:  cbz w22, Lret
    mov w2, #20
    mov w9, #10
    cmp w25, #0
    csel w2, w9, w2, ne
    mov x0, x19
    mov w1, w20
    bl _bx_ltick
    b Lret
; rs_belowtoo(x0 P, w1 block): everything around P and around the block below hears
rs_belowtoo:
    PRO
    ARGS
    bl _bx_upd
    NBI x0, x19, DD
    mov w1, w20
    bl _bx_upd
    b Lret
ONF tk_plate, TICK, BasePressurePlate
    mov w0, w20
    bl rs_platesig
    cbz w0, Lret
    mov w2, w0
    mov x0, x19
    mov w1, w20
    bl rs_plate
    b Lret
ONF rm_plate, REMOVED, BasePressurePlate
    cbnz w21, Lret
    mov w0, w20
    bl rs_platesig
    cbz w0, Lret
    mov x0, x19
    BLKOF w1, w20
    bl rs_belowtoo
    b Lret
; rs_attupd(x0 P, w1 button or lever): it and what it is on (updateNeighbours)
rs_attupd:
    PRO
    ARGS
    mov w0, w20
    bl _bx_facedir
    eor w21, w0, #1
    BLKOF w22, w20
    UPD x19, w22
    NB x0, x19, w21
    mov w1, w22
    bl _bx_upd
    b Lret
ONF rm_button, REMOVED, Button, Lever
    cbnz w21, Lret
    GP w20, powered
    cmp w0, #1
    b.ne Lret
    mov x0, x19
    mov w1, w20
    bl rs_attupd
    b Lret
; rs_bpress(x0 P, w1 state): ticks until the button comes out again
rs_btick:
    BEH x9, w1
    ldr w2, [x9, #BH_PRESS]
    b _bx_ltick
; _bx_buttonpress(x0 P, w1 button): ButtonBlock.press
FN _bx_buttonpress
    PRO
    ARGS
    mov w21, w20
    SP w20, powered, #1
    SET3
    mov x0, x19
    mov w1, w21
    bl rs_attupd
    mov x0, x19
    mov w1, w21
    bl rs_btick
    mov x0, x19
    mov w1, w21
    mov w2, #1
    fmov s1, #1.0
    bl rs_bsnd
    GEV x19, block_activate
    b Lret
; rs_button(x0 P, w1 state): checkPressed: wooden ones stay in while an arrow sticks in them
rs_button:
    PRO 48
    ARGS
    mov w22, #0
    GP w20, powered
    mov w21, w0
    BEH x9, w20
    ldrb w9, [x9, #BH_FLAGS]
    tbz w9, #BF_ARROW, 1f
    mov w0, w20
    mov x1, sp
    bl rs_buttonbox
    mov x0, x19
    mov x1, sp
    mov w2, #2
    bl rs_count
    cmp w0, #0
    cset w22, ne
1:  cmp w22, w21
    b.eq 2f
    mov w23, w20
    SP w23, powered, w22
    mov x0, x19
    mov w1, w23
    bl _bx_set3
    mov x0, x19
    mov w1, w20
    bl rs_attupd
    mov x0, x19
    mov w1, w20
    mov w2, w22
    fmov s1, #1.0
    bl rs_bsnd
    mov x0, x19
    mov w1, w22
    bl rs_active
2:  cbz w22, Lret
    mov x0, x19
    mov w1, w20
    bl rs_btick
    b Lret
; rs_buttonbox(w0 button, x1 f64[6]): 6/16 by 4/16 on its wall, 2/16 thick or 1/16 when pressed
rs_buttonbox:
    PRO
    mov w20, w0
    mov x19, x1
    fmov d0, #1.0
    stp xzr, xzr, [x19]
    str xzr, [x19, #16]
    stp d0, d0, [x19, #24]
    str d0, [x19, #40]
    GP w20, powered
    fmov d1, #0.125
    fmov d2, #0.5
    fmul d2, d2, d1
    cmp w0, #1
    fcsel d1, d2, d1, eq
    fmov d16, d1
    str d16, [sp, #-16]!
    mov w0, w20
    bl _bx_facedir
    eor w21, w0, #1             ; towards what it is on
    GP w20, facing
    ldr d1, [sp], #16
    fmov d0, #1.0
    ; axis of a direction: 0 1 y, 2 3 z, 4 5 x
    lsr w22, w21, #1
    ADR x9, rs_axis
    ldrb w22, [x9, w22, uxtw]   ; thick
    add x10, x19, x22, lsl #3
    tbz w21, #0, 1f             ; down, north and west are negative
    fsub d2, d0, d1
    str d2, [x10]
    b 2f
1:  str d1, [x10, #24]
2:  lsr w9, w0, #1
    mov w11, #2                 ; wide axis: x for a z facing, else z
    cmp w9, #1
    csel w23, wzr, w11, eq
    mov w9, #3
    sub w9, w9, w22
    sub w24, w9, w23            ; tall
    add x10, x19, x23, lsl #3
    fmov d2, #0.3125
    fmov d3, #0.6875
    str d2, [x10]
    str d3, [x10, #24]
    add x10, x19, x24, lsl #3
    fmov d2, #0.375
    fmov d3, #0.625
    str d2, [x10]
    str d3, [x10, #24]
    b Lret
.section __TEXT,__const
rs_axis: .byte 1, 2, 0, 0
.text
.p2align 2
ONF tk_button, TICK, Button
    GP w20, powered
    cmp w0, #1
    b.ne Lret
    mov x0, x19
    mov w1, w20
    bl rs_button
    b Lret
; _bx_leverpull(x0 P, w1 lever): LeverBlock.pull
FN _bx_leverpull
    PRO
    ARGS
    GP w20, powered
    eor w21, w0, #1
    SP w20, powered, w21
    SET3
    mov x0, x19
    mov w1, w20
    bl rs_attupd
    LF s0, 0.3
    LF s1, 0.6
    fmov s2, #0.5
    cmp w21, #0
    fcsel s1, s1, s2, ne
    mov x0, x19
    mov w1, #SND_block_lever_click
    bl _bx_sndv
    mov w1, #GE_block_activate          ; without a source, whoever pulls it
    mov w9, #GE_block_deactivate
    cmp w21, #0
    csel w1, w1, w9, ne
    mov x0, x19
    mov w2, #-1
    bl _bx_ge0
    b Lret
; _blk_inside(LVL*, w1 x, w2 y, w3 z): an entity's box touches the block (entityInside of plates, detector rails,
; buttons and tripwire). Call for every block an entity is in, each tick
FN _blk_inside
    BXENTER
    PK x19, w1, w2, w3
    GET x19
    mov w20, w0
    BISA w20, BasePressurePlate, 1f
    BISA w20, DetectorRail, 2f
    BISA w20, Button, 3f
    BEQB w20, tripwire, 4f
9:  LEAVE
1:  mov w0, w20
    bl rs_platesig
    cbnz w0, 9b
    mov w2, #0
    mov x0, x19
    mov w1, w20
    bl rs_plate
    b 9b
2:  GP w20, powered
    cbnz w0, 9b
    mov x0, x19
    mov w1, w20
    bl rs_detector
    b 9b
3:  BEH x9, w20
    ldrb w9, [x9, #BH_FLAGS]
    tbz w9, #BF_ARROW, 9b
    GP w20, powered
    cbnz w0, 9b
    mov x0, x19
    mov w1, w20
    bl rs_button
    b 9b
4:  GP w20, powered
    cbnz w0, 9b
    HASTICK 9b
    mov x0, x19
    bl rs_tripcheck
    b 9b

; ================================================================ things that open, light up or go off
ONF nb_door, NEIGHBOR, Door
    HASSIG x19
    mov w22, w0
    cbnz w0, 1f
    GP w20, half
    cmp w0, #HALF_LOWER
    cset w9, eq                 ; the other half: up from the lower one
    NB x0, x19, w9
    bl _bx_hassig
    mov w22, w0
1:  BLKOF w9, w20
    cmp w9, w21
    b.eq Lret
    GP w20, powered
    cmp w0, w22
    b.eq Lret
    GP w20, open
    cmp w0, w22
    b.eq 2f
    mov x0, x19
    mov w1, w20
    mov w2, w22
    bl rs_opensnd
2:  SP w20, powered, w22
    SP w20, open, w22
    SETF 2
    b Lret
ONF nb_trapdoor, NEIGHBOR, TrapDoor
    HASSIG x19
    mov w22, w0
    GP w20, powered
    cmp w0, w22
    b.eq Lret
    GP w20, open
    cmp w0, w22
    b.eq 1f
    SP w20, open, w22
    mov x0, x19
    mov w1, w20
    mov w2, w22
    bl rs_opensnd
1:  SP w20, powered, w22
    SETF 2
    mov x0, x19
    mov w1, w20
    bl _bx_wltick
    b Lret
ONF nb_gate, NEIGHBOR, FenceGate
    HASSIG x19
    mov w22, w0
    GP w20, powered
    cmp w0, w22
    b.eq Lret
    mov w23, w20
    SP w20, powered, w22
    SP w20, open, w22
    SETF 2
    GP w23, open
    cmp w0, w22
    b.eq Lret
    mov x0, x19
    mov w1, w23
    mov w2, w22
    bl rs_opensnd
    b Lret
ONF nb_lamp, NEIGHBOR, RedstoneLamp
    HASSIG x19
    mov w22, w0
    GP w20, lit
    cmp w0, w22
    b.eq Lret
    cbz w0, 1f
    TSELF 4
    b Lret
1:  SP w20, lit, #1
    SETF 2
    b Lret
ONF tk_lamp, TICK, RedstoneLamp
    GP w20, lit
    cmp w0, #1
    b.ne Lret
    HASSIG x19
    cbnz w0, Lret
    SP w20, lit, #0
    SETF 2
    b Lret
ONF nb_bulb, NEIGHBOR, CopperBulb
1:  HASSIG x19
    mov w22, w0
    GP w20, powered
    cmp w0, w22
    b.eq Lret
    cbnz w0, 2f
    GP w20, lit
    eor w23, w0, #1
    SP w20, lit, w23
    mov w1, #SND_block_copper_bulb_turn_off
    mov w9, #SND_block_copper_bulb_turn_on
    cmp w23, #0
    csel w1, w9, w1, ne
    mov x0, x19
    bl _bx_snd
2:  SP w20, powered, w22
    SETF 3
    b Lret
ONF op_bulb, ONPLACE, CopperBulb
    SAMEB w20, w21
    b.ne 1b
    b Lret
ONF nb_dispenser, NEIGHBOR, Dispenser
    HASSIG x19
    mov w22, w0
    cbnz w0, 1f
    NBI x0, x19, DU
    bl _bx_hassig
    mov w22, w0
1:  GP w20, triggered
    cmp w0, w22
    b.eq Lret
    cbz w22, 2f
    TSELF 4
2:  SP w20, triggered, w22
    SETF 2
    b Lret
ONF nb_crafter, NEIGHBOR, Crafter
    HASSIG x19
    mov w22, w0
    GP w20, triggered
    cmp w0, w22
    b.eq Lret
    cbz w22, 1f
    TSELF 4
    b 2f
1:  SP w20, crafting, #0
2:  SP w20, triggered, w22
    SETF 2
    b Lret
ONF nb_hopper, NEIGHBOR, Hopper
1:  HASSIG x19
    eor w22, w0, #1
    GP w20, enabled
    cmp w0, w22
    b.eq Lret
    SP w20, enabled, w22
    SETF 2
    b Lret
ONF op_hopper, ONPLACE, Hopper
    SAMEB w20, w21
    b.ne 1b
    b Lret
ONF nb_skull, NEIGHBOR, AbstractSkull
    HASSIG x19
    mov w22, w0
    GP w20, powered
    cmp w0, w22
    b.eq Lret
    SP w20, powered, w22
    SETF 2
    b Lret
ONF nb_bell, NEIGHBOR, Bell
    HASSIG x19
    mov w22, w0
    GP w20, powered
    cmp w0, w22
    b.eq Lret
    cbz w22, 1f
    GP w20, facing
    mov w2, w0
    mov x0, x19
    mov w1, w20
    bl _bx_bellring
1:  SP w20, powered, w22
    SET3
    b Lret
; _bx_bellring(x0 P, w1 bell, w2 dir it swings): BellBlock.attemptToRing
FN _bx_bellring
    PRO
    ARGS
    mov w2, #1
    mov w3, w21
    bl _bx_bevent
    mov x0, x19
    mov w1, #SND_block_bell_use
    fmov s0, #2.0
    fmov s1, #1.0
    bl _bx_sndv
    GEV x19, block_change
    b Lret
; _bx_bellhit(x0 P, w1 bell, w2 face, d0 height of the click in the block) -> 1 it rang (BellBlock.onHit)
FN _bx_bellhit
    PRO
    ARGS
    cmp w21, #DU
    b.ls Lret0
    LF s1, 0.8124
    fcvt d1, s1
    fcmp d0, d1
    b.gt Lret0
    GP w20, facing
    eor w22, w0, w21
    cmp w22, #1
    cset w22, ls                ; the same axis
    GP w20, attachment
    cmp w0, #BELL_CEILING
    b.eq 1f
    cmp w0, #BELL_FLOOR
    cset w9, eq
    cmp w9, w22
    b.ne Lret0
1:  mov x0, x19
    mov w1, w20
    mov w2, w21
    bl _bx_bellring
    b Lret1
ON ev_bell, EVENT, Bell
    cmp w2, #1
    cset w0, eq
    ret
ONF nb_note, NEIGHBOR, Note
    HASSIG x19
    mov w22, w0
    GP w20, powered
    cmp w0, w22
    b.eq Lret
    cbz w22, 1f
    mov x0, x19
    mov w1, w20
    bl _bx_noteplay
1:  SP w20, powered, w22
    SET3
    b Lret
; _bx_noteplay(x0 P, w1 note block): NoteBlock.playNote: with room above, or a head on it
FN _bx_noteplay
    PRO
    ARGS
    GP w20, instrument
    cmp w0, #20
    b.hs 1f
    GETI x19, DU
    BNSF w0, SF_AIR, Lret
1:  mov x0, x19
    mov w1, w20
    mov w2, #0
    mov w3, #0
    bl _bx_bevent
    GEV x19, note_block_play
    b Lret
.comm _blk_note_fn,8,3              ; fn(w0 x, w1 y, w2 z, w3 note 0..24), 0 without particles
ONF ev_note, EVENT, Note
    GP w20, instrument
    mov w21, w0
    fmov s0, #1.0
    cmp w21, #20
    b.hs 1f
    mov x0, x19
    mov w1, w20
    mov w2, #NF_NOTE
    bl _bx_notify
    adrp x9, _blk_note_fn@PAGE      ; the particle above it (level_particles.rs note_particle); partwire.s fills it
    ldr x9, [x9, _blk_note_fn@PAGEOFF]
    cbz x9, 3f
    GP w20, note
    mov w4, w0
    UNP x19
    mov w0, w1
    mov w1, w2
    mov w2, w3
    mov w3, w4
    adrp x9, _blk_note_fn@PAGE
    ldr x9, [x9, _blk_note_fn@PAGEOFF]
    blr x9
3:  GP w20, note
    sub w0, w0, #12
    scvtf d1, w0
    fmov d2, #12.0
    fdiv d1, d1, d2
    fmov d0, #2.0
    bl _pow
    fcvt s0, d0
1:  cmp w21, #26                ; a player's head has its own sound
    b.ne 2f
    mov x0, x19
    mov w1, w20
    mov w2, #NF_NOTE_HEAD
    bl _bx_notify
    b Lret1
2:  fmov s1, s0
    fmov s0, #3.0
    mov x0, x19
    add w1, w21, #SND_note_harp
    bl _bx_sndv
    b Lret1

; _blk_daylight(LVL*, w1 x, w2 y, w3 z, w4 sky light there): DaylightDetectorBlock.updateSignalStrength, every 20 ticks
FN _blk_daylight
    BXENTER
    PK x19, w1, w2, w3
    mov w21, w4
    GET x19
    mov w20, w0
    BNEB w20, daylight_detector, 9f
    bl _bx_darken
    subs w21, w21, w0
    csel w21, w21, wzr, gt
    GP w20, inverted
    cmp w0, #1
    b.ne 1f
    mov w9, #15
    sub w21, w9, w21
    b 2f
1:  cbz w21, 2f
    FXP SUNANGLE, 2f
    ldr x0, [x28, #BX_LVL]
    blr x16
    LF s1, 0.017453292
    fmul s0, s0, s1
    LF s1, 3.1415927
    LF s2, 6.2831855
    movi d3, #0
    fcmp s0, s1
    fcsel s2, s3, s2, mi
    fsub s2, s2, s0
    LF s1, 0.2
    fmul s2, s2, s1
    fadd s0, s0, s2
    fcvt d0, s0
    bl _jm_cos
    scvtf s1, w21
    fmul s0, s1, s0
    fcvt d0, s0
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w21, d0
2:  cmp w21, #0
    csel w21, w21, wzr, gt
    mov w9, #15
    cmp w21, #15
    csel w21, w21, w9, lt
    GP w20, power
    cmp w0, w21
    b.eq 9f
    SP w20, power, w21
    SET3
9:  LEAVE
; _blk_target(LVL*, w1 x, w2 y, w3 z, d0-d2 where it was hit, w4 face, w5 1 = arrow or trident) -> w0 strength, -1 no
; target (TargetBlock.updateRedstoneOutput)
FN _blk_target
    BXENTER 32
    PK x19, w1, w2, w3
    frintm d3, d0
    frintm d4, d1
    frintm d5, d2
    fmov d6, #0.5
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fabd d0, d0, d6
    fabd d1, d1, d6
    fabd d2, d2, d6
    fmov d7, d0                 ; the two axes of the face
    cmp w4, #DU
    b.hi 1f
    fmov d1, d2
    b 2f
1:  cmp w4, #DS
    b.ls 2f
    fmov d7, d2
2:  fmaxnm d0, d7, d1
    fsub d0, d6, d0
    fdiv d0, d0, d6
    movi d1, #0
    fmaxnm d0, d0, d1
    fmov d1, #1.0
    fminnm d0, d0, d1
    fmov d1, #15.0
    fmul d0, d0, d1
    fcvtps w21, d0
    cmp w21, #1
    csinc w21, w21, wzr, gt
    mov w22, w5
    GET x19
    mov w20, w0
    mov w0, #-1
    BNEB w20, target, 9f
    HASTICK 8f
    mov w23, w20
    SP w20, power, w21
    SET3
    mov w9, #20
    mov w2, #8
    cmp w22, #0
    csel w2, w9, w2, ne
    mov x0, x19
    mov w1, w23
    bl _bx_ltick
8:  mov w0, w21
9:  LEAVE

; ================================================================ rails (rails.rs)
; a rail being looked at: RailState
.set RL_P, 0
.set RL_STATE, 8
.set RL_STRAIGHT, 12
.set RL_N, 16
.set RL_C, 24           ; P[3] where it leads
.set RL_SIZE, 48
.section __TEXT,__const
; by shape: two ends, direction | 8 one higher
rs_ends: .byte DN, DS, DW, DE, DW, DE|8, DW|8, DE, DN|8, DS, DN, DS|8, DE, DS, DW, DS, DW, DN, DE, DN
.text
.p2align 2
; rs_railat(x0 P) -> w0 the rail there or -1
rs_railat:
    PRO
    bl _bx_get
    mov w20, w0
    BNTAG w20, rails, LretN
    BNISA w20, BaseRail, LretN
    b LretS
; rs_ends2(x0 RL*, w1 shape): where a rail of that shape at RL_P leads. Leaf.
rs_ends2:
    ADR x2, rs_ends
    add x2, x2, w1, uxtw #1
    ldr x3, [x0, #RL_P]
    add x4, x0, #RL_C
    mov w5, #2
    str w5, [x0, #RL_N]
1:  ldrb w6, [x2], #1
    and w7, w6, #7
    NB x8, x3, w7
    tbz w6, #3, 2f
    NBI x8, x8, DU
2:  str x8, [x4], #8
    sub w5, w5, #1
    cbnz w5, 1b
    ret
; rs_railnew(x0 P, w1 state, x2 RL*)
rs_railnew:
    PRO
    ARGS
    str x19, [x21, #RL_P]
    str w20, [x21, #RL_STATE]
    BISA w20, Rail, 1f
1:  eor w9, w0, #1
    str w9, [x21, #RL_STRAIGHT]
    GP w20, shape
    mov w1, w0
    mov x0, x21
    bl rs_ends2
    b Lret
; rs_railget(x0 P, x1 RL*) -> 1: the rail at P, above or below it
rs_railget:
    PRO
    mov x19, x0
    mov x21, x1
    bl rs_railat
    tbz w0, #31, 1f
    NBI x19, x19, DU
    mov x0, x19
    bl rs_railat
    tbz w0, #31, 1f
    NBI x19, x19, DD
    NBI x19, x19, DD
    mov x0, x19
    bl rs_railat
    tbnz w0, #31, Lret0
1:  mov w1, w0
    mov x0, x19
    mov x2, x21
    bl rs_railnew
    b Lret1
; rs_leads(x0 RL*, x1 P) -> 1 when it leads into P's column. Leaf, x2-x4
rs_leads:
    ldr w2, [x0, #RL_N]
    add x3, x0, #RL_C
1:  cbz w2, 2f
    ldr x4, [x3], #8
    eor x4, x4, x1
    lsr x4, x4, #12
    sub w2, w2, #1
    cbnz x4, 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
; rs_free(x0 RL*, x1 P) -> 1 when it leads to P or could: canConnectTo
rs_free:
    str x30, [sp, #-16]!
    mov x5, x0
    bl rs_leads
    ldr x30, [sp], #16
    cbnz w0, 1f
    ldr w0, [x5, #RL_N]
    cmp w0, #2
    cset w0, ne
1:  ret
; rs_soft(x0 RL*): drops the ends no rail answers (removeSoftConnections)
rs_soft:
    PRO RL_SIZE
    mov x19, x0
    mov w20, #0
1:  ldr w9, [x19, #RL_N]
    cmp w20, w9
    b.hs Lret
    add x21, x19, #RL_C
    add x21, x21, w20, uxtw #3
    ldr x0, [x21]
    mov x1, sp
    bl rs_railget
    cbz w0, 2f
    mov x0, sp
    ldr x1, [x19, #RL_P]
    bl rs_leads
    cbz w0, 2f
    ldr x9, [sp, #RL_P]
    str x9, [x21]
    add w20, w20, #1
    b 1b
2:  ldp x9, x10, [x21, #8]      ; the next ones move up (reads at most into the padding)
    stp x9, x10, [x21]
    ldr w9, [x19, #RL_N]
    sub w9, w9, #1
    str w9, [x19, #RL_N]
    b 1b
; rs_hasrail(x0 P of a rail, w1 dir) -> 1: the rail that way can join it (hasNeighborRail)
rs_hasrail:
    PRO RL_SIZE+16
    ARGS
    NB x0, x19, w20
    mov x1, sp
    bl rs_railget
    cbz w0, Lret0
    mov x0, sp
    bl rs_soft
    mov x0, sp
    mov x1, x19
    bl rs_free
    b Lret
; rs_slopes(x0 P, w1 shape or -1) -> w0 the same or sloped where the next rail is higher
rs_slopes:
    PRO
    ARGS
.macro SLOPE from, dir, to
    cmp w20, #\from
    b.ne 1f
    NBI x0, x19, \dir
    NBI x0, x0, DU
    bl rs_railat
    mov w9, #\to
    cmp w0, #0
    csel w21, w9, w21, ge
1:
.endm
    mov w21, w20
    SLOPE RAIL_NS, DN, RAIL_ASC_N
    SLOPE RAIL_NS, DS, RAIL_ASC_S
    SLOPE RAIL_EW, DE, RAIL_ASC_E
    SLOPE RAIL_EW, DW, RAIL_ASC_W
    mov w0, w21
    b Lret
; rs_curve(w0 bits n1 s2 w4 e8, w1 shape) -> w1, or the curve when exactly two sides at a corner are set. Leaf
rs_curve:
.macro CURVE bits, to
    mov w2, #\to
    cmp w0, #\bits
    csel w1, w2, w1, eq
.endm
    CURVE 2+8, RAIL_SE
    CURVE 2+4, RAIL_SW
    CURVE 1+4, RAIL_NW
    CURVE 1+8, RAIL_NE
    mov w0, w1
    ret
; rs_railjoin(x0 RL*, x1 P): connectTo
rs_railjoin:
    PRO
    mov x19, x0
    ldr w9, [x19, #RL_N]
    add x10, x19, #RL_C
    str x1, [x10, w9, uxtw #3]
    add w9, w9, #1
    str w9, [x19, #RL_N]
    ldr x20, [x19, #RL_P]
    mov w21, #0
    mov w22, #0
1:  add w9, w22, #DN
    NB x1, x20, w9
    mov x0, x19
    bl rs_leads
    lsl w0, w0, w22
    orr w21, w21, w0
    add w22, w22, #1
    cmp w22, #4
    b.ne 1b
    mov w1, #-1
    tst w21, #3
    csel w1, w1, wzr, eq        ; RAIL_NS = 0
    mov w9, #RAIL_EW
    tst w21, #12
    csel w1, w1, w9, eq
    ldr w9, [x19, #RL_STRAIGHT]
    cbnz w9, 2f
    mov w0, w21
    bl rs_curve
    mov w1, w0
2:  mov x0, x20
    bl rs_slopes
    cmp w0, #0
    csel w2, w0, wzr, ge
    ldr w0, [x19, #RL_STATE]
    mov w1, #K_shape
    bl _bx_pset
    str w0, [x19, #RL_STATE]
    mov w1, w0
    mov x0, x20
    bl _bx_set3
    b Lret
; rs_railplace(x0 P, w1 state, w2 first) -> w0 state: BaseRailBlock.updateDir: finds its shape among the rails around
rs_railplace:
    PRO 2*RL_SIZE
    ARGS
    HASSIG x19
    mov w22, w0
    GP w20, shape
    mov w24, w0                 ; default
    mov x0, x19
    mov w1, w20
    mov x2, sp
    bl rs_railnew
    mov w25, #0                 ; sides with a rail: n1 s2 w4 e8
    mov w26, #0
1:  add w1, w26, #DN
    mov x0, x19
    bl rs_hasrail
    lsl w0, w0, w26
    orr w25, w25, w0
    add w26, w26, #1
    cmp w26, #4
    b.ne 1b
    ands w9, w25, #3
    cset w9, ne                 ; north or south
    tst w25, #12
    cset w10, ne                ; west or east
    mov w23, #-1
    cmp w9, w10
    b.eq 2f
    mov w23, w10                ; RAIL_NS or RAIL_EW
2:  ldr w26, [sp, #RL_STRAIGHT]
    cbnz w26, 3f
    mov w0, w25
    mov w1, w23
    bl rs_curve
    mov w23, w0
3:  tbz w23, #31, 5f
    tst w25, #3
    ccmp w25, #0, #4, ne
    b.eq 5f                     ; nothing around
    mov w23, w24
    cbnz w26, 5f
    ; both axes: the last corner that has two rails wins; a signal turns the order round
.macro CORNER bits, to
    mov w9, #\bits
    bics wzr, w9, w25
    mov w9, #\to
    csel w23, w9, w23, eq
.endm
    cbz w22, 4f
    CORNER 2+8, RAIL_SE
    CORNER 2+4, RAIL_SW
    CORNER 1+8, RAIL_NE
    CORNER 1+4, RAIL_NW
    b 5f
4:  CORNER 1+4, RAIL_NW
    CORNER 1+8, RAIL_NE
    CORNER 2+4, RAIL_SW
    CORNER 2+8, RAIL_SE
5:  mov x0, x19
    mov w1, w23
    bl rs_slopes
    cmp w0, #0
    csel w23, w0, w24, ge
    mov x0, sp
    mov w1, w23
    bl rs_ends2
    SP w20, shape, w23
    str w20, [sp, #RL_STATE]
    cbnz w21, 6f
    GET x19
    cmp w0, w20
    b.eq LretS
6:  SET3
    mov w22, #0
7:  add x9, sp, #RL_C
    ldr x0, [x9, w22, uxtw #3]
    add x1, sp, #RL_SIZE
    bl rs_railget
    cbz w0, 8f
    add x0, sp, #RL_SIZE
    bl rs_soft
    add x0, sp, #RL_SIZE
    mov x1, x19
    bl rs_free
    cbz w0, 8f
    add x0, sp, #RL_SIZE
    mov x1, x19
    bl rs_railjoin
8:  add w22, w22, #1
    ldr w9, [sp, #RL_N]
    cmp w22, w9
    b.lo 7b
    b LretS
ONF op_rail, ONPLACE, BaseRail
    IFSAME Lret
    mov x0, x19
    mov w1, w20
    mov w2, #1
    bl rs_railplace
    mov w20, w0
    BISA w20, Rail, Lret
    mov x0, x19
    BLKOF w1, w20
    mov w2, w20
    mov w3, w22
    bl _bx_nfull
    BNISA w20, DetectorRail, Lret
    mov x0, x19
    mov w1, w20
    bl rs_detector
    b Lret
ONF rm_rail, REMOVED, BaseRail
    cbnz w21, Lret
    BLKOF w22, w20
    GP w20, shape
    sub w0, w0, #RAIL_ASC_E
    cmp w0, #RAIL_ASC_S-RAIL_ASC_E
    b.hi 1f
    NBI x0, x19, DU
    mov w1, w22
    bl _bx_upd
1:  BISA w20, Rail, Lret
    mov x0, x19
    mov w1, w22
    bl rs_belowtoo
    b Lret
ONF nb_rail, NEIGHBOR, BaseRail
    GET x19
    SAMEB w0, w20
    b.ne Lret
    NBI x0, x19, DD
    bl _bx_rigid
    cbz w0, 1f
    GP w20, shape
    sub w9, w0, #RAIL_ASC_E
    cmp w9, #RAIL_ASC_S-RAIL_ASC_E
    b.hi 2f
    ADR x10, rs_slopedir
    ldrb w9, [x10, w9, uxtw]
    NB x0, x19, w9
    bl _bx_rigid
    cbnz w0, 2f
1:  DROPIT
    mov x0, x19
    mov w1, w22
    bl _bx_remove
    b Lret
2:  BISA w20, PoweredRail, 3f
    BNISA w20, Rail, Lret
    DEFB w0, w21
    STREC x9, w0
    ldrb w9, [x9, #ST_XBITS]
    tbz w9, #1, Lret
    ; a junction of three rails turns with a signal
    mov w23, #DN
    mov w24, #0
21: NB x25, x19, w23
    mov x0, x25
    bl rs_railat
    tbz w0, #31, 22f
    NBI x0, x25, DU
    bl rs_railat
    tbz w0, #31, 22f
    NBI x0, x25, DD
    bl rs_railat
    tbnz w0, #31, 23f
22: add w24, w24, #1
23: add w23, w23, #1
    cmp w23, #6
    b.ne 21b
    cmp w24, #3
    b.ne Lret
    mov x0, x19
    mov w1, w20
    mov w2, #0
    bl rs_railplace
    b Lret
3:  HASSIG x19
    cbnz w0, 4f
    mov x0, x19
    mov w1, w20
    mov w2, #1
    mov w3, #0
    bl rs_railfind
    cbnz w0, 4f
    mov x0, x19
    mov w1, w20
    mov w2, #0
    mov w3, #0
    bl rs_railfind
4:  mov w23, w0
    GP w20, powered
    cmp w0, w23
    b.eq Lret
    SP w20, powered, w23
    SET3
    BLKOF w24, w20
    NBI x0, x19, DD
    mov w1, w24
    bl _bx_upd
    GP w20, shape
    sub w0, w0, #RAIL_ASC_E
    cmp w0, #RAIL_ASC_S-RAIL_ASC_E
    b.hi Lret
    NBI x0, x19, DU
    mov w1, w24
    bl _bx_upd
    b Lret
.section __TEXT,__const
rs_slopedir: .byte DE, DW, DN, DS
; by shape: the way forward | 8 one higher, the way back | 8, shape without the slope, 0
rs_ways: .byte DS, DN, RAIL_NS, 0,  DW, DE, RAIL_EW, 0,  DW, DE|8, RAIL_EW, 0,  DW|8, DE, RAIL_EW, 0
    .byte DS, DN|8, RAIL_NS, 0,  DS|8, DN, RAIL_NS, 0
.text
.p2align 2
; rs_railfind(x0 P, w1 powered rail, w2 forward, w3 depth) -> 1 when a powered one with a signal is within 8 along
; the track (findPoweredRailSignal)
rs_railfind:
    PRO
    ARGS
    cmp w22, #8
    b.ge Lret0
    GP w20, shape
    ADR x9, rs_ways
    add x9, x9, w0, uxtw #2
    ldrb w25, [x9, #2]          ; axis
    cmp w21, #0
    cinc x9, x9, eq
    ldrb w24, [x9]
    and w9, w24, #7
    NB x23, x19, w9
    tbz w24, #3, 1f
    NBI x23, x23, DU
1:  BLKOF w26, w20
2:  GET x23                     ; isSameRailWithPower
    mov w20, w0
    BLKOF w9, w20
    cmp w9, w26
    b.ne 5f
    GP w20, shape
    ADR x9, rs_ways
    add x9, x9, w0, uxtw #2
    ldrb w9, [x9, #2]
    cmp w9, w25
    b.ne 5f
    GP w20, powered
    cmp w0, #1
    b.ne 5f
    HASSIG x23
    cbnz w0, Lret1
    mov x0, x23
    mov w1, w20
    mov w2, w21
    add w3, w22, #1
    bl rs_railfind
    cbnz w0, Lret1
5:  tbnz w24, #3, Lret0         ; going up: only there
    mov w24, #8
    NBI x23, x23, DD
    b 2b
; rs_detector(x0 P, w1 state): DetectorRailBlock.checkPressed
rs_detector:
    PRO RL_SIZE
    ARGS
    CANS 1f
    b Lret
1:  GET x19
    SAMEB w0, w20
    b.ne Lret
    GP w20, powered
    mov w21, w0
    mov x0, x19
    ADR x1, rs_railbox
    mov w2, #3
    bl rs_count
    cmp w0, #0
    cset w22, ne
    BLKOF w23, w20
    cmp w22, w21
    b.eq 3f
    SP w20, powered, w22
    SET3
    mov x0, x19
    mov w1, w20
    mov x2, sp
    bl rs_railnew
    add x24, sp, #RL_C
    mov w25, #2
2:  ldr x26, [x24], #8
    GET x26
    mov w2, w0
    BLKOF w1, w2
    mov x0, x26
    mov w3, #0
    bl _bx_nfull
    sub w25, w25, #1
    cbnz w25, 2b
    mov x0, x19
    mov w1, w23
    bl rs_belowtoo
3:  cbz w22, 4f
    TSELF 20
4:  mov x0, x19
    mov w1, w23
    bl _bx_outsig
    b Lret
ONF tk_detector, TICK, DetectorRail
    GP w20, powered
    cmp w0, #1
    b.ne Lret
    mov x0, x19
    mov w1, w20
    bl rs_detector
    b Lret

; ================================================================ tripwire
; rs_tripsrc(x0 P, w1 wire): hooks to the south and west look along the line again (TripWireBlock.updateSource)
rs_tripsrc:
    PRO
    ARGS
    mov w21, #DS
1:  mov x22, x19
    mov w23, #1
2:  NB x22, x22, w21
    GET x22
    mov w24, w0
    BEQB w24, tripwire_hook, 3f
    BNEB w24, tripwire, 4f
    add w23, w23, #1
    cmp w23, #42
    b.lo 2b
    b 4f
3:  GP w24, facing
    eor w9, w21, #1
    cmp w0, w9
    b.ne 4f
    mov x0, x22
    mov w1, w24
    mov w2, #0
    mov w3, #1
    mov w4, w23
    mov w5, w20
    bl _bx_hookcalc
4:  add w21, w21, #1            ; south 3, west 4
    cmp w21, #DW
    b.ls 1b
    b Lret
ONF op_trip, ONPLACE, TripWire
    IFSAME Lret
1:  mov x0, x19
    mov w1, w20
    bl rs_tripsrc
    b Lret
ONF rm_trip, REMOVED, TripWire
    cbnz w21, Lret
    SP w20, powered, #1
    b 1b
ONF tk_trip, TICK, TripWire
    GP w20, powered
    cmp w0, #1
    b.ne Lret
    mov x0, x19
    bl rs_tripcheck
    b Lret
; rs_tripcheck(x0 P): checkPressed
rs_tripcheck:
    PRO
    mov x19, x0
    bl _bx_get
    mov w20, w0
    GP w20, powered
    mov w21, w0
    GP w20, attached
    ADR x1, rs_wirebox
    ADR x9, rs_wirebox2
    cmp w0, #1
    csel x1, x9, x1, eq
    mov x0, x19
    mov w2, #0
    bl rs_count
    cmp w0, #0
    cset w22, ne
    cmp w22, w21
    b.eq 1f
    SP w20, powered, w22
    SET3
    mov x0, x19
    mov w1, w20
    bl rs_tripsrc
1:  mov w2, #10
    cbnz w22, 2f
    mov w2, #1
    cmp w21, #1
    b.ne Lret
2:  mov x0, x19
    mov w1, w20
    bl _bx_ltick
    b Lret
; rs_hooknote(x0 P, w1 block, w2 facing): the hook and what it is on (notifyNeighbors)
rs_hooknote:
    PRO
    ARGS
    bl _bx_upd
    eor w9, w21, #1
    NB x0, x19, w9
    mov w1, w20
    bl _bx_upd
    b Lret
; rs_hooksnd(x0 P, w1 attached now, w2 powered now, w3 attached before, w4 powered before): emitState
rs_hooksnd:
    PRO
    ARGS
    LF s0, 0.4
    cmp w21, w23
    b.eq 2f
    mov w1, #SND_block_tripwire_click_on
    LF s1, 0.6
    mov w25, #GE_block_activate
    cbnz w21, 1f
    mov w1, #SND_block_tripwire_click_off
    fmov s1, #0.5
    mov w25, #GE_block_deactivate
1:  mov x0, x19
    bl _bx_sndv
    mov x0, x19
    mov w1, w25
    mov w2, #-1
    bl _bx_ge
    b Lret
2:  cmp w20, w22
    b.eq Lret
    mov w1, #SND_block_tripwire_attach
    mov w25, #GE_block_attach
    LF s1, 0.7
    cbnz w20, 1b
    bl _bx_randf                ; 1.2 / (f * 0.2 + 0.9)
    LF s1, 0.2
    fmul s0, s0, s1
    LF s1, 0.9
    fadd s0, s0, s1
    LF s1, 1.2
    fdiv s1, s1, s0
    LF s0, 0.4
    mov w1, #SND_block_tripwire_detach
    mov w25, #GE_block_detach
    b 1b
; _bx_hookcalc(x0 P, w1 hook, w2 it is gone, w3 tell the neighbours, w4 steps to the wire that changed or -1, w5 its
; state): TripWireHookBlock.calculateState
.set HK_WIRES, 0        ; u32[42] wire at each step, -1 none
.set HK_ATT0, 168
.set HK_POW0, 172
.set HK_SRC, 176
.set HK_SST, 180
.set HK_GONE, 184
.set HK_UPD, 188
FN _bx_hookcalc
    PRO 192
    ARGS
    str w21, [sp, #HK_GONE]
    str w22, [sp, #HK_UPD]
    stp w4, w5, [sp, #HK_SRC]
    GP w20, facing
    tbnz w0, #31, Lret
    mov w21, w0
    GP w20, attached
    str w0, [sp, #HK_ATT0]
    GP w20, powered
    str w0, [sp, #HK_POW0]
    ldr w9, [sp, #HK_GONE]
    eor w22, w9, #1             ; attached
    mov w23, #0                 ; powered
    mov w24, #0                 ; steps to the other hook
    mov w25, #1
    mov x26, x19
1:  NB x26, x26, w21
    GET x26
    mov w27, w0
    BNEB w27, tripwire_hook, 2f
    GP w27, facing
    eor w9, w21, #1
    cmp w0, w9
    csel w24, w25, w24, eq
    b 5f
2:  ldp w9, w10, [sp, #HK_SRC]
    cmp w9, w25
    b.eq 3f
    BEQB w27, tripwire, 4f
    mov w9, #-1
    str w9, [sp, w25, uxtw #2]
    mov w22, #0
    b 45f
3:  mov w27, w10
4:  str w27, [sp, w25, uxtw #2]
    GP w27, disarmed
    cmp w0, #1
    cset w9, ne                 ; armed
    str w9, [x29, #88]
    GP w27, powered
    cmp w0, #1
    cset w10, eq
    ldr w9, [x29, #88]
    and w10, w10, w9
    orr w23, w23, w10
    ldr w10, [sp, #HK_SRC]
    cmp w10, w25
    b.ne 45f
    and w22, w22, w9
    TSELF 10
45: add w25, w25, #1
    cmp w25, #42
    b.lo 1b
5:  cmp w24, #1
    csel w22, w22, wzr, hi
    and w23, w23, w22
    BLKOF w25, w20
    DEFB w26, w25
    SP w26, attached, w22
    SP w26, powered, w23
    cbz w24, 6f
    ldr x10, [x28, w21, uxtw #3] ; the other end
    mov w11, w24
    madd x27, x10, x11, x19
    eor w9, w21, #1
    mov w0, w26
    mov w1, #K_facing
    mov w2, w9
    bl _bx_pset
    mov w1, w0
    mov x0, x27
    bl _bx_set3
    mov x0, x27
    mov w1, w25
    eor w2, w21, #1
    bl rs_hooknote
    GET x19
    BEQB w0, tripwire_hook, 51f
    mov x0, x19
    mov w1, w26
    bl rs_hookgone
    b Lret
51: mov x0, x27
    bl 52f
    b 6f
52: mov w1, w22                 ; the sound of the change at x0
    mov w2, w23
    ldp w3, w4, [sp, #HK_ATT0]
    b rs_hooksnd
6:  mov x0, x19
    bl 52b
    ldr w9, [sp, #HK_GONE]
    cbnz w9, 7f
    mov w0, w26
    mov w1, #K_facing
    mov w2, w21
    bl _bx_pset
    mov w1, w0
    mov x0, x19
    bl _bx_set3
    ldr w9, [sp, #HK_UPD]
    cbz w9, 7f
    mov x0, x19
    mov w1, w25
    mov w2, w21
    bl rs_hooknote
7:  ldr w9, [sp, #HK_ATT0]
    cmp w9, w22
    b.eq Lret
    mov w25, #1                 ; the wires between follow
    mov x26, x19
8:  cmp w25, w24
    b.hs Lret
    NB x26, x26, w21
    ldr w27, [sp, w25, uxtw #2]
    add w25, w25, #1
    tbnz w27, #31, 8b
    GET x26
    BEQB w0, tripwire, 9f
    BNEB w0, tripwire_hook, 8b
9:  SP w27, attached, w22
    mov x0, x26
    mov w1, w27
    bl _bx_set3
    b 8b
; rs_hookgone(x0 P, w1 hook): TripWireHookBlock.affectNeighborsAfterRemoval
rs_hookgone:
    PRO
    ARGS
    GP w20, powered
    mov w21, w0
    GP w20, attached
    orr w0, w0, w21
    cbz w0, Lret
    mov x0, x19
    mov w1, w20
    mov w2, #1
    mov w3, #0
    mov w4, #-1
    bl _bx_hookcalc
    cbz w21, Lret
    GP w20, facing
    mov w2, w0
    mov x0, x19
    BLKOF w1, w20
    bl rs_hooknote
    b Lret
ONF rm_hook, REMOVED, TripWireHook
    cbnz w21, Lret
    mov x0, x19
    mov w1, w20
    bl rs_hookgone
    b Lret
ONF tk_hook, TICK, TripWireHook
    mov w3, #1
1:  mov x0, x19
    mov w1, w20
    mov w2, #0
    mov w4, #-1
    bl _bx_hookcalc
    b Lret
ONF sp_hook, SETPLACED, TripWireHook
    mov w3, #0
    b 1b

; ================================================================ shelves (shelf.rs)
; rs_shelfat(x0 P, w1 facing or -1) -> its SIDE_ when a powered shelf (facing that way) is there, else -1
rs_shelfat:
    PRO
    ARGS
    GET x19
    mov w21, w0
    BNTAG w21, wooden_shelves, LretN
    GP w21, powered
    cmp w0, #1
    b.ne LretN
    tbnz w20, #31, 1f
    GP w21, facing
    cmp w0, w20
    b.ne LretN
1:  GP w21, side_chain
    b Lret
; rs_shelfset(x0 P, w1 SIDE_)
rs_shelfset:
    PRO
    ARGS
    GET x19
    mov w21, w0
    GP w21, side_chain
    cmp w0, w20
    b.eq Lret
    SP w21, side_chain, w20
    mov x0, x19
    mov w1, w21
    bl _bx_set3
    b Lret
; rs_shelflen(x0 P) -> how many powered shelves hang together there, 0 none
rs_shelflen:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    add x1, sp, #16
    bl _blk_shelves
    ldp x29, x30, [sp], #64
    ret
; _blk_shelves(x0 P, x1 P[5]) -> w0 how many powered shelves hang together there, 0 none; in the list from left to right as
; seen from the front (shelf.rs shelf_chain). x28 = _bx
FN _blk_shelves
    PRO
    mov x19, x0
    mov x26, x1
    mov w1, #-1
    bl rs_shelfat
    tbnz w0, #31, Lret0
    GET x19
    GP w0, facing
    mov w20, w0
    str x19, [x26]
    mov w21, #1                 ; how many
    CW w22, w20
    mov w23, #SIDE_LEFT
1:  mov x24, x19
    mov w25, #1
2:  NB x24, x24, w22
    mov x0, x24
    mov w1, w20
    bl rs_shelfat
    cmp w0, #SIDE_CENTER
    ccmp w0, w23, #4, ne
    b.ne 5f
    mov w27, w0
    cmp w23, #SIDE_LEFT
    mov w9, w21
    b.ne 4f
3:  sub w10, w9, #1             ; on the left: before the others
    ldr x11, [x26, w10, uxtw #3]
    str x11, [x26, w9, uxtw #3]
    subs w9, w9, #1
    b.ne 3b
4:  str x24, [x26, w9, uxtw #3]
    add w21, w21, #1
    cmp w27, #SIDE_CENTER
    b.ne 5f
    add w25, w25, #1
    cmp w25, #3
    b.lo 2b
5:  cmp w23, #SIDE_RIGHT
    mov w0, w21
    b.eq Lret
    mov w23, #SIDE_RIGHT
    CCW w22, w20
    b 1b
.section __TEXT,__const
; SIDE_ after joining a shelf on the right, on the left, after losing the right one, the left one
rs_joinr: .byte SIDE_LEFT, SIDE_CENTER, SIDE_CENTER, SIDE_LEFT
rs_joinl: .byte SIDE_RIGHT, SIDE_RIGHT, SIDE_CENTER, SIDE_CENTER
rs_loser: .byte SIDE_UNCONNECTED, SIDE_RIGHT, SIDE_RIGHT, SIDE_UNCONNECTED
rs_losel: .byte SIDE_UNCONNECTED, SIDE_UNCONNECTED, SIDE_LEFT, SIDE_LEFT
.text
.p2align 2
; rs_shelfoff(x0 P, w1 shelf): updateNeighborsAfterPoweringDown
rs_shelfoff:
    PRO
    ARGS
    GP w20, facing
    mov w21, w0
    CW w9, w21
    ADR x23, rs_loser
    bl 1f
    CCW w9, w21
    ADR x23, rs_losel
    bl 1f
    b Lret
1:  mov x24, x30
    NB x22, x19, w9
    mov x0, x22
    mov w1, w21
    bl rs_shelfat
    tbnz w0, #31, 2f
    ldrb w1, [x23, w0, uxtw]
    mov x0, x22
    bl rs_shelfset
2:  ret x24
ONF rm_shelf, REMOVED, Shelf
    mov x0, x19
    BLKOF w1, w20
    bl _bx_outsig
1:  mov x0, x19
    mov w1, w20
    bl rs_shelfoff
    b Lret
ONF op_shelf, ONPLACE, Shelf
    GP w20, powered
    cmp w0, #1
    b.ne 1b
    BNTAG w20, wooden_shelves, Lret
    GP w20, side_chain          ; it or what was there already belongs to a chain
    cbnz w0, Lret
    BNTAG w21, wooden_shelves, 2f
    GP w21, powered
    cmp w0, #1
    b.ne 2f
    GP w21, side_chain
    cbnz w0, Lret
2:  GP w20, facing
    mov w22, w0
    CW w9, w22
    NB x23, x19, w9
    CCW w9, w22
    NB x24, x19, w9
    mov x0, x23
    mov w1, w22
    bl rs_shelfat
    mov w25, w0                 ; left
    mov x0, x24
    mov w1, w22
    bl rs_shelfat
    mov w26, w0                 ; right
    mov w21, #0                 ; chain lengths there
    mov w22, #0
    tbnz w25, #31, 3f
    mov x0, x23
    bl rs_shelflen
    mov w21, w0
3:  tbnz w26, #31, 4f
    mov x0, x24
    bl rs_shelflen
    mov w22, w0
4:  mov w27, #SIDE_UNCONNECTED
    mov w20, #1
    cbz w21, 5f
    cmp w21, #2
    b.hi 5f
    ADR x9, rs_joinl
    ldrb w27, [x9, w27, uxtw]
    ADR x9, rs_joinr
    ldrb w1, [x9, w25, uxtw]
    add w20, w20, w21
    mov x0, x23
    bl rs_shelfset
5:  cbz w22, 6f
    add w9, w20, w22
    cmp w9, #3
    b.hi 6f
    ADR x9, rs_joinr
    ldrb w27, [x9, w27, uxtw]
    ADR x9, rs_joinl
    ldrb w1, [x9, w26, uxtw]
    mov x0, x24
    bl rs_shelfset
6:  mov x0, x19
    mov w1, w27
    bl rs_shelfset
    b Lret
ONF nb_shelf, NEIGHBOR, Shelf
    HASSIG x19
    mov w22, w0
    GP w20, powered
    cmp w0, w22
    b.eq Lret
    SP w20, powered, w22
    cbnz w22, 1f
    SP w20, side_chain, #SIDE_UNCONNECTED
1:  SET3
    mov w1, #SND_block_shelf_activate
    mov w9, #SND_block_shelf_deactivate
    cmp w22, #0
    csel w1, w1, w9, ne
    mov x0, x19
    bl _bx_snd
    mov x0, x19
    mov w1, w22
    bl rs_active
    b Lret

; ================================================================ pistons (pistons.rs)
; ---------------------------------------------------------------- moving piston block entities
; rs_mpfind(x0 P) -> x0 its record or 0. Leaf, x9-x12
rs_mpfind:
    ADR x9, rs_mp
    ldr x9, [x9]
    ADR x10, _blk_npistons
    ldr w10, [x10]
    ldr x11, [x28, #BX_LVL]
1:  cbz w10, 2f
    ldp x12, x13, [x9]
    cmp x12, x11
    ccmp x13, x0, #0, eq
    b.eq 3f
    add x9, x9, #MP_SIZE
    sub w10, w10, #1
    b 1b
2:  mov x0, #0
    ret
3:  mov x0, x9
    ret
; _bx_piston_gone(x0 P): takes the record away; the others keep their order
FN _bx_piston_gone
    str x30, [sp, #-16]!
    bl rs_mpfind
    cbz x0, 1f
    ADR x9, _blk_npistons
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
    ADR x9, rs_mp
    ldr x9, [x9]
    lsl x11, x10, #6
    add x9, x9, x11
    add x1, x0, #MP_SIZE
    sub x2, x9, x0
    bl _memmove
1:  ldr x30, [sp], #16
    ret
; rs_mpadd(x0 P, w1 moved state, w2 facing, w3 extending, w4 the piston's own): a new one at progress 0
rs_mpadd:
    PRO
    ARGS
    bl _bx_piston_gone
    ADR x24, _blk_npistons
    ldr w25, [x24]
    ADR x26, rs_mp
    ADR x27, rs_mpcap
    ldr w9, [x27]
    cmp w25, w9
    b.lo 1f
    lsl w9, w9, #1
    mov w10, #256
    cmp w9, w10
    csel w9, w9, w10, hi
    str w9, [x27]
    lsl x1, x9, #6
    ldr x0, [x26]
    bl _realloc
    str x0, [x26]
1:  ldr x0, [x26]
    lsl x9, x25, #6
    add x0, x0, x9
    add w25, w25, #1
    str w25, [x24]
    ldr x9, [x28, #BX_LVL]
    stp x9, x19, [x0, #MP_LVL]
    stp w20, w21, [x0, #MP_MOVED]
    stp w22, w23, [x0, #MP_EXT]
    stp wzr, wzr, [x0, #MP_PROG]
    ADR x9, rs_mpid
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    stp xzr, x10, [x0, #MP_LAST]
    str xzr, [x0, #MP_DEATH]
    b Lret
; _bx_piston_carried(x0 P) -> w0 the state being moved or -1
FN _bx_piston_carried
    str x30, [sp, #-16]!
    bl rs_mpfind
    ldr x30, [sp], #16
    cbz x0, 1f
    ldr w0, [x0, #MP_MOVED]
    ret
1:  mov w0, #-1
    ret
; _bx_piston_support(x0 P, w1 moving_piston state) -> w0 the state whose faces count (query.rs support_state_for).
; A block still on its way is off its cell and supports nothing: it stays moving_piston, which has no faces.
FN _bx_piston_support
    PRO
    ARGS
    ldr x9, [x28, #BX_GEN]          ; none moves in world generation
    cbnz x9, LretS
    bl rs_mpfind
    cbz x0, LretS
    mov x21, x0
    ldr w22, [x21, #MP_MOVED]
    ldr s0, [x21, #MP_PROG]
    fmov s1, #1.0
    fcmp s0, s1
    cset w23, ge                ; arrived
    ldp w24, w25, [x21, #MP_EXT]
    cbnz w25, 1f
    cbz w23, LretS
    b 9f
1:  cbnz w24, 2f                ; the base going back: whole when home, extended before
    BNISA w22, PistonBase, LretS
    cbnz w23, 9f
    SP w22, extended, #1
    b 9f
2:  cbz w23, LretS
    BNEB w22, piston_head, LretS
    BEQB w22, soul_sand, 3f         ; what collides carries, not what the block would lend (moving_block_shape):
    BNEB w22, mud, 9f               ; both are 14/16 high, as seven layers of snow are
3:  DEFN w22, snow
    SP w22, layers, #7
9:  mov w0, w22
    b Lret
; _blk_piston(LVL*, w1 x, w2 y, w3 z) -> x0 MP record or 0, for drawing, colliding and saving. Valid until the next call
FN _blk_piston
    BXENTER
    PK x0, w1, w2, w3
    bl rs_mpfind
    LEAVE
; _blk_piston_nth(w0 i) -> x0 the i-th of all moving ones, in all levels (MP_LVL), or 0. Main thread, for drawing
FN _blk_piston_nth
    ADR x9, _blk_npistons
    ldr w9, [x9]
    cmp w0, w9
    b.hs 1f
    ADR x9, rs_mp
    ldr x9, [x9]
    lsl w0, w0, #6                  ; MP_SIZE
    add x0, x9, x0
    ret
1:  mov x0, #0
    ret
; _blk_pistonboxes(LVL*, const double bounds[6], double *out or 0, w3 cap, i32 *cells or 0) -> w0 n: like _ent_boxes, but
; the boxes of this level's moving pistons that overlap bounds. A moving block is up to a block away from its cell, so
; this goes over the few that move and not over cells. Call it only while _blk_npistons is not 0. The part that moves is
; left out for what a piston pushes the same way right now (_blk_pushdir).
; piston_shape.rs PistonBlockBindings::collision_shape; collisions.rs with_piston_noclip.
.set PX_LVL, 48*BOX_MAX
.set PX_IX, PX_LVL+8
.set PX_CELLS, PX_IX+8
.set PX_OWN, PX_CELLS+8
.set PX_SIZE, PX_OWN+8
FN _blk_pistonboxes
    ENTER PX_SIZE
    ADR x28, _bx
    str x0, [sp, #PX_LVL]
    str xzr, [sp, #PX_IX]
    str x4, [sp, #PX_CELLS]
    mov x19, x1
    mov x20, x2
    mov w21, w3
    mov w22, #0
1:  ldr w9, [sp, #PX_IX]
    ADR x10, _blk_npistons
    ldr w10, [x10]
    cmp w9, w10
    b.hs 9f
    add w10, w9, #1
    str w10, [sp, #PX_IX]
    ADR x23, rs_mp
    ldr x23, [x23]
    add x23, x23, x9, lsl #6
    ldr x9, [x23, #MP_LVL]
    ldr x10, [sp, #PX_LVL]
    cmp x9, x10
    b.ne 1b
    ; is any of it near: its cell and the ones around
    ldr x24, [x23, #MP_P]
    UNP x24
    ldp d0, d1, [x19]
    ldp d2, d3, [x19, #16]
    ldp d4, d5, [x19, #32]
    fmov d6, #1.0
    fmov d7, #2.5                   ; a fence on its way up reaches that far
    scvtf d16, w1
    fsub d17, d16, d6
    fadd d18, d16, d7
    fcmp d3, d17
    fccmp d18, d0, #8, pl
    b.mi 1b
    scvtf d16, w2
    fsub d17, d16, d6
    fadd d18, d16, d7
    fcmp d4, d17
    fccmp d18, d1, #8, pl
    b.mi 1b
    scvtf d16, w3
    fsub d17, d16, d6
    fadd d18, d16, d7
    fcmp d5, d17
    fccmp d18, d2, #8, pl
    b.mi 1b
    ldp w25, w26, [x23, #MP_MOVED]  ; state, facing
    ldp w27, w9, [x23, #MP_EXT]     ; w27 extending
    str w9, [sp, #PX_OWN]           ; the piston's own part
    ; the block that stays: the base of a piston going back
    orr w10, w27, w9, lsl #1
    cmp w10, #2
    b.ne 2f
    BNISA w25, PistonBase, 2f
    mov w9, w25
    SP w9, extended, #1
    movi d11, #0
    movi d12, #0
    movi d13, #0
    bl 5f
    cbz w0, 9f
2:  ; the part that moves
    ldr s14, [x23, #MP_PROG]
    fmov s1, #1.0
    fcmp s14, s1
    b.ge 3f
    ADR x9, _blk_pushdir
    ldr w9, [x9]
    eor w10, w27, #1
    eor w10, w10, w26
    add w10, w10, #1                ; the way it goes: facing, or back
    cmp w9, w10
    b.eq 1b
3:  mov w9, w25
    ldr w10, [sp, #PX_OWN]
    cbz w10, 4f
    mov w0, w26                     ; a head, with a short arm at first or, going back, at last
    mov w1, #0
    bl rs_headstate
    mov w9, w0
    fmov s1, #1.0
    fsub s0, s1, s14
    fmov s2, #0.25
    fcmp s0, s2
    cset w10, mi
    eor w10, w10, w27
    SP w9, short, w10
4:  fmov s1, #1.0
    fsub s0, s14, s1                ; extending: from the cell before
    fneg s1, s0
    cmp w27, #0
    fcsel s0, s0, s1, ne
    fneg s1, s0
    tst w26, #1                     ; D N W are the negative ones
    fcsel s0, s0, s1, ne
    fcvt d0, s0
    movi d1, #0
    lsr w10, w26, #1
    cmp w10, #1
    fcsel d12, d0, d1, lo           ; D U
    fcsel d13, d0, d1, eq           ; N S
    fcsel d11, d0, d1, hi           ; W E
    bl 5f
    cbnz w0, 1b
9:  mov w0, w22
    LEAVE
; state w9 at x24, moved by d11-d13: adds what overlaps. -> w0 0 when that is enough
5:  str x30, [x29, #160]            ; ENTER leaves these free
    str w9, [x29, #168]
    UNP x24
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, w9
    mov x0, sp
    bl _block_boxes
    mov x9, sp
6:  cbz w0, 8f
    sub w0, w0, #1
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    ldp d4, d5, [x9, #32]
    add x9, x9, #48
    fadd d0, d0, d11
    fadd d1, d1, d12
    fadd d2, d2, d13
    fadd d3, d3, d11
    fadd d4, d4, d12
    fadd d5, d5, d13
    ldp d16, d17, [x19]
    ldp d18, d19, [x19, #16]
    ldp d20, d21, [x19, #32]
    fcmp d16, d3
    b.pl 6b
    fcmp d19, d0
    b.le 6b
    fcmp d17, d4
    b.pl 6b
    fcmp d20, d1
    b.le 6b
    fcmp d18, d5
    b.pl 6b
    fcmp d21, d2
    b.le 6b
    add w22, w22, #1
    cbz x20, 7f
    stp d0, d1, [x20], #16
    stp d2, d3, [x20], #16
    stp d4, d5, [x20], #16
    ldr x10, [sp, #PX_CELLS]
    cbz x10, 61f
    UNP x24
    ldr w11, [x29, #168]
    stp w1, w2, [x10], #8
    stp w3, w11, [x10], #8
    str x10, [sp, #PX_CELLS]
61: cmp w22, w21
    b.lo 6b
7:  mov w0, #0
    b 81f
8:  mov w0, #1
81: ldr x30, [x29, #160]
    ret
; _blk_piston_load(LVL*, w1 x, w2 y, w3 z, w4 moved state, w5 facing, w6 bit 0 extending, bit 1 own part, s0 progress)
FN _blk_piston_load
    BXENTER 16
    str s0, [sp]
    PK x0, w1, w2, w3
    mov w1, w4
    mov w2, w5
    and w3, w6, #1
    ubfx w4, w6, #1, #1
    bl rs_mpadd
    ldr s0, [sp]
    stp s0, s0, [x0, #MP_PROG]
    LEAVE
; rs_mpfinal(x0 P): PistonMovingBlockEntity.finalTick: lands at once
rs_mpfinal:
    PRO
    mov x19, x0
    bl rs_mpfind
    cbz x0, Lret
    ADR x9, _bx_client
    ldr w9, [x9]
    cbnz w9, 11f                ; a client finishes it even at the end of its way
    ldr s0, [x0, #MP_PROGO]
    fmov s1, #1.0
    fcmp s0, s1
    b.ge Lret
11: ldr w20, [x0, #MP_MOVED]
    ldr w21, [x0, #MP_SRC]
    mov x0, x19
    bl _bx_piston_gone
    GET x19
    BNEB w0, moving_piston, Lret
    ldr w0, [x28, #BX_AIRST]
    cbnz w21, 1f
    mov x0, x19
    mov w1, w20
    bl _bx_fromshapes
1:  mov w20, w0
    SET3
    mov x0, x19
    BLKOF w1, w20
    bl _bx_nchanged
    b Lret
; _blk_pistons(LVL*): ticks this level's moving pistons in the order they began. Call once a tick where vanilla ticks
; block entities, after the scheduled ticks and block events
FN _blk_pistons
    BXENTER
    ADR x9, rs_mpid
    ldr x20, [x9]               ; only those there are now
    mov x21, #0                 ; the last one done
    mov w22, #0                 ; about where it was
1:  ADR x9, _blk_npistons
    ldr w23, [x9]
    ADR x9, rs_mp
    ldr x24, [x9]
    cmp w22, w23
    csel w22, w22, w23, lo
2:  cbz w22, 3f                 ; back while ids are newer than the last one
    sub w9, w22, #1
    lsl x10, x9, #6
    add x10, x10, x24
    ldr x10, [x10, #MP_ID]
    cmp x10, x21
    csel w22, w9, w22, hi
    b.hi 2b
3:  cmp w22, w23
    b.hs 9f
    lsl x10, x22, #6
    add x19, x24, x10
    add w22, w22, #1
    ldr x9, [x19, #MP_ID]
    cmp x9, x20
    b.hi 9f
    mov x21, x9
    ldr x9, [x19, #MP_LVL]
    ldr x10, [x28, #BX_LVL]
    cmp x9, x10
    b.ne 3b
    ldr x0, [x19, #MP_P]
    bl _bx_loaded
    cbz w0, 1b
    mov x0, x19
    bl rs_mptick
    b 1b
9:  LEAVE
; _blk_client_event(LVL*, w1 x, w2 y, w3 z, w4 a, w5 b) -> w0 1 when the block there has one (pistons.rs client_block_event): what
; a server's client does with a block event. _bx_client is 1 meanwhile: no neighbour hears of it but by its shape, nothing
; drops, sounds or is put off (the server sends those), and the moved blocks wait for the server's.
FN _blk_client_event
    BXENTER
    PK x19, w1, w2, w3
    mov w20, w4
    mov w21, w5
    ADR x22, _bx_client
    mov w9, #1
    str w9, [x22]
    GET x19
    mov w1, w0
    mov x0, x19
    mov w2, w20
    mov w3, w21
    bl _bx_event
    str wzr, [x22]
    LEAVE
; _blk_client_pistons(LVL*): _blk_pistons for a server's client. One whose block the server has replaced is dropped
FN _blk_client_pistons
    ADR x9, _blk_npistons
    ldr w9, [x9]
    cbnz w9, 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _bx_client
    mov w10, #1
    str w10, [x9]
    bl _blk_pistons
    ADR x9, _bx_client
    str wzr, [x9]
    ldp x29, x30, [sp], #16
    ret
; rs_mptick(x0 record): PistonMovingBlockEntity.tick
rs_mptick:
    PRO
    mov x24, x0
    ldr x19, [x24, #MP_P]
    ADR x9, _bx_client
    ldr w9, [x9]
    cbz w9, 11f
    GET x19
    BEQB w0, moving_piston, 11f
    mov x0, x19
    bl _bx_piston_gone
    b Lret
11:
    ldr x9, [x28, #BX_LVL]
    ldr x9, [x9, #LVL_TIME]
    str x9, [x24, #MP_LAST]
    ldr s0, [x24, #MP_PROG]
    str s0, [x24, #MP_PROGO]
    ldp w20, w21, [x24, #MP_MOVED]
    fmov s1, #1.0
    fcmp s0, s1
    b.lt 12f
    ADR x9, _bx_client
    ldr w9, [x9]
    cbz w9, 3f
    ldr w9, [x24, #MP_DEATH]    ; a client waits for the server's block
    cmp w9, #5
    b.hs 3f
    add w9, w9, #1
    str w9, [x24, #MP_DEATH]
    b Lret
12: ; half a block further
    fmov s2, #0.5
    fadd s1, s0, s2
    fmov s2, #1.0
    fminnm s1, s1, s2
    str s1, [x24, #MP_PROG]
    FXP PUSHENT, Lret
    mov x9, x16
    ldp w10, w6, [x24, #MP_EXT]
    cmp w10, #0
    cset w11, eq
    eor w4, w21, w11            ; going back: the other way
    orr w6, w10, w6, lsl #1
    mov w5, w20
    UNP x19
    ldr x0, [x28, #BX_LVL]
    blr x9
    b Lret
3:  mov x0, x19                 ; there: becomes the block
    bl _bx_piston_gone
    GET x19
    BNEB w0, moving_piston, Lret
    mov x0, x19
    mov w1, w20
    bl _bx_fromshapes
    mov w21, w0
    BNSF w21, SF_AIR, 4f
    SETF 340
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, #3
    mov w4, #512
    bl _bx_update_or_destroy
    b Lret
4:  mov w20, w21
    BNSF w20, SF_WATERLOGGED, 5f
    SP w20, waterlogged, #0
5:  SETF 67
    mov x0, x19
    BLKOF w1, w20
    bl _bx_nchanged
    b Lret

; ---------------------------------------------------------------- what a piston moves (PistonStructureResolver)
.set PR_P, 0            ; P of the piston
.set PR_DIR, 8          ; u32 its facing
.set PR_PUSH, 12        ; u32 the way blocks go
.set PR_EXT, 16         ; u32
.set PR_N, 20           ; u32
.set PR_ND, 24          ; u32
.set PR_LIST, 32        ; P[13] to push
.set PR_DEL, 136        ; P[PRDMAX] to destroy
.set PRDMAX, 56
.set PR_SIZE, 592
; push reactions: ST_PUSH (level/data.rs PushReaction)
.set PUSH_BOTH, 0
.set PUSH_ONLY, 1
.set PUSH_POPPED, 2
.set PUSH_NEVER, 3
; rs_react(w0 state) -> w0 its reaction. Leaf
.macro REACT wd, ws
    STREC x16, \ws
    ldrb \wd, [x16, #ST_PUSH]
.endm
; rs_step(x0 P, w1 dir, w2 n) -> x0 P n steps on, n may be negative. Leaf
rs_step:
    ldr x3, [x28, w1, uxtw #3]
    sxtw x2, w2
    madd x0, x3, x2, x0
    ret
; rs_pushable(x0 P, w1 state, w2 dir it would go, w3 may be destroyed, w4 dir it is pulled or pushed from): isPushable
rs_pushable:
    PRO
    ARGS
    ldr x9, [x28, #BX_LVL]
    ldp w10, w11, [x9, #LVL_DMINY]
    and w12, w19, #0xfff
    sub w12, w12, #2048
    subs w24, w12, w10          ; height above the floor
    b.lt Lret0
    sub w25, w11, #1
    cmp w24, w25
    b.gt Lret0
    FXP BORDER, 1f
    mov x9, x16
    UNP x19
    ldr x0, [x28, #BX_LVL]
    blr x9
    cbz w0, Lret0
1:  BSF w20, SF_AIR, Lret1
    cmp w21, #DD
    ccmp w24, #0, #0, eq
    b.eq Lret0
    cmp w21, #DU
    ccmp w24, w25, #0, eq
    b.eq Lret0
    BEQB w20, piston, 3f
    BEQB w20, sticky_piston, 3f
    STREC x9, w20
    ldr s0, [x9, #ST_HARD]
    fmov s1, #-1.0
    fcmp s0, s1
    b.eq Lret0
    ldrb w9, [x9, #ST_PUSH]
    cmp w9, #PUSH_NEVER
    b.eq Lret0
    mov w0, w22
    cmp w9, #PUSH_POPPED
    b.eq Lret
    cmp w9, #PUSH_ONLY
    b.ne 4f
    cmp w21, w23
    cset w0, eq
    b Lret
3:  GP w20, extended
    cmp w0, #1
    b.eq Lret0
4:  BSF w20, SF_BLOCKENT, Lret0
    b Lret1
; rs_sticky(w0 state) -> 1 slime, 2 honey, 0 neither. Leaf
rs_sticky:
    BLKOF w16, w0
    NBLK w17, slime_block
    cmp w16, w17
    cset w0, eq
    NBLK w17, honey_block
    cmp w16, w17
    mov w17, #2
    csel w0, w17, w0, eq
    ret
; rs_stick(w0 state, w1 state) -> 1 when they pull each other: one is sticky, and not slime with honey
rs_stick:
    str x30, [sp, #-16]!
    mov w2, w1
    bl rs_sticky
    mov w3, w0
    mov w0, w2
    bl rs_sticky
    ldr x30, [sp], #16
    orr w0, w0, w3
    cmp w0, #3
    csel w0, w0, wzr, ne
    cmp w0, #0
    cset w0, ne
    ret
; rs_resolve(x0 P, w1 facing, w2 extending, x3 PR*) -> 1 when it can move; fills PR
rs_resolve:
    PRO
    mov x27, x3
    str x0, [x27, #PR_P]
    cmp w2, #0
    cset w9, eq
    eor w9, w9, w1
    stp w1, w9, [x27, #PR_DIR]
    stp w2, wzr, [x27, #PR_EXT]
    str wzr, [x27, #PR_ND]
    mov w20, w1
    mov w21, w2
    cmp w2, #0
    mov w2, #2
    csinc w2, w2, wzr, eq
    bl rs_step
    mov x19, x0
    GET x19
    mov w22, w0
    mov x0, x19
    mov w1, w22
    ldr w2, [x27, #PR_PUSH]
    mov w3, #0
    mov w4, w20
    bl rs_pushable
    cbnz w0, 1f
    cbz w21, Lret0
    REACT w9, w22
    cmp w9, #PUSH_POPPED
    b.ne Lret0
    str x19, [x27, #PR_DEL]
    mov w9, #1
    str w9, [x27, #PR_ND]
    b Lret1
1:  mov x0, x19
    ldr w1, [x27, #PR_PUSH]
    bl rs_line
    cbz w0, Lret0
    mov w23, #0
2:  ldr w9, [x27, #PR_N]
    cmp w23, w9
    b.hs Lret1
    add x9, x27, #PR_LIST
    ldr x19, [x9, w23, uxtw #3]
    GET x19
    bl rs_sticky
    cbz w0, 3f
    mov x0, x19
    bl rs_branch
    cbz w0, Lret0
3:  add w23, w23, #1
    b 2b
; rs_line(x0 P, w1 dir it is reached by; x27 PR) -> 0 when it is too much: addBlockLine
rs_line:
    PRO
    mov x19, x0
    mov w20, w1
    GET x19
    mov w21, w0
    BSF w21, SF_AIR, Lret1
    ldr w22, [x27, #PR_PUSH]
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, #0
    mov w4, w20
    bl rs_pushable
    cbz w0, Lret1
    ldr x9, [x27, #PR_P]
    cmp x19, x9
    b.eq Lret1
    mov x0, x19
    bl rs_listed
    tbz w0, #31, Lret1
    mov w23, #1                 ; blocks in the row so far
    ldr w9, [x27, #PR_N]
    cmp w9, #12
    b.ge Lret0
    ; what sticks behind it comes along
1:  mov w0, w21
    bl rs_sticky
    cbz w0, 2f
    mov x0, x19
    mov w1, w22
    neg w2, w23
    bl rs_step
    mov x24, x0
    mov w25, w21
    GET x24
    mov w21, w0
    BSF w21, SF_AIR, 2f
    mov w0, w25
    mov w1, w21
    bl rs_stick
    cbz w0, 2f
    mov x0, x24
    mov w1, w21
    mov w2, w22
    mov w3, #0
    eor w4, w22, #1
    bl rs_pushable
    cbz w0, 2f
    ldr x9, [x27, #PR_P]
    cmp x24, x9
    b.eq 2f
    add w23, w23, #1
    ldr w9, [x27, #PR_N]
    add w9, w9, w23
    cmp w9, #12
    b.gt Lret0
    b 1b
2:  mov w24, w23                ; added
3:  sub w23, w23, #1            ; the last one first
    mov x0, x19
    mov w1, w22
    neg w2, w23
    bl rs_step
    bl rs_list
    cbnz w23, 3b
    mov w23, #1
4:  mov x0, x19
    mov w1, w22
    mov w2, w23
    bl rs_step
    mov x25, x0
    bl rs_listed
    tbnz w0, #31, 6f
    ; it runs into a row found before: that row goes behind this one
    mov w26, w0
    mov w1, w24
    bl rs_reorder
    add w24, w24, w26
    mov w23, #0
5:  add x9, x27, #PR_LIST
    ldr x25, [x9, w23, uxtw #3]
    GET x25
    bl rs_sticky
    cbz w0, 51f
    mov x0, x25
    bl rs_branch
    cbz w0, Lret0
51: add w23, w23, #1
    cmp w23, w24
    b.ls 5b
    b Lret1
6:  GET x25
    mov w21, w0
    BSF w21, SF_AIR, Lret1
    mov x0, x25
    mov w1, w21
    mov w2, w22
    mov w3, #1
    mov w4, w22
    bl rs_pushable
    cbz w0, Lret0
    ldr x9, [x27, #PR_P]
    cmp x25, x9
    b.eq Lret0
    REACT w9, w21
    cmp w9, #PUSH_POPPED
    b.ne 7f
    ldr w9, [x27, #PR_ND]
    cmp w9, #PRDMAX
    b.hs Lret0
    add x10, x27, #PR_DEL
    str x25, [x10, w9, uxtw #3]
    add w9, w9, #1
    str w9, [x27, #PR_ND]
    b Lret1
7:  ldr w9, [x27, #PR_N]
    cmp w9, #12
    b.ge Lret0
    mov x0, x25
    bl rs_list
    add w24, w24, #1
    add w23, w23, #1
    b 4b
; rs_list(x0 P): to_push.push. rs_listed(x0 P) -> its place or -1. Leaf
rs_list:
    ldr w9, [x27, #PR_N]
    add x10, x27, #PR_LIST
    str x0, [x10, w9, uxtw #3]
    add w9, w9, #1
    str w9, [x27, #PR_N]
    ret
rs_listed:
    mov x10, x0
    ldr w11, [x27, #PR_N]
    add x12, x27, #PR_LIST
    mov w0, #0
1:  cmp w0, w11
    b.hs 2f
    ldr x13, [x12, w0, uxtw #3]
    cmp x13, x10
    b.eq 3f
    add w0, w0, #1
    b 1b
2:  mov w0, #-1
3:  ret
; rs_reorder(w0 collision, w1 added): the last w1 entries move in front of entry w0. Leaf
rs_reorder:
    sub sp, sp, #112
    ldr w2, [x27, #PR_N]
    add x3, x27, #PR_LIST
    sub w4, w2, w1              ; first of the new row
    mov x5, sp
    mov w6, w4
1:  cmp w6, w2
    b.hs 2f
    ldr x7, [x3, w6, uxtw #3]
    str x7, [x5], #8
    add w6, w6, #1
    b 1b
2:  mov w6, w0
3:  cmp w6, w4
    b.hs 4f
    ldr x7, [x3, w6, uxtw #3]
    str x7, [x5], #8
    add w6, w6, #1
    b 3b
4:  mov x5, sp
    mov w6, w0
5:  cmp w6, w2
    b.hs 6f
    ldr x7, [x5], #8
    str x7, [x3, w6, uxtw #3]
    add w6, w6, #1
    b 5b
6:  add sp, sp, #112
    ret
; rs_branch(x0 P of a sticky block; x27 PR) -> 0 too much: addBranchingBlocks: what sticks to its sides
rs_branch:
    PRO
    mov x19, x0
    GET x19
    mov w20, w0
    mov w21, #0
1:  ldr w9, [x27, #PR_PUSH]
    eor w9, w9, w21
    cmp w9, #1
    b.ls 2f                     ; along the way it goes
    NB x22, x19, w21
    GET x22
    mov w1, w20
    bl rs_stick
    cbz w0, 2f
    mov x0, x22
    mov w1, w21
    bl rs_line
    cbz w0, Lret0
2:  add w21, w21, #1
    cmp w21, #6
    b.ne 1b
    b Lret1

; ---------------------------------------------------------------- PistonBaseBlock
; rs_psig(x0 P, w1 facing) -> 1 when it has power: at any side but its front, or like from the block above it
rs_psig:
    PRO
    ARGS
    mov w21, #0
1:  cmp w21, w20
    b.eq 2f
    NB x0, x19, w21
    mov w1, w21
    bl _bx_sig
    cbnz w0, Lret1
2:  add w21, w21, #1
    cmp w21, #6
    b.ne 1b
    mov x0, x19
    mov w1, #DD
    bl _bx_sig
    cbnz w0, Lret1
    NBI x19, x19, DU
    mov w21, #DU
3:  NB x0, x19, w21
    mov w1, w21
    bl _bx_sig
    cbnz w0, Lret1
    add w21, w21, #1
    cmp w21, #6
    b.ne 3b
    b Lret0
; rs_pcheck(x0 P, w1 piston): checkIfExtend
rs_pcheck:
    PRO PR_SIZE
    ARGS
    GP w20, facing
    mov w21, w0
    mov x0, x19
    mov w1, w21
    bl rs_psig
    mov w22, w0
    GP w20, extended
    cmp w0, w22
    b.eq Lret
    cbz w22, 1f
    mov x0, x19
    mov w1, w21
    mov w2, #1
    mov x3, sp
    bl rs_resolve
    cbz w0, Lret
    mov w2, #0
    b 3f
1:  mov w23, #1                 ; 1 pull back, 2 drop what is still on its way out
    mov x0, x19
    mov w1, w21
    mov w2, #2
    bl rs_step
    mov x24, x0
    GET x24
    mov w25, w0
    BNEB w25, moving_piston, 2f
    GP w25, facing
    cmp w0, w21
    b.ne 2f
    mov x0, x24
    bl rs_mpfind
    cbz x0, 2f
    ldr w9, [x0, #MP_EXT]
    cbz w9, 2f
    mov w23, #2
    ldr s0, [x0, #MP_PROGO]
    fmov s1, #0.5
    fcmp s0, s1
    b.mi 2f
    ldr x9, [x28, #BX_LVL]
    ldr x9, [x9, #LVL_TIME]
    ldr x10, [x0, #MP_LAST]
    cmp x9, x10
    b.eq 2f
    GOT x9, _lvl_handling_tick
    ldr w9, [x9]
    cmp w9, #0
    cinc w23, w9, eq            ; not within the tick: 1
    mov w9, #2
    csel w23, w23, w9, eq
2:  mov w2, w23
3:  mov x0, x19
    mov w1, w20
    mov w3, w21
    bl _bx_bevent
    b Lret
ONF nb_piston, NEIGHBOR, PistonBase
1:  mov x0, x19
    mov w1, w20
    bl rs_pcheck
    b Lret
ONF sp_piston, SETPLACED, PistonBase
    b 1b
ONF op_piston, ONPLACE, PistonBase
    IFSAME Lret
    mov x0, x19
    bl rs_mpfind
    cbz x0, 1b
    b Lret
; _bx_headfits(w0 head, w1 base) -> PistonHeadBlock.isFittingBase
FN _bx_headfits
    PRO
    mov w20, w0
    mov w21, w1
    GP w20, type
    NBLK w9, piston
    NBLK w10, sticky_piston
    cmp w0, #PISTON_STICKY
    csel w9, w10, w9, eq
    BLKOF w10, w21
    cmp w9, w10
    b.ne Lret0
    GP w21, extended
    cmp w0, #1
    b.ne Lret0
    GP w21, facing
    mov w22, w0
    GP w20, facing
    cmp w0, w22
    cset w0, eq
    b Lret
; level/pistons.rs piston_head_can_survive: on its own base or a moving piston that faces the same way
ONF sv_head, SURVIVE, PistonHead
    GP w20, facing
    mov w23, w0
    eor w0, w0, #1
    NB x22, x19, w0
    GET x22
    mov w22, w0
    mov w1, w0
    mov w0, w20
    bl _bx_headfits
    cbnz w0, Lret1
    BNEB w22, moving_piston, Lret0
    GP w22, facing
    cmp w0, w23
    cset w0, eq
    b Lret
ONF nb_head, NEIGHBOR, PistonHead
    CANS 1f
    b Lret
1:  GP w20, facing
    eor w0, w0, #1
    NB x0, x19, w0
    mov w1, w21
    bl _bx_nchanged
    b Lret
ONF rm_head, REMOVED, PistonHead
    GP w20, facing
    eor w0, w0, #1
    NB x22, x19, w0
    GET x22
    mov w1, w0
    mov w0, w20
    bl _bx_headfits
    cbz w0, Lret
    mov x0, x22
    mov w1, #1
    bl _bx_destroy
    b Lret
; rs_mpstate(w0 facing, w1 sticky) -> w0 moving_piston. rs_headstate: piston_head
rs_headstate:
    PRO
    DEFN w20, piston_head
    b 1f
rs_mpstate:
    PRO
    DEFN w20, moving_piston
1:  mov w21, w0
    mov w22, w1
    SP w20, facing, w21
    SP w20, type, w22           ; PISTON_STICKY = 1
    b LretS

; rs_pmove(x0 P, w1 facing, w2 extending, w3 sticky) -> 1 moved: moveBlocks
.set PM_SHAPES, PR_SIZE         ; u32[12] states to push as they were
.set PM_UPD, PM_SHAPES+48       ; u32[12+PRDMAX] states taken away, in order
.set PM_AFTER, PM_UPD+4*(12+PRDMAX) ; P[12] left empty
.set PM_AST, PM_AFTER+96        ; u32[12] and what was there
.set PM_ORD, PM_AST+48          ; P[12] the same in a HashMap's order
.set PM_IDX, PM_ORD+96          ; u8[12]
.set PM_NAFTER, PM_IDX+12       ; u32
.set PM_SIZE, PM_NAFTER+16
rs_pmove:
    PRO (PM_SIZE+15)&~15
    ARGS
    mov x27, sp
    NB x23, x19, w20            ; where the arm is
    cbnz w21, 1f
    GET x23
    BNEB w0, piston_head, 1f
    ldr w1, [x28, #BX_AIRST]
    mov x0, x23
    mov w2, #276
    bl _bx_set
1:  mov x0, x19
    mov w1, w20
    mov w2, w21
    mov x3, x27
    bl rs_resolve
    cbz w0, Lret0
    ; what is there now; all of it will be empty but where something moves in
    mov w24, #0
2:  ldr w9, [x27, #PR_N]
    cmp w24, w9
    b.hs 3f
    add x9, x27, #PR_LIST
    ldr x25, [x9, w24, uxtw #3]
    GET x25
    add x9, x27, #PM_SHAPES
    str w0, [x9, w24, uxtw #2]
    add x9, x27, #PM_AFTER
    str x25, [x9, w24, uxtw #3]
    add x9, x27, #PM_AST
    str w0, [x9, w24, uxtw #2]
    add w24, w24, #1
    b 2b
3:  str w24, [x27, #PM_NAFTER]
    mov w26, #0                 ; states in PM_UPD
    ; break what breaks, last first
    ldr w24, [x27, #PR_ND]
4:  cbz w24, 5f
    sub w24, w24, #1
    add x9, x27, #PR_DEL
    ldr x25, [x9, w24, uxtw #3]
    GET x25
    add x9, x27, #PM_UPD
    str w0, [x9, w26, uxtw #2]
    add w26, w26, #1
    mov w1, w0
    mov x0, x25
    bl _bx_drop
    ldr w1, [x28, #BX_AIRST]
    mov x0, x25
    mov w2, #18
    bl _bx_set
    add x9, x27, #PM_UPD
    add x9, x9, w26, uxtw #2
    ldur w2, [x9, #-4]
    GEV x25, block_destroy, w2
    b 4b
    ; every block becomes a moving one a step on
5:  ldr w24, [x27, #PR_N]
6:  cbz w24, 7f
    sub w24, w24, #1
    add x9, x27, #PR_LIST
    ldr x25, [x9, w24, uxtw #3]
    GET x25
    add x9, x27, #PM_UPD
    str w0, [x9, w26, uxtw #2]
    add w26, w26, #1
    ldr w9, [x27, #PR_PUSH]
    NB x25, x25, w9
    mov x0, x25
    bl rs_unafter
    mov w0, w20
    mov w1, #PISTON_NORMAL
    bl rs_mpstate
    mov w1, w0
    mov x0, x25
    mov w2, #324
    bl _bx_set
    mov x0, x25
    add x9, x27, #PM_SHAPES
    ldr w1, [x9, w24, uxtw #2]
    mov w2, w20
    mov w3, w21
    mov w4, #0
    bl rs_mpadd
    b 6b
    ; the arm goes out
7:  cbz w21, 8f
    mov x0, x23
    bl rs_unafter
    mov w0, w20
    mov w1, w22
    bl rs_mpstate
    mov w1, w0
    mov x0, x23
    mov w2, #324
    bl _bx_set
    mov w0, w20
    mov w1, w22
    bl rs_headstate
    mov w1, w0
    mov x0, x23
    mov w2, w20
    mov w3, #1
    mov w4, #1
    bl rs_mpadd
    ; empty what is left behind, in the order of a HashMap of positions
8:  ldr w1, [x27, #PM_NAFTER]
    cbz w1, 11f
    add x0, x27, #PM_AFTER
    add x2, x27, #PM_ORD
    add x3, x27, #PM_IDX
    bl rs_order
    mov w24, #0
9:  add x9, x27, #PM_ORD
    ldr x0, [x9, w24, uxtw #3]
    ldr w1, [x28, #BX_AIRST]
    mov w2, #82
    bl _bx_set
    add w24, w24, #1
    ldr w9, [x27, #PM_NAFTER]
    cmp w24, w9
    b.lo 9b
    mov w24, #0
10: add x9, x27, #PM_ORD
    ldr x25, [x9, w24, uxtw #3]
    add x9, x27, #PM_IDX
    ldrb w9, [x9, w24, uxtw]
    add x10, x27, #PM_AST
    ldr w1, [x10, w9, uxtw #2]
    mov x0, x25
    bl rs_wireind
    mov x0, x25
    ldr w1, [x28, #BX_AIRST]
    mov w2, #2
    mov w3, #512
    bl _bx_nshapes
    add w24, w24, #1
    ldr w9, [x27, #PM_NAFTER]
    cmp w24, w9
    b.lo 10b
    ; and tell the neighbours
11: mov w26, #0
    ldr w24, [x27, #PR_ND]
12: cbz w24, 13f
    sub w24, w24, #1
    add x9, x27, #PR_DEL
    ldr x25, [x9, w24, uxtw #3]
    add x9, x27, #PM_UPD
    ldr w22, [x9, w26, uxtw #2]
    add w26, w26, #1
    mov x0, x25
    mov w1, w22
    mov w2, #0
    bl _bx_removed
    mov x0, x25
    mov w1, w22
    bl rs_wireind
    mov x0, x25
    BLKOF w1, w22
    bl _bx_upd
    b 12b
13: ldr w24, [x27, #PR_N]
14: cbz w24, 15f
    sub w24, w24, #1
    add x9, x27, #PR_LIST
    ldr x0, [x9, w24, uxtw #3]
    add x9, x27, #PM_UPD
    ldr w1, [x9, w26, uxtw #2]
    add w26, w26, #1
    BLKOF w1, w1
    bl _bx_upd
    b 14b
15: cbz w21, Lret1
    mov x0, x23
    NBLK w1, piston_head
    bl _bx_upd
    b Lret1
; rs_wireind(x0 P, w1 state): updateIndirectNeighbourShapes with flags 2
rs_wireind:
    BNEB w1, redstone_wire, 1f
    mov w2, #2
    mov w3, #512
    b _bx_wire_indirect
1:  ret
; rs_unafter(x0 P; x27 PM): something moves in there: take it off the list. Leaf
rs_unafter:
    ldr w9, [x27, #PM_NAFTER]
    add x10, x27, #PM_AFTER
    add x11, x27, #PM_AST
    mov w12, #0
1:  cmp w12, w9
    b.hs 4f
    ldr x13, [x10, w12, uxtw #3]
    cmp x13, x0
    b.eq 2f
    add w12, w12, #1
    b 1b
2:  sub w9, w9, #1
    str w9, [x27, #PM_NAFTER]
3:  cmp w12, w9
    b.hs 4f
    add w13, w12, #1
    ldr x14, [x10, w13, uxtw #3]
    str x14, [x10, w12, uxtw #3]
    ldr w14, [x11, w13, uxtw #2]
    str w14, [x11, w12, uxtw #2]
    mov w12, w13
    b 3b
4:  ret

; a piston's block event: 0 out, 1 back, 2 back and drop (triggerEvent)
ONF ev_piston, EVENT, PistonBase
    GP w20, facing
    mov w23, w0
    BLKOF w9, w20
    NBLK w10, sticky_piston
    cmp w9, w10
    cset w24, eq
    mov w25, w20
    SP w25, extended, #1
    ADR x9, _bx_client          ; the server has looked at the power
    ldr w9, [x9]
    cbz w9, 13f
    b 2f
13: mov x0, x19
    mov w1, w23
    bl rs_psig
    cbz w0, 1f
    cmp w21, #1
    b.eq 0f
    cmp w21, #2
    b.ne 2f
0:  mov x0, x19                 ; power came back
    mov w1, w25
    mov w2, #2
    bl _bx_set
    b Lret0
1:  cbz w21, Lret0
2:  cbnz w21, 3f
    mov x0, x19
    mov w1, w23
    mov w2, #1
    mov w3, w24
    bl rs_pmove
    cbz w0, Lret0
    mov x0, x19
    mov w1, w25
    mov w2, #67
    bl _bx_set
    LF s1, 0.25
    mov w1, #SND_block_piston_extend
    b 8f
3:  cmp w21, #2
    b.hi Lret1
    NB x26, x19, w23            ; where the arm is
    mov x0, x26
    bl rs_mpfinal
    mov w0, w23
    mov w1, w24
    bl rs_mpstate
    mov w27, w0
    mov x0, x19
    mov w1, w27
    mov w2, #276
    bl _bx_set
    BLKOF w9, w20
    DEFB w20, w9
    and w9, w22, #7
    mov w10, #5
    cmp w9, #5
    csel w9, w9, w10, lo
    SP w20, facing, w9
    mov x0, x19
    mov w1, w20
    mov w2, w23
    mov w3, #0
    mov w4, #1
    bl rs_mpadd
    NBLK w1, moving_piston
    mov x0, x19
    bl _bx_upd
    mov x0, x19
    mov w1, w27
    mov w2, #2
    mov w3, #512
    bl _bx_nshapes
    cbz w24, 6f
    ; a sticky one takes along what is in front of the arm
    mov x0, x19
    mov w1, w23
    mov w2, #2
    bl rs_step
    mov x25, x0
    GET x25
    mov w20, w0
    BNEB w20, moving_piston, 4f
    mov x0, x25
    bl rs_mpfind
    cbz x0, 4f
    ldp w9, w10, [x0, #MP_DIR]
    cmp w9, w23
    ccmp w10, #0, #4, eq
    b.eq 4f
    mov x0, x25
    bl rs_mpfinal
    b 7f
4:  cmp w21, #1
    b.ne 6f
    BSF w20, SF_AIR, 6f
    mov x0, x25
    mov w1, w20
    eor w2, w23, #1
    mov w3, #0
    mov w4, w23
    bl rs_pushable
    cbz w0, 6f
    REACT w9, w20
    cbz w9, 5f
    BEQB w20, piston, 5f
    BNEB w20, sticky_piston, 6f
5:  mov x0, x19
    mov w1, w23
    mov w2, #0
    mov w3, w24
    bl rs_pmove
    b 7f
6:  mov x0, x26
    mov w1, #0
    bl _bx_remove
7:  LF s1, 0.15
    mov w1, #SND_block_piston_contract
8:  mov w20, w1
    str s1, [x29, #88]
    bl _bx_randf
    ldr s1, [x29, #88]
    fmul s0, s0, s1
    LF s1, 0.6
    fadd s1, s0, s1
    fmov s0, #0.5
    mov x0, x19
    mov w1, w20
    bl _bx_sndv
    mov x0, x19
    cmp w21, #0
    cset w1, eq
    bl rs_active
    b Lret1
