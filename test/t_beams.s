; beams.s against test/beams_ref.py: gateways of every age, beacons near and far, their colours. The world is made up here.
;   uv run --no-project --with numpy python3 test/beams_ref.py     writes build/t_beams/ref.bin
;   tools/t.sh beams nbt
.include "test.inc"
.include "parity.inc"
.include "beams.inc"
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,chunk,CH_LIGHT,4
.zerofill __DATA,__bss,be,128,4
.zerofill __DATA,__bss,beam,64,4
.zerofill __DATA,__bss,recs,8*ST_SIZE,4
.zerofill __DATA,__bss,around,4,2       ; the state of every block round it
.zerofill __DATA,__bss,tick,4,2
.section __DATA,__data
chunks: .long 8                         ; the render distance
.zerofill __DATA,__bss,pics,4,2
.section __TEXT,__const
saved:  .long 15, 0                     ; Age: 1234 as a long
    .byte 4, 0, 3
    .ascii "Age"
    .byte 0, 0, 0, 0, 0, 0, 4, 0xd2, 0
.section __TEXT,__const
.p2align 4
_beam_at120: .double 123.5, 70.0, 9.5, 0    ; the beacon is at 3, 9
.zerofill __DATA,__bss,scoping,4,2
.text
FN _ov_scoping
    ADR x9, scoping
    ldr w0, [x9]
    ret
; ---- the game around it
FN _world_get_chunk                     ; one chunk, at 0 0
    orr w9, w0, w1
    ADR x0, chunk
    cmp w9, #0
    csel x0, x0, xzr, eq
    ret
FN _st_rec
    ADR x9, recs
    mov w10, #ST_SIZE
    umaddl x0, w0, w10, x9
    ret
FN _lvl_get
    ADR x9, around
    ldr w0, [x9]
    ret
