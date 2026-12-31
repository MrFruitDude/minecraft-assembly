; Layouts for the parity work (see docs/PARITY.md). Same rules as contract.inc: STRUCT_FIELD offsets,
; STRUCT_SIZE sizes, nobody redefines them. Only the lead edits this file.
.ifndef PARITY_INC
.set PARITY_INC, 1

; ---------------------------------------------------------------- data pack
; One little-endian file built from the player's own install, mapped read-only by pack.s.
; Header: PK_MAGIC, version, then PK_NSEC section entries of 16 bytes: u64 offset, u64 byte length.
.set PK_MAGIC, 0x314b5041534d434d   ; "MCMSAPK1"
.set PK_VERSION, 1
.set PK_HDR, 16                      ; section table starts here
.set SEC_STRINGS, 0     ; NUL-terminated UTF-8, referenced by byte offset; offset 0 is ""
.set SEC_STATES, 1      ; ST records by global state id (vanilla registry order)
.set SEC_BLOCKS, 2      ; BK records by block id
.set SEC_PROPS, 3       ; PR records (block state properties), referenced by index
.set SEC_PVALS, 4       ; u32 string offsets of property values
.set SEC_SHAPES, 5      ; SH records: u32 first box, u32 count
.set SEC_BOXES, 6       ; f64[6] boxes in block space, min xyz max xyz
.set SEC_ITEMS, 7       ; IT records by item id (vanilla registry order)
.set SEC_ENTTYPES, 8    ; ET records by entity type id
.set SEC_TAGS, 9        ; TG records sorted by (registry, name bytes)
.set SEC_TAGIDS, 10     ; u32 member ids, sorted ascending within a tag
.set SEC_RECIPES, 11    ; RC records in vanilla's recipe-manager iteration order
.set SEC_RECDATA, 12    ; u32 words: ingredient lists, see docs/PARITY.md
.set SEC_LOOT, 13       ; LT records sorted by name bytes
.set SEC_LOOTDATA, 14   ; compiled loot programs, defined by loot.s's owner in docs/PARITY-loot.md
.set SEC_SOUNDS, 15     ; u32 string offset by sound event id
.set SEC_EFFECTS, 16    ; EF records by mob effect id
.set SEC_ENCHANTS, 17   ; u32 string offset by enchantment id, plus EN data
.set SEC_BIOMES, 18     ; BI records by biome id
.set SEC_FOODS, 19      ; FD records, referenced from items (index 0 unused)
.set SEC_TOOLS, 20      ; TL records, referenced from items (index 0 unused)
.set SEC_TOOLRULES, 21  ; TR records
.set SEC_REGISTRIES, 22 ; RG records: every other built-in registry, name -> ordered entry names
.set SEC_REGNAMES, 23   ; u32 string offsets for SEC_REGISTRIES
.set SEC_JSON, 24       ; JF records: raw jar data files kept as text (worldgen, damage types), sorted by name
.set SEC_JSONDATA, 25
.set SEC_LANG, 26       ; LG records: en_us key offset, value offset, sorted by key bytes
.set SEC_ENTMODELS, 27  ; entity model geometry, defined in docs/PARITY-entmodel.md
.set SEC_BEHAVE, 28     ; block behaviour, defined in docs/PARITY-blocks.md
.set PK_NSEC, 32

