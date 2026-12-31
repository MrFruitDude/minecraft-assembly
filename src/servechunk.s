; The blocks of the open world for its guests: which chunks each one has, how many go out in a tick, and what changed in
; them. Used by serve.s, on the main thread. Bytes are made by chunkwire.s, connections are servenet.s's.
; Sources in reference/horizon/crates/horizon-client/src/lan: hub.rs (update_view, next_batch, ChunkBatchReceived,
; chunk_pacing_cap), hub/block_changes.rs, chunks.rs (body, entity_tag); horizon-world/src/save.rs client_heightmaps_in.
; Only chunks the host has loaded and lit can be sent. docs/PARITY-serve.md lists what is missing.
.include "blk.inc"
.set SERVE_DEFS_ONLY, 1
.include "../serve.s"

; SC: one guest's chunks
.set SC_CX, 0           ; i32 the middle
.set SC_CZ, 4
.set SC_RAD, 8          ; i32 view distance, -1 = nothing told yet
.set SC_UNACKED, 12     ; batches he has not answered
.set SC_MOST, 16        ; that many may be out
.set SC_STALE, 20       ; of those, sent before he jumped far
.set SC_RATE, 24        ; f32 chunks per tick he asked for
.set SC_QUOTA, 28       ; f32 what he may get now
.set SC_CONN, 32
.set SC_SENT, 40        ; u8[32][32] by z & 31, x & 31: 1 he has it, 2 its light was still being done and comes after it. The view is smaller than that
.set SC_SIZE, 1064
; hub.rs
.set BACKPRESSURE, 256 << 10
.set THROTTLE, 64 << 10
.set JUMP, 4
.set MAXBATCH, 64       ; MAX_CHUNKS_PER_TICK
; ours: ns of a tick for the chunks of all guests together, as this is the thread that draws. One is always sent
.set BUDGET, 3000000

; chunkwire.s CWE
.set CWE_CX, 0
.set CWE_CZ, 4
.set CWE_NSECT, 8
.set CWE_NSTATES, 12
.set CWE_NBIOMES, 16
.set CWE_NHEIGHT, 20
.set CWE_HEIGHTS, 24
.set CWE_STATES, 32
.set CWE_BIOMES, 40
.set CWE_COUNTS, 48
.set CWE_SKY, 56
.set CWE_BLOCK, 64
.set CWE_NBE, 72
.set CWE_BES, 80
.set CWE_BELEN, 88
.set CWE_SIZE, 96
.set WB_LEN, 8
.set WB_SIZE, 32
.set NW_LEN, 8
.set NW_SIZE, 32
; entity.s
.set G_STATES, 0
.set G_NSTATES, 80
; ids.rs play::clientbound
.set C_BLOCK_ENTITY_DATA, 7
.set C_BLOCK_UPDATE, 9
.set C_CHUNK_BATCH_FINISHED, 12
.set C_CHUNK_BATCH_START, 13
.set C_FORGET_LEVEL_CHUNK, 39
.set C_LEVEL_CHUNK_WITH_LIGHT, 47
.set C_LIGHT_UPDATE, 50
.set C_SECTION_BLOCKS_UPDATE, 87
.set C_SET_CHUNK_CACHE_CENTER, 97

.set MAXSECT, 24
.set NSPIRAL, 27*27
.set MAXCHANGE, 65536
.set MAXBET, 128
.set MAXBELOG, 1024     ; in one tick
.set NBETOLD, 1024      ; a power of two
.set NVK_SIZE, 48       ; nbt.s NV_SIZE
.set RD_ROOT, 0
.set RD_NV, NVK_SIZE
.set RD_NI, NVK_SIZE*2
.set NVK_LEN, 28        ; nbt.s NV_KEYLEN, NV_KEY; NI_POS is 0
.set NVK_KEY, 32
; what a state is, one byte each
.set K_FULL, 1          ; not air
.set K_FLUID, 2
.set K_MOTION, 4        ; counts for MOTION_BLOCKING
.set K_NOLEAF, 8        ; and for MOTION_BLOCKING_NO_LEAVES
; SB: working memory while the world is open
.set SB_BIOMES, 0                           ; u16[24*4096]
.set SB_SKY, SB_BIOMES + MAXSECT*8192       ; u8[24][2048]
.set SB_BLOCK, SB_SKY + MAXSECT*2048
.set SB_HEIGHT, SB_BLOCK + MAXSECT*2048     ; u16[3][256]
.set SB_FULL, SB_HEIGHT + 1536              ; u8[2048] of 0xff
.set SB_NONE, SB_FULL + 2048                ; u8[2048] of 0
.set SB_OUT, SB_NONE + 2048
.set OUTCAP, 2 << 20
.set SB_SIZE, SB_OUT + OUTCAP

.zerofill __DATA,__bss,sc_mem,8,3           ; SB*
.zerofill __DATA,__bss,sc_kind,8,3          ; u8* by state
.zerofill __DATA,__bss,sc_was,8,3           ; what was in the hook
.zerofill __DATA,__bss,sc_tags,16,3         ; i32 blocks_motion_in_heightmap, leaves
.zerofill __DATA,__bss,sc_spiral,NSPIRAL*2,3 ; {i8 dx, i8 dz}, near ones first
.zerofill __DATA,__bss,sc_log,8,3           ; CG[MAXCHANGE]
.zerofill __DATA,__bss,sc_nlog,4,2
.zerofill __DATA,__bss,sc_spent,8,3         ; ns of this tick
.zerofill __DATA,__bss,sc_lost,4,2          ; more changes than fit
.zerofill __DATA,__bss,sc_plains,4,2
.zerofill __DATA,__bss,sc_nbiomes,4,2
.zerofill __DATA,__bss,sc_bekeys,MAXBET*8,3  ; by type: what of its data a client is told (sc_rows), or 0
.zerofill __DATA,__bss,sc_tspawner,4,2      ; the type of a trial spawner
.zerofill __DATA,__bss,sc_nbelog,4,2
.zerofill __DATA,__bss,sc_belog,MAXBELOG*16,4 ; {i32[3] position, 0}: block entities whose data may have changed
.zerofill __DATA,__bss,sc_betold,NBETOLD*16,4 ; {i32 x, z, y, hash}: what was last told of one, by its place
.zerofill __DATA,__bss,sc_tag,WB_SIZE,3
.zerofill __DATA,__bss,sc_w,WB_SIZE,3
.zerofill __DATA,__bss,sc_bes,WB_SIZE,3
.zerofill __DATA,__bss,sc_nw,NW_SIZE,3
; CG: a changed block as one sortable number: section x, z, y, then the cell
.text
.macro PUSH
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POP
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
.endm
.macro SPLIT sky=x10, block=x11                         ; 32 cells of light at x9. v7 = 15, counts w14
    ld2 {v0.16b, v1.16b}, [x9], #32     ; even and odd cells: the even one is the low half
    ushr v2.16b, v0.16b, #4
    bic v3.16b, v1.16b, v7.16b
    orr v2.16b, v2.16b, v3.16b
    and v3.16b, v0.16b, v7.16b
    shl v4.16b, v1.16b, #4
    orr v3.16b, v3.16b, v4.16b
    st1 {v2.16b}, [\sky], #16
    st1 {v3.16b}, [\block], #16
    subs w14, w14, #1
