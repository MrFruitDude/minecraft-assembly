; Entities of the running world: joins entsave.s (what is on disk) with the chunks that come and go around the
; player. Nobody has to call it for a chunk: once per tick _ew_tick looks at the level's chunk map.
;
; A chunk's entities appear once its blocks are there and it is within _ew_distance chunks of the player or a ticket holds it, and
; leave the level when the chunk leaves the map or is more than MARGIN farther away. An entity that walked into
; a chunk without entities loads that chunk's own first; if the chunk is not in the map it is saved there and goes.
;
; What the game must remember of every chunk, also of one that was never saved because nothing changed in it,
; is one number: bit 63 = the animals of a new chunk were placed, bit 62 = so were the entities the generator gave it
; (_ew_born), the rest InhabitedTime. A file per region holds
; them: asm_chunks/c.<x>.<z>.bin = "MCASMCH1", u64[1024] in the order of the region's header, u64 hash of all
; that. A chunk without the bit that stands in region/ as a whole chunk with an InhabitedTime comes from another
; program (save.s writes none), which has placed its animals: it gets the bit and that time.
;
; Saving. Entities and these numbers always go to disk together, as one batch of everything that changed
; (_entsave_seal), so a killed program leaves the world as it was at one moment: no animal twice, none lost.
; That is why the records of unloaded chunks wait in memory for the next batch, CHECKPOINT ticks at most.
;
; What the generator gave a new chunk lies in the chunk's own record as well, as the worker that made the chunk saved it, until
; the batch with its entities is on disk. Then the job that wrote the batch takes it out (_save_entry_set): this game would not
; load it twice, but another program would. A program killed in between finds the list again, or the bit.
;
; One level at a time. Main thread; only the writing runs in a job.
; Horizon: mobs/creatures/mod.rs spawn_fresh_chunks, game/world/persist.rs read_ and write_inhabited_time,
; game/interface/stats.rs time_since_rest. There, as in vanilla, the time of a chunk that nothing else changed is
; lost when it is unloaded; here it is kept.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "portal.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"

.set NEAR, 8                ; chunks from the player within which mobs spawn: loaded at once, or the saved mobs would
                            ; come on top of new ones
.set MARGIN, 2
.set LOAD_NS, 500000        ; for the chunks farther away, per tick
.set ANIMALS_NS, 300000     ; no further new chunk after this
.set CHECKPOINT, 600        ; ticks
.set RETRY, 200             ; after a failed write
.set MAXSTRAY, 64
.set PATH_CAP, 1024
.set SE_REST, 40            ; _spawn_env, spawn.s
.set NV_SIZE, 48            ; nbt.s
.set TAG_LONG, 4
.set PLACED, 3<<62          ; both bits of a chunk's number
.set TAG_COMPOUND, 10

; SL: what is known of the chunk in a map slot
.set SL_X, 0
.set SL_Z, 4
.set SL_FLAGS, 8
.set SL_NEXT, 12            ; u32 number of another one for the same slot of the map, whose chunk is a multiple of MAP_DIM away, or 0. It stays for good
.set SL_SHIFT, 4
.set MAXSL, 65536           ; address space, not memory
.set SLF_LOADED, 1          ; its entities are in the level
.set SLF_ANIMALS, 2         ; its animals were placed
.set NSLOT, MAP_DIM*MAP_DIM
; RG: the numbers of a region
.set RG_NEXT, 0
.set RG_X, 8
.set RG_Z, 12
.set RG_DIRTY, 16           ; u32
.set RG_FILE, 24            ; the file as it is on disk
.set RG_VALS, 32
.set RG_HASH, 32+8192
.set RG_SIZE, 32+8192+8
.set FILE_SIZE, 8+8192+8

.globl _ew_distance, _ew_rest, _ew_batch_fn
.data
.p2align 3
_ew_distance: .long 12      ; chunks, vanilla's default simulation distance
_ew_rest: .long 0           ; ticks since the player slept or died
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _ew_seat
_ew_seat:
    .quad _ew_rest, 4
    .quad 0
; What of it is a level's own, in the same way. The main thread alone uses it. The job that writes is one for all levels, as is the
; queue of entsave.s: ew_busy, ew_job, ew_result and ew_strip stay
.globl _ew_level
_ew_level:
    .quad ew_lvl, 8
    .quad ew_slots, 8 + (1 << 32)       ; allocated
    .quad ew_nextra, 4
    .quad ew_regions, 8
    .quad ew_center, 12
    .quad ew_strays, MAXSTRAY*8
    .quad ew_nstray, 4
    .quad ew_ticks, 4
    .quad ew_last, 4
    .quad ew_need, 4
    .quad ew_again, 4
    .quad ew_births, 8
    .quad ew_sealed, 8
    .quad 0
