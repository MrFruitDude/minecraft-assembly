; Nether portals: where they lead, how the one on the other side is found or built, and where one arrives in it. And the End's
; portals for the player: the way in, the way out and the platform (built by endportal.s).
; Main thread. Works on the blocks of LVL* only; portal.inc has PT and RC. docs/PARITY-dimension.md has the rest.
;   _port_rect(LVL*, const i32 pos[3], RC *out) -> w0 1, or 0: no Nether portal there
;   _port_plan(LVL*, const i32 entry[3], const f64 at[3], PT *out, w4 1 keeps the place across the portal (items, arrows; not living
;       things, boats and minecarts), s0 width, s1 height) -> 0, or -1: the pack has no such dimension. In the dimension he leaves.
;   _port_near(const PT*, const i64 *list, w2 n, i32 out[3]) -> w0 1 the portal block to go to, 0 none is near enough. The list has
;       positions as blk.inc packs them, in the order the chunks give them, and none outside the dimension's height.
;   _port_build(LVL*, const PT*, RC *out) -> w0 1 a new portal stands, 0 it cannot. The chunks within 18 blocks are there.
;   _port_place(LVL*, const PT*, const RC*, f64 at[3]) -> s0 what his yaw turns by: 0 or 90
;   _port_tick(PL*): once a tick for the player of an own world, after he has moved: how long he stands in a portal, and _dim_go
;       (DTK_PORTAL) when it is long enough.
;   _port_centre(f64 out[3]): in the dimension he goes to, before _stream_init: the saved portal he will come out of, or where one will
;       be built. Reads up to 361 chunks from disk.
;   _port_arrive(PL*) -> w0 1 he stands in the portal, which is built if there was none; 0 not all its chunks are lit yet; 2 his bed or
;       anchor is gone, he has to go on to the world's spawn: _port_onward(PL*) -> 0 a _dim_go for that is under way, -1 not
;   _port_eo(LVL*) -> EO* for the calls of endportal.s in that level
;   _port_endplan(PT*, w1 dimension): the way of a thing through an End portal, without its size
;   _port_cool: i32 ticks until a portal takes him again. _port_forget(): he stands in none. For another world or life.
;   _port_may(w0 dimension) -> 1 when the game rules let anybody go there through a portal (ServerLevel.isAllowedToEnterPortal)
;   _port_border: f64 lowest x, z and highest x, z of the world border
; Rules, below reference/horizon/crates: horizon-world/src/level/portal_travel.rs, horizon-core/src/geometry/shape.rs,
; horizon-client/src/game/blocks/nether_portal.rs, game/world/end.rs, game/world/server_travel.rs, src/end_gateway.rs.
.include "blk.inc"
.include "portal.inc"
.include "endportal.inc"
.include "sound.inc"
.include "ui.inc"

.set LIMIT, 21                  ; a portal's largest width and height
.set SPAN, 2*LIMIT+1
.set RADIUS, 16                 ; columns a new portal is tried in
.section __DATA,__data
.p2align 3
.globl _port_border
_port_border: .double -29999984.0, -29999984.0, 29999984.0, 29999984.0
.section __TEXT,__literal8,8byte_literals
.p2align 3
Lmargin: .quad 0x3ee4f8b580000000       ; 1.0e-5 as a float
Leps7:  .double 1.0e-7
Leps6:  .double 1.0e-6
.text
.macro LDC r, s
    adrp x16, \s@PAGE
    ldr \r, [x16, \s@PAGEOFF]
.endm

; ---------------------------------------------------------------- the rectangle (BlockUtil.getLargestRectangleAround)

