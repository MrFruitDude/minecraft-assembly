; What villagers do all day: job sites, beds and bells, the daily schedule, walking, working and restocking.
; Ported from reference/horizon/crates/horizon-client/src/mobs/villager_brain.rs, villager_jobs.rs,
; villager_secondary.rs, village_index.rs and villager_brain/{restock,hostile_sensor}.rs. Main thread.
;
; villager.s calls in here: _vbr_tick once a tick, _vbr_free, _vbr_nbt_write and _vbr_nbt_read. Without this
; module it has weak stand-ins, and the villager keeps its old goals.
;
; A villager's brain is a BR behind TD_BR: its memories (M_*, fixed slots of 64 bytes), the time to the next
; look of each sensor and the activity. What it can do is a table for each of baby, adult and farmer, one DF
; per behaviour in Horizon's order; the behaviour's own state is a BH in the array BR_BH.
; Behaviours are called with x19 EN*, x20 BR*, x21 BH*, x22 DF*, x23 game time, x24 LVL* and keep those.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set VILLAGER_DEFS_ONLY, 1
.include "../villager.s"

.set TAG_BYTE, 1
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_STRING, 8
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set NV_PTR, 0
.set NV_COUNT, 20
.set NV_SIZE, 48
.set G_GRIEF, 324               ; entity.s: the mobGriefing rule
.set CH_POI, 1632               ; u32 in a chunk's header, zero in a new one: its list of sites is up to date

; ---------------------------------------------------------------- memories
.set NEVER, 0x7fffffffffffffff
.set M_TTL, 0                   ; i64 ticks left
.set M_ON, 8                    ; u32 1 = remembered
.set M_X, 12                    ; u32 kind of a target: TK_*
.set M_V, 16                    ; the value
.set M_SPEED, M_V+24            ; f32 walk target
.set M_CLOSE, M_V+28            ; i32
.set M_EYE, M_V+32              ; u32 an entity's eyes, not its feet
.set M_DIM, M_V+12              ; cstr up to 35 bytes: the dimension a place was loaded with, "" = this one
.set M_SIZE, 64
.set TK_BLOCK, 0                ; i32[3]
.set TK_WHO, 1                  ; WH
.set TK_POINT, 2                ; f64[3]

; VEC: a growing list
.set VEC_PTR, 0
.set VEC_N, 8
.set VEC_CAP, 12
.set VEC_SIZE, 16

.set BR_SEED, 0                 ; i64 of every gate's random: the entity id
.set BR_ACT, 8                  ; u32 A_* besides core
.set BR_DEF, 12                 ; u32 A_* when the wanted one cannot be
.set BR_SCHED, 16               ; i64 last look at the clock
.set BR_PANIC, 24               ; i64 next call for a golem
.set BR_BH, 32                  ; BH*
.set BR_KIND, 40                ; u32 0 baby 1 adult 2 farmer
.set BR_LIVE, 44                ; u32 made, not only loaded
.set BR_REFRESH, 48             ; u32 a behaviour wants a new brain
.set BR_NREL, 52                ; u32
.set BR_REL, 56                 ; i32[3] x 4: places it holds whose block was gone since: they take nobody's place
.set BR_SENS, 104               ; i32[9]
.set BR_ITEMS, 140              ; u32 the item sensor is due
.set BR_LIV, 144                ; VEC of LV: M_MOBS and M_VIS
.set BR_SITES, 160              ; VEC of i32[3]: M_SECOND
.set BR_BABIES, 176             ; VEC of WH: M_BABIES
.set BR_DOORS, 192              ; VEC of i32[3]: M_DOORS
.set BR_ASLEEP, 208             ; u32 0 awake, else the way its bed faces: 1 north 2 south 3 west 4 east 5 not looked yet
.set BR_PILLOW, 212             ; i32[3]
.set BR_DIMS, 224               ; f32 width, height, eyes while it is awake
.set BR_M, 256
.macro SLOTS first, rest:vararg
    .set \first, BR_M + slot_n*M_SIZE
    .set slot_n, slot_n+1
    .ifnb \rest
    SLOTS \rest
    .endif
.endm
.set slot_n, 0
; the first four are places, saved, and in this order in W_*
SLOTS M_HOME, M_JOB, M_MEET, M_POT
.set W_HOME, 0
.set W_JOB, 1
.set W_MEET, 2
.set W_POT, 3
SLOTS M_GOLEM, M_SLEPT, M_WOKEN, M_WORKED
.set PACKED, 8                  ; slots a new brain takes over
SLOTS M_SECOND, M_MOBS, M_VIS, M_BABIES, M_NPLAYERS, M_VPLAYER, M_APLAYER, M_WALK, M_LOOK, M_INTER, M_BREED, M_PATH
SLOTS M_DOORS, M_BED, M_HURT, M_HURTBY, M_HOSTILE, M_HIDE, M_BELL, M_ITEM, M_NOREACH
.set BR_BEDS, BR_M + slot_n*M_SIZE      ; as a BH: what near_beds keeps for a child's bed sensor
.set BR_SIZE, BR_BEDS + 64

; LV: someone near
.set LV_WHO, 0                  ; WH
.set LV_SEEN, 16                ; u32 0 not looked yet, 1 no, 2 yes
.set LV_SIZE, 24

; ---------------------------------------------------------------- behaviours
; A_*: activities, in the order that decides between equal priorities
.set A_PLAY, 0
.set A_CORE, 1
.set A_REST, 2
.set A_HIDE, 3
.set A_MEET, 4
.set A_IDLE, 5
.set A_PRERAID, 6
.set A_WORK, 7
.set A_PANIC, 8
.set A_RAID, 9

.set BH_RUN, 0                  ; u32
.set BH_END, 8                  ; i64 stops after this time
.set BH_S, 16                   ; 48 bytes of its own
.set BH_VEC, 40                 ; VEC of a type with TY_VEC
.set BH_SIZE, 64

.set TY_START, 0                ; -> w0 1: it runs
.set TY_TICK, 8                 ; -> w0 1: stop. 0 = it is over at its first tick
.set TY_STOP, 16                ; or 0
.set TY_INIT, 24                ; or 0
.set TY_VEC, 32
.set TY_SIZE, 40

.set DF_TY, 0
.set DF_PRIO, 8
.set DF_ACT, 12
.set DF_P, 16                   ; 4 parameters of 4 bytes
.set DF_KIDS, 32                ; DF* of a gate's
.set DF_NK, 40
.set DF_W, 44                   ; weight in its gate
.set DF_IDX, 48                 ; its BH, made at init
.set DF_KID0, 52                ; the BH of its first kid
.set DF_SIZE, 64

.set KD_BASE, 0                 ; DF*
.set KD_N, 8                    ; u32 behaviours, and BHs with the kids'
.set KD_TOTAL, 12
.set KD_ORDER, 16               ; u8[80]
.set KD_SIZE, 96

; f32 as bits, for tables
.set F03, 0x3e99999a
.set F04, 0x3ecccccd
.set F05, 0x3f000000
.set F055, 0x3f0ccccd
.set F06, 0x3f19999a
.set F0625, 0x3f200000
.set F07, 0x3f333333
.set F075, 0x3f400000

; Points of interest. A job site has the number of its profession (P_VAR2)
.set PROF_NITWIT, 11
.set PROF_FARMER, 5
.set POI_HOME, 16
.set POI_MEET, 17
.set CL_POI, 31                 ; class byte of a state
.set CL_BED, 32                 ; name ends with _bed
.set CL_DOOR, 64                ; a door mobs open
.set CL_OPEN, 128               ; a door: open. A bed: occupied
.set CL_OPEN_BIT, 7
.set FI_HELD, 0
.set FI_ACQ, 1
.set FI_HOME, 2
.set FI_MEET, 3

; CD: a place found
.set CD_POS, 0                  ; i32[3]
.set CD_TYPE, 12
.set CD_D2, 16
.set CD_TAKEN, 20
.set CD_SIZE, 24

; PC: the sites of a chunk
.set PC_CH, 0
.set PC_STAMP, 8
.set PC_N, 12
.set PC_PTR, 16                 ; u32 each: type << 24 | index of the block, ascending
.set PC_CAP, 24
.set PC_SIZE, 32
.set PC_DIM, 64

