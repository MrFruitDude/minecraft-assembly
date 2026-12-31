; Cracks that others make in blocks: a list by who breaks, told by packet 6 of a server, and their quads.
; Source: horizon-client game/blocks/block_breaking.rs destroy_block_progress, game/interface/frame_geometry.rs cracks (within
; 32 blocks of the camera, the furthest on each block), vanilla's sweep every 20 ticks of what is older than 400. Main thread.
; Simpler: six faces around the block's outline like our own cracks in main.s, not the faces of its model; at most 64
; breakers and 8 blocks a frame; the block we mine ourselves shows only our own.
;
; _crk_set(w0 breaker, w1 x, w2 y, w3 z, w4 stage)   0 to 9; anything else: that one has stopped
; _crk_reset()                                       the world is left
; _crk_frame(FP*, const i32 mine[3] or 0)            after the entities' quads and before what is drawn over them
; _crk_on_packet                                     listener of play.s for packet 6: fn(ctx, const u64 *fields, w2 id)
; _crk_n                                             u32: how many break something now
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set CAP, 64
.set CR_ID, 0
.set CR_X, 4
.set CR_Y, 8
.set CR_Z, 12
.set CR_STAGE, 16
.set CR_AT, 24                      ; i64 game time it last changed
.set CR_SIZE, 32
.set QUADCAP, 16384                 ; QUADS of client.s
.set ONCE, 8

.zerofill __DATA,__bss,cr,CR_SIZE*CAP,4
.globl _crk_n
.zerofill __DATA,__bss,_crk_n,4,2
.zerofill __DATA,__bss,cr_swept,8,3
.section __TEXT,__const
.p2align 2
sides:   .byte 0,-1,0, 0,1,0, 0,0,-1, 0,0,1, -1,0,0, 1,0,0
corners: .byte 4,0,1,5, 2,6,7,3, 3,1,0,2, 6,4,5,7, 2,0,4,6, 7,5,1,3 ; bit 0 the far x, 1 y, 2 z
uvs:     .byte 0,0, 0,16, 16,16, 16,0
.p2align 2
.text

FN _crk_reset
    ADR x9, _crk_n
    str wzr, [x9]
    ret

