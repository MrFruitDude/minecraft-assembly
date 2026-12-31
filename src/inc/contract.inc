; Generated once from the design, then hand-maintained. The single source of truth for layouts and ids.
; Every offset is STRUCT_FIELD, every size STRUCT_SIZE. Do not redefine these in a module.
.ifndef CONTRACT_INC
.set CONTRACT_INC, 1

; World shape
.set MIN_Y, -64
.set WORLD_H, 384
.set MAX_Y, 320
.set SEA_LEVEL, 63
.set NSECT, 24
.set MAP_DIM, 64   ; _world_chunks is MAP_DIM*MAP_DIM pointers, slot ((cz&63)<<6)|(cx&63): the first chunk there, the others by CH_CHAIN

; Faces, in Horizon's Direction order
.set FACE_DOWN, 0
.set FACE_UP, 1
.set FACE_NORTH, 2
.set FACE_SOUTH, 3
.set FACE_WEST, 4
.set FACE_EAST, 5
; normals: down 0,-1,0  up 0,1,0  north 0,0,-1  south 0,0,1  west -1,0,0  east 1,0,0

; The 50 blocks of the first version. Worlds, chunks and every call hold vanilla's global block states
; (u16). These small ids are only a private index: of the built-in shapes and tiles (_block_props), of
; the generator's working bytes, of the picker, and of script commands. _old_state turns one into a
; state, byte FS_OLD of _st_fast turns a state into one.
.set OB_AIR, 0
.set OB_STONE, 1
.set OB_GRASS_BLOCK, 2
.set OB_DIRT, 3
.set OB_COBBLESTONE, 4
.set OB_OAK_PLANKS, 5
.set OB_BEDROCK, 6
.set OB_WATER, 7
.set OB_SAND, 8
.set OB_GRAVEL, 9
.set OB_OAK_LOG, 10
.set OB_OAK_LEAVES, 11
.set OB_GLASS, 12
.set OB_COAL_ORE, 13
.set OB_IRON_ORE, 14
.set OB_GOLD_ORE, 15
.set OB_DIAMOND_ORE, 16
.set OB_REDSTONE_ORE, 17
.set OB_LAPIS_ORE, 18
.set OB_SANDSTONE, 19
.set OB_SNOW_BLOCK, 20
.set OB_ICE, 21
.set OB_CLAY, 22
.set OB_DEEPSLATE, 23
.set OB_LAVA, 24
.set OB_BRICKS, 25
.set OB_STONE_BRICKS, 26
.set OB_TORCH, 27
.set OB_SHORT_GRASS, 28
.set OB_DANDELION, 29
.set OB_POPPY, 30
.set OB_CACTUS, 31
.set OB_OAK_SLAB, 32
.set OB_GLOWSTONE, 33
.set OB_CRAFTING_TABLE, 34
.set OB_WHITE_WOOL, 35
.set OB_RED_WOOL, 36
.set OB_BLUE_WOOL, 37
.set OB_GREEN_WOOL, 38
.set OB_YELLOW_WOOL, 39
.set OB_BIRCH_LOG, 40
.set OB_BIRCH_LEAVES, 41
.set OB_SPRUCE_LOG, 42
.set OB_SPRUCE_LEAVES, 43
.set OB_SNOWY_GRASS, 44
.set OB_SNOW, 45
.set OB_OBSIDIAN, 46
.set OB_BOOKSHELF, 47
.set OB_COPPER_ORE, 48
.set OB_PUMPKIN, 49
.set NUM_OLD, 50

; _st_fast: pointer to one u32 per state, for loops over many cells
.set FS_LIGHT, 0        ; emission << 4 | dampening
.set FS_OLD, 1          ; OB_* of the block, 255 if it is none of them
.set FS_ATTR, 2         ; MA_*
.set FS_RENDER, 3       ; RID_*, or the OB_* whose built-in shape draws it
.set RID_NONE, 0
.set RID_MODEL, 254     ; the function given to _mesh_set_models
.set RID_MODEL_WET, 253 ; the same, with water in the block
.set MA_OPAQUE, 1       ; solid render: hides neighbour faces
.set MA_DARK, 2         ; getShadeBrightness 0.2
.set MA_BOTTOM, 4       ; not a cube, but covers the whole face of the opaque block below it
.set MA_CLEAR, 8        ; see-through cube (glass, ice, leaves)
.set MA_SELF, 16        ; no faces between two of the same block
.set MA_COVER8, 32      ; covers the lower half of a side
.set MA_COVER2, 64      ; covers the lowest 2/16 of a side
.set MA_SHAPED, 128     ; its shape blocks light on some sides
.set BOX_MAX, 32        ; most boxes in one shape; _blocks_init checks it


