; Entities on disk: vanilla's entities/r.X.Z.mca, one record per chunk with every entity in it.
; Follows Horizon's horizon-client/src/entity_nbt.rs (Base::tag, mob_to_nbt, mob_from_nbt_at, item_entity_*,
; arrow_*, throwable_*, orb_*, tnt_*), entity_nbt/{trident,mob_death}.rs and save.rs (entity_record,
; load_entities_from, write_entities).
;
; Nothing in a record is lost: what no module understands stays as NBT. An entity type this game does not
; have, or has no code for, waits in its chunk (`kept`) and is written back byte for byte. Of a type that is
; known, the loaded compound stays beside the entity, and its tags that nobody wrote are copied behind the
; written ones.
;
; Writing. _entsave_save, _entsave_save_all, _entsave_unload and _entsave_put_side queue what is to be written;
; _entsave_seal makes everything queued so far one batch; _entsave_write puts the sealed batches on disk. A batch
; is there as a whole or not at all, whenever the program is killed: it goes into one file first
; (asm_chunks/journal, under a temporary name until it is complete), then to its places, then that file goes.
; _entsave_open finishes what a journal still holds. Until a batch is on disk its records are read from memory.
; Main thread, except _entsave_write, which may run on any thread.
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"

.set DATA_VERSION, 5141
.set SECTOR, 4096
.set HEADER, 8192
.set MAX_NBT, 32 << 20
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
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11

; State of projectiles, from projectile.s
.set PJ_FLAGS, EN_EXTRA+0
.set PJ_SHAKE, EN_EXTRA+4
.set PJ_LIFE, EN_EXTRA+12
.set PJ_BASE, EN_EXTRA+16
.set PJ_PIERCE, EN_EXTRA+32
.set PJ_PUNCH, EN_EXTRA+36
.set PJ_LAST, EN_EXTRA+44
.set PJF_GROUND, 1
.set PJF_LEFT, 2
.set PJF_CRIT, 4
.set PJF_DEALT, 8
.set PJF_TICKED, 16
.set PJF_TIPPED, 32
.set PJF_SPECTRAL, 64
.set PJ_ACCEL, EN_EXTRA+24
.set PB_TARGET, EN_DATA0+0
.set PB_DIR, EN_DATA0+4
.set PB_STEPS, EN_DATA0+8
.set PB_DELTA, EN_DATA0+16
.set PR_LIFE, EN_DATA0+0
.set PR_LIFETIME, EN_DATA0+4
.set PR_STARS, EN_DATA0+8
.set PC_RADIUS, EN_DATA0+0
.set PC_WAIT, EN_DATA0+4
.set PC_DURATION, EN_DATA0+8
.set PC_PERTICK, EN_DATA0+12
.set PC_ONUSE, EN_DATA0+16
.set PC_REAPPLY, EN_DATA0+20
.set PC_SCALE, EN_DATA0+24
.set CLOUD_EVER, 1 << 30            ; ticks of a cloud with Duration -1, which projectile.s does not know
; Experience orb: EN_DATA0 i32 value, +4 i32 how many. Primed TNT: EN_DATA0 i32 fuse (explode.s).
.set ORB_VALUE, EN_DATA0
.set ORB_COUNT, EN_DATA0+4
.set ORB_AGE, EN_DATA0+8
; itement.s's items and falling blocks
.set ITEM_AGE, EN_DATA0     ; i32
.set ITEM_BITS, EN_DATA0+4  ; 1 a thrower is set, 2 an only taker is set
.set ITEM_BOB, EN_DATA0+16  ; f32
.set ITEM_THROWER, EN_EXTRA ; as EN_UUID
.set ITEM_TARGET, EN_EXTRA+16
.set FALL_STATE, EN_DATA0   ; u32; EN_AGE = Time
.set FALL_BITS, EN_DATA0+4  ; 1 drops its item, 2 hurts, 4 breaks where it lands
.set FALL_PER, EN_DATA0+8   ; f32
.set FALL_MAX, EN_DATA0+12  ; i32
.set TNT_FUSE, EN_DATA0

; ES: how a type is saved, one per entity type
.set ES_READ, 0             ; fn(EN*, const NV *compound), after the common tags. 0 = only those
.set ES_WRITE, 8            ; fn(EN*, NW*) into the open compound, or 0
.set ES_FLAGS, 16
.set ES_SHIFT, 5
.set ESF_HOSTILE, 1         ; EN_DATA0+8 has hostile.s's HDF_* bits: 4 left handed, 16 picks up loot
.set ESF_PASSIVE, 2         ; EN_DATA0+8 has passive.s's bits: 32 left handed
.set ESF_CHECKED, 4         ; read returns 1, or 0 = keep it as NBT
.set ESF_RAW, 8             ; always kept as NBT, never made live and never saved from a live one
.set ESF_KNOWN, 16          ; registered
.set ESF_ANIMAL, 32         ; animal_land*.s and animal_water*.s: EN_DATA0+36 has entmodel.s's bits: 1 left handed, 18 picks up
                            ; loot; PASSIVE_BONUS as for ESF_PASSIVE
.set ESF_BRAIN, 64          ; write puts a Brain of its own
.set ESF_BREATH, 256        ; not saved while it is a cloud of dragon's breath: potion_cloud_to_nbt gives nothing for one
.set ESF_OWN, 128           ; together with ESF_HOSTILE: only the bits are hostile.s's. EN_EXTRA up to +28 has something else, not
                            ; its follow range, knockback resistance, reinforcements and attack (evoker, illusioner, vex: illager.s)

; CS: a chunk whose entities were read
.set CS_NEXT, 0
.set CS_LVL, 8
.set CS_X, 16               ; i32
.set CS_Z, 20
.set CS_FLAGS, 24           ; u32
.set CS_COUNT, 28           ; u32 compounds in CS_KEPT
.set CS_KEPT, 32            ; their bytes, each up to and with its end tag
.set CS_LEN, 40
.set CS_HASH, 48            ; of the record last written or 0
.set CS_STAMP, 56           ; u32 pass of _entsave_save_all that saw it
.set CS_SIZE, 64
.set CSF_LOADED, 1
.set CSF_DISK, 2            ; there is a record on disk
.set CSF_REFUSED, 4         ; it could not be read: nothing is written over it

; RW: the compound an entity was loaded from
.set RW_NEXT, 0
.set RW_ENT, 8
.set RW_UUID, 16
.set RW_LEN, 32
.set RW_NAME, 40            ; u64 what entname.s made of its CustomName, 0 nothing yet. _entsave_name_free gets it back
.set RW_DATA, 48
.set EF2_NAMED, 1<<16       ; EN_FLAGS: its compound has a CustomName; CustomNameVisible is not 0
.set EF2_NAMESHOWN, 1<<17

; JB: a record to write, or a side file
.set JB_NEXT, 0
.set JB_LVL, 8
.set JB_X, 16               ; of the chunk; of the region for a side file
.set JB_Z, 20
.set JB_DATA, 24            ; malloc'd NBT, 0 = erase; the file's bytes
.set JB_LEN, 32
.set JB_SLOT, 40            ; i32 place in the region's header, SIDE = a side file
.set JB_SKIP, 44            ; u32 the batch has something newer for this place, or it is too long
.set JB_SEQ, 48             ; u64 its batch
.set JB_ZIP, 56             ; malloc'd sectors as they go to disk, once compressed
.set JB_ZLEN, 64            ; bytes used there; the rest of the last sector is 0
.set JB_LDIM, 72            ; u32 its dimension: JB_LVL is the same for all
.set JB_PATH, 80
.set SIDE, 0x10000          ; from here on whole files, not records
.set FILE, 0x18000          ; any file of the world: X and Z are a hash of its name, JB_DATA the name in PF_NAME bytes, then
.set PF_NAME, 256           ; what is to be in it. Nothing: the file goes

; The journal: a header, then an entry and its bytes (padded to 8) for each part of the batch
.set JH_MAGIC, 0
.set JH_COUNT, 8            ; u64
.set JH_BYTES, 16           ; u64 after the header
.set JH_HASH, 24            ; _rt_hash64 of those
.set JH_SIZE, 32
.set JE_X, 0
.set JE_Z, 4
.set JOURNAL, 0x31304a4d5341434d    ; "MCASMJ01", the shared one ...02
.set JE_SLOT, 8             ; as JB_SLOT
.set JE_DIM, 12            ; u32 its dimension. Only the shared journal's counts: the others are in a dimension's own folder
.set JE_LEN, 16             ; u64, 0 = erase
.set JE_SIZE, 24

.set BUCKETS, 1024

.globl _entsave_player_uuid, _entsave_player_id, _entsave_follow_fn, _entsave_lost, _entsave_step_fn
.zerofill __DATA,__common,_entsave_player_uuid,16,3 ; like EN_UUID: whose arrows are whose
; Whose is it, when more than one plays (serve.s). Both are asked before the local player's UUID, on the main thread; 0 = none.
;   +0 fn(EN*, u64 out[2]) -> w0 1: out is the UUID to save as its owner, as EN_UUID; 0: as without it. Asked when EN_OWNER > 0
;   +8 fn(EN*, x1, x2 UUID as EN_UUID) -> w0 what goes into EN_OWNER; 0: as without it. The rest of EN* is being read
.zerofill __DATA,__common,_entsave_owner_fn,16,3
.globl _entsave_owner_fn
.zerofill __DATA,__common,_entsave_lost,8,3         ; records dropped because they need over 1 MB
.zerofill __DATA,__bss,rider_at,8,3         ; f64* where the entity that is read next comes to if it has no Pos, or 0
; Who rides whom (vehicle.s), 0 = nobody: fn(EN*) -> w0 1 when it is saved with something else than its chunk;
; fn(EN*, EN **out, w2 cap) -> w0 how many mobs ride it; fn(EN* vehicle, EN* rider) after a load
.zerofill __DATA,__common,_entsave_inside_fn,24,3
.zerofill __DATA,__common,_entsave_name_free,8,3    ; fn(u64) or 0: what was in RW_NAME is no longer needed
.globl _entsave_name_free
.globl _entsave_inside_fn
.zerofill __DATA,__bss,open_lvls,4*8,3      ; LVL* whose world is open, by dimension
.zerofill __DATA,__bss,moved_from,16,3      ; UUID the player had without an account, as it is in a file
.zerofill __DATA,__bss,moved_to,16,3        ; the one it has now; the same when there is nothing to change
.zerofill __DATA,__bss,states,BUCKETS*8,3
.zerofill __DATA,__bss,raws,BUCKETS*8,3
.zerofill __DATA,__bss,col,48,3             ; collected entities: pointer, u64 count, u64 room, i32 mode, cx, cz
.zerofill __DATA,__bss,owners,24,3          ; owners to find after a load: pointer, count, room; {EN*, uuid}
.zerofill __DATA,__bss,no_finish,4,2        ; 1: "horizon:finalize" is only taken away
.zerofill __DATA,__bss,got_ent,8,3          ; EN* the last Lget_entity made
.zerofill __DATA,__bss,types,8,3            ; ES[]
.zerofill __DATA,__bss,ets,8,3              ; ET[]
.zerofill __DATA,__bss,ntypes,4,2
.zerofill __DATA,__bss,nraw,8,3             ; u32 compounds beside entities, u32 how many the last sweep left
.zerofill __DATA,__bss,stamp,4,2
.zerofill __DATA,__bss,told,4,2
.data
.p2align 3
_entsave_player_id: .long 0x7fffffff        ; EN_OWNER of the local player, the same as _xpl_player_id
.p2align 3
queue: .quad 0, 0                           ; first and last JB, under q_lock
batch: .quad 1                              ; JB_SEQ of what is queued now, under q_lock
_entsave_step_fn: .quad 0                   ; (w0 step) between any two steps of writing, for tests
q_lock: .quad 0x32AAABA7
    .space 56
io_lock: .quad 0x32AAABA7                   ; one region file, for a single read or write
    .space 56
write_lock: .quad 0x32AAABA7                ; held while batches are written; taken before the other two
    .space 56
    .p2align 3
_entsave_follow_fn: .quad 0                 ; (EN*) after a load changed its follow range: aicore.s's _nav_visits
anviltag: .long -1                          ; tag index of minecraft:anvil among the blocks

.set C_ALL, 0
.set C_SAVED, 1             ; those a save writes
.set C_CHUNK, 2             ; everything simulated here that stands in chunk cx, cz

; one tag from a w register on the writer in x19
.macro PUT kind, key, v
    sxtw x2, \v
    mov x0, x19
    CSTR x1, "\key"
    bl _nbtw_\kind
.endm
.macro PUTD key, v
    fmov d0, \v
    mov x0, x19
    CSTR x1, "\key"
    bl _nbtw_double
.endm
; w0 = the number at \key of the compound in x20, or \default
.macro GETI key, default=0
    CSTR x0, "\key"
    mov w1, #\default
    bl Lgeti
.endm
.macro GETB key
    CSTR x0, "\key"
    bl Lgetb
.endm

; ---------------------------------------------------------------- setup

; _entsave_init() -> 0, or -1 without a pack. After _pack_open. Registers what this file reads and
; writes itself: items, experience orbs, arrows, tridents, thrown items and primed TNT.
FN _entsave_init
    ENTER 16
    mov w0, #SEC_ENTTYPES
    mov x1, sp
    bl _pack_sec
    cbz x0, 8f
    ADR x9, ets
    str x0, [x9]
    ldr x19, [sp]
    lsr x19, x19, #6                ; ET_SIZE
    ADR x9, ntypes
    str w19, [x9]
    lsl x0, x19, #ES_SHIFT
    bl _rt_alloc
    ADR x9, types
    ldr x20, [x9]
    str x0, [x9]
    mov x0, x20
    bl _free
    mov w0, #0                      ; the block tags
    CSTR x1, "minecraft:anvil"
    bl _tag_find
    ADR x9, anviltag
    str w0, [x9]
    ADR x19, Lown
