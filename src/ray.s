; Rays against boxes and blocks, and the block edits that start from a ray hit.
; _aabb_clip and _ray_traverse follow horizon-core geometry (mod.rs, traversal.rs) bit for bit.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.section __TEXT,__const
    .p2align 3
Leps:       .double 1.0e-7          ; COLLISION_EPSILON
Lnudge:     .double -1.0e-7         ; how far traversal moves both ends outward
Lmax:       .quad 0x7fefffffffffffff ; f64::MAX
Lhalfwidth: .double 0.3             ; player box
Lstanding:  .double 1.8
Lsneaking:  .double 1.5
; dx, dy, dz per face, in contract order
Lnormals:   .byte 0,-1,0,  0,1,0,  0,0,-1,  0,0,1,  -1,0,0,  1,0,0
.text

; One axis of Aabb::clip_direction: test the plane of axis i that faces the ray, and keep the hit
; when it is nearer than \best and inside the box (grown by epsilon) on the other two axes.
; si,di / sj,dj / sk,dk: start and delta. The box is v16-v18 min, v19-v21 max. v22 eps, v23 -eps.
.macro CLIP_AXIS si, di, mini, maxi, sj, dj, minj, maxj, sk, dk, mink, maxk, lowface, highface
    fcmp \di, d22
    b.gt 1f
    fcmp \di, d23
    b.pl 9f                         ; parallel, or NaN
    fmov d24, \maxi
    mov w9, #\highface
    b 2f
1:  fmov d24, \mini
    mov w9, #\lowface
2:  fsub d24, d24, \si
    fdiv d24, d24, \di              ; t
    fcmp d24, #0.0
    b.le 9f
    fcmp d24, d6
    b.pl 9f
    fmul d25, d24, \dj
    fadd d25, \sj, d25              ; u
    fmul d26, d24, \dk
    fadd d26, \sk, d26              ; v
    fsub d27, \minj, d22
    fcmp d27, d25
    b.pl 9f
    fadd d27, \maxj, d22
    fcmp d25, d27
    b.pl 9f
    fsub d27, \mink, d22
    fcmp d27, d26
    b.pl 9f
    fadd d27, \maxk, d22
    fcmp d26, d27
    b.pl 9f
    fmov d6, d24
    mov w8, w9
9:
.endm

