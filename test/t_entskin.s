; entmodel.s: skins, capes and heads with a face, with skin functions of its own. sh build/t_entmodel/skin.sh:
;   python3 -I test/cape_ref.py > build/t_entskin/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entskin tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 2048
.set SO_SKIN, 0
.set SO_SKINID, 8
.set SO_DEF, 12
.set SO_SLIM, 16
.set SO_CAPEID, 20
.set SO_CAPE, 24
.set LAY_SKIN, 1<<30
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,verts,CAP*128,4
.zerofill __DATA,__bss,other,CAP*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.zerofill __DATA,__bss,hs,176,4
.zerofill __DATA,__bss,pl,4096,4
.zerofill __DATA,__bss,vt,4096,4
.zerofill __DATA,__bss,want,32,3        ; the SO the functions give
.zerofill __DATA,__bss,own,4,2          ; w1 of the last call
.zerofill __DATA,__bss,ups,32,3         ; u32 uploads, page x y w h of the last one, u32 1 = its pixels are pix
.zerofill __DATA,__bss,pix,16384,4
.zerofill __DATA,__bss,mats,128,4
.section __TEXT,__const
.p2align 2
.include "build/t_entskin/rows.inc"
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    mov w0, #0xF0
    ret
.p2align 2
skin_fn:
    ADR x9, own
    str w1, [x9]
    ADR x9, want
    ldp q0, q1, [x9]
    stp q0, q1, [x2]
    ret
