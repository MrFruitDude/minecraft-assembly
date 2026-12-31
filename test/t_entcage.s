; entmodel.s: the mob in a monster or trial spawner, the item in a vault, the item of an ominous item spawner.
; sh build/t_entmodel/cage.sh:
;   python3 -I test/cage_ref.py > build/t_entcage/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entcage tools/t.sh entmodel assets font jmath rng pack model item nbt json
; Every row draws the thing twice: as an entity at the camera (what the other tests check) and where it is shown. The
; matrix between the two comes from Horizon's formulas. trial.s, entsave.s and entity.s stand aside
.include "test.inc"
.include "parity.inc"
.set DISPLAY_DEFS_ONLY, 1
.include "../display.s"
.set CAP, 2048
.set NV_PTR, 0                          ; nbt.s
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_SIZE, 48
.set K_SPAWNER, 0
.set K_VAULT, 1
.set K_HANGING, 2
.set F_BABY, 0
.set F_CHARGED, 1
.set F_EYES, 2                          ; these are bright
.set HBITS, EN_DATA0+8                  ; HDF_* of hostile.s, 1 a charged creeper
.set OI_AGE, EN_EXTRA+8                 ; trial.s
.set POOL, 512
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,plain,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,pool,EN_SIZE*POOL,4
.zerofill __DATA,__bss,lvl,LVL_SIZE*2,4
.zerofill __DATA,__bss,be,256,4
.zerofill __DATA,__bss,eo,32,4
.zerofill __DATA,__bss,nw,32,3
.zerofill __DATA,__bss,stack,SK_SIZE,3
.zerofill __DATA,__bss,shown,40,3       ; type, length, payload, d0, d1
.zerofill __DATA,__bss,size,16,3        ; w, h, flags of the next mob
.zerofill __DATA,__bss,made,4,2
.zerofill __DATA,__bss,gone,4,2
.zerofill __DATA,__bss,bad,4,2          ; what a summons got that it should not
.zerofill __DATA,__bss,worst,4,2
.macro ROW kind, what, count, flags, w, h, o, s, part, x, y, z, m:vararg
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "minecraft:\what"
    .section __DATA,__const
    .quad Ls\@
    .long \kind, \count, \flags, 0
    .double \o, \s, \x, \y, \z
    .float \w, \h, \part, 0
    .float \m
.endm
.set RW_KIND, 8
.set RW_COUNT, 12
.set RW_FLAGS, 16
.set RW_SPIN, 24
.set RW_AT, 40
.set RW_W, 64
.set RW_PART, 72
.set RW_M, 80
.set RW_SIZE, 144
.section __DATA,__const
.p2align 3
.include "build/t_entcage/rows.inc"
.section __TEXT,__const
.p2align 3
cam: .double 0.25, 66.5, -4.5
emc: .float 0, 0, 12, 7                 ; MC_SKY, MC_BLOCK
    .long 0
eps: .float 0.00002
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    mov w0, #0xF0
    ret
