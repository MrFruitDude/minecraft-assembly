; entmodel.s: blocks that mobs carry: in a sulfur cube, on a copper golem's antenna, in an enderman's arms, on a snow golem; a raid
; captain's banner, the cracks of wolf armor, the rabbit called Toast. sh build/t_entmodel/carry.sh:
;   python3 -I test/carry_ref.py build/pack/export/entity-models.json > build/t_entcarry/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entcarry tools/t.sh entmodel assets font jmath rng pack model item nbt json
.include "test.inc"
.include "parity.inc"
.set CAP, 4096
.set TAG_STRING, 8                      ; nbt.s
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEY, 32
.set NV_SIZE, 48
.set TILE, 29                           ; EV_LAYER: a block's picture
.set W_CORE, 0                          ; the six quads before the last six
.set W_SHELL, 1                         ; the last six
.set W_FRONT, 2                         ; all with a block's picture: only those that look at the eye
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,verts,CAP*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.zerofill __DATA,__bss,part,4,2
.zerofill __DATA,__bss,worst,4,2
.zerofill __DATA,__bss,body,64,4
.zerofill __DATA,__bss,want,64,4
.zerofill __DATA,__bss,nv,NV_SIZE,3
.zerofill __DATA,__bss,thename,8,3
.macro STR text
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "\text"
    .section __DATA,__const
    .quad Ls\@
.endm
.macro ROW kind, part, block, baby, which, m:vararg
    STR "minecraft:\kind"
    STR "\part"
    STR "minecraft:\block"
    .long \baby, \which
    .float \m
.endm
.set RW_M, 32
.set RW_SIZE, 96
.section __DATA,__const
.p2align 3
.include "build/t_entcarry/rows.inc"
.macro NS t
    .byte 0, Ln2\@-Ln1\@
Ln1\@: .ascii "\t"
Ln2\@:
.endm
.macro PAT p, c
    .byte TAG_STRING
    NS "pattern"
    NS "minecraft:\p"
    .byte TAG_STRING
    NS "color"
    NS "\c"
    .byte 0
.endm
.section __TEXT,__const
k_captain: .byte TAG_LIST               ; horizon-items item_data.rs OMINOUS_LAYERS
    NS "minecraft:banner_patterns"
    .byte TAG_COMPOUND, 0, 0, 0, 8
    PAT rhombus, cyan
    PAT stripe_bottom, light_gray
    PAT stripe_center, gray
    PAT border, light_gray
    PAT stripe_middle, black
    PAT half_horizontal, light_gray
    PAT circle, light_gray
    PAT border, black
    .byte 0
k_captain_end:
k_log:  .byte TAG_COMPOUND              ; a property it has, one it has not
    NS "minecraft:block_state"
    .byte TAG_STRING
    NS "axis"
    NS "x"
    .byte TAG_STRING
    NS "facing"
    NS "north"
    .byte 0, 0
k_log_end:
k_bad:  .byte TAG_COMPOUND
    NS "minecraft:block_state"
    .byte TAG_STRING
    NS "axis"
    NS "sideways"
    .byte 0, 0
k_bad_end:
.p2align 3
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    mov w0, #0xF0
    ret
.p2align 2
draw:                                   ; -> w0 quads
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
name_of:
    ADR x9, thename
    ldr x0, [x9]
    ret