; Texture tiles (16x16 RGBA8 array layers)
.set T_STONE, 0
.set T_DIRT, 1
.set T_GRASS_TOP, 2
.set T_GRASS_SIDE, 3
.set T_COBBLESTONE, 4
.set T_OAK_PLANKS, 5
.set T_BEDROCK, 6
.set T_WATER, 7
.set T_SAND, 8
.set T_GRAVEL, 9
.set T_OAK_LOG_SIDE, 10
.set T_OAK_LOG_TOP, 11
.set T_OAK_LEAVES, 12
.set T_GLASS, 13
.set T_COAL_ORE, 14
.set T_IRON_ORE, 15
.set T_GOLD_ORE, 16
.set T_DIAMOND_ORE, 17
.set T_REDSTONE_ORE, 18
.set T_LAPIS_ORE, 19
.set T_SANDSTONE_SIDE, 20
.set T_SANDSTONE_TOP, 21
.set T_SANDSTONE_BOTTOM, 22
.set T_SNOW, 23
.set T_ICE, 24
.set T_CLAY, 25
.set T_DEEPSLATE_SIDE, 26
.set T_DEEPSLATE_TOP, 27
.set T_LAVA, 28
.set T_BRICKS, 29
.set T_STONE_BRICKS, 30
.set T_TORCH, 31
.set T_SHORT_GRASS, 32
.set T_DANDELION, 33
.set T_POPPY, 34
.set T_CACTUS_SIDE, 35
.set T_CACTUS_TOP, 36
.set T_CACTUS_BOTTOM, 37
.set T_SLAB_SIDE, 38
.set T_GLOWSTONE, 39
.set T_CRAFTING_TOP, 40
.set T_CRAFTING_SIDE, 41
.set T_CRAFTING_FRONT, 42
.set T_WHITE_WOOL, 43
.set T_RED_WOOL, 44
.set T_BLUE_WOOL, 45
.set T_GREEN_WOOL, 46
.set T_YELLOW_WOOL, 47
.set T_BIRCH_LOG_SIDE, 48
.set T_BIRCH_LOG_TOP, 49
.set T_BIRCH_LEAVES, 50
.set T_SPRUCE_LOG_SIDE, 51
.set T_SPRUCE_LOG_TOP, 52
.set T_SPRUCE_LEAVES, 53
.set T_SNOWY_GRASS_SIDE, 54
.set T_OBSIDIAN, 55
.set T_BOOKSHELF, 56
.set T_COPPER_ORE, 57
.set T_PUMPKIN_SIDE, 58
.set T_PUMPKIN_TOP, 59
.set T_PUMPKIN_FACE, 60
.set T_BREAK_0, 61
.set T_BREAK_1, 62
.set T_BREAK_2, 63
.set T_BREAK_3, 64
.set T_BREAK_4, 65
.set T_BREAK_5, 66
.set T_BREAK_6, 67
.set T_BREAK_7, 68
.set T_BREAK_8, 69
.set T_BREAK_9, 70
.set T_PIG_SKIN, 71
.set T_PIG_FACE, 72
.set T_SHEEP_WOOL, 73
.set T_SHEEP_FACE, 74
.set T_HOOF, 75
.set T_SUN, 76
.set T_MOON, 77
.set T_CLOUD, 78
.set T_HEART, 79
.set T_HEART_EMPTY, 80
.set NUM_TILES, 81
.set HL_FONT, 0x10000   ; sample the font texture
.set HL_SOLID, 0x20000  ; plain color
.set HL_GUI, 0x40000    ; the GUI atlas; HV_U and HV_V are its texels
.set HL_INVERT, 0x80000 ; with HL_GUI: inverts what is below (crosshair). With HL_SOLID: selected text
.set HL_GLINT, 0x100000 ; with HL_GUI: enchantment glint, HV_COLOR = offset0 | offset1 << 12 | strength << 24

; Block flags (BP_FLAGS)
.set BF_SOLID, 1   ; collides
.set BF_OPAQUE, 2   ; full opaque cube, hides neighbour faces
.set BF_LIQUID, 4   ; 
.set BF_REPLACEABLE, 8   ; placing a block here overwrites it
.set BF_SELECTABLE, 16   ; the crosshair can hit it
.set BF_SUPPORT, 32   ; breaks when the block below goes
.set BF_SAMECULL, 64   ; faces between two of this block are hidden (glass, water, ice)