; ST: one block state
.set ST_BLOCK, 0        ; u16 block id
.set ST_ITEM, 2         ; u16 item id for pick and simple drops, 0 = air
.set ST_FLAGS, 4        ; u32 SF_*
.set ST_HARD, 8         ; f32 hardness, -1 unbreakable
.set ST_RESIST, 12      ; f32 explosion resistance
.set ST_FRICTION, 16    ; f32
.set ST_SPEED, 20       ; f32 speed factor
.set ST_JUMP, 24        ; f32 jump factor
.set ST_COLL, 28        ; u16 shape index: collision
.set ST_OUTL, 30        ; u16 shape index: outline
.set ST_LIGHT, 32       ; u8 emission 0..15
.set ST_DAMP, 33        ; u8 light dampening 0..15
.set ST_FLUID, 34       ; u8 0 none, 1 water, 2 lava
.set ST_FLEVEL, 35      ; u8 fluid amount 1..8, bit 7 = falling
.set ST_STURDY, 36      ; u8 isFaceSturdy FULL bits by face
.set ST_PUSH, 37        ; u8 piston push reaction ordinal
.set ST_RENDER, 38      ; u8 0 model, 1 invisible, 2 animated (block entity)
.set ST_MAPCOLOR, 39    ; u8
.set ST_SOUND, 40       ; u32 id in the registry minecraft:block_sound_set, plus 1 (0: none)
.set ST_SIZE, 48
.set SF_COLLIDES, 1         ; collision shape is not empty
.set SF_FULLCOLL, 2         ; full cube collision
.set SF_OCCLUDES, 4         ; canOcclude
.set SF_SOLIDRENDER, 8      ; isSolidRender: hides neighbour faces, casts AO
.set SF_REPLACEABLE, 16
.set SF_NEEDTOOL, 32        ; requires the correct tool for drops
.set SF_RANDTICK, 64
.set SF_BLOCKENT, 128
.set SF_SKYDOWN, 256        ; propagates skylight down
.set SF_SHAPEOCC, 512       ; useShapeForLightOcclusion
.set SF_WATERLOGGED, 1024
.set SF_AIR, 2048
.set SF_LEGACYSOLID, 4096
.set SF_BURNS, 8192         ; ignited by lava
.set SF_OFFSET, 16384       ; model is jittered per column

; BK: one block
.set BK_NAME, 0         ; u32 string offset, "minecraft:stone"
.set BK_FIRST, 4        ; u32 first state id
.set BK_COUNT, 8        ; u32 state count
.set BK_DEFAULT, 12     ; u32 default state id
.set BK_PROP0, 16       ; u32 first PR index
.set BK_NPROPS, 20      ; u16
.set BK_ITEM, 22        ; u16 item id or 0
.set BK_CLASS, 24       ; u32 string offset of the most specific vanilla block class, "ChestBlock"
.set BK_LOOT, 28        ; u32 LT index + 1, 0 = none
.set BK_SNDBREAK, 32    ; u16 sound event ids
.set BK_SNDSTEP, 34
.set BK_SNDPLACE, 36
.set BK_SNDHIT, 38
.set BK_SNDFALL, 40
.set BK_BETYPE, 42      ; u16 block entity type id + 1, 0 = none
.set BK_VOLUME, 44      ; f32
.set BK_PITCH, 48       ; f32
.set BK_FIRECATCH, 52   ; u16
.set BK_FIREBURN, 54    ; u16
.set BK_SIZE, 64
; State id = BK_FIRST + sum(value index * PR_STRIDE).
; PR: one property of a block
.set PR_NAME, 0         ; u32 string offset
.set PR_NVALS, 4        ; u16
.set PR_STRIDE, 6       ; u16
.set PR_VAL0, 8         ; u32 first index into SEC_PVALS
.set PR_SIZE, 16

; IT: one item
.set IT_NAME, 0         ; u32 string offset
.set IT_BLOCK, 4        ; u16 block id + 1 placed by it, 0 = none
.set IT_MAXSTACK, 6     ; u16
.set IT_MAXDMG, 8       ; u32 durability, 0 = none
.set IT_FOOD, 12        ; u16 FD index, 0 = none
.set IT_TOOL, 14        ; u16 TL index, 0 = none
.set IT_ATKDMG, 16      ; f32 attack damage bonus
.set IT_ATKSPD, 20      ; f32 attack speed modifier
.set IT_ARMOR, 24       ; f32
.set IT_TOUGH, 28       ; f32
.set IT_KBRES, 32       ; f32
.set IT_EQSLOT, 36      ; u8 0 none, 1 feet, 2 legs, 3 chest, 4 head, 5 body, 6 offhand, 7 saddle
.set IT_RARITY, 37      ; u8
.set IT_REMAINDER, 38   ; u16 item id left after crafting, 0 = none
.set IT_BURN, 40        ; u32 furnace burn ticks, 0 = not a fuel
.set IT_FLAGS, 44       ; u32 IF_*
.set IT_LANGKEY, 48     ; u32 string offset
.set IT_ENCHVAL, 52     ; u16
.set IT_CREATIVE, 54    ; u16 creative tab index + 1
.set IT_VFOOD, 59       ; u8 villager_food nutrition, 0 = villagers do not eat it
.set IT_SIZE, 64
.set IF_FIRERESIST, 1
.set IF_GLINT, 2

