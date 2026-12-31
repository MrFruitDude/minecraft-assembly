; Layouts of the structure modules (structure.s, template.s, jigsaw.s, pieces.s).
; Include after macros.inc, contract.inc, parity.inc and worldgen.inc.
.ifndef STRUCTURE_INC
.set STRUCTURE_INC, 1
.set SEC_TPL, 29        ; section of the pack, written by tools/pack/structure.py. Offsets count from its start.

; TH: header of the section, u32 each
.set TH_NTPL, 4         ; templates, sorted by name. The empty one behind them stands for those vanilla lacks
.set TH_TPL, 8
.set TH_NSTATES, 12
.set TH_ROT, 16         ; u16[states][3]: clockwise 90, 180, counterclockwise 90
.set TH_MIR, 20         ; u16[states][2]: left_right, front_back
.set TH_WET, 24         ; u16[states] waterlogged twin or 0
.set TH_FLAGS, 28       ; u8[states] TF_*
.set TH_BETYPE, 32      ; u8[states] block entity type + 1 or 0
.set TH_NPOOLS, 40
.set TH_POOLS, 44
.set TH_NELEM, 48
.set TH_ELEM, 52
.set TH_NLISTS, 56
.set TH_LISTS, 60
.set TH_NSD, 64
.set TH_SD, 68
.set TH_NSS, 72
.set TH_SS, 76
.set TH_STAIRS, 80      ; bits per block id
.set TH_SLABS, 84
.set TH_WALLS, 88
.set TF_FULL, 1         ; full collision block
.set TF_LOOT, 2         ; its block entity holds loot
.set TF_SOURCE, 4       ; the state's fluid is a source
.set TF_JIGSAW, 8
.set TF_JIGHOR, 16      ; jigsaw whose front is horizontal

; TPL: template
.set TPL_NAME, 0        ; u32 string
.set TPL_SIZE, 4        ; u16[3]
.set TPL_NPAL, 10       ; u16 palettes
.set TPL_N, 12          ; u32 blocks
.set TPL_NNBT, 16       ; u32 of them with a block entity: the last ones
.set TPL_PALN, 20       ; u32 entries of a palette
.set TPL_BLOCKS, 24     ; u32[palettes][n]: x | y << 6 | z << 12 | entry << 18
.set TPL_STATES, 28     ; u16[palettes][entries]
.set TPL_NBTS, 32       ; u32[nnbt] offsets of NB
.set TPL_NENT, 36
.set TPL_ENTS, 40       ; TE*
.set TPL_NJIG, 44
.set TPL_JIGS, 48       ; TJ*
.set TPL_BYTES, 64
; NB: u32 length, then 0a 00 00 and the payload of a compound
; TE: entity of a template
.set TE_POS, 0          ; f64[3]
.set TE_BLOCK, 24       ; i32[3]
.set TE_NBT, 36         ; u32 offset of NB
.set TE_BYTES, 40
; TJ: jigsaw block of a template
.set TJ_X, 0            ; u8[3]
.set TJ_ROLL, 3         ; u8 rollable | front << 1 | top << 4 (directions)
.set TJ_STATE, 4        ; u16
.set TJ_FINAL, 6        ; u16 or 0xffff: nothing is placed
.set TJ_NAME, 8         ; u32 string
.set TJ_POOL, 12        ; u32 pool, 0xffff missing
.set TJ_TARGET, 16      ; u32 string
.set TJ_PLACE, 20       ; i32 placement priority
.set TJ_SELECT, 24      ; i32 selection priority
.set TJ_BACK, 28        ; u32 place among the blocks with nbt, from the end
.set TJ_BYTES, 32

