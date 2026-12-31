; Features of the Nether: huge fungi, deltas, replace blobs, glowstone and wart spread, pillars, patchy squares and
; basalt columns. Horizon: fungus.rs, delta.rs, replace_blobs.rs, projected.rs, feature_graph.rs.
; Interface: src/inc/feature.inc. Status and proof: docs/PARITY-features2.md.
.include "feat2.inc"
.text
.p2align 2

; _f2_blockset(x0 DD*, w1 state) -> x0 BS*: all states of the state's block. Init only.
FN _f2_blockset
    ENTER
    mov x19, x0
    BLOCKOF 20, 1, 9
    ldr w9, [x19, #DD_NSTATES]
    add w9, w9, #63
    lsr w9, w9, #6
    lsl w1, w9, #3
    bl _fc_alloc
    mov x21, x0
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x0, x0, x20, lsl #6
    ldp w9, w10, [x0, #BK_FIRST]    ; first state, count
    mov x13, #1
1:  lsr w11, w9, #6
    ldr x12, [x21, x11, lsl #3]
    lsl x14, x13, x9
    orr x12, x12, x14
    str x12, [x21, x11, lsl #3]
    add w9, w9, #1
    subs w10, w10, #1
    b.ne 1b
    mov x0, x21
    LEAVE

; ---------------------------------------------------------------- delta_feature (delta.rs)
.set DE_CONTENTS, 0
.set DE_RIM, 4
.set DE_SIZE, 8
.set DE_RIMSIZE, 16
.set DE_BLOCKED, 24
FEATURE "delta_feature", _delta_compile, _delta_place
.section __TEXT,__cstring,cstring_literals
Lde0: .asciz "minecraft:bedrock"
Lde1: .asciz "minecraft:nether_bricks"
Lde2: .asciz "minecraft:nether_brick_fence"
Lde3: .asciz "minecraft:nether_brick_stairs"
Lde4: .asciz "minecraft:nether_wart"
Lde5: .asciz "minecraft:chest"
Lde6: .asciz "minecraft:spawner"
.section __DATA_CONST,__const
.p2align 3
Lde_names: .quad Lde0, Lde1, Lde2, Lde3, Lde4, Lde5, Lde6, 0
.text
FN _delta_compile
    COMPILE 32
    CFG _fc_state, "contents", DE_CONTENTS, w0
    CFG _fc_state, "rim", DE_RIM, w0
    CFG _fc_int, "size", DE_SIZE
    CFG _fc_int, "rim_size", DE_RIMSIZE
    mov x0, x19
    ldr w1, [x21, #DE_CONTENTS]
    bl _f2_blockset
    mov x22, x0
    str x22, [x21, #DE_BLOCKED]
    ADR x23, Lde_names
1:  ldr x1, [x23], #8
    cbz x1, 3f
    mov x0, x19
    bl _f2_blocks
    ldr w9, [x19, #DD_NSTATES]
    add w9, w9, #63
    lsr w9, w9, #6
    mov x10, x22
2:  ldr x11, [x0], #8
    ldr x12, [x10]
    orr x12, x12, x11
    str x12, [x10], #8
    subs w9, w9, #1
    b.ne 2b
    b 1b
3:  COMPILED

.set DL_RIMX, 0
.set DL_RIMZ, 4
.set DL_RX, 8
.set DL_RZ, 12
.set DL_RIM, 16
.set DL_DEPTH, 20
.set DL_X, 24
.set DL_Z, 28
FN _delta_place
    PLACE 32
    mov w28, #0                     ; anything placed
    stp wzr, wzr, [sp, #DL_RIMX]
    str wzr, [sp, #DL_RIM]
    mov x0, x20
    bl _wr_double
    F64 d1, 0x3feccccccccccccd      ; 0.9
    fcmp d0, d1
    b.pl 1f
    EVAL _fe_int, DE_RIMSIZE
    str w0, [sp, #DL_RIMX]
    EVAL _fe_int, DE_RIMSIZE
    str w0, [sp, #DL_RIMZ]
    ldr w9, [sp, #DL_RIMX]
    cmp w9, #0
    ccmp w0, #0, #4, ne
    cset w9, ne
    str w9, [sp, #DL_RIM]
1:  EVAL _fe_int, DE_SIZE
    str w0, [sp, #DL_RX]
    EVAL _fe_int, DE_SIZE
    str w0, [sp, #DL_RZ]
    str wzr, [sp, #DL_DEPTH]
2:  ldr w9, [sp, #DL_DEPTH]
    ldr w10, [sp, #DL_RX]
    cmp w10, w9
    csel w10, w10, w9, lt
    neg w10, w10
    str w10, [sp, #DL_X]
3:  ldr w9, [sp, #DL_DEPTH]
    ldr w10, [sp, #DL_X]
    cmp w10, #0
    cneg w10, w10, lt
    sub w10, w9, w10                ; z = depth - |x|
    ldr w9, [sp, #DL_RZ]
    cmp w10, w9
    b.gt 4f
    str w10, [sp, #DL_Z]
    add w26, w24, w10
    bl Lde_at
    ldr w10, [sp, #DL_Z]
    cbz w10, 4f
    sub w26, w24, w10
    bl Lde_at
4:  ldr w10, [sp, #DL_X]
    add w10, w10, #1
    str w10, [sp, #DL_X]
    ldr w9, [sp, #DL_DEPTH]
    ldr w11, [sp, #DL_RX]
    cmp w11, w9
    csel w11, w11, w9, lt
    cmp w10, w11
    b.le 3b
    ldp w10, w11, [sp, #DL_RX]
    cmp w10, w11
    csel w10, w10, w11, gt
    add w9, w9, #1
    str w9, [sp, #DL_DEPTH]
    cmp w9, w10
    b.le 2b
    mov w0, w28
    LEAVE
; place_at: x from DL_X, w26 = z
Lde_at:
    str x30, [x29, #160]
    ldr w9, [sp, #DL_X]
    add w25, w22, w9
    bl Lde_clear
    cbz w0, 9f
    ldr w9, [sp, #DL_RIM]
    cbz w9, 1f
    ldr w4, [x21, #DE_RIM]
    SET w25, w23, w26, w4, 3
    mov w28, #1
1:  ldp w9, w10, [sp, #DL_RIMX]
    add w25, w25, w9
    add w26, w26, w10
    bl Lde_clear
    cbz w0, 9f
    ldr w4, [x21, #DE_CONTENTS]
    SET w25, w23, w26, w4, 3
    mov w28, #1
9:  ldr x30, [x29, #160]
    ret
; is_clear at w25, w23, w26: not a blocked block, air above and none on the other sides
Lde_clear:
    str x30, [x29, #168]
    GET w25, w23, w26
    ldr x9, [x21, #DE_BLOCKED]
    BSHAS x9, 0, 10, 11
    b.ne 8f
    mov x27, #0
1:  GETDIR x27, w25, w23, w26
    SFLAGS 9, 0, x19
    and w9, w9, #SFL_AIR
    cmp w27, #1
    cset w10, eq
    cmp w9, w10
    b.ne 8f
    add x27, x27, #1
    cmp x27, #6
    b.lo 1b
    mov w0, #1
    ldr x30, [x29, #168]
    ret
8:  mov w0, #0
    ldr x30, [x29, #168]
    ret

; ---------------------------------------------------------------- netherrack_replace_blobs (replace_blobs.rs)
.set RB_STATE, 0
.set RB_RADIUS, 8
.set RB_TARGET, 16
FEATURE "netherrack_replace_blobs", _replace_blobs_compile, _replace_blobs_place
FN _replace_blobs_compile
    COMPILE 32
    CFG _fc_state, "target", RB_STATE, w0
    mov x0, x19
    ldr w1, [x21, #RB_STATE]
    bl _f2_blockset
    str x0, [x21, #RB_TARGET]
    CFG _fc_state, "state", RB_STATE, w0
    CFG _fc_int, "radius", RB_RADIUS
    COMPILED

.set RL_RX, 0
.set RL_RY, 4
.set RL_RZ, 8
.set RL_MAX, 12
.set RL_MAXX, 16
.set RL_MAXY, 20
.set RL_Z, 24
FN _replace_blobs_place
    PLACE 32
    ldp w9, w10, [x19, #DW_MINY]
    add w9, w9, #1
    sub w10, w10, #1
    cmp w23, w9
    csel w23, w23, w9, gt
    cmp w23, w10
    csel w23, w23, w10, lt
1:  ldr w9, [x19, #DW_MINY]
    add w9, w9, #1
    cmp w23, w9
    b.le 8f
    GET w22, w23, w24
    ldr x9, [x21, #RB_TARGET]
    BSHAS x9, 0, 10, 11
    b.ne 2f
    sub w23, w23, #1
    b 1b
8:  RETURN 0
2:  mov w28, #0
    EVAL _fe_int, RB_RADIUS
    str w0, [sp, #RL_RX]
    EVAL _fe_int, RB_RADIUS
    str w0, [sp, #RL_RY]
    EVAL _fe_int, RB_RADIUS
    str w0, [sp, #RL_RZ]
    ldp w9, w10, [sp, #RL_RX]
    cmp w9, w10
    csel w9, w9, w10, gt
    cmp w9, w0
    csel w9, w9, w0, gt
    str w9, [sp, #RL_MAX]
    mov w25, #0                     ; depth
3:  ldr w9, [sp, #RL_RX]
    cmp w9, w25
    csel w9, w9, w25, lt
    str w9, [sp, #RL_MAXX]
    neg w26, w9                     ; x
4:  cmp w26, #0
    cneg w9, w26, lt
    sub w9, w25, w9
    ldr w10, [sp, #RL_RY]
    cmp w10, w9
    csel w10, w10, w9, lt
    str w10, [sp, #RL_MAXY]
    neg w27, w10                    ; y
5:  cmp w26, #0
    cneg w9, w26, lt
    cmp w27, #0
    cneg w10, w27, lt
    sub w9, w25, w9
    sub w9, w9, w10
    ldr w10, [sp, #RL_RZ]
    cmp w9, w10
    b.gt 6f
    str w9, [sp, #RL_Z]
    add w3, w24, w9
    bl Lrb_one
    ldr w9, [sp, #RL_Z]
    cbz w9, 6f
    sub w3, w24, w9
    bl Lrb_one
6:  add w27, w27, #1
    ldr w9, [sp, #RL_MAXY]
    cmp w27, w9
    b.le 5b
    add w26, w26, #1
    ldr w9, [sp, #RL_MAXX]
    cmp w26, w9
    b.le 4b
    add w25, w25, #1
    ldr w9, [sp, #RL_MAX]
    cmp w25, w9
    b.le 3b
    mov w0, w28
    LEAVE
; one block: x and y offsets w26, w27, z in w3
Lrb_one:
    stp x30, x3, [x29, #160]
    add w1, w22, w26
    add w2, w23, w27
    mov x0, x19
    bl _dc_get
    ldr x9, [x21, #RB_TARGET]
    BSHAS x9, 0, 10, 11
    b.eq 1f
    ldr w3, [x29, #168]
    add w1, w22, w26
    add w2, w23, w27
    ldr w4, [x21, #RB_STATE]
    mov w5, #3
    mov x0, x19
    bl _dc_set
    mov w28, #1
1:  ldr x30, [x29, #160]
    ret

; ---------------------------------------------------------------- random_neighbor_spread (feature_graph.rs)
.set NB_BLOCK, 0
.set NB_NEAR, 8
.set NB_REPL, 16
.set NB_COUNT, 24
.set NB_XZ, 32
.set NB_Y, 40
FEATURE "random_neighbor_spread", _neighbor_spread_compile, _neighbor_spread_place
FN _neighbor_spread_compile
    COMPILE 48
    CFG _fc_prov, "block", NB_BLOCK
    CFG _fc_blocks, "accepted_neighbors", NB_NEAR
    CFG _fc_pred, "can_replace", NB_REPL
    CFG _fc_int, "attempts", NB_COUNT
    CFG _fc_int, "xz_offset", NB_XZ
    CFG _fc_int, "y_offset", NB_Y
    COMPILED

FN _neighbor_spread_place
    PLACE 16
    EVAL _fe_state, NB_BLOCK
    SET w22, w23, w24, w0, 2
    EVAL _fe_int, NB_COUNT
    str w0, [sp]
    cmp w0, #0
    b.le 9f
1:  EVAL _fe_int, NB_XZ
    add w25, w22, w0
    EVAL _fe_int, NB_Y
    add w26, w23, w0
    EVAL _fe_int, NB_XZ
    add w27, w24, w0
    EVAL _fe_pred, NB_REPL, w25, w26, w27
    cbz w0, 4f
    mov x28, #0                     ; direction
    str wzr, [sp, #4]               ; accepted neighbours
2:  GETDIR x28, w25, w26, w27
    ldr x9, [x21, #NB_NEAR]
    BSHAS x9, 0, 10, 11
    b.eq 3f
    ldr w9, [sp, #4]
    cbnz w9, 4f                     ; a second one
    mov w9, #1
    str w9, [sp, #4]
3:  add x28, x28, #1
    cmp x28, #6
    b.lo 2b
    ldr w9, [sp, #4]
    cbz w9, 4f
    EVAL _fe_state, NB_BLOCK, w25, w26, w27
    SET w25, w26, w27, w0, 2
4:  ldr w9, [sp]
    subs w9, w9, #1
    str w9, [sp]
    b.ne 1b
9:  RETURN 1

; ---------------------------------------------------------------- single_block_pillar (feature_graph.rs)
.set SP2_BLOCK, 0
.set SP2_REPL, 8
.set SP2_CAP, 16
.set SP2_STEP, 24
.set SP2_CHANCE, 28
FEATURE "single_block_pillar", _pillar_compile, _pillar_place
FN _pillar_compile
    COMPILE 32
    CFG _fc_prov, "block", SP2_BLOCK
    fmov s0, #1.0
    str s0, [x21, #SP2_CHANCE]
    mov x0, x20
    CSTR x1, "can_replace"
    bl _jd_get
    cbz x0, 1f
    mov x1, x0
    mov x0, x19
    bl _fc_pred
    str x0, [x21, #SP2_REPL]
1:  mov x0, x20
    CSTR x1, "direction"
    bl _jd_need
    CSTR x1, "up"
    bl _jd_is
    cmp w0, #0
    mov w9, #1
    cneg w9, w9, eq
    str w9, [x21, #SP2_STEP]
    mov x0, x20
    CSTR x1, "chance_to_continue"
    bl _jd_get
    cbz x0, 2f
    bl _jd_f64
    fcvt s0, d0
    str s0, [x21, #SP2_CHANCE]
2:  mov x0, x20
    CSTR x1, "cap_feature"
    bl _jd_get
    cbz x0, 3f
    mov x1, x0
    mov x0, x19
    bl _fc_placed
    str x0, [x21, #SP2_CAP]
3:  COMPILED

FN _pillar_place
    PLACE
    ldr w25, [x21, #SP2_STEP]
1:  ldr x9, [x21, #SP2_REPL]
    cbz x9, 2f
    EVAL _fe_pred, SP2_REPL
    cbz w0, 3f
2:  RFLOAT
    ldr s1, [x21, #SP2_CHANCE]
    fcmp s0, s1
    b.ge 3f
    ldp w9, w10, [x19, #DW_MINY]
    cmp w23, w9
    b.lt 3f
    cmp w23, w10
    b.ge 3f
    EVAL _fe_state, SP2_BLOCK
    SET w22, w23, w24, w0, 2
    add w23, w23, w25
    b 1b
3:  sub w23, w23, w25
    ldr x9, [x21, #SP2_CAP]
    cbz x9, 4f
    EVAL _fe_place, SP2_CAP
4:  RETURN 1

; ---------------------------------------------------------------- projected_random_patchy_square (projected.rs)
.set PQ_BLOCK, 0
.set PQ_THROUGH, 8
.set PQ_SIZE, 16
.set PQ_MAX, 24
FEATURE "projected_random_patchy_square", _patchy_compile, _patchy_place
FN _patchy_compile
    COMPILE 32
    CFG _fc_prov, "block", PQ_BLOCK
    CFG _fc_int, "size", PQ_SIZE
    CFG _fc_pred, "project_through", PQ_THROUGH
    CFGNUM _jd_i32, "max_projection_height", PQ_MAX, w0
    COMPILED

FN _patchy_place
    PLACE 32
    EVAL _fe_int, PQ_SIZE
    madd w9, w0, w0, wzr
    add w9, w9, #1
    stp w0, w9, [sp]                ; size, bound
    neg w25, w0                     ; dx
1:  ldr w9, [sp]
    neg w26, w9                     ; dz
2:  ldr w9, [sp, #4]
    RBOUND w9
    mul w10, w25, w26
    cmp w10, #0
    cneg w10, w10, lt               ; |dx| * |dz|
    ldr w9, [sp, #4]
    sub w9, w9, w10
    cmp w0, w9
    b.ge 6f
    mov w27, w23                    ; y
    ldr w28, [x21, #PQ_MAX]
3:  add w3, w22, w25
    sub w4, w27, #1
    add w5, w24, w26
    EVAL _fe_pred, PQ_THROUGH, w3, w4, w5
    cbz w0, 4f
    sub w27, w27, #1
    subs w28, w28, #1
    b.gt 3b
4:  add w3, w22, w25
    add w5, w24, w26
    EVAL _fe_state_opt, PQ_BLOCK, w3, w27, w5
    tbnz w0, #31, 6f
    add w10, w22, w25
    add w11, w24, w26
    SET w10, w27, w11, w0, 2
6:  ldr w9, [sp]
    add w26, w26, #1
    cmp w26, w9
    b.le 2b
    add w25, w25, #1
    cmp w25, w9
    b.le 1b
    RETURN 1

; ---------------------------------------------------------------- stepped_column_cluster (projected.rs)
.set CC_BLOCK, 0
.set CC_THROUGH, 8
.set CC_REPL, 16
.set CC_NOTON, 24
.set CC_REACH, 32
.set CC_COUNT, 40
.set CC_COLREACH, 48
.set CC_HEIGHT, 56
FEATURE "stepped_column_cluster", _columns_compile, _columns_place
FN _columns_compile
    COMPILE 64
    CFG _fc_prov, "block", CC_BLOCK
    CFG _fc_blocks, "cannot_place_on", CC_NOTON
    CFG _fc_int, "cluster_reach", CC_REACH
    CFG _fc_int, "column_count", CC_COUNT
    CFG _fc_int, "column_reach", CC_COLREACH
    CFG _fc_int, "height", CC_HEIGHT
    CFG _fc_pred, "continue_through", CC_THROUGH
    CFG _fc_pred, "can_replace", CC_REPL
    COMPILED

.set CL_HEIGHT, 0
.set CL_REACH, 4
.set CL_COUNT, 8
.set CL_ANY, 12
.set CL_X, 16                       ; the column's origin
.set CL_Y, 20
.set CL_Z, 24
.set CL_BY, 28                      ; its height
.set CL_CR, 32                      ; its reach
.set CL_DX, 36
.set CL_DZ, 40
.set CL_LIMIT, 44
FN _columns_place
    PLACE 48
    mov w25, w22
    mov w26, w23
    mov w27, w24
    bl Lcc_can
    cbz w0, 9f
    EVAL _fe_int, CC_HEIGHT
    str w0, [sp, #CL_HEIGHT]
    EVAL _fe_int, CC_REACH
    ldr w9, [sp, #CL_HEIGHT]
    cmp w0, w9
    csel w0, w0, w9, lt
    str w0, [sp, #CL_REACH]
    EVAL _fe_int, CC_COUNT
    stp w0, wzr, [sp, #CL_COUNT]
    cmp w0, #0
    b.le 9f
1:  ldr w9, [sp, #CL_REACH]
    lsl w9, w9, #1
    add w9, w9, #1
    RBOUND w9
    ldr w9, [sp, #CL_REACH]
    sub w9, w22, w9
    add w9, w9, w0
    str w9, [sp, #CL_X]
    RBOUND #1
    add w9, w23, w0
    str w9, [sp, #CL_Y]
    ldr w9, [sp, #CL_REACH]
    lsl w9, w9, #1
    add w9, w9, #1
    RBOUND w9
    ldr w9, [sp, #CL_REACH]
    sub w9, w24, w9
    add w9, w9, w0
    str w9, [sp, #CL_Z]
    subs w9, w9, w24                ; Manhattan distance to the origin
    cneg w9, w9, lt
    ldp w10, w11, [sp, #CL_X]
    subs w10, w10, w22
    cneg w10, w10, lt
    subs w11, w11, w23
    cneg w11, w11, lt
    add w9, w9, w10
    add w9, w9, w11
    ldr w10, [sp, #CL_HEIGHT]
    subs w10, w10, w9
    b.lt 2f
    str w10, [sp, #CL_BY]
    EVAL _fe_int, CC_COLREACH
    str w0, [sp, #CL_CR]
    bl Lcc_column
2:  ldr w9, [sp, #CL_COUNT]
    subs w9, w9, #1
    str w9, [sp, #CL_COUNT]
    b.ne 1b
    ldr w0, [sp, #CL_ANY]
    LEAVE
9:  RETURN 0

; can_place_at w25, w26, w27 -> w0
Lcc_can:
    str x30, [x29, #168]
    EVAL _fe_pred, CC_REPL, w25, w26, w27
    cbz w0, 1f
    sub w2, w26, #1
    GET w25, w2, w27
    SFLAGS 9, 0, x19
    tbnz w9, #0, 2f                 ; SFL_AIR
    ldr x9, [x21, #CC_NOTON]
    BSHAS x9, 0, 10, 11
    cset w0, eq
1:  ldr x30, [x29, #168]
    ret
2:  mov w0, #0
    b 1b

; place_column: a square of columns around CL_X, CL_Y, CL_Z
Lcc_column:
    str x30, [x29, #160]
    ldr w9, [sp, #CL_CR]
    neg w9, w9
    str w9, [sp, #CL_DZ]
1:  ldr w9, [sp, #CL_CR]
    neg w9, w9
    str w9, [sp, #CL_DX]
2:  ldp w9, w10, [sp, #CL_DX]
    ldp w25, w26, [sp, #CL_X]
    ldr w27, [sp, #CL_Z]
    add w25, w25, w9                ; the cursor
    add w27, w27, w10
    cmp w9, #0
    cneg w9, w9, lt
    cmp w10, #0
    cneg w10, w10, lt
    add w28, w9, w10                ; limit
    str w28, [sp, #CL_LIMIT]
    EVAL _fe_pred, CC_REPL, w25, w26, w27
    cbz w0, 4f
3:  ldr w9, [x19, #DW_MINY]         ; find_surface
    add w9, w9, #1
    cmp w26, w9
    b.le 8f
    cmp w28, #0
    b.le 8f
    sub w28, w28, #1
    bl Lcc_can
    cbnz w0, 5f
    sub w26, w26, #1
    b 3b
4:  ldr w9, [x19, #DW_TOPY]         ; find_air
    cmp w26, w9
    b.ge 8f
    cmp w28, #0
    b.le 8f
    sub w28, w28, #1
    GET w25, w26, w27
    ldr x9, [x21, #CC_NOTON]
    BSHAS x9, 0, 10, 11
    b.ne 8f
    SFLAGS 9, 0, x19
    tbnz w9, #0, 5f
    add w26, w26, #1
    b 4b
5:  ldr w28, [sp, #CL_BY]
    ldr w9, [sp, #CL_LIMIT]
    subs w28, w28, w9, lsr #1
    b.lt 8f
6:  EVAL _fe_pred, CC_REPL, w25, w26, w27
    cbz w0, 7f
    EVAL _fe_state, CC_BLOCK, w25, w26, w27
    SET w25, w26, w27, w0, 3
    mov w9, #1
    str w9, [sp, #CL_ANY]
    b 61f
7:  EVAL _fe_pred, CC_THROUGH, w25, w26, w27
    cbz w0, 8f
61: add w26, w26, #1
    subs w28, w28, #1
    b.ge 6b
8:  ldr w10, [sp, #CL_CR]
    ldr w9, [sp, #CL_DX]
    add w9, w9, #1
    str w9, [sp, #CL_DX]
    cmp w9, w10
    b.le 2b
    ldr w9, [sp, #CL_DZ]
    add w9, w9, #1
    str w9, [sp, #CL_DZ]
    cmp w9, w10
    b.le 1b
    ldr x30, [x29, #160]
    ret

; ---------------------------------------------------------------- huge_fungus (fungus.rs)
.set HF_BASEBLK, 0                  ; block ids
.set HF_HATBLK, 4
.set HF_STEM, 8
.set HF_HAT, 12
.set HF_DECOR, 16
.set HF_PLANTED, 20
.set HF_REPL, 24
.set HF_AIR, 32
.set HF_VINES, 36                   ; 1: the hat is nether wart
.set HF_PLANT, 40
.set HF_AGES, 44                    ; weeping vines of age 23, 24, 25
FEATURE "huge_fungus", _fungus_compile, _fungus_place
.section __TEXT,__cstring,cstring_literals
Lhf23: .asciz "23"
Lhf24: .asciz "24"
Lhf25: .asciz "25"
.section __DATA_CONST,__const
.p2align 3
Lhf_ages: .quad Lhf23, Lhf24, Lhf25
.section __TEXT,__const
.p2align 2
; chances of decoration, hat and vines: inside, corner, edge
Lhf_odds:
    .single 0.1, 0.2, 0.1,  0.01, 0.7, 0.083,  5.0e-4, 0.98, 0.07
.text
FN _fungus_compile
    COMPILE 64
    CFG _fc_state, "valid_base_block", HF_BASEBLK, w0
    ldr w0, [x21, #HF_BASEBLK]
    BLOCKOF 9, 0, 10
    str w9, [x21, #HF_BASEBLK]
    CFG _fc_state, "stem_state", HF_STEM, w0
    CFG _fc_state, "hat_state", HF_HAT, w0
    ldr w0, [x21, #HF_HAT]
    BLOCKOF 9, 0, 10
    str w9, [x21, #HF_HATBLK]
    CFG _fc_state, "decor_state", HF_DECOR, w0
    CFG _fc_pred, "replaceable_blocks", HF_REPL
    mov x0, x20
    CSTR x1, "planted"
    bl _jd_get
    cbz x0, 1f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_TRUE
    cset w9, eq
    str w9, [x21, #HF_PLANTED]
1:  CFGST "minecraft:air", HF_AIR
    CFGST "minecraft:weeping_vines_plant", HF_PLANT
    CSTR x0, "minecraft:nether_wart_block"
    bl _f2_state
    BLOCKOF 9, 0, 10
    ldr w10, [x21, #HF_HATBLK]
    cmp w9, w10
    cset w9, eq
    str w9, [x21, #HF_VINES]
    mov x22, #0
2:  CSTR x0, "minecraft:weeping_vines"
    bl _f2_state
    ADR x9, Lhf_ages
    ldr x2, [x9, x22, lsl #3]
    CSTR x1, "age"
    bl _f2_with
    tbnz w0, #31, 9f
    add x9, x21, x22, lsl #2
    str w0, [x9, #HF_AGES]
    add x22, x22, #1
    cmp x22, #3
    b.lo 2b
    COMPILED
9:  CSTR x0, "features: weeping_vines has no age 23 to 25"
    bl _rt_panic

.set FL_HUGE, 0
.set FL_HATH, 4
.set FL_START, 8
.set FL_R, 12
.set FL_X, 16                       ; the block being looked at
.set FL_Y, 20
.set FL_Z, 24
.set FL_VY, 28                      ; vines: y, goal, step
.set FL_GOAL, 32
.set FL_STEP, 36
FN _fungus_place
    PLACE 48
    sub w2, w23, #1
    GET w22, w2, w24
    BLOCKOF 9, 0, 10
    ldr w10, [x21, #HF_BASEBLK]
    cmp w9, w10
    b.ne 9f
    RBOUND #10
    add w25, w0, #4                 ; height
    RBOUND #12
    cmp w0, #0
    lsl w9, w25, #1
    csel w25, w9, w25, eq
    str wzr, [sp, #FL_HUGE]
    ldr w9, [x21, #HF_PLANTED]
    cbnz w9, 1f
    ldr x9, [x19, #DW_WG]
    ldr w9, [x9, #WG_HEIGHT]        ; getGenDepth, against the absolute y
    add w10, w23, w25
    add w10, w10, #1
    cmp w10, w9
    b.ge 9f
    RFLOAT
    F32 s1, 0x3d75c28f              ; 0.06
    fcmp s0, s1
    cset w9, mi
    str w9, [sp, #FL_HUGE]
1:  ldr w4, [x21, #HF_AIR]
    SET w22, w23, w24, w4, 260
; stem
    ldr w27, [sp, #FL_HUGE]
    neg w27, w27                    ; dx
2:  ldr w28, [sp, #FL_HUGE]
    neg w28, w28                    ; dz
3:  mov w26, #0                     ; dy
4:  mov w0, #1
    bl Lhf_replaceable
    cbz w0, 6f
    ldr w9, [x21, #HF_PLANTED]
    cbz w9, 5f
    bl Lhf_destroy
    b 51f
5:  ldr w9, [sp, #FL_HUGE]          ; the corners of a huge stem have holes
    cbz w9, 51f
    tst w27, w28                    ; both -1 or 1: bit 0 set in both
    b.eq 51f
    RFLOAT
    F32 s1, 0x3dcccccd              ; 0.1
    fcmp s0, s1
    b.pl 6f
51: ldr w4, [x21, #HF_STEM]
    bl Lhf_set
6:  add w26, w26, #1
    cmp w26, w25
    b.lt 4b
    ldr w9, [sp, #FL_HUGE]
    add w28, w28, #1
    cmp w28, w9
    b.le 3b
    add w27, w27, #1
    cmp w27, w9
    b.le 2b
; hat
    mov w9, #3
    udiv w9, w25, w9
    add w9, w9, #1
    RBOUND w9
    add w9, w0, #5
    cmp w9, w25
    csel w9, w9, w25, lt
    sub w26, w25, w9                ; dy from start to height
    stp w9, w26, [sp, #FL_HATH]
7:  RBOUND #3
    sub w9, w25, w0
    cmp w26, w9
    mov w10, #1
    cinc w10, w10, lt               ; radius 2 or 1
    ldp w9, w11, [sp, #FL_HATH]
    cmp w9, #8
    b.le 71f
    add w11, w11, #4
    cmp w26, w11
    mov w11, #3
    csel w10, w11, w10, lt
71: ldr w9, [sp, #FL_HUGE]
    add w10, w10, w9
    str w10, [sp, #FL_R]
    neg w27, w10
72: ldr w28, [sp, #FL_R]
    neg w28, w28
73: mov w0, #0
    bl Lhf_replaceable
    cbz w0, 78f
    ldr w9, [x21, #HF_PLANTED]
    cbz w9, 74f
    bl Lhf_destroy
74: ldr w9, [sp, #FL_R]
    cmp w27, #0
    cneg w10, w27, lt
    cmp w10, w9
    cset w10, eq                    ; edge in x
    cmp w28, #0
    cneg w11, w28, lt
    cmp w11, w9
    cset w11, eq                    ; edge in z
    orr w12, w10, w11
    and w11, w10, w11               ; corner
    cmp w26, w25
    csinc w12, w12, wzr, ne         ; 0: inside
    ldr w9, [sp, #FL_START]
    add w9, w9, #3
    cmp w26, w9
    b.ge 75f
    cbz w12, 78f                    ; the three lowest layers are hollow
    bl Lhf_drop
    b 78f
75: mov w9, #2                      ; row: inside 0, corner 1, edge 2
    sub w9, w9, w11
    cmp w12, #0
    csel w9, wzr, w9, eq
    bl Lhf_block
78: ldr w9, [sp, #FL_R]
    add w28, w28, #1
    cmp w28, w9
    b.le 73b
    add w27, w27, #1
    cmp w27, w9
    b.le 72b
    add w26, w26, #1
    cmp w26, w25
    b.le 7b
    RETURN 1
9:  RETURN 0

; Sets FL_X.. to the origin plus w27, w26, w28. w0 = may the block there be replaced; in w0: 1 plants as well
Lhf_replaceable:
    stp x30, x0, [x29, #160]
    add w1, w22, w27
    add w2, w23, w26
    add w3, w24, w28
    stp w1, w2, [sp, #FL_X]
    str w3, [sp, #FL_Z]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    ubfx w0, w9, #9, #1             ; SFL_REPLACEABLE
    cbnz w0, 1f
    ldr w9, [x29, #168]
    cbz w9, 1f
    ldp w3, w4, [sp, #FL_X]
    ldr w5, [sp, #FL_Z]
    EVAL _fe_pred, HF_REPL, w3, w4, w5
1:  ldr x30, [x29, #160]
    ret
; planted: destroys the block at FL_X.. when there is something below it
Lhf_destroy:
    str x30, [x29, #160]
    bl Lhf_below
    SFLAGS 9, 0, x19
    tbnz w9, #0, 1f
    ldp w1, w2, [sp, #FL_X]
    ldr w3, [sp, #FL_Z]
    mov x0, x19
    bl _dc_destroy
1:  ldr x30, [x29, #160]
    ret
Lhf_below:
    ldp w1, w2, [sp, #FL_X]
    sub w2, w2, #1
    ldr w3, [sp, #FL_Z]
    mov x0, x19
    b _dc_get
; FL_X.. = state w4
Lhf_set:
    ldp w1, w2, [sp, #FL_X]
    ldr w3, [sp, #FL_Z]
    mov w5, #3
    mov x0, x19
    b _dc_set
; hat_block with row w9 of the odds
Lhf_block:
    str x30, [x29, #160]
    ADR x10, Lhf_odds
    add w9, w9, w9, lsl #1
    add x10, x10, w9, uxtw #2
    str x10, [x29, #168]
    RFLOAT
    ldr x10, [x29, #168]
    ldr s1, [x10]
    fcmp s0, s1
    b.pl 1f
    ldr w4, [x21, #HF_DECOR]
    bl Lhf_set
    b 9f
1:  RFLOAT
    ldr x10, [x29, #168]
    ldr s1, [x10, #4]
    fcmp s0, s1
    b.pl 9f
    ldr w4, [x21, #HF_HAT]
    bl Lhf_set
    RFLOAT
    ldr w9, [x21, #HF_VINES]
    cbz w9, 9f
    ldr x10, [x29, #168]
    ldr s1, [x10, #8]
    fcmp s0, s1
    b.pl 9f
    bl Lhf_vines
9:  ldr x30, [x29, #160]
    ret
; hat_drop: the hanging rim
Lhf_drop:
    str x30, [x29, #160]
    bl Lhf_below
    BLOCKOF 9, 0, 10
    ldr w10, [x21, #HF_HATBLK]
    cmp w9, w10
    b.eq 1f
    RFLOAT
    fcvt d0, s0
    F64 d1, 0x3fc3333333333333      ; 0.15
    fcmp d0, d1
    b.pl 9f
    ldr w4, [x21, #HF_HAT]
    bl Lhf_set
    ldr w9, [x21, #HF_VINES]
    cbz w9, 9f
    RBOUND #11
    cbnz w0, 9f
    bl Lhf_vines
    b 9f
1:  ldr w4, [x21, #HF_HAT]
    bl Lhf_set
9:  ldr x30, [x29, #160]
    ret
; weeping_vines below the hat block at FL_X..
Lhf_vines:
    str x30, [x29, #168]
    ldr w9, [sp, #FL_Y]
    sub w9, w9, #1
    str w9, [sp, #FL_VY]
    bl Lhf_vineair
    cbz w0, 9f
    RBOUND #5
    add w9, w0, #1
    str w9, [sp, #FL_GOAL]
    RBOUND #7
    ldr w9, [sp, #FL_GOAL]
    cmp w0, #0
    lsl w10, w9, #1
    csel w9, w10, w9, eq
    stp w9, wzr, [sp, #FL_GOAL]
1:  bl Lhf_vineair
    cbz w0, 4f
    ldp w9, w10, [sp, #FL_GOAL]
    cmp w9, w10
    b.eq 2f
    ldr w9, [sp, #FL_VY]
    sub w9, w9, #1
    str w9, [sp, #FL_VY]
    bl Lhf_vineair
    ldr w9, [sp, #FL_VY]
    add w9, w9, #1
    str w9, [sp, #FL_VY]
    cbnz w0, 3f
2:  RBOUND #3                       ; the tip
    add x9, x21, w0, uxtw #2
    ldr w4, [x9, #HF_AGES]
    bl Lhf_vineset
    b 9f
3:  ldr w4, [x21, #HF_PLANT]
    bl Lhf_vineset
4:  ldr w9, [sp, #FL_VY]
    sub w9, w9, #1
    str w9, [sp, #FL_VY]
    ldp w9, w10, [sp, #FL_GOAL]
    add w10, w10, #1
    str w10, [sp, #FL_STEP]
    cmp w10, w9
    b.le 1b
9:  ldr x30, [x29, #168]
    ret
Lhf_vineset:
    ldr w1, [sp, #FL_X]
    ldr w2, [sp, #FL_VY]
    ldr w3, [sp, #FL_Z]
    mov w5, #2
    mov x0, x19
    b _dc_set
; w0 = is there air at FL_X, FL_VY, FL_Z
Lhf_vineair:
    str x30, [sp, #40]
    ldr w1, [sp, #FL_X]
    ldr w2, [sp, #FL_VY]
    ldr w3, [sp, #FL_Z]
    mov x0, x19
    bl _dc_get
    SFLAGS 9, 0, x19
    and w0, w9, #SFL_AIR
    ldr x30, [sp, #40]
    ret
