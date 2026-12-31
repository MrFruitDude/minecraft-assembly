; entmodel.s: what glows (game/entities/glowing.rs mark_outline, creatures/mod.rs layers_only) and the four images of an
; invisible illusioner (mobs/illusioner.rs offsets, wobble, step). Expected places are worked out here from those formulas.
;   sh build/t_entmodel/glow.sh, or, with outline.patch in: MCASM_MINECRAFT_DIR=... TN=entglow tools/t.sh entmodel assets \
;   font jmath rng pack model item nbt gui text json
.include "test.inc"
.include "parity.inc"
.set CAP, 2048
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,plain,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,4096,4
.zerofill __DATA,__bss,eo,32,4
.zerofill __DATA,__bss,glow,4,2             ; what the callback says
.zerofill __DATA,__bss,asked,8,3
.zerofill __DATA,__bss,puffs,8,3            ; how many, and of whom
.zerofill __DATA,__bss,who,8,3
.zerofill __DATA,__bss,off,96,3             ; the places of the images without their wobble
.zerofill __DATA,__bss,settled,96,3
.section __TEXT,__const
.p2align 3
cam: .double 0.25, 66.5, -4.5
width: .double 0.025, 0.0125, 0.025
speed: .double 0.5, 0.75, 0.7
eps: .double 0.00002
.text
glows:
    ADR x9, asked
    str x0, [x9]
    ADR x9, glow
    ldr w0, [x9]
    ret
puff:
    ADR x9, puffs
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    ADR x9, who
    str x0, [x9]
    ret