; TPO: template pool
.set TPO_NAME, 0
.set TPO_FALL, 4        ; u16 pool
.set TPO_EXISTS, 6      ; u16
.set TPO_N, 8           ; u32 elements, each as often as its weight
.set TPO_LIST, 12       ; u16[n]
.set TPO_MAX, 16        ; i32 greatest height
.set TPO_BYTES, 32
; EL: pool element
.set EL_KIND, 0         ; u8 0 empty, 1 single, 2 feature, 3 list
.set EL_PROJ, 1         ; u8 0 rigid, 1 terrain matching
.set EL_LEGACY, 2       ; u8
.set EL_LIQUID, 3       ; u8 0 of the structure, 1 apply, 2 ignore
.set EL_TPL, 4          ; u16
.set EL_PROCS, 6        ; u16
.set EL_FEAT, 8         ; u32 string
.set EL_SUB, 12         ; u32 first element of the list
.set EL_NSUB, 16
.set EL_SAVE, 20        ; u32 payload of its compound for saves, and the length
.set EL_SAVELEN, 24
.set EL_BYTES, 32
; PLI: processor list, and its operations
.set PLI_NAME, 0
.set PLI_OPS, 4
.set PLI_N, 8
.set PLI_WHOLE, 12       ; u32 1: blocks outside the box must be processed as well
.set PLI_BYTES, 16
.set OP_ROT, 1          ; a = block bits or 0, b = f32 integrity
.set OP_PROTECTED, 2    ; a = block bits
.set OP_RULE, 3         ; a = PR rules, b = count
.set OP_CAPPED, 4       ; and c = limit
.set OP_BYTES, 16
; PRU: rule. Tests: 0 always, 1 one of the blocks, 2 one of them and a chance, 3 this state
.set PRU_IN, 0          ; u8
.set PRU_LOC, 1         ; u8
.set PRU_AXIS, 2        ; u8 axis + 1, or 0
.set PRU_INA, 4         ; u32 argument: block bits or state
.set PRU_LOCA, 8
.set PRU_OUT, 12        ; u32 state
.set PRU_LOOT, 16       ; u32 string or 0
.set PRU_INP, 20        ; f32
.set PRU_LOCP, 24
.set PRU_MINC, 28       ; f32 chances
.set PRU_MAXC, 32
.set PRU_MIND, 36       ; i32 distances
.set PRU_MAXD, 40
.set PRU_BYTES, 48

; SD: structure
.set SD_NAME, 0
.set SD_KIND, 4         ; u8 SK_*
.set SD_STEP, 5         ; u8
.set SD_ADAPT, 6        ; u8 AD_*
.set SD_HMAP, 7         ; u8 0 none, 1 WORLD_SURFACE_WG, 2 OCEAN_FLOOR_WG
.set SD_FLAGS, 8        ; u8
.set SD_DEPTH, 9        ; u8
.set SD_POOL, 10        ; u16
.set SD_HEIGHT, 12      ; i32[5]: anchor kind, value, anchor kind, value, 1 drawn between them
.set SD_BIOMES, 32      ; u64[4]
.set SD_AROUND, 64      ; u64[4]
.set SD_DIST, 96        ; i32[2] horizontal, vertical
.set SD_PAD, 104        ; i32[2] bottom, top
.set SD_SJIG, 112       ; u32 string
.set SD_NALIAS, 116     ; u32 words
.set SD_ALIAS, 120
.set SD_EXTRA, 124      ; u32[8]
.set SD_BYTES, 192
.set SDF_HACK, 1        ; jigsaw
.set SDF_DRY, 2         ; jigsaw: ignore_waterlogging
.set SK_JIGSAW, 0
.set SK_TREASURE, 1
.set SK_IGLOO, 2
.set SK_HUT, 3
.set SK_DESERT, 4
.set SK_JUNGLE, 5
.set SK_PORTAL, 6
.set SK_MANSION, 7
.set SK_MONUMENT, 8
.set SK_WRECK, 9
.set SK_RUIN, 10
.set SK_MINESHAFT, 11
.set SK_STRONGHOLD, 12
.set SK_FORTRESS, 13
.set SK_FOSSIL, 14
.set SK_ENDCITY, 15
.set AD_BURY, 1
.set AD_THIN, 2
.set AD_BOX, 3
.set AD_ENCAPS, 4
; SS: structure set
.set SS_NAME, 0
.set SS_KIND, 4         ; u8 0 random spread, 1 rings
.set SS_TRI, 5          ; u8
.set SS_REDUCE, 6       ; u8
.set SS_N, 7            ; u8 structures
.set SS_A, 8            ; i32 spacing, separation | distance, spread, count
.set SS_B, 12
.set SS_C, 16
.set SS_SALT, 20
.set SS_FREQ, 24        ; f32
.set SS_EXCL, 28        ; u16 set or 0xffff
.set SS_RANGE, 30       ; u16
.set SS_LIST, 32        ; {u16 structure, u16 weight}[n]
.set SS_PREF, 40        ; u64[4] preferred biomes
.set SS_LOCATE, 72      ; i32[3]
.set SS_BYTES, 96

