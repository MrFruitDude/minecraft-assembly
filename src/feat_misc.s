; Overworld surface features, and the exact sin/cos/pow (horizon-core jmath, aarch64) for all
; four feat_*.s files.
; Port of horizon-world/src/worldgen. See docs/PARITY-features2.md.
.include "feat2.inc"
.include "structure.inc"

; ---------------------------------------------------------------- exact math
.section __TEXT,__const
.p2align 3
Ltrig:
    .quad 0x3ff921fb54400000        ; 0   PIO2_1
    .quad 0x3dd0b4611a626331        ; 8   PIO2_1T
    .quad 0x3dd0b4611a600000        ; 16  PIO2_2
    .quad 0x3ba3198a2e037073        ; 24  PIO2_2T
    .quad 0x3ba3198a2e000000        ; 32  PIO2_3
    .quad 0x397b839a252049c1        ; 40  PIO2_3T
    .quad 0x3fe45f306dc9c883        ; 48  2/pi
    .quad 0                         ; 56
    .quad 0xbfc5555555555549        ; 64  S1
    .quad 0x3f8111111110f8a6        ; 72  S2
    .quad 0xbf2a01a019c161d5        ; 80  S3
    .quad 0x3ec71de357b1fe7d        ; 88  S4
    .quad 0xbe5ae5e68a2b9ceb        ; 96  S5
    .quad 0x3de5d93a5acfd57c        ; 104 S6
    .quad 0x3fa555555555554c        ; 112 C1
    .quad 0xbf56c16c16c15177        ; 120 C2
    .quad 0x3efa01a019cb1590        ; 128 C3
    .quad 0xbe927e4f809c52ad        ; 136 C4
    .quad 0x3e21ee9ebdb4b1c4        ; 144 C5
    .quad 0xbda8fae9be8838d4        ; 152 C6
Lnpio2_hw:                          ; high words of n * pi/2, n = 1..32
    .long 0x3ff921fb, 0x400921fb, 0x4012d97c, 0x401921fb, 0x401f6a7a, 0x4022d97c, 0x4025fdbb, 0x402921fb
    .long 0x402c463a, 0x402f6a7a, 0x4031475c, 0x4032d97c, 0x40346b9c, 0x4035fdbb, 0x40378fdb, 0x403921fb
    .long 0x403ab41b, 0x403c463a, 0x403dd85a, 0x403f6a7a, 0x40407e4c, 0x4041475c, 0x4042106c, 0x4042d97c
    .long 0x4043a28c, 0x40446b9c, 0x404534ac, 0x4045fdbb, 0x4046c6cb, 0x40478fdb, 0x404858eb, 0x404921fb
.p2align 3
Lpow:
    .quad 0x3fe3333333333303        ; 0   L1
    .quad 0x3fdb6db6db6fabff        ; 8   L2
    .quad 0x3fd55555518f264d        ; 16  L3
    .quad 0x3fd17460a91d4101        ; 24  L4
    .quad 0x3fcd864a93c9db65        ; 32  L5
    .quad 0x3fca7e284a454eef        ; 40  L6
    .quad 0x3fc555555555553e        ; 48  P1
    .quad 0xbf66c16c16bebd93        ; 56  P2
    .quad 0x3f11566aaf25de2c        ; 64  P3
    .quad 0xbebbbd41c5d26bf1        ; 72  P4
    .quad 0x3e66376972bea4d0        ; 80  P5
    .quad 0x3fe62e42fefa39ef        ; 88  LG2
    .quad 0x3fe62e4300000000        ; 96  LG2_H
    .quad 0xbe205c610ca86c39        ; 104 LG2_L
    .quad 0x3feec709dc3a03fd        ; 112 CP
    .quad 0x3feec709e0000000        ; 120 CP_H
    .quad 0xbe3e2fe0145b01f5        ; 128 CP_L
    .quad 0x3fe2b80340000000        ; 136 DP_H[1]
    .quad 0x3e4cfdeb43cfd006        ; 144 DP_L[1]
.text