; FD: food / consumable
.set FD_NUTRITION, 0    ; i32
.set FD_SATURATION, 4   ; f32 (already nutrition * modifier * 2, as vanilla stores it)
.set FD_ALWAYS, 8       ; u32
.set FD_TICKS, 12       ; u32 use duration
.set FD_EFFECTS, 16     ; u32 offset into SEC_RECDATA of effect list, 0 = none
.set FD_SIZE, 32
; TL: tool component, TR: its rules in order
.set TL_SPEED, 0        ; f32 default mining speed
.set TL_DMGPER, 4       ; u32 damage per block
.set TL_RULE0, 8        ; u32 first TR
.set TL_NRULES, 12      ; u32
.set TL_SIZE, 16
.set TR_TAG, 0          ; u32 TG index + 1, or 0 when TR_BLOCK is used
.set TR_BLOCK, 4        ; u32 block id
.set TR_SPEED, 8        ; f32, negative = not set
.set TR_DROPS, 12       ; u32 0 not set, 1 incorrect, 2 correct
.set TR_SIZE, 16

; ET: one entity type
.set ET_NAME, 0         ; u32 string offset
.set ET_WIDTH, 4        ; f32
.set ET_HEIGHT, 8       ; f32
.set ET_EYE, 12         ; f32
.set ET_CATEGORY, 16    ; u8 MobCategory ordinal
.set ET_FLAGS, 17       ; u8 1 fire immune, 2 summonable, 4 saved
.set ET_TRACK, 18       ; u16 client tracking range in chunks
.set ET_INTERVAL, 20    ; u16 update interval
.set ET_LOOT, 22        ; u16 LT index + 1
.set ET_HEALTH, 24      ; f32 max health
.set ET_SPEED, 28       ; f32 movement speed
.set ET_ATTACK, 32      ; f32 attack damage
.set ET_FOLLOW, 36      ; f32 follow range
.set ET_ARMOR, 40       ; f32
.set ET_KBRES, 44       ; f32
.set ET_STEP, 48        ; f32
.set ET_SIZE, 64

; TG: tag
.set TG_REG, 0          ; u32 0 block, 1 item, 2 entity type, 3 fluid, 4 biome, 5 damage type, 6 enchantment, 7 other
.set TG_NAME, 4         ; u32 string offset, "minecraft:logs" without #
.set TG_FIRST, 8        ; u32 first index into SEC_TAGIDS
.set TG_COUNT, 12       ; u32
.set TG_SIZE, 16

; RC: recipe
.set RC_NAME, 0         ; u32 string offset
.set RC_TYPE, 4         ; u8 RT_*
.set RC_W, 5            ; u8 shaped width
.set RC_H, 6            ; u8 shaped height
.set RC_NING, 7         ; u8 ingredient count
.set RC_ING, 8          ; u32 index into SEC_RECDATA of RC_NING ingredient words
.set RC_RESULT, 12      ; u32 item id
.set RC_COUNT, 16       ; u32
.set RC_XP, 20          ; f32
.set RC_TIME, 24        ; u32 cooking ticks
.set RC_GROUP, 28       ; u32 string offset
.set RC_CATEGORY, 32    ; u32
.set RC_SPECIAL, 36     ; u32 string offset of the special recipe type, 0 = none
.set RC_SIZE, 48
; Ingredient word: 0 = empty; bit 31 set = TG index in the low bits; else index into SEC_RECDATA of a
; list {u32 n, u32 item ids...} (index 0 of SEC_RECDATA is reserved so 0 stays "empty").
.set RT_SHAPED, 0
.set RT_SHAPELESS, 1
.set RT_SMELTING, 2
.set RT_BLASTING, 3
.set RT_SMOKING, 4
.set RT_CAMPFIRE, 5
.set RT_STONECUTTING, 6
.set RT_SMITHING_TRANSFORM, 7
.set RT_SMITHING_TRIM, 8
.set RT_TRANSMUTE, 9
.set RT_SPECIAL, 10
.set RT_BREWING, 11

