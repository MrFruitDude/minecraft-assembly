; entmodel.s: which pose a piglin, a vindicator and a pillager take from hostile.s's words: dancing, admiring, cheering
; (piglin/arm_pose.rs, illager.rs arm_pose). The poses themselves are checked by test/t_entmodel.s. Main thread.
;   MCASM_MINECRAFT_DIR=... TN=entdance tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 1024
.set BYTES, 640*4*EV_SIZE
.set BITS, EN_DATA0+8
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,verts,CAP*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.zerofill __DATA,__bss,ids,16,4
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    mov w0, #0xF0
    ret
.p2align 2
; pose(w0 bits, w1 item in the main hand, w2 in the off hand, w3 flags) -> x0 a sum over all corners. The items' own
; quads would hide what the arms do, so the sum is only over the body's: as many as without items, which come last
pose:
    ENTER
    ADR x19, ent
    str w0, [x19, #BITS]
    str w3, [x19, #EN_FLAGS]
    cmp w1, #0
    cset w9, ne
    add x10, x19, #EN_EQUIP
    stp w1, w9, [x10]
    cmp w2, #0
    cset w9, ne
    stp w2, w9, [x10, #SK_SIZE]
    ldr w9, [x19, #EN_ID]           ; somebody else, so that nothing is eased
    add w9, w9, #1
    str w9, [x19, #EN_ID]
    ADR x0, eo
    bl _entm_frame
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    ADR x4, emc
    movi d0, #0
    CKCALL _entm_build
    ADR x9, ids
    ldr w10, [x9, #12]
    cbnz w10, 1f
    str w0, [x9, #12]               ; the first is without items
    mov w10, w0
1:  ADR x9, verts
    lsl w10, w10, #2
    MOV64 x11, 0x100000001b3
    mov x0, #0
2:  ldr x12, [x9]
    eor x0, x0, x12
    mul x0, x0, x11
    ldr w12, [x9, #8]
    eor x0, x0, x12
    mul x0, x0, x11
    add x9, x9, #EV_SIZE
    subs w10, w10, #1
    b.ne 2b
    LEAVE
.macro KINDOF n
    CSTR x0, "minecraft:\n"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    ADR x9, ids
    str wzr, [x9, #12]
.endm
.macro POSE bits, main, off, flags, to
    mov w0, #\bits
    mov w1, \main
    mov w2, \off
    mov w3, #\flags
    bl pose
    mov \to, x0
.endm
.macro SAME name, a, b
    cmp \a, \b
    cset w0, eq
    CHECK "\name", x26
.endm
.macro OTHER name, a, b
    cmp \a, \b
    cset w0, ne
    CHECK "\name", x26
.endm
.macro ID to, n
    CSTR x0, "minecraft:\n"
    bl _item_find
    mov \to, w0
.endm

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
0:  ADR x19, ent
    ADR x9, frame
    fmov d0, #4.0
    str d0, [x9, #FP_CAMZ]
    fmov s0, #2.0
    str s0, [x19, #EN_HEIGHT]
    mov w9, #40
    str w9, [x19, #EN_AGE]
    ID w20, gold_ingot
    ID w21, golden_sword
    ID w22, stick
    KINDOF piglin
    POSE 0, wzr, wzr, 0, x23
    POSE 0x1000000, wzr, wzr, 0, x24
    OTHER "a piglin dances", x24, x23
    POSE 0, wzr, w20, 0, x25
    OTHER "it admires gold in its off hand", x25, x23
    OTHER "admiring is not dancing", x25, x24
    POSE 0x1000000, wzr, w20, 0, x27
    SAME "dancing comes first", x27, x24
    POSE 0, wzr, w22, 0, x27
    SAME "a stick is nothing to admire", x27, x23
    POSE 0, w20, wzr, 0, x27
    SAME "nor is gold in the main hand", x27, x23
    POSE 0, w21, wzr, EF2_AGGRESSIVE, x24
    OTHER "angry with a sword", x24, x23
    POSE 0, w21, w20, EF2_AGGRESSIVE, x27
    SAME "it admires before it is angry", x27, x25
    KINDOF vindicator
    POSE 0, wzr, wzr, 0, x23
    POSE 0x2000000, wzr, wzr, 0, x24
    OTHER "a vindicator cheers", x24, x23
    POSE 0, wzr, wzr, EF2_AGGRESSIVE, x25
    POSE 0x2000000, wzr, wzr, EF2_AGGRESSIVE, x27
    SAME "not while it is angry", x27, x25
    KINDOF pillager
    POSE 0, wzr, wzr, 0, x23
    POSE 0x2000000, wzr, wzr, 0, x24
    SAME "a pillager never does", x24, x23
99: mov x0, x26
    LEAVE
