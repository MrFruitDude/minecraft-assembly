; Blocks that spawn mobs or hand out loot by themselves: monster spawners, trial spawners and vaults.
; Ported from reference/horizon/crates: horizon-client/src/mobs/spawner.rs (S), game/mobs/spawner.rs (GS),
; mobs/trial_spawner.rs (T), game/mobs/trial_spawner.rs (GT), game/blocks/{vault,trial_visuals}.rs (GV),
; horizon-client-render/src/vault.rs (V), chunk/block_entity.rs (defaults).
;
; They are block entities that are only saved data (BE_KIND 0). sculk.s passes their tick, save and end on to
; _trial_be_tick, _trial_be_save and _trial_be_free. What one needs while it runs is a record of its own at TR_PTR, made
; at its first tick; saving puts it back into BE_RAW, where all that this game does not know stays as it was.
; SpawnData is kept as NBT, not as an entity id: names, equipment and passengers survive.
;
; Registers of everything below: x19 LVL*, x20 BE*, x21 its record, x23 P, x28 _bx. Main thread.
.include "blk.inc"
.include "ge.inc"
.include "statweak.inc"
.set TAG_BYTE, 1                    ; nbt.s
.set TAG_SHORT, 2
.set TAG_INT, 3
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set LC_LEVEL, 0                    ; loot.s
.set LC_POS, 8
.set LC_RNG, 32
.set LC_FLAGS, 72
.set LC_THIS, 80
.set LC_SEQS, 144
.set LC_SIZE, 160
.set LCF_POS, 1
.set LE_SIZE_, 48
.set SP_FLAGS_, 8                   ; spawn.s: the record of a type
.set SPF_KNOWN_, 4096               ; it is a mob
.set RS_SPAWNER, 2
.set RS_TRIAL, 3
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

; of the block entity. blockent.s keeps 64-111 for the owner of a block that is only saved data, but reads a pointer at 88
.set TR_PTR, 64
.set TR_KEEP, 72                    ; 16 bytes: how far it had turned when its record went, for the next one
.set TR_PREV, 96                    ; only in a server's world: where the pointer to it is in the list tr_first, 0 not in it
.set TR_NEXT, 104
; a monster spawner
.set SM_DELAY, 0                    ; i32
.set SM_MIN, 4
.set SM_MAX, 8
.set SM_COUNT, 12
.set SM_NEARBY, 16
.set SM_PRANGE, 20
.set SM_RANGE, 24
.set SM_NXI, 28                     ; i32 which potential the next one is, -1 its own
.set SM_NEXT, 32                    ; blob: the next SpawnData, 0 not chosen yet
.set SM_TYPE, 40                    ; i32 entity type of it, -1 none
.set SM_CDELAY, 44                  ; i32 the delay the client believes in
.set SM_SPIN, 48                    ; f64 degrees / 10
.set SM_OSPIN, 56
.set SM_SIZE, 64
; a blob is a compound without type and name as BE_RAW holds one: {u32 length, u32 0, payload}
; a SpawnData that was read
.set SD_ENT, 0                      ; NV its entity
.set SD_EQ, 48                      ; NV its equipment
.set SD_FLAGS, 96
.set SD_TYPE, 100                   ; i32 entity type, -1 none or unknown
.set SD_LIM, 104                    ; i32 lowest and highest block light, the same for the sky
.set SD_POS, 120                    ; f64[3]
.set SD_SCALE, 144                  ; f32 of a slime's box
.set SD_SIZE, 160
.set SDB_RULES, 0                   ; bits: it has light rules of its own
.set SDB_ONLY, 1                    ; its entity is an id and nothing else
.set SDB_ID, 2
.set SDB_POS, 3
.set SDB_EQ, 4
.set NAMEROOM, 144                  ; an identifier with room for a namespace in front

; a vault
.set VR_RESUMES, 0                  ; i64
.set VR_FAIL, 8                     ; i64 when it last refused a key aloud
.set VR_TOTAL, 16                   ; i32 rewards when it opened
.set VR_N, 20                       ; u32 rewards left
.set VR_ITEMS, 24                   ; SK[], the last one comes out first
.set VR_NREW, 32                    ; u32 players who had theirs
.set VR_NCON, 36                    ; u32 players it sees
.set VR_REW, 40                     ; u64[2][MAX_REWARDED], oldest first, or 0
.set VR_DIRTY, 48                   ; u32
.set VR_FLAGS, 52                   ; u32 1 = a table of its own to show, 2 = its config counts
.set VR_ACT, 56                     ; f64
.set VR_DEACT, 64
.set VR_PRANGE, 72                  ; f64 of the particles
.set VR_TABLE, 80                   ; i32 loot tables
.set VR_DTABLE, 84
.set VR_SPIN, 88                    ; f32 degrees
.set VR_OSPIN, 92
.set VR_KEY, 96                     ; SK
.set VR_SHOWN, 128                  ; SK
.set VR_CON, 160                    ; u64[2][CONMAX]
.set CONMAX, 8
.set VR_SIZE, VR_CON+16*CONMAX
.set MAX_REWARDED, 128
.set VS_INACTIVE, 0                 ; vault_state in the registry's order
.set VS_ACTIVE, 1
.set VS_UNLOCKING, 2
.set VS_EJECTING, 3

; a trial spawner's config
.set CF_BLOB, 0                     ; the compound it was read from, or 0
.set CF_RANGE, 8                    ; i32
.set CF_TICKS, 12
.set CF_TOTAL, 16                   ; f32
.set CF_SIMUL, 20
.set CF_TOTALP, 24
.set CF_SIMULP, 28
.set CF_ITEMS, 32                   ; i32 loot table
.set CF_HASMOB, 36                  ; u32 1 = a potential with a weight
.set CF_SIZE, 40
; a trial spawner
.set TL_COOL, 0                     ; i64
.set TL_NEXT, 8                     ; i64
.set TL_TOTAL, 16                   ; i32 spawned so far
.set TL_NDET, 20                    ; u32 players it fights
.set TL_NMOB, 24                    ; u32 living mobs of it
.set TL_OMIN, 28                    ; u32
.set TL_CDLEN, 32                   ; i32
.set TL_RANGE, 36                   ; i32
.set TL_TYPE, 40                    ; i32 entity type of TL_DATA, -1 none or unknown
.set TL_HASID, 44                   ; u32
.set TL_DATA, 48                    ; blob: the next SpawnData, 0 not chosen yet
.set TL_TABLE, 56                   ; cstr of its own: the loot table it hands out, or 0
.set TL_ITEMS, 64                   ; SK[]: what may hang over an ominous fight
.set TL_NITEMS, 72
.set TL_DISP, 76                    ; u32 it had something to show once
.set TL_DIRTY, 80
.set TL_GRACE, 84                   ; u32 ticks it still waits for its mobs to be loaded
.set TL_SHOWS, 88                   ; u32 the mob inside is seen
.set TL_SPIN, 96                    ; f64 degrees / 10
.set TL_OSPIN, 104
.set TL_CF0, 112                    ; CF normal
.set TL_CF1, TL_CF0+CF_SIZE         ; and ominous
.set TL_DET, TL_CF1+CF_SIZE         ; u64[2][DETMAX]
.set DETMAX, 32
.set TL_MOB, TL_DET+16*DETMAX       ; u64[2][MOBMAX]
.set MOBMAX, 64
.set TL_SIZE, TL_MOB+16*MOBMAX
.set TS_INACTIVE, 0                 ; trial_spawner_state in the registry's order
.set TS_WAITING, 1
.set TS_ACTIVE, 2
.set TS_OPENING, 3
.set TS_EJECTING, 4
.set TS_COOLDOWN, 5

.zerofill __DATA,__bss,tr_types,16,3        ; u32 block entity types: spawner, trial spawner, vault, and sulfur.s's for the list
.zerofill __DATA,__bss,tr_ids,128,3
.zerofill __DATA,__bss,tr_found,8*64,3      ; EN*[MOBMAX]: tl_find
.zerofill __DATA,__bss,tr_boxes,48*BOX_MAX,4
.zerofill __DATA,__bss,tr_rng,32,3          ; for what is only seen
.zerofill __DATA,__bss,tr_first,8,3         ; BE*: those a server told of (_trial_client_be)
.set PI_MODE, 80                    ; play.s: a player of the list
.set I_SLIME, 0                     ; entity types
.set I_MAGMA, 4
.set I_SHULKER, 8
.set I_PLAYER, 12
.set I_WORK, 16                     ; indexes of game rules
.set I_MOBS, 20
.set I_SMOKE, 24                    ; particles
.set I_FLAME, 28
.set I_SMALL, 32
.set I_SOUL, 36
.set I_CONN, 40
.set I_OMSPAWN, 44
.set I_TOMEN, 48                    ; effects, Bad Omen behind
.set I_BOMEN, 52
.set I_OMSND, 56                    ; Trial Omen's sound
.set I_HANG, 60                     ; the entity ominous_item_spawner
.set I_SND, 64                      ; sounds, in the order of tr_sounds
.set SN_INSERT, 0
.set SN_FAIL, 1
.set SN_REJECT, 2
.set SN_OPEN, 3
.set SN_CLOSE, 4
.set SN_EJECT, 5
.set SN_AMBIENT, 6
.set SN_TOPEN, 7
.set SN_TCLOSE, 8
.set SN_BEGIN, 9
.set SN_ABOUT, 10
.set SN_TAMB, 11                    ; and the ominous one behind
.section __TEXT,__const
tr_sounds:
.irp n, vault.insert_item, vault.insert_item_fail, vault.reject_rewarded_player, vault.open_shutter, vault.close_shutter, vault.eject_item, vault.ambient, trial_spawner.open_shutter, trial_spawner.close_shutter, trial_spawner.spawn_item_begin, trial_spawner.about_to_spawn_item, trial_spawner.ambient, trial_spawner.ambient_ominous
    .asciz "minecraft:block.\n"
.endr
    .byte 0
.text

; Functions of modules that may be missing: 0. In a section of its own, so a plain bl reaches the real one
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _sulfur_be_tick, _sulfur_client, _sulfur_erupts, _pt_add, _pt_type, _pt_poof, _spawn_clear, _spawn_fits, _gear_set_chance, _cb_init, _cb_be_free, _cb_be_save, _net_uuid, _play_info, _fn_trial
    .globl \f
    .weak_definition \f
    .p2align 2
\f:
    mov x0, #0
    ret
.endr
.text
.p2align 2
; SKAT xd, base, xn: the stack number wn of a list. x17 changes
.macro SKAT xd, base, xn
    ubfiz x17, \xn, #5, #32
    add \xd, \base, x17
.endm

; _trial_init(): looks up names. After _blk_init, _ent_init, the rules and the loot tables. Again is fine
FN _trial_init
    ENTER
    ADR x19, tr_types
.irp n, mob_spawner, trial_spawner, vault, potent_sulfur
    CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:\n"
    bl _reg_find
    str w0, [x19], #4
.endr
    ADR x19, tr_ids