; SG: the structures of one world (WG_STRUCT)
.set SG_WG, 0
.set SG_SEC, 8          ; the section
.set SG_SD, 16          ; SD*
.set SG_SS, 24          ; SS*
.set SG_NSD, 32
.set SG_NSS, 36
.set SG_NPOSS, 40       ; u32 sets that can stand in this dimension, by index
.set SG_POSS, 48        ; u8[32]
.set SG_BIO, 80         ; u64[4] biomes of the dimension
.set SG_END, 112        ; u32[5] biomes of the End: center, highlands, midlands, small islands, barrens
.set SG_NRINGS, 132
.set SG_RINGS, 136      ; RN*
.set SG_OWN, 144        ; WT* of _gen_lend below, 0 not needed yet
.set SG_LOCK, 192       ; pthread mutex and condition, 64 bytes each
.set SG_COND, 256
.set SG_BUCK, 320       ; SR*[4096]
.set SG_COUNT, 328      ; u32 SR in the table
.set SG_CLOCK, 332      ; u32 reference searches so far
.set SG_FEAT, 336         ; PF*[elements] of feature elements, 0 not asked for yet, 1 not in the pack
.set SG_NDIRTY, 344      ; u32 starts with SR_DIRTY
.set SG_SPOT, 352        ; SP*[SPOTS] by chunk: structures that decide which mobs spawn (_sg_spawns)
.set SG_PEND, 360        ; PD* loaded chunks that wait for _sg_loaded. Under SG_LOCK
.set SG_STEPS, 384      ; per step 64 bytes: u8 count, then structure numbers in placing order
.set SG_BYTES, 384 + 11*64
; RN: one ring position
.set RN_X, 0            ; i32 on the ring, then the found chunk
.set RN_Z, 4
.set RN_FX, 8
.set RN_FZ, 12
.set RN_SEED, 16        ; i64 of its search
.set RN_DONE, 24        ; u32
.set RN_BYTES, 32

; SR: one structure start, or the knowledge that there is none. One block with its pieces behind it.
.set SR_NEXT, 0         ; SR* in the bucket
.set SR_CX, 8
.set SR_CZ, 12
.set SR_SET, 16         ; u32
.set SR_STATE, 20       ; u32 0 being made, 1 none, 2 there
.set SR_PINS, 24        ; u32 users
.set SR_USED, 28        ; u32 clock of the last use
.set SR_SD, 32          ; u32 structure
.set SR_NPC, 36         ; u32 pieces
.set SR_PC, 40          ; PI*
.set SR_JU, 48          ; JU*
.set SR_BOX, 56         ; i32[6] reach: the pieces' box, 12 wider when terrain adapts
.set SR_PBOX, 80        ; i32[6] the pieces' box
.set SR_REFS, 104       ; i32 reference count of saves
.set SR_DIRTY, 108       ; u32 placing its pieces changed what a save says of them. Under SG_LOCK
.set SR_LOCK, 112       ; pthread mutex: pieces change while they are placed
.set SR_BYTES, 176

