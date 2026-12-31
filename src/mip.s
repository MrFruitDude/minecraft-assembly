; The mip levels of a tile as the game's MipmapGenerator makes them. tiles.s uses it for resource packs.
.include "macros.inc"
.include "mip.inc"

.macro FK r, bits
    MOV32 w16, \bits
    fmov \r, w16
.endm

.zerofill __DATA,__bss,to_linear,512,3          ; u16[256]: a channel in linear light, 0..1023
.zerofill __DATA,__bss,to_srgb,1024,3           ; u8[1024], back
.zerofill __DATA,__bss,mip_ready,4,2
.text
.p2align 2

; _mip_open(): the two colour tables. Main thread, before the first _mip_chain
FN _mip_open
    ENTER
    ADR x19, mip_ready
    ldr w9, [x19]
    cbnz w9, 9f
    ADR x20, to_linear
    mov w21, #0
1:  ucvtf s0, w21
    FK s1, 0x437f0000               ; 255
    fdiv s0, s0, s1
    FK s1, 0x3d25aee6               ; 0.04045
    fcmp s0, s1
    b.ge 2f
    FK s1, 0x414eb852               ; 12.92
    fdiv s0, s0, s1
    b 3f
2:  fcvt d0, s0
    MOV64 x9, 0x3fac28f5c28f5c29    ; 0.055
    fmov d1, x9
    fadd d0, d0, d1
    MOV64 x9, 0x3ff0e147ae147ae1    ; 1.055
    fmov d1, x9
    fdiv d0, d0, d1
    MOV64 x9, 0x4003333333333333    ; 2.4
    fmov d1, x9
    bl _pow
    fcvt s0, d0