; every display is a stone at 0, 64, 0 (display.s)
FN _disp_shown
    stp x19, x30, [sp, #-16]!
    mov x19, x1
    mov x0, x1
    mov x1, #DSH_SIZE
    bl _bzero
    fmov s0, #1.0
    str s0, [x19, #DSH_MX]
    str s0, [x19, #DSH_MX+20]
    str s0, [x19, #DSH_MX+40]
    str s0, [x19, #DSH_MX+60]
    str s0, [x19, #DSH_RANGE]
    mov x9, #0x4050000000000000
    str x9, [x19, #DSH_POS+8]
    mov w9, #-1
    str w9, [x19, #DSH_BRIGHT]
    str w9, [x19, #DSH_GLOW]
    mov w9, #DK_BLOCK
    str w9, [x19, #DSH_KIND]
    CSTR x0, "minecraft:stone"
    bl _st_find
    str w0, [x19, #DSH_STATE]
    mov w0, #1
    str w0, [x19, #DSH_FINITE]
    ldp x19, x30, [sp], #16
    ret
FN _trial_shown
    ADR x9, shown
    ldp w0, w2, [x9]
    ldr x1, [x9, #8]
    ldp d0, d1, [x9, #16]
    ret
FN _trial_vault_item
    ADR x9, stack
    ldr w10, [x9, #SK_COUNT]
    cmp w10, #0
    csel x0, x9, xzr, gt
    ADR x9, shown
    ldp d0, d1, [x9, #16]
    fcvt s0, d0
    fcvt s1, d1
    ret
FN _ent_by_id
    ADR x9, pool
    sub w10, w0, #1000
    cmp w10, #POOL
    b.hs 1f
    mov w11, #EN_SIZE
    umaddl x9, w10, w11, x9
    ldr w10, [x9, #EN_ID]
    cmp w10, w0
    csel x0, x9, xzr, eq
    ret
1:  mov x0, #0
    ret
FN _entsave_forget
    str wzr, [x0, #EN_ID]
    ADR x9, gone
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
; the compound has no id or riders and stands at 0, 0, 0; the level is another one with entities of its own
FN _entsave_summon
    ENTER 128
    mov x19, x0
    mov x20, x1
    ADR x9, lvl
    cmp x9, x0
    b.eq 7f
    ldr x10, [x0, #LVL_ENTS]
    cbnz x10, 7f
    ldr w10, [x0, #LVL_DIM]
    cmp w10, #2
    b.ne 7f
    mov x0, sp
    mov x1, x20
    CSTR x2, "UUID"
    bl _nbtr_get
    cbnz w0, 7f
    mov x0, sp
    mov x1, x20
    CSTR x2, "Passengers"
    bl _nbtr_get
    cbnz w0, 7f
    mov x0, sp
    mov x1, x20
    CSTR x2, "Size"
    bl _nbtr_get
    cmp w0, #3
    b.ne 7f
    mov x0, sp
    mov x1, x20
    CSTR x2, "Pos"
    bl _nbtr_get
    cmp w0, #9
    b.ne 7f
    ldr w9, [sp, #NV_COUNT]
    ldr w10, [sp, #NV_ELEM]
    cmp w9, #3
    ccmp w10, #6, #0, eq
    b.ne 7f
    ldr x9, [sp, #NV_PTR]
    ldp x10, x11, [x9]
    ldr x12, [x9, #16]
    orr x10, x10, x11
    orr x10, x10, x12
    cbnz x10, 7f
    b 1f
7:  ADR x9, bad
    mov w10, #1
    str w10, [x9]
1:  ADR x9, made
    ldr w21, [x9]
    add w10, w21, #1
    str w10, [x9]
    mov x0, sp
    mov x1, x20
    CSTR x2, "id"
    bl _nbtr_get
    mov x0, sp
    add x1, sp, #48
    mov w2, #64
    bl _nbtr_str
    add x0, sp, #48
    bl _ent_find
    mov w22, w0
    mov x0, #0
    cmn w22, #1
    b.eq 9f
    mov w9, #EN_SIZE
    ADR x23, pool
    umaddl x23, w21, w9, x23
    mov x0, x23
    mov w1, w22
    bl mob
    add w9, w21, #1000
    str w9, [x23, #EN_ID]
    mov x0, x23
9:  LEAVE
; mob(x0 EN*, w1 type): one as `size` says
mob:
    ADR x9, size
    ldr d0, [x9]
    ldr w10, [x9, #8]
    str w1, [x0, #EN_TYPE]
    str d0, [x0, #EN_WIDTH]
    MOV32 w9, 0x42200000                ; 40, 10: body and head
    str w9, [x0, #EN_BODYYAW]
    str w9, [x0, #EN_PBODYYAW]
    str w9, [x0, #EN_YAW]
    str w9, [x0, #EN_PYAW]
    MOV32 w9, 0x41200000
    str w9, [x0, #EN_HEADYAW]
    str w9, [x0, #EN_PHEADYAW]
    MOV32 w9, 0x41A00000
    str w9, [x0, #EN_HEALTH]
    str w9, [x0, #EN_HEALTH+4]
    ubfx w9, w10, #F_CHARGED, #1
    str w9, [x0, #HBITS]
    mov w9, #EF2_ALIVE
    mov w11, #EF2_BABY|EF2_ALIVE
    tst w10, #1<<F_BABY
    csel w9, w9, w11, eq
    str w9, [x0, #EN_FLAGS]
    ret
; data(x0 cstr id, w1 Size): a SpawnData in nw, shown
data:
    ENTER
    mov x20, x0
    mov w21, w1
    ADR x19, nw
    mov x0, x19
    bl _nbtw_free
    mov x0, x19
    bl _nbtw_init
.macro W fn, name
    mov x0, x19
    CSTR x1, "\name"
    bl _nbtw_\fn
.endm
    W begin, custom_spawn_rules
    mov x0, x19
    bl _nbtw_end
    W begin, entity
    mov w2, #6
    mov w3, #3
    W list, Pos
    .rept 3
    mov x0, x19
    mov x1, #0
    fmov d0, #9.0
    bl _nbtw_double
    .endr
    mov x2, x20
    W string, id
    mov w2, #10
    mov w3, #1
    W list, Passengers
    CSTR x2, "minecraft:pig"
    W string, id
    mov x0, x19
    bl _nbtw_end
    mov w2, #5
    W int, UUID
    mov w2, w21
    W int, Size
    mov x0, x19
    bl _nbtw_end
    mov x0, x19
    bl _nbtw_end
    ldp x9, x10, [x19]
    ADR x11, shown
    str w10, [x11, #4]
    str x9, [x11, #8]
    LEAVE
; cage(s0 partial) -> w0 quads of the block entity in be
cage:
    stp x29, x30, [sp, #-16]!
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, be
    ADR x4, emc
    CKCALL _entm_build_be
    ldp x29, x30, [sp], #16
    ret
nextframe:
    ADR x0, eo
    b _entm_frame
; block(x0 cstr, x1 f64 at[3])
block:
    ENTER
    mov x20, x1
    bl _st_find
    ADR x9, be
    str w0, [x9, #BE_STATE]
    ADR x10, lvl
    str x10, [x9, #BE_LEVEL]
    ldp d0, d1, [x20]
    ldr d2, [x20, #16]
    fcvtzs w10, d0
    fcvtzs w11, d1
    fcvtzs w12, d2
    stp w10, w11, [x9, #BE_POS]
    str w12, [x9, #BE_POS+8]
    LEAVE
; eye(w0 1: at cam, 0: at the origin)
eye:
    ADR x9, frame
    ADR x10, cam
    ldp q0, q1, [x10]
    movi v2.2d, #0
    cbnz w0, 1f
    mov v0.16b, v2.16b
    mov v1.16b, v2.16b
1:  str q0, [x9, #FP_CAMX]
    str d1, [x9, #FP_CAMZ]
    ret
; same(w0 quads, x1 matrix) -> w0 1: each corner in verts is the one in plain, moved
same:
    lsl w9, w0, #2
    ldp q16, q17, [x1]
    ldp q18, q19, [x1, #32]
    ADR x10, plain
    ADR x11, verts
    movi v7.2d, #0
    cbz w9, 2f
1:  ldp s0, s1, [x10, #EV_X]
    ldr s2, [x10, #EV_Z]
    fmul v3.4s, v16.4s, v0.s[0]
    fmla v3.4s, v17.4s, v1.s[0]
    fmla v3.4s, v18.4s, v2.s[0]
    fadd v3.4s, v3.4s, v19.4s
    ldp s4, s5, [x11, #EV_X]
    ldr s6, [x11, #EV_Z]
    mov v4.s[1], v5.s[0]
    mov v4.s[2], v6.s[0]
    mov v3.s[3], wzr
    mov v4.s[3], wzr
    fabd v3.4s, v3.4s, v4.4s
    fmax v7.4s, v7.4s, v3.4s
    add x10, x10, #EV_SIZE
    add x11, x11, #EV_SIZE
    subs w9, w9, #1
    b.ne 1b
2:  fmaxv s0, v7.4s
    ADR x9, worst
    ldr s1, [x9]
    fmax s1, s0, s1
    str s1, [x9]
    ADR x9, eps
    ldr s1, [x9]
    fcmp s0, s1
    cset w0, ls
    ret
; lit(w0 quads, w1 light, w2 1 eyes may be bright) -> w0 1: all have that
lit:
    lsl w9, w0, #2
    ADR x10, verts
    mov w0, #1
1:  cbz w9, 2f
    ldrb w11, [x10, #EV_LIGHT]
    cmp w11, w1
    b.eq 3f
    cmp w11, #0xFF
    csel w0, w0, wzr, eq
    and w0, w0, w2
3:
    add x10, x10, #EV_SIZE
    sub w9, w9, #1
    b 1b
2:  ret

test_rows:
    ENTER 16
    ADR x19, cage_rows
    mov w28, #0
1:  ldr w20, [x19, #RW_KIND]
    bl nextframe
    ldr s8, [x19, #RW_PART]
    ADR x9, size
    ldr d0, [x19, #RW_W]
    ldr w10, [x19, #RW_FLAGS]
    str d0, [x9]
    str w10, [x9, #8]
    ldp d0, d1, [x19, #RW_SPIN]
    ADR x9, shown
    stp d0, d1, [x9, #16]
    ; as an entity, at the camera
    ADR x21, ent
    mov x0, x21
    mov x1, #EN_SIZE
    bl _bzero
    mov w9, #7
    str w9, [x21, #EN_ID]
    cbnz w20, 2f
    ldr x0, [x19]
    bl _ent_find
    mov w1, w0
    ADR x9, shown
    str w1, [x9]
    mov x0, x21
    bl mob
    b 3f
2:  CSTR x0, "minecraft:item"
    bl _ent_find
    str w0, [x21, #EN_TYPE]
    mov w9, #REF_AGE
    str w9, [x21, #EN_AGE]
    fmov s0, #1.0                       ; the phase
    str s0, [x21, #EN_DATA0+16]
    ldr x0, [x19]
    bl _item_find
    ldr w9, [x19, #RW_COUNT]
    stp w0, w9, [x21, #EN_STACK]
    ADR x10, stack
    stp w0, w9, [x10]
3:  mov w0, #0
    bl eye
    ADR x0, frame
    ADR x1, plain
    mov w2, #CAP
    mov x3, x21
    ADR x4, emc
    fmov s0, s8
    CKCALL _entm_build
    mov w22, w0
    mov w0, #1
    bl eye
    ; where it is shown
    cmp w20, #K_HANGING
    b.eq 5f
    CSTR x0, "minecraft:vault"
    cbnz w20, 4f
    ldr x0, [x19]
    mov w1, #3
    bl data
    CSTR x0, "minecraft:spawner"
    tbz w28, #0, 4f
    CSTR x0, "minecraft:trial_spawner"
4:  add x1, x19, #RW_AT
    bl block
    fmov s0, s8
    bl cage
    mov w24, #0xC7
    b 6f
5:  CSTR x0, "minecraft:ominous_item_spawner"
    bl _ent_find
    str w0, [x21, #EN_TYPE]
    str wzr, [x21, #EN_AGE]
    str wzr, [x21, #EN_DATA0+16]
    ldr d0, [x19, #RW_SPIN]             ; its age, of ours and of a server's
    fcvtzs x9, d0
    tbz w28, #0, 51f
    str x9, [x21, #OI_AGE]
    b 52f
51: str w9, [x21, #EN_AGE]
52: ldr q0, [x19, #RW_AT]
    ldr d1, [x19, #RW_AT+16]
    str q0, [x21, #EN_POS]
    str d1, [x21, #EN_POS+16]
    str q0, [x21, #EN_PREV]
    str d1, [x21, #EN_PREV+16]
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x21
    ADR x4, emc
    fmov s0, s8
    CKCALL _entm_build
    mov w24, #0xFF
6:  mov w23, w0
    cmp w0, #0
    ccmp w0, w22, #0, ne
    cset w0, eq
    CHECK "as many faces as the entity has", x28
    mov w0, w23
    add x1, x19, #RW_M
    bl same
    CHECK "where Horizon draws it", x28
    mov w0, w23
    mov w1, w24
    ldr w2, [x19, #RW_FLAGS]
    ubfx w2, w2, #F_EYES, #1
    bl lit
    CHECK "the light of its block", x28
    add w28, w28, #1
    add x19, x19, #RW_SIZE
    ADR x9, cage_rows_end
    cmp x19, x9
    b.lo 1b
    LEAVE

.macro IS text, val
    mov w9, #\val
    cmp w0, w9
    cset w0, eq
    CHECK "\text", #0
.endm
.macro NUM sym
    ADR x9, \sym
    ldr w0, [x9]
.endm
.macro ZERO sym
    ADR x9, \sym
    str wzr, [x9]
.endm
.section __TEXT,__const
.p2align 3
here: .double 1, 65, 2
far: .double 1, 65, 200
.text
test_table:
    ENTER
    CKCALL _entm_be_clear
    ZERO made
    ZERO gone
    ADR x9, size
    fmov s0, #1.0
    stp s0, s0, [x9]
    str wzr, [x9, #8]
    ADR x9, shown
    mov w10, #1
    str w10, [x9]
    CSTR x0, "minecraft:pig"
    mov w1, #1
    bl data
    CSTR x0, "minecraft:spawner"
    ADR x1, here
    bl block
    bl nextframe
    movi d0, #0
    bl cage
    mov w20, w0
    bl nextframe
    movi d0, #0
    bl cage
    cmp w0, w20
    cset w0, eq
    CHECK "the same the next frame", #0
    NUM made
    IS "made once", 1
    CSTR x0, "minecraft:pig"
    mov w1, #1
    bl data
    movi d0, #0
    bl cage
    NUM made
    IS "the same data elsewhere is no other mob", 1
    CSTR x0, "minecraft:pig"
    mov w1, #2
    bl data
    movi d0, #0
    bl cage
    NUM made
    IS "other data is another mob", 2
    NUM gone
    IS "and the first is gone", 1
    CSTR x0, "minecraft:no_such_thing"
    mov w1, #2
    bl data
    movi d0, #0
    bl cage
    IS "nothing for what is no entity", 0
    movi d0, #0
    bl cage
    NUM made
    IS "asked for once", 3
    CSTR x0, "minecraft:block_display"
    mov w1, #1
    bl data
    movi d0, #0
    bl cage
    IS "no display in a spawner", 0
    ADR x0, ent
    mov x1, #EN_SIZE
    bl _bzero
    CSTR x0, "minecraft:block_display"
    bl _ent_find
    ADR x9, ent
    str w0, [x9, #EN_TYPE]
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    ADR x4, emc
    movi d0, #0
    CKCALL _entm_build
    cmp w0, #0
    cset w0, ne
    CHECK "but outside of it", #0
    ; the world was left: its entities are gone, the table does not know
    CSTR x0, "minecraft:pig"
    mov w1, #1
    bl data
    movi d0, #0
    bl cage
    ADR x0, pool
    mov x1, #EN_SIZE*POOL
    bl _bzero
    movi d0, #0
    bl cage
    IS "one that is gone is not drawn", 0
    movi d0, #0
    bl cage
    cmp w0, w20
    cset w0, eq
    CHECK "but made again", #0
    CKCALL _entm_be_clear
    ZERO made
    ZERO gone
    ; 70 spawners in one frame: 64 have a mob, in the next one as well
    mov w22, #2
2:  bl nextframe
    mov w21, #0
    mov w23, #0
3:  ADR x9, be
    mov w10, #60
    str w10, [x9, #BE_POS+4]
    str w21, [x9, #BE_POS]
    cmp w21, #35
    b.lo 4f
    sub w10, w21, #35
    str w10, [x9, #BE_POS]
    mov w10, #61
    str w10, [x9, #BE_POS+4]
4:  movi d0, #0
    bl cage
    cmp w0, #0
    cinc w23, w23, ne
    add w21, w21, #1
    cmp w21, #70
    b.lo 3b
    mov w0, w23
    IS "as many as the table holds", 64
    subs w22, w22, #1
    b.ne 2b
    NUM made
    IS "none made twice", 64
    CKCALL _entm_be_clear
    NUM gone
    IS "all gone with the world", 64
    ; another level's spawner at the same place
    ZERO made
    CSTR x0, "minecraft:spawner"
    ADR x1, here
    bl block
    bl nextframe
    movi d0, #0
    bl cage
    ADR x9, lvl+LVL_SIZE
    ADR x10, be
    str x9, [x10, #BE_LEVEL]
    movi d0, #0
    bl cage
    NUM made
    IS "each level has its own", 2
    CKCALL _entm_be_clear
    CSTR x0, "minecraft:spawner"
    ADR x1, far
    bl block
    movi d0, #0
    bl cage
    IS "not beyond 64 blocks", 0
    ADR x9, shown
    mov w10, #-1
    str w10, [x9]
    CSTR x0, "minecraft:spawner"
    ADR x1, here
    bl block
    movi d0, #0
    bl cage
    IS "nothing in an empty one", 0
    ADR x9, stack
    str wzr, [x9, #SK_COUNT]
    CSTR x0, "minecraft:vault"
    ADR x1, here
    bl block
    movi d0, #0
    bl cage
    IS "nothing in an empty vault", 0
    NUM bad
    IS "what entsave.s was given", 0
    ; an entity after it stands where it is
    bl nextframe
    ADR x19, ent
    mov x0, x19
    mov x1, #EN_SIZE
    bl _bzero
    CSTR x0, "minecraft:ender_dragon"
    bl _ent_find
    mov w1, w0
    mov x0, x19
    bl mob
    mov w0, #0
    bl eye
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x19
    ADR x4, emc
    movi d0, #0
    CKCALL _entm_build
    ADR x0, verts
    ADR x1, plain
    mov w2, #64
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "a dragon after it is where it is", #0
    LEAVE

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
98: CSTR x0, "SKIP entcage: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    b 99f
0:  ADR x0, _model_item
    ADR x1, _model_quads
    ADR x2, _model_tint_rgb
    bl _entm_set_models
    ADR x9, lvl
    mov w10, #2
    str w10, [x9, #LVL_DIM]
    str w10, [x9, #LVL_SIZE+LVL_DIM]
    str x9, [x9, #LVL_ENTS]
    str x9, [x9, #LVL_SIZE+LVL_ENTS]
    bl test_rows
    ; the dragon as it was drawn at the camera, for the last check
    ADR x19, ent
    mov x0, x19
    mov x1, #EN_SIZE
    bl _bzero
    CSTR x0, "minecraft:ender_dragon"
    bl _ent_find
    mov w1, w0
    mov x0, x19
    bl mob
    mov w0, #0
    bl eye
    ADR x0, frame
    ADR x1, plain
    mov w2, #CAP
    mov x3, x19
    ADR x4, emc
    movi d0, #0
    CKCALL _entm_build
    mov w0, #1
    bl eye
    bl test_table
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    str d0, [sp]
    CSTR x0, "worst %g\n"
    bl _printf
    CSTR x0, "entcage"
    bl _t_done
    LEAVE
99: mov w0, #0
    LEAVE
