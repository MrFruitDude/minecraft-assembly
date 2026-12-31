; Interface of the decoration framework (src/decorate.s). Explained in docs/PARITY-features.md.
; Include after macros.inc, contract.inc, parity.inc and worldgen.inc.
.ifndef FEATURE_INC
.set FEATURE_INC, 1

; ---- Registering a feature type ----
; FEATURE "geode", _geode_compile, _geode_place        (name without "minecraft:")
;   compile(x0 DD*, x1 JN* the feature's JSON object) -> x0 cfg*, never NULL.  Main thread, once per use.
;   place(x0 DW*, x1 XR*, x2 cfg*, w3 x, w4 y, w5 z) -> w0 1 placed, 0 not.    Any worker.
; A type nobody registers keeps its place in the order, draws and places nothing, and is logged by name.
.macro FEATURE name, compile, place
    .section __TEXT,__cstring,cstring_literals
Lfeat\@:  .asciz "minecraft:\name"
    .section __DATA,__featreg,regular,no_dead_strip
    .p2align 3
    .quad Lfeat\@, \compile, \place
    .text
.endm
.set FR_NAME, 0
.set FR_COMPILE, 8
.set FR_PLACE, 16
.set FR_SIZE, 24

; ---- DD: decoration data of one world (WG_DECO). Read-only once _dc_make has returned ----
.set DD_WG, 0           ; WG*
.set DD_SF, 8           ; u32* SFL_* per state
.set DD_OPQ, 16         ; u8* per state: bit PH_* set when the state counts in that heightmap
.set DD_NSTATES, 24     ; u32
.set DD_NSTEPS, 28      ; u32
.set DD_STEPS, 32       ; DS*: private to decorate.s
.set DD_AIR, 40         ; u32 states: air, void air, water, lava (default states)
.set DD_VOID, 44
.set DD_WATER, 48
.set DD_LAVA, 52
.set DD_PRIV, 64        ; the rest belongs to decorate.s
.set DD_SIZE, 1024

; ---- DW: decoration state of one worker (WT_DECO) ----
.set DW_WT, 0           ; WT*
.set DW_WG, 8           ; WG*
.set DW_DD, 16          ; DD*
.set DW_SF, 24          ; u32* = DD_SF
.set DW_TAB, 32         ; PC*[9], index (dz+1)*3 + (dx+1): the caller's table, copied
.set DW_CX, 104         ; i32 chunk being decorated
.set DW_CZ, 108
.set DW_MINY, 112       ; i32 lowest block, and one above the highest, of the dimension
.set DW_TOPY, 116
.set DW_RND, 128        ; XR: the features' random stream
.set DW_STEP, 192       ; u32 step being placed
.set DW_ERRS, 196       ; u32 features stopped by _dc_fail in this chunk
.set DW_LRND, 208       ; GR (use _gr_*): the level's own random (world.random), not the features'. Structures and
                        ; pale moss draw from it
.set DW_PRIV, 256       ; the rest belongs to decorate.s
.set DW_SIZE, 2048

; ---- Flags per state (DD_SF): tree_blocks.rs and the feature files. SFLAGS r, state, dw ----
.set SFL_AIR, 1
.set SFL_LEAVES, 2              ; tag leaves
.set SFL_TREEREPL, 4            ; tag replaceable_by_trees
.set SFL_LOGS, 8                ; tag logs
.set SFL_KEEPLEAF, 16           ; tag prevents_nearby_leaf_decay
.set SFL_VINE, 32               ; the block vine
.set SFL_WATERBLOCK, 64         ; the block water
.set SFL_WATERSRC, 128          ; fluid is a water source
.set SFL_WATER, 256             ; fluid is water, still or flowing
.set SFL_REPLACEABLE, 512       ; canBeReplaced
.set SFL_SOLIDRENDER, 1024
.set SFL_SHELF, 2048            ; the block shelf_mushroom
.set SFL_PERSISTENT, 4096       ; persistent=true
.set SFL_WATERLOGGABLE, 8192    ; has the property waterlogged
.set SFL_SOLID, 1<<14           ; legacy isSolid
.set SFL_LAVA, 1<<15            ; fluid is lava
.set SFL_FLUID, 1<<16           ; any fluid
.set SFL_AXIS3, 1<<17           ; property axis with x, y and z
.set SFL_MUSHREPL, 1<<18        ; tag replaceable_by_mushrooms
.set SFL_FIRE, 1<<19
.set SFL_SCULKBLOCK, 1<<20      ; sculk, sculk_catalyst, moving_piston
.set SFL_SCULKVEIN, 1<<21
.set SFL_LIQUID, 1<<22          ; the block water or lava
.set SFL_CANNOTREPL, 1<<23      ; tag features_cannot_replace
.set SFL_CHEST, 1<<24
.set SFL_SPAWNER, 1<<25
.set SFL_FLUIDSRC, 1<<26        ; any fluid, source
.set SFL_FLUID8, 1<<27          ; any fluid of amount 8
.set SFL_BASESTONE, 1<<28       ; tag base_stone_overworld
.set SFL_WATERLOGGED, 1<<29     ; waterlogged=true
; r (an x register) = flags of the state in the register number \st, e.g. SFLAGS 9, 0, x19
.macro SFLAGS r, st, dw
    ldr x\r, [\dw, #DW_SF]
    ldr w\r, [x\r, w\st, uxtw #2]
.endm

; Flags of _dc_set are UPD_* of parity.inc. UPD_KNOWNSHAPE: do not mark mushrooms, soul sand and magma.
; Directions are 0 down, 1 up, 2 north (-z), 3 south (+z), 4 west (-x), 5 east (+x), as everywhere.

; ---- Compiled values. Only decorate.s looks inside; everybody else holds the pointers ----
;   made at init by            used by
;   _fc_state     -> w0 state
;   _fc_prov      -> SP*       _fe_state, _fe_state_opt
;   _fc_pred      -> BP*       _fe_pred
;   _fc_rule      -> RT*       _fe_rule
;   _fc_int       -> IP*       _fe_int, _fe_int_min, _fe_int_max
;   _fc_float     -> FP*       _fe_float, _fe_float_min, _fe_float_max
;   _fc_height    -> HP*       _fe_height
;   _fc_blocks    -> BS*       BSHAS (a bit per state)
;   _fc_placed    -> PF*       _fe_place
;   _fc_feature   -> CF*       _fe_feature

; Tests bit w\st (a state) of the block set \bs. Afterwards `b.ne` = member. Uses x\t1 and x\t2.
.macro BSHAS bs, st, t1, t2
    lsr w\t1, w\st, #6
    ldr x\t1, [\bs, w\t1, uxtw #3]
    lsr x\t2, x\t1, x\st
    tst x\t2, #1
.endm

; ---- Side effects are lists in the proto chunk: PC_BE, PC_ENT, PC_BTICKS, PC_FTICKS, PC_MARKS ----

; ---- PS: java.util.HashSet<BlockPos> with its iteration order (feat_pset.s) ----
.set PS_N, 0            ; u32 positions in the set
.set PS_SIZE, 64        ; the rest belongs to feat_pset.s
.endif
