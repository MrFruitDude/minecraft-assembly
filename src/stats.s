; The player's statistics (ServerStatsCounter): blocks mined, items crafted, used, broken, picked up and dropped, mobs killed and
; killed by, and the custom counters. Kept in players/stats/<uuid>.json of the world, as vanilla keeps them.
; Follows crates/horizon-gameplay/src/stats.rs and horizon-client/src/game/interface/stats.rs.
; Every change goes on to _sb_stat, and nothing else calls that: one award counts once on the scoreboard.
; Main thread only. Nothing counts on a server: it keeps the statistics there. Numbers: SBT_* in score.inc, STC_* in stats.inc.
; Not here: files of older versions are not upgraded (play_one_minute of 1.16 stays under its old name).
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "score.inc"
.include "stats.inc"

.set DATA_VERSION, 5141         ; crates/horizon-core/src/version.rs
.set NTYPES, SBT_CUSTOM+1

; UK: an entry of the file, for one nobody here knows and for sorting. The texts are as between the quotes in the file
.set UK_TYPE, 0
.set UK_TLEN, 8
.set UK_KEY, 16
.set UK_KLEN, 24
.set UK_VALUE, 32               ; i32
.set UK_SIZE, 40

.zerofill __DATA,__common,_stat_ride_fn,8,3       ; fn(w0 cm) -> w0 1 when the player rides something, which has counted it (vehicle.s)
.globl _stat_ride_fn
.zerofill __DATA,__bss,st_on,4,2                ; 1 = a world of our own is open
.zerofill __DATA,__bss,st_nosave,4,2            ; its file could not be read or set aside: it stays as it is
.zerofill __DATA,__bss,st_base,4*(NTYPES+1),3   ; first value of each type, then their number
.zerofill __DATA,__bss,st_names,8*NTYPES,3      ; cstr[] of each type, with "minecraft:"
.zerofill __DATA,__bss,st_val,8,3               ; i32[]
.zerofill __DATA,__bss,st_has,8,3               ; u8[]: it is in the file, be it 0
.zerofill __DATA,__bss,st_text,8,3              ; the file: UKs point into it
.zerofill __DATA,__bss,st_unk,8,3               ; UK[]
.zerofill __DATA,__bss,st_open,8,3              ; u8 by block: STC_* + 1 of what opening it counts
.zerofill __DATA,__bss,st_nunk,4,2
.zerofill __DATA,__bss,st_capunk,4,2
; what a server's numbers mean: u8 SBT_* + 1 by stat_type, u8 STC_* + 1 by custom_stat, u8 1 = filled in
.set WR_NTYPE, 32
.set WR_NCUSTOM, 200
.set WR_CUSTOM, WR_NTYPE
.set WR_KNOWN, WR_CUSTOM + WR_NCUSTOM
.zerofill __DATA,__bss,st_wire,WR_KNOWN+8,3

.section __TEXT,__cstring,cstring_literals
Lt0: .asciz "minecraft:mined"
Lt1: .asciz "minecraft:crafted"
Lt2: .asciz "minecraft:used"
Lt3: .asciz "minecraft:broken"
Lt4: .asciz "minecraft:picked_up"
Lt5: .asciz "minecraft:dropped"
Lt6: .asciz "minecraft:killed"
Lt7: .asciz "minecraft:killed_by"
Lt8: .asciz "minecraft:custom"
Lrblock: .asciz "minecraft:block"
Lritem: .asciz "minecraft:item"
Lrent: .asciz "minecraft:entity_type"
.section __DATA,__const
.p2align 3
Ltypes: .quad Lt0, Lt1, Lt2, Lt3, Lt4, Lt5, Lt6, Lt7, Lt8          ; by SBT_*
Lregs:  .quad Lrblock, Lritem, Lritem, Lritem, Lritem, Lritem, Lrent, Lrent, 0

.text
.p2align 2

; x\r = the value of the variable \v (w for LDW)
.macro LDX r, v
    adrp x\r, \v@PAGE
    ldr x\r, [x\r, \v@PAGEOFF]
.endm
.macro LDW r, v
    adrp x\r, \v@PAGE
    ldr w\r, [x\r, \v@PAGEOFF]
.endm

; ---------------------------------------------------------------- start

; _stat_init(): once, after _pack_open and _sb_init
FN _stat_init
    ENTER
    ADR x19, st_base
    ADR x20, st_names
    ADR x21, Lregs
    mov w22, #0                         ; type
    mov w23, #0                         ; values so far
