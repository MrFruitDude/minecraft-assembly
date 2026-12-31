; entmodel.s: what keeps the water out of a boat (game/entities/boats/mod.rs, "BoatRenderer.submitTypeAdditions"). The box
; is worked out by hand from the model boat#water_patch: 28 x 16 x 3 pixels, turned flat, its top level with the boat's.
;   sh build/t_entmodel/mask.sh, or: MCASM_MINECRAFT_DIR=... TN=entmask tools/t.sh entmodel assets font jmath rng pack \
;   model item nbt gui text json
.include "test.inc"
.include "parity.inc"
.ifndef FP_MASK                             ; until mask.patch is in
.set NOMASK, 1
.set FP_MASK, 480
.set FP_MASKQUADS, 476
.endif
.set CAP, 2048
.zerofill __DATA,__bss,frame,FP_SIZE+16,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,4096,4
.zerofill __DATA,__bss,eo,32,4
.zerofill __DATA,__bss,water,4,2            ; its state
.zerofill __DATA,__bss,levels,8,2           ; the cells that hold it: from this y to below that
.zerofill __DATA,__bss,box,24,3
.section __TEXT,__const
.p2align 3
size: .float 1.375, 0.5625                  ; an oak boat's box
.p2align 3
; x, y, z from; x, y, z to: relative to the camera at 0.25, 66.5, -4.5, the boat at 0.5, 64.4, 2
want: .float -0.25, -1.725, 5.625, 0.75, -1.5375, 7.375
turned: .float -0.625, -1.725, 6.0, 1.125, -1.5375, 7.0
eps: .float 0.00001
.p2align 3
cam: .double 0.25, 66.5, -4.5
high: .double 64.4
deep: .double 64.5
.text
; the world of this test: water from levels[0] to below levels[1]
FN _world_get_block
    ADR x9, levels
    ldp w10, w11, [x9]
    ADR x9, water
    ldr w9, [x9]
    cmp w1, w10
    ccmp w1, w11, #0, ge
    csel w0, w9, wzr, lt
    ret
FN _world_get_light
    mov w0, #0xf0
    ret