3:  FK s1, 0x447fc000               ; 1023
    fmul s0, s0, s1
    fcvt d0, s0
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w9, d0
    strh w9, [x20, w21, uxtw #1]
    add w21, w21, #1
    cmp w21, #256
    b.lo 1b
    ADR x20, to_srgb
    mov w21, #0
4:  ucvtf s0, w21
    FK s1, 0x447fc000
    fdiv s0, s0, s1
    FK s1, 0x3b4d2e1c               ; 0.0031308
    fcmp s0, s1
    b.ge 5f
    FK s1, 0x414eb852
    fmul s0, s0, s1
    b 6f
5:  fcvt d0, s0
    MOV64 x9, 0x3fdaaaaaaaaaaaab    ; 0.4166666666666667
    fmov d1, x9
    bl _pow
    MOV64 x9, 0x3ff0e147ae147ae1
    fmov d1, x9
    fmul d0, d0, d1
    MOV64 x9, 0x3fac28f5c28f5c29
    fmov d1, x9
    fsub d0, d0, d1
    fcvt s0, d0
6:  FK s1, 0x437f0000
    fmul s0, s0, s1
    fcvt d0, s0
    fmov d1, #0.5
    fadd d0, d0, d1
    fcvtms w9, d0
    strb w9, [x20, w21, uxtw]
    add w21, w21, #1
    cmp w21, #1024
    b.lo 4b
    mov w9, #1
    str w9, [x19]
9:  LEAVE

; _mip_chain(const u8 *rgba, w1 side, const MS*, u8 *out, u8 *scratch): out gets the picture and all its smaller
; levels down to 1x1, one after another (mipmap.rs generate). side is a power of two up to 256; scratch has
; 5 * side * side bytes. Any thread.
FN _mip_chain
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    ldr w24, [x21, #MS_NATIVE]
    cbz w24, 1f
    sub w9, w24, #1
    tst w24, w9
    b.ne 1f
    cmp w24, w20
    b.lo 2f
1:  mov w24, w20
2:  mov x25, x22                    ; the levels above its own size come first
    mov w9, w20
3:  cmp w9, w24
    b.eq 4f
    mul w10, w9, w9
    add x25, x25, w10, uxtw #2
    lsr w9, w9, #1
    b 3b
4:  udiv w26, w20, w24              ; the picture at its own size
    mov x9, x25
    mov w10, #0
5:  mul w11, w10, w26
    mul w11, w11, w20
    add x11, x19, w11, uxtw #2
    mov w12, w24
6:  ldr w13, [x11]
    add x11, x11, w26, uxtw #2
    str w13, [x9], #4
    subs w12, w12, #1
    b.ne 6b
    add w10, w10, #1
    cmp w10, w24
    b.lo 5b
    mov x0, x25
    mov w1, w24
    mov x2, x21
    mov x3, x23
    bl levels
7:  cmp w20, w24                    ; and enlarged again
    b.eq 9f
    udiv w26, w20, w24
    mov w10, #0
8:  udiv w11, w10, w26
    mul w11, w11, w24
    add x11, x25, w11, uxtw #2
    mov w12, #0
81: udiv w13, w12, w26
    ldr w13, [x11, w13, uxtw #2]
    str w13, [x22], #4
    add w12, w12, #1
    cmp w12, w20
    b.lo 81b
    add w10, w10, #1
    cmp w10, w20
    b.lo 8b
    lsr w20, w20, #1
    b 7b
9:  LEAVE

; levels(x0 picture, w1 side, x2 MS, x3 scratch): the smaller levels, behind the picture (generate_native)
levels:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    ldr w23, [x21, #MS_STRAT]
    ldr w9, [x21, #MS_FLAGS]
    cbnz w23, 1f
    tst w9, #MSF_HOLES
    mov w23, #1
    cinc w23, w23, ne
1:  tbnz w9, #1, 3f                 ; MSF_ITEM
    cmp w23, #2
    b.lo 3f
    mov x0, x19
    mov w1, w20
    mov x2, x22
    cmp w23, #4
    b.eq 2f
    bl solidify
    b 3f
2:  bl fill_dark
3:  fmov s8, #0.5
    FK s9, 0x3e99999a               ; 0.3
    cmp w23, #3
    fcsel s8, s9, s8, eq
    cmp w23, #2
    b.lo 4f
    mov x0, x19
    mov w1, w20
    fmov s0, s8
    fmov s1, #1.0
    mov x2, x22
    bl coverage
    fmov s9, s0
4:  cmp w20, #1
    b.eq 9f
    mul w9, w20, w20
    add x24, x19, w9, uxtw #2
    mov x0, x19
    mov w1, w20
    mov x2, x24
    cmp w23, #4
    b.eq 5f
    bl halve
    b 6f
5:  bl halve_dark
6:  mov x19, x24
    lsr w20, w20, #1
    cmp w23, #2
    b.lo 4b
    mov x0, x19
    mov w1, w20
    mov x2, x22
    fmov s0, s9
    fmov s1, s8
    ldr s2, [x21, #MS_BIAS]
    bl to_coverage
    b 4b
9:  LEAVE

; halve(x0 picture, w1 side, x2 out): each texel the mean of four in linear light (ARGB.meanLinear). Leaf
halve:
    ADR x3, to_linear
    ADR x4, to_srgb
    lsl x5, x1, #2                  ; bytes of a row
    lsr w6, w1, #1                  ; rows left
1:  lsr w7, w1, #1
2:  ldp w8, w9, [x0]
    add x10, x0, x5
    ldp w10, w11, [x10]
    add x0, x0, #8
    mov w17, #0                     ; the new texel
.irp sh, 0, 8, 16
    ubfx w12, w8, #\sh, #8
    ubfx w13, w9, #\sh, #8
    ldrh w12, [x3, w12, uxtw #1]
    ubfx w14, w10, #\sh, #8
    ldrh w13, [x3, w13, uxtw #1]
    ubfx w15, w11, #\sh, #8
    ldrh w14, [x3, w14, uxtw #1]
    ldrh w15, [x3, w15, uxtw #1]
    add w12, w12, w13
    add w14, w14, w15
    add w12, w12, w14
    lsr w12, w12, #2
    ldrb w12, [x4, w12, uxtw]
    orr w17, w17, w12, lsl #\sh
.endr
    lsr w12, w8, #24
    add w12, w12, w9, lsr #24
    add w12, w12, w10, lsr #24
    add w12, w12, w11, lsr #24
    lsr w12, w12, #2
    orr w17, w17, w12, lsl #24
    str w17, [x2], #4
    subs w7, w7, #1
    b.ne 2b
    add x0, x0, x5
    subs w6, w6, #1
    b.ne 1b
    ret

; halve_dark(x0 picture, w1 side, x2 out): the visible texels' mean, the others count as black
; (darkenedAlphaBlend). Leaf
halve_dark:
    ADR x3, to_linear
    ADR x4, to_srgb
    lsl x5, x1, #2
    lsr w6, w1, #1
    FK s16, 0x447fc000              ; 1023
    fmov s17, #4.0
1:  lsr w7, w1, #1
2:  ldp w8, w9, [x0]
    add x10, x0, x5
    ldp w10, w11, [x10]
    add x0, x0, #8
    movi v0.4s, #0
.irp r, w8, w9, w10, w11
    lsr w12, \r, #24
    cbz w12, 3f
    ubfx w13, \r, #0, #8
    ldrh w13, [x3, w13, uxtw #1]
    ins v1.s[0], w13
    ubfx w13, \r, #8, #8
    ldrh w13, [x3, w13, uxtw #1]
    ins v1.s[1], w13
    ubfx w13, \r, #16, #8
    ldrh w13, [x3, w13, uxtw #1]
    ins v1.s[2], w13
    ldrh w13, [x3, w12, uxtw #1]
    ins v1.s[3], w13
    ucvtf v1.4s, v1.4s
    dup v2.4s, v16.s[0]
    fdiv v1.4s, v1.4s, v2.4s
    fadd v0.4s, v0.4s, v1.4s
3:
.endr
    dup v2.4s, v17.s[0]
    fdiv v0.4s, v0.4s, v2.4s
    fmul v0.4s, v0.4s, v16.s[0]
    fcvtms v0.4s, v0.4s
    mov w17, #0
.irp i, 0, 1, 2, 3
    umov w12, v0.s[\i]
    ldrb w12, [x4, w12, uxtw]
    orr w17, w17, w12, lsl #(\i * 8)
.endr
    str w17, [x2], #4
    subs w7, w7, #1
    b.ne 2b
    add x0, x0, x5
    subs w6, w6, #1
    b.ne 1b
    ret

; solidify(x0 picture, w1 side, x2 scratch): transparent texels take the colour of the nearest visible one, in the
; order of TextureUtil.solidify: a queue filled column by column, then right, left, down, up. Leaf
solidify:
    mul w3, w1, w1
    add x4, x2, w3, uxtw #2         ; u8 seen[], behind the queue
    mov w5, #0                      ; queued
    mov w6, #0                      ; x
1:  mov w7, #0                      ; y
2:  madd w8, w7, w1, w6
    ldr w9, [x0, w8, uxtw #2]
    lsr w10, w9, #24
    cmp w10, #0
    cset w10, ne
    strb w10, [x4, w8, uxtw]
    cbz w10, 3f
    str w8, [x2, w5, uxtw #2]
    add w5, w5, #1
3:  add w7, w7, #1
    cmp w7, w1
    b.lo 2b
    add w6, w6, #1
    cmp w6, w1
    b.lo 1b
    cbz w5, 8f
    cmp w5, w3
    b.eq 9f
    mov w6, #0                      ; taken from the queue
    sub w17, w1, #1
4:  cmp w6, w5
    b.hs 9f
    ldr w8, [x2, w6, uxtw #2]
    add w6, w6, #1
    ldr w9, [x0, w8, uxtw #2]
    and w9, w9, #0xffffff
    udiv w10, w8, w1                ; y
    msub w11, w10, w1, w8           ; x
    cmp w11, w17
    b.hs 5f
    add w12, w8, #1
    ldrb w13, [x4, w12, uxtw]
    cbnz w13, 5f
    str w9, [x0, w12, uxtw #2]
    mov w13, #1
    strb w13, [x4, w12, uxtw]
    str w12, [x2, w5, uxtw #2]
    add w5, w5, #1
5:  cbz w11, 6f
    sub w12, w8, #1
    ldrb w13, [x4, w12, uxtw]
    cbnz w13, 6f
    str w9, [x0, w12, uxtw #2]
    mov w13, #1
    strb w13, [x4, w12, uxtw]
    str w12, [x2, w5, uxtw #2]
    add w5, w5, #1
6:  cmp w10, w17
    b.hs 7f
    add w12, w8, w1
    ldrb w13, [x4, w12, uxtw]
    cbnz w13, 7f
    str w9, [x0, w12, uxtw #2]
    mov w13, #1
    strb w13, [x4, w12, uxtw]
    str w12, [x2, w5, uxtw #2]
    add w5, w5, #1
7:  cbz w10, 4b
    sub w12, w8, w1
    ldrb w13, [x4, w12, uxtw]
    cbnz w13, 4b
    str w9, [x0, w12, uxtw #2]
    mov w13, #1
    strb w13, [x4, w12, uxtw]
    str w12, [x2, w5, uxtw #2]
    add w5, w5, #1
    b 4b
8:  str wzr, [x0], #4               ; nothing visible at all: black
    subs w3, w3, #1
    b.ne 8b
9:  ret

; fill_dark(x0 picture, w1 side): transparent texels take three quarters of the darkest visible colour
; (fillEmptyAreasWithDarkColor). Leaf
fill_dark:
    mul w3, w1, w1
    mov w4, #-1                     ; darkest, white without any
    MOV32 w5, 0x7fffffff
    mov w6, #0                      ; x
1:  mov w7, #0                      ; y
2:  madd w8, w7, w1, w6
    ldr w9, [x0, w8, uxtw #2]
    lsr w10, w9, #24
    cbz w10, 3f
    and w10, w9, #255
    ubfx w11, w9, #8, #8
    add w10, w10, w11
    ubfx w11, w9, #16, #8
    add w10, w10, w11
    cmp w10, w5
    csel w5, w10, w5, lt
    csel w4, w9, w4, lt
3:  add w7, w7, #1
    cmp w7, w1
    b.lo 2b
    add w6, w6, #1
    cmp w6, w1
    b.lo 1b
    mov w9, #0
.irp sh, 0, 8, 16
    ubfx w10, w4, #\sh, #8
    add w10, w10, w10, lsl #1
    lsr w10, w10, #2
    orr w9, w9, w10, lsl #\sh
.endr
4:  ldr w10, [x0]
    lsr w11, w10, #24
    cmp w11, #0
    csel w10, w9, w10, eq
    str w10, [x0], #4
    subs w3, w3, #1
    b.ne 4b
    ret

; coverage(x0 picture, w1 side, s0 reference, s1 scale, x2 scratch) -> s0 the part of the picture whose scaled alpha
; passes the reference, four by four samples between the texels (alphaTestCoverage). NaN for side 1. Leaf
coverage:
    mul w3, w1, w1
    mov x4, x2
    FK s2, 0x437f0000
    dup v2.4s, v2.s[0]
    movi v3.4s, #0
    fmov v4.4s, #1.0
    cmp w1, #1
    b.eq 9f
1:  ldr q5, [x0], #16
    ushr v5.4s, v5.4s, #24
    ucvtf v5.4s, v5.4s
    fdiv v5.4s, v5.4s, v2.4s
    fmul v5.4s, v5.4s, v1.s[0]
    fmaxnm v5.4s, v5.4s, v3.4s
    fminnm v5.4s, v5.4s, v4.4s
    str q5, [x4], #16
    subs w3, w3, #4
    b.ne 1b
    ADR x5, fx
    ldp q20, q21, [x5]              ; the places between two texels, and one minus them
    mov w6, #0                      ; sixteenths
    sub w7, w1, #1
    mov w8, w7                      ; rows left
    lsl x9, x1, #2
2:  mov w10, w7
    add x11, x2, x9
    mov x12, x2
3:  ldp s2, s3, [x12]
    ldp s4, s5, [x11]
    add x12, x12, #4
    add x11, x11, #4
    fminnm s6, s2, s3
    fminnm s7, s4, s5
    fminnm s6, s6, s7
    fcmp s6, s0
    b.gt 5f
    fmaxnm s6, s2, s3
    fmaxnm s7, s4, s5
    fmaxnm s6, s6, s7
    fcmp s6, s0
    b.ls 6f
    fmul v2.4s, v21.4s, v2.s[0]
    fmul v3.4s, v20.4s, v3.s[0]
    fmul v4.4s, v21.4s, v4.s[0]
    fmul v5.4s, v20.4s, v5.s[0]
    movi v18.4s, #0
    dup v19.4s, v0.s[0]
.irp i, 0, 1, 2, 3
    fmul v6.4s, v2.4s, v21.s[\i]
    fmul v7.4s, v3.4s, v21.s[\i]
    fadd v6.4s, v6.4s, v7.4s
    fmul v7.4s, v4.4s, v20.s[\i]
    fadd v6.4s, v6.4s, v7.4s
    fmul v7.4s, v5.4s, v20.s[\i]
    fadd v6.4s, v6.4s, v7.4s
    fcmgt v6.4s, v6.4s, v19.4s
    sub v18.4s, v18.4s, v6.4s
.endr
    addv s18, v18.4s
    fmov w13, s18
    add w6, w6, w13
    b 6f
5:  add w6, w6, #16
6:  subs w10, w10, #1
    b.ne 3b
    add x2, x2, x9
    subs w8, w8, #1
    b.ne 2b
    ucvtf s0, w6                    ; below 2^24, exact
    fmov s1, #16.0
    fdiv s0, s0, s1
    mul w7, w7, w7
    ucvtf s1, w7
    fdiv s0, s0, s1
    ret
9:  FK s0, 0x7fc00000
    ret

; to_coverage(x0 picture, w1 side, x2 scratch, s0 wanted, s1 reference, s2 bias): scales the alphas so that as large
; a part passes as wanted, in five steps (scaleAlphaToCoverage)
to_coverage:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    fmov s8, s0
    fmov s9, s1
    fmov s10, s2
    movi d11, #0                    ; smallest scale
    fmov s12, #4.0                  ; largest
    fmov s13, #1.0                  ; this one
    fmov s14, #1.0                  ; the best
    FK s15, 0x7f7fffff              ; its error
    mov w22, #5
1:  mov x0, x19
    mov w1, w20
    fmov s0, s9
    fmov s1, s13
    mov x2, x21
    bl coverage
    fabd s1, s0, s8
    fcmp s1, s15
    fcsel s15, s1, s15, mi
    fcsel s14, s13, s14, mi
    fcmp s0, s8
    b.mi 2f
    b.gt 3f
    b 5f                            ; equal, or no number
2:  fmov s11, s13
    b 4f
3:  fmov s12, s13
4:  fadd s13, s11, s12
    fmov s0, #0.5
    fmul s13, s13, s0
    subs w22, w22, #1
    b.ne 1b
5:  mul w9, w20, w20
    FK s1, 0x437f0000
    FK s2, 0x3ccccccd               ; 0.025
    movi d3, #0
    fmov s4, #1.0
6:  ldrb w10, [x19, #3]
    ucvtf s0, w10
    fdiv s0, s0, s1
    fmul s0, s0, s14
    fadd s0, s0, s10
    fadd s0, s0, s2
    fmaxnm s0, s0, s3
    fminnm s0, s0, s4
    fmul s0, s0, s1
    fcvtzu w10, s0
    strb w10, [x19, #3]
    add x19, x19, #4
    subs w9, w9, #1
    b.ne 6b
    LEAVE

.section __TEXT,__const
.p2align 4
fx: .float 0.125, 0.375, 0.625, 0.875
    .float 0.875, 0.625, 0.375, 0.125
.text
.p2align 2
