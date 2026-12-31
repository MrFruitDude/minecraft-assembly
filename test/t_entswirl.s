; entmodel.s: the shell of charged creepers and of withers at half health (mobs/render.rs energy_swirl): its quads leave
; the entities' list for FP_SWIRL and carry how far the picture has moved. Expected numbers are worked out here by hand.
;   sh build/t_entmodel/swirl.sh, or, with swirl.patch in: MCASM_MINECRAFT_DIR=... TN=entswirl tools/t.sh entmodel assets \
;   font jmath rng pack model item nbt gui text json
.include "test.inc"
.include "parity.inc"
.set CAP, 2048
.set BITS, EN_DATA0+8                       ; HDF_* of hostile.s
.set CHARGED, 0
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,4096,4
.zerofill __DATA,__bss,eo,32,4
.section __TEXT,__const
.p2align 3
cam: .double 0.25, 66.5, -4.5
.text
; make(cstr type, w1 age)
make:
    ENTER
    mov x20, x0
    mov w21, w1
    ADR x19, ent
    mov x0, x19
    mov x1, #4096
    bl _bzero
    mov x0, x20
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    str w21, [x19, #EN_AGE]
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
; draw(s0 partial) -> w0 quads, w1 shells' quads, x2 theirs
draw:
    ENTER
    fmov s8, s0
    ADR x20, frame
    ADR x0, eo
    CKCALL _entm_frame
    mov x0, x20
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    fmov s0, s8
    mov x4, #0
    CKCALL _entm_build
    mov w21, w0
    mov x0, x20
    CKCALL _entm_frame_end
    mov w0, w21
    ldr w1, [x20, #FP_SWIRLQUADS]
    ldr x2, [x20, #FP_SWIRL]
    LEAVE
; near(w0 colour, w1 side, w2 up: 65536 a picture, w3) -> w0 1 when each half is within w3 of that
near:
    and w9, w0, #0xffff
    lsr w10, w0, #16
    subs w9, w9, w1
    cneg w9, w9, mi
    subs w10, w10, w2
    cneg w10, w10, mi
    cmp w9, w3
    ccmp w10, w3, #2, ls
    cset w0, ls
    ret
.macro IS text, reg, val
    cmp \reg, \val
    cset w0, eq
    CHECK "\text", #0
.endm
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
    ADR x9, cam
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ADR x9, frame
    stp d0, d1, [x9, #FP_CAMX]
    str d2, [x9, #FP_CAMZ]

    CSTR x0, "minecraft:creeper"
    mov w1, #130
    bl make
    movi d0, #0
    bl draw
    mov w22, w0
    mov w23, w1
    IS "a creeper has six boxes", w22, #36
    IS "and no shell", w23, #0
    ADR x9, ent
    mov w10, #1<<CHARGED
    str w10, [x9, #BITS]
    fmov s0, #0.5
    bl draw
    mov w22, w0
    mov w23, w1
    mov x24, x2
    IS "the shell is not among the others", w22, #36
    IS "it has six boxes too", w23, #36
    ; 130.5 ticks: 1.305 pictures to the side and up
    ldr w0, [x24, #EV_COLOR]
    mov w1, #19988                      ; 0.305 * 65536 = 19988.5
    mov w2, #19988
    mov w3, #2
    bl near
    CHECK "how far it has moved", #0
    ldr w9, [x24, #EV_LAYER]
    tst w9, #1<<30
    cset w0, ne
    CHECK "a picture of the skins' page", #0
    ldr w9, [x24, #EV_LIGHT]
    lsr w9, w9, #26                     ; log2 of the size - 4: creeper_armor.png is 64 by 32
    IS "64 by 32", w9, #(2|1<<3)

    CSTR x0, "minecraft:wither"
    mov w1, #40
    bl make
    ADR x9, ent
    MOV32 w10, 0x43960000               ; 300
    MOV32 w11, 0x43168000               ; 150.5
    str w10, [x9, #EN_MAXHP]
    str w11, [x9, #EN_HEALTH]
    movi d0, #0
    bl draw
    mov w22, w0
    mov w23, w1
    IS "a wither above half its health", w23, #0
    ADR x9, ent
    MOV32 w11, 0x43160000               ; 150
    str w11, [x9, #EN_HEALTH]
    movi d0, #0
    bl draw
    mov w25, w1
    mov x24, x2
    IS "at half: the same body", w0, w22
    cmp w25, #0
    cset w0, ne
    CHECK "and a shell", #0
    ; 3 cos(0.8) = 2.0901201 pictures to the side, 0.4 up
    ldr w0, [x24, #EV_COLOR]
    mov w1, #5906                       ; 0.0901201 * 65536 = 5906.1
    mov w2, #26214                      ; 0.4 * 65536 = 26214.4
    mov w3, #14                         ; the cosine is Mth's: a step of its table moves it 3 sin(0.8) 2 pi = 13.5
    bl near
    CHECK "its way swings", #0
    CSTR x0, "entswirl"
    bl _t_done
    LEAVE
88: CSTR x0, "SKIP entswirl: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