; draw(cstr type, w1 yaw / 90, w2 from, w3 to, w4 a frame of the world, w5 boats, d0 y) -> w0 quads of all masks
draw:
    ENTER 16
    stp w4, w5, [sp]
    fmov d8, d0
    mov w22, w1
    ADR x9, levels
    stp w2, w3, [x9]
    mov x20, x0
    ADR x19, ent
    mov x0, x19
    mov x1, #4096
    bl _bzero
    mov x0, x20
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    mov w9, #90
    mul w9, w9, w22
    scvtf s0, w9
    str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_PYAW]
    fmov d0, #0.5
    fmov d2, #2.0
    stp d0, d8, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d8, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    ADR x9, size
    ldr d0, [x9]
    str d0, [x19, #EN_WIDTH]
    ADR x20, frame
    str wzr, [x20, #FP_MASKQUADS]
    ldr w9, [sp]
    cbz w9, 1f
    ADR x0, eo
    CKCALL _entm_frame
1:  mov x0, x20
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    fmov s0, #1.0
    mov x4, #0
    CKCALL _entm_build
    mov w21, w0
    ldr w9, [sp, #4]
    subs w9, w9, #1
    str w9, [sp, #4]
    b.ne 1b
    mov x0, x20
    CKCALL _entm_frame_end
    ldr w0, [x20, #FP_MASKQUADS]
    mov w1, w21
    LEAVE
; bounds(x0 box wanted) -> w0 1 when the first six quads of the mask fill exactly that
bounds:
    ADR x9, frame
    ldr x9, [x9, #FP_MASK]
    ldr q0, [x9]
    mov v1.16b, v0.16b
    mov w10, #24
1:  ldr q2, [x9], #EV_SIZE
    fmin v0.4s, v0.4s, v2.4s
    fmax v1.4s, v1.4s, v2.4s
    subs w10, w10, #1
    b.ne 1b
    ldr q2, [x0]
    ldur q3, [x0, #12]
    fabd v0.4s, v0.4s, v2.4s
    fabd v1.4s, v1.4s, v3.4s
    mov v0.s[3], wzr
    mov v1.s[3], wzr
    fmax v0.4s, v0.4s, v1.4s
    fmaxv s0, v0.4s
    ADR x9, eps
    ldr s1, [x9]
    fcmp s0, s1
    cset w0, ls
    ret
.macro DRAW type, turn, from, to, world, n, y
    CSTR x0, "minecraft:\type"
    mov w1, #\turn
    mov w2, #\from
    mov w3, #\to
    mov w4, #\world
    mov w5, #\n
    ADR x9, \y
    ldr d0, [x9]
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
.macro BOX text, want
    ADR x0, \want
    bl bounds
    CHECK "\text", #0
.endm
FN _main
    ENTER
    GOT x9, ___stdoutp
    ldr x0, [x9]
    mov x1, #0
    mov w2, #2
    mov x3, #0
    bl _setvbuf
.ifdef NOMASK
    CSTR x0, "SKIP entmask: mask.patch is not in\n"
    bl _printf
    mov w0, #0
    LEAVE
.endif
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
    CSTR x0, "minecraft:water"
    bl _st_find
    ADR x9, water
    str w0, [x9]
    cmp w0, #0
    cset w0, gt
    CHECK "the state of water", #0
    ADR x9, cam
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ADR x9, frame
    stp d0, d1, [x9, #FP_CAMX]
    str d2, [x9, #FP_CAMZ]

    DRAW oak_boat, 0, 60, 65, 1, 1, high    ; the water's surface at 64.889, the boat's top at 64.9625
    mov w25, w24
    IS "a floating boat", w23, #6
    BOX "its opening", want
    DRAW oak_boat, 1, 60, 65, 1, 1, high
    BOX "and turned by 90 degrees", turned
    DRAW cherry_chest_boat, 0, 60, 65, 1, 1, high
    IS "a boat with a chest", w23, #6
    DRAW oak_boat, 0, 0, 0, 1, 1, high
    IS "on land as well", w23, #6
    IS "the boat itself is as it was", w24, w25
    DRAW oak_boat, 0, 60, 66, 1, 1, high    ; under more water a cell is full: 65 is over 64.9625
    IS "none under water", w23, #0
    IS "but the boat", w24, w25
    DRAW oak_boat, 0, 65, 66, 1, 1, deep    ; the top at 65.0625, in the cell above: 65.889
    IS "none with the top in the next cell's water", w23, #0
    DRAW oak_boat, 0, 60, 65, 1, 1, deep
    IS "but over it", w23, #6
    DRAW bamboo_raft, 0, 60, 65, 1, 1, high
    IS "none for a raft", w23, #0
    cmp w24, #6
    cset w0, ge
    CHECK "which is drawn", x24
    DRAW bamboo_chest_raft, 0, 60, 65, 1, 1, high
    IS "nor for one with a chest", w23, #0
    DRAW oak_boat, 0, 60, 65, 0, 1, high
    IS "none outside of the world", w23, #0
    DRAW oak_boat, 0, 60, 65, 1, 3, high
    IS "three boats", w23, #18
    BOX "the first as before", want
    DRAW oak_boat, 0, 60, 65, 1, 100, high
    cmp w23, #512
    cset w0, ls
    CHECK "a hundred do not go past the end", x23
    IS "and each is drawn", w24, w25
    DRAW minecart, 0, 60, 65, 1, 1, high
    IS "a minecart has none", w23, #0
    CSTR x0, "entmask"
    bl _t_done
    LEAVE
88: CSTR x0, "SKIP entmask: no assets\n"
    bl _printf
    mov w0, #0
    LEAVE
