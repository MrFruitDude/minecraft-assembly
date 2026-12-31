; entmodel.s: what a server may say and the own world never does: a lit TNT that looks like another block (PrimedTnt
; block_state), a minecart's block told to be shown 0 high (AbstractMinecart display_offset), and a happy ghast's ropes
; (render.rs S::HappyGhast, RopesLayer), which the own world takes from the table of leads. sh build/t_entmodel/rest.sh
.include "test.inc"
.include "parity.inc"
.set CAP, 4096
.macro FKS r, v
    MOV32 w17, \v
    fmov \r, w17
.endm
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,va,CAP*128,4
.zerofill __DATA,__bss,vb,CAP*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,held,EN_SIZE,4
.zerofill __DATA,__bss,own,EN_SIZE,4
.zerofill __DATA,__bss,box,48,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    mov w0, #0xF0
    ret
FN _ent_in_box                      ; (LVL*, box, out, cap): "held" when there is a level
    ADR x9, box
    ldp q0, q1, [x1]
    stp q0, q1, [x9]
    ldr q0, [x1, #32]
    str q0, [x9, #32]
    ADR x9, held
    str x9, [x2]
    mov w0, #1
    ret
FN _view_body                       ; the own player's, when there is one
    ADR x9, own
    ldr w10, [x9, #EN_ID]
    cmp w10, #0
    csel x0, x9, xzr, ne
    ret
FN _ent_by_id                       ; only the one that is held
    ADR x9, held
    ldr w10, [x9, #EN_ID]
    cmp w0, w10
    csel x0, x9, xzr, eq
    ret
.p2align 2
draw:                               ; (x0 corners) -> w0 quads
    ENTER
    mov x21, x0
    ADR x0, eo
    bl _entm_frame
    ADR x0, frame
    mov x1, x21
    mov w2, #CAP
    ADR x3, ent
    ADR x4, emc
    movi d0, #0
    CKCALL _entm_build
    LEAVE
; same(w0 corners) -> w0 1 when va and vb hold the same: places, pictures, colours
same:
    ADR x9, va
    ADR x10, vb
    lsl w0, w0, #5                  ; words
1:  ldr w11, [x9], #4
    ldr w12, [x10], #4
    cmp w11, w12
    b.ne 2f
    subs w0, w0, #1
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
KINDOF_:                            ; (x0 name, x19 EN*, w1 id)
    ENTER
    mov w20, w1
    mov x21, x0
    mov x0, x19
    mov w1, #EN_SIZE
    bl _bzero
    str w20, [x19, #EN_ID]
    mov w9, #77
    add w9, w9, w20
    str x9, [x19, #EN_UUID]
    mov x0, x21
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    fmov s0, #1.0
    str s0, [x19, #EN_HEIGHT]
    str s0, [x19, #EN_WIDTH]
    LEAVE
.macro KINDOF n, id
    CSTR x0, "minecraft:\n"
    mov w1, #\id
    bl KINDOF_
.endm
.macro DRAW to, n
    ADR x0, \to
    bl draw
    mov \n, w0
.endm
.macro YES name, cond
    cset w0, \cond
    CHECK "\name", x26
.endm

; moved -> w0 1 when all corners of vb are 0.15 from those of va, all the same way. The turned x axis is up
moved:
    ENTER
    ADR x9, va
    ADR x10, vb
    lsl w11, w21, #2
    mov w0, #1
    FKS s6, 0x3E19999A   ; 0.15
    FKS s7, 0x38D1B717   ; 0.0001
1:  ldp s0, s1, [x9]
    ldp s3, s4, [x10]
    ldr s2, [x9, #8]
    ldr s5, [x10, #8]
    fsub s0, s3, s0
    fsub s1, s4, s1
    fsub s2, s5, s2
    fsub s1, s1, s6
    fabs s0, s0
    fabs s1, s1
    fabs s2, s2
    fmax s0, s0, s1
    fmax s0, s0, s2
    fcmp s0, s7
    csel w0, w0, wzr, ls
    add x9, x9, #EV_SIZE
    add x10, x10, #EV_SIZE
    subs w11, w11, #1
    b.ne 1b
    LEAVE
.section __TEXT,__const
.p2align 4
Lcatat: .double 10.5, 64.6, -3.5, 0
Lcatbox: .double 8, 62, -6, 13, 67, -1
.macro OWNAT x, y, z, near
    .double \x, \y, \z
    .long \near, 0
.endm
Lowns:  ; a sleeper is 0.2 wide and high
    OWNAT 10.5, 64.5, -3.5, 1
    OWNAT 7.95, 64.5, -3.5, 1
    OWNAT 7.85, 64.5, -3.5, 0
    OWNAT 13.05, 64.5, -3.5, 1
    OWNAT 13.15, 64.5, -3.5, 0
    OWNAT 10.5, 61.85, -3.5, 1
    OWNAT 10.5, 61.75, -3.5, 0
    OWNAT 10.5, 67.05, -3.5, 0
    OWNAT 10.5, 64.5, -6.05, 1
    OWNAT 10.5, 64.5, -6.15, 0
    OWNAT 10.5, 64.5, -0.95, 1
    OWNAT 10.5, 64.5, -0.85, 0
.text
.p2align 2

FN _main
    ENTER
    mov x26, #0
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
98: CSTR x0, "SKIP: no pack"
    bl _puts
    b 99f
0:  ADR x0, _model_item
    ADR x1, _model_quads
    ADR x2, _model_tint_rgb
    bl _entm_set_models
    ADR x19, ent
    ADR x9, frame
    fmov d0, #4.0
    str d0, [x9, #FP_CAMZ]
    ; ---- TNT
    KINDOF tnt, 7
    mov w9, #64
    str w9, [x19, #EN_DATA0]
    DRAW va, w21
    cmp w21, #6
    YES "TNT is a cube", eq
    CSTR x0, "minecraft:tnt"
    bl _st_find
    str w0, [x19, #EN_DATA0+8]
    DRAW vb, w22
    lsl w0, w21, #2
    bl same
    CHECK "told to look like TNT it does", x26
    CSTR x0, "minecraft:stone"
    bl _st_find
    str w0, [x19, #EN_DATA0+8]
    DRAW vb, w22
    cmp w22, #6
    YES "stone is a cube", eq
    ADR x9, va
    ADR x10, vb
    ldr w11, [x9, #EV_LAYER]
    ldr w12, [x10, #EV_LAYER]
    cmp w11, w12
    YES "with another picture", ne
    ; ---- a cart's block
    KINDOF minecart, 8
    DRAW va, w20
    CSTR x0, "minecraft:stone"
    bl _st_find
    str w0, [x19, #EN_DATA0+8]
    mov w9, #8
    str w9, [x19, #EN_DATA0+12]
    DRAW va, w21
    sub w9, w21, w20
    cmp w9, #6
    YES "a cart with a stone", eq
    mov w9, #0x80000000
    str w9, [x19, #EN_DATA0+12]
    DRAW vb, w22
    cmp w22, w21
    YES "still with it", eq
    mov w9, #0                      ; every corner is where it was, or 8/16 * 0.75 lower: 24 are
    mov w10, #0
    lsl w11, w21, #2
    ADR x12, va
    ADR x13, vb
    FKS s3, 0x3EC00000   ; 0.375
    FKS s4, 0x38D1B717   ; 0.0001
1:  ldr s0, [x12, #4]
    ldr s1, [x13, #4]
    fsub s0, s0, s1
    fabs s2, s0
    fcmp s2, s4
    cinc w9, w9, ls
    fsub s0, s0, s3
    fabs s0, s0
    fcmp s0, s4
    cinc w10, w10, ls
    add x12, x12, #EV_SIZE
    add x13, x13, #EV_SIZE
    subs w11, w11, #1
    b.ne 1b
    cmp w10, #24
    YES "the stone is 0.375 lower", eq
    cmp w9, w20, lsl #2
    YES "the cart is where it was", eq
    str wzr, [x19, #EN_DATA0+12]
    DRAW va, w22
    ADR x9, va                      ; not told: as high as the block says, 6 for any but the carts' own
    ADR x10, vb
    lsl w11, w22, #2
    movi d5, #0
6:  ldr s0, [x9, #4]
    ldr s1, [x10, #4]
    fsub s0, s0, s1
    fmax s5, s5, s0                 ; the block's corners are all this much higher
    add x9, x9, #EV_SIZE
    add x10, x10, #EV_SIZE
    subs w11, w11, #1
    b.ne 6b
    FKS s3, 0x3E900000   ; 0.28125
    fsub s0, s5, s3
    fabs s0, s0
    fcmp s0, s4
    YES "not told is not 0", ls
    ; ---- the ropes
    mov w28, #0                     ; grown, then a baby
2:  KINDOF happy_ghast, 9
    cmp w28, #0
    mov w9, #EF2_BABY
    csel w9, w9, wzr, ne
    str w9, [x19, #EN_FLAGS]
    DRAW va, w20
    mov w9, #1<<13
    str w9, [x19, #EN_DATA0+36]
    DRAW va, w21
    cmp w21, w20
    YES "no ropes without a harness", eq
    CSTR x0, "minecraft:red_harness"
    bl _item_find
    mov w9, #1
    str w0, [x19, #EN_EQUIP+4*SK_SIZE+SK_ITEM]
    str w9, [x19, #EN_EQUIP+4*SK_SIZE+SK_COUNT]
    str wzr, [x19, #EN_DATA0+36]
    DRAW va, w21
    cmp w28, #0
    b.ne 3f
    cmp w21, w20
    YES "a harness", gt
    b 4f
3:  cmp w21, w20
    YES "a baby shows no harness", eq
4:  mov w9, #1<<13
    str w9, [x19, #EN_DATA0+36]
    DRAW vb, w22
    sub w9, w22, w21
    cmp w9, w20                     ; the ropes are the body once more, a little larger
    YES "the ropes over it", eq
    str wzr, [x19, #EN_DATA0+36]
    DRAW va, w23
    ADR x19, held
    KINDOF horse, 12
    mov x0, x19
    mov w1, #9
    CKCALL _entm_leash
    ADR x19, ent
    DRAW va, w23
    cmp w23, w22
    YES "one it holds by four leads", eq
    lsl w0, w22, #2
    bl same
    CHECK "the same ropes", x26
    ADR x0, held
    mov w1, #10
    CKCALL _entm_leash
    DRAW va, w23
    cmp w23, w21
    YES "somebody else holds it", eq
    ADR x0, held
    mov w1, #0
    CKCALL _entm_leash
    ADR x19, held
    KINDOF cow, 12
    mov x0, x19
    mov w1, #9
    CKCALL _entm_leash
    ADR x19, ent
    DRAW va, w23
    cmp w23, w21
    YES "a cow hangs on one lead", eq
    ADR x0, held
    mov w1, #0
    CKCALL _entm_leash
    add w26, w26, #1
    add w28, w28, #1
    cmp w28, #2
    b.lo 2b
    ; ---- a cat on a sleeper: at 10.5, 64.6, -3.5 it looks from 8, 62, -6 to 13, 67, -1
    mov w26, #0
    ADR x19, held
    KINDOF player, 12
    ADR x19, ent
    KINDOF cat, 9
    ADR x9, Lcatat
    ldp q0, q1, [x9]
    str q0, [x19, #EN_POS]
    str d1, [x19, #EN_POS+16]
    str q0, [x19, #EN_PREV]
    str d1, [x19, #EN_PREV+16]
    str x9, [x19, #EN_LEVEL]
    ADR x9, eo
    ldr q0, [x19, #EN_POS]
    str q0, [x9]
    str d1, [x9, #16]
    fmov s0, #1.0
    str s0, [x19, #EN_EXTRA+48]     ; lies, now and before
    str s0, [x19, #EN_EXTRA+52]
    DRAW va, w21
    cmp w21, #0
    YES "a lying cat", gt
    ADR x9, held
    mov w10, #1<<20
    str w10, [x9, #EN_DATA0+36]
    DRAW vb, w22
    ADR x9, box
    ADR x10, Lcatbox
    mov w11, #6
    mov w12, #0
5:  ldr d0, [x9], #8
    ldr d1, [x10], #8
    fcmp d0, d1
    cinc w12, w12, ne
    subs w11, w11, #1
    b.ne 5b
    cmp w12, #0
    YES "it looks two blocks around", eq
    bl moved
    CHECK "it lies 0.15 higher on a sleeper", x26
    fmov s0, #0.5                   ; it gets up
    str s0, [x19, #EN_EXTRA+48]
    DRAW vb, w22
    ADR x9, held
    str wzr, [x9, #EN_DATA0+36]
    DRAW va, w21
    lsl w0, w21, #2
    bl same
    CHECK "not when it gets up", x26
    fmov s0, #1.0
    str s0, [x19, #EN_EXTRA+48]
    DRAW va, w21
    ADR x20, own                    ; ---- and the own player, each side in turn
    mov w9, #1
    str w9, [x20, #EN_ID]
    ADR x24, Lowns
    mov w26, #0
6:  ldp q0, q1, [x24]
    str q0, [x20, #EN_POS]
    str d1, [x20, #EN_POS+16]
    mov w9, #2<<20
    str w9, [x20, #EN_DATA0+36]
    DRAW vb, w22
    ldr w9, [x24, #24]
    cbz w9, 7f
    bl moved
    CHECK "the own player sleeps below it", x26
    str wzr, [x20, #EN_DATA0+36]
    DRAW vb, w22
7:  lsl w0, w21, #2
    bl same
    CHECK "too far away, or awake", x26
    add x24, x24, #32
    add w26, w26, #1
    cmp w26, #12
    b.lo 6b
    ADR x20, own
    str wzr, [x20, #EN_ID]
    str xzr, [x19, #EN_LEVEL]
99: CSTR x0, "entrest"
    bl _t_done
    LEAVE