; Block shapes (BP_SHAPE)
.set SH_NONE, 0
.set SH_CUBE, 1
.set SH_CROSS, 2
.set SH_SLAB, 3
.set SH_TORCH, 4
.set SH_LIQUID, 5
.set SH_CACTUS, 6
.set SH_SNOW, 7
; Render layers (BP_LAYER)
.set RL_OPAQUE, 0
.set RL_CUTOUT, 1   ; alpha-tested, same buffer as opaque
.set RL_TRANS, 2    ; blended, separate buffer
; Tints (BP_TINT, BQ_TINT)
.set TINT_NONE, 0
.set TINT_GRASS, 1
.set TINT_FOLIAGE, 2
.set TINT_WATER, 3
.set TINT_BIRCH, 4
.set TINT_SPRUCE, 5
.set TINT_DRYFOLIAGE, 6
.set TINT_STEM_ATT, 7
.set TINT_LILYPAD, 8
.set TINT_REDSTONE, 16  ; + power
.set TINT_STEM, 32      ; + age
; MV_FLAGS
.set MVF_WAVE_WATER, 1
.set MVF_WAVE_PLANT, 2
.set MVF_EMISSIVE, 4
.set MVF_CUTOUT, 8
.set MVF_FINE_UV, 16     ; MV_U and MV_V in 1/8 texel, else whole texels
.set MVF_FLUID, 32       ; water and lava: their sides take the shade of a top as well
; Biomes (CH_BIOME)
.set BIOME_OCEAN, 0
.set BIOME_BEACH, 1
.set BIOME_PLAINS, 2
.set BIOME_FOREST, 3
.set BIOME_BIRCH_FOREST, 4
.set BIOME_TAIGA, 5
.set BIOME_DESERT, 6
.set BIOME_SNOWY, 7
.set BIOME_MOUNTAINS, 8
.set BIOME_SWAMP, 9
; Chunk states (CH_STATE)
.set CS_NEW, 0
.set CS_GENERATING, 1
.set CS_GENERATED, 2
.set CS_LIGHTING, 3
.set CS_LIT, 4
; Player flags (PL_FLAGS)
.set PF_GROUND, 1
.set PF_FLY, 2
.set PF_SPRINT, 4
.set PF_SNEAK, 8
.set PF_INWATER, 16
.set PF_HCOLLIDE, 32
.set PF_EYEWATER, 64
.set PF_INLAVA, 128
.set PF_LOW, 1 << 25                ; player.s: swimming or crawling, the box is 0.6 high and the eyes 0.4 (_player_height)
.set PF_SWIM, 1 << 26               ; player.s: Entity.isSwimming
.set PF_GLIDE, 1 << 27              ; player.s: gliding with an elytra (shared flag 7)
.set PF_CLIMB, 1 << 21              ; player.s: on a ladder, vine ... in the last tick: its fall began anew
; Player input bits (PL_INPUT)
.set IN_FWD, 1
.set IN_BACK, 2
.set IN_LEFT, 4
.set IN_RIGHT, 8
.set IN_JUMP, 16
.set IN_SNEAK, 32
.set IN_SPRINT, 64
; PL_MODE
.set GM_SURVIVAL, 0
.set GM_CREATIVE, 1
.set GM_ADVENTURE, 2
.set GM_SPECTATOR, 3

; Sounds
.set SND_NONE, 0
.set SND_DIG_STONE, 1
.set SND_DIG_DIRT, 2
.set SND_DIG_GRASS, 3
.set SND_DIG_SAND, 4
.set SND_DIG_WOOD, 5
.set SND_DIG_GLASS, 6
.set SND_DIG_WOOL, 7
.set SND_PLACE, 8
.set SND_STEP_STONE, 9
.set SND_STEP_GRASS, 10
.set SND_STEP_SAND, 11
.set SND_STEP_WOOD, 12
.set SND_SPLASH, 13
.set SND_HURT, 14
.set SND_PIG, 15
.set SND_SHEEP, 16
.set SND_CLICK, 17
.set NUM_SOUNDS, 18

; XR: Xoroshiro128++ state
.set XR_LO, 0
.set XR_HI, 8
.set XR_G, 16
.set XR_HASG, 24
.set XR_SIZE, 32

; LR: Java LegacyRandom state (48 bits)
.set LR_STATE, 0
.set LR_G, 16
.set LR_HASG, 24
.set LR_SIZE, 32

; PN: Perlin/simplex table: 3 doubles, then perm[256] with perm[256]=perm[0]
.set PN_OX, 0
.set PN_OY, 8
.set PN_OZ, 16
.set PN_PERM, 24
.set PN_SIZE, 288

