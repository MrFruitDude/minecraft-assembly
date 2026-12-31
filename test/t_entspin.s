; entmodel.s: a player whom Riptide spins, and the two boxes around the body. sh build/t_entmodel/spin.sh:
;   python3 -I test/spin_ref.py > build/t_entspin/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entspin tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 2048
.set ED_BITS, EN_DATA0+36
.set ED_SWIM, EN_DATA0+16
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,verts,CAP*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.zerofill __DATA,__bss,mats,64,4
.zerofill __DATA,__bss,part,4,2
.section __TEXT,__const
.p2align 3
.include "build/t_entspin/rows.inc"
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
.macro EQ name, reg, val
    cmp \reg, \val
    cset w0, eq
    CHECK "\name", x26
.endm
.macro BOX name, i
    CSTR x0, "\name"
    ADR x1, mats
    CKCALL _entm_part
    mov w21, w0
    ADR x0, mats
    add x1, x24, #80+64*\i
    bl near
    and w0, w0, w21
    CHECK "\name", x26
.endm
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
    MOV32 w9, 0x39D1B717            ; 4e-4: the game's table of sines, twice, at a scale of 1.5
    fmov s1, w9
    fcmp s0, s1
    cset w0, ls
    ret

FN _main
    ENTER 64
    mov x26, #0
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
98: CSTR x0, "SKIP: no pack"
    bl _puts
    b 99f
0:  ADR x9, frame
    fmov d0, #4.0
    str d0, [x9, #FP_CAMZ]
    ADR x19, ent
    MOV32 w9, 0x3FE66666            ; 1.8
    str w9, [x19, #EN_HEIGHT]
    CSTR x0, "minecraft:player"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    ADR x24, spin_rows
1:  add w9, w26, #1                 ; somebody else in every row
    str w9, [x19, #EN_ID]
    ldp s0, s1, [x24, #16]
    ADR x9, part
    str s0, [x9]
    str s1, [x19, #EN_BODYYAW]
    str s1, [x19, #EN_PBODYYAW]
    ldp s0, s1, [x24, #24]
    str s0, [x19, #EN_HEADYAW]
    str s0, [x19, #EN_PHEADYAW]
    str s1, [x19, #EN_PPITCH]
    ldp s0, s1, [x24, #32]
    str s0, [x19, #EN_PITCH]
    str s1, [x19, #ED_SWIM]
    ldp d0, d1, [x24, #48]
    ldr d2, [x24, #64]
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    ldp w20, w21, [x24]             ; bits, bed
    ldp w22, w23, [x24, #8]         ; dying, age
    str w22, [x19, #EN_DEATHTIME]
    lsl w9, w20, #9
    and w9, w9, #EF2_SNEAK
    str w9, [x19, #EN_FLAGS]
    lsl w25, w21, #20
    ubfx w9, w20, #1, #1
    orr w25, w25, w9, lsl #15
    str w25, [x19, #ED_BITS]
    sub w9, w23, #2                 ; two ticks before, for one who glides
    str w9, [x19, #EN_AGE]
    bl draw
    sub w9, w23, #1
    str w9, [x19, #EN_AGE]
    bl draw
    str w23, [x19, #EN_AGE]
    bl draw
    mov w28, w0
    ubfx w9, w20, #0, #1
    orr w25, w25, w9, lsl #28       ; DF_SPIN
    str w25, [x19, #ED_BITS]
    bl draw
    sub w28, w0, w28
    tbz w20, #0, 2f
    EQ "two boxes of six sides", w28, #12
    BOX "box0", 0
    BOX "box1", 1
    b 3f
2:  EQ "nothing without a spin", w28, #0
3:  add w26, w26, #1
    add x24, x24, #RW_SIZE
    ADR x9, spin_rows_end
    cmp x24, x9
    b.lo 1b

    ; what else the layer does
    str wzr, [x19, #EN_DEATHTIME]
    mov w9, #1<<28
    str w9, [x19, #ED_BITS]
    mov w9, #EF2_INVISIBLE
    str w9, [x19, #EN_FLAGS]
    bl draw
    EQ "the boxes around somebody invisible show", w0, #12
    str wzr, [x19, #EN_FLAGS]
    CSTR x0, "minecraft:villager"   ; the bit is a player's
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    bl draw
    mov w21, w0
    str wzr, [x19, #ED_BITS]
    bl draw
    EQ "a villager has none", w0, w21
    fcvt d0, s8
    str d0, [sp]
    CSTR x0, "largest difference of a matrix: %g"
    bl _printf
    CSTR x0, ""
    bl _puts
99: CSTR x0, "entspin"
    bl _t_done
    LEAVE
