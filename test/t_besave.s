; Block entities, scheduled ticks and player data through save.s, with the real level.s, blockent.s and stream.s:
;   TN=besave tools/t.sh stream world blocks pack jobs light mesher save nbt gfx jmath level blockent recipe item json rng
; Needs build/pack, prints SKIP without it. Saves go to build/t_besave/world, which is emptied first.
; What must hold follows from the format in reference/horizon/crates/horizon-client/src/save.rs: every entry
; comes back with the same bytes, in the same order.
.include "test.inc"
.include "parity.inc"

.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_SIZE, 48
.set BEF_COOK, 72
.set Y, 70
.set COLS, 1                        ; chunk 0,0 holds everything

.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,nv2,48,4
.zerofill __DATA,__bss,nv3,48,4
.zerofill __DATA,__bss,ni,32,4
.zerofill __DATA,__bss,stack,SK_SIZE,4
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,ld2,LD_SIZE,4
.zerofill __DATA,__bss,disk,8,3     ; the chunk as it is on disk
.zerofill __DATA,__bss,hashes,8*8,3
.zerofill __DATA,__bss,got_player,8,3
.zerofill __DATA,__bss,mats,128,4
.zerofill __DATA,__bss,atlas,81*1024,4
.section __DATA,__data
.p2align 3
pos:    .double 8.5, 8.5
.text

; Not reached here: a BE that drops items or sucks them up
FN _ent_drop
FN _ent_in_box
FN _ent_remove
    mov x0, #0
    ret

; Flat stone up to y 63
FN _gen_chunk
    ENTER
    mov x19, x0
    CSTR x0, "minecraft:stone"
    bl _st_find
    dup v0.8h, w0
    add x9, x19, #CH_BLOCKS
    MOV32 w10, 128*256*2/32
1:  stp q0, q0, [x9], #32
    subs w10, w10, #1
    b.ne 1b
    mov x0, x19
    bl _chunk_rescan
    mov w0, #1
    LEAVE

; The order around the player is the real generator's business
FN _gen_center
    ret

; ---------------------------------------------------------------- helpers

.macro SETB x, y, z, name
    CSTR x0, "\name"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w5, #3
    CKCALL _lvl_set
.endm
.macro BEAT x, y, z
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl _lvl_be
.endm
.macro OK name, idx=#0
    CHECK "\name", \idx
.endm
; x0 = 1 if w0 is \v
.macro IS v
    cmp w0, #\v
    cset x0, eq
.endm

; put(BE*, w1 slot, item name, w3 count)
put:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w3
    mov x0, x2
    bl _item_find
    mov w1, w0
    ADR x0, stack
    mov w2, w21
    bl _item_set
    mov x0, x19
    mov w1, w20
    ADR x2, stack
    bl _be_set_item
    LEAVE
.macro PUTI slot, name, n
    mov x0, x20
    mov w1, #\slot
    CSTR x2, "minecraft:\name"
    mov w3, #\n
    bl put
.endm

; be_hash(BE*) -> hash of what _be_write makes of it
be_hash:
    ENTER
    cbz x0, 9f
    mov x19, x0
    ADR x20, nw
    mov x0, x20
    bl _nbtw_init
    mov x0, x19
    mov x1, x20
    mov x2, #0
    bl _be_write
    ldp x0, x1, [x20]
    bl _rt_hash64
    mov x19, x0
    mov x0, x20
    bl _nbtw_free
    mov x0, x19
9:  LEAVE

chunk0:
    mov w0, #0
    mov w1, #0
    b _world_get_chunk

step:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, pos
    ldp d0, d1, [x9]
    CKCALL _stream_update
    mov w0, #200
    bl _usleep
    ldp x29, x30, [sp], #16
    ret
; settle() -> x0 1 once the world around the player is ready
settle:
    ENTER
    mov w19, #20000
1:  bl step
    bl _stream_ready
    cbnz w0, 2f
    subs w19, w19, #1
    b.ne 1b
2:  LEAVE
; go(w0 x)
go: scvtf d0, w0
    ADR x9, pos
    str d0, [x9]
    ret
; background() -> x0 1 when a save in the background has ended well
background:
    ENTER
    mov w19, #20000
