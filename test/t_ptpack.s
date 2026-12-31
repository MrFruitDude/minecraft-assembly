; Particles with odd resource packs (test/ptpack.py makes them), and the jar's again after them:
;   python3 test/ptpack.py && sed 's/^FN _assets_read$/FN _assets_jar_read/' src/assets.s > build/t_ptpack/assets_jar.s
;   TN=ptpack tools/t.sh particle ../test/stub_level blocks pack player jmath rng ../build/t_ptpack/assets_jar json model textures
;   python3 test/ptpack.py check
.include "test.inc"
.include "parity.inc"
.set NTYPES, 129
.set NPACK, 4
.set MAXQ, 20000
.set EACH, 60
.set MAXSPR, 768
.zerofill __DATA,__bss,po,112,4
.zerofill __DATA,__bss,quads,MAXQ*64+64,4
.zerofill __DATA,__bss,counts,8,3
.zerofill __DATA,__bss,first,24,3           ; the jar's atlas: its sum, w h, pictures
.zerofill __DATA,__bss,file,8,3
.section __DATA,__data
.p2align 3
packno: .long -1, 0                 ; none
cam: .double 0.5, 4.0, 0.5
.text
.p2align 2
; _assets_read(entry, u64 *size) as src/assets.s has it, a pack's file first
FN _assets_read
    ENTER 512
    mov x19, x0
    mov x20, x1
    ADR x9, packno
    ldr w9, [x9]
    tbnz w9, #31, 8f
    stp x9, x19, [sp, #-16]!
    add x0, sp, #16
    mov x1, #512
    CSTR x2, "build/t_ptpack/pk/%d/%s"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    CSTR x1, "rb"
    bl _fopen
    cbz x0, 8f
    mov x21, x0
    mov x1, #0
    mov w2, #2
    bl _fseek
    mov x0, x21
    bl _ftell
    mov x22, x0
    str x22, [x20]
    mov x0, x21
    bl _rewind
    add x0, x22, #1
    bl _malloc
    mov x23, x0
    strb wzr, [x0, x22]
    mov x1, #1
    mov x2, x22
    mov x3, x21
    bl _fread
    mov x0, x21
    bl _fclose
    mov x0, x23
    b 9f
8:  mov x0, x19
    mov x1, x20
    bl _assets_jar_read
9:  LEAVE

; the atlas -> x0 sum, x1 w | h << 32
sum:
    ENTER 16
    mov x0, sp
    add x1, sp, #4
    bl _pt_atlas
    ldp w1, w2, [sp]
    mul w3, w1, w2
    MOV64 x4, 0x100000001b3
    mov x5, #7
    cbz x0, 2f
1:  cbz w3, 2f
    ldr w6, [x0], #4
    eor x5, x5, x6
    mul x5, x5, x4
    sub w3, w3, #1
    b 1b
2:  mov x0, x5
    ldr x1, [sp]
    LEAVE

; one of every kind a few times over, two seconds, and every quad in every tick
live:
    ENTER
    mov w0, #0
    bl _pt_level
    mov w19, #0
1:  mov w20, #EACH/20
2:  mov w0, w19
    ADR x1, _pt_simple
    fmov d0, #1.5
    fmov d1, #6.0
    fmov d2, #1.5
    fmov d3, #0.125
    movi d4, #0
    fmov d5, #0.125
    CKCALL _pt_create
    subs w20, w20, #1
    b.ne 2b
    add w19, w19, #1
    cmp w19, #NTYPES
    b.ne 1b
    mov w21, #40
    mov w23, #0
3:  ADR x0, _stub_level
    CKCALL _pt_tick
    ADR x0, quads
    MOV32 w1, MAXQ
    ADR x2, cam
    mov x3, #0
    ADR x4, counts
    fmov s0, #30.0
    fmov s1, #-20.0
    fmov s2, #0.5
    CKCALL _pt_quads
    add w23, w23, w0
    ADR x9, quads
    mov w22, w0
    movi v2.4s, #0
    fmov v3.4s, #1.0
4:  cbz w22, 6f
    ldr w10, [x9, #12]              ; only quads of the atlas
    tbz w10, #31, 5f
    ldr q0, [x9, #48]
    fcmge v1.4s, v0.4s, v2.4s
    fcmge v4.4s, v3.4s, v0.4s
    and v1.16b, v1.16b, v4.16b
    uminv s1, v1.4s
    fmov w10, s1
    cbnz w10, 5f
    mov w0, #0
    CHECK "a picture lies in the atlas", x21
    b 6f
5:  add x9, x9, #64
    sub w22, w22, #1
    b 4b
6:  subs w21, w21, #1
    b.ne 3b
    mov w0, w23
    LEAVE

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    bl _jm_init
    bl _assets_open
    bl _model_init
    CKCALL _pt_init
    ADR x20, first
    str w0, [x20, #16]
    bl sum
    stp x0, x1, [x20]
    CSTR x0, "build/t_ptpack/out.bin"
    CSTR x1, "wb"
    bl _fopen
    ADR x9, file
    str x0, [x9]
    mov w19, #0
1:  ADR x9, packno
    str w19, [x9]
    bl live                         ; what lives when the pack changes is gone
    mov w0, #2
    bl _pt_level
    CKCALL _pt_init
    mov w21, w0
    cmp w0, #MAXSPR
    cset w0, ls
    CHECK "no more pictures than there is room for", x19
    bl _pt_count
    cmp w0, #0
    cset w0, eq
    CHECK "nothing lives after a change", x19
    mov w0, #1                      ; the option is kept: 2 lets none through
    ADR x1, _pt_simple
    movi d0, #0
    movi d1, #0
    movi d2, #0
    movi d3, #0
    movi d4, #0
    movi d5, #0
    bl _pt_add
    ADR x0, _stub_level
    bl _pt_tick
    bl _pt_count
    cmp w0, #0
    cset w0, eq
    CHECK "the option for particles stays", x19
    bl sum
    lsr x9, x1, #32
    mov w10, #16384
    cmp w9, w10
    cset w0, ls
    CHECK "the atlas is no taller than a texture may be", x19
    bl live
    mov w22, w0
    cmp w0, #0
    cset w0, ne
    CHECK "something is drawn", x19
    bl store
    add w19, w19, #1
    cmp w19, #NPACK
    b.ne 1b
    ADR x9, packno
    mov w10, #-1
    str w10, [x9]
    CKCALL _pt_init
    ldr w9, [x20, #16]
    cmp w0, w9
    cset w0, eq
    CHECK "the jar's pictures are back", x0
    bl sum
    ldp x9, x10, [x20]
    cmp x0, x9
    ccmp x1, x10, #0, eq
    cset w0, eq
    CHECK "the same atlas as at first", x0
    bl live
    ADR x9, file
    ldr x0, [x9]
    bl _fclose
    CSTR x0, "ptpack"
    bl _t_done
    LEAVE

; u32 w, h, pictures, quads; the 768 records; the pixels
store:
    ENTER 16
    mov x0, sp
    add x1, sp, #4
    bl _pt_atlas
    mov x23, x0
    stp w21, w22, [sp, #8]
    mov x0, sp
    mov x1, #16
    bl 1f
    mov w0, #5
    bl _pt_debug
    mov x1, #MAXSPR*16
    bl 1f
    ldp w9, w10, [sp]
    mul w1, w9, w10
    lsl x1, x1, #2
    mov x0, x23
    cbz x0, 2f
    bl 1f
2:  LEAVE
1:  ADR x9, file
    ldr x3, [x9]
    mov x2, #1
    b _fwrite

; the biomes' colours, the world of the player and the font are not needed here
FN _bc_tint
    mov w9, #0x4321
    add w10, w3, #1
    mul w0, w9, w10
    ret
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_chunk
    mov x0, #0
    ret
.zerofill __DATA,__common,_font_widths,256,3
.globl _font_widths
; what player.s wants of modules this test does not link: no piston moves
.zerofill __DATA,__common,_blk_npistons,4,2
.globl _blk_npistons
.zerofill __DATA,__common,_lvl_main,LVL_SIZE,4
.globl _lvl_main
FN _blk_pistonboxes
    mov w0, #0
    ret
