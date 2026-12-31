; entmodel.s: the beams of end crystals, and a dying dragon: its rays, its alpha and the second picture it dissolves by.
; The rows come from test/crystal_ref.py. sh build/t_entmodel/crystal.sh, or, with rays.patch in:
;   python3 -I test/crystal_ref.py THE_GAMES.jar > build/t_entcrystal/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entcrystal tools/t.sh entmodel assets font jmath rng pack model item nbt gui text json
.include "test.inc"
.include "parity.inc"
.set CAP, 4096
.set LAY_SKIN, 30
.set LAY_DISSOLVE, 8
.set BASE, 1<<13                            ; dragon.s: a crystal's fields
.set BITS, EN_DATA0+36
.set HASBEAM, EN_EXTRA+4
.set TARGET, EN_EXTRA+8
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,kept,256*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,4096,4
.zerofill __DATA,__bss,others,3*4096,4      ; two crystals, a creeper
.zerofill __DATA,__bss,eo,32,4
.zerofill __DATA,__bss,healer,8,3
.zerofill __DATA,__bss,nbox,8,3             ; how often asked, how often with the right box
.zerofill __DATA,__bss,ups,16*32,4          ; page, x, y, w, h of the pictures read
.zerofill __DATA,__bss,nups,4,2
.zerofill __DATA,__bss,worst,8,2            ; blocks, pictures
.section __DATA,__const
.p2align 3
.include "build/t_entcrystal/rows.inc"
.text
FN _drg_healer
    ADR x9, healer
    ldr x0, [x9]
    ret
