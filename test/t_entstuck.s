; entmodel.s: arrows and bee stingers stuck in a player, parrots on the shoulders; names that do something. sh build/t_entmodel/stuck.sh:
;   python3 -I test/stuck_ref.py build/pack/export/entity-models.json > build/t_entstuck/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entstuck tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 8192
.set ED_BITS, EN_DATA0+36
.set ED_WORD, EN_DATA0
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,verts,CAP*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.zerofill __DATA,__bss,mats,64,4
.zerofill __DATA,__bss,body,64,4
.zerofill __DATA,__bss,want,64,4
.zerofill __DATA,__bss,worst,4,2
.zerofill __DATA,__bss,part,4,2
.section __TEXT,__const
.p2align 3
.include "build/t_entstuck/rows.inc"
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
; near(x0 matrix, x1 wanted) -> w0 1, worst the largest difference so far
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
    ADR x9, worst
    ldr s1, [x9]
    fmax s1, s1, s0
    str s1, [x9]
    MOV32 w9, 0x399D4952            ; 3e-4: the game's table of sines
    fmov s1, w9
    fcmp s0, s1
    cset w0, ls
    ret

; the part w1 of the body as the last draw without anything left it -> mats
.section __TEXT,__cstring,cstring_literals
Lp0: .asciz "head"
Lp1: .asciz "body"
Lp2: .asciz "left_arm"
Lp3: .asciz "right_arm"
Lp4: .asciz "left_leg"
Lp5: .asciz "right_leg"
.section __DATA,__const
.p2align 3
Lpnames: .quad Lp0, Lp1, Lp2, Lp3, Lp4, Lp5
.text
; compose(x0 local matrix): want = body * local, column-major
compose:
    ADR x9, body
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    ldp q4, q5, [x0]
    ldp q6, q7, [x0, #32]
    ADR x9, want
.irp c, 4, 5, 6, 7
    fmul v16.4s, v0.4s, v\c\().s[0]
    fmla v16.4s, v1.4s, v\c\().s[1]
    fmla v16.4s, v2.4s, v\c\().s[2]
    fmla v16.4s, v3.4s, v\c\().s[3]
    str q16, [x9], #16
.endr
    ret
.macro PART name, out
    CSTR x0, "\name"
    ADR x1, \out
    CKCALL _entm_part
.endm

.zerofill __DATA,__bss,thename,8,3
name_of:                            ; what _entm_set_magic asks
    ADR x9, ent
    cmp x0, x9
    ADR x9, thename
    ldr x0, [x9]
    csel x0, x0, xzr, eq
    ret
in_bed:                             ; _em_villager_fn: the bed faces south, the eyes at 1.62
    mov w0, #2
    MOV32 w9, 0x3FCF5C29
    fmov s0, w9
    ret
.macro NAMED text
    CSTR x9, "\text"
    ADR x10, thename
    str x9, [x10]
    bl draw
.endm
.macro SAME what, m
    ldr q0, [x21]
    ldr q1, [x21, #48]
    ldr q2, [x22]
    ldr q3, [x22, #48]
    cmeq v0.4s, v0.4s, v2.4s
    cmeq v1.4s, v1.4s, v3.4s
    and v0.16b, v0.16b, v1.16b
    uminv s0, v0.4s
    fmov w9, s0
    cmp w9, #0
    cset w0, ne
    CHECK "\what", x26
.endm
; the colour of the sheep's wool, drawn last, is the one Horizon's test has: render.rs jeb_wool_lerps_through_...
.macro WOOL age, half, rgb
    mov w9, #\age
    str w9, [x19, #EN_AGE]
    ADR x9, part
    MOV32 w10, \half
    fmov s0, w10
    str s0, [x9]
    bl draw
    ADR x9, verts
    lsl w10, w0, #2
    sub w10, w10, #1
    mov w11, #EV_SIZE
    umaddl x9, w10, w11, x9
    mov w10, #64                    ; the brightest of the last sides: the others are shaded
    mov w12, #0
1:  ldr w11, [x9, #EV_COLOR]
    rev w11, w11
    lsr w11, w11, #8
    cmp w11, w12
    csel w12, w11, w12, hi
    sub x9, x9, #EV_SIZE
    subs w10, w10, #1
    b.ne 1b
    mov w9, w12
    MOV32 w10, \rgb
    EQ "the rainbow at \age", w9, w10
.endm

FN _main
    ENTER 64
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
0:  ADR x9, frame
    fmov d0, #4.0
    str d0, [x9, #FP_CAMZ]
    ADR x9, part
    fmov s0, #1.0
    str s0, [x9]
    ADR x19, ent
    MOV32 w9, 0x3FE66666            ; 1.8
    str w9, [x19, #EN_HEIGHT]
    CSTR x0, "minecraft:player"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    mov w9, #37
    str w9, [x19, #EN_AGE]
    MOV32 w9, 0x42200000            ; 40, 10, 25: the body, the head and the look
    str w9, [x19, #EN_BODYYAW]
    str w9, [x19, #EN_PBODYYAW]
    MOV32 w9, 0x41200000
    str w9, [x19, #EN_HEADYAW]
    str w9, [x19, #EN_PHEADYAW]
    MOV32 w9, 0x41C80000
    str w9, [x19, #EN_PITCH]
    str w9, [x19, #EN_PPITCH]
    MOV32 w9, 0x40133333            ; it walks
    str w9, [x19, #EN_LIMB]
    MOV32 w9, 0x3F19999A
    str w9, [x19, #EN_LIMBSPD]
    str w9, [x19, #EN_LIMBPSPD]
    ADR x24, stuck_rows
1:  ldp w20, w21, [x24]             ; id, stingers
    ldp w22, w23, [x24, #8]         ; wide, how many
    str w20, [x19, #EN_ID]
    add w9, w22, w22, lsl #3        ; the uuid's hash picks the default skin: 0 a slim one, 9 a wide one
    str x9, [x19, #EN_UUID+8]
    str wzr, [x19, #ED_WORD]
    bl draw
    mov w28, w0
    ldr w9, [x24, #16]
    ADR x10, Lpnames
    ldr x0, [x10, w9, uxtw #3]
    ADR x1, body
    CKCALL _entm_part
    CHECK "the body's part", x26
    cmp w21, #0
    mov w9, #ED_WORD+1
    cinc w9, w9, ne
    strb w23, [x19, x9]
    bl draw
    sub w28, w0, w28
    mov w9, #128
    cmp w23, w9
    csel w9, w23, w9, lo
    ldr w10, [x24, #20]             ; sides of one of them
    mul w9, w9, w10
    EQ "as many as told, 128 at most", w28, w9
    add x0, x24, #24
    bl compose
    PART "root", mats
    ADR x0, mats
    ADR x1, want
    bl near
    CHECK "where the last one sticks", x26
    add w26, w26, #1
    add x24, x24, #RW_SIZE
    ADR x9, stuck_rows_end
    cmp x24, x9
    b.lo 1b

    ; parrots
    mov w26, #0
    str wzr, [x19, #EN_BODYYAW]
    str wzr, [x19, #EN_PBODYYAW]
    ADR x24, parrot_rows
2:  ldp w20, w21, [x24]             ; bits, sneaking
    lsl w9, w21, #11
    str w9, [x19, #EN_FLAGS]
    ldp s0, s1, [x24, #8]
    str s0, [x19, #EN_HEADYAW]
    str s0, [x19, #EN_PHEADYAW]
    str s1, [x19, #EN_PITCH]
    str s1, [x19, #EN_PPITCH]
    ldp s0, s1, [x24, #16]
    str s0, [x19, #EN_LIMB]
    str s1, [x19, #EN_LIMBSPD]
    str s1, [x19, #EN_LIMBPSPD]
    str wzr, [x19, #ED_WORD]
    bl draw
    mov w28, w0
    PART "root", body
    lsl w9, w20, #24
    str w9, [x19, #ED_WORD]
    bl draw
    sub w28, w0, w28
    cmp w28, #40
    cset w0, gt
    CHECK "a parrot", x26
.irp i, 0, 1, 2
    add x0, x24, #40+64*\i
    bl compose
    .if \i == 0
    PART "head", mats
    .elseif \i == 1
    PART "tail", mats
    .else
    PART "left_wing", mats
    .endif
    ADR x0, mats
    ADR x1, want
    bl near
    CHECK "its head, tail and wing", x26
.endr
    add w26, w26, #1
    add x24, x24, #PRW_SIZE
    ADR x9, parrot_rows_end
    cmp x24, x9
    b.lo 2b

    ; what shows with whom
    str wzr, [x19, #EN_FLAGS]
    MOV32 w20, 0x09020300           ; three arrows, two stingers, one parrot on each shoulder
    str wzr, [x19, #ED_WORD]
    bl draw
    mov w21, w0
    str w20, [x19, #ED_WORD]
    bl draw
    sub w22, w0, w21
    mov w9, #1<<24
    str w9, [x19, #ED_WORD]
    bl draw
    sub w23, w0, w21
    add w9, w23, w23
    add w9, w9, #THREE_AND_TWO
    EQ "all of them together", w22, w9
    str w20, [x19, #ED_WORD]
    mov w9, #EF2_INVISIBLE
    str w9, [x19, #EN_FLAGS]
    bl draw
    EQ "they show on somebody invisible", w0, w22
    str wzr, [x19, #EN_FLAGS]
    mov w9, #1<<6
    str w9, [x19, #ED_BITS]         ; a spectator is a head
    bl draw
    mov w22, w0
    str wzr, [x19, #ED_WORD]
    bl draw
    EQ "a spectator has none", w0, w22
    str wzr, [x19, #ED_BITS]

    ; names. render_pose_tests.rs a_sleeping_upside_down_mob_is_not_flipped, anim.rs upside_down
    str xzr, [x19, #EN_YAW]
    ADR x0, name_of
    bl _entm_set_magic
    ADR x21, mats
    ADR x22, want
    CSTR x0, "minecraft:villager"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    MOV32 w9, 0x3FF9999A            ; 1.95
    str w9, [x19, #EN_HEIGHT]
    bl draw
    PART "root", want
.irp n, Grum, grumm, "Dinnerbone "
    NAMED "\n"
    PART "root", mats
    SAME "no such name"
.endr
.irp n, Grumm, Dinnerbone
    NAMED "\n"
    PART "root", mats
    ldr s0, [x21, #20]              ; its up is down
    ldr s1, [x22, #20]
    fneg s1, s1
    fcmp s0, s1
    cset w0, eq
    CHECK "on its head", x26
    ldr s0, [x21, #52]              ; and 0.1 above what it is high
    ldr s1, [x22, #52]
    fadd s0, s0, s1
    MOV32 w9, 0x40033333            ; 2.05
    fmov s1, w9
    fabd s0, s0, s1
    MOV32 w9, 0x358637BD            ; 1e-6
    fmov s1, w9
    fcmp s0, s1
    cset w0, ls
    CHECK "at its height", x26
.endr
    ADR x9, _em_villager_fn
    ADR x10, in_bed
    str x10, [x9]
    ADR x9, thename
    str xzr, [x9]
    bl draw
    PART "root", want
    NAMED "Grumm"
    PART "root", mats
    SAME "asleep it lies like the others"
    CSTR x0, "minecraft:sheep"
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    NAMED "jeb_"
    WOOL 0, 0, 0xE6E6E6
    WOOL 12, 0x3F000000, 0xD0A37D
    WOOL 25, 0, 0xBA6015
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    str d0, [sp]
    CSTR x0, "largest difference of a matrix: %g"
    bl _printf
    CSTR x0, ""
    bl _puts
99: CSTR x0, "entstuck"
    bl _t_done
    LEAVE