1:  bl step
    CKCALL _stream_save_status
    cmp w0, #1
    b.ne 2f
    subs w19, w19, #1
    b.ne 1b
2:  cmp w0, #0
    cset x0, eq
    LEAVE

; on_disk() -> x0 1 if chunk 0,0 could be read. nv = its root compound of block entities and ticks
on_disk:
    ENTER
    ADR x20, disk
    ldr x0, [x20]
    bl _chunk_free
    mov w0, #0
    mov w1, #0
    bl _chunk_new
    str x0, [x20]
    mov x19, x0
    CKCALL _save_load_chunk
    cmp w0, #1
    mov w0, #0
    b.ne 9f
    ldr x9, [x19, #CH_SIDE]
    cbz x9, 9f
    ldr x2, [x9], #8
    mov x1, x9
    ADR x0, nv
    bl _nbtr_root
9:  LEAVE
; disk_n(list name) -> its elements on disk, after on_disk
disk_n:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x0
    ADR x0, nv2
    str wzr, [x0, #20]              ; NV_COUNT
    ADR x1, nv
    bl _nbtr_get
    ADR x0, nv2
    ldr w0, [x0, #20]
    ldp x29, x30, [sp], #16
    ret
; disk_int(key) -> the first integer with that name in a block entity on disk, -1 without one
disk_int:
    ENTER
    mov x20, x0
    bl on_disk
    CSTR x0, "block_entities"
    bl disk_n
    ADR x0, ni
    ADR x1, nv2
    bl _nbtr_iter
1:  ADR x0, ni
    ADR x1, nv3
    bl _nbtr_next
    cbz w0, 8f
    ADR x0, nv2
    ADR x1, nv3
    mov x2, x20
    bl _nbtr_get
    cbz w0, 1b
    ADR x0, nv2
    bl _nbtr_int
    b 9f
8:  mov x0, #-1
9:  LEAVE

; ---------------------------------------------------------------- tests

; A chest and a furnace, then unloaded and loaded again
test_stream:
    ENTER
    SETB 3, Y, 3, "minecraft:chest[facing=west]"
    SETB 4, Y, 3, "minecraft:furnace[facing=south,lit=true]"
    SETB 5, Y, 3, "minecraft:hopper"
    SETB 6, Y, 3, "minecraft:oak_sign"
    BEAT 3, Y, 3
    mov x20, x0
    cmp x0, #0
    cset x0, ne
    OK "the chest has a block entity"
    PUTI 0, diamond, 5
    PUTI 26, oak_planks, 64
    BEAT 4, Y, 3
    mov x20, x0
    PUTI 0, raw_iron, 17
    PUTI 1, coal, 3
    PUTI 2, iron_ingot, 9
    mov w9, #1234
    mov w10, #1600
    stp w9, w10, [x20, #BE_DATA]    ; lit
    mov w9, #77
    mov w10, #200
    stp w9, w10, [x20, #BEF_COOK]
    mov x0, x20
    CKCALL _lvl_be_changed
    ; Ticks: two at one place with different blocks, priorities, one fluid
.macro TICK name, x, delay, pri
    CSTR x0, "minecraft:\name"
    bl _blk_find
    mov w4, w0
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #Y
    mov w3, #3
    mov w5, #\delay
    mov w6, #\pri
    CKCALL _lvl_schedule_pri
.endm
    TICK chest, 3, 500, 0
    TICK hopper, 5, 400, -2
    TICK furnace, 4, 300, 3
    ADR x0, _lvl_main
    mov w1, #9
    mov w2, #60
    mov w3, #9
    mov w4, #2
    mov w5, #250
    CKCALL _lvl_schedule_fluid
    bl hash_all
    bl order_ok
    mov w21, #0
1:  mov w0, #4000                   ; far away: chunk 0,0 is saved and freed
    bl go
    bl settle
    OK "ready far away", x21
    CKCALL _stream_flush
    bl step
    bl chunk0
    cmp x0, #0
    cset x0, eq
    OK "the chunk is unloaded", x21
    bl on_disk
    OK "its entries are on disk", x21
    CSTR x0, "block_entities"
    bl disk_n
    IS 4
    OK "four block entities on disk", x21
    CSTR x0, "block_ticks"
    bl disk_n
    IS 3
    OK "three block ticks on disk", x21
    CSTR x0, "fluid_ticks"
    bl disk_n
    IS 1
    OK "one fluid tick on disk", x21
    ; Time goes on meanwhile: delays count from the load
    ADR x9, _lvl_main
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1000
    str x10, [x9, #LVL_TIME]
    mov w0, #8
    bl go
    bl settle
    OK "ready again", x21
    bl same_all
    bl order_ok
    bl chunk0
    ldr w0, [x0, #CH_MODIFIED]
    IS 0
    OK "loading is no change", x21
    bl ticks_ok
    add w21, w21, #1
    bl chunk0                       ; the second time it is written from what was loaded
    mov w9, #2
    str w9, [x0, #CH_MODIFIED]
    cmp w21, #2
    b.ne 1b
    LEAVE

; The chunk lists its block entities in the order they were placed: x = 3, 4, 5, 6
order_ok:
    ENTER
    bl chunk0
    ldr x20, [x0, #CH_BE]
    mov w19, #3
1:  cbz x20, 2f
    ldr w0, [x20, #BE_POS]
    cmp w0, w19
    cset x0, eq
    OK "block entities in the order they were placed", x19
    ldr x20, [x20, #BE_NEXT]
    add w19, w19, #1
    b 1b
2:  cmp w19, #7
    cset x0, eq
    OK "four block entities in the list", x19
    LEAVE

hash_all:
    ENTER
    ADR x20, hashes
    mov w19, #3
1:  ADR x0, _lvl_main
    mov w1, w19
    mov w2, #Y
    mov w3, #3
    bl _lvl_be
    bl be_hash
    str x0, [x20], #8
    add w19, w19, #1
    cmp w19, #7
    b.ne 1b
    LEAVE
same_all:
    ENTER
    ADR x20, hashes
    mov w19, #3
1:  ADR x0, _lvl_main
    mov w1, w19
    mov w2, #Y
    mov w3, #3
    bl _lvl_be
    mov x21, x0
    cbz x0, 2f
    ldr w22, [x0, #BE_STATE]
    ADR x0, _lvl_main
    mov w1, w19
    mov w2, #Y
    mov w3, #3
    bl _lvl_get
    cmp w0, w22
    cset x0, eq
    OK "a block entity has its state", x19
    mov x0, x21
2:  bl be_hash
    ldr x9, [x20], #8
    cmp x0, x9
    cset x0, eq
    OK "a block entity came back the same", x19
    add w19, w19, #1
    cmp w19, #7
    b.ne 1b
    LEAVE

; The three block ticks in the order they were scheduled
ticks_ok:
    ENTER 16
    bl chunk0
    mov w1, #0
    mov x2, sp
    CKCALL _lvl_ticks
    mov x19, x0
    ldr w0, [sp]
    IS 3
    OK "three block ticks"
    cbz x19, 9f
.macro TK_IS i, x, delay, pri
    ldr w9, [x19, #\i*TICK_SIZE+TICK_X]
    ldp w10, w11, [x19, #\i*TICK_SIZE+TICK_DELAY]
    cmp w9, #\x
    mov w12, #\delay
    ccmp w10, w12, #0, eq
    mov w12, #\pri
    ccmp w11, w12, #0, eq
    cset x0, eq
    OK "tick", #\i
.endm
    TK_IS 0, 3, 500, 0
    TK_IS 1, 5, 400, -2
    TK_IS 2, 4, 300, 3
    mov x0, x19
    bl _free
9:  ADR x0, _lvl_main
    mov w1, #9
    mov w2, #60
    mov w3, #9
    mov w4, #2
    CKCALL _lvl_has_fluid_tick
    OK "the fluid tick"
    LEAVE

.p2align 2
busy:
    mov w0, #30000
    b _usleep

; The furnace changes while the save that has just been started waits for a worker
test_async:
    ENTER 48
    bl _stream_flush
    BEAT 4, Y, 3
    mov x20, x0
    mov w21, #0
1:  add w22, w21, #100              ; what this save has to write
    str w22, [x20, #BEF_COOK]
    mov x0, x20
    CKCALL _lvl_be_changed
    bl chunk0
    mov x23, x0
    ldr w0, [x23, #CH_MODIFIED]
    cmp w0, #0
    cset x0, ne
    OK "a changed block entity marks its chunk", x21
    mov w24, #16                    ; all workers busy for 30 ms, so the save has not begun when it changes
2:  ADR x9, busy
    stp x9, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, x9
    mov x1, #0
    mov x2, #0
    mov x3, #0
    mov w4, #0
    bl _jobs_submit
    subs w24, w24, #1
    b.ne 2b
    CKCALL _stream_save_async
    ADR x9, pos
    ldp d0, d1, [x9]
    bl _stream_update
    ldr w0, [x23, #CH_MODIFIED]
    IS 0
    OK "the save has started", x21
    ldr x9, [x23, #CH_SNAP]
    cmp x9, #0
    cset x0, ne
    OK "and has not ended", x21
    mov w9, #9000
    str w9, [x20, #BEF_COOK]
    mov x0, x20
    CKCALL _lvl_be_changed
    bl background
    OK "saved in the background", x21
    CSTR x0, "cooking_time_spent"
    bl disk_int
    cmp w0, w22
    cset x0, eq
    OK "the file has the moment of the save", x21
    ldr w0, [x23, #CH_MODIFIED]
    cmp w0, #0
    cset x0, ne
    OK "the change during the save is not forgotten", x21
    ldr x9, [x23, #CH_SNAP]
    cmp x9, #0
    cset x0, eq
    OK "the bytes are freed", x21
    CKCALL _stream_save_async
    bl background
    OK "saved again", x21
    CSTR x0, "cooking_time_spent"
    bl disk_int
    mov w9, #9000
    cmp w0, w9
    cset x0, eq
    OK "and the next save has it", x21
    add w21, w21, #1
    cmp w21, #5
    b.ne 1b
    LEAVE

; Entries nobody can read: kept with their bytes until their block goes
test_kept:
    ENTER
    SETB 8, Y, 3, "minecraft:barrel[facing=up]"
    SETB 9, Y, 3, "minecraft:barrel[facing=up]"
    bl chunk0
    mov x19, x0
    ADR x20, nw
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "block_entities"
    mov w2, #10
    mov w3, #3
    bl _nbtw_list
    mov w21, #8                     ; the third stands in the air: dropped, as in vanilla
1:  mov x0, x20
    mov x1, #0
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "id"
    CSTR x2, "somemod:thing"
    bl _nbtw_string
.macro WI key, v
    mov x0, x20
    CSTR x1, "\key"
    mov w2, \v
    bl _nbtw_int
.endm
    WI "x", w21
    WI "y", #Y
    WI "z", #3
    WI "secret", #4711
    mov x0, x20
    bl _nbtw_end
    add w21, w21, #1
    cmp w21, #11
    b.ne 1b
    mov x0, x20
    bl _nbtw_end
    ldr x22, [x20, #8]              ; NW_LEN
    add x0, x22, #8
    bl _rt_alloc
    str x0, [x19, #CH_SIDE]
    str x22, [x0], #8
    ldr x1, [x20]
    mov x2, x22
    bl _memcpy
    mov x0, x20
    bl _nbtw_free
    ; The barrels' own block entities make room
    mov x0, x19
    CKCALL _save_adopt
.irp x, 8, 9
    ADR x0, _lvl_main
    mov w1, #\x
    mov w2, #Y
    mov w3, #3
    CKCALL _lvl_be_remove
.endr
    bl kept_n
    IS 2
    OK "two entries are kept"
    ; Turned: it stays. Replaced: it goes.
    SETB 8, Y, 3, "minecraft:barrel[facing=north]"
    bl kept_n
    IS 2
    OK "still kept when properties change"
    BEAT 8, Y, 3
    cmp x0, #0
    cset x0, eq
    OK "and no empty one beside it"
    CKCALL _stream_flush
    IS 0
    OK "saved with kept entries"
    CSTR x0, "secret"
    bl disk_int
    mov w9, #4711
    cmp w0, w9
    cset x0, eq
    OK "a kept entry is on disk"
    CSTR x0, "block_entities"
    bl on_disk
    CSTR x0, "block_entities"
    bl disk_n
    IS 6
    OK "four and two on disk"
    SETB 9, Y, 3, "minecraft:stone"
    bl kept_n
    IS 1
    OK "gone with its block"
    SETB 8, Y, 3, "minecraft:chest"
    bl kept_n
    IS 0
    OK "gone with another block"
    BEAT 8, Y, 3
    cmp x0, #0
    cset x0, ne
    OK "which has its own"
    SETB 8, Y, 3, "minecraft:air"
    LEAVE
kept_n:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl chunk0
    ldr x9, [x0, #CH_KEPT]
    mov w0, #0
1:  cbz x9, 2f
    add w0, w0, #1
    ldr x9, [x9, #KE_NEXT]
    b 1b
2:  ldp x29, x30, [sp], #16
    ret

; Without hooks 1 and 2 everything is kept, and the file stays the same
test_nohooks:
    ENTER
    bl hash_all
    CKCALL _stream_flush
    ADR x19, _save_hooks
    ldp x20, x21, [x19]
    ldr x22, [x19, #16]
    stp xzr, xzr, [x19]
    str xzr, [x19, #16]
    mov w23, #0
1:  mov w0, #4000
    bl go
    bl settle
    CKCALL _stream_flush
    bl step
    bl chunk0
    cmp x0, #0
    cset x0, eq
    OK "unloaded without hooks", x23
    mov w0, #8
    bl go
    bl settle
    bl kept_n
    IS 4
    OK "all are kept without hooks", x23
    bl chunk0
    mov w9, #2
    str w9, [x0, #CH_MODIFIED]
    add w23, w23, #1
    cmp w23, #2
    b.ne 1b
    CKCALL _stream_flush
    stp x20, x21, [x19]
    str x22, [x19, #16]
    mov w0, #4000
    bl go
    bl settle
    CKCALL _stream_flush
    bl step
    mov w0, #8
    bl go
    bl settle
    bl kept_n
    IS 0
    OK "read again with hooks"
    bl same_all
    LEAVE

; A chest that was saved without a block entity has one as soon as its chunk is there: a hopper above fills it at once
test_missing:
    ENTER
    SETB 10, Y, 10, "minecraft:chest"
    ADR x0, _lvl_main
    mov w1, #10
    mov w2, #Y
    mov w3, #10
    bl _lvl_be_remove
    BEAT 10, Y, 10
    cmp x0, #0
    cset x0, eq
    OK "a chest without a block entity"
    mov w0, #4000
    bl go
    bl settle
    CKCALL _stream_flush
    bl step
    bl chunk0
    cmp x0, #0
    cset x0, eq
    OK "its chunk is unloaded"
    mov w0, #8
    bl go
    bl settle
    BEAT 10, Y, 10
    mov x21, x0
    cmp x0, #0
    cset x0, ne
    OK "it has one after loading"
    cbz x21, 9f
    SETB 10, Y+1, 10, "minecraft:hopper"
    BEAT 10, Y+1, 10
    mov x20, x0
    PUTI 0, dirt, 2
    ADR x9, _lvl_main
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    mov x0, x20
    bl _be_tick
    ldr w0, [x21, #BE_ITEMS+SK_COUNT]
    IS 1
    OK "and a hopper fills it"
9:  LEAVE

; ---- the player

w_player:                           ; hook 5
    ENTER
    mov x19, x0
    CSTR x1, "Health"
    fmov s0, #7.0
    bl _nbtw_float
    mov x0, x19
    CSTR x1, "foodLevel"
    mov w2, #13
    bl _nbtw_int
    LEAVE
r_player:                           ; hook 6
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x9, ld2+LD_PLAYER
    cmp x1, x9
    cset x0, eq
    OK "the reader gets the player of the caller's LD"
    ldrh w9, [x20, #PL_HOTBAR+2]
    cmp w9, #9
    cset x0, eq
    OK "with its hotbar"
    ADR x0, nv
    mov x1, x19
    CSTR x2, "foodLevel"
    bl _nbtr_get
    ADR x0, nv
    bl _nbtr_int
    ADR x9, got_player
    str x0, [x9]
    LEAVE
; player_n(key) -> how often the loaded player compound has it
player_n:
    ENTER
    mov x20, x0
    ADR x0, nv
    CKCALL _save_player_nbt
    ADR x0, ni
    ADR x1, nv
    bl _nbtr_iter
    mov w19, #0
1:  ADR x0, ni
    ADR x1, nv2
    bl _nbtr_next
    cbz w0, 2f
    ADR x21, nv2
    mov x0, x20
    bl _strlen
    ldr w9, [x21, #28]              ; NV_KEYLEN
    cmp w0, w9
    b.ne 1b
    mov x2, x0
    mov x0, x20
    ldr x1, [x21, #32]
    bl _memcmp
    cmp w0, #0
    cinc w19, w19, eq
    b 1b
2:  mov w0, w19
    LEAVE
.macro KEYS_ARE key, n
    CSTR x0, "\key"
    bl player_n
    IS \n
    OK "player key \key"
.endm
.macro SAVE_LOAD
    ADR x0, ld
    CKCALL _save_level
    IS 0
    OK "level.dat saved"
    ADR x0, ld2
    CKCALL _save_load_level
    IS 1
    OK "level.dat loaded"
.endm
w_first:                            ; a world from elsewhere
    ENTER
    mov x19, x0
.irp k, Inventory, active_effects, SomeModData
    mov x0, x19
    CSTR x1, "\k"
    mov w2, #5
    bl _nbtw_int
.endr
    LEAVE
test_player:
    ENTER
    ADR x19, ld
    mov w9, #9
    strh w9, [x19, #LD_PLAYER+PL_HOTBAR+2]
    fmov s0, #20.0
    str s0, [x19, #LD_PLAYER+PL_HEALTH]
    ADR x20, _save_hooks
    ADR x9, w_first
    str x9, [x20, #5*8]
    SAVE_LOAD
    KEYS_ARE Health, 1
    KEYS_ARE Inventory, 1
    KEYS_ARE SomeModData, 1
    ; No hook: all of it is written back
    str xzr, [x20, #5*8]
    SAVE_LOAD
    SAVE_LOAD
    KEYS_ARE Health, 1
    KEYS_ARE Inventory, 1
    KEYS_ARE active_effects, 1
    KEYS_ARE SomeModData, 1
    KEYS_ARE Pos, 1
    ; With the hook: its own once, what it has left out is gone, the rest stays
    ADR x9, w_player
    ADR x10, r_player
    stp x9, x10, [x20, #5*8]
    SAVE_LOAD
    SAVE_LOAD
    KEYS_ARE Health, 1
    KEYS_ARE foodLevel, 1
    KEYS_ARE Inventory, 0
    KEYS_ARE active_effects, 0
    KEYS_ARE SomeModData, 1
    ADR x9, got_player
    ldr w0, [x9]
    IS 13
    OK "the reader found its value"
    ADR x9, ld2
    ldr s0, [x9, #LD_PLAYER+PL_HEALTH]
    fmov s1, #7.0
    fcmp s0, s1
    cset x0, eq
    OK "the hook's Health counts"
    stp xzr, xzr, [x20, #5*8]
    LEAVE

FN _main
    ENTER
    mov w0, #100
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "besave: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0
    OK "pack"
    bl _recipe_init
    bl _be_init
    ADR x9, _lvl_hooks
    ADR x10, _be_create
    ADR x11, _be_reset
    stp x10, x11, [x9, #5*8]
    ADR x9, _save_hooks
    ADR x10, _be_write
    ADR x11, _be_read
    stp x10, x11, [x9]
    ADR x10, _lvl_be_add
    ADR x11, _lvl_ticks
    stp x10, x11, [x9, #16]
    ADR x10, _lvl_schedule_any
    str x10, [x9, #32]
    CSTR x0, "rm -rf build/t_besave/world"
    bl _system
    CSTR x0, "build/t_besave/world"
    bl _save_init
    bl _jm_init
    mov x0, #0
    mov w1, #64
    mov w2, #64
    bl _gfx_init
    ADR x0, atlas
    mov w1, #81
    bl _gfx_set_atlas
    mov w0, #2
    CKCALL _stream_init
    bl settle
    OK "ready"
    bl test_stream
    bl test_async
    bl test_kept
    bl test_nohooks
    bl test_missing
    bl test_player
    CKCALL _stream_shutdown
    IS 0
    OK "shutdown"
    bl _jobs_shutdown
    CSTR x0, "besave"
    bl _t_done
9:  LEAVE
