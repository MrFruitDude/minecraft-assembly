; Tables of the pieces built by code: what pieces.s (run) places, in this order. From the calls in stronghold.rs, fortress.rs,
; temple.rs and monument.rs of horizon-world/src/worldgen/structure, with loops written out and neighbouring boxes of one
; state joined. Eight bytes each. States are those of the list sp_names, conditions are bits of P_COND.
.macro TB s, x0, y0, z0, x1, y1, z1             ; a box
    .byte \x0, \y0, \z0, \x1, \y1, \z1, S_\s, S_\s
.endm
.macro TF s, f, x0, y0, z0, x1, y1, z1          ; a shell of s around f
    .byte \x0, \y0, \z0, \x1, \y1, \z1, S_\s, S_\f
.endm
.macro TP s, x, y, z                            ; one block
    .byte \x, \y, \z, \x, \y, \z, S_\s, S_\s
.endm
.macro TS s, x0, y0, z0, x1, y1, z1             ; not where there is air
    .byte \x0, \y0, \z0, \x1, \y1, \z1, S_\s, T_SOLID
.endm
.macro TC s, x0, y, z0, x1, z1                  ; columns down to the ground
    .byte \x0, \y, \z0, \x1, \y, \z1, S_\s, T_COLS
.endm
.macro TR x0, y0, z0, x1, y1, z1                ; drawn states, not where there is air
    .byte \x0, \y0, \z0, \x1, \y1, \z1, 1, T_DRAWN
.endm
.macro TA x0, y0, z0, x1, y1, z1                ; drawn states
    .byte \x0, \y0, \z0, \x1, \y1, \z1, 0, T_DRAWN
.endm
.macro TW x0, y0, z0, x1, y1, z1                ; monument: water below the sea, air above it
    .byte \x0, \y0, \z0, \x1, \y1, \z1, 0, T_WATER
.endm
.macro TO s, x0, y0, z0, x1, y1, z1             ; only where there is water
    .byte \x0, \y0, \z0, \x1, \y1, \z1, S_\s, T_ONLY
.endm
.macro THIT x0, z0, x1, z1, n                   ; passes over n rows unless this touches the chunk
    .byte \x0, 0, \z0, \x1, \n, \z1, 0, T_HIT
.endm
.macro TIF bit, sense, n                        ; passes over n rows unless the bit is so
    .byte \bit, \sense, \n, 0, 0, 0, 0, T_IF
.endm
.macro TCALL fn, a=0, b=0, c=0, d=0, e=0        ; run_\fn with a to e in w1 to w5
    .byte 0, \a, \b, \c, \d, \e, T_\fn, T_CALL
.endm
.macro TEND
    .byte 0, 0, 0, 0, 0, 0, 0, T_END
.endm
.section __TEXT,__const
pt_sh_straight:
    TR    0, 0, 0, 4, 4, 6
    TCALL door, 1, 1, 0
    TCALL dopen, 1, 1, 6
    TCALL maybe, 1, 2, 1, S_wall_torch_e
    TCALL maybe, 3, 2, 1, S_wall_torch_w
    TCALL maybe, 1, 2, 5, S_wall_torch_e
    TCALL maybe, 3, 2, 5, S_wall_torch_w
    TIF   0, 1, 1
    TB    cave, 0, 1, 2, 0, 3, 4
    TIF   1, 1, 1
    TB    cave, 4, 1, 2, 4, 3, 4
    TEND
pt_sh_prison:
    TR    0, 0, 0, 8, 4, 10
    TCALL door, 1, 1, 0
    TB    cave, 1, 1, 10, 3, 3, 10
    TA    4, 1, 1, 4, 3, 1
    TA    4, 1, 3, 4, 3, 3
    TA    4, 1, 7, 4, 3, 7
    TA    4, 1, 9, 4, 3, 9
    TP    iron_bars_ns, 4, 1, 4
    TP    iron_bars_nse, 4, 1, 5
    TP    iron_bars_ns, 4, 1, 6
    TB    iron_bars_we, 5, 1, 5, 7, 1, 5
    TP    iron_bars_ns, 4, 2, 4
    TP    iron_bars_nse, 4, 2, 5
    TP    iron_bars_ns, 4, 2, 6
    TB    iron_bars_we, 5, 2, 5, 7, 2, 5
    TP    iron_bars_ns, 4, 3, 4
    TP    iron_bars_nse, 4, 3, 5
    TP    iron_bars_ns, 4, 3, 6
    TB    iron_bars_we, 5, 3, 5, 7, 3, 5
    TP    iron_bars_ns, 4, 3, 2
    TP    iron_bars_ns, 4, 3, 8
    TP    iron_door_w, 4, 1, 2
    TP    iron_door_w_upper, 4, 2, 2
    TP    iron_door_w, 4, 1, 8
    TP    iron_door_w_upper, 4, 2, 8
    TEND
pt_sh_turn:
    TR    0, 0, 0, 4, 4, 4
    TCALL door, 1, 1, 0
    TIF   0, 1, 1
    TB    cave, 0, 1, 1, 0, 3, 3
    TIF   0, 0, 1
    TB    cave, 4, 1, 1, 4, 3, 3
    TEND
pt_sh_room:
    TR    0, 0, 0, 10, 6, 10
    TCALL door, 4, 1, 0
    TB    cave, 4, 1, 10, 6, 3, 10
    TB    cave, 0, 1, 4, 0, 3, 6
    TB    cave, 10, 1, 4, 10, 3, 6
    TIF   4, 1, 9
    TB    stone_bricks, 5, 1, 5, 5, 3, 5
    TP    wall_torch_w, 4, 3, 5
    TP    wall_torch_e, 6, 3, 5
    TP    wtorchs, 5, 3, 4
    TP    wtorchn, 5, 3, 6
    TB    smooth_stone_slab, 4, 1, 4, 4, 1, 6
    TB    smooth_stone_slab, 6, 1, 4, 6, 1, 6
    TP    smooth_stone_slab, 5, 1, 4
    TP    smooth_stone_slab, 5, 1, 6
    TIF   5, 1, 22
    TP    stone_bricks, 3, 1, 3
    TP    stone_bricks, 7, 1, 3
    TP    stone_bricks, 3, 1, 3
    TP    stone_bricks, 3, 1, 7
    TP    stone_bricks, 3, 1, 4
    TP    stone_bricks, 7, 1, 4
    TP    stone_bricks, 4, 1, 3
    TP    stone_bricks, 4, 1, 7
    TP    stone_bricks, 3, 1, 5
    TP    stone_bricks, 7, 1, 5
    TP    stone_bricks, 5, 1, 3
    TP    stone_bricks, 5, 1, 7
    TP    stone_bricks, 3, 1, 6
    TP    stone_bricks, 7, 1, 6
    TP    stone_bricks, 6, 1, 3
    TP    stone_bricks, 6, 1, 7
    TP    stone_bricks, 3, 1, 7
    TP    stone_bricks, 7, 1, 7
    TP    stone_bricks, 7, 1, 3
    TP    stone_bricks, 7, 1, 7
    TB    stone_bricks, 5, 1, 5, 5, 3, 5
    TP    water, 5, 4, 5
    TIF   6, 1, 67
    TP    cobblestone, 1, 3, 1
    TP    cobblestone, 9, 3, 1
    TP    cobblestone, 1, 3, 2
    TP    cobblestone, 9, 3, 2
    TP    cobblestone, 1, 3, 3
    TP    cobblestone, 9, 3, 3
    TP    cobblestone, 1, 3, 4
    TP    cobblestone, 9, 3, 4
    TP    cobblestone, 1, 3, 5
    TP    cobblestone, 9, 3, 5
    TP    cobblestone, 1, 3, 6
    TP    cobblestone, 9, 3, 6
    TP    cobblestone, 1, 3, 7
    TP    cobblestone, 9, 3, 7
    TP    cobblestone, 1, 3, 8
    TP    cobblestone, 9, 3, 8
    TP    cobblestone, 1, 3, 9
    TP    cobblestone, 9, 3, 9
    TP    cobblestone, 1, 3, 1
    TP    cobblestone, 1, 3, 9
    TP    cobblestone, 2, 3, 1
    TP    cobblestone, 2, 3, 9
    TP    cobblestone, 3, 3, 1
    TP    cobblestone, 3, 3, 9
    TP    cobblestone, 4, 3, 1
    TP    cobblestone, 4, 3, 9
    TP    cobblestone, 5, 3, 1
    TP    cobblestone, 5, 3, 9
    TP    cobblestone, 6, 3, 1
    TP    cobblestone, 6, 3, 9
    TP    cobblestone, 7, 3, 1
    TP    cobblestone, 7, 3, 9
    TP    cobblestone, 8, 3, 1
    TP    cobblestone, 8, 3, 9
    TP    cobblestone, 9, 3, 1
    TP    cobblestone, 9, 3, 9
    TP    cobblestone, 5, 1, 4
    TP    cobblestone, 5, 1, 6
    TP    cobblestone, 5, 3, 4
    TP    cobblestone, 5, 3, 6
    TP    cobblestone, 4, 1, 5
    TP    cobblestone, 6, 1, 5
    TP    cobblestone, 4, 3, 5
    TP    cobblestone, 6, 3, 5
    TP    cobblestone, 4, 1, 4
    TP    cobblestone, 6, 1, 4
    TP    cobblestone, 4, 1, 6
    TP    cobblestone, 6, 1, 6
    TP    cobblestone, 4, 2, 4
    TP    cobblestone, 6, 2, 4
    TP    cobblestone, 4, 2, 6
    TP    cobblestone, 6, 2, 6
    TP    cobblestone, 4, 3, 4
    TP    cobblestone, 6, 3, 4
    TP    cobblestone, 4, 3, 6
    TP    cobblestone, 6, 3, 6
    TP    wall_torch, 5, 3, 5
    TB    oplanks, 2, 3, 2, 8, 3, 3
    TB    oplanks, 2, 3, 4, 3, 3, 4
    TB    oplanks, 7, 3, 4, 8, 3, 4
    TB    oplanks, 2, 3, 5, 3, 3, 5
    TB    oplanks, 7, 3, 5, 8, 3, 5
    TB    oplanks, 2, 3, 6, 3, 3, 6
    TB    oplanks, 7, 3, 6, 8, 3, 6
    TB    oplanks, 2, 3, 7, 8, 3, 8
    TB    ladder_w, 9, 1, 3, 9, 3, 3
    TCALL loot, 3, 4, 8, LT_sh_crossing
    TEND
pt_sh_sstairs:
    TR    0, 0, 0, 4, 10, 7
    TCALL door, 1, 7, 0
    TCALL dopen, 1, 1, 7
    TB    cobblestone_stairs_s, 1, 6, 1, 3, 6, 1
    TB    stone_bricks, 1, 5, 1, 3, 5, 1
    TB    cobblestone_stairs_s, 1, 5, 2, 3, 5, 2
    TB    stone_bricks, 1, 4, 2, 3, 4, 2
    TB    cobblestone_stairs_s, 1, 4, 3, 3, 4, 3
    TB    stone_bricks, 1, 3, 3, 3, 3, 3
    TB    cobblestone_stairs_s, 1, 3, 4, 3, 3, 4
    TB    stone_bricks, 1, 2, 4, 3, 2, 4
    TB    cobblestone_stairs_s, 1, 2, 5, 3, 2, 5
    TB    stone_bricks, 1, 1, 5, 3, 1, 5
    TB    cobblestone_stairs_s, 1, 1, 6, 3, 1, 6
    TEND
pt_sh_stairs:
    TR    0, 0, 0, 4, 10, 4
    TCALL door, 1, 7, 0
    TCALL dopen, 1, 1, 4
    TP    stone_bricks, 2, 6, 1
    TP    stone_bricks, 1, 5, 1
    TP    smooth_stone_slab, 1, 6, 1
    TP    stone_bricks, 1, 5, 2
    TP    stone_bricks, 1, 4, 3
    TP    smooth_stone_slab, 1, 5, 3
    TP    stone_bricks, 2, 4, 3
    TP    stone_bricks, 3, 3, 3
    TP    smooth_stone_slab, 3, 4, 3
    TP    stone_bricks, 3, 3, 2
    TP    stone_bricks, 3, 2, 1
    TP    smooth_stone_slab, 3, 3, 1
    TP    stone_bricks, 2, 2, 1
    TP    stone_bricks, 1, 1, 1
    TP    smooth_stone_slab, 1, 2, 1
    TP    stone_bricks, 1, 1, 2
    TP    smooth_stone_slab, 1, 1, 3
    TEND
pt_sh_five:
    TR    0, 0, 0, 9, 8, 10
    TCALL door, 4, 3, 0
    TIF   0, 1, 1
    TB    cave, 0, 3, 1, 0, 5, 3
    TIF   2, 1, 1
    TB    cave, 9, 3, 1, 9, 5, 3
    TIF   1, 1, 1
    TB    cave, 0, 5, 7, 0, 7, 9
    TIF   3, 1, 1
    TB    cave, 9, 5, 7, 9, 7, 9
    TB    cave, 5, 1, 10, 7, 3, 10
    TA    1, 2, 1, 8, 2, 6
    TA    4, 1, 5, 4, 4, 9
    TA    8, 1, 5, 8, 4, 9
    TA    1, 4, 7, 3, 4, 9
    TA    1, 3, 5, 3, 3, 6
    TB    smooth_stone_slab, 1, 3, 4, 3, 3, 4
    TB    smooth_stone_slab, 1, 4, 6, 3, 4, 6
    TA    5, 1, 7, 7, 1, 8
    TB    smooth_stone_slab, 5, 1, 9, 7, 1, 9
    TB    smooth_stone_slab, 5, 2, 7, 7, 2, 7
    TB    smooth_stone_slab, 4, 5, 7, 4, 5, 9
    TB    smooth_stone_slab, 8, 5, 7, 8, 5, 9
    TB    smooth_stone_slab_double, 5, 5, 7, 7, 5, 9
    TP    wtorchs, 6, 5, 6
    TEND
pt_sh_chest:
    TR    0, 0, 0, 4, 4, 6
    TCALL door, 1, 1, 0
    TCALL dopen, 1, 1, 6
    TB    stone_bricks, 3, 1, 2, 3, 1, 4
    TP    stone_brick_slab, 3, 1, 1
    TP    stone_brick_slab, 3, 1, 5
    TP    stone_brick_slab, 3, 2, 2
    TP    stone_brick_slab, 3, 2, 4
    TB    stone_brick_slab, 2, 1, 2, 2, 1, 4
    TCALL once, 3, 2, 3, LT_sh_corridor
    TEND
pt_sh_library:
    TIF   0, 1, 1
    TR    0, 0, 0, 13, 10, 14
    TIF   0, 0, 1
    TR    0, 0, 0, 13, 5, 14
    TCALL door, 4, 1, 0
    TCALL webs7
    TB    oplanks, 1, 1, 1, 1, 4, 1
    TB    oplanks, 12, 1, 1, 12, 4, 1
    TP    wall_torch_e, 2, 3, 1
    TP    wall_torch_w, 11, 3, 1
    TIF   0, 1, 2
    TB    oplanks, 1, 6, 1, 1, 9, 1
    TB    oplanks, 12, 6, 1, 12, 9, 1
    TB    bookshelf, 1, 1, 2, 1, 4, 2
    TB    bookshelf, 12, 1, 2, 12, 4, 2
    TIF   0, 1, 2
    TB    bookshelf, 1, 6, 2, 1, 9, 2
    TB    bookshelf, 12, 6, 2, 12, 9, 2
    TB    bookshelf, 1, 1, 3, 1, 4, 3
    TB    bookshelf, 12, 1, 3, 12, 4, 3
    TIF   0, 1, 2
    TB    bookshelf, 1, 6, 3, 1, 9, 3
    TB    bookshelf, 12, 6, 3, 12, 9, 3
    TB    bookshelf, 1, 1, 4, 1, 4, 4
    TB    bookshelf, 12, 1, 4, 12, 4, 4
    TIF   0, 1, 2
    TB    bookshelf, 1, 6, 4, 1, 9, 4
    TB    bookshelf, 12, 6, 4, 12, 9, 4
    TB    oplanks, 1, 1, 5, 1, 4, 5
    TB    oplanks, 12, 1, 5, 12, 4, 5
    TP    wall_torch_e, 2, 3, 5
    TP    wall_torch_w, 11, 3, 5
    TIF   0, 1, 2
    TB    oplanks, 1, 6, 5, 1, 9, 5
    TB    oplanks, 12, 6, 5, 12, 9, 5
    TB    bookshelf, 1, 1, 6, 1, 4, 6
    TB    bookshelf, 12, 1, 6, 12, 4, 6
    TIF   0, 1, 2
    TB    bookshelf, 1, 6, 6, 1, 9, 6
    TB    bookshelf, 12, 6, 6, 12, 9, 6
    TB    bookshelf, 1, 1, 7, 1, 4, 7
    TB    bookshelf, 12, 1, 7, 12, 4, 7
    TIF   0, 1, 2
    TB    bookshelf, 1, 6, 7, 1, 9, 7
    TB    bookshelf, 12, 6, 7, 12, 9, 7
    TB    bookshelf, 1, 1, 8, 1, 4, 8
    TB    bookshelf, 12, 1, 8, 12, 4, 8
    TIF   0, 1, 2
    TB    bookshelf, 1, 6, 8, 1, 9, 8
    TB    bookshelf, 12, 6, 8, 12, 9, 8
    TB    oplanks, 1, 1, 9, 1, 4, 9
    TB    oplanks, 12, 1, 9, 12, 4, 9
    TP    wall_torch_e, 2, 3, 9
    TP    wall_torch_w, 11, 3, 9
    TIF   0, 1, 2
    TB    oplanks, 1, 6, 9, 1, 9, 9
    TB    oplanks, 12, 6, 9, 12, 9, 9
    TB    bookshelf, 1, 1, 10, 1, 4, 10
    TB    bookshelf, 12, 1, 10, 12, 4, 10
    TIF   0, 1, 2
    TB    bookshelf, 1, 6, 10, 1, 9, 10
    TB    bookshelf, 12, 6, 10, 12, 9, 10
    TB    bookshelf, 1, 1, 11, 1, 4, 11
    TB    bookshelf, 12, 1, 11, 12, 4, 11
    TIF   0, 1, 2
    TB    bookshelf, 1, 6, 11, 1, 9, 11
    TB    bookshelf, 12, 6, 11, 12, 9, 11
    TB    bookshelf, 1, 1, 12, 1, 4, 12
    TB    bookshelf, 12, 1, 12, 12, 4, 12
    TIF   0, 1, 2
    TB    bookshelf, 1, 6, 12, 1, 9, 12
    TB    bookshelf, 12, 6, 12, 12, 9, 12
    TB    oplanks, 1, 1, 13, 1, 4, 13
    TB    oplanks, 12, 1, 13, 12, 4, 13
    TP    wall_torch_e, 2, 3, 13
    TP    wall_torch_w, 11, 3, 13
    TIF   0, 1, 2
    TB    oplanks, 1, 6, 13, 1, 9, 13
    TB    oplanks, 12, 6, 13, 12, 9, 13
    TB    bookshelf, 3, 1, 3, 4, 3, 3
    TB    bookshelf, 6, 1, 3, 7, 3, 3
    TB    bookshelf, 9, 1, 3, 10, 3, 3
    TB    bookshelf, 3, 1, 5, 4, 3, 5
    TB    bookshelf, 6, 1, 5, 7, 3, 5
    TB    bookshelf, 9, 1, 5, 10, 3, 5
    TB    bookshelf, 3, 1, 7, 4, 3, 7
    TB    bookshelf, 6, 1, 7, 7, 3, 7
    TB    bookshelf, 9, 1, 7, 10, 3, 7
    TB    bookshelf, 3, 1, 9, 4, 3, 9
    TB    bookshelf, 6, 1, 9, 7, 3, 9
    TB    bookshelf, 9, 1, 9, 10, 3, 9
    TB    bookshelf, 3, 1, 11, 4, 3, 11
    TB    bookshelf, 6, 1, 11, 7, 3, 11
    TB    bookshelf, 9, 1, 11, 10, 3, 11
    TIF   0, 1, 36
    TB    oplanks, 1, 5, 1, 3, 5, 13
    TB    oplanks, 10, 5, 1, 12, 5, 13
    TB    oplanks, 4, 5, 1, 9, 5, 2
    TB    oplanks, 4, 5, 12, 9, 5, 13
    TB    oplanks, 8, 5, 11, 9, 5, 11
    TP    oplanks, 9, 5, 10
    TB    oak_fence_ns, 3, 6, 3, 3, 6, 11
    TB    oak_fence_ns, 10, 6, 3, 10, 6, 9
    TB    oak_fence_we, 4, 6, 2, 9, 6, 2
    TB    oak_fence_we, 4, 6, 12, 7, 6, 12
    TP    oak_fence_ne, 3, 6, 2
    TP    oak_fence_se, 3, 6, 12
    TP    oak_fence_nw, 10, 6, 2
    TP    oak_fence_sw, 8, 6, 12
    TP    oak_fence_ne, 8, 6, 11
    TP    oak_fence_sw, 9, 6, 11
    TP    oak_fence_ne, 9, 6, 10
    TP    oak_fence_sw, 10, 6, 10
    TB    ladder_s, 10, 1, 13, 10, 7, 13
    TP    ofencee, 6, 9, 7
    TP    ofencew, 7, 9, 7
    TP    ofencee, 6, 8, 7
    TP    ofencew, 7, 8, 7
    TB    oak_fence_nswe, 6, 7, 7, 7, 7, 7
    TP    ofencee, 5, 7, 7
    TP    ofencew, 8, 7, 7
    TP    oak_fence_ne, 6, 7, 6
    TP    oak_fence_se, 6, 7, 8
    TP    oak_fence_nw, 7, 7, 6
    TP    oak_fence_sw, 7, 7, 8
    TP    torch, 5, 8, 7
    TP    torch, 8, 8, 7
    TP    torch, 6, 8, 6
    TP    torch, 6, 8, 8
    TP    torch, 7, 8, 6
    TP    torch, 7, 8, 8
    TCALL loot, 3, 3, 5, LT_sh_library
    TIF   0, 1, 2
    TP    cave, 12, 9, 1
    TCALL loot, 12, 8, 1, LT_sh_library
    TEND
