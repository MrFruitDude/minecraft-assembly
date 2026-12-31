; Layouts shared by the worldgen modules (density.s, climate.s, vterrain.s, surface.s, carver.s).
.ifndef WORLDGEN_INC
.set WORLDGEN_INC, 1

; JN: node of a parsed JSON text
.set JN_TYPE, 0         ; u8 JT_*
.set JN_KEYLEN, 4       ; u32
.set JN_LEN, 8          ; u32 length of the text of a string, number or word
.set JN_COUNT, 12       ; u32 children
.set JN_KEY, 16         ; text of the key, not terminated
.set JN_PTR, 24         ; text of the value (strings: behind the quote), not terminated
.set JN_NEXT, 32        ; JN* next sibling or NULL
.set JN_CHILD, 40       ; JN* first child or NULL
.set JN_SIZE, 48
.set JT_NULL, 0
.set JT_FALSE, 1
.set JT_TRUE, 2
.set JT_NUM, 3
.set JT_STR, 4
.set JT_ARR, 5
.set JT_OBJ, 6

; GR: random source of either kind: XR or LR, then the kind
.set GR_KIND, 32        ; u32 0 xoroshiro, 1 legacy
.set GR_SIZE, 48
; PR: positional factory
.set PR_A, 0            ; xoroshiro: two words, legacy: the seed
.set PR_KIND, 16
.set PR_SIZE, 32

; NP: parameters of a normal noise
.set NP_BASE, 0         ; i32 base octave
.set NP_COUNT, 4        ; i32 octaves
.set NP_AMP, 8          ; f64 base amplitude
.set NP_FACTOR, 16      ; f64 normalization factor
.set NP_FIRST, 24       ; f64 amplitude of the first octave
.set NP_MODS, 32        ; f64[32]
.set NP_SIZE, 288

; NS: a stack of Perlin layers
.set NS_COUNT, 0        ; u32
.set NS_SMEAR, 4        ; u32 1: smeared Perlin (old blended noise)
.set NS_LAYERS, 16
.set NSL_FREQ, 0        ; f64
.set NSL_AMP, 8         ; f32
.set NSL_FUDGE, 16      ; f64 y step of the smear
.set NSL_PN, 32         ; PN
.set NSL_SIZE, 320

; VOL: a lattice of sample points, in y, then z, then x order: index (x*sz + z)*sy + y
.set VOL_SX, 0          ; i32 sizes
.set VOL_SY, 4
.set VOL_SZ, 8
.set VOL_MX, 12         ; i32 first block
.set VOL_MY, 16
.set VOL_MZ, 20
.set VOL_DX, 24         ; i32 steps
.set VOL_DY, 28
.set VOL_DZ, 32
.set VOL_SIZE, 48

; Node numbers _dg_router fills in
.set RF_TEMPERATURE, 0
.set RF_VEGETATION, 1
.set RF_CONTINENTS, 2
.set RF_EROSION, 3
.set RF_DEPTH, 4
.set RF_RIDGES, 5
.set RF_SURFACE, 6      ; chunk_surface_level
.set RF_FINAL, 7        ; final_density
.set RF_AQUIFER, 8      ; first of the aquifer functions
.set RF_BARRIER, 8
.set RF_FLOODEDNESS, 9
.set RF_SPREAD, 10
.set RF_LAVA, 11
.set RF_EXCLUSION, 12
.set RF_LEVEL, 13       ; surface_level
.set RF_COUNT, 14

; WG: a world generator of one dimension. Read-only once every module's init has run.
.set WG_SEED, 0         ; i64
.set WG_DG, 8           ; DG*
.set WG_LEGACY, 16      ; u32 legacy random source
.set WG_DIM, 20         ; u32 0 overworld, 1 nether, 2 end
.set WG_MINY, 24        ; i32 heights of the noise settings
.set WG_HEIGHT, 28
.set WG_SEA, 32         ; i32 sea level
.set WG_FLUID, 36       ; states: default fluid, lava, air, water
.set WG_LAVA, 40
.set WG_AIR, 44
.set WG_WATER, 48
.set WG_LAVAY, 52       ; i32 global lava below this y
.set WG_DMINY, 56       ; i32 heights of the dimension type
.set WG_DHEIGHT, 60
.set WG_HASAQ, 64       ; u32 has aquifers
.set WG_NY, 68          ; u32 rows of the aquifer grid
.set WG_GMINY, 72       ; i32 its first row
.set WG_NODES, 80       ; u32[RF_COUNT]
.set WG_ROOT, 144       ; PR of the world
.set WG_AQ, 176         ; PR of the aquifer
.set WG_JN, 208         ; JN* noise settings
.set WG_CLIM, 216       ; climate.s
.set WG_SURF, 224       ; surface.s
.set WG_CARV, 232       ; carver.s
.set WG_STRUCT, 240     ; structure.s: its own state, 0 until _sg_make sets it
.set WG_DECO, 248       ; decorate.s: its own state, 0 until _dc_make sets it
.set WG_SPAWN, 256      ; worldgen.s: spawn targets
.set WG_SIZE, 320

