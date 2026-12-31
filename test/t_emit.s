; What the emitters of src/particle.s make: carries out the calls in build/t_particle/cases.bin, which
; test/emit_ref.py writes, and puts what came of them into build/t_particle/made.bin for the same script to compare:
;   python3 test/emit_ref.py write && TN=emit tools/t.sh particle <deps> && python3 test/emit_ref.py
; Without the file there is nothing to do.
.include "test.inc"
.include "parity.inc"
; a command: u32 function, u32 which x are 1 pointers into the bytes, 2 the level, 3 the PA below (2 bits each),
; i64 x[8], u64 d[8], bytes[376]
.set C_FN, 0
.set C_KIND, 4
.set C_X, 8
.set C_D, 72
.set C_BYTES, 136
.set C_SIZE, 512
.set PO_NLAYER, 44
.set WORLD, 64*128*64*2
.set NOWN, 9                        ; so many of the functions below are of this file
.set NSTATES, 37840
.set NITEMS, 1686
.section __DATA,__const
.p2align 3
.macro OP n
    .quad \n
.endm
ops:                                ; by number; emit_ref.py reads the names here
OP _dump
OP _load
OP _seed
OP _params
OP _tiles
OP _items
OP _on_parts
OP _on_blast
OP _lvl_set
OP _pt_tick
OP _pt_clear
OP _pt_level
OP _snd_find
OP _model_particle
OP _pt_po_item
OP _pt_break
OP _pt_crack
OP _pt_level_event
OP _pt_packet
OP _pt_on_particles
OP _pt_on_explode
OP _pt_entity_event
OP _pt_burst
OP _pt_pot
OP _pt_poof
OP _pt_teleport
OP _pt_eat
OP _pt_item_burst
OP _pt_sw_effect
OP _pt_sw_read
OP _pt_swirl
OP _pt_sprint
OP _pt_land
OP _pt_sweep
OP _pt_splash
OP _pt_drown
OP _pt_note
OP _pt_ore
OP _pt_campfire
OP _pt_campsmoke
OP _pt_animate
OP _pt_eye
OP _pt_breeze
OP _pt_witch
OP _pt_spit
.zerofill __DATA,__bss,cmd,C_SIZE,4
.zerofill __DATA,__bss,world,WORLD,4
.zerofill __DATA,__bss,t_in,8,3
.zerofill __DATA,__bss,t_out,8,3
.zerofill __DATA,__bss,word,16,3
.zerofill __DATA,__bss,t_cam,24,3
.zerofill __DATA,__bss,sndlog,256*48,3
.zerofill __DATA,__bss,nsnd,8,3
.zerofill __DATA,__bss,pa,40,3
.zerofill __DATA,__bss,par,32,3     ; i32 y from which it rains, biome, faces of a gateway, body known
.text