pt_sh_portal:
    TA    0, 0, 0, 10, 7, 15
    TCALL dgrates, 4, 1, 0
    TA    1, 6, 1, 1, 6, 14
    TA    9, 6, 1, 9, 6, 14
    TA    2, 6, 1, 8, 6, 2
    TA    2, 6, 14, 8, 6, 14
    TA    1, 1, 1, 2, 1, 4
    TA    8, 1, 1, 9, 1, 4
    TB    lava, 1, 1, 1, 1, 1, 3
    TB    lava, 9, 1, 1, 9, 1, 3
    TA    3, 1, 8, 7, 1, 12
    TB    lava, 4, 1, 9, 6, 1, 11
    TB    iron_bars_ns, 0, 3, 3, 0, 4, 3
    TB    iron_bars_ns, 10, 3, 3, 10, 4, 3
    TB    iron_bars_ns, 0, 3, 5, 0, 4, 5
    TB    iron_bars_ns, 10, 3, 5, 10, 4, 5
    TB    iron_bars_ns, 0, 3, 7, 0, 4, 7
    TB    iron_bars_ns, 10, 3, 7, 10, 4, 7
    TB    iron_bars_ns, 0, 3, 9, 0, 4, 9
    TB    iron_bars_ns, 10, 3, 9, 10, 4, 9
    TB    iron_bars_ns, 0, 3, 11, 0, 4, 11
    TB    iron_bars_ns, 10, 3, 11, 10, 4, 11
    TB    iron_bars_ns, 0, 3, 13, 0, 4, 13
    TB    iron_bars_ns, 10, 3, 13, 10, 4, 13
    TB    iron_bars_we, 2, 3, 15, 2, 4, 15
    TB    iron_bars_we, 4, 3, 15, 4, 4, 15
    TB    iron_bars_we, 6, 3, 15, 6, 4, 15
    TB    iron_bars_we, 8, 3, 15, 8, 4, 15
    TA    4, 1, 5, 6, 1, 7
    TA    4, 2, 6, 6, 2, 7
    TA    4, 3, 7, 6, 3, 7
    TP    stone_brick_stairs_n, 4, 1, 4
    TP    stone_brick_stairs_n, 4, 2, 5
    TP    stone_brick_stairs_n, 4, 3, 6
    TP    stone_brick_stairs_n, 5, 1, 4
    TP    stone_brick_stairs_n, 5, 2, 5
    TP    stone_brick_stairs_n, 5, 3, 6
    TP    stone_brick_stairs_n, 6, 1, 4
    TP    stone_brick_stairs_n, 6, 2, 5
    TP    stone_brick_stairs_n, 6, 3, 6
    TCALL portal
    TEND
pt_sh_filler:
    TIF   4, 1, 11
    TB    stone_bricks, 0, 0, 0, 4, 0, 0
    TP    stone_bricks, 0, 1, 0
    TB    cave, 1, 1, 0, 3, 1, 0
    TP    stone_bricks, 4, 1, 0
    TP    stone_bricks, 0, 2, 0
    TB    cave, 1, 2, 0, 3, 2, 0
    TP    stone_bricks, 4, 2, 0
    TP    stone_bricks, 0, 3, 0
    TB    cave, 1, 3, 0, 3, 3, 0
    TP    stone_bricks, 4, 3, 0
    TB    stone_bricks, 0, 4, 0, 4, 4, 0
    TIF   5, 1, 11
    TB    stone_bricks, 0, 0, 1, 4, 0, 1
    TP    stone_bricks, 0, 1, 1
    TB    cave, 1, 1, 1, 3, 1, 1
    TP    stone_bricks, 4, 1, 1
    TP    stone_bricks, 0, 2, 1
    TB    cave, 1, 2, 1, 3, 2, 1
    TP    stone_bricks, 4, 2, 1
    TP    stone_bricks, 0, 3, 1
    TB    cave, 1, 3, 1, 3, 3, 1
    TP    stone_bricks, 4, 3, 1
    TB    stone_bricks, 0, 4, 1, 4, 4, 1
    TIF   6, 1, 11
    TB    stone_bricks, 0, 0, 2, 4, 0, 2
    TP    stone_bricks, 0, 1, 2
    TB    cave, 1, 1, 2, 3, 1, 2
    TP    stone_bricks, 4, 1, 2
    TP    stone_bricks, 0, 2, 2
    TB    cave, 1, 2, 2, 3, 2, 2
    TP    stone_bricks, 4, 2, 2
    TP    stone_bricks, 0, 3, 2
    TB    cave, 1, 3, 2, 3, 3, 2
    TP    stone_bricks, 4, 3, 2
    TB    stone_bricks, 0, 4, 2, 4, 4, 2
    TEND
pt_door_wood:
    TB    stone_bricks, 0, 0, 0, 0, 2, 0
    TB    stone_bricks, 1, 2, 0, 2, 2, 0
    TB    stone_bricks, 2, 0, 0, 2, 1, 0
    TP    oak_door, 1, 0, 0
    TP    oak_door_upper, 1, 1, 0
    TEND
pt_door_iron:
    TB    stone_bricks, 0, 0, 0, 0, 2, 0
    TB    stone_bricks, 1, 2, 0, 2, 2, 0
    TB    stone_bricks, 2, 0, 0, 2, 1, 0
    TP    iron_door, 1, 0, 0
    TP    iron_door_upper, 1, 1, 0
    TP    stone_button_n, 2, 1, 1
    TP    stone_button_s, 2, 1, -1
    TEND
pt_door_grates:
    TB    cave, 1, 0, 0, 1, 1, 0
    TB    iron_bars_w, 0, 0, 0, 0, 1, 0
    TB    iron_bars_we, 0, 2, 0, 2, 2, 0
    TB    iron_bars_e, 2, 0, 0, 2, 1, 0
    TEND
pt_fo_cross:
    TB    nether_bricks, 7, 3, 0, 11, 4, 18
    TB    nether_bricks, 0, 3, 7, 18, 4, 11
    TB    air, 8, 5, 0, 10, 7, 18
    TB    air, 0, 5, 8, 18, 7, 10
    TB    nether_bricks, 7, 5, 0, 7, 5, 7
    TB    nether_bricks, 7, 5, 11, 7, 5, 18
    TB    nether_bricks, 11, 5, 0, 11, 5, 7
    TB    nether_bricks, 11, 5, 11, 11, 5, 18
    TB    nether_bricks, 0, 5, 7, 7, 5, 7
    TB    nether_bricks, 11, 5, 7, 18, 5, 7
    TB    nether_bricks, 0, 5, 11, 7, 5, 11
    TB    nether_bricks, 11, 5, 11, 18, 5, 11
    TB    nether_bricks, 7, 2, 0, 11, 2, 5
    TB    nether_bricks, 7, 2, 13, 11, 2, 18
    TB    nether_bricks, 7, 0, 0, 11, 1, 3
    TB    nether_bricks, 7, 0, 15, 11, 1, 18
    TC    nether_bricks, 7, -1, 0, 7, 0
    TC    nether_bricks, 7, -1, 18, 7, 18
    TC    nether_bricks, 7, -1, 1, 7, 1
    TC    nether_bricks, 7, -1, 17, 7, 17
    TC    nether_bricks, 7, -1, 2, 7, 2
    TC    nether_bricks, 7, -1, 16, 7, 16
    TC    nether_bricks, 8, -1, 0, 8, 0
    TC    nether_bricks, 8, -1, 18, 8, 18
    TC    nether_bricks, 8, -1, 1, 8, 1
    TC    nether_bricks, 8, -1, 17, 8, 17
    TC    nether_bricks, 8, -1, 2, 8, 2
    TC    nether_bricks, 8, -1, 16, 8, 16
    TC    nether_bricks, 9, -1, 0, 9, 0
    TC    nether_bricks, 9, -1, 18, 9, 18
    TC    nether_bricks, 9, -1, 1, 9, 1
    TC    nether_bricks, 9, -1, 17, 9, 17
    TC    nether_bricks, 9, -1, 2, 9, 2
    TC    nether_bricks, 9, -1, 16, 9, 16
    TC    nether_bricks, 10, -1, 0, 10, 0
    TC    nether_bricks, 10, -1, 18, 10, 18
    TC    nether_bricks, 10, -1, 1, 10, 1
    TC    nether_bricks, 10, -1, 17, 10, 17
    TC    nether_bricks, 10, -1, 2, 10, 2
    TC    nether_bricks, 10, -1, 16, 10, 16
    TC    nether_bricks, 11, -1, 0, 11, 0
    TC    nether_bricks, 11, -1, 18, 11, 18
    TC    nether_bricks, 11, -1, 1, 11, 1
    TC    nether_bricks, 11, -1, 17, 11, 17
    TC    nether_bricks, 11, -1, 2, 11, 2
    TC    nether_bricks, 11, -1, 16, 11, 16
    TB    nether_bricks, 0, 2, 7, 5, 2, 11
    TB    nether_bricks, 13, 2, 7, 18, 2, 11
    TB    nether_bricks, 0, 0, 7, 3, 1, 11
    TB    nether_bricks, 15, 0, 7, 18, 1, 11
    TC    nether_bricks, 0, -1, 7, 0, 7
    TC    nether_bricks, 18, -1, 7, 18, 7
    TC    nether_bricks, 0, -1, 8, 0, 8
    TC    nether_bricks, 18, -1, 8, 18, 8
    TC    nether_bricks, 0, -1, 9, 0, 9
    TC    nether_bricks, 18, -1, 9, 18, 9
    TC    nether_bricks, 0, -1, 10, 0, 10
    TC    nether_bricks, 18, -1, 10, 18, 10
    TC    nether_bricks, 0, -1, 11, 0, 11
    TC    nether_bricks, 18, -1, 11, 18, 11
    TC    nether_bricks, 1, -1, 7, 1, 7
    TC    nether_bricks, 17, -1, 7, 17, 7
    TC    nether_bricks, 1, -1, 8, 1, 8
    TC    nether_bricks, 17, -1, 8, 17, 8
    TC    nether_bricks, 1, -1, 9, 1, 9
    TC    nether_bricks, 17, -1, 9, 17, 9
    TC    nether_bricks, 1, -1, 10, 1, 10
    TC    nether_bricks, 17, -1, 10, 17, 10
    TC    nether_bricks, 1, -1, 11, 1, 11
    TC    nether_bricks, 17, -1, 11, 17, 11
    TC    nether_bricks, 2, -1, 7, 2, 7
    TC    nether_bricks, 16, -1, 7, 16, 7
    TC    nether_bricks, 2, -1, 8, 2, 8
    TC    nether_bricks, 16, -1, 8, 16, 8
    TC    nether_bricks, 2, -1, 9, 2, 9
    TC    nether_bricks, 16, -1, 9, 16, 9
    TC    nether_bricks, 2, -1, 10, 2, 10
    TC    nether_bricks, 16, -1, 10, 16, 10
    TC    nether_bricks, 2, -1, 11, 2, 11
    TC    nether_bricks, 16, -1, 11, 16, 11
    TEND
pt_fo_bridge:
    TB    nether_bricks, 0, 3, 0, 4, 4, 18
    TB    air, 1, 5, 0, 3, 7, 18
    TB    nether_bricks, 0, 5, 0, 0, 5, 18
    TB    nether_bricks, 4, 5, 0, 4, 5, 18
    TB    nether_bricks, 0, 2, 0, 4, 2, 5
    TB    nether_bricks, 0, 2, 13, 4, 2, 18
    TB    nether_bricks, 0, 0, 0, 4, 1, 3
    TB    nether_bricks, 0, 0, 15, 4, 1, 18
    TC    nether_bricks, 0, -1, 0, 0, 0
    TC    nether_bricks, 0, -1, 18, 0, 18
    TC    nether_bricks, 0, -1, 1, 0, 1
    TC    nether_bricks, 0, -1, 17, 0, 17
    TC    nether_bricks, 0, -1, 2, 0, 2
    TC    nether_bricks, 0, -1, 16, 0, 16
    TC    nether_bricks, 1, -1, 0, 1, 0
    TC    nether_bricks, 1, -1, 18, 1, 18
    TC    nether_bricks, 1, -1, 1, 1, 1
    TC    nether_bricks, 1, -1, 17, 1, 17
    TC    nether_bricks, 1, -1, 2, 1, 2
    TC    nether_bricks, 1, -1, 16, 1, 16
    TC    nether_bricks, 2, -1, 0, 2, 0
    TC    nether_bricks, 2, -1, 18, 2, 18
    TC    nether_bricks, 2, -1, 1, 2, 1
    TC    nether_bricks, 2, -1, 17, 2, 17
    TC    nether_bricks, 2, -1, 2, 2, 2
    TC    nether_bricks, 2, -1, 16, 2, 16
    TC    nether_bricks, 3, -1, 0, 3, 0
    TC    nether_bricks, 3, -1, 18, 3, 18
    TC    nether_bricks, 3, -1, 1, 3, 1
    TC    nether_bricks, 3, -1, 17, 3, 17
    TC    nether_bricks, 3, -1, 2, 3, 2
    TC    nether_bricks, 3, -1, 16, 3, 16
    TC    nether_bricks, 4, -1, 0, 4, 0
    TC    nether_bricks, 4, -1, 18, 4, 18
    TC    nether_bricks, 4, -1, 1, 4, 1
    TC    nether_bricks, 4, -1, 17, 4, 17
    TC    nether_bricks, 4, -1, 2, 4, 2
    TC    nether_bricks, 4, -1, 16, 4, 16
    TB    nether_brick_fence_nse, 0, 1, 1, 0, 4, 1
    TB    nether_brick_fence_nse, 0, 3, 4, 0, 4, 4
    TB    nether_brick_fence_nse, 0, 3, 14, 0, 4, 14
    TB    nether_brick_fence_nse, 0, 1, 17, 0, 4, 17
    TB    nether_brick_fence_nsw, 4, 1, 1, 4, 4, 1
    TB    nether_brick_fence_nsw, 4, 3, 4, 4, 4, 4
    TB    nether_brick_fence_nsw, 4, 3, 14, 4, 4, 14
    TB    nether_brick_fence_nsw, 4, 1, 17, 4, 4, 17
    TEND
pt_fo_room:
    TB    nether_bricks, 0, 0, 0, 6, 1, 6
    TB    air, 0, 2, 0, 6, 7, 6
    TB    nether_bricks, 0, 2, 0, 1, 6, 0
    TB    nether_bricks, 0, 2, 6, 1, 6, 6
    TB    nether_bricks, 5, 2, 0, 6, 6, 0
    TB    nether_bricks, 5, 2, 6, 6, 6, 6
    TB    nether_bricks, 0, 2, 0, 0, 6, 1
    TB    nether_bricks, 0, 2, 5, 0, 6, 6
    TB    nether_bricks, 6, 2, 0, 6, 6, 1
    TB    nether_bricks, 6, 2, 5, 6, 6, 6
    TB    nether_bricks, 2, 6, 0, 4, 6, 0
    TB    nether_brick_fence_we, 2, 5, 0, 4, 5, 0
    TB    nether_bricks, 2, 6, 6, 4, 6, 6
    TB    nether_brick_fence_we, 2, 5, 6, 4, 5, 6
    TB    nether_bricks, 0, 6, 2, 0, 6, 4
    TB    nether_brick_fence_ns, 0, 5, 2, 0, 5, 4
    TB    nether_bricks, 6, 6, 2, 6, 6, 4
    TB    nether_brick_fence_ns, 6, 5, 2, 6, 5, 4
    TC    nether_bricks, 0, -1, 0, 6, 6
    TEND
pt_fo_stairs:
    TB    nether_bricks, 0, 0, 0, 6, 1, 6
    TB    air, 0, 2, 0, 6, 10, 6
    TB    nether_bricks, 0, 2, 0, 1, 8, 0
    TB    nether_bricks, 5, 2, 0, 6, 8, 0
    TB    nether_bricks, 0, 2, 1, 0, 8, 6
    TB    nether_bricks, 6, 2, 1, 6, 8, 6
    TB    nether_bricks, 1, 2, 6, 5, 8, 6
    TB    nether_brick_fence_ns, 0, 3, 2, 0, 5, 4
    TB    nether_brick_fence_ns, 6, 3, 2, 6, 5, 2
    TB    nether_brick_fence_ns, 6, 3, 4, 6, 5, 4
    TP    nether_bricks, 5, 2, 5
    TB    nether_bricks, 4, 2, 5, 4, 3, 5
    TB    nether_bricks, 3, 2, 5, 3, 4, 5
    TB    nether_bricks, 2, 2, 5, 2, 5, 5
    TB    nether_bricks, 1, 2, 5, 1, 6, 5
    TB    nether_bricks, 1, 7, 1, 5, 7, 4
    TB    air, 6, 8, 2, 6, 8, 4
    TB    nether_bricks, 2, 6, 0, 4, 8, 0
    TB    nether_brick_fence_we, 2, 5, 0, 4, 5, 0
    TC    nether_bricks, 0, -1, 0, 6, 6
    TEND
pt_fo_throne:
    TB    air, 0, 2, 0, 6, 7, 7
    TB    nether_bricks, 1, 0, 0, 5, 1, 7
    TB    nether_bricks, 1, 2, 1, 5, 2, 7
    TB    nether_bricks, 1, 3, 2, 5, 3, 7
    TB    nether_bricks, 1, 4, 3, 5, 4, 7
    TB    nether_bricks, 1, 2, 0, 1, 4, 2
    TB    nether_bricks, 5, 2, 0, 5, 4, 2
    TB    nether_bricks, 1, 5, 2, 1, 5, 3
    TB    nether_bricks, 5, 5, 2, 5, 5, 3
    TB    nether_bricks, 0, 5, 3, 0, 5, 8
    TB    nether_bricks, 6, 5, 3, 6, 5, 8
    TB    nether_bricks, 1, 5, 8, 5, 5, 8
    TP    nether_brick_fence_w, 1, 6, 3
    TP    nether_brick_fence_e, 5, 6, 3
    TP    nether_brick_fence_ne, 0, 6, 3
    TP    nether_brick_fence_nw, 6, 6, 3
    TB    nether_brick_fence_ns, 0, 6, 4, 0, 6, 7
    TB    nether_brick_fence_ns, 6, 6, 4, 6, 6, 7
    TP    nether_brick_fence_se, 0, 6, 8
    TP    nether_brick_fence_sw, 6, 6, 8
    TB    nether_brick_fence_we, 1, 6, 8, 5, 6, 8
    TP    nether_brick_fence_e, 1, 7, 8
    TB    nether_brick_fence_we, 2, 7, 8, 4, 7, 8
    TP    nether_brick_fence_w, 5, 7, 8
    TP    nether_brick_fence_e, 2, 8, 8
    TP    nether_brick_fence_we, 3, 8, 8
    TP    nether_brick_fence_w, 4, 8, 8
    TCALL blaze, 3, 5, 5
    TC    nether_bricks, 0, -1, 0, 6, 6
    TEND