.set LT_NAME, 0         ; u32 string offset, "minecraft:blocks/stone"
.set LT_OFF, 4          ; u32 byte offset into SEC_LOOTDATA
.set LT_LEN, 8          ; u32
.set LT_SIZE, 16

.set EF_NAME, 0         ; u32
.set EF_COLOR, 4        ; u32 RGB
.set EF_CATEGORY, 8     ; u32 0 beneficial 1 harmful 2 neutral
.set EF_SIZE, 16

.set BI_NAME, 0         ; u32
.set BI_TEMP, 4         ; f32
.set BI_DOWNFALL, 8     ; f32
.set BI_FLAGS, 12       ; u32 1 has precipitation, 2 frozen temperature modifier
.set BI_GRASS, 16       ; u32 final RGB
.set BI_FOLIAGE, 20     ; u32
.set BI_WATER, 24       ; u32
.set BI_WATERFOG, 28    ; u32
.set BI_FOG, 32         ; u32
.set BI_SKY, 36         ; u32
.set BI_SIZE, 64

.set RG_NAME, 0         ; u32 "minecraft:particle_type"
.set RG_FIRST, 4        ; u32 into SEC_REGNAMES
.set RG_COUNT, 8        ; u32
.set RG_SIZE, 16
.set JF_NAME, 0         ; u32 "worldgen/noise_settings/overworld"
.set JF_OFF, 4          ; u32 into SEC_JSONDATA
.set JF_LEN, 8          ; u32
.set JF_SIZE, 16
.set LG_KEY, 0
.set LG_VAL, 4
.set LG_SIZE, 8

; ---------------------------------------------------------------- level
; LV2: a dimension. AUTH 1 = this process simulates it, 0 = a server does.
.set LVL_MINY, 0        ; i32
.set LVL_HEIGHT, 4      ; i32
.set LVL_DIM, 8         ; u32 0 overworld, 1 nether, 2 end, 3 other
.set LVL_AUTH, 12       ; u32
.set LVL_FLAGS, 16      ; u32 1 has skylight, 2 has ceiling, 4 ultrawarm (water evaporates), 8 the Nether's shades of faces (cardinal_light)
.set LVL_DIFFICULTY, 20 ; u32 0 peaceful, 1 easy, 2 normal, 3 hard
.set LVL_TIME, 24       ; i64 game time
.set LVL_DAYTIME, 32    ; i64
.set LVL_RAIN, 40       ; f32
.set LVL_THUNDER, 44    ; f32
.set LVL_SEED, 48       ; i64
.set LVL_RNG, 64        ; LR state (32 bytes): the level's random
.set LVL_CHUNKS, 96     ; pointer to its chunk map
.set LVL_ENTS, 104      ; pointer to its entity list
; The rooms above are those of the store, the same in every dimension. The dimension's own, by _dim_set:
.set LVL_DMINY, 112     ; i32 lowest block that can be there. Below it: air, and the void 64 further down
.set LVL_DHEIGHT, 116   ; i32
.set LVL_LOGICAL, 120   ; i32 height portals may use, from LVL_DMINY
.set LVL_AMBIENT, 124   ; f32 light without any source
.set LVL_SCALE, 128     ; f64 blocks of the overworld for one here
.set LVL_SIZE, 256
; Where somebody goes who changes the dimension (dimension.s)
.set DT_DIM, 0          ; u32 as LVL_DIM
.set DT_KIND, 4         ; u32 0 to DT_POS as it is
.set DT_POS, 8          ; f64[3]
.set DT_YAW, 32         ; f32 yaw, pitch
.set DT_PITCH, 36
.set DT_VEL, 40         ; f64[3] speed on arrival
.set DT_SIZE, 64
; DT_KIND
.set DTK_PLACE, 0       ; to DT_POS as it is
.set DTK_RESPAWN, 1     ; a new life; DT_POS is where to look for the bed or the world's spawn
.set DTK_HOME, 2        ; the bed or anchor was gone: on to the world's spawn
; _lvl_set flags, vanilla's values
.set UPD_NEIGHBORS, 1
.set UPD_CLIENTS, 2
.set UPD_NORENDER, 4
.set UPD_IMMEDIATE, 8
.set UPD_KNOWNSHAPE, 16
.set UPD_NODROPS, 32
.set UPD_MOVED, 64
.set UPD_ALL, 3

