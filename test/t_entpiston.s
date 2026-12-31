; entmodel.s: blocks that a piston moves, and falling blocks. Expected states, places, light and shades follow
; moving_pistons.rs, piston_shape.rs, mesher.rs flat_light and minecarts.rs emit_model_faces; the quads themselves are model.s's.
;   MCASM_MINECRAFT_DIR=... TN=entpiston tools/t.sh entmodel assets font jmath rng pack model item nbt gui text json
.include "test.inc"
.include "parity.inc"
.set CAP, 1024
.set MP_LVL, 0
.set MP_P, 8
.set MP_MOVED, 16
.set MP_DIR, 20
.set MP_EXT, 24
.set MP_SRC, 28
.set MP_PROG, 32
.set MP_PROGO, 36
.set MP_SIZE, 64
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,moves,4*MP_SIZE,4
.zerofill __DATA,__bss,nmoves,4,2
.zerofill __DATA,__bss,pending,4,2
.zerofill __DATA,__bss,world,4,2            ; state of every cell
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,mq,MQ_SIZE,4
.section __TEXT,__const
.p2align 3
cam: .double 0.25, 2.5, -0.5
eps: .float 0.00002
shades: .long 127, 255, 204, 204, 153, 153
steps: .long 0,-1,0, 0,1,0, 0,0,-1, 0,0,1, -1,0,0, 1,0,0
.text
FN _world_get_block
    ADR x9, world
    ldr w0, [x9]
    ret
; light of a cell: each neighbour has its own
light:
FN _world_get_light
    add w9, w0, w1, lsl #1
    add w9, w9, w2, lsl #2
    and w9, w9, #15
    add w10, w0, w0, lsl #1
    add w10, w10, w1, lsl #2
    add w10, w10, w1
    add w10, w10, w2, lsl #3
    sub w10, w10, w2
    and w10, w10, #15
    orr w0, w9, w10, lsl #4
    ret
nth:
    ADR x9, nmoves
    ldr w9, [x9]
    cmp w0, w9
    b.hs 1f
    ADR x9, moves
    lsl w0, w0, #6
    add x0, x9, x0
    ret
1:  mov x0, #0
    ret
is_pending:
    ADR x9, pending
    ldr w0, [x9]
    ret
; a biome's colour that tells the cell: r = 100 + x, g = 100 + y, b = 100 + z
tint:
    add w0, w0, #100
    add w1, w1, #100
    add w2, w2, #100
    orr w0, w2, w0, lsl #16
    orr w0, w0, w1, lsl #8
    ret