1:  ldr x0, [x19]
    cbz x0, 2f
    ldp x1, x2, [x19, #8]
    ldr w3, [x19, #24]
    bl _entsave_register_named
    add x19, x19, #32
    b 1b
2:  mov w0, #0
    b 9f
8:  mov w0, #-1
9:  LEAVE

.section __DATA,__const
.p2align 3
.macro OWN names, read, write, flags
    .section __TEXT,__cstring,cstring_literals
Lown\@: .asciz "\names"
    .section __DATA,__const
    .quad Lown\@, \read, \write, \flags
.endm
Lown:
    OWN "item", Litem_read, Litem_write, ESF_CHECKED
    OWN "experience_orb", Lorb_read, Lorb_write, 0
    OWN "falling_block", Lfall_read, Lfall_write, 0
    OWN "tnt", Ltnt_read, Ltnt_write, 0
    OWN "arrow spectral_arrow trident", Larrow_read, Larrow_write, ESF_CHECKED
    OWN "snowball ice_ball egg ender_pearl splash_potion lingering_potion experience_bottle", Lthrown_read, Lthrown_write, ESF_CHECKED
    OWN "fireball small_fireball dragon_fireball wither_skull wind_charge breeze_wind_charge", Lfire_read, Lfire_write, 0
    OWN "llama_spit", Lspit_read, Lspit_write, 0
    OWN "shulker_bullet", Lbullet_read, Lbullet_write, 0
    OWN "firework_rocket", Lrocket_read, Lrocket_write, ESF_CHECKED
    OWN "eye_of_ender", Leye_read, Leye_write, ESF_CHECKED
    OWN "area_effect_cloud", Lcloud_read, Lcloud_write, ESF_BREATH
    OWN "ender_dragon player mannequin", 0, 0, ESF_RAW
    .quad 0
.text

; _entsave_register(w0 type, x1 read or 0, x2 write or 0, w3 ESF_*): replaces what was there
FN _entsave_register
    ADR x9, ntypes
    ldr w9, [x9]
    cmp w0, w9
    b.hs 1f
    ADR x9, types
    ldr x9, [x9]
    ubfiz x10, x0, #ES_SHIFT, #32
    add x9, x9, x10
    orr w3, w3, #ESF_KNOWN
    stp x1, x2, [x9]
    str w3, [x9, #ES_FLAGS]
1:  ret

; _entsave_register_named(cstr "zombie husk drowned", read, write, w3 ESF_*) -> how many of the names
; are entity types. The names stand apart by one space, without "minecraft:".
FN _entsave_register_named
    ENTER 96
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, #0
1:  add x0, sp, #16
    adr x1, Lminecraft
    mov x2, #10
    bl _memcpy
    add x9, sp, #26
    add x10, sp, #94
2:  ldrb w11, [x19]
    cbz w11, 3f
    add x19, x19, #1
    cmp w11, #' '
    b.eq 3f
    cmp x9, x10
    b.hs 2b
    strb w11, [x9], #1
    b 2b
3:  strb wzr, [x9]
    add x0, sp, #16
    bl _ent_find
    tbnz w0, #31, 4f
    mov x1, x20
    mov x2, x21
    mov w3, w22
    bl _entsave_register
    add w23, w23, #1
4:  ldrb w11, [x19]
    cbnz w11, 1b
    mov w0, w23
    LEAVE
Lminecraft: .ascii "minecraft:"
    .p2align 2

; \r = the address of LVL* that is open in the dimension meant here, on any thread. Keeps x1-x7, x10-x15 and x19 on.
.macro OPEN_LVL r
    bl _dim_here
    ADR \r, open_lvls
    add \r, \r, w0, uxtw #3
.endm

; _entsave_open(LVL*) -> 0, or -1 when the world's folder cannot be used, a save that was cut short cannot be finished
; now, or another level is open in the dimension meant here (_dim_here). After _save_init, until _entsave_reset.
FN _entsave_open
    ENTER PATH_CAP
    mov x19, x0
    OPEN_LVL x9
    ldr x10, [x9]
    cbz x10, 1f
    cmp x10, x19
    b.ne 8f
1:  mov x0, x19
    bl _entsave_recover_all         ; if it is the first one
    cbnz w0, 8f
    OPEN_LVL x9
    str x19, [x9]
    mov x0, sp
    bl Lfolders
    cbnz w0, 7f
    mov x0, sp                      ; asm_chunks
    bl Ltidy
    mov x0, x19
    mov w1, #0
    bl Lreplay
    b 9f
7:  OPEN_LVL x9
    str xzr, [x9]
8:  mov w0, #-1
9:  LEAVE

; Lfolders(buf of PATH_CAP) -> 0 or -1: the folders of the dimension meant here are there. The buffer has the last one, asm_chunks
Lfolders:
    ENTER
    mov x19, x0
.irp kind, SP_ENTITIES, SP_ASM
    mov x0, x19
    mov x1, #PATH_CAP
    mov w2, #\kind
    mov x3, #0
    bl _save_path
    tbnz x0, #63, 8f
    mov x0, x19
    bl _rt_mkdirs
.endr
    mov w0, #0
    b 9f
8:  mov w0, #-1
9:  LEAVE

; Lothers() -> w0 1: a level is open in another dimension than the one meant here
Lothers:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _dim_here
    ADR x9, open_lvls
    mov w10, #0
    mov x11, #0
1:  ldr x12, [x9, w10, uxtw #3]
    cmp w10, w0
    csel x12, x12, xzr, ne
    orr x11, x11, x12
    add w10, w10, #1
    cmp w10, #4
    b.ne 1b
    cmp x11, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret

; _entsave_recover_all(LVL*) -> 0, or -1 when a save of several dimensions at once that was cut short cannot be finished now. For a world
; that is being opened, before anything of it is read; with a level open it does nothing: then the journal may be the one being written
FN _entsave_recover_all
    ENTER
    mov x19, x0
    ADR x20, open_lvls
    ldp x9, x10, [x20]
    ldp x11, x12, [x20, #16]
    orr x9, x9, x10
    orr x11, x11, x12
    orr x9, x9, x11
    mov w0, #0
    cbnz x9, 9f
    stp x19, x19, [x20]             ; _entsave_file asks for it
    str x19, [x20, #16]
    mov x0, x19
    mov w1, #1
    bl Lreplay
    stp xzr, xzr, [x20]
    str xzr, [x20, #16]
9:  LEAVE

; Lshared(buf of PATH_CAP) -> 0 or -1: the journal of a batch with more than one dimension. It is the world's, as each of them may be closed
Lshared:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    CSTR x3, "data/horizon_asm_journal.bin"
    bl _save_path
    asr x0, x0, #63
    ldp x29, x30, [sp], #16
    ret

; _entsave_recover(LVL*) -> 0, or -1 when a save that was cut short cannot be finished now. For a world that is being
; opened: once for each dimension after _save_dim, while no level is open. Makes no folder.
FN _entsave_recover
    ENTER PATH_CAP
    mov x19, x0
    OPEN_LVL x20
    ldr x9, [x20]
    mov w0, #-1
    cbnz x9, 9f
    str x19, [x20]                  ; _entsave_file asks for it
    mov x0, x19
    mov w1, #0
    bl Lreplay
    str xzr, [x20]
9:  LEAVE

; Ltidy(cstr our asm_chunks folder): removes the *.tmp in it. _rt_write_file leaves one when the game is killed while it
; writes; it was never part of the world.
.set DE_NAMLEN, 18                  ; struct dirent of Darwin arm64: u16 d_namlen, u8 d_type, d_name
.set DE_NAME, 21
Ltidy:
    ENTER PATH_CAP
    bl _opendir
    cbz x0, 9f
    mov x19, x0
1:  mov x0, x19
    bl _readdir
    cbz x0, 8f
    ldrh w9, [x0, #DE_NAMLEN]
    add x3, x0, #DE_NAME
    subs w9, w9, #4
    b.ls 1b
    ldr w9, [x3, w9, uxtw]
    MOV32 w10, 0x706d742e           ; ".tmp"
    cmp w9, w10
    b.ne 1b
    mov x0, sp
    mov x1, #PATH_CAP
    mov w2, #SP_ASM
    bl _save_path
    tbnz x0, #63, 1b
    mov x0, sp
    bl _unlink
    cbnz w0, 1b
    mov x0, x19                     ; a folder that changed is read from its start
    bl _rewinddir
    b 1b
8:  mov x0, x19
    bl _closedir
9:  LEAVE

; _entsave_reset() -> what _entsave_flush gives. Leaves the world: writes what waits and forgets every
; chunk, compound and folder. The entities themselves are the caller's. While another dimension is open, only what is sealed is written: the
; rest of the batch that is being made is that one's as well (_ew_save has sealed what this one had).
FN _entsave_reset
    ENTER
    bl Lothers
    mov w25, w0
    cbnz w0, 10f
    bl _entsave_seal
10: bl _entsave_write
    mov w19, w0
    ADR x0, write_lock              ; what could not be written is lost now, but not what waits for another level
    bl _pthread_mutex_lock
    ADR x0, q_lock
    bl _pthread_mutex_lock
    bl _dim_here
    mov w23, w0
    ADR x20, queue
    mov x24, #0                     ; the last one that stays
1:  ldr x21, [x20]
    cbz x21, 2f
    cbz w25, 11f                    ; the last one: nobody is left to write anything
    ldr w9, [x21, #JB_LDIM]
    cmp w9, w23
    b.ne 13f
    ldr x9, [x21, #JB_SEQ]          ; of a batch with others it stays, or they would be on disk without it. It is tried again with the next
    ADR x10, queue
12: ldr x10, [x10]
    cbz x10, 11f
    ldr x11, [x10, #JB_SEQ]
    ldr w12, [x10, #JB_LDIM]
    cmp x11, x9
    ccmp w12, w23, #4, eq
    b.eq 12b
    cmp x11, x9
    b.ne 12b
13: mov x24, x21
    mov x20, x21                    ; JB_NEXT is its first field
    b 1b
11: ldr x9, [x21, #JB_NEXT]
    str x9, [x20]
    mov x0, x21
    bl Lfree_job
    b 1b
2:  ADR x20, queue
    str x24, [x20, #8]
    ADR x0, q_lock
    bl _pthread_mutex_unlock
    ADR x0, write_lock
    bl _pthread_mutex_unlock
    ADR x20, states
    mov w22, #BUCKETS
3:  ldr x21, [x20]
    cbz x21, 4f
    mov x0, x21
    bl Lstate_drop
    b 3b
4:  add x20, x20, #8
    subs w22, w22, #1
    b.ne 3b
    ADR x20, raws
    mov w22, #BUCKETS
5:  ldr x0, [x20]
    cbz x0, 6f
    ldr x9, [x0, #RW_NEXT]
    str x9, [x20]
    mov x21, x0
    bl Lname_free                   ; the names agent's text goes with it
    mov x0, x21
    bl _free
    b 5b
6:  add x20, x20, #8
    subs w22, w22, #1
    b.ne 5b
    ADR x9, nraw
    str xzr, [x9]
    OPEN_LVL x9
    str xzr, [x9]
    mov w0, w19
    LEAVE

; ---------------------------------------------------------------- tables

; Lbucket(x0 LVL*, w1 cx, w2 cz) -> x9 the bucket. Leaf.
Lbucket:
    MOV32 w10, 73856093
    mul w10, w1, w10
    MOV32 w11, 19349663
    madd w10, w2, w11, w10
    lsr x11, x0, #6
    eor w10, w10, w11
    eor w10, w10, w10, lsr #15
    and w10, w10, #BUCKETS-1
    ADR x9, states
    add x9, x9, w10, uxtw #3
    ret
; Lstate(x0 LVL*, w1 cx, w2 cz) -> x0 CS* or 0. Leaf.
Lstate:
    mov x12, x30
    bl Lbucket
    mov x30, x12
    ldr x9, [x9]
1:  cbz x9, 2f
    ldr x10, [x9, #CS_LVL]
    ldp w11, w13, [x9, #CS_X]
    cmp x10, x0
    ccmp w11, w1, #0, eq
    ccmp w13, w2, #0, eq
    b.eq 2f
    ldr x9, [x9]
    b 1b
2:  mov x0, x9
    ret
; Lstate_new(x0 LVL*, w1 cx, w2 cz) -> x0 CS*, empty
Lstate_new:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x0, #CS_SIZE
    bl _rt_alloc
    mov x22, x0
    str x19, [x22, #CS_LVL]
    stp w20, w21, [x22, #CS_X]
    mov x0, x19
    mov w1, w20
    mov w2, w21
    bl Lbucket
    ldr x10, [x9]
    str x10, [x22]
    str x22, [x9]
    mov x0, x22
    LEAVE
; Lstate_drop(x0 CS*)
Lstate_drop:
    ENTER
    mov x19, x0
    ldp w1, w2, [x19, #CS_X]
    ldr x0, [x19, #CS_LVL]
    bl Lbucket
1:  ldr x10, [x9]
    cmp x10, x19
    b.eq 2f
    mov x9, x10
    b 1b
2:  ldr x10, [x19]
    str x10, [x9]
    ldr x0, [x19, #CS_KEPT]
    bl _free
    mov x0, x19
    bl _free
    LEAVE
; Lkeep(x0 CS*, x1 const NV *compound in a list): its bytes wait in the chunk
Lkeep:
    ENTER
    mov x19, x0
    ldp x20, x21, [x1, #NV_PTR]
    sub x21, x21, x20
    ldp x0, x22, [x19, #CS_KEPT]
    add x1, x22, x21
    bl _realloc
    cbz x0, Lnomem
    str x0, [x19, #CS_KEPT]
    add x0, x0, x22
    mov x1, x20
    mov x2, x21
    bl _memcpy
    add x22, x22, x21
    str x22, [x19, #CS_LEN]
    ldr w9, [x19, #CS_COUNT]
    add w9, w9, #1
    str w9, [x19, #CS_COUNT]
    LEAVE
Lnomem:
    CSTR x0, "entsave: out of memory"
    b _rt_panic

; Lraw_at(x0 uuid low word) -> x9 bucket. Leaf.
.macro RAWAT d, u
    eor \d, \u, \u, lsr #32
    and \d, \d, #BUCKETS-1
    ADR x9, raws
    add x9, x9, \d, lsl #3
.endm
; Lraw_find(x0 EN*) -> x0 RW* or 0. By UUID, so it also finds the compound of an entity that was made
; again (in another level). Leaf.
Lraw_find:
    ldp x10, x11, [x0, #EN_UUID]
    RAWAT x12, x10
    ldr x9, [x9]
1:  cbz x9, 2f
    ldp x12, x13, [x9, #RW_UUID]
    cmp x12, x10
    ccmp x13, x11, #0, eq
    b.eq 3f
    ldr x9, [x9]
    b 1b
3:  str x0, [x9, #RW_ENT]
2:  mov x0, x9
    ret
; _entsave_nbt(EN*, cstr key, NV *out) -> type or 0: a tag it was loaded or summoned with, "CustomName" for example
FN _entsave_nbt
    ENTER 48
    mov x19, x1
    mov x20, x2
    bl Lraw_find
    cbz x0, 9f
    add x9, x0, #RW_DATA
    ldr w10, [x0, #RW_LEN]
    add x10, x9, x10
    stp x9, x10, [sp, #NV_PTR]
    mov w9, #10
    str w9, [sp, #NV_TYPE]
    mov x0, x20
    mov x1, sp
    mov x2, x19
    bl _nbtr_get
9:  LEAVE
; Lraw_cut(x0 EN*, x1 from, x2 to): these bytes go out of the compound it was loaded from
Lraw_cut:
    ENTER
    mov x20, x1
    mov x21, x2
    bl Lraw_find
    cbz x0, 9f
    mov x19, x0
    ldr w22, [x19, #RW_LEN]
    add x9, x19, #RW_DATA
    add x9, x9, x22
    sub x2, x9, x21
    mov x0, x20
    mov x1, x21
    bl _memmove
    sub x9, x21, x20
    sub x22, x22, x9
    str x22, [x19, #RW_LEN]
9:  LEAVE
; _entsave_untag(EN*, cstr key): the tag it was loaded with is out of date and must not be saved again
FN _entsave_untag
    ENTER NV_SIZE
    mov x19, x0
    mov x2, sp
    bl _entsave_nbt
    cbz w0, 9f
    mov x0, x19
    ldr x1, [sp, #NV_KEY]
    sub x1, x1, #3
    ldr x2, [sp, #NV_END]
    bl Lraw_cut
9:  LEAVE
; _entsave_put(NW*, cstr key, EN*): the entity's whole compound under that key
FN _entsave_put
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    bl _nbtw_begin
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    b Lput_entity
; _entsave_put_uuid(NW*, cstr key, const u64[2])
FN _entsave_put_uuid
    ENTER
    mov x19, x0
    mov x0, x1
    ldp x1, x2, [x2]
    bl Lputid
    LEAVE
; _entsave_get_uuid(const NV *compound, cstr key, u64 out[2]) -> w0 1 or 0
FN _entsave_get_uuid
    ENTER
    mov x20, x0
    mov x19, x2
    mov x0, x1
    bl Lgetid
    cbz w0, 9f
    stp x1, x2, [x19]
9:  LEAVE
; Lname_free(x0 RW*): the converted name is out of date
Lname_free:
    ldr x9, [x0, #RW_NAME]
    cbz x9, 1f
    str xzr, [x0, #RW_NAME]
    mov x0, x9
    ADR x9, _entsave_name_free
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret
; Lname_bits(x0 EN*): EF2_NAMED and EF2_NAMESHOWN from its compound
Lname_bits:
    ENTER NV_SIZE
    mov x19, x0
    CSTR x1, "CustomName"
    mov x2, sp
    bl _entsave_nbt
    cmp w0, #0
    cset w20, ne
    mov x0, x19
    CSTR x1, "CustomNameVisible"
    mov x2, sp
    bl _entsave_nbt
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
    tst w0, #0xff
    cset w0, ne
1:  ldr w9, [x19, #EN_FLAGS]
    bfi w9, w20, #16, #1
    bfi w9, w0, #17, #1
    str w9, [x19, #EN_FLAGS]
    LEAVE
; _entsave_name_slot(EN*) -> u64* or 0: a place beside its compound for the converted name; 0 without a compound. It
; moves with every _entsave_tag and Lraw_put: do not keep the address
FN _entsave_name_slot
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lraw_find
    cbz x0, 1f
    add x0, x0, #RW_NAME
1:  ldp x29, x30, [sp], #16
    ret
; _entsave_tag(EN*, cstr key, const NV *value or 0): puts the value into the compound the entity is saved from, in place
; of what had that key, or takes the tag away. A mob that never was loaded gets a compound. The value may point into
; any buffer, this entity's compound included. Main thread
FN _entsave_tag
    ENTER NW_SIZE+16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, sp
    bl _nbtw_init
    cbz x21, 2f
    ; type, key, then the payload with the count that stands before NV_PTR
    mov x0, x20
    bl _strlen
    mov x22, x0
    ldr w9, [x21, #NV_TYPE]
    strb w9, [sp, #NW_SIZE]
    lsr w10, w22, #8
    strb w10, [sp, #NW_SIZE+1]
    strb w22, [sp, #NW_SIZE+2]
    mov w23, #0
    cmp w9, #TAG_STRING
    mov w10, #2
    csel w23, w10, w23, eq
    cmp w9, #TAG_LIST
    mov w10, #5
    csel w23, w10, w23, eq
    mov w10, #4
    cmp w9, #7                          ; the three kinds of arrays
    ccmp w9, #11, #4, ne
    ccmp w9, #12, #4, ne
    csel w23, w10, w23, eq
    mov x0, sp
    add x1, sp, #NW_SIZE
    mov x2, #3
    bl _nbtw_raw
    mov x0, sp
    mov x1, x20
    mov x2, x22
    bl _nbtw_raw
    ldp x1, x2, [x21, #NV_PTR]
    sub x1, x1, x23
    sub x2, x2, x1
    mov x0, sp
    bl _nbtw_raw
2:  mov x0, x19
    mov x1, x20
    bl Lhas_tag
    cbz w0, 3f
    mov x0, x19
    mov x1, x20
    bl _entsave_untag
    b 2b
3:  mov x0, x19
    bl Lraw_find
    mov x24, x0
    cbz x0, 4f
    bl Lname_free
    ; the new tag first: what was there may end with an end tag
    cbz x21, 8f
    mov x0, sp
    add x1, x24, #RW_DATA
    ldr x2, [x24, #RW_LEN]
    bl _nbtw_raw
    b 5f
4:  cbz x21, 8f
    strb wzr, [sp, #NW_SIZE]
    mov x0, sp
    add x1, sp, #NW_SIZE
    mov x2, #1
    bl _nbtw_raw
5:  sub sp, sp, #NV_SIZE
    ldp x9, x10, [sp, #NV_SIZE+NW_BUF]
    add x10, x9, x10
    stp x9, x10, [sp, #NV_PTR]
    mov x0, x19
    mov x1, sp
    bl Lraw_put
    add sp, sp, #NV_SIZE
    b 9f
8:  mov x0, x19
    bl Lname_bits
9:  mov x0, sp
    bl _nbtw_free
    LEAVE
; Lhas_tag(x0 EN*, x1 key) -> w0
Lhas_tag:
    ENTER NV_SIZE
    mov x2, sp
    bl _entsave_nbt
    LEAVE
; Lraw_put(x0 EN*, x1 const NV*): remembers what it was loaded from
Lraw_put:
    ENTER
    mov x19, x0
    ldp x20, x21, [x1, #NV_PTR]
    sub x21, x21, x20
    bl Lraw_drop
    add x0, x21, #RW_DATA
    bl _rt_alloc
    mov x22, x0
    str x19, [x22, #RW_ENT]
    ldp x9, x10, [x19, #EN_UUID]
    stp x9, x10, [x22, #RW_UUID]
    str x21, [x22, #RW_LEN]
    str xzr, [x22, #RW_NAME]
    add x0, x22, #RW_DATA
    mov x1, x20
    mov x2, x21
    bl _memcpy
    ldr x10, [x19, #EN_UUID]
    RAWAT x12, x10
    ldr x11, [x9]
    str x11, [x22]
    str x22, [x9]
    ADR x9, nraw
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov x0, x19
    bl Lname_bits
    LEAVE
; Lraw_drop(x0 EN*): an entity of this UUID is gone
Lraw_drop:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lraw_find
    cbz x0, 9f
    ldr x10, [x0, #RW_UUID]
    RAWAT x12, x10
1:  ldr x11, [x9]
    cmp x11, x0
    b.eq 2f
    mov x9, x11
    b 1b
2:  ldr x11, [x0]
    str x11, [x9]
    ADR x9, nraw
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
    str x0, [sp, #-16]!
    bl Lname_free
    ldr x0, [sp], #16
    bl _free
9:  ldp x29, x30, [sp], #16
    ret
; Lsweep: once the compounds have doubled, drops those of dead entities. Records of entity.s are never
; freed, so an old pointer may be looked at: another UUID or EF2_REMOVED means it is gone.
Lsweep:
    ENTER
    ADR x22, nraw
    ldp w9, w10, [x22]
    lsl w10, w10, #1
    add w10, w10, #256
    cmp w9, w10
    b.lo 9f
    ADR x19, raws
    mov w20, #BUCKETS
1:  mov x21, x19
2:  ldr x0, [x21]
    cbz x0, 4f
    ldp x9, x10, [x0, #RW_UUID]
    ldr x11, [x0, #RW_ENT]
    ldp x12, x13, [x11, #EN_UUID]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    b.ne 3f
    ldr w12, [x11, #EN_FLAGS]
    tst w12, #EF2_REMOVED
    b.ne 3f
    mov x21, x0
    b 2b
3:  ldr x9, [x0]
    str x9, [x21]
    mov x23, x0
    bl Lname_free
    mov x0, x23
    bl _free
    ldr w9, [x22]
    sub w9, w9, #1
    str w9, [x22]
    b 2b
4:  add x19, x19, #8
    subs w20, w20, #1
    b.ne 1b
    ldr w9, [x22]
    str w9, [x22, #4]
9:  LEAVE

; Letype(w0 type) -> x9 ET*, x10 ES*. Leaf: x11.
Letype:
    ADR x9, ets
    ldr x9, [x9]
    ubfiz x10, x0, #6, #32
    add x9, x9, x10
    ADR x10, types
    ldr x10, [x10]
    ubfiz x11, x0, #ES_SHIFT, #32
    add x10, x10, x11
    ret

; Lcollect(x0 LVL*, w1 mode, w2 cx, w3 cz) -> x0 EN**, x1 count. Valid until the next call.
Lcollect:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, col
    str xzr, [x9, #8]
    stp w1, w2, [x9, #24]
    str w3, [x9, #32]
    adr x1, Lcollect_one
    mov x2, #0
    bl _ent_each
    ADR x9, col
    ldp x0, x1, [x9]
    ldp x29, x30, [sp], #16
    ret
Lcollect_one:                       ; (EN*, ctx)
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    ADR x13, col
    ldr w12, [x13, #24]
    cbz w12, 5f
    ADR x14, _entsave_inside_fn
    ldr x14, [x14]
    cbz x14, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    blr x14
    mov w14, w0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    cbnz w14, 9f                    ; it goes where its vehicle goes
    ldr w9, [x0, #EN_FLAGS]
    ADR x13, col
    ldr w12, [x13, #24]
1:
    tst w9, #EF2_REMOTE
    b.ne 9f
    cmp w12, #C_CHUNK
    b.eq 3f
    mov x14, x0
    ldr w0, [x0, #EN_TYPE]
    mov x15, x30
    bl Letype
    mov x30, x15
    mov x0, x14
    ldrb w11, [x9, #ET_FLAGS]
    tbz w11, #2, 9f                 ; the type is never saved
    ldr w11, [x10, #ES_FLAGS]
    tst w11, #ESF_RAW
    b.ne 9f
    tbz w11, #8, 2f                 ; ESF_BREATH
    ldr w14, [x0, #PJ_FLAGS]
    tbnz w14, #10, 9f               ; PJF_BREATH
2:  tst w11, #ESF_KNOWN
    b.ne 5f
    ldr w11, [x9, #ET_HEALTH]       ; living ones need no code of their own
    cbz w11, 9f
    b 5f
3:  ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    ldp w11, w12, [x13, #28]
    asr w9, w9, #4
    asr w10, w10, #4
    cmp w11, w9
    ccmp w12, w10, #0, eq
    b.ne 9f
5:  ldp x9, x10, [x13]
    ldr x11, [x13, #16]
    cmp x10, x11
    b.lo 6f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    lsl x11, x11, #1
    mov x12, #256
    cmp x11, x12
    csel x11, x11, x12, hi
    str x11, [x13, #16]
    mov x0, x9
    lsl x1, x11, #3
    bl _realloc
    cbz x0, Lnomem
    mov x9, x0
    ADR x13, col
    str x9, [x13]
    ldr x10, [x13, #8]
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
6:  str x0, [x9, x10, lsl #3]
    add x10, x10, #1
    str x10, [x13, #8]
9:  ret

; ---------------------------------------------------------------- reading tags
; The compound is in x20.

; Lnum(x0 NV*) -> x0 as an integer, w1 = 1 if it is a number. Floats floor and saturate, as
; NumericTag.intValue does.
Lnum:
    ldr w9, [x0, #NV_TYPE]
    sub w10, w9, #1
    cmp w10, #6
    mov w1, #0
    b.hs 9f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cmp w9, #TAG_FLOAT
    b.hs 1f
    bl _nbtr_int
    b 2f
1:  bl _nbtr_num
    fcvtms w0, d0
    sxtw x0, w0
2:  mov w1, #1
    ldp x29, x30, [sp], #16
9:  ret
; Lgeti(x0 key, w1 default) -> x0
Lgeti:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w1, [sp, #16]
    mov x2, x0
    mov x1, x20
    add x0, sp, #32
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #32
    bl Lnum
    cbnz w1, 2f
1:  ldrsw x0, [sp, #16]
2:  ldp x29, x30, [sp], #80
    ret
; Lgetb(x0 key) -> w0 1 or 0: getBooleanOr(key, false): the byte value of any number
Lgetb:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    mov x2, x0
    mov x1, x20
    add x0, sp, #32
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #32
    bl Lnum
    cbz w1, 8f
    ldr w9, [sp, #32+NV_TYPE]
    cmp w9, #TAG_FLOAT
    b.hs 1f                         ; a float saturates into a byte: only 0 is 0
    and x0, x0, #0xff
1:  cmp x0, #0
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #80
    ret
; Lgetf(x0 key, d0 default) -> d0: any number
Lgetf:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str d0, [sp, #16]
    mov x2, x0
    mov x1, x20
    add x0, sp, #32
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #6
    b.hs 1f
    add x0, sp, #32
    bl _nbtr_num
    b 2f
1:  ldr d0, [sp, #16]
2:  ldp x29, x30, [sp], #80
    ret
; Lgetv(x0 key, x1 out f64[], w2 n) -> w0 1 if it is a list of at least n numbers, else out is zero
Lgetv:
    ENTER 80
    mov x21, x1
    mov w22, w2
    mov w23, #0
    mov x2, x0
    mov x1, x20
    mov x0, sp
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 8f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, w22
    b.lo 8f
    add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    sub w9, w0, #1
    cmp w9, #6
    b.hs 8f
    mov x0, sp
    bl _nbtr_num
    str d0, [x21, w23, uxtw #3]
    add w23, w23, #1
    cmp w23, w22
    b.lo 1b
    mov w0, #1
    b 9f
8:  mov x0, x21
    lsl x1, x22, #3
    bl _bzero
    mov w0, #0
9:  LEAVE
; Lgetid(x0 key) -> w0 1 and x1, x2 = a UUID as in EN_UUID, or w0 0
Lgetid:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    mov x2, x0
    mov x1, x20
    add x0, sp, #32
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 8f
    ldr w9, [sp, #32+NV_COUNT]
    cmp w9, #4
    b.ne 8f
    ldr x9, [sp, #32+NV_PTR]
    ldp x1, x2, [x9]                ; four big-endian ints are two big-endian longs
    rev x1, x1
    rev x2, x2
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #80
    ret
; Lputid(x0 key, x1, x2 uuid) on the writer in x19
Lputid:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ror x9, x1, #32                 ; native ints, the high half first
    ror x10, x2, #32
    stp x9, x10, [sp, #16]
    mov x1, x0
    mov x0, x19
    add x2, sp, #16
    mov w3, #4
    bl _nbtw_ints
    ldp x29, x30, [sp], #32
    ret
; Lhas(x0 key) -> w0 type: the compound this entity was loaded from has it. x28 = its NV.
Lhas:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    mov x2, x0
    mov x1, x28
    add x0, sp, #16
    bl _nbtr_get
    ldp x29, x30, [sp], #64
    ret

; Lname(x0 const NV *string, x1 buf of 288) -> x0 the text inside buf with its namespace, or 0
Lname:
    ENTER
    mov x19, x1
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_STRING
    b.ne 8f
    add x1, x1, #16
    mov x2, #256
    bl _nbtr_str
    cmp x0, #0
    b.le 8f
    add x20, x19, #16
    mov x0, x20
    mov w1, #':'
    bl _strchr
    cbz x0, 1f
    cmp x0, x20                     ; ":stone" is minecraft's too
    b.ne 2f
    add x20, x20, #1
1:  sub x20, x20, #10
    mov x0, x20
    adr x1, Lminecraft
    mov x2, #10
    bl _memcpy
2:  mov x0, x20
    b 9f
8:  mov x0, #0
9:  LEAVE
; Lgetname(x0 key, x1 buf of 288) -> x0 text or 0
Lgetname:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x1, [sp, #16]
    mov x2, x0
    mov x1, x20
    add x0, sp, #32
    bl _nbtr_get
    cbz w0, 9f
    add x0, sp, #32
    ldr x1, [sp, #16]
    bl Lname
    b 8f
9:  mov x0, #0
8:  ldp x29, x30, [sp], #80
    ret

; Lcopy(x0 const NV *element with a key): copies tag, key and payload to the writer in x19 as they are.
; nbt.s has no call for raw bytes: a byte array without a header is its count and the bytes, and the count
; is taken out again.
Lcopy:
    ldr x2, [x0, #NV_KEY]
    sub x2, x2, #3
    ldr x3, [x0, #NV_END]
    b Lappend
; Lcopy_bare(x0 const NV*): only the payload, for an element of a list
Lcopy_bare:
    ldp x2, x3, [x0, #NV_PTR]
; Lappend(x2 from, x3 to)
Lappend:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x9, [x19, #NW_LEN]
    sub x3, x3, x2
    stp x9, x3, [sp, #16]
    mov x0, x19
    mov x1, #0
    bl _nbtw_bytes
    ldp x9, x2, [sp, #16]
    ldr x0, [x19, #NW_BUF]
    add x0, x0, x9
    add x1, x0, #4
    bl _memmove
    ldr x9, [x19, #NW_LEN]
    sub x9, x9, #4
    str x9, [x19, #NW_LEN]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- block states (state_to_nbt, state_from_nbt)

; Lput_state(x0 key, w1 state): the block's name if it is that block's default state, else {id, properties}
Lput_state:
    ENTER 16
    mov x20, x0
    mov w21, w1
    mov w0, w1
    bl _st_rec
    ldrh w22, [x0, #ST_BLOCK]
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    add x22, x0, x22, lsl #6        ; BK_SIZE
    ldr w9, [x22, #BK_DEFAULT]
    cmp w9, w21
    b.ne 1f
    ldr w0, [x22, #BK_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x19
    mov x1, x20
    bl _nbtw_string
    b 9f
1:  mov x0, x19
    mov x1, x20
    bl _nbtw_begin
    ldr w0, [x22, #BK_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "properties"
    bl _nbtw_begin
    mov w0, #SEC_PROPS
    mov x1, sp
    bl _pack_sec
    ldr w9, [x22, #BK_PROP0]
    add x23, x0, x9, lsl #4         ; PR_SIZE
    ldrh w24, [x22, #BK_NPROPS]
2:  cbz w24, 3f
    ldr w0, [x23, #PR_NAME]
    bl _pack_str
    mov x25, x0
    mov w0, w21
    mov x1, x25
    bl _st_get_str
    mov x2, x0
    mov x0, x19
    mov x1, x25
    bl _nbtw_string
    add x23, x23, #PR_SIZE
    sub w24, w24, #1
    b 2b
3:  mov x0, x19
    bl _nbtw_end
    mov x0, x19
    bl _nbtw_end
9:  LEAVE
; Lget_state(x0 key) -> w0 state, or -1 if there is none or the block is unknown
Lget_state:
    ENTER 560                       ; [sp] NV, [sp,#48] NV, [sp,#96] NI, [sp,#128] name or key, [sp,#416] value
    mov w19, #-1
    mov x2, x0
    mov x1, x20
    mov x0, sp
    bl _nbtr_get
    cbz w0, 9f
    cmp w0, #TAG_STRING
    b.ne 1f
    mov x0, sp
    add x1, sp, #128
    bl Lname
    cbz x0, 9f
    bl _st_find
    mov w19, w0
    b 9f
1:  mov x20, sp
    CSTR x0, "id"
    add x1, sp, #128
    bl Lgetname
    CSTR x21, "properties"
    cbnz x0, 2f
    CSTR x0, "Name"                 ; the older spelling
    add x1, sp, #128
    bl Lgetname
    CSTR x21, "Properties"
    cbz x0, 9f
2:  bl _st_find
    mov w19, w0
    tbnz w0, #31, 9f
    add x0, sp, #48
    mov x1, x20
    mov x2, x21
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
3:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_STRING
    b.ne 3b
    ldr w2, [sp, #48+NV_KEYLEN]
    cmp w2, #255
    b.hi 3b
    add x0, sp, #128
    strb wzr, [x0, x2]
    ldr x1, [sp, #48+NV_KEY]
    bl _memcpy
    add x0, sp, #48
    add x1, sp, #416
    mov x2, #128
    bl _nbtr_str
    tbnz x0, #63, 3b
    mov w0, w19
    add x1, sp, #128
    add x2, sp, #416
    bl _st_with
    mov w19, w0
    b 3b
9:  mov w0, w19
    LEAVE

; ---------------------------------------------------------------- owners (EntityReference)

; Lput_owner(x0 key): EN_OWNER of x20 as a UUID. An owner that is not here now leaves the tag to the
; compound it was loaded from.
Lput_owner:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w0, [x20, #EN_OWNER]
    cmp w0, #0
    b.le 9f
    ADR x9, _entsave_owner_fn
    ldr x9, [x9]
    cbz x9, 2f
    mov x0, x20
    add x1, sp, #32
    blr x9
    add x10, sp, #32
    cbnz w0, 1f
    ldr w0, [x20, #EN_OWNER]
2:  ADR x9, _entsave_player_id
    ldr w9, [x9]
    ADR x10, _entsave_player_uuid
    cmp w0, w9
    b.eq 1f
    bl _ent_by_id
    cbz x0, 9f
    add x10, x0, #EN_UUID
1:  ldp x1, x2, [x10]
    ldr x0, [sp, #16]
    bl Lputid
9:  ldp x29, x30, [sp], #48
    ret
; Lget_owner(x0 key): EN_OWNER of x19 from the compound in x20. It is looked up when the chunk is through.
Lget_owner:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str wzr, [x19, #EN_OWNER]
    bl Lgetid
    cbz w0, 9f
    ADR x9, _entsave_owner_fn
    ldr x9, [x9, #8]
    cbz x9, 3f
    stp x1, x2, [sp, #16]
    mov x0, x19
    blr x9
    ldp x1, x2, [sp, #16]
    cbz w0, 3f
    str w0, [x19, #EN_OWNER]
    b 9f
3:  ADR x9, _entsave_player_uuid
    ldp x9, x10, [x9]
    cmp x1, x9
    ccmp x2, x10, #0, eq
    b.ne 1f
    ADR x9, _entsave_player_id
    ldr w9, [x9]
    str w9, [x19, #EN_OWNER]
    b 9f
1:  stp x1, x2, [sp, #16]
    ADR x9, owners
    ldp x0, x10, [x9]
    ldr x11, [x9, #16]
    cmp x10, x11
    b.lo 2f
    lsl x11, x11, #1
    add x11, x11, #16
    str x11, [x9, #16]
    add x1, x11, x11, lsl #1
    lsl x1, x1, #3
    bl _realloc
    cbz x0, Lnomem
    ADR x9, owners
    str x0, [x9]
    ldr x10, [x9, #8]
2:  add x11, x10, x10, lsl #1
    add x0, x0, x11, lsl #3
    ldp x12, x13, [sp, #16]
    str x19, [x0]
    stp x12, x13, [x0, #8]
    add x10, x10, #1
    str x10, [x9, #8]
9:  ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- stacks

; Lput_stack(x0 key): EN_STACK of x20; nothing for an empty one
Lput_stack:
    ldp w9, w10, [x20, #EN_STACK]
    cbz w9, 9f
    cmp w10, #0
    b.le 9f
    mov x1, x0
    mov x0, x19
    add x2, x20, #EN_STACK
    b _item_nbt_write
9:  ret
; Lget_stack(x0 key) -> w0 1 read into EN_STACK of x19, 0 there is none, -1 it is an item we do not have
Lget_stack:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    mov x2, x0
    mov x1, x20
    add x0, sp, #16
    bl _nbtr_get
    cbz w0, 9f
    add x0, x19, #EN_STACK
    add x1, sp, #16
    bl _item_nbt_read
    cmp w0, #0
    csinv w0, w0, wzr, ne
9:  ldp x29, x30, [sp], #64
    ret

; ---------------------------------------------------------------- the types of this file
; write(EN*, NW*), read(EN*, const NV*) -> w0. Inside, writers have x19 = NW, x20 = EN and readers x19 = EN,
; x20 = NV.
.macro WHEAD
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x1
    mov x20, x0
.endm
.macro RHEAD
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
.endm
.macro TAIL
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.endm
; saturate to a short
.macro SHORTSAT w, t
    mov \t, #32767
    cmp \w, \t
    csel \w, \w, \t, lt
    mov \t, #-32768
    cmp \w, \t
    csel \w, \w, \t, gt
.endm

; item_entity_to_nbt_saved, item_entity_from_nbt. The fields are itement.s's. Health is 5 until something
; sets it.
Litem_write:
    WHEAD
    CSTR x0, "Item"
    bl Lput_stack
    ldr s0, [x20, #EN_HEALTH]
    fcvtzs w9, s0
    mov w10, #5
    cmp w9, #0
    csel w9, w9, w10, gt
    PUT short, "Health", w9
    ldr w9, [x20, #ITEM_AGE]
    SHORTSAT w9, w10
    PUT short, "Age", w9
    ldr w9, [x20, #EN_PICKUP]
    SHORTSAT w9, w10
    PUT short, "PickupDelay", w9
    ldr w9, [x20, #ITEM_BITS]
    tbz w9, #0, 1f
    CSTR x0, "Thrower"
    add x9, x20, #ITEM_THROWER
    ldp x1, x2, [x9]
    bl Lputid
1:  ldr w9, [x20, #ITEM_BITS]
    tbz w9, #1, 2f
    CSTR x0, "Owner"
    add x9, x20, #ITEM_TARGET
    ldp x1, x2, [x9]
    bl Lputid
2:  TAIL
Litem_read:
    RHEAD
    CSTR x0, "Item"
    bl Lget_stack
    cmp w0, #1
    mov w0, #0                      ; without a readable item it is none; it stays as NBT
    b.ne 9f
    GETI "Health", 5
    sxth w0, w0
    scvtf s0, w0
    str s0, [x19, #EN_HEALTH]
    GETI "Age"
    sxth w0, w0
    str w0, [x19, #ITEM_AGE]
    GETI "PickupDelay"
    sxth w0, w0
    str w0, [x19, #EN_PICKUP]
    str wzr, [x19, #ITEM_BITS]
    CSTR x0, "Thrower"
    bl Lgetid
    cbz w0, 1f
    add x9, x19, #ITEM_THROWER
    stp x1, x2, [x9]
    mov w9, #1
    str w9, [x19, #ITEM_BITS]
1:  CSTR x0, "Owner"
    bl Lgetid
    cbz w0, 2f
    add x9, x19, #ITEM_TARGET
    stp x1, x2, [x9]
    ldr w9, [x19, #ITEM_BITS]
    orr w9, w9, #2
    str w9, [x19, #ITEM_BITS]
2:  add x0, x19, #EN_RNG            ; the constructor's two draws: bobOffs, and a yaw that the tag replaces
    bl _lr_float
    MOV32 w9, 0x40490fdb            ; pi
    fmov s1, w9
    fmul s0, s0, s1
    fadd s0, s0, s0
    str s0, [x19, #ITEM_BOB]
    add x0, x19, #EN_RNG
    bl _lr_float
    mov w0, #1
9:  TAIL

; orb_to_nbt, orbs_from_nbt
Lorb_write:
    WHEAD
    ldr s0, [x20, #EN_HEALTH]
    fcvtzs w9, s0
    mov w10, #5
    cmp w9, #0
    csel w9, w9, w10, gt
    PUT short, "Health", w9
    ldrsh w9, [x20, #ORB_AGE]
    PUT short, "Age", w9
    ldrsh w9, [x20, #ORB_VALUE]
    PUT short, "Value", w9
    ldr w9, [x20, #ORB_COUNT]
    cmp w9, #1
    csinc w9, w9, wzr, gt
    PUT int, "Count", w9
    TAIL
Lorb_read:
    RHEAD
    GETI "Health", 5
    scvtf s0, w0
    str s0, [x19, #EN_HEALTH]
    GETI "Age"
    sxth w0, w0
    str w0, [x19, #ORB_AGE]
    GETI "Value"
    sxth w0, w0
    str w0, [x19, #ORB_VALUE]
    GETI "Count", 1
    cmp w0, #1
    csinc w0, w0, wzr, gt
    str w0, [x19, #ORB_COUNT]
    TAIL

; tnt_to_nbt. The block it shows and an unusual power are not live here: they stay as loaded.
Ltnt_write:
    WHEAD
    ldrsh w9, [x20, #TNT_FUSE]
    PUT short, "fuse", w9
    CSTR x0, "block_state"
    bl Lhas
    cbnz w0, 1f
    mov x0, x19
    CSTR x1, "block_state"
    CSTR x2, "minecraft:tnt"
    bl _nbtw_string
1:  CSTR x0, "owner"
    bl Lput_owner
    TAIL
Ltnt_read:
    RHEAD
    GETI "fuse", 80                 ; PrimedTnt's own fuse
    sxth w0, w0
    str w0, [x19, #TNT_FUSE]
    CSTR x0, "owner"
    bl Lget_owner
    TAIL

; falling_block_to_nbt, falling_block_from_nbt, falling_state_from_nbt, Damage::save, Damage::from_nbt. A
; block that is not known is sand. A block entity it carries (TileEntityData) stays as loaded.
; HurtEntities without a tag is 1 for a block of the tag minecraft:anvil, else 0 (level/mod.rs is_anvil_tag).
Lfall_write:
    WHEAD
    CSTR x0, "BlockState"
    ldr w1, [x20, #FALL_STATE]
    bl Lput_state
    ldr w9, [x20, #EN_AGE]
    PUT int, "Time", w9
    ldr w9, [x20, #FALL_BITS]
    and w9, w9, #1
    PUT byte, "DropItem", w9
    ldr w9, [x20, #FALL_BITS]
    ubfx w9, w9, #1, #1
    PUT byte, "HurtEntities", w9
    ldr w9, [x20, #FALL_BITS]
    ubfx w9, w9, #2, #1
    PUT byte, "CancelDrop", w9
    ldr s0, [x20, #FALL_PER]
    mov x0, x19
    CSTR x1, "FallHurtAmount"
    bl _nbtw_float
    ldr w9, [x20, #FALL_MAX]
    PUT int, "FallHurtMax", w9
    TAIL
Lfall_read:
    RHEAD
    CSTR x0, "BlockState"
    bl Lget_state
    tbz w0, #31, 1f
    CSTR x0, "minecraft:sand"
    bl _st_find
1:  str w0, [x19, #FALL_STATE]
    GETI "Time"
    str w0, [x19, #EN_AGE]
    GETI "DropItem", 1              ; getBooleanOr: the byte value of any number
    tst w0, #255
    cset w9, ne
    str w9, [x19, #FALL_BITS]
    mov w0, #SEC_STATES
    mov x1, #0
    bl _pack_sec
    ldr w9, [x19, #FALL_STATE]
    mov w10, #ST_SIZE
    umaddl x9, w9, w10, x0
    ldrh w1, [x9, #ST_BLOCK]
    ADR x9, anviltag
    ldr w0, [x9]
    bl _tag_has
    mov w1, w0
    CSTR x0, "HurtEntities"
    bl Lgeti                        ; the byte value of any number, as DropItem
    tst w0, #255
    cset w0, ne
    ldr w9, [x19, #FALL_BITS]
    orr w9, w9, w0, lsl #1
    str w9, [x19, #FALL_BITS]
    GETB "CancelDrop"
    ldr w9, [x19, #FALL_BITS]
    orr w9, w9, w0, lsl #2
    str w9, [x19, #FALL_BITS]
    CSTR x0, "FallHurtAmount"
    movi d0, #0
    bl Lgetf
    fcvt s0, d0
    str s0, [x19, #FALL_PER]
    GETI "FallHurtMax", 40
    str w0, [x19, #FALL_MAX]
    TAIL

; what Projectile and its items share
Lproj_write:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x20, #PJ_FLAGS]
    ubfx w9, w9, #4, #1             ; PJF_TICKED
    PUT byte, "HasBeenShot", w9
    ldr w9, [x20, #PJ_FLAGS]
    tbz w9, #1, 1f                  ; PJF_LEFT
    mov w9, #1
    PUT byte, "LeftOwner", w9
1:  CSTR x0, "Owner"
    bl Lput_owner
    ldp x29, x30, [sp], #16
    ret
; -> w0 PJF_* bits
Lproj_read:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    CSTR x0, "Owner"
    bl Lget_owner
    GETB "HasBeenShot"
    lsl w9, w0, #4
    str w9, [sp, #16]
    GETB "LeftOwner"
    ldr w9, [sp, #16]
    orr w0, w9, w0, lsl #1
    ldp x29, x30, [sp], #32
    ret
; Lpotion(): PJF_TIPPED if the stack of x19 has potion contents
Lpotion:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    add x0, x19, #EN_STACK
    CSTR x1, "minecraft:potion_contents"
    add x2, sp, #16
    bl _item_comp_get
    cmp w0, #0
    mov w9, #PJF_TIPPED
    csel w0, w9, wzr, ne
    ldp x29, x30, [sp], #64
    ret

; arrow_to_nbt, trident_to_nbt. PJ_PUNCH (Punch or Loyalty) and the effect a stray's arrow carries in
; EN_DATA0 come from the weapon in vanilla; they go into tags of our own that vanilla ignores.
Larrow_write:
    WHEAD
    bl Lproj_write
    ldrsh w9, [x20, #PJ_LIFE]
    PUT short, "life", w9
    ldrsb w9, [x20, #PJ_SHAKE]
    PUT byte, "shake", w9
    ldr w9, [x20, #PJ_FLAGS]
    and w9, w9, #PJF_GROUND
    PUT byte, "inGround", w9
    ldrsb w9, [x20, #EN_PICKUP]
    PUT byte, "pickup", w9
    ldr d1, [x20, #PJ_BASE]
    PUTD "damage", d1
    ldr w9, [x20, #PJ_FLAGS]
    ubfx w9, w9, #2, #1             ; PJF_CRIT
    PUT byte, "crit", w9
    ldrsb w9, [x20, #PJ_PIERCE]
    PUT byte, "PierceLevel", w9
    CSTR x0, "item"
    bl Lput_stack
    bl Lkind
    str w0, [sp, #-16]!
    cmp w0, #2
    b.ne 1f
    ldr w9, [x20, #PJ_FLAGS]
    ubfx w9, w9, #3, #1             ; PJF_DEALT
    PUT byte, "DealtDamage", w9
1:  CSTR x0, "SoundEvent"
    bl Lhas
    cbnz w0, 2f
    CSTR x2, "minecraft:entity.arrow.hit"
    CSTR x9, "minecraft:item.trident.hit_ground"
    ldr w10, [sp]
    cmp w10, #2
    csel x2, x9, x2, eq
    mov x0, x19
    CSTR x1, "SoundEvent"
    bl _nbtw_string
2:  ldr w9, [sp], #16
    cmp w9, #1
    b.ne 3f
    CSTR x0, "Duration"             ; SpectralArrow: not live, 200 ticks when it was never saved
    bl Lhas
    cbnz w0, 3f
    mov w9, #200
    PUT int, "Duration", w9
3:  ldr w9, [x20, #PJ_FLAGS]
    tbz w9, #0, 4f
    CSTR x0, "inBlockState"
    ldr w1, [x20, #PJ_LAST]
    bl Lput_state
4:  ldr w9, [x20, #PJ_PUNCH]
    cbz w9, 5f
    PUT int, "horizon_asm:punch", w9
5:  ldr w9, [x20, #EN_DATA0+EI_ID]
    cbz w9, 9f
    mov x0, x19
    CSTR x1, "horizon_asm:effect"
    add x2, x20, #EN_DATA0
    mov w3, #4
    bl _nbtw_ints
9:  TAIL
; Lkind(x20 EN*) -> w0 0 arrow, 1 spectral arrow, 2 trident. By name: this runs only while saving.
Lkind:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x20, #EN_TYPE]
    bl Letype
    ldr w0, [x9, #ET_NAME]
    bl _pack_str
    ldrb w9, [x0, #10]              ; past "minecraft:"
    mov w0, #0
    cmp w9, #'s'
    cinc w0, w0, eq
    cmp w9, #'t'
    mov w10, #2
    csel w0, w10, w0, eq
    ldp x29, x30, [sp], #16
    ret
Larrow_read:
    RHEAD
    CSTR x0, "item"
    bl Lget_stack
    tbnz w0, #31, 8f                ; an arrow of an unknown item stays as NBT
    cbnz w0, 1f
    bl Ldefault_stack               ; getDefaultPickupItem: the item named like the entity
1:  bl Lproj_read
    str w0, [x19, #PJ_FLAGS]
    bl Lpotion
    ldr w9, [x19, #PJ_FLAGS]
    orr w9, w9, w0
    str w9, [x19, #PJ_FLAGS]
.macro PFLAG key, bit
    GETB "\key"
    ldr w9, [x19, #PJ_FLAGS]
    orr w9, w9, w0, lsl #\bit
    str w9, [x19, #PJ_FLAGS]
.endm
    PFLAG "inGround", 0
    PFLAG "crit", 2
    PFLAG "DealtDamage", 3
    str x20, [sp, #-16]!
    mov x20, x19
    bl Lkind
    ldr x20, [sp], #16
    cmp w0, #1
    b.ne 2f
    ldr w9, [x19, #PJ_FLAGS]
    orr w9, w9, #PJF_SPECTRAL
    str w9, [x19, #PJ_FLAGS]
2:  GETI "life"
    sxth w0, w0
    str w0, [x19, #PJ_LIFE]
    GETI "shake"
    and w0, w0, #0xff
    str w0, [x19, #PJ_SHAKE]
    GETI "pickup"
    cmp w0, #2                      ; Pickup.byOrdinal: anything else is no pickup
    csel w0, w0, wzr, ls
    str w0, [x19, #EN_PICKUP]
    CSTR x0, "damage"
    fmov d0, #2.0
    bl Lgetf
    str d0, [x19, #PJ_BASE]
    GETI "PierceLevel"
    and w0, w0, #0xff
    str w0, [x19, #PJ_PIERCE]
    CSTR x0, "inBlockState"
    bl Lget_state
    cmp w0, #0
    csel w0, w0, wzr, gt
    str w0, [x19, #PJ_LAST]
    GETI "horizon_asm:punch"
    cbnz w0, 21f                    ; summoned, or from another game: a trident has it from its item
    add x0, x19, #EN_STACK
    CSTR x1, "minecraft:loyalty"
    bl _item_ench_level
21: str w0, [x19, #PJ_PUNCH]
    sub sp, sp, #48
    mov x0, sp
    mov x1, x20
    CSTR x2, "horizon_asm:effect"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 3f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #4
    b.ne 3f
    ldr x9, [sp]
    ldr q0, [x9]
    rev32 v0.16b, v0.16b
    add x9, x19, #EN_DATA0
    str q0, [x9]
3:  add sp, sp, #48
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  TAIL
; Ldefault_stack(x19 EN*): one of the item with the entity type's name. x19 stays.
Ldefault_stack:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x19, #EN_TYPE]
    bl Letype
    ldr w0, [x9, #ET_NAME]
    bl _pack_str
    bl _item_find
    cmp w0, #0
    b.le 9f
    mov w9, #1
    stp w0, w9, [x19, #EN_STACK]
9:  ldp x29, x30, [sp], #16
    ret

; throwable_to_nbt, throwable_from_nbt
Lthrown_write:
    WHEAD
    bl Lproj_write
    ldp w9, w10, [x20, #EN_STACK]
    cbz w9, 1f
    cmp w10, #0
    b.le 1f
    CSTR x0, "Item"
    bl Lput_stack
    b 9f
1:  CSTR x0, "Item"
    bl Lhas
    cbnz w0, 9f
    mov x0, x19
    CSTR x1, "Item"
    bl _nbtw_begin
    ldr w0, [x20, #EN_TYPE]
    bl Letype
    ldr w0, [x9, #ET_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    mov w9, #1
    PUT int, "count", w9
    mov x0, x19
    bl _nbtw_end
9:  TAIL
Lthrown_read:
    RHEAD
    CSTR x0, "Item"
    bl Lget_stack
    tbnz w0, #31, 8f
    cbnz w0, 1f
    bl Ldefault_stack
1:  mov w9, #1
    str w9, [x19, #EN_STACK+SK_COUNT]
    bl Lproj_read
    str w0, [x19, #PJ_FLAGS]
    bl Lpotion
    ldr w9, [x19, #PJ_FLAGS]
    orr w9, w9, w0
    str w9, [x19, #PJ_FLAGS]
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  TAIL

; fireball_to_nbt, fireball_from_nbt: the fireballs, wither skulls and wind charges
Lfire_write:
    WHEAD
    bl Lproj_write
    ldr d1, [x20, #PJ_ACCEL]
    PUTD "acceleration_power", d1
    CSTR x0, "Item"
    bl Lput_stack
    ldr w0, [x20, #EN_TYPE]
    bl Lfkind
    cbz w0, 9f
    cmp w0, #1
    b.ne 1f
    ldr d0, [x20, #PJ_BASE]
    fcvtzs w9, d0
    sxtb w9, w9
    PUT byte, "ExplosionPower", w9
    b 9f
1:  ldr w9, [x20, #PJ_FLAGS]
    ubfx w9, w9, #7, #1             ; PJF_DANGEROUS
    PUT byte, "dangerous", w9
9:  TAIL
Lfire_read:
    RHEAD
    bl Lproj_read
    str w0, [x19, #PJ_FLAGS]
    CSTR x0, "acceleration_power"
    MOV64 x9, 0x3fb999999999999a    ; 0.1
    fmov d0, x9
    bl Lgetf
    str d0, [x19, #PJ_ACCEL]
    CSTR x0, "Item"                 ; an item we do not have stays in the loaded compound, and it looks as without one
    bl Lget_stack
    cmp w0, #1
    b.ne 1f
    str w0, [x19, #EN_STACK+SK_COUNT]
1:  ldr w0, [x19, #EN_TYPE]
    bl Lfkind
    cbz w0, 9f
    cmp w0, #1
    b.ne 2f
    GETI "ExplosionPower", 1
    sxtb w0, w0
    scvtf d0, w0
    str d0, [x19, #PJ_BASE]
    b 9f
2:  PFLAG "dangerous", 7
9:  TAIL
; Lfkind(w0 type) -> w0 1 the large fireball, 2 a wither skull, 0 another one. By name: only while saving and loading.
Lfkind:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Letype
    ldr w0, [x9, #ET_NAME]
    bl _pack_str
    ldrb w9, [x0, #10]              ; past "minecraft:"
    ldrb w10, [x0, #12]
    cmp w10, #'t'                   ; "wither_skull", and not "wind_charge"
    cset w0, eq
    cmp w9, #'w'
    csel w0, w0, wzr, eq
    lsl w0, w0, #1
    cmp w9, #'f'
    csinc w0, w0, wzr, ne
    ldp x29, x30, [sp], #16
    ret

; spit_or_bullet_to_nbt, spit_or_bullet_from_nbt
Lspit_write:
    WHEAD
    bl Lproj_write
    TAIL
Lspit_read:
    RHEAD
    bl Lproj_read
    str w0, [x19, #PJ_FLAGS]
    TAIL
Lbullet_write:
    WHEAD
    bl Lproj_write
    ldr w9, [x20, #EN_OWNER]        ; the target is written as an owner is
    str w9, [sp, #-16]!
    ldr w9, [x20, #PB_TARGET]
    str w9, [x20, #EN_OWNER]
    CSTR x0, "Target"
    bl Lput_owner
    ldr w9, [sp], #16
    str w9, [x20, #EN_OWNER]
    ldr w9, [x20, #PB_DIR]
    tbnz w9, #31, 1f                ; it has not chosen one
    PUT byte, "Dir", w9
1:  ldr w9, [x20, #PB_STEPS]
    PUT int, "Steps", w9
    ldr d1, [x20, #PB_DELTA]
    PUTD "TXD", d1
    ldr d1, [x20, #PB_DELTA+8]
    PUTD "TYD", d1
    ldr d1, [x20, #PB_DELTA+16]
    PUTD "TZD", d1
    TAIL
Lbullet_read:
    RHEAD
    bl Lproj_read
    str w0, [x19, #PJ_FLAGS]
    bl Lget_target
    sub sp, sp, #48
    mov x0, sp
    mov x1, x20
    CSTR x2, "Dir"
    bl _nbtr_get
    mov w9, #-1
    cbz w0, 1f
    mov x0, sp
    bl Lnum
    mov w9, #-1
    cbz w1, 1f
    sxtb w9, w0                     ; from3DDataValue: abs(d % 6)
    mov w10, #6
    sdiv w11, w9, w10
    msub w9, w11, w10, w9
    cmp w9, #0
    cneg w9, w9, mi
1:  str w9, [x19, #PB_DIR]
    add sp, sp, #48
    GETI "Steps"
    str w0, [x19, #PB_STEPS]
.irp k, X, Y, Z
    CSTR x0, "T\k\()D"
    movi d0, #0
    bl Lgetf
    .ifc \k, X
    str d0, [x19, #PB_DELTA]
    .endif
    .ifc \k, Y
    str d0, [x19, #PB_DELTA+8]
    .endif
    .ifc \k, Z
    str d0, [x19, #PB_DELTA+16]
    .endif
.endr
    TAIL
; Lget_target(x19 EN*, x20 NV*): "Target" into PB_TARGET, found as an owner is: now, or by Lfind_owners when the chunk is
; through. The mark on that entry's pointer says which of the two fields it is for
Lget_target:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x19, #EN_OWNER]
    ADR x10, owners
    ldr x10, [x10, #8]
    stp x9, x10, [sp, #16]
    CSTR x0, "Target"
    bl Lget_owner
    ldr w11, [x19, #EN_OWNER]
    str w11, [x19, #PB_TARGET]
    ldp x9, x10, [sp, #16]
    str w9, [x19, #EN_OWNER]
    ADR x11, owners
    ldp x12, x13, [x11]
    cmp x13, x10
    b.eq 1f
    add x10, x10, x10, lsl #1
    ldr x9, [x12, x10, lsl #3]
    orr x9, x9, #1
    str x9, [x12, x10, lsl #3]
1:  ldp x29, x30, [sp], #32
    ret

; firework_rocket_to_nbt, firework_rocket_from_nbt. Whom it pulls is not saved
Lrocket_write:
    WHEAD
    bl Lproj_write
    ldr w9, [x20, #PR_LIFE]
    PUT int, "Life", w9
    ldr w9, [x20, #PR_LIFETIME]
    PUT int, "LifeTime", w9
    CSTR x0, "FireworksItem"
    bl Lput_stack
    ldr w9, [x20, #PJ_FLAGS]
    ubfx w9, w9, #9, #1             ; PJF_ANGLED
    PUT byte, "ShotAtAngle", w9
    TAIL
Lrocket_read:
    RHEAD
    CSTR x0, "FireworksItem"
    bl Lget_stack
    tbnz w0, #31, 8f
    cbnz w0, 1f
    bl Ldefault_stack
1:  bl Lproj_read
    str w0, [x19, #PJ_FLAGS]
    PFLAG "ShotAtAngle", 9
    GETI "Life"
    str w0, [x19, #PR_LIFE]
    GETI "LifeTime"                 ; without one it goes off at once
    str w0, [x19, #PR_LIFETIME]
    sub sp, sp, #96                 ; how many stars the item has
    add x0, x19, #EN_STACK
    CSTR x1, "minecraft:fireworks"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 2f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "explosions"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 2f
    ldr w9, [sp, #48+NV_COUNT]
    str w9, [x19, #PR_STARS]
2:  add sp, sp, #96
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  TAIL

; EyeOfEnder: only its item is saved. Loaded or summoned it flies on as it did and shatters, end.rs SummonedEye
Leye_write:
    WHEAD
    CSTR x0, "Item"
    bl Lput_stack
    TAIL
Leye_read:
    RHEAD
    CSTR x0, "Item"
    bl Lget_stack
    tbnz w0, #31, 8f
    cbnz w0, 1f
    CSTR x0, "minecraft:ender_eye"
    bl _item_find
    cmp w0, #0
    b.le 1f
    str w0, [x19, #EN_STACK]
1:  mov w0, #1
    str w0, [x19, #EN_STACK+SK_COUNT]
    b 9f
8:  mov w0, #0
9:  TAIL

; potion_cloud_to_nbt, potion_cloud_from_nbt. Its contents are the component of the potion in EN_STACK, kept as they are; Horizon
; writes them effect by effect. DurationOnUse is not live: the loaded one stays. A cloud without end has CLOUD_EVER ticks
Lcloud_write:
    WHEAD
    CSTR x0, "Owner"
    bl Lput_owner
    ldr w9, [x20, #EN_AGE]
    PUT int, "Age", w9
    ldr w9, [x20, #PC_DURATION]
    mov w10, #CLOUD_EVER
    cmp w9, w10
    csinv w9, w9, wzr, lt
    PUT int, "Duration", w9
    ldr w9, [x20, #PC_WAIT]
    PUT int, "WaitTime", w9
    ldr w9, [x20, #PC_REAPPLY]
    PUT int, "ReapplicationDelay", w9
.macro PUTF key, off
    ldr s0, [x20, #\off]
    mov x0, x19
    CSTR x1, "\key"
    bl _nbtw_float
.endm
    PUTF "Radius", PC_RADIUS
    PUTF "RadiusPerTick", PC_PERTICK
    PUTF "RadiusOnUse", PC_ONUSE
    PUTF "potion_duration_scale", PC_SCALE
    CSTR x0, "DurationOnUse"
    bl Lhas
    cbnz w0, 1f
    PUT int, "DurationOnUse", wzr
1:  sub sp, sp, #48
    add x0, x20, #EN_STACK
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 2f
    mov x0, x19
    CSTR x1, "potion_contents"
    bl _nbtw_begin
    mov x0, sp
    bl Lcopy_bare
2:  add sp, sp, #48
    TAIL
Lcloud_read:
    RHEAD
    CSTR x0, "Owner"
    bl Lget_owner
    GETI "Age"
    str w0, [x19, #EN_AGE]
    GETI "Duration", -1
    cmn w0, #1
    mov w9, #CLOUD_EVER
    csel w0, w9, w0, eq
    str w0, [x19, #PC_DURATION]
    GETI "WaitTime", 20
    str w0, [x19, #PC_WAIT]
    GETI "ReapplicationDelay", 20
    str w0, [x19, #PC_REAPPLY]
.macro GETF key, off
    CSTR x0, "\key"
    bl Lgetf
    fcvt s0, d0
    str s0, [x19, #\off]
.endm
    movi d0, #0
    GETF "RadiusPerTick", PC_PERTICK
    movi d0, #0
    GETF "RadiusOnUse", PC_ONUSE
    fmov d0, #1.0
    GETF "potion_duration_scale", PC_SCALE
    fmov d0, #3.0
    GETF "Radius", PC_RADIUS
    fmov s1, #16.0
    fadd s1, s1, s1                 ; at most 32
    fminnm s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
    str s0, [x19, #PC_RADIUS]
    fadd s0, s0, s0
    fmov s1, #0.5
    stp s0, s1, [x19, #EN_WIDTH]
    mov x0, x19
    bl _ent_resized
    bl Lcloud_potion
    mov w0, #1
    TAIL
; Lcloud_potion(x19 EN*, x20 NV*): "potion_contents" as the component of a lingering potion in EN_STACK
.set CP_IN, 0
.set CP_ITEM, 48
.set CP_NW, 96
Lcloud_potion:
    ENTER 128
    mov x21, x19
    mov x0, sp
    mov x1, x20
    CSTR x2, "potion_contents"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x19, sp, #CP_NW
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, "item"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "id"
    CSTR x2, "minecraft:lingering_potion"
    bl _nbtw_string
    mov w9, #1
    PUT int, "count", w9
    mov x0, x19
    CSTR x1, "components"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "minecraft:potion_contents"
    bl _nbtw_begin
    mov x0, sp
    bl Lcopy_bare                   ; with its end
    mov x0, x19
    bl _nbtw_end
    mov x0, x19
    bl _nbtw_end
    add x0, sp, #CP_ITEM
    ldr x1, [x19, #NW_BUF]
    ldr x2, [x19, #NW_LEN]
    bl _nbtr_root
    cbz w0, 1f
    add x0, x21, #EN_STACK
    add x1, sp, #CP_ITEM
    bl _item_nbt_read
1:  mov x0, x19
    bl _nbtw_free
9:  LEAVE

; ---------------------------------------------------------------- one entity to NBT

.section __TEXT,__const
; Tags we write only sometimes, and tags vanilla does not write any more: an old copy of them must not
; come back out of the loaded compound (write_saved_flags, mob_to_nbt, arrow_to_nbt).
Ldropped:
    .asciz "NoGravity"
    .asciz "Silent"
    .asciz "Glowing"
    .asciz "NoAI"
    .asciz "TicksFrozen"
    .asciz "active_effects"
    .asciz "equipment"
    .asciz "invulnerable_time"
    .asciz "last_hurt_by_player"
    .asciz "sleeping_pos"               ; a sleeping villager's own writer puts it
    .asciz "last_hurt_by_player_memory_time"
    .asciz "current_explosion_impact_pos"
    .asciz "HandItems"
    .asciz "ArmorItems"
    .asciz "HandDropChances"
    .asciz "ArmorDropChances"
    .asciz "Dimension"
    .asciz "HurtByTimestamp"
    .asciz "Leashed"
    .asciz "LeftOwner"
    .asciz "inBlockState"
    .asciz "horizon_asm:punch"
    .asciz "horizon_asm:effect"
    .byte 0
; EN_EQUIP order
Lslots:
    .ascii "mainhand", "offhand\0", "feet\0\0\0\0", "legs\0\0\0\0", "chest\0\0\0", "head\0\0\0\0"
.text
.p2align 2

; a byte tag of 0 unless the entity was loaded with one
.macro DEFB key
    CSTR x0, "\key"
    bl Lhas
    cbnz w0, 77f
    PUT byte, "\key", wzr
77:
.endm
.macro ONE key
    mov w9, #1
    PUT byte, "\key", w9
.endm

; Lput_floats(x0 key, s0, s1), Lput_doubles(x0 key, d0, d1, d2) on the writer in x19
Lput_floats:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s0, s1, [sp, #16]
    mov x1, x0
    mov x0, x19
    mov w2, #TAG_FLOAT
    mov w3, #2
    bl _nbtw_list
    mov x0, x19
    mov x1, #0
    ldr s0, [sp, #16]
    bl _nbtw_float
    mov x0, x19
    mov x1, #0
    ldr s0, [sp, #20]
    bl _nbtw_float
    ldp x29, x30, [sp], #32
    ret
Lput_doubles:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    mov x1, x0
    mov x0, x19
    mov w2, #TAG_DOUBLE
    mov w3, #3
    bl _nbtw_list
.irp o, 16, 24, 32
    mov x0, x19
    mov x1, #0
    ldr d0, [sp, #\o]
    bl _nbtw_double
.endr
    ldp x29, x30, [sp], #48
    ret

; gamecmd.s has the real ones: without it the "Tags" of an entity stay as they were loaded
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the linker takes the first label of a section as a strong one, weak or not
.globl _gc_tags_read
.weak_definition _gc_tags_read
_gc_tags_read:
    mov w0, #0
    ret
.globl _gc_tags_write
.weak_definition _gc_tags_write
_gc_tags_write:
    ret
; gamecmd.s's as well: what /attribute did to a mob
.globl _gc_attr_load
.weak_definition _gc_attr_load
_gc_attr_load:
    ret
.globl _gc_attr_merge
.weak_definition _gc_attr_merge
_gc_attr_merge:
    mov x0, x2
    ret
; mount.s has the real ones: without it nothing wears a saddle
.globl _mount_slots
.weak_definition _mount_slots
_mount_slots:
    mov x0, x1
    mov w1, #0
    ret
.globl _mount_saddle
.weak_definition _mount_saddle
_mount_saddle:
    mov x0, #0
    ret
.data                               ; spawn.s's; tests without it finish nobody
.p2align 3
    .quad 0
.globl _spawn_finalize_fn
.weak_definition _spawn_finalize_fn
_spawn_finalize_fn: .quad 0
.text

; Lput_entity(x0 NW*, x1 EN*): its compound as an element of the open list
; [sp] NV of the loaded compound, [sp,#48] NI, [sp,#80] NV, [sp,#128] {offset, length} of the written keys
.set PE_MAX, 128
Lput_entity:
    ENTER 128+PE_MAX*8
    mov x19, x0
    mov x20, x1
    ldr x21, [x19, #NW_LEN]         ; where it starts
    mov x28, sp
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    mov x0, x20
    bl Lraw_find
    cbz x0, 1f
    ldr x9, [x0, #RW_LEN]
    add x10, x0, #RW_DATA
    add x11, x10, x9
    stp x10, x11, [sp, #NV_PTR]
    mov w9, #TAG_COMPOUND
    str w9, [sp, #NV_TYPE]
1:  ldr w0, [x20, #EN_TYPE]
    bl Letype
    mov x25, x9
    mov x26, x10

    ; Entity.saveWithoutId (Base::tag)
    ldr w0, [x25, #ET_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    CSTR x0, "UUID"
    ldp x1, x2, [x20, #EN_UUID]
    bl Lputid
    CSTR x0, "Pos"
    ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    bl Lput_doubles
    CSTR x0, "Motion"
    ldp d0, d1, [x20, #EN_VEL]
    ldr d2, [x20, #EN_VEL+16]
    bl Lput_doubles
    CSTR x0, "Rotation"
    ldp s0, s1, [x20, #EN_YAW]
    bl Lput_floats
    ldr w9, [x20, #EN_FLAGS]
    ubfx w9, w9, #1, #1             ; EF2_GROUND
    PUT byte, "OnGround", w9
    ldr d1, [x20, #EN_FALL]
    PUTD "fall_distance", d1
    ldr w9, [x20, #EN_FIRE]
    SHORTSAT w9, w10
    PUT short, "Fire", w9
    ldrsh w9, [x20, #EN_AIR]
    PUT short, "Air", w9
    ldr w9, [x20, #E_PF]
    ubfx w9, w9, #10, #1            ; PF_INVULN
    PUT byte, "Invulnerable", w9
    ldr w9, [x20, #E_PCOOL]
    PUT int, "PortalCooldown", w9
2:  ldr w9, [x20, #EN_FLAGS]
    tbz w9, #6, 3f                  ; EF2_NOGRAV
    ONE "NoGravity"
3:  ldr w9, [x20, #EN_FLAGS]
    tbz w9, #14, 4f                 ; EF2_GLOWING
    ONE "Glowing"
4:  ldr w9, [x20, #E_PF]
    tbz w9, #15, 5f                 ; PF_SILENT
    ONE "Silent"
5:  ldr w9, [x20, #E_FROZEN]
    cmp w9, #0
    b.le 6f
    PUT int, "TicksFrozen", w9
6:  ldr w9, [x25, #ET_HEALTH]
    cbz w9, 7f
    bl Lput_living
7:  ldr x9, [x26, #ES_WRITE]
    cbz x9, 8f
    mov x0, x20
    mov x1, x19
    blr x9
8:  ldr w9, [x25, #ET_HEALTH]
    cbz w9, 81f
    bl Lput_attrs
81: mov x0, x19
    mov x1, x20
    bl _lead_write
    mov x0, x20                     ; command tags
    mov x1, x19
    bl _gc_tags_write

    ; the keys written so far, then every loaded tag that is none of them
    bl Lput_riders
    mov x0, x19
    bl _nbtw_end
    ldp x9, x10, [x19]
    add x10, x9, x10
    add x9, x9, x21
    add x23, sp, #80
    stp x9, x10, [x23, #NV_PTR]
    mov w9, #TAG_COMPOUND
    str w9, [x23, #NV_TYPE]
    add x0, sp, #48
    mov x1, x23
    bl _nbtr_iter
    add x24, sp, #128
    mov w22, #0
9:  add x0, sp, #48
    mov x1, x23
    bl _nbtr_next
    cbz w0, 10f
    ldr x9, [x23, #NV_KEY]
    ldr x10, [x19, #NW_BUF]
    sub x9, x9, x10
    ldr w10, [x23, #NV_KEYLEN]
    add x11, x24, w22, uxtw #3
    stp w9, w10, [x11]
    add w22, w22, #1
    cmp w22, #PE_MAX
    b.lo 9b
10: ldr x9, [x19, #NW_LEN]          ; take the end tag back
    sub x9, x9, #1
    str x9, [x19, #NW_LEN]
    add x0, sp, #48
    mov x1, x28
    bl _nbtr_iter
11: add x0, sp, #48
    mov x1, x23
    bl _nbtr_next
    cbz w0, 15f
    mov w25, #0
12: cmp w25, w22
    b.hs 13f
    add x9, x24, w25, uxtw #3
    ldp w0, w2, [x9]
    add w25, w25, #1
    ldr w10, [x23, #NV_KEYLEN]
    cmp w2, w10
    b.ne 12b
    ldr x9, [x19, #NW_BUF]
    add x0, x9, x0
    ldr x1, [x23, #NV_KEY]
    bl _memcmp
    cbnz w0, 12b
    b 11b
13: ADR x25, Ldropped
14: ldrb w9, [x25]
    cbz w9, 16f
    mov x0, x25
    bl _strlen
    mov x2, x0
    mov x0, x25
    add x9, x25, x2
    add x25, x9, #1
    ldr w10, [x23, #NV_KEYLEN]
    cmp w2, w10
    b.ne 14b
    ldr x1, [x23, #NV_KEY]
    bl _memcmp
    cbnz w0, 14b
    b 11b
16: mov x0, x23
    bl Lcopy
    b 11b
15: mov x0, x19
    bl _nbtw_end
    LEAVE

; Lput_riders: the mobs that ride it, and behind them the saved ones this game could not make. x19 NW, x20 EN, x28 the
; loaded compound
.set RIDERS, 8
Lput_riders:
    ENTER RIDERS*8+NV_SIZE+16
    mov w21, #0
    ADR x9, _entsave_inside_fn
    ldr x9, [x9, #8]
    cbz x9, 1f
    mov x0, x20
    mov x1, sp
    mov w2, #RIDERS
    blr x9
    mov w21, w0
1:  add x0, sp, #RIDERS*8
    mov x1, x28
    CSTR x2, "Passengers"
    bl _nbtr_get
    mov w22, #0
    cmp w0, #TAG_LIST
    b.ne 2f
    ldp w22, w9, [sp, #RIDERS*8+NV_COUNT]
    cmp w9, #TAG_COMPOUND
    csel w22, w22, wzr, eq
2:  adds w3, w21, w22
    b.eq 9f
    mov x0, x19
    CSTR x1, "Passengers"
    mov w2, #TAG_COMPOUND
    bl _nbtw_list
    mov x23, sp
3:  cbz w21, 4f
    sub w21, w21, #1
    mov x0, x19
    ldr x1, [x23], #8
    bl Lput_entity
    b 3b
4:  cbz w22, 9f
    add x0, sp, #RIDERS*8
    bl Lcopy_bare
9:  LEAVE

; Lput_living: LivingEntity's and Mob's own tags. x19 NW, x20 EN, x25 ET, x26 ES, x28 the loaded compound
Lput_living:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr s0, [x20, #EN_HEALTH]
    movi d1, #0
    fmaxnm s0, s0, s1
    mov x0, x19
    CSTR x1, "Health"
    bl _nbtw_float
    ldrsh w9, [x20, #EN_HURTTIME]
    PUT short, "HurtTime", w9
    ldrsh w9, [x20, #EN_DEATHTIME]
    PUT short, "DeathTime", w9
    ldr s0, [x20, #EN_ABSORB]
    mov x0, x19
    CSTR x1, "AbsorptionAmount"
    bl _nbtw_float
    ldr w9, [x20, #EN_FLAGS]
    ubfx w9, w9, #9, #1             ; EF2_PERSIST
    PUT byte, "PersistenceRequired", w9
    ldr w9, [x26, #ES_FLAGS]
    tbz w9, #0, 1f                  ; ESF_HOSTILE
    ldr w9, [x20, #EN_DATA0+8]
    ubfx w9, w9, #2, #1
    PUT byte, "LeftHanded", w9
    ldr w9, [x20, #EN_DATA0+8]
    ubfx w9, w9, #4, #1
    PUT byte, "CanPickUpLoot", w9
    b 3f
1:  tbz w9, #5, 11f                 ; ESF_ANIMAL
    ldr w9, [x20, #EN_DATA0+36]
    ubfx w9, w9, #1, #1
    PUT byte, "LeftHanded", w9
    ldr w9, [x20, #EN_DATA0+36]
    ubfx w9, w9, #18, #1
    PUT byte, "CanPickUpLoot", w9
    b 3f
11: tbz w9, #1, 2f                  ; ESF_PASSIVE
    ldr w9, [x20, #EN_DATA0+8]
    ubfx w9, w9, #5, #1
    PUT byte, "LeftHanded", w9
    b 21f
2:  DEFB "LeftHanded"
21: ldr w9, [x26, #ES_FLAGS]
    tbnz w9, #6, 3f                 ; ESF_BRAIN: a villager's own writer
    DEFB "CanPickUpLoot"
3:  DEFB "FallFlying"
    CSTR x0, "current_impulse_context_reset_grace_time"
    bl Lhas
    cbnz w0, 4f
    PUT int, "current_impulse_context_reset_grace_time", wzr
4:  ldr w9, [x26, #ES_FLAGS]
    tbnz w9, #6, 5f                 ; ESF_BRAIN
    CSTR x0, "Brain"
    bl Lhas
    cbnz w0, 5f
    mov x0, x19
    CSTR x1, "Brain"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "memories"
    bl _nbtw_begin
    mov x0, x19
    bl _nbtw_end
    mov x0, x19
    bl _nbtw_end
5:  ldr w9, [x20, #E_PF]
    tbz w9, #11, 6f                 ; PF_NOAI
    ONE "NoAI"
6:  bl Lput_effects
    bl Lput_equipment
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- attributes (put_attributes, AttributeMap.apply)
; The attributes the game keeps outside the list: AT rows. A live value that is not its type's own is saved
; as the entry's base; an entry that was loaded and still gives the live value stays as it was, with its
; modifiers. All other entries stay as loaded.
.set AT_NAME, 0
.set AT_OFF, 8              ; u32 in EN
.set AT_F64, 12             ; u32 1 = f64, 0 = f32
.set AT_DEF, 16             ; u32 f32 in ET, 0 = the default is 0
.set AT_MIN, 24             ; f64 RangedAttribute's bounds: the exported attributes.json
.set AT_MAX, 32
.set AT_SIZE, 40
.set AT_N, 6
.set AT_HOSTILE, 0x1e       ; rows that only hostile.s's types have
.set AT_BONUS, 5            ; passive.s's animals keep only finalizeSpawn's share of the follow range: this row
                            ; stands for the modifier random_spawn_bonus in the entry follow_range
.set PASSIVE_BONUS, EN_EXTRA+32 ; f64: docs/PARITY-passive.md
.section __TEXT,__cstring,cstring_literals
Lat0: .asciz "minecraft:max_health"
Lat1: .asciz "minecraft:follow_range"
Lat2: .asciz "minecraft:knockback_resistance"
Lat3: .asciz "minecraft:spawn_reinforcements"
Lat4: .asciz "minecraft:attack_damage"
.section __DATA,__const
.p2align 3
.macro ATROW name, off, f64, def, min, max
    .quad \name
    .long \off, \f64, \def, 0
    .double \min, \max
.endm
Lats:                                       ; offsets 560..584: docs/PARITY-hostile.md
    ATROW Lat0, EN_MAXHP, 0, ET_HEALTH, 1, 1024
    ATROW Lat1, EN_EXTRA+0, 1, ET_FOLLOW, 0, 2048
    ATROW Lat2, EN_EXTRA+8, 1, ET_KBRES, -2, 1
    ATROW Lat3, EN_EXTRA+16, 1, 0, 0, 1
    ATROW Lat4, EN_EXTRA+24, 0, ET_ATTACK, 0, 2048
    ATROW Lat1, PASSIVE_BONUS, 1, 0, -2048, 2048
.text
.p2align 2

; Lat_live(x0 EN*, w1 row, x25 ET*) -> d0 the live value, d1 the type's own, x9 the row. Leaf.
Lat_live:
    ADR x9, Lats
    mov w10, #AT_SIZE
    umaddl x9, w1, w10, x9
    movi d1, #0
    ldr w10, [x9, #AT_DEF]
    cbz w10, 1f
    ldr s1, [x25, x10]
    fcvt d1, s1
1:  ldp w10, w11, [x9, #AT_OFF]
    cbz w11, 2f
    ldr d0, [x0, x10]
    ret
2:  ldr s0, [x0, x10]
    fcvt d0, s0
    ret
; Lat_row(x0 name, w1 rows as bits) -> w0 row or -1. The follow range is AT_BONUS's where that is asked for
Lat_row:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str w1, [sp, #40]
    mov x19, x0
    mov w20, #0
1:  ADR x9, Lats
    mov w10, #AT_SIZE
    umaddl x9, w20, w10, x9
    ldr x1, [x9]
    mov x0, x19
    bl _strcmp
    cbz w0, 2f
    add w20, w20, #1
    cmp w20, #AT_N
    b.lo 1b
    mov w20, #-1
2:  ldr w9, [sp, #40]
    tbz w9, #AT_BONUS, 3f
    cmp w20, #1
    mov w9, #AT_BONUS
    csel w20, w9, w20, eq
3:  mov w0, w20
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; Lat_value(x0 const NV *entry, w1 row, x25 ET*) -> d0: AttributeInstance.calculateValue of a saved entry: the
; base, then its modifiers, inside the attribute's bounds. An f32 row comes rounded to f32. For AT_BONUS the
; amount of that one modifier, 0 without it.
Lat_value:
    ENTER 176                       ; [sp] NV list, [sp,#48] NI, [sp,#80] NV modifier, [sp,#128] NV operation
    mov x20, x0
    mov w22, w1
    ADR x9, Lats
    mov w10, #AT_SIZE
    umaddl x23, w22, w10, x9
    movi d0, #0
    ldr w10, [x23, #AT_DEF]
    cbz w10, 1f
    ldr s0, [x25, x10]
    fcvt d0, s0
1:  cmp w22, #AT_BONUS
    b.eq 11f
    CSTR x0, "base"
    bl Lgetf
11: fmov d8, d0
    movi d9, #0                     ; share of the base that is added
    fmov d10, #1.0                  ; product of the last kind
    mov x0, sp
    mov x1, x20
    CSTR x2, "modifiers"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 5f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
2:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 5f
    cmp w0, #TAG_COMPOUND
    b.ne 2b
    add x20, sp, #80
    CSTR x0, "amount"
    movi d0, #0
    bl Lgetf
    fmov d11, d0
    cmp w22, #AT_BONUS
    b.ne 21f
    add x0, sp, #128
    mov x1, x20
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 2b
    add x0, sp, #128
    CSTR x1, "minecraft:random_spawn_bonus"
    bl _nbtr_is
    cbz w0, 2b
    fmov d8, d11
    b 5f
21: add x0, sp, #128
    mov x1, x20
    CSTR x2, "operation"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 2b
    add x0, sp, #128
    CSTR x1, "add_value"
    bl _nbtr_is
    cbz w0, 3f
    fadd d8, d8, d11
    b 2b
3:  add x0, sp, #128
    CSTR x1, "add_multiplied_base"
    bl _nbtr_is
    cbz w0, 4f
    fadd d9, d9, d11
    b 2b
4:  fmov d0, #1.0
    fadd d0, d0, d11
    fmul d10, d10, d0
    b 2b
5:  fmul d0, d8, d9
    fadd d0, d8, d0
    fmul d0, d0, d10
    ldp d1, d2, [x23, #AT_MIN]
    fmaxnm d0, d0, d1
    fminnm d0, d0, d2
    ldr w9, [x23, #AT_F64]
    cbnz w9, 6f
    fcvt s0, d0
    fcvt d0, s0
6:  LEAVE

; Lget_attrs(x19 EN*, x20 NV*, x25 ET*, w0 rows as bits): the live values from the saved list. The last entry of
; an attribute wins.
Lget_attrs:
    ENTER 416                       ; [sp] NV list, [sp,#48] NI, [sp,#80] NV entry, [sp,#128] name
    mov w21, w0
    mov x0, sp
    mov x1, x20
    CSTR x2, "attributes"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    add x20, sp, #80
    CSTR x0, "id"
    add x1, sp, #128
    bl Lgetname
    cbz x0, 1b
    mov w1, w21
    bl Lat_row
    tbnz w0, #31, 1b
    mov w22, w0
    lsr w9, w21, w22
    tbz w9, #0, 1b
    mov x0, x20
    mov w1, w22
    bl Lat_value
    ADR x9, Lats
    mov w10, #AT_SIZE
    umaddl x9, w22, w10, x9
    ldp w10, w11, [x9, #AT_OFF]
    cbz w11, 2f
    str d0, [x19, x10]
    b 1b
2:  fcvt s0, d0
    str s0, [x19, x10]
    b 1b
9:  LEAVE

; Lattr_keeps(x0 const NV *entry, x1 const NV *own, w2 rows, x3 u32 *need, x20 EN*, x25 ET*) -> w0 1 = the loaded
; entry is written again. Not when the species wrote one of its own, or when the live value has changed. A
; kept one takes its row out of need.
Lattr_keeps:
    ENTER 704                       ; [sp] name, [sp,#288] name, [sp,#576] NI, [sp,#608] NV
    mov x19, x0
    mov x21, x1
    mov w22, w2
    mov x23, x3
    mov x24, x20
    mov x20, x19
    CSTR x0, "id"
    mov x1, sp
    bl Lgetname
    cbz x0, 8f
    mov x26, x0
    add x0, sp, #576
    mov x1, x21
    bl _nbtr_iter
1:  add x0, sp, #576
    add x1, sp, #608
    bl _nbtr_next
    cbz w0, 2f
    add x20, sp, #608
    CSTR x0, "id"
    add x1, sp, #288
    bl Lgetname
    cbz x0, 1b
    mov x1, x26
    bl _strcmp
    cbnz w0, 1b
    b 7f
2:  mov x0, x26
    mov w1, w22
    bl Lat_row
    tbnz w0, #31, 8f
    mov w27, w0
    lsr w9, w22, w27
    tbz w9, #0, 8f
    mov x0, x19
    mov w1, w27
    bl Lat_value
    fmov d8, d0
    mov x0, x24
    mov w1, w27
    bl Lat_live
    fcmp d0, d8
    b.ne 7f
    ldr w9, [x23]
    mov w10, #1
    lsl w10, w10, w27
    bic w9, w9, w10
    str w9, [x23]
8:  mov w0, #1
    b 9f
7:  mov w0, #0
9:  LEAVE

; Lput_attrs(x19 NW*, x20 EN*, x25 ET*, x26 ES*, x28 the loaded compound, x21 where the open compound starts): after
; the species' own tags. A list the species wrote is taken out again and its entries come first.
Lput_attrs:
    ENTER 528                       ; [sp] NV own list, [sp,#48] NV loaded list, [sp,#96] NI, [sp,#128] NV, [sp,#176] need
    mov x24, #0                     ; copy of the species' tag
    mov w23, #0                     ; entries
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #48]
    stp xzr, xzr, [sp, #64]
    mov x0, x19
    bl _nbtw_end
    ldp x9, x10, [x19]
    add x10, x9, x10
    add x9, x9, x21
    add x1, sp, #128
    stp x9, x10, [x1, #NV_PTR]
    mov w9, #TAG_COMPOUND
    str w9, [x1, #NV_TYPE]
    mov x0, sp
    CSTR x2, "attributes"
    bl _nbtr_get
    ldr x9, [x19, #NW_LEN]          ; take the end tag back
    sub x9, x9, #1
    str x9, [x19, #NW_LEN]
    cbz w0, 1f
    ldr x22, [sp, #NV_KEY]
    sub x22, x22, #3                ; the whole tag
    ldr x27, [sp, #NV_END]
    sub x0, x27, x22
    bl _rt_alloc
    mov x24, x0
    mov x1, x22
    sub x2, x27, x22
    bl _memcpy
    sub x9, x24, x22
    ldp x10, x11, [sp, #NV_PTR]
    add x10, x10, x9
    add x11, x11, x9
    stp x10, x11, [sp, #NV_PTR]
    ldp x10, x11, [x19]
    add x11, x10, x11
    mov x0, x22
    mov x1, x27
    sub x2, x11, x27
    bl _memmove
    ldr x9, [x19, #NW_LEN]
    sub x10, x27, x22
    sub x9, x9, x10
    str x9, [x19, #NW_LEN]
    ldr w23, [sp, #NV_COUNT]
1:  mov x0, x20                     ; what commands changed speaks before the species
    mov x1, sp
    mov x2, x24
    bl _gc_attr_merge
    mov x24, x0
    cbz x0, 11f
    ldr w23, [sp, #NV_COUNT]
11: ; which rows are not the type's own
    ldr w9, [x26, #ES_FLAGS]
    mov w22, #1
    mov w10, #1|AT_HOSTILE
    tst w9, #ESF_HOSTILE
    csel w22, w10, w22, ne
    tst w9, #ESF_OWN
    csinc w22, w22, wzr, eq         ; health alone
    ldr x9, [x20, #EN_AI]           ; hostile.s sets them up together with the AI: before that they are 0
    cmp x9, #0
    csinc w22, w22, wzr, ne
    ldr w9, [x26, #ES_FLAGS]
    mov w10, #1|1<<AT_BONUS
    mov w11, #ESF_PASSIVE|ESF_ANIMAL
    tst w9, w11
    csel w22, w10, w22, ne
    str wzr, [sp, #176]
    mov w27, #0
2:  lsr w9, w22, w27
    tbz w9, #0, 3f
    mov x0, x20
    mov w1, w27
    bl Lat_live
    fcmp d0, d1
    b.eq 3f
    mov w9, #1
    lsl w9, w9, w27
    ldr w10, [sp, #176]
    orr w10, w10, w9
    str w10, [sp, #176]
3:  add w27, w27, #1
    cmp w27, #AT_N
    b.lo 2b
    ; the species' own entries speak for their rows
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
31: add x0, sp, #96
    add x1, sp, #128
    bl _nbtr_next
    cbz w0, 32f
    str x20, [sp, #184]
    add x20, sp, #128
    CSTR x0, "id"
    add x1, sp, #192
    bl Lgetname
    ldr x20, [sp, #184]
    cbz x0, 31b
    mov w1, w22
    bl Lat_row
    tbnz w0, #31, 31b
    mov w9, #1
    lsl w9, w9, w0
    ldr w10, [sp, #176]
    bic w10, w10, w9
    str w10, [sp, #176]
    b 31b
32: add x0, sp, #48                 ; count what stays of the loaded list
    mov x1, x28
    CSTR x2, "attributes"
    bl _nbtr_get
    mov w27, w0
    cmp w0, #TAG_LIST
    b.ne 4f
    ldr w9, [sp, #48+NV_ELEM]
    cmp w9, #TAG_COMPOUND
    b.eq 41f
4:  stp xzr, xzr, [sp, #48]         ; not a list of compounds: as if it were empty
    stp xzr, xzr, [sp, #64]
41: add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
5:  add x0, sp, #96
    add x1, sp, #128
    bl _nbtr_next
    cbz w0, 6f
    add x0, sp, #128
    mov x1, sp
    mov w2, w22
    add x3, sp, #176
    bl Lattr_keeps
    add w23, w23, w0
    b 5b
6:  ldr w9, [sp, #176]
    fmov s0, w9
    cnt v0.8b, v0.8b
    addv b0, v0.8b
    fmov w9, s0
    add w23, w23, w9
    orr w9, w23, w27                ; an empty list only over a loaded one
    cbz w9, 9f
    mov x0, x19
    CSTR x1, "attributes"
    mov w2, #TAG_COMPOUND
    mov w3, w23
    bl _nbtw_list
    add x0, sp, #96
    mov x1, sp
    bl _nbtr_iter
61: add x0, sp, #96
    add x1, sp, #128
    bl _nbtr_next
    cbz w0, 62f
    add x0, sp, #128
    bl Lcopy_bare
    b 61b
62: add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
7:  add x0, sp, #96
    add x1, sp, #128
    bl _nbtr_next
    cbz w0, 71f
    add x0, sp, #128
    mov x1, sp
    mov w2, w22
    add x3, sp, #180                ; need is settled
    str wzr, [x3]
    bl Lattr_keeps
    cbz w0, 7b
    add x0, sp, #128
    bl Lcopy_bare
    b 7b
71: mov w27, #0
72: ldr w9, [sp, #176]
    lsr w9, w9, w27
    tbz w9, #0, 73f
    mov x0, x20
    mov w1, w27
    bl Lat_live
    fmov d8, d0
    ldr x2, [x9, #AT_NAME]
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    cmp w27, #AT_BONUS
    b.ne 721f
    ldr s0, [x25, #ET_FOLLOW]       ; finalize.rs mob_spawn: a share of the base that is added to it
    fcvt d0, s0
    PUTD "base", d0
    mov x0, x19
    CSTR x1, "modifiers"
    mov w2, #TAG_COMPOUND
    mov w3, #1
    bl _nbtw_list
    mov x0, x19
    CSTR x1, "id"
    CSTR x2, "minecraft:random_spawn_bonus"
    bl _nbtw_string
    PUTD "amount", d8
    mov x0, x19
    CSTR x1, "operation"
    CSTR x2, "add_multiplied_base"
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
    b 722f
721:
    PUTD "base", d8
722:
    mov x0, x19
    bl _nbtw_end
73: add w27, w27, #1
    cmp w27, #AT_N
    b.lo 72b
9:  mov x0, x24
    bl _free
    LEAVE

; Lput_effects: effects_nbt. The weaker effect hidden under a stronger one is not modelled.
Lput_effects:
    ENTER 16
    ldr w21, [x20, #E_NEFF]
    cbz w21, 9f
    mov w0, #SEC_EFFECTS
    mov x1, sp
    bl _pack_sec
    mov x23, x0
    mov x0, x19
    CSTR x1, "active_effects"
    mov w2, #TAG_COMPOUND
    mov w3, w21
    bl _nbtw_list
    add x22, x20, #E_EFF
1:  ldr w9, [x22, #EI_ID]
    add x9, x23, x9, lsl #4         ; EF_SIZE
    ldr w0, [x9, #EF_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    ldr w9, [x22, #EI_AMP]
    cbz w9, 2f                      ; the codec leaves out its default
    PUT byte, "amplifier", w9
2:  ldr w9, [x22, #EI_DUR]
    PUT int, "duration", w9
    ldr w24, [x22, #EI_FLAGS]
    tbz w24, #0, 3f
    ONE "ambient"
3:  tbnz w24, #1, 4f
    PUT byte, "show_particles", wzr
4:  ubfx w9, w24, #2, #1
    PUT byte, "show_icon", w9
    mov x0, x19
    bl _nbtw_end
    add x22, x22, #EI_SIZE
    subs w21, w21, #1
    b.ne 1b
9:  LEAVE

; Lput_equipment: the six slots, then what the loaded compound has in slots that are not live here (body,
; saddle) or of items this game does not know
Lput_equipment:
    ENTER 448                       ; [sp] NV equipment, [sp,#48] NI, [sp,#80] NV, [sp,#128] name
    ldr x21, [x19, #NW_LEN]
    mov w22, #0                     ; stacks written
    mov x0, x19
    CSTR x1, "equipment"
    bl _nbtw_begin
    mov x0, x20
    ADR x1, Lslots
    bl _mount_slots
    mov x23, x0
    mov w27, w1                     ; it can have a saddle
    add x24, x20, #EN_EQUIP
    mov w25, #0
1:  ldp w9, w10, [x24]
    cbz w9, 2f
    cmp w10, #0
    b.le 2f
    ldr x9, [x23, w25, uxtw #3]
    stp x9, xzr, [sp, #128]
    mov x0, x19
    add x1, sp, #128
    mov x2, x24
    bl _item_nbt_write
    add w22, w22, #1
2:  add x24, x24, #SK_SIZE
    add w25, w25, #1
    cmp w25, #6
    b.lo 1b
    cbz w27, 21f
    mov x0, x20
    mov w1, #0
    bl _mount_saddle
    cbz x0, 21f
    ldp w9, w10, [x0]
    cbz w9, 21f
    cmp w10, #0
    b.le 21f
    mov x2, x0
    mov x0, x19
    CSTR x1, "saddle"
    bl _item_nbt_write
    add w22, w22, #1
21: mov x0, sp
    mov x1, x28
    CSTR x2, "equipment"
    bl _nbtr_get
    cbz w0, 7f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
3:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 7f
    cmp w0, #TAG_COMPOUND
    b.ne 3b
    ldr w2, [sp, #80+NV_KEYLEN]
    cmp w2, #8
    b.hi 6f
    str xzr, [sp, #128]
    add x0, sp, #128
    ldr x1, [sp, #80+NV_KEY]
    bl _memcpy
    ldr x9, [sp, #128]
    cbz w27, 31f
    MOV64 x10, 0x656c64646173       ; "saddle"
    cmp x9, x10
    b.eq 3b
31: mov w25, #0
4:  ldr x10, [x23, w25, uxtw #3]
    cmp x9, x10
    b.eq 5f
    add w25, w25, #1
    cmp w25, #6
    b.lo 4b
    b 6f
5:  add x24, x20, #EN_EQUIP
    add x24, x24, x25, lsl #5
    ldp w9, w10, [x24]
    cbz w9, 51f
    cmp w10, #0
    b.gt 3b
51: mov x26, x20
    add x20, sp, #80
    CSTR x0, "id"
    add x1, sp, #128
    bl Lgetname
    mov x20, x26
    cbz x0, 3b
    bl _item_find
    tbz w0, #31, 3b                 ; it knew that item, and used it up or lost it
6:  add x0, sp, #80
    bl Lcopy
    add w22, w22, #1
    b 3b
7:  cbnz w22, 8f
    str x21, [x19, #NW_LEN]         ; nothing: no tag at all
    b 9f
8:  mov x0, x19
    bl _nbtw_end
9:  LEAVE

; ---------------------------------------------------------------- one entity from NBT

; Lget_entity(x0 LVL*, x1 const NV *compound, x2 EN **live, x3 count, w4 1 = may appear) -> w0 1 it is in
; the level now, 0 keep the compound, 2 an entity with its UUID is in the level already
; [sp] f64[3] position, [sp,#24] f64[3] motion, [sp,#48] f64[2] rotation, [sp,#64] uuid, [sp,#80] has one,
; [sp,#96] name
Lget_entity:
    ENTER 400
    stp x2, x3, [sp, #384]
    mov x21, x0
    mov x20, x1
    mov x22, x2
    mov x23, x3
    mov w24, w4
    CSTR x0, "UUID"
    bl Lgetid
    str w0, [sp, #80]
    cbz w0, 3f
    stp x1, x2, [sp, #64]
1:  cbz x23, 3f
    ldr x9, [x22], #8
    sub x23, x23, #1
    ldp x10, x11, [x9, #EN_UUID]
    cmp x10, x1
    ccmp x11, x2, #0, eq
    b.ne 1b
    mov w0, #2
    b 9f
3:  cbz w24, 8f
    CSTR x0, "id"
    add x1, sp, #96
    bl Lgetname
    cbz x0, 8f
    bl _ent_find
    tbnz w0, #31, 8f
    mov w24, w0
    bl Letype
    mov x25, x9
    mov x26, x10
    ldr w9, [x26, #ES_FLAGS]
    tst w9, #ESF_RAW
    b.ne 8f
    tst w9, #ESF_KNOWN
    b.ne 4f
    ldr w9, [x25, #ET_HEALTH]
    cbz w9, 8f                      ; a thing nobody has code for would only fall
4:  CSTR x0, "Pos"
    mov x1, sp
    mov w2, #3
    bl Lgetv
    ADR x9, rider_at
    ldr x10, [x9]
    str xzr, [x9]
    cbnz w0, 41f
    cbz x10, 8f                     ; a passenger sits down anyway
    ldp d0, d1, [x10]
    ldr d2, [x10, #16]
    stp d0, d1, [sp]
    str d2, [sp, #16]
41:
    ldp d0, d1, [sp]                ; clamp_loaded_position
    ldr d2, [sp, #16]
    fcmp d0, d0
    b.vs 8f
    fcmp d1, d1
    b.vs 8f
    fcmp d2, d2
    b.vs 8f
    MOV32 w9, 30000512
    scvtf d3, w9
    fneg d4, d3
    fminnm d0, d0, d3
    fmaxnm d0, d0, d4
    fminnm d2, d2, d3
    fmaxnm d2, d2, d4
    MOV32 w9, 20000000
    scvtf d3, w9
    fneg d4, d3
    fminnm d1, d1, d3
    fmaxnm d1, d1, d4
    mov x0, x21
    mov w1, w24
    bl _ent_spawn
    cbz x0, 8f
    mov x19, x0
    ldr w9, [sp, #80]
    cbz w9, 5f
    ldp x9, x10, [sp, #64]
    stp x9, x10, [x19, #EN_UUID]

    ; Entity.load
5:  CSTR x0, "Motion"
    add x1, sp, #24
    mov w2, #3
    bl Lgetv
    add x9, sp, #24
    add x10, x19, #EN_VEL
    fmov d1, #10.0
    movi d2, #0
    mov w11, #3
6:  ldr d0, [x9], #8                ; loaded_motion: faster than 10 blocks a tick is 0
    fabs d3, d0
    fcmp d3, d1
    fcsel d0, d2, d0, gt
    fcmp d0, d0
    fcsel d0, d2, d0, vs
    str d0, [x10], #8
    subs w11, w11, #1
    b.ne 6b
    CSTR x0, "Rotation"             ; loaded_rotation
    add x1, sp, #48
    mov w2, #2
    bl Lgetv
    ldp d0, d1, [sp, #48]
    fcvt s8, d0
    fcvt s9, d1
    fmov s0, s8
    bl Lmod360
    fmov s8, s0
    fmov s0, s9
    bl Lmod360
    MOV32 w9, 0x42b40000            ; 90
    fmov s1, w9
    fneg s2, s1
    fminnm s0, s0, s1
    fmaxnm s0, s0, s2
    stp s8, s0, [x19, #EN_YAW]
    stp s8, s8, [x19, #EN_HEADYAW]
    stp s8, s0, [x19, #EN_PYAW]
    stp s8, s8, [x19, #EN_PHEADYAW]
    CSTR x0, "fall_distance"
    movi d0, #0
    bl Lgetf
    str d0, [x19, #EN_FALL]
    GETI "Fire"
    sxth w0, w0
    str w0, [x19, #EN_FIRE]
    GETI "Air", 300
    str w0, [x19, #EN_AIR]
    GETI "TicksFrozen"
    str w0, [x19, #E_FROZEN]
    GETI "PortalCooldown"
    str w0, [x19, #E_PCOOL]
.macro FLAGIN key, off, bit
    GETB "\key"
    ldr w9, [x19, #\off]
    bic w9, w9, #1<<\bit
    orr w9, w9, w0, lsl #\bit
    str w9, [x19, #\off]
.endm
    FLAGIN "OnGround", EN_FLAGS, 1
    FLAGIN "NoGravity", EN_FLAGS, 6
    FLAGIN "Glowing", EN_FLAGS, 14
    FLAGIN "Invulnerable", E_PF, 10
    FLAGIN "Silent", E_PF, 15
    ldr w9, [x25, #ET_HEALTH]
    cbz w9, 7f
    bl Lget_living
7:  ldr x9, [x26, #ES_READ]
    cbz x9, 72f
    mov x0, x19
    mov x1, x20
    blr x9
    ldr w9, [x26, #ES_FLAGS]
    tbz w9, #2, 72f                 ; ESF_CHECKED
    cbnz w0, 72f
    mov x0, x19                     ; it could not make sense of it
    bl Lunown
    mov x0, x19
    bl _ent_forget
    b 8f
72: ldr w22, [x26, #ES_FLAGS]       ; Mob's flags that live in the species' own state
    tbz w22, #0, 73f
    FLAGIN "LeftHanded", EN_DATA0+8, 2
    FLAGIN "CanPickUpLoot", EN_DATA0+8, 4
    add x9, x19, #EN_EXTRA          ; ESF_OWN: these 32 bytes are lent for a moment
    ldp x10, x11, [x9]
    ldp x12, x13, [x9, #16]
    stp x10, x11, [sp, #-32]!
    stp x12, x13, [sp, #16]
    tbz w22, #7, 721f
    ldp s0, s1, [x25, #ET_ATTACK]   ; attack, follow range
    fcvt d1, s1
    ldr s2, [x25, #ET_KBRES]
    fcvt d2, s2
    stp d1, d2, [x9]
721: mov w0, #AT_HOSTILE            ; after the read function, which starts from the type's own values
    bl Lget_attrs
    add x9, x19, #EN_EXTRA
    ldp d0, d1, [x9]                ; follow range, knockback resistance: who uses them has copies
    ldp x10, x11, [sp], #16
    ldp x12, x13, [sp], #16
    tbz w22, #7, 722f
    stp x10, x11, [x9]
    stp x12, x13, [x9, #16]
722: fcvt s1, d1
    str s1, [x19, #E_KBRES]
    ldr x9, [x19, #EN_AI]
    cbz x9, 73f
    str d0, [x9, #AI_FOLLOW]
    bl Lfollows
73: tbz w22, #5, 731f
    FLAGIN "LeftHanded", EN_DATA0+36, 1
    FLAGIN "CanPickUpLoot", EN_DATA0+36, 18
    b 732f
731: tbz w22, #1, 74f
    FLAGIN "LeftHanded", EN_DATA0+8, 5
732:
    mov w0, #1<<AT_BONUS
    bl Lget_attrs
    ldr x9, [x19, #EN_AI]
    cbz x9, 74f
    ldr x10, [x19, #EN_EXTRA]       ; the whole follow range, by way of the row hostile.s's types use
    str x10, [sp, #-16]!
    ldr d0, [x9, #AI_FOLLOW]
    str d0, [x19, #EN_EXTRA]
    mov w0, #1<<1
    bl Lget_attrs
    ldr d0, [x19, #EN_EXTRA]
    ldr x10, [sp], #16
    str x10, [x19, #EN_EXTRA]
    ldr x9, [x19, #EN_AI]
    str d0, [x9, #AI_FOLLOW]
    bl Lfollows
74: mov x0, x19
    mov x1, x20
    bl Lraw_put
    mov x0, x19
    mov x1, x20
    bl _gc_tags_read
    cbz w0, 75f
    mov x0, x19                     ; they are gamecmd.s's now
    CSTR x1, "Tags"
    bl _entsave_untag
75: mov x0, x19
    mov x1, x20
    bl _lead_read
    mov x0, x19
    mov x1, x20
    bl _gc_attr_load
    bl Lfinish
    mov x0, x19
    ldp x1, x2, [sp, #384]
    bl Lget_riders
    ADR x9, got_ent
    str x19, [x9]
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; Lfinish(x19 EN*): what the generator placed with "horizon:finalize" becomes a whole mob now, once (object_memory.rs
; load_mob_transferred: Mob.finalizeSpawn with STRUCTURE), and the key goes. In a /summon it only goes (finalize_marker_tests.rs)
Lfinish:
    ENTER NV_SIZE
    mov x0, x19
    CSTR x1, "horizon:finalize"
    mov x2, sp
    bl _entsave_nbt
    cbz w0, Lfinish_end
    mov x0, x19
    CSTR x1, "horizon:finalize"
    bl _entsave_untag
    ADR x9, no_finish
    ldr w9, [x9]
    cbnz w9, Lfinish_end
    GOT x9, _spawn_finalize_fn
    ldr x9, [x9]
    cbz x9, Lfinish_end
    mov x0, x19
    ldr x1, [x19, #EN_LEVEL]
    mov w2, #6                      ; STRUCTURE, horizon-mod-vocab/src/world/types.rs SpawnReason
    mov x3, #0
    blr x9
Lfinish_end:
    LEAVE

; _entsave_hostile(const EN*) -> w0 1 = hostile.s runs this type, so its fields from EN_EXTRA on are those of its attributes.
; 0 for those with ESF_OWN
FN _entsave_hostile
    ldr w9, [x0, #EN_TYPE]
    ADR x10, types
    ldr x10, [x10]
    mov w0, #0
    cbz x10, 1f
    add x10, x10, x9, lsl #ES_SHIFT
    ldr w9, [x10, #ES_FLAGS]
    and w0, w9, #ESF_HOSTILE
    bic w0, w0, w9, lsr #7
1:  ret

; _entsave_state(const NV *compound, cstr key) -> w0 the block state named there, a string or {id, properties}; -1 none or unknown
FN _entsave_state
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov x20, x0
    mov x0, x1
    bl Lget_state
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lget_riders(x0 EN*, x1 EN**, x2 n as for Lget_entity): the "Passengers" of its compound come into the level and sit on it.
; What cannot be made stays in the compound
Lget_riders:
    ENTER NV_SIZE*2+NI_SIZE
    mov x19, x0
    mov x22, x1
    mov x23, x2
    ADR x9, _entsave_inside_fn
    ldr x26, [x9, #16]
    cbz x26, 9f
    mov w24, #0                     ; that many could not be made
1:  mov x0, x19
    CSTR x1, "Passengers"
    mov x2, sp
    bl _entsave_nbt
    cmp w0, #TAG_LIST
    b.ne 9f
    ldp w9, w10, [sp, #NV_COUNT]
    cmp w10, #TAG_COMPOUND
    b.ne 9f
    cmp w24, w9
    b.ge 9f
    add x0, sp, #NV_SIZE*2
    mov x1, sp
    bl _nbtr_iter
    mov w25, w24
2:  add x0, sp, #NV_SIZE*2
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    cbz w0, 9f
    cbz w25, 3f
    sub w25, w25, #1
    b 2b
3:  ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #NV_SIZE
    mov x2, x22
    mov x3, x23
    mov w4, #1
    add x9, x19, #EN_POS
    ADR x10, rider_at
    str x9, [x10]
    bl Lget_entity
    ADR x10, rider_at
    str xzr, [x10]
    cbz w0, 5f
    cmp w0, #1
    b.ne 4f                         ; it is in the level already: once is enough
    ADR x9, got_ent
    ldr x1, [x9]
    mov x0, x19
    blr x26
4:  ldr x9, [sp, #NV_PTR]
    ldr w10, [x9, #-4]
    rev w10, w10
    sub w10, w10, #1
    rev w10, w10
    str w10, [x9, #-4]
    mov x0, x19
    ldp x1, x2, [sp, #NV_SIZE+NV_PTR]
    bl Lraw_cut
    b 1b
5:  add w24, w24, #1
    b 1b
9:  LEAVE

; _entsave_summon(LVL*, const NV *compound with id and Pos) -> x0 EN*, the entity as if it were read from a chunk; 0 it
; cannot be made, -1 an entity with its UUID is in the level. For /summon. Main thread.
FN _entsave_summon
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x9, owners
    str xzr, [x9, #8]
    bl Lsweep
    mov x0, x19
    mov w1, #C_ALL
    bl Lcollect
    mov x2, x0
    mov x3, x1
    mov x0, x19
    mov x1, x20
    mov w4, #1
    ADR x9, no_finish
    str w4, [x9]
    bl Lget_entity
    ADR x9, no_finish
    str wzr, [x9]
    cmp w0, #1
    b.eq 1f
    csetm x0, hi
    b 9f
1:  mov x0, x19
    bl Lfind_owners
    ADR x9, got_ent
    ldr x0, [x9]
9:  LEAVE

; Lfollows(x19 EN*): its follow range is another one now
Lfollows:
    ADR x9, _entsave_follow_fn
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x19
    br x9
1:  ret

; Lmod360(s0) -> s0: s0 % 360, 0 for what is no finite number
Lmod360:
    fmov w9, s0
    ubfx w9, w9, #23, #8
    cmp w9, #255
    b.eq 1f
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    b _fmodf
1:  movi d0, #0
    ret

; Lunown(x0 EN*): forgets the owner, and the target of a bullet, that were to be found for it
Lunown:
    ADR x9, owners
    ldp x10, x11, [x9]
2:  cbz x11, 1f
    sub x11, x11, #1
    add x12, x11, x11, lsl #1
    ldr x12, [x10, x12, lsl #3]
    and x12, x12, #~1               ; Lget_target's mark
    cmp x12, x0
    b.ne 1f
    str x11, [x9, #8]
    b 2b
1:  ret

; Lget_living: LivingEntity's and Mob's own tags. x19 EN, x20 NV, x25 ET
Lget_living:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #1                      ; the highest health
    bl Lget_attrs
    ldr s0, [x19, #EN_MAXHP]
    fcvt d0, s0
    CSTR x0, "Health"
    bl Lgetf
    fcvt s0, d0
    ldr s1, [x19, #EN_MAXHP]
    fminnm s0, s0, s1
    str s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.hi 1f
    ldr w9, [x19, #E_PF]            ; it died before the save: its loot has fallen already
    orr w9, w9, #PF_DEAD
    str w9, [x19, #E_PF]
    ldr w9, [x19, #EN_FLAGS]        ; and it goes on dying
    bic w9, w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
1:  CSTR x0, "AbsorptionAmount"
    movi d0, #0
    bl Lgetf
    fcvt s0, d0
    str s0, [x19, #EN_ABSORB]
    GETI "HurtTime"
    sxth w0, w0
    str w0, [x19, #EN_HURTTIME]
    GETI "DeathTime"
    sxth w0, w0
    str w0, [x19, #EN_DEATHTIME]
    FLAGIN "PersistenceRequired", EN_FLAGS, 9
    FLAGIN "NoAI", E_PF, 11
    bl Lget_effects
    bl Lget_equipment
    ldp x29, x30, [sp], #16
    ret

; Lget_effects: read_stored_effect. The last entry of an effect wins; at most E_MAXEFF.
Lget_effects:
    ENTER 416                       ; [sp] NV list, [sp,#48] NI, [sp,#80] NV, [sp,#128] name
    mov x0, sp
    mov x1, x20
    CSTR x2, "active_effects"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
    add x20, sp, #80
1:  add x0, sp, #48
    mov x1, x20
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    CSTR x0, "id"
    add x1, sp, #128
    bl Lgetname
    cbz x0, 1b
    bl _eff_find
    tbnz w0, #31, 1b
    mov w21, w0
    ldr w9, [x19, #E_NEFF]
    add x22, x19, #E_EFF
    mov w10, #0
2:  cmp w10, w9
    b.hs 3f
    ldr w11, [x22]
    cmp w11, w21
    b.eq 4f
    add x22, x22, #EI_SIZE
    add w10, w10, #1
    b 2b
3:  cmp w9, #E_MAXEFF
    b.hs 1b
    add w9, w9, #1
    str w9, [x19, #E_NEFF]
4:  str w21, [x22, #EI_ID]
    GETI "amplifier"
    and w0, w0, #0xff
    str w0, [x22, #EI_AMP]
    GETI "duration"
    str w0, [x22, #EI_DUR]
    GETB "ambient"
    mov w23, w0
    GETI "show_particles", 1
    cmp w0, #0
    cset w0, ne
    orr w23, w23, w0, lsl #1
    mov w1, w0                      ; the icon follows the particles
    CSTR x0, "show_icon"
    bl Lgeti
    cmp w0, #0
    cset w0, ne
    orr w23, w23, w0, lsl #2
    str w23, [x22, #EI_FLAGS]
    b 1b
9:  LEAVE

; Lget_equipment
Lget_equipment:
    ENTER 112                       ; [sp] NV equipment, [sp,#48] NV, [sp,#96] key
    mov x0, sp
    mov x1, x20
    CSTR x2, "equipment"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    mov x0, x19
    ADR x1, Lslots
    bl _mount_slots
    mov x23, x0
    cbz w1, 11f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "saddle"
    bl _nbtr_get
    cbz w0, 11f
    mov x0, x19
    mov w1, #1
    bl _mount_saddle
    cbz x0, 11f
    add x1, sp, #48
    bl _item_nbt_read
11: add x24, x19, #EN_EQUIP
    mov w25, #0
1:  ldr x9, [x23, w25, uxtw #3]
    stp x9, xzr, [sp, #96]
    add x0, sp, #48
    mov x1, sp
    add x2, sp, #96
    bl _nbtr_get
    cbz w0, 2f
    mov x0, x24
    add x1, sp, #48
    bl _item_nbt_read
2:  add x24, x24, #SK_SIZE
    add w25, w25, #1
    cmp w25, #6
    b.lo 1b
9:  LEAVE

; ---------------------------------------------------------------- chunks

; _entsave_file(x0 buf of 1024, x1 LVL*, w2 SP_*, x3 format of the name with two %d, w4, w5) -> 0, or -1 when the level is
; not open. Any thread, while it is.
FN _entsave_file
    ENTER 64
    mov x19, x0
    mov w20, w2
    OPEN_LVL x9
    ldr x9, [x9]
    cmp x9, x1
    b.ne 8f
    sxtw x9, w4
    sxtw x10, w5
    mov x2, x3
    stp x9, x10, [sp, #-16]!
    add x0, sp, #16
    mov x1, #64
    bl _snprintf
    add sp, sp, #16
    mov x0, x19
    mov x1, #PATH_CAP
    mov w2, w20
    mov x3, sp
    bl _save_path
    asr x0, x0, #63
    b 9f
8:  mov w0, #-1
9:  LEAVE

; Lpath(x0 buf of PATH_CAP, x1 LVL*, w2 cx, w3 cz) -> w0 slot in the header, or -1 without a folder
Lpath:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    and w10, w2, #31
    and w11, w3, #31
    orr w10, w10, w11, lsl #5
    str w10, [sp, #16]
    asr w4, w2, #5
    asr w5, w3, #5
    mov w2, #SP_ENTITIES
    CSTR x3, "r.%d.%d.mca"
    bl _entsave_file
    ldr w9, [sp, #16]
    cmp w0, #0
    csel w0, w9, w0, eq
    ldp x29, x30, [sp], #32
    ret

; _entsave_player(const u8 ids[2][16]): the player's UUID, big-endian, then the one the same name has without an account
; (_save_owner_ids). What belongs to the second is given to the first as chunks load. When a world opens, before _entsave_load.
FN _entsave_player
    ldp x9, x10, [x0]
    ldp x11, x12, [x0, #16]
    ADR x13, moved_to
    stp x9, x10, [x13]
    ADR x13, moved_from
    stp x11, x12, [x13]
    rev x9, x9
    rev x10, x10
    ADR x13, _entsave_player_uuid
    stp x9, x10, [x13]
    ret

; Lmigrate(x0 const NV*): entity_nbt.rs migrate_player_uuid: every array of four ints equal to moved_from, however deep,
; becomes moved_to. In place: the loaded bytes, so what stays NBT changes too.
Lmigrate:
    ENTER NI_SIZE+NV_SIZE
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_INTS
    b.ne 1f
    ldr w9, [x0, #NV_COUNT]
    cmp w9, #4
    b.ne 9f
    ldr x0, [x0, #NV_PTR]
    ldp x9, x10, [x0]
    ADR x11, moved_from
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 9f
    ADR x11, moved_to
    ldp x11, x12, [x11]
    stp x11, x12, [x0]
    b 9f
1:  mov x1, x0
    mov x0, sp
    bl _nbtr_iter                   ; nothing for what is no list or compound
2:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_LIST               ; lists, compounds and int arrays
    b.lo 2b
    cmp w0, #TAG_INTS
    b.hi 2b
    add x0, sp, #NI_SIZE
    bl Lmigrate
    b 2b
9:  LEAVE

; Lqueued(x0 LVL*, w1 cx, w2 cz, x3 u64 out[2]) -> w0 1 and a malloc'd copy of the newest record of this chunk that is
; still to be written {NBT, length}, or {0, 0} if it is to be erased; 0 if none is.
Lqueued:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    bl _dim_here
    mov w24, w0
    ADR x0, q_lock
    bl _pthread_mutex_lock
    mov x23, #0
    ADR x9, queue
    ldr x9, [x9]
1:  cbz x9, 2f
    ldr x10, [x9, #JB_LVL]
    ldp w11, w12, [x9, #JB_X]
    ldr w13, [x9, #JB_SLOT]
    ldr w14, [x9, #JB_LDIM]
    cmp x10, x19
    ccmp w11, w20, #0, eq
    ccmp w12, w21, #0, eq
    ccmp w14, w24, #0, eq
    b.ne 11f
    cmp w13, #SIDE                  ; its numbers are those of a region
    csel x23, x23, x9, hs
11: ldr x9, [x9]
    b 1b
2:  cbz x23, 3f
    stp xzr, xzr, [x22]
    ldr x0, [x23, #JB_DATA]
    cbz x0, 3f
    ldr x0, [x23, #JB_LEN]
    str x0, [x22, #8]
    bl _rt_alloc
    str x0, [x22]
    ldp x1, x2, [x23, #JB_DATA]
    bl _memcpy
3:  ADR x0, q_lock
    bl _pthread_mutex_unlock
    cmp x23, #0
    cset w0, ne
    LEAVE

; Lread_chunk(x0 CS*, w1 1 = make the entities appear) -> w0 how many did, -1 the record is damaged, -2 it
; could not be read. Then nothing will be written over it (CSF_REFUSED).
Lread_chunk:
    ENTER 192+PATH_CAP              ; [sp] record, [sp,#16] NV root, [sp,#64] NV list, [sp,#112] NI, [sp,#144] NV, [sp,#192] path
    mov x19, x0
    mov w24, w1
    mov x21, #0                     ; the NBT
    mov w23, #-2
    ldr x0, [x19, #CS_LVL]
    ldp w1, w2, [x19, #CS_X]
    mov x3, sp
    bl Lqueued
    cbz w0, 1f
    ldr x21, [sp]
    mov w23, #0
    cbz x21, 9f
    mov w23, #-1
    b 2f
1:  add x0, sp, #192
    ldr x1, [x19, #CS_LVL]
    ldp w2, w3, [x19, #CS_X]
    bl Lpath
    tbnz w0, #31, 8f
    mov w20, w0
    ADR x0, io_lock
    bl _pthread_mutex_lock
    add x0, sp, #192
    mov w1, w20
    mov x2, sp
    bl Lread_record
    mov w23, w0
    ADR x0, io_lock
    bl _pthread_mutex_unlock
    cmp w23, #0
    b.eq 9f
    b.lt 8f
    ldr x21, [sp]
    cmp w23, #1
    mov w23, #-1
    b.eq 2f
    mov x0, x21
    ldr x1, [sp, #8]
    add x2, sp, #8
    mov x3, #MAX_NBT
    bl _nbt_inflate
    mov x22, x0
    mov x0, x21
    bl _free
    mov x21, x22
    cbz x21, 8f
2:  add x0, sp, #16
    mov x1, x21
    ldr x2, [sp, #8]
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #64
    add x1, sp, #16
    CSTR x2, "Entities"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 8f
    ldr w9, [x19, #CS_FLAGS]
    orr w9, w9, #CSF_DISK
    str w9, [x19, #CS_FLAGS]
    mov w23, #0
    ldr w9, [sp, #64+NV_COUNT]
    cbz w9, 9f
    ldr w9, [sp, #64+NV_ELEM]
    cmp w9, #TAG_COMPOUND
    b.ne 7f
    ADR x9, moved_from
    ldp x10, x11, [x9]
    ADR x9, moved_to
    ldp x12, x13, [x9]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    b.eq 25f
    add x0, sp, #64
    bl Lmigrate
25: ADR x9, owners
    str xzr, [x9, #8]
    bl Lsweep
    ldr x0, [x19, #CS_LVL]
    mov w1, #C_ALL
    bl Lcollect
    mov x25, x0
    mov x26, x1
    add x0, sp, #112
    add x1, sp, #64
    bl _nbtr_iter
3:  add x0, sp, #112
    add x1, sp, #144
    bl _nbtr_next
    cbz w0, 5f
    ldr x0, [x19, #CS_LVL]
    add x1, sp, #144
    mov x2, x25
    mov x3, x26
    mov w4, w24
    bl Lget_entity
    cmp w0, #1
    b.hi 3b
    b.eq 4f
    mov x0, x19
    add x1, sp, #144
    bl Lkeep
    b 3b
4:  add w23, w23, #1
    b 3b
5:  ldr x0, [x19, #CS_LVL]
    bl Lfind_owners
    b 9f
7:  mov w23, #-1
8:  ldr w9, [x19, #CS_FLAGS]
    orr w9, w9, #CSF_REFUSED
    str w9, [x19, #CS_FLAGS]
    ADR x9, told
    ldr w10, [x9]
    cbnz w10, 9f
    mov w10, #1
    str w10, [x9]
    CSTR x0, "entsave: some saved entities cannot be read. They are left as they are, and entities there are not saved\n"
    bl _rt_log
9:  mov x0, x21
    bl _free
    mov w0, w23
    LEAVE

; Lfind_owners(x0 LVL*): EN_OWNER of everything Lget_owner noted. An owner that is not in the level stays
; in the loaded compound.
Lfind_owners:
    ENTER
    ADR x19, owners
    ldr x9, [x19, #8]
    cbz x9, 9f
    mov w1, #C_ALL
    bl Lcollect
    ldp x20, x21, [x19]
1:  cbz x21, 9f
    ldp x9, x10, [x20]
    ldr x11, [x20, #16]
    mov x12, x0
    mov x13, x1
2:  cbz x13, 3f
    ldr x14, [x12], #8
    sub x13, x13, #1
    ldp x15, x16, [x14, #EN_UUID]
    cmp x15, x10
    ccmp x16, x11, #0, eq
    b.ne 2b
    ldr w14, [x14, #EN_ID]
    tbz x9, #0, 21f                 ; Lget_target's mark
    and x9, x9, #~1
    str w14, [x9, #PB_TARGET]
    b 3f
21: str w14, [x9, #EN_OWNER]
3:  add x20, x20, #24
    sub x21, x21, #1
    b 1b
9:  LEAVE

; _entsave_load(LVL*, w1 cx, w2 cz) -> how many entities appeared, -1 the record is damaged, -2 it could
; not be read (nothing will be written over either). Once per chunk, when its blocks are there. A chunk
; that is loaded already gives 0.
FN _entsave_load
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl Lstate
    cbnz x0, 8f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    bl Lstate_new
    mov w9, #CSF_LOADED
    str w9, [x0, #CS_FLAGS]
    mov w1, #1
    bl Lread_chunk
    b 9f
8:  mov w0, #0
9:  LEAVE

; _entsave_born(LVL*, w1 cx, w2 cz, const NV *list of compounds) -> how many appeared, -1 when the chunk's own are not loaded.
; Entities a new chunk comes with, from the generator: they join those of the chunk. What this game does not know is kept.
FN _entsave_born
    ENTER NI_SIZE+NV_SIZE
    mov x19, x0
    mov x20, x3
    mov w23, #0
    bl Lstate
    mov x21, x0
    cbz x0, 8f
    ldr w9, [x0, #CS_FLAGS]
    tbz w9, #0, 8f                  ; CSF_LOADED
    ADR x9, owners
    str xzr, [x9, #8]
    bl Lsweep
    mov x0, x19
    mov w1, #C_ALL
    bl Lcollect
    mov x25, x0
    mov x26, x1
    mov x0, sp
    mov x1, x20
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 5f
    cmp w0, #TAG_COMPOUND
    b.ne 1b
    mov x0, x19
    add x1, sp, #NI_SIZE
    mov x2, x25
    mov x3, x26
    mov w4, #1
    bl Lget_entity
    cmp w0, #1
    b.hi 1b
    b.eq 2f
    mov x0, x21
    add x1, sp, #NI_SIZE
    bl Lkeep
    b 1b
2:  add w23, w23, #1
    b 1b
5:  mov x0, x19
    bl Lfind_owners
    mov w0, w23
    b 9f
8:  mov w0, #-1
9:  LEAVE

; _entsave_kept(LVL*, w1 cx, w2 cz) -> how many entities of the chunk wait as NBT
FN _entsave_kept
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lstate
    cbz x0, 1f
    ldr w0, [x0, #CS_COUNT]
1:  ldp x29, x30, [sp], #16
    ret

; Lqueue(x0 LVL*, w1 cx, w2 cz, x3 {u64, EN*}[], x4 n) -> 0, or -1 when the chunk may not be written. Makes
; the record of the chunk and puts it in the queue, unless it is what was written last.
Lqueue:
    ENTER 32                        ; [sp] NW
    mov x27, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov x23, x4
    mov x19, sp
    mov w25, #0                     ; the state is only for this call
    bl Lstate
    mov x24, x0
    cbnz x0, 1f
    cbz x23, 7f                     ; nothing here and nothing known of it
    ; Entities went into a chunk whose own were never loaded: those join as they are on disk.
    mov w25, #1
    mov x0, x27
    mov w1, w20
    mov w2, w21
    bl Lstate_new
    mov x24, x0
    mov w1, #0
    bl Lread_chunk
1:  ldr w9, [x24, #CS_FLAGS]
    tst w9, #CSF_REFUSED
    b.ne 6f
    ldr w26, [x24, #CS_COUNT]
    adds w26, w26, w23
    b.ne 2f
    tst w9, #CSF_DISK
    b.eq 7f
    mov x0, #0                      ; the last one left: the record goes
    mov x1, #0
    bl Lpush
    cbnz w0, 6f
    ldr w9, [x24, #CS_FLAGS]
    bic w9, w9, #CSF_DISK
    str w9, [x24, #CS_FLAGS]
    str xzr, [x24, #CS_HASH]
    b 7f

2:  mov x0, x19                     ; save.rs entity_record
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    MOV32 w9, DATA_VERSION
    PUT int, "DataVersion", w9
    stp w20, w21, [sp, #-16]!
    mov x0, x19
    CSTR x1, "Position"
    mov x2, sp
    mov w3, #2
    bl _nbtw_ints
    add sp, sp, #16
    mov x0, x19
    CSTR x1, "Entities"
    mov w2, #TAG_COMPOUND
    mov w3, w26
    bl _nbtw_list
3:  cbz x23, 4f
    mov x0, x19
    ldr x1, [x22, #8]
    add x22, x22, #16
    sub x23, x23, #1
    bl Lput_entity
    b 3b
4:  ldp x2, x3, [x24, #CS_KEPT]
    cbz x3, 5f
    add x3, x2, x3
    bl Lappend
5:  mov x0, x19
    bl _nbtw_end
    ldp x0, x1, [x19]
    bl _rt_hash64
    mov x26, x0
    ldr x9, [x24, #CS_HASH]
    cmp x26, x9
    b.eq 55f
    ldp x0, x1, [x19]
    bl Lpush                        ; owns the bytes now
    cbnz w0, 56f
    str x26, [x24, #CS_HASH]
    ldr w9, [x24, #CS_FLAGS]
    orr w9, w9, #CSF_DISK
    str w9, [x24, #CS_FLAGS]
    b 7f
55: mov x0, x19
    bl _nbtw_free
    b 7f
56: mov x0, x19
    bl _nbtw_free
6:  mov w23, #-1
    b 8f
7:  mov w23, #0
8:  cbz w25, 9f
    mov x0, x24
    bl Lstate_drop
9:  mov w0, w23
    LEAVE

; Lpush(x0 bytes or 0, x1 len) -> w0 0, or -1 without a folder. x27 LVL*, w20 cx, w21 cz.
Lpush:
    ENTER
    mov x22, x0
    mov x23, x1
    mov x0, #JB_PATH+PATH_CAP
    bl _rt_alloc
    mov x19, x0
    str x27, [x19, #JB_LVL]
    stp w20, w21, [x19, #JB_X]
    stp x22, x23, [x19, #JB_DATA]
    add x0, x19, #JB_PATH
    mov x1, x27
    mov w2, w20
    mov w3, w21
    bl Lpath
    str w0, [x19, #JB_SLOT]
    tbnz w0, #31, 8f
    b 7f
; Lpush_side: the same for the side file of region w20, w21
Lpush_side:
    ENTER
    mov x22, x0
    mov x23, x1
    mov x0, #JB_PATH+PATH_CAP
    bl _rt_alloc
    mov x19, x0
    str x27, [x19, #JB_LVL]
    stp w20, w21, [x19, #JB_X]
    stp x22, x23, [x19, #JB_DATA]
    mov w9, #SIDE
    str w9, [x19, #JB_SLOT]
    add x0, x19, #JB_PATH
    mov x1, x27
    mov w2, w20
    mov w3, w21
    bl Lside_path
    tbnz w0, #31, 8f
7:  bl Lenqueue
    mov w0, #0
    b 9f
8:  mov x0, x19
    bl _free
    mov w0, #-1
9:  LEAVE
; Lenqueue(x19 JB*): last in the queue, in the batch that is being collected
Lenqueue:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _dim_here
    str w0, [x19, #JB_LDIM]
    ADR x0, q_lock
    bl _pthread_mutex_lock
    ADR x9, batch
    ldr x9, [x9]
    str x9, [x19, #JB_SEQ]
    ADR x9, queue
    ldp x10, x11, [x9]
    cbz x10, 1f
    str x19, [x11]
    b 2f
1:  str x19, [x9]
2:  str x19, [x9, #8]
    ADR x0, q_lock
    ldp x29, x30, [sp], #16
    b _pthread_mutex_unlock

; Lpairs(x0 EN**, x1 n) -> x0 malloc'd {u64 key, EN*}[]: the key orders chunks
Lpairs:
    ENTER
    mov x19, x0
    mov x20, x1
    lsl x0, x1, #4
    add x0, x0, #16
    bl _rt_alloc
    mov x9, x0
1:  cbz x20, 2f
    ldr x10, [x19], #8
    ldr d0, [x10, #EN_POS]
    ldr d1, [x10, #EN_POS+16]
    fcvtms w11, d0
    fcvtms w12, d1
    asr w11, w11, #4
    asr w12, w12, #4
    orr x11, x12, x11, lsl #32
    stp x11, x10, [x9], #16
    sub x20, x20, #1
    b 1b
2:  LEAVE
Lbykey:                             ; (const u64*, const u64*)
    ldr x9, [x0]
    ldr x10, [x1]
    cmp x9, x10
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret

; _entsave_save(LVL*, w1 cx, w2 cz) -> 0 or -1. Queues the chunk's record.
FN _entsave_save
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w1, #C_SAVED
    bl Lcollect
    mov x22, x1
    bl Lpairs
    mov x23, x0
    mov w9, w21
    orr x9, x9, x20, lsl #32        ; x20 has a clear upper half
    mov x10, x23                    ; only those of this chunk, moved to the front
    mov x11, x23
    mov x4, #0
1:  cbz x22, 2f
    ldp x12, x13, [x10], #16
    sub x22, x22, #1
    cmp x12, x9
    b.ne 1b
    stp x12, x13, [x11], #16
    add x4, x4, #1
    b 1b
2:  mov x0, x19
    mov w1, w20
    mov w2, w21
    mov x3, x23
    bl Lqueue
    mov w24, w0
    mov x0, x23
    bl _free
    mov w0, w24
    LEAVE

; _entsave_save_all(LVL*) -> 0, or -1 if some chunk may not be written. Queues every chunk that changed.
FN _entsave_save_all
    ENTER
    mov x19, x0
    mov w25, #0
    ADR x9, stamp
    ldr w24, [x9]
    add w24, w24, #1
    str w24, [x9]
    mov w1, #C_SAVED
    bl Lcollect
    mov x21, x1
    bl Lpairs
    mov x20, x0
    cmp x21, #2
    b.lo 10f
    mov x1, x21
    mov x2, #16
    adr x3, Lbykey
    bl _mergesort                   ; stable: entities stay in the order they joined
10: mov x22, x20
    mov x23, x21
1:  cbz x23, 4f
    ldr x9, [x22]
    mov x4, #0
    mov x10, x22
2:  cmp x4, x23
    b.hs 3f
    ldr x11, [x10], #16
    cmp x11, x9
    b.ne 3f
    add x4, x4, #1
    b 2b
3:  mov x3, x22
    add x22, x22, x4, lsl #4
    sub x23, x23, x4
    mov x0, x19
    lsr x1, x9, #32
    mov w2, w9
    stp x1, x2, [sp, #-32]!
    stp x3, x4, [sp, #16]
    bl Lstate
    cbz x0, 31f
    str w24, [x0, #CS_STAMP]
31: ldp x3, x4, [sp, #16]
    ldp x1, x2, [sp], #32
    mov x0, x19
    bl Lqueue
    orr w25, w25, w0
    b 1b
4:  mov x0, x20
    bl _free
    ; the chunks nobody is in now
    ADR x20, states
    mov w21, #BUCKETS
5:  ldr x22, [x20], #8
6:  cbz x22, 7f
    mov x23, x22
    ldr x22, [x22]
    ldr x9, [x23, #CS_LVL]
    cmp x9, x19
    b.ne 6b
    ldr w9, [x23, #CS_STAMP]
    cmp w9, w24
    b.eq 6b
    mov x0, x19
    ldp w1, w2, [x23, #CS_X]
    mov x3, #0
    mov x4, #0
    bl Lqueue
    b 6b                            ; one that cannot be read and has nobody new loses nothing
7:  subs w21, w21, #1
    b.ne 5b
    mov w0, w25
    LEAVE

; _entsave_unload(LVL*, w1 cx, w2 cz) -> 0 or -1. Queues the record and takes the chunk's entities out of
; the level. Before its blocks go.
FN _entsave_unload
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl _entsave_save
    mov w22, w0
    mov x0, x19
    mov w1, #C_CHUNK
    mov w2, w20
    mov w3, w21
    bl Lcollect
    mov x23, x0
    mov x24, x1
1:  cbz x24, 2f
    ldr x0, [x23], #8
    sub x24, x24, #1
    bl Lforget_tree
    b 1b
2:  mov x0, x19
    mov w1, w20
    mov w2, w21
    bl Lstate
    cbz x0, 3f
    bl Lstate_drop
3:  mov w0, w22
    LEAVE
; _entsave_forget(EN*): out of the level, with who rides it. Somebody else has its compound now (portalent.s)
FN _entsave_forget
Lforget_tree:
    ENTER RIDERS*8
    mov x19, x0
    ADR x9, _entsave_inside_fn
    ldr x9, [x9, #8]
    cbz x9, 2f
    mov x1, sp
    mov w2, #RIDERS
    blr x9
    mov w20, w0
    mov x21, sp
1:  cbz w20, 2f
    sub w20, w20, #1
    ldr x0, [x21], #8
    bl Lforget_tree
    b 1b
2:  mov x0, x19
    bl Lraw_drop
    mov x0, x19
    bl _ent_forget
    LEAVE

; ---------------------------------------------------------------- writing

; Lfree_job(x0 JB*)
Lfree_job:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x0, [x19, #JB_DATA]
    bl _free
    ldr x0, [x19, #JB_ZIP]
    bl _free
    mov x0, x19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    b _free

; Lside_path(x0 buf of PATH_CAP, x1 LVL*, w2 rx, w3 rz) -> 0, or -1 without a folder. w2 = NOPOS: the journal.
.set NOPOS, 0x7fffffff
Lside_path:
    mov w4, w2
    mov w5, w3
    mov w2, #SP_ASM
    CSTR x3, "c.%d.%d.bin"
    MOV32 w9, NOPOS
    cmp w4, w9
    b.ne 1f
    CSTR x3, "journal"
1:
    b _entsave_file

; Lfile_path(x0 buf of PATH_CAP, x1 any, x2 const char name[PF_NAME]) -> 0, or -1 for a name that is empty, too long or
; leads out of the world's folder
Lfile_path:
    ENTER
    mov x19, x0
    mov x20, x2
    ldrb w9, [x20]
    cbz w9, 8f
    cmp w9, #'/'
    b.eq 8f
    mov x0, x20
    mov x1, #PF_NAME
    bl _strnlen
    cmp x0, #PF_NAME
    b.hs 8f
    mov x0, x20
    CSTR x1, ".."
    bl _strstr
    cbnz x0, 8f
    mov x0, x19
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    mov x3, x20
    bl _save_path
    asr x0, x0, #63
    b 9f
8:  mov w0, #-1
9:  LEAVE

; _entsave_put_file(LVL*, x1 cstr name below the world's folder, x2 malloc'd bytes, x3 length) -> 0, or -1 (no folder, a
; name over 255 bytes or with ".."), then the bytes stay the caller's. The whole file with this content reaches the
; disk with the records of the same batch, or, with length 0 (x2 may be 0), it goes. Its folder has to be there.
FN _entsave_put_file
    ENTER 16
    mov x27, x0
    mov x24, x1
    mov x25, x2
    mov x26, x3
    OPEN_LVL x9
    ldr x9, [x9]
    cmp x9, x27
    b.ne 8f
    mov x0, #JB_PATH+PATH_CAP
    bl _rt_alloc
    mov x19, x0
    add x0, x26, #PF_NAME
    bl _rt_alloc
    mov x23, x0
    str x27, [x19, #JB_LVL]
    add x9, x26, #PF_NAME
    stp x23, x9, [x19, #JB_DATA]
    mov w9, #FILE
    str w9, [x19, #JB_SLOT]
    mov x0, x23                     ; zeros behind the name: the same name gives the same hash
    mov x1, #PF_NAME
    bl _bzero
    mov x0, x23
    mov x1, x24
    mov x2, #PF_NAME
    bl _strlcpy
    cmp x0, #PF_NAME
    b.hs 7f
    add x0, x19, #JB_PATH
    mov x2, x23
    bl Lfile_path
    cbnz w0, 7f
    mov x0, x23
    mov x1, #PF_NAME
    bl _rt_hash64
    str x0, [x19, #JB_X]            ; and JB_Z
    cbz x26, 1f
    add x0, x23, #PF_NAME
    mov x1, x25
    mov x2, x26
    bl _memcpy
1:  bl Lenqueue
    mov x0, x25
    bl _free
    mov w0, #0
    b 9f
7:  mov x0, x19
    bl Lfree_job
8:  mov w0, #-1
9:  LEAVE

; _entsave_put_side(LVL*, w1 rx, w2 rz, x3 malloc'd bytes, x4 length) -> 0, or -1 without a folder, then the bytes stay
; the caller's. Queues <folder>/asm_chunks/c.<rx>.<rz>.bin: it reaches the disk with the records of the same batch.
FN _entsave_put_side
    ENTER
    mov x27, x0
    mov w20, w1
    mov w21, w2
    mov x0, x3
    mov x1, x4
    bl Lpush_side
    LEAVE

; _entsave_get_side(LVL*, w1 rx, w2 rz, u64 *length) -> malloc'd bytes, or 0; then *length is 0 when there is no such
; file and 1 when it cannot be read. What is queued is not looked at.
FN _entsave_get_side
    ENTER PATH_CAP
    mov x19, x3
    str xzr, [x19]
    mov w3, w2
    mov w2, w1
    mov x1, x0
    mov x0, sp
    bl Lside_path
    tbnz w0, #31, 8f
    mov x0, sp
    mov x1, x19
    bl _rt_read_file
    cbnz x0, 9f
    mov x0, sp
    mov w1, #0
    bl _fs_access
    cmp w0, #0
    cset x9, eq
    str x9, [x19]
8:  mov x0, #0
9:  LEAVE

; _entsave_record(cstr region file, w1 slot, u64 out[2]) -> 1 and out = {malloc'd NBT, length} of a chunk in any region
; file, 0 if it is not there, -1 if it cannot be read
FN _entsave_record
    ENTER 32
    mov x19, x2
    mov x2, sp
    bl Lread_record
    cmp w0, #0
    b.eq 9f
    b.lt 8f
    ldp x20, x1, [sp]
    cmp w0, #2
    b.eq 1f
    stp x20, x1, [x19]
    b 7f
1:  mov x0, x20
    add x2, x19, #8
    mov x3, #MAX_NBT
    bl _nbt_inflate
    str x0, [x19]
    mov x21, x0
    mov x0, x20
    bl _free
    cbz x21, 8f
7:  mov w0, #1
    b 9f
8:  mov w0, #-1
9:  LEAVE

; _entsave_seal(): all that is queued now, of all dimensions, is one batch: on disk it will be there as a whole or not at all. So
; everything that belongs together has to be queued before, in every one of them (_ew_save)
FN _entsave_seal
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, q_lock
    bl _pthread_mutex_lock
    ADR x9, batch
    ldr x10, [x9]
    add x11, x10, #1
    str x11, [x9]
    ADR x0, q_lock
    ldp x29, x30, [sp], #16
    b _pthread_mutex_unlock

; _entsave_flush() -> _entsave_seal, then _entsave_write. Main thread.
FN _entsave_flush
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _entsave_seal
    ldp x29, x30, [sp], #16
    b _entsave_write

; _entsave_write() -> 0, or -1 if the disk refused; then what is left stays queued for the next call. Any thread.
; Writes the sealed batches, oldest first.
FN _entsave_write
    ENTER
    ADR x0, write_lock
    bl _pthread_mutex_lock
    mov w20, #0
1:  ADR x0, q_lock
    bl _pthread_mutex_lock
    ADR x9, queue
    ldr x19, [x9]
    mov x21, #0
    cbz x19, 3f
    ldr x10, [x19, #JB_SEQ]
    ADR x11, batch
    ldr x11, [x11]
    cmp x10, x11
    b.hs 3f                         ; not sealed yet
    mov x9, x19                     ; how many: the same batch
2:  add x21, x21, #1
    ldr x9, [x9]
    cbz x9, 3f
    ldr x11, [x9, #JB_SEQ]
    cmp x11, x10
    b.eq 2b
3:  ADR x0, q_lock
    bl _pthread_mutex_unlock
    cbz x21, 9f
    ldr w0, [x19, #JB_LDIM]         ; with one dimension the journal lies in its folder
    bl _dim_as
    mov w22, w0
    mov x0, x19
    mov x1, x21
    bl Lwrite_batch
    mov w23, w0
    mov w0, w22
    bl _dim_as
    cbz w23, 4f
    mov w20, #-1
    b 9f
4:  ADR x0, q_lock
    bl _pthread_mutex_lock
    mov x9, x19
    mov x10, x21
5:  ldr x9, [x9]
    subs x10, x10, #1
    b.ne 5b
    ADR x10, queue
    str x9, [x10]
    cbnz x9, 6f
    str xzr, [x10, #8]
6:  ADR x0, q_lock
    bl _pthread_mutex_unlock
7:  mov x0, x19
    ldr x19, [x19]
    bl Lfree_job
    subs x21, x21, #1
    b.ne 7b
    b 1b
9:  ADR x0, write_lock
    bl _pthread_mutex_unlock
    mov w0, w20
    LEAVE

.macro STEP n
    mov w0, #\n
    bl Lstep
.endm
Lstep:
    ADR x9, _entsave_step_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret

; Lwrite_batch(x0 first JB*, x1 how many) -> 0 done, -1 try again. Under write_lock.
Lwrite_batch:
    ENTER PATH_CAP
    mov x19, x0
    mov x20, x1
    mov w21, #0                     ; 1: of more than one dimension
    ldr w17, [x19, #JB_LDIM]
    ; Of two for the same place the newer counts
    mov x9, x19
    mov x10, x20
1:  str wzr, [x9, #JB_SKIP]
    ldr w8, [x9, #JB_LDIM]
    cmp w8, w17
    csinc w21, w21, wzr, eq
    ldr x11, [x9, #JB_X]            ; and JB_Z
    ldr w12, [x9, #JB_SLOT]
    mov x13, x9
    mov x14, x10
2:  subs x14, x14, #1
    b.eq 3f
    ldr x13, [x13]
    ldr x15, [x13, #JB_X]
    ldr w16, [x13, #JB_SLOT]
    cmp x15, x11
    ccmp w16, w12, #0, eq
    b.ne 2b
    ldr w16, [x13, #JB_LDIM]        ; of the same dimension; a file of the world has none
    cmp w12, #FILE
    ccmp w16, w8, #4, ne
    b.ne 2b
    mov w15, #1
    str w15, [x9, #JB_SKIP]
3:  subs x10, x10, #1
    b.eq 4f
    ldr x9, [x9]
    b 1b
4:  ; Compress
    mov x22, x19
    mov x23, x20
    mov x24, #0                     ; parts to write
    mov x25, #0                     ; their bytes in a journal
5:  ldr w9, [x22, #JB_SKIP]
    cbnz w9, 55f
    ldr w9, [x22, #JB_SLOT]
    ldr x10, [x22, #JB_LEN]
    cmp w9, #SIDE
    b.hs 54f
    mov x10, #0
    ldr x0, [x22, #JB_DATA]
    cbz x0, 54f
    ldr x9, [x22, #JB_ZIP]
    cbnz x9, 53f
    ldr x1, [x22, #JB_LEN]
    mov x2, sp
    mov w3, #0
    mov x4, #5
    bl _nbt_deflate
    cbz x0, 8f
    ldr x9, [sp]
    add w10, w9, #1                 ; the length counts the compression byte
    rev w10, w10
    str w10, [x0]
    mov w10, #2                     ; zlib
    strb w10, [x0, #4]
    add x9, x9, #5
    str x0, [x22, #JB_ZIP]
    str x9, [x22, #JB_ZLEN]
53: ldr x10, [x22, #JB_ZLEN]
    mov x9, #255*SECTOR
    cmp x10, x9                     ; vanilla puts such a record into a file of its own
    b.ls 54f
    mov w9, #1
    str w9, [x22, #JB_SKIP]
    ADR x9, _entsave_lost
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    CSTR x0, "entsave: the entities of a chunk take more than 1 MB. Its older record stays\n"
    bl _rt_log
    b 55f
54: add x10, x10, #7
    and x10, x10, #~7
    add x25, x25, x10
    add x25, x25, #JE_SIZE
    add x24, x24, #1
55: subs x23, x23, #1
    b.eq 56f
    ldr x22, [x22]
    b 5b
56: cbz x24, 7f
    ; One part is atomic by itself
    cmp x24, #1
    b.eq 6f
    cbz w21, 57f
    mov x0, sp                      ; the world may be too young to have it
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    CSTR x3, "data"
    bl _save_path
    tbnz x0, #63, 8f
    mov x0, sp
    bl _rt_mkdirs
    mov x0, sp
    bl Lshared
    b 58f
57: mov x0, sp
    ldr x1, [x19, #JB_LVL]
    MOV32 w2, NOPOS
    bl Lside_path
58: tbnz w0, #31, 8f
    STEP 1
    mov x0, sp
    mov x1, x19
    mov x2, x20
    mov x3, x24
    mov x4, x25
    mov w5, w21
    bl Ljournal
    cbnz w0, 8f
6:  mov x22, x19
    mov x23, x20
61: STEP 2
    ldr w9, [x22, #JB_SKIP]
    cbnz w9, 62f
    add x0, x22, #JB_PATH
    ldr w1, [x22, #JB_SLOT]
    ldp x2, x3, [x22, #JB_DATA]
    cmp w1, #SIDE
    b.hs 63f
    cbz x2, 63f
    ldp x2, x3, [x22, #JB_ZIP]
63: bl Lapply
    cbnz w0, 8f
62: subs x23, x23, #1
    b.eq 64f
    ldr x22, [x22]
    b 61b
64: cmp x24, #1
    b.eq 7f
    STEP 3
    mov x0, sp
    bl Lforget
    cbnz w0, 8f
    STEP 4
7:  mov w0, #0
    b 9f
8:  mov w0, #-1
9:  LEAVE

; Lforget(cstr path) -> 0 once the file is gone, else -1
Lforget:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _fs_unlink
    cbz w0, 1f
    bl ___error
    ldr w9, [x0]
    cmp w9, #2                      ; ENOENT
    csetm w0, ne
1:  ldp x29, x30, [sp], #16
    ret

; Ljournal(path, x1 first JB*, x2 how many, x3 parts to write, x4 their bytes, w5 1 = the shared one) -> 0 or -1. The file appears complete.
Ljournal:
    ENTER
    mov w26, w5
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x4
    mov x23, x3
    add x0, x4, #JH_SIZE
    bl _rt_alloc
    mov x24, x0
    MOV64 x9, JOURNAL
    add x9, x9, x26, lsl #56        ; "MCASMJ02"
    stp x9, x23, [x24]
    str x22, [x24, #JH_BYTES]
    add x25, x24, #JH_SIZE
1:  ldr w9, [x20, #JB_SKIP]
    cbnz w9, 3f
    ldr x9, [x20, #JB_X]
    str x9, [x25, #JE_X]
    ldr w9, [x20, #JB_SLOT]
    ldr w10, [x20, #JB_LDIM]
    stp w9, w10, [x25, #JE_SLOT]
    ldp x1, x2, [x20, #JB_DATA]
    cmp w9, #SIDE
    b.hs 2f
    cbz x1, 2f
    ldp x1, x2, [x20, #JB_ZIP]
2:  cmp x1, #0
    csel x2, x2, xzr, ne
    str x2, [x25, #JE_LEN]
    add x0, x25, #JE_SIZE
    add x25, x0, x2
    add x25, x25, #7
    and x25, x25, #~7               ; the block is aligned to 8
    cbz x2, 3f
    bl _memcpy
3:  subs x21, x21, #1
    b.eq 4f
    ldr x20, [x20]
    b 1b
4:  add x0, x24, #JH_SIZE
    mov x1, x22
    bl _rt_hash64
    str x0, [x24, #JH_HASH]
    mov x0, x19
    mov x1, x24
    add x2, x22, #JH_SIZE
    bl _rt_write_file
    mov w19, w0
    mov x0, x24
    bl _free
    mov w0, w19
    LEAVE

; Lapply(path, w1 slot, SIDE or FILE, x2 bytes padded to whole sectors or 0, x3 length) -> 0 or -1: puts one part in its place
Lapply:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    cmp w1, #SIDE
    b.lo 1f
    b.eq 11f
    add x2, x2, #PF_NAME
    subs x3, x3, #PF_NAME
    b.hi 11f
    bl Lforget
    b 9f
11: mov x1, x2
    mov x2, x3
    bl _rt_write_file
    b 9f
1:  ADR x0, io_lock
    bl _pthread_mutex_lock
    mov x0, x19
    mov w1, w20
    cbz x21, 2f
    mov x2, x21
    add x3, x22, #SECTOR-1
    lsr x3, x3, #12
    bl Lwrite_record
    b 3f
2:  bl Lerase_record
3:  mov w19, w0
    ADR x0, io_lock
    bl _pthread_mutex_unlock
    mov w0, w19
9:  LEAVE

; Lreplay(x0 LVL*, w1 0 = the journal of the dimension meant here, 1 = the shared one) -> 0, or -1 if it has to be tried again: finishes the
; batch of a journal that was left behind
.set RP_SHARED, 2*PATH_CAP+8
.set RP_DIM, 2*PATH_CAP+12          ; the thread's own
.set RP_SEEN, 2*PATH_CAP+16         ; bit d: dimension d has its folders
Lreplay:
    ENTER 2*PATH_CAP+32             ; [sp] the journal's path, then the part's, then the length
    mov x19, x0
    add x28, sp, #2*PATH_CAP
    str w1, [x28, #RP_SHARED-2*PATH_CAP]
    str wzr, [x28, #RP_SEEN-2*PATH_CAP]
    bl _dim_here
    bl _dim_as                      ; what it returns may also mean that the thread has none of its own
    str w0, [x28, #RP_DIM-2*PATH_CAP]
    ldr w9, [x28, #RP_SHARED-2*PATH_CAP]
    cbz w9, 11f
    mov x0, sp
    bl Lshared
    b 12f
11: mov x1, x19
    mov x0, sp
    MOV32 w2, NOPOS
    bl Lside_path
12: mov x0, sp
    mov x1, x28
    bl _rt_read_file
    mov x20, x0
    cbnz x0, 1f
    mov x0, sp
    mov w1, #0
    bl _fs_access
    cmp w0, #0
    csetm w21, eq                   ; it is there, but cannot be read
    b 9f
1:  ldr x22, [x28]
    subs x22, x22, #JH_SIZE
    b.lo 7f
    ldp x9, x23, [x20]
    MOV64 x10, JOURNAL
    ldr w11, [x28, #RP_SHARED-2*PATH_CAP]
    add x10, x10, x11, lsl #56
    cmp x9, x10
    b.ne 7f
    ldr x9, [x20, #JH_BYTES]
    cmp x9, x22
    b.ne 7f
    add x0, x20, #JH_SIZE
    mov x1, x22
    bl _rt_hash64
    ldr x9, [x20, #JH_HASH]
    cmp x0, x9
    b.ne 7f
    add x24, x20, #JH_SIZE
    mov w21, #-1
2:  cbz x23, 6f
    cmp x22, #JE_SIZE
    b.lo 7f
    sub x22, x22, #JE_SIZE
    ldr x25, [x24, #JE_LEN]
    cmp x25, x22
    b.hi 7f
    ldr w9, [x28, #RP_SHARED-2*PATH_CAP]
    cbz w9, 23f
    ldr w0, [x24, #JE_DIM]
    cmp w0, #2
    b.hi 7f
    bl _dim_as
    ldr w9, [x24, #JE_DIM]
    ldr w10, [x28, #RP_SEEN-2*PATH_CAP]
    lsr w11, w10, w9
    tbnz w11, #0, 23f
    mov w11, #1
    lsl w11, w11, w9
    orr w10, w10, w11
    str w10, [x28, #RP_SEEN-2*PATH_CAP]
    add x0, sp, #PATH_CAP
    bl Lfolders                     ; somebody may have deleted them: the world has to open all the same
    cbnz w0, 9f
23: ldp w2, w3, [x24, #JE_X]
    ldr w26, [x24, #JE_SLOT]
    mov x1, x19
    add x0, sp, #PATH_CAP
    cmp w26, #SIDE
    b.eq 3f
    b.hi 21f
    bl Lpath
    cmp w0, w26
    b.ne 7f
    mov x27, #0
    cbz x25, 4f
    mov x9, #255*SECTOR
    cmp x25, x9
    b.hi 7f
    add x0, x25, #SECTOR            ; whole sectors
    bl _rt_alloc
    mov x27, x0
    add x1, x24, #JE_SIZE
    mov x2, x25
    bl _memcpy
4:  add x0, sp, #PATH_CAP
    mov w1, w26
    mov x2, x27
    mov x3, x25
    bl Lapply
    mov w26, w0
    mov x0, x27
    bl _free
    b 5f
21: cmp w26, #FILE
    b.ne 7f
    cmp x25, #PF_NAME
    b.lo 7f
    add x2, x24, #JE_SIZE
    bl Lfile_path
    cbnz w0, 7f
    b 31f
3:  bl Lside_path
31: add x0, sp, #PATH_CAP
    mov w1, w26
    add x2, x24, #JE_SIZE
    mov x3, x25
    bl Lapply
    mov w26, w0
5:  cbnz w26, 9f
    add x9, x25, #7
    and x9, x9, #~7
    add x24, x24, x9
    add x24, x24, #JE_SIZE
    subs x22, x22, x9
    csel x22, x22, xzr, hs
    sub x23, x23, #1
    b 2b
6:  CSTR x0, "entsave: finished a save that was cut short\n"
    bl _rt_log
    b 8f
7:  CSTR x0, "entsave: the journal is damaged and was not used\n"
    bl _rt_log
8:  mov x0, sp
    bl Lforget
    mov w21, w0
9:  mov x0, x20
    bl _free
    ldr w0, [x28, #RP_DIM-2*PATH_CAP]
    bl _dim_as
    mov w0, w21
    LEAVE

; Lerase_record(path, w1 slot) -> 0 or -1: RegionFile.clear: the header forgets the chunk. No file is fine.
Lerase_record:
    ENTER 16
    mov w20, w1
    mov w1, #2                      ; O_RDWR
    str xzr, [sp]
    bl _fs_open
    mov w19, w0
    tbz w0, #31, 1f
    bl ___error
    ldr w9, [x0]
    cmp w9, #2                      ; ENOENT
    csetm w0, ne
    b 9f
1:  mov w21, #-1
    mov x0, #0
    bl _time
    rev w9, w0
    str w9, [sp, #4]
    str wzr, [sp]
    ubfiz x22, x20, #2, #32
    mov w0, w19
    mov x1, sp
    mov x2, #4
    mov x3, x22
    GOT x4, _pwrite
    bl Ltransfer
    cbnz w0, 2f
    mov w0, w19
    add x1, sp, #4
    mov x2, #4
    add x3, x22, #SECTOR
    GOT x4, _pwrite
    bl Ltransfer
    cbnz w0, 2f
    mov w0, w19                     ; before anyone reuses its sectors
    bl Lbarrier
    mov w21, w0
2:  mov w0, w19
    bl _close
    cbz w21, 3f
    bl _set_fail
3:  mov w0, w21
9:  LEAVE

; ---------------------------------------------------------------- region files
; The same code as in save.s, which keeps it to itself for now.

; set_aside(cstr region path, w1 slot) -> 0 when a copy of the damaged region file exists. The first copy
; for a chunk stays. On APFS this takes no space or time. Under io_lock.
Lset_aside:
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

; read_record(path, w1 slot, u64 out[2]) -> 1 and out = {malloc'd NBT, length}, or 2 if it is still
; compressed; 0 if the chunk is not there; -1 if the file or the record is damaged; -2 if it could not
; be read, or is compressed in a way this game does not know. Every length is checked against the file.
Lread_record:
    ENTER 160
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
    ldrb w27, [sp, #4]              ; 1 gzip, 2 zlib, 3 none
    cmp w27, #4                     ; LZ4
    b.eq 7f
    cmp w27, #127                   ; custom; from 128 on the chunk is in its own .mcc file
    b.hs 7f
    sub w9, w27, #1
    cmp w9, #3
    b.hs 8f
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
    cmp w27, #3
    mov w23, #1
    cinc w23, w23, ne
    b 8f
6:  mov x0, x28
    bl _free
7:  mov w23, #-2
8:  mov w0, w19
    bl _close
    mov w0, w23
9:  LEAVE

; write_record(path, w1 slot, sectors ptr, w3 sector count) -> 0 or -1
; Order matters: the new sectors never overlap any chunk the header names, this chunk's old copy
; included, and the header changes only once they are written. A failure or a crash at any point
; leaves the old chunk readable. The old sectors are free from the next write on, because no header
; entry names them any more.
Lwrite_record:
    ENTER HEADER+160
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
    bl Lset_aside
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
    mov x0, #0
    bl _time
    rev w0, w0
    add x9, x27, x20, lsl #2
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
    mov w0, w19                     ; before anyone reuses the old sectors
    bl Lbarrier
    cbnz w0, 6f
    mov w0, w19
    bl _close
    cbz w0, 9f
    b 7f
6:  mov w0, w19
    bl _close
7:  bl _set_fail
9:  LEAVE

.include "leadweak.inc"

; What is a level's own: {address, bytes}, ended by 0. _dim_enter exchanges it, so no worker may use it. The queue is one for
; all, with the dimension in each entry
.section __DATA,__const
.p2align 3
.globl _entsave_level
_entsave_level:
    .quad states, BUCKETS*8
    .quad raws, BUCKETS*8
    .quad nraw, 8
    .quad owners, 24
    .quad 0
.text
