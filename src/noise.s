; Perlin, simplex and normal noise, bit-exact with Horizon's horizon-core::noise.
;
; Perlin's 8 corners are evaluated together. A gradient component is -1, 0 or 1, and +-2.0f is a
; float with a single nonzero byte (0x40 or 0xC0 on top), so one byte lookup per axis gives the
; components of all corners, times two. The offsets inside the cell are halved to make up for it.
; Both scalings are exact, so every product has the bits of the plain formula, signed zeros too.
; (Offsets inside a cell are 0 or far above the float subnormals, unless a table offset is exactly 0.)
.include "macros.inc"
.include "contract.inc"

.section __TEXT,__const
.p2align 6
; Loaded in this order by PERLIN_CONSTS
Lperlin_consts:
; top byte of twice the gradient, by gradient index 0..15: x, y, z
    .byte 0x40,0xC0,0x40,0xC0, 0x40,0xC0,0x40,0xC0, 0,0,0,0,             0x40,0,0xC0,0
    .byte 0x40,0x40,0xC0,0xC0, 0,0,0,0,             0x40,0xC0,0x40,0xC0, 0x40,0xC0,0x40,0xC0
    .byte 0,0,0,0,             0x40,0x40,0xC0,0xC0, 0x40,0x40,0xC0,0xC0, 0,0x40,0,0xC0
; spread bytes 0..3 and 4..7 to the top of four float lanes (255 gives 0)
    .byte 255,255,255,0, 255,255,255,1, 255,255,255,2, 255,255,255,3
    .byte 255,255,255,4, 255,255,255,5, 255,255,255,6, 255,255,255,7
Lwrap_half:
    .quad 0x416fffffffffffff        ; the double below 2^24
.p2align 5
; Simplex gradients 0..11 as doubles: x, y, z*0.0 (2D noise has z = 0, but its sign counts), unused
Lsimplex_grads:
    .double  1.0,  1.0,  0.0, 0.0
    .double -1.0,  1.0,  0.0, 0.0
    .double  1.0, -1.0,  0.0, 0.0
    .double -1.0, -1.0,  0.0, 0.0
    .double  1.0,  0.0,  0.0, 0.0
    .double -1.0,  0.0,  0.0, 0.0
    .double  1.0,  0.0, -0.0, 0.0
    .double -1.0,  0.0, -0.0, 0.0
    .double  0.0,  1.0,  0.0, 0.0
    .double  0.0, -1.0,  0.0, 0.0
    .double  0.0,  1.0, -0.0, 0.0
    .double  0.0, -1.0, -0.0, 0.0
Lsimplex_consts:
    .quad 0x3fd76cf5d0b09954        ; 0.5 * (sqrt(3) - 1)
    .quad 0x3fcb0cb174df99c8        ; (3 - sqrt(3)) / 6
    .quad 0x3fdb0cb174df99c8        ; twice that
    .double 70.0
Lnormal_consts:
    .double 0.2702247831245211      ; expected deviation of one octave
    .quad 0x3fd5555555555555        ; 1.0 / 3.0
    .quad 0x3ff6a09e667f3bcd        ; sqrt(2)
    .double 0.1
    .double 1.0181268882175227      ; frequency ratio of the second noise
.text

