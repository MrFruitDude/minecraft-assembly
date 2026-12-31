; Tests of src/entworld.s on the real entsave.s, entity.s, item.s and pack.s, with a chunk map made here:
;   tools/t.sh entworld entsave entity item pack rng nbt json jmath ../test/stub_level
; The pack is build/pack/26.4.1.pack, made from the player's own install; without it the test skips.
; Every expected value follows from what the test itself puts into the world. Files go to build/t_entworld/unit.
.include "test.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../../test/save_path.inc"
.include "../entity.s"

.set NW_LEN, 8
.set NPOOL, 128
.set FAKE, 1664                     ; a chunk up to CH_BLOCKS: nobody reads blocks here

.data
.p2align 3
Llvl:                               ; LVL
    .long -64, 384, 0, 1
    .long 1, 2
    .quad 0, 0
    .long 0, 0
    .quad 1234, 0
    .quad 0x5DEECE66D^42, 0, 0, 0
    .quad Lmap, 0
    .space LVL_SIZE-112
.globl _spawn_env, _al_spawning
_spawn_env: .space 64
_al_spawning: .long 1
Lcow: .long 0
Lzombie: .long 0
Lncalls: .long 0                    ; of _spawn_chunk_animals
Lhold: .long 0                      ; 1: jobs wait for Lrun_job
Ljobs: .long 0                      ; submitted
Lsteps: .long 0
Lkillat: .long 0
.p2align 3
Ljob: .quad 0, 0
Luuid: .quad 0, 0
Lfiletext: .quad 0                  ; what Lbatch puts into the file, 0 = nothing is put
Lfilelen: .quad 0
Lids: .byte 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16
    .space 16                     ; _save_owner_ids
.globl _bg_sleeping
_bg_sleeping: .quad 0
.globl _passive_player_uuid
_passive_player_uuid: .quad 0, 0
Lwanted: .quad 0, 0
.zerofill __DATA,__bss,Lmap,MAP_DIM*MAP_DIM*8,4
.zerofill __DATA,__bss,Lpool,NPOOL*FAKE,4
.zerofill __DATA,__bss,Lcalls,4096*8,3      ; the chunks, in order
.zerofill __DATA,__bss,Lpl,PL_SIZE,4
.zerofill __DATA,__bss,Linh,8192*8,3        ; inhabited time
.zerofill __DATA,__bss,Lcnt,16,3
.zerofill __DATA,__bss,Lfight,16,3
.zerofill __DATA,__bss,Lfighton,4,2
.zerofill __DATA,__bss,Lmarked,4,2          ; 1: the cow of Lborn has "horizon:finalize"
.zerofill __DATA,__bss,Lfin,32,3            ; u32 calls of the finalizer, its reason, u64 its EN*, u64 its LVL*
.zerofill __DATA,__bss,Ltaken,16,3          ; u32 calls of _save_entry_set, i32 cx, cz, u32 1 = "entities" goes

.macro EXPECT name, r, v
    mov w10, \r                        ; first: \r may be w9
    MOV32 w9, \v
    cmp w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm
.macro CHUNK x, z, state
    mov w0, #\x
    mov w1, #\z
    mov w2, #\state
    bl Lput
.endm
.macro GONE x, z
    mov w0, #\x
    mov w1, #\z
    bl Ldel
.endm
.macro TICKS n
    mov w0, #\n
    bl Lticks
.endm
.macro COUNT x, z
    mov w1, #\x
    mov w2, #\z
    bl Lcount
.endm

FN _phys_collide                    ; nothing moves by itself in these tests
    brk #1

; ---- what the module calls ----
FN _save_owner_ids
    ADR x0, Lids
    ret