; fresh(x0 cstr entity type): ent is one, five blocks away, turned and walking
fresh:
    ENTER
    mov x20, x0
    ADR x19, ent
    mov x0, x19
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    mov x0, x20
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    fmov d0, #3.0
    fmov d1, #-1.0
    fmov d2, #4.0
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    mov w9, #37
    str w9, [x19, #EN_AGE]
    MOV32 w9, 0x42200000                ; 40, 10, 25: the body, the head and the look
    str w9, [x19, #EN_BODYYAW]
    str w9, [x19, #EN_PBODYYAW]
    MOV32 w9, 0x41200000
    str w9, [x19, #EN_HEADYAW]
    str w9, [x19, #EN_PHEADYAW]
    MOV32 w9, 0x41C80000
    str w9, [x19, #EN_PITCH]
    str w9, [x19, #EN_PPITCH]
    MOV32 w9, 0x3FE66666
    str w9, [x19, #EN_HEIGHT]
    MOV32 w9, 0x41A00000
    str w9, [x19, #EN_HEALTH]
    str w9, [x19, #EN_HEALTH+4]
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    mov w9, #2                          ; the size of a cube
    str w9, [x19, #EN_DATA0+4]
    LEAVE
; give(x0 cstr item, w1 slot, x2 components or 0, x3 their end)
give:
    ENTER
    mov x21, x2
    mov x22, x3
    ADR x19, ent
    add x19, x19, #EN_EQUIP
    add x19, x19, x1, lsl #5
    bl _item_find
    mov w9, #1
    stp w0, w9, [x19]
    cbz x21, 9f
    ADR x1, nv
    stp x21, x22, [x1, #NV_PTR]
    mov w9, #TAG_COMPOUND
    stp w9, wzr, [x1, #NV_TYPE]
    str xzr, [x1, #NV_COUNT+4]
    stp xzr, xzr, [x1, #NV_KEY]
    mov x0, x19
    CKCALL _item_comp_set
9:  LEAVE
; found(v0 a point, x0 EV*, w1 how many corners) -> w0 1 if one of them is there; worst
found:
    fmov s2, wzr
    mov w9, #0x7f000000
    fmov s2, w9
1:  cbz w1, 2f
    ldr d1, [x0, #EV_X]
    ldr s3, [x0, #EV_Z]
    mov v1.d[1], v3.d[0]
    fabd v1.4s, v1.4s, v0.4s
    mov v1.s[3], wzr
    fmaxv s1, v1.4s
    fmin s2, s2, s1
    add x0, x0, #EV_SIZE
    sub w1, w1, #1
    b 1b
2:  MOV32 w9, 0x3A03126F                ; 5e-4: 1/4096 of the way for what is worn, the game's table of sines
    fmov s1, w9
    fcmp s2, s1
    cset w0, ls
    ADR x9, worst
    ldr s1, [x9]
    fmax s1, s1, s2
    str s1, [x9]
    ret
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
; corner(s0 x, s1 y, s2 z) -> v0 want * that
corner:
    ADR x9, want
    ldp q4, q5, [x9]
    ldp q6, q7, [x9, #32]
    fmla v7.4s, v4.4s, v0.s[0]
    fmla v7.4s, v5.4s, v1.s[0]
    fmla v7.4s, v6.4s, v2.s[0]
    mov v0.16b, v7.16b
    ret

; test_rows: the eight corners of each block are where Horizon has them
test_rows:
    ENTER 16
    mov x26, #0
    ADR x24, carry_rows
1:  ldr x0, [x24]
    bl fresh
    ADR x19, ent
    ldp w9, w28, [x24, #24]             ; baby, which
    ldr w10, [x19, #EN_FLAGS]
    orr w10, w10, w9, lsl #7
    str w10, [x19, #EN_FLAGS]
    ldr x0, [x24]                       ; what it has and where
    CSTR x1, "minecraft:sulfur_cube"
    bl _strcmp
    cbnz w0, 2f
    ldr x0, [x24, #16]
    mov w1, #4
    mov x2, #0
    bl give
    b 4f
2:  ldr x0, [x24]
    CSTR x1, "minecraft:snow_golem"
    bl _strcmp
    cbz w0, 4f
    ldr x0, [x24, #16]
    bl _st_find
    mov w20, w0
    ldr x0, [x24]
    CSTR x1, "minecraft:enderman"
    bl _strcmp
    mov w9, #EN_DATA0
    mov w10, #EN_DATA0+28
    cmp w0, #0
    csel w9, w9, w10, eq
    str w20, [x19, x9]
4:  bl draw
    mov w27, w0
    ldr x0, [x24, #8]
    ADR x1, body
    CKCALL _entm_part
    CHECK "the part", x26
    add x0, x24, #RW_M
    bl compose
    ADR x20, verts
    cmp w28, #W_FRONT
    b.eq 5f
    sub w9, w27, #12
    cmp w28, #W_SHELL
    cinc w9, w9, eq
    mov w10, #5
    csel w10, w10, wzr, eq
    add w9, w9, w10
    add x20, x20, x9, lsl #7
    mov w21, #6
    b 7f
5:  ; the quads with a block's picture lie together
    mov w21, #0
    mov w9, #0
    mov x10, x20
51: cmp w9, w27
    b.hs 53f
    ldr w11, [x10, #EV_LAYER]
    tbz w11, #TILE, 52f
    cmp w21, #0
    csel x20, x10, x20, eq
    add w21, w21, #1
52: add x10, x10, #4*EV_SIZE
    add w9, w9, #1
    b 51b
53: ; as many as sides of the cube that look at the eye, which is the origin
    mov w22, #0
    fmov s0, #0.5
    fmov s1, #0.5
    fmov s2, #0.5
    bl corner
    str q0, [sp]
    ADR x25, Lsides
    mov w23, #6
54: ldp s0, s1, [x25], #8
    ldr s2, [x25], #4
    bl corner
    ldr q1, [sp]
    fsub v1.4s, v0.4s, v1.4s
    fmul v1.4s, v1.4s, v0.4s
    mov v1.s[3], wzr
    faddp v1.4s, v1.4s, v1.4s
    faddp s1, v1.2s
    fcmp s1, #0.0
    cinc w22, w22, mi
    subs w23, w23, #1
    b.ne 54b
    EQ "the sides that look at the eye", w21, w22
    cmp w21, #0
    cset w0, ne
    CHECK "some do", x26
    mov w22, #0                         ; and those are the ones drawn
    mov w9, #0
    mov x10, x20
    ldr q2, [sp]                        ; the cube's middle
57: ldr d0, [x10, #EV_X]                ; twice the middle of the side: two corners across
    ldr s1, [x10, #EV_Z]
    mov v0.d[1], v1.d[0]
    add x11, x10, #2*EV_SIZE
    ldr d1, [x11, #EV_X]
    ldr s3, [x11, #EV_Z]
    mov v1.d[1], v3.d[0]
    fadd v0.4s, v0.4s, v1.4s
    fsub v1.4s, v0.4s, v2.4s
    fsub v1.4s, v1.4s, v2.4s
    fmul v1.4s, v1.4s, v0.4s
    mov v1.s[3], wzr
    faddp v1.4s, v1.4s, v1.4s
    faddp s1, v1.2s
    fcmp s1, #0.0
    cinc w22, w22, mi
    add x10, x10, #4*EV_SIZE
    add w9, w9, #1
    cmp w9, w21
    b.lo 57b
    EQ "the ones drawn do", w21, w22
    ; and each corner of them is a corner of the cube
    mov w23, #0
    lsl w25, w21, #2
55: ldr d8, [x20, #EV_X]
    ldr s9, [x20, #EV_Z]
    mov v8.d[1], v9.d[0]
    mov w22, #0
    mov w27, #0
56: and w9, w22, #1
    ubfx w10, w22, #1, #1
    lsr w11, w22, #2
    ucvtf s0, w9
    ucvtf s1, w10
    ucvtf s2, w11
    bl corner
    fabd v0.4s, v0.4s, v8.4s
    mov v0.s[3], wzr
    fmaxv s0, v0.4s
    MOV32 w9, 0x3A03126F
    fmov s1, w9
    fcmp s0, s1
    csinc w27, w27, wzr, hi
    add w22, w22, #1
    cmp w22, #8
    b.lo 56b
    add w23, w23, w27
    add x20, x20, #EV_SIZE
    subs w25, w25, #1
    b.ne 55b
    lsl w21, w21, #2
    EQ "their corners are the block's", w23, w21
    b 8f
7:  mov w22, #0
71: and w9, w22, #1
    ubfx w10, w22, #1, #1
    lsr w11, w22, #2
    ucvtf s0, w9
    ucvtf s1, w10
    ucvtf s2, w11
    bl corner
    mov x0, x20
    mov w1, #24
    bl found
    CHECK "the block's corners", x26
    add w22, w22, #1
    cmp w22, #8
    b.lo 71b
8:  add w26, w26, #1
    add x24, x24, #RW_SIZE
    ADR x9, carry_rows_end
    cmp x24, x9
    b.lo 1b
    LEAVE
.section __TEXT,__const
.p2align 2
Lsides: .float 0, 0.5, 0.5, 1, 0.5, 0.5, 0.5, 0, 0.5, 0.5, 1, 0.5, 0.5, 0.5, 0, 0.5, 0.5, 1
.text

; light(x0 EV_LIGHT wanted): of the block in the cube
.macro LIT what, val
    bl draw
    sub w0, w0, #12
    ADR x9, verts
    add x9, x9, x0, lsl #7
    ldr w9, [x9, #EV_LIGHT]
    MOV32 w10, \val
    EQ "\what", w9, w10
.endm
; test_cube: the block's light, the fuse, what else may be in there
test_cube:
    ENTER
    mov x26, #0
    CSTR x0, "minecraft:sulfur_cube"
    bl fresh
    ADR x19, ent
    bl draw
    EQ "a core and a shell", w0, #12
    ADR x20, verts                      ; the shell is the last
    ldr s0, [x20, #EV_X]
    CSTR x0, "minecraft:tnt"
    mov w1, #4
    mov x2, #0
    bl give
    ADR x9, part                        ; sulfur_cubes.rs swallowed_tnt_flashes_white_over_hurt_...
    str wzr, [x9]
    LIT "no fuse", 0xFF
    mov w9, #5
    str w9, [x19, #EN_HURTTIME]
    LIT "hurt", 0x10FF
    mov w9, #10                         ; a fuse of 9: 10 / 5 is even
    str w9, [x19, #EN_DATA0+8]
    LIT "white over hurt", 0xFFF
    fmov s0, #0.5
    ADR x9, part
    str s0, [x9]
    LIT "half a tick later hurt", 0x10FF
    str wzr, [x19, #EN_HURTTIME]
    LIT "and not white", 0xFF
    mov w9, #1
    str w9, [x19, #EN_DATA0+8]
    LIT "white at the end", 0xFFF
    str wzr, [x19, #EN_DATA0+8]
    CSTR x0, "minecraft:magma_block"    ; it shines at 3
    mov w1, #4
    mov x2, #0
    bl give
    ADR x9, emc
    MOV32 w10, 0x41000000               ; sky 8, block 2
    fmov s0, w10
    fmov s1, #2.0
    stp s0, s1, [x9, #8]
    LIT "as bright as the block", 0x83
    CSTR x0, "minecraft:stone"
    mov w1, #4
    mov x2, #0
    bl give
    LIT "as bright as the place", 0x82
    ADR x9, emc
    MOV32 w10, 0x41700000
    fmov s0, w10
    stp s0, s0, [x9, #8]                ; MC_SKY, MC_BLOCK
    CSTR x0, "minecraft:stick"          ; no block: only the shell
    mov w1, #4
    mov x2, #0
    bl give
    bl draw
    EQ "a stick is not seen", w0, #6
    LEAVE

; test_states: _entm_stack_state
.macro STATE item, comp, want
    ADR x0, ent
    mov x1, #0
    mov x2, #EN_SIZE
    bl _memset
    CSTR x0, "minecraft:\item"
    mov w1, #0
  .ifc \comp, none
    mov x2, #0
  .else
    ADR x2, \comp
    ADR x3, \comp\()_end
  .endif
    bl give
    ADR x0, ent
    add x0, x0, #EN_EQUIP
    CKCALL _entm_stack_state
    mov w20, w0
    CSTR x0, "\want"
    bl _st_find
    EQ "the block of \item", w20, w0
.endm
test_states:
    ENTER
    mov x26, #0
    STATE poppy, none, "minecraft:poppy"
    STATE oak_log, none, "minecraft:oak_log"
    STATE oak_log, k_log, "minecraft:oak_log[axis=x]"
    STATE oak_log, k_bad, "minecraft:oak_log"
    STATE stick, none, "minecraft:air"
    ADR x0, ent
    add x0, x0, #EN_EQUIP
    CSTR x1, "minecraft:poppy"
    str wzr, [x0, #SK_COUNT]
    CKCALL _entm_stack_state
    EQ "nothing left of it", w0, #0
    ; a flower on a golem: of its two planes only the side one sees
    CSTR x0, "minecraft:copper_golem"
    bl fresh
    ADR x19, ent
    bl draw
    mov w20, w0
    CSTR x0, "minecraft:poppy"
    bl _st_find
    str w0, [x19, #EN_DATA0+28]
    bl draw
    sub w0, w0, w20
    EQ "two planes of a flower", w0, #2
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_INVISIBLE
    str w9, [x19, #EN_FLAGS]
    bl draw
    mov w20, w0
    str wzr, [x19, #EN_DATA0+28]
    bl draw
    sub w0, w20, w0
    EQ "on an invisible golem too", w0, #2
    LEAVE

; test_banner: what a raid captain wears
test_banner:
    ENTER
    mov x26, #0
    CSTR x0, "minecraft:pillager"
    bl fresh
    bl draw
    mov w20, w0
    CSTR x0, "minecraft:white_banner"
    mov w1, #5
    ADR x2, k_captain
    ADR x3, k_captain_end
    bl give
    bl draw
    mov w21, w0
    sub w9, w21, w20
    EQ "pole, bar, a flag with ten pictures", w9, #72
    CSTR x0, "head"
    ADR x1, body
    CKCALL _entm_part
    CHECK "its head", x26
    ADR x0, Lone
    bl compose
    ADR x24, banner_rows
    mov w23, #N_BANNER
1:  ldp s0, s1, [x24]
    ldr s2, [x24, #8]
    bl corner
    ADR x0, verts
    lsl w1, w21, #2
    bl found
    CHECK "the banner's corners", x26
    add w26, w26, #1
    add x24, x24, #16
    subs w23, w23, #1
    b.ne 1b
    LEAVE
.section __DATA,__const
.p2align 2
Lone: .float 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1
.text

; pictures(w0 quads) -> x0 a sum of where all quads have their pictures
pictures:
    ADR x9, verts
    lsl w0, w0, #2
    mov x10, #0
    mov w13, #31
1:  cbz w0, 2f
    ldp w11, w12, [x9, #EV_U]
    ldr w14, [x9, #EV_LAYER]
    madd x10, x10, x13, x11
    madd x10, x10, x13, x12
    madd x10, x10, x13, x14
    add x9, x9, #EV_SIZE
    sub w0, w0, #1
    b 1b
2:  mov x0, x10
    ret
; test_wolf: Crackiness.WOLF_ARMOR
.macro WOLF damage, more, same
    mov w9, #\damage
    str w9, [x19, #EN_EQUIP+4*SK_SIZE+SK_DAMAGE]
    bl draw
    sub w9, w0, w20
    mov w21, w0
    EQ "cracks at \damage", w9, #\more
    mov w0, w21
    bl pictures
    cmp x0, x22
    mov x22, x0
    cset w0, \same
    CHECK "their picture at \damage", x26
.endm
test_wolf:
    ENTER
    mov x26, #0
    CSTR x0, "minecraft:wolf"
    bl fresh
    ADR x19, ent
    mov w9, #2                          ; tame
    str w9, [x19, #EN_DATA0+8]
    bl draw
    mov w21, w0
    CSTR x0, "minecraft:wolf_armor"
    mov w1, #4
    mov x2, #0
    bl give
    bl draw
    mov w20, w0
    sub w21, w20, w21                   ; the armor's sides
    cmp w21, #0
    cset w0, gt
    CHECK "armor", x26
    sub w20, w20, w21
    mov x22, #0
    WOLF 3, ARMOR, ne
    WOLF 4, 2*ARMOR, ne
    WOLF 19, 2*ARMOR, eq
    WOLF 20, 2*ARMOR, ne
    WOLF 43, 2*ARMOR, eq
    WOLF 44, 2*ARMOR, ne
    WOLF 63, 2*ARMOR, eq
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    bl draw
    mov w20, w0
    str wzr, [x19, #EN_EQUIP+4*SK_SIZE+SK_COUNT]
    bl draw
    EQ "a pup wears none", w0, w20
    LEAVE
; test_toast: another picture on the same rabbit
test_toast:
    ENTER
    mov x26, #0
    CSTR x0, "minecraft:rabbit"
    bl fresh
    bl draw
    mov w20, w0
    bl pictures
    mov x21, x0
    ADR x0, name_of
    bl _entm_set_magic
    ADR x22, thename
    CSTR x9, "toast"
    str x9, [x22]
    bl draw
    bl pictures
    EQ "toast is any rabbit", x0, x21
    CSTR x9, "Toast"
    str x9, [x22]
    bl draw
    mov w23, w0
    EQ "Toast has as many sides", w0, w20
    mov w0, w23
    bl pictures
    cmp x0, x21
    cset w0, ne
    CHECK "but looks different", x26
    str xzr, [x22]
    LEAVE

FN _main
    ENTER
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
    ADR x9, part
    fmov s0, #1.0
    str s0, [x9]
    ADR x9, emc
    MOV32 w10, 0x41700000               ; both lights 15
    fmov s0, w10
    stp s0, s0, [x9, #8]                ; MC_SKY, MC_BLOCK
    bl test_rows
    bl test_cube
    bl test_states
    bl test_banner
    bl test_wolf
    bl test_toast
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    str d0, [sp, #-16]!
    CSTR x0, "worst %g\n"
    bl _printf
    add sp, sp, #16
99: CSTR x0, "entcarry"
    bl _t_done
    LEAVE
