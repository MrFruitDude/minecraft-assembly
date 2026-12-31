; Sky and block light of one chunk.
;
; The nine chunks are unpacked into byte planes of 48x48 columns, 16 cells to a vector, and each
; plane is relaxed in place: cell = max(cell, brightest neighbour - max(1, opacity)). Levels only
; rise and never pass 15, so this ends, and it ends at the one fixed point. A flag per layer says
; whether it can still change, so dark rock and open sky cost nothing.
;
; Only rows 3..44 are relaxed. The others keep their own sources (open sky, emitters), which the
; rows beside them read. They are 14 or more steps away from the centre chunk, so what they would
; pass on from elsewhere, 14 at most, has faded to 0 there.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set ROW, 48                        ; bytes per row of a plane
.set LAYER, 48*48                   ; bytes per layer of a plane
.set FIRST_ROW, 3
.set ROWS, 42
.set RISE, 14                       ; layers above the highest block that block light can reach

; Stack layout. The dirty flags have a spare byte on both ends for the layers -1 and H.
.set L_DSKY, 16
.set L_DBLK, 416
.set L_BYTES, 832                   ; a multiple of 64, cleared as a whole

; Open sky, in the program's file: see chunk_air in world.s. The pages of light alone, 13 to 18
.section __CHUNK,__sky
.p2align 14
light_sky: .fill (CH_MAPSIZE - 13*CH_PAGE)*CH_COPIES, 1, 0xF0
.if CH_LIGHT > 13*CH_PAGE || CH_LIGHT <= 12*CH_PAGE
    .error "page 13 is not the first with light alone"
.endif
.text

; Lfill, but it does not write what is there already, so pages that chunks share stay shared. Clobbers x0, x1, v1-v4, w9.
Lkeep:
    cbz x1, 3f
