; opbox.s: the box around what a structure block saves or loads, and the marks of the blocks in it that nobody sees.
; Horizon: horizon-client/src/game/administration/structure_blocks.rs bounding_box_gizmos, src/gizmos.rs bounding_box.
;   _opbox_frame(LVL*, x1 const f64 camera[3])   once a frame, by gizmos.s through _gz_more_fn, which is set below
; Which box a block has says _sbk_box of strblock.s. Lines: _gz_cuboid and _gz_ontop of gizmos.s (weak here). Main thread.
; Not here: the box of a test instance (nothing behind that block yet). At most OB_MARKS marks a frame, as many as gizmos.s has
; room for; Horizon draws them all.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "entity.s"

.set OB_FAR, 6                      ; chunks that 96 blocks can reach
.set OB_MARKS, 5461                 ; of 12 lines each
.set C_BOX, 0xFFE5E5E5              ; ARGB, BOUNDING_BOX
.set OB_KINDS, 6
; locals
.set O_OUT, 0                       ; i32[6] of _sbk_box
.set O_AT, 24                       ; i32[3] the low corner in the world
.set O_BOX, 40                      ; f64[6]
.set O_LEFT, 88                     ; u32 marks that still fit
.set O_SIZE, 96

.zerofill __DATA,__bss,ob_ids,OB_KINDS*4+4,2    ; block ids; then 1 when they are there

.section __DATA,__data
.p2align 3
.globl _gz_more_fn
_gz_more_fn: .quad _opbox_frame

.section __TEXT,__const
.p2align 2
ob_colors:                          ; InvisibleBlock::color
    .long 0xFF7F7FFF, 0xFF7F7FFF, 0xFF7F7FFF, 0xFFFFBFBF, 0xFFFF0000, 0xFFFFFF00
ob_near: .float 0.45
ob_far: .float 0.55
ob_more: .float 0.05                ; air gets bigger marks
.text
.p2align 2