FN _blk_find                            ; the tenth letter: b, e_p, e_g -> 1 2 3
    ldrb w9, [x0, #10]
    cmp w9, #'b'
    mov w10, #1
    b.eq 1f
    ldrb w9, [x0, #14]
    cmp w9, #'p'
    mov w10, #2
    cinc w10, w10, ne
1:  mov w0, w10
    ret
FN _assets_read                         ; any four bytes
    mov x9, #4
    str x9, [x1]
    mov x0, #4
    b _malloc
FN _png_decode
    mov w9, #1
    str w9, [x2]
    str w9, [x3]
    mov x0, #4
    b _malloc
FN _gfx_set_beam
    ADR x9, pics
    ldr w10, [x9]
    mov w11, #1
    lsl w11, w11, w0
    orr w10, w10, w11
    str w10, [x9]
    ret

.macro IS v, name, idx=x26
    mov w9, #\v
    cmp w0, w9
    cset x0, eq
    CHECK "\name", \idx
.endm
; frame(s0 partial tick): the next tick's
frame:
    ENTER
    ADR x9, tick
    ldr w2, [x9]
    add w2, w2, #1
    str w2, [x9]
    ADR x0, fpar
    ADR x1, lvl
    ADR x3, chunks
    ldr w3, [x3]
    CKCALL _beam_frame
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/t_beams/ref.bin"
    mov x1, sp
    bl _rt_read_file
    mov x19, x0
    cmp x0, #0
    cset x0, ne
    CHECK "build/t_beams/ref.bin (test/beams_ref.py)", xzr
    cbz x19, 9f
    CKCALL _beam_init
    ADR x9, pics
    ldr w0, [x9]
    IS 15, "all four pictures", xzr
    ADR x20, fpar
    ADR x21, lvl
    ADR x22, be
    mov w9, #-64
    mov w10, #384
    stp w9, w10, [x21, #LVL_DMINY]
    ADR x9, chunk
    str x22, [x9, #CH_BE]
    mov w10, #CS_LIT
    str w10, [x9, #CH_STATE]
    ADR x9, recs                        ; state n is block n; 4 is a block that hides faces, 5 glass, 6 half a block
    mov w10, #0
1:  strh w10, [x9, #ST_BLOCK]
    add x9, x9, #ST_SIZE
    add w10, w10, #1
    cmp w10, #8
    b.ne 1b
    ADR x9, recs+4*ST_SIZE
    mov w10, #SF_OCCLUDES
    str w10, [x9, #ST_FLAGS]
    str w10, [x9, #2*ST_SIZE+ST_FLAGS]
    mov w10, #63
    strb w10, [x9, #ST_STURDY]
    strb w10, [x9, #ST_SIZE+ST_STURDY]
    mov w10, #1                         ; its lower side is whole
    strb w10, [x9, #2*ST_SIZE+ST_STURDY]

    ; Gateways. The camera is 2 blocks off
    mov w9, #3
    mov w10, #70
    stp w9, w10, [x22, #BE_POS]
    mov w9, #9
    str w9, [x22, #BE_POS+8]
    mov w9, #3
    str w9, [x22, #BE_STATE]
    fmov d0, #1.0
    fmov d1, #9.0
    mov w9, #70
    scvtf d2, w9
    stp d0, d2, [x20, #FP_CAMX]
    str d1, [x20, #FP_CAMX+16]
    ldr w23, [x19]
    ldr w24, [x19, #4]
    add x19, x19, #16
    mov x26, #0
2:  mov w9, #1
    str w9, [x22, #BE_DATA+12]
    ldr x9, [x19]                       ; as it is after this tick
    sub x9, x9, #1
    str x9, [x22, #BE_DATA]
    ldr w9, [x19, #8]
    cmp w9, #0
    cinc w9, w9, gt
    str w9, [x22, #BE_DATA+8]
    ldr x9, [x19, #16]
    str x9, [x21, #LVL_TIME]
    ldr s0, [x19, #12]
    bl frame
    ldr w0, [x20, #FP_NPORTAL]
    IS 1, "a gateway has a surface"
    ldr x25, [x20, #FP_PORTALS]
    ldr w9, [x25, #PI_TIME]
    ldr w10, [x19, #40]
    cmp w9, w10
    cset x0, eq
    CHECK "the part of the day", x26
    ldp w9, w10, [x25, #PI_FACES]
    cmp w9, #63
    ccmp w10, #16, #0, eq
    cset x0, eq
    CHECK "six faces, 16 layers", x26
    ldr w9, [x19, #24]
    cmp w9, #0
    cset w9, gt
    ldr w10, [x20, #FP_NBEAM]
    cmp w9, w10
    cset x0, eq
    CHECK "a beam or none", x26
    cbz w10, 3f
    ldr x25, [x20, #FP_BEAMS]
    ldr w9, [x19, #24]
    scvtf s0, w9
    fneg s1, s0
    ldp s2, s3, [x25, #BI_LOW]
    fcmp s1, s2
    fccmp s0, s3, #0, eq
    cset x0, eq
    CHECK "its height, up and down", x26
    ldr w9, [x19, #28]
    ldr w10, [x25, #BI_VSCALE]
    cmp w9, w10
    cset x0, eq
    CHECK "its scale", x26
    ldr w9, [x19, #32]
    orr w9, w9, #BI_GATE
    ldr w10, [x25, #BI_COLOR]
    cmp w9, w10
    cset x0, eq
    CHECK "its colour", x26
    ldr w9, [x19, #36]
    ldr w10, [x25, #BI_TIME]
    cmp w9, w10
    cset x0, eq
    CHECK "how far it has turned", x26
3:  add x19, x19, #44
    add x26, x26, #1
    cmp w26, w23
    b.ne 2b

    ; Its clock
    str xzr, [x22, #BE_DATA]
    str xzr, [x22, #BE_DATA+8]
    ADR x9, saved
    str x9, [x22, #BE_RAW]
    fmov s0, #0.5
    bl frame
    ldr w0, [x22, #BE_DATA]
    IS 1235, "the saved age, and a tick more", xzr
    mov w9, #2399
    str x9, [x22, #BE_DATA]
    fmov s0, #0.5
    bl frame
    ldr w0, [x22, #BE_DATA+8]
    IS 0, "a server's gateway waits for the server", xzr
    mov w9, #1
    str w9, [x21, #LVL_AUTH]
    mov w9, #2399
    str x9, [x22, #BE_DATA]
    fmov s0, #0.5
    bl frame
    ldr w0, [x22, #BE_DATA+8]
    IS 39, "ours shows itself every 2400 ticks", xzr
    mov x0, x22
    CKCALL _beam_gate_used
    IS 0, "not while it cools down", xzr
    str wzr, [x22, #BE_DATA+8]
    mov x0, x22
    CKCALL _beam_gate_used
    IS 1, "ready again", xzr
    ldr w0, [x22, #BE_DATA+8]
    IS 40, "for 40 ticks", xzr

    ; What hides a face, and how far one sees them
.macro FACES state, bits, name
    ADR x9, around
    mov w10, #\state
    str w10, [x9]
    fmov s0, #0.5
    bl frame
    ldr x9, [x20, #FP_PORTALS]
    ldr w0, [x9, #PI_FACES]
    IS \bits, "\name", xzr
.endm
    FACES 4, 0, "whole blocks hide every face"
    FACES 5, 63, "glass none"
    FACES 6, 61, "an upper half block the one below it"
    FACES 0, 63, "air none"
.macro FAR state, x, n, name
    mov w9, #\state
    str w9, [x22, #BE_STATE]
    mov w9, #\x
    scvtf d0, w9
    str d0, [x20, #FP_CAMX]
    fmov s0, #0.5
    bl frame
    ldr w0, [x20, #FP_NPORTAL]
    IS \n, "\name", xzr
.endm
    ADR x9, chunks
    mov w10, #20
    str w10, [x9]
    FAR 2, 67, 1, "a portal 63.5 away"
    FAR 2, 68, 0, "not 64.5"
    FAR 3, 259, 1, "a gateway 255.5 away"
    FAR 3, 260, 0, "not 256.5"
    FAR 2, 5, 1, "a portal"
    ldr x9, [x20, #FP_PORTALS]
    ldr x10, [x9, #PI_LOW]
    MOV64 x11, 0x3f4000003ec00000       ; 0.375, 0.75
    cmp x10, x11
    cset x0, eq
    CHECK "from 6 to 12 sixteenths", xzr
    ldr x10, [x9, #PI_FACES]
    MOV64 x11, 0xf00000003
    cmp x10, x11
    cset x0, eq
    CHECK "above and below, 15 layers", xzr

    ; Beacons
    ADR x9, chunks
    mov w10, #8
    str w10, [x9]
    mov w9, #1
    str w9, [x22, #BE_STATE]
    mov x26, #0
    mov w9, #7
    str x9, [x21, #LVL_TIME]
4:  ldp q0, q1, [x19]
    str q0, [x20, #FP_CAMX]
    str d1, [x20, #FP_CAMX+16]
    ldp w25, w27, [x19, #24]
    ADR x9, beam
    stp w25, w25, [x9]
    ldp q0, q1, [x19, #32]
    stur q0, [x9, #8]
    stur q1, [x9, #24]
    str x9, [x22, #BE_DATA+16]
    mov w9, #4
    str w9, [x22, #BE_DATA]
    fmov s0, #0.25
    bl frame
    mul w9, w25, w27
    ldr w10, [x20, #FP_NBEAM]
    cmp w9, w10
    cset x0, eq
    CHECK "a beacon's sections, within the render distance", x26
    cbz w27, 5f
    ldr x0, [x20, #FP_BEAMS]
    add x1, x19, #64
    mov w9, #BI_SIZE
    umull x2, w25, w9
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "each bit for bit", x26
5:  add x19, x19, #64+4*BI_SIZE
    add x26, x26, #1
    cmp w26, w24
    b.ne 4b
    ; 120 blocks away: 1.25 times as wide, but not through a spyglass
.macro WIDE scope, core, glow, name
    ADR x9, scoping
    mov w10, #\scope
    str w10, [x9]
    ADR x9, _beam_at120
    ldp q0, q1, [x9]
    str q0, [x20, #FP_CAMX]
    str d1, [x20, #FP_CAMX+16]
    fmov s0, #0.25
    bl frame
    ldr w9, [x20, #FP_NBEAM]
    ldr x10, [x20, #FP_BEAMS]
    ldr x11, [x10, #BI_CORE]
    MOV64 x12, (\glow<<32|\core)
    cmp w9, #0
    ccmp x11, x12, #0, ne
    cset x0, eq
    CHECK "\name", x11
.endm
    WIDE 0, 0x3e800000, 0x3ea00000, "wider from afar"               ; 0.25, 0.3125
    WIDE 1, 0x3e4ccccd, 0x3e800000, "as it is through a spyglass"   ; 0.2, 0.25
    WIDE 0, 0x3e800000, 0x3ea00000, "and wide again"
    str wzr, [x22, #BE_DATA]
    fmov s0, #0.25
    bl frame
    ldr w0, [x20, #FP_NBEAM]
    IS 0, "no pyramid, no beam", xzr
    CSTR x0, "beams"
    bl _t_done
9:  LEAVE
