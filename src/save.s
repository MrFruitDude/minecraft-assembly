; World save: chunks in Anvil region files and level.dat, in the format of data version 5141.
;
; Every call opens the region file, works from its header and closes it again. Nothing about a file
; is remembered between calls, so the free sectors always follow from the header as it is on disk.
; One lock covers the file work. Encoding and compression run outside it.
;
; A save reads the chunk's old record first and replaces only what the game owns: blocks, block entities, ticks. Every other
; entry of the chunk and its sections is copied as bytes. Height maps and light are left out, for the next game to make again.
; Files lie where 26.4.1 has them: <world>/dimensions/minecraft/overworld/region, players/data, data/minecraft.
;
; At this version block states are {id, properties} and the chunk status is `status` (the older
; Name, Properties and Status were renamed; Horizon's reader refuses a palette entry without id).
;
; What other modules own goes through _save_hooks, 0 by default, all on the main thread:
;   0  write a block entity   (const BE*, NW*, NULL): its compound as a list element      _be_write
;   1  read a block entity    (LVL*, const NV *compound) -> BE*, NULL = unknown            _be_read
;   2  add it to the level    (LVL*, BE*) -> 1, or 0 and it is lost                        _lvl_be_add
;   3  list a chunk's ticks   (const chunk*, w1 0 block 1 fluid, u32 *n) -> TICK[n]        _lvl_ticks
;   4  schedule a tick        (LVL*, x, y, z, w4 kind, w5 delay, w6 priority, w7 fluid)    _lvl_schedule_any
;   5  write the player       (NW*, const PL*): into the open player compound              _sv_nbt_write
;   6  read the player        (const NV *player, const PL*): at the end of _save_load_level _sv_nbt_read
;      The PL is that of the caller's LD, with what this module reads. _sv_enter comes before the load.
; An NV is valid during the call only. Block entities go through 1 and 2 only when both are set.
; What nobody reads is kept as bytes and written back: a block entity while its block is there, a
; player entry unless hook 5 writes that key or has left out one of sv_keys.
;
; _save_ws holds the world's own state (WS in contract.inc): difficulty, world spawn and cheats are in level.dat,
; wstate.s keeps clocks, weather, game rules and random sequences in the .dat files of data/minecraft with _save_dat_read and
; _save_dat_write. Entries of all these files that nobody writes stay.
;
; One world is open at a time, from _save_init to _save_close or the next _save_init. Both drop everything known about the world
; before; nothing is written while none is open. A new world gets its name and settings from _save_new, _save_name
; reads the name. The player's mode is GameType and playerGameType: both are written from PL_MODE, and the player's own
; wins when they are read (save.rs apply_player).
;
; Block entities and ticks of a chunk travel as one block of bytes, see CH_SIDE in contract.inc:
;   load:  _save_load_chunk (worker) -> CH_SIDE -> _save_adopt (main, once the chunk is in the map)
;   save:  _save_snapshot (main) -> CH_SNAP -> _save_chunk (worker) -> _save_snapshot_drop (main)
; Formats: reference/horizon/crates/horizon-client/src/save.rs, tick_list, read_ticks and encode_with.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.set DATA_VERSION, 5141
.set SECTOR, 4096
.set HEADER, 8192
.set MAX_NBT, 32 << 20          ; Horizon's Limits::saved
.set DIR_CAP, 768
.set PATH_CAP, 1024

; Layouts from nbt.s
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_BYTE, 1
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_BYTES, 7
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set TAG_LONGS, 12

; Block states met in palettes that the data pack does not have. Their chunks are left alone (-2).
.globl _save_elsewhere, _save_packs_fn
.zerofill __DATA,__common,_save_packs_fn,8,3    ; fn(NW* in the open "Data") or 0: writes "DataPacks" in place of the loaded one
.zerofill __DATA,__common,_save_elsewhere,4,2 ; i32 1 Nether, 2 End, 3 another one: _save_load_level said 0 only because the player is in a dimension _dim_can says no to
.globl _save_pldim
.zerofill __DATA,__common,_save_pldim,4,2 ; u32 dimension of the player _save_load_level loaded, as LVL_DIM
.globl _save_unknown
.zerofill __DATA,__common,_save_unknown,8,3
.globl _save_hooks, _save_ws
.if BI_SIZE - 64
    .error "BI_SIZE is not 64"
.endif
.set BIOME_PACK, 10             ; CH_BIOME from here on: biome id of the pack + 10 (biomecol.s)
.zerofill __DATA,__common,_save_hooks,7*8,3
; WS: the world's own state, see contract.inc. _save_init sets the defaults.
.zerofill __DATA,__common,_save_ws,WS_SIZE,3
; The root compound of the level.dat that was loaded, likewise. What nobody writes goes back into the file.
.zerofill __DATA,__bss,level_nbt,16,3
; The name _save_new has set, from malloc. 0: the one in level_nbt.
.zerofill __DATA,__bss,world_name,8,3
; The player compound that was loaded: {pointer to a whole root compound, u64 length}. Main thread.
.zerofill __DATA,__bss,player_nbt,16,3
.zerofill __DATA,__bss,player_id,16,3      ; u8 uuid[16] of the guest whose turn it is; 0 the world's own player
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _save_seat
_save_seat:
    .quad player_nbt, 16
    .quad player_id, 16
    .quad 0
.text
.zerofill __DATA,__bss,save_dir,DIR_CAP,3
; world_gen_settings.dat has the seed: its hash as _save_dat_write wants it.
.zerofill __DATA,__bss,gen_seen,8,3
.globl _dim_player
.zerofill __DATA,__common,_dim_player,4,2  ; u32 where the player is, 0..2. Whose folders are used says _dim_here (rt.s): workers may be at another one
; Chunks whose saved copy could not be read or is of a kind this game does not know: {i32 cx, cz}.
; They may be fine, so nothing may be saved over them. Under save_lock.
.zerofill __DATA,__bss,owner_next,32,3     ; u8 uuid[16] of the player, then what it is without an account
.zerofill __DATA,__bss,owner,32,3          ; the same for the open world
.zerofill __DATA,__bss,owner_moves,4,2     ; 1: this world's player still lies under the second one
.zerofill __DATA,__bss,kept,16,3           ; pointer, u64 count

.data
.p2align 3
world_fd: .quad -1              ; session.lock, held while the world is open
save_lock:                      ; PTHREAD_MUTEX_INITIALIZER
    .quad 0x32AAABA7
    .space 56
; Held from encoding to the end of the write, so that two saves of one chunk cannot finish in the
; wrong order. Picked by chunk position, always taken before save_lock.
chunk_locks:
    .rept 64
    .quad 0x32AAABA7
    .space 56
    .endr

; Player fields stored one to one: key, tag type, offset in PL. All are 32 bits and are copied as
; bits, so nothing is rounded.
.section __DATA,__const
.p2align 3
player_fields:
.macro FIELD key, type, offset
    .section __TEXT,__cstring,cstring_literals
Lfield\@: .asciz "\key"
    .section __DATA,__const
    .quad Lfield\@
    .long \type, \offset
.endm
    FIELD "Health", TAG_FLOAT, PL_HEALTH
    FIELD "SelectedItemSlot", TAG_INT, PL_SLOT
    FIELD "horizon_asm:flags", TAG_INT, PL_FLAGS
    FIELD "playerGameType", TAG_INT, PL_MODE
    FIELD "horizon_asm:eye", TAG_FLOAT, PL_EYE
    FIELD "horizon_asm:fall", TAG_FLOAT, PL_FALL
    FIELD "horizon_asm:bob", TAG_FLOAT, PL_BOB
    .quad 0
.macro KEYLIST label, list:vararg
\label:
.irp k, \list
    .section __TEXT,__cstring,cstring_literals
9:  .asciz "\k"
    .section __DATA,__const
    .quad 9b
.endr
    .quad 0
.endm
; Written here in any case
    KEYLIST own_keys, "DataVersion", "UUID", "Dimension", "Pos", "Motion", "Rotation", "PortalCooldown", "horizon_asm:hotbar", "horizon_asm:mode"
; Of level.dat's Data: written here, or stored elsewhere at this version (save.rs build_level_files)
    KEYLIST data_keys, "DataVersion", "version", "LevelName", "GameType", "Time", "WorldGenSettings", "Player", "LastPlayed", "horizon_asm:saved", "singleplayer_uuid", "Version", "difficulty_settings", "allowCommands", "initialized", "spawn", "DayTime", "SpawnX", "SpawnY", "SpawnZ", "SpawnAngle", "clearWeatherTime", "rainTime", "thunderTime", "raining", "thundering", "Difficulty", "hardcore", "DifficultyLocked", "GameRules"
    KEYLIST data_keys_dp, "DataPacks", "DataVersion", "version", "LevelName", "GameType", "Time", "WorldGenSettings", "Player", "LastPlayed", "horizon_asm:saved", "singleplayer_uuid", "Version", "difficulty_settings", "allowCommands", "initialized", "spawn", "DayTime", "SpawnX", "SpawnY", "SpawnZ", "SpawnAngle", "clearWeatherTime", "rainTime", "thunderTime", "raining", "thundering", "Difficulty", "hardcore", "DifficultyLocked", "GameRules"
    KEYLIST root_keys, "Data"
    KEYLIST gen_keys, "seed", "generate_structures", "bonus_chest", "dimensions"
; Of a chunk: written here, or only right for the blocks it was saved with. Horizon's GENERATED_KEYS (save.rs) but LastUpdate,
; which stays, and our older biomes. The game that reads the chunk works out Heightmaps and light again when they are absent.
    KEYLIST chunk_keys, "DataVersion", "xPos", "zPos", "yPos", "Status", "status", "retrogen", "below_zero_retrogen", "isLightOn", "sections", "block_entities", "Heightmaps", "block_ticks", "fluid_ticks", "entities", "CarvingMask", "PostProcessing", "horizon_asm:biomes"
    KEYLIST chunk_keys_st, "structures", "DataVersion", "xPos", "zPos", "yPos", "Status", "status", "retrogen", "below_zero_retrogen", "isLightOn", "sections", "block_entities", "Heightmaps", "block_ticks", "fluid_ticks", "entities", "CarvingMask", "PostProcessing", "horizon_asm:biomes"
    KEYLIST section_keys, "Y", "block_states", "BlockLight", "SkyLight"
    KEYLIST old_folders, "entities", "asm_chunks", "region"
; By SP_*
    KEYLIST folders, "", "/dimensions/minecraft/overworld", "/dimensions/minecraft/overworld/region", "/dimensions/minecraft/overworld/entities", "/dimensions/minecraft/overworld/asm_chunks", "/players/data", "/data/minecraft", "/dimensions/minecraft/overworld/data/minecraft"
    KEYLIST folders1, "", "/dimensions/minecraft/the_nether", "/dimensions/minecraft/the_nether/region", "/dimensions/minecraft/the_nether/entities", "/dimensions/minecraft/the_nether/asm_chunks", "/players/data", "/data/minecraft", "/dimensions/minecraft/the_nether/data/minecraft"
    KEYLIST folders2, "", "/dimensions/minecraft/the_end", "/dimensions/minecraft/the_end/region", "/dimensions/minecraft/the_end/entities", "/dimensions/minecraft/the_end/asm_chunks", "/players/data", "/data/minecraft", "/dimensions/minecraft/the_end/data/minecraft"
    KEYLIST dim_names, "minecraft:overworld", "minecraft:the_nether", "minecraft:the_end"
dim_folders: .quad folders, folders1, folders2
; Sections of the store that a dimension has, first and end (min_y and height in its dimension_type)
dim_sections: .long 0, NSECT, -MIN_Y/16, 16-MIN_Y/16, -MIN_Y/16, 16-MIN_Y/16
    KEYLIST diff_keys, "difficulty", "hardcore", "locked"
    KEYLIST difficulties, "peaceful", "easy", "normal", "hard"
; By BIOME_*, as in biomecol.s
    KEYLIST biome_names, "minecraft:ocean", "minecraft:beach", "minecraft:plains", "minecraft:forest", "minecraft:birch_forest", "minecraft:taiga", "minecraft:desert", "minecraft:snowy_plains", "minecraft:windswept_hills", "minecraft:swamp"
; Hook 5 leaves these out when they are empty
    KEYLIST sv_keys, "Inventory", "equipment", "EnderItems", "active_effects", "respawn", "RootVehicle", "ShoulderEntityLeft", "ShoulderEntityRight"
.text
.macro HOOK r, slot
    ADR x\r, _save_hooks
    ldr x\r, [x\r, #8*\slot]
.endm

; NBT calls on the writer at \w
.macro W_BEGIN w, key
    mov x0, \w
    CSTR x1, "\key"
    bl _nbtw_begin
.endm
.macro W_END w
    mov x0, \w
    bl _nbtw_end
.endm
.macro W_INT w, key, value
    mov x0, \w
    CSTR x1, "\key"
    mov w2, \value
    bl _nbtw_int
.endm
.macro W_FLAG key, value              ; a byte 0 or 1, into x20
    cmp \value, #0
    cset w2, ne
    mov x0, x20
    CSTR x1, "\key"
    bl _nbtw_byte
.endm
.macro W_STR w, key, value
    mov x0, \w
    CSTR x1, "\key"
    CSTR x2, "\value"
    bl _nbtw_string
.endm
; A number that is not 0 sets the word at \field of the WS at x23. Uses L_V.
.macro R_FLAG from, key, field
    R_GET L_V, \from, \key
    cbz w0, 98f
    add x0, sp, #L_V
    bl _nbtr_int
    cmp x0, #0
    cset w9, ne
    str w9, [x23, #\field]
98:
.endm
; w0 = type of \key in the compound at \from, the value goes to \out
.macro R_GET out, from, key
    add x0, sp, #\out
    add x1, sp, #\from
    CSTR x2, "\key"
    bl _nbtr_get
.endm

; _save_init(cstr dir) -> 0, -1 if the path is too long, -2 if another program has this world open,
; -3 if the folder cannot be written, -4 if it has chunks in both layouts (see layout), -5 or -6 if a whole save waits there (_set_open). Main thread, before the other calls. A world that another game saved last, or whose
; level.dat cannot be read, stays as it is but for session.lock. One of ours in the layout before 26.4.1 (region, entities and
; asm_chunks beside level.dat) moves its folders to where they belong; level.dat follows with the next _save_level.
; The world stays locked until _save_close, the next _save_init or the end of the program. The lock is Horizon's: an
; exclusive flock on session.lock. After an error no world is open.
FN _save_init
    ENTER PATH_CAP+16
    mov x20, x0
    bl _save_close
    ADR x9, _dim_place
    str wzr, [x9]
    ADR x9, _dim_player
    str wzr, [x9]
    ADR x21, world_fd
    mov x1, x20
    ADR x19, save_dir
    mov x0, x19
    mov x2, #DIR_CAP
    bl _strlcpy
    cmp x0, #DIR_CAP
    b.hs 8f
    mov x0, x19
    bl _rt_mkdirs
    ADR x22, owner_next
    ldp x9, x10, [x22]
    orr x9, x9, x10
    cbnz x9, 1f
    mov x0, #0
    CSTR x1, "Player"
    bl _save_owner
1:  ldp q0, q1, [x22]
    ADR x9, owner
    stp q0, q1, [x9]
    ADR x9, owner_moves
    str wzr, [x9]
    add x0, sp, #16
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    CSTR x3, "session.lock"
    bl _save_path
    mov x9, #0644
    str x9, [sp]
    add x0, sp, #16
    MOV32 x1, 0x1000302             ; O_CLOEXEC | O_CREAT | O_NOFOLLOW | O_RDWR
    bl _open
    mov w20, #-3
    tbnz w0, #31, 7f
    str w0, [x21]
    mov w1, #6                      ; LOCK_EX | LOCK_NB
    bl _flock
    cbz w0, 6f
    bl ___error
    ldr w9, [x0]
    mov w20, #-2
    cmp w9, #35                     ; EWOULDBLOCK. Any other error: a disk without locks.
    b.eq 7f
6:  ADR x0, save_dir                ; a save that was cut short, before anything is read
    bl _set_open
    mov w20, w0                     ; -3, -5 or -6
    cbnz w0, 7f
    bl Lrestore
    bl Lwhose
    cmp w0, #1                      ; also when another game of this version had our old layout open since: its chunks would be
    b.hi 5f                         ; out of sight. A world made by that game has nothing to move.
    bl Llayout
    mov w20, w0
    cbnz w0, 7f
5:  bl _set_begin
    mov w20, #0
    b 9f
8:  mov w20, #-1
7:  bl _save_close                  ; not ours, so nothing may be written there
9:  mov w0, w20
    LEAVE

; restore(): a program that was stopped between renaming level.dat to level.dat_old and the new file to level.dat (vanilla and
; Horizon save that way) leaves only the old one. It is given its name back, or the world would pass for a new one.
Lrestore:
    ENTER 2*PATH_CAP
    mov x0, sp
    bl Llevel_path
    mov x0, sp
    mov w1, #0
    bl _access
    cbz w0, 9f
    add x0, sp, #PATH_CAP
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    CSTR x3, "level.dat_old"
    bl _save_path
    add x0, sp, #PATH_CAP
    mov x1, sp
    bl Lcopy_file
9:  LEAVE

; layout() -> 0, -3 or -4: makes the folders of the overworld and moves those of our worlds before 26.4.1's layout into it, region
; last. level.dat is not changed here: with its Player and WorldGenSettings it can be read in either layout, by Horizon too, so
; the game may be stopped at any point; the next _save_init goes on. The first _save_level writes the new files.
; Where one of the folders has files in both places none is moved: -4. It would hide one half of the world.
Llayout:
    ENTER 2*PATH_CAP
    mov w20, #-3
    mov x0, sp
    bl _save_dim_dir
    mov x0, sp
    bl _rt_mkdirs
    mov x0, sp
    bl Llevel_path
    mov x0, sp
    mov w1, #0
    bl _access
    cbnz w0, 3f                     ; not one of ours: what lies there is somebody else's
    mov w22, #0                     ; first look at all of them, then move
0:  ADR x19, old_folders
1:  ldr x21, [x19], #8
    cbz x21, 2f
    mov x0, sp
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    mov x3, x21
    bl _save_path
    mov x0, sp
    mov w1, #0
    bl _access
    cbnz w0, 1b
    mov x0, sp
    bl _rmdir                       ; empty: nothing to move
    cbz w0, 1b
    add x0, sp, #PATH_CAP
    mov x1, #PATH_CAP
    mov w2, #SP_DIM
    mov x3, x21
    bl _save_path
    cbnz w22, 4f
    add x0, sp, #PATH_CAP
    bl _rmdir                       ; an empty one is not needed
    cbz w0, 1b
    bl ___error
    ldr w9, [x0]
    cmp w9, #66                     ; ENOTEMPTY
    b.ne 1b
    mov w20, #-4
    b 9f
4:  mov x0, sp
    add x1, sp, #PATH_CAP
    bl _rename                      ; takes the place of an empty folder, never of one with files
    cbz w0, 1b
    bl ___error
    ldr w9, [x0]
    cmp w9, #66                     ; ENOTEMPTY
    mov w10, #17                    ; EEXIST
    ccmp w9, w10, #4, ne
    mov w10, #-4
    csel w20, w10, w20, eq
    b 9f                            ; no empty region folder now, or the old one would be passed over from here on
2:  add w22, w22, #1
    cmp w22, #2
    b.lo 0b
3:  mov x0, sp
    mov x1, #PATH_CAP
    mov w2, #SP_REGION
    mov x3, #0
    bl _save_path
    mov x0, sp
    bl _rt_mkdirs
    mov w20, #0
9:  mov w0, w20
    LEAVE

; _save_path(char *out, x1 cap, w2 SP_*, x3 cstr name of a file in that folder, or NULL for the folder) -> its length, or -1 and an
; empty path when it does not fit or no world is open. The one place that knows where a world's files are. Any thread, from
; _save_init to _save_close.
FN _save_path
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w21, w2
    bl _dim_here
    mov w11, w0
    mov w2, w21
    mov x0, x19
    ADR x9, save_dir
    ldrb w10, [x9]
    cbz w10, 8f
    cmp w2, #SP_COUNT
    b.hs 8f
    ADR x10, dim_folders
    ldr x10, [x10, x11, lsl #3]
    ldr x10, [x10, w2, uxtw #3]
    CSTR x11, "/"
    CSTR x12, ""
    cmp x3, #0
    csel x11, x12, x11, eq
    csel x3, x12, x3, eq
    stp x9, x10, [sp]
    stp x11, x3, [sp, #16]
    CSTR x2, "%s%s%s%s"
    bl _snprintf
    sxtw x0, w0
    cmp x0, x20
    b.lo 9f
8:  mov x0, #-1
    cbz x20, 9f
    strb wzr, [x19]
9:  LEAVE

; _save_dim(w0 0 overworld, 1 nether, 2 end) -> 0, or -1 when its folder cannot be written: the dimension it was stays. From here
; on SP_DIM and what lies in it are that one's for the main thread and for jobs submitted from now on (_dim_place), chunks have its
; height, and _save_level writes it as the player's. _save_init begins with the overworld. Main thread.
; _save_dim_make(w0 dimension) -> 0/-1: only its folder, for a second level. Nothing else changes.
FN _save_dim
    ENTER
    mov w19, w0
    bl _save_dim_make
    cbnz w0, 9f
    ADR x9, _dim_place
    str w19, [x9]
    ADR x9, _dim_player
    str w19, [x9]
9:  LEAVE
FN _save_dim_make
    ENTER PATH_CAP
    mov w19, w0
    mov w20, #-1
    ADR x9, world_fd
    ldr w9, [x9]
    tbnz w9, #31, 9f
    cmp w19, #2
    b.hi 9f
    mov w0, w19
    bl _dim_as
    mov w22, w0
    mov x0, sp
    mov x1, #PATH_CAP
    mov w2, #SP_REGION
    mov x3, #0
    bl _save_path
    mov x21, x0
    mov w0, w22
    bl _dim_as
    tbnz x21, #63, 9f
    mov x0, sp
    bl _rt_mkdirs
    mov x0, sp
    mov w1, #7                      ; R_OK | W_OK | X_OK
    bl _access
    cmp w0, #0
    csetm w20, ne
9:  mov w0, w20
    LEAVE

; Lsecs() -> x9: {first, end} of its sections, of the dimension meant here. Keeps x0-x7
Lsecs:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _dim_here
    ADR x9, dim_sections
    add x9, x9, w0, uxtw #3
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lsame_dim(x0 chunk*) -> w0 1, or 0: it belongs to another dimension than the one whose folders are used here. It must not go there.
; The chunk has its own from its level, the thread from its job, so this finds a mistake of either
Lsame_dim:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x0, #CH_DIM]
    str w9, [sp, #16]
    bl _dim_here
    ldr w9, [sp, #16]
    cmp w0, w9
    cset w0, eq
.ifdef HARNESS
    b.eq 1f
    CSTR x0, "save.s: a chunk of another dimension"
    bl _rt_panic
1:
.endif
    ldp x29, x30, [sp], #32
    ret

; stands in for portal.s where that is not linked: i32 ticks until a portal takes the player again
.section __DATA,__data
.globl _port_cool
.weak_definition _port_cool
.p2align 2
_port_cool: .long 0
.text
; stands in for dimension.s where that is not linked: _dim_can(w0 dimension) -> 1 when a player can be there; and for ticket.s
.globl _dim_can, _tkt_save_all
.weak_definition _dim_can
.weak_definition _tkt_save_all
.p2align 2
_tkt_save_all:
_dim_can:
    mov w0, #0
    ret

; _save_dim_dir(buf of 1024): the folder of the dimension, with region, entities and asm_chunks in it. As _save_path.
FN _save_dim_dir
    mov x1, #PATH_CAP
    mov w2, #SP_DIM
    mov x3, #0
    b _save_path

; _save_owner(const u8 uuid[16] or NULL, cstr name): who plays, for the worlds that are opened from now on. The UUID is the signed-in
; account's, big-endian as the services send it; without one it is offline_uuid(name), as in Horizon. "Player" before the first
; call. An open world keeps the player it was opened with. Main thread.
FN _save_owner
    ENTER 160
    mov x19, x0
    ADR x20, owner_next
    str x1, [sp]
    add x0, sp, #16
    mov x1, #128
    CSTR x2, "OfflinePlayer:%s"
    bl _snprintf
    mov w9, #127
    cmp w0, w9
    csel w1, w0, w9, lo
    add x0, sp, #16
    add x2, x20, #16
    bl _CC_MD5
    ldrb w9, [x20, #16+6]           ; the marks of a UUID made from a name
    and w9, w9, #0x0f
    orr w9, w9, #0x30
    strb w9, [x20, #16+6]
    ldrb w9, [x20, #16+8]
    and w9, w9, #0x3f
    orr w9, w9, #0x80
    strb w9, [x20, #16+8]
    add x9, x20, #16
    cmp x19, #0
    csel x19, x19, x9, ne
    ldp x9, x10, [x19]
    stp x9, x10, [x20]
    LEAVE

; _save_owner_ids() -> x0 u8[2][16], big-endian: the UUID of the open world's player, then the one the name has without an account.
; Horizon gives what belongs to the second (pets, arrows) to the first as chunks load (entity_nbt::migrate_player_uuid).
FN _save_owner_ids
    ADR x0, owner
    ret

; _save_close(): forgets the world and lets go of session.lock. Call it once the last save has ended: after
; _stream_shutdown has returned 0. A second call does nothing. Main thread.
FN _save_close
    ENTER
    bl _set_close
    ADR x9, kept
    ldr x0, [x9]
    stp xzr, xzr, [x9]
    bl _free
    bl Lplayer_forget
    ADR x9, _save_ws
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    stp xzr, xzr, [x9, #32]
    stp xzr, xzr, [x9, #48]
    str xzr, [x9, #64]
    mov w10, #2
    str w10, [x9, #WS_DIFFICULTY]
    ADR x9, _save_unknown
    str xzr, [x9]
    ADR x9, gen_seen
    str xzr, [x9]
    ADR x9, save_dir
    strb wzr, [x9]
    ADR x9, world_fd
    ldr w0, [x9]
    mov w10, #-1
    str w10, [x9]
    tbnz w0, #31, 1f
    bl _close                       ; and with it the lock
1:  LEAVE

.macro NEED_WORLD                       ; to 9f with w23 = -1 when no world is open
    mov w23, #-1
    ADR x9, world_fd
    ldr w9, [x9]
    tbnz w9, #31, 9f
.endm

; _save_foreign() -> 0 when this game can go on with the open world and keep all that is in it, whoever saved it last;
; otherwise 2, 3 or -1 of whose()
FN _save_foreign
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lwhose
    cmp w0, #1
    csel w0, w0, wzr, ne
    ldp x29, x30, [sp], #16
    ret

; whose() -> whose level.dat the open world has:
;    0  this game wrote it last, or there is none
;    1  another game of this version did (vanilla 26.4.1, Horizon)
;    2  it is of another version of the game: only Minecraft can convert it
;    3  the overworld is not of the default type (flat, amplified, single biome, ...), which this game cannot continue
;   -1  it is there but cannot be read
; "horizon_asm:saved" is what tells: the LastPlayed this game wrote. Others keep the entry or drop it, but they change
; LastPlayed. Before it, the player in level.dat had "horizon_asm:flags". After _save_init, main thread.
.set F_ROOT, 0
.set F_DATA, 48
.set F_V, 96
.set F_LEN, 144
.set F_PATH, 160
Lwhose:
    ENTER F_PATH+PATH_CAP
    mov x21, #0
    mov w20, #-1
    ADR x9, world_fd
    ldr w9, [x9]
    tbnz w9, #31, 9f
    add x0, sp, #F_PATH
    bl Llevel_path
    add x0, sp, #F_PATH
    mov w1, #0                      ; F_OK
    bl _fs_access
    cbz w0, 1f
    bl ___error
    ldr w9, [x0]
    cmp w9, #2                      ; ENOENT
    csel w20, wzr, w20, eq
    b 9f
1:  add x0, sp, #F_PATH
    add x1, sp, #F_LEN
    bl Lread_dat
    cbz x0, 9f
    mov x21, x0
    mov x1, x0
    add x0, sp, #F_ROOT
    ldr x2, [sp, #F_LEN]
    bl _nbtr_root
    cbz w0, 9f
    R_GET F_DATA, F_ROOT, "Data"
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    mov w20, #2
    R_GET F_V, F_DATA, "DataVersion"
    cbz w0, 9f                      ; 1.8 and before
    add x0, sp, #F_V
    bl _nbtr_int
    mov w9, #DATA_VERSION
    cmp x0, x9
    b.ne 9f
    mov w20, #3
    bl Ldefault_type
    cbz w0, 9f
    mov w20, #1
    R_GET F_V, F_DATA, "horizon_asm:saved"
    cbz w0, 2f
    add x0, sp, #F_V
    bl _nbtr_int
    mov x22, x0
    R_GET F_V, F_DATA, "LastPlayed"
    cbz w0, 9f
    add x0, sp, #F_V
    bl _nbtr_int
    cmp x0, x22
    cset w20, ne
    b 9f
2:  R_GET F_V, F_DATA, "Player"
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    R_GET F_ROOT, F_V, "horizon_asm:flags"
    cmp w0, #0
    cset w20, eq
9:  mov x0, x21
    bl _free
    mov w0, w20
    LEAVE

; default_type() -> 1 when the overworld's generator is the default one, or nothing says otherwise. preset_generation.rs
; new_world_gen_settings: WorldPreset::Normal
Ldefault_type:
    ENTER 3*NV_SIZE                 ; [sp] the settings, then generator, then the value
    mov w20, #1
    mov x0, sp
    CSTR x1, "world_gen_settings"
    bl _save_dat_read
    mov x21, x0
    cbz x0, 9f
    R_GET 0, 0, "dimensions"
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    R_GET 0, 0, "minecraft:overworld"
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    R_GET NV_SIZE, 0, "generator"
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    mov w20, #0
.macro IS_STR from, key, text
    R_GET 2*NV_SIZE, \from, \key
    add x0, sp, #2*NV_SIZE
    CSTR x1, \text
    bl _nbtr_is
    cbz w0, 9f
.endm
    IS_STR NV_SIZE, "type", "minecraft:noise"
    IS_STR NV_SIZE, "settings", "minecraft:overworld"
    R_GET 0, NV_SIZE, "biome_source"
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    IS_STR 0, "type", "minecraft:multi_noise"
    IS_STR 0, "preset", "minecraft:overworld"
    mov w20, #1
9:  mov x0, x21
    bl _free
    mov w0, w20
    LEAVE

; read_dat(path, u64 *length) -> the unpacked bytes of that file, for _free, or NULL
Lread_dat:
    ENTER
    mov x19, x1
    bl _rt_read_file
    cbz x0, 9f
    mov x20, x0
    ldr x1, [x19]
    mov x2, x19
    mov x3, #MAX_NBT
    bl _nbt_inflate
    mov x21, x0
    mov x0, x20
    bl _free
    mov x0, x21
9:  LEAVE

; _save_new(PL *player or NULL, cstr name or NULL, w2 GM_*, w3 difficulty 0..3, w4 hardcore, w5 cheats): what a new world
; is called and how it is played. After _save_init and _player_init, before the first _save_level. The name is copied; NULL and ""
; are "World". Main thread.
FN _save_new
    ENTER
    mov x19, x1
    ADR x21, _save_ws
    cbz x0, 1f
    str w2, [x0, #PL_MODE]
1:  and w3, w3, #3
    str w3, [x21, #WS_DIFFICULTY]
    cmp w4, #0
    cset w9, ne
    str w9, [x21, #WS_HARDCORE]
    cmp w5, #0
    cset w9, ne
    str w9, [x21, #WS_COMMANDS]
    bl Lplayer_forget
    cbz x19, 9f
    ldrb w9, [x19]
    cbz w9, 9f
    mov x0, x19
    bl _strdup
    ADR x9, world_name
    str x0, [x9]
9:  LEAVE

; _save_name(char *buf, x1 cap) -> length of the world's name in buf, cut after a whole character when it is longer.
; After _save_load_level or _save_new. Main thread.
FN _save_name
    ENTER 96
    mov x19, x0
    mov x20, x1
    mov x22, #0
    ADR x9, world_name
    ldr x21, [x9]
    cbnz x21, 2f
    mov x0, sp
    bl Lold_root
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "Data"
    bl Lold_part
    CSTR x21, "World"
    ldr w9, [sp, #48+NV_TYPE]
    cbz w9, 2f
    mov x0, sp
    add x1, sp, #48
    CSTR x2, "LevelName"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 2f
    ldr w0, [sp, #NV_COUNT]
    add x0, x0, #1
    bl _rt_alloc
    mov x22, x0
    mov x21, x0
    mov x0, sp
    mov x1, x22
    ldr w2, [sp, #NV_COUNT]
    add x2, x2, #1
    bl _nbtr_str
2:  mov x0, x19
    mov x1, x21
    mov x2, x20
    bl _strlcpy
    cmp x0, x20
    b.lo 4f
    sub x0, x20, #1
3:  cbz x0, 4f                      ; back to the start of a character
    ldrb w9, [x21, x0]
    and w9, w9, #0xc0
    cmp w9, #0x80
    b.ne 4f
    sub x0, x0, #1
    b 3b
4:  strb wzr, [x19, x0]
    mov x19, x0
    mov x0, x22
    bl _free
    mov x0, x19
    LEAVE

; old_root(NV *out): the level.dat that was loaded. Type 0 when there is none.
Lold_root:
    str wzr, [x0, #NV_TYPE]
    ADR x9, level_nbt
    ldp x1, x2, [x9]
    cbz x1, 1f
    b _nbtr_root
1:  ret

; _save_level_get(NV *out, cstr key) -> w0 its type: that entry of "Data" in the level.dat that was loaded, 0 when there is none, as
; in a new world. A save does not change what it says. Valid until the next load or _save_close. Main thread.
FN _save_level_get
    ENTER 2*NV_SIZE
    mov x19, x0
    mov x20, x1
    str wzr, [x19, #NV_TYPE]
    mov x0, sp
    bl Lold_root
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "Data"
    bl Lold_part
    ldr w9, [sp, #NV_SIZE+NV_TYPE]
    mov w0, #0
    cbz w9, 1f
    mov x0, x19
    add x1, sp, #NV_SIZE
    mov x2, x20
    bl _nbtr_get
1:  LEAVE

; old_part(NV *out, const NV *from, key): the compound of that name. Type 0 when there is none.
Lold_part:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w9, [x1, #NV_TYPE]
    mov w0, #0
    cbz w9, 1f
    ldr x0, [sp, #16]
    bl _nbtr_get
1:  ldr x9, [sp, #16]
    cmp w0, #TAG_COMPOUND
    b.eq 2f
    str wzr, [x9, #NV_TYPE]
2:  ldp x29, x30, [sp], #32
    ret

; rest_but(NW *to, const NV *old, names up to a 0): the entries of old that are not among the names
Lrest_but:
    ENTER 80
    mov x19, x0
    mov x20, x2
    ldr w9, [x1, #NV_TYPE]
    cbz w9, 9f
    mov x0, sp
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #NI_SIZE
    mov x1, x20
    mov x2, #8
    bl Lkey_in
    cbnz w0, 1b
    mov x0, x19
    add x1, sp, #NI_SIZE
    bl _save_entry
    b 1b
9:  LEAVE

; find_kept(w0 cx, w1 cz) -> x0 its entry or 0, x1 the array, x2 the count, w3 what an entry has for cz: with the dimension, as every
; one has its own chunk there. Under save_lock.
Lfind_kept:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    bl _dim_here
    ldp w9, w1, [sp, #16]
    orr w1, w0, w1, lsl #2
    mov w0, w9
    mov w3, w1
    ldp x29, x30, [sp], #32
    ADR x9, kept
    ldp x10, x2, [x9]
    mov x9, x10
    mov x11, x2
1:  cbz x11, 2f
    ldp w12, w13, [x9]
    cmp w12, w0
    ccmp w13, w1, #0, eq
    b.eq 3f
    add x9, x9, #8
    sub x11, x11, #1
    b 1b
2:  mov x9, #0
3:  mov x0, x9
    mov x1, x10
    ret

; keep(w0 cx, w1 cz, w2 on): whether saves of this chunk are refused from now on. Under save_lock.
Lkeep:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    bl Lfind_kept
    mov w20, w3
    ADR x22, kept
    cbz w21, 2f
    cbnz x0, 9f
    mov x23, x2
    mov x0, x1
    add x1, x2, #1
    lsl x1, x1, #3
    bl _realloc
    cbnz x0, 1f
    CSTR x0, "out of memory"
    bl _rt_panic
1:  add x9, x0, x23, lsl #3
    stp w19, w20, [x9]
    add x23, x23, #1
    stp x0, x23, [x22]
    cmp x23, #1                     ; said once, or an old world would fill the log
    b.ne 9f
    CSTR x0, "save: some saved chunks cannot be read. They are left as they are, and changes there are not saved\n"
    bl _rt_log
    b 9f
2:  cbz x0, 9f
    sub x2, x2, #1                  ; the last entry takes its place
    ldr x9, [x1, x2, lsl #3]
    str x9, [x0]
    str x2, [x22, #8]
9:  LEAVE

; set_aside(cstr region path, w1 slot, w2 cx, w3 cz) -> 0 when a copy of the damaged region file exists. The first copy
; for a chunk stays. On APFS this takes no space or time. The chunk's own .mcc, if it has one, likewise. Under save_lock.
Lset_aside:
    ENTER PATH_CAP
    mov w19, w1
    mov w20, w2
    mov w21, w3
    bl Lcopy_aside
    cbnz w0, 9f
    mov x0, sp
    mov w1, w20
    mov w2, w21
    mov w3, #0
    bl Lmcc_path
    mov x0, sp
    mov w1, #0
    bl _fs_access
    cbnz w0, 8f
    mov x0, sp
    mov w1, w19
    bl Lcopy_aside
    b 9f
8:  mov w0, #0
9:  LEAVE

; copy_aside(path, w1 slot) -> 0 when path.damaged-<slot> exists
Lcopy_aside:
    ENTER PATH_CAP+48
    mov x19, x0
    stp x0, x1, [sp]
    add x0, sp, #32
    mov x1, #PATH_CAP+16
    CSTR x2, "%s.damaged-%d"
    bl _snprintf
    mov x0, x19
    add x1, sp, #32
    mov x2, #0
    MOV32 w3, 0x102000F             ; COPYFILE_CLONE: a clone, else a copy; never over a file
    bl _fs_copyfile
    cbz w0, 9f
    bl ___error
    ldr w9, [x0]
    cmp w9, #17                     ; EEXIST
    csetm w0, ne
9:  LEAVE

; region_path(buf of PATH_CAP, w1 cx, w2 cz) -> slot in the header
Lregion_path:
    ENTER 64
    mov x19, x0
    and w9, w1, #31
    and w10, w2, #31
    orr w20, w9, w10, lsl #5
    asr w10, w1, #5
    asr w11, w2, #5
    stp x10, x11, [sp]
    add x0, sp, #16
    mov x1, #48
    CSTR x2, "r.%d.%d.mca"
    bl _snprintf
    mov x0, x19
    mov x1, #PATH_CAP
    mov w2, #SP_REGION
    add x3, sp, #16
    bl _save_path
    mov w0, w20
    LEAVE

; mcc_path(buf of PATH_CAP, w1 cx, w2 cz, w3 1 for its temporary name): the file of a chunk of 256 sectors or more
; (horizon-world/src/region.rs external_path)
Lmcc_path:
    ENTER 64
    mov x19, x0
    sxtw x10, w1
    sxtw x11, w2
    stp x10, x11, [sp]
    CSTR x2, "c.%d.%d.mcc"
    CSTR x10, ".c.%d.%d.mcc.tmp"
    cmp w3, #0
    csel x2, x10, x2, ne
    add x0, sp, #16
    mov x1, #48
    bl _snprintf
    mov x0, x19
    mov x1, #PATH_CAP
    mov w2, #SP_REGION
    add x3, sp, #16
    bl _save_path
    LEAVE

; transfer(w0 fd, buf, len, offset, x4 pread or pwrite) -> 0 when all of it went through, else -1
Ltransfer:
    ENTER
    mov w19, w0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
1:  cbz x21, 8f
    mov w0, w19
    mov x1, x20
    mov x2, x21
    mov x3, x22
    blr x23
    cmp x0, #0
    b.gt 2f
    b.eq 7f                         ; end of file
    bl ___error
    ldr w9, [x0]
    cmp w9, #4                      ; EINTR
    b.eq 1b
7:  mov w0, #-1
    b 9f
2:  add x20, x20, x0
    add x22, x22, x0
    sub x21, x21, x0
    b 1b
8:  mov w0, #0
9:  LEAVE

; barrier(w0 fd): what was written before reaches the disk before what is written after. Without it
; a power cut could leave a header that points to sectors that never arrived. -> 0, or -1.
; File systems without barriers get a plain fsync.
Lbarrier:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    str xzr, [sp, #-16]!            ; fcntl is variadic
    mov w1, #85                     ; F_BARRIERFSYNC
    bl _fcntl
    mov sp, x29
    cmn w0, #1
    mov w0, #0
    b.ne 1f
    ldr w0, [sp, #16]
    bl _fsync
1:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- region files

; read_record(path, w1 slot, u64 out[3], w3 cx, w4 cz) -> 1 and out = {malloc'd NBT, length, compression byte}, or 2 if it is
; still compressed; 0 if the chunk is not there; -1 if the file or the record is damaged; -2 if it could not
; be read, or is compressed in a way this game does not know. Every length is checked against the file.
Lread_record:
    ENTER 160+PATH_CAP
    stp w3, w4, [sp, #144]          ; behind the struct stat
    mov w20, w1
    mov x21, x2
    mov w1, #0
    str xzr, [sp]
    bl _fs_open
    mov w19, w0
    tbz w0, #31, 1f
    bl ___error
    ldr w9, [x0]
    cmp w9, #2                      ; ENOENT
    mov w0, #-2
    csel w0, w0, wzr, ne
    b 9f
1:  mov w0, w19
    mov x1, sp                      ; struct stat, st_size at 96
    bl _fstat
    cbnz w0, 7f
    ldr x22, [sp, #96]
    mov w23, #0
    cbz x22, 8f                     ; an empty file holds no chunks
    mov w23, #-1
    cmp x22, #HEADER
    b.lt 8f
    mov w0, w19
    mov x1, sp
    mov x2, #4
    lsl x3, x20, #2
    GOT x4, _pread
    bl Ltransfer
    cbnz w0, 7f
    ldr w9, [sp]
    rev w9, w9
    mov w23, #0
    cbz w9, 8f
    mov w23, #-1
    ubfx x24, x9, #8, #24           ; first sector
    and w25, w9, #255               ; sector count
    cmp w24, #2
    b.lo 8f
    cbz w25, 8f
    lsl x24, x24, #12               ; in bytes
    lsl x25, x25, #12
    add x9, x24, #5
    cmp x9, x22
    b.hi 8f
    mov w0, w19                     ; u32 length, u8 compression
    mov x1, sp
    mov x2, #5
    mov x3, x24
    GOT x4, _pread
    bl Ltransfer
    cbnz w0, 7f
    ldr w26, [sp]
    rev w26, w26
    cbz w26, 8f
    add x9, x26, #4
    cmp x9, x25                     ; longer than its sectors
    b.hi 8f
    add x9, x9, x24
    cmp x9, x22                     ; longer than the file
    b.hi 8f
    ldrb w27, [sp, #4]              ; 1 gzip, 2 zlib, 3 none; 128 more: in its own .mcc file
    and w9, w27, #127
    cmp w9, #4                      ; LZ4
    b.eq 7f
    cmp w9, #127                    ; custom
    b.eq 7f
    sub w9, w9, #1
    cmp w9, #3
    b.hs 8f
    str x27, [x21, #16]
    tbnz w27, #7, 5f
    sub x26, x26, #1
    mov x0, x26
    bl _rt_alloc
    mov x28, x0
    mov w0, w19
    mov x1, x28
    mov x2, x26
    add x3, x24, #5
    GOT x4, _pread
    bl Ltransfer
    cbnz w0, 6f
    stp x28, x26, [x21]
4:  and w9, w27, #127
    cmp w9, #3
    mov w23, #1
    cinc w23, w23, ne
    b 8f
5:  add x0, sp, #160
    ldp w1, w2, [sp, #144]
    mov w3, #0
    bl Lmcc_path
    add x0, sp, #160
    add x1, x21, #8
    bl _rt_read_file
    str x0, [x21]
    cbz x0, 51f
    ldr x9, [x21, #8]
    cbnz x9, 4b
    bl _free                        ; empty
    b 8f
51: add x0, sp, #160                ; not there: as good as damaged
    mov w1, #0
    bl _fs_access
    cbz w0, 7f
    bl ___error
    ldr w9, [x0]
    cmp w9, #2
    b.eq 8f
    b 7f
6:  mov x0, x28
    bl _free
7:  mov w23, #-2
8:  mov w0, w19
    bl _close
    mov w0, w23
9:  LEAVE

; write_record(path, w1 slot, sectors ptr, w3 sector count, x4 temporary .mcc or 0, x5 the chunk's .mcc) -> 0 or -1
; With x4 the sectors are the stub of a chunk whose data is in that file: it gets its name between sectors and header.
; Without, an .mcc the chunk had goes once the header is on disk.
; Order matters: the new sectors never overlap any chunk the header names, this chunk's old copy
; included, and the header changes only once they are written. A failure or a crash at any point
; leaves the old chunk readable. The old sectors are free from the next write on, because no header
; entry names them any more.
Lwrite_record:
    ENTER HEADER+176
    add x9, sp, #HEADER>>12, lsl #12
    stp x4, x5, [x9, #160]
    mov x28, x0                     ; the path, 0 once a copy was made
    mov w20, w1
    mov x21, x2
    mov w22, w3
    mov w1, #0x202                  ; O_RDWR | O_CREAT
    mov x9, #0644
    str x9, [sp]
    bl _fs_open
    tbnz w0, #31, 7f
    mov w19, w0
    add x1, sp, #HEADER>>12, lsl #12
    bl _fstat
    cbnz w0, 6f
    add x9, sp, #HEADER>>12, lsl #12
    ldr x23, [x9, #96]              ; file size
    ; The header. A short one counts as far as it goes, the rest is empty.
    mov x0, sp
    mov x1, #HEADER
    bl _bzero
    mov x9, #HEADER
    cmp x23, x9
    csel x2, x23, x9, lo
    mov w0, w19
    mov x1, sp
    mov x3, #0
    GOT x4, _pread
    bl Ltransfer
    cbnz w0, 6f
    ; Map of used sectors, one byte each. An entry may claim up to 255 sectors past the end.
    add x24, x23, #SECTOR-1
    lsr x24, x24, #12
    mov x9, #2
    cmp x24, x9
    csel x24, x24, x9, hi
    add x24, x24, #256
    mov x0, x24
    bl _rt_alloc
    mov x25, x0
    mov w9, #0x0101
    strh w9, [x25]
    mov x26, #0
    mov x27, sp
1:  ldr w9, [x27, x26, lsl #2]
    rev w9, w9
    cbz w9, 3f
    ubfx x10, x9, #8, #24
    and w2, w9, #255
    lsl x11, x10, #12
    cmp w10, #2
    b.lo 2f
    cbz w2, 2f
    cmp x11, x23
    b.hs 2f
    add x0, x25, x10
    mov w1, #1
    bl _memset
    b 3f
2:  cbz x28, 10f                    ; an impossible entry: drop it, or it would point into chunks
    mov x0, x28                     ; written there later. Vanilla and Horizon do the same. The file
    mov w1, w26                     ; is copied first, as its chunk may still be in there.
    bl Lcopy_aside
    mov x28, #0
    cbz w0, 10f
    mov x0, x25
    bl _free
    b 6f
10: add x9, x27, x26, lsl #2
    str wzr, [x9]
    str wzr, [x9, #SECTOR]
3:  add x26, x26, #1
    cmp x26, #1024
    b.lo 1b
    ; First run of free sectors that is long enough. Everything past the map is free.
    mov x26, #2                     ; start of the run
    mov x9, #2
4:  sub x10, x9, x26
    cmp x10, x22
    b.hs 5f
    cmp x9, x24
    b.hs 5f
    ldrb w10, [x25, x9]
    add x9, x9, #1
    cbz w10, 4b
    mov x26, x9
    b 4b
5:  mov x0, x25
    bl _free
    add x9, x26, x22
    mov x10, #0x1000000             ; sector numbers have 24 bits
    cmp x9, x10
    b.hi 6f
    mov w0, w19
    mov x1, x21
    lsl x2, x22, #12
    lsl x3, x26, #12
    GOT x4, _pwrite
    bl Ltransfer
    cbnz w0, 6f
    mov w0, w19
    bl Lbarrier
    cbnz w0, 6f
    add x9, sp, #HEADER>>12, lsl #12
    ldp x0, x1, [x9, #160]
    cbz x0, 11f
    bl _fs_rename
    cbnz w0, 6f
    mov w0, w19
    bl Lbarrier
    cbnz w0, 6f
11: mov x0, #0
    bl _time
    rev w0, w0
    add x9, x27, x20, lsl #2
    ldr w23, [x9]                   ; what the header said of this chunk
    str w0, [x9, #SECTOR]
    orr w10, w22, w26, lsl #8
    rev w10, w10
    str w10, [x9]
    mov w0, w19
    mov x1, sp
    mov x2, #HEADER
    mov x3, #0
    GOT x4, _pwrite
    bl Ltransfer
    cbnz w0, 6f
    cbz w23, 13f
    mov w0, w19                     ; before anyone reuses the old sectors. A new chunk has none
    bl Lbarrier
    cbnz w0, 6f
13:
    add x9, sp, #HEADER>>12, lsl #12
    ldp x9, x0, [x9, #160]
    cbnz x9, 12f
    bl _fs_unlink                      ; most chunks have none
12:
    mov w0, w19
    bl _close
    cbz w0, 9f
    b 7f
6:  mov w0, w19
    bl _close
7:  bl _set_fail
9:  LEAVE

; ---------------------------------------------------------------- chunks

; state_nbt(NW*, w1 state): "id" and "properties" of a block state, into the compound that is open
Lstate_nbt:
    ENTER
    mov x19, x0
    mov w20, w1
    STATEREC 21, 20, 9
    ldrh w22, [x21, #ST_BLOCK]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x21, x0, x22, lsl #6        ; BK_SIZE
    ldr w0, [x21, #BK_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    ldrh w23, [x21, #BK_NPROPS]
    cbz w23, 9f
    mov w0, #SEC_PROPS
    mov x1, #0
    bl _pack_sec
    ldr w9, [x21, #BK_PROP0]
    add x22, x0, x9, lsl #4         ; PR_SIZE
    W_BEGIN x19, "properties"
1:  ldr w0, [x22, #PR_NAME]
    bl _pack_str
    mov x24, x0
    mov x1, x0
    mov w0, w20
    bl _st_get_str
    mov x2, x0
    mov x1, x24
    mov x0, x19
    bl _nbtw_string
    add x22, x22, #PR_SIZE
    subs w23, w23, #1
    b.ne 1b
    W_END x19
9:  LEAVE

; biome_name(w0 a value of CH_BIOME) -> cstr
Lbiome_name:
    ENTER 16
    mov w19, w0
    cmp w0, #BIOME_PACK
    b.lo 1f
    mov w0, #SEC_BIOMES
    mov x1, sp
    str xzr, [sp]
    bl _pack_sec
    sub w9, w19, #BIOME_PACK
    ldr x10, [sp]
    lsr x10, x10, #6                ; BI_SIZE
    cmp x9, x10
    b.hs 2f
    add x9, x0, x9, lsl #6
    ldr w0, [x9, #BI_NAME]
    bl _pack_str
    b 9f
2:  mov w19, #BIOME_PLAINS
1:  ADR x9, biome_names
    ldr x0, [x9, w19, uxtw #3]
9:  LEAVE

; biome_id(const NV *string) -> the CH_BIOME of that biome, plains when the pack does not have it
Lbiome_id:
    ENTER 128
    mov x1, sp
    mov x2, #128
    bl _nbtr_str
    mov w19, #BIOME_PLAINS
    tbnz x0, #63, 9f
    mov x0, sp
    bl _biome_find
    add w9, w0, #BIOME_PACK
    cmp w9, #255
    ccmp w0, #0, #8, ls             ; N set: lt
    csel w19, w9, w19, ge
9:  mov w0, w19
    LEAVE

; biomes_nbt(NW*, const u16 ids[4096] by y<<8 | z<<4 | x, w2 what to add for biome_name): "biomes" of a section. One index per
; block since 26.4 (paletted.rs Kind::BlockBiomes: as many bits as the palette needs).
.set B_IDS, 1024                ; an id from here on counts as 0; the pack has under a hundred
.set B_PAL, 0                   ; u16[B_IDS]
.set B_MAP, 2*B_IDS             ; u16[B_IDS], index + 1
.set B_WORDS, 4*B_IDS           ; 4096 indices of up to 10 bits
.set B_SIZE, B_WORDS+8192
Lbiomes_nbt:
    ENTER B_SIZE
    mov x19, x0
    mov x20, x1
    mov w23, w2
    add x0, sp, #B_MAP
    mov x1, #2*B_IDS
    bl _bzero
    mov w21, #0
    mov w9, #0
    add x10, sp, #B_MAP
    mov x11, sp
1:  ldrh w12, [x20, x9, lsl #1]
    cmp w12, #B_IDS
    csel w12, w12, wzr, lo
    ldrh w13, [x10, x12, lsl #1]
    cbnz w13, 2f
    strh w12, [x11, x21, lsl #1]
    add w21, w21, #1
    strh w21, [x10, x12, lsl #1]
2:  add w9, w9, #1
    cmp w9, #4096
    b.lo 1b
    W_BEGIN x19, "biomes"
    mov x0, x19
    CSTR x1, "palette"
    mov w2, #TAG_STRING
    mov w3, w21
    bl _nbtw_list
    mov w22, #0
3:  mov x9, sp
    ldrh w0, [x9, x22, lsl #1]
    add w0, w0, w23
    bl Lbiome_name
    mov x2, x0
    mov x0, x19
    mov x1, #0
    bl _nbtw_string
    add w22, w22, #1
    cmp w22, w21
    b.lo 3b
    cmp w21, #1
    b.eq 9f
    sub w9, w21, #1
    clz w9, w9
    mov w10, #32
    sub w9, w10, w9                 ; bits
    mov w10, #64
    udiv w10, w10, w9
    add x11, sp, #B_WORDS
    add x12, sp, #B_MAP
    mov w13, #0                     ; block
4:  mov x14, #0
    mov w15, #0
    mov w16, w10
5:  ldrh w17, [x20, x13, lsl #1]
    cmp w17, #B_IDS
    csel w17, w17, wzr, lo
    ldrh w17, [x12, x17, lsl #1]
    sub w17, w17, #1
    lsl x17, x17, x15
    orr x14, x14, x17
    add w15, w15, w9
    add w13, w13, #1
    cmp w13, #4096
    b.hs 6f
    subs w16, w16, #1
    b.ne 5b
6:  str x14, [x11], #8
    cmp w13, #4096
    b.lo 4b
    mov x0, x19
    CSTR x1, "data"
    add x2, sp, #B_WORDS
    sub x3, x11, x2
    lsr x3, x3, #3
    bl _nbtw_longs
9:  W_END x19
    LEAVE

; generated(const chunk*, w1 what it replaces, as in encode) -> u16[WORLD_H*256]: the pack's biome of every block, from the generator
; that made this chunk (free it); or 1: CH_BIOME says all there is. A whole chunk without biomes on disk and one with a BIOME_* are
; of our older generator, the biomes of today's would not fit them.
Lgenerated:
    ENTER
    mov x19, x0
    cmp w1, #1
    b.eq 8f
    ldrb w9, [x19, #CH_BIOME]
    cmp w9, #BIOME_PACK
    b.lo 8f
    MOV32 x0, WORLD_H*512
    bl _rt_alloc
    mov x20, x0
    ldp w0, w1, [x19, #CH_X]
    mov x2, x20
    GOT x16, _gen_biomes            ; a direct call would stay with the weak stub below
    blr x16
    cbz w0, 7f
    mov x0, x20
    LEAVE
7:  mov x0, x20
    bl _free
8:  mov x0, #1
    LEAVE

; stands in for worldgen.s where that is not linked
.globl _gen_biomes
.weak_definition _gen_biomes
.p2align 2
_gen_biomes:
    mov w0, #0
    ret

; encode(NW*, const chunk*, x2 its block entities and ticks as in CH_SNAP, x3 the NV of the chunk it replaces, w4 what that is
; as old_record says: 0 none, 1 whole, 2 unfinished): the chunk's NBT. What the old one has beyond our own keys goes in as it
; is: structures, biomes, entries of mods. The tables are on the heap, workers have small stacks.
; Never write an InhabitedTime of our own: entworld.s takes a chunk that has one for the work of another program and puts no
; animals there.
.set E_PAL, 0                   ; u16[4096], palette index -> state
.set E_CELLS, 8192              ; u16[4096], copy of the section
.set E_WORDS, 16384             ; 4096 indices of up to 12 bits
.set E_MAP, 24576               ; u16[65536], state -> palette index + 1, 0 = not in this section
.set E_SECS, E_MAP+131072       ; NV[NSECT], the old sections, type 0 = none
.set E_NV, E_SECS+NSECT*NV_SIZE ; two NVs
.set E_NI, E_NV+2*NV_SIZE
.set E_LIST, E_NI+NI_SIZE       ; NV of the old list, type 0 = none
.set E_BIO, E_LIST+NV_SIZE      ; NW: our own biomes, once made
.set E_SIZE, E_BIO+NW_SIZE
.if BK_SIZE - 64 || PR_SIZE - 16
    .error "pack record sizes changed"
.endif
Lencode:
    ENTER 32                        ; [sp] the NV, what it is, the block at E_SECS, generated() or 0 before it was asked
    stp x3, x4, [sp]
    str xzr, [sp, #24]
    mov x27, x2
    mov x19, x0
    mov x20, x1
    MOV32 x0, E_SIZE
    bl _rt_alloc                    ; zeroed
    mov x28, x0
    MOV32 x9, E_SECS
    add x9, x28, x9
    str x9, [sp, #16]
    W_BEGIN x19, ""
    W_INT x19, "DataVersion", #DATA_VERSION
    ldr w21, [x20, #CH_X]
    W_INT x19, "xPos", w21
    ldr w21, [x20, #CH_Z]
    W_INT x19, "zPos", w21
    bl Lsecs
    ldr w9, [x9]
    add w9, w9, #MIN_Y/16
    W_INT x19, "yPos", w9
    W_STR x19, "status", "minecraft:full"
    mov w25, #0                     ; old sections beyond our height that have blocks
    ldp x1, x9, [sp]
    ldr x26, [sp, #16]
    cmp w9, #1
    b.lo 29f
    b.eq 21f
    add x0, x26, #E_NV-E_SECS       ; its structures, unless the new bytes have some
    mov x1, x27
    CSTR x2, "structures"
    bl Lsnap_has
    cbnz w0, 24f
    add x0, x26, #E_NV-E_SECS
    ldr x1, [sp]
    CSTR x2, "structures"
    bl _nbtr_get
    cbz w0, 24f
    mov x0, x19
    add x1, x26, #E_NV-E_SECS
    bl _save_entry
24:
.irp key, blending_data             ; of an unfinished chunk
    add x0, x26, #E_NV-E_SECS
    ldr x1, [sp]
    CSTR x2, "\key"
    bl _nbtr_get
    cbz w0, 20f
    mov x0, x19
    add x1, x26, #E_NV-E_SECS
    bl _save_entry
20:
.endr
    b 29f
21: add x0, x26, #E_NV-E_SECS       ; structures come once
    mov x1, x27
    CSTR x2, "structures"
    bl Lsnap_has
    ldr x1, [sp]
    ADR x2, chunk_keys
    ADR x9, chunk_keys_st
    cmp w0, #0
    csel x2, x2, x9, eq
    mov x0, x19
    bl Lrest_but
    add x0, x26, #E_NV-E_SECS       ; who the chunk was born with stays until entworld.s has them on disk and takes the
    mov x1, x27                     ; list out (Lstrip): a program killed before that must find them here
    CSTR x2, "entities"
    bl Lsnap_has
    cbnz w0, 25f
    add x0, x26, #E_NV-E_SECS
    ldr x1, [sp]
    CSTR x2, "entities"
    bl _nbtr_get
    cbz w0, 25f
    mov x0, x19
    add x1, x26, #E_NV-E_SECS
    bl _save_entry
25: add x0, x26, #E_LIST-E_SECS
    ldr x1, [sp]
    CSTR x2, "sections"
    bl _nbtr_get
    add x0, x26, #E_NI-E_SECS
    add x1, x26, #E_LIST-E_SECS
    bl _nbtr_iter
22: bl Lold_section
    cbz w0, 29f
    tbz w1, #31, 23f
    add w25, w25, #1                ; beyond
    b 22b
23: add x9, x26, #E_NV-E_SECS
    mov w10, #NV_SIZE
    umaddl x10, w1, w10, x26
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    stp q0, q1, [x10]
    str q2, [x10, #32]
    b 22b
29: mov x0, x19
    CSTR x1, "sections"
    mov w2, #TAG_COMPOUND
    bl Lsecs
    ldp w21, w10, [x9]              ; section
    sub w3, w10, w21
    add w3, w3, w25
    bl _nbtw_list
    add x22, x20, #CH_BLOCKS
    add x22, x22, x21, lsl #13
1:  mov x0, x19
    mov x1, #0
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "Y"
    add w2, w21, #MIN_Y/16
    bl _nbtw_byte
    W_BEGIN x19, "block_states"
    ; The game may edit blocks during a save. Both passes below must see the same ones.
    add x26, x28, #E_CELLS
    mov x0, x26
    mov x1, x22
    mov x2, #8192
    bl _memcpy
    ; Palette in order of first use. The cells become palette indices.
    add x9, x28, #E_MAP
    mov w23, #0                     ; palette length
    mov x11, x26
    add x12, x26, #8192
    ADR x15, _st_count
    ldr w15, [x15]
3:  ldrh w13, [x11]
    cmp w13, w15
    csel w13, w13, wzr, lo          ; no such state: air
    ldrh w14, [x9, x13, lsl #1]
    cbnz w14, 4f
    strh w13, [x28, x23, lsl #1]    ; E_PAL
    add w23, w23, #1
    mov w14, w23
    strh w14, [x9, x13, lsl #1]
4:  sub w14, w14, #1
    strh w14, [x11], #2
    cmp x11, x12
    b.lo 3b
    mov x0, x19
    CSTR x1, "palette"
    mov w2, #TAG_COMPOUND
    mov w3, w23
    bl _nbtw_list
    mov x24, #0
5:  mov x0, x19
    mov x1, #0
    bl _nbtw_begin
    ldrh w1, [x28, x24, lsl #1]
    add x9, x28, #E_MAP
    strh wzr, [x9, x1, lsl #1]      ; clean for the next section
    mov x0, x19
    bl Lstate_nbt
    W_END x19
    add x24, x24, #1
    cmp x24, x23
    b.lo 5b
    ; Indices, low bits first, never split across words. A single-entry palette has no data.
    cmp w23, #1
    b.eq 12f
    sub w9, w23, #1
    clz w9, w9
    mov w10, #32
    sub w9, w10, w9                 ; bits needed, at least 4
    mov w10, #4
    cmp w9, w10
    csel w9, w9, w10, hi
    mov w10, #64
    udiv w10, w10, w9               ; per word
    mov x11, x26
    add x12, x26, #8192
    add x14, x28, #E_WORDS
8:  mov x15, #0
    mov w16, #0                     ; shift
    mov w17, w10
10: ldrh w2, [x11], #2
    lsl x2, x2, x16
    orr x15, x15, x2
    add w16, w16, w9
    cmp x11, x12
    b.hs 11f
    subs w17, w17, #1
    b.ne 10b
11: str x15, [x14], #8
    cmp x11, x12
    b.lo 8b
    mov x0, x19
    CSTR x1, "data"
    add x2, x28, #E_WORDS
    sub x3, x14, x2
    lsr x3, x3, #3
    bl _nbtw_longs
12: W_END x19                       ; block_states
    ldr x26, [sp, #16]
    mov w9, #NV_SIZE
    umaddl x24, w21, w9, x26
    ldr w9, [x24, #NV_TYPE]
    cbz w9, 14f
    mov x0, x19
    mov x1, x24
    ADR x2, section_keys
    bl Lrest_but                    ; the biomes among them
.irp key, biomes, noise_biomes
    add x0, x26, #E_NV-E_SECS
    mov x1, x24
    CSTR x2, "\key"
    bl _nbtr_get
    cbnz w0, 15f
.endr
14: ldr x9, [sp, #24]
    cbnz x9, 18f
    mov x0, x20
    ldr w1, [sp, #8]
    bl Lgenerated
    str x0, [sp, #24]
    mov x9, x0
18: cmp x9, #1
    b.eq 19f
    mov x0, x19
    add x1, x9, x21, lsl #13
    mov w2, #BIOME_PACK
    bl Lbiomes_nbt
    b 15f
19: add x24, x26, #E_BIO-E_SECS     ; the same for every section
    ldr x9, [x24, #NW_LEN]
    cbnz x9, 13f
    mov x0, x24
    bl _nbtw_init
    add x1, x28, #E_CELLS           ; done with
    add x9, x20, #CH_BIOME
    mov w10, #0
12: and w11, w10, #255
    ldrb w11, [x9, x11]
    strh w11, [x1, x10, lsl #1]
    add w10, w10, #1
    cmp w10, #4096
    b.lo 12b
    mov x0, x24
    mov w2, #0
    bl Lbiomes_nbt
13: mov x0, x19
    ldp x1, x2, [x24, #NW_BUF]
    bl _nbtw_raw
15: W_END x19                       ; section
    add x22, x22, #8192
    add w21, w21, #1
    bl Lsecs
    ldr w9, [x9, #4]
    cmp w21, w9
    b.lo 1b
    cbz w25, 17f
    ldr x26, [sp, #16]              ; those beyond, as they were
    add x0, x26, #E_NI-E_SECS
    add x1, x26, #E_LIST-E_SECS
    bl _nbtr_iter
16: bl Lold_section
    cbz w0, 17f
    tbz w1, #31, 16b
    add x9, x26, #E_NV-E_SECS
    ldp x1, x2, [x9]
    sub x2, x2, x1
    mov x0, x19
    bl _nbtw_raw
    b 16b
17: mov x0, x19                     ; the entries of that compound, without its head and end
    ldr x2, [x27], #8+3
    sub x2, x2, #4
    mov x1, x27
    bl _nbtw_raw
    W_END x19
    ldr x9, [sp, #16]
    add x0, x9, #E_BIO-E_SECS
    bl _nbtw_free
    ldr x0, [sp, #24]
    cmp x0, #1
    csel x0, x0, xzr, hi
    bl _free
    mov x0, x28
    bl _free
    LEAVE

; snap_has(NV*, const {u64 length, bytes} as in CH_SNAP, key) -> its type there, 0 = it has none
Lsnap_has:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x2
    add x1, x1, #8
    ldr x2, [x1, #-8]
    mov x0, sp
    bl _nbtr_root
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    mov x2, x20
    bl _nbtr_get
9:  LEAVE

; old_section(x26 = E_SECS) -> 0 at the end, else 1 and the next one that counts in E_NV: w1 its index, or -1 when it is beyond
; our height and has blocks. Those beyond without blocks hold only light.
Lold_section:
    ENTER
1:  add x0, x26, #E_NI-E_SECS
    add x1, x26, #E_NV-E_SECS
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    add x0, x26, #E_NV-E_SECS
    CSTR x1, "Y"
    bl Lint_of
    cbz w1, 1b
    sub w19, w0, #MIN_Y/16
    bl Lsecs
    ldp w9, w10, [x9]
    cmp w19, w9
    ccmp w19, w10, #0, ge
    b.lt 2f
    mov w19, #-1
    add x0, x26, #E_NV+NV_SIZE-E_SECS
    add x1, x26, #E_NV-E_SECS
    CSTR x2, "block_states"
    bl _nbtr_get
    cbz w0, 1b
2:  mov w0, #1
    mov w1, w19
9:  LEAVE

; ---------------------------------------------------------------- block entities and ticks

.macro TICKINT key, at
    mov x0, x19
    CSTR x1, "\key"
    ldrsw x2, [x20, #\at]
    bl _nbtw_int
.endm
; tick_nbt(NW*, const TICK*, const chunk*, w3 1 for a fluid): one element of a tick list
Ltick_nbt:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov x1, #0
    bl _nbtw_begin
    cbnz w22, 1f
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr w9, [x20, #TICK_KIND]
    add x9, x0, x9, lsl #6          ; BK_SIZE
    ldr w0, [x9, #BK_NAME]
    bl _pack_str
    mov x2, x0
    b 3f
    ; The fluid's name says whether it is a source: Minecraft runs a tick only if the fluid there has that name. (Horizon
    ; writes the source's for both.) Where the fluid has gone it is the source's too.
1:  mov x0, x21
    ldp w1, w2, [x20, #TICK_X]
    ldr w3, [x20, #TICK_Z]
    bl Lstate_at
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_FLUID]
    ldr w10, [x20, #TICK_KIND]
    orr w11, w10, #0x800
    cmp w9, w11
    and w9, w9, #255
    ccmp w9, w10, #0, ne
    cset w12, eq                    ; the same fluid, but no source
    CSTR x2, "minecraft:water"
    CSTR x13, "minecraft:flowing_water"
    CSTR x14, "minecraft:lava"
    CSTR x15, "minecraft:flowing_lava"
    cmp w12, #0
    csel x2, x2, x13, eq
    csel x14, x14, x15, eq
    cmp w10, #1
    csel x2, x2, x14, eq
3:  mov x0, x19
    CSTR x1, "i"
    bl _nbtw_string
    TICKINT "x", TICK_X
    TICKINT "y", TICK_Y
    TICKINT "z", TICK_Z
    TICKINT "t", TICK_DELAY
    TICKINT "p", TICK_PRIO
    W_END x19
    LEAVE

; state_at(const chunk*, w1 x, w2 y, w3 z) -> its block state, 0 above and below. Leaf.
Lstate_at:
    ldr x9, [x0, #CH_LVL]
    ldp w10, w11, [x9, #LVL_MINY]
    sub w10, w2, w10
    cmp w10, w11
    b.hs 1f
    and w1, w1, #15
    bfi w1, w3, #4, #4
    orr w1, w1, w10, lsl #8
    add x0, x0, #CH_BLOCKS
    ldrh w0, [x0, x1, lsl #1]
    ADR x9, _st_count
    ldr w9, [x9]
    cmp w0, w9
    csel w0, w0, wzr, lo
    ret
1:  mov w0, #0
    ret

; ke_stands(const chunk*, const KE*) -> 1 while the block of a kept entry is there
Lke_stands:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ldp w9, w2, [x1, #KE_X]
    ldr w3, [x1, #KE_Z]
    mov w1, w9
    bl Lstate_at
    STATEREC 9, 0, 10
    ldrh w9, [x9, #ST_BLOCK]
    ldr x1, [sp, #16]
    ldr w10, [x1, #KE_BLOCK]
    cmp w9, w10
    cset w0, eq
    ldp x29, x30, [sp], #32
    ret

; bytes(const chunk*) -> what CH_SNAP wants. Clears bit 0 of BE_FLAGS.
Lbytes:
    ENTER 48                        ; [sp] NW, [sp,#32] u32 n
    mov x19, x0
    ldr x9, [x19, #CH_SIDE]         ; not taken in yet: as it was loaded
    cbz x9, 1f
    ldr x20, [x9]
    add x0, x20, #8
    bl _rt_alloc
    mov x21, x0
    ldr x1, [x19, #CH_SIDE]
    add x2, x20, #8
    bl _memcpy
    mov x0, x21
    b 9f
1:  mov x0, sp
    bl _nbtw_init
    mov w20, #0                     ; anything at all
    ; Block entities
    mov w21, #0
    HOOK 22, 0
    cbz x22, 3f
    ldr x9, [x19, #CH_BE]
2:  cbz x9, 3f
    add w21, w21, #1
    ldr x9, [x9, #BE_NEXT]
    b 2b
3:  ldr x23, [x19, #CH_KEPT]
4:  cbz x23, 5f
    mov x0, x19
    mov x1, x23
    bl Lke_stands
    add w21, w21, w0
    ldr x23, [x23, #KE_NEXT]
    b 4b
5:  cbz w21, 20f
    mov x0, sp
    mov w20, #1
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "block_entities"
    mov w2, #TAG_COMPOUND
    mov w3, w21
    bl _nbtw_list
    cbz x22, 7f
    ldr x23, [x19, #CH_BE]
6:  cbz x23, 7f
    mov x0, x23
    GOT x16, _gw_be_save            ; the age of an End gateway
    blr x16
    mov x0, x23
    mov x1, sp
    mov x2, #0
    blr x22
    ldr w9, [x23, #BE_FLAGS]
    and w9, w9, #~1
    str w9, [x23, #BE_FLAGS]
    ldr x23, [x23, #BE_NEXT]
    b 6b
7:  ldr x23, [x19, #CH_KEPT]
8:  cbz x23, 20f
    mov x0, x19
    mov x1, x23
    bl Lke_stands
    cbz w0, 10f
    mov x0, sp
    add x1, x23, #KE_DATA
    ldr x2, [x23, #KE_LEN]
    bl _nbtw_raw
10: ldr x23, [x23, #KE_NEXT]
    b 8b
    ; Ticks
20: HOOK 22, 3
    cbz x22, 30f
    mov w21, #0
21: mov x0, x19
    mov w1, w21
    add x2, sp, #32
    str wzr, [x2]
    blr x22
    mov x23, x0
    ldr w24, [sp, #32]
    cbz w24, 24f
    cbnz w20, 22f
    mov w20, #1
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
22: mov x0, sp
    CSTR x1, "block_ticks"
    CSTR x9, "fluid_ticks"
    cmp w21, #0
    csel x1, x1, x9, eq
    mov w2, #TAG_COMPOUND
    mov w3, w24
    bl _nbtw_list
    mov x25, x23
23: mov x0, sp
    mov x1, x25
    mov x2, x19
    mov w3, w21
    bl Ltick_nbt
    add x25, x25, #TICK_SIZE
    subs w24, w24, #1
    b.ne 23b
24: mov x0, x23
    bl _free
    add w21, w21, #1
    cmp w21, #2
    b.lo 21b
30: ldr x9, [x19, #CH_POST]
    cbz x9, 32f
    cbnz w20, 31f
    mov w20, #1
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
31: mov x0, x19
    mov x1, sp
    bl Lsecs
    ldp w2, w3, [x9]
    GOT x16, _pg_put
    blr x16
32: ADR x0, _chunk_nothing
    cbz w20, 9f
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl Lpacked
9:  LEAVE

; packed(NW*) -> its bytes as {u64 length, bytes}. Frees the writer.
Lpacked:
    ENTER
    mov x19, x0
    ldr x20, [x19, #NW_LEN]
    add x0, x20, #8
    bl _rt_alloc
    mov x21, x0
    str x20, [x0], #8
    ldr x1, [x19, #NW_BUF]
    mov x2, x20
    bl _memcpy
    mov x0, x19
    bl _nbtw_free
    mov x0, x21
    LEAVE

; _save_snapshot(chunk*): takes down its block entities and ticks as they are now, for the next _save_chunk.
; Main thread, right after clearing CH_MODIFIED: a later change then marks the chunk again.
FN _save_snapshot
    ENTER
    mov x19, x0
    bl _save_snapshot_drop
    mov x0, x19
    bl Lbytes
    str x0, [x19, #CH_SNAP]
    LEAVE

; _save_snapshot_drop(chunk*): frees that. Main thread, when no save of the chunk runs.
FN _save_snapshot_drop
    ldr x9, [x0, #CH_SNAP]
    str xzr, [x0, #CH_SNAP]
    mov x0, x9
    b _chunk_bytes_free

; missing(const NV *root, const u16 *states, w2 the sections with blocks that have a block entity, w3 cx, w4 cz, NW *out)
; -> how many of those blocks have no entry in block_entities. out gets one with their type and place for each: older games
; left them out where they were as new, and a hopper needs the chest before anybody opens it. Block entities are optional in
; everything else (vanilla makes them the same way when it first looks at the block).
.set M_NV, 0
.set M_E, 48
.set M_NI, 96
.set M_SIZE, 128
Lmissing:
    ENTER M_SIZE
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov x24, x5
    mov w27, #0
    cbz w21, 9f
    MOV32 x0, WORLD_H*32
    bl _rt_alloc                    ; one bit per block: it has its entry
    mov x25, x0
    add x0, sp, #M_NV
    mov x1, x19
    CSTR x2, "block_entities"
    bl _nbtr_get
    add x0, sp, #M_NI
    add x1, sp, #M_NV
    bl _nbtr_iter
1:  add x0, sp, #M_NI
    add x1, sp, #M_E
    bl _nbtr_next
    cbz w0, 2f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
.irp r, x, y, z
    add x0, sp, #M_E
    CSTR x1, "\r"
    bl Lint_of
    cbz w1, 1b
.ifc \r, x
    and w26, w0, #15
.endif
.ifc \r, y
    sub w0, w0, #MIN_Y
    cmp w0, #WORLD_H
    b.hs 1b
    orr w26, w26, w0, lsl #8
.endif
.ifc \r, z
    bfi w26, w0, #4, #4
.endif
.endr
    lsr w9, w26, #3
    and w10, w26, #7
    mov w11, #1
    lsl w11, w11, w10
    ldrb w12, [x25, x9]
    orr w12, w12, w11
    strb w12, [x25, x9]
    b 1b
2:  mov w26, #0                     ; block
3:  lsr w9, w26, #12
    lsr w10, w21, w9
    cbz w10, 8f                     ; no such section from here on
    tbnz w10, #0, 4f
    add w9, w9, #1
    lsl w26, w9, #12
    b 3b
4:  ldrh w10, [x20, w26, uxtw #1]
    STATEREC 9, 10, 11
    ldr w11, [x9, #ST_FLAGS]
    tbz w11, #7, 6f                 ; SF_BLOCKENT
    lsr w12, w26, #3
    ldrb w12, [x25, x12]
    and w13, w26, #7
    lsr w12, w12, w13
    tbnz w12, #0, 6f
    ldrh w28, [x9, #ST_BLOCK]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x9, x0, x28, lsl #6         ; BK_SIZE
    ldrh w1, [x9, #BK_BETYPE]
    cbz w1, 6f
    sub w1, w1, #1
    CSTR x0, "minecraft:block_entity_type"
    bl _reg_name
    cbz x0, 6f
    mov x28, x0
    CSTR x1, "minecraft:piston"     ; a moving block without what it moves is nothing (MovingPistonBlock.newBlockEntity)
    bl _strcmp
    cbz w0, 6f
    add w27, w27, #1
    mov x0, x24
    mov x1, #0
    bl _nbtw_begin
    mov x0, x24
    CSTR x1, "id"
    mov x2, x28
    bl _nbtw_string
    and w9, w26, #15
    add w9, w9, w22, lsl #4
    W_INT x24, "x", w9
    lsr w9, w26, #8
    add w9, w9, #MIN_Y
    W_INT x24, "y", w9
    ubfx w9, w26, #4, #4
    add w9, w9, w23, lsl #4
    W_INT x24, "z", w9
    W_END x24
6:  add w26, w26, #1
    tst w26, #4095
    b.ne 4b
    cmp w26, #WORLD_H*256>>12, lsl #12
    b.lo 3b
8:  mov x0, x25
    bl _free
9:  mov w0, w27
    LEAVE

; side(const NV *root, and what missing wants: states, w2 sections, w3 cx, w4 cz) -> a CH_SIDE block with the lists of block
; entities and ticks, or 0 without any. Entities are in a record only until those of a new chunk are on disk themselves
; (_ew_born, which knows whether they came already)
Lside:
    ENTER 128                       ; [sp] NW, [sp,#32] NV, [sp,#80] NW of missing ones
    mov x19, x0
    add x5, sp, #80
    mov x0, x5
    mov x21, x1
    mov w22, w2
    mov w23, w3
    mov w24, w4
    bl _nbtw_init
    mov x0, x19
    mov x1, x21
    mov w2, w22
    mov w3, w23
    mov w4, w24
    add x5, sp, #80
    bl Lmissing
    mov w21, w0
    mov w20, #0
    mov x0, sp
    bl _nbtw_init
    cbz w21, 4f
    mov w20, #1
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #32
    mov x1, x19
    CSTR x2, "block_entities"
    bl _nbtr_get
    ldr w9, [sp, #32+NV_ELEM]
    cmp w0, #TAG_LIST
    ccmp w9, #TAG_COMPOUND, #0, eq
    ldr w22, [sp, #32+NV_COUNT]
    csel w22, w22, wzr, eq
    mov x0, sp
    CSTR x1, "block_entities"
    mov w2, #TAG_COMPOUND
    add w3, w22, w21
    bl _nbtw_list
    cbz w22, 3f
    mov x0, sp
    ldp x1, x2, [sp, #32+NV_PTR]
    sub x2, x2, x1
    bl _nbtw_raw
3:  mov x0, sp
    ldp x1, x2, [sp, #80+NW_BUF]
    bl _nbtw_raw
4:  add x0, sp, #80
    bl _nbtw_free
.irp key, block_entities, block_ticks, fluid_ticks, entities, PostProcessing
.ifc \key, block_entities
    cbnz w21, 1f
.endif
    add x0, sp, #32
    mov x1, x19
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 1f
    ldr w9, [sp, #32+NV_COUNT]
    cbz w9, 1f
.ifc \key, PostProcessing
    ldp x10, x11, [sp, #32+NV_PTR]  ; an empty list is five bytes, and most chunks have nothing but those
    sub x11, x11, x10
    add x9, x9, x9, lsl #2
    cmp x11, x9
    b.ls 1f
.endif
    cbnz w20, 2f
    mov w20, #1
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
2:  ldr x9, [sp, #32+NV_KEY]        ; the whole entry: type, u16 length, key, payload
    sub x1, x9, #3
    ldr x2, [sp, #32+NV_END]
    sub x2, x2, x1
    mov x0, sp
    bl _nbtw_raw
1:
.endr
    mov x0, #0
    cbz w20, 9f
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl Lpacked
9:  LEAVE

; _save_side_fill(chunk*, const u8 *entry, x2 length): completes CH_SIDE of a chunk that was just generated, before its first
; save: every block that has a block entity gets an entry if generating it left none (campfires, sculk: LevelChunk makes them when
; it first looks at the block), and `entry` (type, name, payload) goes in as it is. Any thread that owns the chunk
FN _save_side_fill
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x9, [x19, #CH_SIDE]
    ADR x10, _chunk_nothing
    cmp x9, #0
    csel x9, x10, x9, eq
    ldr x2, [x9], #8
    mov x1, x9
    mov x0, sp
    bl _nbtr_root
    cbz w0, Lfill_end
    ; which sections have such blocks
    add x22, x19, #CH_BLOCKS
    mov w23, #0
    mov w24, #0
1:  mov w12, #0
    add x13, x22, x24, lsl #13
    mov w14, #0                     ; the state before, which most are the same as
2:  ldrh w10, [x13, x12, lsl #1]
    cmp w10, w14
    b.eq 3f
    mov w14, w10
    STATEREC 9, 10, 11
    ldr w11, [x9, #ST_FLAGS]
    tbnz w11, #7, 4f                ; SF_BLOCKENT
3:  add w12, w12, #1
    cmp w12, #4096
    b.lo 2b
    b 5f
4:  mov w9, #1
    lsl w9, w9, w24
    orr w23, w23, w9
5:  add w24, w24, #1
    cmp w24, #WORLD_H/16
    b.lo 1b
    mov x0, sp
    mov x1, x22
    mov w2, w23
    ldp w3, w4, [x19, #CH_X]
    bl Lside
    mov x24, x0
    ; the entry goes before the end
    cbz x21, 7f
    ADR x9, _chunk_nothing
    cmp x24, #0
    csel x25, x9, x24, eq
    ldr x26, [x25], #8
    add x0, x26, x21
    add x0, x0, #8
    bl _rt_alloc
    mov x27, x0
    add x9, x26, x21
    str x9, [x27]
    add x0, x27, #8
    mov x1, x25
    sub x2, x26, #1
    bl _memcpy
    add x0, x27, #7
    add x0, x0, x26
    mov x1, x20
    mov x2, x21
    bl _memcpy
    add x9, x27, #7
    add x9, x9, x26
    strb wzr, [x9, x21]
    mov x0, x24
    bl _free
    mov x24, x27
7:  ldr x0, [x19, #CH_SIDE]
    str x24, [x19, #CH_SIDE]
    bl _free
Lfill_end:
    LEAVE

; int_of(const NV *compound, key) -> x0, w1 = 0 if it is absent or no integer
Lint_of:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    mov x2, x1
    mov x1, x0
    add x0, sp, #16
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #4
    mov w1, #0
    b.hs 1f
    add x0, sp, #16
    bl _nbtr_int
    mov w1, #1
1:  ldp x29, x30, [sp], #64
    ret

; entworld.s; tests without it have nobody
.globl _ew_born
.weak_definition _ew_born
_ew_born:
    mov w0, #-1
    ret
; gateway.s
.globl _gw_be_save
.weak_definition _gw_be_save
_gw_be_save:
    ret
; postgen.s; without it marks are dropped
.globl _pg_take, _pg_put
.weak_definition _pg_take
.weak_definition _pg_put
_pg_take:
_pg_put:
    ret
; structure.s; tests without it have no structures
.globl _sg_seen
.weak_definition _sg_seen
_sg_seen:
    ret

; _save_adopt(chunk*): creates the block entities, entities and ticks its load has found. Main thread, once, when the
; chunk is in its level's map. Does not count as a change.
.set A_ROOT, 0
.set A_LIST, 48
.set A_E, 96
.set A_V, 144
.set A_IT, 192
.set A_NAME, 224
FN _save_adopt
    ldr x9, [x0, #CH_SIDE]
    cbnz x9, 1f
    ret
1:  ENTER A_NAME+96
    mov x19, x0
    mov x20, x9
    str xzr, [x19, #CH_SIDE]
    ldr w21, [x19, #CH_MODIFIED]
    mov x0, sp
    add x1, x20, #8
    ldr x2, [x20]
    bl _nbtr_root
    cbz w0, 90f
    R_GET A_LIST, A_ROOT, "block_entities"
    cmp w0, #TAG_LIST
    b.ne 20f
    add x0, sp, #A_IT
    add x1, sp, #A_LIST
    bl _nbtr_iter
10: add x0, sp, #A_IT
    add x1, sp, #A_E
    bl _nbtr_next
    cbz w0, 20f
    cmp w0, #TAG_COMPOUND
    b.ne 10b
.macro POS key, reg
    add x0, sp, #A_E
    CSTR x1, "\key"
    bl Lint_of
    mov \reg, w0
    cbz w1, 10b
.endm
    POS "x", w22
    POS "y", w23
    POS "z", w24
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl Lstate_at
    STATEREC 9, 0, 10
    ldr w10, [x9, #ST_FLAGS]
    tbz w10, #7, 10b                ; SF_BLOCKENT: nothing here has one, as in vanilla
    ldrh w25, [x9, #ST_BLOCK]
    HOOK 26, 1
    HOOK 27, 2
    cbz x26, 12f
    cbz x27, 12f
    ldp w9, w10, [x19, #CH_X]       ; elsewhere: the reader would put it there
    cmp w9, w22, asr #4
    b.ne 12f
    cmp w10, w24, asr #4
    b.ne 12f
    ldr x0, [x19, #CH_LVL]
    add x1, sp, #A_E
    blr x26
    cbz x0, 12f
    mov x1, x0
    ldr x0, [x19, #CH_LVL]
    blr x27
    b 10b
    ; Kept as it is. A second one at the same place replaces the first.
12: and w22, w22, #15
    and w24, w24, #15
    ldp w9, w10, [x19, #CH_X]
    orr w22, w22, w9, lsl #4
    orr w24, w24, w10, lsl #4
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _chunk_unkeep
    ldp x26, x9, [sp, #A_E+NV_PTR]
    sub x27, x9, x26
    add x0, x27, #KE_DATA
    bl _rt_alloc
    mov x28, x0
    stp w22, w23, [x28, #KE_X]
    stp w24, w25, [x28, #KE_Z]
    str x27, [x28, #KE_LEN]
    add x0, x28, #KE_DATA
    mov x1, x26
    mov x2, x27
    bl _memcpy
    add x9, x19, #CH_KEPT           ; at the end
13: ldr x10, [x9]
    cbz x10, 14f
    mov x9, x10
    b 13b
14: str x28, [x9]
    b 10b
    ; who a new chunk comes with, from the generator: entworld.s takes them once in the life of a chunk
20: R_GET A_LIST, A_ROOT, "entities"
    cmp w0, #TAG_LIST
    b.ne 201f
    ldr x0, [x19, #CH_LVL]
    ldp w1, w2, [x19, #CH_X]
    add x3, sp, #A_LIST
    GOT x16, _ew_born
    blr x16
201: mov x0, x19
    mov x1, sp
    bl Lsecs
    ldr w2, [x9]
    GOT x16, _pg_take               ; blocks the generator marked
    blr x16
    HOOK 28, 4
    cbz x28, 90f
    mov w27, #0                     ; 1 for fluids
21: add x0, sp, #A_LIST
    mov x1, sp
    CSTR x2, "block_ticks"
    CSTR x9, "fluid_ticks"
    cmp w27, #0
    csel x2, x2, x9, eq
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 29f
    add x0, sp, #A_IT
    add x1, sp, #A_LIST
    bl _nbtr_iter
22: add x0, sp, #A_IT
    add x1, sp, #A_E
    bl _nbtr_next
    cbz w0, 29f
    cmp w0, #TAG_COMPOUND
    b.ne 22b
    ; What it is for
    R_GET A_V, A_E, "i"
    cmp w0, #TAG_STRING
    b.ne 22b
    cbnz w27, 23f
    add x0, sp, #A_V
    add x1, sp, #A_NAME
    mov x2, #96
    bl _nbtr_str
    tbnz x0, #63, 22b
    add x0, sp, #A_NAME
    bl _blk_find
    mov w26, w0
    tbnz w0, #31, 22b
    b 25f
23:
.irp k, 1, 2
.irp flow, 0, 1
    add x0, sp, #A_V
.if \k == 1
.if \flow
    CSTR x1, "minecraft:flowing_water"
.else
    CSTR x1, "minecraft:water"
.endif
.else
.if \flow
    CSTR x1, "minecraft:flowing_lava"
.else
    CSTR x1, "minecraft:lava"
.endif
.endif
    bl _nbtr_is
    mov w26, #\k
    cbnz w0, 25f
.endr
.endr
    b 22b
.macro TPOS key, reg
    add x0, sp, #A_E
    CSTR x1, "\key"
    bl Lint_of
    mov \reg, w0
    cbz w1, 22b
.endm
25: TPOS "x", w22
    TPOS "y", w23
    TPOS "z", w24
    ldp w9, w10, [x19, #CH_X]
    cmp w9, w22, asr #4
    b.ne 22b
    cmp w10, w24, asr #4
    b.ne 22b
    add x0, sp, #A_E
    CSTR x1, "p"
    bl Lint_of
    cmp w1, #0
    csel w25, w0, wzr, ne
    add x0, sp, #A_E
    CSTR x1, "t"
    bl Lint_of
    cmp w1, #0
    csel w5, w0, wzr, ne
    ldr x0, [x19, #CH_LVL]
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w26
    mov w6, w25
    mov w7, w27
    blr x28
    b 22b
29: add w27, w27, #1
    cmp w27, #2
    b.lo 21b
90: str w21, [x19, #CH_MODIFIED]
    mov x0, x20
    bl _free
    LEAVE

; _save_chunk(const chunk*) -> 0 or -1, also when its saved copy must not be replaced. MT. Does not touch
; the chunk, so clearing CH_MODIFIED is the caller's job, before the call: an edit during it then marks the
; chunk again. Block entities and ticks are those of _save_snapshot. Without one they are read here, which
; only the main thread may ask for.
; OR: what old_record found
.set OR_ROOT, 0                 ; NV
.set OR_BYTES, 48               ; to be freed
.set OR_CODEC, 56               ; its compression byte, 0 when there is nothing
.set OR_SIZE, 64
.set SC_NW, 0
.set SC_LEN, 32
.set SC_OLD, 48                 ; OR
.set SC_PATH, SC_OLD+OR_SIZE
.set SC_MCC, SC_PATH+PATH_CAP
.set SC_TMP, SC_MCC+PATH_CAP
.set SC_RK, SC_TMP+PATH_CAP
; RK: one entry of a record that changes, for _save_entry_set
.set RK_AT, 0                   ; i32 cx, cz
.set RK_KEY, 8                  ; cstr
.set RK_BYTES, 16               ; the whole entry, 0 = it goes
.set RK_LEN, 24
.set RK_MAKE, 32                ; u32 1: also where there is no record yet
.set RK_SIZE, 48
FN _save_chunk
    mov x1, #0
Lsave_record:                       ; (chunk*, 0) or (RK* - CH_X, RK*)
    ENTER SC_RK+16
    str x1, [sp, #SC_RK]
    ADR x9, world_fd
    ldr w9, [x9]
    tbz w9, #31, 1f
    mov w0, #-1                     ; no world is open
    LEAVE
1:  mov x19, x0
    cbnz x1, 11f
    bl Lsame_dim
    cbnz w0, 11f
    mov w0, #-1
    LEAVE
11: ldp w9, w10, [x19, #CH_X]
    and w9, w9, #7
    and w10, w10, #7
    orr w9, w9, w10, lsl #3
    ADR x24, chunk_locks
    add x24, x24, x9, lsl #6        ; 64 bytes each
    mov x0, x24
    bl _pthread_mutex_lock
    mov w23, #-1
    mov x20, #0                     ; what goes into the sectors
    add x0, sp, #SC_PATH
    ldp w1, w2, [x19, #CH_X]
    bl Lregion_path
    mov w22, w0
    add x0, sp, #SC_OLD
    add x1, sp, #SC_PATH
    mov w2, w22
    ldp w3, w4, [x19, #CH_X]
    bl Lold_record
    mov w27, w0
    tbnz w0, #31, 9f
    mov x0, sp
    bl _nbtw_init
    ldr x3, [sp, #SC_RK]
    cbz x3, Lsr_whole
    mov x0, sp
    add x1, sp, #SC_OLD
    mov w2, w27
    bl Lrekey
    cbnz w0, Lsr_put
    mov w23, #0                     ; it is so already
    b 8f
Lsr_whole:
    ldr x25, [x19, #CH_SNAP]
    mov x26, #0                     ; one of our own
    cbnz x25, 1f
    mov x0, x19
    bl Lbytes
    mov x25, x0
    mov x26, x0
1:  mov x0, sp
    mov x1, x19
    mov x2, x25
    add x3, sp, #SC_OLD
    mov w4, w27
    bl Lencode
    mov x0, x26
    bl _chunk_bytes_free
Lsr_put:
    ldr x9, [sp, #SC_NW+NW_LEN]     ; more could not be read again
    MOV32 x10, MAX_NBT
    cmp x9, x10
    b.hi 8f
    ldp x0, x1, [sp, #SC_NW+NW_BUF]
    add x2, sp, #SC_LEN
    mov w3, #0
    mov x4, #5
    bl _nbt_deflate
    mov x20, x0
    cbz x20, 8f
    ldr x9, [sp, #SC_LEN]
    add w10, w9, #1                 ; the length counts the compression byte
    rev w10, w10
    str w10, [x20]
    mov w10, #2                     ; zlib
    strb w10, [x20, #4]
    add x9, x9, #SECTOR
    add x9, x9, #4
    lsr x21, x9, #12
    add x0, sp, #SC_MCC
    ldp w1, w2, [x19, #CH_X]
    mov w3, #0
    bl Lmcc_path
    mov x28, #0
    cmp x21, #255                   ; more goes to a file of its own
    b.ls 3f
    ; The data first, under a temporary name. When there is such a file already it keeps its compression: until the new
    ; header is on disk the old stub still says what is in it.
    add x28, sp, #SC_TMP
    mov x0, x28
    ldp w1, w2, [x19, #CH_X]
    mov w3, #1
    bl Lmcc_path
    ldr w25, [sp, #SC_OLD+OR_CODEC]
    tst w25, #128
    mov w9, #130
    csel w25, w25, w9, ne
    cmp w25, #130
    b.eq 2f
    mov x0, x20
    bl _free
    mov x20, #0
    ldp x0, x1, [sp, #SC_NW+NW_BUF]
    str x1, [sp, #SC_LEN]
    cmp w25, #129
    b.ne 21f                        ; not compressed
    add x2, sp, #SC_LEN
    mov w3, #1
    mov x4, #5
    bl _nbt_deflate
    mov x20, x0
    cbz x20, 8f
2:  add x0, x20, #5
21: mov x1, x0
    mov x0, x28
    ldr x2, [sp, #SC_LEN]
    bl _rt_write_file
    mov w26, w0
    mov x0, x20
    bl _free
    mov x20, #0
    cbnz w26, 8f
    mov x0, #SECTOR                 ; the stub: length 1, and where to look
    bl _rt_alloc
    mov x20, x0
    mov w9, #1<<24
    str w9, [x20]
    strb w25, [x20, #4]
    mov w21, #1
3:  ADR x0, save_lock
    bl _pthread_mutex_lock
    ldp w0, w1, [x19, #CH_X]
    bl Lfind_kept
    cbnz x0, 7f                     ; w23 is -1
    add x0, sp, #SC_PATH
    mov w1, w22
    mov x2, x20
    mov w3, w21
    mov x4, x28
    add x5, sp, #SC_MCC
    bl Lwrite_record
    mov w23, w0
7:  ADR x0, save_lock
    bl _pthread_mutex_unlock
    cbz w23, 8f
    cbz x28, 8f
    mov x0, x28
    bl _fs_unlink
8:  mov x0, x20
    bl _free
    mov x0, sp
    bl _nbtw_free
9:  ldr x0, [sp, #SC_OLD+OR_BYTES]
    bl _free
    mov x0, x24
    bl _pthread_mutex_unlock
    mov w0, w23
    LEAVE

; _save_entry_set(w0 cx, w1 cz, x2 cstr key, x3 const u8 *entry or 0, x4 its length, w5 make) -> 0 or -1 as _save_chunk. Changes
; one entry of a chunk's record, given whole as _save_entry writes one, and nothing else; without bytes it goes. What is so
; already is not written. Where there is no record: with make = 1 one of an unfinished chunk that has only this (for the starts
; of structures: status structure_starts), else nothing. MT, the chunk need not be loaded.
FN _save_entry_set
    stp x29, x30, [sp, #-(RK_SIZE+16)]!
    mov x29, sp
    stp w0, w1, [sp, #16+RK_AT]
    stp x2, x3, [sp, #16+RK_KEY]
    str x4, [sp, #16+RK_LEN]
    str w5, [sp, #16+RK_MAKE]
    add x1, sp, #16
    sub x0, x1, #CH_X
    bl Lsave_record
    ldp x29, x30, [sp], #RK_SIZE+16
    ret

; rekey(NW*, const OR*, w2 what old_record said, const RK*) -> 1 and the new record's NBT, 0 nothing has to be written
Lrekey:
    ENTER NV_SIZE+16
    mov x19, x0
    mov x20, x1
    mov x22, x3
    ldp x23, x24, [x22, #RK_BYTES]
    cbz w2, 5f
    mov x0, sp
    ldr x2, [x22, #RK_KEY]
    stp x2, xzr, [sp, #NV_SIZE]
    bl _nbtr_get
    cbnz w0, 1f
    cbz x23, 8f                     ; it was not there
    b 2f
1:  cbz x23, 2f
    ldr x0, [sp, #NV_KEY]
    sub x0, x0, #3
    ldr x2, [sp, #NV_END]
    sub x2, x2, x0
    cmp x2, x24
    b.ne 2f
    mov x1, x23
    bl _memcmp
    cbz w0, 8f
2:  W_BEGIN x19, ""
    mov x0, x19
    mov x1, x20                     ; OR_ROOT
    add x2, sp, #NV_SIZE
    bl Lrest_but
    cbz x23, 7f
    b 6f
5:  cbz x23, 8f
    ldr w9, [x22, #RK_MAKE]
    cbz w9, 8f
    W_BEGIN x19, ""
    W_INT x19, "DataVersion", #DATA_VERSION
    ldr w21, [x22, #RK_AT]
    W_INT x19, "xPos", w21
    ldr w21, [x22, #RK_AT+4]
    W_INT x19, "zPos", w21
    bl Lsecs
    ldr w9, [x9]
    add w9, w9, #MIN_Y/16
    W_INT x19, "yPos", w9
    W_STR x19, "status", "minecraft:structure_starts"
6:  mov x0, x19
    mov x1, x23
    mov x2, x24
    bl _nbtw_raw
7:  W_END x19
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _save_entry_get(w0 cx, w1 cz, cstr key) -> x0 malloc'd bytes of that entry of the chunk's record, whole or unfinished, x1 their
; length; 0 without. MT, for what no save of this chunk is under way of.
FN _save_entry_get
    ENTER OR_SIZE+NV_SIZE+PATH_CAP
    mov w19, w0
    mov w20, w1
    mov x21, x2
    mov x22, #0
    mov x23, #0
    ADR x9, world_fd
    ldr w9, [x9]
    tbnz w9, #31, 9f
    add x0, sp, #OR_SIZE+NV_SIZE
    mov w1, w19
    mov w2, w20
    bl Lregion_path
    mov w2, w0
    mov x0, sp
    add x1, sp, #OR_SIZE+NV_SIZE
    mov w3, w19
    mov w4, w20
    bl Lold_record
    cmp w0, #0
    b.le 8f
    add x0, sp, #OR_SIZE
    mov x1, sp
    mov x2, x21
    bl _nbtr_get
    cbz w0, 8f
    ldr x24, [sp, #OR_SIZE+NV_KEY]
    sub x24, x24, #3
    ldr x23, [sp, #OR_SIZE+NV_END]
    sub x23, x23, x24
    mov x0, x23
    bl _rt_alloc
    mov x22, x0
    mov x1, x24
    mov x2, x23
    bl _memcpy
8:  ldr x0, [sp, #OR_BYTES]
    bl _free
9:  mov x0, x22
    mov x1, x23
    LEAVE

; status(const NV *root, w1 cx, w2 cz) -> 1 a whole chunk, 0 one that vanilla has not finished generating, -1 damaged or not
; that chunk, -2 of another version or to be generated anew in part, which only Minecraft and Horizon can do. The blocks of
; such a chunk can be a player's work (fix 5116 marks whole chunks this way, see biome_upgrade in save.rs).
Lstatus:
    ENTER 2*NV_SIZE                 ; [sp,#48] the root
    mov w20, w1
    mov w21, w2
    ldp q0, q1, [x0]
    ldr q2, [x0, #32]
    stp q0, q1, [sp, #NV_SIZE]
    str q2, [sp, #NV_SIZE+32]
    R_GET 0, NV_SIZE, "DataVersion"
    cmp w0, #TAG_INT
    b.ne 8f
    mov x0, sp
    bl _nbtr_int
    mov w9, #DATA_VERSION
    cmp w0, w9
    b.ne 7f
    ; The position must be the slot's. An absent one reads as 0, as in vanilla.
.macro CHECK_POS key, want
    R_GET 0, NV_SIZE, \key
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
1:  cmp w0, \want
    b.ne 8f
.endm
    CHECK_POS "xPos", w20
    CHECK_POS "zPos", w21
    R_GET 0, NV_SIZE, "retrogen"
    cbnz w0, 7f
    R_GET 0, NV_SIZE, "below_zero_retrogen"
    cbnz w0, 7f
    R_GET 0, NV_SIZE, "status"
    cbnz w0, 1f
    R_GET 0, NV_SIZE, "Status"
    cbz w0, 2f
1:  mov x0, sp
    CSTR x1, "minecraft:full"
    bl _nbtr_is
    cbnz w0, 2f
    mov x0, sp
    CSTR x1, "full"
    bl _nbtr_is
    b 9f
2:  mov w0, #1
    b 9f
7:  mov w0, #-2
    b 9f
8:  mov w0, #-1
9:  LEAVE

; old_record(OR *out, path, w2 slot, w3 cx, w4 cz) -> what lies there for the chunk that is to be saved: 0 nothing, 1 a whole
; chunk, 2 an unfinished one, -1 it must stay as it is. A damaged one counts as nothing once its file has a copy.
Lold_record:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    stp xzr, xzr, [x19, #OR_BYTES]
    ADR x0, save_lock
    bl _pthread_mutex_lock
    mov w0, w22
    mov w1, w23
    bl Lfind_kept
    mov w24, #-2
    cbnz x0, 1f
    mov x0, x20
    mov w1, w21
    mov x2, sp
    mov w3, w22
    mov w4, w23
    bl Lread_record
    mov w24, w0
1:  ADR x0, save_lock
    bl _pthread_mutex_unlock
    mov w0, #0
    cbz w24, 9f
    cmn w24, #1
    b.eq 7f
    b.lt 8f
    ldp x25, x9, [sp]
    ldr x10, [sp, #16]
    str x10, [x19, #OR_CODEC]
    str x25, [x19, #OR_BYTES]
    cmp w24, #1
    b.eq 2f
    mov x0, x25
    mov x1, x9
    add x2, sp, #8
    mov x3, #MAX_NBT
    bl _nbt_inflate
    str x0, [x19, #OR_BYTES]
    mov x0, x25
    bl _free
    ldr x25, [x19, #OR_BYTES]
    cbz x25, 7f
2:  mov x0, x19
    mov x1, x25
    ldr x2, [sp, #8]
    bl _nbtr_root
    cbz w0, 7f
    mov x0, x19
    mov w1, w22
    mov w2, w23
    bl Lstatus
    cmp w0, #0
    b.gt 9f
    mov w9, #2
    csel w0, w9, w0, eq
    b.eq 9f
    cmn w0, #1
    b.ne 8f
7:  ldr x0, [x19, #OR_BYTES]
    str xzr, [x19, #OR_BYTES]
    bl _free
    ADR x0, save_lock
    bl _pthread_mutex_lock
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl Lset_aside
    mov w24, w0
    ADR x0, save_lock
    bl _pthread_mutex_unlock
    mov w0, w24
    b 9f
8:  mov w0, #-1
9:  LEAVE

; proto(const NV *root) of an unfinished chunk -> 1 it has its terrain, 2 it is decorated, too, 0 it has nothing that generating it anew
; does not make (decode_proto in save.rs: terrain up to spawn)
Lproto:
    ENTER 2*NV_SIZE                 ; [sp,#48] the root
    ldp q0, q1, [x0]
    ldr q2, [x0, #32]
    stp q0, q1, [sp, #NV_SIZE]
    str q2, [sp, #NV_SIZE+32]
    R_GET 0, NV_SIZE, "status"
    cbnz w0, 1f
    R_GET 0, NV_SIZE, "Status"
1:  cmp w0, #TAG_STRING
    b.ne 8f
.macro IS_STATUS name, kind
    mov x0, sp
    CSTR x1, "minecraft:\name"
    bl _nbtr_is
    mov w19, #\kind
    cbnz w0, 9f
    mov x0, sp
    CSTR x1, "\name"
    bl _nbtr_is
    cbnz w0, 9f
.endm
    IS_STATUS terrain, 1
    IS_STATUS features, 2
    IS_STATUS initialize_light, 2
    IS_STATUS light, 2
    IS_STATUS spawn, 2
8:  mov w19, #0
9:  mov w0, w19
    LEAVE

; block_state(const NV *palette entry) -> state, -1 if it is malformed, or -2 for a name or a value of a
; property that the data pack does not have. An entry is {id, properties} or, when it has no properties,
; may be just the name. Properties that are missing keep the default.
Lblock_state:
    ENTER 368                       ; [sp] id, [sp,#48] properties and values, [sp,#96] name
    mov x19, x0
    mov w21, #0                     ; has properties
    ldr w9, [x19, #NV_TYPE]
    mov x20, x19
    cmp w9, #TAG_STRING
    b.eq 1f
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    mov x20, sp
    mov x0, sp
    mov x1, x19
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 8f
    add x0, sp, #48
    mov x1, x19
    CSTR x2, "properties"
    bl _nbtr_get
    mov w21, w0
    cbz w0, 1f
    cmp w0, #TAG_COMPOUND
    b.ne 8f
1:  mov x0, x20
    add x1, sp, #96
    mov x2, #256
    bl _nbtr_str
    tbnz x0, #63, 7f                ; too long to be a block
    add x0, sp, #96
    bl _blk_find
    tbnz w0, #31, 7f
    mov w22, w0
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x22, x0, x22, lsl #6        ; BK
    ldr w19, [x22, #BK_DEFAULT]
    ldrh w23, [x22, #BK_NPROPS]
    cbz w21, 6f
    cbz w23, 6f
    mov w0, #SEC_PROPS
    mov x1, #0
    bl _pack_sec
    ldr w9, [x22, #BK_PROP0]
    add x22, x0, x9, lsl #4         ; PR
2:  ldr w0, [x22, #PR_NAME]
    bl _pack_str
    mov x24, x0
    mov x0, sp
    add x1, sp, #48
    mov x2, x24
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 3f
    mov x0, sp
    add x1, sp, #96
    mov x2, #256
    bl _nbtr_str
    tbnz x0, #63, 7f
    mov w0, w19
    mov x1, x24
    add x2, sp, #96
    bl _st_with
    mov w19, w0
    mov x1, x24                     ; _st_with does not say when it knows no such value
    bl _st_get_str
    cbz x0, 7f
    add x1, sp, #96
    bl _strcmp
    cbnz w0, 7f
3:  add x22, x22, #PR_SIZE
    subs w23, w23, #1
    b.ne 2b
6:  mov w0, w19
    b 9f
7:  ADR x9, _save_unknown
    mov x10, #1
    ldadd x10, x10, [x9]
    mov w0, #-2
    b 9f
8:  mov w0, #-1
9:  LEAVE

; decode(nbt, len, u16 *out, w3 cx, w4 cz, x5 where a CH_SIDE and a CH_BIOMES block or 0 go when it returns 1) -> 1; 0 for a chunk vanilla has not finished generating;
; -1 if it is damaged, -2 if it is of another version or has a block state the data pack does not know.
; w6 = 1: only an unfinished chunk is wanted -> 1 or 2 as Lproto says, 0 for any other.
; out gets the states, then 256 biomes (u8).
.set D_ROOT, 0
.set D_V, 48
.set D_SECTION, 96
.set D_STATES, 144
.set D_LIST, 192                ; iterator over the sections
.set D_ITER, 224                ; iterator over a palette
.set D_SEEN, 256                ; one bit per section Y
.set D_BLOCKENT, 288            ; u32: sections with a state that has a block entity
.set D_KIND, 292                ; u32 what it returns: 1, or for an unfinished chunk that is wanted 1 or 2 (see Lproto)
.set D_IDS, 304                 ; u16[4096], palette index -> state; afterwards u8[NSECT][256], palette index -> biome
.set D_BITS, D_IDS+8192         ; {u64 words, u64 bits}[NSECT]
.set D_BIO, D_BITS+NSECT*16     ; NV[NSECT]: biomes
.set D_SIZE, D_BIO+NSECT*NV_SIZE
Ldecode:
    ENTER D_SIZE
    mov x19, x2
    mov w20, w3
    mov w21, w4
    mov x28, x5
    mov w22, w6
    stp xzr, xzr, [sp, #D_SEEN]
    stp xzr, xzr, [sp, #D_SEEN+16]
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_root
    cbz w0, 8f
    mov x0, sp
    mov w1, w20
    mov w2, w21
    bl Lstatus
    cbz w22, 11f
    cmp w0, #0
    b.lt 9f
    mov w9, #0
    b.gt 12f
    mov x0, sp
    bl Lproto
    mov w9, w0
12: mov w0, w9
    cbz w0, 9f
    b 13f
11: cmp w0, #1
    b.ne 9f
13: str w0, [sp, #D_KIND]
    str wzr, [sp, #D_BLOCKENT]
    add x0, sp, #D_BITS>>12, lsl #12
    add x0, x0, #D_BITS&4095
    mov x1, #D_SIZE-D_BITS
    bl _bzero
    mov x0, x19                     ; missing sections are air
    MOV32 x1, WORLD_H*512
    bl _bzero
    ; Biomes of sections without any: those of our older saves, or plains
    MOV32 x22, WORLD_H*512
    add x22, x19, x22
    movi v0.16b, #BIOME_PLAINS
    mov w9, #8
    mov x10, x22
1:  stp q0, q0, [x10], #32
    subs w9, w9, #1
    b.ne 1b
    R_GET D_V, D_ROOT, "horizon_asm:biomes"
    cmp w0, #TAG_BYTES
    b.ne 2f
    ldr w9, [sp, #D_V+NV_COUNT]
    cmp w9, #256
    b.ne 2f
    ldr x10, [sp, #D_V+NV_PTR]
1:  ldrb w11, [x10], #1
    strb w11, [x22], #1
    subs w9, w9, #1
    b.ne 1b

2:  R_GET D_V, D_ROOT, "sections"
    cmp w0, #TAG_LIST
    b.ne 7f
    add x0, sp, #D_LIST
    add x1, sp, #D_V
    bl _nbtr_iter
Lsection:
    add x0, sp, #D_LIST
    add x1, sp, #D_SECTION
    bl _nbtr_next
    cbz w0, 7f
    R_GET D_V, D_SECTION, "Y"
    cmp w0, #TAG_BYTE
    b.ne 8f
    add x0, sp, #D_V
    bl _nbtr_int
    add x9, sp, #D_SEEN             ; each Y at most once
    ubfx x10, x0, #6, #2
    ldr x11, [x9, x10, lsl #3]
    mov x12, #1
    lsl x12, x12, x0
    tst x11, x12
    b.ne 8f
    orr x11, x11, x12
    str x11, [x9, x10, lsl #3]
    sub x22, x0, #MIN_Y/16
    bl Lsecs                ; sections above and below hold only light
    ldp w9, w10, [x9]
    cmp w22, w9
    b.lt Lsection
    cmp w22, w10
    b.ge Lsection
    mov w26, w22
    R_GET D_V, D_SECTION, "biomes"
    cmp w0, #TAG_COMPOUND
    b.ne 1f
    add x9, sp, #D_BIO>>12, lsl #12
    add x9, x9, #D_BIO&4095
    mov w10, #NV_SIZE
    umaddl x9, w26, w10, x9
    ldp q0, q1, [sp, #D_V]
    ldr q2, [sp, #D_V+32]
    stp q0, q1, [x9]
    str q2, [x9, #32]
1:  add x22, x19, x22, lsl #13
    R_GET D_STATES, D_SECTION, "block_states"
    cbz w0, Lsection
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    R_GET D_V, D_STATES, "palette"
    cmp w0, #TAG_LIST
    b.ne 8f
    ldr w23, [sp, #D_V+NV_COUNT]
    sub w9, w23, #1
    cmp w9, #4096                   ; 1 to 4096 entries
    b.hs 8f
    add x0, sp, #D_ITER
    add x1, sp, #D_V
    bl _nbtr_iter
    mov x24, #0
1:  add x0, sp, #D_ITER
    add x1, sp, #D_V
    bl _nbtr_next
    cbz w0, 8f
    add x0, sp, #D_V
    bl Lblock_state
    tbnz w0, #31, 9f
    add x9, sp, #D_IDS
    strh w0, [x9, x24, lsl #1]
    STATEREC 9, 0, 10
    ldr w9, [x9, #ST_FLAGS]
    ubfx w9, w9, #7, #1             ; SF_BLOCKENT
    lsl w9, w9, w26
    ldr w10, [sp, #D_BLOCKENT]
    orr w10, w10, w9
    str w10, [sp, #D_BLOCKENT]
    add x24, x24, #1
    cmp x24, x23
    b.lo 1b
    cmp w23, #1
    b.ne 2f
    ldrh w1, [sp, #D_IDS]
    dup v0.8h, w1
    mov w9, #8192/32
1:  stp q0, q0, [x22], #32
    subs w9, w9, #1
    b.ne 1b
    b Lsection
2:  sub w9, w23, #1
    clz w9, w9
    mov w10, #32
    sub w24, w10, w9                ; bits, at least 4
    mov w10, #4
    cmp w24, w10
    csel w24, w24, w10, hi
    mov w10, #64
    udiv w25, w10, w24              ; per word
    R_GET D_V, D_STATES, "data"
    cmp w0, #TAG_LONGS
    b.ne 8f
    add w9, w25, #4095
    udiv w9, w9, w25
    ldr w10, [sp, #D_V+NV_COUNT]    ; exactly the words this many bits take
    cmp w9, w10
    b.ne 8f
    ldr x10, [sp, #D_V+NV_PTR]
    add x11, sp, #D_IDS
    mov x12, #1
    lsl x12, x12, x24
    sub x12, x12, #1                ; mask
    add x13, x22, #8192
3:  ldr x14, [x10], #8
    rev x14, x14
    mov w15, w25
4:  and x16, x14, x12
    lsr x14, x14, x24
    cmp x16, x23
    b.hs 8f
    ldrh w16, [x11, x16, lsl #1]
    strh w16, [x22], #2
    cmp x22, x13
    b.hs Lsection
    subs w15, w15, #1
    b.ne 4b
    b 3b
    ; CH_BIOME: the biome at the highest block of each column, as our generator does it (worldgen.s tint)
7:  mov w22, #NSECT
70: subs w22, w22, #1
    b.mi 721f
    add x9, x19, x22, lsl #13
    mov w10, #8192/64
71: ldp q0, q1, [x9], #32
    ldp q2, q3, [x9], #32
    orr v0.16b, v0.16b, v1.16b
    orr v2.16b, v2.16b, v3.16b
    orr v0.16b, v0.16b, v2.16b
    umaxv b0, v0.16b
    fmov w11, s0
    cbnz w11, 72f
    subs w10, w10, #1
    b.ne 71b
    b 70b
721: mov w22, #256                  ; an empty chunk, as most of the End: the lowest cells, like any empty column
    b 722f
72: add w22, w22, #1
    lsl w22, w22, #12               ; the first block above them all
722: mov w23, #0                     ; column
73: add w24, w22, w23
74: sub w24, w24, #256
    cmp w24, w23
    b.eq 75f
    ldrh w9, [x19, x24, lsl #1]
    cbz w9, 74b
75: lsr w25, w24, #12
    bl Lsecs                ; the lowest cells are those of the dimension: Nether and End start at 0
    ldr w9, [x9]
    cmp w25, w9
    csel w25, w25, w9, ge
    add x9, sp, #D_BIO>>12, lsl #12
    add x9, x9, #D_BIO&4095
    mov w10, #NV_SIZE
    umaddl x0, w25, w10, x9
    add x26, sp, #D_BITS>>12, lsl #12
    add x26, x26, #D_BITS&4095
    add x26, x26, x25, lsl #4
    add x27, sp, #D_IDS
    add x27, x27, x25, lsl #8
    ldr w9, [x0, #NV_TYPE]
    cbz w9, 78f
    ldr x9, [x26, #8]
    cbnz x9, 76f
    mov x1, x27
    mov x2, x26
    bl Lbiome_palette
76: ldp x10, x9, [x26]              ; words; bits + 1, or -1 when it is no good
    tbnz x9, #63, 78f
    mov w11, #0
    subs w9, w9, #1
    b.eq 77f
    mov w12, #64
    udiv w12, w12, w9               ; per word
    and w13, w24, #4095
    udiv w14, w13, w12
    msub w13, w14, w12, w13
    mul w13, w13, w9
    ldr x14, [x10, x14, lsl #3]
    rev x14, x14
    lsr x14, x14, x13
    mov x12, #-1
    lsl x12, x12, x9
    bic w11, w14, w12
77: ldrb w11, [x27, x11]
    MOV32 x9, WORLD_H*512
    add x9, x19, x9
    strb w11, [x9, x23]
78: add w23, w23, #1
    cmp w23, #256
    b.lo 73b
79: mov x0, sp                      ; D_ROOT
    mov x1, x19
    ldr w2, [sp, #D_BLOCKENT]
    mov w3, w20
    mov w4, w21
    bl Lside
    str x0, [x28]
    add x0, sp, #D_BIO>>12, lsl #12
    add x0, x0, #D_BIO&4095
    add x1, sp, #D_IDS
    add x2, sp, #D_BITS>>12, lsl #12
    add x2, x2, #D_BITS&4095
    bl Lbiome_keep
    str x0, [x28, #8]
    ldr w0, [sp, #D_KIND]
    b 9f
8:  mov w0, #-1
9:  LEAVE

; biome_palette(const NV *biomes, u8 ids[256], u64 out[2]): out = {its words, bits + 1}, or {0, -1} when it is not of 4096 entries
; or has more than 256 biomes
Lbiome_palette:
    ENTER 2*NV_SIZE+NI_SIZE         ; [sp] list or data, [sp,#48] element, [sp,#96] NI
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x20
    mov w1, #BIOME_PLAINS
    mov x2, #256
    bl _memset
    mov x0, sp
    mov x1, x19
    CSTR x2, "palette"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 8f
    ldr w22, [sp, #NV_COUNT]
    sub w9, w22, #1
    cmp w9, #256
    b.hs 8f
    add x0, sp, #2*NV_SIZE
    mov x1, sp
    bl _nbtr_iter
    mov w23, #0
1:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 2f
    add x0, sp, #NV_SIZE
    bl Lbiome_id
    strb w0, [x20, x23]
    add w23, w23, #1
    b 1b
2:  mov x9, #0
    mov x10, #1
    subs w11, w22, #1
    b.eq 9f
    clz w11, w11
    mov w10, #33
    sub w24, w10, w11               ; bits + 1
    mov x0, sp
    mov x1, x19
    CSTR x2, "data"
    bl _nbtr_get
    cmp w0, #TAG_LONGS
    b.ne 8f
    sub w9, w24, #1
    mov w10, #64
    udiv w10, w10, w9
    add w9, w10, #4095
    udiv w9, w9, w10
    ldr w11, [sp, #NV_COUNT]
    cmp w9, w11
    b.ne 8f
    ldr x9, [sp, #NV_PTR]
    mov x10, x24
    b 9f
8:  mov x9, #0
    mov x10, #-1
9:  stp x9, x10, [x21]
    LEAVE

; w11 = bits, x12 = bytes of the palette, w13 = words, from x10 = bits + 1. Changes w14.
.macro BIO_SIZES
    sub w11, w10, #1
    mov x12, #1
    lsl x12, x12, x11
    add x12, x12, #7
    and x12, x12, #~7
    mov w13, #0
    cbz w11, 77f
    mov w14, #64
    udiv w14, w14, w11              ; per word
    add w13, w14, #4095
    udiv w13, w13, w14
77:
.endm
; biome_keep(const NV biomes[NSECT], u8 ids[NSECT][256], {u64 words, u64 bits + 1}[NSECT] of biome_palette, 0 = not asked yet)
; -> the biomes of a chunk for _save_biome, a CH_BIOMES block (free it), or 0 when it brought none:
; u32 [NSECT] offset | bits << 24, 0 for a section without any. There 1 << bits pack ids (u8, padded to 8 bytes), then the words.
.set BIO_HEAD, (NSECT*4+7)&~7
Lbiome_keep:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, #BIO_HEAD              ; its size
    mov w23, #0
1:  mov w9, #NV_SIZE
    umaddl x0, w23, w9, x19
    add x24, x21, x23, lsl #4
    ldr w9, [x0, #NV_TYPE]
    mov x10, #-1
    cbz w9, 2f
    ldr x10, [x24, #8]
    cbnz x10, 3f
    add x1, x20, x23, lsl #8
    mov x2, x24
    bl Lbiome_palette
    ldr x10, [x24, #8]
    b 3f
2:  str x10, [x24, #8]
3:  tbnz x10, #63, 4f
    BIO_SIZES
    add x22, x22, x12
    add x22, x22, x13, lsl #3
4:  add w23, w23, #1
    cmp w23, #NSECT
    b.lo 1b
    cmp x22, #BIO_HEAD
    b.eq 9f
    CSTR x0, "minecraft:plains"
    bl _biome_find
    cmp w0, #0
    csel w26, w0, wzr, ge           ; for what the pack does not have
    mov x0, x22
    bl _rt_alloc
    mov x25, x0
    mov x22, #BIO_HEAD
    mov x23, #0
5:  add x24, x21, x23, lsl #4
    ldp x9, x10, [x24]
    tbnz x10, #63, 8f
    BIO_SIZES
    orr w15, w22, w11, lsl #24
    str w15, [x25, x23, lsl #2]
    add x15, x25, x22
    add x16, x20, x23, lsl #8
    mov x17, #1
    lsl x17, x17, x11
    mov x0, #0
6:  ldrb w1, [x16, x0]
    subs w1, w1, #BIOME_PACK
    csel w1, w1, w26, hs
    strb w1, [x15, x0]
    add x0, x0, #1
    cmp x0, x17
    b.lo 6b
    add x22, x22, x12
    add x15, x15, x12
    add x22, x22, x13, lsl #3
    cbz w13, 8f
7:  ldr x1, [x9], #8
    rev x1, x1
    str x1, [x15], #8
    subs w13, w13, #1
    b.ne 7b
8:  add x23, x23, #1
    cmp x23, #NSECT
    b.lo 5b
    mov x0, x25
    LEAVE
9:  mov x0, #0
    LEAVE

; _save_biome(const chunk*, w1 x, w2 y, w3 z) -> the pack's id of the biome the chunk was loaded with at that block, -1 when it
; brought none. x and z count within the chunk, y is kept inside the world. A section without biomes has those of CH_BIOME.
; Only reads: any thread that has the chunk pinned.
FN _save_biome
    ldr x4, [x0, #CH_BIOMES]
    cbz x4, 9f
    sub w2, w2, #MIN_Y              ; outside the dimension: the nearest there is
    ldr w5, [x0, #CH_DIM]
    cmp w5, #2                      ; a server's may be any
    csel w5, w5, wzr, ls
    ADR x6, dim_sections
    add x6, x6, w5, uxtw #3
    ldp w5, w6, [x6]
    lsl w5, w5, #4
    cmp w2, w5
    csel w2, w2, w5, ge
    lsl w5, w6, #4
    sub w5, w5, #1
    cmp w2, w5
    csel w2, w2, w5, lt
    and w1, w1, #15
    bfi w1, w3, #4, #4
    bfi w1, w2, #8, #4
    lsr w2, w2, #4
    ldr w5, [x4, w2, uxtw #2]
    cbz w5, 8f
    lsr w6, w5, #24                 ; bits
    and x5, x5, #0xffffff
    add x5, x4, x5
    mov w7, #0
    cbz w6, 2f
    mov w8, #64
    udiv w8, w8, w6
    udiv w9, w1, w8
    msub w10, w9, w8, w1
    mul w10, w10, w6
    mov x11, #1
    lsl x11, x11, x6
    add x12, x11, #7
    and x12, x12, #~7
    add x12, x5, x12
    ldr x12, [x12, w9, uxtw #3]
    lsr x12, x12, x10
    sub x11, x11, #1
    and w7, w12, w11
2:  ldrb w0, [x5, w7, uxtw]
    ret
8:  and w1, w1, #255
    add x0, x0, #CH_BIOME
    ldrb w0, [x0, w1, uxtw]
    subs w0, w0, #BIOME_PACK
    b.lo 9f
    ret
9:  mov w0, #-1
    ret

; _save_absent(w0 cx, w1 cz) -> 1 when the region file has no entry for the chunk; 0 when it may have one: _save_load_chunk knows. Does not
; wait for a chunk that is being written, so not for one whose save could be under way. MT.
FN _save_absent
    ENTER PATH_CAP+16
    mov w9, w0
    mov w2, w1
    mov w1, w9
    add x0, sp, #16
    bl Lregion_path
    mov w20, w0
    mov w21, #0
    add x0, sp, #16
    mov w1, #0
    bl _fs_open
    mov w19, w0
    tbz w0, #31, 1f
    bl ___error
    ldr w9, [x0]
    cmp w9, #2                      ; ENOENT
    cset w21, eq
    b 9f
1:  str wzr, [sp]
    mov w0, w19
    mov x1, sp
    mov x2, #4
    lsl x3, x20, #2
    bl _pread
    cmp x0, #4
    b.ne 2f
    ldr w9, [sp]
    cmp w9, #0
    cset w21, eq
2:  mov w0, w19
    bl _close
9:  mov w0, w21
    LEAVE

; _save_load_chunk(chunk*) -> 1 loaded, 0 absent, -1 damaged, -2 not readable. MT. CH_X and CH_Z say
; which. Fills blocks, biomes, heights, CH_SIDE and CH_MODIFIED = 0; otherwise the chunk is untouched.
; After -1 a copy of the region file exists beside it, so the chunk may be saved again. After -2
; _save_chunk refuses this chunk until a later load succeeds.
FN _save_load_chunk
    ENTER PATH_CAP+32
    mov x19, x0                     ; [sp] record, [sp,#32] path
    bl Lsame_dim
    cbnz w0, 0f
    mov w0, #-2
    LEAVE
0:
    mov x21, #0                     ; NBT
    mov x22, #0                     ; decoded blocks
    add x0, sp, #32
    ldp w1, w2, [x19, #CH_X]
    bl Lregion_path
    mov w20, w0
    ADR x0, save_lock
    bl _pthread_mutex_lock
    add x0, sp, #32
    mov w1, w20
    mov x2, sp
    ldp w3, w4, [x19, #CH_X]
    bl Lread_record
    mov w20, w0
    ADR x0, save_lock
    bl _pthread_mutex_unlock
    cmp w20, #0
    b.le 9f
    ldr x21, [sp]
    cmp w20, #1
    b.eq 1f
    mov x0, x21                     ; compressed
    ldr x1, [sp, #8]
    add x2, sp, #8
    mov x3, #MAX_NBT
    bl _nbt_inflate
    mov x23, x0
    mov x0, x21
    bl _free
    mov x21, x23
    mov w20, #-1
    cbz x21, 9f
1:  MOV32 x0, WORLD_H*512+256
    bl _rt_alloc
    mov x22, x0
    mov x0, x21
    ldr x1, [sp, #8]
    mov x24, x1
    mov x2, x22
    ldp w3, w4, [x19, #CH_X]
    mov x5, sp                      ; the record is done with
    mov w6, #0
    bl Ldecode
    mov w20, w0
    cmp w0, #1
    b.ne 9f
    mov x0, x19                     ; structures that bring their own mobs
    mov x1, x21
    mov x2, x24
    GOT x16, _sg_seen
    blr x16
    ldr x0, [x19, #CH_SIDE]
    ldr x9, [sp]
    str x9, [x19, #CH_SIDE]
    bl _free
    ldr x0, [x19, #CH_BIOMES]
    ldr x9, [sp, #8]
    str x9, [x19, #CH_BIOMES]
    bl _free
    add x0, x19, #CH_BLOCKS
    mov x1, x22
    MOV32 x2, WORLD_H*512
    bl _chunk_copy
    add x0, x19, #CH_BIOME
    MOV32 x1, WORLD_H*512
    add x1, x22, x1
    mov x2, #256
    bl _memcpy
    mov x0, x19
    bl _chunk_rescan
    str wzr, [x19, #CH_MODIFIED]
9:  mov x0, x21
    bl _free
    mov x0, x22
    bl _free
    ADR x0, save_lock
    bl _pthread_mutex_lock
    cmn w20, #1
    b.ne 10f
    add x0, sp, #32
    ldp w9, w10, [x19, #CH_X]
    and w9, w9, #31
    and w10, w10, #31
    orr w1, w9, w10, lsl #5
    ldp w2, w3, [x19, #CH_X]
    bl Lset_aside
    cmp w0, #0
    mov w9, #-2
    csel w20, w20, w9, eq           ; without a copy the damaged one stays
10: ldp w0, w1, [x19, #CH_X]
    cmn w20, #2
    cset w2, eq
    bl Lkeep
    ADR x0, save_lock
    bl _pthread_mutex_unlock
    mov w0, w20
    LEAVE

; _save_load_proto(chunk*, x1 u64 out[2]) -> 1 an unfinished chunk with its terrain and what its neighbours wrote into it, 2 one that is
; decorated itself, 0 none that could go on. MT, for the generator, after _save_load_chunk said 0. Fills only CH_BLOCKS; out = {its NBT, free it; length}.
; With 0 neither is touched. It stays in its file until the finished chunk is saved over it.
FN _save_load_proto
    ENTER PATH_CAP+32
    mov x19, x0                     ; [sp] record, afterwards what Ldecode gives, [sp,#32] path
    mov x24, x1
    mov x21, #0
    mov x22, #0
    add x0, sp, #32
    ldp w1, w2, [x19, #CH_X]
    bl Lregion_path
    mov w20, w0
    ADR x0, save_lock
    bl _pthread_mutex_lock
    add x0, sp, #32
    mov w1, w20
    mov x2, sp
    ldp w3, w4, [x19, #CH_X]
    bl Lread_record
    mov w20, w0
    ADR x0, save_lock
    bl _pthread_mutex_unlock
    cmp w20, #0
    b.le 8f
    ldp x21, x23, [sp]
    cmp w20, #1
    b.eq 1f
    mov x0, x21
    mov x1, x23
    add x2, sp, #8
    mov x3, #MAX_NBT
    bl _nbt_inflate
    mov x25, x0
    mov x0, x21
    bl _free
    mov x21, x25
    cbz x21, 8f
    ldr x23, [sp, #8]
1:  MOV32 x0, WORLD_H*512+256
    bl _rt_alloc
    mov x22, x0
    mov x0, x21
    mov x1, x23
    mov x2, x22
    ldp w3, w4, [x19, #CH_X]
    mov x5, sp
    mov w6, #1
    bl Ldecode
    mov w20, w0
    cmp w0, #0
    b.le 8f
    ldr x0, [sp]                    ; block entities and biomes: the generator reads them from the NBT
    bl _free
    ldr x0, [sp, #8]
    bl _free
    add x0, x19, #CH_BLOCKS
    mov x1, x22
    MOV32 x2, WORLD_H*512
    bl _memcpy
    stp x21, x23, [x24]
    b 9f
8:  mov w20, #0
    mov x0, x21
    bl _free
9:  mov x0, x22
    bl _free
    mov w0, w20
    LEAVE

; _save_find(x0 cstr block, w1 cx, w2 cz, w3 r, i64 *out, w5 room) -> w0 how many blocks of that kind the saved chunks have, up to r chunks
; away in the open dimension: their places as blk.inc packs them, chunk by chunk (z, then x), each from the bottom (y, z, x). Chunks that
; are not there or cannot be read have none. Main thread. For what no save is under way of. (save/writes/saved_portals.rs)
FN _save_find
    ENTER PATH_CAP+64               ; [sp] record, [sp,#24] what a decoded chunk has besides, [sp,#40] name and its length, [sp,#64] path
    str x0, [sp, #40]
    stp w1, w2, [sp, #56]
    mov w19, w3
    mov x20, x4
    mov w21, w5
    mov w22, #0                     ; found
    mov x23, #0                     ; a chunk's blocks
    bl _strlen
    str x0, [sp, #48]
    ldr x0, [sp, #40]
    bl _st_find
    mov w28, #-1
    tbnz w0, #31, 9f
    STATEREC 9, 0, 10
    ldrh w28, [x9, #ST_BLOCK]
    neg w25, w19                    ; z
1:  neg w24, w19                    ; x
2:  add x0, sp, #64
    ldp w1, w2, [sp, #56]
    add w1, w1, w24
    add w2, w2, w25
    bl Lregion_path
    mov w26, w0
    ADR x0, save_lock
    bl _pthread_mutex_lock
    add x0, sp, #64
    mov w1, w26
    mov x2, sp
    ldp w3, w4, [sp, #56]
    add w3, w3, w24
    add w4, w4, w25
    bl Lread_record
    mov w26, w0
    ADR x0, save_lock
    bl _pthread_mutex_unlock
    cmp w26, #0
    b.le 7f
    ldr x27, [sp]
    cmp w26, #1
    b.eq 3f
    mov x0, x27
    ldr x1, [sp, #8]
    add x2, sp, #8
    mov x3, #MAX_NBT
    bl _nbt_inflate
    mov x26, x0
    mov x0, x27
    bl _free
    mov x27, x26
    cbz x27, 7f
3:  mov x0, x27                     ; hardly any chunk has one: only those are decoded
    ldr x1, [sp, #8]
    ldp x2, x3, [sp, #40]
    bl _memmem
    cbz x0, 6f
    cbnz x23, 4f
    MOV32 x0, WORLD_H*512+256
    bl _rt_alloc
    mov x23, x0
4:  mov x0, x27
    ldr x1, [sp, #8]
    mov x2, x23
    ldp w3, w4, [sp, #56]
    add w3, w3, w24
    add w4, w4, w25
    add x5, sp, #24
    mov w6, #0
    bl Ldecode
    cmp w0, #1
    b.ne 6f
    ldr x0, [sp, #24]
    bl _free
    ldr x0, [sp, #32]
    bl _free
    mov w26, #0                     ; cell: y, z, x
5:  ldrh w9, [x23, w26, uxtw #1]
    cbz w9, 51f
    STATEREC 10, 9, 11
    ldrh w10, [x10, #ST_BLOCK]
    cmp w10, w28
    b.ne 51f
    cmp w22, w21
    b.hs 6f
    ldp w10, w11, [sp, #56]
    add w10, w10, w24
    add w11, w11, w25
    ubfx w12, w26, #0, #4
    add w10, w12, w10, lsl #4
    ubfx w12, w26, #4, #4
    add w11, w12, w11, lsl #4
    lsr w12, w26, #8
    add w12, w12, #(MIN_Y+2048)
    mov w13, #1<<25
    add w11, w11, w13
    orr x12, x12, x11, lsl #12
    sxtw x10, w10
    orr x12, x12, x10, lsl #38
    str x12, [x20, w22, uxtw #3]
    add w22, w22, #1
51: add w26, w26, #1
    MOV32 w9, WORLD_H*256
    cmp w26, w9
    b.lo 5b
6:  mov x0, x27
    bl _free
7:  add w24, w24, #1
    cmp w24, w19
    b.le 2b
    add w25, w25, #1
    cmp w25, w19
    b.le 1b
9:  mov x0, x23
    bl _free
    mov w0, w22
    LEAVE

; ---------------------------------------------------------------- level.dat

; level_path(buf of PATH_CAP)
Llevel_path:
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    CSTR x3, "level.dat"
    b _save_path

; doubles3(NW*, key, const double[3])
Ldoubles3:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x2
    mov w2, #TAG_DOUBLE
    mov w3, #3
    bl _nbtw_list
    mov w21, #3
1:  mov x0, x19
    mov x1, #0
    ldr d0, [x20], #8
    bl _nbtw_double
    subs w21, w21, #1
    b.ne 1b
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; player_forget(): drops the loaded player and root compounds and the name
Lplayer_forget:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, player_nbt
    ldr x0, [x9]
    stp xzr, xzr, [x9]
    bl _free
    ADR x9, level_nbt
    ldr x0, [x9]
    stp xzr, xzr, [x9]
    bl _free
    ADR x9, world_name
    ldr x0, [x9]
    str xzr, [x9]
    ldp x29, x30, [sp], #16
    b _free

; hold(x0 {pointer, length}, const NV *compound): a copy of it as a whole root compound, for _nbtr_root
Lhold:
    ENTER
    mov x19, x0
    ldp x20, x21, [x1, #NV_PTR]
    sub x21, x21, x20               ; the payload, with its end
    add x0, x21, #3
    bl _rt_alloc
    add x9, x21, #3
    stp x0, x9, [x19]
    mov w9, #TAG_COMPOUND           ; and an empty name
    strb w9, [x0]
    strh wzr, [x0, #1]
    add x0, x0, #3
    mov x1, x20
    mov x2, x21
    bl _memcpy
    LEAVE

; _save_entry(NW*, const NV *entry): a whole entry of a compound as it is: type, u16 length, key, payload
FN _save_entry
    ldr x9, [x1, #NV_KEY]
    ldr x2, [x1, #NV_END]
    sub x1, x9, #3
    sub x2, x2, x1
    b _nbtw_raw

; _save_rest(NW *to, const NV *old, const NV *own): the entries of old whose key own does not have. own may be NULL
.set R_IT, 0
.set R_E, 32
.set R_IT2, 80
.set R_E2, 112
FN _save_rest
    ENTER 160
    mov x19, x0
    mov x20, x2
    add x0, sp, #R_IT
    bl _nbtr_iter
1:  add x0, sp, #R_IT
    add x1, sp, #R_E
    bl _nbtr_next
    cbz w0, 9f
    cbz x20, 3f
    add x0, sp, #R_IT2
    mov x1, x20
    bl _nbtr_iter
2:  add x0, sp, #R_IT2
    add x1, sp, #R_E2
    bl _nbtr_next
    cbz w0, 3f
    ldr w2, [sp, #R_E+NV_KEYLEN]
    ldr w9, [sp, #R_E2+NV_KEYLEN]
    cmp w2, w9
    b.ne 2b
    ldr x0, [sp, #R_E+NV_KEY]
    ldr x1, [sp, #R_E2+NV_KEY]
    bl _memcmp
    cbz w0, 1b
    b 2b
3:  mov x0, x19
    add x1, sp, #R_E
    bl _save_entry
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- the .dat files of data/minecraft

; dat_path(buf of PATH_CAP, cstr name or NULL for the folder, w2 SP_*)
Ldat_path:
    ENTER 144
    mov x19, x0
    mov w20, w2
    mov x3, #0
    cbz x1, 1f
    str x1, [sp]
    add x0, sp, #16
    mov x1, #128
    CSTR x2, "%s.dat"
    bl _snprintf
    add x3, sp, #16
1:  mov x0, x19
    mov x1, #PATH_CAP
    mov w2, w20
    bl _save_path
    LEAVE

; _save_dat_read(NV *out, cstr name) -> the bytes out points into, for _free, or NULL when the file is missing or
; damaged. out is the `data` compound of data/minecraft/<name>.dat. Main thread.
; _save_dimdat_read: the same in the dimension's own folder.
FN _save_dimdat_read
    mov w2, #SP_DIMDATA
    b Ldat_read
FN _save_dat_read
    mov w2, #SP_DATA
Ldat_read:
    ENTER PATH_CAP+64
    mov x19, x0
    mov x21, #0
    add x0, sp, #64
    bl Ldat_path
    add x0, sp, #64
    mov x1, sp
    bl Lread_dat
    mov x21, x0
    cbz x0, 9f
    add x0, sp, #16
    mov x1, x21
    ldr x2, [sp]
    bl _nbtr_root
    cbz w0, 8f
    mov x0, x19
    add x1, sp, #16
    CSTR x2, "data"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.eq 9f
8:  mov x0, x21
    bl _free
    mov x21, #0
9:  mov x0, x21
    LEAVE

; _save_dat_write(cstr name, const NW *own, u64 *seen) -> 0 or -1. own is a root compound: the new content of
; `data`. Entries of the file that own does not have stay. seen (0 at first) is the hash of what was written
; last: nothing is written while it is the same. Main thread.
; _save_dimdat_write(cstr name, const NW *own) -> 0 or -1: in the dimension's own folder, always written.
.set D_NV, 0
.set D_OWN, 48
.set D_NW, 96
.set D_LEN, 128
.set D_SEEN, 136
.set D_PATH, 144
FN _save_dimdat_write
    mov x2, #0
    mov w3, #SP_DIMDATA
    b Ldat_write
FN _save_dat_write
    mov w3, #SP_DATA
Ldat_write:
    ENTER D_PATH+PATH_CAP
    mov x19, x0
    mov x20, x1
    mov w26, w3
    str xzr, [sp, #D_SEEN]
    add x9, sp, #D_SEEN
    cmp x2, #0
    csel x21, x2, x9, ne
    NEED_WORLD
    ldp x0, x1, [x20, #NW_BUF]
    bl _rt_hash64
    mov x22, x0
    ldr x9, [x21]
    cmp x9, x22
    b.eq 8f
    add x0, sp, #D_OWN
    ldp x1, x2, [x20, #NW_BUF]
    bl _nbtr_root
    mov w23, #-1
    cbz w0, 9f
    add x24, sp, #D_NW
    mov x0, x24
    bl _nbtw_init
    W_BEGIN x24, ""
    W_BEGIN x24, "data"
    ldp x1, x2, [x20, #NW_BUF]
    add x1, x1, #3
    sub x2, x2, #4
    mov x0, x24
    bl _nbtw_raw
    add x0, sp, #D_NV
    mov x1, x19
    mov w2, w26
    bl Ldat_read
    cbz x0, 1f
    mov x25, x0
    mov x0, x24
    add x1, sp, #D_NV
    add x2, sp, #D_OWN
    bl _save_rest
    mov x0, x25
    bl _free
1:  W_END x24
    W_INT x24, "DataVersion", #DATA_VERSION
    W_END x24
    ldp x0, x1, [sp, #D_NW]
    add x2, sp, #D_LEN
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x25, x0
    mov x0, x24
    bl _nbtw_free
    cbz x25, 9f
    add x0, sp, #D_PATH
    mov x1, #0
    mov w2, w26
    bl Ldat_path
    add x0, sp, #D_PATH
    bl _rt_mkdirs
    add x0, sp, #D_PATH
    mov x1, x19
    mov w2, w26
    bl Ldat_path
    add x0, sp, #D_PATH
    mov x1, x25
    ldr x2, [sp, #D_LEN]
    bl _rt_write_file
    mov w23, w0
    mov x0, x25
    bl _free
    cbnz w23, 9f
    str x22, [x21]
8:  mov w23, #0
9:  mov w0, w23
    LEAVE

; ---------------------------------------------------------------- the player

; _save_player_nbt(NV *out) -> 1 and the player compound of the last _save_load_level, in a guest's turn of his _save_player_load, or 0.
; It stays valid until the next one, _save_player_drop or _save_init. Main thread.
FN _save_player_nbt
    ADR x9, player_nbt
    ldp x1, x2, [x9]
    cbz x1, 1f
    b _nbtr_root
1:  mov w0, #0
    ret

; uuid_text(char out[40], const u8[16]): the form with dashes
Luuid_text:
    ENTER 48
    ldp x9, x10, [x1]
    rev x9, x9
    rev x10, x10
    lsr x11, x9, #32
    ubfx x12, x9, #16, #16
    stp x11, x12, [sp]
    and x11, x9, #0xffff
    lsr x12, x10, #48
    stp x11, x12, [sp, #16]
    and x10, x10, #0xffffffffffff
    str x10, [sp, #32]
    mov x1, #40
    CSTR x2, "%08llx-%04llx-%04llx-%04llx-%012llx"
    bl _snprintf
    LEAVE

; player_uuid(const NV *data, NV *scratch, char text[40]) -> 1 when level.dat names its player: text is the name of the file. Else 0.
Lplayer_uuid:
    ENTER
    mov x19, x1
    mov x20, x2
    mov x1, x0
    mov x0, x19
    CSTR x2, "singleplayer_uuid"
    bl _nbtr_get
    ldr w9, [x19, #NV_COUNT]
    cmp w0, #TAG_STRING
    b.eq 3f
    cmp w0, #TAG_INTS
    ccmp w9, #4, #0, eq
    b.ne 5f
    mov x0, x20
    ldr x1, [x19, #NV_PTR]
    bl Luuid_text
    mov w0, #1
    b 9f
3:  cmp w9, #36                     ; the form with dashes; nothing else may become a file name
    b.ne 5f
    ldr x10, [x19, #NV_PTR]
    mov x11, x20
4:  ldrb w12, [x10], #1
    orr w13, w12, #0x20
    sub w14, w13, #'a'
    sub w15, w12, #'0'
    cmp w12, #'-'
    ccmp w15, #10, #0, ne
    ccmp w14, #6, #0, hs
    b.hs 5f
    strb w13, [x11], #1
    subs w9, w9, #1
    b.ne 4b
    strb wzr, [x11]
    mov w0, #1
    b 9f
5:  mov w0, #0
9:  LEAVE

; player_file(uuid text, NV *root) -> x0 the bytes root points into, for _free, w1 = 1; or NULL, w1 = 0: there is none, -1: it is
; damaged or of another version (Horizon and vanilla convert older ones). A file that is there and damaged is not passed
; over: the next save would replace it. Only where it is missing the one before it counts.
Lplayer_file:
    ENTER PATH_CAP+64
    mov x19, x0
    mov x20, x1
    CSTR x22, ".dat"
    CSTR x23, ".dat_old"
1:  add x0, sp, #64
    mov x1, x19
    mov x2, x22
    bl Lplayer_path
    add x0, sp, #64
    mov w1, #0
    bl _fs_access
    cbz w0, 2f
    cmp x22, x23
    mov x22, x23
    b.ne 1b
    mov x21, #0
    mov w24, #0
    b 9f
2:  mov w24, #-1
    add x0, sp, #64
    mov x1, sp
    bl Lread_dat
    mov x21, x0
    cbz x0, 9f
    mov x0, x20
    mov x1, x21
    ldr x2, [sp]
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #16
    mov x1, x20
    CSTR x2, "DataVersion"
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #16
    bl _nbtr_int
    mov w9, #DATA_VERSION
    cmp x0, x9
    b.ne 8f
    mov w24, #1
    b 9f
8:  mov x0, x21
    bl _free
    mov x21, #0
9:  mov x0, x21
    mov w1, w24
    LEAVE

; player_time(uuid text) -> when that player's file was written, in nanoseconds, 0 without one
Lplayer_time:
    ENTER PATH_CAP+160
    mov x19, x0
    CSTR x20, ".dat"
    CSTR x21, ".dat_old"
1:  add x0, sp, #160
    mov x1, x19
    mov x2, x20
    bl Lplayer_path
    add x0, sp, #160
    mov x1, sp
    bl _fs_stat
    cbz w0, 2f
    cmp x20, x21
    mov x20, x21
    b.ne 1b
    mov x0, #0
    b 9f
2:  ldp x0, x9, [sp, #48]           ; st_mtimespec
    MOV32 x10, 1000000000
    madd x0, x0, x10, x9
9:  LEAVE

; player_path(buf of PATH_CAP, uuid text or NULL for the folder, x2 what comes after it)
Lplayer_path:
    ENTER 80
    mov x19, x0
    mov x3, #0
    cbz x1, 1f
    stp x1, x2, [sp]
    add x0, sp, #16
    mov x1, #64
    CSTR x2, "%s%s"
    bl _snprintf
    add x3, sp, #16
1:  mov x0, x19
    mov x1, #PATH_CAP
    mov w2, #SP_PLAYERS
    bl _save_path
    LEAVE

; copy_file(from, to) -> 0 or -1: to becomes the same file as from, in one step. A second name for it where the disk has those,
; since every file here is replaced and never written to; else a copy.
Lcopy_file:
    ENTER PATH_CAP+16
    mov x19, x0
    mov x20, x1
    str x20, [sp]
    add x0, sp, #16
    mov x1, #PATH_CAP
    CSTR x2, "%s.new"
    bl _snprintf
    add x0, sp, #16
    bl _unlink
    mov x0, x19
    add x1, sp, #16
    bl _link
    cbnz w0, 1f
    add x0, sp, #16
    mov x1, x20
    bl _rename
    mov w21, w0
    add x0, sp, #16                 ; still there when both names were one file already
    bl _unlink
    b 9f
1:  mov w21, #-1
    mov x0, x19
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    mov x22, x0
    mov x0, x20
    mov x1, x22
    ldr x2, [sp]
    bl _rt_write_file
    mov w21, w0
    mov x0, x22
    bl _free
9:  mov w0, w21
    LEAVE

; store(NW*, path) -> 0 or -1: the compound as a gzip file, replaced in one step. The one before stays as <path>_old, as in
; vanilla. Frees the writer.
Lstore:
    ENTER PATH_CAP+32               ; [sp] length, [sp,#16] a variadic argument, [sp,#32] path
    mov x19, x0
    mov x20, x1
    ldp x0, x1, [x19, #NW_BUF]
    mov x2, sp
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x22, x0
    mov x0, x19
    bl _nbtw_free
    mov w23, #-1
    cbz x22, 9f
    bl _set_later_mine
    mov w24, w0
    cbnz w0, 2f                     ; no file is touched, and a worker may hold the lock for long
    ADR x0, save_lock               ; two writers would share the temporary file
    bl _pthread_mutex_lock
2:  str x20, [sp, #-16]!
    add x0, sp, #16+32
    mov x1, #PATH_CAP
    CSTR x2, "%s_old"
    bl _snprintf
    add sp, sp, #16
    mov x0, x20
    add x1, sp, #32
    bl _set_old
    cbnz w0, 1f
    mov x0, x20
    add x1, sp, #32
    bl Lcopy_file                   ; without a file yet there is nothing to keep
1:
    mov x0, x20
    mov x1, x22
    ldr x2, [sp]
    bl _rt_write_file
    mov w23, w0
    cbnz w24, 3f
    ADR x0, save_lock
    bl _pthread_mutex_unlock
3:  mov x0, x22
    bl _free
9:  mov w0, w23
    LEAVE

; world_gen(i64 seed, const NV *old Data) -> 0 or -1: data/minecraft/world_gen_settings.dat, once per world. A file with
; dimensions keeps all but the seed. A new one is Horizon's for the default world (preset_generation.rs).
Lworld_gen:
    ENTER 80                        ; [sp] NW, [sp,#32] NV
    ADR x21, gen_seen
    mov w22, #0
    ldr x9, [x21]
    cbnz x9, 9f
    mov x19, x0
    mov x23, x1
    mov x20, sp
    mov x0, x20
    bl _nbtw_init
    W_BEGIN x20, ""
    mov x0, x20
    CSTR x1, "seed"
    mov x2, x19
    bl _nbtw_long
    add x0, sp, #32
    CSTR x1, "world_gen_settings"
    bl _save_dat_read
    cbz x0, 1f
    mov x24, x0
    R_GET 32, 32, "dimensions"
    mov w25, w0
    mov x0, x24
    bl _free
    cmp w25, #TAG_COMPOUND
    b.eq 2f
1:  mov w25, #1
    W_FLAG "generate_structures", w25
    mov w25, #0
    W_FLAG "bonus_chest", w25
    W_BEGIN x20, "dimensions"
.macro DIM name, type, settings, source, preset
    W_BEGIN x20, "\name"
    W_STR x20, "type", "\type"
    W_BEGIN x20, "generator"
    W_STR x20, "type", "minecraft:noise"
    W_STR x20, "settings", "\settings"
    W_BEGIN x20, "biome_source"
    W_STR x20, "type", "\source"
.ifnb \preset
    W_STR x20, "preset", "\preset"
.endif
    W_END x20
    W_END x20
    W_END x20
.endm
    DIM minecraft:overworld, minecraft:overworld, minecraft:overworld, minecraft:multi_noise, minecraft:overworld
    DIM minecraft:the_nether, minecraft:the_nether, minecraft:nether, minecraft:multi_noise, minecraft:nether
    DIM minecraft:the_end, minecraft:the_end, minecraft:end, minecraft:the_end
    W_END x20
    add x0, sp, #32                 ; what our older level.dat had besides
    mov x1, x23
    CSTR x2, "WorldGenSettings"
    bl Lold_part
    mov x0, x20
    add x1, sp, #32
    ADR x2, gen_keys
    bl Lrest_but
2:  W_END x20
    CSTR x0, "world_gen_settings"
    mov x1, x20
    mov x2, x21
    bl _save_dat_write
    mov w22, w0
    mov x0, x20
    bl _nbtw_free
9:  mov w0, w22
    LEAVE

; key_in(const NV *entry, x1 pointers to names up to a 0, x2 bytes from one to the next) -> 1 or 0
Lkey_in:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
1:  ldr x22, [x20]
    mov w0, #0
    cbz x22, 9f
    add x20, x20, x21
    mov x0, x22
    bl _strlen
    ldr w2, [x19, #NV_KEYLEN]
    cmp x0, x2
    b.ne 1b
    ldr x1, [x19, #NV_KEY]
    mov x0, x22
    bl _memcmp
    cbnz w0, 1b
    mov w0, #1
9:  LEAVE

; world_nbt(x20 NW*, x1 the old Data): what WS has for level.dat, into the open Data. Keeps x19-x28.
Lworld_nbt:
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    add x0, sp, #64
    CSTR x2, "difficulty_settings"
    bl Lold_part
    ADR x21, _save_ws
    add x0, sp, #32
    mov x1, #0
    bl _gettimeofday
    ldr x2, [sp, #32]
    ldrsw x9, [sp, #40]
    mov x10, #1000
    sdiv x9, x9, x10
    madd x2, x2, x10, x9
    mov x0, x20
    CSTR x1, "LastPlayed"
    str x2, [sp, #32]
    bl _nbtw_long
    mov x0, x20
    CSTR x1, "horizon_asm:saved"
    ldr x2, [sp, #32]
    bl _nbtw_long
    W_BEGIN x20, "Version"
    W_STR x20, "Name", "26.4.1"     ; crates/horizon-core/src/version.rs
    W_INT x20, "Id", #DATA_VERSION
    mov w22, #0
    W_FLAG "Snapshot", w22
    W_STR x20, "Series", "main"
    W_END x20
    W_BEGIN x20, "difficulty_settings"
    ldr w9, [x21, #WS_DIFFICULTY]
    ADR x10, difficulties
    and w9, w9, #3
    ldr x2, [x10, w9, uxtw #3]
    mov x0, x20
    CSTR x1, "difficulty"
    bl _nbtw_string
    ldr w22, [x21, #WS_HARDCORE]
    W_FLAG "hardcore", w22
    ldr w22, [x21, #WS_LOCKED]
    W_FLAG "locked", w22
    mov x0, x20
    add x1, sp, #64
    ADR x2, diff_keys
    bl Lrest_but
    W_END x20
    ldr w22, [x21, #WS_COMMANDS]
    W_FLAG "allowCommands", w22
    ldr w22, [x21, #WS_HASSPAWN]
    W_FLAG "initialized", w22
    cbz w22, 1f
    W_BEGIN x20, "spawn"
    mov x0, x20
    CSTR x1, "pos"
    add x2, x21, #WS_SPAWN
    mov w3, #3
    bl _nbtw_ints
    W_STR x20, "dimension", "minecraft:overworld"
    mov x0, x20
    CSTR x1, "yaw"
    ldr s0, [x21, #WS_SPAWNROT]
    bl _nbtw_float
    mov x0, x20
    CSTR x1, "pitch"
    ldr s0, [x21, #WS_SPAWNROT+4]
    bl _nbtw_float
    W_END x20
1:  ldp x21, x22, [sp, #16]
    ldp x29, x30, [sp], #112
    ret

.set P_NW, 48                   ; what hook 5 wrote, as a root compound
.set P_OWN, 80                  ; NV of that
.set P_IT, 128
.set P_E, 160
.set P_NAME, 208                ; an NV
.set P_ROOT, 256                ; NVs of the file that was loaded
.set P_DATA, 304
.set P_TEXT, 400                ; the player's UUID
.set P_PL, 440                  ; NW of the player's file
.set P_PATH, 480
; _save_player_put(NW *, const PL*) -> w0 1: the player's file as it would be saved now, as a root compound in a writer that
; _nbtw_init has made: what is ours, what hook 5 writes and what was loaded and nobody else writes. Nothing is changed. Main
; thread, because of hook 5.
FN _save_player_put
    ENTER P_PL+8                    ; a multiple of 16
    mov x20, x0
    mov x21, x1
    add x0, sp, #P_NW
    bl _nbtw_init
    add x25, sp, #P_NW
    W_BEGIN x25, ""
    HOOK 24, 5
    cbz x24, 1f
    mov x0, x25
    mov x1, x21
    blr x24
1:  W_END x25
    add x0, sp, #P_OWN
    ldp x1, x2, [x25, #NW_BUF]
    bl _nbtr_root
    cbnz w0, 1f
    CSTR x0, "save: the player hook wrote a broken compound"
    bl _rt_panic
1:
    add x0, sp, #P_TEXT
    ADR x1, player_id               ; a guest's turn, or 0
    ldp x9, x10, [x1]
    orr x9, x9, x10
    ADR x10, owner
    cmp x9, #0
    csel x1, x10, x1, eq
    bl Luuid_text
    W_BEGIN x20, ""
    W_INT x20, "DataVersion", #DATA_VERSION
    mov x0, x20
    CSTR x1, "UUID"
    add x2, sp, #P_TEXT
    bl Luuid_ints
    mov x0, x20
    CSTR x1, "Dimension"
    ADR x9, _dim_player
    ldr w9, [x9]
    ADR x2, dim_names
    ldr x2, [x2, x9, lsl #3]
    bl _nbtw_string
    mov x0, x20
    CSTR x1, "Pos"
    add x2, x21, #PL_POS
    bl Ldoubles3
    mov x0, x20
    CSTR x1, "Motion"
    add x2, x21, #PL_VEL
    bl Ldoubles3
    mov x0, x20
    CSTR x1, "Rotation"             ; yaw, pitch
    mov w2, #TAG_FLOAT
    mov w3, #2
    bl _nbtw_list
    mov x0, x20
    mov x1, #0
    ldr s0, [x21, #PL_YAW]
    bl _nbtw_float
    mov x0, x20
    mov x1, #0
    ldr s0, [x21, #PL_PITCH]
    bl _nbtw_float
    ADR x22, player_fields
1:  ldr x1, [x22], #16
    cbz x1, 3f
    mov x23, x1
    mov x2, x1                      ; the hook's own come first
    add x1, sp, #P_OWN
    add x0, sp, #P_NAME
    bl _nbtr_get
    cbnz w0, 1b
    mov x1, x23
    ldp w9, w10, [x22, #-8]
    ldr w2, [x21, w10, uxtw]
    mov x0, x20
    cmp w9, #TAG_INT
    b.ne 2f
    bl _nbtw_int
    b 1b
2:  fmov s0, w2
    bl _nbtw_float
    b 1b
3:  GOT x9, _port_cool
    ldr w22, [x9]
    W_INT x20, "PortalCooldown", w22
    mov x0, x20                     ; block states like those of a palette
    CSTR x1, "horizon_asm:hotbar"
    mov w2, #TAG_COMPOUND
    mov w3, #9
    bl _nbtw_list
    mov w22, #0
4:  mov x0, x20
    mov x1, #0
    bl _nbtw_begin
    add x9, x21, #PL_HOTBAR
    ldrh w1, [x9, w22, uxtw #1]
    ADR x9, _st_count
    ldr w9, [x9]
    cmp w1, w9
    csel w1, w1, wzr, lo
    mov x0, x20
    bl Lstate_nbt
    W_END x20
    add w22, w22, #1
    cmp w22, #9
    b.ne 4b
    ldp x1, x2, [x25, #NW_BUF]      ; what the hook wrote, without head and end
    add x1, x1, #3
    sub x2, x2, #4
    mov x0, x20
    bl _nbtw_raw
    ; What was loaded and nobody has written
    add x0, sp, #P_E
    bl _save_player_nbt
    cbz w0, 6f
    add x0, sp, #P_IT
    add x1, sp, #P_E
    bl _nbtr_iter
5:  add x0, sp, #P_IT
    add x1, sp, #P_E
    bl _nbtr_next
    cbz w0, 6f
.macro NOTIN list, step
    add x0, sp, #P_E
    ADR x1, \list
    mov x2, #\step
    bl Lkey_in
    cbnz w0, 5b
.endm
    NOTIN own_keys, 8
    NOTIN player_fields, 16
    cbz x24, 51f
    NOTIN sv_keys, 8
    ; Any other key the hook has written
    add x0, sp, #P_NAME
    add x1, sp, #P_OWN
    bl _nbtr_iter                   ; an NI fits into the NV
52: add x0, sp, #P_NAME
    add x1, sp, #P_ROOT             ; not in use here
    bl _nbtr_next
    cbz w0, 51f
    ldr w2, [sp, #P_ROOT+NV_KEYLEN]
    ldr w9, [sp, #P_E+NV_KEYLEN]
    cmp w2, w9
    b.ne 52b
    ldr x0, [sp, #P_ROOT+NV_KEY]
    ldr x1, [sp, #P_E+NV_KEY]
    bl _memcmp
    cbz w0, 5b
    b 52b
51: mov x0, x20
    add x1, sp, #P_E
    bl _save_entry
    b 5b
6:  mov x0, x25
    bl _nbtw_free
    W_END x20                       ; the player
    mov w0, #1
    LEAVE

; _save_level(const LD*) -> 0 or -1. The player goes to players/data/<uuid>.dat, the seed to world_gen_settings.dat and the
; rest to level.dat, last, with vanilla's keys where vanilla has them. Each file is replaced in one step. Main thread, because
; of hook 5.
FN _save_level
    ENTER P_PATH+PATH_CAP
    NEED_WORLD
    mov x19, x0
    mov x20, sp                     ; [sp] NW, [sp,#32] length
    add x21, x19, #LD_PLAYER
    mov x0, x20
    bl _nbtw_init
    W_BEGIN x20, ""
    W_BEGIN x20, "Data"
    W_INT x20, "DataVersion", #DATA_VERSION
    W_INT x20, "version", #19133    ; the level format, "Anvil"
    add x0, sp, #P_ROOT             ; what the file has beyond what is written here
    bl Lold_root
    add x0, sp, #P_DATA
    add x1, sp, #P_ROOT
    CSTR x2, "Data"
    bl Lold_part
    mov x0, x20
    add x1, sp, #P_DATA
    ADR x2, data_keys
    ADR x9, _save_packs_fn
    ldr x22, [x9]
    ADR x9, data_keys_dp
    cmp x22, #0
    csel x2, x2, x9, eq
    bl Lrest_but
    cbz x22, 14f
    mov x0, x20
    blr x22
14: CSTR x2, "World"
    ADR x9, world_name
    ldr x9, [x9]
    cmp x9, #0
    csel x2, x9, x2, ne
    b.ne 12f
    ldr w9, [sp, #P_DATA+NV_TYPE]
    cbz w9, 12f
    str x2, [sp, #P_E]
    add x0, sp, #P_NAME
    add x1, sp, #P_DATA
    CSTR x2, "LevelName"
    bl _nbtr_get
    ldr x2, [sp, #P_E]
    cmp w0, #TAG_STRING
    b.ne 12f
    mov x0, x20                     ; as it is
    add x1, sp, #P_NAME
    bl _save_entry
    b 13f
12: mov x0, x20
    CSTR x1, "LevelName"
    bl _nbtw_string
13: add x1, sp, #P_DATA
    bl Lworld_nbt
    ldr w22, [x21, #PL_MODE]
    W_INT x20, "GameType", w22
    mov x0, x20
    CSTR x1, "Time"
    ldr x2, [x19, #LD_TIME]
    bl _nbtw_long
    ; The player it names
    add x0, sp, #P_TEXT
    ADR x1, owner
    bl Luuid_text
    mov x0, x20
    CSTR x1, "singleplayer_uuid"
    add x2, sp, #P_TEXT
    bl Luuid_ints
    mov x26, x20
    add x20, sp, #P_PL
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    mov x1, x21
    bl _save_player_put
    add x0, sp, #P_PATH
    mov x1, #0
    bl Lplayer_path
    add x0, sp, #P_PATH
    bl _rt_mkdirs
    add x0, sp, #P_PATH
    add x1, sp, #P_TEXT
    CSTR x2, ".dat"
    bl Lplayer_path
    mov x0, x20
    add x1, sp, #P_PATH
    bl Lstore
    mov w23, w0
    mov x20, x26
    cbnz w23, 7f
    ldr x0, [x19, #LD_SEED]
    add x1, sp, #P_DATA
    bl Lworld_gen
    mov w23, w0
7:  W_END x20                       ; Data
    mov x0, x20
    add x1, sp, #P_ROOT
    ADR x2, root_keys
    bl Lrest_but
    W_END x20
    cbz w23, 8f                     ; level.dat no longer has the player and the seed, so it comes after them
    mov x0, x20
    bl _nbtw_free
    b 9f
8:  add x0, sp, #P_PATH
    bl Llevel_path
    mov x0, x20
    add x1, sp, #P_PATH
    bl Lstore
    mov w23, w0
    cbnz w0, 9f
    ADR x9, owner_moves             ; level.dat names the account now: what lies under the offline name is out of use
    ldr w10, [x9]
    cbz w10, 9f
    str wzr, [x9]
    bl Lput_offline_aside
9:  cbnz w23, 91f
    GOT x16, _tkt_save_all          ; each dimension's chunk_tickets.dat
    blr x16
    mov w23, w0
91: mov w0, w23
    LEAVE

; put_offline_aside(): the offline player's files become .dat_offline and .dat_old_offline (Horizon's migrate_owner)
Lput_offline_aside:
    ENTER 2*PATH_CAP+48
    mov x0, sp
    ADR x1, owner+16
    bl Luuid_text
.irp ext, dat, dat_old
    add x0, sp, #48
    mov x1, sp
    CSTR x2, ".\ext"
    bl Lplayer_path
    add x0, sp, #48+PATH_CAP
    mov x1, sp
    CSTR x2, ".\ext\()_offline"
    bl Lplayer_path
    add x0, sp, #48
    add x1, sp, #48+PATH_CAP
    bl _fs_rename
.endr
    LEAVE

; uuid_ints(NW*, name, uuid text): an entry with its four ints
Luuid_ints:
    ENTER 32
    stp x0, x1, [sp, #16]
    mov x9, #0
    mov w10, #0                     ; digits
1:  ldrb w11, [x2], #1
    cbz w11, 3f
    cmp w11, #'-'
    b.eq 1b
    orr w12, w11, #0x20
    sub w12, w12, #'a'-10
    sub w13, w11, #'0'
    cmp w13, #10
    csel w12, w13, w12, lo
    orr w9, w12, w9, lsl #4
    add w10, w10, #1
    tst w10, #7
    b.ne 1b
    sub w12, w10, #8
    asr w12, w12, #1
    mov x13, sp
    str w9, [x13, w12, sxtw]
    cmp w10, #32
    b.lo 1b
3:  ldp x0, x1, [sp, #16]
    mov x2, sp
    mov w3, #4
    bl _nbtw_ints
    LEAVE

; _save_load_level(LD*) -> 1, or 0 and LD untouched if level.dat is missing, or it or its player is damaged or of another version.
; 2: the world is there but this player has not been in it (a world from a server; load_owner in Horizon's playerdata.rs). LD has
; its time and seed then and PL_MODE is the world's; the rest of the player is the caller's to make. Nobody else's file is taken.
; The player is the one level.dat names, else the owner's own file (_save_owner), else our older level.dat. Whoever it was, the
; next _save_level writes it under the owner's UUID; other files stay, but the offline name's is put aside for the account's.
; Seed, time and the position are required. Other player fields that are absent keep the caller's values.
; _save_pldim says in which dimension the player is. 1 only if _dim_can allows it; the caller goes there (_save_dim) before the first chunk.
; PREV values follow the loaded ones and PL_INPUT is 0. Then hook 6 gets the player compound. Main thread.
.set L_ROOT, 0
.set L_DATA, 48
.set L_PLAYER, 96
.set L_V, 144
.set L_ITER, 192
.set L_LD, 224                  ; the new contents
.set L_SIZE, L_LD+LD_SIZE       ; u64, then the path
.set L_PATH, L_SIZE+16
.set L_TEXT, L_PATH+PATH_CAP    ; UUIDs: the one level.dat names, the owner's, the owner's without an account
.set L_OWN, L_TEXT+48
.set L_OFF, L_OWN+48
.set L_NV2, L_OFF+48
.set L_PL, L_LD+LD_PLAYER
FN _save_load_level
    ENTER L_NV2+48
    mov x19, x0
    mov x21, #0
    mov x25, #0                     ; the bytes of the player's file
    mov w20, #0
    ADR x9, _save_elsewhere
    str wzr, [x9]
    bl Lplayer_forget
    add x0, sp, #L_LD
    mov x1, x19
    mov x2, #LD_SIZE
    bl _memcpy
    add x0, sp, #L_PATH
    bl Llevel_path
    add x0, sp, #L_PATH
    add x1, sp, #L_SIZE
    bl Lread_dat
    mov x21, x0
    cbz x0, 9f
    add x0, sp, #L_ROOT
    mov x1, x21
    ldr x2, [sp, #L_SIZE]
    bl _nbtr_root
    cbz w0, 9f
    R_GET L_DATA, L_ROOT, "Data"
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    R_GET L_V, L_DATA, "Time"
    cmp w0, #TAG_LONG
    b.ne 9f
    add x0, sp, #L_V
    bl _nbtr_int
    str x0, [sp, #L_LD+LD_TIME]
    ; The seed: world_gen_settings.dat, or our older level.dat (save.rs read_root)
    add x0, sp, #L_PLAYER
    CSTR x1, "world_gen_settings"
    bl _save_dat_read
    mov x22, x0
    cbz x0, 1f
    R_GET L_V, L_PLAYER, "seed"
    cmp w0, #TAG_LONG
    b.eq 2f
1:  R_GET L_PLAYER, L_DATA, "WorldGenSettings"
    mov w9, w0
    mov w0, #0
    cbz w9, 2f
    R_GET L_V, L_PLAYER, "seed"
2:  mov w23, w0
    mov x0, #0
    cmp w23, #TAG_LONG
    b.ne 3f
    add x0, sp, #L_V
    bl _nbtr_int
    str x0, [sp, #L_LD+LD_SEED]
3:  mov x0, x22
    bl _free
    cmp w23, #TAG_LONG
    b.ne 9f
    ; The player: x25 the file's bytes, L_PLAYER its root, w24 = 1 when there is one
    add x0, sp, #L_OWN
    ADR x1, owner
    bl Luuid_text
    add x0, sp, #L_OFF
    ADR x1, owner+16
    bl Luuid_text
    mov w24, #0
    mov w26, #0                     ; 1: the owner's offline file is another one
    add x0, sp, #L_OWN
    add x1, sp, #L_OFF
    bl _strcmp
    cmp w0, #0
    cset w26, ne
    add x0, sp, #L_DATA
    add x1, sp, #L_V
    add x2, sp, #L_TEXT
    bl Lplayer_uuid
    cbnz w0, 4f
    add x0, sp, #L_TEXT             ; nobody: the owner's offline name, if there is such a file
    add x1, sp, #L_OFF
    mov x2, #40
    bl _strlcpy
4:  add x0, sp, #L_TEXT
    add x1, sp, #L_OFF
    bl _strcmp
    cmp w0, #0
    ccmp w26, #0, #4, eq
    cset w26, ne
    add x0, sp, #L_TEXT
    add x1, sp, #L_PLAYER
    bl Lplayer_file
    mov x25, x0
    mov w24, w1
    tbnz w24, #31, 9f
    add x0, sp, #L_TEXT
    add x1, sp, #L_OWN
    bl _strcmp
    cbz w0, 5f
    ; The owner's own, which the next save replaces: it has to be readable
    add x0, sp, #L_OWN
    add x1, sp, #L_NV2
    bl Lplayer_file
    mov x22, x0
    tbnz w1, #31, 9f
    cbz w1, 43f
    cbz w24, 41f
    cbz w26, 42f                    ; somebody else's name in level.dat: that one is the world's player
    add x0, sp, #L_OWN              ; the account's and its offline name's: the newer one
    bl Lplayer_time
    mov x23, x0
    add x0, sp, #L_TEXT
    bl Lplayer_time
    cmp x23, x0
    b.le 42f
    mov x0, x25
    bl _free
41: mov x25, x22
    mov w24, #1
    add x10, sp, #L_NV2
    ldp q0, q1, [x10]
    ldr q2, [x10, #32]
    add x9, sp, #L_PLAYER
    stp q0, q1, [x9]
    str q2, [x9, #32]
    b 5f
42: mov x0, x22
    bl _free
    b 5f
43: cbnz w24, 5f
    mov w26, #0
5:  cbnz w24, 6f
    R_GET L_PLAYER, L_DATA, "Player"
    cmp w0, #TAG_COMPOUND
    cset w24, eq
6:  ADR x22, _save_pldim
    str wzr, [x22]
    GOT x23, _port_cool             ; who was saved in a portal stays in it until he has left it once
    str wzr, [x23]
    cbz w24, 61f
    R_GET L_V, L_PLAYER, "PortalCooldown"
    cbz w0, 64f
    add x0, sp, #L_V
    bl _nbtr_int
    str w0, [x23]
64: add x0, sp, #L_PLAYER
    bl Lplayer_dim
    str w0, [x22]
    ldr w0, [x22]
    cbz w0, 61f
    GOT x16, _dim_can               ; a direct call would stay with the weak stub
    blr x16
    cbnz w0, 61f                    ; else no: in the overworld the place would be wrong, and be saved
    ADR x9, _save_elsewhere
    ldr w10, [x22]                  ; which one, for the message
    str w10, [x9]
    b 9f
61: R_GET L_V, L_DATA, "GameType"   ; playerGameType comes after it and wins
    cbz w0, 1f
    add x0, sp, #L_V
    bl _nbtr_int
    str w0, [sp, #L_PL+PL_MODE]
1:  cbz w24, 4f
    add x0, sp, #L_PLAYER
    add x1, sp, #L_PL
    bl Lplayer_fields
    cbz w0, 9f                      ; without a place
4:  add x0, sp, #L_PL
    bl Lplayer_still
    mov x0, x19
    add x1, sp, #L_LD
    mov x2, #LD_SIZE
    bl _memcpy
    ADR x9, owner_moves
    str w26, [x9]
    cbz w24, 1f
    ADR x0, player_nbt
    add x1, sp, #L_PLAYER
    bl Lhold
1:
    ADR x0, level_nbt
    add x1, sp, #L_ROOT
    bl Lhold
    ; The world's own
    ADR x23, _save_ws
    ldr x9, [sp, #L_LD+LD_TIME]
    str x9, [x23, #WS_DAYTIME]      ; Horizon's fallback; wstate.s reads the clock
    R_GET L_V, L_DATA, "DayTime"
    cbz w0, 1f
    add x0, sp, #L_V
    bl _nbtr_int
    str x0, [x23, #WS_DAYTIME]
1:  R_FLAG L_DATA, "allowCommands", WS_COMMANDS
    R_GET L_PLAYER, L_DATA, "difficulty_settings"
    cmp w0, #TAG_COMPOUND
    b.ne 3f
    R_FLAG L_PLAYER, "hardcore", WS_HARDCORE
    R_FLAG L_PLAYER, "locked", WS_LOCKED
    R_GET L_V, L_PLAYER, "difficulty"
    ADR x27, difficulties
    mov w22, #0
2:  ldr x1, [x27, w22, uxtw #3]
    cbz x1, 3f
    add x0, sp, #L_V
    bl _nbtr_is
    cbnz w0, 4f
    add w22, w22, #1
    b 2b
4:  str w22, [x23, #WS_DIFFICULTY]
3:  R_GET L_V, L_DATA, "initialized" ; missing counts as yes (save.rs read_root)
    cbz w0, 5f
    add x0, sp, #L_V
    bl _nbtr_int
    cbz x0, 7f
5:  R_GET L_PLAYER, L_DATA, "spawn"
    cmp w0, #TAG_COMPOUND
    b.ne 7f
    R_GET L_V, L_PLAYER, "pos"
    ldr w9, [sp, #L_V+NV_COUNT]
    cmp w0, #TAG_INTS
    ccmp w9, #3, #0, eq
    b.ne 7f
    ldr x9, [sp, #L_V+NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [x23, #WS_SPAWN]
    str w12, [x23, #WS_SPAWN+8]
    mov w9, #1
    str w9, [x23, #WS_HASSPAWN]
    R_GET L_V, L_PLAYER, "yaw"
    cbz w0, 6f
    add x0, sp, #L_V
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x23, #WS_SPAWNROT]
6:  R_GET L_V, L_PLAYER, "pitch"
    cbz w0, 7f
    add x0, sp, #L_V
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x23, #WS_SPAWNROT+4]
7:
    mov w20, #2
    cbz w24, 9f
    mov w20, #1
    HOOK 22, 6
    cbz x22, 9f
    add x0, sp, #L_V
    bl _save_player_nbt
    add x0, sp, #L_V
    add x1, x19, #LD_PLAYER
    blr x22
9:  mov x0, x25
    bl _free
    mov x0, x21
    bl _free
    mov w0, w20
    LEAVE

; player_fields(const NV *player compound, PL *out) -> w0 1, 0 when it has no Pos. What is absent stays as it is in out
Lplayer_fields:
    ENTER L_LD
    mov x20, x1
    ldp q0, q1, [x0]
    ldr q2, [x0, #32]
    stp q0, q1, [sp, #L_PLAYER]
    str q2, [sp, #L_PLAYER+32]
    ; Lists of \count numbers of one type. w0 = 1 if it was there and went to x22.
.macro R_LIST key, type, count, offset
    R_GET L_V, L_PLAYER, \key
    mov w9, w0
    mov w0, #0
    cmp w9, #TAG_LIST
    b.ne 1f
    ldr w9, [sp, #L_V+NV_ELEM]
    ldr w10, [sp, #L_V+NV_COUNT]
    cmp w9, #\type
    ccmp w10, #\count, #0, eq
    b.ne 1f
    add x0, x20, #\offset
    ldr x1, [sp, #L_V+NV_PTR]
    mov w2, #\count
    bl Lcopy\type
    mov w0, #1
1:
.endm
    R_LIST "Pos", 6, 3, PL_POS
    mov w21, w0
    R_LIST "Motion", 6, 3, PL_VEL
    R_LIST "Rotation", 5, 2, PL_YAW
    ADR x22, player_fields
2:  ldr x2, [x22], #16
    cbz x2, 3f
    add x0, sp, #L_V
    add x1, sp, #L_PLAYER
    bl _nbtr_get
    ldp w9, w10, [x22, #-8]
    cmp w0, w9
    b.ne 2b
    ldr x11, [sp, #L_V+NV_PTR]
    ldr w11, [x11]
    rev w11, w11
    str w11, [x20, w10, uxtw]
    b 2b
3:  R_GET L_V, L_PLAYER, "horizon_asm:hotbar"
    ldr w9, [sp, #L_V+NV_COUNT]
    cmp w0, #TAG_BYTES
    b.eq 5f
    cmp w0, #TAG_LIST
    ccmp w9, #9, #0, eq
    b.ne 4f
    add x0, sp, #L_ITER
    add x1, sp, #L_V
    bl _nbtr_iter
    mov w22, #0
1:  add x0, sp, #L_ITER
    add x1, sp, #L_V
    bl _nbtr_next
    cbz w0, 4f
    add x0, sp, #L_V
    bl Lblock_state
    tbnz w0, #31, 2f                ; the slot keeps the caller's block
    add x9, x20, #PL_HOTBAR
    strh w0, [x9, w22, uxtw #1]
2:  add w22, w22, #1
    cmp w22, #9
    b.ne 1b
    b 4f
5:  cmp w9, #16                     ; the first version: 9 ids of its 50 blocks, padded to 16
    b.ne 4f
    ldr x9, [sp, #L_V+NV_PTR]
    ADR x10, _old_state
    add x11, x20, #PL_HOTBAR
    mov w12, #9
1:  ldrb w13, [x9], #1
    cmp w13, #NUM_OLD
    csel w13, w13, wzr, lo
    ldrh w13, [x10, w13, uxtw #1]
    strh w13, [x11], #2
    subs w12, w12, #1
    b.ne 1b
4:  mov w0, w21
    LEAVE

; player_still(PL*): nothing to interpolate from yet
Lplayer_still:
    mov x9, x0
    ldp x10, x11, [x9, #PL_POS]
    ldr x12, [x9, #PL_POS+16]
    stp x10, x11, [x9, #PL_PREV]
    str x12, [x9, #PL_PREV+16]
    str wzr, [x9, #PL_INPUT]
    ldr w10, [x9, #PL_EYE]
    str w10, [x9, #PL_EYEPREV]
    ldr w10, [x9, #PL_BOB]
    str w10, [x9, #PL_BOBPREV]
    ret

; player_dim(const NV *player compound) -> w0 the dimension it names: 0 when it names none, 3 for somebody else's
Lplayer_dim:
    ENTER NV_SIZE
    mov x1, x0
    mov x0, sp
    CSTR x2, "Dimension"
    bl _nbtr_get
    mov w20, #0
    cbz w0, 2f
    ADR x19, dim_names
1:  ldr x1, [x19], #8
    cbz x1, 2f
    mov x0, sp
    bl _nbtr_is
    cbnz w0, 2f
    add w20, w20, #1
    b 1b
2:  mov w0, w20
    LEAVE

; ---------------------------------------------------------------- the files of guests

; is_owner(const u8 uuid[16]) -> w0 1: that is the open world's own player, whose file _save_level writes. A leaf
Lis_owner:
    ADR x9, owner
    ldp x10, x11, [x9]
    ldp x12, x13, [x0]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    cset w0, eq
    ret

; _save_player_drop(): what _save_player_load keeps for the guest whose turn it is goes away. Before his seat is freed. The
; host's stays: does nothing then.
FN _save_player_drop
    ADR x10, player_id
    ldp x11, x12, [x10]
    orr x11, x11, x12
    cbz x11, 1f
    stp xzr, xzr, [x10]
    ADR x9, player_nbt
    ldr x0, [x9]
    stp xzr, xzr, [x9]
    b _free
1:  ret

; _save_player_load(const u8 uuid[16] big-endian, PL*) -> 1 loaded; 2 loaded but for the place, because that is in another
; dimension than the open one, or none is saved; 0 this player was never here; -1 the file is damaged or of another version, or
; this is the world's own player: refuse the login (playerdata.rs load_failure), or the next save would replace what is there.
; In the guest's turn (_srv_seat_swap, with _save_seat and _port_seat in the list), after everything of a new player is set. With 0 and
; -1 PL and all that hook 6 reads stay as they are. What nobody reads is kept in the seat for _save_player_as. Main thread.
.set G_ROOT, 0
.set G_V, 48
.set G_TEXT, 96
.set G_PL, 144
FN _save_player_load
    ENTER G_PL+PL_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, #0
    mov w22, #-1
    bl Lis_owner
    cbnz w0, 9f
    bl _save_player_drop
    ADR x23, player_nbt
    ldr x9, [x23]
    cbnz x9, 9f                     ; the host's: this is not a guest's turn
    add x0, sp, #G_TEXT
    mov x1, x19
    bl Luuid_text
    add x0, sp, #G_TEXT
    add x1, sp, #G_ROOT
    bl Lplayer_file
    mov x21, x0
    mov w22, w1
    ldp x9, x10, [x19]
    ADR x11, player_id
    stp x9, x10, [x11]
    tbz w22, #31, 1f
    str x22, [x23, #8]              ; no bytes and a length: _save_player_as leaves the file alone
1:  cmp w22, #1
    b.ne 9f
    add x0, sp, #G_PL
    mov x1, x20
    mov x2, #PL_SIZE
    bl _memcpy
    add x0, sp, #G_ROOT
    add x1, sp, #G_PL
    bl Lplayer_fields
    mov w24, w0
    fmov d1, #10.0                  ; Entity.load: a component of Motion over 10 is none (playerdata.rs apply)
    add x9, sp, #G_PL+PL_VEL
    mov w10, #3
2:  ldr d0, [x9]
    fabs d2, d0
    fcmp d2, d1
    b.ls 3f
    str xzr, [x9]
3:  add x9, x9, #8
    subs w10, w10, #1
    b.ne 2b
    add x0, sp, #G_ROOT
    bl Lplayer_dim
    ADR x9, _dim_player
    ldr w9, [x9]
    cmp w0, w9
    ccmp w24, #0, #4, eq
    b.ne 4f
    mov w22, #2
    ldp x9, x10, [x20, #PL_POS]
    ldr x11, [x20, #PL_POS+16]
    add x12, sp, #G_PL
    stp x9, x10, [x12, #PL_POS]
    str x11, [x12, #PL_POS+16]
    stp xzr, xzr, [x12, #PL_VEL]
    str xzr, [x12, #PL_VEL+16]
    str wzr, [x12, #PL_FALL]
4:  add x0, sp, #G_PL
    bl Lplayer_still
    mov x0, x20
    add x1, sp, #G_PL
    mov x2, #PL_SIZE
    bl _memcpy
    R_GET G_V, G_ROOT, "PortalCooldown"
    mov w9, w0
    mov x0, #0
    cbz w9, 5f
    add x0, sp, #G_V
    bl _nbtr_int
5:  GOT x9, _port_cool
    str w0, [x9]
    mov x0, x23
    add x1, sp, #G_ROOT
    bl Lhold
    HOOK 24, 6
    cbz x24, 9f
    add x0, sp, #G_V
    bl _save_player_nbt
    add x0, sp, #G_V
    mov x1, x20
    blr x24
9:  mov x0, x21
    bl _free
    mov w0, w22
    LEAVE

; _save_player_as(const u8 uuid[16] big-endian, const PL*) -> 0, or -1 and the file is as it was: it could not be written, no
; world is open, it is the world's own player, or _save_player_load has said -1 for it. In the guest's turn. Main thread.
.set A_NW, 0
.set A_TEXT, 32
.set A_PATH, 80
FN _save_player_as
    ENTER A_PATH+PATH_CAP
    mov x19, x0
    mov x20, x1
    mov w22, #-1
    ADR x9, save_dir
    ldrb w9, [x9]
    cbz w9, 9f
    bl Lis_owner
    cbnz w0, 9f
    ADR x9, player_nbt
    ldp x9, x10, [x9]
    cbnz x9, 1f
    cbnz x10, 9f
1:  ADR x21, player_id
    ldp x23, x24, [x21]
    ldp x9, x10, [x19]
    stp x9, x10, [x21]
    add x0, sp, #A_NW
    bl _nbtw_init
    add x0, sp, #A_NW
    mov x1, x20
    bl _save_player_put
    stp x23, x24, [x21]
    add x0, sp, #A_PATH
    mov x1, #0
    bl Lplayer_path
    add x0, sp, #A_PATH
    bl _rt_mkdirs
    add x0, sp, #A_TEXT
    mov x1, x19
    bl Luuid_text
    add x0, sp, #A_PATH
    add x1, sp, #A_TEXT
    CSTR x2, ".dat"
    bl Lplayer_path
    add x0, sp, #A_NW
    add x1, sp, #A_PATH
    bl Lstore
    mov w22, w0
9:  mov w0, w22
    LEAVE

; copy6(dst, big-endian src, w2 count) of 64-bit values, copy5 of 32-bit ones
Lcopy6:
    ldr x9, [x1], #8
    rev x9, x9
    str x9, [x0], #8
    subs w2, w2, #1
    b.ne Lcopy6
    ret
Lcopy5:
    ldr w9, [x1], #4
    rev w9, w9
    str w9, [x0], #4
    subs w2, w2, #1
    b.ne Lcopy5
    ret