pt_fo_castle:
    TB    nether_bricks, 0, 3, 0, 12, 4, 12
    TB    air, 0, 5, 0, 12, 13, 12
    TB    nether_bricks, 0, 5, 0, 1, 12, 12
    TB    nether_bricks, 11, 5, 0, 12, 12, 12
    TB    nether_bricks, 2, 5, 11, 4, 12, 12
    TB    nether_bricks, 8, 5, 11, 10, 12, 12
    TB    nether_bricks, 5, 9, 11, 7, 12, 12
    TB    nether_bricks, 2, 5, 0, 4, 12, 1
    TB    nether_bricks, 8, 5, 0, 10, 12, 1
    TB    nether_bricks, 5, 9, 0, 7, 12, 1
    TB    nether_bricks, 2, 11, 2, 10, 12, 10
    TB    nether_brick_fence, 5, 8, 0, 7, 8, 0
    TB    nether_brick_fence_we, 1, 10, 0, 1, 11, 0
    TB    nether_brick_fence_we, 1, 10, 12, 1, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 1, 0, 11, 1
    TB    nether_brick_fence_ns, 12, 10, 1, 12, 11, 1
    TP    nether_bricks, 1, 13, 0
    TP    nether_bricks, 1, 13, 12
    TP    nether_bricks, 0, 13, 1
    TP    nether_bricks, 12, 13, 1
    TP    nether_brick_fence_we, 2, 13, 0
    TP    nether_brick_fence_we, 2, 13, 12
    TP    nether_brick_fence_ns, 0, 13, 2
    TP    nether_brick_fence_ns, 12, 13, 2
    TB    nether_brick_fence_we, 3, 10, 0, 3, 11, 0
    TB    nether_brick_fence_we, 3, 10, 12, 3, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 3, 0, 11, 3
    TB    nether_brick_fence_ns, 12, 10, 3, 12, 11, 3
    TP    nether_bricks, 3, 13, 0
    TP    nether_bricks, 3, 13, 12
    TP    nether_bricks, 0, 13, 3
    TP    nether_bricks, 12, 13, 3
    TP    nether_brick_fence_we, 4, 13, 0
    TP    nether_brick_fence_we, 4, 13, 12
    TP    nether_brick_fence_ns, 0, 13, 4
    TP    nether_brick_fence_ns, 12, 13, 4
    TB    nether_brick_fence_we, 5, 10, 0, 5, 11, 0
    TB    nether_brick_fence_we, 5, 10, 12, 5, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 5, 0, 11, 5
    TB    nether_brick_fence_ns, 12, 10, 5, 12, 11, 5
    TP    nether_bricks, 5, 13, 0
    TP    nether_bricks, 5, 13, 12
    TP    nether_bricks, 0, 13, 5
    TP    nether_bricks, 12, 13, 5
    TP    nether_brick_fence_we, 6, 13, 0
    TP    nether_brick_fence_we, 6, 13, 12
    TP    nether_brick_fence_ns, 0, 13, 6
    TP    nether_brick_fence_ns, 12, 13, 6
    TB    nether_brick_fence_we, 7, 10, 0, 7, 11, 0
    TB    nether_brick_fence_we, 7, 10, 12, 7, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 7, 0, 11, 7
    TB    nether_brick_fence_ns, 12, 10, 7, 12, 11, 7
    TP    nether_bricks, 7, 13, 0
    TP    nether_bricks, 7, 13, 12
    TP    nether_bricks, 0, 13, 7
    TP    nether_bricks, 12, 13, 7
    TP    nether_brick_fence_we, 8, 13, 0
    TP    nether_brick_fence_we, 8, 13, 12
    TP    nether_brick_fence_ns, 0, 13, 8
    TP    nether_brick_fence_ns, 12, 13, 8
    TB    nether_brick_fence_we, 9, 10, 0, 9, 11, 0
    TB    nether_brick_fence_we, 9, 10, 12, 9, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 9, 0, 11, 9
    TB    nether_brick_fence_ns, 12, 10, 9, 12, 11, 9
    TP    nether_bricks, 9, 13, 0
    TP    nether_bricks, 9, 13, 12
    TP    nether_bricks, 0, 13, 9
    TP    nether_bricks, 12, 13, 9
    TP    nether_brick_fence_we, 10, 13, 0
    TP    nether_brick_fence_we, 10, 13, 12
    TP    nether_brick_fence_ns, 0, 13, 10
    TP    nether_brick_fence_ns, 12, 13, 10
    TB    nether_brick_fence_we, 11, 10, 0, 11, 11, 0
    TB    nether_brick_fence_we, 11, 10, 12, 11, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 11, 0, 11, 11
    TB    nether_brick_fence_ns, 12, 10, 11, 12, 11, 11
    TP    nether_bricks, 11, 13, 0
    TP    nether_bricks, 11, 13, 12
    TP    nether_bricks, 0, 13, 11
    TP    nether_bricks, 12, 13, 11
    TP    nether_brick_fence_ne, 0, 13, 0
    TP    nether_brick_fence_se, 0, 13, 12
    TP    nether_brick_fence_sw, 12, 13, 12
    TP    nether_brick_fence_nw, 12, 13, 0
    TB    nether_brick_fence_nsw, 1, 7, 3, 1, 8, 3
    TB    nether_brick_fence_nse, 11, 7, 3, 11, 8, 3
    TB    nether_brick_fence_nsw, 1, 7, 5, 1, 8, 5
    TB    nether_brick_fence_nse, 11, 7, 5, 11, 8, 5
    TB    nether_brick_fence_nsw, 1, 7, 7, 1, 8, 7
    TB    nether_brick_fence_nse, 11, 7, 7, 11, 8, 7
    TB    nether_brick_fence_nsw, 1, 7, 9, 1, 8, 9
    TB    nether_brick_fence_nse, 11, 7, 9, 11, 8, 9
    TB    nether_bricks, 4, 2, 0, 8, 2, 12
    TB    nether_bricks, 0, 2, 4, 12, 2, 8
    TB    nether_bricks, 4, 0, 0, 8, 1, 3
    TB    nether_bricks, 4, 0, 9, 8, 1, 12
    TB    nether_bricks, 0, 0, 4, 3, 1, 8
    TB    nether_bricks, 9, 0, 4, 12, 1, 8
    TC    nether_bricks, 4, -1, 0, 4, 0
    TC    nether_bricks, 4, -1, 12, 4, 12
    TC    nether_bricks, 4, -1, 1, 4, 1
    TC    nether_bricks, 4, -1, 11, 4, 11
    TC    nether_bricks, 4, -1, 2, 4, 2
    TC    nether_bricks, 4, -1, 10, 4, 10
    TC    nether_bricks, 5, -1, 0, 5, 0
    TC    nether_bricks, 5, -1, 12, 5, 12
    TC    nether_bricks, 5, -1, 1, 5, 1
    TC    nether_bricks, 5, -1, 11, 5, 11
    TC    nether_bricks, 5, -1, 2, 5, 2
    TC    nether_bricks, 5, -1, 10, 5, 10
    TC    nether_bricks, 6, -1, 0, 6, 0
    TC    nether_bricks, 6, -1, 12, 6, 12
    TC    nether_bricks, 6, -1, 1, 6, 1
    TC    nether_bricks, 6, -1, 11, 6, 11
    TC    nether_bricks, 6, -1, 2, 6, 2
    TC    nether_bricks, 6, -1, 10, 6, 10
    TC    nether_bricks, 7, -1, 0, 7, 0
    TC    nether_bricks, 7, -1, 12, 7, 12
    TC    nether_bricks, 7, -1, 1, 7, 1
    TC    nether_bricks, 7, -1, 11, 7, 11
    TC    nether_bricks, 7, -1, 2, 7, 2
    TC    nether_bricks, 7, -1, 10, 7, 10
    TC    nether_bricks, 8, -1, 0, 8, 0
    TC    nether_bricks, 8, -1, 12, 8, 12
    TC    nether_bricks, 8, -1, 1, 8, 1
    TC    nether_bricks, 8, -1, 11, 8, 11
    TC    nether_bricks, 8, -1, 2, 8, 2
    TC    nether_bricks, 8, -1, 10, 8, 10
    TC    nether_bricks, 0, -1, 4, 0, 4
    TC    nether_bricks, 12, -1, 4, 12, 4
    TC    nether_bricks, 0, -1, 5, 0, 5
    TC    nether_bricks, 12, -1, 5, 12, 5
    TC    nether_bricks, 0, -1, 6, 0, 6
    TC    nether_bricks, 12, -1, 6, 12, 6
    TC    nether_bricks, 0, -1, 7, 0, 7
    TC    nether_bricks, 12, -1, 7, 12, 7
    TC    nether_bricks, 0, -1, 8, 0, 8
    TC    nether_bricks, 12, -1, 8, 12, 8
    TC    nether_bricks, 1, -1, 4, 1, 4
    TC    nether_bricks, 11, -1, 4, 11, 4
    TC    nether_bricks, 1, -1, 5, 1, 5
    TC    nether_bricks, 11, -1, 5, 11, 5
    TC    nether_bricks, 1, -1, 6, 1, 6
    TC    nether_bricks, 11, -1, 6, 11, 6
    TC    nether_bricks, 1, -1, 7, 1, 7
    TC    nether_bricks, 11, -1, 7, 11, 7
    TC    nether_bricks, 1, -1, 8, 1, 8
    TC    nether_bricks, 11, -1, 8, 11, 8
    TC    nether_bricks, 2, -1, 4, 2, 4
    TC    nether_bricks, 10, -1, 4, 10, 4
    TC    nether_bricks, 2, -1, 5, 2, 5
    TC    nether_bricks, 10, -1, 5, 10, 5
    TC    nether_bricks, 2, -1, 6, 2, 6
    TC    nether_bricks, 10, -1, 6, 10, 6
    TC    nether_bricks, 2, -1, 7, 2, 7
    TC    nether_bricks, 10, -1, 7, 10, 7
    TC    nether_bricks, 2, -1, 8, 2, 8
    TC    nether_bricks, 10, -1, 8, 10, 8
    TB    nether_bricks, 5, 5, 5, 7, 5, 7
    TB    air, 6, 1, 6, 6, 4, 6
    TP    nether_bricks, 6, 0, 6
    TP    lava, 6, 5, 6
    TEND
pt_fo_stalk:
    TB    nether_bricks, 0, 3, 0, 12, 4, 12
    TB    air, 0, 5, 0, 12, 13, 12
    TB    nether_bricks, 0, 5, 0, 1, 12, 12
    TB    nether_bricks, 11, 5, 0, 12, 12, 12
    TB    nether_bricks, 2, 5, 11, 4, 12, 12
    TB    nether_bricks, 8, 5, 11, 10, 12, 12
    TB    nether_bricks, 5, 9, 11, 7, 12, 12
    TB    nether_bricks, 2, 5, 0, 4, 12, 1
    TB    nether_bricks, 8, 5, 0, 10, 12, 1
    TB    nether_bricks, 5, 9, 0, 7, 12, 1
    TB    nether_bricks, 2, 11, 2, 10, 12, 10
    TB    nether_brick_fence_we, 1, 10, 0, 1, 11, 0
    TB    nether_brick_fence_we, 1, 10, 12, 1, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 1, 0, 11, 1
    TB    nether_brick_fence_ns, 12, 10, 1, 12, 11, 1
    TP    nether_bricks, 1, 13, 0
    TP    nether_bricks, 1, 13, 12
    TP    nether_bricks, 0, 13, 1
    TP    nether_bricks, 12, 13, 1
    TP    nether_brick_fence_we, 2, 13, 0
    TP    nether_brick_fence_we, 2, 13, 12
    TP    nether_brick_fence_ns, 0, 13, 2
    TP    nether_brick_fence_ns, 12, 13, 2
    TB    nether_brick_fence_we, 3, 10, 0, 3, 11, 0
    TB    nether_brick_fence_we, 3, 10, 12, 3, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 3, 0, 11, 3
    TB    nether_brick_fence_ns, 12, 10, 3, 12, 11, 3
    TP    nether_bricks, 3, 13, 0
    TP    nether_bricks, 3, 13, 12
    TP    nether_bricks, 0, 13, 3
    TP    nether_bricks, 12, 13, 3
    TP    nether_brick_fence_we, 4, 13, 0
    TP    nether_brick_fence_we, 4, 13, 12
    TP    nether_brick_fence_ns, 0, 13, 4
    TP    nether_brick_fence_ns, 12, 13, 4
    TB    nether_brick_fence_we, 5, 10, 0, 5, 11, 0
    TB    nether_brick_fence_we, 5, 10, 12, 5, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 5, 0, 11, 5
    TB    nether_brick_fence_ns, 12, 10, 5, 12, 11, 5
    TP    nether_bricks, 5, 13, 0
    TP    nether_bricks, 5, 13, 12
    TP    nether_bricks, 0, 13, 5
    TP    nether_bricks, 12, 13, 5
    TP    nether_brick_fence_we, 6, 13, 0
    TP    nether_brick_fence_we, 6, 13, 12
    TP    nether_brick_fence_ns, 0, 13, 6
    TP    nether_brick_fence_ns, 12, 13, 6
    TB    nether_brick_fence_we, 7, 10, 0, 7, 11, 0
    TB    nether_brick_fence_we, 7, 10, 12, 7, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 7, 0, 11, 7
    TB    nether_brick_fence_ns, 12, 10, 7, 12, 11, 7
    TP    nether_bricks, 7, 13, 0
    TP    nether_bricks, 7, 13, 12
    TP    nether_bricks, 0, 13, 7
    TP    nether_bricks, 12, 13, 7
    TP    nether_brick_fence_we, 8, 13, 0
    TP    nether_brick_fence_we, 8, 13, 12
    TP    nether_brick_fence_ns, 0, 13, 8
    TP    nether_brick_fence_ns, 12, 13, 8
    TB    nether_brick_fence_we, 9, 10, 0, 9, 11, 0
    TB    nether_brick_fence_we, 9, 10, 12, 9, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 9, 0, 11, 9
    TB    nether_brick_fence_ns, 12, 10, 9, 12, 11, 9
    TP    nether_bricks, 9, 13, 0
    TP    nether_bricks, 9, 13, 12
    TP    nether_bricks, 0, 13, 9
    TP    nether_bricks, 12, 13, 9
    TP    nether_brick_fence_we, 10, 13, 0
    TP    nether_brick_fence_we, 10, 13, 12
    TP    nether_brick_fence_ns, 0, 13, 10
    TP    nether_brick_fence_ns, 12, 13, 10
    TB    nether_brick_fence_we, 11, 10, 0, 11, 11, 0
    TB    nether_brick_fence_we, 11, 10, 12, 11, 11, 12
    TB    nether_brick_fence_ns, 0, 10, 11, 0, 11, 11
    TB    nether_brick_fence_ns, 12, 10, 11, 12, 11, 11
    TP    nether_bricks, 11, 13, 0
    TP    nether_bricks, 11, 13, 12
    TP    nether_bricks, 0, 13, 11
    TP    nether_bricks, 12, 13, 11
    TP    nether_brick_fence_ne, 0, 13, 0
    TP    nether_brick_fence_se, 0, 13, 12
    TP    nether_brick_fence_sw, 12, 13, 12
    TP    nether_brick_fence_nw, 12, 13, 0
    TB    nether_brick_fence_nsw, 1, 7, 3, 1, 8, 3
    TB    nether_brick_fence_nse, 11, 7, 3, 11, 8, 3
    TB    nether_brick_fence_nsw, 1, 7, 5, 1, 8, 5
    TB    nether_brick_fence_nse, 11, 7, 5, 11, 8, 5
    TB    nether_brick_fence_nsw, 1, 7, 7, 1, 8, 7
    TB    nether_brick_fence_nse, 11, 7, 7, 11, 8, 7
    TB    nether_brick_fence_nsw, 1, 7, 9, 1, 8, 9
    TB    nether_brick_fence_nse, 11, 7, 9, 11, 8, 9
    TB    nether_brick_stairs_n, 5, 5, 4, 7, 5, 4
    TB    nether_brick_stairs_n, 5, 6, 5, 7, 6, 5
    TB    nether_bricks, 5, 5, 5, 7, 5, 5
    TB    air, 5, 7, 5, 7, 10, 5
    TB    nether_brick_stairs_n, 5, 7, 6, 7, 7, 6
    TB    nether_bricks, 5, 5, 6, 7, 6, 6
    TB    air, 5, 8, 6, 7, 11, 6
    TB    nether_brick_stairs_n, 5, 8, 7, 7, 8, 7
    TB    nether_bricks, 5, 5, 7, 7, 7, 7
    TB    air, 5, 9, 7, 7, 12, 7
    TB    nether_brick_stairs_n, 5, 9, 8, 7, 9, 8
    TB    nether_bricks, 5, 5, 8, 7, 8, 8
    TB    air, 5, 10, 8, 7, 13, 8
    TB    nether_brick_stairs_n, 5, 10, 9, 7, 10, 9
    TB    nether_bricks, 5, 8, 9, 7, 9, 9
    TB    air, 5, 11, 9, 7, 14, 9
    TB    nether_brick_stairs_n, 5, 11, 10, 7, 11, 10
    TB    nether_bricks, 5, 8, 10, 7, 10, 10
    TB    air, 5, 12, 10, 7, 15, 10
    TB    nether_brick_stairs_n, 5, 12, 11, 7, 12, 11
    TB    nether_brick_fence_nse, 5, 6, 7, 5, 7, 7
    TB    nether_brick_fence_nsw, 7, 6, 7, 7, 7, 7
    TB    air, 5, 13, 12, 7, 13, 12
    TB    nether_bricks, 2, 5, 2, 3, 5, 3
    TB    nether_bricks, 2, 5, 9, 3, 5, 10
    TB    nether_bricks, 2, 5, 4, 2, 5, 8
    TB    nether_bricks, 9, 5, 2, 10, 5, 3
    TB    nether_bricks, 9, 5, 9, 10, 5, 10
    TB    nether_bricks, 10, 5, 4, 10, 5, 8
    TB    nether_brick_stairs_w, 4, 5, 2, 4, 5, 3
    TB    nether_brick_stairs_w, 4, 5, 9, 4, 5, 10
    TB    nether_brick_stairs_e, 8, 5, 2, 8, 5, 3
    TB    nether_brick_stairs_e, 8, 5, 9, 8, 5, 10
    TB    soul_sand, 3, 4, 4, 4, 4, 8
    TB    soul_sand, 8, 4, 4, 9, 4, 8
    TB    nether_wart, 3, 5, 4, 4, 5, 8
    TB    nether_wart, 8, 5, 4, 9, 5, 8
    TB    nether_bricks, 4, 2, 0, 8, 2, 12
    TB    nether_bricks, 0, 2, 4, 12, 2, 8
    TB    nether_bricks, 4, 0, 0, 8, 1, 3
    TB    nether_bricks, 4, 0, 9, 8, 1, 12
    TB    nether_bricks, 0, 0, 4, 3, 1, 8
    TB    nether_bricks, 9, 0, 4, 12, 1, 8
    TC    nether_bricks, 4, -1, 0, 4, 0
    TC    nether_bricks, 4, -1, 12, 4, 12
    TC    nether_bricks, 4, -1, 1, 4, 1
    TC    nether_bricks, 4, -1, 11, 4, 11
    TC    nether_bricks, 4, -1, 2, 4, 2
    TC    nether_bricks, 4, -1, 10, 4, 10
    TC    nether_bricks, 5, -1, 0, 5, 0
    TC    nether_bricks, 5, -1, 12, 5, 12
    TC    nether_bricks, 5, -1, 1, 5, 1
    TC    nether_bricks, 5, -1, 11, 5, 11
    TC    nether_bricks, 5, -1, 2, 5, 2
    TC    nether_bricks, 5, -1, 10, 5, 10
    TC    nether_bricks, 6, -1, 0, 6, 0
    TC    nether_bricks, 6, -1, 12, 6, 12
    TC    nether_bricks, 6, -1, 1, 6, 1
    TC    nether_bricks, 6, -1, 11, 6, 11
    TC    nether_bricks, 6, -1, 2, 6, 2
    TC    nether_bricks, 6, -1, 10, 6, 10
    TC    nether_bricks, 7, -1, 0, 7, 0
    TC    nether_bricks, 7, -1, 12, 7, 12
    TC    nether_bricks, 7, -1, 1, 7, 1
    TC    nether_bricks, 7, -1, 11, 7, 11
    TC    nether_bricks, 7, -1, 2, 7, 2
    TC    nether_bricks, 7, -1, 10, 7, 10
    TC    nether_bricks, 8, -1, 0, 8, 0
    TC    nether_bricks, 8, -1, 12, 8, 12
    TC    nether_bricks, 8, -1, 1, 8, 1
    TC    nether_bricks, 8, -1, 11, 8, 11
    TC    nether_bricks, 8, -1, 2, 8, 2
    TC    nether_bricks, 8, -1, 10, 8, 10
    TC    nether_bricks, 0, -1, 4, 0, 4
    TC    nether_bricks, 12, -1, 4, 12, 4
    TC    nether_bricks, 0, -1, 5, 0, 5
    TC    nether_bricks, 12, -1, 5, 12, 5
    TC    nether_bricks, 0, -1, 6, 0, 6
    TC    nether_bricks, 12, -1, 6, 12, 6
    TC    nether_bricks, 0, -1, 7, 0, 7
    TC    nether_bricks, 12, -1, 7, 12, 7
    TC    nether_bricks, 0, -1, 8, 0, 8
    TC    nether_bricks, 12, -1, 8, 12, 8
    TC    nether_bricks, 1, -1, 4, 1, 4
    TC    nether_bricks, 11, -1, 4, 11, 4
    TC    nether_bricks, 1, -1, 5, 1, 5
    TC    nether_bricks, 11, -1, 5, 11, 5
    TC    nether_bricks, 1, -1, 6, 1, 6
    TC    nether_bricks, 11, -1, 6, 11, 6
    TC    nether_bricks, 1, -1, 7, 1, 7
    TC    nether_bricks, 11, -1, 7, 11, 7
    TC    nether_bricks, 1, -1, 8, 1, 8
    TC    nether_bricks, 11, -1, 8, 11, 8
    TC    nether_bricks, 2, -1, 4, 2, 4
    TC    nether_bricks, 10, -1, 4, 10, 4
    TC    nether_bricks, 2, -1, 5, 2, 5
    TC    nether_bricks, 10, -1, 5, 10, 5
    TC    nether_bricks, 2, -1, 6, 2, 6
    TC    nether_bricks, 10, -1, 6, 10, 6
    TC    nether_bricks, 2, -1, 7, 2, 7
    TC    nether_bricks, 10, -1, 7, 10, 7
    TC    nether_bricks, 2, -1, 8, 2, 8
    TC    nether_bricks, 10, -1, 8, 10, 8
    TEND
pt_fo_corr:
    TB    nether_bricks, 0, 0, 0, 4, 1, 4
    TB    air, 0, 2, 0, 4, 5, 4
    TB    nether_bricks, 0, 2, 0, 0, 5, 4
    TB    nether_bricks, 4, 2, 0, 4, 5, 4
    TB    nether_brick_fence_ns, 0, 3, 1, 0, 4, 1
    TB    nether_brick_fence_ns, 0, 3, 3, 0, 4, 3
    TB    nether_brick_fence_ns, 4, 3, 1, 4, 4, 1
    TB    nether_brick_fence_ns, 4, 3, 3, 4, 4, 3
    TB    nether_bricks, 0, 6, 0, 4, 6, 4
    TC    nether_bricks, 0, -1, 0, 4, 4
    TEND
pt_fo_ccross:
    TB    nether_bricks, 0, 0, 0, 4, 1, 4
    TB    air, 0, 2, 0, 4, 5, 4
    TB    nether_bricks, 0, 2, 0, 0, 5, 0
    TB    nether_bricks, 4, 2, 0, 4, 5, 0
    TB    nether_bricks, 0, 2, 4, 0, 5, 4
    TB    nether_bricks, 4, 2, 4, 4, 5, 4
    TB    nether_bricks, 0, 6, 0, 4, 6, 4
    TC    nether_bricks, 0, -1, 0, 4, 4
    TEND
pt_fo_cleft:
    TB    nether_bricks, 0, 0, 0, 4, 1, 4
    TB    air, 0, 2, 0, 4, 5, 4
    TB    nether_bricks, 4, 2, 0, 4, 5, 4
    TB    nether_brick_fence_ns, 4, 3, 1, 4, 4, 1
    TB    nether_brick_fence_ns, 4, 3, 3, 4, 4, 3
    TB    nether_bricks, 0, 2, 0, 0, 5, 0
    TB    nether_bricks, 0, 2, 4, 3, 5, 4
    TB    nether_brick_fence_we, 1, 3, 4, 1, 4, 4
    TB    nether_brick_fence_we, 3, 3, 4, 3, 4, 4
    TCALL needed, 3, 2, 3
    TB    nether_bricks, 0, 6, 0, 4, 6, 4
    TC    nether_bricks, 0, -1, 0, 4, 4
    TEND
pt_fo_cright:
    TB    nether_bricks, 0, 0, 0, 4, 1, 4
    TB    air, 0, 2, 0, 4, 5, 4
    TB    nether_bricks, 0, 2, 0, 0, 5, 4
    TB    nether_brick_fence_ns, 0, 3, 1, 0, 4, 1
    TB    nether_brick_fence_ns, 0, 3, 3, 0, 4, 3
    TB    nether_bricks, 4, 2, 0, 4, 5, 0
    TB    nether_bricks, 1, 2, 4, 4, 5, 4
    TB    nether_brick_fence_we, 1, 3, 4, 1, 4, 4
    TB    nether_brick_fence_we, 3, 3, 4, 3, 4, 4
    TCALL needed, 1, 2, 3
    TB    nether_bricks, 0, 6, 0, 4, 6, 4
    TC    nether_bricks, 0, -1, 0, 4, 4
    TEND