; WT: one thread's worker on a WG
.set WT_WG, 0
.set WT_SC, 8           ; SC* of the terrain
.set WT_SCB, 16         ; SC* of the biomes
.set WT_SCC, 24         ; SC* of the carver biomes
.set WT_CX, 32          ; i32 chunk
.set WT_CZ, 36
.set WT_DENS, 40        ; float* final density of the chunk, index (x*16 + z)*height + y
.set WT_CELLS, 48       ; AC*
.set WT_BANDS, 56       ; BD*
.set WT_LEV, 64         ; LV*
.set WT_SKIP, 72        ; i32 no aquifer above this y
.set WT_BAND, 80        ; BD* whose distances WT_H holds, or NULL
.set WT_BX, 88          ; i32 column WT_H is for
.set WT_BZ, 92
.set WT_H, 96           ; i32[12] horizontal squared distances
.set WT_SURF, 144       ; surface.s
.set WT_CLIM, 152       ; climate.s
.set WT_CARV, 160       ; carver.s
.set WT_STRUCT, 168     ; structure.s: its own state, 0 until it sets it
.set WT_DECO, 176       ; the worker's DW* from _dc_new
.set WT_READY, 184      ; u32 the aquifer of WT_CX, WT_CZ is prepared
.set WT_SIZE, 256

; PC: a proto chunk of worldgen.s: terrain that is being decorated. A decoration gets a table of nine PC*,
; index (dz+1)*3 + (dx+1), so table[4] is the chunk to decorate. Nobody else touches the nine meanwhile.
; Read fields directly where speed matters; write blocks with _dc_set of decorate.s, or keep the same rules:
; - PCF_FULL: a finished chunk from the save. Every write to it is dropped but counts as done.
; - a write updates the four maps from PH_SURFACE on, never the two _WG maps (frozen after the terrain).
.set PC_X, 0            ; i32 chunk
.set PC_Z, 4
.set PC_FLAGS, 8        ; u32 PCF_*
.set PC_MINY, 12        ; i32 of the dimension type (WG_DMINY)
.set PC_HEIGHT, 16      ; i32 layers (WG_DHEIGHT)
.set PC_BE, 24          ; PX* block entities, in the order they were placed
.set PC_ENT, 32         ; PX* entities, in the order they were added
.set PC_BTICKS, 40      ; TICK* (contract.inc) block ticks, malloc'd; TICK_KIND is the block id
.set PC_NBT, 48         ; u32 how many, u32 room
.set PC_FTICKS, 56      ; TICK* fluid ticks; TICK_KIND 1 water, 2 lava
.set PC_NFT, 64         ; u32 how many, u32 room
.set PC_REFS, 72        ; structure.s: the starts that reach this chunk (its own format), or 0
.set PC_BIOSET, 96      ; u64[4]: a bit per biome id that occurs in the chunk's own quarters
.set PC_MAPS, 256       ; i16[6][256]: first free y, index PH_* * 256 + z*16 + x
.set PC_QUARTS, 3328    ; u16[6][6][96]: biome ids (the pack's) of the quarters in and one around the chunk,
                        ; index ((qx+1)*6 + (qz+1))*(PC_HEIGHT/4) + qy, qx and qz -1..4 from the chunk's corner
.set PC_MARKS, 10240    ; bit i & 7 of byte i >> 3 (i as in PC_BLOCKS): blocks to update once the neighbours are
                        ; loaded. Terrain marks fluids; features may mark any block
.set PC_BLOCKS, 32768   ; u16[98304]: states, index (y - PC_MINY)*256 + z*16 + x, as CH_BLOCKS
.set PC_SIZE, 229376
.set PCF_DECORATED, 1
.set PCF_FULL, 2
; Heightmaps, in the order of Horizon's HeightmapType
.set PH_SURFACE_WG, 0   ; not air
.set PH_SURFACE, 1
.set PH_FLOOR_WG, 2     ; tag blocks_motion_in_heightmap
.set PH_FLOOR, 3
.set PH_MOTION, 4       ; the same or any fluid
.set PH_NOLEAVES, 5     ; tag blocks_motion_in_heightmap_no_leaves or any fluid

; PX: something a feature or structure left in a chunk
.set PX_NEXT, 0
.set PX_X, 8            ; i32 block
.set PX_Y, 12
.set PX_Z, 16
.set PX_LEN, 24         ; u64
.set PX_DATA, 32        ; NBT: the payload of its compound (the entries and the end byte), as in KE

.endif
