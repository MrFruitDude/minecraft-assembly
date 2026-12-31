; The wormhole's frames: where a mouth is, how two of them are turned to each other, the six ways a cube map looks. Pure, without a
; single symbol from elsewhere, so test/t_wormhole.mm links it alone. Leaf functions, any thread.
.include "macros.inc"
.include "portal.inc"
.include "wormhole.inc"

; _whg_mouth(const RC*, x1 f64 centre[3]) -> s0 the mouth's radius: as large as the portal with its frame, 2.25 for the usual one of 4 by 5
; blocks. A longer one gets that of its shorter side. At most 8: the sphere reaches as far in front of the portal as up
FN _whg_mouth
    ldp w9, w10, [x0, #RC_POS]
    ldr w11, [x0, #RC_POS+8]
    ldp w12, w13, [x0, #RC_W]
    ldr w14, [x0, #RC_AXIS]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d5, #0.5
    scvtf d3, w12
    scvtf d4, w13
    fmul d3, d3, d5                 ; half its width, along its axis
    fmul d4, d4, d5
    cmp w14, #0
    fcsel d6, d3, d5, ne            ; x: along it, or half a block across
    fcsel d7, d5, d3, ne
    fadd d0, d0, d6
    fadd d1, d1, d4
    fadd d2, d2, d7
    stp d0, d1, [x1]
    str d2, [x1, #16]
    fmin d3, d3, d4
    fmov d4, #1.25                  ; the frame, and a little to touch its longer side
    fadd d3, d3, d4
    fmov d4, #8.0
    fmin d3, d3, d4
    fcvt s0, d3
    ret

; _whg_matrix(w0 axis of the portal here, w1 of the one there, x2 float m[12]): columns of four, from the angles both share, which are
; the directions here, to the directions there. Outwards becomes inwards, so its determinant is -1. Aligned: only the normal turns round,
; who walks in northwards walks out northwards. Otherwise x and z change places: from x to z he is turned by +90 degrees as _port_place does,
; from z to x by -90, not +90 as there: the way back is the way there reversed
FN _whg_matrix
    movi v0.4s, #0
    movi v1.4s, #0
    movi v2.4s, #0
    fmov s3, #1.0
    fmov s4, #-1.0
    mov v1.s[1], v3.s[0]
    cmp w0, w1
    b.ne 1f
    cmp w0, #0
    fcsel s5, s3, s4, ne            ; along x: x stays and z turns
    fcsel s6, s4, s3, ne
    mov v0.s[0], v5.s[0]
    mov v2.s[2], v6.s[0]
    b 2f
1:  mov v0.s[2], v3.s[0]
    mov v2.s[0], v3.s[0]
2:  stp q0, q1, [x2]
    str q2, [x2, #32]
    ret

; _whg_face(w0 face 0..5 as Metal counts them, x1 float vp[16], s0 near, s1 far): view and projection of a camera at 0 that draws this face
; of a cube map, columns first, depth 1 at near and 0 at far. Cube maps are left-handed: what is counter-clockwise becomes clockwise
FN _whg_face
    adrp x9, Lfaces@PAGE
    add x9, x9, Lfaces@PAGEOFF
    mov w10, #36
    umaddl x9, w0, w10, x9
    fsub s2, s1, s0
    fdiv s3, s0, s2                 ; n / (f - n)
    fmul s4, s3, s1                 ; n f / (f - n)
    fneg s3, s3
    mov w10, #3
1:  ldr s5, [x9]                    ; right, up, forward: this component
    ldr s6, [x9, #12]
    ldr s7, [x9, #24]
    add x9, x9, #4
    fmul s16, s7, s3
    stp s5, s6, [x1], #8
    stp s16, s7, [x1], #8
    subs w10, w10, #1
    b.ne 1b
    str xzr, [x1]
    str s4, [x1, #8]
    str wzr, [x1, #12]
    ret
.section __TEXT,__const
.p2align 2
Lfaces:
    .float 0,0,-1,  0,1,0,   1,0,0
    .float 0,0,1,   0,1,0,  -1,0,0
    .float 1,0,0,   0,0,-1,  0,1,0
    .float 1,0,0,   0,0,1,   0,-1,0
    .float 1,0,0,   0,1,0,   0,0,1
    .float -1,0,0,  0,1,0,   0,0,-1
.text