pt_fo_cstairs:
    TB    nether_bricks, 0, 0, 0, 4, 7, 0
    TB    air, 1, 8, 0, 3, 12, 0
    TB    nether_brick_stairs_s, 1, 8, 0, 3, 8, 0
    TB    nether_bricks, 0, 13, 0, 4, 13, 0
    TB    nether_bricks, 0, 8, 0, 0, 12, 0
    TB    nether_bricks, 4, 8, 0, 4, 12, 0
    TB    nether_brick_fence_ns, 0, 9, 0, 0, 10, 0
    TB    nether_brick_fence_ns, 4, 9, 0, 4, 10, 0
    TC    nether_bricks, 0, -1, 0, 4, 0
    TB    nether_bricks, 0, 0, 1, 4, 6, 1
    TB    air, 1, 7, 1, 3, 12, 1
    TB    nether_brick_stairs_s, 1, 7, 1, 3, 7, 1
    TB    nether_bricks, 0, 13, 1, 4, 13, 1
    TB    nether_bricks, 0, 7, 1, 0, 12, 1
    TB    nether_bricks, 4, 7, 1, 4, 12, 1
    TC    nether_bricks, 0, -1, 1, 4, 1
    TB    nether_bricks, 0, 0, 2, 4, 5, 2
    TB    air, 1, 6, 2, 3, 11, 2
    TB    nether_brick_stairs_s, 1, 6, 2, 3, 6, 2
    TB    nether_bricks, 0, 12, 2, 4, 12, 2
    TB    nether_bricks, 0, 6, 2, 0, 11, 2
    TB    nether_bricks, 4, 6, 2, 4, 11, 2
    TB    nether_brick_fence_ns, 0, 7, 2, 0, 8, 2
    TB    nether_brick_fence_ns, 4, 7, 2, 4, 8, 2
    TC    nether_bricks, 0, -1, 2, 4, 2
    TB    nether_bricks, 0, 0, 3, 4, 4, 3
    TB    air, 1, 5, 3, 3, 10, 3
    TB    nether_brick_stairs_s, 1, 5, 3, 3, 5, 3
    TB    nether_bricks, 0, 11, 3, 4, 11, 3
    TB    nether_bricks, 0, 5, 3, 0, 10, 3
    TB    nether_bricks, 4, 5, 3, 4, 10, 3
    TC    nether_bricks, 0, -1, 3, 4, 3
    TB    nether_bricks, 0, 0, 4, 4, 3, 4
    TB    air, 1, 4, 4, 3, 9, 4
    TB    nether_brick_stairs_s, 1, 4, 4, 3, 4, 4
    TB    nether_bricks, 0, 10, 4, 4, 10, 4
    TB    nether_bricks, 0, 4, 4, 0, 9, 4
    TB    nether_bricks, 4, 4, 4, 4, 9, 4
    TB    nether_brick_fence_ns, 0, 5, 4, 0, 6, 4
    TB    nether_brick_fence_ns, 4, 5, 4, 4, 6, 4
    TC    nether_bricks, 0, -1, 4, 4, 4
    TB    nether_bricks, 0, 0, 5, 4, 2, 5
    TB    air, 1, 3, 5, 3, 8, 5
    TB    nether_brick_stairs_s, 1, 3, 5, 3, 3, 5
    TB    nether_bricks, 0, 9, 5, 4, 9, 5
    TB    nether_bricks, 0, 3, 5, 0, 8, 5
    TB    nether_bricks, 4, 3, 5, 4, 8, 5
    TC    nether_bricks, 0, -1, 5, 4, 5
    TB    nether_bricks, 0, 0, 6, 4, 1, 6
    TB    air, 1, 2, 6, 3, 7, 6
    TB    nether_brick_stairs_s, 1, 2, 6, 3, 2, 6
    TB    nether_bricks, 0, 8, 6, 4, 8, 6
    TB    nether_bricks, 0, 2, 6, 0, 7, 6
    TB    nether_bricks, 4, 2, 6, 4, 7, 6
    TB    nether_brick_fence_ns, 0, 3, 6, 0, 4, 6
    TB    nether_brick_fence_ns, 4, 3, 6, 4, 4, 6
    TC    nether_bricks, 0, -1, 6, 4, 6
    TB    nether_bricks, 0, 0, 7, 4, 1, 7
    TB    air, 1, 2, 7, 3, 6, 7
    TB    nether_bricks, 0, 7, 7, 4, 7, 7
    TB    nether_bricks, 0, 2, 7, 0, 6, 7
    TB    nether_bricks, 4, 2, 7, 4, 6, 7
    TC    nether_bricks, 0, -1, 7, 4, 7
    TB    nether_bricks, 0, 0, 8, 4, 1, 8
    TB    air, 1, 2, 8, 3, 5, 8
    TB    nether_bricks, 0, 6, 8, 4, 6, 8
    TB    nether_bricks, 0, 2, 8, 0, 5, 8
    TB    nether_bricks, 4, 2, 8, 4, 5, 8
    TB    nether_brick_fence_ns, 0, 3, 8, 0, 4, 8
    TB    nether_brick_fence_ns, 4, 3, 8, 4, 4, 8
    TC    nether_bricks, 0, -1, 8, 4, 8
    TB    nether_bricks, 0, 0, 9, 4, 1, 9
    TB    air, 1, 2, 9, 3, 5, 9
    TB    nether_bricks, 0, 6, 9, 4, 6, 9
    TB    nether_bricks, 0, 2, 9, 0, 5, 9
    TB    nether_bricks, 4, 2, 9, 4, 5, 9
    TC    nether_bricks, 0, -1, 9, 4, 9
    TEND
pt_fo_balcony:
    TB    nether_bricks, 0, 0, 0, 8, 1, 8
    TB    air, 0, 2, 0, 8, 5, 8
    TB    nether_bricks, 0, 6, 0, 8, 6, 5
    TB    nether_bricks, 0, 2, 0, 2, 5, 0
    TB    nether_bricks, 6, 2, 0, 8, 5, 0
    TB    nether_brick_fence_we, 1, 3, 0, 1, 4, 0
    TB    nether_brick_fence_we, 7, 3, 0, 7, 4, 0
    TB    nether_bricks, 0, 2, 4, 8, 2, 8
    TB    air, 1, 1, 4, 2, 2, 4
    TB    air, 6, 1, 4, 7, 2, 4
    TB    nether_brick_fence_we, 1, 3, 8, 7, 3, 8
    TP    nether_brick_fence_se, 0, 3, 8
    TP    nether_brick_fence_sw, 8, 3, 8
    TB    nether_brick_fence_ns, 0, 3, 6, 0, 3, 7
    TB    nether_brick_fence_ns, 8, 3, 6, 8, 3, 7
    TB    nether_bricks, 0, 3, 4, 0, 5, 5
    TB    nether_bricks, 8, 3, 4, 8, 5, 5
    TB    nether_bricks, 1, 3, 5, 2, 5, 5
    TB    nether_bricks, 6, 3, 5, 7, 5, 5
    TB    nether_brick_fence_we, 1, 4, 5, 1, 5, 5
    TB    nether_brick_fence_we, 7, 4, 5, 7, 5, 5
    TC    nether_bricks, 0, -1, 0, 8, 5
    TEND
pt_te_desert:
    TB    sandstone, 0, -4, 0, 20, 0, 20
    TB    sandstone, 1, 1, 1, 19, 1, 19
    TB    air, 2, 1, 2, 18, 1, 18
    TB    sandstone, 2, 2, 2, 18, 2, 18
    TB    air, 3, 2, 3, 17, 2, 17
    TB    sandstone, 3, 3, 3, 17, 3, 17
    TB    air, 4, 3, 4, 16, 3, 16
    TB    sandstone, 4, 4, 4, 16, 4, 16
    TB    air, 5, 4, 5, 15, 4, 15
    TB    sandstone, 5, 5, 5, 15, 5, 15
    TB    air, 6, 5, 6, 14, 5, 14
    TB    sandstone, 6, 6, 6, 14, 6, 14
    TB    air, 7, 6, 7, 13, 6, 13
    TB    sandstone, 7, 7, 7, 13, 7, 13
    TB    air, 8, 7, 8, 12, 7, 12
    TB    sandstone, 8, 8, 8, 12, 8, 12
    TB    air, 9, 8, 9, 11, 8, 11
    TB    sandstone, 9, 9, 9, 11, 9, 11
    TP    air, 10, 9, 10
    TC    sandstone, 0, -5, 0, 20, 20
    TF    sandstone, air, 0, 0, 0, 4, 9, 4
    TB    sandstone, 1, 10, 1, 3, 10, 3
    TP    sandstone_stairs_n, 2, 10, 0
    TP    sandstone_stairs_s, 2, 10, 4
    TP    sandstone_stairs_e, 0, 10, 2
    TP    sandstone_stairs_w, 4, 10, 2
    TF    sandstone, air, 16, 0, 0, 20, 9, 4
    TB    sandstone, 17, 10, 1, 19, 10, 3
    TP    sandstone_stairs_n, 18, 10, 0
    TP    sandstone_stairs_s, 18, 10, 4
    TP    sandstone_stairs_e, 16, 10, 2
    TP    sandstone_stairs_w, 20, 10, 2
    TF    sandstone, air, 8, 0, 0, 12, 4, 4
    TB    air, 9, 1, 0, 11, 3, 4
    TB    cut_sandstone, 9, 1, 1, 9, 3, 1
    TB    cut_sandstone, 10, 3, 1, 11, 3, 1
    TB    cut_sandstone, 11, 1, 1, 11, 2, 1
    TF    sandstone, air, 4, 1, 1, 8, 3, 3
    TB    air, 4, 1, 2, 8, 2, 2
    TF    sandstone, air, 12, 1, 1, 16, 3, 3
    TB    air, 12, 1, 2, 16, 2, 2
    TB    sandstone, 5, 4, 5, 15, 4, 15
    TB    air, 9, 4, 9, 11, 4, 11
    TB    cut_sandstone, 8, 1, 8, 8, 3, 8
    TB    cut_sandstone, 12, 1, 8, 12, 3, 8
    TB    cut_sandstone, 8, 1, 12, 8, 3, 12
    TB    cut_sandstone, 12, 1, 12, 12, 3, 12
    TB    sandstone, 1, 1, 5, 4, 4, 11
    TB    sandstone, 16, 1, 5, 19, 4, 11
    TB    sandstone, 6, 7, 9, 6, 7, 11
    TB    sandstone, 14, 7, 9, 14, 7, 11
    TB    cut_sandstone, 5, 5, 9, 5, 7, 11
    TB    cut_sandstone, 15, 5, 9, 15, 7, 11
    TB    air, 5, 5, 10, 5, 6, 10
    TP    air, 6, 6, 10
    TB    air, 15, 5, 10, 15, 6, 10
    TP    air, 14, 6, 10
    TB    air, 2, 4, 4, 2, 6, 4
    TB    air, 18, 4, 4, 18, 6, 4
    TP    sandstone_stairs_n, 2, 4, 5
    TP    sandstone_stairs_n, 2, 3, 4
    TP    sandstone_stairs_n, 18, 4, 5
    TP    sandstone_stairs_n, 18, 3, 4
    TB    sandstone, 1, 1, 3, 2, 2, 3
    TB    sandstone, 18, 1, 3, 19, 2, 3
    TP    sandstone, 1, 1, 2
    TP    sandstone, 19, 1, 2
    TP    sandstone_slab, 1, 2, 2
    TP    sandstone_slab, 19, 2, 2
    TP    sandstone_stairs_w, 2, 1, 2
    TP    sandstone_stairs_e, 18, 1, 2
    TB    sandstone, 4, 3, 5, 4, 3, 17
    TB    sandstone, 16, 3, 5, 16, 3, 17
    TB    air, 3, 1, 5, 4, 2, 16
    TB    air, 15, 1, 5, 16, 2, 16
    TP    cut_sandstone, 4, 1, 5
    TP    chiseled_sandstone, 4, 2, 5
    TP    cut_sandstone, 16, 1, 5
    TP    chiseled_sandstone, 16, 2, 5
    TP    cut_sandstone, 4, 1, 7
    TP    chiseled_sandstone, 4, 2, 7
    TP    cut_sandstone, 16, 1, 7
    TP    chiseled_sandstone, 16, 2, 7
    TP    cut_sandstone, 4, 1, 9
    TP    chiseled_sandstone, 4, 2, 9
    TP    cut_sandstone, 16, 1, 9
    TP    chiseled_sandstone, 16, 2, 9
    TP    cut_sandstone, 4, 1, 11
    TP    chiseled_sandstone, 4, 2, 11
    TP    cut_sandstone, 16, 1, 11
    TP    chiseled_sandstone, 16, 2, 11
    TP    cut_sandstone, 4, 1, 13
    TP    chiseled_sandstone, 4, 2, 13
    TP    cut_sandstone, 16, 1, 13
    TP    chiseled_sandstone, 16, 2, 13
    TP    cut_sandstone, 4, 1, 15
    TP    chiseled_sandstone, 4, 2, 15
    TP    cut_sandstone, 16, 1, 15
    TP    chiseled_sandstone, 16, 2, 15
    TP    cut_sandstone, 4, 1, 17
    TP    chiseled_sandstone, 4, 2, 17
    TP    cut_sandstone, 16, 1, 17
    TP    chiseled_sandstone, 16, 2, 17
    TB    orange_terracotta, 10, 0, 7, 10, 0, 8
    TP    orange_terracotta, 9, 0, 9
    TP    orange_terracotta, 11, 0, 9
    TP    orange_terracotta, 8, 0, 10
    TP    orange_terracotta, 12, 0, 10
    TP    orange_terracotta, 7, 0, 10
    TP    orange_terracotta, 13, 0, 10
    TP    orange_terracotta, 9, 0, 11
    TP    orange_terracotta, 11, 0, 11
    TB    orange_terracotta, 10, 0, 12, 10, 0, 13
    TP    blue_terracotta, 10, 0, 10
    TP    cut_sandstone, 0, 2, 1
    TP    orange_terracotta, 0, 2, 2
    TP    cut_sandstone, 0, 2, 3
    TP    cut_sandstone, 0, 3, 1
    TP    orange_terracotta, 0, 3, 2
    TP    cut_sandstone, 0, 3, 3
    TP    orange_terracotta, 0, 4, 1
    TP    chiseled_sandstone, 0, 4, 2
    TP    orange_terracotta, 0, 4, 3
    TP    cut_sandstone, 0, 5, 1
    TP    orange_terracotta, 0, 5, 2
    TP    cut_sandstone, 0, 5, 3
    TP    orange_terracotta, 0, 6, 1
    TP    chiseled_sandstone, 0, 6, 2
    TP    orange_terracotta, 0, 6, 3
    TB    orange_terracotta, 0, 7, 1, 0, 7, 3
    TB    cut_sandstone, 0, 8, 1, 0, 8, 3
    TP    cut_sandstone, 20, 2, 1
    TP    orange_terracotta, 20, 2, 2
    TP    cut_sandstone, 20, 2, 3
    TP    cut_sandstone, 20, 3, 1
    TP    orange_terracotta, 20, 3, 2
    TP    cut_sandstone, 20, 3, 3
    TP    orange_terracotta, 20, 4, 1
    TP    chiseled_sandstone, 20, 4, 2
    TP    orange_terracotta, 20, 4, 3
    TP    cut_sandstone, 20, 5, 1
    TP    orange_terracotta, 20, 5, 2
    TP    cut_sandstone, 20, 5, 3
    TP    orange_terracotta, 20, 6, 1
    TP    chiseled_sandstone, 20, 6, 2
    TP    orange_terracotta, 20, 6, 3
    TB    orange_terracotta, 20, 7, 1, 20, 7, 3
    TB    cut_sandstone, 20, 8, 1, 20, 8, 3
    TP    cut_sandstone, 1, 2, 0
    TP    orange_terracotta, 2, 2, 0
    TP    cut_sandstone, 3, 2, 0
    TP    cut_sandstone, 1, 3, 0
    TP    orange_terracotta, 2, 3, 0
    TP    cut_sandstone, 3, 3, 0
    TP    orange_terracotta, 1, 4, 0
    TP    chiseled_sandstone, 2, 4, 0
    TP    orange_terracotta, 3, 4, 0
    TP    cut_sandstone, 1, 5, 0
    TP    orange_terracotta, 2, 5, 0
    TP    cut_sandstone, 3, 5, 0
    TP    orange_terracotta, 1, 6, 0
    TP    chiseled_sandstone, 2, 6, 0
    TP    orange_terracotta, 3, 6, 0
    TB    orange_terracotta, 1, 7, 0, 3, 7, 0
    TB    cut_sandstone, 1, 8, 0, 3, 8, 0
    TP    cut_sandstone, 17, 2, 0
    TP    orange_terracotta, 18, 2, 0
    TP    cut_sandstone, 19, 2, 0
    TP    cut_sandstone, 17, 3, 0
    TP    orange_terracotta, 18, 3, 0
    TP    cut_sandstone, 19, 3, 0
    TP    orange_terracotta, 17, 4, 0
    TP    chiseled_sandstone, 18, 4, 0
    TP    orange_terracotta, 19, 4, 0
    TP    cut_sandstone, 17, 5, 0
    TP    orange_terracotta, 18, 5, 0
    TP    cut_sandstone, 19, 5, 0
    TP    orange_terracotta, 17, 6, 0
    TP    chiseled_sandstone, 18, 6, 0
    TP    orange_terracotta, 19, 6, 0
    TB    orange_terracotta, 17, 7, 0, 19, 7, 0
    TB    cut_sandstone, 17, 8, 0, 19, 8, 0
    TB    cut_sandstone, 8, 4, 0, 12, 6, 0
    TP    air, 8, 6, 0
    TP    air, 12, 6, 0
    TP    orange_terracotta, 9, 5, 0
    TP    chiseled_sandstone, 10, 5, 0
    TP    orange_terracotta, 11, 5, 0
    TB    cut_sandstone, 8, -14, 8, 12, -11, 12
    TB    chiseled_sandstone, 8, -10, 8, 12, -10, 12
    TB    cut_sandstone, 8, -9, 8, 12, -9, 12
    TB    sandstone, 8, -8, 8, 12, -1, 12
    TB    air, 9, -11, 9, 11, -1, 11
    TP    stone_pressure_plate, 10, -11, 10
    TF    tnt, air, 9, -13, 9, 11, -13, 11
    TB    air, 8, -11, 10, 8, -10, 10
    TP    chiseled_sandstone, 7, -10, 10
    TP    cut_sandstone, 7, -11, 10
    TB    air, 12, -11, 10, 12, -10, 10
    TP    chiseled_sandstone, 13, -10, 10
    TP    cut_sandstone, 13, -11, 10
    TB    air, 10, -11, 8, 10, -10, 8
    TP    chiseled_sandstone, 10, -10, 7
    TP    cut_sandstone, 10, -11, 7
    TB    air, 10, -11, 12, 10, -10, 12
    TP    chiseled_sandstone, 10, -10, 13
    TP    cut_sandstone, 10, -11, 13
    TCALL dchests
    TP    sandstone_stairs_w, 13, -1, 17
    TP    sandstone_stairs_w, 14, -2, 17
    TP    sandstone_stairs_w, 15, -3, 17
    TB    sand, 12, 0, 17, 16, 0, 17
    TP    sand, 14, -1, 17
    TCALL dvariant
    TP    sand, 15, -2, 17
    TP    sandstone, 16, -2, 17
    TP    sand, 16, -3, 17
    TS    cut_sandstone, 13, -3, 10, 13, -3, 15
    TS    cut_sandstone, 19, -3, 10, 19, -3, 15
    TS    cut_sandstone, 13, -3, 10, 19, -3, 11
    TS    cut_sandstone, 13, -3, 16, 19, -3, 16
    TS    chiseled_sandstone, 13, -2, 10, 13, -2, 15
    TS    chiseled_sandstone, 19, -2, 10, 19, -2, 15
    TS    chiseled_sandstone, 13, -2, 10, 19, -2, 11
    TS    chiseled_sandstone, 13, -2, 16, 19, -2, 16
    TS    cut_sandstone, 13, -1, 10, 13, -1, 15
    TS    cut_sandstone, 19, -1, 10, 19, -1, 15
    TS    cut_sandstone, 13, -1, 10, 19, -1, 11
    TS    cut_sandstone, 13, -1, 16, 19, -1, 16
    TCALL dfloor
    TP    blue_terracotta, 16, -4, 13
    TP    orange_terracotta, 17, -4, 12
    TP    orange_terracotta, 17, -4, 14
    TP    orange_terracotta, 15, -4, 12
    TP    orange_terracotta, 15, -4, 14
    TP    orange_terracotta, 18, -4, 13
    TP    orange_terracotta, 14, -4, 13
    TP    orange_terracotta, 16, -4, 15
    TP    orange_terracotta, 16, -4, 11
    TP    orange_terracotta, 19, -4, 13
    TP    cut_sandstone, 20, -3, 13
    TP    chiseled_sandstone, 20, -2, 13
    TP    orange_terracotta, 13, -4, 13
    TP    cut_sandstone, 12, -3, 13
    TP    chiseled_sandstone, 12, -2, 13
    TP    orange_terracotta, 16, -4, 16
    TP    orange_terracotta, 16, -4, 10
    TP    cut_sandstone, 16, -3, 9
    TP    chiseled_sandstone, 16, -2, 9
    TEND
