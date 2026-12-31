; Explosions: which blocks go, in which order, who is hurt and pushed, fire, and primed TNT.
; Follows Horizon's horizon-client/src/game/entities/{explosion,explosion_detonate,explosion_settings,tnt}.rs,
; horizon-core/src/java_hash_map.rs (block order) and horizon-gameplay/src/tnt.rs.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "advance.inc"
.include "ge.inc"

; ---------------------------------------------------------------- interface
; w1 of _explode: low 3 bits what happens to blocks, then flags.
.set XB_KEEP, 0
.set XB_DESTROY, 1          ; every block drops
.set XB_DECAY, 2            ; drops decay with the radius
.set XB_TRIGGER, 3          ; wind charge: blocks react, none breaks
.set XF_FIRE, 8
.set XF_PORTAL, 16          ; TNT that used a portal spares nether portals
.set XF_RAIL, 32            ; TNT minecart spares rails and what they lie on
.set XF_WITHERCAP, 64       ; dangerous wither skull: resistance capped at 0.8
.set XF_WIND, 128           ; wind charge calculator: no damage, own resistance
.set XF_RESPAWN, 512        ; damage type bad_respawn_point
.set XF_SHOT, 16384         ; its source is a projectile: sculk hears who shot it, too
.set XF_HIVES, 1024         ; lets the bees out of hives (with_hive_emptying_blast)
.comm _xpl_blast, 4, 2      ; u32 for the hook SPILL: 1 while a blast takes blocks away, | 2 with XF_HIVES

; XC: optional callbacks and settings. Any field may be 0.
.set XC_CTX, 0
.set XC_EMIT, 8             ; fn(ctx, w1 x, w2 y, w3 z, w4 state, s0 decay radius or 0), before the block goes
.set XC_TRIGGER, 16         ; fn(ctx, w1 x, w2 y, w3 z, w4 state)
.set XC_KBRES, 24           ; fn(ctx, EN*) -> d0 explosion knockback resistance 0..1
.set XC_PLAYER, 32          ; XP* local player
.set XC_CAUSER, 40          ; EN*, 1 = the player, 0 = worked out from the source
.set XC_DMG, 48             ; damage type id + 1
.set XC_RESIST_ON, 52       ; one block has its own resistance (respawn anchor in water)
.set XC_RPOS, 56            ; i32[3]
.set XC_RVAL, 68            ; f32
.set XC_KNOCK, 72           ; f32 player knockback multiplier, 0 = 1.0
.set XC_SPARE, 80           ; fn(ctx, EN*) -> 1 if it ignores blasts
.set XC_FX, 88              ; fn(ctx, w1 bits: 1 small burst, 2 wind charge, 4 w2 and s3 are given; w2 blocks, d0-d2 centre, s3 radius)
.set XC_SIZE, 96

; XP: what a blast or a projectile needs to know about the local player.
.set XP_POS, 0              ; f64[3] feet
.set XP_WIDTH, 24           ; f32
.set XP_HEIGHT, 28
.set XP_EYE, 32
.set XP_FLAGS, 36           ; 1 spectator, 2 creative and flying, 4 the blast's source (spared)
.set XP_VT, 40              ; VT*
.set XP_PUSH, 48            ; f64[3], pushes are added here
.set XP_KBRES, 72           ; f64 explosion knockback resistance
.set XP_HURT, 80            ; f32 damage of the last blast
.set XP_YAW, 84             ; f32, for projectiles
.set XP_PITCH, 88
.set XP_SIZE, 96

; RH: result of _xpl_ray
.set RH_LOC, 0              ; f64[3]
.set RH_POS, 24             ; i32[3]
.set RH_FACE, 36
.set RH_INSIDE, 40
.set RH_STATE, 44
.set RH_SIZE, 48

; _xpl_rules
.set XR_GRIEF, 1            ; mob_griefing
.set XR_BLOCKDECAY, 2       ; block_explosion_drop_decay
.set XR_MOBDECAY, 4         ; mob_explosion_drop_decay
.set XR_TNTDECAY, 8         ; tnt_explosion_drop_decay
.set XR_TNT, 16             ; tnt_explodes
.set XR_NOMONSTERS, 32      ; spawn_monsters is off (ender pearls bring no endermites)

; Causes for _explode_as
.set XK_TNT, 0
.set XK_CREEPER, 1
.set XK_CHARGED_CREEPER, 2
.set XK_BED, 3
.set XK_ANCHOR, 4
.set XK_CRYSTAL, 5
.set XK_WITHER_SPAWN, 6
.set XK_WITHER_SKULL, 7
.set XK_WITHER_SKULL_BLUE, 8
.set XK_FIREBALL, 9
.set XK_WIND, 10
.set XK_BREEZE_WIND, 11
.set XK_TNT_MINECART, 12
.set XK_COUNT, 13

.set RAYS, 1352             ; cells of a 16x16x16 shell

; ---------------------------------------------------------------- constants
.section __TEXT,__const
    .p2align 3
Leps:       .double 1.0e-7
Lthou:      .double 0.001
Lmin_dir:   .double 1.0e-4
Lseven:     .double 7.0
Ldown:      .double 0.04
Lp7:        .double 0.7
Leye_tnt:   .double 0.0
Lstep:      .float 0.22500001
Lp3:        .float 0.3
Lp6:        .float 0.6
Lp7f:       .float 0.7
Lp8:        .float 0.8
Lp98:       .float 0.98
Lp0625:     .float 0.0625
Lp2:        .float 0.2
Lp02:       .double 0.02
Ltau:       .float 6.2831855
Lwindres:   .float 3600000.0
L15:        .float 15.0
Lradius_min: .float 1.0e-5
    .p2align 3
; power f32, how blocks are treated: 0 fixed in flags, 1 TNT rule, 2 block rule, 3 mob rule; flags; knockback
Lkinds:
    .float 4.0  %% .long 1, XF_HIVES, 0                 ; TNT (explosion_settings.rs)
    .float 3.0  %% .long 3, XF_HIVES, 0                 ; creeper
    .float 6.0  %% .long 3, XF_HIVES, 0                 ; charged creeper
    .float 5.0  %% .long 2, XF_FIRE|XF_RESPAWN, 0       ; bed outside the overworld
    .float 5.0  %% .long 2, XF_FIRE|XF_RESPAWN, 0       ; respawn anchor outside the nether
    .float 6.0  %% .long 2, 0, 0                        ; end crystal
    .float 7.0  %% .long 3, XF_HIVES, 0                 ; wither spawn
    .float 1.0  %% .long 3, XF_HIVES|XF_SHOT, 0         ; wither skull
    .float 1.0  %% .long 3, XF_WITHERCAP|XF_HIVES|XF_SHOT, 0  ; blue wither skull
    .float 1.0  %% .long 3, XF_FIRE|XF_SHOT, 0          ; large fireball: fire only with mob griefing
    .float 1.2  %% .long 0, XB_TRIGGER|XF_WIND|XF_SHOT %% .float 1.22   ; wind.rs
    .float 3.0  %% .long 0, XB_TRIGGER|XF_WIND|XF_SHOT %% .float 1.0
    .float 4.0  %% .long 1, XF_RAIL|XF_HIVES, 0         ; TNT minecart: pass the real power

.data
.p2align 3
.globl _xpl_rules, _xpl_cb, _xpl_player_id
_xpl_rules:     .long XR_GRIEF|XR_BLOCKDECAY|XR_MOBDECAY|XR_TNT  ; vanilla defaults
_xpl_player_id: .long 0x7fffffff    ; EN_OWNER value that means the local player
_xpl_cb:        .quad 0             ; XC* for blasts the game starts itself (TNT, projectiles)

.zerofill __DATA,__bss,Lready,8,3
.zerofill __DATA,__bss,Lsteps,RAYS*24,3
.zerofill __DATA,__bss,Lno_cb,XC_SIZE,3
.zerofill __DATA,__bss,Lclient_rng,32,3
.zerofill __DATA,__bss,Lids,128,3
.set ID_SHAPES, 0           ; pointers into the pack
.set ID_BOXES, 8
.set ID_ENTTYPES, 16
.set ID_AIR, 24             ; states
.set ID_FIRE, 28
.set ID_SOULFIRE, 32
.set ID_TNT, 36             ; blocks
.set ID_PORTAL, 40
.set ID_SLIME, 44
.set ID_T_RAILS, 48         ; tags
.set ID_T_WIND, 52
.set ID_T_WIMMUNE, 56
.set ID_T_SOUL, 60
.set ID_E_TNT, 64           ; entity types
.set ID_E_ITEM, 68
.set ID_E_STAND, 72
.set ID_E_WIND, 76
.set ID_E_BWIND, 80
.set ID_D_EXPL, 84          ; damage types
.set ID_D_PEXPL, 88
.set ID_D_RESPAWN, 92
.set ID_S_BOOM, 96          ; sounds
.set ID_S_WIND, 100
.set ID_S_BWIND, 104
.set ID_S_FUSE, 108
.set ID_E_FRAME, 112        ; item_frame, glow_item_frame, painting
.set ID_E_PAINTING, 120
.text

; ---------------------------------------------------------------- block set in java.util.HashMap order
; XS: header. Nodes are 64 bytes and named by index, -1 = none.
.set XS_NODES, 0
.set XS_CAP, 8
.set XS_N, 12
.set XS_BUCK, 16            ; {u32 head, u32 tree root}[XS_NB]
.set XS_NB, 24
.set XS_THR, 28
.set XS_SIZE, 32
.set N_X, 0
.set N_Y, 4
.set N_Z, 8
.set N_HASH, 12             ; spread hash
.set N_NEXT, 16
.set N_LEFT, 20
.set N_RIGHT, 24
.set N_PAR, 28
.set N_RED, 32

; x\d = node \i (a w register) of the array at \b
.macro NODE d, b, i
    lsl w\d, \i, #6
    add x\d, \b, w\d, uxtw
.endm