.macro TRENT name, at
    CSTR x0, "minecraft:\name"
    bl _ent_find
    str w0, [x19, #\at]
.endm
    TRENT slime, I_SLIME
    TRENT magma_cube, I_MAGMA
    TRENT shulker, I_SHULKER
    TRENT player, I_PLAYER
    CSTR x0, "spawner_blocks_work"
    bl _rule_find
    str w0, [x19, #I_WORK]
    CSTR x0, "spawn_mobs"
    bl _rule_find
    str w0, [x19, #I_MOBS]
.macro TRPART name, at
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    bl _pt_type
    str w0, [x19, #\at]
.endm
    TRPART smoke, I_SMOKE
    TRPART flame, I_FLAME
    TRPART small_flame, I_SMALL
    TRPART soul_fire_flame, I_SOUL
    TRPART vault_connection, I_CONN
    TRPART ominous_spawning, I_OMSPAWN
    CSTR x0, "minecraft:trial_omen"
    bl _eff_find
    str w0, [x19, #I_TOMEN]
    CSTR x0, "minecraft:bad_omen"
    bl _eff_find
    str w0, [x19, #I_BOMEN]
    CSTR x0, "minecraft:event.mob_effect.trial_omen"
    bl _snd_find
    str w0, [x19, #I_OMSND]
    TRENT ominous_item_spawner, I_HANG
    tbnz w0, #31, 3f
    ADR x1, oi_tick
    ADR x2, oi_hurt
    mov x3, #0
    bl _ent_register
3:
    ADR x20, tr_sounds
    add x21, x19, #I_SND
1:  ldrb w9, [x20]
    cbz w9, 2f
    mov x0, x20
    bl _snd_find
    str w0, [x21], #4
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    b 1b
2:  ADR x0, tr_rng
    mov x1, #0x7a1
    bl _lr_seed
    bl _cb_init                     ; cmdblock.s: command blocks are only saved data too
    LEAVE

; ================================================================ reading and writing the data

; tr_num(x0 const NV*, x1 default) -> x0 a number of any kind, floats rounded down, w1 1; what is none gives the default, w1 0
; (S number)
tr_num:
    ldr w9, [x0, #NV_TYPE]
    sub w10, w9, #TAG_BYTE
    cmp w10, #3
    b.hi 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nbtr_int
    mov w1, #1
    ldp x29, x30, [sp], #16
    ret
1:  sub w10, w9, #TAG_FLOAT
    cmp w10, #1
    b.hi 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _nbtr_num
    fcvtms x0, d0
    mov w1, #1
    ldp x29, x30, [sp], #16
    ret
2:  mov x0, x1
    mov w1, #0
    ret
; tr_get(x0 NV *out, x1 const NV *compound, x2 key) -> w0 its type; 0 and an entry of type 0 when it is not there
; (_nbtr_get leaves what was in out before)
tr_get:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _nbtr_get
    cbnz w0, 1f
    ldr x9, [sp, #16]
    str wzr, [x9, #NV_TYPE]
1:  ldp x29, x30, [sp], #32
    ret
; tr_getn(x0 const NV *compound, x1 key, x2 default) -> x0, w1 as tr_num
tr_getn:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x2, [sp, #16]
    mov x2, x1
    mov x1, x0
    add x0, sp, #32
    bl tr_get
    mov w9, w0
    ldr x1, [sp, #16]
    add x0, sp, #32
    cbz w9, 1f
    bl tr_num
    b 2f
1:  mov x0, x1
    mov w1, #0
2:  ldp x29, x30, [sp], #80
    ret
; tr_getr(x0 const NV *compound, x1 key, x2 default, x3 lowest, x4 highest) -> x0: the default for what is out of range too
tr_getr:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x2, x3, [sp, #16]
    str x4, [sp, #32]
    bl tr_getn
    ldp x2, x3, [sp, #16]
    ldr x4, [sp, #32]
    cmp x0, x3
    csel x0, x0, x2, ge
    cmp x0, x4
    csel x0, x0, x2, le
    ldp x29, x30, [sp], #48
    ret
; tr_getf(x0 const NV *compound, x1 key, d0 default) -> d0 a number of any kind or the default
tr_getf:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str d0, [sp, #16]
    mov x2, x1
    mov x1, x0
    add x0, sp, #32
    bl tr_get
    sub w9, w0, #TAG_BYTE
    ldr d0, [sp, #16]
    cmp w9, #TAG_DOUBLE-TAG_BYTE
    b.hi 1f
    add x0, sp, #32
    bl _nbtr_num
1:  ldp x29, x30, [sp], #80
    ret
; tr_keyis(x0 const NV*, x1 cstr) -> w0 1 when the entry has that key
tr_keyis:
    ldr w9, [x0, #NV_KEYLEN]
    ldr x10, [x0, #NV_KEY]
    mov w0, #0
1:  ldrb w11, [x1], #1
    cbz w9, 2f
    ldrb w12, [x10], #1
    cmp w11, w12
    b.ne 3f
    sub w9, w9, #1
    b 1b
2:  cmp w11, #0
    cset w0, eq
3:  ret
; tr_ident(x0 const NV*, x1 buffer of NAMEROOM) -> x0 the identifier in it with its namespace, 0 when it is none
; (identifier.rs normalize_id)
tr_ident:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    add x1, x1, #10
    mov x2, #NAMEROOM-10
    bl _nbtr_str
    ldr x9, [sp, #16]
    tbnz w0, #31, 8f
    add x0, x9, #10
    mov x10, x0
    mov w12, #0                     ; colons so far
1:  ldrb w11, [x10], #1
    cbz w11, 4f
    sub w13, w11, #'a'
    cmp w13, #25
    b.ls 1b
    sub w13, w11, #'0'
    cmp w13, #9
    b.ls 1b
    cmp w11, #'_'
    b.eq 1b
    sub w13, w11, #'-'              ; - and .
    cmp w13, #1
    b.ls 1b
    cmp w11, #':'
    b.eq 2f
    cmp w11, #'/'
    b.ne 8f
    cbnz w12, 1b
    mov w12, #2                     ; without a colon behind it this is the path
    b 1b
2:  cbnz w12, 8f
    mov w12, #1
    b 1b
4:  cmp w12, #1
    b.eq 9f
    CSTR x10, "minecraft:"
    ldr x11, [x10]
    ldrh w12, [x10, #8]
    str x11, [x9]
    strh w12, [x9, #8]
    mov x0, x9
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #32
    ret

; tr_view(x0 NV *out, x1 const blob* or 0): its compound, an empty one for 0. Leaf, x9-x11
tr_view:
    mov x10, #0
    mov x11, #0
    cbz x1, 1f
    ldr w9, [x1]
    add x10, x1, #8
    add x11, x10, x9
1:  stp x10, x11, [x0, #NV_PTR]
    mov w9, #TAG_COMPOUND
    stp w9, wzr, [x0, #NV_TYPE]
    stp wzr, wzr, [x0, #NV_ELEM]
    str xzr, [x0, #NV_KEY]
    ret
; tr_blob(x0 const NV *compound) -> x0 blob, a copy
tr_blob:
    ldp x1, x2, [x0, #NV_PTR]
    sub x2, x2, x1
; tr_blobof(x1 payload, x2 length)
tr_blobof:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    add x0, x2, #8
    bl _rt_alloc
    ldp x1, x2, [sp, #16]
    str x0, [sp, #16]
    str w2, [x0], #8
    bl _memcpy
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; tr_nwblob(x0 NW* with one compound under "") -> x0 blob; the NW is empty afterwards
tr_nwblob:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldp x1, x2, [x0, #NW_BUF]
    add x1, x1, #3                  ; the root's type and empty name
    sub x2, x2, #3
    bl tr_blobof
    ldr x9, [sp, #16]
    str x0, [sp, #16]
    mov x0, x9
    bl _nbtw_free
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; tr_nwopen(x0 NW*): an NW with an open compound
tr_nwopen:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _nbtw_init
    ldr x0, [sp, #16]
    CSTR x1, ""
    bl _nbtw_begin
    ldp x29, x30, [sp], #32
    ret
; tr_wrblob(x0 NW*, x1 key or 0 in a list, x2 const blob*): it as a compound
tr_wrblob:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    bl _nbtw_begin
    ldp x0, x1, [sp, #16]
    ldr w2, [x1], #8                ; its end tag is in it
    ldp x29, x30, [sp], #32
    b _nbtw_raw
; tr_empty() -> x0 blob {entity:{}}: SpawnData without anything
tr_empty:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    add x0, sp, #16
    bl tr_nwopen
    add x0, sp, #16
    CSTR x1, "entity"
    bl _nbtw_begin
    add x0, sp, #16
    bl _nbtw_end
    add x0, sp, #16
    bl _nbtw_end
    add x0, sp, #16
    bl tr_nwblob
    ldp x29, x30, [sp], #48
    ret

; tr_rduuids(x0 const NV* or an entry of another type, x1 u64 out[][2], w2 room, w3 1 = one that is none spoils all) -> w0 how
; many different ones
tr_rduuids:
    ENTER NI_SIZE+NV_SIZE
    mov x19, x1
    mov w20, w2
    mov w21, w3
    mov w22, #0
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.ne 9f
    mov x1, x0
    mov x0, sp
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_next
    cbz w0, 9f
    ldr w9, [sp, #NI_SIZE+NV_COUNT]
    cmp w0, #TAG_INTS
    ccmp w9, #4, #0, eq
    b.eq 2f
    cbz w21, 1b
    mov w22, #0
    b 9f
2:  ldr x9, [sp, #NI_SIZE+NV_PTR]
    ldp x0, x1, [x9]
    rev x0, x0
    rev x1, x1
    mov x2, x19
    mov w3, w22
    bl tr_hasuuid
    cbnz w0, 1b
    cmp w22, w20
    b.hs 1b
    ldr x9, [sp, #NI_SIZE+NV_PTR]
    ldp x0, x1, [x9]
    rev x0, x0
    rev x1, x1
    add x9, x19, w22, uxtw #4
    stp x0, x1, [x9]
    add w22, w22, #1
    b 1b
9:  mov w0, w22
    LEAVE
; tr_hasuuid(x0, x1 a UUID, x2 const u64[][2], w3 n) -> w0 1 when it is one of them. Leaf, x9-x11
tr_hasuuid:
    mov w11, #0
1:  cbz w3, 2f
    sub w3, w3, #1
    ldp x9, x10, [x2], #16
    cmp x9, x0
    ccmp x10, x1, #0, eq
    b.ne 1b
    mov w11, #1
2:  mov w0, w11
    ret
; tr_wruuids(x0 NW*, x1 key, x2 const u64[][2], w3 n): nothing for none
tr_wruuids:
    cbz w3, 1f
    ENTER 16
    mov x19, x0
    mov x20, x2
    mov w21, w3
    mov w2, #TAG_INTS
    bl _nbtw_list
2:  ldp x9, x10, [x20], #16
    ror x9, x9, #32                 ; four ints, the highest first
    ror x10, x10, #32
    stp x9, x10, [sp]
    mov x0, x19
    mov x1, #0
    mov x2, sp
    mov w3, #4
    bl _nbtw_ints
    subs w21, w21, #1
    b.ne 2b
    LEAVE
1:  ret

; ================================================================ SpawnData

; tr_limit(x0 const NV* or an entry of type 0, x1 i32 out[2]) -> w0 1, 0 for a range that cannot be (S light_limit). What is no
; range leaves out as it is
tr_limit:
    ENTER NI_SIZE+NV_SIZE
    mov x19, x0
    mov x20, x1
    ldr w9, [x0, #NV_TYPE]
    sub w10, w9, #TAG_BYTE
    cmp w10, #TAG_INT-TAG_BYTE
    b.hi 1f
    bl _nbtr_int
    mov w21, w0
    mov w22, w0
    b 5f
1:  cmp w9, #TAG_INTS
    b.ne 2f
    ldr w10, [x19, #NV_COUNT]
    cmp w10, #2
    b.ne 7f
    ldr x9, [x19, #NV_PTR]
    ldp w21, w22, [x9]
    rev w21, w21
    rev w22, w22
    b 5f
2:  cmp w9, #TAG_LIST
    b.ne 3f
    ldr w10, [x19, #NV_COUNT]
    cmp w10, #2
    b.ne 7f
    mov x0, sp
    mov x1, x19
    bl _nbtr_iter
    bl 6f
    mov w21, w0
    cbz w1, 7f
    bl 6f
    mov w22, w0
    cbz w1, 7f
    b 5f
6:  str x30, [sp, #-16]!            ; the next one of the list
    add x0, sp, #16
    add x1, sp, #16+NI_SIZE
    bl _nbtr_next
    sub w9, w0, #TAG_BYTE
    mov w1, #0
    cmp w9, #TAG_INT-TAG_BYTE
    b.hi 61f
    add x0, sp, #16+NI_SIZE
    bl _nbtr_int
    mov w1, #1
61: ldr x30, [sp], #16
    ret
3:  cmp w9, #TAG_COMPOUND
    b.ne 7f
    CSTR x1, "min_inclusive"
    mov x2, #0
    bl tr_getn
    mov w21, w0
    cbz w1, 7f
    mov x0, x19
    CSTR x1, "max_inclusive"
    mov x2, #0
    bl tr_getn
    mov w22, w0
    cbz w1, 7f
5:  cmp w21, w22
    b.gt 8f
    tbnz w21, #31, 8f
    cmp w22, #15
    b.gt 8f
    stp w21, w22, [x20]
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; tr_sd(x0 SD *out, x1 const NV *data) -> w0 1, 0 when it is no SpawnData (S SpawnData::decode)
.set T_NV, 0
.set T_NV2, 48
.set T_NI, 96
.set T_NAME, 128
tr_sd:
    ENTER T_NAME+NAMEROOM
    mov x19, x0
    mov x20, x1
    mov w22, #0                     ; SDB_
    mov x1, #SD_SIZE
    bl _bzero
    mov w9, #-1
    str w9, [x19, #SD_TYPE]
    mov w9, #15
    stp wzr, w9, [x19, #SD_LIM]
    stp wzr, w9, [x19, #SD_LIM+8]
    fmov s0, #1.0
    str s0, [x19, #SD_SCALE]
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    add x0, x19, #SD_ENT
    mov x1, x20
    CSTR x2, "entity"
    bl tr_get
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    mov x0, sp
    mov x1, x20
    CSTR x2, "custom_spawn_rules"
    bl tr_get
    cbz w0, 2f
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    orr w22, w22, #1<<SDB_RULES
.macro SDLIM key, at
    add x0, sp, #T_NV2
    mov x1, sp
    CSTR x2, "\key"
    bl tr_get
    cbz w0, 77f
    add x0, sp, #T_NV2
    add x1, x19, #\at
    bl tr_limit
    cbz w0, 8f
77:
.endm
    SDLIM block_light_limit, SD_LIM
    SDLIM sky_light_limit, SD_LIM+8
2:  add x0, x19, #SD_EQ
    mov x1, x20
    CSTR x2, "equipment"
    bl tr_get
    cbz w0, 3f
    orr w22, w22, #1<<SDB_EQ
3:  mov x0, sp                      ; how many entries it has
    add x1, x19, #SD_ENT
    bl _nbtr_iter
    mov w23, #0
31: mov x0, sp
    add x1, sp, #T_NV2
    bl _nbtr_next
    cbz w0, 32f
    add w23, w23, #1
    b 31b
32: mov x0, sp
    add x1, x19, #SD_ENT
    CSTR x2, "id"
    bl tr_get
    cbz w0, 5f
    mov x0, sp
    add x1, sp, #T_NAME
    bl tr_ident
    cbz x0, 5f
    bl _ent_find
    str w0, [x19, #SD_TYPE]
    orr w22, w22, #1<<SDB_ID
    cmp w23, #1
    b.ne 4f
    orr w22, w22, #1<<SDB_ONLY
    b 7f
4:  ldr w9, [x19, #SD_TYPE]         ; a slime's box (S cube_scale)
    ADR x10, tr_ids
    ldp w11, w12, [x10, #I_SLIME]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    b.ne 5f
    add x0, x19, #SD_ENT
    CSTR x1, "Size"
    mov x2, #0
    bl tr_getn
    add w0, w0, #1
    cmp w0, #1
    csinc w0, w0, wzr, ge
    mov w9, #127
    cmp w0, w9
    csel w0, w0, w9, lt
    scvtf s0, w0
    str s0, [x19, #SD_SCALE]
5:  mov x0, sp
    add x1, x19, #SD_ENT
    CSTR x2, "Pos"
    bl tr_get
    ldr w9, [sp, #NV_COUNT]
    cmp w0, #TAG_LIST
    ccmp w9, #3, #0, eq
    b.ne 7f
    add x0, sp, #T_NI
    mov x1, sp
    bl _nbtr_iter
    add x24, x19, #SD_POS
    mov w23, #3
6:  add x0, sp, #T_NI
    add x1, sp, #T_NV2
    bl _nbtr_next
    sub w9, w0, #TAG_BYTE
    cmp w9, #TAG_DOUBLE-TAG_BYTE
    b.hi 7f
    add x0, sp, #T_NV2
    bl _nbtr_num
    str d0, [x24], #8
    subs w23, w23, #1
    b.ne 6b
    orr w22, w22, #1<<SDB_POS
7:  str w22, [x19, #SD_FLAGS]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; tr_pick(x0 NV *out, x1 const NV *list of {data, weight}, w2 1 = the data is a SpawnData, 3 = only say whether there is one: 1 or 0, x19 LVL*) -> w0 which one by weight, out
; its data; -1 for none, then nothing is drawn (S weighted_index)
.set PK_NI, 0
.set PK_EL, 32
.set PK_DATA, 80
.set PK_SD, 128
.set PK_SIZE, PK_SD+SD_SIZE
tr_pick:
    ENTER PK_SIZE
    mov x20, x0
    mov x21, x1
    mov w26, w2
    mov w22, #-1                    ; first the sum
1:  mov x0, sp
    mov x1, x21
    bl _nbtr_iter
    mov w23, #-1
    mov w24, #0
2:  mov x0, sp
    add x1, sp, #PK_EL
    bl _nbtr_next
    cbz w0, 5f
    add w23, w23, #1
    cmp w0, #TAG_COMPOUND
    b.ne 2b
    add x0, sp, #PK_EL
    CSTR x1, "weight"
    mov x2, #0
    bl tr_getn
    cmp w0, #0
    b.le 2b                         ; without weight it is never the one
    mov w25, w0
    add x0, sp, #PK_DATA
    add x1, sp, #PK_EL
    CSTR x2, "data"
    bl tr_get
    tbz w26, #0, 3f
    cbz w0, 2b
    add x0, sp, #PK_SD
    add x1, sp, #PK_DATA
    bl tr_sd
    cbz w0, 2b
    b 4f
3:  cmp w0, #TAG_STRING
    b.ne 2b
4:  add w24, w24, w25
    tbnz w22, #31, 2b
    subs w22, w22, w25
    b.pl 2b
    add x9, sp, #PK_DATA
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    stp q0, q1, [x20]
    str q2, [x20, #32]
    mov w0, w23
    LEAVE
5:  tbz w26, #1, 51f
    cmp w24, #0
    cset w0, ne
    LEAVE
51: tbz w22, #31, 6f
    cbz w24, 6f
    mov w1, w24
    bl tr_int
    mov w22, w0
    b 1b
6:  mov w0, #-1
    LEAVE

; draws of the level's random. x19 LVL*
; tr_int(w1 bound) -> w0, tr_dbl() -> d0, tr_flt() -> s0
tr_int:
    add x0, x19, #LVL_RNG
    b _lr_bound
tr_dbl:
    add x0, x19, #LVL_RNG
    b _lr_double
tr_flt:
    add x0, x19, #LVL_RNG
    b _lr_float
; tr_tri(d0 middle, d1 deviation) -> d0 (RandomSource.triangle)
tr_tri:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    bl tr_dbl
    str d0, [sp, #32]
    bl tr_dbl
    ldr d2, [sp, #32]
    fsub d0, d2, d0
    ldp d2, d1, [sp, #16]
    fmul d0, d0, d1
    fadd d0, d2, d0
    ldp x29, x30, [sp], #48
    ret

; tr_place(x27 SD*, w26 range) -> d8-d10: where the entity goes, its own place or one at random. Those registers change
tr_place:
    ldr w9, [x27, #SD_FLAGS]
    tbz w9, #SDB_POS, 1f
    ldp d8, d9, [x27, #SD_POS]
    ldr d10, [x27, #SD_POS+16]
    ret
1:  str x30, [sp, #-16]!
    ldr w0, [x20, #BE_POS]
    bl 2f
    fmov d8, d0
    mov w1, #3
    bl tr_int
    ldr w9, [x20, #BE_POS+4]
    add w9, w9, w0
    sub w9, w9, #1
    scvtf d9, w9
    ldr w0, [x20, #BE_POS+8]
    bl 2f
    fmov d10, d0
    ldr x30, [sp], #16
    ret
2:  stp x29, x30, [sp, #-32]!       ; one side: (nextDouble - nextDouble) * range from the middle
    mov x29, sp
    str w0, [sp, #16]
    bl tr_dbl
    str d0, [sp, #24]
    bl tr_dbl
    ldr d1, [sp, #24]
    fsub d0, d1, d0
    scvtf d1, w26
    fmul d0, d0, d1
    ldr w9, [sp, #16]
    scvtf d1, w9
    fadd d0, d1, d0
    fmov d1, #0.5
    fadd d0, d0, d1
    ldp x29, x30, [sp], #32
    ret
; tr_snap(w25 type, d8-d10): a shulker sits in its block (S entity_position). Leaf
tr_snap:
    ADR x9, tr_ids
    ldr w9, [x9, #I_SHULKER]
    cmp w9, w25
    b.ne 1f
    fmov d0, #0.5
    frintm d8, d8
    fadd d8, d8, d0
    fadd d9, d9, d0
    frintm d9, d9
    frintm d10, d10
    fadd d10, d10, d0
1:  ret
; tr_lit(x27 SD*, x0 const i32 block[3]) -> w0 1 when the light there is what the data asks for (S valid_position)
tr_lit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldp w1, w2, [x0]
    ldr w3, [x0, #8]
    mov x0, x19
    bl _lvl_light
    str w0, [sp, #16]
    bl _bx_darken
    ldr w9, [sp, #16]
    and w10, w9, #15
    lsr w9, w9, #4
    subs w9, w9, w0
    csel w9, w9, wzr, gt
    ldp w11, w12, [x27, #SD_LIM]
    cmp w10, w11
    ccmp w10, w12, #0, ge
    cset w0, le
    ldp w11, w12, [x27, #SD_LIM+8]
    cmp w9, w11
    ccmp w9, w12, #0, ge
    csel w0, w0, wzr, le
    ldp x29, x30, [sp], #32
    ret
; tr_ismob(w0 entity type) -> w0 1
tr_ismob:
    str x30, [sp, #-16]!
    bl _spawn_species
    ldr w9, [x0, #SP_FLAGS_]
    tst w9, #SPF_KNOWN_
    cset w0, ne
    ldr x30, [sp], #16
    ret
; tr_setup(): spawn.s's checks look at this level now
tr_setup:
    ADR x9, _ent_g
    ldr x1, [x9, #G_PLAYER]         ; PL_POS is its first field
    mov x0, x19
    cmp x1, #0
    cset w2, ne
    b _spawn_setup

; tr_make(x0 const SD*, w1 RS_, d0-d2 feet, s3 yaw; x19 LVL*) -> x0 EN* or 0: the entity of the data. Only an id: a new mob as any
; spawner makes it; else it is read from the data as from a saved chunk (GS plan_spawner_mob, add_planned)
.set MK_NW, 0
.set MK_NI, 32
.set MK_NV, 64
.set MK_ROOT, 112
.set MK_SIZE, 160
tr_make:
    ENTER MK_SIZE
    mov x20, x0
    mov w22, w1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov s11, s3
    mov x24, #0
    ldr w21, [x20, #SD_TYPE]
    mov w0, w21
    bl tr_ismob
    mov w23, w0
    cbz w0, 3f
    ldr w9, [x20, #SD_FLAGS]
    tbz w9, #SDB_ONLY, 3f
    mov x0, x19
    mov w1, w21
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_spawn
    mov x24, x0
    cbz x0, 9f
    fmov s0, s11
    bl 8f
    cmp w22, #RS_TRIAL
    b.ne 1f
    ldr w9, [x24, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x24, #EN_FLAGS]
1:  mov x0, x24
    mov x1, x19
    mov w2, w22
    mov x3, #0
    bl _spawn_finalize_any
    ADR x9, tr_ids
    ldr w9, [x9, #I_SHULKER]
    cmp w9, w21
    b.ne 7f
    movi d0, #0                     ; Shulker.finalizeSpawn faces it south
    bl 8f
    b 7f
8:  stp s0, s0, [x24, #EN_HEADYAW]
    str s0, [x24, #EN_YAW]
    str s0, [x24, #EN_PYAW]
    stp s0, s0, [x24, #EN_PHEADYAW]
    ret
3:  mov x0, sp                      ; the data with the place in it
    bl tr_nwopen
    add x0, sp, #MK_NI
    add x1, x20, #SD_ENT
    bl _nbtr_iter
4:  add x0, sp, #MK_NI
    add x1, sp, #MK_NV
    bl _nbtr_next
    cbz w0, 5f
.irp k, id, Pos, Rotation
    add x0, sp, #MK_NV
    CSTR x1, "\k"
    bl tr_keyis
    cbnz w0, 4b
.endr
    cmp w22, #RS_TRIAL
    b.ne 41f
    add x0, sp, #MK_NV
    CSTR x1, "PersistenceRequired"
    bl tr_keyis
    cbnz w0, 4b
41: mov x0, sp
    add x1, sp, #MK_NV
    bl _save_entry
    b 4b
5:  mov w0, w21
    bl tr_typename
    mov x2, x0
    mov x0, sp
    CSTR x1, "id"
    bl _nbtw_string
    mov x0, sp
    CSTR x1, "Pos"
    mov w2, #TAG_DOUBLE
    mov w3, #3
    bl _nbtw_list
.irp r, d8, d9, d10
    mov x0, sp
    mov x1, #0
    fmov d0, \r
    bl _nbtw_double
.endr
    mov x0, sp
    CSTR x1, "Rotation"
    mov w2, #TAG_FLOAT
    mov w3, #2
    bl _nbtw_list
    mov x0, sp
    mov x1, #0
    fmov s0, s11
    bl _nbtw_float
    mov x0, sp
    mov x1, #0
    movi d0, #0
    bl _nbtw_float
    cmp w22, #RS_TRIAL
    ccmp w23, #0, #4, eq
    b.eq 6f
    mov x0, sp
    CSTR x1, "PersistenceRequired"
    mov w2, #1
    bl _nbtw_byte
6:  mov x0, sp
    bl _nbtw_end
    add x0, sp, #MK_ROOT
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    mov x0, x19
    add x1, sp, #MK_ROOT
    bl _entsave_summon
    cmn x0, #1                      ; one with its UUID is here already
    csel x24, x0, xzr, ne
    mov x0, sp
    bl _nbtw_free
    cbz x24, 9f
7:  cbz w23, 9f
    ldr w9, [x20, #SD_FLAGS]
    tbz w9, #SDB_EQ, 9f
    mov x0, x24
    add x1, x20, #SD_EQ
    bl tr_equip
9:  mov x0, x24
    LEAVE
; tr_typename(w0 entity type) -> x0 its identifier
tr_typename:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #SEC_ENTTYPES
    add x1, sp, #32
    bl _pack_sec
    ldr w9, [sp, #16]
    mov w10, #ET_SIZE
    umaddl x9, w9, w10, x0
    ldr w0, [x9, #ET_NAME]
    ldp x29, x30, [sp], #48
    b _pack_str

; tr_equip(x0 EN*, x1 const NV *equipment; x19 LVL*): Mob.equip(EquipmentTable): what the loot table gives goes where it is worn, each
; place once, with the table's drop chances (game/mobs/mob_gear.rs equip_from_table)
.set EQ_LC, 0
.set EQ_LE, LC_SIZE
.set EQ_NV, EQ_LE+LE_SIZE_
.set EQ_NV2, EQ_NV+NV_SIZE
.set EQ_CTX, EQ_NV2+NV_SIZE         ; EN*, u32 places done, u32 chances there are, f32[8]
.set EQ_NAME, EQ_CTX+48
.set EQ_SIZE, EQ_NAME+NAMEROOM
tr_equip:
    ENTER EQ_SIZE
    mov x20, x0
    mov x21, x1
    add x0, sp, #EQ_NV
    CSTR x2, "loot_table"
    bl tr_get
    add x0, sp, #EQ_NV
    add x1, sp, #EQ_NAME
    bl tr_ident
    cbz x0, 9f
    bl _loot_find
    mov w22, w0
    tbnz w0, #31, 9f
    add x23, sp, #EQ_CTX
    str x20, [x23]
    mov w24, #0                     ; chances there are
    add x0, sp, #EQ_NV
    mov x1, x21
    CSTR x2, "slot_drop_chances"
    bl tr_get
    cbz w0, 3f
    cmp w0, #TAG_COMPOUND
    b.eq 1f
    sub w9, w0, #TAG_BYTE           ; one for all, else the whole table counts for nothing
    cmp w9, #TAG_DOUBLE-TAG_BYTE
    b.hi 9f
    add x0, sp, #EQ_NV
    bl _nbtr_num
    fcvt s0, d0
    dup v0.4s, v0.s[0]
    stp q0, q0, [x23, #16]
    mov w24, #255
    b 3f
1:  ADR x25, tr_slots
    mov w26, #0
2:  add x0, sp, #EQ_NV2
    add x1, sp, #EQ_NV
    mov x2, x25
    bl tr_get
    sub w9, w0, #TAG_BYTE
    cmp w9, #TAG_DOUBLE-TAG_BYTE
    b.hi 21f
    add x0, sp, #EQ_NV2
    bl _nbtr_num
    fcvt s0, d0
    add x9, x23, #16
    str s0, [x9, w26, uxtw #2]
    mov w9, #1
    lsl w9, w9, w26
    orr w24, w24, w9
21: add x25, x25, #9
    add w26, w26, #1
    cmp w26, #8
    b.ne 2b
3:  stp wzr, w24, [x23, #8]
    mov x0, sp
    bl _loot_ctx_init
    str x19, [sp, #LC_LEVEL]
    ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    stp d0, d1, [sp, #LC_POS]
    str d2, [sp, #LC_POS+16]
    mov w9, #LCF_POS
    str w9, [sp, #LC_FLAGS]
    add x0, sp, #EQ_LE
    mov x1, x20
    bl _loot_entity
    add x9, sp, #EQ_LE
    str x9, [sp, #LC_THIS]
    bl _sv_seqs
    str x0, [sp, #LC_SEQS]
    mov x0, sp
    mov w1, w22
    ADR x2, 5f
    mov x3, x23
    bl _loot_run
9:  LEAVE
5:  ENTER                           ; (ctx, const SK*): one of it goes on
    mov x19, x0
    mov x20, x1
    ldr w0, [x20, #SK_ITEM]
    bl _item_rec
    ldrb w9, [x0, #IT_EQSLOT]
    ADR x10, tr_eqslot
    ldrb w21, [x10, w9, uxtw]
    ldr w9, [x19, #8]
    lsr w10, w9, w21
    tbnz w10, #0, 9f
    mov w10, #1
    lsl w10, w10, w21
    orr w9, w9, w10
    str w9, [x19, #8]
    cmp w21, #6                     ; body and saddle: the animals keep those elsewhere
    b.hs 9f
    ldr x0, [x19]
    add x0, x0, #EN_EQUIP
    SKAT x0, x0, x21
    mov x1, x20
    bl _item_copy
    ldr w9, [x19, #12]
    lsr w9, w9, w21
    tbz w9, #0, 9f
    add x9, x19, #16
    ldr s0, [x9, w21, uxtw #2]
    ldr x0, [x19]
    mov w1, w21
    bl _gear_set_chance
9:  LEAVE
.section __TEXT,__const
tr_slots:                           ; EN_EQUIP's order, 9 bytes each (drops.rs SLOTS)
.irp n, "mainhand", "offhand\0", "feet\0\0\0\0", "legs\0\0\0\0", "chest\0\0\0", "head\0\0\0\0", "body\0\0\0\0", "saddle\0\0"
    .asciz "\n"
.endr
tr_eqslot: .byte 0, 2, 3, 4, 5, 6, 1, 7     ; EN_EQUIP's place by IT_EQSLOT
.text
.p2align 2

; ================================================================ the block entities

; tr_near(x0 BE*, w1 range) -> w0 1 when a living player, no spectator, is closer to its middle; any for a negative range
; (hasNearbyAlivePlayer). Leaf, x0 stays in x15
tr_near:
    mov x15, x0
    mov w0, #0
    ADR x9, _ent_g
    ldp x10, x11, [x9, #G_PLAYER]
    cbz x10, 9f
    ldr x12, [x9, #G_PLEVEL]
    ldr x13, [x15, #BE_LEVEL]
    cmp x12, x13
    b.ne 9f
    ldr w12, [x9, #G_PFLAGS]        ; survive.s keeps them, which does not run in a server's world
    ldr w13, [x13, #LVL_AUTH]
    cbnz w13, 2f
    ldr w12, [x10, #PL_MODE]
    cmp w12, #GM_SPECTATOR
    mov w12, #EPF_SPECTATOR
    csel w12, w12, wzr, eq
2:  tst w12, #EPF_SPECTATOR
    b.ne 9f
    cbz x11, 1f
    ldr s0, [x11, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 9f
1:  tbnz w1, #31, 8f
    ldp d0, d1, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    ldp w12, w13, [x15, #BE_POS]
    ldr w14, [x15, #BE_POS+8]
    fmov d6, #0.5
    scvtf d3, w12
    scvtf d4, w13
    scvtf d5, w14
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    scvtf d3, w1
    fmul d3, d3, d3
    fcmp d0, d3
    cset w0, mi
9:  ret
8:  mov w0, #1
    ret
; tr_rule(w0 index) -> w0 1 when that game rule is on. Leaf
tr_rule:
    tbnz w0, #31, 1f
    ADR x9, _sv_rules
    ldr w0, [x9, w0, uxtw #2]
    cmp w0, #0
    cset w0, ne
    ret
1:  mov w0, #1
    ret

; _trial_be_tick(BE*): from _sculk_be_tick for everything else that is only saved data
FN _trial_be_tick
    ldr w9, [x0, #BE_TYPE]
    ADR x10, tr_types
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    cmp w9, w11
    b.eq sp_tick
    cmp w9, w13
    b.eq vt_tick
    cmp w9, w12
    b.eq tl_tick
    b _sulfur_be_tick
; _trial_be_free(BE*): its record goes. From _sculk_be_free
FN _trial_be_free
    ldr w9, [x0, #BE_TYPE]
    ADR x10, tr_types
    ldp w11, w12, [x10]
    ldp w13, w15, [x10, #8]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    ccmp w9, w13, #4, ne
    ccmp w9, w15, #4, ne
    b.ne 4f
    ldr x10, [x0, #TR_PREV]
    cbz x10, 5f
    ldr x14, [x0, #TR_NEXT]
    str x14, [x10]
    stp xzr, xzr, [x0, #TR_PREV]
    cbz x14, 5f
    str x10, [x14, #TR_PREV]
5:  cmp w9, w15
    b.eq 1f                         ; potent sulfur has no record
    ldr x10, [x0, #TR_PTR]
    str xzr, [x0, #TR_PTR]
    cbz x10, 1f
    mov w14, #SM_SPIN
    mov w15, #TL_SPIN
    cmp w9, w12
    csel w14, w15, w14, eq
    mov w15, #VR_SPIN               ; two floats and the start of the key: only the floats are read again
    cmp w9, w13
    csel w14, w15, w14, eq
    ldr q0, [x10, w14, uxtw]
    str q0, [x0, #TR_KEEP]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x10, [sp, #16]
    mov x0, x10
    cmp w9, w11
    b.eq 2f
    cmp w9, w12
    b.eq 21f
    bl vt_free
    b 3f
21: bl tl_free
    b 3f
2:  ldr x0, [x0, #SM_NEXT]
    bl _rt_free
3:  ldr x0, [sp, #16]
    bl _rt_free
    ldp x29, x30, [sp], #32
1:  ret
4:  b _cb_be_free
; _trial_be_save(BE*): brings BE_RAW up to date. From _sculk_be_save. What never ran is saved as it was
FN _trial_be_save
    ldr x9, [x0, #TR_PTR]
    ldr w10, [x0, #BE_TYPE]
    ADR x11, tr_types
    ldp w12, w13, [x11]
    ldr w14, [x11, #8]
    mov x3, x0
    cmp w10, w12
    b.eq 1f
    cmp w10, w13
    b.eq 2f
    cmp w10, w14
    b.ne 10f
    cbz x9, 9f
    ADR x1, vt_keys
    ADR x2, vt_write
    b _bg_rawput
2:  cbz x9, 9f
    ADR x1, tl_keys
    ADR x2, tl_write
    b _bg_rawput
1:  cbz x9, 9f
    ADR x1, sp_keys
    ADR x2, sp_write
    b _bg_rawput
9:  ret
10: b _cb_be_save

; tr_enter(x20 BE*) -> x19, x23, x28; w0 1 when it runs here: the level is this game's, its chunk lit and near enough
tr_enter:
    ldr x19, [x20, #BE_LEVEL]
    mov w0, #0
    cbz x19, 1f
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 1f
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    PK x23, w9, w10, w11
    asr w1, w9, #4
    asr w2, w11, #4
    b _sculk_ticking
1:  ret

; ================================================================ the monster spawner

.section __TEXT,__const
sp_keys:
.irp k, Delay, MinSpawnDelay, MaxSpawnDelay, SpawnCount, MaxNearbyEntities, RequiredPlayerRange, SpawnRange, SpawnData
    .asciz "\k"
.endr
    .byte 0
sp_potkey: .asciz "SpawnPotentials"
    .byte 0
.text
.p2align 2

; sp_setnext(x0 blob, w1 which potential or -1; x21): what comes next
sp_setnext:
    ENTER SD_SIZE+NV_SIZE
    ldr x9, [x21, #SM_NEXT]
    str x0, [x21, #SM_NEXT]
    str w1, [x21, #SM_NXI]
    mov x20, x0
    mov x0, x9
    bl _rt_free
    add x0, sp, #SD_SIZE
    mov x1, x20
    bl tr_view
    mov x0, sp
    add x1, sp, #SD_SIZE
    bl tr_sd
    ldr w9, [sp, #SD_TYPE]
    str w9, [x21, #SM_TYPE]
    LEAVE

; sp_open(x20 BE*) -> x0 its record, read once (S Spawner::load)
sp_open:
    ldr x0, [x20, #TR_PTR]
    cbz x0, 1f
    ret
1:  ENTER 2*NV_SIZE+SD_SIZE
    mov x0, #SM_SIZE
    bl _rt_alloc
    mov x21, x0
    str x0, [x20, #TR_PTR]
    ldr q0, [x20, #TR_KEEP]
    str q0, [x21, #SM_SPIN]
    mov w9, #-1
    stp w9, wzr, [x21, #SM_NXI]
    str w9, [x21, #SM_TYPE]
    mov x0, sp
    ldr x1, [x20, #BE_RAW]
    bl tr_view
.macro SPNUM key, default, at
    mov x0, sp
    CSTR x1, "\key"
    mov x2, #\default
    bl tr_getn
    str w0, [x21, #\at]
.endm
    SPNUM Delay, 20, SM_DELAY
    SPNUM MinSpawnDelay, 200, SM_MIN
    SPNUM MaxSpawnDelay, 800, SM_MAX
    SPNUM SpawnCount, 4, SM_COUNT
    SPNUM MaxNearbyEntities, 6, SM_NEARBY
    SPNUM RequiredPlayerRange, 16, SM_PRANGE
    SPNUM SpawnRange, 4, SM_RANGE
    ldrsh w9, [x21, #SM_DELAY]
    str w9, [x21, #SM_DELAY]
    str w9, [x21, #SM_CDELAY]
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "SpawnData"
    bl tr_get
    cbz w0, 2f
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl tr_sd
    cbz w0, 2f
    add x0, sp, #NV_SIZE
    bl tr_blob
    mov w1, #-1
    bl sp_setnext
2:  add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "SpawnPotentials"
    bl tr_get
    cmp w0, #TAG_LIST
    b.eq 9f
    ; none: the next one alone, and it is the same thing as that
    ldr x22, [x21, #SM_NEXT]
    cbnz x22, 3f
    bl tr_empty
    mov x22, x0
    b 4f
3:  str wzr, [x21, #SM_NXI]
4:  mov x0, x20
    ADR x1, sp_potkey
    ADR x2, 5f
    mov x3, x22
    bl _bg_rawput
    ldr x9, [x21, #SM_NEXT]
    cbnz x9, 9f
    mov x0, x22
    bl _rt_free
9:  mov x0, x21
    LEAVE
5:  ENTER                           ; (NW*, blob): a list of it alone
    mov x19, x0
    mov x20, x1
    ADR x1, sp_potkey
    mov w2, #TAG_COMPOUND
    mov w3, #1
    bl _nbtw_list
    mov x0, x19
    mov x1, x20
    mov w2, #1
    bl sp_wrpot
    LEAVE
; sp_wrpot(x0 NW*, x1 blob, w2 weight): one entry of the list
sp_wrpot:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x1, #0
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "data"
    mov x2, x20
    bl tr_wrblob
    mov x0, x19
    CSTR x1, "weight"
    mov w2, w21
    bl _nbtw_int
    mov x0, x19
    bl _nbtw_end
    LEAVE
; sp_write(NW*, BE*): for _bg_rawput (S Spawner::save). The potentials are up to date in BE_RAW all the time
sp_write:
    ENTER
    mov x19, x0
    ldr x21, [x1, #TR_PTR]
    ADR x20, sp_keys
    mov w22, #0
1:  mov x0, x19
    mov x1, x20
    ldrsh w2, [x21, x22]
    bl _nbtw_short
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    add w22, w22, #4
    cmp w22, #SM_RANGE
    b.le 1b
    ldr x2, [x21, #SM_NEXT]
    cbz x2, 2f
    mov x0, x19
    mov x1, x20                     ; SpawnData comes last in sp_keys
    bl tr_wrblob
2:  LEAVE

; sp_random() -> w0 1: one of the potentials is the next one now
sp_random:
    ENTER 2*NV_SIZE
    mov x0, sp
    mov x1, x20
    ADR x2, sp_potkey
    bl _bg_rawget
    cbz w0, 8f
    add x0, sp, #NV_SIZE
    mov x1, sp
    mov w2, #1
    bl tr_pick
    tbnz w0, #31, 8f
    mov w22, w0
    add x0, sp, #NV_SIZE
    bl tr_blob
    mov w1, w22
    bl sp_setnext
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; sp_next(): something is the next one (getOrCreateNextSpawnData)
sp_next:
    ldr x9, [x21, #SM_NEXT]
    cbnz x9, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl sp_random
    cbnz w0, 1f
    bl tr_empty
    mov w1, #-1
    bl sp_setnext
1:  ldr w9, [x21, #SM_DELAY]
    str w9, [x21, #SM_CDELAY]
    mov x0, x20
    bl _lvl_be_changed
    ldp x29, x30, [sp], #16
2:  ret
; sp_delay(): BaseSpawner.delay: when and what comes next
sp_delay:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp w9, w10, [x21, #SM_MIN]
    mov w0, #0
    subs w1, w10, w9
    b.le 1f
    bl tr_int
1:  ldr w9, [x21, #SM_MIN]
    add w0, w0, w9
    str w0, [x21, #SM_DELAY]
    bl sp_random
    ldr w9, [x21, #SM_MIN]          ; block event 1
    str w9, [x21, #SM_CDELAY]
    ldp x29, x30, [sp], #16
    mov x0, x20
    b _lvl_be_changed

; the tick of the spawner x0. One without a player near costs a few comparisons
sp_tick:
    ldr x11, [x0, #TR_PTR]
    cbz x11, 1f
    str x30, [sp, #-16]!
    ldr w1, [x11, #SM_PRANGE]
    bl tr_near
    ldr x30, [sp], #16
    cbnz w0, 2f
    ldr x11, [x15, #TR_PTR]
    ldr d0, [x11, #SM_SPIN]
    str d0, [x11, #SM_OSPIN]
    ret
2:  mov x0, x15
1:  ENTER
    mov x20, x0
    bl tr_enter
    cbz w0, 9f
    bl sp_open
    mov x21, x0
    mov x0, x20
    ldr w1, [x21, #SM_PRANGE]
    bl tr_near
    cbz w0, 9f
    ADR x9, tr_ids
    ldr w0, [x9, #I_WORK]
    bl tr_rule
    cbz w0, 3f
    bl sp_server
3:  bl sp_client
9:  LEAVE

; sp_server(): a player is near and the rule is on (S server_tick)
.set TS_SD, 0
.set TS_NV, 160
.set TS_BOX, 208
.set TS_BLK, TS_BOX+48              ; i32[3]
.set TS_YAW, TS_BLK+12
.set TS_OUT, TS_BLK+16              ; EN*[TS_MAX]
.set TS_MAX, 64
.set TS_SIZE, TS_OUT+8*TS_MAX
sp_server:
    ldr w9, [x21, #SM_DELAY]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x21, #SM_DELAY]
    ret
1:  ENTER TS_SIZE
    ldr w9, [x21, #SM_DELAY]
    cmn w9, #1
    b.ne 2f
    bl sp_delay
    ldr w9, [x21, #SM_DELAY]
    cmp w9, #0
    b.le 2f
    sub w9, w9, #1
    str w9, [x21, #SM_DELAY]
    b 99f
2:  bl sp_next
    add x0, sp, #TS_NV
    ldr x1, [x21, #SM_NEXT]
    bl tr_view
    mov x27, sp
    mov x0, sp
    add x1, sp, #TS_NV
    bl tr_sd
    mov w22, #0                     ; made any
    ldr w24, [x21, #SM_COUNT]
    ldr w25, [x27, #SD_TYPE]
    ldr w26, [x21, #SM_RANGE]
    bl tr_setup
3:  subs w24, w24, #1
    b.mi 8f
    tbnz w25, #31, 81f              ; no such entity
    bl tr_place
    mov w0, w25
    mov w1, #1
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _spawn_clear
    cbz w0, 3b
    fcvtms w9, d8
    fcvtms w10, d9
    fcvtms w11, d10
    add x12, sp, #TS_BLK
    stp w9, w10, [x12]
    str w11, [x12, #8]
    ldr w9, [x27, #SD_FLAGS]
    tbz w9, #SDB_RULES, 4f
    mov w0, w25
    bl _spawn_species
    ldr w9, [x0, #SP_FLAGS_]
    ldr w10, [x19, #LVL_DIFFICULTY]
    cbnz w10, 31f
    tbnz w9, #0, 3b                 ; SPF_HOSTILE in peaceful
31: add x0, sp, #TS_BLK
    bl tr_lit
    cbz w0, 3b
    b 5f
4:  mov w0, w25                     ; what is no mob has no rule
    bl tr_ismob
    cbz w0, 5f
    mov w0, w25
    add x12, sp, #TS_BLK
    ldp w1, w2, [x12]
    ldr w3, [x12, #8]
    mov w4, #RS_SPAWNER
    bl _spawn_rules
    cbz w0, 3b
5:  ADR x9, tr_ids
    ldr w9, [x9, #I_PLAYER]
    cmp w9, w25
    b.eq 81f
    bl 7f                           ; too many of them around already
    ldr w9, [x21, #SM_NEARBY]
    cmp w0, w9
    b.ge 81f
    bl tr_flt
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    fmul s0, s0, s1
    str s0, [sp, #TS_YAW]
    bl tr_snap
    mov w0, w25
    bl tr_ismob
    mov w23, w0
    cbz w0, 6f
    ldr w9, [x27, #SD_FLAGS]
    mvn w9, w9
    ubfx w1, w9, #SDB_RULES, #1     ; with light rules the ground does not matter
    mov w0, w25
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldr s3, [x27, #SD_SCALE]
    bl _spawn_fits
    cbz w0, 3b
6:  mov x0, x27
    mov w1, #RS_SPAWNER
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldr s3, [sp, #TS_YAW]
    bl tr_make
    cbz x0, 81f                     ; the level would not take it
    mov x22, x0
    mov x0, x19                     ; flames around the block
    mov w1, #2004
    ldp w2, w3, [x20, #BE_POS]
    ldr w4, [x20, #BE_POS+8]
    mov w5, #0
    bl _lvl_event
    mov x0, x22
    add x1, sp, #TS_BLK
    bl tr_placed
    cbz w23, 3b
    ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS+16]
    ldp s3, s4, [x22, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    bl _pt_poof
    b 3b
8:  cbz x22, 99f
81: bl sp_delay
99: LEAVE
7:  str x30, [sp, #-16]!            ; -> w0 entities of the type's class in the block's box grown by the range
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    scvtf d3, w26
    fmov d4, #1.0
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d5, d0, d4
    fadd d6, d1, d4
    fadd d7, d2, d4
    fsub d0, d0, d3
    fsub d1, d1, d3
    fsub d2, d2, d3
    fadd d5, d5, d3
    fadd d6, d6, d3
    fadd d7, d7, d3
    add x1, sp, #16+TS_BOX
    stp d0, d1, [x1]
    stp d2, d5, [x1, #16]
    stp d6, d7, [x1, #32]
    mov x0, x19
    add x2, sp, #16+TS_OUT
    mov w3, #TS_MAX
    bl _ent_in_box
    str w0, [sp, #8]
    mov w0, w25
    bl tr_boat
    add x1, sp, #16+TS_OUT
    ldr w2, [sp, #8]
    mov w3, w25
    bl tr_count
    ldr x30, [sp], #16
    ret
; tr_count(w0 tr_boat of the type, x1 EN *const *list, w2 n, w3 type) -> w0 how many of the list are of its class
tr_count:
    ENTER
    mov w19, w0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, #0
1:  cbz w21, 3f
    sub w21, w21, #1
    ldr x9, [x20], #8
    ldp w0, w10, [x9, #EN_TYPE]
    tst w10, #EF2_REMOVED
    b.ne 1b
    cmp w0, w22
    b.eq 2f
    cbz w19, 1b
    bl tr_boat
    cmp w0, w19
    b.ne 1b
2:  add w23, w23, #1
    b 1b
3:  mov w0, w23
    LEAVE
; tr_boat(w0 entity type) -> w0 1 a boat, 2 a boat with a chest, 0 anything else: the boats of all woods are one class and
; those with chests another, each raft its own (natural_spawning.rs spawner_non_mobs). Reads the name: only spawners of
; boats ask for more than one type
tr_boat:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w1, w0
    CSTR x0, "minecraft:entity_type"
    bl _reg_name
    cbz x0, 9f
    str x0, [sp, #16]
    bl _strlen
    cmp x0, #11
    b.lo 8f
    ldr x9, [sp, #16]
    add x9, x9, x0
    ldur w10, [x9, #-5]
    ldrb w11, [x9, #-1]
    MOV32 w12, 0x616f625f           ; "_boa"
    cmp w10, w12
    sub w11, w11, #'t'
    ccmp w11, #0, #0, eq
    b.ne 8f
    ldur x10, [x9, #-10]
    MOV64 x12, 0x6f625f7473656863   ; "chest_bo"
    cmp x10, x12
    cset w0, eq
    add w0, w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret
; tr_placed(x0 EN*, x1 const i32 block[3]): the game event of an entity that was put there
tr_placed:
    mov x2, x0
    ldp w9, w10, [x1]
    ldr w11, [x1, #8]
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x0, x19
    mov w1, #GE_entity_place
    mov x3, #0
    mov w4, #-1
    b _ge_post

; sp_client(): flames, and the mob inside turns (S client_tick)
sp_client:
    ldr w9, [x21, #SM_TYPE]
    tbnz w9, #31, 1f
    ADR x10, tr_ids
    ldr w10, [x10, #I_PLAYER]
    cmp w9, w10
    b.ne 2f
1:  ret
2:  ENTER
    ADR x22, tr_rng
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    scvtf d8, w9
    scvtf d9, w10
    scvtf d10, w11
    mov x0, x22
    bl _lr_double
    fadd d8, d8, d0
    mov x0, x22
    bl _lr_double
    fadd d9, d9, d0
    mov x0, x22
    bl _lr_double
    fadd d10, d10, d0
    ldr w9, [x21, #SM_CDELAY]
    cmp w9, #0
    b.le 3f
    sub w9, w9, #1
    str w9, [x21, #SM_CDELAY]
3:  scvtf s0, w9
    MOV32 w9, 0x43480000            ; 200
    fmov s1, w9
    fadd s0, s0, s1
    MOV32 w9, 0x447a0000            ; 1000
    fmov s1, w9
    fdiv s0, s1, s0
    fcvt d0, s0
    ldr d1, [x21, #SM_SPIN]
    str d1, [x21, #SM_OSPIN]
    fadd d0, d1, d0
    bl tr_mod360
    str d0, [x21, #SM_SPIN]
    ADR x9, tr_ids
    ldr w0, [x9, #I_SMOKE]
    bl tr_puff
    ADR x9, tr_ids
    ldr w0, [x9, #I_FLAME]
    bl tr_puff
    LEAVE
; tr_mod360(d0, not negative) -> d0 below 360. Leaf, d1, d2
tr_mod360:
    MOV64 x9, 0x4076800000000000
    fmov d1, x9
    fdiv d2, d0, d1
    frintz d2, d2
    fmsub d0, d2, d1, d0
    ret
; tr_puff(w0 particle type, d8-d10): one that stands still
tr_puff:
    tbnz w0, #31, 1f
    mov x1, #0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    movi d3, #0
    movi d4, #0
    movi d5, #0
    b _pt_add
1:  ret

; _trial_shown(const BE*) -> w0 the entity type a spawner shows inside, -1 none; x1 its data as a compound's payload and w2 its length;
; d0, d1 its turn in degrees in the last tick and now. For the renderer (GS spawner_display_data, S display_pose). Leaf
FN _trial_shown
    ldr x9, [x0, #TR_PTR]
    ldr w10, [x0, #BE_TYPE]
    ADR x11, tr_types
    ldp w11, w12, [x11]
    mov w0, #-1
    cbz x9, 1f
    cmp w10, w12
    b.eq 2f
    cmp w10, w11
    b.ne 1f
    ldr x10, [x9, #SM_NEXT]
    cbz x10, 1f
    ldr w0, [x9, #SM_TYPE]
    ldr w2, [x10], #8
    mov x1, x10
    ldr d1, [x9, #SM_SPIN]
    ldr d0, [x9, #SM_OSPIN]
    fmov d2, #10.0
    fmul d0, d0, d2
    fmul d1, d1, d2
1:  ret
2:  ldr w12, [x9, #TL_SHOWS]        ; a trial spawner while it waits or fights
    ldr x10, [x9, #TL_DATA]
    cbz w12, 1b
    cbz x10, 1b
    ldr w0, [x9, #TL_TYPE]
    ldr w2, [x10], #8
    mov x1, x10
    ldp d1, d0, [x9, #TL_SPIN]
    fmov d2, #10.0
    fmul d0, d0, d2
    fmul d1, d1, d2
    ret

; _trial_egg(LVL*, w1 x, w2 y, w3 z, w4 entity type) -> w0 0 no spawner is there, 1 it spawns that from now on, 2 spawners do not work:
; the player was told (SpawnEggItem.useOn, GS use_spawn_egg_on_spawner)
; _trial_egg_item(the same, x5 const SK*): with that egg's entity data, when it has some and an operator holds it
FN _trial_egg_item
    ENTER 32+NV_SIZE
    mov x19, x0
    stp w1, w2, [sp, #NV_SIZE]
    stp w3, w4, [sp, #NV_SIZE+8]
    mov x20, x5
    mov x21, #0
    ldr x9, [x20, #SK_COMP]
    cbz x9, 1f
    bl _bg_op
    cbz w0, 1f
    mov x0, x20
    CSTR x1, "minecraft:entity_data"
    mov x2, sp
    bl _item_comp_get
    mov x9, sp
    cmp w0, #TAG_COMPOUND
    csel x21, x9, xzr, eq
1:  mov x0, x19
    ldp w1, w2, [sp, #NV_SIZE]
    ldp w3, w4, [sp, #NV_SIZE+8]
    mov x5, x21
    bl tr_egg
    LEAVE
FN _trial_egg
    mov x5, #0
; tr_egg(the same, x5 const NV* the entity data or 0)
tr_egg:
    ENTER 16+NV_SIZE
    mov x19, x0
    mov w24, w4
    mov x26, x5
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    PK x23, w1, w2, w3
    bl _lvl_be
    mov x20, x0
    cbz x0, 8f
    ldr w9, [x20, #BE_TYPE]
    ADR x10, tr_types
    ldp w11, w12, [x10]
    cmp w9, w12
    cset w25, eq                    ; a trial spawner
    ccmp w9, w11, #4, ne
    b.ne 8f
    ADR x9, tr_ids
    ldr w0, [x9, #I_WORK]
    bl tr_rule
    cbnz w0, 1f
    CSTR x0, "advMode.notEnabled.spawner"
    str x0, [sp]
    bl _lang_get
    ldr x9, [sp]
    cmp x0, #0
    csel x0, x0, x9, ne
    mov w1, #1                      ; from the game itself
    bl _bg_chat                     ; blkgame.s: to whoever clicked
    mov w0, #2
    b 9f
1:  cbz w25, 11f
    mov x1, x26
    bl tl_egg
    b 3f
11: bl sp_open
    mov x21, x0
    bl sp_next
    ldr x0, [x21, #SM_NEXT]
    mov w1, w24
    mov x2, x26
    bl tr_egged
    mov x22, x0
    ldr w1, [x21, #SM_NXI]
    tbnz w1, #31, 2f
    str x22, [sp]                   ; it is one of the potentials: that changes too
    str w1, [sp, #8]
    mov x0, x20
    ADR x1, sp_potkey
    ADR x2, sp_wrpots
    mov x3, sp
    str x20, [sp, #16]
    bl _bg_rawput
2:  mov x0, x22
    ldr w1, [x21, #SM_NXI]
    bl sp_setnext
    ldr w9, [x21, #SM_DELAY]
    str w9, [x21, #SM_CDELAY]
3:  mov x0, x20
    bl _lvl_be_changed
    mov x0, x23
    mov w1, #GE_block_change
    mov w2, #-1
    bl _bx_ge
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
; tr_egged(x0 const blob*, w1 entity type, x2 const NV* data or 0) -> x0 blob: the same SpawnData with another id, and the
; data merged into its entity (S set_entity_data, data_cmd.rs merge_compound)
tr_egged:
    ENTER NW_SIZE+NI_SIZE+2*NV_SIZE
    mov x19, x2
    bl tr_setid
    cbz x19, 9f
    mov x20, x0
    mov x0, sp
    bl tr_nwopen
    add x0, sp, #NW_SIZE+NI_SIZE
    mov x1, x20
    bl tr_view
    add x0, sp, #NW_SIZE
    add x1, sp, #NW_SIZE+NI_SIZE
    bl _nbtr_iter
1:  add x0, sp, #NW_SIZE
    add x1, sp, #NW_SIZE+NI_SIZE+NV_SIZE
    bl _nbtr_next
    cbz w0, 3f
    add x0, sp, #NW_SIZE+NI_SIZE+NV_SIZE
    CSTR x1, "entity"
    bl tr_keyis
    cbnz w0, 2f
    mov x0, sp
    add x1, sp, #NW_SIZE+NI_SIZE+NV_SIZE
    bl _save_entry
    b 1b
2:  mov x0, sp
    CSTR x1, "entity"
    bl _nbtw_begin
    mov x0, sp
    add x1, sp, #NW_SIZE+NI_SIZE+NV_SIZE
    mov x2, x19
    bl _bg_merge
    mov x0, sp
    bl _nbtw_end
    b 1b
3:  mov x0, sp
    bl _nbtw_end
    mov x0, x20
    bl _rt_free
    mov x0, sp
    bl tr_nwblob
9:  LEAVE                           ; without data that is all
; tr_setid(x0 const blob*, w1 entity type) -> x0 blob: the same SpawnData with another id
tr_setid:
    ENTER NW_SIZE+NI_SIZE+2*NV_SIZE
    mov x19, x0
    mov w20, w1
    mov x0, sp
    bl tr_nwopen
    mov x21, #0                     ; first its entity, then the rest
    add x0, sp, #NW_SIZE+NI_SIZE
    mov x1, x19
    bl tr_view
    mov x0, sp
    CSTR x1, "entity"
    bl _nbtw_begin
    add x0, sp, #NW_SIZE+NI_SIZE+NV_SIZE
    add x1, sp, #NW_SIZE+NI_SIZE
    CSTR x2, "entity"
    bl tr_get
    add x0, sp, #NW_SIZE
    add x1, sp, #NW_SIZE+NI_SIZE+NV_SIZE
    bl _nbtr_iter
    CSTR x21, "id"
    bl 5f
    mov w0, w20
    bl tr_typename
    mov x2, x0
    mov x0, sp
    mov x1, x21
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    add x0, sp, #NW_SIZE
    add x1, sp, #NW_SIZE+NI_SIZE
    bl _nbtr_iter
    CSTR x21, "entity"
    bl 5f
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl tr_nwblob
    LEAVE
5:  str x30, [sp, #-16]!            ; the entries but the one with the key x21
6:  add x0, sp, #16+NW_SIZE
    add x1, sp, #16+NW_SIZE+NI_SIZE+NV_SIZE
    bl _nbtr_next
    cbz w0, 7f
    add x0, sp, #16+NW_SIZE+NI_SIZE+NV_SIZE
    mov x1, x21
    bl tr_keyis
    cbnz w0, 6b
    add x0, sp, #16
    add x1, sp, #16+NW_SIZE+NI_SIZE+NV_SIZE
    bl _save_entry
    b 6b
7:  ldr x30, [sp], #16
    ret
; sp_wrpots(NW*, {blob, u32 which, BE*}*): the potentials with another data in one place. The old list is still in BE_RAW
sp_wrpots:
    ENTER NI_SIZE+3*NV_SIZE
    mov x19, x0
    mov x20, x1
    add x0, sp, #NI_SIZE
    ldr x1, [x20, #16]
    ADR x2, sp_potkey
    bl _bg_rawget
    mov x0, x19
    ADR x1, sp_potkey
    mov w2, #TAG_COMPOUND
    ldr w3, [sp, #NI_SIZE+NV_COUNT]
    bl _nbtw_list
    mov x0, sp
    add x1, sp, #NI_SIZE
    bl _nbtr_iter
    mov w21, #0
1:  mov x0, sp
    add x1, sp, #NI_SIZE+NV_SIZE
    bl _nbtr_next
    cbz w0, 9f
    ldr w9, [x20, #8]
    cmp w9, w21
    add w21, w21, #1
    b.eq 2f
    mov x0, x19
    ldp x1, x2, [sp, #NI_SIZE+NV_SIZE+NV_PTR]
    sub x2, x2, x1
    bl _nbtw_raw
    b 1b
2:  add x0, sp, #NI_SIZE+NV_SIZE
    CSTR x1, "weight"
    mov x2, #1
    bl tr_getn
    mov w2, w0
    mov x0, x19
    ldr x1, [x20]
    bl sp_wrpot
    b 1b
9:  LEAVE

; ================================================================ loot

; tr_roll(w0 table, w1 1 = with the table's own random sequence, 0 = the level's random, 2 = with the LR x2; x19) -> x0 SK[] for tr_unroll or 0, w1 how many
.set RL_CTX, LC_SIZE                ; SK*, u32 n, u32 room
tr_roll:
    ENTER LC_SIZE+16
    mov w20, w0
    mov w21, w1
    mov x22, x2
    stp xzr, xzr, [sp, #RL_CTX]
    tbnz w20, #31, 1f
    mov x0, sp
    bl _loot_ctx_init
    str x19, [sp, #LC_LEVEL]
    add x9, x19, #LVL_RNG
    cbz w21, 2f
    mov x9, x22
    tbnz w21, #1, 2f
    bl _sv_seqs
    str x0, [sp, #LC_SEQS]
    mov x9, #0
2:  str x9, [sp, #LC_RNG]
    mov x0, sp
    mov w1, w20
    ADR x2, 3f
    add x3, sp, #RL_CTX
    bl _loot_run
1:  ldr x0, [sp, #RL_CTX]
    ldr w1, [sp, #RL_CTX+8]
    LEAVE
3:  ENTER                           ; (ctx, const SK*)
    mov x19, x0
    mov x20, x1
    ldp w9, w10, [x19, #8]
    cmp w9, w10
    b.lo 4f
    add w10, w10, w10
    cmp w10, #8
    mov w11, #8
    csel w21, w10, w11, hi
    ldr x0, [x19]
    ubfiz x1, x21, #5, #32
    bl _realloc
    str x0, [x19]
    str w21, [x19, #12]
4:  ldp x0, x9, [x19]
    SKAT x0, x0, x9
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    add w9, w9, #1
    str w9, [x19, #8]
    mov x1, x20
    bl _item_copy
    LEAVE
; tr_unroll(x0 SK[] or 0, w1 how many)
tr_unroll:
    cbz x0, 1f
    ENTER
    mov x19, x0
    mov w20, w1
2:  cbz w20, 3f
    sub w20, w20, #1
    SKAT x0, x19, x20
    bl _item_clear
    b 2b
3:  mov x0, x19
    bl _free
    LEAVE
1:  ret

; tr_throw(x0 const SK*): the block spits it out of its top (DefaultDispenseItemBehavior.spawnItem going up with accuracy 2)
tr_throw:
    ENTER
    mov x22, x0
    bl tr_dbl                       ; the power, which only counts sideways
    MOV64 x9, 0x3fa1a415f45e0b4e    ; 0.0172275 * 2
    fmov d11, x9
    movi d0, #0
    fmov d1, d11
    bl tr_tri
    fmov d8, d0
    MOV64 x9, 0x3fc999999999999a    ; 0.2
    fmov d0, x9
    fmov d1, d11
    bl tr_tri
    fmov d9, d0
    movi d0, #0
    fmov d1, d11
    bl tr_tri
    fmov d10, d0
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    MOV64 x9, 0x3fe6666666666666    ; 0.7
    fmov d3, x9
    fadd d1, d1, d3
    fmov d3, #0.125
    fsub d1, d1, d3
    mov x0, x19
    mov x1, x22
    bl _ent_drop
    cbz x0, 1f
    stp d8, d9, [x0, #EN_VEL]
    str d10, [x0, #EN_VEL+16]
1:  LEAVE

; tr_sound(w0 SN_, s0 volume, s1 pitch): at the block's middle
tr_sound:
    ADR x9, tr_ids
    add x9, x9, #I_SND
    ldr w1, [x9, w0, uxtw #2]
    tbnz w1, #31, 1f
    mov x0, x23
    b _bx_sound
1:  ret

; ================================================================ the vault

.section __TEXT,__const
vt_keys: .asciz "config"
    .asciz "server_data"
    .asciz "shared_data"
    .byte 0
.text
.p2align 2

; vt_free(x0 its record): all but the record itself
vt_free:
    ENTER
    mov x21, x0
    ldr x0, [x21, #VR_ITEMS]
    ldr w1, [x21, #VR_N]
    bl tr_unroll
    ldr x0, [x21, #VR_REW]
    bl _rt_free
    add x0, x21, #VR_KEY
    bl _item_clear
    add x0, x21, #VR_SHOWN
    bl _item_clear
    LEAVE

; vt_stack(x0 SK *out, x1 const NV*) -> w0 1: a stack of 1 to 99, no air (V stack)
vt_stack:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _item_nbt_read
    cbz w0, 1f
    ldr x9, [sp, #16]
    ldr w9, [x9, #SK_COUNT]
    sub w9, w9, #1
    cmp w9, #98
    cset w0, ls
    b.ls 1f
    ldr x0, [sp, #16]
    bl _item_clear
    mov w0, #0
1:  ldp x29, x30, [sp], #32
    ret
; vt_table(x0 const NV *config, x1 key) -> w0 loot table, -1 unknown, -2 the config names none
vt_table:
    ENTER NV_SIZE+NAMEROOM
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl tr_get
    cbz w0, 1f
    mov x0, sp
    add x1, sp, #NV_SIZE
    bl tr_ident
    cbz x0, 1f
    bl _loot_find
    LEAVE
1:  mov w0, #-2
    LEAVE

; vt_open(x20 BE*) -> x0 its record, read once (V Vault::load)
.set VO_ROOT, 0
.set VO_PART, 48
.set VO_NV, 96
.set VO_NI, 144
.set VO_EL, 176
.set VO_SIZE, 224
vt_open:
    ldr x0, [x20, #TR_PTR]
    cbz x0, 1f
    ret
1:  ENTER VO_SIZE
    mov x0, #VR_SIZE
    bl _rt_alloc
    mov x21, x0
    str x0, [x20, #TR_PTR]
    ldr d0, [x20, #TR_KEEP]
    str d0, [x21, #VR_SPIN]
    fmov d8, #4.5
    str d8, [x21, #VR_PRANGE]
    mov x0, sp
    ldr x1, [x20, #BE_RAW]
    bl tr_view
    add x0, sp, #VO_PART
    mov x1, sp
    CSTR x2, "config"
    bl tr_get
    cmp w0, #TAG_COMPOUND
    b.ne 2f
    fmov d0, #4.0
    add x0, sp, #VO_PART
    CSTR x1, "activation_range"
    bl tr_getf
    str d0, [x21, #VR_ACT]
    fmov d0, d8
    add x0, sp, #VO_PART
    CSTR x1, "deactivation_range"
    bl tr_getf
    str d0, [x21, #VR_DEACT]
    ldr d1, [x21, #VR_ACT]
    fcmp d1, d0
    b.hi 2f                         ; such a config counts for nothing
    add x0, sp, #VO_PART
    CSTR x1, "loot_table"
    bl vt_table
    cmn w0, #2
    b.eq 21f
    str w0, [x21, #VR_TABLE]
    b 22f
21: bl 7f
22: add x0, sp, #VO_PART
    CSTR x1, "override_loot_table_to_display"
    bl vt_table
    cmn w0, #2
    b.eq 23f
    str w0, [x21, #VR_DTABLE]
    mov w9, #1
    str w9, [x21, #VR_FLAGS]
23: ldr w9, [x21, #VR_FLAGS]
    orr w9, w9, #2
    str w9, [x21, #VR_FLAGS]
    add x0, sp, #VO_NV              ; without a key in it it never opens
    add x1, sp, #VO_PART
    CSTR x2, "key_item"
    bl tr_get
    cbz w0, 3f
    add x0, x21, #VR_KEY
    add x1, sp, #VO_NV
    bl vt_stack
    b 3f
2:  fmov d0, #4.0
    stp d0, d8, [x21, #VR_ACT]
    bl 7f
    CSTR x0, "minecraft:trial_key"
    bl _item_find
    mov w1, w0
    add x0, x21, #VR_KEY
    mov w2, #1
    bl _item_set
3:  add x0, sp, #VO_PART
    mov x1, sp
    CSTR x2, "server_data"
    bl tr_get
    cmp w0, #TAG_COMPOUND
    b.ne 5f
    add x0, sp, #VO_PART
    CSTR x1, "state_updating_resumes_at"
    mov x2, #0
    bl tr_getn
    str x0, [x21, #VR_RESUMES]
    add x0, sp, #VO_NV
    add x1, sp, #VO_PART
    CSTR x2, "rewarded_players"
    bl tr_get
    cmp w0, #TAG_LIST
    b.ne 31f
    bl vt_rewroom
    mov x1, x0
    add x0, sp, #VO_NV
    mov w2, #MAX_REWARDED
    mov w3, #1
    bl tr_rduuids
    str w0, [x21, #VR_NREW]
31: add x0, sp, #VO_NV
    add x1, sp, #VO_PART
    CSTR x2, "items_to_eject"
    bl tr_get
    cmp w0, #TAG_LIST
    b.ne 5f
    ldr w22, [sp, #VO_NV+NV_COUNT]
    cbz w22, 5f
    ubfiz x0, x22, #5, #32
    mov x1, #1
    bl _calloc
    str x0, [x21, #VR_ITEMS]
    add x0, sp, #VO_NI
    add x1, sp, #VO_NV
    bl _nbtr_iter
4:  add x0, sp, #VO_NI
    add x1, sp, #VO_EL
    bl _nbtr_next
    cbz w0, 5f
    ldr x0, [x21, #VR_ITEMS]
    ldr w9, [x21, #VR_N]
    SKAT x0, x0, x9
    add x1, sp, #VO_EL
    bl vt_stack
    ldr w9, [x21, #VR_N]
    cbz w0, 41f
    add w9, w9, #1
    str w9, [x21, #VR_N]
    b 4b
41: ldr x0, [x21, #VR_ITEMS]        ; one that cannot be read spoils all
    mov w1, w9
    bl tr_unroll
    str xzr, [x21, #VR_ITEMS]
    str wzr, [x21, #VR_N]
5:  add x0, sp, #VO_PART
    mov x1, sp
    CSTR x2, "shared_data"
    bl tr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    fmov d0, d8
    add x0, sp, #VO_PART
    CSTR x1, "connected_particles_range"
    bl tr_getf
    str d0, [x21, #VR_PRANGE]
    add x0, sp, #VO_NV
    add x1, sp, #VO_PART
    CSTR x2, "display_item"
    bl tr_get
    cbz w0, 51f
    add x0, x21, #VR_SHOWN
    add x1, sp, #VO_NV
    bl vt_stack
51: add x0, sp, #VO_NV
    add x1, sp, #VO_PART
    CSTR x2, "connected_players"
    bl tr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    add x0, sp, #VO_NV
    add x1, x21, #VR_CON
    mov w2, #CONMAX
    mov w3, #1
    bl tr_rduuids
    str w0, [x21, #VR_NCON]
9:  mov x0, x21
    LEAVE
7:  str x30, [sp, #-16]!            ; the trial chambers' reward
    CSTR x0, "minecraft:chests/trial_chambers/reward"
    bl _loot_find
    str w0, [x21, #VR_TABLE]
    ldr x30, [sp], #16
    ret
; vt_rewroom() -> x0 the list of players who had theirs, with room for all
vt_rewroom:
    ldr x0, [x21, #VR_REW]
    cbz x0, 1f
    ret
1:  str x30, [sp, #-16]!
    mov x0, #16*(MAX_REWARDED+1)
    bl _rt_alloc
    str x0, [x21, #VR_REW]
    ldr x30, [sp], #16
    ret

; vt_config(x19 NW*, x20 BE*, x21 its record): its config, whole: what is not the default, and the key
; (V VaultConfig::encode). The names of the tables are only in the data it was read from
.set VG_ROOT, 0
.set VG_CFG, NV_SIZE
.set VG_SIZE, 2*NV_SIZE
vt_config:
    ENTER VG_SIZE
    mov x0, x19
    CSTR x1, "config"
    bl _nbtw_begin
    str wzr, [sp, #VG_CFG+NV_TYPE]  ; without one, or with one that does not count, there is no name to keep
    ldr w9, [x21, #VR_FLAGS]
    tbz w9, #1, 1f
    mov x0, sp
    ldr x1, [x20, #BE_RAW]
    bl tr_view
    add x0, sp, #VG_CFG
    mov x1, sp
    CSTR x2, "config"
    bl tr_get
1:  add x0, sp, #VG_CFG
    CSTR x1, "loot_table"
    CSTR x2, "minecraft:chests/trial_chambers/reward"
    bl vt_name
    ldr d0, [x21, #VR_ACT]
    fmov d1, #4.0
    fcmp d0, d1
    b.eq 2f
    mov x0, x19
    CSTR x1, "activation_range"
    bl _nbtw_double
2:  ldr d0, [x21, #VR_DEACT]
    fmov d1, #4.5
    fcmp d0, d1
    b.eq 3f
    mov x0, x19
    CSTR x1, "deactivation_range"
    bl _nbtw_double
3:  ldr w9, [x21, #VR_KEY+SK_COUNT]
    cmp w9, #0
    b.le 4f
    mov x0, x19
    CSTR x1, "key_item"
    add x2, x21, #VR_KEY
    bl _item_nbt_write
4:  add x0, sp, #VG_CFG
    CSTR x1, "override_loot_table_to_display"
    CSTR x2, ""
    bl vt_name
    mov x0, x19
    bl _nbtw_end
    LEAVE
; vt_name(x0 const NV *config, x1 key, x2 what goes without saying; x19 NW*): writes the identifier it has there
vt_name:
    ENTER NV_SIZE+NAMEROOM
    mov x21, x1
    mov x22, x2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl tr_get
    cbz w0, 9f
    mov x0, sp
    add x1, sp, #NV_SIZE
    bl tr_ident
    cbz x0, 9f
    mov x23, x0
    mov x1, x22
    bl _strcmp
    cbz w0, 9f
    mov x0, x19
    mov x1, x21
    mov x2, x23
    bl _nbtw_string
9:  LEAVE
; vt_write(NW*, BE*): for _bg_rawput (V save). The config stays in BE_RAW as it is
vt_write:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x21, [x1, #TR_PTR]
    bl vt_config
    mov x0, x19
    CSTR x1, "shared_data"
    bl _nbtw_begin
    ldr w9, [x21, #VR_SHOWN+SK_COUNT]
    cmp w9, #0
    b.le 1f
    mov x0, x19
    CSTR x1, "display_item"
    add x2, x21, #VR_SHOWN
    bl _item_nbt_write
1:  mov x0, x19
    CSTR x1, "connected_players"
    add x2, x21, #VR_CON
    ldr w3, [x21, #VR_NCON]
    bl tr_wruuids
    ldr d0, [x21, #VR_PRANGE]
    fmov d1, #4.5
    fcmp d0, d1
    b.eq 2f
    mov x0, x19
    CSTR x1, "connected_particles_range"
    bl _nbtw_double
2:  mov x0, x19
    bl _nbtw_end
    mov x0, x19
    CSTR x1, "server_data"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "rewarded_players"
    ldr x2, [x21, #VR_REW]
    ldr w3, [x21, #VR_NREW]
    bl tr_wruuids
    ldr x2, [x21, #VR_RESUMES]
    cbz x2, 3f
    mov x0, x19
    CSTR x1, "state_updating_resumes_at"
    bl _nbtw_long
3:  ldr w22, [x21, #VR_N]
    cbz w22, 5f
    mov x0, x19
    CSTR x1, "items_to_eject"
    mov w2, #TAG_COMPOUND
    mov w3, w22
    bl _nbtw_list
    ldr x23, [x21, #VR_ITEMS]
4:  mov x0, x19
    mov x1, #0
    mov x2, x23
    bl _item_nbt_write
    add x23, x23, #SK_SIZE
    subs w22, w22, #1
    b.ne 4b
5:  ldrsw x2, [x21, #VR_TOTAL]
    cbz x2, 6f
    mov x0, x19
    CSTR x1, "total_ejections_needed"
    bl _nbtw_int
6:  mov x0, x19
    bl _nbtw_end
    LEAVE

; vt_show(x0 const SK* or 0): the item that is seen in it (setDisplayItem)
vt_show:
    ENTER
    mov x22, x0
    add x24, x21, #VR_SHOWN
    cbz x22, 1f
    ldr w9, [x22, #SK_COUNT]
    cmp w9, #0
    b.gt 2f
1:  ldr w9, [x24, #SK_COUNT]
    cmp w9, #0
    b.le 9f
    mov x0, x24
    bl _item_clear
    b 8f
2:  ldr w10, [x24, #SK_COUNT]
    cmp w9, w10
    b.ne 3f
    mov x0, x22
    mov x1, x24
    bl _item_same
    cbnz w0, 9f
3:  mov x0, x24
    mov x1, x22
    bl _item_copy
8:  mov w9, #1
    str w9, [x21, #VR_DIRTY]
9:  LEAVE
; vt_last() -> x0 the reward that comes out next or 0. Leaf
vt_last:
    ldr x0, [x21, #VR_ITEMS]
    ldr w9, [x21, #VR_N]
    cbz w9, 1f
    SKAT x0, x0, x9
    sub x0, x0, #SK_SIZE
    ret
1:  mov x0, #0
    ret
; vt_cycle(w0 VS_): another item is seen (cycleDisplayItemFromLootTable)
vt_cycle:
    ENTER
    ldr w9, [x21, #VR_KEY+SK_COUNT]
    cmp w9, #0
    ccmp w0, #VS_INACTIVE, #4, gt
    b.eq 1f
    ldp w0, w9, [x21, #VR_TABLE]
    ldr w10, [x21, #VR_FLAGS]
    tst w10, #1
    csel w0, w0, w9, eq
    mov w1, #0
    bl tr_roll
    mov x22, x0
    mov w24, w1
    cbz w1, 1f
    bl tr_int
    SKAT x0, x22, x0
    bl vt_show
    mov x0, x22
    mov w1, w24
    bl tr_unroll
    LEAVE
1:  mov x0, #0
    bl vt_show
    LEAVE

; vt_players(d0 range): whom it sees now: closer than that, no spectator, not rewarded yet (updateConnectedPlayersWithinRange).
; Knows only the player of this window, as the whole tick of the world does
vt_players:
    ENTER
    mov w22, #0
    ADR x9, _ent_g
    ldr x10, [x9, #G_PLAYER]
    cbz x10, 1f
    ldr x11, [x9, #G_PLEVEL]
    cmp x11, x19
    b.ne 1f
    ldr w11, [x9, #G_PFLAGS]
    tst w11, #EPF_SPECTATOR
    b.ne 1f
    fmul d3, d0, d0
    ldp d0, d1, [x10, #PL_POS]
    ldr d2, [x10, #PL_POS+16]
    bl tr_dist
    fcmp d0, d3
    b.pl 1f
    ADR x9, _passive_player_uuid
    ldp x0, x1, [x9]
    ldr x2, [x21, #VR_REW]
    ldr w3, [x21, #VR_NREW]
    bl tr_hasuuid
    eor w22, w0, #1
1:  ldr w9, [x21, #VR_NCON]
    cmp w9, w22
    b.ne 2f
    cbz w22, 9f
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    ldp x12, x13, [x21, #VR_CON]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    b.eq 9f
2:  str w22, [x21, #VR_NCON]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    stp x10, x11, [x21, #VR_CON]
    mov w9, #1
    str w9, [x21, #VR_DIRTY]
9:  LEAVE
; tr_dist(d0-d2) -> d0 the squared distance from that place's block to the one of x20. Leaf, x9-x14, d1, d2
tr_dist:
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    ldp w12, w13, [x20, #BE_POS]
    ldr w14, [x20, #BE_POS+8]
    sub w9, w9, w12
    sub w10, w10, w13
    sub w11, w11, w14
    smull x9, w9, w9
    smaddl x9, w10, w10, x9
    smaddl x9, w11, w11, x9
    scvtf d0, x9
    ret
; vt_look(d0 range) -> w0 VS_ (updateStateForConnectedPlayers)
vt_look:
    str x30, [sp, #-16]!
    bl vt_players
    bl vt_later
    ldr w9, [x21, #VR_NCON]
    cmp w9, #0
    cset w0, ne
    ldr x30, [sp], #16
    ret
; vt_later(): its state changes again in a second at the earliest. Leaf, x9
vt_later:
    ldr x9, [x19, #LVL_TIME]
    add x9, x9, #20
    str x9, [x21, #VR_RESUMES]
    ret

; vt_go(w0 from, w1 to VS_): onTransition. w24 the block's state, w25 ominous
vt_go:
    ENTER
    mov w26, w0
    mov w27, w1
    GET x23
    mov w22, w0
    mov w2, w27
    mov w1, #K_vault_state
    bl _bx_pset
    mov w1, w0
    mov x0, x23
    bl _bx_set3
    fmov s0, #1.0
    fmov s1, #1.0
    cmp w26, #VS_EJECTING
    b.ne 1f
    mov w0, #SN_CLOSE
    bl tr_sound
1:  cmp w27, #VS_ACTIVE
    b.eq 3f
    b.hi 4f
    mov x0, #0
    bl vt_show
    mov w1, #3016
2:  mov x0, x23
    mov w2, w25
    bl _bx_levent
    b 9f
3:  ldr w9, [x21, #VR_SHOWN+SK_COUNT]
    cmp w9, #0
    b.gt 31f
    mov w0, w27
    bl vt_cycle
31: mov x0, x23
    mov w1, #3015
    mov w2, w25
    bl _bx_levent
    bl vt_connect
    b 9f
4:  fmov s0, #1.0
    fmov s1, #1.0
    mov w0, #SN_INSERT
    mov w9, #SN_OPEN
    cmp w27, #VS_UNLOCKING
    csel w0, w0, w9, eq
    bl tr_sound
9:  LEAVE

; vt_state() -> w0 1 when its block is a vault: w24 VS_, w25 ominous
vt_state:
    str x30, [sp, #-16]!
    GET x23
    mov w26, w0
    BNISA w26, Vault, 1f
    GP w26, vault_state
    mov w24, w0
    GP w26, ominous
    mov w25, w0
    mov w0, #1
    ldr x30, [sp], #16
    ret
1:  mov w0, #0
    ldr x30, [sp], #16
    ret
; vt_sync(): its data changed: the chunk has to be saved
vt_sync:
    ldr w9, [x21, #VR_DIRTY]
    cbz w9, 1f
    str wzr, [x21, #VR_DIRTY]
    mov x0, x20
    b _lvl_be_changed
1:  ret

; the tick of the vault x0 (V server_tick, GV client_tick_vault)
vt_tick:
    ENTER
    mov x20, x0
    bl tr_enter
    cbz w0, 9f
    bl vt_open
    mov x21, x0
    ldr x22, [x19, #LVL_TIME]
    mov x9, #20
    sdiv x10, x22, x9
    msub x27, x10, x9, x22          ; 0 once a second
    ldr x9, [x21, #VR_RESUMES]
    ldr w10, [x21, #VR_DIRTY]
    cmp x22, x9
    ccmp w10, #0, #0, lt
    ccmp x27, #0, #4, eq
    b.ne 8f                         ; most ticks: nothing to do
    bl vt_state
    cbz w0, 9f
    cbnz x27, 1f
    cmp w24, #VS_ACTIVE
    b.ne 1f
    mov w0, w24
    bl vt_cycle
1:  ldr x9, [x21, #VR_RESUMES]
    cmp x22, x9
    b.lt 7f
    cmp w24, #VS_UNLOCKING
    b.hi 4f
    b.eq 3f
    ldp d0, d1, [x21, #VR_ACT]
    cmp w24, #VS_ACTIVE
    fcsel d0, d1, d0, eq
2:  bl vt_look
    b 6f
3:  bl vt_later
    mov w0, #VS_EJECTING
    b 6f
4:  bl vt_last
    cbnz x0, 5f
    str wzr, [x21, #VR_TOTAL]
    ldr d0, [x21, #VR_DEACT]
    b 2b
5:  mov x26, x0
    ; how far it is counts the one that comes now (ejectionProgress)
    ldp w9, w10, [x21, #VR_TOTAL]
    fmov s8, #1.0
    cmp w9, #1
    b.eq 51f
    scvtf s0, w10
    scvtf s1, w9
    fsub s0, s0, s8
    fsub s1, s1, s8
    fdiv s0, s0, s1
    fsub s8, s8, s0
51: bl tr_throw
    mov x0, x26
    bl _item_clear
    ldr w9, [x21, #VR_N]
    sub w9, w9, #1
    str w9, [x21, #VR_N]
    mov x0, x23
    mov w1, #3017
    mov w2, #0
    bl _bx_levent
    LF s1, 0.4
    fmul s1, s1, s8
    LF s0, 0.8
    fadd s1, s0, s1
    fmov s0, #1.0
    mov w0, #SN_EJECT
    bl tr_sound
    bl vt_last
    bl vt_show
    bl vt_later
    mov w9, #1                      ; one reward less
    str w9, [x21, #VR_DIRTY]
    mov w0, #VS_EJECTING
6:  cmp w0, w24
    b.eq 7f
    mov w1, w0
    mov w0, w24
    bl vt_go
7:  bl vt_sync
8:  bl vt_client
9:  LEAVE

; _trial_use_vault(LVL*, w1 x, w2 y, w3 z, x4 const SK *held) -> w0 -1 the vault does not care, else how many of the stack it takes
; (V use_item_on, try_insert_key)
FN _trial_use_vault
    ENTER
    mov x19, x0
    mov x22, x4
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    PK x23, w1, w2, w3
    bl _lvl_be
    mov x20, x0
    cbz x0, 8f
    ldr w9, [x20, #BE_TYPE]
    ADR x10, tr_types
    ldr w10, [x10, #8]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x22, #SK_COUNT]
    cmp w9, #0
    b.le 8f
    bl vt_open
    mov x21, x0
    bl vt_state
    cbz w0, 8f
    cmp w24, #VS_ACTIVE
    b.ne 8f
    ldr w9, [x21, #VR_KEY+SK_COUNT]
    cmp w9, #0
    b.le 7f
    ldr w10, [x22, #SK_COUNT]
    cmp w10, w9
    b.lt 1f
    mov x0, x22
    add x1, x21, #VR_KEY
    bl _item_same
    cbnz w0, 2f
1:  mov w0, #SN_FAIL
    b 6f
2:  ADR x9, _passive_player_uuid
    ldp x0, x1, [x9]
    ldr x2, [x21, #VR_REW]
    ldr w3, [x21, #VR_NREW]
    bl tr_hasuuid
    cbz w0, 3f
    mov w0, #SN_REJECT
6:  ldr x9, [x19, #LVL_TIME]        ; aloud every 15 ticks at most
    ldr x10, [x21, #VR_FAIL]
    add x10, x10, #15
    cmp x9, x10
    b.lt 7f
    str x9, [x21, #VR_FAIL]
    fmov s0, #1.0
    fmov s1, #1.0
    bl tr_sound
7:  mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE
3:  ldr w0, [x21, #VR_TABLE]
    mov w1, #1
    bl tr_roll
    cbz w1, 7b
    mov x26, x0
    mov w27, w1
    ldr x0, [x21, #VR_ITEMS]
    ldr w1, [x21, #VR_N]
    bl tr_unroll
    str x26, [x21, #VR_ITEMS]
    stp w27, w27, [x21, #VR_TOTAL]
    bl vt_last
    bl vt_show
    ldr x9, [x19, #LVL_TIME]
    add x9, x9, #14
    str x9, [x21, #VR_RESUMES]
    mov w0, w24
    mov w1, #VS_UNLOCKING
    bl vt_go
    bl vt_rewroom                   ; the oldest one is forgotten when it is full
    ldr w9, [x21, #VR_NREW]
    ADR x10, _passive_player_uuid
    ldp x11, x12, [x10]
    add x10, x0, w9, uxtw #4
    stp x11, x12, [x10]
    add w9, w9, #1
    str w9, [x21, #VR_NREW]
    cmp w9, #MAX_REWARDED
    b.ls 4f
    mov w9, #MAX_REWARDED
    str w9, [x21, #VR_NREW]
    add x1, x0, #16
    mov x2, #16*MAX_REWARDED
    bl _memmove
4:  ldr d0, [x21, #VR_DEACT]
    bl vt_players
    mov w9, #1
    str w9, [x21, #VR_DIRTY]
    bl vt_sync
    ldr w0, [x22, #SK_ITEM]
    bl _stat_used
    ldr w0, [x21, #VR_KEY+SK_COUNT]
    LEAVE

; vt_client(): what is seen and heard of it (GV client_tick_vault). x27 0 once a second
vt_client:
    ENTER
    bl vt_spin
    ldr w9, [x21, #VR_NCON]
    cmp w9, #0
    ccmp x27, #0, #0, ne
    b.ne 1f
    bl vt_connect
1:  ldr w24, [x21, #VR_SHOWN+SK_COUNT]
    bl tr_sflt                      ; emitIdleParticles
    fmov s1, #0.5
    fcmp s0, s1
    b.hi 2f
    fmov d11, #0.5
    MOV64 x9, 0x3fb999999999999a    ; 0.1 to 0.9
    fmov d12, x9
    MOV64 x9, 0x3fe999999999999a
    fmov d13, x9
    ldp w25, w26, [x20, #BE_POS]
    bl tr_sdbl
    bl 8f
    scvtf d1, w25
    fadd d8, d1, d0
    bl tr_sdbl
    fmov d1, #0.25
    fmadd d0, d0, d11, d1           ; 0.25 to 0.75
    scvtf d1, w26
    fadd d9, d1, d0
    bl tr_sdbl
    bl 8f
    ldr w9, [x20, #BE_POS+8]
    scvtf d1, w9
    fadd d10, d1, d0
    ADR x9, tr_ids
    ldr w0, [x9, #I_SMOKE]
    bl tr_puff
    cmp w24, #0
    b.le 9f
    GET x23
    GP w0, ominous
    ADR x9, tr_ids
    ldp w10, w11, [x9, #I_SMALL]
    cmp w0, #0
    csel w0, w10, w11, eq
    bl tr_puff
2:  cmp w24, #0
    b.le 9f
    bl tr_sflt                      ; playIdleSounds
    LF s1, 0.02
    fcmp s0, s1
    b.hi 9f
    bl tr_sflt
    fmov s1, #0.25
    fmov s2, #0.75
    fmadd s8, s0, s1, s2
    bl tr_sflt
    fmov s1, #0.5
    fadd s1, s0, s1
    fmov s0, s8
    mov w0, #SN_AMBIENT
    bl tr_sound
9:  LEAVE
8:  fsub d1, d13, d12
    fmadd d0, d0, d1, d12
    ret
; what is only seen draws from a random of its own: tr_sflt() -> s0, tr_sdbl() -> d0
tr_sflt:
    ADR x0, tr_rng
    b _lr_float
tr_sdbl:
    ADR x0, tr_rng
    b _lr_double

; tr_me(x0 u64 out[2]): the UUID of the player of this window as in EN_UUID; in a server's world the server gave it
tr_me:
    ldr w9, [x19, #LVL_AUTH]
    cbz w9, 1f
    ADR x9, _passive_player_uuid
    ldr q0, [x9]
    str q0, [x0]
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    stp xzr, xzr, [x0]
    bl _net_uuid
    ldr x0, [sp, #16]
    ldp x9, x10, [x0]
    rev x9, x9
    rev x10, x10
    stp x9, x10, [x0]
    ldp x29, x30, [sp], #32
    ret

; vt_connect(): sparks from the keyhole to whom it sees (emitConnectionParticlesForNearbyPlayers): this player, or the entity of
; another one
.set VC_ME, 0                       ; u64[2]
.set VC_WHO, 16                     ; u64[2], EN* that has it
.set VC_SIZE, 48
vt_connect:
    ldr w9, [x21, #VR_NCON]
    cbnz w9, 1f
    ret
1:  ENTER VC_SIZE
    mov x0, sp
    bl tr_me
    GET x23
    GP w0, facing                   ; north, south, west, east
    ADR x9, vt_steps
    add x9, x9, w0, uxtw #1
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    fmov d3, #0.5
    scvtf d8, w10
    scvtf d10, w11
    fmadd d8, d8, d3, d3
    fmadd d10, d10, d3, d3
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    scvtf d0, w9
    scvtf d9, w10
    scvtf d2, w11
    fadd d8, d8, d0
    fadd d10, d10, d2
    fmov d0, #1.75
    fadd d9, d9, d0
    mov w26, #0
4:  ldr w9, [x21, #VR_NCON]
    cmp w26, w9
    b.hs 9f
    add x9, x21, #VR_CON
    add x9, x9, x26, lsl #4
    add w26, w26, #1
    ldp x9, x10, [x9]
    ldp x11, x12, [sp, #VC_ME]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 5f
    ADR x9, _ent_g
    ldr x24, [x9, #G_PLAYER]
    cbz x24, 4b
    ldr x9, [x9, #G_PLEVEL]
    cmp x9, x19
    b.ne 4b
    ldp d11, d12, [x24, #PL_POS]
    ldr d13, [x24, #PL_POS+16]
    PLHEIGHT s14, x24
    b 6f
5:  stp x9, x10, [sp, #VC_WHO]
    str xzr, [sp, #VC_WHO+16]
    mov x0, x19
    ADR x1, 8f
    add x2, sp, #VC_WHO
    bl _ent_each
    ldr x24, [sp, #VC_WHO+16]
    cbz x24, 4b
    ldp d11, d12, [x24, #EN_POS]
    ldr d13, [x24, #EN_POS+16]
    ldr s14, [x24, #EN_HEIGHT]
6:  fmov d0, d11
    fmov d1, d12
    fmov d2, d13
    bl tr_dist
    ldr d1, [x21, #VR_PRANGE]
    fmul d1, d1, d1
    fcmp d0, d1
    b.gt 4b
    fmov s1, #0.5
    fmul s0, s14, s1
    fcvt d0, s0
    fadd d12, d12, d0
    fsub d11, d11, d8
    fsub d12, d12, d9
    fsub d13, d13, d10
    ADR x0, tr_rng
    mov w1, #4
    bl _lr_bound
    add w25, w0, #2
2:  bl 3f
    fadd d14, d11, d0
    bl 3f
    fadd d15, d12, d0
    bl 3f
    fadd d5, d13, d0
    ADR x9, tr_ids
    ldr w0, [x9, #I_CONN]
    tbnz w0, #31, 9f
    mov x1, #0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov d3, d14
    fmov d4, d15
    bl _pt_add
    subs w25, w25, #1
    b.ne 2b
    b 4b
9:  LEAVE
8:  ldp x9, x10, [x0, #EN_UUID]     ; (EN*, {uuid, EN*}). Leaf
    ldp x11, x12, [x1]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 81f
    str x0, [x1, #16]
81: ret
3:  str x30, [sp, #-16]!            ; half a block to either side
    bl tr_sflt
    fmov s1, #0.5
    fsub s0, s0, s1
    fcvt d0, s0
    ldr x30, [sp], #16
    ret
.section __TEXT,__const
vt_steps: .byte 0,-1, 0,1, -1,0, 1,0
.text
.p2align 2
vt_spin:
    ldr s0, [x21, #VR_SPIN]         ; Mth.wrapDegrees(spin + 10)
    str s0, [x21, #VR_OSPIN]
    fmov s1, #10.0
    fadd s0, s0, s1
    MOV32 w9, 0x43340000            ; 180
    fmov s1, w9
    fcmp s0, s1
    b.lt 1f
    fadd s1, s1, s1
    fsub s0, s0, s1
1:  str s0, [x21, #VR_SPIN]
    ret

; _trial_vault_item(const BE*) -> x0 const SK* what a vault shows or 0, s0, s1 its turn in degrees in the last tick and now. Leaf
FN _trial_vault_item
    ldr x9, [x0, #TR_PTR]
    ldr w10, [x0, #BE_TYPE]
    ADR x11, tr_types
    ldr w11, [x11, #8]
    mov x0, #0
    cmp w10, w11
    b.ne 1f
    cbz x9, 1f
    ldr w10, [x9, #VR_SHOWN+SK_COUNT]
    ldp s1, s0, [x9, #VR_SPIN]
    cmp w10, #0
    add x10, x9, #VR_SHOWN
    csel x0, x10, xzr, gt
1:  ret

; ================================================================ the trial spawner

; tl_load(x0 CF*, x1 const NV*, whatever is there or type 0): TrialSpawnerConfig from an id or written out; what is missing or wrong
; takes its default (T TrialConfig::decode). An id is looked up in the data packs first (func.s), then in the game's own data
.set CL_NW, 0
.set CL_NV, 32
.set CL_ITEM, 80
.set CL_NAME, 128                   ; "trial_spawner/" is written in front of the path
.set CL_SIZE, CL_NAME+16+NAMEROOM
tl_load:
    ENTER CL_SIZE
    mov x20, x0
    mov x21, x1
    ldr x0, [x20, #CF_BLOB]
    str xzr, [x20, #CF_BLOB]
    bl _rt_free
    ldr w9, [x21, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    cmp w9, #TAG_STRING
    b.ne 2f
    mov x0, x21
    add x1, sp, #CL_NAME+16
    bl tr_ident
    cbz x0, 2f
    mov x22, x0
    adrp x16, _fn_trial@GOTPAGE
    ldr x16, [x16, _fn_trial@GOTPAGEOFF]
    blr x16
    cbz x0, 12f
    sub x2, x1, #3                  ; without the root's type and empty name
    add x1, x0, #3
    bl tr_blobof
    str x0, [x20, #CF_BLOB]
    b 2f
12: mov x0, x22
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 2f
    CSTR x9, "trial_spawner/"
    ldr x10, [x9]
    ldr x11, [x9, #6]
    sub x0, x22, #4
    str x10, [x0]
    str x11, [x0, #6]
    mov x1, #0
    bl _json_file
    cbz x0, 2f
    mov x22, x0
    mov x0, sp
    bl _nbtw_init
    mov x0, x22
    mov x1, sp
    bl _snbt_compound
    cbz w0, 11f
    mov x0, sp
    bl tr_nwblob
    str x0, [x20, #CF_BLOB]
    b 2f
11: mov x0, sp
    bl _nbtw_free
    b 2f
1:  mov x0, x21
    bl tr_blob
    str x0, [x20, #CF_BLOB]
2:  add x0, sp, #CL_NV
    ldr x1, [x20, #CF_BLOB]
    bl tr_view
    add x0, sp, #CL_NV
    CSTR x1, "spawn_range"
    mov x2, #4
    mov x3, #1
    mov x4, #128
    bl tr_getr
    str w0, [x20, #CF_RANGE]
    add x0, sp, #CL_NV
    CSTR x1, "ticks_between_spawn"
    mov x2, #40
    mov x3, #0
    mov x4, #0x7fffffff
    bl tr_getr
    str w0, [x20, #CF_TICKS]
.macro CFNUM key, default, at
    fmov d0, #\default
    add x0, sp, #CL_NV
    CSTR x1, "\key"
    bl tr_getf
    fmov s1, #\default
    fcvt s0, d0
    fcmp s0, #0.0
    fcsel s0, s0, s1, ge
    str s0, [x20, #\at]
.endm
    CFNUM total_mobs, 6.0, CF_TOTAL
    CFNUM simultaneous_mobs, 2.0, CF_SIMUL
    CFNUM total_mobs_added_per_player, 2.0, CF_TOTALP
    CFNUM simultaneous_mobs_added_per_player, 1.0, CF_SIMULP
    add x0, sp, #CL_ITEM
    add x1, sp, #CL_NV
    CSTR x2, "items_to_drop_when_ominous"
    bl tr_get
    cbz w0, 3f
    add x0, sp, #CL_ITEM
    add x1, sp, #CL_NAME
    bl tr_ident
    cbnz x0, 4f
3:  CSTR x0, "minecraft:spawners/trial_chamber/items_to_drop_when_ominous"
4:  bl _loot_find
    str w0, [x20, #CF_ITEMS]
    mov w22, #0
    add x0, sp, #CL_ITEM
    add x1, sp, #CL_NV
    CSTR x2, "spawn_potentials"
    bl tr_get
    cmp w0, #TAG_LIST
    b.ne 5f
    mov x0, #0
    add x1, sp, #CL_ITEM
    mov w2, #3                      ; only whether there is any
    bl tr_pick
    mov w22, w0
5:  str w22, [x20, #CF_HASMOB]
    LEAVE

.section __TEXT,__const
tl_keys:
.irp k, registered_players, current_mobs, cooldown_ends_at, next_mob_spawns_at, total_mobs_spawned, spawn_data, ejecting_loot_table
    .asciz "\k"
.endr
    .byte 0
tl_cfkeys: .asciz "normal_config"
    .asciz "ominous_config"
    .byte 0
.text
.p2align 2

; tl_open(x20 BE*) -> x0 its record, read once (T load)
.set TO_ROOT, 0
.set TO_NV, 48
.set TO_SIZE, 96
tl_open:
    ldr x0, [x20, #TR_PTR]
    cbz x0, 1f
    ret
1:  ENTER TO_SIZE
    mov x0, #TL_SIZE
    bl _rt_alloc
    mov x21, x0
    str x0, [x20, #TR_PTR]
    ldr q0, [x20, #TR_KEEP]
    str q0, [x21, #TL_SPIN]
    mov w9, #-1
    str w9, [x21, #TL_TYPE]
    mov x0, sp
    ldr x1, [x20, #BE_RAW]
    bl tr_view
    add x0, sp, #TO_NV
    mov x1, sp
    CSTR x2, "registered_players"
    bl tr_get
    add x0, sp, #TO_NV
    add x1, x21, #TL_DET
    mov w2, #DETMAX
    mov w3, #0
    bl tr_rduuids
    str w0, [x21, #TL_NDET]
    add x0, sp, #TO_NV
    mov x1, sp
    CSTR x2, "current_mobs"
    bl tr_get
    add x0, sp, #TO_NV
    add x1, x21, #TL_MOB
    mov w2, #MOBMAX
    mov w3, #0
    bl tr_rduuids
    str w0, [x21, #TL_NMOB]
    mov w9, #40                     ; its mobs may be in chunks that come later
    cmp w0, #0
    csel w9, w9, wzr, ne
    str w9, [x21, #TL_GRACE]
    mov x0, sp
    CSTR x1, "cooldown_ends_at"
    mov x2, #0
    bl tr_getn
    str x0, [x21, #TL_COOL]
    mov x0, sp
    CSTR x1, "next_mob_spawns_at"
    mov x2, #0
    bl tr_getn
    str x0, [x21, #TL_NEXT]
.macro TLNUM key, default, low, high, at
    mov x0, sp
    CSTR x1, "\key"
    MOV32 w2, \default
    mov x3, #\low
    MOV32 w4, \high
    bl tr_getr
    str w0, [x21, #\at]
.endm
    TLNUM total_mobs_spawned, 0, 0, 0x7fffffff, TL_TOTAL
    TLNUM target_cooldown_length, 36000, 0, 0x7fffffff, TL_CDLEN
    TLNUM required_player_range, 14, 1, 128, TL_RANGE
    add x0, sp, #TO_NV
    mov x1, sp
    CSTR x2, "ejecting_loot_table"
    bl tr_get
    add x0, sp, #TO_NV
    bl tl_settable
    add x0, sp, #TO_NV
    mov x1, sp
    CSTR x2, "normal_config"
    bl tr_get
    add x0, x21, #TL_CF0
    add x1, sp, #TO_NV
    bl tl_load
    add x0, sp, #TO_NV
    mov x1, sp
    CSTR x2, "ominous_config"
    bl tr_get
    add x0, x21, #TL_CF1
    add x1, sp, #TO_NV
    bl tl_load
    add x0, sp, #TO_NV
    mov x1, sp
    CSTR x2, "spawn_data"
    bl tr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #TO_NV
    bl tr_blob
    bl tl_setdata
9:  str wzr, [x21, #TL_DIRTY]
    mov x0, x21
    LEAVE
; tl_settable(x0 const NV* or an entry of type 0): the loot table it is handing out
tl_settable:
    ENTER NAMEROOM
    mov x1, sp
    bl tr_ident
    cbz x0, 1f
    mov x19, x0
    bl _strlen
    add x20, x0, #1
    mov x0, x20
    bl _rt_alloc
    str x0, [x21, #TL_TABLE]
    mov x1, x19
    mov x2, x20
    bl _memcpy
1:  LEAVE
; tl_setdata(x0 blob or 0): the next thing it spawns
tl_setdata:
    ENTER SD_SIZE+NV_SIZE
    ldr x9, [x21, #TL_DATA]
    str x0, [x21, #TL_DATA]
    mov x20, x0
    mov x0, x9
    bl _rt_free
    mov w9, #-1
    stp w9, wzr, [x21, #TL_TYPE]
    mov w9, #1
    str w9, [x21, #TL_DIRTY]
    cbz x20, 9f
    add x0, sp, #SD_SIZE
    mov x1, x20
    bl tr_view
    mov x0, sp
    add x1, sp, #SD_SIZE
    bl tr_sd
    cbnz w0, 1f
    bl tr_empty                     ; it cannot be read: nothing (only from a saved world)
    mov x20, x0
    ldr x9, [x21, #TL_DATA]
    str x20, [x21, #TL_DATA]
    mov x0, x9
    bl _rt_free
    b 9f
1:  ldr w9, [sp, #SD_TYPE]
    ldr w10, [sp, #SD_FLAGS]
    ubfx w10, w10, #SDB_ID, #1
    stp w9, w10, [x21, #TL_TYPE]    ; and TL_HASID
9:  LEAVE
; tl_free(x0 its record): all but the record itself
tl_free:
    ENTER
    mov x21, x0
.irp at, TL_DATA, TL_TABLE, TL_CF0+CF_BLOB, TL_CF1+CF_BLOB
    ldr x0, [x21, #\at]
    bl _rt_free
.endr
    ldr x0, [x21, #TL_ITEMS]
    ldr w1, [x21, #TL_NITEMS]
    bl tr_unroll
    LEAVE
; tl_write(NW*, BE*): for _bg_rawput (T save). The configs stay in BE_RAW as they are
tl_write:
    ENTER
    mov x19, x0
    ldr x21, [x1, #TR_PTR]
    CSTR x1, "registered_players"
    add x2, x21, #TL_DET
    ldr w3, [x21, #TL_NDET]
    bl tr_wruuids
    mov x0, x19
    CSTR x1, "current_mobs"
    add x2, x21, #TL_MOB
    ldr w3, [x21, #TL_NMOB]
    bl tr_wruuids
    ldr x2, [x21, #TL_COOL]
    cbz x2, 1f
    mov x0, x19
    CSTR x1, "cooldown_ends_at"
    bl _nbtw_long
1:  ldr x2, [x21, #TL_NEXT]
    cbz x2, 2f
    mov x0, x19
    CSTR x1, "next_mob_spawns_at"
    bl _nbtw_long
2:  ldr w2, [x21, #TL_TOTAL]
    cbz w2, 3f
    mov x0, x19
    CSTR x1, "total_mobs_spawned"
    bl _nbtw_int
3:  ldr x2, [x21, #TL_DATA]
    cbz x2, 4f
    mov x0, x19
    CSTR x1, "spawn_data"
    bl tr_wrblob
4:  ldr x2, [x21, #TL_TABLE]
    cbz x2, 5f
    mov x0, x19
    CSTR x1, "ejecting_loot_table"
    bl _nbtw_string
5:  LEAVE

; tl_cf() -> x0 the config that counts now. Leaf
tl_cf:
    ldr w9, [x21, #TL_OMIN]
    add x0, x21, #TL_CF0
    add x10, x21, #TL_CF1
    cmp w9, #0
    csel x0, x0, x10, eq
    ret
; tl_draw(x0 const CF*) -> w0 1: one of its potentials is the next thing now, 0 there is none
tl_draw:
    ENTER 3*NV_SIZE
    ldr x1, [x0, #CF_BLOB]
    cbz x1, 8f
    mov x0, sp
    bl tr_view
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "spawn_potentials"
    bl tr_get
    cmp w0, #TAG_LIST
    b.ne 8f
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    mov w2, #1
    bl tr_pick
    tbnz w0, #31, 8f
    add x0, sp, #2*NV_SIZE
    bl tr_blob
    bl tl_setdata
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; tl_next(): something is the next one (getOrCreateNextSpawnData)
tl_next:
    ldr x9, [x21, #TL_DATA]
    cbnz x9, 2f
    str x30, [sp, #-16]!
    bl tl_cf
    bl tl_draw
    cbnz w0, 1f
    bl tr_empty
    bl tl_setdata
1:  ldr x30, [sp], #16
2:  ret
; tl_hasmob() -> w0 1 when it has something to spawn (hasMobToSpawn)
tl_hasmob:
    str x30, [sp, #-16]!
    bl tl_next
    bl tl_cf
    ldr w9, [x0, #CF_HASMOB]
    ldr w10, [x21, #TL_HASID]
    orr w9, w9, w10
    cmp w9, #0
    cset w0, ne
    ldr x30, [sp], #16
    ret
; tl_can() -> w0 1 when it may spawn in this world (canSpawnInLevel)
tl_can:
    str x30, [sp, #-16]!
    ldr w9, [x19, #LVL_DIFFICULTY]
    mov w0, #0
    cbz w9, 1f
    ADR x9, tr_ids
    ldr w0, [x9, #I_WORK]
    bl tr_rule
    cbz w0, 1f
    ADR x9, tr_ids
    ldr w0, [x9, #I_MOBS]
    bl tr_rule
1:  ldr x30, [sp], #16
    ret
; tl_stats(): resetStatistics. Leaf, x9-x12
tl_stats:
    ldp x9, x10, [x21, #TL_COOL]    ; and TL_NEXT
    ldp w11, w12, [x21, #TL_TOTAL]  ; and TL_NDET
    orr x9, x9, x10
    orr w11, w11, w12
    orr x9, x9, x11
    cbz x9, 1f
    stp xzr, xzr, [x21, #TL_COOL]
    stp wzr, wzr, [x21, #TL_TOTAL]
    mov w9, #1
    str w9, [x21, #TL_DIRTY]
1:  ret
; tl_reset(): reset
tl_reset:
    str x30, [sp, #-16]!
    str wzr, [x21, #TL_NMOB]
    mov x0, #0
    bl tl_setdata
    ldr x30, [sp], #16
    b tl_stats

; tl_looks() -> w0 1 in the ticks in which it looks for players: every 20, at a time of its own (T looks_for_players). x22 now.
; Leaf, x9-x11
tl_looks:
    MOV64 x9, 0x2000000800          ; from P to BlockPos.asLong
    eor x9, x23, x9
    add x9, x9, x22
    mov x10, #20
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cmp x9, #0
    cset w0, eq
    ret
; tl_waits() -> w0 1 when this tick would change nothing (T waits). Leaf, x9-x12
tl_waits:
    str x30, [sp, #-16]!
    ldr w9, [x21, #TL_OMIN]
    ldp w10, w11, [x21, #TL_NDET]   ; and TL_NMOB
    orr w10, w10, w11
    cmp w9, w25
    ccmp w10, #0, #0, eq
    b.ne 8f
    bl tl_looks
    cmp w24, #TS_WAITING
    b.ne 1f
    cbnz w0, 8f
    ldp x9, x10, [x21, #TL_COOL]
    ldr w11, [x21, #TL_TOTAL]
    orr x9, x9, x10
    orr x9, x9, x11
    ldr w0, [x21, #TL_HASID]
    cbz x9, 9f
    b 8f
1:  cmp w24, #TS_COOLDOWN
    b.ne 8f
    cbz w0, 2f
    cbz w25, 8f
2:  ldr x9, [x21, #TL_COOL]
    cmp x22, x9
    cset w0, lt
    b 9f
8:  mov w0, #0
9:  ldr x30, [sp], #16
    ret

; tl_find(): tr_found[i] is the living entity of each mob it counts, or 0. One pass over the level's entities
tl_find:
    ldr w9, [x21, #TL_NMOB]
    cbnz w9, 1f
    ret
1:  ENTER
    ADR x0, tr_found
    mov x1, #8*MOBMAX
    bl _bzero
    mov x0, x19
    ADR x1, 2f
    mov x2, x21
    bl _ent_each
    LEAVE
2:  ldp x9, x10, [x0, #EN_UUID]     ; (EN*, record). Leaf
    ldr w11, [x1, #TL_NMOB]
    add x12, x1, #TL_MOB
    ADR x13, tr_found
3:  ldp x14, x15, [x12], #16
    cmp x14, x9
    ccmp x15, x10, #0, eq
    b.eq 4f
    add x13, x13, #8
    subs w11, w11, #1
    b.ne 3b
    ret
4:  ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 5f
    stp x0, x13, [sp, #-32]!
    str x30, [sp, #16]
    ldr w0, [x0, #EN_TYPE]
    bl tr_ismob
    mov w9, w0
    ldr x30, [sp, #16]
    ldp x0, x13, [sp], #32
    cbz w9, 41f
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 5f
41: str x0, [x13]
5:  ret
; tl_mobs(): those that died or are more than 47 blocks away do not count any more (T server_tick)
tl_mobs:
    ldr w9, [x21, #TL_NMOB]
    cbnz w9, 1f
    ret
1:  ENTER
    bl tl_find
    ldr w24, [x21, #TL_NMOB]
    mov w25, #0
    mov w26, #0
2:  ADR x9, tr_found
    ldr x27, [x9, w25, uxtw #3]
    cbz x27, 3f
    ldp d0, d1, [x27, #EN_POS]
    ldr d2, [x27, #EN_POS+16]
    bl tr_dist
    mov x9, #47*47
    scvtf d1, x9
    fcmp d0, d1
    b.gt 3f
    ADR x9, tr_found
    str x27, [x9, w26, uxtw #3]
    add x10, x21, #TL_MOB
    add x11, x10, w25, uxtw #4
    add x10, x10, w26, uxtw #4
    ldp x12, x13, [x11]
    stp x12, x13, [x10]
    add w26, w26, #1
3:  add w25, w25, #1
    cmp w25, w24
    b.ne 2b
    cmp w26, w24
    b.eq 9f
    str w26, [x21, #TL_NMOB]
    bl tl_cf
    ldrsw x9, [x0, #CF_TICKS]
    add x9, x9, x22
    str x9, [x21, #TL_NEXT]
    mov w9, #1
    str w9, [x21, #TL_DIRTY]
9:  LEAVE
; tl_order(x0 const u64 list[][2], w1 n up to 64, x2 u8 out[n]): the order in which Java's HashSet<UUID> gives them (T hash_order).
; Leaf, x9-x17
tl_order:
    mov w9, #16                     ; its table: three quarters full at most
1:  add w10, w9, w9, lsl #1
    cmp w1, w10, lsr #2
    b.ls 2f
    lsl w9, w9, #1
    b 1b
2:  sub w9, w9, #1
    mov w3, #0                      ; put each behind those with the same bucket or a lower one
3:  cmp w3, w1
    b.hs 9f
    add x10, x0, w3, uxtw #4
    ldp x11, x12, [x10]
    eor x11, x11, x12
    eor x11, x11, x11, lsr #32
    eor w11, w11, w11, lsr #16
    and w11, w11, w9                ; its bucket
    mov w4, w3
4:  cbz w4, 6f
    sub w5, w4, #1
    ldrb w6, [x2, w5, uxtw]
    add x10, x0, w6, uxtw #4
    ldp x12, x13, [x10]
    eor x12, x12, x13
    eor x12, x12, x12, lsr #32
    eor w12, w12, w12, lsr #16
    and w12, w12, w9
    cmp w12, w11
    b.ls 6f
    strb w6, [x2, w4, uxtw]
    mov w4, w5
    b 4b
6:  strb w3, [x2, w4, uxtw]
    add w3, w3, #1
    b 3b
9:  ret

; tr_hit(x0 const f64 from[3], x1 const f64 to[3], x2 i32 out[3]; x19) -> w0 1: the first block a line of sight meets, without fluids
; (ClipContext.Block.VISUAL; glass and the like let it through)
.set HR_FROM, 0
.set HR_TO, 24
.set HR_NUDGED, 48
.set HR_OUT, 72                     ; i32[3]
.set HR_SIZE, 96
tr_hit:
    ENTER HR_SIZE
    mov x20, x2
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d6, d3, d3
    fmadd d6, d4, d4, d6
    fmadd d6, d5, d5, d6
    MOV64 x9, 0x3e7ad7f29abcaf48    ; 1e-7
    fmov d7, x9
    fcmp d6, d7
    b.mi 8f
    MOV64 x9, 0x3f50624dd2f1a9fc    ; 0.001: from where it counts as inside of a shape
    fmov d7, x9
    fmadd d0, d3, d7, d0
    fmadd d1, d4, d7, d1
    fmadd d2, d5, d7, d2
    stp d0, d1, [sp, #HR_NUDGED]
    str d2, [sp, #HR_NUDGED+16]
    mov x0, sp
    add x1, sp, #HR_TO
    ADR x2, tr_cell
    mov x3, sp
    bl _ray_traverse
    cbz w0, 8f
    ldp w9, w10, [sp, #HR_OUT]
    ldr w11, [sp, #HR_OUT+8]
    stp w9, w10, [x20]
    str w11, [x20, #8]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; tr_cell(ctx, w1 x, w2 y, w3 z) -> w0 1 when the block there is in the way
tr_cell:
    ENTER 32
    mov x20, x0
    ADR x28, _bx                    ; whatever _ray_traverse has in our registers
    ldr x19, [x28, #BX_LVL]
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov x0, x19
    bl _lvl_get
    cbz w0, 8f
    mov w26, w0
.irp c, Transparent, StainedGlass, TintedGlass, WaterloggedTransparent, WeatheringCopperGrate, IronBars, WeatheringCopperBars, StainedGlassPane, PowderSnow
    BISA w26, \c, 8f
.endr
    BISA w26, SoulSand, 7f
    BISA w26, Mud, 7f
    ADR x24, tr_boxes
    mov x0, x24
    mov w1, w26
    mov w2, w21
    mov w3, w22
    mov w4, w23
    BISA w26, Fence, 1f
    BISA w26, SnowLayer, 1f
    mov x0, x24
    mov w1, w26
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _block_boxes
    b 2f
1:  mov x0, x24
    mov w1, w26
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _block_outline
2:  cbz w0, 8f
    mov w25, w0
3:  ldp d0, d1, [x20, #HR_NUDGED]
    ldr d2, [x20, #HR_NUDGED+16]
    ldp d3, d4, [x24]
    ldp d5, d6, [x24, #16]
    ldp d7, d16, [x24, #32]
    fcmp d0, d3
    fccmp d1, d4, #8, ge
    fccmp d2, d5, #8, ge
    b.lt 4f
    fcmp d0, d6
    fccmp d1, d7, #0, lt
    fccmp d2, d16, #0, lt
    b.lt 7f
4:  mov x0, x24
    mov x1, x20
    add x2, x20, #HR_TO
    mov x3, sp
    bl _aabb_clip
    tbz w0, #31, 7f
    add x24, x24, #48
    subs w25, w25, #1
    b.ne 3b
8:  mov x0, #0
    LEAVE
7:  stp w21, w22, [x20, #HR_OUT]
    str w23, [x20, #HR_OUT+8]
    mov x0, #1
    LEAVE
; tl_sees(x0 const f64 place[3]) -> w0 1 when nothing is between that place and the spawner's middle (T in_line_of_sight)
tl_sees:
    ENTER 48
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x1, sp
    add x2, sp, #24
    bl tr_hit
    cbz w0, 1f
    ldp w9, w10, [sp, #24]
    ldr w11, [sp, #32]
    ldp w12, w13, [x20, #BE_POS]
    ldr w14, [x20, #BE_POS+8]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    ccmp w11, w14, #0, eq
    cset w0, eq
    LEAVE
1:  mov w0, #1
    LEAVE

; tl_player() -> x0 PL* of the player this window has, 0 without one in this level or one it does not count: in creative mode or a
; spectator. Leaf, x9-x11
tl_player:
    ADR x9, _ent_g
    ldr x0, [x9, #G_PLAYER]
    ldr x10, [x9, #G_PLEVEL]
    ldr w11, [x9, #G_PFLAGS]
    cmp x10, x19
    csel x0, x0, xzr, eq
    mov w10, #EPF_SPECTATOR|EPF_CREATIVE
    tst w11, w10
    csel x0, x0, xzr, eq
    ret
; tl_eye(x0 PL*, x1 f64 out[3]). Leaf
tl_eye:
    ldp d0, d1, [x0, #PL_POS]
    ldr d2, [x0, #PL_POS+16]
    ldr s3, [x0, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [x1]
    str d2, [x1, #16]
    ret
; tl_detect(w0 1 = it has to see them) -> w0 1 when the player is in its range (PlayerDetector.NO_CREATIVE_PLAYERS)
tl_detect:
    ENTER 32
    mov w24, w0
    bl tl_player
    cbz x0, 8f
    mov x25, x0
    ldp d0, d1, [x25, #PL_POS]
    ldr d2, [x25, #PL_POS+16]
    bl tr_dist
    ldr w9, [x21, #TL_RANGE]
    mul w9, w9, w9
    scvtf d1, w9
    fcmp d0, d1
    b.pl 8f
    cbz w24, 7f
    mov x0, x25
    mov x1, sp
    bl tl_eye
    mov x0, sp
    bl tl_sees
    LEAVE
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; tl_try(w24 TS_): tryDetectPlayers
tl_try:
    ENTER 32
    bl tl_looks
    cbz w0, 9f
    ldr w9, [x21, #TL_OMIN]
    cmp w24, #TS_COOLDOWN
    ccmp w9, #0, #4, eq
    b.ne 9f
    mov w0, #1
    bl tl_detect
    mov w26, w0
    mov w27, #0                     ; became ominous
    ldr w9, [x21, #TL_OMIN]
    cbnz w9, 2f
    cbz w26, 2f
    ADR x9, _ent_g
    ldr x25, [x9, #G_VIT]
    cbz x25, 2f
    ADR x9, tr_ids
    ldr w1, [x9, #I_TOMEN]
    mov x0, x25
    bl _vit_effect
    tbz w0, #31, 1f
    ADR x9, tr_ids
    ldr w1, [x9, #I_BOMEN]
    mov x0, x25
    bl _vit_effect
    tbnz w0, #31, 2f
    mov w1, w0
    mov x0, x25
    bl tl_omen
1:  bl tl_player
    mov x1, sp
    bl tl_eye
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    mov x0, x19
    mov w1, #3020
    mov w5, #0
    bl _lvl_event
    bl tl_ominous
    mov w27, #1
2:  cmp w24, #TS_COOLDOWN
    ccmp w27, #0, #0, eq
    b.eq 9f
    ldr w9, [x21, #TL_NDET]
    cbz w9, 3f
    mov w0, #0
    bl tl_detect
    mov w26, w0
3:  cbz w26, 9f
    ADR x9, _passive_player_uuid
    ldp x0, x1, [x9]
    add x2, x21, #TL_DET
    ldr w3, [x21, #TL_NDET]
    bl tr_hasuuid
    cbnz w0, 9f
    ldr w10, [x21, #TL_NDET]
    cmp w10, #DETMAX
    b.hs 9f
    ADR x9, _passive_player_uuid
    ldp x0, x1, [x9]
    add x9, x21, #TL_DET
    add x9, x9, w10, uxtw #4
    stp x0, x1, [x9]
    add w2, w10, #1
    str w2, [x21, #TL_NDET]
    mov w9, #1
    str w9, [x21, #TL_DIRTY]
    add x9, x22, #40
    ldr x10, [x21, #TL_NEXT]
    cmp x9, x10
    csel x9, x9, x10, gt
    str x9, [x21, #TL_NEXT]
    cbnz w27, 9f
    ldr w9, [x21, #TL_OMIN]
    mov w1, #3013
    mov w10, #3019
    cmp w9, #0
    csel w1, w1, w10, eq
    mov x0, x23
    bl _bx_levent
9:  LEAVE
; tl_omen(x0 VT*, w1 level of Bad Omen): it becomes Trial Omen, 15 minutes for each level (transformBadOmenIntoTrialOmen)
tl_omen:
    ENTER EI_SIZE
    mov x24, x0
    add w9, w1, #1
    MOV32 w10, 18000
    mul w9, w9, w10
    ADR x10, tr_ids
    ldp w11, w1, [x10, #I_TOMEN]    ; and I_BOMEN
    stp w11, wzr, [sp]
    mov w12, #6                     ; particles and icon
    stp w9, w12, [sp, #EI_DUR]
    bl _vit_effect_remove
    mov x0, x24
    mov x1, sp
    bl _vit_effect_add
    ADR x9, tr_ids
    ldr w1, [x9, #I_OMSND]
    tbnz w1, #31, 1f
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    mov x0, x19
    bl _lvl_sound
1:  LEAVE
; tl_ominous(): applyOminous: its mobs go and the ominous config begins. tr_found is of this tick
tl_ominous:
    ENTER
    mov x0, x23
    mov w1, #3020
    mov w2, #1
    bl _bx_levent
    mov w24, #0
1:  ldr w9, [x21, #TL_NMOB]
    cmp w24, w9
    b.hs 2f
    ADR x9, tr_found
    ldr x25, [x9, w24, uxtw #3]
    add w24, w24, #1
    cbz x25, 1b
    ldp d0, d1, [x25, #EN_POS]
    ldr d2, [x25, #EN_POS+16]
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    mov x0, x19
    mov w1, #3012
    mov w5, #0
    bl _lvl_event
    mov w26, #0                     ; what it surely drops stays here (dropPreservedEquipment)
11: add x27, x25, #EN_EQUIP
    SKAT x27, x27, x26
    ldr w9, [x27, #SK_COUNT]
    cmp w9, #0
    b.le 12f
    mov x0, x25
    mov w1, w26
    bl _gear_chance
    fmov s1, #1.0
    fcmp s0, s1
    b.le 12f
    mov x0, x19
    mov x1, x27
    ldp d0, d1, [x25, #EN_POS]
    ldr d2, [x25, #EN_POS+16]
    bl _ent_drop
    mov x0, x27
    bl _item_clear
12: add w26, w26, #1
    cmp w26, #6
    b.ne 11b
    mov x0, x25
    bl _ent_remove
    b 1b
2:  mov w9, #1
    str w9, [x21, #TL_OMIN]
    str w9, [x21, #TL_DIRTY]
    ldr w9, [x21, #TL_CF1+CF_HASMOB]
    cbz w9, 3f
    mov x0, #0
    bl tl_setdata
3:  str wzr, [x21, #TL_TOTAL]
    str wzr, [x21, #TL_NMOB]
    ldrsw x9, [x21, #TL_CF1+CF_TICKS]
    add x9, x9, x22
    add x10, x22, #160
    stp x10, x9, [x21, #TL_COOL]
    LEAVE

; tl_target(s0 base, s1 for each player, w0 players more than one) -> w0 (calculateTarget..Mobs). Leaf
tl_target:
    scvtf s2, w0
    fmul s1, s1, s2
    fadd s0, s0, s1
    fcvtms w0, s0
    ret

; tl_server(w24 TS_, w25 ominous, x22 now): tickServer (T server_tick, tick_and_get_next)
tl_server:
    ENTER
    str w25, [x21, #TL_OMIN]
    ldr w9, [x21, #TL_GRACE]
    cbz w9, 1f
    sub w9, w9, #1                  ; just loaded: are all its mobs here?
    str w9, [x21, #TL_GRACE]
    bl tl_find
    ldr w10, [x21, #TL_NMOB]
    ADR x9, tr_found
11: cbz w10, 12f
    sub w10, w10, #1
    ldr x11, [x9], #8
    cbnz x11, 11b
    b 99f
12: str wzr, [x21, #TL_GRACE]
1:  bl tl_mobs
    ADR x9, tl_jumps
    ldrsw x10, [x9, w24, uxtw #2]
    add x9, x9, x10
    br x9
.p2align 2
tl_jumps: .long tl_inactive-tl_jumps, tl_waiting-tl_jumps, tl_active-tl_jumps, tl_opening-tl_jumps, tl_ejecting-tl_jumps, tl_cooling-tl_jumps
tl_inactive:
    ldr w9, [x21, #TL_DISP]
    cbnz w9, 2f
    bl tl_next                      ; getOrCreateDisplayEntity, once
    ldr w9, [x21, #TL_TYPE]
    mvn w9, w9
    lsr w9, w9, #31
    str w9, [x21, #TL_DISP]
2:  mov w0, w9                      ; TS_WAITING or TS_INACTIVE
    b tl_to
tl_waiting:
    bl tl_can
    cbnz w0, 1f
    bl tl_stats
    b tl_stay
1:  bl tl_hasmob
    cbz w0, tl_to
    bl tl_try
    ldr w9, [x21, #TL_NDET]
    cmp w9, #0
    cinc w0, w24, ne
    b tl_to
tl_active:
    bl tl_can
    cbnz w0, 1f
    bl tl_stats
    mov w0, #TS_WAITING
    b tl_to
1:  bl tl_hasmob
    cbz w0, tl_to
    bl tl_cf                        ; as it was before it looks for players
    mov x26, x0
    ldr w9, [x21, #TL_NDET]
    subs w27, w9, #1
    csel w27, w27, wzr, gt
    bl tl_try
    ldr w9, [x21, #TL_OMIN]
    cbz w9, 2f
    bl tl_item
2:  ldr s0, [x26, #CF_TOTAL]
    ldr s1, [x26, #CF_TOTALP]
    mov w0, w27
    bl tl_target
    ldr w9, [x21, #TL_TOTAL]
    cmp w9, w0
    b.lt 3f
    ldr w9, [x21, #TL_NMOB]
    cbnz w9, tl_stay
    ldrsw x9, [x21, #TL_CDLEN]
    add x9, x9, x22
    stp x9, xzr, [x21, #TL_COOL]
    str wzr, [x21, #TL_TOTAL]
    bl tl_mark
    mov w0, #TS_OPENING
    b tl_to
3:  ldr x9, [x21, #TL_NEXT]
    cmp x22, x9
    b.lt tl_stay
    ldr s0, [x26, #CF_SIMUL]
    ldr s1, [x26, #CF_SIMULP]
    mov w0, w27
    bl tl_target
    ldr w9, [x21, #TL_NMOB]
    cmp w9, w0
    b.ge tl_stay
    cmp w9, #MOBMAX
    b.hs tl_stay
    bl tl_spawn
    cbz x0, tl_stay
    ldp x9, x10, [x0, #EN_UUID]
    ldr w11, [x21, #TL_NMOB]
    add x12, x21, #TL_MOB
    add x12, x12, w11, uxtw #4
    stp x9, x10, [x12]
    add w11, w11, #1
    str w11, [x21, #TL_NMOB]
    ldr w9, [x21, #TL_TOTAL]
    add w9, w9, #1
    str w9, [x21, #TL_TOTAL]
    ldrsw x9, [x26, #CF_TICKS]
    add x9, x9, x22
    str x9, [x21, #TL_NEXT]
    bl tl_mark
    mov x0, x26
    bl tl_draw
    b tl_stay
tl_opening:
    bl 8f
    scvtf s0, x22
    scvtf s1, x9
    MOV32 w9, 0x42200000            ; 40
    fmov s2, w9
    fadd s1, s1, s2
    fcmp s0, s1
    b.lt tl_stay
    mov w0, #SN_TOPEN
    fmov s0, #1.0
    fmov s1, #1.0
    bl tr_sound
    mov w0, #TS_EJECTING
    b tl_to
8:  ldr x9, [x21, #TL_COOL]         ; when it was done with
    ldrsw x10, [x21, #TL_CDLEN]
    sub x9, x9, x10
    ret
tl_ejecting:
    bl 8b
    sub x9, x22, x9
    scvtf s0, x9
    fcvtzs x9, s0
    mov x10, #30
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cbnz x9, tl_stay
    bl tl_mark
    ldr w9, [x21, #TL_NDET]
    cbnz w9, 1f
    mov w0, #SN_TCLOSE
    fmov s0, #1.0
    fmov s1, #1.0
    bl tr_sound
    ldr x0, [x21, #TL_TABLE]
    str xzr, [x21, #TL_TABLE]
    bl _rt_free
    mov w0, #TS_COOLDOWN
    b tl_to
1:  bl tl_eject
    b tl_stay
tl_cooling:
    bl tl_try
    ldr w9, [x21, #TL_NDET]
    cbz w9, 1f
    str wzr, [x21, #TL_TOTAL]
    str xzr, [x21, #TL_NEXT]
    bl tl_mark
    mov w0, #TS_ACTIVE
    b tl_to
1:  ldr x9, [x21, #TL_COOL]
    cmp x22, x9
    b.lt tl_stay
    str wzr, [x21, #TL_OMIN]
    bl tl_reset
    mov w0, #TS_WAITING
    b tl_to
tl_stay:
    mov w0, w24
tl_to:                              ; w0 TS_ now
    ldr w9, [x21, #TL_OMIN]
    cmp w0, w24
    ccmp w9, w25, #0, eq
    b.eq 98f
    mov w1, w9
    bl tl_setstate
98: ldr w9, [x21, #TL_DIRTY]
    cbz w9, 99f
    str wzr, [x21, #TL_DIRTY]
    mov x0, x20
    bl _lvl_be_changed
99: LEAVE
tl_mark:
    mov w9, #1
    str w9, [x21, #TL_DIRTY]
    ret
; tl_setstate(w0 TS_, w1 ominous): its block shows it
tl_setstate:
    ENTER
    mov w24, w0
    mov w25, w1
    GET x23
    mov w1, #K_trial_spawner_state
    mov w2, w24
    bl _bx_pset
    mov w1, #K_ominous
    mov w2, w25
    bl _bx_pset
    mov w1, w0
    mov x0, x23
    bl _bx_set3
    LEAVE

; tl_eject(): one player's reward (T EjectingReward, GT eject)
tl_eject:
    ENTER 3*NV_SIZE+DETMAX+16
    ldr x9, [x21, #TL_TABLE]
    cbnz x9, 3f
    bl tl_cf
    ldr x1, [x0, #CF_BLOB]
    mov x0, sp
    bl tr_view
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "loot_tables_to_eject"
    bl tr_get
    cmp w0, #TAG_LIST
    b.ne 1f
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    mov w2, #0
    bl tr_pick
    tbnz w0, #31, 5f
    add x0, sp, #2*NV_SIZE
    b 2f
1:  mov w1, #2                      ; consumables or a key, one as likely as the other
    bl tr_int
    CSTR x9, "minecraft:spawners/trial_chamber/consumables"
    CSTR x10, "minecraft:spawners/trial_chamber/key"
    cmp w0, #0
    csel x22, x9, x10, eq
    mov x0, x22
    bl _strlen
    add x24, x0, #1
    mov x0, x24
    bl _rt_alloc
    str x0, [x21, #TL_TABLE]
    mov x1, x22
    mov x2, x24
    bl _memcpy
    b 3f
2:  bl tl_settable
3:  ldr x0, [x21, #TL_TABLE]
    cbz x0, 5f
    bl _loot_find
    mov w1, #1
    bl tr_roll
    mov x22, x0
    mov w24, w1
    cbz w24, 5f
    mov w25, #0
4:  SKAT x0, x22, x25
    bl tr_throw
    add w25, w25, #1
    cmp w25, w24
    b.ne 4b
    mov x0, x22
    mov w1, w24
    bl tr_unroll
    mov x0, x23
    mov w1, #3014
    mov w2, #0
    bl _bx_levent
5:  add x0, x21, #TL_DET            ; one player less, the first the set gives
    ldr w1, [x21, #TL_NDET]
    add x2, sp, #3*NV_SIZE
    bl tl_order
    ldrb w9, [sp, #3*NV_SIZE]
    ldr w10, [x21, #TL_NDET]
    sub w10, w10, #1
    str w10, [x21, #TL_NDET]
    sub w2, w10, w9
    add x0, x21, #TL_DET
    add x0, x0, w9, uxtw #4
    add x1, x0, #16
    lsl w2, w2, #4
    bl _memmove
    LEAVE

; tl_spawn() -> x0 EN* or 0 (T spawn_mob)
tl_spawn:
    ENTER TS_SIZE
    bl tl_next
    add x0, sp, #TS_NV
    ldr x1, [x21, #TL_DATA]
    bl tr_view
    mov x27, sp
    mov x0, sp
    add x1, sp, #TS_NV
    bl tr_sd
    ldr w25, [x27, #SD_TYPE]
    tbnz w25, #31, 8f
    ADR x9, tr_ids
    ldr w9, [x9, #I_PLAYER]
    cmp w9, w25
    b.eq 8f
    bl tr_setup
    bl tl_cf
    ldr w26, [x0, #CF_RANGE]
    bl tr_place
    mov w0, w25
    mov w1, #0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _spawn_clear
    cbz w0, 8f
    add x0, sp, #TS_BOX
    stp d8, d9, [x0]
    str d10, [x0, #16]
    bl tl_sees
    cbz w0, 8f
    add x12, sp, #TS_BLK
    fcvtms w1, d8
    fcvtms w2, d9
    fcvtms w3, d10
    stp w1, w2, [x12]
    str w3, [x12, #8]
    mov w0, w25
    bl tr_ismob
    mov w24, w0
    cbz w24, 1f
    mov w0, w25
    add x12, sp, #TS_BLK
    ldp w1, w2, [x12]
    ldr w3, [x12, #8]
    mov w4, #RS_TRIAL
    bl _spawn_rules
    cbz w0, 8f
1:  ldr w9, [x27, #SD_FLAGS]
    tbz w9, #SDB_RULES, 2f
    add x0, sp, #TS_BLK
    bl tr_lit
    cbz w0, 8f
2:  bl tr_flt
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    fmul s0, s0, s1
    str s0, [sp, #TS_YAW]
    cbz w24, 3f
    bl tr_snap
    mov w0, w25
    mov w1, #0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldr s3, [x27, #SD_SCALE]
    bl _spawn_fits
    cbz w0, 8f
3:  mov x0, x27
    mov w1, #RS_TRIAL
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldr s3, [sp, #TS_YAW]
    bl tr_make
    mov x22, x0
    cbz x0, 8f
    mov x0, x23
    mov w1, #3011
    ldr w2, [x21, #TL_OMIN]
    bl _bx_levent
    mov x0, x19
    mov w1, #3012
    add x12, sp, #TS_BLK
    ldp w2, w3, [x12]
    ldr w4, [x12, #8]
    ldr w5, [x21, #TL_OMIN]
    bl _lvl_event
    mov x0, x22
    add x1, sp, #TS_BLK
    bl tr_placed
    mov x0, x22
    LEAVE
8:  mov x0, #0
    LEAVE

; tl_item(): spawnOminousOminousItemSpawner: an item is drawn in every tick; every 8 seconds one appears above somebody
.set TI_FROM, 0                     ; f64[3]
.set TI_TO, 24
.set TI_HIT, 48                     ; i32[3]
.set TI_ORDER, 64
.set TI_RNG, TI_ORDER+MOBMAX
.set TI_SIZE, TI_RNG+32
tl_item:
    ENTER TI_SIZE
    ldr x9, [x21, #TL_ITEMS]
    cbnz x9, 1f
    ; which ones: the same for all spawners of 30 by 20 by 30 blocks
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    fmov s3, #30.0
    fmov s4, #20.0
    scvtf s0, w9
    scvtf s1, w10
    scvtf s2, w11
    fdiv s0, s0, s3
    fdiv s1, s1, s4
    fdiv s2, s2, s3
    fcvtms w9, s0
    fcvtms w10, s1
    fcvtms w11, s2
    PK x12, w9, w10, w11
    MOV64 x9, 0x2000000800
    eor x1, x12, x9
    ldr x9, [x19, #LVL_SEED]
    add x1, x1, x9
    add x0, sp, #TI_RNG
    bl _lr_seed
    bl tl_cf
    ldr w0, [x0, #CF_ITEMS]
    mov w1, #2
    add x2, sp, #TI_RNG
    bl tr_roll
    str x0, [x21, #TL_ITEMS]
    str w1, [x21, #TL_NITEMS]
1:  ldr x24, [x21, #TL_ITEMS]
    cbz x24, 9f
    ldr w9, [x21, #TL_NITEMS]
    mov w1, #0
    add x10, x24, #SK_COUNT
2:  ldr w11, [x10], #SK_SIZE
    add w1, w1, w11
    subs w9, w9, #1
    b.ne 2b
    bl tr_int
3:  ldr w9, [x24, #SK_COUNT]
    subs w0, w0, w9
    b.mi 4f
    add x24, x24, #SK_SIZE
    b 3b
4:  ldr x9, [x21, #TL_COOL]
    cmp x22, x9
    b.lt 9f
    ; players it knows, who live and are in its range
    bl tl_player
    cbz x0, 9f
    mov x25, x0
    ADR x9, _passive_player_uuid
    ldp x0, x1, [x9]
    add x2, x21, #TL_DET
    ldr w3, [x21, #TL_NDET]
    bl tr_hasuuid
    cbz w0, 9f
    ADR x9, _ent_g
    ldr x9, [x9, #G_VIT]
    cbz x9, 41f
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 9f
41: ldp d0, d1, [x25, #PL_POS]
    ldr d2, [x25, #PL_POS+16]
    bl 7f
    b.hi 9f
    ldp d8, d9, [x25, #PL_POS]
    ldr d10, [x25, #PL_POS+16]
    PLHEIGHT s11, x25
    add x0, x19, #LVL_RNG
    bl _lr_bool
    cbz w0, 6f
    ; or one of its mobs
    add x0, x21, #TL_MOB
    ldr w1, [x21, #TL_NMOB]
    add x2, sp, #TI_ORDER
    bl tl_order
    mov w26, #0                     ; those near enough stay in the order
    mov w27, #0
5:  ldr w9, [x21, #TL_NMOB]
    cmp w26, w9
    b.hs 52f
    add x9, sp, #TI_ORDER
    ldrb w10, [x9, w26, uxtw]
    add w26, w26, #1
    ADR x11, tr_found
    ldr x12, [x11, w10, uxtw #3]
    cbz x12, 5b
    mov w15, w10
    ldp d0, d1, [x12, #EN_POS]
    ldr d2, [x12, #EN_POS+16]
    bl 7f
    b.hi 5b
    add x9, sp, #TI_ORDER
    strb w15, [x9, w27, uxtw]
    add w27, w27, #1
    b 5b
52: cbz w27, 9f
    mov w0, #0
    cmp w27, #1
    b.eq 53f
    mov w1, w27
    bl tr_int
53: add x9, sp, #TI_ORDER
    ldrb w10, [x9, w0, uxtw]
    ADR x11, tr_found
    ldr x12, [x11, w10, uxtw #3]
    ldp d8, d9, [x12, #EN_POS]
    ldr d10, [x12, #EN_POS+16]
    ldr s11, [x12, #EN_HEIGHT]
6:  mov w1, #4                      ; two to five blocks over the head, or under the first block in the way
    bl tr_int
    fmov s1, #2.0
    fadd s0, s11, s1
    scvtf s1, w0
    fadd s0, s0, s1
    fcvt d0, s0
    fadd d1, d9, d0
    stp d8, d9, [sp, #TI_FROM]
    stp d10, d8, [sp, #TI_FROM+16]
    stp d1, d10, [sp, #TI_TO+8]
    fcvtms w9, d8
    fcvtms w10, d1
    fcvtms w11, d10
    stp w9, w10, [sp, #TI_HIT]
    str w11, [sp, #TI_HIT+8]
    mov x0, sp
    add x1, sp, #TI_TO
    add x2, sp, #TI_HIT
    bl tr_hit
    ldp w25, w26, [sp, #TI_HIT]
    ldr w27, [sp, #TI_HIT+8]
    sub w26, w26, #1
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    mov w1, w0
    ADR x0, tr_boxes
    mov w2, w25
    mov w3, w26
    mov w4, w27
    bl _block_boxes
    cbnz w0, 9f
    mov w1, #61                     ; three to six seconds
    bl tr_int
    add w0, w0, #60
    fmov d3, #0.5
    scvtf d0, w25
    scvtf d1, w26
    scvtf d2, w27
    fadd d8, d0, d3
    fadd d9, d1, d3
    fadd d10, d2, d3
    mov w1, w0
    mov x0, x24
    bl tr_hang
    bl tr_flt
    fmov s11, s0
    bl tr_flt
    fsub s0, s11, s0
    LF s1, 0.2
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s4, s0, s1
    fmov s3, #1.0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ADR x9, tr_ids
    ldr w1, [x9, #I_SND+4*SN_BEGIN]
    tbnz w1, #31, 61f
    mov x0, x19
    bl _lvl_sound
61: add x9, x22, #160
    str x9, [x21, #TL_COOL]
    bl tl_mark
9:  LEAVE
7:  ldp w9, w10, [x20, #BE_POS]     ; compares the distance of a place from its middle with its range. x9-x11
    ldr w11, [x20, #BE_POS+8]
    fmov d6, #0.5
    scvtf d3, w9
    scvtf d4, w10
    scvtf d5, w11
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    ldr w9, [x21, #TL_RANGE]
    mul w9, w9, w9
    scvtf d3, w9
    fcmp d0, d3
    ret

; the tick of the trial spawner x0
tl_tick:
    ENTER
    mov x20, x0
    bl tr_enter
    cbz w0, 9f
    bl tl_open
    mov x21, x0
    ldr x22, [x19, #LVL_TIME]
    GET x23
    mov w26, w0
    BNISA w26, TrialSpawner, 9f
    GP w26, trial_spawner_state
    mov w24, w0
    GP w26, ominous
    mov w25, w0
    bl tl_waits
    cbnz w0, 1f
    bl tl_server
1:  bl tl_client
9:  LEAVE

; tl_client(w24 TS_, w25 ominous): sparks, a sound now and then, and the mob inside turns (GV client_tick_trial_spawner)
tl_client:
    str wzr, [x21, #TL_SHOWS]
    cbnz w24, 1f
    ret
1:  ENTER
    ADR x9, tr_ids
    ldp w10, w11, [x9, #I_SMALL]
    cmp w25, #0
    csel w26, w10, w11, eq          ; small flames or those of soul fire
    ldr w10, [x9, #I_FLAME]
    csel w27, w10, w11, eq
    cmp w24, #TS_ACTIVE
    b.eq 2f
    cmp w24, #TS_COOLDOWN
    b.eq 3f
    ADR x0, tr_rng                  ; waiting, or handing out
    mov w1, #2
    bl _lr_bound
    cbnz w0, 5f
    LF s0, 0.9
    bl 8f
    mov w0, w26
    bl tr_puff
    b 5f
2:  fmov s0, #1.0
    bl 8f
    ADR x9, tr_ids
    ldr w0, [x9, #I_SMOKE]
    bl tr_puff
    mov w0, w27
    bl tr_puff
    b 5f
3:  LF s0, 0.9
    bl 8f
    ADR x0, tr_rng
    mov w1, #3
    bl _lr_bound
    cbnz w0, 31f
    ADR x9, tr_ids
    ldr w0, [x9, #I_SMOKE]
    bl tr_puff
31: mov x9, #20
    sdiv x10, x22, x9
    msub x9, x10, x9, x22
    cbnz x9, 9f
    movi d0, #0                     ; smoke out of the top, once a second
    fmov s0, wzr
    bl 7f
    fmov d0, #0.5
    fadd d9, d9, d0
    ADR x0, tr_rng
    mov w1, #4
    bl _lr_bound
    add w26, w0, #20
4:  ADR x9, tr_ids
    ldr w0, [x9, #I_SMOKE]
    bl tr_puff
    subs w26, w26, #1
    b.ne 4b
    b 9f
5:  cmp w24, #TS_ACTIVE
    b.hi 9f
    bl tr_sflt
    LF s1, 0.02
    fcmp s0, s1
    b.hi 6f
    bl tr_sflt
    fmov s1, #0.25
    fmov s2, #0.75
    fmadd s8, s0, s1, s2
    bl tr_sflt
    fmov s1, #0.5
    fadd s1, s0, s1
    fmov s0, s8
    cmp w25, #0
    mov w0, #SN_TAMB
    cinc w0, w0, ne
    bl tr_sound
6:  mov w9, #1
    str w9, [x21, #TL_SHOWS]
    ldr x9, [x21, #TL_NEXT]
    subs x9, x9, x22
    csel x9, x9, xzr, gt
    add x9, x9, #200
    scvtf d1, x9
    mov w10, #200
    mov w11, #1000
    cmp w24, #TS_ACTIVE
    csel w10, w11, w10, eq
    scvtf d0, w10
    fdiv d0, d0, d1
    ldr d1, [x21, #TL_SPIN]
    str d1, [x21, #TL_OSPIN]
    fadd d0, d0, d1
    bl tr_mod360
    str d0, [x21, #TL_SPIN]
9:  LEAVE
7:  ldp w9, w10, [x20, #BE_POS]     ; d8-d10 the middle
    ldr w11, [x20, #BE_POS+8]
    fmov d0, #0.5
    scvtf d8, w9
    scvtf d9, w10
    scvtf d10, w11
    fadd d8, d8, d0
    fadd d9, d9, d0
    fadd d10, d10, d0
    ret
8:  str x30, [sp, #-16]!            ; d8-d10 a place around the middle, s0 wide
    fmov s12, s0
    bl 7b
.irp r, d8, d9, d10
    bl tr_sflt
    fmov s1, #0.5
    fsub s0, s0, s1
    fmul s0, s0, s12
    fcvt d0, s0
    fadd \r, \r, d0
.endr
    ldr x30, [sp], #16
    ret

; tl_egg(w24 entity type, x1 const NV* its data or 0): the egg on the trial spawner x20 (T override_entity and
; override_entity_data, GS)
tl_egg:
    ENTER NW_SIZE+NI_SIZE+2*NV_SIZE+16
    str x1, [sp, #NW_SIZE+NI_SIZE+2*NV_SIZE]
    bl tl_open
    mov x21, x0
    bl tl_reset
    add x25, x21, #TL_CF0
    mov w26, #2
1:  mov x0, sp                      ; both configs written out, with that alone to spawn
    bl tr_nwopen
    add x0, sp, #NW_SIZE+NI_SIZE
    ldr x1, [x25, #CF_BLOB]
    bl tr_view
    add x0, sp, #NW_SIZE
    add x1, sp, #NW_SIZE+NI_SIZE
    bl _nbtr_iter
2:  add x0, sp, #NW_SIZE
    add x1, sp, #NW_SIZE+NI_SIZE
    bl _nbtr_next
    cbz w0, 3f
    add x0, sp, #NW_SIZE+NI_SIZE
    CSTR x1, "spawn_potentials"
    bl tr_keyis
    cbnz w0, 2b
    mov x0, sp
    add x1, sp, #NW_SIZE+NI_SIZE
    bl _save_entry
    b 2b
3:  mov x0, sp
    CSTR x1, "spawn_potentials"
    mov w2, #TAG_COMPOUND
    mov w3, #1
    bl _nbtw_list
    bl tr_empty
    mov w1, w24
    mov x27, x0
    ldr x2, [sp, #NW_SIZE+NI_SIZE+2*NV_SIZE]
    bl tr_egged
    mov x22, x0
    mov x0, x27
    bl _rt_free
    mov x0, sp
    mov x1, x22
    mov w2, #1
    bl sp_wrpot
    mov x0, x22
    bl _rt_free
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl tr_nwblob
    ldr x9, [x25, #CF_BLOB]
    str x0, [x25, #CF_BLOB]
    mov x0, x9
    bl _rt_free
    mov w9, #1
    str w9, [x25, #CF_HASMOB]
    add x25, x25, #CF_SIZE
    subs w26, w26, #1
    b.ne 1b
    mov x0, x20
    ADR x1, tl_cfkeys
    ADR x2, 5f
    mov x3, x21
    bl _bg_rawput
    GET x23
    mov w26, w0
    BNISA w26, TrialSpawner, 4f
    GP w26, ominous
    mov w1, w0
    mov w0, #TS_INACTIVE
    bl tl_setstate
4:  LEAVE
5:  ENTER                           ; (NW*, record)
    mov x19, x0
    mov x21, x1
    ADR x1, tl_cfkeys
    ldr x2, [x21, #TL_CF0+CF_BLOB]
    bl tr_wrblob
    mov x0, x19
    ADR x1, tl_cfkeys+14
    ldr x2, [x21, #TL_CF1+CF_BLOB]
    bl tr_wrblob
    LEAVE

; ================================================================ in a server's world
; The server spawns, counts and hands out. Here they only turn, burn and hum, by the data it sends (game/mobs/spawner.rs
; tick_remote_spawners, game/blocks/trial_visuals.rs). They are kept in a list, so that a tick does not look for them in every chunk.
; A record that is read from new data goes on turning where the old one was

; _trial_client_be(BE*): the server told of this block entity; for remote.s, after _be_load and _lvl_be_add. Any type. Leaf
FN _trial_client_be
    ldr w9, [x0, #BE_TYPE]
    ADR x10, tr_types
    ldp w11, w12, [x10]
    ldp w13, w14, [x10, #8]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    ccmp w9, w13, #4, ne
    ccmp w9, w14, #4, ne
    b.ne 1f
    ldr x9, [x0, #TR_PREV]
    cbnz x9, 1f                     ; it is in the list
    ADR x9, tr_first
    ldr x10, [x9]
    stp x9, x10, [x0, #TR_PREV]     ; and TR_NEXT
    str x0, [x9]
    cbz x10, 1f
    add x11, x0, #TR_NEXT
    str x11, [x10, #TR_PREV]
1:  ret

; _trial_client_tick(LVL*): one tick of all of them, wherever the player is; for remote.s, once a tick that is not frozen
FN _trial_client_tick
    ADR x9, tr_first
    ldr x9, [x9]
    cbnz x9, 1f
    ret
1:  ENTER
    mov x19, x0
    mov x20, x9
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    ldr x22, [x19, #LVL_TIME]
    mov x9, #20
    sdiv x10, x22, x9
    msub x27, x10, x9, x22          ; 0 once a second
2:  ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    PK x23, w9, w10, w11
    ldr w9, [x20, #BE_TYPE]
    ADR x10, tr_types
    ldp w11, w12, [x10]
    cmp w9, w11
    b.eq 3f
    cmp w9, w12
    b.eq 5f
    ldr w12, [x10, #12]
    cmp w9, w12
    b.ne 21f
    mov x0, x20
    bl _sulfur_client
    b 8f
21: bl vt_open                      ; a vault
    mov x21, x0
    bl vt_client
    b 8f
3:  bl sp_open                      ; a monster spawner
    mov x21, x0
    bl sp_cnear
    cbz w0, 4f
    bl sp_client
    b 8f
4:  ldr d0, [x21, #SM_SPIN]
    str d0, [x21, #SM_OSPIN]
    b 8f
5:  bl tl_open                      ; a trial spawner
    mov x21, x0
    str wzr, [x21, #TL_SHOWS]
    GET x23
    mov w26, w0
    BNISA w26, TrialSpawner, 8f
    GP w26, trial_spawner_state
    mov w24, w0
    GP w26, ominous
    mov w25, w0
    bl tl_client
8:  ldr x20, [x20, #TR_NEXT]
    cbnz x20, 2b
    LEAVE

; sp_cnear() -> w0 1 when a player the server shows is near enough: this one or another, who lives and is no spectator
; (client_level_players, has_nearby_alive_player)
.set CN_MAX, 128
.set CN_OUT, 48
sp_cnear:
    ENTER CN_OUT+8*CN_MAX
    mov x0, x20
    ldr w1, [x21, #SM_PRANGE]
    bl tr_near
    cbnz w0, 9f
    ldr w22, [x21, #SM_PRANGE]
    ldp w9, w10, [x20, #BE_POS]
    ldr w11, [x20, #BE_POS+8]
    fmov d6, #0.5
    scvtf d8, w9
    scvtf d9, w10
    scvtf d10, w11
    fadd d8, d8, d6
    fadd d9, d9, d6
    fadd d10, d10, d6
    MOV32 w9, 0x7fffffff            ; a negative range: anywhere
    cmp w22, #0
    csel w9, w22, w9, ge
    scvtf d11, w9
    fsub d0, d8, d11
    fsub d1, d9, d11
    fsub d2, d10, d11
    fadd d3, d8, d11
    fadd d4, d9, d11
    fadd d5, d10, d11
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    fmul d11, d11, d11
    mov x0, x19
    mov x1, sp
    add x2, sp, #CN_OUT
    mov w3, #CN_MAX
    bl _ent_in_box
    mov w23, w0
    add x24, sp, #CN_OUT
    ADR x9, tr_ids
    ldr w25, [x9, #I_PLAYER]
1:  cbz w23, 8f
    sub w23, w23, #1
    ldr x26, [x24], #8
    ldp w9, w10, [x26, #EN_TYPE]
    cmp w9, w25
    b.ne 1b
    mov w11, #(EF2_ALIVE | EF2_REMOVED)
    and w10, w10, w11
    cmp w10, #EF2_ALIVE
    b.ne 1b
    ldp d0, d1, [x26, #EN_POS]
    ldr d2, [x26, #EN_POS+16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    fcmp d0, d11
    b.pl 1b
    add x0, x26, #EN_UUID
    bl _play_info
    cbz x0, 7f
    ldr w9, [x0, #PI_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 1b
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; _trial_client_event(LVL*, w1 x, w2 y, w3 z, w4 kind, w5 data): what the server says of one of them, for remote.s, for any block.
; Kind 0: block event w5; 1 of a spawner: its delay starts over (BaseSpawner.onEventTriggered); potent sulfur erupts. Kind 1: level event 3015, a vault
; wakes: sparks to those it sees; the smoke and the sound are particle.s's
FN _trial_client_event
    ENTER
    mov x19, x0
    mov w22, w4
    mov w24, w5
    ADR x28, _bx
    str x19, [x28, #BX_LVL]
    PK x23, w1, w2, w3
    bl _lvl_be
    cbz x0, 9f
    mov x20, x0
    ldr w9, [x20, #BE_TYPE]
    ADR x10, tr_types
    ldr w11, [x10]
    ldr w12, [x10, #8]
    cbnz w22, 1f
    ldr w12, [x10, #12]
    cmp w9, w12
    b.ne 2f
    mov x0, x20
    bl _sulfur_erupts               ; the plume counts from now
    b 9f
2:  cmp w9, w11
    ccmp w24, #1, #0, eq
    b.ne 9f
    bl sp_open
    ldr w9, [x0, #SM_MIN]
    str w9, [x0, #SM_CDELAY]
    b 9f
1:  cmp w9, w12
    b.ne 9f
    bl vt_open
    mov x21, x0
    bl vt_connect
9:  LEAVE

; ================================================================ the item that hangs over the fight (minecraft:ominous_item_spawner)
; game/mobs/ominous_item_spawner/mod.rs (O). EN_STACK its item
.set OI_AFTER, EN_EXTRA             ; i64 ticks until it falls
.set OI_AGE, EN_EXTRA+8             ; i64 ticks so far, from 0 again after loading

; tr_hang(x0 const SK*, w1 ticks, d0-d2; x19 LVL*): one of the stack hangs there
tr_hang:
    ENTER
    mov x20, x0
    mov w21, w1
    ADR x9, tr_ids
    ldr w1, [x9, #I_HANG]
    tbnz w1, #31, 9f
    mov x0, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_spawn
    cbz x0, 9f
    mov x22, x0
    sxtw x9, w21
    add x10, x22, #OI_AFTER
    stp x9, xzr, [x10]
    add x0, x22, #EN_STACK
    mov x1, x20
    bl _item_copy
    mov w9, #1
    str w9, [x22, #EN_STACK+SK_COUNT]
9:  LEAVE

; Which items fly down and how (O projectile): the entity, bits 0 an arrow, 1 its potion works, 2 a rocket; power, uncertainty and
; the level event that goes with it
.macro FLY item, entity, bits, power, spread, event
    .asciz "minecraft:\item"
    .asciz "minecraft:\entity"
    .byte \bits, \power, \spread
    .byte \event
.endm
.section __TEXT,__const
tr_fly:
    FLY arrow, arrow, 1, 0, 0, 0
    FLY tipped_arrow, arrow, 3, 0, 0, 0
    FLY spectral_arrow, spectral_arrow, 1, 0, 0, 0
    FLY trident, trident, 0, 0, 0, 0
    FLY snowball, snowball, 0, 0, 0, 0
    FLY ice_ball, ice_ball, 0, 0, 0, 0
    FLY egg, egg, 0, 0, 0, 0
    FLY blue_egg, egg, 0, 0, 0, 0
    FLY brown_egg, egg, 0, 0, 0, 0
    FLY experience_bottle, experience_bottle, 0, 1, 1, 0
    FLY splash_potion, splash_potion, 0, 1, 1, 0
    FLY lingering_potion, lingering_potion, 0, 1, 1, 0
    FLY fire_charge, small_fireball, 0, 2, 2, 1
    FLY wind_charge, wind_charge, 0, 2, 2, 2
    FLY firework_rocket, firework_rocket, 4, 3, 3, 3
    .byte 0
.p2align 2
tr_power: .float 1.1, 1.375, 1.0, 0.5
tr_spread: .float 6.0, 3.0, 6.6666665, 1.0
tr_flyev: .long 0, 1018, 1051, 1004
.text
.p2align 2

; its tick(EN*) (O tick_ominous_item_spawners)
oi_tick:
    ENTER
    mov x20, x0
    ldr x19, [x20, #EN_LEVEL]
    ldp d8, d9, [x20, #EN_POS]
    ldr d10, [x20, #EN_POS+16]
    add x11, x20, #OI_AFTER
    ldp x9, x10, [x11]
    add x10, x10, #1
    str x10, [x20, #OI_AGE]
    cmp x10, x9
    b.ge 3f
    sub x9, x9, #36
    cmp x10, x9
    b.ne 1f
    ADR x9, tr_ids
    ldr w1, [x9, #I_SND+4*SN_ABOUT]
    tbnz w1, #31, 1f
    frintm d0, d8
    frintm d1, d9
    frintm d2, d10
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fmov s3, #1.0
    fmov s4, #1.0
    mov x0, x19
    bl _lvl_sound
1:  ldr x9, [x19, #LVL_TIME]
    mov x10, #5
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cbnz x9, 9f
    ADR x0, tr_rng                  ; one to three sparks fly in from around it
    mov w1, #3
    bl _lr_bound
    add w21, w0, #1
2:  bl 8f
    fmov d11, d0
    bl 8f
    fmov d12, d0
    bl 8f
    fmov d5, d0
    ADR x9, tr_ids
    ldr w0, [x9, #I_OMSPAWN]
    tbnz w0, #31, 9f
    mov x1, #0
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov d3, d11
    fmov d4, d12
    bl _pt_add
    subs w21, w21, #1
    b.ne 2b
    b 9f
8:  str x30, [sp, #-16]!            ; 0.4 * (gaussian - gaussian)
    ADR x0, tr_rng
    bl _lr_gauss
    fmov d13, d0
    ADR x0, tr_rng
    bl _lr_gauss
    fsub d0, d13, d0
    MOV64 x9, 0x3fd999999999999a
    fmov d1, x9
    fmul d0, d0, d1
    ldr x30, [sp], #16
    ret
3:  ldp w9, w10, [x20, #EN_STACK]
    cbz w9, 4f
    cmp w10, #0
    b.le 4f
    bl oi_fall
4:  mov x0, x20
    bl _ent_remove
9:  LEAVE
; oi_fall(x19 LVL*, x20 EN*, d8-d10): its item comes down (spawnItem)
oi_fall:
    ENTER 16
    fcvtms w9, d8
    fcvtms w10, d9
    fcvtms w11, d10
    stp w9, w10, [sp]
    str w11, [sp, #8]
    ldr w0, [x20, #EN_STACK]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x21, x0
    ADR x22, tr_fly
1:  ldrb w9, [x22]
    cbz w9, 6f
    mov x0, x22
    mov x1, x21
    bl _strcmp
    mov w23, w0
    mov x0, x22
    bl _strlen
    add x22, x22, x0
    add x24, x22, #1                ; the entity's name
    mov x0, x24
    bl _strlen
    add x22, x24, x0
    add x22, x22, #1
    cbz w23, 2f
    add x22, x22, #4
    b 1b
2:  ldrb w25, [x22]                 ; bits
    ldrb w9, [x22, #3]
    ADR x10, tr_flyev
    ldr w1, [x10, w9, uxtw #2]
    cbz w1, 3f
    mov x0, x19
    ldp w2, w3, [sp]
    ldr w4, [sp, #8]
    mov w5, #0
    bl _lvl_event
3:  mov x0, x24
    bl _ent_find
    tbnz w0, #31, 6f
    mov w1, w0
    mov x0, x19
    mov w2, #0                      ; nobody's: this entity is gone when it lands
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _proj_new
    cbz x0, 7f
    mov x26, x0
    tbz w25, #2, 4f
    add x0, x20, #EN_STACK
    bl _bg_fireworks
    mov w2, w1
    mov w1, w0
    mov w3, #0
    mov x0, x26
    bl _proj_rocket
    ldr w9, [x26, #EN_EXTRA]        ; PJ_FLAGS: PJF_ANGLED, it flies where it was shot
    orr w9, w9, #512
    str w9, [x26, #EN_EXTRA]
4:  mov x0, x26
    add x1, x20, #EN_STACK
    ubfx w2, w25, #1, #1
    bl _proj_set_item
    tbz w25, #0, 5f
    mov x0, x26
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, #0
    mov w5, #0
    mov w6, #1                      ; anybody may pick it up
    bl _proj_set_arrow
5:  ldrb w9, [x22, #1]
    ADR x10, tr_power
    ldr s3, [x10, w9, uxtw #2]
    ldrb w9, [x22, #2]
    ADR x10, tr_spread
    ldr s4, [x10, w9, uxtw #2]
    movi d0, #0
    fmov d1, #-1.0
    movi d2, #0
    mov x0, x26
    bl _proj_shoot
    b 7f
6:  mov x0, x19
    add x1, x20, #EN_STACK
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_drop
    cbz x0, 7f
    str wzr, [x0, #EN_PICKUP]
7:  mov x0, x19
    mov w1, #3021
    ldp w2, w3, [sp]
    ldr w4, [sp, #8]
    mov w5, #1
    bl _lvl_event
    mov x0, #0
    mov x1, sp
    bl tr_placed
    LEAVE
; nothing hurts it
oi_hurt:
    mov w0, #0
    ret

; saved as item and spawn_item_after_ticks (entity_nbt.rs ominous_item_spawner_from_nbt)
; oi_read(EN*, const NV*) -> w0 1, 0 keeps it as it was saved
oi_read:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "spawn_item_after_ticks"
    mov x2, #0
    bl tr_getn
    add x9, x19, #OI_AFTER
    stp x0, xzr, [x9]
    mov x0, sp
    mov x1, x20
    CSTR x2, "item"
    bl tr_get
    cbz w0, 1f
    add x0, x19, #EN_STACK
    mov x1, sp
    bl _item_nbt_read
    LEAVE
1:  mov w0, #1
    LEAVE
; oi_write(EN*, NW*)
oi_write:
    ENTER
    mov x19, x1
    mov x20, x0
    ldr w9, [x20, #EN_STACK+SK_COUNT]
    cmp w9, #0
    b.le 1f
    mov x0, x19
    CSTR x1, "item"
    add x2, x20, #EN_STACK
    bl _item_nbt_write
1:  mov x0, x19
    CSTR x1, "spawn_item_after_ticks"
    ldr x2, [x20, #OI_AFTER]
    bl _nbtw_long
    LEAVE

; _trial_ent_init(): how that entity is saved. After _entsave_init (_al_init calls it)
FN _trial_ent_init
    CSTR x0, "minecraft:ominous_item_spawner"
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ent_find
    tbnz w0, #31, 1f
    ADR x1, oi_read
    ADR x2, oi_write
    mov w3, #4                      ; ESF_CHECKED: what cannot be read stays as it is
    bl _entsave_register
1:  ldp x29, x30, [sp], #16
    ret