; three things in the box: the one that is no crystal is the nearest
FN _ent_in_box
    ADR x9, nbox
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x10, ent                            ; 16 wide, 8 high, 32 more on every side
    ldp d0, d1, [x10, #EN_POS]
    ldp d2, d3, [x1]
    ldr d4, [x1, #32]
    fsub d5, d0, d2
    fsub d6, d1, d3
    fsub d7, d4, d1
    fcvtzs w11, d5
    fcvtzs w12, d6
    fcvtzs w13, d7
    cmp w11, #40
    b.ne 1f
    cmp w12, #32
    b.ne 1f
    cmp w13, #40
    b.ne 1f
    ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
1:  ADR x10, others
    add x11, x10, #4096
    add x12, x11, #4096
    stp x10, x12, [x2]
    str x11, [x2, #16]
    mov w0, #3
    ret
FN _ent_by_id
    ADR x9, others
    mov w10, #3
1:  ldr w11, [x9, #EN_ID]
    cmp w11, w0
    b.eq 2f
    add x9, x9, #4096
    subs w10, w10, #1
    b.ne 1b
    mov x9, #0
2:  mov x0, x9
    ret
upload:
    ADR x9, nups
    ldr w10, [x9]
    cmp w10, #16
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, ups
    add x9, x9, x10, lsl #5
    stp w0, w1, [x9]
    stp w2, w3, [x9, #8]
    str w4, [x9, #16]
1:  ret
; make(x0 EN*, cstr type, w2 id, w3 age)
make:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov x1, #4096
    bl _bzero
    mov x0, x20
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    str w21, [x19, #EN_ID]
    str w22, [x19, #EN_AGE]
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    fmov s0, #8.0
    str s0, [x19, #EN_HEIGHT]
    str s0, [x19, #EN_WIDTH]
    str s0, [x19, #EN_HEALTH]
    LEAVE
; draw(s0 partial) -> w0 quads, w1 rays' quads, x2 theirs. The camera is at the origin
draw:
    ENTER
    fmov s8, s0
    ADR x20, frame
    mov x0, x20
    CKCALL _entm_frame
    mov x0, x20
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    fmov s0, s8
    ADR x4, eo
    CKCALL _entm_build
    mov w21, w0
    mov x0, x20
    CKCALL _entm_frame_end
    mov w0, w21
    ldr w1, [x20, #FP_RAYQUADS]
    ldr x2, [x20, #FP_RAYS]
    LEAVE
; after(x0 cstr) -> x0 what follows it, a multiple of 8
after:
    ldrb w9, [x0], #1
    cbnz w9, after
    add x0, x0, #7
    and x0, x0, #~7
    ret
; near3(x0 EV*, x1 f32[3]) -> w0 1 if they are the same place; worst
near3:
    ldr d0, [x0]
    ldr s1, [x0, #8]
    mov v0.d[1], v1.d[0]
    ldr d2, [x1]
    ldr s3, [x1, #8]
    mov v2.d[1], v3.d[0]
    fabd v0.4s, v0.4s, v2.4s
    mov v0.s[3], wzr
    fmaxv s0, v0.4s
    ADR x9, worst
    ldr s1, [x9]
    fmax s1, s1, s0
    str s1, [x9]
    MOV32 w9, 0x3A83126F                    ; 0.001: sixty turns on top of each other, thirty blocks long
    fmov s1, w9
    fcmp s0, s1
    cset w0, ls
    ret
.macro IS text, reg, val, i=#0
    cmp \reg, \val
    cset w0, eq
    CHECK "\text", \i
.endm

.set R_AGE, 8
.set R_POS, 16
.set R_PREV, 40
.set R_TO, 64
.set R_PART, 96
.set R_N, 104
.set R_V, 112
; test_beams: every corner, its place in the picture and how light it is
test_beams:
    ENTER 16
    ADR x25, beams
    mov x26, #0
1:  ldr x0, [x25], #8
    cbz x0, 9f
    bl after
    mov x24, x0
    ADR x19, ent
    ldr x23, [x24]                          ; 0 a crystal, 1 the dragon
    mov x0, x19
    CSTR x1, "minecraft:end_crystal"
    CSTR x9, "minecraft:ender_dragon"
    cmp x23, #0
    csel x1, x1, x9, eq
    add w2, w26, #100
    ldr w3, [x24, #R_AGE]
    bl make
    ldp q0, q1, [x24, #R_POS]
    str q0, [x19, #EN_POS]
    str d1, [x19, #EN_POS+16]
    ldur q0, [x24, #R_PREV]
    ldr d1, [x24, #R_PREV+16]
    str q0, [x19, #EN_PREV]
    str d1, [x19, #EN_PREV+16]
    ldr s0, [x24, #R_PART]
    ADR x9, healer
    str xzr, [x9]
    bl draw                                 ; without a beam
    mov w22, w0
    CSTR x0, "something is drawn"
    cmp w22, #0
    cset w0, gt
    CHECK "something is drawn", x26
    cbnz x23, 2f
    mov w9, #1
    str w9, [x19, #HASBEAM]
    ldr q0, [x24, #R_TO]
    str d0, [x19, #TARGET]
    mov w9, v0.s[2]
    str w9, [x19, #TARGET+8]
    b 3f
2:  ADR x20, others
    mov x0, x20
    CSTR x1, "minecraft:end_crystal"
    mov w2, #7
    ldr w3, [x24, #R_AGE+4]
    bl make
    ldp q0, q1, [x24, #R_TO]
    str q0, [x20, #EN_POS]
    str d1, [x20, #EN_POS+16]
    ADR x9, healer
    str x20, [x9]
3:  ldr s0, [x24, #R_PART]
    bl draw
    sub w9, w0, w22
    ldr w27, [x24, #R_N]
    IS "as many quads more", w9, w27, x26
    b.ne 1b
    ADR x20, verts                          ; a crystal's beam comes last, a dragon's first
    cbnz x23, 4f
    add x20, x20, x22, lsl #7
4:  add x21, x24, #R_V
    lsl w27, w27, #2
    ; where the picture lies: from the first corner. In cells of 64 texels
    ldp s0, s1, [x20, #EV_U]
    ldp s2, s3, [x21, #12]
    MOV32 w9, BEAM_W
    MOV32 w10, BEAM_H
    scvtf s12, w9, #11                      ; of 2048
    scvtf s13, w10, #11
    fmsub s10, s2, s12, s0
    fmsub s11, s3, s13, s1
    mov w28, #1                             ; all right so far: places, 2 pictures, 4 colours, 8 the rest
    mov w23, #15
5:  mov x0, x20
    mov x1, x21
    bl near3
    cbnz w0, 6f
    and w23, w23, #~1
6:  ldp s0, s1, [x20, #EV_U]
    ldp s2, s3, [x21, #12]
    fmadd s2, s2, s12, s10
    fmadd s3, s3, s13, s11
    fabd s0, s0, s2
    fabd s1, s1, s3
    fmax s0, s0, s1
    ADR x9, worst
    ldr s1, [x9, #4]
    fmax s1, s1, s0
    str s1, [x9, #4]
    MOV32 w9, 0x38000000                    ; 2^-15, 1/16 texel: Ldraw draws every corner a hair towards the middle
    fmov s1, w9
    fcmp s0, s1
    b.ls 7f
    and w23, w23, #~2
7:  ldr w9, [x20, #EV_COLOR]
    ldr w10, [x21, #20]
    and w11, w9, #0xff
    and w12, w10, #0xff
    subs w11, w11, w12
    cneg w11, w11, mi
    lsr w9, w9, #24
    cmp w9, #255
    ccmp w11, #1, #2, eq                    ; one of 255 for a half that rounds
    b.ls 71f
    and w23, w23, #~4
71: ldrb w9, [x20, #EV_LIGHT]
    ldr w10, [x20, #EV_LAYER]
    cmp w9, #255
    b.ne 72f
    tbnz w10, #LAY_SKIN, 73f
72: and w23, w23, #~8
73: add x20, x20, #EV_SIZE
    add x21, x21, #24
    subs w27, w27, #1
    b.ne 5b
    and w0, w23, #1
    CHECK "where its corners are", x26
    ubfx w0, w23, #1, #1
    CHECK "where they are in the picture", x26
    ubfx w0, w23, #2, #1
    CHECK "from black to white", x26
    ubfx w0, w23, #3, #1
    CHECK "a picture at full light", x26
    fmov s0, #31.0
    fmov s1, #1.0
    fadd s0, s0, s1
    fmul s1, s10, s0
    fmul s2, s11, s0
    frintn s3, s1
    frintn s4, s2
    fabd s1, s1, s3
    fabd s2, s2, s4
    fmax s1, s1, s2
    MOV32 w9, 0x3B03126F                    ; 0.002
    fmov s2, w9
    fcmp s1, s2
    cset w0, ls
    CHECK "the picture starts at a cell", x26
    add x26, x26, #1
    b 1b
9:  LEAVE

; test_deaths: rays, alpha and the second picture. The first thing drawn, to know which pictures are read
.set D_PART, 8
.set D_YAW, 12
.set D_POS, 16
.set D_N, 40
.set D_V, 48
test_deaths:
    ENTER 16
    ADR x25, deaths
    mov x26, #0
1:  ldr x0, [x25], #8
    cbz x0, 9f
    bl after
    mov x24, x0
    ADR x19, ent
    mov x0, x19
    CSTR x1, "minecraft:ender_dragon"
    add w2, w26, #50
    mov w3, #300
    bl make
    ldr q0, [x24, #D_POS]
    ldr d1, [x24, #D_POS+16]
    str q0, [x19, #EN_POS]
    str d1, [x19, #EN_POS+16]
    str q0, [x19, #EN_PREV]
    str d1, [x19, #EN_PREV+16]
    ldr s0, [x24, #D_YAW]
    str s0, [x19, #EN_YAW]
    ldr s0, [x24, #D_PART]
    bl draw
    mov w22, w0
    IS "alive: no rays", w1, #0, x26
    ldr w9, [x24]
    str w9, [x19, #EN_DEATHTIME]
    str wzr, [x19, #EN_HEALTH]
    ldr s0, [x24, #D_PART]
    bl draw
    mov w27, w1
    mov x28, x2
    IS "dying: as many quads", w0, w22, x26
    ldr w9, [x24, #D_N]
    IS "how many rays", w27, w9, x26
    b.ne 5f
    cbz w27, 5f
    add x21, x24, #D_V
    lsl w27, w27, #2
    mov w23, #3
2:  mov x0, x28
    mov x1, x21
    bl near3
    cbnz w0, 3f
    and w23, w23, #~1
3:  ldr w9, [x28, #EV_COLOR]
    ldr w10, [x21, #12]
    cmp w9, w10
    b.eq 4f
    and w23, w23, #~2
4:  add x28, x28, #EV_SIZE
    add x21, x21, #16
    subs w27, w27, #1
    b.ne 2b
    and w0, w23, #1
    CHECK "where the rays go", x26
    lsr w0, w23, #1
    CHECK "their colours", x26
5:  cbnz x26, 6f
    ADR x0, upload
    CKCALL _entm_uploads
6:  ; the skin's quads, all but the eyes
    ADR x20, verts
    mov w27, w22
    lsl w27, w27, #2
    mov w21, #0
    mov w23, #0
    mov w28, #0
7:  ldr w9, [x20, #EV_LAYER]
    tbz w9, #LAY_DISSOLVE, 8f
    add w21, w21, #1
    ldrb w10, [x20, #EV_COLOR+3]
    ldr w11, [x24, #4]
    cmp w10, w11
    cinc w23, w23, ne
    ldrh w10, [x20, #EV_LIGHT+2]
    ; the last three read: the dragon and its eyes while it lived, then the picture that dissolves
    ADR x11, ups
    ADR x12, nups
    ldr w12, [x12]
    cmp w12, #3
    b.lo 8f
    sub w12, w12, #3
    add x11, x11, x12, lsl #5
    ldp w12, w13, [x11, #64]                ; page, x of the one
    ldr w14, [x11, #72]
    ldp w15, w16, [x11]                     ; and of the other
    ldr w17, [x11, #8]
    sub w13, w13, w16
    sub w14, w14, w17
    asr w13, w13, #6
    asr w14, w14, #6
    add w13, w13, #32
    add w14, w14, #32
    orr w13, w13, w14, lsl #6
    orr w13, w13, w12, lsl #12
    cmp w13, w10
    cinc w28, w28, ne
    ldrb w9, [x20, #EV_LAYER]
    cmp w9, w15
    cinc w28, w28, ne
8:  add x20, x20, #EV_SIZE
    subs w27, w27, #1
    b.ne 7b
    lsl w9, w22, #1                         ; half of all corners: the eyes are the same boxes
    IS "the skin dissolves, the eyes do not", w21, w9, x26
    IS "its alpha", w23, #0, x26
    IS "where the other picture is", w28, #0, x26
    add x26, x26, #1
    b 1b
9:  LEAVE

; test_far: a server's dragon: the nearest crystal around it, looked for every ten ticks
test_far:
    ENTER 16
    ADR x19, ent
    ADR x20, others
    ADR x9, healer
    str xzr, [x9]
    mov x0, x20
    CSTR x1, "minecraft:end_crystal"
    mov w2, #11
    mov w3, #40
    bl make
    add x0, x20, #4096
    CSTR x1, "minecraft:end_crystal"
    mov w2, #12
    mov w3, #40
    bl make
    add x0, x20, #8192
    CSTR x1, "minecraft:creeper"
    mov w2, #13
    mov w3, #40
    bl make
    mov x0, x19
    CSTR x1, "minecraft:ender_dragon"
    mov w2, #900
    mov w3, #20
    bl make
    fmov d0, #20.0
    str d0, [x20, #EN_POS]
    fmov d0, #-10.0
    add x21, x20, #4096
    str d0, [x21, #EN_POS+16]
    fmov d0, #1.0
    str d0, [x20, #8192+EN_POS]
    movi d0, #0
    bl draw
    mov w22, w0
    ADR x9, nbox
    ldr x9, [x9]
    IS "no world, nothing looked for", x9, #0
    str x20, [x19, #EN_LEVEL]               ; something that is not 0
    mov w9, #901
    str w9, [x19, #EN_ID]
    ADR x9, healer
    str x21, [x9]                           ; what it must look like
    movi d0, #0
    bl draw
    sub w23, w0, w22
    cmp w23, #7
    cset w0, hi
    CHECK "a beam", #0
    ADR x0, kept
    ADR x1, verts
    lsl w2, w23, #7
    bl _memcpy
    ADR x9, healer
    str xzr, [x9]
    movi d0, #0
    bl draw
    sub w9, w0, w22
    IS "as long a beam", w9, w23
    ADR x0, kept
    ADR x1, verts
    lsl w2, w23, #7
    bl _memcmp
    IS "to the nearest crystal", w0, #0
    ADR x9, nbox
    ldp w9, w10, [x9]
    IS "asked once", w9, #1
    IS "for 32 blocks around it", w10, #1
    mov w9, #29
    str w9, [x19, #EN_AGE]
    movi d0, #0
    bl draw
    ADR x9, nbox
    ldr w9, [x9]
    IS "nine ticks later: not again", w9, #1
    mov w9, #30
    str w9, [x19, #EN_AGE]
    movi d0, #0
    bl draw
    ADR x9, nbox
    ldr w9, [x9]
    IS "ten ticks later", w9, #2
    str wzr, [x19, #EN_HEALTH]
    movi d0, #0
    bl draw
    IS "none for a dead one", w0, w22
    LEAVE

FN _main
    ENTER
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
    bl test_deaths
    bl test_beams
    bl test_far
    ADR x9, worst
    ldp s0, s1, [x9]
    fcvt d0, s0
    fcvt d1, s1
    sub sp, sp, #16
    stp d0, d1, [sp]
    CSTR x0, "worst: %g blocks, %g of a page"
    bl _printf
    mov w0, #10
    bl _putchar
    add sp, sp, #16
    CSTR x0, "entcrystal"
    bl _t_done
    LEAVE
88: CSTR x0, "SKIP entcrystal: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