up_fn:
    ENTER
    ADR x19, ups
    ldr w9, [x19]
    add w9, w9, #1
    str w9, [x19]
    stp w0, w1, [x19, #4]
    stp w2, w3, [x19, #12]
    str w4, [x19, #20]
    mov w9, #64
    cmp w3, w9
    ccmp w4, w9, #0, eq
    b.ne 1f
    mov x0, x5
    ADR x1, pix
    mov x2, #16384
    bl _memcmp
    cmp w0, #0
    cset w9, eq
    str w9, [x19, #24]
1:  LEAVE
; draw() -> w0 quads in verts; uploads go to ups
draw:
    ENTER
    ADR x0, eo
    bl _entm_frame
    bl build
    mov w19, w0
    bl uploads
    mov w0, w19
    LEAVE
build:
    stp x29, x30, [sp, #-16]!
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    ADR x4, emc
    ADR x9, part
    ldr s0, [x9]
    CKCALL _entm_build
    ldp x29, x30, [sp], #16
    ret
.zerofill __DATA,__bss,part,4,2
uploads:
    stp x29, x30, [sp, #-16]!
    ADR x9, ups
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ADR x0, up_fn
    CKCALL _entm_uploads
    ldp x29, x30, [sp], #16
    ret
; inside(w0 quads from the start of verts) -> w0 how many lie in the place of the last upload
inside:
    ADR x9, ups
    ldp w10, w11, [x9, #4]
    ldr w12, [x9, #12]
    orr w10, w10, #LAY_SKIN
    ADR x9, verts
    mov w1, #0
    mov w16, #2048
    scvtf s4, w16
1:  cbz w0, 3f
    ldr w13, [x9, #EV_LAYER]
    ldp s0, s1, [x9, #EV_U]
    ldp s2, s3, [x9, #2*EV_SIZE+EV_U]
    fadd s0, s0, s2                 ; the middle of the quad
    fadd s1, s1, s3
    fmov s2, #0.5
    fmul s0, s0, s2
    fmul s1, s1, s2
    fmul s0, s0, s4
    fmul s1, s1, s4
    fcvtms w14, s0
    fcvtms w15, s1
    sub w14, w14, w11
    sub w15, w15, w12
    MOV32 w16, 0x4000ffff
    and w13, w13, w16
    orr w14, w14, w15
    lsr w14, w14, #6
    cmp w13, w10
    ccmp w14, #0, #0, eq
    cinc w1, w1, eq
2:  add x9, x9, #128
    sub w0, w0, #1
    b 1b
3:  mov w0, w1
    ret
; lowest(w0 quads from the start of verts) -> w0 the last row they reach below the top of the last upload's place
lowest:
    ADR x9, ups
    ldr w12, [x9, #12]
    ADR x9, verts
    lsl w0, w0, #2
    movi d2, #0
1:  ldr s1, [x9, #EV_V]
    fmax s2, s2, s1
    add x9, x9, #EV_SIZE
    subs w0, w0, #1
    b.ne 1b
    mov w10, #2048
    scvtf s1, w10
    fmul s2, s2, s1
    fcvtas w0, s2
    sub w0, w0, w12
    ret
; same(w0 quads) -> w0 1 when the positions in verts and other are the same
same:
    ADR x9, verts
    ADR x10, other
    lsl w0, w0, #2
    mov w1, #1
1:  ldp x11, x12, [x9], #EV_SIZE
    ldp x13, x14, [x10], #EV_SIZE
    eor x11, x11, x13
    eor w12, w12, w14
    orr x11, x11, x12
    cmp x11, #0
    csel w1, w1, wzr, eq
    subs w0, w0, #1
    b.ne 1b
    mov w0, w1
    ret
keep:                               ; verts -> other
    ADR x0, other
    ADR x1, verts
    MOV32 x2, CAP*128
    b _memcpy
; give(w0 skin id, w1 slim, w2 cape id)
give:
    ADR x9, want
    ADR x10, pix
    cmp w0, #0
    csel x11, x10, xzr, ne
    str x11, [x9, #SO_SKIN]
    str w0, [x9, #SO_SKINID]
    str w1, [x9, #SO_SLIM]
    cmp w2, #0
    csel x11, x10, xzr, ne
    str x11, [x9, #SO_CAPE]
    str w2, [x9, #SO_CAPEID]
    ret
.macro EQ name, reg, val
    cmp \reg, \val
    cset w0, eq
    CHECK "\name", x20
.endm

FN _main
    ENTER 64
    mov x20, #0
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 98f
    bl _assets_open
    cbnz w0, 98f
    bl _model_init
    cbnz w0, 98f
    bl _entm_init
    cbz w0, 0f
98:
    CSTR x0, "SKIP: no pack"
    bl _puts
    b 99f
0:  ADR x9, pix
    mov w10, #4096
    mov w11, #77
1:  mov w12, #1013
    mul w11, w11, w12
    add w11, w11, #12
    str w11, [x9], #4
    subs w10, w10, #1
    b.ne 1b
    ADR x9, frame
    fmov d0, #4.0
    str d0, [x9, #FP_CAMZ]
    ADR x19, ent
    CSTR x0, "minecraft:player"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    MOV32 w9, 0x3FE66666            ; 1.8
    fmov s0, w9
    str s0, [x19, #EN_HEIGHT]
    ; uuid 0,0: slim/alex; 0,9: wide/alex (hash 9)
    bl draw                         ; without functions
    mov w21, w0
    EQ "a player has 72 quads", w21, #72
    bl keep                         ; slim
    mov x9, #9
    str x9, [x19, #EN_UUID+8]
    bl draw
    mov w0, #72
    bl same
    EQ "wide is not slim", w0, #0

    ADR x0, skin_fn
    mov x1, #0
    mov x2, #0
    CKCALL _entm_set_skins
    mov w0, #0
    mov w1, #0
    mov w2, #0
    bl give
    bl draw
    ADR x9, ups
    ldr w9, [x9]
    EQ "nothing there: the default again, no upload", w9, #0
    mov w0, #101
    mov w1, #1
    mov w2, #0
    bl give
    bl draw
    mov w21, w0
    EQ "quads with a skin", w21, #72
    ADR x9, ups
    ldr w10, [x9]
    EQ "one upload", w10, #1
    ldr w10, [x9, #24]
    ADR x9, ups
    ldr w10, [x9, #24]
    EQ "its pixels", w10, #1
    mov w0, #72
    bl inside
    EQ "every quad in the skin's place", w0, #72
    mov w0, #72
    bl same
    EQ "a slim skin on a wide player", w0, #1
    ADR x9, own
    ldr w10, [x9]
    EQ "somebody else", w10, #0
    ADR x9, ups
    ldp w22, w23, [x9, #8]          ; its place
    bl draw
    ADR x9, ups
    ldr w10, [x9]
    EQ "uploaded once", w10, #0

    ; the arm in the first person
    ADR x0, hs
    mov x1, #0
    mov x2, #9
    CKCALL _hand_init
    ADR x9, hs
    fmov s0, #1.0
    str s0, [x9, #28]
    mov w0, #102
    mov w1, #0
    mov w2, #0
    bl give
    ADR x0, eo
    bl _entm_frame
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, hs
    ADR x4, emc
    ADR x5, pl
    ADR x6, vt
    fmov s0, #0.5
    CKCALL _entm_build_hand
    mov w21, w0
    EQ "arm and sleeve", w21, #12
    bl uploads
    mov w0, w21
    bl inside
    EQ "in the own skin", w0, #12
    ADR x9, own
    ldr w10, [x9]
    EQ "it is one's own", w10, #1

    ; places: 128, eight new ones a frame, none taken away within four frames
    mov w24, #0
    mov w25, #200
2:  mov w0, w25
    mov w1, #0
    mov w2, #0
    bl give
    bl draw
    ADR x9, ups
    ldr w9, [x9]
    add w24, w24, w9
    add w25, w25, #1
    cmp w25, #400
    b.lo 2b
    EQ "every one got a place", w24, #200
    ADR x0, eo
    bl _entm_frame
    mov w24, #0
3:  mov w0, w25
    mov w1, #0
    mov w2, #0
    bl give
    bl build
    add w25, w25, #1
    cmp w25, #420
    b.lo 3b
    bl uploads
    ADR x9, ups
    ldr w9, [x9]
    EQ "eight in one frame", w9, #8
    ADR x0, eo                      ; 200 people at once: the first 128 keep theirs
    mov w26, #40
4:  ADR x0, eo
    bl _entm_frame
    mov w25, #1000
5:  mov w0, w25
    mov w1, #0
    mov w2, #0
    bl give
    bl build
    add w25, w25, #1
    cmp w25, #1200
    b.lo 5b
    bl uploads
    subs w26, w26, #1
    b.ne 4b
    ADR x9, ups
    ldr w9, [x9]
    EQ "a crowd: no place changes hands", w9, #0

    ; capes
    mov w26, #6
6:  ADR x0, eo                      ; everything rests
    bl _entm_frame
    subs w26, w26, #1
    b.ne 6b
    mov w0, #0
    mov w1, #0
    mov w2, #500
    bl give
    bl draw
    mov w21, w0
    sub w22, w21, #72               ; of its six quads those that look at the camera
    sub w9, w22, #1
    cmp w9, #3
    cset w0, lo
    CHECK "a cape, only its fronts", x20
    ADR x9, ups
    ldp q0, q1, [x9]
    stp q0, q1, [sp, #16]           ; its place, for later
    ADR x0, verts
    ADR x1, verts+72*128
    mov x2, #6*128
    bl _memcpy
    mov w0, w22
    bl inside
    EQ "in the cape's place", w0, w22
    mov w0, w22
    bl lowest
    EQ "a cape uses 17 rows of its picture", w0, #17
    mov w9, #1
    str w9, [x19, #EN_DATA0]
    bl draw
    EQ "cape hidden", w0, #72
    str wzr, [x19, #EN_DATA0]
    CSTR x0, "minecraft:elytra"
    bl chest
    bl draw
    EQ "wings in place of the cape", w0, #84
    ADR x9, ups
    ldp q0, q1, [sp, #16]
    stp q0, q1, [x9]
    ADR x0, verts
    ADR x1, verts+72*128
    mov x2, #12*128
    bl _memcpy
    mov w0, #12
    bl inside
    EQ "in the colours of the cape", w0, #12
    mov w0, #12
    bl lowest
    EQ "22 rows of it", w0, #22
    CSTR x0, "minecraft:iron_chestplate"
    bl chest
    bl draw
    mov w23, w0
    bl keep
    mov w0, #0
    mov w1, #0
    mov w2, #0
    bl give
    bl draw
    sub w24, w0, #72                ; the armour alone
    sub w9, w23, w24
    ADR x1, other                   ; its quads come last in both
    add x1, x1, x9, lsl #7
    ADR x0, other
    lsl w2, w24, #7
    bl _memmove
    ADR x0, verts
    ADR x1, verts+72*128
    lsl w2, w24, #7
    bl _memmove
    mov w0, w24
    bl same
    EQ "a cape does not move the armour", w0, #1
    mov w0, #0
    mov w1, #0
    mov w2, #500
    bl give
    CSTR x0, "minecraft:stick"
    bl chest
    bl draw
    EQ "a stick is no armour", w0, w21
    cmp w23, w21
    cset w0, hi
    CHECK "chestplate and cape", x20
    str xzr, [x19, #EN_EQUIP+4*SK_SIZE]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_INVISIBLE
    str w9, [x19, #EN_FLAGS]
    bl draw
    EQ "invisible: none", w0, #0
    str wzr, [x19, #EN_FLAGS]

    ADR x24, cape_rows
    mov w26, #7                     ; entity ids
7:  str w26, [x19, #EN_ID]
    add w26, w26, #1
    stp xzr, xzr, [x19, #EN_POS]
    str xzr, [x19, #EN_POS+16]
    stp xzr, xzr, [x19, #EN_PREV]
    str xzr, [x19, #EN_PREV+16]
    str wzr, [x19, #EN_AGE]
    ldp s0, s1, [x24, #16]
    str s0, [x19, #EN_BODYYAW]
    str s0, [x19, #EN_PBODYYAW]
    str s0, [x19, #EN_HEADYAW]
    str s0, [x19, #EN_PHEADYAW]
    ADR x9, part
    str s1, [x9]
    bl draw
    ldr w25, [x24, #12]
8:  ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    str w9, [x19, #EN_AGE]
.irp i, 0, 8, 16
    ldr d0, [x19, #EN_POS+\i]
    str d0, [x19, #EN_PREV+\i]
    ldr s1, [x24, #\i/2]
    fcvt d1, s1
    fadd d0, d0, d1
    str d0, [x19, #EN_POS+\i]
.endr
    bl draw
    subs w25, w25, #1
    b.ne 8b
    bl draw                         ; a second frame in the same tick changes nothing
    CSTR x0, "body"
    ADR x1, mats
    CKCALL _entm_part
    CSTR x0, "cape"
    ADR x1, mats+64
    CKCALL _entm_part
    EQ "the cape was drawn last", w0, #1
    ADR x9, mats
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    add x10, x9, #64
    add x11, x24, #24
    mov w12, #3
    mov w0, #1
9:  ldp s4, s5, [x11], #8
    ldr s6, [x11], #4
    fmul v7.4s, v0.4s, v4.s[0]
    fmla v7.4s, v1.4s, v5.s[0]
    fmla v7.4s, v2.4s, v6.s[0]
    ldr q3, [x10], #16
    fabd v3.4s, v3.4s, v7.4s
    fmaxv s3, v3.4s
    MOV32 w13, 0x3951B717           ; 0.0002: 16 units of a sixteenth
    fmov s4, w13
    fcmp s3, s4
    csel w0, w0, wzr, ls
    subs w12, w12, #1
    b.ne 9b
    CHECK "the cape's turn", x26
    add x24, x24, #CR_SIZE
    ADR x9, cape_rows_end
    cmp x24, x9
    b.lo 7b
99: CSTR x0, "entskin"
    bl _t_done
    LEAVE
chest:                              ; (x0 item name)
    stp x29, x30, [sp, #-16]!
    bl _item_find
    mov w9, #1
    str w0, [x19, #EN_EQUIP+4*SK_SIZE+SK_ITEM]
    str w9, [x19, #EN_EQUIP+4*SK_SIZE+SK_COUNT]
    ldp x29, x30, [sp], #16
    ret