; make(cstr type)
make:
    ENTER
    mov x20, x0
    ADR x19, ent
    mov x0, x19
    mov x1, #4096
    bl _bzero
    mov x0, x20
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    mov w9, #77
    str w9, [x19, #EN_ID]
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #2.0
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    fmov s0, #1.0
    str s0, [x19, #EN_WIDTH]
    fmov s0, #2.0
    str s0, [x19, #EN_HEIGHT]
    LEAVE
; draw(w0 1 = invisible, w1 what the callback says, s0 partial, w2 1 = a frame of the world) -> w0 quads, w1 silhouettes
draw:
    ENTER
    mov w22, w2
    fmov s8, s0
    ADR x19, ent
    ldr w9, [x19, #EN_FLAGS]
    bfi w9, w0, #13, #1
    str w9, [x19, #EN_FLAGS]
    ADR x9, glow
    str w1, [x9]
    ADR x20, frame
    cbz w22, 1f
    ADR x0, eo
    CKCALL _entm_frame
1:  mov x0, x20
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    fmov s0, s8
    mov x4, #0
    CKCALL _entm_build
    mov w21, w0
    mov x0, x20
    CKCALL _entm_frame_end
    mov w0, w21
    ldr w1, [x20, #FP_GLOWQUADS]
    LEAVE
; same(x0 EV*, x1 EV*, w2 quads, w3 colour or 0: that of x1) -> w0 1 when places, pictures and colour are those
same:
    lsl w2, w2, #2
1:  cbz w2, 8f
    ldp x9, x10, [x0]
    ldp x11, x12, [x1]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 9f
    ldp w9, w10, [x0, #16]
    ldp w11, w12, [x1, #16]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    b.ne 9f
    ldr w9, [x0, #EV_COLOR]
    ldr w10, [x1, #EV_COLOR]
    cmp w3, #0
    csel w10, w3, w10, ne
    cmp w9, w10
    b.ne 9f
    add x0, x0, #EV_SIZE
    add x1, x1, #EV_SIZE
    sub w2, w2, #1
    b 1b
8:  mov w0, #1
    ret
9:  mov w0, #0
    ret
keep:                                       ; what was drawn: plain, for later
    ADR x0, plain
    ADR x1, verts
    mov w2, #CAP*128
    b _memcpy
; images(w0 quads of one, d0 age with partial) -> w0 1 when all quads of an image have the same distance from plain; off
images:
    ENTER
    mov w19, w0
    fmov d8, d0
    mov w20, #0
    mov w28, #1
    ADR x21, verts
    ADR x27, off
1:  ADR x22, plain
    ldp s10, s11, [x21]                     ; the first corner tells the distance
    ldp s0, s1, [x22]
    fsub s10, s10, s0
    fsub s11, s11, s1
    ldr s12, [x21, #8]
    ldr s0, [x22, #8]
    fsub s12, s12, s0
    lsl w23, w19, #2
2:  ldp s0, s1, [x21]
    ldp s2, s3, [x22]
    ldr s4, [x21, #8]
    ldr s5, [x22, #8]
    fsub s0, s0, s2
    fsub s1, s1, s3
    fsub s4, s4, s5
    fabd s0, s0, s10
    fabd s1, s1, s11
    fabd s4, s4, s12
    fmaxnm s0, s0, s1
    fmaxnm s0, s0, s4
    fcvt d0, s0
    ADR x9, eps
    ldr d1, [x9]
    fcmp d0, d1
    b.le 3f
    mov w28, #0
3:  add x21, x21, #EV_SIZE
    add x22, x22, #EV_SIZE
    subs w23, w23, #1
    b.ne 2b
    ; without its wobble
    fcvt d10, s10
    fcvt d11, s11
    fcvt d12, s12
    stp d10, d11, [x27]
    str d12, [x27, #16]
    mov w24, #0
4:  ADR x9, speed
    ldr d1, [x9, w24, uxtw #3]
    scvtf d0, w20
    fmadd d0, d8, d1, d0
    bl _cos
    ADR x9, width
    ldr d1, [x9, w24, uxtw #3]
    ldr d2, [x27, w24, uxtw #3]
    fmsub d2, d0, d1, d2
    str d2, [x27, w24, uxtw #3]
    add w24, w24, #1
    cmp w24, #3
    b.lo 4b
    add x27, x27, #24
    add w20, w20, #1
    cmp w20, #4
    b.lo 1b
    mov w0, w28
    LEAVE
; near(d0 share): is every place in off that share of the one in settled? -> w0
near:
    ADR x9, off
    ADR x10, settled
    mov w11, #12
    ADR x12, eps
    ldr d5, [x12]
    mov w0, #1
1:  ldr d1, [x9], #8
    ldr d2, [x10], #8
    fmul d2, d2, d0
    fabd d1, d1, d2
    fcmp d1, d5
    csel w0, wzr, w0, gt
    subs w11, w11, #1
    b.ne 1b
    ret
.macro DRAW inv, glow, part=0.0, world=1
    mov w0, #\inv
    mov w1, #\glow
    movi d0, #0
  .if \part > 0
    fmov s0, #\part
  .endif
    mov w2, #\world
    bl draw
    mov w23, w0
    mov w24, w1
.endm
.macro IS text, w, want
    cmp \w, \want
    cset w0, eq
    mov w9, \w
    CHECK "\text", x9
.endm
.macro TICK hurt
    ADR x9, ent
    ldr w10, [x9, #EN_AGE]
    add w10, w10, #1
    str w10, [x9, #EN_AGE]
    mov w10, #\hurt
    str w10, [x9, #EN_HURTTIME]
.endm
.macro IMAGES text
    ADR x9, ent
    ldr w9, [x9, #EN_AGE]
    scvtf d0, w9
    fadd d0, d0, d9
    mov w0, w25
    bl images
    CHECK "\text", #0
.endm

FN _main
    ENTER 32
    GOT x9, ___stdoutp
    ldr x0, [x9]
    mov x1, #0
    mov w2, #2
    mov x3, #0
    bl _setvbuf
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 88f
    bl _assets_open
    cbnz w0, 88f
    bl _model_init
    cbnz w0, 88f
    bl _entm_init
    cbnz w0, 88f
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
    movi d9, #0

    CSTR x0, "minecraft:pig"
    bl make
    DRAW 0, 0xff
    mov w25, w23
    cmp w25, #6
    cset w0, ge
    CHECK "a pig", x25
    IS "nothing glows before the function is set", w24, #0
    ADR x9, frame
    ldr x9, [x9, #FP_GLOW]
    cmp x9, #0
    cset w0, ne
    CHECK "where they would be", #0
    bl keep
    ADR x0, glows
    CKCALL _entm_set_glow
    DRAW 0, -1
    IS "the pig without glow", w23, w25
    IS "no silhouettes", w24, #0
    ADR x9, asked
    ldr x9, [x9]
    ADR x10, ent
    cmp x9, x10
    cset w0, eq
    CHECK "asked for the caller's entity", #0
    MOV32 w9, 0xFFAA00                      ; gold
    mov w1, w9
    mov w0, #0
    movi d0, #0
    mov w2, #1
    bl draw
    mov w23, w0
    mov w24, w1
    IS "drawn as ever", w23, w25
    IS "as many silhouettes", w24, w25
    ADR x0, verts
    ADR x1, plain
    mov w2, w25
    mov w3, #0
    bl same
    CHECK "the pig keeps its colours", #0
    ADR x9, frame
    ldr x0, [x9, #FP_GLOW]
    ADR x1, plain
    mov w2, w25
    MOV32 w3, 0xFF00AAFF                    ; r ff, g aa, b 00
    bl same
    CHECK "silhouettes at the same places in gold", #0
    DRAW 0, 0xff, 0.0, 0
    IS "none outside of a frame", w24, #0
    DRAW 1, 0xff
    IS "an invisible pig", w23, #0
    IS "its silhouette", w24, w25
    ADR x9, frame
    ldr x0, [x9, #FP_GLOW]
    ADR x1, plain
    mov w2, w25
    MOV32 w3, 0xFFFF0000                    ; blue
    bl same
    CHECK "the body of the invisible one in blue", #0
    DRAW 1, -1
    IS "invisible, no glow", w23, #0
    IS "and no silhouette", w24, #0
    ; two in one frame
    ADR x0, eo
    bl _entm_frame
    mov w26, #2
1:  ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    ldr w9, [x3, #EN_FLAGS]
    bfi w9, w26, #13, #1                    ; the first visible, the second not
    str w9, [x3, #EN_FLAGS]
    ADR x9, glow
    mov w10, #0xff
    str w10, [x9]
    movi d0, #0
    mov x4, #0
    bl _entm_build
    subs w26, w26, #1
    b.ne 1b
    ADR x0, frame
    bl _entm_frame_end
    ADR x9, frame
    ldr w24, [x9, #FP_GLOWQUADS]
    lsl w9, w25, #1
    IS "two pigs", w24, w9
    ; more than fit: 4096 quads
    ADR x0, eo
    bl _entm_frame
    mov w26, #1000
2:  ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    movi d0, #0
    mov x4, #0
    bl _entm_build
    subs w26, w26, #1
    b.ne 2b
    ADR x0, frame
    bl _entm_frame_end
    ADR x9, frame
    ldr w24, [x9, #FP_GLOWQUADS]
    IS "not more than fit", w24, #4096

    ; ---- the illusioner
    ADR x0, puff
    CKCALL _entm_set_puff
    CSTR x0, "minecraft:illusioner"
    bl make
    ADR x9, ent
    mov w10, #5
    str w10, [x9, #EN_AGE]
    DRAW 0, -1
    mov w25, w23
    cmp w25, #20
    cset w0, ge
    CHECK "an illusioner", x25
    bl keep
    lsl w26, w25, #2
    DRAW 1, -1
    IS "four images", w23, w26
    IMAGES "each is a whole one"
    movi d0, #0
    bl near                                 ; settled is 0
    CHECK "all where it stands, but for the wobble", #0
    ADR x9, puffs
    ldr x9, [x9]
    IS "no puff", w9, #0
    ; hurt for the last tick: they jump, and take three ticks for it
    TICK 1
    bl still
    DRAW 1, -1
    ADR x9, puffs
    ldr x9, [x9]
    IS "a puff", w9, #1
    ADR x9, who
    ldr x9, [x9]
    ADR x10, ent
    cmp x9, x10
    cset w0, eq
    CHECK "of this one", #0
    IMAGES "whole at the jump"
    movi d0, #0
    bl near
    CHECK "still at the old places", #0
    DRAW 1, -1
    ADR x9, puffs
    ldr x9, [x9]
    IS "one puff a tick", w9, #1
.rept 3
    TICK 0
    bl still
    DRAW 1, -1
.endr
    IMAGES "whole at the new places"
    ADR x9, off
    ADR x10, settled
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    ldp q4, q5, [x9, #64]
    stp q0, q1, [x10]
    stp q2, q3, [x10, #32]
    stp q4, q5, [x10, #64]
    bl allowed
    CHECK "new places are on the grid", x1
    ; hurt again, at 9: they go back to it
    TICK 9
    bl still
    DRAW 1, -1
    IMAGES "whole before the way back"
    fmov d0, #1.0
    bl near
    CHECK "the way back begins", #0
    TICK 8
    bl still
    fmov d9, #0.5
    DRAW 1, -1, 0.5
    IMAGES "whole on the way"
    movi d9, #0
    fmov d0, #0.5                           ; ticks 2 - 0.5 of 3, to the power of a quarter
    fmov d1, #0.25
    bl _pow
    bl near
    CHECK "on the way back", #0
    TICK 7
    TICK 6
    bl still
    DRAW 1, -1
    IMAGES "whole and back"
    movi d0, #0
    bl near
    CHECK "back where it stands", #0
    ADR x9, puffs
    ldr x9, [x9]
    IS "the way back has no puff", w9, #1
    ; glowing: all four
    DRAW 1, 0xff
    IS "four glowing images", w24, w26
    ; once a minute, also when nobody looked at that tick
    ADR x9, ent
    mov w10, #1203
    str w10, [x9, #EN_AGE]
    str wzr, [x9, #EN_HURTTIME]
    DRAW 1, -1
    ADR x9, puffs
    ldr x9, [x9]
    IS "once a minute", w9, #2
    ; visible again: one
    DRAW 0, -1
    IS "one again", w23, w25
    CSTR x0, "entglow"
    bl _t_done
    LEAVE
88: CSTR x0, "SKIP entglow: no assets\n"
    bl _printf
    mov w0, #0
    LEAVE
; still: plain once more, visible, for the pose moves with the age
still:
    ENTER
    mov w0, #0
    mov w1, #-1
    movi d0, #0
    mov w2, #1
    bl draw
    bl keep
    LEAVE
; allowed -> w0 1 when settled holds -3, -2.5 .. 3 along x and z, 0 or 1 along y; x1 the first that is not
allowed:
    ADR x9, settled
    mov x1, #0
    ADR x10, eps
    ldr d5, [x10]
1:  ldr d0, [x9, x1, lsl #3]
    mov x11, #3
    udiv x12, x1, x11
    msub x12, x12, x11, x1
    fmov d1, #1.0
    fmov d2, #2.0
    cmp x12, #1
    fcsel d3, d1, d2, eq                    ; steps per block
    fmov d4, #3.0
    fcsel d4, d1, d4, eq                    ; the largest
    fmul d6, d0, d3
    frinta d7, d6
    fabd d6, d6, d7
    fcmp d6, d5
    b.gt 9f
    fdiv d7, d7, d3
    fabs d6, d7
    fcmp d6, d4
    b.gt 9f
    cmp x12, #1
    b.ne 2f
    fcmp d7, #0.0
    b.lt 9f
2:  add x1, x1, #1
    cmp x1, #12
    b.lo 1b
    mov w0, #1
    ret
9:  mov w0, #0
    ret