pt_te_jungle:
    TA    0, -4, 0, 11, 0, 14
    TA    2, 1, 2, 9, 2, 2
    TA    2, 1, 12, 9, 2, 12
    TA    2, 1, 3, 2, 2, 11
    TA    9, 1, 3, 9, 2, 11
    TA    1, 3, 1, 10, 6, 1
    TA    1, 3, 13, 10, 6, 13
    TA    1, 3, 2, 1, 6, 12
    TA    10, 3, 2, 10, 6, 12
    TA    2, 3, 2, 9, 3, 12
    TA    2, 6, 2, 9, 6, 12
    TA    3, 7, 3, 8, 7, 11
    TA    4, 8, 4, 7, 8, 10
    TB    air, 3, 1, 3, 8, 2, 11
    TB    air, 4, 3, 6, 7, 3, 9
    TB    air, 2, 4, 2, 9, 5, 12
    TB    air, 4, 6, 5, 7, 6, 9
    TB    air, 5, 7, 6, 6, 7, 8
    TB    air, 5, 1, 2, 6, 2, 2
    TB    air, 5, 2, 12, 6, 2, 12
    TB    air, 5, 5, 1, 6, 5, 1
    TB    air, 5, 5, 13, 6, 5, 13
    TP    air, 1, 5, 5
    TP    air, 10, 5, 5
    TP    air, 1, 5, 9
    TP    air, 10, 5, 9
    TA    2, 4, 0, 2, 5, 0
    TA    4, 4, 0, 4, 5, 0
    TA    7, 4, 0, 7, 5, 0
    TA    9, 4, 0, 9, 5, 0
    TA    2, 4, 14, 2, 5, 14
    TA    4, 4, 14, 4, 5, 14
    TA    7, 4, 14, 7, 5, 14
    TA    9, 4, 14, 9, 5, 14
    TA    5, 6, 0, 6, 6, 0
    TA    0, 4, 2, 0, 5, 2
    TA    0, 4, 4, 0, 5, 4
    TA    0, 4, 6, 0, 5, 6
    TA    0, 4, 8, 0, 5, 8
    TA    0, 4, 10, 0, 5, 10
    TA    0, 4, 12, 0, 5, 12
    TA    0, 6, 5, 0, 6, 5
    TA    0, 6, 9, 0, 6, 9
    TA    11, 4, 2, 11, 5, 2
    TA    11, 4, 4, 11, 5, 4
    TA    11, 4, 6, 11, 5, 6
    TA    11, 4, 8, 11, 5, 8
    TA    11, 4, 10, 11, 5, 10
    TA    11, 4, 12, 11, 5, 12
    TA    11, 6, 5, 11, 6, 5
    TA    11, 6, 9, 11, 6, 9
    TA    2, 7, 2, 2, 9, 2
    TA    9, 7, 2, 9, 9, 2
    TA    2, 7, 12, 2, 9, 12
    TA    9, 7, 12, 9, 9, 12
    TA    4, 9, 4, 4, 9, 4
    TA    7, 9, 4, 7, 9, 4
    TA    4, 9, 10, 4, 9, 10
    TA    7, 9, 10, 7, 9, 10
    TA    5, 9, 7, 6, 9, 7
    TB    cobblestone_stairs_n, 5, 9, 6, 6, 9, 6
    TB    cobblestone_stairs_s, 5, 9, 8, 6, 9, 8
    TB    cobblestone_stairs_n, 4, 0, 0, 7, 0, 0
    TP    cobblestone_stairs_n, 4, 1, 8
    TP    cobblestone_stairs_n, 4, 2, 9
    TP    cobblestone_stairs_n, 4, 3, 10
    TP    cobblestone_stairs_n, 7, 1, 8
    TP    cobblestone_stairs_n, 7, 2, 9
    TP    cobblestone_stairs_n, 7, 3, 10
    TA    4, 1, 9, 4, 1, 9
    TA    7, 1, 9, 7, 1, 9
    TA    4, 1, 10, 7, 2, 10
    TA    5, 4, 5, 6, 4, 5
    TP    cobblestone_stairs_e, 4, 4, 5
    TP    cobblestone_stairs_w, 7, 4, 5
    TB    cobblestone_stairs_s, 5, 0, 6, 6, 0, 6
    TB    air, 5, 0, 7, 6, 0, 9
    TB    cobblestone_stairs_s, 5, -1, 7, 6, -1, 7
    TB    air, 5, -1, 8, 6, -1, 10
    TB    cobblestone_stairs_s, 5, -2, 8, 6, -2, 8
    TB    air, 5, -2, 9, 6, -2, 11
    TB    cobblestone_stairs_s, 5, -3, 9, 6, -3, 9
    TB    air, 5, -3, 10, 6, -3, 12
    TB    air, 1, -3, 12, 10, -1, 13
    TB    air, 1, -3, 1, 3, -1, 13
    TB    air, 1, -3, 1, 9, -1, 5
    TA    1, -3, 1, 1, -2, 1
    TA    1, -3, 3, 1, -2, 3
    TA    1, -3, 5, 1, -2, 5
    TA    1, -3, 7, 1, -2, 7
    TA    1, -3, 9, 1, -2, 9
    TA    1, -3, 11, 1, -2, 11
    TA    1, -3, 13, 1, -2, 13
    TA    1, -1, 2, 3, -1, 2
    TA    1, -1, 4, 3, -1, 4
    TA    1, -1, 6, 3, -1, 6
    TA    1, -1, 8, 3, -1, 8
    TA    1, -1, 10, 3, -1, 10
    TA    1, -1, 12, 3, -1, 12
    TA    2, -2, 1, 5, -2, 1
    TA    7, -2, 1, 9, -2, 1
    TA    6, -3, 1, 6, -3, 1
    TA    6, -1, 1, 6, -1, 1
    TP    tripwire_hook_e_attached, 1, -3, 8
    TP    tripwire_hook_w_attached, 4, -3, 8
    TB    tripwire_attached_we, 2, -3, 8, 3, -3, 8
    TB    redstone_wire_ns, 5, -3, 2, 5, -3, 7
    TP    redstone_wire_nw, 5, -3, 1
    TP    redstone_wire_we, 4, -3, 1
    TP    mossy_cobblestone, 3, -3, 1
    TCALL trap, 3, -2, 1, 2, 2
    TP    vines, 3, -2, 2
    TP    tripwire_hook_n_attached, 7, -3, 1
    TP    tripwire_hook_s_attached, 7, -3, 5
    TB    tripwire_attached_ns, 7, -3, 2, 7, -3, 4
    TP    redstone_wire_we, 8, -3, 6
    TP    redstone_wire_sw, 9, -3, 6
    TP    redstone_wire_n_up, 9, -3, 5
    TP    mossy_cobblestone, 9, -3, 4
    TP    redstone_wire_ns, 9, -2, 4
    TCALL trap, 9, -2, 3, 4, 3
    TB    vinee, 8, -2, 3, 8, -1, 3
    TCALL tchest, 8, -3, 3, 0
    TP    mossy_cobblestone, 9, -3, 2
    TP    mossy_cobblestone, 8, -3, 1
    TP    mossy_cobblestone, 4, -3, 5
    TB    mossy_cobblestone, 5, -2, 5, 5, -1, 5
    TP    mossy_cobblestone, 6, -3, 5
    TB    mossy_cobblestone, 7, -2, 5, 7, -1, 5
    TP    mossy_cobblestone, 8, -3, 5
    TA    9, -1, 1, 9, -1, 5
    TB    air, 8, -3, 8, 10, -1, 10
    TB    chiseled_stone_bricks, 8, -2, 11, 10, -2, 11
    TB    lever_n_wall, 8, -2, 12, 10, -2, 12
    TA    8, -3, 8, 8, -3, 10
    TA    10, -3, 8, 10, -3, 10
    TP    mossy_cobblestone, 10, -2, 9
    TB    redstone_wire_ns, 8, -2, 9, 8, -2, 10
    TP    redstone_wire_nswe, 10, -1, 9
    TP    sticky_piston_u, 9, -2, 8
    TB    sticky_piston_w, 10, -2, 8, 10, -1, 8
    TP    repeater_n, 10, -2, 10
    TCALL tchest, 9, -3, 10, 1
    TEND
pt_mo_building:
    THIT  0, 0, 23, 20, 51
    TB    prismarine, 0, 0, 0, 24, 0, 20
    TW    0, 1, 0, 24, 10, 20
    TB    prismarine_bricks, 0, 1, 0, 0, 1, 20
    TB    prismarine_bricks, 7, 5, 7, 7, 5, 20
    TB    prismarine_bricks, 17, 5, 7, 17, 5, 20
    TB    prismarine_bricks, 24, 1, 0, 24, 1, 20
    TB    prismarine_bricks, 1, 1, 0, 23, 1, 0
    TB    prismarine_bricks, 8, 5, 7, 16, 5, 7
    TB    prismarine_bricks, 1, 2, 1, 1, 2, 20
    TB    prismarine_bricks, 8, 6, 8, 8, 6, 20
    TB    prismarine_bricks, 16, 6, 8, 16, 6, 20
    TB    prismarine_bricks, 23, 2, 1, 23, 2, 20
    TB    prismarine_bricks, 2, 2, 1, 22, 2, 1
    TB    prismarine_bricks, 9, 6, 8, 15, 6, 8
    TB    prismarine_bricks, 2, 3, 2, 2, 3, 20
    TB    prismarine_bricks, 9, 7, 9, 9, 7, 20
    TB    prismarine_bricks, 15, 7, 9, 15, 7, 20
    TB    prismarine_bricks, 22, 3, 2, 22, 3, 20
    TB    prismarine_bricks, 3, 3, 2, 21, 3, 2
    TB    prismarine_bricks, 10, 7, 9, 14, 7, 9
    TB    prismarine_bricks, 3, 4, 3, 3, 4, 20
    TB    prismarine_bricks, 10, 8, 10, 10, 8, 20
    TB    prismarine_bricks, 14, 8, 10, 14, 8, 20
    TB    prismarine_bricks, 21, 4, 3, 21, 4, 20
    TB    prismarine_bricks, 4, 4, 3, 20, 4, 3
    TB    prismarine_bricks, 11, 8, 10, 13, 8, 10
    TB    prismarine, 4, 4, 4, 6, 4, 20
    TB    prismarine, 7, 4, 4, 17, 4, 6
    TB    prismarine, 18, 4, 4, 20, 4, 20
    TB    prismarine, 11, 8, 11, 13, 8, 20
    TP    prismarine_bricks, 12, 9, 12
    TP    prismarine_bricks, 12, 9, 15
    TP    prismarine_bricks, 12, 9, 18
    TP    prismarine_bricks, 5, 5, 20
    TP    prismarine_bricks, 5, 5, 17
    TP    prismarine_bricks, 5, 5, 14
    TP    prismarine_bricks, 5, 5, 11
    TP    prismarine_bricks, 5, 5, 8
    TP    prismarine_bricks, 5, 5, 5
    TP    prismarine_bricks, 19, 5, 19
    TP    prismarine_bricks, 19, 5, 16
    TP    prismarine_bricks, 19, 5, 13
    TP    prismarine_bricks, 19, 5, 10
    TP    prismarine_bricks, 19, 5, 7
    TP    prismarine_bricks, 17, 5, 5
    TP    prismarine_bricks, 14, 5, 5
    TP    prismarine_bricks, 11, 5, 5
    TP    prismarine_bricks, 8, 5, 5
    TP    prismarine_bricks, 19, 5, 5
    TB    prismarine, 11, 1, 12, 13, 7, 12
    TB    prismarine, 12, 1, 11, 12, 7, 13
    THIT  33, 0, 56, 20, 51
    TB    prismarine, 33, 0, 0, 57, 0, 20
    TW    33, 1, 0, 57, 10, 20
    TB    prismarine_bricks, 33, 1, 0, 33, 1, 20
    TB    prismarine_bricks, 40, 5, 7, 40, 5, 20
    TB    prismarine_bricks, 50, 5, 7, 50, 5, 20
    TB    prismarine_bricks, 57, 1, 0, 57, 1, 20
    TB    prismarine_bricks, 34, 1, 0, 56, 1, 0
    TB    prismarine_bricks, 41, 5, 7, 49, 5, 7
    TB    prismarine_bricks, 34, 2, 1, 34, 2, 20
    TB    prismarine_bricks, 41, 6, 8, 41, 6, 20
    TB    prismarine_bricks, 49, 6, 8, 49, 6, 20
    TB    prismarine_bricks, 56, 2, 1, 56, 2, 20
    TB    prismarine_bricks, 35, 2, 1, 55, 2, 1
    TB    prismarine_bricks, 42, 6, 8, 48, 6, 8
    TB    prismarine_bricks, 35, 3, 2, 35, 3, 20
    TB    prismarine_bricks, 42, 7, 9, 42, 7, 20
    TB    prismarine_bricks, 48, 7, 9, 48, 7, 20
    TB    prismarine_bricks, 55, 3, 2, 55, 3, 20
    TB    prismarine_bricks, 36, 3, 2, 54, 3, 2
    TB    prismarine_bricks, 43, 7, 9, 47, 7, 9
    TB    prismarine_bricks, 36, 4, 3, 36, 4, 20
    TB    prismarine_bricks, 43, 8, 10, 43, 8, 20
    TB    prismarine_bricks, 47, 8, 10, 47, 8, 20
    TB    prismarine_bricks, 54, 4, 3, 54, 4, 20
    TB    prismarine_bricks, 37, 4, 3, 53, 4, 3
    TB    prismarine_bricks, 44, 8, 10, 46, 8, 10
    TB    prismarine, 37, 4, 4, 39, 4, 20
    TB    prismarine, 40, 4, 4, 50, 4, 6
    TB    prismarine, 51, 4, 4, 53, 4, 20
    TB    prismarine, 44, 8, 11, 46, 8, 20
    TP    prismarine_bricks, 45, 9, 12
    TP    prismarine_bricks, 45, 9, 15
    TP    prismarine_bricks, 45, 9, 18
    TP    prismarine_bricks, 52, 5, 20
    TP    prismarine_bricks, 52, 5, 17
    TP    prismarine_bricks, 52, 5, 14
    TP    prismarine_bricks, 52, 5, 11
    TP    prismarine_bricks, 52, 5, 8
    TP    prismarine_bricks, 52, 5, 5
    TP    prismarine_bricks, 38, 5, 19
    TP    prismarine_bricks, 38, 5, 16
    TP    prismarine_bricks, 38, 5, 13
    TP    prismarine_bricks, 38, 5, 10
    TP    prismarine_bricks, 38, 5, 7
    TP    prismarine_bricks, 40, 5, 5
    TP    prismarine_bricks, 43, 5, 5
    TP    prismarine_bricks, 46, 5, 5
    TP    prismarine_bricks, 49, 5, 5
    TP    prismarine_bricks, 38, 5, 5
    TB    prismarine, 44, 1, 12, 46, 7, 12
    TB    prismarine, 45, 1, 11, 45, 7, 13
    THIT  22, 5, 35, 17, 45
    TW    25, 0, 0, 32, 8, 20
    TB    prismarine_bricks, 24, 2, 5, 24, 4, 5
    TB    prismarine_bricks, 22, 4, 5, 23, 4, 5
    TP    prismarine_bricks, 25, 5, 5
    TP    prismarine_bricks, 26, 6, 5
    TP    sea_lantern, 26, 5, 5
    TB    prismarine_bricks, 33, 2, 5, 33, 4, 5
    TB    prismarine_bricks, 34, 4, 5, 35, 4, 5
    TP    prismarine_bricks, 32, 5, 5
    TP    prismarine_bricks, 31, 6, 5
    TP    sea_lantern, 31, 5, 5
    TB    prismarine, 27, 6, 5, 30, 6, 5
    TB    prismarine_bricks, 24, 2, 9, 24, 4, 9
    TB    prismarine_bricks, 22, 4, 9, 23, 4, 9
    TP    prismarine_bricks, 25, 5, 9
    TP    prismarine_bricks, 26, 6, 9
    TP    sea_lantern, 26, 5, 9
    TB    prismarine_bricks, 33, 2, 9, 33, 4, 9
    TB    prismarine_bricks, 34, 4, 9, 35, 4, 9
    TP    prismarine_bricks, 32, 5, 9
    TP    prismarine_bricks, 31, 6, 9
    TP    sea_lantern, 31, 5, 9
    TB    prismarine, 27, 6, 9, 30, 6, 9
    TB    prismarine_bricks, 24, 2, 13, 24, 4, 13
    TB    prismarine_bricks, 22, 4, 13, 23, 4, 13
    TP    prismarine_bricks, 25, 5, 13
    TP    prismarine_bricks, 26, 6, 13
    TP    sea_lantern, 26, 5, 13
    TB    prismarine_bricks, 33, 2, 13, 33, 4, 13
    TB    prismarine_bricks, 34, 4, 13, 35, 4, 13
    TP    prismarine_bricks, 32, 5, 13
    TP    prismarine_bricks, 31, 6, 13
    TP    sea_lantern, 31, 5, 13
    TB    prismarine, 27, 6, 13, 30, 6, 13
    TB    prismarine_bricks, 24, 2, 17, 24, 4, 17
    TB    prismarine_bricks, 22, 4, 17, 23, 4, 17
    TP    prismarine_bricks, 25, 5, 17
    TP    prismarine_bricks, 26, 6, 17
    TP    sea_lantern, 26, 5, 17
    TB    prismarine_bricks, 33, 2, 17, 33, 4, 17
    TB    prismarine_bricks, 34, 4, 17, 35, 4, 17
    TP    prismarine_bricks, 32, 5, 17
    TP    prismarine_bricks, 31, 6, 17
    TP    sea_lantern, 31, 5, 17
    TB    prismarine, 27, 6, 17, 30, 6, 17
    THIT  15, 20, 42, 21, 60
    TB    prismarine, 15, 0, 21, 42, 0, 21
    TW    26, 1, 21, 31, 3, 21
    TB    prismarine, 21, 12, 21, 36, 12, 21
    TB    prismarine, 17, 11, 21, 40, 11, 21
    TB    prismarine, 16, 10, 21, 41, 10, 21
    TB    prismarine, 15, 7, 21, 42, 9, 21
    TB    prismarine, 16, 6, 21, 41, 6, 21
    TB    prismarine, 17, 5, 21, 40, 5, 21
    TB    prismarine, 21, 4, 21, 36, 4, 21
    TB    prismarine, 22, 3, 21, 26, 3, 21
    TB    prismarine, 31, 3, 21, 35, 3, 21
    TB    prismarine, 23, 2, 21, 25, 2, 21
    TB    prismarine, 32, 2, 21, 34, 2, 21
    TB    prismarine_bricks, 28, 4, 20, 29, 4, 21
    TP    prismarine_bricks, 27, 3, 21
    TP    prismarine_bricks, 30, 3, 21
    TP    prismarine_bricks, 26, 2, 21
    TP    prismarine_bricks, 31, 2, 21
    TP    prismarine_bricks, 25, 1, 21
    TP    prismarine_bricks, 32, 1, 21
    TB    dark_prismarine, 28, 6, 21, 29, 6, 21
    TP    dark_prismarine, 27, 7, 21
    TP    dark_prismarine, 30, 7, 21
    TP    dark_prismarine, 26, 8, 21
    TP    dark_prismarine, 31, 8, 21
    TP    dark_prismarine, 25, 9, 21
    TP    dark_prismarine, 32, 9, 21
    TP    dark_prismarine, 24, 10, 21
    TP    dark_prismarine, 33, 10, 21
    TP    dark_prismarine, 23, 11, 21
    TP    dark_prismarine, 34, 11, 21
    TP    dark_prismarine, 22, 12, 21
    TP    dark_prismarine, 35, 12, 21
    TB    dark_prismarine, 28, 9, 21, 29, 9, 21
    TP    dark_prismarine, 27, 10, 21
    TP    dark_prismarine, 30, 10, 21
    TP    dark_prismarine, 26, 11, 21
    TP    dark_prismarine, 31, 11, 21
    TP    dark_prismarine, 25, 12, 21
    TP    dark_prismarine, 32, 12, 21
    TB    dark_prismarine, 28, 12, 21, 29, 12, 21
    TB    dark_prismarine, 22, 8, 21, 22, 9, 21
    TB    dark_prismarine, 35, 8, 21, 35, 9, 21
    TB    dark_prismarine, 20, 8, 21, 20, 9, 21
    TB    dark_prismarine, 37, 8, 21, 37, 9, 21
    TB    dark_prismarine, 18, 8, 21, 18, 9, 21
    TB    dark_prismarine, 39, 8, 21, 39, 9, 21
    TW    15, 13, 21, 42, 15, 21
    TW    15, 1, 21, 15, 6, 21
    TW    16, 1, 21, 16, 5, 21
    TW    17, 1, 21, 20, 4, 21
    TW    21, 1, 21, 21, 3, 21
    TW    22, 1, 21, 22, 2, 21
    TW    23, 1, 21, 24, 1, 21
    TW    42, 1, 21, 42, 6, 21
    TW    41, 1, 21, 41, 5, 21
    TW    37, 1, 21, 40, 4, 21
    TW    36, 1, 21, 36, 3, 21
    TW    33, 1, 21, 34, 1, 21
    TW    35, 1, 21, 35, 2, 21
    THIT  21, 21, 36, 36, 39
    TB    prismarine, 21, 0, 22, 36, 0, 36
    TW    21, 1, 22, 36, 23, 36
    TB    prismarine_bricks, 21, 13, 21, 36, 13, 21
    TB    prismarine_bricks, 21, 13, 36, 36, 13, 36
    TB    prismarine_bricks, 21, 13, 22, 21, 13, 35
    TB    prismarine_bricks, 36, 13, 22, 36, 13, 35
    TB    prismarine_bricks, 22, 14, 22, 35, 14, 22
    TB    prismarine_bricks, 22, 14, 35, 35, 14, 35
    TB    prismarine_bricks, 22, 14, 23, 22, 14, 34
    TB    prismarine_bricks, 35, 14, 23, 35, 14, 34
    TB    prismarine_bricks, 23, 15, 23, 34, 15, 23
    TB    prismarine_bricks, 23, 15, 34, 34, 15, 34
    TB    prismarine_bricks, 23, 15, 24, 23, 15, 33
    TB    prismarine_bricks, 34, 15, 24, 34, 15, 33
    TB    prismarine_bricks, 24, 16, 24, 33, 16, 24
    TB    prismarine_bricks, 24, 16, 33, 33, 16, 33
    TB    prismarine_bricks, 24, 16, 25, 24, 16, 32
    TB    prismarine_bricks, 33, 16, 25, 33, 16, 32
    TB    prismarine, 25, 16, 25, 32, 16, 32
    TB    prismarine_bricks, 25, 17, 25, 25, 19, 25
    TB    prismarine_bricks, 32, 17, 25, 32, 19, 25
    TB    prismarine_bricks, 25, 17, 32, 25, 19, 32
    TB    prismarine_bricks, 32, 17, 32, 32, 19, 32
    TP    prismarine_bricks, 26, 20, 26
    TP    prismarine_bricks, 27, 21, 27
    TP    sea_lantern, 27, 20, 27
    TP    prismarine_bricks, 26, 20, 31
    TP    prismarine_bricks, 27, 21, 30
    TP    sea_lantern, 27, 20, 30
    TP    prismarine_bricks, 31, 20, 31
    TP    prismarine_bricks, 30, 21, 30
    TP    sea_lantern, 30, 20, 30
    TP    prismarine_bricks, 31, 20, 26
    TP    prismarine_bricks, 30, 21, 27
    TP    sea_lantern, 30, 20, 27
    TB    prismarine, 28, 21, 27, 29, 21, 27
    TB    prismarine, 27, 21, 28, 27, 21, 29
    TB    prismarine, 28, 21, 30, 29, 21, 30
    TB    prismarine, 30, 21, 28, 30, 21, 29
    THIT  0, 21, 6, 58, 24
    TB    prismarine, 0, 0, 21, 6, 0, 57
    TW    0, 1, 21, 6, 7, 57
    TB    prismarine, 4, 4, 21, 6, 4, 53
    TB    prismarine_bricks, 0, 1, 21, 0, 1, 57
    TB    prismarine_bricks, 1, 2, 21, 1, 2, 56
    TB    prismarine_bricks, 2, 3, 21, 2, 3, 55
    TB    prismarine_bricks, 3, 4, 21, 3, 4, 54
    TP    prismarine_bricks, 5, 5, 23
    TP    prismarine_bricks, 5, 5, 26
    TP    prismarine_bricks, 5, 5, 29
    TP    prismarine_bricks, 5, 5, 32
    TP    prismarine_bricks, 5, 5, 35
    TP    prismarine_bricks, 5, 5, 38
    TP    prismarine_bricks, 5, 5, 41
    TP    prismarine_bricks, 5, 5, 44
    TP    prismarine_bricks, 5, 5, 47
    TP    prismarine_bricks, 5, 5, 50
    TP    prismarine_bricks, 5, 5, 52
    TB    prismarine_bricks, 0, 1, 21, 0, 1, 57
    TB    prismarine_bricks, 1, 2, 21, 1, 2, 56
    TB    prismarine_bricks, 2, 3, 21, 2, 3, 55
    TB    prismarine_bricks, 3, 4, 21, 3, 4, 54
    TB    prismarine, 4, 1, 52, 6, 3, 52
    TB    prismarine, 5, 1, 51, 5, 3, 53
    THIT  51, 21, 58, 58, 20
    TB    prismarine, 51, 0, 21, 57, 0, 57
    TW    51, 1, 21, 57, 7, 57
    TB    prismarine, 51, 4, 21, 53, 4, 53
    TB    prismarine_bricks, 57, 1, 21, 57, 1, 57
    TB    prismarine_bricks, 56, 2, 21, 56, 2, 56
    TB    prismarine_bricks, 55, 3, 21, 55, 3, 55
    TB    prismarine_bricks, 54, 4, 21, 54, 4, 54
    TP    prismarine_bricks, 52, 5, 23
    TP    prismarine_bricks, 52, 5, 26
    TP    prismarine_bricks, 52, 5, 29
    TP    prismarine_bricks, 52, 5, 32
    TP    prismarine_bricks, 52, 5, 35
    TP    prismarine_bricks, 52, 5, 38
    TP    prismarine_bricks, 52, 5, 41
    TP    prismarine_bricks, 52, 5, 44
    TP    prismarine_bricks, 52, 5, 47
    TP    prismarine_bricks, 52, 5, 50
    TP    prismarine_bricks, 52, 5, 52
    TB    prismarine, 51, 1, 52, 53, 3, 52
    TB    prismarine, 52, 1, 51, 52, 3, 53
    THIT  0, 51, 57, 57, 6
    TB    prismarine, 7, 0, 51, 50, 0, 57
    TW    7, 1, 51, 50, 10, 57
    TB    prismarine_bricks, 1, 1, 57, 56, 1, 57
    TB    prismarine_bricks, 2, 2, 56, 55, 2, 56
    TB    prismarine_bricks, 3, 3, 55, 54, 3, 55
    TB    prismarine_bricks, 4, 4, 54, 53, 4, 54
    THIT  7, 21, 13, 50, 16
    TB    prismarine, 7, 0, 21, 13, 0, 50
    TW    7, 1, 21, 13, 10, 50
    TB    prismarine, 11, 8, 21, 13, 8, 53
    TB    prismarine_bricks, 7, 5, 21, 7, 5, 54
    TB    prismarine_bricks, 8, 6, 21, 8, 6, 54
    TB    prismarine_bricks, 9, 7, 21, 9, 7, 54
    TB    prismarine_bricks, 10, 8, 21, 10, 8, 54
    TP    prismarine_bricks, 12, 9, 21
    TP    prismarine_bricks, 12, 9, 24
    TP    prismarine_bricks, 12, 9, 27
    TP    prismarine_bricks, 12, 9, 30
    TP    prismarine_bricks, 12, 9, 33
    TP    prismarine_bricks, 12, 9, 36
    TP    prismarine_bricks, 12, 9, 39
    TP    prismarine_bricks, 12, 9, 42
    TP    prismarine_bricks, 12, 9, 45
    THIT  44, 21, 50, 54, 16
    TB    prismarine, 44, 0, 21, 50, 0, 50
    TW    44, 1, 21, 50, 10, 50
    TB    prismarine, 44, 8, 21, 46, 8, 53
    TB    prismarine_bricks, 50, 5, 21, 50, 5, 54
    TB    prismarine_bricks, 49, 6, 21, 49, 6, 54
    TB    prismarine_bricks, 48, 7, 21, 48, 7, 54
    TB    prismarine_bricks, 47, 8, 21, 47, 8, 54
    TP    prismarine_bricks, 45, 9, 21
    TP    prismarine_bricks, 45, 9, 24
    TP    prismarine_bricks, 45, 9, 27
    TP    prismarine_bricks, 45, 9, 30
    TP    prismarine_bricks, 45, 9, 33
    TP    prismarine_bricks, 45, 9, 36
    TP    prismarine_bricks, 45, 9, 39
    TP    prismarine_bricks, 45, 9, 42
    TP    prismarine_bricks, 45, 9, 45
    THIT  8, 44, 49, 54, 73
    TB    prismarine, 14, 0, 44, 43, 0, 50
    TW    14, 1, 44, 43, 10, 50
    TP    prismarine_bricks, 12, 9, 45
    TP    prismarine_bricks, 12, 9, 52
    TP    prismarine_bricks, 12, 9, 47
    TP    prismarine_bricks, 12, 9, 50
    TB    prismarine_bricks, 12, 10, 45, 12, 10, 46
    TB    prismarine_bricks, 12, 10, 51, 12, 10, 52
    TP    prismarine_bricks, 12, 11, 47
    TP    prismarine_bricks, 12, 11, 50
    TB    prismarine_bricks, 12, 12, 48, 12, 12, 49
    TP    prismarine_bricks, 15, 9, 45
    TP    prismarine_bricks, 15, 9, 52
    TP    prismarine_bricks, 18, 9, 45
    TP    prismarine_bricks, 18, 9, 52
    TP    prismarine_bricks, 18, 9, 47
    TP    prismarine_bricks, 18, 9, 50
    TB    prismarine_bricks, 18, 10, 45, 18, 10, 46
    TB    prismarine_bricks, 18, 10, 51, 18, 10, 52
    TP    prismarine_bricks, 18, 11, 47
    TP    prismarine_bricks, 18, 11, 50
    TB    prismarine_bricks, 18, 12, 48, 18, 12, 49
    TP    prismarine_bricks, 21, 9, 45
    TP    prismarine_bricks, 21, 9, 52
    TP    prismarine_bricks, 24, 9, 45
    TP    prismarine_bricks, 24, 9, 52
    TP    prismarine_bricks, 24, 9, 47
    TP    prismarine_bricks, 24, 9, 50
    TB    prismarine_bricks, 24, 10, 45, 24, 10, 46
    TB    prismarine_bricks, 24, 10, 51, 24, 10, 52
    TP    prismarine_bricks, 24, 11, 47
    TP    prismarine_bricks, 24, 11, 50
    TB    prismarine_bricks, 24, 12, 48, 24, 12, 49
    TP    prismarine_bricks, 27, 9, 45
    TP    prismarine_bricks, 27, 9, 52
    TP    prismarine_bricks, 30, 9, 45
    TP    prismarine_bricks, 30, 9, 52
    TP    prismarine_bricks, 33, 9, 45
    TP    prismarine_bricks, 33, 9, 52
    TP    prismarine_bricks, 33, 9, 47
    TP    prismarine_bricks, 33, 9, 50
    TB    prismarine_bricks, 33, 10, 45, 33, 10, 46
    TB    prismarine_bricks, 33, 10, 51, 33, 10, 52
    TP    prismarine_bricks, 33, 11, 47
    TP    prismarine_bricks, 33, 11, 50
    TB    prismarine_bricks, 33, 12, 48, 33, 12, 49
    TP    prismarine_bricks, 36, 9, 45
    TP    prismarine_bricks, 36, 9, 52
    TP    prismarine_bricks, 39, 9, 45
    TP    prismarine_bricks, 39, 9, 52
    TP    prismarine_bricks, 39, 9, 47
    TP    prismarine_bricks, 39, 9, 50
    TB    prismarine_bricks, 39, 10, 45, 39, 10, 46
    TB    prismarine_bricks, 39, 10, 51, 39, 10, 52
    TP    prismarine_bricks, 39, 11, 47
    TP    prismarine_bricks, 39, 11, 50
    TB    prismarine_bricks, 39, 12, 48, 39, 12, 49
    TP    prismarine_bricks, 42, 9, 45
    TP    prismarine_bricks, 42, 9, 52
    TP    prismarine_bricks, 45, 9, 45
    TP    prismarine_bricks, 45, 9, 52
    TP    prismarine_bricks, 45, 9, 47
    TP    prismarine_bricks, 45, 9, 50
    TB    prismarine_bricks, 45, 10, 45, 45, 10, 46
    TB    prismarine_bricks, 45, 10, 51, 45, 10, 52
    TP    prismarine_bricks, 45, 11, 47
    TP    prismarine_bricks, 45, 11, 50
    TB    prismarine_bricks, 45, 12, 48, 45, 12, 49
    TB    prismarine, 8, 5, 54, 49, 5, 54
    TB    prismarine, 9, 6, 54, 48, 6, 54
    TB    prismarine, 10, 7, 54, 47, 7, 54
    TB    prismarine_bricks, 11, 8, 54, 46, 8, 54
    TB    prismarine, 14, 8, 44, 43, 8, 53
    THIT  14, 21, 20, 43, 14
    TB    prismarine, 14, 0, 21, 20, 0, 43
    TW    14, 1, 22, 20, 14, 43
    TB    prismarine, 18, 12, 22, 20, 12, 39
    TB    prismarine_bricks, 18, 12, 21, 20, 12, 21
    TB    prismarine_bricks, 14, 9, 21, 14, 9, 43
    TB    prismarine_bricks, 15, 10, 21, 15, 10, 42
    TB    prismarine_bricks, 16, 11, 21, 16, 11, 41
    TB    prismarine_bricks, 17, 12, 21, 17, 12, 40
    TP    prismarine_bricks, 19, 13, 23
    TP    prismarine_bricks, 19, 13, 26
    TP    prismarine_bricks, 19, 13, 29
    TP    prismarine_bricks, 19, 13, 32
    TP    prismarine_bricks, 19, 13, 35
    TP    prismarine_bricks, 19, 13, 38
    THIT  37, 21, 43, 43, 14
    TB    prismarine, 37, 0, 21, 43, 0, 43
    TW    37, 1, 22, 43, 14, 43
    TB    prismarine, 37, 12, 22, 39, 12, 39
    TB    prismarine_bricks, 37, 12, 21, 39, 12, 21
    TB    prismarine_bricks, 43, 9, 21, 43, 9, 43
    TB    prismarine_bricks, 42, 10, 21, 42, 10, 42
    TB    prismarine_bricks, 41, 11, 21, 41, 11, 41
    TB    prismarine_bricks, 40, 12, 21, 40, 12, 40
    TP    prismarine_bricks, 38, 13, 23
    TP    prismarine_bricks, 38, 13, 26
    TP    prismarine_bricks, 38, 13, 29
    TP    prismarine_bricks, 38, 13, 32
    TP    prismarine_bricks, 38, 13, 35
    TP    prismarine_bricks, 38, 13, 38
    THIT  15, 37, 42, 43, 13
    TB    prismarine, 21, 0, 37, 36, 0, 43
    TW    21, 1, 37, 36, 14, 43
    TB    prismarine, 21, 12, 37, 36, 12, 39
    TB    prismarine_bricks, 15, 9, 43, 42, 9, 43
    TB    prismarine_bricks, 16, 10, 42, 41, 10, 42
    TB    prismarine_bricks, 17, 11, 41, 40, 11, 41
    TB    prismarine_bricks, 18, 12, 40, 39, 12, 40
    TP    prismarine_bricks, 21, 13, 38
    TP    prismarine_bricks, 24, 13, 38
    TP    prismarine_bricks, 27, 13, 38
    TP    prismarine_bricks, 30, 13, 38
    TP    prismarine_bricks, 33, 13, 38
    TP    prismarine_bricks, 36, 13, 38
    TB    prismarine_bricks, 0, 0, 0, 3, 0, 3
    TC    prismarine_bricks, 0, -1, 0, 3, 3
    TB    prismarine_bricks, 0, 0, 9, 3, 0, 12
    TC    prismarine_bricks, 0, -1, 9, 3, 12
    TB    prismarine_bricks, 0, 0, 18, 3, 0, 21
    TC    prismarine_bricks, 0, -1, 18, 3, 21
    TB    prismarine_bricks, 0, 0, 27, 3, 0, 30
    TC    prismarine_bricks, 0, -1, 27, 3, 30
    TB    prismarine_bricks, 0, 0, 36, 3, 0, 39
    TC    prismarine_bricks, 0, -1, 36, 3, 39
    TB    prismarine_bricks, 0, 0, 45, 3, 0, 48
    TC    prismarine_bricks, 0, -1, 45, 3, 48
    TB    prismarine_bricks, 0, 0, 54, 3, 0, 57
    TC    prismarine_bricks, 0, -1, 54, 3, 57
    TB    prismarine_bricks, 9, 0, 0, 12, 0, 3
    TC    prismarine_bricks, 9, -1, 0, 12, 3
    TB    prismarine_bricks, 9, 0, 54, 12, 0, 57
    TC    prismarine_bricks, 9, -1, 54, 12, 57
    TB    prismarine_bricks, 18, 0, 0, 21, 0, 3
    TC    prismarine_bricks, 18, -1, 0, 21, 3
    TB    prismarine_bricks, 18, 0, 54, 21, 0, 57
    TC    prismarine_bricks, 18, -1, 54, 21, 57
    TB    prismarine_bricks, 27, 0, 54, 30, 0, 57
    TC    prismarine_bricks, 27, -1, 54, 30, 57
    TB    prismarine_bricks, 36, 0, 0, 39, 0, 3
    TC    prismarine_bricks, 36, -1, 0, 39, 3
    TB    prismarine_bricks, 36, 0, 54, 39, 0, 57
    TC    prismarine_bricks, 36, -1, 54, 39, 57
    TB    prismarine_bricks, 45, 0, 0, 48, 0, 3
    TC    prismarine_bricks, 45, -1, 0, 48, 3
    TB    prismarine_bricks, 45, 0, 54, 48, 0, 57
    TC    prismarine_bricks, 45, -1, 54, 48, 57
    TB    prismarine_bricks, 54, 0, 0, 57, 0, 3
    TC    prismarine_bricks, 54, -1, 0, 57, 3
    TB    prismarine_bricks, 54, 0, 9, 57, 0, 12
    TC    prismarine_bricks, 54, -1, 9, 57, 12
    TB    prismarine_bricks, 54, 0, 18, 57, 0, 21
    TC    prismarine_bricks, 54, -1, 18, 57, 21
    TB    prismarine_bricks, 54, 0, 27, 57, 0, 30
    TC    prismarine_bricks, 54, -1, 27, 57, 30
    TB    prismarine_bricks, 54, 0, 36, 57, 0, 39
    TC    prismarine_bricks, 54, -1, 36, 57, 39
    TB    prismarine_bricks, 54, 0, 45, 57, 0, 48
    TC    prismarine_bricks, 54, -1, 45, 57, 48
    TB    prismarine_bricks, 54, 0, 54, 57, 0, 57
    TC    prismarine_bricks, 54, -1, 54, 57, 57
    TW    -1, 0, -1, -1, 23, 58
    TW    58, 0, -1, 58, 23, 58
    TW    0, 0, -1, 57, 23, -1
    TW    0, 0, 58, 57, 23, 58
    TW    -2, 2, -2, -2, 23, 59
    TW    59, 2, -2, 59, 23, 59
    TW    -1, 2, -2, 58, 23, -2
    TW    -1, 2, 59, 58, 23, 59
    TW    -3, 4, -3, -3, 23, 60
    TW    60, 4, -3, 60, 23, 60
    TW    -2, 4, -3, 59, 23, -3
    TW    -2, 4, 60, 59, 23, 60
    TW    -4, 6, -4, -4, 23, 61
    TW    61, 6, -4, 61, 23, 61
    TW    -3, 6, -4, 60, 23, -4
    TW    -3, 6, 61, 60, 23, 61
    TW    -5, 8, -5, -5, 23, 62
    TW    62, 8, -5, 62, 23, 62
    TW    -4, 8, -5, 61, 23, -5
    TW    -4, 8, 62, 61, 23, 62
    TEND
