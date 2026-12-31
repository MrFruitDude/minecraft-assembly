; Set of block positions with the iteration order of java.util.HashSet<BlockPos> (tree_blocks.rs PosSet,
; horizon-core java_hash_map.rs): buckets of 16, 32, ...; a bin longer than 8 becomes a red-black tree whose root
; is kept first. The set lies with its owner, its table in the worker's scratch. Written for features 2 and
; tested there; index 0 is "no node" and reads as black.
.include "featpriv.inc"
.text
.set JS_N, PS_N                     ; positions; nodes 1..N are in use
.set JS_CAP, 4                      ; room in nodes, the empty node 0 included
.set JS_NODES, 8                    ; node array
.set JS_BUCKETS, 16                 ; {u32 first node, u32 tree root or 0}[]
.set JS_NB, 24                      ; buckets, a power of two
.set JS_THR, 28                     ; grows when the size passes this
.set N_X, 0
.set N_Y, 4
.set N_Z, 8
.set N_HASH, 12
.set N_NEXT, 16
.set N_PAR, 20
.set N_L, 24
.set N_R, 28
.set N_RED, 32
.set N_SIZEOF, 40
; r = &node[i]; x25 = the node array
.macro ND r, i
    add \r, \i, \i, lsl #2
    add \r, x25, \r, lsl #3
.endm

.set JS_DW, 32                      ; DW*: whose scratch
.if JS_DW + 8 > PS_SIZE
    .error "PS_SIZE is too small"
.endif