.zerofill __DATA,__bss,vb_pc,PC_DIM*PC_DIM*PC_SIZE,4
.zerofill __DATA,__bss,vb_stamp,4,2
.zerofill __DATA,__bss,vb_ready,4,2
.zerofill __DATA,__bss,vb_cls,8,3               ; u8 by state
.zerofill __DATA,__bss,vb_ncls,4,2
.zerofill __DATA,__bss,vb_oldhook,8,3
.zerofill __DATA,__bss,vb_et,8,3                ; ET records
.zerofill __DATA,__bss,vb_kd,3*KD_SIZE,4
.zerofill __DATA,__bss,vb_cand,VEC_SIZE,3       ; of CD
.zerofill __DATA,__bss,vb_vil,VEC_SIZE,3        ; of i32[3]: sections with a site a villager holds
.set NEAR_CAP, 512
.zerofill __DATA,__bss,vb_ents,NEAR_CAP*8,3
.zerofill __DATA,__bss,vb_dist,NEAR_CAP*8+8,3
.zerofill __DATA,__bss,vb_ids,64,3
.zerofill __DATA,__bss,vb_scare,128,3           ; u32 type, f32 distance squared; ends with type -1
.set I_VILLAGER, 0
.set I_CAT, 4
.set I_GOLEM, 8
.set I_FARMLAND, 12
.set I_OPEN, 16
.set I_CLOSE, 20
.set I_TRADE, 24
.macro VID w, at
    adrp x17, vb_ids@PAGE
    add x17, x17, vb_ids@PAGEOFF
    ldr \w, [x17, #\at]
.endm

; ---- short forms
.macro HAS r, slot
    ldr \r, [x20, #\slot+M_ON]
.endm
.macro CLR slots:vararg
    .irp s, \slots
    str wzr, [x20, #\s+M_ON]
    .endr
.endm
.macro REMEMBER slot            ; for good; the value is written by the caller. Clobbers x9
    mov x9, #NEVER
    str x9, [x20, #\slot+M_TTL]
    mov w9, #1
    str w9, [x20, #\slot+M_ON]
.endm
; A behaviour without registers of its own. Bno and Byes end it
.macro BEG
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro FIN
    ldp x29, x30, [sp], #16
    ret
.endm
.macro LDPOS a, b, c, slot
    add x17, x20, #\slot+M_V
    ldp \a, \b, [x17]
    ldr \c, [x17, #8]
.endm
.macro LRB n                    ; -> w0 of the level's random
    add x0, x24, #LVL_RNG
    mov w1, #\n
    bl _lr_bound
.endm
.macro MRB n                    ; -> w0 of the mob's
    add x0, x19, #EN_RNG
    mov w1, #\n
    bl _lr_bound
.endm
.macro F32 s, bits
    MOV32 w9, \bits
    fmov \s, w9
.endm
.text
Bno:
    mov w0, #0
    FIN
Byes:
    mov w0, #1
    FIN
Eno:
    mov w0, #0
    LEAVE
Eyes:
    mov w0, #1
    LEAVE

; ---------------------------------------------------------------- lists

; vec_push(VEC*, w1 bytes of an element) -> x0 the new element, not zeroed
vec_push:
    ldp w9, w10, [x0, #VEC_N]
    cmp w9, w10
    b.hs 1f
    ldr x11, [x0, #VEC_PTR]
    add w12, w9, #1
    str w12, [x0, #VEC_N]
    umaddl x0, w9, w1, x11
    ret
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov w20, w1
    lsl w9, w10, #1
    mov w11, #4
    cmp w9, w11
    csel w9, w9, w11, hi
    str w9, [x19, #VEC_CAP]
    umull x0, w9, w20
    bl _rt_alloc
    mov x21, x0
    ldr w2, [x19, #VEC_N]
    umull x2, w2, w20
    ldr x1, [x19, #VEC_PTR]
    cbz x2, 2f
    bl _memcpy
2:  ldr x0, [x19, #VEC_PTR]
    bl _rt_free
    str x21, [x19, #VEC_PTR]
    mov x0, x19
    mov w1, w20
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    b vec_push

; vec_free(VEC*)
vec_free:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x0, [x0, #VEC_PTR]
    bl _rt_free
    stp xzr, xzr, [x19]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; vec_find(VEC* of i32[3], w1 x, w2 y, w3 z) -> x0 the element or 0. Leaf: clobbers x9-x13
vec_find:
    ldr x9, [x0, #VEC_PTR]
    ldr w10, [x0, #VEC_N]
1:  cbz w10, 2f
    ldp w11, w12, [x9]
    ldr w13, [x9, #8]
    cmp w11, w1
    ccmp w12, w2, #0, eq
    ccmp w13, w3, #0, eq
    b.eq 3f
    add x9, x9, #12
    sub w10, w10, #1
    b 1b
2:  mov x9, #0
3:  mov x0, x9
    ret

; ---------------------------------------------------------------- places and people

; cls(w0 x, w1 y, w2 z) -> w0 CL_* of the block there
cls:
    stp x29, x30, [sp, #-16]!
    mov w3, w2
    mov w2, w1
    mov w1, w0
    mov x0, x24
    bl _lvl_get
    adrp x9, vb_cls@PAGE
    ldr x9, [x9, vb_cls@PAGEOFF]
    ldrb w0, [x9, w0, uxtw]
    ldp x29, x30, [sp], #16
    ret

; me() -> w4, w5, w6 the block it stands in. Leaf: clobbers d4-d6
me:
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS+16]
    fcvtms w4, d4
    fcvtms w5, d5
    fcvtms w6, d6
    ret

; manh(w0, w1, w2) -> w9 Manhattan distance to its block. Leaf: clobbers w4-w6, d4-d6. Keeps w0-w3
manh:
    mov x10, x30
    bl me
    mov x30, x10
manh2:                              ; the same from w4, w5, w6
    subs w9, w0, w4
    cneg w9, w9, mi
    subs w10, w1, w5
    cneg w10, w10, mi
    add w9, w9, w10
    subs w10, w2, w6
    cneg w10, w10, mi
    add w9, w9, w10
    ret

; dsq(w0, w1, w2, w4, w5, w6) -> x9 squared distance of two blocks. Leaf: clobbers x10
dsq:
    sub w9, w0, w4
    smull x9, w9, w9
    sub w10, w1, w5
    smaddl x9, w10, w10, x9
    sub w10, w2, w6
    smaddl x9, w10, w10, x9
    ret

; closer(w0, w1, w2, d3 distance) -> flags mi: BlockPos.closerToCenterThan its position. Leaf: keeps w0-w3
closer:
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS+16]
closer_at:                          ; the same from d4, d5, d6
    fmov d7, #0.5
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fadd d0, d0, d7
    fadd d1, d1, d7
    fadd d2, d2, d7
    fsub d0, d0, d4
    fsub d1, d1, d5
    fsub d2, d2, d6
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmul d3, d3, d3
    fcmp d0, d3
    ret

; whopos(x0 who) -> x0 const f64[3] its feet, or 0. Leaf
whopos:
    cbz x0, 9f
    cmp x0, #1
    b.ne 1f
    ADR x0, _ai_player + PV_POS
    ret
1:  add x0, x0, #EN_POS
9:  ret

; whod2(x0 who) -> d0 squared distance from its feet to its own. Leaf: keeps x0. who is not 0
whod2:
    mov x10, x30
    mov x11, x0
    bl whopos
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    mov x0, x11
    mov x30, x10
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS+16]
    fsub d0, d0, d4
    fsub d1, d1, d5
    fsub d2, d2, d6
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; isvil(x0 who) -> w0 1: a living villager. Leaf
isvil:
    cmp x0, #1
    b.ls 8f
    ldr w9, [x0, #EN_TYPE]
    VID w10, I_VILLAGER
    ldr w11, [x0, #EN_FLAGS]
    and w11, w11, #EF2_ALIVE
    cmp w9, w10
    csel w0, w11, wzr, eq
    ret
8:  mov w0, #0
    ret

; brof(x0 EN* of a villager) -> x0 its BR* or 0. Leaf
brof:
    ldr x0, [x0, #P_TD]
    cbz x0, 1f
    ldr x0, [x0, #TD_BR]
1:  ret

; ---- the targets of walking and looking

; walk_block(w0 x, w1 y, w2 z, w3 close, s0 speed). Leaf: keeps w0-w3
walk_block:
    add x9, x20, #M_WALK+M_V
    stp w0, w1, [x9]
    str w2, [x20, #M_WALK+M_V+8]
    mov w9, #TK_BLOCK
1:  str w9, [x20, #M_WALK+M_X]
    str s0, [x20, #M_WALK+M_SPEED]
    str w3, [x20, #M_WALK+M_CLOSE]
    REMEMBER M_WALK
    ret
; walk_point(d0, d1, d2, w3 close, s3 speed): the block that holds the point
walk_point:
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    fmov s0, s3
    b walk_block
; walk_who(x0 who, w3 close, w4 1 = its eyes, s0 speed). Leaf: keeps x0
walk_who:
    mov w9, #0
    cmp x0, #1
    b.ls 2f
    ldr w9, [x0, #EN_ID]
2:  str x0, [x20, #M_WALK+M_V+WH_WHO]
    str w9, [x20, #M_WALK+M_V+WH_ID]
    str w4, [x20, #M_WALK+M_EYE]
    mov w9, #TK_WHO
    b 1b
; look_block(w0, w1, w2). Leaf: keeps them
look_block:
    add x9, x20, #M_LOOK+M_V
    stp w0, w1, [x9]
    str w2, [x20, #M_LOOK+M_V+8]
    str wzr, [x20, #M_LOOK+M_X]
    REMEMBER M_LOOK
    ret
; look_who(x0 who): at its eyes. Leaf: keeps x0
look_who:
    mov w10, #TK_WHO
    str w10, [x20, #M_LOOK+M_X]
    str w10, [x20, #M_LOOK+M_EYE]
    mov w10, #M_LOOK
; keep_who(x0 who, w10 slot): remembers someone. Leaf: keeps x0
keep_who:
    add x10, x20, w10, uxtw
    mov w9, #0
    cmp x0, #1
    b.ls 1f
    ldr w9, [x0, #EN_ID]
1:  str x0, [x10, #M_V+WH_WHO]
    str w9, [x10, #M_V+WH_ID]
    mov x9, #NEVER
    str x9, [x10, #M_TTL]
    mov w9, #1
    str w9, [x10, #M_ON]
    ret
; whom(w0 slot) -> x0 who, 0 when it remembers nobody or they are gone
whom:
    add x0, x20, w0, uxtw
    ldr w9, [x0, #M_ON]
    cbz w9, 1f
    add x0, x0, #M_V
    b _ai_who
1:  mov x0, #0
    ret

; trk_block(x0 slot*) -> w9 1 and w0, w1, w2 the block of a walk or look target; w9 0 when it is gone
trk_block:
    ldr w9, [x0, #M_X]
    cmp w9, #TK_WHO
    b.eq 1f
    b.hi 2f
    ldp w10, w1, [x0, #M_V]
    ldr w2, [x0, #M_V+8]
    mov w0, w10
    mov w9, #1
    ret
1:  stp x29, x30, [sp, #-16]!
    add x0, x0, #M_V
    bl _ai_who
    bl whopos
    ldp x29, x30, [sp], #16
    mov w9, #0
    cbz x0, 9f
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    b 3f
2:  ldp d0, d1, [x0, #M_V]
    ldr d2, [x0, #M_V+16]
3:  fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    mov w9, #1
9:  ret

; trk_pos(x0 slot*) -> w0 1 and d0, d1, d2 where to look
trk_pos:
    ldr w9, [x0, #M_X]
    cmp w9, #TK_WHO
    b.eq 1f
    b.hi 2f
    ldp w9, w10, [x0, #M_V]
    ldr w11, [x0, #M_V+8]
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov w0, #1
    ret
2:  ldp d0, d1, [x0, #M_V]
    ldr d2, [x0, #M_V+16]
    mov w0, #1
    ret
1:  stp x29, x30, [sp, #-32-TI_SIZE]!
    mov x29, sp
    ldr w9, [x0, #M_EYE]
    str w9, [sp, #16]
    add x0, x0, #M_V
    bl _ai_who
    add x1, sp, #32
    bl _ai_info
    cbz w0, 9f
    ldp d0, d1, [sp, #32+TI_POS]
    ldr d2, [sp, #32+TI_POS+16]
    ldr d3, [sp, #32+TI_EYEY]
    ldr w9, [sp, #16]
    cmp w9, #0
    fcsel d1, d3, d1, ne
9:  ldp x29, x30, [sp], #32+TI_SIZE
    ret

; reached() -> w0 1: it is as near to its walk target as it wants. MoveToTargetSink.reachedTarget
reached:
    stp x29, x30, [sp, #-16]!
    add x0, x20, #M_WALK
    bl trk_block
    cbz w9, 1f
    bl manh
    ldr w10, [x20, #M_WALK+M_CLOSE]
    cmp w9, w10
    cset w9, le
1:  mov w0, w9
    ldp x29, x30, [sp], #16
    ret

; ---- who it sees

; targetable(x0 who) -> w0 1: Sensor.isEntityTargetable: alive, in range by how visible it is, in sight
targetable:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    cbz x0, 8f
    fmov d16, #1.0
    cmp x0, #1
    b.ne 1f
    ADR x9, _ai_player
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #TIF_ALIVE | TIF_SPECTATOR
    and w10, w10, w11
    cmp w10, #TIF_ALIVE
    b.ne 8f
    ldr d0, [x9, #PV_VIS]
    fcmp d0, #0.0
    fcsel d16, d0, d16, ne
    b 4f
1:  ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 8f                  ; EF2_ALIVE
    tbz w9, #13, 4f                 ; EF2_INVISIBLE: by the armour it wears
    add x10, x0, #EN_EQUIP + 2*SK_SIZE
    mov w11, #4
    mov w12, #0
2:  ldp w13, w14, [x10, #SK_ITEM]
    cmp w13, #0
    ccmp w14, #0, #4, ne
    cinc w12, w12, gt
    add x10, x10, #SK_SIZE
    subs w11, w11, #1
    b.ne 2b
    scvtf s0, w12
    fmov s1, #0.25
    fmul s0, s0, s1
    F32 s1, 0x3dcccccd              ; 0.1
    fmaxnm s0, s0, s1
    fcvt d0, s0
    MOV64 x9, 0x3fe6666666666666    ; 0.7
    fmov d1, x9
    fmul d16, d1, d0
4:  ldr x9, [x19, #EN_AI]
    ldr d0, [x9, #AI_FOLLOW]
    fmul d16, d0, d16
    fmov d1, #2.0
    fmaxnm d16, d16, d1
    fmul d16, d16, d16
    bl whod2
    fcmp d0, d16
    b.hi 8f
    mov x1, x0
    mov x0, x19
    bl _ai_sees
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret

; visible(x0 LV*) -> x0 who when it sees them, else 0. Asked once per look round
visible:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x25, x26, [sp, #16]
    mov x25, x0
    bl _ai_who
    mov x26, x0
    cbz x0, 9f
    ldr w9, [x25, #LV_SEEN]
    cbnz w9, 1f
    bl targetable
    add w9, w0, #1
    str w9, [x25, #LV_SEEN]
1:  cmp w9, #2
    csel x0, x26, xzr, eq
9:  ldp x25, x26, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; sees(x0 who) -> w0 1: NearestVisibleLivingEntities.contains
sees:
    HAS w9, M_VIS
    cbz w9, 8f
    cbz x0, 8f
    ldr x9, [x20, #BR_LIV+VEC_PTR]
    ldr w10, [x20, #BR_LIV+VEC_N]
1:  cbz w10, 8f
    ldr x11, [x9, #LV_WHO]
    cmp x11, x0
    b.eq 2f
    add x9, x9, #LV_SIZE
    sub w10, w10, #1
    b 1b
2:  stp x29, x30, [sp, #-16]!
    mov x0, x9
    bl visible
    cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    ret

; nearest(x0 pred(x0 who, w1 arg) -> w0, w1 arg) -> x0 the nearest it sees that pred takes, or 0
nearest:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x25, x26, [sp, #16]
    stp x27, x28, [sp, #32]
    mov x25, x0
    mov w26, w1
    HAS w9, M_VIS
    cbz w9, 8f
    ldr x27, [x20, #BR_LIV+VEC_PTR]
    ldr w28, [x20, #BR_LIV+VEC_N]
1:  cbz w28, 8f
    mov x0, x27
    bl _ai_who
    cbz x0, 2f
    mov w1, w26
    blr x25
    cbz w0, 2f
    mov x0, x27
    bl visible
    cbnz x0, 9f
2:  add x27, x27, #LV_SIZE
    sub w28, w28, #1
    b 1b
8:  mov x0, #0
9:  ldp x25, x26, [sp, #16]
    ldp x27, x28, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; Predicates: w1 LK_*, in bits 8.. the squared distance or 0 for any
.set LK_VILLAGER, 0
.set LK_CAT, 1
.set LK_PLAYER, 2
.set LK_CATEGORY, 16            ; + MobCategory ordinal
.set LK_D64, 64<<8
is_kind:
    lsr w9, w1, #8
    and w1, w1, #255
    cbz w9, 1f
    mov x16, x30
    scvtf d16, w9
    bl whod2
    mov x30, x16
    fcmp d0, d16
    b.hi 8f
1:  cmp w1, #LK_PLAYER
    b.eq 7f
    cmp x0, #1
    b.eq 8f
    ldr w9, [x0, #EN_TYPE]
    cmp w1, #LK_CATEGORY
    b.hs 3f
    ADR x10, vb_ids
    ldr w10, [x10, w1, uxtw #2]     ; I_VILLAGER, I_CAT
    b 4f
3:  sub w1, w1, #LK_CATEGORY
    adrp x10, vb_et@PAGE
    ldr x10, [x10, vb_et@PAGEOFF]
    add x10, x10, x9, lsl #6        ; ET_SIZE
    ldrb w9, [x10, #ET_CATEGORY]
    mov w10, w1
4:  cmp w9, w10
    cset w0, eq
    ret
7:  cmp x0, #1
    cset w0, eq
    ret
8:  mov w0, #0
    ret
; for the monster sensor
is_scary:
    cmp x0, #1
    b.ls 8f
    ldr w9, [x0, #EN_TYPE]
    ADR x10, vb_scare
1:  ldr w11, [x10], #8
    tbnz w11, #31, 8f
    cmp w11, w9
    b.ne 1b
    ldur s16, [x10, #-4]
    fcvt d16, s16
    mov x16, x30
    bl whod2
    mov x30, x16
    fcmp d0, d16
    cset w0, ls
    ret
8:  mov w0, #0
    ret

; ---------------------------------------------------------------- job sites, beds and bells

; poi_of(w0 x, w1 y, w2 z) -> w0 its type or 0
poi_of:
    stp x29, x30, [sp, #-16]!
    bl cls
    and w0, w0, #CL_POI
    ldp x29, x30, [sp], #16
    ret

; poi_mask(w0 FI_*) -> w0 the types it takes, one bit each. villager_jobs.rs poi_matches. Leaf
poi_mask:
    mov w9, #1
    cmp w0, #FI_HOME
    b.lo 1f
    add w0, w0, #POI_HOME-FI_HOME
    lsl w0, w9, w0
    ret
1:  ldr x10, [x19, #P_TD]
    cbz x10, 2f
    ldr w10, [x10, #TD_FLAGS]
    tbnz w10, #2, 8f                ; TDF_FOREIGN: no vanilla job
2:  ldrb w10, [x19, #P_VAR2]
    cmp w10, #PROF_NITWIT
    b.eq 8f
    cbz w10, 3f
    lsl w0, w9, w10
    ret
3:  cbz w0, 8f                      ; FI_HELD
    mov w0, #0x77fe                 ; every job but the nitwit's
    ret
8:  mov w0, #0
    ret

; sites(w1 cx, w2 cz) -> x0 u32 list, w1 its length
sites:
    ENTER
    mov w19, w1
    mov w20, w2
    mov x0, x24
    bl _lvl_chunk
    cbz x0, 9f
    mov x21, x0
    and w9, w19, #PC_DIM-1
    and w10, w20, #PC_DIM-1
    add w9, w10, w9, lsl #6
    ADR x22, vb_pc
    add x22, x22, x9, lsl #5
    ldr x9, [x22, #PC_CH]
    cmp x9, x21
    b.ne 1f
    ldr w9, [x22, #PC_STAMP]
    ldr w10, [x21, #CH_POI]
    cmp w9, w10
    b.ne 1f
    cbnz w9, 8f
1:  ldr w9, [x21, #CH_STATE]
    cmp w9, #CS_GENERATED
    b.lo 9f
    str x21, [x22, #PC_CH]
    ADR x10, vb_stamp
    ldr w9, [x10]
    add w9, w9, #1
    cmp w9, #0
    csinc w9, w9, wzr, ne
    str w9, [x10]
    str w9, [x22, #PC_STAMP]
    str w9, [x21, #CH_POI]
    str wzr, [x22, #PC_N]
    ; every block up to the highest one
    adrp x23, vb_cls@PAGE
    ldr x23, [x23, vb_cls@PAGEOFF]
    ldr w9, [x21, #CH_MAXY]
    ldp w10, w11, [x24, #LVL_MINY]
    sub w9, w9, w10
    add w9, w9, #1
    cmp w9, w11
    csel w9, w9, w11, lt
    cmp w9, #0
    b.le 8f
    lsl w26, w9, #6                 ; groups of four
    add x25, x21, #CH_BLOCKS
    mov w27, #0
    mov w28, #CL_POI
2:  ldr x9, [x25], #8
    cbz x9, 4f
    and w10, w9, #0xffff
    ubfx x11, x9, #16, #16
    ubfx x12, x9, #32, #16
    lsr x13, x9, #48
    ldrb w10, [x23, x10]
    ldrb w11, [x23, x11]
    ldrb w12, [x23, x12]
    ldrb w13, [x23, x13]
    orr w14, w10, w11
    orr w15, w12, w13
    orr w14, w14, w15
    tst w14, w28
    b.eq 4f
    sub x20, x25, #8
    mov w19, #0
3:  ldrh w9, [x20, w19, uxtw #1]
    ldrb w9, [x23, x9]
    ands w9, w9, #CL_POI
    b.eq 5f
    add w10, w19, w27, lsl #2
    orr w9, w10, w9, lsl #24
    str w9, [sp, #-16]!
    add x0, x22, #PC_PTR
    bl site_push
    ldr w9, [sp], #16
    str w9, [x0]
5:  add w19, w19, #1
    cmp w19, #4
    b.ne 3b
4:  add w27, w27, #1
    cmp w27, w26
    b.ne 2b
8:  ldr x0, [x22, #PC_PTR]
    ldr w1, [x22, #PC_N]
    LEAVE
9:  mov x0, #0
    mov w1, #0
    LEAVE
; site_push(x22 PC*) -> x0 room for one more: a VEC on the stack, because PC keeps the count elsewhere
site_push:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x9, [x22, #PC_PTR]
    ldr w10, [x22, #PC_N]
    ldr w11, [x22, #PC_CAP]
    str x9, [sp, #16]
    stp w10, w11, [sp, #24]
    add x0, sp, #16
    mov w1, #4
    bl vec_push
    ldr x9, [sp, #16]
    ldp w10, w11, [sp, #24]
    str x9, [x22, #PC_PTR]
    str w10, [x22, #PC_N]
    str w11, [x22, #PC_CAP]
    ldp x29, x30, [sp], #32
    ret

; places(w0 mask of types, w1 radius): every such site within the radius of its block into vb_cand, chunk by
; chunk, z before x, and in a chunk by y, z, x. No look at who has it
places:
    ENTER 32
    mov w21, w0
    mov w22, w1
    ADR x9, vb_cand
    str wzr, [x9, #VEC_N]
    bl me
    stp w4, w5, [sp]
    str w6, [sp, #8]
    sub w25, w6, w22
    asr w25, w25, #4                ; cz
    add w26, w6, w22
    asr w26, w26, #4
1:  ldr w9, [sp]
    sub w27, w9, w22
    asr w27, w27, #4                ; cx
    add w28, w9, w22
    asr w28, w28, #4
2:  mov w1, w27
    mov w2, w25
    bl sites
    cbz w1, 5f
    mov x23, x0
    mov w20, w1
3:  ldr w9, [x23], #4
    lsr w10, w9, #24
    lsr w11, w21, w10
    tbz w11, #0, 4f
    and w0, w9, #15
    add w0, w0, w27, lsl #4
    ubfx w2, w9, #4, #4
    add w2, w2, w25, lsl #4
    ubfx w1, w9, #8, #9
    ldr w12, [x24, #LVL_MINY]
    add w1, w1, w12
    ldp w4, w5, [sp]
    ldr w6, [sp, #8]
    mov w12, w10
    bl dsq
    umull x10, w22, w22
    cmp x9, x10
    b.hi 4f
    stp w0, w1, [sp, #16]
    stp w2, w12, [sp, #24]
    mov x19, x9
    ADR x0, vb_cand
    mov w1, #CD_SIZE
    bl vec_push
    ldp x9, x10, [sp, #16]
    stp x9, x10, [x0]
    stp w19, wzr, [x0, #CD_D2]
4:  subs w20, w20, #1
    b.ne 3b
5:  add w27, w27, #1
    cmp w27, w28
    b.le 2b
    add w25, w25, #1
    cmp w25, w26
    b.le 1b
    LEAVE

; free_places(w0 mask, w1 radius) -> x0 CD*, w1 how many: those with room for one more, nearest first.
; villager_brain.rs pois_in_range
free_places:
    ENTER
    bl places
    ADR x25, vb_cand
    ldr w9, [x25, #VEC_N]
    cbz w9, 9f
    mov x0, x24
    ADR x1, count_taken
    mov x2, x25
    bl _ent_each
    ldr x26, [x25, #VEC_PTR]
    ldr w27, [x25, #VEC_N]
    mov w28, #0                     ; kept
    mov x21, x26
1:  ldr w9, [x21, #CD_TYPE]
    ldr w10, [x21, #CD_TAKEN]
    mov w11, #1
    mov w12, #32
    cmp w9, #POI_MEET
    csel w11, w12, w11, eq
    cmp w10, w11
    b.hs 4f
    ; into its place among the kept ones; equally near ones stay in order
    ldp x9, x10, [x21]
    ldr x11, [x21, #16]
    mov w12, #CD_SIZE
    umaddl x13, w28, w12, x26
    mov w14, w28
2:  cbz w14, 3f
    ldur w15, [x13, #CD_D2-CD_SIZE]
    cmp w15, w11
    b.ls 3f
    ldp x15, x16, [x13, #-CD_SIZE]
    stp x15, x16, [x13]
    ldur x15, [x13, #16-CD_SIZE]
    str x15, [x13, #16]
    sub x13, x13, #CD_SIZE
    sub w14, w14, #1
    b 2b
3:  stp x9, x10, [x13]
    str x11, [x13, #16]
    add w28, w28, #1
4:  add x21, x21, #CD_SIZE
    subs w27, w27, #1
    b.ne 1b
    str w28, [x25, #VEC_N]
9:  ldr x0, [x25, #VEC_PTR]
    ldr w1, [x25, #VEC_N]
    LEAVE

; count_taken(EN*, VEC* of CD): a villager's places among the candidates
count_taken:
    stp x29, x30, [sp, #-16]!
    mov x16, x0
    bl isvil
    cbz w0, 9f
    mov x0, x16
    bl brof
    cbz x0, 9f
    mov w8, #0
1:  add x9, x0, #BR_M
    add x9, x9, x8, lsl #6          ; M_SIZE
    ldr w10, [x9, #M_ON]
    cbz w10, 4f
    ldp w10, w11, [x9, #M_V]
    ldr w12, [x9, #M_V+8]
    ; a place whose block went away takes nobody's
    ldr w13, [x0, #BR_NREL]
    add x14, x0, #BR_REL
2:  cbz w13, 3f
    ldp w15, w17, [x14], #8
    ldr w7, [x14], #4
    sub w13, w13, #1
    cmp w15, w10
    ccmp w17, w11, #0, eq
    ccmp w7, w12, #0, eq
    b.ne 2b
    b 4f
3:  ldr x13, [x1, #VEC_PTR]
    ldr w14, [x1, #VEC_N]
5:  ldp w15, w17, [x13]
    ldr w7, [x13, #8]
    cmp w15, w10
    ccmp w17, w11, #0, eq
    ccmp w7, w12, #0, eq
    b.ne 6f
    ldr w15, [x13, #CD_TAKEN]
    add w15, w15, #1
    str w15, [x13, #CD_TAKEN]
6:  add x13, x13, #CD_SIZE
    subs w14, w14, #1
    b.ne 5b
4:  add w8, w8, #1
    cmp w8, #4
    b.ne 1b
9:  ldp x29, x30, [sp], #16
    ret

; released(x0 BR*, w1, w2, w3) -> x0 its entry in BR_REL or 0. Leaf
released:
    ldr w9, [x0, #BR_NREL]
    add x10, x0, #BR_REL
1:  cbz w9, 2f
    ldp w11, w12, [x10]
    ldr w13, [x10, #8]
    cmp w11, w1
    ccmp w12, w2, #0, eq
    ccmp w13, w3, #0, eq
    b.eq 3f
    add x10, x10, #12
    sub w9, w9, #1
    b 1b
2:  mov x10, #0
3:  mov x0, x10
    ret
; unrelease(x20, x0 entry or 0): takes it out. Leaf
unrelease:
    cbz x0, 9f
    ldr w9, [x20, #BR_NREL]
    sub w9, w9, #1
    str w9, [x20, #BR_NREL]
    add x10, x20, #BR_REL
    mov w11, #12
    umaddl x10, w9, w11, x10
    ldr x11, [x10]
    ldr w12, [x10, #8]
    str x11, [x0]
    str w12, [x0, #8]
9:  ret

; Slot 9 of _lvl_hooks: (LVL*, w1 x, w2 y, w3 z, w4 old state, w5 new state, w6 flags)
vb_changed:
    adrp x9, vb_cls@PAGE
    ldr x9, [x9, vb_cls@PAGEOFF]
    ADR x10, vb_ncls
    ldr w10, [x10]
    cmp w4, w10
    ccmp w5, w10, #2, lo
    b.hs 8f
    ldrb w11, [x9, w4, uxtw]
    ldrb w12, [x9, w5, uxtw]
    and w11, w11, #CL_POI
    and w12, w12, #CL_POI
    cmp w11, w12
    b.eq 8f
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    stp x4, x5, [sp, #48]
    str w6, [sp, #52]               ; the states are 32 bits each
    asr w1, w1, #4
    asr w2, w3, #4
    str w11, [sp, #60]
    bl _lvl_chunk
    cbz x0, 1f
    str wzr, [x0, #CH_POI]
1:  ldr w11, [sp, #60]
    cbz w11, 2f
    ldr x0, [sp, #16]
    ADR x1, forget_place
    add x2, sp, #24                 ; x1 = x, then y and z as 64 bits
    bl _ent_each
2:  ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldr w4, [sp, #48]
    ldr w5, [sp, #56]
    ldr w6, [sp, #52]
    ldp x29, x30, [sp], #64
8:  adrp x9, vb_oldhook@PAGE
    ldr x9, [x9, vb_oldhook@PAGEOFF]
    cbz x9, 9f
    br x9
9:  ret
; forget_place(EN*, const u64 pos[3]): villager_brain.rs release_removed_pois
forget_place:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov x16, x0
    bl isvil
    cbz w0, 9f
    mov x0, x16
    bl brof
    cbz x0, 9f
    mov x20, x0
    mov x14, x1
    ldr w1, [x14]
    ldr w2, [x14, #8]
    ldr w3, [x14, #16]
    mov w15, #0
1:  add x9, x20, #BR_M
    add x9, x9, x15, lsl #6
    ldr w10, [x9, #M_ON]
    cbz w10, 2f
    ldp w10, w11, [x9, #M_V]
    ldr w12, [x9, #M_V+8]
    cmp w10, w1
    ccmp w11, w2, #0, eq
    ccmp w12, w3, #0, eq
    b.ne 2f
    mov x0, x20
    bl released
    cbnz x0, 9f
    ldr w9, [x20, #BR_NREL]
    cmp w9, #4
    b.hs 9f
    add w10, w9, #1
    str w10, [x20, #BR_NREL]
    add x10, x20, #BR_REL
    mov w11, #12
    umaddl x10, w9, w11, x10
    stp w1, w2, [x10]
    str w3, [x10, #8]
    b 9f
2:  add w15, w15, #1
    cmp w15, #4
    b.ne 1b
9:  ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---- the village: the sections (16 blocks each way) with a site that a villager holds (village_index.rs)

; villages(): fills vb_vil
villages:
    stp x29, x30, [sp, #-16]!
    ADR x2, vb_vil
    str wzr, [x2, #VEC_N]
    mov x0, x24
    ADR x1, add_village
    bl _ent_each
    ldp x29, x30, [sp], #16
    ret
add_village:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x24, [sp, #32]
    mov x19, x1
    mov x20, x0
    bl isvil
    cbz w0, 9f
    ldr x24, [x20, #EN_LEVEL]
    mov x0, x20
    bl brof
    cbz x0, 9f
    add x20, x0, #BR_M
    mov w21, #4
1:  ldr w9, [x20, #M_ON]
    cbz w9, 2f
    ldp w0, w1, [x20, #M_V]
    ldr w2, [x20, #M_V+8]
    bl poi_of
    cbz w0, 2f
    ldp w1, w2, [x20, #M_V]
    ldr w3, [x20, #M_V+8]
    asr w1, w1, #4
    asr w2, w2, #4
    asr w3, w3, #4
    stp w1, w2, [sp, #48]
    str w3, [sp, #56]
    mov x0, x19
    bl vec_find
    cbnz x0, 2f
    mov x0, x19
    mov w1, #12
    bl vec_push
    ldr x9, [sp, #48]
    ldr w10, [sp, #56]
    str x9, [x0]
    str w10, [x0, #8]
2:  add x20, x20, #M_SIZE
    subs w21, w21, #1
    b.ne 1b
9:  ldp x19, x20, [sp, #16]
    ldp x21, x24, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

; to_village(w0, w1, w2 section) -> w9 sections to the nearest of them, at most 7. Leaf: keeps w0-w8
to_village:
    ADR x10, vb_vil
    ldr w11, [x10, #VEC_N]
    ldr x10, [x10, #VEC_PTR]
    mov w9, #7
1:  cbz w11, 2f
    ldp w12, w13, [x10]
    ldr w14, [x10, #8]
    subs w12, w12, w0
    cneg w12, w12, mi
    subs w13, w13, w1
    cneg w13, w13, mi
    subs w14, w14, w2
    cneg w14, w14, mi
    cmp w12, w13
    csel w12, w12, w13, gt
    cmp w12, w14
    csel w12, w12, w14, gt
    cmp w12, w9
    csel w9, w12, w9, lt
    add x10, x10, #12
    sub w11, w11, #1
    b 1b
2:  ret

; ---- for raids, sieges and cats: what counts as a village
; _vil_sections(LVL*, w1 x, w2 y, w3 z block) -> w0 0..7: sections to the nearest one with a place that a living
; villager holds, 7 = none within 6. "A village" is <= 1
FN _vil_sections
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x24, [sp, #16]
    stp w1, w2, [sp, #24]
    str w3, [sp, #32]
    mov x24, x0
    bl villages
    ldp w0, w1, [sp, #24]
    ldr w2, [sp, #32]
    asr w0, w0, #4
    asr w1, w1, #4
    asr w2, w2, #4
    bl to_village
    mov w0, w9
    ldr x24, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _vil_centers(LVL*, x1 i32 out[][3], w2 cap) -> w0 how many sections have such a place, also when that is more
; than cap; the first cap of them are in out, in section coordinates, each once
FN _vil_centers
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x24, [sp, #16]
    stp x1, x2, [sp, #24]
    mov x24, x0
    bl villages
    ldp x1, x2, [sp, #24]
    ADR x9, vb_vil
    ldr w0, [x9, #VEC_N]
    ldr x9, [x9, #VEC_PTR]
    cmp w0, w2
    csel w10, w0, w2, lo
1:  cbz w10, 2f
    ldr x11, [x9], #8
    ldr w12, [x9], #4
    str x11, [x1], #8
    str w12, [x1], #4
    sub w10, w10, #1
    b 1b
2:  ldr x24, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _vil_bell(LVL*, w1 x, w2 y, w3 z): a bell rang there: the villagers within 32 blocks have heard it
; (BellBlockEntity.updateEntities)
FN _vil_bell
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str w3, [sp, #24]
    ldr x9, [x0, #LVL_TIME]
    str x9, [sp, #32]
    ADR x1, hear
    add x2, sp, #16
    bl _ent_each
    ldp x29, x30, [sp], #48
    ret
hear:                               ; (EN*, x1 {i32 x, y, z, i64 now at 16})
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x21, x1
    bl isvil
    cbz w0, 9f
    ldp w0, w1, [x21]
    ldr w2, [x21, #8]
    mov x9, #32
    scvtf d3, x9
    bl closer
    b.pl 9f
    mov x0, x19
    bl brof
    cbz x0, 9f
    mov x20, x0
    ldr x9, [x21, #16]
    str x9, [x20, #M_BELL+M_V]
    REMEMBER M_BELL
9:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _vil_pois(LVL*, w1 x, w2 y, w3 z, x4 i32 out[][3], w5 cap) -> w0 how many held places lie within 64 blocks,
; each once, at most cap (villager_brain.rs occupied_pois_in_range)
.set VP_X, 0
.set VP_Y, 4
.set VP_Z, 8
.set VP_CAP, 12
.set VP_OUT, 16
.set VP_N, 24
.set VP_R2, 28
FN _vil_pois
    mov w6, #64
pois_in:                            ; the same with w6 the radius
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w1, w2, [sp, #16+VP_X]
    stp w3, w5, [sp, #16+VP_Z]
    str x4, [sp, #16+VP_OUT]
    mul w6, w6, w6
    stp wzr, w6, [sp, #16+VP_N]
    ADR x1, add_poi
    add x2, sp, #16
    bl _ent_each
    ldr w0, [sp, #16+VP_N]
    ldp x29, x30, [sp], #48
    ret
add_poi:
    ENTER
    mov x19, x1
    mov x20, x0
    bl isvil
    cbz w0, 9f
    ldr x24, [x20, #EN_LEVEL]
    mov x0, x20
    bl brof
    cbz x0, 9f
    add x20, x0, #BR_M
    mov w21, #4
1:  ldr w9, [x20, #M_ON]
    cbz w9, 8f
    ldp w22, w23, [x20, #M_V]
    ldr w25, [x20, #M_V+8]
    ldp w9, w10, [x19, #VP_X]
    ldr w11, [x19, #VP_Z]
    sub w9, w22, w9
    sub w10, w23, w10
    sub w11, w25, w11
    smull x9, w9, w9
    smaddl x9, w10, w10, x9
    smaddl x9, w11, w11, x9
    ldr w10, [x19, #VP_R2]
    cmp x9, x10
    b.gt 8f
    mov w0, w22
    mov w1, w23
    mov w2, w25
    bl poi_of
    cbz w0, 8f
    ldr x9, [x19, #VP_OUT]
    ldr w10, [x19, #VP_N]
    mov w11, w10
2:  cbz w11, 3f
    ldp w12, w13, [x9]
    ldr w14, [x9, #8]
    cmp w12, w22
    ccmp w13, w23, #0, eq
    ccmp w14, w25, #0, eq
    b.eq 8f
    add x9, x9, #12
    sub w11, w11, #1
    b 2b
3:  ldr w11, [x19, #VP_CAP]
    cmp w10, w11
    b.hs 9f
    stp w22, w23, [x9]
    str w25, [x9, #8]
    add w10, w10, #1
    str w10, [x19, #VP_N]
8:  add x20, x20, #M_SIZE
    subs w21, w21, #1
    b.ne 1b
9:  LEAVE

; ---------------------------------------------------------------- the clock and the activity

; now_act() -> w0 A_* of the time of day: the villager_activity and baby_villager_activity timelines. Leaf
now_act:
    ldr x9, [x24, #LVL_DAYTIME]
    mov x10, #24000
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cmp x9, #0
    add x11, x9, x10
    csel x9, x11, x9, lt
    adrp x10, Ladult@PAGE
    add x10, x10, Ladult@PAGEOFF
    ldr w11, [x20, #BR_KIND]
    add x12, x10, #Lbaby-Ladult
    cmp w11, #0
    csel x10, x12, x10, eq
1:  ldp w11, w0, [x10], #8
    cmp w9, w11
    b.hs 1b
    ret
.section __TEXT,__const
.p2align 2
Ladult: .long 10, A_REST, 2000, A_IDLE, 9000, A_WORK, 11000, A_MEET, 12000, A_IDLE, 24000, A_REST
Lbaby:  .long 10, A_REST, 3000, A_IDLE, 6000, A_PLAY, 10000, A_IDLE, 12000, A_PLAY, 24000, A_REST
.text

; set_act(w0 A_*): Brain.setActiveActivityIfPossible. Leaf
set_act:
    ldr w9, [x20, #BR_KIND]
    cmp w0, #A_WORK
    b.ne 1f
    cbz w9, 8f
    HAS w10, M_JOB
    cbz w10, 8f
1:  cmp w0, #A_PLAY
    b.ne 2f
    cbnz w9, 8f
2:  cmp w0, #A_MEET
    b.ne 9f
    HAS w10, M_MEET
    cbnz w10, 9f
8:  ldr w0, [x20, #BR_DEF]
9:  str w0, [x20, #BR_ACT]
    ret

; by_clock(): Brain.updateActivityFromSchedule
by_clock:
    ldr x9, [x20, #BR_SCHED]
    sub x9, x23, x9
    cmp x9, #20
    b.le 9f
    str x23, [x20, #BR_SCHED]
    stp x29, x30, [sp, #-16]!
    bl now_act
    ldp x29, x30, [sp], #16
    ldr w9, [x20, #BR_ACT]
    cmp w0, w9
    b.ne set_act
9:  ret

; ---------------------------------------------------------------- sensors
.section __TEXT,__const
.p2align 2
Lrates: .long 20, 20, 20, 20, 20, 20, 20, 40, 200
.section __DATA,__const
.p2align 3
Lsense: .quad se_living, se_players, se_items, se_bed, se_hurt, se_monster, se_babies, se_sites, se_golem
.text
sensors:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x25, [sp, #16]
    mov w25, #0
1:  add x9, x20, #BR_SENS
    ldr w10, [x9, w25, uxtw #2]
    sub w10, w10, #1
    adrp x11, Lrates@PAGE
    add x11, x11, Lrates@PAGEOFF
    ldr w11, [x11, w25, uxtw #2]
    cmp w10, #0
    csel w11, w11, w10, le
    str w11, [x9, w25, uxtw #2]
    b.gt 2f
    ADR x9, Lsense
    ldr x9, [x9, w25, uxtw #3]
    blr x9
2:  add w25, w25, #1
    cmp w25, #9
    b.ne 1b
    ldr x25, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; the player is here, and which TIF_* bits it has -> w9, 0 when there is none in this level. Leaf
player_here:
    ADR x10, _ai_player
    ldr w9, [x10, #PV_FLAGS]
    tst w9, #TIF_PRESENT
    csel w9, w9, wzr, ne
    ldr x11, [x10, #PV_LEVEL]
    cbz x11, 1f
    cmp x11, x24
    csel w9, w9, wzr, eq
1:  ret

; NearestLivingEntitySensor: everyone alive whose box meets the follow range, nearest first
se_living:
    ENTER 48
    ldr x9, [x19, #EN_AI]
    ldr d3, [x9, #AI_FOLLOW]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s4, s5, [x19, #EN_WIDTH]
    fmov s6, #0.5
    fmul s4, s4, s6
    fcvt d4, s4
    fcvt d5, s5
    fsub d6, d0, d4
    fsub d6, d6, d3
    fsub d7, d1, d3
    stp d6, d7, [sp]
    fsub d6, d2, d4
    fsub d6, d6, d3
    fadd d7, d0, d4
    fadd d7, d7, d3
    stp d6, d7, [sp, #16]
    fadd d6, d1, d5
    fadd d6, d6, d3
    fadd d7, d2, d4
    fadd d7, d7, d3
    stp d6, d7, [sp, #32]
    str wzr, [x20, #BR_LIV+VEC_N]
    mov x0, x24
    mov x1, sp
    ADR x2, vb_ents
    mov w3, #NEAR_CAP
    bl _ent_in_box
    mov w25, w0
    ADR x26, vb_ents
    adrp x27, vb_et@PAGE
    ldr x27, [x27, vb_et@PAGEOFF]
1:  cbz w25, 3f
    sub w25, w25, #1
    ldr x28, [x26], #8
    cmp x28, x19
    b.eq 1b
    ldr w9, [x28, #EN_FLAGS]
    mov w10, #EF2_ALIVE | EF2_REMOVED
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 1b
    ldr w9, [x28, #EN_TYPE]
    add x9, x27, x9, lsl #6
    ldr s0, [x9, #ET_HEALTH]        ; only living things have health
    fcmp s0, #0.0
    b.le 1b
    mov x0, x28
    bl near_add
    b 1b
3:  bl player_here
    tbz w9, #0, 4f                  ; TIF_ALIVE
    ADR x9, _ai_player + PV_BOX     ; min x y z, max x y z, as sp
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    ldp d4, d5, [x9, #32]
    ldp d16, d17, [sp]
    ldp d18, d19, [sp, #16]
    ldp d20, d21, [sp, #32]
    fcmp d0, d19
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 4f
    fcmp d3, d16
    fccmp d4, d17, #4, gt
    fccmp d5, d18, #4, gt
    b.le 4f
    mov x0, #1
    bl near_add
4:  REMEMBER M_VIS
    REMEMBER M_MOBS
    ldr w9, [x20, #BR_LIV+VEC_N]
    cbnz w9, 5f
    CLR M_MOBS
5:  LEAVE
; near_add(x0 who): into BR_LIV by distance, vb_dist beside it
near_add:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl whod2
    str d0, [sp, #24]
    add x0, x20, #BR_LIV
    mov w1, #LV_SIZE
    bl vec_push
    ldr d0, [sp, #24]
    ldr w9, [x20, #BR_LIV+VEC_N]
    sub w9, w9, #1
    ADR x10, vb_dist
1:  cbz w9, 2f
    sub w11, w9, #1
    ldr d1, [x10, w11, uxtw #3]
    fcmp d1, d0
    b.ls 2f
    str d1, [x10, w9, uxtw #3]
    ldp x12, x13, [x0, #-LV_SIZE]
    ldur x14, [x0, #16-LV_SIZE]
    stp x12, x13, [x0]
    str x14, [x0, #16]
    sub x0, x0, #LV_SIZE
    mov w9, w11
    b 1b
2:  str d0, [x10, w9, uxtw #3]
    str xzr, [x0, #LV_SEEN]
    ldr x1, [sp, #16]
    bl _ai_remember
    ldp x29, x30, [sp], #32
    ret

; PlayerSensor
se_players:
    stp x29, x30, [sp, #-16]!
    CLR M_NPLAYERS, M_VPLAYER, M_APLAYER
    bl player_here
    cbz w9, 9f
    tst w9, #TIF_SPECTATOR | TIF_HIDDEN
    b.ne 9f
    mov x0, #1
    bl whod2
    ldr x9, [x19, #EN_AI]
    ldr d1, [x9, #AI_FOLLOW]
    fmul d1, d1, d1
    fcmp d0, d1
    b.pl 9f
    mov w10, #M_NPLAYERS
    bl keep_who
    bl targetable
    cbz w0, 9f
    mov x0, #1
    mov w10, #M_VPLAYER
    bl keep_who
    mov x0, x19
    mov x1, #1
    fmov d0, #16.0
    bl _ai_can_target
    cbz w0, 9f
    mov x0, #1
    mov w10, #M_APLAYER
    bl keep_who
9:  ldp x29, x30, [sp], #16
    ret

se_items:
    mov w9, #1
    str w9, [x20, #BR_ITEMS]
    ret

; NearestBedSensor is for babies, which do not jump on beds yet: only its draw
se_bed:
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #7, 1f                 ; EF2_BABY
    ret
1:  ENTER
    mov w0, #1 << POI_HOME
    mov w1, #48
    bl places
    add x21, x20, #BR_BEDS
    bl near_beds
    cbz x0, 9f
    ldp w10, w11, [x0, #PH_TARGET]
    ldr w12, [x0, #PH_TARGET+8]
    ADR x9, vb_cand                 ; an older path may lead elsewhere
    ldr w13, [x9, #VEC_N]
    ldr x9, [x9, #VEC_PTR]
2:  cbz w13, 9f
    ldp w14, w15, [x9]
    ldr w16, [x9, #8]
    add x9, x9, #CD_SIZE
    sub w13, w13, #1
    cmp w14, w10
    ccmp w15, w11, #0, eq
    ccmp w16, w12, #0, eq
    b.ne 2b
    add x9, x20, #M_BED+M_V
    stp w10, w11, [x9]
    str w12, [x9, #8]
    REMEMBER M_BED
9:  LEAVE

; HurtBySensor: the last hit, for 40 ticks, and who it was until they are dead
se_hurt:
    stp x29, x30, [sp, #-16]!
    CLR M_HURT
    ldr x9, [x19, #EN_AI]
    ldr w10, [x9, #AI_LASTDMG]
    tbnz w10, #31, 2f
    ldr w10, [x9, #AI_LASTDMGAGE]
    ldr w11, [x19, #EN_AGE]
    sub w11, w11, w10
    cmp w11, #40
    b.gt 2f
    ldr w11, [x9, #AI_HURTBYAGE]
    add x0, x9, #AI_HURTBY
    sxtw x9, w10
    str x9, [x20, #M_HURT+M_V]
    REMEMBER M_HURT
    cmp w10, w11
    b.ne 2f
    bl _ai_who
    cbz x0, 2f
    mov w10, #M_HURTBY
    bl keep_who
2:  mov w0, #M_HURTBY
    bl whom
    cbz x0, 3f
    bl alive
    cbnz w0, 4f
3:  CLR M_HURTBY
4:  ldp x29, x30, [sp], #16
    ret
; alive(x0 who, not 0) -> w0. Leaf
alive:
    cmp x0, #1
    b.ne 1f
    ADR x0, _ai_player
    ldr w0, [x0, #PV_FLAGS]
    and w0, w0, #TIF_ALIVE
    ret
1:  ldr w0, [x0, #EN_FLAGS]
    and w0, w0, #EF2_ALIVE
    ret

; VillagerHostilesSensor
se_monster:
    stp x29, x30, [sp, #-16]!
    ADR x0, is_scary
    bl nearest
    CLR M_HOSTILE
    cbz x0, 1f
    mov w10, #M_HOSTILE
    bl keep_who
1:  ldp x29, x30, [sp], #16
    ret

; VillagerBabiesSensor
se_babies:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x25, x26, [sp, #16]
    str wzr, [x20, #BR_BABIES+VEC_N]
    CLR M_BABIES
    HAS w9, M_VIS
    cbz w9, 9f
    ldr x25, [x20, #BR_LIV+VEC_PTR]
    ldr w26, [x20, #BR_LIV+VEC_N]
1:  cbz w26, 9f
    mov x0, x25
    bl _ai_who
    cmp x0, #1
    b.ls 2f
    ldr w9, [x0, #EN_TYPE]
    VID w10, I_VILLAGER
    cmp w9, w10
    b.ne 2f
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #7, 2f                  ; EF2_BABY
    mov x0, x25
    bl visible
    cbz x0, 2f
    add x0, x20, #BR_BABIES
    mov w1, #WH_SIZE
    bl vec_push
    ldp x9, x10, [x25]
    stp x9, x10, [x0]
    REMEMBER M_BABIES
2:  add x25, x25, #LV_SIZE
    sub w26, w26, #1
    b 1b
9:  ldp x25, x26, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; SecondaryPoiSensor: a farmer's farmland
se_sites:
    ENTER
    str wzr, [x20, #BR_SITES+VEC_N]
    CLR M_SECOND
    ldrb w9, [x19, #P_VAR2]
    cmp w9, #PROF_FARMER
    b.ne 9f
    bl me
    sub w25, w4, #4
    add w26, w4, #4
1:  sub w27, w5, #2
2:  sub w28, w6, #4
3:  mov x0, x24
    mov w1, w25
    mov w2, w27
    mov w3, w28
    bl _lvl_get
    bl _st_rec
    ldrh w9, [x0, #ST_BLOCK]
    VID w10, I_FARMLAND
    cmp w9, w10
    b.ne 4f
    add x0, x20, #BR_SITES
    mov w1, #12
    bl vec_push
    stp w25, w27, [x0]
    str w28, [x0, #8]
    REMEMBER M_SECOND
4:  bl me
    add w28, w28, #1
    add w9, w6, #4
    cmp w28, w9
    b.le 3b
    add w27, w27, #1
    add w9, w5, #2
    cmp w27, w9
    b.le 2b
    add w25, w25, #1
    cmp w25, w26
    b.le 1b
9:  LEAVE

; GolemSensor
se_golem:
    HAS w9, M_MOBS
    cbz w9, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x25, x26, [sp, #16]
    ldr x25, [x20, #BR_LIV+VEC_PTR]
    ldr w26, [x20, #BR_LIV+VEC_N]
1:  cbz w26, 8f
    mov x0, x25
    bl _ai_who
    add x25, x25, #LV_SIZE
    sub w26, w26, #1
    cmp x0, #1
    b.ls 1b
    ldr w9, [x0, #EN_TYPE]
    VID w10, I_GOLEM
    cmp w9, w10
    b.ne 1b
    REMEMBER M_GOLEM
    mov x9, #599
    str x9, [x20, #M_GOLEM+M_TTL]
8:  ldp x25, x26, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret

; ---------------------------------------------------------------- running the behaviours

; bh_start(x21, x22) -> w0 1: it runs now
bh_start:
    BEG
    ldr x9, [x22, #DF_TY]
    ldr x9, [x9, #TY_START]
    blr x9
    str w0, [x21, #BH_RUN]
    FIN
; bh_tick(x21, x22): of a running one
bh_tick:
    BEG
    ldr x9, [x22, #DF_TY]
    ldr x9, [x9, #TY_TICK]
    cbz x9, 1f
    blr x9
    cbz w0, 2f
    bl bh_stop
2:  FIN
1:  str wzr, [x21, #BH_RUN]
    FIN
; bh_stop(x21, x22)
bh_stop:
    str wzr, [x21, #BH_RUN]
    ldr x9, [x22, #DF_TY]
    ldr x9, [x9, #TY_STOP]
    cbz x9, 1f
    br x9
1:  ret

; begin(x21, x22) -> w0 1: a behaviour with a duration of P0 to P1 ticks starts; always one draw
begin:
    BEG
    ldp w9, w10, [x22, #DF_P]
    add w10, w10, #1
    sub w1, w10, w9
    add x0, x24, #LVL_RNG
    bl _lr_bound
    ldr w9, [x22, #DF_P]
    add w0, w0, w9
    add x9, x23, w0, sxtw
    str x9, [x21, #BH_END]
    b Byes
; late(x21) -> w0 1: its time is over. Leaf
late:
    ldr x9, [x21, #BH_END]
    cmp x23, x9
    cset w0, gt
    ret

; top(w0 place in the list, x25 KD*, x26 BH*) -> x21, x22. Leaf
top:
    add x9, x25, #KD_ORDER
    ldrb w9, [x9, w0, uxtw]
    ldr x10, [x25, #KD_BASE]
    add x22, x10, x9, lsl #6        ; DF_SIZE
    ldr w9, [x22, #DF_IDX]
    add x21, x26, x9, lsl #6        ; BH_SIZE
    ret

; each_bh(x25 KD*, x26 BH*, x27 fn): fn with x21 and x22 of every behaviour, those in gates too. Keeps x20
each_bh:
    ENTER
    ldr x22, [x25, #KD_BASE]
    ldr w28, [x25, #KD_N]
1:  cbz w28, 9f
    ldr w9, [x22, #DF_IDX]
    add x21, x26, x9, lsl #6
    blr x27
    ldr w23, [x22, #DF_NK]
    cbz w23, 3f
    mov x24, x22
    ldr w9, [x24, #DF_KID0]
    add x21, x26, x9, lsl #6
    ldr x22, [x24, #DF_KIDS]
2:  blr x27
    add x21, x21, #BH_SIZE
    add x22, x22, #DF_SIZE
    subs w23, w23, #1
    b.ne 2b
    mov x22, x24
3:  add x22, x22, #DF_SIZE
    sub w28, w28, #1
    b 1b
9:  LEAVE
bh_init:
    ldr x9, [x22, #DF_TY]
    ldr x9, [x9, #TY_INIT]
    cbz x9, 1f
    br x9
1:  ret
bh_drop:
    ldr x9, [x22, #DF_TY]
    ldr x9, [x9, #TY_VEC]
    cbz x9, 1f
    add x0, x21, #BH_VEC
    b vec_free
1:  ret
; drop(x25 KD*, x26 BH*): the behaviours of a brain that is gone
drop:
    BEG
    ADR x27, bh_drop
    bl each_bh
    mov x0, x26
    bl _rt_free
    FIN

; kd(w0 kind) -> x0 KD*. Leaf
kd:
    ADR x9, vb_kd
    mov w10, #KD_SIZE
    umaddl x0, w0, w10, x9
    ret

; new_brain(x19, x20, x23, x24): Villager.makeBrain: the packed memories stay, all else starts afresh. The old
; behaviours are the caller's to drop
new_brain:
    ENTER
    ldr w9, [x19, #EN_FLAGS]
    mov w0, #0
    tbnz w9, #7, 1f                 ; EF2_BABY
    ldrb w9, [x19, #P_VAR2]
    cmp w9, #PROF_FARMER
    cset w0, eq
    add w0, w0, #1
1:  str w0, [x20, #BR_KIND]
    bl kd
    mov x25, x0
    ldr w0, [x25, #KD_TOTAL]
    lsl w0, w0, #6
    bl _rt_alloc
    str x0, [x20, #BR_BH]
    mov x26, x0
    add x0, x20, #BR_M+PACKED*M_SIZE
    mov x1, #(slot_n-PACKED)*M_SIZE
    bl _bzero
    str wzr, [x20, #BR_LIV+VEC_N]
    str wzr, [x20, #BR_SITES+VEC_N]
    str wzr, [x20, #BR_BABIES+VEC_N]
    str wzr, [x20, #BR_DOORS+VEC_N]
    mov w28, #0
2:  adrp x9, Lrates@PAGE
    add x9, x9, Lrates@PAGEOFF
    ldr w1, [x9, w28, uxtw #2]
    add x0, x19, #EN_RNG
    bl _lr_bound
    add x9, x20, #BR_SENS
    str w0, [x9, w28, uxtw #2]
    add w28, w28, #1
    cmp w28, #9
    b.ne 2b
    mov w9, #A_IDLE
    stp w9, w9, [x20, #BR_ACT]
    mov x9, #-9999
    str x9, [x20, #BR_SCHED]
    mov x9, #0x8000000000000000
    str x9, [x20, #BR_PANIC]
    str wzr, [x20, #BR_ITEMS]
    str wzr, [x20, #BR_REFRESH]
    mov w9, #1
    str w9, [x20, #BR_LIVE]
    ADR x27, bh_init
    bl each_bh
    bl by_clock
    LEAVE

; brain(x19 EN*) -> x20 its BR*, made if it has none
brain:
    BEG
    mov x0, x19
    bl _vil_data
    ldr x20, [x0, #TD_BR]
    cbnz x20, 1f
    str x0, [sp, #-16]!
    mov x0, #BR_SIZE
    bl _rt_alloc
    mov x20, x0
    ldr x9, [sp], #16
    str x20, [x9, #TD_BR]
1:  FIN
; wake(x19 EN*, x23, x24) -> x20 its BR*, thinking
wake:
    BEG
    bl brain
    ldr w9, [x20, #BR_LIVE]
    cbnz w9, 1f
    ldrsw x9, [x19, #EN_ID]
    str x9, [x20, #BR_SEED]
    bl new_brain
1:  FIN

; _vbr_start(EN*, x1 seed): a brain now, not at its first tick, its gates by this seed. For test/t_vil_replay.s, which
; has to begin as Horizon's probe does
FN _vbr_start
    ENTER
    mov x19, x0
    mov x25, x1
    bl _vil_data
    bl _vbr_init
    ldr x24, [x19, #EN_LEVEL]
    ldr x23, [x24, #LVL_TIME]
    bl brain
    ldr w9, [x20, #BR_LIVE]
    cbnz w9, 9f
    str x25, [x20, #BR_SEED]
    bl new_brain
9:  LEAVE

; refresh(w0 place in the list of the behaviour that asks, or -1; x25, x26): Villager.refreshBrain. The old
; behaviours are stopped and remain the caller's
refresh:
    ENTER
    mov w28, w0
    mov w27, #0
1:  ldr w9, [x25, #KD_N]
    cmp w27, w9
    b.hs 3f
    cmp w27, w28
    b.eq 2f
    mov w0, w27
    bl top
    ldr w9, [x21, #BH_RUN]
    cbz w9, 2f
    bl bh_stop
2:  add w27, w27, #1
    b 1b
3:  bl new_brain
    LEAVE

; aged(x19 EN*, x20 BR*, x23, x24): Villager.ageBoundaryReached: another brain once it is no longer a child, or one again
aged:
    ENTER
    ldr w0, [x20, #BR_KIND]
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #7, #1
    cmp w0, #0
    cset w10, eq
    cmp w9, w10
    b.eq 9f
    bl kd
    mov x25, x0
    ldr x26, [x20, #BR_BH]
    mov w0, #-1
    bl refresh
    bl drop
9:  LEAVE

; _vbr_after(EN*): what follows its aiStep: the brain of one that has just grown up, and a sleeper's head lies flat
FN _vbr_after
    ENTER
    mov x19, x0
    ldr x24, [x19, #EN_LEVEL]
    bl doors_now
    ldr x9, [x19, #P_TD]
    cbz x9, 9f
    ldr x20, [x9, #TD_BR]
    cbz x20, 9f
    ldr w9, [x20, #BR_LIVE]
    cbz w9, 1f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 1f                  ; EF2_ALIVE
    ldr x23, [x24, #LVL_TIME]
    bl aged
1:  ldr w9, [x20, #BR_ASLEEP]
    ldr w10, [x19, #EN_FLAGS]
    bic w10, w10, #EF2_ASLEEP
    cbz w9, 2f
    str wzr, [x19, #EN_PITCH]
    orr w10, w10, #EF2_ASLEEP
2:  str w10, [x19, #EN_FLAGS]
9:  LEAVE

; _vbr_voice(EN*) -> w0 the sound of its idle voice while it trades, -1 none while it sleeps, -2 the usual one
FN _vbr_voice
    ENTER
    mov x19, x0
    bl _vbr_asleep
    cbnz w0, 8f
    ADR x9, _vil_ts
    ldr w10, [x9, #TS_OPEN]
    cbz w10, 7f
    ldr w10, [x9, #TS_FLAGS]
    tbnz w10, #1, 7f                ; TSF_CLIENT
    ldr w10, [x9, #TS_ENT]
    ldr w11, [x19, #EN_ID]
    cmp w10, w11
    b.ne 7f
    VID w0, I_TRADE
    LEAVE
7:  mov w0, #-2
    LEAVE
8:  mov w0, #-1
    LEAVE

; _vbr_tick(EN*) -> w0 1: it thought, 0 when it cannot. Brain.tick and the raid sound's roll
FN _vbr_tick
    ENTER 16
    ; [sp] u32 a new brain was made, [sp,#4] u32 the activity whose behaviours go on
    mov x19, x0
    bl _vbr_init
    ADR x9, vb_ready
    ldr w9, [x9]
    mov w0, #0
    cmp w9, #1
    b.ne 99f
    ldr x24, [x19, #EN_LEVEL]
    cbz x24, 99f
    ldr x23, [x24, #LVL_TIME]
    bl wake
    bl in_bed
    ; no goals, and a navigation for villages. The AI record may be a new one
    ldr x28, [x19, #EN_AI]
    ldr w9, [x28, #AI_NGOALS]
    cbz w9, 2f
    mov x0, x19
    bl _ai_goals_clear
2:  ldr w9, [x28, #AI_NAVF]
    tbnz w9, #1, 3f                 ; SPF_OPENDOORS
    orr w9, w9, #SPF_OPENDOORS | SPF_FLOAT
    str w9, [x28, #AI_NAVF]
    F32 s0, 0x42400000              ; 48
    str s0, [x28, #AI_NPATHLEN]
    mov x0, x19
    bl _nav_visits
3:  bl aged
    ; forgetOutdatedMemories
    add x9, x20, #BR_M
    mov w10, #slot_n
    mov x13, #NEVER
5:  ldr w11, [x9, #M_ON]
    cbz w11, 6f
    ldr x12, [x9, #M_TTL]
    cmp x12, x13
    b.eq 6f
    cmp x12, #1
    sub x12, x12, #1
    str x12, [x9, #M_TTL]
    b.ge 6f
    str wzr, [x9, #M_ON]
6:  add x9, x9, #M_SIZE
    subs w10, w10, #1
    b.ne 5b
    bl sensors
    ; start
    ldr w0, [x20, #BR_KIND]
    bl kd
    mov x25, x0
    ldr x26, [x20, #BR_BH]
    str wzr, [sp]
    mov w27, #0
10: ldr w9, [x25, #KD_N]
    cmp w27, w9
    b.hs 20f
    mov w0, w27
    bl top
    ldr w9, [x21, #BH_RUN]
    cbnz w9, 12f
    ldr w9, [x22, #DF_ACT]
    cmp w9, #A_CORE
    b.eq 11f
    ldp w10, w11, [sp]
    ldr w12, [x20, #BR_ACT]
    cmp w10, #0
    csel w12, w11, w12, ne
    cmp w9, w12
    b.ne 12f
11: bl bh_start
    ldr w9, [x20, #BR_REFRESH]
    cbz w9, 12f
    ldr w10, [sp]
    cbz w10, 13f
    str wzr, [x20, #BR_REFRESH]     ; one new brain a tick: the second change shows in the one just made
    b 12f
13: mov w9, #1
    ldr w10, [x20, #BR_ACT]
    stp w9, w10, [sp]
    mov w0, w27
    bl refresh
12: add w27, w27, #1
    b 10b
20: mov w27, #0
21: ldr w9, [x25, #KD_N]
    cmp w27, w9
    b.hs 30f
    mov w0, w27
    bl top
    ldr w9, [x21, #BH_RUN]
    cbz w9, 22f
    bl bh_tick
22: add w27, w27, #1
    b 21b
30: ldr w9, [sp]
    cbz w9, 31f
    bl drop
31: ; released places are of interest only while it holds them
    ldr w28, [x20, #BR_NREL]
32: cbz w28, 35f
    sub w28, w28, #1
    mov w10, #12
    add x9, x20, #BR_REL
    umaddl x0, w28, w10, x9
    ldp w1, w2, [x0]
    ldr w3, [x0, #8]
    add x9, x20, #BR_M
    mov w10, #4
33: ldr w11, [x9, #M_ON]
    cbz w11, 34f
    ldp w11, w12, [x9, #M_V]
    ldr w13, [x9, #M_V+8]
    cmp w11, w1
    ccmp w12, w2, #0, eq
    ccmp w13, w3, #0, eq
    b.eq 32b
34: add x9, x9, #M_SIZE
    subs w10, w10, #1
    b.ne 33b
    bl unrelease
    b 32b
35: MRB 100
    mov w0, #1
99: LEAVE

; _vbr_free(TD*): the villager is gone
FN _vbr_free
    ENTER
    mov x19, x0
    ldr x20, [x0, #TD_BR]
    cbz x20, 9f
    str xzr, [x19, #TD_BR]
    ldr x26, [x20, #BR_BH]
    cbz x26, 1f
    ldr w0, [x20, #BR_KIND]
    bl kd
    mov x25, x0
    bl drop
1:  add x0, x20, #BR_LIV
    bl vec_free
    add x0, x20, #BR_SITES
    bl vec_free
    add x0, x20, #BR_BABIES
    bl vec_free
    add x0, x20, #BR_DOORS
    bl vec_free
    add x0, x20, #BR_BEDS+BH_VEC
    bl vec_free
    mov x0, x20
    bl _rt_free
9:  LEAVE

; ---------------------------------------------------------------- gates
; P0 1 = shuffled, P1 a memory that must be absent or 0, P2 a memory to forget at the end or 0.
; BH_S: LR (24 bytes), u8 order[10]
.set G_LR, BH_S
.set G_ORDER, BH_S+32           ; u8[16]; an LR has 32 bytes
gate_init:
    BEG
    ldr w9, [x22, #DF_NK]
    add x10, x21, #G_ORDER
1:  sub w9, w9, #1
    strb w9, [x10, w9, uxtw]
    cbnz w9, 1b
    add x0, x21, #G_LR
    ldr x1, [x20, #BR_SEED]
    bl _lr_seed
    FIN
; kid(w0 place in the order, x25 BH*, x26 DF* of the gate) -> x21, x22. Leaf
kid:
    add x9, x25, #G_ORDER
    ldrb w9, [x9, w0, uxtw]
    ldr x10, [x26, #DF_KIDS]
    add x22, x10, x9, lsl #6
    ldp w11, w12, [x26, #DF_IDX]
    sub w12, w12, w11
    add w12, w12, w9
    add x21, x25, x12, lsl #6
    ret
; shuffle(x25, x26): ShufflingList.shuffle: a weight for each in the current order, then a stable sort
shuffle:
    ENTER 80
    mov w27, #0
1:  add x0, x25, #G_LR
    bl _lr_float
    mov w0, w27
    bl kid
    ldr s1, [x22, #DF_W]
    scvtf s1, s1
    fmov s2, #1.0
    fdiv s1, s2, s1
    fcvt d1, s1
    fcvt d0, s0
    bl _pow
    fneg d0, d0
    add x9, x25, #G_ORDER
    ldrb w10, [x9, w27, uxtw]
    mov w11, w27
2:  cbz w11, 3f
    sub w12, w11, #1
    ldr d1, [sp, w12, uxtw #3]
    fcmp d1, d0
    b.le 3f
    str d1, [sp, w11, uxtw #3]
    ldrb w13, [x9, w12, uxtw]
    strb w13, [x9, w11, uxtw]
    mov w11, w12
    b 2b
3:  str d0, [sp, w11, uxtw #3]
    strb w10, [x9, w11, uxtw]
    add w27, w27, #1
    ldr w9, [x26, #DF_NK]
    cmp w27, w9
    b.ne 1b
    LEAVE
gate_start:
    ENTER
    ldr w9, [x22, #DF_P+4]
    cbz w9, 1f
    add x9, x20, x9
    ldr w9, [x9, #M_ON]
    cbnz w9, Eno
1:  mov x25, x21
    mov x26, x22
    ldr w9, [x26, #DF_P]
    cbz w9, 2f
    bl shuffle
2:  mov w27, #0
3:  mov w0, w27
    bl kid
    ldr w9, [x21, #BH_RUN]
    cbnz w9, 4f
    bl bh_start
    cbnz w0, Eyes
4:  add w27, w27, #1
    ldr w9, [x26, #DF_NK]
    cmp w27, w9
    b.ne 3b
    b Eyes
gate_tick:
    ENTER
    mov x25, x21
    mov x26, x22
    mov w27, #0
1:  mov w0, w27
    bl kid
    ldr w9, [x21, #BH_RUN]
    cbz w9, 2f
    bl bh_tick
2:  add w27, w27, #1
    ldr w9, [x26, #DF_NK]
    cmp w27, w9
    b.ne 1b
    mov w27, #0
3:  mov w0, w27
    bl kid
    ldr w9, [x21, #BH_RUN]
    cbnz w9, Eno
    add w27, w27, #1
    ldr w9, [x26, #DF_NK]
    cmp w27, w9
    b.ne 3b
    b Eyes
gate_stop:
    ENTER
    mov x25, x21
    mov x26, x22
    mov w27, #0
1:  mov w0, w27
    bl kid
    ldr w9, [x21, #BH_RUN]
    cbz w9, 2f
    bl bh_stop
2:  add w27, w27, #1
    ldr w9, [x26, #DF_NK]
    cmp w27, w9
    b.ne 1b
    ldr w9, [x26, #DF_P+8]
    cbz w9, 3f
    add x9, x20, x9
    str wzr, [x9, #M_ON]
3:  LEAVE
; TriggerGate: shuffled, the first that does something ends it, and nothing goes on
trig_start:
    ENTER
    mov x25, x21
    mov x26, x22
    bl shuffle
    mov w27, #0
1:  mov w0, w27
    bl kid
    bl bh_start
    str wzr, [x21, #BH_RUN]
    cbnz w0, Eyes
    add w27, w27, #1
    ldr w9, [x26, #DF_NK]
    cmp w27, w9
    b.ne 1b
    b Eyes

; ---------------------------------------------------------------- behaviours: always there

; swims() -> w0 1: deeper than the jump threshold, or in lava. Leaf
swims:
    ldr w9, [x19, #EN_FLAGS]
    mov w0, #1
    tbnz w9, #5, 1f                 ; EF2_INLAVA
    ldr x9, [x19, #EN_AI]
    ldr s0, [x9, #AI_EYE]
    fcvt d0, s0
    MOV64 x9, 0x3fd999999999999a    ; 0.4
    fmov d1, x9
    movi d2, #0
    fcmp d0, d1
    fcsel d1, d2, d1, mi
    ldr d0, [x19, #E_WATERH]
    fcmp d0, d1
    cset w0, gt
1:  ret
swim_start:
    BEG
    bl swims
    cbz w0, Bno
    bl begin
    FIN
swim_tick:
    BEG
    bl late
    cbnz w0, Byes
    bl swims
    cbz w0, Byes
    add x0, x19, #EN_RNG
    bl _lr_float
    F32 s1, 0x3f4ccccd              ; 0.8
    fcmp s0, s1
    b.pl Bno
    mov x0, x19
    bl _ai_jump
    b Bno

; LookAtTargetSink
gaze_start:
    HAS w0, M_LOOK
    cbnz w0, begin
    ret
gaze_tick:
    BEG
    bl late
    cbnz w0, Byes
    HAS w9, M_LOOK
    cbz w9, Byes
    ldr w9, [x20, #M_LOOK+M_X]
    cmp w9, #TK_WHO
    b.ne 1f
    mov w0, #M_LOOK
    bl whom
    cbz x0, Byes
    str x0, [sp, #-16]!
    bl alive
    mov w9, w0
    ldr x0, [sp], #16
    cbz w9, Byes
    bl sees
    cbz w0, Byes
1:  add x0, x20, #M_LOOK
    bl trk_pos
    cbz w0, Bno
    mov x0, x19
    bl _ai_look_at
    b Bno
gaze_stop:
    CLR M_LOOK
    ret

; VillagerPanicTrigger
scared:
    HAS w0, M_HURT
    HAS w9, M_HOSTILE
    orr w0, w0, w9
    ret
fear_start:
    BEG
    bl begin
    bl scared
    cbz w0, Byes
    ldr w9, [x20, #BR_ACT]
    cmp w9, #A_PANIC
    b.eq Byes
    CLR M_PATH, M_WALK, M_LOOK, M_BREED, M_INTER
    mov w0, #A_PANIC
    bl set_act
    b Byes
fear_tick:
    BEG
    bl late
    cbnz w0, Byes
    bl scared
    cbz w0, Byes
    ldr x9, [x20, #BR_PANIC]
    mov x10, #0x8000000000000000
    mov x11, #100
    cmp x9, x10
    b.ne 1f
    sdiv x9, x23, x11               ; the next full hundred, or this one
    mul x9, x9, x11
    cmp x9, x23
    b.eq 1f
    add x9, x9, x11
1:  str x9, [x20, #BR_PANIC]
    cmp x23, x9
    b.lt Bno
    sdiv x9, x23, x11
    add x9, x9, #1
    mul x9, x9, x11
    str x9, [x20, #BR_PANIC]
    mov x0, x19
    mov w1, #3
    bl _vf_golem
    b Bno
fear_stop:
    BEG
    bl scared
    mov x9, #0x8000000000000000
    cbz w0, 1f
    ldr x10, [x20, #BR_PANIC]
    cmp x23, x10
    b.lt 2f
    mov x11, #100
    sdiv x9, x23, x11
    add x9, x9, #1
    mul x9, x9, x11
1:  str x9, [x20, #BR_PANIC]
2:  FIN

; MoveToTargetSink
.set S_COOL, BH_S               ; i32
.set S_SPD, BH_S+4              ; f32
.set S_LAST, BH_S+8             ; i32[3]
.set S_HAVE, BH_S+20            ; u32 S_LAST is set
.set S_PATH, BH_S+24            ; u32 it has a path
; compute(x21) -> w0 1: a path to follow is in AI_PEND. MoveToTargetSink.tryComputePath
compute:
    ENTER 48
    add x0, x20, #M_WALK
    bl trk_block
    cbz w9, Eno
    mov w25, w0
    mov w26, w1
    mov w27, w2
    mov w3, w2
    mov w2, w1
    mov w1, w0
    mov w4, #0
    mov x0, x19
    bl _nav_create
    mov x28, x0
    cmp x0, #0
    cset w9, ne
    str w9, [x21, #S_PATH]
    ldr w9, [x20, #M_WALK+M_SPEED]
    str w9, [x21, #S_SPD]
    bl reached
    cbz w0, 1f
    CLR M_NOREACH
    b Eno
1:  cbz x28, 2f
    ldr w9, [x28, #PH_REACHED]
    cbz w9, 2f
    CLR M_NOREACH
    b Eyes
2:  HAS w9, M_NOREACH
    cbnz w9, 3f
    str x23, [x20, #M_NOREACH+M_V]
    REMEMBER M_NOREACH
3:  cbnz x28, Eyes
    mov w0, w25
    mov w1, w26
    mov w2, w27
    mov x3, sp
    bl middle
    mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, sp
    add x4, sp, #24
    bl half_pi
    bl _ai_rand_towards
    cbz w0, Eno
    ldp d0, d1, [sp, #24]
    ldr d2, [sp, #40]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov w4, #0
    mov x0, x19
    bl _nav_create
    cmp x0, #0
    cset w0, ne
    str w0, [x21, #S_PATH]
    LEAVE
; middle(w0, w1, w2, x3 f64 out[3]): Vec3.atBottomCenterOf. Leaf
middle:
    fmov d3, #0.5
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x3]
    str d2, [x3, #16]
    ret
; half_pi() -> d0: PI/2 as f32. Leaf: clobbers x9
half_pi:
    F32 s0, 0x3fc90fdb
    fcvt d0, s0
    ret
; follow(x21): the path in AI_PEND to M_PATH and the navigation
follow:
    BEG
    REMEMBER M_PATH
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    mov w9, #AI_PEND
    add x1, x1, x9
    ldr s0, [x21, #S_SPD]
    fcvt d0, s0
    bl _nav_start
    FIN
sink_start:
    ENTER
    HAS w9, M_PATH
    cbnz w9, Eno
    HAS w9, M_WALK
    cbz w9, Eno
    ldr w9, [x21, #S_COOL]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x21, #S_COOL]
    b Eno
1:  bl reached
    mov w25, w0
    cbnz w0, 2f
    bl compute
    cbz w0, 2f
    bl aim
    bl begin
    bl follow
    b Eyes
2:  CLR M_WALK
    cbz w25, Eno
    CLR M_NOREACH
    b Eno
; aim(x21): the block it walks to now
aim:
    BEG
    add x0, x20, #M_WALK
    bl trk_block
    stp w0, w1, [x21, #S_LAST]
    stp w2, w9, [x21, #S_LAST+8]    ; S_HAVE
    FIN
sink_tick:
    BEG
    bl late
    cbnz w0, Byes
    ldr w9, [x21, #S_HAVE]
    cbz w9, Byes
    ldr w9, [x21, #S_PATH]
    cbz w9, Byes
    HAS w9, M_WALK
    cbz w9, Byes
    mov x0, x19
    bl _nav_done
    cbnz w0, Byes
    bl reached
    cbnz w0, Byes
    ldr x9, [x19, #EN_AI]
    mov w10, #AI_PATH+PH_HAS
    ldr w10, [x9, x10]
    cmp w10, #0
    cset w10, ne
    ldr w9, [x21, #S_PATH]
    cmp w9, w10
    b.eq 1f
    str w10, [x21, #S_PATH]
    str w10, [x20, #M_PATH+M_ON]
    mov x9, #NEVER
    str x9, [x20, #M_PATH+M_TTL]
1:  cbz w10, Bno
    add x0, x20, #M_WALK
    bl trk_block
    cbz w9, Bno
    ldp w4, w5, [x21, #S_LAST]
    ldr w6, [x21, #S_LAST+8]
    bl dsq
    cmp x9, #4
    b.le Bno
    bl compute
    cbz w0, Bno
    bl aim
    bl follow
    b Bno
sink_stop:
    BEG
    HAS w9, M_WALK
    cbz w9, 1f
    bl reached
    cbnz w0, 1f
    ldr x9, [x19, #EN_AI]
    ldr w9, [x9, #AI_FLAGS]
    tst w9, #AIF_STUCK
    b.eq 1f
    LRB 40
    str w0, [x21, #S_COOL]
1:  mov x0, x19
    bl _nav_stop
    CLR M_WALK, M_PATH
    str wzr, [x21, #S_PATH]
    FIN

; LookAndFollowTradingPlayerSink
shop_ok:                            ; -> w0 1: it trades with the player, who is near
    BEG
    ADR x9, _vil_ts
    ldr w10, [x9, #TS_OPEN]
    cbz w10, Bno
    ldr w10, [x9, #TS_FLAGS]
    tbnz w10, #1, Bno               ; TSF_CLIENT
    ldr w10, [x9, #TS_ENT]
    ldr w11, [x19, #EN_ID]
    cmp w10, w11
    b.ne Bno
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #EF2_ALIVE | EF2_INWATER
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne Bno
    ldr w9, [x19, #EN_HURTTIME]
    cmp w9, #0
    b.gt Bno
    bl player_here
    cbz w9, Bno
    mov x0, #1
    bl whod2
    fmov d1, #16.0
    fcmp d0, d1
    b.hi Bno
    b Byes
shop_go:
    BEG
    mov x0, #1
    mov w3, #2
    mov w4, #0
    fmov s0, #0.5
    bl walk_who
    bl look_who
    FIN
shop_start:
    BEG
    bl shop_ok
    cbz w0, Bno
    bl begin
    bl shop_go
    b Byes
shop_tick:
    BEG
    bl shop_ok
    cbz w0, Byes
    bl shop_go
    b Bno
shop_stop:
    CLR M_WALK, M_LOOK
    ret

; ---- doors (InteractWithDoor)
.set D_NODE, BH_S               ; the last node: x, y, z, PT_*
.set D_HAVE, BH_S+16
.set D_COOL, BH_S+20
door_start:
    ENTER
    HAS w9, M_PATH
    cbz w9, Eno
    ldr x25, [x19, #EN_AI]
    mov w9, #AI_PATH
    add x25, x25, x9
    ldr w9, [x25, #PH_HAS]
    cbz w9, Eno
    ldp w10, w9, [x25, #PH_LEN]     ; and PH_NEXT
    cbz w9, Eno
    cmp w9, w10
    b.hs Eno
    add x26, x25, #PH_NODES
    add x26, x26, x9, lsl #4
    ldp x9, x10, [x26]
    ldp x11, x12, [x21, #D_NODE]
    ldr w13, [x21, #D_HAVE]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ccmp w13, #0, #4, eq
    b.eq 1f
    mov w14, #20
    str w14, [x21, #D_COOL]
    b 2f
1:  ldr w14, [x21, #D_COOL]
    sub w14, w14, #1
    str w14, [x21, #D_COOL]
    cmp w14, #0
    b.gt Eno
2:  stp x9, x10, [x21, #D_NODE]
    mov w9, #1
    str w9, [x21, #D_HAVE]
    ; the one behind it is remembered open or not, the one ahead when it opens it
    sub x25, x26, #16
    mov x0, x25
    mov w1, #1
    bl open_door
    mov x0, x26
    mov w1, #0
    bl open_door
    mov x0, x25
    mov x1, x26
    bl close_doors
    b Eyes
; open_door(x0 i32[3], w1 always remember)
open_door:
    ENTER
    mov x25, x0
    mov w26, w1
    ldp w0, w1, [x25]
    ldr w2, [x25, #8]
    bl cls
    tst w0, #CL_DOOR
    b.eq 9f
    tst w0, #CL_OPEN
    b.eq 1f
    cbz w26, 9f
    b 2f
1:  mov x0, x25
    mov w1, #1
    bl set_door
2:  HAS w9, M_DOORS
    cbnz w9, 3f
    str wzr, [x20, #BR_DOORS+VEC_N]
    REMEMBER M_DOORS
3:  add x0, x20, #BR_DOORS
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    bl vec_find
    cbnz x0, 9f
    add x0, x20, #BR_DOORS
    mov w1, #12
    bl vec_push
    ldr x9, [x25]
    ldr w10, [x25, #8]
    str x9, [x0]
    str w10, [x0, #8]
9:  LEAVE
; set_door(x0 i32[3], w1 1 open 0 closed): the door moves when the villager has finished this tick (MobEvent::SetDoorOpen),
; so it does not walk through on the same one
.set DQ_CAP, 8
.zerofill __DATA,__bss,vb_dq,DQ_CAP*16,3        ; i32[3], u32 open
.zerofill __DATA,__bss,vb_dqn,4,2
set_door:
    ADR x9, vb_dqn
    ldr w10, [x9]
    cmp w10, #DQ_CAP
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x11, vb_dq
    add x11, x11, w10, uxtw #4
    ldr x9, [x0]
    ldr w10, [x0, #8]
    str x9, [x11]
    stp w10, w1, [x11, #8]
1:  ret
; doors_now(x24 LVL*): those of set_door
doors_now:
    ENTER
    ADR x28, vb_dqn
    ldr w27, [x28]
    cbz w27, 9f
    ADR x25, vb_dq
1:  ldr w1, [x25, #12]
    mov x0, x25
    bl door_now
    add x25, x25, #16
    subs w27, w27, #1
    b.ne 1b
    str wzr, [x28]
9:  LEAVE
; door_now(x0 i32[3], w1 1 open 0 closed): DoorBlock.setOpen
door_now:
    ENTER
    mov x25, x0
    mov w26, w1
    ldp w0, w1, [x25]
    ldr w2, [x25, #8]
    bl cls
    tst w0, #CL_DOOR
    b.eq 9f                         ; it is gone
    ubfx w9, w0, #CL_OPEN_BIT, #1
    cmp w9, w26
    b.eq 9f
    mov x0, x24
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    bl _lvl_get
    CSTR x2, "true"
    CSTR x3, "false"
    cmp w26, #0
    csel x2, x2, x3, ne
    CSTR x1, "open"
    bl _st_with
    mov w4, w0
    mov x0, x24
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    mov w5, #UPD_CLIENTS | UPD_IMMEDIATE
    bl _lvl_set
    add x0, x24, #LVL_RNG
    bl _lr_float
    F32 s1, 0x3dcccccd              ; 0.1
    F32 s2, 0x3f666666              ; 0.9
    fmul s0, s0, s1
    fadd s4, s0, s2
    fmov s3, #1.0
    VID w1, I_OPEN
    VID w2, I_CLOSE
    cmp w26, #0
    csel w1, w1, w2, ne
    ldp w9, w10, [x25]
    ldr w11, [x25, #8]
    fmov d5, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d5
    fadd d1, d1, d5
    fadd d2, d2, d5
    mov x0, x24
    bl _lvl_sound
9:  LEAVE
; close_doors(x0 i32[3] or 0, x1 i32[3] or 0): closes the doors it went through, but for these two
close_doors:
    ENTER 16
    mov x25, x0
    mov x26, x1
    HAS w9, M_DOORS
    cbz w9, 9f
    ldr x27, [x20, #BR_DOORS+VEC_PTR]
    ldr w28, [x20, #BR_DOORS+VEC_N]
    str wzr, [x20, #BR_DOORS+VEC_N]
    mov x21, x27                    ; the next kept one
1:  cbz w28, 9f
    ldp w0, w1, [x27]
    ldr w2, [x27, #8]
    mov x9, x25
    bl same_block
    b.eq 2f
    mov x9, x26
    bl same_block
    b.ne 3f
2:  stp w0, w1, [x21]
    str w2, [x21, #8]
    add x21, x21, #12
    ldr w9, [x20, #BR_DOORS+VEC_N]
    add w9, w9, #1
    str w9, [x20, #BR_DOORS+VEC_N]
    b 4f
3:  fmov d3, #3.0
    bl closer
    b.pl 4f
    stp w0, w1, [sp]
    str w2, [sp, #8]
    bl cls
    and w0, w0, #CL_DOOR | CL_OPEN
    cmp w0, #CL_DOOR | CL_OPEN
    b.ne 4f
    mov x0, sp
    bl passing
    cbnz w0, 4f
    mov x0, sp
    mov w1, #0
    bl set_door
4:  add x27, x27, #12
    sub w28, w28, #1
    b 1b
9:  LEAVE
; same_block(w0, w1, w2, x9 i32[3] or 0) -> flags eq. Leaf: clobbers x9-x12
same_block:
    cbz x9, 1f
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w0, w10
    ccmp w1, w11, #0, eq
    ccmp w2, w12, #0, eq
    ret
1:  cmp sp, #0                      ; ne
    ret
; passing(x0 i32[3]) -> w0 1: another villager near the door has it on its way
passing:
    ENTER
    mov x25, x0
    HAS w9, M_MOBS
    cbz w9, Eno
    ldr x26, [x20, #BR_LIV+VEC_PTR]
    ldr w27, [x20, #BR_LIV+VEC_N]
1:  cbz w27, Eno
    mov x0, x26
    bl _ai_who
    add x26, x26, #LV_SIZE
    sub w27, w27, #1
    mov x28, x0
    cmp x0, #1
    b.ls 1b
    ldr w9, [x28, #EN_TYPE]
    VID w10, I_VILLAGER
    cmp w9, w10
    b.ne 1b
    ldp w0, w1, [x25]
    ldr w2, [x25, #8]
    ldp d4, d5, [x28, #EN_POS]
    ldr d6, [x28, #EN_POS+16]
    fmov d3, #2.0
    bl closer_at
    b.pl 1b
    mov x0, x28
    bl brof
    cbz x0, 1b
    ldr w9, [x0, #M_PATH+M_ON]
    cbz w9, 1b
    ldr x9, [x28, #EN_AI]
    cbz x9, 1b
    mov w10, #AI_PATH
    add x13, x9, x10
    ldr w9, [x13, #PH_HAS]
    cbz w9, 1b
    ldp w10, w14, [x13, #PH_LEN]
    cmp w14, w10
    b.hs 1b
    ldp w0, w1, [x25]
    ldr w2, [x25, #8]
    add x13, x13, #PH_NODES
    add x13, x13, x14, lsl #4
    mov x9, x13
    bl same_block
    b.eq Eyes
    cbz w14, 1b
    sub x9, x13, #16
    bl same_block
    b.eq Eyes
    b 1b

; ---------------------------------------------------------------- looking about

idle_tick:                          ; DoNothing
    b late
; SetEntityLookTarget: P0 LK_*
look_start:
    BEG
    HAS w9, M_LOOK
    cbnz w9, Bno
    HAS w9, M_VIS
    cbz w9, Bno
    ADR x0, is_kind
    ldr w1, [x22, #DF_P]
    bl nearest
    cbz x0, Bno
    bl look_who
    b Byes
; InteractWith: P0 LK_*
meet_start:
    BEG
    HAS w9, M_WALK
    cbnz w9, Bno
    HAS w9, M_VIS
    cbz w9, Bno
    ADR x0, is_kind
    ldr w1, [x22, #DF_P]
    bl nearest
    cbz x0, Bno
    ADR x0, is_kind
    ldr w1, [x22, #DF_P]
    orr w1, w1, #LK_D64
    bl nearest
    cbz x0, Byes
    mov w10, #M_INTER
    bl keep_who
    bl look_who
    mov w3, #2
    mov w4, #0
    fmov s0, #0.5
    bl walk_who
    b Byes
; SetLookAndInteract: the player within 4 blocks
greet_start:
    BEG
    HAS w9, M_INTER
    cbnz w9, Bno
    HAS w9, M_VIS
    cbz w9, Bno
    ADR x0, is_kind
    mov w1, #LK_PLAYER | 16<<8
    bl nearest
    cbz x0, Bno
    mov w10, #M_INTER
    bl keep_who
    bl look_who
    b Byes
; SetWalkTargetFromLookTarget
near_look_start:
    HAS w9, M_WALK
    HAS w0, M_LOOK
    cmp w9, #0
    csel w0, w0, wzr, eq
    cbz w0, 1f
    add x9, x20, #M_LOOK
    add x10, x20, #M_WALK
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    stp q0, q1, [x10]
    stp q2, q3, [x10, #32]
    mov w9, #F05
    str w9, [x20, #M_WALK+M_SPEED]
    mov w9, #2
    str w9, [x20, #M_WALK+M_CLOSE]
1:  ret
; my_section() -> w0, w1, w2. Leaf: clobbers w4-w6, d4-d6
my_section:
    mov x10, x30
    bl me
    asr w0, w4, #4
    asr w1, w5, #4
    asr w2, w6, #4
    ret x10
; nearer(x3 f64[3] out) -> w0 1: it is outside a village, and this is the middle of the section within two of its own
; that is closest to one. Of vb_vil
nearer:
    ENTER 16
    mov x23, x3
    bl my_section
    stp w0, w1, [sp]
    str w2, [sp, #8]
    bl to_village
    cmp w9, #1
    b.le Eno
    mov w28, w9                     ; the best distance, at first its own
    mov w22, #0                     ; found one
    mov w27, #-2                    ; z
2:  mov w26, #-2                    ; y
3:  mov w25, #-2                    ; x
4:  ldp w0, w1, [sp]
    ldr w2, [sp, #8]
    add w0, w0, w25
    add w1, w1, w26
    add w2, w2, w27
    bl to_village
    cmp w9, w28
    b.ge 5f
    mov w28, w9
    mov w22, #1
    mov w19, w0
    mov w20, w1
    mov w21, w2
5:  add w25, w25, #1
    cmp w25, #3
    b.ne 4b
    add w26, w26, #1
    cmp w26, #3
    b.ne 3b
    add w27, w27, #1
    cmp w27, #3
    b.ne 2b
    cbz w22, Eno
    lsl w0, w19, #4
    lsl w1, w20, #4
    lsl w2, w21, #4
    add w0, w0, #8
    add w1, w1, #8
    add w2, w2, #8
    mov x3, x23
    bl middle
    b Eyes
; VillageBoundRandomStroll: P0 speed, P1 and P2 how far
stroll_start:
    HAS w9, M_WALK
    cbz w9, 1f
    mov w0, #0
    ret
1:  ENTER 64
    ; [sp] to, [sp,#24] out
    bl villages
    mov x3, sp
    bl nearer
    cbz w0, 5f
    bl half_pi
    mov x0, x19
    ldp w1, w2, [x22, #DF_P+4]
    mov x3, sp
    add x4, sp, #24
    bl _ai_rand_towards
    b 6f
5:  mov x0, x19
    ldp w1, w2, [x22, #DF_P+4]
    add x3, sp, #24
    bl _ai_rand_land
6:  cbz w0, Eyes
    ldp d0, d1, [sp, #24]
    ldr d2, [sp, #40]
    ldr s3, [x22, #DF_P]
    mov w3, #0
    bl walk_point
    b Eyes

; ---------------------------------------------------------------- job sites, beds and bells

; happy(): entity event 14
happy:
    ADR x9, _passive_event_fn
    ldr x9, [x9]
    cbz x9, 1f
    mov x0, x19
    mov w1, #14
    br x9
1:  ret
; place(w0, w1, w2, w10 slot): takes a place
place:
    BEG
    add x10, x20, x10
    stp w0, w1, [x10, #M_V]
    str w2, [x10, #M_V+8]
    str wzr, [x10, #M_DIM]
    mov x9, #NEVER
    str x9, [x10, #M_TTL]
    mov w9, #1
    str w9, [x10, #M_ON]
    mov w3, w2
    mov w2, w1
    mov w1, w0
    mov x0, x20
    bl released
    bl unrelease
    FIN

; ValidateNearbyPoi: P0 FI_*, P1 slot
check_start:
    ENTER
    ldr w9, [x22, #DF_P+4]
    add x25, x20, x9
    ldr w9, [x25, #M_ON]
    cbz w9, Eno
    ldp w0, w1, [x25, #M_V]
    ldr w2, [x25, #M_V+8]
    fmov d3, #16.0
    bl closer
    b.pl Eno
    bl cls
    mov w26, w0
    ldr w0, [x22, #DF_P]
    bl poi_mask
    and w9, w26, #CL_POI
    lsr w0, w0, w9
    cbz w9, 1f
    tbz w0, #0, 1f
    mov w10, #CL_BED | CL_OPEN
    and w9, w26, w10
    cmp w9, #CL_BED | CL_OPEN
    b.ne Eyes
    ldr w9, [x20, #BR_ASLEEP]       ; someone else sleeps there, not this one
    cbnz w9, Eyes
1:  str wzr, [x25, #M_ON]
    b Eyes

; AcquirePoi: P0 FI_*, P1 slot, P2 1 adults only, 2 tells it with particles
.set Q_NEXT, BH_S               ; i64
.set RT_POS, 0                  ; BH_VEC: places that could not be reached
.set RT_DELAY, 12
.set RT_PREV, 16
.set RT_NEXT, 24
.set RT_SIZE, 32
take_start:
    ENTER 80
    ldr w9, [x22, #DF_P+4]
    add x9, x20, x9
    ldr w9, [x9, #M_ON]
    cbnz w9, Eno
    ldr w9, [x22, #DF_P]
    cmp w9, #FI_ACQ
    b.ne 1f
    HAS w9, M_JOB
    cbnz w9, Eno
1:  ldr w9, [x22, #DF_P+8]
    tbz w9, #0, 2f
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #7, Eno                ; EF2_BABY
2:  ldr x9, [x21, #Q_NEXT]
    cbnz x9, 3f
    LRB 20
    add x0, x23, w0, uxtw
    str x0, [x21, #Q_NEXT]
    b Eno
3:  cmp x23, x9
    b.lt Eno
    LRB 20
    add x0, x23, w0, uxtw
    add x0, x0, #20
    str x0, [x21, #Q_NEXT]
    ; forget what was tried 20 seconds ago
    ldr x9, [x21, #BH_VEC+VEC_PTR]
    ldr w10, [x21, #BH_VEC+VEC_N]
    mov x11, x9
    mov w12, #0
4:  cbz w10, 5f
    ldp q0, q1, [x9], #RT_SIZE
    sub w10, w10, #1
    ldur x13, [x9, #RT_PREV-RT_SIZE]
    sub x13, x23, x13
    cmp x13, #400
    b.ge 4b
    stp q0, q1, [x11], #RT_SIZE
    add w12, w12, #1
    b 4b
5:  str w12, [x21, #BH_VEC+VEC_N]
    ldr w0, [x22, #DF_P]
    bl poi_mask
    mov w1, #48
    bl free_places
    mov x25, x0
    mov w26, w1
    mov w27, #0                     ; the first five go to [sp]
6:  cbz w26, 8f
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    bl tried
    cbz x0, 7f
    ldr x9, [x0, #RT_NEXT]
    cmp x23, x9
    b.lt 71f
    bl again
7:  cmp w27, #5
    b.eq 71f
    mov w9, #12
    mov x10, sp
    umaddl x9, w27, w9, x10
    ldr x10, [x25]
    ldr w11, [x25, #8]
    str x10, [x9]
    str w11, [x9, #8]
    add w27, w27, #1
71: add x25, x25, #CD_SIZE
    sub w26, w26, #1
    b 6b
8:  ldr w9, [x22, #DF_P]
    cmp w9, #FI_HOME
    b.ne 10f
    ; beds nobody lies in
    mov x25, sp
    mov x26, sp
    mov w28, w27
    mov w27, #0
9:  cbz w28, 10f
    ldp w0, w1, [x25]
    ldr w2, [x25, #8]
    bl cls
    ldr x10, [x25], #8
    ldr w11, [x25], #4
    sub w28, w28, #1
    tst w0, #CL_OPEN
    b.ne 9b
    str x10, [x26], #8
    str w11, [x26], #4
    add w27, w27, #1
    b 9b
10: cbz w27, 13f
    ldr w9, [x22, #DF_P]
    mov w3, #1
    mov w10, #6
    cmp w9, #FI_MEET
    csel w3, w10, w3, eq
    mov x0, x19
    mov x1, sp
    mov w2, w27
    bl _nav_create_any
    cbz x0, 11f
    ldr w9, [x0, #PH_REACHED]
    cbz w9, 11f
    ldp w25, w26, [x0, #PH_TARGET]
    ldr w27, [x0, #PH_TARGET+8]
    mov w0, w25
    mov w1, w26
    mov w2, w27
    bl poi_of
    cbz w0, Eyes
    mov w0, w25
    mov w1, w26
    mov w2, w27
    ldr w10, [x22, #DF_P+4]
    bl place
    str wzr, [x21, #BH_VEC+VEC_N]
    ldr w9, [x22, #DF_P+8]
    tbz w9, #1, Eyes
    bl happy
    b Eyes
11: mov x25, sp
12: ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    bl tried
    cbnz x0, 121f
    add x0, x21, #BH_VEC
    mov w1, #RT_SIZE
    bl vec_push
    ldr x9, [x25]
    ldr w10, [x25, #8]
    str x9, [x0]
    stp w10, wzr, [x0, #8]          ; RT_DELAY
    bl again
121: add x25, x25, #12
    subs w27, w27, #1
    b.ne 12b
13: b Eyes
; tried(x21, w1, w2, w3) -> x0 RT* or 0. Leaf
tried:
    ldr x0, [x21, #BH_VEC+VEC_PTR]
    ldr w9, [x21, #BH_VEC+VEC_N]
1:  cbz w9, 2f
    ldp w10, w11, [x0]
    ldr w12, [x0, #8]
    cmp w10, w1
    ccmp w11, w2, #0, eq
    ccmp w12, w3, #0, eq
    b.eq 3f
    add x0, x0, #RT_SIZE
    sub w9, w9, #1
    b 1b
2:  mov x0, #0
3:  ret
; again(x0 RT*): JitteredLinearRetry.markAttempt
again:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    LRB 40
    ldr x9, [sp, #16]
    ldr w10, [x9, #RT_DELAY]
    add w10, w10, w0
    add w10, w10, #40
    mov w11, #400
    cmp w10, w11
    csel w10, w10, w11, lt
    str w10, [x9, #RT_DELAY]
    add x10, x23, w10, sxtw
    stp x23, x10, [x9, #RT_PREV]
    ldp x29, x30, [sp], #32
    ret

; GoToPotentialJobSite
apply_start:
    HAS w9, M_POT
    cbz w9, 1f
    ldr w9, [x20, #BR_ACT]
    cmp w9, #A_IDLE
    ccmp w9, #A_WORK, #4, ne
    ccmp w9, #A_PLAY, #4, ne
    b.eq begin
1:  mov w0, #0
    ret
apply_tick:
    BEG
    bl late
    cbnz w0, Byes
    HAS w9, M_POT
    cbz w9, Byes
    LDPOS w0, w1, w2, M_POT
    bl look_block
    mov w3, #1
    fmov s0, #0.5
    bl walk_block
    b Bno
apply_stop:
    CLR M_POT
    ret

; foreign() -> w0 1: its profession is not vanilla's. Leaf
foreign:
    ldr x9, [x19, #P_TD]
    ldr w0, [x9, #TD_FLAGS]
    ubfx w0, w0, #2, #1             ; TDF_FOREIGN
    ret

; PoiCompetitorScan: of two that hold the same site the one with more experience keeps it
rival_start:
    ENTER
    bl foreign
    cbnz w0, Eno
    HAS w9, M_JOB
    cbz w9, Eno
    HAS w9, M_MOBS
    cbz w9, Eno
    LDPOS w0, w1, w2, M_JOB
    bl poi_of
    cbz w0, Eyes
    ldr x9, [x19, #P_TD]
    ldr w28, [x9, #TD_XP]
    ldr x25, [x20, #BR_LIV+VEC_PTR]
    ldr w26, [x20, #BR_LIV+VEC_N]
1:  cbz w26, Eyes
    mov x0, x25
    bl _ai_who
    add x25, x25, #LV_SIZE
    sub w26, w26, #1
    mov x27, x0
    bl isvil
    cbz w0, 1b
    ldrb w9, [x19, #P_VAR2]
    ldrb w10, [x27, #P_VAR2]
    cmp w9, w10
    b.ne 1b
    mov x0, x27
    bl brof
    cbz x0, 1b
    ldr w9, [x0, #M_JOB+M_ON]
    cbz w9, 1b
    LDPOS w1, w2, w3, M_JOB         ; still there when this one lost it
    add x9, x0, #M_JOB+M_V
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl same_block
    b.ne 1b
    ldr x9, [x27, #P_TD]
    ldr w10, [x9, #TD_FLAGS]
    tbnz w10, #2, 1b
    ldr w9, [x9, #TD_XP]
    cmp w28, w9
    b.gt 1b
    CLR M_JOB
    mov w28, w9
    b 1b

; YieldJobSite: a jobless villager leaves the site to one near that has the trade and no site
yield_start:
    ENTER
    HAS w9, M_POT
    cbz w9, Eno
    HAS w9, M_JOB
    cbnz w9, Eno
    HAS w9, M_MOBS
    cbz w9, Eno
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #7, Eno                ; EF2_BABY
    ldrb w9, [x19, #P_VAR2]
    cbnz w9, Eno
    bl foreign
    cbnz w0, Eno
    LDPOS w0, w1, w2, M_POT
    bl poi_of
    cbz w0, Eyes
    mov w28, w0
    ldr x25, [x20, #BR_LIV+VEC_PTR]
    ldr w26, [x20, #BR_LIV+VEC_N]
1:  cbz w26, Eyes
    mov x0, x25
    bl _ai_who
    add x25, x25, #LV_SIZE
    sub w26, w26, #1
    mov x27, x0
    bl isvil
    cbz w0, 1b
    ldrb w9, [x27, #P_VAR2]
    cmp w9, w28                     ; a job's site has its number
    b.ne 1b
    mov x0, x27
    bl brof
    cbz x0, 2f                      ; it has not thought yet
    ldr w9, [x0, #M_POT+M_ON]
    cbnz w9, 1b
    ldr w9, [x0, #M_JOB+M_ON]
    cbz w9, 2f
    LDPOS w1, w2, w3, M_POT
    add x9, x0, #M_JOB+M_V
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl same_block
    b.ne 1b
    CLR M_WALK, M_LOOK, M_POT
    b Eyes
2:  LDPOS w1, w2, w3, M_POT
    mov w4, #1
    ldr x9, [x27, #EN_AI]
    cbz x9, 1b
    mov x0, x27
    bl _nav_create
    cbz x0, 1b
    ldr w9, [x0, #PH_REACHED]
    cbz w9, 1b
    LDPOS w25, w26, w28, M_POT
    CLR M_WALK, M_LOOK, M_POT
    mov x19, x27                    ; LEAVE brings the own ones back
    bl wake
    mov w0, w25
    mov w1, w26
    mov w2, w28
    mov w3, #1
    fmov s0, #0.5
    bl walk_block
    bl look_block
    mov w10, #M_POT
    bl place
    b Eyes

; AssignProfessionFromJobSite
hire_start:
    ENTER
    bl foreign
    cbnz w0, Eno
    HAS w9, M_POT
    cbz w9, Eno
    LDPOS w0, w1, w2, M_POT
    fmov d3, #2.0
    bl closer
    b.pl Eno
    ldp q0, q1, [x20, #M_POT]
    ldp q2, q3, [x20, #M_POT+32]
    stp q0, q1, [x20, #M_JOB]
    stp q2, q3, [x20, #M_JOB+32]
    REMEMBER M_JOB
    CLR M_POT
    bl happy
    ldrb w9, [x19, #P_VAR2]
    cbnz w9, Eyes
    LDPOS w0, w1, w2, M_JOB
    bl poi_of
    cbz w0, Eyes
    cmp w0, #POI_HOME
    b.hs Eyes
    mov w1, w0
    mov x0, x19
    bl _vil_set_profession
    mov w9, #1
    str w9, [x20, #BR_REFRESH]
    b Eyes

; ResetProfession: without a site and never traded it forgets its trade
fire_start:
    BEG
    HAS w9, M_JOB
    cbnz w9, Bno
    bl foreign
    cbnz w0, Bno
    ldrb w9, [x19, #P_VAR2]
    cmp w9, #0
    ccmp w9, #PROF_NITWIT, #4, ne
    b.eq Bno
    ldr x9, [x19, #P_TD]
    ldr w9, [x9, #TD_XP]
    cbnz w9, Bno
    ldrb w9, [x19, #P_COLOR]
    cmp w9, #1
    b.hi Bno
    mov x0, x19
    mov w1, #0
    bl _vil_set_profession
    mov w9, #1
    str w9, [x20, #BR_REFRESH]
    b Byes

; ---------------------------------------------------------------- at work

.set Y_LAST, BH_S               ; i64
at_work:                            ; -> flags mi: at its job site
    LDPOS w0, w1, w2, M_JOB
    MOV64 x9, 0x3ffbae147ae147ae    ; 1.73
    fmov d3, x9
    b closer
work_start:
    BEG
    HAS w9, M_JOB
    cbz w9, Bno
    ldr x9, [x21, #Y_LAST]
    sub x9, x23, x9
    cmp x9, #300
    b.lt Bno
    LRB 2
    cbnz w0, Bno
    str x23, [x21, #Y_LAST]
    bl at_work
    b.pl Bno
    bl begin
    str x23, [x20, #M_WORKED+M_V]
    REMEMBER M_WORKED
    LDPOS w0, w1, w2, M_JOB
    bl look_block
    mov x0, x19
    bl _vil_work_sound
    mov x0, x19
    LDPOS w1, w2, w3, M_JOB
    bl _vm_compost                  ; a farmer's: nothing at another block
    ; the day the clock is in, rounded down
    ldr x9, [x24, #LVL_DAYTIME]
    mov x10, #24000
    sdiv x2, x9, x10
    msub x11, x2, x10, x9
    sub x2, x2, x11, lsr #63
    mov x1, x23
    mov x0, x19
    bl _vil_restock_due
    b Byes
work_tick:
    BEG
    bl late
    cbnz w0, Byes
    HAS w9, M_JOB
    cbz w9, Byes
    bl at_work
    b.pl Byes
    b Bno

; near_site(x9 slot offset, d3 how near) -> w0, w1, w2 the place, flags mi when it is as near; the memory is there
near_site:
    add x9, x20, x9
    ldp w0, w1, [x9, #M_V]
    ldr w2, [x9, #M_V+8]
    b closer
; StrollAroundPoi: P0 slot, P1 how far off it still does
.set N_NEXT, BH_S               ; i64
around_start:
    ENTER 32
    ldp w9, w10, [x22, #DF_P]
    add x11, x20, x9
    ldr w11, [x11, #M_ON]
    cbz w11, Eno
    scvtf d3, w10
    bl near_site
    b.pl Eno
    ldr x9, [x21, #N_NEXT]
    cmp x23, x9
    b.le Eyes
    mov x0, x19
    mov w1, #8
    mov w2, #6
    mov x3, sp
    bl _ai_rand_land
    cbz w0, 1f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    mov w3, #1
    F32 s3, F04
    bl walk_point
    b 2f
1:  CLR M_WALK
2:  add x9, x23, #180
    str x9, [x21, #N_NEXT]
    b Eyes
; StrollToPoi
back_start:
    BEG
    HAS w9, M_JOB
    cbz w9, Bno
    mov w9, #M_JOB
    fmov d3, #10.0
    bl near_site
    b.pl Bno
    ldr x9, [x21, #N_NEXT]
    cmp x23, x9
    b.le Byes
    mov w3, #1
    F32 s0, F04
    bl walk_block
    add x9, x23, #80
    str x9, [x21, #N_NEXT]
    b Byes
; StrollToPoiList: a farmer's farmland
fields_start:
    ENTER
    HAS w9, M_SECOND
    cbz w9, Eno
    HAS w9, M_JOB
    cbz w9, Eno
    ldr w1, [x20, #BR_SITES+VEC_N]
    cbz w1, Eno
    add x0, x24, #LVL_RNG
    bl _lr_bound
    mov w25, w0
    mov w9, #M_JOB
    fmov d3, #6.0
    bl near_site
    b.pl Eno
    ldr x9, [x21, #N_NEXT]
    cmp x23, x9
    b.le Eyes
    ldr x9, [x20, #BR_SITES+VEC_PTR]
    mov w10, #12
    umaddl x9, w25, w10, x9
    ldp w0, w1, [x9]
    ldr w2, [x9, #8]
    mov w3, #1
    fmov s0, #0.5
    bl walk_block
    add x9, x23, #100
    str x9, [x21, #N_NEXT]
    b Eyes

; HarvestFarmland. BH_VEC: the plots around it when it started
.set P_NEXT, BH_S               ; i64
.set P_AT, BH_S+8               ; i32[3] its plot, when P_ON
.set P_ON, BH_S+20              ; u32
.set P_DONE, 56                 ; u32 ticks at work
.set P_LAST, 60                 ; i32 bone meal: its age at the end of the last session
crop_free:                          ; -> flags eq: it neither looks nor walks anywhere. Leaf: clobbers w9, w10
    HAS w9, M_LOOK
    HAS w10, M_WALK
    orr w9, w9, w10
    cmp w9, #0
    ret
aim_plot:                           ; its plot is where it goes and looks
    BEG
    ldp w0, w1, [x21, #P_AT]
    ldr w2, [x21, #P_AT+8]
    bl look_block
    mov w3, #1
    fmov s0, #0.5
    bl walk_block
    FIN
pick_plot:                          ; -> w0 P_ON: one of BH_VEC, by the level's random
    BEG
    ldr w1, [x21, #BH_VEC+VEC_N]
    str wzr, [x21, #P_ON]
    cbz w1, Bno
    add x0, x24, #LVL_RNG
    bl _lr_bound
    ldr x9, [x21, #BH_VEC+VEC_PTR]
    mov w10, #12
    umaddl x9, w0, w10, x9
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    stp w10, w11, [x21, #P_AT]
    str w12, [x21, #P_AT+8]
    mov w9, #1
    str w9, [x21, #P_ON]
    b Byes
at_plot:                            ; -> flags mi: near enough to work on it
    ldp w0, w1, [x21, #P_AT]
    ldr w2, [x21, #P_AT+8]
    fmov d3, #1.0
    b closer
reap_start:
    ENTER
    bl crop_free
    b.ne Eno
    HAS w9, M_SECOND
    cbz w9, Eno
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, Eno
    ldrb w9, [x19, #P_VAR2]
    cmp w9, #PROF_FARMER
    b.ne Eno
    str wzr, [x21, #BH_VEC+VEC_N]
    mov w28, #0                     ; x, then y, then z, each -1 to 1
1:  mov w9, #9
    udiv w10, w28, w9
    msub w11, w10, w9, w28
    mov w9, #3
    udiv w12, w11, w9
    msub w13, w12, w9, w11
    sub w10, w10, #1
    sub w12, w12, #1
    sub w13, w13, #1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    scvtf d3, w10
    scvtf d4, w12
    scvtf d5, w13
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    fcvtms w25, d0
    fcvtms w26, d1
    fcvtms w27, d2
    mov x0, x19
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _vm_plot
    cmp w0, #2
    b.lo 2f
    add x0, x21, #BH_VEC
    mov w1, #12
    bl vec_push
    stp w25, w26, [x0]
    str w27, [x0, #8]
2:  add w28, w28, #1
    cmp w28, #27
    b.ne 1b
    bl pick_plot
    cbz w0, Eno
    bl begin
    ldr x9, [x21, #P_NEXT]
    cmp x23, x9
    b.le Eyes
    bl aim_plot
    b Eyes
reap_tick:
    BEG
    bl late
    cbnz w0, Byes
    ldr w9, [x21, #P_DONE]
    cmp w9, #200
    b.ge Byes
    ldr w10, [x21, #P_ON]
    cbz w10, 2f
    bl at_plot
    b.pl Bno
    ldr x9, [x21, #P_NEXT]
    cmp x23, x9
    b.le 2f
    mov x0, x19
    ldp w1, w2, [x21, #P_AT]
    ldr w3, [x21, #P_AT+8]
    bl _vm_harvest
    cmp w0, #1
    b.ne 2f
    ; it grows: on to another one
    add x0, x21, #BH_VEC
    ldp w1, w2, [x21, #P_AT]
    ldr w3, [x21, #P_AT+8]
    bl vec_find
    cbz x0, 1f
    ldr w9, [x21, #BH_VEC+VEC_N]    ; the others keep their order
    sub w9, w9, #1
    str w9, [x21, #BH_VEC+VEC_N]
    ldr x10, [x21, #BH_VEC+VEC_PTR]
    mov w11, #12
    umaddl x10, w9, w11, x10
0:  cmp x0, x10
    b.hs 1f
    ldr x11, [x0, #12]
    ldr w12, [x0, #20]
    str x11, [x0]
    str w12, [x0, #8]
    add x0, x0, #12
    b 0b
1:  bl pick_plot
    cbz w0, 2f
    add x9, x23, #20
    str x9, [x21, #P_NEXT]
    bl aim_plot
2:  ldr w9, [x21, #P_DONE]
    add w9, w9, #1
    str w9, [x21, #P_DONE]
    b Bno
reap_stop:
    str wzr, [x21, #P_DONE]
    CLR M_LOOK, M_WALK
    add x9, x23, #40
    str x9, [x21, #P_NEXT]
    ret

; UseBonemeal
pick_crop:                          ; -> w0 P_ON: a growing crop around it, each as likely
    ENTER
    str wzr, [x21, #P_ON]
    bl me
    sub w25, w4, #1
    sub w26, w5, #1
    sub w27, w6, #1
    mov w28, #0
    str wzr, [sp, #-16]!
1:  mov w9, #9
    udiv w10, w28, w9
    msub w11, w10, w9, w28
    mov w9, #3
    udiv w12, w11, w9
    msub w13, w12, w9, w11
    add w1, w25, w10
    add w2, w26, w12
    add w3, w27, w13
    stp w1, w2, [sp, #4]
    str w3, [sp, #12]
    mov x0, x19
    bl _vm_plot
    cmp w0, #1
    b.ne 2f
    ldr w1, [sp]
    add w1, w1, #1
    str w1, [sp]
    add x0, x24, #LVL_RNG
    bl _lr_bound
    cbnz w0, 2f
    ldp w9, w10, [sp, #4]
    ldr w11, [sp, #12]
    stp w9, w10, [x21, #P_AT]
    str w11, [x21, #P_AT+8]
    mov w9, #1
    str w9, [x21, #P_ON]
2:  add w28, w28, #1
    cmp w28, #27
    b.ne 1b
    ldr w0, [x21, #P_ON]
    LEAVE
meal_start:
    BEG
    bl crop_free
    b.ne Bno
    ldr w9, [x19, #EN_AGE]
    mov w10, #10
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, Bno
    ldr w10, [x21, #P_LAST]
    cbz w10, 1f
    add w10, w10, #160
    cmp w10, w9
    b.gt Bno
1:  mov x0, x19
    bl _vm_meal
    cbz w0, Bno
    str w1, [sp, #-16]!
    bl pick_crop
    ldr w1, [sp], #16
    cbz w0, Bno
    str w1, [sp, #-16]!
    bl begin
    bl aim_plot
    add x0, x19, #EN_EQUIP
    bl _item_clear
    ldr w9, [sp], #16
    mov w10, #1
    str w9, [x19, #EN_EQUIP+SK_ITEM]
    str w10, [x19, #EN_EQUIP+SK_COUNT]
    str x23, [x21, #P_NEXT]
    str wzr, [x21, #P_DONE]
    b Byes
meal_tick:
    BEG
    bl late
    cbnz w0, Byes
    ldr w9, [x21, #P_DONE]
    cmp w9, #80
    b.ge Byes
    ldr w9, [x21, #P_ON]
    cbz w9, Byes
    ldr x9, [x21, #P_NEXT]
    cmp x23, x9
    b.lt Bno
    bl at_plot
    b.pl Bno
    ldr w9, [x21, #P_DONE]
    add w9, w9, #1
    str w9, [x21, #P_DONE]
    mov x0, x19
    ldp w1, w2, [x21, #P_AT]
    ldr w3, [x21, #P_AT+8]
    bl _vm_feed
    cbz w0, Bno
    bl pick_crop
    add x9, x23, #40
    str x9, [x21, #P_NEXT]
    cbz w0, Bno
    bl aim_plot
    b Bno
meal_stop:
    BEG
    add x0, x19, #EN_EQUIP
    bl _item_clear
    ldr w9, [x19, #EN_AGE]
    str w9, [x21, #P_LAST]
    FIN

; SetWalkTargetFromBlockMemory: P0 slot, P1 speed, P2 near enough | too far << 16, P3 ticks it may be out of reach
go_start:
    ENTER 48
    HAS w9, M_WALK
    cbnz w9, Eno
    ldr w9, [x22, #DF_P]
    add x25, x20, x9
    ldr w9, [x25, #M_ON]
    cbz w9, Eno
    HAS w9, M_NOREACH
    cbz w9, 1f
    ldr x9, [x20, #M_NOREACH+M_V]
    sub x9, x23, x9
    ldrsw x10, [x22, #DF_P+12]
    cmp x9, x10
    b.gt 8f
1:  ldp w0, w1, [x25, #M_V]
    ldr w2, [x25, #M_V+8]
    bl manh
    ldrh w3, [x22, #DF_P+8]
    ldrh w27, [x22, #DF_P+10]
    cmp w9, w27
    b.gt 2f
    cmp w9, w3
    b.le Eyes
    ldr s0, [x22, #DF_P+4]
    bl walk_block
    b Eyes
2:  mov x3, sp
    bl middle
    mov w28, #1000
3:  bl half_pi
    mov x0, x19
    mov w1, #15
    mov w2, #7
    mov x3, sp
    add x4, sp, #24
    bl _ai_rand_towards
    cbz w0, 4f
    ldp d0, d1, [sp, #24]
    ldr d2, [sp, #40]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl manh
    cmp w9, w27
    b.gt 4f
    ldrh w3, [x22, #DF_P+8]
    ldr s0, [x22, #DF_P+4]
    bl walk_block
    b Eyes
4:  subs w28, w28, #1
    b.ne 3b
8:  str wzr, [x25, #M_ON]
    str x23, [x20, #M_NOREACH+M_V]
    REMEMBER M_NOREACH
    b Eyes

; UpdateActivityFromSchedule
clock_start:
    BEG
    bl by_clock
    b Byes

; ---------------------------------------------------------------- with others

; ShowTradesToPlayer. It does not hold up what it sells yet
.set H_LOOK, BH_S               ; i32
show_ok:                            ; -> w0 1
    BEG
    mov w0, #M_INTER
    bl whom
    cmp x0, #1
    b.ne Bno
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #EF2_ALIVE | EF2_BABY
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne Bno
    bl player_here
    tbz w9, #0, Bno                 ; TIF_ALIVE
    mov x0, #1
    bl whod2
    fmov d1, #17.0
    fcmp d0, d1
    b.hi Bno
    b Byes
show_start:
    BEG
    bl show_ok
    cbz w0, Bno
    bl begin
    mov x0, #1
    bl look_who
    mov w9, #40
    str w9, [x21, #H_LOOK]
    b Byes
show_tick:
    BEG
    bl late
    cbnz w0, Byes
    ldr w9, [x21, #H_LOOK]
    cmp w9, #0
    b.le Byes
    bl show_ok
    cbz w0, Byes
    mov x0, #1
    bl look_who
    ADR x9, _ai_player
    ldr w9, [x9, #PV_MAIN]
    cbz w9, 1f
    mov x0, x19
    bl _vil_offers                  ; it makes them when it is first asked
1:  ldr w9, [x21, #H_LOOK]
    mov w10, #40
    cmp w9, w10
    csel w9, w9, w10, lt
    sub w9, w9, #1
    str w9, [x21, #H_LOOK]
    b Bno
show_stop:
    CLR M_INTER
    ret

; pair_ok(w0 slot) -> x0 the villager it remembers, alive and in sight, or 0
pair_ok:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl whom
    str x0, [sp, #16]
    bl isvil
    cbz w0, 1f
    ldr x0, [sp, #16]
    bl sees
1:  ldr x9, [sp, #16]
    cmp w0, #0
    csel x0, x9, xzr, ne
    ldp x29, x30, [sp], #32
    ret
; lock_gaze(x0 EN*): BehaviorUtils.lockGazeAndWalkToEachOther
lock_gaze:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    str x0, [sp, #24]
    bl 1f
    ldr x0, [sp, #24]
    bl brof
    cbz x0, 2f
    ldr w9, [x0, #BR_LIVE]
    cbz w9, 2f
    mov x20, x0
    mov x0, x19
    bl 1f
2:  ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
1:  mov w3, #2
    mov w4, #1
    fmov s0, #0.5
    mov x15, x30
    bl walk_who
    bl look_who
    ret x15
; TradeWithVillager
swap_start:
    BEG
    HAS w9, M_VIS
    cbz w9, Bno
    mov w0, #M_INTER
    bl pair_ok
    cbz x0, Bno
    str x0, [sp, #-16]!
    bl begin
    ldr x0, [sp], #16
    bl lock_gaze
    b Byes
swap_tick:
    BEG
    bl late
    cbnz w0, Byes
    mov w0, #M_INTER
    bl pair_ok
    cbz x0, Byes
    bl whod2
    fmov d1, #5.0
    fcmp d0, d1
    b.hi Bno
    str x0, [sp, #-16]!
    bl lock_gaze
    ldr x1, [sp], #16
    mov x0, x19
    bl _vf_meet
    b Bno
swap_stop:
    CLR M_INTER
    ret

; VillagerMakeLove
.set L_BIRTH, BH_S              ; i64
; love_ok() -> x0 the villager it wants a child with, when both can have one, or 0
love_ok:
    BEG
    mov w0, #M_BREED
    bl pair_ok
    cbz x0, 1f
    str x0, [sp, #-16]!
    bl _vf_can_breed
    cbz w0, 2f
    mov x0, x19
    bl _vf_can_breed
2:  ldr x9, [sp], #16
    cmp w0, #0
    csel x0, x9, xzr, ne
1:  FIN
love_start:
    BEG
    HAS w9, M_BREED
    cbz w9, Bno
    HAS w9, M_VIS
    cbz w9, Bno
    bl love_ok
    cbz x0, Bno
    str x0, [sp, #-16]!
    bl begin
    ldr x0, [sp], #16
    bl lock_gaze
    MRB 50
    add x9, x23, w0, uxtw
    add x9, x9, #275
    str x9, [x21, #L_BIRTH]
    b Byes
love_tick:
    ENTER 16
    ldr x25, [x21, #L_BIRTH]
    cmp x23, x25
    b.gt Eyes
    bl love_ok
    cbz x0, Eyes
    mov x26, x0
    bl whod2
    fmov d1, #5.0
    fcmp d0, d1
    b.hi Eno
    bl lock_gaze
    cmp x23, x25
    b.ge 1f
    MRB 35
    cbnz w0, Eno
    mov x0, x26
    bl heart
    mov x0, x19
    bl heart
    b Eno
1:  mov x0, x19
    bl _vf_eat
    bl child_bed
    mov x27, #0
    cbz w3, 4f
    stp w0, w1, [sp]
    str w2, [sp, #8]
    mov x27, sp
    add x0, x19, #EN_RNG            ; Villager.getBreedOffspring
    bl _lr_double
    ldrb w28, [x19, #P_VAR]
    fmov d1, #0.5
    fcmp d0, d1
    b.lt 2f
    fmov d1, #0.75
    fcmp d0, d1
    b.lt 3f
    ldrb w28, [x26, #P_VAR]
    b 3f
2:  bl me
    mov w1, w4
    mov w2, w5
    mov w3, w6
    mov x0, x24
    ADR x9, _passive_biome_fn
    ldr x9, [x9]
    cbz x9, 21f
    blr x9
    b 22f
21: mov w0, #-1
22: bl _hostile_villager_type
    mov w28, w0
3:  mov x0, x19
    mov w1, #6000
    bl _passive_set_age
4:  mov x0, x19
    mov x1, x26
    mov x2, x27
    mov w3, w28
    bl _vf_birth
    b Eno
love_stop:
    CLR M_BREED
    ret
heart:                              ; (x0 EN*)
    ADR x9, _passive_event_fn
    ldr x9, [x9]
    cbz x9, 1f
    mov w1, #12
    br x9
1:  ret
; child_bed() -> w3 1 and w0, w1, w2 the nearest bed that is nobody's and that it can walk to.
; VillagerMakeLove.takeVacantBed
child_bed:
    ENTER
    mov w0, #1<<POI_HOME
    mov w1, #48
    bl free_places
    mov x25, x0
    mov w26, w1
1:  cbz w26, 9f
    sub w26, w26, #1
    ldp w0, w1, [x25]
    ldr w2, [x25, #8]
    bl cls
    tst w0, #CL_OPEN                ; occupied
    b.ne 2f
    mov x0, x19
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    mov w4, #1
    bl _nav_create
    cbz x0, 2f
    ldr w9, [x0, #PH_REACHED]
    cbnz w9, 3f
2:  add x25, x25, #CD_SIZE
    b 1b
3:  ldp w0, w1, [x25]
    ldr w2, [x25, #8]
    mov w3, #1
    LEAVE
9:  mov w3, #0
    LEAVE

; InteractWith for a child: someone near who can have one too
is_lover:                           ; (x0 who, w1 1 = within 8 blocks) -> w0
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    cbz w1, 1f
    bl whod2
    fmov d1, #30.0
    fadd d1, d1, d1
    fmov d2, #4.0
    fadd d1, d1, d2                 ; 64
    fcmp d0, d1
    b.hi 8f
1:  ldr x0, [sp, #16]
    bl isvil
    cbz w0, 9f
    ldr x0, [sp, #16]
    bl _vf_can_breed
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret
court_start:
    BEG
    HAS w9, M_WALK
    cbnz w9, Bno
    HAS w9, M_VIS
    cbz w9, Bno
    mov x0, x19
    bl _vf_can_breed
    cbz w0, Bno
    ADR x0, is_lover
    mov w1, #0
    bl nearest
    cbz x0, Bno
    ADR x0, is_lover
    mov w1, #1
    bl nearest
    cbz x0, Byes
    mov w10, #M_BREED
    bl keep_who
    bl look_who
    mov w3, #2
    mov w4, #0
    fmov s0, #0.5
    bl walk_who
    b Byes

; GoToWantedItem
fetch_start:
    BEG
    HAS w9, M_ITEM
    cbz w9, Bno
    HAS w9, M_WALK
    cbnz w9, Bno
    add x10, x20, #M_ITEM+M_V
    ldp d0, d1, [x10]
    ldr d2, [x10, #16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    fmov d4, #16.0
    fcmp d3, d4
    b.pl Bno
    add x10, x20, #M_WALK+M_V
    stp d0, d1, [x10]
    str d2, [x10, #16]
    F32 s3, 0x3e59999a              ; 0.2125
    fcvt d3, s3
    fadd d1, d1, d3
    add x10, x20, #M_LOOK+M_V
    stp d0, d1, [x10]
    str d2, [x10, #16]
    mov w9, #TK_POINT
    str w9, [x20, #M_WALK+M_X]
    str w9, [x20, #M_LOOK+M_X]
    mov w9, #F05
    str w9, [x20, #M_WALK+M_SPEED]
    str wzr, [x20, #M_WALK+M_CLOSE]
    REMEMBER M_WALK
    REMEMBER M_LOOK
    b Byes

; ---- for vilfolk.s
; _vbr_items_due(EN*) -> w0 1: its item sensor is due; it is not any more
FN _vbr_items_due
    BEG
    bl brof
    cbz x0, Bno
    ldr w9, [x0, #BR_ITEMS]
    str wzr, [x0, #BR_ITEMS]
    mov w0, w9
    FIN
; _vbr_item_is(EN*, EN* item or 0): what lies there that it wants
FN _vbr_item_is
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x20, x1, [sp, #16]
    bl brof
    cbz x0, 9f
    mov x20, x0
    CLR M_ITEM
    ldr x1, [sp, #24]
    cbz x1, 9f
    REMEMBER M_ITEM
    add x9, x20, #M_ITEM+M_V
    ldp x10, x11, [x1, #EN_POS]
    ldr x12, [x1, #EN_POS+16]
    stp x10, x11, [x9]
    str x12, [x9, #16]
9:  ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; _vbr_wants_golem(EN*) -> w0 1: Villager.wantsToSpawnGolem: it slept within a day and saw no golem lately
FN _vbr_wants_golem
    ldr x10, [x0, #EN_LEVEL]
    ldr x0, [x0, #P_TD]
    cbz x0, 1f
    ldr x0, [x0, #TD_BR]
    cbz x0, 1f
    cbz x10, 2f
    ldr w9, [x0, #M_SLEPT+M_ON]
    cbz w9, 2f
    ldr w9, [x0, #M_GOLEM+M_ON]
    cbnz w9, 2f
    ldr x9, [x0, #M_SLEPT+M_V]
    ldr x10, [x10, #LVL_TIME]
    sub x10, x10, x9
    mov x9, #24000
    cmp x10, x9
    cset w0, lt
1:  ret
2:  mov w0, #0
    ret
; _vbr_golem_seen(EN*): GolemSensor.golemDetected
FN _vbr_golem_seen
    ldr x0, [x0, #P_TD]
    cbz x0, 1f
    ldr x0, [x0, #TD_BR]
    cbz x0, 1f
    mov w9, #1
    str w9, [x0, #M_GOLEM+M_ON]
    mov x9, #599
    str x9, [x0, #M_GOLEM+M_TTL]
1:  ret
; _vbr_witnesses(EN*, fn(EN*)): every living villager that it sees
FN _vbr_witnesses
    ENTER
    mov x19, x0
    mov x28, x1
    bl brof
    cbz x0, 9f
    mov x20, x0
    HAS w9, M_VIS
    cbz w9, 9f
    ldr x25, [x20, #BR_LIV+VEC_PTR]
    ldr w26, [x20, #BR_LIV+VEC_N]
1:  cbz w26, 9f
    mov x0, x25
    add x25, x25, #LV_SIZE
    sub w26, w26, #1
    bl visible
    mov x27, x0
    bl isvil
    cbz w0, 1b
    mov x0, x27
    blr x28
    b 1b
9:  LEAVE
; _vbr_own_bed(EN*, const i32 pos[3]): a new child's home
FN _vbr_own_bed
    ENTER
    mov x19, x0
    mov x25, x1
    bl brain
    ldp w0, w1, [x25]
    ldr w2, [x25, #8]
    mov w10, #M_HOME
    bl place
    LEAVE

; SocializeAtBell
bell_start:
    BEG
    HAS w9, M_MEET
    cbz w9, Bno
    HAS w9, M_VIS
    cbz w9, Bno
    HAS w9, M_INTER
    cbnz w9, Bno
    LRB 100
    cbnz w0, Bno
    mov w9, #M_MEET
    fmov d3, #4.0
    bl near_site
    b.pl Bno
    ADR x0, is_kind
    mov w1, #LK_VILLAGER
    bl nearest
    cbz x0, Bno
    ADR x0, is_kind
    mov w1, #LK_VILLAGER | 32<<8
    bl nearest
    cbz x0, Byes
    mov w10, #M_INTER
    bl keep_who
    bl look_who
    mov w3, #1
    mov w4, #0
    F32 s0, F03
    bl walk_who
    b Byes

; ---------------------------------------------------------------- fear, and raids to come

; VillagerCalmDown
calm_start:
    BEG
    bl scared
    cbnz w0, Byes
    mov w0, #M_HURTBY
    bl whom
    cbz x0, 1f
    bl whod2
    mov w9, #36
    scvtf d1, w9
    fcmp d0, d1
    b.ls Byes
1:  CLR M_HURT, M_HURTBY
    bl by_clock
    b Byes
; SetWalkTargetAwayFrom: P0 slot of whom it flees
flee_start:
    ENTER 32
    ldr w0, [x22, #DF_P]
    bl whom
    cbz x0, Eno
    HAS w9, M_WALK
    cbnz w9, Eno
    bl whod2
    mov w9, #36
    scvtf d1, w9
    fcmp d0, d1
    b.pl Eno
    bl whopos
    mov x25, x0
    mov w26, #10
1:  mov x0, x19
    mov w1, #16
    mov w2, #7
    mov x3, x25
    mov x4, sp
    bl _ai_rand_land_away
    cbz w0, 2f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    F32 s3, F075
    mov w3, #0
    bl walk_point
    b Eyes
2:  subs w26, w26, #1
    b.ne 1b
    b Eyes
; for what is still missing
never_start:
    mov w0, #0
    ret

; ---------------------------------------------------------------- nights: villager.rs start_sleeping, stop_sleeping
.section __TEXT,__const
.p2align 3
Lover: .double 0.6875                   ; 0.5625 + 0.125: where one lies down
Labove: .double 0.4
Lhalfbed: .double 1.14
Ltenth: .double 0.1
Ldegs: .double 57.2957763671875         ; 180 / pi as a float
Lways: .long 0, -1, 0, 1, -1, 0, 1, 0, 0, 0 ; x, z towards the pillow for BR_ASLEEP 1..5
.text
; pillow(x20) -> w0, w1, w2 the block of the bed's head it lies in. Leaf
pillow:
    ldp w0, w1, [x20, #BR_PILLOW]
    ldr w2, [x20, #BR_PILLOW+8]
    ret
; bed_way(x20): BR_ASLEEP as its bed stands now
bed_way:
    BEG
    bl pillow
    mov w3, w2
    mov w2, w1
    mov w1, w0
    mov x0, x24
    bl _lvl_get
    CSTR x1, "facing"
    bl _st_get_str
    mov w9, #5
    cbz x0, 1f
    ldrb w10, [x0]
    mov w9, #1
    cmp w10, #'n'
    b.eq 1f
    mov w9, #2
    cmp w10, #'s'
    b.eq 1f
    mov w9, #3
    cmp w10, #'w'
    b.eq 1f
    mov w9, #4
1:  str w9, [x20, #BR_ASLEEP]
    FIN
; set_bed(x20, w0 1 occupied 0 free): both halves of the bed at BR_PILLOW
set_bed:
    ENTER
    mov w28, w0
    ldr w9, [x20, #BR_ASLEEP]
    sub w9, w9, #1
    ADR x10, Lways
    add x10, x10, x9, lsl #3
    ldp w9, w10, [x10]
    bl pillow
    mov w25, w0
    mov w26, w1
    mov w27, w2
    sub w21, w25, w9                ; the foot
    sub w22, w27, w10
    mov w23, #2
1:  mov w0, w25
    mov w1, w26
    mov w2, w27
    bl cls
    tbz w0, #5, 2f                  ; CL_BED
    mov x0, x24
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    CSTR x1, "occupied"
    CSTR x2, "true"
    CSTR x3, "false"
    cmp w28, #0
    csel x2, x2, x3, ne
    bl _st_with
    mov w4, w0
    mov x0, x24
    mov w1, w25
    mov w2, w26
    mov w3, w27
    mov w5, #UPD_ALL
    bl _lvl_set
2:  cmp w21, w25
    ccmp w22, w27, #0, eq
    b.eq 9f                         ; no way known: no foot
    mov w25, w21
    mov w27, w22
    subs w23, w23, #1
    b.ne 1b
9:  LEAVE
; resize(x0 EN*, s0 width, s1 height, s2 eye): at once for what it looks from, too
resize:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str s2, [sp, #24]
    bl _ent_set_size
    ldr x0, [sp, #16]
    ldr s2, [sp, #24]
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    str s2, [x9, #AI_EYE]
1:  ldp x29, x30, [sp], #32
    ret
; small(x19, x20): a sleeper is 0.2 blocks each way. Its size awake is kept, also when it grows up in bed
small:
    BEG
    ldp s0, s1, [x19, #EN_WIDTH]
    F32 s3, 0x3e4ccccd              ; 0.2
    fcmp s1, s3
    b.eq 1f
    ldr s2, [x19, #E_EYE]
    stp s0, s1, [x20, #BR_DIMS]
    str s2, [x20, #BR_DIMS+8]
    fmov s0, s3
    fmov s1, s3
    fmov s2, s3
    mov x0, x19
    bl resize
1:  FIN
; lie(x19, x20): to its place on the pillow
lie:
    BEG
    bl small
    bl pillow
    fmov d3, #0.5
    adrp x9, Lover@PAGE
    ldr d4, [x9, Lover@PAGEOFF]
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d3
    mov x0, x19
    bl _ent_set_pos
    FIN
; fall_asleep(x19, x20, x23, x24) -> w0 1: in its home
fall_asleep:
    BEG
    LDPOS w0, w1, w2, M_HOME
    stp w0, w1, [x20, #BR_PILLOW]
    str w2, [x20, #BR_PILLOW+8]
    bl cls
    tst w0, #CL_OPEN
    b.ne Bno
    bl bed_way
    mov x0, x19
    bl _nav_stop
    str x23, [x20, #M_SLEPT+M_V]
    REMEMBER M_SLEPT
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    bl lie
    mov w0, #1
    bl set_bed
    b Byes
; get_up(x19, x20, x23, x24): beside the bed, looking at it; where it is without a bed. Remembers it
get_up:
    ENTER
    ldr w25, [x20, #BR_ASLEEP]
    cbz w25, 9f
    ldp s0, s1, [x20, #BR_DIMS]
    ldr s2, [x20, #BR_DIMS+8]
    fcmp s1, #0.0
    b.eq 1f
    mov x0, x19
    bl resize
1:  str x23, [x20, #M_WOKEN+M_V]
    REMEMBER M_WOKEN
    bl pillow
    bl cls
    tbz w0, #5, 8f                  ; CL_BED
    bl bed_way
    ldr w25, [x20, #BR_ASLEEP]
    mov w0, #0
    bl set_bed
    bl pillow
    mov w3, w2
    mov w2, w1
    mov w1, w0
    add w4, w25, #1                 ; as directions are counted: north 2
    cmp w25, #5
    mov w9, #2
    csel w4, w9, w4, eq
    ldr s0, [x19, #EN_YAW]
    mov x0, x24
    bl _bg_getup
    cbnz w0, 2f
    bl pillow                       ; no room anywhere: on top of it
    add w1, w1, #1
    fmov d3, #0.5
    adrp x9, Ltenth@PAGE
    ldr d4, [x9, Ltenth@PAGEOFF]
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d3
2:  fmov d8, d0
    fmov d9, d2
    mov x0, x19
    bl _ent_set_pos
    bl pillow
    fmov d3, #0.5
    scvtf d1, w0
    scvtf d0, w2
    fadd d1, d1, d3
    fadd d0, d0, d3
    fsub d1, d1, d8
    fsub d0, d0, d9
    bl _atan2
    adrp x9, Ldegs@PAGE
    ldr d1, [x9, Ldegs@PAGEOFF]
    fmul d0, d0, d1
    mov x9, #90
    scvtf d1, x9
    fsub d0, d0, d1
    mov x9, #180                    ; into [-180, 180)
    scvtf d1, x9
    fneg d2, d1
    fcmp d0, d2
    b.ge 3f
    fadd d0, d0, d1
    fadd d0, d0, d1
3:  fcvt s0, d0
    str s0, [x19, #EN_YAW]
    str wzr, [x19, #EN_PITCH]
8:  str wzr, [x20, #BR_ASLEEP]
9:  LEAVE
; in_bed(x19, x20, x23, x24): a sleeper's tick before it thinks: LivingEntity.tick checkBedExists, villager.rs ai_step
in_bed:
    ldr w9, [x20, #BR_ASLEEP]
    cbnz w9, 1f
    ret
1:  BEG
    bl pillow
    bl cls
    tbz w0, #5, 2f                  ; CL_BED
    ldr w9, [x20, #BR_ASLEEP]
    cmp w9, #5
    b.ne 3f
    bl lie                          ; just loaded
3:  bl small
    bl bed_way
    str wzr, [x19, #EN_PITCH]
    ldr w9, [x19, #EN_HURTTIME]
    cmp w9, #0
    b.le 4f
2:  bl get_up
4:  FIN
; _vbr_wake(EN*): LivingEntity.die, creatures/mod.rs mob_died: a sleeper gets up first, and its bed is free again
FN _vbr_wake
    ENTER
    mov x19, x0
    ldr x9, [x19, #P_TD]
    cbz x9, 9f
    ldr x20, [x9, #TD_BR]
    cbz x20, 9f
    ldr w9, [x20, #BR_ASLEEP]
    cbz w9, 9f
    ldr x24, [x19, #EN_LEVEL]
    cbz x24, 9f
    ldr x23, [x24, #LVL_TIME]
    bl get_up
9:  LEAVE
; _vbr_asleep(EN*) -> w0 0 awake, or the way its bed faces: 1 north 2 south 3 west 4 east 5 not known; s0 the
; height of its eyes when it stands. Leaf, clobbers nothing else
FN _vbr_asleep
    movi d0, #0
    ldr x0, [x0, #P_TD]
    cbz x0, 1f
    ldr x0, [x0, #TD_BR]
    cbz x0, 1f
    ldr s0, [x0, #BR_DIMS+8]
    ldr w0, [x0, #BR_ASLEEP]
1:  ret

; SleepInBed
.set Z_NEXT, BH_S               ; i64
sleep_start:
    ENTER
    HAS w9, M_HOME
    cbz w9, Eno
    HAS w9, M_WOKEN
    cbz w9, 1f
    ldr x9, [x20, #M_WOKEN+M_V]
    sub x9, x23, x9
    sub x9, x9, #1
    cmp x9, #99                     ; 1 to 99 ticks ago
    b.lo Eno
1:  LDPOS w0, w1, w2, M_HOME
    fmov d3, #2.0
    bl closer
    b.pl Eno
    bl cls
    mov w9, #CL_BED | CL_OPEN
    and w0, w0, w9
    cmp w0, #CL_BED
    b.ne Eno
    bl begin
    ldr x9, [x21, #Z_NEXT]
    cmp x23, x9
    b.le Eyes
    mov x0, #0
    mov x1, #0
    bl close_doors
    bl fall_asleep
    CLR M_WALK, M_NOREACH
    b Eyes
sleep_tick:                         ; for as long as it is night and it lies there
    BEG
    HAS w9, M_HOME
    cbz w9, Byes
    ldr w9, [x20, #BR_ACT]
    cmp w9, #A_REST
    b.ne Byes
    LDPOS w0, w1, w2, M_HOME
    adrp x9, Labove@PAGE
    ldr d0, [x9, Labove@PAGEOFF]
    scvtf d1, w1
    fadd d0, d1, d0
    ldr d1, [x19, #EN_POS+8]
    fcmp d1, d0
    b.le Byes
    adrp x9, Lhalfbed@PAGE
    ldr d3, [x9, Lhalfbed@PAGEOFF]
    bl closer
    b.pl Byes
    b Bno
sleep_stop:
    ldr w9, [x20, #BR_ASLEEP]
    cbz w9, 1f
    BEG
    bl get_up
    add x9, x23, #40
    str x9, [x21, #Z_NEXT]
    FIN
1:  ret
; WakeUp
rise_start:
    BEG
    ldr w9, [x20, #BR_ACT]
    cmp w9, #A_REST
    b.eq Bno
    ldr w9, [x20, #BR_ASLEEP]
    cbz w9, Bno
    bl get_up
    b Byes

; SetClosestHomeAsWalkTarget: to the nearest bed, anybody's, when it has none
.set O_LAST, BH_S               ; i64
.set OC_POS, 0                  ; BH_VEC: beds asked for lately
.set OC_UNTIL, 16
.set OC_SIZE, 24
nearbed_start:
    ENTER 48
    HAS w9, M_WALK
    cbnz w9, Eno
    HAS w9, M_HOME
    cbnz w9, Eno
    ldr x9, [x21, #O_LAST]
    sub x9, x23, x9
    cmp x9, #20
    b.lt Eno
    mov w0, #1 << POI_HOME
    mov w1, #48
    bl places
    ADR x9, vb_cand
    ldr x25, [x9, #VEC_PTR]
    ldr w26, [x9, #VEC_N]
    cbz w26, Eno
    mov w10, #-1
    mov x11, x25
    mov w12, w26
1:  ldr w13, [x11, #CD_D2]
    cmp w13, w10
    csel w10, w13, w10, lo
    add x11, x11, #CD_SIZE
    subs w12, w12, #1
    b.ne 1b
    cmp w10, #4
    b.ls Eno
    bl near_beds
    cbz x0, Eyes
    ldp w9, w1, [x0, #PH_TARGET]
    ldr w2, [x0, #PH_TARGET+8]
    mov w0, w9
    mov w3, #1
    F32 s0, F05
    bl walk_block
    b Eyes
; near_beds(x21 BH*) -> x0 the path to one of vb_cand that it can reach, or 0: at most four new ones each time, none
; of the last while again
near_beds:
    ENTER 48
    ADR x9, vb_cand
    ldr x25, [x9, #VEC_PTR]
    ldr w26, [x9, #VEC_N]
    LRB 20
    add x9, x23, w0, uxtw
    str x9, [x21, #O_LAST]
    mov w27, #0                     ; tried
    mov w28, #0                     ; asked for: at [sp]
2:  cbz w26, 5f
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    add x25, x25, #CD_SIZE
    sub w26, w26, #1
    ldr x9, [x21, #BH_VEC+VEC_PTR]
    ldr w10, [x21, #BH_VEC+VEC_N]
3:  cbz w10, 4f
    ldp w11, w12, [x9]
    ldr w13, [x9, #8]
    add x9, x9, #OC_SIZE
    sub w10, w10, #1
    cmp w11, w1
    ccmp w12, w2, #0, eq
    ccmp w13, w3, #0, eq
    b.eq 2b
    b 3b
4:  add w27, w27, #1
    cmp w27, #5
    b.hs 2b
    mov w9, #12
    mov x10, sp
    umaddl x9, w28, w9, x10
    stp w1, w2, [x9]
    str w3, [x9, #8]
    add w28, w28, #1
    add x0, x21, #BH_VEC
    mov w1, #OC_SIZE
    bl vec_push
    ldur x9, [x25, #-CD_SIZE]
    ldur w10, [x25, #8-CD_SIZE]
    str x9, [x0]
    str x10, [x0, #8]
    ldr x9, [x21, #O_LAST]
    add x9, x9, #40
    str x9, [x0, #OC_UNTIL]
    b 2b
5:  cbz w28, 6f
    mov x0, x19
    mov x1, sp
    mov w2, w28
    mov w3, #1
    bl _nav_create_any
    cbz x0, 6f
    ldr w9, [x0, #PH_REACHED]
    cbz w9, 6f
    LEAVE
6:  cmp w27, #5
    b.hs 9f
    ldr x9, [x21, #BH_VEC+VEC_PTR]  ; those of long ago may be asked for again
    ldr w10, [x21, #BH_VEC+VEC_N]
    ldr x14, [x21, #O_LAST]
    mov x11, x9
    mov w12, #0
7:  cbz w10, 8f
    ldp x15, x16, [x9]
    ldr x17, [x9, #OC_UNTIL]
    add x9, x9, #OC_SIZE
    sub w10, w10, #1
    cmp x17, x14
    b.lt 7b
    stp x15, x16, [x11]
    str x17, [x11, #OC_UNTIL]
    add x11, x11, #OC_SIZE
    add w12, w12, #1
    b 7b
8:  str w12, [x21, #BH_VEC+VEC_N]
9:  mov x0, #0
    LEAVE

; InsideBrownianWalk: a step to a solid block under a roof
.set I_LR, BH_S
indoor_init:
    add x0, x21, #I_LR
    ldr x1, [x20, #BR_SEED]
    b _lr_seed
indoor_start:
    ENTER 32
    HAS w9, M_WALK
    cbnz w9, Eno
    bl me
    mov w25, w4
    mov w26, w5
    mov w27, w6
    mov x0, x24
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _ai_sky
    cbnz w0, Eno
    mov w9, #0
    mov x10, sp
1:  strb w9, [x10, w9, uxtw]
    add w9, w9, #1
    cmp w9, #27
    b.ne 1b
    mov w28, #26
2:  add x0, x21, #I_LR
    add w1, w28, #1
    bl _lr_bound
    mov x10, sp
    ldrb w11, [x10, w28, uxtw]
    ldrb w12, [x10, w0, uxtw]
    strb w12, [x10, w28, uxtw]
    strb w11, [x10, w0, uxtw]
    subs w28, w28, #1
    b.ne 2b
    mov w28, #0
3:  bl indoor_at
    bl _ai_sky
    cbnz w0, 4f
    bl indoor_at
    bl _lvl_get
    bl _st_rec
    ldr w0, [x0, #ST_FLAGS]
    tst w0, #SF_LEGACYSOLID
    b.eq 4f
    bl indoor_at
    mov w0, w1
    mov w1, w2
    mov w2, w3
    mov w3, #0
    F32 s0, F05
    bl walk_block
    b Eyes
4:  add w28, w28, #1
    cmp w28, #27
    b.ne 3b
    b Eyes
; indoor_at(w28, sp of indoor_start) -> x0 LVL*, w1, w2, w3 the block. Leaf
indoor_at:
    ldrb w9, [sp, w28, uxtw]
    mov w10, #9
    udiv w11, w9, w10               ; z
    msub w9, w11, w10, w9
    mov w10, #3
    udiv w12, w9, w10               ; y
    msub w9, w12, w10, w9
    add w1, w25, w9
    sub w1, w1, #1
    add w2, w26, w12
    sub w2, w2, #1
    add w3, w27, w11
    sub w3, w3, #1
    mov x0, x24
    ret

; ---------------------------------------------------------------- small things: the closest village, tag, beds, gifts

; GoToClosestVillage
near_score:                         ; (w1, w2, w3 block) -> d0: _ai_rand_land_by asks it. Leaf
    mov x15, x30
    asr w0, w1, #4
    asr w1, w2, #4
    asr w2, w3, #4
    bl to_village
    neg w9, w9
    scvtf d0, w9
    ret x15
nearvil_start:
    ENTER 32
    HAS w9, M_WALK
    cbnz w9, Eno
    bl villages
    bl my_section
    bl to_village
    cmp w9, #1
    b.le Eno
    mov w25, w9
    mov w26, #5
    mov w27, #0
1:  mov x0, x19
    mov w1, #15
    mov w2, #7
    mov x3, sp
    ADR x4, near_score
    bl _ai_rand_land_by
    cbz w0, 2f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl point_section
    bl to_village
    cmp w9, w25
    b.gt 2f
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov w27, #1
    b.lt 3f
2:  subs w26, w26, #1
    b.ne 1b
    cbz w27, Eyes
3:  fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    mov w3, #4
    fmov s3, #0.5
    bl walk_point
    b Eyes
; point_section(d0, d1, d2) -> w0, w1, w2. Leaf: keeps them
point_section:
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    asr w0, w0, #4
    asr w1, w1, #4
    asr w2, w2, #4
    ret

; PlayTagWithOtherKids: who a child chases is its M_INTER
; prey(x0 const WH* a child) -> x0 whom it chases, or 0
prey:
    BEG
    bl _ai_who
    cmp x0, #1
    b.ls 1f
    bl brof
    cbz x0, 1f
    ldr w9, [x0, #M_INTER+M_ON]
    cbz w9, 1f
    add x0, x0, #M_INTER+M_V
    bl _ai_who
    FIN
1:  mov x0, #0
    FIN
tag_start:
    ENTER 32
    HAS w9, M_BABIES
    cbz w9, Eno
    HAS w9, M_WALK
    cbnz w9, Eno
    LRB 10
    cbnz w0, Eno
    ldr x25, [x20, #BR_BABIES+VEC_PTR]
    ldr w26, [x20, #BR_BABIES+VEC_N]
    mov w27, #0                     ; the friend
    mov w28, #6                     ; how many chase the best one
    mov x22, #0                     ; the best one
1:  cmp w27, w26
    b.hs 4f
    add x0, x25, x27, lsl #4        ; WH_SIZE
    bl prey
    cbz x0, 3f
    cmp x0, x19
    b.eq 6f
    str x0, [sp]
    stp wzr, wzr, [sp, #8]          ; how many chase the same one, by whom
2:  ldr w9, [sp, #12]
    add x0, x25, x9, lsl #4
    bl prey
    ldr x9, [sp]
    ldp w10, w11, [sp, #8]
    cmp x0, x9
    cinc w10, w10, eq
    add w11, w11, #1
    stp w10, w11, [sp, #8]
    cmp w11, w26
    b.lo 2b
    cmp w10, w28
    b.hs 3f
    mov w28, w10
    mov x22, x9
3:  add w27, w27, #1
    b 1b
4:  mov x0, x22
    cbnz x0, 5f
    mov x0, x25                     ; nobody is chased: the first friend
    cbz w26, Eyes
    bl _ai_who
    cbz x0, Eyes
5:  mov w10, #M_INTER
    bl keep_who
    bl look_who
    mov w3, #1
    mov w4, #0
    F32 s0, F06
    bl walk_who
    b Eyes
6:  bl villages                     ; chased: away, but not out of the village
    mov w25, #10
7:  mov x0, x19
    mov w1, #20
    mov w2, #8
    mov x3, sp
    bl _ai_rand_land
    cbz w0, 8f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl point_section
    bl to_village
    cmp w9, #1
    b.gt 8f
    mov w3, #0
    F32 s3, F06
    bl walk_point
    b Eyes
8:  subs w25, w25, #1
    b.ne 7b
    b Eyes

; JumpOnBed
.set U_BED, BH_S                ; i32[3]
.set U_TIME, BH_S+12            ; i32 ticks left to get there
.set U_JUMPS, BH_S+16
.set U_REST, BH_S+20            ; ticks to the next jump
hop_start:
    BEG
    HAS w9, M_BED
    cbz w9, Bno
    HAS w9, M_WALK
    cbnz w9, Bno
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, Bno                 ; EF2_BABY
    bl begin
    LDPOS w0, w1, w2, M_BED
    stp w0, w1, [x21, #U_BED]
    str w2, [x21, #U_BED+8]
    mov w3, #0
    fmov s0, #0.5
    bl walk_block
    LRB 4
    add w9, w0, #3
    mov w10, #100
    stp w10, w9, [x21, #U_TIME]
    str wzr, [x21, #U_REST]
    b Byes
hop_tick:
    ENTER
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, Eyes
    ldp w0, w1, [x21, #U_BED]
    ldr w2, [x21, #U_BED+8]
    bl cls
    tbz w0, #5, Eyes                ; CL_BED
    bl me
    mov w0, w4
    mov w1, w5
    mov w2, w6
    bl cls
    ubfx w25, w0, #5, #1            ; in the block of a bed
    bl me
    mov w0, w4
    sub w1, w5, #1
    mov w2, w6
    bl cls
    ubfx w26, w0, #5, #1
    orr w26, w26, w25               ; or over one
    ldp w9, w10, [x21, #U_TIME]
    cbnz w26, 1f
    cmp w9, #0
    b.le Eyes
    sub w9, w9, #1
    str w9, [x21, #U_TIME]
    b Eno
1:  cmp w10, #0
    b.le Eyes
    ldr w11, [x21, #U_REST]
    cmp w11, #0
    b.le 2f
    sub w11, w11, #1
    str w11, [x21, #U_REST]
    b Eno
2:  cbz w25, Eno
    sub w10, w10, #1
    mov w11, #5
    stp w10, w11, [x21, #U_JUMPS]
    mov x0, x19
    bl _ai_jump
    b Eno

; GiveGiftToHero
.set Z_NEXT, BH_S               ; i32 looks at a hero until the next gift
.set Z_GIVEN, BH_S+4
.set Z_FROM, BH_S+8             ; i64
gift_init:
    mov w9, #600
    str w9, [x21, #Z_NEXT]
    ret
hero_here:                          ; -> flags ne: the player it sees is a hero of the village
    BEG
    HAS w9, M_VPLAYER
    cbz w9, 1f
    bl _vil_hero
    cmn w0, #1
    FIN
1:  cmp w9, #0
    FIN
gift_start:
    BEG
    bl hero_here
    b.eq Bno
    ldr w9, [x21, #Z_NEXT]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x21, #Z_NEXT]
    b Bno
1:  bl begin
    str wzr, [x21, #Z_GIVEN]
    str x23, [x21, #Z_FROM]
    mov x0, #1
    mov w10, #M_INTER
    bl keep_who
    bl look_who
    b Byes
gift_tick:
    BEG
    bl late
    cbnz w0, Byes
    bl hero_here
    b.eq Byes
    ldr w9, [x21, #Z_GIVEN]
    cbnz w9, Byes
    mov x0, #1
    bl look_who
    bl me
    ADR x9, _ai_player + PV_POS
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl dsq
    cmp x9, #25
    b.ge 1f
    ldr x9, [x21, #Z_FROM]
    sub x9, x23, x9
    cmp x9, #20
    b.le Bno
    mov w9, #1
    str w9, [x21, #Z_GIVEN]
    mov x0, x19
    bl _vf_gift
    b Bno
1:  mov x0, #1
    mov w3, #5
    mov w4, #1
    fmov s0, #0.5
    bl walk_who
    b Bno
gift_stop:
    BEG
    MOV32 w1, 6001
    add x0, x24, #LVL_RNG
    bl _lr_bound
    add w0, w0, #600
    str w0, [x21, #Z_NEXT]
    CLR M_INTER, M_WALK, M_LOOK
    FIN

; ---------------------------------------------------------------- what an iron golem has to do with them

; passive.s calls these through _passive_village_fn. x0 is the golem
.macro GOLEM locals=0
    ENTER \locals
    mov x19, x0
    ldr x24, [x0, #EN_LEVEL]
.endm
; golem_away(EN*) -> w0 1: it is outside the village: MoveBackToVillageGoal
golem_away:
    GOLEM
    bl villages
    bl my_section
    bl to_village
    cmp w9, #1
    cset w0, gt
    LEAVE
; golem_back(EN*, x1 f64[3] out) -> w0 1: a spot on the way back
golem_back:
    GOLEM 32
    mov x25, x1
    bl villages
    mov x3, sp
    bl nearer
    cbz w0, Eno
    bl half_pi
    mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, sp
    mov x4, x25
    bl _ai_rand_towards
    LEAVE
; golem_round(EN*, x1 f64[3] out, w2 1: first to a villager who wants a golem, 0: first to a place of theirs) -> w0 1:
; GolemRandomStrollInVillageGoal
golem_round:
    GOLEM
    mov x25, x1
    mov w26, w2
    cbz w2, 1f
    bl to_them
    cbnz w0, Eyes
    bl to_theirs
    LEAVE
1:  bl to_theirs
    cbnz w0, Eyes
    bl to_them
    LEAVE
to_them:                            ; (x19, x24, x25)
    ENTER 64
    mov w9, #32
    scvtf d0, w9
    fmov d1, d0
    fmov d2, d0
    mov x0, sp
    bl box_round
    mov x0, x24
    mov x1, sp
    ADR x2, vb_ents
    mov w3, #NEAR_CAP
    bl _ent_in_box
    ADR x26, vb_ents
    mov w27, w0
    mov x28, x26
    mov w22, #0
1:  cbz w27, 3f
    ldr x21, [x28], #8
    sub w27, w27, #1
    mov x0, x21
    bl isvil
    cbz w0, 1b
    mov x0, x21
    bl _vbr_wants_golem
    cbz w0, 1b
    str x21, [x26, w22, uxtw #3]
    add w22, w22, #1
    b 1b
3:  cbz w22, Eno
    add x0, x24, #LVL_RNG
    mov w1, w22
    bl _lr_bound
    ldr x3, [x26, w0, uxtw #3]
    add x3, x3, #EN_POS
4:  mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x4, x25
    bl _ai_rand_land_towards
    LEAVE
.set PL_CAP, 64
to_theirs:                          ; (x19, x24, x25)
    ENTER 16+125*4+12+PL_CAP*12
    bl villages
    bl my_section
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w23, #0                     ; sections of the village among the 125 around it
    mov w28, #0
1:  mov w9, #25
    udiv w12, w28, w9               ; z
    msub w10, w12, w9, w28
    mov w9, #5
    udiv w13, w10, w9               ; y
    msub w14, w13, w9, w10          ; x
    add w0, w20, w14
    sub w0, w0, #2
    add w1, w21, w13
    sub w1, w1, #2
    add w2, w22, w12
    sub w2, w2, #2
    bl to_village
    cbnz w9, 2f
    add x9, sp, #16
    str w28, [x9, w23, uxtw #2]
    add w23, w23, #1
2:  add w28, w28, #1
    cmp w28, #125
    b.ne 1b
    cbz w23, Eno
    add x0, x24, #LVL_RNG
    mov w1, w23
    bl _lr_bound
    add x9, sp, #16
    ldr w28, [x9, w0, uxtw #2]
    mov w9, #25
    udiv w12, w28, w9
    msub w10, w12, w9, w28
    mov w9, #5
    udiv w13, w10, w9
    msub w14, w13, w9, w10
    add w1, w20, w14
    sub w1, w1, #2
    add w2, w21, w13
    sub w2, w2, #2
    add w3, w22, w12
    sub w3, w3, #2
    lsl w1, w1, #4
    lsl w2, w2, #4
    lsl w3, w3, #4
    add w1, w1, #8
    add w2, w2, #8
    add w3, w3, #8
    mov x0, x24
    add x4, sp, #16
    mov w5, #PL_CAP
    mov w6, #8
    bl pois_in
    cbz w0, Eno
    mov w1, w0
    add x0, x24, #LVL_RNG
    bl _lr_bound
    mov w9, #12
    add x10, sp, #16
    umaddl x9, w0, w9, x10
    ldp w0, w1, [x9]
    ldr w2, [x9, #8]
    add x3, sp, #16
    bl middle
    add x3, sp, #16
    b 4b
; box_round(x0 f64[6], d0, d1, d2): the box of x19, grown by so much. Leaf
box_round:
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    ldp s6, s7, [x19, #EN_WIDTH]
    fcvt d6, s6
    fcvt d7, s7
    fmov d16, #0.5
    fmul d6, d6, d16
    fadd d16, d6, d0
    fadd d17, d6, d2
    fsub d18, d3, d16
    fsub d19, d4, d1
    stp d18, d19, [x0]
    fsub d18, d5, d17
    fadd d19, d3, d16
    stp d18, d19, [x0, #16]
    fadd d18, d4, d7
    fadd d18, d18, d1
    fadd d19, d5, d17
    stp d18, d19, [x0, #32]
    ret
; golem_foe(EN*) -> w0 1: DefendVillageTargetGoal: the player is near and in sight, and a villager it sees thinks
; as badly of them as -100
golem_foe:
    GOLEM 64
    ldr w9, [x24, #LVL_DIFFICULTY]
    cbz w9, Eno
    ADR x25, _ai_player
    ldr w9, [x25, #PV_FLAGS]
    mov w10, #TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    b.ne Eno
    ldr x9, [x25, #PV_LEVEL]
    cmp x9, x24
    b.ne Eno
    fmov d0, #10.0
    fmov d1, #8.0
    fmov d2, #10.0
    mov x0, sp
    bl box_round
    mov x9, sp
    add x10, x25, #PV_BOX
    mov w11, #3
1:  ldr d0, [x9]                    ; the two boxes overlap
    ldr d1, [x10, #24]
    fcmp d0, d1
    b.pl Eno
    ldr d0, [x9, #24]
    ldr d1, [x10]
    fcmp d1, d0
    b.pl Eno
    add x9, x9, #8
    add x10, x10, #8
    subs w11, w11, #1
    b.ne 1b
    ldr d8, [x25, #PV_VIS]
    fmov d1, #1.0
    fcmp d8, #0.0
    fcsel d8, d8, d1, ne
    mov w9, #64
    scvtf d1, w9
    fmul d8, d8, d1
    fmov d1, #2.0
    fmaxnm d8, d8, d1
    fmul d8, d8, d8
    mov x0, #1
    bl whod2
    fcmp d0, d8
    b.hi Eno
    mov x0, x19
    mov x1, #1
    bl _ai_sees
    cbz w0, Eno
    mov x0, x24
    mov x1, sp
    ADR x2, vb_ents
    mov w3, #NEAR_CAP
    bl _ent_in_box
    mov w26, w0
    ADR x27, vb_ents
2:  cbz w26, Eno
    ldr x28, [x27], #8
    sub w26, w26, #1
    mov x0, x28
    bl isvil
    cbz w0, 2b
    ldp d0, d1, [x28, #EN_POS]      ; its feet are in the box
    ldr d2, [x28, #EN_POS+16]
    mov x9, sp
    .irp i, 0, 1, 2
    ldr d3, [x9, #8*\i]
    ldr d4, [x9, #24+8*\i]
    fcmp d\i, d3
    b.mi 2b
    fcmp d\i, d4
    b.pl 2b
    .endr
    mov x0, x19
    mov x1, x28
    bl _ai_sees
    cbz w0, 2b
    mov x0, x28
    bl _vil_reputation
    cmn w0, #100
    b.gt 2b
    b Eyes

; ---------------------------------------------------------------- bells and raids. The raid itself is raid.s

; raid_now(x19, x24) -> w0 0 no raid where it stands, 1 before a wave, 2 a wave is out, 3 won, 4 lost
raid_now:
    BEG
    bl me
    mov x0, x24
    mov w1, w4
    mov w2, w5
    mov w3, w6
    bl _raid_status
    FIN
; open_sky(w0, w1, w2 block) -> w0 1: MoveToSkySeeingSpot.hasNoBlocksAbove
open_sky:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w2, [sp, #16]
    mov w3, w2
    mov w2, w1
    mov w1, w0
    mov x0, x24
    bl _ai_sky
    cbz w0, 1f
    mov x0, x24
    ldp w1, w2, [sp, #16]
    bl _lvl_height
    scvtf d0, w0
    ldr d1, [x19, #EN_POS+8]
    fcmp d0, d1
    cset w0, ls
1:  ldp x29, x30, [sp], #32
    ret

; ReactToBell
hear_start:
    BEG
    HAS w9, M_BELL
    cbz w9, Bno
    bl raid_now
    cbnz w0, Byes
    mov w0, #A_HIDE
    bl set_act
    b Byes
; SetRaidStatus
raid_start:
    BEG
    LRB 20
    cbnz w0, Bno
    bl raid_now
    cbz w0, Byes
    cmp w0, #1
    mov w9, #A_PRERAID
    mov w10, #A_RAID
    csel w0, w9, w10, eq
    str w0, [x20, #BR_DEF]
    bl set_act
    b Byes
; ResetRaidStatus
peace_start:
    BEG
    LRB 20
    cbnz w0, Bno
    bl raid_now
    tst w0, #3                      ; none, or lost
    b.ne Byes
    mov w9, #A_IDLE
    str w9, [x20, #BR_DEF]
    bl by_clock
    b Byes
; RingBell
ring_start:
    ENTER
    HAS w9, M_MEET
    cbz w9, Eno
    add x0, x24, #LVL_RNG
    bl _lr_float
    F32 s1, 0x3f733333              ; 0.95
    fcmp s0, s1
    b.le Eno
    LDPOS w25, w26, w27, M_MEET
    bl me
    mov w0, w25
    mov w1, w26
    mov w2, w27
    bl dsq
    cmp x9, #9
    b.hs Eyes
    bl poi_of
    cmp w0, #POI_MEET
    b.ne Eyes
    mov x0, x24
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    mov w21, w0
    CSTR x1, "facing"
    bl _st_get_str
    mov w2, #2
    cbz x0, 1f
    ldrb w9, [x0]
    mov w10, #3
    cmp w9, #'s'
    csel w2, w10, w2, eq
    mov w10, #4
    cmp w9, #'w'
    csel w2, w10, w2, eq
    mov w10, #5
    cmp w9, #'e'
    csel w2, w10, w2, eq
1:  ADR x28, _bx
    ldr x22, [x28, #80]             ; BX_LVL of blk.inc
    str x24, [x28, #80]
    add w9, w26, #2048              ; P of blk.inc: y, z, x from below
    mov w10, #0x2000000
    add w10, w10, w27
    add x9, x9, x10, lsl #12
    sxtw x10, w25
    add x0, x9, x10, lsl #38
    mov w1, w21
    bl _bx_bellring
    str x22, [x28, #80]
    b Eyes

; RaidSequence with a gate, after a victory
party_start:
    BEG
    bl raid_now
    cmp w0, #3
    b.ne Bno
    bl trig_start
    FIN
; MoveToSkySeeingSpot: P0 speed
sky_start:
    HAS w9, M_WALK
    cbz w9, 1f
    mov w0, #0
    ret
1:  ENTER
    bl me
    mov w25, w4
    mov w26, w5
    mov w27, w6
    mov x0, x24
    mov w1, w25
    mov w2, w26
    mov w3, w27
    bl _ai_sky
    cbnz w0, Eno
    ldr w23, [x22, #DF_P]
    mov w28, #10
2:  MRB 20
    add w9, w25, w0
    sub w20, w9, #10
    MRB 6
    add w9, w26, w0
    sub w21, w9, #3
    MRB 20
    add w9, w27, w0
    sub w22, w9, #10
    mov w0, w20
    mov w1, w21
    mov w2, w22
    bl open_sky
    cbnz w0, 3f
    subs w28, w28, #1
    b.ne 2b
    b Eyes
3:  mov w0, w20
    mov w1, w21
    mov w2, w22
    mov w3, #0
    fmov s0, w23
    ldr x9, [x19, #P_TD]
    ldr x20, [x9, #TD_BR]
    bl walk_block
    b Eyes
; CelebrateVillagersSurvivedRaid
cheer_start:
    BEG
    bl raid_now
    cmp w0, #3
    b.ne Bno
    bl me
    mov w0, w4
    mov w1, w5
    mov w2, w6
    bl open_sky
    cbz w0, Bno
    bl begin
    b Byes
cheer_tick:
    BEG
    bl late
    cbnz w0, Byes
    bl raid_now
    cbz w0, Byes
    MRB 100
    cbnz w0, 1f
    mov x0, x19
    CSTR x1, "minecraft:entity.villager.celebrate"
    bl _vil_voice
1:  MRB 200
    cbnz w0, Bno
    bl me
    mov w0, w4
    mov w1, w5
    mov w2, w6
    bl open_sky
    cbz w0, Bno
    MRB 16
    str x0, [sp, #-16]!
    MRB 3
    mov w2, w0
    ldr x1, [sp], #16
    mov x0, x19
    bl _vf_rocket
    b Bno
cheer_stop:
    b by_clock

; LocateHidingPlace: P0 how far it looks, P1 speed, P2 near enough, P3 1 = only before and during a wave
hide_start:
    ENTER
    ldr w9, [x22, #DF_P+12]
    cbz w9, 1f
    bl raid_now
    sub w0, w0, #1
    cmp w0, #1
    b.hi Eno
1:  HAS w9, M_WALK
    cbnz w9, Eno
    ldr w28, [x22, #DF_P+8]
    mov w0, #1 << POI_HOME
    add w1, w28, #1
    bl places
    ADR x9, vb_cand
    ldr w10, [x9, #VEC_N]
    cbz w10, 2f
    ldr x9, [x9, #VEC_PTR]
    ldp w0, w1, [x9]
    ldr w2, [x9, #8]
    scvtf d3, w28
    bl closer
    b.mi 5f
2:  mov w0, #1 << POI_HOME
    ldr w1, [x22, #DF_P]
    bl places
    ADR x9, vb_cand
    ldr x25, [x9, #VEC_PTR]
    ldr w26, [x9, #VEC_N]
    cbz w26, 4f
    mov w27, w26                    ; Util.toShuffledList, and the first of it
3:  cmp w27, #2
    b.lo 31f
    add x0, x19, #EN_RNG
    mov w1, w27
    bl _lr_bound
    sub w27, w27, #1
    mov w9, #CD_SIZE
    umaddl x10, w27, w9, x25
    umaddl x11, w0, w9, x25
    ldp x12, x13, [x10]
    ldp x14, x15, [x11]
    stp x14, x15, [x10]
    stp x12, x13, [x11]
    b 3b
31: ldp w0, w1, [x25]
    ldr w2, [x25, #8]
    b 5f
4:  HAS w9, M_HOME
    cbz w9, Eyes
    LDPOS w0, w1, w2, M_HOME
5:  CLR M_PATH, M_LOOK, M_BREED, M_INTER
    add x9, x20, #M_HIDE+M_V
    stp w0, w1, [x9]
    str w2, [x9, #8]
    REMEMBER M_HIDE
    scvtf d3, w28
    bl closer
    b.mi Eyes
    mov w3, w28
    ldr s0, [x22, #DF_P+4]
    bl walk_block
    b Eyes
; SetHiddenState
.set J_HIDDEN, BH_S             ; u32 ticks it was near its hiding place
hidden_start:
    BEG
    HAS w9, M_HIDE
    cbz w9, Bno
    HAS w9, M_BELL
    cbz w9, Bno
    ldr x9, [x20, #M_BELL+M_V]
    add x9, x9, #300
    cmp x9, x23
    b.le 1f
    ldr w9, [x21, #J_HIDDEN]
    cmp w9, #300
    b.gt 1f
    bl me
    LDPOS w0, w1, w2, M_HIDE
    bl dsq
    cmp x9, #9
    b.hs Byes
    ldr w9, [x21, #J_HIDDEN]
    add w9, w9, #1
    str w9, [x21, #J_HIDDEN]
    b Byes
1:  CLR M_BELL, M_HIDE
    bl by_clock
    str wzr, [x21, #J_HIDDEN]
    b Byes

; ---------------------------------------------------------------- the tables
.macro TYPE name, start, tick=0, stop=0, init=0, vec=0
    .section __DATA,__const
    .p2align 3
\name:
    .quad \start, \tick, \stop, \init, \vec
    .text
.endm
TYPE T_GATE, gate_start, gate_tick, gate_stop, gate_init
TYPE T_TRIG, trig_start, 0, 0, gate_init
TYPE T_SWIM, swim_start, swim_tick
TYPE T_GAZE, gaze_start, gaze_tick, gaze_stop
TYPE T_FEAR, fear_start, fear_tick, fear_stop
TYPE T_SINK, sink_start, sink_tick, sink_stop
TYPE T_SHOP, shop_start, shop_tick, shop_stop
TYPE T_DOOR, door_start
TYPE T_IDLE, begin, idle_tick
TYPE T_LOOK, look_start
TYPE T_INTER, meet_start
TYPE T_GREET, greet_start
TYPE T_NEARLOOK, near_look_start
TYPE T_STROLL, stroll_start
TYPE T_CHECK, check_start
TYPE T_TAKE, take_start, 0, 0, 0, 1
TYPE T_APPLY, apply_start, apply_tick, apply_stop
TYPE T_RIVAL, rival_start
TYPE T_YIELD, yield_start
TYPE T_HIRE, hire_start
TYPE T_FIRE, fire_start
TYPE T_WORK, work_start, work_tick
TYPE T_AROUND, around_start
TYPE T_BACK, back_start
TYPE T_FIELDS, fields_start
TYPE T_GO, go_start
TYPE T_CLOCK, clock_start
TYPE T_SHOW, show_start, show_tick, show_stop
TYPE T_SWAP, swap_start, swap_tick, swap_stop
TYPE T_BELL, bell_start
TYPE T_CALM, calm_start
TYPE T_FLEE, flee_start
TYPE T_RAID, raid_start
TYPE T_SLEEP, sleep_start, sleep_tick, sleep_stop
TYPE T_RISE, rise_start
TYPE T_NEARBED, nearbed_start, 0, 0, 0, 1
TYPE T_INDOOR, indoor_start, 0, 0, indoor_init
TYPE T_HEAR, hear_start
TYPE T_PEACE, peace_start
TYPE T_RING, ring_start
TYPE T_PARTY, party_start, 0, 0, gate_init
TYPE T_SKY, sky_start
TYPE T_CHEER, cheer_start, cheer_tick, cheer_stop
TYPE T_HIDE, hide_start
TYPE T_HIDDEN, hidden_start
TYPE T_LOVE, love_start, love_tick, love_stop
TYPE T_COURT, court_start
TYPE T_FETCH, fetch_start
TYPE T_REAP, reap_start, reap_tick, reap_stop, 0, 1
TYPE T_MEAL, meal_start, meal_tick, meal_stop
TYPE T_HOP, hop_start, hop_tick
TYPE T_NEARVIL, nearvil_start
TYPE T_TAG, tag_start
TYPE T_GIFT, gift_start, gift_tick, gift_stop, gift_init

.macro DF ty, prio, act, w, p0=0, p1=0, p2=0, p3=0, kids=0, nk=0
    .quad \ty
    .long \prio, \act, \p0, \p1, \p2, \p3
    .quad \kids
    .long \nk, \w, 0, 0
    .quad 0
.endm
.macro KIDS name
    .p2align 4
\name:
    .set nkids, 0
.endm
.macro KID w, ty, p0=0, p1=0, p2=0, p3=0
    DF \ty, 0, 0, \w, \p0, \p1, \p2, \p3
    .set nkids, nkids+1
.endm
.section __DATA,__vbk
KIDS K_MINIMAL
    KID 2, T_LOOK, LK_VILLAGER|LK_D64
    KID 2, T_LOOK, LK_PLAYER|LK_D64
    KID 8, T_IDLE, 30, 60
.set N_MINIMAL, nkids
KIDS K_FULL
    KID 8, T_LOOK, LK_CAT|LK_D64
    KID 2, T_LOOK, LK_VILLAGER|LK_D64
    KID 2, T_LOOK, LK_PLAYER|LK_D64
.irp c, 1, 5, 3, 4, 6, 0            // creature, water creature, axolotls, underground water creature, water ambient, monster
    KID 1, T_LOOK, (LK_CATEGORY+\c)|LK_D64
.endr
    KID 2, T_IDLE, 30, 60
.set N_FULL, nkids
KIDS K_PLAY
    KID 2, T_INTER, LK_VILLAGER
    KID 1, T_INTER, LK_CAT
    KID 1, T_STROLL, F05, 10, 7
    KID 1, T_NEARLOOK
    KID 2, T_HOP, 60, 60
    KID 2, T_IDLE, 20, 40
.set N_PLAY, nkids
.macro WORKKIDS name, harvest, meal
KIDS \name
    KID 7, T_WORK, 60, 60
    KID 2, T_AROUND, M_JOB, 4
    KID 5, T_BACK
    KID 5, T_FIELDS
    KID \harvest, T_REAP, 60, 60
    KID \meal, T_MEAL, 60, 60
.set N_WORK, nkids
.endm
WORKKIDS K_WORK, 5, 7
WORKKIDS K_FARM, 2, 4
KIDS K_MEET
    KID 2, T_AROUND, M_MEET, 40
    KID 2, T_BELL
.set N_MEET, nkids
KIDS K_SWAP
    KID 1, T_SWAP, 60, 60
KIDS K_REST
    KID 1, T_NEARBED
    KID 4, T_INDOOR
    KID 2, T_NEARVIL
    KID 2, T_IDLE, 20, 40
.set N_REST, nkids
KIDS K_IDLE
    KID 2, T_INTER, LK_VILLAGER
    KID 1, T_COURT
    KID 1, T_INTER, LK_CAT
    KID 1, T_STROLL, F05, 10, 7
    KID 1, T_NEARLOOK
    KID 1, T_HOP, 60, 60
    KID 1, T_IDLE, 30, 60
.set N_IDLE, nkids
KIDS K_LOVE
    KID 1, T_LOVE, 350, 350
KIDS K_ALARM
    KID 6, T_GO, M_MEET, F075, 2|150<<16, 200
    KID 2, T_STROLL, F075, 10, 7
.set N_ALARM, nkids
KIDS K_PARTY
    KID 5, T_SKY, F05
    KID 2, T_STROLL, F055, 10, 7
.set N_PARTY, nkids

.macro T prio, act, ty, p0=0, p1=0, p2=0, p3=0
    DF \ty, \prio, \act, 0, \p0, \p1, \p2, \p3
    .set ntops, ntops+1
.endm
.macro G prio, act, kids, nk, absent=0, erase=0, ordered=0, ty=T_GATE
    DF \ty, \prio, \act, 0, 1-\ordered, \absent, \erase, 0, \kids, \nk
    .set ntops, ntops+1
.endm
; VillagerGoalPackages, in Horizon's order. kind 0 baby, 1 adult, 2 farmer
.macro PACKAGES name, kind, work
    .p2align 4
\name:
    .set ntops, 0
.if \kind == 0
    T 0, A_PLAY, T_SINK, 80, 120
    G 5, A_PLAY, K_FULL, N_FULL
    T 5, A_PLAY, T_TAG
    G 5, A_PLAY, K_PLAY, N_PLAY, M_BABIES
    T 99, A_PLAY, T_CLOCK
.else
    G 5, A_WORK, K_MINIMAL, N_MINIMAL
    G 5, A_WORK, \work, N_WORK
    T 10, A_WORK, T_SHOW, 400, 1600
    T 10, A_WORK, T_GREET
    T 2, A_WORK, T_GO, M_JOB, F05, 9|100<<16, 1200
    T 3, A_WORK, T_GIFT, 100, 100
    T 99, A_WORK, T_CLOCK
.endif
    T 0, A_CORE, T_SWIM, 60, 60
    T 0, A_CORE, T_DOOR
    T 0, A_CORE, T_GAZE, 45, 90
    T 0, A_CORE, T_FEAR, 60, 60
    T 0, A_CORE, T_RISE
    T 0, A_CORE, T_HEAR
    T 0, A_CORE, T_RAID
    T 0, A_CORE, T_CHECK, FI_HELD, M_JOB
    T 0, A_CORE, T_CHECK, FI_ACQ, M_POT
    T 1, A_CORE, T_SINK, 150, 250
    T 2, A_CORE, T_RIVAL
    T 3, A_CORE, T_SHOP, 0x7fffffff, 0x7fffffff
    T 5, A_CORE, T_FETCH
    T 6, A_CORE, T_TAKE, FI_ACQ, M_POT, 1
    T 7, A_CORE, T_APPLY, 1200, 1200
    T 8, A_CORE, T_YIELD
    T 10, A_CORE, T_TAKE, FI_HOME, M_HOME, 2
    T 10, A_CORE, T_TAKE, FI_MEET, M_MEET, 3
    T 10, A_CORE, T_HIRE
    T 10, A_CORE, T_FIRE
    G 2, A_MEET, K_MEET, N_MEET, 0, 0, 0, T_TRIG
    T 10, A_MEET, T_SHOW, 400, 1600
    T 10, A_MEET, T_GREET
    T 2, A_MEET, T_GO, M_MEET, F05, 6|100<<16, 200
    T 3, A_MEET, T_GIFT, 100, 100
    T 3, A_MEET, T_CHECK, FI_MEET, M_MEET
    G 3, A_MEET, K_SWAP, 1, 0, M_INTER, 1
    G 5, A_MEET, K_FULL, N_FULL
    T 99, A_MEET, T_CLOCK
    T 2, A_REST, T_GO, M_HOME, F05, 1|150<<16, 1200
    T 3, A_REST, T_CHECK, FI_HOME, M_HOME
    T 3, A_REST, T_SLEEP, 60, 60
    G 5, A_REST, K_REST, N_REST, M_HOME
    G 5, A_REST, K_MINIMAL, N_MINIMAL
    T 99, A_REST, T_CLOCK
    G 2, A_IDLE, K_IDLE, N_IDLE
    T 3, A_IDLE, T_GIFT, 100, 100
    T 3, A_IDLE, T_GREET
    T 3, A_IDLE, T_SHOW, 400, 1600
    G 3, A_IDLE, K_SWAP, 1, 0, M_INTER, 1
    G 3, A_IDLE, K_LOVE, 1, 0, M_BREED, 1
    G 5, A_IDLE, K_FULL, N_FULL
    T 99, A_IDLE, T_CLOCK
    T 0, A_PANIC, T_CALM
    T 1, A_PANIC, T_FLEE, M_HOSTILE
    T 1, A_PANIC, T_FLEE, M_HURTBY
    T 3, A_PANIC, T_STROLL, F075, 2, 2
    G 5, A_PANIC, K_MINIMAL, N_MINIMAL
    T 0, A_PRERAID, T_RING
    G 0, A_PRERAID, K_ALARM, N_ALARM, 0, 0, 0, T_TRIG
    G 5, A_PRERAID, K_MINIMAL, N_MINIMAL
    T 99, A_PRERAID, T_PEACE
    G 0, A_RAID, K_PARTY, N_PARTY, 0, 0, 0, T_PARTY
    T 0, A_RAID, T_CHEER, 600, 600
    T 2, A_RAID, T_HIDE, 24, F07, 1, 1
    G 5, A_RAID, K_MINIMAL, N_MINIMAL
    T 99, A_RAID, T_PEACE
    T 0, A_HIDE, T_HIDDEN
    T 1, A_HIDE, T_HIDE, 32, F0625, 2
    G 5, A_HIDE, K_MINIMAL, N_MINIMAL
.endm
.section __DATA,__vbt
PACKAGES P_BABY, 0
.set N_BABY, ntops
PACKAGES P_ADULT, 1, K_WORK
.set N_ADULT, ntops
PACKAGES P_FARMER, 2, K_FARM
.set N_FARMER, ntops
.section __DATA,__const
.p2align 3
Lkinds: .quad P_BABY
        .long N_BABY, 0
        .quad P_ADULT
        .long N_ADULT, 0
        .quad P_FARMER
        .long N_FARMER, 0
; block -> job
.macro JOB name, job
    .section __TEXT,__cstring,cstring_literals
Lj\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lj\@, \job
.endm
Ljobs:
    JOB blast_furnace, 1
    JOB smoker, 2
    JOB cartography_table, 3
    JOB brewing_stand, 4
    JOB composter, 5
    JOB barrel, 6
    JOB fletching_table, 7
    JOB cauldron, 8
    JOB water_cauldron, 8
    JOB lava_cauldron, 8
    JOB powder_snow_cauldron, 8
    JOB lectern, 9
    JOB stonecutter, 10
    JOB loom, 12
    JOB smithing_table, 13
    JOB grindstone, 14
    JOB bell, POI_MEET
    .quad 0
.macro IDN fn, name
    .section __TEXT,__cstring,cstring_literals
Ln\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad \fn, Ln\@
.endm
Lids:                               ; I_*
    IDN _ent_find, villager
    IDN _ent_find, cat
    IDN _ent_find, iron_golem
    IDN _blk_find, farmland
    IDN _snd_find, block.wooden_door.open
    IDN _snd_find, block.wooden_door.close
    IDN _snd_find, entity.villager.trade
    .quad 0
.macro FEAR name, far
    .section __TEXT,__cstring,cstring_literals
Lf\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Lf\@, \far
.endm
Lfears:                             ; VillagerHostilesSensor, distances in blocks
    FEAR drowned, 8
    FEAR evoker, 12
    FEAR frostbite, 8
    FEAR husk, 8
    FEAR illusioner, 12
    FEAR pillager, 15
    FEAR ravager, 12
    FEAR vex, 8
    FEAR vindicator, 10
    FEAR zoglin, 10
    FEAR zombie, 8
    FEAR zombie_villager, 8
    .quad 0
.text

; ends(x0 cstr, x1 cstr) -> w0 1: the first ends with the second
ends:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    bl _strlen
    add x19, x19, x0
    str x0, [sp, #-16]!
    mov x0, x20
    bl _strlen
    ldr x9, [sp], #16
    cmp x9, x0
    mov w9, #0
    b.lo 1f
    sub x0, x19, x0
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w9, eq
1:  mov w0, w9
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _vbr_init(): tables from the pack, by name, once. vb_ready becomes 1, or -1 without a pack. alive.s calls it at the
; start, after its own hook for changed blocks: a golem asks for villages before any villager has thought
FN _vbr_init
    ADR x9, vb_ready
    ldr w9, [x9]
    cbz w9, init
    ret
init:
    ENTER 16
    ADR x19, vb_ids
    ADR x20, Lids
1:  ldp x9, x0, [x20], #16
    cbz x9, 2f
    blr x9
    str w0, [x19], #4
    b 1b
2:  ADR x19, vb_scare
    ADR x20, Lfears
3:  ldp x0, x21, [x20], #16
    cbz x0, 4f
    bl _ent_find
    tbnz w0, #31, 3b
    mul w9, w21, w21
    scvtf s0, w9
    str w0, [x19], #4
    str s0, [x19], #4
    b 3b
4:  mov w9, #-1
    str w9, [x19]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ADR x9, vb_et
    str x0, [x9]
    cbz x0, 90f
    ; what each state is
    ADR x9, _st_count
    ldr w0, [x9]
    ADR x9, vb_ncls
    str w0, [x9]
    cbz w0, 90f
    bl _rt_alloc
    ADR x9, vb_cls
    str x0, [x9]
    mov x28, x0
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    cbz x0, 90f
    mov x25, x0
    ldr x26, [sp]
    add x26, x26, x25
    mov w0, #0
    CSTR x1, "minecraft:mob_interactable_doors"
    bl _tag_find
    mov w27, w0
    mov w24, #0                     ; block id
5:  cmp x25, x26
    b.hs 20f
    ldr w0, [x25, #BK_NAME]
    bl _pack_str
    mov x19, x0
    ldp w20, w21, [x25, #BK_FIRST]
    ADR x22, Ljobs
6:  ldp x1, x23, [x22], #16
    cbz x1, 8f
    mov x0, x19
    bl _strcmp
    cbnz w0, 6b
7:  cbz w21, 19f                    ; every state of it
    strb w23, [x28, w20, uxtw]
    add w20, w20, #1
    sub w21, w21, #1
    b 7b
8:  mov x0, x19
    CSTR x1, "_bed"
    bl ends
    cbz w0, 12f
    mov x0, x19
    CSTR x1, "minecraft:straw_bed"
    bl _strcmp
    cmp w0, #0
    cset w22, ne                    ; a home
9:  cbz w21, 19f
    mov w23, #CL_BED
    cbz w22, 10f
    mov w0, w20
    CSTR x1, "part"
    CSTR x2, "head"
    bl is_prop
    cbz w0, 10f
    orr w23, w23, #POI_HOME
10: mov w0, w20
    CSTR x1, "occupied"
    CSTR x2, "true"
    bl is_prop
    cbz w0, 11f
    orr w23, w23, #CL_OPEN
11: strb w23, [x28, w20, uxtw]
    add w20, w20, #1
    sub w21, w21, #1
    b 9b
12: mov x0, x19
    CSTR x1, "_door"
    bl ends
    cbz w0, 19f
    mov w0, w27
    mov w1, w24
    bl _tag_has
    cbz w0, 19f
13: cbz w21, 19f
    mov w23, #CL_DOOR
    mov w0, w20
    CSTR x1, "open"
    CSTR x2, "true"
    bl is_prop
    cbz w0, 14f
    orr w23, w23, #CL_OPEN
14: strb w23, [x28, w20, uxtw]
    add w20, w20, #1
    sub w21, w21, #1
    b 13b
19: add x25, x25, #BK_SIZE
    add w24, w24, #1
    b 5b
20: ; the behaviours of each kind: their records, and their order by priority and activity
    mov w19, #0
21: mov w0, w19
    bl kd
    mov x25, x0
    ADR x9, Lkinds
    add x9, x9, x19, lsl #4
    ldr x20, [x9]
    ldr w21, [x9, #8]
    str x20, [x25, #KD_BASE]
    str w21, [x25, #KD_N]
    mov w22, #0
    mov w23, w21                    ; the next free BH
    add x26, x25, #KD_ORDER
22: str w22, [x20, #DF_IDX]
    str w23, [x20, #DF_KID0]
    ldr w9, [x20, #DF_NK]
    add w23, w23, w9
    ldp w10, w11, [x20, #DF_PRIO]
    add w10, w11, w10, lsl #8
    ldr x13, [x25, #KD_BASE]
    mov w12, w22
23: cbz w12, 24f
    sub w14, w12, #1
    ldrb w15, [x26, w14, uxtw]
    add x16, x13, x15, lsl #6
    ldp w16, w17, [x16, #DF_PRIO]
    add w16, w17, w16, lsl #8
    cmp w16, w10
    b.le 24f
    strb w15, [x26, w12, uxtw]
    mov w12, w14
    b 23b
24: strb w22, [x26, w12, uxtw]
    add x20, x20, #DF_SIZE
    add w22, w22, #1
    cmp w22, w21
    b.ne 22b
    str w23, [x25, #KD_TOTAL]
    add w19, w19, #1
    cmp w19, #3
    b.ne 21b
    ; how a sleeper is drawn: entmodel.s
    ADR x9, _vbr_asleep
    GOT x10, _em_villager_fn
    str x9, [x10]
    ; what golems ask: passive.s
    GOT x10, _passive_village_fn
    ADR x9, golem_away
    ADR x11, golem_back
    stp x9, x11, [x10]
    ADR x9, golem_round
    ADR x11, golem_foe
    stp x9, x11, [x10, #16]
    ; hear of changed blocks
    ADR x9, _lvl_hooks+72
    ldr x10, [x9]
    ADR x11, vb_changed
    cmp x10, x11
    b.eq 25f
    str x11, [x9]
    ADR x9, vb_oldhook
    str x10, [x9]
25: mov w9, #1
    b 99f
90: mov w9, #-1
99: ADR x10, vb_ready
    str w9, [x10]
    LEAVE
; is_prop(w0 state, x1 name, x2 value) -> w0 1
is_prop:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    bl _st_get_str
    cbz x0, 1f
    ldr x1, [sp, #16]
    bl _strcmp
    cmp w0, #0
    cset w0, eq
1:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- saving
.section __DATA,__const
.p2align 3
.macro SAVED name, kind             ; slot order. kind 0 place, 1 byte, 2 long
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Ls\@, \kind
.endm
Lsaved:
    SAVED home, 0
    SAVED job_site, 0
    SAVED meeting_point, 0
    SAVED potential_job_site, 0
    SAVED golem_detected_recently, 1
    SAVED last_slept, 2
    SAVED last_woken, 2
.set NSAVED, 7
.text
; _vbr_nbt_write(EN*, NW*): Brain into the open compound
FN _vbr_nbt_write
    ENTER
    mov x19, x0
    mov x21, x1
    bl _vbr_asleep
    cbz w0, 10f
    ldr x9, [x19, #P_TD]
    ldr x9, [x9, #TD_BR]
    mov x0, x21
    CSTR x1, "sleeping_pos"
    add x2, x9, #BR_PILLOW
    mov w3, #3
    bl _nbtw_ints
10:
    mov x0, x21
    CSTR x1, "Brain"
    bl _nbtw_begin
    mov x0, x21
    CSTR x1, "memories"
    bl _nbtw_begin
    ldr x9, [x19, #P_TD]
    cbz x9, 9f
    ldr x20, [x9, #TD_BR]
    cbz x20, 9f
    add x22, x20, #BR_M
    ADR x23, Lsaved
    mov w25, #NSAVED
1:  ldr w9, [x22, #M_ON]
    cbz w9, 6f
    ldp x1, x26, [x23]
    mov x0, x21
    bl _nbtw_begin
    cbz w26, 2f
    mov x0, x21
    CSTR x1, "value"
    ldr x2, [x22, #M_V]
    cmp w26, #1
    b.ne 11f
    mov w2, #1
    bl _nbtw_byte
    b 5f
11: bl _nbtw_long
    b 5f
2:  mov x0, x21
    CSTR x1, "value"
    bl _nbtw_begin
    add x2, x22, #M_DIM
    ldrb w9, [x2]
    cbnz w9, 4f
    ldr x9, [x19, #EN_LEVEL]
    mov w10, #0
    cbz x9, 3f
    ldr w10, [x9, #LVL_DIM]
3:  CSTR x2, "minecraft:overworld"
    CSTR x3, "minecraft:the_nether"
    CSTR x4, "minecraft:the_end"
    cmp w10, #1
    csel x2, x3, x2, eq
    cmp w10, #2
    csel x2, x4, x2, eq
4:  mov x0, x21
    CSTR x1, "dimension"
    bl _nbtw_string
    mov x0, x21
    CSTR x1, "pos"
    add x2, x22, #M_V
    mov w3, #3
    bl _nbtw_ints
    mov x0, x21
    bl _nbtw_end
5:  ldr x2, [x22, #M_TTL]
    mov x9, #NEVER
    cmp x2, x9
    b.eq 51f
    mov x0, x21
    CSTR x1, "ttl"
    bl _nbtw_long
51: mov x0, x21
    bl _nbtw_end
6:  add x22, x22, #M_SIZE
    add x23, x23, #16
    subs w25, w25, #1
    b.ne 1b
9:  mov x0, x21
    bl _nbtw_end
    mov x0, x21
    bl _nbtw_end
    LEAVE

; _vbr_nbt_read(EN*, const NV *compound)
FN _vbr_nbt_read
    ENTER 4*NV_SIZE
    mov x19, x0
    mov x21, x1
    bl brain
    ; what it was thinking is over
    ldr x26, [x20, #BR_BH]
    cbz x26, 1f
    ldr w0, [x20, #BR_KIND]
    bl kd
    mov x25, x0
    bl drop
    str xzr, [x20, #BR_BH]
1:  str wzr, [x20, #BR_LIVE]
    str wzr, [x20, #BR_NREL]
    add x0, x20, #BR_M
    mov x1, #slot_n*M_SIZE
    bl _bzero
    str wzr, [x20, #BR_ASLEEP]
    str wzr, [x20, #BR_DIMS+4]
    mov x0, sp
    mov x1, x21
    CSTR x2, "sleeping_pos"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 11f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #3
    b.ne 11f
    ldr x9, [sp, #NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [x20, #BR_PILLOW]
    str w12, [x20, #BR_PILLOW+8]
    mov w9, #5
    str w9, [x20, #BR_ASLEEP]
11: mov x0, sp
    mov x1, x21
    CSTR x2, "Brain"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "memories"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 9f
    add x22, x20, #BR_M
    ADR x23, Lsaved
    mov w25, #NSAVED
2:  ldp x2, x26, [x23], #16
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    mov x0, sp
    add x1, sp, #2*NV_SIZE
    CSTR x2, "value"
    bl _nbtr_get
    cbz w26, 4f
    sub w9, w0, #TAG_BYTE
    cmp w9, #TAG_LONG-TAG_BYTE
    b.hi 8f
    mov x0, sp
    bl _nbtr_int
    str x0, [x22, #M_V]
    b 6f
4:  cmp w0, #TAG_COMPOUND
    b.ne 8f
    add x0, sp, #3*NV_SIZE
    mov x1, sp
    CSTR x2, "pos"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 8f
    ldr w9, [sp, #3*NV_SIZE+NV_COUNT]
    cmp w9, #3
    b.ne 8f
    ldr x9, [sp, #3*NV_SIZE+NV_PTR]
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [x22, #M_V]
    str w12, [x22, #M_V+8]
    add x0, sp, #3*NV_SIZE
    mov x1, sp
    CSTR x2, "dimension"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 6f
    add x0, sp, #3*NV_SIZE
    add x1, x22, #M_DIM
    mov x2, #M_SIZE-M_DIM
    bl _nbtr_str
    tbz w0, #31, 6f
    strb wzr, [x22, #M_DIM]
6:  mov w9, #1
    str w9, [x22, #M_ON]
    mov x9, #NEVER
    str x9, [x22, #M_TTL]
    mov x0, sp
    add x1, sp, #2*NV_SIZE
    CSTR x2, "ttl"
    bl _nbtr_get
    sub w9, w0, #TAG_BYTE
    cmp w9, #TAG_LONG-TAG_BYTE
    b.hi 8f
    mov x0, sp
    bl _nbtr_int
    str x0, [x22, #M_TTL]
8:  add x22, x22, #M_SIZE
    subs w25, w25, #1
    b.ne 2b
9:  LEAVE

.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the linker takes the first label of a section as a strong one
.globl _raid_status
.weak_definition _raid_status
_raid_status:                       ; raid.s: (LVL*, w1 x, w2 y, w3 z) -> as raid_now
    mov w0, #0
    ret
.globl _ai_rand_land_by
.weak_definition _ai_rand_land_by
_ai_rand_land_by:                   ; aicore.s: as _ai_rand_land, and x4 says how good a block is
    b _ai_rand_land
.globl _bg_getup
.weak_definition _bg_getup
_bg_getup:                          ; blkgame.s: (LVL*, w1 x, w2 y, w3 z, w4 facing, s0 yaw) -> w0 1, d0-d2 beside the bed
    mov w0, #0
    ret
.section __DATA,__fallbackd
.p2align 3
    .quad 0
.globl _iu_cure_fn
.weak_definition _iu_cure_fn
_iu_cure_fn: .quad 0, 0             ; itemuse.s: a zombie villager is cured
.globl _passive_village_fn
.weak_definition _passive_village_fn
_passive_village_fn: .quad 0, 0, 0, 0   ; passive.s: what golems ask
.text
