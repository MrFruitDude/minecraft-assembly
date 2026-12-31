; entmodel.s: trims and dyes of worn armour. sh build/t_entmodel/trim.sh: python3 test/trim_ref.py make; this; ... check
.include "test.inc"
.include "parity.inc"
.set CAP, 1024
.zerofill __DATA,__bss,frame,512,4
.zerofill __DATA,__bss,verts,CAP*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,emc,20,4
.zerofill __DATA,__bss,eo,24,4
.zerofill __DATA,__bss,file,8,3
.zerofill __DATA,__bss,nw,64,3
.zerofill __DATA,__bss,nv,48,3
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEY, 32
.section __TEXT,__const
.p2align 3
.include "build/t_enttrim/rows.inc"     ; asciz type, item, components; long equipment slot, EN_FLAGS
rows_end:
.text
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_light
    mov w0, #0xF0
    ret
.p2align 2
query:                                  ; w1 1 = it shines
    ENTER 48
    CSTR x1, "minecraft:enchantment_glint_override"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #0
    cset w1, ne
    ADR x0, emc
    LEAVE
put:                                    ; (x0 bytes, x1 how many)
    mov x2, x1
    mov x1, #1
    ADR x3, file
    ldr x3, [x3]
    b _fwrite
up_fn:                                  ; u32 1, page, x, y, w, h, the pixels
    ENTER 32
    mov w9, #1
    stp w9, w0, [sp]
    stp w1, w2, [sp, #8]
    stp w3, w4, [sp, #16]
    mov x19, x5
    umull x20, w3, w4
    mov x0, sp
    mov x1, #24
    bl put
    mov x0, x19
    lsl x1, x20, #2
    bl put
    LEAVE
next:                                   ; x24 past a text
1:  ldrb w9, [x24], #1
    cbnz w9, 1b
    ret

FN _main
    ENTER 32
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
0:  ADR x0, query
    bl _entm_set_query
    CSTR x0, "build/t_enttrim/out.bin"
    CSTR x1, "wb"
    bl _fopen
    ADR x9, file
    str x0, [x9]
    ADR x9, frame
    fmov d0, #4.0
    str d0, [x9, #FP_CAMZ]
    ADR x19, ent
    MOV32 w9, 0x3FE66666            ; 1.8
    str w9, [x19, #EN_HEIGHT]
    ADR x24, rows
    mov w26, #0
1:  mov x0, x24
    bl _ent_find
    str w0, [x19, #EN_TYPE]
    bl next
    mov x21, x24
    bl next
    mov x22, x24
    bl next
    add x24, x24, #3
    and x24, x24, #~3
    ldr w9, [x24], #4
    ldr w10, [x24], #4
    str w10, [x19, #EN_FLAGS]
    add x23, x19, #EN_EQUIP
    add x23, x23, x9, lsl #5
    mov x0, x21
    bl _item_find
    mov w9, #1
    stp w0, w9, [x23, #SK_ITEM]
    cmp w0, #0
    cset w0, ne
    CHECK "there is that item", x26
    ADR x0, nw
    bl _nbtw_init
    mov x0, x22
    ADR x1, nw
    bl _snbt_comps
    CHECK "its components", x26
    ADR x9, nw
    ldr x0, [x9]
    ldr w1, [x9, #8]
    mov x2, x1
    mov x1, x0
    ADR x0, nv
    bl _nbtr_root
    CHECK "read back", x26
    mov x0, x23
    ADR x1, nv
    CKCALL _item_comp_set
    mov w27, #2                     ; the second time nothing is new
2:  ADR x0, eo
    bl _entm_frame
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, ent
    ADR x4, emc
    fmov s0, #0.5
    CKCALL _entm_build
    mov w28, w0
    cmp w27, #1
    b.eq 3f
    ADR x0, up_fn
    bl _entm_uploads
3:  subs w27, w27, #1
    b.ne 2b
    mov w9, #2                      ; u32 2, row, quads, then those
    stp w9, w26, [sp]
    str w28, [sp, #8]
    mov x0, sp
    mov x1, #12
    bl put
    ADR x0, verts
    ubfiz x1, x28, #7, #20
    bl put
    stp xzr, xzr, [x23]
    stp xzr, xzr, [x23, #16]
    add w26, w26, #1
    ADR x9, rows_end
    cmp x24, x9
    b.lo 1b
    ADR x9, file
    ldr x0, [x9]
    bl _fclose
99: CSTR x0, "enttrim"
    bl _t_done
    LEAVE