; _xset_init(XS*): HashMap's first table, 16 buckets
FN _xset_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    mov w9, #256
    str w9, [x19, #XS_CAP]
    str wzr, [x19, #XS_N]
    mov x0, #(256*64)
    bl _malloc
    cbz x0, Lset_oom
    str x0, [x19, #XS_NODES]
    mov w9, #16
    mov w10, #12
    stp w9, w10, [x19, #XS_NB]
    mov x0, #128
    bl _malloc
    cbz x0, Lset_oom
    str x0, [x19, #XS_BUCK]
    mov w1, #0xff
    mov x2, #128
    bl _memset
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lset_oom:
    CSTR x0, "explosion: out of memory"
    b _rt_panic

; _xset_free(XS*)
FN _xset_free
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x0, [x19, #XS_NODES]
    bl _free
    ldr x0, [x19, #XS_BUCK]
    bl _free
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; CLRS rotation of node w1 in the tree with root w2, nodes at x0. \up is the side whose child rises.
.macro ROTATE up, in
    NODE 9, x0, w1
    ldr w10, [x9, #\up]
    NODE 11, x0, w10
    ldr w12, [x11, #\in]
    str w12, [x9, #\up]
    cmn w12, #1
    b.eq 1f
    NODE 13, x0, w12
    str w1, [x13, #N_PAR]
1:  ldr w12, [x9, #N_PAR]
    str w12, [x11, #N_PAR]
    cmn w12, #1
    b.ne 2f
    mov w2, w10
    b 4f
2:  NODE 13, x0, w12
    ldr w14, [x13, #N_LEFT]
    cmp w14, w1
    b.ne 3f
    str w10, [x13, #N_LEFT]
    b 4f
3:  str w10, [x13, #N_RIGHT]
4:  str w1, [x11, #\in]
    str w10, [x9, #N_PAR]
    ret
.endm
Lrotl:
    ROTATE N_RIGHT, N_LEFT
Lrotr:
    ROTATE N_LEFT, N_RIGHT

; Attach node w1 to the tree w2 (-1 = empty), nodes x0 -> w2 root, w3 tree parent. Keeps x0, x4-x8.
Lattach:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    NODE 9, x0, w1
    ldp w10, w11, [x9, #N_X]
    ldp w12, w13, [x9, #N_Z]            ; z, hash
    mov w3, #-1
    mov w14, w2
    mov w15, #0
1:  cmn w14, #1
    b.eq 3f
    mov w3, w14
    NODE 16, x0, w14
    ldr w17, [x16, #N_HASH]
    cmp w17, w13
    b.gt 2f                             ; larger hash: we go left
    b.lt 5f
    ldr w17, [x16, #N_Y]                ; same hash: Vec3i.compareTo, y then z then x
    cmp w11, w17
    b.ne 4f
    ldr w17, [x16, #N_Z]
    cmp w12, w17
    b.ne 4f
    ldr w17, [x16, #N_X]
    cmp w10, w17
4:  b.gt 5f
2:  mov w15, #1
    ldr w14, [x16, #N_LEFT]
    b 1b
5:  mov w15, #0
    ldr w14, [x16, #N_RIGHT]
    b 1b
3:  mov w14, #-1
    stp w14, w14, [x9, #N_LEFT]
    str w3, [x9, #N_PAR]
    mov w14, #1
    str w14, [x9, #N_RED]
    cmn w3, #1
    b.ne 6f
    mov w2, w1
    b Lfix_done
6:  NODE 16, x0, w3
    cbz w15, 7f
    str w1, [x16, #N_LEFT]
    b 8f
7:  str w1, [x16, #N_RIGHT]
8:  stp x3, x4, [sp, #-16]!
; RB-INSERT-FIXUP: w1 = z, w4 = parent, w5 = grandparent
    stp x5, x6, [sp, #-16]!
Lfix:
    NODE 9, x0, w1
    ldr w4, [x9, #N_PAR]
    cmn w4, #1
    b.eq Lfix_out
    NODE 10, x0, w4
    ldr w9, [x10, #N_RED]
    cbz w9, Lfix_out
    ldr w5, [x10, #N_PAR]
    NODE 11, x0, w5
    ldp w12, w13, [x11, #N_LEFT]
    cmp w12, w4
    cset w6, eq                         ; parent is a left child
    csel w12, w13, w12, eq              ; uncle
    cmn w12, #1
    b.eq 1f
    NODE 13, x0, w12
    ldr w14, [x13, #N_RED]
    cbz w14, 1f
    str wzr, [x10, #N_RED]
    str wzr, [x13, #N_RED]
    mov w14, #1
    str w14, [x11, #N_RED]
    mov w1, w5
    b Lfix
1:  ldp w12, w13, [x10, #N_LEFT]
    cbz w6, 2f
    cmp w13, w1
    b.ne 3f
    mov w1, w4
    bl Lrotl
    b 3f
2:  cmp w12, w1
    b.ne 3f
    mov w1, w4
    bl Lrotr
3:  NODE 9, x0, w1
    ldr w4, [x9, #N_PAR]
    NODE 10, x0, w4
    str wzr, [x10, #N_RED]
    ldr w5, [x10, #N_PAR]
    NODE 11, x0, w5
    mov w14, #1
    str w14, [x11, #N_RED]
    str w1, [sp, #12]                   ; w6's upper half is free
    mov w1, w5
    cbz w6, 4f
    bl Lrotr
    b 5f
4:  bl Lrotl
5:  ldr w1, [sp, #12]
    b Lfix
Lfix_out:
    ldp x5, x6, [sp], #16
    ldp x3, x4, [sp], #16
Lfix_done:
    NODE 9, x0, w2
    str wzr, [x9, #N_RED]
    ldp x29, x30, [sp], #16
    ret

; The tree root goes to the front of its bucket's list. x0 nodes, x4 bucket.
Lroot_front:
    ldp w9, w10, [x4]                   ; head, root
    cmp w9, w10
    b.eq 3f
    NODE 11, x0, w10
    ldr w12, [x11, #N_NEXT]
    mov w13, w9
1:  NODE 14, x0, w13
    ldr w13, [x14, #N_NEXT]
    cmp w13, w10
    b.ne 1b
    str w12, [x14, #N_NEXT]
    str w9, [x11, #N_NEXT]
    str w10, [x4]
3:  ret

; Bucket x4's list becomes a tree. x0 nodes. Clobbers x1-x3, x5, x9-x17.
Ltreeify:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w2, #-1
    ldr w5, [x4]
1:  cmn w5, #1
    b.eq 2f
    mov w1, w5
    bl Lattach
    NODE 9, x0, w5
    ldr w5, [x9, #N_NEXT]
    b 1b
2:  str w2, [x4, #4]
    bl Lroot_front
    ldp x29, x30, [sp], #16
    ret

; Double the table of XS x0. Each bucket splits by one hash bit, both halves in order.
Lgrow:
    ENTER
    mov x19, x0
    ldr w20, [x19, #XS_NB]              ; old size = the bit
    ldr x21, [x19, #XS_BUCK]            ; old table
    lsl x0, x20, #4
    bl _malloc
    cbz x0, Lset_oom
    mov x22, x0
    mov w1, #0xff
    lsl x2, x20, #4
    bl _memset
    str x22, [x19, #XS_BUCK]
    lsl w9, w20, #1
    str w9, [x19, #XS_NB]
    ldr w9, [x19, #XS_THR]
    lsl w9, w9, #1
    str w9, [x19, #XS_THR]
    mov w23, #0
Lgrow_bucket:
    add x9, x21, w23, uxtw #3
    ldp w24, w25, [x9]                  ; head, root
    cmn w24, #1
    b.eq 9f
    ldr x0, [x19, #XS_NODES]
    NODE 9, x0, w24
    ldr w10, [x9, #N_NEXT]
    cmn w10, #1
    b.ne 2f
    ldr w10, [x9, #N_HASH]              ; one node: moves as it is
    tst w10, w20
    csel w10, w20, wzr, ne
    add w10, w10, w23
    add x10, x22, w10, uxtw #3
    stp w24, w25, [x10]
    b 9f
2:  ; split: w11/w12 heads, w13/w14 tails, w15/w16 lengths
    mov w11, #-1
    mov w12, #-1
    mov w13, #-1
    mov w14, #-1
    mov w15, #0
    mov w16, #0
    mov w17, w24
3:  NODE 9, x0, w17
    ldr w10, [x9, #N_HASH]
    tst w10, w20
    b.ne 5f
    cmn w13, #1
    csel w11, w17, w11, eq
    b.eq 4f
    NODE 10, x0, w13
    str w17, [x10, #N_NEXT]
4:  mov w13, w17
    add w15, w15, #1
    b 7f
5:  cmn w14, #1
    csel w12, w17, w12, eq
    b.eq 6f
    NODE 10, x0, w14
    str w17, [x10, #N_NEXT]
6:  mov w14, w17
    add w16, w16, #1
7:  ldr w17, [x9, #N_NEXT]
    cmn w17, #1
    b.ne 3b
    mov w10, #-1
    cmn w13, #1
    b.eq 1f
    NODE 9, x0, w13
    str w10, [x9, #N_NEXT]
1:  cmn w14, #1
    b.eq 1f
    NODE 9, x0, w14
    str w10, [x9, #N_NEXT]
1:  mov w26, w12                        ; the high half, for later
    mov w27, w16
    mov w28, w11
    add x4, x22, w23, uxtw #3           ; low half
    mov w9, w11
    mov w10, w15
    mov w11, w12
    bl Lput_half
    add w9, w23, w20
    add x4, x22, w9, uxtw #3
    mov w9, w26
    mov w10, w27
    mov w11, w28
    bl Lput_half
9:  add w23, w23, #1
    cmp w23, w20
    b.lo Lgrow_bucket
    mov x0, x21
    bl _free
    LEAVE
; One half into bucket x4: w9 head, w10 length, w11 the other half's head, w24/w25 the old bucket.
Lput_half:
    cmn w9, #1
    b.eq 2f
    cmn w25, #1
    b.eq 1f
    cmp w10, #6                         ; UNTREEIFY_THRESHOLD
    b.ls 1f
    cmn w11, #1
    b.ne 3f
    stp w24, w25, [x4]                  ; all nodes stayed together
2:  ret
1:  mov w10, #-1
    stp w9, w10, [x4]
    ret
3:  str w9, [x4]
    b Ltreeify

; _xset_put(XS*, w1 x, w2 y, w3 z) -> 1 if it was new. Vec3i.hashCode, then HashMap's spread.
FN _xset_put
    lsl w9, w3, #5
    sub w9, w9, w3                      ; z * 31
    add w9, w9, w2
    lsl w10, w9, #5
    sub w9, w10, w9
    add w9, w9, w1
    eor w4, w9, w9, lsr #16
; _xset_put_hash(XS*, w1 x, w2 y, w3 z, w4 spread hash) -> 1 if it was new
FN _xset_put_hash
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    ldr w9, [x19, #XS_NB]
    sub w9, w9, #1
    and w9, w9, w23
    ldr x10, [x19, #XS_BUCK]
    add x24, x10, w9, uxtw #3           ; bucket
    ldr x0, [x19, #XS_NODES]
    ldp w11, w25, [x24]                 ; head, root
    ; The list of a tree bin holds the same nodes, so a walk finds a double either way.
    mov w26, #0                         ; length
    mov w27, #-1                        ; last
1:  cmn w11, #1
    b.eq 3f
    NODE 9, x0, w11
    ldp w12, w13, [x9, #N_X]
    cmp w12, w20
    ccmp w13, w21, #0, eq
    b.ne 2f
    ldr w12, [x9, #N_Z]
    ldr w13, [x9, #N_HASH]
    cmp w12, w22
    ccmp w13, w23, #0, eq
    b.eq 8f
2:  add w26, w26, #1
    mov w27, w11
    ldr w11, [x9, #N_NEXT]
    b 1b
3:  ldp w9, w28, [x19, #XS_CAP]         ; capacity, count
    cmp w28, w9
    b.lo 4f
    lsl w9, w9, #1
    str w9, [x19, #XS_CAP]
    lsl x1, x9, #6
    bl _realloc
    cbz x0, Lset_oom
    str x0, [x19, #XS_NODES]
4:  NODE 9, x0, w28
    stp w20, w21, [x9, #N_X]
    stp w22, w23, [x9, #N_Z]
    mov w10, #-1
    stp w10, w10, [x9, #N_NEXT]
    stp w10, w10, [x9, #N_RIGHT]
    str wzr, [x9, #N_RED]
    cmn w25, #1
    b.eq 5f
    mov w1, w28                         ; tree bin: after its tree parent in the list
    mov w2, w25
    bl Lattach
    str w2, [x24, #4]
    NODE 9, x0, w3
    NODE 10, x0, w28
    ldr w11, [x9, #N_NEXT]
    str w11, [x10, #N_NEXT]
    str w28, [x9, #N_NEXT]
    mov x4, x24
    bl Lroot_front
    b 7f
5:  cmn w27, #1
    b.ne 6f
    str w28, [x24]
    b 7f
6:  NODE 9, x0, w27
    str w28, [x9, #N_NEXT]
    cmp w26, #8                         ; TREEIFY_THRESHOLD
    b.lo 7f
    ldr w9, [x19, #XS_NB]
    cmp w9, #64                         ; MIN_TREEIFY_CAPACITY
    b.lo 1f
    mov x4, x24
    bl Ltreeify
    b 7f
1:  mov x0, x19
    bl Lgrow
7:  add w28, w28, #1
    str w28, [x19, #XS_N]
    ldr w9, [x19, #XS_THR]
    cmp w28, w9
    b.ls 1f
    mov x0, x19
    bl Lgrow
1:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _xset_order(XS*, i32 out[n][4]) -> n. Iteration order; the fourth word is the node index.
FN _xset_order
    ldr x9, [x0, #XS_NODES]
    ldr x10, [x0, #XS_BUCK]
    ldr w11, [x0, #XS_NB]
    ldr w0, [x0, #XS_N]
1:  ldr w12, [x10], #8
2:  cmn w12, #1
    b.eq 3f
    NODE 13, x9, w12
    ldp w14, w15, [x13, #N_X]
    ldr w16, [x13, #N_Z]
    stp w14, w15, [x1], #8
    stp w16, w12, [x1], #8
    ldr w12, [x13, #N_NEXT]
    b 2b
3:  subs w11, w11, #1
    b.ne 1b
    ret

; ---------------------------------------------------------------- setup
; Look up \name with \fn and keep it at Lids+\at.
.macro LOOK fn, name, at
    CSTR x0, "\name"
    bl \fn
    str w0, [x19, #\at]
.endm
.macro TAG name, at
    mov w0, #0
    CSTR x1, "\name"
    bl _tag_find
    str w0, [x19, #\at]
.endm
.macro DMG name, at
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "\name"
    bl _reg_find
    str w0, [x19, #\at]
.endm

; _xpl_init(): names to ids and the ray table. Runs once; every entry point calls it.
FN _xpl_init
    ADR x9, Lready
    ldr w10, [x9]
    cbz w10, 1f
    ret
1:  ENTER
    ADR x19, Lids
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #ID_SHAPES]
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #ID_BOXES]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #ID_ENTTYPES]
    LOOK _st_find, "minecraft:air", ID_AIR
    LOOK _st_find, "minecraft:fire", ID_FIRE
    LOOK _st_find, "minecraft:soul_fire", ID_SOULFIRE
    LOOK _blk_find, "minecraft:tnt", ID_TNT
    LOOK _blk_find, "minecraft:nether_portal", ID_PORTAL
    LOOK _blk_find, "minecraft:slime_block", ID_SLIME
    TAG "minecraft:rails", ID_T_RAILS
    TAG "minecraft:blocks_wind_charge_explosions", ID_T_WIND
    TAG "minecraft:wither_immune", ID_T_WIMMUNE
    TAG "minecraft:soul_fire_base_blocks", ID_T_SOUL
    LOOK _ent_find, "minecraft:tnt", ID_E_TNT
    LOOK _ent_find, "minecraft:item", ID_E_ITEM
    LOOK _ent_find, "minecraft:armor_stand", ID_E_STAND
    LOOK _ent_find, "minecraft:item_frame", ID_E_FRAME
    LOOK _ent_find, "minecraft:glow_item_frame", ID_E_FRAME+4
    LOOK _ent_find, "minecraft:painting", ID_E_PAINTING
    LOOK _ent_find, "minecraft:wind_charge", ID_E_WIND
    LOOK _ent_find, "minecraft:breeze_wind_charge", ID_E_BWIND
    DMG "minecraft:explosion", ID_D_EXPL
    DMG "minecraft:player_explosion", ID_D_PEXPL
    DMG "minecraft:bad_respawn_point", ID_D_RESPAWN
    LOOK _snd_find, "minecraft:entity.generic.explode", ID_S_BOOM
    LOOK _snd_find, "minecraft:entity.wind_charge.wind_burst", ID_S_WIND
    LOOK _snd_find, "minecraft:entity.breeze.wind_burst", ID_S_BWIND
    LOOK _snd_find, "minecraft:entity.tnt.primed", ID_S_FUSE
    ADR x0, Lclient_rng
    mov x1, #0
    bl _lr_seed
    ; Ray steps: the shell cells in x, y, z order, each a unit vector times 0.3F.
    ADR x20, Lsteps
    adrp x9, L15@PAGE
    ldr s8, [x9, L15@PAGEOFF]
    adrp x9, Lp3@PAGE
    ldr s9, [x9, Lp3@PAGEOFF]
    fcvt d9, s9
    fmov s10, #2.0
    fmov s11, #1.0
    mov w1, #0
2:  mov w2, #0
3:  mov w3, #0
4:  cmp w1, #0
    ccmp w1, #15, #4, ne
    ccmp w2, #0, #4, ne
    ccmp w2, #15, #4, ne
    ccmp w3, #0, #4, ne
    ccmp w3, #15, #4, ne
    b.ne 5f
.irp r, 1, 2, 3
    ucvtf s\r, w\r
    fdiv s\r, s\r, s8
    fmul s\r, s\r, s10
    fsub s\r, s\r, s11
    fcvt d\r, s\r
.endr
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d4, d4, d5
    fmul d5, d3, d3
    fadd d4, d4, d5
    fsqrt d4, d4
.irp r, 1, 2, 3
    fdiv d\r, d\r, d4
    fmul d\r, d\r, d9
    str d\r, [x20], #8
.endr
5:  add w3, w3, #1
    cmp w3, #16
    b.lo 4b
    add w2, w2, #1
    cmp w2, #16
    b.lo 3b
    add w1, w1, #1
    cmp w1, #16
    b.lo 2b
    ADR x9, Lready
    mov w10, #1
    str w10, [x9]
    LEAVE

; ---------------------------------------------------------------- rays against collision shapes
; One axis of Aabb::clip_direction, as in ray.s: keeps the nearest face in w8 and its t in d6.
.macro CLIP_AXIS si, di, mini, maxi, sj, dj, minj, maxj, sk, dk, mink, maxk, lowface, highface
    fcmp \di, d22
    b.gt 1f
    fcmp \di, d23
    b.pl 9f
    fmov d24, \maxi
    mov w9, #\highface
    b 2f
1:  fmov d24, \mini
    mov w9, #\lowface
2:  fsub d24, d24, \si
    fdiv d24, d24, \di
    fcmp d24, #0.0
    b.le 9f
    fcmp d24, d6
    b.pl 9f
    fmul d25, d24, \dj
    fadd d25, \sj, d25
    fmul d26, d24, \dk
    fadd d26, \sk, d26
    fsub d27, \minj, d22
    fcmp d27, d25
    b.pl 9f
    fadd d27, \maxj, d22
    fcmp d25, d27
    b.pl 9f
    fsub d27, \mink, d22
    fcmp d27, d26
    b.pl 9f
    fadd d27, \maxk, d22
    fcmp d26, d27
    b.pl 9f
    fmov d6, d24
    mov w8, w9
9:
.endm

; _xpl_clip_state(w0 state, x1 i32 pos[3], x2 start, x3 end, x4 RH*) -> 1 when the ray meets the block's
; collision shape. VoxelShape.clip (horizon-core geometry/shape.rs clip_boxes).
FN _xpl_clip_state
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x1
    mov x20, x2
    mov x21, x3
    mov x22, x4
    str w0, [x22, #RH_STATE]
    bl _st_rec
    ldrh w9, [x0, #ST_COLL]
    ADR x10, Lids
    ldp x10, x11, [x10, #ID_SHAPES]
    add x9, x10, x9, lsl #3
    ldp w12, w13, [x9]                  ; first box, count
    cbz w13, Lclip_none
    mov w14, #48
    umaddl x12, w12, w14, x11
    ldp d0, d1, [x20]
    ldr d2, [x20, #16]
    ldp d3, d4, [x21]
    ldr d5, [x21, #16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d16, d3, d3
    fmul d17, d4, d4
    fadd d16, d16, d17
    fmul d17, d5, d5
    fadd d16, d16, d17
    adrp x9, Leps@PAGE
    ldr d22, [x9, Leps@PAGEOFF]
    fcmp d16, d22
    b.mi Lclip_none
    ldp w9, w10, [x19]
    ldr w11, [x19, #8]
    stp w9, w10, [x22, #RH_POS]
    str w11, [x22, #RH_POS+8]
    scvtf d28, w9
    scvtf d29, w10
    scvtf d30, w11
    ; A start just inside the shape is a hit there and then.
    adrp x9, Lthou@PAGE
    ldr d7, [x9, Lthou@PAGEOFF]
    fmul d16, d3, d7
    fadd d16, d0, d16
    fmul d17, d4, d7
    fadd d17, d1, d17
    fmul d18, d5, d7
    fadd d18, d2, d18
    fsub d19, d16, d28
    fsub d20, d17, d29
    fsub d21, d18, d30
    mov x14, x12
    mov w15, w13
1:  ldp d24, d25, [x14]
    ldp d26, d27, [x14, #16]
    fcmp d19, d24
    fccmp d20, d25, #1, ge
    fccmp d21, d26, #1, ge
    b.lt 2f
    fcmp d19, d27
    b.pl 2f
    ldp d24, d25, [x14, #32]
    fcmp d20, d24
    b.pl 2f
    fcmp d21, d25
    b.pl 2f
    stp d16, d17, [x22]
    str d18, [x22, #16]
    mov w9, #1
    str w9, [x22, #RH_INSIDE]
    ; Direction.getApproximateNearest(delta).getOpposite()
    fcvt s3, d3
    fcvt s4, d4
    fcvt s5, d5
    fneg s16, s4                        ; down
    mov w8, #0
    fcmp s4, s16                        ; up
    fcsel s16, s4, s16, gt
    cinc w8, w8, gt
    fneg s17, s5
    mov w9, #2
.irp s, s17, s5
    fcmp \s, s16
    fcsel s16, \s, s16, gt
    csel w8, w9, w8, gt
    add w9, w9, #1
.endr
    fneg s17, s3
.irp s, s17, s3
    fcmp \s, s16
    fcsel s16, \s, s16, gt
    csel w8, w9, w8, gt
    add w9, w9, #1
.endr
    eor w8, w8, #1
    b Lclip_hit
2:  add x14, x14, #48
    subs w15, w15, #1
    b.ne 1b
    fneg d23, d22
    fmov d6, #1.0
    mov w8, #-1
3:  ldp d16, d17, [x12]
    ldp d18, d19, [x12, #16]
    ldp d20, d21, [x12, #32]
    fadd d16, d16, d28
    fadd d17, d17, d29
    fadd d18, d18, d30
    fadd d19, d19, d28
    fadd d20, d20, d29
    fadd d21, d21, d30
    CLIP_AXIS d0, d3, d16, d19,  d1, d4, d17, d20,  d2, d5, d18, d21,  4, 5
    CLIP_AXIS d1, d4, d17, d20,  d2, d5, d18, d21,  d0, d3, d16, d19,  0, 1
    CLIP_AXIS d2, d5, d18, d21,  d0, d3, d16, d19,  d1, d4, d17, d20,  2, 3
    add x12, x12, #48
    subs w13, w13, #1
    b.ne 3b
    tbnz w8, #31, Lclip_none
    fmul d3, d3, d6
    fmul d4, d4, d6
    fmul d5, d5, d6
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x22]
    str d2, [x22, #16]
    str wzr, [x22, #RH_INSIDE]
Lclip_hit:
    str w8, [x22, #RH_FACE]
    mov w0, #1
    b 9f
Lclip_none:
    mov w0, #0
9:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _xpl_ray(LVL*, start[3], end[3], RH*) -> 1 if a collision shape is in the way (Level.clip, COLLIDER, no
; fluids). On a miss RH_LOC is the end and RH_FACE -1.
FN _xpl_ray
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x0, x1, [sp, #32]
    stp x2, x3, [sp, #48]
    mov x19, x2
    mov x20, x3
    mov x0, x1
    mov x1, x2
    adr x2, Lray_cell
    add x3, sp, #32
    bl _ray_traverse
    cbnz x0, 1f
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    stp d0, d1, [x20]
    str d2, [x20, #16]
    mov w9, #-1
    str w9, [x20, #RH_FACE]
    str wzr, [x20, #RH_INSIDE]
1:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #80
    ret
; One cell: x0 {LVL*, start, end, RH*}
Lray_cell:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    stp w1, w2, [sp, #32]
    str w3, [sp, #40]
    ldr x0, [x19]
    bl _lvl_get
    cbz w0, 1f                          ; state 0 is air
    add x1, sp, #32
    ldp x2, x3, [x19, #8]
    ldr x4, [x19, #24]
    bl _xpl_clip_state
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _xpl_seen(LVL*, centre[3], box[6]) -> s0: share of the box the blast can see
; (ServerExplosion.getSeenPercent, explosion.rs seen_percent_rays).
FN _xpl_seen
    ENTER 96
    mov x19, x0
    mov x20, x1
    mov x21, x2
    fmov d8, #1.0
    fmov d9, #2.0
    ldp d0, d1, [x21]
    ldp d2, d3, [x21, #16]
    ldp d4, d5, [x21, #32]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    stp d3, d4, [sp, #48]               ; size
    str d5, [sp, #64]
.irp r, 3, 4, 5
    fmul d\r, d\r, d9
    fadd d\r, d\r, d8
    fdiv d\r, d8, d\r
.endr
    fmov d10, d3                        ; steps
    fmov d11, d4
    fmov d12, d5
    fdiv d0, d8, d10                    ; x and z start half the leftover in
    frintm d0, d0
    fmul d0, d0, d10
    fsub d0, d8, d0
    fdiv d0, d0, d9
    fdiv d1, d8, d12
    frintm d1, d1
    fmul d1, d1, d12
    fsub d1, d8, d1
    fdiv d1, d1, d9
    stp d0, d1, [sp, #72]
    fcmp d10, #0.0
    b.mi 8f
    fcmp d11, #0.0
    b.mi 8f
    fcmp d12, #0.0
    b.mi 8f
    mov w22, #0                         ; rays that got through
    mov w23, #0
    movi d13, #0
1:  fcmp d13, d8
    b.hi 7f
    movi d14, #0
2:  fcmp d14, d8
    b.hi 6f
    movi d15, #0
3:  fcmp d15, d8
    b.hi 5f
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    ldp d3, d4, [sp, #48]
    ldr d5, [sp, #64]
    ldp d6, d7, [sp, #72]
    fmul d3, d3, d13
    fadd d0, d0, d3
    fadd d0, d0, d6
    fmul d4, d4, d14
    fadd d1, d1, d4
    fmul d5, d5, d15
    fadd d2, d2, d5
    fadd d2, d2, d7
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x0, x19
    mov x1, sp
    mov x2, x20
    ADR x3, Lseen_hit
    bl _xpl_ray
    cmp w0, #0
    cinc w22, w22, eq
    add w23, w23, #1
    fadd d15, d15, d12
    b 3b
5:  fadd d14, d14, d11
    b 2b
6:  fadd d13, d13, d10
    b 1b
7:  scvtf s0, w22
    scvtf s1, w23
    fdiv s0, s0, s1
    LEAVE
8:  movi d0, #0
    LEAVE
.zerofill __DATA,__bss,Lseen_hit,RH_SIZE,3
.text

; _xpl_boxes(w0 state) -> x0 f64 boxes[n][6] in block space, w1 n: the collision shape
FN _xpl_boxes
    stp x29, x30, [sp, #-16]!
    bl _st_rec
    ldrh w9, [x0, #ST_COLL]
    ADR x10, Lids
    ldp x10, x11, [x10, #ID_SHAPES]
    add x9, x10, x9, lsl #3
    ldp w12, w1, [x9]
    mov w14, #48
    umaddl x0, w12, w14, x11
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- entities
.set IM_DIR, 0              ; f64[3] unit push direction
.set IM_POW, 24             ; f64 (1 - distance) * exposure
.set IM_AMOUNT, 32          ; f32 damage
.set IM_EXPOSURE, 36        ; f32
.set IM_SIZE, 48
; _xpl_impact(LVL*, centre[3], feet[3], box[6], IM*, s0 power, s1 eye height) -> 1 when in reach
; (ServerExplosion.hurtEntities, ExplosionDamageCalculator.getEntityDamageAmount)
FN _xpl_impact
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    fcvt d12, s1
    fadd s0, s0, s0
    fcvt d8, s0                         ; diameter
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    ldp d3, d4, [x20]
    ldr d5, [x20, #16]
    fsub d6, d0, d3
    fsub d7, d1, d4
    fsub d16, d2, d5
    fmul d6, d6, d6
    fmul d7, d7, d7
    fadd d6, d6, d7
    fmul d16, d16, d16
    fadd d6, d6, d16
    fsqrt d6, d6
    fdiv d9, d6, d8
    fmov d10, #1.0
    fcmp d9, d10
    b.gt 8f
    mov x1, x20
    mov x2, x22
    mov x0, x19
    bl _xpl_seen
    str s0, [x23, #IM_EXPOSURE]
    fcvt d0, s0
    fsub d1, d10, d9
    fmul d11, d1, d0
    str d11, [x23, #IM_POW]
    fmul d0, d11, d11
    fadd d0, d0, d11
    fmov d1, #2.0
    fdiv d0, d0, d1
    adrp x9, Lseven@PAGE
    ldr d1, [x9, Lseven@PAGEOFF]
    fmul d0, d0, d1
    fmul d0, d0, d8
    fadd d0, d0, d10
    fcvt s0, d0
    str s0, [x23, #IM_AMOUNT]
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    fadd d1, d1, d12
    ldp d3, d4, [x20]
    ldr d5, [x20, #16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    adrp x9, Lmin_dir@PAGE
    ldr d4, [x9, Lmin_dir@PAGEOFF]
    fcmp d3, d4
    b.mi 1f
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    b 2f
1:  movi d0, #0
    movi d1, #0
    movi d2, #0
2:  stp d0, d1, [x23]
    str d2, [x23, #16]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _xpl_box(s0 width, s1 height, x1 feet[3], x2 out[6]): the box over a pair of feet. Clobbers d0-d6 only.
FN _xpl_box
    fcvt d0, s0
    fmov d2, #2.0
    fdiv d0, d0, d2
    fcvt d1, s1
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    fsub d2, d3, d0
    stp d2, d4, [x2]
    fsub d2, d5, d0
    fadd d3, d3, d0
    stp d2, d3, [x2, #16]
    fadd d4, d4, d1
    fadd d5, d5, d0
    stp d4, d5, [x2, #32]
    ret

; _xpl_eye(EN*) -> s0 eye height, scaled for babies and sized mobs by the box height
FN _xpl_eye
    ADR x9, Lids
    ldr x9, [x9, #ID_ENTTYPES]
    ldr w10, [x0, #EN_TYPE]
    add x9, x9, x10, lsl #6             ; ET_SIZE; the load cleared the top half
    ldp s1, s0, [x9, #ET_HEIGHT]        ; height, eye
    ldr s2, [x0, #EN_HEIGHT]
    fcmp s1, s2
    b.eq 1f
    fmul s0, s0, s2
    fdiv s0, s0, s1
1:  ret

; Add d0-d2 to the vector at x9, unless the sum is not finite.
Ladd_push:
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    fsub d3, d0, d0
    fsub d4, d1, d1
    fsub d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fcmp d3, #0.0
    b.ne 1f                             ; NaN and infinities do not cancel to 0
    stp d0, d1, [x9]
    str d2, [x9, #16]
1:  ret

; _xpl_causer(EN* source or 0) -> EN*, 1 for the player, or 0: Explosion.getIndirectSourceEntity
FN _xpl_causer
    cbz x0, 2f
    ldr w9, [x0, #EN_OWNER]
    cmp w9, #0                          ; nobody's: 0, or the -1 _ent_new leaves
    b.le 1f
    ADR x10, _xpl_player_id
    ldr w10, [x10]
    cmp w9, w10
    b.eq 3f
    mov w0, w9
    b _ent_by_id
1:  ldr s0, [x0, #EN_MAXHP]             ; no owner: the source counts if it is alive itself
    fcmp s0, #0.0
    csel x0, x0, xzr, gt
2:  ret
3:  mov x0, #1
    ret

; ---------------------------------------------------------------- the blast
.set F_SET, 0
.set F_CELL, 32             ; i32[3] last cell of the ray
.set F_TAKEN, 44            ; f32 what it took
.set F_C, 48                ; f64[3] centre
.set F_STATE, 72
.set F_DMG, 76
.set F_LIST, 80             ; i32[n][4]
.set F_N, 88
.set F_NENT, 92
.set F_ENTS, 96
.set F_CAUSER, 104
.set F_BOX, 112             ; f64[6]
.set F_IM, 160
.set F_EBOX, 208            ; f64[6]
.set F_SIZE, 256
.set ENT_CAP, 4096

; _xpl_cells(LVL*, w1 flags, const XC* or 0, i32 (**list)[4], centre[3], s0 power) -> number of cells
; ServerExplosion.calculateExplodedPositions: 1352 rays, one random float each, and every cell a ray still has
; strength in, air too, in java.util.HashSet order. The caller frees the list with _rt_free.
FN _xpl_cells
    ENTER F_SIZE
    mov x19, x0
    mov w22, w1
    ADR x9, Lno_cb
    cmp x2, #0
    csel x20, x9, x2, eq
    mov x21, x3
    fmov s8, s0
    ldp d0, d1, [x4]
    ldr d2, [x4, #16]
    stp d0, d1, [sp, #F_C]
    str d2, [sp, #F_C+16]
    bl _xpl_init
    add x0, sp, #F_SET
    bl _xset_init
    ADR x23, Lsteps
    mov w24, #RAYS
Lray:
    add x0, x19, #LVL_RNG
    bl _lr_float
    ADR x9, Lp6
    ldp s1, s2, [x9]                    ; 0.6, 0.7
    fmul s0, s0, s1
    fadd s0, s2, s0
    fmul s12, s8, s0                    ; the ray's strength
    ldp d13, d14, [sp, #F_C]
    ldr d15, [sp, #F_C+16]
    mov w28, #0
Lray_step:
    fcmp s12, #0.0
    b.le Lray_next
    fcvtms w25, d13
    fcvtms w26, d14
    fcvtms w27, d15
    cbz w28, 1f
    ldp w9, w10, [sp, #F_CELL]
    ldr w11, [sp, #F_CELL+8]
    cmp w9, w25
    ccmp w10, w26, #0, eq
    ccmp w11, w27, #0, eq
    b.ne 1f
    ldr s0, [sp, #F_TAKEN]              ; same cell as the step before: already in the set
    fsub s12, s12, s0
    b Lray_on
1:  ldp w9, w10, [x19, #LVL_MINY]
    sub w9, w26, w9
    cmp w9, w10
    b.hs Lray_next
    MOV32 w9, 30000000
    add w10, w25, w9
    add w11, w27, w9
    lsl w9, w9, #1
    cmp w10, w9
    ccmp w11, w9, #2, lo
    b.hs Lray_next
    mov w28, #1
    stp w25, w26, [sp, #F_CELL]
    str w27, [sp, #F_CELL+8]
    bl Lresistance                      ; s0 taken, w0 spared
    str s0, [sp, #F_TAKEN]
    fsub s12, s12, s0
    fcmp s12, #0.0
    b.le Lray_on
    cbnz w0, Lray_on
    add x0, sp, #F_SET
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _xset_put
Lray_on:
    ldp d0, d1, [x23]
    ldr d2, [x23, #16]
    fadd d13, d13, d0
    fadd d14, d14, d1
    fadd d15, d15, d2
    adrp x9, Lstep@PAGE
    ldr s0, [x9, Lstep@PAGEOFF]
    fsub s12, s12, s0
    b Lray_step
Lray_next:
    add x23, x23, #24
    subs w24, w24, #1
    b.ne Lray
    ldr w9, [sp, #F_SET+XS_N]
    lsl x0, x9, #4
    add x0, x0, #16
    bl _rt_alloc
    str x0, [x21]
    mov x1, x0
    add x0, sp, #F_SET
    bl _xset_order
    mov w23, w0
    add x0, sp, #F_SET
    bl _xset_free
    mov w0, w23
    LEAVE

; _explode(LVL*, w1 flags, EN *source or 0, const XC* or 0 for _xpl_cb, d0 x, d1 y, d2 z, s3 power)
; -> number of cells in the blast's block list. The source entity is spared.
; Order as in ServerExplosion.explode: rays, entities, blocks, fire.
FN _explode
    ENTER F_SIZE
    mov x19, x0
    mov w22, w1
    mov x21, x2
    mov x20, x3
    cbnz x20, 1f
    bl Ldefault_cb
    mov x20, x9
1:  stp d0, d1, [sp, #F_C]
    str d2, [sp, #F_C+16]
    fmov s8, s3
    bl _xpl_init
; ---- it is heard first, from what blew up (ServerExplosion.explode; explode_event, g/blocks/sculk.rs)
    mov x3, #0
    tst w22, #XF_SHOT
    b.eq 2f
    mov x0, x21
    bl _xpl_causer                      ; whose projectile it was
    mov x3, x0
2:  mov x2, x21
    cbnz x2, 3f
    ldr x9, [x20, #XC_CAUSER]           ; the player is no EN*
    cmp x9, #1
    cset x2, eq
3:  mov x0, x19
    mov w1, #GE_explode
    mov w4, #-1
    ldp d0, d1, [sp, #F_C]
    ldr d2, [sp, #F_C+16]
    bl _ge_post
    mov x0, x19
    mov w1, w22
    mov x2, x20
    add x3, sp, #F_LIST
    add x4, sp, #F_C
    fmov s0, s8
    bl _xpl_cells
    str w0, [sp, #F_N]
; ---- entities
    ldr x0, [x20, #XC_CAUSER]
    cbnz x0, 1f
    mov x0, x21
    bl _xpl_causer
1:  str x0, [sp, #F_CAUSER]
    ADR x9, Lids
    ldp w10, w11, [x9, #ID_D_EXPL]
    cmp x0, #0
    csel w10, w10, w11, eq
    ldr w11, [x9, #ID_D_RESPAWN]
    tst w22, #XF_RESPAWN
    csel w10, w10, w11, eq
    ldr w11, [x20, #XC_DMG]
    cmp w11, #0
    sub w11, w11, #1
    csel w10, w10, w11, eq
    str w10, [sp, #F_DMG]
    adrp x9, Lradius_min@PAGE
    ldr s0, [x9, Lradius_min@PAGEOFF]
    fcmp s8, s0
    b.mi Lents_done
    bl Lhurt_player
    ; everything within twice the radius, and one more block
    fadd s0, s8, s8
    fcvt d0, s0
    fmov d1, #1.0
    ldp d2, d3, [sp, #F_C]
    ldr d4, [sp, #F_C+16]
    add x9, sp, #F_BOX
.irp r, 2, 3, 4
    fsub d5, d\r, d0
    fsub d5, d5, d1
    frintm d5, d5
    fadd d6, d\r, d0
    fadd d6, d6, d1
    frintm d6, d6
    str d6, [x9, #24]
    str d5, [x9], #8
.endr
    mov x0, #(ENT_CAP*8)
    bl _rt_alloc
    str x0, [sp, #F_ENTS]
    mov x2, x0
    mov x0, x19
    add x1, sp, #F_BOX
    mov w3, #ENT_CAP
    mov w4, #0                          ; a dragon and its parts
    bl _drg_in_box
    str w0, [sp, #F_NENT]
    mov w23, #0
Lent:
    ldr w9, [sp, #F_NENT]
    cmp w23, w9
    b.ge Lents_free
    ldr x9, [sp, #F_ENTS]
    ldr x24, [x9, w23, uxtw #3]
    add w23, w23, #1
    cmp x24, x21
    b.eq Lent
    ldr w9, [x24, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne Lent
    ; who sits a blast out: wind charges, and items and stands when it may not touch blocks
    ADR x10, Lids
    ldr w11, [x24, #EN_TYPE]
    ldp w12, w13, [x10, #ID_E_WIND]
    cmp w11, w12
    ccmp w11, w13, #4, ne
    b.eq Lent
    ldp w12, w13, [x10, #ID_E_ITEM]
    cmp w11, w12
    ccmp w11, w13, #4, ne
    b.eq 21f
    ldp w12, w13, [x10, #ID_E_FRAME]    ; and what hangs on a wall, which a source in water spares too
    cmp w11, w12
    ccmp w11, w13, #4, ne
    ldr w12, [x10, #ID_E_PAINTING]
    ccmp w11, w12, #4, ne
    b.ne 2f
    cbz x21, 21f
    ldr w12, [x21, #EN_FLAGS]
    tst w12, #EF2_INWATER
    b.ne Lent
21: tst w22, #XF_WIND
    b.ne Lent
    ADR x12, _xpl_rules
    ldr w12, [x12]
    tbnz w12, #0, 2f
    and w12, w22, #7
    cmp w12, #XB_DESTROY
    ccmp w12, #XB_DECAY, #4, ne
    b.ne Lent
2:  ldr x9, [x20, #XC_SPARE]
    cbz x9, 3f
    ldr x0, [x20, #XC_CTX]
    mov x1, x24
    blr x9
    cbnz w0, Lent
3:  mov x0, x24
    add x1, sp, #F_EBOX
    bl _ent_box
    mov x0, x24
    bl _xpl_eye
    fmov s1, s0
    ADR x10, Lids
    ldr w10, [x10, #ID_E_TNT]
    ldr w11, [x24, #EN_TYPE]
    cmp w10, w11
    movi d2, #0
    fcsel s1, s2, s1, eq                ; TNT is pushed from its feet
    fmov s0, s8
    mov x0, x19
    add x1, sp, #F_C
    add x2, x24, #EN_POS
    add x3, sp, #F_EBOX
    add x4, sp, #F_IM
    bl _xpl_impact
    cbz w0, Lent
    ; resistance is read before the hurt can break the armour
    movi d9, #0
    ldr x9, [x20, #XC_KBRES]
    cbz x9, 4f
    ldr x0, [x20, #XC_CTX]
    mov x1, x24
    blr x9
    fmov d9, d0
4:  tst w22, #XF_WIND
    b.ne 5f
    mov x0, x24
    ldr w1, [sp, #F_DMG]
    ldr s0, [sp, #F_IM+IM_AMOUNT]
    ldr x2, [sp, #F_CAUSER]
    bl _ent_hurt
5:  ldr d3, [sp, #F_IM+IM_POW]
    fmov d4, #1.0
    fsub d4, d4, d9
    fmul d3, d3, d4
    ldp d0, d1, [sp, #F_IM]
    ldr d2, [sp, #F_IM+16]
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    add x9, x24, #EN_VEL
    bl Ladd_push
    b Lent
Lents_free:
    ldr x0, [sp, #F_ENTS]
    bl _rt_free
Lents_done:
; ---- blocks: Util.shuffle, then one by one
    and w9, w22, #7
    cbz w9, Lblocks_done
    ldr w23, [sp, #F_N]
    ldr x24, [sp, #F_LIST]
1:  cmp w23, #2
    b.lt 2f
    add x0, x19, #LVL_RNG
    mov w1, w23
    bl _lr_bound
    sub w23, w23, #1
    add x9, x24, w23, uxtw #4
    add x10, x24, w0, uxtw #4
    ldr q0, [x9]
    ldr q1, [x10]
    str q1, [x9]
    str q0, [x10]
    b 1b
2:  mov w23, #0
    ubfx w9, w22, #10, #1           ; XF_HIVES
    lsl w9, w9, #1
    orr w9, w9, #1
    adrp x10, _xpl_blast@GOTPAGE
    ldr x10, [x10, _xpl_blast@GOTPAGEOFF]
    str w9, [x10]
Lblk:
    ldr w9, [sp, #F_N]
    cmp w23, w9
    b.ge Lblocks_done
    add x9, x24, w23, uxtw #4
    ldp w25, w26, [x9]
    ldr w27, [x9, #8]
    add w23, w23, #1
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    mov w28, w0
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbnz w9, #11, Lblk                  ; SF_AIR
    ldrh w10, [x0, #ST_BLOCK]
    str w10, [sp, #F_STATE]
    and w9, w22, #7
    cmp w9, #XB_TRIGGER
    b.ne 3f
    ldr x9, [x20, #XC_TRIGGER]
    cbz x9, Lblk
    b 4f
3:  ADR x11, Lids
    ldr w11, [x11, #ID_TNT]
    cmp w10, w11
    b.eq 5f                             ; TNT never drops from a blast
    ldr x9, [x20, #XC_EMIT]
    cbz x9, 5f
4:  ldr x0, [x20, #XC_CTX]
    mov w1, w25
    mov w2, w26
    mov w3, w27
    mov w4, w28
    and w10, w22, #7
    cmp w10, #XB_DECAY
    movi d1, #0
    fcsel s0, s8, s1, eq
    blr x9
    and w10, w22, #7
    cmp w10, #XB_TRIGGER
    b.eq Lblk
5:  mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    ADR x4, Lids
    ldr w10, [x4, #ID_TNT]
    ldr w4, [x4, #ID_AIR]
    mov w5, #UPD_ALL
    ldr w9, [sp, #F_STATE]
    cmp w9, w10
    cset w28, eq
    bl _lvl_set
    cbz w28, Lblk
    ADR x9, _xpl_rules
    ldr w9, [x9]
    tbz w9, #4, Lblk                    ; tnt_explodes
    ; TntBlock.wasExploded: the push direction is drawn first, then the short fuse
    add x0, x19, #LVL_RNG
    bl _lr_double
    adrp x9, Ltau@PAGE
    ldr s1, [x9, Ltau@PAGEOFF]
    fcvt d1, s1
    fmul d9, d0, d1
    add x0, x19, #LVL_RNG
    mov w1, #20
    bl _lr_bound
    add w4, w0, #10
    ldr x9, [sp, #F_CAUSER]
    mov w5, #0
    cbz x9, 7f
    cmp x9, #1
    b.ne 6f
    ADR x9, _xpl_player_id
    ldr w5, [x9]
    b 7f
6:  ldr w5, [x9, #EN_ID]
7:  mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    fmov d0, d9
    bl _tnt_prime
    b Lblk
Lblocks_done:
    adrp x10, _xpl_blast@GOTPAGE
    ldr x10, [x10, _xpl_blast@GOTPAGEOFF]
    str wzr, [x10]
; ---- fire: a third of the empty cells that stand on something solid
    tbz w22, #3, Lfire_done
    mov w23, #0
    ldr x24, [sp, #F_LIST]
Lfire:
    ldr w9, [sp, #F_N]
    cmp w23, w9
    b.ge Lfire_done
    add x9, x24, w23, uxtw #4
    ldp w25, w26, [x9]
    ldr w27, [x9, #8]
    add w23, w23, #1
    add x0, x19, #LVL_RNG
    mov w1, #3
    bl _lr_bound
    cbnz w0, Lfire
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #11, Lfire
    mov x0, x19
    mov w1, w25
    sub w2, w26, #1
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #3, Lfire                   ; SF_SOLIDRENDER
    ldrh w0, [x0, #ST_BLOCK]
    bl Lfire_state
    mov w4, w0
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    mov w5, #UPD_ALL
    bl _lvl_set
    b Lfire
Lfire_done:
; ---- sound and particles. The pitch comes from the client's own random, never the level's.
    ADR x0, Lclient_rng
    bl _lr_float
    fmov s9, s0
    ADR x0, Lclient_rng
    bl _lr_float
    fsub s0, s9, s0
    adrp x9, Lp2@PAGE
    ldr s1, [x9, Lp2@PAGEOFF]
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    adrp x9, Lp7f@PAGE
    ldr s1, [x9, Lp7f@PAGEOFF]
    fmul s4, s0, s1
    fmov s3, #4.0
    ldp d0, d1, [sp, #F_C]
    ldr d2, [sp, #F_C+16]
    ADR x9, Lids
    ldr w1, [x9, #ID_S_BOOM]
    tbz w22, #7, 1f
    ldr w1, [x9, #ID_S_WIND]
    cbz x21, 1f
    ldr w10, [x21, #EN_TYPE]
    ldr w11, [x9, #ID_E_BWIND]
    ldr w12, [x9, #ID_S_BWIND]
    cmp w10, w11
    csel w1, w12, w1, eq
1:  mov x0, x19
    bl _lvl_sound
    ldr x9, [x20, #XC_FX]
    cbz x9, 2f
    ldr x0, [x20, #XC_CTX]
    fmov s0, #2.0
    fcmp s8, s0
    cset w1, mi
    tst w22, #7
    csinc w1, w1, wzr, ne
    ubfx w10, w22, #7, #1           ; XF_WIND
    orr w1, w1, w10, lsl #1
    orr w1, w1, #4                  ; the blocks and the radius are given too
    ldr w2, [sp, #F_N]
    fmov s3, s8
    ldp d0, d1, [sp, #F_C]
    ldr d2, [sp, #F_C+16]
    blr x9
2:  ldr x0, [sp, #F_LIST]
    bl _rt_free
    ldr w0, [sp, #F_N]
    LEAVE

; Inside _xpl_cells: what cell (w25, w26, w27) takes from a ray -> s0, and w0 = 1 if the blast leaves it be.
; Clobbers caller-saved registers only.
Lresistance:
    stp x29, x30, [sp, #-32]!
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    str x0, [sp, #16]
    ldrh w9, [x0, #ST_BLOCK]
    tbz w22, #7, 1f
    ADR x10, Lids                       ; wind charge: only what blocks_wind_charge_explosions lists resists
    ldr w0, [x10, #ID_T_WIND]
    mov w1, w9
    bl _tag_has
    cbz w0, Lres_none
    adrp x9, Lwindres@PAGE
    ldr s0, [x9, Lwindres@PAGEOFF]
    b Lres_take
1:  ADR x10, Lids
    tbz w22, #4, 2f
    ldr w11, [x10, #ID_PORTAL]
    cmp w9, w11
    b.ne 2f
    movi d0, #0
    mov w0, #1
    ldp x29, x30, [sp], #32
    ret
2:  str wzr, [sp, #24]                  ; spared
    tbz w22, #5, 4f
    ldr w0, [x10, #ID_T_RAILS]
    mov w1, w9
    bl _tag_has
    cbnz w0, 3f
    mov x0, x19
    mov w1, w25
    add w2, w26, #1
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldrh w1, [x0, #ST_BLOCK]
    ADR x10, Lids
    ldr w0, [x10, #ID_T_RAILS]
    bl _tag_has
    cbz w0, 4f
3:  mov w9, #1
    str w9, [sp, #24]
4:  ldr w9, [x20, #XC_RESIST_ON]
    cbz w9, 5f
    ldp w10, w11, [x20, #XC_RPOS]
    ldr w12, [x20, #XC_RPOS+8]
    cmp w10, w25
    ccmp w11, w26, #0, eq
    ccmp w12, w27, #0, eq
    b.ne 5f
    ldr s0, [x20, #XC_RVAL]
    b Lres_take_spared
5:  ldr x10, [sp, #16]
    ldrb w11, [x10, #ST_FLUID]
    ldr w12, [x10, #ST_FLAGS]
    cbnz w11, 6f
    tbnz w12, #11, Lres_none_spared
6:  movi d0, #0
    ldr w9, [sp, #24]
    cbnz w9, Lres_take_spared
    ldr s0, [x10, #ST_RESIST]
    cbz w11, 7f
    mov w9, #100
    scvtf s1, w9
    fmax s0, s0, s1
7:  tbz w22, #6, Lres_take_spared
    str s0, [sp, #28]
    ldrh w1, [x10, #ST_BLOCK]
    ADR x10, Lids
    ldr w0, [x10, #ID_T_WIMMUNE]
    bl _tag_has
    ldr s0, [sp, #28]
    cbnz w0, Lres_take_spared
    adrp x9, Lp8@PAGE
    ldr s1, [x9, Lp8@PAGEOFF]
    fmin s0, s0, s1
Lres_take_spared:
    ldr w0, [sp, #24]
    b 1f
Lres_take:
    mov w0, #0
1:  adrp x9, Lp3@PAGE
    ldr s1, [x9, Lp3@PAGEOFF]
    fadd s0, s0, s1
    fmul s0, s0, s1
    ldp x29, x30, [sp], #32
    ret
Lres_none_spared:
    ldr w0, [sp, #24]
    b 1f
Lres_none:
    mov w0, #0
1:  movi d0, #0
    ldp x29, x30, [sp], #32
    ret

; w0 block below -> w0 the fire that burns on it (BaseFireBlock.getState without the side-burning kinds)
Lfire_state:
    stp x29, x30, [sp, #-16]!
    mov w1, w0
    ADR x9, Lids
    ldr w0, [x9, #ID_T_SOUL]
    bl _tag_has
    ADR x9, Lids
    ldp w10, w11, [x9, #ID_FIRE]
    cmp w0, #0
    csel w0, w10, w11, eq
    ldp x29, x30, [sp], #16
    ret

; _xpl_fire(LVL*, w1 x, w2 y, w3 z) -> 1 if fire was lit in an empty cell (small fireballs)
FN _xpl_fire
    ENTER
    mov x19, x0
    mov w25, w1
    mov w26, w2
    mov w27, w3
    bl _xpl_init
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    mov w0, #0
    tbz w9, #11, 1f
    mov x0, x19
    mov w1, w25
    sub w2, w26, #1
    mov w3, w27
    bl _lvl_get
    bl _st_rec
    ldrh w0, [x0, #ST_BLOCK]
    bl Lfire_state
    mov w4, w0
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    mov w5, #UPD_ALL
    bl _lvl_set
    mov w0, #1
1:  LEAVE

; Inside _explode: the local player's share. Hurt first, then pushed.
Lhurt_player:
    ldr x25, [x20, #XC_PLAYER]
    cbz x25, 9f
    ldr w26, [x25, #XP_FLAGS]
    tbnz w26, #0, 9f                    ; spectators and the blast's own source
    tbnz w26, #2, 9f
    str x30, [x29, #160]                ; ENTER leaves this word of the frame unused
    ldp s0, s1, [x25, #XP_WIDTH]
    add x1, x25, #XP_POS
    add x2, sp, #F_EBOX
    bl _xpl_box
    fmov s0, s8
    ldr s1, [x25, #XP_EYE]
    mov x0, x19
    add x1, sp, #F_C
    add x2, x25, #XP_POS
    add x3, sp, #F_EBOX
    add x4, sp, #F_IM
    bl _xpl_impact
    cbz w0, 8f
    ldr d9, [x25, #XP_KBRES]
    tst w22, #XF_WIND
    b.ne 1f
    ldr s0, [sp, #F_IM+IM_AMOUNT]
    str s0, [x25, #XP_HURT]
    ldr x0, [x25, #XP_VT]
    cbz x0, 1f
    ldr w1, [sp, #F_DMG]
    ldr x2, [sp, #F_CAUSER]
    add x3, sp, #F_C                ; a shield must face the blast, not who caused it
    mov x4, x21
    bl _vit_hurt_by
1:  add x0, x25, #XP_POS            ; ServerPlayer.onExplosionHit
    mov x1, x21
    bl _adv_blast
    tbnz w26, #1, 8f
    ldr s0, [x20, #XC_KNOCK]
    fmov s1, #1.0
    fcmp s0, #0.0
    fcsel s0, s1, s0, eq
    fcvt d0, s0
    ldr d3, [sp, #F_IM+IM_POW]
    fmul d3, d3, d0
    fmov d4, #1.0
    fsub d4, d4, d9
    fmul d3, d3, d4
    ldp d0, d1, [sp, #F_IM]
    ldr d2, [sp, #F_IM+16]
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    add x9, x25, #XP_PUSH
    bl Ladd_push
8:  ldr x30, [x29, #160]
9:  ret

; -> x9 the callbacks for a caller that gave none: _xpl_cb, or an empty set. Clobbers x9, x10.
Ldefault_cb:
    ADR x9, _xpl_cb
    ldr x9, [x9]
    ADR x10, Lno_cb
    cmp x9, #0
    csel x9, x10, x9, eq
    ret

; _explode_as(LVL*, w1 XK_ cause, EN *source or 0, const XC* or 0 for _xpl_cb, d0 x, d1 y, d2 z, s3 power or 0 for the
; usual one) -> cells. Settings from explosion_settings.rs, wind.rs and dragon.rs, game rules from _xpl_rules.
FN _explode_as
    stp x29, x30, [sp, #-128]!
    mov x29, sp
    ADR x9, Lkinds
    add x9, x9, w1, uxtw #4
    ldp s4, s5, [x9]
    ldr w10, [x9, #4]
    ldr w11, [x9, #8]
    ldr s6, [x9, #12]
    fcmp s3, #0.0
    fcsel s3, s4, s3, eq
    ADR x12, _xpl_rules
    ldr w12, [x12]
    cbz w10, 5f
    mov w13, #XR_TNTDECAY
    cmp w10, #2
    mov w14, #XR_BLOCKDECAY
    csel w13, w14, w13, eq
    mov w14, #XR_MOBDECAY
    csel w13, w14, w13, hi
    tst w12, w13
    mov w14, #XB_DECAY
    mov w15, #XB_DESTROY
    csel w14, w14, w15, ne
    cmp w10, #3
    b.ne 4f
    tbnz w12, #0, 4f                    ; mobs keep blocks, and light no fire, without mob griefing
    mov w14, #XB_KEEP
    bic w11, w11, #XF_FIRE
4:  orr w11, w11, w14
5:  mov w1, w11
    fcmp s6, #0.0
    b.eq 7f
    ; a copy of the callbacks with the calculator's knockback
    mov x9, x3
    cbnz x9, 6f
    bl Ldefault_cb
6:  ldp q16, q17, [x9]
    ldp q18, q19, [x9, #32]
    ldp q20, q21, [x9, #64]
    add x3, sp, #16
    stp q16, q17, [x3]
    stp q18, q19, [x3, #32]
    stp q20, q21, [x3, #64]
    str s6, [x3, #XC_KNOCK]
7:  bl _explode
    ldp x29, x30, [sp], #128
    ret

; ---------------------------------------------------------------- moving with collision
; _xpl_move(EN*, x1 f64 moved[3] or 0) -> 1 if it moved. Entity.move for a body without step height: boxes in
; the way, position, the ground and collision flags. The velocity is left to the caller.
; Not here: the world border, other entities, stuck multipliers.
FN _xpl_move
    ENTER 112
    mov x19, x0
    mov x20, x1
    ldp s0, s1, [x19, #EN_WIDTH]
    add x1, x19, #EN_POS
    mov x2, sp
    bl _xpl_box
    ; cells the swept box touches
    add x9, sp, #0
    add x10, x19, #EN_VEL
    ADR x11, Leps
    ldr d7, [x11]
.macro SWEPT k, lo, hi
    ldr d0, [x9, #(\k*8)]
    ldr d1, [x9, #(\k*8+24)]
    ldr d2, [x10, #(\k*8)]
    fcmp d2, #0.0
    b.pl 1f
    fadd d0, d0, d2
    b 2f
1:  fadd d1, d1, d2
2:  fsub d0, d0, d7
    fadd d1, d1, d7
    fcvtms \lo, d0
    fcvtms \hi, d1
.endm
    SWEPT 0, w3, w6
    SWEPT 1, w4, w7
    SWEPT 2, w5, w8
    sub w4, w4, #1                      ; fences and walls reach up from the cell below
    mov w21, w3
    mov w22, w4
    mov w23, w5
    mov w24, w6
    mov w25, w7
    mov w26, w8
    str w21, [sp, #72]
    str w23, [sp, #76]
    sub w9, w24, w21
    sub w10, w25, w22
    sub w11, w26, w23
    add w9, w9, #1
    add w10, w10, #1
    add w11, w11, #1
    mul w9, w9, w10
    mul w9, w9, w11
    mov w10, #4096                      ; a body this fast is not simulated further
    cmp w9, w10
    b.hi 8f
    mov x0, #(1024*48)
    bl _malloc
    cbz x0, 8f
    mov x27, x0
    mov w28, #0
3:  ldr w23, [sp, #76]
4:  ldr w21, [sp, #72]
5:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    cbz w0, 7f
    bl _st_rec
    ldrh w9, [x0, #ST_COLL]
    ADR x10, Lids
    ldp x10, x11, [x10, #ID_SHAPES]
    add x9, x10, x9, lsl #3
    ldp w12, w13, [x9]
    cbz w13, 7f
    mov w14, #48
    umaddl x12, w12, w14, x11
    scvtf d0, w21
    scvtf d1, w22
    scvtf d2, w23
    dup v0.2d, v0.d[0]
    dup v1.2d, v1.d[0]
    dup v2.2d, v2.d[0]
6:  cmp w28, #1024
    b.hs 7f
    umaddl x15, w28, w14, x27
    ldp d3, d4, [x12]
    ldp d5, d6, [x12, #16]
    ldp d16, d17, [x12, #32]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    fadd d6, d6, d0
    fadd d16, d16, d1
    fadd d17, d17, d2
    stp d3, d4, [x15]
    stp d5, d6, [x15, #16]
    stp d16, d17, [x15, #32]
    add w28, w28, #1
    add x12, x12, #48
    subs w13, w13, #1
    b.ne 6b
7:  add w21, w21, #1
    cmp w21, w24
    b.le 5b
    add w23, w23, #1
    cmp w23, w26
    b.le 4b
    add w22, w22, #1
    cmp w22, w25
    b.le 3b
    add x0, sp, #48
    mov x1, sp
    add x2, x19, #EN_VEL
    mov x3, x27
    mov w4, w28
    bl _phys_collide
    mov x0, x27
    bl _free
    ldp d0, d1, [sp, #48]
    ldr d2, [sp, #64]
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    cbz x20, 1f
    stp d0, d1, [x20]
    str d2, [x20, #16]
1:  ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_GROUND|EF2_HCOLLIDE|EF2_VCOLLIDE)
    bic w9, w9, w10
    fcmp d0, d3
    fccmp d2, d5, #0, eq
    b.eq 2f
    orr w9, w9, #EF2_HCOLLIDE
2:  fcmp d1, d4
    b.eq 3f
    orr w9, w9, #EF2_VCOLLIDE
    fcmp d4, #0.0
    b.pl 3f
    orr w9, w9, #EF2_GROUND
3:  str w9, [x19, #EN_FLAGS]
    ; move_applies: a crumb of a move that was mostly blocked is dropped
    fmul d16, d0, d0
    fmul d17, d1, d1
    fadd d16, d16, d17
    fmul d17, d2, d2
    fadd d16, d16, d17
    ADR x9, Leps
    ldr d7, [x9]
    fcmp d16, d7
    b.gt 4f
    fmul d17, d3, d3
    fmul d18, d4, d4
    fadd d17, d17, d18
    fmul d18, d5, d5
    fadd d17, d17, d18
    fsub d17, d17, d16
    fcmp d17, d7
    b.pl 8f
4:  ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    stp d3, d4, [x19, #EN_POS]
    str d5, [x19, #EN_POS+16]
    mov x0, x19
    bl _ent_moved
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- primed TNT
; EN_DATA0: i32 fuse, i32 flags (1 used a portal)
; _tnt_prime(LVL*, w1 x, w2 y, w3 z, w4 fuse, w5 owner id, d0 direction in radians) -> EN* or 0
; new PrimedTnt(level, x + 0.5, y, z + 0.5, owner): the small hop in direction d0.
FN _tnt_prime
    ENTER
    mov x19, x0
    mov w20, w4
    mov w21, w5
    fmov d8, d0
    mov w22, w1
    mov w23, w2
    mov w24, w3
    bl _xpl_init
    scvtf d0, w22
    scvtf d1, w23
    scvtf d2, w24
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    mov x0, x19
    ADR x9, Lids
    ldr w1, [x9, #ID_E_TNT]
    bl _ent_spawn
    mov x22, x0
    cbz x0, 1f
    str w20, [x22, #EN_DATA0]
    str wzr, [x22, #EN_DATA0+4]
    str w21, [x22, #EN_OWNER]
    fmov d0, d8
    bl _jm_sin
    fcvt d9, s0
    fmov d0, d8
    bl _jm_cos
    fcvt d10, s0
    adrp x9, Lp02@PAGE
    ldr d2, [x9, Lp02@PAGEOFF]
    fneg d9, d9
    fneg d10, d10
    fmul d0, d9, d2
    fmul d3, d10, d2
    adrp x9, Lp2@PAGE
    ldr s1, [x9, Lp2@PAGEOFF]
    fcvt d1, s1
    stp d0, d1, [x22, #EN_VEL]
    str d3, [x22, #EN_VEL+16]
1:  mov x0, x22
    LEAVE

; _tnt_light(LVL*, w1 x, w2 y, w3 z, w4 owner id) -> EN* or 0: TntBlock.prime. The block goes, an 80 tick fuse
; and the hiss start. Nothing happens when tnt_explodes is off.
FN _tnt_light
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    bl _xpl_init
    ADR x9, _xpl_rules
    ldr w9, [x9]
    mov x0, #0
    tbz w9, #4, 1f
    add x0, x19, #LVL_RNG
    bl _lr_double
    adrp x9, Ltau@PAGE
    ldr s1, [x9, Ltau@PAGEOFF]
    fcvt d1, s1
    fmul d0, d0, d1
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w4, #80
    mov w5, w23
    bl _tnt_prime
    mov x24, x0
    cbz x0, 1f
    ldp d0, d1, [x24, #EN_POS]
    ldr d2, [x24, #EN_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    ADR x9, Lids
    ldr w1, [x9, #ID_S_FUSE]
    mov x0, x19
    bl _lvl_sound
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov w3, w22
    ADR x9, Lids
    ldr w4, [x9, #ID_AIR]
    mov w5, #(UPD_ALL|UPD_IMMEDIATE)
    bl _lvl_set
    mov x0, x24
1:  LEAVE

; _tnt_tick(EN*): horizon-gameplay/src/tnt.rs tick. Blows up when the fuse reaches 0, with _xpl_cb's callbacks.
; Not here: stuck blocks (cobweb), other entities in the way.
FN _tnt_tick
    ENTER 48
    mov x19, x0
    bl _xpl_init
    ldr x20, [x19, #EN_LEVEL]
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #1
    str w9, [x19, #EN_AGE]
    ldp q0, q1, [x19, #EN_POS]          ; previous = position
    stur q0, [x19, #EN_PREV]
    str d1, [x19, #EN_PREV+16]
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #6, 1f                     ; NoGravity
    ldr d0, [x19, #EN_VEL+8]
    adrp x9, Ldown@PAGE
    ldr d1, [x9, Ldown@PAGEOFF]
    fsub d0, d0, d1
    str d0, [x19, #EN_VEL+8]
1:  mov x0, x19
    mov x1, sp
    bl _xpl_move
    ; blocked axes stop; slime throws it back
    ldp d8, d9, [x19, #EN_VEL]
    ldr d10, [x19, #EN_VEL+16]
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    movi d3, #0
    fcmp d0, d8
    fcsel d8, d8, d3, eq
    fcmp d2, d10
    fcsel d10, d10, d3, eq
    fcmp d1, d9
    b.eq 3f
    fmov d11, d1
    fcmp d9, #0.0
    b.pl 2f
    fneg d0, d9
    adrp x9, Ldown@PAGE
    ldr d12, [x9, Ldown@PAGEOFF]
    fcmp d0, d12
    b.le 2f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    adrp x9, Lp2@PAGE
    ldr s3, [x9, Lp2@PAGEOFF]
    fcvt d3, s3
    fsub d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x20
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, Lids
    ldr w10, [x10, #ID_SLIME]
    cmp w9, w10
    b.ne 2f
    fdiv d0, d11, d9                    ; portion of the fall that was free
    adrp x9, Lp98@PAGE
    ldr s1, [x9, Lp98@PAGEOFF]
    fcvt d1, s1
    fmov d2, #1.0
    fsub d1, d1, d2
    fmul d1, d0, d1
    fadd d1, d2, d1
    fmul d0, d0, d12
    fsub d0, d0, d9
    fmul d0, d0, d1
    adrp x9, Lp8@PAGE
    ldr s1, [x9, Lp8@PAGEOFF]
    fcvt d1, s1
    fmul d9, d0, d1
    b 3f
2:  movi d9, #0
3:  ; soul sand and honey slow it: the block it is in, else the one half a block down
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x20
    bl _lvl_get
    bl _st_rec
    ldr s11, [x0, #ST_SPEED]
    fmov s0, #1.0
    fcmp s11, s0
    b.ne 4f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    adrp x9, Lbelow@PAGE
    ldr d3, [x9, Lbelow@PAGEOFF]
    fsub d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x20
    bl _lvl_get
    bl _st_rec
    ldr s11, [x0, #ST_SPEED]
4:  fcvt d11, s11
    fmul d8, d8, d11
    fmul d10, d10, d11
    adrp x9, Lp98@PAGE
    ldr s0, [x9, Lp98@PAGEOFF]
    fcvt d0, s0
    fmul d8, d8, d0
    fmul d9, d9, d0
    fmul d10, d10, d0
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #1, 5f
    adrp x9, Lp7@PAGE
    ldr d0, [x9, Lp7@PAGEOFF]
    fmul d8, d8, d0
    fmov d1, #-0.5
    fmul d9, d9, d1
    fmul d10, d10, d0
5:  stp d8, d9, [x19, #EN_VEL]
    str d10, [x19, #EN_VEL+16]
    ldr w9, [x19, #EN_DATA0]
    sub w9, w9, #1
    str w9, [x19, #EN_DATA0]
    cmp w9, #0
    b.le 6f
    mov x0, x19                         ; water it is in now, and its current
    bl _ent_fluids
    LEAVE
6:  ; PrimedTnt.explode: from a sixteenth of its height up
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #EN_HEIGHT]
    fcvt d3, s3
    adrp x9, Lp0625@PAGE
    ldr s4, [x9, Lp0625@PAGEOFF]
    fcvt d4, s4
    fmul d3, d3, d4
    fadd d1, d1, d3
    ADR x9, _xpl_rules
    ldr w9, [x9]
    tbz w9, #4, 8f
    ldr w9, [x19, #EN_DATA0+4]
    ADR x3, _xpl_cb
    ldr x3, [x3]
    mov x0, x20
    mov x2, x19
    tbnz w9, #0, 7f
    mov w1, #XK_TNT
    movi d3, #0
    bl _explode_as
    b 8f
7:  ADR x9, _xpl_rules                  ; came through a portal: portals stay
    ldr w9, [x9]
    tst w9, #XR_TNTDECAY
    mov w1, #(XB_DESTROY|XF_PORTAL|XF_HIVES)
    mov w10, #(XB_DECAY|XF_PORTAL|XF_HIVES)
    csel w1, w1, w10, eq
    fmov s3, #4.0
    bl _explode
8:  mov x0, x19
    bl _ent_remove
9:  LEAVE
.section __TEXT,__const
    .p2align 3
Lbelow: .double 0.500001
.text

; until dragon.s is linked
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _drg_in_box
.weak_definition _drg_in_box
_drg_in_box:
    b _ent_in_box
.text
.include "advweak.inc"
.include "sculkweak.inc"
