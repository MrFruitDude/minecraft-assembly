; Particles. Every type is made and ticked in five places of a small world; each state goes to
; build/t_particle/dump.bin, which test/particle_ref.py compares bit by bit with a second implementation:
;   tools/t.sh particle <deps> && uv run --no-project --with pillow --with numpy python3 test/particle_ref.py
.include "test.inc"
.include "parity.inc"
.set NTYPES, 129
.set NSCEN, 5
.set P_BYTES, 256
.set LRBYTES, 128
; numbers of src/particle.s
.set T_FLAME, 8
.set T_CLOUD, 82
.set T_CRIT, 50
.set T_TOTEM_OF_UNDYING, 67
.set T_EXPLOSION_EMITTER, 62
.set T_EXPLOSION, 61

.section __DATA,__const
.p2align 3
centres:                            ; of the scenarios
    .double 3.3, 2.2, 3.7
    .double -5.3, 1.7, -4.6
    .double 12.4, 2.3, 12.6
    .double -12.4, 3.2, 12.6
    .double -5.3, 1.6, -4.6
vels:
    .double 0.0, 0.0, 0.0
    .double 0.1, 0.2, -0.3
    .double -0.25, 0.0, 0.05
    .double 0.02, -0.4, 0.0
offs: .double 0.17, 0.11, -0.13
angles: .single 37.5, -20.0, 0.3, 0.0
po_even:
    .single 0.3, 0.6, 0.9, 0.8, 0.6, 0.9, 0.2, 0.4
    .long 7, 5, 0x80C040, 2
    .short 7, 9, 0, 0, 0, 0, 0, 0
    .double 0.0, 0.0, 0.0
    .long 25, 2
    .single 1.5
    .long 0, 0, 0
po_odd:
    .single 0.3, 0.6, 0.9, 0.8, 1.7, 0.9, 0.2, 0.4
    .long 7, 5, 0x80C040, 2
    .short 7, 9, 0, 0, 0, 0, 0, 0
    .double 0.0, 0.0, 0.0
    .long 25, 2
    .single 1.5
    .long 0, 0, 0

.p2align 4
vp:                                 ; seen with yaw 37.5 and pitch -20, reversed depth from 0.05
    .single -0.595015005, 0.249850405, 0, -0.572048623, 0, 1.12763114, 0, 0.342020143, -0.456571072, -0.325611388, 0, 0.74550828, 0, 0, 0.05, 0
.zerofill __DATA,__bss,po,112,4
.zerofill __DATA,__bss,quads,4096*64,4
.zerofill __DATA,__bss,counts,8,3
.zerofill __DATA,__bss,t_cam,24,3
.zerofill __DATA,__bss,t_eye,24,3
.zerofill __DATA,__bss,t_feet,24,3
.zerofill __DATA,__bss,file,8,3
.zerofill __DATA,__bss,word,16,3
.text

; fills x0-x5 (inclusive) with the state w6
box:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w6
1:  mov w26, w20
2:  mov w27, w21
3:  ADR x0, _stub_level
    mov w1, w19
    mov w2, w26
    mov w3, w27
    mov w4, w25
    mov w5, #0
    bl _lvl_set
    add w27, w27, #1
    cmp w27, w24
    b.le 3b
    add w26, w26, #1
    cmp w26, w23
    b.le 2b
    add w19, w19, #1
    cmp w19, w22
    b.le 1b
    LEAVE
.macro BOX a, b, c, d, e, f, name
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov w6, w0
    mov w0, #\a
    mov w1, #\b
    mov w2, #\c
    mov w3, #\d
    mov w4, #\e
    mov w5, #\f
    bl box
.endm