pt_mo_core:
    TO    prismarine, 1, 8, 0, 14, 8, 14
    TB    prismarine_bricks, 0, 7, 0, 0, 7, 15
    TB    prismarine_bricks, 15, 7, 0, 15, 7, 15
    TB    prismarine_bricks, 1, 7, 0, 15, 7, 0
    TB    prismarine_bricks, 1, 7, 15, 14, 7, 15
    TB    prismarine_bricks, 0, 1, 0, 0, 1, 1
    TB    prismarine_bricks, 0, 1, 6, 0, 1, 9
    TB    prismarine_bricks, 0, 1, 14, 0, 1, 15
    TB    prismarine_bricks, 15, 1, 0, 15, 1, 1
    TB    prismarine_bricks, 15, 1, 6, 15, 1, 9
    TB    prismarine_bricks, 15, 1, 14, 15, 1, 15
    TP    prismarine_bricks, 1, 1, 0
    TB    prismarine_bricks, 6, 1, 0, 9, 1, 0
    TP    prismarine_bricks, 14, 1, 0
    TB    prismarine_bricks, 1, 1, 15, 14, 1, 15
    TB    prismarine, 0, 2, 0, 0, 2, 1
    TB    prismarine, 0, 2, 6, 0, 2, 9
    TB    prismarine, 0, 2, 14, 0, 2, 15
    TB    prismarine, 15, 2, 0, 15, 2, 1
    TB    prismarine, 15, 2, 6, 15, 2, 9
    TB    prismarine, 15, 2, 14, 15, 2, 15
    TP    prismarine, 1, 2, 0
    TB    prismarine, 6, 2, 0, 9, 2, 0
    TP    prismarine, 14, 2, 0
    TB    prismarine, 1, 2, 15, 14, 2, 15
    TB    prismarine_bricks, 0, 3, 0, 0, 3, 1
    TB    prismarine_bricks, 0, 3, 6, 0, 3, 9
    TB    prismarine_bricks, 0, 3, 14, 0, 3, 15
    TB    prismarine_bricks, 15, 3, 0, 15, 3, 1
    TB    prismarine_bricks, 15, 3, 6, 15, 3, 9
    TB    prismarine_bricks, 15, 3, 14, 15, 3, 15
    TP    prismarine_bricks, 1, 3, 0
    TB    prismarine_bricks, 6, 3, 0, 9, 3, 0
    TP    prismarine_bricks, 14, 3, 0
    TB    prismarine_bricks, 1, 3, 15, 14, 3, 15
    TB    prismarine_bricks, 0, 4, 0, 0, 4, 1
    TB    prismarine_bricks, 0, 4, 6, 0, 4, 9
    TB    prismarine_bricks, 0, 4, 14, 0, 4, 15
    TB    prismarine_bricks, 15, 4, 0, 15, 4, 1
    TB    prismarine_bricks, 15, 4, 6, 15, 4, 9
    TB    prismarine_bricks, 15, 4, 14, 15, 4, 15
    TP    prismarine_bricks, 1, 4, 0
    TB    prismarine_bricks, 6, 4, 0, 9, 4, 0
    TP    prismarine_bricks, 14, 4, 0
    TB    prismarine_bricks, 1, 4, 15, 14, 4, 15
    TB    prismarine_bricks, 0, 5, 0, 0, 5, 1
    TB    prismarine_bricks, 0, 5, 6, 0, 5, 9
    TB    prismarine_bricks, 0, 5, 14, 0, 5, 15
    TB    prismarine_bricks, 15, 5, 0, 15, 5, 1
    TB    prismarine_bricks, 15, 5, 6, 15, 5, 9
    TB    prismarine_bricks, 15, 5, 14, 15, 5, 15
    TP    prismarine_bricks, 1, 5, 0
    TB    prismarine_bricks, 6, 5, 0, 9, 5, 0
    TP    prismarine_bricks, 14, 5, 0
    TB    prismarine_bricks, 1, 5, 15, 14, 5, 15
    TB    prismarine, 0, 6, 0, 0, 6, 1
    TB    prismarine, 0, 6, 6, 0, 6, 9
    TB    prismarine, 0, 6, 14, 0, 6, 15
    TB    prismarine, 15, 6, 0, 15, 6, 1
    TB    prismarine, 15, 6, 6, 15, 6, 9
    TB    prismarine, 15, 6, 14, 15, 6, 15
    TP    prismarine, 1, 6, 0
    TB    prismarine, 6, 6, 0, 9, 6, 0
    TP    prismarine, 14, 6, 0
    TB    prismarine, 1, 6, 15, 14, 6, 15
    TB    dark_prismarine, 6, 3, 6, 9, 6, 9
    TB    gold_block, 7, 4, 7, 8, 5, 8
    TP    sea_lantern, 6, 3, 6
    TP    sea_lantern, 6, 3, 9
    TP    sea_lantern, 9, 3, 6
    TP    sea_lantern, 9, 3, 9
    TP    sea_lantern, 6, 6, 6
    TP    sea_lantern, 6, 6, 9
    TP    sea_lantern, 9, 6, 6
    TP    sea_lantern, 9, 6, 9
    TB    prismarine_bricks, 5, 1, 6, 5, 2, 6
    TB    prismarine_bricks, 5, 1, 9, 5, 2, 9
    TB    prismarine_bricks, 10, 1, 6, 10, 2, 6
    TB    prismarine_bricks, 10, 1, 9, 10, 2, 9
    TB    prismarine_bricks, 6, 1, 5, 6, 2, 5
    TB    prismarine_bricks, 9, 1, 5, 9, 2, 5
    TB    prismarine_bricks, 6, 1, 10, 6, 2, 10
    TB    prismarine_bricks, 9, 1, 10, 9, 2, 10
    TB    prismarine_bricks, 5, 2, 5, 5, 6, 5
    TB    prismarine_bricks, 5, 2, 10, 5, 6, 10
    TB    prismarine_bricks, 10, 2, 5, 10, 6, 5
    TB    prismarine_bricks, 10, 2, 10, 10, 6, 10
    TB    prismarine_bricks, 5, 7, 1, 5, 7, 6
    TB    prismarine_bricks, 10, 7, 1, 10, 7, 6
    TB    prismarine_bricks, 5, 7, 9, 5, 7, 14
    TB    prismarine_bricks, 10, 7, 9, 10, 7, 14
    TB    prismarine_bricks, 1, 7, 5, 6, 7, 5
    TB    prismarine_bricks, 1, 7, 10, 6, 7, 10
    TB    prismarine_bricks, 9, 7, 5, 14, 7, 5
    TB    prismarine_bricks, 9, 7, 10, 14, 7, 10
    TB    prismarine_bricks, 2, 1, 2, 2, 1, 3
    TP    prismarine_bricks, 3, 1, 2
    TB    prismarine_bricks, 13, 1, 2, 13, 1, 3
    TP    prismarine_bricks, 12, 1, 2
    TB    prismarine_bricks, 2, 1, 12, 2, 1, 13
    TP    prismarine_bricks, 3, 1, 13
    TB    prismarine_bricks, 13, 1, 12, 13, 1, 13
    TP    prismarine_bricks, 12, 1, 13
    TEND