; NL: one NormalNoise layer
.set NL_FREQ, 0
.set NL_AMP, 8
.set NL_PERLIN, 16
.set NL_SIZE, 304

; NN: NormalNoise: count, then up to 32 layers in Horizon's order (a0,b0,a1,b1,...)
.set NN_COUNT, 0
.set NN_LAYERS, 16
.set NN_SIZE, 9744

; BP: _block_props[OB_*]: built-in shape and tiles, plus the flags the generator uses. LIGHT, OPACITY, HARD and
; FRICTION are only compared with the pack by t_blocks.s; the game reads ST records (_st_rec, STATEREC).
.set BP_FLAGS, 0
.set BP_SHAPE, 4
.set BP_LIGHT, 5
.set BP_OPACITY, 6
.set BP_LAYER, 7
.set BP_TEX, 8
.set BP_TINT, 14
.set BP_HEIGHT, 15
.set BP_HARD, 16
.set BP_FRICTION, 20
.set BP_NAME, 24
.set BP_SIZE, 32

; CH: chunk column. Index ((y-LVL_MINY)<<8)|(z<<4)|x: blocks u16 states, light u8 sky<<4|block.
; CH_LVL, CH_BE, CH_BTICKS and CH_FTICKS belong to level.s.
; CH_SIDE and CH_SNAP are blocks {u64 length, bytes}: a whole root compound with block_entities, block_ticks
; and fluid_ticks, and PostProcessing as in the file. The first comes from the loading job and waits for _save_adopt, the second was made by
; _save_snapshot for the save that runs. CH_KEPT: block entities that nobody can read (KE).
.set CH_X, 0
.set CH_Z, 4
.set CH_STATE, 8
.set CH_PINS, 12
.set CH_DIRTY, 16
.set CH_LDIRTY, 20
.set CH_MODIFIED, 24
.set CH_MAXY, 28
.set CH_HEIGHT, 32
.set CH_BIOME, 544
.set CH_MESH, 800
.set CH_LVL, 1568       ; LVL*
.set CH_BE, 1576        ; first block entity, linked by BE_NEXT
.set CH_BTICKS, 1584    ; scheduled block ticks
.set CH_FTICKS, 1592    ; scheduled fluid ticks
.set CH_SIDE, 1600
.set CH_KEPT, 1608
.set CH_SNAP, 1616
.set CH_BIOMES, 1624    ; the biomes it was loaded with, packed: _save_biome reads them. 0 = none
.set CH_POI, 1632       ; u32: the chunk's list of villager sites is up to date (vilbrain.s). 0 in a new one
.set CH_DIM, 1636       ; u32 the dimension it belongs to, from its level when it is made (_lvl_chunk_new). Never changes: save.s compares it
.set CH_POST, 1640      ; the blocks the generator marked, until they are handled (postgen.s). 0 = none
.set CH_LFLAGS, 1648    ; u32 LVL_FLAGS of its level: what jobs know of it, as _lvl_main may be another one meanwhile (_lvl_chunk_new, stream.s)
.set CH_CHAIN, 1656       ; another chunk in the same slot of the map, whose place is a multiple of MAP_DIM chunks away, or 0 (nearly always). Main thread
.set CH_BLOCKS, 1664
.set CH_LIGHT, 198272
.set CH_SIZE, 296576
.set CH_MAPPED, 1652    ; u32 address >> 14 of a chunk made of its own pages (_lvl_chunk_new). Anything else, also in a copy: it is not
.set CH_PAGE, 16384
.set CH_MAPSIZE, 19*CH_PAGE     ; CH_SIZE in whole pages. Pages 1 to 11 hold only blocks, 13 to 18 only light
.set CH_COPIES, 8       ; sets of shared pages, a power of two: the system walks all users of a page when one goes (_chunk_free)
.if CH_MAPSIZE < CH_SIZE || CH_MAPSIZE - CH_SIZE >= CH_PAGE
    .error "CH_MAPSIZE does not fit CH_SIZE"
.endif

; KE: a block entity as it was loaded, saved again as long as its block is there
.set KE_NEXT, 0
.set KE_X, 8            ; i32 x, y, z
.set KE_Y, 12
.set KE_Z, 16
.set KE_BLOCK, 20       ; u32 block id
.set KE_LEN, 24         ; u64
.set KE_DATA, 32        ; the payload of its compound

; TICK: a scheduled tick as _lvl_ticks lists it
.set TICK_X, 0          ; i32 x, y, z
.set TICK_Y, 4
.set TICK_Z, 8
.set TICK_KIND, 12      ; block id, or 1 water, 2 lava
.set TICK_DELAY, 16     ; i32 game ticks from now
.set TICK_PRIO, 20      ; i32 -3..3
.set TICK_SIZE, 24

