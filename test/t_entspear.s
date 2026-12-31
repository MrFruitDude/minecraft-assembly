; entmodel.s: spears in both views, against test/spear_ref.py. sh build/t_entmodel/spear.sh:
;   python3 -I test/spear_ref.py entity-models.json > build/t_entspear/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entspear tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 4096
.set ED_SWIM, EN_DATA0+16
.set ED_USE, EN_DATA0+32
.set ED_BITS, EN_DATA0+36
.set HS_SWTICKS, 16
.set HS_SWDUR, 20
.set HS_SWHAND, 24
.set HS_SWON, 28
.set HS_SWOLD, 32
.set HS_XBOB, 40
.set HS_USEDUR, 64
.set HS_FLAGS, 72
.set HS_VIS, 80
.set HS_LASTITEM, 152
.set HS_SWKIND, 156
.set HS_HIT, 158
.set HS_SIZE, 176
; rows
.set F_KIND, 0
.set F_ITEM, 4
.set F_OFF, 8
.set F_LEFTY, 12
.set F_USE, 16
.set F_HOLD, 28
.set F_PART, 32
.set F_SWING, 36
.set F_MAT, 48
.set F_SIZE, 112
.set R_SPECIES, 0
.set R_MAIN, 4
.set R_OFF, 8
.set R_LEFTY, 12
.set R_USING, 16
.set R_USE, 20
.set R_SWING, 24
.set R_SNEAK, 28
.set R_ANGRY, 32
.set R_AGE, 36
.set R_PART, 40
.set R_BODY, 44
.set R_HEAD, 48
.set R_PITCH, 52
.set R_SWIM, 56
.set R_MAT, 64
.set R_SIZE, 320
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,verts,CAP*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.zerofill __DATA,__bss,mtx,64,4
.zerofill __DATA,__bss,hs,HS_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,worst,4,2
.zerofill __DATA,__bss,ids,32,2         ; the seven, then a stick
.section __TEXT,__const
.p2align 2
.include "build/t_entspear/rows.inc"
id4: .float 1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1
.section __DATA,__const
.p2align 3
.macro N s
    .section __TEXT,__cstring
lns\@: .asciz "\s"
    .section __DATA,__const
    .quad lns\@
.endm
names:
.irp t, wooden, stone, copper, iron, golden, diamond, netherite
    N "minecraft:\t\()_spear"
.endr
    N "minecraft:stick"
kinds:
    N "minecraft:player"
    N "minecraft:zombie"
    N "minecraft:piglin"
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    mov w0, #0xF0
    ret
; near(x0 a, x1 b) -> w0 1 when both matrices are the same. worst: the largest difference so far
.p2align 2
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
    fmaxv s0, v0.4s
    ADR x9, worst
    ldr s1, [x9]
    fmax s1, s1, s0
    str s1, [x9]
    MOV32 w9, 0x39D1B717            ; 4e-4: the game's table of sines
    fmov s1, w9
    fcmp s0, s1
    cset w0, ls
    ret
