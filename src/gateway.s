; End gateways: who goes into one, where it leads, and the exit it finds or builds the first time (TheEndGatewayBlockEntity).
; Main thread. portal.s has the player's part of a tick, portalent.s that of everybody else. docs/PARITY-dimension.md has the rest.
;   _gw_state() -> w0 the state of end_gateway
;   _gw_touch(PL*, i32 out[3]) -> w0 1: his box went through a gateway in this tick, and that takes somebody in now. It cools down for
;       40 ticks then, whoever it was
;   _gw_start(PL*, const i32 gate[3], w2 1: his ender pearl went into one without an exit, not he) -> w0 1 he is there or on the way, 0 it
;       leads nowhere. Such a pearl takes him along, because the search moves his place; it falls from the exit then
;   _gw_ready(LVL*, const i32 gate[3], w2 1 for the player's pearl) -> w0 1: a thing may go in, and the gateway has taken it in
;   _gw_exit(LVL*, const i32 gate[3], i32 out[3]) -> w0 1 it has an exit, w1 its ExactTeleport
;   _gw_land(const i32 exit[3], w1 exact, f64 out[3]) -> w0 1: the place where one stands there, 0: its chunks are not there
;   _gw_thing(EN*, const f64 at[3]): it is there, with who rides it. portalent.s waits for the chunks before
;   _gw_dest(f64 out[3]): in the level that begins, before _stream_init: around which place it is loaded first
;   _gw_arrive(PL*) -> w0 1 he stands at the exit; 0 other chunks are needed first, and he waits in the middle of them
;   _gw_be_save(BE*): before a gateway is written: its age, which beams.s counts
; The way to an exit that is not loaded is a _dim_go into the same dimension: everything is saved, and the loader has one centre, which
; follows the search. A thing goes only through a gateway that has an exit: it does not search or build.
; Rules, below reference/horizon/crates/horizon-client/src: end_gateway.rs, game/world/end.rs (gateway_job, resolve_gateway,
; place_end_island, place_gateway, tallest_block_in), game/world/server_travel.rs, game/blocks/block_entity_anims.rs (gateway_enter).
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "portal.inc"

.set NV_PTR, 0                  ; nbt.s
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEY, 32
.set NV_SIZE, 48
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NI_SIZE, 32
.set TAG_INT, 3
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set GW_AGE, BE_DATA            ; beams.s: i64
.set GW_KNOWN, BE_DATA+12       ; u32 1 once the age has been read
.set SETALL, 3                  ; Level.setBlock's usual flags
.set FIND_REACH, 5              ; findExitPosition
.set TALL_REACH, 16             ; findOrCreateValidTeleportPos
.set RIDERS, 16
.set TOOFAR, 64                 ; blocks: not a move but a teleport

; the way of the player
.set GS_SRC, 0                  ; i32[3] the gateway he went into
.set GS_EXACT, 12               ; u32 its ExactTeleport
.set GS_EXIT, 16                ; i32[3]
.set GS_KNOWN, 28               ; u32 it has an exit
.set GS_PEARL, 32               ; u32
.set GS_STAGE, 36               ; u32 0 back to an empty chunk, 1 on to one with ground, 2 build, 3 tell the gateway
.set GS_LEFT, 40                ; i32 steps
.set GS_VEL, 48                 ; f64[3] his motion, which he keeps
.set GS_DIR, 72                 ; f64[2] x, z
.set GS_POS, 88                 ; f64[2] x, z
.set GS_SIZE, 112
.zerofill __DATA,__bss,gs,GS_SIZE,3
.zerofill __DATA,__bss,ids,16,2                 ; u32 states + 1: end_gateway, bedrock, end_stone, and the entity type ender_pearl

.section __TEXT,__literal8,8byte_literals
.p2align 3
Lmargin: .quad 0x3ee4f8b580000000       ; 1.0e-5 as a float
Lwide: .quad 0x3fe3333340000000         ; 0.6f
.text
.macro LDC r, s
    adrp x16, \s@PAGE
    ldr \r, [x16, \s@PAGEOFF]
.endm

; ids() -> x0 ids, filled
Lids:
    ADR x0, ids
    ldr w9, [x0]
    cbz w9, 1f
    ret
1:  ENTER
    mov x19, x0
    CSTR x0, "minecraft:bedrock"
    bl _st_find
    add w9, w0, #1
    str w9, [x19, #4]
    CSTR x0, "minecraft:end_stone"
    bl _st_find
    add w9, w0, #1
    str w9, [x19, #8]
    CSTR x0, "minecraft:ender_pearl"
    bl _ent_find
    str w0, [x19, #12]
    CSTR x0, "minecraft:end_gateway"
    bl _st_find
    add w9, w0, #1
    str w9, [x19]
    mov x0, x19
    LEAVE

FN _gw_state
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lids
    ldr w0, [x0]
    sub w0, w0, #1
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the gateway's block entity

; read(LVL*, const i32 pos[3], i32 out[3] its exit) -> w0 1 it has one, w1 its ExactTeleport, x2 BE* or 0
FN _gw_exit
Lread:
    ENTER NV_SIZE
    mov x21, x2
    ldp w9, w2, [x1]
    ldr w3, [x1, #8]
    mov w1, w9
    bl _lvl_be
    mov x19, x0
    mov w20, #0
    mov w22, #0
    cbz x0, 9f
    mov x0, sp
    mov x1, x19
    CSTR x2, "ExactTeleport"
    bl _bg_rawget
    cbz w0, 1f
    mov x0, sp
    bl _nbtr_int
    cmp x0, #0
    cset w22, ne
1:  mov x0, sp
    mov x1, x19
    CSTR x2, "exit_portal"
    bl _bg_rawget
    ldr w9, [sp, #NV_COUNT]
    cmp w0, #TAG_INTS
    ccmp w9, #3, #0, eq
    b.ne 9f
    ldr x9, [sp, #NV_PTR]               ; big-endian
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    stp w10, w11, [x21]
    str w12, [x21, #8]
    mov w20, #1
9:  mov w0, w20
    mov w1, w22
    mov x2, x19
    LEAVE

; wexit(NW*, x1 const i32 {exit[3], exact}): setExitPosition's entries
Lwexit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x2, x1
    CSTR x1, "exit_portal"
    mov w3, #3
    bl _nbtw_ints
    ldp x0, x1, [sp, #16]
    ldr w2, [x1, #12]
    cbz w2, 1f                          ; written only when it is so
    CSTR x1, "ExactTeleport"
    bl _nbtw_byte
1:  ldp x29, x30, [sp], #32
    ret
.section __TEXT,__const
Lkeys: .asciz "exit_portal"
    .asciz "ExactTeleport"
    .byte 0
Lagekey: .asciz "Age"
    .byte 0
.text
.p2align 2

; wage(NW*, const BE*)
Lwage:
    ldr x2, [x1, #GW_AGE]
    CSTR x1, "Age"
    b _nbtw_long

FN _gw_be_save
    ENTER NV_SIZE
    mov x19, x0
    bl Lids
    ldr w9, [x0]
    ldr w10, [x19, #BE_STATE]
    add w10, w10, #1
    cmp w9, w10
    b.ne 9f
    ldr w9, [x19, #GW_KNOWN]
    cbnz w9, 1f
    mov x0, sp                          ; it has not had a tick yet: what it came with, or 0
    mov x1, x19
    CSTR x2, "Age"
    bl _bg_rawget
    cbnz w0, 9f
1:  mov x0, x19
    adrp x1, Lagekey@PAGE
    add x1, x1, Lagekey@PAGEOFF
    ADR x2, Lwage
    mov x3, x19
    bl _bg_rawput
9:  LEAVE

; tell(LVL*, const i32 pos[3], x2 const i32 {exit[3], exact}) -> w0 1 done, 0 no such block entity: the chunk of pos is loaded
Ltell:
    ENTER
    mov x20, x2
    ldp w9, w2, [x1]
    ldr w3, [x1, #8]
    mov w1, w9
    bl _lvl_be
    mov x19, x0
    cbz x0, 9f
    adrp x1, Lkeys@PAGE
    add x1, x1, Lkeys@PAGEOFF
    ADR x2, Lwexit
    mov x3, x20
    bl _bg_rawput
    mov x0, x19
    bl _lvl_be_changed
    mov x0, #1
9:  LEAVE

; telldisk(const i32 pos[3], x1 const i32 {exit[3], exact}): the same in the record of a chunk that is not loaded
.set T_NW, 0
.set T_ROOT, NW_SIZE
.set T_LIST, T_ROOT+NV_SIZE
.set T_E, T_LIST+NV_SIZE
.set T_F, T_E+NV_SIZE
.set T_NI, T_F+NV_SIZE
.set T_NI2, T_NI+NI_SIZE
.set T_LEN, T_NI2+NI_SIZE
.set T_SIZE, T_LEN+16
Ltelldisk:
    ENTER T_SIZE
    mov x19, x0
    mov x20, x1
    ldr w0, [x19]
    ldr w1, [x19, #8]
    asr w0, w0, #4
    asr w1, w1, #4
    CSTR x2, "block_entities"
    bl _save_entry_get
    mov x21, x0                         ; type, name and payload, or nothing
    mov x22, x1
    mov w23, #0                         ; how many there are
    mov x24, #0
    cbz x21, 1f
    add x0, x22, #4                     ; as the only entry of a compound
    bl _rt_alloc
    mov x24, x0
    mov w9, #TAG_COMPOUND
    strb w9, [x24]
    sturh wzr, [x24, #1]
    add x0, x24, #3
    mov x1, x21
    mov x2, x22
    bl _memcpy
    add x9, x24, x22
    strb wzr, [x9, #3]
    add x0, sp, #T_ROOT
    mov x1, x24
    add x2, x22, #4
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #T_LIST
    add x1, sp, #T_ROOT
    CSTR x2, "block_entities"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 8f
    ldr w23, [sp, #T_LIST+NV_COUNT]
1:  mov w25, #0                         ; which one is ours, + 1
    mov w26, #0
    cbz w23, 4f
    add x0, sp, #T_NI
    add x1, sp, #T_LIST
    bl _nbtr_iter
2:  add x0, sp, #T_NI
    add x1, sp, #T_E
    bl _nbtr_next
    cbz w0, 4f
    add w26, w26, #1
    mov w27, #0
.irp k, x, y, z
    add x0, sp, #T_F
    add x1, sp, #T_E
    CSTR x2, "\k"
    bl _nbtr_get
    cbz w0, 2b
    add x0, sp, #T_F
    bl _nbtr_int
    ldr w9, [x19, w27, uxtw #2]
    cmp w0, w9
    b.ne 2b
    add w27, w27, #1
.endr
    mov w25, w26
4:  mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    cmp w25, #0
    cinc w3, w23, eq
    mov x0, sp
    CSTR x1, "block_entities"
    mov w2, #TAG_COMPOUND
    bl _nbtw_list
    mov w26, #0
    cbz w23, 7f
    add x0, sp, #T_NI
    add x1, sp, #T_LIST
    bl _nbtr_iter
5:  add x0, sp, #T_NI
    add x1, sp, #T_E
    bl _nbtr_next
    cbz w0, 7f
    add w26, w26, #1
    cmp w26, w25
    b.eq 51f
    ldp x1, x9, [sp, #T_E+NV_PTR]
    sub x2, x9, x1
    mov x0, sp
    bl _nbtw_raw
    b 5b
51: mov x0, sp                          ; everything of it but the two
    mov x1, #0
    bl _nbtw_begin
    add x0, sp, #T_NI2
    add x1, sp, #T_E
    bl _nbtr_iter
6:  add x0, sp, #T_NI2
    add x1, sp, #T_F
    bl _nbtr_next
    cbz w0, 61f
    ldr x9, [sp, #T_F+NV_KEY]
    ldr w10, [sp, #T_F+NV_KEY-4]        ; NV_KEYLEN
    adrp x11, Lkeys@PAGE
    add x11, x11, Lkeys@PAGEOFF
    cmp w10, #11
    b.eq 62f
    add x11, x11, #12
    cmp w10, #13
    b.ne 63f
62: mov x0, x9
    mov x1, x11
    mov w2, w10
    bl _memcmp
    cbz w0, 6b
63: mov x0, sp
    add x1, sp, #T_F
    bl _save_entry
    b 6b
61: mov x0, sp
    mov x1, x20
    bl Lwexit
    mov x0, sp
    bl _nbtw_end
    b 5b
7:  cbnz w25, 71f                       ; it had none yet
    mov x0, sp
    mov x1, #0
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "id"
    CSTR x2, "minecraft:end_gateway"
    bl _nbtw_string
    mov x0, sp
    CSTR x1, "x"
    ldrsw x2, [x19]
    bl _nbtw_int
    mov x0, sp
    CSTR x1, "y"
    ldrsw x2, [x19, #4]
    bl _nbtw_int
    mov x0, sp
    CSTR x1, "z"
    ldrsw x2, [x19, #8]
    bl _nbtw_int
    mov x0, sp
    mov x1, x20
    bl Lwexit
    mov x0, sp
    bl _nbtw_end
71: mov x0, sp
    bl _nbtw_end
    ldr w0, [x19]
    ldr w1, [x19, #8]
    asr w0, w0, #4
    asr w1, w1, #4
    CSTR x2, "block_entities"
    ldp x3, x4, [sp, #NW_BUF]
    add x3, x3, #3                      ; without the root around it
    sub x4, x4, #4
    mov w5, #0
    bl _save_entry_set
    mov x0, sp
    bl _nbtw_free
8:  mov x0, x24
    bl _free
    mov x0, x21
    bl _free
    LEAVE

; ---------------------------------------------------------------- blocks

; column(w0 x, w1 z) -> x0 u16* the block at MIN_Y there, 512 bytes from one to the next above it; 0 its chunk is not there
Lcolumn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    and w9, w0, #15
    bfi w9, w1, #4, #4
    str w9, [sp, #16]
    asr w0, w0, #4
    asr w1, w1, #4
    bl _world_get_chunk
    cbz x0, 9f
    ldr w9, [sp, #16]
    add x0, x0, #CH_BLOCKS
    add x0, x0, w9, uxtw #1
9:  ldp x29, x30, [sp], #32
    ret

; tallest(x0 const i32 around[3], w1 reach, w2 1 bedrock counts, x3 i32 out[3]) -> w0 1, 0 not all of its chunks are there:
; findTallestBlock: the first of the highest full blocks, x before z; around itself without any
Ltallest:
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    bl Lids
    ldr w28, [x0, #4]
    sub w28, w28, #1
    ADR x9, _lvl_main
    ldp w23, w24, [x9, #LVL_DMINY]
    add w24, w24, w23
    sub w24, w24, #1                    ; top
    ldr x9, [x19]
    ldr w10, [x19, #8]
    str x9, [x22]
    str w10, [x22, #8]
    neg w25, w20
1:  neg w26, w20
2:  orr w9, w25, w26
    orr w9, w9, w21
    cbz w9, 6f                          ; not the middle one, when bedrock does not count
    ldr w0, [x19]
    ldr w1, [x19, #8]
    add w0, w0, w25
    add w1, w1, w26
    bl Lcolumn
    cbz x0, 9f
    mov w27, w24
    sub w9, w24, #MIN_Y
    add x0, x0, x9, lsl #9
3:  cmp w27, w23
    b.le 6f
    ldrh w9, [x0]
    sub x0, x0, #512
    cbz w9, 5f
    STATEREC 10, 9, 11
    ldr w10, [x10, #ST_FLAGS]
    tst w10, #SF_FULLCOLL
    b.eq 5f
    cbnz w21, 4f
    cmp w9, w28
    b.eq 5f
4:  ldr w9, [x19]
    ldr w10, [x19, #8]
    add w9, w9, w25
    add w10, w10, w26
    stp w9, w27, [x22]
    str w10, [x22, #8]
    mov w23, w27                        ; only a higher one from here on
    b 6f
5:  sub w27, w27, #1
    b 3b
6:  add w26, w26, #1
    cmp w26, w20
    b.le 2b
    add w25, w25, #1
    cmp w25, w20
    b.le 1b
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; land(x0 const i32 exit[3], w1 exact, x2 f64 out[3]) -> w0 1, 0 its chunks are not there: exit_target and bottom_center
FN _gw_land
Lland:
    ENTER 32
    mov x19, x2
    ldp w20, w21, [x0]
    ldr w22, [x0, #8]
    cbnz w1, 1f
    add w9, w21, #2
    stp w20, w9, [sp]
    str w22, [sp, #8]
    mov x0, sp
    mov w1, #FIND_REACH
    mov w2, #0
    add x3, sp, #16
    bl Ltallest
    cbz w0, 9f
    ldp w20, w21, [sp, #16]
    ldr w22, [sp, #24]
    add w21, w21, #1
1:  fmov d3, #0.5
    scvtf d0, w20
    scvtf d1, w21
    scvtf d2, w22
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x19]
    str d2, [x19, #16]
    mov w0, #1
9:  LEAVE

; ---------------------------------------------------------------- who goes in

; the part of the way, 0 to 1, in which the moving box is over the cell on one axis: narrows d22, d23
.macro SLAB c, lo, hi, w, miss
    scvtf d5, \c
    fmov d7, #1.0
    fadd d6, d5, d7                     ; cell from d5 to d6
    fcmp \w, #0.0
    b.ne 97f
    fcmp \lo, d6
    b.ge \miss
    fcmp \hi, d5
    b.le \miss
    b 98f
97: fsub d7, d5, \hi
    fdiv d7, d7, \w
    fsub d6, d6, \lo
    fdiv d6, d6, \w
    fminnm d5, d6, d7
    fmaxnm d6, d6, d7
    fmaxnm d22, d22, d5
    fminnm d23, d23, d6
98:
.endm

; _gw_touch: swept_gateway of his box, then gateway_enter
FN _gw_touch
    ENTER 16
    mov x19, x0
    mov x20, x1
    bl Lids
    ldr w28, [x0]
    sub w28, w28, #1
    PLHEIGHT s4, x19
    fcvt d4, s4
    LDC d3, Lwide
    fmov d5, #0.5
    fmul d3, d3, d5
    LDC d7, Lmargin
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fsub d16, d0, d3
    fadd d16, d16, d7
    fadd d17, d1, d7
    fsub d18, d2, d3
    fadd d18, d18, d7
    fadd d19, d0, d3
    fsub d19, d19, d7
    fadd d20, d1, d4
    fsub d20, d20, d7
    fadd d21, d2, d3
    fsub d21, d21, d7
    ldp d8, d9, [x19, #PL_PREV]
    ldr d10, [x19, #PL_PREV+16]
    fsub d8, d0, d8
    fsub d9, d1, d9
    fsub d10, d2, d10
    fabs d5, d8
    fabs d6, d9
    fmaxnm d5, d5, d6
    fabs d6, d10
    fmaxnm d5, d5, d6
    mov w9, #TOOFAR
    scvtf d6, w9
    fcmp d5, d6
    b.ls 1f
    movi d8, #0
    movi d9, #0
    movi d10, #0
1:  fsub d11, d16, d8                   ; the box where it began: d11-d13, d14, d15, d24
    fsub d12, d17, d9
    fsub d13, d18, d10
    fsub d14, d19, d8
    fsub d15, d20, d9
    fsub d24, d21, d10
    fminnm d0, d16, d11
    fminnm d1, d17, d12
    fminnm d2, d18, d13
    fmaxnm d3, d19, d14
    fmaxnm d4, d20, d15
    fmaxnm d5, d21, d24
    fcvtms w22, d0
    fcvtms w23, d1
    fcvtms w24, d2
    fcvtms w25, d3
    fcvtms w26, d4
    fcvtms w27, d5
    mov w9, #MIN_Y
    cmp w23, w9
    csel w23, w23, w9, gt
    mov w9, #(MIN_Y+WORLD_H-1)
    cmp w26, w9
    csel w26, w26, w9, lt
    str w24, [sp]
5:  ldr w24, [sp]
6:  ADR x0, _lvl_main
    asr w1, w22, #4
    asr w2, w24, #4
    bl _lvl_chunk                       ; leaves the d registers alone, see portalent.s
    cbz x0, 8f
    add x0, x0, #CH_BLOCKS
    and w9, w22, #15
    bfi w9, w24, #4, #4
    add x0, x0, x9, lsl #1
    mov w13, w23
7:  cmp w13, w26
    b.gt 8f
    sub w9, w13, #MIN_Y
    lsl w9, w9, #9
    ldrh w9, [x0, x9]
    cmp w9, w28
    b.ne 71f
    movi d22, #0
    fmov d23, #1.0
    SLAB w13, d12, d15, d9, 71f
    SLAB w22, d11, d14, d8, 71f
    SLAB w24, d13, d24, d10, 71f
    fcmp d22, d23
    b.ls 10f
71: add w13, w13, #1
    b 7b
8:  add w24, w24, #1
    cmp w24, w27
    b.le 6b
    add w22, w22, #1
    cmp w22, w25
    b.le 5b
    mov w0, #0
    LEAVE
10: stp w22, w13, [x20]
    str w24, [x20, #8]
    ADR x0, _lvl_main
    mov w1, w22
    mov w2, w13
    mov w3, w24
    bl _lvl_be
    cbz x0, 11f
    GOT x16, _beam_gate_used
    blr x16
    LEAVE
11: mov w0, #1
    LEAVE

FN _gw_ready
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x2, sp
    bl Lread
    mov x22, x2
    orr w0, w0, w21                     ; the player's goes where he goes
    cbz w0, 9f
    mov w0, #1
    cbz x22, 9f
    mov x0, x22
    GOT x16, _beam_gate_used
    blr x16
9:  LEAVE

; Entity.teleport of who stays in the level: he keeps his motion
FN _gw_thing
    ENTER RIDERS*8+32
    mov x19, x0
    ldr q0, [x1]
    ldr d1, [x1, #16]
    str q0, [sp, #RIDERS*8]
    str d1, [sp, #RIDERS*8+16]
    mov x1, sp
    mov w2, #RIDERS
    bl _veh_riders
    mov w21, w0
    mov x22, sp
    mov x0, x19
1:  ldr q0, [sp, #RIDERS*8]
    ldr d1, [sp, #RIDERS*8+16]
    add x9, x0, #EN_POS
    str q0, [x9]
    str d1, [x9, #16]
    add x9, x0, #EN_PREV
    str q0, [x9]
    str d1, [x9, #16]
    str xzr, [x0, #EN_FALL]
    bl _ent_moved
    cbz w21, 2f
    sub w21, w21, #1
    ldr x0, [x22], #8
    b 1b
2:  LEAVE

; ---------------------------------------------------------------- the player's way

; put(PL*, const f64 at[3]): he, or his pearl, is at the exit
Lput:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x21, gs
    ldr w9, [x21, #GS_PEARL]
    cbz w9, 1f
    str wzr, [x21, #GS_PEARL]
    bl Lids
    ldr w1, [x0, #12]
    ADR x0, _lvl_main
    ldp d0, d1, [x20]
    ldr d2, [x20, #16]
    bl _ent_spawn
    cbz x0, 1f                          ; no room for it: he goes himself
    ADR x9, _xpl_player_id
    ldr w9, [x9]
    str w9, [x0, #EN_OWNER]
    mov w9, #2                          ; Projectile.getDimensionChangingDelay
    str w9, [x0, #E_PCOOL]
    b 9f
1:  ldp x9, x10, [x20]
    ldr x11, [x20, #16]
    stp x9, x10, [x19, #PL_POS]
    str x11, [x19, #PL_POS+16]
    stp x9, x10, [x19, #PL_PREV]
    str x11, [x19, #PL_PREV+16]
    ldp x9, x10, [x21, #GS_VEL]
    ldr x11, [x21, #GS_VEL+16]
    stp x9, x10, [x19, #PL_VEL]
    str x11, [x19, #PL_VEL+16]
    str wzr, [x19, #PL_FALL]
9:  LEAVE

; lit(x0 const i32 at[3], w1 chunks around it) -> w0 1
Llit:
    mov w3, w1
    neg w2, w1
    ldr w9, [x0]
    ldr w10, [x0, #8]
    asr w0, w9, #4
    asr w1, w10, #4
    b _port_around

FN _gw_start
    ENTER 48
    mov x19, x0
    mov x20, x1
    ADR x21, gs
    ldr x9, [x20]
    ldr w10, [x20, #8]
    str x9, [x21, #GS_SRC]
    str w10, [x21, #GS_SRC+8]
    stp w2, wzr, [x21, #GS_PEARL]       ; and GS_STAGE
    mov w9, #16
    str w9, [x21, #GS_LEFT]
    ldp x9, x10, [x19, #PL_VEL]
    ldr x11, [x19, #PL_VEL+16]
    stp x9, x10, [x21, #GS_VEL]
    str x11, [x21, #GS_VEL+16]
    ADR x0, _lvl_main
    mov x1, x20
    add x2, x21, #GS_EXIT
    bl Lread
    str w0, [x21, #GS_KNOWN]
    str w1, [x21, #GS_EXACT]
    cbz w0, 2f
    add x0, x21, #GS_EXIT               ; near enough to be loaded already
    mov w1, #1
    bl Llit
    cbz w0, 3f
    add x0, x21, #GS_EXIT
    ldr w1, [x21, #GS_EXACT]
    mov x2, sp
    bl Lland
    cbz w0, 3f
    mov x0, x19
    mov x1, sp
    bl Lput
    mov w0, #1
    LEAVE
2:  ADR x9, _lvl_main
    ldr w9, [x9, #LVL_DIM]
    cmp w9, #2
    mov w0, #0
    b.ne 9f                             ; elsewhere it has to be told
    ldr w9, [x20]                       ; normalize_or_zero, then 1024 blocks that way
    ldr w10, [x20, #8]
    scvtf d0, w9
    scvtf d1, w10
    fmul d2, d0, d0
    fmul d3, d1, d1
    fadd d2, d2, d3
    fsqrt d2, d2
    fmov d3, #1.0
    fdiv d3, d3, d2
    fmul d0, d0, d3
    fmul d1, d1, d3
    orr w9, w9, w10
    cbnz w9, 1f
    movi d0, #0
    movi d1, #0
1:  stp d0, d1, [x21, #GS_DIR]
    mov w9, #1024
    scvtf d2, w9
    fmul d0, d0, d2
    fmul d1, d1, d2
    stp d0, d1, [x21, #GS_POS]
3:  mov w0, #DTK_PORTAL                 ; asked now and not only when the trip begins: his pearl would be gone
    GOT x16, _srv_dim
    blr x16
    cbz w0, 9f
    ADR x9, _lvl_main
    ldr w0, [x9, #LVL_DIM]
    mov x1, x19
    bl _port_gatetrip
    cmp w0, #0
    cset w0, eq
9:  LEAVE

FN _gw_dest
    ADR x9, gs
    ldr w10, [x9, #GS_KNOWN]
    cbz w10, 1f
    ldp w10, w11, [x9, #GS_EXIT]
    ldr w12, [x9, #GS_EXIT+8]
    fmov d3, #0.5
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    fadd d0, d0, d3
    fadd d2, d2, d3
    b 2f
1:  ldp d0, d2, [x9, #GS_POS]
    mov w10, #75
    scvtf d1, w10
2:  stp d0, d1, [x0]
    str d2, [x0, #16]
    ret

; hold(x19 PL*, d0 x, d1 z): he waits there, and the loader's centre is with him
Lhold:
    mov w9, #75
    scvtf d2, w9
    stp d0, d2, [x19, #PL_POS]
    str d1, [x19, #PL_POS+16]
    stp d0, d2, [x19, #PL_PREV]
    str d1, [x19, #PL_PREV+16]
    stp xzr, xzr, [x19, #PL_VEL]
    str xzr, [x19, #PL_VEL+16]
    ret

; empty(d0 x, d1 z) -> w0 1 only air in its chunk, 0 not, -1 it is not there
Lempty:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    fcvtms w0, d0
    fcvtms w1, d1
    asr w0, w0, #4
    asr w1, w1, #4
    bl _world_get_chunk
    cbz x0, 8f
    add x0, x0, #CH_BLOCKS
    MOV32 w9, WORLD_H*512/64
1:  ldp q0, q1, [x0], #32
    ldp q2, q3, [x0], #32
    orr v0.16b, v0.16b, v1.16b
    orr v2.16b, v2.16b, v3.16b
    orr v0.16b, v0.16b, v2.16b
    umaxv b0, v0.16b
    fmov w10, s0
    cbnz w10, 7f
    subs w9, w9, #1
    b.ne 1b
    mov w0, #1
    b 9f
7:  mov w0, #0
    b 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #16
    ret

; spot(w0 cx, w1 cz, x2 i32 out[3]) -> w0 1: findValidSpawnInChunk: end stone with two blocks above it that are not full, nearest to
; 0, 0, 0; of two the first, x before y before z. Its chunk is there
Lspot:
    ENTER
    mov x19, x2
    lsl w20, w0, #4
    lsl w21, w1, #4
    bl _world_get_chunk
    add x22, x0, #CH_BLOCKS
    bl Lids
    ldr w23, [x0, #8]
    sub w23, w23, #1
    mov x24, #-1                        ; the best, (2x+1)^2 + (2y+1)^2 + (2z+1)^2
    mov w25, #0                         ; z
1:  mov w26, #30                        ; y
2:  mov w27, #0                         ; x
3:  sub w9, w26, #MIN_Y
    lsl w9, w9, #8
    orr w9, w9, w25, lsl #4
    orr w9, w9, w27
    add x9, x22, w9, uxtw #1
    ldrh w10, [x9]
    cmp w10, w23
    b.ne 5f
.irp up, 512, 1024
    ldrh w10, [x9, #\up]
    STATEREC 11, 10, 12
    ldr w11, [x11, #ST_FLAGS]
    tst w11, #SF_FULLCOLL
    b.ne 5f
.endr
    add w10, w20, w27
    add w11, w21, w25
    sbfiz x12, x10, #1, #32
    sbfiz x13, x26, #1, #32
    sbfiz x14, x11, #1, #32
    add x12, x12, #1
    add x13, x13, #1
    add x14, x14, #1
    mul x12, x12, x12
    madd x12, x13, x13, x12
    madd x12, x14, x14, x12
    cmp x12, x24
    b.hs 5f
    mov x24, x12
    stp w10, w26, [x19]
    str w11, [x19, #8]
5:  add w27, w27, #1
    cmp w27, #16
    b.lo 3b
    add w26, w26, #1
    cmp w26, #256
    b.lo 2b
    add w25, w25, #1
    cmp w25, #16
    b.lo 1b
    cmn x24, #1
    cset w0, ne
    LEAVE

; island(x0 const i32 at[3]): place_end_island, with a random of its place
Lisland:
    ENTER 32
    ldp w20, w21, [x0]
    ldr w22, [x0, #8]
    bl Lids
    ldr w23, [x0, #8]
    sub w23, w23, #1
    and x1, x21, #0xfff
    bfi x1, x22, #12, #26
    bfi x1, x20, #38, #26
    mov x0, sp
    bl _lr_seed
    mov x0, sp
    mov w1, #3
    bl _lr_bound
    add w0, w0, #4
    scvtf s8, w0
1:  fneg s0, s8
    fcvtms w24, s0
    fcvtps w25, s8
    fmov s0, #1.0
    fadd s0, s8, s0
    fmul s9, s0, s0
    mov w26, w24                        ; x
2:  mov w27, w24                        ; z
3:  mul w9, w26, w26
    madd w9, w27, w27, w9
    scvtf s0, w9
    fcmp s0, s9
    b.hi 4f
    ADR x0, _lvl_main
    add w1, w20, w26
    mov w2, w21
    add w3, w22, w27
    mov w4, w23
    mov w5, #SETALL
    bl _blk_set
4:  add w27, w27, #1
    cmp w27, w25
    b.le 3b
    add w26, w26, #1
    cmp w26, w25
    b.le 2b
    mov x0, sp
    mov w1, #2
    bl _lr_bound
    scvtf s0, w0
    fmov s1, #0.5
    fadd s0, s0, s1
    fsub s8, s8, s0
    sub w21, w21, #1
    fcmp s8, s1
    b.gt 1b
    LEAVE

; gate(x0 const i32 at[3]): place_gateway
Lgate:
    ENTER
    ldp w20, w21, [x0]
    ldr w22, [x0, #8]
    bl Lids
    mov x19, x0
    mov w23, #-2                        ; y
1:  mov w24, #-1                        ; z
2:  mov w25, #-1                        ; x
3:  orr w9, w24, w25                    ; 0 in the middle
    mov w4, #0
    cbnz w23, 4f
    cbnz w9, 6f
    ldr w4, [x19]
    b 5f
4:  cmp w23, #0
    cneg w10, w23, lt
    cmp w10, #2
    b.ne 41f
    cbnz w9, 6f
    b 42f
41: tst w24, w25                        ; next to it a cross
    b.ne 6f
42: ldr w4, [x19, #4]
5:  sub w4, w4, #1
6:  ADR x0, _lvl_main
    add w1, w20, w25
    add w2, w21, w23
    add w3, w22, w24
    mov w5, #SETALL
    bl _blk_set
    add w25, w25, #1
    cmp w25, #1
    b.le 3b
    add w24, w24, #1
    cmp w24, #1
    b.le 2b
    add w23, w23, #1
    cmp w23, #2
    b.le 1b
    LEAVE

.set V_SPOT, 0                  ; i32[3]
.set V_TALL, 16                 ; i32[3]
.set V_AT, 32                   ; f64[3]
.set V_EXIT, 64                 ; i32[3], u32 exact
FN _gw_arrive
    ENTER 80
    mov x19, x0
    ADR x20, gs
    ldr w9, [x20, #GS_STAGE]
    cmp w9, #3
    b.eq 7f
    ldr w9, [x20, #GS_KNOWN]
    cbnz w9, 8f
    ; findExitPortalXZPosTentative
    ldp d8, d9, [x20, #GS_POS]
    ldp d10, d11, [x20, #GS_DIR]
    fmov d0, #16.0
    fmul d10, d10, d0
    fmul d11, d11, d0
1:  ldr w9, [x20, #GS_STAGE]
    fmov d0, d8
    fmov d1, d9
    cmp w9, #2
    b.eq 4f
    bl Lempty
    tbnz w0, #31, 3f
    ldp w9, w10, [x20, #GS_STAGE]       ; and GS_LEFT
    cmp w0, w9                          ; back as long as there is something, then on as long as there is nothing
    b.ne 2f
    cbnz w9, 11f
    fsub d8, d8, d10
    fsub d9, d9, d11
    b 12f
11: fadd d8, d8, d10
    fadd d9, d9, d11
12: stp d8, d9, [x20, #GS_POS]
    sub w10, w10, #1
    str w10, [x20, #GS_LEFT]
    cbnz w10, 1b
2:  add w9, w9, #1
    mov w10, #16
    stp w9, w10, [x20, #GS_STAGE]
    b 1b
3:  fmov d0, d8
    fmov d1, d9
    bl Lhold
    mov w0, #0
    LEAVE
4:  bl Lempty                           ; only whether it is there
    tbnz w0, #31, 3b
    fcvtms w0, d8
    fcvtms w1, d9
    asr w0, w0, #4
    asr w1, w1, #4
    mov x2, sp
    bl Lspot
    mov w21, w0
    cbnz w0, 5f
    fmov d2, #0.5
    fadd d0, d8, d2
    fadd d1, d9, d2
    fcvtms w9, d0
    fcvtms w10, d1
    mov w11, #75
    stp w9, w11, [sp, #V_SPOT]
    str w10, [sp, #V_SPOT+8]
5:  mov x0, sp                          ; 16 + 5 blocks around it. Nothing is changed before all of that is there
    mov w1, #2
    bl Llit
    cbnz w0, 6f
    ldr w9, [sp, #V_SPOT]
    ldr w10, [sp, #V_SPOT+8]
    fmov d2, #0.5
    scvtf d0, w9
    scvtf d1, w10
    fadd d0, d0, d2
    fadd d1, d1, d2
    bl Lhold
    mov w0, #0
    LEAVE
6:  cbnz w21, 61f
    mov x0, sp
    bl Lisland
61: mov x0, sp
    mov w1, #TALL_REACH
    mov w2, #1
    add x3, sp, #V_TALL
    bl Ltallest
    ldp w9, w10, [sp, #V_TALL]
    ldr w11, [sp, #V_TALL+8]
    add w10, w10, #10
    stp w9, w10, [x20, #GS_EXIT]
    str w11, [x20, #GS_EXIT+8]
    add x0, x20, #GS_EXIT
    bl Lgate
    ldr x9, [x20, #GS_SRC]              ; it leads back, to the ground around the other one
    ldr w10, [x20, #GS_SRC+8]
    str x9, [sp, #V_EXIT]
    stp w10, wzr, [sp, #V_EXIT+8]
    ADR x0, _lvl_main
    add x1, x20, #GS_EXIT
    add x2, sp, #V_EXIT
    bl Ltell
    mov w9, #1
    str w9, [x20, #GS_KNOWN]
    str wzr, [x20, #GS_STAGE]
    bl _stream_flush                    ; first this side, so that no gateway leads to where nothing is
    cbnz w0, 8f                         ; the disk refuses: the next one searches again
    mov w9, #3
    str w9, [x20, #GS_STAGE]
    ; the gateway he came from: in its chunk, or in its record
7:  ldr w0, [x20, #GS_SRC]
    ldr w1, [x20, #GS_SRC+8]
    asr w0, w0, #4
    asr w1, w1, #4
    bl _stream_where
    mov w21, w0
    mov w0, #0
    cmp w21, #1
    b.eq 9f                             ; it is just being read
    ldr x9, [x20, #GS_EXIT]
    ldr w10, [x20, #GS_EXIT+8]
    ldr w11, [x20, #GS_EXACT]
    str x9, [sp, #V_EXIT]
    stp w10, w11, [sp, #V_EXIT+8]
    add x2, sp, #V_EXIT
    cbz w21, 71f
    ADR x0, _lvl_main
    add x1, x20, #GS_SRC
    bl Ltell
    b 72f
71: add x0, x20, #GS_SRC
    mov x1, x2
    bl Ltelldisk
72: str wzr, [x20, #GS_STAGE]
8:  add x0, x20, #GS_EXIT
    mov w1, #1
    bl Llit
    cbz w0, 81f
    add x0, x20, #GS_EXIT
    ldr w1, [x20, #GS_EXACT]
    add x2, sp, #V_AT
    bl Lland
    cbz w0, 81f
    mov x0, x19                         ; he waited there, and goes on from there when his pearl lands
    mov x1, sp
    add x1, x1, #V_AT
    ldr w21, [x20, #GS_PEARL]
    str wzr, [x20, #GS_PEARL]
    bl Lput
    cbz w21, 82f
    str w21, [x20, #GS_PEARL]
    mov x0, x19
    add x1, sp, #V_AT
    bl Lput
82: mov w0, #1
    LEAVE
81: ldr w9, [x20, #GS_EXIT]             ; the place he waits at may be another one after a search
    ldr w10, [x20, #GS_EXIT+8]
    fmov d2, #0.5
    scvtf d0, w9
    scvtf d1, w10
    fadd d0, d0, d2
    fadd d1, d1, d2
    bl Lhold
    mov w0, #0
9:  LEAVE

; Without beams.s a gateway is always ready. At the end of the file: a weak function that begins the section cannot be replaced (ld says
; duplicate symbol), and what follows one may be moved with it
.globl _beam_gate_used
.weak_definition _beam_gate_used
.p2align 2
_beam_gate_used:
    mov w0, #1
    ret
; serve.s: 0 while others play in his world, whose chunks would go
.globl _srv_dim
.weak_definition _srv_dim
_srv_dim:
    mov w0, #1
    ret