; Registers PERLIN expects and keeps: v21-v31. Clobbers x9.
.macro PERLIN_CONSTS
    adrp x9, Lperlin_consts@PAGE
    add  x9, x9, Lperlin_consts@PAGEOFF
    ldp  q31, q30, [x9]             ; gradient bytes x, y
    ldp  q29, q28, [x9, #32]        ; gradient bytes z, spread for the x=0 corners
    ldr  q27, [x9, #64]             ; spread for the x=1 corners
    ldr  d25, [x9, #80]             ; wrap limit
    movi v26.16b, #15
    fmov v24.4s, #6.0
    fmov v23.4s, #15.0
    fmov v22.4s, #10.0
    fmov v21.4s, #0.5
.endm

; s0 = noise of table x1 at (d0, d1, d2). Clobbers x9-x17, v0-v7, v16-v20.
; Far coordinates go through PERLIN_WRAP with the same id, which the user places out of line.
.macro PERLIN id
    fabs  d3, d0
    fabs  d4, d1
    fabs  d5, d2
    fcmp  d3, d25
    fccmp d4, d25, #0, mi
    fccmp d5, d25, #0, mi
    b.pl  Lwrap_\id
Lwrapped_\id:
    ; cell, and offset inside it
    ldp   d3, d4, [x1, #PN_OX]
    ldr   d5, [x1, #PN_OZ]
    add   x12, x1, #PN_PERM
    fadd  d0, d0, d3
    fadd  d1, d1, d4
    fadd  d2, d2, d5
    frintm d3, d0
    frintm d4, d1
    frintm d5, d2
    fcvtzs w9, d3
    fcvtzs w10, d4
    fcvtzs w11, d5
    fsub  d0, d0, d3
    fsub  d1, d1, d4
    fsub  d2, d2, d5
    ; hash the corners: perm[perm[perm[x] + y] + z]. Neighbours along an axis are adjacent
    ; bytes, and perm[256] = perm[0], so the last load takes both z corners at once.
    add   x9, x12, w9, uxtb
    ldrb  w13, [x9]
    ldrb  w14, [x9, #1]
    add   w13, w13, w10
    add   w14, w14, w10
    add   x13, x12, w13, uxtb
    add   x14, x12, w14, uxtb
    ldrb  w15, [x13]                ; x0 y0
    ldrb  w13, [x13, #1]            ; x0 y1
    ldrb  w16, [x14]                ; x1 y0
    ldrb  w14, [x14, #1]            ; x1 y1
    add   w15, w15, w11
    add   w13, w13, w11
    add   w16, w16, w11
    add   w14, w14, w11
    and   w15, w15, #255
    and   w13, w13, #255
    and   w16, w16, #255
    and   w14, w14, #255
    ldrh  w15, [x12, x15]
    ldrh  w13, [x12, x13]
    ldrh  w16, [x12, x16]
    ldrh  w14, [x12, x14]
    orr   w15, w15, w13, lsl #16
    orr   w16, w16, w14, lsl #16
    orr   x15, x15, x16, lsl #32
    fmov  d3, x15                   ; bytes: x0 (y0z0 y0z1 y1z0 y1z1), then x1
    ; v0 = offsets as floats (x, y, z, 0), v4 and v5 = half of them and half of them minus one
    zip1  v0.2d, v0.2d, v1.2d
    fcvtn v0.2s, v0.2d
    fcvt  s2, d2
    mov   v0.d[1], v2.d[0]
    fmul  v4.4s, v0.4s, v21.4s
    fsub  v5.4s, v4.4s, v21.4s
    zip1  v6.4s, v4.4s, v5.4s
    zip2  v20.4s, v4.4s, v5.4s
    zip2  v6.4s, v6.4s, v6.4s       ; y of the four corners: y0 y0 y1 y1
    dup   v20.2d, v20.d[0]          ; z: z0 z1 z0 z1
    ; v7 = smoothstep = ((t*t)*t) * (t*(t*6 - 15) + 10) for the three axes
    fmul  v7.4s, v0.4s, v0.4s
    fmul  v16.4s, v0.4s, v24.4s
    fmul  v7.4s, v7.4s, v0.4s
    fsub  v16.4s, v16.4s, v23.4s
    fmul  v16.4s, v0.4s, v16.4s
    fadd  v16.4s, v16.4s, v22.4s
    fmul  v7.4s, v7.4s, v16.4s
    ; gradient components, then (gx*x + gy*y) + gz*z: v1 for the x=0 corners, v17 for x=1
    and   v3.16b, v3.16b, v26.16b
    tbl   v17.16b, {v31.16b}, v3.16b
    tbl   v18.16b, {v30.16b}, v3.16b
    tbl   v19.16b, {v29.16b}, v3.16b
    tbl   v1.16b, {v17.16b}, v28.16b
    tbl   v17.16b, {v17.16b}, v27.16b
    tbl   v2.16b, {v18.16b}, v28.16b
    tbl   v18.16b, {v18.16b}, v27.16b
    tbl   v16.16b, {v19.16b}, v28.16b
    tbl   v19.16b, {v19.16b}, v27.16b
    fmul  v1.4s, v1.4s, v4.s[0]
    fmul  v17.4s, v17.4s, v5.s[0]
    fmul  v2.4s, v2.4s, v6.4s
    fmul  v18.4s, v18.4s, v6.4s
    fmul  v16.4s, v16.4s, v20.4s
    fmul  v19.4s, v19.4s, v20.4s
    fadd  v1.4s, v1.4s, v2.4s
    fadd  v17.4s, v17.4s, v18.4s
    fadd  v1.4s, v1.4s, v16.4s
    fadd  v17.4s, v17.4s, v19.4s
    ; interpolate along x, y, z: start + fade * (end - start)
    fsub  v17.4s, v17.4s, v1.4s
    fmul  v17.4s, v17.4s, v7.s[0]
    fadd  v1.4s, v1.4s, v17.4s
    dup   v2.2d, v1.d[1]
    fsub  v2.2s, v2.2s, v1.2s
    fmul  v2.2s, v2.2s, v7.s[1]
    fadd  v1.2s, v1.2s, v2.2s
    dup   v2.2s, v1.s[1]
    fsub  s2, s2, s1
    fmul  s2, s2, v7.s[2]
    fadd  s0, s1, s2
.endm

; Wraps d0, d1, d2 into -2^24 .. 2^24: v - floor(v / 2^25 + 0.5) * 2^25. Leaves coordinates inside
; the range as they are, so one far axis can send all three here. Multiplying by 2^-25 is exact.
.macro PERLIN_WRAP id
Lwrap_\id:
    mov   x9, #0x3e60000000000000   ; 2^-25
    fmov  d3, x9
    mov   x9, #0x4180000000000000   ; 2^25
    fmov  d4, x9
    fmov  d5, #0.5
.irp r, d0, d1, d2
    fmul  d6, \r, d3
    fadd  d6, d6, d5
    frintm d6, d6
    fmul  d6, d6, d4
    fsub  \r, \r, d6
.endr
    b     Lwrapped_\id
.endm

; _perlin_init(PN*, XR*): three offsets in 0..256 and a shuffled permutation. _simplex_init is the same.
FN _simplex_init
FN _perlin_init
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, #0
1:  mov x0, x20
    bl _xr_double
    mov x9, #0x4070000000000000     ; 256.0
    fmov d1, x9
    fmul d0, d0, d1
    str d0, [x19, x21, lsl #3]
    add x21, x21, #1
    cmp x21, #3
    b.ne 1b
    add x22, x19, #PN_PERM
    mov x9, #0
2:  strb w9, [x22, x9]
    add x9, x9, #1
    cmp x9, #256
    b.ne 2b
    ; swap entry i with one at or after it. The last bound is 1 and still draws.
    mov x21, #0
3:  mov x0, x20
    mov w9, #256
    sub w1, w9, w21
    bl _xr_bound
    add x9, x21, w0, uxtw
    ldrb w10, [x22, x21]
    ldrb w11, [x22, x9]
    strb w11, [x22, x21]
    strb w10, [x22, x9]
    add x21, x21, #1
    cmp x21, #256
    b.ne 3b
    ldrb w9, [x22]                  ; perm[256] = perm[0], and clear the padding
    str x9, [x22, #256]
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _perlin_get2(PN*, d0 x, d1 z) -> s0: get3 at y = 0
    .p2align 6
FN _perlin_get2
    fmov d2, d1
    movi d1, #0
; _perlin_get3(PN*, d0 x, d1 y, d2 z) -> s0
FN _perlin_get3
    mov x1, x0
    PERLIN_CONSTS
    PERLIN single
    ret
    PERLIN_WRAP single

; _normal_get2(NN*, d0 x, d1 z) -> s0: get3 at y = 0
    .p2align 6
FN _normal_get2
    fmov d2, d1
    movi d1, #0
; _normal_get3(NN*, d0 x, d1 y, d2 z) -> s0: sum over the layers, in order from 0.0, of
; amplitude * perlin(point * frequency)
FN _normal_get3
    stp d8, d9, [sp, #-32]!
    stp d10, d11, [sp, #16]
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    movi d11, #0
    ldr x2, [x0, #NN_COUNT]
    add x1, x0, #NN_LAYERS+NL_PERLIN
    cbz x2, 2f
    PERLIN_CONSTS
1:  ldr d3, [x1, #NL_FREQ-NL_PERLIN]
    fmul d0, d8, d3
    fmul d1, d9, d3
    fmul d2, d10, d3
    PERLIN layer
    ldr s1, [x1, #NL_AMP-NL_PERLIN]
    add x1, x1, #NL_SIZE
    fmul s0, s1, s0
    fadd s11, s11, s0
    subs x2, x2, #1
    b.ne 1b
2:  fmov s0, s11
    ldp d10, d11, [sp, #16]
    ldp d8, d9, [sp], #32
    ret
    PERLIN_WRAP layer

; sum d16 += contribution of one simplex corner. px, py: offset from the corner in d registers,
; g: x register with the hash byte. Uses x13 = gradients, w14 = 171, w15 = 12, d17 = 0.5.
.macro CORNER px, py, g
    mul   w9, w\g, w14              ; hash % 12, from hash * 171 >> 11 = hash / 12
    lsr   w9, w9, #11
    msub  w9, w9, w15, w\g
    add   x9, x13, x9, lsl #5
    fmul  d18, \px, \px
    fmul  d19, \py, \py
    fsub  d18, d17, d18
    fsub  d18, d18, d19             ; attenuation = 0.5 - x*x - y*y
    ldp   d20, d21, [x9]
    ldr   d22, [x9, #16]
    fmul  d20, d20, \px
    fmul  d21, d21, \py
    fadd  d20, d20, d21
    fadd  d20, d20, d22
    fmul  d19, d18, d18
    fmul  d19, d19, d19
    fmul  d19, d19, d20
    fcmp  d18, #0.0                 ; negative gives +0, NaN stays
    movi  d20, #0
    fcsel d19, d20, d19, mi
.endm

; _simplex_get2(PN*, d0 x, d1 y) -> d0
FN _simplex_get2
    ldp   d2, d3, [x0, #PN_OX]
    ADR   x9, Lsimplex_consts
    ldp   d4, d5, [x9]              ; skew, unskew
    ldp   d6, d7, [x9, #16]         ; 2*unskew, 70
    ADR   x13, Lsimplex_grads
    add   x12, x0, #PN_PERM
    mov   w14, #171
    mov   w15, #12
    fmov  d17, #0.5
    fadd  d0, d0, d2
    fadd  d1, d1, d3
    ; cell (i, j) on the skewed grid, and the offset from its corner
    fadd  d2, d0, d1
    fmul  d2, d2, d4
    fadd  d3, d0, d2
    fadd  d4, d1, d2
    fcvtms w10, d3
    fcvtms w11, d4
    add   w9, w10, w11
    scvtf d2, w9
    fmul  d2, d2, d5
    scvtf d3, w10
    scvtf d4, w11
    fsub  d3, d3, d2
    fsub  d4, d4, d2
    fsub  d0, d0, d3
    fsub  d1, d1, d4
    ; the middle corner is (1,0) when x > y, else (0,1)
    fcmp  d0, d1
    cset  w1, gt
    eor   w2, w1, #1
    and   w10, w10, #255
    and   w11, w11, #255
    add   x11, x12, x11
    ldrb  w3, [x11]                 ; perm[j]
    ldrb  w4, [x11, #1]             ; perm[j+1]
    csel  w5, w3, w4, gt
    add   w3, w3, w10
    add   w5, w5, w10
    add   w5, w5, w1
    add   w4, w4, w10
    add   w4, w4, #1
    and   w3, w3, #255
    and   w5, w5, #255
    and   w4, w4, #255
    ldrb  w3, [x12, x3]
    ldrb  w5, [x12, x5]
    ldrb  w4, [x12, x4]
    CORNER d0, d1, 3
    fmov  d16, d19
    scvtf d2, w1
    scvtf d3, w2
    fsub  d2, d0, d2
    fsub  d3, d1, d3
    fadd  d2, d2, d5
    fadd  d3, d3, d5
    CORNER d2, d3, 5
    fadd  d16, d16, d19
    fmov  d4, #1.0
    fsub  d2, d0, d4
    fsub  d3, d1, d4
    fadd  d2, d2, d6
    fadd  d3, d3, d6
    CORNER d2, d3, 4
    fadd  d16, d16, d19
    fmul  d0, d7, d16
    ret

; w0 -> d0 = 2^w0, exact, with subnormals, 0 and infinity
Lpow2:
    cmp  w0, #-1022
    b.lt 1f
    cmp  w0, #1023
    b.gt 2f
    add  w9, w0, #1023
    lsl  x9, x9, #52
    fmov d0, x9
    ret
1:  movi d0, #0
    adds w9, w0, #1074
    b.mi 3f
    mov  x10, #1
    lsl  x9, x10, x9
    fmov d0, x9
    ret
2:  mov  x9, #0x7ff0000000000000
    fmov d0, x9
3:  ret

; build_octaves + sum_abs + normalization_factor. d0 = amplitude of the first octave,
; x22 = amplitudes, w23 = count -> d0 = normalization factor. Leaf. Zero octaves add nothing.
Lfactor:
    ADR  x9, Lnormal_consts
    ldp  d16, d17, [x9]             ; 0.27.., 1/3
    ldr  d18, [x9, #16]             ; sqrt 2
    fmov d19, #0.5
    movi d1, #0                     ; compensated sum of |amplitude|
    movi d2, #0                     ; its correction
    movi d3, #0                     ; variance
    mov  w10, #0
1:  ldr  d4, [x22, w10, uxtw #3]
    fcmp d4, #0.0
    b.eq 2f
    fmul d4, d0, d4
    fabs d4, d4
    fsub d5, d4, d2                 ; adjusted
    fadd d6, d1, d5                 ; next
    fsub d7, d6, d1
    fsub d2, d7, d5
    fmov d1, d6
    fmul d4, d16, d4
    fmul d4, d4, d4
    fadd d3, d3, d4
2:  fmul d0, d0, d19
    add  w10, w10, #1
    cmp  w10, w23
    b.ne 1b
    fsub d1, d1, d2
    fsqrt d3, d3
    movi d0, #0
    fcmp d3, #0.0
    b.eq 3f
    fmul d1, d1, d17
    fmul d3, d3, d18
    fdiv d0, d1, d3
3:  ret

; _normal_init(NN*, XR*, w2 base octave, const double *amps, w4 count): NormalNoise::create_parity,
; then create. At most 16 nonzero amplitudes (NN has room for 32 layers), and they must be finite.
.set NI_FIRST, 0
.set NI_SECOND, 16
.set NI_XR, 32
.set NI_NAME, 64
FN _normal_init
    ENTER 96
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    mov w23, w4
    cmp w23, #1
    b.lt 8f
    cmp w23, #1023
    b.gt 8f
    ; first and last nonzero amplitude, and how many there are
    mov w24, #-1
    mov w25, #-1
    mov w26, #0
    mov w9, #0
1:  ldr d0, [x22, w9, uxtw #3]
    fcmp d0, #0.0
    b.eq 2f
    cmn w24, #1
    csel w24, w9, w24, eq
    mov w25, w9
    add w26, w26, #1
2:  add w9, w9, #1
    cmp w9, w23
    b.ne 1b
    cmp w26, #16
    b.gt 8f
    ; d9 = 2^(count-1) / (2^count - 1), the share of the first octave
    mov w0, w23
    bl Lpow2
    fmov d1, #1.0
    fsub d8, d0, d1
    sub w0, w23, #1
    bl Lpow2
    fdiv d9, d0, d8
    ; base amplitude = parity factor / plain factor, or 1 when all amplitudes are zero:
    ; 0.5 * (1/3) / (0.1 * (1 + 1 / (last - first + 1)))
    fmov d0, d9
    bl Lfactor
    fmov d3, #1.0
    fcmp d0, #0.0
    b.eq 3f
    ADR x9, Lnormal_consts
    ldr d1, [x9, #8]
    ldr d2, [x9, #24]
    fmov d4, #0.5
    fmul d1, d4, d1
    sub w9, w25, w24
    add w9, w9, #1
    scvtf d4, w9
    fdiv d4, d3, d4
    fadd d4, d3, d4
    fmul d2, d2, d4
    fdiv d1, d1, d2
    fdiv d3, d1, d0
3:  fmul d9, d3, d9                 ; amplitude of the first octave
    fmov d0, d9
    bl Lfactor
    fmov d10, d0                    ; normalization factor
    mov w0, w21
    bl Lpow2
    fmov d8, d0                     ; frequency of the first octave
    ; both forks happen even when no octave follows
    mov x0, x20
    add x1, sp, #NI_FIRST
    bl _xr_fork_pos
    mov x0, x20
    add x1, sp, #NI_SECOND
    bl _xr_fork_pos
    ; two layers per nonzero octave, a then b, each from a generator named after the octave
    lsl w9, w26, #1
    str x9, [x19, #NN_COUNT]
    str xzr, [x19, #NN_COUNT+8]
    add x27, x19, #NN_LAYERS
    MOV64 x9, 0x005f65766174636f    ; "octave_"
    str x9, [sp, #NI_NAME]
    mov w24, #0
4:  ldr d0, [x22, w24, uxtw #3]
    fcmp d0, #0.0
    b.eq 6f
    fmul d0, d9, d0
    fmul d0, d10, d0
    fcvt s0, d0
    ADR x9, Lnormal_consts
    ldr d1, [x9, #32]
    fmul d1, d8, d1
    str d8, [x27, #NL_FREQ]
    str d1, [x27, #NL_SIZE+NL_FREQ]
    str xzr, [x27, #NL_AMP]
    str xzr, [x27, #NL_SIZE+NL_AMP]
    str s0, [x27, #NL_AMP]
    str s0, [x27, #NL_SIZE+NL_AMP]
    add w9, w21, w24
    sxtw x1, w9
    add x0, sp, #NI_NAME+7
    bl _rt_itoa
    mov x25, #0
5:  add x0, sp, #NI_XR
    add x1, sp, x25                 ; NI_FIRST, then NI_SECOND
    add x2, sp, #NI_NAME
    bl _xr_hash
    add x0, x27, #NL_PERLIN
    add x1, sp, #NI_XR
    bl _perlin_init
    add x27, x27, #NL_SIZE
    add x25, x25, #16
    cmp x25, #32
    b.ne 5b
6:  fadd d8, d8, d8
    fmov d0, #0.5
    fmul d9, d9, d0
    add w24, w24, #1
    cmp w24, w23
    b.ne 4b
    LEAVE
8:  CSTR x0, "_normal_init: needs 1 to 16 octaves"
    b _rt_panic