1:  ldp q1, q2, [x0]
    ldp q3, q4, [x0, #32]
    cmeq v1.16b, v1.16b, v0.16b
    cmeq v2.16b, v2.16b, v0.16b
    cmeq v3.16b, v3.16b, v0.16b
    cmeq v4.16b, v4.16b, v0.16b
    and v1.16b, v1.16b, v2.16b
    and v3.16b, v3.16b, v4.16b
    and v1.16b, v1.16b, v3.16b
    uminv b1, v1.16b
    fmov w9, s1
    cbnz w9, 2f
    stp q0, q0, [x0]
    stp q0, q0, [x0, #32]
2:  add x0, x0, #64
    subs x1, x1, #64
    b.ne 1b
3:  ret

; Fills x1 bytes (a multiple of 64) at x0 with v0. Clobbers x0, x1.
Lfill:
    cbz x1, 2f
1:  stp q0, q0, [x0]
    stp q0, q0, [x0, #32]
    add x0, x0, #64
    subs x1, x1, #64
    b.ne 1b
2:  ret

; v0 = emission << 4 | dampening of the 16 states in v0 and v1. x16 = _st_fast. Clobbers v2, v3, x17.
Lgather:
    movi v3.2d, #0
.irp i, 0, 1, 2, 3, 4, 5, 6, 7
    umov w17, v0.h[\i]
    add x17, x16, x17, lsl #2
    ld1 {v3.b}[\i], [x17]
.endr
.irp i, 0, 1, 2, 3, 4, 5, 6, 7
    umov w17, v1.h[\i]
    add x17, x16, x17, lsl #2
    ld1 {v3.b}[8+\i], [x17]
.endr
    mov v0.16b, v3.16b
    ret
.if FS_LIGHT
    .error "Lgather reads byte 0 of _st_fast"
.endif

; One 16-cell piece of a row. \src is its chunk, \k its place in the row. x16 = _st_fast, v24 = 15,
; v25 = 1. Collects v16 = OR of emission, v17 = AND of sky, v18 = OR of sky.
.macro UNPACK src, k
    ldp q0, q1, [\src], #32
    dup v2.8h, v0.h[0]
    cmeq v3.8h, v0.8h, v2.8h
    cmeq v4.8h, v1.8h, v2.8h
    and v3.16b, v3.16b, v4.16b
    uminv b3, v3.16b
    fmov w17, s3
    cbz w17, 31f
    umov w17, v0.h[0]               ; mostly 16 times the same
    ldr w17, [x16, x17, lsl #2]
    dup v0.16b, w17
    b 32f
31: bl Lgather
32:
    and v1.16b, v0.16b, v24.16b
    ushr v0.16b, v0.16b, #4
    cmeq v2.16b, v1.16b, #0
    umax v1.16b, v1.16b, v25.16b
    ldr q3, [x2, #(LAYER + 16*\k)]  ; full sky light goes on down where the opacity is 0
    and v2.16b, v2.16b, v3.16b
    str q1, [x1, #(16*\k)]
    str q2, [x2, #(16*\k)]
    str q0, [x3, #(16*\k)]
    orr v16.16b, v16.16b, v0.16b
    and v17.16b, v17.16b, v2.16b
    orr v18.16b, v18.16b, v2.16b
.endm

; _light_chunk(chunk *n[9]): writes CH_LIGHT of n[4] from the blocks of all nine. MT.
; Reads CH_BLOCKS, CH_MAXY, CH_LFLAGS and CH_LVL only, of the level its lowest block and height, which are the same in all of ours. All nine are of the level of n[4].
FN _light_chunk
    ENTER L_BYTES
    mov x19, x0

    ; w29 is the frame; x28 = layers of the level, d8 = full sky light of the level, 15 or 0
    ldr x9, [x19, #4*8]
    ldr w10, [x9, #CH_LFLAGS]
    ldr x9, [x9, #CH_LVL]
    ldp w12, w28, [x9, #LVL_MINY]
    sbfx w10, w10, #0, #1
    and w10, w10, #15
    fmov s8, w10
    ; x20 = layers that hold blocks. Clamped, so a bad CH_MAXY cannot lead outside the planes.
    mov x20, #0
    mov x9, #0
1:  ldr x10, [x19, x9, lsl #3]
    ldrsw x11, [x10, #CH_MAXY]
    sub x11, x11, w12, sxtw
    cmp x11, x20
    csel x20, x11, x20, gt
    add x9, x9, #1
    cmp x9, #9
    b.ne 1b
    cmp x20, x28
    csel x20, x20, x28, lt
    ; x21 = H, the layers to compute. All above is open sky.
    add x21, x20, #RISE
    cmp x21, x28
    csel x21, x21, x28, lt

    ; Planes: attenuation (H layers), sky and block light (H + 2, for a layer below and above)
    add x0, x21, x21, lsl #1
    add x0, x0, #4
    mov x9, #LAYER
    mul x0, x0, x9
    bl _malloc
    cbnz x0, 1f
    CSTR x0, "light: out of memory"
    bl _rt_panic
1:  mov x25, x0
    mov x9, #LAYER
    mov x22, x0                     ; attenuation
    madd x23, x21, x9, x22
    add x23, x23, #LAYER            ; sky, layer 0
    add x24, x21, #2
    madd x24, x24, x9, x23          ; block light, layer 0

    ; Flags
    movi v0.16b, #0
    mov x0, sp
    mov x1, #L_BYTES
    bl Lfill

    ; The layer below the world is dark. From the highest block up it is air under open sky,
    ; up to and including the layer above H, which also stands for the sky above the world.
    sub x0, x23, #LAYER
    mov x1, #LAYER
    bl Lfill
    sub x0, x24, #LAYER
    mov x1, #LAYER
    bl Lfill
    mov x9, #LAYER
    sub x10, x21, x20
    mul x11, x10, x9                ; bytes from the highest block to H
    mul x12, x20, x9
    add x0, x24, x12
    add x1, x11, #LAYER
    bl Lfill
    dup v0.16b, v8.b[0]
    add x0, x23, x12
    add x1, x11, #LAYER
    bl Lfill
    movi v0.16b, #1
    add x0, x22, x12
    mov x1, x11
    bl Lfill

    ; Unpack from the top down, and find the layers where light can move.
    mov w26, #0                     ; any emitter
    fmov w27, s8                    ; the layer above has full sky light somewhere
    subs x0, x20, #1
    b.mi 5f
    mov x9, #LAYER
    madd x1, x0, x9, x22
    madd x2, x0, x9, x23
    madd x3, x0, x9, x24
    lsl x4, x0, #9
    add x4, x4, #CH_BLOCKS
    ADR x16, _st_fast
    ldr x16, [x16]
    movi v24.16b, #15
    movi v25.16b, #1
    add x13, sp, #L_DSKY
    add x14, sp, #L_DBLK
1:  movi v16.16b, #0
    movi v17.16b, #15
    movi v18.16b, #0
    mov x5, x19
    mov w9, #3
2:  ldp x6, x7, [x5], #16
    ldr x8, [x5], #8
    add x6, x6, x4
    add x7, x7, x4
    add x8, x8, x4
    mov w10, #16
3:  UNPACK x6, 0
    UNPACK x7, 1
    UNPACK x8, 2
    add x1, x1, #ROW
    add x2, x2, #ROW
    add x3, x3, #ROW
    subs w10, w10, #1
    b.ne 3b
    subs w9, w9, #1
    b.ne 2b
    umaxv b16, v16.16b
    uminv b17, v17.16b
    umaxv b18, v18.16b
    fmov w10, s16
    fmov w11, s17
    fmov w12, s18
    cbz w10, 4f                     ; emitters: this layer and the two beside it
    mov w26, #1
    add x15, x14, x0
    strb w26, [x15, #-1]
    strb w26, [x15]
    strb w26, [x15, #1]
4:  cmp w11, #15                    ; not all full, and lit from above: sky light spreads here
    ccmp w27, #0, #4, ne
    cset w11, ne
    strb w11, [x13, x0]
    mov w27, w12
    mov x9, #(2*LAYER)
    sub x1, x1, x9
    sub x2, x2, x9
    sub x3, x3, x9
    sub x4, x4, #512
    subs x0, x0, #1
    b.pl 1b

5:  mov x0, x23
    mov x1, x22
    add x2, sp, #L_DSKY
    mov x3, x21
    bl Lrelax
    cbz w26, 1f
    mov x0, x24
    mov x1, x22
    add x2, sp, #L_DBLK
    mov x3, x21
    bl Lrelax

    ; Pack the centre 16x16 columns, then open sky above.
1:  ldr x0, [x19, #(4*8)]
    MOV32 x9, CH_LIGHT
    add x0, x0, x9
    add x1, x23, #(16*ROW + 16)
    add x2, x24, #(16*ROW + 16)
    mov x3, x21
2:  mov w4, #16
3:  ldr q0, [x1], #ROW
    ldr q1, [x2], #ROW
    sli v1.16b, v0.16b, #4
    str q1, [x0], #16
    subs w4, w4, #1
    b.ne 3b
    add x1, x1, #(LAYER - 16*ROW)
    add x2, x2, #(LAYER - 16*ROW)
    subs x3, x3, #1
    b.ne 2b
    sub x1, x28, x21
    lsl x1, x1, #8
    mov x23, x0
    mov x24, x1
    ; The first light of a chunk made of its own pages: whole pages of open sky are the same ones in all chunks. Nobody has written
    ; to them. A later light goes to a copy that is not made so (light_job in stream.s).
    ldr x9, [x19, #(4*8)]
    CH_ISMAPPED 9, 10, 11
    b.ne 4f
    fmov w10, s8
    cbz w10, 4f                     ; dark: a new chunk is that already
    MOV32 x2, CH_MAPSIZE
    add x2, x9, x2
    mov x10, #(CH_PAGE-1)
    add x0, x23, x10
    bic x0, x0, x10                 ; the first whole page
    subs x2, x2, x0
    b.ls 4f
    sub x26, x0, x23                ; what is left to fill below it
    ldp w10, w11, [x9]              ; CH_X, CH_Z
    CH_COPY 10, 10, 11
    MOV32 x11, CH_MAPSIZE - 13*CH_PAGE
    ADR x1, light_sky
    madd x1, x10, x11, x1
    bl _chunk_map
    cmp x0, #0
    csel x24, x24, x26, eq
4:  shl v0.16b, v8.16b, #4
    dup v0.16b, v0.b[0]
    mov x0, x23
    mov x1, x24
    bl Lkeep
    mov x0, x25
    bl _free
    LEAVE

; Lrelax(x0 plane, x1 attenuation, x2 dirty flags, x3 layers): raises the plane to its fixed point.
; A clear flag means the layer agrees with itself and with both layers beside it. Goes down and up
; through the flagged layers in turn until a whole pass finds none. Leaf, no callee-saved registers.
Lrelax:
    movi v6.16b, #0
    mov x4, #-1                     ; direction of this pass
1:  mov x6, #0                      ; layers done in this pass
    mov x7, x3
    sub x5, x3, #1
    cmp x4, #0
    csel x5, x5, xzr, lt
2:  ldrb w8, [x2, x5]
    cbz w8, 7f
    strb wzr, [x2, x5]
    mov x6, #1
    mov x9, #LAYER
    mul x9, x5, x9
    add x13, x0, x9
    add x14, x1, x9
    add x13, x13, #(FIRST_ROW*ROW)
    add x14, x14, #(FIRST_ROW*ROW)
    mov x10, #ROW                   ; row step: north to south, then back
    mov w12, #0                     ; whether the layer changed

    ; One sweep over the rows. v3-v5 carry the finished row before this one.
3:  sub x15, x13, x10
    ldp q3, q4, [x15]
    ldr q5, [x15, #32]
    movi v7.16b, #0
    mov w11, #ROWS
4:  add x15, x13, x10
    add x16, x13, #LAYER
    sub x17, x13, #LAYER
    ldp q0, q1, [x13]
    ldr q2, [x13, #32]
    ldp q16, q17, [x15]
    ldr q18, [x15, #32]
    ldp q19, q20, [x16]
    ldr q21, [x16, #32]
    ldp q22, q23, [x17]
    ldr q24, [x17, #32]
    ldp q25, q26, [x14]
    ldr q27, [x14, #32]
    ; Brightest of the four neighbours in other rows
    umax v3.16b, v3.16b, v16.16b
    umax v4.16b, v4.16b, v17.16b
    umax v5.16b, v5.16b, v18.16b
    umax v19.16b, v19.16b, v22.16b
    umax v20.16b, v20.16b, v23.16b
    umax v21.16b, v21.16b, v24.16b
    umax v3.16b, v3.16b, v19.16b
    umax v4.16b, v4.16b, v20.16b
    umax v5.16b, v5.16b, v21.16b
    uqsub v3.16b, v3.16b, v25.16b
    uqsub v4.16b, v4.16b, v26.16b
    uqsub v5.16b, v5.16b, v27.16b
    umax v3.16b, v3.16b, v0.16b
    umax v4.16b, v4.16b, v1.16b
    umax v5.16b, v5.16b, v2.16b
    ; Along the row, two steps east and west. Nothing comes in from its ends.
.rept 2
    ext v16.16b, v6.16b, v3.16b, #15
    ext v17.16b, v3.16b, v4.16b, #1
    ext v18.16b, v3.16b, v4.16b, #15
    ext v19.16b, v4.16b, v5.16b, #1
    ext v20.16b, v4.16b, v5.16b, #15
    ext v21.16b, v5.16b, v6.16b, #1
    umax v16.16b, v16.16b, v17.16b
    umax v18.16b, v18.16b, v19.16b
    umax v20.16b, v20.16b, v21.16b
    uqsub v16.16b, v16.16b, v25.16b
    uqsub v18.16b, v18.16b, v26.16b
    uqsub v20.16b, v20.16b, v27.16b
    umax v3.16b, v3.16b, v16.16b
    umax v4.16b, v4.16b, v18.16b
    umax v5.16b, v5.16b, v20.16b
.endr
    eor v0.16b, v0.16b, v3.16b
    eor v1.16b, v1.16b, v4.16b
    eor v2.16b, v2.16b, v5.16b
    orr v0.16b, v0.16b, v1.16b
    orr v7.16b, v7.16b, v2.16b
    orr v7.16b, v7.16b, v0.16b
    stp q3, q4, [x13]
    str q5, [x13, #32]
    add x13, x13, x10
    add x14, x14, x10
    subs w11, w11, #1
    b.ne 4b
    ; Turn round on the last row and sweep again until nothing changes.
    umaxv b7, v7.16b
    fmov w9, s7
    cbz w9, 5f
    mov w12, #1
    sub x13, x13, x10
    sub x14, x14, x10
    neg x10, x10
    b 3b
5:  cbz w12, 7f
    add x9, x2, x5
    strb w12, [x9, #-1]
    strb w12, [x9, #1]
7:  add x5, x5, x4
    subs x7, x7, #1
    b.ne 2b
    neg x4, x4
    cbnz x6, 1b
    ret