put:                                ; x0 bytes, x1 how many
    stp x29, x30, [sp, #-16]!
    mov x2, #1
    ADR x3, t_out
    ldr x3, [x3]
    bl _fwrite
    ldp x29, x30, [sp], #16
    ret

_dump:                              ; the living, the generators, the sounds since the last time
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
    mov x1, #256
    bl put
    sub w20, w20, #1
    b 1b
2:  mov w0, #0
    bl _pt_debug
    mov x1, #128
    bl put
    ADR x0, nsnd
    ldr w20, [x0]
    mov x1, #4
    bl put
    ADR x0, sndlog
    mov w9, #48
    umull x1, w20, w9
    cbz x1, 3f
    bl put
3:  ADR x0, nsnd
    str wzr, [x0]
    LEAVE
_load:                              ; world number x0, behind the commands
    ENTER
    mov x19, x0
    ADR x9, t_in
    ldr x20, [x9]
    mov x0, x20
    bl _ftell
    mov x21, x0
    ADR x9, word
    ldr w9, [x9, #8]                ; number of commands
    lsl x1, x9, #9
    add x1, x1, #8
    mov w10, #WORLD & 0xffff
    movk w10, #WORLD >> 16, lsl #16
    madd x1, x19, x10, x1
    mov x0, x20
    mov w2, #0
    bl _fseek
    ADR x0, world
    mov x1, #1
    mov w2, #WORLD & 0xffff
    movk w2, #WORLD >> 16, lsl #16
    mov x3, x20
    bl _fread
    mov x0, x20
    mov x1, x21
    mov w2, #0
    bl _fseek
    ADR x22, world
    mov w23, #-64
1:  mov w24, #-32
2:  mov w25, #-32
3:  ADR x0, _stub_level
    mov w1, w25
    mov w2, w23
    mov w3, w24
    ldrh w4, [x22], #2
    mov w5, #0
    bl _lvl_set
    add w25, w25, #1
    cmp w25, #32
    b.ne 3b
    add w24, w24, #1
    cmp w24, #32
    b.ne 2b
    add w23, w23, #1
    cmp w23, #64
    b.ne 1b
    mov x0, #0
    LEAVE
_seed:                              ; an empty engine: x0 seed, d0-d2 the camera
    ENTER
    mov w19, w0
    ADR x9, t_cam
    stp d0, d1, [x9]
    str d2, [x9, #16]
    bl _pt_clear
    mov w0, w19
    add w1, w19, #1
    add w2, w19, #2
    add w3, w19, #3
    bl _pt_seed
    ADR x0, t_cam
    mov x1, #0
    mov x2, #0
    bl _pt_view
    mov x0, #0
    LEAVE
; x0 y of the rain, x1 biome or -1 for none given, x2 faces of gateways, x3 darkness, x4 flags, x5 marker,
; x6 flags of the level, x7 its time; x1 bits 32 up: light
_params:
    ADR x9, par
    stp w0, w1, [x9]
    str w2, [x9, #8]
    ADR x9, pa
    ADR x10, rains
    str x10, [x9]
    ADR x10, biome
    cmp w1, #0
    csel x10, x10, xzr, ge
    str x10, [x9, #8]
    ADR x10, faces
    str x10, [x9, #16]
    stp w3, w4, [x9, #24]
    str w5, [x9, #32]
    ADR x9, _stub_level
    str w6, [x9, #LVL_FLAGS]
    str x7, [x9, #LVL_TIME]
    lsr x1, x1, #32
    ADR x9, _stub_light
    str w1, [x9]
    mov x0, #0
    ret
_tiles:                             ; the particle texture of every state: u32 each
    ENTER
    mov w19, #0
1:  mov w0, w19
    bl _model_particle
    ADR x9, word
    str w0, [x9]
    mov x0, x9
    mov x1, #4
    bl put
    add w19, w19, #1
    mov w9, #NSTATES
    cmp w19, w9
    b.ne 1b
    LEAVE
_items:                             ; the options of every item's crumbs
    ENTER 128
    mov w19, #0
1:  mov x0, sp
    mov w1, w19
    mov x2, #0
    bl _pt_po_item
    add x0, sp, #PO_NLAYER
    mov x1, #20
    bl put
    add w19, w19, #1
    cmp w19, #NITEMS
    b.ne 1b
    LEAVE
_on_parts:                          ; x0 fields of LEVEL_PARTICLES, x1 the options its field 1 is to point to
    str x1, [x0, #8]
    adrp x16, _pt_on_particles@PAGE
    add x16, x16, _pt_on_particles@PAGEOFF
    b 1f
_on_blast:                          ; x0 fields of EXPLODE, x1 options of its particle, x2 the kinds of debris
    str x1, [x0, #56]
    str x2, [x0, #128]
    adrp x16, _pt_on_explode@PAGE
    add x16, x16, _pt_on_explode@PAGEOFF
1:  mov x1, x0
    mov x0, #0
    mov w2, #0
    b _ck_call
rains:
    ADR x9, par
    ldr w9, [x9]
    cmp w1, w9
    cset w0, ge
    b spoil
biome:
    ADR x9, par
    ldr w0, [x9, #4]
    b spoil
faces:
    ADR x9, par
    ldr w0, [x9, #8]
spoil:                              ; what a called function may destroy
    mov x1, #-1
    mov x2, #-1
    mov x3, #-1
    mov x8, #-1
    mov x9, #-1
    mov x10, #-1
    mov x11, #-1
    mov x12, #-1
    movi v0.16b, #255
    movi v1.16b, #255
    movi v2.16b, #255
    movi v3.16b, #255
    movi v4.16b, #255
    movi v5.16b, #255
    ret
heard:                              ; of _pt_set_sound
    ADR x9, nsnd
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    cmp w10, #256
    b.hs 1f
    ADR x9, sndlog
    mov w11, #48
    umaddl x9, w10, w11, x9
    stp w0, w1, [x9]
    stp d0, d1, [x9, #8]
    str d2, [x9, #24]
    stp s3, s4, [x9, #32]
1:  b spoil
body:                               ; of _pt_set_body: entity 77 only
    cmp w0, #77
    b.ne 1f
    fmov d0, #5.5
    fmov d1, #2.25
    stp d0, d1, [x1]
    fmov d0, #-3.5
    stp d0, d1, [x1, #16]
    str d0, [x1, #32]
    mov w0, #1
    ret
1:  mov w0, #0
    ret

FN _main
    ENTER 64
    CSTR x0, "build/t_particle/cases.bin"
    CSTR x1, "rb"
    bl _fopen
    ADR x9, t_in
    str x0, [x9]
    cbz x0, 8f
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    bl _jm_init
    bl _assets_open
    bl _model_init
    bl _pt_init
    CSTR x0, "build/t_particle/made.bin"
    CSTR x1, "wb"
    bl _fopen
    ADR x9, t_out
    str x0, [x9]
    adrp x0, heard@PAGE
    add x0, x0, heard@PAGEOFF
    bl _pt_set_sound
    adrp x0, body@PAGE
    add x0, x0, body@PAGEOFF
    bl _pt_set_body
    ADR x0, word
    mov x1, #1
    mov x2, #8
    ADR x9, t_in
    ldr x3, [x9]
    bl _fread
    ADR x9, word
    ldr w19, [x9]
    str w19, [x9, #8]
1:  cbz w19, 7f
    ADR x0, cmd
    mov x1, #1
    mov x2, #C_SIZE
    ADR x9, t_in
    ldr x3, [x9]
    bl _fread
    ADR x20, cmd
    ldp w21, w9, [x20]
    mov x10, #0
2:  add x11, x20, #C_X
    ldr x12, [x11, x10, lsl #3]
    and w13, w9, #3
    cbz w13, 4f
    cmp w13, #2
    b.lo 3f
    ADR x12, _stub_level
    b.eq 4f
    ADR x12, pa
    b 4f
3:  add x13, x20, #C_BYTES
    add x12, x13, x12
4:  str x12, [sp, x10, lsl #3]
    lsr w9, w9, #2
    add x10, x10, #1
    cmp x10, #8
    b.ne 2b
    ldp d0, d1, [x20, #C_D]
    ldp d2, d3, [x20, #C_D+16]
    ldp d4, d5, [x20, #C_D+32]
    ldp d6, d7, [x20, #C_D+48]
    ldp x0, x1, [sp]
    ldp x2, x3, [sp, #16]
    ldp x4, x5, [sp, #32]
    ldp x6, x7, [sp, #48]
    adrp x9, ops@PAGE
    add x9, x9, ops@PAGEOFF
    ldr x9, [x9, w21, uxtw #3]
    cmp w21, #NOWN                  ; the first ones are this file's own
    b.lo 5f
    mov x16, x9
    bl _ck_call
    b 6f
5:  blr x9
6:  str x0, [x20, #C_X]
    cbz w21, 61f                    ; what came back, and the bytes it filled in
    add x0, x20, #C_X
    mov x1, #8
    bl put
    ldrb w9, [x20, #C_KIND+2]       ; bit 23: they are wanted
    tbz w9, #7, 61f
    add x0, x20, #C_BYTES
    mov x1, #C_SIZE - C_BYTES
    bl put
61: sub w19, w19, #1
    b 1b
7:  ADR x9, t_out
    ldr x0, [x9]
    bl _fclose
8:  CSTR x0, "emit"
    bl _t_done
    LEAVE

FN _bc_tint                         ; by place, to see that the right one is asked for
    mov w9, #0x4321
    add w10, w3, #1
    mul w9, w9, w10
    mov w10, #0x305
    madd w9, w0, w10, w9
    mov w10, #0x1011
    madd w9, w1, w10, w9
    mov w10, #0x70103 & 0xffff
    movk w10, #0x7, lsl #16
    madd w9, w2, w10, w9
    and w0, w9, #0xffffff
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