; ---------------------------------------------------------------- items and menus
; SK: item stack. Empty = SK_COUNT <= 0 or SK_ITEM == 0. SK_COMP owns a reference (_item_comp_retain/release).
.set SK_ITEM, 0         ; u32 item id
.set SK_COUNT, 4        ; i32
.set SK_DAMAGE, 8       ; i32
.set SK_FLAGS, 12       ; u32 reserved
.set SK_COMP, 16        ; pointer to other changed components (refcounted), 0 = none
.set SK_AUX, 24         ; u64 reserved
.set SK_SIZE, 32
; CM: refcounted component blob: a network/NBT-neutral compound in nbt.s's binary form
.set CM_REFS, 0         ; atomic u32
.set CM_LEN, 4          ; u32 bytes
.set CM_HASH, 8         ; u64 _rt_hash64 of the bytes
.set CM_BYTES, 16

; IV: player inventory, vanilla slot order: 0-8 hotbar, 9-35 main, 36-39 feet,legs,chest,head, 40 offhand
.set IV_SLOTS, 0        ; SK[41]
.set IV_SELECTED, 1312  ; u32 0..8
.set IV_CHANGED, 1316   ; u32 counter
.set IV_SIZE, 1344
.set IV_N, 41

; MN: an open menu. Slots are pointers, so chests, furnaces and the player inventory stay where they live.
.set MN_KIND, 0         ; u32 MK_*
.set MN_ID, 4           ; u32 container id
.set MN_STATE, 8        ; u32 state id
.set MN_NSLOTS, 12      ; u32
.set MN_CARRIED, 16     ; SK
.set MN_INV, 48         ; pointer to IV
.set MN_BE, 56          ; pointer to the block entity or 0
.set MN_LEVEL, 64       ; pointer to the level
.set MN_POS, 72         ; i32[3]
.set MN_FLAGS, 84       ; u32 1 creative
.set MN_DATA, 88        ; i32[16] synced data slots
.set MN_DRAG, 152       ; u32 state used by quick-craft
.set MN_DRAGMASK, 160   ; u64[2]
.set MN_CRAFT, 176      ; SK[10]: 0 result, 1-9 grid (also other station inputs)
.set MN_SLOTS, 512      ; MS[90]
.set MN_SIZE, 2688
.set MS_STACK, 0        ; SK*
.set MS_KIND, 8         ; u8 SLK_*
.set MS_ARG, 9          ; u8
.set MS_X, 10           ; i16 GUI pixel position
.set MS_Y, 12           ; i16
.set MS_SIZE, 16
.set SLK_NORMAL, 0
.set SLK_RESULT, 1      ; take only
.set SLK_ARMOR, 2       ; MS_ARG = IT_EQSLOT
.set SLK_OFFHAND, 3
.set SLK_FUEL, 4
.set SLK_FURNACE_OUT, 5
.set SLK_LOCKED, 6
.set SLK_MOUNT, 9       ; what an animal wears, mountmenu.s: MS_ARG = IT_EQSLOT. 7 and 8 are work.s's
.set MK_MOUNT, 22       ; its slots, then 3 rows of MN_DATA[0] columns; MN_DATA: mountmenu.s
.set MK_INVENTORY, 0
.set MK_CRAFTING, 1
.set MK_CHEST, 2        ; 9 x MN_DATA[0] rows
.set MK_FURNACE, 3
.set MK_BLAST, 4
.set MK_SMOKER, 5
.set MK_DISPENSER, 6
.set MK_HOPPER, 7
.set MK_SHULKER, 8
.set MK_STONECUTTER, 9
.set MK_ANVIL, 10
.set MK_ENCHANT, 11
.set MK_BREWING, 12
.set MK_GRINDSTONE, 13
.set MK_SMITHING, 14
.set MK_LOOM, 15
.set MK_CARTOGRAPHY, 16
.set MK_BEACON, 17
.set MK_MERCHANT, 18
.set MK_CREATIVE, 19
.set MK_CRAFTER, 20      ; slots: 9 grid, 27 main, 9 hotbar, result to look at; MN_DATA[0..8] 1 = switched off, [9] 1 = powered
.set MK_LECTERN, 21      ; slots: the book, to look at; MN_DATA[0] its page. No inventory
; click modes, vanilla's ContainerInput ordinals
.set CK_PICKUP, 0
.set CK_QUICK_MOVE, 1
.set CK_SWAP, 2
.set CK_CLONE, 3
.set CK_THROW, 4
.set CK_QUICK_CRAFT, 5
.set CK_PICKUP_ALL, 6