; PI: piece
.set PI_BOX, 0          ; i32[6] min, max
.set PI_KIND, 24        ; u8 PK_*
.set PI_ORI, 25         ; u8 direction 2..5, or 255
.set PI_MIR, 26         ; u8 0 none, 1 left_right, 2 front_back
.set PI_ROT, 27         ; u8 0 none, 1 clockwise 90, 2 180, 3 counterclockwise 90
.set PI_DEPTH, 28       ; i32
.set PI_POS, 32         ; i32[3]
.set PI_EL, 44          ; u32 pool element, or template
.set PI_GLD, 48         ; i32 ground level delta
.set PI_JHEAD, 52       ; u32 first and last junction + 1, 0 none
.set PI_JTAIL, 56
.set PI_D, 64           ; the kind's own
.set PI_SEEN, 127        ; u8 what a save said was there already (_sp_saved): goes into the next save, decides nothing
.set PI_BYTES, 128
; _sg_note, in place of a state
.set SGN_SHAPES, 0xffff
.set SGN_FACE, 0xfffe
.set PK_POOL, 0
.set PK_TREASURE, 1
.set PK_HUT, 2
.set PK_ROOM, 3         ; mineshaft
.set PK_CORRIDOR, 4
.set PK_CROSSING, 5
.set PK_STAIRS, 6
.set PK_IGLOO, 7
.set PK_WRECK, 8
.set PK_RUIN, 9
.set PK_PORTAL, 10
.set PK_FOSSIL, 11
.set PK_STRONG, 12
.set PK_FORT, 13
.set PK_DESERT, 14
.set PK_JUNGLE, 15
.set PK_MONUMENT, 16
.set PK_MROOM, 17        ; a room of a monument: not in saves
.set PK_CITY, 18
.set PK_MANSION, 19
; JU: junction
.set JU_X, 0            ; i32 source
.set JU_Y, 4            ; i32 source ground
.set JU_Z, 8
.set JU_DELTA, 12
.set JU_PROJ, 16        ; u32 projection of the other piece
.set JU_NEXT, 20        ; u32 next + 1
.set JU_BYTES, 24

; SW: a worker's part (WT_STRUCT)
.set SW_SG, 0
.set SW_WG, 8
.set SW_WT, 16
.set SW_SEC, 24
.set SW_SD, 32          ; SD* being made
.set SW_CX, 40          ; its chunk
.set SW_CZ, 44
.set SW_PC, 48          ; PI* of the start being made
.set SW_NPC, 56
.set SW_CAPPC, 60
.set SW_JU, 64          ; JU*
.set SW_NJU, 72
.set SW_CAPJU, 76
.set SW_LR, 80          ; LR of the start being made
.set SW_COL, 112        ; float* densities of a column
.set SW_COLX, 120
.set SW_COLZ, 124
.set SW_COLOK, 128
.set SW_AQOK, 132       ; the aquifer is ready for the column
.set SW_HTAB, 136       ; HC*[64]
.set SW_REFOK, 144      ; SW_REF is of this chunk
.set SW_REFX, 148
.set SW_REFZ, 152
.set SW_NREF, 156
.set SW_REF, 160        ; SR*[MAXREF]
.set SW_BEARD, 168      ; BD*
.set SW_CAND, 176       ; CA*[MAXCAND]
.set SW_ALIAS, 184      ; u16[pools] of the jigsaw being made
.set SW_JIG, 192        ; jigsaw.s
.set SW_PIECES, 200     ; pieces.s
.set SW_PREF, 208        ; i32[3] reference position of the start being placed
.set SW_BOX, 224         ; i32[6] what the chunk being decorated lets a structure write
.set SW_DW, 256         ; DW* while placing
.set SW_ERRS, 264       ; u32 starts whose placement stopped early
.set SW_PEEK, 268        ; u32 only which structure starts is asked: a jigsaw is not laid out
.set SW_SR, 272          ; SR* being placed
.set SW_MOK, 280         ; u32 the next two count: a quarter column and its climate without the depth
.set SW_MQX, 284         ; i32 x, z
.set SW_MCL, 292         ; i32[5]
.set SW_STOP, 312        ; const u32* or 0: not 0 there ends _sg_locate
.set SW_MBIO, 320        ; u16[128] biomes of that column's quarters from the lowest up, 0xffff not looked at yet
.set CL_KEYS, 16          ; MAXK of climate.s
.set SW_KEYS, 576         ; u64[CL_KEYS] of that column, _cl_keys
.set SW_LIVE, SW_KEYS + CL_KEYS*8 ; u32 1: _jig_put is placing, outside of a start. 2: and jigsaw blocks stay. 3: _sg_start, any biome will do
.set SW_BYTES, SW_LIVE + 16
.set MAXREF, 256
.set MAXCAND, 512
; HC: heights of a column
.set HC_X, 0
.set HC_Z, 4
.set HC_SURF, 8         ; i32 first free height over anything but air
.set HC_FLOOR, 12       ; i32 over what blocks motion, 0x7fffffff not asked yet
; CA: candidate {i32 cx, cz, set}
.set CA_BYTES, 12