put:                                ; x0 bytes, x1 how many
    stp x29, x30, [sp, #-16]!
    mov x2, #1
    ADR x3, file
    ldr x3, [x3]
    bl _fwrite
    ldp x29, x30, [sp], #16
    ret
dump:                               ; the living
    ENTER
    mov w0, #0
    bl _pt_debug
    ldr w20, [x0, #164]
    ADR x0, word
    str w20, [x0]
    mov x1, #4
    bl put
    mov w0, #1
    bl _pt_debug
    mov x21, x0
    mov w0, #2
    bl _pt_debug
    mov x22, x0
1:  cbz w20, 2f
    ldrh w9, [x22], #2
    add x0, x21, x9, lsl #8
    mov x1, #P_BYTES
    bl put
    sub w20, w20, #1
    b 1b
2:  LEAVE

dumpq:                              ; what is drawn of the living, without and with the view's edges
    ENTER
    mov x19, #0
1:  ADR x0, quads
    mov w1, #4096
    ADR x2, t_cam
    mov x3, x19
    ADR x4, counts
    ADR x9, angles
    ldp s0, s1, [x9]
    ldr s2, [x9, #8]
    CKCALL _pt_quads
    mov w20, w0
    ADR x0, counts
    mov x1, #8
    bl put
    ADR x0, quads
    lsl x1, x20, #6
    cbz x1, 2f
    bl put
2:  cbnz x19, 3f
    ADR x19, vp
    b 1b
3:  LEAVE

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cmp w0, #0
    cset w0, eq
    CHECK "pack", #0
    bl _jm_init
    bl _assets_open
    cmp w0, #0
    cset w0, eq
    CHECK "jar", #0
    bl _model_init
    CKCALL _pt_init
    mov w19, w0
    cmp w0, #303
    cset w0, eq
    CHECK "303 pictures", x19
    CSTR x0, "build/t_particle/dump.bin"
    CSTR x1, "wb"
    bl _fopen
    ADR x9, file
    str x0, [x9]
    ; the atlas and the tables first
    ADR x0, word
    add x1, x0, #4
    bl _pt_atlas
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "atlas", #0
    ADR x0, word
    ldp w20, w21, [x0]
    mov x1, #8
    bl put
    mul w9, w20, w21
    lsl x1, x9, #2
    mov x0, x19
    bl put
    mov w0, #3
    bl _pt_debug
    mov x1, #NTYPES*4
    bl put
    mov w0, #4
    bl _pt_debug
    mov x1, #2048
    bl put
    mov w0, #5
    bl _pt_debug
    mov x1, #303*16
    bl put

    bl _stub_reset
    BOX -20, 0, -20, 20, 0, 20, stone
    BOX -8, 1, -8, -3, 1, -2, "stone_slab[type=bottom]"
    BOX -7, 1, -8, -7, 3, -2, stone
    BOX 10, 1, 10, 14, 5, 14, water
    BOX -14, 1, 10, -10, 1, 14, lava
    mov w19, #0                     ; type
1:  mov w20, #0                     ; scenario
2:  bl scenario
    add w20, w20, #1
    cmp w20, #NSCEN
    b.ne 2b
    add w19, w19, #1
    cmp w19, #NTYPES
    b.ne 1b
    bl _pt_clear
    bl extras
    ADR x9, file
    ldr x0, [x9]
    bl _fclose
    CSTR x0, "particle"
    bl _t_done
    LEAVE

scenario:                           ; w19 type, w20 scenario
    ENTER
    bl _pt_clear
    mov w9, #10
    madd w21, w19, w9, w20
    add x0, x21, #1000
    add x1, x21, #2000
    add x2, x21, #3000
    add x3, x21, #4000
    bl _pt_seed
    mov w0, #0
    subs w9, w20, #2
    csel w0, w9, w0, gt
    bl _pt_level
    ADR x9, centres
    mov w10, #24
    umaddl x22, w20, w10, x9
    ldp d8, d9, [x22]
    ldr d10, [x22, #16]
    ADR x0, t_cam
    fmov d1, #1.0
    fadd d2, d9, d1
    fmov d1, #5.0
    fadd d3, d10, d1
    stp d8, d2, [x0]
    str d3, [x0, #16]
    ADR x1, t_eye
    fmov d1, #1.0
    fadd d2, d8, d1
    fadd d3, d9, d1
    fadd d4, d10, d1
    stp d2, d3, [x1]
    str d4, [x1, #16]
    tst w20, #1
    csel x1, x1, xzr, ne
    ADR x2, t_feet
    fmov d1, #0.5
    fadd d2, d8, d1
    fsub d3, d9, d1
    fmov d1, #0.25
    fadd d4, d10, d1
    stp d2, d3, [x2]
    str d4, [x2, #16]
    fmov d0, #0.125
    bl _pt_view
    ADR x23, po
    ADR x1, po_even
    ADR x2, po_odd
    tst w20, #1
    csel x1, x2, x1, ne
    mov x0, x23
    mov x2, #112
    bl _memcpy
    fmov d1, #2.0
    fadd d2, d8, d1
    fmov d1, #3.0
    fadd d3, d9, d1
    fmov d1, #1.0
    fsub d4, d10, d1
    stp d2, d3, [x23, #64]
    str d4, [x23, #80]
    mov w24, #0
3:  ADR x9, offs
    scvtf d16, w24
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmul d0, d0, d16
    fmul d1, d1, d16
    fmul d2, d2, d16
    fadd d0, d8, d0
    fadd d1, d9, d1
    fadd d2, d10, d2
    ADR x9, vels
    mov w10, #24
    umaddl x9, w24, w10, x9
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    mov w0, w19
    mov x1, x23
    cmp w24, #1
    b.hi 4f
    lsl w2, w24, #1
    CKCALL _pt_add_with
    b 5f
4:  CKCALL _pt_create
5:  add w24, w24, #1
    cmp w24, #4
    b.ne 3b
    mov w24, #1
6:  ADR x0, _stub_level
    CKCALL _pt_tick
    cmp w24, #24
    b.ls 61f
    mov w9, #13
    udiv w10, w24, w9
    msub w10, w10, w9, w24
    cbnz w10, 62f
61: bl dump
    mov w9, #7
    udiv w10, w24, w9
    msub w10, w10, w9, w24
    cmp w10, #2
    b.ne 62f
    bl dumpq
62: add w24, w24, #1
    cmp w24, #340
    b.ls 6b
    mov w0, #0
    bl _pt_debug
    mov x1, #LRBYTES
    bl put
    LEAVE

; Trackers, explosions and fireworks. Dumped like the scenarios, every w20-th tick of w21.
run:                                ; w19 seed, w20, w21
    ENTER
    mov w24, #1
1:  ADR x0, _stub_level
    CKCALL _pt_tick
    udiv w10, w24, w20
    msub w10, w10, w20, w24
    cbnz w10, 2f
    bl dump
2:  add w24, w24, #1
    cmp w24, w21
    b.ls 1b
    mov w0, #0
    bl _pt_debug
    mov x1, #LRBYTES
    bl put
    LEAVE
fresh:                              ; w0 seed: an empty engine, everything on, the camera near the first centre
    ENTER
    mov w19, w0
    bl _pt_clear
    mov w0, w19
    add w1, w19, #1
    add w2, w19, #2
    add w3, w19, #3
    bl _pt_seed
    mov w0, #0
    bl _pt_level
    ADR x0, centres
    mov x1, #0
    mov x2, #0
    bl _pt_view
    LEAVE
.section __DATA,__const
.p2align 3
nums: .double 3.3, 2.2, 3.7, -5.3, 2.7, -4.6, 0.6, 1.8, 0.1, 0.3, -0.2
bps:
    .long T_FLAME
    .single 0.7, 1.5
    .long 3
    .long T_CLOUD
    .single 1.1, 0.5
    .long 2
.p2align 3
fxs:                                ; small ball, large ball, star, creeper, burst
    .byte 0, 1, 0, 3, 2, 0, 0, 0
    .long 0xFF8000, 0x3366FF, 0x20C040
    .zero 52
    .long 0xFFFFFF, 0x801020
    .zero 56
    .byte 1, 0, 1, 1, 0, 0, 0, 0
    .long 0xE0E010
    .zero 124
    .byte 2, 0, 0, 2, 1, 0, 0, 0
    .long 0x10E0E0, 0x123456
    .zero 56
    .long 0x00FF00
    .zero 60
    .byte 3, 1, 1, 0, 0, 0, 0, 0
    .zero 128
    .byte 4, 0, 0, 2, 2, 0, 0, 0
    .long 0xE000E0, 0x223344
    .zero 56
    .long 0xFFFF00, 0x0000FF
    .zero 56
.text
.p2align 2
extras:
    ENTER
    ADR x25, nums
    ; hits and a totem
    mov w0, #9001
    bl fresh
    ldp d0, d1, [x25]
    ldp d2, d5, [x25, #16]
    ldp d3, d4, [x25, #48]
    mov w0, #T_CRIT
    mov x1, #0
    mov w2, #-1
    mov w3, #3
    CKCALL _pt_tracking
    ldp d0, d1, [x25, #24]
    ldr d2, [x25, #40]
    ldp d3, d4, [x25, #48]
    mov w0, #T_TOTEM_OF_UNDYING
    mov x1, #0
    mov w2, #-1
    mov w3, #30
    CKCALL _pt_tracking
    mov w20, #1
    mov w21, #40
    bl run
    ; two explosions in one tick, over the 512
    mov w0, #9101
    bl fresh
    ldp d0, d1, [x25]
    ldr d2, [x25, #16]
    fmov s3, #4.0
    mov w0, #T_EXPLOSION_EMITTER
    mov x1, #0
    mov w2, #100
    mov x3, #0
    mov w4, #0
    CKCALL _pt_explosion
    ldp d0, d1, [x25, #24]
    ldr d2, [x25, #40]
    fmov s3, #6.0
    mov w0, #T_EXPLOSION
    mov x1, #0
    mov w2, #500
    ADR x3, bps
    mov w4, #2
    CKCALL _pt_explosion
    mov w20, #3
    mov w21, #45
    bl run
    ; one firework of each shape, one of all, one of none
    mov w26, #0
1:  mov w0, #9200
    add w0, w0, w26, lsl #2
    bl fresh
    ADR x0, fxs
    mov w1, #1
    cmp w26, #5
    b.hi 2f
    mov w9, #136
    mov w1, #5
    b.eq 3f
    umaddl x0, w26, w9, x0
    mov w1, #1
    b 3f
2:  mov w1, #0
3:  mov w2, #1
    ldp d0, d1, [x25]
    ldr d2, [x25, #16]
    ldp d3, d4, [x25, #64]
    ldr d5, [x25, #80]
    CKCALL _pt_firework
    mov w20, #7
    mov w21, #70
    bl run
    add w26, w26, #1
    cmp w26, #7
    b.ne 1b
    ; the tiles of the three thrown items
    CSTR x0, "item/slime_ball"
    bl _model_tile_find
    ADR x9, word
    str w0, [x9]
    CSTR x0, "item/snowball"
    bl _model_tile_find
    ADR x9, word
    str w0, [x9, #4]
    CSTR x0, "block/cobweb"
    bl _model_tile_find
    ADR x9, word
    str w0, [x9, #8]
    mov x0, x9
    mov x1, #12
    bl put
    LEAVE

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
