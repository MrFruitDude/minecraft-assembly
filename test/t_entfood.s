; entmodel.s: the food on a campfire, the items on a shelf, what sticks out of brushed sand and gravel, dropped items with special models, the moving wind of breezes and
; wind charges. sh build/t_entmodel/food.sh:
;   python3 -I test/entfood_ref.py rows > build/t_entfood/rows.inc
;   MCASM_MINECRAFT_DIR=... TN=entfood tools/t.sh entmodel assets font jmath rng pack model item nbt gui text json
;   python3 -I test/entfood_ref.py check build/t_entfood/out.bin
; Every row is drawn twice, plain (the item as a display at the origin with the same context, or the thing at age 0) and as it
; is meant to be; both go to out.bin, and the Python side, which has Horizon's formulas, says whether they fit.
.include "test.inc"
.include "parity.inc"
.include "needle.inc"
.set DISPLAY_DEFS_ONLY, 1
.include "../display.s"
.set CAP, 4096
.set K_BLOCK, 0
.set K_DROP, 1
.set K_AGE, 2
.set K_BRUSH, 3                      ; slot = the brushed side or -1, align = its item is saved
.set FOOD, 0
.macro ROW kind, name, item, ctx, slot, count, align, nitems, x, y, z, age
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "\name"
Li\@: .asciz "\item"
    .section __DATA,__const
    .quad Ls\@, Li\@
    .long \kind, \ctx, \slot, \count, \align, \nitems, \x, \y, \z, \age
.endm
.set SAND0, 12                      ; bytes of sand0 and sand1
.set SAND1, 14
.set RW_ITEM, 8
.set RW_KIND, 16
.set RW_CTX, 20
.set RW_SLOT, 24
.set RW_COUNT, 28
.set RW_ALIGN, 32
.set RW_NITEMS, 36
.set RW_AT, 40
.set RW_AGE, 52
.set RW_SIZE, 56
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,plain,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,want,DSH_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE*2,4
.zerofill __DATA,__bss,be,BE_ITEMS+8*SK_SIZE,4
.zerofill __DATA,__bss,eo,32,4
.zerofill __DATA,__bss,sand,256,3               ; its saved data
.zerofill __DATA,__bss,side,8,2                 ; _bg_hitdir's answer, 1 = light by place
.zerofill __DATA,__bss,head,48,3                ; plain, drawn, asked with an owner, yaw, f64[3] its place, row
.section __DATA,__const
.p2align 3
.include "build/t_entfood/rows.inc"
raw:    .quad raw_e - raw - 8
    .byte 1, 0, 21
    .ascii "align_items_to_bottom"
    .byte 1, 0
raw_e:
sand0: .byte 10, 0, 4
    .ascii "item"
    .byte 8, 0, 2
    .ascii "id"
sand1: .byte 3, 0, 5
    .ascii "count"
    .byte 0, 0, 0, 1, 0, 0
.section __TEXT,__const
.p2align 3
cam: .double 0.25, 66.5, -4.5
emc: .float 0, 0, 12, 7
    .long 0