FN _lvl_chunk
    and w9, w1, #(MAP_DIM-1)
    bfi w9, w2, #6, #6
    ldr x10, [x0, #LVL_CHUNKS]
    ldr x0, [x10, x9, lsl #3]
    cbz x0, 1f
    ldp w10, w11, [x0, #CH_X]
    cmp w10, w1
    ccmp w11, w2, #0, eq
    csel x0, x0, xzr, eq
1:  ret
Linh_at:                            ; by place, as in spawn.s: chunks 64 apart have their own
    and w9, w1, #(MAP_DIM-1)
    bfi w9, w2, #6, #6
    ubfx w10, w1, #6, #1
    bfi w9, w10, #12, #1
    ADR x10, Linh
    add x10, x10, w9, uxtw #3
    ret
FN _spawn_inhabited
    mov x12, x30
    bl Linh_at
    ldr x0, [x10]
    ret x12
FN _spawn_set_inhabited
    mov x12, x30
    bl Linh_at
    str x3, [x10]
    ret x12
FN _spawn_chunk_animals             ; one cow in the middle
    ADR x9, Lncalls
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, Lcalls
    add x9, x9, w10, uxtw #3
    stp w1, w2, [x9]
    ADR x9, Lcow
    ldr w3, [x9]
    b Lspawn
FN _jobs_submit
    ADR x9, Ljobs
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, Ljob
    stp x0, x1, [x9]
    ADR x9, Lhold
    ldr w9, [x9]
    cbnz w9, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x9, x0
    mov x0, x1
    blr x9
    ldp x29, x30, [sp], #16
1:  mov w0, #1
    ret
Lrun_job:
    ADR x9, Ljob
    ldp x10, x0, [x9]
    br x10

; ---- helpers ----
Lremove:
    b _ent_remove
; Lspawn(x0, w1 cx, w2 cz, w3 type) -> EN* in the middle of the chunk
Lspawn:
    lsl w1, w1, #4
    lsl w2, w2, #4
    add w1, w1, #8
    add w2, w2, #8
    scvtf d0, w1
    scvtf d2, w2
    fmov d1, #5.0
    ADR x0, Llvl
    mov w1, w3
    b _ent_spawn
; Lput(w0 cx, w1 cz, w2 state): the chunk is in the map
Lput:
    and w9, w0, #(MAP_DIM-1)
    bfi w9, w1, #6, #6
    ADR x10, Lmap
    add x10, x10, w9, uxtw #3
    ldr x11, [x10]
    cbnz x11, 2f                    ; the same memory for the next chunk of a slot
    ADR x11, Lpool
1:  ldr w12, [x11, #CH_STATE]
    cbz w12, 2f
    add x11, x11, #FAKE
    b 1b
2:  stp w0, w1, [x11, #CH_X]
    str w2, [x11, #CH_STATE]
    str x11, [x10]
    ret
Ldel:
    and w9, w0, #(MAP_DIM-1)
    bfi w9, w1, #6, #6
    ADR x10, Lmap
    ldr x11, [x10, x9, lsl #3]
    str xzr, [x10, x9, lsl #3]
    cbz x11, 1f
    str wzr, [x11, #CH_STATE]
1:  ret
Lnomap:
    ADR x0, Lmap
    mov x1, #MAP_DIM*MAP_DIM*8
    b _bzero
Lnopool:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lnomap
    ADR x0, Lpool
    MOV32 x1, NPOOL*FAKE
    bl _bzero
    ldp x29, x30, [sp], #16
    ret
; Lticks(w0 n)
Lticks:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov w19, w0
1:  ADR x0, Llvl
    ADR x1, Lpl
    CKCALL _ew_tick
    subs w19, w19, #1
    b.ne 1b
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lcount(w1 cx, w2 cz) -> w0 entities there; w1 = in the whole level
Lcount:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Lcnt
    stp w1, w2, [x9]
    str xzr, [x9, #8]
    ADR x0, Llvl
    adr x1, 1f
    mov x2, #0
    bl _ent_each
    ADR x9, Lcnt
    ldp w0, w1, [x9, #8]
    ldp x29, x30, [sp], #16
    ret
1:  ADR x9, Lcnt
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    add w13, w13, #1
    ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_POS+16]
    fcvtms w14, d0
    fcvtms w15, d1
    asr w14, w14, #4
    asr w15, w15, #4
    cmp w14, w10
    ccmp w15, w11, #0, eq
    cinc w12, w12, eq
    stp w12, w13, [x9, #8]
    ret
; Lwith(ADR x0 uuid) -> w0 how many entities have it
Lwith:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp x9, x10, [x0]
    ADR x11, Lwanted
    stp x9, x10, [x11]
    ADR x9, Lcnt
    str xzr, [x9]
    ADR x0, Llvl
    adr x1, 1f
    mov x2, #0
    bl _ent_each
    ADR x9, Lcnt
    ldr w0, [x9]
    ldp x29, x30, [sp], #16
    ret
1:  ADR x9, Lwanted
    ldp x10, x11, [x9]
    ldp x12, x13, [x0, #EN_UUID]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    ADR x9, Lcnt
    ldr w10, [x9]
    cinc w10, w10, eq
    str w10, [x9]
    ret
; Lopen(): a world is entered. The chunks are those of the map.
Lopen:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, Linh                    ; _spawn_reset
    MOV32 x1, 8192*8
    bl _bzero
    ADR x9, Lncalls
    str wzr, [x9]
    ADR x0, Llvl
    CSTR x0, "build/t_entworld/unit"
    ADR x9, Lsp_root
    str x0, [x9]
    ADR x0, Llvl
    CKCALL _ew_open
    EXPECT "open", w0, 0
    ldp x29, x30, [sp], #16
    ret
; Lclose(): and left
Lclose:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, Llvl
    CKCALL _ew_close
    EXPECT "close", w0, 0
    ADR x0, Llvl
    bl _ent_clear
    ldp x29, x30, [sp], #16
    ret
Lwipe:                              ; a new world folder
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x0, "/bin/rm -rf build/t_entworld/unit"
    bl _system
    bl Lnopool
    ldp x29, x30, [sp], #16
    ret
; what goes into data.bin with every batch from now on
.macro FILETEXT text, n
    CSTR x10, "\text"
    ADR x9, Lfiletext
    mov x11, #\n
    stp x10, x11, [x9]
    ADR x9, _ew_batch_fn
    ADR x10, Lbatch
    str x10, [x9]
.endm
Lbatch:
    ENTER
    mov x19, x0
    ADR x9, Lfiletext
    ldp x20, x21, [x9]
    cbz x20, 9f
    add x0, x21, #1
    bl _rt_alloc
    mov x22, x0
    mov x1, x20
    mov x2, x21
    bl _memcpy
    mov x0, x19
    CSTR x1, "data.bin"
    mov x2, x22
    mov x3, x21
    bl _entsave_put_file            ; CKCALL does not nest, and _ew_save is in one
    EXPECT "the file joins the batch", w0, 0
9:  LEAVE
; Lborn(w1 cx, w2 cz) -> what _ew_born gives for a list of a cow in the middle and a thing nobody knows
Lborn:
    ENTER 160                       ; [sp] NW, [sp,#48] NV root, [sp,#96] NV list
    mov w19, w1
    mov w20, w2
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "entities"
    mov w2, #10
    mov w3, #2
    bl _nbtw_list
.irp k, 1, 2
    mov x0, sp
    mov x1, #0
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "id"
    .if \k == 1
    CSTR x2, "minecraft:cow"
    .else
    CSTR x2, "elsewhere:thing"
    .endif
    bl _nbtw_string
    .if \k == 1
    ADR x9, Lmarked
    ldr w9, [x9]
    cbz w9, 33f
    mov x0, sp
    CSTR x1, "horizon:finalize"
    mov w2, #1
    bl _nbtw_byte
33:
    .endif
    mov x0, sp
    CSTR x1, "Pos"
    mov w2, #6
    mov w3, #3
    bl _nbtw_list
    lsl w9, w19, #4
    add w9, w9, #8
    scvtf d0, w9
    mov x0, sp
    mov x1, #0
    bl _nbtw_double
    fmov d0, #5.0
    mov x0, sp
    mov x1, #0
    bl _nbtw_double
    lsl w9, w20, #4
    add w9, w9, #8
    scvtf d0, w9
    mov x0, sp
    mov x1, #0
    bl _nbtw_double
    mov x0, sp
    bl _nbtw_end
.endr
    mov x0, sp
    bl _nbtw_end
    add x0, sp, #48
    ldp x1, x2, [sp]
    bl _nbtr_root
    add x0, sp, #96
    add x1, sp, #48
    CSTR x2, "entities"
    bl _nbtr_get
    EXPECT "the list is one", w0, 9
    ADR x0, Llvl
    mov w1, w19
    mov w2, w20
    add x3, sp, #96
    CKCALL _ew_born
    mov w19, w0
    mov x0, sp
    bl _nbtw_free
    mov w0, w19
    LEAVE

.macro CALLS name, n
    ADR x9, Lncalls
    ldr w9, [x9]
    mov w10, w9
    cmp w9, #\n
    cset w0, eq
    CHECK "\name", x10
.endm

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP entworld: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _ent_init
    bl _entsave_init
    CSTR x0, "minecraft:cow"
    bl _ent_find
    ADR x9, Lcow
    str w0, [x9]
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    ADR x9, Lzombie
    str w0, [x9]
    ADR x9, Lpl
    fmov d0, #8.0
    str d0, [x9, #PL_POS]
    str d0, [x9, #PL_POS+16]
    bl Lt_new
    bl Lt_stray
    bl Lt_job
    bl Lt_foreign
    bl Lt_damaged
    bl Lt_refused
    bl Lt_kill
    bl Lt_born
    bl Lt_file
    bl Lt_fight
    bl Lt_mark
    bl Lt_rest
    CSTR x0, "entworld"
    bl _t_done
    LEAVE

; ---------------------------------------------------------------- new chunks, unloading, reopening
Lt_new:
    ENTER
    bl Lwipe
    bl Lopen
    mov w19, #-1                    ; nine chunks, the middle one is the player's
1:  mov w20, #-1
2:  mov w0, w19
    mov w1, w20
    mov w2, #CS_GENERATED
    bl Lput
    add w20, w20, #1
    cmp w20, #1
    b.le 2b
    add w19, w19, #1
    cmp w19, #1
    b.le 1b
    TICKS 3
    CALLS "no animals before there is light", 0
    CHUNK 0, 0, CS_LIT
    CHUNK 1, 0, CS_LIT
    ADR x9, _al_spawning
    str wzr, [x9]
    TICKS 3
    CALLS "nor while spawning is off", 0
    ADR x9, _al_spawning
    mov w10, #1
    str w10, [x9]
    TICKS 5
    CALLS "one time for each lit chunk", 2
    ADR x9, Lcalls
    ldr x10, [x9]
    cmp x10, #0
    cset w0, eq
    CHECK "the player's chunk first", #0
    CHUNK -1, -1, CS_LIT
    TICKS 3
    CALLS "a third", 3
    COUNT 0, 0
    EXPECT "one cow here", w0, 1
    ; out of the map and back
    GONE 1, 0
    TICKS 1
    COUNT 1, 0
    mov w19, w1
    EXPECT "unloaded: nobody there", w0, 0
    EXPECT "two cows left", w19, 2
    CHUNK 1, 0, CS_LIT
    TICKS 3
    COUNT 1, 0
    EXPECT "the same cow is back", w0, 1
    CALLS "no new animals", 3
    ; another chunk in the same slot, at the same address, between two ticks
    CHUNK 65, 0, CS_LIT
    TICKS 1
    COUNT 1, 0
    mov w19, w1
    EXPECT "slot taken over: nobody there", w0, 0
    EXPECT "two cows left again", w19, 2
    CALLS "the far chunk is out of reach", 3
    CHUNK 1, 0, CS_LIT
    ; too far away though still in the map
    ADR x9, Lpl
    mov w10, #(16*13+8)
    scvtf d0, w10
    str d0, [x9, #PL_POS]
    TICKS 1                         ; player in chunk 13: chunk -1 is 14 away, still kept
    COUNT -1, -1
    EXPECT "14 away stays", w0, 1
    ADR x9, Lpl
    mov w10, #(16*14+8)
    scvtf d0, w10
    str d0, [x9, #PL_POS]
    TICKS 1
    COUNT -1, -1
    EXPECT "15 away goes", w0, 0
    ADR x9, Lpl
    fmov d0, #8.0
    str d0, [x9, #PL_POS]
    TICKS 3
    COUNT -1, -1
    EXPECT "and comes back", w0, 1
    ; a jump by the width of the map: 65, 0 takes the place of 1, 0 at the same distance
    CHUNK 65, 0, CS_LIT
    ADR x9, Lpl
    mov w10, #(16*64+8)
    scvtf d0, w10
    str d0, [x9, #PL_POS]
    TICKS 2
    COUNT 1, 0
    mov w19, w1
    EXPECT "nobody of 1, 0 after the jump", w0, 0
    EXPECT "only the new cow", w19, 1
    CALLS "65, 0 is new", 4
    CHUNK 1, 0, CS_LIT
    ADR x9, Lpl
    fmov d0, #8.0
    str d0, [x9, #PL_POS]
    TICKS 3
    COUNT 1, 0
    EXPECT "back from the jump", w0, 1
    CALLS "and nobody new", 4
    ; the cow of 0, 0 dies; the time of 1, 0 is 4711
    ADR x0, Llvl
    adr x1, 8f
    mov x2, #0
    bl _ent_each
    ADR x0, Llvl
    mov w1, #1
    mov w2, #0
    mov x3, #4711
    bl _spawn_set_inhabited
    bl Lclose
    bl Lopen
    TICKS 5
    CALLS "no animals a second time in the life of the world", 0
    COUNT 0, 0
    mov w19, w1
    EXPECT "whoever died stays dead", w0, 0
    EXPECT "two cows live", w19, 2
    ADR x0, Llvl
    mov w1, #1
    mov w2, #0
    bl _spawn_inhabited
    EXPECT "inhabited time is back", w0, 4711
    CHUNK 0, 1, CS_LIT              ; loaded in both sessions, but never lit before
    TICKS 3
    CALLS "a chunk that never had its animals gets them", 1
    bl Lclose
    LEAVE
8:  ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_POS+16]
    fmov d2, #8.0
    fcmp d0, d2
    fccmp d1, d2, #0, eq
    b.eq Lremove
    ret

; ---------------------------------------------------------------- entities outside of the loaded chunks
Lt_stray:
    ENTER
    bl Lwipe
    ADR x9, _al_spawning
    str wzr, [x9]
    bl Lopen
    CHUNK 0, 0, CS_LIT
    CHUNK 5, 5, CS_LIT
    TICKS 1
    mov w1, #5
    mov w2, #5
    ADR x9, Lzombie
    ldr w3, [x9]
    bl Lspawn
    GONE 5, 5
    TICKS 1                         ; its record waits in memory
    COUNT 5, 5
    EXPECT "gone with its chunk", w0, 0
    mov w1, #5                      ; another one walks in from outside
    mov w2, #5
    ADR x9, Lzombie
    ldr w3, [x9]
    bl Lspawn
    TICKS 1
    COUNT 5, 5
    EXPECT "past the edge of the map: gone too", w0, 0
    CHUNK 5, 5, CS_GENERATED
    TICKS 1
    COUNT 5, 5
    EXPECT "both are there once the chunk is", w0, 2
    GONE 5, 5
    TICKS 1
    bl Lclose
    bl Lopen
    CHUNK 5, 5, CS_GENERATED
    mov w1, #5                      ; a third one is there before the chunk's own
    mov w2, #5
    ADR x9, Lzombie
    ldr w3, [x9]
    bl Lspawn
    TICKS 1
    COUNT 5, 5
    EXPECT "with the two of the last session", w0, 3
    ; one of them walks into 0, 0 and dies there after a save: it must not come back from 5, 5
    ADR x0, Llvl
    mov w1, #0
    CKCALL _ew_save
    ADR x0, Llvl
    adr x1, 7f
    ADR x2, Lcnt
    str xzr, [x2]
    bl _ent_each
    TICKS 1
    ADR x0, Llvl
    adr x1, 8f
    mov x2, #0
    bl _ent_each
    bl Lclose
    bl Lopen
    TICKS 1
    COUNT 5, 5
    mov w19, w1
    EXPECT "two are left", w0, 2
    EXPECT "in the whole level", w19, 2
    bl Lclose
    ADR x9, _al_spawning
    mov w10, #1
    str w10, [x9]
    LEAVE
7:  ldr x9, [x1]                    ; the first one goes
    cbnz x9, 1f
    str x0, [x1]
    fmov d0, #8.0
    fmov d1, #5.0
    fmov d2, #8.0
    b _ent_set_pos
1:  ret
8:  ldr d0, [x0, #EN_POS]
    fmov d2, #8.0
    fcmp d0, d2
    b.eq Lremove
    ret

; ---------------------------------------------------------------- while a job writes
Lt_job:
    ENTER
    bl Lwipe
    bl Lopen
    ADR x9, Ljobs
    str wzr, [x9]
    ADR x9, Lhold
    mov w10, #1
    str w10, [x9]
    CHUNK 0, 0, CS_LIT
    CHUNK 2, 0, CS_LIT
    TICKS 4
    ADR x9, Ljobs
    ldr w9, [x9]
    EXPECT "no save without need", w9, 0
    GONE 2, 0
    TICKS 1
    ADR x9, Ljobs
    ldr w9, [x9]
    EXPECT "an unloaded chunk waits for the next batch", w9, 0
    TICKS 600
    ADR x9, Ljobs
    ldr w9, [x9]
    EXPECT "which comes within 600 ticks", w9, 1
    CKCALL _ew_status
    EXPECT "under way", w0, 1
    CSTR x0, "build/t_entworld/unit/asm_chunks/c.0.0.bin"
    mov w1, #0
    bl _access
    EXPECT "nothing is on disk yet", w0, 0xffffffff
    CHUNK 2, 0, CS_LIT              ; it is wanted again before the job has run
    TICKS 1
    COUNT 2, 0
    EXPECT "its cow comes from memory", w0, 1
    CHUNK 10, 0, CS_LIT
    TICKS 2
    CALLS "a far chunk does not wait for the disk", 2
    ADR x0, Llvl
    mov w1, #0
    CKCALL _ew_save                 ; a second batch
    ADR x9, Ljobs
    ldr w9, [x9]
    EXPECT "one job at a time", w9, 1
    bl Lrun_job
    CKCALL _ew_status
    EXPECT "the second batch", w0, 1
    ADR x9, Ljobs
    ldr w9, [x9]
    EXPECT "has a job of its own", w9, 2
    bl Lrun_job
    CKCALL _ew_status
    EXPECT "all written", w0, 0
    TICKS 2
    CALLS "its turn comes after the write", 3
    GONE 10, 0
    CSTR x0, "build/t_entworld/unit/asm_chunks/c.0.0.bin"
    mov w1, #0
    bl _access
    EXPECT "the numbers are on disk", w0, 0
    CSTR x0, "build/t_entworld/unit/asm_chunks/journal"
    mov w1, #0
    bl _access
    EXPECT "the journal is gone", w0, 0xffffffff
    ; closing while a job is queued that never runs
    ADR x0, Llvl
    mov w1, #0
    CKCALL _ew_save
    bl Lclose
    bl Lopen                        ; the next world does not wait for it
    CKCALL _ew_status
    EXPECT "nothing under way in the next world", w0, 0
    ADR x9, Ljob
    ldp x20, x21, [x9]
    ADR x0, Llvl
    mov w1, #0
    CKCALL _ew_save
    mov x0, x21                     ; it runs after all, too late
    blr x20
    CKCALL _ew_status
    EXPECT "and does not end that one's save", w0, 1
    bl Lrun_job
    CKCALL _ew_status
    EXPECT "which ends by itself", w0, 0
    bl Lclose
    ADR x9, Lhold
    str wzr, [x9]
.irp f, "journal.tmp", "c.0.0.bin.tmp", "c.-1.7.bin.tmp", "tmp", "a.tmp.txt" ; the first three are what a kill leaves
    CSTR x0, "build/t_entworld/unit/asm_chunks/\f"
    CSTR x1, "half"
    mov x2, #4
    bl _rt_write_file
.endr
    bl Lopen
.irp f, "journal.tmp", "c.0.0.bin.tmp", "c.-1.7.bin.tmp"
    CSTR x0, "build/t_entworld/unit/asm_chunks/\f"
    mov w1, #0
    bl _access
    EXPECT "half a file is gone", w0, 0xffffffff
.endr
.irp f, "tmp", "a.tmp.txt", "c.0.0.bin"
    CSTR x0, "build/t_entworld/unit/asm_chunks/\f"
    mov w1, #0
    bl _access
    EXPECT "every other file stays", w0, 0
.endr
.irp f, "tmp", "a.tmp.txt"
    CSTR x0, "build/t_entworld/unit/asm_chunks/\f"
    bl _unlink
.endr
    TICKS 3
    CALLS "nobody new", 0
    COUNT 2, 0
    mov w19, w1
    EXPECT "the cow of 2, 0", w0, 1
    EXPECT "and that of 0, 0", w19, 2
    bl Lclose
    LEAVE

; ---------------------------------------------------------------- chunks of another program
; Lrecord(x0 offset sector's place, ...) is built by hand: x19 NW*
.macro REC status, time
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "status"
    CSTR x2, "\status"
    bl _nbtw_string
.if \time >= 0
    mov x0, sp
    CSTR x1, "InhabitedTime"
    mov x2, #\time
    bl _nbtw_long
.endif
    mov x0, sp
    bl _nbtw_end
.endm
; Lregfile(NW*, w1 slot, w2 sector): adds an uncompressed record to the region file in x20
Lregfile:
    ENTER
    mov x19, x0
    add x9, x20, w1, uxtw #2
    lsl w10, w2, #8
    orr w10, w10, #1
    rev w10, w10
    str w10, [x9]
    mov w0, w2
    add x0, x20, x0, lsl #12
    ldp x1, x2, [x19]
    add w9, w2, #1
    rev w9, w9
    str w9, [x0], #4
    mov w9, #3
    strb w9, [x0], #1
    bl _memcpy
    mov x0, x19
    bl _nbtw_free
    LEAVE
Lt_foreign:
    ENTER 32
    bl Lwipe
    CSTR x0, "build/t_entworld/unit/region"
    bl _rt_mkdirs
    mov x0, #6*4096
    bl _rt_alloc
    mov x20, x0
    REC "minecraft:full", 777       ; 0, 0
    mov x0, sp
    mov w1, #0
    mov w2, #2
    bl Lregfile
    REC "minecraft:full", -1        ; 1, 0: save.s writes no time
    mov x0, sp
    mov w1, #1
    mov w2, #3
    bl Lregfile
    REC "minecraft:features", 0     ; 2, 0: not finished
    mov x0, sp
    mov w1, #2
    mov w2, #4
    bl Lregfile
    REC "minecraft:full", 0         ; 0, 1: nobody was near
    mov x0, sp
    mov w1, #32
    mov w2, #5
    bl Lregfile
    CSTR x0, "build/t_entworld/unit/region/r.0.0.mca"
    mov x1, x20
    mov x2, #6*4096
    bl _rt_write_file
    bl Lopen
    CHUNK 0, 0, CS_LIT
    CHUNK 1, 0, CS_LIT
    CHUNK 2, 0, CS_LIT
    CHUNK 0, 1, CS_LIT
    TICKS 5
    CALLS "animals in ours and in the unfinished one", 2
    COUNT 0, 0
    EXPECT "none where another program placed them", w0, 0
    COUNT 0, 1
    EXPECT "nor where nobody was near", w0, 0
    ADR x0, Llvl
    mov w1, #0
    mov w2, #0
    bl _spawn_inhabited
    EXPECT "its time", w0, 777
    bl Lclose
    CSTR x0, "build/t_entworld/unit/region/r.0.0.mca"
    bl _unlink                      ; from now on our own file knows
    bl Lopen
    TICKS 5
    CALLS "and it stays that way", 0
    bl Lclose
    LEAVE

; ---------------------------------------------------------------- a damaged file of ours
Lt_damaged:
    ENTER 16
    bl Lwipe
    bl Lopen
    CHUNK 0, 0, CS_LIT
    TICKS 2
    bl Lclose
    CSTR x0, "build/t_entworld/unit/asm_chunks/c.0.0.bin"
    mov x1, sp
    bl _rt_read_file
    mov x19, x0
    ldr w9, [sp]
    EXPECT "8 + 8192 + 8 bytes", w9, 8208
    ldrb w9, [x19, #4000]
    eor w9, w9, #4
    strb w9, [x19, #4000]
    CSTR x0, "build/t_entworld/unit/asm_chunks/c.0.0.bin"
    mov x1, x19
    mov x2, #8208
    bl _rt_write_file
    bl Lopen
    CHUNK 1, 1, CS_LIT
    TICKS 5
    CALLS "no animals twice after damage", 0
    COUNT 0, 0
    EXPECT "the cow is there", w0, 1
    bl Lclose
    LEAVE

; ---------------------------------------------------------------- the disk refuses
Lt_refused:
    ENTER
    bl Lwipe
    bl Lopen
    CHUNK 0, 0, CS_LIT
    CHUNK 1, 0, CS_LIT
    TICKS 2
    CSTR x0, "build/t_entworld/unit/asm_chunks"
    mov w1, #0555
    bl _chmod
    ADR x0, Llvl
    mov w1, #0
    CKCALL _ew_save
    CKCALL _ew_status
    EXPECT "it says so", w0, 0xffffffff
    CSTR x0, "build/t_entworld/unit/asm_chunks"
    mov w1, #0755
    bl _chmod
    TICKS 200
    CKCALL _ew_status
    EXPECT "tried again though nothing changed", w0, 0
    CSTR x0, "build/t_entworld/unit/asm_chunks"
    mov w1, #0555
    bl _chmod
    ADR x0, Llvl                    ; a new number, so there is something to write
    mov w1, #0
    mov w2, #0
    mov x3, #99
    bl _spawn_set_inhabited
    GONE 1, 0
    TICKS 1
    ADR x0, Llvl
    mov w1, #0
    CKCALL _ew_save
    CKCALL _ew_status
    EXPECT "refused again", w0, 0xffffffff
    CHUNK 1, 0, CS_LIT
    TICKS 1
    COUNT 1, 0
    EXPECT "nothing is lost meanwhile", w0, 1
    CSTR x0, "build/t_entworld/unit/asm_chunks"
    mov w1, #0755
    bl _chmod
    TICKS 200
    CKCALL _ew_status
    EXPECT "the next try works", w0, 0
    bl Lclose
    bl Lopen
    TICKS 3
    CALLS "and all is saved", 0
    COUNT 1, 0
    EXPECT "with the cow", w0, 1
    bl Lclose
    LEAVE

; ---------------------------------------------------------------- killed at every step of a save
Lstep_fn:
    ADR x9, Lsteps
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, Lkillat
    ldr w9, [x9]
    cmp w9, w10
    b.ne 1f
    bl _getpid
    mov w1, #9
    bl _kill
    b .
1:  ret
; The world: a zombie Z in 0, 0 and the cow of 0, 0. The save that is cut short holds: Z has walked to 40, 0 (another
; region file), chunk 40, 0 got its cow, the cow of 0, 0 is dead. After the kill all of that is true, or none of it.
Lt_kill:
    ENTER 16
    mov w19, #1                     ; the step
    mov w20, #0                     ; how often the old, the new world was found
    mov w21, #0
1:  bl Lwipe
    bl Lopen
    FILETEXT "old", 3
    CHUNK 0, 0, CS_LIT
    TICKS 2
    mov w1, #0
    mov w2, #0
    ADR x9, Lzombie
    ldr w3, [x9]
    bl Lspawn
    ldp x9, x10, [x0, #EN_UUID]
    ADR x11, Luuid
    stp x9, x10, [x11]
    bl Lclose
    bl Lopen
    TICKS 2
    mov x0, #0
    bl _fflush
    bl _fork
    cbnz w0, 3f
    ; the child
    ADR x9, _ew_distance
    mov w10, #60
    str w10, [x9]
    CHUNK 40, 0, CS_LIT
    TICKS 3
    FILETEXT "newer", 5
    mov w1, #40                     ; and 40, 0 gets the cow it was born with
    mov w2, #0
    bl Lborn
    ADR x0, Llvl
    adr x1, 8f
    mov x2, #0
    bl _ent_each
    ADR x9, Lkillat
    str w19, [x9]
    ADR x9, Lsteps
    str wzr, [x9]
    ADR x9, _entsave_step_fn
    ADR x10, Lstep_fn
    str x10, [x9]
    ADR x0, Llvl
    bl _ew_close
    mov w0, #0
    bl __exit
3:  mov x1, sp
    mov w2, #0
    bl _waitpid
    ldr w22, [sp]                   ; 9 = killed, 0 = it got to the end
    ADR x0, Llvl                    ; the parent forgets its own copy of the world without saving anything new
    bl _ent_clear
    ADR x0, Llvl
    bl Lforget_all
    ADR x9, _ew_distance
    mov w10, #60
    str w10, [x9]
    tbz w19, #0, 4f                 ; every second time the journal is finished before the world opens
    ADR x0, Llvl
    CKCALL _entsave_recover
    EXPECT "recovered", w0, 0
    CSTR x0, "build/t_entworld/unit/asm_chunks/journal"
    mov w1, #0
    bl _access
    EXPECT "then no journal is left", w0, 0xffffffff
4:  bl Lopen
    ADR x9, Lfiletext
    str xzr, [x9]
    CSTR x0, "build/t_entworld/unit/data.bin"
    mov x1, sp
    bl _rt_read_file
    ldr x28, [sp]                   ; 3 old, 5 new
    CHUNK 0, 0, CS_LIT
    CHUNK 40, 0, CS_LIT
    ADR x9, _al_spawning
    str wzr, [x9]
    TICKS 3
    ADR x0, Luuid
    bl Lwith
    EXPECT "the zombie is there once", w0, 1
    COUNT 40, 0
    mov w23, w0
    COUNT 0, 0
    mov w24, w0
    ADR x9, _al_spawning
    mov w10, #1
    str w10, [x9]
    TICKS 3
    ADR x9, Lncalls
    ldr w25, [x9]
    mov w1, #40
    mov w2, #0
    bl Lborn
    mov w26, w0                     ; old: it has not had them yet
    ; old: 2 in 0, 0 and none in 40, 0, whose animals are still to come; new: none and 3
    cmp w23, #0
    ccmp w24, #2, #0, eq
    ccmp w25, #1, #0, eq
    ccmp w26, #1, #0, eq
    ccmp x28, #3, #0, eq
    cset w9, eq
    cmp w23, #3
    ccmp w24, #0, #0, eq
    ccmp w25, #0, #0, eq
    ccmp w26, #0, #0, eq
    ccmp x28, #5, #0, eq
    cset w27, eq
    mov w26, w9
    add w20, w20, w26
    add w21, w21, w27
    orr w0, w26, w27
    CHECK "all or nothing", x19
    cmp w26, #0                     ; once the new world was found it is found after every later step
    ccmp w21, #0, #4, ne
    cset w0, eq
    CHECK "never back to the old one", x19
    ADR x9, _ew_distance
    mov w10, #12
    str w10, [x9]
    bl Lclose
    add w19, w19, #1
    cbnz w22, 1b
    stp x20, x21, [sp, #-16]!
    CSTR x0, "  killed at every step: %d times the old world, %d times the new one\n"
    bl _printf
    add sp, sp, #16
    cmp w20, #0
    ccmp w21, #1, #4, ne
    cset w0, hi
    CHECK "both happened", #0
    LEAVE
8:  ldr w9, [x0, #EN_TYPE]          ; the zombie walks, the cow of 0, 0 dies
    ADR x10, Lzombie
    ldr w10, [x10]
    cmp w9, w10
    b.eq 9f
    ldr d0, [x0, #EN_POS]
    fmov d1, #8.0
    fcmp d0, d1
    b.eq Lremove
    ret
9:  mov w9, #(40*16+3)
    scvtf d0, w9
    fmov d1, #5.0
    fmov d2, #3.0
    b _ent_set_pos
; Lforget_all(LVL*): leaves the world as it is on disk: the folder is locked away while _ew_close tries to save
Lforget_all:
    ENTER
    CSTR x0, "build/t_entworld/unit"
    CSTR x1, "build/t_entworld/unit.away"
    bl _rename
    ADR x0, Llvl
    bl _ew_close
    CSTR x0, "build/t_entworld/unit.away"
    CSTR x1, "build/t_entworld/unit"
    bl _rename
    LEAVE

; ---------------------------------------------------------------- what a chunk is born with
.macro BORN name, x, z, n
    mov w1, #\x
    mov w2, #\z
    bl Lborn
    EXPECT "\name", w0, \n
.endm
.macro KEPT name, x, z, n
    ADR x0, Llvl
    mov w1, #\x
    mov w2, #\z
    bl _entsave_kept
    EXPECT "\name", w0, \n
.endm
Lt_born:
    ENTER
    ADR x9, Lfiletext
    str xzr, [x9]
    bl Lwipe
    bl Lopen
    BORN "no chunk", 0, 0, -1
    CHUNK 0, 0, CS_GENERATED
    BORN "one appears", 0, 0, 1
    KEPT "the other waits", 0, 0, 1
    BORN "never again", 0, 0, 0
    ADR x0, Llvl                    ; the inhabited time stays apart from the two bits
    mov w1, #0
    mov w2, #0
    mov x3, #4711
    bl _spawn_set_inhabited
    CHUNK 0, 0, CS_LIT
    TICKS 2
    CALLS "animals of its own as well", 1
    COUNT 0, 0
    EXPECT "both cows", w0, 2
    ; another chunk in the same slot of the map
    GONE 0, 0
    CHUNK 64, 0, CS_GENERATED
    BORN "one in the next chunk of the slot", 64, 0, 1
    COUNT 64, 0
    EXPECT "its own is there", w0, 1
    TICKS 1
    COUNT 0, 0
    EXPECT "the first one's have left", w0, 0
    GONE 64, 0
    CHUNK 0, 0, CS_LIT
    TICKS 2
    BORN "remembered in memory", 0, 0, 0
    COUNT 0, 0
    EXPECT "both are back", w0, 2
    bl Lclose
    bl Lnopool
    bl Lopen
    CHUNK 0, 0, CS_LIT
    BORN "remembered on disk", 0, 0, 0
    TICKS 2
    CALLS "no new animals either", 0
    COUNT 0, 0
    EXPECT "both after opening again", w0, 2
    KEPT "and what nobody knows", 0, 0, 1
    ADR x0, Llvl
    mov w1, #0
    mov w2, #0
    bl _spawn_inhabited
    EXPECT "the time", w0, 4711
    CHUNK 64, 0, CS_GENERATED       ; takes the slot again
    BORN "so has the other one", 64, 0, 0
    COUNT 64, 0
    EXPECT "with its cow", w0, 1
    bl Lclose
    LEAVE

; ---------------------------------------------------------------- one more file in the batch
; w0 = the length of data.bin, -1 without it
Llen:
    ENTER 16
    CSTR x0, "build/t_entworld/unit/data.bin"
    mov x1, sp
    bl _rt_read_file
    mov x19, x0
    ldr w20, [sp]
    cmp x0, #0
    csinv w20, w20, wzr, ne
    bl _free
    mov w0, w20
    LEAVE
.macro REFUSE name, path
    mov x0, #8
    bl _rt_alloc
    mov x19, x0
    ADR x0, Llvl
    CSTR x1, "\path"
    mov x2, x19
    mov x3, #8
    CKCALL _entsave_put_file
    EXPECT "\name", w0, 0xffffffff
    mov x0, x19                     ; still ours
    bl _free
.endm
Lt_file:
    ENTER 272
    bl Lwipe
    bl Lopen
    FILETEXT "abc", 3
    CHUNK 0, 0, CS_LIT
    TICKS 2
    bl Llen
    EXPECT "nothing before a batch", w0, 0xffffffff
    ADR x0, Llvl
    mov w1, #1
    CKCALL _ew_save
    EXPECT "saved", w0, 0
    bl Llen
    EXPECT "the file is there", w0, 3
    FILETEXT "longer", 6
    ADR x0, Llvl                    ; twice in one batch: the newer counts
    CSTR x1, "data.bin"
    mov x2, #0
    mov x3, #0
    CKCALL _entsave_put_file
    ADR x0, Llvl
    mov w1, #1
    CKCALL _ew_save
    bl Llen
    EXPECT "the newer of two", w0, 6
    FILETEXT "", 0
    ADR x0, Llvl
    mov w1, #1
    CKCALL _ew_save
    EXPECT "saved without it", w0, 0
    bl Llen
    EXPECT "length 0 removes it", w0, 0xffffffff
    ADR x0, Llvl
    mov w1, #1
    CKCALL _ew_save
    EXPECT "removing it twice is fine", w0, 0
    ADR x9, Lfiletext
    str xzr, [x9]
    REFUSE "no name", ""
    REFUSE "not out of the world", "data/../../x"
    REFUSE "no absolute path", "/tmp/x"
    mov x0, sp
    mov w1, #'a'
    mov x2, #256
    bl _memset
    strb wzr, [sp, #256]
    ADR x0, Llvl
    mov x1, sp
    mov x2, #0
    mov x3, #0
    CKCALL _entsave_put_file
    EXPECT "256 letters are too many", w0, 0xffffffff
    ADR x0, Llvl
    CKCALL _entsave_recover
    EXPECT "no recovery while the world is open", w0, 0xffffffff
    bl Lclose
    ADR x0, Llvl
    CSTR x1, "data.bin"
    mov x2, #0
    mov x3, #0
    CKCALL _entsave_put_file
    EXPECT "nothing for a closed world", w0, 0xffffffff
    ADR x0, Llvl
    CKCALL _entsave_recover
    EXPECT "nothing to recover", w0, 0
    ADR x9, _ew_batch_fn
    str xzr, [x9]
    LEAVE

; ---------------------------------------------------------------- what the generator gave: its mark, and the list in the chunk's record
FN _save_entry_set                  ; save.s'
    ADR x9, Ltaken
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w0, [x9]
    str w1, [x9, #8]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x3, [sp, #16]
    mov x0, x2
    CSTR x1, "entities"
    bl _strcmp
    ldr x3, [sp, #16]
    orr x9, x3, x0
    cmp x9, #0
    cset w10, eq
    ADR x9, Ltaken
    str w10, [x9, #12]
    mov w0, #0
    ldp x29, x30, [sp], #32
    ret
Lfinalizer:
    ADR x9, Lfin
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w2, [x9]
    stp x0, x1, [x9, #8]
    ret
.macro W32 name, base, off, v
    ADR x9, \base
    ldr w9, [x9, #\off]
    EXPECT "\name", w9, \v
.endm
.macro SAVED name, v
    ADR x0, Llvl
    mov w1, #1
    CKCALL _ew_save
    EXPECT "\name", w0, \v
.endm
.macro LIVED t                      ; the chunk's number changes: there is something to write
    ADR x0, Llvl
    mov w1, #3
    mov w2, #-4
    mov x3, #\t
    bl _spawn_set_inhabited
.endm
Lt_mark:
    ENTER 112                       ; [sp] NW or NV, [sp,#48] NV
    bl Lwipe
    bl Lopen
    ADR x9, Lfin
    str xzr, [x9]
    ADR x9, Ltaken
    str xzr, [x9]
    ADR x9, Lmarked
    mov w10, #1
    str w10, [x9]
    ADR x9, _spawn_finalize_fn
    ADR x10, Lfinalizer
    str x10, [x9]
    CHUNK 3, -4, CS_GENERATED
    BORN "a marked cow appears", 3, -4, 1
    W32 "finalized once", Lfin, 0, 1
    W32 "as of a structure", Lfin, 4, 6
    ADR x9, Lfin
    ldp x0, x10, [x9, #8]
    ADR x11, Llvl
    cmp x10, x11
    ccmp x0, #0, #4, eq
    cset w19, ne
    mov w0, w19
    CHECK "with its level", x10
    cbz w19, 1f
    ADR x9, Lfin
    ldr x0, [x9, #8]
    CSTR x1, "horizon:finalize"
    mov x2, sp
    bl _entsave_nbt
    EXPECT "the mark is gone", w0, 0
1:  W32 "its list stays before the batch", Ltaken, 0, 0
    SAVED "saved", 0
    W32 "then it goes", Ltaken, 0, 1
    W32 "at x", Ltaken, 4, 3
    W32 "and z", Ltaken, 8, 0xfffffffc
    W32 "the entities", Ltaken, 12, 1
    LIVED 77
    SAVED "saved again", 0
    W32 "only once", Ltaken, 0, 1
    BORN "the record still had it", 3, -4, 0
    LIVED 78
    CSTR x0, "build/t_entworld/unit"
    CSTR x1, "build/t_entworld/unit.away"
    bl _rename
    SAVED "the disk refuses", 0xffffffff
    CSTR x0, "build/t_entworld/unit.away"
    CSTR x1, "build/t_entworld/unit"
    bl _rename
    W32 "so the list stays", Ltaken, 0, 1
    SAVED "the disk is back", 0
    W32 "and now it goes", Ltaken, 0, 2
    bl Lclose
    bl Lnopool
    bl Lopen
    CHUNK 3, -4, CS_GENERATED       ; without light it gets no animals of its own
    TICKS 2
    COUNT 3, -4
    EXPECT "the cow is back", w0, 1
    W32 "and not finalized again", Lfin, 0, 1
    mov x0, sp                      ; a mark that somebody typed only goes
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "id"
    CSTR x2, "minecraft:cow"
    bl _nbtw_string
    mov x0, sp
    CSTR x1, "horizon:finalize"
    mov w2, #1
    bl _nbtw_byte
    mov x0, sp
    CSTR x1, "Pos"
    mov w2, #6
    mov w3, #3
    bl _nbtw_list
.irp v, 56, 5, -56
    mov w9, #\v
    scvtf d0, w9
    mov x0, sp
    mov x1, #0
    bl _nbtw_double
.endr
    mov x0, sp
    bl _nbtw_end
    add x0, sp, #48
    ldp x1, x2, [sp]
    bl _nbtr_root
    ADR x0, Llvl
    add x1, sp, #48
    CKCALL _entsave_summon
    mov x19, x0
    add x9, x0, #1
    cmp x9, #1
    cset w0, hi
    CHECK "summoned", x19
    W32 "not finalized", Lfin, 0, 1
    mov x0, sp
    bl _nbtw_free
    mov x0, x19
    CSTR x1, "horizon:finalize"
    mov x2, sp
    bl _entsave_nbt
    EXPECT "nor marked", w0, 0
    bl Lclose
    ADR x9, _spawn_finalize_fn
    str xzr, [x9]
    ADR x9, Lmarked
    str wzr, [x9]
    LEAVE

; ---------------------------------------------------------------- the fight in the End, which goes with every batch
; endfight.s' two: Lfight = {u32 how the next saves end, u32 saves, u32 leaves, u32 whether the file was there at the last leave}
FN _drg_save
    ENTER
    mov x19, x0
    ADR x20, Lfight
    ldp w21, w9, [x20]
    add w9, w9, #1
    str w9, [x20, #4]
    cbnz w21, 9f
    ADR x9, Lfighton
    ldr w9, [x9]
    cbz w9, 9f
    mov x0, #8
    bl _rt_alloc
    mov x22, x0
    str xzr, [x0]
    mov x0, x19
    CSTR x1, "fight.bin"
    mov x2, x22
    mov x3, #5
    bl _entsave_put_file
    mov w21, w0
9:  mov w0, w21
    LEAVE
FN _drg_leave
    ENTER
    ADR x20, Lfight
    ldr w9, [x20, #8]
    add w9, w9, #1
    str w9, [x20, #8]
    CSTR x0, "build/t_entworld/unit/fight.bin"
    mov w1, #0
    bl _access
    cmp w0, #0
    cset w9, eq
    str w9, [x20, #12]
    LEAVE
.macro FIGHT name, off, v
    ADR x9, Lfight
    ldr w9, [x9, #\off]
    EXPECT "\name", w9, \v
.endm
Lt_fight:
    ENTER
    bl Lwipe
    bl Lopen
    ADR x9, Lfight
    stp xzr, xzr, [x9]
    ADR x9, Lfighton
    mov w10, #1
    str w10, [x9]
    CHUNK 0, 0, CS_LIT
    TICKS 2
    ADR x9, Lfight
    mov w10, #-1
    str w10, [x9]
    ADR x0, Llvl
    mov w1, #1
    CKCALL _ew_save
    EXPECT "a fight that is not taken is not saved", w0, 0xffffffff
    FIGHT "asked once", 4, 1
    ADR x9, Lfight
    str wzr, [x9]
    CSTR x0, "build/t_entworld/unit"    ; and the disk refuses
    CSTR x1, "build/t_entworld/unit.away"
    bl _rename
    ADR x0, Llvl
    mov w1, #1
    CKCALL _ew_save
    EXPECT "a save that fails says so", w0, 0xffffffff
    CSTR x0, "build/t_entworld/unit.away"
    CSTR x1, "build/t_entworld/unit"
    bl _rename
    ADR x0, Llvl
    mov w1, #1
    CKCALL _ew_save
    EXPECT "and the next one makes up for it", w0, 0
    bl Lclose
    FIGHT "asked for the last batch", 4, 4
    FIGHT "left once", 8, 1
    FIGHT "after its file is on disk", 12, 1
    ADR x0, Llvl
    CKCALL _ew_close
    FIGHT "no world: nothing to save", 4, 4
    FIGHT "but to forget", 8, 2
    ADR x9, Lfighton
    str wzr, [x9]
    LEAVE

; ---------------------------------------------------------------- ticks since the player slept
Lt_rest:
    ENTER 32+48
    bl Lwipe
    bl Lopen
    ADR x9, _spawn_env
    ldr x9, [x9, #40]
    ADR x10, _ew_rest
    cmp x9, x10
    cset w0, eq
    CHECK "spawn.s reads it", #0
    TICKS 25
    ADR x9, _ew_rest
    ldr w9, [x9]
    EXPECT "one a tick", w9, 25
    ADR x9, _passive_player_uuid    ; bytes 1 to 16, as numbers
    ldp x10, x11, [x9]
    MOV64 x12, 0x0102030405060708
    MOV64 x13, 0x090a0b0c0d0e0f10
    cmp x10, x12
    ccmp x11, x13, #0, eq
    ADR x9, _entsave_player_uuid
    ldp x10, x11, [x9]
    ccmp x10, x12, #0, eq
    ccmp x11, x13, #0, eq
    cset w0, eq
    CHECK "whose pets and arrows", #0
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CKCALL _ew_nbt_write
    mov x0, sp
    bl _nbtw_end
    CKCALL _ew_slept
    ADR x9, _ew_rest
    ldr w9, [x9]
    EXPECT "dead", w9, 0
    TICKS 3
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    TICKS 5
    ADR x9, _ew_rest
    ldr w9, [x9]
    EXPECT "in bed", w9, 0
    ADR x9, _bg_sleeping
    str wzr, [x9]
    TICKS 2
    ADR x9, _ew_rest
    ldr w9, [x9]
    EXPECT "up again", w9, 2
    bl Lclose
    bl Lopen
    add x0, sp, #32
    ldp x1, x2, [sp]
    bl _nbtr_root
    add x0, sp, #32
    CKCALL _ew_nbt_read
    ADR x9, _ew_rest
    ldr w9, [x9]
    EXPECT "and read again", w9, 25
    bl Lclose
    LEAVE
