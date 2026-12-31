; Path types of blocks and vanilla's A* over them: walking, swimming, flying and amphibious nodes.
; Ported from crates/horizon-client/src/mobs/path.rs and path_heap.rs. Interface: docs/PARITY-ai.md.
; One thread only: a search uses fixed memory in this file. It never allocates and always ends.
.set AI_DEFS_ONLY, 1
.include "macros.inc"
.include "parity.inc"
.include "../aicore.s"

; ---------------------------------------------------------------- what a block state means to a path
; PR: 8 bytes per state, built once by _path_init
.set PB_TYPE, 0         ; u8 PT_* of WalkNodeEvaluator.getPathTypeFromState
.set PB_FLAGS, 1        ; u8 PBF_*
.set PB_ADJ, 2          ; u8 PT_* it gives a node beside it, 0 = nothing
.set PB_MORE, 3         ; u8 PBM_*
.set PB_TOP, 4          ; f32 highest point of the collision shape, 0 without one
.set PBF_LAND, 1        ; isPathfindable(LAND), WATER, AIR as Java answered them
.set PBF_WATER, 2
.set PBF_AIRP, 4
.set PBF_FWATER, 8      ; holds water, lava
.set PBF_FLAVA, 16
.set PBF_AIR, 32
.set PBF_WBLOCK, 64     ; the block minecraft:water itself
.set PBM_BIG, 1         ; collision shape leaves its cell
.set PBM_COLL, 2        ; collides
.set PBM_FULL, 4        ; full cube
.set PBM_CAULDRON, 8    ; #minecraft:cauldrons
.set ST_PATHBITS, 46    ; u8 of ST that tools/pack/build.py fills: 16 LAND, 32 WATER, 64 AIR

; Node, 64 bytes
.set N_X, 0
.set N_Y, 4
.set N_Z, 8
.set N_HEAP, 12         ; i32 place in the heap, -1 = not in it
.set N_G, 16            ; f32
.set N_H, 20
.set N_F, 24
.set N_WALKED, 28
.set N_MALUS, 32
.set N_KIND, 36         ; u32 PT_*
.set N_CLOSED, 40       ; u32
.set N_FROM, 48         ; node*
.set N_SHIFT, 6
.set MAXNODES, 65536

; Cell: what a search already knows about a position, 32 bytes, found by hashing
.set C_POS, 0           ; i32[3]
.set C_GEN, 12          ; u32 search it belongs to
.set C_STATIC, 16       ; u8 path type of the cell, 0xFF = not asked yet
.set C_MOB, 17          ; u8 path type for the whole mob
.set C_NODE, 24         ; node* or 0
.set CELLBITS, 17
.set MAXCELLS, 98304
.set C_STRIDE, 37123    ; odd, so probing visits every cell

; Target, 32 bytes
.set T_POS, 0
.set T_BESTH, 12
.set T_BEST, 16
.set T_REACHED, 24
.set MAXTGT, 64

; pf: the search that runs
.set F_LEVEL, 0
.set F_RNG, 8
.set F_SC, 16           ; state cache: {u64 position, u16 state, u16, u32 search}[32768]
.set F_TAB, 24
.set F_NST, 32          ; u32 states
.set F_GEN, 36
.set F_MINY, 40
.set F_KIND, 44
.set F_FLAGS, 48        ; PQF_*
.set F_JUMP, 52         ; i32 floor(max(1, step))
.set F_WIDTH, 56
.set F_HEIGHT, 60
.set F_MAXFALL, 64
.set F_EW, 68           ; i32 blocks the mob is wide (and deep), high
.set F_EH, 72
.set F_RAIL, 76         ; i32 -1 = not asked, else stands on a rail
.set F_OVER, 80         ; out of nodes
.set F_NNODES, 84
.set F_NCELLS, 88
.set F_HEAPN, 92
.set F_POS, 96          ; f64[3]
.set F_LO, 120          ; f64[3] bounding box
.set F_HI, 144
.set F_JUMPH, 168       ; f64
.set F_BLK, 176         ; i32[3] block it stands in
.set F_AMPH, 188
.set F_HOME, 192        ; i32[3]
.set F_SEA, 204
.set F_MALUS, 208       ; f32[27]
.set F_NOUT, 316
.set F_OUT, 320         ; node*[32]
.set F_HOMED, 576       ; f64 squared distance of F_BLK to F_HOME
.set F_SCRATCH, 592     ; a cell for when the table is full
.set F_SIZE, 640
.zerofill __DATA,__bss,pf,F_SIZE,4
.zerofill __DATA,__bss,pf_states,32768*16,4
.zerofill __DATA,__bss,pf_cells,(1<<CELLBITS)*32,5
.zerofill __DATA,__bss,pf_nodes,(MAXNODES+1)*64,6
.zerofill __DATA,__bss,pf_heap,(MAXNODES+1)*8,3
.zerofill __DATA,__bss,pf_targets,MAXTGT*32,3
.zerofill __DATA,__bss,pt_secs,32,3             ; SEC_STATES, SEC_SHAPES, SEC_BOXES

.section __TEXT,__const
.p2align 2
; PathType.getMalus, by ordinal (crates/horizon-mod-vocab/src/entity/mobs.rs)
.globl _path_malus
_path_malus:
    .float -1, 0, 0, 0, 0, -1, 0, -1, -1, 8, 8, 0, -1, 8, 16, 8, -1, 0, -1, -1, 4, -1, 8, 0, 0, 0, 4
; Type of an open cell by the type below it: walk_path_type and fly_path_type of path.rs.
; 0xFF = look at the neighbours, 0xFE = fence rule of the flyers
pt_onwalk:
    .byte 0xFF, PT_OPEN, PT_OPEN, 0xFF, PT_ONTRAPDOOR, PT_ONPOWDERSNOW, 0xFF, 0xFF, PT_OPEN, PT_OPEN
    .byte 0xFF, 0xFF, 0xFF, 0xFF, PT_FIRE, 0xFF, PT_DAMAGE, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, PT_HONEY
    .byte 0xFF, PT_CAUTIOUS, 0xFF, 0xFF
pt_onfly:
    .byte PT_WALKABLE, PT_OPEN, PT_OPEN, PT_WALKABLE, PT_WALKABLE, PT_WALKABLE, PT_WALKABLE, 0xFE
    .byte PT_FIRE, PT_OPEN, PT_WALKABLE, PT_WALKABLE, PT_WALKABLE, PT_WALKABLE, PT_FIRE, PT_WALKABLE
    .byte PT_DAMAGE, PT_WALKABLE, PT_WALKABLE, PT_WALKABLE, PT_WALKABLE, PT_WALKABLE, PT_WALKABLE
    .byte PT_COCOA, PT_WALKABLE, PT_WALKABLE, PT_WALKABLE
; What a neighbour of a type gives a node (data.rs vanilla_adjacent)
pt_adj:
    .byte 0, 0, 0, 0, 0, 0, 0, 0, PT_NEARFIRE, PT_WATERBORDER, 0, 0, 0, 0, PT_NEARFIRE, 0, PT_NEARDAMAGE
    .byte 0, 0, 0, 0, 0, 0, 0, PT_CAUTIOUS, 0, 0
.p2align 2
; Flyers: dx, dy, dz and which earlier entries (bits) must be passable, in vanilla's order
pf_flydirs:
.macro FLY dx, dy, dz, need=0
    .byte \dx, \dy, \dz, 0
    .long \need
.endm
    FLY 0, 0, 1                                             ; 0 south
    FLY -1, 0, 0                                            ; 1 west
    FLY 1, 0, 0                                             ; 2 east
    FLY 0, 0, -1                                            ; 3 north
    FLY 0, 1, 0                                             ; 4 up
    FLY 0, -1, 0                                            ; 5 down
    FLY 0, 1, 1, (1<<0|1<<4)                                ; 6 south up
    FLY -1, 1, 0, (1<<1|1<<4)
    FLY 1, 1, 0, (1<<2|1<<4)
    FLY 0, 1, -1, (1<<3|1<<4)
    FLY 0, -1, 1, (1<<0|1<<5)                               ; 10 south down
    FLY -1, -1, 0, (1<<1|1<<5)
    FLY 1, -1, 0, (1<<2|1<<5)
    FLY 0, -1, -1, (1<<3|1<<5)
    FLY 1, 0, -1, (1<<3|1<<2)                               ; 14 north east
    FLY 1, 0, 1, (1<<0|1<<2)
    FLY -1, 0, -1, (1<<3|1<<1)
    FLY -1, 0, 1, (1<<0|1<<1)
    FLY 1, 1, -1, (1<<14|1<<3|1<<2|1<<4|1<<9|1<<8)          ; 18 north east up
    FLY 1, 1, 1, (1<<15|1<<0|1<<2|1<<4|1<<6|1<<8)
    FLY -1, 1, -1, (1<<16|1<<3|1<<1|1<<4|1<<9|1<<7)
    FLY -1, 1, 1, (1<<17|1<<0|1<<1|1<<4|1<<6|1<<7)
    FLY 1, -1, -1, (1<<14|1<<3|1<<2|1<<5|1<<13|1<<12)       ; 22 north east down
    FLY 1, -1, 1, (1<<15|1<<0|1<<2|1<<5|1<<10|1<<12)
    FLY -1, -1, -1, (1<<16|1<<3|1<<1|1<<5|1<<13|1<<11)
    FLY -1, -1, 1, (1<<17|1<<0|1<<1|1<<5|1<<10|1<<11)
; Swimmers: Direction.values(), then the four diagonals with the two sides they need
pf_swimdirs:
    FLY 0, -1, 0
    FLY 0, 1, 0
    FLY 0, 0, -1
    FLY 0, 0, 1
    FLY -1, 0, 0
    FLY 1, 0, 0
    FLY 1, 0, -1, (1<<2|1<<5)
    FLY 1, 0, 1, (1<<5|1<<3)
    FLY -1, 0, 1, (1<<3|1<<4)
    FLY -1, 0, -1, (1<<4|1<<2)
; Walkers: north, east, south, west, each followed clockwise by the next
pf_walkdirs: .byte 0, -1, 1, 0, 0, 1, -1, 0, 0, -1

; Blocks with a type of their own, asked before anything but air
pt_own:
.macro OWN name, type
    .asciz "minecraft:\name"
    .byte \type
.endm
    OWN lily_pad, PT_TRAPDOOR
    OWN big_dripleaf, PT_TRAPDOOR
    OWN powder_snow, PT_POWDERSNOW
    OWN cactus, PT_DAMAGE
    OWN sweet_berry_bush, PT_DAMAGE
    OWN honey_block, PT_HONEY
    OWN cocoa, PT_COCOA
    OWN wither_rose, PT_CAUTIOUS
    OWN pointed_dripstone, PT_CAUTIOUS
    OWN icicle, PT_CAUTIOUS
    OWN sulfur_spike, PT_CAUTIOUS
    .byte 0
.text