.zerofill __DATA,__bss,ew_open,4,2          ; bit d: the entities of dimension d are open
.zerofill __DATA,__common,_ew_batch_fn,8,3  ; fn(LVL*) or 0: more for the batch that is being made (_entsave_put_file)
.zerofill __DATA,__bss,ew_lvl,8,3
.zerofill __DATA,__bss,ew_slots,8,3         ; SL*, from _ew_open to Lclear: NSLOT, and ew_nextra that hang on those by SL_NEXT
.zerofill __DATA,__bss,ew_nextra,4,2
.zerofill __DATA,__bss,ew_regions,8,3
.zerofill __DATA,__bss,ew_center,12,3       ; i32 chunk x, z of the player; -1, or 0 in a level without one: there all is near
; Only within a tick:
.zerofill __DATA,__bss,ew_new,NSLOT*8,3     ; chunks that wait for their entities
.zerofill __DATA,__bss,ew_bare,NSLOT*8,3    ; chunks that wait for their animals
.zerofill __DATA,__bss,ew_nnew,4,2
.zerofill __DATA,__bss,ew_nbare,4,2
.zerofill __DATA,__bss,ew_strays,MAXSTRAY*8,3
.zerofill __DATA,__bss,ew_nstray,4,2
.zerofill __DATA,__bss,ew_ticks,4,2
.zerofill __DATA,__bss,ew_last,4,2          ; tick of the last batch
.zerofill __DATA,__bss,ew_need,4,2          ; something is only in memory
.zerofill __DATA,__bss,ew_busy,4,2          ; the number of the job that writes, or 0. It clears this last
.zerofill __DATA,__bss,ew_job,4,2           ; the last number given
.zerofill __DATA,__bss,ew_again,4,2         ; there is a newer batch than the job may have seen
.zerofill __DATA,__bss,ew_result,4,2        ; of the last write: 0 or -1
; BN: a chunk whose record still has the entities it was born with: {next, i32 cx, cz, u32 dimension, 0}
.zerofill __DATA,__bss,ew_births,8,3        ; since the last batch
.zerofill __DATA,__bss,ew_sealed,8,3        ; in a batch that no job has begun yet
.zerofill __DATA,__bss,ew_strip,8,3         ; in the batches the job writes, of all levels. Under ew_strip_lock
.data
.p2align 3
ew_strip_lock: .quad 0x32AAABA7             ; PTHREAD_MUTEX_INITIALIZER
    .space 56

.macro LDW r, s
    adrp x\r, \s@PAGE
    ldr w\r, [x\r, \s@PAGEOFF]
.endm
.macro LDX r, s
    adrp x\r, \s@PAGE
    ldr x\r, [x\r, \s@PAGEOFF]
