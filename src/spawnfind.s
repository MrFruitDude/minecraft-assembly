; Where somebody without a bed or an anchor begins a life: a free column near the world's spawn, as far as the game rule
; respawn_radius says. Main thread only.
; Ported from reference/horizon crates/horizon-client/src/world_spawn.rs (PlayerSpawnFinder, level_respawn_pos),
; game/world/initial_spawn.rs (spawn_finder, search_spawn, player_fits) and horizon-gameplay/src/initial_spawn.rs (fixup_height).
;
;   _spf_step(PL*, const f64 spawn[3], SPF* or 0) -> w0 1: PL_POS and PL_PREV are where the life begins
;                                     0: they are in a column whose chunk has to be lit first; call again then, with the same SPF
;   _spf_reset()                      the world is left: the search of SPF 0 is over
;   _spf_radius                       i32, the rule. gamecmd.s keeps it
; SPF: SF_SIZE bytes, zero at first. 0 is the one of this file.
;
; Test builds (HARNESS) stay in the spawn's own column, for the scripts count on it; SPAWN_RADIUS=1 in the environment asks the rule.
; Left out: the search under a ceiling, for the world's spawn is in the overworld here.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set SF_ON, 0                   ; u32 a search is under way
.set SF_AT, 4                   ; i32[3] the world's spawn
.set SF_RADIUS, 16              ; i32
.set SF_COUNT, 20               ; i32 columns to try
.set SF_COPRIME, 24             ; i32 the stride
.set SF_OFFSET, 28              ; i32 the first
.set SF_NEXT, 32                ; i32 how many were tried
.set SF_SIZE, 40
.set MAX_COLUMNS, 1024          ; PlayerSpawnFinder::new

.section __DATA,__data
.p2align 2
.globl _spf_radius
_spf_radius: .long 10           ; gamerules.rs
.zerofill __DATA,__bss,spf,SF_SIZE,3
.zerofill __DATA,__bss,motion,8,3       ; u32 1 looked up, i32 the tag
.text