; lim(x0 P, w1 direction, w2 most) -> w0 how many blocks from there on are w21
Llim:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x22, x23, [sp, #16]
    stp x24, x25, [sp, #32]
    mov x22, x0
    ldr x23, [x28, w1, uxtw #3]
    mov w24, w2
    mov w25, #0
1:  cmp w25, w24
    b.ge 2f
    add x22, x22, x23
    GET x22
    cmp w0, w21
    b.ne 2f
    add w25, w25, #1
    b 1b
2:  mov w0, w25
    ldp x22, x23, [sp, #16]
    ldp x24, x25, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

.set R_BEST, 0                  ; i32 first column, row, width, height
.set R_NEG, 16                  ; u32 direction towards the first column
.set R_P, 24                    ; P
.set R_LO, 32                   ; i32[SPAN] blocks below and above the middle row, by column
.set R_HI, 208
.set R_COL, 384                 ; i32[SPAN] height of each column from the row that is tried
.set R_STK, 560
.set R_SIZE, 736
FN _port_rect
    BXENTER R_SIZE
    mov x19, x2
    ldp w9, w10, [x1]
    ldr w11, [x1, #8]
    PK x20, w9, w10, w11
    GET x20
    mov w21, w0
    BNEB w21, nether_portal, 90f
    GP w21, axis
    cmp w0, #0
    cset w9, eq
    str w9, [x19, #RC_AXIS]
    mov w10, #DW
    mov w11, #DN
    csel w9, w10, w11, eq
    str w9, [sp, #R_NEG]
    mov x0, x20
    mov w1, w9
    mov w2, #LIMIT
    bl Llim
    mov w22, w0                     ; columns before the middle one
    mov x0, x20
    ldr w1, [sp, #R_NEG]
    eor w1, w1, #1
    mov w2, #LIMIT
    bl Llim
    mov w23, w0                     ; and after it
.macro COLUMN p, i, most_lo, most_hi
    str \p, [sp, #R_P]
    mov x0, \p
    mov w1, #DD
    mov w2, \most_lo
    bl Llim
    add x9, sp, #R_LO
    str w0, [x9, \i, uxtw #2]
    ldr x0, [sp, #R_P]
    mov w1, #DU
    mov w2, \most_hi
    bl Llim
    add x9, sp, #R_HI
    str w0, [x9, \i, uxtw #2]
.endm
    COLUMN x20, w22, #LIMIT, #LIMIT
    ; outwards, no higher and no lower than the column before
    mov w24, #0
1:  cmp w24, w22
    b.ge 2f
    sub w25, w22, w24
    add x9, sp, #R_LO
    ldr w26, [x9, w25, uxtw #2]
    add x9, sp, #R_HI
    ldr w27, [x9, w25, uxtw #2]
    sub w25, w25, #1
    add w24, w24, #1
    ldr w1, [sp, #R_NEG]
    bl Lstepn
    COLUMN x0, w25, w26, w27
    b 1b
2:  mov w24, #0
3:  cmp w24, w23
    b.ge 4f
    add w25, w22, w24
    add x9, sp, #R_LO
    ldr w26, [x9, w25, uxtw #2]
    add x9, sp, #R_HI
    ldr w27, [x9, w25, uxtw #2]
    add w25, w25, #1
    add w24, w24, #1
    ldr w1, [sp, #R_NEG]
    eor w1, w1, #1
    bl Lstepn
    COLUMN x0, w25, w26, w27
    b 3b
4:  add x9, sp, #R_LO
    ldr w24, [x9, w22, uxtw #2]     ; row of the middle
    add w23, w22, w23
    add w23, w23, #1                ; columns
    stp xzr, xzr, [sp, #R_BEST]
    mov w25, w24
5:  mov w9, #0
    add x10, sp, #R_LO
    add x11, sp, #R_HI
    add x12, sp, #R_COL
6:  ldr w13, [x10, w9, uxtw #2]
    ldr w14, [x11, w9, uxtw #2]
    sub w13, w24, w13
    add w14, w24, w14
    sub w15, w14, w25
    add w15, w15, #1
    cmp w25, w13
    ccmp w25, w14, #0, ge
    csel w15, w15, wzr, le
    str w15, [x12, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, w23
    b.lo 6b
    add x0, sp, #R_COL
    mov w1, w23
    add x2, sp, #R_STK
    bl Lwidest
    sub w1, w1, w0
    add w1, w1, #1                  ; its width
    ldp w9, w10, [sp, #R_BEST+8]
    mul w9, w9, w10
    mul w10, w1, w2
    cmp w10, w9
    b.le 7f
    stp w0, w25, [sp, #R_BEST]
    stp w1, w2, [sp, #R_BEST+8]
7:  subs w25, w25, #1
    b.ge 5b
    ldp w2, w9, [sp, #R_BEST]
    sub w2, w2, w22
    ldr w1, [sp, #R_NEG]
    eor w1, w1, #1
    mov x0, x20
    bl Lstep
    ldr w9, [sp, #R_BEST+4]
    sub w9, w9, w24
    add x0, x0, w9, sxtw            ; up is 1 in a P
    UNP x0
    stp w1, w2, [x19, #RC_POS]
    str w3, [x19, #RC_POS+8]
    ldr x9, [sp, #R_BEST+8]
    str x9, [x19, #RC_W]            ; and RC_H
    mov w0, #1
    LEAVE
90: mov w0, #0
    LEAVE

; stepn(w1 direction, w24 n) -> x0 the middle x20 moved. step(x0 P, w1, w2 n). Leaf, x16
Lstepn:
    mov x0, x20
    mov w2, w24
Lstep:
    ldr x16, [x28, w1, uxtw #3]
    sxtw x2, w2
    madd x0, x16, x2, x0
    ret

; widest(const i32 columns[], w1 n, i32 *stack) -> w0 first, w1 last column and w2 height of the largest run. Leaf
; (BlockUtil.getMaxRectangleLocation)
Lwidest:
    mov w9, #0                      ; best: start, end, height
    mov w10, #0
    mov w11, #0
    str wzr, [x2]
    mov w12, #1                     ; on the stack
    mov w13, #1                     ; column
1:  mov w14, #0
    cmp w13, w1
    b.eq 2f
    ldr w14, [x0, w13, uxtw #2]
2:  cbz w12, 5f
    sub w15, w12, #1
    ldr w16, [x2, w15, uxtw #2]
    ldr w16, [x0, w16, uxtw #2]
    cmp w14, w16
    b.ge 5f
    mov w12, w15
    mov w17, #0
    cbz w12, 3f
    sub w15, w12, #1
    ldr w17, [x2, w15, uxtw #2]
    add w17, w17, #1
3:  sub w3, w13, w17
    mul w3, w3, w16
    sub w4, w10, w9
    mul w4, w4, w11
    cmp w3, w4
    b.le 2b
    mov w10, w13
    mov w9, w17
    mov w11, w16
    b 2b
5:  str w13, [x2, w12, uxtw #2]     ; an empty stack takes it as well
    add w12, w12, #1
    add w13, w13, #1
    cmp w13, w1
    b.le 1b
    mov w0, w9
    sub w1, w10, #1
    mov w2, w11
    ret

; ---------------------------------------------------------------- the way (Game.portal_plan_in)

; clampb(d0 x, d1 y, d2 z) -> w0, w1, w2 the block, x and z inside the border. Leaf (WorldBorder.clampToBounds)
Lclampb:
    ADR x16, _port_border
    ldp d3, d4, [x16]
    ldp d5, d6, [x16, #16]
    LDC d7, Lmargin
    fsub d5, d5, d7
    fsub d6, d6, d7
    fcmp d0, d5
    fcsel d5, d5, d0, gt
    fcmp d0, d3
    fcsel d0, d3, d5, mi
    fcmp d2, d6
    fcsel d6, d6, d2, gt
    fcmp d2, d4
    fcsel d2, d4, d6, mi
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    ret

.set P_RC, 0
.set P_LVL, 32
FN _port_plan
    ENTER (P_LVL+LVL_SIZE)
    mov x19, x0
    mov x20, x2
    mov x21, x3
    mov w22, w4
    fmov s8, s0
    fmov s9, s1
    stp s0, s1, [x21, #PT_W]
    str wzr, [x21, #PT_FLAGS]
    ldr w9, [x19, #LVL_DIM]
    cmp w9, #1
    cset w9, ne                     ; out of the Nether to the overworld, from anywhere else to the Nether
    str w9, [x21, #PT_DIM]
    mov w10, #1
    str w10, [x21, #PT_AXIS]
    MOV64 x10, 0x3fe0000000000000   ; 0.5
    stp x10, xzr, [x21, #PT_OFF]
    str xzr, [x21, #PT_OFF+16]
    add x2, sp, #P_RC
    bl _port_rect
    cbz w0, 3f
    ldr w9, [sp, #P_RC+RC_AXIS]
    str w9, [x21, #PT_AXIS]
    fcvt d8, s8
    fcvt d9, s9
    ldp d10, d11, [x20]
    ldr d12, [x20, #16]
    ldp w10, w11, [sp, #P_RC]
    ldr w12, [sp, #P_RC+8]
    scvtf d13, w10                  ; its corner
    scvtf d14, w11
    scvtf d15, w12
    cbnz w9, 1f                     ; d10, d13 along the axis, d12, d15 across it
    fmov d0, d10
    fmov d10, d12
    fmov d12, d0
    fmov d0, d13
    fmov d13, d15
    fmov d15, d0
1:  ldp w10, w11, [sp, #P_RC+RC_W]
    fmov d4, #1.0
    movi d5, #0
    fmov d1, #0.5
    scvtf d0, w10
    fsub d0, d0, d8                 ; room
    fcmp d0, #0.0
    b.le 2f
    fmov d2, #2.0
    fdiv d2, d8, d2
    fadd d2, d13, d2
    fsub d1, d10, d2
    fdiv d1, d1, d0
    fcmp d1, #0.0
    fcsel d1, d5, d1, mi
    fcmp d1, d4
    fcsel d1, d4, d1, gt
2:  str d1, [x21, #PT_OFF]
    fmov d1, d5
    scvtf d0, w11
    fsub d0, d0, d9
    fcmp d0, #0.0
    b.le 4f
    fsub d1, d11, d14
    fdiv d1, d1, d0
    fcmp d1, #0.0
    fcsel d1, d5, d1, mi
    fcmp d1, d4
    fcsel d1, d4, d1, gt
4:  str d1, [x21, #PT_OFF+8]
    cbz w22, 3f
    fmov d0, #0.5
    fadd d0, d15, d0
    fsub d0, d12, d0
    str d0, [x21, #PT_OFF+16]
3:  ; DimensionType.getTeleportationScale
    add x0, sp, #P_LVL
    ldr w1, [x21, #PT_DIM]
    bl _dim_set
    cbnz w0, 9f
    ldr d3, [x19, #LVL_SCALE]
    ldr d4, [sp, #P_LVL+LVL_SCALE]
    fdiv d3, d3, d4
    ldp d0, d1, [x20]
    ldr d2, [x20, #16]
    fmul d0, d0, d3
    fmul d2, d2, d3
    bl Lclampb
    stp w0, w1, [x21, #PT_AT]
    str w2, [x21, #PT_AT+8]
    mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- the nearest one (PortalForcer.findClosestPortalPosition)

; inside(w1 x, w3 z) -> flags: ne inside the border. Clobbers w16, x17, d16-d19. (WorldBorder.isWithinBounds(BlockPos))
Linside:
    ADR x17, _port_border
    scvtf d16, w1
    scvtf d17, w3
    ldp d18, d19, [x17]
    fcmp d16, d18
    cset w16, ge
    fcmp d17, d19
    csel w16, w16, wzr, ge
    ldp d18, d19, [x17, #16]
    fcmp d16, d18
    csel w16, w16, wzr, mi
    fcmp d17, d19
    csel w16, w16, wzr, mi
    cmp w16, #0
    ret

; Of two that are equally near and equally high, the chunk that comes first (z, then x) wins; in one section the one Java's hash
; set gives first. Bins that Java turns into trees (eight portal blocks with one hash) are not followed.
FN _port_near
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    ldr w9, [x19, #PT_DIM]
    mov w10, #128
    mov w11, #16
    cmp w9, #1
    csel w23, w11, w10, eq
    mov x24, #0                     ; the best and its distance
    mov x25, #-1
    mov w26, #0
1:  cmp w26, w21
    b.hs 8f
    ldr x27, [x20, x26, lsl #3]
    add w26, w26, #1
    UNP x27
    ldp w4, w5, [x19, #PT_AT]
    ldr w6, [x19, #PT_AT+8]
    subs w4, w1, w4
    cneg w7, w4, mi
    cmp w7, w23
    b.gt 1b
    subs w6, w3, w6
    cneg w7, w6, mi
    cmp w7, w23
    b.gt 1b
    sub w5, w2, w5
    bl Linside
    b.eq 1b
    smull x7, w4, w4
    smaddl x7, w5, w5, x7
    smaddl x7, w6, w6, x7
    cmp x7, x25                     ; none: the largest there is
    b.lo 7f
    b.ne 1b
    and w9, w24, #0xfff             ; their heights
    and w10, w27, #0xfff
    cmp w10, w9
    b.lo 7f
    b.ne 1b
    ubfx x9, x24, #16, #22          ; the chunks: z, then x
    ubfx x10, x27, #16, #22
    cmp x10, x9
    b.lo 7f
    b.ne 1b
    asr x9, x24, #42
    asr x10, x27, #42
    cmp x10, x9
    b.lt 7f
    b.ne 1b
    mov x0, x27
    bl Lbucket
    mov w28, w0
    mov x0, x24
    bl Lbucket
    cmp w28, w0
    b.hs 1b                         ; equal: the first one in stays
7:  mov x24, x27
    mov x25, x7
    b 1b
8:  mov w0, #0
    cbz x24, 9f
    UNP x24
    stp w1, w2, [x22]
    str w3, [x22, #8]
    mov w0, #1
9:  LEAVE

; bucket(x0 P) -> w0 where java.util.HashMap keeps it among the portal blocks of its section (list x20, n w21). Leaf
Lbucket:
    mov x9, #15                     ; what is not the section: the low bits of y, z and x
    orr x9, x9, x9, lsl #12
    orr x9, x9, #0x3c000000000
    bic x11, x0, x9
    mov w12, #0
    mov w13, #0
1:  cmp w12, w21
    b.hs 2f
    ldr x14, [x20, x12, lsl #3]
    add w12, w12, #1
    bic x14, x14, x9
    cmp x14, x11
    cinc w13, w13, eq
    b 1b
2:  mov w12, #16
3:  add w14, w12, w12, lsl #1
    cmp w13, w14, lsr #2
    b.ls 4f
    lsl w12, w12, #1
    b 3b
4:  UNP x0
    mov w9, #31
    madd w2, w3, w9, w2             ; Vec3i.hashCode
    madd w1, w2, w9, w1
    eor w1, w1, w1, lsr #16
    sub w12, w12, #1
    and w0, w1, w12
    ret

; ---------------------------------------------------------------- a new one (PortalForcer.createPortal)
.set B_AT, 0                    ; P of the place asked for
.set B_FULLP, 8                 ; P and squared distance of the best place with room on both sides, and without
.set B_FULLD, 16
.set B_PARTP, 24
.set B_PARTD, 32
.set B_MINY, 40                 ; i32 lowest block, highest one a portal may use
.set B_TOP, 44
.set B_ALONG, 48                ; i64 one block along the portal, and across it
.set B_SIDE, 56
.set B_OBS, 64                  ; u32 states obsidian, air, portal
.set B_AIR, 68
.set B_PORTAL, 72
.set B_DIR, 76                  ; u32
.set B_OUT, 80
.set B_PT, 88
.set B_SIZE, 96

; free(x0 P) -> w0 1: a portal may take the place of the block (canPortalReplaceBlock)
Lfree:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _bx_get
    mov w5, w0
    FLGS w6, w5
    FLU w7, w5
    tst w6, #SF_REPLACEABLE
    cset w0, ne
    cmp w7, #0
    csel w0, w0, wzr, eq
    ldp x29, x30, [sp], #16
    ret

; host(x0 P, w1 -1..1 blocks to the side) -> w0 1: ground under it and room for a frame (canHostFrame). x19 the B_
Lhost:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    stp x22, x23, [sp, #32]
    ldp x9, x10, [x19, #B_ALONG]
    sxtw x1, w1
    madd x0, x10, x1, x0
    sub x20, x0, x9
    mov w21, #4
1:  sub x0, x20, #1
    bl _bx_get
    mov w5, w0
    FLGS w6, w5
    tst w6, #SF_LEGACYSOLID
    b.eq 8f
    mov x22, x20
    mov w23, #4
2:  mov x0, x22
    bl Lfree
    cbz w0, 8f
    add x22, x22, #1
    subs w23, w23, #1
    b.ne 2b
    ldr x9, [x19, #B_ALONG]
    add x20, x20, x9
    subs w21, w21, #1
    b.ne 1b
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x20, x21, [sp, #16]
    ldp x22, x23, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; column(x0 P): the places in the column of P. x19 the B_
Lcolumn:
    PRO
    and x9, x0, #0xfff
    sub x20, x0, x9
    add x20, x20, #2048                 ; P at height 0
    UNP x0
    mov w24, w1
    mov w25, w3
    bl Linside
    b.eq Lret
    ldr x9, [x19, #B_ALONG]
    add x0, x20, x9
    UNP x0
    bl Linside
    b.eq Lret
    ldr x0, [x28, #BX_LVL]
    mov w1, w24
    mov w2, w25
    bl _lvl_height
    ldp w22, w23, [x19, #B_MINY]
    cmp w0, w22                         ; the room of the store may begin lower
    csel w21, w0, w22, gt
    cmp w21, w23
    csel w21, w21, w23, lt
1:  cmp w21, w22
    b.lt Lret
    add x0, x20, w21, sxtw
    bl Lfree
    cbz w0, 7f
    mov w24, w21                        ; the highest free block
2:  cmp w21, w22
    b.le 3f
    add x0, x20, w21, sxtw
    sub x0, x0, #1
    bl Lfree
    cbz w0, 3f
    sub w21, w21, #1
    b 2b
3:  add w9, w21, #4
    cmp w9, w23
    b.gt 7f
    sub w9, w24, w21                    ; one or two free blocks are no room
    sub w9, w9, #1
    cmp w9, #1
    b.ls 7f
    add x25, x20, w21, sxtw
    mov x0, x25
    mov w1, #0
    bl Lhost
    cbz w0, 7f
    ldr x0, [x19, #B_AT]
    mov x1, x25
    bl Ldist
    mov x26, x0
    mov x0, x25
    mov w1, #-1
    bl Lhost
    cbz w0, 5f
    mov x0, x25
    mov w1, #1
    bl Lhost
    cbz w0, 5f
    ldr x9, [x19, #B_FULLD]
    cmp x9, x26
    b.ls 5f
    stp x25, x26, [x19, #B_FULLP]
5:  ldr x9, [x19, #B_FULLP]
    cbnz x9, 7f
    ldr x9, [x19, #B_PARTD]
    cmp x9, x26
    b.ls 7f
    stp x25, x26, [x19, #B_PARTP]
7:  sub w21, w21, #1
    b 1b

; dist(x0 P, x1 P) -> x0 the square of their distance. Leaf
Ldist:
    mov x4, x1
    UNP x0
    mov w5, w1
    mov w6, w2
    mov w7, w3
    UNP x4
    sub w5, w5, w1
    sub w6, w6, w2
    sub w7, w7, w3
    smull x0, w5, w5
    smaddl x0, w6, w6, x0
    smaddl x0, w7, w7, x0
    ret

; put(x0 P, w1 state, w2 UPD_*)
.macro PUT p, field, flags
    mov x0, \p
    ldr w1, [x19, #\field]
    mov w2, #\flags
    bl _bx_set
.endm
FN _port_build
    BXENTER B_SIZE
    mov x19, sp
    stp x2, x1, [x19, #B_OUT]
    ldp w9, w10, [x1, #PT_AT]
    ldr w11, [x1, #PT_AT+8]
    PK x20, w9, w10, w11
    mov x9, #-1
    stp x20, xzr, [x19, #B_AT]
    stp x9, xzr, [x19, #B_FULLD]
    str x9, [x19, #B_PARTD]
    ldp w9, w10, [x0, #LVL_DMINY]
    ldr w11, [x0, #LVL_LOGICAL]
    cmp w10, w11
    csel w10, w10, w11, lt
    add w10, w10, w9
    sub w10, w10, #1
    stp w9, w10, [x19, #B_MINY]
    ldr w9, [x1, #PT_AXIS]
    cmp w9, #0
    mov w10, #DE
    mov w11, #DS
    csel w21, w10, w11, ne
    str w21, [x19, #B_DIR]
    CW w22, w21
    ldr x9, [x28, w21, uxtw #3]
    ldr x10, [x28, w22, uxtw #3]
    stp x9, x10, [x19, #B_ALONG]
    mov w9, #2
    csel w23, wzr, w9, ne
    DEFN w9, obsidian
    ldr w10, [x28, #BX_AIRST]
    stp w9, w10, [x19, #B_OBS]
    DEFN w24, nether_portal
    SP w24, axis, w23
    str w24, [x19, #B_PORTAL]
    ; BlockPos.spiralAround(place, 16, east, south)
    ldr x9, [x28, #DS*8]
    add x20, x20, x9
    mov w21, #-1                        ; leg, its length, blocks done of it
    mov w22, #0
    mov w23, #0
1:  add w9, w21, #4
    and w9, w9, #3
    ADR x10, Lspiral
    ldrb w9, [x10, w9, uxtw]
    ldr x9, [x28, w9, uxtw #3]
    add x20, x20, x9
    cmp w23, w22
    b.lt 2f
    cmp w21, #4*RADIUS
    b.ge 3f
    add w21, w21, #1
    mov w23, #0
    lsr w22, w21, #1
    add w22, w22, #1
2:  add w23, w23, #1
    mov x0, x20
    bl Lcolumn
    b 1b
3:  ldr x20, [x19, #B_FULLP]
    cbnz x20, 6f
    ldr x20, [x19, #B_PARTP]
    cbnz x20, 6f
    ; no room anywhere: a platform with air above it
    ldp w9, w10, [x19, #B_MINY]
    add w9, w9, #1
    mov w11, #70
    cmp w9, w11
    csel w9, w9, w11, gt
    sub w10, w10, #9
    cmp w10, w9
    b.lt 90f
    ldr x4, [x19, #B_AT]
    ldr x5, [x19, #B_ALONG]
    UNP x4
    mov w6, w2
    sub x4, x4, x5
    UNP x4
    cmp w6, w10
    csel w6, w6, w10, lt
    cmp w6, w9
    csel w6, w6, w9, gt
    scvtf d0, w1
    scvtf d1, w6
    scvtf d2, w3
    bl Lclampb
    PK x20, w0, w1, w2
    mov w21, #-1
4:  mov w22, #0
5:  ldp x9, x10, [x19, #B_ALONG]
    sxtw x11, w21
    madd x24, x10, x11, x20
    sxtw x11, w22
    madd x24, x9, x11, x24
    sub x0, x24, #1
    PUT x0, B_OBS, 3
.irp h, 0, 1, 2
    add x0, x24, #\h
    PUT x0, B_AIR, 3
.endr
    add w22, w22, #1
    cmp w22, #2
    b.lo 5b
    add w21, w21, #1
    cmp w21, #1
    b.le 4b
6:  mov w25, #0                         ; the frame, the portal, then a look whether both are there
7:  mov w21, #-1
8:  ldr x9, [x19, #B_ALONG]
    sxtw x11, w21
    madd x24, x9, x11, x20
    sub x24, x24, #1
    mov w22, #-1
9:  add w9, w21, #1                     ; the rim: -1 or 2 along, -1 or 3 up
    add w10, w22, #1
    cmp w9, #0
    ccmp w9, #3, #4, ne
    ccmp w10, #0, #4, ne
    ccmp w10, #4, #4, ne
    cset w23, eq
    cmp w25, #1
    b.eq 10f
    b.hi 11f
    cbz w23, 12f
    PUT x24, B_OBS, 3
    b 12f
10: cbnz w23, 12f
    PUT x24, B_PORTAL, 18
    b 12f
11: GET x24
    ldr w9, [x19, #B_OBS]
    ldr w10, [x19, #B_PORTAL]
    cmp w23, #0
    csel w9, w9, w10, ne
    cmp w0, w9
    b.ne 90f
12: add x24, x24, #1
    add w22, w22, #1
    cmp w22, #3
    b.le 9b
    add w21, w21, #1
    cmp w21, #2
    b.le 8b
    add w25, w25, #1
    cmp w25, #2
    b.ls 7b
    ldp x21, x22, [x19, #B_OUT]
    UNP x20
    stp w1, w2, [x21, #RC_POS]
    mov w9, #2
    stp w3, w9, [x21, #RC_POS+8]
    mov w9, #3
    ldr w10, [x22, #PT_AXIS]
    stp w9, w10, [x21, #RC_H]
    mov w0, #1
    LEAVE
90: mov w0, #0
    LEAVE
Lspiral: .byte DE, DS, DW, DN
.p2align 2
EXITS


; ---------------------------------------------------------------- the player's trip
.globl _port_cool
.zerofill __DATA,__common,_port_cool,4,2
.zerofill __DATA,__bss,pc_on,4,2                ; u32 he is or was just now in one: the rest counts
.zerofill __DATA,__bss,pc_in,4,2                ; u32 now
.zerofill __DATA,__bss,pc_time,4,2              ; i32
.zerofill __DATA,__bss,pc_entry,12,2            ; i32[3]
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _port_seat
_port_seat:
    .quad _port_cool, 4
    .quad pc_on, 4
    .quad pc_in, 4
    .quad pc_time, 4
    .quad pc_entry, 12
    .quad 0
.text
.zerofill __DATA,__bss,trip,PT_SIZE,3           ; the way he is on
.zerofill __DATA,__bss,trip_found,16,2          ; i32[3], u32 a saved one is there
.zerofill __DATA,__bss,trip_list,8*PT_MAXLIST,3
.zerofill __DATA,__bss,rules_at,16,2            ; i32[3] _rule_find, u32 done
.zerofill __DATA,__bss,snd_travel,4,2           ; its event + 1

.set PLAYER_DELAY, 10
FN _port_forget
    ADR x9, _port_cool
    str wzr, [x9]
    ADR x9, pc_on
    str wzr, [x9]
    ret

; standsin(x0 PL, x1 i32 out[3]) -> w0 1: his box is in a portal, at this block of it (server_travel.rs nether_portal_inside)
Lstandsin:
    ENTER 16
    mov x19, x0
    mov x20, x1
    LDC d7, Lwide
    LDC d6, Leps5
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fsub d3, d0, d7
    fadd d4, d0, d7
    fcvtms w21, d3
    fcvtms w22, d4
    fsub d3, d2, d7
    fadd d4, d2, d7
    fcvtms w25, d3
    fcvtms w26, d4
    fadd d3, d1, d6
    fcvtms w23, d3
    PLHEIGHT s4, x19
    fcvt d4, s4
    fadd d4, d1, d4
    fsub d4, d4, d6
    fcvtms w24, d4
    str w25, [sp]
1:  mov w27, w23
2:  ldr w25, [sp]
3:  ADR x0, _lvl_main
    mov w1, w21
    mov w2, w27
    mov w3, w25
    bl _lvl_get
    cbz w0, 4f
    adrp x28, _bx@PAGE
    add x28, x28, _bx@PAGEOFF
    mov w5, w0
    BNEB w5, nether_portal, 4f
    stp w21, w27, [x20]
    str w25, [x20, #8]
    mov w0, #1
    LEAVE
4:  add w25, w25, #1
    cmp w25, w26
    b.le 3b
    add w27, w27, #1
    cmp w27, w24
    b.le 2b
    add w21, w21, #1
    cmp w21, w22
    b.le 1b
    mov w0, #0
    LEAVE

; rule(w0 0 creative delay, 1 the others' delay, 2 the Nether may be entered) -> w0 its value
Lrule:
    ENTER
    mov w19, w0
    ADR x20, rules_at
    ldr w9, [x20, #12]
    cbnz w9, 1f
.irp n, players_nether_portal_creative_delay, players_nether_portal_default_delay, allow_entering_nether_using_portals
    CSTR x0, "\n"
    bl _rule_find
    str w0, [x20], #4
.endr
    mov w9, #1
    str w9, [x20], #-12
1:  ldr w9, [x20, w19, uxtw #2]
    ADR x10, _sv_rules
    ldr w0, [x10, w9, uxtw #2]
    LEAVE

FN _port_may
    cmp w0, #1
    mov w0, #2
    b.eq Lrule
    mov w0, #1
    ret

; Entity.handlePortal of the player (server_travel.rs handle_server_portal, nether_portal.rs PortalState)
FN _port_tick
    ENTER DT_SIZE+16
    mov x19, x0
    ADR x9, _rm_active                  ; a server does this itself
    ldr w9, [x9]
    cbnz w9, 9f
    ADR x21, _port_cool
    ADR x22, pc_on
    ADR x23, pc_in
    ADR x24, pc_time
    ADR x25, pc_entry
    ADR x9, _bg_sleeping
    ldr w26, [x9]
    ldr w9, [x19, #PL_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 9f
    ADR x9, _sv_dead
    ldr w9, [x9]
    cbz w9, 12f
    bl _port_forget                     ; who lives again is somebody new
    LEAVE
12: ADR x9, _veh_ride                   ; his boat takes him along
    ldr w9, [x9]
    cbnz w9, 2f
    mov x0, x19                         ; an End portal takes him at once
    bl Lendinside
    cbz w0, 13f
    ADR x9, _lvl_main                   ; out of the End the poem comes first, however short he has been there, and the time he has
    ldr w9, [x9, #LVL_DIM]              ; to wait stays as it is: closed meanwhile, he goes home when the world is opened again
    cmp w9, #2
    b.ne 16f
    mov x0, x19
    GOT x16, _win_exit
    blr x16
    cbnz w0, 9f
16: ldr w9, [x21]
    mov w10, #PLAYER_DELAY              ; again and again while he is in it, and when it does not take him
    str w10, [x21]
    cbnz w9, 9f
    mov x0, x19
    bl Lendgo
    LEAVE
13: cbnz w26, 2f
    mov x0, x19                         ; so does a gateway, which then rests
    add x1, sp, #DT_SIZE
    GOT x16, _gw_touch
    blr x16
    cbz w0, 14f
    ldr w9, [x21]
    mov w10, #PLAYER_DELAY
    str w10, [x21]
    cbnz w9, 9f
    mov x0, x19
    add x1, sp, #DT_SIZE
    mov w2, #0
    GOT x16, _gw_start
    blr x16
    LEAVE
14: mov x0, x19
    add x1, sp, #DT_SIZE
    bl Lstandsin
    cbz w0, 2f
    mov x0, x19                         ; a wormhole's mouth: he goes through it himself
    GOT x16, _wh_holds
    blr x16
    cbz w0, 15f
    mov w9, #PLAYER_DELAY               ; but he does stand in it: saved here he stays here when the world is opened, before the mouth is there
    str w9, [x21]
    b 2f
15:
    ; setAsInsidePortal
    ldr w9, [x21]
    cmp w9, #0
    b.le 1f
    mov w9, #PLAYER_DELAY
    str w9, [x21]
    b 2f
1:  bl _ui_top                          ; a chest or the inventory closes (Screen.isAllowedInPortal)
    cmp w0, #SC_CONTAINER
    ccmp w0, #SC_CREATIVE, #4, ne
    b.ne 10f
    bl _ui_back
10: ldr w9, [x22]
    cbnz w9, 11f
    str wzr, [x24]
    str wzr, [x23]
11: ldr w9, [x23]
    cbnz w9, 2f
    ldr x9, [sp, #DT_SIZE]
    ldr w10, [sp, #DT_SIZE+8]
    str x9, [x25]
    str w10, [x25, #8]
    mov w9, #1
    str w9, [x22]
    str w9, [x23]
2:  ldr w9, [x21]                       ; handlePortal
    cmp w9, #0
    b.le 3f
    sub w9, w9, #1
    str w9, [x21]
3:  ldr w9, [x22]
    cbz w9, 9f
    ldr w9, [x23]
    ldr w20, [x24]
    str wzr, [x23]
    cbnz w9, 5f
    subs w20, w20, #4                   ; he has left it
    csel w20, w20, wzr, gt
    str w20, [x24]
    cbnz w20, 9f
4:  str wzr, [x22]
    b 9f
5:  cbnz w26, 55f
    ldr w9, [x19, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w0, ne
    bl Lrule
    cmp w0, #0
    csel w0, w0, wzr, gt
    add w9, w20, #1
    str w9, [x24]
    cmp w20, w0
    b.ge 6f
    b 9f
55: cbz w20, 4b
    b 9f
6:  mov w9, #PLAYER_DELAY
    str w9, [x21]
    ADR x0, _lvl_main
    mov x1, x25
    mov x2, x19
    ADR x20, trip
    mov x3, x20
    mov w4, #0
    ldr s0, Lw06
    ldr s1, Lh18
    ldr s2, Lh15
    ldr w9, [x19, #PL_FLAGS]
    tst w9, #PF_SNEAK
    fcsel s1, s2, s1, ne
    bl _port_plan
    cbnz w0, 9f
    ldr w9, [x20, #PT_DIM]
    cmp w9, #1
    b.ne 7f
    mov w0, #2
    bl Lrule
    cbz w0, 9f
7:  mov x0, x19
    bl Ltrip
9:  LEAVE

; trip(x0 PL*) -> w0 as _dim_go: he goes the way in trip
Ltrip:
    ENTER DT_SIZE
    mov x19, x0
    ADR x20, trip
    movi v0.2d, #0
    stp q0, q0, [sp]
    stp q0, q0, [sp, #32]
    ldr w9, [x20, #PT_DIM]
    mov w10, #DTK_PORTAL
    str w9, [sp, #DT_DIM]
    str w10, [sp, #DT_KIND]
    add x0, sp, #DT_POS
    add x1, x20, #PT_AT
    bl Lmiddle
    ldr x9, [x19, #PL_YAW]              ; and pitch
    str x9, [sp, #DT_YAW]
    mov x0, sp
    bl _dim_go
    LEAVE

; _port_gatetrip(w0 dimension, x1 PL*) -> w0 as _dim_go: a new beginning in the same dimension, around what _gw_dest says
FN _port_gatetrip
    ENTER
    ADR x20, trip
    movi v0.2d, #0
    stp q0, q0, [x20]
    stp q0, q0, [x20, #32]
    str w0, [x20, #PT_DIM]
    mov w9, #PTF_GATE
    str w9, [x20, #PT_FLAGS]
    mov x0, x1
    bl Ltrip
    LEAVE

; middle(x0 f64 out[3], x1 i32 block[3]): the middle of its floor. Leaf
Lmiddle:
    ldp w9, w10, [x1]
    ldr w11, [x1, #8]
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x0]
    str d2, [x0, #16]
    ret

FN _port_centre
    ENTER
    mov x19, x0
    ADR x20, trip
    ADR x21, trip_found
    ldr w9, [x20, #PT_FLAGS]
    tbz w9, #3, 2f                      ; PTF_GATE
    GOT x16, _gw_dest
    blr x16
    LEAVE
2:  tbz w9, #0, 1f
    str wzr, [x21, #12]
    add x1, x20, #PT_AT
    bl Lmiddle
    LEAVE
1:  ldp w1, w9, [x20, #PT_AT]
    ldr w2, [x20, #PT_AT+8]
    asr w1, w1, #4
    asr w2, w2, #4
    ldr w9, [x20, #PT_DIM]
    mov w3, #9                          ; radius / 16 + 1 chunks: 16 blocks in the Nether, 128 elsewhere
    mov w10, #2
    cmp w9, #1
    csel w3, w10, w3, eq
    CSTR x0, "minecraft:nether_portal"
    ADR x4, trip_list
    mov w5, #PT_MAXLIST
    bl _save_find
    mov w2, w0
    mov x0, x20
    ADR x1, trip_list
    mov x3, x21
    bl _port_near
    str w0, [x21, #12]
    add x1, x20, #PT_AT
    cmp w0, #0
    csel x1, x21, x1, ne
    mov x0, x19
    bl Lmiddle
    LEAVE

FN _port_arrive
    ENTER RC_SIZE+8
    mov x19, x0
    ADR x20, trip
    ADR x21, trip_found
    ldr w9, [x20, #PT_FLAGS]
    tbz w9, #3, 9f
    GOT x16, _gw_arrive
    blr x16
    cbz w0, 8f
    ADR x9, pc_on
    str wzr, [x9]
    ADR x9, _port_cool
    mov w10, #PLAYER_DELAY
    str w10, [x9]
    LEAVE
9:  ldr w9, [x21, #12]
    add x22, x20, #PT_AT
    cmp w9, #0
    csel x22, x21, x22, ne
    ldr w9, [x22]                       ; what is built or found, 21 blocks around, reaches no further than two chunks
    ldr w10, [x22, #8]
    asr w0, w9, #4
    asr w1, w10, #4
    mov w2, #-2
    mov w3, #2
    bl Laround
    cbz w0, 8f
    ldr w9, [x20, #PT_FLAGS]
    tbz w9, #0, 1f
    mov x0, x19
    bl Lendarrive
    cmp w0, #1
    b.eq 31f
    LEAVE
1:  ldr w9, [x21, #12]
    cbz w9, 3f
    ADR x0, _lvl_main
    mov x1, x21
    mov x2, sp
    bl _port_rect
    cbz w0, 3f
    mov x0, sp                          ; the ticket of a portal that was there: on all its chunks (getExitPortal)
    GOT x16, _tkt_rect
    blr x16
    mov w22, #0
    b 4f
3:  ADR x0, _lvl_main
    mov x1, x20
    mov x2, sp
    bl _port_build
    cbz w0, 5f                          ; no place for one: he is where it would be
    mov w22, #1
4:  ADR x0, _lvl_main
    mov x1, x20
    mov x2, sp
    add x3, x19, #PL_POS
    bl _port_place
    ldr s1, [x19, #PL_YAW]
    fadd s1, s1, s0
    str s1, [x19, #PL_YAW]
    cbz w22, 5f
31: add x0, x19, #PL_POS                ; of a new one, and in the End: where he arrives (PLACE_PORTAL_TICKET)
    GOT x16, _tkt_at
    blr x16
5:  ldp x9, x10, [x19, #PL_POS]
    ldr x11, [x19, #PL_POS+16]
    stp x9, x10, [x19, #PL_PREV]
    str x11, [x19, #PL_PREV+16]
    stp xzr, xzr, [x19, #PL_VEL]
    str xzr, [x19, #PL_VEL+16]
    str wzr, [x19, #PL_FALL]
    ADR x9, pc_on
    str wzr, [x9]
    ADR x9, _port_cool
    mov w10, #PLAYER_DELAY
    str w10, [x9]
    ADR x20, snd_travel                 ; level event 1032
    ldr w0, [x20]
    cbnz w0, 6f
    CSTR x0, "minecraft:block.portal.travel"
    bl _snd_find
    add w0, w0, #1
    str w0, [x20]
6:  subs w20, w0, #1
    b.lt 7f
    bl _vit_random
    bl _lr_float
    LDC s4, Lf04
    LDC s1, Lf08
    fmadd s4, s0, s4, s1
    mov w0, w20
    mov w1, #CAT_AMBIENT
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldr s3, [x19, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    fmov s3, #0.25
    bl _se_play
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
.p2align 2
Lw06: .float 0.6
Lh18: .float 1.8
Lh15: .float 1.5
.section __TEXT,__literal4,4byte_literals
.p2align 2
Lf04: .float 0.4
Lf08: .float 0.8
.section __TEXT,__literal8,8byte_literals
.p2align 3
Lwide: .double 0.29999000119209288      ; 0.6f / 2 - 1.0e-5
Leps5: .double 1.0e-5
.text

; ---------------------------------------------------------------- the End (EndPortalBlock). The exit portal itself is endfight.s'
.zerofill __DATA,__bss,ex_eo,EO_SIZE,3
.zerofill __DATA,__bss,ex_block,4,2             ; u32 state of end_portal, which has only one, + 1
.section __TEXT,__literal8,8byte_literals
.p2align 3
Lwide3: .quad 0x3fd3333340000000        ; 0.6f / 2
.text

; stands in where blkgame.s has no way to leave the anchor's charge alone
.globl _bg_respawn_keep
.weak_definition _bg_respawn_keep
.p2align 2
_bg_respawn_keep:
    mov w0, #0
    ret

; _port_around(w0 cx, w1 cz, w2 from, w3 to) -> w0 1: the chunks from..to around it, both ways, are lit
FN _port_around
Laround:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w21
1:  mov w24, w21
2:  add w0, w19, w23
    add w1, w20, w24
    bl _world_get_chunk
    cbz x0, 8f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.lt 8f
    add w24, w24, #1
    cmp w24, w22
    b.le 2b
    add w23, w23, #1
    cmp w23, w22
    b.le 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; eoset(LVL*, w1 x, w2 y, w3 z, w4 state, w5 EOF_*): EO_SET. No L label:
; its address is taken, and behind a weak definition that would lead into the function that replaces that one
eoset:
    BXENTER
    PK x19, w1, w2, w3
    mov w20, w4
    tbz w5, #0, 1f
    mov x0, x19
    mov w1, #1
    bl _bx_destroy
1:  mov x0, x19
    mov w1, w20
    mov w2, #3
    bl _bx_set
    LEAVE

FN _port_eo
    mov x9, x0
    ADR x0, ex_eo
    ADR x10, _lvl_get
    ADR x11, eoset
    stp x9, x10, [x0, #EO_CTX]
    stp x11, xzr, [x0, #EO_SET]
    ret

; endinside(x0 PL*) -> w0 1: his box meets an End portal, y 6/16 to 12/16 of its block (end_portals_inside)
Lendinside:
    ENTER 16
    LDC d7, Lwide3
    ldp d0, d8, [x0, #PL_POS]
    ldr d2, [x0, #PL_POS+16]
    PLHEIGHT s4, x0
    fcvt d9, s4
    fadd d9, d8, d9
    fsub d3, d0, d7
    fadd d4, d0, d7
    fcvtms w21, d3
    fcvtms w22, d4
    fsub d3, d2, d7
    fadd d4, d2, d7
    fcvtms w25, d3
    fcvtms w26, d4
    fcvtms w23, d8
    fcvtms w24, d9
    str w25, [sp]
    ADR x20, ex_block
    ldr w28, [x20]
    cbnz w28, 1f
    CSTR x0, "minecraft:end_portal"
    bl _st_find
    add w28, w0, #1
    str w28, [x20]
1:  mov w27, w23
2:  ldr w25, [sp]
3:  ADR x0, _lvl_main
    mov w1, w21
    mov w2, w27
    mov w3, w25
    bl _lvl_get
    add w0, w0, #1
    cmp w0, w28
    b.ne 4f
    scvtf d0, w27
    fmov d1, #0.75
    fadd d1, d0, d1
    fcmp d8, d1
    b.ge 4f
    fmov d1, #0.375
    fadd d1, d0, d1
    fcmp d9, d1
    b.le 4f
    mov w0, #1
    LEAVE
4:  add w25, w25, #1
    cmp w25, w26
    b.le 3b
    add w27, w27, #1
    cmp w27, w24
    b.le 2b
    add w21, w21, #1
    cmp w21, w22
    b.le 1b
    mov w0, #0
    LEAVE

; _port_endplan(PT*, w1 LVL_DIM it is in): the way of a thing through an End portal; PT_W and PT_H are left to the caller. Leaf
FN _port_endplan
    movi v0.2d, #0
    stp q0, q0, [x0]
    stp q0, q0, [x0, #32]
    mov x10, x0
    mov w9, #1
    str w9, [x10, #PT_AXIS]
    cmp w1, #2
    b.eq Lworldpt
    mov w9, #2
    str w9, [x10, #PT_DIM]
    mov w9, #100
    mov w11, #50                        ; END_SPAWN
    stp w9, w11, [x10, #PT_AT]
    mov w9, #(PTF_END | PTF_ENTRY)
    str w9, [x10, #PT_FLAGS]
    ret

; worldtrip(): trip leads to the world's spawn; worldpt(x10 PT*). Leaf
Lworldtrip:
    ADR x10, trip
Lworldpt:
    ADR x9, _save_ws
    ldr w11, [x9, #WS_HASSPAWN]
    ldp w12, w13, [x9, #WS_SPAWN]
    ldr w14, [x9, #WS_SPAWN+8]
    cbnz w11, 1f
    mov w12, #0                         ; DEFAULT_SHARED_SPAWN
    mov w13, #64
    mov w14, #0
1:  str wzr, [x10, #PT_DIM]
    stp w12, w13, [x10, #PT_AT]
    mov w9, #PTF_END
    stp w14, w9, [x10, #PT_AT+8]        ; PT_FLAGS
    ret

; endgo(x0 PL*): through an End portal (server_travel.rs end_departure, end.rs end_destination): from anywhere to the End, out of the
; End to his own place or to the world's spawn. There _win_exit(PL*) is asked first: -> w0 1: he sees the poem and the credits now, and whoever
; shows them calls _port_home when they are over. He stays in the portal until then, which does not take him again meanwhile
; _port_home(PL*) -> w0 as _dim_go: home from the End, without asking
FN _port_home
    mov w1, #1
    b Lendgo1
Lendgo:
    mov w1, #0
Lendgo1:
    ENTER
    mov x19, x0
    mov w22, w1
    ADR x20, trip
    movi v0.2d, #0
    stp q0, q0, [x20]
    stp q0, q0, [x20, #32]
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_DIM]
    cbnz w22, 10f
    cmp w9, #2
    b.eq 1f
    mov w9, #2
    str w9, [x20, #PT_DIM]
    mov w9, #100
    mov w10, #49                        ; END_SPAWN, a block lower for players
    stp w9, w10, [x20, #PT_AT]
    mov w9, #(PTF_END | PTF_ENTRY)
    str w9, [x20, #PT_FLAGS]
    b 3f
1:  mov x0, x19
    GOT x16, _win_exit
    blr x16
    cbz w0, 10f
    mov w0, #0
    LEAVE
10: ADR x21, _sv_vit
    ldr w9, [x21, #VT_SPAWN+12]
    cbz w9, 2f
    ldr w0, [x21, #VT_SPAWNDIM]
    bl _dim_can
    cbz w0, 2f
    ldr w9, [x21, #VT_SPAWNDIM]
    str w9, [x20, #PT_DIM]
    ldr x9, [x21, #VT_SPAWN]
    ldr w10, [x21, #VT_SPAWN+8]
    str x9, [x20, #PT_AT]
    mov w11, #(PTF_END | PTF_OWN)
    stp w10, w11, [x20, #PT_AT+8]
    b 3f
2:  bl Lworldtrip
3:  mov x0, x19
    bl Ltrip
    LEAVE

FN _port_onward
    b Ltrip

; fits(w0 x, w1 y, w2 z) -> w0 1: his box standing there in the middle touches no block and no liquid (player_fits)
Lfits:
    ENTER BOX_MAX*48
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, #-1                        ; a fence reaches up into the block above it
1:  ADR x0, _lvl_main
    mov w1, w19
    add w2, w20, w22
    mov w3, w21
    bl _lvl_get
    cbz w0, 4f
    mov w23, w0
    tbnz w22, #31, 2f
    STATEREC 9, 23, 10
    ldrb w9, [x9, #ST_FLUID]
    cbnz w9, 8f
2:  mov x0, sp
    mov w1, w23
    mov w2, w19
    add w3, w20, w22
    mov w4, w21
    bl _block_boxes
    cbz w0, 4f
    ; against x + 0.2 to 0.8, y to y + 1.8, z + 0.2 to 0.8
    LDC d7, Lwide3
    fmov d6, #0.5
    scvtf d0, w19
    fadd d0, d0, d6
    fadd d1, d0, d7
    fsub d0, d0, d7
    scvtf d4, w21
    fadd d4, d4, d6
    fadd d5, d4, d7
    fsub d4, d4, d7
    scvtf d2, w20
    ldr s3, Lh18b
    fcvt d3, s3
    fadd d3, d2, d3
    mov x9, sp
3:  ldp d16, d17, [x9]
    ldp d18, d19, [x9, #16]
    ldp d20, d21, [x9, #32]
    fcmp d16, d1
    cset w10, mi
    fcmp d17, d3
    csel w10, w10, wzr, mi
    fcmp d18, d5
    csel w10, w10, wzr, mi
    fcmp d19, d0
    csel w10, w10, wzr, gt
    fcmp d20, d2
    csel w10, w10, wzr, gt
    fcmp d21, d4
    csel w10, w10, wzr, gt
    cbnz w10, 8f
    add x9, x9, #48
    subs w0, w0, #1
    b.ne 3b
4:  add w22, w22, #1
    cmp w22, #1
    b.le 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
.p2align 2
Lh18b: .float 1.8

; endarrive(x0 PL*) -> w0 1 he is where he belongs, 0 other chunks are needed first, 2 another dimension is. The chunks around PT_AT are lit
Lendarrive:
    ENTER 32
    mov x19, x0
    ADR x20, trip
    ldr w21, [x20, #PT_FLAGS]
    tbz w21, #1, 2f
    ADR x0, _lvl_main
    bl _port_eo
    bl _eport_platform
    add x0, x19, #PL_POS                ; also when he moved while it was loading
    add x1, x20, #PT_AT
    bl Lmiddle
    MOV32 w9, 0x42b40000                ; 90: west. He looks up or down as before
    str w9, [x19, #PL_YAW]
    b 8f
2:  tbz w21, #2, 5f
    ldp x22, x23, [x20, #PT_DIM]        ; of his own place: dimension, axis and x, y
    ldr w24, [x20, #PT_AT+8]
    bl Lworldtrip
    mov x0, sp
    add x1, x20, #PT_AT
    bl Lmiddle
    mov x0, x19
    mov x1, sp
    GOT x16, _bg_respawn_keep           ; beside it or on it. The anchor keeps its charge
    blr x16
    cmp w0, #1
    b.eq 8f
    cbz w22, 4f                         ; gone, and he has been told
    stp x23, xzr, [sp]                  ; he waits here, at its place, for the way on
    str w24, [sp, #8]
    add x0, x19, #PL_POS
    mov x1, sp
    bl Lmiddle
    mov w0, #2
    LEAVE
4:  add x0, x19, #PL_POS
    add x1, x20, #PT_AT
    bl Lmiddle
    mov w0, #0                          ; once more, with the chunks of the world's spawn
    LEAVE
5:  ; the world's spawn: up out of what is solid, then down to the ground (fixup_spawn_height)
    ldp w22, w23, [x20, #PT_AT]
    ldr w24, [x20, #PT_AT+8]
    ADR x9, _lvl_main
    ldp w25, w26, [x9, #LVL_DMINY]
    add w26, w25, w26
    sub w26, w26, #1
.macro FITS
    mov w0, w22
    mov w1, w23
    mov w2, w24
    bl Lfits
.endm
6:  FITS
    cbnz w0, 7f
    cmp w23, w26
    b.ge 7f
    add w23, w23, #1
    b 6b
7:  sub w23, w23, #1
    FITS
    cbz w0, 71f
    cmp w23, w25
    b.gt 7b
71: add w23, w23, #1
    stp w22, w23, [sp]
    str w24, [sp, #8]
    add x0, x19, #PL_POS
    mov x1, sp
    bl Lmiddle
    ADR x9, _save_ws
    ldr x9, [x9, #WS_SPAWNROT]          ; yaw and pitch
    str x9, [x19, #PL_YAW]
8:  mov w0, #1
    LEAVE

; ---------------------------------------------------------------- the place in it (NetherPortalBlock.createDimensionTransition)
.set MAXC, 40                   ; coordinates of an axis
.zerofill __DATA,__bss,grid,MAXC*MAXC*MAXC,4 ; u8 [x][y][z] 1 = free
.set F_ALLOW, 0                 ; f64[6] where his middle may be
.set F_SEARCH, 48               ; f64[6] what may be in his way there
.set F_SIZE3, 96                ; f64[3]
.set F_WANT, 120                ; f64[3] his middle
.set F_N, 144                   ; u32[3] coordinates of each axis
.set F_FOUND, 156               ; u32
.set F_BEST, 160                ; f64[3], then the squared distance
.set F_CELLS, 192               ; i32 lowest x, y, z, highest
.set F_BOT, 216                 ; f64[3] feet
.set F_BOXES, 240               ; f64[BOX_MAX][6]
.set F_CO, F_BOXES+BOX_MAX*48   ; f64[3][MAXC]
.set F_TOTAL, F_CO+3*MAXC*8

FN _port_place
    ENTER F_TOTAL
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x24, x0
    ldp s8, s9, [x20, #PT_W]
    ldr w9, [x20, #PT_AXIS]
    ldr w10, [x21, #RC_AXIS]
    cmp w9, w10
    movi d0, #0
    ldr s1, L90
    fcsel s10, s0, s1, eq               ; how he turns
    fcvt d8, s8
    fcvt d9, s9
    ldp w9, w11, [x21, #RC_W]
    ldp d0, d1, [x20, #PT_OFF]
    ldr d2, [x20, #PT_OFF+16]
    scvtf d3, w9
    fsub d3, d3, d8
    fmul d3, d3, d0
    fmov d4, #2.0
    fdiv d4, d8, d4
    fadd d3, d4, d3                     ; right
    scvtf d5, w11
    fsub d5, d5, d9
    fmul d5, d5, d1                     ; up
    fmov d6, #0.5
    fadd d6, d6, d2                     ; forward
    cmp w10, #0
    fcsel d0, d3, d6, ne
    fcsel d2, d6, d3, ne
    ldp w9, w10, [x21, #RC_POS]
    ldr w11, [x21, #RC_POS+8]
    scvtf d16, w9
    scvtf d17, w10
    scvtf d18, w11
    fadd d11, d16, d0                   ; feet
    fadd d12, d17, d5
    fadd d13, d18, d2
    stp d11, d12, [x22]
    str d13, [x22, #16]
    fmov d0, #4.0                       ; large ones stay there
    fcmp d8, d0
    b.gt 9f
    fcmp d9, d0
    b.gt 9f
    ; PortalShape.findCollisionFreePosition
    fmov d0, #2.0
    fdiv d14, d9, d0                    ; half his height
    fdiv d15, d8, d0
    fadd d1, d12, d14
    stp d11, d1, [sp, #F_WANT]
    str d13, [sp, #F_WANT+16]
    stp d8, d9, [sp, #F_SIZE3]
    str d8, [sp, #F_SIZE3+16]
    LDC d7, Leps6
    fmov d6, #1.0
    fsub d2, d11, d15
    fsub d2, d2, d7
    fsub d3, d1, d7
    fsub d4, d13, d15
    fsub d4, d4, d7
    stp d2, d3, [sp, #F_ALLOW]
    str d4, [sp, #F_ALLOW+16]
    fadd d2, d11, d15
    fadd d2, d2, d7
    fadd d3, d1, d6
    fadd d3, d3, d7
    fadd d4, d13, d15
    fadd d4, d4, d7
    stp d2, d3, [sp, #F_ALLOW+24]
    str d4, [sp, #F_ALLOW+40]
    ; what is around: every coordinate where something begins or ends, then what is taken
    LDC d7, Leps7
    fmov d6, #1.0
    mov x9, #0
1:  add x10, sp, #F_ALLOW
    ldr d0, [x10, x9]
    add x10, x10, #24
    ldr d1, [x10, x9]
    add x10, sp, #F_SIZE3
    ldr d2, [x10, x9]
    fsub d0, d0, d2
    fadd d1, d1, d2
    add x10, sp, #F_SEARCH
    str d0, [x10, x9]
    add x10, x10, #24
    str d1, [x10, x9]
    fsub d0, d0, d7
    fcvtms w11, d0
    sub w11, w11, #1
    fadd d1, d1, d7
    fcvtms w12, d1
    add w12, w12, #1
    add x10, sp, #F_CELLS
    lsr x13, x9, #1
    str w11, [x10, x13]
    add x10, x10, #12
    str w12, [x10, x13]
    add x9, x9, #8
    cmp x9, #24
    b.lo 1b
    str wzr, [sp, #F_FOUND]
    mov w19, #0
    mov w9, #2                          ; the ends of the room are there from the start
    stp w9, w9, [sp, #F_N]
    str w9, [sp, #F_N+8]
.irp a, 0, 1, 2
    ldr d0, [sp, #F_ALLOW+\a*8]
    ldr d1, [sp, #F_ALLOW+\a*8+24]
    str d0, [sp, #F_CO+\a*MAXC*8]
    str d1, [sp, #F_CO+\a*MAXC*8+8]
.endr
    mov w0, #0
    bl Lscan
    cbz w0, 8f                          ; nothing in the way: his middle and back, as a sum of doubles
    tbnz w0, #31, 9f
    ; all is free
    ADR x9, grid
    mov w10, #(MAXC*MAXC*MAXC/16)
    movi v0.16b, #1
2:  str q0, [x9], #16
    subs w10, w10, #1
    b.ne 2b
    mov w0, #1
    bl Lscan
    bl Lnearest
    ldr w9, [sp, #F_FOUND]
    cbz w9, 9f                          ; no room: he stays
    ldp d0, d1, [sp, #F_BEST]
    ldr d2, [sp, #F_BEST+16]
    b 3f
8:  ldp d0, d1, [sp, #F_WANT]
    ldr d2, [sp, #F_WANT+16]
3:  fsub d1, d1, d14
    stp d0, d1, [x22]
    str d2, [x22, #16]
9:  fmov s0, s10
    LEAVE
.p2align 2
L90: .float 90.0

; scan(w0 0: note the coordinates, 1: mark what is taken) -> w0 boxes in the way, -1 too many. The caller's frame at sp, x24 LVL
Lscan:
    mov x9, sp
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x25, [sp, #48]
    stp x26, x27, [sp, #64]
    mov x19, x9
    mov w20, w0
    mov w27, #0
    ldr w23, [x19, #F_CELLS+8]          ; z
1:  ldr w22, [x19, #F_CELLS+4]          ; y
2:  ldr w21, [x19, #F_CELLS]            ; x
3:  mov x0, x24
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    cbz w0, 7f
    mov w1, w0
    add x0, x19, #F_BOXES
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _block_boxes
    cbz w0, 7f
    mov w25, w0
    ; one of them in reach, all of them inside the border
    add x9, x19, #F_BOXES
    mov w10, #0
    mov w11, w25
    ldp d0, d1, [x19, #F_SEARCH]
    ldp d2, d3, [x19, #F_SEARCH+16]
    ldp d4, d5, [x19, #F_SEARCH+32]
    ldp d20, d22, [x9]                  ; the bounds, x and z
    ldr d22, [x9, #16]
    ldr d21, [x9, #24]
    ldr d23, [x9, #40]
4:  ldp d16, d17, [x9]
    ldp d18, d19, [x9, #16]
    ldp d6, d7, [x9, #32]
    fmin d20, d20, d16
    fmin d22, d22, d18
    fmax d21, d21, d19
    fmax d23, d23, d7
    fcmp d16, d3
    cset w12, mi
    fcmp d19, d0
    csel w12, w12, wzr, gt
    fcmp d17, d4
    csel w12, w12, wzr, mi
    fcmp d6, d1
    csel w12, w12, wzr, gt
    fcmp d18, d5
    csel w12, w12, wzr, mi
    fcmp d7, d2
    csel w12, w12, wzr, gt
    orr w10, w10, w12
    add x9, x9, #48
    subs w11, w11, #1
    b.ne 4b
    cbz w10, 7f
    ADR x9, _port_border
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    LDC d4, Lmargin
    fsub d21, d21, d4
    fsub d23, d23, d4
.irp r, 20, 21
    fcmp d\r, d0
    b.lt 7f
    fcmp d\r, d2
    b.ge 7f
.endr
.irp r, 22, 23
    fcmp d\r, d1
    b.lt 7f
    fcmp d\r, d3
    b.ge 7f
.endr
    add w27, w27, w25
    add x26, x19, #F_BOXES
5:  ldp d0, d1, [x26]
    ldp d2, d3, [x26, #16]
    ldp d4, d5, [x26, #32]
    ldp d6, d7, [x19, #F_SIZE3]
    fmov d16, #0.5
    fmul d6, d6, d16
    fmul d7, d7, d16
    ldr d17, [x19, #F_SIZE3+16]
    fmul d17, d17, d16
    fsub d0, d0, d6                     ; grown by half of him
    fsub d1, d1, d7
    fsub d2, d2, d17
    fadd d3, d3, d6
    fadd d4, d4, d7
    fadd d5, d5, d17
    stp d0, d1, [x26]
    stp d2, d3, [x26, #16]
    stp d4, d5, [x26, #32]
    mov x0, x26
    cbnz w20, 6f
    bl Lnote
    tbnz w0, #31, 9f
    b 61f
6:  bl Lmark
61: add x26, x26, #48
    subs w25, w25, #1
    b.ne 5b
7:  add w21, w21, #1
    ldr w9, [x19, #F_CELLS+12]
    cmp w21, w9
    b.le 3b
    add w22, w22, #1
    ldr w9, [x19, #F_CELLS+16]
    cmp w22, w9
    b.le 2b
    add w23, w23, #1
    ldr w9, [x19, #F_CELLS+20]
    cmp w23, w9
    b.le 1b
    mov w0, w27
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x25, [sp, #48]
    ldp x26, x27, [sp, #64]
    ldp x29, x30, [sp], #80
    ret

; note(const f64 box[6]) -> w0 -1 too many: its ends among the coordinates between those of the room. Leaf
Lnote:
    LDC d7, Leps7
    mov w9, #0                          ; axis
1:  add x10, x19, #F_CO
    mov w11, #(MAXC*8)
    umaddl x10, w9, w11, x10
    add x12, x19, #F_N
    mov w13, #0
2:  add w14, w9, w13                    ; the low end, then the high one
    ldr d0, [x0, w14, uxtw #3]
    ldr w15, [x12, w9, uxtw #2]
    mov w16, #0
3:  ldr d1, [x10, w16, uxtw #3]         ; the first that is not smaller
    fsub d2, d0, d7
    fcmp d1, d2
    b.ge 4f
    add w16, w16, #1
    cmp w16, w15
    b.lo 3b
    b 7f                                ; beyond the room
4:  fadd d2, d0, d7
    fcmp d1, d2
    b.le 7f                             ; the same
    cbz w16, 7f                         ; before it
    cmp w15, #MAXC
    b.hs 8f
    mov w17, w15
5:  cmp w17, w16
    b.ls 6f
    sub w1, w17, #1
    ldr d1, [x10, w1, uxtw #3]
    str d1, [x10, w17, uxtw #3]
    mov w17, w1
    b 5b
6:  str d0, [x10, w16, uxtw #3]
    add w15, w15, #1
    str w15, [x12, w9, uxtw #2]
7:  add w13, w13, #3
    cmp w13, #3
    b.ls 2b
    add w9, w9, #1
    cmp w9, #3
    b.lo 1b
    mov w0, #0
    ret
8:  mov w0, #-1
    ret

; mark(const f64 box[6]): the cells it covers are not free. Leaf
Lmark:
    LDC d7, Leps7
    mov w9, #0
1:  add x10, x19, #F_CO
    mov w11, #(MAXC*8)
    umaddl x10, w9, w11, x10
    add x12, x19, #F_N
    ldr w15, [x12, w9, uxtw #2]
    sub w15, w15, #1                    ; cells
    ldr d0, [x0, w9, uxtw #3]
    add w11, w9, #3
    ldr d1, [x0, w11, uxtw #3]
    fsub d0, d0, d7
    fadd d1, d1, d7
    mov w13, #0
2:  cmp w13, w15
    b.hs 3f
    ldr d2, [x10, w13, uxtw #3]
    fcmp d2, d0
    b.ge 3f
    add w13, w13, #1
    b 2b
3:  mov w14, w13
4:  cmp w14, w15
    b.hs 5f
    add w11, w14, #1
    ldr d2, [x10, w11, uxtw #3]
    fcmp d2, d1
    b.gt 5f
    mov w14, w11
    b 4b
5:  cmp w13, w14                        ; first cell, and one past the last
    b.hs 9f
    cmp w9, #1
    b.eq 6f
    b.hi 7f
    mov w1, w13
    mov w2, w14
    b 7f
6:  mov w3, w13
    mov w4, w14
7:  add w9, w9, #1
    cmp w9, #3
    b.lo 1b
    ADR x5, grid
    mov w6, #MAXC
1:  mov w7, w3
2:  madd w8, w1, w6, w7
    mul w8, w8, w6
    mov w10, w13
3:  add w11, w8, w10
    strb wzr, [x5, w11, uxtw]
    add w10, w10, #1
    cmp w10, w14
    b.lo 3b
    add w7, w7, #1
    cmp w7, w4
    b.lo 2b
    add w1, w1, #1
    cmp w1, w2
    b.lo 1b
9:  ret

; strip(w0 x, w1 y, w2 first z, w3 past the last) -> w0 1 all free; stripc: they are used up. Leaf, x9-x12
Lstrip:
    ADR x9, grid
    mov w10, #MAXC
    madd w11, w0, w10, w1
    madd w11, w11, w10, w2
    add x9, x9, w11, uxtw
    sub w10, w3, w2
1:  ldrb w12, [x9], #1
    cbz w12, 2f
    subs w10, w10, #1
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
Lstripc:
    ADR x9, grid
    mov w10, #MAXC
    madd w11, w0, w10, w1
    madd w11, w11, w10, w2
    add x9, x9, w11, uxtw
    sub w10, w3, w2
1:  strb wzr, [x9], #1
    subs w10, w10, #1
    b.ne 1b
    ret

; nearest(): the free room as boxes, in the order VoxelShape.decompose makes them, and the point of them nearest to F_WANT
Lnearest:
    mov x9, sp
    ENTER
    mov x19, x9
    mov w20, #0                         ; y
1:  mov w21, #0                         ; x
2:  mov w22, #-1                        ; where a run began
    mov w23, #0                         ; z
3:  ldr w9, [x19, #F_N+8]
    sub w9, w9, #1
    cmp w23, w9
    b.hs 4f
    mov w0, w21
    mov w1, w20
    mov w2, w23
    add w3, w23, #1
    bl Lstrip
    cbz w0, 4f
    cmp w22, #0
    csel w22, w23, w22, lt
    b 12f
4:  tbnz w22, #31, 12f
.macro STRIP f, x, y
    mov w0, \x
    mov w1, \y
    mov w2, w22
    mov w3, w23
    bl \f
.endm
    STRIP Lstripc, w21, w20
    add w24, w21, #1                    ; as far as it goes along x
5:  ldr w9, [x19, #F_N]
    sub w9, w9, #1
    cmp w24, w9
    b.hs 6f
    STRIP Lstrip, w24, w20
    cbz w0, 6f
    STRIP Lstripc, w24, w20
    add w24, w24, #1
    b 5b
6:  add w25, w20, #1                    ; then up
7:  ldr w9, [x19, #F_N+4]
    sub w9, w9, #1
    cmp w25, w9
    b.hs 10f
    mov w26, w21
8:  STRIP Lstrip, w26, w25
    cbz w0, 10f
    add w26, w26, #1
    cmp w26, w24
    b.lo 8b
    mov w26, w21
9:  STRIP Lstripc, w26, w25
    add w26, w26, #1
    cmp w26, w24
    b.lo 9b
    add w25, w25, #1
    b 7b
10: add x9, x19, #F_CO                  ; the wanted point, held inside
    ldp d0, d1, [x19, #F_WANT]
    ldr d2, [x19, #F_WANT+16]
.macro HOLD d, axis, lo, hi
    add x10, x9, #\axis*MAXC*8
    ldr d5, [x10, \lo, uxtw #3]
    ldr d6, [x10, \hi, uxtw #3]
    fmax \d, \d, d5
    fmin \d, \d, d6
.endm
    fmov d16, d0
    fmov d17, d1
    fmov d18, d2
    HOLD d16, 0, w21, w24
    HOLD d17, 1, w20, w25
    HOLD d18, 2, w22, w23
    fsub d0, d0, d16
    fsub d1, d1, d17
    fsub d2, d2, d18
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmul d2, d2, d2
    fadd d0, d0, d2
    ldr w9, [x19, #F_FOUND]
    cbz w9, 11f
    ldr d1, [x19, #F_BEST+24]
    fcmp d0, d1
    b.ge 111f
11: stp d16, d17, [x19, #F_BEST]
    stp d18, d0, [x19, #F_BEST+16]
    mov w9, #1
    str w9, [x19, #F_FOUND]
111: mov w22, #-1
12: add w23, w23, #1
    ldr w9, [x19, #F_N+8]
    cmp w23, w9                         ; one past the last cell ends a run
    b.lo 3b
    add w21, w21, #1
    ldr w9, [x19, #F_N]
    sub w9, w9, #1
    cmp w21, w9
    b.lo 2b
    add w20, w20, #1
    ldr w9, [x19, #F_N+4]
    sub w9, w9, #1
    cmp w20, w9
    b.lo 1b
    LEAVE

; Without gateway.s they lead nowhere. At the end of the file: what follows a weak definition may be moved with it
; Without ticket.s nothing goes on where he came out. Without whcross.s nobody goes through on his own feet
.globl _tkt_at, _tkt_rect
.weak_definition _tkt_at
.weak_definition _tkt_rect
.globl _wh_holds
.weak_definition _wh_holds
.globl _gw_touch, _gw_start, _gw_dest, _gw_arrive, _win_exit
.weak_definition _win_exit              ; and without credits he is at home at once
.weak_definition _gw_touch
.weak_definition _gw_start
.weak_definition _gw_dest
.weak_definition _gw_arrive
.p2align 2
_tkt_at:
_tkt_rect:
_wh_holds:
_win_exit:
_gw_touch:
_gw_start:
_gw_dest:
_gw_arrive:
    mov w0, #0
    ret