1:  str w23, [x19, w22, uxtw #2]
    ldr x0, [x21, w22, uxtw #3]
    cbz w22, 2f
    sub w9, w22, #1
    ldr x10, [x21, w9, uxtw #3]
    cmp x0, x10                         ; the types of items share their names
    b.ne 2f
    ldr x0, [x20, w9, uxtw #3]
    str x0, [x20, w22, uxtw #3]
    ldr w10, [x19, w9, uxtw #2]
    sub w10, w23, w10
    add w23, w23, w10
    b 3f
2:  bl Lnames
    str x0, [x20, w22, uxtw #3]
    add w23, w23, w1
3:  add w22, w22, #1
    cmp w22, #NTYPES
    b.lo 1b
    str w23, [x19, w22, uxtw #2]
    ubfiz x0, x23, #2, #32
    bl _rt_alloc
    ADR x9, st_val
    str x0, [x9]
    mov w0, w23
    bl _rt_alloc
    ADR x9, st_has
    str x0, [x9]
    bl Lopens
    LEAVE

; Lopens(): what opening a block counts
.section __TEXT,__const                 ; not among the strings: the linker takes those apart at every NUL
Lopen_names: .ascii "crafting_table\0furnace\0blast_furnace\0smoker\0brewing_stand\0beacon\0grindstone\0smithing_table\0stonecutter\0loom\0"
    .ascii "cartography_table\0anvil\0chipped_anvil\0damaged_anvil\0ender_chest\0trapped_chest\0barrel\0hopper\0dropper\0dispenser\0lectern\0"
    .asciz ""
Lopen_stats: .byte STC_INTERACT_WITH_CRAFTING_TABLE, STC_INTERACT_WITH_FURNACE, STC_INTERACT_WITH_BLAST_FURNACE, STC_INTERACT_WITH_SMOKER
    .byte STC_INTERACT_WITH_BREWINGSTAND, STC_INTERACT_WITH_BEACON, STC_INTERACT_WITH_GRINDSTONE, STC_INTERACT_WITH_SMITHING_TABLE
    .byte STC_INTERACT_WITH_STONECUTTER, STC_INTERACT_WITH_LOOM, STC_INTERACT_WITH_CARTOGRAPHY_TABLE
    .byte STC_INTERACT_WITH_ANVIL, STC_INTERACT_WITH_ANVIL, STC_INTERACT_WITH_ANVIL
    .byte STC_OPEN_ENDERCHEST, STC_TRIGGER_TRAPPED_CHEST, STC_OPEN_BARREL, STC_INSPECT_HOPPER, STC_INSPECT_DROPPER, STC_INSPECT_DISPENSER, STC_INTERACT_WITH_LECTERN
.text
.p2align 2
Lopens:
    ENTER
    LDW 20, st_base+4
    mov w0, w20
    bl _rt_alloc
    mov x19, x0
    ADR x9, st_open
    str x0, [x9]
    LDX 21, st_names
    mov w22, #0
1:  cmp w22, w20
    b.hs 9f
    ldr x23, [x21, w22, uxtw #3]
    add x23, x23, #10                   ; without minecraft:
    ADR x24, Lopen_names
    ADR x25, Lopen_stats
2:  mov x0, x24
    mov x1, x23
    bl _strcmp
    cbz w0, 6f
    mov x0, x24
    bl _strlen
    add x24, x24, x0
    add x24, x24, #1
    add x25, x25, #1
    ldrb w9, [x24]
    cbnz w9, 2b
    ; every other chest, and the shulker boxes, by the end of the name
    mov x0, x23
    CSTR x1, "chest"
    bl Lends
    mov w26, #STC_OPEN_CHEST
    cbnz w0, 7f
    mov x0, x23
    CSTR x1, "shulker_box"
    bl Lends
    mov w26, #STC_OPEN_SHULKER_BOX
    cbnz w0, 7f
    b 8f
6:  ldrb w26, [x25]
7:  add w26, w26, #1
    strb w26, [x19, w22, uxtw]
8:  add w22, w22, #1
    b 1b
9:  LEAVE
; Lends(cstr, cstr end) -> w0 1 when it ends so
Lends:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    subs x9, x21, x0
    b.lo 1f
    add x0, x19, x9
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
1:  mov w0, #0
    LEAVE

; Lnames(cstr registry, or 0 for the custom statistics) -> x0 cstr[], w1 how many
Lnames:
    ENTER 16
    mov x19, x0
    mov w20, #0
    ADR x22, _sb_custom_names
1:  bl 8f                               ; how many
    cbz x0, 2f
    add w20, w20, #1
    b 1b
2:  mov w21, w20
    ubfiz x0, x21, #3, #32
    add x0, x0, #8
    bl _rt_alloc
    mov x23, x0
    mov w20, #0
3:  cmp w20, w21
    b.hs 5f
    bl 8f
    cbnz x19, 4f
    mov x24, x0
    bl _strlen
    add x25, x0, #11                    ; "minecraft:" and the 0
    mov x0, x25
    bl _rt_alloc
    str x24, [sp]
    mov x24, x0
    mov x1, x25
    CSTR x2, "minecraft:%s"
    bl _snprintf
    mov x0, x24
4:  str x0, [x23, w20, uxtw #3]
    add w20, w20, #1
    b 3b
5:  mov x0, x23
    mov w1, w21
    LEAVE
8:  ; name number w20
    cbnz x19, 9f
    ldr x0, [x22, w20, uxtw #3]
    ret
9:  mov x0, x19
    mov w1, w20
    b _reg_name

; ---------------------------------------------------------------- counting

; SLOT: w0 SBT_*, w1 id -> w9 its place, x10 st_val, x11 st_has. A pair that does not exist goes to 99f
.macro SLOT
    cmp w0, #NTYPES
    b.hs 99f
    ADR x11, st_base
    add x11, x11, w0, uxtw #2
    ldp w9, w10, [x11]
    sub w10, w10, w9
    cmp w1, w10
    b.hs 99f
    add w9, w9, w1
    LDX 10, st_val
    LDX 11, st_has
.endm

; _stat_add(w0 SBT_*, w1 id, w2 n): ServerPlayer.awardStat: n more, up to 2^31-1
FN _stat_add
    LDW 9, st_on
    cbz w9, 99f
    SLOT
    ldr w12, [x10, w9, uxtw #2]
    adds w12, w12, w2
    b.vc 1f
    mov w12, #0x7fffffff                ; saturating_add
    cmp w2, #0
    cinv w12, w12, lt
1:  str w12, [x10, w9, uxtw #2]
    mov w12, #1
    strb w12, [x11, w9, uxtw]
    b _sb_stat
99: ret

; _stat_hold(w0 1 = nothing counts, 0 = again): around the turn of somebody else in this world (serve.s): what they do is not
; this player's. In pairs, never one within another. Changes x9 to x11 only
.zerofill __DATA,__bss,st_held,4,2
FN _stat_hold
    ADR x9, st_on
    ADR x10, st_held
    cbz w0, 1f
    ldr w11, [x9]
    str w11, [x10]
    str wzr, [x9]
    ret
1:  ldr w11, [x10]
    str w11, [x9]
    str wzr, [x10]
    ret

; _stat_reset(w0 SBT_*, w1 id): ServerPlayer.resetStat. A type nothing was ever counted in gets no entry
FN _stat_reset
    LDW 9, st_on
    cbz w9, 99f
    SLOT
    ADR x12, st_base
    add x12, x12, w0, uxtw #2
    ldp w13, w14, [x12]
1:  ldrb w15, [x11, w13, uxtw]
    cbnz w15, 2f
    add w13, w13, #1
    cmp w13, w14
    b.lo 1b
    b _sb_unstat
2:  str wzr, [x10, w9, uxtw #2]
    mov w12, #1
    strb w12, [x11, w9, uxtw]
    b _sb_unstat
99: ret

; _stat_get(w0 SBT_*, w1 id) -> w0 value, w1 1 = it was counted or read. Leaf
FN _stat_get
    SLOT
    ldr w0, [x10, w9, uxtw #2]
    ldrb w1, [x11, w9, uxtw]
    ret
99: mov w0, #0
    mov w1, #0
    ret

; _stat_received(w0 number in minecraft:stat_type, w1 id, w2 count): a server says how often (StatsCounter.setValue).
; w0 -1: a new player, nothing is known. apply_packet.rs AwardStats. Its numbers are looked up by name at the first one
FN _stat_received
    tbnz w0, #31, _stat_close
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    ADR x22, st_wire
    ldrb w9, [x22, #WR_KNOWN]
    cbnz w9, 5f
    mov w23, #0
1:  CSTR x0, "minecraft:stat_type"
    mov w1, w23
    ADR x24, Ltypes
    mov w25, #NTYPES
    bl 7f
    strb w0, [x22, w23, uxtw]           ; SBT_* + 1, or 0
    add w23, w23, #1
    cmp w23, #WR_NTYPE
    b.lo 1b
    mov w23, #0
    ADR x26, st_names
    ldr x26, [x26, #8*SBT_CUSTOM]
2:  CSTR x0, "minecraft:custom_stat"
    mov w1, w23
    mov x24, x26
    mov w25, #STC_N
    bl 7f
    add x9, x22, #WR_CUSTOM
    strb w0, [x9, w23, uxtw]
    add w23, w23, #1
    cmp w23, #WR_NCUSTOM
    b.lo 2b
    mov w9, #1
    strb w9, [x22, #WR_KNOWN]
5:  cmp w19, #WR_NTYPE
    b.hs 6f
    ldrb w0, [x22, w19, uxtw]
    subs w0, w0, #1
    b.lo 6f
    mov w1, w20
    cmp w0, #SBT_CUSTOM
    b.ne 3f
    cmp w20, #WR_NCUSTOM
    b.hs 6f
    add x9, x22, #WR_CUSTOM
    ldrb w1, [x9, w20, uxtw]
    subs w1, w1, #1
    b.lo 6f
3:  SLOT
    str w21, [x10, w9, uxtw #2]
    mov w12, #1
    strb w12, [x11, w9, uxtw]
99:
6:  LEAVE
; x0 registry, w1 number, x24 cstr[w25] -> w0 its place among them + 1, or 0
7:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _reg_name
    str x0, [sp, #16]
    cbz x0, 9f
    mov w27, #0
8:  ldr x0, [sp, #16]
    ldr x1, [x24, w27, uxtw #3]
    bl _strcmp
    add w27, w27, #1
    cbz w0, 10f
    cmp w27, w25
    b.lo 8b
9:  mov w27, #0
10: mov w0, w27
    ldp x29, x30, [sp], #32
    ret

; _stat_custom(w0 STC_*, w1 n): awardStat of a custom statistic
FN _stat_custom
    mov w2, w1
    mov w1, w0
    mov w0, #SBT_CUSTOM
    b _stat_add

; _stat_used(w0 item), _stat_broke(w0 item): ItemStack's awardStat of ITEM_USED and ITEM_BROKEN
FN _stat_used
    mov w1, w0
    mov w0, #SBT_USED
    mov w2, #1
    b _stat_add
FN _stat_broke
    mov w1, w0
    mov w0, #SBT_BROKEN
    mov w2, #1
    b _stat_add

; _stat_dropped(const SK*): ServerPlayer.drop of what was thrown by hand
FN _stat_dropped
    ldp w1, w2, [x0, #SK_ITEM]
    cmp w2, #0
    b.le 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #SBT_DROPPED
    bl _stat_add
    ldp x29, x30, [sp], #16
    mov w0, #STC_DROP
    mov w1, #1
    b _stat_custom
1:  ret

; _stat_taken(EN*, w1 item, w2 count): for _itement_taken: a whole stack was picked up. Item 0 is an orb
FN _stat_taken
    cbz w1, 1f
    mov w0, #SBT_PICKED_UP
    b _stat_add
1:  ret

; _stat_crafted(w0 item, w1 count): taken out of a crafting grid or a furnace
FN _stat_crafted
    cmp w1, #0
    b.le 1f
    mov w2, w1
    mov w1, w0
    mov w0, #SBT_CRAFTED
    b _stat_add
1:  ret

; _stat_tenths(w0 STC_*, s0 amount): a damage statistic: Math.round(amount * 10) for 0 < amount < 3.4028235e37. A very small one adds 0
FN _stat_tenths
    fcmp s0, #0.0
    b.le 1f
    MOV32 w9, 0x7dcccccc                ; 3.4028235e37f, server_player_damage.rs STAT_LIMIT
    fmov s1, w9
    fcmp s0, s1
    b.pl 1f
    fmov s1, #10.0
    fmul s0, s0, s1
    fcvtas w1, s0
    b _stat_custom
1:  ret

; _stat_fall(d0 blocks): Player.causeFallDamage: a fall of 2 blocks or more, in cm. landing.rs
FN _stat_fall
    fmov d1, #2.0
    fcmp d0, d1
    b.mi 1f
    mov w9, #100
    scvtf d1, w9
    fmul d0, d0, d1
    fcvtas x1, d0
    mov w0, #STC_FALL_ONE_CM
    b _stat_custom
1:  ret

; _stat_opened(w0 block): the menu of that block was opened: storage.rs open_stat, stations.rs station_open_stat
FN _stat_opened
    LDW 9, st_base+4                    ; how many blocks there are
    cmp w0, w9
    b.hs 1f
    LDX 9, st_open
    ldrb w9, [x9, w0, uxtw]
    cbz w9, 1f
    sub w0, w9, #1
    mov w1, #1
    b _stat_custom
1:  ret

; _stat_died(w0 entity type the death is credited to, or -1): ServerPlayer.die: deathCount, killed_by, deaths and the two timers
FN _stat_died
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    bl _sb_died
    ldr w1, [sp, #16]
    tbnz w1, #31, 1f
    mov w0, #SBT_KILLED_BY
    mov w2, #1
    bl _stat_add
1:  mov w0, #STC_DEATHS
    mov w1, #1
    bl _stat_custom
    mov w0, #SBT_CUSTOM
    mov w1, #STC_TIME_SINCE_DEATH
    bl _stat_reset
    mov w0, #SBT_CUSTOM
    mov w1, #STC_TIME_SINCE_REST
    bl _stat_reset
    ldp x29, x30, [sp], #32
    ret

; _stat_paused(): a tick in which the world stands still: IntegratedServer.tickPaused goes on with "Time with World Open"
FN _stat_paused
    mov w0, #STC_TOTAL_WORLD_TIME
    mov w1, #1
    b _stat_custom

; _stat_tick(PL*, w1 STT_*): once per tick, after _player_tick: count_tick_stats and movement_stats. How far the player came is
; PL_POS - PL_PREV
FN _stat_tick
    LDW 9, st_on
    cbz w9, 99f
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w0, #STC_PLAY_TIME
    mov w1, #1
    bl _stat_custom
    bl _stat_paused
    tbz w20, #0, 1f                     ; STT_ALIVE
    mov w0, #STC_TIME_SINCE_DEATH
    mov w1, #1
    bl _stat_custom
1:  tbz w20, #2, 2f                     ; STT_SNEAKKEY
    mov w0, #STC_SNEAK_TIME
    mov w1, #1
    bl _stat_custom
2:  tbnz w20, #1, 3f                    ; STT_ASLEEP
    mov w0, #STC_TIME_SINCE_REST
    mov w1, #1
    bl _stat_custom
3:  tbnz w20, #1, 90f                   ; nobody moves in bed, and PL_PREV is from the tick before
    ; Player.checkMovementStatistics, in cm
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldp d3, d4, [x19, #PL_PREV]
    ldr d5, [x19, #PL_PREV+16]
    fsub d0, d0, d3
    fsub d8, d1, d4                     ; up
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d3, d8, d8
    fmul d2, d2, d2
    fadd d4, d0, d2
    fadd d5, d0, d3
    fadd d5, d5, d2
    fsqrt d4, d4
    fsqrt d5, d5
    mov w9, #100
    scvtf d9, w9
    fmul d4, d4, d9
    fmul d5, d5, d9
    fcvtas w21, d4                      ; to the side
    fcvtas w22, d5                      ; in all
    cmp w22, #0
    b.le 90f
    cmp w22, #1000                      ; further is no travel but a teleport
    b.gt 90f
    LDX 9, _stat_ride_fn
    cbz x9, 31f
    mov w0, w22
    blr x9
    cbnz w0, 90f
31: ldr w9, [x19, #PL_FLAGS]            ; movement_statistics.rs: swimming comes first
    tst w9, #PF_SWIM
    b.eq 32f
    mov w0, #STC_SWIM_ONE_CM
    mov w1, w22
    b 8f
32: ; what is at the eyes
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldr s3, [x19, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    stp w0, w2, [sp]
    bl _world_get_block
    FLUIDOF 9, 0, 10
    cmp w9, #1
    b.ne 4f
    mov w0, #STC_WALK_UNDER_WATER_ONE_CM
    mov w1, w22
    b 8f
4:  ldr d1, [x19, #PL_POS+8]            ; and at the feet
    fcvtms w1, d1
    ldp w0, w2, [sp]
    bl _world_get_block
    FLUIDOF 9, 0, 10
    cmp w9, #1
    b.ne 5f
    mov w0, #STC_WALK_ON_WATER_ONE_CM
    mov w1, w21
    b 7f
5:  mov x0, x19
    bl _player_on_climbable
    cbz w0, 6f
    fcmp d8, #0.0
    b.le 90f
    fmul d8, d8, d9
    fcvtas w1, d8
    mov w0, #STC_CLIMB_ONE_CM
    b 8f                                ; a very small step adds 0
6:  ldr w9, [x19, #PL_FLAGS]
    mov w1, w21
    tst w9, #PF_GROUND
    b.eq 61f
    mov w0, #STC_WALK_ONE_CM
    mov w10, #STC_CROUCH_ONE_CM
    mov w11, #STC_SPRINT_ONE_CM
    tst w9, #PF_SNEAK
    csel w0, w0, w10, eq
    tst w9, #PF_SPRINT
    csel w0, w0, w11, eq
    b 7f
61: ldr w9, [x19, #PL_FLAGS]
    tst w9, #PF_GLIDE
    b.eq 62f
    mov w0, #STC_AVIATE_ONE_CM
    mov w1, w22
    b 8f
62: mov w0, #STC_FLY_ONE_CM             ; also a long jump
    cmp w21, #25
    b.le 90f
7:  cmp w1, #0
    b.le 90f
8:  bl _stat_custom
90: LEAVE
99: ret

; ---------------------------------------------------------------- the file

; Lpath(out[1024], w1 0 = the player's file, 1 = the folder) -> w0 length or -1
Lpath:
    ENTER 128
    mov x19, x0
    CSTR x3, "players/stats"
    cbnz w1, 3f
    bl _save_owner_ids
    mov x20, x0
    add x21, sp, #64
    CSTR x1, "players/stats/"
    mov x0, x21
    bl _strcpy
    add x9, x21, #14
    mov w10, #0
    CSTR x11, "0123456789abcdef"
1:  mov w12, #0x550                     ; a dash before bytes 4, 6, 8 and 10
    lsr w12, w12, w10
    tbz w12, #0, 2f
    mov w12, #'-'
    strb w12, [x9], #1
2:  ldrb w12, [x20, w10, uxtw]
    lsr w13, w12, #4
    and w12, w12, #15
    ldrb w13, [x11, w13, uxtw]
    ldrb w12, [x11, w12, uxtw]
    strb w13, [x9], #1
    strb w12, [x9], #1
    add w10, w10, #1
    cmp w10, #16
    b.lo 1b
    CSTR x1, ".json"
    mov x0, x9
    bl _strcpy
    mov x3, x21
3:  mov x0, x19
    mov w1, #1024
    mov w2, #SP_ROOT
    bl _save_path
    LEAVE

; Lkind(path, w1 1 = follow a link) -> w0 1 a file, 0 nothing there, -1 something else or an error. fs::symlink_metadata
Lkind:
    stp x29, x30, [sp, #-176]!
    mov x29, sp
    mov w9, w1
    add x1, sp, #16                     ; struct stat, 144 bytes
    cbnz w9, 1f
    bl _fs_lstat
    b 2f
1:  bl _fs_stat
2:  cbz w0, 3f
    bl ___error
    ldr w9, [x0]
    cmp w9, #2                          ; ENOENT
    csetm w0, ne
    b 4f
3:  ldrh w9, [sp, #16+4]                ; st_mode
    and w9, w9, #0xf000
    mov w10, #0x8000                    ; S_IFREG
    cmp w9, w10
    mov w0, #1
    csinv w0, w0, wzr, eq
4:  ldp x29, x30, [sp], #176
    ret

.set F_P, 16
.set F_Q, F_P+1024
.set F_TM, F_Q+1024             ; struct tm, 56 bytes
.set F_STAMP, F_TM+56           ; char[24]
.set F_T, F_STAMP+24            ; time_t; u64 size; JV
.set F_SIZE, F_T+16+JV_SIZE+8

; _stat_open(cstr the player's name) -> w0 1 when a file was read: the statistics of a world of our own, after _sb_open
FN _stat_open
    ENTER F_SIZE
    mov x26, x0
    bl _stat_close
    ADR x9, st_on
    mov w10, #1
    str w10, [x9]
    ADR x25, st_nosave
    str w10, [x25]                      ; until it is known that nothing gets lost
    add x0, sp, #F_P
    mov w1, #0
    bl Lpath
    tbnz w0, #31, 9f
    add x0, sp, #F_P
    mov w1, #0
    bl Lkind
    cbnz w0, 1f
    ; an older version named the file after the player: locate_player_json
    add x0, sp, #F_P
    add x1, sp, #F_Q
    mov x2, x26
    bl Lold
    tbnz w0, #31, 9f
    cbz w0, 8f
1:  tbnz w0, #31, 9f
    add x0, sp, #F_P
    add x1, sp, #F_T+8
    bl _rt_read_file
    cbz x0, 9f
    ADR x9, st_text
    str x0, [x9]
    mov x19, x0
    ldr x20, [sp, #F_T+8]
    mov x1, x20
    bl _json_valid
    cbz w0, 3f
    ADR x2, Lempty
    mov x0, x19
    mov x1, x20
    add x3, sp, #F_T+16
    bl _json_find
    ldr w9, [sp, #F_T+16+JV_TYPE]
    cmp w9, #'o'
    ccmp w0, #1, #0, eq
    b.ne 3f
    CSTR x2, "stats"
    mov x0, x19
    mov x1, x20
    add x3, sp, #F_T+16
    bl _json_find
    cmp w0, #1
    b.ne 2f
    ldr w9, [sp, #F_T+16+JV_TYPE]
    cmp w9, #'o'
    b.ne 2f
    ldr x0, [sp, #F_T+16+JV_PTR]
    bl Lread
2:  str wzr, [x25]
    mov w0, #1
    LEAVE
3:  ; damaged: under another name first, so that nothing is lost (set_aside_player_json)
    mov x0, #0
    bl _time
    str x0, [sp, #F_T]
    add x0, sp, #F_T
    add x1, sp, #F_TM
    bl _localtime_r
    add x0, sp, #F_STAMP
    mov x1, #24
    CSTR x2, "%Y-%m-%d_%H-%M-%S"
    add x3, sp, #F_TM
    bl _strftime
    add x0, sp, #F_P
    bl _strlen
    sub w9, w0, #5                      ; without .json
    add x10, sp, #F_P
    add x11, sp, #F_STAMP
    str x9, [sp, #-32]!
    stp x10, x11, [sp, #8]
    add x0, sp, #32+F_Q
    mov x1, #1024
    CSTR x2, "%.*s_corrupted_%s.json"
    bl _snprintf
    add sp, sp, #32
    cmp w0, #1024
    b.hs 9f
    add x0, sp, #F_P
    add x1, sp, #F_Q
    bl _fs_link                            ; does not replace one that was made in the same second
    cbnz w0, 9f
    add x0, sp, #F_P
    bl _fs_unlink
    cbnz w0, 9f
8:  str wzr, [x25]
9:  mov w0, #0
    LEAVE
.section __TEXT,__cstring,cstring_literals
Lempty: .asciz ""
.text
.p2align 2

; Lold(path of the player's file, char q[1024], cstr name) -> w0 1 when stats/<name>.json was moved there, 0 without one, -1 when it
; could not be moved. Only a name of [-._a-z0-9] was ever a file (FileUtil.isValidPathSegment)
Lold:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x9, x21
1:  ldrb w10, [x9], #1
    cbz w10, 3f
    sub w11, w10, #'a'
    cmp w11, #26
    b.lo 1b
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 1b
    sub w11, w10, #'-'                  ; - and .
    cmp w11, #2
    b.lo 1b
    cmp w10, #'_'
    b.eq 1b
2:  mov w0, #0
    LEAVE
3:  str x21, [sp]
    mov x0, x20
    mov x1, #512
    CSTR x2, "players/stats/%s.json"
    bl _snprintf
    cmp w0, #512
    b.hs 2b
    mov x3, x20
    sub sp, sp, #512                    ; the name in a buffer of its own: _save_path writes to x20
    mov x0, sp
    mov x1, x20
    bl _strcpy
    mov x0, x20
    mov w1, #1024
    mov w2, #SP_ROOT
    mov x3, sp
    bl _save_path
    add sp, sp, #512
    tbnz w0, #31, 2b
    mov x0, x20
    mov w1, #1
    bl Lkind
    cmp w0, #1
    b.ne 2b
    mov x0, x20
    mov x1, x19
    bl _fs_rename
    cmp w0, #0
    csetm w0, ne
    csinc w0, w0, wzr, ne
    LEAVE

; _stat_close(): the world is left. Everything is 0 again
FN _stat_close
    ENTER
    ADR x9, st_on
    str wzr, [x9]
    ADR x9, st_nosave
    str wzr, [x9]
    ADR x9, st_nunk
    str wzr, [x9]
    ADR x19, st_text
    ldr x0, [x19]
    bl _rt_free
    str xzr, [x19]
    LDW 20, st_base+4*NTYPES
    LDX 0, st_val
    ubfiz x1, x20, #2, #32
    bl _bzero
    LDX 0, st_has
    mov w1, w20
    bl _bzero
    LEAVE

; ---- reading. The text is valid JSON, so a value always ends before it does. x19 = where it is

; Lws: past white space. Leaf, clobbers w9
Lws:
1:  ldrb w9, [x19]
    cmp w9, #' '
    b.hi 2f
    add x19, x19, #1
    b 1b
2:  ret
; Lstring: x19 at a quote -> x0 text, x1 length, x19 behind the other quote. Leaf
Lstring:
    add x19, x19, #1
    mov x0, x19
1:  ldrb w9, [x19], #1
    cmp w9, #'\\'
    b.eq 2f
    cmp w9, #'"'
    b.ne 1b
    sub x1, x19, x0
    sub x1, x1, #1
    ret
2:  add x19, x19, #1
    b 1b
; Lvalue: past the value at x19
Lvalue:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w10, #0                         ; open brackets
    str w10, [sp, #16]
1:  ldrb w9, [x19]
    cmp w9, #'"'
    b.ne 2f
    bl Lstring
    b 5f
2:  orr w11, w9, #0x20                  ; [ and { differ in that bit, ] and } too
    cmp w11, #'{'
    b.eq 3f
    cmp w11, #'}'
    b.eq 4f
    add x19, x19, #1
    ldr w10, [sp, #16]
    cbnz w10, 1b
    ; a number or a word goes to the next , } ] or white space
    ldrb w9, [x19]
    cmp w9, #' '
    b.ls 9f
    cmp w9, #','
    b.eq 9f
    orr w11, w9, #0x20
    cmp w11, #'}'
    b.ne 2b
    b 9f
3:  add x19, x19, #1
    ldr w10, [sp, #16]
    add w10, w10, #1
    str w10, [sp, #16]
    b 1b
4:  add x19, x19, #1
    ldr w10, [sp, #16]
    sub w10, w10, #1
    str w10, [sp, #16]
5:  ldr w10, [sp, #16]
    cbnz w10, 1b
9:  ldp x29, x30, [sp], #32
    ret

; Lread(at the { of "stats"): Stats::from_json
Lread:
    ENTER 128
    add x19, x0, #1
1:  bl Lws                              ; a type
    cmp w9, #'}'
    b.eq 9f
    cmp w9, #','
    b.ne 2f
    add x19, x19, #1
    b 1b
2:  bl Lstring
    mov x21, x0
    mov x22, x1
    bl Lws
    add x19, x19, #1                    ; the colon
    bl Lws
    cmp w9, #'{'
    b.eq 3f
    bl Lvalue                           ; not an object: left out
    b 1b
3:  add x19, x19, #1
    ; which type
    mov w23, #0
    ADR x20, Ltypes
31: ldr x24, [x20, w23, uxtw #3]
    mov x0, x24
    bl _strlen
    cmp x0, x22
    b.ne 32f
    mov x0, x24
    mov x1, x21
    mov x2, x22
    bl _memcmp
    cbz w0, 4f
32: add w23, w23, #1
    cmp w23, #NTYPES
    b.lo 31b
    mov w23, #-1
4:  bl Lws                              ; an entry
    cmp w9, #'}'
    b.ne 41f
    add x19, x19, #1
    b 1b
41: cmp w9, #','
    b.ne 5f
    add x19, x19, #1
    b 4b
5:  bl Lstring
    mov x24, x0
    mov x25, x1
    bl Lws
    add x19, x19, #1
    bl Lws
    mov x26, x19
    bl Lvalue
    mov x0, x26
    mov x1, x19
    bl Linteger
    cbz w0, 4b
    mov w26, w1
    ; one we know?
    tbnz w23, #31, 6f
    sub x9, x25, #11
    cmp x9, #100
    b.hs 6f                             ; too short or too long for "minecraft:" and a name
    mov x0, sp
    mov x1, x24
    mov x2, x25
    bl _memcpy
    strb wzr, [sp, x25]
    mov x0, sp
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 6f
    ADR x9, Lregs
    ldr x0, [x9, w23, uxtw #3]
    cbz x0, 51f
    mov x1, sp
    bl _reg_find
    b 52f
51: add x0, sp, #10
    bl _sb_custom
52: tbnz w0, #31, 6f
    mov w1, w0
    mov w0, w23
    SLOT
    str w26, [x10, w9, uxtw #2]
    mov w12, #1
    strb w12, [x11, w9, uxtw]
    b 4b
99:
6:  bl Lunknown
    b 4b
9:  LEAVE

; Linteger(first, end) -> w0 1, w1 its low 32 bits; w0 0 when it is no whole number of 64 bits (serde_json's as_i64). Leaf
Linteger:
    mov x9, #0
    mov w12, #0
    ldrb w10, [x0]
    cmp w10, #'-'
    b.ne 1f
    mov w12, #1
    add x0, x0, #1
    ldrb w10, [x0]
    add x11, x0, #1
    cmp w10, #'0'
    ccmp x11, x1, #0, eq
    b.eq 8f                             ; -0 is a float there
1:  cmp x0, x1
    b.hs 3f
    ldrb w10, [x0], #1
    sub w10, w10, #'0'
    cmp w10, #10
    b.hs 8f
    mov x11, #10
    umulh x13, x9, x11
    mul x9, x9, x11
    adds x9, x9, w10, uxtw
    adc x13, x13, xzr
    cbnz x13, 8f
    b 1b
3:  mov x10, #0x7fffffffffffffff
    add x10, x10, w12, uxtw
    cmp x9, x10
    b.hi 8f
    cmp w12, #0
    cneg x1, x9, ne
    mov w0, #1
    ret
8:  mov w0, #0
    ret

; Lunknown(x21/x22 type, x24/x25 key, w26 value): an entry of another version or a mod. It is written back; the last of two counts
Lunknown:
    ENTER
    LDX 19, st_unk
    LDW 20, st_nunk
1:  cbz w20, 2f
    sub w20, w20, #1
    ldp x0, x9, [x19, #UK_TYPE]
    ldp x27, x10, [x19, #UK_KEY]
    cmp x9, x22
    ccmp x10, x25, #0, eq
    b.ne 11f
    mov x1, x21
    mov x2, x22
    bl _memcmp
    cbnz w0, 11f
    mov x0, x27
    mov x1, x24
    mov x2, x25
    bl _memcmp
    cbz w0, 4f
11: add x19, x19, #UK_SIZE
    b 1b
2:  LDW 20, st_nunk
    ADR x23, st_capunk
    ldr w9, [x23]
    cmp w20, w9
    b.lo 3f
    add w9, w9, w9
    add w9, w9, #16
    str w9, [x23]
    mov w10, #UK_SIZE
    LDX 0, st_unk
    umull x1, w9, w10
    bl _realloc
    cbz x0, Loom
    ADR x9, st_unk
    str x0, [x9]
3:  LDX 19, st_unk
    mov w10, #UK_SIZE
    umaddl x19, w20, w10, x19
    stp x21, x22, [x19, #UK_TYPE]
    stp x24, x25, [x19, #UK_KEY]
    add w20, w20, #1
    ADR x9, st_nunk
    str w20, [x9]
4:  str w26, [x19, #UK_VALUE]
    LEAVE
Loom:
    bl _abort

; ---- writing

; Lcmp(const UK*, const UK*): by type, then by key, byte by byte: serde_json's map
Lcmp:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldp x0, x2, [x0, #UK_TYPE]
    ldp x1, x3, [x1, #UK_TYPE]
    bl 1f
    cbnz w0, 9f
    ldp x0, x1, [sp, #16]
    ldp x0, x2, [x0, #UK_KEY]
    ldp x1, x3, [x1, #UK_KEY]
    bl 1f
9:  ldp x29, x30, [sp], #32
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x2, x3, [sp, #16]
    cmp x2, x3
    csel x2, x2, x3, lo
    bl _memcmp
    cbnz w0, 2f
    ldp x2, x3, [sp, #16]
    cmp x2, x3
    cset w0, hi
    csinv w0, w0, wzr, hs
2:  ldp x29, x30, [sp], #32
    ret

; Lput(x19 where, x0 text, x1 length), Lputs(x19, cstr)
Lputs:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #16]
    b 1f
Lput:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
1:  mov x2, x1
    mov x1, x0
    mov x0, x19
    add x19, x19, x2
    bl _memcpy
    ldp x29, x30, [sp], #32
    ret
.macro PUTS text
    CSTR x0, "\text"
    bl Lputs
.endm

; _stat_json(u64 *length) -> malloc'd text: Stats::to_json as to_string_pretty writes it
FN _stat_json
    ENTER 32
    mov x28, x0
    ; everything that is there, in one list
    LDW 20, st_base+4*NTYPES
    LDW 9, st_nunk
    add w0, w20, w9
    add w0, w0, #1
    mov w9, #UK_SIZE
    umull x0, w0, w9
    bl _rt_alloc
    mov x21, x0
    mov w22, #0                         ; entries
    mov x23, #256                       ; bytes the text needs at most
    mov w24, #0                         ; type
    mov w25, #0                         ; place
    LDX 26, st_has
1:  cmp w25, w20
    b.hs 4f
    ADR x9, st_base+4
2:  ldr w10, [x9, w24, uxtw #2]         ; the first place of the next type
    cmp w25, w10
    b.lo 3f
    add w24, w24, #1
    b 2b
3:  ldrb w10, [x26, w25, uxtw]
    cbz w10, 31f
    mov w10, #UK_SIZE
    umaddl x27, w22, w10, x21
    ADR x9, Ltypes
    ldr x0, [x9, w24, uxtw #3]
    str x0, [x27, #UK_TYPE]
    bl _strlen
    str x0, [x27, #UK_TLEN]
    ADR x9, st_names
    ldr x9, [x9, w24, uxtw #3]
    ADR x10, st_base
    ldr w10, [x10, w24, uxtw #2]
    sub w10, w25, w10
    ldr x0, [x9, w10, uxtw #3]
    str x0, [x27, #UK_KEY]
    bl _strlen
    str x0, [x27, #UK_KLEN]
    LDX 9, st_val
    ldr w9, [x9, w25, uxtw #2]
    str w9, [x27, #UK_VALUE]
    add w22, w22, #1
31: add w25, w25, #1
    b 1b
4:  LDW 2, st_nunk
    mov w10, #UK_SIZE
    umaddl x0, w22, w10, x21
    add w22, w22, w2
    umull x2, w2, w10
    LDX 1, st_unk
    cbz x2, 5f
    bl _memcpy
5:  mov x0, x21
    mov w1, w22
    mov x2, #UK_SIZE
    ADR x3, Lcmp
    bl _qsort
    mov w9, w22
    mov x10, x21
6:  cbz w9, 7f
    ldr x11, [x10, #UK_TLEN]
    ldr x12, [x10, #UK_KLEN]
    add x23, x23, x11
    add x23, x23, x12
    add x23, x23, #64                   ; quotes, colons, brackets, 6 spaces and 11 digits
    add x10, x10, #UK_SIZE
    sub w9, w9, #1
    b 6b
7:  mov x0, x23
    bl _rt_alloc
    mov x24, x0
    mov x19, x0
    mov w9, #DATA_VERSION
    str x9, [sp]
    mov x1, x23
    CSTR x2, "{\n  \"DataVersion\": %d,\n  \"stats\": {"
    bl _snprintf
    add x19, x19, w0, uxtw
    mov x20, #0                         ; the entry before
    mov x25, x21
8:  cbz w22, 86f
    cbz x20, 82f
    ldp x0, x2, [x25, #UK_TYPE]
    ldp x1, x3, [x20, #UK_TYPE]
    cmp x2, x3
    b.ne 81f
    bl _memcmp
    cbnz w0, 81f
    PUTS ","
    b 83f
81: PUTS "\n    },"
82: PUTS "\n    \""
    ldp x0, x1, [x25, #UK_TYPE]
    bl Lput
    PUTS "\": {"
83: PUTS "\n      \""
    ldp x0, x1, [x25, #UK_KEY]
    bl Lput
    ldrsw x9, [x25, #UK_VALUE]
    str x9, [sp]
    mov x0, x19
    mov x1, #32
    CSTR x2, "\": %d"
    bl _snprintf
    add x19, x19, w0, uxtw
    mov x20, x25
    add x25, x25, #UK_SIZE
    sub w22, w22, #1
    b 8b
86: cbz x20, 87f
    PUTS "\n    }\n  "
87: PUTS "}\n}"
    mov x0, x21
    bl _rt_free
    sub x9, x19, x24
    str x9, [x28]
    mov x0, x24
    LEAVE

; _stat_save() -> w0 0, or -1 when it could not be written: ServerStatsCounter.save, beside _sb_save. Also 0 when there is nothing to
; save, and for a file that could not be read when the world was opened
FN _stat_save
    LDW 9, st_on
    LDW 10, st_nosave
    cmp w9, #0
    ccmp w10, #0, #0, ne
    b.eq 1f
    mov w0, #0
    ret
1:  ENTER 1040
    add x0, sp, #16
    mov w1, #1
    bl Lpath
    tbnz w0, #31, 9f
    add x0, sp, #16
    bl _rt_mkdirs
    add x0, sp, #16
    mov w1, #0
    bl Lpath
    tbnz w0, #31, 9f
    mov x0, sp
    bl _stat_json
    mov x19, x0
    mov x1, x0
    ldr x2, [sp]
    add x0, sp, #16
    bl _rt_write_file
    mov w20, w0
    mov x0, x19
    bl _rt_free
    mov w0, w20
    LEAVE
9:  mov w0, #-1
    LEAVE