; TP: how _tpl_place puts a template down (PlaceSettings)
.set TP_POS, 0          ; i32[3]
.set TP_REF, 12         ; i32[3] reference position of the structure, for rules
.set TP_PIVOT, 24       ; i32[3]
.set TP_BOX, 36         ; i32[6] min, max. Nothing is written outside
.set TP_ROT, 60         ; u8 0 none, 1 clockwise 90, 2 180, 3 counterclockwise 90
.set TP_MIRROR, 61      ; u8 0 none, 1 left_right, 2 front_back
.set TP_FLAGS, 62       ; u8 TPF_*
.set TP_UPD, 64         ; i32 flags of set_block
.set TP_NOPS, 68        ; u32 processors
.set TP_OPS, 72         ; OP*
.set TP_RAND, 80        ; XR* the caller's own stream for palette and processors, or 0: seeds from positions
.set TP_LOOT, 88        ; XR* seeds of loot tables, or 0: from TP_RAND, or 0
.set TP_BYTES, 96
.set TPF_BOX, 1         ; TP_BOX counts
.set TPF_WET, 2         ; keep water: waterlogging
.set TPF_KNOWN, 4       ; no shape updates
.set TPF_NOENT, 8       ; without entities
.set TPF_FINAL, 16      ; mark entities with horizon:finalize
.set TPF_WHOLE, 32      ; process blocks outside the box too (PLI_WHOLE)
; processors that only code asks for, behind OP_CAPPED
.set OP_IGNORE, 5       ; a = 1 structure_block, 2 air
.set OP_JIGSAW, 6       ; jigsaw_replacement
.set OP_GRAVITY, 7      ; a = PH_* heightmap, b = i32 offset
.set OP_AGE, 8          ; b = f32 mossiness
.set OP_LAVA, 9         ; lava_submerged
.set OP_BLACK, 10       ; blackstone_replace

.set SC_BEARD, 48       ; field of density.s: BRD* or NULL, read by the node beardifier
; BRD: the terrain adaptation around one chunk, read by density.s (node beardifier) through SC_BEARD
.set BRD_BOX, 0         ; i32[6] outside of it the value is 0
.set BRD_NR, 24         ; u32 rigid pieces
.set BRD_NJ, 28         ; u32 junctions
.set BRD_R, 32          ; BR[MAXBR]
.set BR_BOX, 0          ; i32[6]
.set BR_GROUND, 24      ; i32 ground level delta
.set BR_KIND, 28        ; u32 AD_*
.set BR_BYTES, 32
.set MAXBR, 512
.set BRD_J, BRD_R + MAXBR*BR_BYTES      ; {i32 x, y, z, 0}[MAXBJ]
.set MAXBJ, 1024
.set BRD_BYTES, BRD_J + MAXBJ*16

; Tests bit \b (a w register number) of the bits at x\p. Afterwards `b.ne` = set.
.macro BITS p, b, t1, t2
    lsr w\t1, w\b, #6
    ldr x\t1, [\p, w\t1, uxtw #3]
    lsr x\t2, x\t1, x\b
    tst x\t2, #1
.endm
.endif

; nbt.s
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_COUNT, 20
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
