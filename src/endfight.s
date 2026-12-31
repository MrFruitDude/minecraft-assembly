; The fight in the End around the dragon of dragon.s: whose dragon it is, the crystals that count, the exit portal, what a
; win brings, the summoning with crystals at the portal, its boss bar and its file. Main thread only.
; The manual is docs/PARITY-dragon.md.
; Ported from reference/horizon/crates/horizon-client/src: game/mobs/dragon.rs (Fight, load_fight, save_fight, tick_fight,
; tick_respawn and what they call), game/world/end.rs (ensure_exit_portal, activate_exit_portal, place_gateway,
; tick_pending_gateways), game/interface/bossbars.rs. Every function names its source.
.ifndef AI_DEFS_ONLY
.set AI_DEFS_ONLY, 1
.endif
.set DRG_DEFS_ONLY, 1
.include "../dragon.s"
.include "endportal.inc"
.include "score.inc"
.include "advance.inc"
.include "ge.inc"

.set DATA_VERSION, 5141         ; crates/horizon-core/src/version.rs
.set NV_PTR, 0                  ; nbt.s
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NW_BUF, 0
.set NW_SIZE, 32
.set NI_SIZE, 64                ; room for its walker
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set SFULL, 3                   ; Level.setBlock's usual flags

; ef: the fight. All zero while no End is open
.set EF_LOADED, 0       ; u32
.set EF_DIRTY, 4
.set EF_SCAN, 8         ; needs_state_scanning
.set EF_KILLED, 12
.set EF_PREV, 16        ; previously_killed
.set EF_STAGE, 20       ; i32 respawn stage + 1, 0 none: start, preparing, pillars, summoning
.set EF_TIME, 24        ; i32
.set EF_NGATE, 28
.set EF_HASPORT, 32
.set EF_PORT, 36        ; i32[3]
.set EF_HASID, 48
.set EF_PSCAN, 52       ; i32
.set EF_PLAYERS, 56
.set EF_UNSEEN, 60      ; i32
.set EF_CSCAN, 64
.set EF_ALIVEC, 68      ; crystals that stand on the spikes
.set EF_NPEND, 72
.set EF_NRC, 76
.set EF_ID, 80          ; u64[2] dragon_uuid, as EN_UUID
.set EF_LVL, 96         ; LVL* the End it belongs to
.set EF_OWED, 104       ; blocks that may not be on disk yet: 1 the exit portal, 2 the egg, 4 = that is what the file says, to be looked at
.set EF_NAMED, 108      ; ef_name holds the last custom name
.set EF_GATES, 112      ; i32[32]
.set EF_PEND, 240       ; i32[32][3] gateways whose chunks were not there
.set EF_RC, 624         ; u64[32][2] the crystals that summon
.set MAXN, 32
.set EF_NOG, 1136
.set EF_OG, 1152        ; i32[32][4] and the gateways that may not be: x y z, 1 = from the file
.set EF_SIZE, 1664
.set PATHCAP, 1024
.set SPIKES, 4                  ; and those of the spikes: 42 blocks and the 10 cleared around them
.set RING, 6                    ; chunks around the middle that a dragon flies in: its ring of nodes is 60 blocks wide
.zerofill __DATA,__bss,ef,EF_SIZE,4
.zerofill __DATA,__bss,ef_path,PATHCAP,3
.zerofill __DATA,__bss,ef_dir,PATHCAP,3
.zerofill __DATA,__bss,ef_name,256,3
.zerofill __DATA,__bss,ef_unsaved,4+MAXN*12,3   ; EF_OWED and EF_OG as the file has them
; what the player sees of it: the first 12 bytes belong to a seat (_boss_seat)
.set SH_BAR, 0          ; u32 1 = the bar is shown
.set SH_PROG, 4         ; its progress, bits
.set SH_NAMEAGE, 8
.set SH_NEAR, 12        ; u32 1 = another player is near the fight (_ef_bars), until the next look
.zerofill __DATA,__common,_ef_shown,16,3
.globl _ef_shown
.comm _boss_bar_fn,16,3 ; boss.s

; ed: what init looked up
.set ED_DRAGON, 0       ; entity types
.set ED_CRYSTAL, 4
.set ED_ITEM, 8         ; the item end crystal
.set ED_BBED, 12        ; blocks
.set ED_BPORT, 16
.set ED_BOBS, 20
.set ED_STONE, 24       ; states
.set ED_OBS, 28
.set ED_BED, 32
.set ED_FIRE, 36
.set ED_EGG, 40
.set ED_GATE, 44
.set ED_GROWL, 48       ; sound
.set ED_BARS, 52        ; u32[16] iron bars: bit 0 north, 1 south, 2 west, 3 east
.set ED_SIZE, 128
.zerofill __DATA,__bss,ed,ED_SIZE,4

.set BAR_ID, 0x4442             ; the wither's bars have the halves of a random UUID for a name

.macro DCONST d, v              ; clobbers x9, like FCONST
    adr x9, 7770f
    ldr \d, [x9]
    b 7771f
7770: .double \v
7771:
.endm
.macro FCONST s, v
    adr x9, 7772f
    ldr \s, [x9]
    b 7773f