; js_buckets(x0 DW*, w1 n) -> x0 n empty buckets
js_buckets:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    lsl w1, w1, #3
    str x1, [sp, #16]
    bl _dc_tmp
    ldr x1, [sp, #16]
    mov x9, x0
1:  stp xzr, xzr, [x9], #16
    subs x1, x1, #16
    b.ne 1b
    ldp x29, x30, [sp], #32
    ret

; _ps_init(PS*, DW*): an empty set
FN _ps_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    str x1, [x19, #JS_DW]
    mov x0, x1
    mov w1, #(N_SIZEOF * 64)
    bl _dc_tmp
    str x0, [x19, #JS_NODES]
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    str xzr, [x0, #32]
    ldr x0, [x19, #JS_DW]
    mov w1, #16
    bl js_buckets
    str x0, [x19, #JS_BUCKETS]
    mov w10, #64
    stp wzr, w10, [x19, #JS_N]
    mov w9, #16
    mov w10, #12
    stp w9, w10, [x19, #JS_NB]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; w4 = spread hash of the position w1, w2, w3
.macro POSHASH
    lsl w4, w3, #5
    sub w4, w4, w3
    add w4, w4, w2                  ; y + z * 31
    lsl w5, w4, #5
    sub w4, w5, w4
    add w4, w4, w1
    eor w4, w4, w4, lsr #16
.endm

; _ps_has(PS*, w1 x, w2 y, w3 z) -> w0. Leaf; uses x4-x10.
FN _ps_has
    POSHASH
    ldr w5, [x0, #JS_NB]
    ldp x6, x7, [x0, #JS_NODES]
    sub w5, w5, #1
    and w5, w5, w4
    ldr x5, [x7, w5, uxtw #3]
    mov w5, w5
1:  cbz w5, 3f
    add x8, x5, x5, lsl #2
    add x8, x6, x8, lsl #3
    ldp w9, w10, [x8, #N_X]
    cmp w9, w1
    ccmp w10, w2, #0, eq
    b.ne 2f
    ldr w9, [x8, #N_Z]
    cmp w9, w3
    b.eq 4f
2:  ldr w5, [x8, #N_NEXT]
    b 1b
3:  mov w0, #0
    ret
4:  mov w0, #1
    ret

; _ps_list(PS*, x1 i32[4] out) -> w0 count: x, y, z, 0 per position in Java's order. Leaf
FN _ps_list
    ldp x6, x7, [x0, #JS_NODES]
    ldr w5, [x0, #JS_NB]
    ldr w0, [x0, #JS_N]
1:  subs w5, w5, #1
    b.lo 3f
    ldr w3, [x7], #8
    cbz w3, 1b
2:  add x3, x3, x3, lsl #2
    add x3, x6, x3, lsl #3
    ldp w9, w10, [x3, #N_X]
    ldr w11, [x3, #N_Z]
    ldr w3, [x3, #N_NEXT]
    stp w9, w10, [x1], #16
    stp w11, wzr, [x1, #-8]
    cbnz w3, 2b
    b 1b
3:  ret

; _ps_add(PS*, w1 x, w2 y, w3 z) -> w0 1 if it was not in the set
FN _ps_add
    ENTER
    mov x19, x0
    POSHASH
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    ldp x25, x26, [x19, #JS_NODES]
    ldr w5, [x19, #JS_NB]
    sub w5, w5, #1
    and w24, w5, w4                 ; bucket
    ldr x0, [x26, w24, uxtw #3]
    mov w0, w0
    mov w28, #0                     ; last node of the bin
    mov w27, #0                     ; its length
1:  cbz w0, 3f
    ND x8, x0
    ldp w9, w10, [x8, #N_X]
    ldr w11, [x8, #N_Z]
    cmp w9, w20
    ccmp w10, w21, #0, eq
    ccmp w11, w22, #0, eq
    b.eq 8f
    mov w28, w0
    add w27, w27, #1
    ldr w0, [x8, #N_NEXT]
    b 1b
8:  mov w0, #0
    LEAVE
3:  ldp w0, w1, [x19, #JS_N]
    add w0, w0, #1
    cmp w0, w1
    b.lo 4f
    ; twice the nodes, in new scratch
    lsl w2, w1, #1
    str w2, [x19, #JS_CAP]
    mov w9, #N_SIZEOF
    umull x1, w2, w9
    ldr x0, [x19, #JS_DW]
    bl _dc_tmp
    mov x1, x25
    mov x25, x0
    str x0, [x19, #JS_NODES]
    ldr w9, [x19, #JS_N]
    add w9, w9, #1
    mov w10, #N_SIZEOF
    umull x2, w9, w10
    bl _memcpy
    ldr w0, [x19, #JS_N]
    add w0, w0, #1
4:  str w0, [x19, #JS_N]
    ND x8, x0
    stp w20, w21, [x8, #N_X]
    stp w22, w23, [x8, #N_Z]
    str wzr, [x8, #N_NEXT]
    add x9, x26, w24, uxtw #3
    cbnz w28, 5f
    str w0, [x9]                    ; first in its bin
    b 7f
5:  ldr w1, [x9, #4]
    cbz w1, 6f
    mov w20, w0                     ; into the tree, and in the list after its parent
    mov w27, w1
    bl Lps_attach
    ND x8, x20
    ND x9, x0
    ldr w1, [x9, #N_NEXT]
    str w1, [x8, #N_NEXT]
    str w20, [x9, #N_NEXT]
    bl Lps_front
    b 7f
6:  ND x8, x28
    str w0, [x8, #N_NEXT]
    cmp w27, #8
    b.lo 7f
    ldr w1, [x19, #JS_NB]
    cmp w1, #64
    b.hs 61f
    bl Lps_grow
    b 7f
61: bl Lps_treeify
7:  ldr w0, [x19, #JS_N]
    ldr w1, [x19, #JS_THR]
    cmp w0, w1
    b.ls 71f
    bl Lps_grow
71: mov w0, #1
    LEAVE

; The routines below share x19 set, x25 nodes, x26 buckets, w24 bucket, w27 tree root.

; Makes a tree of bucket w24's list. Uses w28.
Lps_treeify:
    str x30, [sp, #-16]!
    mov w27, #0
    ldr x28, [x26, w24, uxtw #3]
    mov w28, w28
1:  mov w0, w28
    bl Lps_attach
    ND x8, x28
    ldr w28, [x8, #N_NEXT]
    cbnz w28, 1b
    ldr x30, [sp], #16
; Stores the root w27 of bucket w24 and puts it first in the list.
Lps_front:
    add x9, x26, w24, uxtw #3
    ldr w1, [x9]
    str w27, [x9, #4]
    cmp w1, w27
    b.eq 3f
    mov w2, w1
1:  ND x8, x2
    ldr w2, [x8, #N_NEXT]
    cmp w2, w27
    b.ne 1b
    ND x10, x27
    ldr w2, [x10, #N_NEXT]
    str w2, [x8, #N_NEXT]
    str w1, [x10, #N_NEXT]
    str w27, [x9]
3:  ret

; Inserts node w0 into the tree w27 (0 = empty). w27 = new root, w0 = the parent it was hung from.
Lps_attach:
    stp x30, xzr, [sp, #-16]!
    ND x9, x0
    ldp w11, w12, [x9, #N_X]
    ldp w13, w10, [x9, #N_Z]        ; z, hash
    mov w3, #0
    mov w4, #0
    mov w5, w27
1:  cbz w5, 2f
    mov w3, w5
    ND x6, x5
    ldr w7, [x6, #N_HASH]
    cmp w7, w10
    b.ne 11f
    ldr w7, [x6, #N_Y]              ; equal hash: by y, z, x
    cmp w7, w12
    b.ne 11f
    ldr w7, [x6, #N_Z]
    cmp w7, w13
    b.ne 11f
    ldr w7, [x6, #N_X]
    cmp w7, w11
11: cset w4, ge                     ; left
    ldp w7, w8, [x6, #N_L]
    csel w5, w7, w8, ge
    b 1b
2:  stp w3, wzr, [x9, #N_PAR]
    mov w7, #1
    stp wzr, w7, [x9, #N_R]
    str w3, [sp, #8]
    cbnz w3, 3f
    mov w27, w0
    b 4f
3:  ND x6, x3
    add x7, x6, #N_L
    add x8, x6, #N_R
    cmp w4, #0
    csel x7, x7, x8, ne
    str w0, [x7]
4:  ; RB-INSERT-FIXUP for w0
    ND x9, x0
    ldr w1, [x9, #N_PAR]
    cbz w1, 9f
    ND x2, x1
    ldr w3, [x2, #N_RED]
    cbz w3, 9f
    ldr w4, [x2, #N_PAR]
    ND x5, x4
    ldp w6, w7, [x5, #N_L]
    cmp w6, w1
    csel w6, w7, w6, eq             ; the uncle
    cset w8, eq                     ; the parent is a left child
    cbz w6, 5f
    ND x7, x6
    ldr w3, [x7, #N_RED]
    cbz w3, 5f
    str wzr, [x2, #N_RED]
    str wzr, [x7, #N_RED]
    mov w3, #1
    str w3, [x5, #N_RED]
    mov w0, w4
    b 4b
5:  cbz w8, 7f
    ldr w3, [x2, #N_R]
    cmp w3, w0
    b.ne 6f
    mov w0, w1
    bl Lps_rotl
6:  bl Lps_paint
    bl Lps_rotr0
    b 4b
7:  ldr w3, [x2, #N_L]
    cmp w3, w0
    b.ne 8f
    mov w0, w1
    bl Lps_rotr
8:  bl Lps_paint
    bl Lps_rotl0
    b 4b
9:  ND x9, x27
    str wzr, [x9, #N_RED]
    ldp x30, x0, [sp], #16
    and x0, x0, #0xffffffff
    ret

; parent of w0 black, grandparent red; w10 = grandparent
Lps_paint:
    ND x9, x0
    ldr w1, [x9, #N_PAR]
    ND x9, x1
    str wzr, [x9, #N_RED]
    ldr w10, [x9, #N_PAR]
    ND x9, x10
    mov w1, #1
    str w1, [x9, #N_RED]
    ret

; Rotates around w10 (the 0 forms) or w0. Keeps w0. a = the side that comes up, b = the other.
.macro ROTATE a, b
    ND x11, x10
    ldr w12, [x11, #\a]             ; y
    ND x13, x12
    ldr w14, [x13, #\b]             ; the child that changes sides
    str w14, [x11, #\a]
    cbz w14, 1f
    ND x15, x14
    str w10, [x15, #N_PAR]
1:  ldr w14, [x11, #N_PAR]
    str w14, [x13, #N_PAR]
    cbnz w14, 2f
    mov w27, w12
    b 4f
2:  ND x15, x14
    ldr w16, [x15, #N_L]
    cmp w16, w10
    b.ne 3f
    str w12, [x15, #N_L]
    b 4f
3:  str w12, [x15, #N_R]
4:  str w10, [x13, #\b]
    str w12, [x11, #N_PAR]
    ret
.endm
Lps_rotl:
    mov w10, w0
Lps_rotl0:
    ROTATE N_R, N_L
Lps_rotr:
    mov w10, w0
Lps_rotr0:
    ROTATE N_L, N_R

; Doubles the table; each bin splits by the new hash bit and keeps its order. Uses x20-x24, x27, x28.
Lps_grow:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    mov x21, x26
    ldr w20, [x19, #JS_NB]
    lsl w1, w20, #1
    ldr x0, [x19, #JS_DW]
    bl js_buckets
    mov x26, x0
    str x0, [x19, #JS_BUCKETS]
    lsl w0, w20, #1
    sub w1, w0, w0, lsr #2
    stp w0, w1, [x19, #JS_NB]
    mov w22, #0
1:  ldr x9, [x21, w22, uxtw #3]     ; first node and root
    cbz w9, 8f
    mov w0, w9
    ND x8, x0
    ldp w10, w11, [x8, #N_HASH]     ; hash, next
    cbnz w11, 2f
    lsl w12, w20, #1
    sub w12, w12, #1
    and w12, w12, w10
    str x9, [x26, w12, uxtw #3]
    b 8f
2:  stp xzr, xzr, [sp, #16]         ; {first, length} of the low and the high half
    str x9, [sp, #32]
    mov w3, #0                      ; tails
    mov w4, #0
3:  ND x8, x0
    ldp w10, w11, [x8, #N_HASH]
    str wzr, [x8, #N_NEXT]
    tst w10, w20
    b.ne 5f
    ldp w12, w13, [sp, #16]
    add w13, w13, #1
    cbnz w3, 4f
    mov w12, w0
    b 41f
4:  ND x14, x3
    str w0, [x14, #N_NEXT]
41: mov w3, w0
    stp w12, w13, [sp, #16]
    b 7f
5:  ldp w12, w13, [sp, #24]
    add w13, w13, #1
    cbnz w4, 6f
    mov w12, w0
    b 61f
6:  ND x14, x4
    str w0, [x14, #N_NEXT]
61: mov w4, w0
    stp w12, w13, [sp, #24]
7:  mov w0, w11
    cbnz w0, 3b
    mov w24, w22
    ldp w0, w1, [sp, #16]
    ldr w2, [sp, #24]
    bl Lps_half
    add w24, w22, w20
    ldp w0, w1, [sp, #24]
    ldr w2, [sp, #16]
    bl Lps_half
8:  add w22, w22, #1
    cmp w22, w20
    b.lo 1b
    ldp x29, x30, [sp], #48
    ret
; Half of a split bin: w0 first, w1 length, w2 first of the other half, w24 its bucket,
; [sp, 32] the old bucket.
Lps_half:
    cbz w0, 3f
    ldr x9, [sp, #32]
    lsr x10, x9, #32
    cbz w10, 1f
    cmp w1, #6
    b.ls 1f
    cbz w2, 2f
    mov w9, w0
    str x9, [x26, w24, uxtw #3]
    b Lps_treeify
1:  mov w9, w0
2:  str x9, [x26, w24, uxtw #3]
3:  ret