; Reduces d0 for 2^-27 <= |x| <= 2^19 pi/2: x - n pi/2 = d0 + d1, w11 = n.
; w10 = high word, w9 = the same without sign, x12 = Ltrig. rem_pio2_fma.
Lrem_pio2:
    fabs d0, d0                     ; the negative side is the exact mirror image
    MOV32 w13, 0x4002d97c
    cmp w9, w13
    b.ge 2f
    ldp d2, d3, [x12]
    fsub d4, d0, d2                 ; z = |x| - PIO2_1
    MOV32 w13, 0x3ff921fb
    cmp w9, w13
    b.ne 1f
    ldp d2, d3, [x12, #16]
    fsub d4, d4, d2
1:  fsub d0, d4, d3                 ; y0 = z - tail
    fsub d1, d4, d0
    fsub d1, d1, d3
    mov w11, #1
    b 5f
2:  ldr d2, [x12, #48]
    fmov d3, #0.5
    fmadd d2, d0, d2, d3
    fcvtzs w11, d2
    scvtf d2, w11                   ; fnum
    ldp d4, d5, [x12]
    fmsub d6, d2, d4, d0            ; r = t - fnum * PIO2_1
    fmul d7, d2, d5                 ; w
    fsub d3, d6, d7                 ; y0
    cmp w11, #32
    b.gt 3f
    ADR x13, Lnpio2_hw
    sub w14, w11, #1
    ldr w14, [x13, w14, uxtw #2]
    cmp w14, w9
    b.ne 4f
3:  lsr w14, w9, #20                ; j
    fmov x13, d3
    ubfx x13, x13, #52, #11
    sub w13, w14, w13
    cmp w13, #16
    b.le 4f
    fmov d1, d6                     ; t = r
    ldp d4, d5, [x12, #16]
    fmul d16, d2, d4                ; w2
    fsub d6, d1, d16
    fsub d17, d1, d6
    fsub d17, d16, d17
    fmadd d7, d2, d5, d17
    fsub d3, d6, d7
    fmov x13, d3
    ubfx x13, x13, #52, #11
    sub w13, w14, w13
    cmp w13, #49
    b.le 4f
    fmov d1, d6
    ldp d4, d5, [x12, #32]
    fmul d16, d2, d4
    fsub d6, d1, d16
    fsub d17, d1, d6
    fsub d17, d16, d17
    fmadd d7, d2, d5, d17
    fsub d3, d6, d7
4:  fsub d1, d6, d3
    fsub d1, d1, d7
    fmov d0, d3
5:  tbz w10, #31, 6f
    fneg d0, d0
    fneg d1, d1
    neg w11, w11
6:  ret

; sin(d0 + d1) of a reduced argument -> d0. sin_kernel_fma, reduced.
Lsin_red:
    fmul d2, d0, d0                 ; z
    fmul d3, d2, d0                 ; v
    ldp d4, d5, [x12, #96]          ; S5, S6
    fmadd d4, d2, d5, d4
    ldp d6, d5, [x12, #80]          ; S3, S4
    fmadd d4, d2, d4, d5
    fmadd d4, d2, d4, d6
    ldp d6, d5, [x12, #64]          ; S1, S2
    fmadd d4, d2, d4, d5            ; r
    fmov d5, #0.5
    fmul d5, d5, d1
    fmsub d5, d3, d4, d5            ; t = y/2 - v r
    fmsub d5, d2, d5, d1            ; u = y - z t
    fmadd d5, d3, d6, d5            ; v S1 + u
    fadd d0, d0, d5
    ret

; cos(d0 + d1) -> d0; w9 = the caller's high word without sign. cos_kernel_fma.
Lcos_red:
    fmul d2, d0, d0                 ; z
    ldp d4, d5, [x12, #144]         ; C5, C6
    fmadd d4, d2, d5, d4
    ldp d6, d5, [x12, #128]         ; C3, C4
    fmadd d4, d2, d4, d5
    fmadd d4, d2, d4, d6
    ldp d6, d5, [x12, #112]         ; C1, C2
    fmadd d4, d2, d4, d5
    fmadd d4, d2, d4, d6            ; p
    fmul d5, d0, d1                 ; x y
    fmul d6, d2, d2                 ; z^2
    fmov d7, #0.5
    fmov d16, #1.0
    MOV32 w13, 0x3fd33333
    cmp w9, w13
    b.gt 1f
    fmsub d5, d6, d4, d5            ; x y - zz p
    fmadd d5, d7, d2, d5
    fsub d0, d16, d5
    ret
1:  fmov d17, #0.28125
    mov w13, #0x3fe90000
    cmp w9, w13
    b.gt 2f
    sub w13, w9, #0x200, lsl #12
    lsl x13, x13, #32
    fmov d17, x13                   ; |x| / 4 cut to its high word
2:  fnmsub d7, d7, d2, d17          ; hz = z/2 - qx
    fsub d16, d16, d17              ; 1 - qx
    fnmsub d5, d6, d4, d5           ; zz p - x y
    fsub d7, d7, d5
    fsub d0, d16, d7
    ret

; _fj_sin(d0) -> d0. Java's Math.sin on aarch64 (jmath/fdlibm.rs sin_fma), |x| < 1.6e6.
; Uses x9-x14, d0-d7, d16, d17.
FN _fj_sin
    fmov x10, d0
    lsr x10, x10, #32
    and w9, w10, #0x7fffffff
    mov w13, #0x3e400000
    cmp w9, w13
    b.lt 9f
    ADR x12, Ltrig
    MOV32 w13, 0x3fe921fb
    cmp w9, w13
    b.gt 1f
    fmul d2, d0, d0                 ; not reduced: x + v (S1 + z r)
    fmul d3, d2, d0
    ldp d4, d5, [x12, #96]
    fmadd d4, d2, d5, d4
    ldp d6, d5, [x12, #80]
    fmadd d4, d2, d4, d5
    fmadd d4, d2, d4, d6
    ldp d6, d5, [x12, #64]
    fmadd d4, d2, d4, d5
    fmadd d4, d2, d4, d6
    fmadd d0, d3, d4, d0
9:  ret
1:  str x30, [sp, #-16]!
    bl Lrem_pio2
    ldr x30, [sp], #16
    b Lquadrant

; _fj_cos(d0) -> d0. Java's Math.cos on aarch64 (jmath/fdlibm.rs cos_fma), |x| < 1.6e6.
FN _fj_cos
    fmov x10, d0
    lsr x10, x10, #32
    and w9, w10, #0x7fffffff
    mov w13, #0x3e400000
    cmp w9, w13
    b.ge 1f
    fmov d0, #1.0
    ret
1:  ADR x12, Ltrig
    MOV32 w13, 0x3fe921fb
    cmp w9, w13
    b.gt 2f
    movi d1, #0
    b Lcos_red
2:  str x30, [sp, #-16]!
    bl Lrem_pio2
    ldr x30, [sp], #16
    add w11, w11, #1                ; cos is sin a quadrant later
; sin of the reduced d0 + d1 in quadrant w11 & 3
Lquadrant:
    str x30, [sp, #-16]!
    tbnz w11, #0, 1f
    bl Lsin_red
    b 2f
1:  bl Lcos_red
2:  tbz w11, #1, 3f
    fneg d0, d0
3:  ldr x30, [sp], #16
    ret

; _fj_pow(d0 x, d1 y) -> d0, for normal x > 0, y no integer or half, |y| < 2^31 and a result in
; range. The libm crate's pow (fdlibm e_pow.c), unfused; jmath::pow on aarch64.
; Uses x9-x15, d0-d7, d16-d31.
FN _fj_pow
    fmov x9, d0
    mov x10, #0x3ff0000000000000
    cmp x9, x10
    b.eq 9f                         ; 1 ^ y = 1
    ADR x12, Lpow
    lsr x10, x9, #32
    lsr w11, w10, #20
    sub w11, w11, #1023             ; n
    and w13, w10, #0xfffff          ; j
    orr w10, w13, #0x3ff00000
    movi d31, #0                    ; DP_H[k]
    movi d30, #0                    ; DP_L[k]
    fmov d29, #1.0                  ; BP[k]
    mov w14, #0                     ; k
    MOV32 w15, 0x3988e
    cmp w13, w15
    b.le 1f
    MOV32 w15, 0xbb67a
    cmp w13, w15
    b.ge 0f
    mov w14, #1
    fmov d29, #1.5
    ldp d31, d30, [x12, #136]
    b 1f
0:  add w11, w11, #1
    sub w10, w10, #0x100, lsl #12
1:  bfi x9, x10, #32, #32
    fmov d0, x9                     ; ax, normalized
    fsub d2, d0, d29                ; u
    fadd d3, d0, d29
    fmov d28, #1.0
    fdiv d3, d28, d3                ; v
    fmul d4, d2, d3                 ; ss
    fmov x9, d4
    and x9, x9, #0xffffffff00000000
    fmov d5, x9                     ; s_h
    lsr w13, w10, #1
    orr w13, w13, #0x20000000
    add w13, w13, #0x80, lsl #12
    add w13, w13, w14, lsl #18
    lsl x13, x13, #32
    fmov d6, x13                    ; t_h
    fsub d7, d6, d29
    fsub d7, d0, d7                 ; t_l
    fmul d16, d5, d6
    fsub d16, d2, d16
    fmul d17, d5, d7
    fsub d16, d16, d17
    fmul d16, d3, d16               ; s_l
    fmul d17, d4, d4                ; s2
    ldp d18, d19, [x12, #32]        ; L5, L6
    fmul d19, d17, d19
    fadd d19, d18, d19
    ldp d18, d20, [x12, #16]        ; L3, L4
    fmul d19, d17, d19
    fadd d19, d20, d19
    fmul d19, d17, d19
    fadd d19, d18, d19
    ldp d18, d20, [x12]             ; L1, L2
    fmul d19, d17, d19
    fadd d19, d20, d19
    fmul d19, d17, d19
    fadd d19, d18, d19
    fmul d18, d17, d17
    fmul d19, d18, d19              ; r
    fadd d18, d5, d4
    fmul d18, d16, d18
    fadd d19, d19, d18              ; r += s_l (s_h + ss)
    fmul d17, d5, d5                ; s_h^2
    fmov d20, #3.0
    fadd d18, d20, d17
    fadd d18, d18, d19
    fmov x9, d18
    and x9, x9, #0xffffffff00000000
    fmov d6, x9                     ; t_h
    fsub d18, d6, d20
    fsub d18, d18, d17
    fsub d7, d19, d18               ; t_l
    fmul d2, d5, d6                 ; u = s_h t_h
    fmul d3, d16, d6
    fmul d18, d7, d4
    fadd d3, d3, d18                ; v = s_l t_h + t_l ss
    fadd d18, d2, d3
    fmov x9, d18
    and x9, x9, #0xffffffff00000000
    fmov d16, x9                    ; p_h
    fsub d17, d16, d2
    fsub d17, d3, d17               ; p_l
    ldp d18, d19, [x12, #112]       ; CP, CP_H
    ldr d20, [x12, #128]            ; CP_L
    fmul d19, d19, d16              ; z_h
    fmul d20, d20, d16
    fmul d18, d17, d18
    fadd d20, d20, d18
    fadd d20, d20, d30              ; z_l
    scvtf d21, w11                  ; t = n
    fadd d22, d19, d20
    fadd d22, d22, d31
    fadd d22, d22, d21
    fmov x9, d22
    and x9, x9, #0xffffffff00000000
    fmov d22, x9                    ; t1
    fsub d23, d22, d21
    fsub d23, d23, d31
    fsub d23, d23, d19
    fsub d23, d20, d23              ; t2
    ; y (t1 + t2) in two parts
    fmov x9, d1
    and x9, x9, #0xffffffff00000000
    fmov d2, x9                     ; y1
    fsub d3, d1, d2
    fmul d3, d3, d22
    fmul d4, d1, d23
    fadd d3, d3, d4                 ; p_l
    fmul d4, d2, d22                ; p_h
    fadd d5, d3, d4                 ; z
    fmov x9, d5
    asr x10, x9, #32                ; j
    and w13, w10, #0x7fffffff       ; i
    mov w11, #0                     ; n
    mov w14, #0x3fe00000
    cmp w13, w14
    b.le 2f
    lsr w14, w13, #20
    sub w14, w14, #1023             ; k
    mov w15, #0x100000
    add w9, w14, #1
    asr w15, w15, w9
    add w11, w10, w15               ; n = j + (0x100000 >> (k + 1))
    and w14, w11, #0x7fffffff
    lsr w14, w14, #20
    sub w14, w14, #1023             ; k of n
    mov w15, #0xfffff
    asr w15, w15, w14
    bic w15, w11, w15
    lsl x15, x15, #32
    fmov d6, x15                    ; t
    and w11, w11, #0xfffff
    orr w11, w11, #0x100000
    mov w15, #20
    sub w15, w15, w14
    asr w11, w11, w15
    tbz w10, #31, 3f
    neg w11, w11
3:  fsub d4, d4, d6                 ; p_h -= t
2:  fadd d6, d3, d4
    fmov x9, d6
    and x9, x9, #0xffffffff00000000
    fmov d6, x9                     ; t
    ldp d16, d17, [x12, #88]        ; LG2, LG2_H
    ldr d18, [x12, #104]            ; LG2_L
    fmul d2, d6, d17                ; u
    fsub d7, d6, d4
    fsub d7, d3, d7
    fmul d7, d7, d16
    fmul d18, d6, d18
    fadd d7, d7, d18                ; v
    fadd d5, d2, d7                 ; z
    fsub d16, d5, d2
    fsub d16, d7, d16               ; w
    fmul d6, d5, d5                 ; t = z^2
    ldp d17, d18, [x12, #72]        ; P4, P5
    fmul d18, d6, d18
    fadd d18, d17, d18
    ldp d17, d19, [x12, #56]        ; P2, P3
    fmul d18, d6, d18
    fadd d18, d19, d18
    fmul d18, d6, d18
    fadd d18, d17, d18
    ldr d17, [x12, #48]             ; P1
    fmul d18, d6, d18
    fadd d18, d17, d18
    fmul d18, d6, d18
    fsub d18, d5, d18               ; t1
    fmul d19, d5, d18
    fmov d20, #2.0
    fsub d20, d18, d20
    fdiv d19, d19, d20
    fmul d20, d5, d16
    fadd d20, d16, d20
    fsub d19, d19, d20              ; r
    fsub d19, d19, d5
    fsub d0, d28, d19               ; 1 - (r - z)
    fmov x9, d0
    lsl x11, x11, #52
    add x9, x9, x11                 ; times 2^n
    fmov d0, x9
9:  ret

; ---------------------------------------------------------------- shared
.section __TEXT,__const
.p2align 4
; Direction::ALL: down, up, north, south, west, east as i32 x, y, z, 0
.globl _f2_dirs
_f2_dirs:
    .long 0, -1, 0, 0,  0, 1, 0, 0,  0, 0, -1, 0,  0, 0, 1, 0,  -1, 0, 0, 0,  1, 0, 0, 0
; HORIZONTAL: north, east, south, west
.globl _f2_horiz
_f2_horiz:
    .byte 2, 5, 3, 4
; clockwise, then counterclockwise, by direction
.globl _f2_turn
_f2_turn:
    .byte 0, 1, 5, 4, 2, 3
    .byte 0, 1, 4, 5, 3, 2
.text

; _f2_attach(x0 DW*, w1 x, w2 y, w3 z, w4 direction) -> w0. Can a face of a multiface block or vine at
; x, y, z hold on to its neighbour in that direction? attachment_at. The framework asks the neighbour.
FN _f2_attach
    ADR x9, _f2_dirs
    add x9, x9, w4, uxtw #4
    ldp w10, w11, [x9]
    ldr w9, [x9, #8]
    add w1, w1, w10
    add w2, w2, w11
    add w3, w3, w9
    eor w4, w4, #1
    b _dc_attach

; _f2_markabove(x0 DW*, w1 x, w2 y, w3 z): markAboveForPostProcessing (cave.rs mark_above)
FN _f2_markabove
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl 1f
    cbz w0, 2f
    bl 1f
2:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
1:  str x30, [sp, #-16]!            ; one block up: w0 = 0 when it is air, else marked
    add w21, w21, #1
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbnz w9, #0, 3f                 ; SFL_AIR
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov x0, x19
    bl _dc_mark
    mov w0, #1
    b 4f
3:  mov w0, #0
4:  ldr x30, [sp], #16
    ret

; ---- NBT for _dc_be and _dc_ent: leaf writers, x0 = where to write -> x0 behind it. Clobber w9-w12 ----
; _f2_ntag(x0, w1 tag type, x2 name cstr)
FN _f2_ntag
    strb w1, [x0], #1
    mov x1, x2
; _f2_nstr(x0, x1 cstr): length and bytes
FN _f2_nstr
    add x9, x0, #2
    mov x10, x9
1:  ldrb w11, [x1], #1
    cbz w11, 2f
    strb w11, [x10], #1
    b 1b
2:  sub x9, x10, x9
    rev16 w9, w9
    strh w9, [x0]
    mov x0, x10
    ret

; _f2_loot(x0 DW*, w1 x, w2 y, w3 z, x4 XR*, x5 loot table cstr): the chest at x, y, z takes the table and
; draws its seed; anything but a chest draws nothing. setBlockEntityLootTable.
FN _f2_loot
    ENTER 256
    mov x19, x0
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov x20, x4
    mov x21, x5
    bl _dc_get
    SFLAGS 9, 0, x19
    tbz w9, #24, 1f                 ; SFL_CHEST
    mov x0, sp
    mov w1, #8
    CSTR x2, "id"
    bl _f2_ntag
    CSTR x1, "minecraft:chest"
    bl _f2_nstr
    mov w1, #8
    CSTR x2, "LootTable"
    bl _f2_ntag
    mov x1, x21
    bl _f2_nstr
    mov w1, #4
    CSTR x2, "LootTableSeed"
    bl _f2_ntag
    mov x25, x0
    mov x0, x20
    bl _wr_long
    rev x0, x0
    str x0, [x25], #8
    strb wzr, [x25], #1
    mov x4, sp
    sub x5, x25, x4
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov x0, x19
    bl _dc_be
1:  LEAVE

; _f2_state(x0 cstr) -> w0 state; stops with the name when the pack has none. Init only.
FN _f2_state
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _st_find
    tbnz w0, #31, 1f
    ldp x29, x30, [sp], #32
    ret
1:  CSTR x0, "features: no block state "
    bl _rt_log
    ldr x0, [sp, #16]
    bl _rt_panic

; _f2_blocks(x0 DD*, x1 cstr "#minecraft:tag" or "minecraft:block") -> x0 BS*. Init only.
FN _f2_blocks
    stp x29, x30, [sp, #-(32 + JN_SIZE)]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x1
    bl _strlen
    movi v0.2d, #0
    stp q0, q0, [sp, #32]
    str q0, [sp, #64]
    mov w9, #JT_STR
    strb w9, [sp, #(32 + JN_TYPE)]
    str w0, [sp, #(32 + JN_LEN)]
    ldp x0, x1, [sp, #16]
    str x1, [sp, #(32 + JN_PTR)]
    add x1, sp, #32
    bl _fc_blocks
    ldp x29, x30, [sp], #(32 + JN_SIZE)
    ret

; ---------------------------------------------------------------- blue_ice (blue_ice.rs)
.set BI_BLUE, 0
.set BI_PACKED, 4
.set BI_ICE, 8
FEATURE "blue_ice", _blue_ice_compile, _blue_ice_place
FN _blue_ice_compile
    COMPILE 16
    CFGST "minecraft:blue_ice", BI_BLUE
    CFGST "minecraft:packed_ice", BI_PACKED
    CFGST "minecraft:ice", BI_ICE
    COMPILED

FN _blue_ice_place
    PLACE
    ldr x9, [x19, #DW_WG]
    ldr w9, [x9, #WG_SEA]
    cmp w23, w9
    b.ge 9f
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    tbnz w9, #6, 1f                 ; SFL_WATERBLOCK
    sub w2, w23, #1
    GET w22, w2, w24
    SFLAGS 9, 0, x19
    tbz w9, #6, 9f
1:  mov x25, #1
2:  GETDIR x25, w22, w23, w24
    ldr w9, [x21, #BI_PACKED]
    cmp w0, w9
    b.eq 3f
    add x25, x25, #1
    cmp x25, #6
    b.lo 2b
9:  RETURN 0
3:  ldr w4, [x21, #BI_BLUE]
    SET w22, w23, w24, w4, 2
    mov w28, #200
4:  RBOUND #5
    mov w26, w0
    RBOUND #6
    sub w26, w26, w0                ; dy
    mov w27, #3
    cmp w26, #2
    b.ge 5f
    add w9, w26, w26, lsr #31
    add w27, w27, w9, asr #1        ; radius
    cmp w27, #1
    b.lt 8f
5:  RBOUND w27
    mov w25, w0
    RBOUND w27
    sub w25, w25, w0
    add w25, w25, w22
    RBOUND w27
    mov w9, w0
    str w9, [x29, #160]             ; the unused end of ENTER's frame
    RBOUND w27
    ldr w9, [x29, #160]
    sub w27, w9, w0
    add w27, w27, w24
    add w26, w26, w23
    GET w25, w26, w27
    SFLAGS 9, 0, x19
    mov w10, #(SFL_AIR | SFL_WATERBLOCK)
    tst w9, w10
    b.ne 6f
    ldp w9, w10, [x21, #BI_PACKED]
    cmp w0, w9
    ccmp w0, w10, #4, ne
    b.ne 8f
6:  str xzr, [x29, #160]
7:  ldr x10, [x29, #160]
    GETDIR x10, w25, w26, w27
    ldr w4, [x21, #BI_BLUE]
    cmp w0, w4
    b.eq 71f
    ldr x9, [x29, #160]
    add x9, x9, #1
    str x9, [x29, #160]
    cmp x9, #6
    b.lo 7b
    b 8f
71: SET w25, w26, w27, w4, 2
8:  subs w28, w28, #1
    b.ne 4b
    RETURN 1

; ---------------------------------------------------------------- block_blob (block_blob.rs)
.set BB_ON, 0
.set BB_STATE, 8
FEATURE "block_blob", _block_blob_compile, _block_blob_place
FN _block_blob_compile
    COMPILE 16
    CFG _fc_pred, "can_place_on", BB_ON
    CFG _fc_state, "state", BB_STATE, w0
    COMPILED

FN _block_blob_place
    PLACE 16
1:  ldr w9, [x19, #DW_MINY]
    add w9, w9, #3
    cmp w23, w9
    b.gt 2f
    RETURN 0
2:  sub w4, w23, #1
    EVAL _fe_pred, BB_ON, w22, w4, w24
    cbnz w0, 3f
    sub w23, w23, #1
    b 1b
3:  mov w9, #3
    str w9, [sp]                    ; rounds
4:  RBOUND #2
    mov w25, w0                     ; rx, ry, rz
    RBOUND #2
    mov w26, w0
    RBOUND #2
    mov w27, w0
    add w9, w25, w26
    add w9, w9, w27
    scvtf s8, w9
    F32 s0, 0x3eaa7efa              ; 0.333
    fmul s8, s8, s0
    fmov s0, #0.5
    fadd s8, s8, s0
    fmul s8, s8, s8
    fcvt d8, s8                     ; radius squared
    neg w28, w27                    ; dz
5:  neg w10, w26                    ; dy
    str w10, [sp, #4]
6:  neg w9, w25                     ; dx
    str w9, [sp, #8]
7:  ldp w10, w9, [sp, #4]
    mul w11, w9, w9
    madd w11, w10, w10, w11
    madd w11, w28, w28, w11
    scvtf d0, w11
    fcmp d0, d8
    b.hi 8f
    add w1, w22, w9
    add w2, w23, w10
    add w3, w24, w28
    ldr w4, [x21, #BB_STATE]
    SET w1, w2, w3, w4, 3
8:  ldr w9, [sp, #8]
    add w9, w9, #1
    str w9, [sp, #8]
    cmp w9, w25
    b.le 7b
    ldr w9, [sp, #4]
    add w9, w9, #1
    str w9, [sp, #4]
    cmp w9, w26
    b.le 6b
    add w28, w28, #1
    cmp w28, w27
    b.le 5b
    RBOUND #2
    add w22, w22, w0
    sub w22, w22, #1
    RBOUND #2
    sub w23, w23, w0
    RBOUND #2
    add w24, w24, w0
    sub w24, w24, #1
    ldr w9, [sp]
    subs w9, w9, #1
    str w9, [sp]
    b.ne 4b
    RETURN 1

; ---------------------------------------------------------------- block_pile (block_pile.rs)
.set BL_PROV, 0
.set BL_PATH, 8
FEATURE "block_pile", _block_pile_compile, _block_pile_place
FN _block_pile_compile
    COMPILE 16
    CFG _fc_prov, "state_provider", BL_PROV
    CFGST "minecraft:dirt_path", BL_PATH
    COMPILED

FN _block_pile_place
    PLACE 16
    ldr w9, [x19, #DW_MINY]
    add w9, w9, #5
    cmp w23, w9
    b.ge 1f
    RETURN 0
1:  RBOUND #2
    add w25, w0, #2                 ; rx
    RBOUND #2
    add w26, w0, #2                 ; rz
    F64 d9, 0x3f9fbe76c8b43958      ; 0.031
    neg w28, w26                    ; dz
2:  str wzr, [sp]                   ; dy 0, 1
3:  neg w27, w25                    ; dx
4:  RFLOAT
    fmov s1, #10.0
    fmul s8, s0, s1
    RFLOAT
    fmov s1, #6.0
    fmul s0, s0, s1
    fsub s8, s8, s0                 ; threshold
    mul w9, w27, w27
    madd w9, w28, w28, w9
    scvtf s0, w9
    fcmp s0, s8
    b.ls 5f
    RFLOAT
    fcvt d0, s0
    fcmp d0, d9
    b.pl 8f
5:  add w1, w22, w27
    add w3, w24, w28
    ldr w2, [sp]
    add w2, w23, w2
    stp w1, w2, [sp, #4]
    str w3, [sp, #12]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbz w9, #0, 8f                  ; SFL_AIR
    ldp w1, w2, [sp, #4]
    ldr w3, [sp, #12]
    sub w2, w2, #1
    mov x0, x19
    bl _dc_get
    ldr w9, [x21, #BL_PATH]
    cmp w0, w9
    b.ne 6f
    RBOOL
    b 7f
6:  ldp w1, w2, [sp, #4]
    ldr w3, [sp, #12]
    sub w2, w2, #1
    mov w4, #1
    mov x0, x19
    bl _dc_sturdy
7:  cbz w0, 8f
    ldp w3, w4, [sp, #4]
    ldr w5, [sp, #12]
    EVAL _fe_state, BL_PROV, w3, w4, w5
    mov w4, w0
    ldp w1, w2, [sp, #4]
    ldr w3, [sp, #12]
    SET w1, w2, w3, w4, 260
8:  add w27, w27, #1
    cmp w27, w25
    b.le 4b
    ldr w9, [sp]
    eor w9, w9, #1
    str w9, [sp]
    cbnz w9, 3b
    add w28, w28, #1
    cmp w28, w26
    b.le 2b
    RETURN 1

; ---------------------------------------------------------------- bamboo (bamboo.rs)
.set BM_PODZOLSET, 0
.set BM_PROB, 8
.set BM_BAMBOO, 12
.set BM_TRUNK, 16
.set BM_CAPS, 20
.set BM_PODZOL, 32
FEATURE "bamboo", _bamboo_compile, _bamboo_place
FN _bamboo_compile
    COMPILE 48
    CFGSET "#minecraft:beneath_bamboo_podzol_replaceable", BM_PODZOLSET
    CFGF32 "probability", BM_PROB
    CFGST "minecraft:bamboo", BM_BAMBOO
    CFGST "minecraft:bamboo[age=1,leaves=none,stage=0]", BM_TRUNK
    CFGST "minecraft:bamboo[age=1,leaves=large,stage=1]", BM_CAPS
    CFGST "minecraft:bamboo[age=1,leaves=large,stage=0]", (BM_CAPS + 4)
    CFGST "minecraft:bamboo[age=1,leaves=small,stage=0]", (BM_CAPS + 8)
    CFGST "minecraft:podzol", BM_PODZOL
    COMPILED

FN _bamboo_place
    PLACE
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    tbnz w9, #0, 1f
    RETURN 0
1:  ldr w4, [x21, #BM_BAMBOO]
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov x0, x19
    bl _dc_survives
    cbz w0, 9f                      ; an air origin counts as placed
    RBOUND #12
    add w28, w0, #5                 ; height
    RFLOAT
    ldr s1, [x21, #BM_PROB]
    fcmp s0, s1
    b.pl 5f
    RBOUND #4
    add w25, w0, #1                 ; radius
    neg w26, w25                    ; dx
2:  neg w27, w25                    ; dz
3:  mul w9, w26, w26
    madd w9, w27, w27, w9
    mul w10, w25, w25
    cmp w9, w10
    b.gt 4f
    add w2, w22, w26
    add w3, w24, w27
    mov w1, #PH_SURFACE
    mov x0, x19
    bl _dc_heightat
    sub w2, w0, #1
    str w2, [x29, #160]
    add w1, w22, w26
    add w3, w24, w27
    mov x0, x19
    bl _dc_get
    ldr x9, [x21, #BM_PODZOLSET]
    BSHAS x9, 0, 10, 11
    b.eq 4f
    add w1, w22, w26
    ldr w2, [x29, #160]
    add w3, w24, w27
    ldr w4, [x21, #BM_PODZOL]
    SET w1, w2, w3, w4, 2
4:  add w27, w27, #1
    cmp w27, w25
    b.le 3b
    add w26, w26, #1
    cmp w26, w25
    b.le 2b
5:  mov w25, w23
6:  GET w22, w25, w24
    SFLAGS 9, 0, x19
    tbz w9, #0, 7f
    ldr w4, [x21, #BM_TRUNK]
    SET w22, w25, w24, w4, 2
    add w25, w25, #1
    subs w28, w28, #1
    b.ne 6b
7:  sub w9, w25, w23
    cmp w9, #3
    b.lt 9f
    add x26, x21, #BM_CAPS
    mov w27, #3
8:  ldr w4, [x26], #4
    SET w22, w25, w24, w4, 2
    sub w25, w25, #1
    subs w27, w27, #1
    b.ne 8b
9:  RETURN 1

; ---------------------------------------------------------------- iceberg (iceberg.rs)
.set IB_SNOWSET, 0
.set IB_STATE, 8
.set IB_PACKED, 12
.set IB_SNOWBLOCK, 16
.set IB_BLUE, 20
.set IB_ICE, 24
; locals, from x29
.set IL_OVER, -4                    ; height above the sea, and below it
.set IL_UNDER, -8
.set IL_WIDTH, -12
.set IL_A, -16                      ; half size of the loops
.set IL_ELL, -20                    ; 1: an ellipse
.set IL_EA, -24
.set IL_EC, -28
.set IL_SNOW, -32                   ; snow on top
.set IL_H, -36                      ; generate_block's height and a
.set IL_BA, -40
.set IL_LX, -44                     ; the hole's centre
.set IL_LZ, -48
.set IL_WET, -52                    ; carving under water
.set IL_CC, -56
.set IL_TMP, -60
.set IL_SIZE, 64
FEATURE "iceberg", _iceberg_compile, _iceberg_place
FN _iceberg_compile
    COMPILE 32
    CFGSET "minecraft:snow", IB_SNOWSET
    CFG _fc_state, "state", IB_STATE, w0
    CFGST "minecraft:packed_ice", IB_PACKED
    CFGST "minecraft:snow_block", IB_SNOWBLOCK
    CFGST "minecraft:blue_ice", IB_BLUE
    CFGST "minecraft:ice", IB_ICE
    COMPILED

.macro RDOUBLE
    mov x0, x20
    bl _wr_double
.endm
; Goes to \yes when state w0 is packed ice, blue ice or a snow block. Uses w9-w11.
.macro IS_BERG yes
    ldp w9, w10, [x21, #IB_PACKED]
    ldr w11, [x21, #IB_BLUE]
    cmp w0, w9
    ccmp w0, w10, #4, ne
    ccmp w0, w11, #4, ne
    b.eq \yes
.endm

; d0 = signed distance to the ellipse: w0 dx, w1 dz, w2 a, w3 c; d8 sin, d9 cos of its angle
Lib_ellipse:
    scvtf d0, w0
    scvtf d1, w1
    fmul d2, d0, d9
    fmul d3, d1, d8
    fsub d2, d2, d3
    scvtf d4, w2
    fdiv d2, d2, d4
    fmul d0, d0, d8
    fmul d1, d1, d9
    fadd d0, d0, d1
    scvtf d4, w3
    fdiv d0, d0, d4
    fmul d2, d2, d2
    fmul d0, d0, d0
    fadd d0, d2, d0
    fmov d1, #1.0
    fsub d0, d0, d1
    ret

; w28 = radius_round(w27 y, w0 height)
Lib_round:
    stp x30, x0, [sp, #-32]!
    RFLOAT
    fmov s1, #3.5
    fsub s0, s1, s0                 ; k
    ldr w9, [sp, #8]
    scvtf s1, w9
    fmul s1, s1, s0                 ; height * k
    str s1, [sp, #16]
    mul w10, w27, w27
    scvtf s2, w10
    fdiv s2, s2, s1
    str s2, [sp, #20]
    RBOUND #5
    add w9, w0, #15
    ldr w10, [sp, #8]
    cmp w10, w9
    b.le 1f
    RBOUND #6
    add w9, w0, #3
    add w10, w27, w27, lsr #31
    asr w10, w10, #1
    cmp w27, w9
    csel w10, w10, w27, lt
    scvtf s2, w10
    ldr s1, [sp, #16]
    F32 s3, 0x3ecccccd              ; 0.4
    fmul s1, s1, s3
    fdiv s2, s2, s1
    str s2, [sp, #20]
1:  ldr s2, [sp, #20]
    ldp x30, x0, [sp], #32
Lib_scale:                          ; ceil((1 - s2) * width / 2)
    fmov s0, #1.0
    fsub s0, s0, s2
    ldr w9, [x29, #IL_WIDTH]
    scvtf s1, w9
    fmul s0, s0, s1
    fmov s1, #0.5
    fmul s0, s0, s1
    fcvtps w28, s0
    ret

; w28 = radius_steep(-w27, w0 height)
Lib_steep:
    stp x30, x0, [sp, #-16]!
    RFLOAT
    fmov s1, #0.5
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s1, s0                 ; k
    ldp x30, x0, [sp], #16
    scvtf s1, w0
    fmul s1, s1, s0
    neg w9, w27
    scvtf s2, w9
    fdiv s2, s2, s1
    b Lib_scale

; generate_block at w25, w27, w26 with radius w28, IL_H and IL_BA
Lib_block:
    str x30, [sp, #-16]!
    ldr w9, [x29, #IL_ELL]
    cbz w9, 1f
    ldp w2, w9, [x29, #IL_BA]       ; a, height
    ldr w3, [x29, #IL_EC]
    sub w10, w9, w27
    cmp w27, #0
    ccmp w10, #3, #0, gt
    b.gt 0f                         ; not (y > 0 and height - y <= 3)
    cmp w27, #0
    b.le 0f
    sub w10, w10, #4
    add w3, w3, w10
0:  mov w0, w25
    mov w1, w26
    bl Lib_ellipse
    fcmp d0, #0.0
    b.pl 9f                         ; NaN is outside too
    fmov d10, d0
    fmov d11, #-0.5
    b 2f
1:  RFLOAT
    F32 s1, 0x3e4ccccd              ; 0.2
    F32 s2, 0x3f4ccccd              ; 0.8
    fmaxnm s0, s0, s1
    fminnm s0, s0, s2
    fmov s1, #10.0
    fmul s0, s1, s0
    scvtf s1, w28
    fdiv s0, s0, s1
    fcvt d0, s0
    mul w9, w25, w25
    scvtf d1, w9
    fadd d0, d0, d1
    mul w9, w26, w26
    scvtf d1, w9
    fadd d0, d0, d1
    mul w9, w28, w28
    scvtf d1, w9
    fsub d0, d0, d1
    fcmp d0, #0.0
    b.pl 9f
    fmov d10, d0
    RBOUND #3
    mov w9, #-6
    sub w9, w9, w0
    scvtf d11, w9
2:  fcmp d10, d11
    b.le 3f
    RDOUBLE
    F64 d1, 0x3feccccccccccccd      ; 0.9
    fcmp d0, d1
    b.gt 9f
3:  add w1, w22, w25
    add w2, w23, w27
    add w3, w24, w26
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    mov w12, #0                     ; water
    tbnz w9, #0, 4f
    ldr w10, [x21, #IB_SNOWBLOCK]
    ldr w11, [x21, #IB_ICE]
    cmp w0, w10
    ccmp w0, w11, #4, ne
    b.eq 4f
    tbz w9, #6, 9f                  ; SFL_WATERBLOCK
    mov w12, #1
4:  str w12, [x29, #IL_TMP]
    ldr w9, [x29, #IL_ELL]
    mov w10, #1                     ; randomness
    str w10, [sp, #8]
    cbz w9, 5f
    RDOUBLE
    F64 d1, 0x3fa999999999999a      ; 0.05
    fcmp d0, d1
    cset w10, gt
    str w10, [sp, #8]
5:  ldr w9, [x29, #IL_SNOW]
    ldr w10, [x29, #IL_TMP]
    bics wzr, w9, w10
    b.eq 7f
    ldr w9, [x29, #IL_H]
    ldr w10, [x29, #IL_ELL]
    add w10, w10, #2
    sdiv w9, w9, w10
    cmp w9, #1
    csinc w1, w9, wzr, gt
    mov x0, x20
    bl _wr_bound
    scvtf d0, w0
    ldr w9, [x29, #IL_H]
    scvtf d1, w9
    F64 d2, 0x3fe3333333333333      ; 0.6
    fmul d1, d1, d2
    fadd d0, d0, d1
    ldr w9, [x29, #IL_H]
    sub w9, w9, w27
    scvtf d1, w9
    fcmp d1, d0
    b.hi 7f
    ldr w9, [sp, #8]
    cbz w9, 7f
    ldr w4, [x21, #IB_SNOWBLOCK]
    b 8f
7:  ldr w4, [x21, #IB_STATE]
8:  add w1, w22, w25
    add w2, w23, w27
    add w3, w24, w26
    SET w1, w2, w3, w4, 3
9:  ldr x30, [sp], #16
    ret

; carve(radius w28, y w27): cuts the hole's layer. Uses w25, w26.
Lib_carve:
    str x30, [sp, #-16]!
    mov w10, #3
    ldr w9, [x29, #IL_EA]
    udiv w9, w9, w10
    add w9, w9, w28
    add w9, w9, #1
    str w9, [x29, #IL_BA]
    sub w9, w28, #3
    cmp w9, #3
    csel w9, w9, w10, lt
    ldr w10, [x29, #IL_EC]
    add w9, w9, w10, lsr #1
    sub w9, w9, #1
    str w9, [x29, #IL_CC]
    ldr w9, [x29, #IL_BA]
    cmp w9, #0
    b.le 9f
    neg w25, w9
1:  ldr w9, [x29, #IL_BA]
    neg w26, w9
2:  ldp w10, w9, [x29, #IL_LZ]
    sub w0, w25, w9
    sub w1, w26, w10
    ldr w2, [x29, #IL_BA]
    ldr w3, [x29, #IL_CC]
    bl Lib_ellipse
    fcmp d0, #0.0
    b.pl 8f
    add w1, w22, w25
    add w2, w23, w27
    add w3, w24, w26
    mov x0, x19
    bl _dc_get
    IS_BERG 3f
    b 8f
3:  add w1, w22, w25
    add w2, w23, w27
    add w3, w24, w26
    ldr x9, [x19, #DW_DD]
    ldr w10, [x29, #IL_WET]
    ldr w4, [x9, #DD_AIR]
    ldr w11, [x9, #DD_WATER]
    cmp w10, #0
    csel w4, w4, w11, eq
    SET w1, w2, w3, w4, 3
    ldr w10, [x29, #IL_WET]
    cbnz w10, 8f
    add w1, w22, w25
    add w2, w23, w27
    add w2, w2, #1
    add w3, w24, w26
    mov x0, x19
    bl _dc_get
    ldr x9, [x21, #IB_SNOWSET]
    BSHAS x9, 0, 10, 11
    b.eq 8f
    add w1, w22, w25
    add w2, w23, w27
    add w2, w2, #1
    add w3, w24, w26
    ldr x9, [x19, #DW_DD]
    ldr w4, [x9, #DD_AIR]
    SET w1, w2, w3, w4, 3
8:  add w26, w26, #1
    ldr w9, [x29, #IL_BA]
    cmp w26, w9
    b.lt 2b
    add w25, w25, #1
    cmp w25, w9
    b.lt 1b
9:  ldr x30, [sp], #16
    ret

; w0 = nextInt(max(w0, 1))
Lib_bound1:
    cmp w0, #1
    csinc w1, w0, wzr, gt
    mov x0, x20
    b _wr_bound

FN _iceberg_place
    PLACE IL_SIZE
    ldr x9, [x19, #DW_WG]
    ldr w23, [x9, #WG_SEA]
    RDOUBLE
    F64 d12, 0x3fe6666666666666     ; 0.7
    fcmp d0, d12
    cset w9, gt
    str w9, [x29, #IL_SNOW]
    RDOUBLE
    fadd d0, d0, d0
    F64 d13, 0x400921fb54442d18     ; pi
    fmul d14, d0, d13               ; angle
    RBOUND #5
    mov w9, #11
    sub w9, w9, w0
    str w9, [x29, #IL_EA]
    RBOUND #3
    add w9, w0, #3
    str w9, [x29, #IL_EC]
    RDOUBLE
    fcmp d0, d12
    cset w9, gt
    str w9, [x29, #IL_ELL]
    cbz w9, 1f
    RBOUND #6
    add w25, w0, #6                 ; over
    b 2f
1:  RBOUND #15
    add w25, w0, #3
    RDOUBLE
    F64 d1, 0x3feccccccccccccd      ; 0.9
    fcmp d0, d1
    b.le 2f
    RBOUND #19
    add w25, w25, w0
    add w25, w25, #7
2:  str w25, [x29, #IL_OVER]
    RBOUND #11
    add w9, w25, w0
    mov w10, #18
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x29, #IL_UNDER]
    RBOUND #7
    add w25, w25, w0
    RBOUND #5
    sub w9, w25, w0
    mov w10, #11
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x29, #IL_WIDTH]
    ldr w9, [x29, #IL_ELL]
    ldr w11, [x29, #IL_EA]
    cmp w9, #0
    csel w9, w11, w10, ne
    str w9, [x29, #IL_A]
    str w9, [x29, #IL_BA]
    fmov d0, d14
    bl _fj_sin
    fmov d8, d0
    fmov d0, d14
    bl _fj_cos
    fmov d9, d0

    ; above the sea
    ldr w9, [x29, #IL_OVER]
    str w9, [x29, #IL_H]
    ldr w9, [x29, #IL_A]
    neg w25, w9
3:  ldr w9, [x29, #IL_A]
    neg w26, w9
4:  mov w27, #0
5:  ldr w0, [x29, #IL_OVER]
    ldr w9, [x29, #IL_ELL]
    cbz w9, 6f
    mul w9, w27, w27
    scvtf s2, w9
    scvtf s1, w0
    fdiv s2, s2, s1
    bl Lib_scale
    b 7f
6:  bl Lib_round
    cmp w25, w28
    b.ge 8f
7:  bl Lib_block
8:  add w27, w27, #1
    ldr w9, [x29, #IL_OVER]
    cmp w27, w9
    b.lt 5b
    ldr w9, [x29, #IL_A]
    add w26, w26, #1
    cmp w26, w9
    b.lt 4b
    add w25, w25, #1
    cmp w25, w9
    b.lt 3b

    ; smooth
    ldr w9, [x29, #IL_WIDTH]
    add w9, w9, w9, lsr #31
    asr w9, w9, #1
    ldr w10, [x29, #IL_ELL]
    ldr w11, [x29, #IL_EA]
    cmp w10, #0
    csel w28, w9, w11, eq
    neg w25, w28
10: neg w26, w28
11: mov w27, #0
12: add w1, w22, w25
    add w2, w23, w27
    add w3, w24, w26
    mov x0, x19
    bl _dc_get
    mov w12, #1                     ; an iceberg state
    IS_BERG 13f
    mov w12, #0
    ldr x9, [x21, #IB_SNOWSET]
    BSHAS x9, 0, 10, 11
    b.eq 19f
13: str w12, [x29, #IL_TMP]
    add w1, w22, w25
    add w2, w23, w27
    sub w2, w2, #1
    add w3, w24, w26
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbz w9, #0, 14f
    bl Lib_air
    add w27, w27, #1
    bl Lib_air
    sub w27, w27, #1
    b 19f
14: ldr w12, [x29, #IL_TMP]
    cbz w12, 19f
    str wzr, [x29, #IL_TMP]         ; open sides
    mov w9, #2
    str w9, [x29, #IL_CC]           ; the order of the four reads does not matter
15: ldr w10, [x29, #IL_CC]
    add w11, w22, w25
    add w12, w23, w27
    add w13, w24, w26
    GETDIR x10, w11, w12, w13
    IS_BERG 16f
    ldr w9, [x29, #IL_TMP]
    add w9, w9, #1
    str w9, [x29, #IL_TMP]
16: ldr w9, [x29, #IL_CC]
    add w9, w9, #1
    str w9, [x29, #IL_CC]
    cmp w9, #6
    b.lo 15b
    ldr w9, [x29, #IL_TMP]
    cmp w9, #3
    b.lo 19f
    bl Lib_air
19: add w27, w27, #1
    ldr w9, [x29, #IL_OVER]
    cmp w27, w9
    b.le 12b
    add w26, w26, #1
    cmp w26, w28
    b.le 11b
    add w25, w25, #1
    cmp w25, w28
    b.le 10b

    ; below the sea
    ldr w9, [x29, #IL_UNDER]
    str w9, [x29, #IL_H]
    ldr w9, [x29, #IL_A]
    neg w25, w9
20: ldr w9, [x29, #IL_A]
    neg w26, w9
21: mov w27, #-1
22: ldr w0, [x29, #IL_UNDER]
    neg w9, w0
    cmp w27, w9
    b.le 25f
    ldr w10, [x29, #IL_A]
    ldr w9, [x29, #IL_ELL]
    cbz w9, 23f
    mul w9, w27, w27
    scvtf s2, w9
    scvtf s1, w0
    fmov s3, #8.0
    fmul s1, s1, s3
    fdiv s2, s2, s1
    fmov s0, #1.0
    fsub s0, s0, s2
    scvtf s1, w10
    fmul s0, s1, s0
    fcvtps w10, s0
23: str w10, [x29, #IL_BA]
    bl Lib_steep
    cmp w25, w28
    b.ge 24f
    bl Lib_block
24: sub w27, w27, #1
    b 22b
25: ldr w9, [x29, #IL_A]
    add w26, w26, #1
    cmp w26, w9
    b.lt 21b
    add w25, w25, #1
    cmp w25, w9
    b.lt 20b

    ; a hole
    RDOUBLE
    ldr w9, [x29, #IL_ELL]
    cbz w9, 26f
    F64 d12, 0x3fb999999999999a     ; 0.1
26: fcmp d0, d12
    b.le 40f
    RBOOL
    mov w9, #1
    cmp w0, #0
    csneg w25, w9, w9, eq           ; sign x
    RBOOL
    mov w9, #1
    cmp w0, #0
    csneg w26, w9, w9, eq           ; sign z
    bl Lib_off
    mov w27, w0
    bl Lib_off
    mov w28, w0
    ldr w9, [x29, #IL_ELL]
    cbz w9, 27f
    ldr w0, [x29, #IL_EA]
    sub w0, w0, #5
    bl Lib_bound1
    mov w27, w0
    mov w28, w0
    F64 d0, 0x3ff921fb54442d18      ; pi / 2
    fadd d14, d14, d0
    b 28f
27: RDOUBLE
    fadd d0, d0, d0
    fmul d14, d0, d13
28: mul w9, w25, w27
    str w9, [x29, #IL_LX]
    mul w9, w26, w28
    str w9, [x29, #IL_LZ]
    fmov d0, d14
    bl _fj_sin
    fmov d8, d0
    fmov d0, d14
    bl _fj_cos
    fmov d9, d0
    str wzr, [x29, #IL_WET]
    mov w27, #0
29: ldr w0, [x29, #IL_OVER]
    sub w9, w0, #3
    cmp w27, w9
    b.ge 30f
    bl Lib_round
    bl Lib_carve
    add w27, w27, #1
    b 29b
30: mov w9, #1
    str w9, [x29, #IL_WET]
    mov w27, #-1
31: RBOUND #5
    ldr w9, [x29, #IL_OVER]
    sub w9, w0, w9
    cmp w27, w9
    b.le 40f
    ldr w0, [x29, #IL_OVER]
    bl Lib_steep
    bl Lib_carve
    sub w27, w27, #1
    b 31b
40: RETURN 1

; air at w25, w27, w26
Lib_air:
    str x30, [sp, #-16]!
    add w1, w22, w25
    add w2, w23, w27
    add w3, w24, w26
    ldr x9, [x19, #DW_DD]
    ldr w4, [x9, #DD_AIR]
    SET w1, w2, w3, w4, 3
    ldr x30, [sp], #16
    ret

; w0 = the hole's offset on one axis
Lib_off:
    str x30, [sp, #-16]!
    ldr w9, [x29, #IL_WIDTH]
    add w9, w9, w9, lsr #31
    asr w9, w9, #1
    sub w0, w9, #2
    bl Lib_bound1
    str w0, [sp, #8]
    RBOOL
    cbz w0, 1f
    ldr w9, [x29, #IL_WIDTH]
    add w10, w9, w9, lsr #31
    asr w10, w10, #1
    sub w0, w9, w10
    sub w0, w0, #1
    bl Lib_bound1
    ldr w9, [x29, #IL_WIDTH]
    add w10, w9, w9, lsr #31
    asr w10, w10, #1
    add w10, w10, #1
    sub w0, w10, w0
    str w0, [sp, #8]
1:  ldr w0, [sp, #8]
    ldr x30, [sp], #16
    ret

; ---------------------------------------------------------------- spike (spike.rs)
.set SK_ON, 0
.set SK_REPL, 8
.set SK_STATE, 16
FEATURE "spike", _spike_compile, _spike_place
FN _spike_compile
    COMPILE 32
    CFG _fc_pred, "can_place_on", SK_ON
    CFG _fc_pred, "can_replace", SK_REPL
    CFG _fc_state, "state", SK_STATE, w0
    COMPILED

; Puts the ice at w1, w2, w3 when it may
Lsk_part:
    stp x30, x1, [sp, #-32]!
    stp w2, w3, [sp, #16]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbnz w9, #0, 1f
    ldr w3, [sp, #8]
    ldp w4, w5, [sp, #16]
    EVAL _fe_pred, SK_REPL, w3, w4, w5
    cbz w0, 2f
1:  ldr w1, [sp, #8]
    ldp w2, w3, [sp, #16]
    ldr w4, [x21, #SK_STATE]
    SET w1, w2, w3, w4, 3
2:  ldr x30, [sp], #32
    ret

FN _spike_place
    PLACE 32
    .set KL_HEIGHT, -4
    .set KL_BASE, -8
    .set KL_LAYER, -12
    .set KL_LEFT, -16
1:  GET w22, w23, w24
    SFLAGS 9, 0, x19
    tbz w9, #0, 2f
    ldr w9, [x19, #DW_MINY]
    add w9, w9, #2
    cmp w23, w9
    b.le 2f
    sub w23, w23, #1
    b 1b
2:  EVAL _fe_pred, SK_ON
    cbnz w0, 3f
    RETURN 0
3:  RBOUND #4
    add w23, w23, w0
    RBOUND #4
    add w25, w0, #7
    str w25, [x29, #KL_HEIGHT]
    RBOUND #2
    add w26, w0, w25, lsr #2
    str w26, [x29, #KL_BASE]
    cmp w26, #1
    b.le 4f
    RBOUND #60
    cbnz w0, 4f
    RBOUND #30
    add w23, w23, w0
    add w23, w23, #10
4:  str wzr, [x29, #KL_LAYER]
5:  ldp w9, w10, [x29, #KL_LAYER]   ; layer, base
    ldr w11, [x29, #KL_HEIGHT]
    scvtf s0, w9
    scvtf s1, w11
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0
    scvtf s1, w10
    fmul s8, s0, s1                 ; radius
    fcvtps w28, s8
    fmul s9, s8, s8
    neg w25, w28                    ; x
6:  neg w26, w28                    ; z
7:  cmp w25, #0
    cneg w9, w25, mi
    cmp w26, #0
    cneg w10, w26, mi
    scvtf s0, w9
    scvtf s1, w10
    fmov s2, #0.25
    fsub s0, s0, s2
    fsub s1, s1, s2
    fmul s0, s0, s0
    fmul s1, s1, s1
    fadd s0, s0, s1
    orr w11, w25, w26
    cbz w11, 71f
    fcmp s0, s9
    b.gt 8f
71: cmp w9, w28
    ccmp w10, w28, #4, ne
    b.ne 72f
    RFLOAT
    fmov s1, #0.75
    fcmp s0, s1
    b.gt 8f
72: ldr w9, [x29, #KL_LAYER]
    add w1, w22, w25
    add w2, w23, w9
    add w3, w24, w26
    bl Lsk_part
    ldr w9, [x29, #KL_LAYER]
    cbz w9, 8f
    cmp w28, #1
    b.le 8f
    add w1, w22, w25
    sub w2, w23, w9
    add w3, w24, w26
    bl Lsk_part
8:  add w26, w26, #1
    cmp w26, w28
    b.le 7b
    add w25, w25, #1
    cmp w25, w28
    b.le 6b
    ldr w9, [x29, #KL_LAYER]
    add w9, w9, #1
    str w9, [x29, #KL_LAYER]
    ldr w10, [x29, #KL_HEIGHT]
    cmp w9, w10
    b.lt 5b

    ldr w9, [x29, #KL_BASE]         ; roots: clamp(base - 1, 0, 1)
    cmp w9, #1
    cset w28, gt
    neg w25, w28
10: neg w26, w28
11: mov w9, #50
    str w9, [x29, #KL_LEFT]
    cmp w25, #0
    ccmp w26, #0, #4, ne
    b.eq 12f
    RBOUND #5
    str w0, [x29, #KL_LEFT]
12: sub w27, w23, #1                ; y
13: cmp w27, #50
    b.le 19f
    add w1, w22, w25
    add w3, w24, w26
    mov w2, w27
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbnz w9, #0, 14f
    ldr w9, [x21, #SK_STATE]
    cmp w0, w9
    b.eq 14f
    add w3, w22, w25
    add w5, w24, w26
    EVAL _fe_pred, SK_REPL, w3, w27, w5
    cbz w0, 19f
14: add w1, w22, w25
    add w3, w24, w26
    ldr w4, [x21, #SK_STATE]
    SET w1, w27, w3, w4, 3
    sub w27, w27, #1
    ldr w9, [x29, #KL_LEFT]
    sub w9, w9, #1
    str w9, [x29, #KL_LEFT]
    cmp w9, #0
    b.gt 13b
    RBOUND #5
    sub w27, w27, w0
    sub w27, w27, #1
    RBOUND #5
    str w0, [x29, #KL_LEFT]
    b 13b
19: add w26, w26, #1
    cmp w26, w28
    b.le 11b
    add w25, w25, #1
    cmp w25, w28
    b.le 10b
    RETURN 1

; ---------------------------------------------------------------- crevasse (crevasse.rs)
.set CV_CARVE, 0                    ; IP, IP, SP, SP, BP, BP
.set CV_FILL, 8
.set CV_SURFBLOCK, 16
.set CV_FILLBLOCK, 24
.set CV_CARVABLE, 32
.set CV_BARRIER, 40
.set CV_WIDTH, 48
.set CV_LENGTH, 52
.set CV_FOOT, 56
.set CV_RANGE1, 60                  ; cursor, column
.set CV_RANGE2, 64
.set CV_TWIST, 68
.set CV_TAPER, 72
.set CV_TURN, 76
FEATURE "crevasse", _crevasse_compile, _crevasse_place
FN _crevasse_compile
    COMPILE 80
    CFG _fc_int, "carve_depth", CV_CARVE
    CFG _fc_int, "fill_depth", CV_FILL
    CFG _fc_prov, "surface_block", CV_SURFBLOCK
    CFG _fc_prov, "fill_block", CV_FILLBLOCK
    CFG _fc_pred, "carvable_blocks", CV_CARVABLE
    CFG _fc_pred, "acceptable_barrier", CV_BARRIER
    CFGNUM _jd_i32, "max_width", CV_WIDTH, w0
    CFGNUM _jd_i32, "max_length", CV_LENGTH, w0
    CFGNUM _jd_i32, "min_footprint", CV_FOOT, w0
    CFGNUM _jd_i32, "cursor_surface_search_range", CV_RANGE1, w0
    CFGNUM _jd_i32, "column_surface_search_range", CV_RANGE2, w0
    CFGNUM _jd_f32, "twistiness", CV_TWIST, s0
    CFGNUM _jd_f32, "tapering", CV_TAPER, s0
    CFGNUM _jd_f32, "turn_factor", CV_TURN, s0
    ldp w9, w10, [x21, #CV_WIDTH]
    cmp w9, #8                      ; Horizon's own limits; the grid below relies on them
    ccmp w10, #16, #0, le
    b.le 1f
    CSTR x0, "crevasse: max_width or max_length out of range"
    bl _rt_panic
1:  COMPILED

; Columns: a grid of 32x32 around the origin instead of Java's TreeMap. Index x*32 + z keeps its order.
.set CC_Y, 0                        ; surface
.set CC_DEPTH, 4
.set CC_BLOCK, 8                    ; surface state
.set CC_ON, 12                      ; 0 none, 1 there, 2 connected to the origin
.set CVL_GRID, 16384
.set CVL_SIZE, (CVL_GRID + 2048 + 64)
.set VL_CARVE, -4                   ; locals from x29
.set VL_FILL, -8
.set VL_STEP, -12
.set VL_PREV, -16
.set VL_BX, -20
.set VL_BZ, -24
.set VL_ER, -28
.set VL_MAXD, -32
.set VL_SY, -36
.set VL_BRANCH, -40
.set VL_PLACE, -44
.set VL_FILLED, -48
.set VL_ANY, -52
.set VL_COUNT, -56
; x\r = the cell of block x, z (w registers). Uses w9.
.macro CELL r, x, z
    sub w\r, \x, w22
    add w\r, w\r, #16
    sub w9, \z, w24
    add w9, w9, #16
    add w\r, w9, w\r, lsl #5
    add x\r, x25, w\r, uxtw #4
.endm

; find_carvable_surface(w1 x, w2 y, w3 z, w4 range) -> w0 found, w1 y, w2 state
Lcv_find:
    stp x30, x26, [sp, #-48]!
    stp x27, x28, [sp, #16]
    stp w1, w3, [sp, #32]
    add w9, w4, w4, lsr #31
    add w26, w2, w9, asr #1         ; y
    sub w9, w26, w4
    ldr w10, [x19, #DW_MINY]
    cmp w9, w10
    csel w27, w9, w10, gt           ; the lowest y
    add w2, w26, #1
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    and w28, w9, #SFL_AIR           ; air above
1:  cmp w26, w27
    b.lt 8f
    ldp w1, w3, [sp, #32]
    mov w2, w26
    mov x0, x19
    bl _dc_get
    str w0, [sp, #40]
    cbz w28, 2f
    ldp w3, w5, [sp, #32]
    EVAL _fe_pred, CV_CARVABLE, w3, w26, w5
    cbz w0, 2f
    mov w0, #1
    b 9f
2:  ldr w0, [sp, #40]
    SFLAGS 9, 0, x19
    and w28, w9, #SFL_AIR
    sub w26, w26, #1
    b 1b
8:  mov w0, #0
9:  mov w1, w26
    ldr w2, [sp, #40]
    ldp x27, x28, [sp, #16]
    ldp x30, x26, [sp], #48
    ret

; has_steep_neighbor(x0 cell) -> flags: ne = yes. Leaf; keeps everything but w9-w13.
Lcv_steep:
    ldr w9, [x0, #CC_Y]
    mov w12, #0
    sub x13, x0, #512
.irp d, 0, 1024, 496, 528           ; the four neighbours, from the cell 32 before
    ldr w10, [x13, #(\d + CC_ON)]
    cbz w10, 1f
    ldr w11, [x13, #(\d + CC_Y)]
    subs w11, w9, w11
    cneg w11, w11, mi
    cmp w11, #1
    csinc w12, w12, wzr, le
1:
.endr
    cmp w12, #0
    ret

; one branch: append_branch_columns with the yaw in s10
Lcv_branch:
    str x30, [sp, #-16]!
    scvtf d8, w22                   ; cursor
    scvtf d9, w24
    str w23, [x29, #VL_PREV]
    movi d11, #0                    ; yaw acceleration
    str wzr, [x29, #VL_STEP]
1:  fcvt d0, s10
    bl _fj_cos
    fadd d8, d8, d0
    fcvt d0, s10
    bl _fj_sin
    fadd d9, d9, d0
    mov x0, x20
    bl _wr_gauss
    fcvt s12, d0
    RFLOAT
    fmul s12, s12, s0
    ldr s1, [x21, #CV_TWIST]
    fmul s12, s12, s1
    fmov s1, #0.5
    fmul s11, s11, s1
    fadd s11, s11, s12
    ldr s1, [x21, #CV_TURN]
    fmul s1, s11, s1
    fadd s10, s10, s1
    fcvtms w1, d8
    fcvtms w3, d9
    stp w3, w1, [x29, #VL_BZ]
    ldr w2, [x29, #VL_PREV]
    ldr w4, [x21, #CV_RANGE1]
    bl Lcv_find
    cbz w0, 9f
    str w1, [x29, #VL_SY]
    ldr w9, [x29, #VL_STEP]
    ldr w10, [x29, #VL_BRANCH]
    scvtf s0, w9
    scvtf s1, w10
    fdiv s0, s0, s1
    ldr s1, [x21, #CV_TAPER]
    fmul s0, s0, s1
    fmov s1, #1.0
    fsub s0, s1, s0                 ; taper
    ldr w9, [x21, #CV_WIDTH]
    scvtf s1, w9
    fmov s2, #0.5
    fmul s1, s1, s2
    fmul s1, s1, s0
    fmaxnm s1, s1, s2               ; radius
    fmul s12, s1, s1                ; its square
    fcvtps w9, s1
    str w9, [x29, #VL_ER]
    ldr w9, [x29, #VL_CARVE]
    scvtf s1, w9
    fmul s1, s1, s0
    fcvtzs w9, s1
    cmp w9, #1
    csinc w9, w9, wzr, gt
    str w9, [x29, #VL_MAXD]
    ldr w9, [x29, #VL_ER]
    neg w26, w9                     ; dx
2:  ldr w9, [x29, #VL_ER]
    neg w27, w9                     ; dz
3:  scvtf s0, w26
    scvtf s1, w27
    fmul s0, s0, s0
    fmul s1, s1, s1
    fadd s0, s0, s1
    fcmp s0, s12
    b.gt 8f
    ldp w3, w1, [x29, #VL_BZ]
    add w1, w1, w26
    add w3, w3, w27
    CELL 28, w1, w3
    ldr w9, [x28, #CC_ON]
    cbnz w9, 8f
    ldr w2, [x29, #VL_SY]
    ldr w4, [x21, #CV_RANGE2]
    bl Lcv_find
    cbz w0, 8f
    str w1, [x28, #CC_Y]
    str w2, [x28, #CC_BLOCK]
    str wzr, [x28, #CC_DEPTH]       ; counts depth - 1
4:  ldp w10, w9, [x28, #CC_Y]
    mov w11, w9                     ; depth - 1
    add w9, w11, #1
    ldr w12, [x29, #VL_MAXD]
    cmp w9, w12
    b.ge 5f
    sub w4, w10, #1
    sub w4, w4, w11
    ldp w5, w3, [x29, #VL_BZ]
    add w3, w3, w26
    add w5, w5, w27
    EVAL _fe_pred, CV_CARVABLE, w3, w4, w5
    cbz w0, 5f
    ldr w9, [x28, #CC_DEPTH]
    add w9, w9, #1
    str w9, [x28, #CC_DEPTH]
    b 4b
5:  mov w9, #1
    str w9, [x28, #CC_ON]
8:  add w27, w27, #1
    ldr w9, [x29, #VL_ER]
    cmp w27, w9
    b.le 3b
    add w26, w26, #1
    cmp w26, w9
    b.le 2b
    ldr w9, [x29, #VL_SY]
    str w9, [x29, #VL_PREV]
9:  ldr w9, [x29, #VL_STEP]
    add w9, w9, #1
    str w9, [x29, #VL_STEP]
    ldr w10, [x29, #VL_BRANCH]
    cmp w9, w10
    b.lt 1b
    ldr x30, [sp], #16
    ret

FN _crevasse_place
    PLACE CVL_SIZE
    mov x25, sp
    EVAL _fe_int, CV_CARVE
    str w0, [x29, #VL_CARVE]
    ldr w9, [x19, #DW_MINY]
    add w9, w9, w0
    cmp w23, w9
    b.gt 1f
0:  RETURN 0
1:  ldr w9, [x21, #CV_LENGTH]
    lsr w9, w9, #1
    str w9, [x29, #VL_BRANCH]
    RFLOAT
    F32 s1, 0x40c90fdb              ; 2 pi
    fmul s13, s0, s1
    EVAL _fe_int, CV_FILL
    str w0, [x29, #VL_FILL]
    mov x0, x25
    mov x1, #CVL_GRID
    bl _bzero
    ldr w9, [x29, #VL_BRANCH]
    cmp w9, #0
    b.le 0b
    movi d1, #0
    fadd s10, s13, s1
    bl Lcv_branch
    F32 s1, 0x40490fdb              ; pi
    fadd s10, s13, s1
    bl Lcv_branch

    ; keep what is connected to the origin without a step of more than one block
    CELL 26, w22, w24
    ldr w9, [x26, #CC_ON]
    cbz w9, 0b
    mov x0, x26
    bl Lcv_steep
    b.ne 0b
    mov w9, #2
    str w9, [x26, #CC_ON]
    add x27, x25, #CVL_GRID         ; the queue: cell numbers
    sub x9, x26, x25
    lsr x9, x9, #4
    strh w9, [x27]
    mov w28, #1                     ; its length
    mov w26, #0
2:  ldrh w1, [x27, w26, uxtw #1]
    add x1, x25, x1, lsl #4
    add w26, w26, #1
.irp d, -16, 512, 16, -512
    add x0, x1, #0
    .if \d > 0
    add x0, x0, #\d
    .else
    sub x0, x0, #(-(\d))
    .endif
    ldr w9, [x0, #CC_ON]
    cmp w9, #1
    b.ne 1f
    bl Lcv_steep
    b.ne 1f
    mov w9, #2
    str w9, [x0, #CC_ON]
    sub x9, x0, x25
    lsr x9, x9, #4
    strh w9, [x27, w28, uxtw #1]
    add w28, w28, #1
1:
.endr
    cmp w26, w28
    b.lo 2b
    ldr w9, [x21, #CV_FOOT]
    cmp w28, w9
    b.lt 0b

    ; fill level: min(origin - fill depth, lowest surface - 1)
    ldr w9, [x29, #VL_FILL]
    sub w10, w23, w9
    mov w11, #0
3:  ldrh w1, [x27, w11, uxtw #1]
    add x1, x25, x1, lsl #4
    ldr w9, [x1, #CC_Y]
    sub w9, w9, #1
    cmp w9, w10
    csel w10, w9, w10, lt
    add w11, w11, #1
    cmp w11, w28
    b.lo 3b
    str w10, [x29, #VL_FILL]

    mov w26, #0                     ; columns by x, then z
4:  add x28, x25, w26, uxtw #4
    ldr w9, [x28, #CC_ON]
    cmp w9, #2
    b.ne 5f
    bl Lcv_carve
5:  add w26, w26, #1
    cmp w26, #1024
    b.lo 4b
    RETURN 1

; carve_column of cell x28, number w26. w27 = y.
Lcv_carve:
    str x30, [sp, #-16]!
    str wzr, [x29, #VL_ANY]
    ldr w27, [x28, #CC_Y]
    lsr w9, w26, #5                 ; x, z of the column
    and w10, w26, #31
    sub w9, w9, #16
    sub w10, w10, #16
    add w9, w9, w22
    add w10, w10, w24
    stp w10, w9, [x29, #VL_BZ]
1:  ldp w9, w10, [x28, #CC_Y]
    sub w9, w9, w10
    cmp w27, w9
    b.lt 7f
    ldp w5, w3, [x29, #VL_BZ]
    EVAL _fe_state_opt, CV_FILLBLOCK, w3, w27, w5
    ldr w9, [x29, #VL_FILL]
    cmp w0, #0
    ccmp w27, w9, #0, ge
    cset w10, le
    cmp w0, #0
    csel w10, w10, wzr, ge
    str w10, [x29, #VL_FILLED]
    str w0, [x29, #VL_PLACE]
    cbnz w10, 3f
    ldr x9, [x19, #DW_DD]
    ldr w9, [x9, #DD_AIR]
    str w9, [x29, #VL_PLACE]
    mov w9, #0                      ; stops where a fluid would lie open
2:  str w9, [x29, #VL_COUNT]
    mov w10, w9
    HORIZ w10, x10
    ldp w12, w11, [x29, #VL_BZ]
    GETDIR x10, w11, w27, w12
    SFLAGS 9, 0, x19
    tbnz w9, #16, 7f                ; SFL_FLUID
    ldr w9, [x29, #VL_COUNT]
    add w9, w9, #1
    cmp w9, #4
    b.lo 2b
3:  mov w9, #0                      ; seal_external_sides
4:  str w9, [x29, #VL_COUNT]
    mov w10, w9
    HORIZ w10, x10
    ldp w12, w11, [x29, #VL_BZ]
    STEP x10, w11, w27, w12
    stp w3, w1, [x29, #VL_STEP - 4]
    mov w5, w3
    mov w3, w1
    EVAL _fe_pred, CV_BARRIER, w3, w27, w5
    cbnz w0, 5f
    ldp w3, w1, [x29, #VL_STEP - 4]
    CELL 10, w1, w3
    ldr w9, [x10, #CC_ON]
    cmp w9, #2
    b.ne 41f
    ldp w9, w11, [x10, #CC_Y]
    cmp w27, w9
    b.gt 41f
    sub w9, w9, w11
    cmp w27, w9
    b.ge 5f
41: mov w2, w27
    mov x0, x19
    bl _dc_get
    ldr w1, [x29, #VL_PLACE]
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    STATEREC 11, 1, 10
    ldrh w11, [x11, #ST_BLOCK]
    cmp w9, w11
    b.eq 5f
    ldp w3, w1, [x29, #VL_STEP - 4]
    ldr w4, [x28, #CC_BLOCK]
    SET w1, w27, w3, w4, 2
5:  ldr w9, [x29, #VL_COUNT]
    add w9, w9, #1
    cmp w9, #4
    b.lo 4b
    ldp w3, w1, [x29, #VL_BZ]
    ldr w4, [x29, #VL_PLACE]
    SET w1, w27, w3, w4, 2
    mov w9, #1
    str w9, [x29, #VL_ANY]
    ldr w9, [x29, #VL_FILLED]
    cbz w9, 6f
    ldp w9, w10, [x28, #CC_Y]
    sub w9, w9, w10
    cmp w27, w9
    b.ne 6f
    ldp w5, w3, [x29, #VL_BZ]       ; seal_filled_bottom
    sub w4, w27, #1
    EVAL _fe_pred, CV_BARRIER, w3, w4, w5
    cbnz w0, 6f
    ldp w3, w1, [x29, #VL_BZ]
    sub w2, w27, #1
    mov x0, x19
    bl _dc_get
    ldr w1, [x29, #VL_PLACE]
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    STATEREC 11, 1, 10
    ldrh w11, [x11, #ST_BLOCK]
    cmp w9, w11
    b.eq 6f
    ldp w3, w1, [x29, #VL_BZ]
    sub w2, w27, #1
    ldr w4, [x28, #CC_BLOCK]
    SET w1, w2, w3, w4, 2
6:  sub w27, w27, #1
    b 1b
7:  ldr w9, [x29, #VL_ANY]
    cbz w9, 8f
    ldp w5, w3, [x29, #VL_BZ]
    ldr w4, [x28, #CC_Y]
    EVAL _fe_state_opt, CV_SURFBLOCK, w3, w4, w5
    tbnz w0, #31, 8f
    ldp w3, w1, [x29, #VL_BZ]
    ldr w2, [x28, #CC_Y]
    SET w1, w2, w3, w0, 2
8:  ldr x30, [sp], #16
    ret

; ---------------------------------------------------------------- lake (cave.rs)
.set LK_FLUID, 0
.set LK_BARRIER, 8
.set LK_CAN, 16
.set LK_AIRFLUID, 24
.set LK_CANBAR, 32
.set LK_CAVEAIR, 40
.set LK_ICE, 44
FEATURE "lake", _lake_compile, _lake_place
FN _lake_compile
    COMPILE 48
    CFG _fc_prov, "fluid", LK_FLUID
    CFG _fc_prov, "barrier", LK_BARRIER
    CFG _fc_pred, "can_place_feature", LK_CAN
    CFG _fc_pred, "can_replace_with_air_or_fluid", LK_AIRFLUID
    CFG _fc_pred, "can_replace_with_barrier", LK_CANBAR
    CFGST "minecraft:cave_air", LK_CAVEAIR
    CFGST "minecraft:ice", LK_ICE
    COMPILED

; locals of the lake: a byte per column (x * 16 + z), bit y
.set LL_GRID, 0
.set LL_EDGE, 256
.set LL_XS, 512
.set LL_YS, 640
.set LL_ZS, 704
.set LL_SIZE, 832
; w1, w2, w3 = block of column w25, height w27
.macro LAKEPOS
    add w1, w22, w25, lsr #4
    add w2, w23, w27
    and w3, w25, #15
    add w3, w24, w3
.endm
; [sp + out] = ((v - p) / (r / 2)) squared for v = 0 .. n-1
.macro LAKEAXIS out, p, r, n
    fmov d0, #0.5
    fmul d0, \r, d0
    add x9, sp, #\out
    mov w10, #0
1:  scvtf d1, w10
    fsub d1, d1, \p
    fdiv d1, d1, d0
    fmul d1, d1, d1
    str d1, [x9, w10, uxtw #3]
    add w10, w10, #1
    cmp w10, #\n
    b.lo 1b
.endm
; d = nextDouble * a + b
.macro LAKERADIUS d, a, b
    RDOUBLE
    fmov d1, #\a
    fmul d0, d0, d1
    fmov d1, #\b
    fadd \d, d0, d1
.endm
; d = nextDouble * (size - r - m) + k + r / 2
.macro LAKECENTRE d, r, size, m, k
    RDOUBLE
    fmov d1, #\size
    fsub d1, d1, \r
    fmov d2, #\m
    fsub d1, d1, d2
    fmul d0, d0, d1
    fmov d1, #\k
    fadd d0, d0, d1
    fmov d1, #0.5
    fmul d1, \r, d1
    fadd \d, d0, d1
.endm
FN _lake_place
    PLACE LL_SIZE
    ldr w9, [x19, #DW_MINY]
    add w9, w9, #4
    cmp w23, w9
    b.gt 1f
Llk_no:
    RETURN 0
1:  sub w22, w22, #8
    sub w23, w23, #4
    sub w24, w24, #8
    movi v0.2d, #0
    mov x9, sp
    mov w10, #8
2:  stp q0, q0, [x9], #32
    subs w10, w10, #1
    b.ne 2b
    RBOUND #4
    add w25, w0, #4                 ; blobs
Llk_blob:
    LAKERADIUS d8, 6.0, 3.0
    LAKERADIUS d9, 4.0, 2.0
    LAKERADIUS d10, 6.0, 3.0
    LAKECENTRE d11, d8, 16.0, 2.0, 1.0
    LAKECENTRE d12, d9, 8.0, 4.0, 2.0
    LAKECENTRE d13, d10, 16.0, 2.0, 1.0
    LAKEAXIS LL_XS, d11, d8, 16
    LAKEAXIS LL_YS, d12, d9, 8
    LAKEAXIS LL_ZS, d13, d10, 16
    fmov d7, #1.0
    mov w9, #1                      ; x
3:  add x10, sp, #LL_XS
    ldr d0, [x10, w9, uxtw #3]
    mov w10, #1                     ; y
4:  add x11, sp, #LL_YS
    ldr d1, [x11, w10, uxtw #3]
    fadd d1, d0, d1
    fcmp d1, d7
    b.pl 7f                         ; adding z only makes it larger
    mov w12, #1
    lsl w12, w12, w10
    lsl w13, w9, #4
    add x13, sp, x13
    mov w11, #1                     ; z
5:  add x14, sp, #LL_ZS
    ldr d2, [x14, w11, uxtw #3]
    fadd d2, d1, d2
    fcmp d2, d7
    b.pl 6f
    ldrb w14, [x13, w11, uxtw]
    orr w14, w14, w12
    strb w14, [x13, w11, uxtw]
6:  add w11, w11, #1
    cmp w11, #15
    b.lo 5b
7:  add w10, w10, #1
    cmp w10, #7
    b.lo 4b
    add w9, w9, #1
    cmp w9, #15
    b.lo 3b
    subs w25, w25, #1
    b.ne Llk_blob

    ; edges: not in the lake, but a neighbour is
    mov x9, #0
    mov x10, sp
    add x15, sp, #LL_EDGE
1:  ldrb w11, [x10, x9]
    lsl w12, w11, #1
    orr w12, w12, w11, lsr #1
    add x13, x10, x9
    cmp w9, #240
    b.hs 2f
    ldrb w14, [x13, #16]
    orr w12, w12, w14
2:  cmp w9, #16
    b.lo 3f
    ldurb w14, [x13, #-16]
    orr w12, w12, w14
3:  and w14, w9, #15
    cmp w14, #15
    b.eq 4f
    ldrb w16, [x13, #1]
    orr w12, w12, w16
4:  cbz w14, 5f
    ldurb w16, [x13, #-1]
    orr w12, w12, w16
5:  bic w12, w12, w11
    strb w12, [x15, x9]
    add x9, x9, #1
    cmp x9, #256
    b.lo 1b

    EVAL _fe_state, LK_FLUID
    mov w28, w0
    mov w25, #0
1:  add x9, sp, #LL_EDGE
    ldrb w26, [x9, w25, uxtw]
2:  cbz w26, 6f
    NEXTBIT 27, 26
    LAKEPOS
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    cmp w27, #4
    b.lo 3f
    tbnz w9, #22, Llk_no            ; SFL_LIQUID
    b 4f
3:  tbnz w9, #14, 4f                ; SFL_SOLID
    cmp w0, w28
    b.ne Llk_no
4:  LAKEPOS
    mov w5, w3
    mov w4, w2
    mov w3, w1
    EVAL _fe_pred, LK_CAN, w3, w4, w5
    cbz w0, Llk_no
    b 2b
6:  add w25, w25, #1
    cmp w25, #256
    b.lo 1b

    mov w25, #0                     ; the fluid, and air above it
1:  ldrb w26, [sp, w25, uxtw]
2:  cbz w26, 6f
    NEXTBIT 27, 26
    LAKEPOS
    mov w5, w3
    mov w4, w2
    mov w3, w1
    EVAL _fe_pred, LK_AIRFLUID, w3, w4, w5
    cbz w0, 2b
    ldr w9, [x21, #LK_CAVEAIR]
    cmp w27, #4
    csel w4, w9, w28, hs
    LAKEPOS
    mov w5, #2
    mov x0, x19
    bl _dc_set
    cmp w27, #4
    b.lo 2b
    LAKEPOS
    ldr w4, [x21, #LK_CAVEAIR]
    mov w5, #0
    mov x0, x19
    bl _dc_btick
    LAKEPOS
    mov x0, x19
    bl _f2_markabove
    b 2b
6:  add w25, w25, #1
    cmp w25, #256
    b.lo 1b

    EVAL _fe_state, LK_BARRIER
    str w0, [x29, #160]
    SFLAGS 9, 0, x19
    tbnz w9, #0, Llk_ice            ; no barrier
    mov w25, #0
1:  add x9, sp, #LL_EDGE
    ldrb w26, [x9, w25, uxtw]
2:  cbz w26, 6f
    NEXTBIT 27, 26
    cmp w27, #4
    b.lo 3f
    RBOUND #2
    cbz w0, 2b
3:  LAKEPOS
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tbz w9, #14, 2b                 ; SFL_SOLID
    LAKEPOS
    mov w5, w3
    mov w4, w2
    mov w3, w1
    EVAL _fe_pred, LK_CANBAR, w3, w4, w5
    cbz w0, 2b
    LAKEPOS
    ldr w4, [x29, #160]
    mov w5, #2
    mov x0, x19
    bl _dc_set
    LAKEPOS
    mov x0, x19
    bl _f2_markabove
    b 2b
6:  add w25, w25, #1
    cmp w25, #256
    b.lo 1b
Llk_ice:
    SFLAGS 9, 28, x19
    tbz w9, #8, 9f                  ; SFL_WATER
    mov w27, #4
    mov w25, #0
1:  LAKEPOS
    mov w4, #0
    mov x0, x19
    bl _dc_freezes
    cbz w0, 2f
    LAKEPOS
    mov w5, w3
    mov w4, w2
    mov w3, w1
    EVAL _fe_pred, LK_AIRFLUID, w3, w4, w5
    cbz w0, 2f
    LAKEPOS
    ldr w4, [x21, #LK_ICE]
    mov w5, #2
    mov x0, x19
    bl _dc_set
2:  add w25, w25, #1
    cmp w25, #256
    b.lo 1b
9:  RETURN 1

; ---------------------------------------------------------------- vines (vines.rs)
FEATURE "vines", _vines_compile, _vines_place
FN _vines_compile                   ; cfg = u32 state by direction 1 .. 5
    COMPILE 32
    CFGST "minecraft:vine[up=true]", 4
    CFGST "minecraft:vine[north=true]", 8
    CFGST "minecraft:vine[south=true]", 12
    CFGST "minecraft:vine[west=true]", 16
    CFGST "minecraft:vine[east=true]", 20
    COMPILED

FN _vines_place
    PLACE
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    tbz w9, #0, 2f                  ; SFL_AIR
    mov w25, #1
1:  mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w25
    mov x0, x19
    bl _f2_attach
    cbnz w0, 3f
    add w25, w25, #1
    cmp w25, #6
    b.lo 1b
2:  RETURN 0
3:  ldr w4, [x21, w25, uxtw #2]
    SET w22, w23, w24, w4, 2
    RETURN 1

; ---------------------------------------------------------------- coral_tree, coral_claw (vegetation.rs)
; w25, w26, w27 = position; cfg[0] = the placed feature of one block
.macro CORAL
    EVAL _fe_place, 0, w25, w26, w27
.endm
FEATURE "coral_tree", _coral_compile, _coral_tree_place
FEATURE "coral_claw", _coral_compile, _coral_claw_place
FN _coral_compile
    COMPILE 16
    CFG _fc_placed, "feature", 0
    COMPILED

.set CT_DIRS, 0                     ; u32[4]
.set CT_TOP, 16                     ; i32[3]
.set CT_LEFT, 28                    ; branches still to do
.set CT_HEIGHT, 32
.set CT_SEG, 36
.set CT_J, 40
FN _coral_tree_place
    PLACE 48
    mov w25, w22
    mov w26, w23
    mov w27, w24
    RBOUND #3
    add w28, w0, #1
1:  CORAL
    cbz w0, 9f
    add w26, w26, #1
    subs w28, w28, #1
    b.ne 1b
    stp w25, w26, [sp, #CT_TOP]
    str w27, [sp, #(CT_TOP + 8)]
    RBOUND #3
    add w9, w0, #2
    str w9, [sp, #CT_LEFT]
    mov w9, #2
    mov w10, #5
    stp w9, w10, [sp, #CT_DIRS]
    mov w9, #3
    mov w10, #4
    stp w9, w10, [sp, #(CT_DIRS + 8)]
    mov x0, x20
    mov x1, sp
    mov w2, #4
    mov w3, #4
    bl _dc_shuffle
    mov w22, #0                     ; number of the branch (the origin is no longer needed)
2:  ldr w28, [sp, w22, uxtw #2]     ; its direction
    ldp w25, w26, [sp, #CT_TOP]
    ldr w27, [sp, #(CT_TOP + 8)]
    MOVE x28
    RBOUND #5
    add w9, w0, #2
    stp w9, wzr, [sp, #CT_HEIGHT]
    str wzr, [sp, #CT_J]
3:  ldr w9, [sp, #CT_J]
    ldr w10, [sp, #CT_HEIGHT]
    cmp w9, w10
    b.ge 6f
    CORAL
    cbz w0, 6f
    ldp w10, w9, [sp, #CT_SEG]
    add w10, w10, #1
    str w10, [sp, #CT_SEG]
    add w26, w26, #1
    cbz w9, 4f
    cmp w10, #2
    b.lt 5f
    RFLOAT
    fmov s1, #0.25
    fcmp s0, s1
    b.pl 5f
4:  MOVE x28
    str wzr, [sp, #CT_SEG]
5:  ldr w9, [sp, #CT_J]
    add w9, w9, #1
    str w9, [sp, #CT_J]
    b 3b
6:  add w22, w22, #1
    ldr w9, [sp, #CT_LEFT]
    cmp w22, w9
    b.lo 2b
9:  RETURN 1

.set CC_DIRS, 0                     ; u32[3], pad
.set CC_LEFT, 16
.set CC_CLAW, 20
.set CC_SIDE, 24
.set CC_INWAY, 28
.set CC_I, 32
FN _coral_claw_place
    PLACE 48
    mov w25, w22
    mov w26, w23
    mov w27, w24
    CORAL
    cbnz w0, 1f
    RETURN 0
1:  RBOUND #4
    HORIZ w28, x0
    str w28, [sp, #CC_CLAW]
    RBOUND #2
    add w9, w0, #2
    str w9, [sp, #CC_LEFT]
    TURN w10, x28, 0
    TURN w11, x28, 6
    stp w28, w10, [sp, #CC_DIRS]
    str w11, [sp, #(CC_DIRS + 8)]
    mov x0, x20
    mov x1, sp
    mov w2, #3
    mov w3, #4
    bl _dc_shuffle
    str wzr, [sp, #CC_I]
2:  mov w25, w22
    mov w26, w23
    mov w27, w24
    RBOUND #2
    add w9, w0, #1
    str w9, [sp, #CC_SIDE]
    ldr w9, [sp, #CC_I]
    ldr w28, [sp, w9, uxtw #2]      ; the branch, then the direction of its segments
    MOVE x28
    ldr w9, [sp, #CC_CLAW]
    cmp w28, w9
    b.ne 3f
    RBOUND #3
    add w9, w0, #2
    b 4f
3:  add w26, w26, #1
    RBOUND #2
    cmp w0, #0
    mov w9, #1
    csel w28, w28, w9, eq           ; or up
    RBOUND #3
    add w9, w0, #3
4:  str w9, [sp, #CC_INWAY]
5:  ldr w9, [sp, #CC_SIDE]
    cbz w9, 6f
    CORAL
    cbz w0, 6f
    MOVE x28
    ldr w9, [sp, #CC_SIDE]
    sub w9, w9, #1
    str w9, [sp, #CC_SIDE]
    b 5b
6:  eor w28, w28, #1
    MOVE x28
    add w26, w26, #1
    ldr w28, [sp, #CC_CLAW]
7:  MOVE x28
    CORAL
    cbz w0, 8f
    RFLOAT
    fmov s1, #0.25
    fcmp s0, s1
    cinc w26, w26, mi
    ldr w9, [sp, #CC_INWAY]
    subs w9, w9, #1
    str w9, [sp, #CC_INWAY]
    b.ne 7b
8:  ldp w10, w9, [sp, #CC_INWAY]
    add w9, w9, #1
    str w9, [sp, #CC_I]
    ldr w10, [sp, #CC_LEFT]
    cmp w9, w10
    b.lo 2b
    RETURN 1

; ---------------------------------------------------------------- huge mushrooms (vegetation.rs)
.set HM_CAP, 0
.set HM_STEM, 8
.set HM_ON, 16
.set HM_RADIUS, 24
.set HM_SIMPLE, 28                  ; 1: the cap is one state and HM_FACES holds its forms
.set HM_FACES, 32                   ; u32[32]: bit 0 west, 1 east, 2 north, 3 south, 4 up
FEATURE "huge_red_mushroom", _red_mushroom_compile, _red_mushroom_place
FEATURE "huge_brown_mushroom", _brown_mushroom_compile, _brown_mushroom_place
FN _red_mushroom_compile
    mov w2, #1
    b Lmush_compile
FN _brown_mushroom_compile
    mov w2, #0
Lmush_compile:                      ; w2 1: red
    COMPILE 160, w2
    CFG _fc_prov, "cap_provider", HM_CAP
    CFG _fc_prov, "stem_provider", HM_STEM
    CFG _fc_pred, "can_place_on", HM_ON
    mov w9, #2
    str w9, [x21, #HM_RADIUS]
    mov x0, x20
    CSTR x1, "foliage_radius"
    bl _jd_get
    cbz x0, 1f
    bl _jd_i32
    str w0, [x21, #HM_RADIUS]
1:  mov x0, x20
    CSTR x1, "cap_provider"
    bl _jd_need
    mov x22, x0
    CSTR x1, "id"
    bl _jd_get
    cbz x0, 4f
    mov w9, #1
    str w9, [x21, #HM_SIMPLE]
    mov x0, x19
    mov x1, x22
    bl _fc_state
    mov w22, w0
    mov w24, #0
2:  mov w0, w22
    mov w1, w24
    mov w2, w23
    bl _mush_faces
    add x9, x21, #HM_FACES
    str w0, [x9, w24, uxtw #2]
    add w24, w24, #1
    cmp w24, #32
    b.lo 2b
4:  COMPILED

.section __DATA_CONST,__const
.p2align 3
Lmush_names: .quad Lmn0, Lmn1, Lmn2, Lmn3, Lmn4
.section __TEXT,__cstring,cstring_literals
Lmn0: .asciz "west"
Lmn1: .asciz "east"
Lmn2: .asciz "north"
Lmn3: .asciz "south"
Lmn4: .asciz "up"
.text
; _mush_faces(w0 state, w1 face bits, w2 1: red, sets "up" too) -> w0 state. A state without one of the
; properties stays as it is.
FN _mush_faces
    ENTER
    mov w19, w0
    mov w20, w0
    mov w21, w1
    add w22, w2, #4                 ; faces to set
    mov w23, #0
1:  mov w0, w19
    ADR x24, Lmush_names
    ldr x1, [x24, w23, uxtw #3]
    bl _st_get_str
    cbz x0, 9f
    add w23, w23, #1
    cmp w23, w22
    b.lo 1b
    mov w23, #0
2:  ldr x1, [x24, w23, uxtw #3]
    CSTR x2, "true"
    CSTR x3, "false"
    lsr w9, w21, w23
    tst w9, #1
    csel x2, x2, x3, ne
    mov w0, w20
    bl _st_with
    mov w20, w0
    add w23, w23, #1
    cmp w23, w22
    b.lo 2b
    mov w19, w20
9:  mov w0, w19
    LEAVE

; Shared start: height in w25, foliage radius in w26; w0 = 0 when it does not fit. w28 1: red.
Lmush_start:
    stp x29, x30, [sp, #-16]!
    RBOUND #3
    add w25, w0, #4
    RBOUND #12
    cbnz w0, 1f
    lsl w25, w25, #1
1:  ldp w9, w10, [x19, #DW_MINY]
    cmp w23, w9
    b.le 8f                         ; y < min + 1
    add w11, w23, w25
    add w11, w11, #1
    cmp w11, w10                    ; the highest block is DW_TOPY - 1
    b.ge 8f
    sub w4, w23, #1
    EVAL _fe_pred, HM_ON, w22, w4, w24
    cbz w0, 9f
    ldr w26, [x21, #HM_RADIUS]
    mov w27, #0                     ; dy
2:  mov w9, #3
    cmp w27, w9
    ccmp w28, #0, #0, gt
    csel w12, w26, wzr, eq          ; radius to keep free: the brown one's cap, above 3
    neg w13, w12
    stp w12, w13, [sp, #-32]!       ; r, dx, dz
    str w13, [sp, #8]
3:  ldp w1, w3, [sp, #4]
    add w1, w22, w1
    add w2, w23, w27
    add w3, w24, w3
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    tst w9, #(SFL_AIR | SFL_LEAVES)
    b.eq 7f
    ldp w12, w13, [sp]
    ldr w14, [sp, #8]
    add w14, w14, #1
    str w14, [sp, #8]
    cmp w14, w12
    b.le 3b
    neg w14, w12
    str w14, [sp, #8]
    add w13, w13, #1
    str w13, [sp, #4]
    cmp w13, w12
    b.le 3b
    add sp, sp, #32
    add w27, w27, #1
    cmp w27, w25
    b.le 2b
    mov w0, #1
    b 9f
7:  add sp, sp, #32
8:  mov w0, #0
9:  ldp x29, x30, [sp], #16
    ret

; Puts the cap with face bits w0 at x + w1, y + w2, z + w3.
Lmush_cap:
    stp x29, x30, [sp, #-48]!
    stp w0, w1, [sp, #16]
    stp w2, w3, [sp, #24]
    ldr w9, [x21, #HM_SIMPLE]
    cbz w9, 1f
    add x9, x21, #HM_FACES
    ldr w4, [x9, w0, uxtw #2]
    b 2f
1:  EVAL _fe_state, HM_CAP
    ldr w1, [sp, #16]
    mov w2, w28
    bl _mush_faces
    mov w4, w0
2:  ldp w1, w2, [sp, #20]
    ldr w3, [sp, #28]
    ldp x29, x30, [sp], #48
; Puts w4 there if air or something a mushroom may replace is there.
Lmush_put:
    stp x29, x30, [sp, #-32]!
    add w1, w22, w1
    add w2, w23, w2
    add w3, w24, w3
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    MOV32 w10, (SFL_AIR | SFL_MUSHREPL)
    tst w9, w10
    b.eq 1f
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    mov w5, #3
    mov x0, x19
    bl _dc_set
1:  ldp x29, x30, [sp], #32
    ret

; The stem, then the end of the feature.
Lmush_stem:
    mov w27, #0
1:  EVAL _fe_state, HM_STEM
    mov w4, w0
    mov w1, #0
    mov w2, w27
    mov w3, #0
    bl Lmush_put
    add w27, w27, #1
    cmp w27, w25
    b.lt 1b
    RETURN 1

.set ML_DX, 0
.set ML_DZ, 4
.set ML_R, 8
FN _red_mushroom_place
    PLACE 16
    mov w28, #1
    bl Lmush_start
    cbnz w0, 1f
    RETURN 0
1:  sub w27, w25, #3                ; dy
2:  cmp w27, w25
    cset w9, eq
    sub w9, w26, w9                 ; radius
    str w9, [sp, #ML_R]
    neg w10, w9
    str w10, [sp, #ML_DX]
3:  neg w10, w9
    str w10, [sp, #ML_DZ]
4:  ldp w1, w3, [sp, #ML_DX]
    ldr w9, [sp, #ML_R]
    cmp w27, w25
    b.ge 5f
    cmp w1, w9
    ccmn w1, w9, #4, ne             ; x at an edge
    cset w10, eq
    cmp w3, w9
    ccmn w3, w9, #4, ne
    cset w11, eq
    cmp w10, w11
    b.eq 6f
5:  sub w12, w26, #2                ; centre
    cmn w1, w12
    cset w0, lt                     ; west: dx < -centre
    cmp w1, w12
    cset w10, gt
    orr w0, w0, w10, lsl #1
    cmn w3, w12
    cset w10, lt
    orr w0, w0, w10, lsl #2
    cmp w3, w12
    cset w10, gt
    orr w0, w0, w10, lsl #3
    sub w10, w25, #1
    cmp w27, w10
    cset w10, ge
    orr w0, w0, w10, lsl #4
    mov w2, w27
    bl Lmush_cap
6:  ldp w10, w11, [sp, #ML_DX]
    ldr w9, [sp, #ML_R]
    add w11, w11, #1
    str w11, [sp, #ML_DZ]
    cmp w11, w9
    b.le 4b
    add w10, w10, #1
    str w10, [sp, #ML_DX]
    cmp w10, w9
    b.le 3b
    add w27, w27, #1
    cmp w27, w25
    b.le 2b
    b Lmush_stem

FN _brown_mushroom_place
    PLACE 16
    mov w28, #0
    bl Lmush_start
    cbnz w0, 1f
    RETURN 0
1:  neg w10, w26
    str w10, [sp, #ML_DX]
2:  neg w10, w26
    str w10, [sp, #ML_DZ]
3:  ldp w1, w3, [sp, #ML_DX]
    cmn w1, w26
    cset w10, eq                    ; west edge
    cmp w1, w26
    cset w11, eq                    ; east
    cmn w3, w26
    cset w12, eq                    ; north
    cmp w3, w26
    cset w13, eq                    ; south
    orr w14, w10, w11               ; x edge
    orr w15, w12, w13               ; z edge
    tst w14, w15
    b.ne 4f                         ; a corner
    sub w9, w26, #1
    cmn w1, w9                      ; dx == 1 - r
    cset w16, eq
    and w16, w16, w15
    orr w0, w10, w16
    cmp w1, w9
    cset w16, eq
    and w16, w16, w15
    orr w16, w16, w11
    orr w0, w0, w16, lsl #1
    cmn w3, w9
    cset w16, eq
    and w16, w16, w14
    orr w16, w16, w12
    orr w0, w0, w16, lsl #2
    cmp w3, w9
    cset w16, eq
    and w16, w16, w14
    orr w16, w16, w13
    orr w0, w0, w16, lsl #3
    mov w2, w25
    bl Lmush_cap
4:  ldp w10, w11, [sp, #ML_DX]
    add w11, w11, #1
    str w11, [sp, #ML_DZ]
    cmp w11, w26
    b.le 3b
    add w10, w10, #1
    str w10, [sp, #ML_DX]
    cmp w10, w26
    b.le 2b
    b Lmush_stem

; ---------------------------------------------------------------- bonus_chest (bonus_chest.rs)
.set BC_CHEST, 0
.set BC_TORCH, 4
FEATURE "bonus_chest", _bonus_chest_compile, _bonus_chest_place
FN _bonus_chest_compile
    COMPILE 16
    CFGST "minecraft:chest", BC_CHEST
    CFGST "minecraft:torch", BC_TORCH
    COMPILED

FN _bonus_chest_place
    PLACE 128                       ; i32 xs[16], zs[16]
    and w22, w22, #~15
    and w24, w24, #~15
    mov x9, #0
1:  add w10, w22, w9
    add w11, w24, w9
    str w10, [sp, x9, lsl #2]
    add x12, sp, #64
    str w11, [x12, x9, lsl #2]
    add x9, x9, #1
    cmp x9, #16
    b.lo 1b
    mov x0, x20
    mov x1, sp
    mov w2, #16
    mov w3, #4
    bl _dc_shuffle
    mov x0, x20
    add x1, sp, #64
    mov w2, #16
    mov w3, #4
    bl _dc_shuffle
    mov w25, #0                     ; index: x * 16 + z
2:  lsr w9, w25, #4
    ldr w22, [sp, w9, uxtw #2]
    and w9, w25, #15
    add x10, sp, #64
    ldr w24, [x10, w9, uxtw #2]
    mov w1, #PH_NOLEAVES
    mov w2, w22
    mov w3, w24
    mov x0, x19
    bl _dc_heightat
    mov w23, w0
    GET w22, w23, w24
    SFLAGS 9, 0, x19
    tbnz w9, #0, 3f
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    tbz w9, #0, 3f                  ; SF_COLLIDES
    add w25, w25, #1
    cmp w25, #256
    b.lo 2b
    RETURN 0
3:  ldr w4, [x21, #BC_CHEST]
    SET w22, w23, w24, w4, 2
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov x4, x20
    CSTR x5, "minecraft:chests/spawn_bonus_chest"
    mov x0, x19
    bl _f2_loot
    mov x25, #0                     ; torches: north, east, south, west
4:  HORIZ w28, x25
    STEP x28, w22, w23, w24
    ldr w4, [x21, #BC_TORCH]
    mov x0, x19
    bl _dc_survives
    cbz w0, 5f
    STEP x28, w22, w23, w24
    ldr w4, [x21, #BC_TORCH]
    mov w5, #2
    mov x0, x19
    bl _dc_set
5:  add x25, x25, #1
    cmp x25, #4
    b.lo 4b
    RETURN 1

; ---------------------------------------------------------------- void_start_platform (feature.rs)
.set VP_STONE, 0
.set VP_COBBLE, 4
FEATURE "void_start_platform", _void_platform_compile, _void_platform_place
FN _void_platform_compile
    COMPILE 16
    CFGST "minecraft:stone", VP_STONE
    CFGST "minecraft:cobblestone", VP_COBBLE
    COMPILED

FN _void_platform_place
    PLACE
    asr w9, w22, #4
    asr w10, w24, #4
    add w11, w9, #1
    cmp w11, #2
    b.hi 9f                         ; |chunk x| > 1
    add w11, w10, #1
    cmp w11, #2
    b.hi 9f
    lsl w25, w9, #4                 ; chunk's first x, z
    lsl w26, w10, #4
    add w23, w23, #3
    mov w27, #0                     ; z * 16 + x
1:  and w9, w27, #15
    add w22, w25, w9
    add w24, w26, w27, lsr #4
    add w9, w22, #8                 ; |8 - x| <= 16  <=>  x + 8 in 0 .. 32
    cmp w9, #32
    b.hi 2f
    add w10, w24, #8
    cmp w10, #32
    b.hi 2f
    ldp w4, w11, [x21, #VP_STONE]
    cmp w22, #8
    ccmp w24, #8, #0, eq
    csel w4, w11, w4, eq
    SET w22, w23, w24, w4, 2
2:  add w27, w27, #1
    cmp w27, #256
    b.lo 1b
9:  RETURN 1

; ---------------------------------------------------------------- templates (structure/features.rs, over template.s)

; _f2_tpl(x0 JN* the template's id) -> x0 TPL*; stops with the name when the pack has none. Init only.
FN _f2_tpl
    ENTER 128
    mov x1, sp
    mov w2, #128
    bl _jd_id
    mov x0, sp
    bl _tpl_find
    cbz x0, 1f
    LEAVE
1:  CSTR x0, "features: no structure template "
    bl _rt_log
    mov x0, sp
    bl _rt_panic

; _f2_procs(x0 JN* or NULL, x1 cstr) -> x0 PLI* or 0. A processor list by name, or one written into the feature: the
; pack has that under the name x1. Init only.
FN _f2_procs
    ENTER 128
    cbz x0, 9f
    mov x19, x1
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne 1f
    mov x1, sp
    mov w2, #128
    bl _jd_id
    mov x19, sp
1:  mov x0, x19
    bl _tpl_list
    cbnz x0, 9f
    CSTR x0, "features: the pack lacks this processor list, its template is placed as it is:"
    bl _rt_log
    mov x0, x19
    bl _rt_log
    mov x0, #0
9:  LEAVE

.set TQ_PROCS, 0                    ; PLI* or 0
.set TQ_TOTAL, 8                    ; i32 sum of the weights
.set TQ_LIST, 16                    ; entries of 24 bytes: TPL*, u32 weights up to here, u32 rotations, u8 rotation[4]
FEATURE "template", _template_compile, _template_place
FN _template_compile
    ENTER 160
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "templates"
    bl _jd_need
    mov x22, x0
    ldr w9, [x22, #JN_COUNT]
    mov w10, #24
    mul w1, w9, w10
    add w1, w1, #TQ_LIST
    mov x0, x19
    bl _fc_alloc
    mov x21, x0
    mov w26, #0
    add x25, x21, #TQ_LIST
    ldr x24, [x22, #JN_CHILD]
1:  cbz x24, 7f
    mov x0, x24
    CSTR x1, "data"
    bl _jd_need
    mov x27, x0
    CSTR x1, "id"
    bl _jd_need
    mov x28, x0
    bl _f2_tpl
    str x0, [x25]
    mov x0, x24
    CSTR x1, "weight"
    bl _jd_need
    bl _jd_i32
    add w26, w26, w0
    mov w9, #4
    stp w26, w9, [x25, #8]
    MOV32 w9, 0x03020100
    str w9, [x25, #16]
    mov x0, x27
    CSTR x1, "rotations"
    bl _jd_get
    cbz x0, 6f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_ARR
    b.ne 6f
    ldr w9, [x0, #JN_COUNT]
    sub w10, w9, #1
    cmp w10, #4
    b.hs 8f
    str w9, [x25, #12]
    ldr x27, [x0, #JN_CHILD]
    add x23, x25, #16
2:  cbz x27, 6f
    mov w28, #0
3:  ADR x9, rotnames
    ldr x1, [x9, x28, lsl #3]
    mov x0, x27
    bl _jd_is
    cbnz w0, 4f
    add w28, w28, #1
    cmp w28, #4
    b.lo 3b
    b 8f
4:  strb w28, [x23], #1
    ldr x27, [x27, #JN_NEXT]
    b 2b
6:  add x25, x25, #24
    ldr x24, [x24, #JN_NEXT]
    b 1b
7:  str w26, [x21, #TQ_TOTAL]
    ; a list inside the feature is called after the first template
    ldr x0, [x22, #JN_CHILD]
    CSTR x1, "data"
    bl _jd_need
    CSTR x1, "id"
    bl _jd_need
    mov x1, sp
    mov w2, #128
    bl _jd_id
    mov x0, sp
    CSTR x1, "#processors"
    bl _strcat
    mov x0, x20
    CSTR x1, "processors"
    bl _jd_get
    mov x1, sp
    bl _f2_procs
    str x0, [x21, #TQ_PROCS]
    COMPILED
8:  CSTR x0, "features: a template's rotations are not what they should be"
    bl _rt_panic
.section __DATA_CONST,__const
.p2align 3
rotnames: .quad Lrot0, Lrot1, Lrot2, Lrot3
.section __TEXT,__cstring,cstring_literals
Lrot0: .asciz "none"
Lrot1: .asciz "clockwise_90"
Lrot2: .asciz "180"
Lrot3: .asciz "counterclockwise_90"
.text

FN _template_place
    PLACE TP_BYTES
    ldr w1, [x21, #TQ_TOTAL]
    RBOUND w1
    add x25, x21, #TQ_LIST
1:  ldr w9, [x25, #8]
    cmp w9, w0
    b.hi 2f
    add x25, x25, #24
    b 1b
2:  ldr w1, [x25, #12]
    RBOUND w1
    add x9, x25, #16
    ldrb w26, [x9, x0]
    ldr x25, [x25]
    ; half its size to the west and north, turned with it
    ldrh w9, [x25, #TPL_SIZE]
    ldrh w10, [x25, #TPL_SIZE+4]
    lsr w9, w9, #1
    lsr w10, w10, #1
    tst w26, #1
    csel w11, w9, w10, eq           ; along x, along z
    csel w12, w10, w9, eq
    ; x: - for none and counterclockwise, z: - for none and clockwise
    cmp w26, #0
    ccmp w26, #3, #4, ne
    cneg w11, w11, eq
    cmp w26, #2
    cneg w12, w12, lo
    add w22, w22, w11
    add w24, w24, w12
    mov x0, sp
    movi v0.2d, #0
    stp q0, q0, [x0]
    stp q0, q0, [x0, #32]
    stp q0, q0, [x0, #64]
    stp w22, w23, [x0, #TP_POS]
    str w24, [x0, #TP_POS+8]
    stp w22, w23, [x0, #TP_REF]
    str w24, [x0, #TP_REF+8]
    strb w26, [x0, #TP_ROT]
    mov w9, #TPF_WET
    strb w9, [x0, #TP_FLAGS]
    mov w9, #3
    str w9, [x0, #TP_UPD]
    str x20, [x0, #TP_RAND]
    ldr x1, [x21, #TQ_PROCS]
    bl _tpl_use
    mov x0, x19
    mov x1, x25
    mov x2, sp
    bl _tpl_place
    LEAVE