FN _crk_on_packet
    ldr w0, [x1]
    ldr w2, [x1, #16]
    ldr w3, [x1, #24]
    ldrb w4, [x1, #32]
    ldr w1, [x1, #8]
FN _crk_set
    ADR x9, cr
    ADR x10, _crk_n
    ldr w11, [x10]
    ADR x12, _lvl_main
    ldr x12, [x12, #LVL_TIME]
    mov w13, #0
    mov x14, x9                     ; the oldest, for when there is no room
    mov x15, x9
1:  cmp w13, w11
    b.hs 3f
    ldr w16, [x15, #CR_ID]
    cmp w16, w0
    b.eq 5f
    ldr x16, [x15, #CR_AT]
    ldr x17, [x14, #CR_AT]
    cmp x16, x17
    csel x14, x15, x14, lt
    add x15, x15, #CR_SIZE
    add w13, w13, #1
    b 1b
3:  cmp w4, #10                     ; a new one
    b.hs 9f
    cmp w11, #CAP
    csel x15, x15, x14, lo
    cinc w11, w11, lo
    str w11, [x10]
4:  stp w0, w1, [x15, #CR_ID]
    stp w2, w3, [x15, #CR_Y]
    str w4, [x15, #CR_STAGE]
    str x12, [x15, #CR_AT]
9:  ret
5:  cmp w4, #10
    b.lo 4b
; the last one takes the place of x15. x9 cr, x10 _crk_n, w11 how many. Keeps w0-w7, w13, x14
Ldrop:
    sub w11, w11, #1
    str w11, [x10]
    add x16, x9, x11, lsl #5
    ldp q0, q1, [x16]
    stp q0, q1, [x15]
    ret

; Lsweep: every 20 ticks those nobody has gone on with for 400 are forgotten. Leaf but for Ldrop
Lsweep:
    ADR x9, _lvl_main
    ldr x12, [x9, #LVL_TIME]
    ADR x9, cr_swept
    ldr x13, [x9]
    sub x13, x12, x13
    cmp x13, #20
    b.lo 9f
    str x12, [x9]
    ADR x9, cr
    ADR x10, _crk_n
    ldr w11, [x10]
    mov x15, x9
    mov w13, #0
    str x30, [sp, #-16]!
1:  cmp w13, w11
    b.hs 3f
    ldr x14, [x15, #CR_AT]
    subs x14, x12, x14
    ccmp x14, #0, #8, ge            ; a clock that was put back counts as too old
    mov w16, #400
    ccmp x14, x16, #0, ge
    b.le 2f
    bl Ldrop
    b 1b
2:  add x15, x15, #CR_SIZE
    add w13, w13, #1
    b 1b
3:  ldr x30, [sp], #16
9:  ret

.set L_BOX, 0                       ; f64[6]
.set L_BOXES, 48                    ; f64[6][BOX_MAX]
.set L_SIZE, (L_BOXES + 48*BOX_MAX + 15) & ~15
FN _crk_frame
    ADR x9, _crk_n
    ldr w9, [x9]
    cbnz w9, 1f
    ret
1:  ENTER L_SIZE
    mov x19, x0
    mov x20, x1
    bl Lsweep
    ADR x21, cr
    mov w22, #0
    mov w28, #ONCE
2:  ADR x9, _crk_n
    ldr w9, [x9]
    cmp w22, w9
    b.hs 9f
    add x23, x21, x22, lsl #5
    add w22, w22, #1
    ldp w24, w25, [x23, #CR_X]
    ldr w26, [x23, #CR_Z]
    cbz x20, 3f
    ldp w10, w11, [x20]
    ldr w12, [x20, #8]
    cmp w10, w24
    ccmp w11, w25, #0, eq
    ccmp w12, w26, #0, eq
    b.eq 2b
3:  ; another one further in the same block, or as far and before this in the list?
    ldr w27, [x23, #CR_STAGE]
    mov x10, x21
    mov w11, #0
4:  cmp w11, w9
    b.hs 6f
    ldp w12, w13, [x10, #CR_X]
    ldp w14, w15, [x10, #CR_Z]
    cmp w12, w24
    ccmp w13, w25, #0, eq
    ccmp w14, w26, #0, eq
    b.ne 5f
    cmp w15, w27
    b.hi 2b
    b.lo 5f
    add w16, w11, #1
    cmp w16, w22
    b.lo 2b
5:  add x10, x10, #CR_SIZE
    add w11, w11, #1
    b 4b
6:  ; within 32 blocks
    fmov d3, #0.5
    scvtf d0, w24
    scvtf d1, w25
    scvtf d2, w26
    add x9, x19, #FP_CAMX
    ldp d4, d5, [x9]
    ldr d6, [x9, #16]
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fsub d0, d0, d4
    fsub d1, d1, d5
    fsub d2, d2, d6
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    mov x9, #1024
    scvtf d1, x9
    fcmp d0, d1
    b.gt 2b
    ldr w9, [x19, #FP_ENTQUADS]
    mov w10, #QUADCAP - 6
    cmp w9, w10
    b.hi 9f
    mov w0, w24
    mov w1, w25
    mov w2, w26
    bl _world_get_block
    cbz w0, 2b
    mov w1, w0
    add x0, sp, #L_BOXES
    mov w2, w24
    mov w3, w25
    mov w4, w26
    bl _block_outline
    cbz w0, 2b
    ; the box around all of them
    add x9, sp, #L_BOXES
    ldp q0, q1, [x9]                ; least x y, least z and most x
    ldr q2, [x9, #32]               ; most y z
7:  subs w0, w0, #1
    b.eq 8f
    add x9, x9, #48
    ldp q3, q4, [x9]
    ldr q5, [x9, #32]
    fmin v0.2d, v0.2d, v3.2d
    fmin v6.2d, v1.2d, v4.2d
    fmax v1.2d, v1.2d, v4.2d
    mov v1.d[0], v6.d[0]
    fmax v2.2d, v2.2d, v5.2d
    b 7b
8:  stp q0, q1, [sp, #L_BOX]
    str q2, [sp, #L_BOX+32]
    bl Lquads
    subs w28, w28, #1
    b.ne 2b
9:  LEAVE

; Lquads(x19 FP*, w24-w26 the block, w27 stage; the caller's sp: L_BOX): six quads, lit like the brightest neighbour
Lquads:
    mov x9, sp
    ENTER
    mov x21, x9
    mov w20, #0
    ADR x22, sides
    mov w23, #6
1:  ldrsb w0, [x22], #1
    ldrsb w1, [x22], #1
    ldrsb w2, [x22], #1
    add w0, w0, w24
    add w1, w1, w25
    add w2, w2, w26
    bl _world_get_light
    and w9, w0, #0xf0
    and w10, w0, #0x0f
    and w11, w20, #0xf0
    and w12, w20, #0x0f
    cmp w9, w11
    csel w9, w9, w11, hi
    cmp w10, w12
    csel w10, w10, w12, hi
    orr w20, w9, w10
    subs w23, w23, #1
    b.ne 1b
    add w27, w27, #T_BREAK_0
    ldr w9, [x19, #FP_ENTQUADS]
    ldr x10, [x19, #FP_ENT]
    add w11, w9, #6
    str w11, [x19, #FP_ENTQUADS]
    mov w11, #EV_SIZE*4
    umaddl x10, w9, w11, x10
    ldp q0, q1, [x21, #L_BOX]
    ldr q2, [x21, #L_BOX+32]
    ext v3.16b, v1.16b, v2.16b, #8  ; the far corner: most x y
    dup v4.2d, v2.d[1]              ; most z
    MOV64 x9, 0x3f50624dd2f1a9fc    ; 0.001 out of the block
    dup v5.2d, x9
    fsub v0.2d, v0.2d, v5.2d
    fsub v1.2d, v1.2d, v5.2d
    fadd v3.2d, v3.2d, v5.2d
    fadd v4.2d, v4.2d, v5.2d
    add x9, x19, #FP_CAMX
    ldr q6, [x9]
    ldr d7, [x9, #16]
    fsub v0.2d, v0.2d, v6.2d
    fsub v3.2d, v3.2d, v6.2d
    fsub d1, d1, d7
    fsub d4, d4, d7
    fcvtn v0.2s, v0.2d              ; least x y
    fcvtn v3.2s, v3.2d
    fcvt s1, d1
    fcvt s4, d4
    mov s16, v0.s[1]
    mov s17, v3.s[1]
    ADR x11, corners
    ADR x12, uvs
    mov w13, #0
2:  ldrb w14, [x11, w13, uxtw]
    tst w14, #1
    fcsel s5, s3, s0, ne
    tst w14, #2
    fcsel s6, s17, s16, ne
    tst w14, #4
    fcsel s7, s4, s1, ne
    stp s5, s6, [x10]
    str s7, [x10, #EV_Z]
    and w14, w13, #3
    add x14, x12, x14, lsl #1
    ldrb w15, [x14]
    ldrb w16, [x14, #1]
    ucvtf s5, w15
    ucvtf s6, w16
    stp s5, s6, [x10, #EV_U]
    mov w14, #-1
    stp w27, w14, [x10, #EV_LAYER]
    str w20, [x10, #EV_LIGHT]
    add x10, x10, #EV_SIZE
    add w13, w13, #1
    cmp w13, #24
    b.lo 2b
    LEAVE