; ids(): once
ids:
    ENTER
    ADR x19, ob_ids
    ldr w9, [x19, #OB_KINDS*4]
    cbnz w9, 9f
.irp b, air, cave_air, void_air, structure_void, barrier, light
    CSTR x0, "minecraft:\b"
    bl _blk_find
    str w0, [x19], #4
.endr
    mov w9, #1
    str w9, [x19]
9:  LEAVE

FN _opbox_frame
    ENTER O_SIZE
    mov x19, x0
    mov x20, x1
    ; who may see it: spectators, and operators in creative mode
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    cbz x9, 9f
    ldr w9, [x9, #PL_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 1f
    cmp w9, #GM_CREATIVE
    b.ne 9f
    bl _gm_allowed
    cbz w0, 9f
1:  bl ids
    mov w9, #OB_MARKS
    str w9, [sp, #O_LEFT]
    ldr d0, [x20]
    ldr d1, [x20, #16]
    fcvtms w21, d0
    fcvtms w22, d1
    asr w21, w21, #4
    asr w22, w22, #4
    mov w23, #-OB_FAR
2:  mov w24, #-OB_FAR
3:  add w0, w21, w24
    add w1, w22, w23
    bl _world_get_chunk
    cbz x0, 6f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.lo 6f
    ldr x25, [x0, #CH_BE]
4:  cbz x25, 6f
    mov x0, x25
    add x1, sp, #O_OUT
    bl _sbk_box
    cmp w0, #0
    b.le 5f
    mov w26, w0
    bl one
5:  ldr x25, [x25, #BE_NEXT]
    b 4b
6:  add w24, w24, #1
    cmp w24, #OB_FAR
    b.le 3b
    add w23, w23, #1
    cmp w23, #OB_FAR
    b.le 2b
9:  LEAVE

; one(): in _opbox_frame, x25 its BE*, w26 1 a box, 2 with marks too. x29 is the frame's own, so the locals are at x27
one:
    add x27, sp, #0
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ; closer than 96 blocks from the middle of the block
    movi d3, #0
    fmov d4, #0.5
.irp i, 0, 1, 2
    ldr w9, [x25, #BE_POS+4*\i]
    scvtf d0, w9
    fadd d0, d0, d4
    ldr d1, [x20, #8*\i]
    fsub d0, d0, d1
    fmul d0, d0, d0
    fadd d3, d3, d0
    ldr w10, [x27, #O_OUT+4*\i]
    add w9, w9, w10
    str w9, [x27, #O_AT+4*\i]
    scvtf d1, w9
    ldr w11, [x27, #O_OUT+12+4*\i]
    add w9, w9, w11
    scvtf d2, w9
    str d1, [x27, #O_BOX+8*\i]
    str d2, [x27, #O_BOX+24+8*\i]
.endr
    mov w9, #96*96
    scvtf d0, w9
    fcmp d3, d0
    b.pl 9f
    mov w0, #1
    GOT x16, _gz_ontop
    blr x16
    add x0, x27, #O_BOX
    MOV32 w1, C_BOX
    fmov s0, #2.5
    GOT x16, _gz_cuboid
    blr x16
    mov w0, #0
    GOT x16, _gz_ontop
    blr x16
    cmp w26, #2
    b.ne 9f
    bl marks
9:  ldp x29, x30, [sp], #16
    ret

; marks(): in one. A small cube in the middle of every block nobody sees
marks:
    ENTER
    ldr w9, [x27, #O_LEFT]          ; other blocks may have used them up
    cbz w9, 9f
    mov w20, #0                     ; x
1:  mov w21, #0                     ; y
2:  mov w22, #0                     ; z
3:  ldp w1, w2, [x27, #O_AT]
    ldr w3, [x27, #O_AT+8]
    add w1, w1, w20
    add w2, w2, w21
    add w3, w3, w22
    mov x0, x19
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, ob_ids
    mov w23, #0
4:  ldr w11, [x10, w23, uxtw #2]
    cmp w9, w11
    b.eq 5f
    add w23, w23, #1
    cmp w23, #OB_KINDS
    b.lo 4b
    b 7f
5:  ADR x9, ob_near
    ldp s1, s2, [x9]
    ldr s3, [x9, #8]
    movi d4, #0
    cmp w23, #3
    fcsel s3, s3, s4, lo
    fsub s1, s1, s3
    fadd s2, s2, s3
.irp r, 0, 1, 2
    ldr w9, [x27, #O_AT+4*\r]
    add w9, w9, w2\r
    scvtf s3, w9
    fadd s4, s3, s1
    fadd s5, s3, s2
    fcvt d4, s4
    fcvt d5, s5
    str d4, [x27, #O_BOX+8*\r]
    str d5, [x27, #O_BOX+24+8*\r]
.endr
    add x0, x27, #O_BOX
    ADR x9, ob_colors
    ldr w1, [x9, w23, uxtw #2]
    fmov s0, #2.5
    GOT x16, _gz_cuboid
    blr x16
    ldr w9, [x27, #O_LEFT]
    subs w9, w9, #1
    str w9, [x27, #O_LEFT]
    b.eq 9f
7:  add w22, w22, #1
    ldr w9, [x27, #O_OUT+20]
    cmp w22, w9
    b.lt 3b
    add w21, w21, #1
    ldr w9, [x27, #O_OUT+16]
    cmp w21, w9
    b.lt 2b
    add w20, w20, #1
    ldr w9, [x27, #O_OUT+12]
    cmp w20, w9
    b.lt 1b
9:  LEAVE

; ---------------------------------------------------------------- until gizmos.s is there
.ifndef OB_TEST                     ; test/t_opbox.s has its own
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; (the linker takes the first label of a block for a strong one)
.irp f, _gz_cuboid, _gz_ontop
.globl \f
.weak_definition \f
\f:
    ret
.endr
.endif
