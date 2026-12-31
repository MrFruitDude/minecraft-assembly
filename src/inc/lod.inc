; Distant terrain (docs/LOD.md): layouts shared by lodgen.s, lod.s, surface.s and the test
.ifndef LOD_INC
.set LOD_INC, 1

.set LOD_CELLS, 16      ; cells on a side of a tile
.set LOD_MAXLEVEL, 7    ; a cell is 1 << level blocks wide

; SP: one column for _sf_point
.set SP_X, 0            ; i32 block
.set SP_Z, 4
.set SP_Y, 8            ; i32 its highest rock
.set SP_WATER, 12       ; i32 first free block above the fluid on it, INT_MIN without
.set SP_BIOME, 16       ; i32 id of the pack
.set SP_PRELIM, 20      ; f32 RF_SURFACE there
.set SP_NOISE, 24       ; f32 surface noise there
.set SP_GX, 28          ; i32 slope, 0 when unknown
.set SP_GZ, 32
.set SP_SIZE, 48

; LC: one cell of a tile, index z*16 + x
.set LC_TOP, 0          ; i16 its highest rock
.set LC_WATER, 2        ; i16 first free block above the fluid, or LC_DRY
.set LC_STATE, 4        ; u16 the block of LC_TOP. For _lg_mesh: colour of the floor, 5 bits red, 6 green, 5 blue, under water, else 0
.set LC_BIOME, 6        ; u8 id of the pack
.set LC_FLAGS, 7        ; u8 LCF_*
.set LC_CTOP, 8         ; u32 colour of the top, bytes red, green, blue, LCK_*. Set by the caller before _lg_mesh
.set LC_CSIDE, 12       ; u32 of the sides
.set LC_SIZE, 16
.set LCK_DRY, 255       ; no water on it
.set LCK_WET, 0x10      ; + sky light on the floor: water over it. Its sides have the colour of the floor
.set LC_DRY, -32768
.set LCF_SNOW, 1        ; cold enough for snow on top
.set LCF_ICE, 2         ; cold enough for ice on the water

; LQ: one quad of a tile's mesh, read by lod.metal
.set LQ_AT, 0           ; u32 cell x | z << 5 | length along x << 10 | along z << 15 | face << 20
.set LQ_Y0, 4           ; i16 lower edge of a side. Of a top: LC_STATE
.set LQ_Y1, 6           ; i16 upper edge, or the height of a top
.set LQ_COLOR, 8        ; u32
.set LQ_SIZE, 12
.set LQ_TOP, 0          ; faces: up, then what a side looks at
.set LQ_WEST, 1
.set LQ_EAST, 2
.set LQ_NORTH, 3
.set LQ_SOUTH, 4
.set LOD_MAXQUADS, 1280 ; no tile has more: 256 tops and 4 sides to each cell

; LG: a sampler, one per thread. All of it is lodgen.s's own but the counters
.set LG_WT, 0           ; WT*
.set LG_WG, 8           ; const WG*
.set LG_BIOMES, 16      ; const BI*
.set LG_POINTS, 24      ; u64 density samples taken, for the test
.set LG_COLUMNS, 32     ; u64 cells
.set LG_GROUP, 40       ; i32 lattice columns on a side that share a height band
.set LG_FLOOR, 44       ; u32 1: LC_STATE under water too
.set LG_NS, 48          ; u64[6] time by stage while LG_TIMED
.set LG_TIMED, 96       ; u32
.set LAN_BUF, 0          ; _lod_land: MTLBuffer of the heights rays meet, or 0: RtDistant of rtworld.metal
.set LAN_ADDR, 8         ; its bytes
.set LAN_HIGH, 16        ; f32 how high all of it ends
.set LAN_ON, 20          ; u32 1 = this frame has distant terrain
.set LDA_KEYS, 0        ; u32[8][1024] by level and place: x >> 5 | z >> 5 << 16 of the tile that is there
.set LDA_MOST, 32768    ; i16[8][1024] the highest of a tile
.set LDA_TOPS, LDA_MOST + 16384         ; i16[8][1024][256] first free block above each cell
.set LDA_COLORS, LDA_TOPS + (4 << 20)   ; u16[8][1024][256][2] colours of the top and of a side, as LC_STATE
.set LDA_BLOCKS, LDA_COLORS + (8 << 20) ; i16[8][1024][16] the highest of each 4 x 4 cells
.set LDA_SIZE, LDA_BLOCKS + (256 << 10)
.set LDA_NONE, 0x80008000
.set LG_NODE, 100       ; u32 what the height comes from
.endif