pt_mo_doublex:
    TIF   32, 1, 22
    TIF   8, 1, 8
    TB    prismarine, 8, 0, 0, 10, 0, 7
    TB    prismarine, 13, 0, 0, 15, 0, 7
    TB    prismarine, 11, 0, 0, 12, 0, 2
    TB    prismarine, 11, 0, 5, 12, 0, 7
    TB    prismarine_bricks, 11, 0, 2, 12, 0, 2
    TB    prismarine_bricks, 11, 0, 5, 12, 0, 5
    TB    prismarine_bricks, 10, 0, 3, 10, 0, 4
    TB    prismarine_bricks, 13, 0, 3, 13, 0, 4
    TIF   8, 0, 1
    TB    prismarine, 8, 0, 0, 15, 0, 7
    TIF   0, 1, 8
    TB    prismarine, 0, 0, 0, 2, 0, 7
    TB    prismarine, 5, 0, 0, 7, 0, 7
    TB    prismarine, 3, 0, 0, 4, 0, 2
    TB    prismarine, 3, 0, 5, 4, 0, 7
    TB    prismarine_bricks, 3, 0, 2, 4, 0, 2
    TB    prismarine_bricks, 3, 0, 5, 4, 0, 5
    TB    prismarine_bricks, 2, 0, 3, 2, 0, 4
    TB    prismarine_bricks, 5, 0, 3, 5, 0, 4
    TIF   0, 0, 1
    TB    prismarine, 0, 0, 0, 7, 0, 7
    TIF   6, 1, 1
    TO    prismarine, 1, 4, 1, 7, 4, 6
    TIF   14, 1, 1
    TO    prismarine, 8, 4, 1, 14, 4, 6
    TB    prismarine_bricks, 0, 3, 0, 0, 3, 7
    TB    prismarine_bricks, 15, 3, 0, 15, 3, 7
    TB    prismarine_bricks, 1, 3, 0, 15, 3, 0
    TB    prismarine_bricks, 1, 3, 7, 14, 3, 7
    TB    prismarine, 0, 2, 0, 0, 2, 7
    TB    prismarine, 15, 2, 0, 15, 2, 7
    TB    prismarine, 1, 2, 0, 15, 2, 0
    TB    prismarine, 1, 2, 7, 14, 2, 7
    TB    prismarine_bricks, 0, 1, 0, 0, 1, 7
    TB    prismarine_bricks, 15, 1, 0, 15, 1, 7
    TB    prismarine_bricks, 1, 1, 0, 15, 1, 0
    TB    prismarine_bricks, 1, 1, 7, 14, 1, 7
    TB    prismarine_bricks, 5, 1, 0, 10, 1, 4
    TB    prismarine, 6, 2, 0, 9, 2, 3
    TB    prismarine_bricks, 5, 3, 0, 10, 3, 4
    TP    sea_lantern, 6, 2, 3
    TP    sea_lantern, 9, 2, 3
    TIF   3, 1, 1
    TW    3, 1, 0, 4, 2, 0
    TIF   2, 1, 1
    TW    3, 1, 7, 4, 2, 7
    TIF   4, 1, 1
    TW    0, 1, 3, 0, 2, 4
    TIF   11, 1, 1
    TW    11, 1, 0, 12, 2, 0
    TIF   10, 1, 1
    TW    11, 1, 7, 12, 2, 7
    TIF   13, 1, 1
    TW    15, 1, 3, 15, 2, 4
    TEND
pt_mo_doublexy:
    TIF   32, 1, 22
    TIF   8, 1, 8
    TB    prismarine, 8, 0, 0, 10, 0, 7
    TB    prismarine, 13, 0, 0, 15, 0, 7
    TB    prismarine, 11, 0, 0, 12, 0, 2
    TB    prismarine, 11, 0, 5, 12, 0, 7
    TB    prismarine_bricks, 11, 0, 2, 12, 0, 2
    TB    prismarine_bricks, 11, 0, 5, 12, 0, 5
    TB    prismarine_bricks, 10, 0, 3, 10, 0, 4
    TB    prismarine_bricks, 13, 0, 3, 13, 0, 4
    TIF   8, 0, 1
    TB    prismarine, 8, 0, 0, 15, 0, 7
    TIF   0, 1, 8
    TB    prismarine, 0, 0, 0, 2, 0, 7
    TB    prismarine, 5, 0, 0, 7, 0, 7
    TB    prismarine, 3, 0, 0, 4, 0, 2
    TB    prismarine, 3, 0, 5, 4, 0, 7
    TB    prismarine_bricks, 3, 0, 2, 4, 0, 2
    TB    prismarine_bricks, 3, 0, 5, 4, 0, 5
    TB    prismarine_bricks, 2, 0, 3, 2, 0, 4
    TB    prismarine_bricks, 5, 0, 3, 5, 0, 4
    TIF   0, 0, 1
    TB    prismarine, 0, 0, 0, 7, 0, 7
    TIF   22, 1, 1
    TO    prismarine, 1, 8, 1, 7, 8, 6
    TIF   30, 1, 1
    TO    prismarine, 8, 8, 1, 14, 8, 6
    TB    prismarine_bricks, 0, 1, 0, 0, 1, 7
    TB    prismarine_bricks, 15, 1, 0, 15, 1, 7
    TB    prismarine_bricks, 1, 1, 0, 15, 1, 0
    TB    prismarine_bricks, 1, 1, 7, 14, 1, 7
    TB    prismarine, 0, 2, 0, 0, 2, 7
    TB    prismarine, 15, 2, 0, 15, 2, 7
    TB    prismarine, 1, 2, 0, 15, 2, 0
    TB    prismarine, 1, 2, 7, 14, 2, 7
    TB    prismarine_bricks, 0, 3, 0, 0, 3, 7
    TB    prismarine_bricks, 15, 3, 0, 15, 3, 7
    TB    prismarine_bricks, 1, 3, 0, 15, 3, 0
    TB    prismarine_bricks, 1, 3, 7, 14, 3, 7
    TB    prismarine_bricks, 0, 4, 0, 0, 4, 7
    TB    prismarine_bricks, 15, 4, 0, 15, 4, 7
    TB    prismarine_bricks, 1, 4, 0, 15, 4, 0
    TB    prismarine_bricks, 1, 4, 7, 14, 4, 7
    TB    prismarine_bricks, 0, 5, 0, 0, 5, 7
    TB    prismarine_bricks, 15, 5, 0, 15, 5, 7
    TB    prismarine_bricks, 1, 5, 0, 15, 5, 0
    TB    prismarine_bricks, 1, 5, 7, 14, 5, 7
    TB    prismarine, 0, 6, 0, 0, 6, 7
    TB    prismarine, 15, 6, 0, 15, 6, 7
    TB    prismarine, 1, 6, 0, 15, 6, 0
    TB    prismarine, 1, 6, 7, 14, 6, 7
    TB    prismarine_bricks, 0, 7, 0, 0, 7, 7
    TB    prismarine_bricks, 15, 7, 0, 15, 7, 7
    TB    prismarine_bricks, 1, 7, 0, 15, 7, 0
    TB    prismarine_bricks, 1, 7, 7, 14, 7, 7
    TB    prismarine_bricks, 2, 1, 3, 2, 7, 4
    TB    prismarine_bricks, 3, 1, 2, 4, 7, 2
    TB    prismarine_bricks, 3, 1, 5, 4, 7, 5
    TB    prismarine_bricks, 13, 1, 3, 13, 7, 4
    TB    prismarine_bricks, 11, 1, 2, 12, 7, 2
    TB    prismarine_bricks, 11, 1, 5, 12, 7, 5
    TB    prismarine_bricks, 5, 1, 3, 5, 3, 4
    TB    prismarine_bricks, 10, 1, 3, 10, 3, 4
    TB    prismarine_bricks, 5, 7, 2, 10, 7, 5
    TB    prismarine_bricks, 5, 5, 2, 5, 7, 2
    TB    prismarine_bricks, 10, 5, 2, 10, 7, 2
    TB    prismarine_bricks, 5, 5, 5, 5, 7, 5
    TB    prismarine_bricks, 10, 5, 5, 10, 7, 5
    TP    prismarine_bricks, 6, 6, 2
    TP    prismarine_bricks, 9, 6, 2
    TP    prismarine_bricks, 6, 6, 5
    TP    prismarine_bricks, 9, 6, 5
    TB    prismarine_bricks, 5, 4, 3, 6, 4, 4
    TB    prismarine_bricks, 9, 4, 3, 10, 4, 4
    TP    sea_lantern, 5, 4, 2
    TP    sea_lantern, 5, 4, 5
    TP    sea_lantern, 10, 4, 2
    TP    sea_lantern, 10, 4, 5
    TIF   3, 1, 1
    TW    3, 1, 0, 4, 2, 0
    TIF   2, 1, 1
    TW    3, 1, 7, 4, 2, 7
    TIF   4, 1, 1
    TW    0, 1, 3, 0, 2, 4
    TIF   11, 1, 1
    TW    11, 1, 0, 12, 2, 0
    TIF   10, 1, 1
    TW    11, 1, 7, 12, 2, 7
    TIF   13, 1, 1
    TW    15, 1, 3, 15, 2, 4
    TIF   19, 1, 1
    TW    3, 5, 0, 4, 6, 0
    TIF   18, 1, 1
    TW    3, 5, 7, 4, 6, 7
    TIF   20, 1, 1
    TW    0, 5, 3, 0, 6, 4
    TIF   27, 1, 1
    TW    11, 5, 0, 12, 6, 0
    TIF   26, 1, 1
    TW    11, 5, 7, 12, 6, 7
    TIF   29, 1, 1
    TW    15, 5, 3, 15, 6, 4
    TEND
pt_mo_doubley:
    TIF   32, 1, 11
    TIF   0, 1, 8
    TB    prismarine, 0, 0, 0, 2, 0, 7
    TB    prismarine, 5, 0, 0, 7, 0, 7
    TB    prismarine, 3, 0, 0, 4, 0, 2
    TB    prismarine, 3, 0, 5, 4, 0, 7
    TB    prismarine_bricks, 3, 0, 2, 4, 0, 2
    TB    prismarine_bricks, 3, 0, 5, 4, 0, 5
    TB    prismarine_bricks, 2, 0, 3, 2, 0, 4
    TB    prismarine_bricks, 5, 0, 3, 5, 0, 4
    TIF   0, 0, 1
    TB    prismarine, 0, 0, 0, 7, 0, 7
    TIF   14, 1, 1
    TO    prismarine, 1, 8, 1, 6, 8, 6
    TB    prismarine_bricks, 0, 4, 0, 0, 4, 7
    TB    prismarine_bricks, 7, 4, 0, 7, 4, 7
    TB    prismarine_bricks, 1, 4, 0, 6, 4, 0
    TB    prismarine_bricks, 1, 4, 7, 6, 4, 7
    TB    prismarine_bricks, 2, 4, 1, 2, 4, 2
    TP    prismarine_bricks, 1, 4, 2
    TB    prismarine_bricks, 5, 4, 1, 5, 4, 2
    TP    prismarine_bricks, 6, 4, 2
    TB    prismarine_bricks, 2, 4, 5, 2, 4, 6
    TP    prismarine_bricks, 1, 4, 5
    TB    prismarine_bricks, 5, 4, 5, 5, 4, 6
    TP    prismarine_bricks, 6, 4, 5
    TIF   3, 1, 3
    TB    prismarine_bricks, 2, 1, 0, 2, 3, 0
    TB    prismarine_bricks, 5, 1, 0, 5, 3, 0
    TB    prismarine_bricks, 3, 3, 0, 4, 3, 0
    TIF   3, 0, 2
    TB    prismarine_bricks, 0, 1, 0, 7, 3, 0
    TB    prismarine, 0, 2, 0, 7, 2, 0
    TIF   2, 1, 3
    TB    prismarine_bricks, 2, 1, 7, 2, 3, 7
    TB    prismarine_bricks, 5, 1, 7, 5, 3, 7
    TB    prismarine_bricks, 3, 3, 7, 4, 3, 7
    TIF   2, 0, 2
    TB    prismarine_bricks, 0, 1, 7, 7, 3, 7
    TB    prismarine, 0, 2, 7, 7, 2, 7
    TIF   4, 1, 3
    TB    prismarine_bricks, 0, 1, 2, 0, 3, 2
    TB    prismarine_bricks, 0, 1, 5, 0, 3, 5
    TB    prismarine_bricks, 0, 3, 3, 0, 3, 4
    TIF   4, 0, 2
    TB    prismarine_bricks, 0, 1, 0, 0, 3, 7
    TB    prismarine, 0, 2, 0, 0, 2, 7
    TIF   5, 1, 3
    TB    prismarine_bricks, 7, 1, 2, 7, 3, 2
    TB    prismarine_bricks, 7, 1, 5, 7, 3, 5
    TB    prismarine_bricks, 7, 3, 3, 7, 3, 4
    TIF   5, 0, 2
    TB    prismarine_bricks, 7, 1, 0, 7, 3, 7
    TB    prismarine, 7, 2, 0, 7, 2, 7
    TIF   11, 1, 3
    TB    prismarine_bricks, 2, 5, 0, 2, 7, 0
    TB    prismarine_bricks, 5, 5, 0, 5, 7, 0
    TB    prismarine_bricks, 3, 7, 0, 4, 7, 0
    TIF   11, 0, 2
    TB    prismarine_bricks, 0, 5, 0, 7, 7, 0
    TB    prismarine, 0, 6, 0, 7, 6, 0
    TIF   10, 1, 3
    TB    prismarine_bricks, 2, 5, 7, 2, 7, 7
    TB    prismarine_bricks, 5, 5, 7, 5, 7, 7
    TB    prismarine_bricks, 3, 7, 7, 4, 7, 7
    TIF   10, 0, 2
    TB    prismarine_bricks, 0, 5, 7, 7, 7, 7
    TB    prismarine, 0, 6, 7, 7, 6, 7
    TIF   12, 1, 3
    TB    prismarine_bricks, 0, 5, 2, 0, 7, 2
    TB    prismarine_bricks, 0, 5, 5, 0, 7, 5
    TB    prismarine_bricks, 0, 7, 3, 0, 7, 4
    TIF   12, 0, 2
    TB    prismarine_bricks, 0, 5, 0, 0, 7, 7
    TB    prismarine, 0, 6, 0, 0, 6, 7
    TIF   13, 1, 3
    TB    prismarine_bricks, 7, 5, 2, 7, 7, 2
    TB    prismarine_bricks, 7, 5, 5, 7, 7, 5
    TB    prismarine_bricks, 7, 7, 3, 7, 7, 4
    TIF   13, 0, 2
    TB    prismarine_bricks, 7, 5, 0, 7, 7, 7
    TB    prismarine, 7, 6, 0, 7, 6, 7
    TEND
pt_mo_doubleyz:
    TIF   32, 1, 22
    TIF   8, 1, 8
    TB    prismarine, 0, 0, 8, 2, 0, 15
    TB    prismarine, 5, 0, 8, 7, 0, 15
    TB    prismarine, 3, 0, 8, 4, 0, 10
    TB    prismarine, 3, 0, 13, 4, 0, 15
    TB    prismarine_bricks, 3, 0, 10, 4, 0, 10
    TB    prismarine_bricks, 3, 0, 13, 4, 0, 13
    TB    prismarine_bricks, 2, 0, 11, 2, 0, 12
    TB    prismarine_bricks, 5, 0, 11, 5, 0, 12
    TIF   8, 0, 1
    TB    prismarine, 0, 0, 8, 7, 0, 15
    TIF   0, 1, 8
    TB    prismarine, 0, 0, 0, 2, 0, 7
    TB    prismarine, 5, 0, 0, 7, 0, 7
    TB    prismarine, 3, 0, 0, 4, 0, 2
    TB    prismarine, 3, 0, 5, 4, 0, 7
    TB    prismarine_bricks, 3, 0, 2, 4, 0, 2
    TB    prismarine_bricks, 3, 0, 5, 4, 0, 5
    TB    prismarine_bricks, 2, 0, 3, 2, 0, 4
    TB    prismarine_bricks, 5, 0, 3, 5, 0, 4
    TIF   0, 0, 1
    TB    prismarine, 0, 0, 0, 7, 0, 7
    TIF   22, 1, 1
    TO    prismarine, 1, 8, 1, 6, 8, 7
    TIF   30, 1, 1
    TO    prismarine, 1, 8, 8, 6, 8, 14
    TB    prismarine_bricks, 0, 1, 0, 0, 1, 15
    TB    prismarine_bricks, 7, 1, 0, 7, 1, 15
    TB    prismarine_bricks, 1, 1, 0, 6, 1, 0
    TB    prismarine_bricks, 1, 1, 15, 6, 1, 15
    TB    prismarine, 0, 2, 0, 0, 2, 15
    TB    prismarine, 7, 2, 0, 7, 2, 15
    TB    prismarine, 1, 2, 0, 6, 2, 0
    TB    prismarine, 1, 2, 15, 6, 2, 15
    TB    prismarine_bricks, 0, 3, 0, 0, 3, 15
    TB    prismarine_bricks, 7, 3, 0, 7, 3, 15
    TB    prismarine_bricks, 1, 3, 0, 6, 3, 0
    TB    prismarine_bricks, 1, 3, 15, 6, 3, 15
    TB    prismarine_bricks, 0, 4, 0, 0, 4, 15
    TB    prismarine_bricks, 7, 4, 0, 7, 4, 15
    TB    prismarine_bricks, 1, 4, 0, 6, 4, 0
    TB    prismarine_bricks, 1, 4, 15, 6, 4, 15
    TB    prismarine_bricks, 0, 5, 0, 0, 5, 15
    TB    prismarine_bricks, 7, 5, 0, 7, 5, 15
    TB    prismarine_bricks, 1, 5, 0, 6, 5, 0
    TB    prismarine_bricks, 1, 5, 15, 6, 5, 15
    TB    prismarine, 0, 6, 0, 0, 6, 15
    TB    prismarine, 7, 6, 0, 7, 6, 15
    TB    prismarine, 1, 6, 0, 6, 6, 0
    TB    prismarine, 1, 6, 15, 6, 6, 15
    TB    prismarine_bricks, 0, 7, 0, 0, 7, 15
    TB    prismarine_bricks, 7, 7, 0, 7, 7, 15
    TB    prismarine_bricks, 1, 7, 0, 6, 7, 0
    TB    prismarine_bricks, 1, 7, 15, 6, 7, 15
    TB    dark_prismarine, 3, 1, 7, 4, 1, 8
    TB    sea_lantern, 3, 2, 7, 4, 2, 8
    TB    dark_prismarine, 3, 3, 7, 4, 5, 8
    TB    sea_lantern, 3, 6, 7, 4, 6, 8
    TB    dark_prismarine, 3, 7, 7, 4, 7, 8
    TIF   3, 1, 1
    TW    3, 1, 0, 4, 2, 0
    TIF   5, 1, 1
    TW    7, 1, 3, 7, 2, 4
    TIF   4, 1, 1
    TW    0, 1, 3, 0, 2, 4
    TIF   10, 1, 1
    TW    3, 1, 15, 4, 2, 15
    TIF   12, 1, 1
    TW    0, 1, 11, 0, 2, 12
    TIF   13, 1, 1
    TW    7, 1, 11, 7, 2, 12
    TIF   19, 1, 1
    TW    3, 5, 0, 4, 6, 0
    TIF   21, 1, 4
    TW    7, 5, 3, 7, 6, 4
    TB    prismarine_bricks, 5, 4, 2, 6, 4, 5
    TB    prismarine_bricks, 6, 1, 2, 6, 3, 2
    TB    prismarine_bricks, 6, 1, 5, 6, 3, 5
    TIF   20, 1, 4
    TW    0, 5, 3, 0, 6, 4
    TB    prismarine_bricks, 1, 4, 2, 2, 4, 5
    TB    prismarine_bricks, 1, 1, 2, 1, 3, 2
    TB    prismarine_bricks, 1, 1, 5, 1, 3, 5
    TIF   26, 1, 1
    TW    3, 5, 15, 4, 6, 15
    TIF   28, 1, 4
    TW    0, 5, 11, 0, 6, 12
    TB    prismarine_bricks, 1, 4, 10, 2, 4, 13
    TB    prismarine_bricks, 1, 1, 10, 1, 3, 10
    TB    prismarine_bricks, 1, 1, 13, 1, 3, 13
    TIF   29, 1, 4
    TW    7, 5, 11, 7, 6, 12
    TB    prismarine_bricks, 5, 4, 10, 6, 4, 13
    TB    prismarine_bricks, 6, 1, 10, 6, 3, 10
    TB    prismarine_bricks, 6, 1, 13, 6, 3, 13
    TEND