; ---------------------------------------------------------------- entities
; EN: every non-player entity and every other player. Pool of fixed-size records, never moved.
.set EN_ID, 0           ; i32 network id
.set EN_TYPE, 4         ; u32 entity type id
.set EN_FLAGS, 8        ; u32 EF2_*
.set EN_AGE, 12         ; i32 ticks
.set EN_UUID, 16        ; u64[2]
.set EN_POS, 32         ; f64[3]
.set EN_PREV, 56        ; f64[3] last tick
.set EN_VEL, 80         ; f64[3]
.set EN_YAW, 104        ; f32
.set EN_PITCH, 108
.set EN_HEADYAW, 112
.set EN_BODYYAW, 116
.set EN_PYAW, 120       ; previous tick
.set EN_PPITCH, 124
.set EN_PHEADYAW, 128
.set EN_PBODYYAW, 132
.set EN_WIDTH, 136      ; f32
.set EN_HEIGHT, 140
.set EN_FALL, 144       ; f64 fall distance
.set EN_FIRE, 152       ; i32 remaining fire ticks
.set EN_AIR, 156        ; i32
.set EN_HEALTH, 160     ; f32
.set EN_MAXHP, 164
.set EN_ABSORB, 168
.set EN_HURTTIME, 172   ; i32
.set EN_INVUL, 176      ; i32
.set EN_DEATHTIME, 180  ; i32
.set EN_LASTHURT, 184   ; f32
.set EN_SPEED, 188      ; f32 current movement speed
.set EN_MOVE, 192       ; f32[3] strafe, up, forward input
.set EN_LIMB, 204       ; f32 walk animation position, speed, previous speed
.set EN_LIMBSPD, 208
.set EN_LIMBPSPD, 212
.set EN_SWING, 216      ; i32
.set EN_NOACTION, 220   ; i32
.set EN_TARGET, 224     ; EN* or 1 for the local player, 0 none
.set EN_AI, 232         ; pointer to the AI state owned by the AI module, 0 = none
.set EN_STACK, 240      ; SK: item entity's stack, projectile's item, held item
.set EN_OWNER, 272      ; i32 network id
.set EN_PICKUP, 276     ; i32 pickup delay
.set EN_DATA0, 280      ; 5 u64 for the type's own state (fuse, slime size, wool colour, ...)
.set EN_EQUIP, 320      ; SK[6] mainhand, offhand, feet, legs, chest, head
.set EN_RNG, 512        ; LR (32 bytes)
.set EN_LEVEL, 544      ; LVL*
.set EN_NEXT, 552       ; pool link
.set EN_EXTRA, 560      ; 80 bytes for the module that owns the type
.set EN_SIZE, 640
.set EF2_ALIVE, 1
.set EF2_GROUND, 2
.set EF2_HCOLLIDE, 4
.set EF2_VCOLLIDE, 8
.set EF2_INWATER, 16
.set EF2_INLAVA, 32
.set EF2_NOGRAV, 64
.set EF2_BABY, 128
.set EF2_REMOTE, 256     ; moved by packets, not simulated
.set EF2_PERSIST, 512    ; never despawns
.set EF2_AGGRESSIVE, 1024
.set EF2_SNEAK, 2048
.set EF2_SPRINT, 4096
.set EF2_INVISIBLE, 8192
.set EF2_GLOWING, 16384
.set EF2_REMOVED, 32768
.set EF2_NAMED, 1<<16        ; its compound has a CustomName (entsave.s, entname.s)
.set EF2_NAMESHOWN, 1<<17    ; and CustomNameVisible is not 0