one: .float 1, 0, 0, 0,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    ADR x9, side
    ldr w9, [x9, #4]
    cbz w9, 1f
    add w0, w0, w0, lsl #1          ; 3x + 5y + 7z
    add w1, w1, w1, lsl #2
    lsl w9, w2, #3
    sub w2, w9, w2
    add w0, w0, w1
    add w0, w0, w2
    and w0, w0, #0xff
    ret
1:  mov w0, #0xF0
    ret
FN _bg_hitdir
    ADR x9, side
    ldr w0, [x9]
    ret
; saved(x0 item id): `sand` = {item: {id, count: 1}}
saved:
    ENTER
    mov x19, x0
    bl _strlen
    mov x20, x0
    ADR x21, sand
    add x0, x21, #8
    ADR x1, sand0
    mov x2, #SAND0
    bl _memcpy
    add x22, x21, #8+SAND0
    strb wzr, [x22], #1
    strb w20, [x22], #1
    mov x0, x22
    mov x1, x19
    mov x2, x20
    bl _memcpy
    add x22, x22, x20
    mov x0, x22
    ADR x1, sand1
    mov x2, #SAND1
    bl _memcpy
    add x22, x22, #SAND1
    sub x22, x22, x21
    sub x22, x22, #8
    str x22, [x21]
    LEAVE
FN _disp_shown
    ADR x9, want
    mov x10, #DSH_SIZE
1:  ldr q0, [x9], #16
    str q0, [x1], #16
    subs x10, x10, #16
    b.gt 1b
    mov w0, #1
    ret
; asked(const SK*): whose needles the item gets
asked:
    ADR x9, _gui_world
    ldr x9, [x9, #NE_OWNER]
    cbz x9, 1f
    ADR x10, head
    mov w11, #1
    str w11, [x10, #8]
    ldr w11, [x9, #OW_YAW]
    str w11, [x10, #12]
    ldp q0, q1, [x9]
    str q0, [x10, #16]
    str d1, [x10, #32]
1:  mov x0, #0
    mov w1, #0
    ret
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
; entity(x0 EV *to, w1 age) -> w0 quads of `ent`
entity:
    ENTER
    mov x20, x0
    ADR x21, ent
    str w1, [x21, #EN_AGE]
    ADR x0, eo
    CKCALL _entm_frame
    ADR x0, frame
    mov x1, x20
    mov w2, #CAP
    mov x3, x21
    ADR x4, emc
    movi d0, #0
    CKCALL _entm_build
    LEAVE
; make(x0 type's name): `ent` anew
make:
    ENTER
    bl _ent_find
    mov w20, w0
    ADR x19, ent
    mov x0, x19
    mov x1, #EN_SIZE
    bl _bzero
    mov w9, #7
    stp w20, w9, [sp, #-16]!
    str w20, [x19, #EN_TYPE]
    str w9, [x19, #EN_ID]
    add sp, sp, #16
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    MOV32 w9, 0x41A00000
    stp w9, w9, [x19, #EN_HEALTH]
    MOV32 w9, 0x3F000000
    stp w9, w9, [x19, #EN_WIDTH]
    LEAVE

rows:
    ENTER 16
    ADR x19, food_rows
    mov w28, #0
1:  ADR x25, head
    stp xzr, xzr, [x25]
    stp xzr, xzr, [x25, #16]
    stp x28, xzr, [x25, #32]
    str w28, [x25, #40]
    ADR x9, side
    mov w10, #-1
    stp w10, wzr, [x9]
    mov w0, #0
    bl eye
    ldr w9, [x19, #RW_KIND]
    cmp w9, #K_AGE
    b.eq 3f
    ldr x0, [x19, #RW_ITEM]
    bl _item_find
    mov w23, w0
    cmp w0, #0
    cset w0, gt
    CHECK "the item is there", x28
    ldr w9, [x19, #RW_KIND]
    cmp w9, #K_DROP
    b.eq 2f
    ; the item as a display
    CSTR x0, "minecraft:item_display"
    bl make
    ADR x9, ent
    mov w10, #1
    stp w23, w10, [x9, #EN_STACK]
    ADR x0, want
    mov x1, #DSH_SIZE
    bl _bzero
    ADR x9, want
    ADR x10, one
    ldp q0, q1, [x10]
    ldp q2, q3, [x10, #32]
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    mov w10, #-1
    str w10, [x9, #DSH_BRIGHT]
    str w10, [x9, #DSH_GLOW]
    fmov s0, #1.0
    str s0, [x9, #DSH_RANGE]
    mov w10, #DK_ITEM
    str w10, [x9, #DSH_KIND]
    mov w10, #1
    str w10, [x9, #DSH_FINITE]
    ldr w10, [x19, #RW_CTX]
    str w10, [x9, #DSH_CTX]
    ADR x0, plain
    mov w1, #0
    bl entity
    str w0, [x25]
    ; where it lies
    ADR x24, be
    mov x0, x24
    mov x1, #BE_ITEMS+8*SK_SIZE
    bl _bzero
    ldr x0, [x19]
    bl _st_find
    str w0, [x24, #BE_STATE]
    cmp w0, #0
    cset w0, gt
    CHECK "the block is there", x28
    ADR x9, lvl
    str x9, [x24, #BE_LEVEL]
    ldr d0, [x19, #RW_AT]
    ldr w9, [x19, #RW_AT+8]
    str d0, [x24, #BE_POS]
    str w9, [x24, #BE_POS+8]
    ldr w9, [x19, #RW_KIND]
    cmp w9, #K_BRUSH
    b.ne 6f
    ldr w9, [x19, #RW_SLOT]
    mov w10, #1
    ADR x11, side
    stp w9, w10, [x11]
    ldr w9, [x19, #RW_ALIGN]
    cbz w9, 7f
    ldr x0, [x19, #RW_ITEM]
    bl saved
    ADR x9, sand
    str x9, [x24, #BE_RAW]
    b 7f
6:  ldr w9, [x19, #RW_NITEMS]
    str w9, [x24, #BE_NITEMS]
    ldr w9, [x19, #RW_SLOT]
    mov w10, #SK_SIZE
    umaddl x9, w9, w10, x24
    ldr w10, [x19, #RW_COUNT]
    add x9, x9, #BE_ITEMS
    stp w23, w10, [x9]
    ldr w9, [x19, #RW_ALIGN]
    ADR x10, raw
    cmp w9, #0
    csel x10, x10, xzr, ne
    str x10, [x24, #BE_RAW]
7:
    str wzr, [x25, #8]
    mov w0, #1
    bl eye
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    mov x3, x24
    ADR x4, emc
    movi d0, #0
    CKCALL _entm_build_be
    b 5f
2:  CSTR x0, "minecraft:item"
    bl make
    ADR x9, ent
    ldr w10, [x19, #RW_COUNT]
    stp w23, w10, [x9, #EN_STACK]
    fmov s0, #1.0                       ; the phase
    str s0, [x9, #EN_DATA0+16]
    b 4f
3:  ldr x0, [x19]
    bl make
    ADR x0, plain
    mov w1, #0
    bl entity
    str w0, [x25]
4:  ADR x0, verts
    ldr w1, [x19, #RW_AGE]
    bl entity
5:  str w0, [x25, #4]
    mov x0, x25
    mov x1, #1
    mov x2, #48
    mov x3, x27
    bl _fwrite
    ldr w2, [x25]
    lsl x2, x2, #7
    ADR x0, plain
    mov x1, #1
    mov x3, x27
    bl _fwrite
    ldr w2, [x25, #4]
    lsl x2, x2, #7
    ADR x0, verts
    mov x1, #1
    mov x3, x27
    bl _fwrite
    add w28, w28, #1
    add x19, x19, #RW_SIZE
    ADR x9, food_rows_end
    cmp x19, x9
    b.lo 1b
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
98: CSTR x0, "SKIP entfood: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    b 99f
0:  ADR x0, _model_item
    ADR x1, _model_quads
    ADR x2, _model_tint_rgb
    bl _entm_set_models
    ADR x0, asked
    bl _entm_set_query
    CSTR x0, "build/t_entfood/out.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x27, x0
    bl rows
    mov x0, x27
    bl _fclose
    CSTR x0, "entfood"
    bl _t_done
    LEAVE
99: mov w0, #0
    LEAVE