; expect(w0 state, x1 i32 cell[3] of its light, x2 EV of the first quad, d0, d1, d2 its corner, w3 1 = all faces have the
; light of the cell above) -> x0 the EV after, w1 what differs: 1 place, 2 colour, 4 light
expect:
    ENTER 48
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov w28, w3
    ADR x9, cam
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    mov w22, #0
    ldp w1, w2, [x20]
    ldr w3, [x20, #8]
    ADR x4, mq
    CKCALL _model_quads
    mov w23, w0
    ADR x24, mq
    add x24, x24, #MQ_RUN0
1:  cbz w23, 9f
    sub w23, w23, #1
    ldp x25, x26, [x24], #16
2:  cbz w26, 1b
    sub w26, w26, #1
    mov w27, #0
3:  add w9, w27, w27, lsl #1
    add x9, x25, w9, uxtw #1
.irp i, 0, 1, 2
    ldrsh w10, [x9, #\i*2]
    scvtf d0, w10
    mov x11, #0x4070000000000000    ; 256
    fmov d1, x11
    fdiv d0, d0, d1
    ldr s2, [x21, #\i*4]
    fcvt d2, s2
  .if \i == 0
    fadd d0, d0, d8
  .elseif \i == 1
    fadd d0, d0, d9
  .else
    fadd d0, d0, d10
  .endif
    fabd d0, d0, d2
    ADR x11, eps
    ldr s1, [x11]
    fcvt d1, s1
    fcmp d0, d1
    b.le 31f
    orr w22, w22, #1
31:
.endr
    ; colour
    ldrb w9, [x25, #BQ_FACE]
    ADR x10, shades
    ldr w9, [x10, w9, uxtw #2]
    ldrb w11, [x25, #BQ_TINT]
.irp i, 0, 1, 2
    mov w12, #255
    cbz w11, 32f
    ldr w12, [x20, #\i*4]
    add w12, w12, #100
32: mul w12, w12, w9                ; within one step of c * shade / 255
    ldrb w13, [x21, #EV_COLOR+\i]
    mov w14, #255
    mul w13, w13, w14
    subs w12, w12, w13
    cneg w12, w12, mi
    cmp w12, #255
    b.ls 33f
    orr w22, w22, #2
33:
.endr
    ; light: of the cell the face looks at when it can be hidden, else of its own; piston heads have no other case
    ldrb w9, [x25, #BQ_CULL]
    ldp w0, w1, [x20]
    ldr w2, [x20, #8]
    cmp w28, #1
    b.eq 34f
    cmp w9, #5
    b.hi 34f
    add w9, w9, w9, lsl #1
    ADR x10, steps
    add x10, x10, w9, uxtw #2
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    add w0, w0, w11
    add w1, w1, w12
    add w2, w2, w13
34: add w1, w1, w28
    bl light
    ldr w9, [x21, #EV_LIGHT]
    cmp w9, w0
    b.eq 35f
    orr w22, w22, #4
35: add x21, x21, #EV_SIZE
    add w27, w27, #1
    cmp w27, #4
    b.lo 3b
    add x25, x25, #BQ_SIZE
    b 2b
9:  mov x0, x21
    mov w1, w22
    LEAVE

; one(x0 moved, w1 facing, w2 extending, w3 source, s0 before, s1 now): the only move, at (3, 4, -5) in level 77
one:
    ENTER 16
    stp s0, s1, [sp]
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _st_find
    ADR x9, moves
    mov x10, #77
    MOV64 x11, (3<<38)|((0x2000000-5)<<12)|(4+2048)
    stp x10, x11, [x9]
    stp w0, w20, [x9, #MP_MOVED]
    stp w21, w22, [x9, #MP_EXT]
    ldp s0, s1, [sp]
    stp s1, s0, [x9, #MP_PROG]
    ADR x9, nmoves
    mov w10, #1
    str w10, [x9]
    LEAVE
; draw(w0 level, s0 partial) -> w0
draw:
    stp x29, x30, [sp, #-16]!
    mov w3, w0
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    CKCALL _entm_build_pistons
    ldp x29, x30, [sp], #16
    ret
; WANT text, state, cell x, y, z, corner x, y, z (in 1/64), n: the next block in verts from x24 on; x25 counts checks
.macro WANT state, x, y, z, cx, cy, cz, mode=0
    CSTR x0, "\state"
    bl _st_find
    mov w9, #\x
    mov w10, #\y
    mov w11, #\z
    stp w9, w10, [sp]
    str w11, [sp, #8]
    mov w9, #\cx
    mov w10, #\cy
    mov w11, #\cz
    scvtf d0, w9, #6
    scvtf d1, w10, #6
    scvtf d2, w11, #6
    mov x1, sp
    mov x2, x24
    mov w3, #\mode
    bl expect
    mov x24, x0
    mov w26, w1
    cmp w1, #0
    cset w0, eq
    CHECK "\state", x26
.endm
.macro ALL
    ADR x9, verts
    sub x9, x24, x9
    lsr x9, x9, #7
    cmp x9, x23
    cset w0, eq
    CHECK "as many quads as that", x23
.endm
.macro DRAW lvl, part
    mov w0, #\lvl
    fmov s0, #\part
    bl draw
    mov w23, w0
    ADR x24, verts
.endm
.macro ONE state, dir, ext, src, a, b
    CSTR x0, "\state"
    mov w1, #\dir
    mov w2, #\ext
    mov w3, #\src
    movi d0, #0
  .if \a
    fmov s0, #0.5
  .endif
    fmov s1, #0.5
  .if \b
    fmov s1, #1.0
  .endif
    bl one
.endm
.macro NONE text
    cmp w23, #0
    cset w0, eq
    CHECK "\text", x23
.endm

FN _main
    ENTER 32
    GOT x9, ___stdoutp              ; what was printed before a crash is seen
    ldr x0, [x9]
    mov x1, #0
    mov w2, #2
    mov x3, #0
    bl _setvbuf
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _assets_open
    cbnz w0, 8f
    bl _model_init
    cbnz w0, 8f
    bl _entm_init
    cbnz w0, 8f
    GOT x0, _model_item
    GOT x1, _model_quads
    GOT x2, _model_tint_rgb
    bl _entm_set_models
    ADR x9, cam
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ADR x9, frame
    stp d0, d1, [x9, #FP_CAMX]
    str d2, [x9, #FP_CAMZ]
    DRAW 77, 0.5
    NONE "nothing before the functions are set"
    ADR x0, nth
    ADR x1, is_pending
    ADR x2, tint
    CKCALL _entm_set_pistons
    DRAW 77, 0.5
    NONE "nothing moves"
    ; pushed east, half way through the first tick: progress 0.25, so 0.75 short of (3, 4, -5); it comes from x 2
    ONE minecraft:stone, FACE_EAST, 1, 0, 0, 0
    DRAW 77, 0.5
    WANT "minecraft:stone", 2, 4, -5, 144, 256, -320
    ALL
    DRAW 78, 0.5
    NONE "another level"
    DRAW 77, 2.0                            ; not further than the tick: 0.5
    WANT "minecraft:stone", 2, 4, -5, 160, 256, -320
    ; pulled: a sticky piston that looks up takes a block down: from y 5
    ONE minecraft:stone, FACE_UP, 0, 0, 1, 1
    DRAW 77, 0.5                            ; progress 0.75: 0.25 above
    WANT "minecraft:stone", 3, 5, -5, 192, 272, -320
    ALL
    ; a block with a biome's colour, pushed north: from z -4
    ONE "minecraft:grass_block[snowy=false]", FACE_NORTH, 1, 0, 1, 1
    DRAW 77, 0.5
    WANT "minecraft:grass_block[snowy=false]", 3, 4, -4, 192, 256, -304
    ALL
    ; the head on its way out: short up to half of the way
    ONE "minecraft:piston_head[facing=west,short=false,type=sticky]", FACE_WEST, 1, 1, 0, 0
    DRAW 77, 1.0
    WANT "minecraft:piston_head[facing=west,short=true,type=sticky]", 4, 4, -5, 224, 256, -320
    ALL
    ONE "minecraft:piston_head[facing=west,short=true,type=sticky]", FACE_WEST, 1, 1, 1, 1
    DRAW 77, 0.5
    WANT "minecraft:piston_head[facing=west,short=false,type=sticky]", 4, 4, -5, 208, 256, -320
    ALL
    ; a piston going back: its head comes to the cell, the base stands there
    ONE "minecraft:sticky_piston[extended=false,facing=south]", FACE_SOUTH, 0, 1, 0, 0
    DRAW 77, 0.5                            ; 0.25: 0.75 before it
    WANT "minecraft:piston_head[facing=south,short=false,type=sticky]", 3, 4, -4, 192, 256, -272
    WANT "minecraft:sticky_piston[extended=true,facing=south]", 3, 4, -5, 192, 256, -320
    ALL
    ONE "minecraft:piston[extended=false,facing=down]", FACE_DOWN, 0, 1, 1, 1
    DRAW 77, 0.5                            ; 0.75
    WANT "minecraft:piston_head[facing=down,short=true,type=normal]", 3, 3, -5, 192, 240, -320
    WANT "minecraft:piston[extended=true,facing=down]", 3, 4, -5, 192, 256, -320
    ALL
    ONE minecraft:air, FACE_DOWN, 1, 0, 1, 1
    DRAW 77, 0.5
    NONE "air"
    ; always bright
    ONE minecraft:magma_block, FACE_EAST, 1, 0, 0, 0
    DRAW 77, 0.5
    ADR x9, verts
    ldr w9, [x9, #EV_LIGHT]
    cmp w9, #0xff
    cset w0, eq
    CHECK "magma", x9
    ; it has arrived: what stands there until the mesh has it
    ADR x9, nmoves
    str wzr, [x9]
    CSTR x0, "minecraft:stone"
    bl _st_find
    ADR x9, world
    str w0, [x9]
    ADR x9, pending
    mov w10, #1
    str w10, [x9]
    DRAW 77, 0.5
    WANT "minecraft:stone", 3, 4, -5, 192, 256, -320
    ALL
    DRAW 77, 0.5
    WANT "minecraft:stone", 3, 4, -5, 192, 256, -320
    ALL
    ONE minecraft:stone, FACE_EAST, 1, 0, 0, 0
    DRAW 77, 0.5                            ; the cell moves again: once
    WANT "minecraft:stone", 2, 4, -5, 144, 256, -320
    ALL
    ADR x9, nmoves
    str wzr, [x9]
    ADR x9, pending
    str wzr, [x9]
    DRAW 77, 0.5
    NONE "the mesh has it"
    ADR x9, pending
    mov w10, #1
    str w10, [x9]
    DRAW 77, 0.5
    NONE "and it is forgotten"

    ; a falling block: middle of its feet at (3.5, 4.25, -4.5)
    ADR x20, ent
    CSTR x0, "minecraft:falling_block"
    bl _ent_find
    str w0, [x20, #EN_TYPE]
    mov w9, #EF2_ALIVE
    str w9, [x20, #EN_FLAGS]
    fmov d0, #3.5
    fmov d1, #4.25
    fmov d2, #-4.5
    stp d0, d1, [x20, #EN_POS]
    str d2, [x20, #EN_POS+16]
    stp d0, d1, [x20, #EN_PREV]
    str d2, [x20, #EN_PREV+16]
    CSTR x0, "minecraft:gravel"
    bl _st_find
    str w0, [x20, #EN_DATA0]
    bl fall
    WANT "minecraft:gravel", 3, 4, -5, 192, 272, -320, 1
    ALL
    ldr w9, [x20, #EN_DATA0]
    ADR x10, world
    str w9, [x10]
    bl fall
    NONE "in a cell with the same block"
    CSTR x0, "entpiston"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP: no pack or no game\n"
    bl _printf
    mov w0, #0
    LEAVE
fall:
    stp x29, x30, [sp, #-16]!
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    mov x4, #0
    fmov s0, #0.5
    CKCALL _entm_build
    mov w23, w0
    ADR x24, verts
    ldp x29, x30, [sp], #16
    ret