; _aabb_clip(box[6], start[3], end[3], out[3]) -> face entered 0..5, or -1 and out untouched.
; A ray that starts inside the box, or ends exactly on it, misses.
FN _aabb_clip
    ldp d16, d17, [x0]
    ldp d18, d19, [x0, #16]
    ldp d20, d21, [x0, #32]
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    ldp d3, d4, [x2]
    ldr d5, [x2, #16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    adrp x9, Leps@PAGE
    ldr d22, [x9, Leps@PAGEOFF]
    fneg d23, d22
    fmov d6, #1.0                   ; best t so far
    mov w8, #-1
    CLIP_AXIS d0, d3, d16, d19,  d1, d4, d17, d20,  d2, d5, d18, d21,  FACE_WEST, FACE_EAST
    CLIP_AXIS d1, d4, d17, d20,  d2, d5, d18, d21,  d0, d3, d16, d19,  FACE_DOWN, FACE_UP
    CLIP_AXIS d2, d5, d18, d21,  d0, d3, d16, d19,  d1, d4, d17, d20,  FACE_NORTH, FACE_SOUTH
    tbnz w8, #31, 1f
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x3]
    str d2, [x3, #16]
1:  mov w0, w8
    ret

; Branch to \to when \d is infinite or NaN. Clobbers x9.
.macro NOTFINITE d, to
    fmov x9, \d
    ubfx x9, x9, #52, #11
    cmp x9, #0x7ff
    b.eq \to
.endm

; One axis of Dda::new. In: \s start, \e end, v20 nudge, v21 1.0, v22 f64::MAX.
; Out: \pos cell, \sign, \step t per cell, \bound t of the next cell border. Uses v16-v19.
.macro DDA_AXIS s, e, pos, sign, step, bound
    fsub d16, \s, \e
    fmul d16, d20, d16
    fadd d16, \e, d16               ; finish = lerp(end, start)
    fsub d17, \e, \s
    fmul d17, d20, d17
    fadd d17, \s, d17               ; origin = lerp(start, end)
    fsub d18, d16, d17              ; delta
    NOTFINITE d16, Lray_none
    NOTFINITE d17, Lray_none
    NOTFINITE d18, Lray_none
    fcmp d18, #0.0
    cset \sign, gt
    csinv \sign, \sign, wzr, pl     ; 1, 0 or -1
    fmov \step, d22
    b.eq 1f
    scvtf d19, \sign
    fdiv \step, d19, d18
1:  fcvtms \pos, d17
    fcvtms x9, d17
    scvtf d19, x9
    fsub d19, d17, d19              ; fraction
    fsub d16, d21, d19
    fcmp d18, #0.0
    fcsel d19, d16, d19, gt
    fmul \bound, \step, d19
.endm

; _ray_traverse(start[3], end[3], fn, ctx) -> first nonzero x0 of fn(ctx, x, y, z), else 0.
; Equal ends visit nothing (0.0 and -0.0 differ, as in Java), and so do NaN and infinite ends.
; There is no visit limit.
FN _ray_traverse
    ENTER
    mov x19, x2
    mov x20, x3
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    NOTFINITE d0, Lray_none
    NOTFINITE d1, Lray_none
    NOTFINITE d2, Lray_none
    NOTFINITE d3, Lray_none
    NOTFINITE d4, Lray_none
    NOTFINITE d5, Lray_none
    ldp x9, x10, [x0]
    ldr x11, [x0, #16]
    ldp x12, x13, [x1]
    ldr x14, [x1, #16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    b.eq Lray_none
    adrp x9, Lnudge@PAGE
    ldr d20, [x9, Lnudge@PAGEOFF]
    fmov d21, #1.0
    adrp x9, Lmax@PAGE
    ldr d22, [x9, Lmax@PAGEOFF]
    DDA_AXIS d0, d3, w21, w24, d11, d8
    DDA_AXIS d1, d4, w22, w25, d12, d9
    DDA_AXIS d2, d5, w23, w26, d13, d10

Lray_visit:
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    blr x19
    cbnz x0, Lray_done
    ; Done once no border lies within the segment. A NaN border never does.
    fmov d0, #1.0
    fcmp d8, d0
    b.ls 1f
    fcmp d9, d0
    b.ls 1f
    fcmp d10, d0
    b.hi Lray_none
    ; Cross the nearest border. Strict comparisons: Z wins ties, then Y.
1:  fcmp d8, d9
    b.pl 2f
    fcmp d8, d10
    b.pl 3f
    add w21, w21, w24
    fadd d8, d8, d11
    b Lray_visit
2:  fcmp d9, d10
    b.pl 3f
    add w22, w22, w25
    fadd d9, d9, d12
    b Lray_visit
3:  add w23, w23, w26
    fadd d10, d10, d13
    b Lray_visit
Lray_none:
    mov x0, #0
Lray_done:
    LEAVE

; Locals of _ray_pick, also the context of pick_block
.set PK_END, 0
.set PK_EYE, 24
.set PK_OUT, 32
.set PK_SIZE, 48

; _ray_pick(eye[3], dir[3] normalized, d0 reach, HT *out) -> 1 and the first selectable block hit,
; or 0 and out untouched. A block whose outline contains the eye is looked through.
FN _ray_pick
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #PK_SIZE
    ldp d1, d2, [x1]
    ldr d3, [x1, #16]
    fmul d1, d1, d0
    fmul d2, d2, d0
    fmul d3, d3, d0
    ldp d4, d5, [x0]
    ldr d6, [x0, #16]
    fadd d1, d4, d1
    fadd d2, d5, d2
    fadd d3, d6, d3
    stp d1, d2, [sp, #PK_END]
    str d3, [sp, #PK_END+16]
    str x0, [sp, #PK_EYE]
    str x2, [sp, #PK_OUT]
    add x1, sp, #PK_END
    ADR x2, pick_block
    mov x3, sp
    bl _ray_traverse
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret

; pick_block(ctx, x, y, z) -> 1 when the ray hits this block's outline. Fills the HT.
    .p2align 2
.set PB_POINT, 0                    ; f64[3]
.set PB_BOXES, 32
pick_block:
    ENTER PB_BOXES + 48*BOX_MAX
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _world_get_block
    cbz w0, 9f
    mov w1, w0
    add x0, sp, #PB_BOXES
    mov w2, w20
    mov w3, w21
    mov w4, w22
    bl _block_outline
    ; The box entered first counts, the first of the list on a tie
    mov w23, w0
    add x24, sp, #PB_BOXES
    mov w25, #0                     ; hit
    MOV64 x9, 0x7ff0000000000000
    fmov d8, x9                     ; squared distance of the best
1:  cbz w23, 8f
    sub w23, w23, #1
    mov x0, x24
    add x24, x24, #48
    ldr x1, [x19, #PK_EYE]
    add x2, x19, #PK_END
    mov x3, sp
    bl _aabb_clip
    tbnz w0, #31, 1b
    ldr x1, [x19, #PK_EYE]
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    ldp d3, d4, [sp]
    ldr d5, [sp, #16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    fcmp d0, d8
    b.pl 1b
    fmov d8, d0
    mov w25, #1
    ldr x9, [x19, #PK_OUT]
    stp w20, w21, [x9, #HT_X]
    stp w22, w0, [x9, #HT_Z]
    stp d3, d4, [x9, #HT_POINT]
    str d5, [x9, #HT_POINT+16]
    b 1b
8:  mov w0, w25
9:  LEAVE

; Goes to \no unless state w\s is one of our blocks that break when the block below goes. Clobbers x9, x10.
.macro NEEDS_SUPPORT s, no
    STFAST 9, \s, FS_OLD
    cmp w9, #NUM_OLD
    b.hs \no
    ADR x10, _block_props
    add x10, x10, x9, lsl #5        ; BP_SIZE
    ldr w10, [x10, #BP_FLAGS]
    tst w10, #BF_SUPPORT
    b.eq \no
.endm

; Lset(w3 state): _lvl_set at (w19,w20,w21) with neighbour updates -> old state or -1
Lset:
    mov w4, w3
    ADR x0, _lvl_main
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w5, #UPD_ALL
    b _lvl_set

; _edit_break(const HT*) -> state of the broken block, or 0 when it is air, a fluid or unbreakable.
; Water stays where a waterlogged block was. Then breaks the column of blocks above that needed it for
; support: only our first plants, torch, cactus and snow, until block behaviour does it by shape updates.
FN _edit_break
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    ldp w19, w20, [x0, #HT_X]
    ldr w21, [x0, #HT_Z]
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl _world_get_block
    mov w22, w0
    cbz w0, 9f
    STFAST 10, 0, FS_OLD
    cmp w10, #OB_WATER
    ccmp w10, #OB_LAVA, #4, ne
    b.eq 8f
    STATEREC 9, 0, 10
    ldr s0, [x9, #ST_HARD]
    fcmp s0, #0.0
    b.mi 8f
    ldrb w9, [x9, #ST_FLUID]
    OLDST 3, OB_WATER
    cmp w9, #1
    csel w3, w3, wzr, eq
    bl Lset
    tbnz w0, #31, 8f
1:  add w20, w20, #1
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl _world_get_block
    NEEDS_SUPPORT 0, 9f
    mov w3, #0
    bl Lset
    tbz w0, #31, 1b
    b 9f
8:  mov w22, #0
9:  mov w0, w22
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _edit_place(const HT*, w1 state, const PL*) -> 1 if placed, else 0 and the world is unchanged.
; Placing a block into a cell that already holds the same block counts as not placed.
FN _edit_place
    ENTER 48*BOX_MAX
    mov w22, w1
    mov x23, x2
    sub w9, w1, #1                  ; air and unknown states
    ADR x10, _st_count
    ldr w10, [x10]
    sub w10, w10, #1
    cmp w9, w10
    b.hs Lplace_no
    ldp w19, w20, [x0, #HT_X]
    ldp w21, w24, [x0, #HT_Z]       ; z, face

    ; Target: the hit cell when it gives way, else its neighbour across the face
    bl Lplace_free
    cbnz w0, 1f
    cmp w24, #FACE_EAST
    b.hi Lplace_no
    ADR x9, Lnormals
    add w10, w24, w24, lsl #1
    add x9, x9, w10, uxtw
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    ldrsb w12, [x9, #2]
    add w19, w19, w10
    add w20, w20, w11
    add w21, w21, w12
    bl Lplace_free
    cbz w0, Lplace_no
1:  cmp w25, w22                    ; w25 = what is there now
    b.eq Lplace_no
    cmn w20, #-MIN_Y
    b.lt Lplace_no
    cmp w20, #MAX_Y
    b.ge Lplace_no

    ; Support from below
    mov w0, w19
    sub w1, w20, #1
    mov w2, w21
    bl _world_get_block
    STFAST 9, 22, FS_OLD
    cmp w9, #OB_CACTUS
    b.ne 2f
    STFAST 9, 0, FS_OLD
    cmp w9, #OB_SAND
    ccmp w9, #OB_CACTUS, #4, ne
    b.ne Lplace_no
    b 3f
2:  NEEDS_SUPPORT 22, 3f
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    tst w9, #SF_COLLIDES
    b.eq Lplace_no

    ; Not inside the player. They must overlap by more than 1e-7 on every axis, so a player whose
    ; position was rounded while touching a wall or floor does not block the cell next to it.
3:  mov x0, sp
    mov w1, w22
    mov w2, w19
    mov w3, w20
    mov w4, w21
    bl _block_boxes
    cbz w0, 5f
    mov x12, sp
    adrp x9, Leps@PAGE
    ldr d6, [x9, Leps@PAGEOFF]
    adrp x9, Lhalfwidth@PAGE
    ldr d7, [x9, Lhalfwidth@PAGEOFF]
    ADR x9, Lstanding
    ADR x10, Lsneaking
    ldr w11, [x23, #PL_FLAGS]
    tst w11, #PF_SNEAK
    csel x9, x9, x10, eq
    ldr d5, [x9]                    ; height
    tst w11, #PF_LOW
    fadd d4, d7, d7                 ; lying: as high as wide, 0.6
    fcsel d5, d4, d5, ne
    ldp d0, d1, [x23, #PL_POS]
    ldr d2, [x23, #PL_POS+16]
    ; \bmin, \bmax: offsets of the block's box on this axis. \lo, \hi: the player's.
.macro APART lo, hi, bmin, bmax
    ldr d3, [x12, #\bmax]
    fsub d3, d3, \lo
    fcmp d3, d6
    b.le 4f
    ldr d3, [x12, #\bmin]
    fsub d3, \hi, d3
    fcmp d3, d6
    b.le 4f
.endm
1:  fsub d16, d0, d7
    fadd d17, d0, d7
    APART d16, d17, 0, 24
    fadd d17, d1, d5
    APART d1, d17, 8, 32
    fsub d16, d2, d7
    fadd d17, d2, d7
    APART d16, d17, 16, 40
    b Lplace_no
4:  add x12, x12, #48               ; the next box
    subs w0, w0, #1
    b.ne 1b

5:  mov w3, w22
    bl Lset
    tbnz w0, #31, Lplace_no         ; missing chunk
    mov w0, #1
    b Lplace_end
Lplace_no:
    mov w0, #0
Lplace_end:
    LEAVE

; Local to _edit_place: w0 = 1 when cell (w19,w20,w21) is air or replaceable. w25 = its block.
Lplace_free:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl _world_get_block
    mov w25, w0
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    mov w10, #SF_REPLACEABLE|SF_AIR
    tst w9, w10
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