.endm
.macro W f
    ADR x0, sc_w
    bl _nw_\f
.endm
.macro PKT id
    mov w0, #\id
    bl pkt
.endm
pkt:
    PUSH
    str w0, [sp, #-16]!
    ADR x0, sc_w
    bl _nw_reset
    ldr w1, [sp], #16
    W varint
    POP
send: ; w0 connection
    ADR x9, sc_w
    ldp x1, x2, [x9]
    b _sn_send

; _sc_open(): tables, and the hook that hears of changed blocks. After _pack_open
FN _sc_open
    ENTER 16
    mov x0, #1
    MOV32 x1, SB_SIZE
    bl _calloc
    ADR x9, sc_mem
    str x0, [x9]
    MOV32 x9, SB_FULL
    add x0, x0, x9
    mov w1, #0xff
    mov x2, #2048
    bl _memset
    mov x0, #MAXCHANGE*8
    bl _malloc
    ADR x9, sc_log
    str x0, [x9]
    ADR x9, sc_nlog
    str wzr, [x9]
    ADR x9, sc_lost
    str wzr, [x9]
    ; states
    ADR x19, _ent_g
    ldr w20, [x19, #G_NSTATES]
    ldr x21, [x19, #G_STATES]
    mov w0, w20
    bl _malloc
    ADR x9, sc_kind
    str x0, [x9]
    mov x22, x0
    mov w0, #0
    CSTR x1, "minecraft:blocks_motion_in_heightmap"
    bl _tag_find
    mov w23, w0
    mov w0, #0
    CSTR x1, "minecraft:leaves"
    bl _tag_find
    mov w24, w0
1:  ldr w9, [x21, #ST_FLAGS]
    mov w25, #0
    tst w9, #SF_AIR
    b.ne 3f
    mov w25, #K_FULL
    ldrb w9, [x21, #ST_FLUID]
    cbz w9, 2f
    mov w25, #(K_FULL | K_FLUID | K_MOTION)
2:  mov w0, w23
    ldrh w1, [x21, #ST_BLOCK]
    bl _tag_has
    orr w25, w25, w0, lsl #2            ; K_MOTION
    tbz w25, #2, 3f
    mov w0, w24
    ldrh w1, [x21, #ST_BLOCK]
    bl _tag_has
    eor w0, w0, #1
    orr w25, w25, w0, lsl #3            ; K_NOLEAF
3:  strb w25, [x22], #1
    add x21, x21, #ST_SIZE
    subs w20, w20, #1
    b.ne 1b
    CSTR x0, "minecraft:worldgen/biome"
    CSTR x1, "minecraft:plains"
    bl _reg_find
    ADR x9, sc_plains
    cmp w0, #0
    csel w0, w0, wzr, ge
    str w0, [x9]
    mov w20, #0
31: CSTR x0, "minecraft:worldgen/biome"
    mov w1, w20
    bl _reg_name
    cbz x0, 32f
    add w20, w20, #1
    b 31b
32: ADR x9, sc_nbiomes
    str w20, [x9]
    ADR x19, sc_rows                    ; chunks.rs entity_tag, type by type
33: ldrb w9, [x19]
    cbz w9, 35f
    CSTR x0, "minecraft:block_entity_type"
    mov x1, x19
    bl _reg_find
    mov w20, w0
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    cmp w20, #MAXBET
    b.hs 34f
    ADR x9, sc_bekeys
    str x19, [x9, w20, uxtw #3]
34: ldrb w9, [x19]                      ; past its names, to the empty one
    cbz w9, 36f
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 34b
36: add x19, x19, #1
    b 33b
35: CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:trial_spawner"
    bl _reg_find
    ADR x9, sc_tspawner
    str w0, [x9]
    ADR x0, sc_betold
    mov x1, #NBETOLD*16
    bl _bzero
    ADR x9, sc_nbelog
    str wzr, [x9]
    ; the spiral: by distance, in rows where that is the same
    ADR x19, sc_spiral
    mov w20, #0                         ; distance squared
5:  mov w21, #-13                       ; dz
6:  mov w22, #-13
7:  mul w9, w21, w21
    madd w9, w22, w22, w9
    cmp w9, w20
    b.ne 8f
    strb w22, [x19], #1
    strb w21, [x19], #1
8:  add w22, w22, #1
    cmp w22, #13
    b.le 7b
    add w21, w21, #1
    cmp w21, #13
    b.le 6b
    add w20, w20, #1
    cmp w20, #338
    b.ls 5b
    ADR x9, _lvl_hooks
    ldr x10, [x9, #72]
    ADR x11, sc_was
    str x10, [x11]
    ADR x10, changed
    str x10, [x9, #72]
    ADR x9, _lvl_data_fn
    ADR x10, data_changed
    str x10, [x9]
    ADR x9, _stream_lit_fn
    ADR x10, _sc_lit
    str x10, [x9]
    LEAVE

; _sc_close(): after the last _sc_free
FN _sc_close
    ENTER
    ADR x9, sc_was
    ldr x10, [x9]
    str xzr, [x9]
    ADR x9, _lvl_hooks
    str x10, [x9, #72]
    ADR x9, _lvl_data_fn
    str xzr, [x9]
    ADR x9, _stream_lit_fn
    str xzr, [x9]
.irp v, sc_mem, sc_kind, sc_log
    ADR x19, \v
    ldr x0, [x19]
    str xzr, [x19]
    bl _free
.endr
    LEAVE

; changed(LVL*, x, y, z, old, new, flags): _lvl_hooks slot 9
changed:
    ADR x9, sc_nlog
    ldr w10, [x9]
    mov w11, #MAXCHANGE
    cmp w10, w11
    b.hs 8f
    add w11, w10, #1
    str w11, [x9]
    ; x section << 42 | z section << 20 | y section + 128 << 12 | cell
    asr w11, w1, #4
    asr w12, w3, #4
    asr w13, w2, #4
    and x11, x11, #0x3fffff
    and x12, x12, #0x3fffff
    add w13, w13, #128
    and w14, w1, #15
    lsl w14, w14, #8
    bfi w14, w3, #4, #4
    bfi w14, w2, #0, #4
    bfi w14, w13, #12, #8
    orr x14, x14, x12, lsl #20
    orr x14, x14, x11, lsl #42
    ADR x9, sc_log
    ldr x9, [x9]
    str x14, [x9, w10, uxtw #3]
1:  ADR x9, sc_was
    ldr x9, [x9]
    cbz x9, 2f
    br x9
2:  ret
8:  ADR x9, sc_lost
    mov w10, #1
    str w10, [x9]
    b 1b

; data_changed(BE*): _lvl_data_fn, any block entity that has to be saved. Only for those a client is told of it goes on
data_changed:
    ldr w9, [x0, #BE_TYPE]
    cmp w9, #MAXBET
    b.hs 9f
    ADR x10, sc_bekeys
    ldr x10, [x10, w9, uxtw #3]
    cbz x10, 9f
    PUSH
    str x0, [sp, #-16]!
    bl _pthread_main_np                 ; a structure being built elsewhere is not in the world yet
    cbz w0, 8f
    ldr x0, [sp]
    ADR x9, sc_nbelog
    ldr w10, [x9]
    ldr x11, [x0, #BE_POS]
    ldr w12, [x0, #BE_POS + 8]
    ADR x13, sc_belog
    add x13, x13, x10, lsl #4
    cbz w10, 1f
    ldr x14, [x13, #-16]                ; the same one again
    ldr w15, [x13, #-8]
    cmp x14, x11
    ccmp w15, w12, #0, eq
    b.eq 8f
1:  cmp w10, #MAXBELOG
    b.hs 7f
    str x11, [x13]
    str w12, [x13, #8]
    add w10, w10, #1
    str w10, [x9]
8:  POP
7:  ADR x9, sc_lost
    mov w10, #1
    str w10, [x9]
    b 8b
9:  ret

; _sc_new() -> SC*
FN _sc_new
    PUSH
    mov x0, #1
    mov x1, #SC_SIZE
    bl _calloc
    mov w9, #-1
    mov w10, #0
    mov w11, #1
    stp w9, w10, [x0, #SC_RAD]
    str w11, [x0, #SC_MOST]
    fmov s0, #9.0                       ; CHUNK_INITIAL_PER_TICK
    str s0, [x0, #SC_RATE]
    POP
; _sc_free(SC* or 0)
FN _sc_free
    b _free

; tracked(w1 cx, w2 cz, w3 radius, w4 x, w5 z) -> flags lo: x, z is in the view. ChunkTrackingView. Leaf, uses w9, w10
tracked:
    subs w9, w4, w1
    cneg w9, w9, mi
    subs w10, w5, w2
    cneg w10, w10, mi
    subs w9, w9, #2
    csel w9, w9, wzr, pl
    subs w10, w10, #2
    csel w10, w10, wzr, pl
    mul w9, w9, w9
    madd w9, w10, w10, w9
    mul w10, w3, w3
    cmp w9, w10
    ret

; _sc_has(SC*, w1 cx, w2 cz) -> not 0: he has been sent it
FN _sc_has
    ldp w9, w10, [x0]
    sub w9, w1, w9
    sub w10, w2, w10
    add w9, w9, #16
    add w10, w10, #16
    orr w9, w9, w10
    cmp w9, #32
    b.hs 1f
    and w9, w1, #31
    bfi w9, w2, #5, #5
    add x0, x0, #SC_SENT
    ldrb w0, [x0, w9, uxtw]
    ret
1:  mov w0, #0
    ret

; _sc_view(SC*, w1 cx, w2 cz, w3 radius at most 12, w4 connection): where he is now. hub.rs update_view
FN _sc_view
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    str w4, [x19, #SC_CONN]
    ldp w23, w24, [x19]
    ldr w25, [x19, #SC_RAD]
    cmp w20, w23
    ccmp w21, w24, #0, eq
    ccmp w22, w25, #0, eq
    b.eq 9f
    ; what he no longer sees
    mov w26, #0
1:  add x27, x19, #SC_SENT
    ldrb w9, [x27, w26, uxtw]
    cbz w9, 2f
    ; its place: the one with these low bits around the old middle
    sub w9, w23, #16
    sub w10, w26, w9
    and w10, w10, #31
    add w4, w9, w10
    sub w9, w24, #16
    lsr w10, w26, #5
    sub w10, w10, w9
    and w10, w10, #31
    add w5, w9, w10
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl tracked
    b.lo 2f
    strb wzr, [x27, w26, uxtw]
    str w4, [sp, #-16]!
    str w5, [sp, #4]
    ; the order below keeps the middle first, as update_view has it
    bl tell_middle
    PKT C_FORGET_LEVEL_CHUNK
    mov x1, sp
    W chunkpos
    ldr w0, [x19, #SC_CONN]
    bl send
    add sp, sp, #16
2:  add w26, w26, #1
    cmp w26, #1024
    b.lo 1b
    bl tell_middle
    cmp w25, #0
    b.lt 3f
    subs w9, w20, w23
    cneg w9, w9, mi
    subs w10, w21, w24
    cneg w10, w10, mi
    cmp w9, w10
    csel w9, w9, w10, hi
    cmp w9, #JUMP
    b.ls 3f
    mov w9, #1                          ; far away: from the start, slowly
    str w9, [x19, #SC_MOST]
    ldp s0, s1, [x19, #SC_RATE]
    fmov s2, #9.0
    fminnm s0, s0, s2
    fminnm s1, s1, s2
    stp s0, s1, [x19, #SC_RATE]
    ldr w9, [x19, #SC_UNACKED]
    str w9, [x19, #SC_STALE]
3:  str w22, [x19, #SC_RAD]
9:  LEAVE
tell_middle: ; w20, w21, unless he knows it
    ldp w9, w10, [x19]
    ldr w11, [x19, #SC_RAD]
    cmp w9, w20
    ccmp w10, w21, #0, eq
    b.ne 1f
    tbz w11, #31, 2f
1:  PUSH
    stp w20, w21, [x19]
    str w22, [x19, #SC_RAD]
    PKT C_SET_CHUNK_CACHE_CENTER
    mov w1, w20
    W varint
    mov w1, w21
    W varint
    ldr w0, [x19, #SC_CONN]
    bl send
    POP
2:  ret

; _sc_ack(SC*, s0 chunks per tick): ChunkBatchReceived
FN _sc_ack
    ENTER
    mov x19, x0
    fmov s8, s0
    ldr w9, [x19, #SC_UNACKED]
    subs w9, w9, #1
    csel w9, w9, wzr, pl
    str w9, [x19, #SC_UNACKED]
    ldr w10, [x19, #SC_STALE]
    cbz w10, 1f
    sub w10, w10, #1
    str w10, [x19, #SC_STALE]
    b 8f
1:  ADR x9, Lleast
    ldr s1, [x9]
    fcmp s8, s8
    fcsel s8, s1, s8, vs
    fmaxnm s8, s8, s1
    mov w9, #MAXBATCH
    scvtf s2, w9
    fminnm s8, s8, s2
    ldr w0, [x19, #SC_CONN]
    bl _sn_pending
    ldr s0, [x19, #SC_RATE]
    ldr w10, [x19, #SC_MOST]
    mov w9, #THROTTLE
    cmp x0, x9
    b.lo 2f
    fmov s1, #0.5
    fmov s2, #4.0
    fmul s0, s0, s1
    fmaxnm s0, s0, s2
    sub w10, w10, #1
    cmp w10, #1
    csinc w10, w10, wzr, ge
    b 3f
2:  fadd s0, s0, s0
    fmov s2, #9.0
    fmaxnm s0, s0, s2
    add w10, w10, #1
    mov w9, #10
    cmp w10, w9
    csel w10, w10, w9, lo
3:  fminnm s0, s8, s0
    str s0, [x19, #SC_RATE]
    str w10, [x19, #SC_MOST]
8:  ldr w9, [x19, #SC_UNACKED]
    cbnz w9, 9f
    fmov s0, #1.0
    str s0, [x19, #SC_QUOTA]
9:  LEAVE
.section __TEXT,__const
.p2align 2
Lleast: .float 0.01
.text

; _sc_tick(SC*, w1 connection, w2 ticks since he was placed): the next batch
FN _sc_tick
    ENTER 16
    mov x19, x0
    str w1, [x19, #SC_CONN]
    cmp w2, #2                          ; none in the first two ticks: the order a client is used to
    b.ls 9f
    ldp w9, w10, [x19, #SC_UNACKED]
    cmp w9, w10
    b.hs 9f
    mov w0, w1
    bl _sn_pending
    mov w20, #MAXBATCH
    cmp x0, #BACKPRESSURE
    b.hs 9f
    cmp x0, #THROTTLE
    b.lo 1f
    ldr w9, [x19, #SC_UNACKED]
    cbnz w9, 9f
    mov w20, #4                         ; CHUNK_THROTTLE_BATCH
1:  ldp s0, s1, [x19, #SC_RATE]
    fadd s1, s1, s0
    fmov s2, #1.0
    fmaxnm s0, s0, s2
    fminnm s1, s1, s0
    str s1, [x19, #SC_QUOTA]
    fcmp s1, s2
    b.lt 9f
    fcvtzu w9, s1
    cmp w9, w20
    csel w20, w9, w20, lo
    bl now
    ADR x9, sc_spent
    ldr x9, [x9]
    sub x28, x0, x9
    mov w21, #0                         ; sent
    ADR x22, sc_spiral
    mov w23, #NSPIRAL
2:  ldrsb w4, [x22], #1
    ldrsb w5, [x22], #1
    ldp w1, w2, [x19]
    add w4, w4, w1
    add w5, w5, w2
    ldr w3, [x19, #SC_RAD]
    bl tracked
    b.hs 3f
    and w24, w4, #31
    bfi w24, w5, #5, #5
    add x25, x19, #SC_SENT
    ldrb w9, [x25, w24, uxtw]
    cbnz w9, 3f
    mov w0, w4
    mov w1, w5
    bl _world_get_chunk
    cbz x0, 3f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.ne 3f
    mov x26, x0
    bl light_waits
    add w9, w0, #1
    strb w9, [x25, w24, uxtw]
    cbnz w21, 21f
    PKT C_CHUNK_BATCH_START
    ldr w0, [x19, #SC_CONN]
    bl send
21: mov x0, x26
    bl encode
    cbz x0, 3f
    mov x2, x1
    mov x1, x0
    ldr w0, [x19, #SC_CONN]
    bl _sn_send
    add w21, w21, #1
    bl now
    sub x9, x0, x28
    ADR x10, sc_spent
    str x9, [x10]
    MOV32 x10, BUDGET
    cmp x9, x10
    b.hs 4f
    cmp w21, w20
    b.lo 3f
    b 4f
3:  subs w23, w23, #1
    b.ne 2b
    cbz w21, 9f
4:  PKT C_CHUNK_BATCH_FINISHED
    mov w1, w21
    W varint
    ldr w0, [x19, #SC_CONN]
    bl send
    ldr w9, [x19, #SC_UNACKED]
    add w9, w9, #1
    str w9, [x19, #SC_UNACKED]
    ldr s0, [x19, #SC_QUOTA]
    ucvtf s1, w21
    fsub s0, s0, s1
    str s0, [x19, #SC_QUOTA]
9:  LEAVE

now: ; -> x0 ns
    mov w0, #8                          ; CLOCK_UPTIME_RAW
    b _clock_gettime_nsec_np

; encode(chunk*) -> x0 a packet with its id, x1 bytes. 0 = does not fit, which cannot be
.set EN_CWE, 0
.set EN_HT, EN_CWE + CWE_SIZE           ; {u64 type, u16*}[3]
.set EN_STATES, EN_HT + 48              ; const u16*[MAXSECT]
.set EN_BIO, EN_STATES + MAXSECT*8
.set EN_COUNTS, EN_BIO + MAXSECT*8      ; {i16, i16}[MAXSECT]
.set EN_SKY, EN_COUNTS + MAXSECT*4
.set EN_BLK, EN_SKY + (MAXSECT + 2)*8
.set EN_OCC, EN_BLK + (MAXSECT + 2)*8   ; u32 the sections around with something in them
.set EN_LSIZE, EN_OCC + 16
FN _sc_encode                           ; for the test
encode:
    ENTER EN_LSIZE
    mov x19, x0
    ADR x9, sc_mem
    ldr x20, [x9]
    ldr x21, [x19, #CH_LVL]
    ldr w22, [x21, #LVL_HEIGHT]
    lsr w22, w22, #4                    ; sections
    mov x0, sp
    mov x1, #EN_LSIZE
    bl _bzero
    ldr x9, [x19, #CH_X]
    str x9, [sp, #EN_CWE + CWE_CX]
    ADR x9, _ent_g
    ldr w9, [x9, #G_NSTATES]
    stp w22, w9, [sp, #EN_CWE + CWE_NSECT]
    ADR x9, sc_nbiomes
    ldr w0, [x9]
    mov w9, #3
    stp w0, w9, [sp, #EN_CWE + CWE_NBIOMES]
    bl biomes
    ; pointers to the sections, and what is in them
    ADR x9, sc_kind
    ldr x23, [x9]
    add x24, x19, #CH_BLOCKS
    add x25, sp, #EN_STATES
    add x26, sp, #EN_BIO
    add x27, sp, #EN_COUNTS
    mov x28, x20                        ; SB_BIOMES
    mov w12, w22
1:  str x24, [x25], #8
    str x28, [x26], #8
    add x28, x28, #8192
    mov w9, #0
    mov w10, #0
    mov w11, #4096
2:  ldrh w13, [x24], #2
    ldrb w13, [x23, x13]
    and w14, w13, #K_FULL
    add w9, w9, w14
    ubfx w14, w13, #1, #1
    add w10, w10, w14
    subs w11, w11, #1
    b.ne 2b
    strh w9, [x27], #2
    strh w10, [x27], #2
    subs w12, w12, #1
    b.ne 1b
    bl heights
    bl light
    bl entities
    ADR x9, sc_bes
    ldp x10, x11, [x9]
    str w0, [sp, #EN_CWE + CWE_NBE]
    stp x10, x11, [sp, #EN_CWE + CWE_BES]
    add x9, sp, #EN_HT
    add x10, sp, #EN_STATES
    stp x9, x10, [sp, #EN_CWE + CWE_HEIGHTS]
    add x9, sp, #EN_BIO
    add x10, sp, #EN_COUNTS
    stp x9, x10, [sp, #EN_CWE + CWE_BIOMES]
    MOV32 x9, SB_OUT
    add x23, x20, x9
    mov w9, #C_LEVEL_CHUNK_WITH_LIGHT
    strb w9, [x23]
    mov x0, sp
    add x1, x23, #1
    MOV32 x2, OUTCAP - 1
    bl _cw_enc_chunk
    add x1, x0, #1
    cmp x0, #0
    csel x0, x23, xzr, gt
    LEAVE
; biomes(x19 chunk, x20 SB, w22 sections)
biomes:
    ENTER
    lsl w23, w22, #12                   ; cells
    ldr x9, [x19, #CH_BIOMES]
    cbnz x9, 1f
    ldp w0, w1, [x19]
    mov x2, x20
    bl _gen_biomes
    cbnz w0, 9f
1:  ldr x9, [x19, #CH_LVL]
    ldr w24, [x9, #LVL_MINY]
    mov w25, #0
    ADR x9, sc_plains
    ldr w26, [x9]
2:  ldr x9, [x19, #CH_BIOMES]
    mov w0, #-1
    cbz x9, 3f
    mov x0, x19
    and w1, w25, #15
    add w2, w24, w25, lsr #8
    ubfx w3, w25, #4, #4
    bl _save_biome
3:  tbz w0, #31, 4f
    add x9, x19, #CH_BIOME              ; biome + 10, or one of our older terrain
    and w10, w25, #255
    ldrb w0, [x9, w10, uxtw]
    subs w0, w0, #10
    csel w0, w0, w26, pl
4:  strh w0, [x20, w25, uxtw #1]
    add w25, w25, #1
    cmp w25, w23
    b.lo 2b
9:  LEAVE
; heights(x19, x20, x23 kinds): the three a client is sent, counted from the bottom. save.rs client_heightmaps_in
; Its caller's stack: x9 = EN_HT there
heights:
    ldr x9, [x19, #CH_LVL]
    ldr w9, [x9, #LVL_MINY]
    ldr w10, [x19, #CH_MAXY]
    sub w10, w10, w9                    ; layers to look at
    MOV32 x11, SB_HEIGHT
    add x11, x20, x11
    add x12, sp, #EN_HT
    mov x13, #1                         ; WORLD_SURFACE, MOTION_BLOCKING, MOTION_BLOCKING_NO_LEAVES
    stp x13, x11, [x12]
    mov x13, #4
    add x14, x11, #512
    stp x13, x14, [x12, #16]
    mov x13, #5
    add x14, x11, #1024
    stp x13, x14, [x12, #32]
    mov w12, #0                         ; column
1:  add x13, x19, #CH_BLOCKS
    add x13, x13, w12, uxtw #1
    add x13, x13, x10, lsl #9           ; the cell above the highest
    mov w14, w10
    mov w15, #0                         ; found
    strh wzr, [x11]
    strh wzr, [x11, #512]
    strh wzr, [x11, #1024]
2:  cbz w14, 6f
    sub x13, x13, #512
    ldrh w16, [x13]
    ldrb w16, [x23, x16]
    bic w16, w16, w15
    tbz w16, #0, 3f
    strh w14, [x11]
3:  tbz w16, #2, 4f
    strh w14, [x11, #512]
4:  tbz w16, #3, 5f
    strh w14, [x11, #1024]
5:  orr w15, w15, w16
    sub w14, w14, #1
    mov w17, #(K_FULL | K_MOTION | K_NOLEAF)
    bics wzr, w17, w15
    b.ne 2b
6:  add x11, x11, #2
    add w12, w12, #1
    cmp w12, #256
    b.lo 1b
    ret
; light(x19, x20, w22): the layers next to a section with something in it. chunks.rs around
light:
    PUSH
    add x25, x29, #16                   ; the caller's stack
    ; the sections around that are not all air
    mov w26, #0
    mov w27, #-1
1:  mov w28, #-1
2:  ldp w0, w1, [x19]
    add w0, w0, w27
    add w1, w1, w28
    bl _world_get_chunk
    cbz x0, 3f
    bl occupied
    orr w26, w26, w0
3:  add w28, w28, #1
    cmp w28, #1
    b.le 2b
    add w27, w27, #1
    cmp w27, #1
    b.le 1b
    ; bit i + 1 = layer i of -1..n: itself, below and above
    ubfiz x9, x26, #1, #32
    orr x10, x9, x9, lsl #1
    orr x26, x10, x9, lsr #1
    ; split into nibbles
    add x9, x19, #CH_BLOCKS
    MOV32 x10, CH_LIGHT - CH_BLOCKS
    add x9, x9, x10
    MOV32 x10, SB_SKY
    add x10, x20, x10
    MOV32 x11, SB_BLOCK
    add x11, x20, x11
    mov x12, x10
    mov x13, x11
    lsl w14, w22, #7                    ; 32 cells each time
    movi v7.16b, #15
4:  SPLIT x12, x13
    b.ne 4b
    ; the pointers
    add x12, x25, #EN_SKY
    add x13, x25, #EN_BLK
    MOV32 x14, SB_NONE
    add x14, x20, x14
    MOV32 x15, SB_FULL
    add x15, x20, x15
    tbz x26, #0, 5f
    str x14, [x12]
    str x14, [x13]
5:  mov w16, #1
6:  lsr x17, x26, x16
    tbz x17, #0, 7f
    str x10, [x12, w16, uxtw #3]
    str x11, [x13, w16, uxtw #3]
7:  add x10, x10, #2048
    add x11, x11, #2048
    add w16, w16, #1
    cmp w16, w22
    b.ls 6b
    lsr x17, x26, x16
    tbz x17, #0, 8f
    str x15, [x12, w16, uxtw #3]
    str x14, [x13, w16, uxtw #3]
8:  ldr x9, [x19, #CH_LVL]
    ldr w9, [x9, #LVL_FLAGS]
    tst w9, #1                          ; no skylight here
    csel x12, x12, xzr, ne
    stp x12, x13, [x25, #EN_CWE + CWE_SKY]
    POP
; occupied(chunk*) -> w0 bits of the sections that are not only air. Leaf
occupied:
    ADR x9, sc_kind
    ldr x9, [x9]
    ldr x1, [x0, #CH_LVL]
    ldr w10, [x1, #LVL_MINY]
    ldr w1, [x0, #CH_MAXY]
    sub w1, w1, w10                     ; layers with something
    add x2, x0, #CH_BLOCKS
    mov w0, #0
    mov w3, #0
1:  cmp w1, w3, lsl #4
    b.le 9f
    mov x4, x2
    mov w5, #4096/32
2:  ldp q0, q1, [x4], #32
    ldp q2, q3, [x4], #32
    orr v4.16b, v0.16b, v1.16b
    orr v5.16b, v2.16b, v3.16b
    orr v4.16b, v4.16b, v5.16b
    umaxv s4, v4.4s
    fmov w6, s4
    cbnz w6, 4f
3:  subs w5, w5, #1
    b.ne 2b
    b 6f
4:  sub x6, x4, #64                     ; another kind of air is state not 0
    mov w7, #32
5:  ldrh w8, [x6], #2
    ldrb w8, [x9, x8]
    tbnz w8, #0, 51f
    subs w7, w7, #1
    b.ne 5b
    b 3b
51: mov w8, #1
    lsl w8, w8, w3
    orr w0, w0, w8
6:  add x2, x2, #8192
    add w3, w3, #1
    b 1b
9:  ret
; entities(x19) -> w0 how many, their bytes in sc_bes
entities:
    ENTER
    ADR x0, sc_bes
    bl _nw_reset
    mov w22, #0
    ldr x20, [x19, #CH_BE]
1:  cbz x20, 9f
    ldr w9, [x20, #BE_POS]
    ldr w10, [x20, #BE_POS + 8]
    and w1, w9, #15
    lsl w1, w1, #4
    bfxil w1, w10, #0, #4
    ADR x0, sc_bes
    bl _nw_u8
    ldr w1, [x20, #BE_POS + 4]
    ADR x0, sc_bes
    bl _nw_u16
    ldr w1, [x20, #BE_TYPE]
    ADR x0, sc_bes
    bl _nw_varint
    ADR x0, sc_bes
    mov x1, x20
    bl tag
    add w22, w22, #1
    ldr x20, [x20, #BE_NEXT]
    b 1b
9:  mov w0, w22
    LEAVE
; tag(WB*, BE*): in a chunk: its data, or nothing. An empty compound is left out there
tag:
    ENTER
    mov x19, x0
    mov x0, x1
    bl reduced
    cmp w0, #2
    b.eq 1f
    mov x0, x19
    mov w1, #0
    bl _nw_u8
    LEAVE
1:  ADR x9, sc_tag
    ldp x1, x2, [x9]
    mov x0, x19
    bl _nw_bytes
    LEAVE

; reduced(BE*) -> w0 0 = a client is told nothing, 1 = an empty compound, 2 = more; the compound in sc_tag; w1 a hash of it
; chunks.rs entity_tag: BlockEntity.getUpdateTag of every type, made from the saved form by its first names
reduced:
    ENTER NVK_SIZE*2 + 32
    mov x19, x0
    mov w0, #0
    ldr w9, [x19, #BE_TYPE]
    cmp w9, #MAXBET
    b.hs 9f
    ADR x10, sc_bekeys
    ldr x20, [x10, w9, uxtw #3]
    cbz x20, 9f
    ADR x0, sc_tag
    bl _nw_reset
    ADR x0, sc_tag
    mov w1, #10
    bl _nw_u8
    mov w24, #0                         ; entries
    MOV32 w25, 0x811c9dc5               ; FNV-1a
    ADR x21, sc_nw
    str xzr, [x21, #NW_LEN]
    mov x0, x19
    mov x1, x21
    CSTR x2, ""
    bl _be_write
    mov w26, #1                         ; a trial spawner's countdown is told while it is active
    ldr w9, [x19, #BE_TYPE]
    ADR x10, sc_tspawner
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1f
    ldp w1, w2, [x19, #BE_POS]
    ldr w3, [x19, #BE_POS + 8]
    ldr x0, [x19, #BE_LEVEL]
    bl _lvl_get
    mov w23, w0
    ADR x28, _bx                        ; blk.inc
    GP w23, trial_spawner_state
    cmp w0, #2                          ; trial.s TS_ACTIVE
    cset w26, eq
    neg w26, w26                        ; -1 yes and not seen yet, 0 no, 1 seen or not one
1:  ldp x1, x2, [x21]
    add x0, sp, #RD_ROOT
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #RD_NI
    add x1, sp, #RD_ROOT
    bl _nbtr_iter
2:  ldr x22, [sp, #RD_NI]               ; an entry starts here and ends where the next one does
    add x0, sp, #RD_NI
    add x1, sp, #RD_NV
    bl _nbtr_next
    cbz w0, 6f
    bl told
    cbz w0, 2b
    mov w23, w0
    ADR x0, sc_tag
    mov x1, x22
    ldr x2, [sp, #RD_NI]
    sub x2, x2, x22
    bl _nw_bytes
    add w24, w24, #1
    cmp w23, #2                         ; counts down by itself: no news
    b.eq 2b
    ldr x10, [sp, #RD_NI]
    MOV32 w11, 0x01000193
3:  ldrb w9, [x22], #1
    eor w25, w25, w9
    mul w25, w25, w11
    cmp x22, x10
    b.lo 3b
    b 2b
6:  tbz w26, #31, 8f                    ; active and at 0, which is not saved: told all the same
    ADR x0, sc_tag
    ADR x1, sc_next
    mov x2, #sc_next_n
    bl _nw_bytes
    add w24, w24, #1
8:  ADR x0, sc_tag
    mov w1, #0
    bl _nw_u8
    mov w1, w25
    mov w0, #2
    cbnz w24, 9f
    mov w0, #1
    ldrb w9, [x20]                      ; '?': without anything to say there is no tag at all
    cmp w9, #'?'
    csel w0, wzr, w0, eq
9:  LEAVE
; told: is the entry at RD_NV of the caller's one for the client? x20 its type's names -> w0 0 no, 1 yes, 2 yes but it changes
; all the time
told:
    ldr w9, [sp, #RD_NV + NVK_LEN]
    ldr x10, [sp, #RD_NV + NVK_KEY]
    mov x11, x20
    ldrb w12, [x11], #2                 ; '+' these, '?' these if any, '-' all but these; the names from the next string on
    mov w15, #0                         ; the first place and name of a block entity are never told
    cmp w12, #'-'
    b.ne 1f
    ADR x13, sc_never
    mov w15, #1
    b 2f
1:  mov x13, x11
    mov x11, #0
2:  ldrb w14, [x13]
    cbz w14, 6f
    mov x16, #0                         ; the same name?
3:  ldrb w14, [x13, x16]
    cbz w14, 4f
    cmp w16, w9
    b.hs 5f
    ldrb w17, [x10, x16]
    cmp w14, w17
    b.ne 5f
    add x16, x16, #1
    b 3b
4:  cmp w16, w9
    b.eq 7f
5:  ldrb w14, [x13], #1                 ; to the next one
    cbnz w14, 5b
    b 2b
6:  cbz x11, 8f                         ; '-': then the type's own list
    mov x13, x11
    mov x11, #0
    b 2b
7:  eor w15, w15, #1                    ; found
8:  mov w0, w15
    cbz w0, 9f
    cmp w9, #5                          ; a spawner's Delay
    b.ne 81f
    ldr w14, [x10]
    MOV32 w17, 0x616c6544               ; "Dela"
    cmp w14, w17
    b.ne 81f
    mov w0, #2
    ret
81: cmp w9, #18                         ; next_mob_spawns_at
    b.ne 9f
    ldr x14, [x10]
    ADR x17, sc_next
    ldur x17, [x17, #3]                 ; "next_mob"
    cmp x14, x17
    b.ne 9f
    cmp w26, #0
    csel w0, wzr, w0, eq
    mov w26, #1
9:  ret
.section __TEXT,__const
sc_next: .byte 4, 0, 18                 ; a long
    .ascii "next_mob_spawns_at"
    .quad 0
.set sc_next_n, . - sc_next
sc_never: .asciz "id", "x", "y", "z", "keepPacked", "components", ""   ; saveCustomOnly
sc_rows: ; the type, how, names
.macro ROW type, how, names:vararg
    .asciz "minecraft:\type", "\how"
.ifnb \names
    .asciz \names
.endif
    .byte 0
.endm
    ROW sign, "-"
    ROW hanging_sign, "-"
    ROW mob_spawner, "-", "SpawnPotentials"
    ROW brushable_block, "+", "hit_direction", "item"
    ROW structure_block, "-"
    ROW jigsaw, "-"
    ROW test_block, "-"
    ROW test_instance_block, "-"
    ROW shelf, "+", "Items", "align_items_to_bottom"
    ROW banner, "+", "patterns", "CustomName", "components"
    ROW vault, "+", "shared_data"
    ROW trial_spawner, "?", "next_mob_spawns_at", "spawn_data"
    ROW skull, "+", "profile", "note_block_sound", "custom_name"
    ROW beacon, "+", "primary_effect", "secondary_effect", "Levels"
    ROW end_gateway, "+", "Age", "exit_portal", "ExactTeleport"
    ROW creaking_heart, "+", "creaking"
    ROW conduit, "+", "Target"
    ROW campfire, "+", "Items"
    ROW decorated_pot, "?", "sherds", "LootTable", "LootTableSeed", "item"
    .byte 0
.text
.p2align 2

; tell_data(BE*, w1 0 = only if it is not what was told last): to all who have its chunk w25, w26
tell_data:
    ENTER
    mov x19, x0
    mov w20, w1
    bl reduced
    cbz w0, 9f
    ldp w9, w10, [x19, #BE_POS]
    ldr w11, [x19, #BE_POS + 8]
    MOV32 w12, 0x9e3779b1
    mul w13, w9, w12
    add w13, w13, w11
    mul w13, w13, w12
    add w13, w13, w10
    mul w13, w13, w12
    lsr w13, w13, #22                   ; NBETOLD
    ADR x14, sc_betold
    add x14, x14, x13, lsl #4
    ldp w12, w13, [x14]
    ldp w15, w16, [x14, #8]
    cmp w12, w9
    ccmp w13, w11, #0, eq
    ccmp w15, w10, #0, eq
    ccmp w16, w1, #0, eq
    cset w17, eq
    bics wzr, w17, w20
    b.ne 9f
    stp w9, w11, [x14]
    stp w10, w1, [x14, #8]
    PKT C_BLOCK_ENTITY_DATA
    add x1, x19, #BE_POS
    W pos
    ldr w1, [x19, #BE_TYPE]
    W varint
    ADR x9, sc_tag
    ldp x1, x2, [x9]
    W bytes
    bl to_holders
9:  LEAVE

; _sc_flush(): what has changed since the last call, to everybody who has the chunk. hub/block_changes.rs
FN _sc_flush
    ENTER 4096*4
    ADR x9, sc_spent                    ; once a tick: a new budget
    str xzr, [x9]
    ADR x9, sc_nlog
    ldr w20, [x9]
    str wzr, [x9]
    ADR x9, sc_lost
    ldr w10, [x9]
    str wzr, [x9]
    cbz w10, 0f
    mov w21, #0                         ; too many to keep: everybody gets his chunks anew
10: ADR x9, sc_nbelog
    str wzr, [x9]
    mov w0, w21
    bl _srv_guest
    cbz x0, 11f
    ldr x0, [x0, #SG_CHUNKS]
    add x0, x0, #SC_SENT
    mov x1, #1024
    bl _bzero
11: add w21, w21, #1
    cmp w21, #MAXG
    b.lo 10b
    LEAVE
0:  cbz w20, 90f
    ADR x9, sc_log
    ldr x19, [x9]
    mov x0, x19
    mov w1, w20
    mov x2, #8
    ADR x3, compare
    bl _qsort
    add x20, x19, x20, lsl #3           ; the end
1:  cmp x19, x20
    b.hs 90f
    ; one section
    ldr x21, [x19]
    lsr x21, x21, #12
    mov x22, x19
    mov w23, #0
    mov x24, #-1
    sbfx x25, x21, #30, #22             ; its chunk
    sbfx x26, x21, #8, #22
    and w27, w21, #255
    sub w27, w27, #128
    mov w0, w25
    mov w1, w26
    bl _world_get_chunk
    mov x28, x0
2:  cmp x22, x20
    b.hs 3f
    ldr x9, [x22]
    lsr x10, x9, #12
    cmp x10, x21
    b.ne 3f
    add x22, x22, #8
    cbz x28, 2b
    cmp x9, x24
    b.eq 2b
    mov x24, x9
    ldr x10, [x28, #CH_LVL]
    ldr w10, [x10, #LVL_MINY]
    ubfx w11, w9, #8, #4                ; x
    ubfx w12, w9, #4, #4                ; z
    and w13, w9, #15
    add w13, w13, w27, lsl #4
    sub w13, w13, w10
    bfi w11, w12, #4, #4
    add w11, w11, w13, lsl #8
    add x12, x28, #CH_BLOCKS
    ldrh w12, [x12, w11, uxtw #1]
    and w9, w9, #0xfff
    orr w9, w9, w12, lsl #12
    str w9, [sp, w23, uxtw #2]
    add w23, w23, #1
    b 2b
3:  cbz w23, 8f
    cmp w23, #1
    b.ne 5f
    PKT C_BLOCK_UPDATE
    ldr w9, [sp]
    bl position
    W pos
    add sp, sp, #16
    ldr w1, [sp]
    lsr w1, w1, #12
    W varint
    b 6f
5:  PKT C_SECTION_BLOCKS_UPDATE
    MOV32 x1, 4096*4 + 16
    W room
    mov x5, x0
    MOV32 x6, 4096*4 + 16
    ADR x9, sc_w
    ldr x10, [x9, #WB_LEN]
    sub x10, x10, x6
    str x10, [x9, #WB_LEN]
    mov w0, w25
    mov w1, w27
    mov w2, w26
    mov x3, sp
    mov w4, w23
    bl _cw_enc_section_blocks
    ADR x9, sc_w
    ldr x10, [x9, #WB_LEN]
    add x10, x10, x0
    str x10, [x9, #WB_LEN]
6:  bl to_holders
    mov w24, #0                         ; and what is in the blocks
7:  ldr w9, [sp, w24, uxtw #2]
    bl position
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    ldr x0, [x28, #CH_LVL]
    bl _lvl_be
    add sp, sp, #16
    cbz x0, 71f
    mov w1, #1
    bl tell_data
71: add w24, w24, #1
    cmp w24, w23
    b.lo 7b
8:  mov x19, x22
    b 1b
90: mov w20, #0                         ; what has changed in a block that is still the same
91: ADR x9, sc_nbelog
    ldr w10, [x9]
    cmp w20, w10
    b.hs 98f
    ADR x9, sc_belog
    add x9, x9, x20, lsl #4
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    asr w25, w1, #4
    asr w26, w3, #4
    mov w0, w25
    stp w1, w2, [sp]
    str w3, [sp, #8]
    mov w1, w26
    bl _world_get_chunk
    cbz x0, 97f
    ldr x0, [x0, #CH_LVL]
    cbz x0, 97f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl _lvl_be
    cbz x0, 97f
    mov w1, #0
    bl tell_data
97: add w20, w20, #1
    b 91b
98: ADR x9, sc_nbelog
    str wzr, [x9]
    LEAVE
position: ; w9 a change -> [sp] i32[3], x1 = sp. The caller takes the 16 bytes off
    sub sp, sp, #16
    ubfx w10, w9, #8, #4
    add w10, w10, w25, lsl #4
    and w11, w9, #15
    add w11, w11, w27, lsl #4
    ubfx w12, w9, #4, #4
    add w12, w12, w26, lsl #4
    stp w10, w11, [sp]
    str w12, [sp, #8]
    mov x1, sp
    ret
to_holders: ; the packet to those who have chunk w25, w26
    ENTER
    mov w21, #0
1:  mov w0, w21
    bl _srv_guest
    cbz x0, 2f
    mov x22, x0
    ldr x0, [x22, #SG_CHUNKS]
    mov w1, w25
    mov w2, w26
    bl _sc_has
    cbz w0, 2f
    ldr w0, [x22, #SG_CONN]
    bl send
2:  add w21, w21, #1
    cmp w21, #MAXG
    b.lo 1b
    LEAVE
compare:
    ldr x9, [x0]
    ldr x10, [x1]
    cmp x9, x10
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret

; light_waits(chunk*) -> w0 1 while its light is not that of its blocks: a light job is to come or runs (stream.s)
light_waits:
    ldr w9, [x0, #CH_LDIRTY]
    cbnz w9, 1f
    PUSH
    ldp w0, w1, [x0]
    bl _stream_lit
    eor w0, w0, #1
    POP
1:  mov w0, #1
    ret
; without them in stream.s only what waits for its job is seen
.section __TEXT,__fallback,regular,pure_instructions
    ret
.globl _stream_lit
.weak_definition _stream_lit
.p2align 2
_stream_lit:
    mov w0, #1
    ret
.section __DATA,__fallback
.p2align 3
    .quad 0
.globl _stream_lit_fn
.weak_definition _stream_lit_fn
_stream_lit_fn: .quad 0
.globl _lvl_data_fn                    ; level.s: until it has it, changed data is told with the next change of the block
.weak_definition _lvl_data_fn
_lvl_data_fn: .quad 0
.text

; _sc_lit(chunk*, w1 bits of its sections whose light has changed, maybe none): to those who have the chunk at the edge of
; what they have, or got it before its light was done. The others work the light out themselves from the blocks.
; hub/block_changes.rs broadcast_light_changes. stream.s calls it for every light job that is done (_stream_lit_fn)
.set LI_SKY, 0
.set LI_BLK, LI_SKY + (MAXSECT + 2)*8
.set LI_SIZE, LI_BLK + (MAXSECT + 2)*8
FN _sc_lit
    ENTER LI_SIZE
    mov x19, x0
    mov w20, w1
    ldp w25, w26, [x19]
    mov w21, #0
    mov w23, #0                         ; the packet is made
    bl light_waits                      ; done, but there is more to do already
    mov w28, w0
1:  mov w0, w21
    bl _srv_guest
    cbz x0, 8f
    mov x22, x0
    ldr x24, [x22, #SG_CHUNKS]
    mov x0, x24
    mov w1, w25
    mov w2, w26
    bl _sc_has
    cbz w0, 8f
    add x9, x24, #SC_SENT
    and w10, w25, #31
    bfi w10, w26, #5, #5
    add x9, x9, x10
    ldrb w10, [x9]
    cmp w10, #2
    b.ne 21f
    add w10, w28, #1
    strb w10, [x9]
    cbnz w20, 3f
21: cbz w20, 8f
    mov w27, #0
2:  mov w9, #0x5556                     ; dx = i / 3 - 1, dz = i % 3 - 1
    mul w9, w27, w9
    lsr w9, w9, #16
    add w10, w9, w9, lsl #1
    sub w10, w27, w10
    add w1, w25, w9
    sub w1, w1, #1
    add w2, w26, w10
    sub w2, w2, #1
    mov x0, x24
    bl _sc_has
    cbz w0, 3f
    add w27, w27, #1
    cmp w27, #9
    b.lo 2b
    b 8f
3:  cbnz w23, 4f
    mov w23, #1
    mov x0, sp
    bl light_packet
4:  ldr w0, [x22, #SG_CONN]
    bl send
8:  add w21, w21, #1
    cmp w21, #MAXG
    b.lo 1b
    LEAVE
; light_packet(x0 LI, x19 chunk, w20 sections) -> sc_w
light_packet:
    ENTER
    mov x21, x0
    mov x1, #LI_SIZE
    bl _bzero
    ADR x9, sc_mem
    ldr x22, [x9]
    MOV32 x9, SB_SKY
    add x22, x22, x9
    ldr x23, [x19, #CH_LVL]
    ldr w23, [x23, #LVL_HEIGHT]
    lsr w23, w23, #4
    mov w24, #0
    movi v7.16b, #15
1:  lsr w9, w20, w24
    tbz w9, #0, 3f
    MOV32 x9, CH_LIGHT
    add x9, x9, x19
    add x9, x9, x24, lsl #12
    add x10, x22, x24, lsl #11
    add x11, x10, #MAXSECT*2048
    add x12, x21, x24, lsl #3
    str x10, [x12, #LI_SKY + 8]
    str x11, [x12, #LI_BLK + 8]
    mov w14, #128
2:  SPLIT
    b.ne 2b
3:  add w24, w24, #1
    cmp w24, w23
    b.lo 1b
    PKT C_LIGHT_UPDATE
    MOV32 x1, MAXSECT*4200 + 64
    W room
    mov x5, x0
    MOV32 x6, MAXSECT*4200 + 64
    ADR x9, sc_w
    ldr x10, [x9, #WB_LEN]
    sub x10, x10, x6
    str x10, [x9, #WB_LEN]
    ldp w0, w1, [x19]
    add x2, x21, #LI_SKY
    ldr x9, [x19, #CH_LVL]
    ldr w9, [x9, #LVL_FLAGS]
    tst w9, #1
    csel x2, x2, xzr, ne
    add x3, x21, #LI_BLK
    add w4, w23, #2
    bl _cw_enc_light
    ADR x9, sc_w
    ldr x10, [x9, #WB_LEN]
    add x10, x10, x0
    str x10, [x9, #WB_LEN]
    LEAVE