; ends(x0 string, x1 suffix) -> w0 1 when the string ends with it
ends:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    subs x2, x21, x0
    mov w0, #0
    b.lo 1f
    add x0, x19, x2
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w0, eq
1:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _path_init() -> 0, or -1 without a pack. Call after _pack_open, before any other function here.
; The order of the rules is WalkNodeEvaluator.getPathTypeFromState. isPathfindable is Java's own answer
; from the pack; the rules before and after it are read from block names, tags and classes.
; build/fixtures2/path_states.bin (docs/oracle/path.md) holds Horizon's type of all 37,840 states: all agree.
FN _path_init
    ENTER 64
    ADR x28, pf
    ADR x20, pt_secs
    mov w0, #SEC_STATES
    add x1, sp, #0
    bl _pack_sec
    cbz x0, 90f
    str x0, [x20]
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    str x0, [x20, #8]
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    str x0, [x20, #16]
    ldr x0, [sp]
    mov x1, #ST_SIZE
    udiv x19, x0, x1                    ; x19 = number of states
    str w19, [x28, #F_NST]
    ldr x0, [x28, #F_TAB]
    bl _free
    mov x0, x19
    mov x1, #8
    bl _calloc
    str x0, [x28, #F_TAB]
    cbz x0, 90f
    mov x27, x0
    ADR x0, pf_states
    str x0, [x28, #F_SC]
    ; tag indices at sp+16: trapdoors, fire, doors, fences, walls, fence_gates, cauldrons
.macro TAGIX name, at
    mov w0, #0
    CSTR x1, "minecraft:\name"
    bl _tag_find
    str w0, [sp, #\at]
.endm
    TAGIX trapdoors, 16
    TAGIX fire, 20
    TAGIX doors, 24
    TAGIX fences, 28
    TAGIX walls, 32
    TAGIX fence_gates, 36
    TAGIX cauldrons, 40
    mov w0, #SEC_BLOCKS
    add x1, sp, #8
    bl _pack_sec
    mov x20, x0                         ; x20 = BK
    ldr x21, [sp, #8]
    add x21, x21, x20                   ; end
    mov w22, #0                         ; block id
1:  cmp x20, x21
    b.hs 80f
    ldr w0, [x20, #BK_NAME]
    bl _pack_str
    mov x23, x0                         ; name
    ; w24 = a type of its own, w25 = bits: 1 burning, 2 berry bush, 4 campfire, 8 door, 16 rail, 32 leaves,
    ; 64 fence, 128 fence gate, 256 iron door, 512 water, 1024 cauldron
    mov w24, #0
    mov w25, #0
    ADR x26, pt_own
2:  ldrb w0, [x26]
    cbz w0, 3f
    mov x0, x26
    mov x1, x23
    bl _strcmp
    mov w19, w0
    mov x0, x26
    bl _strlen
    add x26, x26, x0
    ldrb w1, [x26, #1]
    add x26, x26, #2
    cbnz w19, 2b
    mov w24, w1
3:
.macro INTAG at, bit
    ldr w0, [sp, #\at]
    mov w1, w22
    bl _tag_has
    cmp w0, #0
    orr w1, w25, #\bit
    csel w25, w1, w25, ne
.endm
.macro NAMED name, bit
    mov x0, x23
    CSTR x1, "minecraft:\name"
    bl _strcmp
    cmp w0, #0
    orr w1, w25, #\bit
    csel w25, w1, w25, eq
.endm
.macro CLSEND name, bit
    ldr w0, [x20, #BK_CLASS]
    bl _pack_str
    CSTR x1, "\name"
    bl ends
    cmp w0, #0
    orr w1, w25, #\bit
    csel w25, w1, w25, ne
.endm
    ldr w0, [sp, #16]
    mov w1, w22
    bl _tag_has
    cmp w0, #0
    mov w1, #PT_TRAPDOOR
    csel w24, w1, w24, ne
    INTAG 20, 1
    NAMED lava, 1
    NAMED magma_block, 1
    NAMED lava_cauldron, 1
    NAMED sweet_berry_bush, 2
    NAMED campfire, 4
    NAMED soul_campfire, 4
    INTAG 24, 8
    CLSEND RailBlock, 16
    CLSEND LeavesBlock, 32
    INTAG 28, 64
    INTAG 32, 64
    INTAG 36, 128
    NAMED iron_door, 256
    NAMED water, 512
    INTAG 40, 1024
    ; every state of the block
    ldp w19, w26, [x20, #BK_FIRST]
4:  cbz w26, 7f
    sub w26, w26, #1
    mov w0, w19
    bl _st_rec
    mov x23, x0                         ; ST
    ldr w2, [x23, #ST_FLAGS]
    ldrb w3, [x23, #ST_PATHBITS]
    ubfx w3, w3, #4, #3                 ; PBF_LAND, WATER, AIRP
    ldrb w4, [x23, #ST_FLUID]
    orr w5, w3, #PBF_FWATER
    cmp w4, #1
    csel w3, w5, w3, eq
    orr w5, w3, #PBF_FLAVA
    cmp w4, #2
    csel w3, w5, w3, eq
    orr w5, w3, #PBF_AIR
    tst w2, #SF_AIR
    csel w3, w5, w3, ne
    orr w5, w3, #PBF_WBLOCK
    tst w25, #512
    csel w3, w5, w3, ne
    add x9, x27, w19, uxtw #3
    strb w3, [x9, #PB_FLAGS]
    ; w6 = burning
    ldrb w5, [x23, #ST_LIGHT]
    cmp w5, #0
    ubfx w6, w25, #2, #1
    csel w6, wzr, w6, eq
    and w7, w25, #1
    orr w6, w6, w7
    str w6, [sp, #48]
    ; the type
    mov w0, #PT_OPEN
    tbnz w3, #5, 6f                     ; air
    mov w0, w24
    cbnz w0, 6f
    mov w0, #PT_LAVA
    tbnz w3, #4, 6f
    mov w0, #PT_FIRE
    cbnz w6, 6f
    tbnz w25, #3, 5f
    mov w0, #PT_RAIL
    tbnz w25, #4, 6f
    mov w0, #PT_LEAVES
    tbnz w25, #5, 6f
    mov w0, #PT_FENCE
    tbnz w25, #6, 6f
    tbz w25, #7, 41f
    bl isopen
    cmp w0, #0
    mov w0, #PT_FENCE
    b.eq 6f
41: add x9, x27, w19, uxtw #3
    ldrb w3, [x9, #PB_FLAGS]
    mov w0, #PT_BLOCKED
    tbz w3, #0, 6f
    mov w0, #PT_WATER
    tbnz w3, #3, 6f
    mov w0, #PT_OPEN
    b 6f
5:  bl isopen
    cmp w0, #0
    mov w0, #PT_DOOROPEN
    b.ne 6f
    mov w0, #PT_DOORWOOD
    mov w1, #PT_DOORIRON
    tst w25, #256
    csel w0, w1, w0, ne
6:  add x9, x27, w19, uxtw #3
    strb w0, [x9, #PB_TYPE]
    ; what it does to its neighbours
    ADR x1, pt_adj
    ldrb w1, [x1, w0, uxtw]
    ldr w6, [sp, #48]
    mov w2, #PT_NEARFIRE
    cmp w6, #0
    csel w1, w2, w1, ne
    mov w2, #PT_NEARDAMAGE
    tst w25, #2
    csel w1, w2, w1, ne
    strb w1, [x9, #PB_ADJ]
    ; the collision shape
    ADR x10, pt_secs
    ldp x11, x12, [x10, #8]
    ldrh w0, [x23, #ST_COLL]
    add x11, x11, w0, uxtw #3
    ldp w0, w1, [x11]                   ; first box, count
    mov w2, #48
    umaddl x12, w0, w2, x12
    ldr w3, [x23, #ST_FLAGS]
    mov w4, #PBM_COLL
    cmp w1, #0
    csel w4, w4, wzr, ne
    orr w5, w4, #PBM_FULL
    tst w3, #SF_FULLCOLL
    csel w4, w5, w4, ne
    orr w5, w4, #PBM_CAULDRON
    tst w25, #1024
    csel w4, w5, w4, ne
    movi d0, #0                         ; top
    fmov d5, #1.0
    mov w6, w1
61: cbz w6, 62f
    sub w6, w6, #1
    ldp d1, d2, [x12]
    ldp d3, d4, [x12, #16]
    ldp d6, d7, [x12, #32]
    add x12, x12, #48
    sub w7, w1, #1                      ; the first box sets the top, even below 0
    cmp w6, w7
    fcsel d0, d6, d0, eq
    fmaxnm d0, d0, d6
    fminnm d1, d1, d2
    fminnm d1, d1, d3
    fmaxnm d4, d4, d6
    fmaxnm d4, d4, d7
    fcmp d1, #0.0
    orr w5, w4, #PBM_BIG
    csel w4, w5, w4, mi
    fcmp d4, d5
    csel w4, w5, w4, gt
    b 61b
62: strb w4, [x9, #PB_MORE]
    fcvt s0, d0
    str s0, [x9, #PB_TOP]
    add w19, w19, #1
    b 4b
7:  add x20, x20, #BK_SIZE
    add w22, w22, #1
    b 1b
80: mov w0, #0
    b 91f
90: mov w0, #-1
91: LEAVE
; state w19 has open=true?
isopen:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, w19
    CSTR x1, "open"
    bl _st_get_str
    cbz x0, 1f
    ldrb w0, [x0]
    cmp w0, #'t'
    cset w0, eq
1:  ldp x29, x30, [sp], #16
    ret

; _path_rec(w0 state) -> its 8-byte PB record; an unknown state gives air's
FN _path_rec
    ADR x9, pf
    ldr x10, [x9, #F_TAB]
    ldr w11, [x9, #F_NST]
    cmp w0, w11
    csel w0, w0, wzr, lo
    add x0, x10, w0, uxtw #3
    ret

; _path_state(w0 state) -> PT_*: getPathTypeFromState
FN _path_state
    ADR x9, pf
    ldr x10, [x9, #F_TAB]
    ldr w11, [x9, #F_NST]
    cmp w0, w11
    csel w0, w0, wzr, lo
    add x10, x10, w0, uxtw #3
    ldrb w0, [x10, #PB_TYPE]
    ret

; _path_land(w0 state) -> 1 if isPathfindable(LAND)
FN _path_land
    ADR x9, pf
    ldr x10, [x9, #F_TAB]
    ldr w11, [x9, #F_NST]
    cmp w0, w11
    csel w0, w0, wzr, lo
    add x10, x10, w0, uxtw #3
    ldrb w0, [x10, #PB_FLAGS]
    and w0, w0, #PBF_LAND
    ret

; pf_open(x0 LVL*): a new question to this level. Sets x28 = pf and forgets everything remembered.
pf_open:
    ADR x28, pf
    str x0, [x28, #F_LEVEL]
    ldr w1, [x0, #LVL_MINY]
    str w1, [x28, #F_MINY]
    stp wzr, wzr, [x28, #F_NNODES]      ; and F_NCELLS
    mov w1, #-1
    str w1, [x28, #F_RAIL]
    str wzr, [x28, #F_OVER]
    str wzr, [x28, #F_HEAPN]
    ldr w1, [x28, #F_GEN]
    adds w1, w1, #1
    str w1, [x28, #F_GEN]
    b.eq 1f
    ret
1:  ; after 2^32 questions the marks start again
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, pf_states
    mov x1, #(32768*16)
    bl _bzero
    ADR x0, pf_cells
    mov x1, #((1<<CELLBITS)*32)
    bl _bzero
    mov w1, #1
    str w1, [x28, #F_GEN]
    ldp x29, x30, [sp], #16
    ret

; Everything below named pf_* expects x28 = pf and keeps it.

; pf_st(w0 x, w1 y, w2 z) -> x0 PB record of the block there
pf_st:
    add w9, w1, #2048
    mov w12, #(1<<25)
    add w10, w0, w12
    add w11, w2, w12
    lsr w12, w9, #12
    orr w12, w12, w10, lsr #26
    orr w12, w12, w11, lsr #26
    cbnz w12, 2f                        ; too far for the packed position
    mov w9, w9
    orr x9, x9, x10, lsl #12
    orr x9, x9, x11, lsl #38
    and w10, w0, #31
    bfi w10, w2, #5, #5
    bfi w10, w1, #10, #5
    ldr x11, [x28, #F_SC]
    add x11, x11, w10, uxtw #4
    ldp x12, x13, [x11]
    ldr w14, [x28, #F_GEN]
    cmp x12, x9
    lsr x15, x13, #32
    ccmp w15, w14, #0, eq
    b.ne 1f
    ldr x12, [x28, #F_TAB]
    and x13, x13, #0xffff
    add x0, x12, x13, lsl #3
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x9, x11, [sp, #16]
    bl pf_get
    ldp x9, x11, [sp, #16]
    ldr w14, [x28, #F_GEN]
    stp x9, x0, [x11]
    str w14, [x11, #12]
    ldr x12, [x28, #F_TAB]
    add x0, x12, x0, lsl #3
    ldp x29, x30, [sp], #32
    ret
2:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl pf_get
    ldr x12, [x28, #F_TAB]
    add x0, x12, x0, lsl #3
    ldp x29, x30, [sp], #16
    ret
; the state from the level, bounded
pf_get:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w3, w2
    mov w2, w1
    mov w1, w0
    ldr x0, [x28, #F_LEVEL]
    bl _lvl_get
    ldr w1, [x28, #F_NST]
    cmp w0, w1
    csel w0, w0, wzr, lo
    ldp x29, x30, [sp], #16
    ret

; pf_cell(w0 x, w1 y, w2 z) -> x0 cell, made when new. Leaf, keeps w1-w8.
; When the table is full it returns F_SCRATCH, empty: the caller then only works twice.
pf_cell:
    and w9, w0, #31
    bfi w9, w2, #5, #5
    bfi w9, w1, #10, #5
    asr w10, w0, #5
    add w10, w10, w2, asr #5
    add w10, w10, w2, asr #5
    add w10, w10, w1, asr #5
    bfi w9, w10, #15, #2
    ADR x10, pf_cells
    ldr w11, [x28, #F_GEN]
    MOV32 w15, C_STRIDE
1:  add x12, x10, x9, lsl #5
    ldp w13, w14, [x12, #C_POS+8]       ; z, gen
    cmp w14, w11
    b.ne 2f
    cmp w13, w2
    ldp w13, w14, [x12]
    ccmp w13, w0, #0, eq
    ccmp w14, w1, #0, eq
    b.eq 4f
    add w9, w9, w15
    and w9, w9, #((1<<CELLBITS)-1)
    b 1b
2:  ldr w13, [x28, #F_NCELLS]
    MOV32 w14, MAXCELLS
    cmp w13, w14
    b.hs 3f
    add w13, w13, #1
    str w13, [x28, #F_NCELLS]
    stp w0, w1, [x12]
    stp w2, w11, [x12, #8]
    b 5f
3:  add x12, x28, #F_SCRATCH
5:  mov w13, #0xFFFF
    str w13, [x12, #C_STATIC]
    str xzr, [x12, #C_NODE]
4:  mov x0, x12
    ret

; ---------------------------------------------------------------- path types

; pf_near(w0 x, w1 y, w2 z, w3 t) -> w0: checkNeighbourBlocks. The first of the 26 minus 2 cells around
; it that means something decides; otherwise t.
pf_near:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    str x25, [sp, #64]
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, #-1
1:  mov w24, #-1
2:  mov w25, #-1
3:  orr w0, w23, w25
    cbz w0, 4f
    add w0, w19, w23
    add w1, w20, w24
    add w2, w21, w25
    bl pf_st
    ldrb w0, [x0, #PB_ADJ]
    cbnz w0, 5f
4:  add w25, w25, #1
    cmp w25, #1
    b.le 3b
    add w24, w24, #1
    cmp w24, #1
    b.le 2b
    add w23, w23, #1
    cmp w23, #1
    b.le 1b
    mov w0, w22
5:  ldr x25, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; pf_walktype(w0 x, w1 y, w2 z) -> w0: WalkNodeEvaluator.getPathTypeStatic
pf_walktype:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl pf_st
    ldrb w0, [x0, #PB_TYPE]
    cmp w0, #PT_OPEN
    b.ne 1f
    ldr w1, [x28, #F_MINY]
    cmp w20, w1
    b.le 1f
    mov w0, w19
    sub w1, w20, #1
    mov w2, w21
    bl pf_st
    ldrb w0, [x0, #PB_TYPE]
    ADR x1, pt_onwalk
    ldrb w0, [x1, w0, uxtw]
    cmp w0, #0xFF
    b.ne 1f
    mov w0, w19
    mov w1, w20
    mov w2, w21
    mov w3, #PT_WALKABLE
    bl pf_near
1:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; pf_flytype(w0 x, w1 y, w2 z) -> w0: FlyNodeEvaluator.getPathType
pf_flytype:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl pf_st
    ldrb w0, [x0, #PB_TYPE]
    cmp w0, #PT_OPEN
    b.ne 2f
    ldr w1, [x28, #F_MINY]
    cmp w20, w1
    b.le 2f
    mov w0, w19
    sub w1, w20, #1
    mov w2, w21
    bl pf_st
    ldrb w0, [x0, #PB_TYPE]
    ADR x1, pt_onfly
    ldrb w0, [x1, w0, uxtw]
    cmp w0, #0xFE
    b.ne 2f
    ; over a fence, unless it is the very block the mob is in
    ldp w1, w2, [x28, #F_BLK]
    ldr w3, [x28, #F_BLK+8]
    sub w4, w20, #1
    cmp w1, w19
    ccmp w2, w4, #0, eq
    ccmp w3, w21, #0, eq
    mov w0, #PT_FENCE
    mov w1, #PT_OPEN
    csel w0, w1, w0, eq
2:  cmp w0, #PT_WALKABLE
    ccmp w0, #PT_OPEN, #4, ne
    b.ne 3f
    mov w3, w0
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl pf_near
3:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; pf_homedist(w0 x, w1 y, w2 z) -> d0 squared distance to F_HOME. Leaf.
pf_homedist:
    ldp w3, w4, [x28, #F_HOME]
    ldr w5, [x28, #F_HOME+8]
    scvtf d0, w3
    scvtf d1, w0
    fsub d0, d0, d1
    scvtf d2, w4
    scvtf d1, w1
    fsub d2, d2, d1
    scvtf d3, w5
    scvtf d1, w2
    fsub d3, d3, d1
    fmul d0, d0, d0
    fmul d2, d2, d2
    fmul d3, d3, d3
    fadd d0, d0, d2
    fadd d0, d0, d3
    ret

; pf_type(w0 x, w1 y, w2 z) -> w0: the evaluator's type of one cell, worked out once per search
pf_type:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str x23, [sp, #48]
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl pf_cell
    mov x22, x0
    ldrb w0, [x22, #C_STATIC]
    cmp w0, #0xFF
    b.ne 9f
    ldr w0, [x28, #F_FLAGS]
    tst w0, #PQF_HOME
    b.eq 1f
    ; Creaking.HomeNodeEvaluator: beyond 32 blocks from home only cells nearer to it than the mob
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl pf_homedist
    mov x0, #0x4090000000000000         ; 1024.0
    fmov d1, x0
    fcmp d0, d1
    b.le 1f
    ldr d1, [x28, #F_HOMED]
    fcmp d0, d1
    b.lt 1f
    mov w0, #PT_BLOCKED
    b 8f
1:  mov w0, w19
    mov w1, w20
    mov w2, w21
    ldr w3, [x28, #F_KIND]
    cmp w3, #NAV_FLY
    b.eq 5f
    cmp w3, #NAV_AMPHI
    b.ne 4f
    ; AmphibiousNodeEvaluator.getPathType: water beside a blocked cell is a border
    bl pf_st
    ldrb w0, [x0, #PB_TYPE]
    cmp w0, #PT_WATER
    mov w0, w19
    mov w1, w20
    mov w2, w21
    b.ne 4f
    mov w23, #0
2:  ADR x3, pf_swimdirs
    add x3, x3, w23, uxtw #3
    ldrsb w0, [x3]
    ldrsb w1, [x3, #1]
    ldrsb w2, [x3, #2]
    add w0, w0, w19
    add w1, w1, w20
    add w2, w2, w21
    bl pf_st
    ldrb w0, [x0, #PB_TYPE]
    cbz w0, 3f                          ; PT_BLOCKED
    add w23, w23, #1
    cmp w23, #6
    b.lo 2b
    mov w0, #PT_WATER
    b 8f
3:  mov w0, #PT_WATERBORDER
    b 8f
4:  bl pf_walktype
    b 8f
5:  bl pf_flytype
8:  strb w0, [x22, #C_STATIC]
9:  ldr x23, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; _path_resolve(w0 mask of types in the mob's box, w1 type of its corner cell, w2 blocks wide,
;   x3 const f32 costs[PT_COUNT]) -> w0: getPathTypeOfMob's choice. Leaf.
FN _path_resolve
    fmov s0, w0
    cnt v0.8b, v0.8b
    addv b0, v0.8b
    fmov w4, s0
    cmp w4, #1
    b.ne 1f
    rbit w0, w0
    clz w0, w0
    ret
1:  tbnz w0, #PT_FENCE, 7f
    tbnz w0, #PT_NORAIL, 8f
    mov w5, #PT_BLOCKED                 ; highest
    ldr s1, [x3]
2:  cbz w0, 3f
    rbit w6, w0
    clz w6, w6
    sub w7, w0, #1
    and w0, w0, w7
    ldr s2, [x3, w6, uxtw #2]
    fcmp s2, #0.0
    b.mi 6f
    fcmp s2, s1
    b.lt 2b
    fmov s1, s2
    mov w5, w6
    b 2b
3:  cmp w2, #1
    b.le 4f
    mov w0, w5
    ldr s2, [x3, w1, uxtw #2]
    fcmp s2, s1
    b.pl 9f
    ldr s2, [x3, #(PT_BIGDANGER*4)]
    fcmp s2, s1
    b.pl 9f
    mov w0, #PT_BIGDANGER
    ret
4:  mov w0, w5
    cmp w1, #PT_OPEN
    b.ne 9f
    fcmp s1, #0.0
    b.ne 9f
    mov w0, #PT_OPEN
    ret
6:  mov w0, w6
9:  ret
7:  mov w0, #PT_FENCE
    ret
8:  mov w0, #PT_NORAIL
    ret

; pf_mob(w0 x, w1 y, w2 z) -> w0: the type of a node for the whole mob, worked out once per search
pf_mob:
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    str x27, [sp, #80]
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl pf_cell
    mov x22, x0
    ldrb w0, [x22, #C_MOB]
    cmp w0, #0xFF
    b.ne 99f
    mov w23, #0                         ; dx, dy, dz
    mov w24, #0
    mov w25, #0
    ldr w0, [x28, #F_KIND]
    cmp w0, #NAV_WATER
    b.eq 50f
    mov w26, #0                         ; mask
    mov w27, #PT_COUNT                  ; type of the corner
1:  add w0, w19, w23
    add w1, w20, w24
    add w2, w21, w25
    bl pf_type
    cmp w27, #PT_COUNT
    csel w27, w0, w27, eq
    ldr w1, [x28, #F_FLAGS]
    cmp w0, #PT_DOORWOOD
    b.eq 2f
    cmp w0, #PT_DOOROPEN
    b.eq 3f
    cmp w0, #PT_RAIL
    b.eq 4f
    b 5f
2:  mvn w2, w1
    tst w2, #(PQF_OPENDOORS|PQF_PASSDOORS)
    mov w2, #PT_WALKDOOR
    csel w0, w2, w0, eq
    b 5f
3:  tst w1, #PQF_PASSDOORS
    csel w0, w0, wzr, ne                ; PT_BLOCKED
    b 5f
4:  bl pf_onrail
    cmp w0, #0
    mov w0, #PT_RAIL
    mov w1, #PT_NORAIL
    csel w0, w1, w0, eq
5:  mov w1, #1
    lsl w1, w1, w0
    orr w26, w26, w1
    ldp w0, w1, [x28, #F_EW]
    add w25, w25, #1
    cmp w25, w0
    b.lt 1b
    mov w25, #0
    add w24, w24, #1
    cmp w24, w1
    b.lt 1b
    mov w24, #0
    add w23, w23, #1
    cmp w23, w0
    b.lt 1b
    mov w1, w27
    mov w2, w0
    mov w0, w26
    add x3, x28, #F_MALUS
    bl _path_resolve
    b 98f
    ; SwimNodeEvaluator.getPathTypeOfMob
50: add w0, w19, w23
    add w1, w20, w24
    add w2, w21, w25
    bl pf_st
    ldrb w1, [x0, #PB_FLAGS]
    tbz w1, #3, 60f
    ldp w0, w1, [x28, #F_EW]
    add w25, w25, #1
    cmp w25, w0
    b.lt 50b
    mov w25, #0
    add w24, w24, #1
    cmp w24, w1
    b.lt 50b
    mov w24, #0
    add w23, w23, #1
    cmp w23, w0
    b.lt 50b
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl pf_st
    ldrb w1, [x0, #PB_FLAGS]
    mov w0, #PT_WATER
    tst w1, #PBF_WATER
    csel w0, w0, wzr, ne
    b 98f
60: ; not water: a breach is air right over something passable for swimmers
    mov w0, #PT_BLOCKED
    tbnz w1, #4, 98f
    tbz w1, #5, 98f
    add w0, w19, w23
    add w1, w20, w24
    sub w1, w1, #1
    add w2, w21, w25
    bl pf_st
    ldrb w1, [x0, #PB_FLAGS]
    mov w0, #PT_BREACH
    tst w1, #PBF_WATER
    csel w0, w0, wzr, ne
98: strb w0, [x22, #C_MOB]
99: ldr x27, [sp, #80]
    ldp x25, x26, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #112
    ret

; pf_onrail() -> w0: the mob stands in or on a rail
pf_onrail:
    ldr w0, [x28, #F_RAIL]
    tbnz w0, #31, 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp w0, w1, [x28, #F_BLK]
    ldr w2, [x28, #F_BLK+8]
    bl pf_type
    cmp w0, #PT_RAIL
    b.eq 2f
    ldp w0, w1, [x28, #F_BLK]
    ldr w2, [x28, #F_BLK+8]
    sub w1, w1, #1
    bl pf_type
    cmp w0, #PT_RAIL
2:  cset w0, eq
    str w0, [x28, #F_RAIL]
    ldp x29, x30, [sp], #16
    ret

; cost of type w in s. \t is a scratch x register
.macro COST s, w, t
    add \t, x28, #F_MALUS
    ldr \s, [\t, \w, uxtw #2]
.endm

; ---------------------------------------------------------------- nodes

; pf_node(w0 x, w1 y, w2 z) -> x0 node, made when new. Out of nodes: a spare one, and F_OVER ends the search.
pf_node:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w3, w0
    bl pf_cell
    ldr x4, [x0, #C_NODE]
    cbnz x4, 2f
    ADR x4, pf_nodes
    ldr w5, [x28, #F_NNODES]
    add x6, x28, #F_SCRATCH
    cmp x0, x6
    b.eq 3f
    cmp w5, #(MAXNODES>>12), lsl #12
    b.hs 3f
    add w6, w5, #1
    str w6, [x28, #F_NNODES]
    add x4, x4, x5, lsl #N_SHIFT
    str x4, [x0, #C_NODE]
1:  stp w3, w1, [x4]
    mov w5, #-1
    stp w2, w5, [x4, #N_Z]
    stp xzr, xzr, [x4, #N_G]
    stp xzr, xzr, [x4, #N_MALUS]        ; kind Blocked
    str xzr, [x4, #N_FROM]
2:  mov x0, x4
    ldp x29, x30, [sp], #16
    ret
3:  mov w5, #1
    str w5, [x28, #F_OVER]
    mov w5, #MAXNODES
    add x4, x4, x5, lsl #N_SHIFT
    b 1b

; pf_nodemax(w0 x, w1 y, w2 z, w3 type, s0 cost) -> x0: its node, with the type and the higher cost
pf_nodemax:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w3, [sp, #16]
    str s0, [sp, #20]
    bl pf_node
    ldr w3, [sp, #16]
    ldr s0, [sp, #20]
    str w3, [x0, #N_KIND]
    ldr s1, [x0, #N_MALUS]
    fmaxnm s0, s0, s1
    str s0, [x0, #N_MALUS]
    ldp x29, x30, [sp], #32
    ret

; pf_nodeno(w0 x, w1 y, w2 z) -> x0: its node, blocked
pf_nodeno:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl pf_node
    fmov s0, #-1.0
    str s0, [x0, #N_MALUS]
    str wzr, [x0, #N_KIND]
    ldp x29, x30, [sp], #16
    ret

; pf_nodestart(w0 x, w1 y, w2 z) -> x0: a start node with its type and cost
pf_nodestart:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl pf_mob
    mov w3, w0
    mov w0, w19
    mov w1, w20
    mov w2, w21
    mov w19, w3
    bl pf_node
    str w19, [x0, #N_KIND]
    COST s0, w19, x1
    str s0, [x0, #N_MALUS]
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; pf_floor(w0 x, w1 y, w2 z) -> d0: getFloorLevel
pf_floor:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov w19, w0
    mov w20, w1
    mov w21, w2
    ldr w3, [x28, #F_AMPH]
    ldr w4, [x28, #F_FLAGS]
    and w4, w4, #PQF_FLOAT
    orr w3, w3, w4
    cbz w3, 1f
    bl pf_st
    ldrb w0, [x0, #PB_FLAGS]
    tbz w0, #3, 1f
    scvtf d0, w20
    fmov d1, #0.5
    fadd d0, d0, d1
    b 2f
1:  mov w0, w19
    sub w1, w20, #1
    mov w2, w21
    bl pf_st
    ldr s1, [x0, #PB_TOP]
    fcvt d1, s1
    sub w1, w20, #1
    scvtf d0, w1
    fadd d0, d0, d1
2:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- collisions

; pf_hits(x0 const f64 box[6]) -> w0 1 when a block's collision shape overlaps the box.
; crates/horizon-world/src/block_collision_scan.rs. Shapes that only just touch: an overlap has to be
; more than 1e-7 on every axis. A moving piston does not count.
pf_hits:
    ENTER
    ldp d8, d9, [x0]
    ldp d10, d11, [x0, #16]
    ldp d12, d13, [x0, #32]
    MOV64 x1, 0x3E7AD7F29ABCAF48        ; 1e-7
    fmov d14, x1
    ; cells: the box and one more on every side
    fsub d0, d8, d14
    fcvtms w19, d0
    fsub d0, d9, d14
    fcvtms w20, d0
    fsub d0, d10, d14
    fcvtms w21, d0
    fadd d0, d11, d14
    fcvtms w22, d0
    fadd d0, d12, d14
    fcvtms w23, d0
    fadd d0, d13, d14
    fcvtms w24, d0
    sub x0, x22, x19                    ; no mob is this big: a broken position counts as stuck
    sub x1, x23, x20
    sub x2, x24, x21
    orr w0, w0, w1
    orr w0, w0, w2
    lsr w0, w0, #10
    cbnz w0, 7f
    sub w25, w19, #1                    ; w25, w26, w27 = x, y, z
    sub w26, w20, #1
    sub w27, w21, #1
1:  ; how many of its coordinates are on the outer layer
    cmp w25, w22
    cset w0, gt
    cmp w25, w19
    cinc w0, w0, lt
    cmp w26, w20
    cinc w0, w0, lt
    cmp w26, w23
    cinc w0, w0, gt
    cmp w27, w21
    cinc w0, w0, lt
    cmp w27, w24
    cinc w0, w0, gt
    cmp w0, #1
    b.gt 8f                             ; corners never count, edges only for moving pistons
    fmov s15, w0
    mov w0, w25
    mov w1, w26
    mov w2, w27
    bl pf_st
    ldrb w1, [x0, #PB_MORE]
    tbz w1, #1, 8f                      ; no shape
    fmov w2, s15
    cbz w2, 2f
    tbz w1, #0, 8f                      ; outside only shapes that leave their cell
2:  scvtf d0, w25
    scvtf d1, w26
    scvtf d2, w27
    tbz w1, #2, 3f
    fmov d3, #1.0
    fadd d4, d0, d3
    fadd d5, d1, d3
    fadd d6, d2, d3
    fcmp d8, d4
    b.pl 8f
    fcmp d11, d0
    b.le 8f
    fcmp d9, d5
    b.pl 8f
    fcmp d12, d1
    b.le 8f
    fcmp d10, d6
    b.pl 8f
    fcmp d13, d2
    b.le 8f
    b 7f
3:  ldr x1, [x28, #F_TAB]
    sub x0, x0, x1
    lsr x0, x0, #3                      ; state
    ADR x3, pt_secs
    ldp x4, x5, [x3]
    ldr x6, [x3, #16]
    mov w1, #ST_SIZE
    umaddl x4, w0, w1, x4
    ldrh w0, [x4, #ST_COLL]
    add x5, x5, w0, uxtw #3
    ldp w0, w7, [x5]
    mov w1, #48
    umaddl x6, w0, w1, x6
4:  cbz w7, 8f
    sub w7, w7, #1
    ldp d3, d4, [x6]
    ldp d5, d6, [x6, #16]
    ldp d7, d16, [x6, #32]
    add x6, x6, #48
.macro OVER lo, hi, at, blo, bhi
    fadd \lo, \lo, \at
    fadd \hi, \hi, \at
    fminnm \hi, \hi, \bhi
    fmaxnm \lo, \lo, \blo
    fsub \hi, \hi, \lo
    fcmp \hi, d14
    b.le 4b
.endm
    OVER d3, d6, d0, d8, d11
    OVER d4, d7, d1, d9, d12
    OVER d5, d16, d2, d10, d13
7:  mov w0, #1
    b 99f
8:  add w25, w25, #1
    sub w0, w25, #1
    cmp w0, w22
    b.le 1b
    sub w25, w19, #1
    add w26, w26, #1
    sub w0, w26, #1
    cmp w0, w23
    b.le 1b
    sub w26, w20, #1
    add w27, w27, #1
    sub w0, w27, #1
    cmp w0, w24
    b.le 1b
    mov w0, #0
99: LEAVE

; _path_steps(d0 length, d1 box size) -> w0: into how many moves canReachWithoutCollision cuts the way
FN _path_steps
    mov w0, #1
    fabs d2, d1
    mov x1, #0x7FF0000000000000
    fmov d3, x1
    fcmp d2, d3
    b.pl 1f                             ; infinite or NaN
    fcmp d1, #0.0
    b.le 1f
    fdiv d0, d0, d1
    frintp d0, d0
    fmov d3, #1.0
    fmaxnm d0, d0, d3
    mov x1, #0x3F90000000000000         ; 1/64
    fmov d3, x1
    fcmp d1, d3
    b.pl 2f
    mov x1, #0x40D0000000000000         ; 16384.0
    fmov d3, x1
    fminnm d0, d0, d3
2:  fcvtzs w0, d0
1:  ret

; pf_reach(x0 node) -> w0: canReachWithoutCollision
pf_reach:
    ENTER 48
    ldp w1, w2, [x0]
    ldr w3, [x0, #N_Z]
    ldp d8, d9, [x28, #F_LO]
    ldp d10, d11, [x28, #F_LO+16]
    ldp d12, d13, [x28, #F_LO+32]
    stp d8, d9, [sp]
    stp d10, d11, [sp, #16]
    stp d12, d13, [sp, #32]
    ldp d0, d1, [x28, #F_POS]
    ldr d2, [x28, #F_POS+16]
    fmov d7, #0.5
    fsub d3, d11, d8                    ; sides
    fsub d4, d12, d9
    fsub d5, d13, d10
    scvtf d6, w1
    fsub d6, d6, d0
    fmul d16, d3, d7
    fadd d8, d6, d16                    ; the way
    scvtf d6, w2
    fsub d6, d6, d1
    fmul d16, d4, d7
    fadd d9, d6, d16
    scvtf d6, w3
    fsub d6, d6, d2
    fmul d16, d5, d7
    fadd d10, d6, d16
    fadd d1, d3, d4
    fadd d1, d1, d5
    fmov d2, #3.0
    fdiv d1, d1, d2
    fmul d0, d8, d8
    fmul d2, d9, d9
    fadd d0, d0, d2
    fmul d2, d10, d10
    fadd d0, d0, d2
    fsqrt d0, d0
    bl _path_steps
    mov w19, w0
    scvtf d0, w0
    fdiv d8, d8, d0
    fdiv d9, d9, d0
    fdiv d10, d10, d0
1:  ldp d0, d1, [sp]
    ldp d2, d3, [sp, #16]
    ldp d4, d5, [sp, #32]
    fadd d0, d0, d8
    fadd d1, d1, d9
    fadd d2, d2, d10
    fadd d3, d3, d8
    fadd d4, d4, d9
    fadd d5, d5, d10
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x0, sp
    bl pf_hits
    cbnz w0, 2f
    subs w19, w19, #1
    b.gt 1b
    mov w0, #1
    b 3f
2:  mov w0, #0
3:  LEAVE

; ---------------------------------------------------------------- where to start

; pf_canstart(w0 x, w1 y, w2 z) -> w0
pf_canstart:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl pf_mob
    COST s0, w0, x1
    ldr w1, [x28, #F_KIND]
    fcmp s0, #0.0
    cset w2, ge
    cmp w1, #NAV_FLY
    ccmp w0, #PT_OPEN, #0, ne
    csel w0, wzr, w2, eq                ; walkers need something underfoot
    ldp x29, x30, [sp], #16
    ret

; pf_corners(w0 y) -> w0 1 and x, y, z in w1-w3: the first corner of the mob's box it can start at
pf_corners:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov w19, w0
    mov w20, #0
1:  ldr d0, [x28, #F_LO]
    ldr d1, [x28, #F_HI]
    tst w20, #2
    fcsel d0, d1, d0, ne
    fcvtms w21, d0
    ldr d0, [x28, #F_LO+16]
    ldr d1, [x28, #F_HI+16]
    tst w20, #1
    fcsel d0, d1, d0, ne
    fcvtms w22, d0
    mov w0, w21
    mov w1, w19
    mov w2, w22
    bl pf_canstart
    cbnz w0, 2f
    add w20, w20, #1
    cmp w20, #4
    b.lo 1b
2:  mov w1, w21
    mov w2, w19
    mov w3, w22
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; pf_start() -> x0 node the search starts at: getStart of the four evaluators
pf_start:
    ENTER 32
    ldr w19, [x28, #F_KIND]
    ldr w20, [x28, #F_FLAGS]
    ldp d8, d9, [x28, #F_POS]
    ldr d10, [x28, #F_POS+16]
    fcvtms w21, d8                      ; block x, z of the feet
    fcvtms w22, d10
    fmov d11, #0.5
    fmov d12, #1.0
    cmp w19, #NAV_WATER
    b.eq 1f
    cmp w19, #NAV_AMPHI
    b.ne 2f
    tbz w20, #1, 30f                    ; amphibious on land walks
1:  ldp d0, d1, [x28, #F_LO]
    ldr d2, [x28, #F_LO+16]
    fcvtms w0, d0
    fadd d1, d1, d11
    fcvtms w1, d1
    fcvtms w2, d2
    cmp w19, #NAV_WATER
    b.ne 98f
    bl pf_node                          ; swimmers: no type, no cost
    b 99f
2:  cmp w19, #NAV_FLY
    b.ne 30f
    ; FlyNodeEvaluator.getStart
    mvn w0, w20
    tst w0, #(PQF_FLOAT|PQF_INWATER)
    b.ne 4f
    fcvtms w23, d9
3:  mov w0, w21
    mov w1, w23
    mov w2, w22
    bl pf_st
    ldrb w0, [x0, #PB_FLAGS]
    tbz w0, #6, 5f
    add w23, w23, #1
    b 3b
4:  fadd d0, d9, d11
    fcvtms w23, d0
5:  mov w0, w21
    mov w1, w23
    mov w2, w22
    bl pf_canstart
    cbnz w0, 97f
    ; iteratePathfindingStartNodeCandidatePositions
    ldp d0, d1, [x28, #F_LO]
    ldp d2, d3, [x28, #F_LO+16]
    ldp d4, d5, [x28, #F_LO+32]
    fsub d6, d3, d0
    fsub d7, d4, d1
    fsub d16, d5, d2
    fadd d17, d6, d7
    fadd d17, d17, d16
    fmov d18, #3.0
    fdiv d17, d17, d18
    fcmp d17, d12
    b.ge 6f
    ldr x24, [x28, #F_RNG]
    cbz x24, 6f
    ; small: up to 10 random blocks of its box grown to at least 1.1
    MOV32 w0, 0x3F8CCCCD                ; 1.1f
    fmov s17, w0
    fcvt d17, s17
    movi d18, #0
.macro GROW lo, hi, size, at
    fsub \size, d17, \size
    fmaxnm \size, \size, d18
    fsub \lo, \lo, \size
    fadd \hi, \hi, \size
    fcvtms w0, \lo
    fcvtms w1, \hi
    sub w1, w1, w0
    add w1, w1, #1
    stp w0, w1, [sp, #\at]
.endm
    GROW d0, d3, d6, 0
    GROW d1, d4, d7, 8
    GROW d2, d5, d16, 16
    mov w25, #10
51: mov x0, x24
    ldr w1, [sp, #4]
    bl _lr_bound
    ldr w1, [sp]
    add w26, w0, w1
    mov x0, x24
    ldr w1, [sp, #12]
    bl _lr_bound
    ldr w1, [sp, #8]
    add w27, w0, w1
    mov x0, x24
    ldr w1, [sp, #20]
    bl _lr_bound
    ldr w1, [sp, #16]
    add w0, w0, w1
    str w0, [sp, #24]
    mov w2, w0
    mov w0, w26
    mov w1, w27
    bl pf_canstart
    cbnz w0, 52f
    subs w25, w25, #1
    b.ne 51b
    b 97f
52: mov w0, w26
    mov w1, w27
    ldr w2, [sp, #24]
    b 98f
6:  fcvtms w0, d9
    bl pf_corners
    cbz w0, 97f
    mov w0, w1
    mov w1, w2
    mov w2, w3
    b 98f

30: ; WalkNodeEvaluator.getStart
    fcvtms w23, d9
    mov w0, w21
    mov w1, w23
    mov w2, w22
    bl pf_st
    ldrb w0, [x0, #PB_FLAGS]
    mov w24, #PBF_FLAVA
    tst w20, #PQF_LAVAWALK
    b.eq 31f
    tst w0, w24
    b.ne 32f
31: mov w24, #PBF_FWATER
    tst w20, #PQF_FLOAT
    b.eq 34f
    tst w0, w24
    b.eq 34f
32: ; up to the surface of what it floats or walks on
    add w23, w23, #1
    mov w0, w21
    mov w1, w23
    mov w2, w22
    bl pf_st
    ldrb w0, [x0, #PB_FLAGS]
    tst w0, w24
    b.ne 32b
    sub w23, w23, #1
    b 40f
34: tbz w20, #0, 35f
    fadd d0, d9, d11
    fcvtms w23, d0
    b 40f
35: ; in the air: down to the first block that is not passable
    fadd d0, d9, d12
    fcvtms w25, d0
36: ldr w0, [x28, #F_MINY]
    cmp w25, w0
    b.le 40f
    mov w23, w25
    sub w25, w25, #1
    mov w0, w21
    mov w1, w25
    mov w2, w22
    bl pf_st
    ldrb w0, [x0, #PB_FLAGS]
    mov w1, #(PBF_AIR|PBF_LAND)
    tst w0, w1
    b.ne 36b
40: mov w0, w21
    mov w1, w23
    mov w2, w22
    bl pf_canstart
    cbnz w0, 97f
    mov w0, w23
    bl pf_corners
    cbz w0, 97f
    mov w0, w1
    mov w1, w2
    mov w2, w3
    b 98f
97: mov w0, w21
    mov w1, w23
    mov w2, w22
98: bl pf_nodestart
99: LEAVE

; ---------------------------------------------------------------- walking

; pf_accept(w0 x, w1 y, w2 z, w3 jump, d0 height of the node it comes from, w4 dx, w5 dz, w6 current type)
; -> x0 node or 0: findAcceptedNode. Calls itself once per block it may jump.
pf_accept:
    ENTER 48
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    fmov d8, d0
    mov w23, w4
    mov w24, w5
    mov w25, w6
    mov x26, #0                         ; best
    bl pf_floor
    fsub d0, d0, d8
    ldr d1, [x28, #F_JUMPH]
    fcmp d0, d1
    b.gt 99f
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl pf_mob
    mov w27, w0
    COST s0, w27, x1
    fcmp s0, #0.0
    b.mi 1f
    mov w0, w19
    mov w1, w20
    mov w2, w21
    mov w3, w27
    bl pf_nodemax
    mov x26, x0
    ; leaving a fence or a closed door: only without touching anything
    mov w0, w25
    bl pf_partial
    cbz w0, 1f
    ldr s0, [x26, #N_MALUS]
    fcmp s0, #0.0
    b.mi 1f
    mov x0, x26
    bl pf_reach
    cmp w0, #0
    csel x26, x26, xzr, ne
1:  cmp w27, #PT_WALKABLE
    b.eq 99f
    ldr w9, [x28, #F_AMPH]
    cmp w27, #PT_WATER
    ccmp w9, #0, #4, eq
    b.ne 99f                            ; amphibious in water
    ; nothing passable here: jump onto it
    cbz x26, 2f
    ldr s0, [x26, #N_MALUS]
    fcmp s0, #0.0
    b.pl 5f
2:  cmp w22, #0
    b.le 5f
    ldr w0, [x28, #F_FLAGS]
    cmp w27, #PT_FENCE
    b.ne 3f
    tst w0, #PQF_OVERFENCES
    b.eq 5f
3:  cmp w27, #PT_NORAIL
    ccmp w27, #PT_TRAPDOOR, #4, ne
    ccmp w27, #PT_POWDERSNOW, #4, ne
    b.eq 5f
    ; tryJumpOn
    mov w0, w19
    add w1, w20, #1
    mov w2, w21
    sub w3, w22, #1
    fmov d0, d8
    mov w4, w23
    mov w5, w24
    mov w6, w25
    bl pf_accept
    mov x26, x0
    cbz x26, 99f
    ldr s0, [x28, #F_WIDTH]
    fmov s1, #1.0
    fcmp s0, s1
    b.ge 99f
    ldr w0, [x26, #N_KIND]
    cmp w0, #PT_OPEN
    ccmp w0, #PT_WALKABLE, #4, ne
    b.ne 99f
    ; room to jump where it stands
    fcvt d13, s0
    fmov d2, #0.5
    fmul d13, d13, d2                   ; half its width
    sub w0, w19, w23
    scvtf d9, w0
    fadd d9, d9, d2
    sub w0, w21, w24
    scvtf d10, w0
    fadd d10, d10, d2
    fcvtms w0, d9
    add w1, w20, #1
    fcvtms w2, d10
    bl pf_floor
    MOV64 x1, 0x3F50624DD2F1A9FC        ; 0.001
    fmov d1, x1
    fadd d11, d0, d1
    ldp w0, w1, [x26]
    ldr w2, [x26, #N_Z]
    bl pf_floor
    ldr s1, [x28, #F_HEIGHT]
    fcvt d1, s1
    fadd d12, d1, d0
    MOV64 x1, 0x3F60624DD2F1A9FC        ; 0.002
    fmov d1, x1
    fsub d12, d12, d1
    fsub d0, d9, d13
    fsub d2, d10, d13
    fadd d3, d9, d13
    fadd d5, d10, d13
    fminnm d1, d11, d12
    fmaxnm d4, d11, d12
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x0, sp
    bl pf_hits
    cmp w0, #0
    csel x26, x26, xzr, eq
    b 99f
5:  ldr w0, [x28, #F_AMPH]
    cmp w27, #PT_WATER
    b.ne 7f
    cbnz w0, 99f
    ldr w1, [x28, #F_FLAGS]
    tst w1, #PQF_FLOAT
    b.ne 99f
    ; a mob that cannot swim sinks: tryFindFirstNonWaterBelow
6:  sub w20, w20, #1
    ldr w0, [x28, #F_MINY]
    cmp w20, w0
    b.le 99f
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl pf_mob
    cmp w0, #PT_WATER
    b.ne 99f
    mov w3, w0
    COST s0, w0, x1
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl pf_nodemax
    mov x26, x0
    b 6b
7:  cmp w27, #PT_OPEN
    b.ne 10f
    ; nothing to stand on: tryFindFirstGroundNodeBelow
    sub w22, w20, #1
8:  ldr w0, [x28, #F_MINY]
    cmp w22, w0
    b.lt 9f
    ldr w1, [x28, #F_MAXFALL]
    sub w0, w20, w22
    cmp w0, w1
    b.gt 82f
    mov w0, w19
    mov w1, w22
    mov w2, w21
    bl pf_mob
    cmp w0, #PT_OPEN
    b.ne 81f
    sub w22, w22, #1
    b 8b
81: mov w3, w0
    COST s0, w0, x1
    fcmp s0, #0.0
    b.mi 82f
    mov w0, w19
    mov w1, w22
    mov w2, w21
    bl pf_nodemax
    mov x26, x0
    b 99f
82: mov w20, w22
9:  mov w0, w19
    mov w1, w20
    mov w2, w21
    bl pf_nodeno
    mov x26, x0
    b 99f
10: cbnz x26, 99f
    mov w0, w27
    bl pf_partial
    cbz w0, 99f
    ; a fence or closed door: known, but never entered
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl pf_node
    mov w1, #1
    str w1, [x0, #N_CLOSED]
    str w27, [x0, #N_KIND]
    ADR x1, _path_malus
    ldr s0, [x1, w27, uxtw #2]
    str s0, [x0, #N_MALUS]
    mov x26, x0
99: mov x0, x26
    LEAVE

; pf_partial(w0 type) -> w0: doesBlockHavePartialCollision. Leaf.
pf_partial:
    cmp w0, #PT_FENCE
    ccmp w0, #PT_DOORWOOD, #4, ne
    ccmp w0, #PT_DOORIRON, #4, ne
    cset w0, eq
    ret

; pf_push(x0 node): one more neighbour. Leaf.
pf_push:
    ldr w1, [x28, #F_NOUT]
    add x2, x28, #F_OUT
    str x0, [x2, w1, uxtw #3]
    add w1, w1, #1
    str w1, [x28, #F_NOUT]
    ret

; pf_valid(x0 node or 0, x1 current node) -> w0: isNeighborValid. Leaf.
pf_valid:
    cbz x0, 1f
    ldr w2, [x0, #N_CLOSED]
    cbnz w2, 2f
    ldr s0, [x0, #N_MALUS]
    ldr s1, [x1, #N_MALUS]
    fcmp s0, #0.0
    cset w2, ge
    fcmp s1, #0.0
    csinc w0, w2, wzr, pl
1:  ret
2:  mov w0, #0
    ret

; pf_walk(x0 node): getNeighbors of walkers and amphibious mobs into F_OUT
pf_walk:
    ENTER 32
    mov x19, x0
    ldp w20, w21, [x0]
    ldr w22, [x0, #N_Z]
    mov w0, w20
    add w1, w21, #1
    mov w2, w22
    bl pf_mob
    mov w24, w0
    mov w0, w20
    mov w1, w21
    mov w2, w22
    bl pf_mob
    mov w23, w0                         ; current type
    COST s0, w24, x1
    ldr w24, [x28, #F_JUMP]
    fcmp s0, #0.0
    csel w24, w24, wzr, ge
    cmp w23, #PT_HONEY
    csel w24, wzr, w24, eq
    mov w0, w20
    mov w1, w21
    mov w2, w22
    bl pf_floor
    fmov d8, d0
    mov w25, #0
1:  ADR x9, pf_walkdirs
    add x9, x9, w25, uxtw #1
    ldrsb w4, [x9]
    ldrsb w5, [x9, #1]
    add w0, w20, w4
    mov w1, w21
    add w2, w22, w5
    mov w3, w24
    fmov d0, d8
    mov w6, w23
    bl pf_accept
    str x0, [sp, w25, uxtw #3]
    mov x26, x0
    mov x1, x19
    bl pf_valid
    cbz w0, 2f
    mov x0, x26
    bl pf_push
2:  add w25, w25, #1
    cmp w25, #4
    b.lo 1b
    mov w25, #0
3:  ; the diagonal between a side and the next one clockwise
    add w9, w25, #1
    and w9, w9, #3
    ldr x1, [sp, w25, uxtw #3]
    ldr x2, [sp, w9, uxtw #3]
    cbz x1, 5f
    cbz x2, 5f
    ldr w3, [x1, #N_Y]
    ldr w4, [x2, #N_Y]
    cmp w3, w21
    ccmp w4, w21, #0, le
    b.gt 5f
    ldr w5, [x1, #N_KIND]
    ldr w6, [x2, #N_KIND]
    cmp w5, #PT_WALKDOOR
    ccmp w6, #PT_WALKDOOR, #4, ne
    b.eq 5f
    ldr s1, [x1, #N_MALUS]
    ldr s2, [x2, #N_MALUS]
    ldr s0, [x28, #F_WIDTH]
    fmov s3, #1.0
    fcmp s0, s3
    b.le 4f
    fcmp s1, #0.0
    b.gt 5f
    fcmp s2, #0.0
    b.gt 5f
4:  fmov s3, #0.5
    fcmp s0, s3
    cset w7, mi
    cmp w5, #PT_FENCE
    ccmp w6, #PT_FENCE, #0, eq
    csel w7, w7, wzr, eq                ; between two posts
    cmp w3, w21
    cset w8, lt
    orr w8, w8, w7
    fcmp s1, #0.0
    csinc w8, w8, wzr, lt
    cbz w8, 5f
    cmp w4, w21
    cset w8, lt
    orr w8, w8, w7
    fcmp s2, #0.0
    csinc w8, w8, wzr, lt
    cbz w8, 5f
    ADR x9, pf_walkdirs
    add x9, x9, w25, uxtw #1
    ldrsb w4, [x9]
    ldrsb w5, [x9, #1]
    ldrsb w0, [x9, #2]
    ldrsb w2, [x9, #3]
    add w0, w0, w4
    add w0, w0, w20
    mov w1, w21
    add w2, w2, w5
    add w2, w2, w22
    mov w3, w24
    fmov d0, d8
    mov w6, w23
    bl pf_accept
    cbz x0, 5f
    ldp w1, w2, [x0, #N_KIND]           ; kind, closed
    cbnz w2, 5f
    cmp w1, #PT_WALKDOOR
    b.eq 5f
    ldr s0, [x0, #N_MALUS]
    fcmp s0, #0.0
    b.mi 5f
    bl pf_push
5:  add w25, w25, #1
    cmp w25, #4
    b.lo 3b
    ldr w0, [x28, #F_AMPH]
    cbz w0, 99f
    ; AmphibiousNodeEvaluator.getNeighbors: up and down in water. Both are looked at before either is used.
    mov w0, w20
    add w1, w21, #1
    mov w2, w22
    subs w3, w24, #1
    csel w3, w3, wzr, gt
    fmov d0, d8
    mov w4, #0
    mov w5, #0
    mov w6, w23
    bl pf_accept
    mov x25, x0
    mov w0, w20
    sub w1, w21, #1
    mov w2, w22
    mov w3, w24
    fmov d0, d8
    mov w4, #0
    mov w5, #0
    mov w6, w23
    bl pf_accept
    mov x26, x0
    mov x0, x25
    mov x1, x19
    bl pf_valid
    cbz w0, 6f
    ldr w1, [x25, #N_KIND]
    cmp w1, #PT_WATER
    b.ne 6f
    mov x0, x25
    bl pf_push
6:  mov x0, x26
    mov x1, x19
    bl pf_valid
    cbz w0, 7f
    ldr w1, [x26, #N_KIND]
    cmp w1, #PT_WATER
    b.ne 7f
    cmp w23, #PT_TRAPDOOR
    b.eq 7f
    mov x0, x26
    bl pf_push
7:  ldr w0, [x28, #F_FLAGS]
    tst w0, #PQF_SHALLOW
    b.eq 99f
    ldr w1, [x28, #F_NOUT]
    add x2, x28, #F_OUT
    ldr w3, [x28, #F_SEA]
    sub w3, w3, #10
    fmov s1, #1.0
8:  cbz w1, 99f
    sub w1, w1, #1
    ldr x4, [x2], #8
    ldr w5, [x4, #N_KIND]
    ldr w6, [x4, #N_Y]
    cmp w5, #PT_WATER
    ccmp w6, w3, #0, eq
    b.ge 8b                             ; not water, or not deep
    ldr s0, [x4, #N_MALUS]
    fadd s0, s0, s1
    str s0, [x4, #N_MALUS]
    b 8b
99: LEAVE

; pf_free(x0 node): getNeighbors of swimmers and flyers into F_OUT
pf_free:
    ENTER
    ldp w20, w21, [x0]
    ldr w22, [x0, #N_Z]
    ldr w19, [x28, #F_KIND]
    ADR x23, pf_flydirs
    mov w24, #26
    cmp w19, #NAV_FLY
    b.eq 1f
    ADR x23, pf_swimdirs
    mov w24, #10
1:  mov w25, #0                         ; which entries are passable
    mov w26, #0
2:  ldrsb w0, [x23]
    ldrsb w1, [x23, #1]
    ldrsb w2, [x23, #2]
    add w0, w0, w20
    add w1, w1, w21
    add w2, w2, w22
    ldr w27, [x23, #4]
    add x23, x23, #8
    cmp w19, #NAV_FLY
    b.eq 3f
    and w3, w25, w27                    ; swimmers do not even look at a diagonal without both sides
    cmp w3, w27
    b.ne 8f
3:  stp w0, w1, [sp, #-16]!
    str w2, [sp, #8]
    bl pf_mob
    mov w3, w0
    ldp w0, w1, [sp]
    ldr w2, [sp, #8]
    COST s0, w3, x9
    fcmp s0, #0.0
    b.mi 7f
    cmp w19, #NAV_FLY
    b.eq 5f
    cmp w3, #PT_WATER
    b.eq 5f
    ldr w9, [x28, #F_FLAGS]
    cmp w3, #PT_BREACH
    b.ne 7f
    tst w9, #PQF_BREACH
    b.eq 7f
5:  mov w10, w3
    str w10, [sp, #12]
    bl pf_nodemax
    ldr w10, [sp, #12]
    cmp w19, #NAV_FLY
    b.ne 51f
    cmp w10, #PT_WALKABLE               ; flyers would rather not touch the ground
    b.ne 6f
    fmov s1, #1.0
    b 53f
51: str x0, [sp, #-16]!                 ; swimmers would rather not leave the water
    ldp w0, w1, [sp, #16]
    ldr w2, [sp, #24]
    bl pf_st
    ldrb w1, [x0, #PB_FLAGS]
    ldr x0, [sp], #16
    tst w1, #(PBF_FWATER|PBF_FLAVA)
    b.ne 6f
    fmov s1, #8.0
53: ldr s0, [x0, #N_MALUS]
    fadd s0, s0, s1
    str s0, [x0, #N_MALUS]
6:  mov w1, #1
    lsl w1, w1, w26
    orr w25, w25, w1
    ldr w1, [x0, #N_CLOSED]
    cbnz w1, 7f
    and w1, w25, w27
    cmp w1, w27
    b.ne 7f
    bl pf_push
7:  add sp, sp, #16
8:  add w26, w26, #1
    cmp w26, w24
    b.lo 2b
    LEAVE

; ---------------------------------------------------------------- the heap (path_heap.rs). All leaf.
; Equal costs keep vanilla's order: a node moves up only past a dearer parent, down to the right child
; when both children cost the same.

; heap_up(w1 place): x2 = heap, x0 = node there
heap_up:
    ldr s0, [x0, #N_F]
1:  cbz w1, 2f
    sub w3, w1, #1
    lsr w3, w3, #1
    ldr x4, [x2, w3, uxtw #3]
    ldr s1, [x4, #N_F]
    fcmp s0, s1
    b.ge 2f
    str x4, [x2, w1, uxtw #3]
    str w1, [x4, #N_HEAP]
    mov w1, w3
    b 1b
2:  str x0, [x2, w1, uxtw #3]
    str w1, [x0, #N_HEAP]
    ret
; heap_down(w1 place): x2 = heap, x0 = node there
heap_down:
    ldr s0, [x0, #N_F]
    ldr w7, [x28, #F_HEAPN]
1:  lsl w3, w1, #1
    add w3, w3, #1                      ; left
    add w4, w3, #1                      ; right
    cmp w3, w7
    b.hs 2b
    ldr x5, [x2, w3, uxtw #3]
    ldr s1, [x5, #N_F]
    mov w8, #0x7F800000
    fmov s2, w8
    cmp w4, w7
    b.hs 3f
    ldr x6, [x2, w4, uxtw #3]
    ldr s2, [x6, #N_F]
3:  fcmp s1, s2
    b.mi 4f
    fmov s1, s2
    mov x5, x6
    mov w3, w4
4:  fcmp s1, s0
    b.ge 2b
    str x5, [x2, w1, uxtw #3]
    str w1, [x5, #N_HEAP]
    mov w1, w3
    b 1b
; heap_add(x0 node)
heap_add:
    ADR x2, pf_heap
    ldr w1, [x28, #F_HEAPN]
    add w3, w1, #1
    str w3, [x28, #F_HEAPN]
    b heap_up
; heap_pop() -> x0 the cheapest node
heap_pop:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x2, pf_heap
    ldr x9, [x2]
    str x9, [sp, #16]
    ldr w1, [x28, #F_HEAPN]
    sub w1, w1, #1
    str w1, [x28, #F_HEAPN]
    cbz w1, 1f
    ldr x0, [x2, w1, uxtw #3]
    mov w1, #0
    bl heap_down
1:  ldr x0, [sp, #16]
    mov w1, #-1
    str w1, [x0, #N_HEAP]
    ldp x29, x30, [sp], #32
    ret
; heap_cost(x0 node, s0 new cost)
heap_cost:
    ADR x2, pf_heap
    ldr s1, [x0, #N_F]
    str s0, [x0, #N_F]
    ldr w1, [x0, #N_HEAP]
    fcmp s0, s1
    b.mi heap_up
    b heap_down

; ---------------------------------------------------------------- the search

; dist(x0 node, w1 x, w2 y, w3 z) -> s0: Node.distanceTo. Leaf.
dist:
    ldp w4, w5, [x0]
    ldr w6, [x0, #N_Z]
    sub w4, w1, w4
    sub w5, w2, w5
    sub w6, w3, w6
    scvtf s0, w4
    scvtf s1, w5
    scvtf s2, w6
    fmul s0, s0, s0
    fmul s1, s1, s1
    fmul s2, s2, s2
    fadd s0, s0, s1
    fadd s0, s0, s2
    fsqrt s0, s0
    ret

; besth(x0 node) -> s0 distance to the nearest target; remembers the node nearest to each.
; x24 = targets, w25 = their number
besth:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    MOV32 w1, 0x7F7FFFFF
    fmov s3, w1
    mov x7, x24
    mov w8, w25
1:  cbz w8, 3f
    sub w8, w8, #1
    ldp w1, w2, [x7]
    ldr w3, [x7, #8]
    bl dist
    ldr s1, [x7, #T_BESTH]
    fcmp s0, s1
    b.pl 2f
    str s0, [x7, #T_BESTH]
    str x0, [x7, #T_BEST]
2:  fminnm s3, s3, s0
    add x7, x7, #32
    b 1b
3:  fmov s0, s3
    ldp x29, x30, [sp], #16
    ret

; manhattan(x0 node, x7 target) -> w1. Leaf.
manhattan:
    ldp w1, w2, [x0]
    ldr w3, [x0, #N_Z]
    ldp w4, w5, [x7]
    ldr w6, [x7, #8]
    subs w1, w4, w1
    cneg w1, w1, mi
    subs w2, w5, w2
    cneg w2, w2, mi
    subs w3, w6, w3
    cneg w3, w3, mi
    add w1, w1, w2
    add w1, w1, w3
    ret

; pf_load(x0 const PQ*): the question into pf
pf_load:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x0, [x19, #PQ_LEVEL]
    bl pf_open
    ldr x0, [x19, #PQ_RNG]
    str x0, [x28, #F_RNG]
    ldp w0, w1, [x19, #PQ_KIND]         ; kind, flags
    cmp w0, #NAV_CLIMB                  ; climbers search like walkers
    csel w0, wzr, w0, eq
    str w0, [x28, #F_KIND]
    str w1, [x28, #F_FLAGS]
    cmp w0, #NAV_AMPHI
    cset w2, eq
    str w2, [x28, #F_AMPH]
    ldp s0, s1, [x19, #PQ_WIDTH]
    stp s0, s1, [x28, #F_WIDTH]
    fmov s4, #1.0
    fadd s2, s0, s4
    fcvtms w0, s2
    fadd s2, s1, s4
    fcvtms w1, s2
    stp w0, w1, [x28, #F_EW]
    ldr s2, [x19, #PQ_STEP]
    fmaxnm s3, s2, s4
    fcvtms w0, s3
    str w0, [x28, #F_JUMP]
    fcvt d2, s2
    fmov d3, #1.125
    fmaxnm d2, d2, d3
    str d2, [x28, #F_JUMPH]
    ldr w0, [x19, #PQ_MAXFALL]
    str w0, [x28, #F_MAXFALL]
    ldr w0, [x19, #PQ_SEA]
    str w0, [x28, #F_SEA]
    ldp d2, d3, [x19, #PQ_POS]
    ldr d4, [x19, #PQ_POS+16]
    stp d2, d3, [x28, #F_POS]
    str d4, [x28, #F_POS+16]
    fcvtms w0, d2
    fcvtms w1, d3
    fcvtms w2, d4
    stp w0, w1, [x28, #F_BLK]
    str w2, [x28, #F_BLK+8]
    fcvt d0, s0
    fcvt d1, s1
    fmov d5, #0.5
    fmul d0, d0, d5
    fsub d5, d2, d0
    fsub d6, d4, d0
    stp d5, d3, [x28, #F_LO]
    str d6, [x28, #F_LO+16]
    fadd d5, d2, d0
    fadd d6, d4, d0
    fadd d7, d3, d1
    stp d5, d7, [x28, #F_HI]
    str d6, [x28, #F_HI+16]
    ldr x0, [x19, #PQ_HOME]
    ldr w1, [x19, #PQ_HOME+8]
    str x0, [x28, #F_HOME]
    str w1, [x28, #F_HOME+8]
    ldp w0, w1, [x28, #F_BLK]
    ldr w2, [x28, #F_BLK+8]
    bl pf_homedist
    str d0, [x28, #F_HOMED]
    ldr x1, [x19, #PQ_MALUS]
    ADR x2, _path_malus
    cmp x1, #0
    csel x1, x2, x1, eq
    add x0, x28, #F_MALUS
    mov x2, #(PT_COUNT*4)
    bl _memcpy
    ldr w0, [x28, #F_AMPH]
    cbz w0, 1f
    ; AmphibiousNodeEvaluator.prepare
    str wzr, [x28, #(F_MALUS+PT_WATER*4)]
    fmov s0, #6.0
    str s0, [x28, #(F_MALUS+PT_WALKABLE*4)]
    fmov s0, #4.0
    str s0, [x28, #(F_MALUS+PT_WATERBORDER*4)]
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _path_find(const PQ*, PH *out) -> 1 with a path (it may stop short of the target, see PH_REACHED), else 0
; PathFinder.findPath. At most 64 targets are looked at. A search that needs more than MAXNODES nodes
; ends as if it had used up PQ_MAXVISIT.
FN _path_find
    ENTER 16
    mov x19, x0
    mov x20, x1
    str wzr, [x20, #PH_HAS]
    str wzr, [x20, #PH_LEN]
    str wzr, [x20, #PH_NEXT]
    ADR x0, pf
    ldr x0, [x0, #F_TAB]
    cbz x0, 90f
    ldr w25, [x19, #PQ_NTARGETS]
    cbz w25, 90f
    mov w0, #MAXTGT
    cmp w25, w0
    csel w25, w25, w0, lo
    mov x0, x19
    bl pf_load
    ADR x24, pf_targets
    ldr x1, [x19, #PQ_TARGETS]
    mov x2, x24
    mov w3, w25
    MOV32 w4, 0x7F7FFFFF
1:  ldr x5, [x1], #8
    ldr w6, [x1], #4
    str x5, [x2]
    stp w6, w4, [x2, #8]
    stp xzr, xzr, [x2, #T_BEST]
    add x2, x2, #32
    subs w3, w3, #1
    b.ne 1b
    bl pf_start
    mov x21, x0                         ; the start
    str wzr, [x21, #N_G]
    bl besth
    str s0, [x21, #N_H]
    str s0, [x21, #N_F]
    mov x0, x21
    bl heap_add
    mov w22, #0                         ; nodes visited
2:  ldr w0, [x28, #F_HEAPN]
    cbz w0, 50f
    add w22, w22, #1
    ldr w0, [x19, #PQ_MAXVISIT]
    cmp w22, w0
    b.ge 50f
    ldr w0, [x28, #F_OVER]
    cbnz w0, 50f
    bl heap_pop
    mov x23, x0                         ; current
    mov w1, #1
    str w1, [x23, #N_CLOSED]
    ; close enough to a target?
    mov x7, x24
    mov w8, w25
    mov w9, #0
    ldr w10, [x19, #PQ_REACH]
3:  bl manhattan
    cmp w1, w10
    b.gt 4f
    mov w9, #1
    str w9, [x7, #T_REACHED]
4:  add x7, x7, #32
    subs w8, w8, #1
    b.ne 3b
    cbnz w9, 50f
    ldp w1, w2, [x21]
    ldr w3, [x21, #N_Z]
    bl dist
    ldr s8, [x19, #PQ_MAXLEN]
    fcmp s0, s8
    b.ge 2b
    str wzr, [x28, #F_NOUT]
    mov x0, x23
    ldr w1, [x28, #F_KIND]
    cmp w1, #NAV_WATER
    ccmp w1, #NAV_FLY, #4, ne
    b.eq 5f
    bl pf_walk
    b 6f
5:  bl pf_free
6:  ldr w0, [x28, #F_OVER]
    cbnz w0, 50f
    ldr w27, [x28, #F_NOUT]
    add x26, x28, #F_OUT
7:  cbz w27, 2b
    sub w27, w27, #1
    ldr x0, [x26], #8
    ldp w1, w2, [x23]
    ldr w3, [x23, #N_Z]
    ldr w4, [x19, #PQ_FLAGS]
    tst w4, #PQF_HCOST                  ; the warden's steps leave the height out
    ldr w5, [x0, #N_Y]
    csel w2, w5, w2, ne
    bl dist
    ldr s1, [x23, #N_WALKED]
    fadd s1, s1, s0
    str s1, [x0, #N_WALKED]
    ldr s2, [x23, #N_G]
    fadd s2, s2, s0
    ldr s3, [x0, #N_MALUS]
    fadd s9, s2, s3                     ; tentative cost
    fcmp s1, s8
    b.pl 7b
    ldr w4, [x0, #N_HEAP]
    tbnz w4, #31, 8f
    ldr s3, [x0, #N_G]
    fcmp s9, s3
    b.pl 7b
8:  str x23, [x0, #N_FROM]
    str s9, [x0, #N_G]
    bl besth
    fmov s1, #1.5
    fmul s0, s0, s1
    str s0, [x0, #N_H]
    fadd s0, s9, s0
    ldr w4, [x0, #N_HEAP]
    tbnz w4, #31, 9f
    bl heap_cost
    b 7b
9:  str s0, [x0, #N_F]
    bl heap_add
    b 7b

50: ; reached targets: the fewest nodes. None: the nearest end, then the fewest nodes.
    mov w9, #0
    mov x7, x24
    mov w8, w25
51: ldr w0, [x7, #T_REACHED]
    orr w9, w9, w0
    add x7, x7, #32
    subs w8, w8, #1
    b.ne 51b
    mov x21, #0                         ; best target, its length and distance
    mov w22, #0
    mov w23, #0
    mov x7, x24
    mov w8, w25
52: ldr w0, [x7, #T_REACHED]
    cmp w0, w9
    b.ne 55f
    ldr x0, [x7, #T_BEST]
    cbz x0, 55f
    mov x11, x0
    mov w10, #0
53: add w10, w10, #1
    ldr x11, [x11, #N_FROM]
    cbnz x11, 53b
    bl manhattan
    cbz x21, 54f
    cbnz w9, 531f
    cmp w1, w23
    b.gt 55f
    b.lt 54f
531: cmp w10, w22
    b.hs 55f
54: mov x21, x7
    mov w22, w10
    mov w23, w1
55: add x7, x7, #32
    subs w8, w8, #1
    b.ne 52b
    cbz x21, 90f
    mov w0, #1
    str w0, [x20, #PH_HAS]
    mov w1, #PH_MAX
    cmp w22, w1
    csel w1, w22, w1, lo
    str w1, [x20, #PH_LEN]
    csel w9, w9, wzr, ls
    str w9, [x20, #PH_REACHED]
    ldr x0, [x21]
    ldr w2, [x21, #8]
    str x0, [x20, #PH_TARGET]
    str w2, [x20, #PH_TARGET+8]
    scvtf s0, w23
    str s0, [x20, #PH_DIST]
    ldr x0, [x21, #T_BEST]
    add x2, x20, #PH_NODES
56: sub w22, w22, #1
    cmp w22, w1
    b.hs 57f
    ldr x3, [x0]
    ldr w4, [x0, #N_Z]
    ldr w5, [x0, #N_KIND]
    add x6, x2, w22, uxtw #4
    str x3, [x6]
    stp w4, w5, [x6, #8]
57: ldr x0, [x0, #N_FROM]
    cbnz x0, 56b
    mov w0, #1
    b 99f
90: mov w0, #0
99: LEAVE

; _path_nodes() -> w0 nodes the last search made: for measuring
FN _path_nodes
    ADR x0, pf
    ldr w0, [x0, #F_NNODES]
    ret

; _path_begin(const PQ*) -> x0 {i32 x, y, z} where a search would start. For tests.
FN _path_begin
    ENTER
    bl pf_load
    bl pf_start
    LEAVE

; ---------------------------------------------------------------- questions without a search

; _path_type(LVL*, w1 x, w2 y, w3 z) -> PT_*: getPathTypeStatic of one position
FN _path_type
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x28, x19, [sp, #16]
    stp x20, x21, [sp, #32]
    mov w19, w1
    mov w20, w2
    mov w21, w3
    bl pf_open
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl pf_walktype
    ldp x20, x21, [sp, #32]
    ldp x28, x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _path_floor(LVL*, w1 x, w2 y, w3 z) -> d0: the height a mob stands at in that cell
FN _path_floor
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    sub w2, w2, #1
    mov w19, w2
    bl _lvl_get
    bl _path_rec
    ldr s1, [x0, #PB_TOP]
    fcvt d1, s1
    scvtf d0, w19
    fadd d0, d0, d1
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _path_blocked(LVL*, const f64 box[6]) -> 1 when a block collides with the box
FN _path_blocked
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x28, x19, [sp, #16]
    mov x19, x1
    bl pf_open
    mov x0, x19
    bl pf_hits
    ldp x28, x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
