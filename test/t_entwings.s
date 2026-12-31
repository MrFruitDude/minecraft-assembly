; entmodel.s: elytra wings on players, mobs and stands, and players who glide. sh build/t_entmodel/wings.sh:
;   python3 -I test/wings_ref.py > build/t_entwings/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entwings tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 2048
.set WB_F, 1            ; bits of a row: glides, crouches, small
.set ED_BITS, EN_DATA0+36
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,verts,CAP*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.zerofill __DATA,__bss,mats,256,4
.zerofill __DATA,__bss,part,4,2
.section __TEXT,__const
.p2align 3
.include "build/t_entwings/rows.inc"
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    mov w0, #0xF0
    ret
.p2align 2
draw:                               ; -> w0 quads
    stp x29, x30, [sp, #-16]!
    ADR x0, eo
    bl _entm_frame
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
; chest(x0 item name or 0)
chest:
    stp x29, x30, [sp, #-16]!
    mov w9, #0
    cbz x0, 1f
    bl _item_find
    mov w9, w0
1:  cmp w9, #0
    cset w10, ne
    ADR x11, ent+EN_EQUIP+4*SK_SIZE
    str w9, [x11, #SK_ITEM]
    str w10, [x11, #SK_COUNT]
    ldp x29, x30, [sp], #16
    ret
; play(x24 row, w26 id): seen standing, then its ticks, then the last draw -> w0 quads
play:
    ENTER
    ADR x19, ent
    mov x0, x24
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    str w26, [x19, #EN_ID]
    str wzr, [x19, #EN_AGE]
    ldp s0, s1, [x24, #40]
    str s0, [x19, #EN_BODYYAW]
    str s0, [x19, #EN_PBODYYAW]
    str s1, [x19, #EN_HEADYAW]
    str s1, [x19, #EN_PHEADYAW]
    ldp s0, s1, [x24, #48]
    str s0, [x19, #EN_PITCH]
    str s0, [x19, #EN_PPITCH]
    ADR x9, part
    str s1, [x9]
    fmov s0, #3.0
    fmov s1, #1.0
    str s0, [x19, #EN_LIMB]
    str s1, [x19, #EN_LIMBSPD]
    str s1, [x19, #EN_LIMBPSPD]
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    str wzr, [x19, #ED_BITS]
    ldr w9, [x24, #32]
    lsl w10, w9, #5                 ; EF2_BABY
    and w10, w10, #EF2_BABY
    str w10, [x19, #EN_FLAGS]
    bl draw
    ldr w9, [x24, #32]
    lsl w10, w9, #15
    and w10, w10, #1<<15
    str w10, [x19, #ED_BITS]
    lsl w10, w9, #10
    and w10, w10, #EF2_SNEAK
    ldr w11, [x19, #EN_FLAGS]
    orr w10, w10, w11
    str w10, [x19, #EN_FLAGS]
    ldp d0, d1, [x24, #56]
    ldr d2, [x24, #72]
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    ldr w25, [x24, #36]
1:  ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    str w9, [x19, #EN_AGE]
    bl draw
    subs w25, w25, #1
    b.ne 1b
    bl draw                         ; a second frame in the same tick changes nothing
    LEAVE
; near(x0 matrix, x1 wanted) -> w0 1, s8 the largest difference so far
near:
    ldp q0, q1, [x0]
    ldp q2, q3, [x0, #32]
    ldp q4, q5, [x1]
    ldp q6, q7, [x1, #32]
    fabd v0.4s, v0.4s, v4.4s
    fabd v1.4s, v1.4s, v5.4s
    fabd v2.4s, v2.4s, v6.4s
    fabd v3.4s, v3.4s, v7.4s
    fmax v0.4s, v0.4s, v1.4s
    fmax v2.4s, v2.4s, v3.4s
    fmax v0.4s, v0.4s, v2.4s
    mov v0.s[3], wzr
    fmaxv s0, v0.4s
    fmax s8, s8, s0
    MOV32 w9, 0x3951B717            ; 2e-4: the game's table of sines
    fmov s1, w9
    fcmp s0, s1
    cset w0, ls
    ret
.macro EQ name, reg, val
    cmp \reg, \val
    cset w0, eq
    CHECK "\name", x20
.endm
.macro PART name, i
    CSTR x0, "\name"
    ADR x1, mats
    CKCALL _entm_part
    ADR x0, mats
    add x1, x24, #80+64*\i
    bl near
    CHECK "\name", x26
.endm

FN _main
    ENTER 64
    mov x20, #0
    movi d8, #0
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
0:  ADR x9, frame
    fmov d0, #4.0
    str d0, [x9, #FP_CAMZ]
    ADR x19, ent
    MOV32 w9, 0x3FE66666            ; 1.8
    str w9, [x19, #EN_HEIGHT]
    ADR x24, wing_rows
    mov w26, #0
1:  mov x0, #0
    bl chest
    bl play
    mov w21, w0
    cmp w26, #10                    ; the first ten rows are players
    b.hs 2f
    PART "head", 2
    PART "right_leg", 3
2:
    add w26, w26, #100              ; somebody else, whose wings start anew
    CSTR x0, "minecraft:elytra"
    bl chest
    bl play
    sub w26, w26, #100
    sub w21, w0, w21
    cmp w21, #12
    cset w0, eq
    CHECK "two wings of six sides", x26
    PART "left_wing", 0
    PART "right_wing", 1
    add w26, w26, #1
    add x24, x24, #WR_SIZE
    ADR x9, wing_rows_end
    cmp x24, x9
    b.lo 1b

    ADR x24, wing_rows
    mov w26, #300
    bl play
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_INVISIBLE
    str w9, [x19, #EN_FLAGS]
    bl draw
    EQ "the wings of somebody invisible show", w0, #12
    str wzr, [x19, #EN_FLAGS]
    str wzr, [x19, #EN_EQUIP+4*SK_SIZE+SK_COUNT]
    bl draw
    EQ "an empty stack is none", w0, #72
.irp who, giant, frostbite, villager
    CSTR x0, "minecraft:\who"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    mov x0, #0
    bl chest
    bl draw
    mov w21, w0
    CSTR x0, "minecraft:elytra"
    bl chest
    bl draw
    EQ "no wings on a \who", w0, w21
.endr
    fcvt d0, s8
    str d0, [sp]
    CSTR x0, "largest difference of a matrix: %g"
    bl _printf
    CSTR x0, ""
    bl _puts
99: CSTR x0, "entwings"
    bl _t_done
    LEAVE