7772: .float \v
7773:
.endm
.macro ED w, o                  ; \w = field \o of ed. Clobbers x16
    adrp x16, ed@PAGE
    add x16, x16, ed@PAGEOFF
    ldr \w, [x16, #\o]
.endm
.macro ALIVE e                  ; eq = alive and there. Clobbers w9, w10
    ldr w9, [\e, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
.endm
.macro DIRTY
    mov w9, #1
    str w9, [x19, #EF_DIRTY]
.endm
.macro FENTER n=0               ; x19 = ef, x20 = LVL*
    ENTER \n
    ADR x19, ef
    mov x20, x0
.endm

; ================================================================ finding things
; SEE: what one walk over the level's entities finds
.set SEE_OWN, 0                 ; EN* the fight's dragon, or 0
.set SEE_FIRST, 8               ; EN* the first living dragon, or 0
.set SEE_SIZE, 16
; ef_look(x20, x0 SEE*): fight_dragon_id and the first living dragon of the End
ef_look:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    stp xzr, xzr, [x0]
    mov x2, x0
    mov x0, x20
    ADR x1, ef_see
    bl _ent_each
    ldp x29, x30, [sp], #16
    ret
; one of _ent_each. Leaf
ef_see:
    ldr w9, [x0, #EN_TYPE]
    ED w10, ED_DRAGON
    cmp w9, w10
    b.ne 9f
    ldr w11, [x0, #EN_FLAGS]
    tst w11, #EF2_REMOVED
    b.ne 9f
    ldr x9, [x1, #SEE_FIRST]
    cbnz x9, 1f
    ALIVE x0
    b.ne 1f
    str x0, [x1, #SEE_FIRST]
1:  ADR x12, ef
    ldr w9, [x12, #EF_HASID]
    cbz w9, 9f
    ldp x9, x10, [x12, #EF_ID]
    ldp x13, x14, [x0, #EN_UUID]
    cmp x9, x13
    ccmp x10, x14, #0, eq
    b.ne 9f
    str x0, [x1, #SEE_OWN]
9:  ret

; ef_isown(EN*) -> eq when it is the fight's dragon. x19 = ef. Leaf
ef_isown:
    ldr w9, [x19, #EF_HASID]
    cmp w9, #1
    b.ne 9f
    ldp x9, x10, [x19, #EF_ID]
    ldp x11, x12, [x0, #EN_UUID]
    cmp x9, x11
    ccmp x10, x12, #0, eq
9:  ret

; ef_isrc(EN *crystal) -> w0 1 when it is one of those that summon: is_respawn_crystal. Also inside a walk. Leaf
ef_isrc:
    ldp x9, x10, [x0, #EN_UUID]
    ADR x12, ef
    ldr w11, [x12, #EF_NRC]
    add x12, x12, #EF_RC
1:  cbz w11, 2f
    sub w11, w11, #1
    ldp x13, x14, [x12], #16
    cmp x9, x13
    ccmp x10, x14, #0, eq
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret

; ef_crystals(x0 fn(EN*, ctx), x1 ctx): fn for every crystal that is there. fn may remove it
ef_crystals:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x20
    ADR x1, 1f
    add x2, sp, #16
    bl _ent_each
    ldp x29, x30, [sp], #32
    ret
1:  ldr w9, [x0, #EN_TYPE]
    ED w10, ED_CRYSTAL
    cmp w9, w10
    b.ne 2f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 2f
    ldp x9, x1, [x1]
    br x9
2:  ret

; ef_spikes(x0 i32[10][5]): spikes_for_seed of this world
ef_spikes:
    ldr x1, [x20, #LVL_SEED]
    b _f2_spikes

; ef_onspike(EN *crystal, x1 spikes) -> w0 1 when it stands on one: count_crystals' test. Leaf
ef_onspike:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fmov d6, #0.5
    mov w9, #10
1:  ldp w10, w11, [x1]
    ldp w12, w13, [x1, #8]
    add x1, x1, #20
    scvtf d3, w10
    fsub d3, d0, d3
    fsub d3, d3, d6
    fabs d3, d3
    scvtf d4, w12
    scvtf d5, w11
    fsub d5, d2, d5
    fsub d5, d5, d6
    fabs d5, d5
    scvtf d7, w13
    fcmp d3, d4
    b.hi 2f
    fcmp d5, d4
    b.hi 2f
    fcmp d1, d7
    b.lt 2f
    mov w0, #1
    ret
2:  subs w9, w9, #1
    b.ne 1b
    mov w0, #0
    ret

; ef_count(): count_crystals
ef_count:
    ENTER 224
    str wzr, [x19, #EF_CSCAN]
    str wzr, [x19, #EF_ALIVEC]
    mov x0, sp
    bl ef_spikes
    ADR x0, 1f
    mov x1, sp
    bl ef_crystals
    LEAVE
1:  stp x29, x30, [sp, #-16]!
    bl ef_onspike
    ADR x9, ef
    ldr w10, [x9, #EF_ALIVEC]
    add w10, w10, w0
    str w10, [x9, #EF_ALIVEC]
    ldp x29, x30, [sp], #16
    ret

; ef_near(x20) -> w0 1 when a living player is within 192 of 0 128 0: fight_has_players, dragon_boss_progress. Leaf
ef_near:
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    ldr x11, [x9, #PV_LEVEL]
    mov w12, #(TIF_PRESENT | TIF_ALIVE)
    and w10, w10, w12
    cmp w10, w12
    ccmp x11, x20, #0, eq
    b.ne 8f
    ldp d0, d1, [x9, #PV_POS]
    ldr d2, [x9, #PV_POS+16]
    mov w10, #128
    scvtf d3, w10
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w10, #(192*192)
    scvtf d3, w10
    fcmp d0, d3
    cset w0, ls
    ret
8:  mov w0, #0
    ret

; ef_chunks(x20, w0 from, w1 to) -> w0 1 when the chunks from..to by from..to are there: arena_loaded, podium_lit.
; ef_ents: and their entities as well. Horizon has dragon and crystals outside of the chunks; here they come from the
; chunks' records, which may take longer than the blocks
ef_ents:
    mov w2, #1
    b 1f
ef_chunks:
    mov w2, #0
1:  ENTER
    mov w21, w0
    mov w22, w1
    mov w23, w0
    mov w25, w2
1:  mov w24, w21
2:  mov x0, x20
    mov w1, w24
    mov w2, w23
    bl _lvl_chunk
    cbz x0, 9f
    cbz w25, 3f
    mov x0, x20
    mov w1, w24
    mov w2, w23
    bl _ew_here
    cbz w0, 9f
3:  add w24, w24, #1
    cmp w24, w22
    b.le 2b
    add w23, w23, #1
    cmp w23, w22
    b.le 1b
    mov w0, #1
9:  LEAVE

; ef_block(w1 x, w2 y, w3 z) -> w0 its block
ef_block:
    stp x29, x30, [sp, #-16]!
    mov x0, x20
    bl _lvl_get
    bl _st_rec
    ldrh w0, [x0, #ST_BLOCK]
    ldp x29, x30, [sp], #16
    ret

; ef_lit() -> w0 1 when an exit portal is open at 0, 0: end_portal_active
ef_lit:
    ENTER
    mov w21, #0
1:  mov w1, #0
    mov w2, w21
    mov w3, #0
    bl ef_block
    ED w9, ED_BBED
    cmp w0, w9
    b.ne 3f
    mov w22, #-3
2:  mov w1, w22
    mov w2, w21
    mov w3, #0
    bl ef_block
    ED w9, ED_BPORT
    cmp w0, w9
    b.eq 8f
    add w22, w22, #1
    cmp w22, #3
    b.le 2b
3:  add w21, w21, #1
    cmp w21, #256
    b.lo 1b
    mov w0, #0
    LEAVE
8:  mov w0, #1
    LEAVE

; ================================================================ its file
; ef_byte(x21 NV *data, x22 NV scratch, x1 key, w2 when it is missing) -> w0: a byte, load_fight's flag
ef_byte:
    stp x29, x30, [sp, #-32]!
    str w2, [sp, #16]
    mov x2, x1
    mov x0, x22
    mov x1, x21
    bl _nbtr_get
    cmp w0, #TAG_BYTE
    ldr w0, [sp, #16]
    b.ne 9f
    mov x0, x22
    bl _nbtr_int
    cmp w0, #0
    cset w0, ne
9:  ldp x29, x30, [sp], #32
    ret
; ef_ints(x21, x22, x1 key, x2 i32 out[], w3 cap) -> w0 how many the array has, -1 when it is none; at most cap are copied
ef_ints:
    stp x29, x30, [sp, #-32]!
    stp x2, x3, [sp, #16]
    mov x2, x1
    mov x0, x22
    mov x1, x21
    bl _nbtr_get
    cmp w0, #TAG_INTS
    mov w0, #-1
    b.ne 9f
    ldp x10, x11, [sp, #16]
    ldr w0, [x22, #NV_COUNT]
    ldr x9, [x22, #NV_PTR]              ; big-endian
    cmp w0, w11
    csel w11, w0, w11, lo
1:  cbz w11, 9f
    sub w11, w11, #1
    ldr w12, [x9], #4
    rev w12, w12
    str w12, [x10], #4
    b 1b
9:  ldp x29, x30, [sp], #32
    ret

; ef_load(): load_fight: the saved fight, or a new one with the gateways shuffled by the seed. x19, x20
.set LD_ROOT, 0
.set LD_DATA, NV_SIZE
.set LD_NV, 2*NV_SIZE
.set LD_NI, 3*NV_SIZE
.set LD_LR, LD_NI + NI_SIZE
.set LD_LEN, LD_LR + 64
.set LD_TMP, LD_LEN + 16
ef_load:
    ENTER (LD_TMP + 32)
    ldr w9, [x19, #EF_LOADED]
    cbnz w9, 9f
    mov x0, x19
    mov x1, #EF_SIZE
    bl _bzero
    mov w9, #1
    str w9, [x19, #EF_LOADED]
    str w9, [x19, #EF_SCAN]
    str x20, [x19, #EF_LVL]
    mov w9, #21                         ; the first tick looks for players
    str w9, [x19, #EF_PSCAN]
    ADR x0, ef_dir
    mov x1, #PATHCAP
    mov w2, #SP_DIMDATA
    mov x3, #0
    bl _save_path
    ADR x0, ef_path
    mov x1, #PATHCAP
    mov w2, #SP_DIMDATA
    CSTR x3, "ender_dragon_fight.dat"
    bl _save_path
    mov x25, #0                         ; the file's bytes
    tbnz w0, #31, 5f
    ADR x0, ef_path
    add x1, sp, #LD_LEN
    bl _rt_read_file
    cbz x0, 5f
    mov x24, x0
    ldr x1, [sp, #LD_LEN]
    add x2, sp, #(LD_LEN+8)
    mov x3, #0x1000000
    bl _nbt_inflate
    mov x25, x0
    mov x0, x24
    bl _rt_free
    cbz x25, 5f
    add x0, sp, #LD_ROOT
    mov x1, x25
    ldr x2, [sp, #(LD_LEN+8)]
    bl _nbtr_root
    cbz w0, 4f
    add x21, sp, #LD_DATA
    add x22, sp, #LD_NV
    mov x0, x21
    add x1, sp, #LD_ROOT
    CSTR x2, "data"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 5f
    bl ef_parse
    b 5f
4:  mov x0, x25                         ; damaged: as if there were none
    bl _rt_free
    mov x25, #0
5:  ldr w9, [x19, #EF_NGATE]
    cbnz w9, 7f
    add x23, x19, #EF_GATES             ; Util.shuffle(0..20, RandomSource.create(seed))
    mov w9, #0
51: str w9, [x23, w9, uxtw #2]
    add w9, w9, #1
    cmp w9, #20
    b.lo 51b
    str w9, [x19, #EF_NGATE]
    add x0, sp, #LD_LR
    ldr x1, [x20, #LVL_SEED]
    bl _lr_seed
    mov w24, #20
6:  add x0, sp, #LD_LR
    mov w1, w24
    bl _lr_bound
    sub w9, w24, #1
    ldr w10, [x23, w9, uxtw #2]
    ldr w11, [x23, w0, uxtw #2]
    str w11, [x23, w9, uxtw #2]
    str w10, [x23, w0, uxtw #2]
    sub w24, w24, #1
    cmp w24, #2
    b.hs 6b
    DIRTY
7:  cbnz x25, 8f                        ; no file: a world with an open portal was won before the fight was kept
    bl ef_lit
    cbz w0, 9f
    mov w9, #1
    str w9, [x19, #EF_KILLED]
    str w9, [x19, #EF_PREV]
    str wzr, [x19, #EF_SCAN]
    b 9f
8:  mov x0, x25
    bl _rt_free
9:  LEAVE

.section __TEXT,__const
.p2align 3
ef_stages: .ascii "start\0preparing_to_summon_pillars\0summoning_pillars\0summoning_dragon\0"
.text
.p2align 2
; ef_stage(w0 1..4) -> x0 its name: Respawn::name. Leaf
ef_stage:
    adrp x9, ef_stages@PAGE
    add x9, x9, ef_stages@PAGEOFF
1:  subs w0, w0, #1
    b.eq 3f
2:  ldrb w10, [x9], #1
    cbnz w10, 2b
    b 1b
3:  mov x0, x9
    ret

; ef_parse(x21 the compound data, x22 scratch NV)
ef_parse:
    ENTER (NI_SIZE + 32)
    CSTR x1, "needs_state_scanning"
    mov w2, #1
    bl ef_byte
    str w0, [x19, #EF_SCAN]
    CSTR x1, "dragon_killed"
    mov w2, #0
    bl ef_byte
    str w0, [x19, #EF_KILLED]
    CSTR x1, "previously_killed"
    mov w2, #0
    bl ef_byte
    str w0, [x19, #EF_PREV]
    CSTR x1, "gateways"
    add x2, x19, #EF_GATES
    mov w3, #MAXN
    bl ef_ints
    tbz w0, #31, 2f
    add x24, x19, #EF_GATES             ; or a list of numbers
    mov w23, #0
    mov x0, x22
    mov x1, x21
    CSTR x2, "gateways"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 13f
    mov x0, sp
    mov x1, x22
    bl _nbtr_iter
11: mov x0, sp
    mov x1, x22
    bl _nbtr_next
    cbz w0, 13f
    cmp w0, #TAG_INT
    b.ne 11b
    mov x0, x22
    bl _nbtr_int
    cmp w23, #MAXN
    b.hs 13f
    str w0, [x24, w23, uxtw #2]
    add w23, w23, #1
    b 11b
13: mov w0, w23
2:  mov w9, #MAXN
    cmp w0, w9
    csel w0, w0, w9, lt
    bic w0, w0, w0, asr #31
    str w0, [x19, #EF_NGATE]
    CSTR x1, "exit_portal_location"
    add x2, x19, #EF_PORT
    mov w3, #3
    bl ef_ints
    cmp w0, #3
    cset w0, eq
    str w0, [x19, #EF_HASPORT]
    CSTR x1, "horizon_pending_gateways"
    add x2, x19, #EF_PEND
    mov w3, #(MAXN*3)
    bl ef_ints
    mov w9, #(MAXN*3)
    cmp w0, w9
    csel w0, w0, w9, lt
    bic w0, w0, w0, asr #31
    mov w9, #3
    udiv w0, w0, w9
    str w0, [x19, #EF_NPEND]
    CSTR x1, "mcasm_unsaved_blocks"
    ADR x2, ef_unsaved
    mov w3, #(1+MAXN*3)
    bl ef_ints
    cmp w0, #1
    b.lt 23f
    mov w9, #(1+MAXN*3)
    cmp w0, w9
    csel w0, w0, w9, lt
    ADR x10, ef_unsaved
    ldr w9, [x10], #4
    ands w9, w9, #3
    orr w11, w9, #4
    csel w9, w11, wzr, ne
    str w9, [x19, #EF_OWED]
    sub w0, w0, #1
    mov w9, #3
    udiv w0, w0, w9
    str w0, [x19, #EF_NOG]
    add x11, x19, #EF_OG
    mov w13, #1
21: cbz w0, 23f
    ldr x12, [x10], #8
    str x12, [x11], #8
    ldr w12, [x10], #4
    stp w12, w13, [x11], #8
    sub w0, w0, #1
    b 21b
23: mov x0, x21
    CSTR x1, "dragon_uuid"
    add x2, x19, #EF_ID
    bl _entsave_get_uuid
    str w0, [x19, #EF_HASID]
    mov x0, x22                         ; the summoning
    mov x1, x21
    CSTR x2, "respawn_stage"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 3f
    mov w23, #1
1:  mov w0, w23
    bl ef_stage
    mov x1, x0
    mov x0, x22
    bl _nbtr_is
    cbnz w0, 2f
    add w23, w23, #1
    cmp w23, #4
    b.ls 1b
    b 3f
2:  str w23, [x19, #EF_STAGE]
    mov x0, x22
    mov x1, x21
    CSTR x2, "respawn_time"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 3f
    mov x0, x22
    bl _nbtr_int
    str w0, [x19, #EF_TIME]
3:  mov x0, x22
    mov x1, x21
    CSTR x2, "respawn_crystals"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    mov x1, x22
    bl _nbtr_iter
4:  mov x0, sp
    mov x1, x22
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_INTS
    b.ne 4b
    ldr w9, [x22, #NV_COUNT]
    ldr w10, [x19, #EF_NRC]
    cmp w9, #4
    b.ne 4b
    cmp w10, #MAXN
    b.hs 9f
    ldr x9, [x22, #NV_PTR]
    ldp x11, x12, [x9]
    rev x11, x11
    rev x12, x12
    add x9, x19, #EF_RC
    add x9, x9, x10, lsl #4
    stp x11, x12, [x9]
    add w10, w10, #1
    str w10, [x19, #EF_NRC]
    b 4b
9:  LEAVE

; _drg_save(LVL*) -> w0 0, or -1: not taken, the next call tries again. save_fight. Puts the file into the batch that is being
; made, so that dragon and fight reach the disk together; _ew_save calls it for every batch. Any x0 but the open End does nothing
.macro WINT key, off
    mov x0, sp
    CSTR x1, "\key"
    ldr w2, [x19, #\off]
    bl _nbtw_int
.endm
.macro WBYTE key, off
    mov x0, sp
    CSTR x1, "\key"
    ldr w2, [x19, #\off]
    bl _nbtw_byte
.endm
FN _drg_save
    ENTER (NW_SIZE + 48)
    ADR x19, ef
    mov x20, x0
    mov w0, #0
    ldp w9, w10, [x19, #EF_LOADED]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.eq 9f
    ldr x9, [x19, #EF_LVL]              ; before x0 is looked into: main.s calls with what another function left there
    cmp x9, x20
    b.ne 9f
    ldr w9, [x20, #LVL_DIM]
    cmp w9, #2
    b.ne 9f
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "data"
    bl _nbtw_begin
    WBYTE needs_state_scanning, EF_SCAN
    WBYTE dragon_killed, EF_KILLED
    WBYTE previously_killed, EF_PREV
    WINT respawn_time, EF_TIME
    mov x0, sp
    CSTR x1, "gateways"
    add x2, x19, #EF_GATES
    ldr w3, [x19, #EF_NGATE]
    bl _nbtw_ints
    ldr w9, [x19, #EF_HASPORT]
    cbz w9, 1f
    mov x0, sp
    CSTR x1, "exit_portal_location"
    add x2, x19, #EF_PORT
    mov w3, #3
    bl _nbtw_ints
1:  ldr w9, [x19, #EF_NPEND]
    cbz w9, 2f
    add w3, w9, w9, lsl #1
    mov x0, sp
    CSTR x1, "horizon_pending_gateways"
    add x2, x19, #EF_PEND
    bl _nbtw_ints
2:  ldr w9, [x19, #EF_OWED]             ; what a game that is killed now has to put back
    ldr w10, [x19, #EF_NOG]
    orr w11, w9, w10
    cbz w11, 22f
    ADR x2, ef_unsaved
    and w9, w9, #3
    str w9, [x2]
    add w3, w10, w10, lsl #1
    add w3, w3, #1
    add x11, x2, #4
    add x12, x19, #EF_OG
21: cbz w10, 211f
    ldr x13, [x12], #8
    str x13, [x11], #8
    ldr w13, [x12], #8
    str w13, [x11], #4
    sub w10, w10, #1
    b 21b
211: mov x0, sp
    CSTR x1, "mcasm_unsaved_blocks"
    bl _nbtw_ints
22: ldr w9, [x19, #EF_HASID]
    cbz w9, 3f
    mov x0, sp
    CSTR x1, "dragon_uuid"
    add x2, x19, #EF_ID
    bl _entsave_put_uuid
3:  ldr w0, [x19, #EF_STAGE]
    cbz w0, 4f
    bl ef_stage
    mov x2, x0
    mov x0, sp
    CSTR x1, "respawn_stage"
    bl _nbtw_string
4:  ldr w21, [x19, #EF_NRC]
    cbz w21, 6f
    mov x0, sp
    CSTR x1, "respawn_crystals"
    mov w2, #TAG_INTS
    mov w3, w21
    bl _nbtw_list
    add x22, x19, #EF_RC
5:  ldp x9, x10, [x22], #16             ; an array of a list: its length, then its numbers
    mov w11, #0x04000000
    str w11, [sp, #(NW_SIZE+16)]
    rev x9, x9
    rev x10, x10
    stur x9, [sp, #(NW_SIZE+20)]
    stur x10, [sp, #(NW_SIZE+28)]
    mov x0, sp
    add x1, sp, #(NW_SIZE+16)
    mov x2, #20
    bl _nbtw_raw
    subs w21, w21, #1
    b.ne 5b
6:  mov x0, sp
    bl _nbtw_end
    mov x0, sp
    CSTR x1, "DataVersion"
    mov w2, #DATA_VERSION
    bl _nbtw_int
    mov x0, sp
    bl _nbtw_end
    ldp x0, x1, [sp, #NW_BUF]
    add x2, sp, #NW_SIZE
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x21, x0
    mov x0, sp
    bl _nbtw_free
    mov w22, #-1
    cbz x21, 7f
    ADR x0, ef_dir
    bl _rt_mkdirs                       ; the batch needs it to be there
    mov x0, x20
    CSTR x1, "dimensions/minecraft/the_end/data/minecraft/ender_dragon_fight.dat"
    mov x2, x21
    ldr x3, [sp, #NW_SIZE]
    bl _entsave_put_file                ; the bytes are its own when it takes them
    mov w22, w0
    cbnz w22, 61f
    str wzr, [x19, #EF_DIRTY]
    b 7f
61: mov x0, x21
    bl _rt_free
7:  mov w0, w22
9:  LEAVE

; _drg_enter(LVL*): the End is there. Not needed: the first tick in it does the same
FN _drg_enter
    FENTER
    ldr w9, [x20, #LVL_DIM]
    cmp w9, #2
    b.ne 9f
    bl ef_load
9:  LEAVE

; _drg_leave(): the End or the world is left, after its last batch: forgets the fight, and the bar goes. Saves nothing
FN _drg_leave
    ENTER
    ADR x19, ef
    ldr w9, [x19, #EF_LOADED]
    cbz w9, 9f
    bl ef_unbar
    ADR x9, _ef_shown
    stp xzr, xzr, [x9]
    mov x0, x19
    mov x1, #EF_SIZE
    bl _bzero
9:  LEAVE

; ================================================================ blocks it places
; what endportal.s asks of the level
ef_eoset:
    mov w5, #SFULL
    b _blk_set
.macro EOINIT at                        ; an EO at sp + \at for the level x20
    ADR x9, _lvl_get
    stp x20, x9, [sp, #\at]
    ADR x9, ef_eoset
    ADR x10, _drg_noleaves
    stp x9, x10, [sp, #(\at + 16)]
.endm
; ef_open(): activate_exit_portal
ef_open:
    ENTER EO_SIZE
    EOINIT 0
    ldr w21, [x19, #EF_HASPORT]
    cbnz w21, 1f
    mov w0, #-1
    mov w1, #0
    bl ef_chunks
    cmp w0, #0
    csetm w21, eq
1:  mov x0, sp
    mov w1, w21
    add x2, x19, #EF_PORT
    bl _eport_open
    ldr w9, [x19, #EF_OWED]
    orr w9, w9, #1
    str w9, [x19, #EF_OWED]
    DIRTY
    cbnz w21, 9f                        ; known, or not to be known
    mov w9, #1
    str w9, [x19, #EF_HASPORT]
    DIRTY
9:  LEAVE
; ef_ensure(): ensure_exit_portal: once the middle is there and no portal is known, find it or build it
ef_ensure:
    ENTER EO_SIZE
    ldr w9, [x19, #EF_HASPORT]
    cbnz w9, 9f
    mov w0, #-1
    mov w1, #0
    bl ef_chunks
    cbz w0, 9f
    EOINIT 0
    mov x0, sp
    ldr w1, [x19, #EF_PREV]
    add x2, x19, #EF_PORT
    bl _eport_ensure
    ldr w9, [x19, #EF_OWED]
    orr w9, w9, w0                      ; 1 when it was built
    str w9, [x19, #EF_OWED]
    mov w9, #1
    str w9, [x19, #EF_HASPORT]
    DIRTY
9:  LEAVE

; ef_gate(w1 x, w2 y, w3 z) -> w0 1, or 0 when not all of its chunks are there: place_gateway
ef_gate:
    ENTER
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov w24, #-1
1:  mov w25, #-1
2:  mov x0, x20
    add w1, w21, w25
    add w2, w23, w24
    bl _lvl_loaded
    cbz w0, 9f
    add w25, w25, #2
    cmp w25, #1
    b.le 2b
    add w24, w24, #2
    cmp w24, #1
    b.le 1b
    mov w24, #-2                        ; dy
3:  mov w25, #-1                        ; dz
4:  mov w26, #-1                        ; dx
5:  orr w9, w25, w26                    ; 0 in the middle column
    mov w4, #0                          ; air
    cbnz w24, 6f
    cbnz w9, 8f
    ED w4, ED_GATE
    b 8f
6:  cmp w24, #0
    cneg w10, w24, lt
    cmp w10, #2
    b.ne 7f
    cbnz w9, 8f                         ; top and bottom: the middle only
    ED w4, ED_BED
    b 8f
7:  tst w25, w26                        ; next to it: a cross
    b.ne 8f
    ED w4, ED_BED
8:  mov x0, x20
    add w1, w21, w26
    add w2, w22, w24
    add w3, w23, w25
    mov w5, #SFULL
    bl _blk_set
    add w26, w26, #1
    cmp w26, #1
    b.le 5b
    add w25, w25, #1
    cmp w25, #1
    b.le 4b
    add w24, w24, #1
    cmp w24, #2
    b.le 3b
    add x9, x19, #EF_OG                 ; it may not be on disk yet
    ldr w10, [x19, #EF_NOG]
    mov w11, w10
81: cbz w11, 82f
    ldp w12, w13, [x9], #16
    ldur w14, [x9, #-8]
    cmp w12, w21
    ccmp w13, w22, #0, eq
    ccmp w14, w23, #0, eq
    b.eq 83f
    sub w11, w11, #1
    b 81b
82: cmp w10, #MAXN
    b.hs 83f
    stp w21, w22, [x9]
    stp w23, wzr, [x9, #8]
    add w10, w10, #1
    str w10, [x19, #EF_NOG]
    DIRTY
83: mov w0, #1
9:  LEAVE

; The fight's file goes to disk with the entities, the blocks by themselves, before or after it. So the file says which of the
; fight's blocks may be missing on disk. In a game that was killed in between, they are put back when it is opened again.
; Ours, not from Horizon.
; ef_saved(w0, w1, w2, w3: from x, to x, from z, to z, chunks) -> w0 1 when all are there, w1 1 when they are on disk as they are
ef_saved:
    ENTER
    mov w21, w0
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov w25, #1
1:  mov w26, w21
2:  mov x0, x20
    mov w1, w26
    mov w2, w23
    bl _lvl_chunk
    cbz x0, 9f
    ldr w9, [x0, #CH_MODIFIED]          ; 0 also while a job saves it, which holds a pin
    ldr w10, [x0, #CH_PINS]
    orr w9, w9, w10
    cmp w9, #0
    csel w25, w25, wzr, eq
    add w26, w26, #1
    cmp w26, w22
    b.le 2b
    add w23, w23, #1
    cmp w23, w24
    b.le 1b
    mov w0, #1
    mov w1, w25
    LEAVE
9:  mov w0, #0
    mov w1, #0
    LEAVE
; ef_owed(): what may be missing on disk: put back if the file says so and it is not there, forgotten once it is saved
ef_owed:
    ENTER
    ldr w21, [x19, #EF_OWED]
    cbz w21, 5f
    mov w0, #-1
    mov w1, #0
    mov w2, #-1
    mov w3, #0
    bl ef_saved
    cbz w0, 5f
    tbz w21, #2, 4f
    and w9, w21, #3
    str w9, [x19, #EF_OWED]
    ldr w9, [x19, #EF_STAGE]
    ldr w10, [x19, #EF_HASPORT]
    cmp w9, #0
    ccmp w10, #0, #4, eq
    b.eq 5f
    ldp w1, w2, [x19, #EF_PORT]
    ldr w3, [x19, #EF_PORT+8]
    ldr w9, [x19, #EF_KILLED]
    cbz w9, 3f
    add w1, w1, #1
    bl ef_block
    ED w9, ED_BPORT
    cmp w0, w9
    b.eq 5f                             ; its chunk is newer than the win, and the egg stood in the same one
    bl ef_open
    tbz w21, #1, 5f
    bl ef_egg
    b 5f
3:  bl ef_block                         ; the closed one: ef_ensure builds it again
    ED w9, ED_BBED
    cmp w0, w9
    b.eq 5f
    str wzr, [x19, #EF_HASPORT]
    b 5f
4:  cbz w1, 5f
    str wzr, [x19, #EF_OWED]
    DIRTY
5:  mov w21, #0
6:  ldr w9, [x19, #EF_NOG]
    cmp w21, w9
    b.hs 9f
    add x22, x19, #EF_OG
    add x22, x22, w21, uxtw #4
    add w21, w21, #1
    ldr w9, [x22]
    ldr w10, [x22, #8]
    sub w0, w9, #1
    asr w0, w0, #4
    add w1, w9, #1
    asr w1, w1, #4
    sub w2, w10, #1
    asr w2, w2, #4
    add w3, w10, #1
    asr w3, w3, #4
    bl ef_saved
    cbz w0, 6b
    ldr w9, [x22, #12]
    cbz w9, 8f
    str wzr, [x22, #12]
    ADR x23, 97f                        ; the gateway and the four blocks over its sides, in up to four chunks
    mov w24, #5
7:  ldrsb w9, [x23], #1
    ldrsb w10, [x23], #1
    ldrsb w11, [x23], #1
    ldp w1, w2, [x22]
    ldr w3, [x22, #8]
    add w1, w1, w9
    add w2, w2, w10
    add w3, w3, w11
    cmp w10, #0
    cset w25, ne
    mov x0, x20
    bl _lvl_get
    ED w9, ED_GATE
    ED w10, ED_BED
    cmp w25, #0
    csel w9, w9, w10, eq
    cmp w0, w9
    b.ne 71f
    subs w24, w24, #1
    b.ne 7b
    b 6b
71: ldp w1, w2, [x22]
    ldr w3, [x22, #8]
    bl ef_gate
    b 6b
8:  cbz w1, 6b
    sub w21, w21, #1                    ; the last one takes its place
    ldr w9, [x19, #EF_NOG]
    sub w9, w9, #1
    str w9, [x19, #EF_NOG]
    add x10, x19, #EF_OG
    ldr q0, [x10, w9, uxtw #4]
    str q0, [x22]
    DIRTY
    b 6b
9:  LEAVE
97: .byte 0,0,0, -1,1,0, 1,1,0, 0,1,-1, 0,1,1, 0
; ef_egg(): the egg on top of the portal, unless one is there: the win was on disk with the blocks but not in the file
ef_egg:
    ENTER
    mov x0, x20
    mov w1, #0
    mov w2, #0
    bl _lvl_height
    mov w21, w0
    mov x0, x20
    mov w1, #0
    sub w2, w21, #1
    mov w3, #0
    bl _lvl_get
    ED w4, ED_EGG
    cmp w0, w4
    b.eq 1f
    mov w1, #0
    mov w2, w21
    mov w3, #0
    bl ef_put
1:  ldr w9, [x19, #EF_OWED]
    orr w9, w9, #2
    str w9, [x19, #EF_OWED]
    DIRTY
    LEAVE

; ef_pending(): tick_pending_gateways: those whose chunks have come
ef_pending:
    ENTER
    mov w21, #0
1:  ldr w9, [x19, #EF_NPEND]
    cmp w21, w9
    b.hs 9f
    add x22, x19, #EF_PEND
    mov w10, #12
    umaddl x22, w21, w10, x22
    ldp w1, w2, [x22]
    ldr w3, [x22, #8]
    bl ef_gate
    add w21, w21, #1
    cbz w0, 1b
    sub w21, w21, #1
    DIRTY
    ldr w9, [x19, #EF_NPEND]            ; the others keep their order
    sub w9, w9, #1
    str w9, [x19, #EF_NPEND]
    sub w9, w9, w21
2:  cbz w9, 1b
    sub w9, w9, #1
    ldr x10, [x22, #12]
    ldr w11, [x22, #20]
    str x10, [x22]
    str w11, [x22, #8]
    add x22, x22, #12
    b 2b
9:  LEAVE

; ================================================================ the dragon
; ef_scan(): scan_state, for a world without the fight's file: an open portal means it was won once. A dragon that lives
; then is the fight's; without an open portal it goes, and a new one comes
ef_scan:
    ENTER SEE_SIZE
    bl ef_lit
    mov w21, w0
    str w21, [x19, #EF_PREV]
    mov x0, sp
    bl ef_look
    ldr x22, [sp, #SEE_FIRST]
    cbz x22, 2f
    str wzr, [x19, #EF_KILLED]
    ldp x9, x10, [x22, #EN_UUID]
    stp x9, x10, [x19, #EF_ID]
    str w21, [x19, #EF_HASID]
    cbnz w21, 9f
    mov x0, x22
    bl _ent_remove
    b 9f
2:  str w21, [x19, #EF_KILLED]          ; killed, unless nobody ever won
9:  LEAVE

; ef_new() -> x0 EN* or 0: create_new_dragon: over the podium, circling, turned anywhere
ef_new:
    ENTER
    mov x0, x20
    ED w1, ED_DRAGON
    movi d0, #0
    mov w9, #128
    scvtf d1, w9
    movi d2, #0
    bl _ent_spawn
    cbz x0, 9f
    mov x21, x0
    add x0, x20, #LVL_RNG
    bl _lr_float
    FCONST s1, 360.0
    fmul s0, s0, s1
    str s0, [x21, #EN_YAW]
    mov x0, x21
    bl _ent_prev
    mov x0, x21
    mov w1, #P_HOLDING
    bl _drg_set_phase
    ldp x9, x10, [x21, #EN_UUID]
    stp x9, x10, [x19, #EF_ID]
    mov w9, #1
    str w9, [x19, #EF_HASID]
    DIRTY
    mov x0, x21
9:  LEAVE

; ef_find(x0 const SEE*): find_or_create_dragon
ef_find:
    stp x29, x30, [sp, #-16]!
    ldr x9, [x0, #SEE_FIRST]
    cbz x9, 1f
    ldp x10, x11, [x9, #EN_UUID]
    stp x10, x11, [x19, #EF_ID]
    mov w10, #1
    str w10, [x19, #EF_HASID]
    DIRTY
    b 2f
1:  bl ef_new
2:  str wzr, [x19, #EF_UNSEEN]
    ldp x29, x30, [sp], #16
    ret

; ================================================================ summoning it (try_respawn, tick_respawn)
; ef_beam_one(EN *crystal, x1 const i32 at[3] or 0): one of the four gets its beam, or loses it. ef_beams(x0 at): all four
ef_beam_one:
    stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    bl ef_isrc
    ldp x9, x1, [sp, #16]
    cbz w0, 9f
    mov x0, x9
    bl ef_beam
9:  ldp x29, x30, [sp], #32
    ret
ef_beams:
    mov x1, x0
    ADR x0, ef_beam_one
    b ef_crystals
; ef_beam(EN*, x1 at or 0): Crystal::beam. Leaf
ef_beam:
    cmp x1, #0
    cset w9, ne
    str w9, [x0, #C_BEAM]
    b.eq 1f
    ldr x9, [x1]
    ldr w10, [x1, #8]
    str x9, [x0, #C_TARGET]
    str w10, [x0, #C_TARGET+8]
1:  ret

; ef_rcalive() -> w0 how many of the four are still there
ef_rcalive:
    stp x29, x30, [sp, #-32]!
    str xzr, [sp, #16]
    ADR x0, 1f
    add x1, sp, #16
    bl ef_crystals
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
1:  stp x29, x30, [sp, #-32]!
    str x1, [sp, #16]
    bl ef_isrc
    ldr x1, [sp, #16]
    ldr w9, [x1]
    add w9, w9, w0
    str w9, [x1]
    ldp x29, x30, [sp], #32
    ret

; ef_unguard(): reset_spike_crystals: those on spikes lose their beams and their protection
ef_unguard:
    ENTER 224
    mov x0, sp
    bl ef_spikes
    ADR x0, 1f
    mov x1, sp
    bl ef_crystals
    LEAVE
1:  stp x29, x30, [sp, #-32]!
    str x0, [sp, #16]
    bl ef_onspike
    ldr x1, [sp, #16]
    cbz w0, 2f
    str wzr, [x1, #C_BEAM]
    ldr w9, [x1, #E_PF]
    bic w9, w9, #PF_INVULN
    str w9, [x1, #E_PF]
2:  ldp x29, x30, [sp], #32
    ret

; ef_growl(): event 3001, the growl over the island: respawn_growl
ef_growl:
    stp x29, x30, [sp, #-16]!
    add x0, x20, #LVL_RNG
    bl _lr_float
    FCONST s1, 0.3
    fmul s0, s0, s1
    FCONST s1, 0.8
    fadd s4, s1, s0
    mov w9, #64
    scvtf s3, w9
    fmov d0, #0.5
    DCONST d1, 128.5
    fmov d2, #0.5
    mov x0, x20
    ED w1, ED_GROWL
    bl _lvl_sound
    ldp x29, x30, [sp], #16
    ret

; ef_set(w0 stage 1..4): set_respawn. Leaf
ef_set:
    str w0, [x19, #EF_STAGE]
    str wzr, [x19, #EF_TIME]
    DIRTY
    ret

; ef_abort(): abort_respawn
ef_abort:
    stp x29, x30, [sp, #-16]!
    str wzr, [x19, #EF_STAGE]
    str wzr, [x19, #EF_TIME]
    str wzr, [x19, #EF_NRC]
    bl ef_unguard
    bl ef_open
    DIRTY
    ldp x29, x30, [sp], #16
    ret

; ef_try(LVL*) -> w0 1 when it begins: try_respawn: a crystal on each side of the portal
.set TR_BOX, 0          ; f64[6]
.set TR_FOUND, 48       ; EN*[MAXN]
.set TR_EO, TR_FOUND + MAXN*8
ef_try:
    FENTER (TR_EO + EO_SIZE)
    bl ef_load
    ldr w9, [x19, #EF_KILLED]
    cbz w9, 8f
    ldr w9, [x19, #EF_STAGE]
    cbnz w9, 8f
    ldr w9, [x19, #EF_HASPORT]
    cbnz w9, 1f
    bl ef_open
    ldr w9, [x19, #EF_HASPORT]
    cbz w9, 8f
1:  mov w21, #0                         ; found
    mov w22, #0                         ; side
2:  adr x9, 7f
    add x9, x9, w22, uxtw #3
    ldp w10, w11, [x9]
    ldp w12, w13, [x19, #EF_PORT]
    ldr w14, [x19, #EF_PORT+8]
    add w10, w10, w12
    add w13, w13, #1
    add w11, w11, w14
    scvtf d0, w10
    scvtf d1, w13
    scvtf d2, w11
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    stp d0, d1, [sp, #TR_BOX]
    stp d2, d3, [sp, #TR_BOX+16]
    stp d4, d5, [sp, #TR_BOX+32]
    mov x0, x20
    add x1, sp, #TR_BOX
    add x2, sp, #TR_FOUND
    mov w3, #MAXN
    bl _ent_in_box
    mov w23, #0                         ; of this side
    add x24, sp, #TR_FOUND
3:  cbz w0, 5f
    sub w0, w0, #1
    ldr x9, [x24], #8
    ldr w10, [x9, #EN_TYPE]
    ED w11, ED_CRYSTAL
    cmp w10, w11
    b.ne 3b
    ldr w10, [x9, #EN_FLAGS]
    tst w10, #EF2_REMOVED
    b.ne 3b
    add w23, w23, #1
    cmp w21, #MAXN
    b.hs 3b
    add x10, x19, #EF_RC
    add x10, x10, w21, uxtw #4
    ldp x11, x12, [x9, #EN_UUID]
    stp x11, x12, [x10]
    add w21, w21, #1
    b 3b
5:  cbz w23, 8f                         ; EF_NRC is still 0: nothing is begun
    add w22, w22, #1
    cmp w22, #4
    b.lo 2b
    ; respawnDragon: the podium becomes end stone, then it is built again without its portal
    ldp w9, w10, [x19, #EF_PORT]
    ldr w11, [x19, #EF_PORT+8]
    sub w23, w10, #1                    ; y
    add w26, w10, #3
4:  ldr w24, [x19, #EF_PORT+8]
    sub w24, w24, #3
41: ldr w25, [x19, #EF_PORT]
    sub w25, w25, #3
42: mov w1, w25
    mov w2, w23
    mov w3, w24
    bl ef_block
    ED w9, ED_BBED
    ED w10, ED_BPORT
    cmp w0, w9
    ccmp w0, w10, #4, ne
    b.ne 43f
    mov x0, x20
    mov w1, w25
    mov w2, w23
    mov w3, w24
    ED w4, ED_STONE
    mov w5, #SFULL
    bl _blk_set
43: add w25, w25, #1
    ldr w9, [x19, #EF_PORT]
    add w9, w9, #3
    cmp w25, w9
    b.le 42b
    add w24, w24, #1
    ldr w9, [x19, #EF_PORT+8]
    add w9, w9, #3
    cmp w24, w9
    b.le 41b
    add w23, w23, #1
    cmp w23, w26
    b.le 4b
    EOINIT TR_EO
    add x0, sp, #TR_EO
    ldp w1, w2, [x19, #EF_PORT]
    ldr w3, [x19, #EF_PORT+8]
    mov w4, #0
    bl _eport_place
    str w21, [x19, #EF_NRC]
    mov w0, #1
    bl ef_set
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
    .p2align 2
7:  .long 0, -3, 0, 3, -3, 0, 3, 0

.section __TEXT,__const
.p2align 2
ef_center: .long 0, 128, 0
.text
.p2align 2
; ef_respawn(): tick_respawn, one tick of the summoning
ef_respawn:
    ENTER 240
    bl ef_rcalive
    cbnz w0, 1f
    bl ef_abort
    b 9f
1:  ldr w9, [x19, #EF_STAGE]
    cmp w9, #3
    b.ne 11f
    mov w0, #-SPIKES                    ; the spikes wait until all of them and their crystals are there
    mov w1, #(SPIKES-1)
    bl ef_ents
    cbz w0, 9f
11: ldr w21, [x19, #EF_TIME]            ; time before this tick
    add w9, w21, #1
    str w9, [x19, #EF_TIME]
    DIRTY                               ; a save in between has this time
    ldr w9, [x19, #EF_STAGE]
    cmp w9, #2
    b.lo 2f
    b.eq 3f
    cmp w9, #3
    b.eq 4f
    b 6f
2:  adrp x0, ef_center@PAGE             ; start
    add x0, x0, ef_center@PAGEOFF
    bl ef_beams
    mov w0, #2
    bl ef_set
    b 9f
3:  cmp w21, #100                       ; preparing: growls
    b.lt 31f
    mov w0, #3
    bl ef_set
    b 9f
31: cbz w21, 32f
    cmp w21, #95
    b.ge 32f
    sub w9, w21, #50
    cmp w9, #2
    b.hi 9f
32: bl ef_growl
    b 9f
4:  mov w9, #40                         ; the spikes, one every 40 ticks
    sdiv w22, w21, w9
    msub w23, w22, w9, w21
    cbz w23, 40f
    cmp w23, #39
    b.ne 9f
40: cmp w22, #10
    b.hs 5f
    mov x0, sp
    bl ef_spikes
    mov w9, #20
    mov x10, sp
    umaddl x24, w22, w9, x10
    cbz w23, 41f
    mov x0, x24
    bl ef_rebuild
    b 9f
41: ldp w9, w10, [x24]                  ; cx, cz
    ldr w11, [x24, #12]
    add w11, w11, #1
    stp w9, w11, [sp, #208]
    str w10, [sp, #216]
    add x0, sp, #208
    bl ef_beams
    b 9f
5:  cbnz w23, 9f
    mov w0, #4
    bl ef_set
    b 9f
6:  cmp w21, #100                       ; summoning
    b.lt 61f
    bl ef_finish
    b 9f
61: cbnz w21, 62f
    adrp x0, ef_center@PAGE
    add x0, x0, ef_center@PAGEOFF
    bl ef_beams
    b 9f
62: cmp w21, #80
    b.ge 63f
    cmp w21, #5
    b.ge 9f
63: bl ef_growl
9:  LEAVE

; ef_solid(w1 x, w2 y, w3 z) -> w0 1 when it is not air
ef_solid:
    stp x29, x30, [sp, #-16]!
    mov x0, x20
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
; ef_put(w1 x, w2 y, w3 z, w4 state)
ef_put:
    mov x0, x20
    mov w5, #SFULL
    b _blk_set

; ef_rebuild(x0 const i32 spike[5] cx cz radius height guarded): rebuild_spike: cleared, blown up and grown again
ef_rebuild:
    ENTER 16
    ldp w21, w22, [x0]
    ldp w23, w24, [x0, #8]
    ldr w27, [x0, #16]
    sub w25, w24, #10                   ; y
1:  sub w26, w22, #10                   ; z
2:  sub w28, w21, #10                   ; x
3:  mov w1, w28
    mov w2, w25
    mov w3, w26
    bl ef_solid
    cbz w0, 4f
    mov w1, w28
    mov w2, w25
    mov w3, w26
    mov w4, #0
    bl ef_put
4:  add w28, w28, #1
    add w9, w21, #10
    cmp w28, w9
    b.le 3b
    add w26, w26, #1
    add w9, w22, #10
    cmp w26, w9
    b.le 2b
    add w25, w25, #1
    add w9, w24, #10
    cmp w25, w9
    b.le 1b
    mov x0, x20
    mov w1, #XK_CRYSTAL                 ; blocks as block_explosion_drop_decay says, no fire
    mov x2, #0
    mov x3, #0
    fmov d3, #0.5
    scvtf d0, w21
    fadd d0, d0, d3
    scvtf d1, w24
    scvtf d2, w22
    fadd d2, d2, d3
    fmov s3, #5.0
    bl _explode_as
    ; EndSpikeFeature.placeSpike
    sub w26, w22, w23                   ; z
11: mov w25, #0                         ; y
12: sub w28, w21, w23                   ; x
13: sub w9, w28, w21
    sub w10, w26, w22
    mul w9, w9, w9
    madd w9, w10, w10, w9
    mul w10, w23, w23
    add w10, w10, #1
    cmp w9, w10
    ccmp w25, w24, #0, le
    b.ge 14f
    mov w1, w28
    mov w2, w25
    mov w3, w26
    bl ef_block
    ED w9, ED_BOBS
    cmp w0, w9
    b.eq 15f
    ED w4, ED_OBS
    b 141f
14: cmp w25, #65
    b.le 15f
    mov w1, w28
    mov w2, w25
    mov w3, w26
    bl ef_solid
    cbz w0, 15f
    mov w4, #0
141: mov w1, w28
    mov w2, w25
    mov w3, w26
    bl ef_put
15: add w28, w28, #1
    add w9, w21, w23
    cmp w28, w9
    b.le 13b
    add w25, w25, #1
    add w9, w24, #10
    cmp w25, w9
    b.le 12b
    add w26, w26, #1
    add w9, w22, w23
    cmp w26, w9
    b.le 11b
    cbz w27, 30f
    ; the cage
    mov w25, #-2                        ; dx
21: mov w26, #-2                        ; dz
22: mov w28, #0                         ; dy
23: cmp w28, #3
    cset w11, eq                        ; top
    mul w9, w25, w25
    mul w10, w26, w26
    cmp w9, #4
    cset w9, eq
    orr w9, w9, w11                     ; x_edge
    cmp w10, #4
    cset w10, eq
    orr w10, w10, w11                   ; z_edge
    orr w12, w9, w10
    cbz w12, 24f
    cmn w26, #2
    cset w12, ne
    and w12, w12, w9                    ; north
    cmp w26, #2
    cset w13, ne
    and w13, w13, w9                    ; south
    orr w12, w12, w13, lsl #1
    cmn w25, #2
    cset w13, ne
    and w13, w13, w10                   ; west
    orr w12, w12, w13, lsl #2
    cmp w25, #2
    cset w13, ne
    and w13, w13, w10                   ; east
    orr w12, w12, w13, lsl #3
    ADR x9, ed + ED_BARS
    ldr w4, [x9, w12, uxtw #2]
    add w1, w21, w25
    add w2, w24, w28
    add w3, w22, w26
    bl ef_put
24: add w28, w28, #1
    cmp w28, #3
    b.le 23b
    add w26, w26, #1
    cmp w26, #2
    b.le 22b
    add w25, w25, #1
    cmp w25, #2
    b.le 21b
30: ; its crystal: the one that stood there goes, a guarded one comes
    fmov d3, #0.5
    scvtf d8, w21
    fadd d8, d8, d3
    add w9, w24, #1
    scvtf d9, w9
    scvtf d10, w22
    fadd d10, d10, d3
    ADR x0, 40f
    mov x1, #0
    bl ef_crystals
    mov x0, x20
    ED w1, ED_CRYSTAL
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_spawn
    cbz x0, 31f
    ldr w9, [x0, #C_FLAGS]
    orr w9, w9, #(1 << CF_BASE)
    str w9, [x0, #C_FLAGS]
    ldr w9, [x0, #E_PF]
    orr w9, w9, #PF_INVULN
    str w9, [x0, #E_PF]
    adrp x1, ef_center@PAGE
    add x1, x1, ef_center@PAGEOFF
    bl ef_beam
31: mov w1, w21
    mov w2, w24
    mov w3, w22
    ED w4, ED_BED
    bl ef_put
    mov w1, w21
    add w2, w24, #1
    mov w3, w22
    ED w4, ED_FIRE
    bl ef_put
    LEAVE
; one of ef_crystals: d8-d10 where the new one will stand; who is there already goes
40: ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    DCONST d1, 0.01
    fcmp d0, d1
    b.hi 41f
    b _ent_remove
41: ret

; ef_finish(): finish_respawn: the four blow up without harm to blocks, and the dragon is there
ef_finish:
    ENTER (16 + MAXN*16)
    mov x0, #0
    bl ef_beams
    bl ef_unguard
    str wzr, [x19, #EF_STAGE]
    str wzr, [x19, #EF_TIME]
    ldr w21, [x19, #EF_NRC]
    str wzr, [x19, #EF_NRC]             ; so that a blast that takes another one ends nothing
    add x0, sp, #16
    add x1, x19, #EF_RC
    lsl x2, x21, #4
    bl _memcpy
    add x22, sp, #16
1:  cbz w21, 3f
    sub w21, w21, #1
    str xzr, [sp]
    ldp x9, x10, [x22], #16
    str x9, [x19, #EF_RC]               ; ask for this one alone
    str x10, [x19, #EF_RC+8]
    mov w9, #1
    str w9, [x19, #EF_NRC]
    ADR x0, 7f
    mov x1, sp
    bl ef_crystals
    str wzr, [x19, #EF_NRC]
    ldr x23, [sp]
    cbz x23, 1b
    mov w9, #1
    str w9, [x23, #C_GONE]
    mov x0, x20
    mov w1, #0                          ; keeps the blocks
    mov x2, x23
    mov x3, #0
    ldp d0, d1, [x23, #EN_POS]
    ldr d2, [x23, #EN_POS+16]
    fmov s3, #6.0
    bl _explode
    mov x0, x23
    bl _ent_remove
    b 1b
3:  str wzr, [x19, #EF_KILLED]
    bl ef_new
    mov x21, x0
    cbz x21, 4f
    bl ef_near
    cbz w0, 4f
    mov w0, #TR_SUMMONED_ENTITY
    mov x1, x21
    bl _adv_entity
4:  DIRTY
    bl ef_count
    LEAVE
7:  stp x29, x30, [sp, #-32]!
    stp x0, x1, [sp, #16]
    bl ef_isrc
    ldp x9, x10, [sp, #16]
    cbz w0, 8f
    str x9, [x10]
8:  ldp x29, x30, [sp], #32
    ret

; ================================================================ one tick
; _ef_tick(LVL*): tick_fight, with the portal, the gateways that wait and the bar. After the entities
FN _ef_tick
    FENTER SEE_SIZE
    ldr w9, [x20, #LVL_DIM]
    cmp w9, #2
    b.eq 1f
    bl _drg_leave
    b 9f
1:  bl ef_load
    bl ef_owed
    bl ef_ensure
    bl ef_pending
    ldr w9, [x19, #EF_PSCAN]            ; updatePlayers
    add w9, w9, #1
    str w9, [x19, #EF_PSCAN]
    cmp w9, #20
    b.lt 2f
    str wzr, [x19, #EF_PSCAN]
    bl ef_near
    ADR x9, _ef_shown
    ldr w10, [x9, #SH_NEAR]             ; or somebody else is
    str wzr, [x9, #SH_NEAR]
    orr w0, w0, w10
    str w0, [x19, #EF_PLAYERS]
2:  mov w0, #-2
    mov w1, #1
    bl ef_ents
    cbz w0, 8f
    ldr w9, [x19, #EF_PLAYERS]
    cbz w9, 8f
    ldr w9, [x19, #EF_SCAN]
    cbz w9, 3f
    bl ef_scan
    str wzr, [x19, #EF_SCAN]
    DIRTY
3:  ldr w9, [x19, #EF_STAGE]
    cbz w9, 4f
    bl ef_respawn
4:  ldr w9, [x19, #EF_KILLED]
    cbnz w9, 8f
    mov x0, sp
    bl ef_look
    ldr w9, [x19, #EF_HASID]
    cbz w9, 5f
    mov w0, #-RING                      ; it may be in a chunk that is not there: then it waits in the record, and a
    mov w1, #(RING-1)                   ; second one must not come
    bl ef_ents
    cbz w0, 6f
    ldr w9, [x19, #EF_UNSEEN]
    add w9, w9, #1
    str w9, [x19, #EF_UNSEEN]
    cmp w9, #1200
    b.lt 6f
5:  mov x0, sp
    bl ef_find
6:  ldr w9, [x19, #EF_CSCAN]
    add w9, w9, #1
    str w9, [x19, #EF_CSCAN]
    cmp w9, #100
    b.lt 8f
    bl ef_count
8:  mov x0, sp
    bl ef_look
    ldr x21, [sp, #SEE_OWN]
    cbz x21, 82f
    ALIVE x21                           ; updateDragon: one that lives and thinks, or dies, was seen
    b.ne 81f
    ldr w9, [x21, #E_PF]
    tst w9, #PF_NOAI
    b.ne 82f
81: str wzr, [x19, #EF_UNSEEN]
82: mov x0, x21
    bl ef_bar
9:  LEAVE

; _ef_bars(LVL*): only the bar, for another player whose seat is in; and whether they are near the fight
FN _ef_bars
    FENTER SEE_SIZE
    ldr w9, [x20, #LVL_DIM]
    cmp w9, #2
    b.eq 1f
    bl ef_unbar
    b 9f
1:  bl ef_load
    bl ef_near
    cbz w0, 2f
    ADR x9, _ef_shown
    str w0, [x9, #SH_NEAR]
2:  mov x0, sp
    bl ef_look
    ldr x0, [sp, #SEE_OWN]
    bl ef_bar
9:  LEAVE

; ef_unbar(): the bar goes, when there is one
ef_unbar:
    ADR x9, _ef_shown
    ldr w10, [x9, #SH_BAR]
    cbz w10, 9f
    str wzr, [x9, #SH_BAR]
    mov x0, #BAR_ID
    ADR x16, _boss_bar_fn
    ldr x16, [x16, #8]
    cbz x16, 1f
    br x16
1:  b _ui_boss_remove
9:  ret

; ef_bar(EN *its dragon or 0): dragon_boss_progress, publish_boss_bars: pink and plain, for a living player within 192
ef_bar:
    ENTER
    mov x21, x0
    ADR x23, _ef_shown
    ldr w9, [x19, #EF_KILLED]
    cbnz w9, 7f
    bl ef_near
    cbz w0, 7f
    fmov s8, #1.0
    mov x22, #0                         ; its name, when that is to be said again
    cbz x21, 2f
    ldp s0, s1, [x21, #EN_HEALTH]
    fdiv s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    fmin s8, s0, s8
2:  ldr w9, [x23, #SH_BAR]
    cbz w9, 3f
    ldr w9, [x23, #SH_NAMEAGE]          ; a name tag now and then
    add w9, w9, #1
    str w9, [x23, #SH_NAMEAGE]
    cmp w9, #20
    b.lt 4f
3:  str wzr, [x23, #SH_NAMEAGE]
    mov x0, x21
    bl ef_named
    mov x22, x0
4:  fmov w9, s8
    ldp w10, w11, [x23, #SH_BAR]
    cmp w9, w11
    ccmp w10, #0, #4, eq
    b.eq 5f
    cbz x22, 9f
5:  mov w10, #1
    stp w10, w9, [x23, #SH_BAR]
    mov x0, #BAR_ID
    mov x1, x22
    fmov s0, s8
    mov w2, #0
    mov w3, #0
    mov w4, #6                          ; music and fog
    ADR x16, _boss_bar_fn
    ldr x16, [x16]
    cbz x16, 6f
    blr x16
    b 9f
6:  bl _ui_boss
    b 9f
7:  bl ef_unbar
9:  LEAVE

; ef_named(EN* or 0) -> x0 the bar's text: the last custom name its dragon had, or the type's: update_dragon_bar_name
ef_named:
    ENTER
    cbz x0, 5f
    bl _name_get                        ; with its style: entname.s
    cbz x0, 5f
    ldr x1, [x0, #CT_TEXT]
    ADR x0, ef_name                     ; a copy: the bar keeps it when the dragon is gone
    mov x2, #256
    bl _strlcpy
    mov w9, #1
    str w9, [x19, #EF_NAMED]
5:  ldr w9, [x19, #EF_NAMED]
    ADR x0, ef_name
    cbnz w9, 9f
    CSTR x0, "entity.minecraft.ender_dragon"
    bl _lang_get
    cbnz x0, 9f
    CSTR x0, "Ender Dragon"
9:  LEAVE

; _ef_flags() -> w0 what its bar asks for: 2 boss music, 4 fog, as _boss_flags has them. Leaf
FN _ef_flags
    ADR x9, _ef_shown
    ldr w9, [x9, #SH_BAR]
    cmp w9, #0
    mov w0, #6
    csel w0, w0, wzr, ne
    ret

; ================================================================ what dragon.s asks and tells
FN _ef_own
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    ADR x19, ef
    bl ef_isown
    ldr w0, [x19, #EF_ALIVEC]
    csinv w0, w0, wzr, eq
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
FN _ef_first
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    ADR x19, ef
    bl ef_isown
    cset w0, eq
    ldr w9, [x19, #EF_PREV]
    cmp w9, #0
    csel w0, w0, wzr, eq
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
FN _ef_here
    ldr w9, [x0, #LVL_DIM]
    cmp w9, #2
    cset w0, eq
    ret
FN _ef_respawner
    mov x0, x1
    b ef_isrc

; _ef_killed(LVL*): its dragon is dead: dragon_killed: the portal opens, one more gateway, the egg after the first win
FN _ef_killed
    FENTER
    ldr w9, [x19, #EF_LOADED]
    cbz w9, 9f
    bl ef_open
    ldr w9, [x19, #EF_NGATE]
    cbz w9, 3f
    sub w9, w9, #1
    str w9, [x19, #EF_NGATE]
    add x10, x19, #EF_GATES
    ldr w11, [x10, w9, uxtw #2]
    DCONST d1, 3.141592653589793        ; takes x9
    fmov d2, #20.0
    fdiv d2, d1, d2
    scvtf d0, w11
    fmul d0, d2, d0
    fneg d1, d1
    fadd d0, d1, d0
    fadd d8, d0, d0                     ; 2 (g pi/20 - pi)
    mov w9, #96
    scvtf d9, w9
    fmov d0, d8
    bl _fj_cos
    fmul d0, d9, d0
    fcvtms w21, d0
    fmov d0, d8
    bl _fj_sin
    fmul d0, d9, d0
    fcvtms w22, d0
    mov x0, x20
    mov w1, #3000
    mov w2, w21
    mov w3, #75
    mov w4, w22
    mov w5, #0
    bl _lvl_event
    mov w1, w21
    mov w2, #75
    mov w3, w22
    bl ef_gate
    cbnz w0, 3f
    ldr w9, [x19, #EF_NPEND]            ; its chunks are not there: later
    cmp w9, #MAXN
    b.hs 3f
    add x10, x19, #EF_PEND
    mov w11, #12
    umaddl x10, w9, w11, x10
    mov w11, #75
    stp w21, w11, [x10]
    str w22, [x10, #8]
    add w9, w9, #1
    str w9, [x19, #EF_NPEND]
3:  ldr w9, [x19, #EF_PREV]
    cbnz w9, 4f
    bl ef_egg
4:  mov w9, #1
    str w9, [x19, #EF_PREV]
    str w9, [x19, #EF_KILLED]
    DIRTY                               ; to disk with the batch that no longer has the dragon
9:  LEAVE

; _ef_crystal_gone(LVL*, w1 EN_ID, w2 1 = by the player, w3 1 = it stood there to summon, x4 const f64 at[3]):
; crystal_destroyed
FN _ef_crystal_gone
    FENTER SEE_SIZE
    mov w21, w1
    mov w22, w2
    mov w23, w3
    ldr w9, [x20, #LVL_DIM]
    cmp w9, #2
    b.ne 9f
    bl ef_load
    cbz w23, 1f
    bl ef_abort
    b 9f
1:  bl ef_count
    mov x0, sp
    bl ef_look
    ldr x0, [sp, #SEE_OWN]
    cbz x0, 9f
    mov w3, w22
    mov w2, w22
    cbnz w2, 2f
    ldr w9, [x20, #LVL_DIFFICULTY]      ; nobody did it: the nearest player it may attack, except on Peaceful
    cbz w9, 2f
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    ldr x11, [x9, #PV_LEVEL]
    mov w12, #(TIF_PRESENT | TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN)
    and w10, w10, w12
    mov w12, #(TIF_PRESENT | TIF_ALIVE)
    cmp w10, w12
    ccmp x11, x20, #0, eq
    cset w2, eq
2:  mov w1, w21
    bl _drg_crystal_gone
9:  LEAVE

; ================================================================ placing a crystal
; _ef_use(LVL*, const SK* in the hand, const HT* or 0) -> w0 0 no end crystal, or it meets no block; 1 it stands: one less;
; 3 refused: EndCrystalItem.useOn: end_crystal_fits, place_end_crystal
.set US_BOX, 0
.set US_HIT, 48
FN _ef_use
    FENTER 64
    ldr w9, [x1]                        ; SK_ITEM
    ED w10, ED_ITEM
    cmp w9, w10
    mov w0, #0
    b.ne 9f
    cbz x2, 9f
    ldp w21, w22, [x2, #HT_X]
    ldr w23, [x2, #HT_Z]
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl ef_block
    ED w9, ED_BOBS
    ED w10, ED_BBED
    cmp w0, w9
    ccmp w0, w10, #4, ne
    b.ne 8f
    add w22, w22, #1
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl ef_solid
    cbnz w0, 8f
    scvtf d0, w21                       ; nobody in the two cells
    scvtf d1, w22
    scvtf d2, w23
    fmov d6, #1.0
    fadd d3, d0, d6
    fmov d7, #2.0
    fadd d4, d1, d7
    fadd d5, d2, d6
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x0, x20
    mov x1, sp
    add x2, sp, #US_HIT
    mov w3, #1
    bl _ent_in_box
    cbnz w0, 8f
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    ldr x11, [x9, #PV_LEVEL]
    mov w12, #(TIF_PRESENT | TIF_SPECTATOR)
    and w10, w10, w12
    cmp w10, #TIF_PRESENT
    ccmp x11, x20, #0, eq
    b.ne 1f
    add x9, x9, #PV_BOX
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    ldp d4, d5, [x9, #32]
    ldp d16, d17, [sp]
    ldp d18, d19, [sp, #16]
    ldp d20, d21, [sp, #32]
    fcmp d0, d19
    fccmp d16, d3, #0, mi
    fccmp d1, d20, #0, mi
    fccmp d17, d4, #0, mi
    fccmp d2, d21, #0, mi
    fccmp d18, d5, #0, mi
    b.mi 8f
1:  mov x0, x20
    ED w1, ED_CRYSTAL
    fmov d3, #0.5
    scvtf d0, w21
    fadd d0, d0, d3
    scvtf d1, w22
    scvtf d2, w23
    fadd d2, d2, d3
    bl _ent_spawn
    cbz x0, 8f
    ldr w9, [x0, #C_FLAGS]              ; without a base
    bic w9, w9, #(1 << CF_BASE)
    str w9, [x0, #C_FLAGS]
    fmov d3, #0.5                       ; EndCrystalItem.useOn: ENTITY_PLACE in the block above, by the player
    scvtf d0, w21
    fadd d0, d0, d3
    scvtf d1, w22
    fadd d1, d1, d3
    scvtf d2, w23
    fadd d2, d2, d3
    mov x0, x20
    mov w1, #GE_entity_place
    mov x2, #1
    mov x3, #0
    mov w4, #-1
    bl _ge_post
    ldr w9, [x20, #LVL_DIM]
    cmp w9, #2
    b.ne 2f
    mov x0, x20
    bl ef_try
2:  mov w0, #1
    b 9f
8:  mov w0, #3
9:  LEAVE

; ================================================================ init
.macro FSTATE off, name
    CSTR x0, "minecraft:\name"
    bl _st_find
    str w0, [x19, #\off]
.endm
.macro FBLOCK off, name
    CSTR x0, "minecraft:\name"
    bl _st_find
    bl _st_rec
    ldrh w0, [x0, #ST_BLOCK]
    str w0, [x19, #\off]
.endm
; _ef_init(): once, with _drg_init
FN _ef_init
    ENTER
    ADR x19, ed
    CSTR x0, "minecraft:ender_dragon"
    bl _ent_find
    str w0, [x19, #ED_DRAGON]
    CSTR x0, "minecraft:end_crystal"
    bl _ent_find
    str w0, [x19, #ED_CRYSTAL]
    CSTR x0, "minecraft:end_crystal"
    bl _item_find
    str w0, [x19, #ED_ITEM]
    FBLOCK ED_BBED, bedrock
    FBLOCK ED_BPORT, end_portal
    FBLOCK ED_BOBS, obsidian
    FSTATE ED_STONE, end_stone
    FSTATE ED_OBS, obsidian
    FSTATE ED_BED, bedrock
    FSTATE ED_FIRE, fire
    FSTATE ED_EGG, dragon_egg
    FSTATE ED_GATE, end_gateway
    CSTR x0, "minecraft:entity.ender_dragon.growl"
    bl _snd_find
    str w0, [x19, #ED_GROWL]
    mov w20, #0
1:  CSTR x0, "minecraft:iron_bars"
    bl _st_find
    mov w21, w0
.irp k, 0, 1, 2, 3
    tbz w20, #\k, 2f
    mov w0, w21
.if \k == 0
    CSTR x1, "north"
.elseif \k == 1
    CSTR x1, "south"
.elseif \k == 2
    CSTR x1, "west"
.else
    CSTR x1, "east"
.endif
    CSTR x2, "true"
    bl _st_with
    mov w21, w0
2:
.endr
    add x9, x19, #ED_BARS
    str w21, [x9, w20, uxtw #2]
    add w20, w20, #1
    cmp w20, #16
    b.lo 1b
    LEAVE

.include "advweak.inc"
.include "sculkweak.inc"

; What is a level's own: {address, bytes}, ended by 0. _dim_enter exchanges it, so no worker may use it
.section __DATA,__const
.p2align 3
.globl _ef_level
_ef_level:
    .quad ef, EF_SIZE
    .quad ef_name, 256
    .quad ef_unsaved, 4+MAXN*12
    .quad 0
.text
