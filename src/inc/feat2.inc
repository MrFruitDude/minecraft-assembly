; Shared by feat_misc.s, feat_cave.s, feat_nether.s and feat_end.s (docs/PARITY-features2.md).
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"
.ifndef FEAT2_INC
.set FEAT2_INC, 1

; w\r = block id of the state in register number \st; \t is scratch (register numbers)
.macro BLOCKOF r, st, t
    STATEREC \r, \st, \t
    ldrh w\r, [x\r, #ST_BLOCK]
.endm

; ---- compile functions: x19 DD*, x20 JN*, x21 cfg*; \extra (w2 ..) is kept in w23 ----
.macro COMPILE size, extra
    ENTER
.ifnb \extra
    mov w23, \extra
.endif
    mov x19, x0
    mov x20, x1
    mov w1, #\size
    bl _fc_alloc
    mov x21, x0
.endm
.macro COMPILED
    mov x0, x21
    LEAVE
.endm
; cfg[off] = fn(DD*, the JSON value of key); \get is _jd_need or _jd_get
.macro CFG fn, key, off, reg=x0, get=_jd_need
    mov x0, x20
    CSTR x1, "\key"
    bl \get
    mov x1, x0
    mov x0, x19
    bl \fn
    str \reg, [x21, #\off]
.endm
; The same for a plain number or bool of JSON: \fn is _jd_i32 (w0), _jd_f64 (d0), ...
.macro CFGNUM fn, key, off, reg
    mov x0, x20
    CSTR x1, "\key"
    bl _jd_need
    bl \fn
    str \reg, [x21, #\off]
.endm
; an f32 the way Horizon reads it: as f64 first
.macro CFGF32 key, off
    mov x0, x20
    CSTR x1, "\key"
    bl _jd_need
    bl _jd_f64
    fcvt s0, d0
    str s0, [x21, #\off]
.endm
; cfg[off] = state by name; panics when the pack has no such state
.macro CFGST name, off
    CSTR x0, "\name"
    bl _f2_state
    str w0, [x21, #\off]
.endm
; cfg[off] = block set "#tag" or "name"
.macro CFGSET name, off
    mov x0, x19
    CSTR x1, "\name"
    bl _f2_blocks
    str x0, [x21, #\off]
.endm

; stops the build when register \r is one of the others
.macro NOTIN r, a, b=none, c=none
.ifc \r, \a
    .error "\r is overwritten before it is read"
.endif
.ifc \r, \b
    .error "\r is overwritten before it is read"
.endif
.ifc \r, \c
    .error "\r is overwritten before it is read"
.endif
.endm

; ---- place functions: x19 DW*, x20 XR*, x21 cfg*, w22 x, w23 y, w24 z ----
.macro PLACE locals=0
    ENTER \locals
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
.endm
.macro RETURN v
    mov w0, #\v
    LEAVE
.endm
; w0 = state at x, y, z (registers; not w1 for y or z, not w2 for z)
.macro GET x, y, z
    NOTIN \y, w1
    NOTIN \z, w1, w2
    mov w1, \x
    mov w2, \y
    mov w3, \z
    mov x0, x19
    bl _dc_get
.endm
.macro SET x, y, z, st, flags
    NOTIN \x, w4
    NOTIN \y, w4, w1
    NOTIN \z, w4, w1, w2
    mov w4, \st
    mov w1, \x
    mov w2, \y
    mov w3, \z
    mov w5, #\flags
    mov x0, x19
    bl _dc_set
.endm
; Horizontal directions in Java's order: north, east, south, west. \r (a w register) = number \i (an x register)
.macro HORIZ r, i
.ifc \i, x9
    .error "HORIZ needs another index register"
.endif
    adrp x9, _f2_horiz@PAGE
    add x9, x9, _f2_horiz@PAGEOFF
    ldrb \r, [x9, \i]
.endm
; w0 = nextInt(n), n a number or a register
.macro RBOUND n
    mov w1, \n
    mov x0, x20
    bl _wr_bound
.endm
.macro RFLOAT
    mov x0, x20
    bl _wr_float
.endm
.macro RBOOL
    mov x0, x20
    bl _wr_bool
.endm
; w0/s0 = fn(DW, XR, object at cfg[off], x, y, z)
.macro EVAL fn, off, x=w22, y=w23, z=w24
    NOTIN \y, w3
    NOTIN \z, w3, w4
    mov w3, \x
    mov w4, \y
    mov w5, \z
    ldr x2, [x21, #\off]
    mov x1, x20
    mov x0, x19
    bl \fn
.endm
; r = constants given by their bits
.macro F32 r, bits
    MOV32 w9, \bits
    fmov \r, w9
.endm
.macro F64 r, bits
    MOV64 x9, \bits
    fmov \r, x9
.endm
; w1, w2, w3 = position + direction \d (an x register). The position must not be in w1, w2, w3 or w9.
.macro STEP d, x, y, z
.ifc \d, x9
    .error "the direction needs another register than x9"
.endif
.irp r, \x, \y, \z
.ifc \r, w1
    .error "STEP overwrites its input"
.endif
.ifc \r, w9
    .error "STEP overwrites its input"
.endif
.ifc \r, w2
    .error "STEP overwrites its input"
.endif
.endr
    adrp x9, _f2_dirs@PAGE
    add x9, x9, _f2_dirs@PAGEOFF
    add x9, x9, \d, lsl #4
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    add w1, w1, \x
    add w2, w2, \y
    add w3, w3, \z
.endm
; w0 = state beside x, y, z
.macro GETDIR d, x, y, z
    STEP \d, \x, \y, \z
    mov x0, x19
    bl _dc_get
.endm
.endif
; ---- moving a position held in w25, w26, w27 ----
.ifndef FEAT2_MOVE
.set FEAT2_MOVE, 1
.macro MOVE d
.ifc \d, x9
    .error "the direction needs another register than x9"
.endif
    adrp x9, _f2_dirs@PAGE
    add x9, x9, _f2_dirs@PAGEOFF
    add x9, x9, \d, lsl #4
    ldp w10, w11, [x9]
    ldr w9, [x9, #8]
    add w25, w25, w10
    add w26, w26, w11
    add w27, w27, w9
.endm
; r (w) = direction \d (x) turned clockwise (off 0) or counterclockwise (off 6)
.macro TURN r, d, off
.ifc \d, x9
    .error "the direction needs another register than x9"
.endif
    adrp x9, _f2_turn@PAGE
    add x9, x9, _f2_turn@PAGEOFF
    add x9, x9, \d
    ldrb \r, [x9, #\off]
.endm
; the next set bit of w\bits -> w\n, and clears it (lowest first); \bits must not be 0
.macro NEXTBIT n, bits
    rbit w\n, w\bits
    clz w\n, w\n
    sub w9, w\bits, #1
    and w\bits, w\bits, w9
.endm
.endif