pt_mo_doublez:
    TIF   32, 1, 22
    TIF   8, 1, 8
    TB    prismarine, 0, 0, 8, 2, 0, 15
    TB    prismarine, 5, 0, 8, 7, 0, 15
    TB    prismarine, 3, 0, 8, 4, 0, 10
    TB    prismarine, 3, 0, 13, 4, 0, 15
    TB    prismarine_bricks, 3, 0, 10, 4, 0, 10
    TB    prismarine_bricks, 3, 0, 13, 4, 0, 13
    TB    prismarine_bricks, 2, 0, 11, 2, 0, 12
    TB    prismarine_bricks, 5, 0, 11, 5, 0, 12
    TIF   8, 0, 1
    TB    prismarine, 0, 0, 8, 7, 0, 15
    TIF   0, 1, 8
    TB    prismarine, 0, 0, 0, 2, 0, 7
    TB    prismarine, 5, 0, 0, 7, 0, 7
    TB    prismarine, 3, 0, 0, 4, 0, 2
    TB    prismarine, 3, 0, 5, 4, 0, 7
    TB    prismarine_bricks, 3, 0, 2, 4, 0, 2
    TB    prismarine_bricks, 3, 0, 5, 4, 0, 5
    TB    prismarine_bricks, 2, 0, 3, 2, 0, 4
    TB    prismarine_bricks, 5, 0, 3, 5, 0, 4
    TIF   0, 0, 1
    TB    prismarine, 0, 0, 0, 7, 0, 7
    TIF   6, 1, 1
    TO    prismarine, 1, 4, 1, 6, 4, 7
    TIF   14, 1, 1
    TO    prismarine, 1, 4, 8, 6, 4, 14
    TB    prismarine_bricks, 0, 3, 0, 0, 3, 15
    TB    prismarine_bricks, 7, 3, 0, 7, 3, 15
    TB    prismarine_bricks, 1, 3, 0, 7, 3, 0
    TB    prismarine_bricks, 1, 3, 15, 6, 3, 15
    TB    prismarine, 0, 2, 0, 0, 2, 15
    TB    prismarine, 7, 2, 0, 7, 2, 15
    TB    prismarine, 1, 2, 0, 7, 2, 0
    TB    prismarine, 1, 2, 15, 6, 2, 15
    TB    prismarine_bricks, 0, 1, 0, 0, 1, 15
    TB    prismarine_bricks, 7, 1, 0, 7, 1, 15
    TB    prismarine_bricks, 1, 1, 0, 7, 1, 0
    TB    prismarine_bricks, 1, 1, 15, 6, 1, 15
    TB    prismarine_bricks, 1, 1, 1, 1, 1, 2
    TB    prismarine_bricks, 6, 1, 1, 6, 1, 2
    TB    prismarine_bricks, 1, 3, 1, 1, 3, 2
    TB    prismarine_bricks, 6, 3, 1, 6, 3, 2
    TB    prismarine_bricks, 1, 1, 13, 1, 1, 14
    TB    prismarine_bricks, 6, 1, 13, 6, 1, 14
    TB    prismarine_bricks, 1, 3, 13, 1, 3, 14
    TB    prismarine_bricks, 6, 3, 13, 6, 3, 14
    TB    prismarine_bricks, 2, 1, 6, 2, 3, 6
    TB    prismarine_bricks, 5, 1, 6, 5, 3, 6
    TB    prismarine_bricks, 2, 1, 9, 2, 3, 9
    TB    prismarine_bricks, 5, 1, 9, 5, 3, 9
    TB    prismarine_bricks, 3, 2, 6, 4, 2, 6
    TB    prismarine_bricks, 3, 2, 9, 4, 2, 9
    TB    prismarine_bricks, 2, 2, 7, 2, 2, 8
    TB    prismarine_bricks, 5, 2, 7, 5, 2, 8
    TP    sea_lantern, 2, 2, 5
    TP    sea_lantern, 5, 2, 5
    TP    sea_lantern, 2, 2, 10
    TP    sea_lantern, 5, 2, 10
    TP    prismarine_bricks, 2, 3, 5
    TP    prismarine_bricks, 5, 3, 5
    TP    prismarine_bricks, 2, 3, 10
    TP    prismarine_bricks, 5, 3, 10
    TIF   3, 1, 1
    TW    3, 1, 0, 4, 2, 0
    TIF   5, 1, 1
    TW    7, 1, 3, 7, 2, 4
    TIF   4, 1, 1
    TW    0, 1, 3, 0, 2, 4
    TIF   10, 1, 1
    TW    3, 1, 15, 4, 2, 15
    TIF   12, 1, 1
    TW    0, 1, 11, 0, 2, 12
    TIF   13, 1, 1
    TW    7, 1, 11, 7, 2, 12
    TEND
pt_mo_entry:
    TB    prismarine_bricks, 0, 3, 0, 2, 3, 7
    TB    prismarine_bricks, 5, 3, 0, 7, 3, 7
    TB    prismarine_bricks, 0, 2, 0, 1, 2, 7
    TB    prismarine_bricks, 6, 2, 0, 7, 2, 7
    TB    prismarine_bricks, 0, 1, 0, 0, 1, 7
    TB    prismarine_bricks, 7, 1, 0, 7, 1, 7
    TB    prismarine_bricks, 0, 1, 7, 7, 3, 7
    TB    prismarine_bricks, 1, 1, 0, 2, 3, 0
    TB    prismarine_bricks, 5, 1, 0, 6, 3, 0
    TIF   2, 1, 1
    TW    3, 1, 7, 4, 2, 7
    TIF   4, 1, 1
    TW    0, 1, 3, 1, 2, 4
    TIF   5, 1, 1
    TW    6, 1, 3, 7, 2, 4
    TEND
pt_mo_penthouse:
    TB    prismarine_bricks, 2, -1, 2, 11, -1, 11
    TB    prismarine, 0, -1, 0, 1, -1, 11
    TB    prismarine, 12, -1, 0, 13, -1, 11
    TB    prismarine, 2, -1, 0, 11, -1, 1
    TB    prismarine, 2, -1, 12, 11, -1, 13
    TB    prismarine_bricks, 0, 0, 0, 0, 0, 13
    TB    prismarine_bricks, 13, 0, 0, 13, 0, 13
    TB    prismarine_bricks, 1, 0, 0, 12, 0, 0
    TB    prismarine_bricks, 1, 0, 13, 12, 0, 13
    TP    sea_lantern, 0, 0, 2
    TP    sea_lantern, 13, 0, 2
    TP    sea_lantern, 2, 0, 0
    TP    sea_lantern, 0, 0, 5
    TP    sea_lantern, 13, 0, 5
    TP    sea_lantern, 5, 0, 0
    TP    sea_lantern, 0, 0, 8
    TP    sea_lantern, 13, 0, 8
    TP    sea_lantern, 8, 0, 0
    TP    sea_lantern, 0, 0, 11
    TP    sea_lantern, 13, 0, 11
    TP    sea_lantern, 11, 0, 0
    TB    prismarine_bricks, 2, 0, 3, 4, 0, 9
    TB    prismarine_bricks, 9, 0, 3, 11, 0, 9
    TB    prismarine_bricks, 4, 0, 9, 9, 0, 11
    TP    prismarine_bricks, 5, 0, 8
    TP    prismarine_bricks, 8, 0, 8
    TP    prismarine_bricks, 10, 0, 10
    TP    prismarine_bricks, 3, 0, 10
    TB    dark_prismarine, 3, 0, 3, 3, 0, 7
    TB    dark_prismarine, 10, 0, 3, 10, 0, 7
    TB    dark_prismarine, 6, 0, 10, 7, 0, 10
    TB    prismarine_bricks, 3, 0, 2, 3, 2, 2
    TB    prismarine_bricks, 3, 0, 5, 3, 2, 5
    TB    prismarine_bricks, 3, 0, 8, 3, 2, 8
    TB    prismarine_bricks, 10, 0, 2, 10, 2, 2
    TB    prismarine_bricks, 10, 0, 5, 10, 2, 5
    TB    prismarine_bricks, 10, 0, 8, 10, 2, 8
    TB    prismarine_bricks, 5, 0, 10, 5, 2, 10
    TB    prismarine_bricks, 8, 0, 10, 8, 2, 10
    TB    dark_prismarine, 6, -1, 7, 7, -1, 8
    TW    6, -1, 3, 7, -1, 4
    TCALL elder, 6, 1, 6
    TEND
pt_mo_simple0:
    TIF   32, 1, 11
    TIF   0, 1, 8
    TB    prismarine, 0, 0, 0, 2, 0, 7
    TB    prismarine, 5, 0, 0, 7, 0, 7
    TB    prismarine, 3, 0, 0, 4, 0, 2
    TB    prismarine, 3, 0, 5, 4, 0, 7
    TB    prismarine_bricks, 3, 0, 2, 4, 0, 2
    TB    prismarine_bricks, 3, 0, 5, 4, 0, 5
    TB    prismarine_bricks, 2, 0, 3, 2, 0, 4
    TB    prismarine_bricks, 5, 0, 3, 5, 0, 4
    TIF   0, 0, 1
    TB    prismarine, 0, 0, 0, 7, 0, 7
    TIF   6, 1, 1
    TO    prismarine, 1, 4, 1, 6, 4, 6
    TB    prismarine_bricks, 0, 1, 0, 2, 1, 2
    TB    prismarine_bricks, 0, 3, 0, 2, 3, 2
    TB    prismarine, 0, 2, 0, 0, 2, 2
    TB    prismarine, 1, 2, 0, 2, 2, 0
    TP    sea_lantern, 1, 2, 1
    TB    prismarine_bricks, 5, 1, 0, 7, 1, 2
    TB    prismarine_bricks, 5, 3, 0, 7, 3, 2
    TB    prismarine, 7, 2, 0, 7, 2, 2
    TB    prismarine, 5, 2, 0, 6, 2, 0
    TP    sea_lantern, 6, 2, 1
    TB    prismarine_bricks, 0, 1, 5, 2, 1, 7
    TB    prismarine_bricks, 0, 3, 5, 2, 3, 7
    TB    prismarine, 0, 2, 5, 0, 2, 7
    TB    prismarine, 1, 2, 7, 2, 2, 7
    TP    sea_lantern, 1, 2, 6
    TB    prismarine_bricks, 5, 1, 5, 7, 1, 7
    TB    prismarine_bricks, 5, 3, 5, 7, 3, 7
    TB    prismarine, 7, 2, 5, 7, 2, 7
    TB    prismarine, 5, 2, 7, 6, 2, 7
    TP    sea_lantern, 6, 2, 6
    TIF   3, 1, 1
    TB    prismarine_bricks, 3, 3, 0, 4, 3, 0
    TIF   3, 0, 3
    TB    prismarine_bricks, 3, 3, 0, 4, 3, 1
    TB    prismarine, 3, 2, 0, 4, 2, 0
    TB    prismarine_bricks, 3, 1, 0, 4, 1, 1
    TIF   2, 1, 1
    TB    prismarine_bricks, 3, 3, 7, 4, 3, 7
    TIF   2, 0, 3
    TB    prismarine_bricks, 3, 3, 6, 4, 3, 7
    TB    prismarine, 3, 2, 7, 4, 2, 7
    TB    prismarine_bricks, 3, 1, 6, 4, 1, 7
    TIF   4, 1, 1
    TB    prismarine_bricks, 0, 3, 3, 0, 3, 4
    TIF   4, 0, 3
    TB    prismarine_bricks, 0, 3, 3, 1, 3, 4
    TB    prismarine, 0, 2, 3, 0, 2, 4
    TB    prismarine_bricks, 0, 1, 3, 1, 1, 4
    TIF   5, 1, 1
    TB    prismarine_bricks, 7, 3, 3, 7, 3, 4
    TIF   5, 0, 3
    TB    prismarine_bricks, 6, 3, 3, 7, 3, 4
    TB    prismarine, 7, 2, 3, 7, 2, 4
    TB    prismarine_bricks, 6, 1, 3, 7, 1, 4
    TEND
pt_mo_simple1:
    TIF   32, 1, 11
    TIF   0, 1, 8
    TB    prismarine, 0, 0, 0, 2, 0, 7
    TB    prismarine, 5, 0, 0, 7, 0, 7
    TB    prismarine, 3, 0, 0, 4, 0, 2
    TB    prismarine, 3, 0, 5, 4, 0, 7
    TB    prismarine_bricks, 3, 0, 2, 4, 0, 2
    TB    prismarine_bricks, 3, 0, 5, 4, 0, 5
    TB    prismarine_bricks, 2, 0, 3, 2, 0, 4
    TB    prismarine_bricks, 5, 0, 3, 5, 0, 4
    TIF   0, 0, 1
    TB    prismarine, 0, 0, 0, 7, 0, 7
    TIF   6, 1, 1
    TO    prismarine, 1, 4, 1, 6, 4, 6
    TCALL pillar
    TB    prismarine_bricks, 2, 1, 2, 2, 3, 2
    TB    prismarine_bricks, 2, 1, 5, 2, 3, 5
    TB    prismarine_bricks, 5, 1, 5, 5, 3, 5
    TB    prismarine_bricks, 5, 1, 2, 5, 3, 2
    TP    sea_lantern, 2, 2, 2
    TP    sea_lantern, 2, 2, 5
    TP    sea_lantern, 5, 2, 5
    TP    sea_lantern, 5, 2, 2
    TB    prismarine_bricks, 0, 1, 0, 1, 3, 0
    TB    prismarine_bricks, 0, 1, 1, 0, 3, 1
    TB    prismarine_bricks, 0, 1, 7, 1, 3, 7
    TB    prismarine_bricks, 0, 1, 6, 0, 3, 6
    TB    prismarine_bricks, 6, 1, 7, 7, 3, 7
    TB    prismarine_bricks, 7, 1, 6, 7, 3, 6
    TB    prismarine_bricks, 6, 1, 0, 7, 3, 0
    TB    prismarine_bricks, 7, 1, 1, 7, 3, 1
    TP    prismarine, 1, 2, 0
    TP    prismarine, 0, 2, 1
    TP    prismarine, 1, 2, 7
    TP    prismarine, 0, 2, 6
    TP    prismarine, 6, 2, 7
    TP    prismarine, 7, 2, 6
    TP    prismarine, 6, 2, 0
    TP    prismarine, 7, 2, 1
    TIF   3, 0, 3
    TB    prismarine_bricks, 1, 3, 0, 6, 3, 0
    TB    prismarine, 1, 2, 0, 6, 2, 0
    TB    prismarine_bricks, 1, 1, 0, 6, 1, 0
    TIF   2, 0, 3
    TB    prismarine_bricks, 1, 3, 7, 6, 3, 7
    TB    prismarine, 1, 2, 7, 6, 2, 7
    TB    prismarine_bricks, 1, 1, 7, 6, 1, 7
    TIF   4, 0, 3
    TB    prismarine_bricks, 0, 3, 1, 0, 3, 6
    TB    prismarine, 0, 2, 1, 0, 2, 6
    TB    prismarine_bricks, 0, 1, 1, 0, 1, 6
    TIF   5, 0, 3
    TB    prismarine_bricks, 7, 3, 1, 7, 3, 6
    TB    prismarine, 7, 2, 1, 7, 2, 6
    TB    prismarine_bricks, 7, 1, 1, 7, 1, 6
    TIF   33, 1, 3
    TB    prismarine_bricks, 3, 1, 3, 4, 1, 4
    TB    prismarine, 3, 2, 3, 4, 2, 4
    TB    prismarine_bricks, 3, 3, 3, 4, 3, 4
    TEND
pt_mo_simple2:
    TIF   32, 1, 11
    TIF   0, 1, 8
    TB    prismarine, 0, 0, 0, 2, 0, 7
    TB    prismarine, 5, 0, 0, 7, 0, 7
    TB    prismarine, 3, 0, 0, 4, 0, 2
    TB    prismarine, 3, 0, 5, 4, 0, 7
    TB    prismarine_bricks, 3, 0, 2, 4, 0, 2
    TB    prismarine_bricks, 3, 0, 5, 4, 0, 5
    TB    prismarine_bricks, 2, 0, 3, 2, 0, 4
    TB    prismarine_bricks, 5, 0, 3, 5, 0, 4
    TIF   0, 0, 1
    TB    prismarine, 0, 0, 0, 7, 0, 7
    TIF   6, 1, 1
    TO    prismarine, 1, 4, 1, 6, 4, 6
    TCALL pillar
    TB    prismarine_bricks, 0, 1, 0, 0, 1, 7
    TB    prismarine_bricks, 7, 1, 0, 7, 1, 7
    TB    prismarine_bricks, 1, 1, 0, 6, 1, 0
    TB    prismarine_bricks, 1, 1, 7, 6, 1, 7
    TB    dark_prismarine, 0, 2, 0, 0, 2, 7
    TB    dark_prismarine, 7, 2, 0, 7, 2, 7
    TB    dark_prismarine, 1, 2, 0, 6, 2, 0
    TB    dark_prismarine, 1, 2, 7, 6, 2, 7
    TB    prismarine_bricks, 0, 3, 0, 0, 3, 7
    TB    prismarine_bricks, 7, 3, 0, 7, 3, 7
    TB    prismarine_bricks, 1, 3, 0, 6, 3, 0
    TB    prismarine_bricks, 1, 3, 7, 6, 3, 7
    TB    dark_prismarine, 0, 1, 3, 0, 2, 4
    TB    dark_prismarine, 7, 1, 3, 7, 2, 4
    TB    dark_prismarine, 3, 1, 0, 4, 2, 0
    TB    dark_prismarine, 3, 1, 7, 4, 2, 7
    TIF   3, 1, 1
    TW    3, 1, 0, 4, 2, 0
    TIF   2, 1, 1
    TW    3, 1, 7, 4, 2, 7
    TIF   4, 1, 1
    TW    0, 1, 3, 0, 2, 4
    TIF   5, 1, 1
    TW    7, 1, 3, 7, 2, 4
    TIF   33, 1, 3
    TB    prismarine_bricks, 3, 1, 3, 4, 1, 4
    TB    prismarine, 3, 2, 3, 4, 2, 4
    TB    prismarine_bricks, 3, 3, 3, 4, 3, 4
    TEND
pt_mo_simpletop:
    TIF   32, 1, 11
    TIF   0, 1, 8
    TB    prismarine, 0, 0, 0, 2, 0, 7
    TB    prismarine, 5, 0, 0, 7, 0, 7
    TB    prismarine, 3, 0, 0, 4, 0, 2
    TB    prismarine, 3, 0, 5, 4, 0, 7
    TB    prismarine_bricks, 3, 0, 2, 4, 0, 2
    TB    prismarine_bricks, 3, 0, 5, 4, 0, 5
    TB    prismarine_bricks, 2, 0, 3, 2, 0, 4
    TB    prismarine_bricks, 5, 0, 3, 5, 0, 4
    TIF   0, 0, 1
    TB    prismarine, 0, 0, 0, 7, 0, 7
    TIF   6, 1, 1
    TO    prismarine, 1, 4, 1, 6, 4, 6
    TCALL sponge
    TB    prismarine_bricks, 0, 1, 0, 0, 1, 7
    TB    prismarine_bricks, 7, 1, 0, 7, 1, 7
    TB    prismarine_bricks, 1, 1, 0, 6, 1, 0
    TB    prismarine_bricks, 1, 1, 7, 6, 1, 7
    TB    dark_prismarine, 0, 2, 0, 0, 2, 7
    TB    dark_prismarine, 7, 2, 0, 7, 2, 7
    TB    dark_prismarine, 1, 2, 0, 6, 2, 0
    TB    dark_prismarine, 1, 2, 7, 6, 2, 7
    TB    prismarine_bricks, 0, 3, 0, 0, 3, 7
    TB    prismarine_bricks, 7, 3, 0, 7, 3, 7
    TB    prismarine_bricks, 1, 3, 0, 6, 3, 0
    TB    prismarine_bricks, 1, 3, 7, 6, 3, 7
    TB    dark_prismarine, 0, 1, 3, 0, 2, 4
    TB    dark_prismarine, 7, 1, 3, 7, 2, 4
    TB    dark_prismarine, 3, 1, 0, 4, 2, 0
    TB    dark_prismarine, 3, 1, 7, 4, 2, 7
    TIF   3, 1, 1
    TW    3, 1, 0, 4, 2, 0
    TEND
pt_mo_wing0:
    TB    prismarine_bricks, 10, 3, 20, 12, 3, 20
    TB    prismarine_bricks, 9, 2, 19, 13, 2, 20
    TB    prismarine_bricks, 8, 1, 18, 14, 1, 20
    TB    prismarine_bricks, 7, 0, 6, 15, 0, 20
    TB    prismarine_bricks, 6, 0, 6, 6, 3, 20
    TB    prismarine_bricks, 16, 0, 6, 16, 3, 20
    TB    prismarine_bricks, 7, 1, 7, 7, 1, 20
    TB    prismarine_bricks, 15, 1, 7, 15, 1, 20
    TB    prismarine_bricks, 7, 1, 6, 9, 3, 6
    TB    prismarine_bricks, 13, 1, 6, 15, 3, 6
    TB    prismarine_bricks, 8, 1, 7, 9, 1, 7
    TB    prismarine_bricks, 13, 1, 7, 14, 1, 7
    TB    prismarine_bricks, 9, 0, 5, 13, 0, 5
    TB    dark_prismarine, 10, 0, 7, 12, 0, 7
    TB    dark_prismarine, 8, 0, 10, 8, 0, 12
    TB    dark_prismarine, 14, 0, 10, 14, 0, 12
    TP    sea_lantern, 6, 3, 18
    TP    sea_lantern, 16, 3, 18
    TP    sea_lantern, 6, 3, 15
    TP    sea_lantern, 16, 3, 15
    TP    sea_lantern, 6, 3, 12
    TP    sea_lantern, 16, 3, 12
    TP    sea_lantern, 6, 3, 9
    TP    sea_lantern, 16, 3, 9
    TP    sea_lantern, 10, 0, 10
    TP    sea_lantern, 12, 0, 10
    TP    sea_lantern, 10, 0, 12
    TP    sea_lantern, 12, 0, 12
    TP    sea_lantern, 8, 3, 6
    TP    sea_lantern, 14, 3, 6
    TP    prismarine_bricks, 4, 2, 4
    TP    sea_lantern, 4, 1, 4
    TP    prismarine_bricks, 4, 0, 4
    TP    prismarine_bricks, 18, 2, 4
    TP    sea_lantern, 18, 1, 4
    TP    prismarine_bricks, 18, 0, 4
    TP    prismarine_bricks, 4, 2, 18
    TP    sea_lantern, 4, 1, 18
    TP    prismarine_bricks, 4, 0, 18
    TP    prismarine_bricks, 18, 2, 18
    TP    sea_lantern, 18, 1, 18
    TP    prismarine_bricks, 18, 0, 18
    TP    prismarine_bricks, 9, 7, 20
    TP    prismarine_bricks, 13, 7, 20
    TB    prismarine_bricks, 6, 0, 21, 7, 4, 21
    TB    prismarine_bricks, 15, 0, 21, 16, 4, 21
    TCALL elder, 11, 2, 16
    TEND
pt_mo_wing1:
    TB    prismarine_bricks, 9, 3, 18, 13, 3, 20
    TB    prismarine_bricks, 9, 0, 18, 9, 2, 18
    TB    prismarine_bricks, 13, 0, 18, 13, 2, 18
    TP    prismarine_bricks, 9, 6, 20
    TP    sea_lantern, 9, 5, 20
    TP    prismarine_bricks, 9, 4, 20
    TP    prismarine_bricks, 13, 6, 20
    TP    sea_lantern, 13, 5, 20
    TP    prismarine_bricks, 13, 4, 20
    TB    prismarine_bricks, 7, 3, 7, 15, 3, 14
    TB    prismarine_bricks, 10, 0, 10, 10, 6, 10
    TB    prismarine_bricks, 10, 0, 12, 10, 6, 12
    TP    sea_lantern, 10, 0, 10
    TP    sea_lantern, 10, 0, 12
    TP    sea_lantern, 10, 4, 10
    TP    sea_lantern, 10, 4, 12
    TB    prismarine_bricks, 12, 0, 10, 12, 6, 10
    TB    prismarine_bricks, 12, 0, 12, 12, 6, 12
    TP    sea_lantern, 12, 0, 10
    TP    sea_lantern, 12, 0, 12
    TP    sea_lantern, 12, 4, 10
    TP    sea_lantern, 12, 4, 12
    TB    prismarine_bricks, 8, 0, 7, 8, 2, 7
    TB    prismarine_bricks, 8, 0, 14, 8, 2, 14
    TB    prismarine_bricks, 14, 0, 7, 14, 2, 7
    TB    prismarine_bricks, 14, 0, 14, 14, 2, 14
    TB    dark_prismarine, 8, 3, 8, 8, 3, 13
    TB    dark_prismarine, 14, 3, 8, 14, 3, 13
    TCALL elder, 11, 5, 13
    TEND
.text