FN _spf_reset
    ADR x9, spf
    str wzr, [x9, #SF_ON]
    ret

; Lbegin(x19 PL*, x20 SPF*, x21 LVL*, x1 const f64 spawn[3]): spawn_finder
Lbegin:
    ENTER
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    fcvtms w22, d0
    fcvtms w9, d1
    fcvtms w23, d2
    stp w22, w9, [x20, #SF_AT]
    str w23, [x20, #SF_AT+8]
    str wzr, [x20, #SF_NEXT]
    ldr w9, [x19, #PL_MODE]
    mov w24, #0
    cmp w9, #GM_ADVENTURE           ; the spawn itself
    b.ne 1f
    str wzr, [x20, #SF_COUNT]
    b 9f
1:  ADR x9, _spf_radius
    ldr w24, [x9]
    bic w24, w24, w24, asr #31
.ifdef HARNESS
    CSTR x0, "SPAWN_RADIUS"
    bl _getenv
    cmp x0, #0
    csel w24, w24, wzr, ne
.endif
    scvtf d0, w22
    scvtf d1, w23
    bl _bd_distance
    fcvtms w9, d0
    cmp w9, w24
    csel w24, w9, w24, lt
    mov w10, #1
    cmp w9, #1
    csel w24, w10, w24, le
    lsl w9, w24, #1                 ; side * side columns, no more than MAX_COLUMNS
    add w9, w9, #1
    smull x9, w9, w9
    mov x10, #MAX_COLUMNS
    cmp x9, x10
    csel x25, x9, x10, lt
    sub w9, w25, #1
    mov w10, #17
    cmp w25, #16
    csel w9, w9, w10, le
    stp w25, w9, [x20, #SF_COUNT]
    add x0, x21, #LVL_RNG
    mov w1, w25
    bl _lr_bound
    str w0, [x20, #SF_OFFSET]
9:  str w24, [x20, #SF_RADIUS]
    mov w9, #1
    str w9, [x20, #SF_ON]
    LEAVE

FN _spf_step
    ENTER
    mov x19, x0
    mov x20, x2
    cbnz x20, 1f
    ADR x20, spf
1:  ADR x21, _lvl_main
    ldr w9, [x20, #SF_ON]
    cbnz w9, 2f
    bl Lbegin
2:  ldp w22, w24, [x20, #SF_AT]     ; search_spawn: x, y, z
    ldr w23, [x20, #SF_AT+8]
    ldr w25, [x20, #SF_NEXT]
    ldr w26, [x20, #SF_COUNT]
    cmp w25, w26
    b.ge 3f
    ldp w9, w10, [x20, #SF_COPRIME] ; next_candidate
    madd w9, w9, w25, w10
    udiv w10, w9, w26
    msub w9, w10, w26, w9
    ldr w11, [x20, #SF_RADIUS]
    lsl w12, w11, #1
    add w12, w12, #1
    udiv w10, w9, w12
    msub w9, w10, w12, w9
    sub w9, w9, w11
    sub w10, w10, w11
    add w22, w22, w9
    add w23, w23, w10
3:  mov x0, x21
    asr w1, w22, #4
    asr w2, w23, #4
    bl _lvl_chunk
    cbz x0, 8f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.lt 8f
    cmp w25, w26
    b.ge 5f
    add w25, w25, #1
    str w25, [x20, #SF_NEXT]
    ldr w3, [x0, #CH_MAXY]
    bl Lcolumn
    cbz w0, 2b
    mov w24, w1
    bl Lfits
    cbz w0, 2b
    b 7f
    ; none will do: the spawn itself, up out of what is solid, then down to the ground (fixup_height)
5:  ldp w27, w28, [x21, #LVL_DMINY]
    add w28, w27, w28
    sub w28, w28, #1
51: bl Lfits
    cbnz w0, 52f
    cmp w24, w28
    b.ge 52f
    add w24, w24, #1
    b 51b
52: sub w24, w24, #1
    bl Lfits
    cbz w0, 53f
    cmp w24, w27
    b.gt 52b
53: add w24, w24, #1
7:  str wzr, [x20, #SF_ON]
    bl Lput
    mov w0, #1
    LEAVE
8:  bl Lput
    mov w0, #0
    LEAVE

; Lput(x19 PL*, w22 x, w24 y, w23 z): bottom_center. Leaf
Lput:
    fmov d3, #0.5
    scvtf d0, w22
    fadd d0, d0, d3
    scvtf d1, w24
    scvtf d2, w23
    fadd d2, d2, d3
    stp d0, d1, [x19, #PL_POS]
    str d2, [x19, #PL_POS+16]
    stp d0, d1, [x19, #PL_PREV]
    str d2, [x19, #PL_PREV+16]
    ret

; Lfits(x21 LVL*, w22 x, w24 y, w23 z) -> w0 1: a player's box standing there touches no block and no liquid (player_fits)
Lfits:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    fmov d3, #0.5
    ldr d4, Lhalfwide
    scvtf d0, w22
    fadd d0, d0, d3
    fsub d5, d0, d4
    fadd d0, d0, d4
    scvtf d2, w23
    fadd d2, d2, d3
    fsub d6, d2, d4
    fadd d2, d2, d4
    scvtf d1, w24
    stp d5, d1, [sp, #16]
    ldr d3, Ltall
    fadd d1, d1, d3
    stp d6, d0, [sp, #32]
    stp d1, d2, [sp, #48]
    mov x0, x21
    add x1, sp, #16
    bl _ent_free
    ldp x29, x30, [sp], #64
    ret
.p2align 3
Lhalfwide: .double 0.3
Ltall: .double 1.8

; Lcolumn(x21 LVL*, w22 x, w23 z, w3 above the chunk's highest block) -> w0 1 and w1 y above the ground, or 0
; (level_respawn_pos)
Lcolumn:
    ENTER 16
    sub w24, w3, #1                 ; y
    ldr w25, [x21, #LVL_DMINY]
    mov w26, #0                     ; bits: 1 the surface was met, 2 the sea floor, 4 what stops motion
    ADR x9, motion
    ldp w10, w27, [x9]
    cbnz w10, 1f
    mov w0, #0                      ; blocks
    CSTR x1, "minecraft:blocks_motion_in_heightmap"
    bl _tag_find
    mov w27, w0
    ADR x9, motion
    mov w10, #1
    stp w10, w27, [x9]
1:  cmp w24, w25                    ; the three heights: one above the first block of each kind
    b.lt 8f                         ; nothing here stops motion: no ground either
    bl Lstate
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    b.ne 4f
    tbnz w26, #0, 2f
    orr w26, w26, #1
    str w24, [sp]
2:  ldrb w9, [x0, #ST_FLUID]
    cbz w9, 3f
    tbnz w26, #2, 3f
    orr w26, w26, #4
    str w24, [sp, #4]
3:  ldrh w1, [x0, #ST_BLOCK]
    mov w0, w27
    bl _tag_has
    cbz w0, 4f
    tbnz w26, #2, 5f
    str w24, [sp, #4]
    b 5f
4:  sub w24, w24, #1
    b 1b
5:  ldp w9, w10, [sp]               ; surface <= top and surface > floor: water or plants
    cmp w9, w10
    ccmp w9, w24, #4, le
    b.gt 8f
    add w24, w10, #2                ; from top + 1 down
6:  bl Lstate
    ldrb w9, [x0, #ST_FLUID]
    cbnz w9, 8f
    mov w0, w28
    adrp x28, _bx@GOTPAGE           ; what _bx_facefull works on
    ldr x28, [x28, _bx@GOTPAGEOFF]
    mov w1, #1                      ; up
    bl _bx_facefull
    cbnz w0, 7f
    sub w24, w24, #1
    cmp w24, w25
    b.ge 6b
8:  mov w0, #0
    LEAVE
7:  add w1, w24, #1
    mov w0, #1
    LEAVE
; Lstate(x21, w22, w24 y, w23) -> x0 ST*, w28 the state
Lstate:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x21
    mov w1, w22
    mov w2, w24
    mov w3, w23
    bl _lvl_get
    mov w28, w0
    bl _st_rec
    ldp x29, x30, [sp], #16
    ret