; Marks a chunk as changed in what is saved but not drawn. Clobbers w\t.
.macro CH_TOUCH c, t
    ldr w\t, [x\c, #CH_MODIFIED]
    cbnz w\t, 77f
    mov w\t, #2                      ; 1 would make stream.s mesh the chunk and its neighbours again
    str w\t, [x\c, #CH_MODIFIED]
77:
.endm

; w\o = the set of shared pages of the chunk at w\x, w\z: neighbours differ, all sets are used equally. \o may be \x, not \z.
.macro CH_COPY o, x, z
    add w\o, w\x, w\z
    add w\o, w\o, w\z, lsl #1
    and w\o, w\o, #(CH_COPIES-1)
.endm

; Flags eq when chunk x\c is made of its own pages. Clobbers w\t, x\u.
.macro CH_ISMAPPED c, t, u
    ldr w\t, [x\c, #CH_MAPPED]
    lsr x\u, x\c, #14
    cmp w\t, w\u
    ubfx x\u, x\c, #0, #14
    ccmp x\u, #0, #0, eq
.endm

; MH: mesh handles of one section, CH_MESH + section*MH_SIZE
.set MH_OBUF, 0
.set MH_OQUADS, 8
.set MH_TBUF, 16
.set MH_TQUADS, 24
.set MH_SIZE, 32

; MV: terrain vertex. x,y,z are i16 in 1/256 block, relative to the section origin
.set MV_X, 0
.set MV_Y, 2
.set MV_Z, 4
.set MV_FACE, 6
.set MV_AO, 7
.set MV_U, 8
.set MV_V, 9
.set MV_LAYER, 10
.set MV_SKY, 12
.set MV_BLK, 13
.set MV_TINT, 14        ; vertices 0, 1, 2 of a quad: its red, green, blue. Vertex 3: 255
.set MV_FLAGS, 15
.set MV_SIZE, 16

; MO: _mesh_section result. Buffers come from malloc, 4 MV per quad, NULL when empty
.set MO_OBUF, 0
.set MO_OQUADS, 8
.set MO_TBUF, 16
.set MO_TQUADS, 24
.set MO_SIZE, 32

; MQ, BQ: quads of a block model, see docs/PARITY-mesh.md
.set MQ_RUNS, 0         ; u32
.set MQ_FLAGS, 4        ; u32 0
.set MQ_OFF, 8          ; i16[3]
.set MQ_RUN0, 16        ; {const BQ *quads, u64 count}[MQ_MAXRUN]
.set MQ_MAXRUN, 16
.set MQ_SIZE, 272
.set BQ_POS, 0          ; i16[4][3]
.set BQ_UV, 24          ; u8[4][2] in 1/8 texel
.set BQ_FACE, 32        ; u8
.set BQ_CULL, 33        ; u8 or 255
.set BQ_LAYER, 34       ; u8 RL_*
.set BQ_TINT, 35        ; u8 TINT_*
.set BQ_TILE, 36        ; u16
.set BQ_FLAGS, 38       ; u8 BQF_*
.set BQ_EMIT, 39        ; u8
.set BQ_SIZE, 48
.set BQF_SHADE, 1
.set BQF_AO, 2
.set BQF_EDGE, 4
; bits 5-7: FACE_* to shade with when BQF_SHADE is set
.set MESH_MAXQ, 128     ; quads of one block in one buffer

; EV: entity vertex, 4 per quad, camera-relative floats
.set EV_X, 0
.set EV_Y, 4
.set EV_Z, 8
.set EV_U, 12
.set EV_V, 16
.set EV_LAYER, 20
.set EV_COLOR, 24
.set EV_LIGHT, 28
.set EV_SIZE, 32

; LV: line vertex (block outline), camera-relative floats
.set LV_X, 0
.set LV_Y, 4
.set LV_Z, 8
.set LV_COLOR, 12
.set LV_SIZE, 16

; HV: HUD vertex, 4 per quad, x,y in drawable pixels from the top left. layer: tile id, HL_FONT or HL_SOLID
.set HV_X, 0
.set HV_Y, 4
.set HV_U, 8
.set HV_V, 12
.set HV_COLOR, 16
.set HV_LAYER, 20
.set HV_SIZE, 24

; DR: draw record: section origin relative to the camera
.set DR_X, 0
.set DR_Y, 4
.set DR_Z, 8
.set DR_QUADS, 12
.set DR_BUF, 16
.set DR_SIZE, 32

; FP: per-frame parameters for _gfx_frame
.set FP_VIEWPROJ, 0
.set FP_INVVP, 64
.set FP_FOG, 128
.set FP_SKYTOP, 144
.set FP_SUNDIR, 160
.set FP_DAY, 176
.set FP_TIME, 180
.set FP_FOGSTART, 184
.set FP_FOGEND, 188
.set FP_CAMX, 192
.set FP_CAMY, 200
.set FP_CAMZ, 208
.set FP_DRAWS, 224
.set FP_NDRAWS, 232
.set FP_TDRAWS, 240
.set FP_NTDRAWS, 248
.set FP_ENT, 256
.set FP_ENTQUADS, 264
.set FP_LINES, 272
.set FP_NLINES, 280
.set FP_HUD, 288
.set FP_HUDQUADS, 296
.set FP_HANDVP, 320     ; f32[16] view-projection of the first-person hands (_entm_hand_view)
.set FP_HAND, 384       ; EV* their quads (_entm_build_hand)
.set FP_HANDQUADS, 392  ; u32, 0 = none
.set FP_FLAT, 400       ; EV* shadows and names of sneaking players: depth test, no depth write (_entm_frame_end)
.set FP_FLATQUADS, 408  ; u32
.set FP_TAGS, 416       ; EV* names through walls: no depth test
.set FP_TAGQUADS, 424   ; u32
.set FP_GLINT, 428      ; u32 how far the enchantment glint has moved, 0..329999, | its strength << 24 (_entm_frame_end)
.set FP_PARTS, 432      ; PQ* particles (_pt_quads): those before the water, then those after it
.set FP_PARTQUADS, 440  ; u32 before
.set FP_GLASSQUADS, 444 ; u32 after
.set FP_SKY, 448        ; SK* of sky.inc (_sky_frame): light map, fog and sky. NULL: full light, FP_FOG from FP_FOGSTART to FP_FOGEND
.set FP_CLOUD, 456       ; CD* of sky.inc (clouds.s, set by _sky_frame), NULL: no clouds
.set FP_GLOW, 464       ; EV* silhouettes of what glows, each in its outline's colour (_entm_frame_end)
.set FP_GLOWQUADS, 472  ; u32, 0 = none
.set FP_MASKQUADS, 476  ; u32
.set FP_MASK, 480       ; EV* what keeps the water out of boats: depth only, before the water (_entm_frame_end)
.set FP_BOLTQUADS, 496  ; u32
.set FP_SWIRLQUADS, 300 ; u32
.set FP_SWIRL, 304       ; EV* the shells of charged creepers and weak withers: added to the picture, no depth write (_entm_frame_end)
.set FP_BOLTS, 488      ; f32[3] corners of lightning bolts, seen from the camera, four a quad (lightning.s)
.set FP_WXQUADS, 500    ; u32
.set FP_WX, 504         ; WQ* columns of rain and snow (_wx_quads)
.set FP_BEAMS, 512       ; Beam* of beams.inc: beacon and gateway beams (_beam_frame)
.set FP_PORTALS, 520     ; Portal* of beams.inc: surfaces of End portals and gateways
.set FP_NBEAM, 528       ; u32
.set FP_NPORTAL, 532     ; u32
.set FP_RAYS, 536        ; EV* the rays of a dying dragon: added to the picture, with depth write (_entm_frame_end)
.set FP_RAYQUADS, 412    ; u32
.set FP_SIZE, 544

; PL: player. pos, vel, prev f64; yaw, pitch, eye, eyeprev, fall, health, bob, bobprev f32; flags, input, slot, mode u32; hotbar 9 u16 states.
; PLHEIGHT s7, x9: s7 = the height of the player's body in x9, by its pose (1.8, 1.5 crouching, 0.6 lying). player.s
; _player_height as a macro. Clobbers w16, w17, keeps the condition flags.
.macro PLHEIGHT s, pl
    ldr w17, [\pl, #PL_FLAGS]
    movz w16, #0x6666
    movk w16, #0x3fe6, lsl #16
    tbz w17, #3, 7701f              ; PF_SNEAK
    movz w16, #0x3fc0, lsl #16
7701: tbz w17, #25, 7702f           ; PF_LOW
    movz w16, #0x999a
    movk w16, #0x3f19, lsl #16
7702: fmov \s, w16
.endm
; PL_FLAGS bits 16-31 belong to player.s, so change flags by read-modify-write
.set PL_POS, 0
.set PL_VEL, 24
.set PL_PREV, 48
.set PL_YAW, 72
.set PL_PITCH, 76
.set PL_FLAGS, 80
.set PL_INPUT, 84
.set PL_EYE, 88
.set PL_EYEPREV, 92
.set PL_FALL, 96
.set PL_HEALTH, 100
.set PL_SLOT, 104
.set PL_MODE, 108
.set PL_HOTBAR, 112
.set PL_BOB, 132
.set PL_BOBPREV, 136
.set PL_POSE, 140       ; u8 Pose.id: 0 standing, 1 gliding, 3 swimming or crawling, 4 spinning, 5 crouching
.set PL_GLIDEBITS, 141  ; u8 player.s: bit 1 this tick's glide keeps the fall distance at 1
.set PL_GLIDETICKS, 142 ; u16 fallFlyTicks
.set PL_SIZE, 144

; HT: raycast hit
.set HT_X, 0
.set HT_Y, 4
.set HT_Z, 8
.set HT_FACE, 12
.set HT_POINT, 16
.set HT_SIZE, 40

; IS: input snapshot. keys/pressed are 256-bit masks by macOS virtual key code
.set IS_KEYS, 0
.set IS_PRESSED, 32
.set IS_MDX, 64
.set IS_MDY, 68
.set IS_SCROLL, 72
.set IS_BUTTONS, 76
.set IS_BPRESSED, 80
.set IS_WIDTH, 84
.set IS_HEIGHT, 88
.set IS_CLOSED, 92
.set IS_FOCUS, 96
.set IS_SCALE, 100
.set IS_RESIZED, 104
.set IS_MX, 108   ; f32 mouse position in drawable pixels, valid while not grabbed
.set IS_MY, 112
.set IS_SIZE, 128

; IE: one input event, from _win_event
.set IE_TYPE, 0         ; u32
.set IE_CODE, 4         ; u32 virtual key code, code point or button (0 left 1 right 2 middle ..)
.set IE_MODS, 8         ; u32 IM_*
.set IE_X, 12           ; i32 mouse position in drawable pixels
.set IE_Y, 16
.set IE_LINES, 20       ; f32 wheel lines, up is positive
.set IE_SIZE, 24
.set IE_KEY, 1          ; types: key down, Shift and its like too
.set IE_REPEAT, 2       ; key down again while held
.set IE_UP, 3
.set IE_CHAR, 4         ; a typed character, right after its key
.set IE_DOWN, 5         ; mouse button
.set IE_RELEASE, 6
.set IE_SCROLL, 7
.set IM_SHIFT, 1
.set IM_CMD, 2          ; Command or Control

; JB: finished job, from _jobs_poll
.set JB_FN, 0
.set JB_A0, 8
.set JB_A1, 16
.set JB_TAG, 24
.set JB_RESULT, 32
.set JB_DIM, 40          ; u32 the dimension it was submitted in; the worker's while it runs (_dim_here)
.set JB_SIZE, 48

; LD: level data in level.dat
.set LD_SEED, 0
.set LD_TIME, 8
.set LD_PLAYER, 16
.set LD_SIZE, 192       ; LD_PLAYER + PL_SIZE and room

; WS: the world's own state beside LD, in _save_ws. Main thread. _save_init sets the defaults (normal, no spawn, else 0),
; _save_load_level and _ws_load fill it, _save_level and _ws_save write it.
.set WS_DAYTIME, 0      ; i64 the overworld's clock, apart from LD_TIME
.set WS_CLEAR, 8        ; i32 ticks of ordered clear weather left
.set WS_RAINTIME, 12    ; i32 ticks until rain starts or ends
.set WS_THUNDERTIME, 16 ; i32
.set WS_RAINING, 20     ; u32 0 or 1
.set WS_THUNDERING, 24  ; u32
.set WS_DIFFICULTY, 28  ; u32 as LVL_DIFFICULTY
.set WS_HARDCORE, 32    ; u32 0 or 1
.set WS_LOCKED, 36      ; u32: the difficulty is locked
.set WS_COMMANDS, 40    ; u32: cheats allowed
.set WS_HASSPAWN, 44    ; u32: WS_SPAWN is set
.set WS_SPAWN, 48       ; i32[3] block of the world spawn
.set WS_SPAWNROT, 60    ; f32[2] yaw, pitch
.set WS_SIZE, 72

; SP: the folders of a world for _save_path (save.s)
.set SP_ROOT, 0         ; the world's own folder: level.dat, session.lock
.set SP_DIM, 1          ; the folder of the dimension of _save_dim, which has the next three
.set SP_REGION, 2
.set SP_ENTITIES, 3
.set SP_ASM, 4          ; asm_chunks, only ours
.set SP_PLAYERS, 5      ; <uuid>.dat
.set SP_DATA, 6         ; data/minecraft
.set SP_DIMDATA, 7      ; data/minecraft of that dimension
.set SP_COUNT, 8

; HS: HUD state for _hud_build. HOVER is written by it: the OB_* under the mouse in the open picker, else -1
.set HS_OPEN, 0
.set HS_DEBUG, 4
.set HS_MX, 8
.set HS_MY, 12
.set HS_FPS, 16
.set HS_HITID, 20
.set HS_STATS, 24
.set HS_SEED, 40
.set HS_NAMETIMER, 48
.set HS_HOVER, 52
.set HS_LIGHT, 56
.set HS_BIOME, 60
.set HS_SIZE, 64

; AS: sign-in state for the gate screen, copied out by _auth_state
.set AS_STATE, 0        ; u32 AST_*
.set AS_PHASE, 4        ; u32 0 idle, 1 reading saved sign-in, 2 Microsoft, 3 Xbox Live, 4 Minecraft, 5 ownership, 6 profile, 7 saving
.set AS_EXPIRES, 8      ; u64 unix time the code expires
.set AS_NAME, 16        ; char[32] player name
.set AS_CODE, 48        ; char[32] code to type
.set AS_URI, 80         ; char[176] where to type it
.set AS_MESSAGE, 256    ; char[256] error or notice
.set AS_SIZE, 512
.set AST_WORKING, 0
.set AST_SIGNED_OUT, 1
.set AST_CODE, 2
.set AST_OWNER, 3       ; the only state that lets the game start
.set AST_ERROR, 4
.set AST_NOT_CONFIGURED, 5

; JV: a value found by _json_find
.set JV_PTR, 0          ; first byte (after the quote for strings)
.set JV_LEN, 8          ; bytes (before the closing quote for strings)
.set JV_TYPE, 16        ; u32: 's' string, 'n' number, 'o' object, 'a' array, 't' true, 'f' false, 'z' null
.set JV_SIZE, 24

; x\r = the ST record of state w\s (which must be below _st_count). Clobbers x\t. Arguments are numbers.
; _st_base is set by _blocks_init.
.macro STATEREC r, s, t
.if \t == \r
    .error "STATEREC needs a third register"
.endif
    ubfiz x\t, x\s, #4, #16
    adrp x\r, _st_base@PAGE
    ldr x\r, [x\r, _st_base@PAGEOFF]
    add x\r, x\r, x\t
    add x\r, x\r, x\t, lsl #1       ; ST_SIZE 48
.endm
; w\r = byte \f (FS_*) of state w\s
.macro STFAST r, s, f
.if \r == \s
    .error "STFAST needs two registers"
.endif
    adrp x\r, _st_fast@PAGE
    ldr x\r, [x\r, _st_fast@PAGEOFF]
    ldr w\r, [x\r, w\s, uxtw #2]
    ubfx w\r, w\r, #(8*\f), #8
.endm
; w\r = the state of OB_* \id (a constant)
.macro OLDST r, id
    adrp x\r, _old_state@PAGE
    add x\r, x\r, _old_state@PAGEOFF
    ldrh w\r, [x\r, #2*(\id)]
.endm
; w\r = the fluid in state w\s: 0 none, 1 water, 2 lava. Clobbers x\t. Needs parity.inc.
.macro FLUIDOF r, s, t
    STATEREC \r, \s, \t
    ldrb w\r, [x\r, #ST_FLUID]
.endm
; Goes on if state w\s is one of the grass blocks, snowy or not, else to \miss. Clobbers x\t.
.macro IS_GRASS s, t, miss
    STFAST \t, \s, FS_OLD
    cmp w\t, #OB_SNOWY_GRASS
    ccmp w\t, #OB_GRASS_BLOCK, #4, ne
    b.ne \miss
.endm
.endif

; BI: the bindings main.s asks _cl_bind for (client.s has their option names)
.set BI_FWD, 0
.set BI_BACK, 1
.set BI_LEFT, 2
.set BI_RIGHT, 3
.set BI_JUMP, 4
.set BI_SNEAK, 5
.set BI_SPRINT, 6
.set BI_ATTACK, 7
.set BI_USE, 8
.set BI_PICK, 9
.set BI_DROP, 10
.set BI_INVENTORY, 11
.set BI_CHAT, 12
.set BI_COMMAND, 13
.set BI_SWAP, 14
.set BI_HIDEGUI, 15
.set BI_VIEW, 16
.set BI_DEBUG, 17
.set BI_PLAYERS, 18
.set BI_SHOT, 19
.set BI_HOTBAR, 20                  ; to 28
.set BI_ADVANCEMENTS, 29
