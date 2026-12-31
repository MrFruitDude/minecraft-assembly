; Private to feat_tree.s, feat_leaf.s and feat_tdec.s.
.ifndef TREEPRIV_INC
.set TREEPRIV_INC, 1
.include "blk.inc"                  ; first: it has a PC_FLAGS and a PC_SIZE of its own
.include "featpriv.inc"
; Registers in all tree code: x19 DW*, x20 XR*, x21 TC*, x22 TR*, x28 the block rules' state (DW_BX).
; x23-x27 belong to the function.

; TC: a compiled tree
.set TC_TRUNKP, 0       ; SP*: logs, leaves, block below the trunk
.set TC_LEAFP, 8
.set TC_BELOWP, 16
.set TC_ROOT, 24        ; RP* or NULL
.set TC_GROW, 32        ; BS* or NULL: what the trunk of upwards_branching grows through
.set TC_TRUNK, 40       ; trunk placer: (w0 height), adds attachments
.set TC_LEAF, 48        ; foliage placer: (w0 offset), one attachment
.set TC_SKIP, 56        ; its corner rule
.set TC_NDECO, 64       ; u32
.set TC_DECOS, 72       ; object*[]
.set TC_BASE, 80        ; i32 base height and the bounds of the two draws
.set TC_RANDA, 84
.set TC_RANDB, 88
.set TC_CLIP, 92        ; i32 min_clipped_height, a large number when there is none
.set TC_LIMIT, 96       ; minimum size: i32 limit, upper limit, sizes below, between, above
.set TC_ULIMIT, 100
.set TC_LOW, 104
.set TC_MID, 108
.set TC_HIGH, 112
.set TC_NOVINES, 116    ; u32 ignore_vines
.set TC_TP, 120         ; the trunk placer's IP*[3], i32 or f32 [3]
.set TC_TI, 144
.set TC_RADIUS, 160     ; foliage: IP* radius, offset, height (or NULL)
.set TC_OFFSET, 168
.set TC_HEIGHTP, 176
.set TC_FKIND, 184      ; u32 FK_*
.set TC_FI, 188         ; i32 fixed height or attempts
.set TC_FF, 192         ; f32[4]
.set TC_SIZE, 208
.set FK_PLAIN, 0
.set FK_SPRUCE, 1       ; height = max(4, tree - sample)
.set FK_PINE, 2         ; one draw more for the radius

; RP: mangrove roots
.set RP_OFFSET, 0       ; IP*
.set RP_ROOTP, 8        ; SP*
.set RP_ABOVEP, 16      ; SP* or NULL
.set RP_GROW, 24        ; BS*
.set RP_MUDIN, 32       ; BS*
.set RP_MUDP, 40        ; SP*
.set RP_WIDTH, 48       ; i32
.set RP_LENGTH, 52
.set RP_SKEW, 56        ; f32
.set RP_CHANCE, 60      ; f32
.set RP_SIZE, 64

; TR: a tree being placed
.set TR_OX, 0            ; i32 origin of the trunk
.set TR_OY, 4
.set TR_OZ, 8
.set TR_TH, 12          ; i32 tree height, foliage height, leaf radius
.set TR_FH, 16
.set TR_LR, 20
.set TR_TRACK, 24       ; u32 1: positions are recorded
.set TR_NATT, 28        ; attachments {i32 x, y, z, radius offset, double trunk, 0}
.set TR_ATT, 32
.set TR_CAP, 40
.set TR_POPLAR, 44      ; u32 the poplar's draw
.set TR_PX, 48          ; i32 origin of the leaf rows
.set TR_PY, 52
.set TR_PZ, 56
.set TR_DBL, 60         ; u32 double trunk
.set TR_ROFF, 64        ; i32 radius offset
.set TR_LLOGS, 72       ; lists of i32[4] sorted by y: logs, leaves, roots, lowest logs or roots
.set TR_LLEAF, 80
.set TR_LROOT, 88
.set TR_LLOW, 96
.set TR_NLOG, 104
.set TR_NLEAF, 108
.set TR_NROOT, 112
.set TR_NLOW, 116
.set TR_MIN, 120        ; i32[3] bounds
.set TR_MAX, 136
.set TR_ROOTS, 160      ; PS: positions by layer
.set TR_TRUNKS, 224
.set TR_LEAVES, 288
.set TR_DECO, 352
.set TR_SIZE, 416
.set AT_SIZE, 24

; DO: a decorator
.set DO_FN, 0           ; (x0 DO*)
.set DO_F, 8            ; f32[3]
.set DO_I, 20           ; i32[3]
.set DO_PTR, 32         ; SP* or CF*
.set DO_NDIR, 40        ; u32
.set DO_DIRS, 44        ; u8[16]
.set DO_ST, 64          ; u32[12] states
.set DO_SIZE, 112

; w0 = a draw below n
.macro BOUND n
    mov x0, x20
    mov w1, #\n
    bl _dk_bound
.endm
; s0 = next_float. Uses x9-x12, s1
.macro RFLOAT
    XRN x12, x20
    lsr x12, x12, #40
    ucvtf s0, w12
    movz w12, #0x3380, lsl #16      ; 2^-24
    fmov s1, w12
    fmul s0, s0, s1
.endm
; w0 = state at w1, w2, w3; w9 = its flags
.macro GETF
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
.endm
; the trunk's origin
.macro ORIGIN x, y, z
    ldp \x, \y, [x22, #TR_OX]
    ldr \z, [x22, #TR_OZ]
.endm
.endif