; stack(x0 SK*, w1 index into ids or below 0)
stack:
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    tbnz w1, #31, 1f
    ADR x9, ids
    ldr w9, [x9, w1, uxtw #2]
    mov w10, #1
    stp w9, w10, [x0]
1:  ret
.macro EQ name, reg, val
    cmp \reg, \val
    cset w0, eq
    CHECK "\name", x26
.endm

; the own hand
first:
    ENTER
    ADR x24, spear_first
    ADR x19, hs
    ADR x21, vt
    ADR x22, pl
    mov x26, #0
1:  mov x0, x19
    mov x1, #0
    mov x2, #0
    bl _hand_init
    MOV32 w9, 0x3F800000
    stp w9, w9, [x19]
    stp w9, w9, [x19, #8]
    str wzr, [x22, #PL_PITCH]
    MOV32 w9, 0x43340000            ; yaw 180 looks along -z: the view is the world
    str w9, [x22, #PL_YAW]
    str w9, [x19, #HS_XBOB+4]
    str w9, [x19, #HS_XBOB+12]
    ldp w20, w23, [x24, #F_ITEM]
    ldr w9, [x24, #F_LEFTY]
    str w9, [x19, #HS_FLAGS]
    add x0, x19, #HS_VIS
    add x0, x0, x23, lsl #5
    mov w1, w20
    bl stack
    str wzr, [x21, #VT_USETICKS]
    ldr w9, [x24, #F_USE]
    cbz w9, 2f
    mov w10, #30000                 ; ticks left of 30000 after w9 ticks
    str w10, [x19, #HS_USEDUR]
    sub w10, w10, w9
    str w10, [x21, #VT_USETICKS]
    str w23, [x21, #VT_USEHAND]
    ldr w9, [x24, #F_HOLD]          ; ticks since it hit
    mov w10, #12
    sub w10, w10, w9
    cmp w9, #0
    csel w10, w10, wzr, ne
    strb w10, [x19, #HS_HIT]
    b 3f
2:  ldr s0, [x24, #F_SWING]
    stp s0, s0, [x19, #HS_SWOLD]
    mov w9, #1
    stp w23, w9, [x19, #HS_SWHAND]
    mov w9, #2
    strb w9, [x19, #HS_SWKIND]
3:  ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    ADR x4, emc
    mov x5, x22
    mov x6, x21
    ldr s0, [x24, #F_PART]
    CKCALL _entm_build_hand
    cmp w0, #0
    cset w0, gt
    CHECK "drawn", x26
    mov w0, w23
    ADR x1, mtx
    CKCALL _entm_hand_at
    ADR x0, mtx
    add x1, x24, #F_MAT
    bl near
    CHECK "a spear in one's own hand", x26
    add x26, x26, #1
    add x24, x24, #F_SIZE
    ADR x9, spear_first_end
    cmp x24, x9
    b.lo 1b
    LEAVE

; seen from outside
third:
    ENTER
    ADR x24, spear_third
    ADR x19, ent
    mov x26, #0
1:  mov x0, x19
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    add w9, w26, #1
    str w9, [x19, #EN_ID]
    mov w9, #9                      ; a wide skin
    str w9, [x19, #EN_UUID]
    MOV32 w9, 0x3FE66666
    str w9, [x19, #EN_HEIGHT]
    MOV32 w9, 0x41200000
    str w9, [x19, #EN_HEALTH]
    ldr w20, [x24, #R_SPECIES]
    ADR x9, kinds
    ldr x0, [x9, w20, uxtw #3]
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    add x0, x19, #EN_EQUIP
    ldr w1, [x24, #R_MAIN]
    cmn w1, #2
    mov w9, #7
    csel w1, w9, w1, eq
    bl stack
    add x0, x19, #EN_EQUIP+SK_SIZE
    ldr w1, [x24, #R_OFF]
    cmn w1, #2
    mov w9, #7
    csel w1, w9, w1, eq
    bl stack
    ldp w9, w10, [x24, #R_SWING]
    str w9, [x19, #EN_SWING]
    cmp w10, #0
    mov w11, #EF2_SNEAK
    csel w11, w11, wzr, ne
    orr w11, w11, #EF2_ALIVE
    ldp w9, w10, [x24, #R_ANGRY]
    str w10, [x19, #EN_AGE]
    orr w10, w11, #EF2_AGGRESSIVE
    cmp w9, #0
    csel w11, w10, w11, ne
    str w11, [x19, #EN_FLAGS]
    ldp s0, s1, [x24, #R_BODY]
    str s0, [x19, #EN_BODYYAW]
    str s0, [x19, #EN_PBODYYAW]
    str s1, [x19, #EN_HEADYAW]
    str s1, [x19, #EN_PHEADYAW]
    ldr s0, [x24, #R_PITCH]
    str s0, [x19, #EN_PITCH]
    str s0, [x19, #EN_PPITCH]
    ldr w9, [x24, #R_LEFTY]
    cbnz w20, 2f
    lsl w10, w9, #1                 ; a player: DF_LEFTY, DF_USING, DF_USEOFF
    ldr w9, [x24, #R_USING]
    cmp w9, #0
    cset w11, ne
    orr w10, w10, w11, lsl #2
    cmp w9, #2
    cset w11, eq
    orr w10, w10, w11, lsl #3
    str w10, [x19, #ED_BITS]
    ldr w9, [x24, #R_USE]
    str w9, [x19, #ED_USE]
    ldr s0, [x24, #R_SWIM]
    str s0, [x19, #ED_SWIM]
    b 3f
2:  lsl w9, w9, #2                  ; hostile.s HDF_LEFTY
    str w9, [x19, #EN_DATA0+8]
3:  ADR x0, eo
    bl _entm_frame
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    ADR x4, emc
    ldr s0, [x24, #R_PART]
    CKCALL _entm_build
.macro PART name, i
    CSTR x0, "\name"
    ADR x1, mtx
    CKCALL _entm_part
    mov w21, w0
    ADR x0, mtx
    add x1, x24, #R_MAT+64*\i
    bl near
    and w0, w0, w21
    CHECK "\name", x26
.endm
    PART right_arm, 0
    PART left_arm, 1
.macro HAND i, off
    ldr w9, [x24, #\off]
    cmn w9, #1
    b.eq 7f
    mov w0, #\i
    ADR x1, mtx
    CKCALL _entm_hand_at
    ADR x0, mtx
    add x1, x24, #R_MAT+128+64*\i
    bl near
    CHECK "the item of hand \i", x26
7:
.endm
    HAND 0, R_MAIN
    HAND 1, R_OFF
    add x26, x26, #1
    add x24, x24, #R_SIZE
    ADR x9, spear_third_end
    cmp x24, x9
    b.lo 1b
    LEAVE

; how long a jab lasts and what starts one
swings:
    ENTER
    ADR x19, hs
    ADR x20, ids
    ADR x21, spear_ticks
    ADR x22, vt
    ADR x23, iv
    mov x26, #0
    mov x0, x22
    mov w1, #0
    mov x2, #VT_SIZE
    bl _memset
1:  mov x0, x23
    mov w1, w26
    bl stack
    ADR x0, ent
    add x0, x0, #EN_EQUIP
    mov w1, w26
    bl stack
    ADR x0, ent
    CKCALL _em_swing_ticks
    ldr w24, [x21, #16]
    EQ "a mob's swing with it", w0, w24
    mov x0, x19
    mov x1, #0
    mov x2, #0
    bl _hand_init
    bl tick
    mov x0, x19
    mov w1, #2
    mov x2, x22
    CKCALL _hand_swing
    CHECK "the attack starts", x26
    ldr w9, [x19, #HS_SWDUR]
    EQ "its length", w9, w24
    ldrb w9, [x19, #HS_SWKIND]
    EQ "it is a jab", w9, #2
    bl tick
    bl tick
    ldr s0, [x19, #HS_SWOLD+4]
    scvtf s1, w24
    fmul s0, s0, s1
    fcvtns w9, s0
    EQ "a tick is one part of its length", w9, #1
    mov x0, x19
    mov w1, #2
    mov x2, x22
    CKCALL _hand_swing
    EQ "not in its first half", w0, #0
    mov w25, w24
2:  bl tick
    subs w25, w25, #1
    b.ne 2b
    ldr w9, [x19, #HS_SWON]
    EQ "over after its time", w9, #0
    mov x0, x19
    mov w1, #0                      ; a right click
    mov x2, x22
    CKCALL _hand_swing
    ldr w9, [x19, #HS_SWDUR]
    EQ "a use swings as ever", w9, #6
    ldrb w9, [x19, #HS_SWKIND]
    EQ "and is no jab", w9, #0
    add x21, x21, #20
    add x26, x26, #1
    cmp x26, #7
    b.lo 1b
    mov x0, x23
    mov w1, #7
    bl stack
    ADR x0, ent
    add x0, x0, #EN_EQUIP
    mov w1, #7
    bl stack
    ADR x0, ent
    CKCALL _em_swing_ticks
    EQ "a mob with a stick", w0, #6
    mov x0, x19
    mov x1, #0
    mov x2, #0
    bl _hand_init
    bl tick
    mov x0, x19
    mov w1, #2
    mov x2, #0
    CKCALL _hand_swing
    ldr w9, [x19, #HS_SWDUR]
    EQ "a stick takes six ticks", w9, #6
    ldrb w9, [x19, #HS_SWKIND]
    EQ "and does not jab", w9, #0
    mov x0, x19
    CKCALL _hand_speared
    mov w25, #0
3:  bl tick
    add w25, w25, #1
    ldrb w9, [x19, #HS_HIT]
    cbnz w9, 3b
    EQ "a hit jolts for eleven ticks", w25, #11
    bl tick
    ldrb w9, [x19, #HS_HIT]
    EQ "once", w9, #0
    LEAVE
tick:
    ADR x0, hs
    ADR x1, pl
    ADR x2, iv
    ADR x3, vt
    fmov s0, #5.0
    b _hand_tick

FN _main
    ENTER 16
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
0:  GOT x0, _model_item
    GOT x1, _model_quads
    GOT x2, _model_tint_rgb
    bl _entm_set_models
    ADR x19, names
    ADR x20, ids
    mov w21, #8
1:  ldr x0, [x19], #8
    bl _item_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 1b
    bl first
    bl swings
    ADR x9, frame
    fmov d0, #4.0
    str d0, [x9, #FP_CAMZ]
    bl third
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    str d0, [sp]
    CSTR x0, "largest difference of a matrix: %g"
    bl _printf
    CSTR x0, ""
    bl _puts
99: CSTR x0, "entspear"
    bl _t_done
    LEAVE
