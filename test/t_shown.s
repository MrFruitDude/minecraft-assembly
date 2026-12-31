; Test of the item that saved the player (_entm_build_shown): build/t_shown/cases.bin of test/shown_ref.py, the quads go to out.bin.
;   python3 test/shown_ref.py make; TN=shown tools/t.sh entmodel assets font jmath rng pack model item nbt json; python3 test/shown_ref.py
.include "test.inc"
.include "parity.inc"
.set CAP, 512
.set C_T, 0                         ; f32 how far, where it flies, aspect
.set C_BOB, 16                      ; f32[16] each
.set C_VIEW, 80
.set C_SIZE, 144
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,verts,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,mtx,64,4
.zerofill __DATA,__bss,out,64*(16+CAP*4*16),4
.text
FN _main
    ENTER 32
    bl _jm_init
    mov w0, #60
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _model_init
    bl _entm_init
    GOT x0, _model_item
    GOT x1, _model_quads
    GOT x2, _model_tint_rgb
    bl _entm_set_models
    CSTR x0, "minecraft:totem_of_undying"
    bl _item_find
    ADR x9, sk
    mov w10, #1
    stp w0, w10, [x9]
    CSTR x0, "build/t_shown/cases.bin"
    mov x1, sp
    bl _rt_read_file
    mov x20, x0
    ldr x21, [sp]
    cmp x0, #0
    cset x0, ne
    CHECK "cases", #0
    ADR x22, out
    ADR x9, frame                   ; far from the origin
    MOV32 w10, 123456
    scvtf d0, w10
    fneg d1, d0
    stp d0, d0, [x9, #FP_CAMX]
    str d1, [x9, #FP_CAMZ]
2:  subs x21, x21, #C_SIZE
    b.lo 5f
    ADR x0, mtx
    add x1, x20, #C_BOB
    add x2, x20, #C_VIEW
    ldr s0, [x20, #C_T+12]
    fmov s2, #30.0
    fadd s2, s2, s2
    MOV32 w9, 0x44c00000
    fmov s1, w9
    CKCALL _entm_hand_view
    ADR x0, frame
    ADR x1, verts
    mov w2, #CAP
    ADR x3, sk
    ldp s0, s1, [x20, #C_T]
    ldr s2, [x20, #C_T+8]
    CKCALL _entm_build_shown
    mov w23, w0
    cmp w0, #6
    cset w0, hs
    CHECK "quads", x21
    str w23, [x22], #16
    ADR x9, verts
    lsl w10, w23, #2
3:  cbz w10, 4f
    ldr q0, [x9]
    ldr w11, [x9, #EV_COLOR]
    mov v0.s[3], w11
    str q0, [x22], #16
    add x9, x9, #EV_SIZE
    sub w10, w10, #1
    b 3b
4:  add x20, x20, #C_SIZE
    b 2b
5:  CSTR x0, "build/t_shown/out.bin"
    ADR x1, out
    sub x2, x22, x1
    bl _rt_write_file
99: CSTR x0, "shown"
    bl _t_done
    LEAVE