.endm
; w\d = max(|x - centre|, |z - centre|). Clobbers w\t, w\u.
.macro DIST d, x, z, t, u
    ADR x\d, ew_center
    ldp w\t, w\u, [x\d]
    subs w\t, \x, w\t
    cneg w\t, w\t, mi
    subs w\u, \z, w\u
    cneg w\u, w\u, mi
    ldr w\d, [x\d, #8]
    cmp w\t, w\u
    csel w\t, w\t, w\u, hi
    and w\d, w\d, w\t
.endm
.text

; ---------------------------------------------------------------- the numbers of a region

; Lregion(w0 cx, w1 cz) -> x0 RG*, x1 the chunk's u64 in it
Lregion:
    ENTER 16
    asr w19, w0, #5
    asr w20, w1, #5
    and w21, w0, #31
    bfi w21, w1, #5, #5
    ADR x9, ew_regions
    ldr x22, [x9]
1:  cbz x22, 2f
    ldp w10, w11, [x22, #RG_X]
    cmp w10, w19
    ccmp w11, w20, #0, eq
    b.eq 9f
    ldr x22, [x22]
    b 1b
2:  MOV32 x0, RG_SIZE
    bl _rt_alloc
    mov x22, x0
    stp w19, w20, [x22, #RG_X]
    ADR x9, ew_regions
    ldr x10, [x9]
    str x10, [x22]
    str x22, [x9]
    LDX 0, ew_lvl
    mov w1, w19
    mov w2, w20
    mov x3, sp
    bl _entsave_get_side
    mov x23, x0
    ldr x9, [sp]
    cbnz x0, 3f
    cbz x9, 9f                      ; no such file: nobody was here
    b 5f
3:  MOV32 x10, FILE_SIZE
    cmp x9, x10
    b.ne 5f
    ldr x9, [x23]
    MOV64 x10, 0x3148434d5341434d   ; "MCASMCH1"
    cmp x9, x10
    b.ne 5f
    mov x0, x23
    MOV32 x1, FILE_SIZE-8
    bl _rt_hash64
    MOV32 x9, FILE_SIZE-8
    ldr x9, [x23, x9]
    cmp x0, x9
    b.ne 5f
    add x0, x22, #RG_VALS
    add x1, x23, #8
    mov x2, #8192
    bl _memcpy
    b 7f
5:  ; It cannot be trusted. Better some chunks without animals than any with twice as many.
    CSTR x0, "entworld: a file in asm_chunks is damaged. No new animals appear in that region\n"
    bl _rt_log
    add x9, x22, #RG_VALS
    mov x10, #PLACED
    mov w11, #1024
6:  str x10, [x9], #8
    subs w11, w11, #1
    b.ne 6b
7:  mov x0, x23
    bl _free
9:  mov x0, x22
    add x1, x22, #RG_VALS
    add x1, x1, w21, uxtw #3
    LEAVE

; Lset(w0 cx, w1 cz, x2 value): remembers it
Lset:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    bl Lregion
    ldr x2, [sp, #16]
    ldr x9, [x1]
    cmp x9, x2
    b.eq 1f
    str x2, [x1]
    mov w9, #1
    str w9, [x0, #RG_DIRTY]
1:  ldp x29, x30, [sp], #32
    ret

; Linhabited(x0 SL*): takes over the chunk's inhabited time from spawn.s
Linhabited:
    ENTER
    mov x19, x0
    LDX 0, ew_lvl
    ldp w1, w2, [x19, #SL_X]
    bl _spawn_inhabited
    and x20, x0, #~PLACED
    ldp w0, w1, [x19, #SL_X]
    bl Lregion
    ldr x2, [x1]
    and x2, x2, #PLACED
    orr x2, x2, x20
    ldp w0, w1, [x19, #SL_X]
    bl Lset
    LEAVE

; Lforeign(w0 cx, w1 cz) -> x0 InhabitedTime of a whole chunk in region/ that another program made, -1 if there is
; none, 0 if the record cannot be read
Lforeign:
    ENTER 16+3*NV_SIZE+PATH_CAP     ; [sp] bytes, length; root; value; path
    mov x19, #-1
    and w20, w0, #31
    bfi w20, w1, #5, #5
    asr w4, w0, #5
    asr w5, w1, #5
    add x0, sp, #16+3*NV_SIZE
    LDX 1, ew_lvl
    mov w2, #SP_REGION
    CSTR x3, "r.%d.%d.mca"
    bl _entsave_file
    add x0, sp, #16+3*NV_SIZE
    mov w1, w20
    mov x2, sp
    bl _entsave_record
    cbz w0, 9f
    tbnz w0, #31, 7f
    ldp x21, x2, [sp]
    add x0, sp, #16
    mov x1, x21
    bl _nbtr_root
    cbz w0, 6f
    add x0, sp, #16+NV_SIZE
    add x1, sp, #16
    CSTR x2, "status"
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #16+NV_SIZE
    CSTR x1, "minecraft:full"
    bl _nbtr_is
    cbz w0, 8f
    add x0, sp, #16+NV_SIZE
    add x1, sp, #16
    CSTR x2, "InhabitedTime"
    bl _nbtr_get
    cmp w0, #TAG_LONG
    b.ne 8f
    add x0, sp, #16+NV_SIZE
    bl _nbtr_int
    bic x19, x0, x0, asr #63        ; not below 0
    b 8f
6:  mov x19, #0
8:  mov x0, x21
    bl _free
    b 9f
7:  mov x19, #0
9:  mov x0, x19
    LEAVE

; ---------------------------------------------------------------- chunks

; Lslot(w1 cx, w2 cz) -> x0 the SL of the chunk if its entities are loaded, or 0. Leaf, uses x0, x9-x11
Lslot:
    LDX 10, ew_slots
    and w9, w1, #(MAP_DIM-1)
    bfi w9, w2, #6, #6
1:  add x0, x10, w9, uxtw #SL_SHIFT
    ldr w9, [x0, #SL_FLAGS]
    tbz w9, #0, 2f
    ldp w9, w11, [x0, #SL_X]
    cmp w9, w1
    ccmp w11, w2, #0, eq
    b.eq 3f
2:  ldr w9, [x0, #SL_NEXT]
    cbnz w9, 1b
    mov x0, #0
3:  ret

; Lfree(w1 cx, w2 cz) -> x0 a free SL of its slot. Leaf, uses x0, x9-x12
Lfree:
    LDX 10, ew_slots
    and w9, w1, #(MAP_DIM-1)
    bfi w9, w2, #6, #6
1:  add x0, x10, w9, uxtw #SL_SHIFT
    ldr w9, [x0, #SL_FLAGS]
    tbz w9, #0, 3f
    ldr w9, [x0, #SL_NEXT]
    cbnz w9, 1b
    ADR x11, ew_nextra
    ldr w12, [x11]
    add w9, w12, #NSLOT
    cmp w9, #MAXSL
    b.hs 8f
    add w12, w12, #1
    str w12, [x11]
    str w9, [x0, #SL_NEXT]
    add x0, x10, w9, uxtw #SL_SHIFT
3:  ret
8:  CSTR x0, "entworld: too many chunks"
    bl _rt_panic

; Lload(w1 cx, w2 cz): the chunk's entities appear. They are not loaded yet.
Lload:
    ENTER
    mov w20, w1
    mov w21, w2
    bl Lfree
    mov x19, x0
    mov w22, #SLF_LOADED
    mov w0, w20
    mov w1, w21
    bl Lregion
    ldr x23, [x1]
    tbnz x23, #63, 1f
    mov w0, w20
    mov w1, w21
    bl Lforeign
    tbnz x0, #63, 2f
    orr x23, x0, #PLACED
1:  orr w22, w22, #SLF_ANIMALS
2:  and x3, x23, #~PLACED
    LDX 0, ew_lvl
    mov w1, w20
    mov w2, w21
    bl _spawn_set_inhabited
    LDX 0, ew_lvl
    mov w1, w20
    mov w2, w21
    bl _entsave_load
    tbz w0, #31, 3f                 ; a damaged record: its animals may be in it
    orr w22, w22, #SLF_ANIMALS
    orr x23, x23, #PLACED
3:  stp w20, w21, [x19, #SL_X]
    str w22, [x19, #SL_FLAGS]
    mov w0, w20
    mov w1, w21
    mov x2, x23
    bl Lset
    LEAVE

; Lunload(x0 SL*): the chunk's entities leave the level
Lunload:
    ENTER
    mov x19, x0
    bl Linhabited
    LDX 0, ew_lvl
    ldp w1, w2, [x19, #SL_X]
    bl _entsave_unload
    str wzr, [x19, #SL_FLAGS]
    bl Lneed
    LEAVE
Lneed:
    ADR x9, ew_need
    mov w10, #1
    str w10, [x9]
    ret

; Lscan(): unloads what is gone, and lists the chunks whose entities (ew_new) or animals (ew_bare) are due: at most NSLOT each, the
; others in the next tick
Lscan:
    ENTER
    LDX 20, ew_slots
    ADR x21, ew_new
    ADR x22, ew_bare
    LDW 23, _ew_distance
    LDW 24, ew_nextra
    add w24, w24, #NSLOT
    mov w25, #0
    mov w26, #0
1:  ldr w28, [x20, #SL_FLAGS]
    tbz w28, #0, 4f
    LDX 0, ew_lvl
    ldp w1, w2, [x20, #SL_X]
    ldr x9, [x0, #LVL_CHUNKS]       ; nearly always the first of its slot
    and w10, w1, #(MAP_DIM-1)
    bfi w10, w2, #6, #6
    ldr x9, [x9, x10, lsl #3]
    cbz x9, 3f
    ldp w10, w11, [x9, #CH_X]
    cmp w10, w1
    ccmp w11, w2, #0, eq
    b.eq 2f
    bl _lvl_chunk
    cbz x0, 3f
    mov x9, x0
2:  mov x0, x9
    ldp w9, w10, [x20, #SL_X]
    DIST 13, w9, w10, 14, 15
    add w14, w23, #MARGIN
    cmp w13, w14
    b.ls 21f
    mov x19, x0
    mov w1, w9
    mov w2, w10
    bl Lheld
    mov x0, x19
    b.hi 3f
21: tbnz w28, #1, 4f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.lo 4f
    cmp w26, #NSLOT
    b.hs 4f
    str x0, [x22, w26, uxtw #3]
    add w26, w26, #1
    b 4f
3:  mov x0, x20
    bl Lunload
4:  add x20, x20, #1<<SL_SHIFT
    subs w24, w24, #1
    b.ne 1b
    LDX 9, ew_lvl
    ldr x19, [x9, #LVL_CHUNKS]
    LDX 20, ew_slots
    mov w24, #0                     ; slot
5:  ldr x27, [x19, w24, uxtw #3]
    cbz x27, 9f
6:  ldr w9, [x27, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lo 7f
    ldp w1, w2, [x27, #CH_X]
    DIST 13, w1, w2, 14, 15
    cmp w13, w23
    b.ls 61f
    bl Lheld
    b.hi 7f
61: cmp w25, #NSLOT
    b.hs 7f
    ldp w9, w10, [x20, #SL_X]       ; nearly always the first of its slot
    ldr w11, [x20, #SL_FLAGS]
    cmp w9, w1
    ccmp w10, w2, #0, eq
    ccmp w11, #0, #4, eq
    b.ne 7f
    bl Lslot
    cbnz x0, 7f
    str x27, [x21, w25, uxtw #3]
    add w25, w25, #1
7:  ldr x27, [x27, #CH_CHAIN]        ; another chunk in the same slot
    cbnz x27, 6b
9:  add x20, x20, #1<<SL_SHIFT
    add w24, w24, #1
    cmp w24, #NSLOT
    b.lo 5b
    ADR x9, ew_nnew
    str w25, [x9]
    ADR x9, ew_nbare
    str w26, [x9]
    LEAVE

; Lfar(x0 chunk) -> w1 cx, w2 cz, w3 distance; one that a ticket holds is as near as can be. Keeps all but x9-x16
Lfar:
    ldp w1, w2, [x0, #CH_X]
    DIST 3, w1, w2, 9, 10
    cmp w3, #NEAR
    b.ls 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lheld
    csel w3, w3, wzr, hi
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
1:  ret

; Lheld(w1 cx, w2 cz) -> flags: ls a ticket keeps it loaded, however far it is (ticket.s), else hi. Keeps all but x0, x9-x16
Lheld:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    GOT x16, _tkt_reach
    blr x16
    cmp w0, #TKL_FULL
    ldp x29, x30, [sp], #16
    ret

; Lloads(): the entities of the chunks in ew_new, the near ones at once, the others nearest first while time lasts and
; no batch is being written
Lloads:
    ENTER
    LDW 19, ew_nnew
    cbz w19, 9f
    ADR x20, ew_new
    LDW 24, _ew_distance
    bl _rt_time_ns
    MOV32 x9, LOAD_NS
    add x21, x0, x9
    mov w22, #NEAR                  ; the ring; the first stands for all up to it
1:  mov w23, #0
2:  ldr x0, [x20, w23, uxtw #3]
    bl Lfar
    cmp w3, w22
    b.hi 4f
    ccmp w22, #NEAR, #4, ne
    b.ne 4f
    bl Lslot                        ; an entity that walked in may have loaded it
    cbnz x0, 4f
    bl Lload
    cmp w22, #NEAR
    b.eq 4f
    bl _rt_time_ns
    cmp x0, x21
    b.hs 9f
4:  add w23, w23, #1
    cmp w23, w19
    b.lo 2b
    ADR x9, ew_busy                 ; a load waits for the disk while a batch is written: tens of ms
    ldar w9, [x9]
    cbnz w9, 9f
    add w22, w22, #1
    cmp w22, w24
    b.ls 1b
9:  LEAVE

; Lanimals(): the animals new chunks start with, nearest first while time lasts, at least one chunk
Lanimals:
    ENTER
    LDW 19, ew_nbare
    cbz w19, 9f
    LDW 9, _al_spawning
    cbz w9, 9f
    ADR x20, ew_bare
    bl _rt_time_ns
    MOV32 x9, ANIMALS_NS
    add x21, x0, x9
1:  mov w22, #-1                    ; the nearest that is left
    mov w24, #0
    mov w23, #0
2:  ldr x0, [x20, w23, uxtw #3]
    cbz x0, 3f
    bl Lfar
    cmp w3, w22
    csel w22, w3, w22, lo
    csel w24, w23, w24, lo
3:  add w23, w23, #1
    cmp w23, w19
    b.lo 2b
    cmn w22, #1
    b.eq 9f
    ldr x0, [x20, w24, uxtw #3]
    str xzr, [x20, w24, uxtw #3]
    bl Lfar
    bl Lslot
    cbz x0, 1b                      ; cannot be
    mov x26, x0
    ldr w9, [x26, #SL_FLAGS]
    orr w9, w9, #SLF_ANIMALS
    str w9, [x26, #SL_FLAGS]
    ldp w0, w1, [x26, #SL_X]
    bl Lregion
    ldr x2, [x1]
    orr x2, x2, #1<<63
    ldp w0, w1, [x26, #SL_X]
    bl Lset
    LDX 0, ew_lvl
    ldp w1, w2, [x26, #SL_X]
    bl _spawn_chunk_animals
    bl _rt_time_ns
    cmp x0, x21
    b.lo 1b
9:  LEAVE

; Lstray(EN*, ctx): notes the chunk of an entity that stands in one whose entities are not loaded. Leaf.
Lstray:
    ldr w9, [x0, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 9f
    ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    asr w9, w9, #4
    asr w10, w10, #4
    and w11, w9, #(MAP_DIM-1)
    bfi w11, w10, #6, #6
    LDX 16, ew_slots
4:  add x12, x16, w11, uxtw #SL_SHIFT
    ldr w13, [x12, #SL_FLAGS]
    tbz w13, #0, 5f
    ldp w14, w15, [x12, #SL_X]
    cmp w14, w9
    ccmp w15, w10, #0, eq
    b.eq 9f
5:  ldr w11, [x12, #SL_NEXT]
    cbnz w11, 4b
    bfi x9, x10, #32, #32
    ADR x12, ew_nstray
    ldr w13, [x12]
    ADR x14, ew_strays
    mov w15, #0
2:  cmp w15, w13
    b.hs 3f
    ldr x10, [x14, w15, uxtw #3]
    cmp x10, x9
    b.eq 9f
    add w15, w15, #1
    b 2b
3:  cmp w13, #MAXSTRAY              ; the others in the next round
    b.hs 9f
    str x9, [x14, w13, uxtw #3]
    add w13, w13, #1
    str w13, [x12]
9:  ret

; Lstrays(): every entity stands in a chunk whose entities are loaded when this returns, or it is saved and gone
Lstrays:
    ENTER
1:  ADR x19, ew_nstray
    str wzr, [x19]
    LDX 0, ew_lvl
    ADR x1, Lstray
    mov x2, #0
    bl _ent_each
    ldr w20, [x19]
    cbz w20, 9f
    mov w21, w20
    ADR x22, ew_strays
2:  ldp w23, w24, [x22], #8
    LDX 0, ew_lvl
    mov w1, w23
    mov w2, w24
    bl _lvl_chunk
    cbz x0, 3f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lo 3f
    DIST 9, w23, w24, 10, 11
    LDW 10, _ew_distance
    add w10, w10, #MARGIN
    mov w1, w23
    mov w2, w24
    cmp w9, w10
    b.ls 21f
    bl Lheld
    b.hi 3f
21: bl Lload
    b 4f
3:  LDX 0, ew_lvl
    mov w1, w23
    mov w2, w24
    bl _entsave_unload
    bl Lneed
4:  subs w21, w21, #1
    b.ne 2b
    cmp w20, #MAXSTRAY
    b.eq 1b
9:  LEAVE

; ---------------------------------------------------------------- saving

; Lappend(x0 to, x1 from): all of one list of BN behind another. Leaf
Lappend:
    ldr x9, [x1]
    str xzr, [x1]
1:  ldr x10, [x0]
    cbz x10, 2f
    mov x0, x10
    b 1b
2:  str x9, [x0]
    ret

; Lstrip(w0 what _entsave_write said, x1 a list that comes along or 0): 0 = the entities of ew_strip are on disk: they go from
; the records of their chunks. Any thread
Lstrip:
    ENTER
    mov w19, w0
    mov x20, x1
    ADR x0, ew_strip_lock
    bl _pthread_mutex_lock
    ADR x21, ew_strip
    cbz x20, 1f
    mov x0, x21
    mov x1, x20
    bl Lappend
1:  cbnz w19, 3f
2:  ldr x22, [x21]
    cbz x22, 3f
    ldr x9, [x22]
    str x9, [x21]
    ldr w0, [x22, #16]
    bl _dim_as                      ; the folder is that of its own dimension
    mov w23, w0
    ldp w0, w1, [x22, #8]
    CSTR x2, "entities"
    mov x3, #0
    mov x4, #0
    mov w5, #0
    GOT x16, _save_entry_set
    blr x16                         ; when it fails they stay there: no harm to this game
    mov w0, w23
    bl _dim_as
    mov x0, x22
    bl _free
    b 2b
3:  ADR x0, ew_strip_lock
    bl _pthread_mutex_unlock
    LEAVE

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _save_entry_set, _drg_save, _drg_leave, _dim_each, _dim_home, _tkt_reach
.weak_definition _dim_home
.weak_definition _tkt_reach
.weak_definition _dim_each
.weak_definition _save_entry_set
.weak_definition _drg_save
.weak_definition _drg_leave
_dim_each:                          ; without dimension.s
    mov w0, w2
    ret
_dim_home:
    br x0
_tkt_reach:                         ; without ticket.s
    mov w0, #255
    ret
_drg_save:                          ; without endfight.s
_drg_leave:
_save_entry_set:                    ; without save.s
    mov w0, #0
    ret
.text
.p2align 2

; Lwrite_job(x0 its number): on a worker. Others take the results of finished jobs away, so it reports by itself. A job
; of a world that was left does not touch ew_busy.
Lwrite_job:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _entsave_write
    ADR x9, ew_result
    str w0, [x9]
    mov x1, #0
    bl Lstrip
    ADR x9, ew_busy
    ldr x10, [sp, #16]
    casal w10, wzr, [x9]
    mov x0, #0
    ldp x29, x30, [sp], #32
    ret

; Lpump(): starts the job if there is a batch for it and none runs
Lpump:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, ew_busy
    ldar w10, [x9]
    cbnz w10, 9f
    ADR x11, ew_again
    ldr w10, [x11]
    cbz w10, 9f
    str wzr, [x11]
    mov w0, #-1                     ; no job runs now
    ADR x1, ew_sealed
    bl Lstrip
    ADR x9, ew_busy
    ADR x11, ew_job
    ldr w1, [x11]
    add w1, w1, #1
    cmp w1, #0
    csinc w1, w1, wzr, ne           ; never 0
    str w1, [x11]
    str w1, [x9]
    ADR x0, Lwrite_job
    mov x2, #0
    mov x3, #0
    mov w4, #3
    bl _jobs_submit
    cbnz w0, 9f
    LDW 0, ew_job
    bl Lwrite_job                   ; no workers
9:  ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- exported

; _ew_open(LVL*) -> 0, or -1 when the world's folder cannot be used. After _sv_enter and _save_init (which locks the
; world and knows its folders), before _save_load_level and the first chunk.
FN _ew_open
    ENTER
    mov x19, x0
    bl Lclear
    bl _save_owner_ids
    mov x20, x0
    bl _entsave_player
    ldp x9, x10, [x20]              ; whose pets they are
    rev x9, x9
    rev x10, x10
    GOT x11, _passive_player_uuid
    stp x9, x10, [x11]
    mov x0, x19
    bl _entsave_open
    cbnz w0, 9f
    mov x0, #MAXSL
    mov x1, #1<<SL_SHIFT
    bl _calloc                      ; pages nobody touches cost nothing
    cbz x0, 8f
    ADR x9, ew_slots
    str x0, [x9]
    ADR x9, ew_lvl
    str x19, [x9]
    ADR x9, _dim_place
    ldr w9, [x9]
    mov w10, #1
    lsl w10, w10, w9
    ADR x9, ew_open
    ldr w11, [x9]
    orr w11, w11, w10
    str w11, [x9]
    ADR x9, _ew_rest
    str wzr, [x9]
    ADR x10, _spawn_env
    str x9, [x10, #SE_REST]
    mov w0, #0
9:  LEAVE
8:  CSTR x0, "entworld: out of memory"
    bl _rt_panic

; Lclear(): forgets the level in place
Lclear:
    ENTER
    ADR x19, ew_regions
1:  ldr x0, [x19]
    cbz x0, 2f
    ldr x9, [x0]
    str x9, [x19]
    bl _free
    b 1b
2:  mov w0, #-1                     ; waits for a job that takes something out
    ADR x1, ew_sealed
    bl Lstrip
    ADR x20, ew_births
3:  ldr x0, [x20]
    cbz x0, 4f
    ldr x9, [x0]
    str x9, [x20]
    bl _free
    b 3b
4:  ADR x0, ew_strip_lock           ; and its own of what the job has: that may be at work for another level
    bl _pthread_mutex_lock
    ADR x9, _dim_place
    ldr w21, [x9]
    ADR x20, ew_strip
5:  ldr x0, [x20]
    cbz x0, 7f
    ldr w9, [x0, #16]
    cmp w9, w21
    b.eq 6f
    mov x20, x0
    b 5b
6:  ldr x9, [x0]
    str x9, [x20]
    bl _free
    b 5b
7:  ADR x0, ew_strip_lock
    bl _pthread_mutex_unlock
    ADR x9, ew_open
    ldr w10, [x9]
    mov w11, #1
    lsl w11, w11, w21
    bic w10, w10, w11
    str w10, [x9]
    cbnz w10, 8f                    ; another level is open: the job and how it went are still its business
    ADR x9, ew_busy
    str wzr, [x9]
    ADR x9, ew_result
    str wzr, [x9]
8:
    ADR x9, ew_slots
    ldr x0, [x9]
    str xzr, [x9]
    bl _free
.irp s, ew_nextra, ew_nnew, ew_nbare, ew_ticks, ew_last, ew_need, ew_again
    ADR x9, \s
    str wzr, [x9]
.endr
    ADR x9, ew_lvl
    str xzr, [x9]
    ADR x9, _spawn_env
    str xzr, [x9, #SE_REST]
    LEAVE

; _ew_tick(LVL*, const PL*): once per tick, before anything spawns and before the entities tick
FN _ew_tick
    ENTER
    LDX 9, ew_lvl
    cbz x9, 9f
    cmp x9, x0
    b.ne 9f
    ldr d0, [x1, #PL_POS]
    ldr d1, [x1, #PL_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    asr w9, w9, #4
    asr w10, w10, #4
    ADR x11, ew_center
    stp w9, w10, [x11]
    mov w9, #-1
    str w9, [x11, #8]
    ADR x9, _ew_rest                ; one more out of bed, dead or alive (stats.rs); 0 from lying down on (game.rs try_sleep)
    GOT x11, _bg_sleeping
    ldr w11, [x11]
    ldr w10, [x9]
    adds w10, w10, #1
    b.vs 1f
    cmp w11, #0
    csel w10, w10, wzr, eq
    str w10, [x9]
1:  ADR x19, ew_ticks
    ldr w20, [x19]
    add w20, w20, #1
    str w20, [x19]
    bl Lscan
    bl Lstrays
    bl Lloads
    bl Lanimals
    bl Lpump
    ADR x9, ew_busy
    ldar w9, [x9]
    cbnz w9, 9f
    LDW 9, ew_last
    sub w9, w20, w9
    LDW 10, ew_result
    LDW 11, ew_need
    cmp w10, #0
    mov w12, #CHECKPOINT
    mov w13, #RETRY
    csel w12, w13, w12, ne
    orr w10, w10, w11
    cbz w10, 9f
    cmp w9, w12
    b.lo 9f
    LDX 0, ew_lvl
    mov w1, #0
    bl _ew_save
9:  LEAVE

; _ew_pump(LVL*, w1 cx, w2 cz, w3 0 or 1): in place of _ew_tick for a level without a player (_dim_pump): takes in the entities of all chunks that
; are there, lets go of those whose chunk is gone. w3 not 0: it is seen from that chunk (_dim_look): those around it as if a player stood there, or
; hundreds of chunks would be read in the tick in which he leaves it. No new animals; nothing is saved but with the world
FN _ew_pump
    ENTER
    LDX 9, ew_lvl
    cbz x9, 9f
    cmp x9, x0
    b.ne 9f
    ADR x9, ew_center
    cmp w3, #0
    csetm w10, ne
    stp w1, w2, [x9]
    str w10, [x9, #8]
    bl Lscan
    bl Lstrays
    bl Lloads
    bl Lpump
9:  LEAVE

; _ew_born(LVL*, w1 cx, w2 cz, const NV *list) -> how many appeared, 0 also when the chunk has had them, -1 when it is not in
; the map. The entities a new chunk comes with, from the generator (a list of compounds as in entities/): once in the
; life of the chunk, with the next batch on disk. Main thread, between ticks. The list is not used afterwards.
FN _ew_born
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    LDX 9, ew_lvl
    cbz x9, 8f
    cmp x9, x0
    b.ne 8f
    bl _lvl_chunk
    cbz x0, 8f
    mov w1, w20
    mov w2, w21
    bl Lslot
    cbnz x0, 3f
    bl Lload                        ; what is saved of it comes first, also what the chunk's number says
3:  mov w0, w20
    mov w1, w21
    bl Lregion
    ldr x23, [x1]
    mov x0, #24                     ; its record has the list, also if it has had them
    bl _rt_alloc
    stp w20, w21, [x0, #8]
    ADR x9, _dim_place
    ldr w9, [x9]
    str w9, [x0, #16]
    ADR x9, ew_births
    ldr x10, [x9]
    str x10, [x0]
    str x0, [x9]
    bl Lneed
    mov w0, #0
    tbnz x23, #62, 9f
    mov x0, x19
    mov w1, w20
    mov w2, w21
    mov x3, x22
    bl _entsave_born
    tbnz w0, #31, 9f
    mov w24, w0
    mov w0, w20
    mov w1, w21
    orr x2, x23, #1<<62
    bl Lset
    bl Lneed
    mov w0, w24
    b 9f
8:  mov w0, #-1
9:  LEAVE

; _ew_save(LVL*, w1 wait) -> 0, or -1 when the last write failed (it stays in memory and is tried again). Everything
; that changed becomes one batch, that of every dimension which is loaded, wherever this is called: who went from one to the other is on
; disk once. wait = 0: a worker writes it, _ew_status tells how that went. 1: it is on disk when this returns.
FN _ew_save
    ADR x9, _set_hold               ; the save of one moment has them already, and what came later is not to be in it (saveset.s)
    ldr w9, [x9]
    cmp w9, #2
    ccmp w1, #0, #0, eq
    b.eq 1f
    LDX 9, ew_lvl
    cmp x9, x0
    b.ne 1f
    cbz x9, 1f
    ADR x0, Lsave
    GOT x16, _dim_home
    br x16
1:  mov w0, #0
    ret
.p2align 2
; Lsave(x0 any, w1 wait), the player's level is in place: collect, seal once, then what each has to do for itself
Lsave:
    ENTER
    LDX 19, ew_lvl
    mov w20, w1
    mov x0, x19
    bl Lcollect
    ADR x0, Lcollect
    mov w1, #0
    mov w2, #0
    GOT x16, _dim_each
    blr x16
    bl _entsave_seal
    mov x0, x19
    mov w1, w20
    bl Lsealed
    mov w2, w0
    ADR x0, Lsealed
    mov w1, w20
    GOT x16, _dim_each
    blr x16
    LEAVE
; Lcollect(LVL*) -> 0: what changed in the level in place is queued
.p2align 2
Lcollect:
    ENTER
    LDX 19, ew_lvl
    cbz x19, 8f
    cmp x19, x0
    b.ne 8f
    bl Lstrays
    LDX 21, ew_slots
    LDW 22, ew_nextra
    add w22, w22, #NSLOT
1:  ldr w9, [x21, #SL_FLAGS]
    tbz w9, #0, 2f
    mov x0, x21
    bl Linhabited
2:  add x21, x21, #1<<SL_SHIFT
    subs w22, w22, #1
    b.ne 1b
    mov x0, x19
    bl _entsave_save_all            ; -1: a damaged record, which it has reported
    ADR x21, ew_regions
3:  ldr x21, [x21]
    cbz x21, 5f
    ldr w9, [x21, #RG_DIRTY]
    cbz w9, 3b
    MOV64 x9, 0x3148434d5341434d
    str x9, [x21, #RG_FILE]
    add x0, x21, #RG_FILE
    MOV32 x1, FILE_SIZE-8
    bl _rt_hash64
    MOV32 x9, RG_HASH
    str x0, [x21, x9]
    MOV32 x0, FILE_SIZE
    bl _rt_alloc
    mov x23, x0
    add x1, x21, #RG_FILE
    MOV32 x2, FILE_SIZE
    bl _memcpy
    mov x0, x19
    ldp w1, w2, [x21, #RG_X]
    mov x3, x23
    MOV32 x4, FILE_SIZE
    bl _entsave_put_side
    cbz w0, 4f
    mov x0, x23
    bl _free
    b 3b
4:  str wzr, [x21, #RG_DIRTY]
    b 3b
5:  ADR x9, _ew_batch_fn
    ldr x9, [x9]
    cbz x9, 51f
    mov x0, x19
    blr x9
51: mov x0, x19
    GOT x16, _drg_save                  ; the fight in the End
    blr x16
    ADR x10, ew_need
    str w0, [x10]
8:  mov w0, #0
    LEAVE
; Lsealed(LVL*, w1 wait) -> 0/-1: the batch of the level in place is sealed
.p2align 2
Lsealed:
    ENTER
    mov w20, w1
    LDX 19, ew_lvl
    cbz x19, 8f
    cmp x19, x0
    b.ne 8f
    LDW 24, ew_need
    ADR x0, ew_sealed
    ADR x1, ew_births
    bl Lappend
    LDW 9, ew_ticks
    ADR x10, ew_last
    str w9, [x10]
    cbz w20, 6f
    bl _entsave_write               ; waits for a job that writes
    ADR x9, ew_result
    str w0, [x9]
    orr w24, w0, w24
    cbnz w0, 52f                    ; else a job that is just done with an older batch would take this one's lists out as well
    ADR x1, ew_sealed
    bl Lstrip                       ; and for what that one takes out
52: ADR x9, ew_again
    str wzr, [x9]
    mov w0, w24
    b 9f
6:  ADR x9, ew_again
    mov w10, #1
    str w10, [x9]
    bl Lpump
    ADR x9, ew_busy
    ldar w9, [x9]
    LDW 0, ew_result
    b 9f
8:  mov w0, #0
9:  LEAVE

; _ew_status() -> 1 while a save is under way, else 0, or -1 when the last one failed. Once per frame is fine.
FN _ew_status
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lpump
    ADR x9, ew_busy
    ldar w9, [x9]
    LDW 0, ew_result
    LDW 10, ew_again
    orr w9, w9, w10
    cmp w9, #0
    csinc w2, w0, wzr, eq
    ADR x0, _ew_status
    GOT x16, _dim_each
    blr x16
    ldp x29, x30, [sp], #16
    ret

; _ew_close(LVL*) -> 0, or -1 if the last changes are not on disk: saves and leaves the world. In _sv_leave, before
; _ent_clear: the entities have to be there still. Without an open world it only forgets the fight in the End, which
; is after the last save, also after one that failed: the dragon is then as it is on disk, and so is the fight.
FN _ew_close
    ENTER
    LDX 19, ew_lvl
    mov w20, #0
    cbz x19, 1f
    cmp x19, x0
    b.ne 9f
    mov w1, #1
    bl _ew_save
    mov w20, w0
    bl _entsave_reset
    bl Lclear
1:  GOT x16, _drg_leave
    blr x16
9:  mov w0, w20
    LEAVE

; _ew_here(LVL*, w1 cx, w2 cz) -> w0 1 when the chunk's entities are in the level: its blocks can be there long before.
; 1 for a level whose entities nobody keeps. Leaf
FN _ew_here
    ADR x9, ew_lvl
    ldr x9, [x9]
    cmp x9, x0
    mov w0, #1
    b.ne 9f
    and w9, w1, #(MAP_DIM-1)
    bfi w9, w2, #6, #6
    LDX 14, ew_slots
1:  add x10, x14, w9, uxtw #SL_SHIFT
    ldr w11, [x10, #SL_FLAGS]
    ldp w12, w13, [x10, #SL_X]
    and w0, w11, #SLF_LOADED
    cmp w12, w1
    ccmp w13, w2, #0, eq
    ccmp w0, #0, #4, eq
    b.ne 9f
    mov w0, #0
    ldr w9, [x10, #SL_NEXT]
    cbnz w9, 1b
9:  ret

; _ew_slept(): the player died (gameplay's stats.rs reset_death_timers). Going to bed is seen in _ew_tick.
FN _ew_slept
    ADR x9, _ew_rest
    str wzr, [x9]
    ret

; _ew_nbt_write(NW*), _ew_nbt_read(const NV* player compound): the player's own share, for _sv_nbt_write and _sv_nbt_read.
; Vanilla keeps it in stats/<uuid>.json, as minecraft:time_since_rest.
FN _ew_nbt_write
    CSTR x1, "horizon_asm:time_since_rest"
    LDW 2, _ew_rest
    b _nbtw_int
FN _ew_nbt_read
    stp x29, x30, [sp, #-16-NV_SIZE]!
    mov x29, sp
    mov x1, x0
    add x0, sp, #16
    CSTR x2, "horizon_asm:time_since_rest"
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #16
    bl _nbtr_int
    bic w0, w0, w0, asr #31
    ADR x9, _ew_rest
    str w0, [x9]
1:  ldp x29, x30, [sp], #16+NV_SIZE
    ret
