; The hand during a Riptide spin (entmodel.s Litem_spin; first_person.rs ItemPose::SpinAttack) and its question to
; itemuse.s. _iu_state is this file's own, so that the test says what goes on.
;   TN=iuhand tools/t.sh entmodel assets font jmath rng pack model item nbt json
; Expected: base * T(-+0.4, 0.8, 0.3) * Ry(+-65) * Rz(-+85), the product worked out in Python. The base is what the
; same hand shows for a raised shield (ItemPose::Using). Needs the game's jar and the pack.
.include "test.inc"
.include "parity.inc"
.set CAP, 4096
.set HS_VIS, 80                      ; HS of docs/PARITY-entmodel.md
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,hs,256,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,mbase,64,4
.zerofill __DATA,__bss,mgot,64,4
.zerofill __DATA,__bss,kind,4,2
.section __TEXT,__const
.p2align 4
turn:                                ; columns; right, left
    .float 0.0368336, -0.9961947, -0.0789899, 0, 0.4210101, 0.0871557, -0.9028590, 0, 0.9063078, 0, 0.4226183, 0, -0.4, 0.8, 0.3, 1
    .float 0.0368336, 0.9961947, 0.0789899, 0, -0.4210101, 0.0871557, -0.9028590, 0, -0.9063078, 0, 0.4226183, 0, 0.4, 0.8, 0.3, 1
none: .float 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1
emc: .float 0, 0, 12, 7
.text
; the stand-in for itemuse.s
.globl _iu_state
.p2align 2
_iu_state:
    ADR x9, kind
    ldr w9, [x9]
    stp x9, xzr, [x0]
    ret
; draw(x0 item, w1 hand, x2 out): the matrix of that item, alone in that hand
draw:
    ENTER
    mov w19, w1
    mov x20, x2
    bl _item_find
    ADR x9, hs
    add x9, x9, #HS_VIS
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    stp xzr, xzr, [x9, #32]
    stp xzr, xzr, [x9, #48]
    add x9, x9, x19, lsl #5
    mov w10, #1
    stp w0, w10, [x9]
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, hs
    ADR x4, emc
    ADR x5, pl
    ADR x6, vt
    fmov s0, #0.5
    CKCALL _entm_build_hand
    mov w0, w19
    mov x1, x20
    CKCALL _entm_hand_at
    CHECK "it is drawn", x19
    LEAVE
; same(x0 float[16] A turn) -> w0 1 when mgot is mbase * that, within 1e-5
same:
    ADR x1, mbase
    ADR x2, mgot
    ldp q16, q17, [x1]
    ldp q18, q19, [x1, #32]
    MOV32 w9, 0x3727c5ac
    dup v7.4s, w9
    mov w10, #4
    mov w3, #1
1:  ldr q0, [x0], #16                ; a column
    fmul v1.4s, v16.4s, v0.s[0]
    fmla v1.4s, v17.4s, v0.s[1]
    fmla v1.4s, v18.4s, v0.s[2]
    fmla v1.4s, v19.4s, v0.s[3]
    ldr q2, [x2], #16
    fabd v1.4s, v1.4s, v2.4s
    fcmge v1.4s, v7.4s, v1.4s
    uminv s1, v1.4s
    fmov w11, s1
    cmp w11, #0
    csel w3, wzr, w3, eq
    subs w10, w10, #1
    b.ne 1b
    mov w0, w3
    ret
FN _main
    ENTER
    bl _jm_init
    bl _assets_open
    cbnz w0, 8f
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _model_init
    cbnz w0, 8f
    CKCALL _entm_init
    GOT x0, _model_item
    GOT x1, _model_quads
    GOT x2, _model_tint_rgb
    bl _entm_set_models
    mov w21, #0
1:  ADR x9, vt
    mov w10, #100
    str w10, [x9, #VT_USETICKS]
    str w21, [x9, #VT_USEHAND]
    CSTR x0, "minecraft:shield"
    mov w1, w21
    ADR x2, mbase
    bl draw
    ADR x9, vt
    str wzr, [x9, #VT_USETICKS]
    ADR x9, kind
    mov w10, #4
    str w10, [x9]
    CSTR x0, "minecraft:trident"
    mov w1, w21
    ADR x2, mgot
    bl draw
    ADR x0, turn
    add x0, x0, x21, lsl #6
    bl same
    CHECK "a spinning player holds it like a fork", x21
    CSTR x0, "minecraft:crossbow"    ; that is asked first
    mov w1, w21
    ADR x2, mgot
    bl draw
    ADR x0, none
    bl same
    CHECK "but not a crossbow", x21
    ADR x9, kind
    str wzr, [x9]
    CSTR x0, "minecraft:trident"
    mov w1, w21
    ADR x2, mgot
    bl draw
    ADR x0, none
    bl same
    CHECK "nor without a spin", x21
    add w21, w21, #1
    cmp w21, #2
    b.ne 1b
    CSTR x0, "iuhand"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP iuhand: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