; VT: the local player's survival state (vitals.s)
.set VT_HEALTH, 0       ; f32
.set VT_ABSORB, 4       ; f32
.set VT_FOOD, 8         ; i32
.set VT_SAT, 12         ; f32
.set VT_EXH, 16         ; f32
.set VT_FOODTIMER, 20   ; i32
.set VT_AIR, 24         ; i32
.set VT_FIRE, 28        ; i32
.set VT_INVUL, 32       ; i32
.set VT_HURTTIME, 36    ; i32
.set VT_LASTHURT, 40    ; f32
.set VT_DEATHTIME, 44   ; i32
.set VT_XPLEVEL, 48     ; i32
.set VT_XPPROG, 52      ; f32
.set VT_XPTOTAL, 56     ; i32
.set VT_FROZEN, 60      ; i32
.set VT_ATKSTR, 64      ; i32 attack strength ticker
.set VT_USETICKS, 68    ; i32 item use remaining
.set VT_USEHAND, 72     ; i32
.set VT_SCORE, 76       ; i32
.set VT_NEFF, 80        ; u32
.set VT_CAUSE, 84       ; u32 last damage type id
.set VT_EFF, 96         ; EI[16]
.set VT_SPAWN, 352      ; i32[3] respawn, i32 has
.set VT_SPAWNDIM, 380   ; i32 its LVL_DIM
.set VT_HURTDIR, 368    ; f32 degrees: where the last hit came from, against the view (hurtDir)
.set VT_SIZE, 384
.set EI_ID, 0           ; u32 effect id
.set EI_AMP, 4          ; i32
.set EI_DUR, 8          ; i32 ticks, -1 infinite
.set EI_FLAGS, 12       ; u32 1 ambient, 2 particles, 4 icon
.set EI_SIZE, 16

; BE: block entity header. Type-specific data follows at BE_DATA.
.set BE_POS, 0          ; i32[3]
.set BE_TYPE, 12        ; u32 block entity type id
.set BE_STATE, 16       ; u32 block state id
.set BE_FLAGS, 20       ; u32 1 changed, 2 own name, 4 loot pending
.set BE_NEXT, 24        ; pointer: next in chunk
.set BE_NAME, 32        ; pointer to custom name text or 0
.set BE_NITEMS, 40      ; u32
.set BE_LEVEL, 48       ; LVL*
.set BE_DATA, 64        ; furnace: i32 lit left, lit total, cook progress, cook total (64..76), f32 xp 80,
                        ; speed 84, recipes used 88. Hopper: cooldown 64, last tick 72. Sign: pointer 64
.set BEC_OFF, 64         ; crafter: u32 bit per slot that is switched off
.set BEC_TRIG, 68        ; i32 "triggered" as it is saved
.set BEC_TICKS, 72       ; i32 ticks its block still shows that it crafts
.set BEC_SEEN, 76        ; u32 0 = just loaded, else 1 + the block's "triggered" when it last ticked
                        ; Beacon: i32 levels 64, u32 effects id + 1 at 68 and 72, pointer 80 to the beam as it stands
                        ; (0 = none): u32 sections, u32, then {u32 0xRRGGBB, i32 height} each, from the beacon up;
                        ; the last one goes on to the sky. It shows only while levels > 0
.set BE_KIND, 112       ; private to blockent.s, as is BE_RAW
.set BE_RAW, 120
.set BE_ITEMS, 128      ; SK[BE_NITEMS]

.endif
